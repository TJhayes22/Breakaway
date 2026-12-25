--!strict
-- ShopScreen (client only; "Shop" in Screens): the shop (docs/SHOP_PLAN.md). Four tabs: packs for
-- Robux or biscuits with their exact odds, featured items for Robux, secret codes, and biscuits
-- for Robux. What random items cost in Robux is only there for players who may buy them (Shop). The server decides
-- (ShopServer); this only asks and shows.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Config)
local Items = require(ReplicatedStorage.Items)
local Packs = require(ReplicatedStorage.Packs)
local Shop = require(ReplicatedStorage.Shop)
local Kit = require(script.Parent:WaitForChild("Kit"))
local PackArt = require(script.Parent:WaitForChild("PackArt"))
local PackScreen = require(script.Parent:WaitForChild("PackScreen"))
local PreviewSkater = require(script.Parent:WaitForChild("PreviewSkater"))

local W, H = 1040, 640
local LEFT, TOP = 32, 144 -- where a tab's page starts
local PAGE_W, PAGE_H = W - 2 * LEFT, H - TOP - 28
local GAP = 14
local ROBUX = utf8.char(0xE002) -- Roblox's own sign, in all its fonts
local BACKSTAGE = Vector3.new(0, -300, 400) -- where the real sticks stand that the windows show
local SURE = 3 -- s to press again
local SETTLE = 15 -- s a stick's design may take to be drawn
local RARITIES = { "Uncommon", "Rare", "Epic", "Legendary" }
local KINDS = { face = "face", stick = "stick", tape = "tape", card = "card", goal = "goal effect" }

local player = Players.LocalPlayer
local buyPack = ReplicatedStorage:WaitForChild("BuyPack") :: RemoteFunction
local buyForRobux = ReplicatedStorage:WaitForChild("BuyForRobux") :: RemoteFunction
local redeemCode = ReplicatedStorage:WaitForChild("RedeemCode") :: RemoteFunction

local function coins(): number
	local n = player:GetAttribute("Coins")
	return if typeof(n) == "number" then n else 0
end

local refresh: () -> ()
local shown: () -> ()
local hidden: () -> ()
local gui, panel = Kit.window("Shop", "SHOP", W, H, nil, function()
	shown()
end, function()
	hidden()
end)

local function commas(n: number): string
	local s, more = tostring(math.floor(n)), 0
	repeat
		s, more = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
	until more == 0
	return s
end

local pages: { [string]: Frame } = {}
local tabs: { [string]: TextButton } = {}
local function showTab(name: string)
	for tab, page in pages do
		page.Visible = tab == name
		tabs[tab].BackgroundColor3 = if tab == name then Kit.Blue else Kit.Ice
		tabs[tab].TextColor3 = if tab == name then Kit.White else Kit.Ink
	end
end
for i, name in { "Packs", "Featured", "Codes", "Biscuits" } do
	local b = Kit.button(panel, name .. "Tab", string.upper(name), 14, LEFT + (i - 1) * 176, 84, 168, 44, Kit.Ice, { slant = 12 }, Kit.Ink)
	b.Activated:Connect(function()
		showTab(name)
	end)
	tabs[name] = b
	pages[name] = Kit.group(panel, name, LEFT, TOP, PAGE_W, PAGE_H)
end
local purse = Kit.plate(panel, "Purse", W - LEFT - 170, 84, 170, 44, Kit.Ice, { cut = 9 })
Kit.biscuit(purse, 14, 8, 28)
local purseCount = Kit.title(purse, "Count", "", 16, 52, 10, 112)

-- ---------------------------------------------------------------- a stick in a window
type Show = { view: ViewportFrame, world: WorldModel, item: Items.Item, source: Model?, copy: Model?, near: boolean }
local shows: { Show } = {}

