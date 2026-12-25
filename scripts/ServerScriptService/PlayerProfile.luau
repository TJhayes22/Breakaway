--!strict
-- PlayerProfile: each player's saved data (docs/CHARACTER_PLAN.md §18, PROGRESSION_PLAN.md §10).
-- Server only: the jersey, the look (StickCosmetics, TapeCosmetics, CardCosmetics, FaceCosmetics and GoalCosmetics ids, SkinTone), the
-- tutorial, settings, XP, biscuits ("coins" in code), the items they own (Items keys)
-- and their unopened packs (Packs ids).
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
-- totals; ProgressOff is true while they couldn't be loaded. Daily holds today's tasks (DailyTasks.write).
-- The attributes of the folder "Owned" in the player are the items they own (Items.owns);
-- those of "Packs" are how many unopened packs they have. Streak is the daily reward's
-- (DailyReward.write). The folder "Stats" holds their totals and match ratings (Stats.read), the
-- StringValue "Settings" their settings (SettingsList.read).
--
-- In Studio nothing real is read or written: a stand-in store lasts as long as the playtest.
-- The workspace attribute DevSaveFail makes it fail: "Before" or "After" the write.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Config)
local DailyReward = require(ReplicatedStorage.DailyReward)
local DailyTasks = require(ReplicatedStorage.DailyTasks)
local Items = require(ReplicatedStorage.Items)
local Levels = require(ReplicatedStorage.Levels)
local Packs = require(ReplicatedStorage.Packs)
local Shop = require(ReplicatedStorage.Shop)
local Stats = require(ReplicatedStorage.Stats)

local PlayerProfile = {}

-- A day's tasks (DailyTasks ids) and how far each is.
type Daily = { day: number, tasks: { { id: string, n: number } } }

export type Profile = {
	version: number,
	jersey: { name: string?, number: string? },
	stick: string?,
	handleTape: string?,
	bladeTape: string?,
	card: string?,
	face: string?,
	skin: string?, -- a SkinTone
	goal: string?,
	settings: string?, -- SettingsList.write
	tutorial: string?, -- "skipped", "started" or "done"; nil = never asked
	xp: number,
	coins: number,
	saves: { string }, -- ids of the last batches written
	daily: Daily?,
	owned: { [string]: number }, -- item key -> when they got it (Unix time)
	packs: { [string]: number }, -- unopened, by Packs id
	packLevel: number, -- packs were given up to this level
	streak: DailyReward.Streak?, -- the daily reward; nil = never claimed
	stats: { [string]: number }, -- Stats.Totals
	ratings: { number }, -- of the last matches, the newest last
	codes: { [string]: number }, -- secret codes they used -> when
	receipts: { string }, -- ids of Robux purchases they were given
}

-- What a secret code gives.
export type Reward = { biscuits: number?, pack: string?, item: string? }

-- Changes not written yet. set: "name", "number", "tutorial", "settings" or a LOOK field to its new value.
-- daily: by day, that day's task ids and what was added to each. items: keys of items they got.
-- packs: Packs ids of packs they were given (level packs come from the XP). acts: packs they
-- bought (how many, and the price in all) and opened (with what was inside), in the order they did it: a
-- pack's biscuits can pay for the next one. codes, receipts: see Profile. claims: days they claimed the daily reward. stats: added to the
-- totals. ratings: of matches just finished.
type DailyAdd = { ids: { string }, add: { [string]: number } }
type Batch = {
	id: string,
	set: { [string]: string },
	xp: number,
	coins: number,
	daily: { [number]: DailyAdd },
	items: { string },
	packs: { string },
	acts: { { pack: string, count: number?, price: number?, roll: Packs.Roll? } },
	codes: { { code: string, reward: Reward } },
	receipts: { { id: string, sold: Shop.Sold } },
	claims: { number },
	stats: { [string]: number },
	ratings: { number },
}
type Entry = {
	data: Profile,
	loaded: boolean,
	pending: Batch,
	dirty: boolean, -- pending holds something
	batch: Batch?, -- being written, or to be tried again
	saving: boolean,
	leaving: boolean,
}

