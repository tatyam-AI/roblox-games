-- えんぴつマスター3D ロブロックス版 v2（画面側）
-- 置き場所: StarterPlayer > StarterPlayerScripts に LocalScript を作って、この中身を貼る
-- 一人称視点、矢印ボタン、🎒ランドセル、授業の問題画面を出します。

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
player.CameraMode = Enum.CameraMode.LockFirstPerson

local gui = Instance.new("ScreenGui")
gui.Name = "EnpitsuMasterGui"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

-- 左上の案内
local info = Instance.new("TextLabel")
info.Name = "Info"
info.Size = UDim2.new(0, 340, 0, 44)
info.Position = UDim2.new(0, 10, 0, 10)
info.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
info.TextColor3 = Color3.fromRGB(0, 0, 0)
info.Font = Enum.Font.SourceSansBold
info.TextSize = 24
info.Text = "🏫 校舎を目指そう"
info.Parent = gui
local infoCorner = Instance.new("UICorner")
infoCorner.CornerRadius = UDim.new(0, 10)
infoCorner.Parent = info

-- 矢印ボタン（十字配置、長押しで移動）
local pad = Instance.new("Frame")
pad.Name = "Pad"
pad.Size = UDim2.new(0, 260, 0, 260)
pad.Position = UDim2.new(0.5, -130, 1, -280)
pad.BackgroundTransparency = 1
pad.Parent = gui

local function makeButton(text, x, y)
	local button = Instance.new("TextButton")
	button.Size = UDim2.new(0, 80, 0, 80)
	button.Position = UDim2.new(0, x, 0, y)
	button.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	button.Font = Enum.Font.SourceSansBold
	button.TextSize = 36
	button.Text = text
	button.Parent = pad
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 15)
	corner.Parent = button
	return button
end

local btnForward = makeButton("⬆️", 90, 0)
local btnLeft = makeButton("⬅️", 0, 90)
local btnRight = makeButton("➡️", 180, 90)
local btnBack = makeButton("⬇️", 90, 180)

local pressed = { forward = false, back = false, left = false, right = false }
local function bind(button, key)
	button.MouseButton1Down:Connect(function() pressed[key] = true end)
	button.MouseButton1Up:Connect(function() pressed[key] = false end)
	button.MouseLeave:Connect(function() pressed[key] = false end)
end
bind(btnForward, "forward")
bind(btnBack, "back")
bind(btnLeft, "left")
bind(btnRight, "right")

local TURN_SPEED = math.rad(90)
RunService.RenderStepped:Connect(function(deltaTime)
	local character = player.Character
	if not character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root then
		return
	end
	local turn = 0
	if pressed.left then turn += 1 end
	if pressed.right then turn -= 1 end
	if turn ~= 0 then
		root.CFrame = root.CFrame * CFrame.Angles(0, turn * TURN_SPEED * deltaTime, 0)
	end
	local move = 0
	if pressed.forward then move += 1 end
	if pressed.back then move -= 1 end
	if move ~= 0 then
		humanoid:Move(root.CFrame.LookVector * move, false)
	end
end)

-- 🎒ランドセルボタン（右下）
local randoseruButton = Instance.new("TextButton")
randoseruButton.Size = UDim2.new(0, 90, 0, 90)
randoseruButton.Position = UDim2.new(1, -110, 1, -110)
randoseruButton.BackgroundColor3 = Color3.fromRGB(220, 60, 60)
randoseruButton.Font = Enum.Font.SourceSansBold
randoseruButton.TextSize = 44
randoseruButton.Text = "🎒"
randoseruButton.Parent = gui
local rCorner = Instance.new("UICorner")
rCorner.CornerRadius = UDim.new(0, 18)
rCorner.Parent = randoseruButton

-- ランドセルの中身パネル
local bagPanel = Instance.new("Frame")
bagPanel.Size = UDim2.new(0, 300, 0, 280)
bagPanel.Position = UDim2.new(0.5, -150, 0.5, -140)
bagPanel.BackgroundColor3 = Color3.fromRGB(255, 250, 240)
bagPanel.Visible = false
bagPanel.Parent = gui
local bagCorner = Instance.new("UICorner")
bagCorner.CornerRadius = UDim.new(0, 16)
bagCorner.Parent = bagPanel

