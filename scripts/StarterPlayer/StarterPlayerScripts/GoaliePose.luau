--!strict
-- GoaliePose: the small motion of a goalie's drawn body (docs/CHARACTER_PLAN.md §25). Client only,
-- look only: the hit boxes don't move with it, so everything here is kept small
-- (Config.Look.GoalieMotion). The legs and pads never move. Each frame:
--   * the mask turns to follow the puck,
--   * the upper body tips the way the goalie slides,
--   * the upper body bobs slowly while waiting, quicker with the puck near, and holds still
--     while a shot is coming (the Root's ShotTicks, GoalieSim).
-- The crouch is baked into the pieces; the pivots below are the crouched hip and neck.
--
-- step() returns the torso and head poses in the Root's frame, like SkaterPose.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)

local L = Config.Look
local M = L.GoalieMotion

local GoaliePose = {}

export type State = {
	yaw: number, -- mask, eased (radians; + is left / up)
	pitch: number,
	roll: number, -- slide lean, eased (degrees; + is left)
	bob: number, -- 0..1: how strong the bob is
	phase: number, -- of the bob, radians
	hip: Vector3, -- pivots in the Root's frame
	neck: Vector3,
}

-- rootY: the Root's center above the ice (the body template's Origin).
function GoaliePose.new(rootY: number): State
	local lean = math.rad(L.GoalieCrouch.Lean)
	local hipY = L.Pose.HipY - L.GoalieCrouch.Drop
	local up = L.Pose.NeckY - L.Pose.HipY
	return {
		yaw = 0,
		pitch = 0,
		roll = 0,
		bob = 0,
		phase = math.random() * 2 * math.pi, -- so the two goalies don't bob together
		hip = Vector3.new(0, hipY - rootY, 0),
		neck = Vector3.new(0, hipY + up * math.cos(lean) - rootY, -up * math.sin(lean)),
	}
end

-- Moves x toward target with time constant tau.
local function ease(x: number, target: number, tau: number, dt: number): number
	return x + (target - x) * (1 - math.exp(-dt / tau))
end

local function turnAround(pivot: Vector3, turn: CFrame): CFrame
	return CFrame.new(pivot) * turn * CFrame.new(-pivot)
end

-- Advances one goalie's pose by dt. `drawn` is its body as drawn this frame.
function GoaliePose.step(s: State, root: BasePart, drawn: CFrame, puck: BasePart?, dt: number): (CFrame, CFrame)
	if not M.Enabled then
		return CFrame.identity, CFrame.identity
	end
	local yaw, pitch, rate = 0, 0, M.BobRate
	if puck then
		local to = drawn:PointToObjectSpace(puck.Position) - s.neck
		local flat = math.sqrt(to.X * to.X + to.Z * to.Z)
		if flat > 0.1 then
			yaw = math.clamp(math.atan2(-to.X, -to.Z), -math.rad(M.HeadYawMax), math.rad(M.HeadYawMax))
			pitch = math.clamp(math.atan2(to.Y, flat), -math.rad(M.HeadDownMax), math.rad(M.HeadUpMax))
		end
		if flat < M.BobNearDistance then
			rate = M.BobRateNear
		end
	end
	s.yaw = ease(s.yaw, yaw, M.HeadTime, dt)
	s.pitch = ease(s.pitch, pitch, M.HeadTime, dt)

	local side = root.AssemblyLinearVelocity:Dot(drawn.RightVector) -- + is to its right
	s.roll = ease(s.roll, -math.clamp(side / M.SlideFullSpeed, -1, 1) * M.SlideLean, M.SlideTime, dt)

	local shot = ((root:GetAttribute("ShotTicks") :: number?) or -1) >= 0
	s.bob = ease(s.bob, if shot then 0 else 1, M.BobStopTime, dt)
	s.phase = (s.phase + 2 * math.pi * rate * dt) % (2 * math.pi)
	local dip = M.BobDepth * s.bob * (0.5 - 0.5 * math.cos(s.phase))

	local torso = CFrame.new(0, -dip, 0) * turnAround(s.hip, CFrame.Angles(0, 0, math.rad(s.roll)))
	local head = torso * turnAround(s.neck, CFrame.Angles(0, s.yaw, 0) * CFrame.Angles(s.pitch, 0, 0))
	return torso, head
end

return GoaliePose
