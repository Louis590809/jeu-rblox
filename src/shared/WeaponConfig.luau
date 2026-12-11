--!strict

export type WeaponId =
	"M4A1"
	| "AK47"
	| "HK33"
	| "HONEY_BADGER"
	| "SKS"
	| "MAC10"
	| "STERLING"
	| "BARRETT50"
	| "SHOTGUN"
	| "G34"
	| "KARAMBIT"

export type GrenadeId = "FRAG" | "SEMTEX" | "FLASH"
export type WeaponCategory = "AssaultRifle" | "SMG" | "Sniper" | "Shotgun" | "Pistol" | "Melee"
export type LoadoutSlotType = "Primary" | "Secondary" | "Melee"
export type FireMode = "Auto" | "Semi" | "Melee"

export type AttachmentSlot = "Optic" | "Muzzle" | "Underbarrel" | "Magazine"

export type WeaponAttachments = {
	Optic: string?,
	Muzzle: string?,
	Underbarrel: string?,
	Magazine: string?,
}

export type AttachmentMount = {
	Offset: CFrame,
	Scale: number?,
}

export type AttachmentStatModifiers = {
	DamageMult: number?,
	RangeMult: number?,
	RecoilMult: number?,
	SpreadMult: number?,
	AdsSpeedMult: number?,
	MagazineBonus: number?,
}

export type AttachmentDefinition = {
	Id: string,
	Slot: AttachmentSlot,
	DisplayName: string,
	Description: string,
	UnlockKills: number?,
	HideIronSights: boolean?,
	SightOffsetAdjust: Vector3?,
	AdsFOV: number?,
	HasScope: boolean?,
	ScopeZoomFOV: number?,
	StatModifiers: AttachmentStatModifiers?,
}

export type RecoilConfig = {
	VerticalMin: number,
	VerticalMax: number,
	HorizontalMax: number,
	AdsMultiplier: number,
	RecoverySpeed: number,
}

export type SpreadConfig = {
	BaseDeg: number,
	AdsDeg: number,
	MovePenaltyDeg: number,
	PerShotDeg: number,
	MaxDeg: number,
	DecayPerSec: number,
}

export type WeaponStats = {
	Id: WeaponId,
	DisplayName: string,
	Category: WeaponCategory,
	CategoryLabel: string,
	SlotType: LoadoutSlotType,
	ModelStyle: string,
	FireMode: FireMode,
	Pellets: number,
	Damage: number,
	HeadshotMultiplier: number,
	FireRateRPM: number,
	Range: number,
	MagazineSize: number,
	MaxReserveAmmo: number,
	ReloadTime: number,
	EquipTime: number,
	BaseFOV: number,
	AdsFOV: number,
	AdsSpeed: number,
	AdsSensitivityMultiplier: number,
	WalkSpeed: number,
	SprintSpeed: number,
	AdsMoveSpeed: number,
	HasScope: boolean,
	ScopeZoomFOV: number,
	SightEyeDistance: number,
	SightAlignOffset: Vector3,
	MuzzleOffset: Vector3,
	GripHandOffset: Vector3,
	ForendHandOffset: Vector3?,
	HasAddedIronSights: boolean?,
	AttachmentMounts: { [AttachmentSlot]: AttachmentMount },
	SupportedAttachments: { [AttachmentSlot]: { string } }?,
	Recoil: RecoilConfig,
	Spread: SpreadConfig,
	ViewmodelColor: Color3,
	AccentColor: Color3,
	ViewmodelSize: Vector3,
}

export type GrenadeStats = {
	Id: GrenadeId,
	DisplayName: string,
	Description: string,
	FuseTime: number,
	MaxCount: number,
	Damage: number,
	Radius: number,
	ThrowSpeed: number,
	Sticky: boolean,
	FlashDuration: number,
	Color: Color3,
}

export type WeaponSkinId = "DEFAULT" | "NIKE_TECH" | "DESERT_TAN" | "EMBER_STEEL" | "MULTICAM" | "CARBON_GOLD"

export type WeaponSkin = {
	Id: WeaponSkinId,
	DisplayName: string,
	Description: string,
	PriceCoins: number,
	PrimaryColor: Color3?,
	AccentColor: Color3?,
	PrimaryMaterial: Enum.Material?,
	Reflectance: number?,
}

export type LoadoutPayload = {
	PrimaryId: WeaponId,
	SecondaryId: WeaponId,
	MeleeId: WeaponId,
	GrenadeId: GrenadeId,
	PrimarySkinId: WeaponSkinId?,
	SecondarySkinId: WeaponSkinId?,
	Attachments: { [string]: WeaponAttachments }?,
}

export type CombatFeedbackPayload = {
	Kind: "Hit" | "Kill",
	IsHeadshot: boolean,
	Damage: number,
	VictimName: string,
}

export type AmmoSyncPayload = {
	WeaponId: WeaponId,
	SlotIndex: number,
	PrimaryId: WeaponId?,
	SecondaryId: WeaponId,
	MeleeId: WeaponId,
	MagAmmo: number,
	ReserveAmmo: number,
	IsReloading: boolean,
	ReloadDuration: number,
	GrenadeId: GrenadeId,
	GrenadeCount: number,
}

