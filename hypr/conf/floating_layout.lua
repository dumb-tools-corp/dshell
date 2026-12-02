-- Custom floating workspace layout (`lua:floating`) for Hyprland 0.57+.
-- Registers a native Hyprland Lua layout so `lua:floating` works everywhere:
-- per-workspace rules, `general.layout`, `SUPER+M` cycling, and Quickshell's LayoutModule/Settings.
--
-- Behavior:
-- - Entering `lua:floating` automatically floats tiled windows on that workspace
--   with clean centered/cascaded geometry (preserving already-floating windows).
-- - New windows opened on (or moved into) a `lua:floating` workspace auto-float.
-- - Leaving `lua:floating` (or moving an auto-floated window to a tiled workspace)
--   cleanly retiles only the windows that were auto-floated by this layout,
--   leaving permanently/manually floating windows (PiP, dialogs, etc.) untouched.
-- - If you explicitly un-float a window on a `lua:floating` workspace, it is respected
--   and placed cleanly by `recalculate(ctx)` without fighting your toggle.

-- - Minimization moves windows silently to `special:minimized` and restores them
--   into the active workspace when selected (e.g. via SUPER+Tab WindowSwitcher).

local M = {}

M.LAYOUT_SHORT = "floating"
M.LAYOUT_NAME = "lua:floating"
M.MINIMIZED_WS = "special:minimized"

local auto_floated = {}
local manually_tiled = {}
local internal_toggling = {}
local cascade_index = {}
local pending_ws_timers = {}
local minimized_stack = {}
local floating_workspaces = {}

local STATE_PATH = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/hypr_floating_state.lua"

local function lua_quote(s)
	return string.format("%q", tostring(s or ""))
end

