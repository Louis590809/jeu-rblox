--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

type GameMode = GameConfig.GameMode

local ArenaBuilder = {}

export type ArenaData = {
	MapModel: Folder,
	SpawnsFolder: Folder,
	PatrolPoints: { Vector3 },
}

local ARENA_HALF_SIZE = 72
local HOOD_HALF_SIZE = 170

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = if canCollide ~= nil then canCollide else true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Color = color
	part.Material = material
	part.Parent = parent
	return part
end

local function makeContainer(
	parent: Instance,
	name: string,
	center: Vector3,
	size: Vector3,
	yawDeg: number,
	color: Color3
): ()
	local cf = CFrame.new(center) * CFrame.Angles(0, math.rad(yawDeg), 0)
	local body = makePart(parent, name, size, cf, color, Enum.Material.CorrodedMetal)
	makePart(
		body,
		name .. "_Trim",
		Vector3.new(size.X + 0.2, 0.4, size.Z + 0.2),
		cf * CFrame.new(0, size.Y * 0.5 - 0.2, 0),
		Color3.fromRGB(36, 40, 46),
		Enum.Material.Metal
	)
end

local function addSpawnPoint(
	spawnsFolder: Folder,
	name: string,
	position: Vector3,
	teamTag: string
): Part
	local marker = Instance.new("Part")
	marker.Name = name
	marker.Size = Vector3.new(4, 1, 4)
	marker.Position = position
	marker.Anchored = true
	marker.CanCollide = false
	marker.CanQuery = false
	marker.CanTouch = false
	marker.Transparency = 1
	marker:SetAttribute("SpawnTeam", teamTag)
	marker.Parent = spawnsFolder
	return marker
end

