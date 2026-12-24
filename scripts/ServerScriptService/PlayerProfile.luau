--!strict
-- PlayerProfile: each player's saved data (docs/CHARACTER_PLAN.md §18). Server only.
--
-- One DataStore key per player, "User_<UserId>" in the "PlayerProfiles" store, so Roblox can
-- delete it automatically on a right-to-be-forgotten request (once the User_{UserId} template
-- is added in Creator Hub > Data Stores Manager > RTBF Deletion). Every write passes the
-- UserId along for the same reason.
--
-- For now it holds the jersey and the stick's look (a StickCosmetics id); cosmetics, XP and coins extend it later. The copy in
-- memory is what the game uses during a session; save() writes it whole. If loading failed
-- (data stores down, or no API access in Studio), the profile stays unsaved for the session
-- so a later save can't wipe the real data.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")

local PlayerProfile = {}

export type Profile = {
	version: number,
	jersey: { name: string?, number: string? },
	stick: string?,
	tutorial: string?, -- "skipped", "started" or "done"; nil = never asked
}

type Entry = { data: Profile, loaded: boolean }

local STORE = "PlayerProfiles"
local VERSION = 1
local RETRIES = 3

local store: DataStore? = nil
do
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

local function blank(): Profile
	return { version = VERSION, jersey = {} }
end

-- Fills in anything an older or damaged save is missing.
local function clean(raw: any): Profile
	local p = blank()
	if typeof(raw) == "table" then
		if typeof(raw.jersey) == "table" then
			if typeof(raw.jersey.name) == "string" then
				p.jersey.name = raw.jersey.name
			end
			if typeof(raw.jersey.number) == "string" then
				p.jersey.number = raw.jersey.number
			end
		end
		if typeof(raw.stick) == "string" then
			p.stick = raw.stick
		end
		if typeof(raw.tutorial) == "string" then
			p.tutorial = raw.tutorial
		end
	end
	return p
end

-- Loads (once) and returns the player's profile. Yields. Never errors: on failure it returns
-- a blank profile that won't be saved this session.
function PlayerProfile.load(player: Player): Profile
	local entry = entries[player]
	if entry then
		return entry.data
	end
	while loading[player] do
		task.wait()
	end
	if entries[player] then
		return entries[player].data
	end
	loading[player] = true
	local data, loaded = blank(), false
	if store then
		for attempt = 1, RETRIES do
			local ok, result = pcall(function()
				return (store :: DataStore):GetAsync(key(player))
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
		entries[player] = { data = data, loaded = loaded }
	end
	return data
end

-- The loaded profile, or nil if it isn't loaded yet.
function PlayerProfile.get(player: Player): Profile?
	local entry = entries[player]
	return if entry then entry.data else nil
end

-- Writes the player's profile. Yields. Returns whether it was saved.
function PlayerProfile.save(player: Player): boolean
	local entry = entries[player]
	if not (entry and entry.loaded and store) then
		return false
	end
	local data = entry.data
	local ok, err = pcall(function()
		(store :: DataStore):UpdateAsync(key(player), function()
			return data, { player.UserId }
		end)
	end)
	if not ok then
		warn("[PlayerProfile] save failed for", player.UserId, ":", err)
	end
	return ok
end

-- Did their save really load (and so can be saved)?
function PlayerProfile.isLoaded(player: Player): boolean
	local entry = entries[player]
	return entry ~= nil and entry.loaded
end

-- Remembers how far they got with the tutorial, and saves. Yields. "done" stays done.
function PlayerProfile.setTutorial(player: Player, value: string)
	local data = PlayerProfile.load(player)
	if data.tutorial ~= "done" and data.tutorial ~= value then
		data.tutorial = value
		PlayerProfile.save(player)
	end
end

Players.PlayerRemoving:Connect(function(player)
	entries[player] = nil
end)

return PlayerProfile
