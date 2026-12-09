--!strict

export type WeaponId = "M4A1" | "MP5" | "INTERVENTION"
export type FireMode = "Auto" | "Semi"

export type RecoilConfig = {
	VerticalMin: number, -- Pitch vers le haut en degrés par tir
	VerticalMax: number,
	HorizontalMax: number, -- Yaw aléatoire gauche/droite en degrés
	AdsMultiplier: number, -- Réduction du recul en visée ADS
	RecoverySpeed: number, -- Vitesse de retour de la caméra
}

export type SpreadConfig = {
	BaseDeg: number, -- Dispersion au jugé (hipfire)
	AdsDeg: number, -- Dispersion en visée (ADS)
	MovePenaltyDeg: number, -- Pénalité de mouvement au jugé
	PerShotDeg: number, -- Augmentation par tir successif
	MaxDeg: number,
	DecayPerSec: number,
}

export type WeaponStats = {
	Id: WeaponId,
	DisplayName: string,
	Category: string,
	Slot: number,
	FireMode: FireMode,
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
	Recoil: RecoilConfig,
	Spread: SpreadConfig,
	ViewmodelColor: Color3,
	ViewmodelSize: Vector3,
}

export type CombatFeedbackPayload = {
	Kind: "Hit" | "Kill",
	IsHeadshot: boolean,
	Damage: number,
	VictimName: string,
}

export type AmmoSyncPayload = {
	WeaponId: WeaponId,
	MagAmmo: number,
	ReserveAmmo: number,
	IsReloading: boolean,
	ReloadDuration: number,
}

local Weapons: { [WeaponId]: WeaponStats } = {
	M4A1 = {
		Id = "M4A1",
		DisplayName = "M4A1 Tactical",
		Category = "Fusil d'assaut",
		Slot = 1,
		FireMode = "Auto",
		Damage = 28,
		HeadshotMultiplier = 1.5,
		FireRateRPM = 780,
		Range = 450,
		MagazineSize = 30,
		MaxReserveAmmo = 120,
		ReloadTime = 2.1,
		EquipTime = 0.3,
		BaseFOV = 75,
		AdsFOV = 52,
		AdsSpeed = 16,
		AdsSensitivityMultiplier = 0.65,
		WalkSpeed = 15,
		SprintSpeed = 23,
		AdsMoveSpeed = 10.5,
		Recoil = {
			VerticalMin = 0.85,
			VerticalMax = 1.25,
			HorizontalMax = 0.45,
			AdsMultiplier = 0.65,
			RecoverySpeed = 14,
		},
		Spread = {
			BaseDeg = 2.2,
			AdsDeg = 0.18,
			MovePenaltyDeg = 1.6,
			PerShotDeg = 0.32,
			MaxDeg = 5.5,
			DecayPerSec = 9.0,
		},
		ViewmodelColor = Color3.fromRGB(58, 63, 70),
		ViewmodelSize = Vector3.new(0.32, 0.42, 2.35),
	},

	MP5 = {
		Id = "MP5",
		DisplayName = "Lachmann MP5",
		Category = "Mitraillette (SMG)",
		Slot = 2,
		FireMode = "Auto",
		Damage = 23,
		HeadshotMultiplier = 1.4,
		FireRateRPM = 920,
		Range = 240,
		MagazineSize = 35,
		MaxReserveAmmo = 140,
		ReloadTime = 1.7,
		EquipTime = 0.22,
		BaseFOV = 75,
		AdsFOV = 60,
		AdsSpeed = 20,
		AdsSensitivityMultiplier = 0.78,
		WalkSpeed = 17,
		SprintSpeed = 25.5,
		AdsMoveSpeed = 13.5,
		Recoil = {
			VerticalMin = 0.7,
			VerticalMax = 1.05,
			HorizontalMax = 0.6,
			AdsMultiplier = 0.7,
			RecoverySpeed = 16,
		},
		Spread = {
			BaseDeg = 1.6,
			AdsDeg = 0.32,
			MovePenaltyDeg = 1.0,
			PerShotDeg = 0.25,
			MaxDeg = 4.6,
			DecayPerSec = 11.0,
		},
		ViewmodelColor = Color3.fromRGB(40, 44, 52),
		ViewmodelSize = Vector3.new(0.3, 0.38, 1.75),
	},

	INTERVENTION = {
		Id = "INTERVENTION",
		DisplayName = "FJX Intervention",
		Category = "Fusil de précision",
		Slot = 3,
		FireMode = "Semi",
		Damage = 88,
		HeadshotMultiplier = 2.0,
		FireRateRPM = 52,
		Range = 1000,
		MagazineSize = 5,
		MaxReserveAmmo = 25,
		ReloadTime = 2.85,
		EquipTime = 0.45,
		BaseFOV = 75,
		AdsFOV = 26,
		AdsSpeed = 11,
		AdsSensitivityMultiplier = 0.34,
		WalkSpeed = 13,
		SprintSpeed = 20.5,
		AdsMoveSpeed = 7.0,
		Recoil = {
			VerticalMin = 3.8,
			VerticalMax = 4.6,
			HorizontalMax = 0.85,
			AdsMultiplier = 0.75,
			RecoverySpeed = 8,
		},
		Spread = {
			BaseDeg = 5.2,
			AdsDeg = 0.02,
			MovePenaltyDeg = 2.8,
			PerShotDeg = 2.0,
			MaxDeg = 8.5,
			DecayPerSec = 6.0,
		},
		ViewmodelColor = Color3.fromRGB(72, 68, 56),
		ViewmodelSize = Vector3.new(0.34, 0.46, 3.1),
	},
}

local LoadoutOrder: { WeaponId } = { "M4A1", "MP5", "INTERVENTION" }

local WeaponConfig = {
	Weapons = Weapons,
	LoadoutOrder = LoadoutOrder,
	Movement = {
		SlideInitialSpeed = 36,
		SlideMinSpeedToTrigger = 17,
		SlideDuration = 0.62,
		SlideCooldown = 0.85,
		SlideCameraDrop = -1.65,
	},
}

function WeaponConfig.GetById(weaponId: string): WeaponStats?
	if weaponId == "M4A1" or weaponId == "MP5" or weaponId == "INTERVENTION" then
		return Weapons[weaponId]
	end
	return nil
end

function WeaponConfig.GetBySlot(slot: number): WeaponStats?
	local id = LoadoutOrder[slot]
	if id ~= nil then
		return Weapons[id]
	end
	return nil
end

function WeaponConfig.GetFireInterval(stats: WeaponStats): number
	return 60 / stats.FireRateRPM
end

return WeaponConfig
