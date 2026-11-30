using System.Reflection;
using Crewlog.Client.Core;
using Crewlog.Client.Core.Server;
using Crewlog.Client.Core.Sync;
using Crewlog.Client.Core.Updates;
using Crewlog.Client.Core.Wow;

namespace Crewlog.Client;

/// <summary>
/// The tray daemon (DESIGN §7): find WoW Forever, watch Crewlog.lua, parse it on every /reload or logout,
/// log new events and upload them to the Crewlog server once this PC is linked, then write acks and journal
/// crew data into the Crewlog_Inbox addon.
/// </summary>
internal sealed class TrayApp : ApplicationContext
{
    private static readonly string Version =
        Assembly.GetExecutingAssembly().GetCustomAttribute<AssemblyInformationalVersionAttribute>()?.InformationalVersion.Split('+')[0] ?? "0.0.0";

    private const string ReadyText = "Ready · syncs when you /reload or log out in WoW";

    private readonly SynchronizationContext _ui;
    private readonly NotifyIcon _tray;
    private readonly ToolStripMenuItem _status;
    private readonly FileLog _log;
    private readonly SyncEngine _engine;
    private readonly AppConfig _config;
    private readonly TokenStore _tokens = new(AppPaths.Token);
    private readonly ToolStripMenuItem _linkedAs = new() { Enabled = false, Visible = false };
    private readonly ToolStripMenuItem _link;
    private readonly ToolStripMenuItem _updateItem = new() { Visible = false };
    private readonly Updater _updater;
    private readonly System.Windows.Forms.Timer _updateTimer = new() { Interval = 20_000 };
    private readonly System.Windows.Forms.Timer _crewTimer = new() { Interval = 60_000 };
    private readonly Core.Inbox.InboxRefresher _crew;
    private bool _updating;
    private bool _bundledAddonPending;
    private string? _token;
    private SavedVariablesWatcher? _watcher;
    private WowFlavorFolder? _flavor;
    private bool _otherWowFound;

    // What the status window shows besides the basics.
    private SyncState _sync = SyncState.Waiting;
    private string _syncText = ReadyText;
    private string? _addonProblem;
    private string? _appUpdate;
    private bool _linking;
    private string? _linkCode;
    private string? _linkProblem;
    private CancellationTokenSource? _linkCts;

    /// <summary>What clicking the balloon on screen does; null when it only informs.</summary>
    private Action? _balloonAction;

    private readonly bool _showStatusOnStart;
    private StatusWindow? _statusWindow;
    private JournalsWindow? _journals;
    private Form? _dialogOwner;

