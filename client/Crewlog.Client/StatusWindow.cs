using System.Reflection;

namespace Crewlog.Client;

/// <summary>How the last sync went.</summary>
internal enum SyncState { Waiting, Ok, NotLinked, ReadFailed, UploadFailed }

/// <summary>What the status window shows; read fresh from the tray app each time it opens or something changes.</summary>
internal sealed record AppStatus(
    string Version,
    string? WowFolder,
    bool OtherWowFound,
    string? AddonVersion,
    string? AddonProblem,
    string? LinkedAs,
    bool Linking,
    string? LinkCode,
    string? LinkProblem,
    SyncState Sync,
    string SyncText,
    string? AppUpdate,
    bool Installed,
    bool StartsWithWindows,
    bool JustInstalled);

/// <summary>What the status window's buttons do.</summary>
internal sealed record StatusActions(
    Action ChooseFolder,
    Action InstallAddon,
    Action UpdateAddon,
    Action Link,
    Action CancelLink,
    Action SyncNow,
    Action OpenLog,
    Action OpenWebsite,
    Action<bool> SetAutostart);

/// <summary>
/// The heads-up when Crewlog is started by hand (or after installing): it's running, where to find it, and what's
/// still to do (WoW folder, addon, Discord link), each with a button. Branded, and follows Windows light/dark.
/// </summary>
internal sealed class StatusWindow : CrewlogForm
{
    private const int Width96 = 540, Header96 = 108, Footer96 = 60;

    private enum Mark { Ok, Warn, Wait }
    private sealed record RowSpec(string Id, Mark Mark, string Title, string Detail, bool OneLine, params (string Label, Action Run)[] Actions);

    private readonly Func<AppStatus> _status;
    private readonly StatusActions _do;
    private Panel _rows = null!;
    private Label _title = null!, _version = null!, _hint = null!;
    private CheckBox _autostart = null!;
    private string? _shown;
    private bool _refreshing;

    public StatusWindow(Func<AppStatus> status, StatusActions actions, Icon? icon)
    {
        (_status, _do) = (status, actions);
        Text = "Crewlog";
        Icon = icon;
        StartPosition = FormStartPosition.CenterScreen;
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = false;
        MinimizeBox = false;
        ShowInTaskbar = true;
        BuildUi();
        Shown += (_, _) => { RefreshState(); Activate(); };
        // Right after start Windows may not have registered the tray icon yet; look once more for the hidden-icon row.
        var recheck = new System.Windows.Forms.Timer { Interval = 2500 };
        recheck.Tick += (_, _) => { recheck.Dispose(); if (!IsDisposed) RefreshState(); };
        Shown += (_, _) => recheck.Start();
    }

