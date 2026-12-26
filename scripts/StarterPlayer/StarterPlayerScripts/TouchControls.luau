--!strict
-- TouchControls (client only): playing with two thumbs (docs/MOBILE_PLAN.md).
--   * Left thumb: a joystick that appears where it lands. Up/down skates, left/right turns; pushing
--     past its edge sprints. A slider at the left edge sets the blade angle (up = LIFT).
--   * Right thumb: dragging moves the stick, like a mouse; lifting leaves it where it is.
--   * CARVE and STOP hold while the thumb is down, and dragging on from them moves the stick too,
--     so the thumb never has to let go of it. JUMP is a tap, WATCH switches on and off, PUCK brings
--     the puck (warm-up, practice and the tutorial only).
-- Each finger is followed from landing to lifting. The skating inputs go into the "Touch" bindings of
-- the player's InputActions, from inside the simulation step like the mouse aim
-- (StickInputController, which also takes the stick drags and the blade angle from here).
-- Only on the ice, when the player is using touch. All numbers are in Config.Touch.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Config)
local Kit = require(script.Parent:WaitForChild("Kit"))

local T = Config.Touch
local STEPS = Config.Stick.BladeAngleSteps

local player = Players.LocalPlayer
local controls = player:WaitForChild("Inputs"):WaitForChild("Controls")

local TouchControls = {}

---------------------------------------------------------------------------------------------
-- What the thumbs say

local shown = false
local move = Vector2.zero
local sprint = false
local watching = false
local drag = Vector2.zero -- stick travel in points since it was last taken
local heldUntil: { [string]: number } = {} -- Carve, HardStop, Jump, ResetPuck: os.clock() it lasts to
local onBlade: ((number) -> ())? = nil

-- On screen and in use (on the ice, no menu, touch).
function TouchControls.active(): boolean
	return shown
end
function TouchControls.usingTouch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end
function TouchControls.takeDrag(): Vector2
	local d = drag
	drag = Vector2.zero
	return d
end
function TouchControls.watching(): boolean
	return shown and watching
end
-- `callback` gets the blade steps the slider is put on.
function TouchControls.bladeMoved(callback: (number) -> ())
	onBlade = callback
end
-- A short press of an action (Jump, ResetPuck).
function TouchControls.tap(action: string)
	heldUntil[action] = math.max(heldUntil[action] or 0, os.clock() + T.TapTime)
end

---------------------------------------------------------------------------------------------
-- What it looks like

local gui = Kit.screenGui("TouchControls", 4)
gui.Enabled = false
local area = Instance.new("Frame") -- the screen inside the notch and the home bar
area.Name = "Area"
area.Size = UDim2.fromScale(1, 1)
area.BackgroundTransparency = 1
area.Parent = gui

local function disc(name: string, color: Color3, clear: number): (Frame, UIStroke)
	local f = Instance.new("Frame")
	f.Name = name
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.BackgroundColor3 = color
	f.BackgroundTransparency = clear
	f.BorderSizePixel = 0
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = f
	local s = Instance.new("UIStroke")
	s.Color = Kit.White
	s.Transparency = 0.45
	s.Thickness = 1.5
	s.Parent = f
	f.Parent = area
	return f, s
end
local function word(parent: Instance, text: string, size: number): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = "Label"
	l.BackgroundTransparency = 1
	l.Size = UDim2.fromScale(1, 1)
	l.FontFace = Kit.TitleFont
	l.Text = text
	l.TextSize = size
	l.TextColor3 = Kit.White
	l.TextStrokeTransparency = 0.7
	l.Parent = parent
	return l
end

local sprintRing, sprintLine = disc("SprintEdge", Kit.GlowBlue, 1)
local base = disc("Joystick", Kit.Ink, 0.7)
local knob = disc("Knob", Kit.White, 0.35)
local sprintWord = word(sprintRing, "SPRINT", 9)
sprintWord.Size = UDim2.new(1, 0, 0, 12)
sprintWord.AnchorPoint = Vector2.new(0, 1)
sprintWord.Position = UDim2.fromOffset(0, -3)

