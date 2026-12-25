--!strict
-- Kit (client only): the building blocks of the white, blue and red menus (docs/UI_PLAN.md):
-- colors, fonts, cut and slanted shapes, buttons, windows and glowing text.
--
-- Roblox can't cut a frame's corner, so a shape is a few plain frames plus two triangles (a
-- square with a gradient that is see-through on one side of the diagonal). No images needed.
-- Everything with a shape is colored through its own BackgroundColor3, like any frame.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local MenuSounds = require(script.Parent:WaitForChild("MenuSounds"))
local Screens = require(script.Parent:WaitForChild("Screens"))

local Kit = {}

local RGB = Color3.fromRGB
Kit.Blue = RGB(18, 56, 176) -- the main button, and Home
Kit.Red = RGB(184, 15, 42) -- Away, and things that want your attention; nothing else
Kit.Ink = RGB(11, 18, 36)
Kit.White = Color3.new(1, 1, 1)
Kit.Ice = RGB(234, 241, 251) -- quiet buttons on white
Kit.Line = RGB(195, 210, 234)
Kit.Gray = RGB(81, 96, 125) -- small text on white
Kit.Pale = RGB(195, 210, 234) -- small text on blue and ink
Kit.Green = RGB(20, 130, 66) -- done, on white
Kit.GlowBlue = RGB(40, 96, 255) -- light needs a brighter blue and red than paint does
Kit.GlowRed = RGB(240, 28, 58)

local TITLE = Font.new("rbxasset://fonts/families/Michroma.json")
local BODY = Font.new("rbxasset://fonts/families/TitilliumWeb.json", Enum.FontWeight.SemiBold)
Kit.TitleFont, Kit.BodyFont = TITLE, BODY
Kit.Left, Kit.Right, Kit.Middle = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right, Enum.TextXAlignment.Center

-- A bright color (a rarity's), dark enough to read as text on white.
function Kit.onWhite(color: Color3): Color3
	local h, s, v = color:ToHSV()
	return Color3.fromHSV(h, math.min(1, s * 1.15), v * 0.68)
end

---------------------------------------------------------------------------------------------
-- Shapes

local function piece(parent: Instance, pos: UDim2, size: UDim2): Frame
	local f = Instance.new("Frame")
	f.Position = pos
	f.Size = size
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

-- Half of a w x h box: the lower right half, or the upper left one.
local function triangle(parent: Instance, pos: UDim2, w: number, h: number, upperLeft: boolean): Frame
	local f = piece(parent, pos, UDim2.fromOffset(w, h))
	local a, b = if upperLeft then 0 else 1, if upperLeft then 1 else 0
	local g = Instance.new("UIGradient")
	g.Rotation = math.deg(math.atan2(w, h))
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, a),
		NumberSequenceKeypoint.new(0.495, a),
		NumberSequenceKeypoint.new(0.505, b),
		NumberSequenceKeypoint.new(1, b),
	})
	g.Parent = f
	return f
end

export type Shape = { cut: number?, slant: number?, edge: Color3?, edgeSize: number? }

-- Fills `holder` behind its contents: `cut` takes off the top left and bottom right corners,
-- `slant` leans both ends. Returns the pieces.
local function fill(holder: GuiObject, h: number, shape: Shape, grow: number): { Frame }
	local back = piece(holder, UDim2.fromOffset(-grow, -grow), UDim2.new(1, grow * 2, 1, grow * 2))
	back.Name = if grow > 0 then "Edge" else "Shape"
	back.BackgroundTransparency = 1
	back.ZIndex = if grow > 0 then -2 else -1
	local tall = h + grow * 2
	if shape.slant then
		local n = shape.slant
		return {
			triangle(back, UDim2.new(), n, tall, false),
			triangle(back, UDim2.new(1, -n, 0, 0), n, tall, true),
			piece(back, UDim2.fromOffset(n - 0.5, 0), UDim2.new(1, 1 - 2 * n, 1, 0)),
		}
	end
	local n = (shape.cut or 0) + grow * 0.6
	if n <= 0 then
		return { piece(back, UDim2.new(), UDim2.fromScale(1, 1)) }
	end
	-- The middle overlaps its neighbors a little, or a scaled window shows hairlines between them.
	return {
		triangle(back, UDim2.new(), n, n, false),
		triangle(back, UDim2.new(1, -n, 1, -n), n, n, true),
		piece(back, UDim2.fromOffset(n, 0), UDim2.new(1, -n, 0, n)),
		piece(back, UDim2.fromOffset(0, n - 0.5), UDim2.new(1, 0, 1, 1 - 2 * n)),
		piece(back, UDim2.new(0, 0, 1, -n), UDim2.new(1, -n, 0, n)),
	}
