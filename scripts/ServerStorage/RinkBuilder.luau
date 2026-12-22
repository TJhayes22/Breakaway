--!strict
-- RinkBuilder (dev tool, run in Studio edit mode): builds the visible rink and the goals in
-- Workspace.Rink from Config.Rink and Config.Goal.
--
-- The puck never touches these parts: its collision with the ice, boards, glass and goals is
-- our own math (Simulation.PuckRink / PuckGoal) reading the same Config numbers. So after
-- changing the rink's size in Config, run this to make the visible rink match it again.
-- Skaters and sticks DO collide with these parts (collision group "Rink").
--
-- Usage (command bar or MCP, edit mode). Clone the modules first: in edit mode `require`
-- caches modules across runs, so a plain require would build from stale numbers.
--   local cfg = require(game.ReplicatedStorage.Config:Clone())
--   print(require(game.ServerStorage.RinkBuilder:Clone()).build(cfg))
-- Then save the place.
--
-- Builds (replacing everything inside Workspace.Rink):
--   Ice         invisible floor the skaters stand on (rectangle, top at IceY)
--   IceSurface  the visible ice: one rounded sheet reaching 1 stud under the boards
--   Boards      straight runs + CornerSegments flat pieces per corner, inner face on the wall
--   Glass       the same on top of the boards
--   Markings    lines, faceoff circles and dots, referee's crease, goalie creases
--   Reflection  upside-down copies of the goals, seen faintly through the ice
--   Goals       GoalEast / GoalWest: invisible posts, crossbar and net walls (what skaters
--               bump into) plus "Look", a copy of ServerStorage.GoalModel (what you see:
--               tools/blender/build_goal.py, docs/RINK_LOOK_PLAN.md)
--
-- Markings and the ice's color only (after changing the painted sizes in Config.Rink or
-- Config.Goalie.CreaseRadius), without rebuilding the rest:
--   print(require(game.ServerStorage.RinkBuilder:Clone()).buildMarkings(cfg))
-- Goals only (after changing Config.Goal or the net's look):
--   print(require(game.ServerStorage.RinkBuilder:Clone()).buildGoals(cfg))

local RinkBuilder = {}

local BOARD_COLOR = Color3.fromRGB(250, 250, 250)
local GLASS_COLOR = Color3.fromRGB(200, 230, 255)
local ICE_COLOR = Color3.fromRGB(255, 251, 246) -- multiplies the scratch image, which is slightly blue
local ICE_MATERIAL = Enum.Material.SmoothPlastic -- was Ice: its cloudy pattern hid the puck and the lines
local ICE_SHINE = 0.06 -- reflectance
-- Skate cuts (tools/textures/build_ice.py), used on the ice and on the paint.
local ICE_VARIANT = "RinkIce"
local ICE_STUDS_PER_TILE = 30
local ICE_COLOR_MAP = "rbxassetid://100547553043198"
local ICE_NORMAL_MAP = "rbxassetid://121531231243937"
local ICE_ROUGHNESS_MAP = "rbxassetid://133011905297241"
-- Roblox ice can only reflect the sky, so the goals are mirrored below it and the ice
-- is a little see-through. Higher = stronger reflections and fainter ice. 0 = off (0.28 was too
-- strong; 2026-12-22 playtest).
local ICE_SEE_THROUGH = 0.1
local REFLECTED_SKY = Color3.fromRGB(150, 160, 168) -- what shows where nothing is mirrored
-- Paint under the ice: a little softer than pure red and blue.
local RED = Color3.fromRGB(212, 38, 38)
local BLUE = Color3.fromRGB(34, 78, 168)
local CREASE_COLOR = Color3.fromRGB(128, 200, 232)
-- How far the paint fades toward the ice's color, as if seen through a layer of ice. 0 = full color.
local PAINT_FADE = 0.33
local LINE = 0.3 -- width of the thin painted lines (circles, hash marks, crease outline)
-- Height of each paint layer's top above the ice, so crossing paint never flickers.
local TOP_FILL, TOP_LINE, TOP_CIRCLE = 0.010, 0.015, 0.021
local ICE_MARGIN = 1 -- the visible ice reaches this far under the boards

local function newPart(className: string, name: string, parent: Instance): BasePart
	local p = Instance.new(className) :: BasePart
	p.Name = name
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function rinkPart(name: string, parent: Instance, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material): BasePart
	local p = newPart("Part", name, parent)
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.CollisionGroup = "Rink"
	return p
end

local function marking(name: string, parent: Instance, size: Vector3, cf: CFrame, color: Color3, shape: Enum.PartType?): BasePart
	local p = newPart("Part", name, parent) :: Part
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	return p
end

-- One ring of wall pieces (boards or glass) around the rounded rectangle.
-- inset: distance from the rink's inside wall to the piece's center line (outward).
local function wallRing(R: any, folder: Instance, prefix: string, height: number, thickness: number, inset: number, y0: number, color: Color3, material: Enum.Material, transparency: number)
	local c = R.Center
	local HX, HZ, CR = R.HalfLength, R.HalfWidth, R.CornerRadius
	local y = R.IceY + y0 + height / 2
	local function finish(p: BasePart)
		p.Transparency = transparency
	end
	-- Straight runs. N = -Z side, S = +Z side, E = +X end, W = -X end.
	local sideLen, endLen = 2 * (HX - CR), 2 * (HZ - CR)
	if sideLen > 0 then
		finish(rinkPart(prefix .. "N", folder, Vector3.new(sideLen, height, thickness), CFrame.new(c.X, y, c.Z - (HZ + inset)), color, material))
		finish(rinkPart(prefix .. "S", folder, Vector3.new(sideLen, height, thickness), CFrame.new(c.X, y, c.Z + (HZ + inset)), color, material))
	end
	if endLen > 0 then
		finish(rinkPart(prefix .. "E", folder, Vector3.new(thickness, height, endLen), CFrame.new(c.X + (HX + inset), y, c.Z), color, material))
		finish(rinkPart(prefix .. "W", folder, Vector3.new(thickness, height, endLen), CFrame.new(c.X - (HX + inset), y, c.Z), color, material))
	end
	-- Corners: CornerSegments flat pieces, centered on the arc at CR + inset, long enough that
	-- their outer edges meet.
	local n = R.CornerSegments
	local step = (math.pi / 2) / n
	local length = 2 * (CR + inset + thickness / 2) * math.tan(step / 2)
	for _, corner in { { "NE", 1, -1 }, { "NW", -1, -1 }, { "SE", 1, 1 }, { "SW", -1, 1 } } do
		local sx, sz = corner[2], corner[3]
		local cx, cz = c.X + sx * (HX - CR), c.Z + sz * (HZ - CR)
		for i = 1, n do
			local theta = (i - 0.5) * step
			local dx, dz = sx * math.cos(theta), sz * math.sin(theta) -- outward from the corner's center
			local pos = Vector3.new(cx + dx * (CR + inset), y, cz + dz * (CR + inset))
			local tangent = Vector3.new(-dz, 0, dx)
			local p = rinkPart(prefix .. corner[1] .. i, folder, Vector3.new(length, height, thickness), CFrame.fromMatrix(pos, tangent, Vector3.yAxis), color, material)
			finish(p)
		end
	end
end

-- Half the rink's width (from center, along Z) at x along the length.
local function halfWidthAt(R: any, x: number): number
	local HX, HZ, CR = R.HalfLength, R.HalfWidth, R.CornerRadius
	local ax = math.abs(x - R.Center.X)
	if ax <= HX - CR then
		return HZ
	end
	local dx = ax - (HX - CR)
	return (HZ - CR) + math.sqrt(math.max(CR * CR - dx * dx, 0))
end

-- All the paint on the ice, look only (docs/RINK_LOOK_PLAN.md stage 2). Replaces
-- Workspace.Rink.Markings.
local function buildMarkings(Config: any, rink: Instance): number
	local old = rink:FindFirstChild("Markings")
	if old then
		old:Destroy()
	end
	local marks = Instance.new("Folder")
	marks.Name = "Markings"
	local R = Config.Rink
	local c = R.Center

	-- Merges everything `draw` paints into one part. Roblox stops drawing tiny parts far away,
	-- so circles left in pieces broke up from the other end of the rink.
	local function merged(name: string, draw: () -> ())
		local all = marks
		local pieces = Instance.new("Folder")
		pieces.Parent = workspace
		marks = pieces
		draw()
		marks = all
		local list = pieces:GetChildren() :: { any }
		local first = table.remove(list, 1) :: Part
		local union = first:UnionAsync(list, Enum.CollisionFidelity.Box, Enum.RenderFidelity.Precise)
		union.Name = name
		union.UsePartColor = true
		union.Color = first.Color
		union.Material = Enum.Material.SmoothPlastic
		union.Anchored = true
		union.CanCollide = false
		union.CanQuery = false
		union.CanTouch = false
		union.CastShadow = false
		union.Parent = marks
		pieces:Destroy()
	end

	-- A flat box of paint centered at (x, z), its top at `top` above the ice.
	local function box(name: string, x: number, z: number, sx: number, sz: number, color: Color3, top: number)
		marking(name, marks, Vector3.new(sx, 0.02, sz), CFrame.new(c.X + x, R.IceY + top - 0.01, c.Z + z), color)
	end
	local function dot(name: string, x: number, z: number, radius: number, color: Color3)
		marking(name, marks, Vector3.new(0.02, 2 * radius, 2 * radius), CFrame.new(c.X + x, R.IceY + TOP_CIRCLE - 0.01, c.Z + z) * CFrame.Angles(0, 0, math.pi / 2), color, Enum.PartType.Cylinder)
	end
	-- An arc from angle a0 to a1 (0 = +X, pi/2 = +Z) whose outer edge is at `radius`, made of
	-- short pieces that meet at the outer edge.
	local function arc(name: string, x: number, z: number, radius: number, a0: number, a1: number, color: Color3)
		local n = math.ceil((a1 - a0) * radius / 0.8)
		local step = (a1 - a0) / n
		local mid = radius - LINE / 2
		local len = 2 * radius * math.tan(step / 2)
		for i = 1, n do
			local a = a0 + (i - 0.5) * step
			local pos = Vector3.new(c.X + x + math.cos(a) * mid, R.IceY + TOP_CIRCLE - 0.01, c.Z + z + math.sin(a) * mid)
			marking(name, marks, Vector3.new(LINE, 0.02, len), CFrame.new(pos) * CFrame.Angles(0, -a, 0), color)
		end
	end

	-- Lines across the rink.
	box("CenterLine", 0, 0, 0.8, 2 * R.HalfWidth, RED, TOP_LINE)
	local goalX = R.HalfLength - Config.Goal.LineFromEnd
	for _, sgn in { 1, -1 } do
		local tag = if sgn > 0 then "E" else "W"
		local bx = sgn * R.BlueLineFromCenter
		box("BlueLine" .. tag, bx, 0, 1, 2 * halfWidthAt(R, c.X + bx), BLUE, TOP_LINE)
		-- As wide as the posts and centered on them (Q46): a puck that counts as a goal
		-- (PuckGoal.goalAt: wholly past the posts' back edge) is also wholly past the paint.
		local gx = sgn * goalX
		box("GoalLine" .. tag, gx, 0, 2 * Config.Goal.BarRadius, 2 * (halfWidthAt(R, c.X + gx) - 0.05), RED, TOP_LINE)
	end

	-- Center.
	local CR = R.CircleRadius
	merged("CenterCircle", function()
		arc("Arc", 0, 0, CR, 0, 2 * math.pi, BLUE)
	end)
	dot("CenterDot", 0, 0, 0.6, BLUE)
	-- Referee's crease, at the +Z side boards.
	merged("RefereeCrease", function()
		arc("Arc", 0, R.HalfWidth, R.RefereeCreaseRadius, math.pi, 2 * math.pi, RED)
	end)

	for _, sx in { 1, -1 } do
		for _, sz in { 1, -1 } do
			local z = sz * R.FaceoffFromMiddle
			dot("NeutralDot", sx * (R.BlueLineFromCenter - R.NeutralDotFromBlueLine), z, 0.9, RED)
			-- End zone faceoff circle.
			local x = sx * (goalX - R.FaceoffFromGoalLine)
			dot("FaceoffDot", x, z, 0.9, RED)
			merged("FaceoffCircle", function()
				arc("Arc", x, z, CR, 0, 2 * math.pi, RED)
				for _, hx in { 1, -1 } do
					for _, hz in { 1, -1 } do
						-- Hash marks: two short lines sticking out of the circle on its board side
						-- and its middle side.
						local edge = math.sqrt(CR * CR - 1.5 * 1.5)
						box("HashMark", x + hx * 1.5, z + hz * (edge + 0.8), LINE, 1.7, RED, TOP_CIRCLE)
						-- The four L marks around the dot.
						local lx, lz = 1.9, 0.75
						box("LMark", x + hx * (lx + 1.6), z + hz * lz, 3.2, LINE, RED, TOP_CIRCLE)
						box("LMark", x + hx * (lx + LINE / 2), z + hz * (lz + LINE / 2 + 1.2), LINE, 2.4, RED, TOP_CIRCLE)
					end
				end
			end)
		end
	end

	-- Goalie creases (docs/MATCH_PLAN.md §11, Q49): a blue half disc of Config.Goalie.CreaseRadius
	-- in front of each goal line, outlined in red.
	local radius = Config.Goalie.CreaseRadius
	local lineEdge = Config.Goal.BarRadius
	for _, sgn in { 1, -1 } do
		local tag = if sgn > 0 then "E" else "W"
		local gx = sgn * goalX
		local r = radius - LINE / 2 -- the fill ends under the outline's middle
		local cf = CFrame.new(c.X + gx, R.IceY + TOP_FILL - 0.01, c.Z)
		local tmp = Instance.new("Folder")
		tmp.Parent = workspace
		local disc = marking("Disc", tmp, Vector3.new(0.02, 2 * r, 2 * r), cf * CFrame.Angles(0, 0, math.pi / 2), CREASE_COLOR, Enum.PartType.Cylinder)
		-- Cut away the half in the net, up to the goal line's outer edge.
		local cutter = marking("Cut", tmp, Vector3.new(2 * r, 1, 3 * r), cf * CFrame.new(sgn * (r - lineEdge), 0, 0), CREASE_COLOR)
		local fill = (disc :: Part):SubtractAsync({ cutter })
		fill.Name = "Crease" .. tag
		fill.UsePartColor = true
		fill.Color = CREASE_COLOR
		fill.Material = Enum.Material.SmoothPlastic
		fill.Anchored = true
		fill.CanCollide = false
		fill.CanQuery = false
		fill.CanTouch = false
		fill.CastShadow = false
		fill.Parent = marks
		tmp:Destroy()
		local a0 = if sgn > 0 then math.pi / 2 else -math.pi / 2
		merged("CreaseLine" .. tag, function()
			arc("Arc", gx, 0, radius, a0, a0 + math.pi, RED)
		end)
	end

	for _, p in marks:GetChildren() do
		(p :: BasePart).MaterialVariant = ICE_VARIANT;
		(p :: BasePart).Color = (p :: BasePart).Color:Lerp(ICE_COLOR, PAINT_FADE)
	end
	marks.Parent = rink
	return #marks:GetChildren()
end

local function styleIce(surface: PartOperation)
	local service = game:GetService("MaterialService")
	local variant = service:FindFirstChild(ICE_VARIANT) :: MaterialVariant?
	if not variant then
		local new = Instance.new("MaterialVariant")
		new.Name = ICE_VARIANT
		new.Parent = service
		variant = new
	end
	local v = variant :: MaterialVariant
	v.BaseMaterial = ICE_MATERIAL
	v.StudsPerTile = ICE_STUDS_PER_TILE
	v.ColorMap = ICE_COLOR_MAP
	v.NormalMap = ICE_NORMAL_MAP
	v.RoughnessMap = ICE_ROUGHNESS_MAP
	surface.MaterialVariant = ICE_VARIANT
	surface.Color = ICE_COLOR
	surface.Material = ICE_MATERIAL
	surface.Reflectance = ICE_SHINE
	surface.Transparency = ICE_SEE_THROUGH
end

-- The goals seen in the ice: look only. Run again after changing the goals or boards.
local function buildReflection(Config: any, rink: Instance): number
	local old = rink:FindFirstChild("Reflection")
	if old then
		old:Destroy()
	end
	if ICE_SEE_THROUGH <= 0 then
		return 0
	end
	local iceY = Config.Rink.IceY
	local folder = Instance.new("Folder")
	folder.Name = "Reflection"
	local function flip(v: Vector3): Vector3
		return Vector3.new(v.X, -v.Y, v.Z)
	end
	-- A mirror image isn't a rotation, so one of the part's own axes is flipped back: boards are
	-- the same upside down, and the goal is the same left to right.
	local function mirror(p: BasePart, flipX: boolean): BasePart
		local q = p:Clone()
		q:ClearAllChildren()
		q.Anchored = true
		q.CanCollide = false
		q.CanQuery = false
		q.CanTouch = false
		q.CastShadow = false
		local cf = p.CFrame
		local pos = Vector3.new(cf.X, 2 * iceY - cf.Y, cf.Z)
		local x, y = flip(cf.XVector), flip(cf.YVector)
		q.CFrame = CFrame.fromMatrix(pos, if flipX then -x else x, if flipX then y else -y, flip(cf.ZVector))
		q.Parent = folder
		return q
	end
	local boards = rink:FindFirstChild("Boards") :: Instance
	for _, p in boards:GetChildren() do
		-- Plain walls in the sheet's color: they close the sides off without showing the boards
		-- (the user didn't like the boards reflecting; 2026-12-22).
		local wall = mirror(p :: BasePart, false)
		wall.Color = REFLECTED_SKY
		wall.Material = Enum.Material.Neon
		wall.Reflectance = 0
	end
	local goals = rink:FindFirstChild("Goals") :: Instance
	for _, goal in goals:GetChildren() do
		for _, p in (goal:FindFirstChild("Look") :: Instance):GetChildren() do
			mirror(p :: BasePart, true)
		end
	end
	-- A plain sheet just under the mirrored goals, closing the space off.
	local sky = (rink:FindFirstChild("IceSurface") :: BasePart):Clone()
	sky.Name = "ReflectedSky"
	sky:ClearAllChildren()
	sky.CFrame += Vector3.new(0, -4.3, 0)
	sky.Color = REFLECTED_SKY
	sky.Material = Enum.Material.Neon -- even color, no shadows
	sky.MaterialVariant = ""
	sky.Reflectance = 0
	sky.Transparency = 0
	sky.CastShadow = false
	sky.Parent = folder
	folder.Parent = rink
	return #folder:GetChildren()
end

function RinkBuilder.buildReflection(Config: any): string
	return string.format("%d mirrored parts", buildReflection(Config, workspace:WaitForChild("Rink")))
end

function RinkBuilder.buildMarkings(Config: any): string
	local rink = workspace:WaitForChild("Rink")
	styleIce(rink:FindFirstChild("IceSurface") :: PartOperation)
	return string.format("%d markings", buildMarkings(Config, rink))
end

local function buildGoals(Config: any, rink: Instance): { string }
	local G, R = Config.Goal, Config.Rink
	local BAR = G.BarRadius
	local W = G.Width / 2 + BAR
	local TOP = G.Height + BAR
	local DT, DB = G.TopDepth, G.BaseDepth
	local NT = G.NetThickness
	local look = game:GetService("ServerStorage"):FindFirstChild("GoalModel")
	assert(look, "ServerStorage.GoalModel is missing (docs/RINK_LOOK_PLAN.md)")
	local goals = Instance.new("Folder")
	goals.Name = "Goals"
	goals.Parent = rink
	local report = {}
	for _, info in { { name = "GoalEast", sign = 1 }, { name = "GoalWest", sign = -1 } } do
		local s = info.sign
		local gx = R.Center.X + s * (R.HalfLength - G.LineFromEnd)
		-- goal space (x behind the line, y up, z across) -> world
		local function wp(x: number, y: number, z: number): Vector3
			return Vector3.new(gx + s * x, R.IceY + y, R.Center.Z + z)
		end
		local m = Instance.new("Model")
		m.Name = info.name
		m.Parent = goals
		local function frame(name: string, size: Vector3, cf: CFrame)
			local p = newPart("Part", name, m) :: Part
			p.Shape = Enum.PartType.Cylinder
			p.Size = size
			p.CFrame = cf
			p.Transparency = 1 -- the look model draws it
			p.CastShadow = false
			p.CollisionGroup = "Rink"
		end
		for _, zs in { -W, W } do
			frame(if zs < 0 then "PostLeft" else "PostRight", Vector3.new(TOP, 2 * BAR, 2 * BAR), CFrame.new(wp(0, TOP / 2, zs)) * CFrame.Angles(0, 0, math.pi / 2))
		end
		frame("Crossbar", Vector3.new(2 * W + 2 * BAR, 2 * BAR, 2 * BAR), CFrame.new(wp(0, TOP, 0)) * CFrame.Angles(0, math.pi / 2, 0))
		-- The net's panels are invisible walls that skaters and sticks bump into. What you see
		-- is the look model's strands. (They used to be see-through panels, but overlapping
		-- transparent parts draw badly: flicker and wrong order; 2026-11-29 playtest.)
		local function net(className: string, name: string): BasePart
			local p = newPart(className, name, m)
			p.Transparency = 1
			p.CastShadow = false
			p.CollisionGroup = "Rink"
			return p
		end
		local top = net("Part", "NetTop")
		top.Size = Vector3.new(DT - BAR, NT, 2 * W)
		top.CFrame = CFrame.new(wp((BAR + DT) / 2, TOP, 0))
		local back = net("Part", "NetBack")
		local dx, dy = DB - DT, -TOP
		local len = math.sqrt(dx * dx + dy * dy)
		back.Size = Vector3.new(NT, len, 2 * W)
		local up = Vector3.new(-s * dx / len, -dy / len, 0)
		back.CFrame = CFrame.fromMatrix(wp((DT + DB) / 2, TOP / 2, 0), -up:Cross(Vector3.zAxis).Unit, up)
		for _, zs in { -W, W } do
			local tag = if zs < 0 then "Left" else "Right"
			local blk = net("Part", "NetSide" .. tag)
			blk.Size = Vector3.new(DT - BAR, TOP, NT)
			blk.CFrame = CFrame.new(wp((BAR + DT) / 2, TOP / 2, zs))
			-- The wedge's slope falls from the top-net end to the base end (checked by ray).
			local wedge = net("WedgePart", "NetSide" .. tag .. "Back")
			wedge.Size = Vector3.new(NT, TOP, DB - DT)
			local cpos = wp((DT + DB) / 2, TOP / 2, zs)
			wedge.CFrame = CFrame.fromMatrix(cpos, Vector3.zAxis, Vector3.yAxis, Vector3.new(s, 0, 0))
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Include
			params.FilterDescendantsInstances = { wedge }
			local function heightAt(x: number): number
				local hit = workspace:Raycast(wp(x, TOP + 2, zs), Vector3.new(0, -TOP - 4, 0), params)
				return if hit then hit.Position.Y - R.IceY else -1
			end
			if heightAt(DT + 0.1) < heightAt(DB - 0.1) then
				wedge.CFrame = CFrame.fromMatrix(cpos, -Vector3.zAxis, Vector3.yAxis, Vector3.new(-s, 0, 0))
			end
			table.insert(report, string.format("%s %s net side: %.2f high near the top net, %.2f near the base", info.name, tag, heightAt(DT + 0.1), heightAt(DB - 0.1)))
		end
		-- The look: its pivot is the middle of the goal line on the ice, -Z into the net.
		local model = look:Clone()
		model.Name = "Look"
		model:PivotTo(CFrame.new(wp(0, 0, 0)) * CFrame.Angles(0, -s * math.pi / 2, 0))
		model.Parent = m
	end
	return report
end

-- Replaces only Workspace.Rink.Goals (after changing Config.Goal or the net's look).
function RinkBuilder.buildGoals(Config: any): string
	local rink = workspace:WaitForChild("Rink")
	local old = rink:FindFirstChild("Goals")
	if old then
		old:Destroy()
	end
	local report = buildGoals(Config, rink)
	buildReflection(Config, rink)
	return table.concat(report, "; ")
end

function RinkBuilder.build(Config: any): string
	local R = Config.Rink
	local c = R.Center
	local HX, HZ, CR = R.HalfLength, R.HalfWidth, R.CornerRadius
	local rink = workspace:FindFirstChild("Rink")
	if not rink then
		rink = Instance.new("Model")
		rink.Name = "Rink"
		rink.Parent = workspace
	end
	for _, child in (rink :: Instance):GetChildren() do
		child:Destroy()
	end

	-- Floor the skaters stand on.
	local ice = rinkPart("Ice", rink :: Instance, Vector3.new(2 * HX, 2, 2 * HZ), CFrame.new(c.X, R.IceY - 1, c.Z), ICE_COLOR, Enum.Material.Ice)
	ice.Transparency = 1

	-- Visible ice: a rounded sheet (two boxes + four corner discs, unioned).
	local tmp = Instance.new("Folder")
	tmp.Parent = workspace
	local m = ICE_MARGIN
	local a = newPart("Part", "A", tmp)
	a.Size = Vector3.new(2 * (HX + m), 2, 2 * math.max(HZ - CR, 0.05))
	a.CFrame = CFrame.new(c.X, R.IceY - 1, c.Z)
	local others = {}
	local b = newPart("Part", "B", tmp)
	b.Size = Vector3.new(2 * math.max(HX - CR, 0.05), 2, 2 * (HZ + m))
	b.CFrame = CFrame.new(c.X, R.IceY - 1, c.Z)
	table.insert(others, b)
	for _, s in { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } } do
		local disc = newPart("Part", "D", tmp) :: Part
		disc.Shape = Enum.PartType.Cylinder
		disc.Size = Vector3.new(2, 2 * (CR + m), 2 * (CR + m))
		disc.CFrame = CFrame.new(c.X + s[1] * (HX - CR), R.IceY - 1, c.Z + s[2] * (HZ - CR)) * CFrame.Angles(0, 0, math.pi / 2)
		table.insert(others, disc)
	end
	local surface = a:UnionAsync(others)
	surface.Name = "IceSurface"
	surface.Anchored = true
	surface.UsePartColor = true
	styleIce(surface :: PartOperation)
	surface.CanCollide = false
	surface.CanQuery = false
	surface.CanTouch = false
	surface.Parent = rink
	tmp:Destroy()

	-- Boards and glass.
	local boards = Instance.new("Folder")
	boards.Name = "Boards"
	boards.Parent = rink
	wallRing(R, boards, "Board", R.BoardHeight, R.BoardThickness, R.BoardThickness / 2, 0, BOARD_COLOR, Enum.Material.SmoothPlastic, 0)
	local glass = Instance.new("Folder")
	glass.Name = "Glass"
	glass.Parent = rink
	wallRing(R, glass, "Glass", R.GlassHeight, R.GlassThickness, R.BoardThickness / 2, R.BoardHeight, GLASS_COLOR, Enum.Material.Glass, 0.8)

	local markCount = buildMarkings(Config, rink :: Instance)

	local goalReport = buildGoals(Config, rink :: Instance)
	buildReflection(Config, rink :: Instance)
	return string.format(
		"Rink %d x %d, corners %d: %d boards, %d glass, %d markings, goal lines at x = +-%.1f. %s",
		2 * HX,
		2 * HZ,
		CR,
		#boards:GetChildren(),
		#glass:GetChildren(),
		markCount,
		HX - Config.Goal.LineFromEnd,
		table.concat(goalReport, "; ")
	)
end

return RinkBuilder
