using System;
using System.Buffers.Binary;
using System.IO;
using System.IO.Compression;

internal static class WarManagerBundle
{
    // .NET apphost bundle marker and version-6 manifest format.
    // https://github.com/dotnet/runtime/tree/main/src/installer/managed/Microsoft.NET.HostModel
    private static readonly byte[] Marker = Convert.FromHexString(
        "8B1202B96A612038727B930214D7A03213F5B9E6EFAE3318EE3B2DCE24B36AAE");

    public static void Extract(string executable, string destination)
    {
        if (!Path.GetFileName(executable).Equals("ME3TweaksModManager.exe", StringComparison.OrdinalIgnoreCase))
            throw new IOException("Select your ME3TweaksModManager.exe.");

        var bytes = File.ReadAllBytes(executable);
        var markerOffset = bytes.AsSpan().IndexOf(Marker);
        if (markerOffset < sizeof(long)) throw new InvalidDataException("The Mod Manager bundle header is missing.");
        var headerOffset = BinaryPrimitives.ReadInt64LittleEndian(bytes.AsSpan(markerOffset - sizeof(long)));
        if (headerOffset <= 0 || headerOffset >= bytes.LongLength - 12)
            throw new InvalidDataException("The Mod Manager bundle header is invalid.");

        using var reader = new BinaryReader(new MemoryStream(bytes, writable: false));
        reader.BaseStream.Position = headerOffset;
        var major = reader.ReadUInt32();
        var minor = reader.ReadUInt32();
        var count = reader.ReadInt32();
        if (major != 6 || minor != 0 || count is < 1 or > 10000)
            throw new InvalidDataException("This version of the Mod Manager bundle is unsupported.");

        _ = reader.ReadString();
        reader.BaseStream.Position += 5 * sizeof(long);
        for (var index = 0; index < count; index++)
        {
            var offset = reader.ReadInt64();
            var size = reader.ReadInt64();
            var compressed = reader.ReadInt64();
            _ = reader.ReadByte();
            var path = reader.ReadString();
            if (!path.Equals(Path.GetFileName(path), StringComparison.Ordinal) ||
                !path.EndsWith(".dll", StringComparison.OrdinalIgnoreCase) ||
                path.StartsWith("System.", StringComparison.OrdinalIgnoreCase))
                continue;

            var storedSize = compressed == 0 ? size : compressed;
            if (offset < 0 || size < 0 || size > int.MaxValue || storedSize < 0 || offset > bytes.LongLength - storedSize)
                throw new InvalidDataException("An embedded Mod Manager library has invalid bounds.");
            using var payload = new MemoryStream(bytes, checked((int)offset), checked((int)storedSize), writable: false);
            using var output = new FileStream(Path.Combine(destination, path), FileMode.CreateNew);
            if (compressed == 0)
            {
                payload.CopyTo(output);
            }
            else
            {
                using var stream = new DeflateStream(payload, CompressionMode.Decompress);
                stream.CopyTo(output);
            }
            if (output.Length != size) throw new InvalidDataException("An embedded Mod Manager library is incomplete.");
        }
    }
}
