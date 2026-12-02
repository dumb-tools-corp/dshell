-- Windows 11-style Snap Layouts, Directional Split Tiling, Snap Assist, and Unsnap-on-Drag
-- for Hyprland's custom `lua:floating` workspace mode.
-- Loaded by `conf/floating_layout.lua` and visually paired with Quickshell's `SnapOverlay.qml`.

local S = {}

local QUICKSHELL_SETTINGS = (os.getenv("HOME") or "") .. "/.config/quickshell/settings.json"

-- Live snap settings (initialized from settings.json and updated live via Quickshell SettingsCenter).
local cfg = {
	enabled = true,
	top_bar = true,
	directional = true,
	assist = true,
	unsnap_on_drag = true,
	side_mode = "halves",      -- "halves" | "thirds" | "columns"
	top_action = "layouts",    -- "layouts" | "maximize" | "top_half"
	edge_threshold = 24,       -- px from screen edge
	gap = 8,                   -- px outer & inner snap spacing
	auto_commit_ms = 1500,     -- ms to auto-snap while preview stays on the same zone (0 = off)
}

-- Geometry contract shared with SnapOverlay.qml (6 cards: 76x48, 8px gap, 12x10 pad -> 520x68).
local TOP_BAR_W = 520
local TOP_BAR_H = 68
local TOP_BAR_PAD_X = 12
local TOP_BAR_PAD_Y = 10
local TOP_CARD_W = 76
local TOP_CARD_H = 48
local TOP_CARD_GAP = 8

-- 0-indexed layout/slot IDs sent to QML match 1-indexed Lua tables (i - 1, j - 1).
local SNAP_LAYOUTS = {
	{
		name = "50 / 50 Split",
		slots = {
			{ rx = 0.0,   ry = 0.0, rw = 0.5,   rh = 1.0, label = "Left Half (50%)",      icon = "󰯌", comp = { 0.5, 0.0, 0.5, 1.0 } },
			{ rx = 0.5,   ry = 0.0, rw = 0.5,   rh = 1.0, label = "Right Half (50%)",     icon = "󰯌", comp = { 0.0, 0.0, 0.5, 1.0 } },
		},
	},
	{
		name = "67 / 33 Focus",
		slots = {
			{ rx = 0.0,   ry = 0.0, rw = 0.667, rh = 1.0, label = "Left Two-Thirds",      icon = "󰕴", comp = { 0.667, 0.0, 0.333, 1.0 } },
			{ rx = 0.667, ry = 0.0, rw = 0.333, rh = 1.0, label = "Right Third",          icon = "󰕴", comp = { 0.0, 0.0, 0.667, 1.0 } },
		},
	},
	{
		name = "50 / 25+25 Split",
		slots = {
			{ rx = 0.0,   ry = 0.0, rw = 0.5,   rh = 1.0, label = "Left Half (50%)",      icon = "󰕰", comp = { 0.5, 0.0, 0.5, 0.5 } },
			{ rx = 0.5,   ry = 0.0, rw = 0.5,   rh = 0.5, label = "Top-Right Quarter",    icon = "󰕰", comp = { 0.5, 0.5, 0.5, 0.5 } },
			{ rx = 0.5,   ry = 0.5, rw = 0.5,   rh = 0.5, label = "Bottom-Right Quarter", icon = "󰕰", comp = { 0.5, 0.0, 0.5, 0.5 } },
		},
	},
	{
		name = "3 Columns",
		slots = {
			{ rx = 0.0,   ry = 0.0, rw = 0.333, rh = 1.0, label = "Left Column (33%)",    icon = "󰌨", comp = { 0.333, 0.0, 0.334, 1.0 } },
			{ rx = 0.333, ry = 0.0, rw = 0.334, rh = 1.0, label = "Center Column (33%)",  icon = "󰌨", comp = { 0.667, 0.0, 0.333, 1.0 } },
			{ rx = 0.667, ry = 0.0, rw = 0.333, rh = 1.0, label = "Right Column (33%)",   icon = "󰌨", comp = { 0.0, 0.0, 0.333, 1.0 } },
		},
	},
	{
		name = "2×2 Grid",
		slots = {
			{ rx = 0.0,   ry = 0.0, rw = 0.5,   rh = 0.5, label = "Top-Left Quarter",     icon = "󰕰", comp = { 0.5, 0.0, 0.5, 0.5 } },
			{ rx = 0.5,   ry = 0.0, rw = 0.5,   rh = 0.5, label = "Top-Right Quarter",    icon = "󰕰", comp = { 0.0, 0.0, 0.5, 0.5 } },
			{ rx = 0.0,   ry = 0.5, rw = 0.5,   rh = 0.5, label = "Bottom-Left Quarter",  icon = "󰕰", comp = { 0.5, 0.5, 0.5, 0.5 } },
			{ rx = 0.5,   ry = 0.5, rw = 0.5,   rh = 0.5, label = "Bottom-Right Quarter", icon = "󰕰", comp = { 0.0, 0.5, 0.5, 0.5 } },
		},
	},
	{
		name = "Top / Bottom Stack",
		slots = {
			{ rx = 0.0,   ry = 0.0, rw = 1.0,   rh = 0.5, label = "Top Half (50%)",       icon = "󰯋", comp = { 0.0, 0.5, 1.0, 0.5 } },
			{ rx = 0.0,   ry = 0.5, rw = 1.0,   rh = 0.5, label = "Bottom Half (50%)",    icon = "󰯋", comp = { 0.0, 0.0, 1.0, 0.5 } },
		},
	},
}

local function json_escape(s)
	s = tostring(s or "")
	s = s:gsub("\\", "\\\\")
	s = s:gsub('"', '\\"')
	s = s:gsub("\n", " ")
	s = s:gsub("\r", " ")
	s = s:gsub("\t", " ")
	return s
end

local function shell_quote(s)
	return "'" .. tostring(s or ""):gsub("'", "'\\''") .. "'"
end

local function load_settings_from_disk()
	local f = io.open(QUICKSHELL_SETTINGS, "r")
	if not f then
		return
	end
	local raw = f:read("*a")
	f:close()
	if not raw or #raw == 0 then
		return
	end

	local function read_bool(key, default)
		local v = raw:match('"' .. key .. '"%s*:%s*(%a+)')
		if v == "true" then return true end
		if v == "false" then return false end
		return default
	end
	local function read_str(key, default)
		local v = raw:match('"' .. key .. '"%s*:%s*"([^"]*)"')
		return v or default
	end
	local function read_num(key, default)
		local v = raw:match('"' .. key .. '"%s*:%s*(%-?%d+)')
		return tonumber(v) or default
	end

	cfg.enabled = read_bool("floatSnapEnabled", cfg.enabled)
	cfg.top_bar = read_bool("floatSnapTopBar", cfg.top_bar)
	cfg.directional = read_bool("floatSnapDirectional", cfg.directional)
	cfg.assist = read_bool("floatSnapAssist", cfg.assist)
	cfg.unsnap_on_drag = read_bool("floatSnapUnsnapOnDrag", cfg.unsnap_on_drag)
	cfg.side_mode = read_str("floatSnapSideMode", cfg.side_mode)
	cfg.top_action = read_str("floatSnapTopAction", cfg.top_action)
	cfg.edge_threshold = math.max(8, math.min(80, read_num("floatSnapEdgeThreshold", cfg.edge_threshold)))
	cfg.gap = math.max(0, math.min(32, read_num("floatSnapGap", cfg.gap)))
	cfg.auto_commit_ms = math.max(0, math.min(6000, read_num("floatSnapAutoCommitMs", cfg.auto_commit_ms)))
end

local function get_vec2(v)
	if type(v) ~= "table" then
		return nil, nil
	end
	local x = tonumber(v.x or v[1])
	local y = tonumber(v.y or v[2])
	return x, y
end

local function get_monitor_metrics(mon)
	mon = mon or hl.get_monitor_at_cursor() or hl.get_active_monitor()
	if not mon then
		return {
			name = "",
			mx = 0, my = 0, mw = 1280, mh = 720,
			area = { x = 0, y = 0, w = 1280, h = 720 },
		}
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
		name = tostring(mon.name or ""),
		mx = math.floor(mx),
		my = math.floor(my),
		mw = math.floor(lw),
		mh = math.floor(lh),
		area = {
			x = math.floor(mx + r_left),
			y = math.floor(my + r_top),
			w = math.floor(math.max(320, lw - r_left - r_right)),
			h = math.floor(math.max(240, lh - r_top - r_bottom)),
		},
	}
