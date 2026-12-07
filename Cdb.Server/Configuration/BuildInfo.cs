using System.Reflection;

namespace Cdb.Server.Configuration;

/// <summary>
/// The build configuration, resolved once here so nothing else needs a <c>#if</c>. The value is also handed to the client,
/// which keeps developer-only commands out of a deployed build without the front end knowing how the server was compiled.
/// </summary>
public static class BuildInfo {

#if DEBUG
    public const bool IsDebug = true;
#else
    public const bool IsDebug = false;
#endif

    /// <summary>
    /// The MSBuild configuration this assembly was compiled in (<c>Debug</c>, <c>Release</c>), as the SDK stamps it into
    /// <see cref="AssemblyConfigurationAttribute"/>. It names the <c>appsettings.{Configuration}.json</c> file the server loads.
    /// </summary>
    public static string Configuration { get; } =
        typeof(BuildInfo).Assembly.GetCustomAttribute<AssemblyConfigurationAttribute>()?.Configuration is { Length: > 0 } configuration
            ? configuration
            : IsDebug ? "Debug" : "Release";
}
