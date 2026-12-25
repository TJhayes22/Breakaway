--!strict
-- MatchSounds (client only, sound only): the goal horn, the crowd the goal song and the
-- period buzzer, from the Match attributes MatchServer publishes. Played straight to the speakers with an arena echo, so
-- everyone hears them the same.
--   * Horn: every goal, shootout goals included. Fades out as the replay starts.
--   * Cheer: the crowd, with the horn. Swells up, then dies down through the replay.
--   * Music: the goal song. Its build-up comes in under the horn and its beat drops as the
--     replay starts; fades out as the replay ends.
--   * Buzzer: a period running out.
-- Up in the lobby they're quieter (Config.Lobby.Volume), and without the song: no replay there.
-- Settings: Config.Sound.Match.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Config)
local SoundLevels = require(script.Parent:WaitForChild("SoundLevels"))
local C = Config.Sound.Match
if not Config.Sound.Enabled then
	return
end

local match = ReplicatedStorage:WaitForChild("Match")

local folder = Instance.new("Folder")
folder.Name = "MatchSounds"
folder.Parent = SoundService

local function wire(from: Instance, to: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance = from
	w.TargetInstance = to
	w.Parent = to
end

local tail = Instance.new("AudioReverb")
tail.DecayTime = C.TailTime
tail.WetLevel = C.TailLevel
tail.Parent = folder
local room = Instance.new("AudioFader")
room.Parent = folder
wire(tail, room)
wire(room, SoundLevels.fader("Effects"))
local songRoom = Instance.new("AudioFader")
songRoom.Parent = folder
wire(songRoom, SoundLevels.fader("Music"))
local localPlayer = game:GetService("Players").LocalPlayer
local function setRoom()
	local onIce = localPlayer:GetAttribute("OnIce") == true
	room.Volume = if onIce then 1 else Config.Lobby.Volume
	songRoom.Volume = if onIce then 1 else 0
end
setRoom()
localPlayer:GetAttributeChangedSignal("OnIce"):Connect(setRoom)

type Settings = { Asset: string, Starts: { number }, Volume: number, Pitch: number, Length: number, Fade: number }
-- Returns a function that plays it, for `length` seconds before the fade (Length if not given).
local function sound(name: string, S: Settings): ((length: number?) -> (), AudioPlayer)
	local player = Instance.new("AudioPlayer")
	player.Name = name
	player.Asset = S.Asset
	player.PlaybackSpeed = S.Pitch
	player.Parent = folder
	wire(player, tail)
	local latest = 0
	local fade: Tween? = nil
	return function(length: number?)
		if not player.IsReady then
			return
		end
		latest += 1
		local this = latest
		if fade then
			fade:Cancel()
			fade = nil
		end
		player:Stop()
		player.TimePosition = S.Starts[math.random(#S.Starts)]
		player.Volume = S.Volume
		player:Play()
		task.delay(length or S.Length, function()
			if this ~= latest then
				return -- played again since
			end
			local out = TweenService:Create(player, TweenInfo.new(S.Fade), { Volume = 0 })
			fade = out
			out.Completed:Once(function(result: Enum.PlaybackState)
				if result == Enum.PlaybackState.Completed and this == latest then
					player:Stop()
				end
			end)
			out:Play()
		end)
	end, player
end
local horn = sound("Horn", C.Horn)
local cheer, cheerPlayer = sound("Cheer", C.Cheer)
local buzzer = sound("Buzzer", C.Buzzer)

-- ===== The goal song =====
local M = C.Music
local music = Instance.new("AudioPlayer")
music.Name = "Music"
music.Asset = M.Asset
music.Volume = 0
music.Parent = folder
wire(music, songRoom) -- no arena echo: it muddies a song
local musicTurn = 0 -- goes up with every change, so an old delayed step can tell it's outdated
local musicFade: Tween? = nil

local function fadeMusic(volume: number, time: number)
	if musicFade then
		musicFade:Cancel()
	end
	local tween = TweenService:Create(music, TweenInfo.new(time, Enum.EasingStyle.Linear), { Volume = volume })
	musicFade = tween
	tween:Play()
end

local function stopMusic(time: number)
	musicTurn += 1
	local this = musicTurn
	if music.IsPlaying then
		fadeMusic(0, time)
		task.delay(time, function()
			if this == musicTurn then
				music:Stop()
			end
		end)
	end
end

local function buildUp()
	musicTurn += 1
	local this = musicTurn
	task.delay(math.max(Config.Match.GoalCelebration - M.BuildUp, 0), function()
		if this == musicTurn and music.IsReady then
			music:Stop()
			music.TimePosition = M.Drop - M.BuildUp
			music.Volume = 0
			music:Play()
			fadeMusic(M.Volume, M.BuildUpFade)
		end
	end)
end

local function drop()
	musicTurn += 1
	local this = musicTurn
	if not music.IsReady then
		return
	end
	-- Right on the beat, even if the build-up ran a little early or late.
	if not music.IsPlaying or math.abs(music.TimePosition - M.Drop) > 0.04 then
		music.TimePosition = M.Drop
	end
	if not music.IsPlaying then
		music:Play()
	end
	fadeMusic(M.Volume, 0.05)
	if cheerPlayer.IsPlaying then
		TweenService:Create(cheerPlayer, TweenInfo.new(0.8), { Volume = C.Cheer.Volume * M.CheerUnder }):Play()
	end
	task.delay(math.max(Config.Replay.Duration - M.FadeOut, 0), function()
		if this == musicTurn then
			stopMusic(M.FadeOut)
		end
	end)
end

local before = match:GetAttribute("State")
match:GetAttributeChangedSignal("State"):Connect(function()
	local state = match:GetAttribute("State")
	if state == before then
		return
	end
	if state == "Goal" then
		horn()
		cheer()
		if Config.Replay.Enabled then
			buildUp()
		end
	elseif state == "Replay" then
		drop()
	elseif before == "Live" and (state == "Intermission" or state == "Shootout" or state == "End") then
		buzzer()
	end
	if before == "Replay" or (before == "Goal" and state ~= "Replay") then
		stopMusic(0.3) -- the replay ended, or the match was called off
	end
	before = state
end)

-- A shootout goal only becomes the "Goal" state when it wins the match.
match:GetAttributeChangedSignal("SOPhase"):Connect(function()
	if match:GetAttribute("SOPhase") == "Result" and match:GetAttribute("SOResult") == "Goal" and match:GetAttribute("State") ~= "Goal" then
		horn()
		cheer(C.Cheer.ShootoutLength)
	end
end)
