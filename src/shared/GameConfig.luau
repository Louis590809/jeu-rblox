--!strict

export type GameMode = "TDM" | "FFA" | "ZOMBIES"
export type BotDifficulty = "Recruit" | "Regular" | "Veteran"
export type MatchPhase = "ModeSelect" | "Countdown" | "InProgress" | "MatchEnd"
export type TeamId = "TaskForce" | "OpFor" | "FFA" | "Zombie"
export type TeamPreference = "Auto" | "TaskForce" | "OpFor"

export type LobbyTeamCountsPayload = {
	TaskForce: number,
	OpFor: number,
	Auto: number,
}

export type TeamSwitchFeedbackPayload = {
	Success: boolean,
	Team: TeamId?,
	Message: string?,
}

export type ModeDefinition = {
	Id: GameMode,
	DisplayName: string,
	ShortName: string,
	Description: string,
	ScoreLimit: number,
	DurationSeconds: number,
	RespawnDelay: number,
	DefaultCombatants: number,
}

export type DifficultySettings = {
	Id: BotDifficulty,
	DisplayName: string,
	ReactionDelay: number,
	SpreadDeg: number,
	DetectionRange: number,
	BurstShots: number,
	FireRateScale: number,
	MoveSpeed: number,
	StrafeChance: number,
}

export type MatchStatePayload = {
	Phase: MatchPhase,
	Mode: GameMode,
	TimeRemaining: number,
	ScoreLimit: number,
	TeamScores: {
		TaskForce: number,
		OpFor: number,
	},
	LeaderName: string,
	LeaderScore: number,
	WinnerText: string,
	WinnerTeam: TeamId,
	MvpName: string,
	MvpKills: number,
	Difficulty: BotDifficulty,
	TotalCombatants: number,
	CountdownRemaining: number,
	ZombieWave: number,
	ZombiesRemaining: number,
	WaveIntermission: number,
}

export type ScoreboardEntry = {
	Id: string,
	Name: string,
	Team: TeamId,
	IsBot: boolean,
	IsAlive: boolean,
	Level: number,
	Kills: number,
	Deaths: number,
	Score: number,
	Streak: number,
}

export type KillFeedPayload = {
	KillerName: string,
	KillerTeam: TeamId,
	VictimName: string,
	VictimTeam: TeamId,
	WeaponId: string,
	IsHeadshot: boolean,
}

export type StartMatchPayload = {
	Mode: GameMode,
	TotalCombatants: number,
	Difficulty: BotDifficulty,
}

export type SoundPreset = {
	SoundId: string,
	Volume: number,
	PlaybackSpeed: number,
	RollOffMaxDistance: number?,
}

export type TastyCroustyStatePayload = {
	Active: boolean,
	Health: number,
	MaxHealth: number,
	BarricadeLevel: number,
	TurretCount: number,
	FryerLevel: number,
	IncomePerSec: number,
	PlayerWeaponTier: number,
	Notice: string?,
}

local Modes: { [GameMode]: ModeDefinition } = {
	TDM = {
		Id = "TDM",
		DisplayName = "Match à Mort par Équipe",
		ShortName = "MME",
		Description = "Task Force vs OpFor. Première équipe à 40 éliminations.",
		ScoreLimit = 40,
		DurationSeconds = 300,
		RespawnDelay = 2.5,
		DefaultCombatants = 10,
	},
	FFA = {
		Id = "FFA",
		DisplayName = "Mêlée Générale",
		ShortName = "FFA",
		Description = "Chacun pour soi. Premier combattant à 25 éliminations.",
		ScoreLimit = 25,
		DurationSeconds = 300,
		RespawnDelay = 2.0,
		DefaultCombatants = 8,
	},
	ZOMBIES = {
		Id = "ZOMBIES",
		DisplayName = "Défense Tasty Crousty",
		ShortName = "CROUSTY",
		Description = "Défends le Tasty Crousty dans La Cité Floko ! Armes murales, barricades, tourelles et friteuses.",
		ScoreLimit = 999,
		DurationSeconds = 0,
		RespawnDelay = 4.0,
		DefaultCombatants = 1,
	},
}

