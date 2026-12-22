-- えんぴつマスター3D ロブロックス版 v2（サーバー側）
-- 置き場所: ServerScriptService に Script を作って、この中身を貼る
-- 校庭・校舎・教室・おうちを自動で作ります。
-- ドアに触ると教室へワープして授業が始まります（漢字と算数、全5問）。
-- 授業が終わるとおうちに帰って遊べます。

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- 画面とやり取りする合図
local enteredEvent = Instance.new("RemoteEvent")
enteredEvent.Name = "EnteredClassroom"
enteredEvent.Parent = ReplicatedStorage
local questionEvent = Instance.new("RemoteEvent")
questionEvent.Name = "LessonQuestion"
questionEvent.Parent = ReplicatedStorage
local answerEvent = Instance.new("RemoteEvent")
answerEvent.Name = "LessonAnswer"
answerEvent.Parent = ReplicatedStorage
local resultEvent = Instance.new("RemoteEvent")
resultEvent.Name = "LessonResult"
resultEvent.Parent = ReplicatedStorage
local dogEvent = Instance.new("RemoteEvent")
dogEvent.Name = "DogHit"
dogEvent.Parent = ReplicatedStorage

-- 授業の問題（問題、答えの候補、正解の番号）
local QUESTIONS = {
	{ "「森」の読み方は？", { "もり", "はやし", "き" }, 1 },
	{ "7 × 8 は？", { "54", "56", "48" }, 2 },
	{ "「桜」の読み方は？", { "うめ", "もも", "さくら" }, 3 },
	{ "36 ÷ 4 は？", { "9", "8", "6" }, 1 },
	{ "「龍」の読み方は？", { "とら", "りゅう", "へび" }, 2 },
	{ "15 + 27 は？", { "32", "52", "42" }, 3 },
	{ "「星」の読み方は？", { "ほし", "つき", "そら" }, 1 },
	{ "9 × 6 は？", { "45", "54", "63" }, 2 },
}
local QUESTIONS_PER_LESSON = 5

-- パーツを作るお手伝い関数
local function makePart(name, size, position, color, parent)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Position = position
	part.Color = color
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local world = Instance.new("Folder")
world.Name = "EnpitsuMaster"
world.Parent = workspace

-- 校庭（緑の地面）
makePart("Ground", Vector3.new(200, 1, 200), Vector3.new(0, -0.5, 0),
	Color3.fromRGB(85, 170, 85), world)

-- スタート地点（校舎の南側、校舎を向いて立つ）
local spawn = Instance.new("SpawnLocation")
spawn.Name = "Start"
spawn.Size = Vector3.new(6, 1, 6)
spawn.Position = Vector3.new(0, 0.5, 40)
spawn.Color = Color3.fromRGB(255, 255, 255)
spawn.Anchored = true
spawn.Neutral = true
spawn.Parent = world

-- 校舎（黄色い建物）
local school = Instance.new("Model")
school.Name = "School"
school.Parent = world
makePart("Building", Vector3.new(36, 20, 24), Vector3.new(0, 10, 0),
	Color3.fromRGB(255, 204, 85), school)
makePart("Roof", Vector3.new(40, 2, 28), Vector3.new(0, 21, 0),
	Color3.fromRGB(180, 80, 60), school)
for _, x in ipairs({-12, -6, 6, 12}) do
	makePart("Window", Vector3.new(4, 5, 0.4), Vector3.new(x, 13, 12.2),
		Color3.fromRGB(170, 212, 255), school)
end
-- ドア（茶色）。ここに触ると教室へワープ
local door = makePart("Door", Vector3.new(6, 10, 1), Vector3.new(0, 5, 12.5),
	Color3.fromRGB(102, 51, 0), school)

-- 教室（校舎から離れた場所に作る）
local classroom = Instance.new("Model")
classroom.Name = "Classroom"
classroom.Parent = world
local base = Vector3.new(0, 0, -200)
makePart("Floor", Vector3.new(48, 1, 48), base + Vector3.new(0, -0.5, 0),
	Color3.fromRGB(222, 196, 160), classroom)
makePart("WallBack", Vector3.new(48, 16, 1), base + Vector3.new(0, 8, -24),
	Color3.fromRGB(170, 212, 255), classroom)
makePart("WallFront", Vector3.new(48, 16, 1), base + Vector3.new(0, 8, 24),
	Color3.fromRGB(170, 212, 255), classroom)
