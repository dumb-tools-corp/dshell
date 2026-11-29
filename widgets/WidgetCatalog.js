.pragma library

// Complete catalog of all 34 built-in Quickshell desktop widgets
// (4 core widgets + 30 additional widgets across 6 categories).
var CATEGORIES = ["All", "Active", "Folders", "Core", "Productivity", "System", "Dev", "Time", "Utilities", "Wellness"];

var FOLDER_ICONS = [
    { glyph: "󰉋", name: "Folder" },
    { glyph: "󰟀", name: "Desktop" },
    { glyph: "󰈙", name: "Documents" },
    { glyph: "󰉍", name: "Downloads" },
    { glyph: "󰉏", name: "Pictures" },
    { glyph: "󰲂", name: "Projects" },
    { glyph: "󰌳", name: "Music" },
    { glyph: "󰕧", name: "Videos" },
    { glyph: "󰂺", name: "Books" },
    { glyph: "󰊗", name: "Games" },
    { glyph: "󰚝", name: "Archive" },
    { glyph: "󰋜", name: "Home" },
    { glyph: "󰒓", name: "Config" },
    { glyph: "󰣆", name: "Apps" },
    { glyph: "󰃭", name: "Calendar" },
    { glyph: "󰌾", name: "Private" }
];

var FOLDER_COLORS = ["primary", "secondary", "warning", "success", "color6", "error", "foreground"];

