-- 文字を盗め！ v4（サーバー側）
-- 置き場所: ServerScriptService に Script を作って、この中身を貼る
-- フィールドの巣から卵を盗んで、追ってくる守り手から逃げ切ろう。
-- v4の新要素:
--  ・ほしい文字が出やすくなる（お店のおまもり＋出ない期間の救済）
--  ・文字を売る・捨てる、文字同士の合体（ごく低確率の大当たりあり）
--  ・大きさ抽選（大きい文字は収入が多い）と立体っぽい文字
-- v3の要素: 隠し卵、卵の中身は守り手の見た目がヒント、買い物はお店で
-- 説明はなしで、やって覚える。ルールはあるけど隠しておく。

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- ===== 設定 =====
local HATCH_TIME = 5        -- 孵化にかかる時間（秒）
local EGG_RESPAWN = 10      -- 卵が巣に戻るまでの時間（秒）
local SAFE_X = 10           -- ここより左（マイナス側）が安全地帯
local BASE_WALKSPEED = 16   -- 最初の足の速さ
local SPEED_PER_LEVEL = 1   -- トレーニングレベル1つで増える速さ
local POINTS_PER_LEVEL = 10 -- レベルアップに必要なトレーニング点
local MAX_TRAINING_LEVEL = 30 -- トレーニングで上がる速さの上限
local MAX_SPEED = 60        -- 速さ全体の上限
local RIVER_SLOW = 0.55     -- 川の中での速さの倍率

-- 買い物の価格（レベルが上がるごとの値段）
local SHOE_PRICES = { 200, 500, 1200, 3000, 7000, 15000 } -- くつ（+2ずつ）
local EXPAND_PRICES = { 1000, 4000, 15000 }               -- 基地を広げる
local EXPAND_SLOTS = { 8, 12, 16, 24 }                    -- 広さごとのスロット数
local MACHINE_PRICES = { 500, 2000, 8000, 30000 }         -- マシンLvアップ
local MACHINE_MULT = { 1, 2, 3, 5, 8 }                    -- マシンLvごとの効率
local OMAMORI_PRICES = { 300, 800, 2000, 5000, 12000 }    -- おまもり（ほしい文字が出やすく）
local SELL_MULTIPLIER = 30                                -- 売値 = 収入の何倍か
local FUSION_JACKPOT_RATE = 0.008                         -- 合体の大当たり確率（0.8%）

-- 大きさ抽選（孵化・組み合わせ・合体で生まれる文字）
-- 確率: ふつう78% / 大きい16% / 特大5% / 巨大1%
local SIZE_TIERS = {
	{ name = "ふつう", scale = 1, mult = 1 },
	{ name = "大きい", scale = 1.35, mult = 2 },
	{ name = "特大", scale = 1.7, mult = 4 },
	{ name = "巨大", scale = 2.2, mult = 10 },
}
local function rollSizeTier()
	local roll = math.random()
	if roll < 0.01 then
		return 4
	elseif roll < 0.06 then
		return 3
	elseif roll < 0.22 then
		return 2
	end
	return 1
end

-- エリア設定（距離、守り手の速さ、毎秒のお金、色、巣のグループ）
-- 巣ごとに「出る文字のグループ」を分けて、狙って集めやすくしている
local function chars(list, reading)
	-- 文字のリストを {文字, 読み} の形にする（読み省略時は文字そのまま）
	local result = {}
	for _, c in ipairs(list) do
		table.insert(result, { c, (reading and reading[c]) or c })
	end
	return result
end

local ZONES = {
	{
		name = "エリア1", x = 90, guardSpeed = 14, income = 2, guardKind = "cat",
		color = Color3.fromRGB(255, 255, 255),
		nests = {
			{ label = "あ行の巣", z = -80,
				kanji = chars({ "あ", "い", "う", "え", "お" }) },
			{ label = "か行の巣", z = -40,
				kanji = chars({ "か", "き", "く", "け", "こ", "ぎ" }) },
			{ label = "さ行の巣", z = 0,
				kanji = chars({ "さ", "し", "す", "せ", "そ", "じ", "ぜ" }) },
			{ label = "た行の巣", z = 40,
				kanji = chars({ "た", "ち", "つ", "て", "と" }) },
			{ label = "な〜んの巣", z = 80,
				kanji = chars({ "な", "に", "ぬ", "ね", "の", "は", "ひ",
					"ふ", "へ", "ほ", "ま", "み", "む", "め", "も", "や",
					"ゆ", "よ", "ら", "り", "る", "れ", "ろ", "わ", "を", "ん" }) },
		},
	},
	{
		name = "エリア2", x = 230, guardSpeed = 20, income = 10,
		guardKind = "dog",
		color = Color3.fromRGB(180, 255, 180),
		nests = {
			-- 鬼の巣（数字だけ）
			{ label = "oni", z = -80, guardKind = "oni",
				kanji = chars({ "一", "二", "三", "十" },
					{ ["一"] = "いち", ["二"] = "に", ["三"] = "さん",
						["十"] = "じゅう" }) },
			-- 犬の巣（かんたん漢字・部品漢字）
			{ label = "dog1", z = -40,
				kanji = chars({ "人", "山", "川", "木", "火", "水" },
					{ ["人"] = "ひと", ["山"] = "やま", ["川"] = "かわ",
						["木"] = "き", ["火"] = "ひ", ["水"] = "みず" }) },
			{ label = "dog2", z = 0,
				kanji = chars({ "日", "月", "石", "田", "力", "女" },
					{ ["日"] = "ひ", ["月"] = "つき", ["石"] = "いし",
						["田"] = "た", ["力"] = "ちから", ["女"] = "おんな" }) },
			{ label = "dog3", z = 40,
				kanji = chars({ "子", "口", "目", "手", "雨", "風" },
					{ ["子"] = "こ", ["口"] = "くち", ["目"] = "め",
						["手"] = "て", ["雨"] = "あめ", ["風"] = "かぜ" }) },
			{ label = "dog4", z = 80,
				kanji = chars({ "雪", "魚", "犬", "猫" },
					{ ["雪"] = "ゆき", ["魚"] = "さかな",
						["犬"] = "いぬ", ["猫"] = "ねこ" }) },
		},
	},
	{
		name = "エリア3", x = 380, guardSpeed = 27, income = 30, guardKind = "bird",
		color = Color3.fromRGB(150, 220, 255),
		nests = {
			{ label = "森の巣", z = -60,
				kanji = chars({ "森", "花" }, { ["森"] = "もり", ["花"] = "はな" }) },
			{ label = "海と空の巣", z = 0,
				kanji = chars({ "海", "空" }, { ["海"] = "うみ", ["空"] = "そら" }) },
			{ label = "星と鳥の巣", z = 60,
				kanji = chars({ "星", "鳥" }, { ["星"] = "ほし", ["鳥"] = "とり" }) },
		},
	},
	{
		name = "エリア4", x = 550, guardSpeed = 35, income = 90, guardKind = "tiger",
		color = Color3.fromRGB(210, 160, 255),
		nests = {
			{ label = "龍と虎の巣", z = -60,
				kanji = chars({ "龍", "虎" }, { ["龍"] = "りゅう", ["虎"] = "とら" }) },
			{ label = "雷と嵐の巣", z = 0,
				kanji = chars({ "雷", "嵐" },
					{ ["雷"] = "かみなり", ["嵐"] = "あらし" }) },
			{ label = "桜と夢の巣", z = 60,
				kanji = chars({ "桜", "夢" }, { ["桜"] = "さくら", ["夢"] = "ゆめ" }) },
		},
	},
	{
		name = "エリア5", x = 740, guardSpeed = 44, income = 250, guardKind = "dragon",
		color = Color3.fromRGB(255, 205, 60),
		nests = {
			{ label = "最果ての巣", z = -60,
				kanji = chars({ "鬱", "龜" }, { ["鬱"] = "うつ", ["龜"] = "かめ" }) },
			{ label = "最果ての巣", z = 0,
				kanji = chars({ "鑰", "驫" }, { ["鑰"] = "かぎ", ["驫"] = "ひょう" }) },
			{ label = "最果ての巣", z = 60,
				kanji = chars({ "鱗", "灩" }, { ["鱗"] = "うろこ", ["灩"] = "えん" }) },
		},
	},
}