    public TrayApp(bool showStatus, EventWaitHandle showRequests)
    {
        _showStatusOnStart = showStatus;
        // Work posted from background threads (sync results, a second start asking to show the status window) must
        // run on this UI thread. Whatever context happens to be current here may be a plain thread-pool one, so
        // install WinForms' own explicitly.
        _ui = new WindowsFormsSynchronizationContext();
        SynchronizationContext.SetSynchronizationContext(_ui);
        _log = new FileLog(AppPaths.Logs);
        _config = AppConfig.Load(AppPaths.Config);
        _token = _tokens.Load();
        _engine = new SyncEngine(new SyncStateStore(AppPaths.State), _log,
            () => _token is null ? null : ServerClient.Create(_config.ServerUrl, _token, InstalledAddon()));
        _link = new ToolStripMenuItem("", null, (_, _) => LinkOrUnlink());
        _updater = new Updater(new HttpClient { Timeout = TimeSpan.FromMinutes(5) }, _log);
        Updater.CleanupAfterUpdate(Environment.ProcessPath);
        AppInstall.CleanUpLegacyCopy(_config, _log);
        _updateItem.Click += (_, _) => { if (_bundledAddonPending) InstallBundledAddon(); };
        _updateTimer.Tick += async (_, _) =>
        {
            _updateTimer.Interval = (int)TimeSpan.FromMinutes(30).TotalMilliseconds; // first check soon after start, then every 30 min
            await CheckForUpdates(manual: false);
        };
        _updateTimer.Start();

        // Crew data for the in-game view, between your own syncs: every 2 min while WoW runs, else every 15 min.
        _crew = new Core.Inbox.InboxRefresher(_log, () => _token is null ? null : ServerClient.Create(_config.ServerUrl, _token, InstalledAddon()));
        _crewTimer.Tick += (_, _) =>
        {
            if (_flavor is not { } flavor || _token is null) return;
            var playing = Core.Inbox.InboxRefresher.WowRunning();
            if (_crew.Due(playing, DateTimeOffset.UtcNow)) _ = Task.Run(() => _crew.RefreshAsync(flavor.Path));
        };
        _crewTimer.Start();

        _status = new ToolStripMenuItem("Starting…") { Enabled = false };
        var notify = new ToolStripMenuItem("Sync &notifications") { Checked = _config.ShowSyncNotifications, CheckOnClick = true };
        notify.CheckedChanged += (_, _) => { _config.ShowSyncNotifications = notify.Checked; _config.Save(AppPaths.Config); };

        var menu = new ContextMenuStrip();
        menu.Items.Add(new ToolStripMenuItem($"Crewlog {Version}") { Enabled = false });
        menu.Items.Add(_status);
        // The default action (what a left-click on the icon does) is the bold one.
        menu.Items.Add(new ToolStripMenuItem("&Open Crewlog", null, (_, _) => ShowStatus()) { Font = new Font(SystemFonts.MenuFont ?? Control.DefaultFont, FontStyle.Bold) });
        menu.Items.Add(_updateItem);
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add(_linkedAs);
        menu.Items.Add(_link);
        menu.Items.Add("Crewlog &website", null, (_, _) => OpenWebsite());
        menu.Items.Add("&Journals", null, (_, _) => ShowJournals());
        menu.Items.Add("&Sync now", null, (_, _) => SyncNow());
        menu.Items.Add(notify);
        ToolStripMenuItem? autostart = null;
        if (AppInstall.IsInstalled)
        {
            autostart = new ToolStripMenuItem("Start with &Windows") { Checked = AppInstall.StartsWithWindows, CheckOnClick = true };
            autostart.Click += (_, _) => { AppInstall.SetAutostart(autostart.Checked); Changed(); };
            menu.Items.Add(autostart);
        }
        menu.Items.Add("Check for &updates", null, async (_, _) => await CheckForUpdates(manual: true));
        // What you only need when something's off, out of the way of the everyday items.
        var trouble = new ToolStripMenuItem("&Troubleshooting");
        trouble.DropDownItems.Add("Open today's &log", null, (_, _) => Shell.OpenPath(_log.CurrentFile, _log));
        trouble.DropDownItems.Add("Open log &folder", null, (_, _) => Shell.OpenPath(AppPaths.Logs, _log));
        trouble.DropDownItems.Add("&Choose WoW folder…", null, (_, _) => ChooseFolder());
        trouble.DropDownItems.Add("Se&rver address…", null, (_, _) => ChangeServer());
        menu.Items.Add(trouble);
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add("E&xit", null, (_, _) => ExitThread());
        // The status window can change these too: read them fresh each time the menu opens.
        menu.Opening += (_, _) =>
        {
            if (autostart is not null) autostart.Checked = AppInstall.StartsWithWindows;
            UpdateLinkItem();
        };
        UpdateLinkItem();

        _tray = new NotifyIcon
        {
            Icon = LoadIcon(),
            Text = $"Crewlog {Version}",
            ContextMenuStrip = menu,
            Visible = true,
        };
        _tray.MouseClick += (_, e) => { if (e.Button == MouseButtons.Left) ShowStatus(); };
        // Another start of Crewlog while this one runs: show this one's status window.
        ThreadPool.RegisterWaitForSingleObject(showRequests, (_, _) => _ui.Post(_ => ShowStatus(), null), null, Timeout.Infinite, executeOnlyOnce: false);
        _tray.BalloonTipClicked += (_, _) =>
        {
            var action = _balloonAction;
            _balloonAction = null;
            action?.Invoke();
        };

        _log.Info($"Crewlog client {Version} started ({(AppInstall.IsInstalled ? "installed" : "portable")})");
        AnnounceUpdate();
        if (AppInstall.IsInstalled) AppInstall.RefreshAutostartEntry();
        StartWatching(_config.ResolveFlavor(), announce: false);
        if (_showStatusOnStart) _ui.Post(_ => ShowStatus(), null);
    }

