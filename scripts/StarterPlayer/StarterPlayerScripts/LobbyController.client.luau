--!strict
-- LobbyController (client only): moving between the lobby and the ice (docs/LOBBY_PLAN.md).
--   * In the lobby: the buttons along the bottom, each opening a screen (Screens): PLAY
--     (PlayScreen), LOCKER (CustomizeScreen) and MY STATS (StatsScreen). Stepping on the
--     glowing floor spot goes straight to the team and position picker (SpotPicker). Once a spot
--     is picked, the big number counts down and PLAY becomes CANCEL.
--   * The lobby sections' glowing pads (Workspace.Lobby.Pads) open the screen in their Opens
--     attribute when you step on them. The practice area asks if you want to go to a practice
--     rink ("PracticeOffer", in PlayScreen); walking away closes the question.
--   * On the ice, top right: LOBBY (or L), and with a mouse also MOUSE (or M), which frees the
--     mouse while you play (player attribute MouseFree, read by StickInputController).
--   * The screen dips to black while the lobby character and the skater swap.
-- The server decides (PlayerSetup): this asks with JoinIce and LeaveIce, and follows the player's OnIce
-- attribute. It also turns the skating controls off in the lobby.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Config)
local Kit = require(script.Parent:WaitForChild("Kit"))
local Screens = require(script.Parent:WaitForChild("Screens"))
local Settings = require(script.Parent:WaitForChild("Settings"))
local TopRow = require(script.Parent:WaitForChild("TopRow"))
local TouchControls = require(script.Parent:WaitForChild("TouchControls"))
for _, name in { "PlayScreen", "ServersScreen", "SpotPicker", "CustomizeScreen", "ControlsScreen", "StatsScreen", "SettingsScreen", "TutorialScreens", "DailyScreen", "PackScreen", "ShopScreen" } do
	task.spawn(function()
		(require :: any)(script.Parent:WaitForChild(name))
	end)
end

local FADE_OUT, FADE_IN = 0.18, 0.35
local WAIT_MOST = 6 -- s before the screen comes back even if nothing happened

local player = Players.LocalPlayer
local controls = player:WaitForChild("Inputs"):WaitForChild("Controls") :: InputContext
local leaveIce = ReplicatedStorage:WaitForChild("LeaveIce") :: RemoteEvent
local skaterFolder = workspace:WaitForChild("Skaters")
local practice = ReplicatedStorage:WaitForChild("Practice")
local tutorial = ReplicatedStorage:WaitForChild("Tutorial")

local gui = Kit.screenGui("LobbyGui", 15)

-- PLAY in the middle, LOCKER and MY STATS leaning on it, and who's on the ice below.
local JOIN_COLOR, CANCEL_COLOR = Kit.Blue, Kit.Ink
local bottom = Kit.group(gui, "Bottom", 0, 0, 760, 128)
bottom.AnchorPoint = Vector2.new(0.5, 1)
bottom.Position = UDim2.new(0.5, 0, 1, -18)
Kit.fit(bottom, 0.55, 1.3)
local join = Kit.button(bottom, "JumpIn", "PLAY", 38, 215, 0, 330, 88, JOIN_COLOR, { slant = 26 })
local side: { TextButton } = {}
for i, spec in { { "Customize", "LOCKER" }, { "Stats", "MY STATS" } } do
	local b = Kit.button(bottom, spec[1], spec[2], 16, if i == 1 then 5 else 535, 30, 220, 58, Kit.White, { slant = 17 }, Kit.Ink)
	b.Activated:Connect(function()
		Screens.open(spec[1])
	end)
	table.insert(side, b)
end
local pill = Kit.plate(bottom, "OnIce", 270, 98, 220, 30, Kit.Ink, { slant = 9 })
local count = Kit.text(pill, "Count", "", 17, 0, 1, 220, Kit.White, Kit.Middle)

-- On the ice, top right: back to the lobby, and the mouse on or off.
local corner = Kit.group(gui, "Corner", 0, 0, 158, 120)
corner.AnchorPoint = Vector2.new(1, 0)
corner.Position = UDim2.new(1, -16, 0, 12)
Kit.fit(corner, 0.7, 1.2)
local leave = Kit.button(corner, "Leave", "LOBBY", 15, 0, 0, 158, 44, Kit.White, { cut = 10, edge = Kit.Line }, Kit.Ink)
local mouse = Kit.button(corner, "Mouse", "MOUSE", 15, 0, 52, 158, 44, Kit.White, { cut = 10, edge = Kit.Line }, Kit.Ink)
-- The key that does the same, at the button's left end.
local leaveKey, mouseKey = Kit.key(leave, "", 10, 8, 30), Kit.key(mouse, "", 10, 8, 30)
local mouseLabel = mouse:FindFirstChild("Label") :: TextLabel
local leaveLabel = leave:FindFirstChild("Label") :: TextLabel
mouseLabel.Position, mouseLabel.Size = UDim2.fromOffset(38, 0), UDim2.new(1, -38, 1, 0)
local hint = Kit.text(corner, "Hint", "", 16, 0, 100, 158, Kit.White, Kit.Right)
hint.TextStrokeTransparency = 0.5
local function nameKeys()
	(leaveKey:FindFirstChild("Label") :: TextLabel).Text = Settings.label("Lobby");
	(mouseKey:FindFirstChild("Label") :: TextLabel).Text = Settings.label("Mouse")
	hint.Text = Settings.label("Controls") .. "  controls"
