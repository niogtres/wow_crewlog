namespace Crewlog.Contracts;

/// <summary>Routes and JSON shapes of the client ↔ server API (DESIGN §8.2). Version 1 only grows additively.</summary>
/// <summary>
/// Headers the app sends with every call, so the website knows a PC's versions without waiting for WoW to save:
/// its own version is in the User-Agent ("Crewlog-Client/0.8.17"), the addon installed on disk in this one.
/// </summary>
public static class ApiHeaders
{
    public const string ClientProduct = "Crewlog-Client";
    public const string AddonVersion = "X-Crewlog-Addon";
}

public static class ApiRoutes
{
    public const string DeviceStart = "/api/v1/auth/device/start";
    public const string DevicePoll = "/api/v1/auth/device/poll";
    public const string Sync = "/api/v1/sync";
    public const string Me = "/api/v1/me";
    public const string LinkPage = "/link";
    public const string ClientLatest = "/api/v1/client/latest";
    public const string Downloads = "/downloads";
    public const string Journals = "/api/v1/journals";
    /// <summary>PUT attaches, DELETE detaches: /api/v1/journals/{journalId}/characters/{characterGuid}</summary>
    public const string JournalCharacter = "/api/v1/journals/{journalId:guid}/characters/{characterGuid}";
    public const string Inbox = "/api/v1/inbox";
    /// <summary>DELETE: this PC's own link (its token stops working at once). From app 0.8.18.</summary>
    public const string DeviceSelf = "/api/v1/auth/device";

    public static string JournalCharacterPath(Guid journalId, string characterGuid) =>
        $"/api/v1/journals/{journalId}/characters/{Uri.EscapeDataString(characterGuid)}";
}

public sealed record DeviceStartRequest(string DeviceName);

public sealed record DeviceStartResponse(string DeviceCode, string UserCode, string VerifyUrl, int IntervalSeconds, int ExpiresInSeconds);

public sealed record DevicePollRequest(string DeviceCode);

/// <summary>Status: "pending", "approved" (Token set), "expired" or "denied".</summary>
public sealed record DevicePollResponse(string Status, string? Token = null, string? UserName = null);

/// <summary>The client uploads the whole parsed SavedVariables file; the server is idempotent on (character, seq).</summary>
public sealed record SyncRequest(AddonSave Save, string ClientVersion);

/// <summary>
/// Ack: per character, the highest event seq the server has stored. HarvestAck: unix time of the newest
/// harvest entry stored. Both go into the Inbox (M3) so the addon can prune. Forget: toons in the upload that their
/// owner deleted on the website, with the unix time of the deletion; the addon drops them unless played since.
/// </summary>
public sealed record SyncResponse(
    IReadOnlyDictionary<string, long> Ack,
    long? HarvestAck,
    DateTimeOffset ServerTime,
    IReadOnlyList<string> Warnings,
    int Relayed = 0,
    IReadOnlyDictionary<string, long>? Forget = null);

public sealed record MeResponse(string UserName, string? AvatarUrl, IReadOnlyList<string> Characters);

/// <summary>
/// The newest client and addon the server offers (DESIGN §7). Hashes are lowercase hex SHA-256. ClientUrl is the
/// portable exe (for copies from before the installer); SetupUrl the installer. Installed apps update through
/// Velopack from {server}/updates instead.
/// </summary>
public sealed record ReleaseInfo(
    string ClientVersion,
    string ClientUrl,
    string ClientSha256,
    string AddonVersion,
    string AddonUrl,
    string AddonSha256,
    DateTimeOffset PublishedAt,
    string? Notes,
    string? SetupUrl = null,
    string? SetupSha256 = null);

/// <summary>The caller's toons and journals, for the client's Characters window (toons × journals checklist).</summary>
public sealed record JournalsResponse(IReadOnlyList<ToonInfo> Toons, IReadOnlyList<JournalInfo> Journals);

public sealed record ToonInfo(string Guid, string Name, int? Level, string? Class);

public sealed record JournalInfo(Guid Id, string Title, string OwnerName, bool IsOwner, IReadOnlyList<string> Attached, string Url);

