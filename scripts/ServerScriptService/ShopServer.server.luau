--!strict
-- ShopServer: selling packs and featured items, and secret codes (docs/SHOP_PLAN.md).
--   * ReplicatedStorage.BuyPack(pack id, 1 or 5) returns { ok, message? }. The price is read here.
--   * ReplicatedStorage.BuyForRobux(product id) returns { ok, message? } and opens Roblox's purchase
--     window, unless they have the item or may not buy random items for Robux (Shop): the player
--     attribute PaidRandom is true if they may.
--   * Robux purchases arrive as receipts from Roblox, which repeats one until we say it's granted.
--     We only say so once what they bought and the receipt's id are saved together.
--   * ReplicatedStorage.RedeemCode(text) returns { ok, message }. Codes live in ConfigService, so
--     they never reach a client and can change without publishing: the key "Codes" (JSON) holds
--     { "LETSGO": { "biscuits": 200, "pack": "Regular", "item": "stick_icicle", "ends": "2027-01-31" } }
--     Any of the four can be left out. In capitals, without spaces. "ends" is the last day, in UTC.

local ConfigService = game:GetService("ConfigService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Items = require(ReplicatedStorage.Items)
local Packs = require(ReplicatedStorage.Packs)
local PlayerProfile = require(script.Parent.PlayerProfile)
local Shop = require(ReplicatedStorage.Shop)

local LOAD_WAIT = 20 -- s a receipt waits for the player's save to load
local TRIES, PAUSE = 5, 30 -- wrong codes in a row, then a wait in s
local LONGEST = 30 -- letters in a code

local function remote(name: string, answer: (Player, any, any) -> { [string]: any })
	local r = Instance.new("RemoteFunction")
	r.Name = name
	r.OnServerInvoke = answer
	r.Parent = ReplicatedStorage
end
local OFFLINE = "Your progress couldn't be loaded. Try again later."

-- ---------------------------------------------------------------- packs
remote("BuyPack", function(player, id, count)
	local price = Shop.price(id, count)
	if not price then
		return { ok = false, message = "That isn't for sale." }
	elseif not PlayerProfile.isLoaded(player) then
		return { ok = false, message = OFFLINE }
	elseif not PlayerProfile.buy(player, id, count, price) then
		return { ok = false, message = "You don't have enough biscuits." }
	end
	task.spawn(PlayerProfile.save, player)
	return { ok = true }
end)

-- ---------------------------------------------------------------- Robux
local function readPolicy(player: Player)
	for attempt = 1, 4 do
		local ok, info = pcall(function()
			return PolicyService:GetPolicyInfoForPlayerAsync(player)
		end)
		if ok then
			player:SetAttribute("PaidRandom", info.ArePaidRandomItemsRestricted == false)
			return
		end
		warn("[ShopServer] no policy for", player.UserId, ":", info)
		task.wait(5 * attempt) -- until it's known they can't buy them
		if not player.Parent then
			return
		end
	end
end
Players.PlayerAdded:Connect(readPolicy)
for _, player in Players:GetPlayers() do
	task.spawn(readPolicy, player)
end

remote("BuyForRobux", function(player, product)
	local sold = Shop.find(product)
	if not sold then
		return { ok = false, message = "That isn't for sale." }
	elseif not PlayerProfile.isLoaded(player) then
		return { ok = false, message = OFFLINE }
	elseif sold.item then
		local item = Items.find(sold.item) :: Items.Item
		if Items.owns(player, item.kind, item.id) then
			return { ok = false, message = "You have that already." }
		end
	elseif player:GetAttribute("PaidRandom") ~= true then
		return { ok = false, message = "That isn't available in your region." }
	end
	MarketplaceService:PromptProductPurchase(player, product)
	return { ok = true }
end)

local function receipt(info: { [string]: any }): Enum.ProductPurchaseDecision
	local later = Enum.ProductPurchaseDecision.NotProcessedYet
	local sold = Shop.find(info.ProductId)
	if not sold then
		warn("[ShopServer] a receipt for an unknown product:", info.ProductId)
		return later
	end
	local start = os.clock()
	local player = Players:GetPlayerByUserId(info.PlayerId)
	while player and player.Parent and not PlayerProfile.isLoaded(player) and os.clock() - start < LOAD_WAIT do
		task.wait(0.5)
	end
	if not player or not player.Parent or not PlayerProfile.isLoaded(player) then
		return later -- it comes again when they join
	end
	local saved = PlayerProfile.receipt(player, tostring(info.PurchaseId), sold)
	return if saved then Enum.ProductPurchaseDecision.PurchaseGranted else later
end
MarketplaceService.ProcessReceipt = receipt

-- ---------------------------------------------------------------- codes
local codes: { [string]: any } = {}
if RunService:IsStudio() then
	codes = {
		TESTBISCUITS = { biscuits = 1000 },
		TESTPACK = { pack = "Gold", biscuits = 50 },
		TESTITEM = { item = "face_none" }, -- wrong on purpose: no such item
		TESTSTICK = { item = "stick_icicle" },
		TESTOLD = { biscuits = 10, ends = "2026-01-01" },
	}
end
local fixed = table.clone(codes)
local function readCodes(value: any)
	codes = table.clone(fixed)
	for code, reward in if typeof(value) == "table" then value else {} do
		if typeof(code) == "string" and typeof(reward) == "table" then
			codes[code:upper():gsub("%s", "")] = reward
		end
	end
end
task.spawn(function()
	local ok, snapshot = pcall(function()
		return ConfigService:GetConfigAsync()
	end)
	if not ok then
		warn("[ShopServer] no codes:", snapshot)
		return
	end
	readCodes(snapshot:GetValue("Codes"))
	snapshot.UpdateAvailable:Connect(function()
		snapshot:Refresh()
		readCodes(snapshot:GetValue("Codes"))
	end)
end)

local wrong: { [Player]: { count: number, untilTime: number } } = {}
Players.PlayerRemoving:Connect(function(player)
	wrong[player] = nil
end)

-- The reward as PlayerProfile takes it, and in words. nil if there's nothing (valid) in it.
local function rewardOf(raw: any): (PlayerProfile.Reward?, string)
	local words = {}
	local reward: PlayerProfile.Reward = {}
	if typeof(raw.biscuits) == "number" and raw.biscuits >= 1 then
		reward.biscuits = math.floor(raw.biscuits)
		table.insert(words, reward.biscuits .. " biscuits")
	end
	local pack = Packs.find(raw.pack)
	if pack then
		reward.pack = pack.id
		table.insert(words, pack.displayName)
	end
	local item = if typeof(raw.item) == "string" then Items.find(raw.item) else nil
	if item then
		reward.item = item.key
		table.insert(words, item.displayName)
	end
	return if #words > 0 then reward else nil, table.concat(words, " + ")
end

local function over(ends: any): boolean
	if typeof(ends) ~= "string" then
		return false
	end
	local ok, last = pcall(DateTime.fromIsoDate, ends .. "T23:59:59Z")
	return not ok or not last or os.time() > last.UnixTimestamp
end

remote("RedeemCode", function(player, text)
	if typeof(text) ~= "string" or #text > LONGEST * 2 then
		return { ok = false, message = "That code doesn't work." }
	elseif not PlayerProfile.isLoaded(player) then
		return { ok = false, message = OFFLINE }
	end
	local tries = wrong[player] or { count = 0, untilTime = 0 }
	wrong[player] = tries
	if os.clock() < tries.untilTime then
		return { ok = false, message = string.format("Too many tries. Wait %d seconds.", math.ceil(tries.untilTime - os.clock())) }
	end
	local code = text:upper():gsub("%s", "")
	if code == "" then
		return { ok = false, message = "Type a code first." }
	end
	local raw = if #code <= LONGEST then codes[code] else nil
	local reward, words = nil :: PlayerProfile.Reward?, ""
	if raw then
		reward, words = rewardOf(raw)
		if not reward then
			warn("[ShopServer] the code " .. code .. " has no valid reward")
		end
	end
	if not reward then
		tries.count += 1
		if tries.count >= TRIES then
			tries.count, tries.untilTime = 0, os.clock() + PAUSE
		end
		return { ok = false, message = "That code doesn't work." }
	end
	tries.count = 0
	if over(raw.ends) then
		return { ok = false, message = "That code is over." }
	elseif not PlayerProfile.redeem(player, code, reward) then
		return { ok = false, message = "You used that code already." }
	end
	task.spawn(PlayerProfile.save, player)
	return { ok = true, message = "You got " .. words .. "!" }
end)

-- Studio tests: a receipt as Roblox would send it.
if RunService:IsStudio() then
	local test = Instance.new("BindableFunction")
	test.Name = "TestReceipt"
	test.OnInvoke = receipt
	test.Parent = ServerStorage
end
