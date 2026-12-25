--!native
-- PlayerCard (client only): a player's hockey card (docs/COSMETICS_PLAN.md §4): their skater with
-- their own stick, name, number, level and this match's goals and assists. GoalCard shows the
-- scorer's; the Customize screen previews yours.
--
-- Which card is the skater's "Card" attribute (CardCosmetics). The pictures on the designed
-- cards are painted here once, a little every frame; without the image API a card keeps its
-- plain colors.

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardCosmetics = require(ReplicatedStorage.CardCosmetics)
local Config = require(ReplicatedStorage.Config)
local Kit = require(script.Parent:WaitForChild("Kit"))

local PlayerCard = {}

local W, H = 240, 336
PlayerCard.Width, PlayerCard.Height = W, H
local WIN = { x = 18, y = 40, w = 204, h = 196 } -- the portrait's window
local STICK_LENGTH = Config.Stick.Reach.StickLength
local RGB = Color3.fromRGB
local V = Vector3.new
local floor, clamp, sin, abs, noise, sqrt = math.floor, math.clamp, math.sin, math.abs, math.noise, math.sqrt

export type Info = {
	name: string,
	number: string,
	team: string, -- a Config.Look.Kits key
	position: string, -- "" = none
	level: number?, -- nil = not shown (bots)
	goals: number,
	assists: number,
}

-- ---------------------------------------------------------------- painting
local BUDGET = 0.003 -- s a frame
local function step(a: number, b: number, x: number): number
	local t = clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end
local function fbm(x: number, y: number, z: number): number -- about 0 .. 1
	return 0.5 + 0.6 * noise(x, y, z) + 0.3 * noise(x * 2.03, y * 2.03, z + 5) + 0.15 * noise(x * 4.1, y * 4.1, z + 9)
end
local function hash(x: number, y: number): number
	local h = sin(x * 127.1 + y * 311.7) * 43758.5453
	return h - floor(h)
end
-- Cells scattered over a plane: distance to the nearest cell's border, and its number.
local function cells(x: number, y: number): (number, number)
	local ix, iy = floor(x), floor(y)
	local near, second = 9, 9
	local nx, ny, sx, sy, id = 0, 0, 0, 0, 0
	for i = ix - 1, ix + 1 do
		for j = iy - 1, iy + 1 do
			local px, py = i + 0.1 + 0.8 * hash(i, j) - x, j + 0.1 + 0.8 * hash(i + 57, j + 13) - y
			local d = px * px + py * py
			if d < near then
				second, sx, sy = near, nx, ny
				near, nx, ny, id = d, px, py, hash(i + 5, j + 91)
			elseif d < second then
				second, sx, sy = d, px, py
			end
		end
	end
	local dx, dy = sx - nx, sy - ny
	return ((nx + sx) * dx + (ny + sy) * dy) / 2 / math.max(1e-4, sqrt(dx * dx + dy * dy)), id
end
-- How far inside a rounded card edge a point is (px).
local function inside(x: number, y: number, round: number): number
	local dx, dy = abs(x - W / 2) - (W / 2 - round), abs(y - H / 2) - (H / 2 - round)
	return round - (sqrt(math.max(dx, 0) ^ 2 + math.max(dy, 0) ^ 2) + math.min(math.max(dx, dy), 0))
end
-- How far inside the church window's pointed arch a point is (px).
local ARCH = 92 -- the arch's height
local function inArch(x: number, y: number): number
	local cx, half = W / 2, WIN.w / 2
	local flat = math.min(half - abs(x - cx), WIN.y + WIN.h - y)
	local spring = WIN.y - 14 + ARCH
	if y >= spring then
		return flat
	end
	local r = (half * half + ARCH * ARCH) / (2 * half) -- each side is part of a circle
	return math.min(flat, r - sqrt((abs(x - cx) + r - half) ^ 2 + (y - spring) ^ 2))
end

type Painter = (number, number) -> (Vector3, number) -- card pixel -> color (0-255), alpha (0-1)
local GLASS = { V(24, 62, 150), V(36, 104, 190), V(150, 24, 44), V(214, 146, 32), V(28, 118, 84), V(96, 40, 130), V(20, 40, 104), V(190, 72, 30) }
local LEAD = V(18, 18, 22)