local slider = Instance.new("Frame")
slider.Name = "Blade"
slider.BackgroundTransparency = 1
slider.Parent = area
local rail = Instance.new("Frame")
rail.Name = "Rail"
rail.AnchorPoint = Vector2.new(0.5, 0)
rail.Position = UDim2.fromScale(0.5, 0)
rail.Size = UDim2.new(0, 6, 1, 0)
rail.BackgroundColor3 = Kit.Ink
rail.BackgroundTransparency = 0.45
rail.BorderSizePixel = 0
rail.Parent = slider
Kit.round(rail, 3)
for i = 0, 2 * STEPS do
	local tick = Instance.new("Frame")
	tick.Name = "Tick"
	tick.AnchorPoint = Vector2.new(0.5, 0.5)
	tick.Position = UDim2.fromScale(0.5, i / (2 * STEPS))
	tick.Size = UDim2.fromOffset(if i == STEPS then 24 else 14, 2)
	tick.BackgroundColor3 = Kit.White
	tick.BackgroundTransparency = if i == STEPS then 0.1 else 0.5
	tick.BorderSizePixel = 0
	tick.Parent = slider
end
local handle = Instance.new("Frame")
handle.Name = "Handle"
handle.AnchorPoint = Vector2.new(0.5, 0.5)
handle.Size = UDim2.fromOffset(34, 14)
handle.BackgroundColor3 = Kit.White
handle.BorderSizePixel = 0
handle.ZIndex = 2
handle.Parent = slider
Kit.round(handle, 7)
local liftWord = word(slider, "LIFT", 10)
liftWord.AnchorPoint = Vector2.new(0.5, 1)
liftWord.Position = UDim2.new(0.5, 0, 0, -8)
liftWord.Size = UDim2.fromOffset(60, 12)

local BUTTON_WORDS = { Carve = "CARVE", Stop = "STOP", Jump = "JUMP", Watch = "WATCH", Puck = "PUCK" }
local ACTIONS = { Carve = "Carve", Stop = "HardStop", Jump = "Jump", Puck = "ResetPuck" }
local faces: { [string]: Frame } = {}
for id, text in BUTTON_WORDS do
	local f = disc(id, Kit.Ink, 0.55)
	word(f, text, if (T.Buttons :: any)[id].R >= 34 then 11 else 9)
	faces[id] = f
end

-- Where everything is, in the area's own points. Hit tests use the same numbers.
local size, scale = Vector2.zero, 1
local spots: { [string]: { at: Vector2, r: number } } = {}
local home = Vector2.zero
local function round(f: Frame, at: Vector2, r: number)
	f.Position = UDim2.fromOffset(at.X, at.Y)
	f.Size = UDim2.fromOffset(2 * r, 2 * r)
end
local function placeJoystick(at: Vector2, push: Vector2)
	local r = T.JoystickRadius * scale
	round(base, at, r)
	round(sprintRing, at, r * T.SprintOn)
	round(knob, at + push, r * 0.42)
end
local function layout()
	size = area.AbsoluteSize
	if size.Y < 1 then
		return
	end
	scale = math.clamp(size.Y / T.ScaleHeight, T.MinScale, T.MaxScale)
	for id, face in faces do
		local b = (T.Buttons :: any)[id]
		local at = Vector2.new(size.X - b.X * scale, size.Y - b.Y * scale)
		spots[id] = { at = at, r = b.R * scale }
		round(face, at, b.R * scale)
	end
	home = Vector2.new(T.Home.X * scale, size.Y - T.Home.Y * scale)
	placeJoystick(home, Vector2.zero)
	slider.Size = UDim2.fromOffset(2 * T.Slider.Grab * scale, T.Slider.Height * scale)
	slider.Position = UDim2.fromOffset((T.Slider.X - T.Slider.Grab) * scale, T.Slider.Top * scale)
end
area:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)