local function showItem(parent: Instance, item: Items.Item, w: number, h: number)
	local view = Instance.new("ViewportFrame")
	view.Name = "View"
	view.Size = UDim2.fromOffset(w, h)
	view.BackgroundTransparency = 1
	view.Ambient = Color3.fromRGB(150, 155, 165)
	view.LightColor = Color3.fromRGB(255, 252, 245)
	view.LightDirection = Vector3.new(-0.4, -0.8, -0.9)
	local camera = Instance.new("Camera")
	camera.FieldOfView = 25
	local near = item.kind == "tape"
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 0, if near then 7 else 14.6), Vector3.zero)
	camera.Parent = view
	view.CurrentCamera = camera
	local world = Instance.new("WorldModel")
	world.Parent = view
	view.Parent = parent
	table.insert(shows, { view = view, world = world, item = item, near = near })
end

-- Copies the stick as StickVisuals draws it.
local function copyOf(show: Show)
	local source = show.source
	local looks = workspace:FindFirstChild("StickLooks")
	local look = source and looks and looks:FindFirstChild(source.Name)
	local shaft = source and (source:FindFirstChild("Stick") :: Model):FindFirstChild("Shaft") :: BasePart?
	if not (look and look:IsA("Model") and shaft) then
		return
	end
	local copy = look:Clone()
	copy.PrimaryPart = nil
	copy.WorldPivot = shaft.CFrame * CFrame.new(0, 0, shaft.Size.Z / 2 - Config.Stick.Reach.StickLength / 2) -- the middle; -Z is toward the butt
	if show.copy then
		copy:PivotTo(show.copy:GetPivot())
		show.copy:Destroy()
	end
	copy.Parent = show.world
	show.copy = copy
end

local steps: { (number) -> () } = {} -- the packs' shine
local drawing: RBXScriptConnection? = nil
local function pose(t: number)
	for i, show in shows do
		if show.copy then
			local lean = math.rad(if show.near then 58 else 38)
			local up = Vector3.new(math.sin(lean), math.cos(lean), 0)
			local middle = if show.near then up * -1.9 else Vector3.new(0.45, 0.4, 0) -- a tape: its handle up close
			local turn = 0.7 * math.sin(t * 0.9 + i) -- never edge-on
			show.copy:PivotTo(CFrame.lookAt(middle, middle + up, Vector3.zAxis) * CFrame.Angles(0, 0, turn))
		end
	end
	for _, step in steps do
		step(t)
	end
end

-- ---------------------------------------------------------------- for Robux
-- item: a featured one. pack: opened after buying. head, amount: a button with two lines.
type Offer = {
	product: number, robux: number, button: TextButton, price: number?,
	item: Items.Item?, pack: string?, head: TextLabel?, amount: TextLabel?,
	had: number?, -- packs of that kind before buying
}
local offers: { Offer } = {}
local function sell(offer: Offer)
	table.insert(offers, offer)
	offer.button.Activated:Connect(function()
		if not offer.price then
			return
		end
		offer.had = if offer.pack then PackScreen.count(offer.pack) else nil
		local ok, r = pcall(function()
			return buyForRobux:InvokeServer(offer.product) -- opens Roblox's window
		end)
		if not ok or not r.ok then
			warn("[ShopScreen]", if ok then r.message else r)
		end
	end)
end

local CARD = (PAGE_W - 2 * GAP) / 3
for i, sold in Shop.Featured do
	local item = Items.find(sold.item) :: Items.Item
	local color = Items.Rarity[item.rarity].color
	local card = Kit.plate(pages.Featured, "Item" .. i, (i - 1) * (CARD + GAP), 0, CARD, PAGE_H, Kit.Ice, { cut = 18 })
	showItem(card, item, CARD, PAGE_H - 130)
	Kit.plate(card, "Mark", 18, PAGE_H - 125, 12, 14, color, { slant = 4 })
	Kit.text(card, "Rarity", string.upper(item.rarity .. "  " .. KINDS[item.kind]), 16, 37, PAGE_H - 131, 240, Kit.onWhite(color))
	Kit.title(card, "Name", item.displayName, 18, 18, PAGE_H - 106, CARD - 36)
	local button = Kit.button(card, "Buy", "", 17, 18, PAGE_H - 68, CARD - 36, 50, Kit.Blue, { cut = 12 })
	sell({ product = sold.product, robux = sold.robux, button = button, item = item })
