--!strict

local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local FlockoTheme = {
	GameTitle = "FLOKO WAR",
	GameSubtitle = "SHOOTER ROBLOX",

	Fonts = {
		Display = Enum.Font.FredokaOne,
		Bold = Enum.Font.BuilderSansExtraBold,
		Body = Enum.Font.BuilderSansBold,
		Mono = Enum.Font.BuilderSansExtraBold,
	},

	Colors = {
		-- Surfaces lumineuses style Roblox moderne (zéro boîte noire terne)
		SurfaceLight = Color3.fromRGB(248, 250, 254),
		SurfaceCream = Color3.fromRGB(236, 241, 249),
		SurfaceSoft = Color3.fromRGB(221, 228, 240),
		SurfaceHover = Color3.fromRGB(255, 255, 255),
		SurfaceDepth = Color3.fromRGB(182, 192, 212),

		-- Encre & lisibilité maximale
		Ink = Color3.fromRGB(22, 27, 40),
		InkMuted = Color3.fromRGB(78, 89, 112),
		InkSoft = Color3.fromRGB(118, 130, 152),
		TextOnDark = Color3.fromRGB(255, 255, 255),
		TextOnDarkMuted = Color3.fromRGB(226, 234, 246),
		Border = Color3.fromRGB(190, 200, 218),

		-- Accents vifs FLOKO WAR (Hybride Arsenal / Hypershot / Tactique)
		PlayGreen = Color3.fromRGB(46, 208, 102),
		PlayGreenBright = Color3.fromRGB(72, 226, 126),
		PlayGreenDark = Color3.fromRGB(24, 144, 68),

		Accent = Color3.fromRGB(255, 192, 36), -- Jaune-Or vif actif
		AccentBright = Color3.fromRGB(255, 216, 84),
		AccentDark = Color3.fromRGB(196, 130, 12),

		AccentOrange = Color3.fromRGB(248, 126, 36), -- Braise FLOKO WAR
		AccentOrangeBright = Color3.fromRGB(255, 154, 66),
		AccentOrangeDark = Color3.fromRGB(184, 80, 14),

		HealthOk = Color3.fromRGB(52, 216, 104),
		HealthOkDark = Color3.fromRGB(28, 150, 68),
		HealthWarn = Color3.fromRGB(255, 190, 38),
		Danger = Color3.fromRGB(242, 68, 76),
		DangerBright = Color3.fromRGB(255, 96, 102),
		DangerDark = Color3.fromRGB(174, 34, 44),
		CoinGold = Color3.fromRGB(255, 196, 28),

		TeamTaskForce = Color3.fromRGB(46, 148, 255),
		TeamTaskForceBright = Color3.fromRGB(82, 174, 255),
		TeamTaskForceDark = Color3.fromRGB(22, 94, 188),

		TeamOpFor = Color3.fromRGB(242, 70, 78),
		TeamOpForBright = Color3.fromRGB(255, 98, 106),
		TeamOpForDark = Color3.fromRGB(172, 34, 44),

		TeamFFA = Color3.fromRGB(255, 172, 32),
		TeamFFADark = Color3.fromRGB(190, 114, 12),

		-- Fond doux des viewports 3D (clair, jamais noir)
		ViewportBg = Color3.fromRGB(226, 234, 246),
		ViewportActiveBg = Color3.fromRGB(255, 248, 224),
	},
}

local frenchAccentMap: { { string } } = {
	{ "é", "É" },
	{ "è", "È" },
	{ "ê", "Ê" },
	{ "ë", "Ë" },
	{ "à", "À" },
	{ "â", "Â" },
	{ "ä", "Ä" },
	{ "î", "Î" },
	{ "ï", "Ï" },
	{ "ô", "Ô" },
	{ "ö", "Ö" },
	{ "ù", "Ù" },
	{ "û", "Û" },
	{ "ü", "Ü" },
	{ "ç", "Ç" },
	{ "œ", "Œ" },
}

