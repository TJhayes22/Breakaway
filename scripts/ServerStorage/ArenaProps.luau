--!strict
-- Builds what stands around the rink into Workspace.ArenaProps (docs/RINK_LOOK_PLAN.md stage 4c):
-- players' benches on the replay camera's side (-Z); penalty boxes, scorer's table and
-- bleachers on the far side (+Z); snack bar, exits and small extras. A development tool like
-- RinkBuilder: run it in edit mode, never in the game. Look only: nothing collides.
--   local cfg = require(game.ReplicatedStorage.Config:Clone())
--   print(require(game.ServerStorage.ArenaProps:Clone()).build(cfg))
-- Keep the replay camera's view clear: it sits at z = -52.5, y = 22, looking at the ice.

local ArenaProps = {}

local WALL_Z = 64 -- inside face of the side walls (ArenaBuilder)
local PLASTIC = Enum.Material.SmoothPlastic
local WOOD = Enum.Material.WoodPlanks
local WHITE = Color3.fromRGB(228, 228, 224)
local DARK = Color3.fromRGB(44, 47, 52)
local RUBBER = Color3.fromRGB(34, 36, 40)
local METAL = Color3.fromRGB(172, 178, 184)
local BENCH_WOOD = Color3.fromRGB(176, 132, 84)
local CARDBOARD = Color3.fromRGB(190, 160, 112)

-- Banners on the roof trusses: a made-up local team, then the Home and Away rivalry. x must be a
-- truss (every 16 studs, ArenaBuilder); z is clear of the lamps.
local BANNER_TOP = 27.2 -- just under the trusses
local RINK_NAME = "PUDDLE CREEK"
local TEAM_NAME, TEAM_ICON = "DAMP OTTERS", "🦦"
local TEAM_COLOR, TEAM_TRIM = Color3.fromRGB(24, 74, 78), Color3.fromRGB(240, 178, 62)
local TEAM_BANNERS = {
	{ x = -32, z = -17, title = "CHAMPIONS", year = "1987", note = "" },
	{ x = -32, z = 17, title = "CHAMPIONS", year = "1988", note = "" },
	{ x = 32, z = -17, title = "CHAMPIONS", year = "1996", note = "(THEIR BUS BROKE DOWN)" },
	{ x = 32, z = 17, title = "CHAMPIONS", year = "2009", note = "(ONLY TEAM THAT SIGNED UP)" },
}

local BACK_HEIGHT = 7 -- walls behind the benches and boxes
local BENCH_X0, BENCH_X1 = 3, 29 -- players' benches, out from center
local BOX_X0, BOX_X1 = 6.5, 21 -- penalty boxes, out from center
local DEPTH = 7 -- benches and boxes, back from the boards

