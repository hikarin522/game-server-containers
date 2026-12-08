using System.Globalization;
using System.Text.Json;
using System.Text.RegularExpressions;
using Microsoft.Extensions.Configuration;

namespace GameServerContainers.Images;

internal sealed partial class GameUpdateMetadata(IConfiguration recipe)
{
    // TODO 推定: metadata 用の上限。ゲーム本体を誤って読まず、上流応答変更は明示的に失敗させる。
    private const int MaxMetadataCharacters = 8 * 1024 * 1024;
    private static readonly TimeSpan MatchTimeout = TimeSpan.FromSeconds(1);

    internal GameUpdateObservation Parse(string body, string version)
    {
        if (body.Length == 0 || body.Length > MaxMetadataCharacters)
        {
            throw new InvalidDataException("更新 metadata が空か上限を超えた");
        }

        var kind = recipe["kind"];
        if (kind == "steam-public")
        {
            return Steam(body, new SteamAppId(recipe["appId"] ?? ""), recipe["branch"] ?? "");
        }

        using var json = JsonDocument.Parse(body);
        return kind switch
        {
            "minecraft-release" => Minecraft(json.RootElement, version),
            "paper-build" => Paper(json.RootElement, version, recipe["channel"] ?? ""),
            "official-links" => OfficialLinks(json.RootElement, recipe["linkType"] ?? "", recipe["urlPattern"] ?? ""),
            _ => throw new InvalidDataException("未知の更新 metadata 形式"),
        };
    }

    private static GameUpdateObservation Minecraft(JsonElement root, string requested)
    {
        var version = requested == "LATEST" ? root.GetProperty("latest").GetProperty("release").GetString() : requested;
        if (version is null || !Version().IsMatch(version))
        {
            throw new InvalidDataException("Minecraft の要求版・最新正式版が不正");
        }

        var matches = root.GetProperty("versions").EnumerateArray().Where(entry => entry.GetProperty("id").GetString() == version).ToArray();
        if (matches.Length != 1 || matches[0].GetProperty("type").GetString() != "release" || !Https(matches[0].GetProperty("url").GetString()))
        {
            throw new InvalidDataException("Minecraft の正式版を一意に確認できない");
        }

        return new GameUpdateObservation(new SourceVersion("vanilla:" + version), version, DownloadUrl: matches[0].GetProperty("url").GetString()!);
    }

    private static GameUpdateObservation Paper(JsonElement root, string version, string channel)
    {
        if (!Version().IsMatch(version) || channel.Length == 0 || root.ValueKind != JsonValueKind.Array)
        {
            throw new InvalidDataException("Paper の応答・版・channel が不正");
        }

        var builds = root.EnumerateArray()
            .Where(entry => entry.GetProperty("channel").GetString() == channel)
            .Select(entry => (Id: new PaperBuildId(entry.GetProperty("id").GetInt64()), Entry: entry))
            .ToArray();
        if (builds.Length == 0)
        {
            throw new InvalidDataException("要求版の安定 build が無い。別版へ切り替えない");
        }

        if (builds.DistinctBy(build => build.Id).Count() != builds.Length)
        {
            throw new InvalidDataException("Paper build 番号が不正か重複している");
        }

        var (build, latest) = builds.MaxBy(entry => entry.Id.AsPrimitive());
        var buildNumber = build.AsPrimitive().ToString(CultureInfo.InvariantCulture);
        var url = latest.GetProperty("downloads").GetProperty("server:default").GetProperty("url").GetString();
        if (!Https(url) || !url!.EndsWith($"-{version}-{buildNumber}.jar", StringComparison.Ordinal))
        {
            throw new InvalidDataException("Paper build と download URL が一致しない");
        }

        return new GameUpdateObservation(new SourceVersion($"paper:{version}:{buildNumber}"), version, DownloadUrl: url, BuildId: build);
    }

