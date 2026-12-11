--!strict

local WeaponConfig = require(script.Parent.WeaponConfig)

export type ProgressionProfile = {
	TotalXp: number,
	Level: number,
	CurrentLevelXp: number,
	NextLevelXp: number,
	ProgressRatio: number,
	RankTitle: string,
	FlokoCoins: number,
	OwnedSkins: { [string]: boolean },
	EquippedSkins: { [string]: string },
	EquippedAttachments: { [string]: { [string]: string } },
	TotalKills: number,
	TotalDeaths: number,
	TotalHeadshots: number,
	TotalWins: number,
	MatchesPlayed: number,
	WeaponKills: { [string]: number },
}

export type XpGainEvent = {
	Amount: number,
	Reason: string,
	LeveledUp: boolean,
	OldLevel: number,
	NewLevel: number,
	NewRankTitle: string,
	UnlockedItems: { string },
}

export type ProgressionSyncPayload = {
	Profile: ProgressionProfile,
	Event: XpGainEvent?,
	MatchXpEarned: number,
}

export type MasteryInfo = {
	Title: string,
	Color: Color3,
	NextKills: number?,
}

local MAX_LEVEL = 55

local RankBands: { { MinLevel: number, Title: string } } = {
	{ MinLevel = 55, Title = "MARÉCHAL FLOKO" },
	{ MinLevel = 50, Title = "GÉNÉRAL" },
	{ MinLevel = 45, Title = "COLONEL" },
	{ MinLevel = 39, Title = "COMMANDANT" },
	{ MinLevel = 33, Title = "CAPITAINE" },
	{ MinLevel = 27, Title = "LIEUTENANT" },
	{ MinLevel = 21, Title = "SOUS-LIEUTENANT" },
	{ MinLevel = 16, Title = "ADJUDANT" },
	{ MinLevel = 11, Title = "SERGENT" },
	{ MinLevel = 7, Title = "CAPORAL" },
	{ MinLevel = 4, Title = "SOLDAT" },
	{ MinLevel = 1, Title = "RECRUE" },
}

-- Niveau requis pour débloquer chaque arme et grenade dans l'Arsenal
local UnlockLevels: { [string]: number } = {
	M4A1 = 1,
	MAC10 = 1,
	BARRETT50 = 1,
	G34 = 1,
	KARAMBIT = 1,
	FRAG = 1,
	SHOTGUN = 2,
	AK47 = 3,
	SEMTEX = 4,
	STERLING = 6,
	HK33 = 9,
	FLASH = 10,
	SKS = 13,
	HONEY_BADGER = 16,
}

local MasteryTiers: { { MinKills: number, Title: string, Color: Color3 } } = {
	{ MinKills = 100, Title = "DIAMANT", Color = Color3.fromRGB(130, 225, 255) },
	{ MinKills = 50, Title = "OR", Color = Color3.fromRGB(245, 198, 66) },
	{ MinKills = 25, Title = "ARGENT", Color = Color3.fromRGB(206, 214, 224) },
	{ MinKills = 10, Title = "BRONZE", Color = Color3.fromRGB(196, 128, 76) },
	{ MinKills = 0, Title = "STANDARD", Color = Color3.fromRGB(142, 148, 138) },
}

local ProgressionConfig = {
	MaxLevel = MAX_LEVEL,
	UnlockLevels = UnlockLevels,
	Rewards = {
		Kill = 100,
		HeadshotBonus = 50,
		GrenadeKillBonus = 25,
		StreakStepBonus = 25, -- À partir de 3 kills d'affilée (capé à +100)
		StreakCapBonus = 100,
		MatchComplete = 250,
		MatchWinBonus = 300,
		MvpBonus = 200,
	},
	CoinRewards = {
		StartingCoins = 250,
		Kill = 25,
		HeadshotBonus = 15,
		ZombieKill = 12,
		ZombieHeadshotBonus = 8,
		WaveClearBase = 45,
		WaveClearPerWave = 15,
		MatchComplete = 80,
		MatchWinBonus = 120,
		MvpBonus = 60,
	},
}

function ProgressionConfig.GetXpForNextLevel(level: number): number
	if level >= MAX_LEVEL then
		return 0
	end
	local safeLevel = math.max(1, level)
	return 400 + (safeLevel - 1) * 180
end

function ProgressionConfig.GetRankTitle(level: number): string
	for _, band in RankBands do
		if level >= band.MinLevel then
			return band.Title
		end
	end
	return "RECRUE"
end

function ProgressionConfig.ComputeLevelState(totalXp: number): (number, number, number, number)
	local remaining = math.max(0, math.floor(totalXp))
	local level = 1

	while level < MAX_LEVEL do
		local needed = ProgressionConfig.GetXpForNextLevel(level)
		if remaining < needed then
			return level, remaining, needed, math.clamp(remaining / math.max(1, needed), 0, 1)
		end
		remaining -= needed
		level += 1
	end

	return MAX_LEVEL, remaining, 0, 1
end

function ProgressionConfig.GetUnlockLevel(itemId: string): number
	return UnlockLevels[itemId] or 1
end

function ProgressionConfig.IsItemUnlocked(level: number, itemId: string): boolean
	return level >= ProgressionConfig.GetUnlockLevel(itemId)
end

function ProgressionConfig.GetItemsUnlockedBetween(oldLevel: number, newLevel: number): { string }
	local unlocked: { string } = {}
	if newLevel <= oldLevel then
		return unlocked
	end

	for itemId, reqLevel in UnlockLevels do
		if reqLevel > oldLevel and reqLevel <= newLevel then
			local wStats = WeaponConfig.GetById(itemId)
			if wStats ~= nil then
				table.insert(unlocked, wStats.DisplayName)
			else
				local gStats = WeaponConfig.GetGrenadeById(itemId)
				if gStats ~= nil then
					table.insert(unlocked, gStats.DisplayName)
				end
			end
		end
	end

	table.sort(unlocked)
	return unlocked
end

function ProgressionConfig.GetWeaponMastery(kills: number): MasteryInfo
	local currentTier = MasteryTiers[#MasteryTiers]
	local nextThreshold: number? = nil

	for idx, tier in MasteryTiers do
		if kills >= tier.MinKills then
			currentTier = tier
			if idx > 1 then
				nextThreshold = MasteryTiers[idx - 1].MinKills
			end
			break
		end
	end

	return {
		Title = currentTier.Title,
		Color = currentTier.Color,
		NextKills = nextThreshold,
	}
end

return ProgressionConfig
