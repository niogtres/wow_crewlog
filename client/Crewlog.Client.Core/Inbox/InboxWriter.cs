using System.Globalization;
using System.Text;
using Crewlog.Client.Core.Lua;
using Crewlog.Contracts;

namespace Crewlog.Client.Core.Inbox;

/// <summary>
/// Writes Interface/AddOns/Crewlog_Inbox/Data.lua (DESIGN §5): the server's acks, so the addon can drop events
/// that are safely stored, and the journal crew's current quests for the in-game crew view. The game reads the file
/// on the next /reload or login. Acks are merged with what is already there, so several WoW accounts sharing one
/// install don't undo each other; so are the toons to forget (deleted on the website), each kept for ForgetDays.
/// </summary>
public static class InboxWriter
{
    public const string AddonFolder = "Crewlog_Inbox";
    public const string FileName = "Data.lua";
    /// <summary>How long a toon deleted on the website stays in the inbox's forget list: time for every WoW account on
    /// the install to log in once.</summary>
    public const int ForgetDays = 60;

    /// <summary>WoW flavor folder (…/_anniversary_) from a SavedVariables file (…/WTF/Account/X/SavedVariables/Crewlog.lua).</summary>
    public static string? FlavorDirFromSaveFile(string saveFile)
    {
        var dir = new FileInfo(saveFile).Directory;
        for (var i = 0; i < 4 && dir is not null; i++) dir = dir.Parent;
        return dir?.FullName;
    }

    public static string PathFor(string flavorDir) => Path.Combine(flavorDir, "Interface", "AddOns", AddonFolder, FileName);

    /// <summary>Writes the inbox when the Inbox addon is installed. Returns the path, or null when it isn't.</summary>
    public static string? Write(string flavorDir, SyncResponse sync, InboxResponse? crew, DateTimeOffset? now = null)
    {
        var path = PathFor(flavorDir);
        if (!Directory.Exists(Path.GetDirectoryName(path))) return null;

        var at = now ?? DateTimeOffset.UtcNow;
        var ack = ReadAck(path, out var harvestAck, out var forget);
        foreach (var (guid, seq) in sync.Ack) ack[guid] = Math.Max(seq, ack.GetValueOrDefault(guid));
        if (sync.HarvestAck is { } h) harvestAck = Math.Max(h, harvestAck ?? 0);
        foreach (var (guid, t) in sync.Forget ?? new Dictionary<string, long>()) forget[guid] = Math.Max(t, forget.GetValueOrDefault(guid));
        var oldest = at.AddDays(-ForgetDays).ToUnixTimeSeconds();
        foreach (var guid in forget.Where(f => f.Value < oldest).Select(f => f.Key).ToList()) forget.Remove(guid);

        var text = Render(ack, harvestAck, crew, at, forget);
        var tmp = path + ".tmp";
        File.WriteAllText(tmp, text, new UTF8Encoding(false));
        File.Move(tmp, path, overwrite: true);
        return path;
    }

    internal static Dictionary<string, long> ReadAck(string path, out long? harvestAck, out Dictionary<string, long> forget)
    {
        harvestAck = null;
        forget = new Dictionary<string, long>(StringComparer.Ordinal);
        var ack = new Dictionary<string, long>(StringComparer.Ordinal);
        try
        {
            if (!File.Exists(path)) return ack;
            if (SavedVariablesParser.ParseFile(path).GetValueOrDefault("Crewlog_Inbox")?.AsTable() is not { } inbox) return ack;
            harvestAck = inbox["harvestAck"].AsLong();
            if (inbox["ack"].AsTable() is { } t)
                foreach (var (k, v) in t.StringKeyed())
                    if (v.AsLong() is { } seq) ack[k] = seq;
            if (inbox["forget"].AsTable() is { } f)
                foreach (var (k, v) in f.StringKeyed())
                    if (v.AsLong() is { } when) forget[k] = when;
        }
        catch (Exception ex) when (ex is LuaParseException or IOException)
        {
            // A broken or locked file is simply rewritten from the server's numbers.
        }
        return ack;
    }

