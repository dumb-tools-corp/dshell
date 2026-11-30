hl.config({

	general = {
		gaps_in = 5,
		gaps_out = 11,
		border_size = 2,
		layout = "dwindle",
		resize_on_border = true,
		allow_tearing = false,
		col = {
			active_border = "0xffffffff",
			inactive_border = "0xff595959",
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
		active_opacity = 0.92,
		inactive_opacity = 0.95,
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
