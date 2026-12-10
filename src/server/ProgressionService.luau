--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local ProgressionConfig = require(ReplicatedStorage.Shared.ProgressionConfig)
local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)

type ProgressionProfile = ProgressionConfig.ProgressionProfile
type XpGainEvent = ProgressionConfig.XpGainEvent
type ProgressionSyncPayload = ProgressionConfig.ProgressionSyncPayload

type StoredRecord = {
	TotalXp: number,
	FlokoCoins: number,
	OwnedSkins: { [string]: boolean },
	EquippedSkins: { [string]: string },
	TotalKills: number,
	TotalDeaths: number,
	TotalHeadshots: number,
	TotalWins: number,
	MatchesPlayed: number,
	WeaponKills: { [string]: number },
}

local ProgressionService = {}

local DATASTORE_NAME = "FlokoWar_Progression_v1"
local progressionStore: DataStore? = nil

do
	local ok, storeOrErr = pcall(function()
		return DataStoreService:GetDataStore(DATASTORE_NAME)
	end)
	if ok and storeOrErr ~= nil then
		progressionStore = storeOrErr
	end
end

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

local progressionUpdateRemote = ensureRemoteEvent(remotesFolder, "ProgressionUpdate")
local buySkinRemote = ensureRemoteEvent(remotesFolder, "BuySkinRequest")

local recordsByPlayer: { [Player]: StoredRecord } = {}
local matchXpByPlayer: { [Player]: number } = {}
local dirtyPlayers: { [Player]: boolean } = {}

local function makeFreshRecord(): StoredRecord
	return {
		TotalXp = 0,
		FlokoCoins = ProgressionConfig.CoinRewards.StartingCoins,
		OwnedSkins = { DEFAULT = true },
		EquippedSkins = {},
		TotalKills = 0,
		TotalDeaths = 0,
		TotalHeadshots = 0,
		TotalWins = 0,
		MatchesPlayed = 0,
		WeaponKills = {},
	}
end

local function sanitizeLoadedData(raw: unknown): StoredRecord
	local record = makeFreshRecord()
	if typeof(raw) ~= "table" then
		return record
	end

	local tbl = raw :: { [string]: unknown }
	if typeof(tbl.TotalXp) == "number" then
		record.TotalXp = math.max(0, math.floor(tbl.TotalXp))
	end
	if typeof(tbl.FlokoCoins) == "number" then
		record.FlokoCoins = math.max(0, math.floor(tbl.FlokoCoins))
	end
	if typeof(tbl.OwnedSkins) == "table" then
		for k, v in tbl.OwnedSkins :: { [unknown]: unknown } do
			if typeof(k) == "string" and v == true then
				record.OwnedSkins[k] = true
			end
		end
	end
	record.OwnedSkins.DEFAULT = true
	if typeof(tbl.EquippedSkins) == "table" then
		for k, v in tbl.EquippedSkins :: { [unknown]: unknown } do
			if typeof(k) == "string" and typeof(v) == "string" then
				record.EquippedSkins[k] = v
			end
		end
	end
	if typeof(tbl.TotalKills) == "number" then
		record.TotalKills = math.max(0, math.floor(tbl.TotalKills))
	end
	if typeof(tbl.TotalDeaths) == "number" then
		record.TotalDeaths = math.max(0, math.floor(tbl.TotalDeaths))
	end
	if typeof(tbl.TotalHeadshots) == "number" then
		record.TotalHeadshots = math.max(0, math.floor(tbl.TotalHeadshots))
	end
	if typeof(tbl.TotalWins) == "number" then
		record.TotalWins = math.max(0, math.floor(tbl.TotalWins))
	end
	if typeof(tbl.MatchesPlayed) == "number" then
		record.MatchesPlayed = math.max(0, math.floor(tbl.MatchesPlayed))
	end
	if typeof(tbl.WeaponKills) == "table" then
		for k, v in tbl.WeaponKills :: { [unknown]: unknown } do
			if typeof(k) == "string" and typeof(v) == "number" then
				record.WeaponKills[k] = math.max(0, math.floor(v))
			end
		end
	end

	return record
