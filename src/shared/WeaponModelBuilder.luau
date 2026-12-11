--!strict

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local WeaponConfig = require(script.Parent.WeaponConfig)
local WeaponMeshData = require(script.Parent.WeaponMeshData)

type WeaponStats = WeaponConfig.WeaponStats
type WeaponAttachments = WeaponConfig.WeaponAttachments
type WeaponSkin = WeaponConfig.WeaponSkin

export type BuiltPartOffset = {
	Part: BasePart,
	LocalOffset: CFrame,
	Role: string,
}

export type BuiltWeaponModel = {
	Container: Model,
	Root: BasePart,
	Muzzle: BasePart,
	Parts: { BuiltPartOffset },
	IsMeshReady: boolean,
}

type MeshGroupEntry = {
	Name: string,
	Role: string,
	SkinSlot: string,
	Material: Enum.Material,
	DefaultColor: Color3,
	BoundsMin: Vector3,
	BoundsMax: Vector3,
	Data: string,
}

type CachedMeshGroup = {
	Meta: MeshGroupEntry,
	Template: MeshPart,
	CenterOffset: Vector3,
}

local WeaponModelBuilder = {}

local IS_CLIENT = RunService:IsClient()

-- Cache client des templates MeshPart générés depuis WeaponMeshData
local meshCacheById: { [string]: { CachedMeshGroup } } = {}
local failedIds: { [string]: boolean } = {}
local queuedSet: { [string]: boolean } = {}
local buildQueue: { string } = {}
local workerRunning = false
local preloadStarted = false
local warnedFailure = false
local lastMeshError: string? = nil

-- Décodeur Base64 pur Luau vers buffer
local B64_LOOKUP: { [number]: number } = {}
do
	local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
	for i = 1, #alphabet do
		B64_LOOKUP[string.byte(alphabet, i)] = i - 1
	end
end

local function decodeBase64ToBuffer(str: string): buffer
	local len = #str
	local padding = 0
	if len >= 2 and string.byte(str, len) == 61 then
		padding += 1
		if string.byte(str, len - 1) == 61 then
			padding += 1
		end
	end

	local outLen = math.floor((len * 3) / 4) - padding
	local buf = buffer.create(outLen)
	local outIdx = 0

	for i = 1, len, 4 do
		local c0 = B64_LOOKUP[string.byte(str, i)] or 0
		local c1 = B64_LOOKUP[string.byte(str, i + 1)] or 0
		local b2 = string.byte(str, i + 2)
		local b3 = string.byte(str, i + 3)
		local c2 = if b2 ~= nil and b2 ~= 61 then (B64_LOOKUP[b2] or 0) else 0
		local c3 = if b3 ~= nil and b3 ~= 61 then (B64_LOOKUP[b3] or 0) else 0

		local combined = c0 * 262144 + c1 * 4096 + c2 * 64 + c3
		if outIdx < outLen then
			buffer.writeu8(buf, outIdx, math.floor(combined / 65536) % 256)
			outIdx += 1
		end
		if outIdx < outLen and b2 ~= 61 then
			buffer.writeu8(buf, outIdx, math.floor(combined / 256) % 256)
			outIdx += 1
		end
		if outIdx < outLen and b3 ~= 61 then
			buffer.writeu8(buf, outIdx, combined % 256)
			outIdx += 1
		end
	end

	return buf
end

local function reportMeshFailureOnce(errMsg: string): ()
	lastMeshError = errMsg
	if not warnedFailure then
		warnedFailure = true
		warn(
			"[WeaponModelBuilder] Impossible de générer les MeshParts .glb ("
				.. errMsg
				.. "). Vérifie dans Roblox Studio : Home > Game Settings > Security > Allow Mesh / Image APIs."
		)
	end
end

local function bakeEditableMeshToPart(editableMesh: EditableMesh): MeshPart?
	local content = Content.fromObject(editableMesh)
	local okPart, partOrErr = pcall(function()
		return AssetService:CreateMeshPartAsync(content, {
			CollisionFidelity = Enum.CollisionFidelity.Box,
			RenderFidelity = Enum.RenderFidelity.Precise,
		})
	end)
	if okPart and partOrErr ~= nil then
		return partOrErr :: MeshPart
	end

	-- Repli 1 : options minimales
	local okSimple, simpleOrErr = pcall(function()
		return AssetService:CreateMeshPartAsync(content, {
			CollisionFidelity = Enum.CollisionFidelity.Box,
		})
	end)
	if okSimple and simpleOrErr ~= nil then
		return simpleOrErr :: MeshPart
	end

	-- Repli 2 : conversion FixedSize puis CreateMeshPartAsync
	local okFixed, fixedOrErr = pcall(function()
		return AssetService:CreateEditableMeshAsync(content, { FixedSize = true })
	end)
	if okFixed and fixedOrErr ~= nil then
		local fixedMesh = fixedOrErr :: EditableMesh
		local okFixedPart, fixedPartOrErr = pcall(function()
			return AssetService:CreateMeshPartAsync(Content.fromObject(fixedMesh), {
				CollisionFidelity = Enum.CollisionFidelity.Box,
			})
		end)
		pcall(function()
			fixedMesh:Destroy()
		end)
		if okFixedPart and fixedPartOrErr ~= nil then
			return fixedPartOrErr :: MeshPart
		end
		reportMeshFailureOnce(tostring(fixedPartOrErr))
		return nil
	end

	reportMeshFailureOnce(tostring(partOrErr or fixedOrErr))
	return nil
end

