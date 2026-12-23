--!strict
-- StickSounds (client only, sound only): stick blades on the ice.
--   * Scrape: a soft, dry slide that follows how fast the blade is really being moved over
--     the ice. It counts movement relative to the skater, plus a small share of their skating,
--     so just skating with the blade down doesn't drone.
--   * Knock: the blade coming down on the ice, as loud as it fell fast, and a lighter one
--     when it's picked up.
-- Every sound comes from the blade itself. It only reads the blades, so it can't affect the
-- simulation. Silent during goal replays and while knocked down.
-- Settings: Config.Sound.Stick.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage.Config)

local C = Config.Sound.Stick
local SCRAPE, KNOCK = C.Scrape, C.Knock
if not Config.Sound.Enabled then
	return
end

local ICE_Y = Config.Rink.IceY
local MAX_SPEED = Config.Stick.MaxSweepSpeed
local localPlayer = Players.LocalPlayer
local skaterFolder = workspace:WaitForChild("Skaters")
local match = ReplicatedStorage:WaitForChild("Match")

type Stick = {
	root: BasePart,
	blade: BasePart,
	folder: Folder,
	point: Attachment,
	scrape: AudioPlayer,
	band: AudioFilter,
	knock: AudioPlayer,
	share: number,
	level: number, -- scrape, 0..1
	lastAt: Vector3?, -- the blade relative to the body, last frame
	own: number, -- studs/s the blade moves relative to the body, eased
	lifted: boolean,
	lastLow: number, -- the blade's height last frame
	fall: number, -- how fast it has been coming down lately, studs/s
	rise: number, -- and going up
	downAt: number, -- os.clock of the last knock of each kind
	upAt: number,
	knockVolume: number,
	knockEnd: number, -- s in the recording
}
local sticks: { [Instance]: Stick } = {}

local folder = Instance.new("Folder")
folder.Name = "StickSounds"
folder.Parent = SoundService

