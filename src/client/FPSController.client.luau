--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)
local WeaponModelBuilder = require(ReplicatedStorage.Shared.WeaponModelBuilder)
local AudioManager = require(script.Parent.AudioManager)
local FPSState = require(script.Parent.FPSState)

WeaponModelBuilder.PreloadAll()

type WeaponId = WeaponConfig.WeaponId
type WeaponStats = WeaponConfig.WeaponStats
type AmmoSyncPayload = WeaponConfig.AmmoSyncPayload
type MatchStatePayload = GameConfig.MatchStatePayload
type BuiltWeaponModel = WeaponModelBuilder.BuiltWeaponModel

local RENDER_STEP_NAME = "FlokoWar_FPSController_Render"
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
local throwGrenadeRemote = remotesFolder:WaitForChild("ThrowGrenade") :: RemoteEvent
local grenadeFXRemote = remotesFolder:WaitForChild("GrenadeFX") :: RemoteEvent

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

-- Grenade cooking
local isCookingGrenade = false
local grenadeCookStart = 0

-- État du recul caméra (en radians)
local pendingRecoilPitch = 0
local pendingRecoilYaw = 0
local accumulatedRecoilPitch = 0
local screenShakeMag = 0

-- Balancement lunette sniper
local scopeSwayTime = 0
local prevSwayPitch = 0
local prevSwayYaw = 0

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

-- Viewmodel 3D détaillé
local viewmodel: BuiltWeaponModel? = nil
local viewmodelWeaponId: WeaponId? = nil
local viewmodelSkinId: string? = nil
local viewmodelAttachSig: string = ""
local recoilKickZ = 0
local boltKickZ = 0
local meleeSlashAlpha = 0
local walkBobTime = 0

local characterConnections: { RBXScriptConnection } = {}

local function getCurrentWeapon(): WeaponStats
	local snap = FPSState.Get()
	local baseStats = WeaponConfig.Weapons[snap.WeaponId]
	return WeaponConfig.ResolveEffectiveStats(baseStats, snap.EquippedAttachments[baseStats.Id])
end

local function isAnyMenuOpen(snap: FPSState.Snapshot): boolean
	return snap.IsArsenalOpen or snap.IsTeamSelectOpen
end

local function isGameplayActive(): boolean
	local snap = FPSState.Get()
	return snap.MatchPhase == "InProgress" and not isAnyMenuOpen(snap)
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

local function getAttachmentSignature(att: WeaponConfig.WeaponAttachments?): string
	if att == nil then
		return ""
	end
	return table.concat({
		att.Optic or "",
		att.Muzzle or "",
		att.Underbarrel or "",
		att.Magazine or "",
	}, "|")
end

local function destroyViewmodel(): ()
	if viewmodel ~= nil then
		viewmodel.Container:Destroy()
		viewmodel = nil
		viewmodelWeaponId = nil
		viewmodelSkinId = nil
		viewmodelAttachSig = ""
	end
end

local function ensureViewmodel(): BuiltWeaponModel
	local stats = getCurrentWeapon()
	local snap = FPSState.Get()
	local activeSkin = snap.EquippedSkins[stats.Id] or "DEFAULT"
	local attachments = snap.EquippedAttachments[stats.Id]
	local attachSig = getAttachmentSignature(attachments)
	local meshReadyNow = WeaponModelBuilder.IsModelReady(stats.Id)
	if
		viewmodel ~= nil
		and viewmodelWeaponId == stats.Id
		and viewmodelSkinId == activeSkin
		and viewmodelAttachSig == attachSig
		and (viewmodel.IsMeshReady or not meshReadyNow)
	then
		return viewmodel
	end

	destroyViewmodel()
	local built = WeaponModelBuilder.Build(stats, true, activeSkin, attachments)
	built.Container.Parent = clientFxFolder
	viewmodel = built
	viewmodelWeaponId = stats.Id
	viewmodelSkinId = activeSkin
	viewmodelAttachSig = attachSig
	return built
end

