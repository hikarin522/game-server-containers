using System.ComponentModel;
using System.Runtime.Versioning;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Options;
using ConsoleAppFramework;
using GameServerContainers.Launchers;

[assembly: SupportedOSPlatform("linux")]

ConsoleApp.LogError = Console.Error.WriteLine;
// ゲーム固有のオプション（--help や -- を含む）は Proton にそのまま渡す。
await ConsoleApp.RunAsync(["--", .. args], RunAsync);
return Environment.ExitCode;

static async Task<int> RunAsync(ConsoleAppContext context)
{
    try
    {
        using var configuration = new ConfigurationManager();
        configuration.AddJsonFile("/opt/proton-launcher/launcher.json", optional: false, reloadOnChange: false);
        configuration.AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["Steam:Home"] = Environment.GetEnvironmentVariable("HOME"),
            ["Steam:ClientInstallPath"] = Environment.GetEnvironmentVariable("STEAM_COMPAT_CLIENT_INSTALL_PATH"),
            ["Steam:CompatibilityDataPath"] = Environment.GetEnvironmentVariable("STEAM_COMPAT_DATA_PATH"),
        });
        configuration.AddEnvironmentVariables("GAME_SERVER_LAUNCHER__");

        var services = new ServiceCollection();
        services.AddOptions<ProtonLaunchConfiguration>()
            .Configure(options => configuration.Bind(options))
            .Validate(options => options.IsValid(), "Proton ランチャーのパスまたは起動引数が不正です");
        services.AddOptions<SteamRuntimePaths>()
            .Configure(paths => configuration.GetSection("Steam").Bind(paths))
            .Validate(paths => paths.IsValid(), "Steam のホーム、クライアント、互換データには絶対パスが必要です");
        services.AddSingleton<ProtonRuntime>();
        services.AddSingleton<SignalShutdownLauncher>();
        using var provider = services.BuildServiceProvider();
        return await provider.GetRequiredService<SignalShutdownLauncher>().RunAsync(context.EscapedArguments.ToArray());
    }
    catch (Exception error) when (error is IOException or UnauthorizedAccessException or ArgumentException
        or InvalidOperationException or Win32Exception or TimeoutException or FormatException or OptionsValidationException)
    {
        Console.Error.WriteLine(error.Message);
        return 1;
    }
}
