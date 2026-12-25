--!strict
-- PackScreen (client only; "Packs" in Screens): your unopened packs, and opening them
-- (docs/PROGRESSION_PLAN.md §16). The chosen pack stands frozen in a block of ice (PackStage).
-- Every click fires a puck at it; any hit can step the cracks' color up a rarity, and after
-- the last one the ice holds the color of what's inside, then bursts. Every pack takes HITS hits,
-- so counting them gives nothing away.
--
-- The first puck asks the server (ReplicatedStorage.OpenPack), which rolls and pays right away.
-- The rest only shows it, so leaving halfway loses nothing.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local DailyReward = require(ReplicatedStorage.DailyReward)
local DailyTasks = require(ReplicatedStorage.DailyTasks)
local Items = require(ReplicatedStorage.Items)
local Levels = require(ReplicatedStorage.Levels)
local Packs = require(ReplicatedStorage.Packs)
local PackArt = require(script.Parent:WaitForChild("PackArt"))
local PackSounds = require(script.Parent:WaitForChild("PackSounds"))
local PackStage = require(script.Parent:WaitForChild("PackStage"))
local Screens = require(script.Parent:WaitForChild("Screens"))
local Kit = require(script.Parent:WaitForChild("Kit"))

local SHOT_GAP = 0.22 -- s between two pucks
local HITS = 4 -- as many as there are rarities
local HOLD = 0.55 -- s the ice glows in its final color before it bursts
local RARITIES = { "Uncommon", "Rare", "Epic", "Legendary" }
local KINDS = { face = "FACE", stick = "STICK", tape = "TAPE", card = "PLAYER CARD", goal = "GOAL EFFECT" }
local WORN_AS = { stick = "StickSkin", face = "Face", card = "Card", goal = "GoalEffect" } -- the player's attribute
local BISCUIT = Color3.fromRGB(240, 180, 85)
local XP = Color3.fromRGB(70, 190, 235)

local player = Players.LocalPlayer
local openPack = ReplicatedStorage:WaitForChild("OpenPack") :: RemoteFunction
local saveLook = ReplicatedStorage:WaitForChild("SaveLook") :: RemoteFunction
local folder = player:WaitForChild("Packs", math.huge) :: Instance

type Result = { ok: boolean, message: string?, item: string?, new: boolean?, biscuits: number?, xp: number?, level: number? }

local PackScreen = {}

-- How many unopened packs there are, of one kind or in all.
function PackScreen.count(id: string?): number
	local total = 0
	for _, pack in Packs.List do
		if id == nil or pack.id == id then
			local n = folder:GetAttribute(pack.id)
			total += if typeof(n) == "number" then n else 0
		end
	end
	return total
end

-- ---------------------------------------------------------------- what's drawn
local gui = Kit.screenGui("PackScreen", 18)
gui.Enabled = false
gui.DisplayOrder = 18
gui.Parent = player:WaitForChild("PlayerGui")

local scales: { UIScale } = {}
-- An invisible box that shrinks on small screens.
local function group(name: string, w: number, h: number, anchor: Vector2, at: UDim2): Frame
	local f = Kit.group(gui, name, 0, 0, w, h)
	f.AnchorPoint = anchor
	f.Position = at
	local s = Instance.new("UIScale")
	s.Parent = f
	table.insert(scales, s)
	return f
end

local flash = Kit.bar(gui, "Flash", 0, 0, 0, 0, Kit.White)
flash.Size = UDim2.fromScale(1, 1)
flash.BackgroundTransparency = 1
flash.ZIndex = 0

local corner = group("Corner", 46, 46, Vector2.new(1, 0), UDim2.new(1, -20, 0, 20))
local close = Kit.button(corner, "Close", "X", 16, 0, 0, 46, 46, Kit.White, { cut = 10 }, Kit.Ink)

local top = group("Top", 700, 96, Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 14))
local title = Kit.title(top, "Title", "", 28, 0, 0, 700, Kit.White, Kit.Middle)
local hint = Kit.text(top, "Hint", "", 20, 0, 42, 700, Kit.Pale, Kit.Middle)
hint.TextStrokeTransparency = 0.6

local shout = group("Shout", 800, 70, Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.085))
local shoutText = Kit.title(shout, "Text", "", 42, 0, 8, 800, Kit.White, Kit.Middle)
shoutText.TextTransparency = 1

