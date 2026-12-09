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

export type EliminationListener = (event: EliminationEvent) -> ()

local eliminationListeners: { EliminationListener } = {}

local MatchRegistry = {
	Phase = "ModeSelect" :: MatchPhase,
	Mode = "TDM" :: GameMode,
	Difficulty = "Regular" :: BotDifficulty,
	TotalCombatants = 10,
	TimeRemaining = 300,
	CountdownRemaining = 0,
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
	if teamAttr == "TaskForce" or teamAttr == "OpFor" or teamAttr == "FFA" then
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

	if attackerModel ~= nil and MatchRegistry.Mode == "TDM" then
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