end
Settings.Changed:Connect(nameKeys)
nameKeys()
local number = Kit.glow(gui, "Countdown", 96)
number.frame.AnchorPoint = Vector2.new(0.5, 0.5)
number.frame.Position = UDim2.fromScale(0.5, 0.35)
number.frame.Visible = false
local black = Instance.new("Frame")
black.Name = "Black"
black.Size = UDim2.fromScale(1, 1)
black.BackgroundColor3 = Color3.new(0, 0, 0)
black.BackgroundTransparency = 1
black.BorderSizePixel = 0
black.ZIndex = 100
black.Parent = gui
gui.Parent = player:WaitForChild("PlayerGui")
TopRow.setEnd("Right", corner)

local function isOnIce(): boolean
	return player:GetAttribute("OnIce") == true
end

-- The new view is there: a skater to look out of, or a lobby character to follow.
local function arrived(onIce: boolean): boolean
	if isOnIce() ~= onIce then
		return false
	end
	if not onIce then
		return player.Character ~= nil and player.Character:FindFirstChildOfClass("Humanoid") ~= nil
	end
	for _, m in skaterFolder:GetChildren() do
		if m:GetAttribute("UserId") == player.UserId and m:FindFirstChild("Root") then
			return true
		end
	end
	return false
end

local function refresh()
	local onIce = isOnIce()
	local menu = player:GetAttribute("MenuOpen") == true
	if not onIce or menu then
		TouchControls.letGo()
	end
	controls.Enabled = onIce and not menu
	join.Visible = not onIce and Screens.current() == ""
	pill.Visible = join.Visible
	for _, b in side do
		b.Visible = join.Visible and not player:GetAttribute("JoinAt")
	end
	corner.Visible = onIce
	local input = UserInputService.PreferredInput
	local keys = input == Enum.PreferredInput.KeyboardAndMouse
	leaveKey.Visible, mouse.Visible, hint.Visible = keys, keys, keys
	leaveLabel.Position = UDim2.fromOffset(if keys then 38 else 0, 0)
	leaveLabel.Size = UDim2.new(1, if keys then -38 else 0, 1, 0)
	local free = player:GetAttribute("MouseFree") == true
	mouse.BackgroundColor3 = if free then Kit.Blue else Kit.White
	mouse.TextColor3 = if free then Kit.White else Kit.Ink
	mouseKey.BackgroundColor3 = if free then Kit.Ink else Kit.Blue
end

local fading = 0 -- goes up with every fade, so an older one stops
local function fade(to: number, time: number)
	TweenService:Create(black, TweenInfo.new(time), { BackgroundTransparency = to }):Play()
end

-- Black until the new view is ready.
local function cover(onIce: boolean)
	fading += 1
	local this = fading
	fade(0, FADE_OUT)
	task.spawn(function()
		local start = os.clock()
		task.wait(FADE_OUT)
		while this == fading and not arrived(onIce) and os.clock() - start < WAIT_MOST do
			task.wait()
		end
		task.wait(0.1) -- the camera settles
		if this == fading then
			fade(1, FADE_IN)
		end
	end)
end

local covered = false -- the screen is already going black for the swap on its way
local asking = false
local function goBack()
	if asking or not isOnIce() then
		return
	end
	if practice:GetAttribute("On") or tutorial:GetAttribute("On") then
		leaveIce:FireServer() -- to another server: TravelScreen covers it
		return
	end
	asking = true
	covered = true
	cover(false)
	task.wait(FADE_OUT)
	leaveIce:FireServer()
	task.wait(Config.Lobby.SwitchCooldown)
	asking = false
	covered = false
end

-- PLAY opens its screen; during the countdown it's CANCEL.
join.Activated:Connect(function()
	if isOnIce() or covered then
		return
	end
	if player:GetAttribute("JoinAt") then
		leaveIce:FireServer()
	else
		Screens.open("Play")
	end
end)
Screens.Changed:Connect(refresh)
player:GetAttributeChangedSignal("JoinAt"):Connect(refresh)

