--!strict
-- PuckSounds (client only, sound only): the puck against sticks, boards, glass and ice.
-- The simulation reports how the puck's velocity changed each step and what changed it
-- (Simulation.SetPuckHook), so every sound is a real hit, on the step it happens, as loud as
-- it was hard:
--   * Stick: a tap, picked at random from many. From ShotPower up a crack and a blade smack
--     join in, with a low thump under them.
--   * Boards and glass, and the puck landing on the ice.
--   * Posts and crossbar: a long ring with a sharp tink on top, heard across the rink.
--   * The net: a swish with a soft thump under it.
-- Someone else's hit is often only found when this screen is corrected, so corrected steps
-- count too; hits are matched by simulation frame so none plays twice. If the correction
-- brings the puck already hit, the jump in its velocity next to a stick is used instead.
-- Goalie pads and bodies stop the puck through Roblox's own physics, between steps, so those
-- hits are found the same way: a jump in velocity next to a body.
-- Sounds come from where the puck was. Silent during goal replays.
-- The practice rink has several pucks (each its own past), and two that meet click softly.
-- Settings: Config.Sound.Puck.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage.Config)
local SoundLevels = require(script.Parent:WaitForChild("SoundLevels"))
local Simulation = require(ReplicatedStorage.Simulation) :: any
local PuckRink = require(ReplicatedStorage.Simulation.PuckRink)

local C = Config.Sound.Puck
if not Config.Sound.Enabled then
	return
end

local WALL_ZONE = 0.3 -- studs from the boards that still count as a boards hit
local GRAVITY_STEP = Config.World.Gravity / 60
local localPlayer = Players.LocalPlayer
local MyPuck = require(script.Parent:WaitForChild("MyPuck"))
workspace:WaitForChild("Puck")
local match = ReplicatedStorage:WaitForChild("Match")

-- ===== Voices: a few players per recording, reused in turn =====
type Voice = {
	player: AudioPlayer,
	tone: AudioFilter,
	point: Attachment,
	volume: number,
	falloff: { Vector2 },
	stopAt: number, -- time in the recording where this clip ends
	startedAt: number, -- os.clock
	decay: number, -- s; dies away this fast (math.huge = as recorded)
}
local folder = Instance.new("Folder")
folder.Name = "PuckSounds"
folder.Parent = SoundService

