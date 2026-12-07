using System.Reflection;

namespace Cdb.Server.Configuration;

public static class BuildInfo {

#if DEBUG
    public const bool IsDebug = true;
#else
    public const bool IsDebug = false;
#endif

    // MSBuild configuration (Debug/Release), stamped into the assembly by the SDK.
    public static string Configuration { get; } = typeof(BuildInfo).Assembly.GetCustomAttribute<AssemblyConfigurationAttribute>()!.Configuration;
}
