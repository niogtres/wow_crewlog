using System.Diagnostics;
using Crewlog.Client.Core;

namespace Crewlog.Client;

/// <summary>Opens web pages and Crewlog's own files with whatever Windows uses for them.</summary>
internal static class Shell
{
    /// <summary>The app's release notes for a version, on its public repository.</summary>
    public static string ReleaseNotesUrl(string version) => $"https://github.com/niogtres/wow_crewlog/releases/tag/v{version}";

    /// <summary>A page on the Crewlog server. Addresses the server sends (a link page, a journal) are opened only
    /// when they're on that server.</summary>
    public static void OpenPage(string url, string serverUrl, ILog? log = null)
    {
        if (!ServerPrompt.IsOnServer(url, serverUrl))
        {
            log?.Warn("Not opening an address that isn't on the Crewlog server: " + url);
            return;
        }
        Start(url, log);
    }

    /// <summary>A fixed page of Crewlog's own (not one the server sent), e.g. the release notes.</summary>
    public static void OpenKnownPage(string url, ILog? log = null)
    {
        if (Uri.TryCreate(url, UriKind.Absolute, out var u) && u.Scheme == Uri.UriSchemeHttps) Start(url, log);
    }

    /// <summary>A local file or folder, such as today's log.</summary>
    public static void OpenPath(string path, ILog log)
    {
        if (!Path.IsPathFullyQualified(path)) return;
        if (!File.Exists(path) && !Directory.Exists(path)) log.Info("(log created)");
        Start(path, log);
    }

    private static void Start(string target, ILog? log)
    {
        try { Process.Start(new ProcessStartInfo(target) { UseShellExecute = true })?.Dispose(); }
        catch (Exception ex) when (ex is System.ComponentModel.Win32Exception or FileNotFoundException or InvalidOperationException)
        {
            log?.Warn($"Could not open {target}: {ex.Message}");
        }
    }
}
