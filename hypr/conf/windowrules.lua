hl.env("GTK_USE_PORTAL", "1")

hl.window_rule({
	name = "scrivano-file-picker",
	match = {
		class = "^(com\\.github\\.scrivanolabs\\.scrivano|[Ss]crivano)$",
		title = "^$",
	},
	float = true,
	size = { 600, 600 },
	center = true,
	no_blur = true,
	border_size = 0,
})

hl.window_rule({
	name = "file-picker",
	match = {
		class = "^(xdg-desktop-portal-gtk|Xdg-desktop-portal-gtk)$",
	},
	float = true,

	size = { 600, 600 },
	center = true,
	no_blur = true,
	border_size = 0,
})
hl.window_rule({
	name = "firefox-pip",
	match = {
		title = "Picture-in-Picture",
	},
	float = true,
	pin = true,
	size = { 372, 221 },
	move = { "monitor_w - 392", "monitor_h - 241" },
	no_initial_focus = true,
	keep_aspect_ratio = true,
	suppress_event = "maximize fullscreen",
})
hl.window_rule({
	name = "localsend",
	match = {
		class = "^(localsend|org\\.localsend\\.localsend_app|LocalSend)$",
	},
	float = true,
	center = true,
	size = { 720, 480 },
})

hl.window_rule({
	name = "wallpicker",
	match = {
		title = "^(Wallpaper Picker)$",
	},
	float = true,
	center = true,
	size = { 980, 640 },
})
