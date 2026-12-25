--!strict
-- Rewards: what a match pays (docs/PROGRESSION_PLAN.md §3 and §5). MatchServer reports what
-- happens; this keeps a tally per player and pays XP and biscuits through PlayerProfile.
--   * Goals and assists pay XP right away (not in the shootout), up to a cap per match.
--   * The match itself pays at the end, to everyone on the ice then, however late they came:
--     only Config.Progress.MinTime seconds on that team are needed, and not standing still.
--   * A match that's called off pays its share of a full one, without a winner.
--   * What the daily tasks count goes to PlayerProfile.progress, which pays the finished ones
--     (docs/PROGRESSION_PLAN.md §6). Only real matches count.
--   * The same things add up in their saved stats (docs/STATS_PLAN.md), and a match they get paid
--     for also gets a rating (Stats.rate). Leaving early keeps what they did, without a rating.
-- The client hears about it through the RemoteEvent Rewards (ProgressHud), for show only.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local DailyTasks = require(ReplicatedStorage.DailyTasks)
local Levels = require(ReplicatedStorage.Levels)
local Stats = require(ReplicatedStorage.Stats)
local PlayerProfile = require(script.Parent.PlayerProfile)
local PuckWatch = require(script.Parent.PuckWatch)

local P = Config.Progress
local MOVING = 3 -- studs/s
local TIME_EVERY = 5 -- s of play reported at once
local TIME_IDLE = 10 -- s without moving before the time stops counting
local HIT_REACH = 7 -- studs between a skater going down and whoever did it
local SHOT_GAP = 1.5 -- s: a goal this soon after a save is the same shot

local Rewards = {}

local remote = Instance.new("RemoteEvent")
remote.Name = "Rewards"
remote.Parent = ReplicatedStorage

type Tally = {
	team: any,
	time: number,
	idle: number,
	goals: number,
	assists: number,
	xp: number, -- for those
	taskXp: number, -- daily tasks finished during this match
	tasks: number,
	active: number, -- s of play not reported yet
	shotAt: number,
	counts: Stats.Counts, -- this match, for the rating
	position: string?,
}
local tallies: { [number]: Tally } = {} -- by UserId
local played = 0 -- s of play this match
local paid = true

local function tallyOf(userId: number): Tally
	local t = tallies[userId]
	if not t then
		t = { team = nil, time = 0, idle = 0, goals = 0, assists = 0, xp = 0, taskXp = 0, tasks = 0, active = 0, shotAt = -math.huge, counts = {}, position = nil }
		tallies[userId] = t
	end
	return t
end

-- For the saved stats: a Stats.Totals name.
local function count(player: Player, t: Tally, kind: string, n: number)
	if Stats.isTotal(kind) then
		t.counts[kind] = (t.counts[kind] or 0) + n
		local add = { [kind] = n }
		if kind == "time" and t.position and Stats.isTotal("time" .. t.position) then
			add["time" .. t.position] = n
		end
		PlayerProfile.count(player, add)
	end
end

-- Something the daily tasks or the stats count. quiet: no toast (the summary tells it).
local function report(player: Player, t: Tally, kind: string, n: number, quiet: boolean?)
	count(player, t, kind, n)
	local xp, finished = PlayerProfile.progress(player, kind, n)
	t.taskXp += xp
	t.tasks += #finished
	if quiet then
		return
	end
	for _, id in finished do
		local def = DailyTasks.get(id)
		if def then
			local own = DailyTasks.xp(def)
			xp -= own
			remote:FireClient(player, { kind = "Toast", text = def.text, xp = own })
		end
	end
	if xp > 0 then
		remote:FireClient(player, { kind = "Toast", text = "All daily tasks done", xp = xp })
	end
end

local wasDown: { [Model]: boolean } = {}

