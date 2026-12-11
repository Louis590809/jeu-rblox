--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeamsService = game:GetService("Teams")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)
local ArenaBuilder = require(script.Parent.ArenaBuilder)
local BotManager = require(script.Parent.BotManager)
local GrenadeServer = require(script.Parent.GrenadeServer)
local MatchRegistry = require(script.Parent.MatchRegistry)
local ProgressionService = require(script.Parent.ProgressionService)
local SpawnManager = require(script.Parent.SpawnManager)
local TastyCroustyManager = require(script.Parent.TastyCroustyManager)
local WallBuyManager = require(script.Parent.WallBuyManager)
local ZombieManager = require(script.Parent.ZombieManager)

type GameMode = GameConfig.GameMode
type BotDifficulty = GameConfig.BotDifficulty
type TeamId = GameConfig.TeamId
type TeamPreference = GameConfig.TeamPreference
type LobbyTeamCountsPayload = GameConfig.LobbyTeamCountsPayload
type TeamSwitchFeedbackPayload = GameConfig.TeamSwitchFeedbackPayload
type MatchStatePayload = GameConfig.MatchStatePayload
type ScoreboardEntry = GameConfig.ScoreboardEntry
type KillFeedPayload = GameConfig.KillFeedPayload
type StartMatchPayload = GameConfig.StartMatchPayload
type WeaponId = WeaponConfig.WeaponId

Players.CharacterAutoLoads = false

local function ensureRemoteEvent(folder: Instance, name: string): RemoteEvent
	local existing = folder:FindFirstChild(name)
	if existing ~= nil and existing:IsA("RemoteEvent") then
		return existing
	end
	local created = Instance.new("RemoteEvent")
	created.Name = name
	created.Parent = folder
	return created
end

local remotesFolder: Instance = ReplicatedStorage:FindFirstChild("Remotes") or (function(): Folder
	local folder = Instance.new("Folder")
	folder.Name = "Remotes"
	folder.Parent = ReplicatedStorage
	return folder
end)()

local bulletFXRemote = ensureRemoteEvent(remotesFolder, "BulletFX")
local grenadeFXRemote = ensureRemoteEvent(remotesFolder, "GrenadeFX")
local matchStateRemote = ensureRemoteEvent(remotesFolder, "MatchStateUpdate")
local scoreboardRemote = ensureRemoteEvent(remotesFolder, "ScoreboardUpdate")
local killFeedRemote = ensureRemoteEvent(remotesFolder, "KillFeedUpdate")
local startMatchRemote = ensureRemoteEvent(remotesFolder, "StartMatchRequest")
local selectTeamRemote = ensureRemoteEvent(remotesFolder, "SelectTeamRequest")
local lobbyTeamsRemote = ensureRemoteEvent(remotesFolder, "LobbyTeamCountsUpdate")
local teamSwitchFeedbackRemote = ensureRemoteEvent(remotesFolder, "TeamSwitchFeedback")

local function ensureTeamInstance(name: string, brickColor: BrickColor): Team
	local existing = TeamsService:FindFirstChild(name)
	if existing ~= nil and existing:IsA("Team") then
		return existing
	end
	local team = Instance.new("Team")
	team.Name = name
	team.TeamColor = brickColor
	team.AutoAssignable = false
	team.Parent = TeamsService
	return team
end

local taskForceTeamObj = ensureTeamInstance("TaskForce", BrickColor.new("Bright blue"))
local opForTeamObj = ensureTeamInstance("OpFor", BrickColor.new("Bright red"))

local arenaData = ArenaBuilder.EnsureArena()
SpawnManager.Init(arenaData.SpawnsFolder, function()
	if MatchRegistry.Mode == "ZOMBIES" then
		return ZombieManager.GetAliveModels()
	end
	return BotManager.GetAliveModels()
end)
BotManager.Init(arenaData.PatrolPoints, bulletFXRemote)
GrenadeServer.RegisterFlashHandler(function(pos: Vector3, radius: number, duration: number)
	BotManager.ApplyFlashbang(pos, radius, duration)
	ZombieManager.ApplyFlashbang(pos, radius, duration)
end)

local TEAM_SWITCH_COOLDOWN_SEC = 5.0

local matchToken = 0
local nextBotSerial = 0
local playerConnections: { [Player]: { RBXScriptConnection } } = {}
local playerTeamPrefs: { [Player]: TeamPreference } = {}
local lastTeamSwitchClock: { [Player]: number } = {}

local function buildLobbyTeamCounts(): LobbyTeamCountsPayload
	local tf = 0
	local op = 0
	local autoCount = 0
	for _, plr in Players:GetPlayers() do
		local pref = playerTeamPrefs[plr] or "Auto"
		if pref == "TaskForce" then
			tf += 1
		elseif pref == "OpFor" then
			op += 1
		else
			autoCount += 1
		end
	end
	return {
		TaskForce = tf,
		OpFor = op,
		Auto = autoCount,
	}
end

local function broadcastLobbyTeamCounts(): ()
	lobbyTeamsRemote:FireAllClients(buildLobbyTeamCounts())