local Weapons: { [WeaponId]: WeaponStats } = {
	M4A1 = {
		Id = "M4A1",
		DisplayName = "M4A1 Carbine",
		Category = "AssaultRifle",
		CategoryLabel = "Fusil d'assaut",
		SlotType = "Primary",
		ModelStyle = "AR_M4",
		FireMode = "Auto",
		Pellets = 1,
		Damage = 28,
		HeadshotMultiplier = 1.5,
		FireRateRPM = 780,
		Range = 450,
		MagazineSize = 30,
		MaxReserveAmmo = 120,
		ReloadTime = 2.1,
		EquipTime = 0.28,
		BaseFOV = 75,
		AdsFOV = 54,
		AdsSpeed = 16,
		AdsSensitivityMultiplier = 0.65,
		WalkSpeed = 15,
		SprintSpeed = 23,
		AdsMoveSpeed = 10.5,
		HasScope = false,
		ScopeZoomFOV = 54,
		SightEyeDistance = 0.56,
		SightAlignOffset = Vector3.new(0, 0.245, 0.12),
		MuzzleOffset = Vector3.new(0, 0.055, -1.17),
		GripHandOffset = Vector3.new(0, -0.20, 0.26),
		ForendHandOffset = Vector3.new(0, -0.02, -0.42),
		AttachmentMounts = {
			Optic = { Offset = CFrame.new(0, 0.155, -0.02), Scale = 1.0 },
			Muzzle = { Offset = CFrame.new(0, 0.055, -1.17), Scale = 0.9 },
			Underbarrel = { Offset = CFrame.new(0, -0.04, -0.48), Scale = 1.0 },
			Magazine = { Offset = CFrame.new(0, -0.18, -0.04), Scale = 1.0 },
		},
		SupportedAttachments = {
			Optic = { "RED_DOT", "HOLO_SIGHT", "ACOG_4X" },
			Muzzle = { "SUPPRESSOR", "COMPENSATOR" },
			Underbarrel = { "VERTICAL_GRIP" },
			Magazine = { "EXTENDED_MAG" },
		},
		Recoil = {
			VerticalMin = 0.8,
			VerticalMax = 1.18,
			HorizontalMax = 0.42,
			AdsMultiplier = 0.65,
			RecoverySpeed = 14,
		},
		Spread = {
			BaseDeg = 2.2,
			AdsDeg = 0.14,
			MovePenaltyDeg = 1.6,
			PerShotDeg = 0.30,
			MaxDeg = 5.2,
			DecayPerSec = 9.5,
		},
		ViewmodelColor = Color3.fromRGB(62, 66, 74),
		AccentColor = Color3.fromRGB(36, 38, 44),
		ViewmodelSize = Vector3.new(0.24, 0.28, 2.15),
	},

	AK47 = {
		Id = "AK47",
		DisplayName = "AK-47 Classique",
		Category = "AssaultRifle",
		CategoryLabel = "Fusil d'assaut",
		SlotType = "Primary",
		ModelStyle = "AR_AK47",
		FireMode = "Auto",
		Pellets = 1,
		Damage = 34,
		HeadshotMultiplier = 1.55,
		FireRateRPM = 620,
		Range = 460,
		MagazineSize = 30,
		MaxReserveAmmo = 120,
		ReloadTime = 2.25,
		EquipTime = 0.30,
		BaseFOV = 75,
		AdsFOV = 54,
		AdsSpeed = 14.5,
		AdsSensitivityMultiplier = 0.65,
		WalkSpeed = 14.6,
		SprintSpeed = 22.5,
		AdsMoveSpeed = 10.0,
		HasScope = false,
		ScopeZoomFOV = 54,
		SightEyeDistance = 0.56,
		SightAlignOffset = Vector3.new(0, 0.240, 0.10),
		MuzzleOffset = Vector3.new(0, 0.06, -1.22),
		GripHandOffset = Vector3.new(0, -0.22, 0.30),
		ForendHandOffset = Vector3.new(0, 0.02, -0.42),
		AttachmentMounts = {
			Optic = { Offset = CFrame.new(0, 0.172, 0.05), Scale = 1.0 },
			Muzzle = { Offset = CFrame.new(0, 0.06, -1.22), Scale = 0.92 },
			Underbarrel = { Offset = CFrame.new(0, -0.01, -0.45), Scale = 1.0 },
			Magazine = { Offset = CFrame.new(0, -0.20, -0.10), Scale = 1.0 },
		},
		SupportedAttachments = {
			Optic = { "RED_DOT", "HOLO_SIGHT", "ACOG_4X" },
			Muzzle = { "SUPPRESSOR", "COMPENSATOR" },
			Underbarrel = { "VERTICAL_GRIP" },
			Magazine = { "EXTENDED_MAG" },
		},
		Recoil = {
			VerticalMin = 1.15,
			VerticalMax = 1.65,
			HorizontalMax = 0.52,
			AdsMultiplier = 0.66,
			RecoverySpeed = 13,
		},
		Spread = {
			BaseDeg = 2.5,
			AdsDeg = 0.18,
			MovePenaltyDeg = 1.8,
			PerShotDeg = 0.34,
			MaxDeg = 5.8,
			DecayPerSec = 9.0,
		},
		ViewmodelColor = Color3.fromRGB(54, 58, 64),
		AccentColor = Color3.fromRGB(128, 76, 40),
		ViewmodelSize = Vector3.new(0.24, 0.30, 2.25),
	},

	HK33 = {
		Id = "HK33",
		DisplayName = "HK33 Tactical",
		Category = "AssaultRifle",
		CategoryLabel = "Fusil d'assaut",
		SlotType = "Primary",
		ModelStyle = "AR_HK33",
		FireMode = "Auto",
		Pellets = 1,
		Damage = 31,
		HeadshotMultiplier = 1.55,
		FireRateRPM = 700,
		Range = 475,
		MagazineSize = 30,
		MaxReserveAmmo = 120,
		ReloadTime = 2.15,
		EquipTime = 0.29,
		BaseFOV = 75,
		AdsFOV = 52,
		AdsSpeed = 15.5,
		AdsSensitivityMultiplier = 0.64,
		WalkSpeed = 14.8,
		SprintSpeed = 22.8,
		AdsMoveSpeed = 10.2,
		HasScope = false,
		ScopeZoomFOV = 52,
		SightEyeDistance = 0.65,
		SightAlignOffset = Vector3.new(0, 0.205, 0.12),
		MuzzleOffset = Vector3.new(0, 0.06, -1.17),
		GripHandOffset = Vector3.new(0, -0.22, 0.32),
		ForendHandOffset = Vector3.new(0, 0.0, -0.48),
		AttachmentMounts = {
			Optic = { Offset = CFrame.new(0, 0.165, 0.05), Scale = 1.0 },
			Muzzle = { Offset = CFrame.new(0, 0.06, -1.17), Scale = 0.9 },
			Underbarrel = { Offset = CFrame.new(0, -0.01, -0.50), Scale = 1.0 },
			Magazine = { Offset = CFrame.new(0, -0.22, -0.11), Scale = 1.0 },
		},
		SupportedAttachments = {
			Optic = { "RED_DOT", "HOLO_SIGHT", "ACOG_4X" },
			Muzzle = { "SUPPRESSOR", "COMPENSATOR" },
			Underbarrel = { "VERTICAL_GRIP" },
			Magazine = { "EXTENDED_MAG" },
		},
		Recoil = {
			VerticalMin = 0.85,
			VerticalMax = 1.24,
			HorizontalMax = 0.38,
			AdsMultiplier = 0.62,
			RecoverySpeed = 14.5,
		},
		Spread = {
			BaseDeg = 2.1,
			AdsDeg = 0.12,
			MovePenaltyDeg = 1.5,
			PerShotDeg = 0.28,
			MaxDeg = 5.0,
			DecayPerSec = 9.8,
		},
		ViewmodelColor = Color3.fromRGB(60, 64, 70),
		AccentColor = Color3.fromRGB(36, 38, 42),
		ViewmodelSize = Vector3.new(0.24, 0.28, 2.20),
	},

	HONEY_BADGER = {
		Id = "HONEY_BADGER",
		DisplayName = "Q Honey Badger",
		Category = "AssaultRifle",
		CategoryLabel = "Fusil d'assaut",
		SlotType = "Primary",
		ModelStyle = "AR_HONEY_BADGER",
		FireMode = "Auto",
		Pellets = 1,
		Damage = 29,
		HeadshotMultiplier = 1.5,
		FireRateRPM = 820,
		Range = 390,
		MagazineSize = 30,
		MaxReserveAmmo = 150,
		ReloadTime = 1.9,
		EquipTime = 0.24,
		BaseFOV = 75,
		AdsFOV = 56,
		AdsSpeed = 18,
		AdsSensitivityMultiplier = 0.68,
		WalkSpeed = 15.8,
		SprintSpeed = 24.0,
		AdsMoveSpeed = 11.5,
		HasScope = false,
		ScopeZoomFOV = 56,
		SightEyeDistance = 0.64,
		SightAlignOffset = Vector3.new(0, 0.223, 0.10),
		MuzzleOffset = Vector3.new(0, 0.05, -1.14),
		GripHandOffset = Vector3.new(0, -0.20, 0.24),
		ForendHandOffset = Vector3.new(0, -0.01, -0.45),
		AttachmentMounts = {
			Optic = { Offset = CFrame.new(0, 0.145, -0.02), Scale = 0.98 },
			Muzzle = { Offset = CFrame.new(0, 0.05, -1.14), Scale = 0.9 },
			Underbarrel = { Offset = CFrame.new(0, -0.01, -0.48), Scale = 1.0 },
			Magazine = { Offset = CFrame.new(0, -0.20, -0.12), Scale = 1.0 },
		},
		SupportedAttachments = {
			Optic = { "RED_DOT", "HOLO_SIGHT" },
			Underbarrel = { "VERTICAL_GRIP" },
			Magazine = { "EXTENDED_MAG" },
		},
		Recoil = {
			VerticalMin = 0.68,
			VerticalMax = 1.02,
			HorizontalMax = 0.36,
			AdsMultiplier = 0.60,
			RecoverySpeed = 16,
		},
		Spread = {
			BaseDeg = 1.9,
			AdsDeg = 0.14,
			MovePenaltyDeg = 1.35,
			PerShotDeg = 0.26,
			MaxDeg = 4.6,
			DecayPerSec = 10.5,
		},
		ViewmodelColor = Color3.fromRGB(178, 160, 118),
		AccentColor = Color3.fromRGB(84, 88, 94),
		ViewmodelSize = Vector3.new(0.22, 0.28, 2.05),
	},

	SKS = {
		Id = "SKS",
		DisplayName = "SKS Marksman",
		Category = "AssaultRifle",
		CategoryLabel = "Fusil semi-auto",
		SlotType = "Primary",
		ModelStyle = "AR_SKS",
		FireMode = "Semi",
		Pellets = 1,
		Damage = 48,
		HeadshotMultiplier = 1.85,
		FireRateRPM = 310,
		Range = 620,
		MagazineSize = 20,
		MaxReserveAmmo = 100,
		ReloadTime = 2.2,
		EquipTime = 0.30,
		BaseFOV = 75,
		AdsFOV = 46,
		AdsSpeed = 15,
		AdsSensitivityMultiplier = 0.56,
		WalkSpeed = 14.5,
		SprintSpeed = 22.0,
		AdsMoveSpeed = 9.5,
		HasScope = false,
		ScopeZoomFOV = 46,
		SightEyeDistance = 0.72,
		SightAlignOffset = Vector3.new(0, 0.171, 0.05),
		MuzzleOffset = Vector3.new(0, 0.08, -1.22),
		GripHandOffset = Vector3.new(0, -0.10, 0.35),
		ForendHandOffset = Vector3.new(0, 0.0, -0.45),
		AttachmentMounts = {
			Optic = { Offset = CFrame.new(0, 0.145, 0.06), Scale = 0.95 },
			Muzzle = { Offset = CFrame.new(0, 0.08, -1.22), Scale = 0.85 },
			Underbarrel = { Offset = CFrame.new(0, 0.01, -0.45), Scale = 0.95 },
			Magazine = { Offset = CFrame.new(0, -0.08, -0.14), Scale = 1.0 },
		},
		SupportedAttachments = {
			Optic = { "RED_DOT", "ACOG_4X" },
			Muzzle = { "SUPPRESSOR", "COMPENSATOR" },
			Magazine = { "EXTENDED_MAG" },
		},
		Recoil = {
			VerticalMin = 1.45,
			VerticalMax = 1.95,
			HorizontalMax = 0.45,
			AdsMultiplier = 0.66,
			RecoverySpeed = 12,
		},
		Spread = {
			BaseDeg = 2.6,
			AdsDeg = 0.05,
			MovePenaltyDeg = 1.8,
			PerShotDeg = 0.55,
			MaxDeg = 6.0,
			DecayPerSec = 9.0,
		},
		ViewmodelColor = Color3.fromRGB(124, 78, 48),
		AccentColor = Color3.fromRGB(46, 48, 52),
		ViewmodelSize = Vector3.new(0.22, 0.26, 2.35),
	},

	MAC10 = {
		Id = "MAC10",
		DisplayName = "MAC-10",
		Category = "SMG",
		CategoryLabel = "Mitraillette",
		SlotType = "Primary",
		ModelStyle = "SMG_MAC10",
		FireMode = "Auto",
		Pellets = 1,
		Damage = 20,
		HeadshotMultiplier = 1.4,
		FireRateRPM = 1080,
		Range = 200,
		MagazineSize = 32,
		MaxReserveAmmo = 160,
		ReloadTime = 1.65,
		EquipTime = 0.19,
		BaseFOV = 75,
		AdsFOV = 60,
		AdsSpeed = 21,
		AdsSensitivityMultiplier = 0.78,
		WalkSpeed = 17.5,
		SprintSpeed = 26.0,
		AdsMoveSpeed = 14.0,
		HasScope = false,
		ScopeZoomFOV = 60,
		SightEyeDistance = 0.58,
		SightAlignOffset = Vector3.new(0, 0.255, 0.30),
		MuzzleOffset = Vector3.new(0, 0.13, -0.78),
		GripHandOffset = Vector3.new(0, -0.22, 0.10),
		ForendHandOffset = Vector3.new(0, -0.02, -0.45),
		AttachmentMounts = {
			Optic = { Offset = CFrame.new(0, 0.24, 0.05), Scale = 0.88 },
			Muzzle = { Offset = CFrame.new(0, 0.13, -0.78), Scale = 0.85 },
			Underbarrel = { Offset = CFrame.new(0, 0.0, -0.45), Scale = 0.85 },
			Magazine = { Offset = CFrame.new(0, -0.45, -0.02), Scale = 1.0 },
		},
		SupportedAttachments = {
			Optic = { "RED_DOT" },
			Muzzle = { "SUPPRESSOR", "COMPENSATOR" },
			Magazine = { "EXTENDED_MAG" },
		},
		Recoil = {
			VerticalMin = 0.62,
			VerticalMax = 0.96,
			HorizontalMax = 0.56,
			AdsMultiplier = 0.66,
			RecoverySpeed = 17,
		},
		Spread = {
			BaseDeg = 1.7,
			AdsDeg = 0.30,
			MovePenaltyDeg = 0.95,
			PerShotDeg = 0.22,
			MaxDeg = 4.6,
			DecayPerSec = 12.0,
		},
		ViewmodelColor = Color3.fromRGB(58, 62, 68),
		AccentColor = Color3.fromRGB(32, 34, 38),
		ViewmodelSize = Vector3.new(0.22, 0.32, 1.35),
	},

	STERLING = {
		Id = "STERLING",
		DisplayName = "Sterling L2A3",
		Category = "SMG",
		CategoryLabel = "Mitraillette",
		SlotType = "Primary",
		ModelStyle = "SMG_STERLING",
		FireMode = "Auto",
		Pellets = 1,
		Damage = 25,
		HeadshotMultiplier = 1.45,
		FireRateRPM = 740,
		Range = 250,
		MagazineSize = 34,
		MaxReserveAmmo = 136,
		ReloadTime = 1.85,
		EquipTime = 0.23,
		BaseFOV = 75,
		AdsFOV = 58,
		AdsSpeed = 19,
		AdsSensitivityMultiplier = 0.74,
		WalkSpeed = 16.8,
		SprintSpeed = 25.2,
		AdsMoveSpeed = 13.0,
		HasScope = false,
		ScopeZoomFOV = 58,
		SightEyeDistance = 0.66,
		SightAlignOffset = Vector3.new(0, 0.168, 0.16),
		MuzzleOffset = Vector3.new(0, 0.095, -0.95),
		GripHandOffset = Vector3.new(0, -0.17, 0.22),
		ForendHandOffset = Vector3.new(0, 0.04, -0.45),
		AttachmentMounts = {
			Optic = { Offset = CFrame.new(0, 0.165, 0.08), Scale = 0.9 },
			Muzzle = { Offset = CFrame.new(0, 0.095, -0.95), Scale = 0.85 },
			Underbarrel = { Offset = CFrame.new(0, 0.02, -0.48), Scale = 0.9 },
			Magazine = { Offset = CFrame.new(-0.18, 0.04, -0.18), Scale = 1.0 },
		},
		SupportedAttachments = {
			Optic = { "RED_DOT", "HOLO_SIGHT" },
			Muzzle = { "SUPPRESSOR", "COMPENSATOR" },
			Magazine = { "EXTENDED_MAG" },
		},
		Recoil = {
			VerticalMin = 0.58,
			VerticalMax = 0.88,
			HorizontalMax = 0.40,
			AdsMultiplier = 0.62,
			RecoverySpeed = 16.5,
		},
		Spread = {
			BaseDeg = 1.6,
			AdsDeg = 0.22,
			MovePenaltyDeg = 0.95,
			PerShotDeg = 0.22,
			MaxDeg = 4.2,
			DecayPerSec = 11.5,
		},
		ViewmodelColor = Color3.fromRGB(56, 60, 66),
		AccentColor = Color3.fromRGB(34, 36, 40),
		ViewmodelSize = Vector3.new(0.24, 0.26, 1.55),
	},

	BARRETT50 = {
		Id = "BARRETT50",
		DisplayName = "Barrett M82 .50",
		Category = "Sniper",
		CategoryLabel = "Fusil de précision",
		SlotType = "Primary",
		ModelStyle = "SNIPER_BARRETT",
		FireMode = "Semi",
		Pellets = 1,
		Damage = 98,
		HeadshotMultiplier = 2.0,
		FireRateRPM = 48,
		Range = 1000,
		MagazineSize = 5,
		MaxReserveAmmo = 25,
		ReloadTime = 2.95,
		EquipTime = 0.44,
		BaseFOV = 75,
		AdsFOV = 20,
		AdsSpeed = 10.5,
		AdsSensitivityMultiplier = 0.26,
		WalkSpeed = 12.8,
		SprintSpeed = 20.0,
		AdsMoveSpeed = 6.5,
		HasScope = true,
		ScopeZoomFOV = 20,
		SightEyeDistance = 0.65,
		SightAlignOffset = Vector3.new(0, 0.212, 0.08),
		MuzzleOffset = Vector3.new(0, 0.06, -1.69),
		GripHandOffset = Vector3.new(0, -0.18, 0.34),
		ForendHandOffset = Vector3.new(0, -0.02, -0.45),
		AttachmentMounts = {
			Optic = { Offset = CFrame.new(0, 0.21, 0.08), Scale = 1.1 },
			Muzzle = { Offset = CFrame.new(0, 0.06, -1.69), Scale = 1.1 },
			Underbarrel = { Offset = CFrame.new(0, -0.05, -0.62), Scale = 1.0 },
			Magazine = { Offset = CFrame.new(0, -0.14, 0.02), Scale = 1.0 },
		},
		SupportedAttachments = {
			Muzzle = { "SUPPRESSOR" },
			Magazine = { "EXTENDED_MAG" },
		},
		Recoil = {
			VerticalMin = 4.1,
			VerticalMax = 4.9,
			HorizontalMax = 0.90,
			AdsMultiplier = 0.75,
			RecoverySpeed = 7.5,
		},
		Spread = {
			BaseDeg = 5.4,
			AdsDeg = 0.01,
			MovePenaltyDeg = 2.9,
			PerShotDeg = 2.1,
			MaxDeg = 8.5,
			DecayPerSec = 6.0,
		},
		ViewmodelColor = Color3.fromRGB(78, 76, 66),
		AccentColor = Color3.fromRGB(38, 40, 44),
		ViewmodelSize = Vector3.new(0.24, 0.32, 2.95),
	},

	SHOTGUN = {
		Id = "SHOTGUN",
		DisplayName = "Pompe Tactique M870",
		Category = "Shotgun",
		CategoryLabel = "Fusil à pompe",
		SlotType = "Primary",
		ModelStyle = "SHOTGUN_PUMP",
		FireMode = "Semi",
		Pellets = 8,
		Damage = 18,
		HeadshotMultiplier = 1.35,
		FireRateRPM = 92,
		Range = 95,
		MagazineSize = 8,
		MaxReserveAmmo = 32,
		ReloadTime = 2.25,
		EquipTime = 0.30,
		BaseFOV = 75,
		AdsFOV = 60,
		AdsSpeed = 16,
		AdsSensitivityMultiplier = 0.78,
		WalkSpeed = 15.8,
		SprintSpeed = 24.0,
		AdsMoveSpeed = 11.5,
		HasScope = false,
		ScopeZoomFOV = 60,
		SightEyeDistance = 0.68,
		SightAlignOffset = Vector3.new(0, 0.165, 0.08),
		MuzzleOffset = Vector3.new(0, 0.11, -1.17),
		GripHandOffset = Vector3.new(0, -0.10, 0.35),
		ForendHandOffset = Vector3.new(0, 0.01, -0.50),
		HasAddedIronSights = true,
		AttachmentMounts = {
			Optic = { Offset = CFrame.new(0, 0.145, 0.05), Scale = 0.95 },
			Muzzle = { Offset = CFrame.new(0, 0.11, -1.17), Scale = 0.95 },
			Underbarrel = { Offset = CFrame.new(0, 0.02, -0.55), Scale = 0.95 },
			Magazine = { Offset = CFrame.new(0, 0.04, -0.35), Scale = 1.0 },
		},
		SupportedAttachments = {
			Optic = { "RED_DOT", "HOLO_SIGHT" },
			Muzzle = { "SUPPRESSOR" },
		},
		Recoil = {
			VerticalMin = 2.8,
			VerticalMax = 3.5,
			HorizontalMax = 0.9,
			AdsMultiplier = 0.78,
			RecoverySpeed = 11,
		},
		Spread = {
			BaseDeg = 4.6,
			AdsDeg = 2.6,
			MovePenaltyDeg = 1.1,
			PerShotDeg = 0.8,
			MaxDeg = 7.0,
			DecayPerSec = 8.0,
		},
		ViewmodelColor = Color3.fromRGB(52, 56, 62),
		AccentColor = Color3.fromRGB(34, 36, 40),
		ViewmodelSize = Vector3.new(0.22, 0.26, 2.15),
	},

	G34 = {
		Id = "G34",
		DisplayName = "Glock 34 Gen 6",
		Category = "Pistol",
		CategoryLabel = "Arme de poing",
		SlotType = "Secondary",
		ModelStyle = "PISTOL_G34",
		FireMode = "Semi",
		Pellets = 1,
		Damage = 28,
		HeadshotMultiplier = 1.65,
		FireRateRPM = 430,
		Range = 215,
		MagazineSize = 17,
		MaxReserveAmmo = 68,
		ReloadTime = 1.45,
		EquipTime = 0.18,
		BaseFOV = 75,
		AdsFOV = 62,
		AdsSpeed = 22,
		AdsSensitivityMultiplier = 0.82,
		WalkSpeed = 17.6,
		SprintSpeed = 26.0,
		AdsMoveSpeed = 14.5,
		HasScope = false,
		ScopeZoomFOV = 62,
		SightEyeDistance = 0.72,
		SightAlignOffset = Vector3.new(0, 0.176, 0.16),
		MuzzleOffset = Vector3.new(0, 0.12, -0.47),
		GripHandOffset = Vector3.new(0, -0.18, 0.22),
		AttachmentMounts = {
			Optic = { Offset = CFrame.new(0, 0.182, 0.16), Scale = 0.75 },
			Muzzle = { Offset = CFrame.new(0, 0.12, -0.47), Scale = 0.72 },
			Underbarrel = { Offset = CFrame.new(0, 0.04, -0.28), Scale = 0.75 },
			Magazine = { Offset = CFrame.new(0, -0.24, 0.24), Scale = 0.9 },
		},
		SupportedAttachments = {
			Optic = { "RED_DOT" },
			Muzzle = { "SUPPRESSOR", "COMPENSATOR" },
			Magazine = { "EXTENDED_MAG" },
		},
		Recoil = {
			VerticalMin = 0.92,
			VerticalMax = 1.32,
			HorizontalMax = 0.38,
			AdsMultiplier = 0.64,
			RecoverySpeed = 16,
		},
		Spread = {
			BaseDeg = 1.75,
			AdsDeg = 0.20,
			MovePenaltyDeg = 0.88,
			PerShotDeg = 0.34,
			MaxDeg = 4.4,
			DecayPerSec = 11.2,
		},
		ViewmodelColor = Color3.fromRGB(52, 56, 64),
		AccentColor = Color3.fromRGB(32, 34, 38),
		ViewmodelSize = Vector3.new(0.16, 0.22, 0.86),
	},

	KARAMBIT = {
		Id = "KARAMBIT",
		DisplayName = "Karambit",
		Category = "Melee",
		CategoryLabel = "Corps à corps",
		SlotType = "Melee",
		ModelStyle = "MELEE_KARAMBIT",
		FireMode = "Melee",
		Pellets = 1,
		Damage = 165,
		HeadshotMultiplier = 1.75,
		FireRateRPM = 130,
		Range = 8.5,
		MagazineSize = 0,
		MaxReserveAmmo = 0,
		ReloadTime = 0,
		EquipTime = 0.12,
		BaseFOV = 75,
		AdsFOV = 75,
		AdsSpeed = 16,
		AdsSensitivityMultiplier = 1.0,
		WalkSpeed = 20.8,
		SprintSpeed = 30.8,
		AdsMoveSpeed = 20.8,
		HasScope = false,
		ScopeZoomFOV = 75,
		SightEyeDistance = 0.85,
		SightAlignOffset = Vector3.new(0, 0.1, 0),
		MuzzleOffset = Vector3.new(0, 0.0, -0.48),
		GripHandOffset = Vector3.new(0, 0.02, 0.04),
		AttachmentMounts = {},
		Recoil = {
			VerticalMin = 0,
			VerticalMax = 0,
			HorizontalMax = 0,
			AdsMultiplier = 1,
			RecoverySpeed = 16,
		},
		Spread = {
			BaseDeg = 0,
			AdsDeg = 0,
			MovePenaltyDeg = 0,
			PerShotDeg = 0,
			MaxDeg = 0,
			DecayPerSec = 10,
		},
		ViewmodelColor = Color3.fromRGB(215, 220, 228),
		AccentColor = Color3.fromRGB(32, 34, 38),
		ViewmodelSize = Vector3.new(0.10, 0.16, 0.72),
	},
}