end

local function get_hypr_border_size()
	local ok, b = pcall(hl.get_config, "general.border_size")
	if ok and tonumber(b) then
		return math.max(0, math.floor(tonumber(b)))
	end
	return 0
end

local function get_hypr_gaps_out()
	local ok, g = pcall(hl.get_config, "general.gaps_out")
	if ok and type(g) == "table" then
		return {
			top = math.max(0, math.floor(tonumber(g.top or g[1]) or 0)),
			right = math.max(0, math.floor(tonumber(g.right or g[2]) or 0)),
			bottom = math.max(0, math.floor(tonumber(g.bottom or g[3]) or 0)),
			left = math.max(0, math.floor(tonumber(g.left or g[4]) or 0)),
		}
	elseif ok and tonumber(g) then
		local v = math.max(0, math.floor(tonumber(g)))
		return { top = v, right = v, bottom = v, left = v }
	end
	local v = math.max(0, math.floor(tonumber(cfg.gap) or 0))
	return { top = v, right = v, bottom = v, left = v }
end

local function maximized_box(area)
	local b = get_hypr_border_size()
	local go = get_hypr_gaps_out()
	return {
		x = math.floor(area.x + go.left + b),
		y = math.floor(area.y + go.top + b),
		w = math.max(240, math.floor(area.w - go.left - go.right - b * 2)),
		h = math.max(180, math.floor(area.h - go.top - go.bottom - b * 2)),
	}
end

local function slot_box(area, rx, ry, rw, rh, gap)
	local g = math.max(0, math.floor(tonumber(gap) or 0))
	local b = get_hypr_border_size()
	local ix = area.x + g
	local iy = area.y + g
	local iw = math.max(240, area.w - g * 2)
	local ih = math.max(180, area.h - g * 2)

	local pad_l = (rx > 0.001) and math.floor(g / 2) or 0
	local pad_r = (rx + rw < 0.999) and math.ceil(g / 2) or 0
	local pad_t = (ry > 0.001) and math.floor(g / 2) or 0
	local pad_b = (ry + rh < 0.999) and math.ceil(g / 2) or 0

	local bx = math.floor(ix + rx * iw) + pad_l + b
	local by = math.floor(iy + ry * ih) + pad_t + b
	local bw = math.max(200, math.floor(rw * iw) - pad_l - pad_r - b * 2)
	local bh = math.max(160, math.floor(rh * ih) - pad_t - pad_b - b * 2)
	return { x = bx, y = by, w = bw, h = bh }
end

local function box_roughly_matches(a, b, tol)
	if not a or not b then
		return false
	end
	local t = tol or 36
	return math.abs(a.x - b.x) <= t
		and math.abs(a.y - b.y) <= t
		and math.abs(a.w - b.w) <= t
		and math.abs(a.h - b.h) <= t
end

local function box_overlap_area(a, b)
	if not a or not b then
		return 0
	end
	local ix = math.min(a.x + a.w, b.x + b.w) - math.max(a.x, b.x)
	local iy = math.min(a.y + a.h, b.y + b.h) - math.max(a.y, b.y)
	if ix <= 0 or iy <= 0 then
		return 0
	end
	return ix * iy
end

local function is_corner_slot(slot)
	if not slot then
		return false
	end
	local rx, ry, rw, rh = slot[1], slot[2], slot[3], slot[4]
	return math.abs(rw - 0.5) < 0.02
		and math.abs(rh - 0.5) < 0.02
		and (math.abs(rx) < 0.02 or math.abs(rx - 0.5) < 0.02)
		and (math.abs(ry) < 0.02 or math.abs(ry - 0.5) < 0.02)
end

local function is_half_split_slot(slot)
	if not slot then
		return false
	end
	local rw, rh = slot[3], slot[4]
	-- Vertical 50/50 or 67/33 splits, or horizontal 50/50 top/bottom splits
	local vertical_two_way = math.abs(rh - 1.0) < 0.02 and (math.abs(rw - 0.5) < 0.02 or math.abs(rw - 0.667) < 0.02 or math.abs(rw - 0.333) < 0.02)
	local horiz_two_way = math.abs(rw - 1.0) < 0.02 and math.abs(rh - 0.5) < 0.02
	return vertical_two_way or horiz_two_way
end

local STANDARD_SPLIT_SLOTS = {
	{ 0.0,   0.0, 0.5,   1.0 },
	{ 0.5,   0.0, 0.5,   1.0 },
	{ 0.0,   0.0, 1.0,   0.5 },
	{ 0.0,   0.5, 1.0,   0.5 },
	{ 0.0,   0.0, 0.5,   0.5 },
	{ 0.5,   0.0, 0.5,   0.5 },
	{ 0.0,   0.5, 0.5,   0.5 },
	{ 0.5,   0.5, 0.5,   0.5 },
	{ 0.0,   0.0, 0.667, 1.0 },
	{ 0.667, 0.0, 0.333, 1.0 },
	{ 0.0,   0.0, 0.333, 1.0 },
	{ 0.333, 0.0, 0.334, 1.0 },
}

local function local_box(box, m)
	if not box then
		return nil
	end
	return {
		x = math.floor(box.x - m.mx),
		y = math.floor(box.y - m.my),
		w = math.floor(box.w),
		h = math.floor(box.h),
	}
end

local function encode_box_json(b)
	if not b then
		return "null"
	end
	return string.format('{"x":%d,"y":%d,"w":%d,"h":%d}', b.x, b.y, b.w, b.h)
end

