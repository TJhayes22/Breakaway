--!strict
-- CustomizeScreen (client only; "Customize" in Screens, LOCKER to players): your hockey player in a plain grey
-- jersey, with your name, number, stick, tape, face and skin color (docs/LOBBY_PLAN.md, L1). Drag to look around
-- it. The Card tab shows your player card instead (PlayerCard), the Goal tab your goal effect at a net.
-- What you don't own yet (Items) has a lock: you can look at it here, but not save it.
--
-- The player is a display-only skater on this screen, standing still on a small stage outside
-- the arena (PreviewSkater). SkaterLooks and StickVisuals draw it with the same
-- code as on the ice, from the same attributes, so what you see here is what everyone sees in a
-- match. The simulation never knows about it.
--
-- SAVE sends it all to the server (ReplicatedStorage.SaveLook, JerseyService), which checks it
-- again, filters the name and saves it. Closing without SAVE changes nothing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local CardCosmetics = require(ReplicatedStorage.CardCosmetics)
local Config = require(ReplicatedStorage.Config)
local FaceCosmetics = require(ReplicatedStorage.FaceCosmetics)
local GoalCosmetics = require(ReplicatedStorage.GoalCosmetics)
local Items = require(ReplicatedStorage.Items)
local JerseyRules = require(ReplicatedStorage.JerseyRules)
local Levels = require(ReplicatedStorage.Levels)
local SkinTone = require(ReplicatedStorage.SkinTone)
local StickCosmetics = require(ReplicatedStorage.StickCosmetics)
local TapeCosmetics = require(ReplicatedStorage.TapeCosmetics)
local ColorWheel = require(script.Parent:WaitForChild("ColorWheel"))
local GoalEffects = require(script.Parent:WaitForChild("GoalEffects"))
local ItemPictures = require(script.Parent:WaitForChild("ItemPictures"))
local PlayerCard = require(script.Parent:WaitForChild("PlayerCard"))
local PreviewSkater = require(script.Parent:WaitForChild("PreviewSkater"))
local Kit = require(script.Parent:WaitForChild("Kit"))

local AT = Vector3.new(0, Config.Rink.IceY, -260) -- the stage, well behind the lobby
local GOAL_AT = AT + Vector3.new(130, 0, 0) -- the net of the Goal tab
local GOAL_DISTANCE, GOAL_Y = 24, 3.4
local FOV, DISTANCE = 40, 14
local TAPE_DISTANCE = 9.5 -- closer, to see the tape
local FACE_DISTANCE = 3.5
local BODY_Y, FACE_Y = 2.7, 4.85 -- the height the camera looks at
local FRONT, BACK = math.rad(-32), math.rad(180) -- the camera's side: 0 = straight in front
local FACE_FRONT = math.rad(-14)
local DRAG = 0.008 -- radians per pixel
local ROW = 62
local PAGE_Y, LIST_H = 208, 4.5 * ROW -- a half row shows there is more to scroll to
local W = 440
local IN = W - 64 -- between the margins
local H = PAGE_Y + LIST_H + 136

local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild("SaveLook") :: RemoteFunction

local stage: Folder? = nil
local skater: Model? = nil
local yaw, yawGoal = FRONT, FRONT
local distance, lookY = DISTANCE, BODY_Y
local before: CFrame? = nil -- the lobby view, put back on closing

local still = PreviewSkater.still