makePart("WallLeft", Vector3.new(1, 16, 48), base + Vector3.new(-24, 8, 0),
	Color3.fromRGB(170, 212, 255), classroom)
makePart("WallRight", Vector3.new(1, 16, 48), base + Vector3.new(24, 8, 0),
	Color3.fromRGB(170, 212, 255), classroom)
-- 黒板
local blackboard = makePart("Blackboard", Vector3.new(24, 8, 0.4),
	base + Vector3.new(0, 8, -23.2), Color3.fromRGB(40, 90, 60), classroom)
local boardGui = Instance.new("SurfaceGui")
boardGui.Face = Enum.NormalId.Front
boardGui.Parent = blackboard
local boardText = Instance.new("TextLabel")
boardText.Size = UDim2.new(1, 0, 1, 0)
boardText.BackgroundTransparency = 1
boardText.Font = Enum.Font.SourceSansBold
boardText.TextScaled = true
boardText.TextColor3 = Color3.fromRGB(255, 255, 255)
boardText.Text = "じゅぎょうをはじめます"
boardText.Parent = boardGui
-- 先生の机
makePart("TeacherDesk", Vector3.new(10, 4, 4), base + Vector3.new(0, 2, -16),
	Color3.fromRGB(139, 69, 19), classroom)
-- みんなの机（3列×3行）
for row = 0, 2 do
	for col = -1, 1 do
		makePart("Desk", Vector3.new(6, 3, 4),
			base + Vector3.new(col * 12, 1.5, -4 + row * 10),
			Color3.fromRGB(210, 180, 140), classroom)
	end
end
local classroomSpawn = base + Vector3.new(0, 3, 20)

-- おうち（授業のあと帰る場所。すべり台とトランポリン付き）
local home = Instance.new("Model")
home.Name = "Home"
home.Parent = world
local homeBase = Vector3.new(0, 0, 220)
makePart("HomeGround", Vector3.new(80, 1, 80), homeBase + Vector3.new(0, -0.5, 0),
	Color3.fromRGB(140, 220, 140), home)
makePart("House", Vector3.new(24, 14, 20), homeBase + Vector3.new(-18, 7, -14),
	Color3.fromRGB(255, 230, 200), home)
makePart("HouseRoof", Vector3.new(28, 2, 24), homeBase + Vector3.new(-18, 15, -14),
	Color3.fromRGB(200, 90, 90), home)
makePart("HouseDoor", Vector3.new(5, 8, 1), homeBase + Vector3.new(-18, 4, -3.5),
	Color3.fromRGB(102, 51, 0), home)
-- すべり台
local slide = Instance.new("WedgePart")
slide.Name = "Slide"
slide.Size = Vector3.new(6, 10, 22)
slide.Position = homeBase + Vector3.new(14, 5, -6)
slide.Color = Color3.fromRGB(255, 120, 120)
slide.Anchored = true
slide.Parent = home
makePart("SlideTop", Vector3.new(6, 1, 6), homeBase + Vector3.new(14, 10.5, -20),
	Color3.fromRGB(255, 180, 120), home)
-- トランポリン（乗ると跳ねる）
local trampoline = makePart("Trampoline", Vector3.new(14, 1, 14),
	homeBase + Vector3.new(14, 0.5, 16), Color3.fromRGB(80, 80, 200), home)
trampoline.Touched:Connect(function(hit)
	local root = hit.Parent and hit.Parent:FindFirstChild("HumanoidRootPart")
	if root then
		root.AssemblyLinearVelocity = Vector3.new(
			root.AssemblyLinearVelocity.X, 55, root.AssemblyLinearVelocity.Z)
	end
end)
local homeSpawn = homeBase + Vector3.new(0, 3, 10)


