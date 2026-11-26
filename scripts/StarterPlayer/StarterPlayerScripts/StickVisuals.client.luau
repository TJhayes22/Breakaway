--!strict
-- StickVisuals: draws how every stick looks (docs/STICK_LOOK_PLAN.md). Client only.
--
-- The physical stick (Blade, Shaft, Handle: built by PlayerSetup, moved by StickSim, hit by
-- the contact math) is untouched. This script only hides it on this screen
-- (LocalTransparencyModifier) and draws a look model on top: plain anchored parts that are
-- never welded to it, can't collide or be hit, and are moved onto the physical parts every
-- frame. So the look can't change collisions, prediction or anything on the server.
--
-- The physical shaft is two telescoping pieces (Shaft + Handle, STICK_DESIGN.md §10.4) on
-- one line from the heel to the butt. The look draws ONE shaft along that line, re-sized
-- every frame from the heel to the butt end, with the neck, grip tape and knob riding it,
-- so the stick reads as a single solid piece: no step where the pieces overlap, and the
-- lower piece (which can reach up to ~0.9 studs past the butt when the stick is pulled in)
-- never shows through the knob.
--
-- Pieces are sized from Config.Stick, so the look matches the physics, and any piece can
-- later be replaced by a mesh of the same size. Colors and materials come from the
-- skater's skin (StickCosmetics, "StickSkin" attribute on the skater model).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local StickCosmetics = require(ReplicatedStorage.StickCosmetics)
local CorrectionSmoothing = require(script.Parent.CorrectionSmoothing)

local S = Config.Stick
local skaterFolder = workspace:WaitForChild("Skaters")

-- Shape constants (studs). Everything stays within 0.02 of the physical parts' surfaces
-- where a puck can touch them.
local TOE_ROUND = 0.12 -- radius of the rounded top corner at the toe (above a flat puck)
-- Tape sits this much proud of what it wraps. Part positions are rounded by a few
-- thousandths of a stud, independently per part, so 0.01 could touch and flicker.
local TAPE_PAD = 0.015
local TAPE_INSET = 0.18 -- blade tape stops this far from the heel and the toe
-- One thickness for the whole drawn shaft: between the physical shaft (0.12) and handle (0.15).
local SHAFT_THICKNESS = 0.13
local HOSEL_LENGTH = 0.4 -- the blade-coloured neck at the bottom of the shaft
local HOSEL_PAD = 0.015
local GRIP_TAPE_LENGTH = 1.4 -- grip tape along the top of the shaft
local KNOB_LENGTH = 0.12
local KNOB_PAD = 0.025
-- The neck and the knob stick out this far past the shaft's ends, so no two end faces lie
-- in the same plane (shared planes flicker: z-fighting).
local END_OVERHANG = 0.015
local MARK_FROM_HEEL = 0.85 -- the brand mark's center, measured up the shaft from the heel
local MARK_LENGTH = 0.85 -- the brand mark's length along the shaft
local GRAPHIC_PPS = 200 -- SurfaceGui pixels per stud

local lookFolder = Instance.new("Folder")
lookFolder.Name = "StickLooks"
lookFolder.Parent = workspace

-- A piece fixed to one physical part.
type Piece = { part: BasePart, phys: BasePart, offset: CFrame }
-- A piece fixed to the drawn shaft: its center sits `center` studs in from the heel end
-- (atHeel) or from the butt end.
type ShaftPiece = { part: BasePart, atHeel: boolean, center: number }
type Look = {
	model: Model,
	pieces: { Piece },
	shaftLook: BasePart, -- the one drawn shaft, re-sized every frame
	onShaft: { ShaftPiece },
	shaftPhys: BasePart,
	handlePhys: BasePart,
	bladePhys: BasePart,
	-- Other players' sticks only: eases the drawn stick over after a correction (stage 3 of
	-- docs/MULTIPLAYER_PLAN.md). nil for your own stick, which is never smoothed.
	smoother: CorrectionSmoothing.Smoother?,
	phys: { BasePart },
}

local looks: { [Model]: Look } = {}