local tray = group("Tray", 10, 70, Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -24))
local odds = group("Odds", 260, 210, Vector2.new(0, 0.5), UDim2.new(0, 28, 0.5, 0))
local empty = group("Empty", 560, 230, Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.45))
local skipBox = group("SkipBox", 120, 46, Vector2.new(1, 1), UDim2.new(1, -28, 1, -28))
local skip = Kit.button(skipBox, "Skip", "SKIP", 15, 0, 0, 120, 46, Kit.White, { slant = 13 }, Kit.Ink)
local prize = group("Prize", 620, 168, Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -24))
Kit.plate(prize, "Plate", 20, -24, 580, 200, Kit.White, { cut = 20 })
local tag = Kit.plate(prize, "Tag", 180, -8, 260, 30, Kit.Blue, { slant = 9 })
local tagText = Kit.title(tag, "Text", "", 12, 0, 5, 260, Kit.White, Kit.Middle)
local prizeName = Kit.title(prize, "Name", "", 27, 30, 30, 560, nil, Kit.Middle)
local note = Kit.text(prize, "Note", "", 18, 30, 68, 560, Kit.Gray, Kit.Middle)
local wear = Kit.button(prize, "Wear", "WEAR IT", 15, 48, 102, 256, 54, Kit.Ice, { cut = 13 }, Kit.Ink)
local again = Kit.button(prize, "Next", "", 15, 316, 102, 256, 54, Kit.Blue, { cut = 13 })

Kit.plate(empty, "Plate", 0, 0, 560, 230, Kit.White, { cut = 22, edge = Kit.Blue, edgeSize = 3 })
Kit.title(empty, "Title", "NO PACKS RIGHT NOW", 22, 0, 38, 560, nil, Kit.Middle)
local emptyWhen = Kit.text(empty, "When", "", 19, 20, 82, 520, Kit.Gray, Kit.Middle)
local emptyClose = Kit.button(empty, "Back", "BACK", 17, 180, 138, 200, 56, Kit.Blue, { cut = 14 })

-- ---------------------------------------------------------------- the state
type Phase = "Off" | "Pick" | "Shoot" | "Break" | "Prize" | "Empty"
local phase: Phase = "Off"
local chosen = ""
local run = 0 -- goes up with every new pack or on closing, so an older opening stops
local hits, lastShot, inAir = 0, 0, 0
local result: Result? = nil
type Step = { color: Color3, rarity: string? } -- rarity: it just stepped up to this one
local plan: { Step }? = nil
local wearing = false
local function showWear(text: string, on: boolean)
	wear.Text = text
	wear.BackgroundColor3 = if on then Kit.Green else Kit.Ice
	wear.TextColor3 = if on then Kit.White else Kit.Ink
end

local function worn(item: Items.Item): boolean
	if item.kind == "tape" then
		return player:GetAttribute("HandleTape") == item.id and player:GetAttribute("BladeTape") == item.id
	end
	return player:GetAttribute(WORN_AS[item.kind]) == item.id
end

local function percent(n: number): string
	return (string.format("%.3f", n):gsub("%.?0+$", "")) .. "%"
end

