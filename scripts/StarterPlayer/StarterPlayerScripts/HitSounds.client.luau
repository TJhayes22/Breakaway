--!strict
-- HitSounds (client only, sound only): bodies hitting things, and sticks hitting sticks.
--   * Check: a knockdown (the simulation's DownFrames). A deep thud, with a slam on top the
--     harder it was, often a groan, then a softer thump as the body lands on the ice.
--   * Bump: two bodies meeting without a knockdown.
--   * Boards: a body running into them, a thud with a low rattle.
--   * Clack: two sticks meeting, as hard as they were closing (Simulation.SetStickHook).
-- Bumps and boards are spotted by the speed a skater suddenly loses next to a body or the
-- boards. Only reads the skaters, so it can't affect the simulation. Silent during replays.
-- Settings: Config.Sound.Hits.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage.Config)
local SoundLevels = require(script.Parent:WaitForChild("SoundLevels"))
local Simulation = require(ReplicatedStorage.Simulation) :: any
local PuckRink = require(ReplicatedStorage.Simulation.PuckRink)

local C = Config.Sound.Hits
if not Config.Sound.Enabled then
	return
end

local LOOK_BACK = 3 -- frames a hit's speed change is measured over
local DOWN_GAP = 1 -- s; a knockdown flickering in a correction isn't a second one

local skaterFolder = workspace:WaitForChild("Skaters")
local match = ReplicatedStorage:WaitForChild("Match")

-- ===== Voices: a few players per recording, reused in turn =====
type Voice = { player: AudioPlayer, tone: AudioFilter, point: Attachment, volume: number, stopAt: number, startedAt: number, decay: number }
type Pool = { voices: { Voice }, next: number }
local folder = Instance.new("Folder")
folder.Name = "HitSounds"
folder.Parent = SoundService

