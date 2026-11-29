--!strict
-- InputNet: our own delivery of each player's inputs to the server (docs/MATCH_PLAN.md §24).
--
-- Why: on a bad wifi connection (6 ms ping, but packets dropped or bunched up), Roblox's
-- InputAction delivery left 25-53% of input updates late on a live server, and each one became
-- a correction of your own skater and stick. On good wifi both deliveries are clean. In
-- Studio at +-300 ms jitter this one gave ~30-40% fewer corrections (MATCH_PLAN.md §24.5).
--
-- How:
--   * Client: every simulation step (not while resimulating) the local skater's input for
--     that frame is recorded in a short history. After every frame the newest SendFrames
--     frames go to the server in one UnreliableRemoteEvent message (a packed buffer, 10 bytes
--     a frame), so a lost or late message is covered by the next ones.
--   * Server: each message is unpacked, cleaned (SkaterInput.clean, never trusted) and
--     stored by frame. Frames already used, or far from the server's own frame, are ignored,
--     so a client can't rewrite the past.
--   * Both use the input of frame F - Config.Input.Delay when simulating frame F: the client
--     from its history, the server from its buffer. Delay 0 (Q73) keeps your controls
--     instant; your client runs a few frames ahead of the server, which is the slack. If the
--     server has nothing for that frame, it repeats the player's last input and counts a
--     miss (a correction for that player when the real input arrives).
--   * Per player on/off: the skater Root attribute OwnInput (set by the server, so client and
--     server switch on the same frame). F8 asks the server to switch it, for comparing with
--     Roblox's delivery on a live server. Off = inputs straight from InputActions, as before.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Config)
local SkaterInput = require(script.Parent.SkaterInput)

type Input = SkaterInput.Input

local isServer = RunService:IsServer()
local DELAY = Config.Input.Delay
local SEND_FRAMES = Config.Input.SendFrames
local GRID = 4096 -- SkaterInput's precision: every value packs exactly
local HEADER = 5 -- u32 newest frame + u8 count
local PER_FRAME = 10 -- i16 move X, i16 move Y, i16 aim X, u16 aim Y, i8 blade, u8 flags
local MAX_FRAMES = 16 -- most frames the server accepts in one message
local KEEP = 120 -- frames of history/buffer kept (2 s)

local InputNet = {}

-- The frame being simulated (time() is the fixed simulation time, synchronized and rolled back).
function InputNet.frame(): number
	return math.round(time() * 60)
end

function InputNet.enabled(root: BasePart): boolean
	return root:GetAttribute("OwnInput") == true
end

