--!strict
-- MatchSounds (client only, sound only): the goal horn and the period buzzer, from the Match
-- attributes MatchServer publishes. Played straight to the speakers with an arena echo, so
-- everyone hears them the same.
--   * Horn: every goal, shootout goals included. Fades out as the replay starts.
--   * Buzzer: a period running out.
-- Settings: Config.Sound.Match.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Config)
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

local output = Instance.new("AudioDeviceOutput")
output.Parent = folder
local tail = Instance.new("AudioReverb")
tail.DecayTime = C.TailTime
tail.WetLevel = C.TailLevel
tail.Parent = folder
wire(tail, output)

type Settings = { Asset: string, Start: number, Volume: number, Pitch: number, Length: number, Fade: number }
local function sound(name: string, S: Settings): () -> ()
	local player = Instance.new("AudioPlayer")
	player.Name = name
	player.Asset = S.Asset
	player.PlaybackSpeed = S.Pitch
	player.Parent = folder
	wire(player, tail)
	local latest = 0
	local fade: Tween? = nil
	return function()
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
		player.TimePosition = S.Start
		player.Volume = S.Volume
		player:Play()
		task.delay(S.Length, function()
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
	end
end
local horn = sound("Horn", C.Horn)
local buzzer = sound("Buzzer", C.Buzzer)

local before = match:GetAttribute("State")
match:GetAttributeChangedSignal("State"):Connect(function()
	local state = match:GetAttribute("State")
	if state == before then
		return
	end
	if state == "Goal" then
		horn()
	elseif before == "Live" and (state == "Intermission" or state == "Shootout" or state == "End") then
		buzzer()
	end
	before = state
end)

-- A shootout goal only becomes the "Goal" state when it wins the match.
match:GetAttributeChangedSignal("SOPhase"):Connect(function()
	if match:GetAttribute("SOPhase") == "Result" and match:GetAttribute("SOResult") == "Goal" and match:GetAttribute("State") ~= "Goal" then
		horn()
	end
end)