function ArenaProps.build(Config: any): string
	local R = Config.Rink
	local c = R.Center
	local colors = Config.Match.TeamColors
	local old = workspace:FindFirstChild("ArenaProps")
	if old then
		old:Destroy()
	end
	local root = Instance.new("Model")
	root.Name = "ArenaProps"
	root.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	local count = 0

	local function at(x: number, y: number, z: number): CFrame
		return CFrame.new(c.X + x, R.IceY + y, c.Z + z)
	end
	local function part(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = material or PLASTIC
		p.Parent = root
		count += 1
		return p
	end
	-- An upright cylinder.
	local function can(name: string, radius: number, height: number, cf: CFrame, color: Color3): Part
		local p = part(name, Vector3.new(height, 2 * radius, 2 * radius), cf * CFrame.Angles(0, 0, math.pi / 2), color)
		p.Shape = Enum.PartType.Cylinder
		return p
	end
	-- A flat sign on a wall of the given side (1 = +Z, -1 = -Z), facing the ice.
	local function sign(name: string, side: number, w: number, h: number, x: number, y: number, z: number, back: Color3, text: string, color: Color3, font: Enum.Font): Part
		local p = part(name, Vector3.new(w, h, 0.1), at(x, y, side * z) * CFrame.Angles(0, if side < 0 then math.pi else 0, 0), back)
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.LightInfluence = 1
		gui.Parent = p
		local l = Instance.new("TextLabel")
		l.Name = "Text"
		l.AnchorPoint = Vector2.new(0.5, 0.5)
		l.Position = UDim2.fromScale(0.5, 0.5)
		l.Size = UDim2.fromScale(0.92, 0.8)
		l.BackgroundTransparency = 1
		l.TextScaled = true
		l.Font = font
		l.TextColor3 = color
		l.Text = text
		l.Parent = gui
		return p
	end

	local boards = R.HalfWidth + R.BoardThickness -- the boards' outside face
	local backZ = boards + DEPTH

	-- A closed door drawn on the ice side of the boards: dark seams, hinges and a latch.
	local function door(side: number, x: number, w: number)
		local z = side * (R.HalfWidth + 0.01)
		local bottom, top = 0.62, R.BoardHeight - 0.3
		local h = top - bottom
		local seam = Color3.fromRGB(70, 74, 80)
		for _, s in { -1, 1 } do
			part("DoorSeam", Vector3.new(0.09, h, 0.08), at(x + s * w / 2, bottom + h / 2, z), seam)
		end
		for _, dy in { 0.6, h - 0.6 } do
			part("DoorHinge", Vector3.new(0.5, 0.22, 0.12), at(x - w / 2 + 0.2, bottom + dy, z), METAL)
		end
		part("DoorLatch", Vector3.new(0.6, 0.18, 0.14), at(x + w / 2 - 0.35, bottom + h * 0.7, z), METAL)
	end

	-- Players' benches: Home starts on the -X half.
	for i, team in { "Home", "Away" } do
		local s = if i == 1 then -1 else 1
		local mid, len = s * (BENCH_X0 + BENCH_X1) / 2, BENCH_X1 - BENCH_X0
		local color = colors[team]
		part("BenchFloor", Vector3.new(len, 0.6, DEPTH), at(mid, 0.3, -(boards + DEPTH / 2)), RUBBER)
		part("BenchBack", Vector3.new(len, BACK_HEIGHT, 0.4), at(mid, BACK_HEIGHT / 2, -backZ), WHITE)
		-- A little taller than the wall it wraps: sharing its top would flicker.
		part("BenchBackStripe", Vector3.new(len - 0.04, 0.75, 0.5), at(mid, BACK_HEIGHT - 0.325, -backZ), color)
		sign("BenchSign", -1, 9, 1.5, mid, 5.3, backZ - 0.26, WHITE, string.upper(team), color, Enum.Font.GothamBlack)
		for _, x in { BENCH_X0, BENCH_X1 } do
			part("BenchEnd", Vector3.new(0.4, BACK_HEIGHT, DEPTH), at(s * x, BACK_HEIGHT / 2, -(boards + DEPTH / 2)), WHITE)
		end
		part("BenchSeat", Vector3.new(len - 5, 0.3, 1.5), at(mid - s * 2, 2.3, -(backZ - 1.8)), BENCH_WOOD, WOOD)
		for k = -2, 2 do
			part("BenchLeg", Vector3.new(0.3, 1.6, 1.2), at(mid - s * 2 + k * (len - 6) / 4, 1.4, -(backZ - 1.8)), DARK)
		end
		-- Water bottles on the boards, outside the glass.
		for k = 0, 5 do
			local x = mid - 5 + k * 1.1 + (if k > 3 then 2 else 0)
			can("Bottle", 0.16, 0.6, at(x, R.BoardHeight + 0.32, -(boards - 0.45)), Color3.fromRGB(236, 238, 240))
			can("BottleCap", 0.1, 0.2, at(x, R.BoardHeight + 0.7, -(boards - 0.45)), color)
		end
		-- Spare sticks leaning in the far corner.
		for k = 0, 3 do
			local lean = at(s * (BENCH_X1 - 1.1 - k * 0.7), 0.6, -(backZ - 1.9)) * CFrame.Angles(-math.rad(14), 0, 0)
			part("Stick", Vector3.new(0.14, 6, 0.22), lean * CFrame.new(0, 3, 0), BENCH_WOOD)
			part("StickTape", Vector3.new(0.18, 0.9, 0.26), lean * CFrame.new(0, 5.6, 0), if k % 2 == 0 then WHITE else RUBBER)
		end
		door(-1, s * 25, 2.8)
	end

	-- Penalty boxes with the scorer's table between them.
	part("BoxFloor", Vector3.new(2 * BOX_X1, 0.6, DEPTH), at(0, 0.3, boards + DEPTH / 2), RUBBER)
	part("BoxBack", Vector3.new(2 * BOX_X1, BACK_HEIGHT, 0.4), at(0, BACK_HEIGHT / 2, backZ), WHITE)
	for i, team in { "Home", "Away" } do
		local s = if i == 1 then -1 else 1
		local mid, len = s * (BOX_X0 + BOX_X1) / 2, BOX_X1 - BOX_X0
		part("BoxStripe", Vector3.new(len - 0.04, 0.75, 0.5), at(mid, BACK_HEIGHT - 0.325, backZ), colors[team])
		part("BoxSeat", Vector3.new(len - 4, 0.3, 1.5), at(mid, 2.3, boards + DEPTH - 1.8), BENCH_WOOD, WOOD)
		for _, k in { -1, 1 } do
			part("BenchLeg", Vector3.new(0.3, 1.6, 1.2), at(mid + k * (len - 6) / 2, 1.4, boards + DEPTH - 1.8), DARK)
		end
		sign("BoxSign", 1, 11, 1.5, mid, 5.3, backZ - 0.26, Color3.fromRGB(246, 232, 150), "THINK ABOUT WHAT YOU DID", Color3.fromRGB(30, 30, 34), Enum.Font.PermanentMarker)
		for _, x in { BOX_X0, BOX_X1 } do
			-- A solid wall as high as the boards, then a framed window fans can look through.
			local sill, zMid = R.BoardHeight, boards + DEPTH / 2
			part("BoxWall", Vector3.new(0.4, sill, DEPTH), at(s * x, sill / 2, zMid), WHITE)
			local g = part("BoxWindow", Vector3.new(0.15, BACK_HEIGHT - sill, DEPTH), at(s * x, (BACK_HEIGHT + sill) / 2, zMid), Color3.fromRGB(225, 238, 245))
			g.Transparency = 0.85
			for _, y in { sill, BACK_HEIGHT } do
				part("BoxFrame", Vector3.new(0.45, 0.25, DEPTH), at(s * x, y, zMid), DARK)
			end
			for _, dz in { 0.15, DEPTH / 2, DEPTH - 0.15 } do
				part("BoxFrame", Vector3.new(0.45, BACK_HEIGHT - sill, 0.25), at(s * x, (BACK_HEIGHT + sill) / 2, boards + dz), DARK)
			end
		end
		door(1, s * 19.8, 2.6)
	end
	part("BoxStripe", Vector3.new(2 * BOX_X0, 0.75, 0.5), at(0, BACK_HEIGHT - 0.325, backZ), DARK)
	sign("ScorerSign", 1, 9, 1.3, 0, 5.3, backZ - 0.26, WHITE, "OFFICIAL SCORER (BEST GUESS)", DARK, Enum.Font.GothamBlack)
	part("ScorerDesk", Vector3.new(11, 0.25, 2.2), at(0, 4, boards + 1.6), BENCH_WOOD, WOOD)
	part("ScorerDeskFront", Vector3.new(11, 3.3, 0.2), at(0, 2.2, boards + 2.5), DARK)
	part("ScorerConsole", Vector3.new(2.4, 0.5, 1.2), at(-2.6, 4.35, boards + 1.6) * CFrame.Angles(math.rad(12), 0, 0), DARK)
	can("MicBase", 0.35, 0.12, at(1, 4.18, boards + 1.5), DARK)
	can("MicStand", 0.05, 1, at(1, 4.7, boards + 1.5), METAL)
	can("MicHead", 0.16, 0.4, at(1, 5.3, boards + 1.5), DARK)
	-- The goal horn, pointing at the ice.
	part("HornBox", Vector3.new(0.9, 0.7, 0.9), at(3.6, 4.47, boards + 1.8), Color3.fromRGB(180, 40, 36))
	for k = 0, 2 do
		local horn = part("Horn", Vector3.new(1.1 - k * 0.3, 0.35 + k * 0.22, 0.35 + k * 0.22), at(3.6, 5.05, boards + 1.7 - k * 0.3) * CFrame.Angles(0, math.pi / 2, 0), METAL)
		horn.Shape = Enum.PartType.Cylinder
	end

	-- Bleachers: one stand of six rows. The front row is right at the glass, raised to see over
	-- the boards; behind the penalty boxes only the rows above their back wall continue.
	local ROWS, TREAD, RISE = 6, 2.6, 1.5
	local front = boards + 1
	local function footY(i: number): number
		return 2 + (i - 1) * RISE
	end
	local SECTIONS = { -- from x, to x, first row
		{ -62, -43.5, 1 },
		{ -40.5, -BOX_X1 - 0.3, 1 },
		{ -BOX_X1 - 0.3, BOX_X1 + 0.3, 4 },
		{ BOX_X1 + 0.3, 40.5, 1 },
		{ 43.5, 62, 1 },
	}
	for _, sec in SECTIONS do
		local x, SECTION = (sec[1] + sec[2]) / 2, sec[2] - sec[1]
		for i = sec[3], ROWS do
			local z = front + (i - 0.5) * TREAD
			part("BleacherStep", Vector3.new(SECTION, footY(i), TREAD), at(x, footY(i) / 2, z), Color3.fromRGB(92, 98, 106))
			part("BleacherSupport", Vector3.new(SECTION - 1, 1.3, 0.15), at(x, footY(i) + 0.65, z + 0.6), Color3.fromRGB(128, 135, 143))
			part("BleacherSeat", Vector3.new(SECTION, 0.2, 1), at(x, footY(i) + 1.4, z + 0.5), METAL)
		end
		local top = footY(ROWS)
		for _, y in { 3, 4.4 } do
			part("BleacherRail", Vector3.new(SECTION, 0.15, 0.15), at(x, top + y, front + ROWS * TREAD), METAL)
		end
		for j = -1, 1 do
			part("BleacherRailPost", Vector3.new(0.2, 4.4, 0.2), at(x + j * (SECTION / 2 - 0.1), top + 2.2, front + ROWS * TREAD), METAL)
		end
	end
	for _, x in { -42, 42 } do
		for i = 1, ROWS do
			local z = front + (i - 0.5) * TREAD
			part("AisleStep", Vector3.new(3, footY(i), TREAD), at(x, footY(i) / 2, z), Color3.fromRGB(110, 116, 124))
			part("AisleEdge", Vector3.new(3, 0.06, 0.2), at(x, footY(i) + 0.03, z - TREAD / 2 + 0.1), Color3.fromRGB(236, 196, 44))
		end
	end

	-- The bucket under the roof leak, on its own seat.
	local bucketY, bucketZ = footY(4) + 1.5, front + 3.5 * TREAD + 0.5
	can("Bucket", 0.6, 1.1, at(-28, bucketY + 0.55, bucketZ), Color3.fromRGB(60, 120, 190))
	can("BucketWater", 0.5, 0.05, at(-28, bucketY + 1.1, bucketZ), Color3.fromRGB(150, 190, 215))
	sign("BucketSign", 1, 2.6, 1.1, -25.6, bucketY + 0.55, bucketZ, CARDBOARD, "SEAT TAKEN", DARK, Enum.Font.PermanentMarker)

	-- Snack bar on the camera-side wall.
	local snack = 48
	part("SnackFrame", Vector3.new(17, 7, 0.5), at(snack, 6.5, -WALL_Z), DARK)
	part("SnackWindow", Vector3.new(16, 5.2, 0.6), at(snack, 6.2, -WALL_Z), Color3.fromRGB(255, 226, 170))
	part("SnackCounter", Vector3.new(17.5, 0.4, 2), at(snack, 3.6, -(WALL_Z - 1)), BENCH_WOOD, WOOD)
	sign("SnackSign", -1, 17, 2.2, snack, 11.2, WALL_Z - 0.3, Color3.fromRGB(180, 44, 36), "SNACK BAR", Color3.fromRGB(255, 236, 190), Enum.Font.LuckiestGuy)
	sign("SnackMenu", -1, 9, 4.2, snack + 2.8, 6.4, WALL_Z - 0.4, Color3.fromRGB(30, 34, 32), "NACHOS  $3\nWITH CHEESE  $4\nCOCOA  $2\nHOT COCOA  SOLD OUT", WHITE, Enum.Font.PermanentMarker)

	-- The rink's name above it, and wall decor on both sides.
	part("RinkSignFrame", Vector3.new(30, 8.6, 0.3), at(snack, 22.7, -(WALL_Z - 0.1)), TEAM_TRIM)
	part("RinkSignBack", Vector3.new(29.2, 7.8, 0.3), at(snack, 22.7, -(WALL_Z - 0.2)), TEAM_COLOR)
	sign("RinkSignName", -1, 29, 4.2, snack, 24.3, WALL_Z - 0.4, TEAM_COLOR, RINK_NAME, WHITE, Enum.Font.LuckiestGuy)
	sign("RinkSignLine", -1, 29, 1.9, snack, 21.4, WALL_Z - 0.4, TEAM_COLOR, "COMMUNITY ICE ARENA", TEAM_TRIM, Enum.Font.GothamBlack)
	sign("RinkSignJoke", -1, 29, 1.4, snack, 19.8, WALL_Z - 0.4, TEAM_COLOR, "MOSTLY FROZEN SINCE 1974", WHITE, Enum.Font.GothamBold)
	sign("RulesSign", -1, 8, 6, 62, 8.5, WALL_Z - 0.1, WHITE, "RINK RULES\n1. NO RUNNING\n2. NO LICKING THE GLASS\n3. SERIOUSLY, THE GLASS\n4. DO NOT MOVE BUCKET", DARK, Enum.Font.GothamBold)
	part("EmployeeFrame", Vector3.new(5.4, 4.6, 0.2), at(33, 11, -(WALL_Z - 0.1)), BENCH_WOOD, WOOD)
	part("EmployeePhoto", Vector3.new(4.8, 2.4, 0.1), at(33, 11.8, -(WALL_Z - 0.25)), Color3.fromRGB(196, 214, 226))
	can("EmployeeBucket", 0.6, 1.3, at(33, 11.5, -(WALL_Z - 0.3)), Color3.fromRGB(60, 120, 190))
	can("EmployeeBucketRim", 0.68, 0.16, at(33, 12.2, -(WALL_Z - 0.3)), WHITE)
	sign("EmployeeText", -1, 4.8, 1.6, 33, 9.8, WALL_Z - 0.25, WHITE, "EMPLOYEE OF THE MONTH\nTHE BUCKET", DARK, Enum.Font.GothamBold)
	-- Trophy case: one cup for each Otters title.
	part("TrophyCase", Vector3.new(6, 5, 0.4), at(70, 7.5, -(WALL_Z - 0.1)), BENCH_WOOD, WOOD)
	part("TrophyInside", Vector3.new(5.4, 4.4, 0.3), at(70, 7.5, -(WALL_Z - 0.2)), RUBBER)
	part("TrophyShelf", Vector3.new(6, 0.25, 1.4), at(70, 5.1, -(WALL_Z - 0.9)), BENCH_WOOD, WOOD)
	for k = 0, 3 do
		local x, h = 68.1 + k * 1.27, 1.7 - k * 0.3
		can("TrophyBase", 0.32, 0.4, at(x, 5.42, -(WALL_Z - 0.9)), DARK)
		can("TrophyStem", 0.1, h, at(x, 5.6 + h / 2, -(WALL_Z - 0.9)), TEAM_TRIM)
		can("TrophyCup", 0.38, 0.7, at(x, 5.9 + h, -(WALL_Z - 0.9)), TEAM_TRIM)
	end
	sign("TrophySign", -1, 5, 0.9, 70, 9.1, WALL_Z - 0.4, RUBBER, "OUR TROPHIES (ALL OF THEM)", TEAM_TRIM, Enum.Font.GothamBold)

	-- Lost and found, beside it.
	part("LostBox", Vector3.new(4, 2.6, 2.6), at(33, 1.3, -(WALL_Z - 2)), CARDBOARD)
	for k = 0, 3 do
		part("LostGlove", Vector3.new(0.8, 1, 0.5), at(31.8 + k * 0.8, 2.8, -(WALL_Z - 1.6 - (k % 2) * 0.7)) * CFrame.Angles(0.3, k, 0.35 - 0.2 * k), if k % 2 == 0 then RUBBER else Color3.fromRGB(120, 46, 44))
	end
	sign("LostSign", -1, 6.5, 2, 33, 6.4, WALL_Z - 0.1, WHITE, "LOST & FOUND\n(LEFT GLOVES ONLY)", DARK, Enum.Font.GothamBold)

	-- Exits near the corners.
	for _, side in { -1, 1 } do
		for _, x in { -78, 78 } do
			for _, dx in { -1.8, 1.8 } do
				part("ExitDoor", Vector3.new(3.5, 7.6, 0.3), at(x + dx, 3.8, side * WALL_Z), Color3.fromRGB(98, 106, 116))
				part("ExitBar", Vector3.new(2.6, 0.25, 0.3), at(x + dx, 3.6, side * (WALL_Z - 0.3)), METAL)
			end
			local exit = sign("ExitSign", side, 3.6, 1.3, x, 9, WALL_Z - 0.2, Color3.fromRGB(245, 245, 240), "EXIT", Color3.fromRGB(214, 30, 30), Enum.Font.GothamBlack)
			local gui = exit:FindFirstChildOfClass("SurfaceGui")
			if gui then
				gui.LightInfluence = 0
			end
		end
	end

	-- Banners, readable from both ends of the rink.
	local function banner(name: string, w: number, h: number, x: number, z: number, back: Color3, fill: (SurfaceGui, (string, Enum.Font, Color3, number, number, number, number) -> ()) -> ())
		local cf = at(x, BANNER_TOP - h / 2, z) * CFrame.Angles(0, math.pi / 2, 0)
		local cloth = part(name, Vector3.new(w, h, 0.08), cf, back, Enum.Material.SmoothPlastic)
		part("BannerPole", Vector3.new(w + 0.6, 0.2, 0.2), cf * CFrame.new(0, h / 2, 0), METAL)
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local gui = Instance.new("SurfaceGui")
			gui.Name = face.Name
			gui.Face = face
			gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			gui.PixelsPerStud = 40
			gui.LightInfluence = 1
			gui.Parent = cloth
			-- Text in a box given as shares of the banner: left, top, width, height.
			fill(gui, function(text, font, color, left, top, width, height)
				local l = Instance.new("TextLabel")
				l.BackgroundTransparency = 1
				l.Position = UDim2.fromScale(left, top)
				l.Size = UDim2.fromScale(width, height)
				l.TextScaled = true
				l.Font = font
				l.TextColor3 = color
				l.Text = text
				l.ZIndex = 2
				l.Parent = gui
			end)
		end
	end
	local function block(gui: SurfaceGui, color: Color3, left: number, top: number, width: number, height: number)
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.BackgroundColor3 = color
		f.Position = UDim2.fromScale(left, top)
		f.Size = UDim2.fromScale(width, height)
		f.Parent = gui
	end
	for _, b in TEAM_BANNERS do
		banner("TeamBanner", 8, 8.8, b.x, b.z, TEAM_COLOR, function(gui, text)
			block(gui, TEAM_TRIM, 0, 0.93, 1, 0.07)
			text(TEAM_NAME, Enum.Font.LuckiestGuy, WHITE, 0.06, 0.05, 0.88, 0.16)
			text(TEAM_ICON, Enum.Font.GothamBold, WHITE, 0.3, 0.2, 0.4, 0.24)
			text(b.title, Enum.Font.GothamBlack, TEAM_TRIM, 0.08, 0.45, 0.84, 0.13)
			text(b.year, Enum.Font.GothamBlack, WHITE, 0.08, 0.57, 0.84, 0.23)
			if b.note ~= "" then
				text(b.note, Enum.Font.GothamBold, TEAM_TRIM, 0.05, 0.81, 0.9, 0.09)
			end
		end)
	end
	banner("RivalryBanner", 18, 7, 0, 0, WHITE, function(gui, text)
		block(gui, DARK, 0, 0, 1, 0.24)
		block(gui, colors.Home, 0, 0.24, 0.5, 0.76)
		block(gui, colors.Away, 0.5, 0.24, 0.5, 0.76)
		text("THE GREAT RIVALRY  -  SINCE 1974", Enum.Font.GothamBlack, WHITE, 0.04, 0.05, 0.92, 0.14)
		text("HOME", Enum.Font.LuckiestGuy, WHITE, 0.04, 0.3, 0.42, 0.36)
		text("AWAY", Enum.Font.LuckiestGuy, WHITE, 0.54, 0.3, 0.42, 0.36)
		text("NEVER LOST ON THE ROAD", Enum.Font.GothamBold, WHITE, 0.03, 0.72, 0.44, 0.15)
		text("NEVER WON AT HOME", Enum.Font.GothamBold, WHITE, 0.53, 0.72, 0.44, 0.15)
	end)

	root.Parent = workspace
	return string.format("ArenaProps: %d parts", count)
end

return ArenaProps
