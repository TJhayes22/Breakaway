--!strict
-- PackArt (client only): the foil packs, one look per pack (Packs ids), drawn from parts and
-- frames: nothing is uploaded. The top strip is its own part, so it can be torn off.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packs = require(ReplicatedStorage.Packs)
local PreviewSkater = require(script.Parent:WaitForChild("PreviewSkater"))

local PackArt = {}
PackArt.Size = Vector3.new(2.6, 3.9, 0.34) -- with both strips

local PPS = 100
local W, H = 246, 330 -- px of the printed face
local STRIP = 0.3
local RGB = Color3.fromRGB
local WHITE = Color3.new(1, 1, 1)

export type Pack = {
	model: Model, -- its pivot is the middle
	strip: BasePart, -- the top one
	step: (number) -> (), -- every frame, with a running time
}

-- ---------------------------------------------------------------- drawing
local function frame(parent: Instance, x: number, y: number, w: number, h: number, color: Color3, turn: number?): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromOffset(x, y)
	f.Size = UDim2.fromOffset(w, h)
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Rotation = turn or 0
	f.Parent = parent
	return f
end
local function round(f: GuiObject, share: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(share, 0)
	c.Parent = f
end
local function gradient(f: GuiObject, turn: number, points: { { any } }): UIGradient
	local keys = {}
	for _, p in points do
		table.insert(keys, ColorSequenceKeypoint.new(p[1], p[2]))
	end
	local g = Instance.new("UIGradient")
	g.Rotation = turn
	g.Color = ColorSequence.new(keys)
	g.Parent = f
	return g
end
-- Sharp slanted bands over the whole face: { {where it ends 0..1, color}, ... }.
local function bands(gui: Instance, turn: number, list: { { any } }): Frame
	local f = frame(gui, W / 2, H / 2, W, H, WHITE)
	local points, from = {}, 0
	for i, b in list do
		table.insert(points, { from, b[2] })
		table.insert(points, { b[1], b[2] })
		from = b[1] + (if i < #list then 0.002 else 0)
	end
	gradient(f, turn, points)
	return f
end
local function words(parent: Instance, text: string, size: number, x: number, y: number, color: Color3, font: Enum.Font?, edge: Color3?, turn: number?): TextLabel
	local l = Instance.new("TextLabel")
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Position = UDim2.fromOffset(x, y)
	l.Size = UDim2.fromOffset(W, size + 8)
	l.BackgroundTransparency = 1
	l.Font = font or Enum.Font.GothamBlack
	l.TextSize = size
	l.TextColor3 = color
	l.Text = text
	l.Rotation = turn or 0
	if edge then
		local s = Instance.new("UIStroke")
		s.Color = edge
		s.Thickness = math.max(2, size * 0.07)
		s.Parent = l
	end
	l.Parent = parent
	return l
end
-- Two crossed sticks and a puck.
local function sticks(gui: Instance, x: number, y: number, size: number, shaft: Color3, blade: Color3, puck: Color3?)
	for _, side in { -1, 1 } do
		local turn = side * 32
		local a = math.rad(turn)
		local along = Vector2.new(-math.sin(a), math.cos(a)) -- down the shaft
		local heel = Vector2.new(x, y) + along * size * 0.5
		frame(gui, x, y, size * 0.065, size, shaft, turn)
		local toe = heel + Vector2.new(-side * size * 0.1, -size * 0.01)
		round(frame(gui, toe.X, toe.Y, size * 0.27, size * 0.085, blade, side * -8), 0.4)
	end
	if puck then
		round(frame(gui, x, y + size * 0.47, size * 0.27, size * 0.12, puck), 0.5)
	end
end

-- ---------------------------------------------------------------- the looks
type Look = { foil: Color3, strip: Color3, draw: (gui: Instance) -> ((number) -> ())? }

-- The light sliding over the foil.
local function sheen(gui: Instance, color: Color3, strength: number, every: number): (number) -> ()
	local f = frame(gui, W / 2, H / 2, W, H, color)
	f.ZIndex = 20
	local g = gradient(f, 25, { { 0, WHITE }, { 1, WHITE } })
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.4, 1), NumberSequenceKeypoint.new(0.5, 1 - strength),
		NumberSequenceKeypoint.new(0.56, 1), NumberSequenceKeypoint.new(0.6, 1 - strength * 0.6), NumberSequenceKeypoint.new(0.63, 1), NumberSequenceKeypoint.new(1, 1),
	})
	return function(t)
		g.Offset = Vector2.new(((t / every) % 1) * 3 - 1.5, 0)
	end
end