-- Catalogue extensible d'équipements / accessoires d'armes (Optiques, Canons, Poignées, Chargeurs)
local Attachments: { [string]: AttachmentDefinition } = {
	RED_DOT = {
		Id = "RED_DOT",
		Slot = "Optic",
		DisplayName = "Viseur Point Rouge",
		Description = "Optique réflexe claire pour acquisition rapide à courte/moyenne portée.",
		UnlockKills = 6,
		HideIronSights = true,
		SightOffsetAdjust = Vector3.new(0, 0.055, 0),
		AdsFOV = 56,
		StatModifiers = { AdsSpeedMult = 1.08, SpreadMult = 0.88 },
	},
	HOLO_SIGHT = {
		Id = "HOLO_SIGHT",
		Slot = "Optic",
		DisplayName = "Viseur Holographique",
		Description = "Cadre tactique large avec réticule lumineux de précision.",
		UnlockKills = 18,
		HideIronSights = true,
		SightOffsetAdjust = Vector3.new(0, 0.062, 0),
		AdsFOV = 52,
		StatModifiers = { SpreadMult = 0.82 },
	},
	ACOG_4X = {
		Id = "ACOG_4X",
		Slot = "Optic",
		DisplayName = "Lunette Tactique 4x",
		Description = "Grossissement optique moyen-longue portée.",
		UnlockKills = 28,
		HideIronSights = true,
		SightOffsetAdjust = Vector3.new(0, 0.068, 0),
		HasScope = true,
		ScopeZoomFOV = 34,
		AdsFOV = 34,
		StatModifiers = { AdsSpeedMult = 0.88, SpreadMult = 0.72 },
	},
	SUPPRESSOR = {
		Id = "SUPPRESSOR",
		Slot = "Muzzle",
		DisplayName = "Silencieux Tactique",
		Description = "Réduit le recul vertical et stabilise la dispersion.",
		UnlockKills = 22,
		StatModifiers = { RecoilMult = 0.84, SpreadMult = 0.88, RangeMult = 0.94 },
	},
	COMPENSATOR = {
		Id = "COMPENSATOR",
		Slot = "Muzzle",
		DisplayName = "Compensateur",
		Description = "Atténue fortement le recul horizontal et vertical.",
		UnlockKills = 3,
		StatModifiers = { RecoilMult = 0.78 },
	},
	VERTICAL_GRIP = {
		Id = "VERTICAL_GRIP",
		Slot = "Underbarrel",
		DisplayName = "Poignée Verticale",
		Description = "Améliore le contrôle en rafale et le tir en mouvement.",
		UnlockKills = 10,
		StatModifiers = { RecoilMult = 0.85, SpreadMult = 0.86 },
	},
	EXTENDED_MAG = {
		Id = "EXTENDED_MAG",
		Slot = "Magazine",
		DisplayName = "Chargeur Grande Capacité",
		Description = "Augmente la capacité du chargeur.",
		UnlockKills = 14,
		StatModifiers = { MagazineBonus = 10, AdsSpeedMult = 0.94 },
	},
}

