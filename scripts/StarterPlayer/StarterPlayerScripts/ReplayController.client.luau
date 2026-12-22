--!strict
-- ReplayController (client only): the goal replay (docs/MATCH_PLAN.md §14).
--
-- Every frame, after all the look scripts have drawn, it records the pose of what this screen
-- shows: each skater and goalie body look (SkaterLooks), each stick look piece
-- (StickLooks) and the puck look (PuckLook). It keeps the last Config.Replay.BufferSeconds in
-- a ring buffer.
--
-- When the match state turns "Goal" it records Config.Replay.AfterGoal seconds more, then
-- freezes the buffer and makes look-only copies of those parts. While the state is "Replay"
-- it hides the real looks on this screen (LocalTransparencyModifier), plays the copies back
-- (the last SlowSeconds before the goal at SlowSpeed) and films them with a TV camera along
-- the side boards (Q54).
--
-- Render-only: it never touches the simulation, the physical parts or anything the server
-- sees. The real simulation keeps running underneath; the faceoff puts everyone on their spots.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Config)
local PuckGoal = require(ReplicatedStorage.Simulation.PuckGoal)

local RP = Config.Replay
local R = Config.Rink
local camera = workspace.CurrentCamera
local skaterFolder = workspace:WaitForChild("Skaters")
local match = ReplicatedStorage:WaitForChild("Match")

---------------------------------------------------------------------------------------------
-- Recording

type Frame = {
	t: number, -- os.clock() when drawn
	cf: { [number]: CFrame }, -- by index into `tracked`; missing = part not there
	size: { [number]: Vector3 }, -- only parts whose size changes (the drawn shaft)
	puck: Vector3?, -- the puck look's position, to find the goal moment
}

local tracked: { BasePart } = {} -- every part we have recorded, by index
local indexOf: { [BasePart]: number } = {}
local resizes: { [number]: boolean } = {}
local puckIndex: number? = nil

local frames: { [number]: Frame } = {}
local first, last = 1, 0 -- live range of `frames`
local lastScan = -math.huge

local function track(part: BasePart, resizable: boolean): number
	local i = indexOf[part]
	if not i then
		table.insert(tracked, part)
		i = #tracked
		indexOf[part] = i
		resizes[i] = resizable or nil
	end
	return i
end

-- Finds parts that appeared since the last scan (new skaters, rebuilt stick looks).
local function rescan()
	-- Skater and goalie bodies: the drawn bodies (SkaterLooks).
	local bodies = workspace:FindFirstChild("SkaterLooks")
	if bodies then
		for _, d in bodies:GetDescendants() do
			if d:IsA("BasePart") then
				track(d, false)
			end
		end
	end
	local looks = workspace:FindFirstChild("StickLooks")
	if looks then
		for _, d in looks:GetDescendants() do
			if d:IsA("BasePart") then
				-- StickVisuals stretches the drawn shaft every frame.
				track(d, d.Name == "Shaft")
			end
		end
	end
	local puckLook = workspace:FindFirstChild("PuckLook")
	if puckLook and puckLook:IsA("BasePart") then
		puckIndex = track(puckLook, false)
	end
end

local function clearBuffer()
	table.clear(frames)
	first, last = 1, 0
	-- Forget parts that are gone, so the list doesn't grow over a long session.
	table.clear(tracked)
	table.clear(indexOf)
	table.clear(resizes)
	puckIndex = nil
	lastScan = -math.huge
end

local function record(t: number)
	if t - lastScan > 0.25 then
		lastScan = t
		rescan()
	end
	local cf: { [number]: CFrame } = {}
	local size: { [number]: Vector3 } = {}
	for i, part in tracked do
		if part.Parent then
			cf[i] = part.CFrame
			if resizes[i] then
				size[i] = part.Size
			end
		end
	end
	local puckCF = if puckIndex then cf[puckIndex] else nil
	last += 1
	frames[last] = { t = t, cf = cf, size = size, puck = if puckCF then puckCF.Position else nil }
	while first < last and t - frames[first].t > RP.BufferSeconds do
		frames[first] = nil :: any
		first += 1
	end
end

---------------------------------------------------------------------------------------------
-- The clip

local clipStart, clipEnd, slowFrom = 0, 0, 0
local copies: { [number]: BasePart } = {}
local replayFolder: Folder? = nil