local function spawnMuzzleFlash(muzzleCF: CFrame): ()
	local flash = Instance.new("Part")
	flash.Name = "MuzzleFlash"
	flash.Shape = Enum.PartType.Ball
	flash.Size = Vector3.new(0.28, 0.28, 0.38)
	flash.Material = Enum.Material.Neon
	flash.Color = Color3.fromRGB(255, 210, 110)
	flash.Transparency = 0.2
	flash.Anchored = true
	flash.CanCollide = false
	flash.CanQuery = false
	flash.CanTouch = false
	flash.CastShadow = false
	flash.CFrame = muzzleCF * CFrame.Angles(0, 0, rng:NextNumber(0, math.pi))
	flash.Parent = clientFxFolder

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 195, 100)
	light.Range = 9
	light.Brightness = 2
	light.Parent = flash

	task.delay(0.035, function()
		if flash.Parent ~= nil then
			flash:Destroy()
		end
	end)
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
	beamPart.Size = Vector3.new(0.05, 0.05, visualLength)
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

local function spawnExplosionFX(position: Vector3, radius: number): ()
	local core = Instance.new("Part")
	core.Name = "ExplosionFireball"
	core.Shape = Enum.PartType.Ball
	core.Size = Vector3.new(2, 2, 2)
	core.Material = Enum.Material.Neon
	core.Color = Color3.fromRGB(255, 145, 45)
	core.Transparency = 0.1
	core.Anchored = true
	core.CanCollide = false
	core.CanQuery = false
	core.CanTouch = false
	core.CFrame = CFrame.new(position)
	core.Parent = clientFxFolder

	local ring = Instance.new("Part")
	ring.Name = "ExplosionWave"
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.35, 3, 3)
	ring.Material = Enum.Material.Neon
	ring.Color = Color3.fromRGB(255, 220, 150)
	ring.Transparency = 0.25
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = clientFxFolder

	local t1 = TweenService:Create(
		core,
		TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(radius * 0.75, radius * 0.75, radius * 0.75), Transparency = 1 }
	)
	local t2 = TweenService:Create(
		ring,
		TweenInfo.new(0.36, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(0.2, radius * 1.4, radius * 1.4), Transparency = 1 }
	)
	t1:Play()
	t2:Play()
	t1.Completed:Once(function()
		if core.Parent ~= nil then
			core:Destroy()
		end
		if ring.Parent ~= nil then
			ring:Destroy()
		end
	end)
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
	if snap.IsReloading or stats.Category == "Melee" then
		return
	end
	if snap.MagAmmo >= stats.MagazineSize or snap.ReserveAmmo <= 0 then
		return
	end

	isAdsHeld = false
	AudioManager.Play2D("Reload")
	reloadRemote:FireServer()
end

local function switchWeaponSlot(slotIndex: number): ()
	local snap = FPSState.Get()
	if isAnyMenuOpen(snap) then
		return
	end
	if snap.MatchPhase ~= "InProgress" and snap.MatchPhase ~= "Countdown" then
		return
	end
	if slotIndex ~= 1 and slotIndex ~= 2 and slotIndex ~= 3 then
		return
	end

	local targetId: WeaponId? = if slotIndex == 1
		then snap.PrimaryId
		elseif slotIndex == 2 then snap.SecondaryId
		else snap.MeleeId
	if targetId == nil then
		return
	end

	local targetStats = WeaponConfig.GetById(targetId)
	if targetStats == nil then
		return
	end

	if snap.EquippedSlot == slotIndex and not snap.IsReloading then
		return
	end

	isFireHeld = false
	isAdsHeld = false
	meleeSlashAlpha = 0
	equipReadyClock = os.clock() + targetStats.EquipTime
	equipAnimAlpha = 1.0

	snap.EquippedSlot = slotIndex
	snap.WeaponId = targetStats.Id
	snap.IsReloading = false
	snap.IsScopeActive = false
	snap.CurrentSpreadDeg = targetStats.Spread.BaseDeg
	ensureViewmodel()
	FPSState.Notify()

	AudioManager.Play2D("Equip")
	switchWeaponRemote:FireServer(slotIndex)
end

