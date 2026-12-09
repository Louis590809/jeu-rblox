--!strict

local Workspace = game:GetService("Workspace")

local FlockoTheme = {
	GameTitle = "FLOCKO WAR",

	Fonts = {
		Display = Enum.Font.Oswald,
		Mono = Enum.Font.RobotoMono,
	},

	Colors = {
		BgDark = Color3.fromRGB(13, 15, 13),
		BgPanel = Color3.fromRGB(20, 23, 20),
		BgElevated = Color3.fromRGB(28, 32, 28),
		BgRowAlt = Color3.fromRGB(17, 20, 17),

		Border = Color3.fromRGB(64, 70, 60),
		BorderStrong = Color3.fromRGB(102, 110, 96),

		Accent = Color3.fromRGB(228, 168, 52), -- Ocre ambré tactique
		AccentDim = Color3.fromRGB(148, 108, 34),

		TextPrimary = Color3.fromRGB(238, 235, 226), -- Blanc craie mat
		TextSecondary = Color3.fromRGB(160, 165, 154),
		TextMuted = Color3.fromRGB(108, 114, 104),

		HealthOk = Color3.fromRGB(162, 188, 134),
		HealthWarn = Color3.fromRGB(228, 168, 52),
		Danger = Color3.fromRGB(214, 58, 50),

		TeamTaskForce = Color3.fromRGB(82, 152, 214),
		TeamOpFor = Color3.fromRGB(214, 74, 64),
		TeamFFA = Color3.fromRGB(228, 168, 52),
	},
}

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
	line.BackgroundTransparency = transparency or 0.25
	line.Parent = parent
	return line
end

function FlockoTheme.AddFadeGradient(parent: GuiObject, direction: "LeftToRight" | "RightToLeft"): UIGradient
	local grad = Instance.new("UIGradient")
	if direction == "LeftToRight" then
		grad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.12),
			NumberSequenceKeypoint.new(0.7, 0.28),
			NumberSequenceKeypoint.new(1, 0.92),
		})
	else
		grad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.92),
			NumberSequenceKeypoint.new(0.3, 0.28),
			NumberSequenceKeypoint.new(1, 0.12),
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
	local alpha = transparency or 0.15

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

	-- Haut gauche
	makeSeg(0, 0, 0, 0, armLen, thickness)
	makeSeg(0, 0, 0, 0, thickness, armLen)
	-- Haut droite
	makeSeg(1, 0, 1, 0, armLen, thickness)
	makeSeg(1, 0, 1, 0, thickness, armLen)
	-- Bas gauche
	makeSeg(0, 1, 0, 1, armLen, thickness)
	makeSeg(0, 1, 0, 1, thickness, armLen)
	-- Bas droite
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
		uiScale.Scale = math.clamp(scale, 0.65, 1.15)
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