local Difficulties: { [BotDifficulty]: DifficultySettings } = {
	Recruit = {
		Id = "Recruit",
		DisplayName = "Recrue",
		ReactionDelay = 0.55,
		SpreadDeg = 5.2,
		DetectionRange = 95,
		BurstShots = 3,
		FireRateScale = 0.62,
		MoveSpeed = 14,
		StrafeChance = 0.25,
	},
	Regular = {
		Id = "Regular",
		DisplayName = "Régulier",
		ReactionDelay = 0.30,
		SpreadDeg = 3.0,
		DetectionRange = 135,
		BurstShots = 5,
		FireRateScale = 0.85,
		MoveSpeed = 16,
		StrafeChance = 0.50,
	},
	Veteran = {
		Id = "Veteran",
		DisplayName = "Vétéran",
		ReactionDelay = 0.16,
		SpreadDeg = 1.6,
		DetectionRange = 175,
		BurstShots = 7,
		FireRateScale = 1.0,
		MoveSpeed = 17.5,
		StrafeChance = 0.75,
	},
}

local Teams = {
	TaskForce = {
		Id = "TaskForce" :: TeamId,
		DisplayName = "TASK FORCE 141",
		ShortName = "TF141",
		Color = Color3.fromRGB(68, 158, 255),
		TorsoColor = Color3.fromRGB(45, 92, 148),
		AccentColor = Color3.fromRGB(165, 208, 255),
	},
	OpFor = {
		Id = "OpFor" :: TeamId,
		DisplayName = "OPFOR",
		ShortName = "OPFOR",
		Color = Color3.fromRGB(238, 86, 74),
		TorsoColor = Color3.fromRGB(145, 52, 46),
		AccentColor = Color3.fromRGB(255, 175, 165),
	},
	FFA = {
		Id = "FFA" :: TeamId,
		DisplayName = "MERCENAIRES",
		ShortName = "FFA",
		Color = Color3.fromRGB(245, 198, 72),
		TorsoColor = Color3.fromRGB(82, 88, 96),
		AccentColor = Color3.fromRGB(255, 224, 130),
	},
	Zombie = {
		Id = "Zombie" :: TeamId,
		DisplayName = "INFECTÉS",
		ShortName = "ZOMBIE",
		Color = Color3.fromRGB(125, 214, 92),
		TorsoColor = Color3.fromRGB(66, 78, 56),
		AccentColor = Color3.fromRGB(168, 245, 120),
	},
}