local function wire(from: Instance, to: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance = from
	w.TargetInstance = to
	w.Parent = to
end

-- Loudness by distance from the camera: (studs, share) points, nearest first. Done here and not
-- by the emitters: they notice a moved point up to ~0.15 s late, so the loudest instant of a hit
-- played from wherever that voice was before. The emitters only give the direction.
local NORMAL = { Vector2.new(C.NearDistance, 1), Vector2.new(C.FarDistance * 0.4, 0.4), Vector2.new(C.FarDistance, 0) }
local CARRIED = { Vector2.new(C.NearDistance, 1), Vector2.new(60, 0.65), Vector2.new(180, 0.3) } -- the posts
local function heardAt(at: Vector3, falloff: { Vector2 }): number
	local d = (at - workspace.CurrentCamera.CFrame.Position).Magnitude
	local last = falloff[1]
	for _, p in falloff do
		if d <= p.X then
			return if p == last then p.Y else last.Y + (p.Y - last.Y) * (d - last.X) / (p.X - last.X)
		end
		last = p
	end
	return last.Y
end

local voices: { Voice } = {}
local function pool(name: string, asset: string, count: number, far: boolean?): { Voice }
	local list = {}
	for i = 1, count do
		local player = Instance.new("AudioPlayer")
		player.Name = name .. i
		player.Asset = asset
		player.Parent = folder
		local tone = Instance.new("AudioFilter")
		tone.FilterType = Enum.AudioFilterType.Lowpass12dB
		tone.Parent = player
		local point = Instance.new("Attachment")
		point.Name = "PuckSound"
		point.Parent = workspace.Terrain
		local emitter = Instance.new("AudioEmitter")
		SoundLevels.place(emitter)
		emitter:SetDistanceAttenuation({ [0] = 1, [10000] = 1 }) -- see heardAt
		emitter.Parent = point
		wire(player, tone)
		if far then
			-- The posts: carried across the rink, with an arena tail.
			local tail = Instance.new("AudioReverb")
			tail.DecayTime = C.Post.TailTime
			tail.WetLevel = C.Post.TailLevel
			tail.Parent = player
			wire(tone, tail)
			wire(tail, emitter)
		else
			wire(tone, emitter)
		end
		local voice: Voice = { player = player, tone = tone, point = point, volume = 0, falloff = if far then CARRIED else NORMAL, stopAt = 0, startedAt = 0, decay = math.huge }
		table.insert(list, voice)
		table.insert(voices, voice)
	end
	return list
end
local taps = pool("Tap", C.Taps, 6)
local slaps = pool("Slap", C.Slap, 12)
local drops = pool("Drop", C.Drop, 3)
local posts = pool("Post", C.Post.Asset, 6, true)
local swishes = pool("Swish", C.Net.Swish, 3)
local lows = pool("Low", C.Net.Thump, 5) -- thumps under shots and the net
local smacks = pool("Smack", C.Stick.Smack, 3)
local nextVoice: { [any]: number } = {}

local function play(list: { Voice }, clip: { number }, at: Vector3, volume: number, pitch: number, tone: number, spread: number?, decay: number?)
	local i = (nextVoice[list] or 0) % #list + 1
	nextVoice[list] = i
	local v = list[i]
	if not v.player.IsReady then
		return
	end
	v.player:Stop()
	v.point.WorldPosition = at
	v.volume = volume
	v.stopAt = clip[2]
	v.startedAt = os.clock()
	v.decay = decay or math.huge
	v.tone.Frequency = tone
	v.player.Volume = volume * heardAt(at, v.falloff)
	v.player.PlaybackSpeed = pitch * (1 + (math.random() * 2 - 1) * (spread or C.PitchSpread))
	v.player.TimePosition = clip[1]
	v.player:Play()
end

-- A random clip, never the same one twice in a row.
local lastClip: { [any]: number } = {}
local function pick(clips: { { number } }): { number }
	local i = math.random(#clips - 1)
	if i >= (lastClip[clips] or #clips) then
		i += 1
	end
	lastClip[clips] = i
	return clips[i]
end

-- ===== What the simulation reported since the last frame =====
type Hit = { kind: "Stick" | "Boards" | "Ice" | "Post" | "Net" | "Body" | "Puck", crossbar: boolean?, power: number, at: Vector3, mine: boolean, frame: number, rerun: boolean, guess: boolean? }
local hits: { Hit } = {}
local mySkater = "Skater_" .. localPlayer.Name
local newest = 0 -- latest simulation frame reported
-- This screen's last known puck at the end of each frame, to spot jumps.
type Past = { frame: number, velocity: Vector3, at: Vector3 }
local PAST = 64
local pasts: { [BasePart]: { [number]: Past } } = setmetatable({}, { __mode = "k" }) :: any

-- Whether a jump in the puck's velocity was a body stopping it: it was heading for one that's
-- close enough, and got pushed away from it.
local function bodyHit(at: Vector3, velocity: Vector3, jump: Vector3): boolean
	for _, skater in workspace.Skaters:GetChildren() do
		local root = skater:FindFirstChild("Root")
		if root and root:IsA("BasePart") then
			local away = (at - root.Position) * Vector3.new(1, 0, 1)
			local reach = if skater:GetAttribute("Goalie") then C.Body.GoalieReach else C.Body.SkaterReach
			local toward = (velocity - root.AssemblyLinearVelocity):Dot(away) < 0
			if away.Magnitude < reach and toward and jump:Dot(away) > 0 then
				return true
			end
		end
	end
	return false
end

Simulation.SetPuckHook(function(puck: BasePart, bump: number, from: Vector3, afterStick: Vector3, afterRink: Vector3, toucher: Model?, goalPiece: string?, frame: number, rerun: boolean)
	newest = math.max(newest, frame)
	if #hits > 60 then
		return -- no frames drawn for a while (window hidden): don't pile up
	end
	local at = puck.Position
	local past = pasts[puck]
	if not past then
		past = {}
		pasts[puck] = past
	end
	if bump >= C.Stick.MinPower then
		table.insert(hits, { kind = "Puck", power = bump, at = at, mine = false, frame = frame, rerun = rerun })
	end
	local before = past[(frame - 1) % PAST]
	if bump == 0 and before and before.frame == frame - 1 then -- (another puck's push isn't a body's)
		local jump = (from - before.velocity) * Vector3.new(1, 0, 1)
		local close = (at - before.at).Magnitude < C.JumpReach * 2
		if close and jump.Magnitude >= C.Body.MinPower and bodyHit(at, before.velocity, jump) then
			table.insert(hits, { kind = "Body", power = jump.Magnitude, at = at, mine = false, frame = frame, rerun = rerun })
		elseif rerun and close and jump.Magnitude >= C.JumpMin then
			table.insert(hits, { kind = "Stick", power = jump.Magnitude, at = before.at, mine = false, frame = frame, rerun = true, guess = true })
		end
	end
	past[frame % PAST] = { frame = frame, velocity = afterRink, at = at }
	if toucher then
		local power = (afterStick - from).Magnitude
		if power >= C.Stick.MinPower then
			table.insert(hits, { kind = "Stick", power = power, at = at, mine = toucher.Name == mySkater, frame = frame, rerun = rerun })
		end
	end
	local dx, dz = afterRink.X - afterStick.X, afterRink.Z - afterStick.Z
	local side = math.sqrt(dx * dx + dz * dz)
	if side >= C.Boards.MinPower and PuckRink.wallDistance(at.X, at.Z) > -WALL_ZONE then
		table.insert(hits, { kind = "Boards", power = side, at = at, mine = false, frame = frame, rerun = rerun })
	end
	if goalPiece then
		local kind: "Post" | "Net" = if string.sub(goalPiece, 1, 3) == "Net" then "Net" else "Post"
		local power = (afterRink - afterStick).Magnitude
		if power >= C[kind].MinPower then
			table.insert(hits, { kind = kind, crossbar = goalPiece == "Crossbar", power = power, at = at, mine = false, frame = frame, rerun = rerun })
		end
	end
	local falling = GRAVITY_STEP - afterStick.Y
	if falling >= C.Ice.MinPower and afterRink.Y > afterStick.Y + C.Ice.MinPower and at.Y < 1 then
		table.insert(hits, { kind = "Ice", power = falling, at = at, mine = false, frame = frame, rerun = rerun })
	end
end)

-- ===== Playing them =====
type Heard = { frame: number, power: number }
local played: { [string]: { Heard } } = { Stick = {}, Boards = {}, Ice = {}, Post = {}, Net = {}, Body = {}, Puck = {} }

local function range(x: number, low: number, high: number): number
	return math.clamp((x - low) / (high - low), 0, 1)
end
local function toneFor(t: number): number
	return C.SoftTone * (C.HardTone / C.SoftTone) ^ t
end

local function stick(h: Hit)
	local S = C.Stick
	local share = if h.mine then 1 else S.OthersVolume
	local tap = range(h.power, S.MinPower, S.ShotPower)
	local shot = range(h.power, S.ShotPower, S.FullPower)
	local tapLoud = (S.TapSoftest + (1 - S.TapSoftest) * tap) * (1 - (1 - S.TapInShot) * shot)
	play(taps, pick(if h.power >= S.HardPower then C.HardTaps else C.SoftTaps), h.at, S.TapVolume * share * tapLoud, 0.95 + 0.1 * tap, toneFor(tap))
	if shot > 0 then
		local loud = 0.35 + 0.65 * shot
		play(slaps, C.CrackPart, h.at, S.CrackVolume * share * loud, 0.95 + 0.1 * shot, S.CrackTone, nil, S.CrackDecay)
		play(smacks, S.SmackPart, h.at, S.SmackVolume * share * loud, S.SmackPitch, S.SmackTone, nil, S.SmackDecay)
		play(lows, S.ThumpPart, h.at, S.ThumpVolume * share * loud, S.ThumpPitch, S.ThumpTone)
	end
end

-- Whose blade is nearest to a guessed hit, if any is close enough.
local function bladeNear(at: Vector3): Model?
	local best, who = C.JumpReach, nil
	for _, skater in workspace.Skaters:GetChildren() do
		local held = skater:FindFirstChild("Stick")
		local blade = held and held:FindFirstChild("Blade")
		if blade and blade:IsA("BasePart") then
			local d = (blade.Position - at).Magnitude
			if d < best then
				best, who = d, skater :: Model
			end
		end
	end
	return who
end

local function heard(h: Hit)
	if h.rerun and (newest - h.frame) / 60 > C.LateMax then
		return
	end
	-- Too close to one already played (or the same one, re-run), unless clearly stronger.
	local list = played[h.kind]
	local gap = if h.rerun then C.LateMatch elseif h.kind == "Puck" then C.Stick.Gap else (C :: any)[h.kind].Gap
	for _, p in list do
		if math.abs(h.frame - p.frame) / 60 < gap and h.power < p.power * C.Stick.Stronger then
			return
		end
	end
	if h.guess then
		local who = bladeNear(h.at)
		if not who then
			return
		end
		h.mine = who.Name == mySkater
	end
	table.insert(list, { frame = h.frame, power = h.power })
	if #list > 8 then
		table.remove(list, 1)
	end
	if h.kind == "Stick" then
		stick(h)
	elseif h.kind == "Puck" then
		local t = range(h.power, C.Stick.MinPower, C.Stick.ShotPower)
		play(taps, pick(C.SoftTaps), h.at, C.Stick.TapVolume * C.Stick.OthersVolume * (0.3 + 0.7 * t), 1.2, toneFor(t))
	elseif h.kind == "Boards" then
		local B = C.Boards
		local t = range(h.power, B.MinPower, B.FullPower)
		local glass = h.at.Y > Config.Rink.BoardHeight
		local tone = B.SoftTone * (B.HardTone / B.SoftTone) ^ t * (if glass then B.GlassTone else 1)
		play(slaps, C.BoardsPart, h.at, B.Volume * (0.12 + 0.88 * t), if glass then B.GlassPitch else 1, tone, nil, B.Decay)
	elseif h.kind == "Post" then
		local P = C.Post
		local t = range(h.power, P.MinPower, P.FullPower)
		local loud = P.Softest + (1 - P.Softest) * t
		local tone = P.SoftTone * (P.HardTone / P.SoftTone) ^ t
		local size = if h.crossbar then P.CrossbarPitch else 1
		play(posts, P.Part, h.at, P.RingVolume * loud, P.RingPitch * size, tone, P.PitchSpread)
		play(posts, P.Part, h.at, P.TinkVolume * loud, P.TinkPitch * size, tone, P.PitchSpread)
	elseif h.kind == "Body" then
		local B = C.Body
		local loud = B.Softest + (1 - B.Softest) * range(h.power, B.MinPower, B.FullPower)
		play(lows, B.ThumpPart, h.at, B.ThumpVolume * loud, B.ThumpPitch, B.ThumpTone)
		play(smacks, C.Stick.SmackPart, h.at, B.SlapVolume * loud, B.SlapPitch, B.SlapTone, nil, B.SlapDecay)
	elseif h.kind == "Net" then
		local N = C.Net
		local t = range(h.power, N.MinPower, N.FullPower)
		local loud = N.Softest + (1 - N.Softest) * t
		play(swishes, N.SwishPart, h.at, N.SwishVolume * loud, N.SoftPitch + (N.HardPitch - N.SoftPitch) * t, toneFor(0.3 + 0.7 * t))
		play(lows, N.ThumpPart, h.at, N.ThumpVolume * t, N.ThumpPitch, N.ThumpTone)
	else
		local I = C.Ice
		local t = range(h.power, I.MinPower, I.FullPower)
		play(drops, C.IcePart, h.at, I.Volume * (0.15 + 0.85 * t), 1, toneFor(0.3 + 0.7 * t))
	end
end

RunService.PreRender:Connect(function()
	local mine = MyPuck.get()
	if match:GetAttribute("State") ~= "Replay" then
		for _, h in hits do
			heard(h)
		end
	end
	table.clear(hits)
	-- Fade each clip out at its end, before the recording's next sound.
	for _, v in voices do
		if v.player.IsPlaying then
			local left = (v.stopAt - v.player.TimePosition) / math.max(v.player.PlaybackSpeed, 0.01)
			if left <= 0 then
				v.player:Stop()
			else
				local fade = math.min(left / C.FadeOut, 1) * math.exp((v.startedAt - os.clock()) / v.decay)
				v.player.Volume = v.volume * fade * heardAt(v.point.WorldPosition, v.falloff)
			end
		elseif mine then
			-- Idle ones wait at the puck, so the next hit starts from the right direction.
			v.point.WorldPosition = mine.Position
		end
	end
end)
