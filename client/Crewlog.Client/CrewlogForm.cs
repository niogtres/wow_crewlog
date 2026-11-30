using System.Runtime.InteropServices;
using Microsoft.Win32;

namespace Crewlog.Client;

/// <summary>
/// What Crewlog's windows share: the brand palette (follows Windows light/dark, or the system colours in high
/// contrast), sizes that follow the monitor's scaling, a dark title bar in dark mode, and the button style.
/// Forms build their controls in <see cref="BuildUi"/>, which runs again when the window moves to a monitor with
/// other scaling.
/// </summary>
internal abstract class CrewlogForm : Form
{
    /// <summary>Lets a render check draw a window at another scaling than this monitor's.</summary>
    internal static int? DpiOverride { get; set; }

    private readonly Dictionary<(string, float, FontStyle), Font> _fonts = [];
    protected readonly ToolTip Tips = new();

    protected CrewlogForm()
    {
        // Sizes are scaled by hand (S and F below), so WinForms must not scale them again.
        AutoScaleMode = AutoScaleMode.None;
        HighContrast = SystemInformation.HighContrast;
        Dark = !HighContrast && IsDarkMode();
        BackColor = Bg;
        ForeColor = Ink;
    }

    protected bool HighContrast { get; }
    protected bool Dark { get; }

    protected int Dpi => DpiOverride ?? DeviceDpi;

    /// <summary>A size written for 100 % scaling, at this window's scaling.</summary>
    protected int S(int px) => (int)Math.Round(px * Dpi / 96f);
    protected Size S(int w, int h) => new(S(w), S(h));
    protected Padding P(int left, int top, int right, int bottom) => new(S(left), S(top), S(right), S(bottom));

    /// <summary>A font at this window's scaling (pixel based, so it follows the monitor rather than the system).</summary>
    protected Font F(float points, FontStyle style = FontStyle.Regular, string family = "Segoe UI")
    {
        var key = (family, points, style);
        if (!_fonts.TryGetValue(key, out var font))
            _fonts[key] = font = new Font(family, points * Dpi / 72f, style, GraphicsUnit.Pixel);
        return font;
    }

    protected Color Bg => HighContrast ? SystemColors.Window : Dark ? Color.FromArgb(0x15, 0x22, 0x2A) : Color.White;
    protected Color Ink => HighContrast ? SystemColors.WindowText : Dark ? Color.FromArgb(0xE8, 0xEF, 0xEA) : Color.FromArgb(0x17, 0x26, 0x30);
    protected Color Muted => HighContrast ? SystemColors.WindowText : Dark ? Color.FromArgb(0x9E, 0xB0, 0xA9) : Color.FromArgb(0x4A, 0x5B, 0x63);
    protected Color Field => HighContrast ? SystemColors.Window : Dark ? Color.FromArgb(0x1E, 0x2E, 0x37) : Color.White;
    protected Color Rule => HighContrast ? SystemColors.WindowText : Dark ? Color.FromArgb(0x2E, 0x42, 0x4D) : Color.FromArgb(0xD5, 0xDD, 0xDA);
    protected Color Danger => HighContrast ? SystemColors.WindowText : Dark ? Color.FromArgb(0xFF, 0x9C, 0x8F) : Color.FromArgb(0xB3, 0x26, 0x1E);
    protected static readonly Color Gold = Color.FromArgb(0xE3, 0xA2, 0x1A);
    protected static readonly Color Teal = Color.FromArgb(0x2F, 0x96, 0x90);
    protected static readonly Color Band = Color.FromArgb(0x07, 0x0E, 0x12);

    protected Button MakeButton(string text, bool primary = false)
    {
        var b = new Button { Text = text, AutoSize = true, MinimumSize = new Size(0, S(32)), Padding = P(8, 0, 8, 0), Margin = P(6, 0, 0, 0), Font = F(9.5f, FontStyle.Regular, "Segoe UI Semibold") };
        if (HighContrast)
        {
            b.FlatStyle = FlatStyle.System;
            return b;
        }
        b.FlatStyle = FlatStyle.Flat;
        b.Cursor = Cursors.Hand;
        b.FlatAppearance.BorderSize = primary ? 0 : 1;
        b.FlatAppearance.BorderColor = Muted;
        b.BackColor = primary ? Gold : Bg;
        b.ForeColor = primary ? Band : Ink;
        return b;
    }

    /// <summary>Creates (or re-creates) the window's controls at the current scaling.</summary>
    protected abstract void BuildUi();

    /// <summary>Clears the window for <see cref="BuildUi"/>; the old controls and fonts are disposed.</summary>
    protected void ClearUi()
    {
        Tips.RemoveAll();
        var oldControls = Controls.Cast<Control>().ToList();
        var oldFonts = _fonts.Values.ToList();
        _fonts.Clear();
        Controls.Clear();
        Font = F(9.5f);
        foreach (var c in oldControls) c.Dispose();
        foreach (var f in oldFonts) f.Dispose();
    }

    protected override void OnDpiChanged(DpiChangedEventArgs e)
    {
        base.OnDpiChanged(e);
        if (DpiOverride is null) BuildUi();
    }

    protected override void OnHandleCreated(EventArgs e)
    {
        base.OnHandleCreated(e);
        if (!Dark) return;
        try
        {
            var on = 1;
            DwmSetWindowAttribute(Handle, DwmwaUseImmersiveDarkMode, ref on, sizeof(int));
        }
        catch (Exception ex) when (ex is DllNotFoundException or EntryPointNotFoundException) { }
    }

    protected override void Dispose(bool disposing)
    {
        base.Dispose(disposing);
        if (!disposing) return;
        Tips.Dispose();
        foreach (var f in _fonts.Values) f.Dispose();
        _fonts.Clear();
    }

    private static bool IsDarkMode()
    {
        using var key = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize");
        return key?.GetValue("AppsUseLightTheme") is int v && v == 0;
    }

    private const int DwmwaUseImmersiveDarkMode = 20;

    [DllImport("dwmapi.dll")]
    private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attribute, ref int value, int size);
}