local function save_state()
	local lines = { "return {" }
	lines[#lines + 1] = "\tfloating_workspaces = {"
	for ws_name, on in pairs(floating_workspaces) do
		if on and type(ws_name) == "string" and ws_name ~= "" then
			lines[#lines + 1] = "\t\t[" .. lua_quote(ws_name) .. "] = true,"
		end
	end
	lines[#lines + 1] = "\t},"
	lines[#lines + 1] = "\tauto_floated = {"
	for k, on in pairs(auto_floated) do
		if on and type(k) == "string" and k ~= "" then
			lines[#lines + 1] = "\t\t[" .. lua_quote(k) .. "] = true,"
		end
	end
	lines[#lines + 1] = "\t},"
	lines[#lines + 1] = "\tminimized_stack = {"
	for _, k in ipairs(minimized_stack) do
		if type(k) == "string" and k ~= "" then
			lines[#lines + 1] = "\t\t" .. lua_quote(k) .. ","
		end
	end
	lines[#lines + 1] = "\t},"
	if M._serialize_snap_state then
		local snap_chunk = M._serialize_snap_state()
		if type(snap_chunk) == "string" and snap_chunk ~= "" then
			lines[#lines + 1] = "\tsnap = " .. snap_chunk .. ","
		end
	end
	lines[#lines + 1] = "}"

	local tmp = STATE_PATH .. ".tmp"
	local f = io.open(tmp, "w")
	if not f then
		return
	end
	f:write(table.concat(lines, "\n") .. "\n")
	f:close()
	os.rename(tmp, STATE_PATH)
end

M._save_state = save_state

function M.normalize(name)
	local s = tostring(name or "dwindle"):gsub("^%s+", ""):gsub("%s+$", ""):lower()
	if s == M.LAYOUT_SHORT or s == M.LAYOUT_NAME then
		return M.LAYOUT_NAME
	end
	return s
end

function M.is_floating(name)
	return M.normalize(name) == M.LAYOUT_NAME
end

local function ws_key(ws)
	if not ws then
		return nil
	end
	return tostring(ws.addressable_name or ws.id or ws.name or "")
end

local function win_key(win)
	if not win or not win.address then
		return nil
	end
	return tostring(win.address)
end

local function get_window_by_key(key)
	if not key or tostring(key) == "" then
		return nil
	end
	local s = tostring(key)
	if s:sub(1, 8) ~= "address:" then
		s = "address:" .. s
	end
	return hl.get_window(s)
end

local function workspace_is_floating(ws)
	if not ws then
		return false
	end
	return M.is_floating(ws.tiled_layout)
end

local function is_minimized_workspace(ws)
	if not ws then
		return false
	end
	local name = tostring(ws.name or ws.addressable_name or "")
	return name == M.MINIMIZED_WS
end

local function remove_from_minimized_stack(key)
	if not key then
		return
	end
	for i = #minimized_stack, 1, -1 do
		if minimized_stack[i] == key then
			table.remove(minimized_stack, i)
		end
	end
end

function M.minimize_window(win)
	local target = win or hl.get_active_window()
	if not target or not target.mapped then
		return false
	end
	if is_minimized_workspace(target.workspace) then
		return false
	end
	local key = win_key(target)
	if key then
		remove_from_minimized_stack(key)
		minimized_stack[#minimized_stack + 1] = key
	end
	local ok = pcall(function()
		hl.dispatch(hl.dsp.window.move({
			workspace = M.MINIMIZED_WS,
			silent = true,
			window = target,
		}))
	end)
	save_state()
	return ok
end

function M.restore_minimized(addr)
	local target = nil
	if addr and tostring(addr) ~= "" then
		target = get_window_by_key(addr)
	else
		-- Pop most recently minimized window that still lives in special:minimized
		for i = #minimized_stack, 1, -1 do
			local candidate = get_window_by_key(minimized_stack[i])
			if candidate and candidate.mapped and is_minimized_workspace(candidate.workspace) then
				target = candidate
				break
			else
				table.remove(minimized_stack, i)
			end
		end
		if not target then
			local wins = hl.get_windows() or {}
			for _, w in ipairs(wins) do
				if w and w.mapped and is_minimized_workspace(w.workspace) then
					target = w
					break
				end
			end
		end
	end
	if not target then
		return false
	end
	local active_ws = hl.get_active_workspace()
	if not active_ws or not active_ws.addressable_name then
		return false
	end
	local key = win_key(target)
	remove_from_minimized_stack(key)
	local ok = pcall(function()
		hl.dispatch(hl.dsp.window.move({
			workspace = active_ws.addressable_name,
			silent = false,
			window = target,
		}))
		hl.dispatch(hl.dsp.focus({ window = target }))
		hl.dispatch(hl.dsp.window.bring_to_top())
	end)
	save_state()
	return ok
end

local function get_workspace_area(ws)
	local mon = (ws and ws.monitor) or hl.get_active_monitor()
	if not mon then
		return { x = 0, y = 0, w = 1280, h = 720 }
	end
	local mx = tonumber(mon.x) or 0
	local my = tonumber(mon.y) or 0
	local mw = tonumber(mon.width) or 1280
	local mh = tonumber(mon.height) or 720
	local scale = tonumber(mon.scale) or 1
	if scale <= 0 then
		scale = 1
	end
	local lw = mw / scale
	local lh = mh / scale
	local tr = tonumber(mon.transform) or 0
	if tr % 2 == 1 then
		lw, lh = lh, lw
	end
	local res = type(mon.reserved) == "table" and mon.reserved or {}
	local r_left = tonumber(res[1] or res.left) or 0
	local r_top = tonumber(res[2] or res.top) or 0
	local r_right = tonumber(res[3] or res.right) or 0
	local r_bottom = tonumber(res[4] or res.bottom) or 0
	return {
		x = math.floor(mx + r_left),
		y = math.floor(my + r_top),
		w = math.floor(math.max(320, lw - r_left - r_right)),
		h = math.floor(math.max(240, lh - r_top - r_bottom)),
	}
end

local function compute_float_box(area, step)
	local a = area or { x = 0, y = 0, w = 1280, h = 720 }
	local margin = 20
	local max_w = math.max(320, a.w - margin * 2)
	local max_h = math.max(240, a.h - margin * 2)
	local bw = math.floor(math.max(480, math.min(max_w, a.w * 0.68)))
	local bh = math.floor(math.max(360, math.min(max_h, a.h * 0.72)))
	bw = math.min(bw, max_w)
	bh = math.min(bh, max_h)

	local idx = (tonumber(step) or 0) % 6
	local offset = (idx - 2) * 26
	local base_x = a.x + math.floor((a.w - bw) / 2) + offset
	local base_y = a.y + math.floor((a.h - bh) / 2) + offset

	local min_x = a.x + margin
	local min_y = a.y + margin
	local max_x = math.max(min_x, a.x + a.w - bw - margin)
	local max_y = math.max(min_y, a.y + a.h - bh - margin)

	return {
		x = math.floor(math.max(min_x, math.min(max_x, base_x))),
		y = math.floor(math.max(min_y, math.min(max_y, base_y))),
		w = bw,
		h = bh,
	}
end

local function get_window_size(win)
	if not win or type(win.size) ~= "table" then
		return 0, 0
	end
	local w = tonumber(win.size[1] or win.size.x or win.size.w) or 0
	local h = tonumber(win.size[2] or win.size.y or win.size.h) or 0
	return w, h
end

local function set_window_floating(win, want_float)
	local key = win_key(win)
	if not key then
		return false
	end
	internal_toggling[key] = true
	local ok = pcall(function()
		hl.dispatch(hl.dsp.window.float({
			action = want_float and "set" or "unset",
			window = win,
		}))
	end)
	internal_toggling[key] = nil
	return ok
end

local function float_single_window(win, area_hint, force)
	local key = win_key(win)
	if not key then
		return
	end
	if not win.mapped then
		return
	end
	if win.fullscreen and win.fullscreen ~= 0 then
		return
	end
	if win.floating then
		return
	end
	if not force and manually_tiled[key] then
		return
	end

	local ws = win.workspace
	local wk = ws_key(ws) or "default"
	local area = area_hint or get_workspace_area(ws)
	local step = cascade_index[wk] or 0
	cascade_index[wk] = (step + 1) % 6
	local box = compute_float_box(area, step)

	auto_floated[key] = true
	manually_tiled[key] = nil
	save_state()

	if not set_window_floating(win, true) then
		return
	end

	-- Only resize/position if Hyprland left the window nearly full-screen or tiny
	local fresh = get_window_by_key(key) or win
	local cw, ch = get_window_size(fresh)
	local needs_box = (cw <= 0 or ch <= 0)
		or (cw >= area.w * 0.90 and ch >= area.h * 0.90)
		or (cw < 200 or ch < 150)

	if needs_box then
		pcall(function()
			hl.dispatch(hl.dsp.window.resize({
				x = box.w,
				y = box.h,
				relative = false,
				window = fresh,
			}))
			hl.dispatch(hl.dsp.window.move({
				x = box.x,
				y = box.y,
				relative = false,
				window = fresh,
			}))
		end)
	end
end

local function retile_single_window(win)
	local key = win_key(win)
	if not key or not auto_floated[key] then
		return
	end
	auto_floated[key] = nil
	manually_tiled[key] = nil
	if win.floating then
		set_window_floating(win, false)
	end
end

function M.float_workspace_windows(ws, area_hint, force)
	if not ws then
		return
	end
	local area = area_hint or get_workspace_area(ws)
	local wins = hl.get_workspace_windows(ws) or {}
	for _, win in ipairs(wins) do
		float_single_window(win, area, force)
	end
end

function M.retile_workspace_windows(ws)
	if not ws then
		return
	end
	local wk = ws_key(ws)
	if wk then
		cascade_index[wk] = 0
	end
	local wins = hl.get_workspace_windows(ws) or {}
	for _, win in ipairs(wins) do
		local key = win_key(win)
		if key then
			manually_tiled[key] = nil
		end
		retile_single_window(win)
	end
end

function M.cascade_workspace_windows(ws, area_hint)
	if not ws then
		return
	end
	local area = area_hint or get_workspace_area(ws)
	local wins = hl.get_workspace_windows(ws) or {}
	local step = 0
	for _, win in ipairs(wins) do
		if win and win.mapped and win.floating and (not win.fullscreen or win.fullscreen == 0) then
			local box = compute_float_box(area, step)
			step = step + 1
			pcall(function()
				hl.dispatch(hl.dsp.window.resize({
					x = box.w,
					y = box.h,
					relative = false,
					window = win,
				}))
				hl.dispatch(hl.dsp.window.move({
					x = box.x,
					y = box.y,
					relative = false,
					window = win,
				}))
			end)
		end
	end
end

local function schedule_float_workspace(ws_name, area_hint, force)
	if not ws_name or ws_name == "" then
		return
	end
	if pending_ws_timers[ws_name] then
		return
	end
	pending_ws_timers[ws_name] = hl.timer(function()
		pending_ws_timers[ws_name] = nil
		local ws = hl.get_workspace(ws_name)
		if ws and workspace_is_floating(ws) then
			M.float_workspace_windows(ws, area_hint, force)
		end
	end, { timeout = 15, type = "oneshot" })
end

function M.set_workspace_layout(ws, target_layout)
	if not ws or not ws.addressable_name then
		return
	end
	local target = M.normalize(target_layout)
	local was_floating = workspace_is_floating(ws)
	local will_float = M.is_floating(target)

	hl.workspace_rule({
		workspace = ws.addressable_name,
		layout = target,
	})

	floating_workspaces[ws.addressable_name] = will_float and true or nil
	save_state()

	if will_float then
		-- Explicit switch into floating layout floats all currently tiled windows on this workspace.
		local wins = hl.get_workspace_windows(ws) or {}
		for _, win in ipairs(wins) do
			local key = win_key(win)
			if key then
				manually_tiled[key] = nil
			end
		end
		cascade_index[ws_key(ws) or "default"] = 0
		schedule_float_workspace(ws.addressable_name, nil, true)
	elseif was_floating then
		-- Switching away from floating layout restores auto-floated windows back to tiled.
		M.retile_workspace_windows(ws)
	end

	local active_ws = hl.get_active_workspace()
	if not active_ws or ws_key(active_ws) == ws_key(ws) then
		if M.sync_snap_watcher then
			M.sync_snap_watcher(ws, will_float)
		end
	end
end

function M.sync_all()
	local workspaces = hl.get_workspaces() or {}
	for _, ws in ipairs(workspaces) do
		if workspace_is_floating(ws) then
			schedule_float_workspace(ws.addressable_name, nil, false)
		elseif not is_minimized_workspace(ws) then
			M.retile_workspace_windows(ws)
		end
	end
	if M.sync_snap_watcher then
		M.sync_snap_watcher()
	end
end

-- Register the native Hyprland Lua layout: referenced as `lua:floating`.
hl.layout.register(M.LAYOUT_SHORT, {
	recalculate = function(ctx)
		if not ctx or not ctx.targets then
			return
		end
		local area = ctx.area
		local workspaces_to_float = {}
		for i, target in ipairs(ctx.targets) do
			local box = compute_float_box(area, i - 1)
			target:place(box)
			local win = target.window
			local key = win_key(win)
			if win and key and not win.floating and not manually_tiled[key] then
				local ws = win.workspace
				if ws and ws.addressable_name then
					workspaces_to_float[ws.addressable_name] = area
				end
			end
		end
		for ws_name, ws_area in pairs(workspaces_to_float) do
			schedule_float_workspace(ws_name, ws_area, false)
		end
	end,

	layout_msg = function(ctx, msg)
		local cmd = tostring(msg or ""):gsub("^%s+", ""):gsub("%s+$", ""):lower()
		local ws = hl.get_active_workspace()
		if not ws then
			return false
		end
		if cmd == "cascade" then
			M.cascade_workspace_windows(ws, ctx and ctx.area or nil)
			return true
		elseif cmd == "floatall" then
			M.float_workspace_windows(ws, ctx and ctx.area or nil, true)
			return true
		elseif cmd == "tileall" then
			M.retile_workspace_windows(ws)
			return true
		elseif cmd == "center" then
			hl.dispatch(hl.dsp.window.center({ active = true }))
			return true
		elseif cmd:sub(1, 5) == "snap " and M.snap_active then
			return M.snap_active(cmd:sub(6))
		end
		return false
	end,
})

-- Auto-float new windows opened on a floating workspace.
hl.on("window.open", function(win)
	if not win then
		return
	end
	local ws = win.workspace
	if workspace_is_floating(ws) and not win.floating then
		schedule_float_workspace(ws.addressable_name, nil, false)
	end
end)

-- Float windows moved into a floating workspace, and retile auto-floated windows moved out.
hl.on("window.move_to_workspace", function(win, ws)
	local key = win_key(win)
	if not key then
		return
	end
	local target_ws = ws or (win and win.workspace)
	if is_minimized_workspace(target_ws) then
		return
	end
	remove_from_minimized_stack(key)
	if workspace_is_floating(target_ws) then
		manually_tiled[key] = nil
		if not win.floating then
			schedule_float_workspace(target_ws.addressable_name, nil, false)
		end
	else
		manually_tiled[key] = nil
		if auto_floated[key] then
			hl.timer(function()
				local fresh = get_window_by_key(key)
				if fresh and not workspace_is_floating(fresh.workspace) then
					retile_single_window(fresh)
				end
			end, { timeout = 15, type = "oneshot" })
		end
	end
end)

-- Respect manual float/tile toggles made by the user.
hl.on("window.update_state", function(win, changes)
	local key = win_key(win)
	if not key or not changes or changes.float == nil then
		return
	end
	if internal_toggling[key] then
		return
	end
	if changes.float == false then
		auto_floated[key] = nil
		if workspace_is_floating(win.workspace) then
			manually_tiled[key] = true
		end
	elseif changes.float == true then
		manually_tiled[key] = nil
	end
end)

local function cleanup_window(win)
	local key = win_key(win)
	if not key then
		return
	end
	auto_floated[key] = nil
	manually_tiled[key] = nil
	internal_toggling[key] = nil
	remove_from_minimized_stack(key)
	if M.cleanup_snap_window then
		M.cleanup_snap_window(key)
	end
	save_state()
end

hl.on("window.close", cleanup_window)
hl.on("window.destroy", cleanup_window)
hl.on("window.minimize", function(win)
	M.minimize_window(win)
end)

-- Initialize Windows 11-style drag-to-snap & directional split tiling in floating mode.
local floating_snap = require("conf.floating_snap")
floating_snap.init(M, {
	workspace_is_floating = workspace_is_floating,
	win_key = win_key,
	get_window_by_key = get_window_by_key,
	get_window_size = get_window_size,
})

local function restore_state()
	local loader = loadfile(STATE_PATH, "t", {})
	if not loader then
		return
	end
	local ok, data = pcall(loader)
	if not ok or type(data) ~= "table" then
		return
	end

	-- Collect live window addresses so stale keys from closed windows are pruned
	local live_wins = {}
	for _, w in ipairs(hl.get_windows() or {}) do
		local k = win_key(w)
		if k then
			live_wins[k] = w
		end
	end

	if type(data.auto_floated) == "table" then
		for k, on in pairs(data.auto_floated) do
			if on and live_wins[k] then
				auto_floated[k] = true
			end
		end
	end

	if type(data.minimized_stack) == "table" then
		minimized_stack = {}
		for _, k in ipairs(data.minimized_stack) do
			if live_wins[k] and is_minimized_workspace(live_wins[k].workspace) then
				minimized_stack[#minimized_stack + 1] = k
			end
		end
	end

	if type(data.floating_workspaces) == "table" then
		for ws_name, on in pairs(data.floating_workspaces) do
			if on and type(ws_name) == "string" and ws_name ~= "" then
				floating_workspaces[ws_name] = true
				pcall(hl.workspace_rule, {
					workspace = ws_name,
					layout = M.LAYOUT_NAME,
				})
			end
		end
	end

	if type(data.snap) == "table" and M._restore_snap_state then
		M._restore_snap_state(data.snap, live_wins)
	end
end

function M.resync_after_shell_restart()
	-- Re-apply persisted floating workspace rules in case Hyprland reloaded while Quickshell was down
	for ws_name, on in pairs(floating_workspaces) do
		if on and type(ws_name) == "string" and ws_name ~= "" then
			pcall(hl.workspace_rule, {
				workspace = ws_name,
				layout = M.LAYOUT_NAME,
			})
		end
	end
	if M._resync_snap_after_shell_restart then
		M._resync_snap_after_shell_restart()
	end
	M.sync_all()
end

hl.on("workspace.active", function(ws)
	M.sync_snap_watcher(ws)
end)

hl.on("monitor.focused", function(mon)
	local ws = (mon and mon.active_workspace) or hl.get_active_workspace()
	M.sync_snap_watcher(ws)
end)

hl.on("config.reloaded", function()
	hl.timer(function()
		restore_state()
		M.sync_all()
		M.sync_snap_watcher()
	end, { timeout = 40, type = "oneshot" })
end)

hl.on("hyprland.start", function()
	hl.timer(function()
		restore_state()
		M.sync_snap_watcher()
	end, { timeout = 60, type = "oneshot" })
end)

-- Restore immediately on module load (e.g. after hyprctl reload)
hl.timer(function()
	restore_state()
	M.sync_snap_watcher()
end, { timeout = 30, type = "oneshot" })

-- Expose globally for `hyprctl eval` callers (e.g. Quickshell LayoutModule & HyprSettings).
_G.hypr_floating_layout = M

return M
