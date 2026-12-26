-- Extra autostart processes.
-- o.launch_on_start("my-service")
-- Aeri abre no scratchpad, sem mostrar (ver aeri.lua).
hl.on("hyprland.start", require("hypr.aeri").start)