    /// <summary>A balloon by the tray icon. Clicking it runs <paramref name="onClick"/> (if any) and nothing else.</summary>
    private void ShowBalloon(int ms, string title, string text, ToolTipIcon icon, Action? onClick = null)
    {
        _balloonAction = onClick;
        _tray.ShowBalloonTip(ms, title, text, icon);
    }

    /// <summary>The status window: running, where to find it, what's left to do. One at a time.</summary>
    private void ShowStatus()
    {
        if (_statusWindow is { IsDisposed: false })
        {
            _statusWindow.RefreshState();
            if (_statusWindow.WindowState == FormWindowState.Minimized) _statusWindow.WindowState = FormWindowState.Normal;
            _statusWindow.Activate();
            return;
        }
        _statusWindow = new StatusWindow(CurrentStatus, new StatusActions(
            ChooseFolder, InstallBundledAddon, () => _ = RetryAddonUpdate(), Link, CancelLink, SyncNow,
            () => Shell.OpenPath(_log.CurrentFile, _log), OpenWebsite,
            on => AppInstall.SetAutostart(on)), WindowIcon());
        _statusWindow.Show();
    }

    /// <summary>Something the status window shows changed: show it there now.</summary>
    private void Changed()
    {
        if (_statusWindow is not { IsDisposed: false } w || !w.IsHandleCreated) return;
        if (w.InvokeRequired) w.BeginInvoke(new Action(w.RefreshState));
        else w.RefreshState();
    }

    private AppStatus CurrentStatus() => new(
        Version,
        _flavor?.Path,
        _otherWowFound,
        InstalledAddon(),
        _addonProblem,
        _token is null ? null : _config.LinkedAs ?? "you",
        _linking,
        _linkCode,
        _linkProblem,
        _sync,
        _syncText,
        _appUpdate,
        AppInstall.IsInstalled,
        AppInstall.IsInstalled && AppInstall.StartsWithWindows,
        AppInstall.FirstRun);

    // The tray gets its own simplified compass (docs/brand/icons/crewlog-tray.ico), loaded at the exact size the
    // taskbar uses (16 px at 100 %, 20 at 125 %, …): the detailed emblem scaled down turns into a blur.
    /// <summary>Title bars and the taskbar button of Crewlog's windows: the full emblem.</summary>
    private static Icon? WindowIcon()
    {
        using var s = Assembly.GetExecutingAssembly().GetManifestResourceStream("crewlog.ico");
        return s is null ? null : new Icon(s);
    }

    private static Icon LoadIcon()
    {
        using var s = Assembly.GetExecutingAssembly().GetManifestResourceStream("tray.ico");
        return s is null ? SystemIcons.Application : new Icon(s, SystemInformation.SmallIconSize);
    }

    /// <summary>Message boxes and dialogs sit on the status window when it's open, otherwise on an invisible
    /// always-on-top window, so they never open behind the game.</summary>
    private IWin32Window DialogOwner()
    {
        if (_statusWindow is { IsDisposed: false, Visible: true } w) return w;
        _dialogOwner ??= new Form
        {
            ShowInTaskbar = false, TopMost = true, FormBorderStyle = FormBorderStyle.None,
            StartPosition = FormStartPosition.Manual, Location = new Point(-32000, -32000), Size = new Size(1, 1),
        };
        _ = _dialogOwner.Handle;
        return _dialogOwner;
    }

    private DialogResult Ask(string text, MessageBoxButtons buttons, MessageBoxIcon icon, string title = "Crewlog",
        MessageBoxDefaultButton defaultButton = MessageBoxDefaultButton.Button1) =>
        MessageBox.Show(DialogOwner(), text, title, buttons, icon, defaultButton);

