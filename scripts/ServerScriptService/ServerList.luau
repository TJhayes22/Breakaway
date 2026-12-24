--!strict
-- ServerList: the public servers, for PLAY > SWITCH SERVER (docs/LOBBY_PLAN.md §15). Every public
-- server keeps one entry in a list all servers share (a MemoryStore sorted map): how many players
-- it has and how its match is going. Entries run out by themselves, so a crashed server drops off.
--   * ServerList.start(): put this server on the list. Private servers and practice rinks don't.
--   * ServerList.others(): the other servers, ones with room first, the busiest on top; nil if the
--     list can't be reached. Yields.

local HttpService = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local Regions = require(script.Parent.Regions)
local C = Config.Servers

export type Server = { id: string, players: number, state: string, period: number, home: number, away: number, region: string }

local ServerList = {}

-- Studio servers have no id. A made-up one still tests the list, just not the move.
local myId = if game.JobId ~= "" then game.JobId else HttpService:GenerateGUID(false)
local map: MemoryStoreSortedMap? = nil
do
	local ok, result = pcall(function()
		return MemoryStoreService:GetSortedMap("PublicServers")
	end)
	if ok then
		map = result
	else
		warn("[ServerList]", result)
	end
end

local started, closing, changed = false, false, false

local function post()
	local match = ReplicatedStorage:FindFirstChild("Match")
	local function read(name: string): any
		return if match then match:GetAttribute(name) else nil
	end
	local count = #Players:GetPlayers()
	local entry = {
		players = count,
		state = read("State") or "Waiting",
		period = read("Period") or 1,
		home = read("HomeScore") or 0,
		away = read("AwayScore") or 0,
		version = game.PlaceVersion,
		region = Regions.here(),
	}
	-- Lowest first: servers with room, the busiest of them on top, then the full ones.
	local order = if count < C.Size then -count else 1
	local ok, why = pcall(function()
		(map :: MemoryStoreSortedMap):SetAsync(myId, entry, C.Expires, order)
	end)
	if not ok then
		warn("[ServerList] couldn't post:", why)
	end
end

function ServerList.start()
	if started or not map or game.PrivateServerId ~= "" then
		return
	end
	started = true
	local function mark()
		changed = true
	end
	Players.PlayerAdded:Connect(mark)
	Players.PlayerRemoving:Connect(mark)
	task.spawn(function()
		local match = ReplicatedStorage:WaitForChild("Match")
		for _, name in { "State", "Period", "HomeScore", "AwayScore" } do
			match:GetAttributeChangedSignal(name):Connect(mark)
		end
	end)
	task.spawn(function()
		while not closing do
			changed = false
			post()
			local since = os.clock()
			task.wait(C.PostGap)
			while not changed and not closing and os.clock() - since < C.PostEvery do
				task.wait(0.5)
			end
		end
	end)
	game:BindToClose(function()
		closing = true
		pcall(function()
			(map :: MemoryStoreSortedMap):RemoveAsync(myId)
		end)
	end)
end

local cache: { Server }? = nil
local cachedAt = -math.huge
local reading = false

function ServerList.others(): { Server }?
	while reading do
		task.wait()
	end
	if os.clock() - cachedAt < C.ReadEvery then
		return cache
	end
	reading = true
	local ok, items = pcall(function()
		return (map :: MemoryStoreSortedMap):GetRangeAsync(Enum.SortDirection.Ascending, C.Read + 1)
	end)
	cache = nil
	if ok then
		local list: { Server } = {}
		for _, item in items do
			local e = item.value
			-- Never back to an older version of the game than the one you're on.
			if item.key ~= myId and typeof(e) == "table" and (e.players or 0) > 0 and (e.version or 0) >= game.PlaceVersion then
				table.insert(list, { id = item.key, players = e.players, state = e.state, period = e.period, home = e.home, away = e.away, region = e.region or "" })
			end
		end
		cache = list
	else
		warn("[ServerList] couldn't read:", items)
	end
	cachedAt = os.clock()
	reading = false
	return cache
end

return ServerList
