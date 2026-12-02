local mod = "SUPER"

local rep_lock = { repeating = true, locked = true }
local lock_only = { locked = true }
local lock_watch = { release = true, non_consuming = true, locked = true, ignore_mods = true }
-- Remember expanded scrolling columns per window, not globally.
-- This state lasts for the current Hyprland session.
local expanded_columns = {}

local function active_window_key()
	local win = hl.get_active_window()
	if not win then
		return nil
	end
	return win.address and tostring(win.address) or nil
end

local function active_layout()
	local ws = hl.get_active_workspace()
	return ws and ws.tiled_layout or nil
end

local function set_active_column_width(width)
	local key = active_window_key()
	if not key then
		return
	end
	expanded_columns[key] = (width == 1.0)
	hl.dispatch(hl.dsp.layout("colresize " .. tostring(width)))
end

local floating_layout = require("conf.floating_layout")

-- 1. Cycle the active workspace through all Hyprland layouts
--    (dwindle -> master -> scrolling -> monocle -> lua:floating) with native Quickshell OSD feedback.
local hypr_layouts = { "dwindle", "master", "scrolling", "monocle", floating_layout.LAYOUT_NAME }

local function cycle_workspace_layout(step)
	local workspace = hl.get_active_workspace()
	if not workspace or not workspace.addressable_name then
		return
	end

	local cur = floating_layout.normalize(workspace.tiled_layout or "dwindle")
	local idx = 1
	for i, name in ipairs(hypr_layouts) do
		if name == cur then
			idx = i
			break
		end
	end

	local next_idx = ((idx - 1 + step) % #hypr_layouts) + 1
	local next_layout = hypr_layouts[next_idx]
	floating_layout.set_workspace_layout(workspace, next_layout)
	hl.exec_cmd("quickshell ipc call osd layout " .. next_layout)
end

hl.bind(mod .. " + M", function()
	cycle_workspace_layout(1)
end)

hl.bind(mod .. " + SHIFT + M", function()
	cycle_workspace_layout(-1)
end)

-- 2. Per-window width controls for the scrolling layout.
-- In master mode, SUPER+F toggles the active window's maximized state.
hl.bind(mod .. " + F", function()
	if active_layout() == "scrolling" then
		local key = active_window_key()
		if not key then
			return
		end
		local expanded = not expanded_columns[key]
		expanded_columns[key] = expanded
		hl.dispatch(hl.dsp.layout(expanded and "colresize 1.0" or "colresize 0.5"))
	elseif floating_layout.is_floating(active_layout()) and floating_layout.toggle_maximize then
		floating_layout.toggle_maximize()
	else
		hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }))
	end
end)

-- Explicitly expand the focused scrolling column to the full usable width.
hl.bind(mod .. " + SHIFT + F", function()
	if active_layout() == "scrolling" then
		set_active_column_width(1.0)
	elseif floating_layout.is_floating(active_layout()) and floating_layout.set_maximized then
		floating_layout.set_maximized(true)
	else
		hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "set" }))
	end
end)

-- Explicitly restore the focused scrolling column to its normal half-width.
hl.bind(mod .. " + CTRL + F", function()
	if active_layout() == "scrolling" then
		set_active_column_width(0.5)
	elseif floating_layout.is_floating(active_layout()) and floating_layout.set_maximized then
		floating_layout.set_maximized(false)
	else
		hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "unset" }))
	end
end)
-- Applications & Utilities
hl.bind(mod .. " + RETURN", hl.dsp.exec_cmd("ghostty"))
hl.bind(mod .. " + X", hl.dsp.exec_cmd("ghostty"))
hl.bind(mod .. " + E", hl.dsp.exec_cmd("nautilus"))
hl.bind(mod .. " + A", hl.dsp.exec_cmd("firefox"))
hl.bind(mod .. " + D", hl.dsp.exec_cmd("quickshell ipc call launcher toggle all"))
hl.bind(mod .. " + ALT + S", hl.dsp.exec_cmd("spotifast")) -- moved from SUPER+S
hl.bind(mod .. " + T", hl.dsp.exec_cmd("quickshell ipc call theme toggle"))
hl.bind(mod .. " + R", hl.dsp.exec_cmd("foliate"))
hl.bind(mod .. " + Z", hl.dsp.exec_cmd("zapfast"))

-- Quickshell General Settings panel and bar
hl.bind(mod .. " + S", hl.dsp.exec_cmd("quickshell ipc call popup toggle settings"))
hl.bind(mod .. " + B", hl.dsp.exec_cmd("quickshell ipc call bar toggle"))
hl.bind(mod .. " + ALT + B", hl.dsp.exec_cmd("quickshell ipc call bar toggleAutoHide"))

