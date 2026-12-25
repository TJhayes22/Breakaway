--!strict
-- ReplayCamera: plans the goal replay's camera (used by ReplayController, client only).
--
-- The whole play is already recorded, so the path is worked out before playback instead of
-- chasing: it knows every turn in advance and stays smooth.
--   * It follows the shooter from behind and to one side (whichever has the clearer view),
--     looking between them and the puck. It always faces the net they attack, so
--     stickhandling and passes don't swing it around.
--   * Once the puck leaves the shooter's stick it glides over to the puck and follows it to
--     the net. With no shooter to be found it follows the puck all the way.
--   * After the goal it steps back and stays on the net, wherever the puck goes.
--   * It stays inside the boards and goes over a net rather than through it.
-- Settings: Config.Replay.Camera.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)
local PuckRink = require(ReplicatedStorage.Simulation.PuckRink)

local RP = Config.Replay
local C = RP.Camera
local R, G = Config.Rink, Config.Goal

local RATE = 60 -- path points per second of playback
local FACE_PAST = 15 -- it faces a point this far past the end boards, so being near the net doesn't swing it
local LOOK_HEIGHT = 1.5 -- above the ice, while following the shooter
local LOOK_LEAD = 8 -- studs from the shooter toward the puck that it looks, at most

export type Path = { spots: { Vector3 }, looks: { Vector3 }, rolls: { number }, fovs: { number } }

local ReplayCamera = {}

-- Playback time -> recording time. Holds clipEnd once the clip is over.
function ReplayCamera.clipTime(elapsed: number, clipStart: number, slowFrom: number, clipEnd: number): number
	local normal = slowFrom - clipStart
	local slow = (RP.SlowSeconds + RP.SlowAfter) / RP.SlowSpeed
	local t = if elapsed < normal
		then clipStart + elapsed
		else slowFrom + math.min(elapsed - normal, slow) * RP.SlowSpeed + math.max(0, elapsed - normal - slow)
	return math.min(t, clipEnd)
end

