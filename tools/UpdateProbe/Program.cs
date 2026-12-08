using System.Text.Json;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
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
    var settings = new ConfigurationManager();
    foreach (var key in new[] { "kind", "appId", "branch", "linkType", "urlPattern", "channel" })
    {
        // レシピのキーは大文字小文字を区別し、既知の項目は文字列または null に限る。
        if (recipe.RootElement.TryGetProperty(key, out var property))
        {
            settings[key] = property.GetString();
        }
    }

    using var services = new ServiceCollection()
        .AddSingleton<IConfiguration>(_ => settings)
        .AddSingleton<GameUpdateMetadata>()
        .BuildServiceProvider();
    var metadata = services.GetRequiredService<GameUpdateMetadata>();
    var result = metadata.Parse(File.ReadAllText(metadataFile), version);
    Console.WriteLine(JsonSerializer.Serialize(result.ToOutput(), ProbeJsonContext.Default.ProbeOutput));
}