local function createMeshPartFromGroup(group: MeshGroupEntry): CachedMeshGroup?
	local rawBuf = decodeBase64ToBuffer(group.Data)
	local vertCount = buffer.readu16(rawBuf, 0)
	local triCount = buffer.readu16(rawBuf, 2)
	if vertCount == 0 or triCount == 0 then
		return nil
	end

	local bMin = group.BoundsMin
	local bMax = group.BoundsMax
	local centerOffset = (bMin + bMax) * 0.5
	local spanX = math.max(bMax.X - bMin.X, 1e-5)
	local spanY = math.max(bMax.Y - bMin.Y, 1e-5)
	local spanZ = math.max(bMax.Z - bMin.Z, 1e-5)

	local okMesh, editableOrErr = pcall(function()
		return AssetService:CreateEditableMesh()
	end)
	if not okMesh or editableOrErr == nil then
		reportMeshFailureOnce(tostring(editableOrErr))
		return nil
	end
	local editableMesh = editableOrErr :: EditableMesh

	local okBuild, buildErr = pcall(function()
		local vertexIds: { number } = table.create(vertCount)
		local vertexPositions: { Vector3 } = table.create(vertCount)
		local offset = 4

		for i = 1, vertCount do
			local qx = buffer.readu16(rawBuf, offset)
			local qy = buffer.readu16(rawBuf, offset + 2)
			local qz = buffer.readu16(rawBuf, offset + 4)
			offset += 6

			local px = bMin.X + (qx / 65535) * spanX - centerOffset.X
			local py = bMin.Y + (qy / 65535) * spanY - centerOffset.Y
			local pz = bMin.Z + (qz / 65535) * spanZ - centerOffset.Z
			local pos = Vector3.new(px, py, pz)

			vertexPositions[i] = pos
			vertexIds[i] = editableMesh:AddVertex(pos)
		end

		-- Suivi des arêtes pour isoler automatiquement les triangles non-manifold
		-- (EditableMesh:AddTriangle rejette sinon toute arête >2 faces ou de même sens)
		local dirEdgeSeen: { [number]: boolean } = {}
		local undirEdgeCount: { [number]: number } = {}

		local function edgeConflict(a: number, b: number): boolean
			if dirEdgeSeen[a * 65536 + b] then
				return true
			end
			local lo = if a < b then a else b
			local hi = if a < b then b else a
			return (undirEdgeCount[lo * 65536 + hi] or 0) >= 2
		end

		local function recordEdge(a: number, b: number): ()
			dirEdgeSeen[a * 65536 + b] = true
			local lo = if a < b then a else b
			local hi = if a < b then b else a
			local key = lo * 65536 + hi
			undirEdgeCount[key] = (undirEdgeCount[key] or 0) + 1
		end

		for _ = 1, triCount do
			local i0 = buffer.readu16(rawBuf, offset) + 1
			local i1 = buffer.readu16(rawBuf, offset + 2) + 1
			local i2 = buffer.readu16(rawBuf, offset + 4) + 1
			offset += 6

			local v0 = vertexIds[i0]
			local v1 = vertexIds[i1]
			local v2 = vertexIds[i2]
			if v0 ~= nil and v1 ~= nil and v2 ~= nil and v0 ~= v1 and v1 ~= v2 and v0 ~= v2 then
				local p0 = vertexPositions[i0]
				local p1 = vertexPositions[i1]
				local p2 = vertexPositions[i2]
				local cross = (p1 - p0):Cross(p2 - p0)
				if cross.Magnitude > 1e-8 then
					local normal = cross.Unit
					local isolated = edgeConflict(i0, i1) or edgeConflict(i1, i2) or edgeConflict(i2, i0)
					local triId: number? = nil

					if not isolated then
						local okTri, resTri = pcall(function()
							return editableMesh:AddTriangle(v0, v1, v2)
						end)
						if okTri and resTri ~= nil then
							triId = resTri
							recordEdge(i0, i1)
							recordEdge(i1, i2)
							recordEdge(i2, i0)
						else
							isolated = true
						end
					end

					if isolated then
						local nv0 = editableMesh:AddVertex(p0)
						local nv1 = editableMesh:AddVertex(p1)
						local nv2 = editableMesh:AddVertex(p2)
						local okIso, resIso = pcall(function()
							return editableMesh:AddTriangle(nv0, nv1, nv2)
						end)
						if okIso and resIso ~= nil then
							triId = resIso
						end
					end

					if triId ~= nil then
						pcall(function()
							local nId = editableMesh:AddNormal(normal)
							editableMesh:SetFaceNormals(triId :: number, { nId, nId, nId })
						end)
					end
				end
			end
		end
	end)

	local bakedPart: MeshPart? = nil
	if okBuild then
		pcall(function()
			editableMesh:RemoveUnused()
		end)
		bakedPart = bakeEditableMeshToPart(editableMesh)
	else
		reportMeshFailureOnce("Build failed: " .. tostring(buildErr))
	end

	pcall(function()
		editableMesh:Destroy()
	end)

	if bakedPart == nil then
		return nil
	end

	local template = bakedPart
	template.Name = group.Name
	template.Anchored = true
	template.CanCollide = false
	template.CanQuery = false
	template.CanTouch = false
	template.CastShadow = false
	template.Massless = true
	template.DoubleSided = true

	return {
		Meta = group,
		Template = template,
		CenterOffset = centerOffset,
	}
end

local function processBuildQueue(): ()
	if workerRunning or not IS_CLIENT then
		return
	end
	workerRunning = true

	task.spawn(function()
		while #buildQueue > 0 do
			local meshId = table.remove(buildQueue, 1) :: string
			queuedSet[meshId] = nil

			if meshCacheById[meshId] == nil and not failedIds[meshId] then
				local rawDef = WeaponMeshData[meshId]
				if rawDef == nil or rawDef.Groups == nil then
					failedIds[meshId] = true
				else
					local builtGroups: { CachedMeshGroup } = {}
					for _, group in rawDef.Groups :: { MeshGroupEntry } do
						local okGrp, baked = pcall(createMeshPartFromGroup, group)
						if okGrp and baked ~= nil then
							table.insert(builtGroups, baked :: CachedMeshGroup)
						end
						task.wait()
					end

					if #builtGroups > 0 then
						meshCacheById[meshId] = builtGroups
					else
						failedIds[meshId] = true
					end
				end
			end
		end
		workerRunning = false
	end)
