using System.Diagnostics;
using System.Runtime.InteropServices;

namespace GameServerContainers.Launchers;

internal static class LinuxProcess
{
    public static void TerminateAndWait(Process? process, TimeSpan gracePeriod)
    {
        if (process is not null && !process.HasExited && process.Signal(PosixSignal.SIGTERM) && !process.WaitForExit(gracePeriod))
        {
            KillAndWait(process);
        }
    }

    public static void KillAndWait(Process process)
    {
        try
        {
            process.Kill();
        }
        catch (InvalidOperationException) when (process.HasExited)
        {
            // 強制終了の直前に子プロセスが終了した。
        }

        process.WaitForExit();
    }
}