    protected override void BuildUi()
    {
        SuspendLayout();
        ClearUi();
        _shown = null;

        // Header band: emblem + name on the dark band colour of the website.
        var bandBg = HighContrast ? SystemColors.Window : Band;
        var header = new Panel { Dock = DockStyle.Top, Height = S(Header96), BackColor = bandBg };
        var emblem = new PictureBox { Size = S(64, 64), Location = new Point(S(22), S(22)), SizeMode = PictureBoxSizeMode.Zoom, BackColor = bandBg };
        using (var s = Assembly.GetExecutingAssembly().GetManifestResourceStream("emblem.png"))
            if (s is not null) { using var img = Image.FromStream(s); emblem.Image = new Bitmap(img); } // GDI+ needs its own copy once the stream closes
        var textLeft = S(100);
        var textWidth = S(Width96) - textLeft - S(16);
        _title = new Label { AutoSize = false, Size = new Size(textWidth, S(38)), Location = new Point(S(97), S(16)), Font = F(17f, FontStyle.Regular, "Segoe UI Semibold"), UseMnemonic = false };
        _version = new Label { AutoSize = false, Size = new Size(textWidth, S(20)), Location = new Point(textLeft, S(56)), Font = F(9.5f), UseMnemonic = false, AutoEllipsis = true };
        _hint = new Label { AutoSize = false, Size = new Size(textWidth, S(20)), Location = new Point(textLeft, S(77)), Font = F(9f), UseMnemonic = false, AutoEllipsis = true };
        foreach (var l in new[] { _title, _version, _hint }) { l.BackColor = bandBg; l.ForeColor = HighContrast ? SystemColors.WindowText : Color.White; }
        if (!HighContrast) _hint.ForeColor = _version.ForeColor = Color.FromArgb(0xB9, 0xC8, 0xC0);
        header.Controls.AddRange([emblem, _title, _version, _hint]);

        var footer = new Panel { Dock = DockStyle.Bottom, Height = S(Footer96), BackColor = Bg };
        var close = MakeButton("&Got it", primary: true);
        close.Name = "close";
        close.MinimumSize = new Size(S(96), S(34));
        close.Click += (_, _) => Close();
        var web = MakeButton("Open &website");
        web.Name = "web";
        web.Click += (_, _) => _do.OpenWebsite();
        _autostart = new CheckBox { Text = "Start with &Windows", AutoSize = true, ForeColor = Ink, BackColor = Bg, Location = new Point(S(22), S(18)) };
        _autostart.CheckedChanged += (_, _) => { if (!_refreshing) _do.SetAutostart(_autostart.Checked); };
        footer.Controls.AddRange([_autostart, web, close]);
        var right = S(Width96 - 22);
        foreach (var b in new[] { close, web })
        {
            var size = b.GetPreferredSize(Size.Empty);
            b.Location = new Point(right - size.Width, (footer.Height - size.Height) / 2);
            right -= size.Width + S(8);
        }
        AcceptButton = close;
        CancelButton = close;

        _rows = new Panel { Dock = DockStyle.Fill, BackColor = Bg };
        Controls.Add(_rows);
        Controls.Add(footer);
        Controls.Add(header);
        ResumeLayout();
        RefreshState();
    }

    /// <summary>Re-reads the state; called when opened, after each action and whenever the tray app's state changes.</summary>
    public void RefreshState()
    {
        if (IsDisposed) return;
        var s = _status();
        _title.Text = s.JustInstalled ? "Crewlog is installed" : "Crewlog is running";
        _version.Text = $"Version {s.Version}";
        _hint.Text = s.JustInstalled ? "Look for the compass by the clock (^ shows hidden icons)" : "Lives by the clock (^ shows hidden icons)";
        Tips.SetToolTip(_hint, _hint.Text);
        _refreshing = true;
        _autostart.Visible = s.Installed;
        _autostart.Checked = s.StartsWithWindows;
        _refreshing = false;

        var rows = Rows(s, TrayVisibility.IsShown() == false);
        var signature = string.Join("\n", rows.Select(r => $"{r.Id}|{r.Mark}|{r.Detail}|{string.Join(",", r.Actions.Select(a => a.Label))}"));
        if (signature == _shown) return;
        _shown = signature;
        ShowRows(rows);
    }

