--!strict
-- MatchServer: teams, the match flow, goals and faceoffs (docs/MATCH_PLAN.md stage 1).
--
-- The server alone decides the score, the clock and the state. Everything clients show comes
-- from attributes on ReplicatedStorage.Match (a plain replicated object; a client changing
-- its own copy changes nothing here):
--   State        "Waiting" | "Faceoff" | "Live" | "Goal" | "Replay" | "Intermission" | "Shootout" | "End"
--   Period       1..Config.Match.Periods (0 while waiting)
--   HomeScore, AwayScore
--   ClockLeft    seconds left in the period while the clock is stopped
--   ClockEndsAt  server time (workspace:GetServerTimeNow) the period ends while it runs, else 0
--   StateEndsAt  server time the current timed state ends (countdown, celebration, break), else 0
--   LastGoal     "Home" | "Away" | "" (the team that scored last)
--   Winner       "Home" | "Away" | "Tie" | "" (set at the end)
--   LastScorer, LastAssist1, LastAssist2   names for the last goal ("" = none)
--   LastScorerKey  the scorer's row in Stats, for their player card ("" = none)
--   LastEffect   the scorer's goal effect (a GoalCosmetics id); nil = the default
--   LastOwnGoal  true when the last goal had no attacking skater to credit
--   ShootoutWin  true when the match was decided by the shootout (the final score includes
--                the winner's extra goal, Q60)
--   Shootout (docs/MATCH_PLAN.md §16), "" / 0 outside it:
--     SOPhase   "Setup" (countdown) | "Attempt" | "Result"
--     SOHome, SOAway   marks per attempt: "G" goal, "X" no goal (Shootout module)
--     SOTeam, SOShooter, SORound   who is shooting (display name) and the team's attempt number
--     SOResult  "Goal" | "Save" | "Miss" | "Time" (the last attempt's result)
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
-- Faceoff -> ... -> End -> Waiting. A tie after the last period goes to the penalty shootout
-- (stage 3, docs/MATCH_PLAN.md §16): Shootout (Setup -> Attempt -> Result) per attempt; the
-- winning goal gets the usual Goal -> Replay before End (Q61). Everyone but the shooter is
-- parked by the puck's "Shooter" attribute, inside the simulation.
--
-- Teams: players pick a team and position in the lobby (PlayerSetup sets the skater's "Team" and
-- "Position" attributes, see TeamSlots). A skater without them (bots) gets the smaller team and
-- its first free position. The body takes the team color. The center takes the faceoffs; without
-- one, a defenseman does (attribute TakesFaceoff). A match needs at least one
-- skater on each team; if a team empties, the match is called off and we go back to Waiting.
--
-- AI goalies (docs/MATCH_PLAN.md §11): one per team, built here at match start (or always,
-- with Config.Goalie.InPractice, or while the practice rink wants them) as models "Goalie_Home" / "Goalie_Away" with attributes
-- Bot, Goalie, Team and Difficulty, and removed in Waiting. They're placed in their crease at
-- every faceoff, don't count toward team size, and earn no stats. The simulation moves them
-- (Simulation.GoalieSim, on every machine). With Config.Goalie.CreaseStallTime above 0, a puck
-- sitting in a crease that long goes back to a center faceoff (Q52); 0 = off.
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
local GoalieSim = require(ReplicatedStorage.Simulation.GoalieSim)
local TeamSlots = require(ReplicatedStorage.TeamSlots)
local SkaterFactory = require(script.Parent.SkaterFactory)
local Shootout = require(script.Parent.Shootout)
local PracticeRink = require(script.Parent.PracticeRink)
local PuckWatch = require(script.Parent.PuckWatch)
local Rewards = require(script.Parent.Rewards)
local Tutorial = require(script.Parent.Tutorial)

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
puck:SetAttribute("DropHeight", 0)

---------------------------------------------------------------------------------------------
-- Teams

local function isGoalie(m: Instance): boolean
	return m:GetAttribute("Goalie") == true
end

-- Field skaters (players and test bots), not goalies.
local function skaters(): { Model }
	local list = {}
	for _, m in skaterFolder:GetChildren() do
		if m:IsA("Model") and m:FindFirstChild("Root") and not isGoalie(m) then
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

local function addStat(t: Touch, attrName: "Goals" | "Assists")
	local row = statRow(t.model)
	row:SetAttribute(attrName, ((row:GetAttribute(attrName) :: number?) or 0) + 1)
	task.spawn(Rewards.point, t.model:GetAttribute("UserId"), attrName) -- XP
end

-- The goal effect everyone sees (GoalCosmetics): the scorer's, or nil for the default.
local function setEffect(model: Model?)
	match:SetAttribute("LastEffect", if model then model:GetAttribute("GoalEffect") else nil)
end

local function recordGoal(team: string)
	local scorer, assists = creditGoal(team)
	setEffect(if scorer then scorer.model else nil)
	match:SetAttribute("LastOwnGoal", scorer == nil)
	match:SetAttribute("LastScorer", if scorer then displayName(scorer.model) else "")
	match:SetAttribute("LastScorerKey", if scorer then scorer.key else "")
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
	-- Somewhere on their own half that's out of everyone's way (SkaterFactory.clearSpot).
	local spots = {}
	for _, dx in { 0, -14, 12 } do
		for _, z in { 0, -12, 12, -24, 24 } do
			table.insert(spots, (spotFor(team, Config.Match.JoinSpot + Vector2.new(dx, z))))
		end
	end
	local _, heading = spotFor(team, Config.Match.JoinSpot)
	SkaterFactory.place(model, SkaterFactory.clearSpot(spots, model), heading)
end

-- Set by the shootout section below: during a shootout, a joiner goes to its team's row.
local shootoutPark: ((model: Model) -> boolean)? = nil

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
	if not isGoalie(model) and not model:GetAttribute("Position") then
		model:SetAttribute("Position", TeamSlots.firstFree(TeamSlots.read(), team :: string))
	end
	local color = Config.Match.TeamColors[team :: string]
	if isGoalie(model) then
		root.Color = color:Lerp(Color3.new(), 1 - Config.Goalie.BodyShade)
		return
	end
	root.Color = color
	if state ~= "Waiting" then
		if not (shootoutPark and shootoutPark(model)) then
			joinedMidMatch(model, team :: string)
		end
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
-- Goalies

local GOALIE_TEAMS = { "Home", "Away" }

-- A goalie's start spot: in its crease, facing straight out.
local function goalieSpot(team: string): (Vector3, number)
	local center, out = GoalieSim.netFor(team)
	local pos = center + out * Config.Goalie.MinDepth
	return Vector3.new(pos.X, SkaterFactory.StandY, pos.Z), math.atan2(-out.X, -out.Z)
end

local function resetGoaliePlan(m: Model)
	local root = m:FindFirstChild("Root") :: BasePart
	root:SetAttribute("ShotTicks", -1)
	root:SetAttribute("ShotCross", 0)
end

-- Back to the start spot (faceoffs). Only for goalies already in the workspace: moving a
-- model outside it leaves its welded hitbox behind.
local function placeGoalie(m: Model)
	local pos, heading = goalieSpot(m:GetAttribute("Team") :: string)
	SkaterFactory.place(m, pos, heading)
	resetGoaliePlan(m)
end

local function syncGoalies()
	local want = Config.Goalie.Enabled and (state ~= "Waiting" or Config.Goalie.InPractice or PracticeRink.wantsGoalies())
	local tutorialNet = Tutorial.goalieNet() -- the tutorial has one goalie, on Easy
	for _, team in GOALIE_TEAMS do
		local name = "Goalie_" .. team
		local want = want or tutorialNet == team
		local existing = skaterFolder:FindFirstChild(name)
		if want and not existing then
			-- Built right at its spot (see placeGoalie).
			local pos, heading = goalieSpot(team)
			local m = SkaterFactory.build(name, CFrame.new(pos) * CFrame.Angles(0, heading, 0), true)
			-- Identity before parenting: the simulation reads Goalie when it registers the model.
			m:SetAttribute("Bot", true)
			m:SetAttribute("Brain", "Goalie")
			m:SetAttribute("Goalie", true)
			m:SetAttribute("Team", team)
			m:SetAttribute("Difficulty", if tutorialNet then "Easy" else Config.Goalie.Difficulty)
			local root = m:FindFirstChild("Root") :: BasePart
			root:SetAttribute("Heading", heading)
			resetGoaliePlan(m)
			m.Parent = skaterFolder
		elseif not want and existing then
			existing:Destroy()
		end
	end
end

local function goalies(): { Model }
	local list = {}
	for _, m in skaterFolder:GetChildren() do
		if m:IsA("Model") and isGoalie(m) then
			table.insert(list, m)
		end
	end
	return list
end

-- Is this point in either crease (the half circle in front of a goal line)?
local function inCrease(pos: Vector3): boolean
	for _, team in GOALIE_TEAMS do
		local center, out = GoalieSim.netFor(team)
		local d = pos - center
		local o = d:Dot(out)
		if o > 0 and o * o + d.Z * d.Z < Config.Goalie.CreaseRadius ^ 2 then
			return true
		end
	end
	return false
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

-- Center-ice faceoff: everyone to their position's spot, stamina full, the puck held over the
-- dot, and the simulation's count (puck attribute FaceoffFrames) started. The drop itself happens
-- inside the simulation at the end of the count, on every machine at the same step.
local dropRandom = Random.new()
local creaseTicks = 0 -- simulation steps the puck has sat in a crease (live play only)

local function faceoff(extraHold: number?)
	stopClock()
	for _, team in GOALIE_TEAMS do
		local spots = Config.Match.FaceoffSpots
		local list = {}
		for _, m in skaters() do
			if m:GetAttribute("Team") == team then
				table.insert(list, m)
			end
		end
		local function rank(m: Model): number
			return table.find(TeamSlots.Order, m:GetAttribute("Position") :: any) or #TeamSlots.Order + 1
		end
		table.sort(list, function(a, b)
			local ra, rb = rank(a), rank(b)
			return if ra ~= rb then ra < rb else a.Name < b.Name
		end)
		for i, m in list do
			-- The first in line (the center, if there is one) takes the faceoff.
			local pos, heading = spotFor(team, spots[if i == 1 then 1 else math.min(rank(m), #spots)])
			m:SetAttribute("TakesFaceoff", i == 1)
			SkaterFactory.place(m, pos, heading)
			local root = m:FindFirstChild("Root") :: BasePart
			root:SetAttribute("Stamina", 1)
			root:SetAttribute("StaminaIdle", Config.Skater.StaminaRegenDelay)
		end
	end
	for _, g in goalies() do
		placeGoalie(g)
	end
	PuckSim.place(puck, Config.Puck.StartPosition)
	table.clear(touches)
	creaseTicks = 0
	local M = Config.Match
	puck:SetAttribute("DropHeight", M.DropHeight)
	puck:SetAttribute("FaceoffFrames", math.round((dropRandom:NextNumber(M.FaceoffHoldMin, M.FaceoffHoldMax) + (extraHold or 0) + M.DropTime) * 60))
	setState("Faceoff") -- no end time: when it drops is a surprise
end

---------------------------------------------------------------------------------------------
-- Penalty shootout (stage 3, docs/MATCH_PLAN.md §16; the rules are in the Shootout module)

local SO = Config.Shootout
local so = {
	active = false, -- from the first attempt until the end screen
	home = "", -- marks per attempt (Shootout module)
	away = "",
	team = "", -- shooting now
	shooter = nil :: Model?,
	phase = "", -- "Setup" | "Attempt" | "Result"
	attempt = nil :: Shootout.Attempt?,
	winner = nil :: string?,
}
local pendingShot: Shootout.Result? = nil -- set by the simulation hook during an attempt

local function publishShootout()
	match:SetAttribute("SOPhase", so.phase)
	match:SetAttribute("SOHome", so.home)
	match:SetAttribute("SOAway", so.away)
	match:SetAttribute("SOTeam", so.team)
	match:SetAttribute("SOShooter", if so.shooter then displayName(so.shooter) else "")
	local taken = #(if so.team == "Home" then so.home else so.away)
	match:SetAttribute("SORound", if so.phase == "Result" then taken else taken + 1)
end

-- Ends the shootout's parking and turn state. With `keepMarks` the tally stays on the end
-- screen.
local function clearShootout(keepMarks: boolean?)
	so.active = false
	so.team, so.phase = "", ""
	so.shooter, so.attempt = nil, nil
	pendingShot = nil
	if not keepMarks then
		so.home, so.away, so.winner = "", "", nil
		match:SetAttribute("SOResult", "")
	end
	puck:SetAttribute("Shooter", "")
	publishShootout()
end

local function roster(team: string): { Model }
	local list = {}
	for _, m in skaters() do
		if m:GetAttribute("Team") == team then
			table.insert(list, m)
		end
	end
	return list
end

-- Everyone but the shooter to their team's row along its side boards (Q58).
local function parkRows()
	for _, team in GOALIE_TEAMS do
		local waiting = {}
		for _, m in roster(team) do
			if m ~= so.shooter then
				table.insert(waiting, m)
			end
		end
		for i, m in waiting do
			local pos, heading = Shootout.rowSpot(team, i, #waiting)
			SkaterFactory.place(m, pos, heading)
		end
	end
end

shootoutPark = function(_model: Model): boolean
	if so.active then
		parkRows()
		return true
	end
	return false
end

-- Next attempt: the shooter behind the dot, everyone else in their rows, the goalies in their
-- creases, and the puck held on the dot for the countdown (FaceoffFrames, as a faceoff).
local function startAttempt()
	local team = Shootout.nextTeam(so.home, so.away)
	local list = roster(team)
	if #list == 0 then
		return -- the team emptied: Heartbeat calls the match off
	end
	-- Each team rotates through its roster (in a 1v1 the same player shoots every time).
	local taken = #(if team == "Home" then so.home else so.away)
	local shooter = list[taken % #list + 1]
	so.team, so.shooter, so.attempt, so.phase = team, shooter, nil, "Setup"
	pendingShot = nil
	puck:SetAttribute("Shooter", shooter.Name)
	local pos, heading = Shootout.shooterSpot(team)
	SkaterFactory.place(shooter, pos, heading)
	local root = shooter:FindFirstChild("Root") :: BasePart
	root:SetAttribute("Stamina", 1)
	root:SetAttribute("StaminaIdle", Config.Skater.StaminaRegenDelay)
	parkRows()
	for _, g in goalies() do
		placeGoalie(g)
	end
	PuckSim.place(puck, Config.Puck.StartPosition)
	table.clear(touches)
	puck:SetAttribute("DropHeight", 0)
	puck:SetAttribute("FaceoffFrames", math.round(SO.SetupTime * 60))
	publishShootout()
	setState("Shootout", SO.SetupTime)
end

local function startShootout()
	clearShootout()
	so.active = true
	startAttempt()
end

-- The attempt is over: mark it, then the result screen, or the winning goal's celebration.
local function endAttempt(result: Shootout.Result)
	pendingShot = nil
	so.attempt = nil
	local mark = if result == "Goal" then "G" else "X"
	if so.team == "Home" then
		so.home ..= mark
	else
		so.away ..= mark
	end
	match:SetAttribute("SOResult", result)
	so.winner = Shootout.winner(so.home, so.away)
	if so.winner then
		score[so.winner :: string] += 1 -- NHL style (Q60): the final score includes the win
		match:SetAttribute("ShootoutWin", true)
	end
	so.phase = "Result"
	publishShootout()
	if so.winner and result == "Goal" then
		-- The winning goal: the usual celebration and replay (Q61), then the end screen.
		-- Shootout goals don't count in player stats (Q60).
		match:SetAttribute("LastGoal", so.team)
		match:SetAttribute("LastScorer", if so.shooter then displayName(so.shooter) else "")
		match:SetAttribute("LastScorerKey", if so.shooter then skaterKey(so.shooter) else "")
		setEffect(so.shooter)
		match:SetAttribute("LastAssist1", "")
		match:SetAttribute("LastAssist2", "")
		match:SetAttribute("LastOwnGoal", false)
		setState("Goal", Config.Match.GoalCelebration)
	else
		setState("Shootout", SO.ResultTime)
	end
end

local function finishShootout()
	match:SetAttribute("Winner", so.winner or "Tie")
	Rewards.finish(skaters(), so.winner or "Tie")
	clearShootout(true) -- everyone free again; the tally stays on the end screen
	setState("End", Config.Match.EndScreenTime)
end

-- After a goal's celebration and replay: the next faceoff, or the end of a shootout.
local function afterGoal()
	if so.active then
		finishShootout()
	else
		faceoff()
	end
end

local function startMatch()
	score.Home, score.Away = 0, 0
	period = 1
	clockLeft = Config.Match.PeriodLength
	clockEndsAt = 0
	match:SetAttribute("LastGoal", "")
	match:SetAttribute("Winner", "")
	match:SetAttribute("LastScorer", "")
	match:SetAttribute("LastScorerKey", "")
	match:SetAttribute("LastAssist1", "")
	match:SetAttribute("LastAssist2", "")
	match:SetAttribute("LastOwnGoal", false)
	match:SetAttribute("ShootoutWin", false)
	clearShootout()
	resetStats()
	Rewards.start()
	puck:SetAttribute("Practice", false)
	faceoff(Config.Match.FirstFaceoffExtra)
end

local function backToWaiting()
	period = 0
	clockLeft = 0
	clockEndsAt = 0
	puck:SetAttribute("FaceoffFrames", 0)
	puck:SetAttribute("Practice", true)
	clearShootout()
	setState("Waiting")
end

local function endPeriod()
	clockLeft = 0
	clockEndsAt = 0
	if period < Config.Match.Periods then
		setState("Intermission", Config.Match.IntermissionTime)
		return
	end
	if score.Home == score.Away and Config.Shootout.Enabled then
		startShootout()
		return
	end
	local winner = if score.Home > score.Away then "Home" elseif score.Away > score.Home then "Away" else "Tie"
	match:SetAttribute("Winner", winner)
	Rewards.finish(skaters(), winner)
	setState("End", Config.Match.EndScreenTime)
end

-- Goal check and touch log, inside the server's simulation step: only records which net the
-- puck is in and who touched it. Goal 1 (east, +X) is Away's net, so Home scored; goal 2
-- (west) is Home's net. The touch is logged before the goal check, so a stick that knocks the
-- puck in on the same step gets the credit.
local pendingGoal: string? = nil
local pendingStall = false
Simulation.SetServerStepHook(function(p: BasePart?, toucher: Model?)
	if state == "Live" and toucher and not pendingGoal then
		logTouch(toucher)
	end
	if state == "Live" and p and not pendingGoal then
		PuckWatch.step(p, toucher) -- for the daily tasks
	else
		PuckWatch.reset()
	end
	-- Crease stall (Q52), counted in simulation steps.
	if Config.Goalie.CreaseStallTime > 0 and state == "Live" and p and inCrease(p.Position) then
		creaseTicks += 1
		if creaseTicks >= math.round(Config.Goalie.CreaseStallTime * 60) then
			pendingStall = true
		end
	else
		creaseTicks = 0
	end
	if state == "Live" and p and not pendingGoal then
		local goal = PuckGoal.goalAt(p.Position)
		if goal then
			pendingGoal = if goal == 1 then "Home" else "Away"
		end
	end
	-- Shootout attempt (its own goal, save and miss rules).
	if state == "Shootout" and so.phase == "Attempt" and so.attempt and p and not pendingShot then
		pendingShot = Shootout.step(so.attempt :: Shootout.Attempt, p, toucher)
	end
end)

RunService.Heartbeat:Connect(function(dt: number)
	syncGoalies()
	if state ~= "Waiting" then
		Rewards.step(dt, state == "Live", skaters())
	end
	if state ~= "Waiting" and not teamsReady() then
		-- A team emptied: call the match off.
		pendingGoal = nil
		Rewards.calledOff(skaters())
		backToWaiting()
		return
	end

	if state == "Waiting" then
		if teamsReady() and not PracticeRink.isOn() then
			startMatch()
		end
	elseif state == "Faceoff" then
		-- Live once the simulation has dropped the puck.
		if ((puck:GetAttribute("FaceoffFrames") :: number?) or 0) <= 0 then
			pendingGoal = nil
			pendingStall = false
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
		elseif pendingStall then
			-- The puck sat in a crease (Q52): back to a center faceoff, clock stopped.
			pendingStall = false
			faceoff()
		elseif now() >= clockEndsAt then
			endPeriod()
		end
	elseif state == "Goal" then
		if now() >= stateEndsAt then
			-- Goal replay (docs/MATCH_PLAN.md §14): clients play it back on their own.
			if Config.Replay.Enabled then
				setState("Replay", Config.Replay.Duration)
			else
				afterGoal()
			end
		end
	elseif state == "Replay" then
		if now() >= stateEndsAt then
			afterGoal()
		end
	elseif state == "Shootout" then
		if so.phase ~= "Result" and not (so.shooter and so.shooter.Parent) then
			startAttempt() -- the shooter left: the next one on that team takes this attempt
		elseif so.phase == "Setup" then
			-- The attempt starts when the simulation drops the puck.
			if ((puck:GetAttribute("FaceoffFrames") :: number?) or 0) <= 0 then
				so.phase = "Attempt"
				local defending = if so.team == "Home" then "Away" else "Home"
				local goalie = skaterFolder:FindFirstChild("Goalie_" .. defending) :: Model?
				so.attempt = Shootout.newAttempt(so.team, so.shooter :: Model, goalie)
				pendingShot = nil
				publishShootout()
				setState("Shootout", SO.AttemptTime)
			end
		elseif so.phase == "Attempt" then
			if pendingShot then
				endAttempt(pendingShot :: Shootout.Result)
			elseif now() >= stateEndsAt then
				endAttempt("Time")
			end
		elseif so.phase == "Result" then
			if now() >= stateEndsAt then
				if so.winner then
					finishShootout()
				else
					startAttempt()
				end
			end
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
