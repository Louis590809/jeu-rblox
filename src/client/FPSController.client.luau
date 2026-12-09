--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)
local AudioManager = require(script.Parent.AudioManager)
local FPSState = require(script.Parent.FPSState)

type WeaponId = WeaponConfig.WeaponId
type WeaponStats = WeaponConfig.WeaponStats
type AmmoSyncPayload = WeaponConfig.AmmoSyncPayload
type MatchStatePayload = GameConfig.MatchStatePayload

local RENDER_STEP_NAME = "CoD_FPSController_Render"
local SPRINT_FOV_BONUS = 5.0

local localPlayer = Players.LocalPlayer
local rng = Random.new()

local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
local shootRemote = remotesFolder:WaitForChild("Shoot") :: RemoteEvent
local reloadRemote = remotesFolder:WaitForChild("Reload") :: RemoteEvent
local switchWeaponRemote = remotesFolder:WaitForChild("SwitchWeapon") :: RemoteEvent
local ammoUpdateRemote = remotesFolder:WaitForChild("AmmoUpdate") :: RemoteEvent
local bulletFXRemote = remotesFolder:WaitForChild("BulletFX") :: RemoteEvent
local matchStateRemote = remotesFolder:WaitForChild("MatchStateUpdate") :: RemoteEvent

local clientFxFolder: Folder = (function(): Folder
	local existing = Workspace:FindFirstChild("FPS_ClientFX")
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "FPS_ClientFX"
	created.Parent = Workspace
	return created
end)()

-- État local du contrôleur
local isFireHeld = false
local isAdsHeld = false
local isSprintHeld = false

local lastFireClock = 0
local equipReadyClock = 0
local equipAnimAlpha = 0

-- État du recul caméra (en radians)
local pendingRecoilPitch = 0
local pendingRecoilYaw = 0
local accumulatedRecoilPitch = 0

-- État du slide & slide cancel
local isSliding = false
local slideStartTime = 0
local slideEndTime = 0
local nextSlideAllowedTime = 0
local slideDirection = Vector3.zero
local activeSlideVelocity: LinearVelocity? = nil
local activeSlideAttachment: Attachment? = nil
local currentCameraYOffset = 0
local defaultJumpPower: number? = nil
local defaultJumpHeight: number? = nil

-- Viewmodel procédural 1re personne
type ViewmodelRig = {
	Root: Part,
	Barrel: Part,
	Optic: Part,
}
local viewmodel: ViewmodelRig? = nil
local recoilKickZ = 0
local walkBobTime = 0

-- Connexions liées au personnage courant
local characterConnections: { RBXScriptConnection } = {}

local function getCurrentWeapon(): WeaponStats
	local snap = FPSState.Get()
	return WeaponConfig.Weapons[snap.WeaponId]
end

local function isGameplayActive(): boolean
	return FPSState.Get().MatchPhase == "InProgress"
end

local function getAliveCharacterAndHumanoid(): (Model?, Humanoid?, BasePart?)
	local character = localPlayer.Character
	if character == nil then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or humanoid.Health <= 0 or rootPart == nil or not rootPart:IsA("BasePart") then
		return nil, nil, nil
	end
	return character, humanoid, rootPart
end

local function destroyViewmodel(): ()
	if viewmodel ~= nil then
		viewmodel.Root:Destroy()
		viewmodel.Barrel:Destroy()
		viewmodel.Optic:Destroy()
		viewmodel = nil
	end
end

local function applyViewmodelAppearance(stats: WeaponStats): ()
	if viewmodel == nil then
		return
	end
	viewmodel.Root.Color = stats.ViewmodelColor
	viewmodel.Root.Size = stats.ViewmodelSize
	viewmodel.Barrel.Size = Vector3.new(0.11, 0.11, stats.ViewmodelSize.Z * 0.55)
	viewmodel.Optic.Size = if stats.Id == "INTERVENTION"
		then Vector3.new(0.18, 0.2, 0.95)
		else Vector3.new(0.16, 0.16, 0.36)
end

