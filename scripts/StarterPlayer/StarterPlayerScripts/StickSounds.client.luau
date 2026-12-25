--!strict
-- StickSounds (client only, sound only): stick blades on the ice, boards and posts.
--   * Scrape: a soft, dry slide that follows how fast the blade is really being moved over
--     the ice. It counts movement relative to the skater, plus a small share of their skating,
--     so just skating with the blade down doesn't drone.
--   * Knock: the blade coming down on the ice, as loud as it fell fast, and a lighter one
--     when it's picked up.
--   * Touch: the blade hitting the boards or glass, or a post or crossbar, as hard as it was
--     closing in. Found from the blade's distance to them each frame.
-- Every sound comes from the blade itself. It only reads the blades, so it can't affect the
-- simulation. Silent during goal replays and while knocked down.
-- Settings: Config.Sound.Stick.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage.Config)
local SoundLevels = require(script.Parent:WaitForChild("SoundLevels"))
local PuckRink = require(ReplicatedStorage.Simulation.PuckRink)

local C = Config.Sound.Stick
local SCRAPE, KNOCK, TOUCH = C.Scrape, C.Knock, C.Touch
if not Config.Sound.Enabled then
	return
end

local ICE_Y = Config.Rink.IceY
local MAX_SPEED = Config.Stick.MaxSweepSpeed
local localPlayer = Players.LocalPlayer
local skaterFolder = workspace:WaitForChild("Skaters")
local match = ReplicatedStorage:WaitForChild("Match")

