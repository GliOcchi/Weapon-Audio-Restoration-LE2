using System.Reflection;
using System.Runtime.Loader;
using System.Text.Json;
using System.Collections;

System.Globalization.CultureInfo.CurrentCulture = System.Globalization.CultureInfo.InvariantCulture;
var root = Path.GetFullPath(Path.Combine(AppContext.BaseDirectory, "../../../../../"));
var libraries = Environment.GetEnvironmentVariable("ME3_LIBRARIES") ?? Path.GetFullPath(Path.Combine(root, "../mem to M3TO/work/tools/M3"));
AssemblyLoadContext.Default.Resolving += (ctx, name) => File.Exists(Path.Combine(libraries, name.Name + ".dll")) ? ctx.LoadFromAssemblyPath(Path.Combine(libraries, name.Name + ".dll")) : null;
var assemblies = new[] {"LegendaryExplorerCore", "ME3TweaksCore", "ME3TweaksModManager"}.Select(n => AssemblyLoadContext.Default.LoadFromAssemblyPath(Path.Combine(libraries, n + ".dll"))).ToArray();
Type T(string name) => assemblies.Select(a => a.GetType(name)).FirstOrDefault(t => t != null) ?? throw new Exception("Type not found: " + name);
object Call(MethodInfo method, object? instance, params object?[] supplied) {
    var pars = method.GetParameters(); var vals = new object?[pars.Length];
    for (int i=0;i<vals.Length;i++) vals[i]=i<supplied.Length?supplied[i]:pars[i].DefaultValue;
    return method.Invoke(instance, vals)!;
}
var games = Array.CreateInstance(T("LegendaryExplorerCore.Packages.MEGame"), 3);
for(int i=0;i<3;i++)games.SetValue(Enum.Parse(games.GetType().GetElementType()!, "LE"+(i+1)),i);
T("LegendaryExplorerCore.LegendaryExplorerCoreLib").GetMethod("InitLib")!.Invoke(null,new object?[]{TaskScheduler.Default,(Action<string>)Console.Error.WriteLine,null,games,false});
T("LegendaryExplorerCore.Compression.OodleHelper").GetMethod("LoadOodleDll")!.Invoke(null,new object[]{@"E:\Programas\Steam\steamapps\common\Mass Effect Legendary Edition\Game\ME2\Binaries\Win64\oo2core_8_win64.dll"});
    var logging=AssemblyLoadContext.Default.LoadFromAssemblyPath(Path.Combine(libraries,"Serilog.dll"));var sinkType=logging.GetType("Serilog.Core.ILogEventSink")!;var eventType=logging.GetType("Serilog.Events.LogEvent")!;
    var ab=System.Reflection.Emit.AssemblyBuilder.DefineDynamicAssembly(new AssemblyName("InspectorLogging"),System.Reflection.Emit.AssemblyBuilderAccess.Run);var tb=ab.DefineDynamicModule("Main").DefineType("Sink",TypeAttributes.Public);tb.AddInterfaceImplementation(sinkType);
    var emit=tb.DefineMethod("Emit",MethodAttributes.Public|MethodAttributes.Virtual,typeof(void),new[]{eventType});var il=emit.GetILGenerator();il.Emit(System.Reflection.Emit.OpCodes.Ldarg_1);il.Emit(System.Reflection.Emit.OpCodes.Ldnull);il.Emit(System.Reflection.Emit.OpCodes.Callvirt,eventType.GetMethod("RenderMessage",new[]{typeof(IFormatProvider)})!);il.Emit(System.Reflection.Emit.OpCodes.Call,typeof(Console).GetMethod("WriteLine",new[]{typeof(string)})!);il.Emit(System.Reflection.Emit.OpCodes.Ret);tb.DefineMethodOverride(emit,sinkType.GetMethod("Emit")!);
    var sink=Activator.CreateInstance(tb.CreateType()!);var lc=Activator.CreateInstance(logging.GetType("Serilog.LoggerConfiguration")!)!;var wt=lc.GetType().GetProperty("WriteTo")!.GetValue(lc)!;var sm=wt.GetType().GetMethods().First(m=>m.Name=="Sink"&&!m.IsGenericMethod&&m.GetParameters()[0].ParameterType==sinkType);var sp=sm.GetParameters();var sv=new object?[sp.Length];sv[0]=sink;for(int i=1;i<sv.Length;i++)sv[i]=sp[i].HasDefaultValue?sp[i].DefaultValue:sp[i].ParameterType.IsEnum?Enum.ToObject(sp[i].ParameterType,0):null;sm.Invoke(wt,sv);logging.GetType("Serilog.Log")!.GetProperty("Logger")!.SetValue(null,lc.GetType().GetMethod("CreateLogger")!.Invoke(lc,null));
    var dataDir=Path.Combine(root,"work/tool-state");Directory.CreateDirectory(dataDir);Func<bool,string> dataPath=create=>dataDir;
    var field=T("ME3TweaksCore.Helpers.MCoreFilesystem").GetField("GetAppDataFolder")!;field.SetValue(null,Delegate.CreateDelegate(field.FieldType,dataPath.Target,dataPath.Method));
    var managerBuild=System.Diagnostics.FileVersionInfo.GetVersionInfo(Path.Combine(libraries,"ME3TweaksModManager.dll")).FilePrivatePart;
    T("ME3TweaksModManager.App").GetField("BuildNumber",BindingFlags.Static|BindingFlags.Public|BindingFlags.NonPublic)!.SetValue(null,managerBuild>0?managerBuild:137);
    var le1=Enum.Parse(T("LegendaryExplorerCore.Packages.MEGame"),"LE2");
    if (args[0] == "archive") {
        var sevenZip = AssemblyLoadContext.Default.LoadFromAssemblyPath(Path.Combine(libraries, "SevenZipSharp.dll"));
        sevenZip.GetType("SevenZip.SevenZipBase")!.GetMethod("SetLibraryPath")!.Invoke(null, new object[] { Path.Combine(libraries, "7z64.dll") });
        using var archive = (IDisposable)Activator.CreateInstance(sevenZip.GetType("SevenZip.SevenZipExtractor")!, new object[] { Path.GetFullPath(args[1]) })!;
        dynamic extractor = archive;
        int accepted = 0;
        foreach (dynamic entry in extractor.ArchiveFileData) {
            if (!string.Equals(Path.GetFileName((string)entry.FileName), "moddesc.ini", StringComparison.OrdinalIgnoreCase)) continue;
            var mod = Activator.CreateInstance(T("ME3TweaksModManager.modmanager.objects.mod.Mod"), new object[] { entry, archive })!;
            if (!(bool)mod.GetType().GetProperty("ValidMod")!.GetValue(mod)!) throw new Exception("Archive rejected: " + mod.GetType().GetProperty("LoadFailedReason")?.GetValue(mod));
            Console.WriteLine("ARCHIVE_DESCRIPTOR_ACCEPTED " + entry.FileName);
            accepted++;
        }
        if (accepted == 0) throw new Exception("Archive has no mod descriptor");
        return;
    }
    var model=Activator.CreateInstance(T("ME3TweaksModManager.modmanager.objects.mod.Mod"),new object[]{Path.GetFullPath(args[1]),le1,false})!;
    bool valid=(bool)model.GetType().GetProperty("ValidMod")!.GetValue(model)!;if(!valid)throw new Exception("Native mod descriptor parser rejected package");
    var fixture=Path.GetFullPath(args[2]);if(!fixture.StartsWith(Path.Combine(root,"work")+Path.DirectorySeparatorChar,StringComparison.OrdinalIgnoreCase))throw new Exception("Target must be a project-local fixture");
    if (args[0] == "n8patch") {
        var alternates = ((IEnumerable)Call(model.GetType().GetMethod("GetAllAlternates")!, model)).Cast<dynamic>().ToArray();
        var setup = ((object)alternates[0]).GetType().GetMethod("SetupInitialSelection")!;
        var requirementCheck = model.GetType().GetMethod("ValidateRequiredModulesAreInstalled", BindingFlags.Instance | BindingFlags.NonPublic)!;
        var gameTarget = setup.GetParameters()[0].ParameterType;
        foreach (var (caseName, warProfile, modern, n8, expectedMissing, expectedHornet) in new[] {
            ("Modern", "Modern", true, true, 0, true),
            ("KeepModern", "KeepModern", true, true, 0, true),
            ("KeepAll", "KeepAll", true, true, 0, true),
            ("Vanilla", "Vanilla", true, true, 0, false),
            ("KeepCerberus", "KeepCerberus", true, true, 0, false),
            ("Cerberus", "Cerberus", false, true, 0, false),
            ("NoModern", "Modern", false, true, 0, false),
            ("NoWar", "", true, true, 1, false),
            ("NoN8", "Modern", true, false, 1, true),
            ("Neither", "", false, false, 2, false),
        }) {
            const string installedDlc = @"E:\Programas\Steam\steamapps\common\Mass Effect Legendary Edition\Game\ME2\BioGame\DLC";
            var scenario = Path.Combine(fixture, caseName);
            Directory.CreateDirectory(scenario);
            void AddDlc(string folder, string? key = null) {
                string path = Path.Combine(scenario, "BioGame", "DLC", folder);
                Directory.CreateDirectory(Path.Combine(path,"CookedPCConsole"));
                File.Copy(Path.Combine(installedDlc,folder,"CookedPCConsole","Mount.dlc"), Path.Combine(path,"CookedPCConsole","Mount.dlc"), true);
                string option = key == null ? "" : $"[OPTIONKEYS]{key}\n[MDFEATURELEVEL]10\n";
                File.WriteAllText(Path.Combine(path,"_metacmm.txt"),folder+"\n1.0.1\n143\n\n"+option);
            }
            if (warProfile.Length > 0) AddDlc("DLC_MOD_WAR2_Core", warProfile);
            if (modern) AddDlc("DLC_EXP_MdrnWpn");
            if (n8) AddDlc("DLC_MOD_N8_Weapons_Remix");
            var testTarget = Activator.CreateInstance(gameTarget, new object[] {le1,scenario,false,false,true,true})!;
            var metas = Call(gameTarget.GetMethod("GetMetaMappedInstalledDLC")!, testTarget);
            var missing = (IList)Call(requirementCheck, model, testTarget, metas);
            if (missing.Count != expectedMissing) throw new Exception($"{caseName}: wrong required DLC result");
            foreach (object option in alternates) Call(setup,option,testTarget,model,metas);
            string[] selected = alternates.Where(a => (bool)a.UIIsSelected).Select(a => (string)a.OptionKey).ToArray();
            if (!selected.SequenceEqual(expectedHornet ? ["PatchHornet" + warProfile] : Array.Empty<string>()))
                throw new Exception($"{caseName}: wrong Hornet selection [{string.Join(", ",selected)}]");
            Console.WriteLine($"N8_PATCH_OK {caseName}: missing={missing.Count} hornet={expectedHornet}");
        }
        return;
    }
    if (args[0] == "profiles") {
        var profiles = JsonSerializer.Deserialize<Dictionary<string,string[]>>(File.ReadAllText(args[3]))!;
        var alternates = ((IEnumerable)Call(model.GetType().GetMethod("GetAllAlternates")!, model)).Cast<dynamic>().ToArray();
        object Prop(object obj, string name) => obj.GetType().GetProperty(name, BindingFlags.Instance | BindingFlags.Public | BindingFlags.NonPublic)!.GetValue(obj)!;
        string stage = Path.GetDirectoryName(Path.GetFullPath(args[1]))!;
        const string core = "DLC_MOD_WAR2_Core";
        const string library = @"E:\Modlists\ME3Tweaks\ME3TweaksModManager\mods\LE2";
        bool integratedN8 = alternates.Any(a => a.OptionKey == "N8Detected");
        var targetType = ((object)alternates[0]).GetType().GetMethod("SetupInitialSelection")!.GetParameters()[0].ParameterType;
        foreach (bool hasN8 in integratedN8 ? new[]{false, true} : new[]{false}) {
        foreach (var state in new[] { "None", "Modern", "Cerberus", "Both1", "Both2", "Both3", "Both2DefaultKey", "BothUnknown" }) {
            bool both = state.StartsWith("Both");
            string? cerberusKey = state switch { "Both1" or "Both2DefaultKey" => "1", "Both2" => "2", "Both3" => "3", _ => null };
            var scenario = Path.Combine(fixture, hasN8 ? state + "-N8" : state);
            var dlcRoot = Path.Combine(scenario, "BioGame", "DLC");
            Directory.CreateDirectory(dlcRoot);
            var dlcs = new List<string>();
            if (state == "Modern" || both) dlcs.Add("DLC_EXP_MdrnWpn");
            if (state == "Cerberus" || both) dlcs.Add("DLC_MOD_CERW");
            foreach (var id in dlcs) {
                var folder = Path.Combine(dlcRoot, id);
                Directory.CreateDirectory(Path.Combine(folder, "CookedPCConsole"));
                string sourceMod = Path.Combine(library,id == "DLC_MOD_CERW" ? "Cerberus Weapons LE2" : "Modern Weapon Pack");
                File.Copy(Path.Combine(sourceMod,id,"CookedPCConsole","Mount.dlc"), Path.Combine(folder,"CookedPCConsole","Mount.dlc"), true);
                if (id == "DLC_MOD_CERW") {
                    string config = state switch {
                        "Both2" or "Both2DefaultKey" => Path.Combine("Options","MWP","RemoveMWP"),
                        "Both3" => Path.Combine("Options","MWP","RemoveCW"),
                        _ => Path.Combine(id,"CookedPCConsole")
                    };
                    File.Copy(Path.Combine(sourceMod,config,"BIOGame.ini"), Path.Combine(folder,"CookedPCConsole","BIOGame.ini"),true);
                }
                string recorded = id == "DLC_MOD_CERW" && cerberusKey != null ? $"[OPTIONKEYS]{cerberusKey}\n[MDFEATURELEVEL]8.2\n" : "";
                File.WriteAllText(Path.Combine(folder,"_metacmm.txt"),id+"\n1.0\n140\n\n"+recorded);
            }
            if (hasN8) {
                const string n8 = "DLC_MOD_N8_Weapons_Remix";
                var cooked = Path.Combine(dlcRoot,n8,"CookedPCConsole");
                Directory.CreateDirectory(cooked);
                File.Copy(Path.Combine(library,"N8 Weapons Remix for LE2",n8,"CookedPCConsole","Mount.dlc"), Path.Combine(cooked,"Mount.dlc"),true);
                File.WriteAllText(Path.Combine(dlcRoot,n8,"_metacmm.txt"),n8+"\n1.4\n143\n\n");
            }
            var testTarget = Activator.CreateInstance(targetType, new object[] {le1,scenario,false,false,true,true})!;
            var metadata = testTarget.GetType().GetMethod("GetMetaMappedInstalledDLC")!;
            var mapped = Call(metadata, testTarget);
            foreach (object alt in alternates) Call(alt.GetType().GetMethod("SetupInitialSelection")!,alt,testTarget,model,mapped);
            var update = ((object)alternates[0]).GetType().GetMethod("UpdateSelectability",BindingFlags.Instance|BindingFlags.NonPublic)!;
            var all = (IList)Activator.CreateInstance(typeof(List<>).MakeGenericType(update.GetParameters()[0].ParameterType.GenericTypeArguments[0]))!;
            foreach (var alt in alternates) all.Add(alt);
            var visible = alternates.Where(a => profiles.ContainsKey((string)a.OptionKey)).ToArray();
            if (visible.Length != 6 || visible.Select(a => (string)a.GroupName).Distinct().Single() != "Weapon audio profile") throw new Exception("Incorrect group structure");
            var groupOptions = (IList)Activator.CreateInstance(all.GetType())!;
            foreach (var alt in visible) groupOptions.Add(alt);
            dynamic group = Activator.CreateInstance(T("ME3TweaksModManager.modmanager.objects.alternates.AlternateGroup"), groupOptions)!;
            var selectOption = ((object)group).GetType().GetMethod("SelectNewOption", BindingFlags.Instance | BindingFlags.NonPublic)!;
            void Refresh() {
                foreach (object alt in all)
                    Call(alt.GetType().GetMethod("UpdateSelectability",BindingFlags.Instance|BindingFlags.NonPublic)!, alt, all, model, testTarget);
            }
            Refresh();
            // Match ModInstallOptionsPanel's initial group selection after resolving dependencies.
            var groupItems = ((IEnumerable)group.AlternateOptions).Cast<dynamic>().ToArray();
            var nativeDefault = groupItems.FirstOrDefault(a => (bool)a.UIRequired);
            if (nativeDefault is null && group.SelectedOption.UINotApplicable)
                nativeDefault = groupItems.FirstOrDefault(a => !(bool)a.UINotApplicable);
            if (nativeDefault is not null) group.SelectedOption = nativeDefault;
            foreach (var item in groupItems) item.UIIsSelected = (object)item == (object)group.SelectedOption && (bool)item.UIIsSelectable;

            string[] expected = state switch {
                "None" or "BothUnknown" => ["Vanilla"], "Both1" => ["KeepAll","Vanilla"], "Both2" or "Both2DefaultKey" => ["KeepCerberus","Vanilla"], "Both3" => ["KeepModern","Vanilla"], _ => [state,"Vanilla"]
            };
            var enabled = visible.Where(a => (bool)a.UIIsSelectable).Select(a => (string)a.OptionKey).ToHashSet();
            if (!enabled.SetEquals(expected)) throw new Exception($"{state}: selectable [{string.Join(", ",enabled)}]");
            var selected = visible.Where(a => (bool)a.UIIsSelected).Select(a => (string)a.OptionKey).ToArray();
            if (!selected.SequenceEqual(expected.Take(1))) throw new Exception($"{state}: default [{string.Join(", ",selected)}]");
            void CheckVanillaOrder() {
                if (group.SelectedOption.OptionKey != "Vanilla" && ((IEnumerable)group.OtherOptions).Cast<dynamic>().First().OptionKey != "Vanilla")
                    throw new Exception($"{state}: Vanilla Only must be first in the expanded menu");
            }
            CheckVanillaOrder();
            foreach (var key in expected) {
                var choice = visible.Single(a => (string)a.OptionKey == key);
                Call(selectOption, (object)group, (object)choice);
                Refresh();
                if (visible.Count(a => (bool)a.UIIsSelected) != 1 || !visible.Single(a => (string)a.OptionKey == key).UIIsSelected) throw new Exception("Unstable selection " + key);
                CheckVanillaOrder();
                bool n8Hornet = hasN8 && key is "Modern" or "KeepModern" or "KeepAll";
                if (integratedN8) {
                    var picked = alternates.Where(a => (bool)a.UIIsSelected).Select(a => (string)a.OptionKey).ToHashSet();
                    if (picked.Contains("StandardAudio") == hasN8 || picked.Contains("N8Audio") != hasN8 ||
                        picked.Contains("N8Detected") != hasN8 ||
                        picked.Count(s => s.StartsWith("N8Hornet")) != (n8Hornet ? 1 : 0))
                        throw new Exception($"{state}/{key}: wrong cadence selection for N8={hasN8}");
                }
                dynamic options = Activator.CreateInstance(T("ME3TweaksModManager.modmanager.objects.installer.ModInstallOptionsPackage"))!;
                Set(options, "ModBeingInstalled", model);
                Set(options, "InstallTarget", testTarget);
                var selectionType = ((object)options).GetType().GetProperty("SelectedOptions")!.PropertyType;
                var selections = (IDictionary)Activator.CreateInstance(selectionType)!;
                foreach (dynamic job in (IEnumerable)model.GetType().GetField("InstallationJobs")!.GetValue(model)!) {
                    var chosen = (IList)Activator.CreateInstance(selectionType.GenericTypeArguments[1])!;
                    foreach (dynamic alt in job.GetAllAlternates()) if (alt.UIIsSelected) chosen.Add(alt);
                    selections.Add(job.Header,chosen);
                }
                Set(options, "SelectedOptions", selections);
                object queues = Call(model.GetType().GetMethod("GetInstallationQueues")!,model,(object)options);
                var names = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                bool sawToc = false;
                bool sawFallback = false;
                bool sawN8Hornet = false;
                foreach (object job in (IEnumerable)Prop(queues,"UnpackedJobMappings")) {
                    if (Prop(Prop(job,"Key"),"Header").ToString() != "CUSTOMDLC") continue;
                    foreach (object row in (IEnumerable)Prop(Prop(job,"Value"),"FileMapping")) {
                        string dest = (string)Prop(row,"Key"), source = (string)Prop(Prop(row,"Value"),"FilePath");
                        if (!dest.StartsWith(core + Path.DirectorySeparatorChar,StringComparison.OrdinalIgnoreCase)) throw new Exception("Unexpected destination "+dest);
                        if (Path.GetFileName(dest).Equals("WAR2_VanillaEvents.pcc",StringComparison.OrdinalIgnoreCase)) sawFallback = true;
                        else if (dest.EndsWith(".pcc",StringComparison.OrdinalIgnoreCase)) names.Add(Path.GetFileName(dest));
                        if (Path.GetFileName(dest).Equals("SFXWeapon_Hornet.pcc",StringComparison.OrdinalIgnoreCase))
                            sawN8Hornet = source.Contains(Path.Combine("Options","N8Hornet",key) + Path.DirectorySeparatorChar,StringComparison.OrdinalIgnoreCase);
                        if (dest.EndsWith("PCConsoleTOC.bin",StringComparison.OrdinalIgnoreCase)) {
                            string tocFolder = n8Hornet ? Path.Combine("Options","N8Hornet",key)
                                : key == "Vanilla" ? core : Path.Combine("Options",key);
                            string expectedToc = Path.Combine(tocFolder,"PCConsoleTOC.bin");
                            sawToc = source.EndsWith(expectedToc,StringComparison.OrdinalIgnoreCase);
                        }
                    }
                }
                if (!sawFallback || !sawToc || !names.SetEquals(profiles[key]) || sawN8Hornet != n8Hornet)
                    throw new Exception($"{state}/{key}: wrong file queue, PCCs={names.Count}, TOC={sawToc}, fallback={sawFallback}, N8Hornet={sawN8Hornet}");
                Console.WriteLine($"PROFILE_OK {state}/{key} packages={names.Count} N8={hasN8}");
            }
            Call(selectOption, (object)group, (object)visible.Single(a => (string)a.OptionKey == expected[0]));
            Refresh();
            CheckVanillaOrder();
        }
        }
        return;
    }
    var target=Activator.CreateInstance(T("ME3TweaksCore.Targets.GameTarget"),new object[]{le1,fixture,false,false,false,true})!;
    var mmp=Activator.CreateInstance(T("ME3TweaksModManager.modmanager.objects.mod.merge.MergeModPackage"))!;
    void Set(object obj,string name,object value){var f=obj.GetType().GetField(name,BindingFlags.Instance|BindingFlags.Public|BindingFlags.NonPublic);if(f!=null)f.SetValue(obj,value);else obj.GetType().GetProperty(name)!.SetValue(obj,value);}
    Set(mmp,"Target",target);Set(mmp,"AssociatedMod",model);Set(mmp,"OpenedBasegameCache",Activator.CreateInstance(T("LegendaryExplorerCore.Packages.PackageCache"),new object?[]{"LE2WAR fixture"})!);
    foreach(dynamic kv in (IEnumerable)mmp.GetType().GetProperty("LoadedFiles")!.GetValue(mmp)!)if(!((string)kv.Value).StartsWith(fixture+Path.DirectorySeparatorChar,StringComparison.OrdinalIgnoreCase))throw new Exception("Unsafe fixture resolution");
    using var stream=File.OpenRead(args[3]);dynamic mm=Call(T("ME3TweaksModManager.modmanager.objects.mod.merge.MergeModLoader").GetMethod("LoadMergeMod")!,null,stream,Path.GetFileName(args[3]),true,true);
    bool applied=(bool)mm.ApplyMergeMod((dynamic)mmp,(Action<int>)(n=>{}));if(!applied)throw new Exception("Native merge application failed");Console.WriteLine("MERGE_APPLIED_OK");return;