-- 通学路の犬（邪魔してくる。ぶつかるとスタートに戻る）
local dogs = {}
local function makeDog(z, range, speed, phase)
	local model = Instance.new("Model")
	model.Name = "Dog"
	local body = makePart("Body", Vector3.new(4, 2.5, 2),
		Vector3.new(0, 1.8, z), Color3.fromRGB(200, 160, 110), model)
	makePart("Head", Vector3.new(2, 2, 2), Vector3.new(2.8, 2.8, z),
		Color3.fromRGB(210, 175, 125), model)
	makePart("Ear1", Vector3.new(0.6, 1.4, 0.6), Vector3.new(2.4, 4.2, z - 0.6),
		Color3.fromRGB(160, 120, 80), model)
	makePart("Ear2", Vector3.new(0.6, 1.4, 0.6), Vector3.new(2.4, 4.2, z + 0.6),
		Color3.fromRGB(160, 120, 80), model)
	makePart("Tail", Vector3.new(1.6, 0.5, 0.5), Vector3.new(-2.6, 2.6, z),
		Color3.fromRGB(160, 120, 80), model)
	for _, x in ipairs({-1.4, 1.4}) do
		for _, zz in ipairs({-0.7, 0.7}) do
			makePart("Leg", Vector3.new(0.7, 1.4, 0.7),
				Vector3.new(x, 0.7, z + zz), Color3.fromRGB(190, 150, 100), model)
		end
	end
	model.PrimaryPart = body
	model.Parent = world
	local dog = { model = model, z = z, range = range, speed = speed, phase = phase }
	table.insert(dogs, dog)

	body.Touched:Connect(function(hit)
		local character = hit.Parent
		local player = Players:GetPlayerFromCharacter(character)
		if not player or entered[player] then
			return
		end
		local root = character:FindFirstChild("HumanoidRootPart")
		if root then
			root.CFrame = CFrame.new(0, 3, 40)
			dogEvent:FireClient(player)
		end
	end)
end
makeDog(32, 14, 0.9, 0)
makeDog(25, 18, 1.3, 2)
makeDog(18, 12, 1.7, 4)

task.spawn(function()
	while true do
		local t = os.clock()
		for _, dog in ipairs(dogs) do
			local x = math.sin(t * dog.speed + dog.phase) * dog.range
			local facing = math.cos(t * dog.speed + dog.phase)
			local angle = (facing >= 0) and 0 or math.pi
			dog.model:PivotTo(CFrame.new(x, 0, dog.z)
				* CFrame.Angles(0, angle, 0)
				* CFrame.new(0, 1.8, 0))
		end
		task.wait(0.05)
	end
end)

-- ===== 授業の進め方 =====
local lessons = {} -- [player] = { questions = {...}, index, stars }

local function sendQuestion(player)
	local lesson = lessons[player]
	if not lesson then
		return
	end
	local q = lesson.questions[lesson.index]
	boardText.Text = q[1]
	questionEvent:FireClient(player, lesson.index, QUESTIONS_PER_LESSON,
		q[1], q[2], lesson.stars)
end

local function startLesson(player)
	-- 問題をシャッフルして5問選ぶ
	local pool = {}
	for _, q in ipairs(QUESTIONS) do
		table.insert(pool, q)
	end
	for i = #pool, 2, -1 do
		local j = math.random(1, i)
		pool[i], pool[j] = pool[j], pool[i]
	end
	local chosen = {}
	for i = 1, QUESTIONS_PER_LESSON do
		table.insert(chosen, pool[i])
	end
	lessons[player] = { questions = chosen, index = 1, stars = 0 }
	sendQuestion(player)
end

answerEvent.OnServerEvent:Connect(function(player, choice)
	local lesson = lessons[player]
	if not lesson then
		return
	end
	local q = lesson.questions[lesson.index]
	local correct = (choice == q[3])
	if correct then
		lesson.stars += 1
	end
	lesson.index += 1
	if lesson.index > QUESTIONS_PER_LESSON then
		-- 授業おわり。おうちに帰る
		local stars = lesson.stars
		lessons[player] = nil
		boardText.Text = "じゅぎょうおわり！"
		resultEvent:FireClient(player, stars, QUESTIONS_PER_LESSON)
		task.delay(2, function()
			local character = player.Character
			local root = character
				and character:FindFirstChild("HumanoidRootPart")
			if root then
				root.CFrame = CFrame.lookAt(homeSpawn,
					homeBase + Vector3.new(14, 3, -6))
			end
		end)
	else
		sendQuestion(player)
	end
end)

-- ドアに触ったら教室へワープして授業開始（1人1回だけ）
local entered = {}
door.Touched:Connect(function(hit)
	local character = hit.Parent
	local player = Players:GetPlayerFromCharacter(character)
	if not player or entered[player] then
		return
	end
	entered[player] = true
	local root = character:FindFirstChild("HumanoidRootPart")
	if root then
		root.CFrame = CFrame.lookAt(classroomSpawn, base + Vector3.new(0, 3, -24))
		enteredEvent:FireClient(player)
		task.delay(2, function()
			startLesson(player)
		end)
	end
end)

Players.PlayerAdded:Connect(function(player)
	player.CharacterAdded:Connect(function()
		entered[player] = nil
		lessons[player] = nil
	end)
end)
