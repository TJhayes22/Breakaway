--!strict
-- JerseyService: each skater's jersey name and number (docs/CHARACTER_PLAN.md §16, §18).
--
-- The server decides what's on every jersey and puts it on the skater model as the
-- JerseyName and JerseyNumber attributes; SkaterLooks draws them on every screen. The Player has
-- the same two, for the Customize screen in the lobby.
--   * Players start with their username (in capitals) and a number from their user id, or
--     what they saved (PlayerProfile). A saved name is filtered again on every join.
--   * ReplicatedStorage.SaveLook(name, number, look), from the Customize screen, changes it
--     (no name and number, from a pack: only the look). The
--     look is a cosmetic id for each LOOK field, kept as player attributes (PlayerSetup puts them
--     on the skater). They must own it (Items); what they don't own isn't worn. Names are checked against JerseyRules,
--     one name change per JerseyRules.ChangeCooldown seconds, filtered with TextService
--     (FilterStringAsync -> GetNonChatStringForBroadcastAsync). If filtering fails, the
--     change is refused (a saved name that fails to filter on join shows blank).
--   * Bots get their model name in capitals (our own text, no filter needed).
--   * AI goalies (§21) get a made-up surname from GOALIE_NAMES and a classic goalie number,
--     picked when the goalie is created (MatchServer builds them for each match), the two
--     goalies never the same.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local CardCosmetics = require(ReplicatedStorage.CardCosmetics)
local FaceCosmetics = require(ReplicatedStorage.FaceCosmetics)
local GoalCosmetics = require(ReplicatedStorage.GoalCosmetics)
local Items = require(ReplicatedStorage.Items)
local JerseyRules = require(ReplicatedStorage.JerseyRules)
local SkinTone = require(ReplicatedStorage.SkinTone)
local StickCosmetics = require(ReplicatedStorage.StickCosmetics)
local TapeCosmetics = require(ReplicatedStorage.TapeCosmetics)
local PlayerProfile = require(script.Parent.PlayerProfile)

local skaterFolder = workspace:WaitForChild("Skaters")

-- What else you can pick: the PlayerProfile field, its attribute, its kind of item, and where its ids
-- come from.
local LOOK: { { field: string, kind: string, attribute: string, get: (any) -> { id: string } } } = {
	{ field = "stick", kind = "stick", attribute = "StickSkin", get = StickCosmetics.get :: any },
	{ field = "handleTape", kind = "tape", attribute = "HandleTape", get = TapeCosmetics.get :: any },
	{ field = "bladeTape", kind = "tape", attribute = "BladeTape", get = TapeCosmetics.get :: any },
	{ field = "card", kind = "card", attribute = "Card", get = CardCosmetics.get :: any },
	{ field = "face", kind = "face", attribute = "Face", get = FaceCosmetics.get :: any },
	{ field = "skin", kind = "skin", attribute = "Skin", get = SkinTone.get :: any }, -- any color, free
	{ field = "goal", kind = "goal", attribute = "GoalEffect", get = GoalCosmetics.get :: any },
}

type Jersey = { name: string, number: string }
local jerseys: { [Player]: Jersey } = {}
local lastNameChange: { [Player]: number } = {}

-- The text everyone may see, or nil if filtering failed. Yields.
local function filter(text: string, player: Player): string?
	if text == "" then
		return ""
	end
	local ok, result = pcall(function()
		local r = TextService:FilterStringAsync(text, player.UserId, Enum.TextFilterContext.PublicChat)
		return r:GetNonChatStringForBroadcastAsync()
	end)
	if not ok then
		warn("[JerseyService] filter failed:", result)
		return nil
	end
	return JerseyRules.normalizeName(result)
end

local function apply(model: Instance, jersey: Jersey)
	model:SetAttribute("JerseyName", jersey.name)
	model:SetAttribute("JerseyNumber", jersey.number)
end

local function skaterOf(player: Player): Model?
	for _, m in skaterFolder:GetChildren() do
		if m:IsA("Model") and m:GetAttribute("UserId") == player.UserId then
			return m
		end
	end
	return nil
end

local function botJersey(model: Model): Jersey
	local name = string.upper(model.Name):gsub("[^A-Z0-9 %-%.']", "")
	local h = 0
	for i = 1, #model.Name do
		h = (h * 31 + string.byte(model.Name, i)) % 9973
	end
	return { name = string.sub(name, 1, JerseyRules.MaxNameLength), number = tostring(1 + h % 98) }
end

-- Invented surnames for the AI goalies (our own text, no filter needed).
local GOALIE_NAMES = {
	"ARVELIN", "BECKSTRAND", "CALDERWOOD", "DUNMORE", "ELLSWORTH", "FAIRHOLM", "GRANVIK",
	"HALVORSEN", "IVERSHOLT", "KORVALD", "LARCHMONT", "MOREAU", "NORDAHL", "OSTRANDER",
	"PELLETON", "QUILLAN", "ROSSWELL", "STRANDVIK", "THORNBURY", "VANDERLOO", "WESTHOLM",
	"YARDLEY",
}
local GOALIE_NUMBERS = { "1", "30", "31", "35" }
local goalieRandom = Random.new()

