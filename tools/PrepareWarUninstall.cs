using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Runtime.Loader;
using System.Security.Cryptography;
using System.Text.Json;
using System.Threading.Tasks;
using System.Windows.Forms;
using LegendaryExplorerCore;
using LegendaryExplorerCore.Compression;
using LegendaryExplorerCore.Packages;
using LegendaryExplorerCore.Packages.CloningImportingAndRelinking;
using LegendaryExplorerCore.Unreal.BinaryConverters;
using LegendaryExplorerCore.UnrealScript;

internal static class PrepareWarUninstall
{
    private const string Bank = "Wwise_Weapons_Standard";
    private const string Function = "SFXWeapon.WeaponPlayWwiseEvent";
    private const string MergeName = "RestoreWeaponAudio";
    private static readonly string[] StartupLocales = { "INT", "ESN", "DEU", "FRA", "ITA", "RUS", "POL", "JPN" };

    [STAThread]
    public static int Main(string[] args)
    {
        if (args.Length == 0) return OpenPreparationDialog();
        if (args.Length is < 2 or > 3)
        {
            Console.Error.WriteLine("Usage: PrepareWarUninstall <ME3TweaksModManager.exe> <new .7z file> [LE2 backup folder]");
            return 2;
        }

        try
        {
            var manager = Path.GetFullPath(args[0]);
            using var session = new PreparationSession(manager);
            var libraries = session.Libraries;
            var output = Path.GetFullPath(args[1]);
            if (!Path.GetExtension(output).Equals(".7z", StringComparison.OrdinalIgnoreCase) || File.Exists(output))
                throw new IOException("Choose a new .7z output file.");

            AssemblyLoadContext.Default.Resolving += (context, name) =>
            {
                var library = Path.Combine(libraries, name.Name + ".dll");
                return File.Exists(library) ? LoadLibrary(library) : null;
            };
            var backup = args.Length == 3 ? Path.GetFullPath(args[2]) : FindBackup(libraries);
            Generate(libraries, backup, output);
            Console.WriteLine(output);
            return 0;
        }
        catch (Exception error)
        {
            Console.Error.WriteLine(error.GetBaseException().Message);
            return 1;
        }
    }

    private static int OpenPreparationDialog()
    {
        using var manager = new OpenFileDialog
        {
            Title = "Select the ME3Tweaks Mod Manager you use for LE2",
            Filter = "ME3Tweaks Mod Manager|ME3TweaksModManager.exe",
            CheckFileExists = true,
        };
        if (manager.ShowDialog() != DialogResult.OK) return 0;
        using var output = new SaveFileDialog
        {
            Title = "Save your local LE2 Uninstall mod",
            Filter = "ME3Tweaks mod archive|*.7z",
            FileName = "Weapon Audio Restoration (LE2) - Uninstall LOCAL.7z",
            OverwritePrompt = true,
        };
        if (output.ShowDialog() != DialogResult.OK) return 0;
        var status = Main(new[] { manager.FileName, output.FileName });
        if (status == 0)
        {
            MessageBox.Show("Import the generated .7z in ME3Tweaks and apply the Weapon Audio Restoration (LE2) - Uninstall entry. Keep the generated archive for personal use.", "LE2 Uninstall prepared");
        }
        else
        {
            MessageBox.Show("Preparation did not finish. See the details in the console window. If the backup was not detected, use the explicit backup path described in the README.", "LE2 Uninstall preparation failed", MessageBoxButtons.OK, MessageBoxIcon.Error);
        }
        return status;
    }

    private sealed class PreparationSession : IDisposable
    {
        private readonly DirectoryInfo? temp;
        public string Libraries { get; }

        public PreparationSession(string manager)
        {
            if (Directory.Exists(manager))
            {
                Libraries = manager;
                return;
            }
            var scratch = Environment.GetEnvironmentVariable("WAR_UNINSTALL_SCRATCH");
            temp = string.IsNullOrEmpty(scratch) ? Directory.CreateTempSubdirectory("WAR-M3-Libraries-") : null;
            Libraries = temp?.FullName ?? Directory.CreateDirectory(Path.Combine(scratch!, "M3Libraries")).FullName;
            try
            {
                WarManagerBundle.Extract(manager, Libraries);
            }
            catch
            {
                temp?.Delete(recursive: true);
                throw;
            }
        }

        public void Dispose()
        {
            if (temp == null) return;
            foreach (var file in temp.EnumerateFiles())
            {
                try { file.Delete(); }
                catch (IOException) { }
                catch (UnauthorizedAccessException) { }
            }
            if (!temp.EnumerateFileSystemInfos().Any()) temp.Delete();
        }
    }