    private static GameUpdateObservation OfficialLinks(JsonElement root, string linkType, string pattern)
    {
        if (linkType.Length == 0 || pattern.Length == 0)
        {
            throw new InvalidDataException("公式リンクのレシピが無い");
        }

        var matches = root.GetProperty("result").GetProperty("links").EnumerateArray().Where(link => link.GetProperty("downloadType").GetString() == linkType).ToArray();
        if (matches.Length != 1)
        {
            throw new InvalidDataException("公式リンクを一意に確認できない");
        }

        var url = matches[0].GetProperty("downloadUrl").GetString();
        if (!Https(url))
        {
            throw new InvalidDataException("公式 download URL が不正");
        }

        var match = Regex.Match(url!, pattern, RegexOptions.CultureInvariant, MatchTimeout);
        var version = match.Success && match.Groups.Count > 1 ? match.Groups[1].Value : "";
        if (!Version().IsMatch(version))
        {
            throw new InvalidDataException("公式 download URL から版を確認できない");
        }

        return new GameUpdateObservation(new SourceVersion("official-zip:" + version), version, DownloadUrl: url!);
    }

    private static GameUpdateObservation Steam(string body, SteamAppId appId, string branch)
    {
        if (!Branch().IsMatch(branch))
        {
            throw new InvalidDataException("Steam app / branch が不正");
        }

        body = Ansi().Replace(body, "");
        var matches = Regex.Matches(body, "(?m)^\"" + appId.AsPrimitive() + "\"\\s*\\{", RegexOptions.CultureInvariant, MatchTimeout);
        if (matches.Count != 1)
        {
            throw new InvalidDataException("Steam appinfo が空・未知・重複している");
        }

        var offset = matches[0].Index + matches[0].Length - 1;
        var data = ReadObject(body, ref offset, 0);
        var depots = Object(data, "depots");
        var branches = Object(depots, "branches");
        var selected = Object(branches, branch);
        var build = new SteamBuildId(selected.GetValueOrDefault("buildid") as string ?? "");
        return new GameUpdateObservation(new SourceVersion($"steam:{branch}:{build.AsPrimitive()}"), SteamBuildId: build);
    }

    private static Dictionary<string, object> Object(Dictionary<string, object> parent, string key) =>
        parent.GetValueOrDefault(key) as Dictionary<string, object> ?? throw new InvalidDataException("Steam metadata の必要な項目が無い");

    private static Dictionary<string, object> ReadObject(string text, ref int offset, int depth)
    {
        if (depth > 64 || offset >= text.Length || text[offset++] != '{')
        {
            throw new InvalidDataException("Steam metadata の構造が不正");
        }

        var result = new Dictionary<string, object>(StringComparer.Ordinal);
        while (true)
        {
            Space(text, ref offset);
            if (offset >= text.Length)
            {
                throw new InvalidDataException("Steam metadata が途中で切れている");
            }

            if (text[offset] == '}') { offset++; return result; }
            var key = Quoted(text, ref offset);
            Space(text, ref offset);
            object value = offset < text.Length && text[offset] == '{' ? ReadObject(text, ref offset, depth + 1) : Quoted(text, ref offset);
            if (!result.TryAdd(key, value))
            {
                throw new InvalidDataException("Steam metadata のキーが重複している");
            }
        }
    }

    private static string Quoted(string text, ref int offset)
    {
        if (offset >= text.Length || text[offset++] != '"')
        {
            throw new InvalidDataException("Steam metadata の文字列が不正");
        }

        var result = new System.Text.StringBuilder();
        while (offset < text.Length)
        {
            var value = text[offset++];
            if (value == '"')
            {
                return result.ToString();
            }

            if (value == '\\')
            {
                if (offset >= text.Length)
                {
                    break;
                }

                value = text[offset++];
            }
            result.Append(value);
        }
        throw new InvalidDataException("Steam metadata の文字列が途中で切れている");
    }

    private static void Space(string text, ref int offset)
    {
        while (offset < text.Length && char.IsWhiteSpace(text[offset]))
        {
            offset++;
        }
    }
    private static bool Https(string? value) => Uri.TryCreate(value, UriKind.Absolute, out var uri) && uri.Scheme == "https" && string.IsNullOrEmpty(uri.UserInfo);
    [GeneratedRegex("^[A-Za-z0-9._+-]+\\z")]
    private static partial Regex Version();
    [GeneratedRegex("^[A-Za-z0-9_-]+\\z")]
    private static partial Regex Branch();
    [GeneratedRegex("\\x1b\\[[0-9;]*m")]
    private static partial Regex Ansi();
}