local function goalieJersey(model: Model): Jersey
	-- Not the other goalie's name or number.
	local taken: { [string]: boolean } = {}
	for _, m in skaterFolder:GetChildren() do
		if m ~= model and m:GetAttribute("Goalie") == true then
			for _, key in { "JerseyName", "JerseyNumber" } do
				local v = m:GetAttribute(key)
				if typeof(v) == "string" then
					taken[v] = true
				end
			end
		end
	end
	local function pick(list: { string }): string
		local choice
		repeat
			choice = list[goalieRandom:NextInteger(1, #list)]
		until not taken[choice]
		return choice
	end
	return { name = pick(GOALIE_NAMES), number = pick(GOALIE_NUMBERS) }
end

local function onSkater(model: Instance)
	if not model:IsA("Model") then
		return
	end
	if model:GetAttribute("Goalie") == true then
		apply(model, goalieJersey(model))
		return
	end
	if model:GetAttribute("Bot") == true then
		apply(model, botJersey(model))
		return
	end
	local userId = model:GetAttribute("UserId")
	local player = if typeof(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
	local jersey = player and jerseys[player]
	if jersey then
		apply(model, jersey)
	end
end

local function onPlayer(player: Player)
	local profile = PlayerProfile.load(player)
	if not player.Parent then
		return
	end
	local number = JerseyRules.defaultNumber(player.UserId)
	if profile.jersey.number then
		local ok, n = JerseyRules.checkNumber(profile.jersey.number)
		if ok then
			number = n
		end
	end
	local name = JerseyRules.defaultName(player.Name)
	local saved = profile.jersey.name
	if saved and JerseyRules.checkName(saved) then
		name = filter(saved, player) or "" -- saved text is refiltered on every join
	end
	for i = #LOOK, 1, -1 do -- the stick last: PlayerSetup waits for it
		local item = LOOK[i]
		local id = item.get((profile :: any)[item.field]).id
		player:SetAttribute(item.attribute, if Items.owns(player, item.kind, id) then id else item.get(nil).id)
	end
	jerseys[player] = { name = name, number = number }
	apply(player, jerseys[player])
	local model = skaterOf(player)
	if model then
		apply(model, jerseys[player])
	end
end

-- Returns { ok, message, name?, number?, wait? } for the Customize screen.
local function saveLook(player: Player, rawName: any, rawNumber: any, look: any): { [string]: any }
	local jersey = jerseys[player]
	if not jersey then
		return { ok = false, message = "Still loading, try again in a moment." }
	end
	local profile = PlayerProfile.get(player)
	local savedName = profile and profile.jersey.name or JerseyRules.defaultName(player.Name)
	if rawName == nil and rawNumber == nil then
		rawName, rawNumber = savedName, jersey.number
	end
	if typeof(rawName) ~= "string" or typeof(rawNumber) ~= "string" or #rawName > 64 or #rawNumber > 8 or typeof(look) ~= "table" then
		return { ok = false, message = "That didn't work." }
	end
	for _, item in LOOK do
		local cosmetic: any = item.get(look[item.field])
		if cosmetic.id ~= look[item.field] then
			return { ok = false, message = "That didn't work." }
		elseif not Items.owns(player, item.kind, cosmetic.id) then
			return { ok = false, message = if PlayerProfile.isLoaded(player) then "You don't own " .. cosmetic.displayName .. " yet." else "Your items couldn't be loaded. Try again later." }
		end
	end
	local name = JerseyRules.normalizeName(rawName)
	local okName, why = JerseyRules.checkName(name)
	if not okName then
		return { ok = false, message = why }
	end
	local okNumber, number = JerseyRules.checkNumber(rawNumber)
	if not okNumber then
		return { ok = false, message = "Numbers 0-99 or 00." }
	end

	local shown = jersey.name
	if name ~= savedName then
		local since = os.clock() - (lastNameChange[player] or -math.huge)
		if since < JerseyRules.ChangeCooldown then
			local wait = math.ceil(JerseyRules.ChangeCooldown - since)
			return { ok = false, message = "You can change your name again in " .. wait .. " s.", wait = wait }
		end
		lastNameChange[player] = os.clock()
		local filtered = filter(name, player)
		if not filtered then
			return { ok = false, message = "Couldn't check that name right now. Try again soon." }
		end
		shown = filtered
		PlayerProfile.set(player, "name", name)
	end
	PlayerProfile.set(player, "number", number)
	for _, item in LOOK do
		-- Only what changed: if their save didn't load, what they wore stays saved.
		if player:GetAttribute(item.attribute) ~= look[item.field] then
			PlayerProfile.set(player, item.field, look[item.field])
			player:SetAttribute(item.attribute, look[item.field])
		end
	end

	jersey.name, jersey.number = shown, number
	apply(player, jersey)
	local model = skaterOf(player)
	if model then
		apply(model, jersey)
	end
	local saved = PlayerProfile.save(player)
	return {
		ok = true,
		message = if saved then "Saved." else "Changed for this session (couldn't save).",
		name = shown,
		number = number,
	}
end

local remote = Instance.new("RemoteFunction")
remote.Name = "SaveLook"
remote.OnServerInvoke = saveLook
remote.Parent = ReplicatedStorage

skaterFolder.ChildAdded:Connect(function(child)
	-- PlayerSetup/TestSpawnBot set the identity attributes before parenting.
	onSkater(child)
end)
for _, child in skaterFolder:GetChildren() do
	task.spawn(onSkater, child)
end

Players.PlayerAdded:Connect(onPlayer)
for _, p in Players:GetPlayers() do
	task.spawn(onPlayer, p)
end
Players.PlayerRemoving:Connect(function(player)
	jerseys[player] = nil
	lastNameChange[player] = nil
end)