    private static Assembly LoadLibrary(string path)
    {
        using var stream = File.OpenRead(path);
        return AssemblyLoadContext.Default.LoadFromStream(stream);
    }

    private static string FindBackup(string libraries)
    {
        var core = LoadLibrary(Path.Combine(libraries, "ME3TweaksCore.dll"));
        var service = core.GetType("ME3TweaksCore.Services.Backup.BackupService", throwOnError: true)!;
        var method = service.GetMethod("GetGameBackupPath")!;
        var arguments = method.GetParameters().Select(parameter => parameter.DefaultValue).ToArray();
        arguments[0] = MEGame.LE2;
        return (string?)method.Invoke(null, arguments)
            ?? throw new InvalidDataException("No LE2 backup registered in ME3Tweaks. Select your clean backup folder.");
    }

    private static void Generate(string libraries, string backup, string output)
    {
        var cooked = Path.Combine(backup, "BioGame", "CookedPCConsole");
        if (!File.Exists(Path.Combine(backup, "cmm_vanilla")))
            throw new InvalidDataException("Select a clean LE2 backup created or linked in ME3Tweaks.");

        var temp = Directory.CreateTempSubdirectory("WAR-LE2-Uninstall-");
        string? pending = null;
        try
        {
            NativeLibrary.SetDllImportResolver(typeof(LegendaryExplorerCoreLib).Assembly, (name, _, _) =>
            {
                var library = Path.Combine(libraries, Path.GetFileName(name));
                return File.Exists(library) ? NativeLibrary.Load(library) : IntPtr.Zero;
            });
            LegendaryExplorerCoreLib.InitLib(TaskScheduler.Default, Console.Error.WriteLine, null, new[] { MEGame.LE2 }, false);
            OodleHelper.LoadOodleDll(Path.Combine(backup, "Binaries", "Win64", "oo2core_8_win64.dll"));
            var source = Directory.CreateDirectory(Path.Combine(temp.FullName, "Source")).FullName;
            var stage = Directory.CreateDirectory(Path.Combine(temp.FullName, "Uninstall")).FullName;
            var merges = Directory.CreateDirectory(Path.Combine(stage, "MergeMods")).FullName;
            var manifest = PrepareMerge(cooked, backup, source);

            var manager = LoadLibrary(Path.Combine(libraries, "ME3TweaksModManager.dll"));
            var loader = manager.GetType("ME3TweaksModManager.modmanager.objects.mod.merge.MergeModLoader", throwOnError: true)!;
            loader.GetMethod("SerializeManifest")!.Invoke(null, new object[] { manifest, 2 });
            File.Move(Path.Combine(source, MergeName + ".m3m"), Path.Combine(merges, MergeName + ".m3m"));
            File.WriteAllText(Path.Combine(stage, "moddesc.ini"), Descriptor);

            Directory.CreateDirectory(Path.GetDirectoryName(output)!);
            pending = Path.Combine(Path.GetDirectoryName(output)!, $".war-{Guid.NewGuid():N}.7z");
            Pack(libraries, stage, pending);
            File.Move(pending, output);
        }
        finally
        {
            if (pending != null && File.Exists(pending)) File.Delete(pending);
            temp.Delete(recursive: true);
        }
    }

    private static string PrepareMerge(string cooked, string backup, string source)
    {
        var startupPath = Path.Combine(cooked, "Startup_INT.pcc");
        using (var stockFile = File.OpenRead(startupPath))
        {
            var startupHash = Convert.ToHexString(SHA256.HashData(stockFile));
            if (!startupHash.Equals(OriginalStartupSHA256, StringComparison.OrdinalIgnoreCase))
                throw new InvalidDataException("The LE2 backup's English startup package differs from the supported original package.");
        }

        using var game = MEPackageHandler.OpenMEPackage(Path.Combine(cooked, "SFXGame.pcc"), forceLoadFromDisk: true);
        if (game.Game != MEGame.LE2)
            throw new InvalidDataException("The selected backup is from a different game.");

        var scriptOptions = new UnrealScriptOptionsPackage { GamePathOverride = backup };
        using var symbols = new FileLib(game);
        var function = game.FindExport(Function) ?? throw new InvalidDataException("The original audio function is missing.");
        if (!symbols.Initialize(scriptOptions))
            throw new InvalidDataException("Could not read the original audio function.");
        const string scriptName = "RestoreWeaponAudio.uc";
        var script = UnrealScriptCompiler.DecompileExport(function, symbols, scriptOptions).Item2;
        if (string.IsNullOrWhiteSpace(script)) throw new InvalidDataException("Could not decompile the original audio function.");
        File.WriteAllText(Path.Combine(source, scriptName), script);
        var files = new List<object>
        {
            new { filename = "SFXGame.pcc", changes = new object[] { new { entryname = Function, scriptupdate = new { scriptfilename = scriptName } } } },
        };
        var bankPath = Bank + "." + Bank;
        var restoredLocales = new List<string>();
        foreach (var locale in StartupLocales)
        {
            var filename = $"Startup_{locale}.pcc";
            var packagePath = Path.Combine(cooked, filename);
            if (!File.Exists(packagePath)) continue;

            var assetName = $"OriginalWeaponBank_{locale}.pcc";
            CopyStockBank(packagePath, bankPath, Path.Combine(source, assetName));
            files.Add(new { filename, changes = new object[] { new { entryname = bankPath, assetupdate = new { assetname = assetName, entryname = Bank } } } });
            restoredLocales.Add(locale);
        }
        Console.WriteLine("Weapon bank restoration languages: " + string.Join(", ", restoredLocales));
        var manifest = Path.Combine(source, MergeName + ".json");
        File.WriteAllText(manifest, JsonSerializer.Serialize(new { game = "LE2", files }));
        return manifest;
    }