end

local function ensureMeshBakedAsync(meshId: string, highPriority: boolean?): ()
	if not IS_CLIENT then
		return
	end
	if meshCacheById[meshId] ~= nil or failedIds[meshId] then
		return
	end
	if WeaponMeshData[meshId] == nil then
		failedIds[meshId] = true
		return
	end

	if queuedSet[meshId] then
		if highPriority then
			for idx, queuedId in buildQueue do
				if queuedId == meshId then
					if idx > 1 then
						table.remove(buildQueue, idx)
						table.insert(buildQueue, 1, meshId)
					end
					break
				end
			end
		end
		return
	end

	queuedSet[meshId] = true
	if highPriority then
		table.insert(buildQueue, 1, meshId)
	else
		table.insert(buildQueue, meshId)
	end
	processBuildQueue()
end

function WeaponModelBuilder.PreloadWeapon(meshId: string, highPriority: boolean?): ()
	ensureMeshBakedAsync(meshId, highPriority)
end

function WeaponModelBuilder.PreloadAll(): ()
	if not IS_CLIENT or preloadStarted then
		return
	end
	preloadStarted = true

	local priorityOrder = {
		WeaponConfig.DefaultLoadout.PrimaryId,
		WeaponConfig.DefaultLoadout.SecondaryId,
		WeaponConfig.DefaultLoadout.MeleeId,
		"SUPPRESSOR_MAC10",
	}
	for _, id in priorityOrder do
		ensureMeshBakedAsync(id, false)
	end
	for id, _ in WeaponMeshData do
		ensureMeshBakedAsync(id, false)
	end
end

function WeaponModelBuilder.IsModelReady(weaponId: string): boolean
	if not IS_CLIENT then
		return true
	end
	local customFolder = ReplicatedStorage:FindFirstChild("WeaponModels")
	if customFolder ~= nil and customFolder:FindFirstChild(weaponId) ~= nil then
		return true
	end
	return meshCacheById[weaponId] ~= nil
end

function WeaponModelBuilder.IsModelFailed(weaponId: string): boolean
	if not IS_CLIENT then
		return false
	end
	return failedIds[weaponId] == true
end

function WeaponModelBuilder.GetLastError(): string?
	return lastMeshError
end