local function ensureViewmodel(): ViewmodelRig
	if viewmodel ~= nil then
		return viewmodel
	end

	local function makePart(name: string, color: Color3, material: Enum.Material): Part
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = material
		part.Color = color
		part.Parent = clientFxFolder
		return part
	end

	local stats = getCurrentWeapon()
	local rig: ViewmodelRig = {
		Root = makePart("VM_Body", stats.ViewmodelColor, Enum.Material.Metal),
		Barrel = makePart("VM_Barrel", Color3.fromRGB(28, 30, 34), Enum.Material.Metal),
		Optic = makePart("VM_Optic", Color3.fromRGB(22, 24, 28), Enum.Material.SmoothPlastic),
	}
	viewmodel = rig
	applyViewmodelAppearance(stats)
	return rig
end

local function spawnBulletTracer(startPos: Vector3, endPos: Vector3, hitNormal: Vector3?, hitFlesh: boolean): ()
	local delta = endPos - startPos
	local distance = delta.Magnitude
	if distance < 0.2 then
		return
	end

	local visualLength = math.min(distance, 180)
	local midPoint = startPos + delta.Unit * (visualLength * 0.5)

	local beamPart = Instance.new("Part")
	beamPart.Name = "BulletTracer"
	beamPart.Anchored = true
	beamPart.CanCollide = false
	beamPart.CanQuery = false
	beamPart.CanTouch = false
	beamPart.CastShadow = false
	beamPart.Material = Enum.Material.Neon
	beamPart.Color = Color3.fromRGB(255, 224, 150)
	beamPart.Transparency = 0.25
	beamPart.Size = Vector3.new(0.055, 0.055, visualLength)
	beamPart.CFrame = CFrame.lookAt(midPoint, endPos)
	beamPart.Parent = clientFxFolder

	local impactPart: Part? = nil
	if hitNormal ~= nil then
		local spark = Instance.new("Part")
		spark.Name = "BulletImpact"
		spark.Anchored = true
		spark.CanCollide = false
		spark.CanQuery = false
		spark.CanTouch = false
		spark.CastShadow = false
		spark.Material = Enum.Material.Neon
		spark.Color = if hitFlesh then Color3.fromRGB(220, 45, 45) else Color3.fromRGB(255, 195, 95)
		spark.Size = Vector3.new(0.22, 0.22, 0.06)
		spark.CFrame = CFrame.lookAt(endPos + hitNormal * 0.03, endPos + hitNormal)
		spark.Parent = clientFxFolder
		impactPart = spark
	end

	task.delay(0.055, function()
		if beamPart.Parent ~= nil then
			beamPart:Destroy()
		end
	end)

	if impactPart ~= nil then
		local capturedImpact = impactPart
		task.delay(0.14, function()
			if capturedImpact.Parent ~= nil then
				capturedImpact:Destroy()
			end
		end)
	end
end

local function stopSlide(): ()
	isSliding = false
	if activeSlideVelocity ~= nil then
		activeSlideVelocity:Destroy()
		activeSlideVelocity = nil
	end
	if activeSlideAttachment ~= nil then
		activeSlideAttachment:Destroy()
		activeSlideAttachment = nil
	end

	local snap = FPSState.Get()
	if snap.IsSliding then
		snap.IsSliding = false
		FPSState.Notify()
	end
end

local function cancelSlide(triggerJump: boolean): ()
	if not isSliding then
		return
	end

	local now = os.clock()
	if (now - slideStartTime) < GameConfig.Movement.SlideCancelMinElapsed then
		return
	end

	local _, humanoid, rootPart = getAliveCharacterAndHumanoid()
	stopSlide()
	nextSlideAllowedTime = now + GameConfig.Movement.SlideCancelCooldown
	currentCameraYOffset = 0

	if humanoid ~= nil then
		humanoid.CameraOffset = Vector3.zero
		if triggerJump and humanoid.FloorMaterial ~= Enum.Material.Air then
			humanoid.Jump = true
		end
	end

	if rootPart ~= nil and not triggerJump then
		-- Laisse une transition fluide vers la vitesse normale sans glissade résiduelle
		local vel = rootPart.AssemblyLinearVelocity
		local stats = getCurrentWeapon()
		local targetPlanarSpeed = if isSprintHeld then stats.SprintSpeed else stats.WalkSpeed
		local flat = Vector3.new(vel.X, 0, vel.Z)
		if flat.Magnitude > targetPlanarSpeed then
			local clamped = flat.Unit * targetPlanarSpeed
			rootPart.AssemblyLinearVelocity = Vector3.new(clamped.X, vel.Y, clamped.Z)
		end
	end
