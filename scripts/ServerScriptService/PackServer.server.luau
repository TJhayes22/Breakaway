--!strict
-- PackServer: opening packs (docs/PROGRESSION_PLAN.md §16). ReplicatedStorage.OpenPack(pack id)
-- returns { ok, message?, item?, new?, biscuits? }. The server rolls and pays before it answers,
-- so the opening on screen only shows what already happened.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage.Items)
local Packs = require(ReplicatedStorage.Packs)
local PlayerProfile = require(script.Parent.PlayerProfile)

local SAVE_AFTER = 5 -- s, so opening many in a row is one save (leaving saves too)

local saving: { [Player]: boolean } = {}

local remote = Instance.new("RemoteFunction")
remote.Name = "OpenPack"
remote.OnServerInvoke = function(player: Player, id: any): { [string]: any }
	local pack = Packs.find(id)
	if not pack or #Items.List == 0 then
		return { ok = false, message = "That didn't work." }
	elseif not PlayerProfile.isLoaded(player) then
		return { ok = false, message = "Your packs couldn't be loaded. Try again later." }
	end
	local result = PlayerProfile.open(player, pack.id)
	if not result then
		return { ok = false, message = "You don't have that pack." }
	end
	if not saving[player] then
		saving[player] = true
		task.delay(SAVE_AFTER, function()
			saving[player] = nil
			PlayerProfile.save(player)
		end)
	end
	return { ok = true, item = result.item, new = result.new, biscuits = result.biscuits }
end
remote.Parent = ReplicatedStorage

Players.PlayerRemoving:Connect(function(player)
	saving[player] = nil
end)