function FlockoTheme.UpperFR(text: string): string
	local result = string.upper(text)
	for _, pair in frenchAccentMap do
		result = string.gsub(result, pair[1], pair[2])
	end
	return result
end

-- Hauteur sûre sous les boutons natifs Roblox (haut-gauche) pour éviter tout chevauchement
function FlockoTheme.GetTopbarSafeY(extraPadding: number?): number
	local insetTopLeft = GuiService:GetGuiInset()
	local baseInset = math.max(insetTopLeft.Y, 58)
	return baseInset + (extraPadding or 10)
end

function FlockoTheme.AddCorner(parent: Instance, radiusPx: number): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radiusPx)
	corner.Parent = parent
	return corner
end

function FlockoTheme.AddPillCorner(parent: Instance): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = parent
	return corner
end

function FlockoTheme.AddStroke(
	parent: Instance,
	thickness: number,
	color: Color3?,
	transparency: number?,
	applyMode: Enum.ApplyStrokeMode?
): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = thickness
	stroke.Color = color or FlockoTheme.Colors.Ink
	stroke.Transparency = if transparency ~= nil then transparency else 0
	stroke.ApplyStrokeMode = applyMode or Enum.ApplyStrokeMode.Border
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = parent
	return stroke
end

function FlockoTheme.MakeLabel(
	parent: Instance,
	text: string,
	font: Enum.Font,
	sizePx: number,
	color: Color3,
	alignX: Enum.TextXAlignment?
): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Text = text
	label.Font = font
	label.TextSize = sizePx
	label.TextColor3 = color
	label.TextXAlignment = alignX or Enum.TextXAlignment.Left
	label.Parent = parent
	return label
end

-- Texte style Roblox direct sur la 3D (contour sombre épais, lisible sans boîte noire)
function FlockoTheme.MakeOutlinedLabel(
	parent: Instance,
	text: string,
	font: Enum.Font,
	sizePx: number,
	color: Color3,
	alignX: Enum.TextXAlignment?,
	strokeThickness: number?,
	strokeColor: Color3?
): TextLabel
	local label = FlockoTheme.MakeLabel(parent, text, font, sizePx, color, alignX)
	FlockoTheme.AddStroke(
		label,
		strokeThickness or 2.6,
		strokeColor or FlockoTheme.Colors.Ink,
		0.05,
		Enum.ApplyStrokeMode.Contextual
	)
	return label
end

-- Carte lumineuse tactile Roblox : fond clair + reflet subtil + contour encre + relief 3D en bas
export type RobloxCardRefs = {
	Face: Frame,
	Stroke: UIStroke,
	Depth: Frame,
}

function FlockoTheme.StyleCard(
	container: GuiObject,
	faceColor: Color3?,
	depthColor: Color3?,
	cornerRadius: number?,
	strokeThickness: number?,
	depthPx: number?
): RobloxCardRefs
	local radius = cornerRadius or 12
	local depthH = if depthPx ~= nil then depthPx else 4
	local resolvedFace = faceColor or FlockoTheme.Colors.SurfaceLight
	local resolvedDepth = depthColor or FlockoTheme.Colors.SurfaceDepth

	container.BackgroundColor3 = resolvedDepth
	container.BackgroundTransparency = 0
	container.BorderSizePixel = 0
	FlockoTheme.AddCorner(container, radius)
	local stroke = FlockoTheme.AddStroke(
		container,
		strokeThickness or 2.5,
		FlockoTheme.Colors.Ink,
		0,
		Enum.ApplyStrokeMode.Border
	)

	local face = Instance.new("Frame")
	face.Name = "CardFace"
	face.Position = UDim2.fromOffset(0, 0)
	face.Size = UDim2.new(1, 0, 1, -depthH)
	face.BackgroundColor3 = resolvedFace
	face.BorderSizePixel = 0
	face.ClipsDescendants = true
	face.ZIndex = container.ZIndex
	face.Parent = container
	FlockoTheme.AddCorner(face, math.max(2, radius - 1))

	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(238, 242, 248)),
	})
	grad.Parent = face

	return {
		Face = face,
		Stroke = stroke,
		Depth = container :: Frame,
	}
