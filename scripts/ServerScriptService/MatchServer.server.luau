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
--   LastScorer, LastAssist1, LastAssist2   names for the last goal ("" = none)
--   LastOwnGoal  true when the last goal had no attacking skater to credit
--
-- Scorers and assists (docs/MATCH_PLAN.md §9): the simulation reports whose stick last pushed
-- the puck each step; we keep the skaters who touched it since the faceoff, in order. On a
-- goal the scorer is the last attacking skater on that list (a defender's later touch, as on
-- an own goal, doesn't take it away). Assists are up to two other attacking skaters before
-- the scorer; the first defender touch before the scorer ends the search. Goalies (models
-- with a Goalie attribute) aren't credited. Per-skater totals live in the folder
-- ReplicatedStorage.Match.Stats: one Configuration per skater (name = key "u<UserId>" or
-- "b<bot name>") with attributes Name, Team, Goals, Assists, Left. Cleared at match start.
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

local Players = game:GetService("Players")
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
local statsFolder = Instance.new("Folder")
statsFolder.Name = "Stats"
statsFolder.Parent = match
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

---------------------------------------------------------------------------------------------
-- Stats: goals and assists per skater, this match

local function skaterKey(model: Model): string
	local userId = model:GetAttribute("UserId")
	return if typeof(userId) == "number" then "u" .. userId else "b" .. model.Name
end

local function displayName(model: Model): string
	local userId = model:GetAttribute("UserId")
	local player = if typeof(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
	return if player then player.DisplayName else model.Name
end

local function isCredited(model: Model): boolean
	local team = model:GetAttribute("Team")
	return (team == "Home" or team == "Away") and model:GetAttribute("Goalie") ~= true
end

-- The skater's row, made on first use.
local function statRow(model: Model): Configuration
	local key = skaterKey(model)
	local row = statsFolder:FindFirstChild(key) :: Configuration?
	if not row then
		local new = Instance.new("Configuration")
		new.Name = key
		new:SetAttribute("Goals", 0)
		new:SetAttribute("Assists", 0)
		new.Parent = statsFolder
		row = new
	end
	local r = row :: Configuration
	r:SetAttribute("Name", displayName(model))
	r:SetAttribute("Team", model:GetAttribute("Team"))
	r:SetAttribute("Left", not model:IsDescendantOf(workspace)) -- credited after leaving
	return r
end

local function resetStats()
	statsFolder:ClearAllChildren()
	for _, m in skaters() do
		if isCredited(m) then
			statRow(m)
		end
	end
end

skaterFolder.ChildRemoved:Connect(function(child)
	if child:IsA("Model") then
		local row = statsFolder:FindFirstChild(skaterKey(child))
		if row then
			row:SetAttribute("Left", true)
		end
	end
end)

-- Touch log since the last faceoff: skaters in the order their sticks touched the puck, one
-- entry per change of toucher (a carry touches it every step).
type Touch = { model: Model, key: string, team: string }
local touches: { Touch } = {}

local function logTouch(model: Model)
	if not isCredited(model) then
		return
	end
	local key = skaterKey(model)
	local last = touches[#touches]
	if last and last.key == key then
		return
	end
	table.insert(touches, { model = model, key = key, team = model:GetAttribute("Team") :: string })
end

-- Scorer and assists for a goal by `team` (see the header). Returns nil for the scorer when no
-- attacking skater touched the puck since the faceoff (an own goal with nobody to credit).
local function creditGoal(team: string): (Touch?, { Touch })
	local i = #touches
	while i >= 1 and touches[i].team ~= team do
		i -= 1
	end
	local assists: { Touch } = {}
	if i < 1 then
		return nil, assists
	end
	local scorer = touches[i]
	for j = i - 1, 1, -1 do
		local t = touches[j]
		if t.team ~= team or #assists >= 2 then
			break
		end
		if t.key ~= scorer.key and (assists[1] == nil or assists[1].key ~= t.key) then
			table.insert(assists, t)
		end
	end
	return scorer, assists
end

local function addStat(t: Touch, attrName: string)
	local row = statRow(t.model)
	row:SetAttribute(attrName, ((row:GetAttribute(attrName) :: number?) or 0) + 1)
end

local function recordGoal(team: string)
	local scorer, assists = creditGoal(team)
	match:SetAttribute("LastOwnGoal", scorer == nil)
	match:SetAttribute("LastScorer", if scorer then displayName(scorer.model) else "")
	match:SetAttribute("LastAssist1", if assists[1] then displayName(assists[1].model) else "")
	match:SetAttribute("LastAssist2", if assists[2] then displayName(assists[2].model) else "")
	if scorer then
		addStat(scorer, "Goals")
		for _, a in assists do
			addStat(a, "Assists")
		end
	end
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
		if isCredited(model) then
			statRow(model)
		end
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
	table.clear(touches)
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
	match:SetAttribute("LastScorer", "")
	match:SetAttribute("LastAssist1", "")
	match:SetAttribute("LastAssist2", "")
	match:SetAttribute("LastOwnGoal", false)
	resetStats()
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

-- Goal check and touch log, inside the server's simulation step: only records which net the
-- puck is in and who touched it. Goal 1 (east, +X) is Away's net, so Home scored; goal 2
-- (west) is Home's net. The touch is logged before the goal check, so a stick that knocks the
-- puck in on the same step gets the credit.
local pendingGoal: string? = nil
Simulation.SetServerStepHook(function(p: BasePart?, toucher: Model?)
	if state == "Live" and toucher and not pendingGoal then
		logTouch(toucher)
	end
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
			recordGoal(team)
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