local bagTitle = Instance.new("TextLabel")
bagTitle.Size = UDim2.new(1, 0, 0, 50)
bagTitle.BackgroundTransparency = 1
bagTitle.Font = Enum.Font.SourceSansBold
bagTitle.TextSize = 28
bagTitle.Text = "🎒 ランドセルの中身"
bagTitle.Parent = bagPanel

local items = { "✏️ えんぴつ ×5", "📓 ノート", "🧽 消しゴム", "📏 定規", "🎨 色えんぴつ" }
for i, item in ipairs(items) do
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -40, 0, 40)
	label.Position = UDim2.new(0, 30, 0, 50 + (i - 1) * 44)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.SourceSansBold
	label.TextSize = 26
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = item
	label.Parent = bagPanel
end

randoseruButton.MouseButton1Click:Connect(function()
	bagPanel.Visible = not bagPanel.Visible
end)

-- 授業の問題パネル
local lessonPanel = Instance.new("Frame")
lessonPanel.Size = UDim2.new(0, 460, 0, 340)
lessonPanel.Position = UDim2.new(0.5, -230, 0.5, -170)
lessonPanel.BackgroundColor3 = Color3.fromRGB(40, 90, 60)
lessonPanel.Visible = false
lessonPanel.Parent = gui
local lessonCorner = Instance.new("UICorner")
lessonCorner.CornerRadius = UDim.new(0, 16)
lessonCorner.Parent = lessonPanel

local questionLabel = Instance.new("TextLabel")
questionLabel.Size = UDim2.new(1, -40, 0, 110)
questionLabel.Position = UDim2.new(0, 20, 0, 10)
questionLabel.BackgroundTransparency = 1
questionLabel.Font = Enum.Font.SourceSansBold
questionLabel.TextSize = 34
questionLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
questionLabel.TextWrapped = true
questionLabel.Parent = lessonPanel

local answerEvent = ReplicatedStorage:WaitForChild("LessonAnswer")
local choiceButtons = {}
for i = 1, 3 do
	local button = Instance.new("TextButton")
	button.Size = UDim2.new(1, -80, 0, 56)
	button.Position = UDim2.new(0, 40, 0, 130 + (i - 1) * 68)
	button.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	button.Font = Enum.Font.SourceSansBold
	button.TextSize = 30
	button.Parent = lessonPanel
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = button
	button.MouseButton1Click:Connect(function()
		lessonPanel.Visible = false
		answerEvent:FireServer(i)
	end)
	choiceButtons[i] = button
end

local questionEvent = ReplicatedStorage:WaitForChild("LessonQuestion")
questionEvent.OnClientEvent:Connect(function(index, total, question, choices, stars)
	info.Text = "📚 授業中 " .. index .. "/" .. total .. "問目 ⭐" .. stars
	questionLabel.Text = question
	for i = 1, 3 do
		choiceButtons[i].Text = choices[i]
	end
	lessonPanel.Visible = true
end)

local resultEvent = ReplicatedStorage:WaitForChild("LessonResult")
resultEvent.OnClientEvent:Connect(function(stars, total)
	lessonPanel.Visible = false
	info.Text = "🎉 授業おわり！⭐" .. stars .. "/" .. total .. " おうちに帰ろう"
	task.wait(4)
	info.Text = "🏠 おうちで遊ぼう（すべり台とトランポリン）"
end)

local enteredEvent = ReplicatedStorage:WaitForChild("EnteredClassroom")
enteredEvent.OnClientEvent:Connect(function()
	info.Text = "🏫 教室に入った！ランドセルから道具を出そう🎒"
end)

local dogEvent = ReplicatedStorage:WaitForChild("DogHit")
dogEvent.OnClientEvent:Connect(function()
	info.Text = "🐶 犬にぶつかった！スタートに戻る"
	task.wait(2)
	info.Text = "🏫 犬をよけて校舎を目指そう"
end)