local PAINTERS: { [string]: Painter } = {
	-- '74 Rookie: old cardboard, with worn edges, a crease and the gum's stain.
	paper = function(x, y)
		local edge = inside(x, y, 15) + 3 * (fbm(x * 0.09, y * 0.09, 3) - 0.5)
		local c = V(236, 220, 184):Lerp(V(214, 188, 142), step(0.35, 0.8, fbm(x * 0.018, y * 0.018, 1)))
		c *= 0.96 + 0.08 * noise(x * 0.7, y * 0.7, 4)
		c = c:Lerp(V(190, 158, 112), 0.55 * step(12, 0, edge))
		c = c:Lerp(V(250, 243, 226), 0.8 * step(2.6, 0.4, edge)) -- bare board where it's worn
		local gx, gy = (x - 168) * 0.96 + (y - 262) * 0.27, (y - 262) * 0.96 - (x - 168) * 0.27
		local gum = math.max(abs(gx) - 40, abs(gy) - 24) + 5 * (fbm(x * 0.05, y * 0.05, 8) - 0.5)
		c = c:Lerp(V(176, 112, 88), 0.34 * step(1.5, -1.5, gum) + 0.3 * step(3, 0, abs(gum)))
		local fold = x + y * 0.8 - 62 + 5 * noise(y * 0.04, 2, 2)
		if fold < 40 then
			c = c:Lerp(V(252, 246, 232), 0.7 * step(1.3, 0.2, abs(fold))) * (1 - 0.12 * step(6, 0, abs(fold - 3)))
		end
		return c, step(-0.5, 0.8, edge)
	end,
	-- The same wear over the picture.
	wear = function(x, y)
		local dust = step(0.62, 0.85, fbm(x * 0.05, y * 0.05, 14))
		local scratch = step(0.93, 1, hash(floor(x * 0.5), floor(y * 0.5)))
		return V(246, 226, 186), 0.10 + 0.22 * dust + 0.35 * scratch * step(0.5, 0.7, fbm(x * 0.03, y * 0.03, 21))
	end,
	-- Stained Glass: small panes round the window, rays of pale glass in it.
	glass = function(x, y)
		local edge, arch = inside(x, y, 12), inArch(x, y)
		local grain = 0.82 + 0.36 * fbm(x * 0.06, y * 0.06, 6)
		local c
		if arch > 0 then
			local dx, dy = x - W / 2, y - 112
			local ray = (math.atan2(dy, dx) / (2 * math.pi) + 0.5) * 16
			local far = sqrt(dx * dx + dy * dy)
			local ring = far - 58
			local between = math.min(ray % 1, 1 - ray % 1) * 2 * math.pi * far / 16
			local pane = hash(floor(ray), if ring > 0 then 3 else 8)
			c = (if ring > 0 then V(70, 140, 210):Lerp(V(130, 196, 236), pane) else V(250, 206, 104):Lerp(V(255, 236, 170), pane)) * grain
			c = c:Lerp(LEAD, step(2.2, 1.0, math.min(abs(ring), if far > 12 then between else 9)))
		else
			local border, id = cells(x / 27 + 0.3, y / 27)
			c = GLASS[1 + floor(id * 7.99)] * (grain * (0.85 + 0.5 * step(0, 0.5, border)))
			c = c:Lerp(LEAD, step(0.075, 0.035, border))
		end
		c = c:Lerp(LEAD, math.max(step(4.4, 3.2, abs(arch)), step(6.5, 5, edge)))
		return c, step(-0.5, 0.8, edge)
	end,
	-- The lead over the picture, so the player is made of glass too.
	leading = function(x, y)
		local border, id = cells(x / 62 + 3.4, y / 62 + 1.2)
		local line = step(0.030, 0.012, border)
		return GLASS[1 + floor(id * 7.99)]:Lerp(LEAD, line), if inArch(x, y) < 3 then 0 else math.max(0.12, line * 0.9)
	end,
	-- Holo Foil: small mirrors that each catch the light a little differently.
	facets = function(x, y)
		local border, id = cells(x / 15, y / 15)
		return V(255, 255, 255), (0.02 + 0.34 * id * id + 0.3 * step(0.05, 0, border)) * step(-0.5, 0.8, inside(x, y, 12))
	end,
}