local function createSubPart(
	parent: Instance,
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	transparency: number?,
	reflectance: number?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	part.Transparency = transparency or 0
	part.Reflectance = reflectance or 0
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function resolveSkinAppearance(
	skinSlot: string,
	defaultColor: Color3,
	defaultMaterial: Enum.Material,
	skin: WeaponSkin
): (Color3, Enum.Material, number, number)
	if skinSlot == "Glass" then
		return defaultColor, Enum.Material.Glass, 0.35, 0.45
	elseif skinSlot == "Tritium" then
		return defaultColor, Enum.Material.Neon, 0, 0
	elseif skinSlot == "Primary" then
		local col = skin.PrimaryColor or defaultColor
		local mat = skin.PrimaryMaterial or defaultMaterial
		local refl = skin.Reflectance or 0
		return col, mat, 0, refl
	elseif skinSlot == "Accent" then
		local col = skin.AccentColor or defaultColor
		return col, defaultMaterial, 0, (skin.Reflectance or 0) * 0.4
	else
		-- Steel / dark parts conservent leur contraste d'acier, légère teinte si Carbone Or
		if skin.Id == "CARBON_GOLD" and defaultMaterial == Enum.Material.Metal and defaultColor.R > 0.35 then
			return skin.AccentColor or defaultColor, Enum.Material.Metal, 0, 0.18
		end
		return defaultColor, defaultMaterial, 0, 0
	end
end

local function addShotgunIronSights(
	addPart: (string, Vector3, Color3, Enum.Material, CFrame, string?, number?, number?) -> (),
	sightY: number,
	darkSteel: Color3
): ()
	-- Hausse ghost-ring tactique basse sur le boîtier + guidon tritium à la bouche
	local ringZ = 0.04
	local frontZ = -1.12
	addPart("ShotgunRearBase", Vector3.new(0.068, 0.016, 0.05), darkSteel, Enum.Material.Metal, CFrame.new(0, sightY - 0.022, ringZ), "IronSight")
	addPart("ShotgunRearPostL", Vector3.new(0.014, 0.036, 0.036), darkSteel, Enum.Material.Metal, CFrame.new(-0.026, sightY - 0.002, ringZ), "IronSight")
	addPart("ShotgunRearPostR", Vector3.new(0.014, 0.036, 0.036), darkSteel, Enum.Material.Metal, CFrame.new(0.026, sightY - 0.002, ringZ), "IronSight")
	addPart("ShotgunRearTop", Vector3.new(0.066, 0.010, 0.036), darkSteel, Enum.Material.Metal, CFrame.new(0, sightY + 0.018, ringZ), "IronSight")
	addPart("ShotgunFrontBase", Vector3.new(0.016, 0.022, 0.028), darkSteel, Enum.Material.Metal, CFrame.new(0, sightY - 0.014, frontZ), "IronSight")
	addPart("ShotgunFrontBead", Vector3.new(0.012, 0.012, 0.016), Color3.fromRGB(115, 255, 130), Enum.Material.Neon, CFrame.new(0, sightY, frontZ), "IronSight")
end

local function buildAttachmentParts(
	container: Model,
	parts: { BuiltPartOffset },
	stats: WeaponStats,
	attachments: WeaponAttachments?,
	skin: WeaponSkin
): ()
	if attachments == nil then
		return
	end

	local darkSteel = Color3.fromRGB(28, 30, 34)
	local accentCol = skin.AccentColor or Color3.fromRGB(36, 38, 44)

	local function addAttPart(
		name: string,
		size: Vector3,
		color: Color3,
		material: Enum.Material,
		localOffset: CFrame,
		transparency: number?,
		reflectance: number?
	): ()
		local p = createSubPart(container, name, size, color, material, transparency, reflectance)
		table.insert(parts, {
			Part = p,
			LocalOffset = localOffset,
			Role = "Attachment",
		})
	end

	-- 1. OPTIQUE (Rail supérieur)
	local opticId = attachments.Optic
	local opticMount = stats.AttachmentMounts.Optic
	if opticId ~= nil and opticMount ~= nil then
		local s = opticMount.Scale or 1.0
		local baseCF = opticMount.Offset
		if opticId == "RED_DOT" then
			addAttPart("Att_RedDot_Base", Vector3.new(0.08 * s, 0.025 * s, 0.14 * s), darkSteel, Enum.Material.Metal, baseCF * CFrame.new(0, 0.012 * s, 0))
			addAttPart("Att_RedDot_FrameL", Vector3.new(0.014 * s, 0.065 * s, 0.09 * s), darkSteel, Enum.Material.Metal, baseCF * CFrame.new(-0.036 * s, 0.055 * s, 0))
			addAttPart("Att_RedDot_FrameR", Vector3.new(0.014 * s, 0.065 * s, 0.09 * s), darkSteel, Enum.Material.Metal, baseCF * CFrame.new(0.036 * s, 0.055 * s, 0))
			addAttPart("Att_RedDot_Top", Vector3.new(0.086 * s, 0.012 * s, 0.09 * s), darkSteel, Enum.Material.Metal, baseCF * CFrame.new(0, 0.09 * s, 0))
			addAttPart("Att_RedDot_Dot", Vector3.new(0.008 * s, 0.008 * s, 0.008 * s), Color3.fromRGB(255, 62, 48), Enum.Material.Neon, baseCF * CFrame.new(0, 0.055 * s, -0.01 * s))
		elseif opticId == "HOLO_SIGHT" then
			addAttPart("Att_Holo_Base", Vector3.new(0.092 * s, 0.03 * s, 0.16 * s), accentCol, Enum.Material.Metal, baseCF * CFrame.new(0, 0.015 * s, 0))
			addAttPart("Att_Holo_HoodL", Vector3.new(0.014 * s, 0.075 * s, 0.11 * s), accentCol, Enum.Material.Metal, baseCF * CFrame.new(-0.042 * s, 0.062 * s, 0))
			addAttPart("Att_Holo_HoodR", Vector3.new(0.014 * s, 0.075 * s, 0.11 * s), accentCol, Enum.Material.Metal, baseCF * CFrame.new(0.042 * s, 0.062 * s, 0))
			addAttPart("Att_Holo_Top", Vector3.new(0.098 * s, 0.014 * s, 0.11 * s), accentCol, Enum.Material.Metal, baseCF * CFrame.new(0, 0.102 * s, 0))
			addAttPart("Att_Holo_Reticle", Vector3.new(0.01 * s, 0.01 * s, 0.008 * s), Color3.fromRGB(255, 90, 45), Enum.Material.Neon, baseCF * CFrame.new(0, 0.062 * s, -0.01 * s))
		elseif opticId == "ACOG_4X" then
			addAttPart("Att_Acog_Mount", Vector3.new(0.075 * s, 0.03 * s, 0.18 * s), darkSteel, Enum.Material.Metal, baseCF * CFrame.new(0, 0.015 * s, 0))
			addAttPart("Att_Acog_Tube", Vector3.new(0.088 * s, 0.088 * s, 0.28 * s), darkSteel, Enum.Material.Metal, baseCF * CFrame.new(0, 0.068 * s, 0))
			addAttPart("Att_Acog_Lens", Vector3.new(0.068 * s, 0.068 * s, 0.016 * s), Color3.fromRGB(58, 125, 168), Enum.Material.Glass, baseCF * CFrame.new(0, 0.068 * s, 0.135 * s), 0.35, 0.45)
		end
	end

	-- 2. BOUCHE / CANON (Silencieux .glb ou Compensateur)
	local muzzleId = attachments.Muzzle
	local muzzleMount = stats.AttachmentMounts.Muzzle
	if muzzleId ~= nil and muzzleMount ~= nil then
		local s = muzzleMount.Scale or 1.0
		local baseCF = muzzleMount.Offset
		if muzzleId == "SUPPRESSOR" then
			local cachedSup = meshCacheById.SUPPRESSOR_MAC10
			if IS_CLIENT and cachedSup ~= nil and #cachedSup > 0 then
				for _, entry in cachedSup do
					local mp = entry.Template:Clone()
					mp.Color = accentCol
					mp.Material = Enum.Material.Metal
					mp.Size = mp.Size * (0.55 * s)
					mp.Parent = container
					local localOff = baseCF * CFrame.new(entry.CenterOffset * (0.55 * s))
					table.insert(parts, {
						Part = mp,
						LocalOffset = localOff,
						Role = "Attachment",
					})
				end
			else
				addAttPart("Att_Suppressor", Vector3.new(0.08 * s, 0.08 * s, 0.44 * s), accentCol, Enum.Material.Metal, baseCF * CFrame.new(0, 0, -0.22 * s))
			end
		elseif muzzleId == "COMPENSATOR" then
			addAttPart("Att_Compensator", Vector3.new(0.068 * s, 0.068 * s, 0.14 * s), darkSteel, Enum.Material.Metal, baseCF * CFrame.new(0, 0, -0.07 * s))
		end
	end

	-- 3. SOUS-CANON (Poignée verticale)
	local underId = attachments.Underbarrel
	local underMount = stats.AttachmentMounts.Underbarrel
	if underId == "VERTICAL_GRIP" and underMount ~= nil then
		local s = underMount.Scale or 1.0
		local baseCF = underMount.Offset
		addAttPart("Att_VertGrip_Rail", Vector3.new(0.065 * s, 0.03 * s, 0.09 * s), darkSteel, Enum.Material.SmoothPlastic, baseCF * CFrame.new(0, -0.015 * s, 0))
		addAttPart("Att_VertGrip_Post", Vector3.new(0.068 * s, 0.20 * s, 0.075 * s), accentCol, Enum.Material.SmoothPlastic, baseCF * CFrame.new(0, -0.115 * s, 0))
	end

	-- 4. CHARGEUR ÉTENDU
	local magId = attachments.Magazine
	local magMount = stats.AttachmentMounts.Magazine
	if magId == "EXTENDED_MAG" and magMount ~= nil then
		local s = magMount.Scale or 1.0
		local baseCF = magMount.Offset
		addAttPart("Att_ExtMag_Base", Vector3.new(0.072 * s, 0.12 * s, 0.11 * s), accentCol, Enum.Material.SmoothPlastic, baseCF * CFrame.new(0, -0.11 * s, 0))
	end
end

local function appendArms(
	addPart: (string, Vector3, Color3, Enum.Material, CFrame, string?, number?, number?) -> (),
	stats: WeaponStats
): ()
	local isPistol = (stats.Category == "Pistol")
	local isMelee = (stats.Category == "Melee")

	local sleeveColor = Color3.fromRGB(164, 170, 178) -- Molleton Nike Tech gris
	local techTapeColor = Color3.fromRGB(24, 26, 30) -- Coutures thermocollées noires
	local gloveBaseColor = Color3.fromRGB(34, 37, 40) -- Gant tactique sombre
	local knuckleColor = Color3.fromRGB(54, 58, 62) -- Coque phalanges renforcée
	local watchColor = Color3.fromRGB(20, 22, 24)
	local watchDialColor = Color3.fromRGB(46, 56, 48)

	local function addForearmSegment(prefix: string, elbowPos: Vector3, wristPos: Vector3, thickness: number, withWatch: boolean): ()
		local dir = wristPos - elbowPos
		local len = math.max(0.25, dir.Magnitude)
		local mid = elbowPos + dir * 0.5
		local armCF = CFrame.lookAt(mid, wristPos)

		addPart(prefix .. "_Sleeve", Vector3.new(thickness, thickness * 0.96, len), sleeveColor, Enum.Material.Fabric, armCF, "Arm")
		local sideSign = if elbowPos.X >= 0 then 1 else -1
		addPart(
			prefix .. "_TechSeam",
			Vector3.new(0.025, 0.045, len * 0.92),
			techTapeColor,
			Enum.Material.SmoothPlastic,
			armCF * CFrame.new(sideSign * (thickness * 0.48), 0.02, 0),
			"Arm"
		)
		local cuffCF = CFrame.lookAt(wristPos - dir.Unit * 0.07, wristPos)
		addPart(prefix .. "_Cuff", Vector3.new(thickness * 0.88, thickness * 0.84, 0.11), techTapeColor, Enum.Material.Fabric, cuffCF, "Arm")

		if withWatch then
			local watchCF = CFrame.lookAt(wristPos - dir.Unit * 0.13, wristPos)
			addPart(prefix .. "_WatchBand", Vector3.new(thickness * 0.96, thickness * 0.92, 0.08), watchColor, Enum.Material.Rubber, watchCF, "Arm")
			addPart(prefix .. "_WatchCase", Vector3.new(0.11, 0.035, 0.11), Color3.fromRGB(40, 44, 46), Enum.Material.Metal, watchCF * CFrame.new(0, thickness * 0.48, 0), "Arm")
			addPart(prefix .. "_WatchDial", Vector3.new(0.075, 0.015, 0.075), watchDialColor, Enum.Material.Glass, watchCF * CFrame.new(0, thickness * 0.505, 0), "Arm")
		end
	end

	local gripPos = stats.GripHandOffset
	if isMelee then
		local rWrist = gripPos + Vector3.new(0.08, -0.10, 0.28)
		local rElbow = gripPos + Vector3.new(0.52, -0.54, 1.10)
		addForearmSegment("RightArm", rElbow, rWrist, 0.21, false)

		addPart("RightPalm", Vector3.new(0.07, 0.13, 0.20), gloveBaseColor, Enum.Material.Leather, CFrame.new(gripPos + Vector3.new(0.055, -0.02, 0.08)), "Arm")
		addPart("RightKnuckles", Vector3.new(0.032, 0.11, 0.13), knuckleColor, Enum.Material.SmoothPlastic, CFrame.new(gripPos + Vector3.new(0.085, -0.01, 0.04)), "Arm")
		addPart("RightFingers", Vector3.new(0.11, 0.11, 0.15), gloveBaseColor, Enum.Material.Leather, CFrame.new(gripPos + Vector3.new(0.0, -0.04, 0.02)), "Arm")
		addPart("RightThumb", Vector3.new(0.05, 0.05, 0.14), gloveBaseColor, Enum.Material.Leather, CFrame.new(gripPos + Vector3.new(-0.05, 0.04, 0.01)), "Arm")
	elseif isPistol then
		local rWrist = gripPos + Vector3.new(0.08, -0.06, 0.18)
		local rElbow = gripPos + Vector3.new(0.44, -0.44, 1.00)
		addForearmSegment("RightArm", rElbow, rWrist, 0.20, false)

		addPart("RightPalm", Vector3.new(0.07, 0.15, 0.17), gloveBaseColor, Enum.Material.Leather, CFrame.new(gripPos + Vector3.new(0.07, 0.01, 0.02)) * CFrame.Angles(math.rad(-14), 0, 0), "Arm")
		addPart("RightKnuckles", Vector3.new(0.032, 0.12, 0.09), knuckleColor, Enum.Material.SmoothPlastic, CFrame.new(gripPos + Vector3.new(0.098, 0.02, -0.02)) * CFrame.Angles(math.rad(-14), 0, 0), "Arm")
		addPart("RightFingers", Vector3.new(0.13, 0.13, 0.065), gloveBaseColor, Enum.Material.Leather, CFrame.new(gripPos + Vector3.new(0, -0.02, -0.08)) * CFrame.Angles(math.rad(-14), 0, 0), "Arm")
		addPart("RightThumb", Vector3.new(0.052, 0.052, 0.13), gloveBaseColor, Enum.Material.Leather, CFrame.new(gripPos + Vector3.new(-0.065, 0.09, -0.03)) * CFrame.Angles(math.rad(6), math.rad(12), 0), "Arm")

		local lWrist = gripPos + Vector3.new(-0.10, -0.08, 0.14)
		local lElbow = gripPos + Vector3.new(-0.46, -0.46, 0.96)
		addForearmSegment("LeftArm", lElbow, lWrist, 0.19, true)

		addPart("LeftPalm", Vector3.new(0.07, 0.15, 0.18), gloveBaseColor, Enum.Material.Leather, CFrame.new(gripPos + Vector3.new(-0.08, 0.0, -0.01)) * CFrame.Angles(math.rad(-12), 0, 0), "Arm")
		addPart("LeftKnuckles", Vector3.new(0.032, 0.12, 0.09), knuckleColor, Enum.Material.SmoothPlastic, CFrame.new(gripPos + Vector3.new(-0.108, 0.01, -0.05)) * CFrame.Angles(math.rad(-12), 0, 0), "Arm")
		addPart("LeftFingers", Vector3.new(0.14, 0.14, 0.06), gloveBaseColor, Enum.Material.Leather, CFrame.new(gripPos + Vector3.new(0, -0.03, -0.12)) * CFrame.Angles(math.rad(-12), 0, 0), "Arm")
		addPart("LeftThumb", Vector3.new(0.05, 0.05, 0.15), gloveBaseColor, Enum.Material.Leather, CFrame.new(gripPos + Vector3.new(-0.08, 0.11, -0.14)), "Arm")
	else
		local rWrist = gripPos + Vector3.new(0.10, -0.06, 0.18)
		local rElbow = gripPos + Vector3.new(0.54, -0.44, 1.04)
		addForearmSegment("RightArm", rElbow, rWrist, 0.22, false)

		addPart("RightPalm", Vector3.new(0.075, 0.16, 0.18), gloveBaseColor, Enum.Material.Leather, CFrame.new(gripPos + Vector3.new(0.08, 0.01, 0.02)) * CFrame.Angles(math.rad(-16), 0, 0), "Arm")
		addPart("RightKnuckles", Vector3.new(0.032, 0.13, 0.09), knuckleColor, Enum.Material.SmoothPlastic, CFrame.new(gripPos + Vector3.new(0.112, 0.02, -0.02)) * CFrame.Angles(math.rad(-16), 0, 0), "Arm")
		addPart("RightFingers", Vector3.new(0.13, 0.14, 0.07), gloveBaseColor, Enum.Material.Leather, CFrame.new(gripPos + Vector3.new(0, -0.02, -0.09)) * CFrame.Angles(math.rad(-16), 0, 0), "Arm")
		addPart("RightThumb", Vector3.new(0.052, 0.052, 0.13), gloveBaseColor, Enum.Material.Leather, CFrame.new(gripPos + Vector3.new(-0.07, 0.09, -0.03)) * CFrame.Angles(math.rad(8), math.rad(14), 0), "Arm")

		local forePos = stats.ForendHandOffset or Vector3.new(0, -0.02, -0.48)
		local lWrist = forePos + Vector3.new(-0.13, -0.08, 0.16)
		local lElbow = Vector3.new(-0.62, -0.58, 0.72)
		addForearmSegment("LeftArm", lElbow, lWrist, 0.21, true)

		addPart("LeftPalm", Vector3.new(0.16, 0.07, 0.19), gloveBaseColor, Enum.Material.Leather, CFrame.new(forePos + Vector3.new(-0.02, -0.045, 0.02)), "Arm")
		addPart("LeftKnuckles", Vector3.new(0.038, 0.10, 0.11), knuckleColor, Enum.Material.SmoothPlastic, CFrame.new(forePos + Vector3.new(-0.095, 0.0, 0.01)), "Arm")
		addPart("LeftFingers", Vector3.new(0.06, 0.12, 0.16), gloveBaseColor, Enum.Material.Leather, CFrame.new(forePos + Vector3.new(0.095, 0.01, -0.01)), "Arm")
		addPart("LeftThumb", Vector3.new(0.052, 0.052, 0.16), gloveBaseColor, Enum.Material.Leather, CFrame.new(forePos + Vector3.new(-0.095, 0.075, -0.05)), "Arm")
	end
end

local function appendFallbackBody(
	addPart: (string, Vector3, Color3, Enum.Material, CFrame, string?, number?, number?) -> (),
	stats: WeaponStats,
	skin: WeaponSkin
): ()
	local darkSteel = Color3.fromRGB(26, 28, 34)
	local mainColor = skin.PrimaryColor or stats.ViewmodelColor
	local accentColor = skin.AccentColor or stats.AccentColor
	local mainMat = skin.PrimaryMaterial or Enum.Material.Metal
	local skinReflect = skin.Reflectance or 0

	if stats.Category == "Melee" then
		addPart("FallbackBlade", Vector3.new(0.04, 0.14, 0.52), mainColor, mainMat, CFrame.new(0, 0, -0.18), "Body", 0, skinReflect)
		addPart("FallbackHandle", Vector3.new(0.07, 0.10, 0.28), accentColor, Enum.Material.SmoothPlastic, CFrame.new(0, 0.04, 0.12), "Body")
	elseif stats.Category == "Pistol" then
		addPart("FallbackFrame", Vector3.new(0.12, 0.10, 0.72), accentColor, Enum.Material.SmoothPlastic, CFrame.new(0, 0.04, -0.06), "Body")
		addPart("FallbackGrip", Vector3.new(0.11, 0.32, 0.15), accentColor, Enum.Material.SmoothPlastic, CFrame.new(0, -0.16, 0.22) * CFrame.Angles(math.rad(-14), 0, 0), "Body")
		addPart("FallbackSlide", Vector3.new(0.125, 0.10, 0.76), mainColor, mainMat, CFrame.new(0, 0.13, -0.06), "Bolt", 0, skinReflect)
		addPart("FallbackMag", Vector3.new(0.08, 0.26, 0.11), darkSteel, Enum.Material.Metal, CFrame.new(0, -0.18, 0.23) * CFrame.Angles(math.rad(-14), 0, 0), "Magazine")
	else
		addPart("FallbackBody", Vector3.new(0.16, 0.16, 1.1), mainColor, mainMat, CFrame.new(0, 0.04, -0.05), "Body", 0, skinReflect)
		addPart("FallbackBarrel", Vector3.new(0.07, 0.07, 0.85), darkSteel, Enum.Material.Metal, CFrame.new(0, 0.06, -0.82), "Body")
		addPart("FallbackGrip", Vector3.new(0.11, 0.28, 0.14), accentColor, Enum.Material.SmoothPlastic, CFrame.new(0, -0.18, 0.26) * CFrame.Angles(math.rad(-16), 0, 0), "Body")
		addPart("FallbackMag", Vector3.new(0.09, 0.34, 0.15), darkSteel, Enum.Material.Metal, CFrame.new(0, -0.22, -0.10), "Magazine")
	end
end

function WeaponModelBuilder.Build(
	stats: WeaponStats,
	includeArms: boolean,
	skinId: string?,
	attachments: WeaponAttachments?
): BuiltWeaponModel
	local container = Instance.new("Model")
	container.Name = "WeaponModel_" .. stats.Id
	container:SetAttribute("WeaponId", stats.Id)
	container:SetAttribute("SkinId", skinId or "DEFAULT")

	local skin = WeaponConfig.GetSkinById(skinId)
	local parts: { BuiltPartOffset } = {}
	local darkSteel = Color3.fromRGB(28, 30, 34)

	local root = createSubPart(container, "VM_Root", Vector3.new(0.12, 0.12, 0.24), stats.ViewmodelColor, Enum.Material.Metal, 1)
	table.insert(parts, { Part = root, LocalOffset = CFrame.identity, Role = "Root" })

	local function addPart(
		name: string,
		size: Vector3,
		color: Color3,
		material: Enum.Material,
		localOffset: CFrame,
		role: string?,
		transparency: number?,
		reflectance: number?
	): Part
		local p = createSubPart(container, name, size, color, material, transparency, reflectance)
		table.insert(parts, {
			Part = p,
			LocalOffset = localOffset,
			Role = role or "Body",
		})
		return p
	end

	local hasOptic = (attachments ~= nil and attachments.Optic ~= nil)
	local isMeshReady = false

	if IS_CLIENT then
		-- 1) Vérifier si un modèle importé manuellement dans ReplicatedStorage.WeaponModels existe
		local customFolder = ReplicatedStorage:FindFirstChild("WeaponModels")
		local customTemplate = if customFolder ~= nil then customFolder:FindFirstChild(stats.Id) else nil
		if customTemplate ~= nil and customTemplate:IsA("Model") then
			isMeshReady = true
			local cloned = customTemplate:Clone()
			for _, desc in cloned:GetDescendants() do
				if desc:IsA("BasePart") then
					desc.Anchored = true
					desc.CanCollide = false
					desc.CanQuery = false
					desc.CanTouch = false
					desc.CastShadow = false
					local slotAttr = desc:GetAttribute("SkinSlot")
					local roleAttr = desc:GetAttribute("Role")
					local role = if typeof(roleAttr) == "string" then roleAttr else "Body"
					if hasOptic and role == "IronSight" then
						desc:Destroy()
					else
						if typeof(slotAttr) == "string" then
							local col, mat, transp, refl = resolveSkinAppearance(slotAttr, desc.Color, desc.Material, skin)
							desc.Color = col
							desc.Material = mat
							desc.Transparency = transp
							desc.Reflectance = refl
						end
						local localCF = cloned:GetPivot():ToObjectSpace(desc.CFrame)
						desc.Parent = container
						table.insert(parts, {
							Part = desc,
							LocalOffset = localCF,
							Role = role,
						})
					end
				end
			end
			cloned:Destroy()
		else
			-- 2) Sinon utiliser les MeshParts générés à partir des .glb via WeaponMeshData
			ensureMeshBakedAsync(stats.Id, true)
			if attachments ~= nil and attachments.Muzzle == "SUPPRESSOR" then
				ensureMeshBakedAsync("SUPPRESSOR_MAC10", true)
			end
			local cachedGroups = meshCacheById[stats.Id]
			if cachedGroups ~= nil then
				isMeshReady = true
				for _, entry in cachedGroups do
					local meta = entry.Meta
					if not (hasOptic and meta.Role == "IronSight") then
						local mp = entry.Template:Clone()
						local col, mat, transp, refl = resolveSkinAppearance(meta.SkinSlot, meta.DefaultColor, meta.Material, skin)
						mp.Color = col
						mp.Material = mat
						mp.Transparency = transp
						mp.Reflectance = refl
						mp.Parent = container
						table.insert(parts, {
							Part = mp,
							LocalOffset = CFrame.new(entry.CenterOffset),
							Role = meta.Role,
						})
					end
				end
			end
		end

		-- Complément de mire tactique pour le fusil à pompe (sauf si optique montée)
		if isMeshReady and stats.HasAddedIronSights and not hasOptic then
			addShotgunIronSights(addPart, stats.SightAlignOffset.Y, darkSteel)
		end
	end

	if not isMeshReady then
		appendFallbackBody(addPart, stats, skin)
		if stats.HasAddedIronSights and not hasOptic then
			addShotgunIronSights(addPart, stats.SightAlignOffset.Y, darkSteel)
		end
	end

	-- Équipements / accessoires futurs (Optic, Muzzle, Underbarrel, Magazine)
	if isMeshReady or not IS_CLIENT then
		buildAttachmentParts(container, parts, stats, attachments, skin)
	end

	-- Point de sortie des balles (Muzzle)
	local muzzle = createSubPart(container, "VM_Muzzle", Vector3.new(0.08, 0.08, 0.08), Color3.fromRGB(255, 220, 120), Enum.Material.Neon, 1)
	table.insert(parts, { Part = muzzle, LocalOffset = CFrame.new(stats.MuzzleOffset), Role = "Muzzle" })

	if includeArms then
		appendArms(addPart, stats)
	end

	return {
		Container = container,
		Root = root,
		Muzzle = muzzle,
		Parts = parts,
		IsMeshReady = isMeshReady,
	}
