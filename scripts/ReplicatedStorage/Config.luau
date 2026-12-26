--!strict
-- Config: every gameplay tunable lives here so feel can be iterated quickly.
-- Units: studs (1 stud ~= 0.3 m), seconds, radians unless noted.
-- These are starting points for tuning, not final values.

local Config = {}

Config.Skater = {
	BodySize = Vector3.new(2.2, 5.6, 1.4), -- collider (W, H, D); visual rig comes later
	BodyDensity = 0.7,
	-- The puck hitbox starts this far above the ice: pucks on the ice (0.17 tall) slide under
	-- skaters, raised ones hit the body (MULTIPLAYER_PLAN.md Q36). Must stay above the puck.
	HitboxClearance = 0.3,
	EyeHeight = 2.3, -- above body center

	MaxSpeed = 21, -- cruise top speed (~6.4 m/s). Was 30 ("too fast", M0), then 25 ("decrease slightly", 2026-11-25), then 23 (2026-12-25)
	ForwardAccel = 26, -- accel at rest; tapers linearly to 0 at MaxSpeed
	BrakeDecel = 30, -- S while moving forward, at full strength. Was 45: too abrupt
	BrakeRampTime = 0.25, -- brake force eases in over this long, so stops feel smoother
	BackwardMaxSpeed = 10,
	BackwardAccel = 16,
	GlideDecel = 1.2, -- coasting loss per second

	TurnRate = math.rad(150), -- A/D max yaw rate (rad/s)
	TurnAccel = math.rad(700), -- how fast the yaw rate builds/decays (rad/s^2); ~0.2 s to full turn. Was instant
	EdgeGrip = 6, -- how fast sideways velocity bleeds off (1/s); this is what makes it feel like skates
	CarveEfficiency = 0.6, -- share of bled-off sideways speed that is redirected forward

	UprightResponsiveness = 60,

	-- Milestone 2 stage 1 (docs/SKATER_CAMERA_PLAN.md, Q20-Q23).
	SprintMaxSpeed = 25.5, -- top speed while sprinting (Shift + W). Was 32, then 30 (lowered with MaxSpeed, 2026-11-25), then 28 (2026-12-25)
	BackwardSprintMaxSpeed = 17, -- top speed sprinting backwards (Shift + S; 2026-11-29 playtest)
	SprintAccelScale = 1.4, -- thrust multiplier while sprinting (forwards and backwards)
	OverSpeedDecel = 4, -- above the current top speed (sprint just ended): ease down this fast (studs/s^2)
	SprintDuration = 2.75, -- seconds of sprint from a full stamina bar. Was 4 ("goes down too slowly", 2026-12-25)
	StaminaRegenDelay = 1, -- refill starts this long after stamina was last used
	StaminaRegenTime = 6.5, -- empty to full. Was 5 ("given too much", 2026-12-25)
	HardStopDecel = 42, -- C: braking of all horizontal speed (studs/s^2). Was 55, "too instant" (2026-12-23)
	HardStopRampTime = 0.2, -- it eases in over this long. 23 -> 0 in ~0.65 s (was 0.42)
	CarveTurnRate = math.rad(230), -- Ctrl: max yaw rate while carving (TurnRate is 150)
	CarveEdgeGrip = 10, -- Ctrl: sideways bleed while carving (EdgeGrip is 6)

	-- Milestone 2 stage 2: jump (Space), docs/SKATER_CAMERA_PLAN.md Q21.
	JumpHeight = 1.5, -- studs (~0.45 m); ~0.6 s in the air at Config.World.Gravity
	JumpStaminaCost = 0.25, -- share of the stamina bar; no jump with less
	AirTurnRate = math.rad(360), -- A/D yaw rate in the air (a hop-turn); 150 on the ice
	AirTurnAccel = math.rad(2000), -- how fast the yaw rate builds in the air (rad/s^2)
	-- On the ice when the body's bottom is within GroundTolerance of the ice and it isn't
	-- rising faster than GroundMaxRiseSpeed (it rests a hair below its nominal height).
	GroundTolerance = 0.15,
	GroundMaxRiseSpeed = 2,
}

Config.Stick = {
	Handedness = "Right", -- "Right" shot: forehand on the player's right; forehand sweeps right -> left. Was "Left" (2026-11-09 playtest)

	-- Aim arc (radians from straight ahead; positive = to the player's right).
	-- Kept inside the default camera view so the blade never leaves the screen
	-- (was 80/55 deg, which went out of frame; M0 playtest).
	-- Was 48 on the left (forehand wider); matched to the right 2026-11-09 playtest ("move
	-- the whole stick more to the left like the right forehand side").
	ArcLeft = math.rad(58),
	ArcRight = math.rad(58),
	-- Reach: a fixed-length stick that reaches by moving the hands (STICK_DESIGN.md §13).
	-- Studs; skater frame = X right, Y up from the body center, -Z forward, for a right
	-- shot (mirrored for a left shot). aim.Y is the mouse's forward/back position, 0..1.
	Reach = {
		Min = 2.3, -- MIN_REACH: blade distance from body center, fully pulled in. Was 2.6 (2026-11-09 playtest)
		Max = 6.5, -- MAX_REACH: blade distance at full reach, where the lift takes over
		-- The blade is never closer than this in FRONT of the body. A fixed gameplay rule,
		-- deliberately NOT derived from the camera: FOV will be a player setting and must
		-- never change how the stick plays (2026-11-09 playtest: "come back ~1 stud").
		MinBladeForward = 2.3,
		LiftStart = 0.8, -- aim.Y where the reach ends and the lift begins (same mouse travel as before §13)
		LiftBlend = 0.4, -- LIFT_BLEND_DISTANCE: the last this-many studs of reach slow down while the lift fades in (0 = hard corner)
		StickLength = 5.2, -- heel to butt, fixed. Never stretches or telescopes
		Shoulder = Vector3.new(-0.8, 1.6, -0.2), -- top hand's shoulder: the hands stay within ArmLength of it
		-- Longest reach of the hands from the shoulder. A backstop only (§13.8): the rigid stick
		-- with its top swinging to the heel side puts the hands up to ~5.2 from the top hand's
		-- shoulder close in (backhand), and holding them to a shorter arm made the stick whip
		-- around. At 3.2 it bound at full forehand reach (hands 3.24 out). Revisit with arms.
		ArmLength = 5.3,
		-- Close to the body (§13.8, like the Puck recording of 2026-12-20): the stick stays one
		-- rigid piece and its top leans out toward the blade's heel side (left on the forehand,
		-- right on the backhand of a right shot), so it doesn't stand up in front of the view.
		CloseLean = 2.5, -- how far out to the heel side the top of the stick aims when fully pulled in
		CloseBack = 0.8, -- how far back toward the body it aims when fully pulled in
		CloseFull = 0.15, -- reach fraction (0 = Min .. 1 = Max) at or below which the lean is full
		CloseStart = 0.6, -- reach fraction at or above which there is no lean
		-- The shaft never leans out past the heel toward the toe (it would cross over the
		-- blade); it stays at least this fraction of its length behind the heel.
		NoCrossover = 0.1,
	},
	-- Lift swings the blade up around the hands like a baseball bat, toe first (M0 playtest;
	-- was a straight 3-stud raise). The shaft follows (STICK_DESIGN.md §4.4).
	-- Was 55; 45 with LiftHandsOffset matches the raised stick in Puck (§13.9).
	LiftPitchMax = math.rad(45),
	-- Raising also carries the hands (top of the stick) up and back toward the top hand's
	-- shoulder, like Puck (STICK_DESIGN.md §13.9): at full lift they sit this far from the
	-- rest hands (skater frame for a right shot: X right, so negative = toward the top hand's
	-- side; Y up; -Z forward. Mirrored for a left shot).
	LiftHandsOffset = Vector3.new(-0.4, 1.0, -0.3),
	-- Blade yaw (face direction) tunables live at the top of Simulation.StickSim (BLADE_YAW).

	BladeSize = Vector3.new(1.4, 0.3, 0.12), -- (length, height, thickness). Length 1.1 -> 1.4 on 2026-12-21 (about 2.8 puck widths; the visual blade matches)
	-- Blade and shaft are separate physics parts (STICK_DESIGN.md option B2).
	Density = 13.4, -- blade alone ~7x puck mass, so the puck can't knock it around (was 6 with the shaft welded on). 17 -> 13.4 with the 1.4 blade: same mass
	ShaftDensity = 6,
	-- Shaft pieces (STICK_DESIGN.md §13): both lie on one line from the heel, at fixed spots.
	-- The lower shaft runs from the heel; the handle ends at the butt, Reach.StickLength from
	-- the heel. Needs ShaftLength <= StickLength, GripLength <= StickLength and
	-- ShaftLength + GripLength >= StickLength (no gap).
	ShaftLength = 4.4,
	ShaftThickness = 0.12,
	GripLength = 3.5,
	GripThickness = 0.15, -- a bit thicker than the shaft, like taped grip; hides the overlap
	ButtOverhang = 0.4, -- the butt end past the top hand (the hands sit StickLength - this up the shaft)
	-- 0..1: how far the toe turns toward the hands line when extended (STICK_DESIGN.md
	-- §10.3). 1 = the shaft always reaches the hands; 0 = the original yaw model.
	HandsLineBlend = 1,
	LieAngle = math.rad(40), -- fallback shaft angle only, if the shaft's direction ever can't be found
	-- Hands at rest (STICK_DESIGN.md §4.1): the point the stick aims at, relative to the body
	-- center (X right, Y up, -Z forward) for a right shot, mirrored for a left shot. It drifts
	-- sideways opposite the blade by HandSwing x the blade's sideways offset (studs), capped
	-- at HandSwingMax. The hands themselves sit up the fixed-length stick toward it (§13).
	HandAnchor = Vector3.new(-0.6, 0.5, -1.1),
	HandSwing = 0.15,
	HandSwingMax = 1.0,
	-- Shaft drive caps. The shaft re-attaches to the blade every step; these only stop
	-- runaway values (e.g. right after a reset).
	ShaftMaxSpeed = 150,
	ShaftMaxAngularSpeed = 60,

	-- Blade face tilt, in discrete scroll steps. Scroll down = open (lifts the puck), scroll
	-- up = close (STICK_DESIGN.md Q4, decided 2026-11-09).
	BladeAngleStep = math.rad(12.5),
	BladeAngleSteps = 4,
	-- The scroll rolls the whole stick around its shaft (STICK_DESIGN.md §12). Both are feel
	-- knobs, 1 = what a rigid stick would do, 0 = off.
	TiltSwingScale = 1, -- how far the blade swings sideways off the shaft's line
	TiltShaftDrop = 1, -- how far the shaft's top end drops (1 keeps a rigid stick's blade level)

	-- How the stick is driven toward its target (Milestone 0 compares both):
	--   "Constraint": AlignPosition/AlignOrientation (closest to Puck's PID + output clamp)
	--   "Velocity":   the simulation sets the stick's velocity directly each step
	DriveMode = "Velocity",
	MaxSweepSpeed = 70, -- studs/s cap on blade speed (feel knob AND anti-exploit cap)
	MaxAngularSpeed = 25, -- rad/s
	-- Constraint mode
	PositionResponsiveness = 200,
	OrientationResponsiveness = 200,
	-- Velocity mode: 1/s. Higher = snappier tracking (time constant = 1 / gain)
	PositionGain = 30,
	RotationGain = 30,
	IceClearance = 0.02,

	-- Chip off the boards (STICK_DESIGN.md §14.13): a puck pinned on the boards pops up and out
	-- only when all three hold at once: the blade is on it, the face is tilted past
	-- ChipMinBladeOpen (either scroll direction, any flick direction), and the blade moves
	-- faster than ChipMinFlickSpeed. Pressing never lifts it.
	ChipEnabled = true, -- false turns the chip off (pinned pucks then only pin, slide and slip out)
	ChipMinBladeOpen = 7, -- degrees the face must be tilted, either way (1 scroll step tilts it ~9)
	ChipMinFlickSpeed = 12, -- studs/s of the blade where it touches the puck; slower = no chip
	ChipLiftScale = 1, -- height like an open-face shot (face tilt x flick speed); 1 = the same, 2 = twice the up speed
	ChipHeightMin = 0.5, -- studs the puck rises at least, even on a gentle chip
	ChipHeightMax = 4, -- studs the puck rises at most (the cap)
	ChipDebug = true, -- print [chip] lines in the server output: why a flick on a pinned puck did or didn't chip
	ChipCarry = 1, -- share of the flick's own speed the puck takes, along and away from the boards
	ChipAwaySpeed = 6, -- studs/s away from the boards at least, so it pops off them, not along them
	ChipZone = 0.6, -- studs from the boards where a chipped puck still in the air can be chipped again

	-- Stick against stick (STICK_DESIGN.md §14.15, Simulation/StickStick): sticks push each
	-- other apart, the whole stick at once. From underneath it's a lift: physics, no timer, and
	-- the lifted player keeps pushing back. Goalie sticks can be pushed aside, not lifted.
	StickContactEnabled = true, -- false = sticks pass through each other
	LiftPushShare = 0.7, -- share of a push from underneath the stick on top takes (0.5 = even; try 0.5-0.8)
	GoalieStickShare = 0.5, -- share of a sideways push a goalie's stick takes (0 = never moves, 0.5 = like a skater's, 1 = no resistance)
	LiftMaxHeight = 2, -- studs: a stick lifted by another never has its blade higher than this above the ice
	LiftUpAngle = 30, -- degrees above flat where a contact counts fully as from underneath (sideways = half each)
	StickContactRadius = 0.07, -- studs: the shaft and handle as a rounded bar (the blade uses its own thickness)
	StickContactSlice = 0.08, -- studs: the first pass follows both sticks in slices this small, so fast sweeps can't pass through
	StickContactSideOn = 0.5, -- two blades overlapping over more than this share of their height push only sideways (else up or down)
	StickContactPasses = 3, -- passes over all pairs per step (three sticks pressed together settle in a few)
	StickContactMaxTurn = math.rad(20), -- most one push can turn a stick around its hands in one step

	-- Blade on top of the puck (STICK_DESIGN.md §14.17): a blade lowered onto a loose puck
	-- rests on it and drags it along, until it slides off the edge, lifts or yanks too fast.
	CoverEnabled = true,
	CoverDrag = 0.93, -- share of the blade's flat speed the covered puck keeps at CoverDragSpeed (1 = always exactly with it); it lags more on faster drags, so a quick drag slides off sooner
	CoverDragSpeed = 10, -- studs/s: the drag speed where the puck keeps exactly CoverDrag (slower holds better, faster slips more)
	CoverZone = 0.15, -- studs: the blade's bottom edge must be this close to the puck's center (seen from above) to rest on it
	CoverReleaseSpeed = 15, -- studs/s: the puck stops following when it and the blade move apart faster than this (Q106); a hit wins (Q107)
	CoverTolerance = 0.03, -- studs: at the start of the step the blade's bottom must be at most this far below the puck's top (coming from above)
}

