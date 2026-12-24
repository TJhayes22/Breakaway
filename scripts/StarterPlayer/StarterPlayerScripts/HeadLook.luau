--!strict
-- HeadLook (client): tells the server where you're free looking, so your head turns on other
-- players' screens (docs/CHARACTER_PLAN.md §23). CameraController calls report() every frame
-- with the free look's offset from the normal view; this sends it only when it changed, at most
-- Config.Look.HeadTurn.SendRate times a second. The server checks it (HeadLookServer) and
-- SkaterPose turns the head. Look only: the simulation never reads it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local H = require(ReplicatedStorage.Config).Look.HeadTurn
local YAW, UP, DOWN = math.rad(H.YawMax), math.rad(H.UpMax), math.rad(H.DownMax)
local STEP = math.rad(1) -- smaller changes aren't worth a message

local remote = ReplicatedStorage:WaitForChild("HeadLook") :: RemoteEvent

local HeadLook = {}

local sentYaw, sentPitch = 0, 0
local sentAt = -math.huge

-- yaw: + is left, pitch: + is up (radians), both from the normal view.
function HeadLook.report(yaw: number, pitch: number)
	if not H.Enabled then
		return
	end
	yaw = math.clamp(yaw, -YAW, YAW)
	pitch = math.clamp(pitch, -DOWN, UP)
	if math.abs(yaw) < STEP and math.abs(pitch) < STEP then
		yaw, pitch = 0, 0 -- so the head always ends up exactly straight
	end
	if yaw == sentYaw and pitch == sentPitch then
		return
	end
	local small = math.abs(yaw - sentYaw) < STEP and math.abs(pitch - sentPitch) < STEP
	if small and (yaw ~= 0 or pitch ~= 0) then
		return
	end
	local now = os.clock()
	if now - sentAt < 1 / H.SendRate then
		return -- the next frames try again with the newest look
	end
	sentAt, sentYaw, sentPitch = now, yaw, pitch
	remote:FireServer(yaw, pitch)
end

-- A new skater starts looking straight ahead.
function HeadLook.reset()
	sentYaw, sentPitch = 0, 0
end

return HeadLook