end

function WeaponModelBuilder.BuildGrenadePreview(gStats: WeaponConfig.GrenadeStats): Model
	local model = Instance.new("Model")
	model.Name = "GrenadePreview_" .. gStats.Id

	local body = createSubPart(model, "Body", Vector3.new(0.42, 0.56, 0.42), gStats.Color, Enum.Material.Metal)
	body.CFrame = CFrame.new(0, 0, 0)

	local band = createSubPart(model, "Band", Vector3.new(0.45, 0.10, 0.45), Color3.fromRGB(234, 136, 46), Enum.Material.SmoothPlastic)
	band.CFrame = CFrame.new(0, 0.06, 0)

	local neck = createSubPart(model, "Neck", Vector3.new(0.20, 0.16, 0.20), Color3.fromRGB(48, 52, 58), Enum.Material.Metal)
	neck.CFrame = CFrame.new(0, 0.34, 0)

	local spoon = createSubPart(model, "Spoon", Vector3.new(0.08, 0.42, 0.10), Color3.fromRGB(72, 76, 82), Enum.Material.Metal)
	spoon.CFrame = CFrame.new(0.22, 0.14, 0) * CFrame.Angles(0, 0, math.rad(-14))

	local ring = createSubPart(model, "PinRing", Vector3.new(0.14, 0.14, 0.04), Color3.fromRGB(210, 214, 220), Enum.Material.Metal)
	ring.CFrame = CFrame.new(-0.16, 0.36, 0)

	model.PrimaryPart = body
	return model
