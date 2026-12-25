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
-- (the last SlowSeconds before the goal at SlowSpeed) and films them with a camera that follows
-- the shooter, then the puck (ReplayCamera plans its whole path beforehand). Other bodies between the camera and
-- the puck fade; the puck leaves a trail in the scoring team's color.
--
-- When the puck goes in, the scorer's goal effect plays again (GoalEffects).
--
-- Render-only: it never touches the simulation, the physical parts or anything the server
-- sees. The real simulation keeps running underneath; the faceoff puts everyone on their spots.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Config)
local PuckGoal = require(ReplicatedStorage.Simulation.PuckGoal)

local GoalEffects = require(script.Parent:WaitForChild("GoalEffects"))
local ReplayCamera = require(script.Parent:WaitForChild("ReplayCamera"))

local RP = Config.Replay
local localPlayer = game:GetService("Players").LocalPlayer
local camera = workspace.CurrentCamera
local skaterFolder = workspace:WaitForChild("Skaters")
local match = ReplicatedStorage:WaitForChild("Match")

---------------------------------------------------------------------------------------------
-- Recording

type Frame = {
	t: number, -- os.clock() when drawn
	cf: { [number]: CFrame }, -- by index into `tracked`; missing = part not there
	size: { [number]: Vector3 }, -- only parts whose size changes (the drawn shaft)
	bend: { [number]: CFrame }, -- a stick's BoneRoot: its ShaftBone's pose, which bends the hosel
	puck: Vector3?, -- the puck look's position, to find the goal moment
}

local tracked: { BasePart } = {} -- every part we have recorded, by index
local indexOf: { [BasePart]: number } = {}
local resizes: { [number]: boolean } = {}
local bones: { [number]: Bone } = {} -- a stick's ShaftBone, by its BoneRoot's index (StickVisuals)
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
		local bone = part:FindFirstChild("ShaftBone")
		if bone and bone:IsA("Bone") then
			bones[i] = bone
		end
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
	table.clear(bones)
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
	local bend: { [number]: CFrame } = {}
	for i, bone in bones do
		bend[i] = bone.Transform
	end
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
	frames[last] = { t = t, cf = cf, size = size, bend = bend, puck = if puckCF then puckCF.Position else nil }
	while first < last and t - frames[first].t > RP.BufferSeconds do
		frames[first] = nil :: any
		first += 1
	end
end

---------------------------------------------------------------------------------------------
-- The clip