local function pack(newest: number, inputs: { Input }): buffer
	local b = buffer.create(HEADER + PER_FRAME * #inputs)
	buffer.writeu32(b, 0, newest)
	buffer.writeu8(b, 4, #inputs)
	for i, input in inputs do
		local o = HEADER + (i - 1) * PER_FRAME
		buffer.writei16(b, o, math.round(input.move.X * GRID))
		buffer.writei16(b, o + 2, math.round(input.move.Y * GRID))
		buffer.writei16(b, o + 4, math.round(input.aim.X * GRID))
		buffer.writeu16(b, o + 6, math.round(input.aim.Y * GRID))
		buffer.writei8(b, o + 8, input.bladeSteps)
		buffer.writeu8(b, o + 9, SkaterInput.flags(input))
	end
	return b
end

---------------------------------------------------------------------------------------------
-- Client

local history: { [number]: Input } = {}
local newestRecorded = -1

-- The input to simulate the local skater with on `frame`. `live` is what its InputActions
-- say now; it's recorded the first time the frame is simulated (resimulations replay the
-- record, so they always match what was sent).
function InputNet.clientInput(frame: number, live: Input): Input
	if not RunService:IsResimulating() and history[frame] == nil then
		history[frame] = live
		if frame > newestRecorded then
			newestRecorded = frame
		end
		history[frame - KEEP] = nil
	end
	return history[frame - DELAY] or live
end

---------------------------------------------------------------------------------------------
-- Server

type Buffer = {
	frames: { [number]: Input },
	last: Input?,
	used: number, -- newest frame already simulated with (later writes to it are ignored)
	steps: number, -- stats since the last takeStats
	misses: number,
	minSlack: number, -- how many frames early the newest input arrived, worst case
}
local buffers: { [number]: Buffer } = {}

local function bufferFor(userId: number): Buffer
	local b = buffers[userId]
	if not b then
		b = { frames = {}, last = nil, used = -1, steps = 0, misses = 0, minSlack = math.huge }
		buffers[userId] = b
	end
	return b
end

local function receive(player: Player, data: any)
	if typeof(data) ~= "buffer" then
		return
	end
	local len = buffer.len(data)
	if len < HEADER or len > HEADER + PER_FRAME * MAX_FRAMES then
		return
	end
	local newest = buffer.readu32(data, 0)
	local count = buffer.readu8(data, 4)
	if count == 0 or count > MAX_FRAMES or len ~= HEADER + PER_FRAME * count then
		return
	end
	local now = InputNet.frame()
	-- Frames far from the server's own frame are junk or a broken clock: ignore the message.
	if newest < now - KEEP or newest > now + KEEP then
		return
	end
	local b = bufferFor(player.UserId)
	b.minSlack = math.min(b.minSlack, newest - now)
	for i = 1, count do
		local frame = newest - (i - 1)
		if frame > b.used and b.frames[frame] == nil then
			local o = HEADER + (i - 1) * PER_FRAME
			b.frames[frame] = SkaterInput.clean(
				Vector2.new(buffer.readi16(data, o) / GRID, buffer.readi16(data, o + 2) / GRID),
				Vector2.new(buffer.readi16(data, o + 4) / GRID, buffer.readu16(data, o + 6) / GRID),
				buffer.readi8(data, o + 8),
				buffer.readu8(data, o + 9)
			)
		end
	end
end

-- The input to simulate a player's skater with on `frame` (server, inside the simulation).
function InputNet.serverInput(userId: number, frame: number): Input
	local b = bufferFor(userId)
	local want = frame - DELAY
	local input = b.frames[want]
	b.steps += 1
	if input then
		b.last = input
	else
		b.misses += 1
		input = b.last
			or SkaterInput.clean(Vector2.zero, Vector2.new(0, 0.5), 0, 0)
	end
	b.used = math.max(b.used, want)
	b.frames[want - KEEP] = nil
	return input :: Input
end

-- Server stats for the overlay (NetReport, once a second): misses, steps, and the fewest
-- frames ahead an input arrived (negative = after its frame). Resets the counters.
function InputNet.takeStats(userId: number): (number, number, number?)
	local b = buffers[userId]
	if not b then
		return 0, 0, nil
	end
	local misses, steps, slack = b.misses, b.steps, b.minSlack
	b.misses, b.steps, b.minSlack = 0, 0, math.huge
	return misses, steps, if slack == math.huge then nil else slack
end

---------------------------------------------------------------------------------------------
-- Setup (outside the simulation: events and remotes are not simulation-safe)

local started = false

function InputNet.start()
	if started then
		return
	end
	started = true
	if isServer then
		local remote = Instance.new("UnreliableRemoteEvent")
		remote.Name = "InputNet"
		remote.OnServerEvent:Connect(receive)
		remote.Parent = ReplicatedStorage

		-- F8 (client): switch this player's delivery. At most once a second.
		local lastSwitch: { [Player]: number } = {}
		local mode = Instance.new("RemoteEvent")
		mode.Name = "InputNetMode"
		mode.OnServerEvent:Connect(function(player: Player)
			local t = os.clock()
			if lastSwitch[player] and t - lastSwitch[player] < 1 then
				return
			end
			lastSwitch[player] = t
			for _, model in workspace.Skaters:GetChildren() do
				if model:GetAttribute("UserId") == player.UserId then
					local root = model:FindFirstChild("Root")
					if root then
						root:SetAttribute("OwnInput", root:GetAttribute("OwnInput") ~= true)
					end
				end
			end
		end)
		mode.Parent = ReplicatedStorage

		Players.PlayerRemoving:Connect(function(player)
			buffers[player.UserId] = nil
			lastSwitch[player] = nil
		end)
	else
		local remote = ReplicatedStorage:WaitForChild("InputNet") :: UnreliableRemoteEvent
		local sent = -1
		-- After each frame's simulation: send the newest frames if there's a new one.
		RunService.Heartbeat:Connect(function()
			if newestRecorded <= sent then
				return
			end
			sent = newestRecorded
			local inputs: { Input } = {}
			for f = newestRecorded, newestRecorded - SEND_FRAMES + 1, -1 do
				local input = history[f]
				if not input then
					break
				end
				table.insert(inputs, input)
			end
			remote:FireServer(pack(newestRecorded, inputs))
		end)
	end
end

return InputNet
