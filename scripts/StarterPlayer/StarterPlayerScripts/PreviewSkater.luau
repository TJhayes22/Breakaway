--!strict
-- PreviewSkater (client only): a display-only skater, or only its stick, in
-- workspace.PreviewSkaters. SkaterLooks and StickVisuals draw it with the same code as on the ice,
-- from the same attributes; the simulation never knows about it. Used by the Customize screen and
-- the pack opening.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local StickSim = require(ReplicatedStorage.Simulation.StickSim)

local PreviewSkater = {}

local folder = Instance.new("Folder")
folder.Name = "PreviewSkaters"
folder.Parent = workspace

function PreviewSkater.still(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Parent = parent
	return p
end
local still = PreviewSkater.still

-- Standing on `at`, in the pose a skater stands in on the ice. `look` holds its attributes
-- (StickSkin, HandleTape, BladeTape, JerseyName ...).
function PreviewSkater.build(name: string, at: Vector3, look: { [string]: any }, stickOnly: boolean?): Model
	local gray = Color3.fromRGB(150, 160, 175)
	local m = Instance.new("Model")
	m.Name = name
	m:SetAttribute("Preview", true)
	m:SetAttribute("Team", "Plain") -- Config.Look.Kits.Plain
	for attribute, value in look do
		m:SetAttribute(attribute, value)
	end
	local size = Config.Skater.BodySize
	local center = at + Vector3.new(0, size.Y / 2 + 0.05, 0)
	if not stickOnly then
		still(m, "Root", size, CFrame.new(center), gray)
	end
	local stick = Instance.new("Model")
	stick.Name = "Stick"
	local S = Config.Stick
	local pose = StickSim.computePose(center, 0, Vector2.new(0.2, 0.35), 0)
	local shaft, grip = StickSim.shaftTargets(pose.blade, pose.toward, pose.tilt, pose.free, pose.shoulder)
	still(stick, "Blade", S.BladeSize, pose.blade, gray)
	still(stick, "Shaft", Vector3.new(S.ShaftThickness, S.ShaftThickness, S.ShaftLength), shaft, gray)
	still(stick, "Handle", Vector3.new(S.GripThickness, S.GripThickness, S.GripLength), grip, gray)
	stick.Parent = m
	m.Parent = folder
	return m
end

return PreviewSkater
