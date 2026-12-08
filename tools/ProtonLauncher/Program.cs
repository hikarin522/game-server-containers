using System.ComponentModel;
using System.Runtime.Versioning;
using System.Text.Json;
using GameServerContainers.Launchers;

[assembly: SupportedOSPlatform("linux")]

try
{
    var configuration = ProtonLaunchConfiguration.Load();
    if (configuration.InitialSaveDirectory is { } saveDirectory)
    {
        Directory.CreateDirectory(saveDirectory);
    }

    var arguments = args.Length == 0 ? ProtonSettings.PrepareArguments(configuration) : args;
    return await SignalShutdownLauncher.RunAsync(configuration, arguments);
}
catch (Exception error) when (error is IOException or UnauthorizedAccessException or ArgumentException
    or InvalidOperationException or Win32Exception or TimeoutException or JsonException)
{
    Console.Error.WriteLine(error.Message);
    return 1;
}
