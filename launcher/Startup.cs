using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Mail;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Web.Script.Serialization;

internal sealed class Startup
{
    private readonly string directory;
    private readonly Docker docker;

    internal Startup(string directory, Docker docker)
    {
        this.directory = directory;
        this.docker = docker;
    }

    internal Uri Start()
    {
        if (!File.Exists(Path.Combine(directory, ".env")))
        {
            string volumes = docker.Command("既存データの確認", 20, "volume", "ls", "--quiet",
                "--filter", "label=com.docker.compose.project=code-universe",
                "--filter", "label=com.docker.compose.volume=postgres_data");
            if (!string.IsNullOrWhiteSpace(volumes))
                throw new LauncherError("既存のデータベースが見つかりました。元の .env をこのフォルダーに戻してから再実行してください。");

            Console.WriteLine("初回起動の設定を作成しています…");
            WriteInitialSettings(directory);
        }
        Directory.CreateDirectory(Path.Combine(directory, "repos"));
        new FolderConnections(directory, docker).RefreshAvailableFolders();
        string config = docker.Compose("Compose 設定の確認", 25, "config", "--format", "json");
        string image = WebImage(config);

        string ignored;
        if (!docker.TryRun(out ignored, 20, "image", "inspect", image))
        {
            Console.WriteLine("アプリを初回ビルドしています。完了まで数分かかることがあります…");
            docker.Compose("アプリイメージのビルド", 1800, "build", "web");
        }

        Console.WriteLine("データベースを準備しています…");
        docker.Compose("データベースの起動", 600, "up", "-d", "--wait", "--wait-timeout", "180", "db");
        docker.Compose("データベースの準備", 180, "run", "--rm", "--no-deps", "-T",
            "web", "bundle", "exec", "rails", "db:prepare");

        Console.WriteLine("Code Universe を起動しています…");
        docker.Compose("Web アプリと解析ジョブの起動", 210, "up", "-d", "--no-build",
            "--wait", "--wait-timeout", "180", "web", "jobs");

        const string checkAdmin = "puts(User.admin.exists? ? 'CODE_UNIVERSE_ADMIN_PRESENT' : 'CODE_UNIVERSE_ADMIN_REQUIRED')";
        string admin = docker.Compose("管理者の確認", 90, "run", "--rm", "--no-deps", "-T",
            "web", "bundle", "exec", "rails", "runner", checkAdmin);
        string[] lines = admin.Split(new[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries);
        if (lines.Contains("CODE_UNIVERSE_ADMIN_REQUIRED"))
            CreateAdmin();
        else if (!lines.Contains("CODE_UNIVERSE_ADMIN_PRESENT"))
            throw new LauncherError("管理者の登録状況を確認できませんでした。");

        return UrlFor(docker.Compose("Web ポートの確認", 20, "port", "web", "3000"));
    }

    internal static string WebImage(string config)
    {
        var project = new JavaScriptSerializer().Deserialize<ComposeProject>(config);
        ComposeService web;
        if (project != null && project.services != null && project.services.TryGetValue("web", out web)
            && web != null && !string.IsNullOrWhiteSpace(web.image))
            return web.image;

        throw new LauncherError("アプリの Docker イメージを特定できませんでした。");
    }

    private sealed class ComposeProject
    {
        public Dictionary<string, ComposeService> services { get; set; }
    }

    private sealed class ComposeService
    {
        public string image { get; set; }
    }

    private void CreateAdmin()
    {
        if (Console.IsInputRedirected)
            throw new LauncherError("初回の管理者を登録するには、CodeUniverse.exe をダブルクリックして起動してください。");

        Console.WriteLine("初回ログイン用の管理者を登録します。");
        Console.Write("管理者のメールアドレス: ");
        string email = (Console.ReadLine() ?? "").Trim().ToLowerInvariant();
        try
        {
            if (email.Length > 254 || email.Length == 0 || email != new MailAddress(email).Address)
                throw new FormatException();
        }
        catch (FormatException)
        {
            throw new LauncherError("メールアドレスを確認し、もう一度起動してください。");
        }

        Console.WriteLine("Admin password: と表示されたら、12文字以上のパスワードを入力して Enter を押してください。入力中の文字は表示されません。");
        docker.ComposeInteractive("管理者の登録", "run", "--rm", "--no-deps",
            "-e", "CODE_UNIVERSE_ADMIN_EMAIL=" + email, "web", "bundle", "exec", "rails", "code_universe:create_admin");
    }

    internal static void WriteInitialSettings(string directory)
    {
        string settings = Path.Combine(directory, ".env");
        if (File.Exists(settings))
            return;

        string[] template = File.ReadAllLines(Path.Combine(directory, ".env.example"));
        int password = Array.IndexOf(template, "POSTGRES_PASSWORD=");
        int key = Array.IndexOf(template, "SECRET_KEY_BASE=");
        if (password < 0 || key < 0)
            throw new LauncherError(".env.example の初期設定を確認してください。");

        template[password] += Secret(24);
        template[key] += Secret(64);
        string temporary = settings + "." + Guid.NewGuid().ToString("N") + ".tmp";
        try
        {
            File.WriteAllText(temporary, string.Join("\n", template) + "\n", new UTF8Encoding(false));
            File.Move(temporary, settings);
        }
        finally
        {
            File.Delete(temporary);
        }
    }

    private static string Secret(int size)
    {
        var bytes = new byte[size];
        using (var random = RandomNumberGenerator.Create())
            random.GetBytes(bytes);

        return BitConverter.ToString(bytes).Replace("-", "").ToLowerInvariant();
    }

    internal static Uri UrlFor(string publishedPorts)
    {
        Uri ipv6 = null;
        foreach (string endpoint in publishedPorts.Split(new[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries))
        {
            int separator = endpoint.LastIndexOf(':');
            int port;
            if (separator <= 0 || !int.TryParse(endpoint.Substring(separator + 1), out port) || port < 1 || port > 65535)
                continue;

            string host = endpoint.Substring(0, separator);
            if (host == "0.0.0.0" || host == "127.0.0.1")
                return new UriBuilder("http", "127.0.0.1", port).Uri;
            if (host == "[::]" || host == "[::1]")
                ipv6 = new UriBuilder("http", "[::1]", port).Uri;
        }

        if (ipv6 != null)
            return ipv6;
        throw new LauncherError("ローカル用の Web ポートを確認できませんでした。.env の WEB_BIND を確認してください。");
    }

    internal static bool WaitForWeb(Uri address)
    {
        var elapsed = Stopwatch.StartNew();
        var health = new Uri(address, "up");
        while (elapsed.Elapsed < TimeSpan.FromSeconds(20))
        {
            var request = (HttpWebRequest)WebRequest.Create(health);
            request.Proxy = null;
            request.Timeout = 1500;
            request.AllowAutoRedirect = false;

            try
            {
                using (var response = (HttpWebResponse)request.GetResponse())
                    if (response.StatusCode == HttpStatusCode.OK)
                        return true;
            }
            catch (WebException error)
            {
                if (error.Response != null)
                    error.Response.Dispose();
            }

            Thread.Sleep(500);
        }

        return false;
    }
}