local LOOK = { stick = true, handleTape = true, bladeTape = true, card = true, face = true, skin = true, goal = true }

local STORE = "PlayerProfiles"
local VERSION = 1
local RETRIES = 3
local SAVES_KEPT = 10
local RECEIPTS_KEPT = 200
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
	return { id = HttpService:GenerateGUID(false), set = {}, xp = 0, coins = 0, daily = {}, items = {}, packs = {}, acts = {}, codes = {}, receipts = {}, claims = {}, stats = {}, ratings = {} }
end

-- The packs for levels they reached and didn't get one for yet.
local function levelPacks(p: Profile)
	local level = Levels.fromXp(p.xp)
	for reached = p.packLevel + 1, level do
		local id = Packs.forLevel(reached)
		p.packs[id] = (p.packs[id] or 0) + 1
	end
	p.packLevel = math.max(p.packLevel, level)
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
	p.tutorial = text(p.tutorial)
	p.settings = text(p.settings)
	for field in LOOK do
		p[field] = text(p[field])
	end
	p.xp, p.coins = count(p.xp), count(p.coins)
	if typeof(p.saves) ~= "table" then
		p.saves = {}
	end
	if typeof(p.daily) ~= "table" or typeof(p.daily.day) ~= "number" or typeof(p.daily.tasks) ~= "table" then
		p.daily = nil
	end
	if typeof(p.owned) ~= "table" then
		p.owned = {}
	end
	if typeof(p.packs) ~= "table" then
		p.packs = {}
	end
	if typeof(p.codes) ~= "table" then
		p.codes = {}
	end
	if typeof(p.receipts) ~= "table" then
		p.receipts = {}
	end
	p.packLevel = math.max(1, count(p.packLevel))
	local s = p.streak
	if typeof(s) ~= "table" or typeof(s.day) ~= "number" or count(s.count) < 1 then
		p.streak = nil
	else
		s.count, s.missed = count(s.count), s.missed == true
	end
	if typeof(p.stats) ~= "table" then
		p.stats = {}
	end
	for _, name in Stats.Totals do
		p.stats[name] = count(p.stats[name])
	end
	local ratings = {}
	for _, v in if typeof(p.ratings) == "table" then p.ratings else {} do
		if typeof(v) == "number" and v >= 1 and v <= 10 then
			table.insert(ratings, v)
		end
	end
	p.ratings = ratings
	levelPacks(p)
	return p
end

-- Adds to a day's tasks. Returns the XP they paid and the ids that just got done. A day older than the
-- stored one is over; a newer one starts fresh.
local function applyDaily(p: Profile, day: number, change: DailyAdd): (number, { string })
	local daily = p.daily
	if daily and daily.day > day then
		return 0, {}
	end
	if not daily or daily.day < day then
		local tasks = {}
		for _, id in change.ids do
			table.insert(tasks, { id = id, n = 0 })
		end
		daily = { day = day, tasks = tasks }
		p.daily = daily
	end
	local xp, finished, open = 0, {}, 0
	for _, item in (daily :: Daily).tasks do
		local t = DailyTasks.get(item.id)
		if t and item.n < t.need then
			item.n = math.min(t.need, item.n + (change.add[item.id] or 0))
			if item.n >= t.need then
				xp += DailyTasks.xp(t)
				table.insert(finished, item.id)
			else
				open += 1
			end
		end
	end
	if #finished > 0 and open == 0 then
		xp += Config.Progress.AllTasksXp
	end
	return xp, finished
end

-- Adds an item; one they have already (maybe from another server) pays biscuits instead.
local function gain(p: Profile, item: string)
	if p.owned[item] then
		local known = Items.find(item)
		p.coins += if known then Items.Rarity[known.rarity].duplicate else 0
	else
		p.owned[item] = os.time()
	end
end

-- XP, with the biscuits and packs of the levels it reaches.
local function addXp(p: Profile, xp: number)
	p.coins += Levels.coinsBetween(p.xp, p.xp + xp)
	p.xp += xp
	levelPacks(p)
end