local LOOKS: { [string]: Look } = {
	-- The very first one: red, white and blue, with a "No. 1".
	First = {
		foil = RGB(236, 240, 246), strip = RGB(196, 30, 48),
		draw = function(gui)
			bands(gui, 62, { { 0.3, RGB(24, 70, 170) }, { 0.35, WHITE }, { 0.62, RGB(238, 242, 248) }, { 0.67, WHITE }, { 1, RGB(200, 30, 50) } })
			words(gui, "FACEOFF HOCKEY", 22, W / 2, 26, WHITE, nil, RGB(16, 40, 100))
			local badge = frame(gui, W / 2, 132, 132, 132, RGB(250, 196, 60))
			round(badge, 0.5)
			local inner = frame(gui, W / 2, 132, 114, 114, RGB(24, 60, 150))
			round(inner, 0.5)
			words(gui, "No.1", 44, W / 2, 132, WHITE)
			words(gui, "MY FIRST", 24, W / 2, 226, RGB(24, 60, 150), nil, WHITE)
			words(gui, "ROOKIE", 48, W / 2, 262, WHITE, nil, RGB(160, 20, 40))
			words(gui, "PACK", 22, W / 2, 304, WHITE, nil, RGB(160, 20, 40))
			return sheen(gui, WHITE, 0.45, 3.4)
		end,
	},
	-- Fresh ice: steel blue with the red line and a puck at full speed.
	Rookie = {
		foil = RGB(120, 150, 186), strip = RGB(58, 84, 120),
		draw = function(gui)
			gradient(frame(gui, W / 2, H / 2, W, H, WHITE), 90, { { 0, RGB(74, 108, 152) }, { 0.5, RGB(178, 206, 230) }, { 1, RGB(92, 126, 168) } })
			frame(gui, W / 2, 148, W, 20, RGB(206, 36, 48))
			for i, y in { 112, 130, 166, 184 } do
				local line = frame(gui, 50 + i * 6, y, 76, 5, WHITE)
				round(line, 0.5)
				line.BackgroundTransparency = 0.25
			end
			round(frame(gui, 146, 156, 116, 74, RGB(10, 12, 16)), 0.5)
			round(frame(gui, 146, 140, 116, 70, RGB(46, 50, 60)), 0.5)
			round(frame(gui, 146, 139, 92, 52, RGB(30, 33, 40)), 0.5)
			words(gui, "FACEOFF HOCKEY", 22, W / 2, 30, WHITE, nil, RGB(32, 54, 88))
			words(gui, "ROOKIE", 52, W / 2, 248, WHITE, nil, RGB(32, 54, 88))
			words(gui, "PACK", 24, W / 2, 292, WHITE, nil, RGB(32, 54, 88))
			return sheen(gui, WHITE, 0.35, 4)
		end,
	},
	-- The pond at dusk, pines and all.
	Regular = {
		foil = RGB(24, 96, 104), strip = RGB(14, 60, 70),
		draw = function(gui)
			gradient(frame(gui, W / 2, H / 2, W, H, WHITE), 90, { { 0, RGB(30, 50, 110) }, { 0.34, RGB(226, 110, 96) }, { 0.56, RGB(255, 198, 116) }, { 0.561, RGB(120, 200, 214) }, { 1, RGB(18, 92, 112) } })
			round(frame(gui, W / 2, 156, 64, 64, RGB(255, 236, 170)), 0.5)
			frame(gui, W / 2, 191, W, 14, RGB(236, 246, 250)) -- the snowy bank
			for i, x in { 14, 44, 70, 178, 206, 234 } do
				local tall = 40 + (i * 17) % 26
				for tier = 0, 2 do
					words(gui, "▲", tall * (0.95 - tier * 0.22), x, 178 - tall * 0.36 * tier, RGB(14, 60 + tier * 14, 58))
				end
			end
			for i = 0, 3 do -- the sun on the ice
				local w = frame(gui, W / 2, 208 + i * 9, 70 - i * 13, 4, RGB(255, 226, 160))
				round(w, 0.5)
				w.BackgroundTransparency = 0.25
			end
			words(gui, "FACEOFF HOCKEY", 18, W / 2, 24, WHITE)
			words(gui, "PUDDLE", 50, W / 2, 62, WHITE, Enum.Font.Bangers, RGB(24, 40, 90))
			words(gui, "CREEK", 60, W / 2, 262, WHITE, Enum.Font.Bangers, RGB(12, 60, 76))
			words(gui, "PACK", 22, W / 2, 304, WHITE, nil, RGB(12, 60, 76))
			return sheen(gui, WHITE, 0.4, 3.6)
		end,
	},
	-- Carbon black with a red slash.
	Pro = {
		foil = RGB(22, 23, 28), strip = RGB(190, 24, 40),
		draw = function(gui)
			local weave = {}
			for i = 1, 9 do
				table.insert(weave, { i / 9, if i % 2 == 0 then RGB(34, 36, 43) else RGB(20, 21, 26) })
			end
			bands(gui, 45, weave)
			local slash = bands(gui, 118, { { 0.4, RGB(210, 24, 44) }, { 0.425, WHITE }, { 0.56, RGB(210, 24, 44) }, { 1, RGB(210, 24, 44) } })
			local cut = slash:FindFirstChildOfClass("UIGradient") :: UIGradient
			cut.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.399, 1), NumberSequenceKeypoint.new(0.4, 0),
				NumberSequenceKeypoint.new(0.56, 0), NumberSequenceKeypoint.new(0.561, 1), NumberSequenceKeypoint.new(1, 1),
			})
			sticks(gui, W / 2, 138, 150, RGB(214, 220, 230), WHITE, RGB(8, 8, 10))
			words(gui, "FACEOFF HOCKEY", 22, W / 2, 28, RGB(214, 220, 230))
			words(gui, "PRO", 84, W / 2, 258, WHITE, nil, RGB(8, 8, 10))
			words(gui, "PACK", 22, W / 2, 308, RGB(214, 220, 230))
			return sheen(gui, RGB(255, 170, 180), 0.35, 3)
		end,
	},
	-- A page off the calendar, on morning orange.
	Daily = {
		foil = RGB(244, 132, 44), strip = RGB(190, 78, 20),
		draw = function(gui)
			gradient(frame(gui, W / 2, H / 2, W, H, WHITE), 90, { { 0, RGB(255, 178, 74) }, { 0.55, RGB(246, 122, 48) }, { 1, RGB(204, 70, 40) } })
			round(frame(gui, W / 2 + 4, 140, 142, 142, RGB(150, 56, 20)), 0.08)
			round(frame(gui, W / 2, 135, 142, 142, WHITE), 0.08)
			round(frame(gui, W / 2, 82, 142, 36, RGB(206, 36, 48)), 0.3)
			for _, x in { -42, 42 } do -- the rings
				round(frame(gui, W / 2 + x, 64, 10, 28, RGB(70, 76, 90)), 0.5)
			end
			round(frame(gui, W / 2, 160, 86, 52, RGB(10, 12, 16)), 0.5)
			round(frame(gui, W / 2, 148, 86, 48, RGB(46, 50, 60)), 0.5)
			round(frame(gui, W / 2, 147, 66, 34, RGB(30, 33, 40)), 0.5)
			words(gui, "FACEOFF HOCKEY", 22, W / 2, 26, WHITE, nil, RGB(140, 50, 16))
			words(gui, "DAILY", 62, W / 2, 252, WHITE, nil, RGB(140, 50, 16))
			words(gui, "PACK", 24, W / 2, 300, WHITE, nil, RGB(140, 50, 16))
			return sheen(gui, WHITE, 0.4, 3.6)
		end,
	},
	-- Four weeks in a row: the gold one in royal purple.
	Gold4 = {
		foil = RGB(112, 52, 176), strip = RGB(226, 162, 40),
		draw = function(gui)
			gradient(frame(gui, W / 2, H / 2, W, H, WHITE), 60, { { 0, RGB(48, 16, 92) }, { 0.3, RGB(138, 66, 214) }, { 0.5, RGB(90, 36, 154) }, { 0.7, RGB(168, 98, 240) }, { 1, RGB(44, 14, 84) } })
			local rays: { Frame } = {}
			for i = 1, 8 do
				local ray = frame(gui, W / 2, 142, 10, 200, RGB(255, 214, 96), i * 22.5)
				ray.BackgroundTransparency = 0.4
				table.insert(rays, ray)
			end
			round(frame(gui, W / 2, 142, 122, 122, RGB(255, 208, 84)), 0.5)
			round(frame(gui, W / 2, 142, 106, 106, RGB(70, 26, 124)), 0.5)
			words(gui, "★", 92, W / 2, 138, RGB(255, 214, 96), nil, RGB(120, 66, 4))
			words(gui, "FACEOFF HOCKEY", 22, W / 2, 26, RGB(255, 224, 140))
			words(gui, "EPIC GOLD", 42, W / 2, 262, RGB(255, 214, 96), nil, RGB(40, 12, 76))
			words(gui, "PACK", 22, W / 2, 304, RGB(255, 224, 140))
			local shine = sheen(gui, WHITE, 0.6, 2.2)
			return function(t)
				shine(t)
				for i, ray in rays do
					ray.Rotation = i * 22.5 - t * 18
				end
			end
		end,
	},
	-- Solid gold, with rays turning behind the star.
	Gold = {
		foil = RGB(236, 172, 44), strip = RGB(176, 112, 12),
		draw = function(gui)
			gradient(frame(gui, W / 2, H / 2, W, H, WHITE), 60, { { 0, RGB(156, 94, 8) }, { 0.25, RGB(255, 214, 96) }, { 0.45, RGB(232, 164, 30) }, { 0.62, RGB(255, 238, 168) }, { 0.8, RGB(226, 152, 24) }, { 1, RGB(140, 82, 6) } })
			local rays: { Frame } = {}
			for i = 1, 8 do
				local ray = frame(gui, W / 2, 142, 10, 196, RGB(255, 246, 200), i * 22.5)
				ray.BackgroundTransparency = 0.45
				table.insert(rays, ray)
			end
			round(frame(gui, W / 2, 142, 116, 116, RGB(120, 66, 4)), 0.5)
			round(frame(gui, W / 2, 142, 104, 104, RGB(255, 208, 84)), 0.5)
			words(gui, "★", 92, W / 2, 138, WHITE, nil, RGB(150, 88, 8))
			words(gui, "FACEOFF HOCKEY", 22, W / 2, 26, RGB(96, 52, 2))
			words(gui, "GOLD", 70, W / 2, 262, WHITE, nil, RGB(120, 66, 4))
			words(gui, "PACK", 22, W / 2, 308, RGB(96, 52, 2))
			local shine = sheen(gui, WHITE, 0.75, 2.2)
			return function(t)
				shine(t)
				for i, ray in rays do
					ray.Rotation = i * 22.5 + t * 14
				end
			end
		end,
	},
}
for _, pack in Packs.List do
	assert(LOOKS[pack.id], "no look for pack " .. pack.id)
