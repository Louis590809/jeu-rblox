--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

type GameMode = GameConfig.GameMode
type TeamId = GameConfig.TeamId

local SpawnManager = {}

local spawnsFolder: Folder? = nil
local botModelsProvider: (() -> { Model })? = nil
local rng = Random.new()

function SpawnManager.Init(folder: Folder, getBotModels: () -> { Model }): ()
	spawnsFolder = folder
	botModelsProvider = getBotModels
end

local function getAliveEnemyPositions(myTeam: TeamId, mode: GameMode, excludeModel: Model?): { Vector3 }
	local positions: { Vector3 } = {}

	local function considerCharacter(character: Model?): ()
		if character == nil or character == excludeModel then
			return
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local root = character:FindFirstChild("HumanoidRootPart")
		if humanoid == nil or humanoid.Health <= 0 or root == nil or not root:IsA("BasePart") then
			return
		end

		if mode == "TDM" or mode == "ZOMBIES" then
			local otherTeam = character:GetAttribute("Team")
			if otherTeam == myTeam then
				return
			end
		end

		table.insert(positions, root.Position)
	end

	for _, player in Players:GetPlayers() do
		considerCharacter(player.Character)
	end

	if botModelsProvider ~= nil then
		for _, botModel in botModelsProvider() do
			considerCharacter(botModel)
		end
	end

	return positions
end

local function hasDirectLineOfSight(fromPos: Vector3, toPos: Vector3): boolean
	local origin = fromPos + Vector3.new(0, 3.2, 0)
	local target = toPos + Vector3.new(0, 2.5, 0)
	local delta = target - origin
	if delta.Magnitude < 1 then
		return true
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local mapFolder = Workspace:FindFirstChild("Map")
	if mapFolder ~= nil then
		params.FilterDescendantsInstances = { mapFolder }
	else
		return false
	end

	local hit = Workspace:Raycast(origin, delta, params)
	return hit == nil
end

function SpawnManager.GetBestSpawnCFrame(team: TeamId, mode: GameMode, excludeModel: Model?): CFrame
	if spawnsFolder == nil then
		return CFrame.new(0, 5, 0)
	end

	local allSpawns: { BasePart } = {}
	local teamSpawns: { BasePart } = {}

	for _, child in spawnsFolder:GetChildren() do
		if child:IsA("BasePart") then
			table.insert(allSpawns, child)
			local tag = child:GetAttribute("SpawnTeam")
			if (mode == "TDM" or mode == "ZOMBIES") and tag == team then
				table.insert(teamSpawns, child)
			end
		end
	end

	local candidates = if (#teamSpawns > 0 and (mode == "TDM" or mode == "ZOMBIES")) then teamSpawns else allSpawns
	if #candidates == 0 then
		return CFrame.new(0, 5, 0)
	end

	local enemyPositions = getAliveEnemyPositions(team, mode, excludeModel)

	local bestSpawn = candidates[1]
	local bestScore = -math.huge

	local function evaluatePool(pool: { BasePart }): (BasePart, number)
		local topPart = pool[1]
		local topScore = -math.huge

		for _, spawnPart in pool do
			local score = rng:NextNumber(0, 12)
			local spawnPos = spawnPart.Position

			if #enemyPositions > 0 then
				local minDist = math.huge
				local visibleEnemies = 0

				for _, enemyPos in enemyPositions do
					local dist = (enemyPos - spawnPos).Magnitude
					if dist < minDist then
						minDist = dist
					end
					if dist < 95 and hasDirectLineOfSight(spawnPos, enemyPos) then
						visibleEnemies += 1
					end
				end

				-- Score maximal entre 45 et 90 studs, forte pénalité si ennemi collé ou en ligne de vue
				score += math.clamp(minDist, 0, 90)
				if minDist < 24 then
					score -= 120
				end
				score -= visibleEnemies * 85
			end

			if score > topScore then
				topScore = score
				topPart = spawnPart
			end
		end

		return topPart, topScore
	end

	bestSpawn, bestScore = evaluatePool(candidates)

	-- Flip de spawn style CoD : si tous les spawns d'équipe sont campés, bascule vers le meilleur spawn libre
	if mode == "TDM" and bestScore < -20 and #allSpawns > #candidates then
		local fallbackSpawn, fallbackScore = evaluatePool(allSpawns)
		if fallbackScore > bestScore + 25 then
			bestSpawn = fallbackSpawn
		end
	end

	local pos = bestSpawn.Position + Vector3.new(0, 2.5, 0)
	local lookTarget = Vector3.new(0, pos.Y, 0)
	if (lookTarget - pos).Magnitude < 1 then
		return CFrame.new(pos)
	end
	return CFrame.lookAt(pos, lookTarget)
end

function SpawnManager.ApplySpawnProtection(character: Model, duration: number): ()
	character:SetAttribute("SpawnProtected", true)
	local token = (character:GetAttribute("SpawnProtectionToken") :: number? or 0) + 1
	character:SetAttribute("SpawnProtectionToken", token)

	task.delay(duration, function()
		if character.Parent ~= nil and character:GetAttribute("SpawnProtectionToken") == token then
			character:SetAttribute("SpawnProtected", false)
		end
	end)
end

return SpawnManager