local function lookPart(parent: Instance, name: string, size: Vector3, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- The brand mark: a SurfaceGui on both broad sides of the drawn shaft, MARK_FROM_HEEL up
-- from the heel. Placed in pixels from the heel edge, so it stays put as the shaft's length
-- changes. (Right and Left faces run the shaft's length in opposite directions.)
local function addGraphic(part: BasePart, graphic: { text: string, color: Color3 })
	for _, face in { Enum.NormalId.Left, Enum.NormalId.Right } do
		local gui = Instance.new("SurfaceGui")
		gui.Name = "Graphic" .. face.Name
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = GRAPHIC_PPS
		gui.LightInfluence = 1
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Size = UDim2.new(0, MARK_LENGTH * GRAPHIC_PPS, 0.7, 0)
		local px = MARK_FROM_HEEL * GRAPHIC_PPS
		label.Position = if face == Enum.NormalId.Right then UDim2.new(0, px, 0.5, 0) else UDim2.new(1, -px, 0.5, 0)
		label.Text = graphic.text
		label.TextColor3 = graphic.color
		label.TextScaled = true
		label.Font = Enum.Font.GothamBlack
		label.Parent = gui
		gui.Parent = part
	end
end

local function build(skater: Model, blade: BasePart, shaft: BasePart, handle: BasePart): Look
	local skin = StickCosmetics.get(skater:GetAttribute("StickSkin"))
	local model = Instance.new("Model")
	model.Name = skater.Name
	local pieces: { Piece } = {}
	local function add(part: BasePart, phys: BasePart, offset: CFrame)
		table.insert(pieces, { part = part, phys = phys, offset = offset })
	end

	-- Blade. Frame: X toward the toe (heel at -X), Y up, Z through the faces. Flat, the
	-- physical box's size, with the toe's top corner rounded.
	local L, H, T = S.BladeSize.X, S.BladeSize.Y, S.BladeSize.Z
	local r = TOE_ROUND
	add(lookPart(model, "Blade", Vector3.new(L - r, H, T), skin.blade.color, skin.blade.material), blade, CFrame.new(-r / 2, 0, 0))
	add(lookPart(model, "BladeToe", Vector3.new(r, H - r, T), skin.blade.color, skin.blade.material), blade, CFrame.new(L / 2 - r / 2, -r / 2, 0))
	-- The rounding cylinder is a hair thinner so its faces hide inside the pieces it overlaps.
	add(
		lookPart(model, "BladeToeRound", Vector3.new(T - 0.002, 2 * r, 2 * r), skin.blade.color, skin.blade.material, Enum.PartType.Cylinder),
		blade,
		CFrame.new(L / 2 - r, H / 2 - r, 0) * CFrame.Angles(0, math.pi / 2, 0)
	)
	add(
		lookPart(model, "BladeTape", Vector3.new(L - 2 * TAPE_INSET, H + 2 * TAPE_PAD, T + 2 * TAPE_PAD), skin.bladeTape.color, Enum.Material.Fabric),
		blade,
		CFrame.identity
	)

	-- The shaft: one piece from heel to butt (placed and sized every frame, see below).
	local shaftLook = lookPart(model, "Shaft", Vector3.new(SHAFT_THICKNESS, SHAFT_THICKNESS, S.ShaftLength), skin.shaft.color, skin.shaft.material)
	if skin.graphic then
		addGraphic(shaftLook, skin.graphic)
	end
	-- Neck, grip tape and knob ride the drawn shaft itself (not the physical pieces, which
	-- wander a few hundredths apart), so the whole drawn stick is one rigid object.
	local onShaft: { ShaftPiece } = {
		{
			part = lookPart(model, "Hosel", Vector3.new(SHAFT_THICKNESS + 2 * HOSEL_PAD, SHAFT_THICKNESS + 2 * HOSEL_PAD, HOSEL_LENGTH), skin.blade.color, skin.blade.material),
			atHeel = true,
			center = HOSEL_LENGTH / 2 - END_OVERHANG,
		},
		{
			part = lookPart(model, "GripTape", Vector3.new(SHAFT_THICKNESS + 2 * TAPE_PAD, SHAFT_THICKNESS + 2 * TAPE_PAD, GRIP_TAPE_LENGTH), skin.grip.color, Enum.Material.Fabric),
			atHeel = false,
			center = GRIP_TAPE_LENGTH / 2,
		},
		{
			part = lookPart(model, "Knob", Vector3.new(SHAFT_THICKNESS + 2 * KNOB_PAD, SHAFT_THICKNESS + 2 * KNOB_PAD, KNOB_LENGTH), skin.knob.color, Enum.Material.Fabric),
			atHeel = false,
			center = KNOB_LENGTH / 2 - END_OVERHANG,
		},
	}

	model.Parent = lookFolder
	local phys = { blade, shaft, handle }
	for _, p in phys do
		p.LocalTransparencyModifier = 1 -- hidden on this screen only; still collides as before
	end
	local isMine = skater:GetAttribute("UserId") == Players.LocalPlayer.UserId
	return {
		model = model,
		pieces = pieces,
		shaftLook = shaftLook,
		onShaft = onShaft,
		shaftPhys = shaft,
		handlePhys = handle,
		bladePhys = blade,
		smoother = if isMine then nil else CorrectionSmoothing.new(Config.Smoothing.MaxStickOffset),
		phys = phys,
	}
end

local function drop(skater: Model)
	local look = looks[skater]
	if look then
		look.model:Destroy()
		for _, p in look.phys do
			if p.Parent then
				p.LocalTransparencyModifier = 0
			end
		end
		looks[skater] = nil
	end
end

local function track(skater: Instance)
	if not skater:IsA("Model") then
		return
	end
	local stick = skater:WaitForChild("Stick", 10)
	local blade = stick and stick:WaitForChild("Blade", 10)
	local shaft = stick and stick:WaitForChild("Shaft", 10)
	local handle = stick and stick:WaitForChild("Handle", 10)
	if not (blade and shaft and handle and skater.Parent) then
		return
	end
	looks[skater] = build(skater, blade :: BasePart, shaft :: BasePart, handle :: BasePart)
	-- A new skin redraws the look (the physical stick is never touched).
	skater:GetAttributeChangedSignal("StickSkin"):Connect(function()
		if looks[skater] and skater.Parent then
			drop(skater)
			looks[skater] = build(skater, blade :: BasePart, shaft :: BasePart, handle :: BasePart)
		end
	end)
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

-- Every frame, after the physics and the camera: put each look piece on its physical part,
-- and stretch the one drawn shaft from the heel to the butt end.
local parts: { BasePart } = {}
local cframes: { CFrame } = {}
RunService:BindToRenderStep("StickVisuals", Enum.RenderPriority.Last.Value, function(dt: number)
	table.clear(parts)
	table.clear(cframes)
	for _, look in looks do
		local first = #cframes + 1
		for _, piece in look.pieces do
			table.insert(parts, piece.part)
			table.insert(cframes, piece.phys.CFrame * piece.offset)
		end
		-- Both physical pieces lie on the same line (same rotation), heel end at the lower
		-- piece's +Z end, butt end at the upper piece's -Z end.
		local lowerCF, upperCF = look.shaftPhys.CFrame, look.handlePhys.CFrame
		local heel = lowerCF * Vector3.new(0, 0, look.shaftPhys.Size.Z / 2)
		local butt = upperCF * Vector3.new(0, 0, -look.handlePhys.Size.Z / 2)
		local length = (butt - heel).Magnitude
		local shaftLook = look.shaftLook
		if math.abs(shaftLook.Size.Z - length) > 1e-3 then
			shaftLook.Size = Vector3.new(SHAFT_THICKNESS, SHAFT_THICKNESS, length)
		end
		-- Exactly heel -> butt (LookVector toward the butt, like the physical pieces), keeping
		-- the lower piece's roll.
		local mid = (heel + butt) / 2
		local shaftCF = CFrame.lookAt(mid, butt, lowerCF.UpVector)
		table.insert(parts, shaftLook)
		table.insert(cframes, shaftCF)
		for _, sp in look.onShaft do
			local z = if sp.atHeel then length / 2 - sp.center else -length / 2 + sp.center
			table.insert(parts, sp.part)
			table.insert(cframes, shaftCF * CFrame.new(0, 0, z))
		end
		-- Another player's stick: move the whole drawn stick rigidly by the blade's smoothing
		-- offset (zero except just after a correction).
		local smoother = look.smoother
		if smoother then
			local bladeCF = look.bladePhys.CFrame
			local drawn = smoother:update(bladeCF, look.bladePhys.AssemblyLinearVelocity, look.bladePhys.AssemblyAngularVelocity, dt)
			if drawn ~= bladeCF then
				local w = drawn * bladeCF:Inverse()
				for i = first, #cframes do
					cframes[i] = w * cframes[i]
				end
			end
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
