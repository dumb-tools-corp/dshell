--------------------------------------------------
-- Monitor Configuration
--------------------------------------------------
-- See https://wiki.hypr.land/Configuring/Basics/Monitors/
hl.monitor({
	output = "eDP-1",
	mode = "1920x1080@60",
	position = "auto",
	scale = 1.20,
})

hl.monitor({
	output = "",
	mode = "preferred",
	position = "auto",
	scale = "auto",
})

hl.device({
	name = "opentabletdriver-virtual-artist-tablet",
	output = "eDP-1",
})

--------------------------------------------------
-- Core Compositor Configuration
--------------------------------------------------
hl.config({
	input = {
		kb_layout = "us",
		follow_mouse = 1,

		touchpad = {
			natural_scroll = true,
			tap_to_click = true,
		},
	},
	cursor = {
		no_hardware_cursors = true,
		use_cpu_buffer = false,
	},
})
hl.config({
	xwayland = {
		force_zero_scaling = true,
	},
})