RunService.RenderStepped:Connect(function()
	local joinAt = player:GetAttribute("JoinAt")
	if typeof(joinAt) ~= "number" or isOnIce() then
		if number.frame.Visible then
			number.frame.Visible = false
			join.Text = "PLAY"
			join.BackgroundColor3 = JOIN_COLOR
		end
		return
	end
	local left = joinAt - workspace:GetServerTimeNow()
	number.frame.Visible = true
	number.set(tostring(math.max(1, math.ceil(left))), Kit.GlowBlue)
	join.Text = "CANCEL"
	join.BackgroundColor3 = CANCEL_COLOR
	if left <= FADE_OUT and not covered then
		covered = true
		cover(true)
	end
end)
leave.Activated:Connect(goBack)

-- M: your mouse on or off while you play. On, the stick stays where it is and you can still skate.
local function flipMouse()
	if isOnIce() and player:GetAttribute("MenuOpen") ~= true and UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then
		player:SetAttribute("MouseFree", player:GetAttribute("MouseFree") ~= true)
	end
end
mouse.Activated:Connect(flipMouse)
player:GetAttributeChangedSignal("MouseFree"):Connect(refresh)
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
	player:SetAttribute("MouseFree", false)
	refresh()
end)
UserInputService.InputBegan:Connect(function(input, processed)
	if Settings.matches(input, "Mouse") and not processed and not UserInputService:GetFocusedTextBox() then
		flipMouse()
	elseif Settings.matches(input, "Lobby") and not processed and not UserInputService:GetFocusedTextBox() and player:GetAttribute("MenuOpen") ~= true then
		goBack()
	end
end)

player:GetAttributeChangedSignal("OnIce"):Connect(function()
	player:SetAttribute("MouseFree", false)
	Screens.close()
	refresh()
	if not covered then
		cover(isOnIce())
	end
	if isOnIce() then
		covered = false
	end
end)
player:GetAttributeChangedSignal("MenuOpen"):Connect(refresh)

-- The spot on the floor pulses, and lights up while you're counting down. Stepping in opens the
-- picker and stepping out closes it. Closed by hand, it stays closed until you step in again.
task.spawn(function()
	local zone = workspace:WaitForChild("Lobby"):WaitForChild("JoinZone") :: BasePart
	local wasIn = false
	local fill = zone:WaitForChild("Marking"):WaitForChild("Fill") :: Frame
	RunService.RenderStepped:Connect(function()
		if not isOnIce() then
			local base = if player:GetAttribute("JoinAt") then 0.35 else 0.72
			fill.BackgroundTransparency = base + 0.12 * math.sin(os.clock() * 3)
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			local off = if root and root:IsA("BasePart") then root.Position - zone.Position else nil
			local isIn = off ~= nil and Vector2.new(off.X, off.Z).Magnitude <= zone.Size.X / 2 and math.abs(off.Y) < 15
			if isIn ~= wasIn then
				wasIn = isIn
				local screen = Screens.current()
				if not isIn then
					Screens.close("Spots")
				elseif not player:GetAttribute("JoinAt") and (screen == "" or screen == "Play") then
					Screens.open("Spots")
				end
			end
		end
	end)
end)

-- The sections' pads: stepping on one opens its screen, once per visit. Two pads that open the
-- same screen count as one (the practice pad and the little rink behind it).
task.spawn(function()
	local pads = workspace:WaitForChild("Lobby"):WaitForChild("Pads")
	local on: string? = nil
	RunService.RenderStepped:Connect(function()
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local now: string? = nil
		if not isOnIce() and root and root:IsA("BasePart") then
			for _, pad in pads:GetChildren() do
				local opens = pad:GetAttribute("Opens")
				if pad:IsA("BasePart") and typeof(opens) == "string" then
					local p, half = pad.CFrame:PointToObjectSpace(root.Position), pad.Size / 2
					if math.abs(p.X) <= half.X and math.abs(p.Z) <= half.Z and math.abs(p.Y) < 8 then
						now = opens
					end
				end
			end
		end
		if now ~= on then
			if on == "PracticeOffer" then
				Screens.close(on)
			end
			on = now
			local screen = Screens.current()
			local free = screen == "" or (screen == "Play" and now ~= "PracticeOffer")
			if now and free and not player:GetAttribute("JoinAt") and not player:GetAttribute("Travel") then
				Screens.open(now)
			end
		end
	end)
end)

local function recount()
	local n = 0
	for _, m in skaterFolder:GetChildren() do
		if m:GetAttribute("UserId") then
			n += 1
		end
	end
	count.Text = string.format("%d of %d on the ice", n, Config.Match.MaxPerTeam * 2)
end
skaterFolder.ChildAdded:Connect(function()
	task.defer(recount)
end)
skaterFolder.ChildRemoved:Connect(function()
	task.defer(recount)
end)
recount()
refresh()
