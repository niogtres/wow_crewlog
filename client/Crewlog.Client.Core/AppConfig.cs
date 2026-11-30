using System.Text.Json;
using Crewlog.Client.Core.Wow;

namespace Crewlog.Client.Core;

/// <summary>User settings in <c>%LOCALAPPDATA%\Crewlog\config.json</c>.</summary>
public sealed class AppConfig
{
    private static readonly JsonSerializerOptions Json = new() { WriteIndented = true };

    /// <summary>The WoW Forever flavor folder, e.g. <c>D:\Games\World of Warcraft\_forever_</c>.</summary>
    public string? WowFlavorPath { get; set; }

    public bool ShowSyncNotifications { get; set; } = true;

    /// <summary>Crewlog server; the public instance unless overridden (local testing: http://localhost:5180).</summary>
    public string ServerUrl { get; set; } = DefaultServerUrl;

    /// <summary>Display name of the linked account, for the tray menu.</summary>
    public string? LinkedAs { get; set; }

    /// <summary>Last time a portable copy tried to move to the installed app (once a day at most).</summary>
    public DateTimeOffset? InstallerAttemptAt { get; set; }

    /// <summary>The portable exe the installed app replaced; the installed app deletes it on start.</summary>
    public string? LegacyExePath { get; set; }

    /// <summary>Set just before an automatic update restarts the app, so the new version can say it was updated.</summary>
    public string? UpdatedFrom { get; set; }

    public const string DefaultServerUrl = "https://crewlog.dk";

    /// <summary>Earlier addresses of the public server. A saved one moves to <see cref="DefaultServerUrl"/> on load.</summary>
    public static readonly string[] FormerServerUrls = ["https://www.crewlog.dk"];

    public static AppConfig Load(string path)
    {
        try
        {
            if (File.Exists(path) && JsonSerializer.Deserialize<AppConfig>(File.ReadAllText(path), Json) is { } config)
            {
                if (config.MoveFromFormerServer()) { try { config.Save(path); } catch (IOException) { } }
                return config;
            }
        }
        catch (JsonException) { }
        return new AppConfig();
    }

    /// <summary>Points a saved former address of the public server at its current one. True when it changed.</summary>
    public bool MoveFromFormerServer()
    {
        var saved = ServerUrl.Trim().TrimEnd('/');
        if (!FormerServerUrls.Any(u => string.Equals(u, saved, StringComparison.OrdinalIgnoreCase))) return false;
        ServerUrl = DefaultServerUrl;
        return true;
    }

    public void Save(string path)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        File.WriteAllText(path, JsonSerializer.Serialize(this, Json));
    }

    /// <summary>The configured flavor folder if it still exists, otherwise an auto-detected WoW Forever one.</summary>
    public WowFlavorFolder? ResolveFlavor() => PickFlavor(WowFlavorPath, WowInstallLocator.FindAll);

    /// <summary>
    /// A folder the player chose wins (Forever first when it holds several flavours). Found by searching, only a
    /// Forever folder counts: other flavours (_retail_, _classic_, …) don't run the addon.
    /// </summary>
    public static WowFlavorFolder? PickFlavor(string? configured, Func<IReadOnlyList<WowFlavorFolder>> findAll)
    {
        if (!string.IsNullOrWhiteSpace(configured)
            && WowInstallLocator.FlavorsIn(configured).OrderByDescending(f => f.LooksLikeForever).FirstOrDefault() is { } chosen)
            return chosen;
        return findAll().FirstOrDefault(f => f.LooksLikeForever);
    }
}
