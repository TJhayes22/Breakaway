--!strict
-- Rewards: what a match pays (docs/PROGRESSION_PLAN.md §3 and §5). MatchServer reports what
-- happens; this keeps a tally per player and pays XP and biscuits through PlayerProfile.
--   * Goals and assists pay XP right away (not in the shootout), up to a cap per match.
--   * The match itself pays at the end, to everyone on the ice then, however late they came:
--     only Config.Progress.MinTime seconds on that team are needed, and not standing still.
--   * A match that's called off pays its share of a full one, without a winner.
-- The client hears about it through the RemoteEvent Rewards (ProgressHud), for show only.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local Levels = require(ReplicatedStorage.Levels)
local PlayerProfile = require(script.Parent.PlayerProfile)

local P = Config.Progress
local MOVING = 3 -- studs/s

local Rewards = {}

local remote = Instance.new("RemoteEvent")
remote.Name = "Rewards"
remote.Parent = ReplicatedStorage

type Tally = { team: any, time: number, idle: number, goals: number, assists: number, xp: number }
local tallies: { [number]: Tally } = {} -- by UserId
local played = 0 -- s of play this match
local paid = true

local function tallyOf(userId: number): Tally
	local t = tallies[userId]
	if not t then
		t = { team = nil, time = 0, idle = 0, goals = 0, assists = 0, xp = 0 }
		tallies[userId] = t
	end
	return t
end

function Rewards.start()
	table.clear(tallies)
	played = 0
	paid = false
end

-- Every frame of a match, with the skaters on the ice (goalies left out).
function Rewards.step(dt: number, live: boolean, skaters: { Model })
	if paid then
		return
	end
	if live then
		played += dt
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
			if live then
				local v = root.AssemblyLinearVelocity
				t.idle = if Vector2.new(v.X, v.Z).Magnitude > MOVING then 0 else t.idle + dt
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
	end
	xp = math.min(xp, P.PointXpMost - t.xp)
	if xp > 0 then
		t.xp += xp
		PlayerProfile.load(player)
		PlayerProfile.earn(player, xp, 0)
		remote:FireClient(player, { kind = "Toast", text = if kind == "Goals" then "Goal" else "Assist", xp = xp })
	end
end

local function plural(n: number, word: string): string
	return n .. " " .. word .. (if n == 1 then "" else "s")
end

local function pay(player: Player, t: Tally, title: string, won: boolean, share: number)
	local lines: { { text: string, xp: number } } = {}
	local xp, coins, note = 0, 0, nil :: string?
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
	PlayerProfile.load(player)
	PlayerProfile.earn(player, xp, coins)
	local data = PlayerProfile.get(player)
	if not data then
		return -- they left meanwhile
	end
	local before = data.xp - xp - t.xp -- the goals were paid during the match
	remote:FireClient(player, {
		kind = "Match",
		title = title,
		lines = lines,
		note = note,
		from = before,
		to = data.xp,
		coins = coins,
		levelCoins = Levels.coinsBetween(before, data.xp),
	})
	PlayerProfile.save(player)
end

local function payAll(skaters: { Model }, winner: string?, share: number)
	paid = true
	for _, model in skaters do
		local userId = model:GetAttribute("UserId")
		local player = if typeof(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
		if player then
			local won = winner ~= nil and model:GetAttribute("Team") == winner
			local title = if winner == nil then "MATCH CALLED OFF"
				elseif won then "YOU WON"
				elseif winner == "Tie" then "TIE"
				else "MATCH FINISHED"
			task.spawn(pay, player, tallyOf(userId :: number), title, won, share)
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