local function releaseGrenade(): ()
	if not isCookingGrenade then
		return
	end
	isCookingGrenade = false

	local snap = FPSState.Get()
	snap.IsCookingGrenade = false
	snap.GrenadeCookAlpha = 0
	FPSState.Notify()

	if not isGameplayActive() or snap.GrenadeCount <= 0 then
		return
	end

	local character, humanoid, _ = getAliveCharacterAndHumanoid()
	local camera = Workspace.CurrentCamera
	if character == nil or humanoid == nil or camera == nil then
		return
	end

	local cooked = math.max(0, os.clock() - grenadeCookStart)
	snap.GrenadeCount = math.max(0, snap.GrenadeCount - 1)
	FPSState.Notify()

	AudioManager.Play2D("GrenadeThrow")
	throwGrenadeRemote:FireServer(camera.CFrame.Position, camera.CFrame.LookVector, cooked)
end

local function startCookGrenade(): ()
	if not isGameplayActive() or isCookingGrenade then
		return
	end
	local snap = FPSState.Get()
	if snap.GrenadeCount <= 0 then
		return
	end
	if getAliveCharacterAndHumanoid() == nil then
		return
	end

	isCookingGrenade = true
	grenadeCookStart = os.clock()
	snap.IsCookingGrenade = true
	snap.GrenadeCookAlpha = 0
	FPSState.Notify()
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
	if snap.IsReloading or stats.Category == "Melee" then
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

	if stats.Category == "Melee" then
		lastFireClock = now
		meleeSlashAlpha = 1.0
		AudioManager.PlayWeaponFireLocal(stats.Id)
		shootRemote:FireServer(camera.CFrame.Position, camera.CFrame.LookVector)
		FPSState.Notify()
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

	local origin = camera.CFrame.Position
	local shotDirection = computeSpreadDirection(camera.CFrame, snap.CurrentSpreadDeg)

	local localParams = RaycastParams.new()
	localParams.FilterType = Enum.RaycastFilterType.Exclude
	localParams.IgnoreWater = true
	localParams.FilterDescendantsInstances = { character, clientFxFolder }

	local tracerStart = if viewmodel ~= nil and not snap.IsScopeActive
		then viewmodel.Muzzle.Position
		else (origin + camera.CFrame.RightVector * 0.25 - camera.CFrame.UpVector * 0.2)

	local visualPellets = math.max(1, stats.Pellets)
	for p = 1, visualPellets do
		local dir = if p == 1
			then shotDirection
			else computeSpreadDirection(CFrame.lookAt(Vector3.zero, shotDirection), 3.2)
		local localHit = Workspace:Raycast(origin, dir * stats.Range, localParams)
		local tracerEnd = if localHit ~= nil then localHit.Position else (origin + dir * stats.Range)
		local hitFlesh = if localHit ~= nil and localHit.Instance.Parent ~= nil
			then localHit.Instance.Parent:FindFirstChildOfClass("Humanoid") ~= nil
			else false
		spawnBulletTracer(tracerStart, tracerEnd, if localHit ~= nil then localHit.Normal else nil, hitFlesh)
	end

	if viewmodel ~= nil and not snap.IsScopeActive then
		spawnMuzzleFlash(viewmodel.Muzzle.CFrame)
	end

	AudioManager.PlayWeaponFireLocal(stats.Id)
	shootRemote:FireServer(origin, shotDirection)

	snap.CurrentSpreadDeg = math.min(stats.Spread.MaxDeg, snap.CurrentSpreadDeg + stats.Spread.PerShotDeg)

	local adsFactor = 1 - (1 - stats.Recoil.AdsMultiplier) * snap.AdsAlpha
	local kickPitchDeg = rng:NextNumber(stats.Recoil.VerticalMin, stats.Recoil.VerticalMax) * adsFactor
	local kickYawDeg = rng:NextNumber(-stats.Recoil.HorizontalMax, stats.Recoil.HorizontalMax) * adsFactor
	pendingRecoilPitch += math.rad(kickPitchDeg)
	pendingRecoilYaw += math.rad(kickYawDeg)
	recoilKickZ = math.min(0.24, recoilKickZ + 0.08 * adsFactor)
	boltKickZ = 0.14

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
		isCookingGrenade = false
		snap.IsScopeActive = false
		UserInputService.MouseDeltaSensitivity = 1
		return
	end

	if camera == nil or humanoid == nil or rootPart == nil then
		destroyViewmodel()
		snap.IsScopeActive = false
		return
	end

	local stats = getCurrentWeapon()
	local now = os.clock()

	-- Cuisson grenade en cours
	if isCookingGrenade then
		local gStats = WeaponConfig.Grenades[snap.GrenadeId]
		local elapsed = now - grenadeCookStart
		snap.GrenadeCookAlpha = math.clamp(elapsed / gStats.FuseTime, 0, 1)
		if elapsed >= gStats.FuseTime - 0.1 then
			releaseGrenade()
		end
	end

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
		snap.IsScopeActive = false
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

		local menuOpen = isAnyMenuOpen(snap)
		local isMoving = humanoid.MoveDirection.Magnitude > 0.1 and not menuOpen
		local wantsAds = isAdsHeld
			and not snap.IsReloading
			and not isSliding
			and not menuOpen
			and (stats.Category ~= "Melee")
		local canSprint = isSprintHeld
			and isMoving
			and not wantsAds
			and not isFireHeld
			and not snap.IsReloading
			and not isSliding

		snap.IsSprinting = canSprint

		if menuOpen then
			humanoid.WalkSpeed = 0
		elseif not isSliding then
			if wantsAds then
				humanoid.WalkSpeed = stats.AdsMoveSpeed
			elseif canSprint then
				humanoid.WalkSpeed = stats.SprintSpeed
			else
				humanoid.WalkSpeed = stats.WalkSpeed
			end
		end

		local targetCamY = if isSliding then WeaponConfig.Movement.SlideCameraDrop else 0
		local interpSpeed = if isSliding then 16 else 24
		currentCameraYOffset += (targetCamY - currentCameraYOffset) * math.min(1, dt * interpSpeed)
		humanoid.CameraOffset = Vector3.new(0, currentCameraYOffset, 0)

		-- Interpolation ADS
		local targetAds = if wantsAds then 1 else 0
		snap.AdsAlpha += (targetAds - snap.AdsAlpha) * math.min(1, dt * stats.AdsSpeed)
		if math.abs(targetAds - snap.AdsAlpha) < 0.002 then
			snap.AdsAlpha = targetAds
		end

		local scopeActive = stats.HasScope and (snap.AdsAlpha >= 0.78)
		snap.IsScopeActive = scopeActive

		-- Gestion du souffle (Shift) dans la lunette sniper
		if scopeActive and isSprintHeld and snap.ScopeHoldBreathAlpha > 0.02 then
			snap.IsHoldingBreath = true
			snap.ScopeHoldBreathAlpha = math.max(0, snap.ScopeHoldBreathAlpha - dt / 3.5)
		else
			snap.IsHoldingBreath = false
			snap.ScopeHoldBreathAlpha = math.min(1, snap.ScopeHoldBreathAlpha + dt / 4.5)
		end

		local hipFov = stats.BaseFOV + (if canSprint then SPRINT_FOV_BONUS else 0)
		local targetAdsFov = if stats.HasScope then stats.ScopeZoomFOV else stats.AdsFOV
		local desiredFov = hipFov + (targetAdsFov - hipFov) * snap.AdsAlpha
		camera.FieldOfView += (desiredFov - camera.FieldOfView) * math.min(1, dt * 16)

		local sensMult = 1 + (stats.AdsSensitivityMultiplier - 1) * snap.AdsAlpha
		UserInputService.MouseDeltaSensitivity = if menuOpen then 1 else sensMult

		if isFireHeld and (stats.FireMode == "Auto" or stats.FireMode == "Melee") then
			tryFireOnce()
		end

		-- Dispersion dynamique
		local planarSpeed = Vector3.new(rootPart.AssemblyLinearVelocity.X, 0, rootPart.AssemblyLinearVelocity.Z).Magnitude
		local moveFactor = math.clamp(planarSpeed / math.max(1, stats.SprintSpeed), 0, 1)
		local restingHipSpread = stats.Spread.BaseDeg + (stats.Spread.MovePenaltyDeg * moveFactor)
		local targetRestSpread = restingHipSpread + (stats.Spread.AdsDeg - restingHipSpread) * snap.AdsAlpha

		if snap.CurrentSpreadDeg > targetRestSpread then
			snap.CurrentSpreadDeg = math.max(targetRestSpread, snap.CurrentSpreadDeg - stats.Spread.DecayPerSec * dt)
		else
			snap.CurrentSpreadDeg += (targetRestSpread - snap.CurrentSpreadDeg) * math.min(1, dt * 15)
		end

		-- Recul caméra + récupération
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

		-- Balancement naturel de la lunette sniper (respiration)
		if scopeActive then
			scopeSwayTime += dt * (if isMoving then 3.2 else 1.55)
			local swayAmp = if snap.IsHoldingBreath then 0.0004 else (if isMoving then 0.006 else 0.0032)
			local targetSwayPitch = math.sin(scopeSwayTime * 1.1) * swayAmp
			local targetSwayYaw = math.cos(scopeSwayTime * 0.75) * swayAmp * 0.8
			local dP = targetSwayPitch - prevSwayPitch
			local dY = targetSwayYaw - prevSwayYaw
			prevSwayPitch = targetSwayPitch
			prevSwayYaw = targetSwayYaw
			camera.CFrame = camera.CFrame * CFrame.Angles(dP, dY, 0)
		else
			prevSwayPitch = 0
			prevSwayYaw = 0
		end

		-- Tremblement d'explosion proche
		if screenShakeMag > 0.001 then
			local rx = rng:NextNumber(-screenShakeMag, screenShakeMag)
			local ry = rng:NextNumber(-screenShakeMag, screenShakeMag)
			camera.CFrame = camera.CFrame * CFrame.Angles(rx, ry, 0)
			screenShakeMag = math.max(0, screenShakeMag - dt * 0.18)
		end
	end

	-- Animation du viewmodel détaillé & alignement exact de l'Iron Sight
	local rig = ensureViewmodel()
	WeaponModelBuilder.SetVisible(rig, not snap.IsScopeActive)

	recoilKickZ = math.max(0, recoilKickZ - dt * 1.6)
	boltKickZ = math.max(0, boltKickZ - dt * 2.4)
	meleeSlashAlpha = math.max(0, meleeSlashAlpha - dt * 4.5)
	equipAnimAlpha = math.max(0, equipAnimAlpha - dt * 3.8)

	local isMovingNow = humanoid.MoveDirection.Magnitude > 0.1 and snap.MatchPhase == "InProgress"
	if isMovingNow and humanoid.FloorMaterial ~= Enum.Material.Air and not isSliding then
		walkBobTime += dt * (if snap.IsSprinting then 13 else 9)
	else
		walkBobTime = 0
	end

	local bobScale = 1 - snap.AdsAlpha * 0.96
	local bobX = math.cos(walkBobTime) * 0.032 * bobScale
	local bobY = math.abs(math.sin(walkBobTime)) * -0.026 * bobScale

	local hipOffset: CFrame
	if stats.Category == "Melee" then
		local slashArc = math.sin(meleeSlashAlpha * math.pi)
		hipOffset = CFrame.new(0.42 + bobX - 0.42 * slashArc, -0.34 + bobY - 0.05 * slashArc, -0.78 - 0.35 * slashArc)
			* CFrame.Angles(math.rad(-18 * slashArc), math.rad(55 * slashArc), math.rad(35 * slashArc))
	else
		hipOffset = CFrame.new(0.46 + bobX, -0.44 + bobY, -1.12 + recoilKickZ)
	end
	-- Alignement exact du point (SightAlignOffset) au centre (0, 0, -SightEyeDistance) de la caméra
	local sight = stats.SightAlignOffset
	local adsOffset = CFrame.new(
		-sight.X,
		-sight.Y,
		-sight.Z - stats.SightEyeDistance + recoilKickZ * 0.42
	)
	local baseOffset = hipOffset:Lerp(adsOffset, snap.AdsAlpha)

	local extraTilt = CFrame.identity
	local reloadAlpha = 0
	if snap.IsReloading and snap.ReloadDuration > 0 then
		local remaining = math.max(0, snap.ReloadEndTime - os.clock())
		reloadAlpha = math.clamp(1 - (remaining / snap.ReloadDuration), 0, 1)
		local tiltAmt = math.sin(reloadAlpha * math.pi)
		extraTilt = CFrame.new(0, -0.18 * tiltAmt, 0.08 * tiltAmt) * CFrame.Angles(math.rad(-14 * tiltAmt), math.rad(12 * tiltAmt), math.rad(16 * tiltAmt))
	elseif equipAnimAlpha > 0 then
		extraTilt = CFrame.new(0, -0.35 * equipAnimAlpha, 0) * CFrame.Angles(math.rad(-20 * equipAnimAlpha), 0, 0)
	elseif snap.IsSprinting then
		local sprintTiltWeight = 1 - snap.AdsAlpha
		extraTilt = CFrame.new(-0.10 * sprintTiltWeight, -0.08 * sprintTiltWeight, 0.04 * sprintTiltWeight)
			* CFrame.Angles(math.rad(-14 * sprintTiltWeight), math.rad(22 * sprintTiltWeight), math.rad(-10 * sprintTiltWeight))
	end

	local weaponCFrame = camera.CFrame * baseOffset * extraTilt
	WeaponModelBuilder.ApplyTransform(rig, weaponCFrame, boltKickZ, reloadAlpha)

	FPSState.Notify()