-- ============================================================
-- 1. ARÈNE TACTIQUE CLASSIQUE (TDM / FFA — 144x144)
-- ============================================================
local function buildTacticalArena(geometryFolder: Folder, spawnsFolder: Folder): { Vector3 }
	local floorSize = ARENA_HALF_SIZE * 2
	makePart(
		geometryFolder,
		"ArenaFloor",
		Vector3.new(floorSize, 2, floorSize),
		CFrame.new(0, -1, 0),
		Color3.fromRGB(78, 82, 88),
		Enum.Material.Concrete
	)

	makePart(
		geometryFolder,
		"CenterLaneMark",
		Vector3.new(26, 0.08, 26),
		CFrame.new(0, 0.04, 0),
		Color3.fromRGB(96, 100, 108),
		Enum.Material.Asphalt
	)

	local wallHeight = 18
	local wallThick = 4
	local span = floorSize + wallThick * 2
	local wallColor = Color3.fromRGB(58, 62, 70)

	makePart(
		geometryFolder,
		"Wall_North",
		Vector3.new(span, wallHeight, wallThick),
		CFrame.new(0, wallHeight * 0.5, -ARENA_HALF_SIZE - wallThick * 0.5),
		wallColor,
		Enum.Material.Concrete
	)
	makePart(
		geometryFolder,
		"Wall_South",
		Vector3.new(span, wallHeight, wallThick),
		CFrame.new(0, wallHeight * 0.5, ARENA_HALF_SIZE + wallThick * 0.5),
		wallColor,
		Enum.Material.Concrete
	)
	makePart(
		geometryFolder,
		"Wall_West",
		Vector3.new(wallThick, wallHeight, floorSize),
		CFrame.new(-ARENA_HALF_SIZE - wallThick * 0.5, wallHeight * 0.5, 0),
		wallColor,
		Enum.Material.Concrete
	)
	makePart(
		geometryFolder,
		"Wall_East",
		Vector3.new(wallThick, wallHeight, floorSize),
		CFrame.new(ARENA_HALF_SIZE + wallThick * 0.5, wallHeight * 0.5, 0),
		wallColor,
		Enum.Material.Concrete
	)

	makeContainer(geometryFolder, "Container_NW", Vector3.new(-28, 4.5, -24), Vector3.new(10, 9, 22), 12, Color3.fromRGB(54, 92, 134))
	makeContainer(geometryFolder, "Container_NE", Vector3.new(28, 4.5, -24), Vector3.new(10, 9, 22), -12, Color3.fromRGB(142, 62, 54))
	makeContainer(geometryFolder, "Container_SW", Vector3.new(-28, 4.5, 24), Vector3.new(10, 9, 22), -12, Color3.fromRGB(132, 114, 78))
	makeContainer(geometryFolder, "Container_SE", Vector3.new(28, 4.5, 24), Vector3.new(10, 9, 22), 12, Color3.fromRGB(72, 98, 72))

	local coverColor = Color3.fromRGB(115, 118, 124)
	makePart(geometryFolder, "CenterBunker_N", Vector3.new(12, 3.4, 2.5), CFrame.new(0, 1.7, -11), coverColor, Enum.Material.Concrete)
	makePart(geometryFolder, "CenterBunker_S", Vector3.new(12, 3.4, 2.5), CFrame.new(0, 1.7, 11), coverColor, Enum.Material.Concrete)
	makePart(geometryFolder, "CenterPillar_W", Vector3.new(3.5, 7, 3.5), CFrame.new(-10, 3.5, 0), Color3.fromRGB(92, 96, 102), Enum.Material.Concrete)
	makePart(geometryFolder, "CenterPillar_E", Vector3.new(3.5, 7, 3.5), CFrame.new(10, 3.5, 0), Color3.fromRGB(92, 96, 102), Enum.Material.Concrete)

	local crateColor = Color3.fromRGB(142, 108, 66)
	local cratePositions = {
		Vector3.new(-14, 2, -38),
		Vector3.new(14, 2, -38),
		Vector3.new(-14, 2, 38),
		Vector3.new(14, 2, 38),
		Vector3.new(-44, 2, -12),
		Vector3.new(-44, 2, 12),
		Vector3.new(44, 2, -12),
		Vector3.new(44, 2, 12),
	}
	for idx, pos in cratePositions do
		makePart(
			geometryFolder,
			"Crate_" .. tostring(idx),
			Vector3.new(4.5, 4, 4.5),
			CFrame.new(pos) * CFrame.Angles(0, math.rad((idx * 23) % 45), 0),
			crateColor,
			Enum.Material.WoodPlanks
		)
	end

	local platColor = Color3.fromRGB(88, 92, 98)
	for _, sideSign in { -1, 1 } do
		local sideX = sideSign * 54
		local suffix = if sideSign < 0 then "West" else "East"
		makePart(geometryFolder, "Platform_" .. suffix, Vector3.new(14, 5, 22), CFrame.new(sideX, 2.5, 0), platColor, Enum.Material.Metal)
		makePart(
			geometryFolder,
			"PlatformCover_" .. suffix,
			Vector3.new(1.5, 3.2, 14),
			CFrame.new(sideX - sideSign * 6, 6.6, 0),
			Color3.fromRGB(65, 70, 78),
			Enum.Material.Metal
		)
		local rampAngle = math.atan2(5, 14)
		makePart(
			geometryFolder,
			"Ramp_N_" .. suffix,
			Vector3.new(8, 0.8, 15.2),
			CFrame.new(sideX, 2.2, -18) * CFrame.Angles(-rampAngle, 0, 0),
			platColor,
			Enum.Material.DiamondPlate
		)
		makePart(
			geometryFolder,
			"Ramp_S_" .. suffix,
			Vector3.new(8, 0.8, 15.2),
			CFrame.new(sideX, 2.2, 18) * CFrame.Angles(rampAngle, 0, 0),
			platColor,
			Enum.Material.DiamondPlate
		)
	end

	makePart(geometryFolder, "SpawnShield_N1", Vector3.new(14, 5.5, 2.5), CFrame.new(-22, 2.75, -52), wallColor, Enum.Material.Concrete)
	makePart(geometryFolder, "SpawnShield_N2", Vector3.new(14, 5.5, 2.5), CFrame.new(22, 2.75, -52), wallColor, Enum.Material.Concrete)
	makePart(geometryFolder, "SpawnShield_S1", Vector3.new(14, 5.5, 2.5), CFrame.new(-22, 2.75, 52), wallColor, Enum.Material.Concrete)
	makePart(geometryFolder, "SpawnShield_S2", Vector3.new(14, 5.5, 2.5), CFrame.new(22, 2.75, 52), wallColor, Enum.Material.Concrete)

	addSpawnPoint(spawnsFolder, "Spawn_TF_1", Vector3.new(-42, 3.2, -58), "TaskForce")
	addSpawnPoint(spawnsFolder, "Spawn_TF_2", Vector3.new(-14, 3.2, -60), "TaskForce")
	addSpawnPoint(spawnsFolder, "Spawn_TF_3", Vector3.new(14, 3.2, -60), "TaskForce")
	addSpawnPoint(spawnsFolder, "Spawn_TF_4", Vector3.new(42, 3.2, -58), "TaskForce")

	addSpawnPoint(spawnsFolder, "Spawn_OP_1", Vector3.new(-42, 3.2, 58), "OpFor")
	addSpawnPoint(spawnsFolder, "Spawn_OP_2", Vector3.new(-14, 3.2, 60), "OpFor")
	addSpawnPoint(spawnsFolder, "Spawn_OP_3", Vector3.new(14, 3.2, 60), "OpFor")
	addSpawnPoint(spawnsFolder, "Spawn_OP_4", Vector3.new(42, 3.2, 58), "OpFor")

	addSpawnPoint(spawnsFolder, "Spawn_Mid_W1", Vector3.new(-58, 3.2, -32), "Neutral")
	addSpawnPoint(spawnsFolder, "Spawn_Mid_W2", Vector3.new(-58, 3.2, 32), "Neutral")
	addSpawnPoint(spawnsFolder, "Spawn_Mid_E1", Vector3.new(58, 3.2, -32), "Neutral")
	addSpawnPoint(spawnsFolder, "Spawn_Mid_E2", Vector3.new(58, 3.2, 32), "Neutral")

	return {
		Vector3.new(0, 3, 0),
		Vector3.new(-28, 3, 0),
		Vector3.new(28, 3, 0),
		Vector3.new(0, 3, -30),
		Vector3.new(0, 3, 30),
		Vector3.new(-36, 3, -36),
		Vector3.new(36, 3, -36),
		Vector3.new(-36, 3, 36),
		Vector3.new(36, 3, 36),
		Vector3.new(-52, 8, 0),
		Vector3.new(52, 8, 0),
	}
end

-- ============================================================
-- 2. GRANDE MAP CITÉ / HOOD POUR LE MODE ZOMBIE ("LA CITÉ FLOKO" — 340x340)
-- ============================================================
local function addSignLabel(parentPart: Part, face: Enum.NormalId, text: string, bgColor: Color3, textColor: Color3): ()
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 28
	sg.LightInfluence = 0.2
	sg.Parent = parentPart

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = bgColor
	bg.BorderSizePixel = 0
	bg.Parent = sg

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.Oswald
	lbl.TextScaled = true
	lbl.TextColor3 = textColor
	lbl.Text = text
	lbl.Parent = bg
end

