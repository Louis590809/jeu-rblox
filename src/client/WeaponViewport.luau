--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)
local WeaponModelBuilder = require(ReplicatedStorage.Shared.WeaponModelBuilder)

WeaponModelBuilder.PreloadAll()

export type ViewportHandle = {
	Frame: ViewportFrame,
	Camera: Camera,
	CurrentModel: Model?,
	PivotCenter: Vector3,
	CameraDistance: number,
	YawAngle: number,
	RenderToken: number,
}

local WeaponViewport = {}

function WeaponViewport.Create(parent: Instance, name: string, position: UDim2, size: UDim2): ViewportHandle
	local vp = Instance.new("ViewportFrame")
	vp.Name = name
	vp.Position = position
	vp.Size = size
	vp.BackgroundTransparency = 1
	vp.BorderSizePixel = 0
	vp.Ambient = Color3.fromRGB(205, 212, 224)
	vp.LightColor = Color3.fromRGB(255, 248, 236)
	vp.LightDirection = Vector3.new(-0.55, -0.7, -0.5)
	vp.Parent = parent

	local cam = Instance.new("Camera")
	cam.FieldOfView = 34
	cam.Parent = vp
	vp.CurrentCamera = cam

	return {
		Frame = vp,
		Camera = cam,
		CurrentModel = nil,
		PivotCenter = Vector3.zero,
		CameraDistance = 3.2,
		YawAngle = math.rad(28),
		RenderToken = 0,
	}
end

local function clearCurrentModel(handle: ViewportHandle): ()
	if handle.CurrentModel ~= nil then
		handle.CurrentModel:Destroy()
		handle.CurrentModel = nil
	end
end

local function updateCameraTransform(handle: ViewportHandle): ()
	local yaw = handle.YawAngle
	local dist = handle.CameraDistance
	local offset = Vector3.new(math.cos(yaw) * dist, dist * 0.16, math.sin(yaw) * dist)
	handle.Camera.CFrame = CFrame.lookAt(handle.PivotCenter + offset, handle.PivotCenter)
end

function WeaponViewport.ShowWeapon(
	handle: ViewportHandle,
	weaponId: WeaponConfig.WeaponId,
	skinId: string?,
	attachments: WeaponConfig.WeaponAttachments?
): ()
	handle.RenderToken += 1
	local capturedToken = handle.RenderToken
	clearCurrentModel(handle)

	local stats = WeaponConfig.Weapons[weaponId]
	if stats == nil then
		return
	end

	local built = WeaponModelBuilder.Build(stats, false, skinId, attachments)
	WeaponModelBuilder.ApplyTransform(built, CFrame.identity, 0, 0)
	built.Container.Parent = handle.Frame

	local cf, extents = built.Container:GetBoundingBox()
	local maxExtent = math.max(extents.X, extents.Y, extents.Z, 0.9)

	handle.CurrentModel = built.Container
	handle.PivotCenter = cf.Position
	handle.CameraDistance = maxExtent * 1.38
	handle.YawAngle = math.rad(24)
	updateCameraTransform(handle)

	if not built.IsMeshReady and not WeaponModelBuilder.IsModelFailed(weaponId) then
		WeaponModelBuilder.PreloadWeapon(weaponId, true)
		task.spawn(function()
			local deadline = os.clock() + 30.0
			while os.clock() < deadline and handle.RenderToken == capturedToken and handle.Frame.Parent ~= nil do
				if WeaponModelBuilder.IsModelReady(weaponId) then
					WeaponViewport.ShowWeapon(handle, weaponId, skinId, attachments)
					return
				end
				if WeaponModelBuilder.IsModelFailed(weaponId) then
					return
				end
				task.wait(0.06)
			end
		end)
	end
end

function WeaponViewport.ShowGrenade(handle: ViewportHandle, grenadeId: WeaponConfig.GrenadeId): ()
	handle.RenderToken += 1
	clearCurrentModel(handle)

	local gStats = WeaponConfig.Grenades[grenadeId]
	if gStats == nil then
		return
	end

	local model = WeaponModelBuilder.BuildGrenadePreview(gStats)
	model.Parent = handle.Frame

	local cf, extents = model:GetBoundingBox()
	local maxExtent = math.max(extents.X, extents.Y, extents.Z, 0.6)

	handle.CurrentModel = model
	handle.PivotCenter = cf.Position
	handle.CameraDistance = maxExtent * 2.1
	handle.YawAngle = math.rad(32)
	updateCameraTransform(handle)
end

function WeaponViewport.StepRotation(handle: ViewportHandle, dt: number, speedRadPerSec: number?): ()
	if handle.CurrentModel == nil then
		return
	end
	handle.YawAngle += dt * (speedRadPerSec or 0.55)
	updateCameraTransform(handle)
end

return WeaponViewport
