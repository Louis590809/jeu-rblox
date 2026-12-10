--!strict

local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local MatchRegistry = require(script.Parent.MatchRegistry)
local SpawnManager = require(script.Parent.SpawnManager)
local TastyCroustyManager = require(script.Parent.TastyCroustyManager)

type ZombieRuntime = {
	Id: string,
	Model: Model,
	Humanoid: Humanoid,
	RootPart: BasePart,
	HeadPart: BasePart?,
	LastAttackClock: number,
	FlashedUntilClock: number,
	Waypoints: { PathWaypoint },
	WaypointIndex: number,
	NextPathClock: number,
	IsComputingPath: boolean,
	LastCheckPos: Vector3,
	StuckTimer: number,
	IsDead: boolean,
}

local ZombieManager = {}

local zombiesFolder: Folder = (function(): Folder
	local existing = Workspace:FindFirstChild("Zombies")
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "Zombies"
	created.Parent = Workspace
	return created
end)()

local flokoStatuesFolder: Folder = (function(): Folder
	local existing = Workspace:FindFirstChild("FlokoTransforms")
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "FlokoTransforms"
	created.Parent = Workspace
	return created
end)()

local FlokoPalettes = {
	{
		Hoodie = Color3.fromRGB(160, 166, 174),
		Pants = Color3.fromRGB(152, 158, 166),
		Tape = Color3.fromRGB(20, 22, 26),
		Shoes = Color3.fromRGB(244, 246, 250),
	},
	{
		Hoodie = Color3.fromRGB(36, 38, 44),
		Pants = Color3.fromRGB(32, 34, 40),
		Tape = Color3.fromRGB(14, 15, 18),
		Shoes = Color3.fromRGB(242, 244, 248),
	},
	{
		Hoodie = Color3.fromRGB(46, 62, 92),
		Pants = Color3.fromRGB(40, 52, 78),
		Tape = Color3.fromRGB(18, 20, 24),
		Shoes = Color3.fromRGB(244, 246, 250),
	},
}

local activeZombies: { [string]: ZombieRuntime } = {}
local grenadeFXRemote: RemoteEvent? = nil
local waveClearedCallback: ((number) -> ())? = nil
local rng = Random.new()
local loopStarted = false
local generation = 0

local currentWave = 0
local waveTotalCount = 0
local waveSpawnedCount = 0
local waveKilledCount = 0
local nextSpawnClock = 0
local zombieIdCounter = 0

