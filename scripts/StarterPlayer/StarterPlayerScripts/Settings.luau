--!strict
-- Settings (client only): the player's settings and keys (SettingsList). Everything that uses one asks
-- here; the Settings screen changes them. Saved ones arrive in the StringValue Settings in the player.
-- The skating keys are put into the player's InputBindings.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local SettingsList = require(ReplicatedStorage.SettingsList)

local SAVE_AFTER = 1.5 -- s without another change

local player = Players.LocalPlayer
local controls = player:WaitForChild("Inputs"):WaitForChild("Controls")

local Settings = {}
local changed = Instance.new("BindableEvent")
Settings.Changed = changed.Event

local now = SettingsList.read(nil)

-- Which InputBinding property each skating key goes in.
local BINDINGS = {
	Forward = { "Move", "Up" },
	Back = { "Move", "Down" },
	Left = { "Move", "Left" },
	Right = { "Move", "Right" },
	Sprint = { "Sprint", "KeyCode" },
	Carve = { "Carve", "KeyCode" },
	Jump = { "Jump", "KeyCode" },
	Stop = { "HardStop", "KeyCode" },
	Puck = { "ResetPuck", "KeyCode" },
}
local function apply()
	for id, at in BINDINGS do
		local binding = controls:WaitForChild(at[1]):WaitForChild("InputBinding") :: any
		local key = (Enum.KeyCode :: any)[now.keys[id]]
		if binding[at[2]] ~= key then
			binding[at[2]] = key
		end
	end
	changed:Fire()
end

function Settings.get(id: string): number
	return now.numbers[id]
end
function Settings.key(id: string): string
	return now.keys[id]
end

-- How a key is called on screen. Letters follow the player's keyboard layout.
local CALLED = {
	MouseLeftButton = "Left click", MouseRightButton = "Right click", MouseMiddleButton = "Middle click",
	LeftShift = "Shift", RightShift = "R Shift", LeftControl = "Ctrl", RightControl = "R Ctrl", LeftAlt = "Alt", RightAlt = "R Alt",
	Return = "Enter", Backquote = "`", CapsLock = "Caps", PageUp = "Pg Up", PageDown = "Pg Dn", KeypadEnter = "Num Enter",
}
function Settings.label(id: string): string
	local key = now.keys[id]
	if CALLED[key] then
		return CALLED[key]
	end
	local text = UserInputService:GetStringForKeyCode((Enum.KeyCode :: any)[key])
	return if #text == 1 and string.match(text, "%g") then string.upper(text) else (string.gsub(key, "^Keypad", "Num "))
end
-- "{Stop} to stop" with the player's key in it.
function Settings.fill(text: string): string
	return (string.gsub(text, "{(%a+)}", function(id)
		return Settings.label(id)
	end))
end

local BUTTONS = { MouseLeftButton = Enum.UserInputType.MouseButton1, MouseRightButton = Enum.UserInputType.MouseButton2, MouseMiddleButton = Enum.UserInputType.MouseButton3 }
-- The name of the key or mouse button of an input, or nil.
function Settings.named(input: InputObject): string?
	for name, button in BUTTONS do
		if input.UserInputType == button then
			return name
		end
	end
	return if input.UserInputType == Enum.UserInputType.Keyboard then input.KeyCode.Name else nil
end
function Settings.matches(input: InputObject, id: string): boolean
	return Settings.named(input) == now.keys[id]
end
function Settings.isDown(id: string): boolean
	local key = now.keys[id]
	if BUTTONS[key] then
		return UserInputService:IsMouseButtonPressed(BUTTONS[key])
	end
	return UserInputService:IsKeyDown((Enum.KeyCode :: any)[key]) and not UserInputService:GetFocusedTextBox()
end

---------------------------------------------------------------------------------------------
-- Changing them

local touched = false -- changed here: what arrives later is older
local unsaved = false
local changes = 0
function Settings.save()
	if unsaved then
		unsaved = false;
		(ReplicatedStorage:WaitForChild("SaveSettings") :: RemoteEvent):FireServer(SettingsList.write(now))
	end
end
local function change()
	touched = true
	unsaved = true
	changes += 1
	local this = changes
	apply()
	task.delay(SAVE_AFTER, function()
		if this == changes then
			Settings.save()
		end
	end)
end

function Settings.set(id: string, value: number)
	if now.numbers[id] ~= value then
		now.numbers[id] = value
		change()
	end
end

-- Gives an action a key. If another one had it, they trade: returns that one's id.
function Settings.bind(id: string, key: string): string?
	if now.keys[id] == key or not SettingsList.canUse(key) then
		return nil
	end
	local other: string? = nil
	for each, its in now.keys do
		if its == key then
			other = each
		end
	end
	if other then
		now.keys[other] = now.keys[id]
	end
	now.keys[id] = key
	change()
	return other
end

function Settings.reset()
	now = SettingsList.read(nil)
	change()
end

apply()
task.spawn(function()
	local saved = player:WaitForChild("Settings", math.huge) :: StringValue
	local function arrived()
		if not touched then
			now = SettingsList.read(saved.Value)
			apply()
		end
	end
	saved.Changed:Connect(arrived)
	arrived()
end)

return Settings
