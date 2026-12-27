using System.Runtime.InteropServices;

namespace Cdb.Engine.Native;

internal sealed class HostHandle(nint pointer) : EngineHandleBase(pointer) {

    /// <summary>Waits for the deals being solved, and fails the ones still waiting.</summary>
    protected override bool ReleaseHandle() => NativeMethods.cdb_close_host(handle) == NativeMethods.Ok;
}


internal sealed class SystemHandle(nint pointer) : EngineHandleBase(pointer) {

    protected override bool ReleaseHandle() => NativeMethods.cdb_close_system(handle) == NativeMethods.Ok;
}


internal sealed class EngineHandle(nint pointer) : EngineHandleBase(pointer) {

    protected override bool ReleaseHandle() => NativeMethods.cdb_close_engine(handle) == NativeMethods.Ok;
}


internal abstract class EngineHandleBase : SafeHandle {

    public override bool IsInvalid => handle == 0;


    protected EngineHandleBase(nint pointer) : base(0, ownsHandle: true) {
        SetHandle(pointer);
    }
}