end

local function dress(holder: GuiObject, h: number, shape: Shape)
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	if shape.edge then
		for _, p in fill(holder, h, shape, shape.edgeSize or 2) do
			p.BackgroundColor3 = shape.edge
		end
	end
	local pieces = fill(holder, h, shape, 0)
	local ease = TweenInfo.new(0.12)
	local function paint(slowly: boolean?)
		local color = holder.BackgroundColor3
		if holder:IsA("GuiButton") and holder.Active then
			local light = 0.299 * color.R + 0.587 * color.G + 0.114 * color.B
			if holder.GuiState == Enum.GuiState.Hover then
				color = color:Lerp(if light > 0.6 then Kit.GlowBlue else Kit.White, 0.12)
			elseif holder.GuiState == Enum.GuiState.Press then
				color = color:Lerp(Kit.Ink, 0.2)
			end
		end
		for _, p in pieces do
			-- Always a tween: a plain change would lose to one still running.
			TweenService:Create(p, if slowly then ease else TweenInfo.new(0), { BackgroundColor3 = color }):Play()
			if not slowly then
				p.BackgroundColor3 = color
			end
		end
	end
	holder:GetPropertyChangedSignal("BackgroundColor3"):Connect(function()
		paint()
	end)
	if holder:IsA("GuiButton") then
		holder:GetPropertyChangedSignal("GuiState"):Connect(function()
			paint(true)
		end)
	end
	paint()
end

local function place(o: GuiObject, parent: Instance, name: string, x: number, y: number, w: number, h: number, color: Color3)
	o.Name = name
	o.Position = UDim2.fromOffset(x, y)
	o.Size = UDim2.fromOffset(w, h)
	o.BackgroundColor3 = color
	o.BorderSizePixel = 0
	o.Parent = parent
end

function Kit.plate(parent: Instance, name: string, x: number, y: number, w: number, h: number, color: Color3, shape: Shape?): Frame
	local f = Instance.new("Frame")
	place(f, parent, name, x, y, w, h, color)
	dress(f, h, shape or {})
	return f
end

-- An empty box to put things in.
function Kit.group(parent: Instance, name: string, x: number, y: number, w: number, h: number): Frame
	local f = Instance.new("Frame")
	place(f, parent, name, x, y, w, h, Kit.White)
	f.BackgroundTransparency = 1
	return f
end

-- A plain bar or line.
function Kit.bar(parent: Instance, name: string, x: number, y: number, w: number, h: number, color: Color3): Frame
	local f = Instance.new("Frame")
	place(f, parent, name, x, y, w, h, color)
	return f
end

-- A plain box, with round corners if asked.
function Kit.round(parent: Instance, px: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, px)
	c.Parent = parent
end
function Kit.box(parent: Instance, name: string, x: number, y: number, w: number, h: number, color: Color3, round: number?): Frame
	local f = Kit.bar(parent, name, x, y, w, h, color)
	if round then
		Kit.round(f, round)
	end
	return f
end

-- An outline around a plate or button of this shape, hidden until its Visible is set.
function Kit.ring(holder: GuiObject, h: number, shape: Shape, color: Color3, size: number): Frame
	local pieces = fill(holder, h, shape, size)
	for _, p in pieces do
		p.BackgroundColor3 = color
	end
	local ring = pieces[1].Parent :: Frame
	ring.Name = "Ring"
	ring.Visible = false
	return ring
end

-- Little slanted marks in a row.
function Kit.ticks(parent: Instance, x: number, y: number, n: number, h: number, color: Color3): { Frame }
	local out = {}
	for i = 1, n do
		out[i] = Kit.plate(parent, "Tick" .. i, x + (i - 1) * 10, y, 9, h, color, { slant = 4 })
	end
	return out
end

---------------------------------------------------------------------------------------------
-- Text and buttons

function Kit.text(parent: Instance, name: string, t: string, size: number, x: number, y: number, w: number, color: Color3?, align: Enum.TextXAlignment?): TextLabel
	local l = Instance.new("TextLabel")
	place(l, parent, name, x, y, w, size + 8, Kit.White)
	l.BackgroundTransparency = 1
	l.FontFace = BODY
	l.TextSize = size
	l.TextColor3 = color or Kit.Ink
	l.TextXAlignment = align or Kit.Left
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.Text = t
	return l
