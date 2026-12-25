--!strict
-- GoalEffects (client only): plays a goal effect (GoalCosmetics) at a net. Look and sound only:
-- nothing here can touch the puck, the skaters or anything the server sees.
--
-- GoalEffectsMatch plays them when someone scores, ReplayController in the replay, and Customize
-- and PackStage as a preview, at any size.
--
-- What happens in each one is in GoalEffectDesigns. A design works in goal space, in studs: the
-- origin is on the ice in the middle of the goal line, +X along the line, +Y up, and +Z into the
-- net, so skaters shoot from -Z. Everything is made of plain parts, so it needs no uploads.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Config)
local SoundLevels = require(script.Parent:WaitForChild("SoundLevels"))
local GoalCosmetics = require(ReplicatedStorage.GoalCosmetics)
local Designs = require(script.Parent:WaitForChild("GoalEffectDesigns"))
local PreviewSkater = require(script.Parent:WaitForChild("PreviewSkater"))

local R, G = Config.Rink, Config.Goal
local V = Vector3.new
local GRAVITY = 38
local FADE = 0.4 -- s, everything together at the end
local NET_TOP = G.Height + 0.2
local TOUCH_SHARE = 0.55 -- of the pieces, on phones and tablets

local GoalEffects = {}
GoalEffects.Length = 3.4 -- s an effect lasts, the fade included

-- ---------------------------------------------------------------- sounds
-- From the Creator Store ("Pro Sound Effects"). from, to: s in the recording.
type Clip = { asset: string, from: number, to: number, volume: number, fade: number? }
local CLIPS: { [string]: Clip } = {
	Splash = { asset = "rbxassetid://9120585252", from = 0.1, to = 2, volume = 1.5, fade = 0.4 }, -- "Water Splash Big Water Splash Dive In 1"
	Drip = { asset = "rbxassetid://9126179016", from = 0.23, to = 0.6, volume = 3 }, -- "Water Drip Distant Single Splattering Drops"
	Tub = { asset = "rbxassetid://9120796401", from = 0.19, to = 1.5, volume = 0.8, fade = 0.2 }, -- "Wood Barrel Impact Junk Dropping On Ground 2"
	Cloth = { asset = "rbxassetid://9113820125", from = 0.03, to = 0.2, volume = 0.5 }, -- "Cloth Flap 19"
	Flop = { asset = "rbxassetid://9114447546", from = 1.13, to = 1.6, volume = 0.6 }, -- "Fish Flop Gooshy 1"
	Boom = { asset = "rbxassetid://9125484743", from = 0, to = 3, volume = 0.7, fade = 0.8 }, -- "Deep Hits Big Reverberant Booms Rumbling"
	Suck = { asset = "rbxassetid://9120736375", from = 1.75, to = 3.3, volume = 1.1, fade = 0.1 }, -- "Whoosh Suction 2"
	Scatter = { asset = "rbxassetid://9113382521", from = 0.15, to = 3.2, volume = 1.6, fade = 0.5 }, -- "Beads Scatter 2"
	Freeze = { asset = "rbxassetid://9114858588", from = 0.3, to = 1.1, volume = 0.7, fade = 0.2 }, -- "Ice Crackle Large Block Cracks 3"
	Crack = { asset = "rbxassetid://9114858761", from = 0.22, to = 0.72, volume = 0.9 }, -- "Ice Cracks 2"
	Shatter = { asset = "rbxassetid://9114856215", from = 0.33, to = 1.7, volume = 1.4, fade = 0.2 }, -- "Ice Block Drop To Concrete Shatter 2"
	Pieces = { asset = "rbxassetid://9125610574", from = 0.48, to = 1.9, volume = 0.7, fade = 0.2 }, -- "Ice Break Small Pieces Break Fall"
	Shimmer = { asset = "rbxassetid://9116418035", from = 0.45, to = 3, volume = 1.4, fade = 0.8 }, -- "Magic Tone Falling Shimmer Flanged 3"
}
local VOICES = 3 -- of each sound at once
type Voice = { player: AudioPlayer, plays: number, owner: any }
local voices: { [string]: { Voice } } = {}
local turn: { [string]: number } = {}
if Config.Sound.Enabled then
	local f = Instance.new("Folder")
	f.Name = "GoalEffectSounds"
	local out = SoundLevels.fader("Effects")
	for name, clip in CLIPS do
		voices[name] = {}
		for i = 1, VOICES do
			local p = Instance.new("AudioPlayer")
			p.Name = name .. i
			p.Asset = clip.asset
			p.Parent = f
			local w = Instance.new("Wire")
			w.SourceInstance, w.TargetInstance = p, out
			w.Parent = p
			voices[name][i] = { player = p, plays = 0, owner = nil }
		end
	end
	f.Parent = SoundService
