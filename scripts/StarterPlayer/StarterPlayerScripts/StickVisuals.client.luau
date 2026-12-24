--!strict
-- StickVisuals: draws how every stick looks (docs/STICK_LOOK_PLAN.md). Client only.
--
-- The physical stick (Blade, Shaft, Handle: built by PlayerSetup, moved by StickSim, hit by
-- the contact math) is untouched. This script only hides it on this screen
-- (LocalTransparencyModifier) and draws a look model on top: anchored copies that are never
-- welded to it, can't collide or be hit, and are moved onto the physical parts every frame.
-- So the look can't change collisions, prediction or anything on the server.
--
-- The look is ReplicatedStorage.StickModel (§9: built in Blender by
-- tools/blender/build_stick.py, uploaded as asset 99703428725495). Its pieces sit in the
-- blade box's frame (origin = blade center, X toward the toe, Y up, Z through the faces),
-- with the shaft pieces in a canonical pose: the shaft leaves the heel (-0.55, 0, 0) at
-- CANON_LIE degrees in the blade's plane. Each piece has a "Follows" attribute:
--   Blade: Blade, BladeTape, Hosel and BoneRoot ride the physical blade.
--   Shaft: Shaft, GripTape and Knob ride the line from the heel to the butt (the two
--     physical shaft pieces lie on it, STICK_DESIGN.md §13), so they move as one rigid shaft.
-- The hosel is a skinned mesh: BoneRoot holds BladeBone (stays with the blade) and ShaftBone,
-- which is turned every frame to the drawn shaft, so the hosel bends smoothly at any
-- blade-to-shaft angle. (Skinning only deforms the hosel while it shares an assembly with
-- BoneRoot: the template welds them, "SkinWeld".)
--
-- Colors and materials come from the skater's skin (StickCosmetics, "StickSkin" attribute
-- on the skater model); each piece's "Slot" attribute names its skin slot. A skin can also have
-- a designed look (StickArt builds what StickDesigns describes) or a moving one (StickAurora,
-- StickGalaxy), put on once it's ready.
--
-- Tape: the handle and the blade are separate choices, the skater attributes "HandleTape" and
-- "BladeTape" (TapeCosmetics ids; nil = the stick's own), picked in Customize.

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local StickCosmetics = require(ReplicatedStorage.StickCosmetics)
local TapeCosmetics = require(ReplicatedStorage.TapeCosmetics)
local CorrectionSmoothing = require(script.Parent.CorrectionSmoothing)
local StickAurora = require(script.Parent:WaitForChild("StickAurora"))
local StickArt = require(script.Parent:WaitForChild("StickArt"))
local StickDesigns = require(script.Parent:WaitForChild("StickDesigns"))
local StickGalaxy = require(script.Parent:WaitForChild("StickGalaxy"))

local S = Config.Stick
local skaterFolder = workspace:WaitForChild("Skaters")
local template = ReplicatedStorage:WaitForChild("StickModel") :: Model

-- Must match tools/blender/build_stick.py (the pose the shaft pieces were exported in).
local CANON_LIE = math.rad(45)
local STICK_LENGTH = S.Reach.StickLength -- 5.2, heel to butt (also the model's shaft length)

-- The shaft's canonical frame in the blade frame, the same way the physical shaft's frame is
-- built (StickSim.shaftTargets): centered on the stick, LookVector from the heel toward the
-- butt, up = the blade's face normal.
local HEEL_LOCAL = Vector3.new(-S.BladeSize.X / 2, 0, 0)
local CANON_DIR = Vector3.new(-math.cos(CANON_LIE), math.sin(CANON_LIE), 0)
local CANON_SHAFT = CFrame.lookAt(HEEL_LOCAL + CANON_DIR * (STICK_LENGTH / 2), HEEL_LOCAL + CANON_DIR * STICK_LENGTH, Vector3.zAxis)
local CANON_SHAFT_INV = CANON_SHAFT:Inverse()

-- The brand mark: an invisible carrier part on the shaft with a SurfaceGui on both narrow
-- sides, above the taper (the shaft is a straight 0.16 x 0.12 there), so it sits flat.
local MARK_FROM_HEEL = 2.4 -- the mark's center, up the shaft from the heel
local MARK_LENGTH = 0.85
local MARK_SECTION = Vector2.new(0.16, 0.12) -- the shaft's (wide, narrow) section there (build_stick.py SHAFT_*_TOP)
local MARK_PAD = 0.004 -- the mark floats this far off the shaft's surface
local GRAPHIC_PPS = 200 -- SurfaceGui pixels per stud

local lookFolder = Instance.new("Folder")
lookFolder.Name = "StickLooks"
lookFolder.Parent = workspace

-- A drawn piece and its pose in the frame it follows.
-- One that turns by itself (a planet) also has its axis (that frame's Y) and turns a second.
type Piece = { part: BasePart, offset: CFrame, axis: CFrame?, spin: number? }
type Look = {
	model: Model,
	onBlade: { Piece }, -- offset in the blade frame
	onShaft: { Piece }, -- offset in the drawn shaft's frame
	shaftBone: Bone,
	boneRest: CFrame, -- ShaftBone's rest pose in the blade frame
	boneRestInv: CFrame,
	shaftPhys: BasePart,
	handlePhys: BasePart,
	bladePhys: BasePart,
	-- Eases the drawn stick over after a correction (stage 3 of docs/MULTIPLAYER_PLAN.md), on
	-- every stick, yours included (docs/MATCH_PLAN.md §24).
	smoother: CorrectionSmoothing.Smoother,
	shaftBlend: CorrectionSmoothing.Blend, -- the shaft swings on its own, so it's drawn in between steps on its own
	phys: { BasePart },
	live: string?, -- the moving look it shows
}

local looks: { [Model]: Look } = {}

local function paint(part: BasePart, skin: StickCosmetics.Skin)
	local slot = part:GetAttribute("Slot")
	if slot == "blade" then
		part.Color, part.Material = skin.blade.color, skin.blade.material
	elseif slot == "shaft" then
		part.Color, part.Material = skin.shaft.color, skin.shaft.material
	elseif slot == "bladeTape" then
		part.Color, part.Material = skin.bladeTape.color, Enum.Material.Fabric
	elseif slot == "grip" then
		part.Color, part.Material = skin.grip.color, Enum.Material.Fabric
	elseif slot == "knob" then
		part.Color, part.Material = skin.knob.color, Enum.Material.Fabric
	end
end

-- The skater's tape choice for this piece: whether it's drawn, and the tape instead of the skin's.
-- The knob goes with the handle on plain sticks; designed ones have their own.
local function tapeOn(skater: Model, slot: any, skin: StickCosmetics.Skin): (boolean, TapeCosmetics.Tape?)
	local handle = slot == "grip" or (slot == "knob" and not skin.art and not skin.live)
	if not handle and slot ~= "bladeTape" then
		return true, nil
	end
	local tape = TapeCosmetics.get(skater:GetAttribute(if handle then "HandleTape" else "BladeTape"))
	if slot ~= "knob" and (tape.id == "none" or (slot == "bladeTape" and skin.bareBlade and not tape.color)) then
		return false, nil
	end
	return true, if tape.color then tape else nil
end

-- Puts pieces from StickArt in their lists, with where they sit.
local function place(onBlade: { Piece }, onShaft: { Piece }, placed: { StickArt.Placed })
	for _, new in placed do
		-- A normal piece that got a new shape sits elsewhere now; the rest are extra pieces.
		local piece: Piece? = nil
		local shaft = not new.blade
		for list, pieces in { onBlade, onShaft } do
			for _, p in pieces do
				if p.part == new.part then
					piece, shaft = p, list == 2
				end
			end
		end
		local frame = if shaft then CANON_SHAFT_INV else CFrame.identity
		if not piece then
			local extra: Piece = { part = new.part, offset = CFrame.identity }
			table.insert(if shaft then onShaft else onBlade, extra)
			piece = extra
		end
		local p = piece :: Piece
		p.offset = frame * new.at
		p.spin = new.spin
		p.axis = if new.axis then frame * new.axis else nil
	end
end

local function graphicCarrier(parent: Instance, graphic: StickCosmetics.Graphic): Part
	local p = Instance.new("Part")
	p.Name = "Graphic"
	local lift = 2 * (graphic.lift or MARK_PAD)
	p.Size = Vector3.new(MARK_SECTION.X + (if graphic.wide then 0 else lift), MARK_SECTION.Y + (if graphic.wide then lift else 0), graphic.length or MARK_LENGTH)
	p.Transparency = 1
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	for _, face in if graphic.wide then { Enum.NormalId.Top, Enum.NormalId.Bottom } else { Enum.NormalId.Left, Enum.NormalId.Right } do
		local gui = Instance.new("SurfaceGui")
		gui.Name = "Graphic" .. face.Name
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = GRAPHIC_PPS
		gui.LightInfluence = 1
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		local tall = if graphic.height then graphic.height / MARK_SECTION.Y else 0.7
		label.Size = UDim2.fromScale(1, tall)
		label.Position = UDim2.fromScale(0, (1 - tall) / 2)
		if graphic.wide then -- up the shaft on both sides
			label.AnchorPoint = Vector2.new(0.5, 0.5)
			label.Position = UDim2.fromScale(0.5, 0.5)
			label.Size = UDim2.fromOffset(p.Size.Z * GRAPHIC_PPS, (graphic.height or MARK_SECTION.X) * GRAPHIC_PPS)
			label.Rotation = if face == Enum.NormalId.Top then 180 else 0
		end
		label.Text = graphic.text
		label.TextColor3 = graphic.color
		label.TextScaled = true
		label.Font = graphic.font or Enum.Font.GothamBlack
		label.Parent = gui
		gui.Parent = p
	end
	p.Parent = parent
	return p
end

local function build(skater: Model, blade: BasePart, shaft: BasePart, handle: BasePart): Look
	local skin = StickCosmetics.get(skater:GetAttribute("StickSkin"))
	local model = template:Clone()
	model.Name = skater.Name
	local onBlade: { Piece } = {}
	local onShaft: { Piece } = {}
	local designed: { { name: string, id: string } } = {}
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") then
			local drawn, tape = tapeOn(skater, child:GetAttribute("Slot"), skin)
			if not drawn then
				child:Destroy()
				continue
			end
			paint(child, skin)
			if tape then
				child.Color = tape.color :: Color3
				if child.Name ~= "Knob" then
					child:SetAttribute("OwnTape", true) -- the stick's design leaves it alone
					if tape.art then
						child:SetAttribute("Designed", true)
						table.insert(designed, { name = child.Name, id = tape.id })
					end
				end
			end
			-- Template parts are stored in the blade frame, so their CFrame is the offset.
			if child:GetAttribute("Follows") == "Shaft" then
				table.insert(onShaft, { part = child, offset = CANON_SHAFT_INV * child.CFrame })
			else
				table.insert(onBlade, { part = child, offset = child.CFrame })
			end
		end
	end
	if skin.graphic then
		local carrier = graphicCarrier(model, skin.graphic)
		-- Shaft frame: +Z toward the heel, which sits at z = +STICK_LENGTH / 2.
		table.insert(onShaft, { part = carrier, offset = CFrame.new(0, 0, STICK_LENGTH / 2 - (skin.graphic.at or MARK_FROM_HEEL)) })
	end
	local boneRoot = model:FindFirstChild("BoneRoot") :: BasePart
	local shaftBone = boneRoot:FindFirstChild("ShaftBone") :: Bone
	local boneRest = boneRoot.CFrame * shaftBone.CFrame

	model.Parent = lookFolder
	local phys = { blade, shaft, handle }
	for _, p in phys do
		p.LocalTransparencyModifier = 1 -- hidden on this screen only; still collides as before
	end
	local look: Look = {
		model = model,
		onBlade = onBlade,
		onShaft = onShaft,
		shaftBone = shaftBone,
		boneRest = boneRest,
		boneRestInv = boneRest:Inverse(),
		shaftPhys = shaft,
		handlePhys = handle,
		bladePhys = blade,
		-- Every stick is smoothed, yours too: on a live server your own stick gets small
		-- corrections when your mouse moves (docs/MATCH_PLAN.md §24).
		smoother = CorrectionSmoothing.new(Config.Smoothing.MaxStickOffset),
		shaftBlend = CorrectionSmoothing.newBlend(),
		phys = phys,
		live = nil,
	}
	if skin.live == "aurora" then
		task.spawn(function()
			if StickAurora.dress(model, template) then
				look.live = "aurora"
				for _, piece in onShaft do
					if piece.part.Name == "Knob" then
						piece.offset = StickAurora.crystalOffset(STICK_LENGTH)
					end
				end
			end
		end)
	end
	if skin.art then
		task.spawn(function()
			local placed = StickArt.dress(model, template, skin.id, StickDesigns[skin.id])
			if placed then
				place(onBlade, onShaft, placed)
				look.live = skin.live
			end
		end)
	end
	for _, tape in designed do
		task.spawn(function()
			local art = StickDesigns[skin.id]
			local placed = StickArt.tape(model, template, tape.name, tape.id, StickDesigns.Tapes[tape.id], art and art.cut)
			if placed then
				place(onBlade, onShaft, placed)
			end
		end)
	end
	return look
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
	-- A new skin or tape redraws the look (the physical stick is never touched).
	for _, attribute in { "StickSkin", "HandleTape", "BladeTape" } do
		skater:GetAttributeChangedSignal(attribute):Connect(function()
			if looks[skater] and skater.Parent then
				drop(skater)
				looks[skater] = build(skater, blade :: BasePart, shaft :: BasePart, handle :: BasePart)
			end
		end)
	end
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

-- Every frame, after the physics and the camera: put the blade pieces on the physical blade,
-- the shaft pieces on the heel-to-butt line, and bend the hosel between them.
local LIVE: { [string]: { step: (number) -> () } } = { aurora = StickAurora, galaxy = StickGalaxy }
local live: { [string]: boolean } = {}
local function turned(piece: Piece): CFrame -- a turning piece's offset now
	local axis = piece.axis :: CFrame
	return axis * CFrame.Angles(0, (os.clock() * (piece.spin :: number) % 1) * 2 * math.pi, 0) * axis:Inverse() * piece.offset
end
local parts: { BasePart } = {}
local cframes: { CFrame } = {}
RunService:BindToRenderStep("StickVisuals", Enum.RenderPriority.Last.Value, function(dt: number)
	table.clear(parts)
	table.clear(cframes)
	table.clear(live)
	for _, look in looks do
		if look.live then
			live[look.live] = true
		end
		local first = #cframes + 1
		local drawn, bladeCF, shift, snap = look.smoother:update(look.bladePhys.CFrame, look.bladePhys.AssemblyLinearVelocity, look.bladePhys.AssemblyAngularVelocity, dt)
		for _, piece in look.onBlade do
			table.insert(parts, piece.part)
			table.insert(cframes, bladeCF * piece.offset)
		end
		-- Both physical pieces lie on the same line (same rotation), heel end at the lower
		-- piece's +Z end, butt end at the upper piece's -Z end.
		local lowerCF, upperCF = look.shaftPhys.CFrame, look.handlePhys.CFrame
		local heel = lowerCF * Vector3.new(0, 0, look.shaftPhys.Size.Z / 2)
		local butt = upperCF * Vector3.new(0, 0, -look.handlePhys.Size.Z / 2)
		-- Exactly heel -> butt (LookVector toward the butt, like the physical pieces), keeping
		-- the lower piece's roll (its up = the blade's face normal, rolled with the tilt).
		local shaftCF = look.shaftBlend:step(CFrame.lookAt((heel + butt) / 2, butt, lowerCF.UpVector), look.handlePhys.AssemblyLinearVelocity, shift, snap)
		local shaftToModel = shaftCF * CANON_SHAFT_INV -- the model's shaft pose -> this frame
		for _, piece in look.onShaft do
			table.insert(parts, piece.part)
			table.insert(cframes, shaftCF * (if piece.spin then turned(piece) else piece.offset))
		end
		-- Hosel: ShaftBone's world pose should be its rest pose carried along with the shaft.
		-- Its parent (BoneRoot) rides the blade, so Transform = (blade * rest)^-1 * wanted.
		look.shaftBone.Transform = look.boneRestInv * bladeCF:Inverse() * shaftToModel * look.boneRest
		-- Move the whole drawn stick rigidly by the blade's smoothing offset (zero except just
		-- after a correction). The bone's Transform is relative, so it needs no change.
		if drawn ~= bladeCF then
			local w = drawn * bladeCF:Inverse()
			for i = first, #cframes do
				cframes[i] = w * cframes[i]
			end
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
	for name in live do
		LIVE[name].step(dt)
	end
end)
