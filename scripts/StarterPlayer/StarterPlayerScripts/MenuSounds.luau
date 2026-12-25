--!strict
-- MenuSounds (client only): what menus sound like, from the rink's own recordings (Config.Sound): a
-- stick tap for a click, a lighter one when the mouse comes over a button, and a swish for a window.
-- Follows the effects volume.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local S = require(ReplicatedStorage.Config).Sound
local SoundLevels = require(script.Parent:WaitForChild("SoundLevels"))

type Clip = { asset: string, from: number, to: number, volume: number, pitch: number, gap: number }
local CLIPS: { [string]: Clip } = {
	Hover = { asset = S.Puck.Taps, from = 4.57, to = 4.66, volume = 0.16, pitch = 1.7, gap = 0.05 },
	Click = { asset = S.Puck.Taps, from = 0.685, to = 0.87, volume = 0.4, pitch = 1.15, gap = 0.03 },
	Open = { asset = S.Puck.Net.Swish, from = 0, to = 0.27, volume = 0.35, pitch = 1, gap = 0.1 },
	Close = { asset = S.Puck.Net.Swish, from = 0, to = 0.27, volume = 0.2, pitch = 1.35, gap = 0.1 },
}

local MenuSounds = {}

local voices: { [string]: { player: AudioPlayer, plays: number, last: number } } = {}
if S.Enabled then
	local folder = Instance.new("Folder")
	folder.Name = "MenuSounds"
	for name, clip in CLIPS do
		local p = Instance.new("AudioPlayer")
		p.Name = name
		p.Asset = clip.asset
		p.Volume = clip.volume
		p.PlaybackSpeed = clip.pitch
		p.Parent = folder
		local w = Instance.new("Wire")
		w.SourceInstance, w.TargetInstance = p, SoundLevels.fader("Effects")
		w.Parent = p
		voices[name] = { player = p, plays = 0, last = 0 }
	end
	folder.Parent = SoundService
end

function MenuSounds.play(name: string)
	local clip, v = CLIPS[name], voices[name]
	if not v or not v.player.IsReady or os.clock() - v.last < clip.gap then
		return
	end
	v.last = os.clock()
	v.plays += 1
	local this = v.plays
	v.player:Stop()
	v.player.TimePosition = clip.from
	v.player:Play()
	task.delay((clip.to - clip.from) / clip.pitch, function()
		if this == v.plays then
			v.player:Stop()
		end
	end)
end

-- A button that sounds like one.
function MenuSounds.button(b: GuiButton)
	b.MouseEnter:Connect(function()
		if b.Active and b.GuiState ~= Enum.GuiState.NonInteractable then
			MenuSounds.play("Hover")
		end
	end)
	b.Activated:Connect(function()
		MenuSounds.play("Click")
	end)
end

return MenuSounds
