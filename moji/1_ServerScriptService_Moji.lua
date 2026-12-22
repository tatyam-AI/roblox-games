-- 文字を盗め！（サーバー側）
-- 置き場所: ServerScriptService に Script を作って、この中身を貼る
-- フィールドの巣から卵を盗んで、追ってくる守り手から逃げ切ろう。
-- 遠いエリアほど難しい漢字が生まれて、お金もたくさん稼げる。
-- ただし守り手も速いので、基地のランニングマシンで足を鍛えよう。

local Players = game:GetService("Players")

-- ===== 設定 =====
local HATCH_TIME = 5        -- 孵化にかかる時間（秒）
local EGG_RESPAWN = 10      -- 卵が巣に戻るまでの時間（秒）
local SLOTS_PER_BASE = 8    -- 基地に置ける文字の数
local SAFE_X = 10           -- ここより左（マイナス側）が安全地帯
local BASE_WALKSPEED = 16   -- 最初の足の速さ
local SPEED_PER_LEVEL = 1   -- 速さレベル1つで増える速さ
local POINTS_PER_LEVEL = 10 -- レベルアップに必要なトレーニング点

-- エリア設定（距離、守り手の速さ、漢字リスト、毎秒のお金、色）
local ZONES = {
	{
		name = "エリア1 ひらがなの森", x = 70, guardSpeed = 14, income = 2,
		color = Color3.fromRGB(255, 255, 255),
		kanji = {
			{ "あ", "あ" }, { "い", "い" }, { "う", "う" },
			{ "え", "え" }, { "お", "お" }, { "か", "か" },
		},
	},
	{
		name = "エリア2 かんたん漢字", x = 160, guardSpeed = 21, income = 10,
		color = Color3.fromRGB(180, 255, 180),
		kanji = {
			{ "一", "いち" }, { "二", "に" }, { "三", "さん" },
			{ "人", "ひと" }, { "山", "やま" }, { "川", "かわ" },
		},
	},
	{
		name = "エリア3 ふつうの漢字", x = 250, guardSpeed = 27, income = 30,
		color = Color3.fromRGB(150, 220, 255),
		kanji = {
			{ "森", "もり" }, { "海", "うみ" }, { "空", "そら" },
			{ "星", "ほし" }, { "花", "はな" }, { "鳥", "とり" },
		},
	},
	{
		name = "エリア4 むずかしい漢字", x = 340, guardSpeed = 34, income = 90,
		color = Color3.fromRGB(210, 160, 255),
		kanji = {
			{ "龍", "りゅう" }, { "虎", "とら" }, { "雷", "かみなり" },
			{ "嵐", "あらし" }, { "桜", "さくら" }, { "夢", "ゆめ" },
		},
	},
	{
		name = "エリア5 漢字の最果て", x = 440, guardSpeed = 42, income = 250,
		color = Color3.fromRGB(255, 205, 60),
		kanji = {
			{ "鬱", "うつ" }, { "龜", "かめ" }, { "鑰", "かぎ" },
			{ "驫", "ひょう" }, { "鱗", "うろこ" }, { "灩", "えん" },
		},
	},
}

-- ===== 部品を作るお手伝い =====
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

local function makeLabel(parent, text, offsetY, textSize)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.new(0, 240, 0, 70)
	gui.StudsOffset = Vector3.new(0, offsetY, 0)
	gui.AlwaysOnTop = true
	gui.Parent = parent
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.SourceSansBold
	label.TextSize = textSize or 22
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.TextStrokeTransparency = 0.3
	label.Text = text
	label.Parent = gui
	return label
end

local world = Instance.new("Folder")
world.Name = "MojiGame"
world.Parent = workspace

-- 地面（安全地帯から最果てまで一本道）
makePart("Ground", Vector3.new(640, 1, 140), Vector3.new(230, -0.5, 0),
	Color3.fromRGB(110, 190, 110), world)
-- 安全地帯の床（色を変える）
makePart("SafeFloor", Vector3.new(90, 1.2, 140), Vector3.new(-35, -0.4, 0),
	Color3.fromRGB(255, 240, 200), world)
-- 安全地帯の境目の線
local safeLine = makePart("SafeLine", Vector3.new(1, 0.3, 140),
	Vector3.new(SAFE_X, 0.2, 0), Color3.fromRGB(255, 80, 80), world)
safeLine.CanCollide = false
makeLabel(safeLine, "ここから安全地帯", 6, 26)

