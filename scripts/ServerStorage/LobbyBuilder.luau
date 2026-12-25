--!strict
-- Builds the lobby into Workspace.Lobby (docs/LOBBY_PLAN.md): a room upstairs behind the
-- benches' wall (-Z), with one long window onto the rink. Also cuts the window's opening in the
-- arena's wall, so run it again after ArenaBuilder.build. A development tool: run it in edit
-- mode, never in the game.
--   print(require(game.ServerStorage.LobbyBuilder:Clone()).build())
-- Two spaces (docs/LOBBY_PLAN.md §13): the window room at the front (low ceiling, wood floor), and
-- through a wide arch the hall at the back (glass roof, big sign). Walls and roof cast shadows, so
-- the room is darker than the rink without touching the place's lighting.

local LobbyBuilder = {}

local WALL_Z = -64 -- the arena wall's inside face (ArenaBuilder); it's 1 thick
local ROOM_Z0 = -65 -- the room's front
local ARCH_Z0, ARCH_Z1 = -100, -102 -- the arch wall between the window room and the hall
local HALL_Z1 = -134 -- the hall's back wall
local ROOM_X = 40 -- half the width
local FLOOR_Y, CEILING_Y = 9, 26
local EAVE_Y, RIDGE_Y = 28, 39 -- the hall's glass roof: at the side walls, and along the middle
local ARCH_X, ARCH_Y = 28, 24.5 -- the arch: half its width, and its top
local WINDOW_X = 29 -- half the window's width
local WINDOW_Y0, WINDOW_Y1 = 10.4, 23.7
local ZONE_Z, ZONE_SIZE = -74, 16 -- the join spot on the floor: its middle, and how wide

local BRICK_COLOR = Color3.fromRGB(30, 32, 50)
local CONCRETE_COLOR = Color3.fromRGB(62, 62, 70)
local BASE_COLOR = Color3.fromRGB(24, 26, 34)
local WOOD_FLOOR = Color3.fromRGB(88, 56, 36)
local HALL_FLOOR = Color3.fromRGB(84, 84, 94)
local METAL_COLOR = Color3.fromRGB(40, 44, 52)
local WOOD_COLOR = Color3.fromRGB(78, 50, 34)
local ICE_BLUE = Color3.fromRGB(90, 190, 255)
local WARM = Color3.fromRGB(255, 214, 140)
local ZONE_TEXT_TURN = 270 -- so it reads from the back of the room
local ZONE_COLOR = Color3.fromRGB(70, 160, 255)
local PLASTIC = Enum.Material.SmoothPlastic