local images: { [string]: Content | "working" | "failed" } = {}
local function image(name: string): Content? -- yields the first time
	if images[name] == nil then
		images[name] = "working"
		local ok, result = pcall(function()
			assert(not workspace:GetAttribute("DevNoLiveLook"), "DevNoLiveLook")
			local paint = PAINTERS[name]
			local pixels = buffer.create(W * H * 4)
			local untilTime = 0
			for y = 0, H - 1 do
				if os.clock() > untilTime then
					task.wait()
					untilTime = os.clock() + BUDGET
				end
				for x = 0, W - 1 do
					local c, a = paint(x + 0.5, y + 0.5)
					buffer.writeu32(pixels, (y * W + x) * 4, floor(clamp(c.X, 0, 255)) + floor(clamp(c.Y, 0, 255)) * 256 + floor(clamp(c.Z, 0, 255)) * 65536 + floor(clamp(a, 0, 1) * 255) * 16777216)
				end
			end
			local img = AssetService:CreateEditableImage({ Size = Vector2.new(W, H) })
			img:WritePixelsBuffer(Vector2.zero, img.Size, pixels)
			return Content.fromObject(img)
		end)
		if not ok then
			warn("[PlayerCard] plain colors for " .. name .. ": " .. tostring(result))
		end
		images[name] = if ok then result else "failed"
	end
	while images[name] == "working" do
		task.wait()
	end
	local found = images[name]
	return if found == "failed" then nil else found :: Content
end

-- ---------------------------------------------------------------- styles
type Style = {
	stock: Color3?, -- nil = the team's color
	window: { Color3 }?, -- behind the player, top to bottom; nil = see the card
	font: Enum.Font?, -- nil = the menus' font, heavy
	ink: Color3, -- the top line and the stats
	band: Color3?, -- behind the name; nil = the team's color
	nameInk: Color3,
	top: string?, -- instead of the position
	tint: Color3?, -- the picture's
	pictures: { string }, -- PAINTERS it needs
}
local HEAVY = Font.new("rbxasset://fonts/families/TitilliumWeb.json", Enum.FontWeight.Heavy)
local STYLES: { [string]: Style } = {
	classic = { ink = RGB(255, 255, 255), window = { RGB(214, 228, 242), RGB(150, 172, 198) }, band = Kit.Ink, nameInk = RGB(255, 255, 255), pictures = {} },
	rookie_74 = { stock = RGB(230, 212, 172), font = Enum.Font.DenkOne, ink = RGB(96, 58, 34), window = { RGB(238, 178, 84), RGB(204, 98, 44) }, band = RGB(126, 62, 32), nameInk = RGB(252, 236, 200), top = "PUDDLE CREEK '74", tint = RGB(255, 226, 184), pictures = { "paper", "wear" } },
	stained_glass = { stock = RGB(30, 60, 130), font = Enum.Font.Fondamento, ink = RGB(255, 232, 170), band = RGB(18, 18, 22), nameInk = RGB(255, 222, 130), pictures = { "glass", "leading" } },
	holo_foil = { stock = RGB(186, 196, 214), font = Enum.Font.Michroma, ink = RGB(22, 24, 40), band = RGB(16, 18, 32), nameInk = RGB(255, 255, 255), pictures = { "facets" } },
}

-- Paints a card's pictures ahead of time.
function PlayerCard.prepare(id: any)
	for _, name in STYLES[CardCosmetics.get(id).id].pictures do
		task.spawn(image, name)
	end
end

local function rainbow(shift: number, light: number): ColorSequence
	local keys = {}
	for i = 0, 10 do
		keys[i + 1] = ColorSequenceKeypoint.new(i / 10, Color3.fromHSV((i / 5 + shift) % 1, 1 - light, 1))
	end
	return ColorSequence.new(keys)