end

local function tryStartSlide(): ()
	if not isGameplayActive() then
		return
	end

	local now = os.clock()
	if isSliding then
		cancelSlide(false)
		return
	end

	if now < nextSlideAllowedTime then
		return
	end

	local _, humanoid, rootPart = getAliveCharacterAndHumanoid()
	if humanoid == nil or rootPart == nil then
		return
	end

	if humanoid.FloorMaterial == Enum.Material.Air then
		return
	end

	local moveDir = humanoid.MoveDirection
	if moveDir.Magnitude < 0.15 then
		return
	end

	local planarVel = Vector3.new(rootPart.AssemblyLinearVelocity.X, 0, rootPart.AssemblyLinearVelocity.Z)
	if not isSprintHeld and planarVel.Magnitude < WeaponConfig.Movement.SlideMinSpeedToTrigger * 0.75 then
		return
	end

	stopSlide()

	local flatDir = Vector3.new(moveDir.X, 0, moveDir.Z)
	if flatDir.Magnitude < 0.05 then
		return
	end
	slideDirection = flatDir.Unit
	isSliding = true
	slideStartTime = now
	slideEndTime = now + WeaponConfig.Movement.SlideDuration
	nextSlideAllowedTime = now + WeaponConfig.Movement.SlideCooldown

	local attachment = Instance.new("Attachment")
	attachment.Name = "FPS_SlideAttachment"
	attachment.Parent = rootPart

	local linVel = Instance.new("LinearVelocity")
	linVel.Name = "FPS_SlideVelocity"
	linVel.Attachment0 = attachment
	linVel.RelativeTo = Enum.ActuatorRelativeTo.World
	linVel.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	linVel.PrimaryTangentAxis = Vector3.new(1, 0, 0)
	linVel.SecondaryTangentAxis = Vector3.new(0, 0, 1)
	linVel.MaxForce = 45000
	local initSpeed = WeaponConfig.Movement.SlideInitialSpeed
	linVel.PlaneVelocity = Vector2.new(slideDirection.X * initSpeed, slideDirection.Z * initSpeed)
	linVel.Parent = rootPart

	activeSlideAttachment = attachment
	activeSlideVelocity = linVel

	AudioManager.Play2D("Slide")

	local snap = FPSState.Get()
	snap.IsSliding = true
	snap.IsSprinting = false
	FPSState.Notify()
end

local function requestReload(): ()
	if not isGameplayActive() then
		return
	end

	local snap = FPSState.Get()
	local stats = getCurrentWeapon()
	if snap.IsReloading then
		return
	end
	if snap.MagAmmo >= stats.MagazineSize or snap.ReserveAmmo <= 0 then
		return
	end

	isAdsHeld = false
	AudioManager.Play2D("Reload")
	reloadRemote:FireServer()
end

local function switchWeaponSlot(slot: number): ()
	local phase = FPSState.Get().MatchPhase
	if phase ~= "InProgress" and phase ~= "Countdown" then
		return
	end

	local targetStats = WeaponConfig.GetBySlot(slot)
	if targetStats == nil then
		return
	end

	local snap = FPSState.Get()
	if snap.WeaponId == targetStats.Id and not snap.IsReloading then
		return
	end

	isFireHeld = false
	isAdsHeld = false
	equipReadyClock = os.clock() + targetStats.EquipTime
	equipAnimAlpha = 1.0

	snap.WeaponId = targetStats.Id
	snap.IsReloading = false
	snap.CurrentSpreadDeg = targetStats.Spread.BaseDeg
	applyViewmodelAppearance(targetStats)
	FPSState.Notify()

	AudioManager.Play2D("Equip")
	switchWeaponRemote:FireServer(targetStats.Id)
end

local function computeSpreadDirection(lookCFrame: CFrame, spreadDeg: number): Vector3
	if spreadDeg <= 0.01 then
		return lookCFrame.LookVector
	end
	local maxRad = math.rad(spreadDeg)
	local angle = rng:NextNumber(0, math.pi * 2)
	local radius = math.sqrt(rng:NextNumber()) * maxRad
	local pitchOffset = math.sin(angle) * radius
	local yawOffset = math.cos(angle) * radius
	return (lookCFrame * CFrame.Angles(pitchOffset, yawOffset, 0)).LookVector.Unit
