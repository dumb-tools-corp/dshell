.pragma library

// Complete catalog of all 85 built-in Quickshell desktop widgets.
var CATEGORIES = [
    "All", "Active", "Core", "Productivity", "System",
    "Dev", "Time", "Utilities", "Wellness", "Creative", "Fun"
];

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
    { glyph: "󰌾", name: "Private" },
    { glyph: "󰅩", name: "Code" },
    { glyph: "󰊢", name: "Git" },
    { glyph: "󰆍", name: "Terminal" },
    { glyph: "󰅟", name: "Cloud" },
    { glyph: "󰓎", name: "Starred" },
    { glyph: "󰣐", name: "Favorites" },
    { glyph: "󰠮", name: "Notes" },
    { glyph: "󰏘", name: "Design" }
];

// Fixed, wallpaper-independent folder colors so user-chosen folder colors never
// shift when changing wallpapers (users can also enter any custom #RRGGBB hex).
var FOLDER_COLORS = [
    "#4A90E2", // Blue
    "#3B82F6", // Royal
    "#06B6D4", // Cyan
    "#26B99A", // Teal
    "#4CAF50", // Green
    "#84CC16", // Lime
    "#F5A623", // Amber
    "#F97316", // Orange
    "#E55353", // Red
    "#F06292", // Pink
    "#EC4899", // Magenta
    "#8E6CEF", // Purple
    "#6366F1", // Indigo
    "#A1887F", // Warm Taupe
    "#90A4AE", // Slate
    "#E5E7EB"  // Light Silver
];

var LEGACY_FOLDER_COLOR_MAP = {
    "primary":    "#4A90E2",
    "secondary":  "#8E6CEF",
    "warning":    "#F5A623",
    "success":    "#4CAF50",
    "color6":     "#26B99A",
    "error":      "#E55353",
    "foreground": "#90A4AE"
};

function resolveFolderColor(colorKey) {
    var k = String(colorKey || "").trim();
    if (k.indexOf("#") === 0 && (k.length === 4 || k.length === 7 || k.length === 9)) {
        return k;
    }
    if (LEGACY_FOLDER_COLOR_MAP[k]) {
        return LEGACY_FOLDER_COLOR_MAP[k];
    }
    return "#4A90E2";
}

