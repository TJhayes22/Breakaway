--!strict
-- NetReport (server): playtest logging (docs/MATCH_PLAN.md §20.2, Q69).
--
-- Prints one line per client at the end of every match (sent by the client's NetStats), plus
-- the server's own frame health for that match. In a live server, copy them from the
-- Developer Console (F9 -> Server) and search for "[NetReport]".
--
-- Client numbers are only printed, never used for gameplay. They're still checked: a report
-- must be a table of finite numbers (clamped), one per player per 20 s at most.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")

local InputNet = require(ReplicatedStorage.Simulation.InputNet)

local MIN_INTERVAL = 20 -- seconds between accepted reports from one player
local DEVICES = { keyboard = true, touch = true, gamepad = true }

local remote = Instance.new("RemoteEvent")
remote.Name = "NetReport"
remote.Parent = ReplicatedStorage

local matchNumber = 0
local lastReport: { [Player]: number } = {}

-- Server health for the F1 overlay, once a second on ReplicatedStorage.ServerHealth:
--   SimHz    simulation steps in the last second (should be 60)
--   FrameHz  server frames (Heartbeat) in the last second
--   WorstMs  the longest gap between two server frames in that second
local health = Instance.new("Configuration")
health.Name = "ServerHealth"
health.Parent = ReplicatedStorage
--   Miss_<UserId>  "misses/steps/slack" for that player's own input delivery (InputNet)
local simSteps, beats, worstBeat = 0, 0, 0
local windowStart, prevBeat = os.clock(), os.clock()

RunService:BindToSimulation(function()
	simSteps += 1 -- server only: the server never resimulates, so this counts real steps
end, Enum.StepFrequency.Hz60)
RunService.Heartbeat:Connect(function()
	local t = os.clock()
	beats += 1
	worstBeat = math.max(worstBeat, t - prevBeat)
	prevBeat = t
	local span = t - windowStart
	if span >= 1 then
		health:SetAttribute("SimHz", simSteps / span)
		health:SetAttribute("FrameHz", beats / span)
		health:SetAttribute("WorstMs", worstBeat * 1000)
		simSteps, beats, worstBeat, windowStart = 0, 0, 0, t
		for _, player in Players:GetPlayers() do
			-- Our own delivery (Simulation.InputNet): frames the server had to guess, and the
			-- fewest frames early an input arrived ("x" = none arrived this second).
			local misses, steps, slack = InputNet.takeStats(player.UserId)
			health:SetAttribute(
				"Miss_" .. player.UserId,
				string.format("%d/%d/%s", misses, steps, if slack then tostring(slack) else "x")
			)
		end
	end
end)

local function num(payload: { [any]: any }, key: string): number
	local v = payload[key]
	if typeof(v) ~= "number" or v ~= v then
		return -1
	end
	return math.clamp(v, -1, 1e6)
end

remote.OnServerEvent:Connect(function(player: Player, payload: any)
	if typeof(payload) ~= "table" then
		return
	end
	local now = os.clock()
	local prev = lastReport[player]
	if prev and now - prev < MIN_INTERVAL then
		return
	end
	lastReport[player] = now
	local p = payload :: { [any]: any }
	local dev = if typeof(p.device) == "string" and DEVICES[p.device] then p.device else "?"
	print(
		string.format(
			"[NetReport] match %d | %s (%s) | %.0f s | %.0f fps (worst second %.0f) | ping %.0f ms (max %.0f) | in %.1f kbps | rollbacks %.1f/s | fixes/min: you %.1f (max %.2f), puck %.1f (%d over 3 studs, max %.1f), others %.1f (max %.2f) | your turn %.1f (max %.1f deg), stick %.1f (max %.2f)",
			matchNumber,
			player.Name,
			dev,
			num(p, "seconds"),
			num(p, "fps"),
			num(p, "minFps"),
			num(p, "ping"),
			num(p, "pingMax"),
			num(p, "kbps"),
			num(p, "rollbacks"),
			num(p, "ownPerMin"),
			num(p, "ownMax"),
			num(p, "puckPerMin"),
			num(p, "puckBig"),
			num(p, "puckMax"),
			num(p, "othersPerMin"),
			num(p, "othersMax"),
			num(p, "turnPerMin"),
			num(p, "turnMax"),
			num(p, "stickPerMin"),
			num(p, "stickMax")
		)
	)
end)

Players.PlayerRemoving:Connect(function(player)
	lastReport[player] = nil
	health:SetAttribute("Miss_" .. player.UserId, nil)
end)

-- The server's own frame health from the first faceoff to the end screen.
local match = ReplicatedStorage:WaitForChild("Match")
local active = false
local startedAt, frames, worstGap, physics, lastBeat = 0, 0, 0, 0, 0
local maxPlayers = 0

RunService.Heartbeat:Connect(function()
	if not active then
		return
	end
	local t = os.clock()
	frames += 1
	worstGap = math.max(worstGap, t - lastBeat)
	lastBeat = t
	physics += Stats.PhysicsStepTime
	maxPlayers = math.max(maxPlayers, #Players:GetPlayers())
end)

local function onState()
	local state = match:GetAttribute("State")
	if state == "End" then
		if active then
			local seconds = os.clock() - startedAt
			print(
				string.format(
					"[NetReport] match %d | server | %.0f s | %d players | %.1f Hz (worst gap %.0f ms) | physics %.2f ms/step | %s %s-%s",
					matchNumber,
					seconds,
					maxPlayers,
					frames / math.max(seconds, 1e-3),
					worstGap * 1000,
					physics / math.max(frames, 1) * 1000,
					tostring(match:GetAttribute("Winner")),
					tostring(match:GetAttribute("HomeScore")),
					tostring(match:GetAttribute("AwayScore"))
				)
			)
		end
		active = false
	elseif state == "Waiting" or state == nil then
		if active then
			print(string.format("[NetReport] match %d | called off after %.0f s", matchNumber, os.clock() - startedAt))
		end
		active = false
	elseif not active then
		active = true
		matchNumber += 1
		startedAt, frames, worstGap, physics, lastBeat = os.clock(), 0, 0, 0, os.clock()
		maxPlayers = #Players:GetPlayers()
	end
end
match:GetAttributeChangedSignal("State"):Connect(onState)
onState()
