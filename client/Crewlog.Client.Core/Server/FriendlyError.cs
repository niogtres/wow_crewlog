using System.Net;

namespace Crewlog.Client.Core.Server;

/// <summary>Plain words for what went wrong talking to the website. The details stay in the log.</summary>
public static class FriendlyError
{
    public const string Trouble = "The website is having trouble right now. Try again in a bit.";
    public const string TooSlow = "The website took too long to answer.";

    public static string Describe(Exception ex, string? serverUrl = null)
    {
        var site = SiteName(serverUrl);
        return ex switch
        {
            ServerException { Status: { } code } when (int)code >= 500 => Trouble,
            ServerException s => s.Message,
            HttpRequestException { StatusCode: { } code } when (int)code >= 500 => Trouble,
            HttpRequestException { StatusCode: { } code } => $"{site} couldn't do that ({(int)code}). Try again in a bit.",
            HttpRequestException => $"Can't reach {site}. Check your internet and try again.",
            TaskCanceledException or TimeoutException => TooSlow,
            System.Text.Json.JsonException => $"{site} sent an answer Crewlog doesn't understand. Try again in a bit.",
            _ => ex.Message,
        };
    }

    /// <summary>The website no longer accepts this PC's link (unlinked on the website, or the link was removed).</summary>
    public static bool IsUnlinked(Exception ex) => ex is ServerException { Status: HttpStatusCode.Unauthorized };

    /// <summary>For the log: the plain message plus what the website actually answered.</summary>
    public static string ForLog(Exception ex) =>
        ex is ServerException { Detail: { Length: > 0 } d } ? $"{ex.Message} ({d})" : ex.Message;

    /// <summary>The server's host name, e.g. crewlog.dk.</summary>
    public static string SiteName(string? serverUrl) =>
        Uri.TryCreate(serverUrl, UriKind.Absolute, out var u) ? u.Host : new Uri(AppConfig.DefaultServerUrl).Host;
}
