--!strict
-- Regions: where servers are, for the server list (docs/LOBBY_PLAN.md §15). Roblox names a
-- server's region by the nearest airport (IAD, LHR...) and can add new ones at any time, so an
-- unknown code is shown as it is, with no ping estimate.

local RunService = game:GetService("RunService")

local Regions = {}

local BASE_KM_PER_MS = 77 -- round trip ms by distance: light in cable, plus the usual detours

type Place = { area: string, lat: number, lon: number }
local places: { [string]: Place } = {}
local function add(area: string, list: { [string]: { number } })
	for code, at in list do
		places[code] = { area = area, lat = at[1], lon = at[2] }
	end
end
add("NA", {
	IAD = { 39, -77 }, DCA = { 39, -77 }, EWR = { 41, -74 }, JFK = { 41, -74 }, LGA = { 41, -74 }, BOS = { 42, -71 },
	ATL = { 34, -84 }, MIA = { 26, -80 }, CMH = { 40, -83 }, ORD = { 42, -88 }, DFW = { 33, -97 }, IAH = { 30, -95 },
	DEN = { 40, -105 }, PHX = { 33, -112 }, SLC = { 41, -112 }, LAS = { 36, -115 }, LAX = { 34, -118 }, SJC = { 37, -122 },
	SFO = { 38, -122 }, PDX = { 46, -123 }, SEA = { 47, -122 }, YYZ = { 44, -80 }, YUL = { 45, -74 }, YVR = { 49, -123 },
	MEX = { 19, -99 }, QRO = { 21, -100 },
})
add("SA", {
	GRU = { -23, -46 }, GIG = { -23, -43 }, FOR = { -4, -39 }, EZE = { -35, -59 }, SCL = { -33, -71 }, LIM = { -12, -77 }, BOG = { 5, -74 },
})
add("EU", {
	LHR = { 51, 0 }, LGW = { 51, 0 }, MAN = { 53, -2 }, DUB = { 53, -6 }, CDG = { 49, 3 }, AMS = { 52, 5 }, BRU = { 51, 4 }, FRA = { 50, 9 },
	MUC = { 48, 12 }, BER = { 52, 13 }, ZRH = { 47, 9 }, MXP = { 46, 9 }, FCO = { 42, 12 }, MAD = { 40, -4 }, LIS = { 39, -9 },
	WAW = { 52, 21 }, VIE = { 48, 17 }, ARN = { 60, 18 }, CPH = { 56, 13 }, HEL = { 60, 25 }, IST = { 41, 29 },
})
add("ASIA", {
	NRT = { 36, 140 }, HND = { 36, 140 }, KIX = { 34, 135 }, ICN = { 37, 126 }, TPE = { 25, 121 }, HKG = { 22, 114 }, MNL = { 15, 121 },
	SIN = { 1, 104 }, KUL = { 3, 102 }, BKK = { 14, 101 }, CGK = { -6, 107 }, BOM = { 19, 73 }, DEL = { 29, 77 }, MAA = { 13, 80 },
	HYD = { 17, 78 },
})
add("OCE", { SYD = { -34, 151 }, MEL = { -38, 145 }, PER = { -32, 116 }, AKL = { -37, 175 } })
add("ME", { DXB = { 25, 55 }, BAH = { 26, 51 }, DOH = { 25, 52 }, RUH = { 25, 47 }, TLV = { 32, 35 } })
add("AF", { JNB = { -26, 28 }, CPT = { -34, 19 }, LOS = { 7, 3 }, NBO = { -1, 37 }, CAI = { 30, 31 } })

-- This server's region code, "" if unknown. In Studio there is none; the workspace attribute
-- DevServerRegion stands in for it.
function Regions.here(): string
	local dev = if RunService:IsStudio() then workspace:GetAttribute("DevServerRegion") else nil
	return if typeof(dev) == "string" then dev else (game :: any).ServerRegion
end

-- NA, SA, EU, ASIA, OCE, ME or AF; the code itself if we don't know it.
function Regions.area(code: string): string
	local at = places[code]
	return if at then at.area else code
end

-- Roughly how many ms longer the round trip gets going from one region to another; nil if we
-- don't know where they are.
function Regions.extraPing(a: string, b: string): number?
	if a ~= "" and a == b then
		return 0
	end
	local p, q = places[a], places[b]
	if not p or not q then
		return nil
	end
	local la, lb = math.rad(p.lat), math.rad(q.lat)
	local cos = math.sin(la) * math.sin(lb) + math.cos(la) * math.cos(lb) * math.cos(math.rad(p.lon - q.lon))
	return 6371 * math.acos(math.clamp(cos, -1, 1)) / BASE_KM_PER_MS
end

return Regions