end

-- Version légère sur un Frame directement (sans enfant Face, pratique pour les barres & pilules)
function FlockoTheme.StylePill(
	frame: GuiObject,
	bgColor: Color3?,
	cornerRadius: number?,
	strokeThickness: number?,
	strokeColor: Color3?,
	transparency: number?
): UIStroke
	frame.BackgroundColor3 = bgColor or FlockoTheme.Colors.SurfaceLight
	frame.BackgroundTransparency = if transparency ~= nil then transparency else 0
	frame.BorderSizePixel = 0
	if cornerRadius == nil then
		FlockoTheme.AddPillCorner(frame)
	elseif cornerRadius > 0 then
		FlockoTheme.AddCorner(frame, cornerRadius)
	end

	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(228, 234, 244)),
	})
	grad.Parent = frame

	return FlockoTheme.AddStroke(
		frame,
		strokeThickness or 2.5,
		strokeColor or FlockoTheme.Colors.Ink,
		0,
		Enum.ApplyStrokeMode.Border
	)
end

export type ButtonVariant = "Play" | "Primary" | "Orange" | "Neutral" | "TeamBlue" | "TeamRed" | "Danger"

export type RobloxButtonStyle = {
	Face: Frame,
	Stroke: UIStroke,
	SetActive: (active: boolean) -> (),
	SetColors: (faceColor: Color3, hoverColor: Color3, depthColor: Color3) -> (),
}

