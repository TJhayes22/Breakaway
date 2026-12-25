--!strict
-- SettingsServer: saves the players' settings (docs/STATS_PLAN.md §6) with the rest of their profile.
-- The client sends them all as text; whatever it sends, only what SettingsList allows is kept.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local PlayerProfile = require(ServerScriptService.PlayerProfile)
local SettingsList = require(ReplicatedStorage.SettingsList)

local GAP = 1 -- s between two from one player; the last one in it counts
local waiting: { [Player]: any } = {}

local function keep(player: Player)
	local text = waiting[player]
	waiting[player] = nil
	if text ~= nil then
		PlayerProfile.set(player, "settings", SettingsList.write(SettingsList.read(text)))
	end
end

local remote = Instance.new("RemoteEvent")
remote.Name = "SaveSettings"
local busy: { [Player]: boolean } = {}
remote.OnServerEvent:Connect(function(player: Player, text: any)
	if typeof(text) ~= "string" or #text > 2000 or not PlayerProfile.get(player) then
		return
	end
	waiting[player] = text
	if not busy[player] then
		busy[player] = true
		keep(player)
		task.delay(GAP, function()
			busy[player] = nil
			keep(player)
		end)
	end
end)
remote.Parent = ReplicatedStorage

Players.PlayerRemoving:Connect(function(player)
	keep(player) -- PlayerProfile's last save waits a frame for this
	busy[player] = nil
end)
