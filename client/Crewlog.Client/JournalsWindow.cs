using Crewlog.Client.Core;
using Crewlog.Client.Core.Server;
using Crewlog.Contracts;

namespace Crewlog.Client;

/// <summary>
/// Which of my toons are in which journal (DESIGN §7): one row per toon, one checkbox column per journal.
/// A tick attaches the toon at once; journals are created and joined on the website.
/// </summary>
internal sealed class JournalsWindow : CrewlogForm
{
    private readonly ServerClient _api;
    private readonly string _site;
    private readonly ILog _log;
    private DataGridView _grid = null!;
    private Label _intro = null!, _status = null!;
    private Button _openJournal = null!, _refresh = null!;
    private JournalsResponse? _data;
    private string _statusText = "Loading…";
    private bool _filling;

    public JournalsWindow(ServerClient api, string site, ILog log, Icon? icon)
    {
        _api = api;
        _site = site.TrimEnd('/');
        _log = log;
        Text = "Crewlog · Journals";
        Icon = icon;
        StartPosition = FormStartPosition.CenterScreen;
        BuildUi();
        Resize += (_, _) => FitText();
        Size = S(660, 400);
        Shown += async (_, _) => await LoadAsync();
    }

    protected override void BuildUi()
    {
        SuspendLayout();
        ClearUi();
        var table = new TableLayoutPanel { Dock = DockStyle.Fill, ColumnCount = 1, RowCount = 4, Padding = P(10, 10, 10, 10), BackColor = Bg };
        table.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
        table.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        table.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
        table.RowStyles.Add(new RowStyle(SizeType.AutoSize));
        table.RowStyles.Add(new RowStyle(SizeType.AutoSize));

        _intro = new Label
        {
            AutoSize = true, ForeColor = Ink, UseMnemonic = false, Margin = P(0, 0, 0, 8),
            Text = "Tick a box to add a toon to a journal. Everyone in that journal sees what the toon is on. " +
                   "Create or join journals on the website.",
        };
        _grid = new DataGridView
        {
            Dock = DockStyle.Fill,
            AllowUserToAddRows = false,
            AllowUserToDeleteRows = false,
            AllowUserToResizeRows = false,
            RowHeadersVisible = false,
            SelectionMode = DataGridViewSelectionMode.CellSelect,
            MultiSelect = false,
            AutoSizeColumnsMode = DataGridViewAutoSizeColumnsMode.AllCells,
            AutoSizeRowsMode = DataGridViewAutoSizeRowsMode.AllCells,
            ColumnHeadersHeightSizeMode = DataGridViewColumnHeadersHeightSizeMode.AutoSize,
            BorderStyle = BorderStyle.FixedSingle,
            EditMode = DataGridViewEditMode.EditOnEnter,
            StandardTab = true,
            AccessibleName = "Toons and journals",
            Margin = P(0, 0, 0, 6),
        };
        _grid.ColumnHeadersDefaultCellStyle.WrapMode = DataGridViewTriState.True;
        if (!HighContrast)
        {
            _grid.EnableHeadersVisualStyles = false;
            _grid.BackgroundColor = Bg;
            _grid.GridColor = Rule;
            _grid.DefaultCellStyle.BackColor = Field;
            _grid.DefaultCellStyle.ForeColor = Ink;
            _grid.DefaultCellStyle.SelectionBackColor = Dark ? Color.FromArgb(0x24, 0x4A, 0x4C) : Color.FromArgb(0xD8, 0xEE, 0xEC);
            _grid.DefaultCellStyle.SelectionForeColor = Ink;
            _grid.ColumnHeadersDefaultCellStyle.BackColor = Dark ? Color.FromArgb(0x1B, 0x2A, 0x33) : Color.FromArgb(0xF1, 0xF4, 0xF3);
            _grid.ColumnHeadersDefaultCellStyle.ForeColor = Ink;
            _grid.ColumnHeadersDefaultCellStyle.SelectionBackColor = _grid.ColumnHeadersDefaultCellStyle.BackColor;
            _grid.ColumnHeadersDefaultCellStyle.SelectionForeColor = Ink;
            _grid.ColumnHeadersDefaultCellStyle.Font = F(9.5f, FontStyle.Regular, "Segoe UI Semibold");
        }
        _grid.CurrentCellDirtyStateChanged += (_, _) => { if (_grid.IsCurrentCellDirty) _grid.CommitEdit(DataGridViewDataErrorContexts.Commit); };
        _grid.CellValueChanged += async (_, e) => await Toggle(e.RowIndex, e.ColumnIndex);
        _grid.ColumnHeaderMouseClick += (_, e) => OpenJournal(e.ColumnIndex);
        _grid.CurrentCellChanged += (_, _) => _openJournal.Enabled = CurrentJournal() is not null;

        _status = new Label { AutoSize = true, ForeColor = Muted, UseMnemonic = false, Margin = P(0, 0, 0, 8), Text = _statusText };

        var buttons = new FlowLayoutPanel { Dock = DockStyle.Fill, FlowDirection = FlowDirection.RightToLeft, WrapContents = false, Margin = Padding.Empty, BackColor = Bg };
        var close = MakeButton("&Close", primary: true);
        _refresh = MakeButton("&Refresh");
        var web = MakeButton("Journals on the &website");
        _openJournal = MakeButton("&Open journal");
        _openJournal.Enabled = false;
        close.Click += (_, _) => Close();
        _refresh.Click += async (_, _) => await LoadAsync();
        web.Click += (_, _) => Shell.OpenPage(_site + "/journals", _site, _log);
        _openJournal.Click += (_, _) => { if (CurrentJournal() is { } j) Shell.OpenPage(j.Url, _site, _log); };
        Tips.SetToolTip(_openJournal, "Opens the journal of the selected column on the website");
        buttons.Controls.AddRange([close, _refresh, web, _openJournal]);
        var all = buttons.Controls.Cast<Control>().Select(b => b.GetPreferredSize(Size.Empty)).ToList();
        buttons.Height = all.Max(z => z.Height);
        CancelButton = close;

        table.Controls.Add(_intro, 0, 0);
        table.Controls.Add(_grid, 0, 1);
        table.Controls.Add(_status, 0, 2);
        table.Controls.Add(buttons, 0, 3);
        Controls.Add(table);
        MinimumSize = new Size(all.Sum(z => z.Width) + all.Count * S(6) + S(40), S(300));
        ResumeLayout();
        FitText();
        Fill();
    }

