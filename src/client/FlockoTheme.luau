--!strict

local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local FlockoTheme = {
	GameTitle = "FLOKO WAR",
	GameSubtitle = "MILITARY SHOOTER",

	Fonts = {
		Display = Enum.Font.Oswald,
		Mono = Enum.Font.BuilderSansBold,
		Body = Enum.Font.BuilderSansMedium,
		Bold = Enum.Font.BuilderSansExtraBold,
	},

	FontFaces = {
		Display = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold),
		SemiBold = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.SemiBold),
		Bold = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold),
		ExtraBold = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold),
	},

	Colors = {
		BgDark = Color3.fromRGB(13, 15, 18),
		BgPanel = Color3.fromRGB(20, 23, 28),
		BgElevated = Color3.fromRGB(30, 35, 42),
		BgHover = Color3.fromRGB(38, 44, 52),
		BgRowAlt = Color3.fromRGB(17, 20, 24),

		Border = Color3.fromRGB(70, 78, 88),
		BorderStrong = Color3.fromRGB(122, 132, 144),
		Specular = Color3.fromRGB(255, 255, 255),

		Accent = Color3.fromRGB(240, 138, 44), -- Braise orange FLOKO WAR
		AccentBright = Color3.fromRGB(255, 162, 68),
		AccentSand = Color3.fromRGB(210, 192, 154),
		AccentDim = Color3.fromRGB(156, 86, 26),

		TextPrimary = Color3.fromRGB(246, 246, 244),
		TextSecondary = Color3.fromRGB(178, 184, 192),
		TextMuted = Color3.fromRGB(118, 126, 136),

		HealthOk = Color3.fromRGB(124, 214, 146),
		HealthWarn = Color3.fromRGB(242, 174, 54),
		Danger = Color3.fromRGB(232, 68, 62),
		CoinGold = Color3.fromRGB(250, 204, 72),

		TeamTaskForce = Color3.fromRGB(82, 164, 238),
		TeamOpFor = Color3.fromRGB(232, 82, 72),
		TeamFFA = Color3.fromRGB(240, 138, 44),
	},
}

-- Majuscules françaises propres (corrige le bug Luau string.upper sur les accents UTF-8)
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

-- Surface tactique unifiée : verre fumé mat + léger relief vertical + liseré fin (style pro FPS)
function FlockoTheme.StyleSurface(
	frame: GuiObject,
	transparency: number?,
	borderColor: Color3?,
	borderTransparency: number?
): UIStroke
	frame.BackgroundColor3 = FlockoTheme.Colors.BgPanel
	frame.BackgroundTransparency = if transparency ~= nil then transparency else 0.16
	frame.BorderSizePixel = 0

	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(195, 202, 212)),
	})
	grad.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Thickness = 1
	stroke.Color = borderColor or FlockoTheme.Colors.Specular
	stroke.Transparency = borderTransparency or 0.86
	stroke.Parent = frame
	return stroke
end

export type ProButtonStyle = {
	Stroke: UIStroke,
	AccentBar: Frame?,
	SetActive: (active: boolean) -> (),
}

-- Bouton unifié FLOKO WAR utilisé partout (Lobby, Modes, Arsenal, Skins) avec hover fluide TweenService
function FlockoTheme.StyleButton(
	btn: TextButton,
	variant: "Default" | "Primary" | "Tab",
	accentSide: ("Left" | "Bottom" | "Top")?
): ProButtonStyle
	btn.AutoButtonColor = false
	btn.BorderSizePixel = 0

	local isPrimary = (variant == "Primary")
	local isTab = (variant == "Tab")

	local baseBg = if isPrimary
		then FlockoTheme.Colors.Accent
		elseif isTab then FlockoTheme.Colors.BgDark
		else FlockoTheme.Colors.BgPanel
	local hoverBg = if isPrimary
		then FlockoTheme.Colors.AccentBright
		elseif isTab then FlockoTheme.Colors.BgElevated
		else FlockoTheme.Colors.BgHover
	local activeBg = if isPrimary
		then FlockoTheme.Colors.Accent
		else FlockoTheme.Colors.BgElevated

	btn.BackgroundColor3 = baseBg
	btn.BackgroundTransparency = if isPrimary then 0 elseif isTab then 0.55 else 0.18

	if isPrimary then
		local grad = Instance.new("UIGradient")
		grad.Rotation = 90
		grad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(215, 198, 180)),
		})
		grad.Parent = btn
	end

	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Thickness = 1
	stroke.Color = if isPrimary then FlockoTheme.Colors.AccentBright else FlockoTheme.Colors.Specular
	stroke.Transparency = if isPrimary then 0.35 elseif isTab then 1 else 0.86
	stroke.Parent = btn

	local accentBar: Frame? = nil
	if accentSide ~= nil then
		accentBar = FlockoTheme.AddAccentBar(btn, accentSide, 3, FlockoTheme.Colors.Accent)
		if accentBar ~= nil then
			accentBar.Visible = isPrimary
		end
	end

	local isActiveState = false
	local hoverTweenInfo = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	btn.MouseEnter:Connect(function()
		TweenService:Create(btn, hoverTweenInfo, {
			BackgroundColor3 = hoverBg,
			BackgroundTransparency = if isPrimary then 0 elseif isTab then 0.25 else 0.08,
		}):Play()
		if not isTab then
			TweenService:Create(stroke, hoverTweenInfo, {
				Color = FlockoTheme.Colors.Accent,
				Transparency = 0.25,
			}):Play()
		end
	end)

	btn.MouseLeave:Connect(function()
		local targetBg = if isActiveState then activeBg else baseBg
		local targetTrans = if isPrimary then 0 elseif isTab then (if isActiveState then 0.25 else 0.55) else (if isActiveState then 0.08 else 0.18)
		TweenService:Create(btn, hoverTweenInfo, {
			BackgroundColor3 = targetBg,
			BackgroundTransparency = targetTrans,
		}):Play()
		if not isTab then
			TweenService:Create(stroke, hoverTweenInfo, {
				Color = if isActiveState or isPrimary then FlockoTheme.Colors.Accent else FlockoTheme.Colors.Specular,
				Transparency = if isActiveState then 0.2 elseif isPrimary then 0.35 else 0.86,
			}):Play()
		end
	end)

	local function setActive(active: boolean): ()
		isActiveState = active
		if not isPrimary then
			btn.BackgroundColor3 = if active then activeBg else baseBg
			btn.BackgroundTransparency = if isTab then (if active then 0.25 else 0.65) else (if active then 0.06 else 0.20)
			if not isTab then
				stroke.Color = if active then FlockoTheme.Colors.Accent else FlockoTheme.Colors.Specular
				stroke.Transparency = if active then 0.18 else 0.86
			end
		end
		if accentBar ~= nil then
			accentBar.Visible = active or isPrimary
			accentBar.BackgroundColor3 = FlockoTheme.Colors.Accent
		end
	end

	return {
		Stroke = stroke,
		AccentBar = accentBar,
		SetActive = setActive,
	}
