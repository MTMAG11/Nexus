using System.Runtime.InteropServices;
namespace Nexus;

/// <summary>Frames of a small film, read with Windows' own decoder (Media Foundation), called through its tables so that nothing but Windows is needed. Used from one thread.</summary>
sealed unsafe partial class Film : IDisposable
{
    [LibraryImport("mfplat")] private static partial int MFStartup(uint version, uint flags);
    [LibraryImport("mfplat")] private static partial int MFCreateAttributes(out nint a, uint size);
    [LibraryImport("mfplat")] private static partial int MFCreateMediaType(out nint t);
    [LibraryImport("mfreadwrite", StringMarshalling = StringMarshalling.Utf16)] private static partial int MFCreateSourceReaderFromURL(string url, nint attributes, out nint reader);
    static readonly Guid video = new("73646976-0000-0010-8000-00AA00389B71"), rgb32 = new("00000016-0000-0010-8000-00AA00389B71"), major = new("48eba18e-f8c9-4687-bf11-0a74c9f96a8f"), sub = new("f7e34c9a-42e8-4714-b74b-cb29d72c35e5"), advanced = new("0f81da2c-b537-4672-a8b2-a681b17307a3"), size = new("1652c33d-d6b2-4012-b834-72030849a37d");
    const uint First = 0xFFFFFFFC; static bool started; nint reader; public int Width, Height; public long At;

    static void* Slot(nint o, int i) => (*(void***)o)[i];
    static void Release(nint o) { if (o != 0) ((delegate* unmanaged<nint, uint>)Slot(o, 2))(o); }
    static void Check(int hr) => Marshal.ThrowExceptionForHR(hr);

    public Film(string path)
    {
        if (!started) { Check(MFStartup(0x00020070, 1)); started = true; }
        Check(MFCreateAttributes(out var a, 1)); nint t = 0;
        try
        {
            fixed (Guid* g = &advanced) Check(((delegate* unmanaged<nint, Guid*, uint, int>)Slot(a, 21))(a, g, 1));                                   // SetUINT32: let the reader turn frames into BGRA
            Check(MFCreateSourceReaderFromURL(path, a, out reader)); Check(MFCreateMediaType(out t));
            fixed (Guid* k = &major) fixed (Guid* v = &video) Check(((delegate* unmanaged<nint, Guid*, Guid*, int>)Slot(t, 24))(t, k, v));             // SetGUID
            fixed (Guid* k = &sub) fixed (Guid* v = &rgb32) Check(((delegate* unmanaged<nint, Guid*, Guid*, int>)Slot(t, 24))(t, k, v));
            Check(((delegate* unmanaged<nint, uint, uint*, nint, int>)Slot(reader, 7))(reader, First, null, t));                                      // SetCurrentMediaType
            nint now; Check(((delegate* unmanaged<nint, uint, nint*, int>)Slot(reader, 6))(reader, First, &now)); ulong s;                           // GetCurrentMediaType
            fixed (Guid* k = &size) Check(((delegate* unmanaged<nint, Guid*, ulong*, int>)Slot(now, 8))(now, k, &s)); Release(now); Width = (int)(s >> 32); Height = (int)(s & 0xffffffff);
        }
        catch { Dispose(); throw; }
        finally { Release(a); Release(t); }
    }
    /// <summary>The next frame into `to` (BGRA, rows of `stride`), and its time in `At` (100 ns). False at the end.</summary>
    public bool Next(byte* to, int stride)
    {
        for (var tries = 0; tries < 8; tries++)
        {
            uint which, flags; long at; nint sample; Check(((delegate* unmanaged<nint, uint, uint, uint*, uint*, long*, nint*, int>)Slot(reader, 9))(reader, First, 0, &which, &flags, &at, &sample));      // ReadSample
            if ((flags & 2) != 0) { Release(sample); return false; }
            if (sample == 0) continue;
            nint b; Check(((delegate* unmanaged<nint, nint*, int>)Slot(sample, 41))(sample, &b));                                                       // ConvertToContiguousBuffer
            byte* p; uint most, n; Check(((delegate* unmanaged<nint, byte**, uint*, uint*, int>)Slot(b, 3))(b, &p, &most, &n));                          // Lock
            var row = Math.Min(Width * 4, stride); for (var y = 0; y < Height && (y + 1) * Width * 4 <= n; y++) { var d = to + y * stride; Buffer.MemoryCopy(p + y * Width * 4, d, stride, row); for (var x = 3; x < row; x += 4) d[x] = 255; }
            ((delegate* unmanaged<nint, int>)Slot(b, 4))(b); Release(b); Release(sample); At = at; return true;
        }
        return false;
    }
    [StructLayout(LayoutKind.Sequential)] struct Variant { public ushort Type; public ushort A, B, C; public long Value; public nint More; }
    public void Again() { var v = new Variant { Type = 20 }; Guid none = default; Check(((delegate* unmanaged<nint, Guid*, Variant*, int>)Slot(reader, 8))(reader, &none, &v)); }                    // SetCurrentPosition(0)
    public void Dispose() { var r = reader; reader = 0; Release(r); }
}