end

local function cleanupCharacterState(): ()
	isFireHeld = false
	isAdsHeld = false
	isCookingGrenade = false
	stopSlide()
	destroyViewmodel()
	UserInputService.MouseDeltaSensitivity = 1

	for _, conn in characterConnections do
		conn:Disconnect()
	end
	table.clear(characterConnections)
end

local function applyCameraLockForPhase(): ()
	local snap = FPSState.Get()
	local phase = snap.MatchPhase
	if (phase == "Countdown" or phase == "InProgress") and not isAnyMenuOpen(snap) then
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

-- Synchronisation phase & arsenal
matchStateRemote.OnClientEvent:Connect(function(rawPayload: unknown)
	if typeof(rawPayload) ~= "table" then
		return
	end
	local payload = rawPayload :: MatchStatePayload
	local snap = FPSState.Get()
	if snap.MatchPhase ~= payload.Phase then
		snap.MatchPhase = payload.Phase
		if payload.Phase == "ModeSelect" or payload.Phase == "MatchEnd" then
			snap.IsArsenalOpen = false
			snap.IsTeamSelectOpen = false
		end
		FPSState.Notify()
		applyCameraLockForPhase()
	end
end)

FPSState.Subscribe(function(snap)
	if (snap.MatchPhase == "InProgress" or snap.MatchPhase == "Countdown") and localPlayer.Character ~= nil then
		if isAnyMenuOpen(snap) then
			localPlayer.CameraMode = Enum.CameraMode.Classic
			UserInputService.MouseIconEnabled = true
			isFireHeld = false
			isAdsHeld = false
		else
			localPlayer.CameraMode = Enum.CameraMode.LockFirstPerson
			UserInputService.MouseIconEnabled = false
		end
	end
end)