-- Direct bar popups & overlays
hl.bind(mod .. " + SHIFT + B", hl.dsp.exec_cmd("quickshell ipc call popup toggle bluetooth"))
hl.bind(mod .. " + SHIFT + W", hl.dsp.exec_cmd("quickshell ipc call popup toggle wifi"))
hl.bind(mod .. " + N", hl.dsp.exec_cmd("quickshell ipc call notifications toggleCenter"))
hl.bind(mod .. " + SHIFT + slash", hl.dsp.exec_cmd("quickshell ipc call keybinds toggle"))
hl.bind(mod .. " + Escape", hl.dsp.exec_cmd("quickshell ipc call powermenu toggle"))
hl.bind(mod .. " + comma", hl.dsp.exec_cmd("quickshell ipc call settings toggle"))

-- Scripts & System
hl.bind(mod .. " + C", hl.dsp.exec_cmd("~/.config/hypr/scripts/caffeine.sh toggle"))
hl.bind(mod .. " + SHIFT + C", hl.dsp.exec_cmd("quickshell ipc call capture colorpicker"))
hl.bind(mod .. " + backslash", hl.dsp.exec_cmd("~/.config/hypr/scripts/phone_connect.lua"))
hl.bind(mod .. " + period", hl.dsp.exec_cmd("localsend"))
hl.bind(mod .. " + L", hl.dsp.exec_cmd("quickshell ipc call lockscreen lock || hyprlock"))
hl.bind("Print", hl.dsp.exec_cmd("quickshell ipc call capture toggle smart"))

-- Zero-polling Caps Lock / Num Lock native OSD & LockScreen state sync
hl.bind("Caps_Lock", hl.dsp.exec_cmd("quickshell ipc call osd checkCaps"), lock_watch)
hl.bind("Num_Lock", hl.dsp.exec_cmd("quickshell ipc call osd checkNum"), lock_watch)

-- Quickshell launcher
-- Search apps/files and Hister together with SUPER+D; use !ai, !yt, !hister, etc.
hl.bind(mod .. " + semicolon", hl.dsp.exec_cmd("quickshell ipc call launcher toggle clipboard"))
hl.bind(mod .. " + apostrophe", hl.dsp.exec_cmd("quickshell ipc call launcher toggle emoji"))
hl.bind(mod .. " + slash", hl.dsp.exec_cmd("quickshell ipc call launcher toggle files"))
hl.bind(mod .. " + W", hl.dsp.exec_cmd("quickshell ipc call wallpaper toggle"))
hl.bind(mod .. " + ALT + W", hl.dsp.exec_cmd("quickshell ipc call widgets picker"))

-- -----------------------------------------------------
-- Hardware & Media Controls (laptop direct keys)
-- -----------------------------------------------------
-- Audio & Mic (F1 - F4) — routed directly through Quickshell's native OSD with wpctl fallback
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("quickshell ipc call osd volumeToggle || wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), lock_only)
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("quickshell ipc call osd volumeDown || wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), rep_lock)
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("quickshell ipc call osd volumeUp || wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+"), rep_lock)
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("quickshell ipc call osd micToggle || wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), lock_only)

-- Brightness (F5 - F6) — routed directly through Quickshell's native OSD with brightnessctl fallback
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("quickshell ipc call osd brightnessDown || brightnessctl -c backlight set 5%-"), rep_lock)
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("quickshell ipc call osd brightnessUp || brightnessctl -c backlight set 5%+"), rep_lock)

-- Display / Projection (F7)
hl.bind("XF86Display", hl.dsp.exec_cmd('~/.config/hypr/scripts/sysnotifier.sh "display-toggle"'))

-- Lock screen (F8)
hl.bind("XF86ScreenSaver", hl.dsp.exec_cmd("quickshell ipc call lockscreen lock || hyprlock"), lock_only)

-- Airplane mode (F9)
hl.bind("XF86RFKill", hl.dsp.exec_cmd('~/.config/hypr/scripts/sysnotifier.sh "airplane-toggle"'), lock_only)

-- Touchpad toggle (F10)
hl.bind("XF86TouchpadToggle", hl.dsp.exec_cmd('~/.config/hypr/scripts/sysnotifier.sh "touchpad-toggle"'))
hl.bind("XF86TouchpadOn", hl.dsp.exec_cmd('~/.config/hypr/scripts/sysnotifier.sh "touchpad-toggle"'))
hl.bind("XF86TouchpadOff", hl.dsp.exec_cmd('~/.config/hypr/scripts/sysnotifier.sh "touchpad-toggle"'))

-- Media player controls
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), lock_only)
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), lock_only)
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), lock_only)
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), lock_only)