    private static void CopyStockBank(string packagePath, string bankPath, string assetPath)
    {
        using var startup = MEPackageHandler.OpenMEPackage(packagePath, forceLoadFromDisk: true);
        var stockBank = startup.FindExport(bankPath);
        if (startup.Game != MEGame.LE2 || stockBank == null || stockBank.ClassName != "WwiseBank")
            throw new InvalidDataException($"The standard weapon bank is missing from {Path.GetFileName(packagePath)}.");

        var originalData = ObjectBinary.From<WwiseBank>(stockBank).BnkFile;
        using var asset = MEPackageHandler.CreateAndOpenPackage(assetPath, MEGame.LE2);
        var options = new RelinkerOptionsPackage(new PackageCache())
        {
            ImportExportDependencies = true,
            GenerateImportsForGlobalFiles = true,
            PortExportsAsImportsWhenPossible = false,
        };
        stockBank.idxLink = 0;
        var warnings = EntryImporter.ImportAndRelinkEntries(EntryImporter.PortingOption.AddSingularAsChild, stockBank, asset, null, true, options, out var imported);
        if (warnings.Count != 0 || imported is not ExportEntry result || !originalData.SequenceEqual(ObjectBinary.From<WwiseBank>(result).BnkFile))
            throw new InvalidDataException($"Could not isolate the original bank from {Path.GetFileName(packagePath)}.");
        asset.Save(assetPath);
    }

    private static void Pack(string libraries, string stage, string output)
    {
        var seven = LoadLibrary(Path.Combine(libraries, "SevenZipSharp.dll"));
        seven.GetType("SevenZip.SevenZipBase", throwOnError: true)!
            .GetMethod("SetLibraryPath")!.Invoke(null, new object[] { Path.Combine(libraries, "7z64.dll") });
        dynamic compressor = Activator.CreateInstance(seven.GetType("SevenZip.SevenZipCompressor", throwOnError: true)!)!;
        compressor.CompressionLevel = (dynamic)Enum.Parse(seven.GetType("SevenZip.CompressionLevel", throwOnError: true)!, "None");
        compressor.CustomParameters["s"] = "off";
        var folders = new Dictionary<string, string?> { ["MergeMods"] = null };
        var files = Directory.GetFiles(stage, "*", SearchOption.AllDirectories)
            .ToDictionary(path => Path.GetRelativePath(stage, path), path => path);
        compressor.CompressFileDictionary(folders, output);
        compressor.CompressionMode = (dynamic)Enum.Parse(seven.GetType("SevenZip.CompressionMode", throwOnError: true)!, "Append");
        compressor.CompressFileDictionary(files, output);
    }

    private const string OriginalStartupSHA256 = "047BBA83D5595C4B83A8A5280D64DC1A187C74BC444FB6E67F200C1191F333F8";

    private const string Descriptor = """
        [ModManager]
        cmmver=10

        [ModInfo]
        game=LE2
        modname=Weapon Audio Restoration (LE2) - Uninstall
        moddesc=Restores the original weapon audio function and banks from your LE2 backup and removes the WAR DLCs.
        modver=1.0.1
        moddev=GliOcchi
        requireddlc=DLC_MOD_WAR2_Core

        [BASEGAME]
        moddir=.
        mergemods=RestoreWeaponAudio.m3m

        [CUSTOMDLC]
        outdatedcustomdlc=DLC_MOD_WAR2_Core;DLC_MOD_WAR2_MWP;DLC_MOD_WAR2_CERW;DLC_MOD_WAR2_N8Patch

        """;
}
