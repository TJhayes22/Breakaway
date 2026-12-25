--!strict
-- SkaterLooks: draws how every skater looks (docs/SKATER_LOOK_PLAN.md). Client only.
--
-- The physics body (Root, its hitboxes, the stick) is untouched. This script hides the Root
-- box on this screen (LocalTransparencyModifier) and draws a look-only body on top: a
-- floating player (hockey helmet with visor, head and face, striped jersey, short pants;
-- docs/CHARACTER_PLAN.md) cloned from ReplicatedStorage.SkaterParts, plus a soft shadow on
-- the ice and a name tag. The look
-- parts are anchored, can't collide, be hit or be queried, are never welded to the body and
-- are never replicated, so they can't change collisions, prediction or anything on the
-- server. Every frame they're moved onto the Root's drawn pose (eased after corrections,
-- like the sticks).
--
-- Template: ReplicatedStorage.SkaterParts.Skater, a Model whose invisible PrimaryPart
-- "Origin" stands where the Root's center is (front = -Z). Each piece is a MeshPart from the
-- Blender body (tools/blender/export_character.py, one mesh per paint slot) and keeps its
-- offset from Origin. Its "Paint" attribute says how it's colored here: a kit key (Jersey,
-- Pants, Hem, Wide, Thin, Collar, Shell, Trim) takes the color from the skater's team kit
-- (Config.Look.Kits, by the skater's "Team" attribute); Skin and Face take the
-- skater's own skin color ("Skin" attribute, SkinTone; the face is a picture over it, "Face"
-- attribute, FaceArt); Dark, Metal and Glass are the same for everyone. Its "Slot" attribute names
-- the cosmetic slot it belongs to (Jersey, Pants, Head, Face, Helmet); later cosmetics swap a
-- slot's pieces or colors.
--
-- Name and numbers (docs/CHARACTER_PLAN.md §18): four invisible plates ride with the body
-- (back name, back number, both shoulders), each with a SurfaceGui that JerseyLettering fills
-- from the skater's JerseyName / JerseyNumber attributes (set by JerseyService) in the kit's
-- text colors. They're redrawn when those attributes or the team change.
--
-- Motion (§20): SkaterPose crouches the body while carving, leans it while sprinting, tucks
-- it in the air and squashes it on landing, from the Root's attributes.
--
-- Your own body is built too but hidden on your screen (the camera is inside it); the goal
-- replay records it and shows it.
--
-- Goalies (§21) are drawn from ReplicatedStorage.SkaterParts.Goalie: the skater's body
-- crouched low over wide leg pads, with a caged mask. The crouch is baked into the pieces,
-- so goalies get their own small motion (GoaliePose, §25) instead of SkaterPose; their lettering is placed on the leaned back
-- (Config.Look.GoalieCrouch), and they have no name tag.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Config)
local SkinTone = require(ReplicatedStorage.SkinTone)
local CorrectionSmoothing = require(script.Parent:WaitForChild("CorrectionSmoothing"))
local JerseyLettering = require(script.Parent:WaitForChild("JerseyLettering"))
local FaceArt = require(script.Parent:WaitForChild("FaceArt"))
local SkaterPose = require(script.Parent:WaitForChild("SkaterPose"))
local GoaliePose = require(script.Parent:WaitForChild("GoaliePose"))
local MyPuck = require(script.Parent:WaitForChild("MyPuck"))

local L = Config.Look
local J = L.Jersey
local ICE_Y = Config.Rink.IceY
local localPlayer = Players.LocalPlayer
local skaterFolder = workspace:WaitForChild("Skaters")
local skaterParts = ReplicatedStorage:WaitForChild("SkaterParts")
local skaterTemplate = skaterParts:WaitForChild("Skater") :: Model
local goalieTemplate = skaterParts:WaitForChild("Goalie") :: Model

local lookFolder = Instance.new("Folder")
lookFolder.Name = "SkaterLooks"
lookFolder.Parent = workspace

type Piece = { part: BasePart, offset: CFrame, group: SkaterPose.Group }
type Plate = { gui: SurfaceGui, area: Vector2, field: "Name" | "Number", height: number, maxWidth: number }
type Look = {
	model: Model,
	root: BasePart,
	pieces: { Piece },
	kitParts: { BasePart },
	plates: { Plate },
	shadow: BasePart,
	smoother: CorrectionSmoothing.Smoother,
	pose: SkaterPose.State?, -- nil for goalies (crouch baked in)
	goaliePose: GoaliePose.State?, -- goalies only
	conns: { RBXScriptConnection },
}

