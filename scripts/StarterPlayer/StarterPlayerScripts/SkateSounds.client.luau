--!strict
-- SkateSounds (client only, sound only): the sound of skates on ice.
-- Every skater has two looped layers cut from one recording:
--   * Glide: a soft hiss. Louder, crisper and a little higher the faster they go.
--   * Dig: the scrape of the edges biting. It follows how hard they really turn (sideways
--     slide) or brake (speed lost), so it lands exactly when the skates dig in. Turns are
--     softer, deeper and duller than stops.
-- Both are silent when standing, in the air or knocked down, and during goal replays.
-- Your own plays straight to your speakers, quietly; everyone else's comes from where they
-- are on the ice. It only reads the skaters, so it can't affect the simulation.
-- Settings: Config.Sound.Skate.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage.Config)
local SoundLevels = require(script.Parent:WaitForChild("SoundLevels"))

local C = Config.Sound.Skate
local GLIDE, DIG = C.Glide, C.Dig
if not Config.Sound.Enabled then
	return
end

local IMPACT_DROP = 3 -- studs/s lost in one frame: hit something, not braking

local localPlayer = Players.LocalPlayer
local skaterFolder = workspace:WaitForChild("Skaters")
local match = ReplicatedStorage:WaitForChild("Match")

type Layer = { player: AudioPlayer, full: number, level: number }
type Skate = {
	root: BasePart,
	folder: Folder,
	spot: Attachment?, -- where others' sound comes from
	glide: Layer,
	dig: Layer,
	tone: AudioFilter,
	digTone: AudioFilter,
	lastSpeed: number,
	brake: number, -- studs/s^2 being lost, eased
	digPitch: number,
	digStopping: boolean, -- the stop part is loaded (else the turn part)
}
local skates: { [Instance]: Skate } = {}

local folder = Instance.new("Folder")
folder.Name = "SkateSounds"
folder.Parent = SoundService

local function wire(from: Instance, to: Instance, parent: Instance?)
	local w = Instance.new("Wire")
	w.SourceInstance = from
	w.TargetInstance = to
	w.Parent = parent or to
end

local function layer(name: string, settings: any, part: NumberRange, mine: boolean, parent: Instance): Layer
	local player = Instance.new("AudioPlayer")
	player.Name = name
	player.Asset = C.Asset
	player.LoopRegion = part
	player.Looping = true
	player.Volume = 0
	player.Parent = parent
	return { player = player, full = if mine then settings.OwnVolume else settings.OthersVolume, level = 0 }
end

-- Softens the highs of what `from` plays.
local function lowpass(name: string, frequency: number, from: Instance, parent: Instance): AudioFilter
	local filter = Instance.new("AudioFilter")
	filter.Name = name
	filter.FilterType = Enum.AudioFilterType.Lowpass12dB
	filter.Frequency = frequency
	filter.Parent = parent
	wire(from, filter)
	return filter
end