end

local function buildProfile(record: StoredRecord): ProgressionProfile
	local level, curXp, nextXp, ratio = ProgressionConfig.ComputeLevelState(record.TotalXp)
	return {
		TotalXp = record.TotalXp,
		Level = level,
		CurrentLevelXp = curXp,
		NextLevelXp = nextXp,
		ProgressRatio = ratio,
		RankTitle = ProgressionConfig.GetRankTitle(level),
		FlokoCoins = record.FlokoCoins,
		OwnedSkins = table.clone(record.OwnedSkins),
		EquippedSkins = table.clone(record.EquippedSkins),
		TotalKills = record.TotalKills,
		TotalDeaths = record.TotalDeaths,
		TotalHeadshots = record.TotalHeadshots,
		TotalWins = record.TotalWins,
		MatchesPlayed = record.MatchesPlayed,
		WeaponKills = table.clone(record.WeaponKills),
	}
end

function ProgressionService.GetProfile(player: Player): ProgressionProfile
	local record = recordsByPlayer[player]
	if record == nil then
		record = makeFreshRecord()
		recordsByPlayer[player] = record
	end
	return buildProfile(record)
end

function ProgressionService.GetPlayerLevel(player: Player): number
	local record = recordsByPlayer[player]
	if record == nil then
		return 1
	end
	local level = ProgressionConfig.ComputeLevelState(record.TotalXp)
	return level
end

function ProgressionService.IsItemUnlocked(player: Player, itemId: string): boolean
	return ProgressionConfig.IsItemUnlocked(ProgressionService.GetPlayerLevel(player), itemId)
end

function ProgressionService.SyncPlayer(player: Player, event: XpGainEvent?): ()
	if player.Parent ~= Players then
		return
	end
	local payload: ProgressionSyncPayload = {
		Profile = ProgressionService.GetProfile(player),
		Event = event,
		MatchXpEarned = matchXpByPlayer[player] or 0,
	}
	progressionUpdateRemote:FireClient(player, payload)
end

function ProgressionService.LoadPlayer(player: Player): ProgressionProfile
	local record = makeFreshRecord()
	if progressionStore ~= nil and player.UserId > 0 then
		local key = "player_" .. tostring(player.UserId)
		local store = progressionStore
		local ok, data = pcall(function()
			return store:GetAsync(key)
		end)
		if ok and data ~= nil then
			record = sanitizeLoadedData(data)
		end
	end

	recordsByPlayer[player] = record
	matchXpByPlayer[player] = 0
	dirtyPlayers[player] = false

	local profile = buildProfile(record)
	ProgressionService.SyncPlayer(player, nil)
	return profile
end

function ProgressionService.SavePlayer(player: Player): ()
	local record = recordsByPlayer[player]
	if record == nil or not dirtyPlayers[player] then
		return
	end
	if progressionStore == nil or player.UserId <= 0 then
		return
	end

	local snapshot = {
		TotalXp = record.TotalXp,
		FlokoCoins = record.FlokoCoins,
		OwnedSkins = table.clone(record.OwnedSkins),
		EquippedSkins = table.clone(record.EquippedSkins),
		TotalKills = record.TotalKills,
		TotalDeaths = record.TotalDeaths,
		TotalHeadshots = record.TotalHeadshots,
		TotalWins = record.TotalWins,
		MatchesPlayed = record.MatchesPlayed,
		WeaponKills = table.clone(record.WeaponKills),
	}

	local store = progressionStore
	local key = "player_" .. tostring(player.UserId)
	local ok = pcall(function()
		store:SetAsync(key, snapshot)
	end)
	if ok then
		dirtyPlayers[player] = false
	end
end

function ProgressionService.UnloadPlayer(player: Player): ()
	ProgressionService.SavePlayer(player)
	recordsByPlayer[player] = nil
	matchXpByPlayer[player] = nil
	dirtyPlayers[player] = nil
end

