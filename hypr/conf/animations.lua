-- --- ANIMATION CURVES (BEZIERS) ---
-- Critically damped snap: instant launch, settles cleanly with zero bounce
hl.curve("snappy", { type = "bezier", points = { { 0.08, 0.92 }, { 0.14, 1.0 } } })

-- Smooth, direct glide for retiling and workspace slides
hl.curve("glide", { type = "bezier", points = { { 0.16, 1.0 }, { 0.3, 1.0 } } })

-- Fast, non-distracting exit curve
hl.curve("fastOut", { type = "bezier", points = { { 0.35, 0.0 }, { 0.85, 0.25 } } })

-- Balanced curve for subtle opacity and focus shifts
hl.curve("soft", { type = "bezier", points = { { 0.25, 0.1 }, { 0.25, 1.0 } } })

-- --- ANIMATIONS TREE ---
hl.animation({ leaf = "global", enabled = true, speed = 3.5, bezier = "glide" })

-- Borders: crisp focus indicator shift without the distracting spinning loop
hl.animation({ leaf = "border", enabled = true, speed = 2.0, bezier = "snappy" })
hl.animation({ leaf = "borderangle", enabled = false })

-- Windows: tight 94% scale-in so windows appear instantly where your eyes expect them
hl.animation({ leaf = "windows", enabled = true, speed = 2.6, bezier = "snappy", style = "slide" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 2.4, bezier = "snappy", style = "popin 94%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.6, bezier = "fastOut", style = "popin 96%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 2.5, bezier = "glide", style = "slide" })

-- Fades: rapid, low-latency transitions that don't delay reading text
hl.animation({ leaf = "fade", enabled = true, speed = 2.2, bezier = "soft" })
hl.animation({ leaf = "fadeIn", enabled = true, speed = 2.0, bezier = "snappy" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 1.4, bezier = "fastOut" })
hl.animation({ leaf = "fadeSwitch", enabled = true, speed = 1.8, bezier = "soft" })
hl.animation({ leaf = "fadeShadow", enabled = true, speed = 1.8, bezier = "soft" })
hl.animation({ leaf = "fadeDim", enabled = true, speed = 1.8, bezier = "soft" })

-- Layers: crisp fade for bars, notifications, and OSDs
hl.animation({ leaf = "layers", enabled = true, speed = 2.0, bezier = "snappy" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 1.8, bezier = "snappy", style = "fade" })
hl.animation({ leaf = "layersOut", enabled = true, speed = 1.2, bezier = "fastOut", style = "fade" })
hl.animation({ leaf = "fadeLayersIn", enabled = true, speed = 1.8, bezier = "snappy" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 1.2, bezier = "fastOut" })

-- Workspaces: smooth vertical slide matching the glide curve
hl.animation({ leaf = "workspaces", enabled = true, speed = 2.8, bezier = "glide", style = "slidevert" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 2.6, bezier = "snappy", style = "slidevert" })
