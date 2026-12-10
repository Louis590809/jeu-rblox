--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

type GameMode = GameConfig.GameMode
type BotDifficulty = GameConfig.BotDifficulty
type MatchPhase = GameConfig.MatchPhase
type TeamId = GameConfig.TeamId
type ScoreboardEntry = GameConfig.ScoreboardEntry

export type EliminationEvent = {
	KillerId: string?,
	KillerName: string,
	KillerTeam: TeamId,
	VictimId: string?,
	VictimName: string,
	VictimTeam: TeamId,
	WeaponId: string,
	IsHeadshot: boolean,
}

export type HitEvent = {
	AttackerModel: Model?,
	VictimModel: Model,
	Damage: number,
	WeaponId: string,
	IsHeadshot: boolean,
	WasEliminated: boolean,
}

export type EliminationListener = (event: EliminationEvent) -> ()
export type HitListener = (event: HitEvent) -> ()
export type WallBuyHandler = (player: Player, weaponId: string, cost: number, ammoCost: number) -> (boolean, string?)
export type AmmoDropHandler = (player: Player) -> boolean

local eliminationListeners: { EliminationListener } = {}
local hitListeners: { HitListener } = {}
local wallBuyHandler: WallBuyHandler? = nil
local ammoDropHandler: AmmoDropHandler? = nil

local MatchRegistry = {
	Phase = "ModeSelect" :: MatchPhase,
	Mode = "TDM" :: GameMode,
	Difficulty = "Regular" :: BotDifficulty,
	TotalCombatants = 10,
	TimeRemaining = 300,
	CountdownRemaining = 0,
	ZombieWave = 0,
	ZombiesRemaining = 0,
	WaveIntermission = 0,
	TeamScores = {
		TaskForce = 0,
		OpFor = 0,
	},
	WinnerText = "",
	WinnerTeam = "FFA" :: TeamId,
	MvpName = "",
	MvpKills = 0,
	Participants = {} :: { [string]: ScoreboardEntry },
}

function MatchRegistry.OnElimination(callback: EliminationListener): ()
	table.insert(eliminationListeners, callback)
end

function MatchRegistry.OnHit(callback: HitListener): ()
	table.insert(hitListeners, callback)
end

local zombiePointsByPlayer: { [Player]: number } = {}

local function getZombiePointsRemote(): RemoteEvent?
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if remotes == nil then
		return nil
	end
	local remote = remotes:FindFirstChild("ZombiePointsUpdate")
	if remote ~= nil and remote:IsA("RemoteEvent") then
		return remote
	end
	return nil
end

function MatchRegistry.GetZombiePoints(player: Player): number
	return zombiePointsByPlayer[player] or 0
end

function MatchRegistry.ResetZombiePoints(player: Player): ()
	local startPts = GameConfig.Zombies.StartingPoints
	zombiePointsByPlayer[player] = startPts
	local remote = getZombiePointsRemote()
	if remote ~= nil then
		remote:FireClient(player, { Points = startPts, Delta = 0, Reason = "SURVIE" })
	end
end

function MatchRegistry.ResetAllZombiePoints(): ()
	for _, player in Players:GetPlayers() do
		MatchRegistry.ResetZombiePoints(player)
	end
end

function MatchRegistry.AddZombiePoints(player: Player, amount: number, reason: string): ()
	local current = zombiePointsByPlayer[player] or GameConfig.Zombies.StartingPoints
	local nextPts = math.max(0, current + math.round(amount))
	zombiePointsByPlayer[player] = nextPts
	local remote = getZombiePointsRemote()
	if remote ~= nil then
		remote:FireClient(player, { Points = nextPts, Delta = math.round(amount), Reason = reason })
	end
end

function MatchRegistry.SpendZombiePoints(player: Player, cost: number, reason: string): boolean
	local current = zombiePointsByPlayer[player] or 0
	if current < cost then
		local remote = getZombiePointsRemote()
		if remote ~= nil then
			remote:FireClient(player, { Points = current, Delta = 0, Reason = "POINTS INSUFFISANTS" })
		end
		return false
	end
	local nextPts = current - cost
	zombiePointsByPlayer[player] = nextPts
	local remote = getZombiePointsRemote()
	if remote ~= nil then
		remote:FireClient(player, { Points = nextPts, Delta = -cost, Reason = reason })
	end
	return true
end

function MatchRegistry.ClearZombiePointsForPlayer(player: Player): ()
	zombiePointsByPlayer[player] = nil
end

function MatchRegistry.RegisterWallBuyHandler(handler: WallBuyHandler): ()
	wallBuyHandler = handler
end

function MatchRegistry.RegisterAmmoDropHandler(handler: AmmoDropHandler): ()
	ammoDropHandler = handler
end

function MatchRegistry.GrantAmmoDrop(player: Player): boolean
	if ammoDropHandler == nil then
		return false
	end
	return ammoDropHandler(player)
end

function MatchRegistry.RequestWallBuy(player: Player, weaponId: string, cost: number, ammoCost: number): (boolean, string?)
	if wallBuyHandler == nil then
		return false, nil
	end
	return wallBuyHandler(player, weaponId, cost, ammoCost)