local function makeHlmTower(
	parent: Instance,
	name: string,
	centerXZ: Vector3,
	size: Vector3,
	wallColor: Color3,
	accentColor: Color3
): ()
	local h = size.Y
	local body = makePart(
		parent,
		name,
		size,
		CFrame.new(centerXZ.X, h * 0.5, centerXZ.Z),
		wallColor,
		Enum.Material.Concrete
	)
	-- Corniche de toit sombre + caisson technique sur le toit
	makePart(
		body,
		name .. "_RoofTrim",
		Vector3.new(size.X + 0.8, 1.2, size.Z + 0.8),
		CFrame.new(centerXZ.X, h - 0.6, centerXZ.Z),
		Color3.fromRGB(36, 38, 44),
		Enum.Material.Concrete
	)
	makePart(
		body,
		name .. "_Penthouse",
		Vector3.new(math.max(6, size.X * 0.38), 5.0, math.max(6, size.Z * 0.38)),
		CFrame.new(centerXZ.X, h + 2.5, centerXZ.Z),
		Color3.fromRGB(64, 68, 74),
		Enum.Material.Concrete
	)

	-- Bandeau architectural HLM en hauteur (au-dessus du rez-de-chaussée, sans gêner les WallBuys)
	local floors = math.max(1, math.floor((h - 12) / 11))
	for f = 1, floors do
		local floorY = 12 + (f - 1) * 11
		-- Bandeau couleur cité
		makePart(
			body,
			string.format("%s_Band_%d", name, f),
			Vector3.new(size.X + 0.3, 1.3, size.Z + 0.3),
			CFrame.new(centerXZ.X, floorY, centerXZ.Z),
			accentColor,
			Enum.Material.SmoothPlastic,
			false
		)
		-- Baies vitrées sombres d'appartement (Nord/Sud et Est/Ouest)
		makePart(
			body,
			string.format("%s_WinNS_%d", name, f),
			Vector3.new(size.X * 0.72, 4.4, size.Z + 0.25),
			CFrame.new(centerXZ.X, floorY + 4.2, centerXZ.Z),
			Color3.fromRGB(28, 36, 48),
			Enum.Material.Glass,
			false
		)
		makePart(
			body,
			string.format("%s_WinEW_%d", name, f),
			Vector3.new(size.X + 0.25, 4.4, size.Z * 0.72),
			CFrame.new(centerXZ.X, floorY + 4.2, centerXZ.Z),
			Color3.fromRGB(28, 36, 48),
			Enum.Material.Glass,
			false
		)
	end
end

local function makeStreetLamp(parent: Instance, name: string, posXZ: Vector3, yawDeg: number): ()
	local baseCF = CFrame.new(posXZ.X, 0, posXZ.Z) * CFrame.Angles(0, math.rad(yawDeg), 0)
	local pole = makePart(
		parent,
		name,
		Vector3.new(0.6, 14, 0.6),
		baseCF * CFrame.new(0, 7, 0),
		Color3.fromRGB(38, 40, 44),
		Enum.Material.Metal
	)
	makePart(
		pole,
		"Arm",
		Vector3.new(0.45, 0.45, 3.6),
		baseCF * CFrame.new(0, 13.8, -1.6),
		Color3.fromRGB(46, 48, 54),
		Enum.Material.Metal,
		false
	)
	local bulb = makePart(
		pole,
		"Lamp",
		Vector3.new(1.0, 0.35, 1.4),
		baseCF * CFrame.new(0, 13.45, -3.0),
		Color3.fromRGB(255, 206, 128),
		Enum.Material.Neon,
		false
	)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 192, 108)
	light.Brightness = 1.15
	light.Range = 46
	light.Shadows = false
	light.Parent = bulb
end

local function makeParkedCar(parent: Instance, name: string, posXZ: Vector3, yawDeg: number, bodyColor: Color3): ()
	local cf = CFrame.new(posXZ.X, 0, posXZ.Z) * CFrame.Angles(0, math.rad(yawDeg), 0)
	local chassis = makePart(
		parent,
		name,
		Vector3.new(6.8, 2.3, 13.4),
		cf * CFrame.new(0, 1.85, 0),
		bodyColor,
		Enum.Material.Metal
	)
	makePart(
		chassis,
		"Cabin",
		Vector3.new(6.0, 2.0, 6.8),
		cf * CFrame.new(0, 3.8, 0.4),
		bodyColor,
		Enum.Material.Metal
	)
	makePart(
		chassis,
		"Windshield",
		Vector3.new(5.6, 1.6, 7.1),
		cf * CFrame.new(0, 3.75, 0.4),
		Color3.fromRGB(22, 28, 36),
		Enum.Material.Glass,
		false
	)
	-- Roues & jantes
	for _, xOff in { -3.3, 3.3 } do
		for _, zOff in { -4.2, 4.2 } do
			makePart(
				chassis,
				"Wheel",
				Vector3.new(0.8, 2.1, 2.1),
				cf * CFrame.new(xOff, 1.05, zOff),
				Color3.fromRGB(22, 22, 24),
				Enum.Material.Rubber
			)
		end
	end
	-- Phares avant et feux arrière
	makePart(
		chassis,
		"Headlights",
		Vector3.new(5.2, 0.5, 0.25),
		cf * CFrame.new(0, 2.0, -6.72),
		Color3.fromRGB(255, 240, 195),
		Enum.Material.Neon,
		false
	)
	makePart(
		chassis,
		"Taillights",
		Vector3.new(5.2, 0.45, 0.25),
		cf * CFrame.new(0, 2.0, 6.72),
		Color3.fromRGB(225, 48, 42),
		Enum.Material.Neon,
		false
	)
end

local function makeDumpster(parent: Instance, name: string, posXZ: Vector3, yawDeg: number, color: Color3): ()
	local cf = CFrame.new(posXZ.X, 0, posXZ.Z) * CFrame.Angles(0, math.rad(yawDeg), 0)
	local bin = makePart(parent, name, Vector3.new(6.2, 4.2, 4.4), cf * CFrame.new(0, 2.3, 0), color, Enum.Material.CorrodedMetal)
	makePart(bin, "Lid", Vector3.new(6.5, 0.4, 4.7), cf * CFrame.new(0, 4.5, 0), Color3.fromRGB(26, 28, 32), Enum.Material.Metal)
end

