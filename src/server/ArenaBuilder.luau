--!strict

local Workspace = game:GetService("Workspace")

local ArenaBuilder = {}

export type ArenaData = {
	MapModel: Folder,
	SpawnsFolder: Folder,
	PatrolPoints: { Vector3 },
}

local ARENA_HALF_SIZE = 72

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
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
	-- Bande de renfort visuelle sur le toit du conteneur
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

local function collectPatrolPoints(spawnsFolder: Folder): { Vector3 }
	local points: { Vector3 } = {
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
	for _, child in spawnsFolder:GetChildren() do
		if child:IsA("BasePart") then
			table.insert(points, child.Position + Vector3.new(0, 2, 0))
		end
	end
	return points
end

function ArenaBuilder.EnsureArena(): ArenaData
	local existingMap = Workspace:FindFirstChild("Map")
	if existingMap ~= nil and existingMap:IsA("Folder") then
		local existingSpawns = existingMap:FindFirstChild("Spawns")
		if existingSpawns ~= nil and existingSpawns:IsA("Folder") and #existingSpawns:GetChildren() > 0 then
			return {
				MapModel = existingMap,
				SpawnsFolder = existingSpawns,
				PatrolPoints = collectPatrolPoints(existingSpawns),
			}
		end
	end

	-- Si un Baseplate par défaut existe, on évite le chevauchement visuel
	local defaultBaseplate = Workspace:FindFirstChild("Baseplate")
	if defaultBaseplate ~= nil and defaultBaseplate:IsA("BasePart") then
		defaultBaseplate.Position = Vector3.new(0, -25, 0)
	end

	local mapFolder = Instance.new("Folder")
	mapFolder.Name = "Map"
	mapFolder.Parent = Workspace

	local geometryFolder = Instance.new("Folder")
	geometryFolder.Name = "Geometry"
	geometryFolder.Parent = mapFolder

	local spawnsFolder = Instance.new("Folder")
	spawnsFolder.Name = "Spawns"
	spawnsFolder.Parent = mapFolder

	-- Sol principal de l'arène tactique (144x144 studs)
	local floorSize = ARENA_HALF_SIZE * 2
	makePart(
		geometryFolder,
		"ArenaFloor",
		Vector3.new(floorSize, 2, floorSize),
		CFrame.new(0, -1, 0),
		Color3.fromRGB(78, 82, 88),
		Enum.Material.Concrete
	)

	-- Marquages de couloirs au sol (lignes subtiles)
	makePart(
		geometryFolder,
		"CenterLaneMark",
		Vector3.new(26, 0.08, 26),
		CFrame.new(0, 0.04, 0),
		Color3.fromRGB(96, 100, 108),
		Enum.Material.Asphalt
	)

	-- Murs périmétriques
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

	-- Conteneurs tactiques (inspiré Killhouse / Shipment) créant 3 couloirs & couvertures
	makeContainer(geometryFolder, "Container_NW", Vector3.new(-28, 4.5, -24), Vector3.new(10, 9, 22), 12, Color3.fromRGB(54, 92, 134))
	makeContainer(geometryFolder, "Container_NE", Vector3.new(28, 4.5, -24), Vector3.new(10, 9, 22), -12, Color3.fromRGB(142, 62, 54))
	makeContainer(geometryFolder, "Container_SW", Vector3.new(-28, 4.5, 24), Vector3.new(10, 9, 22), -12, Color3.fromRGB(132, 114, 78))
	makeContainer(geometryFolder, "Container_SE", Vector3.new(28, 4.5, 24), Vector3.new(10, 9, 22), 12, Color3.fromRGB(72, 98, 72))

	-- Zone centrale : croisement avec couverts mi-hauteur (headglitch) et piliers
	local coverColor = Color3.fromRGB(115, 118, 124)
	makePart(geometryFolder, "CenterBunker_N", Vector3.new(12, 3.4, 2.5), CFrame.new(0, 1.7, -11), coverColor, Enum.Material.Concrete)
	makePart(geometryFolder, "CenterBunker_S", Vector3.new(12, 3.4, 2.5), CFrame.new(0, 1.7, 11), coverColor, Enum.Material.Concrete)
	makePart(geometryFolder, "CenterPillar_W", Vector3.new(3.5, 7, 3.5), CFrame.new(-10, 3.5, 0), Color3.fromRGB(92, 96, 102), Enum.Material.Concrete)
	makePart(geometryFolder, "CenterPillar_E", Vector3.new(3.5, 7, 3.5), CFrame.new(10, 3.5, 0), Color3.fromRGB(92, 96, 102), Enum.Material.Concrete)

	-- Caisses tactiques intermédiaires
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

	-- Deux plateformes latérales surélevées avec rampes praticables pour joueurs et bots
	local platColor = Color3.fromRGB(88, 92, 98)
	for _, sideSign in { -1, 1 } do
		local sideX = sideSign * 54
		local suffix = if sideSign < 0 then "West" else "East"
		makePart(
			geometryFolder,
			"Platform_" .. suffix,
			Vector3.new(14, 5, 22),
			CFrame.new(sideX, 2.5, 0),
			platColor,
			Enum.Material.Metal
		)
		-- Garde-corps bas de couverture
		makePart(
			geometryFolder,
			"PlatformCover_" .. suffix,
			Vector3.new(1.5, 3.2, 14),
			CFrame.new(sideX - sideSign * 6, 6.6, 0),
			Color3.fromRGB(65, 70, 78),
			Enum.Material.Metal
		)
		-- Rampes nord et sud vers la plateforme
		local rampAngle = math.atan2(5, 14)
		makePart(
			geometryFolder,
			"Ramp_N_" .. suffix,
			Vector3.new(8, 0.8, 15.2),
			CFrame.new(sideX, 2.2, -18) * CFrame.Angles(rampAngle, 0, 0),
			platColor,
			Enum.Material.DiamondPlate
		)
		makePart(
			geometryFolder,
			"Ramp_S_" .. suffix,
			Vector3.new(8, 0.8, 15.2),
			CFrame.new(sideX, 2.2, 18) * CFrame.Angles(-rampAngle, 0, 0),
			platColor,
			Enum.Material.DiamondPlate
		)
	end

	-- Murets de protection devant les zones de spawn Nord (TaskForce) et Sud (OpFor)
	makePart(geometryFolder, "SpawnShield_N1", Vector3.new(14, 5.5, 2.5), CFrame.new(-22, 2.75, -52), wallColor, Enum.Material.Concrete)
	makePart(geometryFolder, "SpawnShield_N2", Vector3.new(14, 5.5, 2.5), CFrame.new(22, 2.75, -52), wallColor, Enum.Material.Concrete)
	makePart(geometryFolder, "SpawnShield_S1", Vector3.new(14, 5.5, 2.5), CFrame.new(-22, 2.75, 52), wallColor, Enum.Material.Concrete)
	makePart(geometryFolder, "SpawnShield_S2", Vector3.new(14, 5.5, 2.5), CFrame.new(22, 2.75, 52), wallColor, Enum.Material.Concrete)

	-- 12 points de spawn répartis (Nord = TaskForce, Sud = OpFor, Flancs = Neutre/FFA)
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
		MapModel = mapFolder,
		SpawnsFolder = spawnsFolder,
		PatrolPoints = collectPatrolPoints(spawnsFolder),
	}
end

return ArenaBuilder
