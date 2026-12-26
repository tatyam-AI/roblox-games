-- 文字を盗め！ v5（サーバー側）
-- 置き場所: ServerScriptService に Script を作って、この中身を貼る
-- フィールドの巣から卵を盗んで、追ってくる守り手から逃げ切ろう。
-- v5の新要素: 全文字が本物の立体文字（失敗時は板文字に戻る）
-- v4の要素:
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
local function makeBoardBody(slot, char, reading, income, color, glow, sizeTier)
	-- 板を3枚重ねて厚みと縁取りを出し、立体っぽく見せる
	local tier = SIZE_TIERS[sizeTier or 1]
	local scale = tier.scale
	local charCount = utf8.len(char) or 1
	local width = math.min(10, (3 + charCount * 2) * scale)
	local height = 6 * scale
	local center = slot.pad.Position + Vector3.new(0, height / 2 + 0.3, 0)
	local model = Instance.new("Model")
	model.Name = "Kanji_" .. char
	model:SetAttribute("BoardFallback", true)
	model.Parent = world
	local dark = Color3.new(color.R * 0.55, color.G * 0.55, color.B * 0.6)
	local light = Color3.new(
		math.min(1, color.R * 1.15 + 0.08),
		math.min(1, color.G * 1.15 + 0.08),
		math.min(1, color.B * 1.15 + 0.08))
	local layers = {
		{ size = Vector3.new(width + 0.7, height + 0.7, 0.5),
			offset = -0.55, color = dark, face = Enum.NormalId.Front },
		{ size = Vector3.new(width, height, 0.7),
			offset = 0, color = color, face = nil },
		{ size = Vector3.new(width - 0.5, height - 0.5, 0.5),
			offset = 0.55, color = light, face = Enum.NormalId.Back },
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
			local luminance = 0.299 * layer.color.R
				+ 0.587 * layer.color.G + 0.114 * layer.color.B
			text.TextColor3 = luminance > 0.55
				and Color3.fromRGB(35, 35, 55)
				or Color3.fromRGB(255, 255, 255)
			text.TextStrokeColor3 = luminance > 0.55
				and Color3.fromRGB(255, 255, 255)
				or Color3.fromRGB(35, 35, 55)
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


-- ===== 立体文字（v5）=====
-- 全108文字の輪郭データを圧縮して埋め込み、サーバー起動時に
-- EditableMeshで立体文字を作ってテンプレート化する。
-- Mesh / Image APIsが無効な環境では失敗をログに残し、板文字に戻る。
local AssetService = game:GetService("AssetService")
local EncodingService = game:GetService("EncodingService")
local GLYPH_DATA_B64 = [[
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
MzmflMbH37iA7lxfJrOWC3hsvSzDdK5ebkjZl4fRBkJ1nCbCK1ibn+tgVIie2GFxx7COnVRhZomSFnT6+r74gKOXEd6syS+GRor4
GJJjMAUD+zTkvWmTDr44cbKESBohoqOw8IUGB5bey2HjaUoOZQ4tKZ+3tHuYhTFFzlpCOmW3QNopIGAiucOnhEkP/B8d40wUhSOg
ksB6Ly3lBEGMRtRzYGhzT0qQ772NnvHgFfQeh3bJW3ydepenkzv8Ve4bms+vahLfoUkoAvcNzUcRNAkS3gXBEmZAis8oq1ahY5kw
oliAhzGIpNpZpGtSPWKfj1lZH5WVx7nhpf5GvvhfaevTgLLKSMrqf42LZSgPKqJKJFFGjlpb+Wk2jipgDFbg1LLawdhi20RVeyp6
iXB4xVLKavvoilgih8VoaejECxpvadQPoOEFhHWOGGkwht3DzqH6d/gDdkN4AeXDmhwWB3ISncP7XIKrA/qbluGh+LClsZrm0S5a
iFPwA9HWWAnr4juGxF+YAVviwI7ARnoOh6HjDtrD4unRqJGfP35C/QHlhxGoTZvSkyZKnzjlJz3p6bBTpUrZR8+ePYd58mCqVGmQ
IDx4/PDZk3rylMk6d7QYGqZhQ8aOHDl1psRhI0bMnJQjxXBKxoEjBU6bNGG2eJEiJZcUGcLDRV+FbMHChQMUg3wqHDxokBTUW90C
UQLrYuPQvab8DaQKY6ddZLEwc1Ck262TgzbO7p3dkIPUW+yjdlFL9opB0k/8kFr2s8h6SiLaKj8pp8SjPSoojDd6Jd3OolFvr2k3
eCPlQTZOoQeJdB5E7fQQ9wEiWx71xMz6hFBPnn4kiRgxva3dOp8nRjgfYrPFmMf7bB33EXW1lUgKEG+JU1gIYXTAMQ7XxAXmNS3G
efI+PkJks5VH73pa/mi4rdNDVkl7WgytbN30iL3GtdRXm1BOTUnVNC6F1oYrx70xeJBG6DqFa0i5q1Ppi5aiUJiU1mEkiYJF/a/u
VomimzAdsagpLw2UymiTGfQEpYyURJxK4nIgisP/VIxj076PkHIeRR4fGcfR+oRwAwY2JQn+lYh4iSpgZLqj5ZRQg9Ac1YjyS2dJ
Ev1v7W25D/tLH8J92IsaNozzKPk6LADV4cK1/sCIhjPin1oUsxbTfLgB7+MjRKfxbLbydJqexpuYl/81CjfQS0WT3kB0DaQhNQhF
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
5A==
]]
local glyphTemplates = {} -- コードポイント -> {part, width, height}
local glyphMeshFailed = false
local glyphMeshReady = false
local glyphMeshError = nil
local upgradeBoardBodies = nil -- 後で定義（生成完了時に板文字を置き換える）
local glyphTemplateFolder = Instance.new("Folder")
glyphTemplateFolder.Name = "GlyphTemplates"
glyphTemplateFolder.Parent = game:GetService("ServerStorage")

local function decodeGlyphData()
	local cleaned = string.gsub(GLYPH_DATA_B64, "%s", "")
	local compressed = EncodingService:Base64Decode(buffer.fromstring(cleaned))
	local raw = EncodingService:DecompressBuffer(
		compressed, Enum.CompressionAlgorithm.Zstd)
	local offset = 0
	local count = buffer.readu16(raw, offset)
	offset = offset + (2)
	local data = {}
	for _ = 1, count do
		local codepoint = buffer.readu32(raw, offset)
		local pointCount = buffer.readu16(raw, offset + 4)
		local triCount = buffer.readu16(raw, offset + 6)
		offset = offset + (8)
		local points = {}
		local minX, maxX, minY, maxY = math.huge, -math.huge,
			math.huge, -math.huge
		for i = 1, pointCount do
			local x = buffer.readi16(raw, offset) / 1000
			local y = buffer.readi16(raw, offset + 2) / 1000
			offset = offset + (4)
			points[i] = { x, y }
			minX = math.min(minX, x)
			maxX = math.max(maxX, x)
			minY = math.min(minY, y)
			maxY = math.max(maxY, y)
		end
		local tris = {}
		for i = 1, triCount do
			tris[i] = {
				buffer.readu16(raw, offset) + 1,
				buffer.readu16(raw, offset + 2) + 1,
				buffer.readu16(raw, offset + 4) + 1,
			}
			offset = offset + (6)
		end
		data[codepoint] = {
			points = points, tris = tris,
			width = maxX - minX, height = maxY - minY,
		}
	end
	return data
end

local function buildGlyphTemplate(glyph)
	local editable = AssetService:CreateEditableMesh()
	if not editable then
		error("CreateEditableMesh returned nil (memory budget?)")
	end
	local halfDepth = 0.2
	local frontIds, backIds = {}, {}
	for i, point in ipairs(glyph.points) do
		frontIds[i] = editable:AddVertex(
			Vector3.new(point[1], point[2], halfDepth))
		backIds[i] = editable:AddVertex(
			Vector3.new(point[1], point[2], -halfDepth))
	end
	local directed = {}
	for _, tri in ipairs(glyph.tris) do
		local a, b, c = tri[1], tri[2], tri[3]
		editable:AddTriangle(frontIds[a], frontIds[b], frontIds[c])
		editable:AddTriangle(backIds[a], backIds[c], backIds[b])
		directed[a * 10000 + b] = true
		directed[b * 10000 + c] = true
		directed[c * 10000 + a] = true
	end
	-- 境界辺（逆向きの辺がない辺）に側面を張る。側面は専用頂点で
	-- フラットシェーディングにして、エッジをシャープに見せる
	for _, tri in ipairs(glyph.tris) do
		for _, edge in ipairs({ { tri[1], tri[2] }, { tri[2], tri[3] },
			{ tri[3], tri[1] } }) do
			local a, b = edge[1], edge[2]
			if not directed[b * 10000 + a] then
				local pa, pb = glyph.points[a], glyph.points[b]
				local fa = editable:AddVertex(
					Vector3.new(pa[1], pa[2], halfDepth))
				local ba = editable:AddVertex(
					Vector3.new(pa[1], pa[2], -halfDepth))
				local bb = editable:AddVertex(
					Vector3.new(pb[1], pb[2], -halfDepth))
				local fb = editable:AddVertex(
					Vector3.new(pb[1], pb[2], halfDepth))
				editable:AddTriangle(fa, ba, bb)
				editable:AddTriangle(fa, bb, fb)
			end
		end
	end
	editable:RemoveUnused()
	-- 静的Contentに焼いてからMeshPart化すると、他プレイヤーにも複製される
	local opaque = AssetService:CreateDataModelContentAsync(
		Content.fromObject(editable))
	local part = AssetService:CreateMeshPartAsync(opaque, {
		CollisionFidelity = Enum.CollisionFidelity.Box,
	})
	editable:Destroy()
	part.Name = "CharMesh"
	part.Anchored = true
	part.CanCollide = false
	part.DoubleSided = true
	part.Material = Enum.Material.SmoothPlastic
	part.Parent = glyphTemplateFolder
	return part
end

task.spawn(function()
	local ok, data = pcall(decodeGlyphData)
	if not ok then
		glyphMeshFailed = true
		glyphMeshError = tostring(data)
		warn("[文字を盗め] 立体文字データの復元に失敗。板文字で表示します: "
			.. tostring(data))
		return
	end
	local made = 0
	for codepoint, glyph in pairs(data) do
		local success, part = pcall(buildGlyphTemplate, glyph)
		if success and part then
			glyphTemplates[codepoint] = {
				part = part, width = glyph.width, height = glyph.height,
			}
			made = made + (1)
		else
			glyphMeshFailed = true
			glyphMeshError = tostring(part)
			warn("[文字を盗め] 立体文字の生成に失敗（Mesh / Image APIsが"
				.. "無効の可能性）。板文字で表示します: " .. tostring(part))
			break
		end
	end
	if glyphMeshFailed then
		for _, player in ipairs(Players:GetPlayers()) do
			announce(player, "⚠ 立体文字の生成に失敗（板文字で表示中）: "
				.. string.sub(tostring(glyphMeshError), 1, 120))
		end
	else
		glyphMeshReady = true
		print("[文字を盗め] 立体文字テンプレート生成完了: " .. made .. "文字")
		while not upgradeBoardBodies do
			task.wait(0.1)
		end
		upgradeBoardBodies()
	end
end)

local function makeMeshBody(slot, char, color, glow, sizeTier)
	if glyphMeshFailed then
		return nil
	end
	local glyphs = {}
	for _, codepoint in utf8.codes(char) do
		local template = glyphTemplates[codepoint]
		if not template then
			return nil -- 生成中、または未知の文字は板文字へ
		end
		table.insert(glyphs, template)
	end
	if #glyphs == 0 then
		return nil
	end
	local tier = SIZE_TIERS[sizeTier or 1]
	local glyphScale = 3 * tier.scale
	local spacing = 0.35
	local totalWidth = 0
	local maxHeight = 0
	for i, template in ipairs(glyphs) do
		totalWidth = totalWidth + (template.width + (i > 1 and spacing or 0))
		maxHeight = math.max(maxHeight, template.height)
	end
	local maxWidth = 11 * tier.scale
	if totalWidth * glyphScale > maxWidth then
		glyphScale = maxWidth / totalWidth
	end
	local model = Instance.new("Model")
	model.Name = "Kanji_" .. char
	model.Parent = world
	local centerY = slot.pad.Position.Y + maxHeight * glyphScale / 2 + 0.3
	local cursorX = slot.pad.Position.X - totalWidth * glyphScale / 2
	for _, template in ipairs(glyphs) do
		local part = template.part:Clone()
		part.DoubleSided = true
		part.Size = template.part.Size * glyphScale
		part.Color = color
		if glow then
			part.Material = Enum.Material.Neon
		end
		part.Position = Vector3.new(
			cursorX + template.width * glyphScale / 2,
			centerY, slot.pad.Position.Z)
		part.Parent = model
		cursorX = cursorX + ((template.width + spacing) * glyphScale)
	end
	if glow or (sizeTier or 1) >= 3 then
		local pointLight = Instance.new("PointLight")
		pointLight.Color = Color3.fromRGB(255, 220, 100)
		pointLight.Range = 16
		pointLight.Brightness = 2
		pointLight.Parent = model:GetChildren()[1]
	end
	model.PrimaryPart = model:GetChildren()[1]
	return model
end

local function makeCharBody(slot, char, reading, income, color, glow, sizeTier)
	local ok, body = pcall(makeMeshBody, slot, char, color, glow, sizeTier)
	if ok and body then
		return body
	end
	if not ok then
		warn("[文字を盗め] 立体文字の配置に失敗。板文字で表示します: "
			.. tostring(body))
	end
	return makeBoardBody(slot, char, reading, income, color, glow, sizeTier)
end

-- 生成完了前に置かれた板文字を、立体文字に置き換える
upgradeBoardBodies = function()
	for _, base in ipairs(bases) do
		for _, slot in ipairs(base.slots) do
			local pet = slot.pet
			if pet and pet.body and pet.char
				and pet.body:GetAttribute("BoardFallback") then
				local ok, body = pcall(makeMeshBody, slot, pet.char,
					pet.color or Color3.fromRGB(255, 255, 255),
					pet.glow, pet.sizeTier)
				if ok and body then
					pet.body:Destroy()
					pet.body = body
				end
			end
		end
	end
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
		body = body, hatched = true, color = color, glow = glow,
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
	task.delay(3, function()
		if glyphMeshFailed and player.Parent then
			announce(player, "⚠ 立体文字の生成に失敗（板文字で表示中）: "
				.. string.sub(tostring(glyphMeshError), 1, 120))
		end
	end)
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
