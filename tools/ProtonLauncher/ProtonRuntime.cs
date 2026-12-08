using System.Diagnostics;
using Microsoft.Extensions.Options;

namespace GameServerContainers.Launchers;

internal sealed class ProtonRuntime(IOptions<SteamRuntimePaths> options)
{
    private const string SteamClientLibrary = "/opt/steam-client/steamclient.so";
    private const string ProtonExecutable = "/opt/proton/proton";

    private readonly SteamRuntimePaths paths = options.Value;

    public string PrepareSteamEnvironment(string machineIdPath)
    {
        var home = Directory.CreateDirectory(paths.Home).FullName;
        Directory.CreateDirectory(paths.ClientInstallPath);
        var compatibilityData = Directory.CreateDirectory(paths.CompatibilityDataPath).FullName;
        File.WriteAllText(machineIdPath, Guid.NewGuid().ToString("N") + "\n");

        var steamLibrary = Path.Combine(home, ".steam/sdk64/steamclient.so");
        Directory.CreateDirectory(Path.GetDirectoryName(steamLibrary)!);
        File.Delete(steamLibrary);
        File.CreateSymbolicLink(steamLibrary, SteamClientLibrary);
        return compatibilityData;
    }

    public static Process StartDisplay() => Process.Start(new ProcessStartInfo("/usr/bin/Xvfb")
    {
        ArgumentList = { "-displayfd", "1", "-screen", "0", "1024x768x24", "-nolisten", "tcp" },
        RedirectStandardOutput = true,
    })!;

    public static async Task<string> WaitForDisplayAsync(Process display, CancellationToken cancellationToken)
    {
        // Xvfb は待ち受けを開始すると -displayfd に番号を 1 行書き込む。
        var number = await display.StandardOutput.ReadLineAsync(cancellationToken).AsTask()
            .WaitAsync(TimeSpan.FromSeconds(15), cancellationToken);
        if (string.IsNullOrEmpty(number) || !number.All(char.IsAsciiDigit))
        {
            throw new InvalidOperationException("Xvfb がディスプレイ番号を返しませんでした");
        }

        return ":" + number;
    }

    public Process StartGame(string executable, string workingDirectory, string display, IReadOnlyList<string> arguments)
    {
        var start = new ProcessStartInfo("/usr/bin/python3.12")
        {
            ArgumentList = { ProtonExecutable, "run", executable },
            WorkingDirectory = workingDirectory,
        };
        foreach (var argument in arguments)
        {
            start.ArgumentList.Add(argument);
        }

        ConfigureEnvironment(start, display);
        return Process.Start(start)!;
    }

    private void ConfigureEnvironment(ProcessStartInfo start, string display)
    {
        start.Environment["HOME"] = paths.Home;
        start.Environment["STEAM_COMPAT_CLIENT_INSTALL_PATH"] = paths.ClientInstallPath;
        start.Environment["STEAM_COMPAT_DATA_PATH"] = paths.CompatibilityDataPath;
        start.Environment["DISPLAY"] = display;
    }

    public void ConfigureWineEnvironment(ProcessStartInfo start, string compatibilityData, string display)
    {
        ConfigureEnvironment(start, display);
        start.Environment["WINEPREFIX"] = Path.Combine(compatibilityData, "pfx");
    }
}