end

local function silence(v: Voice, time: number)
	v.plays += 1
	local this = v.plays
	TweenService:Create(v.player, TweenInfo.new(time), { Volume = 0 }):Play()
	task.delay(time, function()
		if v.plays == this then
			v.player:Stop()
		end
	end)
end

local function sound(owner: any, name: string, volume: number, pitch: number)
	local list, clip = voices[name], CLIPS[name]
	if not list or volume <= 0 then
		return
	end
	turn[name] = (turn[name] or 0) % #list + 1
	local v = list[turn[name]]
	local p = v.player
	if not p.IsReady then
		return
	end
	v.plays += 1
	v.owner = owner
	local this = v.plays
	p:Stop()
	p.Volume = math.min(3, clip.volume * volume)
	p.PlaybackSpeed = pitch
	p.TimePosition = clip.from
	p:Play()
	local fade = clip.fade or 0.06
	task.delay(math.max(0, (clip.to - clip.from) / pitch - fade), function()
		if v.plays == this then
			silence(v, fade)
		end
	end)
end

-- ---------------------------------------------------------------- a playing effect
type Bit = {
	parts: { { part: BasePart, at: CFrame } },
	cf: CFrame,
	v: Vector3,
	spin: Vector3, -- radians/s
	half: number, -- its middle rests this high
	life: number,
	gravity: number,
	bounce: number,
	upright: CFrame?, -- it settles standing up, turned this way
	down: number, -- s since it first landed; 0 = still in the air
}
-- How a thrown thing behaves; all optional.
export type Throw = { half: number?, life: number?, gravity: number?, bounce: number?, upright: boolean? }
export type Puff = { color: Color3, count: number, speed: number, size: number, sparks: boolean?, up: number?, spread: number?, life: number?, area: Vector3?, inward: boolean? }

local Effect = {}
Effect.__index = Effect
type Fields = {
	at: CFrame, scale: number, volume: number, share: number, mood: boolean,
	t: number, folder: Folder, bits: { Bit }, steps: { (t: number, dt: number) -> () },
	later: { { t: number, run: () -> () } }, stopped: boolean, extra: { Instance }, random: Random,
}
export type Effect = typeof(setmetatable({} :: Fields, Effect))

local running: { [any]: boolean } = {}

function Effect.num(self: Effect, low: number, high: number): number
	return self.random:NextNumber(low, high)
end
function Effect.any(self: Effect, amount: number): Vector3
	return V(self:num(-amount, amount), self:num(-amount, amount), self:num(-amount, amount))
end
-- How many pieces to use where the design would like n.
function Effect.many(self: Effect, n: number): number
	return math.max(1, math.round(n * self.share))
end
function Effect.world(self: Effect, cf: CFrame): CFrame
	return self.at * (CFrame.new(cf.Position * self.scale) * cf.Rotation)
end
-- look: "Ball", "Cylinder" (along X), "Wedge", "Egg" (a ball of any proportions), or a block.
function Effect.part(self: Effect, size: Vector3, cf: CFrame, color: Color3, look: string?, clear: number?): Part
	local p = PreviewSkater.still(nil :: any, "Piece", size * self.scale, self:world(cf), color)
	if look == "Egg" then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	elseif look then
		p.Shape = (Enum.PartType :: any)[look]
	end
	p.Transparency = clear or 0
	p.Parent = self.folder
	return p
end
function Effect.glow(self: Effect, size: Vector3, cf: CFrame, color: Color3, look: string?, clear: number?): Part
	local p = self:part(size, cf, color, look, clear)
	p.Material = Enum.Material.Neon
	return p
end
function Effect.move(self: Effect, p: BasePart, cf: CFrame, size: Vector3?)
	if size then
		p.Size = (size * self.scale):Max(V(0.01, 0.01, 0.01))
	end
	p.CFrame = self:world(cf)
end
-- Runs every frame.
function Effect.each(self: Effect, step: (t: number, dt: number) -> ())
	table.insert(self.steps, step)
end
-- Runs once, t seconds into the effect.
function Effect.when(self: Effect, t: number, run: () -> ())
	table.insert(self.later, { t = t, run = run })
end
function Effect.sound(self: Effect, name: string, volume: number?, pitch: number?)
	sound(self, name, (volume or 1) * self.volume, pitch or 1)
end
function Effect.light(self: Effect, p: Vector3, color: Color3, range: number, brightness: number): PointLight
	local spot = self:part(V(0.1, 0.1, 0.1), CFrame.new(p), color, nil, 1)
	local l = Instance.new("PointLight")
	l.Color, l.Range, l.Brightness = color, range * self.scale, brightness
	l.Parent = spot
	return l
