--!strict
-- Builds the lobby into Workspace.Lobby (docs/LOBBY_PLAN.md): a room upstairs behind the
-- benches' wall (-Z), with one long window onto the rink. Also cuts the window's opening in the
-- arena's wall, so run it again after ArenaBuilder.build. A development tool: run it in edit
-- mode, never in the game.
--   print(require(game.ServerStorage.LobbyBuilder:Clone()).build())
-- Stage 1: a plain room. The look gets its own stage.

local LobbyBuilder = {}

local WALL_Z = -64 -- the arena wall's inside face (ArenaBuilder); it's 1 thick
local ROOM_Z0, ROOM_Z1 = -65, -95 -- the room, front to back
local ROOM_X = 36 -- half its width
local FLOOR_Y, CEILING_Y = 9, 25
local WINDOW_X = 29 -- half the window's width
local WINDOW_Y0, WINDOW_Y1 = 10.4, 23.7
local ZONE_Z, ZONE_SIZE = -74, 16 -- the join spot on the floor: its middle, and how wide

local WALL_COLOR = Color3.fromRGB(226, 221, 208)
local LOW_COLOR = Color3.fromRGB(112, 128, 146)
local FLOOR_COLOR = Color3.fromRGB(58, 72, 98)
local METAL_COLOR = Color3.fromRGB(40, 44, 52)
local WOOD_COLOR = Color3.fromRGB(150, 108, 70)
local ZONE_TEXT_TURN = 270 -- so it reads from the back of the room
local ZONE_COLOR = Color3.fromRGB(70, 160, 255)
local PLASTIC = Enum.Material.SmoothPlastic