local looks: { [Model]: Look } = {}

local function lookOnly(p: BasePart)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
end

-- Colors one piece by its Paint attribute. Kit pieces are listed so a team change can
-- recolor them (the kit's color is set by recolor in build, the skin's and the face by dressHead).
local function paint(p: BasePart, kitParts: { BasePart })
	local kind = p:GetAttribute("Paint")
	p.Material = Enum.Material.SmoothPlastic
	if kind == "Face" then
		return
	end
	if p:IsA("MeshPart") then
		p.TextureID = ""
	end
	if kind == "Skin" then
		return
	elseif kind == "Dark" then
		p.Color = L.Dark
	elseif kind == "Metal" then
		p.Color = L.Metal
		p.Material = Enum.Material.Metal
	elseif kind == "Glass" then
		p.Color = L.GlassColor
		p.Material = Enum.Material.Glass
		p.Transparency = L.GlassTransparency
	else
		table.insert(kitParts, p)
	end
end

-- An invisible plate for jersey text: `center` is above the ice / from the body's center,
-- `size` its width and height in studs, `face` the side the text is on.
local function makePlate(name: string, center: Vector3, size: Vector2, face: Enum.NormalId, rootY: number, mine: boolean): (BasePart, CFrame, SurfaceGui)
	local p = Instance.new("Part")
	p.Name = name
	p.Transparency = 1
	p.CastShadow = false
	-- Thin along the side the text faces.
	p.Size = if face == Enum.NormalId.Back then Vector3.new(size.X, size.Y, 0.02) else Vector3.new(0.02, size.Y, size.X)
	lookOnly(p)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = J.PixelsPerStud
	gui.LightInfluence = 1
	gui.ClipsDescendants = false
	gui.Enabled = not mine -- your own body is hidden (the replay's copies turn it back on)
	gui.Parent = p
	return p, CFrame.new(center.X, center.Y - rootY, center.Z), gui
end

local function displayName(skater: Model): string
	local userId = skater:GetAttribute("UserId")
	if typeof(userId) == "number" then
		local player = Players:GetPlayerByUserId(userId)
		if player then
			return player.DisplayName
		end
	end
	return skater.Name
end

local function build(skater: Model, root: BasePart): Look
	local mine = skater:GetAttribute("UserId") == localPlayer.UserId
	local goalie = skater:GetAttribute("Goalie") == true
	local template = if goalie then goalieTemplate else skaterTemplate
	local model = Instance.new("Model")
	model.Name = skater.Name
	local origin = (template.PrimaryPart :: BasePart).CFrame
	local pieces: { Piece } = {}
	local kitParts: { BasePart } = {}
	local top = 0 -- highest point of the body above the Root's center (for the name tag)
	local head: BasePart? = nil
	for _, src in template:GetChildren() do
		if src:IsA("BasePart") and src ~= template.PrimaryPart then
			local p = src:Clone()
			lookOnly(p)
			paint(p, kitParts)
			local offset = origin:ToObjectSpace(src.CFrame)
			top = math.max(top, offset.Position.Y + src.Size.Y / 2)
			if src:GetAttribute("Slot") == "Head" then
				head = p
			end
			p.Parent = model
			table.insert(pieces, { part = p, offset = offset, group = SkaterPose.groupOf(src.Name) })
		end
	end

	-- Name and number plates, centered on the surface they show on (text 0.01 stud off it).
	local plates: { Plate } = {}
	local rootY = origin.Position.Y - ICE_Y
	-- Goalies: the plates ride the baked crouch (dropped, then leaned around the dropped hip).
	local crouch = CFrame.identity
	if goalie then
		local hip = L.Pose.HipY - L.GoalieCrouch.Drop - rootY
		crouch = CFrame.new(0, hip, 0) * CFrame.Angles(-math.rad(L.GoalieCrouch.Lean), 0, 0) * CFrame.new(0, -hip - L.GoalieCrouch.Drop, 0)
	end
	local at = if goalie then L.GoalieJersey else J -- where the text sits on this body
	local back = at.BackZ -- a 0.02-thick plate centered on the surface: its Back face (+Z) is 0.01 out
	local specs = {
		{ "NamePlate", Vector3.new(0, at.NameY, back), Vector2.new(J.NameMaxWidth + 0.1, J.NameHeight * 2), Enum.NormalId.Back, "Name", J.NameHeight, J.NameMaxWidth },
		{ "NumberPlate", Vector3.new(0, at.NumberY, back), Vector2.new(J.NumberMaxWidth + 0.1, J.NumberHeight * 1.5), Enum.NormalId.Back, "Number", J.NumberHeight, J.NumberMaxWidth },
		{ "ShoulderRight", Vector3.new(at.ShoulderX, at.ShoulderY, 0), Vector2.new(J.ShoulderMaxWidth + 0.1, J.ShoulderHeight * 1.6), Enum.NormalId.Right, "Number", J.ShoulderHeight, J.ShoulderMaxWidth },
		{ "ShoulderLeft", Vector3.new(-at.ShoulderX, at.ShoulderY, 0), Vector2.new(J.ShoulderMaxWidth + 0.1, J.ShoulderHeight * 1.6), Enum.NormalId.Left, "Number", J.ShoulderHeight, J.ShoulderMaxWidth },
	}
	for _, spec in specs do
		local part, offset, gui = makePlate(spec[1], spec[2], spec[3], spec[4], rootY, mine)
		if spec[4] ~= Enum.NormalId.Back then
			-- The sleeves angle out: lean the shoulder numbers back with them.
			local side = if spec[4] == Enum.NormalId.Right then 1 else -1
			offset *= CFrame.Angles(0, 0, side * math.rad(at.ShoulderTilt))
		end
		part.Parent = model
		table.insert(pieces, { part = part, offset = crouch * offset, group = "Torso" })
		table.insert(plates, {
			gui = gui,
			area = spec[3] * J.PixelsPerStud,
			field = spec[5],
			height = spec[6] * J.PixelsPerStud,
			maxWidth = spec[7] * J.PixelsPerStud,
		})
	end

	-- Soft round shadow on the ice (moved under the Root every frame).
	local shadow = Instance.new("Part")
	shadow.Name = "Shadow"
	shadow.Shape = Enum.PartType.Cylinder
	shadow.Size = Vector3.new(0.02, 2 * L.ShadowRadius, 2 * L.ShadowRadius)
	shadow.Color = Color3.new(0, 0, 0)
	shadow.Material = Enum.Material.SmoothPlastic
	shadow.Transparency = L.ShadowTransparency
	shadow.CastShadow = false
	lookOnly(shadow)
	shadow.Parent = model

	-- Name tag over other skaters (never your own, never a goalie).
	if not mine and not goalie and head and not skater:GetAttribute("Preview") then
		local tag = Instance.new("BillboardGui")
		tag.Name = "NameTag"
		tag.Size = UDim2.fromOffset(160, 24)
		tag.MaxDistance = L.NameTagMaxDistance
		tag.LightInfluence = 0
		tag.Adornee = head
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextSize = 16
		label.TextColor3 = Color3.new(1, 1, 1)
		label.TextStrokeTransparency = 0.4
		label.Text = displayName(skater)
		label.Parent = tag
		tag.Parent = head
		-- Sit NameTagHeight above the body's top (the offset is from the head's center).
		local headOffset = origin:ToObjectSpace((template:FindFirstChild(head.Name) :: BasePart).CFrame).Position.Y
		tag.StudsOffsetWorldSpace = Vector3.new(0, top - headOffset + L.NameTagHeight, 0)
	end

	if mine then
		-- Hidden on your own screen; the replay's copies show it.
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				d.LocalTransparencyModifier = 1
			end
		end
	end

	model.Parent = lookFolder
	root.LocalTransparencyModifier = 1

	local look: Look = {
		model = model,
		root = root,
		pieces = pieces,
		kitParts = kitParts,
		plates = plates,
		shadow = shadow,
		smoother = CorrectionSmoothing.new(L.MaxSmoothOffset),
		pose = if goalie then nil else SkaterPose.new(rootY),
		goaliePose = if goalie then GoaliePose.new(rootY) else nil,
		conns = {},
	}
	-- The kit comes from the skater's team (MatchServer sets the "Team" attribute); the text
	-- from JerseyName / JerseyNumber (JerseyService).
	local function kitOf(): { [string]: any }
		local team = skater:GetAttribute("Team")
		return L.Kits[if typeof(team) == "string" and L.Kits[team] then team else L.DefaultKit]
	end
	local function letter()
		local kit = kitOf()
		local name = skater:GetAttribute("JerseyName")
		local number = skater:GetAttribute("JerseyNumber")
		for _, plate in plates do
			local text = if plate.field == "Name" then name else number
			JerseyLettering.draw(plate.gui, plate.area, if typeof(text) == "string" then text else "", {
				capHeight = plate.height,
				maxWidth = plate.maxWidth,
				squeezeMin = J.NameSqueezeMin,
				fill = kit.Text,
				outline = kit.Outline,
			})
		end
	end
	local function recolor()
		local kit = kitOf()
		for _, p in kitParts do
			p.Color = kit[p:GetAttribute("Paint") :: string] or kit.Jersey
		end
		letter()
	end
	recolor()
	-- Goalies have neither attribute: the default face and skin.
	local function dressHead()
		local color = SkinTone.color(skater:GetAttribute("Skin"))
		for _, piece in pieces do
			local kind = piece.part:GetAttribute("Paint")
			if kind == "Skin" or kind == "Face" then
				piece.part.Color = color
			end
			if kind == "Face" then
				FaceArt.wear(piece.part, skater:GetAttribute("Face"))
			end
		end
	end
	dressHead()
	table.insert(look.conns, skater:GetAttributeChangedSignal("Skin"):Connect(dressHead))
	table.insert(look.conns, skater:GetAttributeChangedSignal("Face"):Connect(dressHead))
	table.insert(look.conns, skater:GetAttributeChangedSignal("Team"):Connect(recolor))
	table.insert(look.conns, skater:GetAttributeChangedSignal("JerseyName"):Connect(letter))
	table.insert(look.conns, skater:GetAttributeChangedSignal("JerseyNumber"):Connect(letter))
	return look
