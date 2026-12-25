--!strict
-- CustomizeScreen (client only; "Customize" in Screens): your hockey player in a plain grey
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
local PlayerCard = require(script.Parent:WaitForChild("PlayerCard"))
local PreviewSkater = require(script.Parent:WaitForChild("PreviewSkater"))
local Ui = require(script.Parent:WaitForChild("Ui"))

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
local ROW = 48
local PAGE_Y, LIST_H = 252, 5.5 * ROW -- a half row shows there is more to scroll to
local W, H = 340, PAGE_Y + 136 + LIST_H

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

local gui, panel = Ui.screen("Customize", "CUSTOMIZE", W, H, nil, onShow, onHide)
panel.AnchorPoint = Vector2.new(1, 0.5)
panel.Position = UDim2.new(1, -40, 0.5, 0)

Ui.text(panel, "NameHead", "Name", 15, 24, 62, 150, Ui.Gray)
local counter = Ui.text(panel, "Counter", "", 13, W - 104, 64, 80, Ui.Gray, Ui.Right)
local nameBox = Ui.input(panel, "NameBox", "Your name", 24, 86, W - 48)
Ui.text(panel, "NumberHead", "Number", 15, 24, 138, 150, Ui.Gray)
local numberBox = Ui.input(panel, "NumberBox", "0-99", 24, 162, 90)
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
local rings: { [string]: { [string]: UIStroke } } = { stick = {}, handleTape = {}, bladeTape = {}, card = {}, face = {}, skin = {}, goal = {} }
local locks: { { button: TextButton, lock: Frame, field: string, id: string } } = {}
local tab = "Stick"
local function front(): number
	return if tab == "Face" then FACE_FRONT else FRONT
end
-- lockAt = x, y and size of the lock.
local function pickable(b: TextButton, field: string, id: string, lockAt: Vector3)
	if Items.of(KIND[field], id) then
		local lock = Ui.lock(b, lockAt.X, lockAt.Y, lockAt.Z, Ui.Gray)
		table.insert(locks, { button = b, lock = lock, field = field, id = id })
	end
	local ring = Instance.new("UIStroke")
	ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	ring.Color = Color3.fromRGB(255, 205, 60)
	ring.Thickness = 3
	ring.Enabled = false
	ring.Parent = b
	rings[field][id] = ring
	b.Activated:Connect(function()
		picked[field] = id
		yawGoal = front()
		dress()
	end)
end

-- Five tabs share the space under the number.
local pages: { [string]: GuiObject } = {}
local tabs: { [string]: TextButton } = {}
for i, name in { "Stick", "Tape", "Face", "Card", "Goal" } do
	local b = Ui.button(panel, name .. "Tab", string.upper(name), 13, 24 + (i - 1) * 59, 212, 56, 32, Ui.Mid)
	tabs[name] = b
	b.Activated:Connect(function()
		tab = name
		yawGoal = front()
		dress()
	end)
end

-- A scrolling list with a two-color swatch on each row.
local function listPage(name: string, field: string, items: { any }, swatchOf: (any) -> (Color3, Color3))
	local list = Instance.new("ScrollingFrame")
	list.Name = name
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.fromOffset(20, PAGE_Y)
	list.Size = UDim2.fromOffset(W - 32, LIST_H)
	list.CanvasSize = UDim2.fromOffset(0, #items * ROW)
	list.ScrollBarThickness = 6
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.Parent = panel
	for i, item in Items.sorted(items) do
		local b = Ui.button(list, item.id, item.displayName, 15, 4, 4 + (i - 1) * ROW, W - 52, 40, Ui.Mid)
		b.TextXAlignment = Ui.Left
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 52)
		pad.Parent = b
		if item.rarity then -- under the name
			pad.PaddingBottom = UDim.new(0, 13)
			Ui.text(b, "Rarity", string.upper(item.rarity), 10, 0, 22, 120, Items.Rarity[item.rarity].color)
		end
		local main, second = swatchOf(item)
		local swatch = Ui.box(b, "Swatch", -40, 8, 28, 24, main, 5)
		Ui.box(swatch, "Second", 18, 0, 10, 24, second)
		pickable(b, field, item.id, Vector3.new(W - 132, 12, 16))
	end
	return list
end
pages.Stick = listPage("Sticks", "stick", StickCosmetics.List, function(skin)
	return skin.shaft.color, skin.bladeTape.color
end)
pages.Card = listPage("Cards", "card", CardCosmetics.List, function(card)
	return card.colors[1], card.colors[2]
end)
pages.Goal = listPage("Goals", "goal", GoalCosmetics.List, function(goal)
	return goal.colors[1], goal.colors[2]
end)