end

function MatchRegistry.GetParticipantIdFromModel(model: Model): string?
	local player = Players:GetPlayerFromCharacter(model)
	if player ~= nil then
		return "player_" .. tostring(player.UserId)
	end
	local attrId = model:GetAttribute("ParticipantId")
	if typeof(attrId) == "string" then
		return attrId
	end
	return nil
end

function MatchRegistry.GetTeamFromModel(model: Model): TeamId
	local teamAttr = model:GetAttribute("Team")
	if teamAttr == "TaskForce" or teamAttr == "OpFor" or teamAttr == "FFA" or teamAttr == "Zombie" then
		return teamAttr
	end
	return "FFA"
end

function MatchRegistry.GetDisplayNameFromModel(model: Model): string
	local player = Players:GetPlayerFromCharacter(model)
	if player ~= nil then
		return player.DisplayName
	end
	local botName = model:GetAttribute("BotDisplayName")
	if typeof(botName) == "string" then
		return botName
	end
	return model.Name
end

function MatchRegistry.CanAttack(attackerModel: Model?, victimModel: Model): boolean
	if MatchRegistry.Phase ~= "InProgress" then
		return false
	end

	if attackerModel == victimModel then
		return false
	end

	if victimModel:GetAttribute("SpawnProtected") == true then
		return false
	end

	local victimHumanoid = victimModel:FindFirstChildOfClass("Humanoid")
	if victimHumanoid == nil or victimHumanoid.Health <= 0 then
		return false
	end

	if attackerModel ~= nil and (MatchRegistry.Mode == "TDM" or MatchRegistry.Mode == "ZOMBIES") then
		local attackerTeam = MatchRegistry.GetTeamFromModel(attackerModel)
		local victimTeam = MatchRegistry.GetTeamFromModel(victimModel)
		if attackerTeam == victimTeam and attackerTeam ~= "FFA" then
			return false
		end
	end

	return true
end

function MatchRegistry.NotifyElimination(event: EliminationEvent): ()
	for _, listener in eliminationListeners do
		task.spawn(listener, event)
	end
end

function MatchRegistry.ApplyDamage(
	attackerModel: Model?,
	victimModel: Model,
	damage: number,
	weaponId: string,
	isHeadshot: boolean
): (boolean, boolean, number)
	if not MatchRegistry.CanAttack(attackerModel, victimModel) then
		return false, false, 0
	end

	local victimHumanoid = victimModel:FindFirstChildOfClass("Humanoid")
	if victimHumanoid == nil or victimHumanoid.Health <= 0 then
		return false, false, 0
	end

	-- Tirer ou infliger des dégâts retire immédiatement la protection de spawn
	if attackerModel ~= nil and attackerModel:GetAttribute("SpawnProtected") == true then
		attackerModel:SetAttribute("SpawnProtected", false)
	end

	local finalDamage = math.max(1, math.round(damage))
	local healthBefore = victimHumanoid.Health

	victimModel:SetAttribute("LastDamagedClock", os.clock())
	if attackerModel ~= nil then
		local attackerId = MatchRegistry.GetParticipantIdFromModel(attackerModel)
		if attackerId ~= nil then
			victimHumanoid:SetAttribute("LastAttackerId", attackerId)
		end
		local attackerPlayer = Players:GetPlayerFromCharacter(attackerModel)
		if attackerPlayer ~= nil then
			victimHumanoid:SetAttribute("LastAttackerUserId", attackerPlayer.UserId)
		end
	end

	victimHumanoid:TakeDamage(finalDamage)
	local wasEliminated = (healthBefore > 0 and victimHumanoid.Health <= 0)

	for _, listener in hitListeners do
		task.spawn(listener, {
			AttackerModel = attackerModel,
			VictimModel = victimModel,
			Damage = finalDamage,
			WeaponId = weaponId,
			IsHeadshot = isHeadshot,
			WasEliminated = wasEliminated,
		})
	end

	if wasEliminated and victimModel:GetAttribute("EliminationRecorded") ~= true then
		victimModel:SetAttribute("EliminationRecorded", true)

		local killerId: string? = nil
		local killerName = "Zone"
		local killerTeam: TeamId = "FFA"
		if attackerModel ~= nil then
			killerId = MatchRegistry.GetParticipantIdFromModel(attackerModel)
			killerName = MatchRegistry.GetDisplayNameFromModel(attackerModel)
			killerTeam = MatchRegistry.GetTeamFromModel(attackerModel)
		end

		local victimId = MatchRegistry.GetParticipantIdFromModel(victimModel)
		local victimName = MatchRegistry.GetDisplayNameFromModel(victimModel)
		local victimTeam = MatchRegistry.GetTeamFromModel(victimModel)

		MatchRegistry.NotifyElimination({
			KillerId = killerId,
			KillerName = killerName,
			KillerTeam = killerTeam,
			VictimId = victimId,
			VictimName = victimName,
			VictimTeam = victimTeam,
			WeaponId = weaponId,
			IsHeadshot = isHeadshot,
		})
	end

	return true, wasEliminated, finalDamage
end

return MatchRegistry
