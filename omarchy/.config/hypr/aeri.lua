-- Aeri (YouTube Music): abre normal ou no scratchpad, conforme quem chama.
-- A regra fica desligada e só é ligada para a próxima janela aberta no scratchpad.
-- Cada reload do Hyprland recria o estado Lua, e um deles pode ocorrer no boot antes
-- de a janela abrir; por isso a ação pendente fica num arquivo da sessão.
local CLASS = "ytm-rs"
local COMMAND = "ytm-rs"
local SCRATCHPAD = "special:scratchpad"

local M = {}

local function pending_path()
	local runtime = os.getenv("XDG_RUNTIME_DIR")
	local instance = os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
	if runtime and instance then
		return runtime .. "/hypr/" .. instance .. "/aeri-pending"
	end
end

local function load_pending()
	local path = pending_path()
	local file = path and io.open(path, "r")
	if file then
		local action = file:read("l")
		file:close()
		return action
	end
end

-- O que fazer com a próxima janela: "normal", "scratchpad" (mostrar),
-- "start" (scratchpad, sem mostrar) ou nil.
local pending = load_pending()

local rule = hl.window_rule({
	match = { class = "^" .. CLASS .. "$" },
	workspace = SCRATCHPAD .. " silent",
})

local function set_pending(action)
	pending = action
	rule:set_enabled(action == "scratchpad" or action == "start")
	local path = pending_path()
	if not path then
		return
	end
	if action then
		local file = io.open(path, "w")
		if file then
			file:write(action, "\n")
			file:close()
		end
	else
		os.remove(path)
	end
end
rule:set_enabled(pending == "scratchpad" or pending == "start")

local function find()
	for _, window in ipairs(hl.get_windows()) do
		if window.class == CLASS and window.mapped then
			return window
		end
	end
end

local function in_scratchpad(window)
	return window.workspace ~= nil and window.workspace.name == SCRATCHPAD
end

local function move(window, workspace)
	hl.dispatch(hl.dsp.window.move({ workspace = workspace, follow = false, window = "address:" .. window.address }))
end

local function focus(window)
	hl.dispatch(hl.dsp.focus({ window = "address:" .. window.address }))
end

local function bring_here(window)
	if in_scratchpad(window) then
		local workspace = hl.get_active_workspace()
		if workspace then
			move(window, tostring(workspace.id))
		end
	end
	focus(window)
end

hl.on("window.open", function(window)
	if not window or window.class ~= CLASS then
		return
	end
	local action = pending
	set_pending(nil)
	if action == "normal" then
		-- Com o scratchpad visível, o Hyprland abriria a janela dentro dele.
		bring_here(window)
	elseif action == "scratchpad" then
		focus(window)
	end
end)

-- Abre (ou traz) no workspace atual.
function M.open()
	local window = find()
	if window then
		bring_here(window)
	else
		set_pending("normal")
		hl.exec_cmd(o.launch(COMMAND))
	end
end

-- Abre (ou leva) no scratchpad e o mostra.
function M.open_in_scratchpad()
	local window = find()
	if not window then
		set_pending("scratchpad")
		hl.exec_cmd(o.launch(COMMAND))
		return
	end
	if not in_scratchpad(window) then
		move(window, SCRATCHPAD)
	end
	focus(window)
end

-- Início da sessão: scratchpad, sem mostrar.
function M.start()
	set_pending("start")
	hl.exec_cmd(o.launch(COMMAND))
end

return M
