--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)
local MatchRegistry = require(script.Parent.MatchRegistry)

type GrenadeId = WeaponConfig.GrenadeId
type CombatFeedbackPayload = WeaponConfig.CombatFeedbackPayload

local GrenadeServer = {}

local grenadesFolder: Folder = (function(): Folder
	local existing = Workspace:FindFirstChild("ActiveGrenades")
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "ActiveGrenades"
	created.Parent = Workspace
	return created
end)()

local flashHandler: ((Vector3, number, number) -> ())? = nil

function GrenadeServer.RegisterFlashHandler(handler: (Vector3, number, number) -> ()): ()
	flashHandler = handler
end

local function findTargetHumanoidModel(hitInstance: Instance): Model?
	local current: Instance? = hitInstance
	while current ~= nil and current ~= Workspace do
		if current:IsA("Model") and current:FindFirstChildOfClass("Humanoid") ~= nil then
			return current
		end
		current = current.Parent
	end
	return nil
end

local function hasExplosionLineOfSight(origin: Vector3, targetPos: Vector3, ignoreInstances: { Instance }): boolean
	local delta = targetPos - origin
	if delta.Magnitude < 1.5 then
		return true
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	params.FilterDescendantsInstances = ignoreInstances

	local hit = Workspace:Raycast(origin, delta, params)
	return hit == nil
end

local function collectAllCombatantModels(): { Model }
	local models: { Model } = {}
	for _, player in Players:GetPlayers() do
		if player.Character ~= nil then
			table.insert(models, player.Character)
		end
	end
	local botsFolder = Workspace:FindFirstChild("Bots")
	if botsFolder ~= nil then
		for _, bot in botsFolder:GetChildren() do
			if bot:IsA("Model") then
				table.insert(models, bot)
			end
		end
	end
	return models
end

local function detonateGrenade(
	throwerPlayer: Player,
	throwerModel: Model,
	grenadeId: GrenadeId,
	position: Vector3,
	grenadePart: BasePart,
	grenadeFXRemote: RemoteEvent,
	combatFeedbackRemote: RemoteEvent
): ()
	if grenadePart.Parent ~= nil then
		grenadePart:Destroy()
	end

	if MatchRegistry.Phase ~= "InProgress" then
		return
	end

	local stats = WeaponConfig.Grenades[grenadeId]
	local effectKind = if stats.FlashDuration > 0 then "Flash" else "Explosion"
	grenadeFXRemote:FireAllClients(effectKind, position, stats.Radius, stats.FlashDuration)

	if stats.FlashDuration > 0 and flashHandler ~= nil then
		flashHandler(position, stats.Radius, stats.FlashDuration)
	end

	local allCombatants = collectAllCombatantModels()
	local ignoreForLos: { Instance } = { grenadesFolder }
	local fxFolder = Workspace:FindFirstChild("FPS_ClientFX")
	if fxFolder ~= nil then
		table.insert(ignoreForLos, fxFolder)
	end
	for _, m in allCombatants do
		table.insert(ignoreForLos, m)
	end

	for _, victimModel in allCombatants do
		local hum = victimModel:FindFirstChildOfClass("Humanoid")
		local hrp = victimModel:FindFirstChild("HumanoidRootPart")
		if hum ~= nil and hum.Health > 0 and hrp ~= nil and hrp:IsA("BasePart") then
			local dist = (hrp.Position - position).Magnitude
			if dist <= stats.Radius and hasExplosionLineOfSight(position + Vector3.new(0, 0.5, 0), hrp.Position, ignoreForLos) then
				local falloff = math.clamp(1 - (dist / stats.Radius) * 0.72, 0.2, 1)
				local dmg = math.max(1, math.round(stats.Damage * falloff))
				if stats.FlashDuration > 0 and dist > 9 then
					dmg = 0
				end

				if dmg > 0 then
					local hitApplied, wasEliminated, finalDmg =
						MatchRegistry.ApplyDamage(throwerModel, victimModel, dmg, grenadeId, false)
					if hitApplied and throwerPlayer.Parent == Players then
						local feedback: CombatFeedbackPayload = {
							Kind = if wasEliminated then "Kill" else "Hit",
							IsHeadshot = false,
							Damage = finalDmg,
							VictimName = MatchRegistry.GetDisplayNameFromModel(victimModel),
						}
						combatFeedbackRemote:FireClient(throwerPlayer, feedback)
					end
				end
			end
		end
	end
