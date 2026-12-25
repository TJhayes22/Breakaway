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
local Kit = require(script.Parent:WaitForChild("Kit"))

local match = ReplicatedStorage:WaitForChild("Match")
local joinPractice = ReplicatedStorage:WaitForChild("JoinPractice") :: RemoteFunction
local W, H = 960, 548

local update: () -> ()
local _, panel = Kit.window("Play", "PLAY", W, H, function()
	update()
end)

-- Left: ways to play.
local LEFT, LW = 32, 392
local go = Kit.button(panel, "JumpIn", "", 10, LEFT, 92, LW, 150, Kit.Blue, { cut = 20 })
Kit.title(go, "Name", "JUMP IN", 36, 28, 36, LW - 50, Kit.White)
Kit.text(go, "About", "Pick a team and a position", 19, 30, 86, LW - 50, Kit.Pale)
go.Activated:Connect(function()
	Screens.open("Spots")
end)
-- A smaller card. Returns the line under its name.
local function card(name: string, title: string, about: string, y: number): (TextButton, TextLabel)
	local b = Kit.button(panel, name, "", 10, LEFT, y, LW, 78, Kit.Ice, { cut = 15 })
	Kit.title(b, "Name", title, 18, 24, 14, LW - 44)
	return b, Kit.text(b, "About", about, 17, 24, 41, LW - 44, Kit.Gray)
end
card("SwitchServer", "SWITCH SERVER", "Join a random game or pick one", 256).Activated:Connect(function()
	Screens.open("Servers")
end)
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
local function private(kind: string, title: string, about: string, y: number)
	local b, line = card(kind, title, about, y)
	goesTo(kind, b, line, "Play")
end
private("Practice", "PRACTICE RINK", "Your own private rink. Invite friends", 346)
private("Tutorial", "TUTORIAL", "New here? Learn the basics", 436)

-- The practice area's question.
do
	local OW = 560
	local _, offer = Kit.window("PracticeOffer", "PRACTICE RINK", OW, 224)
	local about = Kit.text(offer, "About", "Go to your own private rink? You can invite friends.", 19, 32, 78, OW - 64, Kit.Gray)
	goesTo("Practice", Kit.button(offer, "Go", "GO TO THE RINK", 19, 32, 128, 310, 66, Kit.Blue, { cut = 15 }), about, "PracticeOffer")
	Kit.button(offer, "Stay", "NOT NOW", 16, 356, 128, OW - 388, 66, Kit.Ice, { cut = 15 }, Kit.Ink).Activated:Connect(function()
		Screens.close("PracticeOffer")
	end)
end

-- Right: who's playing.
local RIGHT, RW = 456, W - 456 - 32
local scores = Kit.plate(panel, "Scores", RIGHT, 92, RW, 150, Kit.Ink, { cut = 20 })
local homeScore = Kit.title(scores, "Home", "", 62, 30, 38, 120, Kit.White, Kit.Middle)
local awayScore = Kit.title(scores, "Away", "", 62, RW - 150, 38, 120, Kit.White, Kit.Middle)
local status = Kit.text(scores, "Status", "", 17, 20, 30, RW - 40, Kit.Pale, Kit.Middle)
local clock = Kit.title(scores, "Clock", "", 30, 140, 58, RW - 280, Kit.White, Kit.Middle)
for i, color in { Kit.GlowBlue, Kit.GlowRed } do
	Kit.ticks(scores, RW / 2 - 45 + (i - 1) * 50, 112, 4, 12, color)
end
local rows: { [string]: { [string]: TextLabel } } = {}
local TW = (RW - 20) / 2
for i, team in { "Home", "Away" } do
	local x = RIGHT + (i - 1) * (TW + 20)
	local bar = Kit.plate(panel, team, x, 258, TW, 38, if i == 1 then Kit.Blue else Kit.Red, { slant = 11 })
	Kit.title(bar, "Name", string.upper(team), 16, 24, 7, TW - 40, Kit.White)
	rows[team] = {}
	for k, position in TeamSlots.Order do
		local y = 302 + (k - 1) * 42
		Kit.title(panel, team .. position, position, 14, x + 6, y + 9, 44, Kit.Gray)
		rows[team][position] = Kit.text(panel, team .. position .. "Name", "", 19, x + 56, y + 7, TW - 62)
		Kit.bar(panel, "Line", x, y + 41, TW, 1, Kit.Line)
	end
end
Kit.title(panel, "LobbyHead", "IN THE LOBBY", 13, RIGHT + 6, 446, 300, Kit.Gray)
local lobby = Kit.text(panel, "Lobby", "", 18, RIGHT + 6, 468, RW - 12)
lobby.Size = UDim2.fromOffset(RW - 12, 48)
lobby.TextWrapped = true
lobby.TextYAlignment = Enum.TextYAlignment.Top

local STATES = { Goal = "Goal!", Replay = "Goal!", Intermission = "Intermission", Shootout = "Shootout", End = "Final" }

update = function()
	local slots = TeamSlots.read()
	for team, list in rows do
		for position, l in list do
			local who = slots[team].taken[position]
			l.Text = who or "Open spot"
			l.TextColor3 = if who then Kit.Ink else Kit.Gray
		end
	end
	local state = match:GetAttribute("State")
	if state == "Waiting" or state == nil then
		homeScore.Text, awayScore.Text = "-", "-"
		clock.Text = "WAITING"
		status.Text = if slots.Home.count + slots.Away.count > 0 then "Needs one more player" else "Nobody on the ice yet"
	else
		homeScore.Text = tostring(match:GetAttribute("HomeScore") or 0)
		awayScore.Text = tostring(match:GetAttribute("AwayScore") or 0)
		local ends = (match:GetAttribute("ClockEndsAt") :: number?) or 0
		local left = if ends > 0 then ends - workspace:GetServerTimeNow() else (match:GetAttribute("ClockLeft") :: number?) or 0
		local sec = math.max(0, math.ceil(left))
		status.Text = STATES[state] or string.format("Period %d of %d", match:GetAttribute("Period") or 1, Config.Match.Periods)
		clock.Text = string.format("%d:%02d", sec // 60, sec % 60)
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