end

local function tryFireOnce(): ()
	if not isGameplayActive() then
		return
	end

	local character, humanoid, _ = getAliveCharacterAndHumanoid()
	if character == nil or humanoid == nil then
		return
	end

	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end

	local snap = FPSState.Get()
	local stats = getCurrentWeapon()
	if snap.IsReloading then
		return
	end

	local now = os.clock()
	if now < equipReadyClock then
		return
	end

	local interval = WeaponConfig.GetFireInterval(stats)
	if (now - lastFireClock) < interval then
		return
	end

	if snap.MagAmmo <= 0 then
		if snap.ReserveAmmo > 0 then
			requestReload()
		end
		isFireHeld = false
		return
	end

	lastFireClock = now
	snap.MagAmmo = math.max(0, snap.MagAmmo - 1)

	-- Calcul de la dispersion et du tir
	local origin = camera.CFrame.Position
	local shotDirection = computeSpreadDirection(camera.CFrame, snap.CurrentSpreadDeg)

	-- Raycast visuel local immédiat pour le traceur du tireur
	local localParams = RaycastParams.new()
	localParams.FilterType = Enum.RaycastFilterType.Exclude
	localParams.IgnoreWater = true
	localParams.FilterDescendantsInstances = { character, clientFxFolder }

	local localHit = Workspace:Raycast(origin, shotDirection * stats.Range, localParams)
	local tracerStart = if viewmodel ~= nil
		then (viewmodel.Barrel.CFrame * CFrame.new(0, 0, -viewmodel.Barrel.Size.Z * 0.5)).Position
		else (origin + camera.CFrame.RightVector * 0.35 - camera.CFrame.UpVector * 0.25)
	local tracerEnd = if localHit ~= nil then localHit.Position else (origin + shotDirection * stats.Range)
	local hitFlesh = if localHit ~= nil and localHit.Instance.Parent ~= nil
		then localHit.Instance.Parent:FindFirstChildOfClass("Humanoid") ~= nil
		else false

	spawnBulletTracer(tracerStart, tracerEnd, if localHit ~= nil then localHit.Normal else nil, hitFlesh)
	AudioManager.PlayWeaponFireLocal(stats.Id)
	shootRemote:FireServer(origin, shotDirection)

	-- Bloom de dispersion
	snap.CurrentSpreadDeg = math.min(stats.Spread.MaxDeg, snap.CurrentSpreadDeg + stats.Spread.PerShotDeg)

	-- Recul caméra (vertical + horizontal)
	local adsFactor = 1 - (1 - stats.Recoil.AdsMultiplier) * snap.AdsAlpha
	local kickPitchDeg = rng:NextNumber(stats.Recoil.VerticalMin, stats.Recoil.VerticalMax) * adsFactor
	local kickYawDeg = rng:NextNumber(-stats.Recoil.HorizontalMax, stats.Recoil.HorizontalMax) * adsFactor
	pendingRecoilPitch += math.rad(kickPitchDeg)
	pendingRecoilYaw += math.rad(kickYawDeg)
	recoilKickZ = math.min(0.32, recoilKickZ + 0.11 * adsFactor)

	FPSState.Notify()

	if snap.MagAmmo <= 0 and snap.ReserveAmmo > 0 then
		task.defer(requestReload)
	end
end