-- Synchronisation serveur -> client des munitions, armes et grenades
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
	snap.WeaponId = stats.Id
	snap.EquippedSlot = payload.SlotIndex
	snap.PrimaryId = payload.PrimaryId
	if payload.SecondaryId ~= nil then
		snap.SecondaryId = payload.SecondaryId
	end
	if payload.MeleeId ~= nil then
		snap.MeleeId = payload.MeleeId
	end
	snap.MagAmmo = payload.MagAmmo
	snap.ReserveAmmo = payload.ReserveAmmo
	snap.IsReloading = payload.IsReloading
	snap.GrenadeId = payload.GrenadeId
	snap.GrenadeCount = payload.GrenadeCount

	if payload.IsReloading and payload.ReloadDuration > 0 then
		snap.ReloadDuration = payload.ReloadDuration
		snap.ReloadEndTime = os.clock() + payload.ReloadDuration
	else
		snap.ReloadEndTime = 0
	end

	FPSState.Notify()
end)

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

grenadeFXRemote.OnClientEvent:Connect(function(kind: unknown, position: unknown, radius: unknown)
	if typeof(kind) ~= "string" or typeof(position) ~= "Vector3" then
		return
	end
	local radNum = if typeof(radius) == "number" then radius else 20

	if kind == "Explosion" then
		spawnExplosionFX(position, radNum)
		AudioManager.Play3D("GrenadeExplosion", position)

		local cam = Workspace.CurrentCamera
		if cam ~= nil then
			local dist = (cam.CFrame.Position - position).Magnitude
			if dist < radNum * 2.2 then
				local strength = math.clamp(1 - dist / (radNum * 2.2), 0.05, 1)
				screenShakeMag = math.max(screenShakeMag, 0.045 * strength)
			end
		end
	elseif kind == "Flash" then
		AudioManager.Play3D("GrenadeFlash", position)
	elseif kind == "Beep" then
		AudioManager.Play3D("GrenadeBeep", position)
	elseif kind == "ZombieSwipe" then
		AudioManager.Play3D("ZombieSwipe", position)
	elseif kind == "WaveStart" then
		AudioManager.Play2D("WaveStart")
	elseif kind == "WallBuy" then
		AudioManager.Play2D("WallBuy")
	elseif kind == "AmmoPickup" then
		AudioManager.Play2D("AmmoPickup")
	elseif kind == "FlokoTransform" then
		AudioManager.Play3D("FlokoTransform", position)
		-- Effet visuel doré lors de la transformation du zombie en Floko en Nike Tech
		local puff = Instance.new("Part")
		puff.Name = "FlokoTransformFX"
		puff.Shape = Enum.PartType.Ball
		puff.Size = Vector3.new(2.2, 2.2, 2.2)
		puff.Material = Enum.Material.Neon
		puff.Color = Color3.fromRGB(228, 168, 52)
		puff.Transparency = 0.25
		puff.Anchored = true
		puff.CanCollide = false
		puff.CanQuery = false
		puff.CanTouch = false
		puff.CFrame = CFrame.new(position)
		puff.Parent = clientFxFolder

		local tween = TweenService:Create(
			puff,
			TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = Vector3.new(7.5, 7.5, 7.5), Transparency = 1 }
		)
		tween:Play()
		tween.Completed:Once(function()
			if puff.Parent ~= nil then
				puff:Destroy()
			end
		end)
	end