local function drawOdds()
	odds:ClearAllChildren()
	local s = Instance.new("UIScale")
	s.Parent = odds
	scales[#scales + 1] = s
	local pack = Packs.find(chosen)
	if not pack then
		return
	end
	local rows: { { any } } = {}
	local left = 100
	if pack.biscuits then
		left -= pack.biscuits.chance
		table.insert(rows, { string.format("%d-%d biscuits", pack.biscuits.least, pack.biscuits.most), pack.biscuits.chance, BISCUIT })
	end
	if pack.xp then
		left -= pack.xp.chance
		table.insert(rows, { string.format("%d-%d XP", pack.xp.least, pack.xp.most), pack.xp.chance, XP })
	end
	for _, rarity in RARITIES do
		if pack.odds[rarity] then
			table.insert(rows, { rarity, pack.odds[rarity] * left / 100, Items.Rarity[rarity].color })
		end
	end
	local h = 60 + #rows * 29
	odds.Size = UDim2.fromOffset(260, h)
	local back = Kit.plate(odds, "Back", 0, 0, 260, h, Kit.White, { cut = 16 })
	Kit.title(back, "Title", "WHAT'S INSIDE", 13, 22, 14, 220, Kit.Gray)
	for i, row in rows do
		local y = 14 + i * 29
		Kit.plate(back, "Dot", 20, y + 6, 15, 14, row[3], { slant = 4 })
		Kit.text(back, "What", row[1], 18, 44, y, 140)
		Kit.text(back, "Chance", percent(row[2]), 18, 152, y, 88, nil, Kit.Right)
	end
end

local choose: (string) -> ()
local function drawTray()
	for _, child in tray:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local x = 0
	for _, pack in Packs.List do
		local n = PackScreen.count(pack.id)
		if n > 0 then
			local shape = { cut = 13 }
			local b = Kit.button(tray, pack.id, "", 16, x, 0, 200, 64, Kit.White, shape)
			local swatch = Kit.box(b, "Swatch", 16, 10, 32, 44, PackArt.Colors[pack.id], 3)
			Kit.box(swatch, "Strip", 0, 5, 32, 3, Kit.White).BackgroundTransparency = 0.4
			Kit.text(b, "Name", pack.displayName, 18, 60, 8, 134)
			Kit.text(b, "Count", "x" .. n, 17, 60, 31, 110, Kit.Gray)
			Kit.ring(b, 64, shape, Kit.GlowBlue, 4).Visible = pack.id == chosen
			b.Activated:Connect(function()
				if phase == "Pick" and chosen ~= pack.id then
					choose(pack.id)
				end
			end)
			x += 212
		end
	end
	tray.Size = UDim2.fromOffset(math.max(10, x - 12), 64)
end

local function refresh()
	local pack = Packs.find(chosen)
	local input = UserInputService.PreferredInput
	local act = if input == Enum.PreferredInput.Touch then "Tap" elseif input == Enum.PreferredInput.Gamepad then "Press A" else "Click"
	top.Visible = phase == "Pick" or phase == "Shoot"
	title.Text = if pack and phase == "Pick" then string.upper(pack.displayName) else ""
	hint.Text = if phase == "Pick" then act .. " to shoot the ice" else ""
	tray.Visible = phase == "Pick"
	odds.Visible = phase == "Pick"
	empty.Visible = phase == "Empty"
	skipBox.Visible = phase == "Shoot" or phase == "Break"
	prize.Visible = phase == "Prize"
	corner.Visible = phase ~= "Empty"
end

local function say(text: string, color: Color3)
	shoutText.Text = text
	shoutText.TextColor3 = color
	shoutText.TextTransparency = 0
	shoutText.TextSize = 66
	TweenService:Create(shoutText, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { TextSize = 42 }):Play()
	TweenService:Create(shoutText, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.7), { TextTransparency = 1 }):Play()
end
local function light(color: Color3, strength: number, time: number)
	flash.BackgroundColor3 = color
	flash.BackgroundTransparency = 1 - strength
	TweenService:Create(flash, TweenInfo.new(time), { BackgroundTransparency = 1 }):Play()
end

-- The pack on the ice, ready to shoot at.
choose = function(id: string)
	run += 1
	chosen = id
	hits, inAir, result, plan = 0, 0, nil, nil
	phase = "Pick"
	PackStage.setPack(id)
	drawTray()
	drawOdds()
	refresh()
end

-- The next pack: the same kind while there are any.
local function ready()
	local id = if PackScreen.count(chosen) > 0 then chosen else nil
	for _, pack in Packs.List do
		if not id and PackScreen.count(pack.id) > 0 then
			id = pack.id
		end
	end
	if id then
		choose(id)
		return
	end
	run += 1
	phase = "Empty"
	PackStage.setPack(nil)
	local xp = player:GetAttribute("XP")
	local level = Levels.fromXp(if typeof(xp) == "number" then xp else 0) + 1
	local nextPack = Packs.find(Packs.forLevel(level))
	emptyWhen.Text = if player:GetAttribute("ProgressOff") == true then "Your packs couldn't be loaded. Try again later."
		elseif DailyReward.next(DailyReward.read(player:GetAttribute("Streak")), DailyTasks.day()) then "Today's pack is waiting under DAILY"
		else string.format("Next: %s at level %d", if nextPack then nextPack.displayName else "a pack", level)
	refresh()
end