function ProgressionService.ResetMatchCounters(): ()
	for _, player in Players:GetPlayers() do
		matchXpByPlayer[player] = 0
		ProgressionService.SyncPlayer(player, nil)
	end
end

function ProgressionService.AwardXp(player: Player, amount: number, reason: string): XpGainEvent
	local record = recordsByPlayer[player]
	if record == nil then
		record = makeFreshRecord()
		recordsByPlayer[player] = record
	end

	local oldLevel = ProgressionConfig.ComputeLevelState(record.TotalXp)
	local gained = math.max(0, math.round(amount))
	record.TotalXp += gained
	matchXpByPlayer[player] = (matchXpByPlayer[player] or 0) + gained
	dirtyPlayers[player] = true

	local newLevel = ProgressionConfig.ComputeLevelState(record.TotalXp)
	local leveledUp = newLevel > oldLevel
	local unlockedItems = if leveledUp
		then ProgressionConfig.GetItemsUnlockedBetween(oldLevel, newLevel)
		else {}

	local event: XpGainEvent = {
		Amount = gained,
		Reason = reason,
		LeveledUp = leveledUp,
		OldLevel = oldLevel,
		NewLevel = newLevel,
		NewRankTitle = ProgressionConfig.GetRankTitle(newLevel),
		UnlockedItems = unlockedItems,
	}

	ProgressionService.SyncPlayer(player, event)
	return event
end

function ProgressionService.RecordKill(player: Player, weaponId: string, isHeadshot: boolean, streak: number): ()
	local record = recordsByPlayer[player]
	if record == nil then
		record = makeFreshRecord()
		recordsByPlayer[player] = record
	end

	record.TotalKills += 1
	if isHeadshot then
		record.TotalHeadshots += 1
	end
	record.WeaponKills[weaponId] = (record.WeaponKills[weaponId] or 0) + 1
	dirtyPlayers[player] = true

	local rewards = ProgressionConfig.Rewards
	local coinRewards = ProgressionConfig.CoinRewards
	local xp = rewards.Kill
	local coins = coinRewards.Kill
	local reasonParts: { string } = { "ÉLIMINATION" }

	if isHeadshot then
		xp += rewards.HeadshotBonus
		coins += coinRewards.HeadshotBonus
		table.insert(reasonParts, "TIR TÊTE")
	end

	if WeaponConfig.GetGrenadeById(weaponId) ~= nil then
		xp += rewards.GrenadeKillBonus
		table.insert(reasonParts, "EXPLOSIF")
	end

	if streak >= 3 then
		local streakBonus = math.min(rewards.StreakCapBonus, (streak - 2) * rewards.StreakStepBonus)
		xp += streakBonus
		coins += 10
		table.insert(reasonParts, "SÉRIE x" .. tostring(streak))
	end

	record.FlokoCoins += coins
	ProgressionService.AwardXp(player, xp, table.concat(reasonParts, " • "))
end

function ProgressionService.RecordZombieKill(player: Player, weaponId: string, isHeadshot: boolean): ()
	local record = recordsByPlayer[player]
	if record == nil then
		record = makeFreshRecord()
		recordsByPlayer[player] = record
	end

	record.TotalKills += 1
	if isHeadshot then
		record.TotalHeadshots += 1
	end
	record.WeaponKills[weaponId] = (record.WeaponKills[weaponId] or 0) + 1
	dirtyPlayers[player] = true

	local zCfg = GameConfig.Zombies
	local coinCfg = ProgressionConfig.CoinRewards
	local xp = zCfg.KillXp + (if isHeadshot then zCfg.HeadshotXpBonus else 0)
	local coins = coinCfg.ZombieKill + (if isHeadshot then coinCfg.ZombieHeadshotBonus else 0)
	record.FlokoCoins += coins
	local reason = if isHeadshot then "FLOKO • TIR TÊTE" else "FLOKO ÉLIMINÉ"
	ProgressionService.AwardXp(player, xp, reason)
end