local function makeBusStop(parent: Instance, name: string, posXZ: Vector3, yawDeg: number): ()
	local cf = CFrame.new(posXZ.X, 0, posXZ.Z) * CFrame.Angles(0, math.rad(yawDeg), 0)
	local back = makePart(parent, name, Vector3.new(12, 7.2, 0.5), cf * CFrame.new(0, 3.8, 2.2), Color3.fromRGB(46, 52, 60), Enum.Material.Glass)
	back.Transparency = 0.25
	makePart(back, "Roof", Vector3.new(12.8, 0.45, 5.2), cf * CFrame.new(0, 7.6, 0), Color3.fromRGB(32, 36, 42), Enum.Material.Metal)
	makePart(back, "Bench", Vector3.new(8.6, 0.55, 1.6), cf * CFrame.new(0, 1.8, 1.1), Color3.fromRGB(214, 134, 42), Enum.Material.SmoothPlastic)
	local sign = makePart(back, "BusSign", Vector3.new(10.5, 1.1, 0.3), cf * CFrame.new(0, 8.3, -2.1), Color3.fromRGB(18, 20, 22), Enum.Material.Metal, false)
	addSignLabel(sign, Enum.NormalId.Front, "ARRÊT CITÉ FLOKO // LIGNE 67", Color3.fromRGB(18, 20, 24), Color3.fromRGB(246, 194, 64))
end

local function makeBasketballCourt(parent: Instance, centerXZ: Vector3): ()
	-- Dalle du terrain de basket (48 x 68)
	makePart(
		parent,
		"CourtSurface",
		Vector3.new(48, 0.14, 68),
		CFrame.new(centerXZ.X, 0.45, centerXZ.Z),
		Color3.fromRGB(54, 72, 92),
		Enum.Material.Asphalt
	)
	-- Raquettes rouge/orange streetball
	for _, zSign in { -1, 1 } do
		makePart(
			parent,
			"CourtKey_" .. tostring(zSign),
			Vector3.new(16, 0.16, 15),
			CFrame.new(centerXZ.X, 0.46, centerXZ.Z + zSign * 24.5),
			Color3.fromRGB(168, 66, 46),
			Enum.Material.Asphalt
		)
	end
	-- Lignes blanches
	makePart(parent, "CourtMidLine", Vector3.new(46, 0.18, 0.5), CFrame.new(centerXZ.X, 0.47, centerXZ.Z), Color3.fromRGB(236, 236, 236), Enum.Material.SmoothPlastic, false)
	makePart(parent, "CourtCircle", Vector3.new(10, 0.18, 10), CFrame.new(centerXZ.X, 0.47, centerXZ.Z), Color3.fromRGB(224, 152, 48), Enum.Material.SmoothPlastic, false)

	-- Deux paniers de basket
	for _, zSign in { -1, 1 } do
		local hoopZ = centerXZ.Z + zSign * 31.5
		local suffix = if zSign < 0 then "N" else "S"
		makePart(parent, "HoopPole_" .. suffix, Vector3.new(0.8, 12.5, 0.8), CFrame.new(centerXZ.X, 6.4, hoopZ), Color3.fromRGB(48, 52, 58), Enum.Material.Metal)
		makePart(parent, "HoopBoard_" .. suffix, Vector3.new(6.8, 4.2, 0.35), CFrame.new(centerXZ.X, 11.8, hoopZ - zSign * 1.4), Color3.fromRGB(240, 240, 240), Enum.Material.SmoothPlastic)
		makePart(parent, "HoopRim_" .. suffix, Vector3.new(2.2, 0.25, 2.2), CFrame.new(centerXZ.X, 10.4, hoopZ - zSign * 2.6), Color3.fromRGB(234, 112, 34), Enum.Material.Metal, false)
	end

	-- Grillages périmétriques avec larges ouvertures (18 studs) pour la circulation
	local fenceColor = Color3.fromRGB(64, 70, 78)
	for _, xSign in { -1, 1 } do
		local fx = centerXZ.X + xSign * 24
		local fN = makePart(parent, "FenceSideN_" .. tostring(xSign), Vector3.new(0.4, 9, 24), CFrame.new(fx, 4.9, centerXZ.Z - 22), fenceColor, Enum.Material.Metal)
		fN.Transparency = 0.45
		local fS = makePart(parent, "FenceSideS_" .. tostring(xSign), Vector3.new(0.4, 9, 24), CFrame.new(fx, 4.9, centerXZ.Z + 22), fenceColor, Enum.Material.Metal)
		fS.Transparency = 0.45
	end
	for _, zSign in { -1, 1 } do
		local fz = centerXZ.Z + zSign * 34
		local fW = makePart(parent, "FenceEndW_" .. tostring(zSign), Vector3.new(15, 9, 0.4), CFrame.new(centerXZ.X - 16.5, 4.9, fz), fenceColor, Enum.Material.Metal)
		fW.Transparency = 0.45
		local fE = makePart(parent, "FenceEndE_" .. tostring(zSign), Vector3.new(15, 9, 0.4), CFrame.new(centerXZ.X + 16.5, 4.9, fz), fenceColor, Enum.Material.Metal)
		fE.Transparency = 0.45
	end
end

