--!strict
-- NetStats (client only): frame and network health for playtests (docs/MATCH_PLAN.md §20.2, Q69).
--
-- Every rendered frame it measures fps, and on frames after a rollback (RunService.Rollback)
-- how far your own skater, the puck and every other skater jumped: the distance between
-- where the object is now and where its last drawn position and velocity said it would be.
-- That's the same measure CorrectionSmoothing uses, taken before any smoothing. Corrections
-- are only counted during Live play and practice: faceoffs, goals and the shootout teleport
-- skaters and the puck on purpose. Once a second it samples ping and data received.
--
-- `NetStats.lines()` is the debug overlay's text (the last 10 s). At the end of every match
-- the client sends its match averages once to the server (remote ReplicatedStorage.NetReport,
-- made by ServerScriptService.NetReport), which only prints them. Gameplay never reads any of this.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local UserInputService = game:GetService("UserInputService")

local JUMP_MIN = 0.05 -- studs; smaller differences are rounding, not corrections
local BIG = 3 -- studs; a puck correction this big is drawn as a snap (Config.Smoothing.MaxPuckOffset)
local WINDOW = 10 -- seconds shown in the overlay

local player = Players.LocalPlayer
local skaterFolder = workspace:WaitForChild("Skaters")
local puck = workspace:WaitForChild("Puck") :: BasePart

type Corr = { n: number, big: number, max: number }
local function newCorr(): Corr
	return { n = 0, big = 0, max = 0 }
end
local function addCorr(c: Corr, jump: number)
	c.n += 1
	c.max = math.max(c.max, jump)
	if jump > BIG then
		c.big += 1
	end
end

-- One second of measurements.
-- own = your body (studs), turn = your heading (degrees), stick = your blade (studs).
type Bucket = {
	frames: number,
	rollbacks: number,
	own: Corr,
	turn: Corr,
	stick: Corr,
	puck: Corr,
	others: Corr,
	ping: number,
	kbps: number,
}
local function newBucket(): Bucket
	return {
		frames = 0,
		rollbacks = 0,
		own = newCorr(),
		turn = newCorr(),
		stick = newCorr(),
		puck = newCorr(),
		others = newCorr(),
		ping = 0,
		kbps = 0,
	}
end

local TURN_MIN = 1 -- degrees; a heading correction smaller than this isn't counted
local STICK_MIN = 0.1 -- studs; the blade moves fast, so its threshold is higher than the body's

-- Match totals (from the first faceoff to the end screen).
type Totals = {
	seconds: number,
	frames: number,
	minFps: number,
	ping: number,
	pingMax: number,
	kbps: number,
	rollbacks: number,
	own: Corr,
	turn: Corr,
	stick: Corr,
	puck: Corr,
	others: Corr,
}
local function newTotals(): Totals
	return {
		seconds = 0,
		frames = 0,
		minFps = math.huge,
		ping = 0,
		pingMax = 0,
		kbps = 0,
		rollbacks = 0,
		own = newCorr(),
		turn = newCorr(),
		stick = newCorr(),
		puck = newCorr(),
		others = newCorr(),
	}
end

local current = newBucket()
local history: { Bucket } = {} -- the last WINDOW full seconds, newest last
local totals = newTotals()
local inMatch = false
local counting = true -- Live play or practice (no match)
local bucketStart = os.clock()

local rollbacks = 0
RunService.Rollback:Connect(function()
	rollbacks += 1
end)
local seen = 0

-- Last drawn state per root part: { position, velocity }.
local last: { [BasePart]: { Vector3 } } = {}
local lastTime = 0
local lastHeading: number? = nil -- your heading and turn rate last frame
local lastTurnVel = 0

local function wrapAngle(a: number): number
	return (a + math.pi) % (2 * math.pi) - math.pi
end