-- -----------------------------------------------------
-- External keyboard function mappings (SUPER + F-keys)
-- -----------------------------------------------------
hl.bind(mod .. " + F1", hl.dsp.exec_cmd("quickshell ipc call osd volumeToggle || wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), lock_only)
hl.bind(mod .. " + F2", hl.dsp.exec_cmd("quickshell ipc call osd volumeDown || wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), rep_lock)
hl.bind(mod .. " + F3", hl.dsp.exec_cmd("quickshell ipc call osd volumeUp || wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+"), rep_lock)
hl.bind(mod .. " + F4", hl.dsp.exec_cmd("quickshell ipc call osd micToggle || wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), lock_only)
hl.bind(mod .. " + F5", hl.dsp.exec_cmd('~/.config/hypr/scripts/sysnotifier.sh "reload"'))
hl.bind(mod .. " + F6", hl.dsp.exec_cmd('~/.config/hypr/scripts/sysnotifier.sh "touchpad-toggle"'))
hl.bind(mod .. " + F7", hl.dsp.exec_cmd('~/.config/hypr/scripts/sysnotifier.sh "airplane-toggle"'), lock_only)
hl.bind(mod .. " + F9", hl.dsp.exec_cmd("quickshell ipc call lockscreen lock || hyprlock"), lock_only)
hl.bind(mod .. " + F10", hl.dsp.exec_cmd('~/.config/hypr/scripts/sysnotifier.sh "display-toggle"'))
hl.bind(mod .. " + F11", hl.dsp.exec_cmd("quickshell ipc call osd brightnessDown || brightnessctl -c backlight set 5%-"), rep_lock)
hl.bind(mod .. " + F12", hl.dsp.exec_cmd("quickshell ipc call osd brightnessUp || brightnessctl -c backlight set 5%+"), rep_lock)

-- Mouse Bindings
hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Focus & Swapping
hl.bind(mod .. " + left", hl.dsp.focus({ direction = "l" }))
hl.bind(mod .. " + right", hl.dsp.focus({ direction = "r" }))
hl.bind(mod .. " + up", hl.dsp.focus({ direction = "u" }))
hl.bind(mod .. " + down", hl.dsp.focus({ direction = "d" }))

hl.bind(mod .. " + SHIFT + left", hl.dsp.window.swap({ direction = "l" }))
hl.bind(mod .. " + SHIFT + right", hl.dsp.window.swap({ direction = "r" }))
hl.bind(mod .. " + SHIFT + up", hl.dsp.window.swap({ direction = "u" }))
hl.bind(mod .. " + SHIFT + down", hl.dsp.window.swap({ direction = "d" }))

-- Windows 11-style Snap Tiling shortcuts in `lua:floating` mode
hl.bind(mod .. " + CTRL + left", function()
	if floating_layout.snap_active then floating_layout.snap_active("left") end
end)
hl.bind(mod .. " + CTRL + right", function()
	if floating_layout.snap_active then floating_layout.snap_active("right") end
end)
hl.bind(mod .. " + CTRL + up", function()
	if floating_layout.snap_active then floating_layout.snap_active("max") end
end)
hl.bind(mod .. " + CTRL + down", function()
	if floating_layout.snap_active then
		if not floating_layout.snap_active("unsnap") then
			floating_layout.snap_active("bottom")
		end
	end
end)

-- Layout Split Controls (Dwindle)
hl.bind(mod .. " + J", hl.dsp.layout("togglesplit"))
hl.bind(mod .. " + K", hl.dsp.layout("swapsplit"))

hl.bind(mod .. " + equal", function()
	hl.dispatch(hl.dsp.window.resize({ x = -10, y = 0, relative = true }))
end)

hl.bind(mod .. " + minus", function()
	hl.dispatch(hl.dsp.window.resize({ x = 10, y = 0, relative = true }))
end)

-- Workspaces
for i = 1, 10 do
	local key = i % 10
	hl.bind(mod .. " + " .. key, hl.dsp.focus({ workspace = i }))
	hl.bind(mod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
end

-- Float + shrink + centre the active window
hl.bind(mod .. " + V", function()
	hl.dispatch(hl.dsp.window.float({ active = true }))
	hl.dispatch(hl.dsp.window.resize({ x = 600, y = 400, relative = false }))
	hl.dispatch(hl.dsp.window.center({ active = true }))
end)

-- Visual Window Switcher (ScreencopyView thumbnails)
hl.bind(mod .. " + Tab", hl.dsp.exec_cmd("quickshell ipc call switcher next"))
hl.bind(mod .. " + SHIFT + Tab", hl.dsp.exec_cmd("quickshell ipc call switcher prev"))

hl.bind(mod .. " + Q", hl.dsp.window.close())

-- Minimize to hidden special workspace (`special:minimized`) & quick-restore to active workspace
hl.bind(mod .. " + H", function()
	if floating_layout.minimize_window then floating_layout.minimize_window() end
end)
hl.bind(mod .. " + SHIFT + H", function()
	if floating_layout.restore_minimized then floating_layout.restore_minimized() end
end)

hl.bind(mod .. " + mouse_up", function()
	hl.dispatch(hl.dsp.layout("move -col"))
end)

hl.bind(mod .. " + mouse_down", function()
	hl.dispatch(hl.dsp.layout("move +col"))
end)
