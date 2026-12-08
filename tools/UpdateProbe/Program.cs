using System.Text.Json;
using GameServerContainers.Images;

// 取得した公開 metadata とレシピを受け取り、確認できた上流版だけを返す。
if (args.Length != 3)
{
    throw new ArgumentException("metadata ファイル・レシピ JSON・要求版を指定してください");
}

using var recipe = JsonDocument.Parse(args[1]);
var probe = recipe.RootElement;
string Setting(string name) => probe.TryGetProperty(name, out var value) ? value.GetString() ?? "" : "";
var result = GameUpdateMetadata.Parse(
    Setting("kind"), File.ReadAllText(args[0]), args[2], Setting("appId"),
    Setting("branch"), Setting("linkType"), Setting("urlPattern"), Setting("channel"));
Console.WriteLine(JsonSerializer.Serialize(result, JsonSerializerOptions.Web));