    private void Tell(string text, MessageBoxIcon icon = MessageBoxIcon.Information) => Ask(text, MessageBoxButtons.OK, icon);

    private void StartWatching(WowFlavorFolder? flavor, bool announce)
    {
        _watcher?.Dispose();
        _watcher = null;
        _flavor = flavor;
        _addonProblem = null;

        if (flavor is null)
        {
            _otherWowFound = WowInstallLocator.FindAll().Count > 0;
            var what = _otherWowFound ? "Found World of Warcraft, but not WoW Forever" : "WoW Forever not found";
            SetSync(SyncState.Waiting, what);
            _log.Warn(_otherWowFound ? "Found WoW, but no WoW Forever folder. Choose the folder from the tray menu." : "No WoW install found. Choose the folder from the tray menu.");
            ShowBalloon(8000, "Crewlog", what + ". Click to choose its folder.", ToolTipIcon.Warning, ChooseFolder);
            return;
        }
        _otherWowFound = false;

        _watcher = new SavedVariablesWatcher(flavor);
        _watcher.Changed += file => ThreadPool.QueueUserWorkItem(_ => HandleChange(file));
        _watcher.Start();
        _log.Info($"Watching {_watcher.WtfAccountPath}");
        SetSync(SyncState.Waiting, ReadyText);
        if (announce) ShowBalloon(4000, "Crewlog", $"Crewlog now uses {flavor.Path}", ToolTipIcon.Info);
        OfferBundledAddonIfMissing();
        _watcher.RescanAll();
    }

    private void HandleChange(string file)
    {
        SyncResult result;
        try
        {
            result = _engine.ProcessAsync(file).GetAwaiter().GetResult();
        }
        catch (Exception ex)
        {
            _log.Error("Sync failed", ex);
            _ui.Post(_ => SetSync(SyncState.ReadFailed, "Something went wrong while syncing. The log has the details.", "Sync failed · see the log"), null);
            return;
        }

        _ui.Post(_ =>
        {
            var at = DateTime.Now.ToString("HH:mm");
            if (!result.Ok)
            {
                SetSync(SyncState.ReadFailed, "Couldn't read your quest data. Try again after the next /reload, or look in the log.", "Couldn't read your quest data");
                return;
            }
            if (result.Pushed)
                SetSync(SyncState.Ok, $"Synced {at} · {result.NewEvents.Count} new");
            else if (result.Unlinked)
            {
                LinkLost();
                SetSync(SyncState.NotLinked, "Saved on this PC · link Discord to share");
            }
            else if (_token is null)
                SetSync(SyncState.NotLinked, "Saved on this PC · link Discord to share");
            else
                SetSync(SyncState.UploadFailed, $"Saved on this PC at {at}, but not sent. {result.PushError}", "Not sent to the website · see Crewlog");
            if (result.NewEvents.Count > 0 && _config.ShowSyncNotifications && result.Save is { } save)
            {
                var names = save.Characters.ToDictionary(c => c.Guid, c => c.Name ?? "?");
                var who = string.Join(", ", result.NewEvents.Select(e => names.GetValueOrDefault(e.CharacterGuid, "?")).Distinct());
                var title = result.Pushed ? $"{who} synced" : $"{who} saved";
                ShowBalloon(4000, title, $"{result.NewEvents.Count} new quest event(s) recorded.", ToolTipIcon.Info);
            }
        }, null);
    }

    /// <summary>The website no longer accepts this PC's link (it was removed there): forget it here and say so once.</summary>
    private void LinkLost()
    {
        if (_token is null) return; // already handled (several saves can report it)
        _log.Warn("The website no longer accepts this PC's link; link it again");
        _tokens.Clear();
        _token = null;
        _config.LinkedAs = null;
        _config.Save(AppPaths.Config);
        _linkProblem = "This PC is no longer linked. Link it again with Discord.";
        UpdateLinkItem();
        ShowBalloon(8000, "Crewlog", "This PC is no longer linked to the website. Click to link it again.", ToolTipIcon.Warning, Link);
        Changed();
    }

