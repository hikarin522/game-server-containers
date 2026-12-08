using System.Diagnostics;
using System.Runtime.InteropServices;
using Microsoft.Extensions.Options;

namespace GameServerContainers.Launchers;

internal sealed class SignalShutdownLauncher(IOptions<ProtonLaunchConfiguration> options, ProtonRuntime runtime)
{
    private const string Proton = "/opt/proton";
    private const string Wine = Proton + "/files/lib/wine/x86_64-unix/wine";
    private static readonly TimeSpan StopTimeout = TimeSpan.FromSeconds(45);
    private static readonly TimeSpan HelperTimeout = TimeSpan.FromSeconds(15);

    public async Task<int> RunAsync(string[] commandArguments)
    {
        var configuration = options.Value;
        if (configuration.InitialSaveDirectory is { } saveDirectory)
        {
            Directory.CreateDirectory(saveDirectory);
        }

        var arguments = commandArguments.Length == 0 ? ProtonSettings.PrepareArguments(configuration) : commandArguments;
        using var stop = new CancellationTokenSource();
        using var terminate = PosixSignalRegistration.Create(PosixSignal.SIGTERM, RequestStop);
        using var interrupt = PosixSignalRegistration.Create(PosixSignal.SIGINT, RequestStop);
        using var display = ProtonRuntime.StartDisplay();
        try
        {
            var compatData = runtime.PrepareSteamEnvironment(configuration.MachineIdPath);
            var displayName = await ProtonRuntime.WaitForDisplayAsync(display, stop.Token);

            stop.Token.ThrowIfCancellationRequested();
            using var proton = runtime.StartGame(configuration.Executable, configuration.WorkingDirectory, displayName, arguments);
            try
            {
                var exited = proton.WaitForExitAsync();
                try
                {
                    await exited.WaitAsync(stop.Token);
                    return proton.ExitCode;
                }
                catch (OperationCanceledException) when (stop.IsCancellationRequested)
                {
                    // 通常停止では Wine のセッション終了を要求し、ゲームと Wine の終了を両方確認する。
                }

                var shutdown = new ProcessStartInfo(Wine + "-preloader")
                {
                    ArgumentList = { Wine, @"C:\windows\system32\wineboot.exe", "--end-session", "--shutdown" },
                };
                shutdown.Environment["LD_LIBRARY_PATH"] = Proton + "/files/lib";
                shutdown.Environment["WINELOADERNOEXEC"] = "1";
                await RunWineHelperAsync(shutdown, compatData, displayName);
                await exited.WaitAsync(StopTimeout);
                if (proton.ExitCode != 0)
                {
                    Console.Error.WriteLine($"ゲームの終了に失敗しました (Proton exit={proton.ExitCode})");
                    return proton.ExitCode;
                }

                var wait = new ProcessStartInfo(Proton + "/files/bin/wineserver")
                {
                    ArgumentList = { "-w" },
                };
                await RunWineHelperAsync(wait, compatData, displayName);
                Console.WriteLine("Wine の通常終了を確認しました");
                return 0;
            }
            finally
            {
                LinuxProcess.TerminateAndWait(proton, HelperTimeout);
            }
        }
        catch (OperationCanceledException) when (stop.IsCancellationRequested)
        {
            Console.Error.WriteLine("ゲームの起動中に停止を要求されました");
            return 1;
        }
        finally
        {
            LinuxProcess.TerminateAndWait(display, HelperTimeout);
        }

        void RequestStop(PosixSignalContext context)
        {
            context.Cancel = true;
            stop.Cancel();
        }
    }

    private async Task RunWineHelperAsync(ProcessStartInfo start, string compatibilityData, string display)
    {
        runtime.ConfigureWineEnvironment(start, compatibilityData, display);
        start.Environment["WINEDEBUG"] = "-all";
        using var timeout = new CancellationTokenSource(HelperTimeout);
        var status = await Process.RunAsync(start, timeout.Token);
        if (status.Canceled)
        {
            throw new TimeoutException("Wine の停止補助処理が時間内に終了しませんでした");
        }

        if (status.ExitCode != 0)
        {
            throw new InvalidOperationException($"Wine の停止補助処理に失敗しました (exit={status.ExitCode})");
        }
    }
}
