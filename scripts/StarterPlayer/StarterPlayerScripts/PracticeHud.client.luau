--!strict
-- PracticeHud (client only): the practice rink's keys along the top of the screen, where the
-- score is in a match (docs/LOBBY_PLAN.md §14). R (a new puck) is handled by the simulation like
-- every skating input; T (line up the pucks) and G (goalies in or out) ask the server
-- (ReplicatedStorage.PracticeCommand, PracticeRink). I opens Roblox's window to invite friends;
-- the invite carries this private server's id, which brings them here (ServerScriptService.Travel).
-- T, G and I can also be tapped or clicked, and on touch screens R too.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent:WaitForChild("Kit"))
local Settings = require(script.Parent:WaitForChild("Settings"))
local TopRow = require(script.Parent:WaitForChild("TopRow"))
local TouchControls = require(script.Parent:WaitForChild("TouchControls"))

local player = Players.LocalPlayer
local practice = ReplicatedStorage:WaitForChild("Practice")
local command = ReplicatedStorage:WaitForChild("PracticeCommand") :: RemoteEvent

local gui = Kit.screenGui("PracticeHud", 10)
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local W, GAP = 182, 10
local bar = Kit.group(gui, "Bar", 0, 0, 4 * W + 3 * GAP, 44)
Kit.fit(bar, 0.54, 1.1)
TopRow.seat(bar, 8)

local function ask(what: string)
	if gui.Enabled and player:GetAttribute("MenuOpen") ~= true then
		command:FireServer(what)
	end
end

-- The invite window. The mouse is free and the skater rests while it's open (MenuOpen); I again
-- also ends that, in case Roblox never says the window closed.
local inviting = false
local inviteText: TextLabel
local function inviteDone()
	if inviting then
		inviting = false
		player:SetAttribute("MenuOpen", false)
	end
end
SocialService.GameInvitePromptClosed:Connect(inviteDone)
local function invite()
	if inviting then
		inviteDone()
		return
	end
	local id = practice:GetAttribute("ServerId")
	if not gui.Enabled or player:GetAttribute("MenuOpen") == true or typeof(id) ~= "string" then
		return
	end
	inviting = true
	player:SetAttribute("MenuOpen", true)
	local ok, can = pcall(SocialService.CanSendGameInviteAsync, SocialService, player)
	if ok and can and inviting then
		local options = Instance.new("ExperienceInviteOptions")
		options.PromptMessage = "Invite friends to your rink!"
		options.LaunchData = id
		ok = pcall(SocialService.PromptGameInvite, SocialService, player, options)
	end
	if not (ok and can) then
		inviteDone()
		inviteText.Text = "Can't invite now"
		task.delay(3, function()
			inviteText.Text = "Invite friends"
		end)
	end
end

local caps: { [string]: TextLabel } = {}
local abouts: { [string]: TextLabel } = {}
local chips: { TextButton } = {}
local function chip(i: number, id: string, text: string, what: string?): TextLabel
	local b = Kit.button(bar, id, "", 14, (i - 1) * (W + GAP), 0, W, 44, Kit.White, { cut = 10, edge = Kit.Line })
	b.Active = what ~= nil
	chips[i] = b
	caps[id] = Kit.key(b, Settings.label(id), 10, 8, 30):FindFirstChild("Label") :: TextLabel
	if what then
		b.Activated:Connect(function()
			if what == "Invite" then
				invite()
			elseif what == "Puck" then
				TouchControls.tap("ResetPuck") -- only does something while the touch controls are there
			else
				ask(what)
			end
		end)
	end
	abouts[id] = Kit.text(b, "About", text, 18, 50, 8, W - 58)
	return abouts[id]
end
chip(1, "Puck", "New puck", "Puck")
chip(2, "LineUp", "Line up pucks", "LineUp")
local goalies = chip(3, "Goalies", "", "Goalies")
inviteText = chip(4, "Invite", "Invite friends", "Invite")
Settings.Changed:Connect(function()
	for id, label in caps do
		label.Text = Settings.label(id)
	end
end)

-- No key names on touch screens.
local function device()
	local touch = TouchControls.usingTouch()
	for id, about in abouts do
		(caps[id].Parent :: Frame).Visible = not touch
		about.Position = UDim2.fromOffset(if touch then 8 else 50, 8)
		about.Size = UDim2.fromOffset(if touch then W - 16 else W - 58, 26)
		about.TextXAlignment = if touch then Kit.Middle else Kit.Left
	end
end
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(device)
device()

-- On phones two rows of two: that fits between the round buttons and LOBBY.
local function arrange()
	local perRow = if gui.AbsoluteSize.X < 1000 then 2 else 4
	for i, b in chips do
		b.Position = UDim2.fromOffset(((i - 1) % perRow) * (W + GAP), (i - 1) // perRow * (44 + GAP))
	end
	local rows = 4 / perRow
	bar.Size = UDim2.fromOffset(perRow * W + (perRow - 1) * GAP, rows * 44 + (rows - 1) * GAP)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(arrange)
arrange()

local function refresh()
	gui.Enabled = practice:GetAttribute("On") == true and player:GetAttribute("OnIce") == true
	local on = practice:GetAttribute("Goalies") == true
	goalies.Text = if on then "Goalies: on" else "Goalies: off"
	goalies.TextColor3 = if on then Kit.Blue else Kit.Ink
end
practice.AttributeChanged:Connect(refresh)
player:GetAttributeChangedSignal("OnIce"):Connect(refresh)
refresh()

UserInputService.InputBegan:Connect(function(input, processed)
	if processed or UserInputService:GetFocusedTextBox() then
		return
	end
	if Settings.matches(input, "LineUp") then
		ask("LineUp")
	elseif Settings.matches(input, "Goalies") then
		ask("Goalies")
	elseif Settings.matches(input, "Invite") then
		invite()
	end
end)
