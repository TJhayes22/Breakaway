--!strict
-- PackSounds (client only): the sounds of opening a pack. Heard the same everywhere, so they go
-- straight to the output. Recordings are from the Creator Store ("Pro Sound Effects") or already
-- used in the game (Config.Sound).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local S = require(ReplicatedStorage.Config).Sound
local SoundLevels = require(script.Parent:WaitForChild("SoundLevels"))

type Clip = { asset: string, from: number, to: number, volume: number, pitch: number, fade: number? }
local CLIPS: { [string]: Clip } = {
	Shot = { asset = S.Puck.Slap, from = 1.412, to = 1.95, volume = 0.3, pitch = 1 },
	Thud = { asset = S.Puck.Net.Thump, from = 0.025, to = 0.4, volume = 0.5, pitch = 0.9 },
	Boom = { asset = S.Puck.Net.Thump, from = 0.025, to = 0.5, volume = 1, pitch = 0.55 },
	Crack1 = { asset = "rbxassetid://9114858761", from = 0.22, to = 0.72, volume = 0.9, pitch = 1 }, -- "Ice Cracks 2 (SFX)"
	Crack2 = { asset = "rbxassetid://9114858583", from = 0.42, to = 0.85, volume = 0.7, pitch = 1 }, -- "Ice Crackle Large Block Cracks 1 (SFX)"
	Crack3 = { asset = "rbxassetid://9114858583", from = 1.38, to = 1.8, volume = 0.7, pitch = 0.9 },
	Shatter = { asset = "rbxassetid://9114856215", from = 0.33, to = 1.7, volume = 1.4, pitch = 1 }, -- "Ice Block Drop To Concrete Shatter 2 (SFX)"
	Pieces = { asset = "rbxassetid://9125610574", from = 0.48, to = 1.9, volume = 0.7, pitch = 1 }, -- "Ice Break Small Pieces Break Fall To Concret (SFX)"
	Tear = { asset = "rbxassetid://9125724621", from = 0.1, to = 0.5, volume = 0.6, pitch = 1.1 }, -- "Paper Tear Fast Harsh Rip ... (SFX)"
	Chime = { asset = "rbxassetid://9116395085", from = 0.3, to = 4.2, volume = 2.6, pitch = 1, fade = 1 }, -- "Magic Glows Soft Clusters Of Chiming Hits 5 (SFX)"
	Shimmer = { asset = "rbxassetid://9116418035", from = 0.45, to = 3, volume = 1.6, pitch = 1, fade = 0.8 }, -- "Magic Tone Falling Shimmer Flanged 3 (SFX)"
	Coin = { asset = S.Puck.Post.Asset, from = 0.098, to = 0.35, volume = 0.1, pitch = 1.9 },
	Horn = { asset = S.Match.Horn.Asset, from = 0, to = 2.6, volume = 0.3, pitch = 1, fade = 0.6 },
	Cheer = { asset = S.Match.Cheer.Asset, from = 0.7, to = 5.5, volume = 0.6, pitch = 1, fade = 1.6 },
}

local PackSounds = {}

local folder: Folder? = nil
type Voice = { player: AudioPlayer, plays: number }
local voices: { [string]: { Voice } } = {}
local turn: { [string]: number } = {}

-- Loads them all, so the first one isn't late.
function PackSounds.load()
	if folder or not S.Enabled then
		return
	end
	local f = Instance.new("Folder")
	f.Name = "PackSounds"
	local out = SoundLevels.fader("Effects")
	for name, clip in CLIPS do
		voices[name] = {}
		for i = 1, if name == "Coin" then 4 else 2 do
			local p = Instance.new("AudioPlayer")
			p.Name = name .. i
			p.Asset = clip.asset
			p.Parent = f
			local w = Instance.new("Wire")
			w.SourceInstance, w.TargetInstance = p, out
			w.Parent = p
			voices[name][i] = { player = p, plays = 0 }
		end
	end
	f.Parent = SoundService
	folder = f
end

function PackSounds.play(name: string, volume: number?, pitch: number?)
	local list, clip = voices[name], CLIPS[name]
	if not list then
		return
	end
	turn[name] = (turn[name] or 0) % #list + 1
	local v = list[turn[name]]
	if not v.player.IsReady then
		return
	end
	v.plays += 1
	local this = v.plays
	local p = v.player
	local speed = clip.pitch * (pitch or 1)
	p:Stop()
	p.Volume = math.min(3, clip.volume * (volume or 1))
	p.PlaybackSpeed = speed
	p.TimePosition = clip.from
	p:Play()
	local fade = clip.fade or 0.06
	task.delay(math.max(0, (clip.to - clip.from) / speed - fade), function()
		if v.plays == this then
			TweenService:Create(p, TweenInfo.new(fade), { Volume = 0 }):Play()
			task.wait(fade)
			if v.plays == this then
				p:Stop()
			end
		end
	end)
end

function PackSounds.stop()
	for _, list in voices do
		for _, v in list do
			v.plays += 1
			v.player:Stop()
		end
	end
end

return PackSounds