function S.init(M, helpers)
	local workspace_is_floating = helpers.workspace_is_floating
	local win_key = helpers.win_key
	local get_window_by_key = helpers.get_window_by_key
	local get_window_size = helpers.get_window_size

	load_settings_from_disk()

	-- Per-window remembered pre-snap floating sizes { [win_key] = { w, h } }
	local pre_snap_sizes = {}
	-- Per-window tracked snapped split slot { [win_key] = { slot = {rx,ry,rw,rh}, box = {x,y,w,h} } }
	local snapped_slots = {}
	-- Per-window border-respecting floating maximize state
	local maximized_windows = {}
	local pre_max_geom = {}
	local last_float_geom = {}
	local internal_fs_guard = {}
	-- Monotonic tick counter to suppress false drag detection right after programmatic snap moves
	local suppress_ticks = 0
	local last_ipc_sig = ""
	local overlay_visible = false
	-- If dwell auto-commit snaps while the mouse button is still held, re-lock the box on button release
	local pending_reapply = nil -- { key = string, box = table, ticks_left = number }

	local prev = { key = nil, wx = 0, wy = 0, ww = 0, wh = 0, cx = 0, cy = 0, cur_moved = false }
	local drag = {
		active = false,
		win_key = nil,
		start_cx = 0,
		start_cy = 0,
		start_wx = 0,
		start_wy = 0,
		vx = 0,
		vy = 0,
		still_ticks = 0,
		top_bar_open = false,
		unsnapped_this_drag = false,
		started_with_super = false,
		dwell_sig = "",
		dwell_ticks = 0,
		candidate = nil, -- { mon, box, comp, label, sublabel, icon, hl, hs, show_top_bar, tbx, tby }
	}

	local function is_super_down()
		local ok1, l = pcall(hl.is_key_down, "Super_L")
		if ok1 and l then return true end
		local ok2, r = pcall(hl.is_key_down, "Super_R")
		if ok2 and r then return true end
		return false
	end

	local function send_hide()
		if not overlay_visible and last_ipc_sig == "" then
			return
		end
		overlay_visible = false
		last_ipc_sig = ""
		pcall(hl.exec_cmd, "quickshell ipc call snap hide")
	end

	local function send_preview(cand)
		if not cand or (not cand.box and not cand.show_top_bar) then
			send_hide()
			return
		end
		local m = cand.mon
		local lb = local_box(cand.box, m)
		local lc = local_box(cand.comp, m)
		local ltbx = math.floor((cand.tbx or 0) - m.mx)
		local ltby = math.floor((cand.tby or 8) - m.my)
		local sig = string.format(
			"%s|%d|%d|%d|%s|%s|%s|%s",
			m.name,
			cand.show_top_bar and 1 or 0,
			cand.hl or -1,
			cand.hs or -1,
			lb and (lb.x .. "," .. lb.y .. "," .. lb.w .. "," .. lb.h) or "-",
			lc and (lc.x .. "," .. lc.y .. "," .. lc.w .. "," .. lc.h) or "-",
			cand.label or "",
			cand.sublabel or ""
		)
		if sig == last_ipc_sig then
			return
		end
		last_ipc_sig = sig
		overlay_visible = true
		local payload = string.format(
			'{"active":true,"mon":"%s","topBar":%s,"tbx":%d,"tby":%d,"hl":%d,"hs":%d,"box":%s,"comp":%s,"label":"%s","sublabel":"%s","icon":"%s","autoCommitMs":%d}',
			json_escape(m.name),
			cand.show_top_bar and "true" or "false",
			ltbx,
			ltby,
			cand.hl or -1,
			cand.hs or -1,
			encode_box_json(lb),
			encode_box_json(lc),
			json_escape(cand.label or ""),
			json_escape(cand.sublabel or ""),
			json_escape(cand.icon or "󰯌"),
			(cand.box and cfg.auto_commit_ms > 0) and cfg.auto_commit_ms or 0
		)
		pcall(hl.exec_cmd, "quickshell ipc call snap update " .. shell_quote(payload))
	end

	local function get_win_box(win)
		if not win then
			return nil
		end
		local wx, wy = get_vec2(win.at)
		local ww, wh = get_window_size(win)
		if not wx or not wy or ww <= 0 or wh <= 0 then
			return nil
		end
		return { x = wx, y = wy, w = ww, h = wh }
	end

	local function record_float_geom(win)
		if not win or not win.mapped or not win.floating then
			return
		end
		if win.fullscreen and win.fullscreen ~= 0 then
			return
		end
		local key = win_key(win)
		if not key or maximized_windows[key] then
			return
		end
		local wb = get_win_box(win)
		if wb and wb.w >= 200 and wb.h >= 150 then
			last_float_geom[key] = wb
		end
	end

	local function detect_window_slot(win, area)
		if not win or not area then
			return nil
		end
		local key = win_key(win)
		local wb = get_win_box(win)
		if not wb then
			return nil
		end
		-- Check tracked slot first (use generous tolerance so Bar reserved-area changes during shell restarts don't drop tracked slots)
		if key and snapped_slots[key] then
			local rec = snapped_slots[key]
			local live_box = rec.slot and slot_box(area, rec.slot[1], rec.slot[2], rec.slot[3], rec.slot[4], cfg.gap) or rec.box
			if box_roughly_matches(wb, rec.box, 56) or box_roughly_matches(wb, live_box, 56) then
				return rec.slot, live_box
			else
				snapped_slots[key] = nil
			end
		end
		-- Fallback: geometric detection against standard split zones (survives config reloads & shell restarts)
		for _, s in ipairs(STANDARD_SPLIT_SLOTS) do
			local sb = slot_box(area, s[1], s[2], s[3], s[4], cfg.gap)
			if box_roughly_matches(wb, sb, 52) then
				return s, sb
			end
		end
		return nil
	end

	local function list_workspace_candidates(ws, exclude_keys)
		local out = {}
		if not ws then
			return out
		end
		local wins = hl.get_workspace_windows(ws) or {}
		for _, w in ipairs(wins) do
			local wk = win_key(w)
			if wk and not (exclude_keys and exclude_keys[wk])
				and w.mapped and not w.hidden
				and (not w.fullscreen or w.fullscreen == 0) then
				out[#out + 1] = w
			end
		end
		table.sort(out, function(a, b)
			return (tonumber(a.focus_history_id) or 9999) < (tonumber(b.focus_history_id) or 9999)
		end)
		return out
	end

	local function is_slot_occupied(ws, area, target_box, exclude_keys)
		if not ws or not area or not target_box then
			return nil
		end
		local target_area = math.max(1, target_box.w * target_box.h)
		local wins = list_workspace_candidates(ws, exclude_keys)
		for _, w in ipairs(wins) do
			local wb = get_win_box(w)
			if wb then
				if box_roughly_matches(wb, target_box, 36) then
					return w
				end
				-- Only treat partially-overlapping windows as occupants if they are already snapped
				local w_slot = detect_window_slot(w, area)
				if w_slot then
					local ov = box_overlap_area(wb, target_box)
					local win_area = math.max(1, wb.w * wb.h)
					if (ov / target_area) >= 0.40 or (ov / win_area) >= 0.40 then
						return w
					end
				end
			end
		end
		return nil
	end

	-- When snapping to any corner, check if another window currently occupies a half-split
	-- containing that corner so it can shrink into the sibling quarter and share the split.
	local function find_half_split_to_share(ws, area, corner_slot, snapped_key)
		if not ws or not area or not is_corner_slot(corner_slot) then
			return nil, nil
		end
		local rx, ry = corner_slot[1], corner_slot[2]
		local sib_y = (ry < 0.25) and 0.5 or 0.0
		local sib_x = (rx < 0.25) and 0.5 or 0.0
		local checks = {
			-- Vertical half containing this corner (Left Half or Right Half)
			{ half = { rx, 0.0, 0.5, 1.0 }, sibling = { rx, sib_y, 0.5, 0.5 } },
			-- Horizontal half containing this corner (Top Half or Bottom Half)
			{ half = { 0.0, ry, 1.0, 0.5 }, sibling = { sib_x, ry, 0.5, 0.5 } },
		}
		-- Also support 67/33 vertical half-splits
		if rx < 0.25 then
			checks[#checks + 1] = { half = { 0.0, 0.0, 0.667, 1.0 }, sibling = { 0.0, sib_y, 0.5, 0.5 } }
		else
			checks[#checks + 1] = { half = { 0.667, 0.0, 0.333, 1.0 }, sibling = { 0.5, sib_y, 0.5, 0.5 } }
		end

		local exclude = snapped_key and { [snapped_key] = true } or nil
		local wins = list_workspace_candidates(ws, exclude)
		for _, chk in ipairs(checks) do
			local half_box = slot_box(area, chk.half[1], chk.half[2], chk.half[3], chk.half[4], cfg.gap)
			for _, w in ipairs(wins) do
				local wb = get_win_box(w)
				if wb and box_roughly_matches(wb, half_box, 38) then
					return w, chk.sibling
				end
			end
		end
		return nil, nil
	end

	local function resolve_smart_comp_slot(ws, area, slot, default_comp_slot, exclude_keys)
		if not area or not slot then
			return nil
		end
		if is_corner_slot(slot) then
			local rx, ry = slot[1], slot[2]
			local sib_y = (ry < 0.25) and 0.5 or 0.0
			local sib_x = (rx < 0.25) and 0.5 or 0.0
			local same_col = { rx, sib_y, 0.5, 0.5 }
			local same_row = { sib_x, ry, 0.5, 0.5 }
			local candidates = {}
			if default_comp_slot then
				candidates[#candidates + 1] = default_comp_slot
			end
			candidates[#candidates + 1] = same_col
			candidates[#candidates + 1] = same_row
			for _, cslot in ipairs(candidates) do
				local cbox = slot_box(area, cslot[1], cslot[2], cslot[3], cslot[4], cfg.gap)
				if not is_slot_occupied(ws, area, cbox, exclude_keys) then
					return cslot
				end
			end
			return nil
		end
		if not default_comp_slot then
			return nil
		end
		local cbox = slot_box(area, default_comp_slot[1], default_comp_slot[2], default_comp_slot[3], default_comp_slot[4], cfg.gap)
		if is_slot_occupied(ws, area, cbox, exclude_keys) then
			return nil
		end
		return default_comp_slot
	end

	local function apply_box_to_window(win, box, record_presnap, focus_win, slot_meta, is_max)
		if not win or not box then
			return false
		end
		local key = win_key(win)
		if key then
			if not is_max then
				maximized_windows[key] = nil
				pre_max_geom[key] = nil
			end
			if record_presnap and not pre_snap_sizes[key] then
				local cw, ch = get_window_size(win)
				if cw >= 200 and ch >= 150 then
					pre_snap_sizes[key] = { w = cw, h = ch }
				end
			end
			if slot_meta then
				snapped_slots[key] = {
					slot = slot_meta,
					box = { x = math.floor(box.x), y = math.floor(box.y), w = math.floor(box.w), h = math.floor(box.h) },
				}
			elseif not is_max then
				snapped_slots[key] = nil
			end
			if M._save_state then M._save_state() end
		end
		suppress_ticks = 8
		if not win.floating then
			pcall(function()
				hl.dispatch(hl.dsp.window.float({ action = "set", window = win }))
			end)
		end
		local ok = pcall(function()
			hl.dispatch(hl.dsp.window.resize({
				x = math.floor(box.w),
				y = math.floor(box.h),
				relative = false,
				window = win,
			}))
			hl.dispatch(hl.dsp.window.move({
				x = math.floor(box.x),
				y = math.floor(box.y),
				relative = false,
				window = win,
			}))
			if focus_win then
				hl.dispatch(hl.dsp.focus({ window = win }))
				hl.dispatch(hl.dsp.window.bring_to_top())
			end
		end)
		return ok
	end

	local function apply_box_with_settle(win, box, record_presnap, focus_win, slot_meta, is_max)
		local key = win_key(win)
		local target_box = { x = math.floor(box.x), y = math.floor(box.y), w = math.floor(box.w), h = math.floor(box.h) }
		local ok = apply_box_to_window(win, target_box, record_presnap, focus_win, slot_meta, is_max)
		if ok and key then
			hl.timer(function()
				local fresh = get_window_by_key(key)
				if fresh and fresh.mapped and workspace_is_floating(fresh.workspace) then
					apply_box_to_window(fresh, target_box, false, false, slot_meta, is_max)
				end
			end, { timeout = 35, type = "oneshot" })
		end
		return ok
	end

	local function trigger_snap_assist(snapped_key, ws, m, slot, default_comp_slot)
		if not ws or not m then
			return
		end

		-- 1. If snapping to a corner and another window is split half on that side,
		--    automatically shrink the half-split window into the sibling quarter to share the split.
		if is_corner_slot(slot) then
			local half_win, sib_slot = find_half_split_to_share(ws, m.area, slot, snapped_key)
			if half_win and sib_slot then
				local sib_box = slot_box(m.area, sib_slot[1], sib_slot[2], sib_slot[3], sib_slot[4], cfg.gap)
				apply_box_with_settle(half_win, sib_box, true, false, sib_slot, false)
				send_hide()
				return
			end
		end

		if not cfg.assist then
			send_hide()
			return
		end

		local exclude = snapped_key and { [snapped_key] = true } or nil
		-- 2. Resolve an actually-empty complementary pane (never trigger Snap Assist if already occupied)
		local comp_slot = resolve_smart_comp_slot(ws, m.area, slot, default_comp_slot, exclude)
		if not comp_slot then
			send_hide()
			return
		end
		local comp_box = slot_box(m.area, comp_slot[1], comp_slot[2], comp_slot[3], comp_slot[4], cfg.gap)

		-- 3. Gather other windows on this workspace that are NOT already snapped into another pane
		local others = list_workspace_candidates(ws, exclude)
		local unsnapped = {}
		local has_snapped_other = false
		for _, w in ipairs(others) do
			if detect_window_slot(w, m.area) then
				has_snapped_other = true
			else
				unsnapped[#unsnapped + 1] = w
			end
		end

		if #unsnapped == 0 then
			send_hide()
			return
		end

		-- 4. Smart auto-split: if doing a half split (or filling the last remaining pane)
		--    and there is only ONE other unsnapped window, automatically split it into the complementary pane!
		if #unsnapped == 1 and (is_half_split_slot(slot) or has_snapped_other) then
			local partner = unsnapped[1]
			apply_box_with_settle(partner, comp_box, true, false, comp_slot, false)
			send_hide()
			return
		end

		local entries = {}
		for _, w in ipairs(unsnapped) do
			local wk = win_key(w)
			if wk then
				entries[#entries + 1] = string.format(
					'{"addr":"%s","title":"%s","cls":"%s"}',
					json_escape(wk),
					json_escape(w.title or w.class or "Window"),
					json_escape(w.class or "")
				)
			end
		end
		if #entries == 0 then
			send_hide()
			return
		end
		local lb = local_box(comp_box, m)
		local payload = string.format(
			'{"mon":"%s","box":%s,"gbox":%s,"windows":[%s]}',
			json_escape(m.name),
			encode_box_json(lb),
			encode_box_json(comp_box),
			table.concat(entries, ",")
		)
		overlay_visible = true
		last_ipc_sig = "assist"
		pcall(hl.exec_cmd, "quickshell ipc call snap assist " .. shell_quote(payload))
	end

	local function build_candidate(m, slot, comp_slot, label, sublabel, icon, opts)
		opts = opts or {}
		local a = m.area
		local is_max = opts.is_max or false
		local box = is_max and maximized_box(a) or slot_box(a, slot[1], slot[2], slot[3], slot[4], cfg.gap)
		local preview_comp_box = nil
		local effective_sublabel = sublabel

		local ws = hl.get_active_workspace()
		local exclude = drag.win_key and { [drag.win_key] = true } or nil
		if ws and not is_max then
			if is_corner_slot(slot) then
				local half_win, sib_slot = find_half_split_to_share(ws, a, slot, drag.win_key)
				if half_win and sib_slot then
					preview_comp_box = slot_box(a, sib_slot[1], sib_slot[2], sib_slot[3], sib_slot[4], cfg.gap)
					effective_sublabel = "Shares split with half window"
				else
					local smart_c = resolve_smart_comp_slot(ws, a, slot, comp_slot, exclude)
					if smart_c then
						preview_comp_box = slot_box(a, smart_c[1], smart_c[2], smart_c[3], smart_c[4], cfg.gap)
					end
				end
			elseif comp_slot then
				local smart_c = resolve_smart_comp_slot(ws, a, slot, comp_slot, exclude)
				if smart_c then
					preview_comp_box = slot_box(a, smart_c[1], smart_c[2], smart_c[3], smart_c[4], cfg.gap)
				end
			end
		end

		return {
			mon = m,
			slot = slot,
			comp_slot = comp_slot,
			is_max = is_max,
			box = box,
			comp = preview_comp_box,
			label = label,
			sublabel = effective_sublabel,
			icon = icon,
			hl = opts.hl,
			hs = opts.hs,
			show_top_bar = opts.show_top_bar or false,
			tbx = opts.tbx,
			tby = opts.tby,
		}
	end

	local function evaluate_drag_candidate(cx, cy)
		local m = get_monitor_metrics(hl.get_monitor_at_cursor())
		local a = m.area
		local edge = cfg.edge_threshold
		local corner = math.max(96, math.floor(math.min(a.w, a.h) * 0.15))

		local bar_x = a.x + math.floor((a.w - TOP_BAR_W) / 2)
		local bar_y = a.y + 8
		local top_bar_enabled = cfg.top_bar and cfg.top_action == "layouts"

		-- 1. Check Windows 11-style Top Snap Layouts Bar (with hover hysteresis once opened)
		local in_top_trigger = (cy <= a.y + edge + 14) and (cx >= bar_x - 64) and (cx <= bar_x + TOP_BAR_W + 64)
		local in_top_open_band = drag.top_bar_open and (cy <= bar_y + TOP_BAR_H + 28) and (cx >= bar_x - 36) and (cx <= bar_x + TOP_BAR_W + 36)

		if top_bar_enabled and (in_top_trigger or in_top_open_band) then
			drag.top_bar_open = true

			-- Hit-test against the 6 layout cards and their exact mini-slots
			for li, lay in ipairs(SNAP_LAYOUTS) do
				local card_x = bar_x + TOP_BAR_PAD_X + (li - 1) * (TOP_CARD_W + TOP_CARD_GAP)
				local card_y = bar_y + TOP_BAR_PAD_Y
				if cx >= card_x and cx <= card_x + TOP_CARD_W and cy >= card_y and cy <= card_y + TOP_CARD_H then
					local pad = 3
					local inner_w = TOP_CARD_W - pad * 2
					local inner_h = TOP_CARD_H - pad * 2
					local rel_x = (cx - (card_x + pad)) / inner_w
					local rel_y = (cy - (card_y + pad)) / inner_h
					for si, sl in ipairs(lay.slots) do
						if rel_x >= sl.rx - 0.04 and rel_x <= sl.rx + sl.rw + 0.04
							and rel_y >= sl.ry - 0.04 and rel_y <= sl.ry + sl.rh + 0.04 then
							return build_candidate(
								m,
								{ sl.rx, sl.ry, sl.rw, sl.rh },
								sl.comp,
								sl.label,
								lay.name,
								sl.icon,
								{ hl = li - 1, hs = si - 1, show_top_bar = true, tbx = bar_x, tby = bar_y }
							)
						end
					end
				end
			end

			-- Dragging hard to top edge outside a card slot -> Maximize preview while bar stays visible
			if cy <= a.y + 8 then
				return build_candidate(
					m,
					{ 0.0, 0.0, 1.0, 1.0 },
					nil,
					"Maximize",
					"Drop into bar below for split layouts",
					"󰊓",
					{ is_max = true, hl = -1, hs = -1, show_top_bar = true, tbx = bar_x, tby = bar_y }
				)
			end

			-- Bar open, waiting for cursor to enter a layout slot
			return {
				mon = m,
				box = nil,
				comp = nil,
				label = "",
				sublabel = "",
				icon = "󰕰",
				hl = -1,
				hs = -1,
				show_top_bar = true,
				tbx = bar_x,
				tby = bar_y,
			}
		else
			drag.top_bar_open = false
		end

		-- 2. Differentiated Half-Split vs Corner Hot Zones (matching user's viewport layout):
		--    - Middle ~52% vertical band (24%..76%) on Left/Right edges has a wider, easy-to-reach
		--      trigger zone dedicated strictly to Half Splits (never hijacked by diagonal motion).
		--    - Top 24% & Bottom 24% bands on Left/Right edges (and outer 22% on Top/Bottom edges)
		--      are dedicated to 2×2 Corner Splits.
		local half_edge = math.max(32, math.floor(edge * 1.6))
		local corner_y_top = a.y + math.floor(a.h * 0.24)
		local corner_y_bot = a.y + math.floor(a.h * 0.76)
		local corner_x_left = a.x + math.floor(a.w * 0.22)
		local corner_x_right = a.x + math.floor(a.w * 0.78)

		local in_mid_y = (cy > corner_y_top) and (cy < corner_y_bot)
		local at_left_half = in_mid_y and (cx <= a.x + half_edge)
		local at_right_half = in_mid_y and (cx >= a.x + a.w - half_edge)
		local at_left_edge = (cx <= a.x + edge)
		local at_right_edge = (cx >= a.x + a.w - edge)
		local at_top = (cy <= a.y + edge)
		local at_bottom = (cy >= a.y + a.h - edge)

		if not (at_left_half or at_right_half or at_left_edge or at_right_edge or at_top or at_bottom) then
			return nil
		end

		-- Left Middle Band -> Half Split (or 67/33 / 3-Col based on side_mode setting)
		if at_left_half then
			if cfg.side_mode == "thirds" then
				return build_candidate(m, { 0.0, 0.0, 0.667, 1.0 }, { 0.667, 0.0, 0.333, 1.0 },
					"Left Two-Thirds (67%)", "Focus Split · Release or hold to tile", "󰕴")
			elseif cfg.side_mode == "columns" then
				return build_candidate(m, { 0.0, 0.0, 0.333, 1.0 }, { 0.333, 0.0, 0.334, 1.0 },
					"Left Column (33%)", "3-Column Split · Release or hold to tile", "󰌨")
			end
			return build_candidate(m, { 0.0, 0.0, 0.5, 1.0 }, { 0.5, 0.0, 0.5, 1.0 },
				"Left Half (50%)", "50 / 50 Split · Release or hold to tile", "󰯌")
		end

		-- Right Middle Band -> Half Split (or 33% / 3-Col)
		if at_right_half then
			if cfg.side_mode == "thirds" then
				return build_candidate(m, { 0.667, 0.0, 0.333, 1.0 }, { 0.0, 0.0, 0.667, 1.0 },
					"Right Third (33%)", "Focus Split · Release or hold to tile", "󰕴")
			elseif cfg.side_mode == "columns" then
				return build_candidate(m, { 0.667, 0.0, 0.333, 1.0 }, { 0.333, 0.0, 0.334, 1.0 },
					"Right Column (33%)", "3-Column Split · Release or hold to tile", "󰌨")
			end
			return build_candidate(m, { 0.5, 0.0, 0.5, 1.0 }, { 0.0, 0.0, 0.5, 1.0 },
				"Right Half (50%)", "50 / 50 Split · Release or hold to tile", "󰯌")
		end

		-- Corner Splits (Top-Left, Bottom-Left, Top-Right, Bottom-Right)
		if cfg.directional then
			if (at_left_edge and cy <= corner_y_top) or (at_top and cx <= corner_x_left) then
				return build_candidate(m, { 0.0, 0.0, 0.5, 0.5 }, { 0.5, 0.0, 0.5, 0.5 },
					"Top-Left Quarter", "2×2 Corner Split", "󰕰")
			elseif (at_left_edge and cy >= corner_y_bot) or (at_bottom and cx <= corner_x_left) then
				return build_candidate(m, { 0.0, 0.5, 0.5, 0.5 }, { 0.5, 0.5, 0.5, 0.5 },
					"Bottom-Left Quarter", "2×2 Corner Split", "󰕰")
			elseif (at_right_edge and cy <= corner_y_top) or (at_top and cx >= corner_x_right) then
				return build_candidate(m, { 0.5, 0.0, 0.5, 0.5 }, { 0.0, 0.0, 0.5, 0.5 },
					"Top-Right Quarter", "2×2 Corner Split", "󰕰")
			elseif (at_right_edge and cy >= corner_y_bot) or (at_bottom and cx >= corner_x_right) then
				return build_candidate(m, { 0.5, 0.5, 0.5, 0.5 }, { 0.0, 0.5, 0.5, 0.5 },
					"Bottom-Right Quarter", "2×2 Corner Split", "󰕰")
			end
		elseif at_left_edge then
			return build_candidate(m, { 0.0, 0.0, 0.5, 1.0 }, { 0.5, 0.0, 0.5, 1.0 },
				"Left Half (50%)", "50 / 50 Split", "󰯌")
		elseif at_right_edge then
			return build_candidate(m, { 0.5, 0.0, 0.5, 1.0 }, { 0.0, 0.0, 0.5, 1.0 },
				"Right Half (50%)", "50 / 50 Split", "󰯌")
		end

		-- Top Edge middle (when top_action is maximize / top_half or top bar disabled)
		if at_top then
			if cfg.top_action == "top_half" then
				return build_candidate(m, { 0.0, 0.0, 1.0, 0.5 }, { 0.0, 0.5, 1.0, 0.5 },
					"Top Half (50%)", "Horizontal Split · Release or hold to tile", "󰯋")
			else
				return build_candidate(m, { 0.0, 0.0, 1.0, 1.0 }, nil,
					"Maximize", "Full Workspace Area", "󰊓", { is_max = true })
			end
		end

		-- Bottom Edge middle (horizontal split or center column)
		if at_bottom and cfg.directional then
			if cfg.side_mode == "columns" and cx >= a.x + a.w * 0.33 and cx <= a.x + a.w * 0.67 then
				return build_candidate(m, { 0.333, 0.0, 0.334, 1.0 }, { 0.667, 0.0, 0.333, 1.0 },
					"Center Column (33%)", "3-Column Split · Release or hold to tile", "󰌨")
			else
				return build_candidate(m, { 0.0, 0.5, 1.0, 0.5 }, { 0.0, 0.0, 1.0, 0.5 },
					"Bottom Half (50%)", "Horizontal Split · Release or hold to tile", "󰯋")
			end
		end

		return nil
	end

	local function apply_floating_maximize(win, want_max)
		if not win or not win.mapped or not workspace_is_floating(win.workspace) then
			return false
		end
		local key = win_key(win)
		if not key then
			return false
		end
		local m = get_monitor_metrics(win.workspace and win.workspace.monitor)
		local a = m.area

		if want_max then
			local orig = last_float_geom[key]
			if not orig then
				local wb = get_win_box(win)
				if wb and wb.w < a.w * 0.92 and wb.h < a.h * 0.92 and wb.w >= 200 and wb.h >= 150 then
					orig = wb
				else
					local bw = math.floor(math.max(480, math.min(a.w - 40, a.w * 0.68)))
					local bh = math.floor(math.max(360, math.min(a.h - 40, a.h * 0.72)))
					orig = {
						x = a.x + math.floor((a.w - bw) / 2),
						y = a.y + math.floor((a.h - bh) / 2),
						w = bw,
						h = bh,
					}
				end
			end
			pre_max_geom[key] = { x = orig.x, y = orig.y, w = orig.w, h = orig.h }
			pre_snap_sizes[key] = { w = orig.w, h = orig.h }
			local target_box = maximized_box(a)
			maximized_windows[key] = { box = target_box, mon = m.name }
			snapped_slots[key] = nil
			suppress_ticks = 12
			return apply_box_with_settle(win, target_box, false, false, nil, true)
		else
			local restore = pre_max_geom[key]
			if not restore and pre_snap_sizes[key] then
				local s = pre_snap_sizes[key]
				restore = {
					x = a.x + math.floor((a.w - s.w) / 2),
					y = a.y + math.floor((a.h - s.h) / 2),
					w = s.w,
					h = s.h,
				}
			end
			if not restore then
				local bw = math.floor(math.max(480, math.min(a.w - 40, a.w * 0.68)))
				local bh = math.floor(math.max(360, math.min(a.h - 40, a.h * 0.72)))
				restore = {
					x = a.x + math.floor((a.w - bw) / 2),
					y = a.y + math.floor((a.h - bh) / 2),
					w = bw,
					h = bh,
				}
			end
			maximized_windows[key] = nil
			pre_max_geom[key] = nil
			pre_snap_sizes[key] = nil
			snapped_slots[key] = nil
			suppress_ticks = 12
			return apply_box_with_settle(win, restore, false, false, nil, false)
		end
	end

	local function finish_drag(commit, from_dwell)
		if not drag.active then
			return
		end
		local wkey = drag.win_key
		local cand = drag.candidate
		drag.active = false
		drag.win_key = nil
		drag.top_bar_open = false
		drag.still_ticks = 0
		drag.unsnapped_this_drag = false
		drag.started_with_super = false
		drag.dwell_sig = ""
		drag.dwell_ticks = 0
		drag.candidate = nil

		if commit and wkey and cand and cand.box then
			local win = get_window_by_key(wkey)
			if win and win.mapped and workspace_is_floating(win.workspace) then
				local target_box = { x = cand.box.x, y = cand.box.y, w = cand.box.w, h = cand.box.h }
				local slot_meta = (not cand.is_max) and cand.slot or nil
				suppress_ticks = 14
				if cand.is_max then
					apply_floating_maximize(win, true)
				else
					apply_box_to_window(win, target_box, true, false, slot_meta, false)
				end
				if from_dwell then
					pending_reapply = { key = wkey, box = target_box, slot = slot_meta, is_max = cand.is_max, ticks_left = 45 }
				else
					pending_reapply = nil
				end
				-- Follow-up re-apply after drag teardown settles so Hyprland never nudges it back
				if not cand.is_max then
					hl.timer(function()
						local fresh = get_window_by_key(wkey)
						if fresh and fresh.mapped and workspace_is_floating(fresh.workspace) then
							apply_box_to_window(fresh, target_box, false, false, slot_meta, false)
						end
					end, { timeout = 35, type = "oneshot" })
				end
				if not cand.is_max and cand.slot then
					local ws = win.workspace
					local mon = cand.mon
					local slot = cand.slot
					local comp_slot = cand.comp_slot
					send_hide()
					hl.timer(function()
						trigger_snap_assist(wkey, ws, mon, slot, comp_slot)
					end, { timeout = 90, type = "oneshot" })
					return
				end
			end
		end
		send_hide()
	end

	local function update_dwell_and_maybe_commit(cand)
		if not cand or not cand.box then
			drag.dwell_sig = ""
			drag.dwell_ticks = 0
			return false
		end
		local dsig = string.format("%s|%d,%d,%d,%d", cand.mon.name, cand.box.x, cand.box.y, cand.box.w, cand.box.h)
		if dsig ~= drag.dwell_sig then
			drag.dwell_sig = dsig
			drag.dwell_ticks = 0
			return false
		end
		drag.dwell_ticks = drag.dwell_ticks + 1
		if cfg.auto_commit_ms > 0 and (drag.dwell_ticks * 33) >= cfg.auto_commit_ms then
			finish_drag(true, true)
			return true
		end
		return false
	end

	local function poll_drag()
		if not cfg.enabled then
			if drag.active then
				finish_drag(false)
			end
			return
		end

		if pending_reapply then
			pending_reapply.ticks_left = pending_reapply.ticks_left - 1
			if pending_reapply.ticks_left <= 0 then
				pending_reapply = nil
			end
		end

		if suppress_ticks > 0 then
			suppress_ticks = suppress_ticks - 1
			prev.key = nil
			prev.cur_moved = false
			return
		end

		local win = hl.get_active_window()
		local cur = hl.get_cursor_pos()
		if not win or not cur or not win.mapped or not win.floating or (win.fullscreen and win.fullscreen ~= 0) then
			if drag.active then
				finish_drag(false)
			end
			prev.key = nil
			prev.cur_moved = false
			return
		end

		if not workspace_is_floating(win.workspace) then
			if drag.active then
				finish_drag(false)
			end
			prev.key = nil
			prev.cur_moved = false
			return
		end

		local key = win_key(win)
		local wx, wy = get_vec2(win.at)
		local ww, wh = get_window_size(win)
		local cx, cy = get_vec2(cur)
		if not key or not wx or not wy or not cx or not cy then
			return
		end

		local cur_moved = false
		if not drag.active then
			if maximized_windows[key] then
				local cur_m = get_monitor_metrics(win.workspace and win.workspace.monitor)
				local live_max = maximized_box(cur_m.area)
				if not box_roughly_matches({ x = wx, y = wy, w = ww, h = wh }, maximized_windows[key].box, 58)
					and not box_roughly_matches({ x = wx, y = wy, w = ww, h = wh }, live_max, 58) then
					maximized_windows[key] = nil
					pre_max_geom[key] = nil
				end
			else
				record_float_geom(win)
			end
		end

		if prev.key == key then
			local dx_w = wx - prev.wx
			local dy_w = wy - prev.wy
			local dx_c = cx - prev.cx
			local dy_c = cy - prev.cy
			local same_size = (math.abs(ww - prev.ww) <= 2 and math.abs(wh - prev.wh) <= 2)
			local win_moved = (math.abs(dx_w) + math.abs(dy_w)) >= 2
			cur_moved = (math.abs(dx_c) + math.abs(dy_c)) >= 2

			if not drag.active then
				-- Detect drag start: floating window moves without resizing alongside pointer movement
				if same_size and win_moved and (cur_moved or prev.cur_moved) then
					drag.active = true
					drag.win_key = key
					snapped_slots[key] = nil
					drag.start_cx = prev.cx
					drag.start_cy = prev.cy
					drag.start_wx = prev.wx
					drag.start_wy = prev.wy
					drag.vx = dx_c
					drag.vy = dy_c
					drag.still_ticks = 0
					drag.top_bar_open = false
					drag.unsnapped_this_drag = false
					drag.started_with_super = is_super_down()
					drag.dwell_sig = ""
					drag.dwell_ticks = 0
					drag.candidate = nil
				end
			else
				if drag.win_key ~= key then
					finish_drag(false)
				elseif drag.started_with_super and not is_super_down() then
					-- SUPER+mouse drag ended as soon as SUPER was released!
					finish_drag(true)
				elseif win_moved then
					drag.vx = drag.vx * 0.65 + dx_c * 0.35
					drag.vy = drag.vy * 0.65 + dy_c * 0.35
					drag.still_ticks = 0

					-- Windows 11-style Unsnap-on-Drag: restore pre-snap floating size once dragged away
					if cfg.unsnap_on_drag and not drag.unsnapped_this_drag and pre_snap_sizes[key] then
						local dist = math.abs(cx - drag.start_cx) + math.abs(cy - drag.start_cy)
						if dist >= 28 then
							local orig = pre_snap_sizes[key]
							pre_snap_sizes[key] = nil
							maximized_windows[key] = nil
							pre_max_geom[key] = nil
							snapped_slots[key] = nil
							drag.unsnapped_this_drag = true
							if orig and orig.w and orig.h and (math.abs(ww - orig.w) > 20 or math.abs(wh - orig.h) > 20) then
								pcall(function()
									hl.dispatch(hl.dsp.window.resize({
										x = math.floor(orig.w),
										y = math.floor(orig.h),
										relative = false,
										window = win,
									}))
								end)
							end
						end
					end

					drag.candidate = evaluate_drag_candidate(cx, cy)
					send_preview(drag.candidate)
					update_dwell_and_maybe_commit(drag.candidate)
				elseif cur_moved then
					-- Cursor moved while window stayed put -> drag button was already released!
					finish_drag(true)
				else
					-- Both cursor and window stationary (holding over a snap zone or just released)
					drag.still_ticks = drag.still_ticks + 1
					drag.candidate = evaluate_drag_candidate(cx, cy)
					send_preview(drag.candidate)
					if not update_dwell_and_maybe_commit(drag.candidate) then
						if drag.still_ticks >= 150 then
							finish_drag(drag.candidate ~= nil and drag.candidate.box ~= nil)
						end
					end
				end
			end
		elseif drag.active then
			finish_drag(false)
		end

		prev.key = key
		prev.wx = wx
		prev.wy = wy
		prev.ww = ww
		prev.wh = wh
		prev.cx = cx
		prev.cy = cy
		prev.cur_moved = cur_moved
	end

	local snap_timer = hl.timer(poll_drag, { timeout = 33, type = "repeat" })
	snap_timer:set_enabled(false)

	-- Non-consuming release observers for instant drop commit (covers both CSD titlebar drag and SUPER+mouse drag).
	local function on_drag_release()
		if drag.active then
			finish_drag(true, false)
		elseif pending_reapply then
			local pr = pending_reapply
			pending_reapply = nil
			hl.timer(function()
				local fresh = get_window_by_key(pr.key)
				if fresh and fresh.mapped and workspace_is_floating(fresh.workspace) then
					apply_box_to_window(fresh, pr.box, false, false, pr.slot, pr.is_max)
				end
			end, { timeout = 25, type = "oneshot" })
		end
	end

	-- Intercept client-initiated maximize (e.g. double-clicking a CSD titlebar or clicking Maximize)
	-- in `lua:floating` workspaces so Hyprland borders and outer gaps are always respected.
	hl.on("window.fullscreen", function(win)
		if not win or not win.mapped or not win.floating then
			return
		end
		if not workspace_is_floating(win.workspace) then
			return
		end
		local key = win_key(win)
		if not key or internal_fs_guard[key] then
			return
		end
		-- Only handle FSMODE_MAXIMIZED (1); leave true fullscreen (2) untouched.
		if win.fullscreen ~= 1 then
			return
		end
		internal_fs_guard[key] = true
		hl.timer(function()
			internal_fs_guard[key] = nil
		end, { timeout = 120, type = "oneshot" })

		pcall(function()
			hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 0, client = 0, window = win }))
		end)

		local want_max = (maximized_windows[key] == nil)
		hl.timer(function()
			local fresh = get_window_by_key(key)
			if fresh and fresh.mapped and workspace_is_floating(fresh.workspace) then
				apply_floating_maximize(fresh, want_max)
			end
		end, { timeout = 10, type = "oneshot" })
	end)

	hl.on("window.active", function(win)
		if win and win.mapped and win.floating and workspace_is_floating(win.workspace) then
			record_float_geom(win)
		end
	end)

	function M.toggle_maximize(win)
		local target = win or hl.get_active_window()
		if not target or not target.mapped or not workspace_is_floating(target.workspace) then
			return false
		end
		local key = win_key(target)
		if not key then
			return false
		end
		if target.fullscreen == 1 then
			internal_fs_guard[key] = true
			hl.timer(function() internal_fs_guard[key] = nil end, { timeout = 120, type = "oneshot" })
			pcall(function()
				hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 0, client = 0, window = target }))
			end)
		end
		return apply_floating_maximize(target, maximized_windows[key] == nil)
	end

	function M.set_maximized(want_max, win)
		local target = win or hl.get_active_window()
		if not target or not target.mapped or not workspace_is_floating(target.workspace) then
			return false
		end
		local key = win_key(target)
		if key and target.fullscreen == 1 then
			internal_fs_guard[key] = true
			hl.timer(function() internal_fs_guard[key] = nil end, { timeout = 120, type = "oneshot" })
			pcall(function()
				hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 0, client = 0, window = target }))
			end)
		end
		return apply_floating_maximize(target, want_max and true or false)
	end
	pcall(function()
		hl.bind("mouse:272", on_drag_release, { release = true, non_consuming = true, ignore_mods = true, transparent = true })
	end)
	pcall(function()
		hl.bind("Super_L", on_drag_release, { release = true, non_consuming = true, ignore_mods = true, transparent = true })
		hl.bind("Super_R", on_drag_release, { release = true, non_consuming = true, ignore_mods = true, transparent = true })
	end)

	function M.sync_snap_watcher(ws, override_floating)
		local is_float
		if override_floating ~= nil then
			is_float = override_floating and true or false
		else
			local target_ws = ws or hl.get_active_workspace()
			is_float = workspace_is_floating(target_ws)
		end
		local should_run = cfg.enabled and is_float
		if snap_timer then
			snap_timer:set_enabled(should_run)
		end
		if not should_run then
			if drag.active then
				finish_drag(false)
			else
				send_hide()
			end
			prev.key = nil
		end
	end

	function M.configure_snap(opts)
		if type(opts) ~= "table" then
			return
		end
		if opts.enabled ~= nil then cfg.enabled = not not opts.enabled end
		if opts.top_bar ~= nil then cfg.top_bar = not not opts.top_bar end
		if opts.directional ~= nil then cfg.directional = not not opts.directional end
		if opts.assist ~= nil then cfg.assist = not not opts.assist end
		if opts.unsnap_on_drag ~= nil then cfg.unsnap_on_drag = not not opts.unsnap_on_drag end
		if type(opts.side_mode) == "string" and opts.side_mode ~= "" then cfg.side_mode = opts.side_mode end
		if type(opts.top_action) == "string" and opts.top_action ~= "" then cfg.top_action = opts.top_action end
		if tonumber(opts.edge_threshold) then
			cfg.edge_threshold = math.max(8, math.min(80, math.floor(tonumber(opts.edge_threshold))))
		end
		if tonumber(opts.gap) then
			cfg.gap = math.max(0, math.min(32, math.floor(tonumber(opts.gap))))
		end
		if tonumber(opts.auto_commit_ms) then
			cfg.auto_commit_ms = math.max(0, math.min(6000, math.floor(tonumber(opts.auto_commit_ms))))
		end
		M.sync_snap_watcher()
	end

	function M.snap_window_box(addr, x, y, w, h, focus_win)
		local win = get_window_by_key(addr)
		if not win then
			return false
		end
		local m = get_monitor_metrics(win.workspace and win.workspace.monitor)
		local box = { x = x, y = y, w = w, h = h }
		local matched_slot = nil
		for _, s in ipairs(STANDARD_SPLIT_SLOTS) do
			if box_roughly_matches(box, slot_box(m.area, s[1], s[2], s[3], s[4], cfg.gap), 36) then
				matched_slot = s
				break
			end
		end
		return apply_box_with_settle(win, box, true, focus_win, matched_slot, false)
	end

	local NAMED_ZONES = {
		left    = { 0.0,   0.0, 0.5,   1.0, comp = { 0.5, 0.0, 0.5, 1.0 } },
		right   = { 0.5,   0.0, 0.5,   1.0, comp = { 0.0, 0.0, 0.5, 1.0 } },
		top     = { 0.0,   0.0, 1.0,   0.5, comp = { 0.0, 0.5, 1.0, 0.5 } },
		bottom  = { 0.0,   0.5, 1.0,   0.5, comp = { 0.0, 0.0, 1.0, 0.5 } },
		tl      = { 0.0,   0.0, 0.5,   0.5, comp = { 0.5, 0.0, 0.5, 0.5 } },
		tr      = { 0.5,   0.0, 0.5,   0.5, comp = { 0.0, 0.0, 0.5, 0.5 } },
		bl      = { 0.0,   0.5, 0.5,   0.5, comp = { 0.5, 0.5, 0.5, 0.5 } },
		br      = { 0.5,   0.5, 0.5,   0.5, comp = { 0.0, 0.5, 0.5, 0.5 } },
		max     = { 0.0,   0.0, 1.0,   1.0, comp = nil },
		left23  = { 0.0,   0.0, 0.667, 1.0, comp = { 0.667, 0.0, 0.333, 1.0 } },
		right13 = { 0.667, 0.0, 0.333, 1.0, comp = { 0.0, 0.0, 0.667, 1.0 } },
		col1    = { 0.0,   0.0, 0.333, 1.0, comp = { 0.333, 0.0, 0.334, 1.0 } },
		col2    = { 0.333, 0.0, 0.334, 1.0, comp = { 0.667, 0.0, 0.333, 1.0 } },
		col3    = { 0.667, 0.0, 0.333, 1.0, comp = { 0.0, 0.0, 0.333, 1.0 } },
	}

	function M.snap_active(zone_name)
		local win = hl.get_active_window()
		if not win or not win.mapped or not workspace_is_floating(win.workspace) then
			return false
		end
		local key = win_key(win)
		local z = tostring(zone_name or ""):lower()

		if z == "unsnap" then
			if key and maximized_windows[key] then
				return apply_floating_maximize(win, false)
			end
			local orig = key and pre_snap_sizes[key]
			if orig then
				pre_snap_sizes[key] = nil
				snapped_slots[key] = nil
				local m = get_monitor_metrics(win.workspace and win.workspace.monitor)
				local a = m.area
				local bx = a.x + math.floor((a.w - orig.w) / 2)
				local by = a.y + math.floor((a.h - orig.h) / 2)
				return apply_box_to_window(win, { x = bx, y = by, w = orig.w, h = orig.h }, false, false, nil, false)
			end
			return false
		end

		if z == "max" then
			return apply_floating_maximize(win, true)
		end

		local spec = NAMED_ZONES[z]
		if not spec then
			return false
		end
		local m = get_monitor_metrics(win.workspace and win.workspace.monitor)
		local slot = { spec[1], spec[2], spec[3], spec[4] }
		local box = slot_box(m.area, slot[1], slot[2], slot[3], slot[4], cfg.gap)
		local ok = apply_box_with_settle(win, box, true, false, slot, false)
		if ok then
			local ws = win.workspace
			hl.timer(function()
				trigger_snap_assist(key, ws, m, slot, spec.comp)
			end, { timeout = 70, type = "oneshot" })
		end
		return ok
	end

	function M._serialize_snap_state()
		local out = { "{" }
		out[#out + 1] = "pre_snap_sizes = {"
		for k, s in pairs(pre_snap_sizes) do
			if type(k) == "string" and type(s) == "table" and tonumber(s.w) and tonumber(s.h) then
				out[#out + 1] = string.format("[%q]={w=%d,h=%d},", k, math.floor(s.w), math.floor(s.h))
			end
		end
		out[#out + 1] = "}, snapped_slots = {"
		for k, rec in pairs(snapped_slots) do
			if type(k) == "string" and type(rec) == "table" and type(rec.slot) == "table" and type(rec.box) == "table" then
				local sl = rec.slot
				local b = rec.box
				out[#out + 1] = string.format(
					"[%q]={slot={%.4f,%.4f,%.4f,%.4f},box={x=%d,y=%d,w=%d,h=%d}},",
					k, tonumber(sl[1]) or 0, tonumber(sl[2]) or 0, tonumber(sl[3]) or 0.5, tonumber(sl[4]) or 1,
					math.floor(b.x or 0), math.floor(b.y or 0), math.floor(b.w or 0), math.floor(b.h or 0)
				)
			end
		end
		out[#out + 1] = "}, maximized_windows = {"
		for k, rec in pairs(maximized_windows) do
			if type(k) == "string" and type(rec) == "table" and type(rec.box) == "table" then
				local b = rec.box
				out[#out + 1] = string.format(
					"[%q]={mon=%q,box={x=%d,y=%d,w=%d,h=%d}},",
					k, tostring(rec.mon or ""),
					math.floor(b.x or 0), math.floor(b.y or 0), math.floor(b.w or 0), math.floor(b.h or 0)
				)
			end
		end
		out[#out + 1] = "}}"
		return table.concat(out, "")
	end

	function M._restore_snap_state(data, live_wins)
		if type(data) ~= "table" then return end
		if type(data.pre_snap_sizes) == "table" then
			for k, s in pairs(data.pre_snap_sizes) do
				if live_wins[k] and type(s) == "table" then
					pre_snap_sizes[k] = { w = tonumber(s.w) or 800, h = tonumber(s.h) or 600 }
				end
			end
		end
		if type(data.snapped_slots) == "table" then
			for k, rec in pairs(data.snapped_slots) do
				if live_wins[k] and type(rec) == "table" and type(rec.slot) == "table" and type(rec.box) == "table" then
					snapped_slots[k] = rec
				end
			end
		end
		if type(data.maximized_windows) == "table" then
			for k, rec in pairs(data.maximized_windows) do
				if live_wins[k] and type(rec) == "table" and type(rec.box) == "table" then
					maximized_windows[k] = rec
				end
			end
		end
	end

	function M._resync_snap_after_shell_restart()
		-- Clear any stale overlay/drag state left behind by a Quickshell crash
		overlay_visible = false
		last_ipc_sig = ""
		pending_reapply = nil
		suppress_ticks = 0
		if drag.active then
			drag.active = false
			drag.win_key = nil
			drag.top_bar_open = false
			drag.candidate = nil
		end
		prev.key = nil
		load_settings_from_disk()
		-- Re-align tracked snapped/maximized windows against the restored Bar reserved area
		for k, rec in pairs(snapped_slots) do
			local win = get_window_by_key(k)
			if win and win.mapped and win.floating and workspace_is_floating(win.workspace) and rec.slot then
				local m = get_monitor_metrics(win.workspace and win.workspace.monitor)
				local target_box = slot_box(m.area, rec.slot[1], rec.slot[2], rec.slot[3], rec.slot[4], cfg.gap)
				local wb = get_win_box(win)
				if wb and not box_roughly_matches(wb, target_box, 6) and box_roughly_matches(wb, target_box, 64) then
					apply_box_to_window(win, target_box, false, false, rec.slot, false)
				else
					rec.box = target_box
				end
			end
		end
		for k, rec in pairs(maximized_windows) do
			local win = get_window_by_key(k)
			if win and win.mapped and win.floating and workspace_is_floating(win.workspace) then
				local m = get_monitor_metrics(win.workspace and win.workspace.monitor)
				local target_box = maximized_box(m.area)
				local wb = get_win_box(win)
				if wb and not box_roughly_matches(wb, target_box, 6) and box_roughly_matches(wb, target_box, 64) then
					apply_box_to_window(win, target_box, false, false, nil, true)
				else
					rec.box = target_box
				end
			end
		end
		M.sync_snap_watcher()
	end

	function M.cleanup_snap_window(key)
		if key then
			pre_snap_sizes[key] = nil
			snapped_slots[key] = nil
			maximized_windows[key] = nil
			pre_max_geom[key] = nil
			last_float_geom[key] = nil
			internal_fs_guard[key] = nil
			if drag.active and drag.win_key == key then
				finish_drag(false)
			end
		end
	end
end

return S