end

local BAG = (PAGE_W - 3 * GAP) / 4
local first = Shop.Biscuits[1]
for i, sold in Shop.Biscuits do
	local card = Kit.plate(pages.Biscuits, "Bag" .. i, (i - 1) * (BAG + GAP), 0, BAG, PAGE_H - 40, Kit.Ice, { cut = 18 })
	local size = 84 + i * 20
	Kit.biscuit(card, (BAG - size) / 2, 150 - size / 2, size)
	Kit.title(card, "Amount", commas(sold.amount), 26, 0, 252, BAG, nil, Kit.Middle)
	Kit.text(card, "Unit", "biscuits", 18, 0, 286, BAG, Kit.Gray, Kit.Middle)
	local more = math.floor((sold.amount / sold.robux) / (first.amount / first.robux) * 100 - 100 + 0.5)
	if more > 0 then
		local tag = Kit.plate(card, "Bonus", BAG / 2 - 66, 318, 132, 28, Kit.Blue, { slant = 8 })
		Kit.title(tag, "Text", "+" .. more .. "% MORE", 12, 0, 4, 132, Kit.White, Kit.Middle)
	end
	local button = Kit.button(card, "Buy", "", 17, 16, PAGE_H - 40 - 66, BAG - 32, 50, Kit.Blue, { cut = 12 })
	sell({ product = sold.product, robux = sold.robux, button = button })
end
Kit.text(pages.Biscuits, "Line", "Biscuits buy packs with random items. Every pack's chances are under PACKS, ODDS.", 17, 0, PAGE_H - 28, PAGE_W, Kit.Gray, Kit.Middle)

-- ---------------------------------------------------------------- a sheet over the window's contents
local sheet = Kit.plate(panel, "Sheet", LEFT - 8, 80, W - 2 * LEFT + 16, H - 104, Kit.White, { cut = 18, edge = Kit.Blue })
sheet.ZIndex = 10
sheet.Active = true
sheet.Visible = false
local onSheet = Kit.group(sheet, "Contents", 0, 0, W - 2 * LEFT + 16, H - 104)
local function clearSheet()
	onSheet:ClearAllChildren()
	sheet.Visible = false
end

-- Rounded to four places, without zeros at the end.
local function percent(n: number): string
	local text = string.format("%.4f", n):gsub("0+$", ""):gsub("%.$", "")
	return text .. "%"
end

