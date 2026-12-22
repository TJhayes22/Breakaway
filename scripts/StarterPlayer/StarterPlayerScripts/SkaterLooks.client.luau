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
-- (Config.Look.Kits, by the skater's "Team" attribute); Skin, Face (skin color under its
-- face texture), Dark, Metal and Glass are the same for everyone. Its "Slot" attribute names
-- the cosmetic slot it belongs to (Jersey, Pants, Head, Face, Helmet); later cosmetics swap a
-- slot's pieces or colors.
--
-- Your own body is built too but hidden on your screen (the camera is inside it); the goal
-- replay records it and shows it. Goalies keep their box for now (their pieces come later,
-- SKATER_LOOK_PLAN.md stage 5), so their pads stay readable.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Config)
local CorrectionSmoothing = require(script.Parent:WaitForChild("CorrectionSmoothing"))

local L = Config.Look
local ICE_Y = Config.Rink.IceY
local localPlayer = Players.LocalPlayer
local skaterFolder = workspace:WaitForChild("Skaters")
local template = ReplicatedStorage:WaitForChild("SkaterParts"):WaitForChild("Skater") :: Model

local lookFolder = Instance.new("Folder")
lookFolder.Name = "SkaterLooks"
lookFolder.Parent = workspace

type Piece = { part: BasePart, offset: CFrame }
type Look = {
	model: Model,
	root: BasePart,
	pieces: { Piece },
	kitParts: { BasePart },
	shadow: BasePart,
	smoother: CorrectionSmoothing.Smoother,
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
-- recolor them (the kit's color is set by recolor in build).
local function paint(p: BasePart, kitParts: { BasePart })
	local kind = p:GetAttribute("Paint")
	p.Material = Enum.Material.SmoothPlastic
	if kind == "Face" then
		p.Color = L.Skin -- shows through the face texture's clear parts
		return
	end
	if p:IsA("MeshPart") then
		p.TextureID = ""
	end
	if kind == "Skin" then
		p.Color = L.Skin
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
			table.insert(pieces, { part = p, offset = offset })
		end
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

	-- Name tag over other skaters (never your own).
	if not mine and head then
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
		shadow = shadow,
		smoother = CorrectionSmoothing.new(L.MaxSmoothOffset),
		conns = {},
	}
	-- The kit comes from the skater's team (MatchServer sets the "Team" attribute).
	local function recolor()
		local team = skater:GetAttribute("Team")
		local kit = L.Kits[if typeof(team) == "string" and L.Kits[team] then team else L.DefaultKit]
		for _, p in kitParts do
			p.Color = kit[p:GetAttribute("Paint") :: string] or kit.Jersey
		end
	end
	recolor()
	table.insert(look.conns, skater:GetAttributeChangedSignal("Team"):Connect(recolor))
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
	if skater:GetAttribute("Goalie") == true then
		return -- goalies keep their box for now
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

skaterFolder.ChildAdded:Connect(track)
for _, child in skaterFolder:GetChildren() do
	task.spawn(track, child)
end

-- Every frame: each body onto its Root's drawn pose, the shadow on the ice under it.
local parts: { BasePart } = {}
local cframes: { CFrame } = {}
local SHADOW_TILT = CFrame.Angles(0, 0, math.pi / 2) -- the cylinder's axis (X) points up
RunService:BindToRenderStep("SkaterLooks", Enum.RenderPriority.Last.Value, function(dt: number)
	table.clear(parts)
	table.clear(cframes)
	for _, look in looks do
		local root = look.root
		local drawn = look.smoother:update(root.CFrame, root.AssemblyLinearVelocity, root.AssemblyAngularVelocity, dt)
		for _, piece in look.pieces do
			table.insert(parts, piece.part)
			table.insert(cframes, drawn * piece.offset)
		end
		local p = drawn.Position
		table.insert(parts, look.shadow)
		table.insert(cframes, CFrame.new(p.X, ICE_Y + 0.035, p.Z) * SHADOW_TILT)
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
