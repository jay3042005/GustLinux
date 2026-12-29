using System.Buffers.Binary;
using System.Diagnostics;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Net.WebSockets;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;
using Microsoft.Win32;

namespace PhoneDesktop;

static class Program
{
    [STAThread]
    static void Main(string[] args)
    {
        using var one = new Mutex(true, "PhoneDesktop.jay", out var first);
        if (!first) return;
        ApplicationConfiguration.Initialize();
        Application.Run(new Tray());
    }
}

/// <summary>Waits for the phone on the cable and shows its desktop when the phone says so.</summary>
sealed class Tray : ApplicationContext
{
    const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run", RunName = "PhoneDesktop";
    static readonly PhysicalAddress Cable = PhysicalAddress.Parse("02-C6-5D-00-00-02");   // set by phone-usb
    readonly NotifyIcon icon;
    readonly Control ui = new();
    readonly ToolStripMenuItem state = new("Phone not connected") { Enabled = false }, start = new("Start desktop") { Enabled = false };
    readonly CancellationTokenSource end = new();
    readonly SemaphoreSlim changed = new(0, 1);
    readonly string key;
    NetworkStream? link;
    DeskWindow? window;

    public Tray()
    {
        _ = ui.Handle;
        key = LoadKey();
        var auto = new ToolStripMenuItem("Start with Windows") { CheckOnClick = true, Checked = Registry.CurrentUser.OpenSubKey(RunKey)?.GetValue(RunName) is string };
        auto.CheckedChanged += (_, _) =>
        {
            using var k = Registry.CurrentUser.CreateSubKey(RunKey);
            if (auto.Checked) k.SetValue(RunName, $"\"{Environment.ProcessPath}\""); else k.DeleteValue(RunName, false);
        };
        start.Click += (_, _) => Say(new { @do = "start" });
        var quit = new ToolStripMenuItem("Exit");
        quit.Click += (_, _) => { end.Cancel(); window?.Close(); icon!.Visible = false; ExitThread(); };
        var menu = new ContextMenuStrip();
        menu.Items.AddRange([state, start, new ToolStripSeparator(), auto, quit]);
        icon = new NotifyIcon { Icon = Picture(), Text = "Phone Desktop", Visible = true, ContextMenuStrip = menu };
        icon.DoubleClick += (_, _) => { if (window != null) window.Activate(); else if (start.Enabled) start.PerformClick(); };
        NetworkChange.NetworkAddressChanged += (_, _) => { if (changed.CurrentCount == 0) changed.Release(); };
        _ = Task.Run(Watch);
    }

    public static Icon Picture() => new(typeof(Tray).Assembly.GetManifestResourceStream("phone.ico")!);

