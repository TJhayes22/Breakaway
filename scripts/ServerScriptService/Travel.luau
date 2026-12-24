--!strict
-- Travel: moves players between servers (docs/LOBBY_PLAN.md §14). There's one place; a private
-- practice rink is a reserved server of it, known by an id we make up.
--   * Travel.practiceId(player): this server's id if it's a private practice rink, else nil.
--   * Travel.toPractice(player): opens a new private rink and sends them there.
--   * Travel.toTutorial(player): the same, but the new server is their tutorial (§16).
--     Travel.isTutorial(player): did they arrive for that?
--   * Travel.home(player): back to a public server's lobby. With pickSpot, the team and position
--     picker opens there (Travel.wantsSpot).
--   * Travel.isInvited(player): they're here on a friend's invite.
--   * Travel.toServer(player, ids): to one of these public servers, trying them in order.
--   * Travel.cameFrom(player): the public server they switched here from, if any.
--   * Travel.homeOf(player): the region Roblox first put them in, normally the closest one, and
--     their ping there. Every move takes it along.
--   * Travel.followInvite(player): an invite carries the rink's id as launch data. Roblox may put
--     the friend on a public server first; this sends them on. (A made-up id only gives whoever
--     made it up an empty private rink.)
-- While someone is on their way their player attribute Travel holds the text TravelScreen shows;
-- TravelNote is a short message when it didn't work.
-- In Studio, private servers don't know they are one, so there the arriving player's teleport
-- data says so.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Regions = require(script.Parent.Regions)

local TRIES = 3
local RETRY_AFTER = 1.5 -- s
local GIVE_UP = 30 -- s on their way and still here
local NOTE_TIME = 5 -- s
local INVITE_WAIT = 10 -- s; launch data can come in a few seconds after the player
local ID = "^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$"

local Travel = {}

local studio = RunService:IsStudio()
local here: string? = nil
if not studio and game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0 then
	here = game.PrivateServerId
end

-- extra: more teleport data for the server they arrive on. reserved: a private rink's id. servers: public servers still to try, the current one first.
type Trip = { tries: number, full: string, reserved: string?, servers: { string }?, extra: { [string]: any }? }
local trips: { [Player]: Trip } = {}

local function failed(player: Player, why: string)
	trips[player] = nil
	player:SetAttribute("Travel", nil)
	player:SetAttribute("TravelNote", why)
	task.delay(NOTE_TIME, function()
		if player:GetAttribute("TravelNote") == why then
			player:SetAttribute("TravelNote", nil)
		end
	end)
end

local function teleportData(player: Player): { [string]: any }
	local data = player:GetJoinData().TeleportData
	return if typeof(data) == "table" then data else {}
end

function Travel.homeOf(player: Player): (string, number)
	local data = teleportData(player)
	local here, ping = Regions.here(), player:GetNetworkPing() * 1000
	if typeof(data.region) == "string" and data.region ~= "" and data.region ~= here then
		return data.region, if typeof(data.ping) == "number" then data.ping else ping
	end
	return here, ping
end

local function optionsFor(player: Player, trip: Trip): TeleportOptions
	local options = Instance.new("TeleportOptions")
	local region, ping = Travel.homeOf(player)
	local data: { [string]: any } = { region = region, ping = ping }
	if trip.reserved then
		options.ReservedServerId = trip.reserved
		data.practice = trip.reserved
	else
		data.home = true
		if trip.servers then
			options.ServerInstanceId = trip.servers[1]
			data.from = game.JobId
		end
	end
	for key, value in trip.extra or {} do
		data[key] = value
	end
	options:SetTeleportData(data)
	return options
end

-- Moves on to the next public server, if there is one to try.
local function nextServer(trip: Trip): boolean
	if trip.servers and #trip.servers > 1 then
		table.remove(trip.servers, 1)
		return true
	end
	return false
end