RunService.RenderStepped:Connect(function()
	current.frames += 1
	local now = time() -- simulation time
	local rolled = seen ~= rollbacks
	if rolled then
		current.rollbacks += rollbacks - seen
		seen = rollbacks
	end
	rolled = rolled and counting
	local elapsed = math.max(now - lastTime, 0)
	local function measure(part: BasePart, into: Corr, minJump: number)
		local prev = last[part]
		if rolled and prev then
			local jump = (part.Position - (prev[1] + prev[2] * elapsed)).Magnitude
			if jump > minJump then
				addCorr(into, jump)
			end
		end
	end
	local nextLast: { [BasePart]: { Vector3 } } = {}
	for _, model in skaterFolder:GetChildren() do
		local root = model:FindFirstChild("Root")
		if root and root:IsA("BasePart") then
			local mine = model:GetAttribute("UserId") == player.UserId
			measure(root, if mine then current.own else current.others, JUMP_MIN)
			nextLast[root] = { root.Position, root.AssemblyLinearVelocity }
			if mine then
				-- Your heading: where last frame's heading and turn rate said it would be.
				local heading = (root:GetAttribute("Heading") :: number?) or 0
				local turnVel = (root:GetAttribute("TurnVel") :: number?) or 0
				if rolled and lastHeading then
					local jump = math.deg(math.abs(wrapAngle(heading - (lastHeading + lastTurnVel * elapsed))))
					if jump > TURN_MIN then
						addCorr(current.turn, jump)
					end
				end
				lastHeading, lastTurnVel = heading, turnVel
				local stick = model:FindFirstChild("Stick")
				local blade = stick and stick:FindFirstChild("Blade")
				if blade and blade:IsA("BasePart") then
					measure(blade, current.stick, STICK_MIN)
					nextLast[blade] = { blade.Position, blade.AssemblyLinearVelocity }
				end
			end
		end
	end
	measure(puck, current.puck, JUMP_MIN)
	nextLast[puck] = { puck.Position, puck.AssemblyLinearVelocity }
	last = nextLast
	lastTime = now

	local clock = os.clock()
	if clock - bucketStart >= 1 then
		bucketStart = clock
		current.ping = player:GetNetworkPing() * 1000
		current.kbps = Stats.DataReceiveKbps
		table.insert(history, current)
		if #history > WINDOW then
			table.remove(history, 1)
		end
		if inMatch then
			local t = totals
			t.seconds += 1
			t.frames += current.frames
			t.minFps = math.min(t.minFps, current.frames)
			t.ping += current.ping
			t.pingMax = math.max(t.pingMax, current.ping)
			t.kbps += current.kbps
			t.rollbacks += current.rollbacks
			for _, key in { "own", "turn", "stick", "puck", "others" } do
				local from, to = (current :: any)[key] :: Corr, (t :: any)[key] :: Corr
				to.n += from.n
				to.big += from.big
				to.max = math.max(to.max, from.max)
			end
		end
		current = newBucket()
	end
end)

local NetStats = {}