local function buildStage(): Folder
	local f = Instance.new("Folder")
	f.Name = "CustomizeStage"
	local wall = Color3.fromRGB(38, 46, 62)
	local at = CFrame.new(AT)
	for _, s in { -1, 1 } do
		still(f, "Wall", Vector3.new(60, 40, 1), at * CFrame.new(0, 15, s * 30), wall)
		still(f, "Wall", Vector3.new(1, 40, 60), at * CFrame.new(s * 30, 15, 0), wall)
	end
	still(f, "Floor", Vector3.new(60, 1, 60), at * CFrame.new(0, -0.6, 0), Color3.fromRGB(28, 34, 46))
	local flat = CFrame.Angles(0, 0, math.pi / 2)
	local rim = still(f, "Rim", Vector3.new(0.3, 13, 13), at * CFrame.new(0, -0.2, 0) * flat, Color3.fromRGB(70, 160, 255))
	rim.Shape = Enum.PartType.Cylinder
	rim.Material = Enum.Material.Neon
	local ice = still(f, "Ice", Vector3.new(0.3, 12.6, 12.6), at * CFrame.new(0, -0.15, 0) * flat, Color3.fromRGB(226, 236, 244))
	ice.Shape = Enum.PartType.Cylinder
	-- The Goal tab's net, on its own ice in the dark.
	local net = CFrame.new(GOAL_AT)
	still(f, "GoalIce", Vector3.new(80, 1, 80), net * CFrame.new(0, -0.5, 0), Color3.fromRGB(196, 214, 230))
	still(f, "GoalLine", Vector3.new(80, 0.02, 0.2), net * CFrame.new(0, 0.005, 0), Color3.fromRGB(200, 40, 50))
	for i = 0, 3 do
		still(f, "GoalWall", Vector3.new(80, 50, 1), net * CFrame.Angles(0, i * math.pi / 2, 0) * CFrame.new(0, 20, 40), wall)
	end
	GoalEffects.net(net, 1, f)
	f.Parent = workspace
	return f
end

local dress: () -> ()
local function onShow()
	yaw, yawGoal, distance, lookY = FRONT, FRONT, DISTANCE, BODY_Y
	before = workspace.CurrentCamera.CFrame
	stage = buildStage()
	skater = PreviewSkater.build("Preview", AT, { StickSkin = player:GetAttribute("StickSkin") })
	player:SetAttribute("OwnCamera", true)
	dress()
end
local function onHide()
	if before then
		workspace.CurrentCamera.CFrame = before
	end
	player:SetAttribute("OwnCamera", false) -- CameraController takes it back
	if skater then
		skater:Destroy()
		skater = nil
	end
	if stage then
		stage:Destroy()
		stage = nil
	end
end

local gui, panel = Kit.window("Customize", "LOCKER", W, H, nil, onShow, onHide);
(gui:FindFirstChild("Shade") :: Frame).Visible = false -- you look at your player beside it
panel.AnchorPoint = Vector2.new(1, 0.5)
panel.Position = UDim2.new(1, -40, 0.5, 0)
-- The card's pictures count on one ZIndex for the whole screen, so it has its own.
local cardGui = Kit.screenGui("CustomizeCard", 17)
cardGui.ZIndexBehavior = Enum.ZIndexBehavior.Global
cardGui.Parent = gui.Parent

Kit.text(panel, "NameHead", "Name", 16, 32, 76, 150, Kit.Gray)
local counter = Kit.text(panel, "Counter", "", 15, 32 + 262 - 60, 77, 60, Kit.Gray, Kit.Right)
local nameBox = Kit.input(panel, "NameBox", "Your name", 32, 101, 262)
Kit.text(panel, "NumberHead", "Number", 16, 308, 76, 100, Kit.Gray)
local numberBox = Kit.input(panel, "NumberBox", "0-99", 308, 101, 100)
-- What's picked, by the look's field (JerseyService).
local KIND = { stick = "stick", handleTape = "tape", bladeTape = "tape", card = "card", face = "face", skin = "skin", goal = "goal" } -- of item
local picked: { [string]: string } = {
	stick = StickCosmetics.DefaultId,
	handleTape = TapeCosmetics.DefaultId,
	bladeTape = TapeCosmetics.DefaultId,
	card = CardCosmetics.DefaultId,
	face = FaceCosmetics.DefaultId,
	skin = SkinTone.DefaultId,
	goal = GoalCosmetics.DefaultId,
}
local rings: { [string]: { [string]: (on: boolean) -> () } } = { stick = {}, handleTape = {}, bladeTape = {}, card = {}, face = {}, skin = {}, goal = {} }
local locks: { { name: TextLabel?, lock: Frame, field: string, id: string } } = {}
local tab = "Stick"
local function front(): number
	return if tab == "Face" then FACE_FRONT else FRONT
