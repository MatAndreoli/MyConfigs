-- Learn how to configure Hyprland: https://wiki.hypr.land/Configuring/Start/

-- Omarchy's bootstrap keeps path setup out of this user config.
dofile((os.getenv("OMARCHY_PATH") or "/usr/share/omarchy") .. "/default/hypr/bootstrap.lua")

-- Disable all Omarchy default bindings. Add your own in hypr/bindings.lua.
-- omarchy_default_bindings = false
--
-- Or disable only bindings for Omarchy's preinstalled apps/web apps while
-- keeping core window-manager bindings:
-- omarchy_preinstalled_bindings = false

-- Load Omarchy defaults.
require("default.hypr.omarchy")

-- Put your personal overrides in these files. They're loaded after Omarchy's
-- defaults so package updates can improve the defaults without rewriting your
-- ~/.config/hypr files.
require("hypr.monitors")
require("hypr.input")
require("hypr.bindings")
require("hypr.looknfeel")
require("hypr.autostart")

-- Load settings written by OmaControl (omacontrol:managed).
-- It belongs above the toggles below: those turn the laptop
-- display off with a monitor rule, and a rule of ours read
-- afterwards would replace it and put the display back on.
require("hypr.omacontrol")

-- Toggle config flags dynamically.
require("default.hypr.toggles")

-- Add any other personal Hyprland configuration below.
-- o.window("qemu", { workspace = "5" })
o.window({ class = "^org\\.omarchy\\.cliamp$" }, { workspace = "special:scratchpad silent" })

-- Migaku (extensão do Brave): criador de cards sempre flutuante.
o.window("^brave-lkhiljgmbeecmljiogckofcalncmfnfo-.*$", { float = true, center = true })

-- Anki: janelas secundárias (Browse, Preview, configurações...) flutuantes;
-- a principal ("<perfil> - Anki") continua encaixada.
o.window("^anki$", { float = true, center = true })
o.window({ class = "^anki$", title = "^.* - Anki$" }, { tile = true })

require("hypr.omacast")

-- Ajuste do Glassy windows: o modo glassy deixa as janelas com 75% de opacidade.
-- Aqui subimos para 90% (menos transparente). O "override" é necessário porque
-- as opacidades de várias regras se multiplicam por padrão; sem ele a regra
-- glassy continuaria valendo por baixo. Valores = janela ativa / inativa.
-- Só se aplica quando o modo glassy está ativo, para não interferir em
-- Transparent/Opaque.
local paths = require("default.hypr.paths")
local glassy = io.open(paths.state_home .. "/omarchy/toggles/hypr/window-glassy.lua", "r")
if glassy then
	glassy:close()
	o.window(".*", { opacity = ".87 override 0.90 override" })
end
