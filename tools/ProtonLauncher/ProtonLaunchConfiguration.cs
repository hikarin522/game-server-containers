using System.Text.Json;
using System.Text.Json.Serialization;

namespace GameServerContainers.Launchers;

internal sealed class ProtonLaunchConfiguration
{
    private const string ConfigurationPath = "/opt/proton-launcher/launcher.json";

    public required string Executable { get; init; }
    public required string WorkingDirectory { get; init; }
    public required string MachineIdPath { get; init; }
    public required string[] Arguments { get; init; }
    public string? InitialSaveDirectory { get; init; }
    public IniArgument? IniArgument { get; init; }

    public static ProtonLaunchConfiguration Load()
    {
        using var stream = File.OpenRead(ConfigurationPath);
        var configuration = JsonSerializer.Deserialize(stream, ProtonLaunchJsonContext.Default.ProtonLaunchConfiguration)
            ?? throw new InvalidOperationException("Proton ランチャーの設定が空です");
        if (!Path.IsPathFullyQualified(configuration.Executable)
            || !Path.IsPathFullyQualified(configuration.WorkingDirectory)
            || !Path.IsPathFullyQualified(configuration.MachineIdPath)
            || (configuration.InitialSaveDirectory is { } saveDirectory && !Path.IsPathFullyQualified(saveDirectory))
            || (configuration.IniArgument is { } ini && !Path.IsPathFullyQualified(ini.Path))
            || configuration.Arguments.Any(static argument => argument is null))
        {
            throw new InvalidOperationException("Proton ランチャーのパスまたは起動引数が不正です");
        }

        return configuration;
    }
}

internal sealed record IniArgument(string Path, string Section, string Key, string Placeholder, string DefaultValue);

[JsonSourceGenerationOptions(PropertyNamingPolicy = JsonKnownNamingPolicy.CamelCase, RespectNullableAnnotations = true)]
[JsonSerializable(typeof(ProtonLaunchConfiguration))]
internal sealed partial class ProtonLaunchJsonContext : JsonSerializerContext;