end

function GrenadeServer.SpawnThrownGrenade(
	throwerPlayer: Player,
	throwerModel: Model,
	grenadeId: GrenadeId,
	origin: Vector3,
	direction: Vector3,
	cookedSeconds: number,
	grenadeFXRemote: RemoteEvent,
	combatFeedbackRemote: RemoteEvent
): ()
	local stats = WeaponConfig.Grenades[grenadeId]
	local safeCooked = math.clamp(cookedSeconds, 0, math.max(0, stats.FuseTime - 0.12))
	local remainingFuse = math.max(0.12, stats.FuseTime - safeCooked)

	local body = Instance.new("Part")
	body.Name = "Grenade_" .. grenadeId
	body.Shape = Enum.PartType.Ball
	body.Size = Vector3.new(0.62, 0.62, 0.62)
	body.Color = stats.Color
	body.Material = Enum.Material.Metal
	body.CanCollide = true
	body.CustomPhysicalProperties = PhysicalProperties.new(1.5, 0.6, 0.35, 1, 1)
	body.CFrame = CFrame.new(origin + direction.Unit * 1.4)
	body.Parent = grenadesFolder

	-- Bande lumineuse pour repérer facilement la grenade en vol/au sol
	local beacon = Instance.new("PointLight")
	beacon.Color = if grenadeId == "FLASH"
		then Color3.fromRGB(220, 235, 255)
		elseif stats.Sticky then Color3.fromRGB(255, 65, 55)
		else Color3.fromRGB(255, 165, 55)
	beacon.Range = 9
	beacon.Brightness = 1.6
	beacon.Parent = body

	-- Empêche la collision immédiate avec le lanceur
	for _, desc in throwerModel:GetDescendants() do
		if desc:IsA("BasePart") then
			local noCol = Instance.new("NoCollisionConstraint")
			noCol.Part0 = body
			noCol.Part1 = desc
			noCol.Parent = body
		end
	end

	body:SetNetworkOwner(nil)
	body.AssemblyLinearVelocity = direction.Unit * stats.ThrowSpeed + Vector3.new(0, 11, 0)

	local hasStuck = false
	if stats.Sticky then
		body.Touched:Connect(function(hitPart: BasePart)
			if hasStuck or body.Parent == nil then
				return
			end
			if hitPart:IsDescendantOf(throwerModel) or hitPart:IsDescendantOf(grenadesFolder) then
				return
			end
			local fx = Workspace:FindFirstChild("FPS_ClientFX")
			if fx ~= nil and hitPart:IsDescendantOf(fx) then
				return
			end
			if not hitPart.CanCollide and findTargetHumanoidModel(hitPart) == nil then
				return
			end

			hasStuck = true
			body.CanCollide = false
			body.AssemblyLinearVelocity = Vector3.zero
			body.AssemblyAngularVelocity = Vector3.zero
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = hitPart
			weld.Part1 = body
			weld.Parent = body
			grenadeFXRemote:FireAllClients("Beep", body.Position, 0, 0)
		end)
	end

	task.delay(remainingFuse, function()
		if body.Parent ~= nil then
			local finalPos = body.Position
			detonateGrenade(throwerPlayer, throwerModel, grenadeId, finalPos, body, grenadeFXRemote, combatFeedbackRemote)
		end
	end)
end

function GrenadeServer.ClearAll(): ()
	grenadesFolder:ClearAllChildren()
end

return GrenadeServer