end

local function getParticipantId(player: Player): string
	return "player_" .. tostring(player.UserId)
end

local function findPlayerFromParticipantId(participantId: string?): Player?
	if participantId == nil or string.sub(participantId, 1, 7) ~= "player_" then
		return nil
	end
	local userIdNum = tonumber(string.sub(participantId, 8))
	if userIdNum == nil then
		return nil
	end
	return Players:GetPlayerByUserId(userIdNum)
end

local function computeLeaderAndMvp(): (string, number, string, number, string?)
	local bestEntry: ScoreboardEntry? = nil
	for _, entry in MatchRegistry.Participants do
		if bestEntry == nil then
			bestEntry = entry
		elseif entry.Kills > bestEntry.Kills or (entry.Kills == bestEntry.Kills and entry.Score > bestEntry.Score) then
			bestEntry = entry
		end
	end
	if bestEntry ~= nil then
		return bestEntry.Name, bestEntry.Kills, bestEntry.Name, bestEntry.Kills, bestEntry.Id
	end
	return "-", 0, "-", 0, nil
end

local function buildMatchStatePayload(): MatchStatePayload
	local modeDef = GameConfig.Modes[MatchRegistry.Mode]
	local leaderName, leaderKills, mvpName, mvpKills = computeLeaderAndMvp()

	return {
		Phase = MatchRegistry.Phase,
		Mode = MatchRegistry.Mode,
		TimeRemaining = math.max(0, math.ceil(MatchRegistry.TimeRemaining)),
		ScoreLimit = modeDef.ScoreLimit,
		TeamScores = {
			TaskForce = MatchRegistry.TeamScores.TaskForce,
			OpFor = MatchRegistry.TeamScores.OpFor,
		},
		LeaderName = leaderName,
		LeaderScore = leaderKills,
		WinnerText = MatchRegistry.WinnerText,
		WinnerTeam = MatchRegistry.WinnerTeam,
		MvpName = if MatchRegistry.MvpName ~= "" then MatchRegistry.MvpName else mvpName,
		MvpKills = if MatchRegistry.MvpKills > 0 then MatchRegistry.MvpKills else mvpKills,
		Difficulty = MatchRegistry.Difficulty,
		TotalCombatants = MatchRegistry.TotalCombatants,
		CountdownRemaining = MatchRegistry.CountdownRemaining,
		ZombieWave = MatchRegistry.ZombieWave,
		ZombiesRemaining = MatchRegistry.ZombiesRemaining,
		WaveIntermission = MatchRegistry.WaveIntermission,
	}
end

local function buildSortedScoreboard(): { ScoreboardEntry }
	local list: { ScoreboardEntry } = {}
	for _, entry in MatchRegistry.Participants do
		table.insert(list, table.clone(entry))
	end
	table.sort(list, function(a: ScoreboardEntry, b: ScoreboardEntry): boolean
		if a.Score ~= b.Score then
			return a.Score > b.Score
		end
		if a.Kills ~= b.Kills then
			return a.Kills > b.Kills
		end
		return a.Deaths < b.Deaths
	end)
	return list
end

local function broadcastMatchState(): ()
	matchStateRemote:FireAllClients(buildMatchStatePayload())
end

local function broadcastScoreboard(): ()
	scoreboardRemote:FireAllClients(buildSortedScoreboard())
end

local function applyPlayerTeamObject(player: Player, teamId: TeamId): ()
	if MatchRegistry.Mode == "TDM" or MatchRegistry.Mode == "ZOMBIES" then
		player.Neutral = false
		if teamId == "TaskForce" then
			player.Team = taskForceTeamObj
		else
			player.Team = opForTeamObj
		end
	else
		player.Neutral = true
		player.Team = nil
	end
	player:SetAttribute("MatchTeam", teamId)
end

local function pickBalancedTDMTeam(): TeamId
	local tfCount = 0
	local opCount = 0
	for _, entry in MatchRegistry.Participants do
		if entry.Team == "TaskForce" then
			tfCount += 1
		elseif entry.Team == "OpFor" then
			opCount += 1
		end
	end
	return if tfCount <= opCount then "TaskForce" else "OpFor"
end

local function spawnPlayerCharacter(player: Player, teamId: TeamId, capturedMatchToken: number): ()
	if player.Parent ~= Players or capturedMatchToken ~= matchToken then
		return
	end
	if MatchRegistry.Phase ~= "Countdown" and MatchRegistry.Phase ~= "InProgress" then
		return
	end

	applyPlayerTeamObject(player, teamId)
	local spawnCF = SpawnManager.GetBestSpawnCFrame(teamId, MatchRegistry.Mode, player.Character)
	player:LoadCharacter()

	local character = player.Character
	if character == nil or capturedMatchToken ~= matchToken then
		return
	end

	character:SetAttribute("Team", teamId)
	character:SetAttribute("LastDamagedClock", 0)
	character:SetAttribute("EliminationRecorded", false)

	local defaultHealth = character:FindFirstChild("Health")
	if defaultHealth ~= nil then
		defaultHealth:Destroy()
	end

	local hrp = character:WaitForChild("HumanoidRootPart", 5)
	if hrp ~= nil and hrp:IsA("BasePart") then
		character:PivotTo(spawnCF)
		hrp.AssemblyLinearVelocity = Vector3.zero
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid ~= nil then
		humanoid.MaxHealth = GameConfig.HealthRegen.MaxHealth
		humanoid.Health = GameConfig.HealthRegen.MaxHealth
	end

	SpawnManager.ApplySpawnProtection(character, GameConfig.Match.SpawnProtectionSeconds)

	local entry = MatchRegistry.Participants[getParticipantId(player)]
	if entry ~= nil then
		entry.IsAlive = true
		broadcastScoreboard()
	end
