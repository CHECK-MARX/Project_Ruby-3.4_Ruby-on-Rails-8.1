using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Text.RegularExpressions;

internal static class SmokeTests
{
    private static int Main(string[] args)
    {
        if (args.Length > 0 && args[0] == "fake-docker")
            return FakeDocker(args.Skip(1).ToArray());

        try
        {
            Run();
            Console.WriteLine("Launcher smoke tests passed.");
            return 0;
        }
        catch (Exception error)
        {
            Console.Error.WriteLine(error.GetType().Name + ": " + error.Message);
            return 1;
        }
    }

    private static void Run()
    {
        Check(Startup.UrlFor("0.0.0.0:8088\n[::]:8088").AbsoluteUri == "http://127.0.0.1:8088/", "IPv4 URL");
        Uri ipv6 = Startup.UrlFor("[::1]:3000");
        Check(ipv6.IsLoopback && ipv6.HostNameType == UriHostNameType.IPv6 && ipv6.Port == 3000, "IPv6 URL");
        Reject(() => Startup.UrlFor("https://example.com:443"));
        Reject(() => Startup.UrlFor("192.0.2.1:3000"));
        Check(Docker.Quote("C:\\A B\\") == "\"C:\\A B\\\\\"", "Windows arguments");
        Check(Docker.Quote("--exec") == "--exec", "WSL option arguments");
        const string folder = "/mnt/c/Folder $name 日本語";
        var entry = new FolderConnections.Entry { Id = Guid.NewGuid().ToString("N"), Name = "Folder $name 日本語", Source = folder, WindowsPath = @"C:\Folder $name 日本語" };
        var entries = new List<FolderConnections.Entry> { entry };
        string config = FolderConnections.BuildConfiguration(entries, entries);
        Check(FolderConnections.Parse(config).Single().Source == folder, "Windows folder path round trip");
        Check(config.Contains("/mnt/c/Folder $$name 日本語") && config.Contains("\"read_only\":true"), "read-only Compose binding");
        Check(!FolderConnections.BuildConfiguration(entries, new List<FolderConnections.Entry>()).Contains("read_only"), "unavailable folders are not mounted");
        Reject(() => FolderConnections.Parse("{\"services\":{}}"));

        string directory = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "code universe test " + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(directory);
        try
        {
            string template = Path.Combine(directory, ".env.example");
            File.WriteAllText(template, "POSTGRES_PASSWORD=\nSECRET_KEY_BASE=\nWEB_PORT=3100\n");
            var docker = new Docker(Assembly.GetEntryAssembly().Location, directory, "fake-docker");
            var startup = new Startup(directory, docker);
            Check(startup.Start().AbsoluteUri == "http://127.0.0.1:3100/", "first Compose startup");
            string settings = File.ReadAllText(Path.Combine(directory, ".env"));
            Check(Regex.IsMatch(settings, "POSTGRES_PASSWORD=[0-9a-f]{48}\\n"), "database password length");
            Check(Regex.IsMatch(settings, "SECRET_KEY_BASE=[0-9a-f]{128}\\n"), "secret key length");
            Check(settings.Contains("WEB_PORT=3100\n"), "port setting");
            File.WriteAllText(Path.Combine(directory, ".env"), "existing=true");
            Check(startup.Start().Port == 3100, "repeat Compose startup");
            Check(File.ReadAllText(Path.Combine(directory, ".env")) == "existing=true", "preserving existing settings");
            File.Delete(Path.Combine(directory, ".env"));
            File.WriteAllText(Path.Combine(directory, "test-postgres-volume"), "");
            Reject(() => startup.Start());
            Check(!File.Exists(Path.Combine(directory, ".env")), "preserving database credentials");
        }
        finally
        {
            File.Delete(Path.Combine(directory, ".env"));
            File.Delete(Path.Combine(directory, ".env.example"));
            File.Delete(Path.Combine(directory, "test-postgres-volume"));
            File.Delete(Path.Combine(directory, "test-image"));
            string repos = Path.Combine(directory, "repos");
            if (Directory.Exists(repos)) Directory.Delete(repos);
            Directory.Delete(directory);
        }
    }

    private static int FakeDocker(string[] args)
    {
        string command = string.Join(" ", args);
        if (command == "volume ls --quiet --filter label=com.docker.compose.project=code-universe --filter label=com.docker.compose.volume=postgres_data")
        {
            if (File.Exists("test-postgres-volume")) Console.WriteLine("code-universe_postgres_data");
            return 0;
        }
        if (command == "image inspect code-universe:1.0")
            return File.Exists("test-image") ? 0 : 1;

        const string prefix = "compose --project-name code-universe --env-file .env -f compose.yaml ";
        if (!command.StartsWith(prefix, StringComparison.Ordinal) || !File.Exists(".env"))
            return 2;

        switch (command.Substring(prefix.Length))
        {
            case "config --format json":
                Console.WriteLine("{\"services\":{\"db\":{\"image\":\"postgres:16\"},\"web\":{\"image\":\"code-universe:1.0\"}}}");
                return 0;
            case "build web":
                File.WriteAllText("test-image", "");
                return 0;
            case "up -d --wait --wait-timeout 180 db":
            case "run --rm --no-deps -T web bundle exec rails db:prepare":
            case "up -d --no-build --wait --wait-timeout 180 web jobs":
                return File.Exists("test-image") ? 0 : 2;
            case "run --rm --no-deps -T web bundle exec rails runner puts(User.admin.exists? ? 'CODE_UNIVERSE_ADMIN_PRESENT' : 'CODE_UNIVERSE_ADMIN_REQUIRED')":
                Console.WriteLine("CODE_UNIVERSE_ADMIN_PRESENT");
                return 0;
            case "port web 3000":
                Console.WriteLine("127.0.0.1:3100");
                return 0;
            default:
                return 2;
        }
    }

    private static void Reject(Action action)
    {
        try { action(); }
        catch (LauncherError) { return; }
        throw new Exception("Expected LauncherError.");
    }

    private static void Check(bool condition, string name)
    {
        if (!condition) throw new Exception("Launcher smoke test failed: " + name);
    }
}
