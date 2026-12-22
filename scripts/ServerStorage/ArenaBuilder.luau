--!strict
-- Builds the building around the rink into Workspace.Arena (docs/RINK_LOOK_PLAN.md stage 4) and
-- sets the indoor lighting. A development tool like RinkBuilder: run it in edit mode, never in
-- the game. Look only: nothing here collides or casts a shadow.
--   local cfg = require(game.ReplicatedStorage.Config:Clone())
--   print(require(game.ServerStorage.ArenaBuilder:Clone()).build(cfg))
--
-- The light: Roblox's sun, moved straight overhead, shines through the roof (which casts no
-- shadow) and stands in for the ceiling lights. Even on the whole rink, a shadow right below the
-- players (the puck is too small to show one), and no cost per lamp. The glowing tubes are only for show.

local ArenaBuilder = {}

local WALL_BACK_X, WALL_BACK_Z = 24, 25.5 -- walls, out from the boards' inside face
local WALL_HEIGHT = 33
local WALL_COLOR = Color3.fromRGB(232, 229, 220)
local WALL_LOW_COLOR = Color3.fromRGB(112, 128, 146) -- painted lower part
local WALL_LOW_HEIGHT = 7
local STRIPE_COLOR = Color3.fromRGB(62, 104, 172)
local FLOOR_COLOR = Color3.fromRGB(52, 54, 58) -- rubber mats
local ROOF_COLOR = Color3.fromRGB(70, 75, 82)
local STEEL_COLOR = Color3.fromRGB(150, 156, 162)
local TUBE_COLOR = Color3.fromRGB(255, 252, 244)
local TRUSS_GAP = 16 -- studs between roof trusses, along the rink
local TRUSS_BOTTOM, TRUSS_TOP = 27.5, 31.5
local LIGHT_ROWS = { -27, 0, 27 }

