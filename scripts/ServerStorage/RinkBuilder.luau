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
--   Markings    center line, center dot, blue lines, goal lines, creases
--   Goals       GoalEast / GoalWest: invisible posts, crossbar and net walls (what skaters
--               bump into) plus "Look", a copy of ServerStorage.GoalModel (what you see:
--               tools/blender/build_goal.py, docs/RINK_LOOK_PLAN.md)
--
-- Creases only (after changing Config.Goalie.CreaseRadius), without rebuilding the rest:
--   print(require(game.ServerStorage.RinkBuilder:Clone()).buildCreases(cfg))
-- Goals only (after changing Config.Goal or the net's look):
--   print(require(game.ServerStorage.RinkBuilder:Clone()).buildGoals(cfg))

local RinkBuilder = {}

local BOARD_COLOR = Color3.fromRGB(250, 250, 250)
local GLASS_COLOR = Color3.fromRGB(200, 230, 255)
local ICE_COLOR = Color3.fromRGB(235, 245, 255)
local RED = Color3.fromRGB(200, 30, 30)
local BLUE = Color3.fromRGB(30, 70, 200)
local CREASE_COLOR = Color3.fromRGB(150, 200, 245)
local CREASE_STRIP = 0.25 -- width of the strips the crease half circle is painted with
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

-- The goalie crease (docs/MATCH_PLAN.md §11, Q49): a light blue half circle of radius
-- Config.Goalie.CreaseRadius in front of each goal line, look only. Painted as thin strips
-- running out from the goal line's outer edge, just under the line paint. Replaces any
-- existing crease parts in `marks`.
local function buildCreases(Config: any, marks: Instance): number
	for _, child in marks:GetChildren() do
		if child.Name:sub(1, 6) == "Crease" then
			child:Destroy()
		end
	end
	local R = Config.Rink
	local c = R.Center
	local radius = Config.Goalie.CreaseRadius
	local lineEdge = Config.Goal.BarRadius -- start at the goal line paint's outer edge
	local y = R.IceY + 0.01 - 0.001
	local n = 0
	for _, sgn in { 1, -1 } do
		local tag = if sgn > 0 then "E" else "W"
		local gx = c.X + sgn * (R.HalfLength - Config.Goal.LineFromEnd)
		local strips = math.floor(2 * radius / CREASE_STRIP + 0.5)
		for i = 0, strips - 1 do
			local z = -radius + (i + 0.5) * CREASE_STRIP
			local reach = math.sqrt(math.max(0, radius * radius - z * z))
			if reach > lineEdge + 0.02 then
				local len = reach - lineEdge
				local x = gx - sgn * (lineEdge + len / 2) -- out of the net is -sgn
				marking("Crease" .. tag, marks, Vector3.new(len, 0.018, CREASE_STRIP), CFrame.new(x, y, c.Z + z), CREASE_COLOR)
				n += 1
			end
		end
	end
	return n
end

function RinkBuilder.buildCreases(Config: any): string
	local marks = workspace:WaitForChild("Rink"):WaitForChild("Markings")
	return string.format("%d crease strips", buildCreases(Config, marks))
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
	return table.concat(buildGoals(Config, rink), "; ")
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
	surface.Color = ICE_COLOR
	surface.Material = Enum.Material.Ice
	surface.UsePartColor = true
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

	-- Markings, painted just above the ice.
	local marks = Instance.new("Folder")
	marks.Name = "Markings"
	marks.Parent = rink
	local y = R.IceY + 0.01
	marking("CenterLine", marks, Vector3.new(0.6, 0.02, 2 * HZ), CFrame.new(c.X, y, c.Z), RED)
	marking("CenterDot", marks, Vector3.new(0.022, 2, 2), CFrame.new(c.X, y + 0.001, c.Z) * CFrame.Angles(0, 0, math.pi / 2), BLUE, Enum.PartType.Cylinder)
	for _, sgn in { 1, -1 } do
		local tag = if sgn > 0 then "E" else "W"
		local bx = c.X + sgn * R.BlueLineFromCenter
		marking("BlueLine" .. tag, marks, Vector3.new(1, 0.02, 2 * halfWidthAt(R, bx)), CFrame.new(bx, y, c.Z), BLUE)
		local gx = c.X + sgn * (HX - Config.Goal.LineFromEnd)
		-- As wide as the posts and centered on them (Q46): a puck that counts as a goal
		-- (PuckGoal.goalAt: wholly past the posts' back edge) is also wholly past the paint.
		marking("GoalLine" .. tag, marks, Vector3.new(2 * Config.Goal.BarRadius, 0.02, 2 * (halfWidthAt(R, gx) - 0.05)), CFrame.new(gx, y, c.Z), RED)
	end

	buildCreases(Config, marks)

	local goalReport = buildGoals(Config, rink :: Instance)
	return string.format(
		"Rink %d x %d, corners %d: %d boards, %d glass, %d markings, goal lines at x = +-%.1f. %s",
		2 * HX,
		2 * HZ,
		CR,
		#boards:GetChildren(),
		#glass:GetChildren(),
		#marks:GetChildren(),
		HX - Config.Goal.LineFromEnd,
		table.concat(goalReport, "; ")
	)
end

return RinkBuilder
