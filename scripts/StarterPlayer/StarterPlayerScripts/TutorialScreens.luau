--!strict
-- TutorialScreens (client only): the tutorial's two windows (docs/LOBBY_PLAN.md §16).
--   * "TutorialOffer" in Screens: asks a new player in the lobby, once (PlayerSetup decides: the
--     player attribute TutorialOffer). Closing it is a no.
--   * "TutorialEnd": after the last step, where to next. The mouse is free while it's open.
-- It also opens the team and position picker for someone who chose JUMP IN there and has just
-- arrived in a lobby (player attribute PickSpot).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Screens = require(script.Parent:WaitForChild("Screens"))
local Kit = require(script.Parent:WaitForChild("Kit"))

local player = Players.LocalPlayer
local state = ReplicatedStorage:WaitForChild("Tutorial")
local joinPractice = ReplicatedStorage:WaitForChild("JoinPractice") :: RemoteFunction
local skipOffer = ReplicatedStorage:WaitForChild("TutorialSkipOffer") :: RemoteEvent
local after = ReplicatedStorage:WaitForChild("TutorialNext") :: RemoteEvent

local W, H = 580, 240

-- Asking a new player.
local going = false
local _, offer = Kit.window("TutorialOffer", "NEW HERE?", W, H, nil, nil, function()
	if not going then
		skipOffer:FireServer()
	end
end)
Kit.text(offer, "About", "Learn to skate, pass and shoot in about 2 minutes.", 19, 32, 76, W - 64, Kit.Gray)
local yes = Kit.button(offer, "Play", "PLAY TUTORIAL", 19, 32, 116, 330, 66, Kit.Blue, { cut = 15 })
local no = Kit.button(offer, "Skip", "SKIP", 16, 376, 116, W - 408, 66, Kit.Ice, { cut = 15 }, Kit.Ink)
Kit.text(offer, "Later", "It's always under PLAY.", 16, 34, 194, W - 90, Kit.Gray)
yes.Activated:Connect(function()
	if going then
		return
	end
	going = true
	pcall(joinPractice.InvokeServer, joinPractice, "Tutorial")
	Screens.close("TutorialOffer")
	going = false
end)
no.Activated:Connect(function()
	Screens.close("TutorialOffer")
end)

-- Opens a lobby screen as soon as nothing else is in the way, and only once: right after an
-- answer the attribute is still there for a moment.
local opened: { [string]: boolean } = {}
local function openWhenFree(attribute: string, name: string)
	while player:GetAttribute(attribute) and not opened[name] do
		if player:GetAttribute("OnIce") ~= true and player.Character and Screens.current() == "" and not player:GetAttribute("JoinAt") and not player:GetAttribute("Travel") then
			Screens.open(name)
			opened[name] = Screens.current() == name
		end
		task.wait(0.2)
	end
end
local function follow(attribute: string, name: string)
	player:GetAttributeChangedSignal(attribute):Connect(function()
		openWhenFree(attribute, name)
	end)
	task.spawn(openWhenFree, attribute, name)
end
follow("TutorialOffer", "TutorialOffer")
follow("PickSpot", "Spots")

-- The end.
local _, done = Kit.window("TutorialEnd", "YOU'RE READY!", W, H, nil, function()
	player:SetAttribute("MenuOpen", true)
end, function()
	player:SetAttribute("MenuOpen", false)
end)
Kit.text(done, "About", "Jump into a game, or practice on your own rink first.", 19, 32, 76, W - 64, Kit.Gray)
local jump = Kit.button(done, "JumpIn", "JUMP IN", 20, 32, 116, 250, 66, Kit.Blue, { cut = 15 })
local rink = Kit.button(done, "Practice", "PRACTICE RINK", 16, 296, 116, W - 328, 66, Kit.Ice, { cut = 15 }, Kit.Ink)
Kit.text(done, "More", "Sprint, jump and more: H shows all the controls.", 16, 34, 194, W - 90, Kit.Gray)
for button, where in { [jump] = "JumpIn", [rink] = "Practice" } do
	button.Activated:Connect(function()
		after:FireServer(where)
		Screens.close("TutorialEnd")
	end)
end
local ended = false
local function checkEnd()
	if not ended and state:GetAttribute("Phase") == "End" then
		ended = true
		Screens.open("TutorialEnd")
	end
end
state:GetAttributeChangedSignal("Phase"):Connect(checkEnd)
checkEnd()

return nil