    private void UpdateLinkItem()
    {
        _linkedAs.Visible = _token is not null && !_linking;
        _linkedAs.Text = $"Linked as {_config.LinkedAs ?? "you"}";
        _link.Text = _linking ? "&Linking with Discord…" : _token is null ? "&Link with Discord…" : "&Unlink this PC…";
    }

    private void LinkOrUnlink()
    {
        if (_linking) ShowStatus();
        else if (_token is not null) Unlink();
        else Link();
    }

    private async void Unlink()
    {
        if (_token is not { } token) return;
        var who = _config.LinkedAs ?? "your account";
        if (Ask($"Unlink this PC from {who}?{Environment.NewLine}{Environment.NewLine}Your quests stay saved on the website. " +
                "This PC stops syncing until you link it again.", MessageBoxButtons.YesNo, MessageBoxIcon.Question, "Unlink this PC",
                MessageBoxDefaultButton.Button2) != DialogResult.Yes) return;
        // Tell the server, so the token stops working there too (a copy of it is useless after this).
        var reached = true;
        try { await ServerClient.Create(_config.ServerUrl, token).UnlinkAsync(); }
        catch (Exception ex) when (ex is HttpRequestException or TaskCanceledException or ServerException)
        {
            // Already unlinked on the website: nothing more to do there.
            reached = FriendlyError.IsUnlinked(ex);
            if (!reached) _log.Warn("Couldn't unlink on the server (remove it on the website's Linked PCs page): " + FriendlyError.ForLog(ex));
        }
        _tokens.Clear();
        _token = null;
        _linkProblem = null;
        _config.LinkedAs = null;
        _config.Save(AppPaths.Config);
        UpdateLinkItem();
        _log.Info("Unlinked this PC");
        if (_sync is SyncState.Ok or SyncState.UploadFailed) SetSync(SyncState.NotLinked, "Saved on this PC · link Discord to share");
        Changed();
        if (!reached)
            Tell($"Unlinked on this PC, but {FriendlyError.SiteName(_config.ServerUrl)} couldn't be reached. " +
                 $"Remove '{Environment.MachineName}' under Linked PCs on the website.", MessageBoxIcon.Warning);
    }

    private async void Link()
    {
        if (_linking || _token is not null)
        {
            ShowStatus();
            return;
        }
        _linking = true;
        _linkCode = null;
        _linkProblem = null;
        using var cts = new CancellationTokenSource();
        _linkCts = cts;
        UpdateLinkItem();
        // The code and a Cancel button stay in the status window; the balloon is an extra.
        ShowStatus();
        Changed();
        try
        {
            var client = ServerClient.Create(_config.ServerUrl);
            var start = await client.StartDeviceLoginAsync(Environment.MachineName, cts.Token);
            _linkCode = start.UserCode;
            Changed();
            _log.Info($"Linking: open {start.VerifyUrl} and confirm code {start.UserCode}");
            ShowBalloon(10000, $"Code {start.UserCode}", "Log in with Discord in your browser and check that it shows this code.", ToolTipIcon.Info, ShowStatus);
            Shell.OpenPage(start.VerifyUrl, _config.ServerUrl, _log);
            var (token, user) = await client.WaitForApprovalAsync(start, cts.Token);
            _tokens.Save(token);
            _token = token;
            _config.LinkedAs = user;
            _config.Save(AppPaths.Config);
            _log.Info($"Linked to {user} on {_config.ServerUrl}");
            ShowBalloon(4000, "Crewlog", $"Linked to {user}. Syncing now.", ToolTipIcon.Info, ShowStatus);
            _watcher?.RescanAll();
        }
        catch (OperationCanceledException) when (cts.IsCancellationRequested)
        {
            _log.Info("Linking cancelled");
        }
        catch (Exception ex) when (ex is ServerException or HttpRequestException or TaskCanceledException or System.Text.Json.JsonException)
        {
            _log.Warn("Linking failed: " + FriendlyError.ForLog(ex));
            _linkProblem = "Linking didn't finish. " + FriendlyError.Describe(ex, _config.ServerUrl);
            ShowBalloon(6000, "Crewlog", _linkProblem, ToolTipIcon.Warning, ShowStatus);
        }
        finally
        {
            _linking = false;
            _linkCode = null;
            _linkCts = null;
            UpdateLinkItem();
            Changed();
        }
    }

