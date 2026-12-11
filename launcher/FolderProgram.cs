using System;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

internal static class FolderProgram
{
    private const string Scheme = "codeuniverse-folder";
    private const string Choose = Scheme + ":choose";
    private const string Caption = "Code Universe のフォルダー接続";

    [STAThread]
    private static int Main(string[] args)
    {
        string directory = AppDomain.CurrentDomain.BaseDirectory;
        try
        {
            Console.OutputEncoding = new UTF8Encoding(false);
            if (args.Length == 1 && args[0] == "--register-browser")
            {
                RegisterBrowser();
                return 0;
            }

            if (args.Length != 0 && (args.Length != 1 || args[0] != Choose))
                return 2;

            if (!File.Exists(Path.Combine(directory, ".env")) || !File.Exists(Path.Combine(directory, "compose.yaml")))
                throw new LauncherError("CodeUniverse.exe を起動したあと、フォルダーを選んでください。");

            string selected = WindowsFolderDialog.Choose();
            if (selected == null) return 0;

            Console.WriteLine("フォルダーを読み取り専用で接続しています…");
            Docker docker = Docker.Find(directory);
            FolderConnections.Entry entry;
            using (var mutex = new Mutex(false, Program.MutexName(directory) + "-FolderConnection"))
            {
                bool acquired;
                try { acquired = mutex.WaitOne(0); }
                catch (AbandonedMutexException) { acquired = true; }
                if (!acquired)
                    throw new LauncherError("別のフォルダー接続処理が進行中です。完了後に再実行してください。");

                try { entry = new FolderConnections(directory, docker).Connect(selected); }
                finally { mutex.ReleaseMutex(); }
            }

            Uri address = Startup.UrlFor(docker.Compose("Web ポートの確認", 20, "port", "web", "3000"));
            if (!Startup.WaitForWeb(address))
                throw new LauncherError("フォルダーを接続しました。Windows からアプリに接続できる状態を確認してください。");

            Uri page = new Uri(address, "projects/new?input=folder&windows_folder_id=" + entry.Id);
            using (Process.Start(new ProcessStartInfo(page.AbsoluteUri) { UseShellExecute = true })) { }

            if (!Program.IsRunning(directory))
                docker.KeepWslRunning();
            return 0;
        }
        catch (LauncherError error)
        {
            MessageBox.Show(error.Message, Caption, MessageBoxButtons.OK, MessageBoxIcon.Warning);
            return 1;
        }
        catch (Exception)
        {
            MessageBox.Show("フォルダー接続の処理を完了できませんでした。", Caption, MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }

    private static void RegisterBrowser()
    {
        const string keyPath = @"Software\Classes\" + Scheme;
        // The command has no URL placeholder. Web pages cannot pass paths or
        // any other arguments to the folder chooser.
        string command = "\"" + Application.ExecutablePath + "\" " + Choose;
        using (RegistryKey previous = Registry.CurrentUser.OpenSubKey(keyPath + @"\shell\open\command"))
        {
            if (previous != null && !string.Equals(previous.GetValue("") as string, command, StringComparison.OrdinalIgnoreCase))
                throw new LauncherError("別の Code Universe が Windows のフォルダー選択に登録されています。");
        }
        using (RegistryKey protocol = Registry.CurrentUser.CreateSubKey(keyPath))
        {
            protocol.SetValue("", "URL:Code Universe Folder", RegistryValueKind.String);
            protocol.SetValue("URL Protocol", "", RegistryValueKind.String);
            using (RegistryKey launch = protocol.CreateSubKey(@"shell\open\command"))
                launch.SetValue("", command, RegistryValueKind.String);
        }
        Console.WriteLine("Windows のフォルダー選択をブラウザーに登録しました。");
    }
}