var WIDGETS = [
    // =========================================================================
    // CORE (4)
    // =========================================================================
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

    // =========================================================================
    // PRODUCTIVITY (14)
    // =========================================================================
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
    { id: "kanban",       name: "Mini Kanban",       category: "Productivity", icon: "󰠠", file: "KanbanWidget.qml",
      desc: "3-column personal board (Todo, Doing, Done) — click any card to move it forward.",
      cw: 340, ch: 210, ew: 460, eh: 320, x: 350, y: 240, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "col1", label: "Column 1", type: "text", fallback: "Todo" },
          { key: "col2", label: "Column 2", type: "text", fallback: "Doing" },
          { key: "col3", label: "Column 3", type: "text", fallback: "Done" }
      ] },
    { id: "timeblock",    name: "Day Timeblocker",   category: "Productivity", icon: "󰔠", file: "TimeBlockWidget.qml",
      desc: "Visual hourly schedule strip with a live current-time line and clickable focus slots.",
      cw: 290, ch: 196, ew: 376, eh: 310, x: 660, y: 240, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "startHour", label: "Day Start Hour (0-18)", type: "number", min: 0, max: 18, fallback: 8 },
          { key: "endHour",   label: "Day End Hour (6-23)",   type: "number", min: 6, max: 23, fallback: 20 }
      ] },
    { id: "goalring",     name: "Goal Ring",         category: "Productivity", icon: "󰓾", file: "GoalRingWidget.qml",
      desc: "Custom radial progress ring for any personal goal (commits, pages, reps) with +/- controls.",
      cw: 244, ch: 190, ew: 310, eh: 260, x: 960, y: 240, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "label",  label: "Goal Title",   type: "text",   fallback: "Daily Commits" },
          { key: "target", label: "Target Value", type: "number", min: 1, max: 100000, fallback: 10 },
          { key: "step",   label: "Step Size",    type: "number", min: 1, max: 1000,   fallback: 1 },
          { key: "unit",   label: "Unit Label",   type: "text",   fallback: "done" }
      ] },
    { id: "flashcards",   name: "Flashcard Drill",   category: "Productivity", icon: "󰘸", file: "FlashcardWidget.qml",
      desc: "Interactive flip-card study deck for shortcuts, vocab, or interview prep.",
      cw: 292, ch: 176, ew: 380, eh: 256, x: 350, y: 450, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "deck", label: "Deck Preset", type: "choice", choices: ["Arch & Hyprland", "Git Commands", "Vim Motions"], fallback: "Arch & Hyprland" }
      ] },
    { id: "sticky",       name: "Sticky Note",       category: "Productivity", icon: "󰎞", file: "StickyNoteWidget.qml",
      desc: "Color-tinted translucent desk sticky note that auto-saves every keystroke.",
      cw: 248, ch: 188, ew: 340, eh: 280, x: 660, y: 450, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "tint", label: "Note Tint", type: "choice", choices: ["Warning", "Primary", "Success", "Secondary", "Error"], fallback: "Warning" }
      ] },
    { id: "focusscore",   name: "Deep Work Log",     category: "Productivity", icon: "󰄬", file: "FocusScoreWidget.qml",
      desc: "One-tap deep work session timer with a 7-day bar chart of focused minutes.",
      cw: 286, ch: 184, ew: 376, eh: 274, x: 960, y: 450, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "dailyGoal", label: "Daily Goal (minutes)", type: "number", min: 15, max: 720, fallback: 120 }
      ] },
    { id: "quicktimer",   name: "Quick Timers",      category: "Productivity", icon: "󱎫", file: "QuickTimerWidget.qml",
      desc: "One-tap preset timers (3m, 5m, 10m, 15m, 30m, 45m) with progress bar & desktop alert.",
      cw: 268, ch: 176, ew: 344, eh: 246, x: 350, y: 84,  defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "presets", label: "Presets (mins, comma-separated)", type: "text", fallback: "3, 5, 10, 15, 30, 45" }
      ] },
    { id: "reading",      name: "Book Progress",     category: "Productivity", icon: "󰂺", file: "ReadingWidget.qml",
      desc: "Track your current book's page progress, % read, and pages remaining.",
      cw: 276, ch: 162, ew: 356, eh: 230, x: 640, y: 84,  defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "title", label: "Book Title",  type: "text",   fallback: "Designing Data-Intensive Apps" },
          { key: "pages", label: "Total Pages", type: "number", min: 10, max: 5000, fallback: 420 }
      ] },
    { id: "eisenhower",   name: "Priority Matrix",   category: "Productivity", icon: "󰕰", file: "MatrixWidget.qml",
      desc: "2×2 Eisenhower matrix (Do, Schedule, Delegate, Drop) with inline editing & check-off.",
      cw: 300, ch: 204, ew: 400, eh: 300, x: 940, y: 84,  defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "q0", label: "Q1 · Do First",  type: "text", fallback: "Ship critical fix" },
          { key: "q1", label: "Q2 · Schedule",  type: "text", fallback: "Deep design spec" },
          { key: "q2", label: "Q3 · Delegate",  type: "text", fallback: "Sync follow-up" },
          { key: "q3", label: "Q4 · Drop",      type: "text", fallback: "Low-value pings" }
      ] },

    // =========================================================================
    // SYSTEM & HARDWARE (13)
    // =========================================================================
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
    { id: "ram",          name: "Memory & Swap",     category: "System",       icon: "󰘚", file: "RamWidget.qml",
      desc: "Live RAM & Swap donut ring from /proc/meminfo with Used, Cached & Free breakdown.",
      cw: 272, ch: 164, ew: 356, eh: 244, x: 350, y: 200, defOn: false },
    { id: "uptime",       name: "System Uptime",     category: "System",       icon: "󰌢", file: "UptimeWidget.qml",
      desc: "Live uptime, Linux kernel version, Arch package count, and 1/5/15m load averages.",
      cw: 276, ch: 156, ew: 360, eh: 232, x: 640, y: 200, defOn: false },
    { id: "pacman",       name: "Arch Updates",      category: "System",       icon: "󰣇", file: "PacmanWidget.qml",
      desc: "Pending Arch package update counter via checkupdates with one-click terminal upgrade.",
      cw: 268, ch: 152, ew: 360, eh: 260, x: 940, y: 200, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "intervalMin", label: "Check Interval (mins)", type: "number", min: 5, max: 360, fallback: 30 }
      ] },
    { id: "bluetooth",    name: "Bluetooth Hub",     category: "System",       icon: "󰂯", file: "BluetoothWidget.qml",
      desc: "Live desktop Bluetooth toggle and connected devices with battery levels.",
      cw: 276, ch: 164, ew: 356, eh: 256, x: 350, y: 380, defOn: false },
    { id: "wifiinfo",     name: "Wi-Fi & IP Card",   category: "System",       icon: "󰤨", file: "WifiInfoWidget.qml",
      desc: "Active SSID, signal bars, LAN IPv4 address, interface name & one-click IP copy.",
      cw: 276, ch: 148, ew: 356, eh: 224, x: 640, y: 380, defOn: false },
    { id: "diskio",       name: "Disk I/O Pulse",    category: "System",       icon: "󰋊", file: "DiskIoWidget.qml",
      desc: "Real-time disk read/write MB/s sparkline parsed live from /proc/diskstats.",
      cw: 280, ch: 150, ew: 364, eh: 244, x: 940, y: 380, defOn: false },
    { id: "topprocs",     name: "Process Radar",     category: "System",       icon: "󰨇", file: "TopProcsWidget.qml",
      desc: "Live top running processes with toggleable CPU% or RAM% sorting.",
      cw: 296, ch: 186, ew: 388, eh: 286, x: 350, y: 550, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "sortBy", label: "Sort By", type: "choice", choices: ["CPU", "RAM"], fallback: "CPU" }
      ] },
    { id: "ping",         name: "Latency Monitor",   category: "System",       icon: "󰀂", file: "PingWidget.qml",
      desc: "Live ICMP latency readout & sparkline to 1.1.1.1 or any custom server.",
      cw: 272, ch: 152, ew: 360, eh: 236, x: 660, y: 550, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "host",        label: "Target Host",    type: "text",   fallback: "1.1.1.1" },
          { key: "intervalSec", label: "Interval (sec)", type: "number", min: 2, max: 60, fallback: 5 }
      ] },

    // =========================================================================
    // DEV & ENGINEERING (13)
    // =========================================================================
    { id: "git",          name: "Git Repo Pulse",    category: "Dev",          icon: "󰊢", file: "GitWidget.qml",
      desc: "Branch, dirty/staged counts, and recent commits for your active repository.",
      cw: 296, ch: 158, ew: 400, eh: 300, x: 730, y: 84,  defOn: false, hasSettings: true },
    { id: "dsearch",      name: "dsearch Indexer",   category: "Dev",          icon: "󰍉", file: "DsearchWidget.qml",
      desc: "Live dsearch daemon health, OCR/embedding queue counts, and pause/resume toggle.",
      cw: 286, ch: 152, ew: 368, eh: 256, x: 730, y: 260, defOn: false },
    { id: "services",     name: "Systemd Services",  category: "Dev",          icon: "󰒋", file: "ServicesWidget.qml",
      desc: "Live health monitor for key user & system daemons with one-click restart.",
      cw: 284, ch: 184, ew: 364, eh: 296, x: 730, y: 430, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "units", label: "Units (prefix user: for user units)", type: "text", fallback: "user:dsearch-daemon, user:dsearch-serve, user:pipewire, NetworkManager, bluetooth" }
      ] },
    { id: "workspaces",   name: "Hyprland Overview", category: "Dev",          icon: "󰖲", file: "WorkspacesWidget.qml",
      desc: "Interactive Hyprland workspace grid with active window readout and click-to-jump.",
      cw: 284, ch: 148, ew: 372, eh: 244, x: 1030, y: 84, defOn: false },
    { id: "clipboard",    name: "Clipboard History", category: "Dev",          icon: "󰅌", file: "ClipboardWidget.qml",
      desc: "Recent cliphist entries with one-click re-copy and instant refresh.",
      cw: 296, ch: 184, ew: 396, eh: 310, x: 1030, y: 250, defOn: false },
    { id: "ports",        name: "Listening Ports",   category: "Dev",          icon: "󰛶", file: "PortsWidget.qml",
      desc: "Live local TCP listening dev servers via ss with click-to-open in browser.",
      cw: 292, ch: 180, ew: 388, eh: 290, x: 350, y: 84,  defOn: false },
    { id: "docker",       name: "Containers",        category: "Dev",          icon: "󰡨", file: "DockerWidget.qml",
      desc: "Live Docker or Podman containers with running state & quick start/stop controls.",
      cw: 292, ch: 176, ew: 388, eh: 286, x: 660, y: 84,  defOn: false },
    { id: "tokengen",     name: "UUID & Token Gen",  category: "Dev",          icon: "󰌋", file: "TokenGenWidget.qml",
      desc: "One-click generator for UUID v4, Hex secret, Base64url token, and Crockford ULID.",
      cw: 292, ch: 168, ew: 380, eh: 244, x: 960, y: 84,  defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "length", label: "Token Length (8-64)", type: "number", min: 8, max: 64, fallback: 24 }
      ] },
    { id: "httpcheck",    name: "Endpoint Health",   category: "Dev",          icon: "󰖟", file: "HttpCheckWidget.qml",
      desc: "Live HTTP status code & response time monitor for your APIs and websites.",
      cw: 296, ch: 176, ew: 396, eh: 276, x: 350, y: 280, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "urls",        label: "URLs (comma-separated)", type: "text",   fallback: "https://github.com, https://archlinux.org, https://1.1.1.1" },
          { key: "intervalSec", label: "Check Interval (sec)",   type: "number", min: 10, max: 600, fallback: 60 }
      ] },
    { id: "baseconv",     name: "Bit & Base Calc",   category: "Dev",          icon: "󰘦", file: "BaseConvWidget.qml",
      desc: "Interactive 8-bit toggle strip with instant DEC, HEX, OCT & BIN conversion.",
      cw: 296, ch: 174, ew: 384, eh: 248, x: 660, y: 280, defOn: false },
    { id: "github",       name: "GitHub Pulse",      category: "Dev",          icon: "󰊤", file: "GithubWidget.qml",
      desc: "Live public GitHub profile stats (repos, followers & latest repositories).",
      cw: 296, ch: 176, ew: 392, eh: 286, x: 960, y: 280, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "username", label: "GitHub Username", type: "text", fallback: "oarabilekoore" }
      ] },
    { id: "epoch",        name: "Unix Epoch Clock",  category: "Dev",          icon: "󰔟", file: "EpochWidget.qml",
      desc: "Live Unix seconds, milliseconds & ISO-8601 UTC timestamp with one-click copy.",
      cw: 280, ch: 146, ew: 360, eh: 214, x: 350, y: 470, defOn: false },
    { id: "tmux",         name: "Tmux Sessions",     category: "Dev",          icon: "", file: "TmuxWidget.qml",
      desc: "Live tmux session viewer with window counts and one-click terminal attach.",
      cw: 280, ch: 164, ew: 364, eh: 260, x: 660, y: 470, defOn: false },

    // =========================================================================
    // TIME & ASTRONOMY (11)
    // =========================================================================
    { id: "worldclock",   name: "World Clocks",      category: "Time",         icon: "󰥔", file: "WorldClockWidget.qml",
      desc: "DST-aware multi-timezone live clock strip with day/night glyphs and customizable cities.",
      cw: 280, ch: 168, ew: 360, eh: 274, x: 350, y: 84,  defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "zones", label: "Cities (City|IANA_Zone, comma-separated)", type: "text", fallback: "UTC|UTC, London|Europe/London, New York|America/New_York, Tokyo|Asia/Tokyo, Sydney|Australia/Sydney, San Fran|America/Los_Angeles" }
      ] },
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
      cw: 280, ch: 162, ew: 360, eh: 244, x: 640, y: 270, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "latitude", label: "Latitude (-65 to 65)", type: "number", min: -65, max: 65, fallback: 30 }
      ] },
    { id: "analog",       name: "Analog Clock",      category: "Time",         icon: "󱑆", file: "AnalogClockWidget.qml",
      desc: "Minimalist Swiss/Braun Canvas analog clock with customizable seconds hand & ticks.",
      cw: 224, ch: 228, ew: 300, eh: 304, x: 940, y: 270, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "showSeconds",  label: "Show Seconds Hand", type: "toggle", fallback: true },
          { key: "showNumerals", label: "Show Quarter Labels", type: "toggle", fallback: true }
      ] },
    { id: "binaryclock",  name: "Binary Clock",      category: "Time",         icon: "󰨊", file: "BinaryClockWidget.qml",
      desc: "Glowing BCD LED dot-matrix binary clock (HH:MM:SS) with decimal readout.",
      cw: 264, ch: 168, ew: 340, eh: 228, x: 350, y: 470, defOn: false },
    { id: "moon",         name: "Moon Phase",        category: "Time",         icon: "󰖔", file: "MoonPhaseWidget.qml",
      desc: "Astronomical lunar phase Canvas renderer, illumination % & days to next Full Moon.",
      cw: 256, ch: 176, ew: 332, eh: 244, x: 640, y: 470, defOn: false },
    { id: "dayarc",       name: "Waking Day Arc",    category: "Time",         icon: "󰖛", file: "DayArcWidget.qml",
      desc: "Track how much of your waking day remains with customizable wake & sleep hours.",
      cw: 268, ch: 160, ew: 344, eh: 228, x: 940, y: 470, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "wakeHour",  label: "Wake Hour (0-14)",  type: "number", min: 0, max: 14, fallback: 7 },
          { key: "sleepHour", label: "Sleep Hour (15-24)", type: "number", min: 15, max: 24, fallback: 23 }
      ] },
    { id: "metronome",    name: "Visual Metronome",  category: "Time",         icon: "󰝚", file: "MetronomeWidget.qml",
      desc: "Animated beat-dot metronome with BPM controls, time signature & Tap Tempo.",
      cw: 268, ch: 164, ew: 344, eh: 232, x: 350, y: 84,  defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "bpm",   label: "Default BPM (40-220)", type: "number", min: 40, max: 220, fallback: 100 },
          { key: "beats", label: "Beats per Bar",        type: "choice", choices: ["3", "4", "6"], fallback: "4" }
      ] },
    { id: "worldday",     name: "Timezone Overlap",  category: "Time",         icon: "󰖈", file: "OverlapWidget.qml",
      desc: "24-hour visual workday overlap bar comparing Local, UTC, New York, London & Tokyo.",
      cw: 300, ch: 176, ew: 396, eh: 260, x: 660, y: 84,  defOn: false },

    // =========================================================================
    // UTILITIES (13)
    // =========================================================================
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
      desc: "Customizable one-click quick links to your favorite web apps, docs & tools.",
      cw: 276, ch: 172, ew: 360, eh: 256, x: 1240, y: 84, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "links", label: "Links (Label|URL, comma-separated)", type: "text", fallback: "dsearch|http://127.0.0.1:17891, GitHub|https://github.com, Arch Wiki|https://wiki.archlinux.org, Hyprland|https://wiki.hypr.land, YouTube|https://youtube.com, ChatGPT|https://chatgpt.com" }
      ] },
    { id: "unitconv",     name: "Unit Converter",    category: "Utilities",    icon: "󰑡", file: "UnitConvWidget.qml",
      desc: "Instant desktop converter for Temperature, Length, Weight & Data sizes.",
      cw: 280, ch: 176, ew: 364, eh: 252, x: 350, y: 200, defOn: false },
    { id: "colormixer",   name: "Color & Contrast",  category: "Utilities",    icon: "󰌁", file: "ColorMixerWidget.qml",
      desc: "Interactive RGB color mixer with live Hex/RGB copy & WCAG contrast ratio checker.",
      cw: 284, ch: 196, ew: 368, eh: 276, x: 640, y: 200, defOn: false },
    { id: "passgen",      name: "Password Forge",    category: "Utilities",    icon: "󰌆", file: "PassGenWidget.qml",
      desc: "Random password generator with strength bar, customizable length & instant copy.",
      cw: 288, ch: 166, ew: 368, eh: 236, x: 940, y: 200, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "length",  label: "Password Length (8-48)", type: "number", min: 8, max: 48, fallback: 18 },
          { key: "symbols", label: "Include Symbols",        type: "toggle", fallback: true }
      ] },
    { id: "morse",        name: "Morse Signal Lamp", category: "Utilities",    icon: "󰐻", file: "MorseWidget.qml",
      desc: "Translate text to Morse code and flash it live with an animated desktop beacon.",
      cw: 284, ch: 174, ew: 372, eh: 248, x: 350, y: 400, defOn: false },
    { id: "crypto",       name: "Crypto Ticker",     category: "Utilities",    icon: "󰠓", file: "CryptoWidget.qml",
      desc: "Live USD prices & 24h % change for BTC, ETH, SOL (or custom CoinGecko IDs).",
      cw: 284, ch: 168, ew: 368, eh: 260, x: 640, y: 400, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "coins", label: "CoinGecko IDs (comma-separated)", type: "text", fallback: "bitcoin, ethereum, solana" }
      ] },
    { id: "stocks",       name: "Stocks Watchlist",  category: "Utilities",    icon: "󰄪", file: "StocksWidget.qml",
      desc: "Live stock quotes, daily % change, and 5-day sparklines for customizable tickers.",
      cw: 215, ch: 112, ew: 380, eh: 280, x: 640, y: 400, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "symbols", label: "Ticker Symbols (comma-separated)", type: "text", fallback: "AAPL, NVDA, MSFT, TSLA, SPY" }
      ] },
    { id: "tally",        name: "Multi Counter",     category: "Utilities",    icon: "󰐕", file: "TallyWidget.qml",
      desc: "Three persistent named tally counters with +/- buttons and one-tap reset.",
      cw: 280, ch: 176, ew: 360, eh: 256, x: 940, y: 400, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "names", label: "3 Counter Names (comma-separated)", type: "text", fallback: "Coffees, Pull-ups, Bugs Fixed" }
      ] },
    { id: "displayinfo",  name: "Screen & Hypr Spec",category: "Utilities",    icon: "󰍹", file: "DisplayInfoWidget.qml",
      desc: "Live monitor resolution, refresh rate, scale, aspect ratio & active workspace.",
      cw: 276, ch: 156, ew: 356, eh: 236, x: 350, y: 580, defOn: false },

    // =========================================================================
    // WELLNESS (8)
    // =========================================================================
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
      cw: 316, ch: 210, ew: 430, eh: 356, x: 960, y: 620, defOn: false },
    { id: "mood",         name: "Mood Journal",      category: "Wellness",     icon: "󰞅", file: "MoodWidget.qml",
      desc: "Daily 5-level mood check-in with a persistent 14-day color-coded history strip.",
      cw: 280, ch: 162, ew: 364, eh: 236, x: 350, y: 200, defOn: false },
    { id: "eyebreak",     name: "20-20-20 Eye Care", category: "Wellness",     icon: "󰈈", file: "EyeBreakWidget.qml",
      desc: "Eye-strain & posture timer with desktop break reminders and resettable intervals.",
      cw: 268, ch: 162, ew: 344, eh: 232, x: 640, y: 200, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "intervalMin", label: "Break Every (mins)", type: "number", min: 5, max: 120, fallback: 20 }
      ] },
    { id: "zencard",      name: "Zen Mantra Card",   category: "Wellness",     icon: "󱅻", file: "ZenCardWidget.qml",
      desc: "Minimalist typographic focus statement with subtle breathing accent frame.",
      cw: 288, ch: 146, ew: 380, eh: 214, x: 940, y: 200, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "mantra",   label: "Focus Mantra", type: "text", fallback: "Ship small. Think deep." },
          { key: "subtitle", label: "Sub-caption",  type: "text", fallback: "ONE THING AT A TIME" }
      ] },

    // =========================================================================
    // CREATIVE & AMBIENT (5)
    // =========================================================================
    { id: "life",         name: "Conway's Life",     category: "Creative",     icon: "󰕮", file: "GameOfLifeWidget.qml",
      desc: "Interactive Conway's Game of Life cellular automaton — click cells to paint & evolve.",
      cw: 276, ch: 240, ew: 360, eh: 320, x: 350, y: 120, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "speedMs", label: "Tick Speed (ms, 80-800)", type: "number", min: 80, max: 800, fallback: 180 }
      ] },
    { id: "matrixrain",   name: "Matrix Rain",       category: "Creative",     icon: "󰆍", file: "MatrixRainWidget.qml",
      desc: "Theme-colored falling digital rain Canvas that pauses automatically when hidden.",
      cw: 268, ch: 206, ew: 360, eh: 296, x: 640, y: 120, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "speedMs", label: "Frame Delay (ms, 45-200)", type: "number", min: 45, max: 200, fallback: 85 }
      ] },
    { id: "waveart",      name: "Harmonic Wave",     category: "Creative",     icon: "󰺢", file: "WaveWidget.qml",
      desc: "Generative harmonic sine / Lissajous oscilloscope Canvas art tinted by your theme.",
      cw: 280, ch: 176, ew: 376, eh: 264, x: 940, y: 120, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "mode", label: "Wave Mode", type: "choice", choices: ["Harmonic", "Lissajous", "Pulse"], fallback: "Harmonic" }
      ] },
    { id: "pixelpad",     name: "Pixel Art Pad",     category: "Creative",     icon: "󰏘", file: "PixelPadWidget.qml",
      desc: "Persistent 8×8 pixel canvas on your desktop — paint sprites with your theme colors.",
      cw: 256, ch: 266, ew: 324, eh: 332, x: 350, y: 380, defOn: false },
    { id: "starfield",    name: "Starfield Warp",    category: "Creative",     icon: "󰓎", file: "StarfieldWidget.qml",
      desc: "3D perspective starfield warp Canvas colored by your live wallpaper palette.",
      cw: 276, ch: 184, ew: 372, eh: 272, x: 640, y: 380, defOn: false, hasSettings: true,
      settingsSchema: [
          { key: "speed", label: "Warp Speed (1-10)", type: "number", min: 1, max: 10, fallback: 4 }
      ] },

    // =========================================================================
    // FUN & MINI-GAMES (4)
    // =========================================================================
    { id: "snake",        name: "Mini Snake",        category: "Fun",          icon: "󰊗", file: "SnakeWidget.qml",
      desc: "Playable retro Snake right on your desktop with score & persistent high score.",
      cw: 268, ch: 286, ew: 340, eh: 364, x: 350, y: 120, defOn: false },
    { id: "tictactoe",    name: "Tic-Tac-Toe AI",    category: "Fun",          icon: "󰅖", file: "TicTacToeWidget.qml",
      desc: "Playable X vs O against a smart tactical AI with live Win / Draw / Loss tally.",
      cw: 248, ch: 264, ew: 312, eh: 328, x: 640, y: 120, defOn: false },
    { id: "mini2048",     name: "Mini 2048",         category: "Fun",          icon: "󰓾", file: "Mini2048Widget.qml",
      desc: "Playable 4×4 sliding 2048 tile puzzle on your desktop with best score tracking.",
      cw: 268, ch: 298, ew: 336, eh: 368, x: 920, y: 120, defOn: false },
    { id: "simon",        name: "Pattern Memory",    category: "Fun",          icon: "󰋄", file: "SimonWidget.qml",
      desc: "Simon-Says 4-quadrant glowing memory sequence game with best level streak.",
      cw: 248, ch: 254, ew: 312, eh: 316, x: 350, y: 420, defOn: false }
];

function byId(id) {
    for (var i = 0; i < WIDGETS.length; i++) {
        if (WIDGETS[i].id === id) return WIDGETS[i];
    }
    return null;
}
