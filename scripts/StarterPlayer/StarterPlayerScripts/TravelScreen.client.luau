--!strict
-- TravelScreen (client only): covers the screen while you're moved to another server, and shows a
-- short note if that failed. Both texts come from the server (ServerScriptService.Travel): the
-- player attributes Travel and TravelNote.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Kit = require(script.Parent:WaitForChild("Kit"))

local player = Players.LocalPlayer

local gui = Kit.screenGui("TravelScreen", 30)
gui.Parent = player:WaitForChild("PlayerGui")

local cover = Instance.new("CanvasGroup")
cover.Name = "Cover"
cover.Size = UDim2.fromScale(1, 1)
cover.BackgroundColor3 = Kit.Ink
cover.BorderSizePixel = 0
cover.GroupTransparency = 1
cover.Visible = false
cover.Parent = gui
local text = Kit.title(cover, "Text", "", 26, 0, 0, 0, Kit.White, Kit.Middle)
text.AnchorPoint = Vector2.new(0.5, 0.5)
text.Position = UDim2.fromScale(0.5, 0.5)
text.Size = UDim2.new(1, -40, 0, 40)

for i, color in { Kit.GlowBlue, Kit.GlowRed } do -- under the text
	for _, tick in Kit.ticks(cover, 0, 0, 5, 14, color) do
		tick.Position = UDim2.new(0.5, tick.Position.X.Offset + (i - 2) * 56 + 2, 0.5, 34)
	end
end

local note = Kit.plate(gui, "Note", 0, 0, 560, 46, Kit.White, { cut = 12, edge = Kit.Red })
note.AnchorPoint = Vector2.new(0.5, 0)
note.Position = UDim2.new(0.5, 0, 0, 76)
note.Visible = false
Kit.fit(note, 0.62, 1.15)
local noteText = Kit.text(note, "Text", "", 19, 16, 9, 528, nil, Kit.Middle)

local function refresh()
	local going = player:GetAttribute("Travel")
	if typeof(going) == "string" then
		text.Text = going
		cover.Visible = true
		TweenService:Create(cover, TweenInfo.new(0.2), { GroupTransparency = 0 }):Play()
	elseif cover.Visible then
		local out = TweenService:Create(cover, TweenInfo.new(0.35), { GroupTransparency = 1 })
		out.Completed:Once(function()
			cover.Visible = player:GetAttribute("Travel") ~= nil
		end)
		out:Play()
	end
	local why = player:GetAttribute("TravelNote")
	note.Visible = typeof(why) == "string"
	noteText.Text = if typeof(why) == "string" then why else ""
end
player:GetAttributeChangedSignal("Travel"):Connect(refresh)
player:GetAttributeChangedSignal("TravelNote"):Connect(refresh)
refresh()
