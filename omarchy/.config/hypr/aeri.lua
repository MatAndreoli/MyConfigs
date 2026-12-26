-- Aeri (YouTube Music): abre normal ou no scratchpad, conforme quem chama.
-- A regra fica desligada e só é ligada para a próxima janela aberta no scratchpad.
local CLASS = "ytm-rs"
local COMMAND = "ytm-rs"
local SCRATCHPAD = "special:scratchpad"

local M = {}
-- O que fazer com a próxima janela: "normal", "scratchpad" (mostrar) ou nil.
local pending = nil

local rule = hl.window_rule({
	match = { class = "^" .. CLASS .. "$" },
	workspace = SCRATCHPAD .. " silent",
})
rule:set_enabled(false)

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
	pending = nil
	rule:set_enabled(false)
	if action == "normal" then
		-- Com o scratchpad visível, o Hyprland abriria a janela dentro dele.
		bring_here(window)
	elseif action == "scratchpad" then
		focus(window)
	end
end)

-- Abre (ou traz) no workspace atual.
function M.open()
	rule:set_enabled(false)
	local window = find()
	if window then
		bring_here(window)
	else
		pending = "normal"
		hl.exec_cmd(o.launch(COMMAND))
	end
end

-- Abre (ou leva) no scratchpad e o mostra.
function M.open_in_scratchpad()
	local window = find()
	if not window then
		pending = "scratchpad"
		rule:set_enabled(true)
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
	pending = nil
	rule:set_enabled(true)
	hl.exec_cmd(o.launch(COMMAND))
end

return M
