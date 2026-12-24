--!strict
-- SkaterFactory: builds a skater (physics body, puck hitbox and stick). Used for players
-- (PlayerSetup), the server-driven test bot (DevTestHarness) and later the AI goalies, so
-- every skater is built the same way (docs/MULTIPLAYER_PLAN.md).
-- Runs outside the simulation (creates instances only).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local StickSim = require(ReplicatedStorage.Simulation.StickSim)
local StickCosmetics = require(ReplicatedStorage.StickCosmetics)

local SkaterFactory = {}

-- Default spawn: facing -Z, toward center ice.
SkaterFactory.DefaultSpawn = CFrame.new(0, Config.Skater.BodySize.Y / 2 + 0.05, 12)

local function frictionless(density: number): PhysicalProperties
	return PhysicalProperties.new(density, 0, 0.1, 100, 1)
end

local function buildStick(model: Model, rootCFrame: CFrame)
	local S = Config.Stick
	local stick = Instance.new("Model")
	stick.Name = "Stick"

	local blade = Instance.new("Part")
	blade.Name = "Blade"
	blade.Size = S.BladeSize
	blade.Color = Color3.fromRGB(30, 30, 35)
	blade.Material = Enum.Material.SmoothPlastic
	blade.CustomPhysicalProperties = frictionless(S.Density)
	blade.CollisionGroup = "Sticks"
	-- The blade must be the assembly root: the simulation writes the stick's velocities
	-- through it, and under Server Authority only the root part's state replicates. With
	-- the shaft as root, every step reported a false misprediction (Milestone 0 finding).
	blade.RootPriority = 10
	blade.CFrame = rootCFrame * CFrame.new(0, -Config.Skater.BodySize.Y / 2 + 0.2, -3)
	blade.Parent = stick

	-- Shaft: two physics parts (lower shaft + handle), NOT welded (docs/STICK_DESIGN.md
	-- option B2, §13). StickSim places them every step at fixed spots on the line from the
	-- blade's heel toward the hands, so the stick has one length (Reach.StickLength). They hit pucks
	-- and other sticks only: never skaters, and never ice/boards (a shaft that hit the ice
	-- wedged the whole stick in the Milestone 0 spike).
	local hands = StickSim.handAnchor(rootCFrame.Position, 0, Vector2.new(0, 0.5))
	local shaftCF, gripCF = StickSim.shaftTargets(blade.CFrame, hands)
	local function shaftPart(name: string, thickness: number, length: number, color: Color3, cf: CFrame): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = Vector3.new(thickness, thickness, length) -- long axis = Z
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.CustomPhysicalProperties = frictionless(S.ShaftDensity)
		p.CollisionGroup = "Shafts"
		p.CFrame = cf
		p.Parent = stick
		return p
	end
	local shaft = shaftPart("Shaft", S.ShaftThickness, S.ShaftLength, Color3.fromRGB(200, 60, 40), shaftCF)
	local handle = shaftPart("Handle", S.GripThickness, S.GripLength, Color3.fromRGB(35, 35, 40), gripCF)

	-- The player's own stick pieces overlap; they must never push each other.
	for _, pair in { { blade, shaft }, { blade, handle }, { shaft, handle } } do
		local noCollide = Instance.new("NoCollisionConstraint")
		noCollide.Part0 = pair[1]
		noCollide.Part1 = pair[2]
		noCollide.Parent = pair[1]
	end

	local grip = Instance.new("Attachment")
	grip.Name = "Grip"
	grip.Parent = blade

	local drive = Instance.new("AlignPosition")
	drive.Name = "Drive"
	drive.Mode = Enum.PositionAlignmentMode.OneAttachment
	drive.Attachment0 = grip
	-- Must be false: when true, AlignPosition moves the assembly's center of mass (up the
	-- shaft) to the target, which drives the blade ~2 studs off target and into the ice.
	drive.ApplyAtCenterOfMass = false
	drive.MaxForce = 1e6
	drive.MaxVelocity = S.MaxSweepSpeed
	drive.Responsiveness = S.PositionResponsiveness
	drive.Position = blade.Position
	drive.Parent = blade

	local aim = Instance.new("AlignOrientation")
	aim.Name = "Aim"
	aim.Mode = Enum.OrientationAlignmentMode.OneAttachment
	aim.Attachment0 = grip
	aim.MaxTorque = 1e6
	aim.MaxAngularVelocity = S.MaxAngularSpeed
	aim.Responsiveness = S.OrientationResponsiveness
	aim.CFrame = blade.CFrame.Rotation
	aim.Parent = blade

	-- Only one drive method may be active (see Config.Stick.DriveMode).
	local useConstraints = S.DriveMode == "Constraint"
	drive.Enabled = useConstraints
	aim.Enabled = useConstraints

	stick.Parent = model