end
-- lockAt = x, y and size of the lock. ring shows it's the picked one. name goes gray while locked.
local function pickable(b: TextButton, field: string, id: string, lockAt: Vector3, ring: (on: boolean) -> (), name: TextLabel?)
	if Items.of(KIND[field], id) then
		local lock = Kit.lock(b, lockAt.X, lockAt.Y, lockAt.Z, if KIND[field] == "tape" then Kit.White else Kit.Gray) -- (over a dark picture)
		lock.ZIndex = 3
		table.insert(locks, { name = name, lock = lock, field = field, id = id })
	end
	rings[field][id] = ring
	b.Activated:Connect(function()
		picked[field] = id
		yawGoal = front()
		dress()
	end)
end

-- A cut button to pick, with its ring.
local function choice(parent: Instance, name: string, x: number, y: number, w: number, h: number, cut: number): (TextButton, (on: boolean) -> ())
	local b = Kit.button(parent, name, "", 14, x, y, w, h, Kit.Ice, { cut = cut })
	local ring = Kit.ring(b, h, { cut = cut }, Kit.Blue, 3)
	return b, function(on)
		ring.Visible = on
	end
end

-- Five tabs share the space under the number.
local pages: { [string]: GuiObject } = {}
local tabs: { [string]: TextButton } = {}
for i, name in { "Stick", "Tape", "Face", "Card", "Goal" } do
	local b = Kit.button(panel, name .. "Tab", string.upper(name), 11, 32 + (i - 1) * 76, 158, 72, 36, Kit.Ice, { slant = 9 }, Kit.Ink)
	tabs[name] = b
	b.Activated:Connect(function()
		tab = name
		yawGoal = front()
		dress()
	end)
end