end

-- ---------------------------------------------------------------- the player
local function copyOf(part: BasePart): BasePart
	local c = part:Clone()
	c.LocalTransparencyModifier = 0
	c.Anchored = true
	for _, d in c:GetDescendants() do
		if d:IsA("LuaSourceContainer") or d:IsA("BillboardGui") or d:IsA("SurfaceGui") or d:IsA("JointInstance") or d:IsA("WeldConstraint") then
			d:Destroy()
		end
	end
	return c
end

-- Stands the skater (as SkaterLooks and StickVisuals draw them now) in the window, facing us.
local HEEL, BUTT_AT = V(0.9, -1.75, -1.55), V(-1.65, 1.35, -1.05) -- the stick, across the body
local function pose(view: ViewportFrame, skater: Model)
	view:ClearAllChildren()
	local camera = Instance.new("Camera")
	camera.FieldOfView = 31
	camera.CFrame = CFrame.lookAt(V(-3.0, 1.3, -10.2), V(0, 0.15, 0))
	camera.Parent = view
	view.CurrentCamera = camera
	local world = Instance.new("WorldModel")
	world.Parent = view
	local looks, sticks = workspace:FindFirstChild("SkaterLooks"), workspace:FindFirstChild("StickLooks")
	local body = looks and looks:FindFirstChild(skater.Name)
	local template = ReplicatedStorage.SkaterParts.Skater :: Model
	local origin = (template.PrimaryPart :: BasePart).CFrame
	for _, part in if body then body:GetChildren() else {} do
		local home = template:FindFirstChild(part.Name)
		if home and home:IsA("BasePart") and part:IsA("BasePart") then -- upright, whatever they're doing
			local c = copyOf(part)
			c.CFrame = origin:ToObjectSpace(home.CFrame)
			c.Parent = world
		end
	end
	local look = sticks and sticks:FindFirstChild(skater.Name)
	local physical = skater:FindFirstChild("Stick")
	local shaft = physical and physical:FindFirstChild("Shaft")
	if look and shaft and shaft:IsA("BasePart") then
		-- The whole stick as it is now, moved as one piece.
		local now = shaft.CFrame * CFrame.new(0, 0, shaft.Size.Z / 2 - STICK_LENGTH / 2)
		local want = CFrame.lookAt(HEEL + (BUTT_AT - HEEL).Unit * STICK_LENGTH / 2, BUTT_AT, V(0, 0, 1)) -- the blade flat across the picture
		local move = want * now:Inverse()
		local copy = look:Clone()
		for _, d in copy:GetDescendants() do
			if d:IsA("BasePart") then
				d.LocalTransparencyModifier = 0
				d.CFrame = move * d.CFrame
			end
		end
		copy.Parent = world
	end
end

-- ---------------------------------------------------------------- the card
local function full(parent: Instance, name: string, z: number, round: number?): Frame
	local f = Kit.box(parent, name, 0, 0, W, H, Kit.White, round)
	f.ZIndex = z
	return f
end
local function gradient(parent: Instance, colors: ColorSequence, turn: number): UIGradient
	local g = Instance.new("UIGradient")
	g.Color = colors
	g.Rotation = turn
	g.Parent = parent
	return g
end
local function line(parent: Instance, name: string, text: string, size: number, x: number, y: number, w: number, h: number, style: Style, color: Color3, align: Enum.TextXAlignment): TextLabel
	local l = Kit.text(parent, name, text, size, x, y, w, color, align)
	l.Size = UDim2.fromOffset(w, h)
	if style.font then
		l.Font = style.font
	else
		l.FontFace = HEAVY
	end
	l.TextScaled = true
	l.ZIndex = 8
	local most = Instance.new("UITextSizeConstraint")
	most.MaxTextSize = size
	most.Parent = l
	return l
end

export type Card = {
	frame: Frame, -- anchored at its middle
	scale: UIScale,
	id: string,
	set: (Info) -> (),
	pose: (Model) -> (), -- (again) after their look changed
	step: (number) -> (), -- every frame, with a running time
}