-- Whoever stood closest on the other team when a skater went down did it.
local function checkHits(skaters: { Model })
	for _, model in skaters do
		local root = model:FindFirstChild("Root")
		local down = root ~= nil and ((root:GetAttribute("DownFrames") :: number?) or 0) > 0
		if down and not wasDown[model] and root and root:IsA("BasePart") then
			local best, bestAt: Player?, number = nil, HIT_REACH
			for _, other in skaters do
				local otherRoot = other:FindFirstChild("Root")
				if other:GetAttribute("Team") ~= model:GetAttribute("Team") and otherRoot and otherRoot:IsA("BasePart") then
					local dist = (otherRoot.Position - root.Position).Magnitude
					if dist < bestAt then
						local userId = other:GetAttribute("UserId")
						best = if typeof(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
						bestAt = dist
					end
				end
			end
			if best then
				report(best, tallyOf(best.UserId), "hits", 1)
			end
		end
		wasDown[model] = if down then true else nil
	end
end

function Rewards.start()
	table.clear(tallies)
	table.clear(wasDown)
	PuckWatch.clear()
	played = 0
	paid = false
end

-- Every frame of a match, with the skaters on the ice (goalies left out).
function Rewards.step(dt: number, live: boolean, skaters: { Model })
	if paid then
		return
	end
	for _, event in PuckWatch.take() do
		local userId = event.model:GetAttribute("UserId")
		local player = if typeof(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
		if player then
			local t = tallyOf(userId :: number)
			if event.kind == "shots" then
				t.shotAt = os.clock()
			end
			report(player, t, event.kind, 1)
		end
	end
	if live then
		played += dt
		checkHits(skaters)
	end
	for _, model in skaters do
		local userId = model:GetAttribute("UserId")
		local root = model:FindFirstChild("Root")
		if typeof(userId) == "number" and root and root:IsA("BasePart") then
			local t = tallyOf(userId)
			local team = model:GetAttribute("Team")
			if t.team ~= team then
				t.team, t.time = team, 0 -- no changing to the winners at the last moment
			end
			t.time += dt
			t.position = model:GetAttribute("Position") :: any
			if live then
				local v = root.AssemblyLinearVelocity
				t.idle = if Vector2.new(v.X, v.Z).Magnitude > MOVING then 0 else t.idle + dt
				t.active += if t.idle < TIME_IDLE then dt else 0
				if t.active >= TIME_EVERY then
					t.active -= TIME_EVERY
					local player = Players:GetPlayerByUserId(userId)
					if player then
						report(player, t, "time", TIME_EVERY)
					end
				end
			end
		end
	end
end

-- A goal or an assist.
function Rewards.point(userId: any, kind: "Goals" | "Assists")
	local player = if typeof(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
	if not player or paid then
		return
	end
	local t = tallyOf(userId)
	local xp = if kind == "Goals" then P.GoalXp else P.AssistXp
	if kind == "Goals" then
		t.goals += 1
	else
		t.assists += 1
		count(player, t, "assists", 1)
	end
	xp = math.min(xp, P.PointXpMost - t.xp)
	if xp > 0 then
		t.xp += xp
		PlayerProfile.load(player)
		PlayerProfile.earn(player, xp, 0)
		remote:FireClient(player, { kind = "Toast", text = if kind == "Goals" then "Goal" else "Assist", xp = xp })
	end
	report(player, t, "points", 1)
	if kind == "Goals" then
		report(player, t, "goals", 1)
		if os.clock() - t.shotAt > SHOT_GAP then
			report(player, t, "shots", 1)
		end
	end
end

local function plural(n: number, word: string): string
	return n .. " " .. word .. (if n == 1 then "" else "s")
end

-- Did they play enough of it to be paid and rated?
local function counted(t: Tally): boolean
	return t.time >= P.MinTime and t.idle < P.IdleTime
end

local function pay(player: Player, t: Tally, title: string, won: boolean, share: number, rating: number?, star: boolean)
	local lines: { { text: string, xp: number } } = {}
	local xp, coins, note = 0, 0, nil :: string?
	PlayerProfile.load(player)
	if t.time < P.MinTime then
		note = string.format("The match reward needs %d seconds on the ice", P.MinTime)
	elseif t.idle >= P.IdleTime then
		note = "No match reward: you weren't moving"
	else
		xp, coins = math.round(P.MatchXp * share), math.round(P.MatchCoins * share)
		table.insert(lines, { text = if share < 1 then "Time played" else "Match finished", xp = xp })
		if won then
			xp += P.WinXp
			coins += P.WinCoins
			table.insert(lines, { text = "Win", xp = P.WinXp })
		end
		report(player, t, "match", 1, true)
		if won then
			report(player, t, "win", 1, true)
		end
		if rating then
			PlayerProfile.count(player, { matches = 1, wins = if won then 1 else 0, stars = if star then 1 else 0 }, rating)
		end
	end
	if t.xp > 0 then
		local parts = {}
		if t.goals > 0 then
			table.insert(parts, plural(t.goals, "goal"))
		end
		if t.assists > 0 then
			table.insert(parts, plural(t.assists, "assist"))
		end
		table.insert(lines, { text = table.concat(parts, ", "), xp = t.xp })
	end
	if t.tasks > 0 then
		table.insert(lines, { text = plural(t.tasks, "daily task"), xp = t.taskXp })
	end
	PlayerProfile.earn(player, xp, coins)
	local data = PlayerProfile.get(player)
	if not data then
		return -- they left meanwhile
	end
	local before = data.xp - xp - t.xp - t.taskXp -- paid during the match
	remote:FireClient(player, {
		kind = "Match",
		title = title,
		lines = lines,
		note = note,
		from = before,
		to = data.xp,
		coins = coins,
		levelCoins = Levels.coinsBetween(before, data.xp),
		rating = rating,
		star = star,
	})
	PlayerProfile.save(player)
end

local function payAll(skaters: { Model }, winner: string?, share: number)
	paid = true
	-- The ratings first: the best one, of at least two players, is the star of the match.
	local ratings: { [number]: number } = {}
	local best, bestIs, rated = 0, nil :: number?, 0
	for _, model in skaters do
		local userId = model:GetAttribute("UserId")
		local t = if typeof(userId) == "number" then tallyOf(userId) else nil
		if t and counted(t) and share >= Config.Rating.MinShare then
			local won: boolean? = nil
			if winner == "Home" or winner == "Away" then
				won = model:GetAttribute("Team") == winner
			end
			local rating = Stats.rate(t.counts, t.position, won)
			ratings[userId :: number] = rating
			rated += 1
			if rating > best then
				best, bestIs = rating, userId :: number
			elseif rating == best then
				bestIs = nil -- a tie
			end
		end
	end
	for _, model in skaters do
		local userId = model:GetAttribute("UserId")
		local player = if typeof(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
		if player then
			local won = winner ~= nil and model:GetAttribute("Team") == winner
			local title = if winner == nil then "MATCH CALLED OFF"
				elseif won then "YOU WON"
				elseif winner == "Tie" then "TIE"
				else "MATCH FINISHED"
			task.spawn(pay, player, tallyOf(userId :: number), title, won, share, ratings[userId :: number], rated > 1 and bestIs == userId)
		end
	end
end

-- The final score is in. winner: "Home", "Away" or "Tie".
function Rewards.finish(skaters: { Model }, winner: string)
	if not paid then
		payAll(skaters, winner, 1)
	end
end

-- A team emptied. A match that had hardly started pays nothing.
function Rewards.calledOff(skaters: { Model })
	if not paid and played >= P.CalledOffAfter then
		payAll(skaters, nil, math.min(1, played / (Config.Match.Periods * Config.Match.PeriodLength)))
	end
	paid = true
end

-- The tutorial is done. Yields. It pays the first time only (PlayerProfile sees to that).
function Rewards.tutorial(player: Player)
	if PlayerProfile.load(player).tutorial ~= "done" then
		remote:FireClient(player, { kind = "Toast", text = "Tutorial finished", xp = P.TutorialXp })
	end
	PlayerProfile.setTutorial(player, "done")
end

-- Off the ice: save what the goals paid, before they can change servers.
workspace:WaitForChild("Skaters").ChildRemoved:Connect(function(model)
	local userId = model:GetAttribute("UserId")
	local player = if typeof(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
	if player then
		PlayerProfile.save(player)
	end
end)

return Rewards
