--!strict
-- PlayerProfile: each player's saved data (docs/CHARACTER_PLAN.md §18, PROGRESSION_PLAN.md §10).
-- Server only: the jersey, the stick's look (a StickCosmetics id), the tutorial, XP and biscuits
-- ("coins" in code).
--
-- One DataStore key per player, "User_<UserId>" in the "PlayerProfiles" store, so Roblox can
-- delete it automatically on a right-to-be-forgotten request (once the User_{UserId} template
-- is added in Creator Hub > Data Stores Manager > RTBF Deletion). Every write passes the
-- UserId along for the same reason.
--
-- Players hop between servers, and an old server may still be saving when the new one has
-- already loaded. So a save never writes the copy in memory: it sends the changes ("+20
-- biscuits", "stick = x"), and they're applied to whatever is stored at that moment. Each batch of
-- changes has an id that is stored too, so trying again after an unclear error can't pay twice.
-- That also makes saving safe when loading failed.
--
-- Changes show right away and are written by save(): after a match, on leaving the ice or the
-- game, and every Config.Progress.Autosave seconds. The player's attributes XP and Coins show the
-- totals; ProgressOff is true while they couldn't be loaded.
--
-- In Studio nothing real is read or written: a stand-in store lasts as long as the playtest.
-- The workspace attribute DevSaveFail makes it fail: "Before" or "After" the write.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Config)
local Levels = require(ReplicatedStorage.Levels)

local PlayerProfile = {}

export type Profile = {
	version: number,
	jersey: { name: string?, number: string? },
	stick: string?,
	tutorial: string?, -- "skipped", "started" or "done"; nil = never asked
	xp: number,
	coins: number,
	saves: { string }, -- ids of the last batches written
}

-- Changes not written yet. set: "name", "number", "stick" or "tutorial" to its new value.
type Batch = { id: string, set: { [string]: string }, xp: number, coins: number }
type Entry = {
	data: Profile,
	loaded: boolean,
	pending: Batch,
	dirty: boolean, -- pending holds something
	batch: Batch?, -- being written, or to be tried again
	saving: boolean,
	leaving: boolean,
}

local STORE = "PlayerProfiles"
local VERSION = 1
local RETRIES = 3
local SAVES_KEPT = 10
local CLOSE_WAIT = 25 -- s a closing server waits for its saves

local function copy(value: any): any
	if typeof(value) ~= "table" then
		return value
	end
	local new = {}
	for k, v in value do
		new[k] = copy(v)
	end
	return new
end

local function standIn(): any
	local saved: { [string]: any } = {}
	return {
		GetAsync = function(_, key: string): any
			return copy(saved[key])
		end,
		UpdateAsync = function(_, key: string, change: (any) -> any): any
			local fail = workspace:GetAttribute("DevSaveFail")
			if fail == "Before" then
				error("DevSaveFail: not written")
			end
			local new = change(copy(saved[key]))
			saved[key] = copy(new)
			if fail == "After" then
				error("DevSaveFail: written, but it looks failed")
			end
			return new
		end,
	}
end

local store: any = nil
if RunService:IsStudio() then
	store = standIn()
else
	local ok, result = pcall(DataStoreService.GetDataStore, DataStoreService, STORE)
	if ok then
		store = result
	else
		warn("[PlayerProfile] no data store:", result)
	end
end

local entries: { [Player]: Entry } = {}
local loading: { [Player]: boolean } = {}

local function key(player: Player): string
	return "User_" .. player.UserId
end

local function newBatch(): Batch
	return { id = HttpService:GenerateGUID(false), set = {}, xp = 0, coins = 0 }
end

-- A copy with anything missing or damaged filled in. Fields this version doesn't know are kept,
-- so a server on an older version can't drop what a newer one saved.
local function clean(raw: any): Profile
	local p: any = if typeof(raw) == "table" then copy(raw) else {}
	local function text(v: any): string?
		return if typeof(v) == "string" then v else nil
	end
	local function count(v: any): number
		return if typeof(v) == "number" and v == v and v > 0 and v < 1e12 then math.floor(v) else 0
	end
	p.version = VERSION
	if typeof(p.jersey) ~= "table" then
		p.jersey = {}
	end
	p.jersey.name, p.jersey.number = text(p.jersey.name), text(p.jersey.number)
	p.stick, p.tutorial = text(p.stick), text(p.tutorial)
	p.xp, p.coins = count(p.xp), count(p.coins)
	if typeof(p.saves) ~= "table" then
		p.saves = {}
	end
	return p
end

-- Makes a batch's changes. The biscuits for new levels are worked out here, from the XP that's
-- really stored, so a level never pays twice.
local function apply(p: Profile, b: Batch)
	local xp = b.xp
	for field, value in b.set do
		if field == "name" then
			p.jersey.name = value
		elseif field == "number" then
			p.jersey.number = value
		elseif field == "stick" then
			p.stick = value
		elseif field == "tutorial" and p.tutorial ~= "done" then
			p.tutorial = value
			if value == "done" then
				xp += Config.Progress.TutorialXp
			end
		end
	end
	p.coins += b.coins + Levels.coinsBetween(p.xp, p.xp + xp)
	p.xp += xp