-- Makes a batch's changes. The biscuits for new levels are worked out here, from the XP that's
-- really stored, so a level never pays twice. The same goes for daily tasks: returns the XP they
-- paid and the ids that just got done.
local function apply(p: Profile, b: Batch): (number, { string })
	local xp = b.xp
	local taskXp, finished = 0, {}
	local days = {}
	for day in b.daily do
		table.insert(days, day)
	end
	table.sort(days)
	for _, day in days do
		local more, ids = applyDaily(p, day, b.daily[day])
		taskXp += more
		table.move(ids, 1, #ids, #finished + 1, finished)
	end
	xp += taskXp
	for field, value in b.set do
		if field == "name" then
			p.jersey.name = value
		elseif field == "number" then
			p.jersey.number = value
		elseif LOOK[field] then
			(p :: any)[field] = value
		elseif field == "settings" then
			p.settings = value
		elseif field == "tutorial" and p.tutorial ~= "done" then
			p.tutorial = value
			if value == "done" then
				xp += Config.Progress.TutorialXp
			end
		end
	end
	for _, item in b.items do
		gain(p, item)
	end
	p.coins += b.coins
	addXp(p, xp)
	for _, day in b.claims do
		local streak = DailyReward.next(p.streak, day)
		if streak then -- else another server claimed that day first
			local reward = DailyReward.reward(streak.count)
			p.streak = streak
			p.coins += reward.coins
			p.packs[reward.pack] = (p.packs[reward.pack] or 0) + 1
		end
	end
	for _, id in b.packs do
		p.packs[id] = (p.packs[id] or 0) + 1
	end
	for _, c in b.codes do
		if not p.codes[c.code] then -- else they used it on another server first
			p.codes[c.code] = os.time()
			p.coins += c.reward.biscuits or 0
			if c.reward.pack then
				p.packs[c.reward.pack] = (p.packs[c.reward.pack] or 0) + 1
			end
			if c.reward.item then
				gain(p, c.reward.item)
			end
		end
	end
	for _, r in b.receipts do
		if not table.find(p.receipts, r.id) then
			table.insert(p.receipts, r.id)
			while #p.receipts > RECEIPTS_KEPT do
				table.remove(p.receipts, 1)
			end
			local sold = r.sold
			if sold.item and p.owned[sold.item] then
				p.coins += sold.instead or 0
			elseif sold.item then
				gain(p, sold.item)
			end
			p.coins += sold.biscuits or 0
			if sold.pack then
				p.packs[sold.pack] = (p.packs[sold.pack] or 0) + (sold.count or 1)
			end
		end
	end
	for _, act in b.acts do
		local have = p.packs[act.pack] or 0
		local price, roll = act.price, act.roll
		if price and p.coins >= price then -- else another server spent them first
			p.coins -= price
			p.packs[act.pack] = have + (act.count or 1)
		elseif roll and have > 0 then -- else another server opened it first
			p.packs[act.pack] = if have > 1 then have - 1 else nil
			p.coins += roll.biscuits or 0
			addXp(p, roll.xp or 0)
			if roll.item then
				gain(p, roll.item)
			end
		end
	end
	for name, n in b.stats do
		p.stats[name] = (p.stats[name] or 0) + n
	end
	for _, rating in b.ratings do
		table.insert(p.ratings, rating)
	end
	while #p.ratings > Config.Rating.Kept do
		table.remove(p.ratings, 1)
	end
	return taskXp, finished
end

-- Today's tasks with their progress.
local function today(player: Player, p: Profile): { { id: string, n: number } }
	local day = DailyTasks.day()
	if p.daily and p.daily.day >= day then
		return p.daily.tasks
	end
	local tasks = {}
	for _, id in DailyTasks.pick(player.UserId, day) do
		table.insert(tasks, { id = id, n = 0 })
	end
	return tasks
end

local function folder(player: Player, name: string): Instance
	local found = player:FindFirstChild(name)
	if not found then
		local new = Instance.new("Folder")
		new.Name = name
		new.Parent = player
		return new
	end
	return found
end

local function publish(player: Player)
	local entry = entries[player]
	if entry and player.Parent then
		local owned, packs = folder(player, "Owned"), folder(player, "Packs")
		for item, when in entry.data.owned do
			owned:SetAttribute(item, when)
		end
		for _, pack in Packs.List do
			packs:SetAttribute(pack.id, entry.data.packs[pack.id])
		end
		local stats = folder(player, "Stats")
		for _, name in Stats.Totals do
			stats:SetAttribute(name, entry.data.stats[name])
		end
		local ratings = entry.data.ratings
		for i = 1, #ratings do
			stats:SetAttribute("R" .. i, ratings[#ratings + 1 - i])
		end
		local settings = player:FindFirstChild("Settings") :: StringValue?
		if not settings then
			local new = Instance.new("StringValue") -- an attribute can't hold more than 50 characters here
			new.Name = "Settings"
			settings = new
		end
		(settings :: StringValue).Value = entry.data.settings or "";
		(settings :: StringValue).Parent = player
		player:SetAttribute("XP", entry.data.xp)
		player:SetAttribute("Coins", entry.data.coins)
		player:SetAttribute("Daily", DailyTasks.write(today(player, entry.data)))
		player:SetAttribute("Streak", DailyReward.write(entry.data.streak))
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

local function change(player: Player, b: Batch): (number, { string })
	local entry = entries[player]
	if not entry then
		return 0, {}
	end
	local taskXp, finished = apply(entry.data, b)
	for field, value in b.set do
		entry.pending.set[field] = value
	end
	entry.pending.xp += b.xp
	entry.pending.coins += b.coins
	table.move(b.items, 1, #b.items, #entry.pending.items + 1, entry.pending.items)
	table.move(b.packs, 1, #b.packs, #entry.pending.packs + 1, entry.pending.packs)
	table.move(b.acts, 1, #b.acts, #entry.pending.acts + 1, entry.pending.acts)
	table.move(b.codes, 1, #b.codes, #entry.pending.codes + 1, entry.pending.codes)
	table.move(b.receipts, 1, #b.receipts, #entry.pending.receipts + 1, entry.pending.receipts)
	table.move(b.claims, 1, #b.claims, #entry.pending.claims + 1, entry.pending.claims)
	table.move(b.ratings, 1, #b.ratings, #entry.pending.ratings + 1, entry.pending.ratings)
	for name, n in b.stats do
		entry.pending.stats[name] = (entry.pending.stats[name] or 0) + n
	end
	for day, more in b.daily do
		local have = entry.pending.daily[day]
		if have then
			for id, n in more.add do
				have.add[id] = (have.add[id] or 0) + n
			end
		else
			entry.pending.daily[day] = more
		end
	end
	entry.dirty = true
	publish(player)
	return taskXp, finished
end

-- They did something daily tasks count (a DailyTasks kind), `n` times. Returns the XP that paid
-- and the ids of the tasks it finished. Written by the next save().
function PlayerProfile.progress(player: Player, kind: string, n: number): (number, { string })
	local entry = entries[player]
	if not entry then
		return 0, {}
	end
	local ids, add, any = {}, {}, false
	for _, item in today(player, entry.data) do
		table.insert(ids, item.id)
		local t = DailyTasks.get(item.id)
		if t and t.kind == kind and item.n < t.need then
			add[item.id] = n
			any = true
		end
	end
	if not any then
		return 0, {}
	end
	local b = newBatch()
	local day = DailyTasks.day()
	b.daily[if entry.data.daily then math.max(day, entry.data.daily.day) else day] = { ids = ids, add = add }
	return change(player, b)
end

-- field: "name", "number" (the jersey's), "tutorial", "settings" or a LOOK field. Written by the next save().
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

-- Adds to their totals (Stats.Totals), with a finished match's rating if there is one. Written by the
-- next save().
function PlayerProfile.count(player: Player, counts: { [string]: number }, rating: number?)
	local b = newBatch()
	b.stats = counts
	if rating then
		b.ratings = { rating }
	end
	change(player, b)
end

-- They got an item (an Items key). Returns whether it's new; a duplicate pays biscuits. Written by
-- the next save().
function PlayerProfile.give(player: Player, item: string): boolean
	local entry = entries[player]
	assert(Items.find(item), "no such item: " .. item)
	local new = entry ~= nil and entry.data.owned[item] == nil
	local b = newBatch()
	b.items = { item }
	change(player, b)
	return new
end

-- Gives them an unopened pack. Written by the next save().
function PlayerProfile.givePack(player: Player, pack: string)
	assert(Packs.find(pack), "no such pack: " .. pack)
	local b = newBatch()
	b.packs = { pack }
	change(player, b)
end

-- Sells them packs of one kind for `price` biscuits in all. Returns whether they had enough. Written by the next save().
function PlayerProfile.buy(player: Player, pack: string, count: number, price: number): boolean
	local entry = entries[player]
	assert(Packs.find(pack) and price > 0, "can't sell " .. pack)
	if not entry or entry.data.coins < price then
		return false
	end
	local b = newBatch()
	b.acts = { { pack = pack, count = count, price = price } }
	change(player, b)
	return true
end

-- Uses a secret code. Returns false if they used it before. Written by the next save().
function PlayerProfile.redeem(player: Player, code: string, reward: Reward): boolean
	local entry = entries[player]
	if not entry or entry.data.codes[code] then
		return false
	end
	local b = newBatch()
	b.codes = { { code = code, reward = reward } }
	change(player, b)
	return true
end

-- Gives what they bought with Robux and saves.
-- Yields. Returns whether it's saved: only then may the receipt be confirmed. The same receipt never
-- gives anything twice.
function PlayerProfile.receipt(player: Player, id: string, sold: Shop.Sold): boolean
	local entry = entries[player]
	if not entry or entry.leaving then
		return false
	end
	if not table.find(entry.data.receipts, id) then
		local b = newBatch()
		b.receipts = { { id = id, sold = sold } }
		change(player, b)
	end
	return PlayerProfile.save(player)
end

-- Claims today's daily reward: its pack and biscuits. nil if it's claimed already. Written by the
-- next save().
function PlayerProfile.claim(player: Player): DailyReward.Reward?
	local entry = entries[player]
	local day = DailyTasks.day()
	local streak = if entry then DailyReward.next(entry.data.streak, day) else nil
	if not streak then
		return nil
	end
	local b = newBatch()
	b.claims = { day }
	change(player, b)
	return DailyReward.reward(streak.count)
end

-- Opens one of their packs: rolls it and gives what's inside. nil if they have none. For a
-- duplicate, `new` is false and `biscuits` what it paid. `level` is the one its XP reached, if
-- that's new. Written by the next save().
local random = Random.new()
function PlayerProfile.open(player: Player, pack: string): { item: string?, new: boolean?, biscuits: number?, xp: number?, level: number? }?
	local entry = entries[player]
	if not entry or (entry.data.packs[pack] or 0) < 1 then
		return nil
	end
	local roll = Packs.roll(pack, random)
	if RunService:IsStudio() then
		local want = workspace:GetAttribute("DevPackRoll") -- an Items key, "biscuits" or "xp"
		if Items.find(want) then
			roll = { item = want }
		elseif want == "biscuits" then
			roll = { biscuits = 60 }
		elseif want == "xp" then
			roll = { xp = 100 }
		end
	end
	local new, biscuits = nil :: boolean?, roll.biscuits
	if roll.item then
		new = entry.data.owned[roll.item] == nil
		if not new then
			local item = Items.find(roll.item) :: Items.Item
			biscuits = Items.Rarity[item.rarity].duplicate
		end
	end
	local b = newBatch()
	b.acts = { { pack = pack, roll = roll } }
	local before = (Levels.fromXp(entry.data.xp))
	change(player, b)
	local level = (Levels.fromXp(entry.data.xp))
	return { item = roll.item, new = new, biscuits = biscuits, xp = roll.xp, level = if level > before then level else nil }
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
	task.wait() -- other scripts' last changes (SettingsServer)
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
			publish(player) -- a new day brings new tasks
			if (entry.dirty or entry.batch) and not entry.leaving then
				task.spawn(PlayerProfile.save, player)
			end
		end
	end
end)

return PlayerProfile
