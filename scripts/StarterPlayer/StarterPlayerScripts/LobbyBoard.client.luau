--!strict
-- LobbyBoard: fills in the small score board over the lobby's window (built by
-- ServerStorage.LobbySections). Display only, from the same ReplicatedStorage.Match attributes as
-- MatchHud and ArenaScoreboard, so they all agree.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local match = ReplicatedStorage:WaitForChild("Match")
local board = workspace:WaitForChild("Lobby"):WaitForChild("GameBoardArt", 30)
if not board then
	return
end
local art = board:WaitForChild("Art")
local homeScore = art:WaitForChild("Home"):WaitForChild("Score") :: TextLabel
local awayScore = art:WaitForChild("Away"):WaitForChild("Score") :: TextLabel
local clock = art:WaitForChild("Clock") :: TextLabel
local status = art:WaitForChild("Status") :: TextLabel

local function number(name: string): number
	local v = match:GetAttribute(name)
	return if typeof(v) == "number" then v else 0
end

while true do
	local t = workspace:GetServerTimeNow()
	local state = match:GetAttribute("State") or "Waiting"
	local left: number
	if state == "Shootout" then
		left = if match:GetAttribute("SOPhase") == "Attempt" then number("StateEndsAt") - t else 0
	else
		local endsAt = number("ClockEndsAt")
		left = if endsAt > 0 then endsAt - t else number("ClockLeft")
	end
	local sec = math.clamp(math.ceil(left - 1e-3), 0, 599)
	homeScore.Text = tostring(number("HomeScore"))
	awayScore.Text = tostring(number("AwayScore"))
	clock.Text = if state == "Waiting" then "--" else string.format("%d:%02d", sec // 60, sec % 60)
	status.Text = if state == "Waiting"
		then "WAITING FOR PLAYERS"
		elseif state == "Goal" then "GOAL!"
		elseif state == "Shootout" then "SHOOTOUT"
		else "PERIOD " .. number("Period")
	task.wait(0.1)
end