-- What the blade can hit, besides the ice: how far off it was, and its own voice.
type Surface = {
	gap: number, -- studs, last frame
	closing: number, -- how fast it has been closing in lately, studs/s
	away: boolean,
	hitAt: number, -- os.clock
	settings: any, -- Config.Sound.Stick.Touch.Boards or .Post
	player: AudioPlayer,
	wood: AudioPlayer,
	volume: number,
	woodVolume: number,
}
type Stick = {
	boards: Surface,
	post: Surface,
	lastCF: CFrame, -- the blade, last frame
	root: BasePart,
	blade: BasePart,
	folder: Folder,
	point: Attachment,
	scrape: AudioPlayer,
	band: AudioFilter,
	knock: AudioPlayer,
	knockTone: AudioFilter,
	body: AudioPlayer, -- the low tock under a knock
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
	bodyVolume: number,
	knockPart: { number }, -- s in the recording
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
	SoundLevels.place(emitter)
	emitter:SetDistanceAttenuation({ [C.NearDistance] = 1, [C.FarDistance * 0.4] = 0.35, [C.FarDistance] = 0 })
	emitter.Parent = point

	local scrape, band = source("Scrape", SCRAPE.Asset, Enum.AudioFilterType.Bandpass, SCRAPE.LowTone, holder, emitter)
	scrape.LoopRegion = SCRAPE.Part
	scrape.Looping = true
	local knock, knockTone = source("Knock", KNOCK.Asset, Enum.AudioFilterType.Lowpass12dB, KNOCK.HardTone, holder, emitter)
	local body = source("KnockBody", KNOCK.Asset, Enum.AudioFilterType.Lowpass12dB, KNOCK.BodyTone, holder, emitter)
	local function surface(name: string, settings: any): Surface
		return {
			gap = 0,
			closing = 0,
			away = false,
			hitAt = 0,
			settings = settings,
			player = (source(name, settings.Asset, Enum.AudioFilterType.Lowpass12dB, settings.Tone, holder, emitter)),
			wood = (source(name .. "Wood", Config.Sound.Hits.Clack.Asset, Enum.AudioFilterType.Lowpass12dB, TOUCH.WoodTone, holder, emitter)),
			volume = 0,
			woodVolume = 0,
		}
	end
	holder.Parent = folder
	return {
		boards = surface("Boards", TOUCH.Boards),
		post = surface("Post", TOUCH.Post),
		lastCF = blade.CFrame,
		root = root,
		blade = blade,
		folder = holder,
		point = point,
		scrape = scrape,
		band = band,
		knock = knock,
		knockTone = knockTone,
		body = body,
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
		bodyVolume = 0,
		knockPart = KNOCK.DownPart,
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

local function start(player: AudioPlayer, at: number, volume: number, pitch: number)
	if player.IsReady then
		player:Stop()
		player.PlaybackSpeed = pitch
		player.TimePosition = at
		player.Volume = volume
		player:Play()
	end
end

-- Fades a knock's player out over the second half of the part, so the room dies away softly.
local function fadeOut(player: AudioPlayer, part: { number }, volume: number)
	if player.IsPlaying then
		local left = (part[2] - player.TimePosition) / (part[2] - part[1])
		if left <= 0 then
			player:Stop()
		else
			player.Volume = volume * math.min(left * 2, 1)
		end
	end
end

local function knock(s: Stick, speed: number, down: boolean)
	local hard = range(speed, KNOCK.MinSpeed, KNOCK.FullSpeed)
	local loud = s.share * (KNOCK.Softest + (1 - KNOCK.Softest) * hard)
	local vary = 1 + (math.random() * 2 - 1) * KNOCK.PitchSpread
	s.knockPart = if down then KNOCK.DownPart else KNOCK.UpPart
	s.knockTone.Frequency = KNOCK.SoftTone * (KNOCK.HardTone / KNOCK.SoftTone) ^ hard
	s.knockVolume = loud * (if down then KNOCK.DownVolume else KNOCK.UpVolume)
	start(s.knock, s.knockPart[1], s.knockVolume, vary * (if down then KNOCK.DownPitch else KNOCK.UpPitch))
	if down then
		s.bodyVolume = loud * KNOCK.BodyVolume
		start(s.body, KNOCK.BodyPart[1], s.bodyVolume, vary * KNOCK.BodyPitch)
	end
end

-- ===== Boards and posts =====
local R, G = Config.Rink, Config.Goal
local FAR = 3 -- studs: no need to measure exactly past this
-- Posts and crossbars, as lines through their middle.
local BARS: { { Vector3 } } = {}
for _, side in { -1, 1 } do
	local x = R.Center.X + side * (R.HalfLength - G.LineFromEnd)
	local z, top = G.Width / 2 + G.BarRadius, ICE_Y + G.Height + G.BarRadius
	for _, bar in {
		{ Vector3.new(x, ICE_Y, R.Center.Z + z), Vector3.new(x, top, R.Center.Z + z) },
		{ Vector3.new(x, ICE_Y, R.Center.Z - z), Vector3.new(x, top, R.Center.Z - z) },
		{ Vector3.new(x, top, R.Center.Z - z), Vector3.new(x, top, R.Center.Z + z) },
	} do
		table.insert(BARS, bar)
	end
end

local function boardsGap(blade: BasePart): number
	-- PuckRink measures to the boards moved in by the puck's radius.
	local at = blade.Position
	local gap = Config.Puck.Radius - PuckRink.wallDistance(at.X, at.Z)
	if gap > FAR then
		return FAR
	end
	local half = blade.Size / 2
	for _, x in { -half.X, half.X } do
		for _, y in { -half.Y, half.Y } do
			for _, z in { -half.Z, half.Z } do
				local p = blade.CFrame:PointToWorldSpace(Vector3.new(x, y, z))
				gap = math.min(gap, Config.Puck.Radius - PuckRink.wallDistance(p.X, p.Z))
			end
		end
	end
	return gap
end

local function postGapAt(cf: CFrame, half: Vector3): number
	local best = FAR
	for _, bar in BARS do
		local a, along = bar[1], bar[2] - bar[1]
		local function nearest(p: Vector3): Vector3
			return a + along * math.clamp((p - a):Dot(along) / along:Dot(along), 0, 1)
		end
		if (nearest(cf.Position) - cf.Position).Magnitude < FAR then
			for i = -4, 4 do
				local p = cf:PointToWorldSpace(Vector3.new(half.X * i / 4, 0, 0))
				local q = cf:PointToObjectSpace(nearest(p))
				local onBlade = Vector3.new(math.clamp(q.X, -half.X, half.X), math.clamp(q.Y, -half.Y, half.Y), math.clamp(q.Z, -half.Z, half.Z))
				best = math.min(best, (q - onBlade).Magnitude - G.BarRadius)
			end
		end
	end
	return best
end

-- The closest it came since the last frame: a post is thin, and a quick swing glances off it
-- between two frames. Someone else's whole swing can arrive in one frame (seen: 4.8 studs);
-- further than MAX_JUMP is a stick put somewhere else, not swung.
local PATH = 12
local MAX_JUMP = 6
local function postGap(blade: BasePart, last: CFrame): number
	local cf, half = blade.CFrame, blade.Size / 2
	local best = postGapAt(cf, half)
	local moved = (cf.Position - last.Position).Magnitude
	if moved > 0.05 and moved < MAX_JUMP and (best < FAR or postGapAt(last, half) < FAR) then
		for k = 1, PATH - 1 do
			best = math.min(best, postGapAt(last:Lerp(cf, k / PATH), half))
		end
	end
	return best
end

local function touch(s: Stick, on: Surface, gap: number, quiet: boolean, now: number, dt: number)
	on.closing = math.max(on.closing * math.exp(-dt / 0.05), math.min((on.gap - gap) / dt, MAX_SPEED))
	on.gap = gap
	if gap > TOUCH.AwayGap then
		on.away = true
	elseif gap < TOUCH.TouchGap and on.away then
		on.away = false
		if not quiet and on.closing >= TOUCH.MinSpeed and now - on.hitAt > TOUCH.Gap then
			on.hitAt = now
			local loud = s.share * (TOUCH.Softest + (1 - TOUCH.Softest) * range(on.closing, TOUCH.MinSpeed, TOUCH.FullSpeed))
			local vary = 1 + (math.random() * 2 - 1) * TOUCH.PitchSpread
			on.volume, on.woodVolume = loud * on.settings.Volume, loud * on.settings.WoodVolume
			start(on.player, on.settings.Part[1], on.volume, on.settings.Pitch * vary)
			start(on.wood, TOUCH.WoodPart[1], on.woodVolume, TOUCH.WoodPitch * vary)
		end
	end
	fadeOut(on.player, on.settings.Part, on.volume)
	fadeOut(on.wood, TOUCH.WoodPart, on.woodVolume)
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
				knock(s, s.rise, false)
			end
			s.lifted = true
		elseif touching and s.lifted then
			s.lifted = false
			if not quiet and s.fall >= KNOCK.MinSpeed and now - s.downAt > KNOCK.Gap then
				s.downAt = now
				knock(s, s.fall, true)
			end
		end
		fadeOut(s.knock, s.knockPart, s.knockVolume)
		fadeOut(s.body, KNOCK.BodyPart, s.bodyVolume)

		touch(s, s.boards, boardsGap(blade), quiet, now, dt)
		touch(s, s.post, postGap(blade, s.lastCF), quiet, now, dt)
		s.lastCF = blade.CFrame
	end
end)