-- A look-only copy: no constraints or welds, can't collide or be hit, never replicated.
local function lookCopy(part: BasePart): BasePart
	local archivable = part.Archivable
	part.Archivable = true
	local c = part:Clone()
	part.Archivable = archivable
	for _, child in c:GetChildren() do
		-- Keep what shapes and paints the look (SpecialMesh rounds the skater bodies' pieces).
		if not (child:IsA("Decal") or child:IsA("Texture") or child:IsA("SurfaceAppearance") or child:IsA("SurfaceGui") or child:IsA("DataModelMesh")) then
			child:Destroy()
		end
	end
	c.Anchored = true
	c.CanCollide = false
	c.CanQuery = false
	c.CanTouch = false
	c.Massless = true
	c.CollisionGroup = "Default"
	c.LocalTransparencyModifier = 0
	for _, gui in c:GetChildren() do
		if gui:IsA("SurfaceGui") then
			gui.Enabled = true -- your own jersey text is off on your screen; the replay shows it
		end
	end
	return c
end

-- Called when recording stops: picks the clip and copies what's in it.
local function prepare(goalSeen: number): boolean
	if last < first then
		return false
	end
	-- The goal moment on this screen: the first frame in the last ~1.5 s with the drawn puck in
	-- a net. The state change arrives a little after the puck crossed the line here.
	local goalT = goalSeen
	for i = first, last do
		local f = frames[i]
		if f.t >= goalSeen - 1.5 and f.puck and PuckGoal.goalAt(f.puck) then
			goalT = f.t
			break
		end
	end
	clipStart = math.max(frames[first].t, goalT - RP.Length)
	clipEnd = math.min(frames[last].t, goalT + RP.AfterGoal)
	slowFrom = goalT - RP.SlowSeconds

	local folder = Instance.new("Folder")
	folder.Name = "ReplayLooks"
	for i, part in tracked do
		-- Parts already destroyed (a skater who left) are skipped.
		if part.Parent then
			local c = lookCopy(part)
			c.Parent = folder
			copies[i] = c
		end
	end
	replayFolder = folder
	return true
end

local function dropClip()
	if replayFolder then
		replayFolder:Destroy()
		replayFolder = nil
	end
	table.clear(copies)
end

---------------------------------------------------------------------------------------------
-- Playback

local hidden: { [BasePart]: number } = {} -- real look parts hidden during playback -> old value
-- Their GUIs (jersey name and number, name tags) aren't hidden by the part's transparency, so
-- they're switched off too, or they'd float where the real bodies stand -> old Enabled.
local hiddenGuis: { [LayerCollector]: boolean } = {}

local function hide(inst: Instance)
	if inst:IsA("BasePart") and hidden[inst] == nil then
		hidden[inst] = inst.LocalTransparencyModifier
		inst.LocalTransparencyModifier = 1
	elseif inst:IsA("LayerCollector") and hiddenGuis[inst] == nil then
		hiddenGuis[inst] = inst.Enabled
		inst.Enabled = false
	end
end

local function hideReal()
	for _, d in skaterFolder:GetDescendants() do
		hide(d)
	end
	for _, name in { "StickLooks", "SkaterLooks" } do
		local looks = workspace:FindFirstChild(name)
		if looks then
			for _, d in looks:GetDescendants() do
				hide(d)
			end
		end
	end
	local puckLook = workspace:FindFirstChild("PuckLook")
	if puckLook then
		hide(puckLook)
	end
end

local function showReal()
	for part, value in hidden do
		if part.Parent then
			part.LocalTransparencyModifier = value
		end
	end
	table.clear(hidden)
	for gui, enabled in hiddenGuis do
		if gui.Parent then
			gui.Enabled = enabled
		end
	end
	table.clear(hiddenGuis)
end

local replayTime = 0 -- position in the clip (os.clock time of the recording)
local cursor = 1 -- frame at or before replayTime
local camPos = Vector3.zero
local camLook = Vector3.zero
local movedParts: { BasePart } = {}
local movedCFrames: { CFrame } = {}

-- Where the TV camera wants to be for a puck at `puck`: above the -Z side boards, level with
-- the puck along the rink, short of the ends.
local function cameraSpot(puck: Vector3): Vector3
	local reach = R.HalfLength - RP.CameraEndMargin
	local x = math.clamp(puck.X - R.Center.X, -reach, reach)
	return Vector3.new(R.Center.X + x, R.IceY + RP.CameraHeight, R.Center.Z - R.HalfWidth - RP.CameraBack)
end

local function ease(current: Vector3, target: Vector3, time: number, dt: number): Vector3
	return current:Lerp(target, 1 - math.exp(-3 * dt / time))
end

-- Puts every copy where the recording had it at replayTime. Returns the puck's position.
local function pose(): Vector3?
	while cursor < last and frames[cursor + 1].t <= replayTime do
		cursor += 1
	end
	local a = frames[cursor]
	local b = frames[math.min(cursor + 1, last)]
	local alpha = if b.t > a.t then math.clamp((replayTime - a.t) / (b.t - a.t), 0, 1) else 0
	table.clear(movedParts)
	table.clear(movedCFrames)
	for i, copy in copies do
		local ca, cb = a.cf[i], b.cf[i]
		local c = if ca and cb then ca:Lerp(cb, alpha) else ca or cb
		if c then
			copy.LocalTransparencyModifier = 0
			table.insert(movedParts, copy)
			table.insert(movedCFrames, c)
			local sa, sb = a.size[i], b.size[i]
			local s = if sa and sb then sa:Lerp(sb, alpha) else sa or sb
			if s and (copy.Size - s).Magnitude > 1e-3 then
				copy.Size = s
			end
		else
			copy.LocalTransparencyModifier = 1 -- not on the ice at this moment
		end
	end
	workspace:BulkMoveTo(movedParts, movedCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	local puck = if puckIndex then copies[puckIndex] else nil
	return if puck then puck.Position else nil
end

local function aimCamera(puck: Vector3, dt: number, snap: boolean)
	local spot = cameraSpot(puck)
	if snap then
		camPos, camLook = spot, puck
	else
		camPos = ease(camPos, spot, RP.CameraFollowTime, dt)
		camLook = ease(camLook, puck, RP.LookFollowTime, dt)
	end
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(camPos, camLook)
	-- Zoom so about FrameWidth studs of ice fit across the view at the puck.
	local view = camera.ViewportSize
	local aspect = if view.Y > 0 then view.X / view.Y else 16 / 9
	local halfH = math.atan(RP.FrameWidth / 2 / math.max(1, (camLook - camPos).Magnitude))
	local fov = 2 * math.deg(math.atan(math.tan(halfH) / aspect))
	camera.FieldOfView = math.clamp(fov, RP.MinFov, RP.MaxFov)
end

---------------------------------------------------------------------------------------------
-- The flow: record -> (goal) after -> ready -> (Replay state) playing -> record

local phase: "record" | "after" | "ready" | "playing" = "record"
local goalSeen = 0

local function finish()
	showReal()
	dropClip()
	clearBuffer()
	phase = "record"
end

RunService:BindToRenderStep("ReplayController", Enum.RenderPriority.Last.Value + 1, function(dt: number)
	if not RP.Enabled then
		return
	end
	local state = match:GetAttribute("State")
	local t = os.clock()

	if phase == "record" then
		if state == "Faceoff" or state == "Live" then
			record(t)
		elseif state == "Shootout" then
			-- Each attempt starts a fresh recording, so the winning goal's replay (Q61) shows
			-- only that attempt.
			if match:GetAttribute("SOPhase") == "Setup" then
				if last >= first then
					clearBuffer()
				end
			else
				record(t)
			end
		elseif state == "Goal" then
			record(t)
			goalSeen = t
			phase = "after"
		elseif last >= first then
			clearBuffer() -- between plays (waiting, intermission, end): start fresh
		end
	elseif phase == "after" then
		if state ~= "Goal" and state ~= "Replay" then
			finish()
		elseif t < goalSeen + RP.AfterGoal and state == "Goal" then
			record(t)
		elseif prepare(goalSeen) then
			phase = "ready"
		else
			finish()
		end
	elseif phase == "ready" then
		if state == "Replay" then
			phase = "playing"
			replayTime = clipStart
			cursor = first
			while cursor < last and frames[cursor + 1].t <= replayTime do
				cursor += 1
			end
			hideReal()
			if replayFolder then
				replayFolder.Parent = workspace
			end
			local puck = pose()
			if puck then
				aimCamera(puck, dt, true)
			end
		elseif state ~= "Goal" then
			finish()
		end
	elseif phase == "playing" then
		if state ~= "Replay" then
			finish()
			return
		end
		hideReal() -- anything that appeared since (cheap: already-hidden parts are skipped)
		local speed = if replayTime >= slowFrom then RP.SlowSpeed else 1
		replayTime = math.min(replayTime + dt * speed, clipEnd) -- then holds the last frame
		local puck = pose()
		if puck then
			aimCamera(puck, dt, false)
		end
	end
end)