local function resolveVariantPalette(variant: ButtonVariant): (Color3, Color3, Color3, Color3, Color3, Color3)
	local C = FlockoTheme.Colors
	if variant == "Play" then
		return C.PlayGreen, C.PlayGreenBright, C.PlayGreenDark, C.PlayGreenBright, C.PlayGreenDark, C.Ink
	elseif variant == "Primary" then
		return C.Accent, C.AccentBright, C.AccentDark, C.AccentBright, C.AccentDark, C.Ink
	elseif variant == "Orange" then
		return C.AccentOrange, C.AccentOrangeBright, C.AccentOrangeDark, C.AccentOrangeBright, C.AccentOrangeDark, C.Ink
	elseif variant == "TeamBlue" then
		return C.TeamTaskForce, C.TeamTaskForceBright, C.TeamTaskForceDark, C.TeamTaskForceBright, C.TeamTaskForceDark, C.Ink
	elseif variant == "TeamRed" then
		return C.TeamOpFor, C.TeamOpForBright, C.TeamOpForDark, C.TeamOpForBright, C.TeamOpForDark, C.Ink
	elseif variant == "Danger" then
		return C.Danger, C.DangerBright, C.DangerDark, C.DangerBright, C.DangerDark, C.Ink
	end
	-- Neutral (surface claire blanche/crème, s'allume en jaune-or quand actif)
	return C.SurfaceLight, C.SurfaceHover, C.SurfaceDepth, C.Accent, C.AccentDark, C.Ink
end

-- Bouton 3D tactile style Roblox : base en relief, face brillante, léger rebond au survol et enfoncement au clic
function FlockoTheme.StyleButton(
	btn: TextButton,
	variant: ButtonVariant,
	cornerRadius: number?,
	depthPx: number?
): RobloxButtonStyle
	btn.AutoButtonColor = false
	btn.BorderSizePixel = 0

	local radius = cornerRadius or 11
	local depthH = if depthPx ~= nil then depthPx else 4
	local baseFace, hoverFace, baseDepth, activeFace, activeDepth, strokeCol = resolveVariantPalette(variant)
	local isNeutral = (variant == "Neutral")

	btn.BackgroundColor3 = baseDepth
	btn.BackgroundTransparency = 0
	FlockoTheme.AddCorner(btn, radius)
	local stroke = FlockoTheme.AddStroke(btn, 2.5, strokeCol, 0, Enum.ApplyStrokeMode.Border)

	-- Face 3D placée en ZIndex inférieur au texte du bouton (ou conteneur dédié)
	local face = Instance.new("Frame")
	face.Name = "ButtonFace"
	face.Position = UDim2.fromOffset(0, 0)
	face.Size = UDim2.new(1, 0, 1, -depthH)
	face.BackgroundColor3 = baseFace
	face.BorderSizePixel = 0
	face.ZIndex = btn.ZIndex
	face.Parent = btn
	FlockoTheme.AddCorner(face, math.max(2, radius - 1))

	local gloss = Instance.new("Frame")
	gloss.Name = "TopGloss"
	gloss.Position = UDim2.fromOffset(6, 3)
	gloss.Size = UDim2.new(1, -12, 0, 4)
	gloss.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	gloss.BackgroundTransparency = if isNeutral then 0.5 else 0.62
	gloss.BorderSizePixel = 0
	gloss.ZIndex = face.ZIndex
	gloss.Parent = face
	FlockoTheme.AddPillCorner(gloss)

	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(228, 232, 240)),
	})
	grad.Parent = face

	-- Si le TextButton porte un texte direct, on le transfère dans un label centré au-dessus de la face
	local directLabel: TextLabel? = nil
	if btn.Text ~= "" then
		local originalText = btn.Text
		local originalFont = btn.Font
		local originalSize = btn.TextSize
		local originalColor = btn.TextColor3
		local originalAlign = btn.TextXAlignment
		btn.Text = ""

		local lbl = Instance.new("TextLabel")
		lbl.Name = "ButtonLabel"
		lbl.BackgroundTransparency = 1
		lbl.BorderSizePixel = 0
		lbl.Position = UDim2.fromOffset(0, 0)
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.Text = originalText
		lbl.Font = originalFont
		lbl.TextSize = originalSize
		lbl.TextColor3 = originalColor
		lbl.TextXAlignment = originalAlign
		lbl.ZIndex = face.ZIndex + 1
		lbl.Parent = face

		if originalColor == FlockoTheme.Colors.TextOnDark then
			FlockoTheme.AddStroke(lbl, 2.2, FlockoTheme.Colors.Ink, 0.08, Enum.ApplyStrokeMode.Contextual)
		end

		directLabel = lbl
	end

	local isActiveState = false
	local isHovered = false
	local fastTween = TweenInfo.new(0.11, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	local function refreshVisual(): ()
		local targetFace = if isActiveState then activeFace elseif isHovered then hoverFace else baseFace
		local targetDepth = if isActiveState then activeDepth else baseDepth
		TweenService:Create(face, fastTween, {
			BackgroundColor3 = targetFace,
			Position = UDim2.fromOffset(0, 0),
			Size = UDim2.new(1, 0, 1, -depthH),
		}):Play()
		TweenService:Create(btn, fastTween, {
			BackgroundColor3 = targetDepth,
		}):Play()
	end

	btn.MouseEnter:Connect(function()
		isHovered = true
		refreshVisual()
	end)

	btn.MouseLeave:Connect(function()
		isHovered = false
		refreshVisual()
	end)

	btn.MouseButton1Down:Connect(function()
		local pressShift = math.max(1, depthH - 1)
		TweenService:Create(face, TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.fromOffset(0, pressShift),
			Size = UDim2.new(1, 0, 1, -depthH),
		}):Play()
	end)

	btn.MouseButton1Up:Connect(function()
		refreshVisual()
	end)

	local function setActive(active: boolean): ()
		isActiveState = active
		refreshVisual()
	end

	local function setColors(newFace: Color3, newHover: Color3, newDepth: Color3): ()
		baseFace = newFace
		hoverFace = newHover
		baseDepth = newDepth
		activeFace = newHover
		activeDepth = newDepth
		refreshVisual()
	end

	return {
		Face = face,
		Stroke = stroke,
		SetActive = setActive,
		SetColors = setColors,
	}
