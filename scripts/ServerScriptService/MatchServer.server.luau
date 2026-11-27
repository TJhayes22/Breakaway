--!strict
-- MatchServer: teams, the match flow, goals and faceoffs (docs/MATCH_PLAN.md stage 1).
--
-- The server alone decides the score, the clock and the state. Everything clients show comes
-- from attributes on ReplicatedStorage.Match (a plain replicated object; a client changing
-- its own copy changes nothing here):
--   State        "Waiting" | "Faceoff" | "Live" | "Goal" | "Intermission" | "End"
--   Period       1..Config.Match.Periods (0 while waiting)
--   HomeScore, AwayScore
--   ClockLeft    seconds left in the period while the clock is stopped
--   ClockEndsAt  server time (workspace:GetServerTimeNow) the period ends while it runs, else 0
--   StateEndsAt  server time the current timed state ends (countdown, celebration, break), else 0
--   LastGoal     "Home" | "Away" | "" (the team that scored last)
--   Winner       "Home" | "Away" | "Tie" | "" (set at the end)
--
-- Flow: Waiting -> Faceoff -> Live -> Goal -> Faceoff -> ... -> (clock 0) Intermission ->
-- Faceoff -> ... -> End -> Waiting. A tie after the last period would go to the penalty
-- shootout (stage 3); until that exists the match ends as a tie.
--
-- Teams: every skater model in workspace.Skaters (players and bots) gets a "Team" attribute,
-- the smaller team first, and its body takes the team color. A match needs at least one
-- skater on each team; if a team empties, the match is called off and we go back to Waiting.
--
-- Only the goal check runs inside the simulation (a read-only hook, Simulation.SetServerStepHook).
-- The rest runs on Heartbeat: teleports, attributes and timers.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Config)
local Simulation = require(ReplicatedStorage.Simulation)
local PuckGoal = require(ReplicatedStorage.Simulation.PuckGoal)
local PuckSim = require(ReplicatedStorage.Simulation.PuckSim)
local SkaterFactory = require(script.Parent.SkaterFactory)

local skaterFolder = workspace:WaitForChild("Skaters")
local puck = workspace:WaitForChild("Puck") :: BasePart

local match = Instance.new("Configuration")
match.Name = "Match"

local function now(): number
	return workspace:GetServerTimeNow()
end

-- The state, mirrored into the Match attributes as it changes.
local state = "Waiting"
local stateEndsAt = 0 -- server time; 0 = not a timed state
local clockLeft = 0 -- period seconds left (while the clock is stopped)
local clockEndsAt = 0 -- server time the period ends (while the clock runs)
local period = 0
local score: { [string]: number } = { Home = 0, Away = 0 }

local function publish()
	match:SetAttribute("State", state)
	match:SetAttribute("Period", period)
	match:SetAttribute("HomeScore", score.Home)
	match:SetAttribute("AwayScore", score.Away)
	match:SetAttribute("ClockLeft", clockLeft)
	match:SetAttribute("ClockEndsAt", clockEndsAt)
	match:SetAttribute("StateEndsAt", stateEndsAt)
end

match:SetAttribute("LastGoal", "")
match:SetAttribute("Winner", "")
publish()
match.Parent = ReplicatedStorage
puck:SetAttribute("Practice", true)
puck:SetAttribute("FaceoffFrames", 0)

---------------------------------------------------------------------------------------------
-- Teams

local function skaters(): { Model }
	local list = {}
	for _, m in skaterFolder:GetChildren() do
		if m:IsA("Model") and m:FindFirstChild("Root") then
			table.insert(list, m)
		end
	end
	-- Fixed order, so faceoff spots are handed out the same way every time.
	table.sort(list, function(a, b)
		return a.Name < b.Name
	end)
	return list
end

local function teamCounts(): (number, number)
	local home, away = 0, 0
	for _, m in skaters() do
		local team = m:GetAttribute("Team")
		if team == "Home" then
			home += 1
		elseif team == "Away" then
			away += 1
		end
	end
	return home, away
end

-- Home attacks +X, so its skaters face +X (heading -pi/2); Away is mirrored.
local function spotFor(team: string, spot: Vector2): (Vector3, number)
	local side = if team == "Home" then 1 else -1
	return Vector3.new(spot.X * side, SkaterFactory.StandY, spot.Y * side), -side * math.pi / 2
end

local function joinedMidMatch(model: Model, team: string)
	-- Spread late joiners along their own half so two never land inside each other.
	local n = 0
	for _, m in skaters() do
		if m ~= model and m:GetAttribute("Team") == team then
			n += 1
		end
	end
	local spot = Config.Match.JoinSpot + Vector2.new(0, (n % 3 - 1) * 6)
	local pos, heading = spotFor(team, spot)
	SkaterFactory.place(model, pos, heading)
end