-- Sons configurables : utilisent des assets locaux intégrés Roblox par défaut (zéro erreur de droits)
-- Remplacez par vos propres "rbxassetid://..." du Creator Store si souhaité.
local Sounds: { [string]: SoundPreset } = {
	Fire_M4A1 = {
		SoundId = "rbxasset://sounds/snap.wav",
		Volume = 0.55,
		PlaybackSpeed = 1.18,
		RollOffMaxDistance = 170,
	},
	Fire_AK47 = {
		SoundId = "rbxasset://sounds/snap.wav",
		Volume = 0.64,
		PlaybackSpeed = 0.92,
		RollOffMaxDistance = 178,
	},
	Fire_HK33 = {
		SoundId = "rbxasset://sounds/snap.wav",
		Volume = 0.56,
		PlaybackSpeed = 1.02,
		RollOffMaxDistance = 175,
	},
	Fire_HONEY_BADGER = {
		SoundId = "rbxasset://sounds/snap.wav",
		Volume = 0.42,
		PlaybackSpeed = 1.38,
		RollOffMaxDistance = 135,
	},
	Fire_SKS = {
		SoundId = "rbxasset://sounds/snap.wav",
		Volume = 0.64,
		PlaybackSpeed = 0.84,
		RollOffMaxDistance = 195,
	},
	Fire_MAC10 = {
		SoundId = "rbxasset://sounds/snap.wav",
		Volume = 0.42,
		PlaybackSpeed = 1.76,
		RollOffMaxDistance = 130,
	},
	Fire_STERLING = {
		SoundId = "rbxasset://sounds/snap.wav",
		Volume = 0.46,
		PlaybackSpeed = 1.48,
		RollOffMaxDistance = 145,
	},
	Fire_BARRETT50 = {
		SoundId = "rbxasset://sounds/Launching rocket.wav",
		Volume = 0.78,
		PlaybackSpeed = 1.55,
		RollOffMaxDistance = 260,
	},
	Fire_SHOTGUN = {
		SoundId = "rbxasset://sounds/Launching rocket.wav",
		Volume = 0.68,
		PlaybackSpeed = 1.4,
		RollOffMaxDistance = 160,
	},
	Fire_G34 = {
		SoundId = "rbxasset://sounds/snap.wav",
		Volume = 0.44,
		PlaybackSpeed = 1.48,
		RollOffMaxDistance = 135,
	},
	GrenadeThrow = {
		SoundId = "rbxasset://sounds/button.wav",
		Volume = 0.45,
		PlaybackSpeed = 1.35,
	},
	GrenadeExplosion = {
		SoundId = "rbxasset://sounds/Launching rocket.wav",
		Volume = 0.9,
		PlaybackSpeed = 0.72,
		RollOffMaxDistance = 260,
	},
	GrenadeFlash = {
		SoundId = "rbxasset://sounds/electronicpingshort.wav",
		Volume = 0.85,
		PlaybackSpeed = 2.0,
		RollOffMaxDistance = 190,
	},
	GrenadeBeep = {
		SoundId = "rbxasset://sounds/electronicpingshort.wav",
		Volume = 0.35,
		PlaybackSpeed = 1.85,
		RollOffMaxDistance = 75,
	},
	Reload = {
		SoundId = "rbxasset://sounds/switch.wav",
		Volume = 0.42,
		PlaybackSpeed = 0.95,
	},
	Equip = {
		SoundId = "rbxasset://sounds/clickfast.wav",
		Volume = 0.35,
		PlaybackSpeed = 0.9,
	},
	Slide = {
		SoundId = "rbxasset://sounds/button.wav",
		Volume = 0.3,
		PlaybackSpeed = 0.55,
	},
	Hitmarker = {
		SoundId = "rbxasset://sounds/clickfast.wav",
		Volume = 0.55,
		PlaybackSpeed = 1.75,
	},
	Headshot = {
		SoundId = "rbxasset://sounds/electronicpingshort.wav",
		Volume = 0.65,
		PlaybackSpeed = 1.6,
	},
	KillConfirm = {
		SoundId = "rbxasset://sounds/electronicpingshort.wav",
		Volume = 0.7,
		PlaybackSpeed = 1.15,
	},
	CountdownTick = {
		SoundId = "rbxasset://sounds/clickfast.wav",
		Volume = 0.45,
		PlaybackSpeed = 1.1,
	},
	MatchStart = {
		SoundId = "rbxasset://sounds/electronicpingshort.wav",
		Volume = 0.65,
		PlaybackSpeed = 0.85,
	},
	MatchEnd = {
		SoundId = "rbxasset://sounds/victory.wav",
		Volume = 0.6,
		PlaybackSpeed = 1.0,
	},
	LevelUp = {
		SoundId = "rbxasset://sounds/victory.wav",
		Volume = 0.7,
		PlaybackSpeed = 1.25,
	},
	WallBuy = {
		SoundId = "rbxasset://sounds/electronicpingshort.wav",
		Volume = 0.65,
		PlaybackSpeed = 1.45,
	},
	WaveStart = {
		SoundId = "rbxasset://sounds/electronicpingshort.wav",
		Volume = 0.7,
		PlaybackSpeed = 0.75,
	},
	FlokoTransform = {
		SoundId = "rbxasset://sounds/electronicpingshort.wav",
		Volume = 0.45,
		PlaybackSpeed = 1.65,
		RollOffMaxDistance = 95,
	},
	ZombieSwipe = {
		SoundId = "rbxasset://sounds/snap.wav",
		Volume = 0.45,
		PlaybackSpeed = 0.65,
		RollOffMaxDistance = 65,
	},
	Fire_KNIFE = {
		SoundId = "rbxasset://sounds/button.wav",
		Volume = 0.5,
		PlaybackSpeed = 1.65,
		RollOffMaxDistance = 45,
	},
	Fire_KARAMBIT = {
		SoundId = "rbxasset://sounds/button.wav",
		Volume = 0.5,
		PlaybackSpeed = 1.85,
		RollOffMaxDistance = 45,
	},
	AmmoPickup = {
		SoundId = "rbxasset://sounds/electronicpingshort.wav",
		Volume = 0.6,
		PlaybackSpeed = 1.55,
	},
}