    static string LoadKey()
    {
        var file = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "PhoneDesktop", "key");
        if (File.Exists(file)) return File.ReadAllText(file);
        Directory.CreateDirectory(Path.GetDirectoryName(file)!);
        var k = Convert.ToHexString(RandomNumberGenerator.GetBytes(32));
        File.WriteAllText(file, k);
        return k;
    }

    void Show(string text, bool ready) => ui.BeginInvoke(() => { state.Text = text; start.Enabled = ready; icon.Text = "Phone Desktop: " + text; });
    void Say(object o) { try { if (link is { } s) lock (s) Send(s, 0, JsonSerializer.SerializeToUtf8Bytes(o)); } catch (Exception e) when (e is IOException or ObjectDisposedException) { } }

    public static void Send(Stream s, byte type, ReadOnlySpan<byte> data)
    {
        Span<byte> m = data.Length < 1024 ? stackalloc byte[5 + data.Length] : new byte[5 + data.Length];
        m[0] = type; BinaryPrimitives.WriteInt32LittleEndian(m[1..], data.Length); data.CopyTo(m[5..]);
        s.Write(m);
    }

    async Task Watch()
    {
        while (!end.IsCancellationRequested)
        {
            var nic = NetworkInterface.GetAllNetworkInterfaces().FirstOrDefault(n => n.OperationalStatus == OperationalStatus.Up && Cable.Equals(n.GetPhysicalAddress()));
            if (nic != null)
            {
                try { await Talk(nic.GetIPProperties().GetIPv6Properties().Index); }
                catch (Exception e) when (e is SocketException or IOException or OperationCanceledException or NetworkInformationException or InvalidDataException) { Debug.WriteLine(e.Message); }
                Show("Phone not connected", false);
                await Task.Delay(1000);
            }
            else await changed.WaitAsync(30000);    // Windows says when a network comes
        }
    }

    async Task Talk(int index)
    {
        using var s = new Socket(AddressFamily.InterNetworkV6, SocketType.Stream, ProtocolType.Tcp) { NoDelay = true, ReceiveBufferSize = 1 << 20 };
        using (var limit = new CancellationTokenSource(2000)) await s.ConnectAsync(new IPEndPoint(IPAddress.Parse("fe80::c65:1%" + index), 7465), limit.Token);
        using var net = new NetworkStream(s);
        link = net;
        using var gone = CancellationTokenSource.CreateLinkedTokenSource(end.Token);
        var beat = Task.Run(async () => { try { while (true) { lock (net) Send(net, 7, []); await Task.Delay(1000, gone.Token); } } catch { } });
        try
        {
            Say(new { @do = "hello", name = Environment.MachineName, key });
            var reader = new BufferedStream(net, 1 << 18);
            while (true)
            {
                var (type, data) = await Read(reader, gone.Token);
                if (type != 0) continue;
                var m = JsonDocument.Parse(data).RootElement;
                switch (m.GetProperty("t").GetString())
                {
                    case "state": Show(m.GetProperty("known").GetBoolean() ? m.GetProperty("name").GetString() + " connected" : "Tap Start on the phone", m.GetProperty("known").GetBoolean()); break;
                    case "start": await Desktop(m.GetProperty("name").GetString()!, reader, net, gone.Token); return;
                }
            }
        }
        finally { gone.Cancel(); link = null; await beat; }
    }

    static async Task<(byte, byte[])> Read(Stream s, CancellationToken stop)
    {
        var h = new byte[5];
        await s.ReadExactlyAsync(h, stop);
        var n = BinaryPrimitives.ReadInt32LittleEndian(h.AsSpan(1));
        if (n is < 0 or > 16 << 20) throw new InvalidDataException();
        var d = new byte[5 + n];
        h.CopyTo(d, 0);
        await s.ReadExactlyAsync(d.AsMemory(5), stop);
        return (h[0], h[0] == 0 ? d[5..] : d);
    }

    async Task Desktop(string name, Stream reader, NetworkStream net, CancellationToken stop)
    {
        using var server = new PageServer();
        using var closed = CancellationTokenSource.CreateLinkedTokenSource(stop);
        ui.Invoke(() =>
        {
            window = new DeskWindow(name, server.Url + "#" + Uri.EscapeDataString(name), (t, d) => { try { lock (net) Send(net, t, d); } catch (Exception e) when (e is IOException or ObjectDisposedException) { } });
            window.FormClosed += (_, _) => { try { lock (net) Send(net, 9, []); } catch { } closed.CancelAfter(1500); window = null; };
            window.Show(); window.Activate();
        });
        Show("Desktop is on", false);
        try
        {
            using var page = await server.Page(closed.Token);
            var back = Task.Run(async () =>
            {
                var b = new byte[64];
                try
                {
                    while (true)
                    {
                        var r = await page.ReceiveAsync(b.AsMemory(), closed.Token);
                        if (r.MessageType == WebSocketMessageType.Close) return;
                        if (r.EndOfMessage && r.Count >= 5 && BinaryPrimitives.ReadInt32LittleEndian(b.AsSpan(1)) == r.Count - 5) lock (net) net.Write(b, 0, r.Count);
                    }
                }
                catch (Exception e) when (e is WebSocketException or OperationCanceledException or IOException or ObjectDisposedException) { }
            });
            while (true)
            {
                var (type, data) = await Read(reader, closed.Token);
                if (type is 12 or 13) ui.BeginInvoke(() => window?.Copied(type, data[5..]));
                if (type is 1 or 11 or 14) await page.SendAsync(data.AsMemory(), WebSocketMessageType.Binary, true, closed.Token);
            }
        }
        catch (WebSocketException) { }
        finally { ui.Invoke(() => window?.Close()); }
    }
}

/// <summary>Gives the page to the window, on this computer only and with a secret in the address.</summary>
sealed class PageServer : IDisposable
{
    readonly TcpListener tcp = new(IPAddress.Loopback, 0);
    readonly string secret = Convert.ToHexString(RandomNumberGenerator.GetBytes(16));
    public string Url { get; }
    public PageServer() { tcp.Start(); Url = $"http://127.0.0.1:{((IPEndPoint)tcp.LocalEndpoint).Port}/?{secret}"; }