local function build(skater: Instance, root: BasePart): Skate
	local mine = skater:GetAttribute("UserId") == localPlayer.UserId
	local holder = Instance.new("Folder")
	holder.Name = skater.Name

	local glide = layer("Glide", GLIDE, NumberRange.new(GLIDE.LoopStart, GLIDE.LoopEnd), mine, holder)
	local dig = layer("Dig", DIG, DIG.TurnPart, mine, holder)
	local tone = lowpass("GlideTone", GLIDE.LowTone, glide.player, holder)
	local digTone = lowpass("DigTone", DIG.TurnTone, dig.player, holder)

	local spot: Attachment? = nil
	local out: Instance
	if mine then
		out = SoundLevels.fader("Effects")
	else
		-- An emitter sounds from its parent's position. This point is moved onto the Root every
		-- frame, so nothing is added to the simulated body. (AudioEmitter.PositionInstance would
		-- do this directly, but Roblox hasn't enabled it yet, 2026-12-22.)
		local point = Instance.new("Attachment")
		point.Name = "SkateSound"
		point.Parent = workspace.Terrain
		spot = point
		local emitter = Instance.new("AudioEmitter")
		SoundLevels.place(emitter)
		emitter:SetDistanceAttenuation({ [C.NearDistance] = 1, [C.FarDistance * 0.4] = 0.35, [C.FarDistance] = 0 })
		emitter.Parent = point
		out = emitter
	end
	wire(tone, out, holder)
	wire(digTone, out, holder)
	holder.Parent = folder
	return {
		root = root,
		folder = holder,
		spot = spot,
		glide = glide,
		dig = dig,
		tone = tone,
		digTone = digTone,
		lastSpeed = 0,
		brake = 0,
		digPitch = 1,
		digStopping = false,
	}
end

local function drop(skater: Instance)
	local s = skates[skater]
	if s then
		skates[skater] = nil
		s.folder:Destroy()
		if s.spot then
			s.spot:Destroy()
		end
	end
end

local function track(skater: Instance)
	local root = skater:WaitForChild("Root", 10)
	if root and root:IsA("BasePart") and skater.Parent == skaterFolder and not skates[skater] then
		skates[skater] = build(skater, root)
	end
end
skaterFolder.ChildAdded:Connect(track)
skaterFolder.ChildRemoved:Connect(drop)
for _, child in skaterFolder:GetChildren() do
	task.spawn(track, child)
end

-- Eases a layer toward `target` (0..1), starting and stopping its player around silence.
-- Returns true when it starts from silence.
local function drive(l: Layer, target: number, easeTime: number, dt: number, startAt: number): boolean
	l.level += (target - l.level) * (1 - math.exp(-3 * dt / easeTime))
	local started = false
	if l.level < 0.002 and target == 0 then
		l.level = 0
		if l.player.IsPlaying then
			l.player:Stop()
		end
	elseif not l.player.IsPlaying and l.player.IsReady then
		l.player.TimePosition = startAt
		l.player:Play()
		started = true
	end
	l.player.Volume = l.level * l.full
	return started
end

local function range(x: number, low: number, high: number): number
	return math.clamp((x - low) / (high - low), 0, 1)
end

RunService.PreRender:Connect(function(dt: number)
	local replay = match:GetAttribute("State") == "Replay"
	for _, s in skates do
		local root = s.root
		if s.spot then
			s.spot.WorldPosition = root.Position
		end
		local v = root.AssemblyLinearVelocity
		local speed = math.sqrt(v.X * v.X + v.Z * v.Z)
		local fast = range(speed, C.MinSpeed, C.FullSpeed)

		-- How hard the edges bite: sideways slide, or speed being lost.
		local heading = root:GetAttribute("Heading") :: number?
		local slip = if heading then math.abs(v.X * math.cos(heading) - v.Z * math.sin(heading)) else 0
		local lost = s.lastSpeed - speed
		s.lastSpeed = speed
		local braking = if lost > 0 and lost < IMPACT_DROP then lost / dt else 0
		s.brake += (braking - s.brake) * (1 - math.exp(-dt / 0.04))
		local stop = range(s.brake, DIG.BrakeMin, DIG.BrakeFull)
		local turn = range(slip, DIG.SlipMin, DIG.SlipFull) * DIG.TurnVolume
		local bite = math.max(turn, stop) * math.min(speed / DIG.FadeSpeed, 1)

		local down = ((root:GetAttribute("DownFrames") :: number?) or 0) > 0
		if replay or down or root:GetAttribute("Airborne") == true or speed < C.MinSpeed then
			fast, bite = 0, 0
		end

		-- A random spot in the glide, so skaters don't sound in step with each other.
		drive(s.glide, fast ^ GLIDE.Curve, GLIDE.FadeTime, dt, GLIDE.LoopStart + math.random() * (GLIDE.LoopEnd - GLIDE.LoopStart))
		s.glide.player.PlaybackSpeed = GLIDE.LowPitch + (GLIDE.HighPitch - GLIDE.LowPitch) * fast
		s.tone.Frequency = GLIDE.LowTone * (GLIDE.HighTone / GLIDE.LowTone) ^ fast

		local stopping = stop > turn
		local ease = if bite <= s.dig.level then DIG.Release elseif stopping then DIG.StopAttack else DIG.TurnAttack
		-- A stop jumps to its own part, even in the middle of a turn; it's kept until silent.
		local digPlayer = s.dig.player
		if bite > 0 and stopping ~= s.digStopping and (stopping or not digPlayer.IsPlaying) then
			s.digStopping = stopping
			digPlayer.LoopRegion = if stopping then DIG.StopPart else DIG.TurnPart
			digPlayer.TimePosition = digPlayer.LoopRegion.Min
		end
		if drive(s.dig, bite, ease, dt, digPlayer.LoopRegion.Min) then
			s.digPitch = 1 + (math.random() * 2 - 1) * DIG.PitchSpread
		end
		digPlayer.PlaybackSpeed = (DIG.TurnPitch + (DIG.StopPitch - DIG.TurnPitch) * stop) * s.digPitch
		s.digTone.Frequency = DIG.TurnTone * (DIG.StopTone / DIG.TurnTone) ^ stop
	end
end)