    private void CancelLink() => _linkCts?.Cancel();

    private void ChangeServer()
    {
        var owner = DialogOwner();
        using var dlg = new ServerPrompt(_config.ServerUrl, _token is not null, centerOnOwner: owner is StatusWindow);
        if (dlg.ShowDialog(owner) != DialogResult.OK || dlg.Url == _config.ServerUrl) return;
        // A token belongs to one server: changing servers means linking again.
        _linkCts?.Cancel();
        _config.ServerUrl = dlg.Url;
        _config.LinkedAs = null;
        _config.Save(AppPaths.Config);
        _tokens.Clear();
        _token = null;
        _linkProblem = null;
        UpdateLinkItem();
        if (_sync is SyncState.Ok or SyncState.UploadFailed) SetSync(SyncState.NotLinked, "Saved on this PC · link Discord to share");
        Changed();
        _log.Info($"Server changed to {dlg.Url}; link this PC again");
        ShowBalloon(5000, "Crewlog", $"Server set to {dlg.Url}. Click to link this PC with Discord.", ToolTipIcon.Info, Link);
    }

    /// <summary>Fresh install: the addon isn't in WoW yet, so offer the copy bundled in this exe right away (works offline).</summary>
    private void OfferBundledAddonIfMissing()
    {
        _bundledAddonPending = false;
        _updateItem.Visible = false;
        if (_flavor is not { } flavor || Updater.InstalledAddonVersion(flavor) is not null) return;
        using var zip = BundledAddon();
        if (zip is null) return;
        var version = Updater.AddonVersionInZip(zip) ?? "?";
        _updateItem.Text = "&Install the Crewlog addon";
        _updateItem.Visible = true;
        _bundledAddonPending = true;
        ShowBalloon(10000, "Install the Crewlog addon",
            $"The addon isn't in WoW Forever yet. Click to install version {version} into {flavor.Name}\\Interface\\AddOns.", ToolTipIcon.Info,
            InstallBundledAddon);
        _log.Info($"Addon not installed in {flavor.AddOnsPath}; offering bundled {version}");
        Changed();
    }

    private static Stream? BundledAddon() => Assembly.GetExecutingAssembly().GetManifestResourceStream("addon.zip");

    private void InstallBundledAddon()
    {
        if (_flavor is not { } flavor) return;
        using var zip = BundledAddon();
        if (zip is null) return;
        try
        {
            _updater.InstallAddonFromZip(zip, flavor);
            _bundledAddonPending = false;
            _updateItem.Visible = false;
            _addonProblem = null;
            ShowBalloon(8000, "Crewlog addon installed",
                "Restart WoW Forever (or start it) and the addon is ready. Type /cl in-game to check.", ToolTipIcon.Info);
        }
        catch (Exception ex) when (ex is IOException or InvalidDataException or UnauthorizedAccessException)
        {
            _log.Error("Addon install failed", ex);
            Tell("Couldn't install the addon. " + AddonError(ex) + Environment.NewLine + Environment.NewLine +
                "If WoW is installed under Program Files, try running Crewlog as administrator once.", MessageBoxIcon.Warning);
        }
        Changed();
    }

    /// <summary>Plain words for a failed addon install or update.</summary>
    private string AddonError(Exception ex) => ex switch
    {
        UnauthorizedAccessException => "Windows didn't let Crewlog write to WoW's AddOns folder.",
        InvalidDataException => "The addon download was damaged. Try again in a bit.",
        IOException => "WoW's AddOns folder couldn't be written to. Close WoW and try again.",
        _ => FriendlyError.Describe(ex, _config.ServerUrl),
    };

    /// <summary>The addon version installed in WoW's folder (read from its .toc), sent with every call.</summary>
    private string? InstalledAddon() => _flavor is { } f ? Updater.InstalledAddonVersion(f) : null;