local AttachmentCatalog: { string } = {
	"RED_DOT",
	"HOLO_SIGHT",
	"ACOG_4X",
	"SUPPRESSOR",
	"COMPENSATOR",
	"VERTICAL_GRIP",
	"EXTENDED_MAG",
}

local Grenades: { [GrenadeId]: GrenadeStats } = {
	FRAG = {
		Id = "FRAG",
		DisplayName = "Grenade Frag",
		Description = "Explosion puissante à retardement (3s). Peut être cuite en maintenant [G].",
		FuseTime = 3.0,
		MaxCount = 2,
		Damage = 135,
		Radius = 22,
		ThrowSpeed = 68,
		Sticky = false,
		FlashDuration = 0,
		Color = Color3.fromRGB(78, 96, 68),
	},
	SEMTEX = {
		Id = "SEMTEX",
		DisplayName = "Semtex",
		Description = "Explosif adhésif (1.8s) qui colle aux murs et aux ennemis.",
		FuseTime = 1.8,
		MaxCount = 2,
		Damage = 130,
		Radius = 20,
		ThrowSpeed = 74,
		Sticky = true,
		FlashDuration = 0,
		Color = Color3.fromRGB(165, 58, 48),
	},
	FLASH = {
		Id = "FLASH",
		DisplayName = "Grenade Flash",
		Description = "Aveugle les joueurs et étourdit les bots proches pendant 3.2s.",
		FuseTime = 1.4,
		MaxCount = 2,
		Damage = 5,
		Radius = 32,
		ThrowSpeed = 72,
		Sticky = false,
		FlashDuration = 3.2,
		Color = Color3.fromRGB(175, 182, 192),
	},
}

