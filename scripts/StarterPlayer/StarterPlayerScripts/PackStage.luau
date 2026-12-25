--!strict
-- PackStage (client only): the 3D part of opening a pack (docs/PROGRESSION_PLAN.md §16). A pack
-- frozen in a block of ice at center ice, pucks to fire at it, cracks that glow, the block
-- breaking apart, the pack tearing open and what was inside. PackScreen decides what happens when.
--
-- It stands outside the arena, on this screen only. Everything that flies is moved here by hand
-- (`bits`), not by Roblox's physics.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Config)
local Items = require(ReplicatedStorage.Items)
local Levels = require(ReplicatedStorage.Levels)
local SkinTone = require(ReplicatedStorage.SkinTone)
local FaceArt = require(script.Parent:WaitForChild("FaceArt"))
local GoalEffects = require(script.Parent:WaitForChild("GoalEffects"))
local PackArt = require(script.Parent:WaitForChild("PackArt"))
local PackSounds = require(script.Parent:WaitForChild("PackSounds"))
local PlayerCard = require(script.Parent:WaitForChild("PlayerCard"))
local PreviewSkater = require(script.Parent:WaitForChild("PreviewSkater"))

local PackStage = {}

local V = Vector3.new
local RGB = Color3.fromRGB
local WHITE = Color3.new(1, 1, 1)
local AT = V(0, Config.Rink.IceY, -360) -- center ice; the camera is on its +Z side
local FOV = 40
local EYE, LOOK = V(0, 3.5, 14), V(0, 2.2, 0)
local BLOCK = V(4.4, 5.4, 1.9)
local MIDDLE = V(0, BLOCK.Y / 2, 0) -- of the block
local BACKSTAGE = AT + V(0, 0, 60) -- behind the camera
local PRIZE = V(0, 3.35, 2.4) -- where the pack and what's inside are shown
local COLUMNS, ROWS = 6, 7 -- the cracks and shards
local FLIGHT = 0.16 -- s a puck takes to the ice
local GRAVITY = 42
local PUCKS = 4 -- one for each hit (PackScreen's HITS)
local ICE = RGB(176, 216, 240)
PackStage.Frost = RGB(200, 236, 255) -- the cracks before they take a color

local player = Players.LocalPlayer
local still = PreviewSkater.still
local random = Random.new()

type Bit = {
	parts: { { part: BasePart, at: CFrame } },
	cf: CFrame,
	v: Vector3,
	spin: Vector3, -- radians/s
	floor: number, -- its middle rests here
	life: number,
	fade: number, -- s of its life it fades in
	clear: number, -- its own transparency
}
type Puck = { part: BasePart, from: Vector3, to: Vector3, t: number, hit: () -> () }
type Crack = { part: BasePart, a: Vector3, b: Vector3, wide: number, at: number }
-- What was inside, as a display. extra: what isn't part of the model.
type Prize = { model: Model, extra: Instance?, start: () -> (), stop: (() -> ())? }

local folder: Folder? = nil
local token = 0 -- goes up whenever what's shown is replaced, so older sequences stop
local clock, slow = 0, 1
local shake, punch = 0, 0 -- camera
local look = V(0, 0, 0) -- eases the camera after the mouse
local bits: { Bit } = {}
local flying: { Puck } = {}
local pucks: { BasePart } = {}
local steps: { [string]: (t: number, dt: number) -> () } = {}
local before: { camera: CFrame, lighting: { [string]: any } }? = nil

local block: Model? = nil
local blockDrop = 0 -- studs above where it stands
local blockFall = 0
local core: BasePart? = nil
local glow: PointLight? = nil
local shell: BasePart? = nil
local pack: PackArt.Pack? = nil
local packAt = CFrame.identity
local points: { Vector3 } = {}
local triangles: { { number } } = {}
local links: { [number]: { number } } = {}
local cracks: { Crack } = {}
local cracked: { [string]: boolean } = {}
local tint, tintGoal, heat = PackStage.Frost, PackStage.Frost, 0

-- Neon brightens the weaker channels too, so blue would look turquoise: a deeper color to draw
-- it with. The stronger the color, the deeper; white stays white.
local function forNeon(color: Color3): Color3
	local _, s = color:ToHSV()
	local power = 1 + 1.6 * s
	return Color3.new(color.R ^ power, color.G ^ power, color.B ^ power)
end

-- ---------------------------------------------------------------- the rink
local function buildRink(): Folder
	local f = Instance.new("Folder")
	f.Name = "PackStage"
	local at = CFrame.new(AT)
	still(f, "Ice", V(90, 1, 70), at * CFrame.new(0, -0.5, 0), RGB(178, 198, 218)).Reflectance = 0.04
	local flat = CFrame.Angles(0, 0, math.pi / 2)
	local function disc(d: number, y: number, color: Color3)
		still(f, "Paint", V(0.02, d, d), at * CFrame.new(0, y, 0) * flat, color).Shape = Enum.PartType.Cylinder
	end
	disc(17, 0.005, RGB(40, 86, 190))
	disc(16.4, 0.01, RGB(178, 198, 218))
	still(f, "RedLine", V(0.9, 0.02, 60), at * CFrame.new(0, 0.012, 0), RGB(190, 40, 52))
	-- The boards, and the dark behind them.
	still(f, "Boards", V(90, 4, 0.5), at * CFrame.new(0, 2, -19), RGB(214, 222, 232))
	still(f, "Kick", V(90, 0.7, 0.6), at * CFrame.new(0, 0.35, -18.95), RGB(226, 180, 52))
	still(f, "Rail", V(90, 0.25, 0.7), at * CFrame.new(0, 4.1, -19), RGB(32, 70, 150))
	still(f, "Dark", V(120, 60, 1), at * CFrame.new(0, 25, -24), RGB(12, 15, 24))
	for _, side in { -1, 1 } do
		still(f, "Dark", V(1, 60, 80), at * CFrame.new(side * 45, 25, 0), RGB(12, 15, 24))
	end
	still(f, "Dark", V(120, 1, 90), at * CFrame.new(0, 40, 0), RGB(12, 15, 24)).CastShadow = true
	for _, i in { -4, -3, -2, 2, 3, 4 } do -- arena lights far behind
		local lamp = still(f, "Lamp", V(1.5, 0.18, 0.2), at * CFrame.new(i * 5.5, 12.6 - math.abs(i) * 0.6, -23), RGB(150, 190, 255))
		lamp.Material = Enum.Material.Neon
		lamp.Transparency = 0.6
	end
	local rig = still(f, "Rig", V(1, 1, 1), at * CFrame.new(0, 17, 7), RGB(12, 15, 24))
	rig.Transparency = 1
	local spot = Instance.new("SpotLight")
	spot.Face = Enum.NormalId.Bottom
	spot.Angle = 75
	spot.Range = 40
	spot.Brightness = 2.2
	spot.Color = RGB(235, 244, 255)
	spot.Parent = rig
	f.Parent = workspace
	return f
end

local function resetPucks()
	for _, p in pucks do
		p:Destroy()
	end
	table.clear(pucks)
	for i = 1, PUCKS do
		local x = (i - (PUCKS + 1) / 2) * 0.95
		local p = still(folder :: Folder, "Puck", V(0.2, 0.62, 0.62), CFrame.new(AT + V(x, 0.12, 3 + math.abs(x) * 0.12)) * CFrame.Angles(0, 0, math.pi / 2), RGB(18, 18, 22))
		p.Shape = Enum.PartType.Cylinder
		table.insert(pucks, p)
	end
end

-- ---------------------------------------------------------------- things that fly
local function throw(parts: { BasePart }, middle: CFrame, v: Vector3, spin: Vector3, half: number, life: number, fade: number)
	local list = {}
	for _, p in parts do
		table.insert(list, { part = p, at = middle:ToObjectSpace(p.CFrame) })
	end
	table.insert(bits, { parts = list, cf = middle, v = v, spin = spin, floor = AT.Y + half, life = life, fade = fade, clear = parts[1].Transparency })
end
local function anyway(amount: number): Vector3
	return V(random:NextNumber(-amount, amount), random:NextNumber(-amount, amount), random:NextNumber(-amount, amount))
end

local moved: { BasePart }, places: { CFrame } = {}, {}
local function stepBits(dt: number)
	table.clear(moved)
	table.clear(places)
	for i = #bits, 1, -1 do
		local b = bits[i]
		b.life -= dt
		if b.life <= 0 then
			for _, p in b.parts do
				p.part:Destroy()
			end
			bits[i] = bits[#bits]
			table.remove(bits)
			continue
		end
		b.v -= V(0, GRAVITY * dt, 0)
		local at = b.cf.Position + b.v * dt
		if at.Y < b.floor and b.v.Y < 0 then
			at = V(at.X, b.floor, at.Z)
			b.v = V(b.v.X * 0.72, -b.v.Y * 0.28, b.v.Z * 0.72)
			b.spin *= 0.55
		end
		b.cf = CFrame.new(at) * CFrame.Angles(b.spin.X * dt, b.spin.Y * dt, b.spin.Z * dt) * b.cf.Rotation
		for _, p in b.parts do
			table.insert(moved, p.part)
			table.insert(places, b.cf * p.at)
			if b.life < b.fade then
				p.part.Transparency = 1 - (1 - b.clear) * b.life / b.fade
			end
		end
	end
	if #moved > 0 then
		workspace:BulkMoveTo(moved, places, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- Ice dust or sparks, once.
local function puff(at: Vector3, color: Color3, count: number, speed: number, size: number, sparks: boolean?)
	local spot = still(folder :: Folder, "Puff", V(0.4, 0.4, 0.4), CFrame.new(at), WHITE)
	spot.Transparency = 1
	local e = Instance.new("ParticleEmitter")
	e.Texture = if sparks then "rbxasset://textures/particles/sparkles_main.dds" else "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(color)
	e.LightEmission = if sparks then 1 else 0.3
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * (if sparks then 1 else 0.4)), NumberSequenceKeypoint.new(1, if sparks then 0 else size) })
	e.Transparency = NumberSequence.new(if sparks then 0 else 0.55, 1)
	e.Lifetime = NumberRange.new(0.4, 1.1)
	e.Speed = NumberRange.new(speed * 0.3, speed)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Drag = 3
	e.Acceleration = V(0, if sparks then -8 else -1, 0)
	e.Rotation = NumberRange.new(0, 360)
	e.Enabled = false
	e.Parent = spot
	e:Emit(count)
	task.delay(1.5, function()
		spot:Destroy()
	end)