end

PackArt.Colors = {} :: { [string]: Color3 } -- for buttons
for id, look in LOOKS do
	PackArt.Colors[id] = if id == "First" then RGB(200, 30, 50) else look.foil
end

-- The pack flat, for menus: PackArt.Size x 100 px, times `scale`. Returns its step, as Pack.step.
function PackArt.picture(parent: Instance, id: string, x: number, y: number, scale: number): (number) -> ()
	local look = LOOKS[id]
	local w, h, strip = PackArt.Size.X * PPS, PackArt.Size.Y * PPS, STRIP * PPS
	local holder = Instance.new("CanvasGroup") -- it also cuts off turned pieces that stick out
	holder.Name = "Pack"
	holder.Position = UDim2.fromOffset(x, y)
	holder.Size = UDim2.fromOffset(w, h)
	holder.BackgroundColor3 = look.foil
	holder.BorderSizePixel = 0
	local s = Instance.new("UIScale")
	s.Scale = scale
	s.Parent = holder
	local face = Instance.new("CanvasGroup")
	face.Position = UDim2.fromOffset((w - W) / 2, (h - H) / 2)
	face.Size = UDim2.fromOffset(W, H)
	face.BackgroundColor3 = look.foil
	face.BorderSizePixel = 0
	face.Parent = holder
	local step = look.draw(face)
	for _, at in { strip / 2, h - strip / 2 } do
		frame(holder, w / 2, at, w, strip, look.strip)
		for r = 0, 12 do
			frame(holder, 5 + (w - 10) * r / 12, at, 7, strip, look.strip:Lerp(WHITE, 0.18))
		end
	end
	holder.Parent = parent
	return step or function() end