local function updateFrame(dt: number): ()
	local snap = FPSState.Get()
	local camera = Workspace.CurrentCamera
	local _, humanoid, rootPart = getAliveCharacterAndHumanoid()

	if snap.MatchPhase == "ModeSelect" or snap.MatchPhase == "MatchEnd" then
		destroyViewmodel()
		stopSlide()
		isFireHeld = false
		isAdsHeld = false
		UserInputService.MouseDeltaSensitivity = 1
		return
	end

	if camera == nil or humanoid == nil or rootPart == nil then
		destroyViewmodel()
		return
	end

	local stats = getCurrentWeapon()
	local now = os.clock()

	-- Pendant le compte à rebours, le joueur reste figé sur place en 1re personne
	if snap.MatchPhase == "Countdown" then
		stopSlide()
		isFireHeld = false
		isAdsHeld = false
		humanoid.WalkSpeed = 0
		if defaultJumpPower == nil then
			defaultJumpPower = humanoid.JumpPower
			defaultJumpHeight = humanoid.JumpHeight
		end
		humanoid.JumpPower = 0
		humanoid.JumpHeight = 0
		snap.IsSprinting = false
		snap.AdsAlpha = 0
		camera.FieldOfView = stats.BaseFOV
	else
		if defaultJumpPower ~= nil then
			humanoid.JumpPower = defaultJumpPower
			defaultJumpPower = nil
		end
		if defaultJumpHeight ~= nil then
			humanoid.JumpHeight = defaultJumpHeight
			defaultJumpHeight = nil
		end

		-- Mise à jour du slide actif
		if isSliding then
			local remaining = slideEndTime - now
			if remaining <= 0 or humanoid.FloorMaterial == Enum.Material.Air then
				stopSlide()
			elseif activeSlideVelocity ~= nil then
				local progress = 1 - math.clamp(remaining / WeaponConfig.Movement.SlideDuration, 0, 1)
				local currentSpeed = WeaponConfig.Movement.SlideInitialSpeed * (1 - 0.52 * progress)
				activeSlideVelocity.PlaneVelocity = Vector2.new(
					slideDirection.X * currentSpeed,
					slideDirection.Z * currentSpeed
				)
			end
		end

		-- Détermination du sprint et de la vitesse de déplacement
		local isMoving = humanoid.MoveDirection.Magnitude > 0.1
		local wantsAds = isAdsHeld and not snap.IsReloading and not isSliding
		local canSprint = isSprintHeld
			and isMoving
			and not wantsAds
			and not isFireHeld
			and not snap.IsReloading
			and not isSliding

		if snap.IsSprinting ~= canSprint then
			snap.IsSprinting = canSprint
		end

		if not isSliding then
			if wantsAds then
				humanoid.WalkSpeed = stats.AdsMoveSpeed
			elseif canSprint then
				humanoid.WalkSpeed = stats.SprintSpeed
			else
				humanoid.WalkSpeed = stats.WalkSpeed
			end
		end

		-- Interpolation de l'offset caméra vertical (accroupissement du slide)
		local targetCamY = if isSliding then WeaponConfig.Movement.SlideCameraDrop else 0
		local interpSpeed = if isSliding then 16 else 24
		currentCameraYOffset += (targetCamY - currentCameraYOffset) * math.min(1, dt * interpSpeed)
		humanoid.CameraOffset = Vector3.new(0, currentCameraYOffset, 0)

		-- Interpolation ADS (FOV + sensibilité souris)
		local targetAds = if wantsAds then 1 else 0
		snap.AdsAlpha += (targetAds - snap.AdsAlpha) * math.min(1, dt * stats.AdsSpeed)
		if math.abs(targetAds - snap.AdsAlpha) < 0.002 then
			snap.AdsAlpha = targetAds
		end

		local hipFov = stats.BaseFOV + (if canSprint then SPRINT_FOV_BONUS else 0)
		local desiredFov = hipFov + (stats.AdsFOV - hipFov) * snap.AdsAlpha
		camera.FieldOfView += (desiredFov - camera.FieldOfView) * math.min(1, dt * 16)

		local sensMult = 1 + (stats.AdsSensitivityMultiplier - 1) * snap.AdsAlpha
		UserInputService.MouseDeltaSensitivity = sensMult

		-- Tir automatique maintenu
		if isFireHeld and stats.FireMode == "Auto" then
			tryFireOnce()
		end

		-- Décroissance dynamique de la dispersion (réticule)
		local planarSpeed = Vector3.new(rootPart.AssemblyLinearVelocity.X, 0, rootPart.AssemblyLinearVelocity.Z).Magnitude
		local moveFactor = math.clamp(planarSpeed / math.max(1, stats.SprintSpeed), 0, 1)
		local restingHipSpread = stats.Spread.BaseDeg + (stats.Spread.MovePenaltyDeg * moveFactor)
		local targetRestSpread = restingHipSpread + (stats.Spread.AdsDeg - restingHipSpread) * snap.AdsAlpha

		if snap.CurrentSpreadDeg > targetRestSpread then
			snap.CurrentSpreadDeg = math.max(targetRestSpread, snap.CurrentSpreadDeg - stats.Spread.DecayPerSec * dt)
		else
			snap.CurrentSpreadDeg += (targetRestSpread - snap.CurrentSpreadDeg) * math.min(1, dt * 15)
		end

		-- Application fluide du recul caméra et récupération
		if pendingRecoilPitch > 0.0001 or math.abs(pendingRecoilYaw) > 0.0001 then
			local applyStep = math.min(1, dt * 28)
			local dPitch = pendingRecoilPitch * applyStep
			local dYaw = pendingRecoilYaw * applyStep
			pendingRecoilPitch -= dPitch
			pendingRecoilYaw -= dYaw
			accumulatedRecoilPitch += dPitch
			camera.CFrame = camera.CFrame * CFrame.Angles(dPitch, dYaw, 0)
		elseif accumulatedRecoilPitch > 0.0001 and not isFireHeld then
			local recover = math.min(accumulatedRecoilPitch, accumulatedRecoilPitch * dt * stats.Recoil.RecoverySpeed)
			accumulatedRecoilPitch -= recover
			camera.CFrame = camera.CFrame * CFrame.Angles(-recover, 0, 0)
		end
	end

	-- Animation du viewmodel première personne
	local rig = ensureViewmodel()
	recoilKickZ = math.max(0, recoilKickZ - dt * 1.8)
	equipAnimAlpha = math.max(0, equipAnimAlpha - dt * 3.5)

	local isMovingNow = humanoid.MoveDirection.Magnitude > 0.1 and snap.MatchPhase == "InProgress"
	if isMovingNow and humanoid.FloorMaterial ~= Enum.Material.Air and not isSliding then
		walkBobTime += dt * (if snap.IsSprinting then 13 else 9)
	else
		walkBobTime = 0
	end

	local bobScale = (1 - snap.AdsAlpha * 0.88)
	local bobX = math.cos(walkBobTime) * 0.035 * bobScale
	local bobY = math.abs(math.sin(walkBobTime)) * -0.03 * bobScale

	local hipOffset = CFrame.new(0.55 + bobX, -0.46 + bobY, -1.25 + recoilKickZ)
	local adsOffset = CFrame.new(0, -0.285, -1.02 + recoilKickZ * 0.65)
	local baseOffset = hipOffset:Lerp(adsOffset, snap.AdsAlpha)

	local extraTilt = CFrame.identity
	if snap.IsReloading then
		extraTilt = CFrame.new(0, -0.32, 0.1) * CFrame.Angles(math.rad(-26), 0, math.rad(14))
	elseif equipAnimAlpha > 0 then
		extraTilt = CFrame.new(0, -0.4 * equipAnimAlpha, 0) * CFrame.Angles(math.rad(-22 * equipAnimAlpha), 0, 0)
	elseif snap.IsSprinting then
		extraTilt = CFrame.new(-0.12, -0.08, 0.05) * CFrame.Angles(math.rad(-14), math.rad(24), math.rad(-10))
	end

	local weaponCFrame = camera.CFrame * baseOffset * extraTilt
	rig.Root.CFrame = weaponCFrame
	rig.Barrel.CFrame = weaponCFrame * CFrame.new(0, 0.05, -(stats.ViewmodelSize.Z * 0.5 + rig.Barrel.Size.Z * 0.45))
	rig.Optic.CFrame = weaponCFrame * CFrame.new(0, stats.ViewmodelSize.Y * 0.5 + rig.Optic.Size.Y * 0.45, -0.1)

	FPSState.Notify()