Config.World = {
	Gravity = 32.7, -- must match Workspace.Gravity (real gravity at 1 stud = 0.3 m)
}

Config.Puck = {
	Radius = 0.25, -- must match the Workspace.Puck part (0.5 across, 0.17 tall)
	HalfHeight = 0.085,
	StartPosition = Vector3.new(0, 0.2, 0),
	MaxSpeed = 100, -- ~30 m/s, same cap as Puck
	LinearDrag = 0.15, -- fraction of horizontal speed lost per second (ice and air)
	-- Constant slowdown while sliding on the ice (studs/s^2), on top of LinearDrag. This is
	-- what stops slow pucks: a 5 studs/s touch glides ~5 studs instead of ~33 (2026-11-25
	-- playtest: "slight touches send the puck too far"). 0 = off.
	IceFriction = 2,
	AngularDrag = 0.8,
	KillY = -20, -- below this the puck is reset
	-- The puck counts as lying flat on the ice when its center is below FlatOnIceY (it
	-- rests at ~0.085) and its vertical speed is below FlatOnIceMaxVy (see PuckSim).
	FlatOnIceY = 0.12,
	FlatOnIceMaxVy = 1,
	-- Puck against puck (practice rink only; Simulation.PuckPuck).
	PuckRestitution = 0.6, -- bounce at PuckBounceFullSpeed (closing speed, studs/s) and up, less below
	PuckBounceFullSpeed = 10,
	PuckPushApart = 0.06, -- studs per step two overlapping pucks slide apart
}

-- The practice rink (docs/LOBBY_PLAN.md §14; ServerScriptService.PracticeRink): skate and shoot
-- with a set of pucks, no clock or score.
Config.Practice = {
	Pucks = 10, -- in all; the set never grows. Must be the same on server and clients.
	RowSpacing = 2, -- studs between pucks in the row along the red line
	SpawnBack = 14, -- studs from the red line where players come on, facing the row
	RecentTime = 3, -- s after a touch that a goalie still prefers that puck over ones lying around
	CommandCooldown = 0.4, -- s between line-ups or goalie switches
}

-- Public servers and the list of them (ServerList, docs/LOBBY_PLAN.md §15).
Config.Servers = {
	Size = 6, -- players; shown as full from here. Should match the game's max players setting.
	Read = 40, -- most servers looked at, the busiest with room
	Shown = 20, -- most of them listed, the player's own region first
	PostEvery = 30, -- s between a server's updates when nothing changes
	PostGap = 5, -- s at least between two updates
	Expires = 90, -- s an entry lasts without an update
	ReadEvery = 5, -- s between looks at the list
}

-- Stick-vs-puck contact, computed by Simulation.StickPuckContact instead of Roblox's
-- collision solver (docs/STICK_DESIGN.md §11). Collision groups Puck x Sticks and
-- Puck x Shafts must be off while this is enabled.
Config.Contact = {
	Enabled = true,
	SubSteps = 4, -- sweep tests per 60 Hz step
	Restitution = 0.2, -- bounce: share of the closing speed returned on a hit
	-- Bounce fades out for gentle contact so a carried puck doesn't chatter on the blade:
	-- none below MinSpeed (closing speed, studs/s), full above FullSpeed.
	-- Was 2 / 6; raised 2026-11-25 so handling touches while skating are dead, not kicks.
	RestitutionMinSpeed = 4,
	RestitutionFullSpeed = 15,
	FaceFriction = 0.3, -- friction during a hit: drags the puck along the blade's motion
	-- Grip assist (STICK_DESIGN.md §11.4, Q8): while the puck is pressed on a blade face, its
	-- sliding along the face dies off at this rate (1/s), like tape on a blade. It never
	-- pulls the puck toward the blade. 0 = off (pure, like Puck).
	FaceGrip = 0,
	-- Lift (STICK_DESIGN.md §11.4): an open blade face sends the puck up at its lean angle.
	-- LiftScale scales the upward part (1 = as the face angle gives, 0 = no lift).
	LiftScale = 1,
	-- A flat blade also lifts a little on very hard hits (Q9): none below FlatLiftMinSpeed
	-- (closing speed, studs/s), ramping up to FlatLiftMaxAngle at the blade's speed cap.
	FlatLiftMinSpeed = 45,
	FlatLiftMaxAngle = math.rad(8),
	Skin = 0.005, -- gap kept between puck and stick after contact
	-- Also set the puck's position on contact so it ends the step exactly on the surface.
	-- false = velocity only (the puck ends up to one step of travel ahead; never inside).
	WritePosition = true,
	-- The pinned puck (STICK_DESIGN.md §14.4). A puck lying flat within PinGap studs of the
	-- boards is pinned when a blade pushes it into them: the blade stops on the puck instead
	-- of moving into its space (it pushes into the boards when the contact normal is within
	-- ~60 deg of their normal, PinNormalMin = cos, or the blade moves that way). While held,
	-- the puck moves along the boards at PinDrag x the blade's speed along them, plus a
	-- squeeze of up to PinSqueezeSpeed out past the toe or heel. Friction holds it while the
	-- press is near square on: the squeeze starts when the sideways part of the contact
	-- normal passes PinFriction (0.5 = 30 deg off square) and is full at 90 deg.
	-- An open face lifts it PinLiftScale as much as in open ice (Q89: was a 2.1-stud pop).
	PinEnabled = true,
	PinGap = 0.05,
	-- 1 = moves with the blade. Below 1 the puck falls behind the toe (our blade presses with
	-- its toe when you face the boards) and the wedge pops it out backward: at 0.7 a drag
	-- kept 17% of the blade's travel, a slow one sent the puck the wrong way (§14.12).
	PinDrag = 1,
	PinSqueezeSpeed = 4,
	PinFriction = 0.5,
	PinNormalMin = 0.5,
	PinTouch = 0.03, -- a held blade counts as pressing within this gap (studs)
	PinLiftScale = 0.4,
}