local PrimaryCatalog: { WeaponId } = {
	"M4A1",
	"AK47",
	"HK33",
	"HONEY_BADGER",
	"SKS",
	"MAC10",
	"STERLING",
	"BARRETT50",
	"SHOTGUN",
}

local SecondaryCatalog: { WeaponId } = {
	"G34",
}

local MeleeCatalog: { WeaponId } = {
	"KARAMBIT",
}

local GrenadeCatalog: { GrenadeId } = {
	"FRAG",
	"SEMTEX",
	"FLASH",
}

local CategoryTabs = {
	{ Id = "AssaultRifle", Label = "Fusils d'assaut" },
	{ Id = "SMG", Label = "Mitraillettes" },
	{ Id = "Sniper", Label = "Snipers" },
	{ Id = "Shotgun", Label = "Pompes" },
	{ Id = "Pistol", Label = "Secondaires" },
	{ Id = "Melee", Label = "Couteaux" },
}

local DefaultLoadout: LoadoutPayload = {
	PrimaryId = "M4A1",
	SecondaryId = "G34",
	MeleeId = "KARAMBIT",
	GrenadeId = "FRAG",
	PrimarySkinId = "DEFAULT",
	SecondarySkinId = "DEFAULT",
}

local Skins: { [WeaponSkinId]: WeaponSkin } = {
	DEFAULT = {
		Id = "DEFAULT",
		DisplayName = "Standard",
		Description = "Finition usine d'origine.",
		PriceCoins = 0,
	},
	NIKE_TECH = {
		Id = "NIKE_TECH",
		DisplayName = "Tech Gris",
		Description = "Gris chiné mat et garnitures noires assorties au survêtement Floko.",
		PriceCoins = 350,
		PrimaryColor = Color3.fromRGB(168, 174, 182),
		AccentColor = Color3.fromRGB(24, 26, 30),
		PrimaryMaterial = Enum.Material.SmoothPlastic,
	},
	DESERT_TAN = {
		Id = "DESERT_TAN",
		DisplayName = "Sable Tactique",
		Description = "Revêtement sable FDE mat pour opérations urbaines.",
		PriceCoins = 500,
		PrimaryColor = Color3.fromRGB(178, 154, 114),
		AccentColor = Color3.fromRGB(48, 44, 38),
		PrimaryMaterial = Enum.Material.Metal,
	},
	EMBER_STEEL = {
		Id = "EMBER_STEEL",
		DisplayName = "Acier Braise",
		Description = "Acier noirci à chaud avec accents orange braise FLOKO WAR.",
		PriceCoins = 850,
		PrimaryColor = Color3.fromRGB(34, 36, 40),
		AccentColor = Color3.fromRGB(234, 128, 42),
		PrimaryMaterial = Enum.Material.Metal,
		Reflectance = 0.12,
	},
	MULTICAM = {
		Id = "MULTICAM",
		DisplayName = "Camo Opérateur",
		Description = "Vert olive militaire et finitions terre cuite.",
		PriceCoins = 1200,
		PrimaryColor = Color3.fromRGB(92, 102, 74),
		AccentColor = Color3.fromRGB(62, 56, 44),
		PrimaryMaterial = Enum.Material.Metal,
	},
	CARBON_GOLD = {
		Id = "CARBON_GOLD",
		DisplayName = "Carbone Or",
		Description = "Châssis carbone mat avec culasse et finitions or brossé.",
		PriceCoins = 2000,
		PrimaryColor = Color3.fromRGB(24, 26, 28),
		AccentColor = Color3.fromRGB(224, 178, 62),
		PrimaryMaterial = Enum.Material.Metal,
		Reflectance = 0.22,
	},
}

