--!strict
-- TutorialSteps: what the tutorial teaches, in order (docs/LOBBY_PLAN.md §16). The server
-- (ServerScriptService.Tutorial) decides when a step is done; the screens (TutorialHud,
-- TutorialMarkers) show it. Positions are on the ice (Y is ignored); the rink runs along X.
--   Rings: skate through `spots` in order.
--   Box: come to a stop inside the box around `spots[1]`.
--   Push: push the puck `need` times, at least `distance` studs each.
--   Carry: take the puck through the gates at `spots`, each `size` to either side.
--   Pass: slide the puck over the targets at `spots` (radius `size`) from `distance` or more away.
--   Shoot: a goal in the net at `spots[1]`. With `goalie`, an Easy one is in it.

export type Step = {
	kind: string,
	title: string,
	text: string,
	keys: { { string } }, -- key ("{Stop}": the player's, by its SettingsList id), what it does
	hint: string, -- shown after HintAfter seconds without progress
	touchKeys: { { string } }, -- the same two for touch screens (TouchControls)
	touchHint: string,
	need: number,
	start: Vector3, -- you're put here for the step, facing spots[1] (or down the rink, +X)
	spots: { Vector3 },
	size: number?,
	distance: number?,
	goalie: boolean?,
	done: string?, -- instead of "Nice!"
}

local TutorialSteps = {}

TutorialSteps.Start = Vector3.new(-64, 0, 0)
TutorialSteps.StartHeading = -math.pi / 2 -- toward +X
TutorialSteps.PuckWaits = Vector3.new(66, 0, 30) -- out of the way until it's needed

TutorialSteps.HintAfter = 20 -- s
TutorialSteps.SkipAfter = 45 -- s
TutorialSteps.NiceTime = 1.1 -- s from "Nice!" to the fade to the next step
TutorialSteps.FadeTime = 0.2 -- s to black, and back

TutorialSteps.RingRadius = 4.5

local NET = Vector3.new(77, 0, 0) -- the east goal line
local SHOOT_FROM = Vector3.new(44, 0, 0)
TutorialSteps.Net = "Away" -- whose net that is

TutorialSteps.List = {
	{
		kind = "Rings",
		title = "SKATE",
		text = "Skate through the glowing rings",
		keys = { { "{Forward}", "Skate" }, { "{Left}  {Right}", "Turn" } },
		hint = "Follow the arrow on the ice. The mouse moves your stick, not your view.",
		touchKeys = { { "LEFT THUMB", "Skate and turn" }, { "PAST EDGE", "Sprint" } },
		touchHint = "Hold your left thumb and push up to skate, sideways to turn.",
		need = 3,
		start = TutorialSteps.Start,
		spots = { Vector3.new(-34, 0, -6), Vector3.new(-10, 0, 10), Vector3.new(14, 0, -4) },
	},
	{
		kind = "Box",
		title = "STOP",
		text = "Stop inside the box",
		keys = { { "{Stop}", "Hold to stop" } },
		hint = "Skate in, then hold {Stop} until you stand still. Missed it? Turn around and try again.",
		touchKeys = { { "STOP", "Hold to stop" } },
		touchHint = "Skate in, then hold STOP until you stand still. Missed it? Turn around.",
		need = 1,
		start = Vector3.new(6, 0, 0),
		spots = { Vector3.new(46, 0, 0) },
		size = 7,
	},
	{
		kind = "Push",
		title = "MOVE YOUR STICK",
		text = "Push the puck with your blade",
		keys = { { "Mouse", "Move your stick" }, { "{Puck}", "Bring the puck back" } },
		hint = "Push the mouse forward to slide your blade into the puck.",
		touchKeys = { { "RIGHT THUMB", "Drag your stick" }, { "PUCK", "Bring the puck back" } },
		touchHint = "Drag up on the right side to slide your blade into the puck.",
		need = 2,
		start = Vector3.new(-14, 0, 0),
		spots = {},
		distance = 4,
	},
	{
		kind = "Carry",
		title = "CARRY",
		text = "Carry the puck through the gates",
		keys = { { "{Forward}", "Skate" }, { "Mouse", "Blade behind the puck" } },
		hint = "Go slowly and keep your blade behind the puck. {Puck} brings it back.",
		touchKeys = { { "LEFT THUMB", "Skate" }, { "RIGHT THUMB", "Blade behind the puck" } },
		touchHint = "Go slowly, blade behind the puck. PUCK brings it back.",
		need = 4,
		start = Vector3.new(46, 0, 0),
		spots = { Vector3.new(26, 0, 6), Vector3.new(8, 0, -6), Vector3.new(-10, 0, 6), Vector3.new(-28, 0, -4) },
		size = 5,
	},
	{
		kind = "Pass",
		title = "PASS",
		text = "Pass the puck over the target",
		keys = { { "Mouse", "Sweep through the puck" }, { "{Puck}", "Bring the puck back" } },
		hint = "There's no pass button. Aim at the target and sweep your blade through the puck.",
		touchKeys = { { "RIGHT THUMB", "Flick through the puck" }, { "PUCK", "Bring the puck back" } },
		touchHint = "There's no pass button. Aim at the target and flick through the puck.",
		need = 2,
		start = Vector3.new(-16, 0, 0),
		spots = { Vector3.new(-40, 0, 7), Vector3.new(-40, 0, -7) },
		size = 4.5,
		distance = 10,
	},
	{
		kind = "Shoot",
		title = "SHOOT",
		text = "Shoot the puck into the empty net",
		keys = { { "Mouse", "Swing faster: harder" }, { "Scroll", "Tilt blade to lift" } },
		hint = "Skate closer, face the net and swing fast through the puck.",
		touchKeys = { { "RIGHT THUMB", "Flick faster: harder" }, { "LIFT", "Slide up to lift" } },
		touchHint = "Skate closer, face the net and flick fast through the puck.",
		need = 1,
		start = SHOOT_FROM,
		spots = { NET },
		done = "Goal!",
	},
	{
		kind = "Shoot",
		title = "SCORE",
		text = "Now beat the goalie",
		keys = { { "Mouse", "Swing to shoot" }, { "Scroll", "Tilt blade to lift" } },
		hint = "Aim for the corners, or move across the net before you shoot.",
		touchKeys = { { "RIGHT THUMB", "Flick to shoot" }, { "LIFT", "Slide up to lift" } },
		touchHint = "Aim for the corners, or move across the net before you shoot.",
		need = 1,
		start = SHOOT_FROM,
		spots = { NET },
		goalie = true,
		done = "Goal!",
	},
} :: { Step }

return TutorialSteps