var WIDGETS = [
    // ---- Core (4 existing)
    { id: "clock",        name: "Time & Schedule",   category: "Core",         icon: "󰥔", file: "ClockWidget.qml",
      desc: "Scalable digital clock, ISO week badge, and upcoming dsearch calendar events.",
      cw: 292, ch: 132, ew: 344, eh: 276, x: 36,  y: 84,  defOn: true },
    { id: "system",       name: "CPU & System",      category: "Core",         icon: "󰍛", file: "SystemWidget.qml",
      desc: "Live CPU %, sparkline graph, per-core bars, temperature, RAM, disk & top processes.",
      cw: 292, ch: 158, ew: 368, eh: 344, x: 36,  y: 232, defOn: true },
    { id: "media",        name: "Media Player",      category: "Core",         icon: "󰝚", file: "MediaWidget.qml",
      desc: "Now-playing album art, playback controls, progress bar & multi-player switch via MPRIS.",
      cw: 292, ch: 134, ew: 360, eh: 256, x: 36,  y: 412, defOn: true },
    { id: "weather",      name: "Weather",           category: "Core",         icon: "󰖐", file: "WeatherWidget.qml",
      desc: "Live conditions, feels-like, humidity, wind speed, and 3-day forecast.",
      cw: 268, ch: 132, ew: 356, eh: 268, x: 350, y: 84,  defOn: true, hasSettings: true },

    // ---- Productivity (5 new)
    { id: "pomodoro",     name: "Pomodoro Timer",    category: "Productivity", icon: "󰔟", file: "PomodoroWidget.qml",
      desc: "Focus & break timer (25/5/15m) with progress bar, session count & desktop alerts.",
      cw: 260, ch: 146, ew: 330, eh: 228, x: 640, y: 84,  defOn: false, hasSettings: true },
    { id: "notes",        name: "Quick Scratchpad",  category: "Productivity", icon: "󱞁", file: "NotesWidget.qml",
      desc: "Persistent desk scratchpad with live word/character count and quick copy.",
      cw: 280, ch: 176, ew: 400, eh: 320, x: 640, y: 248, defOn: false },
    { id: "todo",         name: "Task Checklist",    category: "Productivity", icon: "󰄲", file: "TodoWidget.qml",
      desc: "Interactive persistent to-do checklist with completion progress bar.",
      cw: 284, ch: 210, ew: 380, eh: 340, x: 940, y: 84,  defOn: false },
    { id: "habits",       name: "Daily Habits",      category: "Productivity", icon: "󰔚", file: "HabitsWidget.qml",
      desc: "Track daily streaks across core habits with 7-day dot matrix and one-click toggles.",
      cw: 292, ch: 186, ew: 390, eh: 280, x: 940, y: 310, defOn: false, hasSettings: true },
    { id: "countdown",    name: "Event Countdown",   category: "Productivity", icon: "󱎫", file: "CountdownWidget.qml",
      desc: "Live DD:HH:MM:SS countdown to your next deadline, trip, or milestone.",
      cw: 276, ch: 138, ew: 350, eh: 230, x: 640, y: 440, defOn: false, hasSettings: true },

    // ---- System & Hardware (5 new)
    { id: "battery",      name: "Power & Battery",   category: "System",       icon: "󰁹", file: "BatteryWidget.qml",
      desc: "Live charge level, wattage draw, status, and one-click power profile switcher.",
      cw: 268, ch: 142, ew: 344, eh: 240, x: 36,  y: 564, defOn: false },
    { id: "network",      name: "Network Speed",     category: "System",       icon: "󰛳", file: "NetworkSpeedWidget.qml",
      desc: "Real-time RX/TX bandwidth monitor from /proc/net/dev with dual-line sparkline.",
      cw: 280, ch: 146, ew: 364, eh: 256, x: 350, y: 540, defOn: false },
    { id: "storage",      name: "Storage Volumes",   category: "System",       icon: "󰋊", file: "StorageWidget.qml",
      desc: "Mounted filesystem capacities with clean usage bars and free-space alerts.",
      cw: 290, ch: 164, ew: 380, eh: 286, x: 640, y: 540, defOn: false },
    { id: "gpu",          name: "GPU & Thermals",    category: "System",       icon: "󰢮", file: "GpuWidget.qml",
      desc: "Thermal zones, hwmon temperatures, fan RPM, and DRM GPU busy/frequency stats.",
      cw: 276, ch: 152, ew: 360, eh: 272, x: 940, y: 540, defOn: false },
    { id: "audio",        name: "Volume & Output",   category: "System",       icon: "󰕾", file: "AudioWidget.qml",
      desc: "Live PipeWire output volume slider, mute toggle, and quick step buttons.",
      cw: 272, ch: 136, ew: 348, eh: 214, x: 350, y: 390, defOn: false },

    // ---- Dev & Workspace (5 new)
    { id: "git",          name: "Git Repo Pulse",    category: "Dev",          icon: "󰊢", file: "GitWidget.qml",
      desc: "Branch, dirty/staged counts, and recent commits for your active repository.",
      cw: 296, ch: 158, ew: 400, eh: 300, x: 730, y: 84,  defOn: false, hasSettings: true },
    { id: "dsearch",      name: "dsearch Indexer",   category: "Dev",          icon: "󰍉", file: "DsearchWidget.qml",
      desc: "Live dsearch daemon health, OCR/embedding queue counts, and pause/resume toggle.",
      cw: 286, ch: 152, ew: 368, eh: 256, x: 730, y: 260, defOn: false },
    { id: "services",     name: "Systemd Services",  category: "Dev",          icon: "󰒋", file: "ServicesWidget.qml",
      desc: "Live health monitor for key user & system daemons with one-click restart.",
      cw: 284, ch: 184, ew: 364, eh: 296, x: 730, y: 430, defOn: false },
    { id: "workspaces",   name: "Hyprland Overview", category: "Dev",          icon: "󰖲", file: "WorkspacesWidget.qml",
      desc: "Interactive Hyprland workspace grid with active window readout and click-to-jump.",
      cw: 284, ch: 148, ew: 372, eh: 244, x: 1030, y: 84, defOn: false },
    { id: "clipboard",    name: "Clipboard History", category: "Dev",          icon: "󰅌", file: "ClipboardWidget.qml",
      desc: "Recent cliphist entries with one-click re-copy and instant refresh.",
      cw: 296, ch: 184, ew: 396, eh: 310, x: 1030, y: 250, defOn: false },

    // ---- Time & World (5 new)
    { id: "worldclock",   name: "World Clocks",      category: "Time",         icon: "󰥔", file: "WorldClockWidget.qml",
      desc: "Multi-timezone live clock strip (UTC, New York, London, Tokyo, Sydney) with day/night glyphs.",
      cw: 280, ch: 168, ew: 360, eh: 274, x: 350, y: 84,  defOn: false },
    { id: "stopwatch",    name: "Stopwatch & Laps",  category: "Time",         icon: "󰔛", file: "StopwatchWidget.qml",
      desc: "Tenths-of-a-second stopwatch with Start, Pause, Lap splits, and Reset.",
      cw: 264, ch: 142, ew: 332, eh: 264, x: 640, y: 84,  defOn: false },
    { id: "yearprogress", name: "Year Progress",     category: "Time",         icon: "󰃰", file: "YearProgressWidget.qml",
      desc: "Clean progress bars for Today, Week, Month, and Year with remaining days.",
      cw: 276, ch: 158, ew: 348, eh: 232, x: 940, y: 84,  defOn: false },
    { id: "minical",      name: "Mini Calendar",     category: "Time",         icon: "󰃭", file: "MiniCalWidget.qml",
      desc: "Compact interactive month calendar grid with month navigation and Today jump.",
      cw: 268, ch: 236, ew: 332, eh: 292, x: 350, y: 270, defOn: false },
    { id: "sun",          name: "Sun & Daylight",    category: "Time",         icon: "󰖙", file: "SunWidget.qml",
      desc: "Live solar arc canvas, sunrise/sunset estimates, and daylight progress.",
      cw: 280, ch: 162, ew: 360, eh: 244, x: 640, y: 270, defOn: false },

    // ---- Utilities (5 new)
    { id: "calculator",   name: "Quick Calculator",  category: "Utilities",    icon: "󰪚", file: "CalculatorWidget.qml",
      desc: "Tactile desktop keypad calculator with instant expression evaluation & history.",
      cw: 256, ch: 268, ew: 320, eh: 350, x: 940, y: 270, defOn: false },
    { id: "palette",      name: "Theme Palette",     category: "Utilities",    icon: "󰏘", file: "PaletteWidget.qml",
      desc: "Live wallpaper-derived palette swatches — click any color to copy hex, or toggle Dark/Light.",
      cw: 286, ch: 154, ew: 380, eh: 246, x: 350, y: 450, defOn: false },
    { id: "quicklaunch",  name: "Quick Dock",        category: "Utilities",    icon: "󰀻", file: "QuickLaunchWidget.qml",
      desc: "Clean one-click launcher dock for Terminal, Browser, Files, Wallpapers, Lock & Snip.",
      cw: 284, ch: 138, ew: 376, eh: 214, x: 640, y: 450, defOn: false },
    { id: "brightness",   name: "Display & Awake",   category: "Utilities",    icon: "󰃠", file: "BrightnessWidget.qml",
      desc: "Screen brightness bar with 25/50/75/100% presets and inline Caffeine toggle.",
      cw: 272, ch: 142, ew: 348, eh: 210, x: 940, y: 450, defOn: false },
    { id: "bookmarks",    name: "Quick Links",       category: "Utilities",    icon: "󰌷", file: "BookmarksWidget.qml",
      desc: "One-click links to dsearch Web UI, GitHub, Arch Wiki, YouTube & local docs.",
      cw: 276, ch: 172, ew: 360, eh: 256, x: 1240, y: 84, defOn: false },

    // ---- Wellness & Fun (5 new)
    { id: "breathe",      name: "Box Breathing",     category: "Wellness",     icon: "󰌪", file: "BreatheWidget.qml",
      desc: "Guided 4-4-4-4 box breathing ring animation with phase cue and cycle counter.",
      cw: 248, ch: 196, ew: 312, eh: 276, x: 1240, y: 274, defOn: false },
    { id: "water",        name: "Hydration",         category: "Wellness",     icon: "󰖌", file: "WaterWidget.qml",
      desc: "Daily water intake tracker (8 glasses goal) with animated fill meter and daily auto-reset.",
      cw: 252, ch: 156, ew: 320, eh: 230, x: 1240, y: 486, defOn: false, hasSettings: true },
    { id: "quote",        name: "Daily Quote",       category: "Wellness",     icon: "󰝗", file: "QuoteWidget.qml",
      desc: "Curated offline engineering, craft & philosophy quotes with shuffle and copy.",
      cw: 296, ch: 154, ew: 390, eh: 232, x: 350, y: 620, defOn: false },
    { id: "dice",         name: "Dice & Coin",       category: "Wellness",     icon: "󰇊", file: "DiceWidget.qml",
      desc: "Instant d4, d6, d8, d12, d20, d100 roller and coin flip with recent roll history.",
      cw: 272, ch: 154, ew: 356, eh: 244, x: 660, y: 620, defOn: false },
    { id: "hackernews",   name: "Hacker News",       category: "Wellness",     icon: "󰎕", file: "HackerNewsWidget.qml",
      desc: "Live front-page Hacker News stories via Algolia JSON API; click any headline to read.",
      cw: 316, ch: 210, ew: 430, eh: 356, x: 960, y: 620, defOn: false }
];

function byId(id) {
    for (var i = 0; i < WIDGETS.length; i++) {
        if (WIDGETS[i].id === id) return WIDGETS[i];
    }
    return null;
}
