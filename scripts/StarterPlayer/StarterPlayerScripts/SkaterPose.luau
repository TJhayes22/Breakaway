--!strict
-- SkaterPose: how a skater's drawn body moves (docs/CHARACTER_PLAN.md §20). Client only, look
-- only: it never touches the Root, the stick or anything the simulation reads.
--
-- The body is three rigid groups (groupOf): the legs (and their cuffs), the torso (jersey, stripes,
-- collar, the text plates) and the head (head, face, helmet, visor). Each frame step() reads
-- the Root's attributes, which the simulation sets every step:
--   * Carving (Ctrl): crouch. The upper body sinks and leans forward around the hips.
--   * TurnVel: the upper body leans into the turn, left or right: a lot while carving, a little
--     in a normal turn (§24).
--   * Sprinting (Shift): a slight forward lean.
--   * Airborne: a tuck in the air (the pants pull up under the jersey, a little lean), and
--     on landing (Airborne true -> false) a squash that springs back.
--   * DownFrames > 0 (knocked down): standing pose, so the tumble looks as it always has.
-- The head tilts back part of the lean around the neck, so the face keeps looking ahead. Then it
-- turns to where the player is free looking (§23), from the skater model's HeadYaw / HeadPitch.
-- The pants don't move for a crouch: the jersey slides down over them, which reads as bent
-- legs without resizing anything.
--
-- step() returns each group's pose in the Root's frame (the body's Origin): a piece is drawn
-- at drawnRoot * groupPose * pieceOffset.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)

local P = Config.Look.Pose
local C = Config.Skater
local HEAD_EASE = Config.Look.HeadTurn.EaseTime

local SkaterPose = {}

export type Group = "Legs" | "Torso" | "Head"

export type State = {
	crouch: number, -- 0..1, eased
	sprint: number, -- 0..1, eased
	roll: number, -- lean into the turn, eased (degrees; + is left)
	tuck: number, -- 0..1, eased
	land: number, -- 1 on touching down, then fades
	airborne: boolean, -- last frame's Airborne
	headYaw: number, -- free look, eased (radians; + is left / up)
	headPitch: number,
	hip: Vector3, -- pivots in the Root's frame
	neck: Vector3,
}

local LEG_PIECES = {
	Pants = true, LegL = true, LegR = true, CuffL = true, CuffR = true,
	PadBase = true, PadTrim = true, PadBoot = true, -- goalie
}
local HEAD_PIECES = {
	Head = true, Face = true, Shell = true, Trim = true, Vents = true, Rivets = true, Visor = true,
	Mask = true, Cage = true, MaskVents = true, -- goalie
}

-- Which group a body piece (by its template name) moves with.
function SkaterPose.groupOf(name: string): Group
	if LEG_PIECES[name] then
		return "Legs"
	elseif HEAD_PIECES[name] then
		return "Head"
	end
	return "Torso"
end

-- rootY: the Root's center above the ice (the body template's Origin).
function SkaterPose.new(rootY: number): State
	return {
		crouch = 0,
		sprint = 0,
		roll = 0,
		tuck = 0,
		land = 0,
		airborne = false,
		headYaw = 0,
		headPitch = 0,
		hip = Vector3.new(0, P.HipY - rootY, 0),
		neck = Vector3.new(0, P.NeckY - rootY, 0),
	}
end

-- Moves x toward target with time constant tau.
local function ease(x: number, target: number, tau: number, dt: number): number
	return x + (target - x) * (1 - math.exp(-dt / tau))
end

-- A forward lean of `deg` degrees around `pivot` (front is -Z: the top goes toward -Z).
local function leanAround(pivot: Vector3, deg: number): CFrame
	return CFrame.new(pivot) * CFrame.Angles(-math.rad(deg), 0, 0) * CFrame.new(-pivot)
end

-- A sideways lean of `deg` degrees around `pivot` (+ is left: the top goes toward -X).
local function rollAround(pivot: Vector3, deg: number): CFrame
	return CFrame.new(pivot) * CFrame.Angles(0, 0, math.rad(deg)) * CFrame.new(-pivot)
end

-- Advances one skater's pose by dt and returns the legs, torso and head poses.
function SkaterPose.step(s: State, root: BasePart, dt: number): (CFrame, CFrame, CFrame)
	local airborne = root:GetAttribute("Airborne") == true
	local down = ((root:GetAttribute("DownFrames") :: number?) or 0) > 0
	if down then
		-- Knocked down: the body follows the Root's tumble exactly, as before.
		s.crouch, s.sprint, s.tuck, s.land, s.airborne = 0, 0, 0, 0, airborne
		s.headYaw, s.headPitch, s.roll = 0, 0, 0
		return CFrame.identity, CFrame.identity, CFrame.identity
	end
	if s.airborne and not airborne then
		s.land = 1
	end
	s.airborne = airborne
	local carving = root:GetAttribute("Carving") == true
	s.crouch = ease(s.crouch, if carving then 1 else 0, P.CrouchTime, dt)
	-- Into the turn, by how much of the full turn rate is used. None in the air.
	local turnVel = (root:GetAttribute("TurnVel") :: number?) or 0
	local share = math.clamp(turnVel / ((if carving then C.CarveTurnRate else C.TurnRate) * P.RollFullAt), -1, 1)
	local roll = if airborne then 0 else share * (if carving then P.CarveRoll else P.TurnRoll)
	s.roll = ease(s.roll, roll, P.RollTime, dt)
	s.sprint = ease(s.sprint, if root:GetAttribute("Sprinting") == true then 1 else 0, P.SprintTime, dt)
	s.tuck = ease(s.tuck, if airborne then 1 else 0, P.TuckTime, dt)
	s.land *= math.exp(-dt / P.LandTime)

	local sink = math.min(P.MaxSink, P.CrouchSink * s.crouch + P.LandSink * s.land)
	local lean = math.max(P.CrouchLean * s.crouch, P.SprintLean * s.sprint) + P.TuckLean * s.tuck + P.LandLean * s.land
	local torso = CFrame.new(0, -sink, 0) * rollAround(s.hip, s.roll) * leanAround(s.hip, lean)
	local model = root.Parent :: Instance
	s.headYaw = ease(s.headYaw, (model:GetAttribute("HeadYaw") :: number?) or 0, HEAD_EASE, dt)
	s.headPitch = ease(s.headPitch, (model:GetAttribute("HeadPitch") :: number?) or 0, HEAD_EASE, dt)
	local turn = CFrame.new(s.neck) * CFrame.Angles(0, s.headYaw, 0) * CFrame.Angles(s.headPitch, 0, 0) * CFrame.new(-s.neck)
	local head = torso * leanAround(s.neck, -P.HeadCounter * lean) * rollAround(s.neck, -P.RollCounter * s.roll) * turn
	local legs = CFrame.new(0, P.TuckLift * s.tuck, 0)
	return legs, torso, head
end

return SkaterPose
