--!strict
-- SoundLevels (client only): the volume settings. Everything we play goes through one of two faders to the
-- speakers: "Effects" or "Music". Sounds with a place in the world reach the Effects one through a
-- listener of their own (SoundLevels.place): Roblox's listener also carries voice chat, which has to
-- stay as loud as it is.

local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Settings = require(script.Parent:WaitForChild("Settings"))

local GROUP = "Game"
local CURVE = 1.6 -- half way on the slider sounds about half as loud

local SoundLevels = {}

local folder = Instance.new("Folder")
folder.Name = "Levels"
folder.Parent = SoundService

local function wire(from: Instance, to: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance, w.TargetInstance = from, to
	w.Parent = to
end

local faders: { [string]: AudioFader } = {}
local output = Instance.new("AudioDeviceOutput")
output.Parent = folder
for _, name in { "Effects", "Music" } do
	local fader = Instance.new("AudioFader")
	fader.Name = name
	fader.Parent = folder
	wire(fader, output)
	faders[name] = fader
end

-- Wire a sound into this instead of an AudioDeviceOutput of its own.
function SoundLevels.fader(name: string): AudioFader
	return faders[name]
end

-- Makes an emitter heard by our listener.
function SoundLevels.place(emitter: AudioEmitter)
	emitter.AudioInteractionGroup = GROUP
end

local listener = Instance.new("AudioListener")
listener.Name = "GameListener"
listener.AudioInteractionGroup = GROUP
wire(listener, faders.Effects)
local function follow()
	listener.Parent = Workspace.CurrentCamera
end
Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(follow)
follow()

-- The lobby characters' footsteps are Roblox's own Sounds.
local steps = Instance.new("SoundGroup")
steps.Name = "Characters"
steps.Parent = folder
local function onCharacter(character: Model)
	character.DescendantAdded:Connect(function(d)
		if d:IsA("Sound") then
			d.SoundGroup = steps
		end
	end)
	for _, d in character:GetDescendants() do
		if d:IsA("Sound") then
			d.SoundGroup = steps
		end
	end
end
local function onPlayer(player: Player)
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		onCharacter(player.Character)
	end
end
Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
	onPlayer(player)
end

local function set()
	for name, fader in faders do
		fader.Volume = (Settings.get(name) / 100) ^ CURVE
	end
	steps.Volume = faders.Effects.Volume
end
Settings.Changed:Connect(set)
set()

return SoundLevels
