-- Stand script (LocalScript)
-- Put in: StarterPlayer > StarterPlayerScripts

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local ContentProvider = game:GetService("ContentProvider")
local UserInputService = game:GetService("UserInputService")
local player = Players.LocalPlayer

---------------- Settings ----------------
local distance = 4          -- studs behind the target (change with the GUI)
local height = 3            -- studs above the target (change with the GUI)
local SMOOTH = 8            -- higher = snappier
local BOB = 0.3             -- floating up and down

local HEAVY_DAMAGE = 25     -- damage at or above this counts as heavy
local EFFECT_COOLDOWN = 1.1  -- seconds between effects (death always plays)
local IMAGE_TIME = 1        -- how long each image stays on screen

local DODGE_DISTANCE = 15   -- sidestep when YOU get hurt
local DODGE_TIME = 0.8

-- Effects (only YOU see and hear these)
local SMALL_IMAGES = {
	"rbxassetid://14140457005",
	"rbxassetid://11321570145",
	"rbxassetid://10956448307",
}
local SMALL_SOUND = "rbxassetid://130720126351490"

local HEAVY_IMAGE = "rbxassetid://7466117963"
local HEAVY_SOUND = "rbxassetid://136487827237413"

local DEATH_IMAGES = {
	"rbxassetid://84737177218215",
	"rbxassetid://126422228814757",
}
local DEATH_SOUND = "rbxassetid://137100035389921"

---------------- State ----------------
local target = nil          -- Player we are attached to
local lastRoot = nil        -- target's root part on the previous frame
local offset = nil          -- our position relative to the target (right, up, back)
local aura = nil            -- glow effect (only visible to you)
local lastHealth = nil      -- our health last frame
local dodgeUntil = 0
local dodgeSide = -1
local watchedHum = nil      -- target's humanoid
local watchedHealth = nil   -- target's health last frame
local lastEffect = 0
local loaded = {}           -- tracks already loaded on our character
local copied = {}           -- [animationId] = our AnimationTrack
local collisions = {}       -- [part] = original CanCollide

---------------- GUI ----------------
local gui = Instance.new("ScreenGui")
gui.Name = "StandGui"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local TITLE_H = 28
local FULL_H = TITLE_H + 215

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(240, FULL_H)
frame.Position = UDim2.new(0, 10, 0, 10) -- top-left, under the Roblox top bar
frame.BackgroundColor3 = Color3.fromRGB(30, 30, 36)
frame.BorderSizePixel = 0
frame.Parent = gui

-- smaller on phones/tablets
local scale = Instance.new("UIScale")
scale.Scale = UserInputService.TouchEnabled and 0.75 or 1
scale.Parent = frame

-- title bar (drag here to move the window)
local titleBar = Instance.new("Frame")
titleBar.Size = UDim2.new(1, 0, 0, TITLE_H)
titleBar.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
titleBar.BorderSizePixel = 0
titleBar.Parent = frame

local titleText = Instance.new("TextLabel")
titleText.Size = UDim2.new(1, -40, 1, 0)
titleText.Position = UDim2.fromOffset(10, 0)
titleText.BackgroundTransparency = 1
titleText.Text = "Stand"
titleText.TextXAlignment = Enum.TextXAlignment.Left
titleText.TextColor3 = Color3.new(1, 1, 1)
titleText.Font = Enum.Font.GothamBold
titleText.TextSize = 14
titleText.Parent = titleBar

local minimizeBtn = Instance.new("TextButton")
minimizeBtn.Size = UDim2.fromOffset(34, TITLE_H)
minimizeBtn.Position = UDim2.new(1, -34, 0, 0)
minimizeBtn.BackgroundTransparency = 1
minimizeBtn.Text = "-"
minimizeBtn.TextColor3 = Color3.new(1, 1, 1)
minimizeBtn.Font = Enum.Font.GothamBold
minimizeBtn.TextSize = 20
minimizeBtn.Parent = titleBar

local body = Instance.new("Frame")
body.Size = UDim2.new(1, 0, 1, -TITLE_H)
body.Position = UDim2.fromOffset(0, TITLE_H)
body.BackgroundTransparency = 1
body.Parent = frame

minimizeBtn.Activated:Connect(function()
	body.Visible = not body.Visible
	frame.Size = UDim2.fromOffset(240, body.Visible and FULL_H or TITLE_H)
	minimizeBtn.Text = body.Visible and "-" or "+"
end)