local clipStart, clipEnd, slowFrom = 0, 0, 0
local goalAtTime = 0 -- recording time the puck went in
local goalSide = 1 -- which end
local effect: GoalEffects.Effect? = nil -- the goal effect, once it plays
local EFFECT_VOLUME = 0.55 -- under the music
local shot: ReplayCamera.Path? = nil -- the camera's whole path
local shooter: string? = nil -- whose shot it was (their model's name)
local copies: { [number]: BasePart } = {}
local replayFolder: Folder? = nil

-- A look-only copy: no constraints or welds (but see copyWelds), can't collide or be hit, never
-- replicated.
local function lookCopy(part: BasePart): BasePart
	local archivable = part.Archivable
	part.Archivable = true
	local c = part:Clone()
	part.Archivable = archivable
	for _, child in c:GetChildren() do
		-- Keep what shapes and paints the look (SpecialMesh rounds the skater bodies' pieces, the
		-- bones bend the stick's hosel).
		if not (child:IsA("Bone") or child:IsA("Decal") or child:IsA("Texture") or child:IsA("SurfaceAppearance") or child:IsA("SurfaceGui") or child:IsA("DataModelMesh")) then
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

-- The hosel only bends while it's welded to its bones' part (StickVisuals), so its copy needs
-- the same weld.
local copyBones: { [number]: Bone } = {}
local function copyWelds()
	for i in bones do
		local copy = copies[i]
		local model = tracked[i].Parent
		if copy and model then
			copyBones[i] = copy:FindFirstChild("ShaftBone") :: Bone
			for _, d in model:GetDescendants() do
				if d:IsA("WeldConstraint") or d:IsA("JointInstance") then
					local a, b = indexOf[d.Part0 :: BasePart], indexOf[d.Part1 :: BasePart]
					if a and b and copies[a] and copies[b] then
						local weld = d:Clone()
						weld.Part0, weld.Part1 = copies[a], copies[b]
						weld.Parent = copies[a]
					end
				end
			end
		end
	end
end

-- Where the drawn puck was at recording time t.
local function puckAt(t: number): Vector3?
	local lo, hi = first, last
	while lo < hi do
		local mid = math.ceil((lo + hi) / 2)
		if frames[mid].t <= t then
			lo = mid
		else
			hi = mid - 1
		end
	end
	local a, b = frames[lo], frames[math.min(lo + 1, last)]
	if not (a.puck and b.puck) then
		return a.puck or b.puck
	end
	local alpha = if b.t > a.t then math.clamp((t - a.t) / (b.t - a.t), 0, 1) else 0
	return a.puck:Lerp(b.puck, alpha)
end

-- Where the bodies' pieces were at recording time t (for picking the camera's side).
local function bodiesAt(t: number): { Vector3 }
	local list = {}
	local bodies = workspace:FindFirstChild("SkaterLooks")
	local i = first
	while i < last and frames[i + 1].t <= t do
		i += 1
	end
	for k, cf in frames[i].cf do
		if bodies and tracked[k]:IsDescendantOf(bodies) then
			table.insert(list, cf.Position)
		end
	end
	return list
end

-- Who shot it and when it left their stick: the scoring team's last blade at the puck.
local BLADE_REACH = 1 -- studs from the puck's center that count as on the blade
local function findShooter(goalT: number): (string?, number)
	local sticks = workspace:FindFirstChild("StickLooks")
	local team = match:GetAttribute("LastGoal")
	local blades: { [number]: string } = {} -- recorded part -> skater name
	if sticks then
		for k, part in tracked do
			local model = part:FindFirstAncestorOfClass("Model")
			local skater = if model and model:IsDescendantOf(sticks) then skaterFolder:FindFirstChild(model.Name) else nil
			if skater and part.Name == "Blade" and skater:GetAttribute("Team") == team and not skater:GetAttribute("Goalie") then
				blades[k] = skater.Name
			end
		end
	end
	for i = last, first, -1 do
		local f = frames[i]
		if f.puck and f.t <= goalT then
			for k, name in blades do
				local cf = f.cf[k]
				if cf then
					local half = tracked[k].Size / 2
					local p = cf:PointToObjectSpace(f.puck)
					if (p - p:Max(-half):Min(half)).Magnitude < BLADE_REACH then
						return name, f.t
					end
				end
			end
		end
	end
	return nil, goalT
end

-- The middle of a skater's drawn body at recording time t.
local function bodyAt(name: string, t: number): Vector3?
	local bodies = workspace:FindFirstChild("SkaterLooks")
	local model = bodies and bodies:FindFirstChild(name)
	local lo, hi = first, last
	while lo < hi do
		local mid = math.ceil((lo + hi) / 2)
		if frames[mid].t <= t then
			lo = mid
		else
			hi = mid - 1
		end
	end
	local a, b = frames[lo], frames[math.min(lo + 1, last)]
	local alpha = if b.t > a.t then math.clamp((t - a.t) / (b.t - a.t), 0, 1) else 0
	local sum, count = Vector3.zero, 0
	if model then
		for _, d in model:GetDescendants() do
			local k = if d:IsA("BasePart") and d.Name ~= "Shadow" then indexOf[d] else nil
			local ca, cb = k and a.cf[k], k and b.cf[k]
			if ca and cb then
				sum += ca.Position:Lerp(cb.Position, alpha)
				count += 1
			end
		end
	end
	return if count > 0 then sum / count else nil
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
	goalAtTime = goalT
	local inNet = puckAt(goalT)
	goalSide = if inNet and inNet.X < Config.Rink.Center.X then -1 else 1
	clipStart = math.max(frames[first].t, goalT - RP.Length)
	clipEnd = math.min(frames[last].t, goalT + RP.AfterGoal)
	slowFrom = math.max(goalT - RP.SlowSeconds, clipStart)
	local released
	shooter, released = findShooter(goalT)
	local function shooterAt(t: number): Vector3?
		return if shooter then bodyAt(shooter, t) else nil
	end
	shot = ReplayCamera.plan(puckAt, shooterAt, released, bodiesAt, clipStart, slowFrom, goalT, clipEnd)
	if not shot then
		return false -- no puck in the recording
	end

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
	copyWelds()
	replayFolder = folder
	return true
end

local function dropClip()
	if replayFolder then
		replayFolder:Destroy()
		replayFolder = nil
	end
	table.clear(copies)
	table.clear(copyBones)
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

local elapsed = 0 -- s since the playback began
local replayTime = 0 -- position in the clip (os.clock time of the recording)
local cursor = 1 -- frame at or before replayTime
local faded: { [number]: number } = {} -- how see-through a copy is now, 0..1
local shooterPart: { [number]: boolean } = {} -- the shooter's own copies: they only fade right at the camera
local movedParts: { BasePart } = {}
local movedCFrames: { CFrame } = {}

-- ===== Extras: trail, movie bars, background blur =====
local bars = Instance.new("ScreenGui")
bars.Name = "ReplayBars"
bars.IgnoreGuiInset = true
bars.ResetOnSpawn = false
bars.DisplayOrder = 5 -- under the HUD's text
bars.Enabled = false
bars.Parent = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
local barFrames: { Frame } = {}
for i = 1, 2 do
	local f = Instance.new("Frame")
	f.BackgroundColor3 = Color3.new(0, 0, 0)
	f.BorderSizePixel = 0
	f.AnchorPoint = Vector2.new(0, i - 1)
	f.Position = UDim2.fromScale(0, i - 1)
	f.Parent = bars
	barFrames[i] = f
end

local blur = Instance.new("DepthOfFieldEffect")
blur.Name = "ReplayBlur"
blur.InFocusRadius = 14
blur.NearIntensity = 0
blur.FarIntensity = 0.45
blur.Enabled = false
blur.Parent = Lighting
local otherBlurs: { DepthOfFieldEffect } = {} -- the arena's own, off during the replay

-- The trail: solid pieces along the recorded path, thinner toward the end. A Trail object
-- nearly disappears behind the ice's see-through shine layer.
local TRAIL_PIECES = 16
local TRAIL_WIDTH = 0.16 -- just under the puck's thickness, so the puck covers the front end
local trailParts: { Part } = {}

local function addTrail()
	local color = Config.Match.TeamColors[match:GetAttribute("LastGoal")] or Color3.new(1, 1, 1)
	for i = 1, TRAIL_PIECES do
		local p = Instance.new("Part")
		p.Name = "Trail"
		p.Shape = Enum.PartType.Cylinder
		p.Material = Enum.Material.Neon
		p.Color = color
		p.Anchored = true
		p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
		p.Transparency = 1
		p.Parent = replayFolder
		trailParts[i] = p
	end
end

local function drawTrail()
	local step = RP.Trail / TRAIL_PIECES
	local from = puckAt(replayTime)
	for i, p in trailParts do
		local t = replayTime - i * step
		local to = if t >= clipStart then puckAt(t) else nil
		local len = if from and to then (from - to).Magnitude else 0
		-- Nothing to draw when it's still, or when the puck was moved for a faceoff.
		if from and to and len > 0.02 and len < 6 then
			local width = TRAIL_WIDTH * (1 - 0.75 * (i - 1) / TRAIL_PIECES)
			p.Size = Vector3.new(len + width * 0.3, width, width)
			p.CFrame = CFrame.lookAt((from + to) / 2, to) * CFrame.Angles(0, math.pi / 2, 0)
			p.Transparency = 0
		else
			p.Transparency = 1
		end
		from = to
	end
end

local function startExtras()
	for k in copies do
		local model = tracked[k]:FindFirstAncestorOfClass("Model")
		if model and model.Name == shooter then
			shooterPart[k] = true
		end
	end
	bars.Enabled = RP.Bars > 0
	if RP.Blur then
		for _, e in Lighting:GetChildren() do
			if e:IsA("DepthOfFieldEffect") and e ~= blur and e.Enabled then
				e.Enabled = false
				table.insert(otherBlurs, e)
			end
		end
		blur.Enabled = true
	end
	if RP.Trail > 0 then
		addTrail()
	end
end

local function stopExtras()
	bars.Enabled = false
	blur.Enabled = false
	for _, e in otherBlurs do
		e.Enabled = true
	end
	table.clear(otherBlurs)
	table.clear(faded)
	table.clear(shooterPart)
	table.clear(trailParts) -- they go with the replay's folder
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
	for i, bone in copyBones do
		local ba, bb = a.bend[i], b.bend[i]
		local bend = if ba and bb then ba:Lerp(bb, alpha) else ba or bb
		if bend then
			bone.Transform = bend
		end
	end
	local puck = if puckIndex then copies[puckIndex] else nil
	return if puck then puck.Position else nil
end

-- Fades the copies that are right at the camera or between it and the puck.
local function clearView(from: Vector3, puck: Vector3, dt: number)
	local line = puck - from
	local len = line.Magnitude
	if len < 0.1 then
		return
	end
	local dir = line / len
	local step = 1 - math.exp(-dt / 0.06)
	for i, copy in copies do
		if i ~= puckIndex then
			local d = copy.Position - from
			local along = d:Dot(dir)
			local off = (d - dir * along).Magnitude
			local blocks = d.Magnitude < 2.5 or (not shooterPart[i] and along > 0 and along < len - 1 and off < 1)
			local f = faded[i] or 0
			f += ((if blocks then RP.Camera.SeeThrough else 0) - f) * step
			faded[i] = f
			if f > 0.01 and copy.LocalTransparencyModifier < 1 then
				copy.LocalTransparencyModifier = f
			end
			for _, gui in copy:GetChildren() do
				if gui:IsA("SurfaceGui") then
					gui.Enabled = f < 0.4
				end
			end
		end
	end
end

local function film(puck: Vector3, dt: number)
	local cf, fov = ReplayCamera.at(shot :: ReplayCamera.Path, elapsed)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = cf
	camera.FieldOfView = fov
	blur.FocusDistance = (puck - cf.Position).Magnitude
	clearView(cf.Position, puck, dt)
	drawTrail()
	-- The bars slide in over 0.4 s.
	local open = 1 - (1 - math.min(elapsed / 0.4, 1)) ^ 3
	for _, f in barFrames do
		f.Size = UDim2.fromScale(1, RP.Bars * open)
	end
end

---------------------------------------------------------------------------------------------
-- The flow: record -> (goal) after -> ready -> (Replay state) playing -> record

local phase: "record" | "after" | "ready" | "playing" = "record"
local goalSeen = 0

local function finish()
	if effect then
		effect:stop()
		effect = nil
	end
	stopExtras()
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
	-- Replays are for players on the ice; the lobby keeps its own camera.
	if localPlayer:GetAttribute("OnIce") ~= true then
		if phase ~= "record" or last >= first then
			finish()
		end
		return
	end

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
			elapsed = 0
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
			startExtras()
			if puck then
				film(puck, dt)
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
		elapsed += dt
		replayTime = ReplayCamera.clipTime(elapsed, clipStart, slowFrom, clipEnd) -- holds the last frame
		if not effect and replayTime >= goalAtTime then
			effect = GoalEffects.play(match:GetAttribute("LastEffect"), GoalEffects.place(goalSide), { volume = EFFECT_VOLUME, mood = true })
		end
		local puck = pose()
		if puck then
			film(puck, dt)
		end
	end
end)