end

local function endMatch(winnerText: string, winnerTeam: TeamId): ()
	if MatchRegistry.Phase ~= "InProgress" then
		return
	end

	matchToken += 1
	local endToken = matchToken

	MatchRegistry.Phase = "MatchEnd"
	MatchRegistry.WinnerText = winnerText
	MatchRegistry.WinnerTeam = winnerTeam
	local mvpName, mvpKills, _, _, mvpId = computeLeaderAndMvp()
	MatchRegistry.MvpName = mvpName
	MatchRegistry.MvpKills = mvpKills

	-- Attribution XP & stats de fin de match aux joueurs humains
	for _, player in Players:GetPlayers() do
		local pId = getParticipantId(player)
		local entry = MatchRegistry.Participants[pId]
		if entry ~= nil then
			local won = if MatchRegistry.Mode == "TDM"
				then (entry.Team == winnerTeam)
				elseif MatchRegistry.Mode == "ZOMBIES" then (MatchRegistry.ZombieWave >= 5)
				else (mvpId == pId and mvpKills > 0)
			local isMvp = (mvpId == pId and mvpKills > 0)
			ProgressionService.RecordMatchEnd(player, won, isMvp)
		end
	end

	ZombieManager.ClearAll()
	broadcastMatchState()
	broadcastScoreboard()

	task.delay(GameConfig.Match.PostMatchSeconds, function()
		if endToken ~= matchToken then
			return
		end

		BotManager.ClearAllBots()
		ZombieManager.ClearAll()
		WallBuyManager.ClearWallBuys()
		TastyCroustyManager.Clear()
		GrenadeServer.ClearAll()
		for _, player in Players:GetPlayers() do
			MatchRegistry.ClearZombiePointsForPlayer(player)
			if player.Character ~= nil then
				player.Character:Destroy()
				player.Character = nil
			end
			player.Neutral = true
			player.Team = nil
		end

		table.clear(MatchRegistry.Participants)
		MatchRegistry.TeamScores.TaskForce = 0
		MatchRegistry.TeamScores.OpFor = 0
		MatchRegistry.ZombieWave = 0
		MatchRegistry.ZombiesRemaining = 0
		MatchRegistry.WaveIntermission = 0
		MatchRegistry.Phase = "ModeSelect"
		MatchRegistry.WinnerText = ""
		MatchRegistry.MvpName = ""
		MatchRegistry.MvpKills = 0
		broadcastMatchState()
		broadcastScoreboard()
	end)
end

local function checkWinConditions(): ()
	if MatchRegistry.Phase ~= "InProgress" then
		return
	end

	local modeDef = GameConfig.Modes[MatchRegistry.Mode]
	if MatchRegistry.Mode == "TDM" then
		if MatchRegistry.TeamScores.TaskForce >= modeDef.ScoreLimit then
			endMatch("VICTOIRE — TASK FORCE 141", "TaskForce")
		elseif MatchRegistry.TeamScores.OpFor >= modeDef.ScoreLimit then
			endMatch("VICTOIRE — OPFOR", "OpFor")
		end
	else
		local leaderName, leaderKills = computeLeaderAndMvp()
		if leaderKills >= modeDef.ScoreLimit then
			endMatch("VAINQUEUR : " .. string.upper(leaderName), "FFA")
		end
	end
end

local function finalizeTimeoutWinner(): ()
	if MatchRegistry.Mode == "TDM" then
		local tf = MatchRegistry.TeamScores.TaskForce
		local op = MatchRegistry.TeamScores.OpFor
		if tf > op then
			endMatch("VICTOIRE — TASK FORCE 141", "TaskForce")
		elseif op > tf then
			endMatch("VICTOIRE — OPFOR", "OpFor")
		else
			endMatch("ÉGALITÉ", "FFA")
		end
	else
		local leaderName = computeLeaderAndMvp()
		endMatch("VAINQUEUR : " .. string.upper(leaderName), "FFA")
	end
end

local BotWeaponPool: { WeaponId } = {
	"M4A1",
	"AK47",
	"HK33",
	"HONEY_BADGER",
	"SKS",
	"MAC10",
	"STERLING",
	"SHOTGUN",
	"BARRETT50",
}