-- The cracks' color after each hit: from the lowest rarity in the pack up to the item's own, the
-- steps on random hits. The last one is always the item's. Biscuits and XP stay white.
local function planFor(pack: Packs.Pack, r: Result): { Step }
	local list: { Step } = {}
	local found = if r.item then Items.find(r.item) else nil
	if not found then
		for i = 1, HITS do
			list[i] = { color = PackStage.Frost }
		end
		return list
	end
	local order = Items.Rarity[found.rarity].order
	local now = order
	for rarity in pack.odds do
		now = math.min(now, Items.Rarity[rarity].order)
	end
	for i = 1, HITS do
		-- Steps left over the hits left, so they're all done by the last one.
		local up = i > 1 and math.random() < (order - now) / (HITS - i + 1)
		now += if up then 1 else 0
		local rarity = RARITIES[now]
		list[i] = { color = Items.Rarity[rarity].color, rarity = if up then rarity else nil }
	end
	return list
end

local function showPrize(r: Result, quick: boolean)
	local this = run
	phase = "Break"
	refresh()
	local found = if r.item then Items.find(r.item) else nil
	local rarity = if found then Items.Rarity[found.rarity] else nil
	local isXp = r.xp ~= nil
	local color = if rarity then rarity.color elseif isXp then XP else BISCUIT
	local grand = if rarity then rarity.order else 0
	local amount = r.xp or r.biscuits or 0
	local unit = if isXp then " XP" else ""
	PackStage.reveal(r.item, amount, isXp, color, grand, quick, function()
		if this ~= run then
			return
		end
		light(color:Lerp(Kit.White, 0.5), 0.55 + grand * 0.08, 0.45)
		tag.BackgroundColor3 = color
		tagText.TextColor3 = if color.R * 0.3 + color.G * 0.59 + color.B * 0.11 > 0.55 then Kit.Ink else Kit.White
		tagText.Text = if found then string.upper(found.rarity) .. "  " .. KINDS[found.kind] elseif isXp then "XP" else "BISCUITS"
		prizeName.Text = if found then found.displayName else "+" .. amount .. unit
		note.Text = if r.level then "You reached level " .. r.level .. ": another pack!"
			elseif not found then ""
			elseif r.new then "New! It's in your Locker."
			else "You have this one already: +" .. amount .. " biscuits instead"
		wear.Visible = found ~= nil
		wearing = found ~= nil and worn(found)
		showWear(if wearing then "WEARING IT" else "WEAR IT", wearing)
		again.Position = UDim2.fromOffset(if found then 316 else 182, 102)
		local left = PackScreen.count()
		again.Text = if left > 0 then "NEXT PACK (" .. left .. ")" else "DONE"
		phase = "Prize"
		refresh()
		if not found then -- count up
			local start = os.clock()
			while this == run and phase == "Prize" and os.clock() - start < 0.8 do
				prizeName.Text = "+" .. math.floor(amount * (os.clock() - start) / 0.8) .. unit
				RunService.RenderStepped:Wait()
			end
			prizeName.Text = "+" .. amount .. unit
		end
	end)
end

local function ask()
	local this, id = run, chosen
	task.spawn(function()
		local ok, r = pcall(function()
			return openPack:InvokeServer(id)
		end)
		if this ~= run then
			return -- left meanwhile; what they got is saved
		end
		if ok and typeof(r) == "table" and r.ok then
			result = r
			plan = planFor(Packs.find(id) :: Packs.Pack, r)
			if r.item then
				PackStage.prepare(r.item)
			end
		else
			ready()
			say(if ok and typeof(r) == "table" and r.message then r.message else "That didn't work. Try again.", Kit.White)
		end
	end)
end

