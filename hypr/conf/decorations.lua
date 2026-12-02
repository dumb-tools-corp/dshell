local ok_colors, colors = pcall(require, "conf.colors")
local active_border = (ok_colors and type(colors) == "table" and colors.color4) or "0xffffffff"
local inactive_border = (ok_colors and type(colors) == "table" and colors.color0) or "0xff595959"

hl.config({

	general = {
		gaps_in = 5,
		gaps_out = 11,
		border_size = 1,
		layout = "dwindle",
		resize_on_border = true,
		allow_tearing = false,
		col = {
			active_border = active_border,
			inactive_border = inactive_border,
		},
	},

	dwindle = {
		preserve_split = true,
		force_split = 2,
	},

	scrolling = {
		fullscreen_on_one_column = false,
		column_width = 0.5,
		follow_focus = 1,
	},

	decoration = {
		rounding = 0,
		rounding_power = 4.0,
		active_opacity = 0.98,
		inactive_opacity = 0.93,
		dim_inactive = true,
		dim_strength = 0.05,
		dim_special = 0.35,
	},

	animations = {
		enabled = true,
	},

	misc = {
		disable_hyprland_logo = true,
		disable_splash_rendering = true,
		disable_scale_notification = true,
		focus_on_activate = true,
		anr_missed_pings = 3,
		on_focus_under_fullscreen = 1,
		initial_workspace_tracking = 0,
		allow_session_lock_restore = true,
	},

	debug = {
		vfr = true,
	},

	render = {
		direct_scanout = 1,
	},
})