local function wire(from: Instance, to: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance = from
	w.TargetInstance = to
	w.Parent = to
end

local function source(name: string, asset: string, filterType: Enum.AudioFilterType, tone: number, parent: Instance, out: Instance): (AudioPlayer, AudioFilter)
	local player = Instance.new("AudioPlayer")
	player.Name = name
	player.Asset = asset
	player.Volume = 0
	player.Parent = parent
	local filter = Instance.new("AudioFilter")
	filter.FilterType = filterType
	filter.Frequency = tone
	filter.Parent = player
	wire(player, filter)
	wire(filter, out)
	return player, filter
end

local function build(skater: Instance, root: BasePart, blade: BasePart): Stick
	local holder = Instance.new("Folder")
	holder.Name = skater.Name
	-- Moved onto the blade every frame, so nothing is added to the simulated stick.
	local point = Instance.new("Attachment")
	point.Name = "StickSound"
	point.Parent = workspace.Terrain
	local emitter = Instance.new("AudioEmitter")
	emitter:SetDistanceAttenuation({ [C.NearDistance] = 1, [C.FarDistance * 0.4] = 0.35, [C.FarDistance] = 0 })
	emitter.Parent = point

	local scrape, band = source("Scrape", SCRAPE.Asset, Enum.AudioFilterType.Bandpass, SCRAPE.LowTone, holder, emitter)
	scrape.LoopRegion = SCRAPE.Part
	scrape.Looping = true
	local knock = source("Knock", KNOCK.Asset, Enum.AudioFilterType.Lowpass12dB, KNOCK.Tone, holder, emitter)
	holder.Parent = folder
	return {
		root = root,
		blade = blade,
		folder = holder,
		point = point,
		scrape = scrape,
		band = band,
		knock = knock,
		share = if skater:GetAttribute("UserId") == localPlayer.UserId then 1 else C.OthersVolume,
		level = 0,
		lastAt = nil,
		own = 0,
		lifted = false,
		lastLow = 0,
		fall = 0,
		rise = 0,
		downAt = 0,
		upAt = 0,
		knockVolume = 0,
		knockEnd = 0,
	}
end

local function drop(skater: Instance)
	local s = sticks[skater]
	if s then
		sticks[skater] = nil
		s.folder:Destroy()
		s.point:Destroy()
	end
end

local function track(skater: Instance)
	local root = skater:WaitForChild("Root", 10)
	local held = skater:WaitForChild("Stick", 10)
	local blade = held and held:WaitForChild("Blade", 10)
	if root and root:IsA("BasePart") and blade and blade:IsA("BasePart") and skater.Parent == skaterFolder and not sticks[skater] then
		sticks[skater] = build(skater, root, blade)
	end
end
skaterFolder.ChildAdded:Connect(track)
skaterFolder.ChildRemoved:Connect(drop)
for _, child in skaterFolder:GetChildren() do
	task.spawn(track, child)
end

local function range(x: number, low: number, high: number): number
	return math.clamp((x - low) / (high - low), 0, 1)
end

-- Height of the blade's lowest corner above the ice.
local function lowest(blade: BasePart): number
	local cf, half = blade.CFrame, blade.Size / 2
	return cf.Y - math.abs(cf.XVector.Y) * half.X - math.abs(cf.YVector.Y) * half.Y - math.abs(cf.ZVector.Y) * half.Z - ICE_Y
end

local function knock(s: Stick, speed: number, volume: number, pitch: number)
	if not s.knock.IsReady then
		return
	end
	s.knockVolume = volume * s.share * (KNOCK.Softest + (1 - KNOCK.Softest) * range(speed, KNOCK.MinSpeed, KNOCK.FullSpeed))
	local clip = KNOCK.Clips[math.random(#KNOCK.Clips)]
	s.knockEnd = clip[2]
	s.knock:Stop()
	s.knock.PlaybackSpeed = pitch * (1 + (math.random() * 2 - 1) * KNOCK.PitchSpread)
	s.knock.TimePosition = clip[1]
	s.knock.Volume = s.knockVolume
	s.knock:Play()
end

RunService.PreRender:Connect(function(dt: number)
	local replay = match:GetAttribute("State") == "Replay"
	local now = os.clock()
	for _, s in sticks do
		local blade = s.blade
		s.point.WorldPosition = blade.Position
		local low = lowest(blade)
		local touching = low < C.TouchHeight
		local quiet = replay or ((s.root:GetAttribute("DownFrames") :: number?) or 0) > 0

		-- Scrape.
		-- Speed from how far the blade really moved since the last frame: someone else's stick
		-- mostly moves through server updates, and its velocity property then reads 0.
		local body = s.root.AssemblyLinearVelocity
		local at = (blade.Position - s.root.Position) * Vector3.new(1, 0, 1)
		local moved = math.min((at - (s.lastAt or at)).Magnitude / dt, MAX_SPEED)
		s.lastAt = at
		s.own += (moved - s.own) * (1 - math.exp(-dt / 0.03))
		local speed = s.own + SCRAPE.SkateShare * Vector3.new(body.X, 0, body.Z).Magnitude
		local target = if touching and not quiet then range(speed, SCRAPE.MinSpeed, SCRAPE.FullSpeed) else 0
		local ease = if target > s.level then SCRAPE.Attack else SCRAPE.Release
		s.level += (target - s.level) * (1 - math.exp(-3 * dt / ease))
		if s.level < 0.002 and target == 0 then
			s.level = 0
			if s.scrape.IsPlaying then
				s.scrape:Stop()
			end
		elseif not s.scrape.IsPlaying and s.scrape.IsReady then
			-- A random spot, so strokes don't all sound the same.
			s.scrape.TimePosition = SCRAPE.Part.Min + math.random() * (SCRAPE.Part.Max - SCRAPE.Part.Min)
			s.scrape:Play()
		end
		s.scrape.Volume = s.level * SCRAPE.Volume * s.share
		s.scrape.PlaybackSpeed = SCRAPE.LowPitch + (SCRAPE.HighPitch - SCRAPE.LowPitch) * s.level
		s.band.Frequency = SCRAPE.LowTone * (SCRAPE.HighTone / SCRAPE.LowTone) ^ s.level

		-- Knock. The speeds fade over ~0.1 s, so the frame it lands on still has them.
		local fade = math.exp(-dt / 0.05)
		s.fall = math.max(s.fall * fade, (s.lastLow - low) / dt)
		s.rise = math.max(s.rise * fade, (low - s.lastLow) / dt)
		s.lastLow = low
		if low > KNOCK.LiftHeight then
			if not s.lifted and not quiet and s.rise >= KNOCK.MinSpeed and now - s.upAt > KNOCK.Gap then
				s.upAt = now
				knock(s, s.rise, KNOCK.UpVolume, KNOCK.UpPitch)
			end
			s.lifted = true
		elseif touching and s.lifted then
			s.lifted = false
			if not quiet and s.fall >= KNOCK.MinSpeed and now - s.downAt > KNOCK.Gap then
				s.downAt = now
				knock(s, s.fall, KNOCK.DownVolume, KNOCK.DownPitch)
			end
		end
		if s.knock.IsPlaying then
			local left = s.knockEnd - s.knock.TimePosition
			if left <= 0 then
				s.knock:Stop()
			else
				s.knock.Volume = s.knockVolume * math.min(left / 0.04, 1)
			end
		end
	end
end)