local function attachWeldedPart(
	parentModel: Model,
	anchor: BasePart,
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	offset: CFrame
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CFrame = anchor.CFrame * offset
	part.Parent = parentModel

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = anchor
	weld.Part1 = part
	weld.Parent = part
	return part
end

-- Transformation d'un zombie tué en "Floko en Nike Tech" !
local function spawnFlokoNikeTech(spawnCF: CFrame): ()
	local palette = FlokoPalettes[rng:NextInteger(1, #FlokoPalettes)]

	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = Color3.fromRGB(212, 174, 142)
	desc.TorsoColor = palette.Hoodie
	desc.LeftArmColor = palette.Hoodie
	desc.RightArmColor = palette.Hoodie
	desc.LeftLegColor = palette.Pants
	desc.RightLegColor = palette.Pants

	local ok, created = pcall(function()
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)

	local flokoModel: Model
	if ok and created ~= nil and (created :: Instance):IsA("Model") then
		flokoModel = created :: Model
	else
		flokoModel = Instance.new("Model")
		local fallbackTorso = Instance.new("Part")
		fallbackTorso.Name = "UpperTorso"
		fallbackTorso.Size = Vector3.new(2, 2, 1)
		fallbackTorso.Color = palette.Hoodie
		fallbackTorso.Material = Enum.Material.Fabric
		fallbackTorso.Parent = flokoModel
		local fallbackHead = Instance.new("Part")
		fallbackHead.Name = "Head"
		fallbackHead.Size = Vector3.new(1.2, 1.2, 1.2)
		fallbackHead.Color = Color3.fromRGB(212, 174, 142)
		fallbackHead.CFrame = fallbackTorso.CFrame * CFrame.new(0, 1.6, 0)
		fallbackHead.Parent = flokoModel
		flokoModel.PrimaryPart = fallbackTorso
	end

	flokoModel.Name = "Floko_NikeTech"
	local defaultHealth = flokoModel:FindFirstChild("Health")
	if defaultHealth ~= nil then
		defaultHealth:Destroy()
	end

	-- Supprimer le Humanoid pour figer la figurine Floko proprement sans collision
	local hum = flokoModel:FindFirstChildOfClass("Humanoid")
	if hum ~= nil then
		hum:Destroy()
	end

	flokoModel.Parent = flokoStatuesFolder
	local uprightPos = Vector3.new(spawnCF.Position.X, math.max(3.1, spawnCF.Position.Y), spawnCF.Position.Z)
	local lookFlat = Vector3.new(spawnCF.LookVector.X, 0, spawnCF.LookVector.Z)
	local uprightCF = if lookFlat.Magnitude > 0.05
		then CFrame.lookAt(uprightPos, uprightPos + lookFlat)
		else CFrame.new(uprightPos)
	flokoModel:PivotTo(uprightCF)

	-- Ancrer et désactiver les collisions sur toutes les pièces pour ne jamais bloquer le combat
	for _, descPart in flokoModel:GetDescendants() do
		if descPart:IsA("BasePart") then
			descPart.Anchored = true
			descPart.CanCollide = false
			descPart.CanQuery = false
			descPart.CanTouch = false
		end
	end

	local torso = flokoModel:FindFirstChild("UpperTorso") or flokoModel:FindFirstChild("Torso")
	local lowerTorso = flokoModel:FindFirstChild("LowerTorso") or torso
	local head = flokoModel:FindFirstChild("Head")
	local rightLeg = flokoModel:FindFirstChild("RightUpperLeg") or flokoModel:FindFirstChild("Right Leg")
	local leftFoot = flokoModel:FindFirstChild("LeftFoot") or flokoModel:FindFirstChild("Left Leg")
	local rightFoot = flokoModel:FindFirstChild("RightFoot") or flokoModel:FindFirstChild("Right Leg")

	local function addAnchoredPiece(anchor: BasePart, name: string, size: Vector3, color: Color3, mat: Enum.Material, offset: CFrame): ()
		local p = attachWeldedPart(flokoModel, anchor, name, size, color, mat, offset)
		p.Anchored = true
	end

	if torso ~= nil and torso:IsA("BasePart") then
		addAnchoredPiece(torso, "TechZip", Vector3.new(0.07, 1.15, 0.06), palette.Tape, Enum.Material.SmoothPlastic, CFrame.new(0, -0.05, -0.51))
		addAnchoredPiece(torso, "TechChevron_L", Vector3.new(0.92, 0.09, 0.06), palette.Tape, Enum.Material.SmoothPlastic, CFrame.new(-0.36, 0.12, -0.52) * CFrame.Angles(0, 0, math.rad(-26)))
		addAnchoredPiece(torso, "TechChevron_R", Vector3.new(0.92, 0.09, 0.06), palette.Tape, Enum.Material.SmoothPlastic, CFrame.new(0.36, 0.12, -0.52) * CFrame.Angles(0, 0, math.rad(26)))
		addAnchoredPiece(torso, "TechCrest", Vector3.new(0.24, 0.07, 0.04), Color3.fromRGB(255, 255, 255), Enum.Material.SmoothPlastic, CFrame.new(0.46, 0.34, -0.52) * CFrame.Angles(0, 0, math.rad(14)))
		addAnchoredPiece(torso, "TechHood", Vector3.new(1.18, 0.56, 0.54), palette.Hoodie, Enum.Material.Fabric, CFrame.new(0, 0.62, 0.34) * CFrame.Angles(math.rad(-18), 0, 0))
	end
	if lowerTorso ~= nil and lowerTorso:IsA("BasePart") then
		addAnchoredPiece(lowerTorso, "TechZipLower", Vector3.new(0.07, 0.45, 0.06), palette.Tape, Enum.Material.SmoothPlastic, CFrame.new(0, 0.05, -0.51))
	end
	if rightLeg ~= nil and rightLeg:IsA("BasePart") then
		addAnchoredPiece(rightLeg, "TechLegPocket", Vector3.new(0.08, 0.82, 0.30), palette.Tape, Enum.Material.SmoothPlastic, CFrame.new(0.46, -0.05, 0))
	end
	for idx, foot in { leftFoot, rightFoot } do
		if foot ~= nil and foot:IsA("BasePart") then
			local yOff = if foot.Name == "LeftFoot" or foot.Name == "RightFoot" then -0.05 else -0.82
			addAnchoredPiece(foot, "SneakerBody_" .. tostring(idx), Vector3.new(0.98, 0.34, 1.15), palette.Shoes, Enum.Material.Leather, CFrame.new(0, yOff, -0.06))
			addAnchoredPiece(foot, "SneakerSole_" .. tostring(idx), Vector3.new(1.02, 0.14, 1.20), Color3.fromRGB(252, 252, 255), Enum.Material.SmoothPlastic, CFrame.new(0, yOff - 0.16, -0.06))
		end
	end
	if head ~= nil and head:IsA("BasePart") then
		addAnchoredPiece(head, "SkiMask", Vector3.new(1.24, 1.24, 1.24), Color3.fromRGB(20, 22, 26), Enum.Material.Fabric, CFrame.identity)
		addAnchoredPiece(head, "SkiMask_Eyes", Vector3.new(0.84, 0.24, 0.12), Color3.fromRGB(204, 166, 134), Enum.Material.SmoothPlastic, CFrame.new(0, 0.10, -0.58))
		addAnchoredPiece(head, "FlokoShades", Vector3.new(0.90, 0.22, 0.12), Color3.fromRGB(228, 168, 52), Enum.Material.Neon, CFrame.new(0, 0.11, -0.63))

		local billboard = Instance.new("BillboardGui")
		billboard.Name = "FlokoTag"
		billboard.Size = UDim2.fromOffset(170, 34)
		billboard.StudsOffset = Vector3.new(0, 2.3, 0)
		billboard.AlwaysOnTop = false
		billboard.MaxDistance = 65
		billboard.Adornee = head
		billboard.Parent = flokoModel

		local tagLbl = Instance.new("TextLabel")
		tagLbl.Size = UDim2.fromScale(1, 1)
		tagLbl.BackgroundColor3 = Color3.fromRGB(13, 15, 13)
		tagLbl.BackgroundTransparency = 0.25
		tagLbl.BorderSizePixel = 0
		tagLbl.Font = Enum.Font.Oswald
		tagLbl.TextSize = 18
		tagLbl.TextColor3 = Color3.fromRGB(228, 168, 52)
		tagLbl.Text = "FLOKO // NIKE TECH"
		tagLbl.Parent = billboard
	end

	task.delay(3.5, function()
		if flokoModel.Parent ~= nil then
			flokoModel:Destroy()
		end
	end)
end

local function buildZombieRig(zombieId: string, maxHp: number): Model
	local skinColor = Color3.fromRGB(116, 146, 94)
	local shirtColor = Color3.fromRGB(44, 52, 42)
	local pantsColor = Color3.fromRGB(32, 34, 38)

	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = skinColor
	desc.TorsoColor = shirtColor
	desc.LeftArmColor = skinColor
	desc.RightArmColor = skinColor
	desc.LeftLegColor = pantsColor
	desc.RightLegColor = pantsColor

	local ok, created = pcall(function()
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)

	local model: Model
	if ok and created ~= nil and (created :: Instance):IsA("Model") then
		model = created :: Model
		model.Name = "Zombie_" .. zombieId
	else
		model = Instance.new("Model")
		model.Name = "Zombie_" .. zombieId
		local hrp = Instance.new("Part")
		hrp.Name = "HumanoidRootPart"
		hrp.Size = Vector3.new(2, 2, 1)
		hrp.Transparency = 1
		hrp.CanCollide = false
		hrp.Parent = model

		local torso = attachWeldedPart(model, hrp, "Torso", Vector3.new(2, 2, 1), shirtColor, Enum.Material.Fabric, CFrame.identity)
		attachWeldedPart(model, torso, "Head", Vector3.new(1.2, 1.2, 1.2), skinColor, Enum.Material.SmoothPlastic, CFrame.new(0, 1.6, 0))
		attachWeldedPart(model, torso, "Left Arm", Vector3.new(0.85, 2, 0.85), skinColor, Enum.Material.SmoothPlastic, CFrame.new(-1.45, 0.35, -0.75) * CFrame.Angles(math.rad(82), 0, 0))
		attachWeldedPart(model, torso, "Right Arm", Vector3.new(0.85, 2, 0.85), skinColor, Enum.Material.SmoothPlastic, CFrame.new(1.45, 0.35, -0.75) * CFrame.Angles(math.rad(82), 0, 0))

		local hum = Instance.new("Humanoid")
		hum.HipHeight = 2
		hum.Parent = model
		model.PrimaryPart = hrp
	end

	local defaultHealth = model:FindFirstChild("Health")
	if defaultHealth ~= nil then
		defaultHealth:Destroy()
	end

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid ~= nil then
		humanoid.MaxHealth = maxHp
		humanoid.Health = maxHp
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.BreakJointsOnDeath = false
	end

	-- Yeux brillants zombie + griffes sombres
	local head = model:FindFirstChild("Head")
	if head ~= nil and head:IsA("BasePart") then
		local eyeColor = if currentWave >= 5 then Color3.fromRGB(255, 68, 52) else Color3.fromRGB(185, 255, 85)
		attachWeldedPart(model, head, "ZombieEye_L", Vector3.new(0.18, 0.14, 0.10), eyeColor, Enum.Material.Neon, CFrame.new(-0.22, 0.14, -0.58))
		attachWeldedPart(model, head, "ZombieEye_R", Vector3.new(0.18, 0.14, 0.10), eyeColor, Enum.Material.Neon, CFrame.new(0.22, 0.14, -0.58))
	end

	return model
end

local function spawnOneZombie(): ()
	zombieIdCounter += 1
	local zombieId = "zombie_" .. tostring(zombieIdCounter)
	local cfg = GameConfig.Zombies
	local maxHp = cfg.BaseHealth + (currentWave - 1) * cfg.HealthPerWave
	local moveSpeed = math.min(cfg.MaxSpeed, cfg.BaseSpeed + (currentWave - 1) * cfg.SpeedPerWave)

	local model = buildZombieRig(zombieId, maxHp)
	model:SetAttribute("IsBot", true)
	model:SetAttribute("IsZombie", true)
	model:SetAttribute("ParticipantId", zombieId)
	model:SetAttribute("BotDisplayName", "ZOMBIE")
	model:SetAttribute("Team", "Zombie")
	model:SetAttribute("LastDamagedClock", 0)
	model:SetAttribute("EliminationRecorded", false)

	local spawnCF = SpawnManager.GetBestSpawnCFrame("Zombie", "ZOMBIES", nil)
	model.Parent = zombiesFolder
	model:PivotTo(spawnCF)

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local rootPart = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	local headPart = model:FindFirstChild("Head") :: BasePart?
	if humanoid == nil or rootPart == nil then
		model:Destroy()
		return
	end
	humanoid.WalkSpeed = moveSpeed

	local runtime: ZombieRuntime = {
		Id = zombieId,
		Model = model,
		Humanoid = humanoid,
		RootPart = rootPart,
		HeadPart = headPart,
		LastAttackClock = 0,
		FlashedUntilClock = 0,
		Waypoints = {},
		WaypointIndex = 1,
		NextPathClock = 0,
		IsComputingPath = false,
		LastCheckPos = rootPart.Position,
		StuckTimer = 0,
		IsDead = false,
	}
	activeZombies[zombieId] = runtime
	waveSpawnedCount += 1

	local capturedGen = generation
	humanoid.Died:Connect(function()
		if runtime.IsDead or capturedGen ~= generation then
			return
		end
		runtime.IsDead = true
		activeZombies[zombieId] = nil
		waveKilledCount += 1
		MatchRegistry.ZombiesRemaining = math.max(0, waveTotalCount - waveKilledCount)

		local deathCF = rootPart.CFrame
		if model.Parent ~= nil then
			model:Destroy()
		end

		if grenadeFXRemote ~= nil then
			grenadeFXRemote:FireAllClients("FlokoTransform", deathCF.Position, 8, 0)
		end
		spawnFlokoNikeTech(deathCF)

		if waveKilledCount >= waveTotalCount and MatchRegistry.Phase == "InProgress" then
			if waveClearedCallback ~= nil then
				task.spawn(waveClearedCallback, currentWave)
			end
		end
	end)
end

local function findNearestAlivePlayer(fromPos: Vector3): (Model?, BasePart?)
	local bestChar: Model? = nil
	local bestRoot: BasePart? = nil
	local bestDist = math.huge

	for _, player in Players:GetPlayers() do
		local char = player.Character
		if char ~= nil then
			local hum = char:FindFirstChildOfClass("Humanoid")
			local hrp = char:FindFirstChild("HumanoidRootPart")
			if hum ~= nil and hum.Health > 0 and hrp ~= nil and hrp:IsA("BasePart") then
				local dist = (hrp.Position - fromPos).Magnitude
				if dist < bestDist then
					bestDist = dist
					bestChar = char
					bestRoot = hrp
				end
			end
		end
	end

	return bestChar, bestRoot
end

local function hasDirectPathSight(zombieModel: Model, fromPos: Vector3, toPos: Vector3): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	local ignore: { Instance } = { zombieModel, zombiesFolder, flokoStatuesFolder }
	for _, player in Players:GetPlayers() do
		if player.Character ~= nil then
			table.insert(ignore, player.Character)
		end
	end
	params.FilterDescendantsInstances = ignore

	local delta = toPos - fromPos
	if delta.Magnitude < 1 then
		return true
	end
	return Workspace:Raycast(fromPos, delta, params) == nil
end

local function computePathAsync(zombie: ZombieRuntime, destination: Vector3): ()
	if zombie.IsComputingPath or zombie.IsDead then
		return
	end
	zombie.IsComputingPath = true
	local startPos = zombie.RootPart.Position

	task.spawn(function()
		local path = PathfindingService:CreatePath({
			AgentRadius = 2.0,
			AgentHeight = 5.0,
			AgentCanJump = true,
			WaypointSpacing = 6,
		})
		local ok = pcall(function()
			path:ComputeAsync(startPos, destination)
		end)
		zombie.IsComputingPath = false

		if ok and path.Status == Enum.PathStatus.Success and not zombie.IsDead then
			zombie.Waypoints = path:GetWaypoints()
			zombie.WaypointIndex = 2
		else
			zombie.Waypoints = {}
			zombie.WaypointIndex = 1
		end
	end)
end

local function stepZombie(zombie: ZombieRuntime, now: number, dt: number): ()
	if zombie.IsDead or zombie.Humanoid.Health <= 0 then
		return
	end
	if MatchRegistry.Phase ~= "InProgress" or MatchRegistry.Mode ~= "ZOMBIES" then
		zombie.Humanoid:Move(Vector3.zero)
		return
	end

	if now < zombie.FlashedUntilClock then
		zombie.Humanoid.WalkSpeed = 4
		zombie.Humanoid:Move(zombie.RootPart.CFrame.RightVector * 0.4)
		return
	end

	local cfg = GameConfig.Zombies
	zombie.Humanoid.WalkSpeed = math.min(cfg.MaxSpeed, cfg.BaseSpeed + (currentWave - 1) * cfg.SpeedPerWave)

	local targetChar, targetRoot = findNearestAlivePlayer(zombie.RootPart.Position)
	local playerDist = if targetRoot ~= nil then (targetRoot.Position - zombie.RootPart.Position).Magnitude else math.huge

	-- Priorité : attaquer un joueur très proche (<= 17 studs), sinon foncer détruire le Tasty Crousty !
	local attackTasty = TastyCroustyManager.IsActive() and (targetRoot == nil or playerDist > 17)
	local goalPosition: Vector3
	if attackTasty then
		goalPosition = TastyCroustyManager.GetCenterPosition() + Vector3.new(0, 2, 0)
		local tastyCfg = GameConfig.TastyCrousty
		local planarDist = (
			Vector3.new(goalPosition.X, 0, goalPosition.Z)
			- Vector3.new(zombie.RootPart.Position.X, 0, zombie.RootPart.Position.Z)
		).Magnitude

		if planarDist <= tastyCfg.FlokoAttackRange then
			zombie.Humanoid:Move(Vector3.zero)
			if (now - zombie.LastAttackClock) >= cfg.AttackCooldown then
				zombie.LastAttackClock = now
				if grenadeFXRemote ~= nil then
					grenadeFXRemote:FireAllClients("ZombieSwipe", zombie.RootPart.Position, 0, 0)
				end
				TastyCroustyManager.ApplyFlokoDamage(tastyCfg.FlokoBaseDamage + math.max(0, currentWave - 1) * 3)
			end
			return
		end
	elseif targetChar ~= nil and targetRoot ~= nil then
		goalPosition = targetRoot.Position
		if playerDist <= cfg.AttackRange and (now - zombie.LastAttackClock) >= cfg.AttackCooldown then
			zombie.LastAttackClock = now
			if grenadeFXRemote ~= nil then
				grenadeFXRemote:FireAllClients("ZombieSwipe", zombie.RootPart.Position, 0, 0)
			end
			MatchRegistry.ApplyDamage(zombie.Model, targetChar, cfg.AttackDamage, "ZOMBIE_CLAW", false)
		end
	else
		zombie.Humanoid:Move(Vector3.zero)
		return
	end

	local dist = (goalPosition - zombie.RootPart.Position).Magnitude

	-- Déplacement : direct à courte portée si ligne de vue libre, sinon Pathfinding
	if dist <= 26 and hasDirectPathSight(zombie.Model, zombie.RootPart.Position + Vector3.new(0, 2, 0), goalPosition + Vector3.new(0, 2, 0)) then
		zombie.Humanoid:MoveTo(goalPosition)
		return
	end

	if (zombie.RootPart.Position - zombie.LastCheckPos).Magnitude < 1.0 then
		zombie.StuckTimer += dt
		if zombie.StuckTimer > 2.0 then
			zombie.StuckTimer = 0
			zombie.Humanoid.Jump = true
			zombie.NextPathClock = 0
		end
	else
		zombie.StuckTimer = 0
		zombie.LastCheckPos = zombie.RootPart.Position
	end

	if now >= zombie.NextPathClock or zombie.WaypointIndex > #zombie.Waypoints then
		zombie.NextPathClock = now + 1.25
		computePathAsync(zombie, goalPosition)
	end

	local wp = zombie.Waypoints[zombie.WaypointIndex]
	if wp ~= nil then
		if wp.Action == Enum.PathWaypointAction.Jump then
			zombie.Humanoid.Jump = true
		end
		zombie.Humanoid:MoveTo(wp.Position)
		if (Vector3.new(wp.Position.X, 0, wp.Position.Z) - Vector3.new(zombie.RootPart.Position.X, 0, zombie.RootPart.Position.Z)).Magnitude < 4.2 then
			zombie.WaypointIndex += 1
		end
	else
		zombie.Humanoid:MoveTo(goalPosition)
	end
end

function ZombieManager.Init(fxRemote: RemoteEvent, onWaveCleared: (number) -> ()): ()
	grenadeFXRemote = fxRemote
	waveClearedCallback = onWaveCleared

	if not loopStarted then
		loopStarted = true
		task.spawn(function()
			local lastClock = os.clock()
			while true do
				local now = os.clock()
				local dt = math.clamp(now - lastClock, 0.01, 0.25)
				lastClock = now

				if MatchRegistry.Mode == "ZOMBIES" and MatchRegistry.Phase == "InProgress" then
					-- Fait apparaître les zombies restants de la manche jusqu'au plafond simultané
					if waveSpawnedCount < waveTotalCount and now >= nextSpawnClock then
						local aliveCount = 0
						for _ in activeZombies do
							aliveCount += 1
						end
						if aliveCount < GameConfig.Zombies.MaxConcurrentAlive then
							nextSpawnClock = now + 0.65
							spawnOneZombie()
						end
					end

					for _, zombie in activeZombies do
						stepZombie(zombie, now, dt)
					end
				end

				task.wait(0.08)
			end
		end)
	end
end

function ZombieManager.ClearAll(): ()
	generation += 1
	currentWave = 0
	waveTotalCount = 0
	waveSpawnedCount = 0
	waveKilledCount = 0
	for _, z in activeZombies do
		if z.Model.Parent ~= nil then
			z.Model:Destroy()
		end
	end
	table.clear(activeZombies)
	zombiesFolder:ClearAllChildren()
	flokoStatuesFolder:ClearAllChildren()
end

function ZombieManager.StartWave(waveNum: number): ()
	currentWave = waveNum
	local cfg = GameConfig.Zombies
	local playerBonus = math.max(0, #Players:GetPlayers() - 1) * 3
	waveTotalCount = cfg.BaseCount + (waveNum - 1) * cfg.CountPerWave + playerBonus
	waveSpawnedCount = 0
	waveKilledCount = 0
	nextSpawnClock = os.clock() + 0.4

	MatchRegistry.ZombieWave = waveNum
	MatchRegistry.ZombiesRemaining = waveTotalCount
	MatchRegistry.WaveIntermission = 0

	if grenadeFXRemote ~= nil then
		grenadeFXRemote:FireAllClients("WaveStart", Vector3.zero, waveNum, 0)
	end
end

function ZombieManager.ApplyFlashbang(flashPos: Vector3, radius: number, duration: number): ()
	local now = os.clock()
	for _, zombie in activeZombies do
		if not zombie.IsDead then
			local dist = (zombie.RootPart.Position - flashPos).Magnitude
			if dist <= radius then
				zombie.FlashedUntilClock = math.max(zombie.FlashedUntilClock, now + duration)
			end
		end
	end
end

function ZombieManager.GetAliveModels(): { Model }
	local list: { Model } = {}
	for _, zombie in activeZombies do
		if not zombie.IsDead and zombie.Humanoid.Health > 0 then
			table.insert(list, zombie.Model)
		end
	end
	return list
end

return ZombieManager