end

function FlockoTheme.AddAccentBar(
	parent: Instance,
	side: "Left" | "Right" | "Top" | "Bottom",
	thickness: number,
	color: Color3
): Frame
	local bar = Instance.new("Frame")
	bar.Name = "Accent_" .. side
	bar.BorderSizePixel = 0
	bar.BackgroundColor3 = color
	bar.ZIndex = 4

	if side == "Left" then
		bar.Position = UDim2.fromScale(0, 0)
		bar.Size = UDim2.new(0, thickness, 1, 0)
	elseif side == "Right" then
		bar.AnchorPoint = Vector2.new(1, 0)
		bar.Position = UDim2.fromScale(1, 0)
		bar.Size = UDim2.new(0, thickness, 1, 0)
	elseif side == "Top" then
		bar.Position = UDim2.fromScale(0, 0)
		bar.Size = UDim2.new(1, 0, 0, thickness)
	else
		bar.AnchorPoint = Vector2.new(0, 1)
		bar.Position = UDim2.fromScale(0, 1)
		bar.Size = UDim2.new(1, 0, 0, thickness)
	end

	bar.Parent = parent
	return bar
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
	line.BackgroundTransparency = transparency or 0.45
	line.Parent = parent
	return line
end

function FlockoTheme.AddFadeGradient(parent: GuiObject, direction: "LeftToRight" | "RightToLeft"): UIGradient
	local grad = Instance.new("UIGradient")
	if direction == "LeftToRight" then
		grad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.20),
			NumberSequenceKeypoint.new(0.65, 0.45),
			NumberSequenceKeypoint.new(1, 1),
		})
	else
		grad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.35, 0.45),
			NumberSequenceKeypoint.new(1, 0.20),
		})
	end
	grad.Parent = parent
	return grad
end

function FlockoTheme.AddBrackets(
	parent: Instance,
	color: Color3,
	armLen: number,
	thickness: number,
	transparency: number?
): ()
	local alpha = transparency or 0.25

	local function makeSeg(anchorX: number, anchorY: number, posX: number, posY: number, w: number, h: number): ()
		local seg = Instance.new("Frame")
		seg.Name = "Bracket"
		seg.AnchorPoint = Vector2.new(anchorX, anchorY)
		seg.Position = UDim2.fromScale(posX, posY)
		seg.Size = UDim2.fromOffset(w, h)
		seg.BackgroundColor3 = color
		seg.BackgroundTransparency = alpha
		seg.BorderSizePixel = 0
		seg.ZIndex = 5
		seg.Parent = parent
	end

	makeSeg(0, 0, 0, 0, armLen, thickness)
	makeSeg(0, 0, 0, 0, thickness, armLen)
	makeSeg(1, 0, 1, 0, armLen, thickness)
	makeSeg(1, 0, 1, 0, thickness, armLen)
	makeSeg(0, 1, 0, 1, armLen, thickness)
	makeSeg(0, 1, 0, 1, thickness, armLen)
	makeSeg(1, 1, 1, 1, armLen, thickness)
	makeSeg(1, 1, 1, 1, thickness, armLen)
end

function FlockoTheme.AttachResponsiveScale(root: Instance): UIScale
	local uiScale = Instance.new("UIScale")
	uiScale.Name = "ResponsiveScale"
	uiScale.Scale = 1
	uiScale.Parent = root

	local viewportConn: RBXScriptConnection? = nil

	local function updateScale(camera: Camera): ()
		local vp = camera.ViewportSize
		if vp.X <= 0 or vp.Y <= 0 then
			return
		end
		local scale = math.min(vp.X / 1366, vp.Y / 768)
		uiScale.Scale = math.clamp(scale, 0.68, 1.15)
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