function ProgressionService.AwardCoins(player: Player, amount: number): ()
	local record = recordsByPlayer[player]
	if record == nil then
		record = makeFreshRecord()
		recordsByPlayer[player] = record
	end
	local gained = math.max(0, math.round(amount))
	if gained <= 0 then
		return
	end
	record.FlokoCoins += gained
	dirtyPlayers[player] = true
	ProgressionService.SyncPlayer(player, nil)
end

function ProgressionService.RecordWaveClear(player: Player, waveNum: number, fryerLevel: number): ()
	local coinCfg = ProgressionConfig.CoinRewards
	local waveCoins = coinCfg.WaveClearBase + math.max(0, waveNum - 1) * coinCfg.WaveClearPerWave + fryerLevel * 20
	local record = recordsByPlayer[player]
	if record == nil then
		record = makeFreshRecord()
		recordsByPlayer[player] = record
	end
	record.FlokoCoins += waveCoins
	dirtyPlayers[player] = true
	ProgressionService.AwardXp(
		player,
		GameConfig.Zombies.WaveClearXp,
		string.format("VAGUE %d RÉUSSIE (+%d FC)", waveNum, waveCoins)
	)
end

function ProgressionService.RecordDeath(player: Player): ()
	local record = recordsByPlayer[player]
	if record == nil then
		return
	end
	record.TotalDeaths += 1
	dirtyPlayers[player] = true
end

function ProgressionService.RecordMatchEnd(player: Player, won: boolean, isMvp: boolean): ()
	local record = recordsByPlayer[player]
	if record == nil then
		record = makeFreshRecord()
		recordsByPlayer[player] = record
	end

	record.MatchesPlayed += 1
	if won then
		record.TotalWins += 1
	end
	dirtyPlayers[player] = true

	local rewards = ProgressionConfig.Rewards
	local coinRewards = ProgressionConfig.CoinRewards
	local totalBonus = rewards.MatchComplete
	local totalCoins = coinRewards.MatchComplete
	local reasons: { string } = { "FIN DE MATCH" }

	if won then
		totalBonus += rewards.MatchWinBonus
		totalCoins += coinRewards.MatchWinBonus
		table.insert(reasons, "VICTOIRE")
	end
	if isMvp then
		totalBonus += rewards.MvpBonus
		totalCoins += coinRewards.MvpBonus
		table.insert(reasons, "MVP")
	end

	record.FlokoCoins += totalCoins
	ProgressionService.AwardXp(player, totalBonus, table.concat(reasons, " • "))
	task.spawn(ProgressionService.SavePlayer, player)
end

-- Achat / équipement autoritaire de skins d'armes en Floko Coins
buySkinRemote.OnServerEvent:Connect(function(player: Player, rawWeaponId: unknown, rawSkinId: unknown)
	if typeof(rawWeaponId) ~= "string" or typeof(rawSkinId) ~= "string" then
		return
	end
	if WeaponConfig.GetById(rawWeaponId) == nil then
		return
	end

	local skin = WeaponConfig.GetSkinById(rawSkinId)
	if skin.Id ~= rawSkinId then
		return
	end

	local record = recordsByPlayer[player]
	if record == nil then
		record = makeFreshRecord()
		recordsByPlayer[player] = record
	end

	if record.OwnedSkins[skin.Id] ~= true then
		if record.FlokoCoins < skin.PriceCoins then
			ProgressionService.SyncPlayer(player, nil)
			return
		end
		record.FlokoCoins -= skin.PriceCoins
		record.OwnedSkins[skin.Id] = true
	end

	record.EquippedSkins[rawWeaponId] = skin.Id
	dirtyPlayers[player] = true
	ProgressionService.SyncPlayer(player, nil)
end)

-- Sauvegarde automatique périodique & à la fermeture du serveur
task.spawn(function()
	while true do
		task.wait(45)
		for _, player in Players:GetPlayers() do
			ProgressionService.SavePlayer(player)
		end
	end
end)

game:BindToClose(function()
	for _, player in Players:GetPlayers() do
		ProgressionService.SavePlayer(player)
	end
end)

return ProgressionService