    /// <summary>
    /// Updates install themselves (DESIGN §7):
    /// - the addon: downloaded and swapped in, a balloon says to /reload (a fresh install still asks first);
    /// - the app (installed through Crewlog-Setup.exe): Velopack downloads the new version (only what changed) and
    ///   restarts into it. Portable development copies don't update.
    /// </summary>
    private async Task CheckForUpdates(bool manual)
    {
        if (_updating) return;
        _updating = true;
        try
        {
            await UpdateAddon(manual);
            await UpdateApp(manual);
        }
        finally
        {
            _updating = false;
        }
    }

    /// <summary>The Addon row's "Try again": only the addon.</summary>
    private async Task RetryAddonUpdate()
    {
        if (_updating) return;
        _updating = true;
        try { await UpdateAddon(manual: true); }
        finally { _updating = false; }
    }

    private async Task UpdateAddon(bool manual)
    {
        UpdateStatus? status;
        try
        {
            status = await _updater.CheckAsync(_config.ServerUrl, _flavor);
        }
        catch (Exception ex) when (ex is HttpRequestException or TaskCanceledException or System.Text.Json.JsonException)
        {
            _log.Warn("Update check failed: " + ex.Message);
            if (manual) Tell("Couldn't check for updates. " + FriendlyError.Describe(ex, _config.ServerUrl), MessageBoxIcon.Warning);
            return;
        }
        // A missing addon is offered (it touches the WoW folder for the first time); an installed one just updates.
        if (status is not { AddonUpdate: true } || status.AddonMissing || _flavor is not { } flavor)
        {
            if (_addonProblem is not null) { _addonProblem = null; Changed(); }
            return;
        }
        try
        {
            await _updater.InstallAddonAsync(status.Release, flavor);
            _addonProblem = null;
            ShowBalloon(6000, "Crewlog addon updated",
                $"Addon {status.Release.AddonVersion} is in place. /reload in WoW (or restart it) to load it.", ToolTipIcon.Info);
        }
        catch (Exception ex) when (ex is HttpRequestException or IOException or InvalidDataException or UnauthorizedAccessException or TaskCanceledException)
        {
            _log.Error("Addon update failed", ex);
            _addonProblem = AddonError(ex);
            if (manual) Tell("The addon update didn't go through and nothing was changed. " + _addonProblem, MessageBoxIcon.Warning);
        }
        Changed();
    }

    private async Task UpdateApp(bool manual)
    {
        if (!AppInstall.IsInstalled)
        {
            if (manual) Tell($"This is a portable copy of Crewlog {Version}; it doesn't update itself. Get the installer from the website for automatic updates.");
            return;
        }
        try
        {
            var mgr = AppInstall.Updates(_config.ServerUrl);
            var update = await mgr.CheckForUpdatesAsync();
            if (update is null)
            {
                if (manual) Tell($"Crewlog {Version} is up to date.");
                return;
            }
            var to = update.TargetFullRelease.Version.ToString();
            _log.Info($"Updating Crewlog {Version} → {to}");
            _appUpdate = $"Downloading Crewlog {to}… It restarts by itself when it's ready.";
            Changed();
            if (manual) ShowBalloon(6000, "Updating Crewlog", $"Downloading {to}. Crewlog restarts by itself when it's ready.", ToolTipIcon.Info, ShowStatus);
            await mgr.DownloadUpdatesAsync(update);
            _config.UpdatedFrom = Version;
            _config.Save(AppPaths.Config);
            _log.Info($"Restarting into {to}");
            // Exits this process. An update the player asked for reopens the status window; an automatic one stays
            // quiet (just the "updated" balloon).
            mgr.ApplyUpdatesAndRestart(update, [manual ? Program.ShowStatusArg : "--autostart"]);
        }
        catch (Exception ex) when (ex is HttpRequestException or IOException or TaskCanceledException or InvalidOperationException or UnauthorizedAccessException)
        {
            _log.Warn("App update failed, trying again later: " + ex.Message);
            _appUpdate = null;
            Changed();
            if (manual)
                Tell("The update didn't go through and nothing was changed. " +
                     (ex is HttpRequestException or TaskCanceledException ? FriendlyError.Describe(ex, _config.ServerUrl) : "Try again in a bit."), MessageBoxIcon.Warning);
        }
    }