local function part(name: string, parent: Instance, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = Vector3.new(math.abs(x1 - x0), math.abs(y1 - y0), math.abs(z1 - z0))
	p.Position = Vector3.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
	p.Color = color
	p.Material = material or PLASTIC
	p.Parent = parent
	return p
end

-- A straight bar between two points.
local function bar(name: string, parent: Instance, a: Vector3, b: Vector3, w: number, h: number, color: Color3, material: Enum.Material?): Part
	local p = part(name, parent, 0, w, 0, h, 0, (b - a).Magnitude, color, material)
	p.CFrame = CFrame.lookAt((a + b) / 2, b, if math.abs((b - a).Unit.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis)
	p.CanCollide = false
	return p
end

-- A round bar between two points.
local function tube(name: string, parent: Instance, a: Vector3, b: Vector3, d: number, color: Color3, material: Enum.Material?): Part
	local p = part(name, parent, 0, (b - a).Magnitude, 0, d, 0, d, color, material)
	p.Shape = Enum.PartType.Cylinder
	p.CFrame = CFrame.lookAt((a + b) / 2, b, if math.abs((b - a).Unit.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis) * CFrame.Angles(0, math.pi / 2, 0)
	p.CanCollide = false
	return p
end

-- A right triangle, `thick` deep: its square corner at `corner`, one side `up` along a, the other
-- `out` along b.
local function triangle(name: string, parent: Instance, corner: Vector3, a: Vector3, up: number, b: Vector3, out: number, thick: number, color: Color3, material: Enum.Material): WedgePart
	local p = Instance.new("WedgePart")
	p.Name = name
	p.Anchored = true
	p.CastShadow = true
	p.Size = Vector3.new(thick, up, out)
	p.CFrame = CFrame.fromMatrix(corner + a * up / 2 + b * out / 2, a:Cross(-b), a, -b)
	p.Color = color
	p.Material = material
	p.Parent = parent
	return p
end

local function glow(p: BasePart, color: Color3, range: number, brightness: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = p
end

-- A drawing surface: an invisible sheet with a SurfaceGui on it.
local function sheet(name: string, parent: Instance, size: Vector3, cf: CFrame, face: Enum.NormalId, pps: number, lit: number): SurfaceGui
	local p = part(name, parent, 0, size.X, 0, size.Y, 0, size.Z, BASE_COLOR)
	p.CFrame = cf
	p.Transparency = 1
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Art"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = pps
	gui.LightInfluence = lit
	gui.Parent = p
	return gui
end

local SPORT = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy, Enum.FontStyle.Italic)
local function words(gui: Instance, text: string, size: number, x: number, y: number, w: number, h: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = UDim2.fromScale(x, y)
	l.Size = UDim2.fromScale(w, h)
	l.FontFace = SPORT
	l.TextSize = size
	l.TextColor3 = color
	l.Text = text
	l.Parent = gui
	return l
end

-- A lamp hanging from the ceiling on two cables.
local function pendant(parent: Instance, x: number, y: number, z: number, top: number)
	local housing = part("Lamp", parent, x - 3, x + 3, y, y + 0.35, z - 0.7, z + 0.7, METAL_COLOR, Enum.Material.Metal)
	housing.CanCollide = false
	local light = part("LampGlow", parent, x - 2.8, x + 2.8, y - 0.15, y + 0.1, z - 0.5, z + 0.5, WARM, Enum.Material.Neon)
	light.CanCollide = false
	glow(light, WARM, 18, 1.3)
	for _, side in { -1, 1 } do
		tube("Cable", parent, Vector3.new(x + side * 2.4, y + 0.3, z), Vector3.new(x + side * 1.2, top, z), 0.08, BASE_COLOR)
	end
end

-- A potted plant: arching leaves around a round pot.
local function plant(parent: Instance, x: number, z: number, size: number)
	local rng = Random.new(math.floor(x * 7 + z * 13))
	local base = Vector3.new(x, FLOOR_Y, z)
	local pot = tube("Pot", parent, base, base + Vector3.new(0, 2 * size, 0), 2.2 * size, Color3.fromRGB(196, 190, 184), Enum.Material.Concrete)
	pot.CanCollide = true
	tube("Soil", parent, base + Vector3.new(0, 1.9 * size, 0), base + Vector3.new(0, 2.03 * size, 0), 1.9 * size, Color3.fromRGB(58, 42, 32), Enum.Material.Ground)
	for i = 1, 14 do
		local turn = i * 2.4 + rng:NextNumber(-0.2, 0.2)
		local lean = 0.25 + 0.75 * (i % 5) / 4
		local long = (3.6 - lean * 0.9) * size * rng:NextNumber(0.85, 1.1)
		local from = base + Vector3.new(0, 2 * size, 0)
		local dir = CFrame.Angles(0, turn, 0) * CFrame.Angles(lean, 0, 0) -- its Y runs along the leaf
		local leaf = part("Leaf", parent, 0, 0.95 * size, 0, long, 0, 0.12, Color3.fromRGB(46 + rng:NextInteger(0, 26), 112 + rng:NextInteger(0, 34), 62))
		leaf.CFrame = CFrame.new(from) * dir * CFrame.new(0, long / 2, 0)
		leaf.CanCollide = false
		leaf.CanQuery = false
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = leaf
	end
end

-- The round rug behind the join spot: a faceoff dot with its circle and hash marks.
local function rug(parent: Instance, z: number, radius: number)
	local at = Vector3.new(0, FLOOR_Y, z)
	tube("RugEdge", parent, at, at + Vector3.new(0, 0.06, 0), radius * 2, Color3.fromRGB(28, 40, 74), Enum.Material.Fabric)
	tube("Rug", parent, at, at + Vector3.new(0, 0.1, 0), radius * 2 - 1.4, Color3.fromRGB(188, 196, 206), Enum.Material.Fabric)
	local gui = sheet("RugArt", parent, Vector3.new(radius * 2, 0.05, radius * 2), CFrame.new(at + Vector3.new(0, 0.1, 0)), Enum.NormalId.Top, 40, 1)
	local red = Color3.fromRGB(200, 34, 52)
	local function disc(size: number, fill: Color3?, line: number)
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(0.5, 0.5)
		f.Size = UDim2.fromScale(size, size)
		f.BackgroundColor3 = fill or red
		f.BackgroundTransparency = if fill then 0 else 1
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = f
		if line > 0 then
			local k = Instance.new("UIStroke")
			k.Color = red
			k.Thickness = line
			k.Parent = f
		end
		f.Parent = gui
	end
	disc(0.78, nil, 12)
	disc(0.2, red, 0)
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			for _, m in { { 0.17, 0.085, 0.13, 0.018 }, { 0.112, 0.15, 0.018, 0.13 } } do
				local f = Instance.new("Frame")
				f.AnchorPoint = Vector2.new(0.5, 0.5)
				f.Position = UDim2.fromScale(0.5 + sx * m[1], 0.5 + sy * m[2])
				f.Size = UDim2.fromScale(m[3], m[4])
				f.BackgroundColor3 = red
				f.BorderSizePixel = 0
				f.Parent = gui
			end
		end
	end
end

-- The big sign on the hall's back wall: the name in light, inside a rounded neon frame.
local function sign(parent: Instance)
	local z = HALL_Z1 + 0.3
	local w, y0, y1, round = 25, 14.6, 25.4, 2.2
	local points = {}
	for _, c in { { w - round, y1 - round, 0 }, { -w + round, y1 - round, 90 }, { -w + round, y0 + round, 180 }, { w - round, y0 + round, 270 } } do
		for i = 0, 5 do
			local a = math.rad(c[3] + i * 18)
			table.insert(points, Vector3.new(c[1] + math.cos(a) * round, c[2] + math.sin(a) * round, z))
		end
	end
	for i, p in points do
		local t = tube("SignNeon", parent, p, points[i % #points + 1], 0.22, ICE_BLUE, Enum.Material.Neon)
		if i % 6 == 0 then
			glow(t, ICE_BLUE, 16, 1.2)
		end
	end
	-- Few pixels per stud, because text can't be bigger than 100 pixels.
	local gui = sheet("Sign", parent, Vector3.new(48, 10.4, 0.1), CFrame.new(0, (y0 + y1) / 2, HALL_Z1 + 0.15), Enum.NormalId.Back, 14, 0)
	gui.Brightness = 2
	local name = words(gui, "FACEOFF HOCKEY", 68, 0, 0.06, 1, 0.64, Color3.new(1, 1, 1))
	local fade = Instance.new("UIGradient")
	fade.Rotation = 80
	fade.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(120, 200, 255))
	fade.Parent = name
	words(gui, "PUDDLE CREEK ICE ARENA", 26, 0, 0.68, 1, 0.2, Color3.fromRGB(255, 205, 90))
	-- Speed lines running into the lower line of text.
	for i, spec in { { 0.05, 0.13 }, { 0.08, 0.1 }, { 0.11, 0.07 } } do
		for _, side in { 0, 1 } do
			local f = Instance.new("Frame")
			f.AnchorPoint = Vector2.new(side, 0)
			f.Position = UDim2.fromScale(if side == 0 then spec[1] else 1 - spec[1], 0.73 + (i - 1) * 0.045)
			f.Size = UDim2.new(spec[2], 0, 0, 3)
			f.BackgroundColor3 = ICE_BLUE
			f.BorderSizePixel = 0
			f.Parent = gui
		end
	end
end

-- The printed strip along the top of the hall's walls.
local function strip(parent: Instance, length: number, cf: CFrame)
	local back = part("Strip", parent, 0, length, 0, 1.7, 0, 0.2, Color3.fromRGB(20, 34, 62))
	back.CFrame = cf
	local gui = sheet("StripArt", parent, Vector3.new(length, 1.7, 0.1), cf * CFrame.new(0, 0, 0.1), Enum.NormalId.Back, 24, 0.3)
	local n = math.floor(length / 16)
	for i = 1, n do
		local l = words(gui, '<font color="#5ABEFF">FACEOFF</font>  HOCKEY  <font color="#FFCD5A">///</font>', 27, (i - 1) / n, 0, 1 / n, 1, Color3.new(1, 1, 1))
		l.RichText = true
	end
end

-- The hall behind the arch: glass roof on steel, brick walls, the sign.
local function hall(parent: Instance)
	local X, z0, z1 = ROOM_X, ARCH_Z1, HALL_Z1
	local BRICK, CONCRETE, METAL = Enum.Material.Brick, Enum.Material.Concrete, Enum.Material.Metal
	part("HallFloor", parent, -X - 1, X + 1, FLOOR_Y - 1, FLOOR_Y, ARCH_Z0, z1 - 1, HALL_FLOOR, CONCRETE)
	part("HallWall", parent, -X - 1, X + 1, FLOOR_Y, EAVE_Y, z1 - 1, z1, BRICK_COLOR, BRICK).CastShadow = true
	for _, side in { -1, 1 } do
		part("HallWall", parent, side * X, side * (X + 1), FLOOR_Y, EAVE_Y, z0, z1, BRICK_COLOR, BRICK).CastShadow = true
		-- Dark lower wall with a line of light on top.
		part("HallBase", parent, side * X, side * (X - 0.25), FLOOR_Y, FLOOR_Y + 4, z0, z1, BASE_COLOR)
		part("BaseNeon", parent, side * X, side * (X - 0.35), FLOOR_Y + 4, FLOOR_Y + 4.14, z0, z1, ICE_BLUE, Enum.Material.Neon)
		-- The roof's two ends, above the walls.
		for _, z in { z1 - 0.5, (ARCH_Z0 + ARCH_Z1) / 2 } do
			local thick = if z < z1 then 1 else 2
			triangle("Gable", parent, Vector3.new(0, EAVE_Y, z), Vector3.yAxis, RIDGE_Y - EAVE_Y, Vector3.xAxis * side, X, thick, BRICK_COLOR, BRICK)
		end
		-- Glass, then steel under it: rafters down the slope, and rails along it.
		local eave, ridge = Vector3.new(side * X, EAVE_Y, 0), Vector3.new(0, RIDGE_Y, 0)
		local mid = Vector3.new(0, 0, (z0 + z1) / 2)
		local glass = bar("RoofGlass", parent, eave + mid, ridge + mid, z0 - z1, 0.1, Color3.fromRGB(190, 225, 245))
		glass.Transparency = 0.8
		for i = 0, 4 do
			local z = Vector3.new(0, -0.35, z0 - 0.4 + (z1 - z0 + 0.8) * i / 4)
			bar("Rafter", parent, eave + z, ridge + z, 0.45, 0.6, METAL_COLOR, METAL).CastShadow = true
		end
		for _, t in { 0.02, 0.36, 0.68 } do
			local at = eave:Lerp(ridge, t) - Vector3.new(0, 0.3, 0)
			bar("Rail", parent, at + Vector3.new(0, 0, z0), at + Vector3.new(0, 0, z1), 0.3, 0.4, METAL_COLOR, METAL).CastShadow = true
		end
		strip(parent, z0 - z1 - 0.5, CFrame.new(side * (X - 0.12), EAVE_Y - 1.6, (z0 + z1) / 2) * CFrame.Angles(0, -side * math.pi / 2, 0))
	end
	bar("RidgeBeam", parent, Vector3.new(0, RIDGE_Y - 0.5, z0), Vector3.new(0, RIDGE_Y - 0.5, z1), 0.7, 0.9, METAL_COLOR, METAL).CastShadow = true
	-- Cross ties, which the lamps hang from.
	for _, z in { -110, -126 } do
		bar("Tie", parent, Vector3.new(-X, EAVE_Y + 0.4, z), Vector3.new(X, EAVE_Y + 0.4, z), 0.4, 0.5, METAL_COLOR, METAL).CastShadow = true
		for _, x in { -26, 0, 26 } do
			pendant(parent, x, 24.6, z, EAVE_Y + 0.2)
		end
	end
	part("HallBase", parent, -X, X, FLOOR_Y, FLOOR_Y + 4.02, z1, z1 + 0.24, BASE_COLOR)
	part("BaseNeon", parent, -X, X, FLOOR_Y + 4.02, FLOOR_Y + 4.16, z1, z1 + 0.34, ICE_BLUE, Enum.Material.Neon)
	strip(parent, X * 2 - 0.5, CFrame.new(0, EAVE_Y - 1.6, z1 + 0.12))
	sign(parent)
	plant(parent, -33, z1 + 3.5, 1.35)
	plant(parent, 33, z1 + 3.5, 1.35)
end

-- The arch between the two spaces, in raw concrete.
local function arch(parent: Instance)
	local X, z0, z1 = ROOM_X, ARCH_Z0, ARCH_Z1
	local CONCRETE = Enum.Material.Concrete
	part("ArchTop", parent, -ARCH_X, ARCH_X, ARCH_Y, EAVE_Y, z0, z1, CONCRETE_COLOR, CONCRETE).CastShadow = true
	for _, side in { -1, 1 } do
		part("ArchSide", parent, side * ARCH_X, side * (X + 1), FLOOR_Y, EAVE_Y, z0, z1, CONCRETE_COLOR, CONCRETE).CastShadow = true
		-- Two slopes make the round corner.
		local corner = Vector3.new(side * ARCH_X, ARCH_Y, (z0 + z1) / 2)
		triangle("ArchCorner", parent, corner, -Vector3.yAxis, 4, -Vector3.xAxis * side, 9, 2, CONCRETE_COLOR, CONCRETE)
		triangle("ArchCorner", parent, corner, -Vector3.yAxis, 9, -Vector3.xAxis * side, 4, 1.96, CONCRETE_COLOR, CONCRETE)
		plant(parent, side * 31.5, z0 + 3, 1)
		plant(parent, side * 35.5, z0 + 3.4, 1.25)
	end
end

-- Replaces the arena wall (and its stripes) by the pieces around the window.
local function openWall(): number
	local arena = workspace:FindFirstChild("Arena")
	if not arena then
		return 0
	end
	local cut = 0
	for _, p in arena:GetChildren() do
		if p:IsA("Part") and (p.Name == "Wall" or p.Name == "Stripe" or p.Name == "StripeThin") and p.Position.Z < WALL_Z and p.Size.X > 200 then
			local lo, hi = p.Position - p.Size / 2, p.Position + p.Size / 2
			local function piece(x0: number, x1: number, y0: number, y1: number)
				if x1 - x0 > 0.01 and y1 - y0 > 0.01 then
					local c = p:Clone()
					c.Size = Vector3.new(x1 - x0, y1 - y0, p.Size.Z)
					c.Position = Vector3.new((x0 + x1) / 2, (y0 + y1) / 2, p.Position.Z)
					c.Parent = arena
				end
			end
			local y0, y1 = math.max(lo.Y, WINDOW_Y0), math.min(hi.Y, WINDOW_Y1)
			piece(lo.X, hi.X, lo.Y, y0)
			piece(lo.X, hi.X, y1, hi.Y)
			piece(lo.X, -WINDOW_X, y0, y1)
			piece(WINDOW_X, hi.X, y0, y1)
			p:Destroy()
			cut += 1
		end
	end
	return cut
end

function LobbyBuilder.build(): string
	local old = workspace:FindFirstChild("Lobby")
	if old then
		old:Destroy()
	end
	local cut = openWall()
	local lobby = Instance.new("Model")
	lobby.Name = "Lobby"
	lobby.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	local X = ROOM_X

	local BRICK = Enum.Material.Brick
	part("Floor", lobby, -X - 1, X + 1, FLOOR_Y - 1, FLOOR_Y, ROOM_Z0, ARCH_Z0, WOOD_FLOOR, Enum.Material.WoodPlanks)
	part("Ceiling", lobby, -X - 1, X + 1, CEILING_Y, CEILING_Y + 1, ROOM_Z0, ARCH_Z0, Color3.fromRGB(34, 34, 40), Enum.Material.Concrete).CastShadow = true
	for _, side in { -1, 1 } do
		part("RoomWall", lobby, side * X, side * (X + 1), FLOOR_Y, CEILING_Y, ROOM_Z0, ARCH_Z0, BRICK_COLOR, BRICK).CastShadow = true
		part("RoomBase", lobby, side * X, side * (X - 0.25), FLOOR_Y, FLOOR_Y + 1.2, ROOM_Z0, ARCH_Z0, BASE_COLOR)
	end
	-- Steel beams under the ceiling.
	for _, z in { -71, -80, -89, -97 } do
		part("CeilingBeam", lobby, -X, X, CEILING_Y - 0.9, CEILING_Y, z - 0.4, z + 0.4, METAL_COLOR, Enum.Material.Metal).CanCollide = false
	end
	for _, z in { -80, -97 } do
		for _, x in { -30, -15, 15, 30 } do
			pendant(lobby, x, 23.4, z, CEILING_Y - 0.9)
		end
	end
	-- The ring of light over the rug.
	local RUG_Z, last = -91, nil :: Vector3?
	for n = 0, 28 do
		local a = n / 28 * 2 * math.pi
		local p = Vector3.new(math.cos(a) * 5.5, 23.6, RUG_Z + math.sin(a) * 5.5)
		if last then
			local t = tube("RingLight", lobby, last, p, 0.55, Color3.fromRGB(235, 245, 255), Enum.Material.Neon)
			if n % 7 == 0 then
				glow(t, Color3.fromRGB(215, 235, 255), 18, 0.9)
				tube("Cable", lobby, p, Vector3.new(p.X * 0.5, CEILING_Y, RUG_Z + (p.Z - RUG_Z) * 0.5), 0.08, BASE_COLOR)
			end
		end
		last = p
	end
	rug(lobby, RUG_Z, 8)
	arch(lobby)
	hall(lobby)
	-- The corners' sections. A fresh copy, so edits to the module always count.
	local sections = (require :: any)(game.ServerStorage.LobbySections:Clone())
	sections.build(lobby, { part = part, bar = bar, tube = tube, glow = glow, sheet = sheet, words = words })

	-- Around the window, over the back of the arena's wall.
	local z0, z1 = ROOM_Z0, ROOM_Z0 - 0.2
	part("FrontLow", lobby, -WINDOW_X, WINDOW_X, FLOOR_Y, WINDOW_Y0, z0, z1, BASE_COLOR)
	part("FrontTop", lobby, -WINDOW_X, WINDOW_X, WINDOW_Y1, CEILING_Y, z0, z1, BRICK_COLOR, BRICK)
	for _, side in { -1, 1 } do
		part("FrontSide", lobby, side * WINDOW_X, side * X, FLOOR_Y, CEILING_Y, z0, z1, BRICK_COLOR, BRICK)
	end

	-- The window. Plain see-through plastic: Glass would hide see-through things behind it, such
	-- as the top of the ice.
	-- No two pieces may share a surface, or their colors flicker: each layer ends at its own depth.
	local W, Y0, Y1 = WINDOW_X, WINDOW_Y0, WINDOW_Y1
	local WOOD = Enum.Material.Wood
	local glass = part("Window", lobby, -W, W, Y0, Y1, WALL_Z - 0.5, WALL_Z - 0.6, Color3.fromRGB(205, 228, 240))
	glass.Transparency = 0.95
	-- Faint slanted streaks of light on both sides, so it reads as glass.
	for face, strength in { [Enum.NormalId.Front] = 0.05, [Enum.NormalId.Back] = 0.12 } do
		local shine = Instance.new("SurfaceGui")
		shine.Name = "Shine"
		shine.Face = face
		shine.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		shine.PixelsPerStud = 10
		shine.LightInfluence = 0
		local sheet = Instance.new("Frame")
		sheet.Size = UDim2.fromScale(1, 1)
		sheet.BorderSizePixel = 0
		sheet.BackgroundColor3 = Color3.new(1, 1, 1)
		sheet.Parent = shine
		local g = Instance.new("UIGradient")
		g.Rotation = 25
		local keys = {}
		for _, k in { { 0, 0 }, { 0.12, 0 }, { 0.17, 1 }, { 0.24, 1 }, { 0.25, 0 }, { 0.27, 0 }, { 0.28, 0.7 }, { 0.3, 0 }, { 0.6, 0 }, { 0.66, 0.9 }, { 0.75, 0.9 }, { 0.76, 0 }, { 1, 0 } } do
			table.insert(keys, NumberSequenceKeypoint.new(k[1], 1 - k[2] * strength))
		end
		g.Transparency = NumberSequence.new(keys)
		g.Parent = sheet
		shine.Parent = glass
	end
	-- Dark metal: a lining in the opening, two slim posts (the middle pane stays clear), and a
	-- flat frame on the rink side.
	local function metal(name: string, x0: number, x1: number, y0: number, y1: number, front: number, back: number)
		part(name, lobby, x0, x1, y0, y1, WALL_Z + front, WALL_Z - back, METAL_COLOR, Enum.Material.Metal)
	end
	metal("Lining", -W, W, Y1 - 0.3, Y1, 0.3, 1.25)
	metal("Lining", -W, W, Y0, Y0 + 0.3, 0.3, 1.25)
	for _, side in { -1, 1 } do
		metal("Lining", side * W, side * (W - 0.3), Y0 + 0.3, Y1 - 0.3, 0.3, 1.25)
		metal("RinkFrame", side * W, side * (W + 0.6), Y0 - 0.5, Y1 + 0.6, 0.4, 0.02)
		metal("WindowPost", side * W / 3 - 0.14, side * W / 3 + 0.14, Y0 + 0.3, Y1 - 0.3, -0.2, 0.9)
	end
	metal("RinkFrame", -W, W, Y1, Y1 + 0.6, 0.4, 0.02)
	metal("RinkFrame", -W, W, Y0 - 0.5, Y0, 0.4, 0.02)
	-- Wood trim on the room side, with a ledge along the bottom.
	local function trim(name: string, x0: number, x1: number, y0: number, y1: number, depth: number)
		part(name, lobby, x0, x1, y0, y1, WALL_Z - 1.1, WALL_Z - 1.2 - depth, WOOD_COLOR, WOOD)
	end
	trim("TrimTop", -W - 0.9, W + 0.9, Y1, Y1 + 0.9, 0.35)
	for _, side in { -1, 1 } do
		trim("TrimSide", side * W, side * (W + 0.9), Y0, Y1, 0.3)
	end
	trim("Ledge", -W - 1.2, W + 1.2, Y0 - 0.4, Y0, 1)
	-- The arena's walls don't collide: this keeps people in.
	part("FrontStop", lobby, -X, X, FLOOR_Y, CEILING_Y, ROOM_Z0, ROOM_Z0 + 0.4, METAL_COLOR).Transparency = 1

	-- The spot on the floor, in front of the middle of the window: stepping in it opens the spot
	-- picker (LobbyController measures the circle from this part, and makes it pulse). Drawn like
	-- a faceoff circle.
	local half = ZONE_SIZE / 2
	local zone = part("JoinZone", lobby, -half, half, FLOOR_Y, FLOOR_Y + 0.05, ZONE_Z - half, ZONE_Z + half, ZONE_COLOR) -- its size is the circle LobbyController measures
	zone.Transparency = 1
	zone.CanCollide = false
	zone.CanQuery = false
	zone.CanTouch = false
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Marking"
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.LightInfluence = 0
	gui.Brightness = 1.5
	local function ring(name: string, size: number, stroke: number, fill: number): Frame
		local f = Instance.new("Frame")
		f.Name = name
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(0.5, 0.5)
		f.Size = UDim2.new(size, -2 * stroke, size, -2 * stroke)
		f.BackgroundColor3 = ZONE_COLOR
		f.BackgroundTransparency = fill
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = f
		local line = Instance.new("UIStroke")
		line.Color = ZONE_COLOR
		line.Thickness = stroke
		line.Parent = f
		f.Parent = gui
		return f
	end
	ring("Fill", 1, 14, 0.7)
	ring("Inner", 0.86, 4, 1)
	local text = Instance.new("TextLabel")
	text.Name = "Text"
	text.Rotation = ZONE_TEXT_TURN
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBlack
	text.TextSize = 120
	text.TextColor3 = Color3.new(1, 1, 1)
	text.Text = "JUMP IN"
	text.ZIndex = 3
	text.Parent = gui
	gui.Parent = zone
	local lamp = Instance.new("PointLight")
	lamp.Color = ZONE_COLOR
	lamp.Range = 10
	lamp.Brightness = 1
	lamp.Shadows = false
	lamp.Parent = zone

	-- The brick's light mortar lines stand out too much on dark brick, and can't be colored. A
	-- see-through dark skin over every brick wall softens them.
	for _, p in lobby:GetChildren() do
		if p:IsA("BasePart") and p.Material == BRICK then
			local skin = p:Clone()
			skin.Name = "BrickSkin"
			skin.Size += Vector3.one * 0.1
			skin.Color = Color3.fromRGB(26, 28, 46)
			skin.Material = PLASTIC
			skin.Transparency = 0.38
			skin.CastShadow = false
			skin.CanCollide = false
			skin.CanQuery = false
			skin.CanTouch = false
			skin.Parent = lobby
		end
	end

	-- Six spawn spots around the rug, facing the window.
	for i = 1, 6 do
		local spawn = Instance.new("SpawnLocation")
		spawn.Name = "LobbySpawn"
		spawn.Anchored = true
		spawn.CanCollide = false
		spawn.CanQuery = false
		spawn.Transparency = 1
		spawn.Duration = 0
		spawn.Neutral = true
		spawn.Size = Vector3.new(4, 0.2, 4)
		spawn.CFrame = CFrame.new((i - 3.5) * 6, FLOOR_Y - 0.1, RUG_Z) * CFrame.Angles(0, math.pi, 0)
		spawn.Parent = lobby
	end
	lobby.Parent = workspace
	return string.format("Lobby: %d parts, %d wall pieces cut", #lobby:GetChildren(), cut)
end

return LobbyBuilder
