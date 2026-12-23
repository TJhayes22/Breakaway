--!strict
-- ControlsScreen (client only; "Controls" in Screens): every key in one place. Opens from the
-- lobby's CONTROLS button, or with H anywhere. On the ice it frees the mouse and stops your
-- skating while it's open (player attribute MenuOpen).

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Screens = require(script.Parent:WaitForChild("Screens"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local KEY = Enum.KeyCode.H
local player = Players.LocalPlayer

local COLUMNS = {
	{
		{ "SKATING" },
		{ "W  S", "Skate forward, back" },
		{ "A  D", "Turn" },
		{ "Shift", "Sprint (uses stamina)" },
		{ "Ctrl", "Carve: tighter turns" },
		{ "Space", "Jump (uses stamina)" },
		{ "C", "Hard stop" },
	},
	{
		{ "STICK" },
		{ "Mouse", "Move your stick" },
		{ "Scroll", "Tilt the blade, to lift the puck" },
		{ "VIEW" },
		{ "Left click", "Hold: watch the puck" },
		{ "Right click", "Hold: look around" },
		{ "OTHER" },
		{ "R", "Bring the puck to you (warm-up)" },
		{ "Tab", "Stats" },
		{ "L", "Back to the lobby" },
		{ "H", "This screen" },
	},
}
local W, H, COL = 800, 450, 376

local _, panel = Ui.screen("Controls", "CONTROLS", W, H, nil, function()
	if player:GetAttribute("OnIce") == true then
		player:SetAttribute("MenuOpen", true)
	end
end, function()
	player:SetAttribute("MenuOpen", false)
end)

for c, list in COLUMNS do
	local x, y = 24 + (c - 1) * COL, 62
	for _, line in list do
		if #line == 1 then
			Ui.text(panel, "Head", line[1], 14, x, y + 6, COL - 20, Ui.Home)
			y += 30
		else
			local key = Ui.box(panel, "Key", x, y, 92, 26, Ui.Mid, 6)
			local label = Ui.text(key, "Label", line[1], 14, 0, 3, 92, nil, Ui.Middle)
			label.Size = UDim2.fromOffset(92, 20)
			Ui.text(panel, "About", line[2], 15, x + 104, y + 2, COL - 116)
			y += 33
		end
	end
end
Ui.text(panel, "Tip", "There's no shoot button: swing your stick through the puck.", 15, 24, H - 100, COL - 30, Ui.Gray).TextWrapped = true
local tip = panel:FindFirstChild("Tip") :: TextLabel
tip.Size = UDim2.fromOffset(COL - 30, 44)

UserInputService.InputBegan:Connect(function(input, processed)
	if input.KeyCode == KEY and not processed and not UserInputService:GetFocusedTextBox() then
		if Screens.current() == "Controls" then
			Screens.close("Controls")
		elseif Screens.current() == "" then
			Screens.open("Controls")
		end
	end
end)

return nil