local function wire(from: Instance, to: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance = from
	w.TargetInstance = to
	w.Parent = to
end

-- Loudness by distance from the camera. Done here and not by the emitters, which notice a moved
-- point up to ~0.15 s late (see PuckSounds); they only give the direction.
local function heardAt(at: Vector3): number
	local d = (at - workspace.CurrentCamera.CFrame.Position).Magnitude
	local middle = C.FarDistance * 0.4
	if d < middle then
		return 1 - 0.6 * math.clamp((d - C.NearDistance) / (middle - C.NearDistance), 0, 1)
	end
	return 0.4 * math.clamp((C.FarDistance - d) / (C.FarDistance - middle), 0, 1)
end

local pools: { Pool } = {}
local function pool(name: string, asset: string, count: number): Pool
	local new: Pool = { voices = {}, next = 1 }
	for i = 1, count do
		local player = Instance.new("AudioPlayer")
		player.Name = name .. i
		player.Asset = asset
		player.Parent = folder
		local tone = Instance.new("AudioFilter")
		tone.FilterType = Enum.AudioFilterType.Lowpass12dB
		tone.Parent = player
		local point = Instance.new("Attachment")
		point.Name = "HitSound"
		point.Parent = workspace.Terrain
		local emitter = Instance.new("AudioEmitter")
		SoundLevels.place(emitter)
		emitter:SetDistanceAttenuation({ [0] = 1, [10000] = 1 }) -- see heardAt
		emitter.Parent = point
		wire(player, tone)
		wire(tone, emitter)
		table.insert(new.voices, { player = player, tone = tone, point = point, volume = 0, stopAt = 0, startedAt = 0, decay = math.huge })
	end
	table.insert(pools, new)
	return new
end
local thumps = pool("Thump", C.Thump, 6)
local slams = pool("Slam", C.Slam, 2)
local rattles = pool("Rattle", C.Boards, 3)
local grunts = pool("Grunt", C.Grunt, 4)
local clacks = pool("Clack", C.Clack.Asset, 4)

local function play(from: Pool, clip: { number }, at: Vector3, volume: number, pitch: number, tone: number, spread: number?, decay: number?)
	local v = from.voices[from.next]
	from.next = from.next % #from.voices + 1
	if not v.player.IsReady then
		return
	end
	v.player:Stop()
	v.point.WorldPosition = at
	v.volume = volume
	v.stopAt = clip[2]
	v.decay = decay or math.huge -- s; dies away this fast
	v.tone.Frequency = tone
	v.player.Volume = volume * heardAt(at)
	v.player.PlaybackSpeed = pitch * (1 + (math.random() * 2 - 1) * (spread or 0.06))
	v.player.TimePosition = clip[1]
	v.startedAt = os.clock()
	v.player:Play()
end

-- ===== The skaters =====
type Body = {
	root: BasePart,
	goalie: boolean,
	past: { Vector3 }, -- velocities of the last LOOK_BACK frames, oldest first
	at: Vector3,
	down: boolean,
	landed: boolean,
	downAt: number, -- os.clock of the last knockdown
	hitAt: number, -- and of the last thud
	voice: number, -- pitch of their groan
}
local bodies: { [Instance]: Body } = {}

local function track(skater: Instance)
	local root = skater:WaitForChild("Root", 10)
	if root and root:IsA("BasePart") and skater.Parent == skaterFolder and not bodies[skater] then
		-- The same name always gets the same voice, on every screen.
		local seed = 0
		for i = 1, #skater.Name do
			seed = (seed * 31 + string.byte(skater.Name, i)) % 1000003
		end
		bodies[skater] = {
			root = root,
			goalie = skater:GetAttribute("Goalie") == true,
			past = {},
			at = root.Position,
			down = false,
			landed = true,
			downAt = 0,
			hitAt = 0,
			voice = C.Groan.LowPitch + (C.Groan.HighPitch - C.Groan.LowPitch) * Random.new(seed):NextNumber(),
		}
	end
end
skaterFolder.ChildAdded:Connect(track)
skaterFolder.ChildRemoved:Connect(function(skater)
	bodies[skater] = nil
end)
for _, child in skaterFolder:GetChildren() do
	task.spawn(track, child)
end

local function range(x: number, low: number, high: number): number
	return math.clamp((x - low) / (high - low), 0, 1)
end

-- The closest other body within `reach`, if any.
local function nearest(b: Body, reach: number): Body?
	local best, found = reach, nil
	for _, other in bodies do
		if other ~= b then
			local d = other.root.Position - b.root.Position
			local dist = math.sqrt(d.X * d.X + d.Z * d.Z)
			if dist < best then
				best, found = dist, other
			end
		end
	end
	return found
end

local function groan(b: Body)
	if math.random() > C.Groan.Chance then
		return
	end
	task.delay(C.Groan.Delay, function()
		if b.root.Parent then
			play(grunts, C.GruntPart, b.root.Position, C.Groan.Volume, b.voice, 20000, C.Groan.PitchSpread)
		end
	end)
end

local function knockedDown(b: Body, now: number)
	local strength = (b.root:GetAttribute("DownStrength") :: number?) or 0
	local other = nearest(b, C.Bump.Reach + 2)
	-- On a head-on both go down: one thud for the pair, a groan each.
	if not (other and now - other.downAt < 0.15) then
		local at = if other then (b.root.Position + other.root.Position) / 2 else b.root.Position
		local loud = C.Check.Softest + (1 - C.Check.Softest) * strength
		play(thumps, C.ThumpPart, at, C.Check.Volume * loud, 1 - 0.12 * strength, 6000)
		play(slams, C.SlamPart, at, C.Check.SlamVolume * strength, 0.9, C.Check.SlamTone)
	end
	b.downAt, b.hitAt = now, now
	if other then
		other.hitAt = now -- no extra bump for the one who hit them
	end
	groan(b)
end

local function suddenStop(b: Body, change: number, now: number)
	local other = nearest(b, C.Bump.Reach)
	if other then
		if change < C.Bump.MinSpeed then
			return
		end
		local t = range(change, C.Bump.MinSpeed, C.Bump.FullSpeed)
		b.hitAt, other.hitAt = now, now
		play(thumps, C.ThumpPart, (b.root.Position + other.root.Position) / 2, C.Bump.Volume * (0.3 + 0.7 * t), 1.15, 1500)
	elseif change >= C.Wall.MinSpeed and PuckRink.wallDistance(b.root.Position.X, b.root.Position.Z) > -C.Wall.Reach then
		local t = range(change, C.Wall.MinSpeed, C.Wall.FullSpeed)
		b.hitAt = now
		play(thumps, C.ThumpPart, b.root.Position, C.Wall.Volume * (0.3 + 0.7 * t), 1.05, 2500)
		play(rattles, C.BoardsPart, b.root.Position, C.Wall.RattleVolume * (0.3 + 0.7 * t), C.Wall.RattlePitch, C.Wall.RattleTone, nil, C.Wall.RattleDecay)
	end
end

-- ===== Sticks on sticks =====
-- Touches reported since the last frame, one per pair and step (the fastest).
type Touch = { at: Vector3, speed: number, frame: number, rerun: boolean }
-- touched: the steps this pair is known to have touched in, lately. heard: the ones that clacked.
type Pair = { waiting: { [number]: Touch }, touched: { [number]: boolean }, heard: { [number]: number } }
local pairsOf: { [string]: Pair } = {}
local newest = 0 -- latest simulation frame reported

Simulation.SetStickHook(function(a: Model, b: Model, at: Vector3, speed: number, frame: number, rerun: boolean)
	newest = math.max(newest, frame)
	local key = a.Name .. "|" .. b.Name -- always in the fixed skater order
	local pair = pairsOf[key]
	if not pair then
		pair = { waiting = {}, touched = {}, heard = {} }
		pairsOf[key] = pair
	end
	local old = pair.waiting[frame]
	if not old or speed > old.speed then
		pair.waiting[frame] = { at = at, speed = speed, frame = frame, rerun = rerun }
	end
end)

local function playClacks(quiet: boolean)
	local K = C.Clack
	for _, pair in pairsOf do
		if next(pair.waiting) then
			local touches = {}
			for _, t in pair.waiting do
				table.insert(touches, t)
			end
			table.clear(pair.waiting)
			table.sort(touches, function(x, y)
				return x.frame < y.frame
			end)
			for f in pair.touched do
				if newest - f > 90 then
					pair.touched[f] = nil
				end
			end
			for f in pair.heard do
				if newest - f > 90 then
					pair.heard[f] = nil
				end
			end
			for _, t in touches do
				-- A new touch: apart for a while before it. Corrections re-run the same steps, so
				-- nothing near a clack already heard counts again.
				local fresh = true
				for back = 1, math.round(K.Rest * 60) do
					if pair.touched[t.frame - back] then
						fresh = false
						break
					end
				end
				pair.touched[t.frame] = true
				local gap = if t.rerun then K.LateMatch else K.Rest
				local clear, last = true, 0
				for f, speed in pair.heard do
					if math.abs(t.frame - f) / 60 <= gap then
						clear = false
					end
					last = math.max(last, speed)
				end
				local harder = not t.rerun and t.speed > last * K.Stronger
				if t.speed >= K.MinSpeed and clear and (fresh or harder) and (newest - t.frame) / 60 <= K.LateMax then
					pair.heard[t.frame] = t.speed
					if not quiet then
						local hard = range(t.speed, K.MinSpeed, K.FullSpeed)
						local tone = K.SoftTone * (K.HardTone / K.SoftTone) ^ hard
						play(clacks, K.Part, t.at, K.Volume * (K.Softest + (1 - K.Softest) * hard), K.Pitch, tone, K.PitchSpread)
					end
				end
			end
		end
	end
end

RunService.PreRender:Connect(function()
	local now = os.clock()
	local state = match:GetAttribute("State")
	local quiet = state == "Replay" or state == "Faceoff"
	playClacks(state == "Replay")
	for _, b in bodies do
		local root = b.root
		local v = root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
		local jumped = (root.Position - b.at).Magnitude > 5 -- put somewhere else, not skated
		b.at = root.Position

		local down = ((root:GetAttribute("DownFrames") :: number?) or 0) > 0
		if down and not b.down and now - b.downAt > DOWN_GAP then
			b.landed = quiet
			if not quiet then
				knockedDown(b, now)
			end
		end
		b.down = down
		if not b.landed and (not down or root.CFrame.UpVector.Y < 0.3) then
			b.landed = true
			if down and not quiet then
				play(thumps, C.ThumpPart, root.Position, C.Land.Volume, C.Land.Pitch, 1200)
			end
		end

		if jumped or quiet then
			table.clear(b.past)
		elseif not down and not b.goalie and #b.past == LOOK_BACK and now - b.hitAt > C.Gap then
			suddenStop(b, (v - b.past[1]).Magnitude, now)
		end
		table.insert(b.past, v)
		if #b.past > LOOK_BACK then
			table.remove(b.past, 1)
		end
	end

	-- Fade each clip out at its end.
	for _, p in pools do
		for _, voice in p.voices do
			if voice.player.IsPlaying then
				local left = (voice.stopAt - voice.player.TimePosition) / math.max(voice.player.PlaybackSpeed, 0.01)
				if left <= 0 then
					voice.player:Stop()
				else
					local fade = math.min(left / 0.08, 1) * math.exp((voice.startedAt - os.clock()) / voice.decay)
					voice.player.Volume = voice.volume * fade * heardAt(voice.point.WorldPosition)
				end
			else
				-- Idle ones wait at the camera, so a hit starts centered, not from an old place.
				voice.point.WorldPosition = workspace.CurrentCamera.CFrame.Position
			end
		end
	end
end)
