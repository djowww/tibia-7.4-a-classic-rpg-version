// Antigas_window.exe: small companion of the game client for borderless fullscreen.
// The client (OTCv8) has no minimize and keeps its fullscreen window always on top.
// The client starts this helper (modules/client_window); it watches the game window and:
//  - minimizes it when its title ends with " #min" (the in-game Minimize button);
//  - drops "always on top" and minimizes the game when another program becomes active
//    while the game is fullscreen (Alt+Tab, Windows key, clicking another window).
// One copy serves every open client and exits by itself after the last one closes. Build: see build.ps1 (.NET Framework csc, no dependencies).
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

static class AntigasWindow
{
    const int GWL_STYLE = -16, GWL_EXSTYLE = -20;
    const uint WS_POPUP = 0x80000000, WS_CAPTION = 0x00C00000, WS_EX_TOPMOST = 0x00000008;
    const int SW_MINIMIZE = 6;
    const uint SWP_NOSIZE = 0x1, SWP_NOMOVE = 0x2, SWP_NOACTIVATE = 0x10;
    static readonly IntPtr HWND_NOTOPMOST = new IntPtr(-2);
    const string MinimizeMark = " #min";

    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr h, int cmd);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr h);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern int GetWindowThreadProcessId(IntPtr h, out int pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);

    static readonly Dictionary<int, int> away = new Dictionary<int, int>();
    // Only minimize a game the player was actually using: Windows may start the game
    // window in the background, and that must not minimize it right away.
    static readonly HashSet<int> hadFocus = new HashSet<int>();
    static readonly StringBuilder title = new StringBuilder(512);

    static void Watch(Process game)
    {
        IntPtr h = game.MainWindowHandle;
        if (h == IntPtr.Zero || !IsWindow(h)) return;
        int ticks;
        away.TryGetValue(game.Id, out ticks);
        away[game.Id] = 0;

        title.Length = 0;
        GetWindowText(h, title, title.Capacity);
        if (title.ToString().EndsWith(MinimizeMark))
        {
            if (!IsIconic(h))
            {
                SetWindowPos(h, HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
                ShowWindow(h, SW_MINIMIZE);
            }
            return;
        }

        uint style = (uint)GetWindowLong(h, GWL_STYLE);
        bool fullscreen = (style & WS_POPUP) != 0 && (style & WS_CAPTION) == 0;
        if (!fullscreen || IsIconic(h)) return;

        IntPtr fg = GetForegroundWindow();
        int fgPid = 0;
        if (fg != IntPtr.Zero) GetWindowThreadProcessId(fg, out fgPid);
        if (fg == IntPtr.Zero) return;
        if (fgPid == game.Id) { hadFocus.Add(game.Id); return; }
        if (!hadFocus.Contains(game.Id)) return;

        // Another program is active for 400 ms (not just a quick flicker): minimize the game.
        if (++ticks < 4) { away[game.Id] = ticks; return; }
        if (((uint)GetWindowLong(h, GWL_EXSTYLE) & WS_EX_TOPMOST) != 0)
            SetWindowPos(h, HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
        ShowWindow(h, SW_MINIMIZE);
        hadFocus.Remove(game.Id);
    }

    static int Main()
    {
        // One helper serves every open client; it exits a few seconds after the last one closes.
        bool created;
        using (var mutex = new Mutex(true, "AntigasWindowHelper", out created))
        {
            if (!created) return 0;
            int idle = 0;
            while (idle < 50)
            {
                Thread.Sleep(100);
                Process[] games = Process.GetProcessesByName("Antigas_gl");
                idle = games.Length == 0 ? idle + 1 : 0;
                foreach (Process game in games)
                {
                    try { Watch(game); } catch { }
                    game.Dispose();
                }
            }
        }
        return 0;
    }
}