local function pickBotWeapon(index: number): WeaponId
	return BotWeaponPool[((index - 1) % #BotWeaponPool) + 1]
end

local function makeBotSpec(teamId: TeamId): BotManager.BotSpec
	nextBotSerial += 1
	local idx = nextBotSerial
	local botName = GameConfig.BotNames[((idx - 1) % #GameConfig.BotNames) + 1]
	if idx > #GameConfig.BotNames then
		botName = botName .. " " .. tostring(idx)
	end
	return {
		Id = "bot_" .. tostring(idx),
		Name = botName,
		Team = teamId,
		WeaponId = pickBotWeapon(idx),
	}
end

-- Adapte dynamiquement le nombre de bots selon le nombre de vrais joueurs (5v5 par défaut en MME)
local function syncBotsToPlayerCount(): ()
	if MatchRegistry.Phase ~= "InProgress" and MatchRegistry.Phase ~= "Countdown" then
		return
	end
	if MatchRegistry.Mode == "ZOMBIES" then
		return
	end

	local targetTotal = MatchRegistry.TotalCombatants
	local isTdm = (MatchRegistry.Mode == "TDM")

	local function countTeams(): (number, number, number)
		local total = 0
		local tf = 0
		local op = 0
		for _, entry in MatchRegistry.Participants do
			total += 1
			if entry.Team == "TaskForce" then
				tf += 1
			elseif entry.Team == "OpFor" then
				op += 1
			end
		end
		return total, tf, op
	end

	-- 1. Retirer les bots en trop quand des joueurs humains rejoignent
	local total, tf, op = countTeams()
	while total > targetTotal and BotManager.GetBotCount() > 0 do
		local preferTeam: TeamId? = if isTdm then (if tf >= op then "TaskForce" else "OpFor") else nil
		local removedId = BotManager.RemoveOneBot(preferTeam)
		if removedId == nil then
			break
		end
		MatchRegistry.Participants[removedId] = nil
		total, tf, op = countTeams()
	end

	-- 2. Ajouter des bots de remplacement quand des joueurs humains quittent
	while total < targetTotal do
		local botTeam: TeamId = if isTdm then (if tf <= op then "TaskForce" else "OpFor") else "FFA"
		local spec = makeBotSpec(botTeam)
		MatchRegistry.Participants[spec.Id] = {
			Id = spec.Id,
			Name = spec.Name,
			Team = botTeam,
			IsBot = true,
			IsAlive = true,
			Level = 1 + ((nextBotSerial * 3) % 24),
			Kills = 0,
			Deaths = 0,
			Score = 0,
			Streak = 0,
		}
		BotManager.AddBot(spec, nextBotSerial)
		total, tf, op = countTeams()
	end

	-- 3. Équilibrer les équipes en MME (5v5) en réaffectant un bot si besoin
	if isTdm then
		while math.abs(tf - op) >= 2 do
			local fromTeam: TeamId = if tf > op then "TaskForce" else "OpFor"
			local toTeam: TeamId = if tf > op then "OpFor" else "TaskForce"
			local movedId = BotManager.ReassignOneBotTeam(fromTeam, toTeam)
			if movedId == nil then
				break
			end
			local botEntry = MatchRegistry.Participants[movedId]
			if botEntry ~= nil then
				botEntry.Team = toTeam
				botEntry.IsAlive = true
			end
			total, tf, op = countTeams()
		end
	end
end

local function startMatch(mode: GameMode, totalCombatants: number, difficulty: BotDifficulty): ()
	if MatchRegistry.Phase ~= "ModeSelect" then
		return
	end

	matchToken += 1
	local activeToken = matchToken

	local activeArena = ArenaBuilder.EnsureMapForMode(mode)
	SpawnManager.Init(activeArena.SpawnsFolder, function()
		if MatchRegistry.Mode == "ZOMBIES" then
			return ZombieManager.GetAliveModels()
		end
		return BotManager.GetAliveModels()
	end)
	BotManager.Init(activeArena.PatrolPoints, bulletFXRemote)

	local modeDef = GameConfig.Modes[mode]
	MatchRegistry.Phase = "Countdown"
	MatchRegistry.Mode = mode
	-- Bots toujours en facile (Recruit) et 5v5 (10 combattants) par défaut en MME
	MatchRegistry.Difficulty = "Recruit"
	MatchRegistry.TotalCombatants = math.clamp(totalCombatants, 2, 12)
	nextBotSerial = 0
	MatchRegistry.TimeRemaining = modeDef.DurationSeconds
	MatchRegistry.CountdownRemaining = GameConfig.Match.CountdownSeconds
	MatchRegistry.TeamScores.TaskForce = 0
	MatchRegistry.TeamScores.OpFor = 0
	MatchRegistry.WinnerText = ""
	MatchRegistry.WinnerTeam = "FFA"
	MatchRegistry.MvpName = ""
	MatchRegistry.MvpKills = 0
	MatchRegistry.ZombieWave = 0
	MatchRegistry.ZombiesRemaining = 0
	MatchRegistry.WaveIntermission = 0
	table.clear(MatchRegistry.Participants)
	ProgressionService.ResetMatchCounters()

	local humanPlayers = Players:GetPlayers()
	local tfCount = 0
	local opCount = 0
	local maxHumansPerTeam = math.ceil(MatchRegistry.TotalCombatants / 2)

	local assignedTeams: { [Player]: TeamId } = {}
	if mode == "TDM" then
		local autoPlayers: { Player } = {}
		for _, player in humanPlayers do
			local pref = playerTeamPrefs[player] or "Auto"
			if pref == "TaskForce" and tfCount < maxHumansPerTeam then
				assignedTeams[player] = "TaskForce"
				tfCount += 1
			elseif pref == "OpFor" and opCount < maxHumansPerTeam then
				assignedTeams[player] = "OpFor"
				opCount += 1
			else
				table.insert(autoPlayers, player)
			end
		end

		for _, player in autoPlayers do
			if tfCount <= opCount then
				assignedTeams[player] = "TaskForce"
				tfCount += 1
			else
				assignedTeams[player] = "OpFor"
				opCount += 1
			end
		end
	end

	for _, player in humanPlayers do
		local teamId: TeamId
		if mode == "TDM" then
			teamId = assignedTeams[player] or "TaskForce"
		elseif mode == "ZOMBIES" then
			teamId = "TaskForce"
		else
			teamId = "FFA"
		end

		local id = getParticipantId(player)
		MatchRegistry.Participants[id] = {
			Id = id,
			Name = player.DisplayName,
			Team = teamId,
			IsBot = false,
			IsAlive = true,
			Level = ProgressionService.GetPlayerLevel(player),
			Kills = 0,
			Deaths = 0,
			Score = 0,
			Streak = 0,
		}
	end

	if mode == "ZOMBIES" then
		BotManager.ClearAllBots()
		ZombieManager.ClearAll()
		WallBuyManager.SpawnWallBuys()
		TastyCroustyManager.SpawnBase()
		MatchRegistry.ResetAllZombiePoints()
	else
		WallBuyManager.ClearWallBuys()
		TastyCroustyManager.Clear()
		ZombieManager.ClearAll()

		local botCount = math.max(0, MatchRegistry.TotalCombatants - #humanPlayers)
		local botSpecs: { BotManager.BotSpec } = {}

		for i = 1, botCount do
			local botTeam: TeamId = "FFA"
			if mode == "TDM" then
				if tfCount < opCount then
					botTeam = "TaskForce"
					tfCount += 1
				elseif opCount < tfCount then
					botTeam = "OpFor"
					opCount += 1
				elseif (i % 2 == 1) then
					botTeam = "OpFor"
					opCount += 1
				else
					botTeam = "TaskForce"
					tfCount += 1
				end
			end

			local spec = makeBotSpec(botTeam)
			table.insert(botSpecs, spec)

			MatchRegistry.Participants[spec.Id] = {
				Id = spec.Id,
				Name = spec.Name,
				Team = botTeam,
				IsBot = true,
				IsAlive = true,
				Level = 1 + ((i * 3) % 24),
				Kills = 0,
				Deaths = 0,
				Score = 0,
				Streak = 0,
			}
		end

		BotManager.SpawnBots(botSpecs)
	end

	for _, player in humanPlayers do
		local entry = MatchRegistry.Participants[getParticipantId(player)]
		local teamId: TeamId = if entry ~= nil then entry.Team else "FFA"
		task.spawn(spawnPlayerCharacter, player, teamId, activeToken)
	end

	broadcastScoreboard()

	-- Compte à rebours avant le début des hostilités
	task.spawn(function()
		for sec = GameConfig.Match.CountdownSeconds, 1, -1 do
			if activeToken ~= matchToken then
				return
			end
			MatchRegistry.CountdownRemaining = sec
			broadcastMatchState()
			task.wait(1)
		end

		if activeToken ~= matchToken then
			return
		end

		MatchRegistry.CountdownRemaining = 0
		MatchRegistry.Phase = "InProgress"
		if mode == "ZOMBIES" then
			ZombieManager.StartWave(1)
		end
		broadcastMatchState()

		local lastTick = os.clock()
		local lastBroadcast = 0
		while activeToken == matchToken and MatchRegistry.Phase == "InProgress" do
			local now = os.clock()
			local dt = now - lastTick
			lastTick = now

			if mode == "ZOMBIES" then
				MatchRegistry.TimeRemaining += dt
			else
				MatchRegistry.TimeRemaining = math.max(0, MatchRegistry.TimeRemaining - dt)
				if MatchRegistry.TimeRemaining <= 0 then
					finalizeTimeoutWinner()
					break
				end
			end

			if (now - lastBroadcast) >= 0.5 then
				lastBroadcast = now
				broadcastMatchState()
			end

			task.wait(0.25)
		end
	end)
end

-- Initialisation de la base Tasty Crousty (si détruite par les Flokos -> fin de partie)
TastyCroustyManager.Init(function()
	return ZombieManager.GetAliveModels()
end, function()
	if MatchRegistry.Phase == "InProgress" and MatchRegistry.Mode == "ZOMBIES" then
		endMatch("LE TASTY CROUSTY EST TOMBÉ — VAGUE " .. tostring(math.max(1, MatchRegistry.ZombieWave)), "Zombie")
	end
end)

-- Gestion des manches Zombies & Points d'impact
ZombieManager.Init(grenadeFXRemote, function(clearedWave: number)
	local capturedToken = matchToken
	if MatchRegistry.Phase ~= "InProgress" or MatchRegistry.Mode ~= "ZOMBIES" then
		return
	end

	-- Récompense de fin de manche (Cash + XP + Floko Coins) + réanimation des coéquipiers éliminés
	local fryerLvl = TastyCroustyManager.GetFryerLevel()
	for _, player in Players:GetPlayers() do
		MatchRegistry.AddZombiePoints(player, GameConfig.Zombies.WaveClearBonus, "VAGUE " .. tostring(clearedWave))
		ProgressionService.RecordWaveClear(player, clearedWave, fryerLvl)

		local char = player.Character
		local hum = if char ~= nil then char:FindFirstChildOfClass("Humanoid") else nil
		if char == nil or hum == nil or hum.Health <= 0 then
			task.spawn(spawnPlayerCharacter, player, "TaskForce", capturedToken)
		end
	end

	for sec = GameConfig.Zombies.IntermissionSeconds, 1, -1 do
		if capturedToken ~= matchToken or MatchRegistry.Phase ~= "InProgress" then
			return
		end
		MatchRegistry.WaveIntermission = sec
		broadcastMatchState()
		task.wait(1)
	end

	if capturedToken ~= matchToken or MatchRegistry.Phase ~= "InProgress" then
		return
	end
	MatchRegistry.WaveIntermission = 0
	ZombieManager.StartWave(clearedWave + 1)
	broadcastMatchState()
end)

MatchRegistry.OnHit(function(event)
	if MatchRegistry.Phase ~= "InProgress" or MatchRegistry.Mode ~= "ZOMBIES" then
		return
	end
	if event.AttackerModel == nil or event.WasEliminated then
		return
	end
	if MatchRegistry.GetTeamFromModel(event.VictimModel) ~= "Zombie" then
		return
	end
	local attackerId = MatchRegistry.GetParticipantIdFromModel(event.AttackerModel)
	local attackerPlayer = findPlayerFromParticipantId(attackerId)
	if attackerPlayer ~= nil then
		MatchRegistry.AddZombiePoints(attackerPlayer, GameConfig.Zombies.HitPoints, "IMPACT")
	end
end)

-- Attribution centralisée des éliminations (joueurs + bots + zombies)
MatchRegistry.OnElimination(function(event)
	if MatchRegistry.Phase ~= "InProgress" then
		return
	end

	if event.KillerId ~= nil then
		local killerEntry = MatchRegistry.Participants[event.KillerId]
		if killerEntry ~= nil then
			killerEntry.Kills += 1
			killerEntry.Streak += 1
			local pts = GameConfig.Match.PointsPerKill
				+ (if event.IsHeadshot then GameConfig.Match.PointsHeadshotBonus else 0)
			killerEntry.Score += pts

			local killerPlayer = findPlayerFromParticipantId(event.KillerId)
			if killerPlayer ~= nil then
				if MatchRegistry.Mode == "ZOMBIES" and event.VictimTeam == "Zombie" then
					local zPts = if event.IsHeadshot then GameConfig.Zombies.HeadshotPoints else GameConfig.Zombies.KillPoints
					MatchRegistry.AddZombiePoints(killerPlayer, zPts, if event.IsHeadshot then "TIR TÊTE" else "ZOMBIE -> FLOKO")
					ProgressionService.RecordZombieKill(killerPlayer, event.WeaponId, event.IsHeadshot)
				else
					ProgressionService.RecordKill(killerPlayer, event.WeaponId, event.IsHeadshot, killerEntry.Streak)
				end
				killerEntry.Level = ProgressionService.GetPlayerLevel(killerPlayer)
			end
		end
	end

	if event.VictimId ~= nil then
		local victimEntry = MatchRegistry.Participants[event.VictimId]
		if victimEntry ~= nil then
			victimEntry.Deaths += 1
			victimEntry.Streak = 0
			victimEntry.IsAlive = false

			local victimPlayer = findPlayerFromParticipantId(event.VictimId)
			if victimPlayer ~= nil then
				ProgressionService.RecordDeath(victimPlayer)
			end
		end
	end

	if MatchRegistry.Mode == "TDM" then
		if event.KillerTeam == "TaskForce" then
			MatchRegistry.TeamScores.TaskForce += 1
		elseif event.KillerTeam == "OpFor" then
			MatchRegistry.TeamScores.OpFor += 1
		end
	end

	local feedVictimName = if (MatchRegistry.Mode == "ZOMBIES" and event.VictimTeam == "Zombie")
		then "ZOMBIE -> FLOKO"
		else event.VictimName

	local feedPayload: KillFeedPayload = {
		KillerName = event.KillerName,
		KillerTeam = event.KillerTeam,
		VictimName = feedVictimName,
		VictimTeam = event.VictimTeam,
		WeaponId = event.WeaponId,
		IsHeadshot = event.IsHeadshot,
	}
	killFeedRemote:FireAllClients(feedPayload)
	broadcastScoreboard()
	broadcastMatchState()
	if MatchRegistry.Mode ~= "ZOMBIES" then
		checkWinConditions()
	end
end)

-- Régénération automatique de la santé façon CoD (joueurs et bots)
task.spawn(function()
	local stepSec = 0.15
	while true do
		if MatchRegistry.Phase == "InProgress" then
			local now = os.clock()
			local regenDelay = GameConfig.HealthRegen.DelaySeconds
			local healAmount = GameConfig.HealthRegen.HealPerSecond * stepSec

			local function processRegen(model: Model?): ()
				if model == nil then
					return
				end
				local humanoid = model:FindFirstChildOfClass("Humanoid")
				if humanoid == nil or humanoid.Health <= 0 or humanoid.Health >= humanoid.MaxHealth then
					return
				end
				local lastDamaged = (model:GetAttribute("LastDamagedClock") :: number?) or 0
				if (now - lastDamaged) >= regenDelay then
					humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + healAmount)
				end
			end

			for _, player in Players:GetPlayers() do
				processRegen(player.Character)
			end
			for _, botModel in BotManager.GetAllModels() do
				processRegen(botModel)
			end
		end
		task.wait(stepSec)
	end
end)

local function bindPlayer(player: Player): ()
	ProgressionService.LoadPlayer(player)

	local conns: { RBXScriptConnection } = {}
	playerConnections[player] = conns

	table.insert(
		conns,
		player.CharacterAdded:Connect(function(character: Model)
			local capturedToken = matchToken
			local humanoid = character:WaitForChild("Humanoid", 5)
			if humanoid ~= nil and humanoid:IsA("Humanoid") then
				humanoid.Died:Connect(function()
					if character:GetAttribute("SuppressTeamSwitchDeath") == true then
						return
					end

					local pId = getParticipantId(player)
					local entry = MatchRegistry.Participants[pId]
					if entry ~= nil then
						entry.IsAlive = false
						broadcastScoreboard()
					end

					if MatchRegistry.Phase ~= "InProgress" or capturedToken ~= matchToken then
						return
					end

					if MatchRegistry.Mode == "ZOMBIES" then
						-- En Zombies : Game Over si plus aucun survivant humain n'est debout
						local anySurvivorAlive = false
						for _, plr in Players:GetPlayers() do
							local c = plr.Character
							local h = if c ~= nil then c:FindFirstChildOfClass("Humanoid") else nil
							if h ~= nil and h.Health > 0 then
								anySurvivorAlive = true
								break
							end
						end
						if not anySurvivorAlive then
							endMatch("GAME OVER — MANCHE " .. tostring(math.max(1, MatchRegistry.ZombieWave)), "Zombie")
							return
						end
					end

					local respawnDelay = GameConfig.Modes[MatchRegistry.Mode].RespawnDelay
					task.delay(respawnDelay, function()
						if
							capturedToken == matchToken
							and MatchRegistry.Phase == "InProgress"
							and player.Parent == Players
						then
							local currentEntry = MatchRegistry.Participants[pId]
							local teamId: TeamId = if currentEntry ~= nil then currentEntry.Team else "FFA"
							spawnPlayerCharacter(player, teamId, capturedToken)
						end
					end)
				end)
			end
		end)
	)

	-- Si un joueur rejoint en cours de match, l'intégrer et adapter les bots (5v5)
	if MatchRegistry.Phase == "InProgress" or MatchRegistry.Phase == "Countdown" then
		local pId = getParticipantId(player)
		local teamId: TeamId = if MatchRegistry.Mode == "TDM"
			then pickBalancedTDMTeam()
			elseif MatchRegistry.Mode == "ZOMBIES" then "TaskForce"
			else "FFA"
		if MatchRegistry.Mode == "ZOMBIES" then
			MatchRegistry.ResetZombiePoints(player)
		end
		MatchRegistry.Participants[pId] = {
			Id = pId,
			Name = player.DisplayName,
			Team = teamId,
			IsBot = false,
			IsAlive = true,
			Level = ProgressionService.GetPlayerLevel(player),
			Kills = 0,
			Deaths = 0,
			Score = 0,
			Streak = 0,
		}
		syncBotsToPlayerCount()
		task.spawn(spawnPlayerCharacter, player, teamId, matchToken)
		broadcastScoreboard()
	end

	playerTeamPrefs[player] = playerTeamPrefs[player] or "Auto"

	matchStateRemote:FireClient(player, buildMatchStatePayload())
	scoreboardRemote:FireClient(player, buildSortedScoreboard())
	TastyCroustyManager.SyncToPlayer(player)
	broadcastLobbyTeamCounts()
end

local function unbindPlayer(player: Player): ()
	ProgressionService.UnloadPlayer(player)
	playerTeamPrefs[player] = nil
	lastTeamSwitchClock[player] = nil

	local conns = playerConnections[player]
	if conns ~= nil then
		for _, conn in conns do
			conn:Disconnect()
		end
		playerConnections[player] = nil
	end

	local pId = getParticipantId(player)
	if MatchRegistry.Participants[pId] ~= nil then
		MatchRegistry.Participants[pId] = nil
		syncBotsToPlayerCount()
		broadcastScoreboard()
	end
	broadcastLobbyTeamCounts()
end

Players.PlayerAdded:Connect(bindPlayer)
Players.PlayerRemoving:Connect(unbindPlayer)
for _, existingPlayer in Players:GetPlayers() do
	bindPlayer(existingPlayer)
end

startMatchRemote.OnServerEvent:Connect(function(_player: Player, rawPayload: unknown)
	if MatchRegistry.Phase ~= "ModeSelect" then
		return
	end
	if typeof(rawPayload) ~= "table" then
		return
	end

	local payload = rawPayload :: StartMatchPayload
	local modeDef = GameConfig.GetMode(tostring(payload.Mode))
	if modeDef == nil then
		return
	end

	-- 5v5 par défaut en MME (10 combattants), bots en facile (Recruit) tout le temps
	startMatch(modeDef.Id, modeDef.DefaultCombatants, "Recruit")
end)

selectTeamRemote.OnServerEvent:Connect(function(player: Player, rawChoice: unknown)
	if typeof(rawChoice) ~= "string" then
		return
	end
	if rawChoice ~= "Auto" and rawChoice ~= "TaskForce" and rawChoice ~= "OpFor" then
		return
	end
	local choice = rawChoice :: TeamPreference

	-- En lobby : enregistre la préférence et diffuse les compteurs
	if MatchRegistry.Phase == "ModeSelect" then
		playerTeamPrefs[player] = choice
		broadcastLobbyTeamCounts()
		return
	end

	-- En cours de partie (ou countdown) : changement d'équipe immédiat en MME uniquement
	if (MatchRegistry.Phase ~= "InProgress" and MatchRegistry.Phase ~= "Countdown") or MatchRegistry.Mode ~= "TDM" then
		return
	end
	if choice ~= "TaskForce" and choice ~= "OpFor" then
		return
	end
	local targetTeam: TeamId = choice

	local pId = getParticipantId(player)
	local entry = MatchRegistry.Participants[pId]
	if entry == nil or entry.Team == targetTeam then
		return
	end

	local now = os.clock()
	local lastSwitch = lastTeamSwitchClock[player] or 0
	local remainingCooldown = TEAM_SWITCH_COOLDOWN_SEC - (now - lastSwitch)
	if remainingCooldown > 0 then
		teamSwitchFeedbackRemote:FireClient(player, {
			Success = false,
			Message = string.format("ATTENDS %dS", math.ceil(remainingCooldown)),
		} :: TeamSwitchFeedbackPayload)
		return
	end

	local maxHumansPerTeam = math.ceil(MatchRegistry.TotalCombatants / 2)
	local targetHumanCount = 0
	for _, pEntry in MatchRegistry.Participants do
		if not pEntry.IsBot and pEntry.Team == targetTeam then
			targetHumanCount += 1
		end
	end
	if targetHumanCount >= maxHumansPerTeam then
		teamSwitchFeedbackRemote:FireClient(player, {
			Success = false,
			Message = "ÉQUIPE COMPLÈTE",
		} :: TeamSwitchFeedbackPayload)
		return
	end

	lastTeamSwitchClock[player] = now
	local oldTeam = entry.Team
	entry.Team = targetTeam
	playerTeamPrefs[player] = choice

	-- Rééquilibre 1 bot du camp cible vers l'ancien camp si le camp cible dépasse en effectif total
	local targetTotal = 0
	local oldTotal = 0
	for _, pEntry in MatchRegistry.Participants do
		if pEntry.Team == targetTeam then
			targetTotal += 1
		elseif pEntry.Team == oldTeam then
			oldTotal += 1
		end
	end
	if targetTotal > oldTotal + 1 and (oldTeam == "TaskForce" or oldTeam == "OpFor") then
		local movedBotId = BotManager.ReassignOneBotTeam(targetTeam, oldTeam)
		if movedBotId ~= nil then
			local botEntry = MatchRegistry.Participants[movedBotId]
			if botEntry ~= nil then
				botEntry.Team = oldTeam
				botEntry.IsAlive = true
			end
		end
	end

	if player.Character ~= nil then
		player.Character:SetAttribute("SuppressTeamSwitchDeath", true)
	end
	applyPlayerTeamObject(player, targetTeam)
	task.spawn(spawnPlayerCharacter, player, targetTeam, matchToken)

	broadcastScoreboard()
	broadcastMatchState()
	broadcastLobbyTeamCounts()
	teamSwitchFeedbackRemote:FireClient(player, {
		Success = true,
		Team = targetTeam,
	} :: TeamSwitchFeedbackPayload)
end)