end

local function drop(skater: Model)
	local look = looks[skater]
	if look then
		for _, c in look.conns do
			c:Disconnect()
		end
		look.model:Destroy()
		if look.root.Parent and skater:GetAttribute("UserId") ~= localPlayer.UserId then
			look.root.LocalTransparencyModifier = 0
		end
		looks[skater] = nil
	end
end

local function track(skater: Instance)
	if not (L.Enabled and skater:IsA("Model")) then
		return
	end
	local root = skater:WaitForChild("Root", 10)
	if not (root and root:IsA("BasePart") and skater.Parent) or looks[skater] then
		return
	end
	looks[skater] = build(skater, root)
	skater.AncestryChanged:Connect(function()
		if not skater:IsDescendantOf(workspace) then
			drop(skater)
		end
	end)
end

-- The Customize screen's display-only skater is drawn the same way (CustomizeScreen).
task.spawn(function()
	workspace:WaitForChild("PreviewSkaters", math.huge).ChildAdded:Connect(track)
end)
skaterFolder.ChildAdded:Connect(track)
for _, child in skaterFolder:GetChildren() do
	task.spawn(track, child)
end

-- Every frame: each body onto its Root's drawn pose, moved by its crouch / lean / jump pose
-- (SkaterPose), the shadow on the ice under it.
local parts: { BasePart } = {}
local cframes: { CFrame } = {}
local SHADOW_TILT = CFrame.Angles(0, 0, math.pi / 2) -- the cylinder's axis (X) points up
RunService:BindToRenderStep("SkaterLooks", Enum.RenderPriority.Last.Value, function(dt: number)
	table.clear(parts)
	table.clear(cframes)
	for _, look in looks do
		local root = look.root
		local drawn = look.smoother:update(root.CFrame, root.AssemblyLinearVelocity, root.AssemblyAngularVelocity, dt)
		local legs, torso, head = drawn, drawn, drawn
		if look.pose then
			legs, torso, head = SkaterPose.step(look.pose, root, dt)
			legs, torso, head = drawn * legs, drawn * torso, drawn * head
		elseif look.goaliePose then
			torso, head = GoaliePose.step(look.goaliePose, root, drawn, MyPuck.watchedBy(root), dt)
			torso, head = drawn * torso, drawn * head
		end
		for _, piece in look.pieces do
			local group = piece.group
			table.insert(parts, piece.part)
			table.insert(cframes, (if group == "Torso" then torso elseif group == "Head" then head else legs) * piece.offset)
		end
		local p = drawn.Position
		table.insert(parts, look.shadow)
		table.insert(cframes, CFrame.new(p.X, ICE_Y + 0.035, p.Z) * SHADOW_TILT)
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