-- The blade angle now (steps as in the simulation: + closes the forehand). Up on the slider opens it.
function TouchControls.showBlade(steps: number)
	handle.Position = UDim2.fromScale(0.5, (steps + STEPS) / (2 * STEPS))
end
TouchControls.showBlade(0)

---------------------------------------------------------------------------------------------
-- The fingers

type Finger = { kind: string, from: Vector2, last: Vector2, button: string? }
local fingers: { [InputObject]: Finger } = {}
local lastSliderTap = 0

local function pointOf(input: InputObject): Vector2
	return Vector2.new(input.Position.X, input.Position.Y) - area.AbsolutePosition
end

local function paint()
	for id, face in faces do
		local on = id == "Watch" and watching
		for _, finger in fingers do
			on = on or finger.button == id
		end
		face.BackgroundColor3 = if on then Kit.GlowBlue else Kit.Ink
		face.BackgroundTransparency = if on then 0.25 else 0.55
	end
	local pushing = false
	for _, finger in fingers do
		pushing = pushing or finger.kind == "Move"
	end
	base.BackgroundTransparency = if pushing then 0.6 else 0.75
	knob.BackgroundTransparency = if pushing then 0.2 else 0.5
	sprintRing.BackgroundTransparency = if sprint then 0.6 else 1
	sprintLine.Color = if sprint then Kit.GlowBlue else Kit.White
	sprintLine.Transparency = if sprint then 0 else 0.8
	sprintWord.TextTransparency = if sprint then 0 else 0.45
end

-- One direction of the joystick, without its dead zone.
local function live(v: number): number
	return math.sign(v) * math.max(0, math.abs(v) - T.DeadZone) / (1 - T.DeadZone)
end
local function push(finger: Finger, at: Vector2)
	local off = (at - finger.from) / (T.JoystickRadius * scale)
	local far = off.Magnitude
	local inside = if far > 1 then off / far else off
	local v = Vector2.new(live(inside.X), -live(inside.Y))
	move = if v.Magnitude > 1 then v.Unit else v
	local ahead = far > 0 and math.abs(off.Y) / far >= T.SprintMinAhead
	sprint = ahead and far >= (if sprint then T.SprintOff else T.SprintOn)
	local most = T.SprintOn * T.JoystickRadius * scale
	local shift = at - finger.from
	placeJoystick(finger.from, if shift.Magnitude > most then shift.Unit * most else shift)
end

local function setBlade(at: Vector2)
	local share = math.clamp((at.Y - T.Slider.Top * scale) / (T.Slider.Height * scale), 0, 1)
	if onBlade then
		onBlade(math.round(share * 2 * STEPS) - STEPS)
	end
end

local function land(input: InputObject, at: Vector2)
	local finger: Finger = { kind = "Stick", from = at, last = at, button = nil }
	local S = T.Slider
	if
		math.abs(at.X - S.X * scale) <= S.Grab * scale
		and at.Y >= (S.Top - 22) * scale
		and at.Y <= (S.Top + S.Height + 14) * scale
	then
		finger.kind = "Blade"
		if os.clock() - lastSliderTap < T.DoubleTap then
			finger.kind = "Done" -- the second tap: flat
			if onBlade then
				onBlade(0)
			end
		else
			setBlade(at)
		end
		lastSliderTap = os.clock()
	elseif at.X <= size.X * T.LeftShare then
		finger.kind = "Move"
		for _, other in fingers do
			if other.kind == "Move" then
				finger.kind = "Done" -- one joystick at a time
			end
		end
		if finger.kind == "Move" then
			push(finger, at)
		end
	else
		local near = math.huge
		for id, spot in spots do
			local d = (at - spot.at).Magnitude - spot.r
			if faces[id].Visible and d <= T.GrabExtra * scale and d < near then
				near, finger.button = d, id
			end
		end
		if finger.button == "Watch" then
			watching = not watching
			finger.kind = "Done"
		elseif finger.button then
			TouchControls.tap((ACTIONS :: any)[finger.button])
		end
	end
	fingers[input] = finger
	paint()
end