local SkinCatalog: { WeaponSkinId } = {
	"DEFAULT",
	"NIKE_TECH",
	"DESERT_TAN",
	"EMBER_STEEL",
	"MULTICAM",
	"CARBON_GOLD",
}

local WeaponConfig = {
	Weapons = Weapons,
	Grenades = Grenades,
	Skins = Skins,
	SkinCatalog = SkinCatalog,
	Attachments = Attachments,
	AttachmentCatalog = AttachmentCatalog,
	PrimaryCatalog = PrimaryCatalog,
	SecondaryCatalog = SecondaryCatalog,
	MeleeCatalog = MeleeCatalog,
	GrenadeCatalog = GrenadeCatalog,
	CategoryTabs = CategoryTabs,
	DefaultLoadout = DefaultLoadout,
	LoadoutOrder = { "M4A1", "G34", "KARAMBIT" } :: { WeaponId },
	Movement = {
		SlideInitialSpeed = 36,
		SlideMinSpeedToTrigger = 17,
		SlideDuration = 0.62,
		SlideCooldown = 0.85,
		SlideCameraDrop = -1.65,
	},
}

function WeaponConfig.GetSkinById(skinId: string?): WeaponSkin
	if typeof(skinId) == "string" then
		local found = (Skins :: { [string]: WeaponSkin })[skinId]
		if found ~= nil then
			return found
		end
	end
	return Skins.DEFAULT