local function buildZombiesHoodArena(geometryFolder: Folder, spawnsFolder: Folder): { Vector3 }
	local floorSize = HOOD_HALF_SIZE * 2 -- 340 x 340 studs

	-- 1. Sol béton global + réseau routier asphalté + Place Tasty Crousty ouverte au centre
	makePart(
		geometryFolder,
		"HoodGround",
		Vector3.new(floorSize, 2, floorSize),
		CFrame.new(0, -1, 0),
		Color3.fromRGB(76, 80, 86),
		Enum.Material.Concrete
	)

	-- Place Tasty Crousty au centre (-40..40, plate à Y=0 pour les pads & barricades)
	makePart(
		geometryFolder,
		"TastyCroustyPlaza",
		Vector3.new(80, 0.08, 80),
		CFrame.new(0, 0.04, 0),
		Color3.fromRGB(92, 96, 102),
		Enum.Material.Concrete,
		false
	)

	-- Avenues principales Nord-Sud & Est-Ouest + Boulevard périphérique
	local asphaltColor = Color3.fromRGB(40, 42, 48)
	makePart(geometryFolder, "Avenue_NS", Vector3.new(34, 0.06, floorSize - 8), CFrame.new(0, 0.03, 0), asphaltColor, Enum.Material.Asphalt, false)
	makePart(geometryFolder, "Rue_EW", Vector3.new(floorSize - 8, 0.06, 34), CFrame.new(0, 0.03, 0), asphaltColor, Enum.Material.Asphalt, false)

	makePart(geometryFolder, "RingRoad_N", Vector3.new(floorSize - 8, 0.06, 34), CFrame.new(0, 0.03, -146), asphaltColor, Enum.Material.Asphalt, false)
	makePart(geometryFolder, "RingRoad_S", Vector3.new(floorSize - 8, 0.06, 34), CFrame.new(0, 0.03, 146), asphaltColor, Enum.Material.Asphalt, false)
	makePart(geometryFolder, "RingRoad_W", Vector3.new(34, 0.06, floorSize - 8), CFrame.new(-146, 0.03, 0), asphaltColor, Enum.Material.Asphalt, false)
	makePart(geometryFolder, "RingRoad_E", Vector3.new(34, 0.06, floorSize - 8), CFrame.new(146, 0.03, 0), asphaltColor, Enum.Material.Asphalt, false)

	-- Pointillés jaunes / blancs sur les avenues
	local dashColor = Color3.fromRGB(232, 186, 56)
	for i = -7, 7 do
		if math.abs(i) >= 2 then
			makePart(geometryFolder, "DashNS_" .. tostring(i), Vector3.new(0.6, 0.08, 8), CFrame.new(0, 0.04, i * 20), dashColor, Enum.Material.SmoothPlastic, false)
			makePart(geometryFolder, "DashEW_" .. tostring(i), Vector3.new(8, 0.08, 0.6), CFrame.new(i * 20, 0.04, 0), dashColor, Enum.Material.SmoothPlastic, false)
		end
	end

	-- Trottoirs des 4 îlots de la cité (84x84 chacun, surélevés doucement à Y=0.4)
	local sidewalkColor = Color3.fromRGB(118, 120, 126)
	makePart(geometryFolder, "Sidewalk_NW", Vector3.new(84, 0.4, 84), CFrame.new(-84, 0.2, -84), sidewalkColor, Enum.Material.Concrete)
	makePart(geometryFolder, "Sidewalk_NE", Vector3.new(84, 0.4, 84), CFrame.new(84, 0.2, -84), sidewalkColor, Enum.Material.Concrete)
	makePart(geometryFolder, "Sidewalk_SW", Vector3.new(84, 0.4, 84), CFrame.new(-84, 0.2, 84), sidewalkColor, Enum.Material.Concrete)
	makePart(geometryFolder, "Sidewalk_SE", Vector3.new(84, 0.4, 84), CFrame.new(84, 0.2, 84), sidewalkColor, Enum.Material.Concrete)

	-- Mobilier autour de la Place Tasty Crousty (en dehors des ±22 pour les barricades/pads)
	makeStreetLamp(geometryFolder, "PlazaLamp_NW", Vector3.new(-30, 0, -30), -45)
	makeStreetLamp(geometryFolder, "PlazaLamp_NE", Vector3.new(30, 0, -30), 45)
	makeStreetLamp(geometryFolder, "PlazaLamp_SW", Vector3.new(-30, 0, 30), -135)
	makeStreetLamp(geometryFolder, "PlazaLamp_SE", Vector3.new(30, 0, 30), 135)

	-- ============================================================
	-- QUARTIER NORD-OUEST : LES TOURS HLM + HALL TRAVERSANT + COUR
	-- ============================================================
	-- Tour A Ouest (mur Sud à Z = -42 porte le WallBuy DEAGLE à X = -80)
	makeHlmTower(geometryFolder, "TourHLM_NW_A1", Vector3.new(-80, 0, -56), Vector3.new(32, 54, 28), Color3.fromRGB(142, 146, 152), Color3.fromRGB(48, 88, 134))
	-- Arche au-dessus du Hall d'Immeuble (X = -64..-50 ouvert au rez-de-chaussée, Y = 0..12)
	makePart(geometryFolder, "TourHLM_NW_HallRoof", Vector3.new(14, 42, 28), CFrame.new(-57, 33, -56), Color3.fromRGB(134, 138, 144), Enum.Material.Concrete)
	local hallLightPart = makePart(geometryFolder, "HallLight", Vector3.new(10, 0.3, 18), CFrame.new(-57, 11.8, -56), Color3.fromRGB(255, 214, 154), Enum.Material.Neon, false)
	local hallPoint = Instance.new("PointLight")
	hallPoint.Color = Color3.fromRGB(255, 210, 145)
	hallPoint.Brightness = 1.4
	hallPoint.Range = 28
	hallPoint.Parent = hallLightPart
	-- Pilier Est de la Tour A
	makeHlmTower(geometryFolder, "TourHLM_NW_A2", Vector3.new(-46, 0, -56), Vector3.new(8, 54, 28), Color3.fromRGB(142, 146, 152), Color3.fromRGB(48, 88, 134))
	-- Tour B (mur Est à X = -92 porte le WallBuy AK47 à Z = -98 dans la cour)
	makeHlmTower(geometryFolder, "TourHLM_NW_B", Vector3.new(-107, 0, -98), Vector3.new(30, 64, 48), Color3.fromRGB(128, 132, 138), Color3.fromRGB(214, 126, 44))
	-- Mur taggé dans la cour HLM + benne à ordures
	local graffNW = makePart(geometryFolder, "GraffWall_NW", Vector3.new(20, 8, 2), CFrame.new(-66, 4.2, -118), Color3.fromRGB(84, 88, 94), Enum.Material.Concrete)
	addSignLabel(graffNW, Enum.NormalId.Front, "CITÉ FLOKO 93 // NIKE TECH ZONE", Color3.fromRGB(34, 38, 44), Color3.fromRGB(238, 138, 46))
	addSignLabel(graffNW, Enum.NormalId.Back, "CITÉ FLOKO 93 // NIKE TECH ZONE", Color3.fromRGB(34, 38, 44), Color3.fromRGB(238, 138, 46))
	makeDumpster(geometryFolder, "Dumpster_NW", Vector3.new(-48, 0, -106), 90, Color3.fromRGB(54, 96, 62))

	-- ============================================================
	-- QUARTIER NORD-EST : ÉPICERIE DU HOOD + CITY-STADE BASKET
	-- ============================================================
	-- Épicerie / Bodega (X=42..68, Z=-68..-42 -> MP5 à X=41.75, VECTOR à Z=-41.75)
	makePart(geometryFolder, "Epicerie_Body", Vector3.new(26, 15, 26), CFrame.new(55, 7.5, -55), Color3.fromRGB(126, 74, 58), Enum.Material.Brick)
	makePart(geometryFolder, "Epicerie_Roof", Vector3.new(27, 1.2, 27), CFrame.new(55, 15.6, -55), Color3.fromRGB(36, 38, 42), Enum.Material.Concrete)
	local shopSignW = makePart(geometryFolder, "Epicerie_SignW", Vector3.new(0.4, 3.2, 18), CFrame.new(41.7, 11.4, -55), Color3.fromRGB(16, 18, 22), Enum.Material.Metal, false)
	addSignLabel(shopSignW, Enum.NormalId.Left, "ALIMENTATION DU HOOD 24/7", Color3.fromRGB(18, 20, 26), Color3.fromRGB(246, 198, 66))
	local shopSignS = makePart(geometryFolder, "Epicerie_SignS", Vector3.new(18, 3.2, 0.4), CFrame.new(55, 11.4, -41.7), Color3.fromRGB(16, 18, 22), Enum.Material.Metal, false)
	addSignLabel(shopSignS, Enum.NormalId.Back, "BOISSONS // GANTS // CROUSTY", Color3.fromRGB(18, 20, 26), Color3.fromRGB(238, 134, 46))

	-- City-Stade / Terrain de basket (X=74..122, Z=-120..-52)
	makeBasketballCourt(geometryFolder, Vector3.new(98, 0, -86))
	makeDumpster(geometryFolder, "Dumpster_NE", Vector3.new(50, 0, -112), 0, Color3.fromRGB(48, 76, 108))

	-- ============================================================
	-- QUARTIER SUD-OUEST : GARAGES DU HOOD + PARKING CITÉ
	-- ============================================================
	-- Bloc de Garages (X=-106..-42, Z=42..64 -> SPAS12 sur le mur Nord Z=41.75)
	makePart(geometryFolder, "Garages_Block", Vector3.new(64, 13, 22), CFrame.new(-74, 6.5, 53), Color3.fromRGB(96, 100, 106), Enum.Material.Concrete)
	for g = 0, 3 do
		local gx = -98 + g * 16
		makePart(
			geometryFolder,
			"GarageDoor_" .. tostring(g + 1),
			Vector3.new(11, 8.6, 0.4),
			CFrame.new(gx, 4.7, 64.1),
			Color3.fromRGB(58, 64, 72),
			Enum.Material.DiamondPlate,
			false
		)
	end
	local graffGarage = makePart(geometryFolder, "Garage_Sign", Vector3.new(26, 2.8, 0.4), CFrame.new(-74, 11.2, 64.2), Color3.fromRGB(20, 22, 24), Enum.Material.Metal, false)
	addSignLabel(graffGarage, Enum.NormalId.Back, "BOX 67 // MÉCA & TIRES", Color3.fromRGB(22, 24, 28), Color3.fromRGB(242, 132, 44))

	-- Parking goudronné Sud-Ouest + voitures garées & conteneurs
	makePart(geometryFolder, "ParkingLot_SW", Vector3.new(76, 0.12, 48), CFrame.new(-84, 0.45, 98), Color3.fromRGB(44, 46, 52), Enum.Material.Asphalt)
	makeParkedCar(geometryFolder, "HoodCar_SW1", Vector3.new(-106, 0, 86), 0, Color3.fromRGB(28, 30, 36))
	makeParkedCar(geometryFolder, "HoodCar_SW2", Vector3.new(-84, 0, 110), 90, Color3.fromRGB(118, 34, 38))
	makeParkedCar(geometryFolder, "HoodCar_SW3", Vector3.new(-54, 0, 92), 180, Color3.fromRGB(148, 154, 162))
	makeContainer(geometryFolder, "HoodContainer_SW", Vector3.new(-118, 4.5, 54), Vector3.new(8, 9, 20), 0, Color3.fromRGB(52, 82, 118))

	-- ============================================================
	-- QUARTIER SUD-EST : BLOC HLM + TERRASSE HAUTEUR (INTERVENTION)
	-- ============================================================
	-- Bloc HLM Sud-Est Nord (X=42..74, Z=42..76 -> SCARL sur mur Ouest X=41.75)
	makeHlmTower(geometryFolder, "TourHLM_SE", Vector3.new(58, 0, 59), Vector3.new(32, 48, 34), Color3.fromRGB(132, 128, 122), Color3.fromRGB(168, 72, 52))

	-- Terrasse surélevée accessible par 2 larges rampes (Y = 7.0)
	makePart(geometryFolder, "HoodTerrace_SE", Vector3.new(34, 7.0, 34), CFrame.new(93, 3.5, 91), Color3.fromRGB(98, 102, 108), Enum.Material.Concrete)
	-- Mur d'abri sur le toit (face Ouest à X=105 -> INTERVENTION à X=104.75, Y=12.2, Z=91)
	makePart(geometryFolder, "HoodTerrace_Wall", Vector3.new(4, 9, 18), CFrame.new(107, 11.5, 91), Color3.fromRGB(64, 68, 74), Enum.Material.Concrete)
	-- Murets de couverture sur les bords N & O de la terrasse
	makePart(geometryFolder, "HoodTerrace_CoverN", Vector3.new(26, 2.8, 1.5), CFrame.new(92, 8.4, 74.8), Color3.fromRGB(58, 62, 68), Enum.Material.Concrete)
	makePart(geometryFolder, "HoodTerrace_CoverW", Vector3.new(1.5, 2.8, 16), CFrame.new(76.8, 8.4, 82), Color3.fromRGB(58, 62, 68), Enum.Material.Concrete)

	-- Rampes praticables montant vers Y=7.0 depuis le Sud (Z=124 -> Z=108) et l'Ouest (X=60 -> X=76)
	local rampPitch = math.atan2(6.6, 16)
	local rampLen = math.sqrt(16 * 16 + 6.6 * 6.6)
	makePart(
		geometryFolder,
		"TerraceRamp_South",
		Vector3.new(10, 0.8, rampLen),
		CFrame.new(93, 3.7, 116) * CFrame.Angles(rampPitch, 0, 0),
		Color3.fromRGB(84, 88, 94),
		Enum.Material.DiamondPlate
	)
	makePart(
		geometryFolder,
		"TerraceRamp_West",
		Vector3.new(10, 0.8, rampLen),
		CFrame.new(68, 3.7, 91) * CFrame.Angles(0, math.rad(-90), 0) * CFrame.Angles(rampPitch, 0, 0),
		Color3.fromRGB(84, 88, 94),
		Enum.Material.DiamondPlate
	)
	makeDumpster(geometryFolder, "Dumpster_SE", Vector3.new(118, 0, 74), 0, Color3.fromRGB(62, 88, 64))

	-- ============================================================
	-- BOULEVARD EXTÉRIEUR, ABRIBUS, VOITURES & MURS D'ENCEINTE CITÉ
	-- ============================================================
	makeBusStop(geometryFolder, "BusStop_North", Vector3.new(-26, 0, -162), 180)
	makeBusStop(geometryFolder, "BusStop_South", Vector3.new(26, 0, 162), 0)

	makeParkedCar(geometryFolder, "StreetCar_N", Vector3.new(34, 0, -138), -90, Color3.fromRGB(44, 64, 96))
	makeParkedCar(geometryFolder, "StreetCar_S", Vector3.new(-34, 0, 138), 90, Color3.fromRGB(38, 42, 46))
	makeParkedCar(geometryFolder, "StreetCar_W", Vector3.new(-138, 0, 28), 0, Color3.fromRGB(168, 128, 48))
	makeParkedCar(geometryFolder, "StreetCar_E", Vector3.new(138, 0, -28), 180, Color3.fromRGB(48, 86, 62))

	makeStreetLamp(geometryFolder, "Lamp_N", Vector3.new(-19, 0, -86), 90)
	makeStreetLamp(geometryFolder, "Lamp_S", Vector3.new(19, 0, 86), -90)
	makeStreetLamp(geometryFolder, "Lamp_W", Vector3.new(-86, 0, 19), 0)
	makeStreetLamp(geometryFolder, "Lamp_E", Vector3.new(86, 0, -19), 180)
	makeStreetLamp(geometryFolder, "Lamp_OuterNW", Vector3.new(-130, 0, -130), -45)
	makeStreetLamp(geometryFolder, "Lamp_OuterNE", Vector3.new(130, 0, -130), 45)
	makeStreetLamp(geometryFolder, "Lamp_OuterSW", Vector3.new(-130, 0, 130), -135)
	makeStreetLamp(geometryFolder, "Lamp_OuterSE", Vector3.new(130, 0, 130), 135)

	-- Murs périmétriques de la cité (340 x 340, hauteur 24 + fresques tag)
	local wallHeight = 24
	local wallThick = 4
	local span = floorSize + wallThick * 2
	local perimeterColor = Color3.fromRGB(62, 66, 72)

	makePart(geometryFolder, "HoodWall_N", Vector3.new(span, wallHeight, wallThick), CFrame.new(0, wallHeight * 0.5, -HOOD_HALF_SIZE - wallThick * 0.5), perimeterColor, Enum.Material.Concrete)
	makePart(geometryFolder, "HoodWall_S", Vector3.new(span, wallHeight, wallThick), CFrame.new(0, wallHeight * 0.5, HOOD_HALF_SIZE + wallThick * 0.5), perimeterColor, Enum.Material.Concrete)
	makePart(geometryFolder, "HoodWall_W", Vector3.new(wallThick, wallHeight, floorSize), CFrame.new(-HOOD_HALF_SIZE - wallThick * 0.5, wallHeight * 0.5, 0), perimeterColor, Enum.Material.Concrete)
	makePart(geometryFolder, "HoodWall_E", Vector3.new(wallThick, wallHeight, floorSize), CFrame.new(HOOD_HALF_SIZE + wallThick * 0.5, wallHeight * 0.5, 0), perimeterColor, Enum.Material.Concrete)

	-- Panneaux taggés sur l'enceinte
	local fresqueN = makePart(geometryFolder, "Fresque_N", Vector3.new(36, 7, 0.4), CFrame.new(0, 6, -HOOD_HALF_SIZE + 0.3), Color3.fromRGB(24, 26, 30), Enum.Material.SmoothPlastic, false)
	addSignLabel(fresqueN, Enum.NormalId.Back, "FLOKO WAR // BIENVENUE DANS LA CITÉ", Color3.fromRGB(22, 24, 28), Color3.fromRGB(238, 136, 42))

	-- Spawns Joueurs (TaskForce) : autour de la Place Tasty Crousty (dégagés des pads)
	addSpawnPoint(spawnsFolder, "Spawn_HoodPlayer_1", Vector3.new(-22, 3.2, -22), "TaskForce")
	addSpawnPoint(spawnsFolder, "Spawn_HoodPlayer_2", Vector3.new(22, 3.2, -22), "TaskForce")
	addSpawnPoint(spawnsFolder, "Spawn_HoodPlayer_3", Vector3.new(-22, 3.2, 22), "TaskForce")
	addSpawnPoint(spawnsFolder, "Spawn_HoodPlayer_4", Vector3.new(22, 3.2, 22), "TaskForce")
	addSpawnPoint(spawnsFolder, "Spawn_HoodPlayer_5", Vector3.new(-26, 3.2, 0), "TaskForce")
	addSpawnPoint(spawnsFolder, "Spawn_HoodPlayer_6", Vector3.new(26, 3.2, 0), "TaskForce")

	-- Spawns Zombies (Zombie) : répartis dans les 4 quartiers et boulevards du hood
	addSpawnPoint(spawnsFolder, "Spawn_HoodZombie_NW1", Vector3.new(-68, 3.2, -98), "Zombie")
	addSpawnPoint(spawnsFolder, "Spawn_HoodZombie_NW2", Vector3.new(-52, 3.2, -114), "Zombie")
	addSpawnPoint(spawnsFolder, "Spawn_HoodZombie_NE1", Vector3.new(98, 3.2, -84), "Zombie")
	addSpawnPoint(spawnsFolder, "Spawn_HoodZombie_NE2", Vector3.new(55, 3.2, -96), "Zombie")
	addSpawnPoint(spawnsFolder, "Spawn_HoodZombie_SW1", Vector3.new(-84, 3.2, 92), "Zombie")
	addSpawnPoint(spawnsFolder, "Spawn_HoodZombie_SW2", Vector3.new(-114, 3.2, 114), "Zombie")
	addSpawnPoint(spawnsFolder, "Spawn_HoodZombie_SE1", Vector3.new(118, 3.2, 54), "Zombie")
	addSpawnPoint(spawnsFolder, "Spawn_HoodZombie_SE2", Vector3.new(54, 3.2, 112), "Zombie")
	addSpawnPoint(spawnsFolder, "Spawn_HoodZombie_N1", Vector3.new(-95, 3.2, -142), "Zombie")
	addSpawnPoint(spawnsFolder, "Spawn_HoodZombie_N2", Vector3.new(0, 3.2, -142), "Zombie")
	addSpawnPoint(spawnsFolder, "Spawn_HoodZombie_N3", Vector3.new(95, 3.2, -142), "Zombie")
	addSpawnPoint(spawnsFolder, "Spawn_HoodZombie_S1", Vector3.new(-95, 3.2, 142), "Zombie")
	addSpawnPoint(spawnsFolder, "Spawn_HoodZombie_S2", Vector3.new(0, 3.2, 142), "Zombie")
	addSpawnPoint(spawnsFolder, "Spawn_HoodZombie_S3", Vector3.new(95, 3.2, 142), "Zombie")
	addSpawnPoint(spawnsFolder, "Spawn_HoodZombie_W", Vector3.new(-142, 3.2, 0), "Zombie")
	addSpawnPoint(spawnsFolder, "Spawn_HoodZombie_E", Vector3.new(142, 3.2, 0), "Zombie")

	return {
		Vector3.new(0, 3, 24),
		Vector3.new(0, 3, -24),
		Vector3.new(-68, 3, -98),
		Vector3.new(98, 3, -86),
		Vector3.new(-84, 3, 92),
		Vector3.new(93, 9, 91),
		Vector3.new(0, 3, -142),
		Vector3.new(0, 3, 142),
	}