-- Overlay lines for the last WINDOW seconds, plus the server's health and, with our own input
-- delivery, how many of your inputs the server had to guess (ServerScriptService.NetReport
-- publishes both once a second on ReplicatedStorage.ServerHealth).
function NetStats.lines(): { string }
	local n = #history
	if n == 0 then
		return { " net  measuring..." }
	end
	local frames, rb, own, pk, big, oth = 0, 0, 0, 0, 0, 0
	local turnN, turnMax, stickN, stickMax = 0, 0, 0, 0
	for _, b in history do
		frames += b.frames
		rb += b.rollbacks
		own += b.own.n
		pk += b.puck.n
		big += b.puck.big
		oth += b.others.n
		turnN += b.turn.n
		turnMax = math.max(turnMax, b.turn.max)
		stickN += b.stick.n
		stickMax = math.max(stickMax, b.stick.max)
	end
	local newest = history[n]
	local perMin = 60 / n
	local health = ReplicatedStorage:FindFirstChild("ServerHealth")
	local server = " server  -"
	if health then
		server = string.format(
			" server  %2.0f sim steps/s  %2.0f fps  worst frame %3.0f ms",
			(health:GetAttribute("SimHz") :: number?) or 0,
			(health:GetAttribute("FrameHz") :: number?) or 0,
			(health:GetAttribute("WorstMs") :: number?) or 0
		)
	end
	-- Your inputs (NetReport, last second), for the delivery in use (F8). OWN
	-- (Simulation.InputNet): frames the server had to guess, and how early inputs arrive.
	-- roblox (InputActions): no input timing; compare it by rollbacks and your fixes above.
	local ownRoot: Instance? = nil
	for _, model in skaterFolder:GetChildren() do
		if model:GetAttribute("UserId") == player.UserId then
			ownRoot = model:FindFirstChild("Root")
		end
	end
	local ownDelivery = ownRoot ~= nil and ownRoot:GetAttribute("OwnInput") == true
	local inputs = " inputs  delivery " .. (if ownDelivery then "OWN" else "roblox") .. " (F8)"
	local stat = ownDelivery and health and health:GetAttribute("Miss_" .. player.UserId)
	if typeof(stat) == "string" then
		local parts = string.split(stat, "/")
		local count, steps = tonumber(parts[1]) or 0, tonumber(parts[2]) or 0
		local pct = if steps > 0 then count / steps * 100 else 0
		inputs ..= string.format("  missed %3.0f%%  worst arrival %s frames early", pct, parts[3] or "?")
	end
	return {
		string.format(" net  %3.0f fps  ping %3.0f ms  in %5.1f kbps  rollbacks %4.1f/s", frames / n, newest.ping, newest.kbps, rb / n),
		string.format(" fixes/min  you %3.0f  puck %3.0f (%d big)  others %4.0f", own * perMin, pk * perMin, big, oth * perMin),
		string.format(
			" your fixes/min  turn %3.0f (max %4.1f deg)  stick %3.0f (max %4.2f studs)",
			turnN * perMin,
			turnMax,
			stickN * perMin,
			stickMax
		),
		server,
		inputs,
	}
end

local function device(): string
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		return "touch"
	elseif UserInputService.GamepadEnabled and not UserInputService.MouseEnabled then
		return "gamepad"
	end
	return "keyboard"
end

-- Match averages, sent once at the end screen.
local function sendReport()
	local t = totals
	local remote = ReplicatedStorage:FindFirstChild("NetReport")
	if t.seconds < 5 or not (remote and remote:IsA("RemoteEvent")) then
		return
	end
	local minutes = t.seconds / 60
	remote:FireServer({
		seconds = t.seconds,
		fps = t.frames / t.seconds,
		minFps = t.minFps,
		ping = t.ping / t.seconds,
		pingMax = t.pingMax,
		kbps = t.kbps / t.seconds,
		rollbacks = t.rollbacks / t.seconds,
		ownPerMin = t.own.n / minutes,
		ownMax = t.own.max,
		puckPerMin = t.puck.n / minutes,
		puckBig = t.puck.big,
		puckMax = t.puck.max,
		othersPerMin = t.others.n / minutes,
		othersMax = t.others.max,
		turnPerMin = t.turn.n / minutes,
		turnMax = t.turn.max,
		stickPerMin = t.stick.n / minutes,
		stickMax = t.stick.max,
		device = device(),
	})
end

task.spawn(function()
	local match = ReplicatedStorage:WaitForChild("Match")
	local function onState()
		local state = match:GetAttribute("State")
		counting = state == "Live" or state == "Waiting" or state == nil
		if state == "End" then
			if inMatch then
				sendReport()
			end
			inMatch = false
		elseif state == "Waiting" or state == nil then
			inMatch = false -- called off (a team emptied): nothing to report
		elseif not inMatch then
			inMatch = true
			totals = newTotals()
		end
	end
	match:GetAttributeChangedSignal("State"):Connect(onState)
	onState()
end)

return NetStats