end
-- Lets go of parts (placed where they should start, round `middle`).
function Effect.throw(self: Effect, parts: { BasePart }, middle: CFrame, v: Vector3, spin: Vector3, how: Throw?)
	local h: Throw = how or {}
	local list = {}
	local from = self:world(middle)
	for _, p in parts do
		table.insert(list, { part = p, at = from:ToObjectSpace(p.CFrame) })
	end
	table.insert(self.bits, {
		parts = list,
		cf = middle,
		v = v,
		spin = spin,
		half = h.half or 0.1,
		life = h.life or math.huge,
		gravity = h.gravity or GRAVITY,
		bounce = h.bounce or 0.3,
		upright = if h.upright then CFrame.Angles(self:num(-0.12, 0.12), self:num(0, 6.28), self:num(-0.12, 0.12)) else nil,
		down = 0,
	})
end
-- Smoke-like dust, or sparks, once. up: 1 = straight up, spreading by `spread` degrees.
function Effect.puff(self: Effect, p: Vector3, o: Puff)
	local s = self.scale
	local spot = self:part(o.area or V(0.4, 0.4, 0.4), CFrame.new(p), o.color, nil, 1)
	local e = Instance.new("ParticleEmitter")
	e.Texture = if o.sparks then "rbxasset://textures/particles/sparkles_main.dds" else "rbxasset://textures/particles/smoke_main.dds"
	e.Color = ColorSequence.new(o.color)
	e.LightEmission = if o.sparks then 1 else 0.2
	local size = o.size * s
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, if o.sparks then size else size * 0.4), NumberSequenceKeypoint.new(1, if o.sparks then 0 else size) })
	e.Transparency = NumberSequence.new(if o.sparks then 0 else 0.45, 1)
	local life = o.life or 0.9
	e.Lifetime = NumberRange.new(life * 0.45, life)
	e.Speed = NumberRange.new(o.speed * 0.3 * s, o.speed * s)
	e.EmissionDirection = Enum.NormalId.Top
	local spread = if o.up then o.spread or 30 else 180
	e.SpreadAngle = Vector2.new(spread, spread)
	e.Drag = if o.up then 1.2 else 3
	e.Acceleration = V(0, (if o.up then -22 elseif o.sparks then -8 else -1) * s, 0)
	e.Rotation = NumberRange.new(0, 360)
	if o.inward then
		e.Shape = Enum.ParticleEmitterShape.Sphere
		e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		e.Drag, e.Acceleration = 0, Vector3.zero
	end
	e.Enabled = false
	e.Parent = spot
	e:Emit(self:many(o.count))
end
-- Tints the whole screen, only in a real goal or its replay. nil for a preview.
function Effect.screen(self: Effect): ColorCorrectionEffect?
	if not self.mood then
		return nil
	end
	local c = Instance.new("ColorCorrectionEffect")
	c.Name = "GoalEffectScreen"
	c.Parent = workspace.CurrentCamera
	table.insert(self.extra, c)
	return c
end

-- The height of what's under a point: the net's top and sloping back, or the ice.
local function under(p: Vector3): number
	if math.abs(p.X) < G.Width / 2 + 0.2 and p.Z > -0.15 and p.Z < G.BaseDepth then
		local top = if p.Z < G.TopDepth then NET_TOP else NET_TOP * (G.BaseDepth - p.Z) / (G.BaseDepth - G.TopDepth)
		if p.Y > top - 0.9 then
			return top
		end
	end
	return 0
end

