--!strict
-- TravelScreen (client only): covers the screen while you're moved to another server, and shows a
-- short note if that failed. Both texts come from the server (ServerScriptService.Travel): the
-- player attributes Travel and TravelNote.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Ui = require(script.Parent:WaitForChild("Ui"))

local player = Players.LocalPlayer

local gui = Instance.new("ScreenGui")
gui.Name = "TravelScreen"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 30
gui.Parent = player:WaitForChild("PlayerGui")

local cover = Instance.new("CanvasGroup")
cover.Name = "Cover"
cover.Size = UDim2.fromScale(1, 1)
cover.BackgroundColor3 = Color3.fromRGB(12, 15, 21)
cover.BorderSizePixel = 0
cover.GroupTransparency = 1
cover.Visible = false
cover.Parent = gui
local text = Ui.text(cover, "Text", "", 28, 0, 0, 0, nil, Ui.Middle)
text.AnchorPoint = Vector2.new(0.5, 0.5)
text.Position = UDim2.fromScale(0.5, 0.5)
text.Size = UDim2.new(1, -40, 0, 40)

local note = Ui.text(gui, "Note", "", 18, 0, 0, 0, nil, Ui.Middle)
note.AnchorPoint = Vector2.new(0.5, 0)
note.Position = UDim2.new(0.5, 0, 0, 76)
note.Size = UDim2.fromOffset(460, 40)
note.BackgroundColor3 = Ui.Dark
note.BackgroundTransparency = 0.1
note.Visible = false
Ui.corner(note, 8)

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
	note.Text = if typeof(why) == "string" then why else ""
end
player:GetAttributeChangedSignal("Travel"):Connect(refresh)
player:GetAttributeChangedSignal("TravelNote"):Connect(refresh)
refresh()