end

-- ============================================================
-- 3. SÉLECTION ET RECONSTRUCTION DYNAMIQUE PAR MODE
-- ============================================================
function ArenaBuilder.EnsureMapForMode(mode: GameMode): ArenaData
	local targetKey = if mode == "ZOMBIES" then "ZOMBIES_HOOD" else "ARENA"
	local existingMap = Workspace:FindFirstChild("Map")
	if existingMap ~= nil and existingMap:IsA("Folder") then
		local existingMode = existingMap:GetAttribute("MapMode")
		local existingSpawns = existingMap:FindFirstChild("Spawns")
		if
			existingMode == targetKey
			and existingSpawns ~= nil
			and existingSpawns:IsA("Folder")
			and #existingSpawns:GetChildren() > 0
		then
			local points: { Vector3 } = {}
			for _, child in existingSpawns:GetChildren() do
				if child:IsA("BasePart") then
					table.insert(points, child.Position + Vector3.new(0, 2, 0))
				end
			end
			return {
				MapModel = existingMap,
				SpawnsFolder = existingSpawns,
				PatrolPoints = points,
			}
		end
		existingMap:Destroy()
	end

	-- Évite le chevauchement avec un Baseplate éventuel
	local defaultBaseplate = Workspace:FindFirstChild("Baseplate")
	if defaultBaseplate ~= nil and defaultBaseplate:IsA("BasePart") then
		defaultBaseplate.Position = Vector3.new(0, -25, 0)
	end

	local mapFolder = Instance.new("Folder")
	mapFolder.Name = "Map"
	mapFolder:SetAttribute("MapMode", targetKey)
	mapFolder.Parent = Workspace

	local geometryFolder = Instance.new("Folder")
	geometryFolder.Name = "Geometry"
	geometryFolder.Parent = mapFolder

	local spawnsFolder = Instance.new("Folder")
	spawnsFolder.Name = "Spawns"
	spawnsFolder.Parent = mapFolder

	local patrolPoints = if targetKey == "ZOMBIES_HOOD"
		then buildZombiesHoodArena(geometryFolder, spawnsFolder)
		else buildTacticalArena(geometryFolder, spawnsFolder)

	for _, child in spawnsFolder:GetChildren() do
		if child:IsA("BasePart") then
			table.insert(patrolPoints, child.Position + Vector3.new(0, 2, 0))
		end
	end

	return {
		MapModel = mapFolder,
		SpawnsFolder = spawnsFolder,
		PatrolPoints = patrolPoints,
	}
end

function ArenaBuilder.EnsureArena(): ArenaData
	return ArenaBuilder.EnsureMapForMode("TDM")
end

return ArenaBuilder