end

local function cleanupCharacterState(): ()
	isFireHeld = false
	isAdsHeld = false
	stopSlide()
	destroyViewmodel()
	UserInputService.MouseDeltaSensitivity = 1

	for _, conn in characterConnections do
		conn:Disconnect()
	end
	table.clear(characterConnections)
end

local function applyCameraLockForPhase(): ()
	local phase = FPSState.Get().MatchPhase
	if phase == "Countdown" or phase == "InProgress" then
		local character = localPlayer.Character
		if character ~= nil then
			localPlayer.CameraMode = Enum.CameraMode.LockFirstPerson
			UserInputService.MouseIconEnabled = false
			local cam = Workspace.CurrentCamera
			if cam ~= nil then
				cam.CameraType = Enum.CameraType.Custom
				local hum = character:FindFirstChildOfClass("Humanoid")
				if hum ~= nil then
					cam.CameraSubject = hum
				end
			end
		end
	else
		localPlayer.CameraMode = Enum.CameraMode.Classic
		UserInputService.MouseIconEnabled = true
	end
end

local function bindCharacter(character: Model): ()
	cleanupCharacterState()
	applyCameraLockForPhase()

	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid ~= nil and humanoid:IsA("Humanoid") then
		table.insert(
			characterConnections,
			humanoid.Died:Connect(function()
				cleanupCharacterState()
			end)
		)
		table.insert(
			characterConnections,
			humanoid.Jumping:Connect(function(active: boolean)
				if active and isSliding then
					cancelSlide(true)
				end
			end)
		)
	end