end

-- A skater: Root (body), Hitbox (puck collider) and Stick. Not parented; the caller sets its
-- identity attributes (UserId for a player, Bot for a server-driven skater) and parents it.
-- goalie = true builds an AI goalie's body (docs/MATCH_PLAN.md §11-13): a puck collider
-- shaped like a goalie (two pads reaching into the ice with a five-hole between them, a
-- narrower body above; see Config.Goalie), and a body so heavy that skaters can't push it.
function SkaterFactory.build(name: string, spawnCFrame: CFrame, goalie: boolean?): Model
	local K = Config.Skater
	local model = Instance.new("Model")
	model.Name = name
	-- How the stick looks (look only, StickCosmetics). Later this comes from the player's
	-- saved loadout.
	model:SetAttribute("StickSkin", StickCosmetics.DefaultId)

	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = K.BodySize
	root.CFrame = spawnCFrame
	root.Color = Color3.fromRGB(40, 90, 200)
	root.Material = Enum.Material.SmoothPlastic
	root.CustomPhysicalProperties = frictionless(if goalie then Config.Goalie.BodyDensity else K.BodyDensity)
	root.CollisionGroup = "Skaters"
	root:SetAttribute("Heading", 0)
	root.RootPriority = 1 -- stays the assembly root (velocities are written through it)
	root.Parent = model
	model.PrimaryPart = root

	-- Puck hitbox (docs/MULTIPLAYER_PLAN.md §8, Q36): the same body for every skater, starting
	-- HitboxClearance above the ice so pucks on the ice slide under skaters while raised
	-- pucks still hit the body. Collides with the puck only (group SkaterHitbox); the Root
	-- above handles ice, boards and other skaters and no longer touches the puck.
	-- One invisible puck-only part welded to the root, spanning local x from x0 to x1 and
	-- local y from y0 to y1 (root space: X = the skater's right, Y = up).
	-- z0/z1 (front/back, -Z is forward) default to the root's own depth.
	local function hitboxPart(name: string, x0: number, x1: number, y0: number, y1: number, z0: number?, z1: number?)
		local zf, zb = z0 or -K.BodySize.Z / 2, z1 or K.BodySize.Z / 2
		local part = Instance.new("Part")
		part.Name = name
		part.Size = Vector3.new(x1 - x0, y1 - y0, zb - zf)
		part.CFrame = root.CFrame * CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (zf + zb) / 2)
		part.Massless = true
		part.Transparency = 1
		part.CanTouch = false
		part.CustomPhysicalProperties = frictionless(K.BodyDensity)
		part.CollisionGroup = "SkaterHitbox"
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = part
		weld.Parent = part
		part.Parent = model
	end
	local top = K.BodySize.Y / 2
	if goalie then
		-- Goalie shape (Config.Goalie, fitted to the look). Heights from the ice, which is this
		-- far below the root's center.
		local G = Config.Goalie
		local ice = -(spawnCFrame.Position.Y - Config.Rink.IceY)
		local floor = ice - 0.05 -- reach just into the ice: nothing slides under the pads
		local span = K.BodySize.X * G.PadSpanScale / 2
		local gap = G.FiveHoleWidth / 2
		hitboxPart("PadLeft", -span, -gap, floor, ice + G.PadHeight)
		hitboxPart("PadRight", gap, span, floor, ice + G.PadHeight)
		for _, box in G.BodyBoxes do
			hitboxPart(box.Name, -box.HalfWidth, box.HalfWidth, ice + box.Bottom, ice + box.Top, box.Front, box.Back)
		end
	else
		hitboxPart("Hitbox", -K.BodySize.X / 2, K.BodySize.X / 2, -top + K.HitboxClearance, top)
	end

	local att = Instance.new("Attachment")
	att.Name = "Center"
	att.Parent = root

	-- Keeps the body upright and facing the heading. Yaw comes from SkaterSim.
	local upright = Instance.new("AlignOrientation")
	upright.Name = "Upright"
	upright.Mode = Enum.OrientationAlignmentMode.OneAttachment
	upright.Attachment0 = att
	upright.MaxTorque = 1e7
	upright.Responsiveness = K.UprightResponsiveness
	upright.CFrame = CFrame.identity
	upright.Parent = root

	buildStick(model, root.CFrame)
	return model
