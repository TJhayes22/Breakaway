--!strict
-- Ui (client only): the small building blocks the menu screens share, so they look the same.

local Players = game:GetService("Players")

local Screens = require(script.Parent:WaitForChild("Screens"))

local Ui = {}

Ui.Dark = Color3.fromRGB(22, 26, 34)
Ui.Mid = Color3.fromRGB(52, 59, 73)
Ui.Low = Color3.fromRGB(33, 38, 49)
Ui.Gray = Color3.fromRGB(150, 160, 175)
Ui.Go = Color3.fromRGB(38, 120, 235)
Ui.White = Color3.new(1, 1, 1)
Ui.Home = Color3.fromRGB(120, 170, 255) -- team colors, light enough to read on dark
Ui.Away = Color3.fromRGB(255, 120, 110)
Ui.Left, Ui.Right, Ui.Middle = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right, Enum.TextXAlignment.Center

function Ui.corner(parent: Instance, px: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, px)
	c.Parent = parent
end

function Ui.box(parent: Instance, name: string, x: number, y: number, w: number, h: number, color: Color3, round: number?): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Position = UDim2.fromOffset(x, y)
	f.Size = UDim2.fromOffset(w, h)
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Parent = parent
	if round then
		Ui.corner(f, round)
	end
	return f
end

function Ui.text(parent: Instance, name: string, t: string, size: number, x: number, y: number, w: number, color: Color3?, align: Enum.TextXAlignment?): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.Position = UDim2.fromOffset(x, y)
	l.Size = UDim2.fromOffset(w, size + 6)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextSize = size
	l.TextColor3 = color or Ui.White
	l.TextXAlignment = align or Ui.Left
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.Text = t
	l.Parent = parent
	return l
end

function Ui.button(parent: Instance, name: string, t: string, size: number, x: number, y: number, w: number, h: number, color: Color3): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, h)
	b.BackgroundColor3 = color
	b.BorderSizePixel = 0
	b.Font = Enum.Font.GothamBlack
	b.TextSize = size
	b.TextColor3 = Ui.White
	b.Text = t
	b.Parent = parent
	Ui.corner(b, 8)
	return b
end

-- A small padlock.
function Ui.lock(parent: Instance, x: number, y: number, size: number, color: Color3): Frame
	local f = Ui.box(parent, "Lock", x, y, size, size, Ui.White)
	f.BackgroundTransparency = 1
	local bow = Ui.box(f, "Bow", size * 0.27, size * 0.1, size * 0.46, size * 0.7, color, size)
	bow.BackgroundTransparency = 1
	local line = Instance.new("UIStroke")
	line.Color = color
	line.Thickness = math.max(1, size * 0.13)
	line.Parent = bow
	Ui.box(f, "Body", size * 0.1, size * 0.45, size * 0.8, size * 0.55, color, 2)
	return f
end

-- The biscuit (docs/PROGRESSION_PLAN.md §2), drawn from circles: a crimped edge, the disc and a B.
function Ui.biscuit(parent: Instance, x: number, y: number, size: number): Frame
	local f = Ui.box(parent, "Biscuit", x, y, size, size, Ui.White)
	f.BackgroundTransparency = 1
	local function disc(cx: number, cy: number, d: number, color: Color3, z: number): Frame
		local c = Instance.new("Frame")
		c.AnchorPoint = Vector2.new(0.5, 0.5)
		c.Position = UDim2.fromScale(cx, cy)
		c.Size = UDim2.fromScale(d, d)
		c.BackgroundColor3 = color
		c.BorderSizePixel = 0
		c.ZIndex = z
		c.Parent = f
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(0.5, 0)
		round.Parent = c
		return c
	end
	for i = 1, 14 do
		local a = i / 14 * 2 * math.pi
		disc(0.5 + 0.41 * math.cos(a), 0.5 + 0.41 * math.sin(a), 0.19, Color3.fromRGB(205, 130, 45), 1)
	end
	disc(0.5, 0.5, 0.84, Color3.fromRGB(240, 180, 85), 2)
	local b = Instance.new("TextLabel")
	b.AnchorPoint = Vector2.new(0.5, 0.5)
	b.Position = UDim2.fromScale(0.5, 0.5)
	b.Size = UDim2.fromScale(1, 1)
	b.BackgroundTransparency = 1
	b.Font = Enum.Font.GothamBlack
	b.TextSize = math.round(size * 0.56)
	b.TextColor3 = Color3.fromRGB(140, 75, 20)
	b.Text = "B"
	b.ZIndex = 3
	b.Parent = f
	return f
end

function Ui.input(parent: Instance, name: string, placeholder: string, x: number, y: number, w: number): TextBox
	local b = Instance.new("TextBox")
	b.Name = name
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, 40)
	b.BackgroundColor3 = Ui.Mid
	b.BorderSizePixel = 0
	b.Font = Enum.Font.GothamBold
	b.TextSize = 20
	b.TextColor3 = Ui.White
	b.TextXAlignment = Ui.Left
	b.PlaceholderText = placeholder
	b.PlaceholderColor3 = Ui.Gray
	b.ClearTextOnFocus = false
	b.Text = ""
	b.Parent = parent
	Ui.corner(b, 6)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = b
	return b
end

-- A titled panel with a close button on its own ScreenGui, registered in Screens as `name`.
-- It shrinks to fit small screens. `whileOpen` runs right away and then every 0.2 s while open.
function Ui.screen(name: string, title: string, w: number, h: number, whileOpen: (() -> ())?, onShow: (() -> ())?, onHide: (() -> ())?): (ScreenGui, Frame)
	local gui = Instance.new("ScreenGui")
	gui.Name = name .. "Screen"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Enabled = false
	gui.DisplayOrder = 18
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local panel = Ui.box(gui, "Panel", 0, 0, w, h, Ui.Dark, 12)
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.52)
	panel.BackgroundTransparency = 0.05
	panel.Active = true
	local fit = Instance.new("UIScale")
	fit.Parent = panel
	Ui.text(panel, "Title", title, 24, 24, 16, w - 100)
	local close = Ui.button(panel, "Close", "X", 18, w - 56, 14, 36, 36, Ui.Mid)
	close.Activated:Connect(function()
		Screens.close(name)
	end)
	Screens.register(name, function()
		if onShow then
			onShow()
		end
		gui.Enabled = true
		task.spawn(function()
			while gui.Enabled do
				local view = gui.AbsoluteSize
				fit.Scale = math.clamp(math.min(view.X / (w + 30), view.Y / (h + 130)), 0.4, 1)
				if whileOpen then
					whileOpen()
				end
				task.wait(0.2)
			end
		end)
	end, function()
		gui.Enabled = false
		if onHide then
			onHide()
		end
	end)
	return gui, panel
end

return Ui