end

-- Small bits of ice off a hit.
local function chips(at: Vector3, count: number, power: number)
	for _ = 1, count do
		local s = random:NextNumber(0.06, 0.2)
		local p = still(folder :: Folder, "Chip", V(s, s * random:NextNumber(0.5, 1), s * 0.7), CFrame.new(at + anyway(0.15)) * CFrame.Angles(random:NextNumber(0, 6), random:NextNumber(0, 6), 0), ICE:Lerp(WHITE, 0.5))
		p.Transparency = 0.15
		throw({ p }, p.CFrame, V(random:NextNumber(-1, 1), random:NextNumber(-0.3, 1.2), random:NextNumber(0.2, 1)) * power, anyway(14), s / 2, random:NextNumber(0.7, 1.3), 0.3)
	end
end

-- ---------------------------------------------------------------- the block
-- Where the cracks can run: a net of points over the front, in from a jittered grid.
local function net()
	table.clear(points)
	table.clear(triangles)
	table.clear(links)
	local z = BLOCK.Z / 2
	local function id(c: number, r: number): number
		return r * (COLUMNS + 1) + c + 1
	end
	for r = 0, ROWS do
		for c = 0, COLUMNS do
			local jx = if c == 0 or c == COLUMNS then 0 else random:NextNumber(-0.3, 0.3)
			local jy = if r == 0 or r == ROWS then 0 else random:NextNumber(-0.3, 0.3)
			table.insert(points, V(((c + jx) / COLUMNS - 0.5) * BLOCK.X, ((r + jy) / ROWS - 0.5) * BLOCK.Y, z))
			links[#points] = {}
		end
	end
	local function link(a: number, b: number)
		if not table.find(links[a], b) then
			table.insert(links[a], b)
			table.insert(links[b], a)
		end
	end
	for r = 0, ROWS - 1 do
		for c = 0, COLUMNS - 1 do
			local a, b, d, e = id(c, r), id(c + 1, r), id(c, r + 1), id(c + 1, r + 1)
			local new = if random:NextNumber() < 0.5 then { { a, b, e }, { a, e, d } } else { { a, b, d }, { b, e, d } }
			for _, t in new do
				table.insert(triangles, t)
				link(t[1], t[2])
				link(t[2], t[3])
				link(t[3], t[1])
			end
		end
	end
end

local function clearBlock()
	if block then
		block:Destroy()
	end
	block, core, glow, shell = nil, nil, nil, nil
	table.clear(cracks)
	table.clear(cracked)
	heat = 0
	tint, tintGoal = PackStage.Frost, PackStage.Frost
end

local function place()
	local up = CFrame.new(AT + MIDDLE + V(0, blockDrop, 0))
	if block then
		block:PivotTo(up)
	end
	if pack and block then
		pack.model:PivotTo(up * packAt)
	end
end

-- A new block with this pack in it, dropped onto center ice. nil: no block.
function PackStage.setPack(id: string?)
	PackStage.clear()
	if not id then
		return
	end
	net()
	local m = Instance.new("Model")
	m.Name = "Block"
	local outer = still(m, "Outer", BLOCK, CFrame.identity, ICE)
	outer.Transparency = 0.72
	outer.Reflectance = 0.12
	shell = outer
	local inner = still(m, "Core", V(BLOCK.X - 0.5, BLOCK.Y - 0.5, 0.6), CFrame.new(0, 0, -0.6), ICE) -- behind the pack
	inner.Transparency = 0.8
	inner.Material = Enum.Material.Neon
	core = inner
	-- Frosted edges.
	local x, y, z = BLOCK.X / 2, BLOCK.Y / 2, BLOCK.Z / 2
	local function edge(size: Vector3, at: Vector3)
		local e = still(m, "Edge", size, CFrame.new(at), RGB(232, 246, 255))
		e.Transparency = 0.45
	end
	for _, a in { -1, 1 } do
		for _, b in { -1, 1 } do
			edge(V(BLOCK.X + 0.08, 0.1, 0.1), V(0, a * y, b * z))
			edge(V(0.1, BLOCK.Y, 0.1), V(a * x, 0, b * z))
			edge(V(0.1, 0.1, BLOCK.Z), V(a * x, b * y, 0))
		end
	end
	-- Air bubbles, and the light on the front.
	for _ = 1, 26 do
		local s = random:NextNumber(0.04, 0.13)
		local b = still(m, "Bubble", V(s, s, s), CFrame.new(random:NextNumber(-x, x) * 0.92, random:NextNumber(-y, y) * 0.92, random:NextNumber(0.3, 0.85) * z), WHITE)
		b.Shape = Enum.PartType.Ball
		b.Transparency = 0.45
	end
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Parent = outer
	local function light(turn: number, keys: { { number } })
		local f = Instance.new("Frame")
		f.Size = UDim2.fromScale(1, 1)
		f.BackgroundColor3 = RGB(236, 248, 255)
		f.BorderSizePixel = 0
		local g = Instance.new("UIGradient")
		g.Rotation = turn
		local list = {}
		for _, k in keys do
			table.insert(list, NumberSequenceKeypoint.new(k[1], k[2]))
		end
		g.Transparency = NumberSequence.new(list)
		g.Parent = f
		f.Parent = gui
	end
	light(32, { { 0, 0.8 }, { 0.2, 0.95 }, { 0.3, 0.72 }, { 0.38, 0.72 }, { 0.39, 1 }, { 0.43, 1 }, { 0.44, 0.8 }, { 0.48, 0.8 }, { 0.49, 1 }, { 1, 1 } })
	light(0, { { 0, 0.35 }, { 0.13, 0.95 }, { 0.5, 1 }, { 0.87, 0.95 }, { 1, 0.35 } }) -- frost creeping in from the edges
	light(90, { { 0, 0.35 }, { 0.12, 0.95 }, { 0.5, 1 }, { 0.86, 0.95 }, { 1, 0.2 } })
	local l = Instance.new("PointLight")
	l.Range = 14
	l.Brightness = 0.6
	l.Color = PackStage.Frost
	l.Parent = inner
	glow = l
	m.WorldPivot = CFrame.identity
	m.Parent = folder
	block = m
	local new = PackArt.build(id)
	new.model.Parent = folder
	pack = new
	packAt = CFrame.new(0, 0, -0.1) * CFrame.Angles(0, 0, math.rad(random:NextNumber(-5, 5)))
	steps.pack = function(t)
		new.step(t)
	end
	blockDrop, blockFall = 7, 0
	steps.drop = function(_, dt)
		blockFall += 60 * dt
		blockDrop -= blockFall * dt
		if blockDrop <= 0 then
			blockDrop = 0
			if blockFall > 14 then
				shake = math.max(shake, 0.16)
				PackSounds.play("Thud")
				puff(AT + V(0, 0.2, 1.2), WHITE, 14, 9, 1.6)
				blockFall *= -0.16
			else
				steps.drop = nil :: any
			end
		end
		place()
	end
	place()
	resetPucks()
end

-- New cracks from a hit, along the net. strength 1..5.
local function crack(at: Vector3, strength: number)
	local start, best = 1, math.huge
	for i, p in points do
		local d = (p - at).Magnitude
		if d < best then
			start, best = i, d
		end
	end
	local depth: { [number]: number } = { [start] = 0 }
	local queue, head = { start }, 1
	local reach = 1 + strength
	while head <= #queue do
		local from = queue[head]
		head += 1
		local d = depth[from]
		if d < reach then
			for _, to in links[from] do
				local key = math.min(from, to) .. "_" .. math.max(from, to)
				if not cracked[key] and random:NextNumber() < (if d == 0 then 1 else 0.42 + strength * 0.05) then
					cracked[key] = true
					local a, b = points[from], points[to]
					local bend = (a + b) / 2 + V(random:NextNumber(-0.07, 0.07), random:NextNumber(-0.07, 0.07), 0)
					for half = 1, 2 do
						local p = still(block :: Model, "Crack", V(0.05, 0.05, 0.05), CFrame.new(AT), tint)
						p.Material = Enum.Material.Neon
						p.Transparency = 1
						table.insert(cracks, { part = p, a = if half == 1 then a else bend, b = if half == 1 then bend else b, wide = math.max(0.03, 0.085 - d * 0.014), at = clock + d * 0.05 + (half - 1) * 0.025 })
					end
				end
				if not depth[to] then
					depth[to] = d + 1
					table.insert(queue, to)
				end
			end
		end
	end
end

-- Fires a puck at `aim` on the block's front (from PackStage.aim). hit() runs when it's there.
function PackStage.shoot(aim: Vector3, hit: () -> ())
	local p = table.remove(pucks, math.clamp(math.round((aim.X / BLOCK.X + 0.5) * #pucks), 1, math.max(1, #pucks)))
	if not p then
		resetPucks()
		p = table.remove(pucks, 3) :: BasePart
	end
	local puck = p :: BasePart
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Position, a1.Position = V(0, 0.28, 0), V(0, -0.28, 0)
	a0.Parent, a1.Parent = puck, puck
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Lifetime = 0.14
	trail.LightEmission = 1
	trail.Color = ColorSequence.new(tintGoal)
	trail.Transparency = NumberSequence.new(0.4, 1)
	trail.Parent = puck
	PackSounds.play("Shot", 1, random:NextNumber(0.95, 1.05))
	puff(puck.Position, WHITE, 6, 6, 0.8)
	table.insert(flying, { part = puck, from = puck.Position, to = AT + MIDDLE + aim, t = 0, hit = hit })
end

local function stepPucks(dt: number)
	for i = #flying, 1, -1 do
		local p = flying[i]
		p.t += dt / FLIGHT
		if p.t < 1 then
			p.part.CFrame = CFrame.new(p.from:Lerp(p.to, p.t)) * CFrame.Angles(p.t * 5, p.t * 12, math.pi / 2)
		else
			table.remove(flying, i)
			p.part.CFrame = CFrame.new(p.to + V(0, 0, 0.35)) * CFrame.Angles(1, 0, 1)
			throw({ p.part }, p.part.CFrame, V(random:NextNumber(-5, 5), random:NextNumber(2, 6), random:NextNumber(7, 11)), anyway(16), 0.12, 1.6, 0.3)
			p.hit()
		end
	end
end

-- The spot on the block's front under a screen position (or its middle).
function PackStage.aim(screen: Vector2?): Vector3
	if not screen then
		return V(random:NextNumber(-0.8, 0.8), random:NextNumber(-0.9, 0.9), BLOCK.Z / 2)
	end
	local ray = workspace.CurrentCamera:ViewportPointToRay(screen.X, screen.Y)
	local from, along = ray.Origin - AT - MIDDLE, ray.Direction
	local at = from + along * ((BLOCK.Z / 2 - from.Z) / math.min(along.Z, -0.05))
	return V(math.clamp(at.X, -BLOCK.X * 0.42, BLOCK.X * 0.42), math.clamp(at.Y, -BLOCK.Y * 0.42, BLOCK.Y * 0.42), BLOCK.Z / 2)
end

-- A hit that cracks the ice. n counts from 1.
function PackStage.crack(aim: Vector3, color: Color3, n: number)
	if not block then
		return
	end
	local stepUp = color ~= tintGoal
	tintGoal = color
	heat = math.min(1, n * 0.2)
	crack(aim, n)
	shake = math.max(shake, 0.14 + n * 0.05)
	punch = 1
	chips(AT + MIDDLE + aim, 8 + n * 3, 7 + n)
	puff(AT + MIDDLE + aim, WHITE, 8, 8, 1)
	PackSounds.play("Thud", 0.8)
	PackSounds.play("Crack" .. (n - 1) % 3 + 1, 0.8 + n * 0.1, 1.06 - n * 0.04)
	if stepUp then
		puff(AT + MIDDLE + aim, color, 24, 14, 0.5, true)
		PackSounds.play("Shimmer", 0.35 + n * 0.1, 0.9 + n * 0.12)
	end
end

-- A triangle of ice, from two wedges.
local function shard(a: Vector3, b: Vector3, c: Vector3, thick: number, color: Color3): { BasePart }
	local ab, ac, bc = b - a, c - a, c - b
	local x, y, z = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
	if x > y and x > z then
		c, a = a, c
	elseif y > z and y > x then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b
	local right = ac:Cross(ab).Unit
	local up = bc:Cross(right).Unit
	local back = bc.Unit
	local height = math.abs(ab:Dot(up))
	local list = {}
	for i = 1, 2 do
		local w = Instance.new("WedgePart")
		w.Name = "Shard"
		w.Anchored = true
		w.CanCollide, w.CanQuery, w.CanTouch, w.CastShadow = false, false, false, false
		w.Material = Enum.Material.SmoothPlastic
		w.Color = color
		w.Transparency = 0.35
		w.Reflectance = 0.1
		w.Size = V(thick, height, math.abs((if i == 1 then ab else ac):Dot(back)))
		w.CFrame = if i == 1 then CFrame.fromMatrix((a + b) / 2, right, up, back) else CFrame.fromMatrix((a + c) / 2, -right, up, -back)
		w.Parent = folder
		table.insert(list, w)
	end
	return list
end

-- The block breaks from `aim`. big: slow for a moment first (epic and legendary).
function PackStage.shatter(aim: Vector3, color: Color3, big: boolean)
	if not block then
		return
	end
	blockDrop = 0
	steps.drop = nil :: any
	local home = AT + MIDDLE
	local ice = ICE:Lerp(WHITE, 0.2):Lerp(color, 0.45)
	for _, t in triangles do
		local a, b, c = home + points[t[1]], home + points[t[2]], home + points[t[3]]
		local middle = (a + b + c) / 3
		local away = middle - home - V(aim.X, aim.Y, 0)
		local parts = shard(a, b, c, random:NextNumber(0.25, 0.6), ice)
		throw(parts, CFrame.new(middle), V(away.X * random:NextNumber(2.5, 5), away.Y * 2.5 + random:NextNumber(1, 7), random:NextNumber(2, 13)), anyway(9), 0.15, random:NextNumber(1.1, 1.9), 0.5)
	end
	for _ = 1, 26 do -- the back and the sides
		local s = V(random:NextNumber(0.3, 1), random:NextNumber(0.3, 1), random:NextNumber(0.2, 0.7))
		local side = if random:NextNumber() < 0.5 then -1 else 1
		local p = still(folder :: Folder, "Chunk", s, CFrame.new(home + V(side * random:NextNumber(0.5, 2.1), random:NextNumber(-2.4, 2.5), random:NextNumber(-0.8, 0.3))) * CFrame.Angles(random:NextNumber(0, 6), random:NextNumber(0, 6), 0), ice)
		p.Transparency = 0.35
		throw({ p }, p.CFrame, V(side * random:NextNumber(3, 11), random:NextNumber(0, 9), random:NextNumber(-6, 4)), anyway(8), s.Y / 2, random:NextNumber(1.2, 2), 0.5)
	end
	for _, p in pucks do -- the ones left are blown away
		local out = p.Position - home
		throw({ p }, p.CFrame, V(out.X * 5 + random:NextNumber(-3, 3), random:NextNumber(3, 7), random:NextNumber(5, 10)), anyway(10), 0.2, 1.1, 0.3)
	end
	table.clear(pucks)
	clearBlock()
	tint, tintGoal = color, color
	chips(home + aim, 26, 13)
	puff(home, WHITE, 40, 20, 2.6)
	puff(home, color, 60, 26, 0.7, true)
	shake, punch = if big then 0.7 else 0.42, 2
	PackSounds.play("Shatter")
	PackSounds.play("Pieces")
	PackSounds.play("Boom", if big then 1.3 else 0.8)
	if big then
		slow = 0.08
		task.delay(0.42, function()
			slow = 1
		end)
	end
end

-- ---------------------------------------------------------------- what's inside
-- Rays turning behind it.
local function rays(color: Color3, count: number)
	local wheel = still(folder :: Folder, "Rays", V(0.2, 0.2, 0.2), CFrame.new(AT), WHITE)
	wheel.Transparency = 1
	local beams: { Beam } = {}
	for i = 1, count do
		local a = i / count * 2 * math.pi
		local out = V(math.cos(a), math.sin(a), 0)
		local from, to = Instance.new("Attachment"), Instance.new("Attachment")
		from.Position, to.Position = out * 0.02, out * 13
		from.Parent, to.Parent = wheel, wheel
		local b = Instance.new("Beam")
		b.Attachment0, b.Attachment1 = from, to
		b.FaceCamera = true
		b.Segments = 1
		b.LightEmission = 1
		b.LightInfluence = 0
		b.Color = ColorSequence.new(color)
		b.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(0.45, 0.75), NumberSequenceKeypoint.new(1, 1) })
		b.Width0 = 0.08
		b.Parent = wheel
		table.insert(beams, b)
	end
	local began = clock
	steps.rays = function(t)
		wheel.CFrame = CFrame.new(AT + PRIZE + V(0, 0, -5)) * CFrame.Angles(0, 0, t * 0.25)
		local grown = math.clamp((clock - began) / 0.35, 0, 1)
		for i, b in beams do
			b.Width1 = grown * (if i % 2 == 0 then 3.4 else 2)
		end
	end
end

local function ease(share: number): number -- fast, then settling
	return 1 - (1 - math.clamp(share, 0, 1)) ^ 3
end

-- The stick itself, drawn as on the ice; tapes are shown on a plain one.
local function makeStick(attributes: { [string]: any }): Prize
	local model = PreviewSkater.build("PackPrize", BACKSTAGE, attributes, true)
	local stick = model:FindFirstChild("Stick") :: Model
	local shaft = stick:FindFirstChild("Shaft") :: BasePart
	local length = Config.Stick.Reach.StickLength
	local heel = shaft.CFrame * CFrame.new(0, 0, shaft.Size.Z / 2)
	local frame = heel * CFrame.new(0, 0, -length / 2) -- the stick's middle; -Z is toward the butt
	local held: { { part: BasePart, at: CFrame } } = {}
	for _, p in stick:GetChildren() do
		if p:IsA("BasePart") then
			table.insert(held, { part = p, at = frame:ToObjectSpace(p.CFrame) })
		end
	end
	return {
		model = model,
		start = function()
			local began = clock
			steps.prize = function(t)
				local share = ease((clock - began) / 1.1)
				local lean = math.rad(57)
				local up = V(math.sin(lean), math.cos(lean), 0)
				local middle = AT + PRIZE + V(0, 0.6 - 1.6 * (1 - share) + 0.08 * math.sin(t * 1.6), 0)
				local turn = (1 - share) * -9 + 0.75 * math.sin((clock - began) * 0.9) -- never edge-on
				local cf = CFrame.lookAt(middle, middle + up, V(0, 0, 1)) * CFrame.Angles(0, 0, turn)
				for _, h in held do
					h.part.CFrame = cf * h.at
				end
			end
		end,
	}
end

-- The face on a big head in a blue helmet, in their own skin color. No visor, so nothing covers it.
local HEAD_SCALE = 3.6
local function makeHead(id: string): Prize
	local model = Instance.new("Model")
	model.Name = "PackPrize"
	local kit = Config.Look.Kits.Home :: { [string]: any }
	for _, src in ReplicatedStorage.SkaterParts.Skater:GetChildren() do
		local slot = src:GetAttribute("Slot")
		if src:IsA("BasePart") and (slot == "Head" or slot == "Face" or slot == "Helmet") and src.Name ~= "Visor" then
			local p = src:Clone()
			local paint = p:GetAttribute("Paint")
			p.Anchored = true
			p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
			p.Material = Enum.Material.SmoothPlastic
			if paint == "Skin" or paint == "Face" then
				p.Color = SkinTone.color(player:GetAttribute("Skin"))
			else
				p.Color = kit[paint] or (if paint == "Metal" then Config.Look.Metal else Config.Look.Dark)
			end
			if paint == "Face" then
				FaceArt.wear(p, id)
			elseif p:IsA("MeshPart") then
				p.TextureID = ""
			end
			p.Parent = model
			if slot == "Head" then
				model.PrimaryPart = p
				p.PivotOffset = p.CFrame.Rotation:Inverse() -- turns with the face at -Z
			end
		end
	end
	model:ScaleTo(HEAD_SCALE)
	model:PivotTo(CFrame.new(BACKSTAGE))
	model.Parent = folder
	return {
		model = model,
		start = function()
			local began = clock
			steps.prize = function(t)
				local share = ease((clock - began) / 1.1)
				local turn = math.pi + (1 - share) * -9 + 0.4 * math.sin((clock - began) * 0.9) * share
				model:PivotTo(CFrame.new(AT + PRIZE + V(0, 0.1 - 1.4 * (1 - share) + 0.07 * math.sin(t * 1.6), 0)) * CFrame.Angles(0, turn, 0))
			end
		end,
	}
end

-- Their player card, as a real card.
local function makeCard(id: string): Prize
	local w, h = PlayerCard.Width / 78, PlayerCard.Height / 78
	-- The picture is taken of a skater standing out of sight.
	local model = PreviewSkater.build("PackPrize", BACKSTAGE, {
		StickSkin = player:GetAttribute("StickSkin"),
		HandleTape = player:GetAttribute("HandleTape"),
		BladeTape = player:GetAttribute("BladeTape"),
		Face = player:GetAttribute("Face"),
		Skin = player:GetAttribute("Skin"),
		JerseyName = player:GetAttribute("JerseyName"),
		JerseyNumber = player:GetAttribute("JerseyNumber"),
	})
	local card = still(model, "Card", V(w, h, 0.05), CFrame.new(BACKSTAGE), RGB(20, 26, 40))
	card.Transparency = 1 -- only its two faces show, with round corners
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(PlayerCard.Width * 2, PlayerCard.Height * 2)
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.Adornee = card
	gui.Parent = player:WaitForChild("PlayerGui") -- a ViewportFrame isn't drawn on a SurfaceGui in the world
	local face = PlayerCard.new(gui, id)
	face.frame.Position = UDim2.fromScale(0.5, 0.5)
	face.scale.Scale = 2
	for _, d in face.frame:GetDescendants() do
		if d:IsA("UITextSizeConstraint") then
			d.MaxTextSize *= 2 -- the scale leaves these alone on a SurfaceGui
		end
	end
	local shadow = face.frame:FindFirstChild("Shadow") :: Frame
	shadow.Visible = false
	face.set({
		name = (player:GetAttribute("JerseyName") :: string?) or "",
		number = (player:GetAttribute("JerseyNumber") :: string?) or "",
		team = "Home",
		position = "Center",
		level = (Levels.fromXp((player:GetAttribute("XP") :: any) or 0)),
		goals = 1,
		assists = 0,
	})
	local back = Instance.new("SurfaceGui")
	back.Face = Enum.NormalId.Front
	back.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	back.PixelsPerStud = 78
	back.LightInfluence = 0
	back.Parent = card
	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromScale(1, 1)
	title.BackgroundColor3 = RGB(24, 60, 150)
	title.BorderSizePixel = 0
	title.Font = Enum.Font.GothamBlack
	title.TextSize = 30
	title.TextColor3 = WHITE
	title.Text = "FACEOFF\nHOCKEY"
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = title
	title.Parent = back

	task.spawn(function()
		for _ = 1, 12 do -- again as the stick's design arrives
			task.wait(0.25)
			if not model.Parent then
				return
			end
			if workspace.StickLooks:FindFirstChild("PackPrize") then
				face.pose(model)
			end
		end
	end)
	return {
		model = model,
		extra = gui,
		start = function()
			local began = clock
			steps.prize = function(t)
				face.step(t)
				local share = ease((clock - began) / 1.2)
				local turn = (1 - share) * 4 * math.pi + 0.28 * math.sin(t * 1.1) * share
				card.CFrame = CFrame.new(AT + PRIZE + V(0, -1.4 * (1 - share) + 0.06 * math.sin(t * 1.6), 1)) * CFrame.Angles(0.05 * math.sin(t * 0.8), turn, 0)
			end
		end,
	}
end

-- A small net on its own piece of ice, with the goal effect over and over.
local GOAL_SCALE = 0.62
local function makeGoal(id: string): Prize
	local model = Instance.new("Model")
	model.Name = "PackPrize"
	model.Parent = folder
	local stop: (() -> ())? = nil
	return {
		model = model,
		start = function()
			local home = CFrame.new(AT + V(0, 1.45, 0)) * CFrame.Angles(0, math.pi, 0)
			local flat = CFrame.Angles(0, 0, math.pi / 2)
			still(model, "Ice", V(0.35, 11, 11), home * CFrame.new(0, -0.19, 0) * flat, RGB(222, 236, 246)).Shape = Enum.PartType.Cylinder
			local rim = still(model, "Rim", V(0.2, 11.3, 11.3), home * CFrame.new(0, -0.24, 0) * flat, RGB(70, 160, 255))
			rim.Shape = Enum.PartType.Cylinder
			rim.Material = Enum.Material.Neon
			GoalEffects.net(home, GOAL_SCALE, model)
			stop = GoalEffects.loop(id, home, { scale = GOAL_SCALE, volume = 0.7, parent = model })
		end,
		stop = function()
			if stop then
				stop()
			end
		end,
	}
end

-- A biscuit (Ui.biscuit) as a part, `d` across, facing +Z. An XP token is the same in blue.
type Coin = { face: Color3, rim: Color3, ink: Color3, text: string }
local BISCUIT: Coin = { face = RGB(240, 180, 85), rim = RGB(205, 130, 45), ink = RGB(140, 75, 20), text = "B" }
local XP: Coin = { face = RGB(70, 190, 235), rim = RGB(30, 120, 190), ink = WHITE, text = "XP" }
local function biscuit(coin: Coin, d: number, cf: CFrame, rim: boolean): { BasePart }
	local flat = CFrame.Angles(0, math.pi / 2, 0)
	local b = still(folder :: Folder, "Biscuit", V(d * 0.16, d, d), cf * flat, coin.face)
	b.Shape = Enum.PartType.Cylinder
	local list: { BasePart } = { b }
	if rim then
		for i = 1, 14 do
			local a = i / 14 * 2 * math.pi
			local p = still(folder :: Folder, "Crimp", V(d * 0.15, d * 0.19, d * 0.19), cf * CFrame.new(math.cos(a) * d * 0.48, math.sin(a) * d * 0.48, 0) * flat, coin.rim)
			p.Shape = Enum.PartType.Cylinder
			table.insert(list, p)
		end
		for _, side in { 0, math.pi } do
			local plate = still(folder :: Folder, "Letter", V(d * 0.7, d * 0.7, 0.02), cf * CFrame.Angles(0, side, 0) * CFrame.new(0, 0, d * 0.085), WHITE)
			plate.Transparency = 1
			local gui = Instance.new("SurfaceGui")
			gui.Face = Enum.NormalId.Back
			gui.LightInfluence = 0.3
			gui.CanvasSize = Vector2.new(200, 200)
			gui.Parent = plate
			local l = Instance.new("TextLabel")
			l.Size = UDim2.fromScale(1, 1)
			l.BackgroundTransparency = 1
			l.Font = Enum.Font.GothamBlack
			l.TextSize = if #coin.text > 1 then 110 else 170
			l.TextColor3 = coin.ink
			l.Text = coin.text
			l.Parent = gui
			table.insert(list, plate)
		end
	end
	return list
end

-- One big one, and a shower of small ones.
local function showCoins(coin: Coin, amount: number)
	local parts = biscuit(coin, 2.5, CFrame.identity, true)
	local held = {}
	for _, p in parts do
		table.insert(held, { part = p, at = p.CFrame })
	end
	local began = clock
	steps.prize = function(t)
		local share = ease((clock - began) / 0.9)
		local cf = CFrame.new(AT + PRIZE + V(0, -1.4 * (1 - share) + 0.08 * math.sin(t * 1.6), 0)) * CFrame.Angles(0, (1 - share) * -12 + 0.5 * math.sin(t * 1.3), 0)
		for _, h in held do
			h.part.CFrame = cf * h.at
		end
	end
	local this = token
	task.spawn(function()
		for i = 1, math.clamp(amount // 4, 8, 26) do
			if token ~= this then
				return
			end
			local at = CFrame.new(AT + PRIZE + V(0, -0.3, 0.3)) * CFrame.Angles(0, random:NextNumber(0, 6), random:NextNumber(0, 6))
			local parts2 = biscuit(coin, random:NextNumber(0.45, 0.7), at, false)
			throw(parts2, at, V(random:NextNumber(-7, 7), random:NextNumber(8, 15), random:NextNumber(-3, 5)), anyway(12), 0.25, 2.6, 0.5)
			PackSounds.play("Coin", 1, random:NextNumber(0.9, 1.15))
			task.wait(0.045)
		end
	end)
end

local prize: Prize? = nil -- shown now
local made: Prize? = nil -- waiting out of sight
local function make(item: string): Prize
	local found = Items.find(item) :: Items.Item
	return if found.kind == "card" then makeCard(found.id)
		elseif found.kind == "face" then makeHead(found.id)
		elseif found.kind == "goal" then makeGoal(found.id)
		elseif found.kind == "tape" then makeStick({ HandleTape = found.id, BladeTape = found.id })
		else makeStick({ StickSkin = found.id })
end
local function drop(p: Prize?)
	if p then
		if p.stop then
			p.stop()
		end
		p.model:Destroy()
		if p.extra then
			p.extra:Destroy()
		end
	end
end

-- Gets an item ready out of sight, so its design is drawn by the time the pack opens.
function PackStage.prepare(item: string)
	drop(made)
	made = make(item)
end

-- The pack comes forward and tears open, then what's inside. item: an Items key; else biscuits, or XP.
-- opened() runs as it opens. Yields until then; false if it was replaced meanwhile.
function PackStage.reveal(item: string?, amount: number, xp: boolean, color: Color3, grand: number, quick: boolean, opened: () -> ()): boolean
	local this = token
	local now = pack
	if quick or not now then
		slow = 1
	else
		local from = AT + MIDDLE + packAt.Position
		local began = clock
		local torn = false
		steps.packMove = function(t)
			local s = clock - began
			local share = ease(s / 0.7)
			local wobble = if s > 0.7 then math.sin(t * 60) * 0.05 * math.min(1, (s - 0.7) / 0.35) else 0
			now.model:PivotTo(CFrame.new(from:Lerp(AT + PRIZE + V(0, -0.3, 1), share)) * CFrame.Angles(0, share * 2 * math.pi, wobble))
		end
		while token == this and not torn do
			torn = clock - began > 1.12
			task.wait()
		end
		if token ~= this then
			return false
		end
		steps.packMove = nil :: any
		-- The strip flies off and the rest drops away.
		local ridges: { BasePart } = { now.strip }
		for _, r in now.strip:GetChildren() do
			table.insert(ridges, r :: BasePart)
		end
		local rest: { BasePart } = {}
		for _, p in now.model:GetDescendants() do
			if p:IsA("BasePart") and not table.find(ridges, p) then
				table.insert(rest, p)
			end
		end
		throw(ridges, now.strip.CFrame, V(9, 9, 4), V(2, 3, -14), 0.1, 1.4, 0.3)
		throw(rest, now.model:GetPivot(), V(-1.5, 2, 5), V(3, 0.6, 1), 0.2, 0.75, 0.25)
		pack = nil
		steps.pack = nil :: any
		PackSounds.play("Tear")
	end
	if pack then
		pack.model:Destroy()
		pack = nil
		steps.pack = nil :: any
	end
	tint, tintGoal = color, color
	shake = math.max(shake, 0.2 + grand * 0.06)
	puff(AT + PRIZE, color, 40 + grand * 25, 16 + grand * 3, 0.6, true)
	rays(color, 7 + grand * 2)
	if item then
		local shown = made or make(item)
		made = nil
		prize = shown
		shown.start()
		PackSounds.play("Chime", 0.7 + grand * 0.1, 0.9 + grand * 0.05)
	else
		showCoins(if xp then XP else BISCUIT, amount)
	end
	if grand >= 3 then
		PackSounds.play("Cheer", if grand >= 4 then 1 else 0.7)
	end
	if grand >= 4 then
		PackSounds.play("Horn")
		-- The goal lamps go round.
		local lamp = Instance.new("SpotLight")
		lamp.Color = RGB(255, 40, 30)
		lamp.Brightness = 12
		lamp.Range = 60
		lamp.Angle = 50
		lamp.Face = Enum.NormalId.Front
		local base = still(folder :: Folder, "Lamp", V(0.5, 0.5, 0.5), CFrame.new(AT + V(0, 9, 4)), WHITE)
		base.Transparency = 1
		lamp.Parent = base
		local start = clock
		steps.lamp = function(t)
			base.CFrame = CFrame.new(AT + V(0, 9, 4)) * CFrame.Angles(0, t * 7, 0) * CFrame.Angles(-0.35, 0, 0)
			if clock - start > 3.2 then
				base:Destroy()
				steps.lamp = nil :: any
			end
		end
	end
	opened()
	return true
end

-- ---------------------------------------------------------------- on and off
-- Takes away the block, the pack and whatever was inside. keep: not what prepare() made.
function PackStage.clear(keep: boolean?)
	token += 1
	slow = 1
	clearBlock()
	if pack then
		pack.model:Destroy()
		pack = nil
	end
	drop(prize)
	prize = nil
	if not keep then
		drop(made)
		made = nil
	end
	table.clear(steps)
	for _, b in bits do
		for _, p in b.parts do
			p.part:Destroy()
		end
	end
	table.clear(bits)
	if folder then
		for _, child in folder:GetChildren() do
			if child:GetAttribute("Stays") ~= true then
				child:Destroy()
			end
		end
	end
	table.clear(pucks)
	table.clear(flying)
end

local DARK: { [string]: any } = {
	Ambient = RGB(74, 84, 108),
	OutdoorAmbient = RGB(74, 84, 108),
	Brightness = 0.5,
}

function PackStage.open()
	if folder then
		return
	end
	PackSounds.load()
	local rink = buildRink()
	for _, child in rink:GetChildren() do
		child:SetAttribute("Stays", true)
	end
	folder = rink
	local saved = {}
	for name, value in DARK do
		saved[name] = (Lighting :: any)[name];
		(Lighting :: any)[name] = value
	end
	before = { camera = workspace.CurrentCamera.CFrame, lighting = saved }
	player:SetAttribute("OwnCamera", true)
end

function PackStage.close()
	if not folder then
		return
	end
	PackStage.clear()
	folder:Destroy()
	folder = nil
	PackSounds.stop()
	if before then
		for name, value in before.lighting do
			(Lighting :: any)[name] = value
		end
		workspace.CurrentCamera.CFrame = before.camera
		before = nil
	end
	player:SetAttribute("OwnCamera", false) -- CameraController takes it back
end

RunService:BindToRenderStep("PackStage", Enum.RenderPriority.Camera.Value + 2, function(real: number)
	local camera = workspace.CurrentCamera
	if not folder or not camera then
		return
	end
	local dt = math.min(real, 0.05) * slow
	clock += dt
	for _, step in table.clone(steps) do
		step(clock, dt)
	end
	stepPucks(dt)
	stepBits(dt)

	tint = tint:Lerp(tintGoal, 1 - math.exp(-dt / 0.06))
	if block then
		local pulse = 0.5 + 0.5 * math.sin(clock * (3 + heat * 9))
		local home = AT + MIDDLE + V(0, blockDrop, 0)
		for _, c in cracks do
			local share = math.clamp((clock - c.at) / 0.05, 0, 1)
			if share > 0 then
				local tip = c.a:Lerp(c.b, share)
				local size = (tip - c.a).Magnitude
				c.part.Transparency = 0
				c.part.Color = forNeon(tint):Lerp(WHITE, 0.08 * pulse)
				c.part.Size = V(c.wide, c.wide, size + c.wide * 0.6)
				c.part.CFrame = CFrame.lookAt(home + (c.a + tip) / 2 + V(0, 0, 0.02), home + tip + V(0, 0, 0.02), V(0, 0, 1))
			end
		end
		if core and shell and glow then
			core.Color = ICE:Lerp(forNeon(tint), math.min(1, heat * 2))
			core.Transparency = 0.84 - heat * (0.3 + 0.15 * pulse)
			shell.Color = ICE:Lerp(tint, heat * 0.7)
			glow.Color = tint
			glow.Brightness = 0.6 + heat * (1.3 + 1.1 * pulse)
		end
	end

	-- The camera: a little after the mouse, shaken by hits, pushed in by them.
	local size = camera.ViewportSize
	local mouse = UserInputService:GetMouseLocation()
	local goal = if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
		then V((mouse.X / size.X - 0.5) * 1.5, (0.5 - mouse.Y / size.Y) * 0.7, 0)
		else V(math.sin(clock * 0.5) * 0.4, 0, 0)
	look = look:Lerp(goal, 1 - math.exp(-real / 0.18))
	shake *= math.exp(-real / 0.13)
	punch *= math.exp(-real / 0.16)
	local n = os.clock() * 28
	local off = V(math.noise(n, 1), math.noise(n, 2), 0) * shake * 1.6
	-- Tall screens step back so the block still fits.
	local fit = math.max(1, 0.95 / (size.X / size.Y))
	local eye = LOOK + (EYE - LOOK) * fit
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = FOV - punch * 1.6
	camera.CFrame = CFrame.lookAt(AT + eye + look + off, AT + LOOK + off * 0.6) * CFrame.Angles(0, 0, math.noise(n, 3) * shake * 0.06)
end)

return PackStage