-- dragging (mouse or touch)
local dragging, dragStart, startPos
titleBar.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch then
		dragging = true
		dragStart = input.Position
		startPos = frame.Position
		input.Changed:Connect(function()
			if input.UserInputState == Enum.UserInputState.End then dragging = false end
		end)
	end
end)
UserInputService.InputChanged:Connect(function(input)
	if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
		or input.UserInputType == Enum.UserInputType.Touch) then
		local d = (input.Position - dragStart) / scale.Scale
		frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
			startPos.Y.Scale, startPos.Y.Offset + d.Y)
	end
end)

local function make(class, text, x, y, w, color)
	local obj = Instance.new(class)
	obj.Size = UDim2.fromOffset(w, 30)
	obj.Position = UDim2.fromOffset(x, y)
	obj.BackgroundColor3 = color
	obj.TextColor3 = Color3.new(1, 1, 1)
	obj.Font = Enum.Font.GothamMedium
	obj.TextSize = 14
	obj.Text = text
	obj.Parent = body
	return obj
end

local dark = Color3.fromRGB(30, 30, 36)
local grey = Color3.fromRGB(70, 70, 85)

local box = make("TextBox", "", 10, 10, 220, Color3.fromRGB(55, 55, 65))
box.PlaceholderText = "Enter username"
box.ClearTextOnFocus = false
local attachBtn = make("TextButton", "Summon", 10, 50, 105, Color3.fromRGB(50, 130, 80))
local detachBtn = make("TextButton", "Detach", 125, 50, 105, Color3.fromRGB(160, 60, 60))

local heightDown = make("TextButton", "Lower", 10, 90, 70, grey)
local heightLabel = make("TextLabel", "Height: " .. height, 85, 90, 70, dark)
local heightUp = make("TextButton", "Higher", 160, 90, 70, grey)

local distCloser = make("TextButton", "Closer", 10, 130, 70, grey)
local distLabel = make("TextLabel", "Dist: " .. distance, 85, 130, 70, dark)
local distFarther = make("TextButton", "Farther", 160, 130, 70, grey)

local status = make("TextLabel", "Not attached", 10, 175, 220, dark)

-- layer for the pop-up images
local popupGui = Instance.new("ScreenGui")
popupGui.Name = "StandPopups"
popupGui.ResetOnSpawn = false
popupGui.IgnoreGuiInset = true
popupGui.DisplayOrder = 50
popupGui.Parent = player:WaitForChild("PlayerGui")

---------------- Effects (client only) ----------------
local function playSound(id, speed)
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = 1
	sound.PlaybackSpeed = speed or 1 -- changes the pitch
	sound.Parent = SoundService
	sound.Ended:Connect(function() sound:Destroy() end)
	sound:Play()
	task.delay(20, function()
		if sound.Parent then sound:Destroy() end
	end)
end

local function popImage(id, xScale)
	local size = math.random(180, 320)
	local img = Instance.new("ImageLabel")
	img.Image = id
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Position = UDim2.fromScale(xScale or math.random(15, 85) / 100, math.random(20, 80) / 100)
	img.Size = UDim2.fromOffset(0, 0)
	img.Rotation = math.random(-20, 20)
	img.BackgroundTransparency = 1
	img.Parent = popupGui

	TweenService:Create(img, TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = UDim2.fromOffset(size, size),
	}):Play()

	-- 0.15 pop in + hold + 0.2 fade out = IMAGE_TIME seconds total
	task.delay(IMAGE_TIME - 0.2, function()
		TweenService:Create(img, TweenInfo.new(0.2), { ImageTransparency = 1 }):Play()
		task.delay(0.2, function() img:Destroy() end)
	end)
end

-- load everything up front so the images show instantly
task.spawn(function()
	local assets = { SMALL_SOUND, HEAVY_IMAGE, HEAVY_SOUND, DEATH_SOUND }
	for _, id in ipairs(SMALL_IMAGES) do table.insert(assets, id) end
	for _, id in ipairs(DEATH_IMAGES) do table.insert(assets, id) end
	pcall(function() ContentProvider:PreloadAsync(assets) end)
end)