-- The blade against the boards, glass, ice and goals, computed by Simulation.StickObstacles
-- instead of Roblox's collision solver (STICK_DESIGN.md §14). The collision pair
-- Sticks x Rink must be off while this is enabled.
Config.StickObstacles = {
	Enabled = true,
	Margin = 0.01, -- gap kept between the blade and an obstacle (studs)
	-- Goals only, near a post, the crossbar or a net edge: the blade's move is tested in
	-- sub-steps of at most this many studs of travel (posts and the crossbar are 0.2 across,
	-- so this must stay well under that).
	SubstepTravel = 0.08,
	PanelSubstepTravel = 0.5, -- goals, away from the bars: the net panels' test works at any step size
	MaxSubsteps = 16,
	PointSpacing = 0.14, -- goals only: test points along the blade's length (posts are 0.2 across)
	-- A blade caught in a net slips out through it (STICK_DESIGN.md §14.20).
	LetGo = true, -- false = the net never lets go (a blade can get stuck in it)
	LetGoGap = 0.75, -- studs the aim must be past the caught blade first; lower lets go sooner
	LetGoDepth = 1, -- studs of net that must lie between the player and a blade caught on its outside
	LetGoProgress = 0.02, -- studs per step: a toe hooked behind a post that gets closer to the aim by less than this is caught
}

-- Puck-vs-rink contact, computed by Simulation.PuckRink instead of Roblox's collision
-- solver (docs/RINK_PUCK_PLAN.md). The collision pair Puck x Rink must be off while this is
-- enabled. The visible rink parts must match these numbers.
Config.Rink = {
	Enabled = true,
	Center = Vector3.new(0, 0, 0),
	IceY = 0, -- height of the ice surface
	-- Size: 176 x 77 with 22-stud corners (2026-11-25: "slightly larger", +10% from 160 x 70 / 20).
	-- After changing these, rebuild the visible rink: ServerStorage.RinkBuilder (see there).
	HalfLength = 88, -- along X, to the inside face of the end boards
	HalfWidth = 38.5, -- along Z, to the inside face of the side boards
	CornerRadius = 22, -- radius of the rounded corners (0 = square)
	-- Look only (RinkBuilder); the puck's wall has no top (see below).
	BoardHeight = 4,
	BoardThickness = 2,
	GlassHeight = 8, -- on top of the boards
	GlassThickness = 0.4,
	CornerSegments = 16, -- flat board/glass pieces per rounded corner
	BlueLineFromCenter = 22, -- was 20 on the 160-long rink
	-- Painted circles and dots, look only (docs/RINK_LOOK_PLAN.md stage 2): NHL sizes scaled to
	-- this rink (about 0.88 stud per foot).
	CircleRadius = 13.2, -- center circle and the four end faceoff circles (outer edge)
	FaceoffFromGoalLine = 17.6, -- end faceoff dots, out from the goal line
	FaceoffFromMiddle = 19.8, -- all faceoff dots except center: sideways from the rink's long middle
	NeutralDotFromBlueLine = 4.6, -- neutral zone dots, from the blue line's middle toward center
	RefereeCreaseRadius = 8.8, -- half circle at the side boards by the scorer's table (+Z side)
	-- The wall has no top: boards, glass and above all count, so the puck never leaves.
	BoardRestitution = 0.2, -- share of the speed into the wall that comes back on a hit
	BoardFriction = 0.1, -- friction during a wall hit: slows the puck along the wall
	-- Bounce fades out for gentle contact so a puck lying against the boards is still:
	-- none below MinSpeed (speed into the wall, studs/s), full above FullSpeed.
	BounceMinSpeed = 1,
	BounceFullSpeed = 4,
	IceRestitution = 0.3, -- share of the landing speed that comes back as a bounce
	IceBounceMinSpeed = 2, -- landings slower than this (studs/s, downward) settle with no bounce
	-- The puck counts as on the ice within this height of its resting height. The engine
	-- rounds the position we read by up to ~0.008 studs depending on where the puck is.
	RestTolerance = 0.01,
	-- How the engine applies gravity within one 60 Hz step: a falling puck drops by
	-- GravityStepFactor x gravity x dt^2 more than its starting velocity alone would give.
	-- Measured in Studio 2026-11-14: 0.625, which is what four 240 Hz sub-steps produce.
	GravityStepFactor = 0.625,
}

-- The two goals, collided with the puck by Simulation.PuckGoal (docs/RINK_PUCK_PLAN.md §11).
-- The goal parts in Workspace.Rink.Goals must match these numbers. Shaped like a real
-- goal: the net's top runs back from the crossbar, then its back slopes down to the ice.
Config.Goal = {
	Enabled = true,
	LineFromEnd = 11, -- goal line (the posts stand on it), measured in from the end boards
	Width = 6, -- between the inside edges of the posts
	Height = 4, -- ice to the underside of the crossbar
	BarRadius = 0.1, -- posts and crossbar (0.2 across)
	TopDepth = 2, -- how far back the net's top reaches from the crossbar
	BaseDepth = 3.5, -- how far back the net reaches on the ice
	NetThickness = 0.1,
	-- Posts and crossbar bounce: livelier than the boards (0.2) at every speed, but harder hits
	-- keep a smaller share (playtest 2026-11-25: 0.6, then 0.45, still "too far on harder shots").
	FrameRestitution = 0.45, -- soft hits: up to FrameHardSpeedStart (speed into the post, studs/s)
	FrameRestitutionHard = 0.3, -- hard hits: from FrameHardSpeedFull up
	FrameHardSpeedStart = 20,
	FrameHardSpeedFull = 80,
	FrameFriction = 0.1,
	NetRestitution = 0, -- the net soaks up the puck (0.05 already rolled it back out of the mouth)
	NetFriction = 1,
	Skin = 0.01, -- gap kept between puck and goal after contact
}

