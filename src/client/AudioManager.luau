--!strict

local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local AudioManager = {}

local soundContainer: Folder = (function(): Folder
	local existing = SoundService:FindFirstChild("CoD_Audio")
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "CoD_Audio"
	created.Parent = SoundService
	return created
end)()

local fxFolder: Folder = (function(): Folder
	local existing = Workspace:FindFirstChild("FPS_ClientFX")
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "FPS_ClientFX"
	created.Parent = Workspace
	return created
end)()

local function playSoundInstance(presetKey: string, parent: Instance, is3D: boolean): ()
	local preset = GameConfig.Sounds[presetKey]
	if preset == nil or preset.SoundId == "" then
		return
	end

	local sound = Instance.new("Sound")
	sound.Name = "SFX_" .. presetKey
	sound.SoundId = preset.SoundId
	sound.Volume = preset.Volume
	sound.PlaybackSpeed = preset.PlaybackSpeed

	if is3D then
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = 12
		sound.RollOffMaxDistance = preset.RollOffMaxDistance or 160
	end

	sound.Parent = parent
	sound:Play()

	sound.Ended:Once(function()
		if sound.Parent ~= nil then
			sound:Destroy()
		end
	end)

	-- Sécurité de nettoyage si le son ne démarre pas ou échoue au chargement
	task.delay(4, function()
		if sound.Parent ~= nil then
			sound:Destroy()
		end
	end)
end

function AudioManager.Play2D(presetKey: string): ()
	playSoundInstance(presetKey, soundContainer, false)
end

function AudioManager.PlayWeaponFireLocal(weaponId: string): ()
	playSoundInstance("Fire_" .. weaponId, soundContainer, false)
end

function AudioManager.Play3D(presetKey: string, worldPos: Vector3): ()
	local anchor = Instance.new("Part")
	anchor.Name = "SoundAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Position = worldPos
	anchor.Parent = fxFolder

	playSoundInstance(presetKey, anchor, true)

	task.delay(2.5, function()
		if anchor.Parent ~= nil then
			anchor:Destroy()
		end
	end)
end

function AudioManager.PlayWeaponFire3D(weaponId: string, worldPos: Vector3): ()
	AudioManager.Play3D("Fire_" .. weaponId, worldPos)
end

return AudioManager