-- ===== 基地（4つ、安全地帯の中） =====
local BASE_COLORS = {
	Color3.fromRGB(255, 150, 150), Color3.fromRGB(150, 200, 255),
	Color3.fromRGB(255, 230, 150), Color3.fromRGB(180, 255, 180),
}
local bases = {}
local playerBase = {}
local carrying = {} -- [player] = { zone, kanji }

for i = 1, 4 do
	local center = Vector3.new(-45, 0, -52 + (i - 1) * 35)
	local model = Instance.new("Model")
	model.Name = "Base" .. i
	model.Parent = world
	makePart("Floor", Vector3.new(34, 1, 32), center + Vector3.new(0, 0.5, 0),
		BASE_COLORS[i], model)

	local slots = {}
	for row = 0, 1 do
		for col = 0, 3 do
			local pad = makePart("Slot", Vector3.new(7, 0.5, 7),
				center + Vector3.new(-12 + col * 8, 1.25, -7 + row * 14),
				Color3.fromRGB(255, 255, 255), model)
			table.insert(slots, { pad = pad, pet = nil })
		end
	end
	bases[i] = { owner = nil, center = center, slots = slots }
end

-- ===== ランニングマシン（安全地帯に4台） =====
local treadmills = {}
for i = 1, 4 do
	local pad = makePart("Treadmill", Vector3.new(8, 1, 12),
		Vector3.new(-8, 0.5, -52 + (i - 1) * 35),
		Color3.fromRGB(70, 70, 90), world)
	makeLabel(pad, "🏃 ランニングマシン\n乗ると速くなる", 5, 20)
	table.insert(treadmills, pad)
end

-- ===== 巣と守り手 =====
local nests = {}

local function makeGuard(zone, position)
	local model = Instance.new("Model")
	model.Name = "守り手"
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Shape = Enum.PartType.Ball
	body.Size = Vector3.new(7, 7, 7)
	body.Color = Color3.fromRGB(90, 60, 140)
	body.Anchored = true
	body.CanCollide = false
	body.Position = position
	body.Parent = model
	for _, x in ipairs({-1.4, 1.4}) do
		local eye = Instance.new("Part")
		eye.Shape = Enum.PartType.Ball
		eye.Size = Vector3.new(1.1, 1.1, 1.1)
		eye.Color = Color3.fromRGB(255, 60, 60)
		eye.Anchored = true
		eye.CanCollide = false
		eye.Position = position + Vector3.new(x, 1, -3.2)
		eye.Parent = model
	end
	model.PrimaryPart = body
	model.Parent = world
	makeLabel(body, "👹 守り手（速さ " .. zone.guardSpeed .. "）", 5.5, 22)
	return model
end

