namespace GameServerContainers.Launchers;

internal sealed class ProtonLaunchConfiguration
{
    public string Executable { get; set; } = "";
    public string WorkingDirectory { get; set; } = "";
    public string MachineIdPath { get; set; } = "";
    public string[]? Arguments { get; set; }
    public string? InitialSaveDirectory { get; set; }
    public IniArgument? IniArgument { get; set; }

    public bool IsValid() =>
        AbsolutePath.IsValid(Executable) && AbsolutePath.IsValid(WorkingDirectory)
        && AbsolutePath.IsValid(MachineIdPath) && Arguments is not null
        && Arguments.All(static argument => argument is not null)
        && (InitialSaveDirectory is null || AbsolutePath.IsValid(InitialSaveDirectory))
        && (IniArgument is null || IniArgument.IsValid());
}

internal sealed class IniArgument
{
    public string Path { get; set; } = "";
    public string Section { get; set; } = "";
    public string Key { get; set; } = "";
    public string Placeholder { get; set; } = "";
    public string DefaultValue { get; set; } = "";

    public bool IsValid() => AbsolutePath.IsValid(Path)
        && !string.IsNullOrEmpty(Section) && !string.IsNullOrEmpty(Key) && !string.IsNullOrEmpty(Placeholder);
}

internal sealed class SteamRuntimePaths
{
    public string Home { get; set; } = "";
    public string ClientInstallPath { get; set; } = "";
    public string CompatibilityDataPath { get; set; } = "";

    public bool IsValid() => AbsolutePath.IsValid(Home)
        && AbsolutePath.IsValid(ClientInstallPath) && AbsolutePath.IsValid(CompatibilityDataPath);
}

internal static class AbsolutePath
{
    public static bool IsValid(string? value) => !string.IsNullOrEmpty(value) && Path.IsPathFullyQualified(value);
}
