--!strict
-- PlayScreen (client only; "Play" in Screens): what the PLAY button opens (docs/LOBBY_PLAN.md
-- §6). On the left, the ways to play: jump in here now, a private practice rink on its own
-- server (§14), switching to another public server (§15) and the tutorial (§16). On the right, who's playing: the
-- score, both teams and who's in the lobby.
-- Also "PracticeOffer" in Screens: the lobby's practice area asks if you want to go to that rink
-- (LobbyController opens it).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local TeamSlots = require(ReplicatedStorage.TeamSlots)
local Screens = require(script.Parent:WaitForChild("Screens"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local match = ReplicatedStorage:WaitForChild("Match")
local joinPractice = ReplicatedStorage:WaitForChild("JoinPractice") :: RemoteFunction
local W, H = 740, 476

local update: () -> ()
local _, panel = Ui.screen("Play", "PLAY", W, H, function()
	update()
end)

-- Left: ways to play.
local go = Ui.button(panel, "JumpIn", "", 26, 24, 64, 300, 150, Ui.Go)
Ui.text(go, "Name", "JUMP IN NOW", 26, 20, 40, 260)
Ui.text(go, "About", "Pick a team and a position", 15, 20, 78, 260, Color3.fromRGB(205, 225, 255))
go.Activated:Connect(function()
	Screens.open("Spots")
end)
do
	local card = Ui.button(panel, "SwitchServer", "", 17, 24, 226, 300, 66, Ui.Mid)
	Ui.text(card, "Name", "SWITCH SERVER", 17, 20, 10, 260)
	Ui.text(card, "About", "Join a random game or pick one", 13, 20, 36, 260, Ui.Gray)
	card.Activated:Connect(function()
		Screens.open("Servers")
	end)
end
-- Makes `button`, on `screen`, take you to a private server of your own. `about` shows why not.
local function goesTo(kind: string, button: TextButton, about: TextLabel, screen: string)
	local ABOUT = about.Text
	local asking = false
	button.Activated:Connect(function()
		if asking then
			return
		end
		asking = true
		local ok, answer = pcall(joinPractice.InvokeServer, joinPractice, kind)
		if ok and answer.ok then
			Screens.close(screen)
		else
			about.Text = if ok then tostring(answer.message) else "That didn't work, try again."
			task.delay(3, function()
				about.Text = ABOUT
			end)
		end
		asking = false
	end)
end
local function private(kind: string, title: string, ABOUT: string, y: number)
	local card = Ui.button(panel, kind, "", 17, 24, y, 300, 66, Ui.Mid)
	Ui.text(card, "Name", title, 17, 20, 10, 260)
	goesTo(kind, card, Ui.text(card, "About", ABOUT, 13, 20, 36, 260, Ui.Gray), "Play")
end
private("Practice", "PRACTICE RINK", "Your own private rink. Invite friends", 302)
private("Tutorial", "TUTORIAL", "New here? Learn the basics", 378)

-- The practice area's question.
do
	local OW = 460
	local _, offer = Ui.screen("PracticeOffer", "PRACTICE RINK", OW, 198)
	local about = Ui.text(offer, "About", "Go to your own private rink? You can invite friends.", 15, 24, 60, OW - 48, Ui.Gray)
	goesTo("Practice", Ui.button(offer, "Go", "GO TO THE RINK", 20, 24, 108, 262, 64, Ui.Go), about, "PracticeOffer")
	Ui.button(offer, "Stay", "NOT NOW", 17, 298, 108, OW - 322, 64, Ui.Mid).Activated:Connect(function()
		Screens.close("PracticeOffer")
	end)
end

-- Right: who's playing.
local side = Ui.box(panel, "Who", 344, 64, W - 368, H - 98, Ui.Low, 8)
local SW = W - 368
local status = Ui.text(side, "Status", "", 16, 16, 12, SW - 32, Ui.Gray, Ui.Middle)
local score = Ui.text(side, "Score", "", 34, 16, 34, SW - 32, nil, Ui.Middle)
local rows: { [string]: { [string]: TextLabel } } = {}
for i, team in { "Home", "Away" } do
	local x = if i == 1 then 16 else SW / 2 + 8
	local color = if i == 1 then Ui.Home else Ui.Away
	Ui.text(side, team, string.upper(team), 16, x, 88, SW / 2 - 24, color)
	rows[team] = {}
	for k, position in TeamSlots.Order do
		local y = 114 + (k - 1) * 28
		Ui.text(side, team .. position, position, 15, x, y, 30, Ui.Gray)
		rows[team][position] = Ui.text(side, team .. position .. "Name", "", 15, x + 32, y, SW / 2 - 56)
	end
end
Ui.text(side, "LobbyHead", "IN THE LOBBY", 13, 16, 212, SW - 32, Ui.Gray)
local lobby = Ui.text(side, "Lobby", "", 15, 16, 232, SW - 32)
lobby.Size = UDim2.fromOffset(SW - 32, 56)
lobby.TextWrapped = true
lobby.TextYAlignment = Enum.TextYAlignment.Top

local STATES = { Goal = "Goal!", Replay = "Goal!", Intermission = "Intermission", Shootout = "Shootout", End = "Final" }

update = function()
	local slots = TeamSlots.read()
	for team, list in rows do
		for position, l in list do
			local who = slots[team].taken[position]
			l.Text = who or "open"
			l.TextColor3 = if who then Ui.White else Color3.fromRGB(105, 114, 130)
		end
	end
	local state = match:GetAttribute("State")
	if state == "Waiting" or state == nil then
		score.Text = "- : -"
		status.Text = if slots.Home.count + slots.Away.count > 0 then "Warming up: needs one more player" else "Nobody on the ice yet"
	else
		score.Text = string.format("%d : %d", match:GetAttribute("HomeScore") or 0, match:GetAttribute("AwayScore") or 0)
		local ends = (match:GetAttribute("ClockEndsAt") :: number?) or 0
		local left = if ends > 0 then ends - workspace:GetServerTimeNow() else (match:GetAttribute("ClockLeft") :: number?) or 0
		local sec = math.max(0, math.ceil(left))
		status.Text = STATES[state] or string.format("Period %d of %d   %d:%02d", match:GetAttribute("Period") or 1, Config.Match.Periods, sec // 60, sec % 60)
	end
	local names = {}
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("OnIce") ~= true then
			table.insert(names, p.DisplayName)
		end
	end
	lobby.Text = if #names > 0 then table.concat(names, ", ") else "Nobody"
end

return nil
