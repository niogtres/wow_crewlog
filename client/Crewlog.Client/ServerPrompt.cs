namespace Crewlog.Client;

/// <summary>Tiny dialog to change the server address (e.g. a LAN test server before the public site is live).</summary>
internal sealed class ServerPrompt : CrewlogForm
{
    private const int Width96 = 460;
    private readonly bool _linked;
    private TextBox _url = null!;
    private Label _error = null!;
    private string _text;

    public string Url => _text.Trim().TrimEnd('/');

    public ServerPrompt(string current, bool linked, bool centerOnOwner)
    {
        _text = current;
        _linked = linked;
        Text = "Crewlog server";
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = MinimizeBox = false;
        ShowInTaskbar = false;
        StartPosition = centerOnOwner ? FormStartPosition.CenterParent : FormStartPosition.CenterScreen;
        BuildUi();
    }

    protected override void BuildUi()
    {
        var rebuilding = Controls.Count > 0;
        var error = rebuilding ? _error.Text : null;
        if (rebuilding) _text = _url.Text;
        SuspendLayout();
        ClearUi();
        var inner = S(Width96) - S(32);
        Label Para(string text, Color color) => new()
        {
            Text = text, AutoSize = true, MaximumSize = new Size(inner, 0), ForeColor = color, UseMnemonic = false, Margin = P(0, 0, 0, 8),
        };
        var hint = Para("Server address. Normally https://crewlog.dk. For a test on your own network, e.g. http://192.168.0.10:8080.", Ink);
        _url = new TextBox { Text = _text, Width = inner, Font = F(11f), BackColor = Field, ForeColor = Ink, Margin = P(0, 0, 0, 8), AccessibleName = "Server address" };
        _url.TextChanged += (_, _) => _error.Visible = false;
        var warn = Para("Changing the server unlinks this PC. You link it again with Discord afterwards.", Muted);
        warn.Visible = _linked;
        _error = Para(error ?? "", Danger);
        _error.Visible = error is { Length: > 0 };

        var buttons = new FlowLayoutPanel { FlowDirection = FlowDirection.RightToLeft, WrapContents = false, Margin = P(0, 8, 0, 0), Padding = Padding.Empty, BackColor = Bg };
        var save = MakeButton("&Save", primary: true);
        var cancel = MakeButton("Cancel");
        cancel.DialogResult = DialogResult.Cancel;
        save.Click += (_, _) => Save();
        buttons.Controls.AddRange([cancel, save]); // right to left: Save, then Cancel
        buttons.Size = new Size(inner, save.GetPreferredSize(Size.Empty).Height);
        AcceptButton = save;
        CancelButton = cancel;

        var stack = new FlowLayoutPanel { FlowDirection = FlowDirection.TopDown, WrapContents = false, Location = new Point(S(16), S(16)), AutoSize = true, BackColor = Bg };
        stack.Controls.AddRange([hint, _url, warn, _error, buttons]);
        Controls.Add(stack);
        ResumeLayout();
        var height = stack.GetPreferredSize(new Size(inner, 0)).Height;
        ClientSize = new Size(S(Width96), height + S(32));
        ActiveControl = _url;
    }

    private void Save()
    {
        _text = _url.Text;
        if (!IsValid(Url))
        {
            _error.Text = "That isn't a web address Crewlog can use. It should start with https:// (or http:// on your own network).";
            _error.Visible = true;
            ClientSize = new Size(ClientSize.Width, Controls[0].GetPreferredSize(new Size(S(Width96) - S(32), 0)).Height + S(32));
            _url.Focus();
            _url.SelectAll();
            return;
        }
        DialogResult = DialogResult.OK;
    }

    /// <summary>https anywhere; plain http only on this PC or the local network (a home server), where nobody on the
    /// way can read the sign-in token or change what the app downloads.</summary>
    public static bool IsValid(string url) =>
        Uri.TryCreate(url, UriKind.Absolute, out var u) && (u.Scheme == Uri.UriSchemeHttps || (u.Scheme == Uri.UriSchemeHttp && IsLocal(u)));

    private static bool IsLocal(Uri u)
    {
        if (u.IsLoopback || !u.Host.Contains('.')) return true;
        if (!System.Net.IPAddress.TryParse(u.Host, out var ip) || ip.AddressFamily != System.Net.Sockets.AddressFamily.InterNetwork) return false;
        var b = ip.GetAddressBytes();
        return b[0] == 10 || (b[0] == 172 && b[1] is >= 16 and <= 31) || (b[0] == 192 && b[1] == 168);
    }

    /// <summary>Whether an address the server sent (a link page, a journal) is on that server: the app opens nothing else.</summary>
    public static bool IsOnServer(string? url, string serverUrl) =>
        Uri.TryCreate(url, UriKind.Absolute, out var u) && Uri.TryCreate(serverUrl, UriKind.Absolute, out var s)
            && (u.Scheme == Uri.UriSchemeHttps || u.Scheme == Uri.UriSchemeHttp)
            && string.Equals(u.Host, s.Host, StringComparison.OrdinalIgnoreCase);
}