local moved: { BasePart }, places: { CFrame } = {}, {}
local function stepBits(self: Effect, dt: number)
	for i = #self.bits, 1, -1 do
		local b = self.bits[i]
		b.life -= dt
		if b.life <= 0 then
			for _, p in b.parts do
				p.part:Destroy()
			end
			self.bits[i] = self.bits[#self.bits]
			table.remove(self.bits)
			continue
		end
		if b.down > 0.7 and b.v.Magnitude < 0.8 then
			continue -- lies still
		end
		b.v -= V(0, b.gravity * dt, 0)
		local p = b.cf.Position + b.v * dt
		local ground = under(p) + b.half
		if p.Y < ground and b.v.Y < 0 then
			p = V(p.X, ground, p.Z)
			local net = ground > b.half + 0.01
			local keep = if net then 0.35 else 0.62
			b.v = V(b.v.X * keep, if net or b.v.Y > -2.5 then 0 else -b.v.Y * b.bounce, b.v.Z * keep)
			b.spin *= if net then 0.2 else 0.5
			b.down = math.max(b.down, 0.001)
		end
		if b.down > 0 then
			b.down += dt
		end
		local turned = CFrame.Angles(b.spin.X * dt, b.spin.Y * dt, b.spin.Z * dt) * b.cf.Rotation
		if b.upright and b.down > 0 then
			b.spin *= math.exp(-dt / 0.08)
			turned = turned:Lerp(b.upright, 1 - math.exp(-dt / 0.09))
		end
		b.cf = CFrame.new(p) * turned
		local at = self:world(b.cf)
		for _, piece in b.parts do
			table.insert(moved, piece.part)
			table.insert(places, at * piece.at)
		end
	end
end

function Effect.stop(self: Effect)
	if self.stopped then
		return
	end
	self.stopped = true
	running[self] = nil
	self.folder:Destroy()
	for _, x in self.extra do
		x:Destroy()
	end
	for _, list in voices do
		for _, v in list do
			if v.owner == self then
				v.owner = nil
				silence(v, 0.3)
			end
		end
	end
end

RunService.RenderStepped:Connect(function(real: number)
	local dt = math.min(real, 0.05)
	table.clear(moved)
	table.clear(places)
	for effect in table.clone(running) do
		local self = effect :: Effect
		self.t += dt
		if self.t >= GoalEffects.Length then
			self:stop()
			continue
		end
		local ok, problem = pcall(function()
			for i = #self.later, 1, -1 do
				local l = self.later[i]
				if self.t >= l.t then
					table.remove(self.later, i)
					l.run()
				end
			end
			for _, step in self.steps do
				step(self.t, dt)
			end
			stepBits(self, dt)
		end)
		if not ok then
			warn("[GoalEffects]", problem)
			self:stop()
			continue
		end
		local gone = (self.t - (GoalEffects.Length - FADE)) / FADE
		if gone > 0 then
			for _, d in self.folder:GetDescendants() do
				if d:IsA("BasePart") then
					d.LocalTransparencyModifier = gone
				elseif d:IsA("Light") then
					d.Brightness *= 0.85
				end
			end
		end
	end
	if #moved > 0 then
		workspace:BulkMoveTo(moved, places, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)

-- ---------------------------------------------------------------- playing them
-- Where the goal at this end stands (side: 1 = +X, -1 = -X).
function GoalEffects.place(side: number): CFrame
	local p = V(R.Center.X + side * (R.HalfLength - G.LineFromEnd), R.IceY, R.Center.Z)
	return CFrame.lookAt(p, p - V(side, 0, 0))
end

-- scale: of a small copy of the goal. volume: 0 = silent. mood: it may tint the screen.
export type Options = { scale: number?, volume: number?, mood: boolean?, parent: Instance? }
function GoalEffects.play(id: any, at: CFrame, options: Options?): Effect
	local o: Options = options or {}
	local folder = Instance.new("Folder")
	folder.Name = "GoalEffect"
	local self = setmetatable({
		at = at,
		scale = o.scale or 1,
		volume = o.volume or 1,
		share = if UserInputService.PreferredInput == Enum.PreferredInput.Touch then TOUCH_SHARE else 1,
		mood = o.mood == true,
		t = 0,
		folder = folder,
		bits = {},
		steps = {},
		later = {},
		stopped = false,
		extra = {},
		random = Random.new(),
	}, Effect) :: any
	folder.Parent = o.parent or workspace
	running[self] = true
	local ok, problem = pcall(Designs[GoalCosmetics.get(id).id], self)
	if not ok then
		warn("[GoalEffects]", problem)
		self:stop()
	end
	return self
end

-- Over and over, for a preview. Returns what stops it.
function GoalEffects.loop(id: any, at: CFrame, options: Options?): () -> ()
	local on = true
	local now: Effect? = nil
	task.spawn(function()
		while on do
			now = GoalEffects.play(id, at, options)
			task.wait(GoalEffects.Length + 0.5)
		end
	end)
	return function()
		on = false
		if now then
			now:stop()
		end
	end
end

-- The net itself, without anything to bump into, for a preview.
function GoalEffects.net(at: CFrame, scale: number, parent: Instance): Model
	local look = workspace:WaitForChild("Rink"):WaitForChild("Goals"):WaitForChild("GoalEast"):WaitForChild("Look")
	local model = Instance.new("Model")
	model.Name = "Net"
	local home = GoalEffects.place(1)
	for _, d in look:GetDescendants() do
		if d:IsA("BasePart") then
			local p = d:Clone()
			p.Anchored = true
			p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
			local cf = home:ToObjectSpace(d.CFrame)
			p.Size = d.Size * scale
			p.CFrame = at * (CFrame.new(cf.Position * scale) * cf.Rotation)
			p.Parent = model
		end
	end
	model.Parent = parent
	return model
end

return GoalEffects