local function part(name: string, parent: Instance, x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = Vector3.new(math.abs(x1 - x0), math.abs(y1 - y0), math.abs(z1 - z0))
	p.Position = Vector3.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
	p.Color = color
	p.Material = material or PLASTIC
	p.Parent = parent
	return p
end

-- Replaces the arena wall (and its stripes) by the pieces around the window.
local function openWall(): number
	local arena = workspace:FindFirstChild("Arena")
	if not arena then
		return 0
	end
	local cut = 0
	for _, p in arena:GetChildren() do
		if p:IsA("Part") and (p.Name == "Wall" or p.Name == "Stripe" or p.Name == "StripeThin") and p.Position.Z < WALL_Z and p.Size.X > 200 then
			local lo, hi = p.Position - p.Size / 2, p.Position + p.Size / 2
			local function piece(x0: number, x1: number, y0: number, y1: number)
				if x1 - x0 > 0.01 and y1 - y0 > 0.01 then
					local c = p:Clone()
					c.Size = Vector3.new(x1 - x0, y1 - y0, p.Size.Z)
					c.Position = Vector3.new((x0 + x1) / 2, (y0 + y1) / 2, p.Position.Z)
					c.Parent = arena
				end
			end
			local y0, y1 = math.max(lo.Y, WINDOW_Y0), math.min(hi.Y, WINDOW_Y1)
			piece(lo.X, hi.X, lo.Y, y0)
			piece(lo.X, hi.X, y1, hi.Y)
			piece(lo.X, -WINDOW_X, y0, y1)
			piece(WINDOW_X, hi.X, y0, y1)
			p:Destroy()
			cut += 1
		end
	end
	return cut
end

function LobbyBuilder.build(): string
	local old = workspace:FindFirstChild("Lobby")
	if old then
		old:Destroy()
	end
	local cut = openWall()
	local lobby = Instance.new("Model")
	lobby.Name = "Lobby"
	lobby.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	local X = ROOM_X

	part("Floor", lobby, -X - 1, X + 1, FLOOR_Y - 1, FLOOR_Y, ROOM_Z0, ROOM_Z1 - 1, FLOOR_COLOR, Enum.Material.Fabric)
	part("Ceiling", lobby, -X - 1, X + 1, CEILING_Y, CEILING_Y + 1, ROOM_Z0, ROOM_Z1 - 1, WALL_COLOR)
	local function wall(x0: number, x1: number, z0: number, z1: number)
		part("RoomWall", lobby, x0, x1, FLOOR_Y, CEILING_Y, z0, z1, WALL_COLOR)
	end
	wall(-X - 1, X + 1, ROOM_Z1 - 1, ROOM_Z1)
	wall(-X - 1, -X, ROOM_Z0, ROOM_Z1)
	wall(X, X + 1, ROOM_Z0, ROOM_Z1)
	-- Painted lower part, like the rink's walls.
	part("RoomLow", lobby, -X, X, FLOOR_Y, FLOOR_Y + 4, ROOM_Z1, ROOM_Z1 + 0.1, LOW_COLOR)
	part("RoomLow", lobby, -X, -X + 0.1, FLOOR_Y, FLOOR_Y + 4, ROOM_Z0, ROOM_Z1, LOW_COLOR)
	part("RoomLow", lobby, X - 0.1, X, FLOOR_Y, FLOOR_Y + 4, ROOM_Z0, ROOM_Z1, LOW_COLOR)

	-- Around the window, over the back of the arena's wall.
	local z0, z1, low = ROOM_Z0, ROOM_Z0 - 0.2, FLOOR_Y + 4
	part("FrontLow", lobby, -WINDOW_X, WINDOW_X, FLOOR_Y, WINDOW_Y0, z0, z1, LOW_COLOR)
	part("FrontTop", lobby, -WINDOW_X, WINDOW_X, WINDOW_Y1, CEILING_Y, z0, z1, WALL_COLOR)
	for _, side in { -1, 1 } do
		local x0, x1 = math.min(side * WINDOW_X, side * X), math.max(side * WINDOW_X, side * X)
		part("FrontLow", lobby, x0, x1, FLOOR_Y, low, z0, z1, LOW_COLOR)
		part("FrontSide", lobby, x0, x1, low, CEILING_Y, z0, z1, WALL_COLOR)
	end

	-- The window. Plain see-through plastic: Glass would hide see-through things behind it, such
	-- as the top of the ice.
	-- No two pieces may share a surface, or their colors flicker: each layer ends at its own depth.
	local W, Y0, Y1 = WINDOW_X, WINDOW_Y0, WINDOW_Y1
	local WOOD = Enum.Material.Wood
	local glass = part("Window", lobby, -W, W, Y0, Y1, WALL_Z - 0.5, WALL_Z - 0.6, Color3.fromRGB(205, 228, 240))
	glass.Transparency = 0.95
	-- Faint slanted streaks of light on both sides, so it reads as glass.
	for face, strength in { [Enum.NormalId.Front] = 0.05, [Enum.NormalId.Back] = 0.12 } do
		local shine = Instance.new("SurfaceGui")
		shine.Name = "Shine"
		shine.Face = face
		shine.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		shine.PixelsPerStud = 10
		shine.LightInfluence = 0
		local sheet = Instance.new("Frame")
		sheet.Size = UDim2.fromScale(1, 1)
		sheet.BorderSizePixel = 0
		sheet.BackgroundColor3 = Color3.new(1, 1, 1)
		sheet.Parent = shine
		local g = Instance.new("UIGradient")
		g.Rotation = 25
		local keys = {}
		for _, k in { { 0, 0 }, { 0.12, 0 }, { 0.17, 1 }, { 0.24, 1 }, { 0.25, 0 }, { 0.27, 0 }, { 0.28, 0.7 }, { 0.3, 0 }, { 0.6, 0 }, { 0.66, 0.9 }, { 0.75, 0.9 }, { 0.76, 0 }, { 1, 0 } } do
			table.insert(keys, NumberSequenceKeypoint.new(k[1], 1 - k[2] * strength))
		end
		g.Transparency = NumberSequence.new(keys)
		g.Parent = sheet
		shine.Parent = glass
	end
	-- Dark metal: a lining in the opening, two slim posts (the middle pane stays clear), and a
	-- flat frame on the rink side.
	local function metal(name: string, x0: number, x1: number, y0: number, y1: number, front: number, back: number)
		part(name, lobby, x0, x1, y0, y1, WALL_Z + front, WALL_Z - back, METAL_COLOR, Enum.Material.Metal)
	end
	metal("Lining", -W, W, Y1 - 0.3, Y1, 0.3, 1.25)
	metal("Lining", -W, W, Y0, Y0 + 0.3, 0.3, 1.25)
	for _, side in { -1, 1 } do
		metal("Lining", side * W, side * (W - 0.3), Y0 + 0.3, Y1 - 0.3, 0.3, 1.25)
		metal("RinkFrame", side * W, side * (W + 0.6), Y0 - 0.5, Y1 + 0.6, 0.4, 0.02)
		metal("WindowPost", side * W / 3 - 0.14, side * W / 3 + 0.14, Y0 + 0.3, Y1 - 0.3, -0.2, 0.9)
	end
	metal("RinkFrame", -W, W, Y1, Y1 + 0.6, 0.4, 0.02)
	metal("RinkFrame", -W, W, Y0 - 0.5, Y0, 0.4, 0.02)
	-- Wood trim on the room side, with a ledge along the bottom.
	local function trim(name: string, x0: number, x1: number, y0: number, y1: number, depth: number)
		part(name, lobby, x0, x1, y0, y1, WALL_Z - 1.1, WALL_Z - 1.2 - depth, WOOD_COLOR, WOOD)
	end
	trim("TrimTop", -W - 0.9, W + 0.9, Y1, Y1 + 0.9, 0.35)
	for _, side in { -1, 1 } do
		trim("TrimSide", side * W, side * (W + 0.9), Y0, Y1, 0.3)
	end
	trim("Ledge", -W - 1.2, W + 1.2, Y0 - 0.4, Y0, 1)
	-- The arena's walls don't collide: this keeps people in.
	part("FrontStop", lobby, -X, X, FLOOR_Y, CEILING_Y, ROOM_Z0, ROOM_Z0 + 0.4, WALL_COLOR).Transparency = 1

	-- The spot on the floor, in front of the middle of the window: stepping in it opens the spot
	-- picker (LobbyController measures the circle from this part, and makes it pulse). Drawn like
	-- a faceoff circle.
	local half = ZONE_SIZE / 2
	local zone = part("JoinZone", lobby, -half, half, FLOOR_Y, FLOOR_Y + 0.05, ZONE_Z - half, ZONE_Z + half, ZONE_COLOR)
	zone.Transparency = 1
	zone.CanCollide = false
	zone.CanQuery = false
	zone.CanTouch = false
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Marking"
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.LightInfluence = 0
	gui.Brightness = 1.5
	local function ring(name: string, size: number, stroke: number, fill: number): Frame
		local f = Instance.new("Frame")
		f.Name = name
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(0.5, 0.5)
		f.Size = UDim2.new(size, -2 * stroke, size, -2 * stroke)
		f.BackgroundColor3 = ZONE_COLOR
		f.BackgroundTransparency = fill
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = f
		local line = Instance.new("UIStroke")
		line.Color = ZONE_COLOR
		line.Thickness = stroke
		line.Parent = f
		f.Parent = gui
		return f
	end
	ring("Fill", 1, 14, 0.7)
	ring("Inner", 0.86, 4, 1)
	local text = Instance.new("TextLabel")
	text.Name = "Text"
	text.Rotation = ZONE_TEXT_TURN
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBlack
	text.TextSize = 120
	text.TextColor3 = Color3.new(1, 1, 1)
	text.Text = "JUMP IN"
	text.ZIndex = 3
	text.Parent = gui
	gui.Parent = zone
	local lamp = Instance.new("PointLight")
	lamp.Color = ZONE_COLOR
	lamp.Range = 10
	lamp.Brightness = 1
	lamp.Shadows = false
	lamp.Parent = zone

	-- Six spawn spots at the back, facing the window.
	for i = 1, 6 do
		local spawn = Instance.new("SpawnLocation")
		spawn.Name = "LobbySpawn"
		spawn.Anchored = true
		spawn.CanCollide = false
		spawn.CanQuery = false
		spawn.Transparency = 1
		spawn.Duration = 0
		spawn.Neutral = true
		spawn.Size = Vector3.new(4, 0.2, 4)
		spawn.CFrame = CFrame.new((i - 3.5) * 6, FLOOR_Y - 0.1, ROOM_Z1 + 9) * CFrame.Angles(0, math.pi, 0)
		spawn.Parent = lobby
	end
	lobby.Parent = workspace
	return string.format("Lobby: %d parts, %d wall pieces cut", #lobby:GetChildren(), cut)
end

return LobbyBuilder
