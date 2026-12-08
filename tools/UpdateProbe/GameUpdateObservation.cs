using System.Globalization;
using System.Text.Json.Serialization;

namespace GameServerContainers.Images;

internal sealed record GameUpdateObservation(SourceVersion SourceVersion, string GameVersion = "", SteamBuildId? SteamBuildId = null,
    string DownloadUrl = "", PaperBuildId? BuildId = null)
{
    // CLI では未使用の ID を空文字とする。Steam と Paper の build ID は別のフィールドで返す。
    public ProbeOutput ToOutput() => new(SourceVersion.AsPrimitive(), GameVersion, SteamBuildId?.AsPrimitive() ?? "",
        DownloadUrl, BuildId?.AsPrimitive().ToString(CultureInfo.InvariantCulture) ?? "");
}

internal sealed record ProbeOutput(string SourceVersion, string GameVersion, string SteamBuildId, string DownloadUrl, string BuildId);

[JsonSourceGenerationOptions(PropertyNamingPolicy = JsonKnownNamingPolicy.CamelCase)]
[JsonSerializable(typeof(ProbeOutput))]
internal sealed partial class ProbeJsonContext : JsonSerializerContext;