    /// <summary>After an automatic update: say so once.</summary>
    private void AnnounceUpdate()
    {
        if (_config.UpdatedFrom is not { } from || from == Version) return;
        _config.UpdatedFrom = null;
        _config.Save(AppPaths.Config);
        ShowBalloon(5000, $"Crewlog updated to {Version}", "Click to see what's new.", ToolTipIcon.Info,
            () => Shell.OpenKnownPage(Shell.ReleaseNotesUrl(Version), _log));
    }

    private void ShowJournals()
    {
        if (_token is null)
        {
            if (Ask("Journals need this PC to be linked with Discord. Link it now?", MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes)
                Link();
            return;
        }
        if (_journals is { IsDisposed: false })
        {
            if (_journals.WindowState == FormWindowState.Minimized) _journals.WindowState = FormWindowState.Normal;
            _journals.Activate();
            return;
        }
        _journals = new JournalsWindow(ServerClient.Create(_config.ServerUrl, _token, InstalledAddon()), _config.ServerUrl, _log, WindowIcon());
        _journals.Show();
        _journals.Activate();
    }

    private void OpenWebsite() => Shell.OpenPage(_config.ServerUrl.TrimEnd('/') + "/home", _config.ServerUrl, _log);

    private void SyncNow()
    {
        if (_watcher is null || _flavor is null) { ChooseFolder(); return; }
        if (_flavor.SavedVariablesFiles(SavedVariablesWatcher.FileName).Any(File.Exists))
            SetSync(SyncState.Waiting, "Syncing…");
        _watcher.RescanAll();
    }

    private void ChooseFolder()
    {
        var owner = DialogOwner();
        using var dlg = new FolderBrowserDialog
        {
            Description = "Choose your World of Warcraft folder (or its _forever_ folder)",
            UseDescriptionForTitle = true,
            InitialDirectory = _flavor?.Path ?? Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86),
        };
        if (dlg.ShowDialog(owner) != DialogResult.OK) return;

        var flavors = WowInstallLocator.FlavorsIn(dlg.SelectedPath).OrderByDescending(f => f.LooksLikeForever).ToList();
        if (flavors.Count == 0)
        {
            Tell("That folder doesn't look like a WoW install (no WTF or Interface folder inside).", MessageBoxIcon.Warning);
            return;
        }
        if (!flavors[0].LooksLikeForever
            && Ask($"That folder has World of Warcraft ({string.Join(", ", flavors.Select(f => f.Name))}), but not WoW Forever. " +
                   $"The Crewlog addon is made for WoW Forever.{Environment.NewLine}{Environment.NewLine}Use {flavors[0].Name} anyway?",
                   MessageBoxButtons.YesNo, MessageBoxIcon.Warning, defaultButton: MessageBoxDefaultButton.Button2) != DialogResult.Yes)
            return;
        _config.WowFlavorPath = flavors[0].Path;
        _config.Save(AppPaths.Config);
        StartWatching(flavors[0], announce: true);
    }

    /// <param name="menuText">Shorter text for the tray menu and hover text, when the full one is long.</param>
    private void SetSync(SyncState state, string text, string? menuText = null)
    {
        _sync = state;
        _syncText = text;
        var line = menuText ?? text;
        _status.Text = line;
        // Hover text: name + version, then the status. Windows allows 127 characters.
        var tip = $"Crewlog {Version}\n{line}";
        _tray.Text = tip.Length > 127 ? tip[..127] : tip;
        Changed();
    }

    protected override void ExitThreadCore()
    {
        _log.Info("Crewlog client stopped");
        _linkCts?.Cancel();
        _watcher?.Dispose();
        _updateTimer.Dispose();
        _crewTimer.Dispose();
        _dialogOwner?.Dispose();
        _tray.Visible = false;
        _tray.Dispose();
        base.ExitThreadCore();
    }
}
