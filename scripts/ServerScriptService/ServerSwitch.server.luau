--!strict
-- ServerSwitch: what PLAY > SWITCH SERVER asks for (docs/LOBBY_PLAN.md §15), through
-- ReplicatedStorage.Servers:
--   * Servers("list"): the other public servers (ServerList), sorted for this player: with room
--     before full, their own region first (the busiest on top), then the nearest others.
--   * Servers("join", id): moves them to that one (Travel). No id: a random one with room in their
--     region, else the nearest one elsewhere.
-- The ping is a guess: theirs in their own region, plus the distance from there (Regions).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local Regions = require(script.Parent.Regions)
local ServerList = require(script.Parent.ServerList)
local Travel = require(script.Parent.Travel)

local C = Config.Servers
local TRY = 3 -- servers tried for one JOIN RANDOM

type Choice = ServerList.Server & { area: string, near: boolean, ping: number? }

local function choicesFor(player: Player, list: { ServerList.Server }): { Choice }
	local home, homePing = Travel.homeOf(player)
	local out: { Choice } = {}
	for _, s in list do
		local extra = Regions.extraPing(home, s.region)
		local c = table.clone(s) :: any
		c.area = Regions.area(s.region)
		c.near = home ~= "" and c.area == Regions.area(home)
		if s.region ~= "" and s.region == Regions.here() then
			c.ping = math.round(player:GetNetworkPing() * 1000) -- same place as this server
		elseif extra then
			c.ping = math.round(homePing + extra)
		end
		table.insert(out, c)
	end
	table.sort(out, function(a, b)
		local fullA, fullB = a.players >= C.Size, b.players >= C.Size
		if fullA ~= fullB then
			return fullB
		elseif a.near ~= b.near then
			return a.near
		elseif not a.near and a.ping ~= b.ping then
			return (a.ping or math.huge) < (b.ping or math.huge)
		elseif a.players ~= b.players then
			return a.players > b.players
		end
		return a.id < b.id
	end)
	return out
end

-- Which servers to try, in order.
local function pick(player: Player, choices: { Choice }, id: any): { string }
	local near: { string }, far: { string } = {}, {}
	local last = Travel.cameFrom(player)
	local lastOpen = false
	for _, c in choices do
		if c.players < C.Size and (id == nil or c.id == id) then
			if id == nil and c.id == last then
				lastOpen = true
			else
				table.insert(if c.near then near else far, c.id)
			end
		end
	end
	Random.new():Shuffle(near)
	table.move(far, 1, #far, #near + 1, near)
	if lastOpen then
		table.insert(near, last :: string) -- the one they just left only if nothing else has room
	end
	return table.move(near, 1, math.min(#near, TRY), 1, {})
end

local servers = Instance.new("RemoteFunction")
servers.Name = "Servers"
servers.OnServerInvoke = function(player: Player, action: any, id: any): { [string]: any }
	local list = ServerList.others()
	if action == "list" then
		if not list then
			return { ok = false }
		end
		local choices = choicesFor(player, list)
		return { ok = true, servers = table.move(choices, 1, math.min(#choices, C.Shown), 1, {}) }
	elseif action ~= "join" then
		return { ok = false, message = "That didn't work, try again." }
	end
	if player:GetAttribute("OnIce") or player:GetAttribute("JoinAt") or player:GetAttribute("Travel") then
		return { ok = false, message = "You're already going in." }
	elseif not list then
		return { ok = false, message = "Can't reach the server list. Try again in a moment." }
	end
	local ids = pick(player, choicesFor(player, list), id)
	if #ids == 0 then
		return { ok = false, message = if id == nil then "No other servers with room right now." else "That server is full or gone. Pick another one." }
	end
	Travel.toServer(player, ids)
	return { ok = true }
end
servers.Parent = ReplicatedStorage
