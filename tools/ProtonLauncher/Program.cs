using System.ComponentModel;
using System.Runtime.Versioning;
using System.Text.Json;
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
        var configuration = ProtonLaunchConfiguration.Load();
        if (configuration.InitialSaveDirectory is { } saveDirectory)
        {
            Directory.CreateDirectory(saveDirectory);
        }

        var arguments = context.EscapedArguments.Length == 0
            ? ProtonSettings.PrepareArguments(configuration)
            : context.EscapedArguments.ToArray();
        return await SignalShutdownLauncher.RunAsync(configuration, arguments);
    }
    catch (Exception error) when (error is IOException or UnauthorizedAccessException or ArgumentException
        or InvalidOperationException or Win32Exception or TimeoutException or JsonException)
    {
        Console.Error.WriteLine(error.Message);
        return 1;
    }
}
