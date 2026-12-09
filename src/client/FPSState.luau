--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)

export type WeaponId = WeaponConfig.WeaponId
export type MatchPhase = GameConfig.MatchPhase

export type Snapshot = {
	WeaponId: WeaponId,
	MagAmmo: number,
	ReserveAmmo: number,
	IsReloading: boolean,
	ReloadEndTime: number,
	ReloadDuration: number,
	AdsAlpha: number,
	CurrentSpreadDeg: number,
	IsSprinting: boolean,
	IsSliding: boolean,
	MatchPhase: MatchPhase,
}

export type Listener = (snapshot: Snapshot) -> ()

local currentSnapshot: Snapshot = {
	WeaponId = "M4A1",
	MagAmmo = WeaponConfig.Weapons.M4A1.MagazineSize,
	ReserveAmmo = WeaponConfig.Weapons.M4A1.MaxReserveAmmo,
	IsReloading = false,
	ReloadEndTime = 0,
	ReloadDuration = WeaponConfig.Weapons.M4A1.ReloadTime,
	AdsAlpha = 0,
	CurrentSpreadDeg = WeaponConfig.Weapons.M4A1.Spread.BaseDeg,
	IsSprinting = false,
	IsSliding = false,
	MatchPhase = "ModeSelect",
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
