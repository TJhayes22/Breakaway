--!strict
-- SkaterInput: a skater's inputs, stored as attributes on its Root (docs/MULTIPLAYER_PLAN.md).
--
-- Used for skaters whose inputs don't come from this machine's InputActions:
--   * server-driven skaters (the test bot now, AI goalies later): the server's BotBrain
--     writes them inside the simulation;
--   * (stage 2) other players: the server copies each player's inputs here so every client
--     can simulate every skater.
-- clean() is used on every path (Simulation's readInput too), so a skater behaves the same
-- whichever way its inputs arrive.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Config)

export type Input = {
	move: Vector2,
	sprint: boolean,
	carve: boolean,
	jump: boolean,
	hardStop: boolean,
	resetPuck: boolean,
	aim: Vector2,
	bladeSteps: number,
}

local SkaterInput = {}

-- Root attribute names.
SkaterInput.MOVE = "InMove"
SkaterInput.AIM = "InAim"
SkaterInput.BLADE = "InBlade"
SkaterInput.FLAGS = "InFlags"

local SPRINT, CARVE, JUMP, HARD_STOP, RESET = 1, 2, 4, 8, 16

local function vec2(v: any): Vector2
	if typeof(v) ~= "Vector2" or v.X ~= v.X or v.Y ~= v.Y then
		return Vector2.zero
	end
	return v
end

-- Round to a fixed grid, so a value survives being stored in an attribute unchanged and
-- every machine simulates with exactly the same number. 1/4096 of the aim range is far
-- finer than one mouse pixel of stick movement (~0.0018).
local GRID = 4096
local function q(x: number): number
	return math.round(x * GRID) / GRID
end

-- Clamp every field to its legal range and round it to the grid. Used for every skater's
-- inputs, however they arrive (InputActions, bots, or attributes).
function SkaterInput.clean(move: Vector2, aim: Vector2, bladeSteps: number, flags: number): Input
	local steps = Config.Stick.BladeAngleSteps
	local b = if bladeSteps == bladeSteps then math.clamp(math.round(bladeSteps), -steps, steps) else 0
	local f = if flags == flags then math.floor(math.clamp(flags, 0, 31)) else 0
	if move.X ~= move.X or move.Y ~= move.Y then
		move = Vector2.zero
	end
	if aim.X ~= aim.X or aim.Y ~= aim.Y then
		aim = Vector2.zero
	end
	return {
		move = Vector2.new(q(math.clamp(move.X, -1, 1)), q(math.clamp(move.Y, -1, 1))),
		sprint = bit32.btest(f, SPRINT),
		carve = bit32.btest(f, CARVE),
		jump = bit32.btest(f, JUMP),
		hardStop = bit32.btest(f, HARD_STOP),
		resetPuck = bit32.btest(f, RESET),
		aim = Vector2.new(q(math.clamp(aim.X, -1, 1)), q(math.clamp(aim.Y, 0, 1))),
		bladeSteps = b,
	}
end

function SkaterInput.read(root: BasePart): Input
	local blade = root:GetAttribute(SkaterInput.BLADE)
	local flags = root:GetAttribute(SkaterInput.FLAGS)
	return SkaterInput.clean(
		vec2(root:GetAttribute(SkaterInput.MOVE)),
		vec2(root:GetAttribute(SkaterInput.AIM)),
		if typeof(blade) == "number" then blade else 0,
		if typeof(flags) == "number" then flags else 0
	)
end

local function setIfChanged(root: BasePart, name: string, value: any)
	if root:GetAttribute(name) ~= value then
		root:SetAttribute(name, value)
	end
end

-- The button inputs packed into one number (the same bits clean() reads).
function SkaterInput.flags(input: Input): number
	return (if input.sprint then SPRINT else 0)
		+ (if input.carve then CARVE else 0)
		+ (if input.jump then JUMP else 0)
		+ (if input.hardStop then HARD_STOP else 0)
		+ (if input.resetPuck then RESET else 0)
end

-- Write inputs as attributes. Only call inside the simulation (BindToSimulation).
function SkaterInput.write(root: BasePart, input: Input)
	local flags = SkaterInput.flags(input)
	setIfChanged(root, SkaterInput.MOVE, input.move)
	setIfChanged(root, SkaterInput.AIM, input.aim)
	setIfChanged(root, SkaterInput.BLADE, input.bladeSteps)
	setIfChanged(root, SkaterInput.FLAGS, flags)
end

return SkaterInput