end

function PackArt.build(id: string): Pack
	local look = LOOKS[id] or LOOKS.Rookie
	local model = Instance.new("Model")
	model.Name = "Pack"
	local size = PackArt.Size
	local inner = size.Y - 2 * STRIP
	PreviewSkater.still(model, "Body", Vector3.new(size.X, inner, 0.18), CFrame.identity, look.foil)
	local face = PreviewSkater.still(model, "Face", Vector3.new(W / PPS, H / PPS, size.Z), CFrame.identity, look.foil) -- puffed up
	local strips = {}
	for i, side in { 1, -1 } do
		local at = CFrame.new(0, side * (inner / 2 + STRIP / 2), 0)
		local strip = PreviewSkater.still(model, if i == 1 then "Strip" else "Bottom", Vector3.new(size.X, STRIP, 0.07), at, look.strip)
		for r = 0, 12 do -- the pressed ridges
			PreviewSkater.still(strip, "Ridge", Vector3.new(0.07, STRIP, 0.11), at * CFrame.new((r / 12 - 0.5) * (size.X - 0.1), 0, 0), look.strip:Lerp(WHITE, 0.18))
		end
		strips[i] = strip
	end
	local step: ((number) -> ())? = nil
	local steps = {}
	for _, side in { Enum.NormalId.Back, Enum.NormalId.Front } do -- Back is +Z, toward the camera
		local gui = Instance.new("SurfaceGui")
		gui.Face = side
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = PPS
		gui.LightInfluence = 0.25
		gui.ClipsDescendants = true
		gui.Parent = face
		step = look.draw(gui)
		if step then
			table.insert(steps, step)
		end
	end
	model.WorldPivot = CFrame.identity
	return {
		model = model,
		strip = strips[1],
		step = function(t)
			for _, s in steps do
				s(t)
			end
		end,
	}
end

return PackArt
