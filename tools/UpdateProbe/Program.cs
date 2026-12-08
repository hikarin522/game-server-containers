using System.Text.Json;
using ConsoleAppFramework;
using GameServerContainers.Images;

// 取得した公開 metadata とレシピを受け取り、確認できた上流版だけを返す。
if (args.Length != 3)
{
    throw new ArgumentException("metadata ファイル・レシピ JSON・要求版を指定してください");
}

ConsoleApp.LogError = Console.Error.WriteLine;
ConsoleApp.Run(args, Probe);
return Environment.ExitCode;

static void Probe([Argument] string metadataFile, [Argument] string recipeJson, [Argument] string version)
{
    using var recipe = JsonDocument.Parse(recipeJson);
    var probe = recipe.RootElement;
    string Setting(string name) => probe.TryGetProperty(name, out var value) ? value.GetString() ?? "" : "";
    var result = GameUpdateMetadata.Parse(
        Setting("kind"), File.ReadAllText(metadataFile), version, Setting("appId"),
        Setting("branch"), Setting("linkType"), Setting("urlPattern"), Setting("channel"));
    Console.WriteLine(JsonSerializer.Serialize(result, JsonSerializerOptions.Web));
}