end

function FlockoTheme.SetButtonLabelText(btn: TextButton, text: string, color: Color3?): ()
	local face = btn:FindFirstChild("ButtonFace")
	if face ~= nil then
		local lbl = face:FindFirstChild("ButtonLabel")
		if lbl ~= nil and lbl:IsA("TextLabel") then
			lbl.Text = text
			if color ~= nil then
				lbl.TextColor3 = color
				local existingStroke = lbl:FindFirstChildOfClass("UIStroke")
				if color == FlockoTheme.Colors.TextOnDark then
					if existingStroke == nil then
						FlockoTheme.AddStroke(lbl, 2.2, FlockoTheme.Colors.Ink, 0.08, Enum.ApplyStrokeMode.Contextual)
					end
				elseif existingStroke ~= nil then
					existingStroke:Destroy()
				end
			end
			return
		end
	end
	btn.Text = text
	if color ~= nil then
		btn.TextColor3 = color
	end
end

function FlockoTheme.AddHairline(
	parent: Instance,
	position: UDim2,
	size: UDim2,
	color: Color3?,
	transparency: number?
): Frame
	local line = Instance.new("Frame")
	line.Name = "Hairline"
	line.Position = position
	line.Size = size
	line.BorderSizePixel = 0
	line.BackgroundColor3 = color or FlockoTheme.Colors.Border
	line.BackgroundTransparency = if transparency ~= nil then transparency else 0.25
	line.Parent = parent
	return line
end

-- Micro-animation "juicy" style Roblox (compatible avec ResponsiveScale sans conflit de double UIScale)
function FlockoTheme.PopScale(guiObject: Instance, peakScale: number?, duration: number?): ()
	local peak = peakScale or 1.14
	local dur = duration or 0.16

	local respScale = guiObject:FindFirstChild("ResponsiveScale")
	if respScale ~= nil and respScale:IsA("UIScale") then
		local baseAttr = respScale:GetAttribute("BaseScale")
		local baseScale = if typeof(baseAttr) == "number" then baseAttr else respScale.Scale
		respScale.Scale = baseScale * peak
		TweenService:Create(
			respScale,
			TweenInfo.new(dur, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = baseScale }
		):Play()
		return
	end

	local scaleObj = guiObject:FindFirstChild("PopScale") :: UIScale?
	if scaleObj == nil then
		local created = Instance.new("UIScale")
		created.Name = "PopScale"
		created.Scale = 1
		created.Parent = guiObject
		scaleObj = created
	end
	if scaleObj == nil then
		return
	end
	scaleObj.Scale = peak
	TweenService:Create(
		scaleObj,
		TweenInfo.new(dur, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1 }
	):Play()
end

function FlockoTheme.AttachResponsiveScale(root: Instance): UIScale
	local uiScale = Instance.new("UIScale")
	uiScale.Name = "ResponsiveScale"
	uiScale.Scale = 1
	uiScale:SetAttribute("BaseScale", 1)
	uiScale.Parent = root

	local viewportConn: RBXScriptConnection? = nil

	local function updateScale(camera: Camera): ()
		local vp = camera.ViewportSize
		if vp.X <= 0 or vp.Y <= 0 then
			return
		end
		local scale = math.clamp(math.min(vp.X / 1366, vp.Y / 768), 0.70, 1.15)
		uiScale:SetAttribute("BaseScale", scale)
		uiScale.Scale = scale
	end

	local function bindCamera(camera: Camera?): ()
		if viewportConn ~= nil then
			viewportConn:Disconnect()
			viewportConn = nil
		end
		if camera == nil then
			return
		end
		updateScale(camera)
		viewportConn = camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			updateScale(camera)
		end)
	end

	bindCamera(Workspace.CurrentCamera)
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		bindCamera(Workspace.CurrentCamera)
	end)

	return uiScale
end

return FlockoTheme