    /// <summary>Wraps the text lines to the window's width.</summary>
    private void FitText()
    {
        var width = Math.Max(S(100), ClientSize.Width - S(20));
        _intro.MaximumSize = _status.MaximumSize = new Size(width, 0);
    }

    private void SetStatus(string text) => _status.Text = _statusText = text;

    private async Task LoadAsync()
    {
        SetStatus("Loading…");
        _refresh.Enabled = false;
        try
        {
            _data = await _api.JournalsAsync();
        }
        catch (Exception ex) when (ex is ServerException or HttpRequestException or TaskCanceledException or System.Text.Json.JsonException)
        {
            _log.Warn("Couldn't load the journals: " + FriendlyError.ForLog(ex));
            _data = null;
            Fill();
            SetStatus(FriendlyError.Describe(ex, _site));
            if (!IsDisposed) _refresh.Focus();
            return;
        }
        finally
        {
            if (!IsDisposed) _refresh.Enabled = true;
        }
        if (IsDisposed) return;
        Fill();
        SetStatus((_data.Journals.Count, _data.Toons.Count) switch
        {
            (0, _) => "You're not in any journal yet. Create one or join with a key on the website.",
            (_, 0) => "No toons synced yet. Play a little and click the compass on the minimap.",
            _ => $"{_data.Toons.Count} toon(s), {_data.Journals.Count} journal(s). Changes are saved straight away.",
        });
    }

    /// <summary>Puts the loaded data in the grid (empty when nothing is loaded).</summary>
    private void Fill()
    {
        _filling = true;
        _grid.Columns.Clear();
        _grid.Rows.Clear();
        if (_data is { } data)
        {
            _grid.Columns.Add(new DataGridViewTextBoxColumn { HeaderText = "Toon", ReadOnly = true, Frozen = true });
            foreach (var j in data.Journals)
                _grid.Columns.Add(new DataGridViewCheckBoxColumn
                {
                    HeaderText = j.Title + (j.IsOwner ? "" : $"\n({j.OwnerName})"),
                    ToolTipText = $"Click the title to open {j.Title} on the website",
                    Tag = j,
                });
            foreach (var t in data.Toons)
            {
                var row = new List<object> { $"{t.Name}  ·  {t.Level} {t.Class}" };
                row.AddRange(data.Journals.Select(j => (object)j.Attached.Contains(t.Guid)));
                var i = _grid.Rows.Add([.. row]);
                _grid.Rows[i].Tag = t;
            }
        }
        _filling = false;
        _openJournal.Enabled = CurrentJournal() is not null;
    }

    private JournalInfo? CurrentJournal() =>
        _grid.CurrentCell is { ColumnIndex: >= 1 } c ? _grid.Columns[c.ColumnIndex].Tag as JournalInfo : null;

    private void OpenJournal(int column)
    {
        if (column >= 0 && _grid.Columns[column].Tag is JournalInfo j) Shell.OpenPage(j.Url, _site, _log);
    }

    private async Task Toggle(int row, int col)
    {
        if (_filling || row < 0 || col < 1) return;
        if (_grid.Rows[row].Tag is not ToonInfo toon || _grid.Columns[col].Tag is not JournalInfo journal) return;
        var on = _grid.Rows[row].Cells[col].Value is true;
        // One change at a time: the grid keeps focus but takes no ticks until this one is saved.
        _grid.ReadOnly = true;
        UseWaitCursor = true;
        try
        {
            await _api.SetAttachedAsync(journal.Id, toon.Guid, on);
            SetStatus(on ? $"{toon.Name} added to {journal.Title}." : $"{toon.Name} taken out of {journal.Title}.");
        }
        catch (Exception ex) when (ex is ServerException or HttpRequestException or TaskCanceledException)
        {
            _log.Warn("Couldn't change a journal: " + FriendlyError.ForLog(ex));
            SetStatus(FriendlyError.Describe(ex, _site));
            _filling = true;
            _grid.Rows[row].Cells[col].Value = !on;
            _filling = false;
        }
        finally
        {
            if (!_grid.IsDisposed)
            {
                _grid.ReadOnly = false;
                if (_grid.Columns.Count > 0) _grid.Columns[0].ReadOnly = true;
            }
            UseWaitCursor = false;
        }
    }
}
