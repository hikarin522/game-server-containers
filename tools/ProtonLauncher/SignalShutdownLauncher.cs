using System.Diagnostics;
using System.Runtime.InteropServices;

namespace GameServerContainers.Launchers;

internal static class SignalShutdownLauncher
{
    private const string Proton = "/opt/proton";
    private const string Wine = Proton + "/files/lib/wine/x86_64-unix/wine";
    private static readonly TimeSpan StopTimeout = TimeSpan.FromSeconds(45);
    private static readonly TimeSpan HelperTimeout = TimeSpan.FromSeconds(15);

    public static async Task<int> RunAsync(ProtonLaunchConfiguration configuration, IReadOnlyList<string> arguments)
    {
        using var stop = new CancellationTokenSource();
        using var terminate = PosixSignalRegistration.Create(PosixSignal.SIGTERM, RequestStop);
        using var interrupt = PosixSignalRegistration.Create(PosixSignal.SIGINT, RequestStop);
        using var display = ProtonRuntime.StartDisplay();
        try
        {
            var compatData = ProtonRuntime.PrepareSteamEnvironment(configuration.MachineIdPath);
            var displayName = await ProtonRuntime.WaitForDisplayAsync(display, stop.Token);

            stop.Token.ThrowIfCancellationRequested();
            using var proton = ProtonRuntime.StartGame(configuration.Executable, configuration.WorkingDirectory, displayName, arguments);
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

    private static async Task RunWineHelperAsync(ProcessStartInfo start, string compatibilityData, string display)
    {
        ProtonRuntime.ConfigureWineEnvironment(start, compatibilityData, display);
        start.Environment["WINEDEBUG"] = "-all";
        using var process = Process.Start(start)!;
        try
        {
            await process.WaitForExitAsync().WaitAsync(HelperTimeout);
            if (process.ExitCode != 0)
            {
                throw new InvalidOperationException($"Wine の停止補助処理に失敗しました (exit={process.ExitCode})");
            }
        }
        finally
        {
            LinuxProcess.TerminateAndWait(process, HelperTimeout);
        }
    }
}