end

-- Synchronisation phase de match
matchStateRemote.OnClientEvent:Connect(function(rawPayload: unknown)
	if typeof(rawPayload) ~= "table" then
		return
	end
	local payload = rawPayload :: MatchStatePayload
	local snap = FPSState.Get()
	if snap.MatchPhase ~= payload.Phase then
		snap.MatchPhase = payload.Phase
		FPSState.Notify()
		applyCameraLockForPhase()
	end
end)

-- Synchronisation serveur -> client des munitions et du rechargement
ammoUpdateRemote.OnClientEvent:Connect(function(rawPayload: unknown)
	if typeof(rawPayload) ~= "table" then
		return
	end
	local payload = rawPayload :: AmmoSyncPayload
	local stats = WeaponConfig.GetById(payload.WeaponId)
	if stats == nil then
		return
	end

	local snap = FPSState.Get()
	local weaponChanged = (snap.WeaponId ~= stats.Id)
	snap.WeaponId = stats.Id
	snap.MagAmmo = payload.MagAmmo
	snap.ReserveAmmo = payload.ReserveAmmo
	snap.IsReloading = payload.IsReloading
	if payload.IsReloading and payload.ReloadDuration > 0 then
		snap.ReloadDuration = payload.ReloadDuration
		snap.ReloadEndTime = os.clock() + payload.ReloadDuration
	else
		snap.ReloadEndTime = 0
	end

	if weaponChanged then
		applyViewmodelAppearance(stats)
	end
	FPSState.Notify()
end)

-- Réception des traceurs et sons de balles des autres joueurs et bots
bulletFXRemote.OnClientEvent:Connect(
	function(startPos: unknown, endPos: unknown, hitNormal: unknown, hitFlesh: unknown, weaponId: unknown)
		if typeof(startPos) == "Vector3" and typeof(endPos) == "Vector3" then
			local normalVec: Vector3? = if typeof(hitNormal) == "Vector3" then hitNormal else nil
			local isFlesh = (typeof(hitFlesh) == "boolean" and hitFlesh)
			spawnBulletTracer(startPos, endPos, normalVec, isFlesh)
			if typeof(weaponId) == "string" then
				AudioManager.PlayWeaponFire3D(weaponId, startPos)
			end
		end
	end
)

-- Gestion des entrées clavier/souris
UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end

	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		isFireHeld = true
		tryFireOnce()
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
		if isSliding then
			cancelSlide(false)
		end
		isAdsHeld = true
	elseif input.KeyCode == Enum.KeyCode.LeftShift then
		isSprintHeld = true
	elseif input.KeyCode == Enum.KeyCode.C or input.KeyCode == Enum.KeyCode.LeftControl then
		tryStartSlide()
	elseif input.KeyCode == Enum.KeyCode.Space then
		if isSliding then
			cancelSlide(true)
		end
	elseif input.KeyCode == Enum.KeyCode.R then
		requestReload()
	elseif input.KeyCode == Enum.KeyCode.One then
		switchWeaponSlot(1)
	elseif input.KeyCode == Enum.KeyCode.Two then
		switchWeaponSlot(2)
	elseif input.KeyCode == Enum.KeyCode.Three then
		switchWeaponSlot(3)
	end
end)

UserInputService.InputEnded:Connect(function(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		isFireHeld = false
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
		isAdsHeld = false
	elseif input.KeyCode == Enum.KeyCode.LeftShift then
		isSprintHeld = false
	end
end)

localPlayer.CharacterAdded:Connect(bindCharacter)
localPlayer.CharacterRemoving:Connect(function()
	cleanupCharacterState()
end)

if localPlayer.Character ~= nil then
	task.spawn(bindCharacter, localPlayer.Character)
end

RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value + 1, updateFrame)