end

local function publish(player: Player)
	local entry = entries[player]
	if entry and player.Parent then
		player:SetAttribute("XP", entry.data.xp)
		player:SetAttribute("Coins", entry.data.coins)
		player:SetAttribute("ProgressOff", if entry.loaded then nil else true)
	end
end

-- Loads (once) and returns the player's profile. Yields. Never errors: on failure it returns
-- a blank profile; what changes this session is still saved.
function PlayerProfile.load(player: Player): Profile
	while loading[player] do
		task.wait()
	end
	local entry = entries[player]
	if entry then
		return entry.data
	end
	loading[player] = true
	local data, loaded = clean(nil), false
	if store then
		for attempt = 1, RETRIES do
			local ok, result = pcall(function()
				return store:GetAsync(key(player))
			end)
			if ok then
				data, loaded = clean(result), true
				break
			end
			warn("[PlayerProfile] load failed for", player.UserId, "(try " .. attempt .. "):", result)
			task.wait(attempt)
		end
	end
	loading[player] = nil
	if player.Parent then
		entries[player] = {
			data = data,
			loaded = loaded,
			pending = newBatch(),
			dirty = false,
			batch = nil,
			saving = false,
			leaving = false,
		}
		publish(player)
	end
	return data
end

-- The loaded profile, or nil if it isn't loaded yet. Read only: change it with set and earn.
function PlayerProfile.get(player: Player): Profile?
	local entry = entries[player]
	return if entry then entry.data else nil
end

-- Did their save really load?
function PlayerProfile.isLoaded(player: Player): boolean
	local entry = entries[player]
	return entry ~= nil and entry.loaded
end

local function change(player: Player, b: Batch)
	local entry = entries[player]
	if not entry then
		return
	end
	apply(entry.data, b)
	for field, value in b.set do
		entry.pending.set[field] = value
	end
	entry.pending.xp += b.xp
	entry.pending.coins += b.coins
	entry.dirty = true
	publish(player)
end

-- field: "name", "number" (the jersey's), "stick" or "tutorial". Written by the next save().
function PlayerProfile.set(player: Player, field: string, value: string)
	local b = newBatch()
	b.set[field] = value
	change(player, b)
end

-- XP and biscuits; new levels add theirs. Written by the next save().
function PlayerProfile.earn(player: Player, xp: number, coins: number)
	local b = newBatch()
	b.xp, b.coins = xp, coins
	change(player, b)
end

-- Writes one batch. After an error it stays, to be tried again as it is.
local function write(player: Player, entry: Entry): boolean
	if not entry.batch then
		entry.batch = entry.pending
		entry.pending = newBatch()
		entry.dirty = false
	end
	local b = entry.batch :: Batch
	local result: Profile? = nil
	local ok, err = pcall(function()
		store:UpdateAsync(key(player), function(raw)
			local p = clean(raw)
			if not table.find(p.saves, b.id) then
				apply(p, b)
				table.insert(p.saves, b.id)
				while #p.saves > SAVES_KEPT do
					table.remove(p.saves, 1)
				end
			end
			result = p
			return p, { player.UserId }
		end)
	end)
	if not ok or not result then
		warn("[PlayerProfile] save failed for", player.UserId, ":", err)
		return false
	end
	entry.batch = nil
	-- What's stored may hold more than we knew (another server's changes), plus ours since.
	local data = clean(result)
	apply(data, entry.pending)
	entry.data = data
	entry.loaded = true
	publish(player)
	return true
end

-- Writes everything that changed. Yields. Returns whether it's all saved.
function PlayerProfile.save(player: Player): boolean
	local entry = entries[player]
	if not (entry and store) then
		return false
	end
	while entry.saving do
		task.wait()
	end
	entry.saving = true
	local ok = true
	while ok and (entry.batch or entry.dirty) do
		ok = write(player, entry)
	end
	entry.saving = false
	return ok
end

-- Remembers how far they got with the tutorial, and saves. Yields. "done" stays done.
function PlayerProfile.setTutorial(player: Player, value: string)
	local data = PlayerProfile.load(player)
	if data.tutorial ~= "done" and data.tutorial ~= value then
		PlayerProfile.set(player, "tutorial", value)
		PlayerProfile.save(player)
	end
end

-- They're gone: the last save, then forget them.
local function finish(player: Player)
	local entry = entries[player]
	if not entry or entry.leaving then
		return
	end
	entry.leaving = true
	for attempt = 1, RETRIES do
		if PlayerProfile.save(player) then
			break
		end
		task.wait(attempt)
	end
	entries[player] = nil
end

Players.PlayerRemoving:Connect(finish)
game:BindToClose(function()
	for player in entries do
		task.spawn(finish, player)
	end
	local start = os.clock()
	while next(entries) and os.clock() - start < CLOSE_WAIT do
		task.wait()
	end
end)

task.spawn(function()
	while true do
		task.wait(Config.Progress.Autosave)
		for player, entry in entries do
			if (entry.dirty or entry.batch) and not entry.leaving then
				task.spawn(PlayerProfile.save, player)
			end
		end
	end
end)

return PlayerProfile
