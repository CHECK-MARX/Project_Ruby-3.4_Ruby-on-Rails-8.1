using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;

internal sealed class Docker
{
    private readonly string executable;
    private readonly string directory;
    private readonly string[] prefix;

    internal Docker(string executable, string directory, params string[] prefix)
    {
        this.executable = executable;
        this.directory = directory;
        this.prefix = prefix;
    }

    internal static Docker Find(string directory)
    {
        string wsl = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), "wsl.exe");
        if (File.Exists(wsl))
        {
            var linux = new Docker(wsl, directory, "--exec", "docker", "--host", "unix:///var/run/docker.sock");
            if (linux.IsReady(40))
                return linux;
        }

        string desktop = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "Docker", "Docker");
        string windowsCli = WindowsCli(desktop);
        var candidates = new List<Docker>();

        if (windowsCli != null)
        {
            candidates.Add(new Docker(windowsCli, directory, "--host", "npipe:////./pipe/docker_engine"));
            candidates.Add(new Docker(windowsCli, directory, "--host", "npipe:////./pipe/dockerDesktopLinuxEngine"));
        }

        Docker ready = candidates.FirstOrDefault(candidate => candidate.IsReady(8));
        if (ready != null)
            return ready;

        throw new LauncherError("Linux コンテナーを実行できる Docker と Compose が見つかりません。既定の WSL 2 ディストリビューションで Docker Engine を起動し、再実行してください。セットアップは README.md を参照してください。");
    }

    private static string WindowsCli(string desktop)
    {
        string installed = Path.Combine(desktop, "resources", "bin", "docker.exe");
        if (File.Exists(installed))
            return installed;

        foreach (string entry in (Environment.GetEnvironmentVariable("PATH") ?? "").Split(';'))
        {
            string path = entry.Trim().Trim('"');
            if (path.Length < 3 || path[1] != ':' || (path[2] != '\\' && path[2] != '/'))
                continue;

            try
            {
                string command = Path.Combine(path, "docker.exe");
                if (File.Exists(command))
                    return command;
            }
            catch (ArgumentException) { }
        }

        return null;
    }

    private bool IsReady(int startupTimeout)
    {
        string output;
        return TryRun(out output, startupTimeout, "info", "--format", "{{.OSType}}")
            && output.Trim() == "linux"
            && TryRun(out output, 8, "compose", "version", "--short");
    }

    internal bool TryRun(out string output, int seconds, params string[] arguments)
    {
        try
        {
            return Run(false, seconds, arguments, out output) == 0;
        }
        catch (System.ComponentModel.Win32Exception)
        {
            output = "";
            return false;
        }
    }

    internal string Command(string phase, int seconds, params string[] arguments)
    {
        string output;
        int status = Run(false, seconds, arguments, out output);
        if (status != 0)
            throw new LauncherError(phase + "に失敗しました（終了コード " + status + "）。");
        return output;
    }

    internal string Compose(string phase, int seconds, params string[] arguments)
    {
        return Command(phase, seconds, ComposeArguments(arguments));
    }

    internal void ComposeInteractive(string phase, params string[] arguments)
    {
        string unused;
        if (Run(true, 0, ComposeArguments(arguments), out unused) != 0)
            throw new LauncherError(phase + "に失敗しました。");
    }

    internal void KeepWslRunning()
    {
        if (!string.Equals(Path.GetFileName(executable), "wsl.exe", StringComparison.OrdinalIgnoreCase))
            return;

        Console.WriteLine("Code Universe の利用中は、WSL を維持するためにこのウィンドウを開いたままにしてください。");
        var wsl = new Docker(executable, directory, "--exec", "sleep", "infinity");
        string unused;
        wsl.Run(true, 0, new string[0], out unused);
    }

    internal string FolderPath(string windowsPath)
    {
        if (!string.Equals(Path.GetFileName(executable), "wsl.exe", StringComparison.OrdinalIgnoreCase))
            return windowsPath;

        var wsl = new Docker(executable, directory, "--exec", "wslpath");
        string path = wsl.Command("Windows フォルダーの確認", 20, "-a", "-u", windowsPath).TrimEnd('\r', '\n');
        if (!path.StartsWith("/", StringComparison.Ordinal) || path.Any(char.IsControl))
            throw new LauncherError("選択したフォルダーを WSL から参照できません。");
        return path;
    }

    private string[] ComposeArguments(string[] arguments)
    {
        var options = new List<string> { "compose", "--project-name", "code-universe", "--env-file", ".env", "-f", "compose.yaml" };
        if (File.Exists(Path.Combine(directory, FolderConnections.ConfigFile)))
            options.AddRange(new[] { "-f", FolderConnections.ConfigFile });
        return options.Concat(arguments).ToArray();
    }

    private int Run(bool interactive, int seconds, string[] arguments, out string output)
    {
        var startInfo = new ProcessStartInfo(executable, string.Join(" ", prefix.Concat(arguments).Select(Quote)))
        {
            WorkingDirectory = directory,
            UseShellExecute = false,
            RedirectStandardInput = !interactive,
            RedirectStandardOutput = !interactive,
            RedirectStandardError = !interactive
        };
        startInfo.EnvironmentVariables.Remove("DOCKER_HOST");
        startInfo.EnvironmentVariables.Remove("DOCKER_CONTEXT");
        startInfo.EnvironmentVariables.Remove("CODE_UNIVERSE_ADMIN_PASSWORD");

        using (Process process = Process.Start(startInfo))
        {
            output = "";
            if (interactive)
            {
                process.WaitForExit();
                return process.ExitCode;
            }

            var stdout = new StringBuilder();
            process.OutputDataReceived += (sender, args) => { if (args.Data != null) stdout.AppendLine(args.Data); };
            process.ErrorDataReceived += (sender, args) => { };
            process.BeginOutputReadLine();
            process.BeginErrorReadLine();
            process.StandardInput.Close();
            if (!process.WaitForExit(seconds * 1000))
            {
                try { process.Kill(); }
                catch (InvalidOperationException) { }
                return 124;
            }

            process.WaitForExit();
            output = stdout.ToString();
            return process.ExitCode;
        }
    }

    // Quote one argument according to the Windows process argument parsing rules.
    internal static string Quote(string argument)
    {
        if (argument.Length > 0 && argument.IndexOf('"') < 0 && !argument.Any(char.IsWhiteSpace))
            return argument;

        var quoted = new StringBuilder("\"");
        int slashes = 0;
        foreach (char character in argument)
        {
            if (character == '\\')
            {
                slashes++;
                continue;
            }

            if (character == '"')
                quoted.Append('\\', slashes + 1);
            quoted.Append('\\', slashes).Append(character);
            slashes = 0;
        }

        return quoted.Append('\\', slashes * 2).Append('"').ToString();
    }
}