-- Gaussian smoothing over `time` seconds either way. Works on numbers and Vector3s.
local function smooth(list: { any }, time: number): { any }
	local sigma = time * RATE
	local reach = math.ceil(sigma * 2.5)
	if reach < 1 then
		return list
	end
	local weights = {}
	local total = 0
	for k = -reach, reach do
		local w = math.exp(-k * k / (2 * sigma * sigma))
		weights[k] = w
		total += w
	end
	local out = table.create(#list)
	for i = 1, #list do
		local sum = list[math.clamp(i - reach, 1, #list)] * weights[-reach]
		for k = -reach + 1, reach do
			sum += list[math.clamp(i + k, 1, #list)] * weights[k]
		end
		out[i] = sum / total
	end
	return out
end

-- Keeps a camera spot inside the boards and out of the nets.
local function allowed(p: Vector3): Vector3
	local start = p
	for _ = 1, 2 do
		local over = PuckRink.wallDistance(p.X, p.Z) + C.WallMargin
		if over > 0 then
			local nx, nz = PuckRink.wallNormal(p.X, p.Z)
			p -= Vector3.new(nx, 0, nz) * over
		end
	end
	-- Pushed toward the puck by the boards: go up a little instead of getting too close.
	p += Vector3.new(0, 0.4 * (p - start).Magnitude, 0)
	for _, side in { -1, 1 } do
		local behind = (p.X - R.Center.X) * side - (R.HalfLength - G.LineFromEnd)
		if behind > -1 and behind < G.BaseDepth + 1 and math.abs(p.Z - R.Center.Z) < G.Width / 2 + 1 then
			p = Vector3.new(p.X, math.max(p.Y, R.IceY + G.Height + 1.5), p.Z)
		end
	end
	return p
end

local function blend(a: number, b: number, t: number): number
	return a + (b - a) * t
end

function ReplayCamera.plan(
	puckAt: (t: number) -> Vector3?,
	shooterAt: (t: number) -> Vector3?,
	released: number, -- recording time the puck left the shooter's stick
	bodiesAt: (t: number) -> { Vector3 },
	clipStart: number,
	slowFrom: number,
	goalT: number,
	clipEnd: number
): Path?
	local count = math.ceil(RP.Duration * RATE) + 1
	local goal = puckAt(goalT)
	if not goal then
		return nil
	end
	local face = Vector3.new(R.Center.X + math.sign(goal.X - R.Center.X) * (R.HalfLength + FACE_PAST), 0, R.Center.Z)
	local net = Vector3.new(R.Center.X + math.sign(goal.X - R.Center.X) * (R.HalfLength - G.LineFromEnd), R.IceY + 1, R.Center.Z)
	-- When the shot happens on screen (the slow part stretches time).
	local shotAt = released - clipStart
	if released > slowFrom then
		shotAt = slowFrom - clipStart + (released - slowFrom) / RP.SlowSpeed
	end
	local pucks: { Vector3 } = table.create(count)
	local subjects: { Vector3 } = table.create(count) -- what the camera moves with, on the ice
	local aims: { Vector3 } = table.create(count) -- what it looks at
	local yaws: { number } = table.create(count)
	local after: { number } = table.create(count) -- 0 until the goal, then up to 1
	local shots: { number } = table.create(count) -- 0 = following the shooter, 1 = the puck
	for i = 1, count do
		local t = ReplayCamera.clipTime((i - 1) / RATE, clipStart, slowFrom, clipEnd)
		local puck = puckAt(t)
		if not puck then
			return nil
		end
		local g = math.clamp((t - goalT) / C.GoalTime, 0, 1)
		g = g * g * (3 - 2 * g)
		after[i] = g
		puck = puck:Lerp(net, g)
		pucks[i] = puck
		local body = if released > clipStart then shooterAt(t) else nil
		local s = 1
		local subject, aim = puck, puck
		if body then
			s = math.clamp(((i - 1) / RATE - shotAt) / C.SwitchTime, 0, 1)
			s = s * s * (3 - 2 * s)
			local toPuck = (puck - body) * Vector3.new(1, 0, 1)
			local lead = toPuck / 2
			if lead.Magnitude > LOOK_LEAD then
				lead = lead.Unit * LOOK_LEAD
			end
			local onBody = Vector3.new(body.X, R.IceY + LOOK_HEIGHT, body.Z) + lead
			subject, aim = body:Lerp(puck, s), onBody:Lerp(puck, s)
		end
		shots[i] = s
		subjects[i] = Vector3.new(subject.X, R.IceY, subject.Z)
		aims[i] = aim + Vector3.new(0, C.GoalUp * g, 0)
		yaws[i] = math.atan2((face.Z - subject.Z) * math.sign(face.X - R.Center.X), math.abs(face.X - subject.X))
			+ (if face.X < R.Center.X then math.pi else 0)
	end
	yaws = smooth(yaws, C.TurnSmooth)
	local followed: { Vector3 } = smooth(subjects, C.MoveSmooth)

	local function spotsFor(side: number): { Vector3 }
		local spots = table.create(count)
		for i = 1, count do
			local s = shots[i]
			local angle = yaws[i] + math.pi + side * math.rad(blend(C.SideAngle, C.ShotSideAngle, s))
			local distance = blend(C.Distance, C.ShotDistance, s) + C.GoalBack * after[i]
			local height = blend(C.Height, C.ShotHeight, s)
			local p = followed[i]
			spots[i] = allowed(Vector3.new(p.X + math.cos(angle) * distance, p.Y + height, p.Z + math.sin(angle) * distance))
		end
		spots = smooth(spots, C.MoveSmooth / 2)
		for i = 1, count do
			spots[i] = allowed(spots[i])
		end
		return spots
	end
	-- The side with fewer bodies in the way and less squeezing against the boards.
	local left, right = spotsFor(-1), spotsFor(1)
	local badLeft, badRight = 0, 0
	for i = 1, count, 15 do
		local bodies = bodiesAt(ReplayCamera.clipTime((i - 1) / RATE, clipStart, slowFrom, clipEnd))
		local function bad(spot: Vector3): number
			local line = pucks[i] - spot
			local len = math.max(line.Magnitude, 0.1)
			local score = math.max(C.ShotDistance / 2 - len, 0)
			for _, b in bodies do
				local along = (b - spot):Dot(line) / len
				if along > 0 and along < len - 1 and (b - spot - line / len * along).Magnitude < 1.2 then
					score += 0.3
				end
			end
			return score
		end
		badLeft += bad(left[i])
		badRight += bad(right[i])
	end
	local spots = if badLeft < badRight then left else right

	local looks: { Vector3 } = smooth(aims, C.LookSmooth)
	-- A hard shot can outrun the smoothed view: turn just enough to keep the puck in it.
	local most = math.rad(C.PuckMaxAngle)
	for i = 1, count do
		local toLook, toPuck = looks[i] - spots[i], pucks[i] - spots[i]
		local off = toLook:Angle(toPuck)
		if off > most then
			looks[i] = spots[i] + toLook.Unit:Lerp(toPuck.Unit, (off - most) / off).Unit * toPuck.Magnitude
		end
	end
	looks = smooth(looks, C.LookSmooth / 3)
	local rolls: { number }, fovs: { number } = table.create(count), table.create(count)
	for i = 1, count do
		local a, b = math.max(i - 1, 1), math.min(i + 1, count)
		local span = (b - a) / RATE
		local turning = (yaws[b] - yaws[a]) / span
		rolls[i] = math.rad(math.clamp(turning * C.Bank, -C.BankMax, C.BankMax))
		fovs[i] = blend(C.Fov, C.ShotFov, shots[i])
	end
	rolls, fovs = smooth(rolls, 0.15), smooth(fovs, 0.2)
	return { spots = spots, looks = looks, rolls = rolls, fovs = fovs }
end

-- The camera at a playback time: where it is, and its field of view.
function ReplayCamera.at(path: Path, elapsed: number): (CFrame, number)
	local count = #path.spots
	local x = math.clamp(elapsed * RATE + 1, 1, count)
	local i = math.min(math.floor(x), count - 1)
	local f = x - i
	local spot = path.spots[i]:Lerp(path.spots[i + 1], f)
	local look = path.looks[i]:Lerp(path.looks[i + 1], f)
	local cf = CFrame.lookAt(spot, look) * CFrame.Angles(0, 0, -blend(path.rolls[i], path.rolls[i + 1], f))
	local kick = C.StartFovKick * math.exp(-elapsed / C.StartFovTime)
	return cf, blend(path.fovs[i], path.fovs[i + 1], f) + kick
end

return ReplayCamera
