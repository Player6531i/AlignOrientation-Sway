-- LocalScript -> place in StarterPlayer > StarterPlayerScripts
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- Configurable settings via GUI
local config = {
	enabled = false,
	onlyOnTouch = false,       -- false = sway while enabled; true = trigger when touching another player
	shiftLockEnabled = true,   -- keeps character yaw aligned with camera when ShiftLock is active
	allowShiftKey = true,      -- allows toggling ShiftLock with LeftShift / RightShift
	maxAngleDeg = 25,          -- maximum sway angle in degrees
	swaySpeed = 7,             -- oscillation speed
	responsiveness = 14,       -- AlignOrientation responsiveness
	maxTorque = 4e5,           -- maximum torque
	fadeOutSpeed = 2.5,        -- how slowly sway fades out after leaving contact (lower = slower)
	touchMargin = 0.05,        -- extra touch box margin (0 = exact; configurable in GUI)
	contactHoldTime = 0.25,    -- seconds contact stays active before fade-out begins
}

local root: BasePart? = nil
local hum: Humanoid? = nil
local att: Attachment? = nil
local align: AlignOrientation? = nil
local touchConnections: { RBXScriptConnection } = {}

local swayClock = 0
local currentIntensity = 0
local lastContactTime = -math.huge
local manualShiftLock = false

local updateShiftLockButton: (() -> ())? = nil

local function clearTouchConnections()
	for _, conn in ipairs(touchConnections) do
		conn:Disconnect()
	end
	table.clear(touchConnections)
end

local function cleanupConstraint()
	clearTouchConnections()
	if align then
		align:Destroy()
		align = nil
	end
	if att then
		att:Destroy()
		att = nil
	end
end

local function isOtherPlayerPart(hit: BasePart?, char: Model): boolean
	if not hit or not hit.CanCollide or hit:IsDescendantOf(char) then
		return false
	end
	local otherModel = hit:FindFirstAncestorOfClass("Model")
	if not otherModel or otherModel == char then
		return false
	end
	local otherPlayer = Players:GetPlayerFromCharacter(otherModel)
	return otherPlayer ~= nil and otherPlayer ~= player
end

local function bindCharacterTouches(char: Model)
	clearTouchConnections()
	for _, desc in ipairs(char:GetDescendants()) do
		if desc:IsA("BasePart") then
			table.insert(touchConnections, desc.Touched:Connect(function(hit: BasePart)
				if isOtherPlayerPart(hit, char) then
					lastContactTime = os.clock()
				end
			end))
		end
	end
end

local function setupCharacter(char: Model)
	cleanupConstraint()
	swayClock = 0
	currentIntensity = 0
	lastContactTime = -math.huge

	local r = char:WaitForChild("HumanoidRootPart") :: BasePart
	local h = char:WaitForChild("Humanoid") :: Humanoid
	root = r
	hum = h

	local newAtt = Instance.new("Attachment")
	newAtt.Name = "SwayGuiAttachment"
	newAtt.Parent = r
	att = newAtt

	local newAlign = Instance.new("AlignOrientation")
	newAlign.Name = "SwayGuiAlign"
	newAlign.Mode = Enum.OrientationAlignmentMode.OneAttachment
	newAlign.Attachment0 = newAtt
	newAlign.RigidityEnabled = false
	newAlign.MaxTorque = config.maxTorque
	newAlign.Responsiveness = config.responsiveness
	newAlign.Enabled = false
	newAlign.Parent = r
	align = newAlign

	bindCharacterTouches(char)
	char.DescendantAdded:Connect(function(desc)
		if desc:IsA("BasePart") and char.Parent then
			table.insert(touchConnections, desc.Touched:Connect(function(hit: BasePart)
				if isOtherPlayerPart(hit, char) then
					lastContactTime = os.clock()
				end
			end))
		end
	end)

	h.Died:Once(function()
		cleanupConstraint()
		root = nil
		hum = nil
	end)
end

player.CharacterAdded:Connect(setupCharacter)
if player.Character then
	task.spawn(setupCharacter, player.Character)
end

local function isShiftLockActive(): boolean
	if not config.shiftLockEnabled then
		return false
	end
	if manualShiftLock then
		return true
	end
	return UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
end

local function applyShiftLockState(active: boolean)
	if hum then
		hum.AutoRotate = not active
	end
	if active then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	elseif UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
	if updateShiftLockButton then
		updateShiftLockButton()
	end
end

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	if config.allowShiftKey and config.shiftLockEnabled then
		if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
			manualShiftLock = not manualShiftLock
			applyShiftLockState(manualShiftLock)
		end
	end
end)