local function spawnNestEgg(nest)
	local zone = nest.zone
	local kanji = zone.kanji[math.random(1, #zone.kanji)]
	nest.kanji = kanji
	local egg = Instance.new("Part")
	egg.Name = "Egg"
	egg.Shape = Enum.PartType.Ball
	egg.Size = Vector3.new(3.5, 4.5, 3.5)
	egg.Color = zone.color
	egg.Anchored = true
	egg.CanCollide = false
	egg.Position = nest.position + Vector3.new(0, 2.5, 0)
	egg.Parent = world
	makeLabel(egg, "？のたまご\n💰" .. zone.income .. "/秒", 3.5, 20)
	nest.eggPart = egg

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "卵を盗む！"
	prompt.ObjectText = zone.name
	prompt.HoldDuration = 0
	prompt.Parent = egg
	prompt.Triggered:Connect(function(player)
		stealEgg(nest, player)
	end)
end

for zoneIndex, zone in ipairs(ZONES) do
	-- エリアの看板
	local sign = makePart("ZoneSign", Vector3.new(2, 14, 2),
		Vector3.new(zone.x - 25, 7, -30), Color3.fromRGB(139, 69, 19), world)
	makeLabel(sign, zone.name .. "\n守り手の速さ " .. zone.guardSpeed, 9, 26)

	for n = 1, 3 do
		local position = Vector3.new(zone.x, 0, -36 + (n - 1) * 36)
		-- 巣（茶色い台）
		local nestPad = Instance.new("Part")
		nestPad.Name = "Nest"
		nestPad.Shape = Enum.PartType.Cylinder
		nestPad.Size = Vector3.new(2, 12, 12)
		nestPad.CFrame = CFrame.new(position + Vector3.new(0, 1, 0))
			* CFrame.Angles(0, 0, math.rad(90))
		nestPad.Color = Color3.fromRGB(160, 110, 60)
		nestPad.Anchored = true
		nestPad.Parent = world

		local guardHome = position + Vector3.new(10, 4, 0)
		local nest = {
			zone = zone, position = position,
			guard = makeGuard(zone, guardHome), guardHome = guardHome,
			target = nil, eggPart = nil, kanji = nil,
		}
		table.insert(nests, nest)
		spawnNestEgg(nest)
	end
end

-- ===== 盗む・運ぶ・逃げる =====
function stealEgg(nest, player)
	if carrying[player] or not nest.eggPart then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end

	local egg = nest.eggPart
	nest.eggPart = nil
	carrying[player] = { zone = nest.zone, kanji = nest.kanji, eggPart = egg }

	-- 卵を頭の上にくっつける
	egg.Anchored = false
	egg.Massless = true
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = egg
	weld.Parent = egg
	egg.CFrame = root.CFrame * CFrame.new(0, 4.5, 0)
	local prompt = egg:FindFirstChildOfClass("ProximityPrompt")
	if prompt then prompt.Enabled = false end

	-- 守り手が追いかけてくる！
	nest.target = player

	-- 卵はしばらくしたら巣に新しいのが出る
	task.delay(EGG_RESPAWN, function()
		if not nest.eggPart then
			spawnNestEgg(nest)
		end
	end)
end

local function endCarry(player, success)
	local carried = carrying[player]
	if not carried then
		return
	end
	carrying[player] = nil
	if carried.eggPart then
		carried.eggPart:Destroy()
	end
	for _, nest in ipairs(nests) do
		if nest.target == player then
			nest.target = nil -- 守り手は巣に帰る
		end
	end
	if success then
		placeKanji(player, carried.zone, carried.kanji)
	end
end

-- 守り手の動き（追いかける／帰る／捕まえる）
task.spawn(function()
	while true do
		local deltaTime = task.wait(0.05)
		for _, nest in ipairs(nests) do
			local guard = nest.guard
			local body = guard.PrimaryPart
			local targetPosition = nest.guardHome
			local speed = nest.zone.guardSpeed

			if nest.target then
				local character = nest.target.Character
				local root = character
					and character:FindFirstChild("HumanoidRootPart")
				if root and carrying[nest.target] then
					targetPosition = root.Position + Vector3.new(0, 1, 0)
					-- 捕まえた！
					if (body.Position - root.Position).Magnitude < 5 then
						local caught = nest.target
						endCarry(caught, false)
						-- 基地に戻される
						local baseIndex = playerBase[caught]
						if baseIndex and root then
							root.CFrame = CFrame.new(
								bases[baseIndex].center + Vector3.new(14, 4, 0))
						end
					end
				else
					nest.target = nil
				end
			end

			local offset = targetPosition - body.Position
			if offset.Magnitude > 0.5 then
				local step = math.min(speed * deltaTime, offset.Magnitude)
				local newPosition = body.Position + offset.Unit * step
				guard:PivotTo(CFrame.lookAt(newPosition,
					newPosition + offset.Unit))
			end
		end

		-- 安全地帯に入ったら逃げ切り成功
		for player, carried in pairs(carrying) do
			local character = player.Character
			local root = character
				and character:FindFirstChild("HumanoidRootPart")
			if root and root.Position.X < SAFE_X then
				endCarry(player, true)
			end
		end
	end
end)

-- ===== 漢字キャラを基地に置く =====
function placeKanji(player, zone, kanji)
	local baseIndex = playerBase[player]
	local base = baseIndex and bases[baseIndex]
	if not base then
		return
	end
	local slot = nil
	for _, s in ipairs(base.slots) do
		if not s.pet then
			slot = s
			break
		end
	end
	if not slot then
		return -- 基地がいっぱい（卵は消えてしまう）
	end

	-- まず卵の姿で置く
	local egg = Instance.new("Part")
	egg.Name = "Egg"
	egg.Shape = Enum.PartType.Ball
	egg.Size = Vector3.new(3.5, 4.5, 3.5)
	egg.Color = zone.color
	egg.Anchored = true
	egg.CanCollide = false
	egg.Position = slot.pad.Position + Vector3.new(0, 2.5, 0)
	egg.Parent = world
	makeLabel(egg, "孵化中…", 3.5, 20)
	slot.pet = { income = 0, eggPart = egg }

	task.delay(HATCH_TIME, function()
		if not slot.pet or slot.pet.eggPart ~= egg then
			return
		end
		egg:Destroy()
		-- 漢字キャラ（大きな文字の板）
		local body = Instance.new("Part")
		body.Name = "Kanji_" .. kanji[1]
		body.Size = Vector3.new(5, 6, 1)
		body.Color = zone.color
		body.Anchored = true
		body.CanCollide = false
		body.Position = slot.pad.Position + Vector3.new(0, 3.5, 0)
		body.Parent = world

		for _, face in ipairs({Enum.NormalId.Front, Enum.NormalId.Back}) do
			local surface = Instance.new("SurfaceGui")
			surface.Face = face
			surface.Parent = body
			local text = Instance.new("TextLabel")
			text.Size = UDim2.new(1, 0, 1, 0)
			text.BackgroundTransparency = 1
			text.Font = Enum.Font.SourceSansBold
			text.TextScaled = true
			text.TextColor3 = Color3.fromRGB(40, 40, 60)
			text.Text = kanji[1]
			text.Parent = surface
		end
		makeLabel(body, kanji[1] .. "（" .. kanji[2] .. "）\n💰"
			.. zone.income .. "/秒", 4.5, 22)
		slot.pet = { income = zone.income, body = body }
	end)
end

-- ===== お金が増える（毎秒） =====
task.spawn(function()
	while true do
		task.wait(1)
		for _, base in ipairs(bases) do
			if base.owner then
				local income = 0
				for _, slot in ipairs(base.slots) do
					if slot.pet then
						income += slot.pet.income
					end
				end
				if income > 0 then
					local money = base.owner:FindFirstChild("leaderstats")
						and base.owner.leaderstats:FindFirstChild("お金")
					if money then
						money.Value += income
					end
				end
			end
		end
	end
end)

-- ===== ランニングマシンで鍛える =====
local trainingPoints = {} -- [player] = 点数

local function applySpeed(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local level = math.floor((trainingPoints[player] or 0) / POINTS_PER_LEVEL)
	humanoid.WalkSpeed = BASE_WALKSPEED + level * SPEED_PER_LEVEL
	local speedValue = player:FindFirstChild("leaderstats")
		and player.leaderstats:FindFirstChild("速さ")
	if speedValue then
		speedValue.Value = humanoid.WalkSpeed
	end
end

task.spawn(function()
	while true do
		task.wait(1)
		for _, player in ipairs(Players:GetPlayers()) do
			local character = player.Character
			local root = character
				and character:FindFirstChild("HumanoidRootPart")
			if root then
				for _, pad in ipairs(treadmills) do
					local offset = root.Position - pad.Position
					if math.abs(offset.X) < 5 and math.abs(offset.Z) < 7
						and offset.Y > 0 and offset.Y < 6 then
						trainingPoints[player] =
							(trainingPoints[player] or 0) + 1
						applySpeed(player)
						break
					end
				end
			end
		end
	end
end)

-- ===== プレイヤーが入る・出る =====
Players.PlayerAdded:Connect(function(player)
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	leaderstats.Parent = player
	local money = Instance.new("IntValue")
	money.Name = "お金"
	money.Value = 0
	money.Parent = leaderstats
	local speed = Instance.new("IntValue")
	speed.Name = "速さ"
	speed.Value = BASE_WALKSPEED
	speed.Parent = leaderstats
	trainingPoints[player] = 0

	for i, base in ipairs(bases) do
		if not base.owner then
			base.owner = player
			playerBase[player] = i
			break
		end
	end

	player.CharacterAdded:Connect(function(character)
		applySpeed(player)
		local humanoid = character:WaitForChild("Humanoid")
		humanoid.Died:Connect(function()
			endCarry(player, false)
		end)
		local baseIndex = playerBase[player]
		if baseIndex then
			local root = character:WaitForChild("HumanoidRootPart")
			root.CFrame = CFrame.lookAt(
				bases[baseIndex].center + Vector3.new(14, 4, 0),
				Vector3.new(100, 4, 0))
		end
	end)
end)

Players.PlayerRemoving:Connect(function(player)
	endCarry(player, false)
	trainingPoints[player] = nil
	local baseIndex = playerBase[player]
	if baseIndex then
		local base = bases[baseIndex]
		for _, slot in ipairs(base.slots) do
			if slot.pet then
				if slot.pet.body then slot.pet.body:Destroy() end
				if slot.pet.eggPart then slot.pet.eggPart:Destroy() end
				slot.pet = nil
			end
		end
		base.owner = nil
		playerBase[player] = nil
	end
end)