    // A route as a Lua table: { map = , zone = , stops = { ... } }, without a line break after the closing brace.
    private static void Route(StringBuilder sb, InboxRoute route, string indent)
    {
        sb.Append("{ map = ").Append(route.UiMapId).Append(", zone = ").Append(Str(route.Zone)).AppendLine(", stops = {");
        foreach (var st in route.Stops)
        {
            sb.Append(indent).Append("  { n = ").Append(st.N)
              .Append(", x = ").Append(st.X.ToString("0.#", CultureInfo.InvariantCulture))
              .Append(", y = ").Append(st.Y.ToString("0.#", CultureInfo.InvariantCulture))
              .Append(", place = ").Append(Str(st.Place));
            if (st.CityMap is { } cm && st.CityX is { } cx && st.CityY is { } cy)
                sb.Append(", cityMap = ").Append(cm)
                  .Append(", cx = ").Append(cx.ToString("0.#", CultureInfo.InvariantCulture))
                  .Append(", cy = ").Append(cy.ToString("0.#", CultureInfo.InvariantCulture));
            if (st.Path is { Count: > 0 } path)
                sb.Append(", path = { ").Append(string.Join(", ", path.Where(l => l.Count >= 4 && l.Count % 2 == 0)
                    .Select(l => "{ " + string.Join(", ", l.Select(v => v.ToString("0.#", CultureInfo.InvariantCulture))) + " }"))).Append(" }");
            if (st.Quests is { Count: > 0 } quests)
                sb.Append(", quests = { ").Append(string.Join(", ", quests)).Append(" }");
            sb.Append(", tasks = { ")
              .Append(string.Join(", ", st.Tasks.Select(Str))).AppendLine(" } },");
        }
        sb.Append(indent).Append("} }");
    }