-- A scrolling list with a picture on each row.
local function listPage(name: string, field: string, items: { any }, colorOf: (any) -> Color3)
	local list = Instance.new("ScrollingFrame")
	list.Name = name
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.fromOffset(28, PAGE_Y)
	list.Size = UDim2.fromOffset(IN + 12, LIST_H)
	list.CanvasSize = UDim2.fromOffset(0, #items * ROW)
	list.ScrollBarThickness = 6
	list.ScrollBarImageColor3 = Kit.Blue
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.Parent = panel
	for i, item in Items.sorted(items) do
		local b, ring = choice(list, item.id, 4, 4 + (i - 1) * ROW, IN - 8, 55, 10)
		local label = Kit.text(b, "Name", item.displayName, 18, 110, if item.rarity then 7 else 14, IN - 166)
		if item.rarity then -- under the name
			Kit.text(b, "Rarity", string.upper(item.rarity), 13, 110, 26, 160, Kit.onWhite(Items.Rarity[item.rarity].color))
		end
		ItemPictures.new(b, field, item.id, 8, 4, 89, 47, colorOf(item))
		pickable(b, field, item.id, Vector3.new(IN - 42, 19, 16), ring, label)
	end
	return list
end
pages.Stick = listPage("Sticks", "stick", StickCosmetics.List, function(skin)
	return skin.shaft.color
end)
pages.Card = listPage("Cards", "card", CardCosmetics.List, function(card)
	return card.colors[1]
end)
pages.Goal = listPage("Goals", "goal", GoalCosmetics.List, function(goal)
	return goal.colors[1]
end)

local ownTape: { ImageLabel } = {} -- "Stick's own" shows the picked stick
local tapePage = Kit.group(panel, "Tapes", 32, PAGE_Y, IN, LIST_H)
pages.Tape = tapePage
for part, field in { "handleTape", "bladeTape" } do
	local top = (part - 1) * 142
	Kit.text(tapePage, field .. "Head", if part == 1 then "Handle" else "Blade", 16, 0, top - 4, 150, Kit.Gray)
	for i, tape in Items.sorted(TapeCosmetics.List) do
		local column, row = (i - 1) % 4, (i - 1) // 4
		local b, ring = choice(tapePage, field .. "_" .. tape.id, column * 96, top + 20 + row * 60, 88, 56, 8)
		local label = Kit.text(b, "Name", tape.displayName, 13, 0, 35, 88, nil, Kit.Middle)
		local picture = ItemPictures.new(b, "tape", tape.id, 6, 4, 76, 32, tape.color or Kit.Line)
		if tape.id == TapeCosmetics.DefaultId then
			table.insert(ownTape, picture)
		end
		if tape.rarity then
			Kit.box(b, "Rarity", 28, 52, 32, 3, Items.Rarity[tape.rarity].color)
		end
		pickable(b, field, tape.id, Vector3.new(68, 7, 13), ring, label)
	end
end

-- The faces, drawn on your skin color, and the skin color itself.
local facePage = Kit.group(panel, "Faces", 32, PAGE_Y, IN, LIST_H)
pages.Face = facePage
local faceButtons: { [any]: TextButton } = {}
for i, face in Items.sorted(FaceCosmetics.List) do
	local column, row = (i - 1) % 4, (i - 1) // 4
	local b, ring = choice(facePage, face.id, 1 + column * 96, 2 + row * 48, 86, 42, 9)
	local picture = Instance.new("ImageLabel")
	picture.Name = "Picture"
	picture.BackgroundTransparency = 1
	picture.Image = face.picture
	picture.Position = UDim2.fromOffset(9, 0)
	picture.Size = UDim2.fromOffset(67, 40)
	picture.Parent = b
	if face.rarity then
		Kit.box(b, "Rarity", 27, 37, 31, 3, Items.Rarity[face.rarity].color)
	end
	pickable(b, "face", face.id, Vector3.new(69, 3, 13), ring)
	faceButtons[face] = b
end
local faceName = Kit.text(facePage, "FaceName", "", 18, 0, 142, IN, nil, Kit.Middle)
local setSkin: (string) -> ()
local wheel = ColorWheel.new(facePage, 0, 168, 94, function(color)
	setSkin(SkinTone.from(color))
end)
Kit.text(facePage, "SkinHead", "Skin color", 16, 110, 164, 120, Kit.Gray)
for i, id in SkinTone.Quick do
	local b = Instance.new("TextButton")
	b.Name = "Skin_" .. id
	b.Position = UDim2.fromOffset(110 + (i - 1) % 6 * 44, 217 + (i - 1) // 6 * 26)
	b.Size = UDim2.fromOffset(38, 20)
	b.BackgroundColor3 = SkinTone.color(id)
	b.BorderSizePixel = 0
	b.Text = ""
	b.Parent = facePage
	local ring = Instance.new("UIStroke")
	ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	ring.Color = Kit.Blue
	ring.Thickness = 3
	ring.Parent = b
	pickable(b, "skin", id, Vector3.zero, function(on)
		ring.Enabled = on
	end)
	b.Activated:Connect(function()
		wheel.set(SkinTone.color(id))
	end)
end
setSkin = function(id: string)
	picked.skin = id
	yawGoal = front()
	dress()
end

-- Your card, where your player stands, as it shows when you score.
local card: PlayerCard.Card? = nil
local cardLook = "" -- the look its picture was taken of
local function dropCard()
	if card then
		card.frame:Destroy()
		card = nil
	end
end
local function showCard(name: string, number: string)
	if not (tab == "Card" and skater) then
		dropCard()
		return
	end
	if card and card.id ~= CardCosmetics.get(picked.card).id then
		dropCard()
	end
	if not card then
		card = PlayerCard.new(cardGui, picked.card)
		cardLook = ""
	end
	local now = card :: PlayerCard.Card
	now.frame.Position = UDim2.fromScale(0.36, 0.5)
	now.set({
		name = name,
		number = number,
		team = "Home",
		position = "Center",
		level = (Levels.fromXp((player:GetAttribute("XP") :: any) or 0)),
		goals = 1,
		assists = 0,
	})
end
RunService.RenderStepped:Connect(function()
	local now = card
	if now and skater then
		now.scale.Scale = math.min(gui.AbsoluteSize.Y * 0.68 / PlayerCard.Height, gui.AbsoluteSize.X * 0.4 / PlayerCard.Width)
		now.step(os.clock())
		-- A stick's design can come a moment after it's picked: take the picture again.
		local stick = workspace.StickLooks:FindFirstChild(skater.Name)
		local shaft = stick and stick:FindFirstChild("Shaft") :: BasePart?
		local look = table.concat({ picked.stick, picked.handleTape, picked.bladeTape, picked.face, picked.skin, if stick then #stick:GetDescendants() else 0, if shaft then shaft.Material.Name else "" }, " ")
		if look ~= cardLook and stick then
			cardLook = look
			now.pose(skater)
		end
	end
end)

-- Your goal effect, over and over at the net while its tab is open.
local showing = ""
local stopGoal: (() -> ())? = nil
local function showGoal()
	local want = if tab == "Goal" and stage then picked.goal else ""
	if want == showing then
		return
	end
	showing = want
	if stopGoal then
		stopGoal()
		stopGoal = nil
	end
	if want ~= "" then
		stopGoal = GoalEffects.loop(want, CFrame.new(GOAL_AT), { volume = 0.6, parent = stage })
	end
end
local listEnd = PAGE_Y + 2 + LIST_H
local status = Kit.text(panel, "Status", "", 16, 32, listEnd + 4, IN, Kit.Gray)
status.Size = UDim2.fromOffset(IN, 42)
status.TextWrapped = true
status.TextYAlignment = Enum.TextYAlignment.Top
local save = Kit.button(panel, "Save", "SAVE", 20, 32, H - 80, IN, 54, Kit.Blue, { cut = 14 })

local tip = Kit.text(gui, "Tip", "Drag to turn", 18, 0, 0, 400, Kit.White, Kit.Middle)
tip.AnchorPoint = Vector2.new(0.5, 1)
tip.Position = UDim2.new(0.36, 0, 1, -24)
tip.TextStrokeTransparency = 0.6

-- The first picked thing they don't own.
local function notOwned(): Items.Item?
	for _, field in { "stick", "handleTape", "bladeTape", "card", "face", "goal" } do
		if not Items.owns(player, KIND[field], picked[field]) then
			return Items.of(KIND[field], picked[field])
		end
	end
	return nil
end

-- Puts what's typed and picked on the player, and says what's wrong with it.
local busy = false
dress = function()
	local name = JerseyRules.normalizeName(nameBox.Text)
	local okName, why = JerseyRules.checkName(name)
	local okNumber, number = JerseyRules.checkNumber(numberBox.Text)
	if skater then
		skater:SetAttribute("JerseyName", if okName then name else "")
		skater:SetAttribute("JerseyNumber", if okNumber then number else "")
		skater:SetAttribute("StickSkin", picked.stick)
		skater:SetAttribute("HandleTape", picked.handleTape)
		skater:SetAttribute("BladeTape", picked.bladeTape)
		skater:SetAttribute("Face", picked.face)
		skater:SetAttribute("Skin", picked.skin)
	end
	local color = SkinTone.color(picked.skin)
	for item, b in faceButtons do
		b.BackgroundColor3 = color;
		(b:FindFirstChild("Picture") :: ImageLabel).ImageColor3 = FaceCosmetics.tint(item, color)
	end
	for _, picture in ownTape do
		ItemPictures.set(picture, "stick", picked.stick)
	end
	local face = FaceCosmetics.get(picked.face)
	faceName.Text = face.displayName
	faceName.TextColor3 = if face.rarity then Kit.onWhite(Items.Rarity[face.rarity].color) else Kit.Ink
	for field, byId in rings do
		for id, ring in byId do
			ring(id == picked[field])
		end
	end
	for _, l in locks do
		local owned = Items.owns(player, KIND[l.field], l.id)
		l.lock.Visible = not owned
		if l.name then
			l.name.TextColor3 = if owned then Kit.Ink else Kit.Gray
		end
	end
	local missing = notOwned()
	for page, b in tabs do
		pages[page].Visible = page == tab
		b.BackgroundColor3 = if page == tab then Kit.Blue else Kit.Ice
		b.TextColor3 = if page == tab then Kit.White else Kit.Ink
	end
	showCard(if okName then name else "", if okNumber then number else "")
	showGoal()
	tip.Text = if tab == "Card" or tab == "Goal" then "Everyone sees this when you score" else "Drag to turn"
	counter.Text = #name .. "/" .. JerseyRules.MaxNameLength
	status.Text = if not okName then why or "" elseif not okNumber then "Numbers 0-99 or 00." elseif missing then "You don't own " .. missing.displayName .. " yet. This is just a look." else ""
	save.Active = okName and okNumber and not missing and not busy
	save.BackgroundColor3 = if save.Active then Kit.Blue else Kit.Ice
	save.TextColor3 = if save.Active then Kit.White else Kit.Gray
end

-- Got something while it's open.
task.spawn(function()
	player:WaitForChild("Owned").AttributeChanged:Connect(function()
		if gui.Enabled then
			dress()
		end
	end)
end)

-- What's saved, back into the boxes (each time it opens).
gui:GetPropertyChangedSignal("Enabled"):Connect(function()
	if gui.Enabled then
		nameBox.Text = (player:GetAttribute("JerseyName") :: string?) or ""
		numberBox.Text = (player:GetAttribute("JerseyNumber") :: string?) or ""
		tab = "Stick"
		picked.stick = StickCosmetics.get(player:GetAttribute("StickSkin")).id
		picked.handleTape = TapeCosmetics.get(player:GetAttribute("HandleTape")).id
		picked.bladeTape = TapeCosmetics.get(player:GetAttribute("BladeTape")).id
		picked.card = CardCosmetics.get(player:GetAttribute("Card")).id
		picked.face = FaceCosmetics.get(player:GetAttribute("Face")).id
		picked.skin = SkinTone.get(player:GetAttribute("Skin")).id
		picked.goal = GoalCosmetics.get(player:GetAttribute("GoalEffect")).id
		wheel.set(SkinTone.color(picked.skin))
		dress()
	else
		tab = "Stick"
		showGoal()
		dropCard()
		nameBox:ReleaseFocus()
		numberBox:ReleaseFocus()
	end
end)

for _, b in { nameBox, numberBox } do
	b:GetPropertyChangedSignal("Text"):Connect(dress)
	b.Focused:Connect(function()
		yawGoal = BACK -- show the back while you type
	end)
end

save.Activated:Connect(function()
	if not save.Active then
		return
	end
	busy = true
	dress()
	status.Text = "Saving..."
	local ok, result = pcall(function()
		return remote:InvokeServer(nameBox.Text, numberBox.Text, picked)
	end)
	busy = false
	if ok and typeof(result) == "table" and result.ok then
		nameBox.Text = result.name or ""
		numberBox.Text = result.number or ""
	end
	dress()
	status.Text = if ok and typeof(result) == "table" then tostring(result.message or "") else "That didn't work. Try again."
end)

-- Turning: a drag anywhere beside the panel.
local dragging: InputObject? = nil
local last = Vector3.zero
UserInputService.InputBegan:Connect(function(input, processed)
	if gui.Enabled and not processed and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
		dragging = input
		last = input.Position
	end
end)
UserInputService.InputChanged:Connect(function(input)
	if dragging and (input == dragging or (input.UserInputType == Enum.UserInputType.MouseMovement and dragging.UserInputType == Enum.UserInputType.MouseButton1)) then
		yawGoal += (input.Position.X - last.X) * DRAG
		yaw = yawGoal
		last = input.Position
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input == dragging then
		dragging = nil
	end
end)

RunService:BindToRenderStep("CustomizeCamera", Enum.RenderPriority.Camera.Value + 2, function(dt: number)
	local camera = workspace.CurrentCamera
	if not gui.Enabled or not camera then
		return
	end
	yaw += (yawGoal - yaw) * (1 - math.exp(-dt / 0.15))
	local ease = 1 - math.exp(-dt / 0.2)
	local close = tab == "Face" and yawGoal ~= BACK -- all of you while you type a name
	distance += ((if close then FACE_DISTANCE elseif tab == "Tape" then TAPE_DISTANCE else DISTANCE) - distance) * ease
	lookY += ((if close then FACE_Y else BODY_Y) - lookY) * ease
	local target = AT + Vector3.new(0, lookY, 0)
	local from = target + Vector3.new(math.sin(yaw), 0.12, -math.cos(yaw)) * distance
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = FOV
	camera.CFrame = CFrame.lookAt(from, target) * CFrame.new(2 * distance / DISTANCE, 0, 0) -- the player left of the panel
	if tab == "Goal" then
		local middle = GOAL_AT + Vector3.new(0, GOAL_Y, 0)
		camera.CFrame = CFrame.lookAt(middle + Vector3.new(-0.28, 0.1, -1).Unit * GOAL_DISTANCE, middle) * CFrame.new(3.4, 0, 0)
	elseif tab == "Card" then
		camera.CFrame *= CFrame.Angles(0, math.pi, 0) -- away from the stage: only the dark behind the card
	end
end)

return nil
