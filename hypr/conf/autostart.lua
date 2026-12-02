hl.on("hyprland.start", function()
	local autostart_apps = {
		"dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE",
		"wl-paste --type text --watch cliphist store",
		"wl-paste --type image --watch cliphist store",
		"systemctl --user restart quickshell.service || exec env QSG_RENDER_LOOP=basic QSG_RHI_BACKEND=vulkan MALLOC_CONF=narenas:2,dirty_decay_ms:500,muzzy_decay_ms:500,tcache_max:4096 QT_LOGGING_RULES=qt.svg.draw.warning=false quickshell",
		"exec awww-daemon",
		"exec udiskie --no-notify",
		"ollama serve",

		"exec dtheme watch",
		"python3 ~/.config/quickshell/scripts/list_wallpapers.py ~/Pictures/Wallpapers precache || true",
		"rm -f /tmp/caffeine_on && exec hypridle",

		"hyprctl setcursor Win11Concept-Light 32",
	}

	for _, app in ipairs(autostart_apps) do
		hl.exec_cmd(app)
	end
end)

-- Force Mesa/Intel EGL & Vulkan ICDs so apps don't load unused NVIDIA libraries
hl.env("__EGL_VENDOR_LIBRARY_FILENAMES", "/usr/share/glvnd/egl_vendor.d/50_mesa.json")
hl.env("VK_DRIVER_FILES", "/usr/share/vulkan/icd.d/intel_icd.json")

-- Reduce glibc multi-threaded heap fragmentation & disable AT-SPI accessibility bridge
hl.env("MALLOC_ARENA_MAX", "2")
hl.env("NO_AT_BRIDGE", "1")
hl.env("QT_ACCESSIBILITY", "0")

-- Cursor environment variables
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
hl.env("QT_QPA_PLATFORM", "wayland")
hl.env("AQ_NO_ATOMIC", "1")
hl.env("LIBVA_DRIVER_NAME", "iHD")
-- Set Hyprcursor and XCursor fallback environment variables
hl.env("XCURSOR_THEME", "Win11Concept-Light")
hl.env("XCURSOR_SIZE", "32")
hl.config({
	cursor = {
		enable_hyprcursor = false,
	},
})