local tapePage = Ui.box(panel, "Tapes", 24, PAGE_Y, W - 48, LIST_H, Ui.Dark)
tapePage.BackgroundTransparency = 1
pages.Tape = tapePage
for part, field in { "handleTape", "bladeTape" } do
	local top = (part - 1) * 134
	Ui.text(tapePage, field .. "Head", if part == 1 then "Handle" else "Blade", 14, 0, top, 150, Ui.Gray)
	for i, tape in Items.sorted(TapeCosmetics.List) do
		local column, row = (i - 1) % 3, (i - 1) // 3
		local b = Ui.button(tapePage, field .. "_" .. tape.id, tape.displayName, 12, column * 99, top + 22 + row * 36, 94, 31, Ui.Mid)
		b.Font = Enum.Font.GothamBold
		b.TextWrapped = true
		if tape.rarity then
			Ui.box(b, "Rarity", 32, 26, 30, 3, Items.Rarity[tape.rarity].color, 2)
		end
		pickable(b, field, tape.id, Vector3.new(83, -4, 13))
	end
end

-- The faces, drawn on your skin color, and the skin color itself.
local facePage = Ui.box(panel, "Faces", 24, PAGE_Y, W - 48, LIST_H, Ui.Dark)
facePage.BackgroundTransparency = 1
pages.Face = facePage
local faceButtons: { [any]: TextButton } = {}
for i, face in Items.sorted(FaceCosmetics.List) do
	local column, row = (i - 1) % 4, (i - 1) // 4
	local b = Ui.button(facePage, face.id, "", 12, 2 + column * 73, 2 + row * 47, 69, 42, Ui.Mid)
	b.AutoButtonColor = false
	local picture = Instance.new("ImageLabel")
	picture.Name = "Picture"
	picture.BackgroundTransparency = 1
	picture.Image = face.picture
	picture.Position = UDim2.fromOffset(1, 0)
	picture.Size = UDim2.fromOffset(67, 40)
	picture.Parent = b
	if face.rarity then
		Ui.box(b, "Rarity", 19, 37, 31, 3, Items.Rarity[face.rarity].color, 2)
	end
	pickable(b, "face", face.id, Vector3.new(53, 3, 13))
	faceButtons[face] = b
end
local faceName = Ui.text(facePage, "FaceName", "", 14, 0, 143, 292, nil, Ui.Middle)
local setSkin: (string) -> ()
local wheel = ColorWheel.new(facePage, 0, 168, 94, function(color)
	setSkin(SkinTone.from(color))
end)
Ui.text(facePage, "SkinHead", "Skin color", 14, 108, 166, 100, Ui.Gray)
for i, id in SkinTone.Quick do
	local b = Ui.button(facePage, "Skin_" .. id, "", 12, 108 + (i - 1) % 6 * 31, 217 + (i - 1) // 6 * 25, 27, 21, SkinTone.color(id))
	pickable(b, "skin", id, Vector3.zero)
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
		card = PlayerCard.new(gui, picked.card)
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
local status = Ui.text(panel, "Status", "", 14, 24, listEnd + 4, W - 48, Ui.Gray)
status.Size = UDim2.fromOffset(W - 48, 36)
status.TextWrapped = true
local save = Ui.button(panel, "Save", "SAVE", 20, 24, H - 72, W - 48, 48, Ui.Go)

local tip = Ui.text(gui, "Tip", "Drag to turn", 15, 0, 0, 300, nil, Ui.Middle)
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
	local face = FaceCosmetics.get(picked.face)
	faceName.Text = face.displayName
	faceName.TextColor3 = if face.rarity then Items.Rarity[face.rarity].color else Ui.White
	for field, byId in rings do
		for id, ring in byId do
			ring.Enabled = id == picked[field]
		end
	end
	for _, l in locks do
		local owned = Items.owns(player, KIND[l.field], l.id)
		l.lock.Visible = not owned
		l.button.TextColor3 = if owned then Ui.White else Ui.Gray
	end
	local missing = notOwned()
	for page, b in tabs do
		pages[page].Visible = page == tab
		b.BackgroundColor3 = if page == tab then Ui.Go else Ui.Mid
	end
	showCard(if okName then name else "", if okNumber then number else "")
	showGoal()
	tip.Text = if tab == "Card" or tab == "Goal" then "Everyone sees this when you score" else "Drag to turn"
	counter.Text = #name .. "/" .. JerseyRules.MaxNameLength
	status.Text = if not okName then why or "" elseif not okNumber then "Numbers 0-99 or 00." elseif missing then "You don't own " .. missing.displayName .. " yet. This is just a look." else ""
	save.Active = okName and okNumber and not missing and not busy
	save.AutoButtonColor = save.Active
	save.BackgroundColor3 = if save.Active then Ui.Go else Ui.Mid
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