/// <summary>
/// What the client writes into the Crewlog_Inbox addon (DESIGN §5): acks so the addon can prune, plus the journal
/// crew's current quests for the in-game crew view.
/// </summary>
/// <remarks>RelayKeys (0.9.0+): per own toon whose owner lets crewmates relay its progress, the hex key its addon signs
/// live snapshots with. Only sent to the owner's own PCs.</remarks>
public sealed record InboxResponse(DateTimeOffset GeneratedAt, IReadOnlyList<InboxJournal> Journals, IReadOnlyList<InboxNext>? Next = null,
    IReadOnlyList<InboxToonRoute>? Routes = null, IReadOnlyDictionary<string, string>? RelayKeys = null,
    IReadOnlyDictionary<int, InboxQuestZones>? QuestZones = null);

/// <summary>Where a quest in one of your toons' logs is done, as zone uiMap ids: its objectives (Work) and whoever
/// takes it in (TurnIn). The in-game quest tracker uses it to pick the quests of the zone you come into.</summary>
public sealed record InboxQuestZones(IReadOnlyList<int> Work, int? TurnIn);

/// <summary>A toon's own route ("Just me" in game): its quests and pick-ups, the website's toon page map.</summary>
public sealed record InboxToonRoute(string Guid, InboxRoute Route);

/// <summary>"Next up" for one of your toons in one zone (the addon shows the zone you're in).</summary>
public sealed record InboxNext(string Guid, int AreaId, int? UiMapId, string Zone, IReadOnlyList<InboxSuggestion> Quests);

/// <summary>Soon = opens within two levels. Why = the reasons, e.g. "unlocks 2 more · 3 quests nearby".</summary>
public sealed record InboxSuggestion(int Id, string Title, int Level, bool Soon, string Why, string? Giver);

/// <summary>A quest two or more toons in the journal can pick up now.</summary>
public sealed record InboxPick(int Id, string Title, int Level, string Who, string? Giver);

public sealed record InboxJournal(string Title, IReadOnlyList<InboxToon> Toons, IReadOnlyList<InboxPick>? Together = null, InboxRoute? Route = null,
    IReadOnlyList<InboxInStep>? InStep = null);

/// <summary>Get in step: something one of your toons can do on its own to join what the rest of the journal is on.
/// Kind: "handin", "finish", "pickup" or "level"; Id is the quest to act on (for "level", the quest that needs it).
/// For: what it leads to ("for Arugal's Folly (part 2) with Tawkin").</summary>
public sealed record InboxInStep(string Guid, string Kind, int Id, string Title, int Level, string? Where, string? For);

/// <summary>The journal's suggested route (the website's route map) for the in-game world map: stops in one zone.</summary>
public sealed record InboxRoute(int UiMapId, string Zone, IReadOnlyList<InboxStop> Stops);

/// <summary>A route stop: number, zone coordinates (0–100), the place, and what to do there (one line per task).
/// A stop in a capital beyond the zone's map edge also carries the city's map and its coordinates there.
/// Path (0.9.1+): the way here along the ground from the stop before (for the first stop, from where the route starts),
/// as lines of x, y pairs in zone coordinates (a flight is a line of its own); null where the zone has no navigation
/// grid. Quests (0.9.8+): the IDs of the quests the stop's tasks are for, in task order (the addon can sort the quest
/// tracker by the route).</summary>
public sealed record InboxStop(int N, double X, double Y, string Place, IReadOnlyList<string> Tasks,
    int? CityMap = null, double? CityX = null, double? CityY = null, IReadOnlyList<IReadOnlyList<double>>? Path = null,
    IReadOnlyList<int>? Quests = null);

public sealed record InboxToon(string Guid, string Name, string OwnerName, int? Level, string? Class, string? Zone, bool Mine,
    IReadOnlyList<InboxQuest> Quests, DateTimeOffset UpdatedAt, IReadOnlyList<int>? Done = null);

/// <summary>Done/Total count finished objectives.</summary>
public sealed record InboxQuest(int Id, string Title, int Done, int Total, bool Ready);