end

-- Michroma has one thin weight; a hair of outline in the same color makes it bold.
local function embolden(l: TextLabel)
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.Thickness = math.max(0.35, l.TextSize * 0.02)
	s.Color = l.TextColor3
	s.Parent = l
	l:GetPropertyChangedSignal("TextColor3"):Connect(function()
		s.Color = l.TextColor3
	end)
	l:GetPropertyChangedSignal("TextTransparency"):Connect(function()
		s.Transparency = l.TextTransparency
	end)
end

function Kit.title(parent: Instance, name: string, t: string, size: number, x: number, y: number, w: number, color: Color3?, align: Enum.TextXAlignment?): TextLabel
	local l = Kit.text(parent, name, t, size, x, y, w, color, align)
	l.FontFace = TITLE
	embolden(l)
	return l
end

-- A line that grows from the middle of a button's bottom edge while the mouse is over it.
local function underline(b: TextButton, w: number)
	local line = Kit.bar(b, "Underline", 0, 0, 0, 3, Kit.White)
	line.AnchorPoint = Vector2.new(0.5, 1)
	line.Position = UDim2.new(0.5, 0, 1, -5)
	b:GetPropertyChangedSignal("GuiState"):Connect(function()
		local over = b.Active and (b.GuiState == Enum.GuiState.Hover or b.GuiState == Enum.GuiState.Press)
		line.BackgroundColor3 = b.TextColor3
		TweenService:Create(line, TweenInfo.new(0.18, Enum.EasingStyle.Quad), { Size = UDim2.fromOffset(if over then w * 0.34 else 0, 3) }):Play()
	end)
end

function Kit.button(parent: Instance, name: string, t: string, size: number, x: number, y: number, w: number, h: number, color: Color3, shape: Shape, textColor: Color3?): TextButton
	local b = Instance.new("TextButton")
	place(b, parent, name, x, y, w, h, color)
	b.AutoButtonColor = false
	b.FontFace = TITLE
	b.TextSize = size
	b.TextColor3 = textColor or Kit.White
	b.Text = t
	b.TextTransparency = 1
	dress(b, h, shape)
	-- Roblox draws a button's children over its own text, so a label shows it instead. Set
	-- Text and TextColor3 on the button as usual.
	local l = Kit.title(b, "Label", t, size, 0, 0, w, b.TextColor3, Kit.Middle)
	l.Size = UDim2.fromScale(1, 1)
	MenuSounds.button(b)
	if h >= 34 and h <= 100 and t ~= "" then
		underline(b, w)
	end
	b:GetPropertyChangedSignal("Text"):Connect(function()
		l.Text = b.Text
	end)
	b:GetPropertyChangedSignal("TextColor3"):Connect(function()
		l.TextColor3 = b.TextColor3
	end)
	return b
end