-- The lobby (docs/LOBBY_PLAN.md): an upstairs room looking down on the rink, in the same server.
Config.Lobby = {
	JoinCountdown = 3, -- s from picking a spot to being on the ice
	ClearRadius = 10, -- studs a landing spot keeps from skaters, the puck, and where both are heading
	SwitchCooldown = 1, -- s between going on and off the ice
	Gravity = 196.2, -- the pull on lobby characters (the hockey's own gravity is much weaker)
	RespawnTime = 3,
	Volume = 0.35, -- how loud the horn, crowd and buzzer are up there (1 = as on the ice)
}

-- The match (docs/MATCH_PLAN.md, Q37-Q42 decided 2026-11-26). Run by ServerScriptService.MatchServer.
-- Home defends the west goal (-X) and attacks east; Away the reverse. Teams don't switch ends.
Config.Match = {
	Periods = 3,
	PeriodLength = 180, -- seconds of running clock per period
	IntermissionTime = 10, -- break after periods 1 and 2
	-- Faceoffs: everyone lines up frozen (sticks can move) with the puck held over the dot, then
	-- it falls, and play is on when it lands. The wait is random, so nobody can time it early.
	FaceoffHoldMin = 1.2, -- s
	FaceoffHoldMax = 2.2,
	FirstFaceoffExtra = 1.5, -- s longer before a match's first drop: someone just came onto the ice
	DropHeight = 3.5, -- studs the puck falls
	DropTime = 0.45, -- s the fall takes
	GoalCelebration = 3, -- after a goal, before the next faceoff
	EndScreenTime = 8, -- final score on screen, then back to waiting
	MaxPerTeam = 3,
	-- Team colors on skater bodies only; sticks keep each player's skin (Q41).
	TeamColors = {
		Home = Color3.fromRGB(40, 90, 200),
		Away = Color3.fromRGB(200, 50, 45),
	},
	-- Faceoff spots for Home as (x, z), facing +X (Away is mirrored in x, facing -X): center,
	-- left defense, right defense (TeamSlots.Order). Extra players go to the last one.
	FaceoffSpots = {
		Vector2.new(-5, 0),
		Vector2.new(-12, -14),
		Vector2.new(-12, 14),
		Vector2.new(-22, 0),
	},
	-- Where a player who joins mid-match appears (Home side; mirrored for Away).
	JoinSpot = Vector2.new(-30, 0),
}

-- XP, levels and biscuits (docs/PROGRESSION_PLAN.md). First guesses, to tune after playtests.
Config.Progress = {
	MatchXp = 100, -- finishing a match
	WinXp = 50, -- on top, for the winners
	GoalXp = 20,
	AssistXp = 15,
	PointXpMost = 150, -- goals and assists together, per match
	TutorialXp = 200, -- once
	MatchCoins = 15,
	WinCoins = 5, -- on top
	MinTime = 60, -- s on the ice, on that team, to be paid for the match
	IdleTime = 60, -- s of play without moving, right up to the end: not paid
	CalledOffAfter = 180, -- s of play before a match that's called off pays (its share of a full one)
	LevelXpFirst = 200, -- level 1 to 2
	LevelXpStep = 40, -- more for each level after
	LevelXpMost = 1000,
	LevelCoins = 100,
	BigLevelEvery = 5,
	BigLevelCoins = 250,
	Autosave = 60, -- s
	TaskXp = { 50, 75, 100 }, -- daily tasks: easy, medium, hard
	AllTasksXp = 75, -- on top, for all three
	DayStartHour = 8, -- UTC: when the new day's tasks and reward come
	StreakDayCoins = { 0, 20, 30, 40, 50, 60 }, -- daily reward, on top of the pack: days 1-6
	StreakWeekCoins = { 100, 200, 300, 300 }, -- day 7 of each week
}

-- Match ratings and the overall (docs/STATS_PLAN.md §2, module Stats). For show only. First guesses,
-- to tune after playtests.
Config.Rating = {
	Start = 6,
	Win = 0.5,
	Loss = -0.4,
	Worth = { -- what each one adds, and the most it can add in a match
		goals = { 0.8, 2.4 },
		assists = { 0.5, 1.5 },
		shots = { 0.1, 0.6 },
		passes = { 0.05, 0.5 },
		past = { 0.1, 0.5 },
		steals = { 0.1, 0.6 },
		hits = { 0.1, 0.4 },
	} :: { [string]: { number } },
	DefenseKinds = { steals = true, hits = true } :: { [string]: boolean },
	DefenseTimes = 1.5, -- those count this much more for defensemen
	Kept = 15, -- the overall comes from this many last matches
	MinMatches = 3, -- before there is one
	MinShare = 0.5, -- of a full match, for a called-off one to get a rating
	StyleMinTime = 600, -- s of play: less counts as this much, so one lucky minute isn't a 99
	StyleFull = { Scoring = 4, Playmaking = 20, Control = 120, Defense = 20, Shooting = 12 }, -- per 10 minutes, for a 99
}

-- Body checks (docs/MATCH_PLAN.md §18, Q62-Q67). Simulation.Checking runs on every machine.
-- Below HitSpeed a hit is just the physics bump; at HitSpeed and up the hit player is knocked
-- down (both players on a head-on).
Config.Checking = {
	Enabled = true,
	HitSpeed = 18.3, -- closing speed (studs/s) for a knockdown (Q63). Was 15: "too low" (2026-11-29 playtest), then 20; lowered with Skater.MaxSpeed (2026-12-25)
	FullSpeed = 25.5, -- closing speed for the longest knockdown (a full sprint, Skater.SprintMaxSpeed)
	BodyRadius = 1.2, -- each body counts as a circle this wide (box is 2.2 x 1.4)
	-- Head-on: both go down when the slower one moves toward the other at least this share
	-- of the faster one's speed toward it (Q62).
	HeadOnShare = 0.5,
	DownTimeMin = 1.5, -- seconds down, getting up included, at HitSpeed (Q66)
	DownTimeMax = 3, -- ... at FullSpeed and above
	GetUpTime = 0.5, -- the last part of it: the body stands back up
	HitPush = 0.3, -- extra speed given to the hit player along the hit, share of the closing speed
	DownDrag = 10, -- studs/s^2: the slide across the ice slows by this
	-- The fall: the Upright constraint aims the body at lying flat along the hit, then rolls it.
	FallResponsiveness = 12, -- how fast it falls (Upright's responsiveness while down)
	RollTurns = 1, -- full rolls along the ice for a FullSpeed hit (less for softer hits)
	RollTime = 0.8, -- s over which the roll happens, easing out
	DownMaxRise = 2, -- studs/s: cap on upward speed while lying (no bouncing off the ice)
	GetUpResponsiveness = 10, -- Upright's responsiveness while getting up (slow = no launch)
	GetUpMaxRise = 12, -- studs/s: cap on the rise back to standing height
	-- Camera while down (client look, Q67)
	DownEyeHeight = 1.2, -- eye height above the ice while lying
	CameraDropTime = 0.25, -- s to ~95% of the drop
	DownRoll = math.rad(12), -- gentle roll while down
	ShakeAmount = 0.15, -- studs of shake right after the hit
	ShakeTime = 0.35, -- s for the shake to fade
}

-- Penalty shootout for a tie after the last period (docs/MATCH_PLAN.md §2.6, §16; Q37,
-- Q58-Q61). Run by MatchServer with the rules in ServerScriptService.Shootout.
Config.Shootout = {
	Enabled = true,
	Rounds = 3, -- then sudden death
	SetupTime = 2, -- countdown before each attempt (s); the puck drops when it ends
	AttemptTime = 10, -- seconds per attempt (Q37 said 8; 10 after the 2026-11-28 playtest: "more forgiving")
	ResultTime = 1.5, -- GOAL / SAVE / MISS / TIME on screen before the next attempt
	-- The shooter starts this far behind the center dot. Was 3: the blade (4.9 out at the
	-- starting aim) began past the puck, so it sat between skates and blade; at 8 the blade
	-- starts ~3 studs behind it (2026-11-29 playtest).
	ShooterBehind = 8,
	-- Everyone else waits in a row along their own side boards, facing the ice (Q58):
	-- Home along -Z, Away along +Z.
	RowFromBoards = 3, -- studs in from the side boards' inside face
	RowSpacing = 5, -- between skaters in a row
	MissPastLine = 1.5, -- the puck this far past the goal line extended, not in the net: a miss
	-- Goalie pad/body touches are physics collisions, so the server spots them as a sudden
	-- change in the puck's horizontal velocity close to the goalie.
	GoalieReach = 4, -- studs (horizontal) from the goalie's center
	GoalieTouchSpeedChange = 4, -- studs/s in one simulation step
	-- No rebounds (Q59): after a goalie touch the shooter can't play the puck again; the attempt
	-- ends this long after the touch, or once the puck is slower than AfterTouchStopSpeed,
	-- unless that same deflection goes in.
	AfterTouchTime = 1.5,
	AfterTouchStopSpeed = 2,
}

-- AI goalies (docs/MATCH_PLAN.md §11). Simulation.GoalieSim runs inside the shared simulation
-- on EVERY machine, so a client predicts its goalies exactly (Q47): everything here must be
-- the same on server and clients, and there is no randomness (Q51).
Config.Goalie = {
	Enabled = true,
	-- Also put goalies in the nets outside matches (practice). Off for now (Q50); MatchServer
	-- reads it every frame, so flipping it on is all the practice rink needs.
	InPractice = false,
	Difficulty = "Normal", -- preset for new goalies (MatchServer sets each one's Difficulty attribute)
	-- Presets (Q39: "decent but beatable"). Tuned 2026-11-26 on a 60-shot mix (low corners,
	-- five-hole, lifted corners, pass-then-shoot; docs/MATCH_PLAN.md §13): saves Easy 63%,
	-- Normal 75%, Hard 85%. Hard low shots to the corners beat Normal ~40% of the time.
	--   ReactionTicks: simulation steps (60 Hz) from seeing a shot to moving to block it
	--   MaxSpeed, Accel: sliding speed cap (studs/s) and acceleration (studs/s^2)
	--   MaxDepth: how far out from the goal line it plays when the puck is far away
	--   TrackSpeed: speed cap (studs/s) while it follows the puck around (angle play), below
	--     MaxSpeed, so passes and a moving shooter can catch it out of position (Q53 B)
	Presets = {
		Easy = { ReactionTicks = 16, MaxSpeed = 7, Accel = 28, MaxDepth = 2.5, TrackSpeed = 2.5 },
		Normal = { ReactionTicks = 13, MaxSpeed = 8, Accel = 35, MaxDepth = 3, TrackSpeed = 3 },
		Hard = { ReactionTicks = 10, MaxSpeed = 10, Accel = 50, MaxDepth = 3.2, TrackSpeed = 4 },
	},
	MinDepth = 1.5, -- closest it plays to the goal line (keeps the turned body off the crossbar)
	NearDistance = 8, -- puck this close to the middle of the goal line: play at MinDepth
	FarDistance = 30, -- puck this far or further: play at MaxDepth
	PostGap = 0.1, -- hugging a post: the hitbox's edge reaches this far past the post's inside
	FacingMaxAngle = math.rad(60), -- turns to face the puck, at most this far from straight out
	TurnRate = math.rad(540), -- rad/s
	-- A shot: the puck coming at the net faster than ShotMinSpeed (studs/s) on a path that
	-- crosses the goal line within the posts plus ShotMargin.
	ShotMinSpeed = 12,
	ShotMargin = 1,
	RetargetDistance = 1, -- a deflection moving the crossing point this far restarts the reaction
	StoppingGain = 12, -- 1/s: eases into its spot instead of overshooting
	-- Puck collider, fitted to the goalie look (docs/CHARACTER_PLAN.md §21: what a shooter
	-- sees is what blocks):
	--   * two pads from the ice up to PadHeight, PadSpanScale skater widths
	--     (Config.Skater.BodySize.X) across both, with a five-hole FiveHoleWidth wide between
	--     them, open up to the bottom of the first body box;
	--   * the body as boxes stacked above (BodyBoxes), each matching the drawn crouched body:
	--     narrow at the waist, wide across the chest and arms, the head on top. Heights are
	--     from the ice; Front/Back in the goalie's own space (-Z is its front: the upper body
	--     leans forward). The 0.15 between the pads and the waist is under the puck's 0.17.
	-- Low shots are mostly the pads' (wide and low, §21 option B); the open space is the mid
	-- corners beside the waist, the five-hole, and high beside the head.
	PadSpanScale = 1.7, -- was 1.3 (1.5 before Q39)
	PadHeight = 1.0, -- was 1.5
	FiveHoleWidth = 0.6, -- the puck is 0.5 across; at 0.7 it went in 8 times out of 10
	BodyBoxes = {
		{ Name = "Waist", HalfWidth = 0.75, Bottom = 1.15, Top = 2.72, Front = -0.65, Back = 0.45 },
		{ Name = "Chest", HalfWidth = 1.21, Bottom = 2.72, Top = 3.67, Front = -0.92, Back = 0.45 },
		{ Name = "Head", HalfWidth = 0.58, Bottom = 3.67, Top = 4.67, Front = -1.38, Back = 0.13 },
	},
	-- The body is far heavier than a skater (0.7) and sets its own speed every step, so
	-- skaters can't push it.
	BodyDensity = 100,
	BodyShade = 0.65, -- Root box color = team color x this (darker); only seen with the look off (SkaterLooks draws goalies)
	-- Fixed stick: blade low in front of the right pad, pulled in. It leaves the five-hole open
	-- (at 0.2 the blade sat right across it).
	StickAim = Vector2.new(0.45, 0),
	CreaseRadius = 6, -- half circle in front of each goal line (painted by RinkBuilder)
	-- Seconds the puck may sit in a crease before a center faceoff (Q52). 0 = never: players dig
	-- it out themselves (user, 2026-12-22; was 3).
	CreaseStallTime = 0,
}

-- Visual smoothing of corrections (client only; docs/MULTIPLAYER_PLAN.md stage 3, Q33). Applies
-- to the drawn puck and OTHER players' drawn sticks, never your own stick. Collisions always
-- use the real parts.
Config.Smoothing = {
	Enabled = true,
	Time = 0.1, -- a correction's visual offset is ~95% gone after this long (s)
	Threshold = 0.03, -- corrections smaller than this (studs) are drawn as is
	MaxPuckOffset = 3, -- bigger corrections (resets, faceoffs) are drawn as is
	MaxStickOffset = 10, -- a full sweep across the body can correct by ~8 studs; still eased
	RotThreshold = math.rad(0.5), -- rotation corrections smaller than this are drawn as is
	-- Your own view and stick (docs/MATCH_PLAN.md §24): on a live server, small corrections come
	-- with changing inputs. Bigger ones (faceoff teleports, resets) are drawn as is.
	MaxOwnOffset = 3,
}

-- How skaters look (docs/SKATER_LOOK_PLAN.md). Look only: StarterPlayerScripts.SkaterLooks
-- draws a body on every screen from ReplicatedStorage.SkaterParts and hides the physics box.
Config.Look = {
	Enabled = true,
	-- Piece colors by their "Paint" attribute (docs/CHARACTER_PLAN.md §17). Kit pieces (Jersey,
	-- Pants, Hem, Wide, Thin, Collar, Shell, Trim) take the skater's team kit below; the
	-- rest are the same for everyone.
	Kits = {
		Home = { -- blue jersey, white stripes, blue pants
			Jersey = Color3.fromRGB(0, 48, 150),
			Pants = Color3.fromRGB(0, 48, 150),
			Hem = Color3.fromRGB(0, 48, 150),
			Wide = Color3.fromRGB(245, 245, 245),
			Thin = Color3.fromRGB(245, 245, 245),
			Collar = Color3.fromRGB(245, 245, 245),
			Shell = Color3.fromRGB(0, 48, 150), -- helmet shell in the team color
			Trim = Color3.fromRGB(245, 245, 245), -- helmet rim + chin strap
			Text = Color3.fromRGB(245, 245, 245), -- name and numbers
			Outline = nil :: Color3?, -- none on the blue kit
			PadBase = Color3.fromRGB(245, 245, 245), -- goalie leg pads (the goalie's mask is Shell)
			PadTrim = Color3.fromRGB(0, 48, 150), -- pad knee blocks, outer rolls, stripes
		},
		Away = { -- red on red, dark and white stripes
			Jersey = Color3.fromRGB(200, 16, 46),
			Pants = Color3.fromRGB(200, 16, 46),
			Hem = Color3.fromRGB(245, 245, 245),
			Wide = Color3.fromRGB(24, 24, 28),
			Thin = Color3.fromRGB(245, 245, 245),
			Collar = Color3.fromRGB(24, 24, 28),
			Shell = Color3.fromRGB(200, 16, 46),
			Trim = Color3.fromRGB(24, 24, 28),
			Text = Color3.fromRGB(245, 245, 245),
			Outline = Color3.fromRGB(24, 24, 28) :: Color3?,
			PadBase = Color3.fromRGB(245, 245, 245),
			PadTrim = Color3.fromRGB(200, 16, 46),
		},
		Plain = { -- the practice grey shown in Customize (no team)
			Jersey = Color3.fromRGB(150, 155, 163),
			Pants = Color3.fromRGB(62, 66, 74),
			Hem = Color3.fromRGB(62, 66, 74),
			Wide = Color3.fromRGB(222, 225, 230),
			Thin = Color3.fromRGB(62, 66, 74),
			Collar = Color3.fromRGB(62, 66, 74),
			Shell = Color3.fromRGB(62, 66, 74),
			Trim = Color3.fromRGB(222, 225, 230),
			Text = Color3.fromRGB(250, 250, 250),
			Outline = Color3.fromRGB(40, 43, 50) :: Color3?,
			PadBase = Color3.fromRGB(222, 225, 230),
			PadTrim = Color3.fromRGB(62, 66, 74),
		},
	},
	-- Name and numbers on the jersey (§18; JerseyLettering). Heights are above the ice; sizes
	-- are the letters' cap height. Long names get narrower letters down to NameSqueezeMin of
	-- their width, then shrink (§16).
	Jersey = {
		NameY = 3.86,
		NameHeight = 0.165,
		NameMaxWidth = 1.30,
		NameSqueezeMin = 0.65,
		NumberY = 3.30,
		NumberHeight = 0.60,
		NumberMaxWidth = 1.20,
		ShoulderY = 3.933,
		ShoulderHeight = 0.225,
		ShoulderMaxWidth = 0.80,
		BackZ = 0.49, -- the jersey's back surface (behind the body's center), flat behind the text
		ShoulderX = 1.035, -- the sleeves' outer faces, at ShoulderY
		ShoulderTilt = 29, -- the sleeves angle out from the body, so their numbers lean back (degrees)
		PixelsPerStud = 320,
	},
	-- Body motion (CHARACTER_PLAN.md §20; SkaterPose): look only, from the Root's Carving,
	-- Sprinting and Airborne attributes. Angles in degrees, heights in studs above the ice,
	-- times are easing time constants (s).
	Pose = {
		HipY = 2.30, -- the upper body leans around this height
		NeckY = 4.25, -- the head tilts around this height
		CrouchSink = 0.35, -- carving (Ctrl): the upper body sinks this much...
		CrouchLean = 20, -- ...and leans forward this much
		CrouchTime = 0.10,
		CarveRoll = 15, -- carving at the full turn rate: the upper body also leans into the turn this much
		TurnRoll = 4, -- the same for a normal turn (no Ctrl)
		RollFullAt = 0.7, -- share of the turn rate that gives the full lean (W + A/D together only reaches 0.71)
		RollTime = 0.12,
		RollCounter = 0.6, -- the head takes back this share of the roll, so it stays closer to level
		SprintLean = 8, -- sprinting (Shift): a slight forward lean
		SprintTime = 0.20,
		HeadCounter = 0.6, -- the head tilts back this share of the lean, so the face looks ahead
		TuckLift = 0.20, -- in the air: the pants pull up under the jersey...
		TuckLean = 10, -- ...and the upper body leans forward a little
		TuckTime = 0.08,
		LandSink = 0.25, -- landing: a squash that springs back
		LandLean = 8,
		LandTime = 0.12,
		MaxSink = 0.40, -- the upper body never sinks more than this (crouch + landing)
	},
	-- Free look turns the head on other players' screens (CHARACTER_PLAN.md §23; HeadLook,
	-- SkaterPose). Look only. Degrees from straight ahead.
	HeadTurn = {
		Enabled = true,
		YawMax = 80, -- the head stops here; the view itself goes on to Camera.LookYawMax
		UpMax = 25,
		DownMax = 12, -- small: the chin sits just above the collar
		SendRate = 15, -- most messages per second, and only while the look changes
		EaseTime = 0.06, -- time constant (s) that smooths the steps between messages
	},
	-- The goalie's crouch is baked into its pieces (tools/blender/build_goalie.py CROUCH_*):
	-- the whole body sits Drop lower and the upper body leans Lean degrees forward around
	-- Pose.HipY (dropped too). Here it places the jersey lettering on that leaned back.
	GoalieCrouch = { Drop = 0.60, Lean = 15 },
	-- Small goalie motion (CHARACTER_PLAN.md §25; GoaliePose), look only. Kept small: the hit
	-- boxes (Goalie.BodyBoxes) don't move with it. Degrees and studs.
	GoalieMotion = {
		Enabled = true,
		HeadYawMax = 40, -- the mask follows the puck, past where the body faces
		HeadUpMax = 10,
		HeadDownMax = 10,
		HeadTime = 0.10,
		SlideLean = 4, -- the upper body tips the way it slides...
		SlideFullSpeed = 5, -- ...fully at this sideways speed (studs/s)
		SlideTime = 0.12,
		BobDepth = 0.05, -- ready bob: the upper body dips this much and comes back
		BobRate = 0.6, -- bobs per second with the puck far away...
		BobRateNear = 1.2, -- ...and with it within BobNearDistance
		BobNearDistance = 30,
		BobStopTime = 0.10, -- it holds still while a shot is coming
	},
	-- Where the goalie's lettering differs from Jersey above (heights before the crouch).
	GoalieJersey = { NameY = 3.86, NumberY = 3.30, ShoulderY = 3.90, BackZ = 0.49, ShoulderX = 0.96, ShoulderTilt = 23 },
	DefaultKit = "Home", -- a skater with no team yet
	Dark = Color3.fromRGB(24, 24, 28), -- helmet vents
	Metal = Color3.fromRGB(190, 195, 205), -- helmet rivets
	Skin = Color3.fromRGB(255, 214, 170), -- default skin tone (a free cosmetic choice later)
	GlassColor = Color3.fromRGB(215, 235, 255), -- clear visor (tints are cosmetics later)
	GlassTransparency = 0.8,
	MaxSmoothOffset = 3, -- body corrections bigger than this (studs) are drawn as is (teleports)
	-- A soft round shadow on the ice under each player, so the space under the floating body
	-- (where lifted pucks still hit the hitbox) reads as part of the player (Q79).
	ShadowRadius = 1.3,
	ShadowTransparency = 0.75,
	-- Name tags over other skaters.
	NameTagMaxDistance = 90,
	NameTagHeight = 1.0, -- studs above the helmet's top
}

Config.Camera = {
	FieldOfView = 95, -- Roblox FOV is vertical. Was 90; will become a player setting
	PitchDown = math.rad(25), -- default downward tilt so the blade and puck are visible. Was 18, then 22 ("a little more down", 2026-11-25)
	CarveCrouch = 0.6, -- the eye drops this much while carving (Ctrl)
	CrouchTime = 0.12, -- time constant of the crouch easing (s)

	-- Milestone 2 stage 3 (docs/SKATER_CAMERA_PLAN.md §2.2, Q24-Q25). Times are how long an
	-- ease takes to get ~95% of the way.
	LookSensitivity = 0.004, -- free-look (hold RMB): radians per mouse pixel
	LookYawMax = math.rad(180), -- free-look: furthest left/right from the heading (straight behind). Was 120; the drawn head stops at Look.HeadTurn.YawMax
	LookPitchMin = math.rad(-75), -- lowest the view can point (free-look and puck tracking)
	LookPitchMax = math.rad(45), -- highest
	LookReturnTime = 0.2, -- RMB released: back to the heading
	TrackInTime = 0.15, -- LMB held: view turns onto the puck
	TrackOutTime = 0.2, -- LMB released: back to the heading
	-- Effects (Q25). Stride bob/sway was turned off after the stage 3 playtest; the sprint
	-- view-widening stays.
	StrideBob = false, -- eye dip + side-to-side roll each stride while pushing
	SprintFov = true, -- widen the view by SprintFovKick while sprinting
	BobHeight = 0.05, -- studs the eye dips each stride while pushing at full speed
	SwayRoll = math.rad(0.5), -- side-to-side roll per stride at full speed
	StrideLength = 20, -- studs skated per left + right stride
	SprintFovKick = 4, -- degrees of extra FOV while sprinting
}

Config.Input = {
	-- Default keybinds live on the InputActions in ReplicatedStorage.Inputs.
	-- A rebinding menu will edit those bindings later.
	StickSensitivityX = 0.0018, -- aim units per pixel. Was 0.0028 ("really high", 2026-11-09), 0.0035 before that
	StickSensitivityY = 0.0018,
	-- Our own input delivery (Simulation.InputNet, docs/MATCH_PLAN.md §24, Q72-Q73).
	OwnDelivery = true, -- new players start with it on (F8 switches per player, for testing)
	Delay = 0, -- frames between an input and the step that uses it, on client and server alike
	SendFrames = 10, -- frames in each message (the newest + 9 repeats for lost messages)
}

-- Touch controls (StarterPlayerScripts.TouchControls, docs/MOBILE_PLAN.md). Sizes are in screen
-- points: about 6 to a millimeter on an iPhone.
Config.Touch = {
	StickTravel = 160, -- thumb travel for the whole left-right reach (about 2.6 cm). Lower = more sensitive
	-- The joystick: a circle around where the left thumb lands. Pushing past its edge sprints.
	JoystickRadius = 54, -- full speed from here
	DeadZone = 0.16, -- share of the radius, per direction, that does nothing: keeps straight skating straight
	SprintOn = 1.4, -- sprint starts this many radii out
	SprintOff = 1.2, -- and ends when the thumb comes back inside this
	SprintMinAhead = 0.5, -- only when pushing at least this much forward or back (1 = straight), not in a pure turn
	LeftShare = 0.42, -- the joystick's part of the screen, from the left edge
	Home = Vector2.new(120, 104), -- where the joystick rests: from the left, from the bottom
	-- Blade slider: center from the left, top from the top; height for its 9 steps.
	Slider = { X = 34, Top = 74, Height = 152, Grab = 30 },
	DoubleTap = 0.3, -- s: two taps on the slider make the blade flat
	-- Buttons: center from the right and from the bottom, radius. The first two also move the stick.
	Buttons = {
		Carve = { X = 58, Y = 66, R = 36 },
		Stop = { X = 140, Y = 46, R = 28 },
		Jump = { X = 46, Y = 150, R = 28 },
		Watch = { X = 46, Y = 218, R = 24 },
		Puck = { X = 106, Y = 218, R = 24 }, -- only there when the puck may be brought (not in a match)
	},
	GrabExtra = 8, -- a press this far outside a button still counts
	TapTime = 0.06, -- s a quick tap lasts at least, so the simulation always sees it
	MinScale = 0.85, -- everything shrinks or grows a little with the screen's height
	MaxScale = 1.25,
	ScaleHeight = 390, -- the height where it's 1
}

-- Landing marker (PuckLanding.client.luau, look only): while the puck is in the air, a spot on
-- the ice where it will come down, with a ring that closes on it as the puck gets there.
Config.PuckLanding = {
	Enabled = true,
	MinPeak = 1, -- studs above the ice the puck must reach for the marker to show (skips small hops)
	Color = Color3.fromRGB(255, 122, 0),
	SpotRadius = 0.5, -- the solid spot the ring closes on
	LineWidth = 0.2, -- width of the closing ring. Was 0.3 (playtest: "a little thinner")
	GrowPerSecond = 2.2, -- the closing ring's extra radius per second left in the air
	MaxRadius = 4.5,
	Transparency = 0.15,
	FadeTime = 0.1, -- s to fade in and out
	FollowTime = 0.05, -- s; eases small changes of the predicted spot
}

-- Sounds (docs/SOUND_PLAN.md). Each client plays its own from what it sees; never part of the
-- simulation.
Config.Sound = {
	Enabled = true,
	-- The puck (StarterPlayerScripts.PuckSounds). Powers are studs/s of speed the puck gained,
	-- lost or turned in the hit. Clips are cut from Creator Store recordings: {start, end} in s.
	Puck = {
		Taps = "rbxassetid://9114814381", -- "Hockey Stick Puck Movement 2 (SFX)"
		Slap = "rbxassetid://9125608141", -- "Hockey Shots Slap Shots Hit Boards Stick Hit (SFX)"
		Drop = "rbxassetid://9114812564", -- "Hockey Puck Drop Slap On Ice Bounces 15 (SFX)"
		-- Clean single taps, softer and harder ones.
		SoftTaps = {
			{ 0.685, 0.87 }, { 2.236, 2.42 }, { 4.001, 4.18 }, { 4.570, 4.70 },
			{ 9.999, 10.17 }, { 16.453, 16.63 }, { 18.071, 18.22 }, { 14.159, 14.34 },
		},
		HardTaps = {
			{ 5.264, 5.44 }, { 6.646, 6.78 }, { 7.720, 7.90 }, { 14.589, 14.77 }, { 14.874, 15.05 },
			{ 15.675, 15.85 }, { 15.920, 16.10 }, { 18.857, 19.04 }, { 10.180, 10.36 },
		},
		CrackPart = { 1.412, 1.95 }, -- in Slap: the stick hitting the puck
		BoardsPart = { 2.045, 3.55 }, -- in Slap: the puck hitting the boards, until it has rung out
		IcePart = { 0.210, 0.75 }, -- in Drop
		Stick = {
			MinPower = 4, -- weaker touches are silent, so a carried puck doesn't buzz
			HardPower = 15, -- harder taps are used from here
			ShotPower = 25, -- the crack and thump come in here ...
			FullPower = 75, -- ... and are loudest from here
			-- 2026-12-22 playtest: taps louder (was 0.7, softest 0.2), shots quieter (were 0.9, 1.4).
			TapVolume = 1, -- at ShotPower
			TapSoftest = 0.45, -- share of TapVolume for the lightest touch
			TapInShot = 0.5, -- share of the tap left in a FullPower shot, under the crack
			-- A shot is a tight snap: a little of the crack, cut short, a blade smack for the snap,
			-- and a clean low thump. (Before 2026-12-22 the whole crack and a slowed-down copy of
			-- it: rough, and it rumbled for over a second.) Volumes are at FullPower.
			CrackVolume = 0.14,
			CrackDecay = 0.1, -- s
			CrackTone = 5000, -- Hz; highs above this are softened
			Smack = "rbxassetid://9114814913", -- "Hockey Stick Single Hits On Ice Taps 7 (SFX)"
			SmackPart = { 0, 0.3 },
			SmackVolume = 0.17,
			SmackPitch = 1.1,
			SmackDecay = 0.12,
			SmackTone = 6000,
			ThumpPart = { 0.025, 0.3 }, -- in Net.Thump
			ThumpVolume = 0.37,
			ThumpPitch = 0.95,
			ThumpTone = 400,
			Gap = 0.09, -- s between sounds, unless a hit is Stronger times the last one
			Stronger = 1.8,
			OthersVolume = 0.85, -- share, for hits by anyone else's stick
		},
		Boards = {
			MinPower = 5,
			FullPower = 90,
			Volume = 0.36,
			Decay = 0.35, -- s; dies away this fast, which tucks down the recording's rough rumble
			SoftTone = 1800, -- Hz; highs above this are softened: weak hits ...
			HardTone = 5000, -- ... and strong ones
			GlassPitch = 1.35,
			GlassTone = 1.6, -- times the tone: glass is brighter
			Gap = 0.12,
		},
		Ice = { MinPower = 3, FullPower = 25, Volume = 0.4, Gap = 0.08 },
		-- Others' hits often reach this screen as a correction, a moment late. One is played if it
		-- happened within LateMax (s), and nothing like it was heard within LateMatch of it.
		LateMax = 0.35,
		LateMatch = 0.15,
		-- A correction can also bring the puck already hit, with no step showing the hit. A jump
		-- of JumpMin (studs/s) with a blade within JumpReach (studs) counts as that stick's hit.
		JumpMin = 8,
		JumpReach = 5,
		-- Posts and crossbar: the ring is a small pipe being hit, slowed down so it's a bigger one,
		-- with a sharp tink on top and an arena tail. Heard across the whole rink.
		Post = {
			Asset = "rbxassetid://9116765275", -- "Metal Pole Impact With Wrench 7 (SFX)"
			Part = { 0.098, 1.0 }, -- s
			MinPower = 3,
			FullPower = 70,
			RingVolume = 0.65, -- at FullPower
			RingPitch = 0.57, -- 2800 Hz -> 1600 Hz, and longer; lower = bigger, deeper pipe. Was 0.5 ("slightly higher")
			CrossbarPitch = 0.88, -- times that for the crossbar: it's longer than a post
			TinkVolume = 0.15,
			TinkPitch = 1,
			Softest = 0.15, -- share of the volume at MinPower
			SoftTone = 3000, -- Hz; soft hits are duller
			HardTone = 16000,
			PitchSpread = 0.02, -- small: it's always the same post
			TailTime = 2, -- s the arena tail lasts
			TailLevel = -14, -- dB; lower = drier
			Gap = 0.12,
		},
		-- The net: a swish, slowed down so it's cord and not a whip, with a soft thump under it.
		Net = {
			Swish = "rbxassetid://106456870308007", -- "Air Swish 1"
			SwishPart = { 0, 0.27 }, -- s
			Thump = "rbxassetid://9113535217", -- "Body Slam Low End Thump 2 (SFX)"
			ThumpPart = { 0.025, 0.2 },
			MinPower = 6,
			FullPower = 70,
			SwishVolume = 1.6, -- at FullPower
			SoftPitch = 0.8, -- soft hits are a light rustle ...
			HardPitch = 0.6, -- ... and hard ones deeper and longer
			ThumpVolume = 0.5,
			ThumpPitch = 1.2,
			ThumpTone = 500, -- Hz; only the lows
			Softest = 0.25, -- share of the volume at MinPower
			Gap = 0.3, -- s; the puck keeps touching the net as it drops
		},
		-- The puck stopped by a body: goalie saves, and shots blocked by skaters. A muffled thump
		-- (Net.Thump) with a dull slap of the blade smack (Stick.Smack) on top.
		Body = {
			MinPower = 8,
			FullPower = 80,
			ThumpPart = { 0.025, 0.3 },
			ThumpVolume = 0.5, -- at FullPower
			ThumpPitch = 1.15,
			ThumpTone = 900, -- Hz
			SlapVolume = 0.14,
			SlapPitch = 0.65,
			SlapTone = 1400,
			SlapDecay = 0.1, -- s
			Softest = 0.25, -- share of the volume at MinPower
			GoalieReach = 3.2, -- studs from the middle of a goalie the puck can be, and touch it
			SkaterReach = 2.2,
			Gap = 0.15,
		},
		SoftTone = 2500, -- Hz; weak hits are duller ...
		HardTone = 14000, -- ... and strong ones crisp
		PitchSpread = 0.07, -- each sound is up to this much higher or lower
		FadeOut = 0.05, -- s at the end of a clip
		NearDistance = 14, -- studs; full volume within this
		FarDistance = 160, -- and silent past this
	},
	-- The match (StarterPlayerScripts.MatchSounds): the same for everyone, wherever they are.
	Match = {
		Horn = {
			Asset = "rbxassetid://134429090011410", -- "Goal horn"
			Starts = { 0 }, -- s; one is picked at random
			Volume = 0.35,
			Pitch = 1,
			Length = 3.2, -- s before it fades
			Fade = 0.8, -- s
		},
		Cheer = { -- goals only, under the horn, dying down through the replay
			Asset = "rbxassetid://9119562527", -- "Stadium Crowd 2 (SFX)"
			Starts = { 0.7, 38.6 }, -- its two big swells
			Volume = 0.8,
			Pitch = 1,
			Length = 7.5, -- the recording has mostly died down by itself by then
			Fade = 2,
			ShootoutLength = 2, -- a shootout goal that doesn't end it: the next attempt comes soon
		},
		Music = { -- the goal song: builds up under the horn, and its beat drops as the replay starts
			Asset = "rbxassetid://85735197482652", -- "DRIFT NIGHT PHONK (Car Motion Edit)"
			Drop = 12.3, -- s in the song where the beat drops
			BuildUp = 2.3, -- s of the song heard before that
			BuildUpFade = 1, -- s it takes to come in
			Volume = 0.4,
			FadeOut = 1.2, -- s, ending with the replay
			CheerUnder = 0.4, -- share of the crowd left under it
		},
		Buzzer = { -- the end of each period
			Asset = "rbxassetid://9119561249", -- "Stadium Buzzer 2 (SFX)"
			Starts = { 0.36 },
			Volume = 0.9,
			Pitch = 1,
			Length = 2,
			Fade = 0.8,
		},
		TailTime = 2.2, -- s the arena echo lasts
		TailLevel = -14, -- dB; lower = drier
	},
	-- Bodies (StarterPlayerScripts.HitSounds): checks, bumps, the boards, and falling.
	Hits = {
		Thump = "rbxassetid://9113535217", -- "Body Slam Low End Thump 2 (SFX)"
		ThumpPart = { 0.025, 0.4 }, -- s
		Slam = "rbxassetid://106990816709696", -- "body_slam01": very loud, so only a little of it
		SlamPart = { 0.03, 0.42 },
		Boards = "rbxassetid://9125608141", -- the puck's boards hit, slowed down to a body's size
		BoardsPart = { 2.045, 3.55 },
		Grunt = "rbxassetid://72066124844939", -- "Grunt Ouch"
		GruntPart = { 0, 0.46 },
		Check = { -- a knockdown; loudness and slam grow with how hard it was
			Volume = 0.75,
			Softest = 0.6, -- share of the volume for the lightest knockdown
			SlamVolume = 0.12,
			SlamTone = 1200, -- Hz; highs above this are softened
		},
		Bump = { -- bodies meeting without a knockdown. Speeds are studs/s lost in the hit
			MinSpeed = 6,
			FullSpeed = 20,
			Volume = 0.6,
			Reach = 3.6, -- studs between the two bodies' centers
		},
		Wall = {
			MinSpeed = 7,
			FullSpeed = 28,
			Volume = 0.5,
			RattleVolume = 0.24,
			RattlePitch = 0.82, -- (0.6 sounded distorted)
			RattleDecay = 0.35, -- s
			RattleTone = 2500, -- Hz
			Reach = 2.5,
		},
		Land = { Volume = 0.4, Pitch = 1.25 }, -- the fallen body landing on the ice
		Groan = {
			Volume = 0.52,
			Chance = 0.75, -- of a groan per knockdown, so it stays funny
			Delay = 0.1, -- s after the hit
			LowPitch = 0.55, -- every skater has their own voice in this range
			HighPitch = 0.72, -- (was 0.85 to 1.15, then 0.65 to 0.85: "lower")
			PitchSpread = 0.04,
		},
		-- Stick on stick (Simulation.SetStickHook). Speeds are studs/s the two spots close at.
		Clack = {
			Asset = "rbxassetid://9120808574", -- "Wood Chopping Exterior Single Hits 12 (SFX)"
			Part = { 0, 0.25 },
			MinSpeed = 6,
			FullSpeed = 60,
			Volume = 0.4,
			Softest = 0.25, -- share of the volume at MinSpeed
			Pitch = 1.25,
			PitchSpread = 0.1,
			SoftTone = 2500, -- Hz; highs above this are softened: light touches ...
			HardTone = 7000, -- ... and hard ones
			-- Sticks held together stay in contact: only a new touch (none for Rest seconds), or
			-- one Stronger times the last, clacks again.
			Rest = 0.12,
			Stronger = 2,
			LateMax = 0.35, -- s; a touch found later than this by a correction is left out ...
			LateMatch = 0.2, -- ... and so is one this close to a clack already heard
		},
		Gap = 0.35, -- s between thuds from the same skater
		NearDistance = 12, -- studs; full volume within this
		FarDistance = 130, -- and silent past this
	},
	-- Sticks on the ice (StarterPlayerScripts.StickSounds): a soft scrape while the blade slides,
	-- and a knock when it comes down or is picked up.
	Stick = {
		TouchHeight = 0.06, -- studs: the blade is on the ice when its lowest point is below this (it rests at 0.026)
		Scrape = {
			Asset = "rbxassetid://9114869118", -- the skating recording's calm part, made drier
			Part = NumberRange.new(5.1, 7.4), -- s
			MinSpeed = 4, -- studs/s of blade movement where it starts ...
			FullSpeed = 45, -- ... and where it's loudest
			SkateShare = 0.12, -- how much plain skating counts, so skating alone barely scrapes
			Volume = 2.5, -- at FullSpeed (the recording is quiet, and the band keeps little of it)
			LowPitch = 0.7, -- slow and fast
			HighPitch = 1.15,
			LowTone = 900, -- Hz; the band that's kept, slow and fast
			HighTone = 2600,
			Attack = 0.03, -- s to come in
			Release = 0.14, -- s to die away
		},
		Knock = {
			-- A real blade smacking the ice, lowered and softened, with a deep "tock" under it (the
			-- same clip at half speed, lows only). Before it (2026-12-22): the puck drop recording,
			-- too loud and too much like the puck landing, then muffled stickhandling taps.
			Asset = "rbxassetid://9114814913", -- "Hockey Stick Single Hits On Ice Taps 7 (SFX)"
			DownPart = { 0, 0.38 }, -- s; the smack, its small bounce and a little of the room
			UpPart = { 0.046, 0.17 }, -- just the bounce
			LiftHeight = 0.15, -- studs the blade must rise to count as picked up
			MinSpeed = 1.2, -- studs/s it comes down (or goes up) with where it's softest ...
			FullSpeed = 35, -- ... and loudest
			Softest = 0.4, -- share of the volume at MinSpeed
			DownVolume = 0.15,
			UpVolume = 0.09, -- picking it up is lighter ...
			DownPitch = 0.9,
			UpPitch = 1.05, -- ... and a little higher
			PitchSpread = 0.06,
			SoftTone = 1500, -- Hz; highs above this are softened: more for gentle ones ...
			HardTone = 3200, -- ... than for hard ones
			BodyVolume = 0.16, -- the tock under it, only when it comes down
			BodyPart = { 0, 0.14 }, -- s
			BodyPitch = 0.47,
			BodyTone = 700, -- Hz
			Gap = 0.15, -- s between two of the same kind
		},
		-- The blade hitting the boards or glass, and the posts or crossbar: a small wood clack
		-- (Hits.Clack.Asset) over a little of the puck's boards or post recording.
		Touch = {
			Boards = { Asset = "rbxassetid://9125608141", Part = { 2.045, 2.6 }, Volume = 0.13, Pitch = 1.25, Tone = 3000, WoodVolume = 0.16 },
			Post = { Asset = "rbxassetid://9116765275", Part = { 0.098, 0.8 }, Volume = 0.13, Pitch = 0.75, Tone = 7000, WoodVolume = 0.12 },
			WoodPart = { 0, 0.25 },
			WoodPitch = 1.15,
			WoodTone = 3500, -- Hz; highs above this are softened
			TouchGap = 0.05, -- studs; closer than this is touching (the simulation keeps 0.01)
			AwayGap = 0.25, -- it must have been this far off for a new hit
			MinSpeed = 6, -- studs/s it closes in with where it's softest ...
			FullSpeed = 50, -- ... and loudest
			Softest = 0.3, -- share of the volume at MinSpeed
			PitchSpread = 0.06,
			Gap = 0.15, -- s between two hits
		},
		OthersVolume = 0.8, -- share, for everyone else's stick
		NearDistance = 8, -- studs; full volume within this
		FarDistance = 55, -- and silent past this
	},
	-- Skating (StarterPlayerScripts.SkateSounds): two layers per skater, both from one
	-- recording. Glide is a soft hiss that follows speed; Dig is the scrape of the edges
	-- biting, in hard turns, carves and stops. Volumes can go above 1 (the recording is quiet).
	Skate = {
		Asset = "rbxassetid://9114869118", -- "Ice Skate Single Person 3 (SFX)", Creator Store
		MinSpeed = 1.5, -- studs/s; silent below this
		FullSpeed = 28, -- loudest from here up (SprintMaxSpeed)
		Glide = {
			LoopStart = 5.1, -- s; the calmest, steadiest part of the recording
			LoopEnd = 7.4,
			OwnVolume = 1.1, -- at FullSpeed. Was 3: your own should sit in the background (2026-12-22)
			OthersVolume = 2.4, -- the same for everyone else, before distance
			Curve = 1.3, -- 1 = loudness grows evenly with speed; higher = quieter at low speed
			LowPitch = 0.92, -- playback speed at MinSpeed ...
			HighPitch = 1.08, -- ... and at FullSpeed
			LowTone = 2500, -- Hz; muffled when slow ...
			HighTone = 14000, -- ... and crisp at FullSpeed
			FadeTime = 0.1, -- s; eases volume changes
		},
		Dig = {
			-- Which part of the recording plays (s). Turns stay clear of the sharp cracks at
			-- 2.6 to 3.6, however long they last; a stop starts right before the loudest one.
			TurnPart = NumberRange.new(3.65, 4.85),
			StopPart = NumberRange.new(3.1, 4.4),
			-- Turns and carves are a soft, deep carve; stops are brighter and louder.
			-- (2026-12-22: "sharp cracks slightly too loud when turning/carving")
			TurnVolume = 0.73, -- loudness of the hardest turn, as a share of a hard stop
			TurnPitch = 0.78, -- playback speed; lower = deeper
			StopPitch = 0.95,
			TurnTone = 3000, -- Hz; highs above this are softened. Lower = duller, easier on the ears
			StopTone = 9000,
			OwnVolume = 1.2, -- a hard stop. Was 1.6 ("punchy, but a lil too loud", 2026-12-22)
			OthersVolume = 2.25,
			SlipMin = 2.5, -- studs/s of sideways slide where the scrape starts ...
			SlipFull = 7, -- ... and where it's loudest (measured: a turn reaches ~5, a carve ~6)
			BrakeMin = 12, -- studs/s^2 of slowing down where it starts ...
			BrakeFull = 50, -- ... and where it's loudest (a hard stop is 55)
			FadeSpeed = 8, -- studs/s; below this it dies away with speed, so a stop ends softly
			PitchSpread = 0.05, -- each dig is up to this much higher or lower, so they vary
			TurnAttack = 0.12, -- s to come in
			StopAttack = 0.04,
			Release = 0.2, -- s to die away
		},
		NearDistance = 8, -- studs; others are at full volume within this
		FarDistance = 90, -- and can't be heard past this
	},
}

-- Goal replay (docs/MATCH_PLAN.md §14, Q54–Q57). Each client records what its own screen drew
-- and plays it back (StarterPlayerScripts.ReplayController); the server only adds the Replay
-- match state, Duration long, between the goal celebration and the faceoff.
Config.Replay = {
	Enabled = true,
	BufferSeconds = 9, -- play each client keeps (must cover Length + AfterGoal + network delay)
	Length = 5, -- seconds of play before the goal (Q55)
	AfterGoal = 2.5, -- seconds after the puck crosses the line: the goal effect plays here (GoalEffects)
	SlowAfter = 0.15, -- the first of those still at SlowSpeed
	SlowSeconds = 1, -- the last this-many seconds before the goal play at SlowSpeed (Q55)
	SlowSpeed = 0.5,
	EndHold = 0.35, -- the last frame stays on screen this long before the faceoff
	-- Puck camera (StarterPlayerScripts.ReplayCamera; it replaced the TV camera of Q54 on
	-- 2026-12-22): follows the shooter from behind and to the side, always facing the net they
	-- attack, then glides over to the puck once it leaves their stick.
	Camera = {
		Distance = 17, -- studs from the shooter ...
		Height = 7, -- ... and above the ice
		SideAngle = 40, -- degrees off straight behind, so the shooter doesn't hide the puck
		ShotDistance = 14, -- the same from the puck, after the shot
		ShotHeight = 5.5,
		ShotSideAngle = 24,
		SwitchTime = 0.7, -- s (on screen) to go from the shooter to the puck
		Fov = 58, -- degrees (vertical)
		ShotFov = 50,
		StartFovKick = 10, -- the first moment starts this much wider and snaps in, on the music's beat
		StartFovTime = 0.25,
		Bank = 3, -- degrees of lean per radian/s of turning ...
		BankMax = 3, -- ... up to this
		TurnSmooth = 0.7, -- s; higher = lazier (all three)
		MoveSmooth = 0.4,
		LookSmooth = 0.2,
		PuckMaxAngle = 20, -- degrees the puck may be from the middle of the view
		GoalBack = 5, -- after the goal it steps back this far from the net, to see the goal effect ...
		GoalUp = 1.2, -- ... and looks this much higher
		GoalTime = 0.9, -- s it takes
		WallMargin = 2, -- studs it stays inside the boards
		SeeThrough = 0.85, -- how faded bodies between it and the puck get (1 = gone)
	},
	Trail = 0.3, -- s of the puck's path drawn behind it, in the scoring team's color (0 = none)
	Bars = 0.09, -- movie bars: share of the screen height each (0 = none)
	Blur = true, -- soft background (depth of field)
}
do
	local RP = Config.Replay
	-- Playback length: normal speed up to the slow part, the slow part, and the rest: 3 s after the goal.
	RP.Duration = (RP.Length - RP.SlowSeconds) + (RP.SlowSeconds + RP.SlowAfter) / RP.SlowSpeed + (RP.AfterGoal - RP.SlowAfter) + RP.EndHold
end

return Config