end)

-- Entrées clavier / souris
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
	elseif input.KeyCode == Enum.KeyCode.G then
		startCookGrenade()
	elseif input.KeyCode == Enum.KeyCode.One or input.KeyCode == Enum.KeyCode.KeypadOne then
		switchWeaponSlot(1)
	elseif input.KeyCode == Enum.KeyCode.Two or input.KeyCode == Enum.KeyCode.KeypadTwo then
		switchWeaponSlot(2)
	elseif input.KeyCode == Enum.KeyCode.Three or input.KeyCode == Enum.KeyCode.KeypadThree then
		switchWeaponSlot(3)
	end
end)

UserInputService.InputChanged:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseWheel then
		local snap = FPSState.Get()
		local availableSlots: { number } = {}
		if snap.PrimaryId ~= nil then
			table.insert(availableSlots, 1)
		end
		table.insert(availableSlots, 2)
		table.insert(availableSlots, 3)

		local currentIdx = table.find(availableSlots, snap.EquippedSlot) or 1
		local dir = if input.Position.Z > 0 then -1 else 1
		local nextIdx = ((currentIdx - 1 + dir) % #availableSlots) + 1
		switchWeaponSlot(availableSlots[nextIdx])
	end
end)

UserInputService.InputEnded:Connect(function(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		isFireHeld = false
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
		isAdsHeld = false
	elseif input.KeyCode == Enum.KeyCode.LeftShift then
		isSprintHeld = false
	elseif input.KeyCode == Enum.KeyCode.G then
		releaseGrenade()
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
