--!strict
-- BotBrain: decides a server-driven skater's inputs each simulation step, on the SERVER only
-- (docs/MULTIPLAYER_PLAN.md stage 1). The result goes into the skater's input attributes
-- (SkaterInput), the same place a remote player's inputs will live, so clients see a bot
-- exactly like another human.
--
-- Brains, chosen by the skater model's "Brain" attribute:
--   "Scripted" (default): copies test commands set on the model by DevTestHarness / MCP:
--     CmdMove (Vector2), CmdAim (Vector2), CmdBlade (number), CmdFlags (number, see SkaterInput).
--   "Goalie": nothing here. AI goalies have no inputs: Simulation.GoalieSim moves them on
--     every machine (docs/MATCH_PLAN.md §11).

local SkaterInput = require(script.Parent.SkaterInput)

local BotBrain = {}

local function vec2(v: any, default: Vector2): Vector2
	return if typeof(v) == "Vector2" then v else default
end

local function num(v: any): number
	return if typeof(v) == "number" then v else 0
end

function BotBrain.step(model: Model, root: BasePart, _dt: number)
	local brain = model:GetAttribute("Brain") or "Scripted"
	if brain == "Scripted" then
		local input = SkaterInput.clean(
			vec2(model:GetAttribute("CmdMove"), Vector2.zero),
			vec2(model:GetAttribute("CmdAim"), Vector2.new(0, 0.5)),
			num(model:GetAttribute("CmdBlade")),
			num(model:GetAttribute("CmdFlags"))
		)
		SkaterInput.write(root, input)
	end
end

return BotBrain
