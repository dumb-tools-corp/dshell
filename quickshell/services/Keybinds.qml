pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Parses Hyprland-Lua keymaps (~/.config/hypr/conf/keymaps.lua + dshell-keybinds.lua)
// into human-readable, categorized bindings with conflict detection and safe custom overrides.
Singleton {
    id: root

    readonly property string keymapsPath: Quickshell.env("HOME") + "/.config/hypr/conf/keymaps.lua"
    readonly property string customPath: Quickshell.env("HOME") + "/.config/hypr/conf/dshell-keybinds.lua"

    readonly property var categories: ["All", "Apps", "Launcher", "Windows", "Workspaces", "System", "Media", "Custom"]

    property var binds: []           // [{ keys, combo, desc, raw, category, custom, conflict }]
    property var customBinds: []     // [{ combo, cmd, desc }]
    property int conflictCount: 0
    property bool loaded: false

    function refresh() {
        if (!parseProc.running) parseProc.running = true;
    }

    function escapeLua(s) {
        return String(s || "").replace(/\\/g, "\\\\").replace(/"/g, '\\"');
    }

    function writeCustomBinds(list) {
        const lines = [
            "-- Auto-managed by Quickshell System Settings (dshell).",
            "-- Safe custom keybinds layer: conf/keymaps.lua is never modified."
        ];
        for (let i = 0; i < list.length; i++) {
            const b = list[i];
            if (!b || !b.combo || !b.cmd) continue;
            if (b.desc) lines.push("-- " + String(b.desc).replace(/\n/g, " "));
            lines.push('hl.bind("' + escapeLua(b.combo) + '", hl.dsp.exec_cmd("' + escapeLua(b.cmd) + '"))');
        }
        customFile.setText(lines.join("\n") + "\n");
        Quickshell.execDetached(["hyprctl", "reload"]);
        refreshDelay.restart();
    }

    function addCustomBind(combo, cmd, desc) {
        const c = String(combo || "").trim();
        const a = String(cmd || "").trim();
        if (!c || !a) return false;
        const next = root.customBinds.slice();
        next.push({ combo: c, cmd: a, desc: String(desc || "").trim() || a });
        root.customBinds = next;
        writeCustomBinds(next);
        Notify.status("Added keybind: " + c);
        return true;
    }

    function removeCustomBind(idx) {
        if (idx < 0 || idx >= root.customBinds.length) return;
        const next = root.customBinds.slice();
        const removed = next.splice(idx, 1)[0];
        root.customBinds = next;
        writeCustomBinds(next);
        Notify.status("Removed keybind: " + (removed ? removed.combo : ""));
    }

    Timer {
        id: refreshDelay
        interval: 300
        repeat: false
        onTriggered: root.refresh()
    }

    FileView {
        id: customFile
        path: root.customPath
        watchChanges: false
        printErrors: false
    }

    Process {
        id: parseProc
        command: [
            "python3", "-c",
            "import json, os, re, sys\n" +
            "km_path, custom_path = sys.argv[1], sys.argv[2]\n" +
            "def humanize(cmd, raw_line, comment):\n" +
            "  c = cmd.strip()\n" +
            "  cl = c.lower()\n" +
            "  if 'launcher toggle all' in cl: return 'Open Launcher (All)', 'Launcher'\n" +
            "  if 'launcher toggle clipboard' in cl: return 'Clipboard History', 'Launcher'\n" +
            "  if 'launcher toggle emoji' in cl: return 'Emoji Picker', 'Launcher'\n" +
            "  if 'launcher toggle files' in cl: return 'Search Files (dsearch)', 'Launcher'\n" +
            "  if 'launcher toggle settings' in cl or 'launcher open settings' in cl: return 'Launcher Settings', 'Launcher'\n" +
            "  if 'wallpaper toggle' in cl: return 'Wallpaper Picker', 'Launcher'\n" +
            "  if 'widgets picker' in cl: return 'Desktop Widgets Picker', 'Launcher'\n" +
            "  if 'popup toggle settings' in cl: return 'Toggle Control Center', 'System'\n" +
            "  if 'popup toggle bluetooth' in cl: return 'Toggle Bluetooth Popup', 'System'\n" +
            "  if 'popup toggle wifi' in cl: return 'Toggle Network / Wi-Fi Popup', 'System'\n" +
            "  if 'settings toggle' in cl or 'settings open' in cl: return 'Open All System Settings', 'System'\n" +
            "  if 'bar toggleautohide' in cl: return 'Toggle Bar Auto-Hide', 'System'\n" +
            "  if 'bar toggle' in cl: return 'Toggle Top Bar', 'System'\n" +
            "  if 'notifications togglecenter' in cl: return 'Toggle Notification Center', 'System'\n" +
            "  if 'keybinds toggle' in cl: return 'Keybinds Cheatsheet', 'System'\n" +
            "  if 'theme toggle' in cl: return 'Toggle Dark / Light Theme', 'System'\n" +
            "  if 'lockscreen lock' in cl: return 'Lock Screen', 'System'\n" +
            "  if 'capture toggle' in cl: return 'Capture Studio (Screenshot / Record)', 'System'\n" +
            "  if 'switcher next' in cl: return 'Window Switcher (Next)', 'Windows'\n" +
            "  if 'switcher prev' in cl: return 'Window Switcher (Previous)', 'Windows'\n" +
            "  if 'caffeine.sh' in cl: return 'Toggle Caffeine (Keep Awake)', 'System'\n" +
            "  if 'display-toggle' in cl: return 'Cycle Display Layout', 'System'\n" +
            "  if 'airplane-toggle' in cl: return 'Toggle Airplane Mode', 'System'\n" +
            "  if 'touchpad-toggle' in cl: return 'Toggle Touchpad', 'System'\n" +
            "  if 'sysnotifier.sh' in cl and 'reload' in cl: return 'Reload Hyprland & Quickshell', 'System'\n" +
            "  if 'volume toggle' in cl: return 'Mute / Unmute Volume', 'Media'\n" +
            "  if 'volume up' in cl: return 'Volume Up', 'Media'\n" +
            "  if 'volume down' in cl: return 'Volume Down', 'Media'\n" +
            "  if 'mic toggle' in cl: return 'Mute / Unmute Microphone', 'Media'\n" +
            "  if 'light up' in cl: return 'Brightness Up', 'Media'\n" +
            "  if 'light down' in cl: return 'Brightness Down', 'Media'\n" +
            "  if 'playerctl next' in cl: return 'Next Media Track', 'Media'\n" +
            "  if 'playerctl previous' in cl: return 'Previous Media Track', 'Media'\n" +
            "  if 'playerctl play-pause' in cl: return 'Play / Pause Media', 'Media'\n" +
            "  if cl == 'ghostty': return 'Open Terminal (Ghostty)', 'Apps'\n" +
            "  if cl == 'firefox': return 'Open Browser (Firefox)', 'Apps'\n" +
            "  if cl == 'nautilus': return 'Open File Manager (Nautilus)', 'Apps'\n" +
            "  if cl == 'spotifast': return 'Open Spotifast', 'Apps'\n" +
            "  if cl == 'foliate': return 'Open Foliate Reader', 'Apps'\n" +
            "  if cl == 'zapfast': return 'Open Zapfast', 'Apps'\n" +
            "  if cl == 'localsend': return 'Open LocalSend', 'Apps'\n" +
            "  if 'phone_connect' in cl: return 'Connect Phone', 'Apps'\n" +
            "  if 'hl.dsp.window.close' in raw_line: return 'Close Active Window', 'Windows'\n" +
            "  if 'hl.dsp.window.drag' in raw_line: return 'Drag Window (Mouse)', 'Windows'\n" +
            "  if 'hl.dsp.window.resize' in raw_line: return 'Resize Window', 'Windows'\n" +
            "  if 'hl.dsp.focus' in raw_line:\n" +
            "    m = re.search(r'direction\\s*=\\s*\"([lrud])\"', raw_line)\n" +
            "    dmap = {'l':'Left','r':'Right','u':'Up','d':'Down'}\n" +
            "    if m: return 'Focus Window ' + dmap.get(m.group(1), m.group(1)), 'Windows'\n" +
            "  if 'hl.dsp.window.swap' in raw_line:\n" +
            "    m = re.search(r'direction\\s*=\\s*\"([lrud])\"', raw_line)\n" +
            "    dmap = {'l':'Left','r':'Right','u':'Up','d':'Down'}\n" +
            "    if m: return 'Swap Window ' + dmap.get(m.group(1), m.group(1)), 'Windows'\n" +
            "  if 'togglesplit' in raw_line: return 'Toggle Window Split', 'Windows'\n" +
            "  if 'swapsplit' in raw_line: return 'Swap Split Orientation', 'Windows'\n" +
            "  if comment: return comment, 'Windows'\n" +
            "  return (c or raw_line.strip()), 'Apps'\n" +
            "\n" +
            "def parse_lua(path, is_custom):\n" +
            "  if not os.path.exists(path): return [], []\n" +
            "  lines = open(path, encoding='utf-8', errors='ignore').read().splitlines()\n" +
            "  mod_val = 'SUPER'\n" +
            "  out, customs = [], []\n" +
            "  last_comment = ''\n" +
            "  for idx, line in enumerate(lines):\n" +
            "    s = line.strip()\n" +
            "    mm = re.match(r'^local\\s+mod\\s*=\\s*\"([^\"]+)\"', s)\n" +
            "    if mm: mod_val = mm.group(1); continue\n" +
            "    if s.startswith('--'):\n" +
            "      txt = s.lstrip('-').strip()\n" +
            "      if txt and not txt.startswith('Auto-managed') and not txt.startswith('Safe custom'):\n" +
            "        last_comment = txt\n" +
            "      continue\n" +
            "    if not s:\n" +
            "      last_comment = ''\n" +
            "      continue\n" +
            "    if 'for i = 1, 10 do' in s:\n" +
            "      out.append({'combo': mod_val + ' + 1..0', 'keys': [mod_val, '1..0'], 'desc': 'Switch to Workspace 1–10', 'raw': 'workspace 1..10', 'category': 'Workspaces', 'custom': False})\n" +
            "      out.append({'combo': mod_val + ' + SHIFT + 1..0', 'keys': [mod_val, 'SHIFT', '1..0'], 'desc': 'Move Window to Workspace 1–10', 'raw': 'movetoworkspace 1..10', 'category': 'Workspaces', 'custom': False})\n" +
            "      last_comment = ''\n" +
            "      continue\n" +
            "    m = re.match(r'^hl\\.bind\\(([^,]+),\\s*(.+)\\)\\s*$', s)\n" +
            "    if not m: continue\n" +
            "    key_expr = m.group(1).strip()\n" +
            "    rest = m.group(2).strip()\n" +
            "    if '.. key' in key_expr: continue\n" +
            "    combo = key_expr.replace('mod .. \"', '\"' + mod_val).strip('\"\\' ')\n" +
            "    combo = re.sub(r'\\s*\\+\\s*', ' + ', combo)\n" +
            "    keys = [k.strip() for k in combo.split('+') if k.strip()]\n" +
            "    cmd_m = re.search(r'exec_cmd\\(([\"\\'])(.+?)\\1\\)', rest)\n" +
            "    cmd = cmd_m.group(2) if cmd_m else ''\n" +
            "    if not cmd and rest.startswith('function()'):\n" +
            "      block = ' '.join(lines[idx:min(len(lines), idx+10)])\n" +
            "      if 'cycle_workspace_layout(1)' in block: desc, cat = 'Next Workspace Layout', 'Windows'\n" +
            "      elif 'cycle_workspace_layout(-1)' in block: desc, cat = 'Previous Workspace Layout', 'Windows'\n" +
            "      elif 'scrolling' in block and 'master' in block: desc, cat = 'Toggle Master / Scrolling Layout', 'Windows'\n" +
            "      elif 'colresize 1.0' in block and '0.5' in block: desc, cat = 'Toggle Full Width / Maximize', 'Windows'\n" +
            "      elif 'set_active_column_width(1.0)' in block: desc, cat = 'Expand Column / Maximize', 'Windows'\n" +
            "      elif 'set_active_column_width(0.5)' in block: desc, cat = 'Restore Column Width / Unmaximize', 'Windows'\n" +
            "      elif 'x = -10' in block: desc, cat = 'Shrink Window Width', 'Windows'\n" +
            "      elif 'x = 10' in block: desc, cat = 'Grow Window Width', 'Windows'\n" +
            "      elif 'window.float' in block: desc, cat = 'Float, Resize & Center Window', 'Windows'\n" +
            "      elif 'move -col' in block: desc, cat = 'Scroll Columns Left', 'Workspaces'\n" +
            "      elif 'move +col' in block: desc, cat = 'Scroll Columns Right', 'Workspaces'\n" +
            "      else: desc, cat = (last_comment or 'Custom Lua Action'), 'Windows'\n" +
            "    else:\n" +
            "      desc, cat = humanize(cmd, rest, last_comment)\n" +
            "    if is_custom:\n" +
            "      customs.append({'combo': combo, 'cmd': cmd or rest, 'desc': last_comment or desc})\n" +
            "      cat = 'Custom'\n" +
            "      if last_comment: desc = last_comment\n" +
            "    out.append({'combo': combo, 'keys': keys, 'desc': desc, 'raw': cmd or rest, 'category': cat, 'custom': is_custom})\n" +
            "    last_comment = ''\n" +
            "  return out, customs\n" +
            "\n" +
            "base, _ = parse_lua(km_path, False)\n" +
            "cust_list, cust_meta = parse_lua(custom_path, True)\n" +
            "all_b = base + cust_list\n" +
            "counts = {}\n" +
            "for b in all_b:\n" +
            "  k = b['combo'].upper()\n" +
            "  counts[k] = counts.get(k, 0) + 1\n" +
            "conflicts = 0\n" +
            "for b in all_b:\n" +
            "  is_c = counts.get(b['combo'].upper(), 0) > 1\n" +
            "  b['conflict'] = is_c\n" +
            "  if is_c: conflicts += 1\n" +
            "print(json.dumps({'binds': all_b, 'customs': cust_meta, 'conflicts': conflicts}))\n",
            root.keymapsPath, root.customPath
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(String(text || "{}"));
                    root.binds = Array.isArray(d.binds) ? d.binds : [];
                    root.customBinds = Array.isArray(d.customs) ? d.customs : [];
                    root.conflictCount = Number(d.conflicts) || 0;
                    root.loaded = true;
                } catch (e) {}
            }
        }
    }
}
