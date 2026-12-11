--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)

export type WeaponId = WeaponConfig.WeaponId
export type WeaponSkinId = WeaponConfig.WeaponSkinId
export type WeaponAttachments = WeaponConfig.WeaponAttachments
export type GrenadeId = WeaponConfig.GrenadeId
export type MatchPhase = GameConfig.MatchPhase

export type Snapshot = {
	PrimaryId: WeaponId?,
	SecondaryId: WeaponId,
	MeleeId: WeaponId,
	EquippedSlot: number,
	WeaponId: WeaponId,
	EquippedSkins: { [string]: WeaponSkinId },
	EquippedAttachments: { [string]: WeaponAttachments },
	MagAmmo: number,
	ReserveAmmo: number,
	IsReloading: boolean,
	ReloadEndTime: number,
	ReloadDuration: number,
	GrenadeId: GrenadeId,
	GrenadeCount: number,
	IsCookingGrenade: boolean,
	GrenadeCookAlpha: number,
	AdsAlpha: number,
	IsScopeActive: boolean,
	IsHoldingBreath: boolean,
	ScopeHoldBreathAlpha: number,
	CurrentSpreadDeg: number,
	IsSprinting: boolean,
	IsSliding: boolean,
	MatchPhase: MatchPhase,
	IsArsenalOpen: boolean,
	IsTeamSelectOpen: boolean,
}

export type Listener = (snapshot: Snapshot) -> ()

local defaultPrimary = WeaponConfig.DefaultLoadout.PrimaryId
local defaultSecondary = WeaponConfig.DefaultLoadout.SecondaryId
local defaultMelee = WeaponConfig.DefaultLoadout.MeleeId
local defaultGrenade = WeaponConfig.DefaultLoadout.GrenadeId

local currentSnapshot: Snapshot = {
	PrimaryId = defaultPrimary,
	SecondaryId = defaultSecondary,
	MeleeId = defaultMelee,
	EquippedSlot = 1,
	WeaponId = defaultPrimary,
	EquippedSkins = {},
	EquippedAttachments = {},
	MagAmmo = WeaponConfig.Weapons[defaultPrimary].MagazineSize,
	ReserveAmmo = WeaponConfig.Weapons[defaultPrimary].MaxReserveAmmo,
	IsReloading = false,
	ReloadEndTime = 0,
	ReloadDuration = WeaponConfig.Weapons[defaultPrimary].ReloadTime,
	GrenadeId = defaultGrenade,
	GrenadeCount = WeaponConfig.Grenades[defaultGrenade].MaxCount,
	IsCookingGrenade = false,
	GrenadeCookAlpha = 0,
	AdsAlpha = 0,
	IsScopeActive = false,
	IsHoldingBreath = false,
	ScopeHoldBreathAlpha = 1,
	CurrentSpreadDeg = WeaponConfig.Weapons[defaultPrimary].Spread.BaseDeg,
	IsSprinting = false,
	IsSliding = false,
	MatchPhase = "ModeSelect",
	IsArsenalOpen = false,
	IsTeamSelectOpen = false,
}

local listeners: { Listener } = {}

local FPSState = {}

function FPSState.Get(): Snapshot
	return currentSnapshot
end

function FPSState.Notify(): ()
	for _, callback in listeners do
		callback(currentSnapshot)
	end
end

function FPSState.Subscribe(callback: Listener): () -> ()
	table.insert(listeners, callback)
	callback(currentSnapshot)

	return function()
		local index = table.find(listeners, callback)
		if index ~= nil then
			table.remove(listeners, index)
		end
	end
end

return FPSState