    public async Task<WebSocket> Page(CancellationToken stop)
    {
        while (true)
        {
            var c = await tcp.AcceptTcpClientAsync(stop);
            c.NoDelay = true;
            var s = c.GetStream();
            var head = new StringBuilder();
            var b = new byte[1];
            while (head.Length < 16384 && !head.ToString().EndsWith("\r\n\r\n") && await s.ReadAsync(b, stop) == 1) head.Append((char)b[0]);
            var lines = head.ToString().Split("\r\n");
            var path = lines[0].Split(' ') is { Length: 3 } l ? l[1] : "";
            var ws = lines.FirstOrDefault(x => x.StartsWith("Sec-WebSocket-Key:", StringComparison.OrdinalIgnoreCase))?[18..].Trim();
            if (path == "/ws?" + secret && ws != null)
            {
                var accept = Convert.ToBase64String(SHA1.HashData(Encoding.ASCII.GetBytes(ws + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11")));
                await s.WriteAsync(Encoding.ASCII.GetBytes($"HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: {accept}\r\n\r\n"), stop);
                return WebSocket.CreateFromStream(s, true, null, TimeSpan.FromSeconds(30));
            }
            var ok = path == "/?" + secret;
            using var res = typeof(PageServer).Assembly.GetManifestResourceStream("page.html")!;
            var body = new byte[ok ? res.Length : 0];
            res.ReadExactly(body);
            await s.WriteAsync(Encoding.ASCII.GetBytes($"HTTP/1.1 {(ok ? "200 OK" : "404 Not Found")}\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: {body.Length}\r\nConnection: close\r\n\r\n"), stop);
            await s.WriteAsync(body, stop);
            c.Close();
        }
    }
    public void Dispose() => tcp.Stop();
}

/// <summary>The window. All keys go to the phone while it is in front, also the Windows key; F11 is full screen, and stays so for the next time.</summary>
sealed class DeskWindow : Form
{
    static readonly Color Back = Color.FromArgb(0x13, 0x11, 0x16);    // as in page.html
    readonly Action<byte, byte[]> send;
    readonly WebView2 web = new() { Dock = DockStyle.Fill, DefaultBackgroundColor = Back };
    readonly Hook hook;       // kept, or it is collected while Windows still calls it
    nint hooked;
    static readonly string LastFull = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "PhoneDesktop", "fullscreen");
    Rectangle before;
    FormWindowState stateBefore;
    bool full, alt, f11;
    uint clipboard;           // the state of Windows' clipboard that the phone knows

    public DeskWindow(string name, string url, Action<byte, byte[]> send)
    {
        this.send = send;
        Text = name; Icon = Tray.Picture(); BackColor = Back; StartPosition = FormStartPosition.CenterScreen;
        var area = Screen.PrimaryScreen!.WorkingArea;
        var w = Math.Min(area.Width * 9 / 10, 1920);
        ClientSize = new Size(w, w * 9 / 16);
        if (Height > area.Height) ClientSize = new Size((area.Height - 60) * 16 / 9, area.Height - 60);
        MinimumSize = new Size(640, 400);
        Controls.Add(web);
        int dark = 1; DwmSetWindowAttribute(Handle, 20, ref dark, 4);
        hook = Key;
        Load += async (_, _) =>
        {
            var data = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "PhoneDesktop", "web");
            await web.EnsureCoreWebView2Async(await CoreWebView2Environment.CreateAsync(null, data, new CoreWebView2EnvironmentOptions("--autoplay-policy=no-user-gesture-required")));
            var o = web.CoreWebView2.Settings;
            o.AreDefaultContextMenusEnabled = o.AreBrowserAcceleratorKeysEnabled = o.AreDevToolsEnabled = o.IsStatusBarEnabled = o.IsZoomControlEnabled = o.IsSwipeNavigationEnabled = false;
            web.CoreWebView2.Navigate(url);
            web.Focus();
        };
        Activated += (_, _) => { if (hooked == 0) hooked = SetWindowsHookEx(13, hook, GetModuleHandle(null), 0); TopMost = full; Copy(); };
        Deactivate += (_, _) => { Release(); TopMost = false; };    // or it would hide what Windows wants to show
        Shown += (_, _) => { if (File.Exists(LastFull)) Full(); };
        FormClosing += (_, _) => Release();
    }

    void Release()
    {
        if (hooked != 0) UnhookWindowsHookEx(hooked);
        hooked = 0; alt = f11 = false;
        send(8, []);
    }

    void Full()
    {
        full = !full;
        if (full)
        {
            var screen = Screen.FromControl(this).Bounds;
            stateBefore = WindowState; before = WindowState == FormWindowState.Normal ? Bounds : RestoreBounds;
            WindowState = FormWindowState.Normal;    // a maximized window leaves the taskbar free
            FormBorderStyle = FormBorderStyle.None; Bounds = screen; TopMost = true;
            File.WriteAllText(LastFull, "");
        }
        else
        {
            TopMost = false; FormBorderStyle = FormBorderStyle.Sizable; Bounds = before; WindowState = stateBefore;
            File.Delete(LastFull);
        }
    }

    /// <summary>What was copied in Windows, when this window comes to the front. Not what a password manager marks as secret.</summary>
    void Copy()
    {
        var now = GetClipboardSequenceNumber();
        if (now == clipboard) return;
        try
        {
            if (Clipboard.ContainsData("ExcludeClipboardContentFromMonitorProcessing") || Clipboard.ContainsData("Clipboard Viewer Ignore")) { }
            else if (Clipboard.ContainsText()) Give(12, Encoding.UTF8.GetBytes(Clipboard.GetText().Replace("\r\n", "\n")));
            else if (Clipboard.GetImage() is { } picture) _ = Task.Run(() =>
            {
                using var m = new MemoryStream();
                using (picture) picture.Save(m, System.Drawing.Imaging.ImageFormat.Png);
                Give(13, m.ToArray());
            });
            clipboard = now;
        }
        catch (ExternalException) { }    // another program has it open; again the next time
    }
    void Give(byte type, byte[] data) { if (data.Length is > 0 and <= 16 << 20) send(type, data); }

    /// <summary>Something was copied on the phone's desktop.</summary>
    public void Copied(byte type, byte[] data)
    {
        try
        {
            var o = new DataObject();
            if (type == 12) o.SetText(Encoding.UTF8.GetString(data).Replace("\r\n", "\n").Replace("\n", "\r\n"));
            else { var m = new MemoryStream(data); o.SetImage(new Bitmap(m)); o.SetData("PNG", false, m); }
            Clipboard.SetDataObject(o, true, 10, 50);
            clipboard = GetClipboardSequenceNumber();
        }
        catch (Exception e) when (e is ExternalException or ArgumentException) { }
    }

    // Scan codes are the evdev codes of Linux up to 88; these are the ones with the E0 prefix.
    // The right Shift has none, but Windows marks it the same way.
    static readonly Dictionary<int, int> Extended = new()
    {
        [0x1c] = 96, [0x1d] = 97, [0x35] = 98, [0x36] = 54, [0x37] = 99, [0x38] = 100, [0x47] = 102, [0x48] = 103, [0x49] = 104, [0x4b] = 105, [0x4d] = 106,
        [0x4f] = 107, [0x50] = 108, [0x51] = 109, [0x52] = 110, [0x53] = 111, [0x5b] = 125, [0x5c] = 126, [0x5d] = 127
    };

    nint Key(int n, nint what, ref KeyInfo k)
    {
        if (n < 0 || GetForegroundWindow() != Handle) return CallNextHookEx(0, n, what, ref k);
        var down = what is 0x100 or 0x104;
        if (k.Key == 0x7a) { if (down && !f11) BeginInvoke(Full); f11 = down; return 1; }
        var code = k.Key switch { 0x13 => 119, 0x90 => 69, _ => (k.Flags & 1) != 0 ? Extended.GetValueOrDefault((int)k.Scan) : k.Scan is > 0 and <= 88 ? (int)k.Scan : 0 };
        if (code is 56 or 100) alt = down;
        // Volume and the like, and in a window also Alt+Tab, stay with Windows.
        if (code == 0 || (alt && k.Key == 0x09 && !full)) return CallNextHookEx(0, n, what, ref k);
        send(5, [(byte)code, 0, (byte)(down ? 1 : 0)]);
        return 1;
    }

    protected override void Dispose(bool all) { if (all) web.Dispose(); base.Dispose(all); }

    [StructLayout(LayoutKind.Sequential)] struct KeyInfo { public uint Key, Scan, Flags, Time; public nint Extra; }
    delegate nint Hook(int n, nint what, ref KeyInfo k);
    [DllImport("user32.dll", SetLastError = true)] static extern nint SetWindowsHookEx(int id, Hook f, nint module, uint thread);
    [DllImport("user32.dll")] static extern bool UnhookWindowsHookEx(nint h);
    [DllImport("user32.dll")] static extern nint CallNextHookEx(nint h, int n, nint what, ref KeyInfo k);
    [DllImport("user32.dll")] static extern nint GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetClipboardSequenceNumber();
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern nint GetModuleHandle(string? name);
    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(nint w, int what, ref int value, int size);
}