-- Build control GUI
local function createGui()
	local oldGui = playerGui:FindFirstChild("SwayControlGui")
	if oldGui then
		oldGui:Destroy()
	end

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "SwayControlGui"
	screenGui.ResetOnSpawn = false
	screenGui.Parent = playerGui

	local frame = Instance.new("Frame")
	frame.Name = "Panel"
	frame.Size = UDim2.fromOffset(265, 382)
	frame.Position = UDim2.fromScale(0.02, 0.22)
	frame.BackgroundColor3 = Color3.fromRGB(28, 30, 36)
	frame.BorderSizePixel = 0
	frame.Active = true
	frame.Draggable = true
	frame.Parent = screenGui

	Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -16, 0, 26)
	title.Position = UDim2.fromOffset(8, 6)
	title.BackgroundTransparency = 1
	title.Text = "AlignOrientation Sway"
	title.TextColor3 = Color3.fromRGB(240, 242, 248)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 14
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = frame

	local toggleButton = Instance.new("TextButton")
	toggleButton.Size = UDim2.new(1, -16, 0, 28)
	toggleButton.Position = UDim2.fromOffset(8, 34)
	toggleButton.BackgroundColor3 = Color3.fromRGB(180, 55, 55)
	toggleButton.Text = "Status: OFF"
	toggleButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	toggleButton.Font = Enum.Font.GothamBold
	toggleButton.TextSize = 12
	toggleButton.Parent = frame
	Instance.new("UICorner", toggleButton).CornerRadius = UDim.new(0, 6)

	local modeButton = Instance.new("TextButton")
	modeButton.Size = UDim2.new(1, -16, 0, 28)
	modeButton.Position = UDim2.fromOffset(8, 66)
	modeButton.BackgroundColor3 = Color3.fromRGB(52, 62, 85)
	modeButton.Text = "Trigger: ALWAYS ON"
	modeButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	modeButton.Font = Enum.Font.GothamBold
	modeButton.TextSize = 12
	modeButton.Parent = frame
	Instance.new("UICorner", modeButton).CornerRadius = UDim.new(0, 6)

	local shiftLockButton = Instance.new("TextButton")
	shiftLockButton.Size = UDim2.new(1, -16, 0, 28)
	shiftLockButton.Position = UDim2.fromOffset(8, 98)
	shiftLockButton.BackgroundColor3 = Color3.fromRGB(65, 72, 95)
	shiftLockButton.Text = "ShiftLock: OFF"
	shiftLockButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	shiftLockButton.Font = Enum.Font.GothamBold
	shiftLockButton.TextSize = 12
	shiftLockButton.Parent = frame
	Instance.new("UICorner", shiftLockButton).CornerRadius = UDim.new(0, 6)

	local function refreshStatusButton()
		if config.enabled then
			toggleButton.Text = "Status: ON"
			toggleButton.BackgroundColor3 = Color3.fromRGB(45, 155, 85)
		else
			toggleButton.Text = "Status: OFF"
			toggleButton.BackgroundColor3 = Color3.fromRGB(180, 55, 55)
		end
	end

	local function refreshModeButton()
		if config.onlyOnTouch then
			modeButton.Text = "Trigger: ON PLAYER TOUCH"
			modeButton.BackgroundColor3 = Color3.fromRGB(145, 95, 35)
		else
			modeButton.Text = "Trigger: ALWAYS ON"
			modeButton.BackgroundColor3 = Color3.fromRGB(52, 62, 85)
		end
	end

	updateShiftLockButton = function()
		local active = isShiftLockActive()
		if active then
			shiftLockButton.Text = "ShiftLock: ON"
			shiftLockButton.BackgroundColor3 = Color3.fromRGB(55, 120, 185)
		else
			shiftLockButton.Text = "ShiftLock: OFF"
			shiftLockButton.BackgroundColor3 = Color3.fromRGB(65, 72, 95)
		end
	end

	toggleButton.MouseButton1Click:Connect(function()
		config.enabled = not config.enabled
		refreshStatusButton()
	end)

	modeButton.MouseButton1Click:Connect(function()
		config.onlyOnTouch = not config.onlyOnTouch
		refreshModeButton()
	end)

	shiftLockButton.MouseButton1Click:Connect(function()
		if not config.shiftLockEnabled then
			config.shiftLockEnabled = true
		end
		manualShiftLock = not manualShiftLock
		applyShiftLockState(manualShiftLock)
	end)

	local function createNumberField(labelText: string, yPos: number, initialValue: number, onApply: (number) -> ())
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(0.64, 0, 0, 26)
		label.Position = UDim2.fromOffset(8, yPos)
		label.BackgroundTransparency = 1
		label.Text = labelText
		label.TextColor3 = Color3.fromRGB(210, 214, 224)
		label.Font = Enum.Font.Gotham
		label.TextSize = 11
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Parent = frame

		local box = Instance.new("TextBox")
		box.Size = UDim2.new(0.30, 0, 0, 26)
		box.Position = UDim2.new(0.67, 0, 0, yPos)
		box.BackgroundColor3 = Color3.fromRGB(45, 48, 58)
		box.Text = tostring(initialValue)
		box.TextColor3 = Color3.fromRGB(255, 255, 255)
		box.Font = Enum.Font.GothamBold
		box.TextSize = 11
		box.ClearTextOnFocus = false
		box.Parent = frame
		Instance.new("UICorner", box).CornerRadius = UDim.new(0, 5)

		box.FocusLost:Connect(function()
			local num = tonumber(box.Text)
			if num then
				onApply(num)
				box.Text = tostring(num)
			else
				box.Text = tostring(initialValue)
			end
		end)
	end

	createNumberField("Max Angle (deg):", 134, config.maxAngleDeg, function(v)
		config.maxAngleDeg = math.clamp(v, 0, 90)
	end)

	createNumberField("Sway Speed:", 164, config.swaySpeed, function(v)
		config.swaySpeed = math.clamp(v, 0, 40)
	end)

	createNumberField("Responsiveness:", 194, config.responsiveness, function(v)
		config.responsiveness = math.clamp(v, 1, 100)
	end)

	createNumberField("Max Torque:", 224, config.maxTorque, function(v)
		config.maxTorque = math.max(v, 0)
	end)

	createNumberField("Fade-Out Speed:", 254, config.fadeOutSpeed, function(v)
		config.fadeOutSpeed = math.clamp(v, 0.2, 30)
	end)

	createNumberField("Touch Margin:", 284, config.touchMargin, function(v)
		config.touchMargin = math.clamp(v, 0, 5)
	end)

	createNumberField("Hold Time (s):", 314, config.contactHoldTime, function(v)
		config.contactHoldTime = math.clamp(v, 0, 5)
	end)

	local shiftLockToggleRow = Instance.new("TextButton")
	shiftLockToggleRow.Size = UDim2.new(1, -16, 0, 26)
	shiftLockToggleRow.Position = UDim2.fromOffset(8, 346)
	shiftLockToggleRow.BackgroundColor3 = Color3.fromRGB(40, 44, 54)
	shiftLockToggleRow.Text = "ShiftLock Mode: ENABLED"
	shiftLockToggleRow.TextColor3 = Color3.fromRGB(200, 225, 255)
	shiftLockToggleRow.Font = Enum.Font.GothamBold
	shiftLockToggleRow.TextSize = 11
	shiftLockToggleRow.Parent = frame
	Instance.new("UICorner", shiftLockToggleRow).CornerRadius = UDim.new(0, 5)

	shiftLockToggleRow.MouseButton1Click:Connect(function()
		config.shiftLockEnabled = not config.shiftLockEnabled
		if not config.shiftLockEnabled then
			manualShiftLock = false
			applyShiftLockState(false)
			shiftLockToggleRow.Text = "ShiftLock Mode: DISABLED"
		else
			shiftLockToggleRow.Text = "ShiftLock Mode: ENABLED"
		end
		if updateShiftLockButton then
			updateShiftLockButton()
		end
	end)
