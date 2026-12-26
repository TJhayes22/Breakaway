--!strict
-- ControlsScreen (client only; "Controls" in Screens): every key in one place. Opens from the
-- round button at the top (TopIcons), or with H anywhere. On the ice it frees the mouse and stops your
-- skating while it's open (player attribute MenuOpen).

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Screens = require(script.Parent:WaitForChild("Screens"))
local Kit = require(script.Parent:WaitForChild("Kit"))
local Settings = require(script.Parent:WaitForChild("Settings"))
local TouchControls = require(script.Parent:WaitForChild("TouchControls"))

local player = Players.LocalPlayer

-- "{Stop}": the player's key for it (SettingsList).
local COLUMNS = {
	{
		{ "SKATING" },
		{ "{Forward}  {Back}", "Skate forward, back" },
		{ "{Left}  {Right}", "Turn" },
		{ "{Sprint}", "Sprint (uses stamina)" },
		{ "{Carve}", "Carve: tighter turns" },
		{ "{Jump}", "Jump (uses stamina)" },
		{ "{Stop}", "Hard stop" },
	},
	{
		{ "STICK" },
		{ "Mouse", "Move your stick" },
		{ "Scroll", "Tilt the blade, to lift the puck" },
		{ "VIEW" },
		{ "{Watch}", "Hold: watch the puck" },
		{ "{Look}", "Hold: look around" },
		{ "OTHER" },
		{ "{Puck}", "Bring the puck to you (warm-up)" },
		{ "{List}", "Players and score" },
		{ "{Mouse}", "Mouse on or off" },
		{ "{Lobby}", "Back to the lobby" },
		{ "{Controls}", "This screen" },
	},
}
-- The same for touch screens (TouchControls).
local TOUCH_COLUMNS = {
	{
		{ "SKATING" },
		{ "LEFT THUMB", "Skate and turn" },
		{ "PAST EDGE", "Sprint (uses stamina)" },
		{ "CARVE", "Hold: tighter turns" },
		{ "STOP", "Hold: hard stop" },
		{ "JUMP", "Jump (uses stamina)" },
	},
	{
		{ "STICK" },
		{ "RIGHT THUMB", "Drag: move your stick" },
		{ "LIFT", "Slide: tilt the blade, to lift the puck" },
		{ "2 TAPS", "On the slider: blade flat again" },
		{ "OTHER" },
		{ "WATCH", "Keep looking at the puck, on or off" },
		{ "PUCK", "Bring the puck to you (warm-up)" },
		{ "LOBBY", "Back to the lobby" },
	},
}
local W, H, COL = 900, 512, 424

local _, panel = Kit.window("Controls", "CONTROLS", W, H, nil, function()
	if player:GetAttribute("OnIce") == true then
		player:SetAttribute("MenuOpen", true)
	end
end, function()
	player:SetAttribute("MenuOpen", false)
end)

local names: { [TextLabel]: string } = {}
local function write(columns: { { { string } } }): Frame
	local lines = Kit.group(panel, "Lines", 0, 0, W, H)
	for c, list in columns do
		local x, y = 32 + (c - 1) * COL, 82
		for _, line in list do
			if #line == 1 then
				Kit.title(lines, "Head", line[1], 13, x, y + 4, COL - 20, Kit.Blue)
				y += 30
			else
				local key = Kit.plate(lines, "Key", x, y, 108, 28, Kit.Ice, { cut = 7 })
				local label = Kit.text(key, "Label", "", 17, 0, 1, 108, nil, Kit.Middle)
				Kit.shrink(label, 17, 108)
				names[label] = line[1]
				Kit.text(lines, "About", line[2], 18, x + 122, y, COL - 134)
				y += 34
			end
		end
	end
	return lines
end
local keyLines, touchLines = write(COLUMNS), write(TOUCH_COLUMNS)
local tip = Kit.text(panel, "Tip", "There's no shoot button: swing your stick through the puck.", 18, 32, 350, COL - 50, Kit.Gray)
tip.Size = UDim2.fromOffset(COL - 50, 76)
tip.TextWrapped = true

local function nameKeys()
	for label, text in names do
		label.Text = Settings.fill(text)
	end
end
Settings.Changed:Connect(nameKeys)
nameKeys()
local changeKeys = Kit.button(panel, "Change", "CHANGE KEYS", 14, 32, H - 84, 240, 48, Kit.Blue, { cut = 12 })
changeKeys.Activated:Connect(function()
	Screens.open("Settings")
end)
local function device()
	local touch = TouchControls.usingTouch()
	keyLines.Visible, touchLines.Visible = not touch, touch
	changeKeys.Text = if touch then "STICK SPEED" else "CHANGE KEYS"
	tip.Text = if touch
		then "There's no shoot button: flick your stick through the puck. CARVE and STOP stay held while you drag on from them."
		else "There's no shoot button: swing your stick through the puck."
end
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(device)
device()

UserInputService.InputBegan:Connect(function(input, processed)
	if Settings.matches(input, "Controls") and not processed and not UserInputService:GetFocusedTextBox() then
		if Screens.current() == "Controls" then
			Screens.close("Controls")
		elseif Screens.current() == "" then
			Screens.open("Controls")
		end
	end
end)

return nil