local function showOdds(pack: Packs.Pack)
	clearSheet()
	Kit.title(onSheet, "Title", string.upper(pack.displayName) .. ": WHAT'S INSIDE", 18, 26, 20, 700)
	Kit.text(onSheet, "Line", "One item. If you have it already, you get biscuits instead.", 17, 26, 50, 700, Kit.Gray)
	local y = 86
	for i = #RARITIES, 1, -1 do
		local rarity = RARITIES[i]
		local chance = pack.odds[rarity]
		if chance then
			local names = {}
			for _, item in Items.List do
				if item.rarity == rarity then
					table.insert(names, item.displayName .. " (" .. KINDS[item.kind] .. ")")
				end
			end
			local look = Items.Rarity[rarity]
			Kit.plate(onSheet, "Mark", 26, y + 6, 13, 16, look.color, { slant = 4 })
			Kit.title(onSheet, rarity, string.upper(rarity) .. "  " .. percent(chance), 15, 48, y + 2, 400, Kit.onWhite(look.color))
			Kit.text(onSheet, "Each", "each item " .. percent(chance / #names), 17, 656, y, 304, Kit.Gray, Kit.Right)
			local list = Kit.text(onSheet, "Items", table.concat(names, ",  "), 17, 48, y + 27, 912)
			local lines = math.ceil(#list.Text / 135)
			list.TextWrapped = true
			list.TextTruncate = Enum.TextTruncate.None
			list.TextYAlignment = Enum.TextYAlignment.Top
			list.Size = UDim2.fromOffset(912, lines * 20 + 6)
			y += 48 + lines * 20
		end
	end
	Kit.text(onSheet, "Rounded", "Rounded to four decimals, so the chances may not add up to exactly 100%.", 15, 26, H - 104 - 38, 640, Kit.Gray)
	Kit.button(onSheet, "Back", "BACK", 15, 796, H - 104 - 62, 164, 46, Kit.Blue, { cut = 11 }).Activated:Connect(clearSheet)
	sheet.Visible = true
end

-- ---------------------------------------------------------------- packs, for biscuits
type Sale = { name: string, home: UDim2, alone: UDim2, price: number, button: TextButton, head: TextLabel, amount: TextLabel, coin: Frame, sure: number, said: string?, saidAt: number }
local sales: { Sale } = {}
local buying = false
local ROW, BUY_W = (PAGE_H - GAP) / 2, 152
for i, sold in Shop.Packs do
	local pack = Packs.find(sold.id) :: Packs.Pack
	local row = Kit.plate(pages.Packs, pack.id, 0, (i - 1) * (ROW + GAP), PAGE_W, ROW, Kit.Ice, { cut = 18 })
	local tall = ROW - 28
	Kit.plate(row, "Window", 14, 14, 164, tall, Kit.Ink, { cut = 12 })
	local scale = (tall - 26) / (PackArt.Size.Y * 100)
	table.insert(steps, PackArt.picture(row, pack.id, 14 + (164 - PackArt.Size.X * 100 * scale) / 2, 27, scale))
	local x, right = 200, PAGE_W - 2 * BUY_W - 42
	Kit.title(row, "Name", string.upper(pack.displayName), 19, x, 24, right - x - 130)
	Kit.text(row, "Line", sold.line, 19, x, 54, right - x - 130, Kit.Gray)
	Kit.button(row, "Odds", "ODDS", 14, right - 118, 20, 118, 42, Kit.Ink, { cut = 9 }).Activated:Connect(function()
		showOdds(pack)
	end)
	local kinds = {}
	for _, rarity in RARITIES do
		if pack.odds[rarity] then
			table.insert(kinds, rarity)
		end
	end
	local w = (right - x - (#kinds - 1) * 8) / #kinds
	for n, rarity in kinds do
		local color = Items.Rarity[rarity].color
		local chip = Kit.bar(row, rarity, x + (n - 1) * (w + 8), ROW - 100, w, 82, Kit.White)
		Kit.bar(chip, "Color", 0, 0, w, 7, color)
		Kit.text(chip, "Rarity", string.upper(rarity), 15, 11, 15, w - 14, Kit.onWhite(color))
		Kit.title(chip, "Chance", percent(pack.odds[rarity]), 16, 11, 43, w - 14)
	end
	for n, offer in sold.offers do
		local count, price = offer.count, offer.price
		local h = (tall - 10) / 2
		local left = PAGE_W - 14 - (3 - n) * BUY_W - (2 - n) * 10
		-- For Robux on top, for biscuits below.
		local paid = Kit.button(row, "Robux" .. count, "", 16, left, 14, BUY_W, h, Kit.Blue, { cut = 12 })
		sell({
			product = offer.product,
			robux = offer.robux,
			button = paid,
			pack = pack.id,
			head = Kit.title(paid, "Head", "OPEN " .. count, 16, 0, h / 2 - 34, BUY_W, Kit.White, Kit.Middle),
			amount = Kit.title(paid, "Price", "", 16, 0, h / 2 + 4, BUY_W, Kit.White, Kit.Middle),
		})
		local button = Kit.button(row, "Open" .. count, "", 16, left, 24 + h, BUY_W, h, Kit.Blue, { cut = 12 })
		local at = (BUY_W - 34 - #commas(price) * 12) / 2 -- coin and price, in the middle
		local sale: Sale = {
			name = "OPEN " .. count,
			home = button.Position,
			alone = UDim2.fromOffset(left, 14 + (tall - h) / 2), -- without the Robux ones
			price = price,
			button = button,
			head = Kit.title(button, "Head", "OPEN " .. count, 16, 0, h / 2 - 34, BUY_W, Kit.White, Kit.Middle),
			amount = Kit.title(button, "Price", commas(price), 16, at + 34, h / 2 + 4, 120),
			coin = Kit.biscuit(button, at, h / 2 + 3, 26),
			sure = -SURE,
			saidAt = 0,
		}
		table.insert(sales, sale)
		button.Activated:Connect(function()
			if buying or coins() < price then
				return
			end
			if os.clock() - sale.sure > SURE then -- a slip shouldn't cost days of biscuits
				for _, other in sales do
					other.sure = -SURE
				end
				sale.sure = os.clock()
				refresh()
				return
			end
			buying = true
			refresh()
			local ok, r = pcall(function()
				return buyPack:InvokeServer(pack.id, count)
			end)
			buying = false
			sale.sure = -SURE
			if ok and typeof(r) == "table" and r.ok then
				if gui.Enabled then
					PackScreen.show(pack.id) -- else it waits under PACKS
				end
			else
				sale.said, sale.saidAt = "TRY AGAIN", os.clock()
				warn("[ShopScreen]", if ok then r.message else r)
			end
			refresh()
		end)
	end
end

-- ---------------------------------------------------------------- secret codes
local BOX = 560
local box = Kit.plate(pages.Codes, "Box", (PAGE_W - BOX) / 2, 70, BOX, 290, Kit.Ice, { cut = 20 })
Kit.title(box, "Title", "GOT A SECRET CODE?", 20, 0, 34, BOX, nil, Kit.Middle)
Kit.text(box, "Line", "Each code works once per player.", 18, 0, 66, BOX, Kit.Gray, Kit.Middle)
local input = Kit.input(box, "Input", "Type it here", 60, 110, BOX - 120)
input.TextXAlignment = Kit.Middle
input.BackgroundColor3 = Kit.White
local answer = Kit.text(box, "Answer", "", 18, 30, 160, BOX - 60, Kit.Gray, Kit.Middle)
answer.TextWrapped = true
answer.TextTruncate = Enum.TextTruncate.None
answer.Size = UDim2.fromOffset(BOX - 60, 46)
local redeem = Kit.button(box, "Redeem", "REDEEM", 16, 60, 216, BOX - 120, 50, Kit.Blue, { cut = 11 })
local redeeming = false
local function send()
	if redeeming then
		return
	end
	redeeming = true
	redeem.Text = "..."
	local ok, r = pcall(function()
		return redeemCode:InvokeServer(input.Text)
	end)
	redeeming = false
	redeem.Text = "REDEEM"
	local good = ok and typeof(r) == "table" and r.ok == true
	answer.Text = if ok and typeof(r) == "table" then r.message else "That didn't work. Try again."
	answer.TextColor3 = if good then Kit.Green else Kit.Red
	if good then
		input.Text = ""
	end
end
redeem.Activated:Connect(send)
input.FocusLost:Connect(function(enter)
	if enter then
		send()
	end
end)
input:GetPropertyChangedSignal("Text"):Connect(function()
	if #input.Text > 30 then
		input.Text = input.Text:sub(1, 30)
	end
end)

-- ---------------------------------------------------------------- what the buttons say
local function setButton(b: TextButton, text: string, color: Color3, live: boolean)
	b.Text = text
	b.Active = live
	b.TextColor3 = if color == Kit.Line then Kit.Gray else Kit.White
	b.BackgroundColor3 = color
end
refresh = function()
	local have = coins()
	purseCount.Text = commas(have)
	local paid = player:GetAttribute("PaidRandom") == true
	tabs.Biscuits.Visible = paid
	if not paid and pages.Biscuits.Visible then
		showTab("Packs")
	end
	for _, o in offers do
		local text, color, live = ROBUX .. " " .. commas(o.price or o.robux), Kit.Blue, true
		if o.item and Items.owns(player, o.item.kind, o.item.id) then
			text, color, live = "OWNED", Kit.Green, false
		elseif o.product == 0 then
			text, color, live = text .. "  SOON", Kit.Line, false
		elseif not o.price then
			text, color, live = "...", Kit.Line, false
		end
		if o.head and o.amount then
			o.button.Visible = paid
			o.button.Active, o.button.BackgroundColor3 = live, color
			o.head.TextColor3 = if color == Kit.Line then Kit.Gray else Kit.White
			o.amount.Text, o.amount.TextColor3 = text, o.head.TextColor3
		else
			setButton(o.button, text, color, live)
		end
	end
	for _, s in sales do
		local head, color, live = s.name, Kit.Blue, true
		if buying then
			live = false
		elseif s.said and os.clock() - s.saidAt < 2.5 then
			head = s.said :: string
		elseif os.clock() - s.sure < SURE then
			head, color = "SURE?", Kit.Green
		elseif have < s.price then
			color, live = Kit.Line, false
		end
		s.head.Text = head
		s.head.TextColor3 = if color == Kit.Line then Kit.Gray else Kit.White
		s.amount.TextColor3 = s.head.TextColor3
		s.button.Position = if paid then s.home else s.alone
		s.button.Active = live
		s.button.BackgroundColor3 = color
	end
end

-- The real prices, which Roblox may set differently for each player.
local function readPrices()
	for _, o in offers do
		if o.product ~= 0 and not o.price then
			task.spawn(function()
				local ok, info = pcall(function()
					return MarketplaceService:GetProductInfoAsync(o.product, Enum.InfoType.Product)
				end)
				if ok and info.IsForSale ~= false and info.PriceInRobux then
					o.price = info.PriceInRobux
					refresh()
				end
			end)
		end
	end
end

-- A pack for Robux opens as soon as the server has given it.
MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, product, bought)
	if userId ~= player.UserId or not bought then
		return
	end
	for _, o in offers do
		if o.product == product and o.pack then
			local had, start = o.had or 0, os.clock()
			while PackScreen.count(o.pack) <= had and os.clock() - start < 8 do
				task.wait(0.1)
			end
			if gui.Enabled and PackScreen.count(o.pack) > 0 then
				PackScreen.show(o.pack)
			end
		end
	end
end)

local opened = 0
shown = function()
	opened += 1
	local this = opened
	clearSheet()
	showTab("Packs")
	answer.Text = ""
	refresh()
	readPrices()
	for i, show in shows do
		local id = show.item.id
		local look: { [string]: any } = if show.item.kind == "tape" then { HandleTape = id, BladeTape = id } else { StickSkin = id }
		show.source = PreviewSkater.build("Shop" .. i, BACKSTAGE + Vector3.new(i * 20, 0, 0), look, true)
	end
	drawing = RunService.RenderStepped:Connect(function()
		local t = os.clock()
		pose(t)
	end)
	task.spawn(function()
		local start, last = os.clock(), 0
		while this == opened do
			task.wait(0.2)
			if this ~= opened then
				return
			end
			if os.clock() - start < SETTLE and os.clock() - last > 0.7 then
				last = os.clock()
				for _, show in shows do
					copyOf(show)
				end
			end
			refresh() -- SURE? runs out
		end
	end)
end
hidden = function()
	opened += 1
	if drawing then
		drawing:Disconnect()
		drawing = nil
	end
	for _, show in shows do
		if show.source then
			show.source:Destroy()
			show.source = nil
		end
	end
end

return {}