local function lift(input: InputObject)
	local finger = fingers[input]
	if not finger then
		return
	end
	fingers[input] = nil
	if finger.kind == "Move" then
		move, sprint = Vector2.zero, false
		placeJoystick(home, Vector2.zero)
	end
	paint()
end
local function liftAll()
	for input in table.clone(fingers) do
		lift(input)
	end
	drag = Vector2.zero
	table.clear(heldUntil)
end

UserInputService.InputBegan:Connect(function(input, processed)
	if shown and not processed and input.UserInputType == Enum.UserInputType.Touch then
		land(input, pointOf(input))
	end
end)
UserInputService.InputChanged:Connect(function(input)
	local finger = fingers[input]
	if not finger then
		return
	end
	local at = pointOf(input)
	if finger.kind == "Move" then
		push(finger, at)
		paint()
	elseif finger.kind == "Blade" then
		setBlade(at)
	elseif finger.kind == "Stick" then
		drag += at - finger.last
	end
	finger.last = at
end)
UserInputService.InputEnded:Connect(lift)
UserInputService.WindowFocusReleased:Connect(liftAll) -- a call or the home bar: nobody says those fingers lifted

---------------------------------------------------------------------------------------------
-- Into the simulation

local OUT = { "Carve", "HardStop", "Jump", "ResetPuck" }
local bindings: { [string]: InputBinding } = {}
for _, name in { "Move", "Sprint", "Carve", "HardStop", "Jump", "ResetPuck" } do
	bindings[name] = controls:WaitForChild(name):WaitForChild("Touch") :: InputBinding
end
local sent: { [string]: any } = {}
local function send(name: string, value: any)
	if sent[name] ~= value then
		sent[name] = value
		bindings[name]:Fire(value)
	end
end

RunService:BindToSimulation(function()
	if not shown or RunService:IsResimulating() or not (controls :: InputContext).Enabled then
		return
	end
	local now = os.clock()
	send("Move", move)
	send("Sprint", sprint)
	for _, action in OUT do
		local on = (heldUntil[action] or 0) > now
		for _, finger in fingers do
			on = on or (finger.button ~= nil and (ACTIONS :: any)[finger.button] == action)
		end
		send(action, on)
	end
end, Enum.StepFrequency.Hz60, 1000)

---------------------------------------------------------------------------------------------
-- When it's there

-- Lets go of everything. LobbyController calls it right before it switches the skating controls off:
-- an action that's off ignores us and would come back still pressed.
function TouchControls.letGo()
	if not shown or not (controls :: InputContext).Enabled then
		return
	end
	liftAll()
	send("Move", Vector2.zero)
	send("Sprint", false)
	for _, action in OUT do
		send(action, false)
	end
end

local function refresh()
	local touch, onIce = TouchControls.usingTouch(), player:GetAttribute("OnIce") == true
	-- Roblox's own joystick and jump button are for the lobby.
	local theirs = not onIce
	if GuiService.TouchControlsEnabled ~= theirs then
		GuiService.TouchControlsEnabled = theirs
	end
	local now = touch and onIce and player:GetAttribute("MenuOpen") ~= true
	if not onIce then
		watching = false
	end
	if now == shown then
		return
	end
	if not now then
		TouchControls.letGo()
		liftAll()
	end
	shown = now
	table.clear(sent) -- the actions may have been switched off meanwhile: say everything again
	gui.Enabled = now
	if now then
		layout()
	end
	paint()
end
player:GetAttributeChangedSignal("OnIce"):Connect(refresh)
player:GetAttributeChangedSignal("MenuOpen"):Connect(refresh)
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh)
-- The puck may only be brought outside a match (MatchServer keeps its Practice attribute; the
-- simulation checks it too).
task.spawn(function()
	local puck = workspace:WaitForChild("Puck")
	local function allowed()
		faces.Puck.Visible = puck:GetAttribute("Practice") ~= false
	end
	puck:GetAttributeChangedSignal("Practice"):Connect(allowed)
	allowed()
end)
gui.Parent = player:WaitForChild("PlayerGui")
layout()
refresh()

return TouchControls