end

function WeaponConfig.GetById(weaponId: string): WeaponStats?
	local found = (Weapons :: { [string]: WeaponStats })[weaponId]
	return found
end

function WeaponConfig.GetAttachmentById(attachmentId: string?): AttachmentDefinition?
	if typeof(attachmentId) ~= "string" then
		return nil
	end
	return Attachments[attachmentId]
end

function WeaponConfig.GetAttachmentUnlockKills(attachmentId: string): number
	local def = Attachments[attachmentId]
	if def ~= nil and def.UnlockKills ~= nil then
		return def.UnlockKills
	end
	return 0
end

function WeaponConfig.IsAttachmentUnlocked(weaponKills: number, attachmentId: string): boolean
	return weaponKills >= WeaponConfig.GetAttachmentUnlockKills(attachmentId)
end

function WeaponConfig.IsAttachmentSupported(weaponId: string, attachmentId: string): boolean
	local stats = Weapons[weaponId :: WeaponId]
	local def = Attachments[attachmentId]
	if stats == nil or def == nil or stats.SupportedAttachments == nil then
		return false
	end
	local list = (stats.SupportedAttachments :: { [string]: { string }? })[def.Slot]
	if list == nil then
		return false
	end
	return table.find(list, attachmentId) ~= nil
end

function WeaponConfig.ResolveEffectiveStats(baseStats: WeaponStats, equipped: WeaponAttachments?): WeaponStats
	if equipped == nil then
		return baseStats
	end

	local resolved = table.clone(baseStats)
	local recoil = table.clone(baseStats.Recoil)
	local spread = table.clone(baseStats.Spread)
	resolved.Recoil = recoil
	resolved.Spread = spread

	local slotOrder: { AttachmentSlot } = { "Optic", "Muzzle", "Underbarrel", "Magazine" }
	for _, slot in slotOrder do
		local attId = (equipped :: { [string]: string? })[slot]
		local def = WeaponConfig.GetAttachmentById(attId)
		if def ~= nil then
			local mods = def.StatModifiers
			if mods ~= nil then
				if mods.DamageMult ~= nil then
					resolved.Damage = math.round(resolved.Damage * mods.DamageMult)
				end
				if mods.RangeMult ~= nil then
					resolved.Range = resolved.Range * mods.RangeMult
				end
				if mods.RecoilMult ~= nil then
					recoil.VerticalMin *= mods.RecoilMult
					recoil.VerticalMax *= mods.RecoilMult
					recoil.HorizontalMax *= mods.RecoilMult
				end
				if mods.SpreadMult ~= nil then
					spread.BaseDeg *= mods.SpreadMult
					spread.AdsDeg *= mods.SpreadMult
					spread.MovePenaltyDeg *= mods.SpreadMult
				end
				if mods.AdsSpeedMult ~= nil then
					resolved.AdsSpeed *= mods.AdsSpeedMult
				end
				if mods.MagazineBonus ~= nil and resolved.MagazineSize > 0 then
					resolved.MagazineSize += mods.MagazineBonus
				end
			end

			if slot == "Optic" then
				local mount = baseStats.AttachmentMounts.Optic
				if mount ~= nil and def.SightOffsetAdjust ~= nil then
					resolved.SightAlignOffset = mount.Offset.Position + def.SightOffsetAdjust
				end
				if def.AdsFOV ~= nil then
					resolved.AdsFOV = def.AdsFOV
				end
				if def.HasScope ~= nil then
					resolved.HasScope = def.HasScope
				end
				if def.ScopeZoomFOV ~= nil then
					resolved.ScopeZoomFOV = def.ScopeZoomFOV
				end
			end
		end
	end

	return resolved
end

function WeaponConfig.GetGrenadeById(grenadeId: string): GrenadeStats?
	local found = (Grenades :: { [string]: GrenadeStats })[grenadeId]
	return found
end

function WeaponConfig.GetFireInterval(stats: WeaponStats): number
	return 60 / stats.FireRateRPM
end

return WeaponConfig