-- ===== 組み合わせ一覧（組み合わせ一覧.md の全件）=====
-- 種類1:漢字合体 種類2:ひらがな読み（順番が大事） 種類3:言葉 種類4:ひみつ
local COMBOS = {}
local function combo(kind, materials, result, reading, income, hint)
	table.insert(COMBOS, {
		id = #COMBOS + 1, kind = kind, recipes = { materials },
		result = result, reading = reading, income = income, hint = hint,
		ordered = (kind == 2),
	})
	return COMBOS[#COMBOS]
end

-- 種類1：漢字合体
combo(1, { "一", "一" }, "二", "に", 25, "一が2つで、つぎのかず")
combo(1, { "一", "二" }, "三", "さん", 35, "一と二を合わせると")
combo(1, { "人", "一" }, "大", "だい", 40, "人の上に一本線")
combo(1, { "大", "一" }, "天", "てん", 70, "大きいものの、さらに上")
combo(1, { "木", "一" }, "本", "ほん", 35, "木の根もとに線")
combo(1, { "人", "木" }, "休", "やすみ", 45, "人が木によりかかると")
combo(1, { "木", "木" }, "林", "はやし", 35, "木が2つ。森より小さい")
local mori = combo(1, { "林", "木" }, "森", "もり", 60, "木が3つ集まると")
table.insert(mori.recipes, { "木", "木", "木" }) -- 木3つでも作れる
combo(1, { "火", "火" }, "炎", "ほのお", 60, "火が2つで燃え上がる")
combo(1, { "日", "月" }, "明", "あかり", 70, "太陽と月が並ぶと、明るい")
combo(1, { "山", "石" }, "岩", "いわ", 55, "山にある大きな石")
combo(1, { "田", "力" }, "男", "おとこ", 50, "田んぼで力を出す人")
combo(1, { "女", "子" }, "好", "すき", 50, "女の人と子ども")
combo(1, { "口", "口", "口" }, "品", "しな", 80, "口が3つ")
combo(1, { "日", "木" }, "東", "ひがし", 90, "木の向こうから日がのぼる方角")
combo(1, { "十", "口" }, "古", "ふるい", 60, "十回も口で伝えられたもの")

-- 種類2：ひらがな読み（順番が大事）
combo(2, { "や", "ま" }, "山", "やま", 25, "「や○」と読む、高いところ")
combo(2, { "か", "わ" }, "川", "かわ", 25, "「か○」と読む、水の流れ")
combo(2, { "ひ", "と" }, "人", "ひと", 25, "「ひ○」と読む、ぼくたち")
combo(2, { "う", "み" }, "海", "うみ", 70, "「う○」と読む、広い水")
combo(2, { "そ", "ら" }, "空", "そら", 70, "「そ○」と読む、上にあるもの")
combo(2, { "ほ", "し" }, "星", "ほし", 80, "「ほ○」と読む、夜に光る")
combo(2, { "は", "な" }, "花", "はな", 70, "「は○」と読む、きれいに咲く")
combo(2, { "と", "り" }, "鳥", "とり", 70, "「と○」と読む、空を飛ぶ")
combo(2, { "か", "ぜ" }, "風", "かぜ", 60, "「か○」と読む、目に見えない")
combo(2, { "あ", "め" }, "雨", "あめ", 55, "「あ○」と読む、空から降る")
combo(2, { "ゆ", "き" }, "雪", "ゆき", 65, "「ゆ○」と読む、白くて冷たい")
combo(2, { "つ", "き" }, "月", "つき", 75, "「つ○」と読む、夜の空")
combo(2, { "に", "じ" }, "虹", "にじ", 110, "「に○」と読む、雨のあとの橋")
combo(2, { "い", "ぬ" }, "犬", "いぬ", 60, "「い○」と読む、ワンワン")
combo(2, { "ね", "こ" }, "猫", "ねこ", 65, "「ね○」と読む、ニャー")
combo(2, { "さ", "か", "な" }, "魚", "さかな", 90, "「さ○○」と読む、水の中")
combo(2, { "さ", "く", "ら" }, "桜", "さくら", 180, "「さ○○」と読む、春の花")
combo(2, { "ゆ", "め" }, "夢", "ゆめ", 170, "「ゆ○」と読む、寝ているとき")
combo(2, { "う", "さ", "ぎ" }, "兎", "うさぎ", 120, "「う○○」と読む、耳が長い")

-- 種類3：言葉づくり
combo(3, { "山", "川" }, "山川", "さんせん", 120, "山と川で、しぜん")
combo(3, { "森", "林" }, "森林", "しんりん", 160, "木がいっぱいの場所")
combo(3, { "花", "鳥" }, "花鳥", "かちょう", 180, "花と鳥の絵")
combo(3, { "星", "空" }, "星空", "ほしぞら", 220, "星の見える空")
combo(3, { "大", "空" }, "大空", "おおぞら", 200, "大きな空")
combo(3, { "天", "空" }, "天空", "てんくう", 260, "天の空、高く")
combo(3, { "明", "星" }, "明星", "みょうじょう", 240, "明るく光る星")
combo(3, { "雷", "雨" }, "雷雨", "らいう", 200, "雷と雨の天気")
combo(3, { "龍", "虎" }, "龍虎", "りゅうこ", 500, "強いもの同士")
combo(3, { "桜", "花" }, "桜花", "おうか", 300, "桜の花")

-- 種類4：ひみつの組み合わせ
combo(4, { "龍", "桜" }, "桜龍", "さくらりゅう", 900, "最果ての龍と、春の花")
combo(4, { "夢", "龍" }, "夢龍", "ゆめりゅう", 850, "夢の中の龍")
combo(4, { "星", "鳥" }, "星鳥", "ほしどり", 600, "流れ星みたいな鳥")
combo(4, { "虎", "雪" }, "雪虎", "ゆきとら", 550, "雪の国の虎")
combo(4, { "海", "龍" }, "海龍", "かいりゅう", 800, "海に住む龍")
combo(4, { "花", "鳥", "風", "月" }, "花鳥風月", "かちょうふうげつ", 1500,
	"花・鳥・風・月、4つそろえた伝説")

local COMBO_COLORS = {
	Color3.fromRGB(170, 240, 170), -- 種類1 緑
	Color3.fromRGB(255, 210, 230), -- 種類2 ピンク
	Color3.fromRGB(170, 210, 255), -- 種類3 青
	Color3.fromRGB(255, 220, 90),  -- 種類4 金
}

-- ===== 通信（クライアント画面とのやりとり）=====
local remotes = Instance.new("Folder")
remotes.Name = "MojiRemotes"
remotes.Parent = ReplicatedStorage
local function makeRemote(className, name)
	local remote = Instance.new(className)
	remote.Name = name
	remote.Parent = remotes
	return remote
end
local getBaseStateRemote = makeRemote("RemoteFunction", "GetBaseState")
local tryCombineRemote = makeRemote("RemoteFunction", "TryCombine")
local sellCharRemote = makeRemote("RemoteFunction", "SellChar")
local fuseCharsRemote = makeRemote("RemoteFunction", "FuseChars")
local getZukanRemote = makeRemote("RemoteFunction", "GetZukan")
local openBenchRemote = makeRemote("RemoteEvent", "OpenBench")
local getShopStateRemote = makeRemote("RemoteFunction", "GetShopState")
local buyItemRemote = makeRemote("RemoteFunction", "BuyItem")
local openShopRemote = makeRemote("RemoteEvent", "OpenShop")
local getGateStateRemote = makeRemote("RemoteFunction", "GetGateState")
local openGateRemote = makeRemote("RemoteEvent", "OpenGate")
local announceRemote = makeRemote("RemoteEvent", "Announce")

-- ===== プレイヤーの状態 =====
local playerState = {} -- [player] = { training, shoe, machine, expand, discovered... }
local bases = {}
local playerBase = {}
local carrying = {} -- [player] = { source, kanji, eggPart }
local nests = {}

-- 後で定義する関数の先行宣言
local stealEgg, placeChar

local function announce(player, text)
	announceRemote:FireClient(player, text)
end

local function getMoney(player)
	local leaderstats = player:FindFirstChild("leaderstats")
	return leaderstats and leaderstats:FindFirstChild("お金")
end

local function addMoney(player, amount)
	local money = getMoney(player)
	if money then
		money.Value = money.Value + amount
	end
end

-- 速さ = 基本16 + トレーニングLv + くつLv×2（川の中では遅くなる）
local function applySpeed(player)
	local state = playerState[player]
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not state or not humanoid then
		return
	end
	local trainingLevel = math.min(MAX_TRAINING_LEVEL,
		math.floor(state.training / POINTS_PER_LEVEL))
	local speed = BASE_WALKSPEED + trainingLevel * SPEED_PER_LEVEL
		+ state.shoe * 2
	speed = math.min(MAX_SPEED, speed)
	if state.inRiver then
		speed = speed * RIVER_SLOW
	end
	humanoid.WalkSpeed = speed
	local leaderstats = player:FindFirstChild("leaderstats")
	local speedValue = leaderstats and leaderstats:FindFirstChild("速さ")
	if speedValue then
		speedValue.Value = math.floor(speed)
	end
end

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
	gui.Size = UDim2.new(0, 260, 0, 80)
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

-- ===== フィールド（v2で大きく拡張）=====
-- 地面: x=-80〜840（長さ920）、幅220
makePart("Ground", Vector3.new(920, 1, 220), Vector3.new(380, -0.5, 0),
	Color3.fromRGB(110, 190, 110), world)
-- 安全地帯の床
makePart("SafeFloor", Vector3.new(90, 1.2, 220), Vector3.new(-35, -0.4, 0),
	Color3.fromRGB(255, 240, 200), world)
local safeLine = makePart("SafeLine", Vector3.new(1, 0.3, 220),
	Vector3.new(SAFE_X, 0.2, 0), Color3.fromRGB(255, 80, 80), world)
safeLine.CanCollide = false

-- 川（2本）と橋。川の中は足が遅くなるので、橋を渡るのが近道
local RIVERS = {
	{ x1 = 292, x2 = 318, bridges = { 34, -52 } },
	{ x1 = 632, x2 = 658, bridges = { -24, 58 } },
}
for _, river in ipairs(RIVERS) do
	local width = river.x2 - river.x1
	local centerX = (river.x1 + river.x2) / 2
	local water = makePart("River", Vector3.new(width, 0.4, 220),
		Vector3.new(centerX, 0.1, 0), Color3.fromRGB(70, 150, 240), world)
	water.CanCollide = false
	water.Transparency = 0.25
	-- 両岸の砂地
	for _, side in ipairs({ -1, 1 }) do
		local bank = makePart("Bank", Vector3.new(4, 0.3, 220),
			Vector3.new(centerX + side * (width / 2 + 2), 0.05, 0),
			Color3.fromRGB(240, 220, 160), world)
		bank.CanCollide = false
	end
	for _, bridgeZ in ipairs(river.bridges) do
		-- 橋（板と手すり）
		makePart("Bridge", Vector3.new(width + 8, 0.8, 12),
			Vector3.new(centerX, 0.7, bridgeZ),
			Color3.fromRGB(170, 120, 70), world)
		for _, side in ipairs({ -1, 1 }) do
			makePart("BridgeRail", Vector3.new(width + 8, 1.6, 0.6),
				Vector3.new(centerX, 1.8, bridgeZ + side * 5.7),
				Color3.fromRGB(130, 85, 45), world)
		end
		local sign = makePart("BridgeSign", Vector3.new(1, 7, 1),
			Vector3.new(river.x1 - 6, 3.5, bridgeZ + 9),
			Color3.fromRGB(139, 69, 19), world)
	end
end

local function isInRiver(position)
	for _, river in ipairs(RIVERS) do
		if position.X > river.x1 and position.X < river.x2 then
			for _, bridgeZ in ipairs(river.bridges) do
				if math.abs(position.Z - bridgeZ) < 6
					and position.Y > 1.2 then
					return false -- 橋の上
				end
			end
			return true
		end
	end
	return false
end

-- 木・岩・花などの景色と障害物（巣や川の近くは避ける）
local HIDDEN_CENTERS = {
	{ x = 345, z = -88 }, { x = 475, z = 88 },
	{ x = 605, z = -86 }, { x = 715, z = 92 },
}
local function nearNest(x, z, distance)
	for _, spot in ipairs(HIDDEN_CENTERS) do
		local dx = x - spot.x
		local dz = z - spot.z
		if dx * dx + dz * dz < (distance + 12) ^ 2 then
			return true
		end
	end
	for _, zone in ipairs(ZONES) do
		for _, nestDef in ipairs(zone.nests) do
			local dx = x - zone.x
			local dz = z - nestDef.z
			if dx * dx + dz * dz < distance * distance then
				return true
			end
		end
	end
	return false
end

local function nearRiver(x)
	for _, river in ipairs(RIVERS) do
		if x > river.x1 - 14 and x < river.x2 + 14 then
			return true
		end
	end
	return false
end

local rng = Random.new(20261224)
local function scatter(count, makeOne)
	local placed = 0
	local attempts = 0
	while placed < count and attempts < count * 30 do
		attempts = attempts + 1
		local x = rng:NextNumber(30, 820)
		local z = rng:NextNumber(-100, 100)
		if not nearNest(x, z, 17) and not nearRiver(x) then
			makeOne(x, z)
			placed = placed + 1
		end
	end
end

scatter(90, function(x, z) -- 木（幹はぶつかる、葉はぶつからない）
	local trunkHeight = rng:NextNumber(5, 8)
	makePart("TreeTrunk", Vector3.new(1.6, trunkHeight, 1.6),
		Vector3.new(x, trunkHeight / 2, z), Color3.fromRGB(120, 80, 45), world)
	local leaves = Instance.new("Part")
	leaves.Name = "TreeLeaves"
	leaves.Shape = Enum.PartType.Ball
	local size = rng:NextNumber(6, 10)
	leaves.Size = Vector3.new(size, size, size)
	leaves.Position = Vector3.new(x, trunkHeight + size / 3, z)
	leaves.Color = Color3.fromRGB(50, rng:NextInteger(130, 180), 60)
	leaves.Anchored = true
	leaves.CanCollide = false
	leaves.Parent = world
end)

scatter(40, function(x, z) -- 岩（ぶつかる。隠れる・回り込む駆け引き用）
	local rock = Instance.new("Part")
	rock.Name = "Rock"
	rock.Shape = Enum.PartType.Ball
	local size = rng:NextNumber(4, 8)
	rock.Size = Vector3.new(size, size * 0.8, size)
	rock.Position = Vector3.new(x, size * 0.3, z)
	rock.Color = Color3.fromRGB(140, 140, 150)
	rock.Anchored = true
	rock.Parent = world
end)

scatter(120, function(x, z) -- 花（飾り）
	local flower = Instance.new("Part")
	flower.Name = "Flower"
	flower.Shape = Enum.PartType.Ball
	flower.Size = Vector3.new(0.9, 0.9, 0.9)
	flower.Position = Vector3.new(x, 0.6, z)
	flower.Color = Color3.fromHSV(rng:NextNumber(), 0.7, 1)
	flower.Anchored = true
	flower.CanCollide = false
	flower.Parent = world
end)

-- 遠くの山と雲（飾り）
for i = 1, 14 do
	local mountain = Instance.new("Part")
	mountain.Name = "Mountain"
	mountain.Shape = Enum.PartType.Ball
	local size = rng:NextNumber(50, 90)
	mountain.Size = Vector3.new(size, size * 0.7, size)
	mountain.Position = Vector3.new(-60 + i * 65, 0,
		(i % 2 == 0) and 150 or -150)
	mountain.Color = Color3.fromRGB(120, 150, 170)
	mountain.Anchored = true
	mountain.CanCollide = false
	mountain.Parent = world
end
for i = 1, 16 do
	local cloud = Instance.new("Part")
	cloud.Name = "Cloud"
	cloud.Shape = Enum.PartType.Ball
	cloud.Size = Vector3.new(rng:NextNumber(18, 30), 6, 12)
	cloud.Position = Vector3.new(rng:NextNumber(-60, 840), 55,
		rng:NextNumber(-120, 120))
	cloud.Color = Color3.fromRGB(255, 255, 255)
	cloud.Transparency = 0.35
	cloud.Anchored = true
	cloud.CanCollide = false
	cloud.Parent = world
end

-- 距離の看板（安全地帯まであと何メートルか）
for x = 100, 800, 100 do
	local sign = makePart("DistanceSign", Vector3.new(1, 8, 1),
		Vector3.new(x, 4, 102), Color3.fromRGB(139, 69, 19), world)
end

-- ===== 基地（4つ、安全地帯の中）=====
local BASE_COLORS = {
	Color3.fromRGB(255, 150, 150), Color3.fromRGB(150, 200, 255),
	Color3.fromRGB(255, 230, 150), Color3.fromRGB(180, 255, 180),
}
-- スロットの並び順（広げると外側の列が増える）: {行, 列} 行0〜5・列0〜3
local SLOT_ORDER = {}
for _, row in ipairs({ 2, 3, 1, 4, 0, 5 }) do
	for col = 0, 3 do
		table.insert(SLOT_ORDER, { row = row, col = col })
	end
end
-- 広さごとの床（深さ, 中心のずれ）
local EXPAND_FLOOR = {
	{ depth = 20, zOffset = 0 },
	{ depth = 26, zOffset = -3.25 },
	{ depth = 32, zOffset = 0 },
	{ depth = 44, zOffset = 0 },
}

local function slotPosition(base, index)
	local cell = SLOT_ORDER[index]
	return base.center + Vector3.new(-2 - 10.5 + cell.col * 7, 1.25,
		-16.25 + cell.row * 6.5)
end

local function activateSlots(base, count)
	for index = 1, 24 do
		local slot = base.slots[index]
		if index <= count and not slot.pad then
			slot.pad = makePart("Slot", Vector3.new(6, 0.5, 6),
				slotPosition(base, index), Color3.fromRGB(255, 255, 255),
				base.model)
			slot.active = true
		elseif index > count and slot.pad then
			slot.pad:Destroy()
			slot.pad = nil
			slot.active = false
		end
	end
end

local function applyExpansionVisual(base, expandLevel)
	local floorDef = EXPAND_FLOOR[expandLevel + 1]
	base.floor.Size = Vector3.new(36, 1, floorDef.depth)
	base.floor.Position = base.center
		+ Vector3.new(0, 0.5, floorDef.zOffset)
	activateSlots(base, EXPAND_SLOTS[expandLevel + 1])
end

-- お店で買えるもの
local SHOP_DEFS = {
	{ kind = "shoe", icon = "👟", name = "くつアップグレード",
		desc = "足が速くなる" },
	{ kind = "expand", icon = "🏠", name = "基地を広げる",
		desc = "置ける文字が増える" },
	{ kind = "machine", icon = "🏃", name = "マシンLvアップ",
		desc = "鍛える効率アップ" },
	{ kind = "omamori", icon = "🧧", name = "おまもり",
		desc = "ほしい文字が出やすくなる" },
}

local function shopPrice(kind, state)
	if kind == "shoe" then
		local level = state and state.shoe or 0
		if SHOE_PRICES[level + 1] then
			return SHOE_PRICES[level + 1]
		end
		return SHOE_PRICES[#SHOE_PRICES]
			* 2 ^ (level + 1 - #SHOE_PRICES)
	elseif kind == "expand" then
		local level = state and state.expand or 0
		return EXPAND_PRICES[level + 1]
	elseif kind == "omamori" then
		local level = state and state.omamori or 0
		return OMAMORI_PRICES[level + 1]
	else
		local level = state and state.machine or 1
		return MACHINE_PRICES[level]
	end
end

local function updateMachineLabels(base)
	local state = base.owner and playerState[base.owner]
	local machineLevel = state and state.machine or 1
	base.treadmill.monitorText.Text = "マシン Lv" .. machineLevel
		.. "\n効率 " .. MACHINE_MULT[machineLevel] .. "倍"
end

for i = 1, 4 do
	local center = Vector3.new(-48, 0, -72 + (i - 1) * 48)
	local model = Instance.new("Model")
	model.Name = "Base" .. i
	model.Parent = world
	local floor = makePart("Floor", Vector3.new(36, 1, 20),
		center + Vector3.new(0, 0.5, 0), BASE_COLORS[i], model)

	local base = {
		index = i, owner = nil, center = center, model = model,
		floor = floor, slots = {},
	}
	for index = 1, 24 do
		base.slots[index] = { index = index, pad = nil, active = false,
			pet = nil }
	end
	bases[i] = base
	applyExpansionVisual(base, 0)

	-- 組み合わせ台（基地の東側）
	local benchTop = makePart("CombineBench", Vector3.new(5, 0.6, 6),
		center + Vector3.new(15, 2.2, 0), Color3.fromRGB(150, 100, 200),
		model)
	for _, offset in ipairs({ Vector3.new(13, 1, -2.4),
		Vector3.new(13, 1, 2.4), Vector3.new(17, 1, -2.4),
		Vector3.new(17, 1, 2.4) }) do
		makePart("BenchLeg", Vector3.new(0.7, 2, 0.7), center + offset,
			Color3.fromRGB(100, 65, 140), model)
	end
	local orb = Instance.new("Part")
	orb.Name = "BenchOrb"
	orb.Shape = Enum.PartType.Ball
	orb.Size = Vector3.new(1.8, 1.8, 1.8)
	orb.Position = center + Vector3.new(15, 4.2, 0)
	orb.Color = Color3.fromRGB(200, 140, 255)
	orb.Material = Enum.Material.Neon
	orb.Anchored = true
	orb.CanCollide = false
	orb.Parent = model
	local benchPrompt = Instance.new("ProximityPrompt")
	benchPrompt.ActionText = "組み合わせる"
	benchPrompt.ObjectText = "組み合わせ台"
	benchPrompt.HoldDuration = 0
	benchPrompt.MaxActivationDistance = 12
	benchPrompt.Parent = benchTop
	benchPrompt.Triggered:Connect(function(player)
		if playerBase[player] == i then
			openBenchRemote:FireClient(player)
		else
			announce(player, "ここは他の人の基地だよ。自分の組み合わせ台を使おう")
		end
	end)
	base.bench = benchTop

	-- ランニングマシン（ベルト・手すり・モニターつき）
	local treadmillModel = Instance.new("Model")
	treadmillModel.Name = "Treadmill" .. i
	treadmillModel.Parent = world
	local beltCenter = Vector3.new(-7, 0, center.Z)
	makePart("Frame", Vector3.new(13.5, 0.8, 7),
		beltCenter + Vector3.new(0, 0.4, 0), Color3.fromRGB(50, 50, 65),
		treadmillModel)
	local belt = makePart("Belt", Vector3.new(12, 0.5, 5),
		beltCenter + Vector3.new(0, 0.95, 0), Color3.fromRGB(25, 25, 30),
		treadmillModel)
	-- ベルトの白ライン（流れるアニメーション用）
	local stripes = {}
	for s = 1, 6 do
		local stripe = makePart("BeltStripe", Vector3.new(0.6, 0.12, 4.6),
			Vector3.new(-12.5 + s * 2, 1.26, center.Z),
			Color3.fromRGB(240, 240, 240), treadmillModel)
		stripe.CanCollide = false
		table.insert(stripes, stripe)
	end
	-- 手すり（左右のバーと前の柱）
	for _, side in ipairs({ -1, 1 }) do
		makePart("Handrail", Vector3.new(10, 0.4, 0.4),
			Vector3.new(-6, 3.8, center.Z + side * 3.1),
			Color3.fromRGB(90, 90, 110), treadmillModel)
		makePart("Post", Vector3.new(0.5, 3.4, 0.5),
			Vector3.new(-1.2, 2.2, center.Z + side * 3.1),
			Color3.fromRGB(90, 90, 110), treadmillModel)
	end
	-- モニター（東側、走る人の正面）
	local console = makePart("Console", Vector3.new(1.4, 2.6, 6.4),
		Vector3.new(0.2, 3.6, center.Z), Color3.fromRGB(60, 60, 80),
		treadmillModel)
	local screen = makePart("Screen", Vector3.new(0.3, 2, 5.2),
		Vector3.new(-0.6, 3.8, center.Z), Color3.fromRGB(40, 200, 220),
		treadmillModel)
	screen.Material = Enum.Material.Neon
	local surface = Instance.new("SurfaceGui")
	surface.Face = Enum.NormalId.Left -- 西向き（走る人から見える）
	surface.Parent = screen
	local monitorText = Instance.new("TextLabel")
	monitorText.Size = UDim2.new(1, 0, 1, 0)
	monitorText.BackgroundTransparency = 1
	monitorText.Font = Enum.Font.SourceSansBold
	monitorText.TextScaled = true
	monitorText.TextColor3 = Color3.fromRGB(10, 40, 60)
	monitorText.Text = "マシン Lv1"
	monitorText.Parent = surface
	-- モーターのカバー
	makePart("MotorCover", Vector3.new(2.4, 1.4, 6.4),
		Vector3.new(-0.4, 0.9, center.Z), Color3.fromRGB(200, 80, 80),
		treadmillModel)

	base.treadmill = {
		model = treadmillModel, belt = belt, stripes = stripes,
		centerZ = center.Z,
		monitorText = monitorText, runner = nil,
	}
	updateMachineLabels(base)
end

-- ===== 巣と守り手 =====
-- 守り手の種類と中身のカテゴリは一貫して紐づいている（説明はしない）
-- 猫=ひらがな / 鬼=数字 / 犬=かんたん漢字 / 鳥=ふつうの漢字
-- 虎=むずかしい漢字 / 龍=難読漢字
local GUARD_SPECS = {
	cat = { size = 5.5, color = Color3.fromRGB(245, 170, 90) },
	dog = { size = 6, color = Color3.fromRGB(170, 120, 75) },
	oni = { size = 7.5, color = Color3.fromRGB(200, 70, 70) },
	bird = { size = 6.5, color = Color3.fromRGB(90, 160, 235) },
	tiger = { size = 7.5, color = Color3.fromRGB(245, 140, 40) },
	dragon = { size = 9, color = Color3.fromRGB(60, 170, 110) },
}

local function guardPart(model, home, className, shape, size, offset, color, angles)
	local part = Instance.new(className)
	part.Name = "GuardPart"
	if shape then
		part.Shape = shape
	end
	part.Size = size
	part.Color = color
	part.Anchored = true
	part.CanCollide = false
	part.CFrame = CFrame.new(home + offset) * (angles or CFrame.new())
	part.Parent = model
	return part
end

local function makeGuard(kind, position)
	local spec = GUARD_SPECS[kind] or GUARD_SPECS.dog
	local size = spec.size
	local u = size / 7 -- 大きさの単位
	local model = Instance.new("Model")
	model.Name = "守り手"
	local body = guardPart(model, position, "Part", Enum.PartType.Ball,
		Vector3.new(size, size, size), Vector3.new(0, 0, 0), spec.color)
	body.Name = "Body"
	model.PrimaryPart = body
	-- 目（正面は -Z 側）
	for _, side in ipairs({ -1, 1 }) do
		guardPart(model, position, "Part", Enum.PartType.Ball,
			Vector3.new(1.1 * u, 1.1 * u, 1.1 * u),
			Vector3.new(side * 1.4 * u, 1 * u, -3.2 * u),
			Color3.fromRGB(30, 20, 40))
	end
	local dark = Color3.fromRGB(60, 45, 35)
	if kind == "cat" then
		for _, side in ipairs({ -1, 1 }) do -- 三角の耳
			guardPart(model, position, "WedgePart", nil,
				Vector3.new(1.6 * u, 2 * u, 0.7 * u),
				Vector3.new(side * 1.8 * u, 3.6 * u, 0),
				spec.color, CFrame.Angles(0, math.rad(90), 0))
			for w = -1, 1 do -- ひげ
				guardPart(model, position, "Part", Enum.PartType.Cylinder,
					Vector3.new(2.6 * u, 0.12 * u, 0.12 * u),
					Vector3.new(side * 3 * u, -0.6 * u + w * 0.35 * u, -3 * u),
					Color3.fromRGB(255, 255, 255),
					CFrame.Angles(0, 0, math.rad(90 + side * w * 8)))
			end
		end
		guardPart(model, position, "Part", Enum.PartType.Ball, -- 鼻
			Vector3.new(0.8 * u, 0.6 * u, 0.6 * u),
			Vector3.new(0, -0.5 * u, -3.5 * u), Color3.fromRGB(245, 130, 160))
		for i = 1, 3 do -- しっぽ（後ろで上向きに曲がる）
			guardPart(model, position, "Part", Enum.PartType.Ball,
				Vector3.new(1 * u, 1 * u, 1 * u),
				Vector3.new(0, (-1 + i * 1.2) * u, (3.4 + i * 0.5) * u),
				spec.color)
		end
	elseif kind == "dog" then
		guardPart(model, position, "Part", nil, -- 鼻先
			Vector3.new(2.6 * u, 1.8 * u, 2 * u),
			Vector3.new(0, -1 * u, -3.6 * u), Color3.fromRGB(215, 180, 140))
		guardPart(model, position, "Part", Enum.PartType.Ball, -- 鼻
			Vector3.new(1 * u, 0.8 * u, 0.8 * u),
			Vector3.new(0, -0.6 * u, -4.6 * u), Color3.fromRGB(40, 30, 30))
		for _, side in ipairs({ -1, 1 }) do -- たれ耳
			guardPart(model, position, "Part", nil,
				Vector3.new(1.2 * u, 3.4 * u, 2 * u),
				Vector3.new(side * 3.2 * u, 1.2 * u, 0), dark,
				CFrame.Angles(0, 0, math.rad(side * 12)))
		end
		guardPart(model, position, "Part", nil, -- しっぽ
			Vector3.new(0.8 * u, 3 * u, 0.8 * u),
			Vector3.new(0, 1.6 * u, 3.8 * u), spec.color,
			CFrame.Angles(math.rad(35), 0, 0))
	elseif kind == "oni" then
		for _, side in ipairs({ -1, 1 }) do -- 角
			guardPart(model, position, "WedgePart", nil,
				Vector3.new(1.2 * u, 3 * u, 1.2 * u),
				Vector3.new(side * 2 * u, 4 * u, 0),
				Color3.fromRGB(250, 240, 210),
				CFrame.Angles(0, 0, math.rad(-side * 18)))
			guardPart(model, position, "WedgePart", nil, -- 牙
				Vector3.new(0.7 * u, 1.4 * u, 0.5 * u),
				Vector3.new(side * 1.2 * u, -2.2 * u, -3.3 * u),
				Color3.fromRGB(255, 255, 255),
				CFrame.Angles(math.rad(180), 0, 0))
			guardPart(model, position, "Part", nil, -- つり眉
				Vector3.new(1.8 * u, 0.4 * u, 0.4 * u),
				Vector3.new(side * 1.5 * u, 2.1 * u, -3.3 * u), dark,
				CFrame.Angles(0, 0, math.rad(side * 30)))
		end
		guardPart(model, position, "Part", nil, -- 口
			Vector3.new(3 * u, 0.7 * u, 0.5 * u),
			Vector3.new(0, -1.8 * u, -3.4 * u), Color3.fromRGB(90, 30, 30))
	elseif kind == "bird" then
		guardPart(model, position, "WedgePart", nil, -- くちばし
			Vector3.new(1.8 * u, 1.4 * u, 2.6 * u),
			Vector3.new(0, -0.4 * u, -4.2 * u),
			Color3.fromRGB(250, 180, 50), CFrame.Angles(0, math.rad(180), 0))
		for _, side in ipairs({ -1, 1 }) do -- 翼
			guardPart(model, position, "Part", nil,
				Vector3.new(4.5 * u, 0.5 * u, 3 * u),
				Vector3.new(side * 4.6 * u, 0.6 * u, 0.4 * u),
				Color3.fromRGB(60, 120, 200),
				CFrame.Angles(0, 0, math.rad(-side * 22)))
		end
		for i = -1, 1 do -- 頭の羽根
			guardPart(model, position, "WedgePart", nil,
				Vector3.new(0.7 * u, 2.4 * u, 0.4 * u),
				Vector3.new(i * 0.8 * u, 3.9 * u, 0.3 * u),
				Color3.fromRGB(250, 210, 80),
				CFrame.Angles(math.rad(-18), 0, math.rad(i * 16)))
		end
		guardPart(model, position, "Part", nil, -- 尾羽
			Vector3.new(2.6 * u, 0.4 * u, 3.4 * u),
			Vector3.new(0, -0.6 * u, 4.4 * u), Color3.fromRGB(60, 120, 200),
			CFrame.Angles(math.rad(18), 0, 0))
	elseif kind == "tiger" then
		for _, side in ipairs({ -1, 1 }) do -- 丸い耳
			guardPart(model, position, "Part", Enum.PartType.Ball,
				Vector3.new(1.7 * u, 1.7 * u, 0.8 * u),
				Vector3.new(side * 2.2 * u, 3.3 * u, 0), spec.color)
		end
		for i = -2, 2 do -- 縞模様
			guardPart(model, position, "Part", nil,
				Vector3.new(size * 0.92, 0.55 * u, 0.8 * u),
				Vector3.new(0, (2.6 - math.abs(i) * 0.55) * u, i * 1.5 * u),
				Color3.fromRGB(40, 35, 35))
		end
		guardPart(model, position, "Part", Enum.PartType.Ball, -- 鼻先
			Vector3.new(3 * u, 2 * u, 1.6 * u),
			Vector3.new(0, -1.4 * u, -3.3 * u),
			Color3.fromRGB(255, 245, 230))
		for i = 1, 4 do -- 縞のしっぽ
			guardPart(model, position, "Part", Enum.PartType.Ball,
				Vector3.new(1 * u, 1 * u, 1 * u),
				Vector3.new(0, (-0.5 + i) * u, (3.6 + i * 0.4) * u),
				i % 2 == 0 and Color3.fromRGB(40, 35, 35) or spec.color)
		end
	elseif kind == "dragon" then
		guardPart(model, position, "Part", nil, -- 鼻先
			Vector3.new(3.4 * u, 2.2 * u, 2.6 * u),
			Vector3.new(0, -0.8 * u, -3.9 * u),
			Color3.fromRGB(90, 200, 140))
		for _, side in ipairs({ -1, 1 }) do
			guardPart(model, position, "WedgePart", nil, -- 角
				Vector3.new(1 * u, 3.4 * u, 1 * u),
				Vector3.new(side * 2.1 * u, 4.1 * u, 0.6 * u),
				Color3.fromRGB(250, 210, 90),
				CFrame.Angles(math.rad(24), 0, math.rad(-side * 20)))
			guardPart(model, position, "Part", Enum.PartType.Cylinder, -- ひげ
				Vector3.new(4.4 * u, 0.16 * u, 0.16 * u),
				Vector3.new(side * 3.6 * u, -0.8 * u, -4.6 * u),
				Color3.fromRGB(255, 255, 255),
				CFrame.Angles(0, math.rad(side * 24), math.rad(90)))
			guardPart(model, position, "WedgePart", nil, -- 翼
				Vector3.new(6 * u, 3.6 * u, 0.5 * u),
				Vector3.new(side * 5.4 * u, 1.8 * u, 1.4 * u),
				Color3.fromRGB(240, 170, 80),
				CFrame.Angles(0, math.rad(side * 18), math.rad(-side * 28)))
		end
		for i = 0, 3 do -- 背びれ
			guardPart(model, position, "WedgePart", nil,
				Vector3.new(0.6 * u, 2 * u, 1.6 * u),
				Vector3.new(0, (3.6 - i * 0.5) * u, (-0.6 + i * 1.5) * u),
				Color3.fromRGB(240, 90, 90), CFrame.Angles(math.rad(-16), 0, 0))
		end
	end
	model.Parent = world
	return model
end

local function spawnNestEgg(nest)
	local def = nest.def
	nest.kanji = nil -- 中身は盗んだ人の「ほしい文字」で重み付けして決める
	-- 卵の色と大きさでレア度だけ何となく分かる。中身は表示しない
	local scale = def.eggScale or 1
	if def.income >= 250 then
		scale = math.max(scale, 1.35)
	elseif def.income >= 90 then
		scale = math.max(scale, 1.2)
	elseif def.income >= 30 then
		scale = math.max(scale, 1.1)
	end
	nest.eggScale = scale
	local egg = Instance.new("Part")
	egg.Name = "Egg"
	egg.Shape = Enum.PartType.Ball
	egg.Size = Vector3.new(3.5 * scale, 4.5 * scale, 3.5 * scale)
	egg.Color = def.color
	egg.Anchored = true
	egg.CanCollide = false
	egg.Position = def.position + Vector3.new(0, 2.5 * scale, 0)
	egg.Parent = world
	if def.hidden then -- 隠し卵はかすかに光る（手がかり）
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 240, 180)
		light.Range = 13
		light.Brightness = 1.1
		light.Parent = egg
	end
	nest.eggPart = egg

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "盗む！"
	prompt.ObjectText = "たまご"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 9
	prompt.Parent = egg
	prompt.Triggered:Connect(function(player)
		stealEgg(nest, player)
	end)
end

local function addNest(def)
	if def.nestPad ~= false then
		local nestPad = Instance.new("Part")
		nestPad.Name = "Nest"
		nestPad.Shape = Enum.PartType.Cylinder
		local padSize = def.nestPadSize or 12
		nestPad.Size = Vector3.new(2, padSize, padSize)
		nestPad.CFrame = CFrame.new(def.position + Vector3.new(0, 1, 0))
			* CFrame.Angles(0, 0, math.rad(90))
		nestPad.Color = Color3.fromRGB(160, 110, 60)
		nestPad.Anchored = true
		nestPad.Parent = world
	end
	local nest = {
		def = def,
		source = { income = def.income, color = def.color },
		guardKind = def.guardKind,
		guardSpeed = def.guardSpeed,
		guard = makeGuard(def.guardKind, def.guardHome),
		guardHome = def.guardHome,
		target = nil, eggPart = nil, kanji = nil,
	}
	table.insert(nests, nest)
	spawnNestEgg(nest)
	return nest
end

-- 羽根の手がかり（小さな白い羽根を落としておく）
local function featherTrail(points)
	for _, point in ipairs(points) do
		local feather = makePart("Feather", Vector3.new(1.6, 0.12, 0.6),
			point, Color3.fromRGB(255, 252, 240), world)
		feather.CanCollide = false
		feather.CFrame = CFrame.new(point)
			* CFrame.Angles(0, math.rad(math.random(0, 180)), 0)
	end
end

for zoneIndex, zone in ipairs(ZONES) do
	-- エリアの看板（場所だけ。中身は書かない）
	local sign = makePart("ZoneSign", Vector3.new(2, 16, 2),
		Vector3.new(zone.x - 32, 8, -96), Color3.fromRGB(139, 69, 19), world)

	for _, nestDef in ipairs(zone.nests) do
		local position = Vector3.new(zone.x, 0, nestDef.z)
		addNest({
			position = position,
			guardHome = position + Vector3.new(12, 4, 0),
			guardKind = nestDef.guardKind or zone.guardKind,
			guardSpeed = zone.guardSpeed,
			income = zone.income, color = zone.color,
			kanji = nestDef.kanji,
		})
	end
end

-- ===== 隠し卵（4か所）=====
-- 木の上: はしご（トラス）を登る。降りれば一気に逃げられる
do
	local base = Vector3.new(345, 0, -88)
	local trunk = Instance.new("Part")
	trunk.Name = "BigTreeTrunk"
	trunk.Shape = Enum.PartType.Cylinder
	trunk.Size = Vector3.new(19, 5.5, 5.5)
	trunk.CFrame = CFrame.new(base + Vector3.new(0, 9.5, 0))
		* CFrame.Angles(0, 0, math.rad(90))
	trunk.Color = Color3.fromRGB(105, 70, 40)
	trunk.Anchored = true
	trunk.Parent = world
	local platform = Instance.new("Part")
	platform.Name = "TreePlatform"
	platform.Shape = Enum.PartType.Cylinder
	platform.Size = Vector3.new(2, 21, 21)
	platform.CFrame = CFrame.new(base + Vector3.new(0, 17, 0))
		* CFrame.Angles(0, 0, math.rad(90))
	platform.Color = Color3.fromRGB(140, 100, 60)
	platform.Anchored = true
	platform.Parent = world
	for _, offset in ipairs({
		Vector3.new(0, 25, 0), Vector3.new(-8, 22, -5),
		Vector3.new(8, 22, 5), Vector3.new(6, 23, -7),
		Vector3.new(-7, 23, 7),
	}) do
		local leaves = Instance.new("Part")
		leaves.Name = "BigTreeLeaves"
		leaves.Shape = Enum.PartType.Ball
		leaves.Size = Vector3.new(15, 12, 15)
		leaves.Position = base + offset
		leaves.Color = Color3.fromRGB(45, 140, 60)
		leaves.Anchored = true
		leaves.CanCollide = false
		leaves.Parent = world
	end
	local ladder = Instance.new("TrussPart")
	ladder.Name = "TreeLadder"
	ladder.Size = Vector3.new(2, 18, 2)
	ladder.Position = base + Vector3.new(0, 9, 11.5)
	ladder.Color = Color3.fromRGB(150, 110, 65)
	ladder.Anchored = true
	ladder.Parent = world
	featherTrail({
		base + Vector3.new(-9, 0.4, 14), base + Vector3.new(-4, 0.4, 12),
		base + Vector3.new(2, 0.4, 13),
	})
	addNest({
		position = base + Vector3.new(0, 18, 0),
		guardHome = base + Vector3.new(17, 21, 0),
		guardKind = "bird", guardSpeed = 29,
		income = 45, color = Color3.fromRGB(150, 220, 255),
		hidden = true, eggScale = 1.15,
		kanji = chars({ "森", "海", "空", "星", "花", "鳥" },
			{ ["森"] = "もり", ["海"] = "うみ", ["空"] = "そら",
				["星"] = "ほし", ["花"] = "はな", ["鳥"] = "とり" }),
	})
end

-- 廃屋の中: 入口が狭く、守り手は中に入れない。入口で待っている
do
	local center = Vector3.new(475, 0, 88)
	local wallColor = Color3.fromRGB(150, 130, 110)
	makePart("HouseFloor", Vector3.new(30, 1, 24),
		center + Vector3.new(0, 0.5, 0), Color3.fromRGB(120, 95, 70), world)
	-- 西の壁（真ん中に幅5の入口）
	makePart("HouseWall", Vector3.new(1.2, 11, 8.5),
		center + Vector3.new(-14, 5.5, -6.75), wallColor, world)
	makePart("HouseWall", Vector3.new(1.2, 11, 8.5),
		center + Vector3.new(-14, 5.5, 6.75), wallColor, world)
	makePart("HouseWall", Vector3.new(1.2, 4, 5),
		center + Vector3.new(-14, 9, 0), wallColor, world) -- 入口の上
	-- 東・北・南の壁
	makePart("HouseWall", Vector3.new(1.2, 11, 22),
		center + Vector3.new(14, 5.5, 0), wallColor, world)
	makePart("HouseWall", Vector3.new(29, 11, 1.2),
		center + Vector3.new(0, 5.5, -11), wallColor, world)
	makePart("HouseWall", Vector3.new(29, 11, 1.2),
		center + Vector3.new(0, 5.5, 11), wallColor, world)
	-- 屋根（傾いた2枚、片方は少し壊れている）
	local roof1 = makePart("HouseRoof", Vector3.new(33, 0.8, 15),
		center + Vector3.new(0, 13.5, -6), Color3.fromRGB(110, 70, 60), world)
	roof1.CFrame = CFrame.new(center + Vector3.new(0, 13.5, -6))
		* CFrame.Angles(math.rad(24), 0, 0)
	local roof2 = makePart("HouseRoof", Vector3.new(33, 0.8, 11),
		center + Vector3.new(0, 12.8, 7.5), Color3.fromRGB(100, 62, 55), world)
	roof2.CFrame = CFrame.new(center + Vector3.new(0, 12.8, 7.5))
		* CFrame.Angles(math.rad(-24), 0, 0)
	-- 窓の跡（暗い板）と中の箱
	local windowPane = makePart("HouseWindow", Vector3.new(6, 5, 0.4),
		center + Vector3.new(4, 6.5, 11.2), Color3.fromRGB(50, 55, 70), world)
	windowPane.CanCollide = false
	makePart("Crate", Vector3.new(4, 4, 4),
		center + Vector3.new(-9, 3, -7), Color3.fromRGB(160, 120, 75), world)
	makePart("Crate", Vector3.new(3, 3, 3),
		center + Vector3.new(10, 2.5, 7), Color3.fromRGB(140, 105, 65), world)
	featherTrail({
		center + Vector3.new(-24, 0.4, 3), center + Vector3.new(-19, 0.4, 1),
		center + Vector3.new(-15, 0.4, -2),
	})
	addNest({
		position = center + Vector3.new(4, 1, 0),
		guardHome = center + Vector3.new(-24, 4, -8),
		guardKind = "tiger", guardSpeed = 36,
		income = 120, color = Color3.fromRGB(210, 160, 255),
		hidden = true, eggScale = 1.25,
		shelter = {
			minX = center.X - 14, maxX = center.X + 14,
			minZ = center.Z - 11, maxZ = center.Z + 11,
			wait = center + Vector3.new(-19, 4, 9),
		},
		kanji = chars({ "龍", "虎", "雷", "嵐", "桜", "夢" },
			{ ["龍"] = "りゅう", ["虎"] = "とら", ["雷"] = "かみなり",
				["嵐"] = "あらし", ["桜"] = "さくら", ["夢"] = "ゆめ" }),
	})
end

-- 谷の中: 両側の尾根と、尾根を渡る橋。谷底か橋か、ルートを選ぶ
do
	local center = Vector3.new(605, 0, -86)
	for _, side in ipairs({ -1, 1 }) do
		makePart("ValleyRidge", Vector3.new(66, 9, 9),
			center + Vector3.new(0, 4.5, side * 14.5),
			Color3.fromRGB(130, 125, 120), world)
		makePart("ValleyRidgeTop", Vector3.new(66, 1, 10),
			center + Vector3.new(0, 9.5, side * 14.5),
			Color3.fromRGB(95, 165, 95), world)
	end
	-- 尾根を渡る橋（南北）
	makePart("ValleyBridge", Vector3.new(8, 1, 46),
		center + Vector3.new(-5, 10.5, 0), Color3.fromRGB(170, 120, 70), world)
	for _, side in ipairs({ -1, 1 }) do
		makePart("ValleyBridgeRail", Vector3.new(0.6, 1.6, 46),
			center + Vector3.new(-5 + side * 3.7, 11.8, 0),
			Color3.fromRGB(130, 85, 45), world)
	end
	-- 谷底から橋への階段（西側）と、橋の両端の階段
	for i = 1, 5 do
		makePart("ValleyStep", Vector3.new(3, i * 2, 7),
			center + Vector3.new(-19 + i * 2.6, i, 0),
			Color3.fromRGB(150, 145, 135), world)
	end
	for _, endSide in ipairs({ -1, 1 }) do
		for i = 1, 5 do
			makePart("ValleyStep", Vector3.new(7, (6 - i) * 2, 3),
				center + Vector3.new(-5, (6 - i), endSide * (23 + i * 2.6)),
				Color3.fromRGB(150, 145, 135), world)
		end
	end
	featherTrail({
		center + Vector3.new(-30, 0.4, 2), center + Vector3.new(-24, 0.4, -2),
		center + Vector3.new(-12, 0.4, 3),
	})
	addNest({
		position = center + Vector3.new(10, 0, 0),
		guardHome = center + Vector3.new(26, 4, 0),
		guardKind = "tiger", guardSpeed = 37,
		income = 140, color = Color3.fromRGB(210, 160, 255),
		hidden = true, eggScale = 1.25, guardY = 4,
		kanji = chars({ "龍", "虎", "雷", "嵐", "桜", "夢" },
			{ ["龍"] = "りゅう", ["虎"] = "とら", ["雷"] = "かみなり",
				["嵐"] = "あらし", ["桜"] = "さくら", ["夢"] = "ゆめ" }),
	})
end

-- 山の影: 大きな山の裏側、暗い影の中
do
	local center = Vector3.new(708, 0, 94)
	local mountain = Instance.new("Part")
	mountain.Name = "ShadowMountain"
	mountain.Shape = Enum.PartType.Ball
	mountain.Size = Vector3.new(58, 48, 58)
	mountain.Position = center + Vector3.new(0, 6, 0)
	mountain.Color = Color3.fromRGB(95, 110, 135)
	mountain.Anchored = true
	mountain.Parent = world
	local snow = Instance.new("Part")
	snow.Name = "SnowCap"
	snow.Shape = Enum.PartType.Ball
	snow.Size = Vector3.new(24, 16, 24)
	snow.Position = center + Vector3.new(0, 26, 0)
	snow.Color = Color3.fromRGB(245, 250, 255)
	snow.Anchored = true
	snow.CanCollide = false
	snow.Parent = world
	local shadow = Instance.new("Part")
	shadow.Name = "MountainShadow"
	shadow.Shape = Enum.PartType.Cylinder
	shadow.Size = Vector3.new(0.4, 44, 34)
	shadow.CFrame = CFrame.new(Vector3.new(732, 0.25, 94))
		* CFrame.Angles(0, 0, math.rad(90))
	shadow.Color = Color3.fromRGB(35, 40, 60)
	shadow.Transparency = 0.45
	shadow.Anchored = true
	shadow.CanCollide = false
	shadow.Parent = world
	featherTrail({
		Vector3.new(672, 0.4, 66), Vector3.new(690, 0.4, 60),
		Vector3.new(712, 0.4, 62), Vector3.new(728, 0.4, 74),
	})
	addNest({
		position = Vector3.new(732, 0, 94),
		guardHome = Vector3.new(746, 6, 78),
		guardKind = "dragon", guardSpeed = 45,
		income = 320, color = Color3.fromRGB(255, 205, 60),
		hidden = true, eggScale = 1.4,
		kanji = chars({ "鬱", "龜", "鑰", "驫", "鱗", "灩" },
			{ ["鬱"] = "うつ", ["龜"] = "かめ", ["鑰"] = "かぎ",
				["驫"] = "ひょう", ["鱗"] = "うろこ", ["灩"] = "えん" }),
	})
end

-- ===== 合言葉の門 =====
-- 特定の組み合わせを発見したプレイヤーだけが先へ進める。
-- 合言葉は門より手前で集められる素材で作れるもの（詰み防止）。
local GATES = {
	{ index = 1, x = 160, password = "風", circles = "○",
		tablet = "頬をなでるもの", tabletZ = 62 },
	{ index = 2, x = 340, password = "明", circles = "○",
		tablet = "太陽と月", tabletZ = -62 },
	{ index = 3, x = 465, password = "星空", circles = "○○",
		tablet = "夜の空", tabletZ = 62 },
	{ index = 4, x = 675, password = "桜花", circles = "○○",
		tablet = "春の花", tabletZ = -62 },
}
local gateByPassword = {}
for _, gate in ipairs(GATES) do
	gateByPassword[gate.password] = gate
	-- 鳥居
	for _, side in ipairs({ -1, 1 }) do
		local pillar = Instance.new("Part")
		pillar.Name = "GatePillar"
		pillar.Shape = Enum.PartType.Cylinder
		pillar.Size = Vector3.new(17, 2.4, 2.4)
		pillar.CFrame = CFrame.new(gate.x, 8.5, side * 9)
			* CFrame.Angles(0, 0, math.rad(90))
		pillar.Color = Color3.fromRGB(200, 60, 55)
		pillar.Anchored = true
		pillar.Parent = world
	end
	makePart("GateBeam", Vector3.new(2.2, 2.2, 30),
		Vector3.new(gate.x, 17.5, 0), Color3.fromRGB(200, 60, 55), world)
	makePart("GateBeam", Vector3.new(1.8, 1.6, 24),
		Vector3.new(gate.x, 14, 0), Color3.fromRGB(180, 50, 48), world)
	local plaque = makePart("GatePlaque", Vector3.new(1, 4.5, 9),
		Vector3.new(gate.x, 11, 0), Color3.fromRGB(90, 60, 40), world)
	plaque.CanCollide = false
	makeLabel(plaque, gate.circles, 0, 34)
	-- 結界（プレイヤーごとに判定するので、当たり判定はなし）
	local barrier = makePart("GateBarrier", Vector3.new(1, 16, 220),
		Vector3.new(gate.x, 8, 0), Color3.fromRGB(190, 210, 255), world)
	barrier.CanCollide = false
	barrier.Transparency = 0.72
	barrier.Material = Enum.Material.Neon
	barrier:SetAttribute("GateIndex", gate.index)
	for z = -100, 100, 25 do
		if math.abs(z) > 12 then
			makePart("GatePost", Vector3.new(1.4, 7, 1.4),
				Vector3.new(gate.x, 3.5, z), Color3.fromRGB(150, 55, 50),
				world)
		end
	end
	-- 石碑のヒント（門の少し手前、脇の方）
	local tablet = makePart("HintTablet", Vector3.new(1.4, 6, 5),
		Vector3.new(gate.x - 14, 3, gate.tabletZ),
		Color3.fromRGB(125, 125, 135), world)
	makeLabel(tablet, gate.tablet, 4.6, 20)
end

local function gateUnlocked(player, gate)
	local state = playerState[player]
	if not state then
		return false
	end
	for _, entry in ipairs(COMBOS) do
		if entry.result == gate.password and state.discovered[entry.id] then
			return true
		end
	end
	return false
end

getGateStateRemote.OnServerInvoke = function(player)
	local unlocked = {}
	for _, gate in ipairs(GATES) do
		unlocked[gate.index] = gateUnlocked(player, gate)
	end
	return unlocked
end

-- 門の判定（東へ越えようとしたら、合言葉がない人は押し戻す）
task.spawn(function()
	while true do
		task.wait(0.1)
		for _, player in ipairs(Players:GetPlayers()) do
			local state = playerState[player]
			local character = player.Character
			local root = character
				and character:FindFirstChild("HumanoidRootPart")
			if state and root then
				local x = root.Position.X
				if state.prevX then
					for _, gate in ipairs(GATES) do
						if state.prevX <= gate.x and x > gate.x
							and not gateUnlocked(player, gate) then
							root.CFrame = CFrame.new(gate.x - 4,
								math.max(root.Position.Y, 4),
								root.Position.Z)
							x = gate.x - 4
							local now = os.clock()
							if not state.gateAnnounceAt
								or now - state.gateAnnounceAt > 6 then
								state.gateAnnounceAt = now
								announce(player,
									"⛩️ 門が開かない…合言葉がいるみたい")
							end
						end
					end
				end
				state.prevX = x
			end
		end
	end
end)

-- ===== ほしい文字が出やすくなる仕組み =====
-- 未発見の組み合わせや次の合言葉に必要な素材で、まだ持っていない文字を
-- 「ほしい文字」として、卵の中身決定で重み付けする。
-- 守り手の種類＝中身カテゴリのルールは壊さず、カテゴリ内で優先する。
-- ほしい文字が出ない期間（pity）が続くほど、少しずつ確率が上がる。
local function neededChars(player)
	local state = playerState[player]
	local baseIndex = playerBase[player]
	local needed, gateNeeded = {}, {}
	if not state or not baseIndex then
		return needed, gateNeeded
	end
	local owned = {}
	for _, slot in ipairs(bases[baseIndex].slots) do
		if slot.pet and slot.pet.hatched and slot.pet.char then
			owned[slot.pet.char] = (owned[slot.pet.char] or 0) + 1
		end
	end
	local function addMissing(entry, target)
		-- 一番そろえやすいレシピの不足分だけをほしい文字にする
		local bestMissing = nil
		for _, recipe in ipairs(entry.recipes) do
			local counts, missing = {}, {}
			for _, char in ipairs(recipe) do
				counts[char] = (counts[char] or 0) + 1
			end
			for char, count in pairs(counts) do
				if (owned[char] or 0) < count then
					table.insert(missing, char)
				end
			end
			if not bestMissing or #missing < #bestMissing then
				bestMissing = missing
			end
		end
		for _, char in ipairs(bestMissing or {}) do
			target[char] = true
			needed[char] = true
		end
	end
	for _, entry in ipairs(COMBOS) do
		if not state.discovered[entry.id] then
			addMissing(entry, needed)
		end
	end
	-- 次の合言葉の素材は特に優先する
	for _, gate in ipairs(GATES) do
		if not gateUnlocked(player, gate) then
			for _, entry in ipairs(COMBOS) do
				if entry.result == gate.password then
					addMissing(entry, gateNeeded)
				end
			end
			break
		end
	end
	return needed, gateNeeded
end

local function pickEggChar(player, candidates)
	local state = playerState[player]
	local needed, gateNeeded = neededChars(player)
	local omamori = state and state.omamori or 0
	local pity = state and state.pity or 0
	local totalWeight, weights = 0, {}
	for i, candidate in ipairs(candidates) do
		local weight = 1
		if needed[candidate[1]] then
			weight = 3 + omamori * 2 + math.min(pity, 20) * 0.25
			if gateNeeded[candidate[1]] then
				weight = weight * 2
			end
		end
		weights[i] = weight
		totalWeight = totalWeight + weight
	end
	local roll = math.random() * totalWeight
	local picked = candidates[#candidates]
	for i, candidate in ipairs(candidates) do
		roll = roll - weights[i]
		if roll <= 0 then
			picked = candidate
			break
		end
	end
	if state then
		if needed[picked[1]] then
			state.pity = 0
		else
			-- ほしい文字がこの巣にいるのに出なかったときだけ救済をためる
			for _, candidate in ipairs(candidates) do
				if needed[candidate[1]] then
					state.pity = math.min(30, pity + 1)
					break
				end
			end
		end
	end
	return picked
end

-- ===== 盗む・運ぶ・逃げる =====
local placeKanji -- 後で定義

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
	carrying[player] = { source = nest.source,
		kanji = pickEggChar(player, nest.def.kanji), eggPart = egg }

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
	announce(player, "🥚 盗んだ！安全地帯まで逃げよう！")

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
		placeKanji(player, carried.source, carried.kanji)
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
			local speed = nest.guardSpeed

			if nest.target then
				local character = nest.target.Character
				local root = character
					and character:FindFirstChild("HumanoidRootPart")
				if root and carrying[nest.target] then
					targetPosition = root.Position + Vector3.new(0, 1, 0)
					-- 廃屋の中は守り手が入れない。入口で待つ
					local shelter = nest.def.shelter
					local inShelter = shelter
						and root.Position.X > shelter.minX
						and root.Position.X < shelter.maxX
						and root.Position.Z > shelter.minZ
						and root.Position.Z < shelter.maxZ
						and root.Position.Y < 13
					if inShelter then
						targetPosition = shelter.wait
					end
					if nest.def.guardY then
						targetPosition = Vector3.new(targetPosition.X,
							nest.def.guardY, targetPosition.Z)
					end
					if not inShelter
						and (body.Position - root.Position).Magnitude < 5 then
						local caught = nest.target
						endCarry(caught, false)
						announce(caught, "捕まっちゃった！卵を落としちゃった…")
						local baseIndex = playerBase[caught]
						if baseIndex and root then
							root.CFrame = CFrame.new(
								bases[baseIndex].center
									+ Vector3.new(21, 4, 7))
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
		for player in pairs(carrying) do
			local character = player.Character
			local root = character
				and character:FindFirstChild("HumanoidRootPart")
			if root and root.Position.X < SAFE_X then
				endCarry(player, true)
			end
		end
	end
end)

-- 川の中では足が遅くなる
task.spawn(function()
	while true do
		task.wait(0.2)
		for _, player in ipairs(Players:GetPlayers()) do
			local state = playerState[player]
			local character = player.Character
			local root = character
				and character:FindFirstChild("HumanoidRootPart")
			if state and root then
				local inRiver = isInRiver(root.Position)
				if inRiver ~= state.inRiver then
					state.inRiver = inRiver
					applySpeed(player)
					if inRiver then
						announce(player, "🌊 川の中は足が遅い！橋を使おう")
					end
				end
			end
		end
	end
end)

-- ===== 文字キャラを基地に置く =====
local function makeCharBody(slot, char, reading, income, color, glow, sizeTier)
	-- 板を3枚重ねて厚みと縁取りを出し、立体っぽく見せる
	local tier = SIZE_TIERS[sizeTier or 1]
	local scale = tier.scale
	local charCount = utf8.len(char) or 1
	local width = math.min(10, (3 + charCount * 2) * scale)
	local height = 6 * scale
	local center = slot.pad.Position + Vector3.new(0, height / 2 + 0.3, 0)
	local model = Instance.new("Model")
	model.Name = "Kanji_" .. char
	model.Parent = world
	local dark = Color3.new(color.R * 0.55, color.G * 0.55, color.B * 0.6)
	local light = Color3.new(
		math.min(1, color.R * 1.15 + 0.08),
		math.min(1, color.G * 1.15 + 0.08),
		math.min(1, color.B * 1.15 + 0.08))
	local layers = {
		{ size = Vector3.new(width + 0.7, height + 0.7, 0.5),
			offset = -0.55, color = dark, face = Enum.NormalId.Back },
		{ size = Vector3.new(width, height, 0.7),
			offset = 0, color = color, face = nil },
		{ size = Vector3.new(width - 0.5, height - 0.5, 0.5),
			offset = 0.55, color = light, face = Enum.NormalId.Front },
	}
	for _, layer in ipairs(layers) do
		local part = Instance.new("Part")
		part.Name = "CharLayer"
		part.Size = layer.size
		part.Color = layer.color
		part.Anchored = true
		part.CanCollide = false
		part.Position = center + Vector3.new(0, 0, layer.offset)
		part.Parent = model
		if glow then
			part.Material = Enum.Material.Neon
		end
		if layer.face then
			local surface = Instance.new("SurfaceGui")
			surface.Face = layer.face
			surface.Parent = part
			local text = Instance.new("TextLabel")
			text.Size = UDim2.new(1, 0, 1, 0)
			text.BackgroundTransparency = 1
			text.Font = Enum.Font.SourceSansBold
			text.TextScaled = true
			text.TextColor3 = Color3.fromRGB(40, 40, 60)
			text.TextStrokeColor3 = Color3.fromRGB(255, 255, 255)
			text.TextStrokeTransparency = 0.55
			text.Text = char
			text.Parent = surface
		end
	end
	if glow or (sizeTier or 1) >= 3 then
		local pointLight = Instance.new("PointLight")
		pointLight.Color = Color3.fromRGB(255, 220, 100)
		pointLight.Range = 16
		pointLight.Brightness = 2
		pointLight.Parent = model:GetChildren()[2]
	end
	model.PrimaryPart = model:GetChildren()[2]
	return model
end

-- 組み合わせ結果などをスロットに直接置く
function placeChar(base, slot, char, reading, baseIncome, color, glow, sizeTier)
	sizeTier = sizeTier or rollSizeTier()
	local tier = SIZE_TIERS[sizeTier]
	local income = math.floor(baseIncome * tier.mult)
	local body = makeCharBody(slot, char, reading, income, color, glow, sizeTier)
	slot.pet = {
		char = char, reading = reading, income = income,
		baseIncome = baseIncome, sizeTier = sizeTier, sizeName = tier.name,
		body = body, hatched = true,
	}
	return slot.pet
end

-- 枠が空いたら、一時置き場の卵を置く
local function tryPlacePending(player)
	local state = playerState[player]
	if not state or not state.pendingEggs or #state.pendingEggs == 0 then
		return
	end
	local baseIndex = playerBase[player]
	if not baseIndex then
		return
	end
	for _, slot in ipairs(bases[baseIndex].slots) do
		if slot.active and not slot.pet then
			local pending = table.remove(state.pendingEggs, 1)
			placeKanji(player, pending.source, pending.kanji)
			return
		end
	end
end

function placeKanji(player, source, kanji)
	local baseIndex = playerBase[player]
	local base = baseIndex and bases[baseIndex]
	if not base then
		return
	end
	local slot = nil
	for _, s in ipairs(base.slots) do
		if s.active and not s.pet then
			slot = s
			break
		end
	end
	if not slot then
		local state = playerState[player]
		if state and #state.pendingEggs < 3 then
			table.insert(state.pendingEggs,
				{ source = source, kanji = kanji })
			announce(player,
				"🏠 基地がいっぱい！卵は一時置き場で待ってるよ（"
				.. #state.pendingEggs .. "/3）文字を売ったり合体させたりしてみよう")
		else
			announce(player,
				"🏠 基地も一時置き場もいっぱい！文字を売ったり合体させたりしてみよう")
		end
		return
	end

	-- まず卵の姿で置く
	local sizeTier = rollSizeTier()
	local eggScale = 0.9 + sizeTier * 0.18
	local egg = Instance.new("Part")
	egg.Name = "Egg"
	egg.Shape = Enum.PartType.Ball
	egg.Size = Vector3.new(3.5 * eggScale, 4.5 * eggScale, 3.5 * eggScale)
	egg.Color = source.color
	egg.Anchored = true
	egg.CanCollide = false
	egg.Position = slot.pad.Position + Vector3.new(0, 2.5 * eggScale, 0)
	egg.Parent = world
	slot.pet = { char = nil, income = 0, eggPart = egg, hatched = false,
		sizeTier = sizeTier }
	announce(player, "🥚 逃げ切った！卵が孵化するよ")

	task.delay(HATCH_TIME, function()
		if not slot.pet or slot.pet.eggPart ~= egg then
			return
		end
		egg:Destroy()
		local pet = placeChar(base, slot, kanji[1], kanji[2], source.income,
			source.color, false, slot.pet.sizeTier)
		if pet.sizeTier >= 3 then
			announce(player, "✨ " .. pet.sizeName .. "な「" .. pet.char
				.. "」が生まれた！💰" .. pet.income .. "/秒")
		elseif pet.sizeTier == 2 then
			announce(player, "🥚 大きい「" .. pet.char .. "」が生まれた！")
		end
	end)
end

-- ===== お金が増える（毎秒）=====
task.spawn(function()
	while true do
		task.wait(1)
		for _, base in ipairs(bases) do
			if base.owner then
				local income = 0
				for _, slot in ipairs(base.slots) do
					if slot.pet then
						income = income + slot.pet.income
					end
				end
				if income > 0 then
					addMoney(base.owner, income)
				end
			end
		end
	end
end)

-- ===== 組み合わせ台と図鑑 =====
local function sameMaterials(selected, recipe, ordered)
	if #selected ~= #recipe then
		return false
	end
	if ordered then
		for i = 1, #recipe do
			if selected[i] ~= recipe[i] then
				return false
			end
		end
		return true
	end
	local counts = {}
	for _, char in ipairs(selected) do
		counts[char] = (counts[char] or 0) + 1
	end
	for _, char in ipairs(recipe) do
		if not counts[char] or counts[char] == 0 then
			return false
		end
		counts[char] = counts[char] - 1
	end
	return true
end

local function findCombo(selected)
	for _, entry in ipairs(COMBOS) do
		for _, recipe in ipairs(entry.recipes) do
			if sameMaterials(selected, recipe, entry.ordered) then
				return entry
			end
		end
	end
	return nil
end

local discoveryBonus -- 後で定義
local function registerDiscovery(player, entry)
	local state = playerState[player]
	if not state or state.discovered[entry.id] then
		return false, 0
	end
	state.discovered[entry.id] = true
	state.discoveredCount = state.discoveredCount + 1
	local bonus = discoveryBonus(entry)
	addMoney(player, bonus)
	local leaderstats = player:FindFirstChild("leaderstats")
	local found = leaderstats and leaderstats:FindFirstChild("発見")
	if found then
		found.Value = state.discoveredCount
	end
	local gate = gateByPassword[entry.result]
	if gate then
		openGateRemote:FireClient(player, gate.index)
		task.delay(1.2, function()
			announce(player, "⛩️ 合言葉だ！門が開いた気がする…")
		end)
	end
	if state.discoveredCount >= #COMBOS then
		announce(player, "👑 図鑑コンプリート！称号「文字マスター」！")
	else
		announce(player, "✨ 新発見！「" .. entry.result .. "」図鑑 "
			.. state.discoveredCount .. "/" .. #COMBOS)
	end
	return true, bonus
end

function discoveryBonus(entry)
	local multiplier = 4
	if entry.kind == 3 then
		multiplier = 5
	elseif entry.kind == 4 then
		multiplier = 8
	end
	return entry.income * multiplier
end

-- 自分の基地の文字一覧をクライアントに渡す
getBaseStateRemote.OnServerInvoke = function(player)
	local baseIndex = playerBase[player]
	local state = playerState[player]
	local result = { slots = {}, discoveredCount = 0,
		totalCombos = #COMBOS }
	if state then
		result.discoveredCount = state.discoveredCount
	end
	if not baseIndex then
		return result
	end
	for _, slot in ipairs(bases[baseIndex].slots) do
		if slot.active and slot.pet then
			table.insert(result.slots, {
				index = slot.index,
				char = slot.pet.char or "🥚",
				reading = slot.pet.reading or "孵化中",
				income = slot.pet.income,
				sizeName = slot.pet.sizeName or "ふつう",
				sellPrice = math.max(10,
					slot.pet.income * SELL_MULTIPLIER),
				hatched = slot.pet.hatched,
			})
		end
	end
	return result
end

-- 組み合わせを試す（サーバーで検証する）
tryCombineRemote.OnServerInvoke = function(player, selectedIndices)
	local baseIndex = playerBase[player]
	local state = playerState[player]
	if not baseIndex or not state
		or type(selectedIndices) ~= "table"
		or #selectedIndices < 2 or #selectedIndices > 4 then
		return { success = false, message = "文字を2〜4個選んでね" }
	end
	local base = bases[baseIndex]
	local seen = {}
	local selectedChars = {}
	local selectedSlots = {}
	for _, index in ipairs(selectedIndices) do
		if type(index) ~= "number" or seen[index] then
			return { success = false, message = "同じ文字は選べないよ" }
		end
		seen[index] = true
		local slot = base.slots[index]
		if not slot or not slot.active or not slot.pet
			or not slot.pet.hatched then
			return { success = false, message = "その文字は使えないよ" }
		end
		table.insert(selectedChars, slot.pet.char)
		table.insert(selectedSlots, slot)
	end

	local entry = findCombo(selectedChars)
	if not entry then
		-- 外れても文字は消えない
		return { success = false,
			message = "はずれ… " .. table.concat(selectedChars, "＋")
				.. " では何も生まれなかった" }
	end

	-- 素材を消費して、空いたスロットに結果を置く
	for _, slot in ipairs(selectedSlots) do
		if slot.pet.body then
			slot.pet.body:Destroy()
		end
		slot.pet = nil
	end
	local targetSlot = selectedSlots[1]
	for _, slot in ipairs(selectedSlots) do
		if slot.index < targetSlot.index then
			targetSlot = slot
		end
	end
	placeChar(base, targetSlot, entry.result, entry.reading, entry.income,
		COMBO_COLORS[entry.kind], entry.kind == 4)

	local pet = targetSlot.pet
	local isNew, bonus = registerDiscovery(player, entry)
	tryPlacePending(player)
	return {
		success = true, isNew = isNew, result = entry.result,
		reading = entry.reading, income = pet.income, bonus = bonus,
		message = "🎉 " .. table.concat(selectedChars, "＋") .. " ＝ 「"
			.. entry.result .. "」（" .. entry.reading .. "）"
			.. (pet.sizeTier > 1 and (pet.sizeName .. "！") or "")
			.. "💰" .. pet.income .. "/秒"
			.. (bonus > 0 and (" 発見ボーナス 💰" .. bonus) or ""),
	}
end

-- 文字を売る・捨てる（枠を空ける）
sellCharRemote.OnServerInvoke = function(player, index, mode)
	local baseIndex = playerBase[player]
	if not baseIndex or type(index) ~= "number" then
		return { success = false, message = "その文字は売れないよ" }
	end
	local slot = bases[baseIndex].slots[index]
	if not slot or not slot.active or not slot.pet or not slot.pet.hatched then
		return { success = false, message = "その文字は売れないよ" }
	end
	local char, income = slot.pet.char, slot.pet.income
	if slot.pet.body then
		slot.pet.body:Destroy()
	end
	slot.pet = nil
	local price = 0
	if mode == "sell" then
		price = math.max(10, income * SELL_MULTIPLIER)
		addMoney(player, price)
	end
	tryPlacePending(player)
	if mode == "sell" then
		return { success = true,
			message = "💰 「" .. char .. "」を " .. price .. "円で売った！" }
	end
	return { success = true, message = "「" .. char .. "」を手放した" }
end

-- 合体: 持っている文字2つをくっつけると、必ず何か生まれる。
-- 組み合わせレシピに当たればその結果（図鑑発見も兼ねる）。
-- 外れても素材の格に応じた文字が生まれ、たまに格上が来る。
-- ごく低確率（0.8%）で大当たり: ひらがな同士でも
-- いきなり難しい漢字や伝説の言葉が生まれる。
local JACKPOT_POOL = {
	{ char = "鬱", reading = "うつ", income = 800 },
	{ char = "龜", reading = "かめ", income = 800 },
	{ char = "鑰", reading = "かぎ", income = 850 },
	{ char = "驫", reading = "ひょう", income = 900 },
	{ char = "鱗", reading = "うろこ", income = 850 },
	{ char = "灩", reading = "えん", income = 900 },
	{ char = "桜龍", reading = "さくらりゅう", income = 1200 },
	{ char = "夢龍", reading = "ゆめりゅう", income = 1150 },
	{ char = "海龍", reading = "かいりゅう", income = 1100 },
	{ char = "花鳥風月", reading = "かちょうふうげつ", income = 1500 },
}

fuseCharsRemote.OnServerInvoke = function(player, selectedIndices)
	local baseIndex = playerBase[player]
	local state = playerState[player]
	if not baseIndex or not state
		or type(selectedIndices) ~= "table" or #selectedIndices ~= 2
		or selectedIndices[1] == selectedIndices[2] then
		return { success = false, message = "合体させる文字を2個選んでね" }
	end
	local base = bases[baseIndex]
	local selectedSlots, selectedChars = {}, {}
	for _, index in ipairs(selectedIndices) do
		local slot = type(index) == "number" and base.slots[index] or nil
		if not slot or not slot.active or not slot.pet
			or not slot.pet.hatched then
			return { success = false, message = "その文字は合体できないよ" }
		end
		table.insert(selectedSlots, slot)
		table.insert(selectedChars, slot.pet.char)
	end
	local materialIncome = math.max(
		selectedSlots[1].pet.baseIncome or selectedSlots[1].pet.income,
		selectedSlots[2].pet.baseIncome or selectedSlots[2].pet.income)
	local materialSize = math.max(selectedSlots[1].pet.sizeTier or 1,
		selectedSlots[2].pet.sizeTier or 1)
	local entry = findCombo(selectedChars)
	local jackpot = math.random() < FUSION_JACKPOT_RATE

	-- 素材を消費して1つにする（枠が1つ空く）
	for _, slot in ipairs(selectedSlots) do
		if slot.pet.body then
			slot.pet.body:Destroy()
		end
		slot.pet = nil
	end
	local targetSlot = selectedSlots[1].index < selectedSlots[2].index
		and selectedSlots[1] or selectedSlots[2]
	-- 大きい素材の合体は、たまに大きさを引き継ぐ
	local sizeTier = rollSizeTier()
	if materialSize > sizeTier and math.random() < 0.35 then
		sizeTier = materialSize
	end

	local resultChar, resultReading, resultIncome, color, glow
	local isNew, bonus = false, 0
	if jackpot then
		local prize = JACKPOT_POOL[math.random(1, #JACKPOT_POOL)]
		resultChar, resultReading, resultIncome =
			prize.char, prize.reading, prize.income
		color, glow = COMBO_COLORS[4], true
		sizeTier = math.max(sizeTier, 3)
		if entry then
			isNew, bonus = registerDiscovery(player, entry)
		end
	elseif entry then
		resultChar, resultReading, resultIncome =
			entry.result, entry.reading, entry.income
		color, glow = COMBO_COLORS[entry.kind], entry.kind == 4
		isNew, bonus = registerDiscovery(player, entry)
	else
		-- 外れても必ず生まれる。素材の格に応じた結果を抽選する
		local gradeUp = math.random() < 0.12
		local ceiling = materialIncome * (gradeUp and 3 or 1.6)
		local pool = {}
		for _, candidate in ipairs(COMBOS) do
			if candidate.income <= ceiling then
				table.insert(pool, candidate)
			end
		end
		if #pool == 0 then
			pool = { COMBOS[1] }
		end
		-- 格に近い結果ほど出やすいよう、収入で重み付けする
		local totalWeight, weights = 0, {}
		for i, candidate in ipairs(pool) do
			local weight = candidate.income
			weights[i] = weight
			totalWeight = totalWeight + weight
		end
		local roll = math.random() * totalWeight
		local picked = pool[#pool]
		for i, candidate in ipairs(pool) do
			roll = roll - weights[i]
			if roll <= 0 then
				picked = candidate
				break
			end
		end
		resultChar, resultReading = picked.result, picked.reading
		resultIncome = math.max(picked.income,
			math.floor(materialIncome * 0.9))
		color, glow = COMBO_COLORS[picked.kind], picked.kind == 4
	end

	local pet = placeChar(base, targetSlot, resultChar, resultReading,
		resultIncome, color, glow, sizeTier)
	tryPlacePending(player)

	if jackpot then
		announce(player, "🌟 大当たり！！「"
			.. table.concat(selectedChars, "＋") .. "」から「"
			.. resultChar .. "」が生まれた！！")
		return { success = true, jackpot = true, isNew = isNew,
			result = resultChar, income = pet.income, bonus = bonus,
			message = "🌟 大当たり！！ " .. table.concat(selectedChars, "＋")
				.. " ＝ 「" .. resultChar .. "」（" .. resultReading
				.. "）" .. pet.sizeName .. "！💰" .. pet.income .. "/秒" }
	end
	return { success = true, isNew = isNew, result = resultChar,
		income = pet.income, bonus = bonus,
		message = "✨ 合体！ " .. table.concat(selectedChars, "＋")
			.. " ＝ 「" .. resultChar .. "」（" .. resultReading .. "）"
			.. (pet.sizeTier > 1 and (pet.sizeName .. "！") or "")
			.. "💰" .. pet.income .. "/秒"
			.. (bonus > 0 and (" 発見ボーナス 💰" .. bonus) or "") }
end

-- 図鑑（未発見の答えは送らない）
getZukanRemote.OnServerInvoke = function(player)
	local state = playerState[player]
	local entries = {}
	for _, entry in ipairs(COMBOS) do
		if state and state.discovered[entry.id] then
			table.insert(entries, {
				id = entry.id, kind = entry.kind, discovered = true,
				materials = entry.recipes[1], result = entry.result,
				reading = entry.reading, income = entry.income,
			})
		else
			table.insert(entries, {
				id = entry.id, kind = entry.kind, discovered = false,
				hint = entry.hint,
			})
		end
	end
	return {
		entries = entries,
		discoveredCount = state and state.discoveredCount or 0,
		total = #COMBOS,
	}
end

-- ===== お店（買い物はここで。台に乗る支払いは廃止）=====
local function shopLevelText(kind, state)
	if kind == "shoe" then
		return "Lv" .. state.shoe
	elseif kind == "expand" then
		return EXPAND_SLOTS[state.expand + 1] .. "個"
	elseif kind == "omamori" then
		return "Lv" .. state.omamori
	else
		return "Lv" .. state.machine
	end
end

local function getShopState(player)
	local state = playerState[player]
	local money = getMoney(player)
	local items = {}
	for _, def in ipairs(SHOP_DEFS) do
		local price = state and shopPrice(def.kind, state) or nil
		table.insert(items, {
			kind = def.kind, icon = def.icon, name = def.name,
			desc = def.desc,
			levelText = state and shopLevelText(def.kind, state) or "",
			price = price or 0, maxed = price == nil,
		})
	end
	return { money = money and money.Value or 0, items = items }
end

getShopStateRemote.OnServerInvoke = function(player)
	return getShopState(player)
end

buyItemRemote.OnServerInvoke = function(player, kind)
	local state = playerState[player]
	local money = getMoney(player)
	local baseIndex = playerBase[player]
	local def = nil
	for _, candidate in ipairs(SHOP_DEFS) do
		if candidate.kind == kind then
			def = candidate
		end
	end
	if not state or not money or not baseIndex or not def then
		return { success = false, message = "いまは買えないみたい",
			state = getShopState(player) }
	end
	local price = shopPrice(kind, state)
	local defName = def.icon .. " " .. def.name
	if not price then
		return { success = false,
			message = defName .. " は最大までアップ済み！",
			state = getShopState(player) }
	end
	if money.Value < price then
		return { success = false,
			message = "💰 お金が足りない… " .. defName .. " は " .. price
				.. "円（あと " .. (price - money.Value) .. "円）",
			state = getShopState(player) }
	end
	money.Value = money.Value - price
	local message
	if kind == "shoe" then
		state.shoe = state.shoe + 1
		applySpeed(player)
		message = "👟 くつLv" .. state.shoe .. "！足が速くなった"
	elseif kind == "expand" then
		state.expand = state.expand + 1
		applyExpansionVisual(bases[baseIndex], state.expand)
		tryPlacePending(player)
		message = "🏠 基地が広くなった！置ける文字 "
			.. EXPAND_SLOTS[state.expand + 1] .. "個"
	elseif kind == "omamori" then
		state.omamori = state.omamori + 1
		message = "🧧 おまもりLv" .. state.omamori
			.. "！ほしい文字が出やすくなった気がする"
	else
		state.machine = state.machine + 1
		updateMachineLabels(bases[baseIndex])
		message = "🏃 マシンLv" .. state.machine .. "！効率 "
			.. MACHINE_MULT[state.machine] .. "倍"
	end
	return { success = true, message = message, state = getShopState(player) }
end

-- お店の建物（安全地帯の北のはし）と店員のおじさん
local shopkeeperLabel
do
	local center = Vector3.new(-45, 0, 100)
	local wallColor = Color3.fromRGB(245, 230, 200)
	makePart("ShopFloor", Vector3.new(34, 1, 18),
		center + Vector3.new(0, 0.5, 0), Color3.fromRGB(190, 150, 105), world)
	makePart("ShopWall", Vector3.new(34, 11, 1.2),
		center + Vector3.new(0, 5.5, 8), wallColor, world)
	for _, side in ipairs({ -1, 1 }) do
		makePart("ShopWall", Vector3.new(1.2, 11, 17),
			center + Vector3.new(side * 16.5, 5.5, 0), wallColor, world)
		makePart("ShopPost", Vector3.new(1.2, 11, 1.2),
			center + Vector3.new(side * 16.5, 5.5, -8),
			Color3.fromRGB(150, 105, 65), world)
	end
	local roof = makePart("ShopRoof", Vector3.new(38, 1, 22),
		center + Vector3.new(0, 12, 0), Color3.fromRGB(200, 90, 70), world)
	roof.CFrame = CFrame.new(center + Vector3.new(0, 12, 0))
		* CFrame.Angles(math.rad(10), 0, 0)
	local counter = makePart("ShopCounter", Vector3.new(26, 3.2, 2.4),
		center + Vector3.new(0, 1.6, -5), Color3.fromRGB(160, 115, 70), world)
	-- 棚と商品らしいもの
	makePart("ShopShelf", Vector3.new(28, 0.6, 2),
		center + Vector3.new(0, 6.5, 6.8), Color3.fromRGB(150, 105, 65), world)
	for i = -3, 3 do
		makePart("ShopGoods", Vector3.new(2.2, 2.2, 1.8),
			center + Vector3.new(i * 4, 8, 6.8),
			Color3.fromHSV((i + 3) / 7, 0.55, 1), world)
	end
	-- 店員のおじさん
	local clerk = Instance.new("Model")
	clerk.Name = "Shopkeeper"
	clerk.Parent = world
	local clerkPos = center + Vector3.new(0, 0, 1)
	makePart("ClerkLegs", Vector3.new(2, 2.6, 1.4),
		clerkPos + Vector3.new(0, 1.3, 0), Color3.fromRGB(80, 80, 110), clerk)
	local clerkBody = makePart("ClerkBody", Vector3.new(2.8, 3.2, 1.8),
		clerkPos + Vector3.new(0, 4.2, 0), Color3.fromRGB(90, 150, 110), clerk)
	makePart("ClerkApron", Vector3.new(2.4, 2.6, 0.3),
		clerkPos + Vector3.new(0, 4, -1), Color3.fromRGB(255, 250, 240), clerk)
	makePart("ClerkHead", Vector3.new(2.2, 2.2, 2.2),
		clerkPos + Vector3.new(0, 6.9, 0), Color3.fromRGB(245, 205, 165), clerk)
	local hat = Instance.new("Part")
	hat.Name = "ClerkHat"
	hat.Shape = Enum.PartType.Cylinder
	hat.Size = Vector3.new(0.7, 3.4, 3.4)
	hat.CFrame = CFrame.new(clerkPos + Vector3.new(0, 8.2, 0))
		* CFrame.Angles(0, 0, math.rad(90))
	hat.Color = Color3.fromRGB(200, 90, 70)
	hat.Anchored = true
	hat.Parent = clerk
	shopkeeperLabel = makeLabel(clerkBody, "", 6.5, 19)
	shopkeeperLabel.TextColor3 = Color3.fromRGB(255, 248, 220)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "かいものする"
	prompt.ObjectText = "おみせ"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14
	prompt.Parent = counter
	prompt.Triggered:Connect(function(player)
		openShopRemote:FireClient(player)
	end)
end

-- おじさんが時々ぽろっと言う（合言葉のヒントは昔のお客さんの話に隠す）
local CLERK_LINES = {
	"いらっしゃい。くつは足に合うのが一番だよ",
	"そういえば昔、『頬をなでるものが鍵だ』って言ってたお客さんがいたよ",
	"基地は広いほど、文字もくつろげるってもんだ",
	"昔のお客さんがね、『太陽と月が並ぶと門は明るくなる』って…",
	"マシンは無理せず、少しずつ鍛えるのがコツだよ",
	"『夜の空を見上げると言葉が見える』って言ってた人がいたなあ",
	"卵ってのは、開けるまで分からないのがいいんだ",
	"そういえば『春の花が咲くころ、最後の門が開く』って聞いたよ",
	"守り手の顔をよく見てごらん。何か分かるかもね",
	"おまもりってのはね、願う気持ちが大事なんだよ",
	"昔のお客さんが、文字と文字をくっつけたら大変なものが生まれたって…",
	"基地がいっぱいなら、文字を売るのも手だよ",
}
task.spawn(function()
	local lineIndex = 0
	while true do
		task.wait(38)
		lineIndex = lineIndex % #CLERK_LINES + 1
		local line = CLERK_LINES[lineIndex]
		if shopkeeperLabel then
			shopkeeperLabel.Text = "「" .. line .. "」"
		end
		-- お店の近くにいる人にだけ聞こえる
		for _, player in ipairs(Players:GetPlayers()) do
			local character = player.Character
			local root = character
				and character:FindFirstChild("HumanoidRootPart")
			if root and (root.Position - Vector3.new(-45, 0, 100)).Magnitude < 45 then
				announce(player, "おじさん：「" .. line .. "」")
			end
		end
		task.wait(12)
		if shopkeeperLabel then
			shopkeeperLabel.Text = ""
		end
	end
end)

-- ===== ランニングマシンで鍛える =====
local function trainingPopup(player, text)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local part = Instance.new("Part")
	part.Size = Vector3.new(1, 1, 1)
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.Position = root.Position + Vector3.new(0, 4.5, 0)
	part.Parent = world
	local label = makeLabel(part, text, 0, 24)
	label.TextColor3 = Color3.fromRGB(255, 240, 150)
	task.spawn(function()
		for _ = 1, 10 do
			task.wait(0.08)
			part.Position = part.Position + Vector3.new(0, 0.25, 0)
		end
		part:Destroy()
	end)
end

local function getRunTrack(player, character)
	local state = playerState[player]
	if not state then
		return nil
	end
	if state.runTrack and state.runCharacter == character then
		return state.runTrack
	end
	state.runTrack = nil
	state.runCharacter = character
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return nil
	end
	local animation = Instance.new("Animation")
	animation.AnimationId = "rbxassetid://507767714" -- デフォルトの走り
	local ok, track = pcall(function()
		return animator:LoadAnimation(animation)
	end)
	if ok and track then
		track.Looped = true
		track.Priority = Enum.AnimationPriority.Action
		state.runTrack = track
	end
	return state.runTrack
end

task.spawn(function()
	local elapsed = 0
	while true do
		local deltaTime = task.wait(0.1)
		elapsed = elapsed + deltaTime

		-- どのマシンに誰が乗っているか調べる
		for _, base in ipairs(bases) do
			base.treadmill.runner = nil
		end
		for _, player in ipairs(Players:GetPlayers()) do
			local state = playerState[player]
			local character = player.Character
			local root = character
				and character:FindFirstChild("HumanoidRootPart")
			local humanoid = character
				and character:FindFirstChildOfClass("Humanoid")
			if state and root and humanoid then
				local onTreadmill = nil
				for _, base in ipairs(bases) do
					local treadmill = base.treadmill
					if root.Position.X > -12.5 and root.Position.X < -0.5
						and math.abs(root.Position.Z - treadmill.centerZ) < 2.8
						and root.Position.Y > 0.5
						and root.Position.Y < 7 then
						onTreadmill = treadmill
						treadmill.runner = player
						break
					end
				end

				if onTreadmill then
					local multiplier = MACHINE_MULT[state.machine]
					local beforeLevel = math.floor(
						state.training / POINTS_PER_LEVEL)
					state.training = state.training
						+ deltaTime * multiplier
					state.popupAcc = state.popupAcc
						+ deltaTime * multiplier
					local afterLevel = math.floor(
						state.training / POINTS_PER_LEVEL)
					if afterLevel > beforeLevel then
						applySpeed(player)
						trainingPopup(player, "🏃 速さLv" .. afterLevel .. "！")
					elseif state.popupAcc >= multiplier * 2 then
						trainingPopup(player,
							"+" .. math.floor(state.popupAcc) .. "点")
						state.popupAcc = 0
					end
					-- 止まって乗っていたら、モニターを向いて走る動き
					if humanoid.MoveDirection.Magnitude < 0.1 then
						root.CFrame = CFrame.lookAt(root.Position,
							root.Position + Vector3.new(10, 0, 0))
						local track = getRunTrack(player, character)
						if track then
							if not track.IsPlaying then
								track:Play()
							end
							track:AdjustSpeed(0.8 + multiplier * 0.15)
						end
					else
						local track = getRunTrack(player, character)
						if track and track.IsPlaying then
							track:Stop()
						end
					end
					state.onTreadmill = true
				else
					if state.onTreadmill then
						state.onTreadmill = false
						state.popupAcc = 0
						local track = getRunTrack(player, character)
						if track and track.IsPlaying then
							track:Stop()
						end
					end
				end
			end
		end

		-- ベルトのラインを流す（マシンLvと走っている人で速さが変わる）
		for _, base in ipairs(bases) do
			local treadmill = base.treadmill
			local ownerState = base.owner and playerState[base.owner]
			local multiplier = ownerState
				and MACHINE_MULT[ownerState.machine] or 1
			local beltSpeed = 3 + multiplier * 2
				+ (treadmill.runner and 6 or 0)
			for _, stripe in ipairs(treadmill.stripes) do
				local x = stripe.Position.X - beltSpeed * deltaTime
				if x < -12.5 then
					x = x + 12
				end
				stripe.Position = Vector3.new(x, stripe.Position.Y,
					stripe.Position.Z)
			end
		end
	end
end)

-- ===== プレイヤーが入る・出る =====
Players.PlayerAdded:Connect(function(player)
	playerState[player] = {
		training = 0, shoe = 0, machine = 1, expand = 0,
		omamori = 0, pity = 0, pendingEggs = {},
		discovered = {}, discoveredCount = 0,
		onTreadmill = false, inRiver = false, popupAcc = 0, prevX = nil,
		runTrack = nil, runCharacter = nil,
	}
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
	local found = Instance.new("IntValue")
	found.Name = "発見"
	found.Value = 0
	found.Parent = leaderstats

	for i, base in ipairs(bases) do
		if not base.owner then
			base.owner = player
			playerBase[player] = i
			updateMachineLabels(base)
			break
		end
	end

	player.CharacterAdded:Connect(function(character)
		local state = playerState[player]
		if state then
			state.runTrack = nil
			state.runCharacter = nil
			state.onTreadmill = false
		end
		applySpeed(player)
		local humanoid = character:WaitForChild("Humanoid")
		humanoid.Died:Connect(function()
			endCarry(player, false)
		end)
		local baseIndex = playerBase[player]
		if baseIndex then
			local root = character:WaitForChild("HumanoidRootPart")
			root.CFrame = CFrame.lookAt(
				bases[baseIndex].center + Vector3.new(21, 4, 7),
				bases[baseIndex].center + Vector3.new(100, 4, 7))
		end
	end)

	task.delay(1.5, function()
		if player.Parent then
			announce(player,
				"🥚 卵を盗んで逃げよう！文字を集めたら組み合わせ台で実験だよ")
		end
	end)
end)

Players.PlayerRemoving:Connect(function(player)
	endCarry(player, false)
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
		applyExpansionVisual(base, 0) -- 次の人のために元に戻す
		updateMachineLabels(base)
	end
	playerState[player] = nil
end)
