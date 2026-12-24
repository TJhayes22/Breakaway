--!strict
-- PracticeHud (client only): the practice rink's keys along the top of the screen, where the
-- score is in a match (docs/LOBBY_PLAN.md §14). R (a new puck) is handled by the simulation like
-- every skating input; T (line up the pucks) and G (goalies in or out) ask the server
-- (ReplicatedStorage.PracticeCommand, PracticeRink). I opens Roblox's window to invite friends;
-- the invite carries this private server's id, which brings them here (ServerScriptService.Travel).
-- T, G and I can also be tapped.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")
local UserInputService = game:GetService("UserInputService")

local Ui = require(script.Parent:WaitForChild("Ui"))

local player = Players.LocalPlayer
local practice = ReplicatedStorage:WaitForChild("Practice")
local command = ReplicatedStorage:WaitForChild("PracticeCommand") :: RemoteEvent

local gui = Instance.new("ScreenGui")
gui.Name = "PracticeHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 10
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local W, GAP = 170, 8
local bar = Ui.box(gui, "Bar", 0, 12, 4 * W + 5 * GAP, 46, Ui.Dark, 10)
bar.AnchorPoint = Vector2.new(0.5, 0)
bar.Position = UDim2.new(0.5, 0, 0, 12)
bar.BackgroundTransparency = 0.25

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

local function chip(i: number, key: string, text: string, what: string?): TextLabel
	local b = Ui.button(bar, key, "", 14, GAP + (i - 1) * (W + GAP), 7, W, 32, Ui.Low)
	b.AutoButtonColor = what ~= nil
	local cap = Ui.box(b, "Key", 5, 5, 26, 22, Ui.Mid, 5)
	Ui.text(cap, "Label", key, 14, 0, 1, 26, nil, Ui.Middle)
	if what then
		b.Activated:Connect(function()
			if what == "Invite" then
				invite()
			else
				ask(what)
			end
		end)
	end
	return Ui.text(b, "About", text, 14, 40, 6, W - 44)
end
chip(1, "R", "New puck")
chip(2, "T", "Line up pucks", "LineUp")
local goalies = chip(3, "G", "", "Goalies")
inviteText = chip(4, "I", "Invite friends", "Invite")

local function refresh()
	gui.Enabled = practice:GetAttribute("On") == true and player:GetAttribute("OnIce") == true
	local on = practice:GetAttribute("Goalies") == true
	goalies.Text = if on then "Goalies: on" else "Goalies: off"
	goalies.TextColor3 = if on then Ui.Home else Ui.White
end
practice.AttributeChanged:Connect(refresh)
player:GetAttributeChangedSignal("OnIce"):Connect(refresh)
refresh()

UserInputService.InputBegan:Connect(function(input, processed)
	if processed or UserInputService:GetFocusedTextBox() then
		return
	end
	if input.KeyCode == Enum.KeyCode.T then
		ask("LineUp")
	elseif input.KeyCode == Enum.KeyCode.G then
		ask("Goalies")
	elseif input.KeyCode == Enum.KeyCode.I then
		invite()
	end
end)