end

-- Teleport a skater (body and stick) to a spot on the ice, standing still, facing `heading`
-- (0 = -Z; -pi/2 = +X). Server only, outside the simulation: faceoffs (MatchServer) and
-- tests (DevTestHarness). Each machine sees it as one correction, drawn as a snap.
function SkaterFactory.place(model: Model, position: Vector3, heading: number)
	local root = model:FindFirstChild("Root") :: BasePart
	local blade = (model:FindFirstChild("Stick") :: Model):FindFirstChild("Blade") :: BasePart
	local yaw = CFrame.Angles(0, heading, 0)
	local upright = root:FindFirstChild("Upright") :: AlignOrientation
	root:SetAttribute("Heading", heading)
	root:SetAttribute("TurnVel", 0)
	-- Placed skaters are standing: end any knockdown (Simulation.Checking).
	root:SetAttribute("DownFrames", 0)
	upright.Enabled = true
	upright.Responsiveness = Config.Skater.UprightResponsiveness
	upright.CFrame = yaw
	root.CFrame = CFrame.new(position) * yaw
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	-- The stick's shaft pieces follow the blade on the next step (StickSim).
	blade.CFrame = CFrame.new(position + yaw.LookVector * 3 - Vector3.new(0, 2.6, 0)) * yaw
	blade.AssemblyLinearVelocity = Vector3.zero
	blade.AssemblyAngularVelocity = Vector3.zero
end

-- The first of these spots that's out of everyone's way: Config.Lobby.ClearRadius from every
-- skater and the puck, and from where they'll be over the next second. If none is, the one with
-- the most room. `ignore` is the skater being placed.
function SkaterFactory.clearSpot(spots: { Vector3 }, ignore: Model?): Vector3
	local movers: { BasePart } = {}
	local skaters = workspace:FindFirstChild("Skaters")
	for _, m in if skaters then skaters:GetChildren() else {} do
		local root = m:FindFirstChild("Root")
		if m ~= ignore and root and root:IsA("BasePart") then
			table.insert(movers, root)
		end
	end
	local puck = workspace:FindFirstChild("Puck")
	if puck and puck:IsA("BasePart") then
		table.insert(movers, puck)
	end
	local extras = workspace:FindFirstChild("PracticePucks")
	for _, p in if extras then extras:GetChildren() else {} do
		if p:IsA("BasePart") then
			table.insert(movers, p)
		end
	end
	local flat = Vector3.new(1, 0, 1)
	local best, bestRoom = spots[1], -1
	for _, spot in spots do
		local room = math.huge
		for _, p in movers do
			local path = p.AssemblyLinearVelocity * flat -- one second of travel
			local to = (spot - p.Position) * flat
			local along = if path.Magnitude > 0.1 then math.clamp(to:Dot(path) / path:Dot(path), 0, 1) else 0
			room = math.min(room, (to - path * along).Magnitude)
		end
		if room >= Config.Lobby.ClearRadius then
			return spot
		end
		if room > bestRoom then
			best, bestRoom = spot, room
		end
	end
	return best
end

-- Root height for a skater standing on the ice.
SkaterFactory.StandY = Config.Skater.BodySize.Y / 2 + 0.05

return SkaterFactory