    public static string Render(IReadOnlyDictionary<string, long> ack, long? harvestAck, InboxResponse? crew, DateTimeOffset now,
        IReadOnlyDictionary<string, long>? forget = null)
    {
        var sb = new StringBuilder();
        sb.AppendLine("-- Written by the Crewlog Windows client on every sync. Do not edit.");
        sb.AppendLine("Crewlog_Inbox = {");
        sb.AppendLine("  schema = 1,");
        sb.Append("  generatedAt = ").Append(now.ToUnixTimeSeconds()).AppendLine(",");
        if (harvestAck is { } h) sb.Append("  harvestAck = ").Append(h).AppendLine(",");
        sb.AppendLine("  ack = {");
        foreach (var (guid, seq) in ack.OrderBy(a => a.Key, StringComparer.Ordinal))
            sb.Append("    [").Append(Str(guid)).Append("] = ").Append(seq).AppendLine(",");
        sb.AppendLine("  },");
        if (forget is { Count: > 0 })
        {
            // Toons deleted on the website, with the time of the deletion (Store.lua's S.forget).
            sb.AppendLine("  forget = {");
            foreach (var (guid, t) in forget.OrderBy(f => f.Key, StringComparer.Ordinal))
                sb.Append("    [").Append(Str(guid)).Append("] = ").Append(t).AppendLine(",");
            sb.AppendLine("  },");
        }
        if (crew is not null)
        {
            sb.AppendLine("  journals = {");
            foreach (var j in crew.Journals)
            {
                sb.Append("    { title = ").Append(Str(j.Title)).AppendLine(", toons = {");
                foreach (var t in j.Toons)
                {
                    sb.Append("      { guid = ").Append(Str(t.Guid))
                      .Append(", name = ").Append(Str(t.Name))
                      .Append(", owner = ").Append(Str(t.OwnerName));
                    if (t.Level is { } lv) sb.Append(", level = ").Append(lv);
                    if (t.Class is { } c) sb.Append(", class = ").Append(Str(c));
                    if (t.Zone is { } z) sb.Append(", zone = ").Append(Str(z));
                    if (t.Mine) sb.Append(", mine = true");
                    if (t.Done is { Count: > 0 } doneIds) sb.Append(", doneIds = { ").Append(string.Join(", ", doneIds)).Append(" }");
                    sb.Append(", updated = ").Append(t.UpdatedAt.ToUnixTimeSeconds()).AppendLine(", quests = {");
                    foreach (var q in t.Quests)
                        sb.Append("        { id = ").Append(q.Id)
                          .Append(", title = ").Append(Str(q.Title))
                          .Append(", done = ").Append(q.Done)
                          .Append(", total = ").Append(q.Total)
                          .Append(q.Ready ? ", ready = true" : "").AppendLine(" },");
                    sb.AppendLine("      } },");
                }
                sb.Append("    }");
                if (j.Together is { Count: > 0 } together)
                {
                    sb.AppendLine(", together = {");
                    foreach (var p in together)
                    {
                        sb.Append("      { id = ").Append(p.Id).Append(", title = ").Append(Str(p.Title)).Append(", level = ").Append(p.Level)
                          .Append(", who = ").Append(Str(p.Who));
                        if (p.Giver is { } g) sb.Append(", giver = ").Append(Str(g));
                        sb.AppendLine(" },");
                    }
                    sb.Append("    }");
                }
                if (j.InStep is { Count: > 0 } inStep)
                {
                    sb.AppendLine(", instep = {");
                    foreach (var x in inStep)
                    {
                        sb.Append("      { guid = ").Append(Str(x.Guid)).Append(", kind = ").Append(Str(x.Kind))
                          .Append(", id = ").Append(x.Id).Append(", title = ").Append(Str(x.Title)).Append(", level = ").Append(x.Level);
                        if (x.Where is { } w) sb.Append(", where = ").Append(Str(w));
                        if (x.For is { } f) sb.Append(", goal = ").Append(Str(f));
                        sb.AppendLine(" },");
                    }
                    sb.Append("    }");
                }
                if (j.Route is { Stops.Count: > 0 } route)
                {
                    sb.Append(", route = ");
                    Route(sb, route, "    ");
                }
                sb.AppendLine(" },");
            }
            sb.AppendLine("  },");
            if (crew.Routes is { Count: > 0 } routes)
            {
                // Each of your toons' own route ("Just me" in game), by toon.
                sb.AppendLine("  routes = {");
                foreach (var r in routes.Where(r => r.Route.Stops.Count > 0))
                {
                    sb.Append("    [").Append(Str(r.Guid)).Append("] = ");
                    Route(sb, r.Route, "    ");
                    sb.AppendLine(",");
                }
                sb.AppendLine("  },");
            }
            if (crew.QuestZones is { Count: > 0 } zones)
            {
                // Where the quests in your toons' logs are done (zone uiMaps), for the quest tracker's zone focus (Focus.lua).
                sb.AppendLine("  questZones = {");
                foreach (var (id, z) in zones.OrderBy(z => z.Key))
                {
                    sb.Append("    [").Append(id).Append("] = { work = { ").Append(string.Join(", ", z.Work)).Append(" }");
                    if (z.TurnIn is { } t) sb.Append(", turnIn = ").Append(t);
                    sb.AppendLine(" },");
                }
                sb.AppendLine("  },");
            }
            if (crew.RelayKeys is { Count: > 0 } keys)
            {
                // The keys this PC's own toons sign their live snapshots with, so crewmates can relay them (Live.lua).
                sb.AppendLine("  relayKeys = {");
                foreach (var (guid, key) in keys.OrderBy(k => k.Key, StringComparer.Ordinal))
                    if (key.All(Uri.IsHexDigit)) sb.Append("    [").Append(Str(guid)).Append("] = ").Append(Str(key)).AppendLine(",");
                sb.AppendLine("  },");
            }
            if (crew.Next is { Count: > 0 } next)
            {
                // "Next up" per own toon and zone; the addon shows the zone the player is in.
                sb.AppendLine("  next = {");
                foreach (var n in next)
                {
                    sb.Append("    { guid = ").Append(Str(n.Guid)).Append(", area = ").Append(n.AreaId);
                    if (n.UiMapId is { } ui) sb.Append(", uiMap = ").Append(ui);
                    sb.Append(", zone = ").Append(Str(n.Zone)).AppendLine(", quests = {");
                    foreach (var q in n.Quests)
                    {
                        sb.Append("      { id = ").Append(q.Id).Append(", title = ").Append(Str(q.Title)).Append(", level = ").Append(q.Level);
                        if (q.Soon) sb.Append(", soon = true");
                        if (q.Why.Length > 0) sb.Append(", why = ").Append(Str(q.Why));
                        if (q.Giver is { } g) sb.Append(", giver = ").Append(Str(g));
                        sb.AppendLine(" },");
                    }
                    sb.AppendLine("    } },");
                }
                sb.AppendLine("  },");
            }
        }
        sb.AppendLine("}");
        return sb.ToString();
    }

    /// <summary>A Lua string literal; anything outside printable ASCII is escaped as decimal bytes (UTF-8). A "|" is
    /// doubled: it starts the game's escape codes (colours, textures, links), and the text comes from other players
    /// (toon names, quest titles, journal titles), so it shows as itself rather than painting the game's UI.</summary>
    internal static string Str(string? s)
    {
        var sb = new StringBuilder("\"");
        foreach (var b in Encoding.UTF8.GetBytes(s ?? ""))
        {
            switch (b)
            {
                case (byte)'|': sb.Append("||"); break;
                case (byte)'"': sb.Append("\\\""); break;
                case (byte)'\\': sb.Append("\\\\"); break;
                case (byte)'\n': sb.Append("\\n"); break;
                case < 32 or >= 127: sb.Append('\\').Append(b.ToString("000", CultureInfo.InvariantCulture)); break;
                default: sb.Append((char)b); break;
            }
        }
        return sb.Append('"').ToString();
    }
}
