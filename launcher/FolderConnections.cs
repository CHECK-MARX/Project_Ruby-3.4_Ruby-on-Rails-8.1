using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;

internal sealed class FolderConnections
{
    internal const string ConfigFile = "compose.override.yaml";
    private const string Extension = "x-code-universe-windows-folders";
    private const string ContainerRoot = "/code-universe-windows/";

    private readonly string config;
    private readonly Docker docker;

    internal FolderConnections(string directory, Docker docker)
    {
        this.config = Path.Combine(directory, ConfigFile);
        this.docker = docker;
    }

    internal Entry Connect(string selected)
    {
        var folder = new DirectoryInfo(selected);
        if (!folder.Exists || folder.Parent == null || !Regex.IsMatch(folder.FullName, @"^[a-zA-Z]:\\"))
            throw new LauncherError("ローカルドライブにあるフォルダーを選んでください。");

        string dockerPath = docker.FolderPath(folder.FullName);
        string previous = File.Exists(config) ? File.ReadAllText(config) : null;
        var entries = Parse(previous);
        Entry entry = entries.FirstOrDefault(known => known.Source == dockerPath);
        if (entry != null)
        {
            RefreshAvailableFolders();
            StartWithFolders();
            return entry;
        }

        entry = new Entry { Id = Guid.NewGuid().ToString("N"), Name = FolderName(folder.Name), Source = dockerPath, WindowsPath = folder.FullName };
        entries.Add(entry);
        WriteConfiguration(ConfigurationForAvailableFolders(entries));
        try
        {
            StartWithFolders();
            return entry;
        }
        catch
        {
            if (previous == null)
                File.Delete(config);
            else
                WriteConfiguration(previous);

            try { StartWithFolders(); }
            catch (LauncherError) { }
            throw;
        }
    }

    internal void RefreshAvailableFolders()
    {
        if (!File.Exists(config)) return;
        string previous = File.ReadAllText(config);
        if (previous.IndexOf("\"" + Extension + "\"", StringComparison.Ordinal) < 0) return;

        string current = ConfigurationForAvailableFolders(Parse(previous));
        if (current != previous) WriteConfiguration(current);
    }

    private static string ConfigurationForAvailableFolders(List<Entry> entries)
    {
        return BuildConfiguration(entries, entries.Where(entry => Directory.Exists(entry.WindowsPath)));
    }

    private void StartWithFolders()
    {
        docker.Compose("フォルダー接続設定の確認", 25, "config", "--quiet");
        docker.Compose("フォルダーの読み取り専用接続", 210, "up", "-d", "--no-build",
            "--wait", "--wait-timeout", "180", "web", "jobs");
    }

    private static string FolderName(string name)
    {
        name = name.Trim();
        if (name.Length > 120)
            name = name.Substring(0, char.IsHighSurrogate(name[119]) ? 119 : 120);
        return name.Length == 0 ? "Windows フォルダー" : name;
    }

    internal static List<Entry> Parse(string contents)
    {
        if (contents == null)
            return new List<Entry>();

        try
        {
            var serializer = new JavaScriptSerializer();
            var document = serializer.Deserialize<Dictionary<string, object>>(contents);
            object registration;
            if (document != null && document.TryGetValue(Extension, out registration))
            {
                string encoded = registration as string;
                var entries = encoded == null ? null : serializer.Deserialize<List<Entry>>(
                    Encoding.UTF8.GetString(Convert.FromBase64String(encoded)));
                if (entries != null && entries.All(entry => entry != null
                    && Regex.IsMatch(entry.Id ?? "", "^[0-9a-f]{32}$")
                    && !string.IsNullOrWhiteSpace(entry.Name) && entry.Name.Length <= 120
                    && !string.IsNullOrWhiteSpace(entry.Source) && !string.IsNullOrWhiteSpace(entry.WindowsPath)))
                    return entries;
            }
        }
        catch (ArgumentException) { }
        catch (FormatException) { }
        catch (InvalidOperationException) { }

        throw new LauncherError("既存の compose.override.yaml を確認してください。フォルダー接続用の設定を書き込めません。");
    }

    internal static string BuildConfiguration(List<Entry> entries, IEnumerable<Entry> connected)
    {
        var serializer = new JavaScriptSerializer();
        Entry[] mounts = connected.ToArray();
        var names = mounts.ToDictionary(entry => entry.Id, entry => entry.Name);
        var app = new
        {
            environment = new { CODE_UNIVERSE_WINDOWS_FOLDERS = EscapeCompose(serializer.Serialize(names)) },
            volumes = mounts.Select(entry => new
            {
                type = "bind",
                source = EscapeCompose(entry.Source),
                target = ContainerRoot + entry.Id,
                read_only = true,
                bind = new { create_host_path = false }
            }).ToArray()
        };
        // Compose also interpolates extension values. Persist the native metadata
        // as encoded JSON so a '$' in a directory name is preserved on reload.
        string metadata = Convert.ToBase64String(Encoding.UTF8.GetBytes(serializer.Serialize(entries)));
        return serializer.Serialize(new Dictionary<string, object>
        {
            { Extension, metadata },
            { "services", new { web = app, jobs = app } }
        });
    }

    private static string EscapeCompose(string value)
    {
        return value.Replace("$", "$$");
    }

    private void WriteConfiguration(string contents)
    {
        string temporary = Path.Combine(Path.GetDirectoryName(config), ".env.folder-" + Guid.NewGuid().ToString("N"));
        try
        {
            File.WriteAllText(temporary, contents, new UTF8Encoding(false));
            if (File.Exists(config))
                File.Replace(temporary, config, null);
            else
                File.Move(temporary, config);
        }
        finally
        {
            File.Delete(temporary);
        }
    }

    internal sealed class Entry
    {
        public string Id { get; set; }
        public string Name { get; set; }
        public string Source { get; set; }
        public string WindowsPath { get; set; }
    }
}