    private List<RowSpec> Rows(AppStatus s, bool trayHidden)
    {
        var rows = new List<RowSpec>();
        rows.Add(s.WowFolder is { } folder
            ? new RowSpec("wow", Mark.Ok, "WoW Forever", folder, true)
            : new RowSpec("wow", Mark.Warn, "WoW Forever",
                s.OtherWowFound ? "Found World of Warcraft, but not WoW Forever." : "Not found yet.", false, ("&Choose folder…", _do.ChooseFolder)));

        if (s.WowFolder is null)
            rows.Add(new RowSpec("addon", Mark.Wait, "Addon", "Installs once WoW Forever is found.", false));
        else if (s.AddonVersion is not { } v)
            rows.Add(new RowSpec("addon", Mark.Warn, "Addon", "Not installed in WoW yet.", false, ("&Install addon", _do.InstallAddon)));
        else if (s.AddonProblem is { } problem)
            rows.Add(new RowSpec("addon", Mark.Warn, "Addon", $"Version {v} installed, but the update didn't go through. {problem}", false, ("&Try again", _do.UpdateAddon)));
        else
            rows.Add(new RowSpec("addon", Mark.Ok, "Addon", $"Version {v} installed. It updates itself.", false));

        if (s.Linking)
            rows.Add(new RowSpec("link", Mark.Wait, "Discord link", s.LinkCode is { } code
                ? $"Waiting for you in the browser · code {code}. Log in with Discord there and check it shows this code."
                : "Opening your browser…", false, ("&Cancel", _do.CancelLink)));
        else if (s.LinkedAs is { } who)
            rows.Add(new RowSpec("link", Mark.Ok, "Discord link", $"Linked as {who}. Your quests sync to the website.", false));
        else
            rows.Add(new RowSpec("link", Mark.Warn, "Discord link", s.LinkProblem ?? "Link this PC so your quests reach the website.", false, ("&Link Discord…", _do.Link)));

        if (s.WowFolder is null)
            rows.Add(new RowSpec("sync", Mark.Wait, "Syncing", "Starts once WoW Forever is found.", false));
        else
            rows.Add(s.Sync switch
            {
                SyncState.Ok => new RowSpec("sync", Mark.Ok, "Syncing", s.SyncText + ". Syncs again when you /reload or log out in WoW.", false),
                SyncState.ReadFailed or SyncState.UploadFailed => new RowSpec("sync", Mark.Warn, "Syncing", s.SyncText, false,
                    ("&Retry", _do.SyncNow), ("Open &log", _do.OpenLog)),
                SyncState.NotLinked => new RowSpec("sync", Mark.Wait, "Syncing", s.SyncText + ".", false),
                _ => new RowSpec("sync", Mark.Wait, "Syncing", s.SyncText + ". In game, click the compass by the minimap to sync any time.", false),
            });

        if (s.AppUpdate is { } update)
            rows.Add(new RowSpec("update", Mark.Wait, "App update", update, false));
        if (trayHidden)
            rows.Add(new RowSpec("tray", Mark.Warn, "Tray icon", "Windows hid Crewlog's icon. Show it by the clock?", false, ("Show &icon", () => TrayVisibility.Show())));
        return rows;
    }

    // Rows use fixed positions: nested auto-sizing layouts in WinForms can loop and freeze the window.
    private void ShowRows(List<RowSpec> rows)
    {
        // Keep the keyboard where it was: on the same button, or the next one still there.
        var hadFocus = _rows.ContainsFocus;
        var focusedName = hadFocus ? ActiveControl?.Name : null;
        var focusedRow = hadFocus ? _rows.Controls.Cast<Control>().ToList().FindIndex(r => r.ContainsFocus) : -1;

        SuspendLayout();
        _rows.SuspendLayout();
        var old = _rows.Controls.Cast<Control>().ToList();
        _rows.Controls.Clear();
        foreach (var c in old)
        {
            foreach (var l in c.Controls.OfType<Label>()) Tips.SetToolTip(l, null);
            c.Dispose();
        }
        var y = S(10);
        foreach (var spec in rows)
        {
            var row = Row(spec);
            row.Location = new Point(S(22), y);
            _rows.Controls.Add(row);
            y += row.Height + S(6);
        }
        _rows.ResumeLayout();
        ClientSize = new Size(S(Width96), S(Header96) + y + S(4) + S(Footer96));
        ResumeLayout();

        if (!hadFocus) return;
        var target = (focusedName is { Length: > 0 } ? _rows.Controls.Find(focusedName, true).FirstOrDefault() : null)
            ?? _rows.Controls.Cast<Control>().Skip(Math.Max(0, focusedRow)).SelectMany(r => r.Controls.OfType<Button>()).FirstOrDefault()
            ?? AcceptButton as Control;
        target?.Focus();
    }