local GameConfig = {
	Branding = {
		GameTitle = "FLOKO WAR",
		Subtitle = "A ROBLOX MILITARY SHOOTER",
		-- Importez assets/floko-war-cover.png dans Asset Manager -> Images puis collez "rbxassetid://VOTRE_ID" ici
		CoverImageId = "",
	},

	Modes = Modes,
	Difficulties = Difficulties,
	Teams = Teams,
	Sounds = Sounds,

	CombatantOptions = { 4, 6, 8, 10, 12 },

	Match = {
		CountdownSeconds = 3,
		PostMatchSeconds = 8,
		PointsPerKill = 100,
		PointsHeadshotBonus = 50,
		SpawnProtectionSeconds = 1.5,
	},

	Zombies = {
		StartingPoints = 500,
		HitPoints = 10,
		KillPoints = 65,
		HeadshotPoints = 110,
		WaveClearBonus = 200,
		BaseCount = 6,
		CountPerWave = 4,
		MaxConcurrentAlive = 14,
		BaseHealth = 100,
		HealthPerWave = 38,
		BaseSpeed = 9.0,
		SpeedPerWave = 0.45,
		MaxSpeed = 16.5,
		AttackDamage = 26,
		AttackRange = 5.4,
		AttackCooldown = 1.15,
		IntermissionSeconds = 8,
		KillXp = 45,
		HeadshotXpBonus = 20,
		WaveClearXp = 140,
		AmmoDropChance = 0.16,
		TankAmmoDropChance = 0.45,
		AmmoDropDuration = 22,
	},

	TastyCrousty = {
		CenterPosition = Vector3.new(0, 0, 0),
		MaxHealth = 1500,
		FlokoBaseDamage = 26,
		FlokoAttackRange = 11.5,
		BarricadeCosts = { 400, 900, 1600 },
		BarricadeBonusMaxHp = { 250, 400, 600 },
		BarbedWireDps = 18,
		TurretCosts = { 650, 1100, 1650, 2300 },
		TurretRange = 58,
		TurretDamage = 34,
		TurretFireInterval = 0.42,
		FryerCosts = { 450, 950, 1700 },
		FryerIncomePerSec = { 12, 28, 52 },
		RepairCost = 350,
		RepairAmount = 420,
		WeaponUpgradeCosts = { 1200, 2400, 3800 },
		WeaponDamageMultipliers = { 1.30, 1.65, 2.05 },
	},

	WallBuys = {
		{ WeaponId = "MAC10", Cost = 750, AmmoCost = 375 },
		{ WeaponId = "STERLING", Cost = 1000, AmmoCost = 500 },
		{ WeaponId = "SHOTGUN", Cost = 1200, AmmoCost = 600 },
		{ WeaponId = "AK47", Cost = 1350, AmmoCost = 675 },
		{ WeaponId = "HK33", Cost = 1500, AmmoCost = 750 },
		{ WeaponId = "SKS", Cost = 1650, AmmoCost = 825 },
		{ WeaponId = "HONEY_BADGER", Cost = 1850, AmmoCost = 925 },
		{ WeaponId = "BARRETT50", Cost = 2400, AmmoCost = 1100 },
	},

	HealthRegen = {
		DelaySeconds = 4.5,
		HealPerSecond = 25,
		MaxHealth = 100,
	},

	Movement = {
		SlideCancelMinElapsed = 0.12,
		SlideCancelCooldown = 0.25,
	},

	BotNames = {
		"Ghost",
		"Soap",
		"Price",
		"Roach",
		"Frost",
		"Sandman",
		"Viper",
		"Nomad",
		"Spectre",
		"Makarov",
		"Yuri",
		"Falcon",
	},
}

function GameConfig.GetMode(modeId: string): ModeDefinition?
	if modeId == "TDM" or modeId == "FFA" or modeId == "ZOMBIES" then
		return Modes[modeId]
	end
	return nil
end

function GameConfig.GetDifficulty(diffId: string): DifficultySettings?
	if diffId == "Recruit" or diffId == "Regular" or diffId == "Veteran" then
		return Difficulties[diffId]
	end
	return nil
end

return GameConfig