local function smallDamageEffect()
	popImage(SMALL_IMAGES[math.random(#SMALL_IMAGES)])
	playSound(SMALL_SOUND, 1)
end

local function heavyDamageEffect()
	popImage(HEAVY_IMAGE)
	playSound(HEAVY_SOUND, 0.7 + math.random() * 0.9) -- random pitch
end

local function deathEffect()
	popImage(DEATH_IMAGES[1], 0.3)
	popImage(DEATH_IMAGES[2], 0.7)
	playSound(DEATH_SOUND, 1)
end

---------------- Helpers ----------------
local function getParts(plr)
	local char = plr and plr.Character
	if not char then return end
	local root = char:FindFirstChild("HumanoidRootPart")
	local hum = char:FindFirstChildOfClass("Humanoid")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if root and animator then
		return char, root, animator
	end
end

local function stopCopied()
	for _, track in pairs(copied) do
		track:Stop(0.1)
	end
	table.clear(copied)
end

local function setDefaultAnimations(enabled)
	local char, _, animator = getParts(player)
	if not char then return end
	local animate = char:FindFirstChild("Animate")
	if animate then animate.Disabled = not enabled end
	if not enabled then
		for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
			track:Stop(0)
		end
	end
end

local function land()
	local char, root = getParts(player)
	if not char then return end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char, target and target.Character }
	params.RespectCanCollide = true
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -500, 0), params)
	if hit then
		root.CFrame = root.CFrame - root.Position + hit.Position + Vector3.new(0, 3.5, 0)
		root.AssemblyLinearVelocity = Vector3.zero
	end
end

local function detach(message)
	if target then
		land()
		target = nil
		stopCopied()
		setDefaultAnimations(true)
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.PlatformStand = false
			hum:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
		for part, value in pairs(collisions) do
			part.CanCollide = value
		end
		table.clear(collisions)
	end
	lastRoot, offset = nil, nil
	lastHealth, dodgeUntil = nil, 0
	watchedHum, watchedHealth = nil, nil
	if aura then
		aura:Destroy()
		aura = nil
	end
	status.Text = message or "Not attached"
end