-- Asks Roblox until it says yes or the tries run out.
local function try(player: Player, trip: Trip)
	while trips[player] == trip and player.Parent do
		trip.tries += 1
		local options = optionsFor(player, trip)
		local ok, why = pcall(function()
			return TeleportService:TeleportAsync(game.PlaceId, { player }, options)
		end)
		if ok then
			return
		end
		warn("[Travel]", player.Name, why)
		if trip.tries >= TRIES then
			failed(player, "That didn't work. Try again in a moment.")
			return
		end
		nextServer(trip)
		task.wait(RETRY_AFTER)
	end
end

local function go(player: Player, text: string, id: string?, servers: { string }?, extra: { [string]: any }?)
	if trips[player] then
		return
	end
	local trip: Trip = {
		tries = 0,
		full = if servers then "That server just filled up. Try another one." else "That rink is full.",
		reserved = id,
		servers = servers,
		extra = extra,
	}
	trips[player] = trip
	player:SetAttribute("TravelNote", nil)
	player:SetAttribute("Travel", text)
	task.delay(GIVE_UP, function()
		if trips[player] == trip and player.Parent then
			failed(player, "That didn't work. Try again in a moment.")
		end
	end)
	task.spawn(try, player, trip)
end

-- Roblox said yes, but the move failed after all.
TeleportService.TeleportInitFailed:Connect(function(player: Player, result: Enum.TeleportResult, why: string, _place: number, _options: any)
	local trip = trips[player]
	if not trip then
		return
	end
	warn("[Travel]", player.Name, result.Name, why)
	local more = nextServer(trip)
	if result == Enum.TeleportResult.GameFull and not more then
		failed(player, trip.full)
	elseif trip.tries >= TRIES then
		failed(player, "That didn't work. Try again in a moment.")
	else
		task.wait(RETRY_AFTER)
		try(player, trip)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	trips[player] = nil
end)

function Travel.practiceId(player: Player): string?
	if studio and not here then
		if workspace:GetAttribute("DevTutorial") then
			here = "studio"
			return here
		end
		local id = teleportData(player).practice
		if typeof(id) == "string" then
			here = id
		end
	end
	return here
end

function Travel.toPractice(player: Player)
	go(player, "Opening your private rink...", HttpService:GenerateGUID(false))
end

function Travel.toTutorial(player: Player)
	go(player, "Opening the tutorial...", HttpService:GenerateGUID(false), nil, { tutorial = true })
end

-- In Studio, the workspace attribute DevTutorial makes any playtest one.
function Travel.isTutorial(player: Player): boolean
	return teleportData(player).tutorial == true or (studio and workspace:GetAttribute("DevTutorial") == true)
end

function Travel.home(player: Player, text: string?, pickSpot: boolean?)
	go(player, text or "Back to the lobby...", nil, nil, if pickSpot then { pick = true } else nil)
end

function Travel.wantsSpot(player: Player): boolean
	return teleportData(player).pick == true
end

function Travel.isInvited(player: Player): boolean
	local id = player:GetJoinData().LaunchData
	return typeof(id) == "string" and id ~= "" and not teleportData(player).home
end

function Travel.toServer(player: Player, ids: { string })
	go(player, "Switching servers...", nil, table.clone(ids))
end

function Travel.cameFrom(player: Player): string?
	local id = teleportData(player).from
	return if typeof(id) == "string" then id else nil
end

function Travel.followInvite(player: Player)
	local start = os.clock()
	while player.Parent and os.clock() - start < INVITE_WAIT do
		if teleportData(player).home then
			return -- just came back from a rink; the invite they first joined with is used up
		end
		local id = player:GetJoinData().LaunchData
		if typeof(id) == "string" and id ~= "" then
			if string.match(id, ID) and player:GetAttribute("OnIce") ~= true then
				go(player, "Joining your friend's rink...", id)
			end
			return
		end
		task.wait(0.5)
	end
end

return Travel
