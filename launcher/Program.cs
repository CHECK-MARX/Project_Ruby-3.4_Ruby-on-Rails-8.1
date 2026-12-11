using System;
using System.Diagnostics;
using System.IO;
using System.Security.Cryptography;
using System.Text;
using System.Threading;

internal static class Program
{
    private static int Main()
    {
        string directory = AppDomain.CurrentDomain.BaseDirectory;

        try
        {
            Console.OutputEncoding = new UTF8Encoding(false);
            if (!Console.IsOutputRedirected)
                Console.Title = "Code Universe";

            if (!File.Exists(Path.Combine(directory, "compose.yaml")))
                throw new LauncherError("CodeUniverse.exe を compose.yaml と同じフォルダーに置いて起動してください。");

            using (var mutex = new Mutex(false, MutexName(directory)))
            {
                bool acquired;
                try { acquired = mutex.WaitOne(0); }
                catch (AbandonedMutexException) { acquired = true; }

                if (!acquired)
                    throw new LauncherError("このフォルダーの Code Universe は別のウィンドウで起動処理中です。");

                try
                {
                    Console.WriteLine("Docker を確認しています…");
                    Docker docker = Docker.Find(directory);
                    var startup = new Startup(directory, docker);
                    Uri address = startup.Start();
                    Console.WriteLine(address.AbsoluteUri);
                    if (!Startup.WaitForWeb(address))
                        throw new LauncherError("コンテナーは起動しましたが、Windows から Web 画面に接続できませんでした。.env のローカル接続設定や WSL のポート転送を確認してください。");

                    var browserStart = new ProcessStartInfo(address.AbsoluteUri) { UseShellExecute = true };
                    using (Process.Start(browserStart)) { }
                    docker.KeepWslRunning();
                    return 0;
                }
                finally
                {
                    mutex.ReleaseMutex();
                }
            }
        }
        catch (LauncherError error)
        {
            Console.Error.WriteLine(error.Message);
        }
        catch (IOException)
        {
            Console.Error.WriteLine("設定ファイルを読み書きできません。プロジェクトの保存先と書き込み権限を確認してください。");
        }
        catch (UnauthorizedAccessException)
        {
            Console.Error.WriteLine("プロジェクトフォルダーの書き込み権限を確認してください。");
        }
        catch (System.ComponentModel.Win32Exception)
        {
            Console.Error.WriteLine("Docker または既定のブラウザーを起動できませんでした。");
        }

        if (!Console.IsInputRedirected)
        {
            Console.WriteLine("何かキーを押すと閉じます。");
            Console.ReadKey(true);
        }
        return 1;
    }

    internal static bool IsRunning(string directory)
    {
        using (var mutex = new Mutex(false, MutexName(directory)))
        {
            try
            {
                if (!mutex.WaitOne(0)) return true;
            }
            catch (AbandonedMutexException) { }
            mutex.ReleaseMutex();
            return false;
        }
    }

    internal static string MutexName(string directory)
    {
        byte[] path = Encoding.UTF8.GetBytes(directory.ToUpperInvariant());
        using (var hash = SHA256.Create())
            return "CodeUniverse-" + BitConverter.ToString(hash.ComputeHash(path));
    }
}

internal sealed class LauncherError : Exception
{
    internal LauncherError(string message) : base(message) { }
}
