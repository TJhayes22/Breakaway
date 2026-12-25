--!strict
-- LobbyController (client only): moving between the lobby and the ice (docs/LOBBY_PLAN.md).
--   * In the lobby: the buttons along the bottom, each opening a screen (Screens): PLAY
--     (PlayScreen), CUSTOMIZE (CustomizeScreen) and CONTROLS (ControlsScreen). Stepping on the
--     glowing floor spot goes straight to the team and position picker (SpotPicker). Once a spot
--     is picked, the big number counts down and PLAY becomes CANCEL.
--   * The lobby sections' glowing pads (Workspace.Lobby.Pads) open the screen in their Opens
--     attribute when you step on them. The practice area asks if you want to go to a practice
--     rink ("PracticeOffer", in PlayScreen); walking away closes the question.
--   * On the ice: a small reminder of the H and L keys (a button on touch screens).
--   * The screen dips to black while the lobby character and the skater swap.
-- The server decides (PlayerSetup): this asks with JoinIce and LeaveIce, and follows the player's OnIce
-- attribute. It also turns the skating controls off in the lobby.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Config)
local Screens = require(script.Parent:WaitForChild("Screens"))
for _, name in { "PlayScreen", "ServersScreen", "SpotPicker", "CustomizeScreen", "ControlsScreen", "TutorialScreens", "DailyScreen", "PackScreen" } do
	task.spawn(function()
		(require :: any)(script.Parent:WaitForChild(name))
	end)
end

local LEAVE_KEY = Enum.KeyCode.L
local FADE_OUT, FADE_IN = 0.18, 0.35
local WAIT_MOST = 6 -- s before the screen comes back even if nothing happened

local player = Players.LocalPlayer
local controls = player:WaitForChild("Inputs"):WaitForChild("Controls") :: InputContext
local leaveIce = ReplicatedStorage:WaitForChild("LeaveIce") :: RemoteEvent
local skaterFolder = workspace:WaitForChild("Skaters")
local practice = ReplicatedStorage:WaitForChild("Practice")
local tutorial = ReplicatedStorage:WaitForChild("Tutorial")

local gui = Instance.new("ScreenGui")
gui.Name = "LobbyGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 15

local function button(name: string, text: string, color: Color3, size: UDim2, textSize: number): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.AnchorPoint = Vector2.new(0.5, 1)
	b.Size = size
	b.BackgroundColor3 = color
	b.BorderSizePixel = 0
	b.Font = Enum.Font.GothamBlack
	b.TextSize = textSize
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Text = text
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 10)
	c.Parent = b
	b.Parent = gui
	return b
end

local JOIN_COLOR, CANCEL_COLOR = Color3.fromRGB(38, 120, 235), Color3.fromRGB(70, 78, 92)
local join = button("JumpIn", "PLAY", JOIN_COLOR, UDim2.fromOffset(240, 64), 28)
join.Position = UDim2.new(0.5, 0, 1, -58)
local side: { TextButton } = {}
for i, spec in { { "Customize", "CUSTOMIZE" }, { "Controls", "CONTROLS" } } do
	local b = button(spec[1], spec[2], CANCEL_COLOR, UDim2.fromOffset(150, 48), 17)
	b.Position = UDim2.new(0.5, if i == 1 then -209 else 209, 1, -66)
	b.Activated:Connect(function()
		Screens.open(spec[1])
	end)
	table.insert(side, b)
end

local function label(name: string, y: number): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.AnchorPoint = Vector2.new(0.5, 1)
	l.Position = UDim2.new(0.5, 0, 1, y)
	l.Size = UDim2.fromOffset(400, 20)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextSize = 15
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextStrokeTransparency = 0.5
	l.Parent = gui
	return l
end
local count = label("Count", -30)
local hint = label("LeaveHint", -10)
hint.Text = "H  controls      L  back to the lobby"
hint.TextTransparency = 0.35
local number = label("Countdown", 0)
number.AnchorPoint = Vector2.new(0.5, 0.5)
number.Position = UDim2.fromScale(0.5, 0.35)
number.Size = UDim2.fromOffset(300, 120)
number.TextSize = 96
number.Font = Enum.Font.GothamBlack
number.Text = ""
local leave = button("Leave", "LOBBY", Color3.fromRGB(40, 46, 58), UDim2.fromOffset(90, 36), 15)
leave.AnchorPoint = Vector2.new(1, 0)
leave.Position = UDim2.new(1, -12, 0, 64)

local black = Instance.new("Frame")
black.Name = "Black"
black.Size = UDim2.fromScale(1, 1)
black.BackgroundColor3 = Color3.new(0, 0, 0)
black.BackgroundTransparency = 1
black.BorderSizePixel = 0
black.ZIndex = 100
black.Parent = gui
gui.Parent = player:WaitForChild("PlayerGui")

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
	controls.Enabled = onIce and not menu
	join.Visible = not onIce and Screens.current() == ""
	count.Visible = join.Visible
	for _, b in side do
		b.Visible = join.Visible and not player:GetAttribute("JoinAt")
	end
	hint.Visible = onIce and not UserInputService.TouchEnabled
	leave.Visible = onIce and UserInputService.TouchEnabled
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
		if number.Text ~= "" then
			number.Text = ""
			join.Text = "PLAY"
			join.BackgroundColor3 = JOIN_COLOR
		end
		return
	end
	local left = joinAt - workspace:GetServerTimeNow()
	number.Text = tostring(math.max(1, math.ceil(left)))
	join.Text = "CANCEL"
	join.BackgroundColor3 = CANCEL_COLOR
	if left <= FADE_OUT and not covered then
		covered = true
		cover(true)
	end
end)
leave.Activated:Connect(goBack)
UserInputService.InputBegan:Connect(function(input, processed)
	if input.KeyCode == LEAVE_KEY and not processed and not UserInputService:GetFocusedTextBox() and player:GetAttribute("MenuOpen") ~= true then
		goBack()
	end
end)

player:GetAttributeChangedSignal("OnIce"):Connect(function()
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