local function land(aim: Vector3)
	inAir -= 1
	if phase ~= "Shoot" then
		return
	end
	if hits >= 1 and not plan then
		PackSounds.play("Thud") -- the server's answer isn't here yet
		return
	end
	hits += 1
	local steps = plan
	local step: Step = if steps then steps[hits] else { color = PackStage.Frost }
	local color = step.color
	PackStage.crack(aim, color, hits)
	if step.rarity then
		light(color, 0.3, 0.4)
		say(string.upper(step.rarity) .. "!", color:Lerp(Kit.White, 0.3))
	end
	local r = result
	if not (steps and r and hits >= #steps) then
		return
	end
	local this = run
	local found = if r.item then Items.find(r.item) else nil
	local big = found ~= nil and Items.Rarity[found.rarity].order >= 3
	phase = "Break"
	task.delay(HOLD, function()
		if this ~= run or phase ~= "Break" then
			return
		end
		light(color:Lerp(Kit.White, 0.4), if big then 0.8 else 0.4, if big then 0.8 else 0.3)
		PackStage.shatter(aim, color, big)
		task.wait(if big then 0.95 else 0.45)
		if this == run and phase == "Break" then
			showPrize(r, false)
		end
	end)
end

local function shoot(at: Vector2?)
	if os.clock() - lastShot < SHOT_GAP or (phase ~= "Pick" and phase ~= "Shoot") then
		return
	end
	if plan and hits + inAir >= #plan then
		return -- the one that breaks it is on its way
	end
	lastShot = os.clock()
	if phase == "Pick" then
		phase = "Shoot"
		ask()
		refresh()
	end
	inAir += 1
	local this = run
	local aim = PackStage.aim(at)
	PackStage.shoot(aim, function()
		if this == run then
			land(aim)
		end
	end)
end

-- ---------------------------------------------------------------- input
UserInputService.InputBegan:Connect(function(input, processed)
	if not gui.Enabled or UserInputService:GetFocusedTextBox() then
		return
	end
	if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then
		if phase == "Prize" and os.clock() - lastShot > 1 then
			lastShot = os.clock()
			if PackScreen.count() > 0 then
				ready()
			end
		else
			shoot(nil)
		end
	elseif processed then
		return
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
		shoot(UserInputService:GetMouseLocation())
	elseif input.UserInputType == Enum.UserInputType.Touch then
		shoot(Vector2.new(input.Position.X, input.Position.Y) + (GuiService:GetGuiInset()))
	end
end)

skip.Activated:Connect(function()
	if phase ~= "Shoot" and phase ~= "Break" then
		return
	end
	local this = run
	while this == run and phase == "Shoot" and not result do
		task.wait() -- the server's answer
	end
	local r = result
	if this ~= run or not r or phase == "Prize" then
		return
	end
	run += 1 -- stops the opening under way
	PackStage.clear(true)
	showPrize(r, true)
end)

again.Activated:Connect(function()
	if phase == "Prize" then
		if PackScreen.count() > 0 then
			ready()
		else
			Screens.close("Packs")
		end
	end
end)

wear.Activated:Connect(function()
	local found = if result and result.item then Items.find(result.item) else nil
	if not found or wearing then
		return
	end
	wearing = true
	wear.Text = "..."
	local look = {
		stick = player:GetAttribute("StickSkin"),
		handleTape = player:GetAttribute("HandleTape"),
		bladeTape = player:GetAttribute("BladeTape"),
		card = player:GetAttribute("Card"),
		face = player:GetAttribute("Face"),
		skin = player:GetAttribute("Skin"),
		goal = player:GetAttribute("GoalEffect"),
	} :: { [string]: any }
	if found.kind == "tape" then
		look.handleTape, look.bladeTape = found.id, found.id
	else
		look[found.kind] = found.id
	end
	local this = run
	local ok, r = pcall(function()
		return saveLook:InvokeServer(nil, nil, look) -- the name and number stay
	end)
	if this ~= run then
		return
	end
	local worked = ok and typeof(r) == "table" and r.ok
	showWear(if worked then "WEARING IT" else "TRY AGAIN", worked)
	wearing = worked
end)

-- Opens the screen with this pack on the ice.
function PackScreen.show(id: string)
	chosen = id
	Screens.open("Packs")
end

for _, b in { close, emptyClose } do
	b.Activated:Connect(function()
		Screens.close("Packs")
	end)
end

Screens.register("Packs", function()
	PackStage.open()
	gui.Enabled = true
	ready()
end, function()
	run += 1
	phase = "Off"
	gui.Enabled = false
	flash.BackgroundTransparency = 1
	PackStage.close()
end)

folder.AttributeChanged:Connect(function()
	if phase == "Pick" then
		if PackScreen.count(chosen) > 0 then
			drawTray()
		else
			ready()
		end
	elseif phase == "Empty" and PackScreen.count() > 0 then
		ready()
	end
end)
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh)

RunService.RenderStepped:Connect(function()
	if gui.Enabled then
		local view = gui.AbsoluteSize
		local fit = math.clamp(math.min(view.X / 1000, view.Y / 640), 0.5, 1.15)
		for i = #scales, 1, -1 do
			local s = scales[i]
			if s.Parent == tray then
				s.Scale = math.min(fit, (view.X - 40) / tray.Size.X.Offset) -- many kinds of packs
			elseif s.Parent then
				s.Scale = fit
			else
				table.remove(scales, i)
			end
		end
	end
end)

return PackScreen
