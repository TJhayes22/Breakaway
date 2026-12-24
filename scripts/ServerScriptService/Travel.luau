--!strict
-- Travel: moves players between servers (docs/LOBBY_PLAN.md §14). There's one place; a private
-- practice rink is a reserved server of it, known by an id we make up.
--   * Travel.practiceId(player): this server's id if it's a private practice rink, else nil.
--   * Travel.toPractice(player): opens a new private rink and sends them there.
--   * Travel.home(player): back to a public server's lobby.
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

type Trip = { tries: number }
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

-- Asks Roblox until it says yes or the tries run out.
local function try(player: Player, trip: Trip, options: TeleportOptions)
	while trips[player] == trip and player.Parent do
		trip.tries += 1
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
		task.wait(RETRY_AFTER)
	end
end

local function go(player: Player, text: string, id: string?)
	if trips[player] then
		return
	end
	local trip: Trip = { tries = 0 }
	trips[player] = trip
	player:SetAttribute("TravelNote", nil)
	player:SetAttribute("Travel", text)
	local options = Instance.new("TeleportOptions")
	if id then
		options.ReservedServerId = id
		options:SetTeleportData({ practice = id })
	else
		options:SetTeleportData({ home = true })
	end
	task.delay(GIVE_UP, function()
		if trips[player] == trip and player.Parent then
			failed(player, "That didn't work. Try again in a moment.")
		end
	end)
	task.spawn(try, player, trip, options)
end

-- Roblox said yes, but the move failed after all.
TeleportService.TeleportInitFailed:Connect(function(player: Player, result: Enum.TeleportResult, why: string, _place: number, options: any)
	local trip = trips[player]
	if not trip then
		return
	end
	warn("[Travel]", player.Name, result.Name, why)
	if result == Enum.TeleportResult.GameFull then
		failed(player, "That rink is full.")
	elseif trip.tries >= TRIES then
		failed(player, "That didn't work. Try again in a moment.")
	else
		task.wait(RETRY_AFTER)
		try(player, trip, options)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	trips[player] = nil
end)

local function teleportData(player: Player): { [string]: any }
	local data = player:GetJoinData().TeleportData
	return if typeof(data) == "table" then data else {}
end

function Travel.practiceId(player: Player): string?
	if studio and not here then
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

function Travel.home(player: Player, text: string?)
	go(player, text or "Back to the lobby...")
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
