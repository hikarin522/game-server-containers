using System.ComponentModel;
using System.Diagnostics;
using System.Runtime.InteropServices;

namespace GameServerContainers.Launchers;

internal static partial class LinuxProcess
{
    private const int NoSuchProcess = 3;
    private const int Terminate = 15;

    public static void TerminateAndWait(Process? process, TimeSpan gracePeriod)
    {
        if (process is not null && !process.HasExited && SendTerminate(process.Id) && !process.WaitForExit(gracePeriod))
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

    private static bool SendTerminate(int pid)
    {
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(pid);
        if (Kill(pid, Terminate) == 0)
        {
            return true;
        }

        var error = Marshal.GetLastPInvokeError();
        if (error == NoSuchProcess)
        {
            return false;
        }

        throw new Win32Exception(error, "ゲームプロセスに停止シグナルを送れません");
    }

    [LibraryImport("libc.so.6", EntryPoint = "kill", SetLastError = true)]
    private static partial int Kill(int pid, int signal);
}