local function assignTeam(model: Model)
	local root = model:WaitForChild("Root", 10) :: BasePart?
	if not root or not model.Parent then
		return
	end
	local team = model:GetAttribute("Team")
	if team ~= "Home" and team ~= "Away" then
		local home, away = teamCounts()
		team = if home <= away then "Home" else "Away"
		if math.min(home, away) >= Config.Match.MaxPerTeam then
			-- More than 6 people in one server: no matchmaking yet (Phase 6), so they join the
			-- smaller team anyway.
			warn("[MatchServer] both teams full; adding", model.Name, "to", team)
		end
		model:SetAttribute("Team", team)
	end
	root.Color = Config.Match.TeamColors[team :: string]
	if state ~= "Waiting" then
		joinedMidMatch(model, team :: string)
	end
end

skaterFolder.ChildAdded:Connect(function(child)
	if child:IsA("Model") then
		task.spawn(assignTeam, child)
	end
end)
for _, child in skaterFolder:GetChildren() do
	if child:IsA("Model") then
		task.spawn(assignTeam, child)
	end
end

local function teamsReady(): boolean
	local home, away = teamCounts()
	return home >= 1 and away >= 1
end

---------------------------------------------------------------------------------------------
-- Match flow

local function setState(newState: string, duration: number?)
	state = newState
	stateEndsAt = if duration then now() + duration else 0
	publish()
end

local function stopClock()
	if clockEndsAt > 0 then
		clockLeft = math.max(0, clockEndsAt - now())
		clockEndsAt = 0
	end
end

-- Center-ice faceoff: everyone to their spots, stamina full, the puck on the dot, and the
-- simulation's countdown (puck attribute FaceoffFrames) started. The drop itself happens
-- inside the simulation when the countdown runs out, on every machine at the same step.
local function faceoff()
	stopClock()
	local used: { [string]: number } = { Home = 0, Away = 0 }
	for _, m in skaters() do
		local team = m:GetAttribute("Team")
		if team == "Home" or team == "Away" then
			used[team] += 1
			local spots = Config.Match.FaceoffSpots
			local pos, heading = spotFor(team, spots[math.min(used[team], #spots)])
			SkaterFactory.place(m, pos, heading)
			local root = m:FindFirstChild("Root") :: BasePart
			root:SetAttribute("Stamina", 1)
			root:SetAttribute("StaminaIdle", Config.Skater.StaminaRegenDelay)
		end
	end
	PuckSim.place(puck, Config.Puck.StartPosition)
	puck:SetAttribute("FaceoffFrames", math.round(Config.Match.FaceoffCountdown * 60))
	setState("Faceoff", Config.Match.FaceoffCountdown)
end

local function startMatch()
	score.Home, score.Away = 0, 0
	period = 1
	clockLeft = Config.Match.PeriodLength
	clockEndsAt = 0
	match:SetAttribute("LastGoal", "")
	match:SetAttribute("Winner", "")
	puck:SetAttribute("Practice", false)
	faceoff()
end

local function backToWaiting()
	period = 0
	clockLeft = 0
	clockEndsAt = 0
	puck:SetAttribute("FaceoffFrames", 0)
	puck:SetAttribute("Practice", true)
	setState("Waiting")
end

local function endPeriod()
	clockLeft = 0
	clockEndsAt = 0
	if period < Config.Match.Periods then
		setState("Intermission", Config.Match.IntermissionTime)
		return
	end
	-- Stage 3 adds the penalty shootout for a tie; until then a tie stands.
	local winner = if score.Home > score.Away then "Home" elseif score.Away > score.Home then "Away" else "Tie"
	match:SetAttribute("Winner", winner)
	setState("End", Config.Match.EndScreenTime)
end

-- Goal check, inside the server's simulation step: only records which net the puck is in.
-- Goal 1 (east, +X) is Away's net, so Home scored; goal 2 (west) is Home's net.
local pendingGoal: string? = nil
Simulation.SetServerStepHook(function(p: BasePart?)
	if state == "Live" and p and not pendingGoal then
		local goal = PuckGoal.goalAt(p.Position)
		if goal then
			pendingGoal = if goal == 1 then "Home" else "Away"
		end
	end
end)

RunService.Heartbeat:Connect(function()
	if state ~= "Waiting" and not teamsReady() then
		-- A team emptied: call the match off.
		pendingGoal = nil
		backToWaiting()
		return
	end

	if state == "Waiting" then
		if teamsReady() then
			startMatch()
		end
	elseif state == "Faceoff" then
		-- Live once the simulation has dropped the puck.
		if ((puck:GetAttribute("FaceoffFrames") :: number?) or 0) <= 0 then
			pendingGoal = nil
			clockEndsAt = now() + clockLeft
			setState("Live")
		end
	elseif state == "Live" then
		if pendingGoal then
			local team = pendingGoal
			pendingGoal = nil
			stopClock()
			score[team] += 1
			match:SetAttribute("LastGoal", team)
			setState("Goal", Config.Match.GoalCelebration)
		elseif now() >= clockEndsAt then
			endPeriod()
		end
	elseif state == "Goal" then
		if now() >= stateEndsAt then
			faceoff()
		end
	elseif state == "Intermission" then
		if now() >= stateEndsAt then
			period += 1
			clockLeft = Config.Match.PeriodLength
			faceoff()
		end
	elseif state == "End" then
		if now() >= stateEndsAt then
			backToWaiting()
		end
	end
end)