    private Panel Row(RowSpec spec)
    {
        var width = S(Width96 - 44);
        var row = new Panel { Width = width, BackColor = Bg, Name = spec.Id, AccessibleName = spec.Title };
        var (markBg, markFg, markText, markName) = spec.Mark switch
        {
            Mark.Ok => (HighContrast ? SystemColors.Highlight : Teal, HighContrast ? SystemColors.HighlightText : Color.White, "✓", "Done"),
            Mark.Warn => (HighContrast ? SystemColors.WindowText : Gold, HighContrast ? SystemColors.Window : Band, "!", "Needs you"),
            _ => (HighContrast ? SystemColors.Window : Rule, Ink, "…", "Waiting"),
        };
        var mark = new Label { Text = markText, Size = S(26, 26), TextAlign = ContentAlignment.MiddleCenter, Font = F(11f, FontStyle.Bold), ForeColor = markFg, BackColor = markBg, AccessibleName = markName, UseMnemonic = false };
        if (HighContrast && spec.Mark == Mark.Wait) mark.BorderStyle = BorderStyle.FixedSingle;

        // Buttons first: the text gets what's left of the row.
        var buttons = spec.Actions.Select(a =>
        {
            var b = MakeButton(a.Label, primary: spec.Mark == Mark.Warn && a == spec.Actions[0]);
            b.Name = spec.Id + ":" + a.Label;
            b.Click += (_, _) => { a.Run(); if (!IsDisposed) BeginInvoke(new Action(RefreshState)); };
            return b;
        }).ToList();
        var buttonSizes = buttons.Select(b => b.GetPreferredSize(Size.Empty)).ToList();
        var buttonsWidth = buttonSizes.Sum(z => z.Width) + Math.Max(0, buttons.Count - 1) * S(6);
        var textLeft = S(38);
        var textWidth = width - textLeft - (buttons.Count > 0 ? buttonsWidth + S(12) : 0);

        var headFont = F(10f, FontStyle.Regular, "Segoe UI Semibold");
        var bodyFont = F(9f);
        var headHeight = TextRenderer.MeasureText("Ag", headFont).Height + S(2);
        var head = new Label { Text = spec.Title, AutoSize = false, Size = new Size(textWidth, headHeight), Location = new Point(textLeft, S(4)), ForeColor = Ink, Font = headFont, UseMnemonic = false };
        var flags = TextFormatFlags.WordBreak | TextFormatFlags.TextBoxControl | TextFormatFlags.NoPrefix;
        var bodyHeight = spec.OneLine
            ? TextRenderer.MeasureText("Ag", bodyFont).Height
            : TextRenderer.MeasureText(spec.Detail, bodyFont, new Size(textWidth, int.MaxValue), flags).Height;
        var body = new Label { Text = spec.Detail, AutoSize = false, Size = new Size(textWidth, bodyHeight + S(2)), Location = new Point(textLeft, head.Bottom), ForeColor = Muted, Font = bodyFont, UseMnemonic = false, AutoEllipsis = spec.OneLine };
        if (spec.OneLine) Tips.SetToolTip(body, spec.Detail);

        row.Height = Math.Max(S(56), Math.Max(body.Bottom + S(8), (buttonSizes.Count > 0 ? buttonSizes.Max(z => z.Height) : 0) + S(16)));
        mark.Location = new Point(0, Math.Min(S(12), (row.Height - mark.Height) / 2));
        row.Controls.AddRange([mark, head, body]);
        var x = width - buttonsWidth;
        for (var i = 0; i < buttons.Count; i++)
        {
            buttons[i].Location = new Point(x, (row.Height - buttonSizes[i].Height) / 2);
            x += buttonSizes[i].Width + S(6);
            row.Controls.Add(buttons[i]);
        }
        return row;
    }
}