end

createGui()

local function checkExtraContact(char: Model, r: BasePart): boolean
	if config.touchMargin <= 0 then
		return false
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }

	local expansion = Vector3.one * (config.touchMargin * 2)
	local parts = workspace:GetPartBoundsInBox(r.CFrame, r.Size + expansion, params)
	for _, part in ipairs(parts) do
		if isOtherPlayerPart(part, char) then
			return true
		end
	end
	return false
end

local function getTargetYaw(r: BasePart): number
	if isShiftLockActive() then
		local cam = workspace.CurrentCamera
		if cam then
			local _, camYaw, _ = cam.CFrame:ToOrientation()
			return camYaw
		end
	end
	local _, rootYaw, _ = r.CFrame:ToOrientation()
	return rootYaw
end

RunService.Heartbeat:Connect(function(dt: number)
	local char = player.Character
	if not root or not hum or not align or not char or not char.Parent or hum.Health <= 0 then
		return
	end

	local shiftActive = isShiftLockActive()
	if hum.AutoRotate ~= (not shiftActive) then
		hum.AutoRotate = not shiftActive
	end
	if updateShiftLockButton then
		updateShiftLockButton()
	end

	local now = os.clock()
	local targetIntensity = 0

	if config.enabled then
		if not config.onlyOnTouch then
			targetIntensity = 1
		else
			if checkExtraContact(char, root) then
				lastContactTime = now
			end
			if (now - lastContactTime) <= config.contactHoldTime then
				targetIntensity = 1
			else
				targetIntensity = 0
			end
		end
	end

	local rate = if targetIntensity > currentIntensity then 14 else config.fadeOutSpeed
	currentIntensity += (targetIntensity - currentIntensity) * math.min(dt * rate, 1)

	if currentIntensity <= 0.005 then
		currentIntensity = 0
		if align.Enabled then
			align.Enabled = false
		end
		return
	end

	swayClock += dt * config.swaySpeed * (0.4 + 0.6 * currentIntensity)
	local maxRad = math.rad(config.maxAngleDeg) * currentIntensity
	local yaw = getTargetYaw(root)

	local pitch = math.sin(swayClock) * maxRad
	local roll = math.cos(swayClock * 0.85) * maxRad

	align.MaxTorque = config.maxTorque * math.clamp(currentIntensity * 1.2, 0.15, 1)
	align.Responsiveness = config.responsiveness
	align.CFrame = CFrame.fromOrientation(pitch, yaw, roll)
	align.Enabled = true
end)