end

function WeaponModelBuilder.ApplyTransform(
	built: BuiltWeaponModel,
	rootCFrame: CFrame,
	boltKickZ: number,
	reloadAlpha: number
): ()
	for _, entry in built.Parts do
		local offset = entry.LocalOffset
		if entry.Role == "Bolt" and boltKickZ > 0.001 then
			offset = offset * CFrame.new(0, 0, boltKickZ)
		elseif entry.Role == "Magazine" and reloadAlpha > 0.001 then
			local drop = math.sin(reloadAlpha * math.pi) * 0.45
			offset = offset * CFrame.new(0, -drop, 0)
		end
		entry.Part.CFrame = rootCFrame * offset
	end
end

function WeaponModelBuilder.SetVisible(built: BuiltWeaponModel, visible: boolean): ()
	for _, entry in built.Parts do
		if entry.Role ~= "Root" and entry.Role ~= "Muzzle" then
			entry.Part.LocalTransparencyModifier = if visible then 0 else 1
		end
	end
end

function WeaponModelBuilder.AttachWorldModel(stats: WeaponStats, handPart: BasePart, parentModel: Model): BasePart
	local built = WeaponModelBuilder.Build(stats, false)
	built.Container:SetAttribute("IsWorldWeapon", true)
	built.Container:SetAttribute("WeaponId", stats.Id)
	built.Container.Parent = parentModel

	local localAttachOffset = CFrame.new(0, -0.15, -0.55)
	local attachCF = handPart.CFrame * localAttachOffset

	for _, entry in built.Parts do
		local p = entry.Part
		p.Anchored = false
		p.Massless = true
		p.CFrame = attachCF * entry.LocalOffset
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = handPart
		weld.Part1 = p
		weld.Parent = p
	end

	-- Ancre de référence permettant au client de remplacer le modèle monde par le MeshPart .glb local
	built.Root:SetAttribute("WeaponAnchor", true)
	built.Root:SetAttribute("WeaponId", stats.Id)
	built.Root:SetAttribute("SkinId", "DEFAULT")

	return built.Muzzle
end

return WeaponModelBuilder