function PlayerCard.new(parent: Instance, id: any): Card
	local card = CardCosmetics.get(id).id
	local style = STYLES[card]
	local frame = Instance.new("Frame")
	frame.Name = "PlayerCard"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Size = UDim2.fromOffset(W, H)
	frame.BackgroundTransparency = 1
	local scale = Instance.new("UIScale")
	scale.Parent = frame

	local shadow = full(frame, "Shadow", 0, 16)
	shadow.Position = UDim2.fromOffset(5, 7)
	shadow.BackgroundColor3 = Color3.new(0, 0, 0)
	shadow.BackgroundTransparency = 0.6
	local stock = full(frame, "Stock", 1, 14)
	stock.BackgroundColor3 = style.stock or Kit.Gray
	-- A painted layer; `plain` goes once its picture is there.
	local function layer(name: string, z: number, plain: Frame?)
		local l = Instance.new("ImageLabel")
		l.Name = name
		l.Size = UDim2.fromOffset(W, H)
		l.BackgroundTransparency = 1
		l.ZIndex = z
		l.Parent = frame
		task.spawn(function()
			local content = image(name)
			if content and l.Parent then
				l.ImageContent = content
				if plain then
					plain.BackgroundTransparency = 1
				end
			end
		end)
		return l
	end

	local window = Kit.box(frame, "Window", WIN.x, WIN.y, WIN.w, WIN.h, Kit.White, if card == "rookie_74" then 26 else 6)
	window.ZIndex = 4
	if style.window then
		gradient(window, ColorSequence.new(style.window[1], style.window[2]), 90)
	else
		window.BackgroundTransparency = 1
	end
	local view = Instance.new("ViewportFrame")
	view.Name = "Player"
	view.Size = UDim2.fromScale(1, 1)
	view.BackgroundTransparency = 1
	view.Ambient = RGB(150, 152, 160)
	view.LightColor = RGB(255, 250, 240)
	view.LightDirection = V(0.5, -0.8, 1)
	view.ImageColor3 = style.tint or Kit.White
	view.ZIndex = 5
	view.Parent = window
	Kit.round(view, if card == "rookie_74" then 26 else 6)

	local steps: { (number) -> () } = {}
	if card == "classic" then
		local shine = full(frame, "Stripe", 2, 14)
		gradient(shine, ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0, 0, 0)), 65).Transparency = NumberSequence.new(0.62, 0.72)
		local rim = Instance.new("UIStroke")
		rim.Color = Kit.White
		rim.Thickness = 3
		rim.Parent = window
		local edge = rim:Clone()
		edge.Parent = stock
	elseif card == "rookie_74" then
		layer("paper", 2, stock)
		shadow.BackgroundTransparency = 0.7
		for i, c in { RGB(126, 62, 32), RGB(212, 112, 44), RGB(240, 186, 88) } do -- the seventies' stripes
			local rim = Instance.new("UIStroke")
			rim.Color = c
			rim.Thickness = 10 - i * 2.6
			local ring = Kit.box(frame, "Ring" .. i, WIN.x, WIN.y, WIN.w, WIN.h, c, 26)
			ring.ZIndex = 3
			rim.Parent = ring
		end
		local over = layer("wear", 1)
		over.Position = UDim2.fromOffset(-WIN.x, -WIN.y)
		local clip = Kit.box(frame, "Wear", WIN.x, WIN.y, WIN.w, WIN.h, Kit.White)
		clip.BackgroundTransparency = 1
		clip.ClipsDescendants = true
		clip.ZIndex = 6
		over.Parent = clip
		local badge = Kit.box(frame, "Badge", 164, 184, 58, 58, RGB(240, 186, 88), 29)
		badge.ZIndex = 7
		badge.Rotation = 12
		local rim = Instance.new("UIStroke")
		rim.Color = RGB(126, 62, 32)
		rim.Thickness = 3
		rim.Parent = badge
		line(badge, "Text", "ROOKIE", 15, 4, 19, 50, 20, style, RGB(126, 62, 32), Kit.Middle)
	elseif card == "stained_glass" then
		layer("glass", 2, stock)
		layer("leading", 6)
		-- The sun moves behind it.
		local sun = full(frame, "Sun", 7, 12)
		sun.BackgroundColor3 = RGB(255, 240, 190)
		local beam = gradient(sun, ColorSequence.new(Kit.White), 28)
		beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.34, 1), NumberSequenceKeypoint.new(0.46, 0.62), NumberSequenceKeypoint.new(0.54, 0.7), NumberSequenceKeypoint.new(0.6, 0.86), NumberSequenceKeypoint.new(0.72, 1), NumberSequenceKeypoint.new(1, 1) })
		table.insert(steps, function(t)
			beam.Offset = Vector2.new(0.62 * sin(t * 0.8), 0)
		end)
	elseif card == "holo_foil" then
		local foil = full(frame, "Foil", 2, 14)
		local colors = gradient(foil, rainbow(0, 0.45), 35)
		local deep = Kit.box(frame, "Deep", WIN.x, WIN.y, WIN.w, WIN.h, RGB(24, 22, 52), 6)
		deep.ZIndex = 3
		deep.BackgroundTransparency = 0.25
		local facets = layer("facets", 3)
		local glare = full(frame, "Glare", 7, 14)
		local sweep = gradient(glare, rainbow(0.4, 0.7), 35)
		sweep.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.38, 1), NumberSequenceKeypoint.new(0.5, 0.5), NumberSequenceKeypoint.new(0.62, 1), NumberSequenceKeypoint.new(1, 1) })
		table.insert(steps, function(t)
			local tilt = sin(t * 1.5)
			colors.Offset = Vector2.new(0.25 * tilt, 0)
			sweep.Offset = Vector2.new(0.7 * sin(t * 1.5 + 0.5), 0)
			facets.ImageTransparency = 0.25 + 0.25 * sin(t * 3)
		end)
	end

	local top = line(frame, "Top", "", 15, 18, 13, 140, 20, style, style.ink, Kit.Left)
	local level = line(frame, "Level", "", 15, 152, 13, 70, 20, style, style.ink, Kit.Right)
	local number = line(window, "Number", "", 40, 9, 4, 70, 42, style, Kit.White, Kit.Left)
	number.TextStrokeTransparency = 0.35
	local band = Kit.box(frame, "Band", 12, 242, W - 24, 38, style.band or Kit.Ink, 6)
	band.ZIndex = 6
	local name = line(band, "Name", "", 24, 8, 4, W - 40, 30, style, style.nameInk, Kit.Middle)
	local plate = Kit.box(frame, "Plate", 12, 285, W - 24, 41, style.band or Kit.Ink, 6)
	plate.BackgroundTransparency = if card == "stained_glass" then 0.15 else 1
	plate.ZIndex = 6
	local goals = line(plate, "Goals", "", 24, 0, 1, 108, 25, style, style.ink, Kit.Middle)
	local assists = line(plate, "Assists", "", 24, 108, 1, 108, 25, style, style.ink, Kit.Middle)
	local goalsWord = line(plate, "GoalsWord", "", 11, 0, 26, 108, 13, style, style.ink, Kit.Middle)
	local assistsWord = line(plate, "AssistsWord", "", 11, 108, 26, 108, 13, style, style.ink, Kit.Middle)
	frame.Parent = parent

	return {
		frame = frame,
		scale = scale,
		id = card,
		set = function(info: Info)
			if not style.stock then
				local kit = (Config.Look.Kits :: any)[info.team] or Config.Look.Kits.Plain
				stock.BackgroundColor3 = kit.Jersey
			end
			top.Text = style.top or string.upper(info.position)
			level.Text = if info.level then "LVL " .. info.level else ""
			number.Text = info.number
			name.Text = info.name
			goals.Text, assists.Text = tostring(info.goals), tostring(info.assists)
			goalsWord.Text = if info.goals == 1 then "GOAL" else "GOALS"
			assistsWord.Text = if info.assists == 1 then "ASSIST" else "ASSISTS"
		end,
		pose = function(skater: Model)
			pose(view, skater)
		end,
		step = function(t: number)
			for _, f in steps do
				f(t)
			end
		end,
	}
end

return PlayerCard