-- Text centered in a label `w` wide that gets smaller when it's too long, on two lines if it's two
-- words. (TextScaled ignores a window's scale.)
function Kit.shrink(l: TextLabel, most: number, w: number)
	l.Position, l.Size = UDim2.fromOffset(3, 0), UDim2.new(1, -6, 1, 0)
	l.TextTruncate = Enum.TextTruncate.None
	local letter = if l.FontFace == TITLE then 0.82 else 0.56 -- a letter's width, of the size
	local function fitIn()
		local longest = 0
		for word in string.gmatch(l.Text, "%S+") do
			longest = math.max(longest, #word)
		end
		local size = (w - 8) / (#l.Text * letter)
		l.TextWrapped = size < 9 and longest < #l.Text
		if l.TextWrapped then
			size = (w - 8) / (longest * letter)
		end
		l.TextSize = math.clamp(math.floor(size), 6, most)
	end
	l:GetPropertyChangedSignal("Text"):Connect(fitIn)
	fitIn()
end

-- A keyboard key. Set the Text of its Label to change it.
function Kit.key(parent: Instance, key: string, x: number, y: number, w: number): Frame
	local cap = Kit.plate(parent, "Key", x, y, w, 28, Kit.Blue, { cut = 6 })
	Kit.shrink(Kit.title(cap, "Label", key, 13, 0, 0, w, Kit.White, Kit.Middle), 13, w)
	return cap
end

function Kit.input(parent: Instance, name: string, placeholder: string, x: number, y: number, w: number): TextBox
	local b = Instance.new("TextBox")
	place(b, parent, name, x, y, w, 40, Kit.Ice)
	b.FontFace = BODY
	b.TextSize = 20
	b.TextColor3 = Kit.Ink
	b.TextXAlignment = Kit.Left
	b.PlaceholderText = placeholder
	b.PlaceholderColor3 = Kit.Gray
	b.ClearTextOnFocus = false
	b.Text = ""
	local line = Instance.new("UIStroke")
	line.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	line.Color = Kit.Line
	line.Thickness = 2
	line.Parent = b
	b.Focused:Connect(function()
		line.Color = Kit.Blue
	end)
	b.FocusLost:Connect(function()
		line.Color = Kit.Line
	end)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = b
	return b
end

---------------------------------------------------------------------------------------------
-- Little pictures

-- A small padlock.
function Kit.lock(parent: Instance, x: number, y: number, size: number, color: Color3): Frame
	local f = Kit.group(parent, "Lock", x, y, size, size)
	local bow = Kit.box(f, "Bow", size * 0.27, size * 0.1, size * 0.46, size * 0.7, color, size)
	bow.BackgroundTransparency = 1
	local line = Instance.new("UIStroke")
	line.Color = color
	line.Thickness = math.max(1, size * 0.13)
	line.Parent = bow
	Kit.box(f, "Body", size * 0.1, size * 0.45, size * 0.8, size * 0.55, color, 2)
	return f
end

-- The biscuit (docs/PROGRESSION_PLAN.md §2), drawn from circles: a crimped edge, the disc and a B.
function Kit.biscuit(parent: Instance, x: number, y: number, size: number): Frame
	local f = Kit.group(parent, "Biscuit", x, y, size, size)
	local function disc(cx: number, cy: number, d: number, color: Color3, z: number)
		local c = piece(f, UDim2.fromScale(cx, cy), UDim2.fromScale(d, d))
		c.AnchorPoint = Vector2.new(0.5, 0.5)
		c.BackgroundColor3 = color
		c.ZIndex = z
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(0.5, 0)
		round.Parent = c
	end
	for i = 1, 14 do
		local a = i / 14 * 2 * math.pi
		disc(0.5 + 0.41 * math.cos(a), 0.5 + 0.41 * math.sin(a), 0.19, RGB(205, 130, 45), 1)
	end
	disc(0.5, 0.5, 0.84, RGB(240, 180, 85), 2)
	local b = Kit.text(f, "B", "B", math.round(size * 0.56), 0, 0, size, RGB(140, 75, 20), Kit.Middle)
	b.Font = Enum.Font.GothamBlack
	b.Size = UDim2.fromScale(1, 1)
	b.ZIndex = 3
	return f
end

---------------------------------------------------------------------------------------------
-- Glowing text: white letters with colored light around them and nothing behind.

export type Glow = { frame: Frame, set: (text: string, color: Color3) -> (), fade: (hidden: number, dim: number?) -> () }
local HALO = { { 0.34, 0.92 }, { 0.25, 0.88 }, { 0.16, 0.8 }, { 0.08, 0.5 } } -- how wide (of the text size), how see-through

function Kit.glow(parent: Instance, name: string, size: number): Glow
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundTransparency = 1
	f.Size = UDim2.new(1, 0, 0, size + 10)
	f.Parent = parent
	local labels: { TextLabel } = {}
	local strokes: { { stroke: UIStroke, clear: number, halo: boolean } } = {}
	local function layer(width: number, clear: number, halo: boolean)
		local l = Instance.new("TextLabel")
		l.Name = if halo then "Halo" else "Text"
		l.Size = UDim2.fromScale(1, 1)
		l.BackgroundTransparency = 1
		l.FontFace = TITLE
		l.TextSize = size
		l.TextColor3 = Kit.White
		l.TextTransparency = if halo then 1 else 0
		l.Text = ""
		l.Parent = f
		local s = Instance.new("UIStroke")
		s.Thickness = width
		s.Transparency = clear
		s.Color = Kit.White
		s.Parent = l
		table.insert(labels, l)
		table.insert(strokes, { stroke = s, clear = clear, halo = halo })
	end
	for _, ring in HALO do
		layer(ring[1] * size, ring[2], true)
	end
	layer(size * 0.03, 0, false)
	return {
		frame = f,
		set = function(text: string, color: Color3)
			for _, l in labels do
				l.Text = text
			end
			for _, s in strokes do
				if s.halo then
					s.stroke.Color = color
				end
			end
		end,
		-- hidden: 0 = all there, 1 = gone. dim: the same for the light alone.
		fade = function(hidden: number, dim: number?)
			for _, s in strokes do
				local gone = if s.halo then math.max(hidden, dim or 0) else hidden
				s.stroke.Transparency = s.clear + (1 - s.clear) * gone
			end
			labels[#labels].TextTransparency = hidden
		end,
	}
end

---------------------------------------------------------------------------------------------
-- Fitting the screen

-- Designed at 1440 x 810: scales with the screen between `least` and `most`.
function Kit.fit(o: GuiObject, least: number, most: number): UIScale
	local scale = Instance.new("UIScale")
	scale.Parent = o
	local camera: Camera? = nil
	local changed: RBXScriptConnection? = nil
	local function update()
		if camera then
			local view = camera.ViewportSize
			scale.Scale = math.clamp(math.min(view.X / 1440, view.Y / 810), least, most)
		end
	end
	local function watch()
		if changed then
			changed:Disconnect()
		end
		camera = Workspace.CurrentCamera
		if camera then
			changed = camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
		end
		update()
	end
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watch)
	watch()
	return scale
end

function Kit.screenGui(name: string, order: number): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling -- the shapes sit behind their holders
	gui.DisplayOrder = order
	return gui
end

-- A titled white window with a close button on its own ScreenGui, registered in Screens as
-- `name`. It shrinks to fit small screens. `whileOpen` runs right away and then every 0.2 s
-- while open. It slides in from the right.
local SLIDE, SLIDE_TIME, SHADE = 110, 0.28, 0.5
function Kit.window(name: string, title: string, w: number, h: number, whileOpen: (() -> ())?, onShow: (() -> ())?, onHide: (() -> ())?): (ScreenGui, Frame)
	local gui = Kit.screenGui(name .. "Screen", 18)
	gui.Enabled = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local shade = Instance.new("Frame")
	shade.Name = "Shade"
	shade.Size = UDim2.fromScale(1, 1)
	shade.BackgroundColor3 = Kit.Ink
	shade.BackgroundTransparency = SHADE
	shade.BorderSizePixel = 0
	shade.Parent = gui
	local panel = Kit.plate(gui, "Panel", 0, 0, w, h, Kit.White, { cut = 26, edge = Kit.Blue, edgeSize = 3 })
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.52)
	panel.Active = true
	local fit = Instance.new("UIScale")
	fit.Parent = panel
	local head = Kit.title(panel, "Title", title, 30, 32, 24, w - 120)
	head.Size = UDim2.fromOffset(0, 40)
	head.AutomaticSize = Enum.AutomaticSize.X
	head.TextTruncate = Enum.TextTruncate.None
	Kit.ticks(head, 0, 13, 5, 14, Kit.Blue)
	for i, tick in head:GetChildren() do
		if tick:IsA("Frame") then
			tick.Position += UDim2.new(1, 18, 0, 0)
		end
	end
	local close = Kit.button(panel, "Close", "X", 16, w - 72, 24, 44, 44, Kit.Ice, { cut = 9 }, Kit.Ink)
	close.Activated:Connect(function()
		Screens.close(name)
	end)
	local home: UDim2? = nil -- while sliding: where to
	Screens.register(name, function()
		if onShow then
			onShow()
		end
		local to = home or panel.Position
		home = to
		panel.Position = to + UDim2.fromOffset(SLIDE, 0)
		shade.BackgroundTransparency = 1
		gui.Enabled = true
		MenuSounds.play("Open")
		TweenService:Create(shade, TweenInfo.new(SLIDE_TIME), { BackgroundTransparency = SHADE }):Play()
		local slide = TweenService:Create(panel, TweenInfo.new(SLIDE_TIME, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = to })
		slide.Completed:Once(function(result)
			if result == Enum.PlaybackState.Completed then
				home = nil
			end
		end)
		slide:Play()
		task.spawn(function()
			local round = 0
			while gui.Enabled do
				round += 1
				local view = gui.AbsoluteSize
				if round == 1 and Workspace.CurrentCamera then -- a screen that was off doesn't know its size yet
					view = Workspace.CurrentCamera.ViewportSize
				end
				local spare = math.clamp(view.Y * 0.13, 36, 110) -- phones need every bit of height
				fit.Scale = math.clamp(math.min((view.X - 30) / w, (view.Y - spare) / h, view.X / 1440 * 1.15), 0.4, 1.3)
				if whileOpen then
					whileOpen()
				end
				task.wait(if round == 1 then 0 else 0.2)
			end
		end)
	end, function()
		gui.Enabled = false
		MenuSounds.play("Close")
		if onHide then
			onHide()
		end
	end)
	return gui, panel
end

return Kit