local function part(name: string, parent: Instance, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Parent = parent
	return p
end

local function finishUnion(u: PartOperation, name: string, color: Color3, material: Enum.Material)
	u.Name = name
	u.UsePartColor = true
	u.Color = color
	u.Material = material
	u.Anchored = true
	u.CanCollide = false
	u.CanQuery = false
	u.CanTouch = false
	u.CastShadow = false
	u.RenderFidelity = Enum.RenderFidelity.Precise
end

function ArenaBuilder.lighting()
	local L = game:GetService("Lighting")
	L.GeographicLatitude = 23.5
	L.ClockTime = 12
	L.Brightness = 2
	L.Ambient = Color3.fromRGB(172, 173, 176)
	L.OutdoorAmbient = Color3.fromRGB(172, 173, 176)
	L.EnvironmentDiffuseScale = 0.2 -- little of the blue sky's light
	L.EnvironmentSpecularScale = 0.35
	L.ShadowSoftness = 0.15
	for _, e in L:GetChildren() do
		if e:IsA("SunRaysEffect") then
			e.Enabled = false
		elseif e:IsA("Atmosphere") then
			e.Density = 0 -- no outdoor haze
		elseif e:IsA("BloomEffect") then
			e.Intensity = 0.4
		end
	end
end

function ArenaBuilder.build(Config: any): string
	local R = Config.Rink
	local c = R.Center
	local old = workspace:FindFirstChild("Arena")
	if old then
		old:Destroy()
	end
	local arena = Instance.new("Model")
	arena.Name = "Arena"
	arena.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	local function at(x: number, y: number, z: number): CFrame
		return CFrame.new(c.X + x, R.IceY + y, c.Z + z)
	end
	local PLASTIC = Enum.Material.SmoothPlastic
	local X, Z = R.HalfLength + WALL_BACK_X, R.HalfWidth + WALL_BACK_Z

	-- Floor: one sheet with the rink cut out (the cut's edge hides under the boards).
	local tmp = Instance.new("Folder")
	tmp.Parent = workspace
	local slab = part("Slab", tmp, Vector3.new(2 * X, 1, 2 * Z), at(0, -0.5, 0), FLOOR_COLOR, PLASTIC)
	local out = R.BoardThickness - 0.3
	local HX, HZ, CR = R.HalfLength, R.HalfWidth, R.CornerRadius
	local cuts: { any } = {
		part("A", tmp, Vector3.new(2 * (HX + out), 3, 2 * (HZ - CR)), at(0, -0.5, 0), FLOOR_COLOR, PLASTIC),
		part("B", tmp, Vector3.new(2 * (HX - CR), 3, 2 * (HZ + out)), at(0, -0.5, 0), FLOOR_COLOR, PLASTIC),
	}
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local disc = part("D", tmp, Vector3.new(3, 2 * (CR + out), 2 * (CR + out)), at(sx * (HX - CR), -0.5, sz * (HZ - CR)) * CFrame.Angles(0, 0, math.pi / 2), FLOOR_COLOR, PLASTIC)
			disc.Shape = Enum.PartType.Cylinder
			table.insert(cuts, disc)
		end
	end
	local floor = slab:SubtractAsync(cuts)
	finishUnion(floor :: any, "Floor", FLOOR_COLOR, PLASTIC)
	floor.Parent = arena

	-- Walls: painted block, darker below, a stripe above.
	local function band(name: string, y0: number, y1: number, depth: number, color: Color3, material: Enum.Material)
		local h, y = y1 - y0, (y0 + y1) / 2
		for _, s in { -1, 1 } do
			part(name, arena, Vector3.new(2 * X + 2, h, 1 + depth), at(0, y, s * (Z + 0.5 - depth / 2)), color, material)
			part(name, arena, Vector3.new(1 + depth, h, 2 * Z), at(s * (X + 0.5 - depth / 2), y, 0), color, material)
		end
	end
	band("Wall", 0, WALL_HEIGHT, 0, WALL_COLOR, Enum.Material.Concrete)
	band("WallLow", 0, WALL_LOW_HEIGHT, 0.1, WALL_LOW_COLOR, Enum.Material.Concrete)
	band("Stripe", 16, 18, 0.1, STRIPE_COLOR, PLASTIC)
	band("StripeThin", 15, 15.5, 0.1, STRIPE_COLOR, PLASTIC)

	-- Roof: deck, long purlins, trusses across.
	part("Roof", arena, Vector3.new(2 * X + 2, 1, 2 * Z + 2), at(0, WALL_HEIGHT + 0.5, 0), ROOF_COLOR, PLASTIC)
	for i = -3, 3 do
		part("Purlin", arena, Vector3.new(2 * X, 0.7, 0.4), at(0, WALL_HEIGHT - 0.35, i * Z / 4), STEEL_COLOR, PLASTIC)
	end
	local pieces: { any } = {}
	local low = part("Low", tmp, Vector3.new(0.5, 0.5, 2 * Z), at(0, TRUSS_BOTTOM, 0), STEEL_COLOR, PLASTIC)
	table.insert(pieces, part("High", tmp, Vector3.new(0.5, 0.5, 2 * Z), at(0, TRUSS_TOP, 0), STEEL_COLOR, PLASTIC))
	local bays = 2 * math.round(Z / 6)
	for i = 0, bays - 1 do
		local z0, z1 = -Z + 2 * Z * i / bays, -Z + 2 * Z * (i + 1) / bays
		local a = at(0, if i % 2 == 0 then TRUSS_BOTTOM else TRUSS_TOP, z0).Position
		local b = at(0, if i % 2 == 0 then TRUSS_TOP else TRUSS_BOTTOM, z1).Position
		table.insert(pieces, part("Web", tmp, Vector3.new(0.28, 0.28, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), STEEL_COLOR, PLASTIC))
	end
	local truss = low:UnionAsync(pieces)
	finishUnion(truss :: any, "Truss", STEEL_COLOR, PLASTIC)
	local side = math.floor((X - 2) / TRUSS_GAP)
	for i = -side, side do
		local t = truss:Clone()
		t.CFrame += Vector3.new(i * TRUSS_GAP, 0, 0)
		t.Parent = arena
	end

	-- Lights: a long housing with a glowing tube, in every gap between trusses.
	local lamps = 0
	for i = -side, side - 1 do
		for _, z in LIGHT_ROWS do
			local x = (i + 0.5) * TRUSS_GAP
			part("Lamp", arena, Vector3.new(10, 0.5, 2.2), at(x, TRUSS_BOTTOM, z), Color3.fromRGB(235, 236, 238), PLASTIC)
			part("Tube", arena, Vector3.new(9.6, 0.15, 1.8), at(x, TRUSS_BOTTOM - 0.3, z), TUBE_COLOR, Enum.Material.Neon)
			lamps += 1
		end
	end
	tmp:Destroy()
	arena.Parent = workspace
	ArenaBuilder.lighting()
	return string.format("Arena: %d parts, %d lamps, walls at x = +-%.1f, z = +-%.1f", #arena:GetChildren(), lamps, X, Z)
end

return ArenaBuilder