local function findPlayer(name)
	name = string.lower((string.gsub(name, "%s", "")))
	if name == "" then return end
	local partial = nil
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= player then
			local user = string.lower(plr.Name)
			local display = string.lower(plr.DisplayName)
			if user == name then return plr end
			if string.sub(user, 1, #name) == name or string.sub(display, 1, #name) == name then
				partial = plr
			end
		end
	end
	return partial
end

local function attach()
	local found = findPlayer(box.Text)
	if not found then
		status.Text = "Player not found"
		return
	end
	if not getParts(player) or not getParts(found) then
		status.Text = "Character not loaded yet"
		return
	end
	detach()
	target = found
	setDefaultAnimations(false)
	player.Character:FindFirstChildOfClass("Humanoid").PlatformStand = true
	aura = Instance.new("Highlight")
	aura.FillColor = Color3.fromRGB(150, 80, 255)
	aura.OutlineColor = Color3.fromRGB(220, 180, 255)
	aura.FillTransparency = 0.6
	aura.DepthMode = Enum.HighlightDepthMode.Occluded
	aura.Parent = player.Character
	status.Text = "Stand summoned: " .. found.Name
end

---------------- GUI buttons ----------------
attachBtn.Activated:Connect(attach)
detachBtn.Activated:Connect(function() detach() end)
box.FocusLost:Connect(function(enterPressed)
	if enterPressed then attach() end
end)

local function changeHeight(amount)
	height = math.clamp(height + amount, 0, 30)
	heightLabel.Text = "Height: " .. height
end
heightUp.Activated:Connect(function() changeHeight(2) end)
heightDown.Activated:Connect(function() changeHeight(-2) end)

local function changeDistance(amount)
	distance = math.clamp(distance + amount, 2, 40)
	distLabel.Text = "Dist: " .. distance
end
distFarther.Activated:Connect(function() changeDistance(1) end)
distCloser.Activated:Connect(function() changeDistance(-1) end)

---------------- Animation copying ----------------
local function copyAnimations(theirAnimator, myAnimator)
	-- if an animation is playing twice, only copy the strongest one
	local active = {}
	for _, source in ipairs(theirAnimator:GetPlayingAnimationTracks()) do
		local id = source.Animation and source.Animation.AnimationId
		if id and id ~= "" and (not active[id] or source.WeightCurrent > active[id].WeightCurrent) then
			active[id] = source
		end
	end

	for id, source in pairs(active) do
		local track = loaded[id]
		if not track then
			local anim = Instance.new("Animation")
			anim.AnimationId = id
			track = myAnimator:LoadAnimation(anim)
			loaded[id] = track
		end

		local weight = math.max(source.WeightCurrent, 0.001)
		track.Priority = source.Priority
		track.Looped = source.Looped

		if copied[id] ~= track then
			copied[id] = track
			track:Play(0.1, weight, source.Speed)
			track.TimePosition = source.TimePosition
		else
			track:AdjustSpeed(source.Speed)
			track:AdjustWeight(weight, 0.1)

			-- only correct big drift, and ignore the jump when a loop restarts
			local drift = math.abs(track.TimePosition - source.TimePosition)
			if source.Looped and source.Length > 0 then
				drift = math.min(drift, math.abs(source.Length - drift))
			end
			if track.IsPlaying and drift > 0.35 then
				track.TimePosition = source.TimePosition
			end
		end
	end

	for id, track in pairs(copied) do
		if not active[id] then
			track:Stop(0.1)
			copied[id] = nil
		end
	end
end

---------------- Main loop ----------------
RunService.Stepped:Connect(function()
	if not target or not player.Character then return end
	-- turn off our collisions so we don't fling anyone
	for _, part in ipairs(player.Character:GetDescendants()) do
		if part:IsA("BasePart") and part.CanCollide then
			collisions[part] = true
			part.CanCollide = false
		end
	end
end)

RunService.Heartbeat:Connect(function(dt)
	if not target then return end

	local _, myRoot, myAnimator = getParts(player)
	local _, theirRoot, theirAnimator = getParts(target)
	if not myRoot or not theirRoot then return end

	local now = os.clock()

	-- watch the TARGET's health for the funny effects
	local theirHum = target.Character:FindFirstChildOfClass("Humanoid")
	if theirHum ~= watchedHum then
		watchedHum = theirHum
		watchedHealth = theirHum.Health
	else
		local health = theirHum.Health
		if health < watchedHealth then
			local damage = watchedHealth - health
			if health <= 0 then
				lastEffect = now
				deathEffect()
			elseif now - lastEffect >= EFFECT_COOLDOWN then
				lastEffect = now
				if damage >= HEAVY_DAMAGE then
					heavyDamageEffect()
				else
					smallDamageEffect()
				end
			end
		end
		watchedHealth = health
	end

	local look = theirRoot.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.01 then return end
	flat = flat.Unit

	if theirRoot ~= lastRoot then
		offset = Vector3.zero -- start inside them, then glide out
		lastRoot = theirRoot
	end

	-- dodge when OUR health drops
	local myHealth = player.Character:FindFirstChildOfClass("Humanoid").Health
	local hit = lastHealth ~= nil and myHealth < lastHealth
	lastHealth = myHealth

	if hit and now >= dodgeUntil then
		dodgeSide = -dodgeSide
		dodgeUntil = now + DODGE_TIME
		offset = Vector3.new(dodgeSide * DODGE_DISTANCE, offset.Y, offset.Z) -- instant sidestep
	end

	-- offset is (right, up, forward) from the target; behind them is negative forward
	local side = 0
	if now < dodgeUntil then
		side = dodgeSide * DODGE_DISTANCE
	end
	local goal = Vector3.new(side, height, -distance)
	offset = offset:Lerp(goal, 1 - math.exp(-SMOOTH * dt))

	local right = flat:Cross(Vector3.yAxis)
	local float = math.sin(now * 2.5) * BOB
	local standPos = theirRoot.Position
		+ right * offset.X
		+ Vector3.yAxis * (offset.Y + float)
		+ flat * offset.Z

	myRoot.CFrame = CFrame.lookAt(standPos, standPos + flat)
	myRoot.AssemblyLinearVelocity = Vector3.zero
	myRoot.AssemblyAngularVelocity = Vector3.zero

	copyAnimations(theirAnimator, myAnimator)
end)

---------------- Cleanup ----------------
Players.PlayerRemoving:Connect(function(plr)
	if plr == target then detach("Target left the game") end
end)

player.CharacterRemoving:Connect(function()
	detach("You respawned, attach again")
	table.clear(loaded)
end)
