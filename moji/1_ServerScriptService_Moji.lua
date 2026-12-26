-- 文字を盗め！ v7（サーバー側）
-- v7の新要素: 文字をあげる・こうかんする
-- v6の要素: セーブ機能（DataStore）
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
local DataStoreService = game:GetService("DataStoreService")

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
local tradeRequestRemote = makeRemote("RemoteFunction", "TradeRequest")
local tradeOfferRemote = makeRemote("RemoteEvent", "TradeOffer")
local tradeRespondRemote = makeRemote("RemoteFunction", "TradeRespond")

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
-- 全108文字の輪郭データをBase64で埋め込み、サーバー起動時に
-- （圧縮なし: Zstdフレームに解凍後サイズが無いとRobloxの
--  DecompressBufferが失敗するため、確実な無圧縮にした）
-- EditableMeshで立体文字を作ってテンプレート化する。
-- Mesh / Image APIsが無効な環境では失敗をログに残し、板文字に戻る。
local AssetService = game:GetService("AssetService")
local EncodingService = game:GetService("EncodingService")
local GLYPH_DATA_B64 = [[
bABCMAAAUQBTAFv9zP+B/ywABwBMAP78U/+9/NH+mvxK/pX8Bv6O/Sz+oP2c/tX9Av8o/mb/lP6//6P+5/7A/hv+pP3w/aD8pv3R
/Dn9I/31/Gf93fyx/dX8V/7s/Pb+Kf0S/9P8AwAd/dP/uP1LACz+wQC+/i4Bbf+MATcA5ABs/S0ASf24AGz8ngGk/P4By/yXAiz9
BAOj/UcDKf5nA7r+awME/14Def84A+T/1QJtAEgC1gDVAQYB+wFyAfsArgHoADABPwApAYn/CwGY/8oBIAHkAYICEwKAAgcDJAHI
ArX/qgLo/40D1/6UA8b+pALl/akC8PzCAvb8zgGt/sEBmv65AA7+aACjAFoA3v3W/XUBpf2Y/8v+P/7i/eIB8P0LAhv+aQDj/ykA
ev9GAnn+zgEWAAUC7f8vAr7/TgKI/2ACTv9YAqr+ZgIR/wAAAQACAAEAAAADAAMABAAFAAMABQAGAAMABgAHAAMABwAIAAMACAAJ
AAMACQAKAAMACgALAAsADAANAA4ABwAGAA4ABgAPAA4ADwAQAA4AEAARAA4AEQASAA4AEgATAA4AEwAUAA4AFAAVABUAFgAXABUA
FwAYABUAGAAZABUAGQAaABUAGgAbABUAGwAcAB0AHgAfAB0AHwAgAB0AIAAhAB0AIQAiAB0AIgAjAB0AIwAkACQAJQAmACQAJgAn
ACQAJwAoACQAKAApACQAKQAqACQAKgArACsALAAtACsALQAuACsALgAvACsALwAwADEAMgAzADEAMwA0ADEANAA1ADEANQA2ADYA
NwA4ADYAOAA5ADoAOwA8ADoAPAA9AD4APwAAAD4AAAACAD4AAgBAAAEAAwALAAEACwANAEEADgAVAEIAHQAkADEANgA5ADEAOQA6
ADEAOgA9ADEAPQA+AEMAAQANAEQAQQAVAEUAQgAkADAAMQA+ADAAPgBAAA0ARAAVAA0AFQAcAEYARQAkACsAMABAACsAQABHACsA
RwBIACsASABDAEMADQAcAEkARgAkACsAQwAcACsAHABKACsASgBLACsASwBMACsATABNACsATQBOAE8ASQAkACQAKwBOACQATgBQ
ACQAUABPAEQwAAApACUAvP0CAtb9AgOS/AcDofx0Aq78kgDM/HT///yU/iD9N/5u/aX9m/1u/f79IP1q/vv8zf75/Bv/EP1B/yX9
rf+P/RUAQf5aAOT+iP/k/0L/Af8b/6/+8P5w/sL+TP7J/UUAqv5H/m3+WP47/oj+E/7U/vP9Ov98Au8BIQKQAvAB0gLlAHwCTgHn
AXsBkAHIAdMAHQKj/1kCJ/5uA5L+RAOi//EC0AAAAAEAAgAAAAIAAwAAAAMABAAAAAQABQAAAAUABgAAAAYABwAAAAcACAAAAAgA
CQAJAAoACwAJAAsADAAJAAwADQAJAA0ADgAJAA4ADwAJAA8AEAAJABAAEQARABIAEwARABMAFAARABQAFQARABUAFgAXAAAACQAJ
ABEAFgAJABYAGAAJABgAGQAJABkAGgAJABoAGwAJABsAHAAJABwAFwAdAB4AHwAdAB8AIAAdACAAIQAdACEAIgAdACIAIwAdACMA
JAAdACQAJQAdACUAJgAdACYAJwAdACcAKABGMAAALAAoAED/mv1M/nP94/5u/Pj/p/zqAAD9sgF4/QQCwP1KAg/+gQJm/qoCxf7C
Air/ywKX/8YC5v+hAnMAWwLmAPgBPwF6AXsB5wCaAVkAnAGn/40B5f0yATX9GQGF/e3/MP4tADP/dgDL/5IAcgCeAM4AlAA6AWkA
gQEgAK7/tf2jAcT/ngFT/4oBCv9oAcj+OwGM/rwAJf5sAPr9SwBPA2z+kgNC/pYCwP9jAvEBMQIbAjMDAAABAAIAAAACAAMAAAAD
AAQAAAAEAAUAAAAFAAYAAAAGAAcAAAAHAAgACAAJAAoACAAKAAsACAALAAwACAAMAA0ACAANAA4ACAAOAA8ACAAPABAACAAQABEA
EQASABMAEQATABQAEQAUABUAEQAVABYAEQAWABcAEQAXABgAEQAYABkAEQAZABoAEQAaABsAEQAbABwAEQAcAB0AHgAAAAgACAAR
AB0ACAAdAB8ACAAfACAACAAgACEACAAhACIACAAiACMACAAjACQACAAkACUACAAlAB4AJgAnACgAJgAoACkAJgApACoAJgAqACsA
SDAAACsAJwAiAT4AAQL2AGgBpAG/AIcBqv9yASP+YQE5/WcBUv1FAHb+ZgAOAIIANf2f/aT8Hf2c/W78UP5J/RL/Hf5l/2H+9v87
/lcAFv17AOD8xQCo/CsBivywAYH8hQKL/EsDofxcA7T9xgKd/RACkP2tAY/9bAGg/TkB0/3wALD+yAAB/6gAI/+BADr/IwBO/9H/
Yf6n/3D+EgBTA1/+kgM3/p4C8v9gApYBNQK4ASsDAAABAAIAAAACAAMAAAADAAQAAAAEAAUAAAAFAAYABgAHAAgABgAIAAkACgAL
AAwACgAMAA0ACgANAA4ACgAOAA8AEAARABIAEAASABMAEAATABQAEAAUABUAEAAVABYAEAAWABcAFwAYABkAFwAZABoAFwAaABsA
FwAbABwAHQAeAB8AHQAfACAAHQAgACEAHQAhACIAAAAGAAkAAAAJAAoAIwAQABcAIwAXABwAIwAcAB0AIwAdACIAIgAAAAoAIgAK
AA8AIgAPACQAIgAkACMAJQAmACcAJQAnACgAJQAoACkAJQApACoASjAAAE4ATABg/DL+YP0h/m39SP6Z/YL+NP7x/mD9/v1h/M79
jPxo/db8D/04/cj83P2D/Gn+d/zA/pH8Af/U/Cb/TP0u/7/9Jv9Q/44Alv2y/4z9EwB+/N4Akvx1Abb8+wHx/DMCFP2LAmX9yALE
/esCL/72Aqb+8QLs/skCaP+oAp3/TwL3/9oBOQBQAWIABAFsABcAZgAh/zkAJP9EAbUAhQGuAIkC+P9eAiz/PgJF/4kDI/6JAzH+
6wIw/iYClPwxApj8NQFE/SsBLv4vATD+6f96/Yj/Ev07/7385v6A/I3+ev3S/SwBvf04/s79pv2v/XAB3/3p/Zb9pgEL/iD+oP3N
AUL+4gGD/sn/dv9vAIn/BwGE/1IBcP/bAer+jwFP/74BIv/gAvgBnAGnAigB2wFgAi0BIgOoAKADfgEAAAEAAgAAAAIAAwAAAAMA
BAAFAAEAAAAFAAAABgAFAAYABwAFAAcACAAFAAgACQAFAAkACgAKAAsADAAKAAwADQAKAA0ADgAKAA4ADwAKAA8AEAARABIAEwAR
ABMAFAARABQAFQARABUAFgARABYAFwARABcAGAARABgAGQAZABoAGwAZABsAHAAZABwAHQAZAB0AHgAZAB4AHwAZAB8AIAAZACAA
IQAZACEAIgAiACMAJAAlACYAJwAlACcAKAAlACgAKQApACoAKwApACsALAApACwALQAtAC4ALwAtAC8AMAAtADAAMQAtADEAMgAy
ADMANAAyADQANQAyADUANgAyADYAAAAyAAAABAA3AAUACgA4ABEAGQAlACkALQAlAC0AMgAlADIABAAlAAQAOQA6ADcACgA7ADgA
GQAkACUAOQA8ADoACgA9ADsAGQA+ADwACgA+AAoAEAA/AD0AGQA5AD4AEABAAD8AGQAkADkAEAAkABAAQQAkAEEAQgAkAEIAQwAk
AEMARABFAEAAGQAiACQARAAiAEQARgAiAEYARwBHAEUAGQBHABkAIgBIAEkASgBIAEoASwBIAEsATABIAEwATQBLMAAAOQA1ACX9
sAE0/LABTfySAOv9ywCj/IT9Qvzw/FP9gvyx/Sv9Lv5M/pj+e/8A/+gASv+T/Wn+vf2X/qj8U/+N/N7/j/xCAKf8lgDZ/MUAC/3r
AEz9EwGz/TIBLv5dAYj/YwFPAFYB1gBHAQ0BGAFmAfgAiQGsALsBHQDeATb/2AGI/14DT/5+A0X+qgIj/sIBIv2A/oz/k/2I/Yj/
uf+e/eD/tf2w//AAAADkACgA0ABFAK4AVgB6AAAA2/1cAPz/UwBZ/y0AXP4tAxkBWwKZAmEBLgLPAYQBNQKxAIgC1f/CAhD/zAOL
/wAAAQACAAAAAgADAAQABQAGAAQABgAHAAQABwAIAAQACAAJAAQACQAKAAsADAANAAsADQAOAAsADgAPAAsADwAQAAsAEAARAAsA
EQASAAsAEgATABMAFAAVABMAFQAWABMAFgAXABMAFwAYABMAGAAZABMAGQAaABMAGgAbABMAGwAcABMAHAAdAB4AHwAgAB4AIAAh
AB4AIQAiACIAAAADACMABAAKACQACwATAB0AHgAiAB0AIgADACUAIwAKACYAJAATAAMAJQAKACcAJgATAB0AAwAKAB0ACgAoAB0A
KAApAB0AKQAqAB0AKgArAB0AKwAsAC0AJwATABMAHQAsABMALAAuABMALgAvABMALwAwABMAMAAtADEAMgAzADEAMwA0ADEANAA1
ADEANQA2ADEANgA3ADEANwA4AE0wAAA0ADAAU/6q/pz+K/+Y/V3/YP3c/j/9TP5E/cP9b/1K/cH97Pw3/qf8f/6O/Cb/bfxuAGX8
6AGL/PcBlf3WAHD9pf9o/f/+ff2L/q39W/7e/Uz++/1A/kL+xv75AAn9EgEY/RoA+P4MAKkAGAAfAT7/FgBX/wEAj/7zAUz+cwIN
/xQCeP+nATMA9wJ0AM0CbAH9ATgBPAEYAfkA2QHDAfsBewInAloCGAOPAeMCvAC+ApYAmwN7/3sDwP+rAo3+rgIv/csCPf3ZAbj+
wgEBAMYBRgABAQAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAABQAGAAAABgAHAAcACAAJAAcACQAKAAcACgALAAcACwAMAAcADAAN
AAcADQAOAAcADgAPAAcADwAQAAcAEAARAAcAEQASAAcAEgATAAcAEwAUAAcAFAAAABUAFgAXABUAFwAYABUAGAAZABoAGwAcABoA
HAAdABoAHQAeABoAHgAfABoAHwAgACAAIQAiACAAIgAjACAAIwAkACUAJgAnACUAJwAoACUAKAApACUAKQAqACoAKwAsACoALAAt
AC4ALwAwAC4AMAAxAC4AMQAyADMAFQAZADMAGQAaADMAGgAgADMAIAAkADMAJAAlADMAJQAqADMAKgAtAC0ALgAyAC0AMgAzAE8w
AAATABEAVP+TADUC3wI/AbcD6gBSA0wAuQIb/uIAu/1tAKX9JACz/dz/x/22/wv+Zv9hAFj9ZQFJ/FsCKf1XARL+Pv/Q/wz/CAAW
/1YAAv8nAAAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAABQAGAAAABgAHAAAABwAIAAAACAAJAAAACQAKAAsADAANAAsADQAOAAsA
DgAPAAsADwAQABEAAAAKAAoACwAQAAoAEAASAAoAEgARAFEwAAAuACoAAQDiAfr++AH6/u0AJwDjACkB5wD0/3f9cv8u/WQAbvwY
Afj8XAFA/cMB2/3mAS7+FALk/ikCsf8uAvIAZAMLAWYDHAIrAvYBKwIDAzYCkgMFAZIDHQEBAyUB5QFWAMX9GgFr/wQB8v7gAIn+
rAAs/tT9QAIi/m4D6/yNA6v8KwGa/JH/n/wN/7j8SP7e/Jf9Ef3o/Pr9//z2/WT9Af60/T3+pv6S/r3/D/4RAKr9Hf+k/fsAlv38
/wAAAQACAAAAAgADAAAAAwAEAAUABgAHAAUABwAIAAUACAAJAAUACQAKAAUACgALAAUACwAMAAwADQAOAA4ADwAQAA4AEAARABIA
EwAUABIAFAAVABIAFQAWABYAAAAEABcABQAMAAwADgARAAwAEQASAAwAEgAWAAwAFgAEAAwABAAYAAwAGAAZAAwAGQAaAAwAGgAb
AAwAGwAXABwAHQAeABwAHgAfABwAHwAgABwAIAAhABwAIQAiABwAIgAjACMAJAAlACMAJQAmACMAJgAnACMAJwAoACMAKAApACkA
KgArACwAHAAjACMAKQArACMAKwAtACMALQAsAFMwAAAfABsARv4e/2b+rP9S/cX/LP3u/i39Uf5W/df9ef2i/d39Sv1q/gr9v/7z
/Ij/2PxDANb8UgHj/AcC9vzUAhz90QJF/jgCIf6GAQf+NwDx/Wf/+P36/g/+RP63/qj+Mv5u/mD+6/4RA7X9JgO1/REC8v/6AVEC
EwJRAioDJQANAwAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAABQAGAAAABgAHAAcACAAJAAcACQAKAAcACgALAAcACwAMAAcADAAN
AAcADQAOAA4ADwAQAA4AEAARAA4AEQASAA4AEgATAA4AEwAUABUAAAAHAAcADgAUAAcAFAAWAAcAFgAXAAcAFwAVABgAGQAaABgA
GgAbABgAGwAcABwAHQAeABwAHgAYAE4wAAA9ADUAxf13/g7+9/4K/Sf/0vyo/rD8F/60/I794PwW/TP9uPyp/XP88f1a/Jj+Ovzg
/zL8WgFV/GkBYv1HADv9F/81/XD+Sv39/Xr9zf2q/b79yP2y/Q7+fP7FAHv83gCK/Ob/aP7Y/xkA5P+PAAr/iP8j/3P/Wv5lARj+
4wHY/oQBRf8ZAQAAaQJBAD8COQFvAQMBrgDiAGsApgGTAdwBcgHOAscAowIuAIsCBgBnA+3+SAMw/3gC/v16AqH8lQKw/KYBKv6P
AXP/kwG2/84AkwJSAu4BcANSAS4DqAGmAvYBDQKFA7kC1ALOAzsCiQOWAgMD5wJtAgAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAA
BQAGAAAABgAHAAcACAAJAAcACQAKAAcACgALAAcACwAMAAcADAANAAcADQAOAAcADgAPAAcADwAQAAcAEAARAAcAEQASAAcAEgAT
AAcAEwAUAAcAFAAAABUAFgAXABUAFwAYABUAGAAZABoAGwAcABoAHAAdABoAHQAeABoAHgAfABoAHwAgACAAIQAiACAAIgAjACAA
IwAkACUAJgAnACUAJwAoACUAKAApACkAKgArACkAKwAsAC0ALgAvAC0ALwAwAC0AMAAxADIAFQAZADIAGQAaADIAGgAgADIAIAAk
ADIAJAAlADIAJQApADIAKQAsACwALQAxACwAMQAyADMANAA1ADMANQA2ADMANgA3ADgAOQA6ADgAOgA7ADgAOwA8AFUwAAAsACgA
Uf7d/qb+hf+f/cL/Yv06/zf9m/4w/Tz+Nf3z/WH9c/21/Qv97f3g/Hf+nfwi/3T8g/9p/NUAbfwgApj8LwKg/QQBeP23/2/9CP+I
/Y/+wP1c/vj9TP4a/j/+av63/i4CAv1RAgb9RQHv/i4BhgA8AegAbwBMAcD/GQDZ/wQA+/4zArr+tQJ3/ygCLQCJAVoBTQJ7Af4C
pQHdAq4CDQJ3Ai4BTQLWAJcDu/91AygANAIAAAEAAgAAAAIAAwAAAAMABAAAAAQABQAAAAUABgAAAAYABwAAAAcACAAAAAgACQAJ
AAoACwAJAAsADAAJAAwADQAJAA0ADgAJAA4ADwAJAA8AEAAJABAAEQAJABEAEgAJABIAEwAJABMAFAAJABQAFQAJABUAFgAJABYA
AAAXABgAGQAXABkAGgAXABoAGwAbABwAHQAdAB4AHwAdAB8AIAAdACAAIQAdACEAIgAdACIAIwAjACQAJQAjACUAJgAjACYAJwAj
ACcAKAAoACkAKgAoACoAKwArABcAGwArABsAHQArAB0AIwArACMAKABXMAAAHgAcAFD+bQJs/oQDGv2IAyz9GAM1/YUCIP12/jL9
1P1I/Y/9jf0e/e/9y/xt/pX8tf6F/Ff/ePzL/378nACn/FEB8PzoAVD9YwK6/eYCW/4nAkL/qAGe/kIBP/7NAPH9RgC4/Tf+r/6t
/5r9Mf+X/cX+r/1y/uv9Qf5Q/gAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAABQAGAAAABgAHAAAABwAIAAAACAAJAAkACgALAAkA
CwAMAAkADAANAAkADQAOAAkADgAPAAkADwAQAAkAEAARAAkAEQASABIAEwAUABIAFAAVABIAFQAWABIAFgAXABgAAAAJAAkAEgAX
AAkAFwAZAAkAGQAaAAkAGgAbAAkAGwAcAAkAHAAdAAkAHQAYAFkwAAA3ADcAHv6q/xz/yf8y/wsAXP85ACD/gf8i/mz/QP4B/3X+
rP67/mv+C/9A/of/KP5//mn95f1D/cb+ZPyq/7v8WAAt/dYAsf0qAUH+WAHT/mYBfP9MARMAGgF+ABgBuwF3A7EBeQOoAhgBpgIp
AZwD+f+cAxIApAKH/JgCjfyaARQAuQEWACwBiv8vAVT/JgHv/gIBmv7HAHb+owBA/ksALf4ZAJP/UQDY/1QAFwA8AD4AFwBLAN//
Pf9K/+b/Mv4K/5z9SQCW/zkAX/9s/yT/g//e/af/Ev8NACn/5v8W/wAAAQACAAAAAgADAAQAAQAAAAQAAAAFAAQABQAGAAQABgAH
AAQABwAIAAQACAAJAAQACQAKAAsADAANAAsADQAOAAsADgAPAAsADwAQAAsAEAARABEAEgATABEAEwAUABEAFAAVABYAFwAYABYA
GAAZABkAGgAbABkAGwAcABkAHAAdABkAHQAeABkAHgAfABkAHwAgACAAIQAiACAAIgAjACAAIwAkACAAJAAlACAAJQAmACAAJgAn
ACAAJwAAACAAAAADACAAAwAoACAAKAApACAAKQAqACAAKgArACAAKwAsAC0ABAAKAC0ACgAuAC8ACwARABYAGQAgABYAIAAsABYA
LAAwABYAMAAxADIALQAuADMALwARABUAFgAxADQAMgAuAC4AMwARAC4AEQAVAC4AFQAxAC4AMQA1AC4ANQA2AC4ANgA0AFswAAAw
AC4AAf5eAVj8QQF2/DQA/v1pAAH+gP4M/t79Lf5i/W7+Cf3c/s78J/+6/O7/pfxBAaj8wwLE/M0C4v3cAcP9/ACy/RAAr/2g/7j9
Vf/O/Sj/8/0S/yv+Cf95/vAAjP8vAKj/KQC+/oABoP7AAar+4QG7/gYC5f4WAhD/KwKa/zwCzgCoA9gAqAPaAUACwQFRAlsDOAFb
A0YBtwJGAawBCf94AQ3/owIY/xwD8P0cAwD+cQIH/4YAQgG7ABoBkv8sAaP/AAABAAIAAAACAAMAAAADAAQAAAAEAAUAAAAFAAYA
AAAGAAcAAAAHAAgAAAAIAAkACQAKAAsACQALAAwACQAMAA0ACQANAA4ACQAOAA8ACQAPABAACQAQABEACQARABIACQASABMACQAT
ABQACQAUABUAFgAXABgAFgAYABkAFgAZABoAFgAaABsAFgAbABwAFgAcAB0AFgAdAB4AHwAgACEAHwAhACIAIgAjACQAIgAkACUA
IgAlACYAIgAmACcAKAApACoAKAAqACsAKAArAAAAAAAJABUAAAAVACwAAAAsAC0ALgAWAB4AHgAfACIAJwAoAAAAJwAAAC0ALwAu
AB4ALwAeACIAIgAnAC0AIgAtAC8AXTAAAC4ALADo/kIDBP5IAxD+OwJ8AGkCLv6NALz8YwDV/GX/VP+5/xr/eP/p/if/x/7M/rz+
jf7B/hn+1P7N/fT+if0g/039V/8Z/Zr/7PxCAKr8EwGH/A0ChPxGApf9swGT/QQBnf2EALb9PgDS/fD/Ev7S/07+wAHz/0QD7f9E
A+UAkgHWAM7/sgDNAVECZwK7AsEBfAMwAWEDLwBQAzT/UQHH/5n+1P/s/vj/Nv8vAHf/dwCr/8sA0f8oAef/AAABAAIAAAACAAMA
BAAFAAYABAAGAAcABwAIAAkABwAJAAoABwAKAAsABwALAAwABwAMAA0ABwANAA4ABwAOAA8ABwAPABAABwAQABEABwARABIAEgAT
ABQAEgAUABUAEgAVABYAEgAWABcAEgAXABgAEgAYABkAEgAZABoAEgAaABsAHAAdAB4AHAAeAB8AHAAfACAAIQAiACMAIQAjACQA
IQAkACUAIQAlAAAAIQAAAAMAIQADACYAIQAmAAQABwASABsABwAbACcABwAnACgABwAoACkABwApACoABwAqACsABwArACwABwAs
AC0ALQAcACAAIAAhAAQAIAAEAAcAIAAHAC0AWDAAACkAIwBO/i4CbP6DAxr9hwMs/QADM/1sAiD9df4k/SD+SP2P/Wb9U/25/fH8
Kf6t/LP+hvxV/3n8yf9//DUAj/z4AMn8ngEe/ScChP2UAvD95gJa/icCQ/+nAZ/+QQFA/swA8f1GALj9Nf6u/q3/mf0x/5b9xf6u
/XH+6v0//k/+TwGJAYoA2wLT/40COADsAZQANwFvAgUCowFOA+4A+gJXAV4CuAGsAQAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAA
BQAGAAAABgAHAAAABwAIAAAACAAJAAkACgALAAkACwAMAAkADAANAAkADQAOAAkADgAPAAkADwAQAAkAEAARAAkAEQASAAkAEgAT
ABMAFAAVABMAFQAWABMAFgAXABMAFwAYABkAAAAJAAkAEwAYAAkAGAAaAAkAGgAbAAkAGwAcAAkAHAAdAAkAHQAeAAkAHgAZAB8A
IAAhAB8AIQAiAB8AIgAjACQAJQAmACQAJgAnACQAJwAoAFwwAAA4ADIAtf0+AQ38IwEo/BYAs/1IALX9Yf7B/b/94f1E/SL+6fyQ
/q782/6a/KL/hfz1AIj8dwKm/IICxP2RAaL9sACR/cX/jv1U/5f9Cv+t/d3+0/3G/gz+vf5a/qUAbv/k/4X/3f+g/pkAif4yAYH+
dAGM/pUBnP7CAdr+3QF7/+8BrwBcA7oAXAO8AfMBoQEGAjoD7AA6A/oAmAL7AIwBvv5XAcH+hALM/vsCpP37ArT9UQK8/mYA9wCc
AM4Ac//gAIT/FwMUAqoCNAMbAgYDhgLkAfMDXgKCA3sD8wJPA2QDMAIAAAEAAgAAAAIAAwAAAAMABAAAAAQABQAAAAUABgAAAAYA
BwAAAAcACAAAAAgACQAJAAoACwAJAAsADAAJAAwADQAJAA0ADgAJAA4ADwAJAA8AEAAJABAAEQAJABEAEgAJABIAEwAJABMAFAAJ
ABQAFQAWABcAGAAWABgAGQAWABkAGgAWABoAGwAWABsAHAAWABwAHQAWAB0AHgAfACAAIQAfACEAIgAiACMAJAAiACQAJQAiACUA
JgAiACYAJwAoACkAKgAoACoAKwAoACsAAAAAAAkAFQAAABUALAAAACwALQAuABYAHgAeAB8AIgAnACgAAAAnAAAALQAvAC4AHgAv
AB4AIgAiACcALQAiAC0ALwAwADEAMgAwADIAMwA0ADUANgA0ADYANwBfMAAALgAoAJQAXP6vAOP+tv/9/pP/LP6U/7D9s/9W/fH/
C/1NANL8hgC9/A0Bn/wCApb8XAOz/GYDwP2IAp/91QGU/U4Bmf3mALT9ugDR/ZgACf7J/TYCovxFAqj8QAEx/jwB/Pye/Zr82/y+
/Xj8Gf5Q/ZH+pf73/vj/TP9RAeQAlgHkAJ0Chf9aAsL/bwOB/ogDgP7vAmj+PAKB/ev+8P0/ANEBCgE+APUAPgD9/wUBDwDTARQA
PAP7/0MD9wAAAAEAAgAAAAIAAwAAAAMABAAAAAQABQAAAAUABgAAAAYABwAAAAcACAAIAAkACgAIAAoACwAIAAsADAAIAAwADQAI
AA0ADgAIAA4ADwAIAA8AEAAIABAAEQAIABEAEgAIABIAAAATABQAFQATABUAFgAXABgAGQAXABkAGgAXABoAGwAXABsAHAAXABwA
HQAdAB4AHwAdAB8AIAAgACEAIgAgACIAIwAgACMAJAAkABMAFgAlABcAHQAlAB0AIAAgACQAFgAgABYAJgAgACYAJQAnACgAKQAn
ACkAKgAnACoAKwAnACsALAAnACwALQBhMAAAOwA5AKn9ZwLc/IIC3Px+AUf+awHM/cD/WP2p/k/+Uf6s/tT+I/80/7X/d/8hAJP/
lACi/wEBof9R/4D9bf6a/bb+jPz2/3v8CgGW/IEBs/zsAdv8SAIP/ZUCT/3SApr9/wLx/RsDVf4kA8X+IAMG//wCfP/dArH/iQIK
ABkCTQDXAWYAQgGCAO8AhgBnAH8A5f9nAGb/PgDn/gIARf9vAf4AlAGHAsoBgwLDAvkAggJ6/2ECtv94A47+hQON/gADd/5aAikA
f/3nAJv9fAGD/9IBSf8AAvn+CQK8/jkBtf3/AXT+5AE2/rkBAv5/Adf9AAABAAIAAAACAAMABAAFAAYABAAGAAcABAAHAAgABAAI
AAkABAAJAAoABAAKAAsABAALAAwADQAOAA8ADQAPABAADQAQABEADQARABIADQASABMADQATABQADQAUABUAFQAWABcAFQAXABgA
FQAYABkAFQAZABoAFQAaABsAFQAbABwAFQAcAB0AFQAdAB4AFQAeAB8AHwAgACEAHwAhACIAHwAiACMAHwAjACQAHwAkACUAJgAn
ACgAJgAoACkAJgApACoAJgAqACsAKwAsAC0AKwAtAC4AKwAuAC8ALwAAAAMAMAANABUAJQAmACsAJQArAC8AJQAvAAMAJQADAAQA
JQAEAAwAMQAwABUAHwAlAAwAHwAMADIAHwAyADMAHwAzADQAHwA0ADUANgAxABUAFQAfADUAFQA1ADcAFQA3ADgAFQA4ADkAFQA5
ADoAFQA6ADYAZDAAACwAKgBu/f8Ba/zAAeP8mgAJ/hMBIf91AeD/qQGTAMcBIAHIAYP/Yv5y/k7+7P43/UUAYP3eAIT9agGy/ecB
6v1WAiz+tQJ3/gQDyv5CAyb/cAOK/4sD9v+VA2oAjwPIAGADbQE5A7QB0AIrAo8CWwL5AaECTAHEAu4AyQL4/7AC+P53AosBsAHh
AYQBBQJnATwCIAFmAp8AdgCQ/l8CFwBFAsf/GgKA/+ABQf+YAQr/QwHa/gAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAABQAGAAAA
BgAHAAgACQAKAAgACgALAAgACwAMAAgADAANAAgADQAOAAgADgAPAAgADwAQAAgAEAARABEAEgATABEAEwAUABEAFAAVABEAFQAW
ABEAFgAXABEAFwAYABEAGAAZABEAGQAaABEAGgAbABsAHAAdABsAHQAeABsAHgAfABsAHwAAABsAAAAHABsABwAgABsAIAAhABsA
IQAiABsAIgAjABsAIwAkACUACAARABEAGwAkABEAJAAmABEAJgAnABEAJwAoABEAKAApABEAKQAqABEAKgArABEAKwAlAGYwAAAn
ACUAYf3KAqn8wgLF/KIBN/7fASoAGgLi/9kBm/+FAVr/HgEk/6gAAP8iAPP+kf/8/iT/FP/A/jv/Zf5v/xP+r//K/U4AUv0LAf78
cgHg/EoCwPytAuD9/wHz/V8BG/7UAFv+mgCF/j4A7v4gAC//DQB4/woACABnAiwCVwMzAlUDQANvASQDKACGAGAA/QCvAGkBEQHC
AYMBAgLfAR0CAAABAAIAAAACAAMAAAADAAQABAAFAAYABAAGAAcABAAHAAgABAAIAAkABAAJAAoABAAKAAsABAALAAwABAAMAA0A
BAANAA4ABAAOAA8ADwAQABEADwARABIADwASABMADwATABQADwAUABUADwAVABYADwAWABcADwAXABgADwAYABkADwAZABoADwAa
ABsADwAbABwAHQAeAB8AHQAfACAAHQAgAAAAHQAAAAQABAAPABwABAAcACEABAAhACIABAAiACMABAAjACQABAAkACUABAAlACYA
BAAmAB0AaDAAACgAJgDo/msCfP5yA3b9BwMg/ogBnP6TABD+HwDC/cv/hP1w/1j9Dv89/Wv+RP0V/lf9yv11/Yj9n/1P/RD+9fyk
/rn8Vf+Y/BwAjvwdAZX8/QGn/L4CwvzDAvH9JwLR/ToBsv3O/6X9Vf+y/fT+zP2r/vP9ev4m/mv+Rf5f/or+HQBkAJ0CsQEMAqQC
XAEvAoX/LAF0/vT+sP5V/wz/sf+D/wgAAAABAAIAAAACAAMAAAADAAQABAAFAAYABAAGAAcABAAHAAgABAAIAAkABAAJAAoABAAK
AAsABAALAAwABAAMAA0ABAANAA4ADgAPABAADgAQABEADgARABIADgASABMADgATABQADgAUABUADgAVABYADgAWABcADgAXABgA
DgAYABkADgAZABoADgAaABsADgAbABwADgAcAB0ADgAdAB4AHwAgACEAHwAhACIAHwAiACMAIwAAAAQABAAOAB4ABAAeACQABAAk
ACUABAAlACYABAAmACcABAAnAB8ABAAfACMAajAAAEYAQgBV/uz9Sf/T/VD/9v1v/yP+kv86/tj/T/5V/579Vv6D/Xb+I/2Q/vr8
2f62/Df/hvzk/2L8agBj/OEAevw7Aaf8ewHl/JIBCv2wAV39uQHP/T4Ccv3UAu78YQPP/ekCMf5+Anj+rgHc/qIB8wCbAPMAsgAd
/9v/Iv9e/wr/9/7b/sz+vf6J/nT+YP4c/hEAU/67AD7+uwAU/qoArv2DAHb9eP90/VkAXv2x/1n9/v9P/Wv/YQK2/4ADlf6eA4L+
8QJc/j8CdP03Aob8RgKY/FIBDP5MAdz8Ef9g/Gb+Xv3k/d79q/5Z/pD/xv6AAB//ZwGPALABhgCkArr9lQBS/dH/6AFAAQsDhACg
A2EBrQL0AZoBfgITAa4BAAABAAIAAAACAAMAAAADAAQAAAAEAAUABgABAAAABgAAAAcABgAHAAgABgAIAAkABgAJAAoABgAKAAsA
BgALAAwADAANAA4ADAAOAA8ADAAPABAADAAQABEADAARABIADAASABMAFAAVABYAFAAWABcAFAAXABgAFAAYABkAGQAaABsAGQAb
ABwAGQAcAB0AGQAdAB4AGQAeAB8AGQAfACAAGQAgACEAGQAhACIAGQAiAAAAGQAAAAUAGQAFACMAGQAjACQAGQAkACUAGQAlACYA
GQAmACcAKAAGAAwAEwAUABkAEwAZACcAEwAnACkAKgAoAAwADAATACkADAApACsADAArACoALAAtAC4ALAAuAC8ALAAvADAAMQAy
ADMAMQAzADQANQA2ADcANQA3ADgANQA4ADkANQA5ADoANQA6ADsAOwA8AD0AOwA9ACwAOwAsADAAOwAwADEAOwAxADQAOwA0AD4A
OwA+AD8AOwA/ADUAQABBAEIAQABCAEMAQABDAEQAQABEAEUAazAAACoAJAAYALH+LwA3/z7/T/8e/5H+Hv8J/jv/rP1V/4T9nv9A
/QYADv1GAPz82wDo/DkC7PxPAw39SQMp/m8CBP7DAfX9CQHz/ZEABP5EACj+HQBc/gj+YQJE/kUDHv1eA8L8kACx/FH/yvzE/QL9
ovz2/bP88/0d/QP+iv2U/m7/Ef7V/7P9//6s/cD/v/2NABQAqgKH/7gCh/+rAU0BmQEOA6sBDgO6AqkBowIAAAEAAgAAAAIAAwAA
AAMABAAAAAQABQAAAAUABgAAAAYABwAAAAcACAAIAAkACgAIAAoACwAIAAsADAAIAAwADQAIAA0ADgAIAA4ADwAIAA8AEAAIABAA
EQAIABEAEgAIABIAEwAIABMAAAAUABUAFgAUABYAFwAUABcAGAAUABgAGQAUABkAGgAaABsAHAAaABwAHQAaAB0AHgAaAB4AHwAa
AB8AIAAaACAAIQAaACEAIgAaACIAFAAjACQAJQAjACUAJgAjACYAJwAnACgAKQAnACkAIwBsMAAAYgBmAKn/8/2MAPT9mwAY/rsA
NP7qAEb+jgDK/bH/cP3T/yT9CADo/FAAvPyoAKL8PAGa/I8BqPz8AdX8VwIb/aACd/0zA9T80AOb/XID//3+AmD+HQMI/yYDvf8h
AxwA9gLGAKQCVgEyAscBpAEYAlQBNAKmAE4CygBdA6j/ZgOu/+MCpP85Ain/GAK3/usB7/12AZn9swKj/EwCLv3BANL8TQBD/pMA
oP7eAAr/HQGC/0wB4v5U/4z80f9W/EP/Pvzb/jD8Mv4h/WD+MP3S/lj9Sf+S/bv/6P0J/0n+Zf4y/Qv+O/zD/Vv8aP2M/CD9zPzs
/Bf9zfxq/cP8s/3L/Pr94vxA/gf9xv50/UH/B/54/1v+2f8Q/zgADgCGAHABDQLl/noBCv/UABD/dgD2/icAyP7S/2f+UwFD/s4B
Gf6hAKf9S/3n/cIAjv1h/dn98gCD/Zn92P0vAYf93P37/VYBlf2JAbr9Ov8nABAC9v76AF8BXgE3Aa8B+ADQAdAAAgJuABwC+P8f
AoD/AAABAAIAAAACAAMAAAADAAQABQABAAAABQAAAAYABQAGAAcABQAHAAgABQAIAAkABQAJAAoACgALAAwACgAMAA0ACgANAA4A
CgAOAA8ADwAQABEADwARABIADwASABMADwATABQADwAUABUADwAVABYADwAWABcADwAXABgADwAYABkAGQAaABsAGQAbABwAHAAd
AB4AHAAeAB8AHAAfACAAHAAgACEAHAAhACIAHAAiACMAIwAkACUAIwAlACYAIwAmACcAIwAnACgAIwAoACkAIwApACoAIwAqACsA
LAAoACcAJwAtAC4AJwAuAC8AJwAvADAAJwAwADEAJwAxADIAJwAyADMAJwAzADQANAA1ADYANwAxADAANwAwADgANwA4ADkANwA5
ADoANwA6ADsANwA7ADwANwA8AD0ANwA9AD4ANwA+AD8APwBAAEEAPwBBAEIAPwBCAEMAPwBDAEQAPwBEAEUAPwBFAEYARwBIAEkA
RwBJAEoARwBKAEsARwBLAEwARwBMAAAARwAAAAQARwAEAE0ARwBNAE4ATwAFAAoAGQAcACMAGQAjACsALAAnADQALAA0ADYAUAA3
AD8AUQBPAAoAUgBQAD8AUwBRAAoAUwAKAA8AVABSAD8AVQBTAA8AVgBUAD8AVwBVAA8ANgBWAD8ANgA/AEYAWABXAA8ALAA2AEYA
TgBYAA8AWQAsAEYARwBOAA8AKwBZAEYAWgBHAA8AGQArAEYAGQBGAFsAGQBbAFwAGQBcAF0AGQBdAF4AGQBeAF8AGQBfAGAAGQBg
AGEAYQBaAA8AYQAPABkAbTAAAE4ATgCF/yz+ZwAI/nQANv6YAFn+zQBu/m0A4v2G/8X9ov9k/db/Gf0gAOH8fAC9/OYArPyCAbH8
/gHY/GECH/2VAl39wAKn/VkDBv3hA+D9dgNK/gkDof4gA7f/EgOnAOcCQQGiAr4BdgLwAQwCPQLOAVUCQwFpAtgAXQJsADwCAQAK
Amn/qgHg/j0B4v5QAU7/8AEA/1QCLv9/A/v9iQME/tsC+/0qAgj9DwJR/A0CbPwAAev9MAEp/Z3/H/xF/sL8YP3N/eD+vv13/OD+
d/zI/gb+y/4EABMCH/90AUH/5ABC/3YALP/z/+j+0f/J/p//gP5AAXL+4QFB/osAuf3g/Z4AuwCg/YT/ugAcACgBtABtARUBfAH5
AJX9YQFwAaIBTQHWARQB/QHKABwCOwA+AZr9rgHk/XwBtf0AAAEAAgAAAAIAAwAAAAMABAAFAAEAAAAFAAAABgAFAAYABwAFAAcA
CAAFAAgACQAFAAkACgAFAAoACwALAAwADQALAA0ADgALAA4ADwALAA8AEAAQABEAEgAQABIAEwAQABMAFAAQABQAFQAQABUAFgAQ
ABYAFwAQABcAGAAQABgAGQAQABkAGgAQABoAGwAbABwAHQAbAB0AHgAbAB4AHwAbAB8AIAAbACAAIQAiACMAJAAkACUAJgAkACYA
JwAkACcAKAApACoAKwApACsALAAtAC4ALwAtAC8AMAAwADEAMgAwADIAMwAwADMANAA1ADYANwA1ADcAOAA1ADgAOQA1ADkAOgA1
ADoAOwA1ADsAAAA1AAAABAA1AAQAPAA1ADwAPQA+AAUACwAiACQAKAAiACgAKQAiACkALAAiACwAPwAiAD8ALQAiAC0AMABAAD4A
CwAhACIAMAAhADAANAAhADQAQQAhAEEAQgAhAEIAQwAhAEMARABFAEAACwBFAAsAEAAbACEARAAbAEQARgAbAEYARwAbAEcASAAb
AEgASQAbAEkASgBLAEUAEAAQABsASgAQAEoANQAQADUAPQAQAD0ATAAQAEwATQAQAE0ASwBuMAAAUgBSAHb8uv+G/RAApf2MAOL9
BwE8/nkBif10/4X8Ef+Y/MT+z/w9/vT8A/5K/ab9sP1r/ef9XP1Y/lz9w/6G/fX+qv1S/w7+qP+V/hcAnf9tAMcAtgA8AtIA8v3N
/739agDE/OkA3fzGASv9JQJf/XgCm/3BAt/9/gIr/jADfv5YA9f+dAM3/4oDCQCDA3oAcAPlAE8DSwEiA6kB6QIAAqUCTwJWApQC
/QHOApoB/QItASADuAA1AzoAPAO0/zQDNv8cA77+9AJO/r8C6P1+Aoz9MQI7/doB9/x6AcD8EwGY/KUAfvwxALL+2QFF/x8CnP0l
/0wBJv6Y/zYCt/3o/oQBSf7Z/bz+5AGd/gD+o/4MAs/+Pv6d/koCQf9//sf+XgKC/7/+Jf9qAsj//v64/2sCWQBg/wYBUgLcAB8C
TwH6AC0CcgH6AdQBrwEAAAEAAgAAAAIAAwAAAAMABAAFAAEAAAAFAAAABgAFAAYABwAFAAcACAAFAAgACQAFAAkACgAFAAoACwAF
AAsADAAMAA0ADgAMAA4ADwAMAA8AEAAMABAAEQAMABEAEgAMABIAEwAMABMAFAAVABYAFwAVABcAGAAVABgAGQAVABkAGgAVABoA
GwAVABsAHAAVABwAHQAVAB0AHgAVAB4AHwAfACAAIQAfACEAIgAfACIAIwAfACMAJAAfACQAJQAfACUAJgAfACYAJwAfACcAKAAf
ACgAKQAfACkAKgAqACsALAAqACwALQAqAC0ALgAqAC4ALwAqAC8AMAAqADAAMQAqADEAMgAqADIAMwAqADMANAAqADQANQA1ADYA
NwA1ADcAOAA1ADgAAAA1AAAABAA1AAQAOQA1ADkAOgA7AAUADAA8ABUAHwAqADUAOgAqADoAPQA+ADsADAA/ADwAHwBAAD4ADABB
AD8AHwBCAEAADABDAEEAHwBEAEIADABFAEMAHwBGAEQADABHAEUAHwBIAEYADABIAAwAFABJAEcAHwBKAEgAFABLAEkAHwBMAEoA
FABNAEsAHwBNAB8AKgA9AEwAFABOAE0AKgAqAD0AFAAqABQATwAqAE8AUAAqAFAAUQAqAFEATgBvMAAARQBDALb9OgL4/VQD1vxt
A4X80gBr/DP/cvxm/oX8r/2//JP8rf2m/Kj9Av2z/V/9Sv5T/8r9vP9s/eP+ZP2l/4D9zACU/vT9if8P/pD/Nf6i/1X+0/95/pD/
6P2X/r/9tP5i/ez+Fv0S//b8b//G/OP/qPxqAJ786wCp/FEByvyeAf781AFD/fUBl/0EAvb9BAMi/ZUD/v3CAqX+/QEN/+YBEAEs
AzQBLAM6AuYBCgL5AWsDzQBrA9sA8gLeAPcBzv/3Adv+CALb/g4B4AADAe4AU/8hAFj/4P9P/27/Lf89/xT/7P7V/rT+hv6i/lj+
GACN/lEAkv75AHr+sf+9/fkAVf7pAOz96f+i/cQAuP2eAKL9TQCW/QAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAABQAGAAAABgAH
AAcACAAJAAcACQAKAAcACgALAAcACwAMAAcADAANAAcADQAOAAcADgAPAAcADwAAABAAEQASABAAEgATABAAEwAUABUAEQAQABUA
EAAWABUAFgAXABUAFwAYABUAGAAZABUAGQAaABUAGgAbABUAGwAcABwAHQAeABwAHgAfABwAHwAgABwAIAAhABwAIQAiACIAIwAk
ACIAJAAlACIAJQAmACIAJgAnACcAKAApACcAKQAqACoAKwAsACoALAAtACoALQAuAC8AMAAxAC8AMQAyADMANAA1ADMANQA2ADMA
NgA3ADMANwA4ADMAOAA5ADMAOQA6ADMAOgAQADMAEAAUADMAFAA7ADMAOwA8ADMAPAA9AD4AFQAcACcAKgAuACcALgAvACcALwAy
ACcAMgAzACcAMwA9ACcAPQA/ACcAPwBAAEEAPgAcACIAJwBAACIAQABCACIAQgBDAEQAQQAcABwAIgBDABwAQwBEAHIwAABAAD4A
GP0AA2v8/gKA/OwBEf4fAmP9IAED/VUAy/x1/7/80P7W/CL+Fv2U/Xn9Jv34/dj8jP6p/C//mvy5/6P8MwC9/JwA6Pz2ACH9QgFn
/YABuP2xART+1gF3/vAB4v7/AVP/AQI+AHACkP/rAvb+lQPq/wcDgQDNAs0AcAJoARQCTALVAWYDywAdA/AArAIUAfEBNAGhADAB
DQAfAYf/AQEQ/9UAqf6dAFT+gf9UAuL/fQKU/2YDCf9CAxD+GQNXABD+BADe/aP/v/1S/zACNf+1/dX+vf1//tf9Nv4E/hj+Iv7q
/W7+2/2d/s79C//k/c7/+f7XAR3+fwBD/tAAm/5hAQAAAQACAAAAAgADAAMABAAFAAMABQAGAAMABgAHAAMABwAIAAMACAAJAAMA
CQAKAAoACwAMAAoADAANAAoADQAOAAoADgAPAAoADwAQAAoAEAARAAoAEQASAAoAEgATAAoAEwAUABQAFQAWABQAFgAXABQAFwAY
ABgAGQAaABgAGgAbABgAGwAcABgAHAAdABgAHQAeABgAHgAfABgAHwAgABgAIAAhABgAIQAiABgAIgAjABgAIwAkABgAJAAlABgA
JQAmABgAJgAnABgAJwAoABgAKAApACoAKwAsACoALAAtACoALQAuACoALgAAACoAAAADABQAGAApABQAKQAvABQALwAwABQAMAAx
ADIAKgADAAoAFAAxAAoAMQAzAAoAMwA0AAoANAA1AAoANQA2AAoANgA3AAoANwA4AAoAOAA5AAoAOQA6AAoAOgA7ADwAMgADAAMA
CgA7AAMAOwA9AAMAPQA+AAMAPgA/AAMAPwA8AHUwAAA0ACwAxf2w/df+qv43/nf/yf0L/0H9m/6u/DL+IPzc/b/8+fzCAov94gIb
/eADo/2gA0n+RwMD/+ECtv97AkcAmAHQ/94Bbv9BAsD+M/+Q/Vf+vP1//qf8Xf+M/D0Aj/zMALz8GQH0/DgBGf1lAXj9dQH1/WoB
Vv5MAbf+GgEa/38A6P9s/wABnv5UAGH/rv/k/xL/KACi/kYAWP7N/439UQAU/ksA5/05AMT9HgCp/UAA5QG8/4QBZgDrAJQB1gFV
AXoCggDqAjf/dAOc/rMCiP9OAgAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAABQAGAAAABgAHAAgACQAKAAgACgALAAgACwAMAAgA
DAANAAgADQAOAA4ADwAQAA4AEAARAA4AEQAIABIAEwAUABIAFAAVABIAFQAWABIAFgAXABIAFwAYABIAGAAZABIAGQAaABoAGwAc
ABoAHAAdABoAHQAeABoAHgAfABoAHwAgACAAIQAiACAAIgAjACAAIwAkACAAJAAlACYAEgAaABoAIAAlABoAJQAnABoAJwAoABoA
KAApABoAKQAqABoAKgAmACsALAAtACsALQAuACsALgAvACsALwAwACsAMAAxADEAMgAzADEAMwArAHgwAAAVABMAmPwBADD8qf8x
/aP+tf1q//j+GwEw/1EBp/8hAW4B/v5aAvj99wJZ/dADVf48AuL/HABBAqz/kgJk/6cCQP+nAvj+lAKM/kgC/PxoAHX/TgFY/1kB
AAABAAIAAAACAAMAAAADAAQAAAAEAAUABgAHAAgABgAIAAkABgAJAAoABgAKAAsABgALAAwABgAMAA0ABgANAA4ABgAOAA8ABgAP
ABAABgAQABEAEgAAAAUAEwAGABEAEQASAAUAEQAFABQAEQAUABMAezAAAEoASACv/iD+mv/z/Z//Jv67/0/+2/9j/h0Adv6l/9P9
sP69/c7+YP0I/xb9Lf/4/Ib/y/wpAKn84ACx/EIBzvxqAeP8qgEa/cEBOv3fAYb96QHz/XwCi/0FAw79jQPz/SgDSP7AAo/+PwLU
/t0B/P7QATcAMQNSADEDRgHOASQBzgEsAgUDRgIFAy8DlAELA9v/BwMd/xEDHf8oAtoAIgLaABkB/v4mAf7+NADcAC4A5QA2/1wA
P//Z/zP/bf8R/xn/3f7c/pr+x/50/lQAef7tAGT+yP+u/eQA8P0TAJT9YQCS/ccAvP2mAKT9u/07Av79VQPa/G4DivzSAHP8Mv+F
/On9nfxC/cX8kvy2/aX8sv0I/cX9e/1U/lL/1P27/3P93P5s/aT/hv3MAAAAAQACAAAAAgADAAAAAwAEAAAABAAFAAYAAQAAAAYA
AAAHAAYABwAIAAYACAAJAAYACQAKAAYACgALAAYACwAMAAwADQAOAAwADgAPAAwADwAQAAwAEAARAAwAEQASAAwAEgATABQAFQAW
ABQAFgAXABQAFwAYABQAGAAZABQAGQAaABsAHAAdABsAHQAeAB8AIAAhAB8AIQAiAB8AIgAjAB8AIwAkAB8AJAAlAB8AJQAmAB8A
JgAnACcAKAApACcAKQAqACcAKgArACsALAAtACsALQAuACsALgAvACsALwAwACsAMAAxACsAMQAAACsAAAAFACsABQAyACsAMgAz
ADQABgAMABMAFAAaAB4AHwAnAB4AJwArAB4AKwAzAB4AMwA1ADYANAAMAAwAEwAaABsAHgA1ADcANgAMABoAGwA1ABoANQA4ADkA
NwAMAAwAGgA4AAwAOAA5ADoAOwA8ADoAPAA9ADoAPQA+ADoAPgA/ADoAPwBAADoAQABBAEEAQgBDAEEAQwBEAEEARABFAEEARQBG
AEEARgBHAEEARwBIAEEASABJAEEASQA6AH4wAABAAEAAEv3N/RL+7v0g/g7+Yf5D/hf+t/0h/Wb9TP0P/W396/zD/a/8+P2Y/Hj+
efwT/278yP+H/CQAsPxKAMr8gwAK/a4AgP2uAPn9cwGL/VYC1fzuAsH9WgIv/soBhf4hAdP+ogD+/pMA+P+9AiIAvQIZAY8A5wCP
AL8BpALuAaYC3wKYAboCkwCmAqIAkgOG/5IDk/+eAnX+qAI6/cwCQP3dAXP+vwGR/7cBZv7mADD9BgEy/Q8AYP75/5P/8/+b/zD/
y/4z/0D+HP/M/e/+c/2v/jb9X/4i/TL+1P5d/qT/T/4p/pf9j//fAEj+fv2g/8D9jf5l/e3+XP2C/4j9Tv9o/QAAAQACAAAAAgAD
AAQAAQAAAAQAAAAFAAQABQAGAAQABgAHAAQABwAIAAQACAAJAAQACQAKAAoACwAMAAoADAANAAoADQAOAAoADgAPAAoADwAQAAoA
EAARABIAEwAUABIAFAAVABIAFQAWABIAFgAXABIAFwAYABkAGgAbABkAGwAcAB0AHgAfAB0AHwAgAB0AIAAhACEAIgAjACEAIwAk
ACUAJgAnACUAJwAoACUAKAApACoAKwAsACoALAAtACoALQAuAC8AMAAxAC8AMQAyAC8AMgAzAC8AMwA0AC8ANAA1AC8ANQAAAC8A
AAADAC8AAwA2AC8ANgA3ADgABAAKABEAEgAYABEAGAAZAB0AIQAkAB0AJAAlAB0AJQApAB0AKQA5ADkAKgAuADkALgAvADkALwA3
ADoAOAAKABwAHQA5ABwAOQA3ABwANwA7ADwAOgAKABkAHAA7AD0APAAKABEAGQA7ABEAOwA+ABEAPgA/AD8APQAKAD8ACgARAH8w
AAA/AD8ARvxn/jn9wv5E/QT/ZP1F/5j9gv9F/Yj+bvzk/b78hf0u/VD9qf1H/SX+ZP10/pb9zv7+/TD/t/67//f/KACG/Zj/Pf12
AIf8MwH8/MgBgf05Ahf+jALA/kADLf66A1H/2QLd/wEDYgHuAYEB8gHuAOgBVQAOAaUAIADcAAABtQI6AfcCkgB5AyoAXwNX/1ED
Sv5JA5z9VAOm/UUCuf9mAhH/6gBK/s4AnP2RAAz9NQCg/MD/W/w2/0n86v7g/bb/cP7u/6j++f9l/WX+0gAE/tUAagJE/hz//v2i
/pH9Wf5KAY3+2v14/rj9YP6EAez+rQFM/0AA3f/AALf/AAABAAIAAAACAAMAAAADAAQABQABAAAABQAAAAYABQAGAAcABQAHAAgA
BQAIAAkABQAJAAoACgALAAwACgAMAA0ACgANAA4ADwAQABEADwARABIADwASABMADwATABQADwAUABUAFQAWABcAFQAXABgAFQAY
ABkAFQAZABoAFQAaABsAFQAbABwAFQAcAB0AFQAdAB4AHwAgACEAHwAhACIAHwAiACMAHwAjACQAHwAkACUAHwAlACYAHwAmACcA
HwAnACgAKAApACoAKAAqACsAKAArACwAKAAsAC0AKAAtAC4AKAAuAAAAKAAAAAQAKAAEAC8AKAAvADAAKAAwADEAMgAFAAoAMwAP
ABUANAAfACgANAAoADEANAAxADUANAA1ADYANwAyAAoAOAAzABUAHgA0ADYAHgA2ADkAOgA3AAoAOwA4ABUAOQA6AAoAOQAKAA4A
PAA7ABUAPAAVAB4AHgA5AA4AHgAOAD0AHgA9AD4AHgA+ADwAgDAAAFgAVgB3/Ab/UP1Z/1z9rv98/e7/Wv0b/478mv65/Eb+8/wJ
/jj94f2C/c79yv3O/c79Wf3i/RL99f3y/Dj+ufyq/o78WP93/Mj/dPyUAHz8NQGN/JABovz7Acr8SwL7/IMCNf2oAnj9vQLH/coC
XP7LAhb/pwFu/7UB5v63AVD+nwH3/XUBxP02AaD9vQCD/RIAc/1x/3b9J/+B/c7+Tv4W/9P+N/9v/zn/xv8v/xQA/f6FAP3+mAG3
/68BdADTAXQAzwK3/6MC/f6GAgL/IQMS/4wD7P2MA/z9IwMB/nMCPP14AnD8jgJ+/JgBAf6IAQH++QCM/eoALv2/AOD8fACm/CUA
kPzz/3f8g/+s/RgA5/0nABD+HgA3/vj/R/7L/3P97v73/pT93P6v/c/+0f2m/cz+Sf6I/z3+N/8r/gr/Av7a/tv9yv7oAugBGwKZ
AtMBywIjAR0C/QFeAdQCeQCQAzoBAAABAAIAAAACAAMABAABAAAABAAAAAUABAAFAAYABAAGAAcABAAHAAgABAAIAAkABAAJAAoA
CgALAAwACgAMAA0ACgANAA4ACgAOAA8ACgAPABAACgAQABEACgARABIACgASABMACgATABQACgAUABUAFQAWABcAFQAXABgAFQAY
ABkAFQAZABoAFQAaABsAFQAbABwAFQAcAB0AFQAdAB4AFQAeAB8AFQAfACAAFQAgACEAFQAhACIAFQAiACMAFQAjACQAFQAkACUA
JgAnACgAJgAoACkAJgApACoAJgAqACsAJgArACwALAAtAC4ALAAuAC8ALAAvADAALAAwADEAMgAzADQAMgA0ADUAMgA1ADYANwA4
ADkANwA5ADoAOwA8AD0AOwA9AD4AOwA+AD8AOwA/AEAAOwBAAEEAOwBBAAAAOwAAAAMAOwADAEIAOwBCAEMAOwBDAEQAOwBEAEUA
OwBFAEYARwAEAAoACgAVACUACgAlAEgACgBIAEkACgBJAEoACgBKACYAJgAsADEAJgAxADIAJgAyADYANgA3ADoAOgA7AEYASwBH
AAoASwAKACYAJgA2ADoAJgA6AEYAJgBGAEwAJgBMAE0AJgBNAE4AJgBOAE8AJgBPAFAAJgBQAEsAUQBSAFMAUQBTAFQAUQBUAFUA
UQBVAFYAUQBWAFcAgTAAAFEAUwBU/ewA1P7zAHL/PgEmAGgBHv86AAj9hQCy/Nv/jfxk/3n86/5t/cT+f/1K/7T90v8I/k8AZ/5x
/8v+vP6D/Vn+evxu/pL8+/3A/J79/fxY/Uf9KP2a/RD9EP4T/Vb+Jf26/lf9/P6I/WL/7P2q/5r9fgBC/goAwP5fAFP/qwD3/ygB
XAHIAJX9+P9y/ZkAfvxpAa/8xwHU/G8CNP30ArT9KQP//VMDU/5yA67+hQMR/4cD1v9kA3wARgPHAPUCTQHCAocBSALnAbcBLAJn
AUMCqgFmA4gAggN/AOwCZQBWAuz/SgJ2/zIC//4MAoj+2AE0/iEDIf3LAlf9TAKu/UcBpP0x/h8Bsf3S/34Aaf+l/8H9If6vAfz9
Cv4h/hYCXf5q/lf+PAKU/m0CC/+2ARwBAQLcADwCjAB4Akr/ZQIuAHoCxP8AAAEAAgAAAAIAAwAEAAEAAAAEAAAABQAFAAYABwAF
AAcACAAFAAgACQAFAAkACgAFAAoACwAFAAsADAAMAA0ADgAPAAkACAAPAAgAEAAPABAAEQAPABEAEgAPABIAEwAPABMAFAAPABQA
FQAPABUAFgAPABYAFwAXABgAGQAXABkAGgAaABsAHAAaABwAHQAaAB0AHgAaAB4AHwAaAB8AIAAhACIAIwAhACMAJAAhACQAJQAh
ACUAJgAhACYAJwAhACcAKAAhACgAKQApACoAKwApACsALAApACwALQApAC0ALgApAC4ALwApAC8AMAApADAAMQApADEAMgApADIA
MwAzADQANQAzADUANgAzADYANwAzADcAOAAzADgAOQAzADkAOgAzADoAOwA7ADwAPQA7AD0APgA7AD4APwA7AD8AAAA7AAAAAwAE
AAUADAAEAAwADgBAAA8AFwAXABoAIABBACEAKQAzADsAAwAzAAMAQgAzAEIAQwBDAAQADgBEAEAAFwBFAEEAKQAzAEMADgBGAEQA
FwBHAEUAKQBIAEYAFwBJAEcAKQAOAEgAFwAOABcAIABKAEkAKQAzAA4AIAAzACAASwAzAEsATAAzAEwATQBOAEoAKQApADMATQAp
AE0ATwApAE8AUAApAFAATgCCMAAAOgA4AGr9RQC+/HQAsPx1/2n9TP9D/jD/Nf53/jn+Cf5e/nv9pP4N/dL+4vxC/6D8y/97/GcA
bvzWAHP8nQGX/PUBtfyIAgj99QJ0/TkD+P1QA47+OgM5//cC3f+FAoYAXQFHALkB5f/pAaL/HAI8/y4C9/41ArD+KAJe/gECFP7A
Adb9P/8h/wYBNP8NAS4ANwAbAFj/FQB8/zMBFQFIAR4BQgKd/yQC2P+BA7D+kgOw/gQDnf4sArn9SgLq/HwC3vyLAaf9XQGA/j8B
XP4gADIBlf22AID9PgB//cP/nP2G/8H9Wv/2/Tn/Xv4AAAEAAgAAAAIAAwAAAAMABAAEAAUABgAEAAYABwAEAAcACAAEAAgACQAE
AAkACgAEAAoACwAEAAsADAAMAA0ADgAMAA4ADwAMAA8AEAAMABAAEQAMABEAEgAMABIAEwAMABMAFAAUABUAFgAUABYAFwAUABcA
GAAUABgAGQAUABkAGgAUABoAGwAUABsAHAAUABwAHQAUAB0AHgAUAB4AHwAgACEAIgAgACIAIwAgACMAJAAlACYAJwAlACcAKAAo
ACkAKgAoACoAKwAoACsALAAtAC4ALwAtAC8AMAAtADAAMQAyAAAABAAMABQAHwAMAB8AMwAMADMANAAMADQANQAMADUANgAMADYA
NwAMADcAOAAlACgALAAlACwALQAlAC0AMQAlADEAMgAlADIABAAEAAwAOAAEADgAOQAEADkAIAAEACAAJAAEACQAJQCEMAAANgA0
AAH9wQBU/IwA0PyB/0b+PAAC/1X+mP9Q/LgAnPz//7z+M/+vAPYA0/9kAAUAXgD9/vMA1P6hAcL+7wHG/noC5P63Av3+HwNE/2wD
o/+HA9z/qANcAKwDowCcAxgBbQOBASED2wG7AiACOgJMAqMBXAIQAU4CdAApAhoBowKEADED6v+wAyn/KgNKAB0C0P6IARr+8wIJ
/YoCff3fAeH9HwGZ/nj/cAG+/9MBxf9JACIBRgFmAZ0BbAHmAWYBJAJSAVYCNAF6Ag0BkQLfADEC6f+WAocAdQIqAAAAAQACAAAA
AgADAAQABQAGAAQABgAHAAQABwAIAAkACgALAAkACwAMAAkADAANAAkADQAOAAkADgAPAAkADwAQAAkAEAARABEAEgATABEAEwAU
ABEAFAAVABEAFQAWABEAFgAXABEAFwAYABEAGAAZABEAGQAaABoAGwAcABoAHAAdAB0AHgAfAB0AHwAgAB0AIAAhAB0AIQAiAB0A
IgAjACMAJAAlACMAJQAmACMAJgAnACcAAAADACgABAAIACkACQARABoAHQAjABoAIwAnABoAJwADAAMAKAAIACoAKQARABoAAwAI
ABoACAArABoAKwAsABoALAAtABoALQAuABoALgAvABoALwAwABoAMAAxABoAMQAyADMAKgARABEAGgAyABEAMgA0ABEANAA1ABEA
NQAzAIYwAABJAEkA4wDD/vwAV/8LARIAAgGsAY7+1f7V/oP+J/8+/oL/CP5P/7n9Ef9w/cf+L/1x/vX8bf9g/Mn/rvwXAAT9WABg
/Y0Aw/0gAcb9gwHW/dwB8f1zAkH+5AKz/g8D9v5IA47/VgPi/1YDjABHA9oADgNnAbMC3gE3AjsCnwF5Au0AkwLIAKADtP+aA+//
egJA/zwCoP7bARP+WQGf/bcA2P1yAv798ALg/AcD3fyWArP8CQGq/Ov/w/y0/vH82P3g/ff9y/2e/sv9CP/z/aL/LP4eAH7+lwBU
/1b/7f7x/1b+NP+AAef+tv3HAZT/Gv/0ATX/6P4EAWr/XQEEAJoB3v/t/joCp/8JAP7/+v91/20BlQGaAYIB5QFOAVICNwAwAuUA
SgKRAAAAAQACAAAAAgADAAAABAAFAAAABQAGAAAABgAHAAAABwAIAAAACAAJAAAACQAKAAoACwAMAAoADAANAAoADQAOAAoADgAP
AAoADwAQABAAEQASABAAEgATABAAEwAUABAAFAAVABAAFQAWABAAFgAXABAAFwAYABAAGAAZABkAGgAbABkAGwAcABkAHAAdABkA
HQAeABkAHgAfAB8AIAAhAB8AIQAiAB8AIgAjAB8AIwAkAB8AJAAlAB8AJQAmACcAKAApACcAKQAqACcAKgArACcAKwAsACcALAAt
AC0ALgAvAC0ALwAwAC0AMAAxAC0AMQAyAC0AMgAzAC0AMwA0ADUANgA3ADUANwAEADgAAAAKADgACgAQADkAJwAtADoANQAEADsA
OAAQADsAEAAZACYAOQAtACYALQA0ACYANAA8ACYAPAA9ACYAPQA+AD8AOgAEAD8ABAAAAD8AAAADAEAAOwAZAB8AJgA+AB8APgBB
AB8AQQBCAB8AQgA/AB8APwADAB8AAwBDAB8AQwBEAB8ARABFAEYAQAAZABkAHwBFABkARQBHABkARwBIABkASABGAIgwAAAzADMA
2Pz2/eb9A/7u/S3+Bv5R/kT+ev7v/dX96/x2/SL9FP1K/ez8rP2w/Cb+ivz6/nb8lf+E/AoAqvxeAOX8kwAw/bcAs/23ACv+uAGS
/YcC4fwoA9v9rQJB/hcCpP5qAfz+qgBC/5MAAwHlAiEB3QIbAukBBgKRAPsBpgCKA2n/igOA/5QCkf95/7j+e/9k/nH/1P1K/2X9
DP86/ef++/yQ/uf8X/7F/pX+mf+H/hn+ov09AeT9kv/j/WH+hP1y/6X9UP+K/eT+dv0h/3v9AAABAAIAAAACAAMAAAADAAQABQAB
AAAABQAAAAYABQAGAAcABQAHAAgABQAIAAkABQAJAAoABQAKAAsACwAMAA0ACwANAA4ACwAOAA8ACwAPABAACwAQABEAEgATABQA
EgAUABUAEgAVABYAEgAWABcAEgAXABgAGQAaABsAGQAbABwAGQAcAB0AHQAeAB8AHQAfACAAHQAgACEAIQAiACMAIQAjACQAIQAk
ACUAIQAlACYAIQAmACcAIQAnACgAIQAoAAAAIQAAAAQAIQAEACkAIQApACoAKwAFAAsALAASABgAGQAdACEAGQAhACoAGQAqAC0A
LgArAAsAEQAsABgAEQAYABkAEQAZAC0AEQAtAC8AEQAvADAAMQAuAAsACwARADAACwAwADIACwAyADEAiTAAADgANABB/vf/kP7i
AXf9CAJN/T4ADv2c/gD+X/4t/q7+cP4A/+v+YP99/6T/6P/B/1oAz//sAMn/of6F/Qr+lv1a/oP8Kf94/OD/e/yCAIz8DwGp/IgB
0vzuAQX9QQJC/YMCh/21AtT92AIn/usCgP7yAt3+4AJZ/60Cy/+HAv7/IwJWAKIBlwAFAboArAC+AAkAswBr/44A0/5QAFgBof+Q
AXf/twFC/84B5P6q/4D9xwGj/rIBaP6QATP+YAED/iMB2v3YALj9HACL/S4AJwOE/ogDQf6MAicAIgKNAeQBzAHkAgAAAQACAAAA
AgADAAAAAwAEAAAABAAFAAAABQAGAAAABgAHAAAABwAIAAAACAAJAAAACQAKAAAACgALAAAACwAMAA0ADgAPAA0ADwAQAA0AEAAR
AA0AEQASAA0AEgATAA0AEwAUAA0AFAAVAA0AFQAWABYAFwAYABYAGAAZABYAGQAaABYAGgAbABYAGwAcABYAHAAdABYAHQAeABYA
HgAfABYAHwAgACAAIQAiACAAIgAjACAAIwAkACAAJAAlACAAJQAAACAAAAAMACAADAAmACAAJgAnACAAJwAoACAAKAApACoADQAW
ABYAIAApABYAKQArABYAKwAsABYALAAtABYALQAuABYALgAvABYALwAwABYAMAAxABYAMQAqADIAMwA0ADIANAA1ADIANQA2ADIA
NgA3AIowAAA3ADUApv60Atf+iQO3/ZYDbv2AAHD9kv+H/br+if7L/n3+bf+F/vH/lP46AMf+zQAT/1YBOP+K/Vv+Xv36/mr8AACs
/HUA2vzgABH9QQFR/ZcBmv3hAe/9HwJO/lECt/51Ai3/iwKv/5ICPQCAAhUBagJ1ASgCGwLLAZwCWAH1AhcBEQPTACMDUQAlA7L/
9QJU/7wCAv91AoP+1AFA/5MBqP/0AeH/FgIcACsC+P/L/YQALwLQABICDwHYAUABggFhARIBlwAo/nUBOwBuAcP/WgFZ/zoB/P4O
Aav+2ABl/gAAAQACAAAAAgADAAAAAwAEAAAABAAFAAUABgAHAAUABwAIAAUACAAJAAUACQAKAAUACgALAAwADQAOAAwADgAPAAwA
DwAQAAwAEAARAAwAEQASAAwAEgATAAwAEwAUAAwAFAAVABUAFgAXABUAFwAYABUAGAAZABUAGQAaABUAGgAbABUAGwAcABUAHAAd
ABUAHQAeABUAHgAfAB8AIAAhAB8AIQAiAB8AIgAjAB8AIwAkAB8AJAAlACUAAAAFACUABQALACUACwAmACUAJgAnACUAJwAoACUA
KAApACoADAAVAB8AJQApAB8AKQArAB8AKwAsAB8ALAAtAB8ALQAuAB8ALgAvADAAKgAVABUAHwAvABUALwAxABUAMQAyABUAMgAz
ABUAMwA0ABUANAA1ABUANQA2ABUANgAwAIswAABMAEwAS/4W/kH/8v1D/x7+Yv9L/oz/Yf5O/9D9TP65/Vn+if2M/jX92v7x/EH/
vvy9/578SACT/DEBqPyVAcH8PgIO/b0Cef3sArj9KwNG/jsDlP47AzD/KgN3/+0C9//AAi8AUAKNAMUBzwAkAfIAzAD3AAUA4ACW
ASICagKyAuEBbQNCAVYDdQBMA5n+QwPa/U0D4/08Ao/+TQKLAGICxfxC/4T9ff5l/l3/2v6y/1f/8f9/Acz9ZgEs/jgBgv7OAOn+
bwAX/zkAJv+J/zD/+/4E/7D+z/54/oz+wv9q/vf/Yv4mAE7+aP+z/U0ALP54AOb9jQCJ/aT/k/3g/xkAeAAnAO8AHABYAf//sAHP
//T/hP3zAZD/HgJD/ykCGP8sAsr+GgJ0/vEBK/60Ae79hACI/QAAAQACAAAAAgADAAAAAwAEAAUAAQAAAAUAAAAGAAUABgAHAAUA
BwAIAAUACAAJAAUACQAKAAUACgALAAUACwAMAAwADQAOAAwADgAPAAwADwAQAAwAEAARAAwAEQASAAwAEgATAAwAEwAUABQAFQAW
ABQAFgAXABQAFwAYABQAGAAZABQAGQAaABQAGgAbABQAGwAcAB0AHgAfAB0AHwAgAB0AIAAhAB0AIQAiAB0AIgAjACMAJAAlACMA
JQAmACYAJwAoACYAKAApACYAKQAqACYAKgArACwALQAuACwALgAvACwALwAwACwAMAAxACwAMQAyACwAMgAzADMANAA1ADMANQAA
ADMAAAAEADMABAA2ADMANgA3ADMANwA4ADkABQAMAB0AIwAmACwAMwA4ACwAOAA6ACwAOgA7ACwAOwA8AD0AOQAMABwAHQAmABwA
JgArABwAKwA+ABwAPgA/ABwAPwBAABwAQABBABwAQQBCAEMAPQAMABQAHABCABQAQgBEABQARABFABQARQBGABQARgBHABQARwBI
ABQASABJABQASQBKAEsAQwAMAAwAFABKAAwASgAsAAwALAA8AAwAPABLAIwwAAA8ADoAFP0PAl78DQJ5/AAB9/0zATb9nf8r/EX+
0fxg/dr94P7L/Xf87f53/NT+Bv7W/uX/iQFfAE8Bpv5DAe/9TAGS/XYBI/2kAe383gHJ/CQCtvx0ArX8wgK//CsD4PyGAxH91QNP
/bMDd/5TAyX+4ALq/YoC4/1uAvP9VwIZ/lcCsv6NAnQAmAImAYQCoQFIAgQCCAIzArUBUgJOAV0C5QBQAnoAKwIOAPYBdP+QAev+
IgHv/lABWv/yAQz/VgI7/38DCP6JAxD+zAII/ioC7f2eAJD/nAAiAA0BrQBUAY4B4AAAAWMBhQELATwBWQFpATwBAAABAAIAAAAC
AAMABAAFAAYABAAGAAcABwAIAAkABwAJAAoABwAKAAsADAANAA4ADAAOAA8ADAAPABAADAAQABEADAARABIADAASABMADAATABQA
DAAUABUAFQAWABcAFQAXABgAFQAYABkAFQAZABoAFQAaABsAFQAbABwAFQAcAB0AFQAdAB4AHwAgACEAHwAhACIAHwAiACMAHwAj
ACQAHwAkACUAHwAlACYAJgAnACgAJgAoACkAJgApACoAJgAqACsALAAtAC4ALgAvADAALgAwADEALgAxADIAMgAAAAMAMwAEAAcA
MwAHAAsAMwALADQAMwA0ADUAMwA1ADYADAAVAB4ADAAeAB8ALAAuADIALAAyAAMALAADADMANwAMAB8ANwAfACYAKwAsADMAKwAz
ADYAKwA2ADgAOQA3ACYAJgArADgAJgA4ADoAJgA6ADsAJgA7ADkAjTAAADcANQCF/j8D2/1IA+D9NAKO/kcCigBgAi7/KAHG/Dj/
if1o/nD+P//r/pj/bv/e//z/DABHABkA0QAaADkBBwC1Acr/kP+g/YH+tv3L/qX8hP+b/C0AnvzFAK38TAHH/MIB7PwoAhv9fgJV
/cQCmP36AuT9IAM4/jcDlf46A0H/KwOF//ACAACTAmcAWAKSAM4B0wArAfUA0QD5AGIA8QAKAN4ABAJlAngCrALrAWUDYAFPA7oA
SAN0AKv91QC8/e8BkP8TAkr/dAH0/R8C+/4YArn+AwJ+/uABSf6wARv+AAABAAIAAAACAAMAAAADAAQABQAGAAcABQAHAAgABQAI
AAkABQAJAAoABQAKAAsABQALAAwABQAMAA0ABQANAA4ABQAOAA8AEAARABIAEAASABMAEAATABQAEAAUABUAEAAVABYAEAAWABcA
EAAXABgAEAAYABkAEAAZABoAGgAbABwAGgAcAB0AGgAdAB4AGgAeAB8AGgAfACAAGgAgACEAGgAhACIAGgAiACMAIwAkACUAIwAl
ACYAIwAmACcAKAApACoAKAAqACsAKAArACwAKAAsAAAAKAAAAAQAKAAEAAUALQAQABoAJwAoAAUAJwAFAA8ALgAtABoAIwAnAA8A
IwAPAC8AIwAvADAAMQAuABoAGgAjADAAGgAwADIAGgAyADMAGgAzADQAGgA0ADUAGgA1ADYAGgA2ADEAjzAAADsAOQAz/Q8CfPwN
Apf8AAEW/jMBVP2d/0r8Rf7w/GD9+P3g/ur9d/wL/3f88/4G/vT+6/8kAeT9JQCn/aMAqfySAen8+QET/agCev3wArf9LAP8/V4D
Rv6EA5j+sQNQ/7YDtv+xAwkAiAOeAGcD4AANA1EBmAKmAVUCxAHCAekBQwHsAa4A2AESAKoBdP9cAQn/FQEN/1ABef/yASv/VAJZ
/38DJv6JAy/+zAIm/ioCC/6eAHz/WQAMAK4ApQDkABAB9gCwAST+7AFM/kwCrf6pAewA/QHKAEACmABzAlcAbwLn/pICDQCdAr3/
mAJu/wAAAQACAAAAAgADAAQABQAGAAQABgAHAAcACAAJAAcACQAKAAcACgALAAwADQAOAAwADgAPAAwADwAQAAwAEAARAAwAEQAS
AAwAEgATAAwAEwAUAAwAFAAVABUAFgAXABUAFwAYABUAGAAZABUAGQAaABUAGgAbABUAGwAcABUAHAAdABUAHQAeAB4AHwAgAB4A
IAAhAB4AIQAiAB4AIgAjACQAJQAmACYAJwAoACYAKAApACYAKQAqACoAAAADACsABAAHACsABwALACsACwAsACsALAAtACsALQAu
ACsALgAvADAADAAVACQAJgAqACQAKgADACQAAwArADEAMAAVACMAJAArACMAKwAvADIAMQAVAB4AIwAvAB4ALwAzAB4AMwA0AB4A
NAA1AB4ANQA2ADcAMgAVABUAHgA2ABUANgA4ABUAOAA5ABUAOQA6ABUAOgA3AJIwAABAAD4AbwIOAGkDZgAAA1oB+wBwALoAygCO
AOkAPwAIAan/DwE9//4A9v7oAG7/vgHOANABGwLzAR0C5gL5AMACzf+qAv//fAPq/pMD3P4dA8D+oQLD/aUC6fy6Aun8xQFl/rgB
FP4qAa79nAAv/QoAl/x0/3j9zP47/rP/FAD9/2P/lv/G/hr/df65/j7+Sv4r/sz9Pv5U/Xb++fye/tX8BP+f/IP/fvxoAG38pwF4
/LoCkfzDAqD9LwFt/W4AZf3o/2z9if+D/V//n/1G/8X9QP8S/k3/Q/4tAAv/JQAN/iEBDf4YAX//gP7r/9H+GQAq/zgAkf9EAOH/
LgB7/4j+xv/K/gAAAQACAAAAAgADAAMABAAFAAMABQAGAAMABgAHAAMABwAIAAMACAAJAAoACwAMAAoADAANAAoADQAOAAoADgAP
AAoADwAQAAoAEAARAAoAEQASAAoAEgATAAoAEwAUAAoAFAAVAAoAFQAWAAoAFgAXAAoAFwAYAAoAGAAZAAoAGQAaAAoAGgAbAAoA
GwAcAAoAHAAdAB4AHwAgAB4AIAAhAB4AIQAiAB4AIgAjAB4AIwAkAB4AJAAlAB4AJQAmACYAJwAoACYAKAApACYAKQAqACYAKgAr
ACYAKwAsACYALAAtACYALQAuACYALgAvACYALwAwACYAMAAxACYAMQAyACYAMgAzACYAMwA0ADUANgA3ADUANwA4ADgAAAADADgA
AwAJAAkACgAdAAkAHQA5AAkAOQA6AAkAOgA7AAkAOwA8AAkAPAA9AB4AJgA0AB4ANAA+AB4APgA/AB4APwA1AB4ANQA4ADgACQA9
ADgAPQAeAJMwAAAuACwA+/8hApIACANo/4ADbv2G/6r81v1I/OX8cP2A/OT96P05/qf+gv4U/7v+Tv/b/xz/5v/I/fX/YP0oAPz8
hgCw/NwAkvxGAYf8lAGM/CACsvyZAvv8zwIr/S0Dov16AzT+uAPd/tYClv+HAqL+MwIS/u8Bz/3tAAT+3gCg/8wA6/+YAEAARwB1
AN3/iABk/3gA7P5IAPn+eP88/4//cv+R/6D/hP/Q/07/yAG5/Z8Bq/1RAan9DAHK/QAAAQACAAAAAgADAAAAAwAEAAAABAAFAAUA
BgAHAAUABwAIAAUACAAJAAUACQAKAAsADAANAAsADQAOAAsADgAPAAsADwAQAAsAEAARAAsAEQASABIAEwAUABIAFAAVABIAFQAW
ABIAFgAXABIAFwAYABgAGQAaABgAGgAbABgAGwAcAB0AHgAfAB0AHwAgAB0AIAAhAB0AIQAiAB0AIgAjACQAAAAFACQABQAKACQA
CgAlACQAJQAmACQAJgAnACQAJwAoACkACwASABIAGAAcABIAHAAqABIAKgArABIAKwAsABIALAAtABIALQAdABIAHQAjACMAJAAo
ACMAKAApACMAKQASAABOAAAEAAIAzAOKADT8igA0/Hb/zAN2/wAAAQACAAAAAgADAIxOAAAIAAQAqgMO/aoDLv5W/C7+VvwO/fsC
3QH7AvICB/3yAgf93QEAAAEAAgAAAAIAAwAEAAUABgAEAAYABwAJTgAADAAGAJQDyvyUA8r9bPzK/Wz8yvxz/ZL/fAKS/3wCkgBz
/ZIA4vw0AiQDNAIkAzYD4vw2AwAAAQACAAAAAgADAAQABQAGAAQABgAHAAgACQAKAAgACgALAEFTAAAMAAoAgwDaA3D/2gNw/+YA
Q/zmAEP84P9w/+D/cP8m/IMAJvyDAOD/vQPg/70D5gCDAOYAAAABAAIAAgADAAQAAgAEAAUABQAGAAcABQAHAAgACAAJAAoACAAK
AAsACwAAAAIACwACAAUACwAFAAgAuk4AACYAJABrALgDSf+4Azj/ewIM/1AB4v6sAKf+BABX/lz/z/yP/Q78Ef2I/K/84vxI/K/9
2/xZ/oD9o/7X/SD/jv6E/0z/7/9sADUApv+SAOD+CQEg/lABxf31ARr9VALO/C8DSPyCA7f88gMe/TwDhP2hAvv9HQKC/mUANgNv
/R7+rwES/1YBqf8OAUIAqwBtAY0A9wFsAN8C8P25/gAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAABQAGAAcACAAJAAcACQAKAAcA
CgALAAcACwAMAAcADAANAAcADQAOAAcADgAPABAAEQASABAAEgATABAAEwAUABAAFAAVABAAFQAWABAAFgAXABAAFwAYABgAGQAa
ABgAGgAbABgAGwAcAB0AAAAGAB4ABwAPAB4ADwAQABAAGAAcABAAHAAfABAAHwAgABAAIAAhABAAIQAiABAAIgAjABAAIwAkABAA
JAAdABAAHQAGABAABgAlABAAJQAeAHFcAAAQAA4AXAPwAVYC8AFWAt79eQDe/XkAsQNw/7EDcP/e/aj93v2o/esBpPzrAaT8T/yo
/U/8qP3c/FYC3PxWAlX8XANV/AAAAQACAAMABAAFAAMABQAGAAcACAAJAAcACQAKAAoACwAMAA0ADgAPAA0ADwAAAA0AAAACAA0A
AgADAA0AAwAGAA0ABgAHAAcACgAMAAcADAANAN1dAAAYABIAgf5wAIL+rQOA/a0Df/1/AGT9Jv8+/YD+A/3h/av8TP1z/Ab95fyx
/Ev9T/yM/aH88v1R/Tj+Dv5i/tX+ef6h/4UCaPyNA2j8jQOxA4UCsQMCAC79BAEu/QQBUgMCAFIDAAABAAIAAAACAAMAAAADAAQA
AAAEAAUAAAAFAAYABwAIAAkABwAJAAoABwAKAAsABwALAAwABwAMAA0ABwANAA4ABwAOAA8ADwAAAAYADwAGAAcAEAARABIAEAAS
ABMAFAAVABYAFAAWABcAKGcAACAAHgCIANoDe//aA3v/8QFn/PEBZ/z3AA7/9wDr/F3+B/zE/Wv8Xf3E/O78iP19/T/+LP7m/vb+
e//V/3v/JvyIACb8iADg/x0BAv/FATj+ewKH/TwD9vyUA2r9+gPQ/RcDaP5CAin/hgEIAOwA9wCfA/cAnwPxAYgA8QF4/gMAv/0h
/wAAAQACAAIAAwAEAAIABAAFAAYABwAIAAYACAAJAAYACQAKAAYACgALAAYACwAMAAYADAANAA0ADgAPAA0ADwAQABAAEQASABAA
EgATABAAEwAUABAAFAAVABAAFQAWABAAFgAXABAAFwAYABAAGAAZABAAGQAaABoAGwAcABoAHAAdAB0AAAACAB0AAgAFAB0ABQAe
AB0AHgAfAB8ABgANAA0AEAAaAA0AGgAdAA0AHQAfAGtwAAA1AC8AfwDlAHsAywNq/8sDZv/lAEL/LgAh/8z/u/4G/3T+pP4g/kX+
xPxN/S78C/2Q/KL84fw1/MP9rfwl/vL8yv6I/Q7/1f17/2/+xv/+/vD/ef9CALr+owAj/uIA1f16ATr9OgKs/CEDNfxyA7H80gMg
/TcDYf2vAqv9OAL9/dEBVP6kAC8AvP3s/Un9mP15AbD+9QBv/yX+DgFV/g4CVv1HAjj9mgEH/fwAvvxzAFr8AwA//XT/kP3I/+r9
XwCtAnkAdwPgAWACSQLiARkBSQEBACECoP8AAAEAAgAAAAIAAwAAAAMABAAAAAQABQAAAAUABgAAAAYABwAAAAcACAAJAAoACwAJ
AAsADAAJAAwADQAJAA0ADgAJAA4ADwAJAA8AEAAJABAAEQAJABEAEgATABQAFQATABUAFgATABYAFwATABcAGAATABgAGQATABkA
GgAaABsAHAAaABwAHQAaAB0AHgAaAB4AHwAgAAAACAAgAAgAIQAiAAkAEgAiABIAEwATABoAHwATAB8AIwATACMAJAATACQAIAAT
ACAAIQATACEAIgAlACYAJwAlACcAKAAlACgAKQAlACkAKgAlACoAKwAlACsALAAlACwALQAlAC0ALgAvADAAMQAvADEAMgAvADIA
MwAvADMANAA0bAAAMgAuAHn+2AFT/NgBU/zZAB3+2QDG/dX/vPw0/hD8ov2A/Ef94vzb/Cz9Fv21/ab9MP5W/pr+Jf/0/hAAOf8W
AVT/owGo/uIBT/3x/qMC2gC5A+wBzAKSAggCpAEkAb4AjwBkAo8A2gOC/9oDgf9d/VP/Ov0O/j39S/6z/HH+JvxF/y38yP9B/CoA
aPxoAKj8gwDs/I4ASf2PANn/DQHk/qUBDP5ZAlT9LQO//IcDPf3wA6j9OQMU/pcCmv4JAjn/jwHs/9EAjAFw/0H9AAABAAIAAAAC
AAMAAAADAAQABQAGAAcABQAHAAgABQAIAAkABQAJAAoABQAKAAsABQALAAwABQAMAA0ABQANAA4ADgAPABAADgAQAAAADgAAAAQA
DgAEABEADgARAAUAEgATABQAEgAUABUAEgAVABYAFwAYABkAFwAZABoAGwAcAB0AGwAdAB4AGwAeAB8AGwAfACAAGwAgACEAGwAh
ACIAGwAiACMAGwAjACQAJQAmACcAJQAnACgAJQAoACkAJQApACoAKgArACwAKgAsAC0AKgAtAC4ALwASABYAMAAXABoAMQAbACQA
JQAqAC4AJQAuAC8AJQAvABYAJQAWADAAJQAwABoAGgAxACQAGgAkACUA5WUAABAAEgAj/XL8Jf7NACX+kAIl/vr9Jf7V/yX+cvwl
/vz8zgH8/M4BdvzdAnb83QKOAyP9jgPOAZACzgHV/84BzQDOAfr9AAABAAIAAAADAAQAAAAFAAYABwAIAAkABwAJAAoACwAAAAIA
CwACAAwAAQAAAAQAAQAEAA0AAwAAAAYAAwAGAAcACgALAAwACgAMAA4ADgABAA0ADwADAAcADwAHAAoACgAOAA0ACgANAA8ACGcA
ACQAJgD//aIABP+zAQT/swJQArMB9v32/979Rv/1/sP/BP/DAFACw/+v/Zf+7fxU/aP8Dv0M/bn8Zv1X/Or93vxO/nj9mP4f/sv+
zf4PAmD9mwBm/dkA5PwEAV788gFi/IICdPzuApn8JAPE/EgDAf1cA3T9AP6pA1ACswJh/e/9QwJu/V0DqQNQAsMAUAKS/VACzf4A
AAEAAgADAAEAAAAEAAUABgAEAAYABwAIAAYABQAIAAUACQAKAAsADAAKAAwADQAKAA0ADgAKAA4ADwAKAA8AEAAKABAAEQASABMA
FAASABQAFQASABUAFgASABYAFwASABcAGAASABgAGQASABkAGgASABoAGwAcAAAAAgAcAAIAHQAAAAQABwAeAAoAEQAfABIAGwAg
ABwAHQAgAB0AAwADAAAABwADAAcAIQAJAB4AEQAiAB8AGwAiABsAIAAgAAMAIQAgACEACAAIAAkAEQAIABEAIwAjACIAIAAjACAA
CADzdwAAGwAbAP79bfz8/t/9/P7b//z+bfz8/u78TALu/EwCdvxZA3b8WQPNAAL/zQB3/7EB2P+bAtADmwLQA5MDkPyTA5D8mwK2
/psCevxR/zD8Gv/i/Ff+dv3R/v79Xf9K/p8BuP2rAAT9z/9MAt/9TALb/wAAAQACAAAAAwAEAAUABgAHAAUABwAIAAkACgALAAsA
DAANAAsADQAOAA4ADwAQABEAEgATABEAEwAUABEAFAAVABUAAAACAAEAAAAEAAEABAAFAAsADgAQAAsAEAAWAAsAFgAXAAsAFwAY
ABgAEQAVABgAFQACABkAAQAFABkABQAIAAkACwAYAAkAGAACAAkAAgAaABoAGQAIABoACAAJADB1AAAYABoAb//IAG8AyABvAJYC
kPx3/Iz99/2M/cz/b//M/2//9/1vAPf9bwDM/4z9d/yM/fn8aQL5/GkCd/xwA3f8cAOJA5D8iQOM/cgAjP2WAm//lgJpAsz/aQKW
AmkCyABpAvf9AAABAAIAAwAEAAUABgAHAAgABgAIAAkAAwAKAAsADAANAA4ADAAOAA8AEAADABEAEAARABIAEAASABMAEwAAAAIA
EQADAAUAEQAFAAYAEQAGAAkAEQAJABQABAADAAsABAALAAwADwAQABMADwATAAIADwACABUADwAVABYAFgARABQAFwAEAAwAFwAM
AA8ADwAWABQADwAUABcAm1IAACoAKAA+AN4DMf/eAzH/LAKs/CwCrPwpASf/KQHm/Dr9a/zw/NX8j/wx/SL8u/15/DX+1/ye/jr9
+P6j/UT/D/64//H+AgDX/xoASQA2ACkBtAE//V4ASP2aAMf8tABD/MIBQ/xrAmH8rwKJ/PQC3PwsA3z9ZAMN/5UDLAI+ACwCC/9t
ANb+rP+A/u3+Uv2J/eIBTv2w/d39BwJ0/Ub+j/4yAuz9VgLF/oQCKQEAAAEAAgACAAMABAACAAQABQAGAAcACAAGAAgACQAGAAkA
CgAGAAoACwAGAAsADAAGAAwADQAGAA0ADgAGAA4ADwAPABAAEQAPABEAEgATABQAFQATABUAFgATABYAFwATABcAGAATABgAGQAT
ABkAGgATABoAGwAbABwAHQAeAAAAAgAeAAIABQAeAAUAHwAeAB8AIAAeACAAIQAiAAYADwAjABMAGwAkACIADwAlACMAGwAmACQA
DwAmAA8AEgAnACUAGwAnABsAHQAhACYAEgAoACcAHQAeACEAEgAeABIAKQApACgAHQApAB0AHgBzWQAAJwAnAA/9pv6W/nj/PP8C
AWIAxf4P/kv+M/6Z/k39RP1U/CH9ofyo/Nj8JfwE/lz8B/+m/OX/Bf2hAH394gHL/NwCIfybAwz9oQKr/WoBTf7FAdr+EQJ7/1AC
MgCEAgIBvwMCAb8DAgKi/wICRACtAzH/3wOB/gICQfwCAkH8AgEa/gIBhf8I/if+df1iAQIB5P61/TQBVQD6ALz/tAA3/wAAAQAC
AAMAAQAAAAAABAAFAAYABwAIAAYACAAJAAYACQAKAAYACgALAAYACwAMAAYADAANAA4ADwAQAA4AEAARAA4AEQASABIAEwAUABIA
FAAVABIAFQAWABYAFwAYABYAGAAZABkAGgAbABkAGwAcABwAHQAeABwAHgAfAB8AAAACAAMAAAAFAAMABQAgACEABgANAA0ADgAS
AA0AEgAWABYAGQAcABwAHwACABwAAgAiACMAIQANABYAHAAiABYAIgAkABYAJAAlABYAJQAmABYAJgADACAAIwANAA0AFgADAA0A
AwAgAFBbAAAhAB8ALgKVAxP9lQMT/Z0CJwGdAv//zQF9/80Bff9/ADf8fwA3/IH/ff+B/0L/W/3d/WH9HP7g/Ej+Xfwh/2D8rP9x
/BcAk/xcAM38eQAN/YUAZP2FAIH/yQOB/8kDfwCFAH8AhQAGAToBeAHsAfsBlAKGAigDEgNoAqMDmAAwAn3/i/10/2n9AAABAAIA
AAACAAMABAAFAAYABgAHAAgABgAIAAkACgALAAwACgAMAA0ACgANAA4ACgAOAA8ACgAPABAACgAQABEACgARABIACgASABMAFAAV
ABYAFAAWABcAGAAZABoAGAAaABsAGAAbABwAGAAcAB0AGAAdAAAAGAAAAAMAGAADAB4AGAAeAAQAGAAEAAYAGAAGAAkAGAAJAB8A
GAAfACAAIAAKABMAIAATABQAIAAUABcAIAAXABgA41MAAAwADADC/KH8yf1P/sn9XwLJ/aH8yf1N/SoCTf0qAqX8PgOl/D4DXwPC
/F8DKgJfAioCT/4AAAEAAgAAAAMABAAFAAYABwAFAAcACAAJAAAAAgAJAAIACgABAAAABAABAAQABQAIAAkACgAIAAoACwALAAEA
BQALAAUACADudgAAFAAYABP9avwS/rEBEv6gAhL+yf8S/sEAEv7k/RL+2v4S/mr8Ev7v/OAB7/zgAWr87QJq/O0ClgMT/ZYD4AGg
AuABwQDgAdr+4AGxAeAByf/gAeT9AAABAAIAAAADAAQAAAAFAAYAAAAHAAgACQAKAAsACQALAAwADQAAAAIADQACAA4AAQAAAAQA
AQAEAA8AAwAAAAYAAwAGABAABQAAAAgABQAIAAkADAANAA4ADAAOABEAEQABAA8AEgADABAAEwAFAAkAEwAJAAwADAARAA8ADAAP
ABIADAASABAADAAQABMAS2IAACYAJAB9/53/O/yd/zv8pv59/6b+PP8Z/b39H/36/aT8JP4l/F//LvzC/z/8EQBa/FgAk/x8AO78
gwCm/sUDpv7FA53/gwCd/4MAlQBHA5UARwOHAYMAhwGDAJgC1QHIAgYDCQNPAtsDJAGdA7//bAM8/kkDt/wzA938xwL2/FQCff98
An3/hwHM/IcBzPyVAH3/lQBu/yf9ff9T/QAAAQACAAAAAgADAAQABQAGAAQABgAHAAQABwAIAAQACAAJAAQACQAKAAQACgALAAQA
CwAMAA0ADgAPAA0ADwAQABEAEgATABEAEwAUABUAFgAXABUAFwAYABUAGAAZABUAGQAaABUAGgAbABUAGwAcABUAHAAdABUAHQAe
ABUAHgAfABUAHwAgACAAIQAiACAAIgAjACQABAAMACQADAANACQADQAQABQAFQAgABQAIAAjABQAIwAAABQAAAADABQAAwAlACUA
JAAQACUAEAARACUAEQAUAOiWAAAwACwAcQLc/xIBtQCDACYA3gE9/7gDpAK4A5wDSPycA0j8pAJ7/6QCovzfAaL8ZPyU/WT8lP2V
/t/+jP15/yr+JP4h/5T9mf57/9j/L/6yAJ79JgDo/jv/e//S/3v/ffxyAH38cgCZ/ssBl/1iAjj++wAq/3IAqP5DAkX9QAFH/XEB
2vySAWr8nwJ4/P4CkvwxA7P8WgPz/GoDUP1yAKQCe//fAZT99AB7//QAcgD0AGQCTP1yAN8BcAJb/WsD3wFzAvQAAAABAAIAAAAC
AAMABAAFAAYABgAHAAgACQAKAAsACQALAAwADAANAA4ADAAOAA8ADAAPABAAEQASABMAEQATABQAEQAUABUAFQAWABcAFQAXABgA
GAAZABoAGAAaABsAGAAbABwAHQAeAB8AHQAfACAAHQAgACEAHQAhACIAHQAiACMAHQAjACQAHQAkACUAJgAEAAYAJgAGAAgAJgAI
ACcACQAMABAACQAQACgACQAoACkAEQAVABgAEQAYABwAEQAcACoAKwAdACUALAAmACcAJwAJACkAKQARACoALQArACUALQAlAC4A
LAAnACkALAApACoALAAqAC8ALwAtAC4ALwAuACwAqJgAAEkARwBz/3P/TgBz/04AWADYAHP/7f5z/yz+tP5z/7T+c//Y/c39wf3e
/eD8NQEl/VoBlvwoAtz87gGW/WMBsP6kAHX+5QDx/U4ArgHWAfYBMAGqAoUAhQK4/2cC+/0/Ajj+hAFz/5cBc/8ZASz+GQHt/lgA
c/9YAE4A5v1OABkB2ABYAE4AtP6kAbT+pAEZAUD8IP0O/NX8efyX/Nr8Tfw+/fb8h/22/bf9g/7d/bj/8AHKAvUBSwAIAtz+MAKw
/U4COP11Atf8pgKP/OICY/woA1P8RwNW/JIDe/y2A6780AP2/PIDx/2qAyH+ZQOO/loDuv1PA3v9QgNk/SoDdP0IA+z9jfzB/fIC
yP7nAvP/6gKzA/f8swPB/G/+5v3KAvb8hADg/CT/AAABAAIAAwAEAAUAAwAFAAYAAwAGAAcABwAIAAkABwAJAAoACgALAAwACgAM
AA0ACgANAA4ADgAPABAAEQASABMAEQATABQAEQAUABUAEQAVABYAEQAWABcAEQAXABgAEQAYABkAGgAFAAQAGgAEABsAGgAbABwA
HAAAAAIACgAOABAACgAQAB0AHgARABkAGQAaABwAGQAcAAIAGQACAB8ABwAKAB0ABwAdACAAHgAZAB8AAwAHACAAAwAgACEAAwAh
ACIAIgAeAB8AIgAfAAMAIwAkACUAIwAlACYAIwAmACcAIwAnACgAIwAoACkAIwApACoAKwAsAC0AKwAtAC4AKwAuAC8AKwAvADAA
KwAwADEAKwAxADIAKwAyADMAKwAzADQANAA1ADYANAA2ADcANAA3ADgANAA4ADkANAA5ADoANAA6ADsANAA7ADwANAA8AD0ANAA9
AD4ANAA+AD8AQAAjACoAKwA0AD8AKwA/AEEAKwBBAEIAKwBCAEMAKwBDAEQARQBAACoARQAqAEYARgArAEQARgBEAEcARgBHAEgA
RgBIAEUA6pYAADIAJgDRAUb8zQJG/M0Cpf8i/aX/Iv3d/tEB3f7RAXr+UP16/lD9vf3RAb390QFS/QX9Uv0F/Yn80QGJ/Fn9nwBZ
/fn/Pv/5/z7/nwC4AJ8AuAD5/6MC+f+jAp8Ah/3sADz/7AA8/5ABh/2QAbgAkAG4AOwAcQLsAHECkAHy/LoD8vz3An3/9wJh/KEC
Yfy+AEL9vgBC/d4Bff/eAX3/5P91AOT/dQDeAbYC3gG2Ar4AnwO+AJ8DoQJ1AKECdQD3AggD9wIIA7oDff+hAgAAAQACAAIAAwAE
AAIABAAFAAIABQAGAAYABwAIAAYACAAJAAoACwAMAAoADAANAA0AAAACAAIABgAJAAIACQAKAAIACgANAA4ADwAQAA4AEAARABIA
EwAUABIAFAAVABYAFwAYABYAGAAZABoAGwAcABoAHAAdAB4AHwAgACEAIgAjACEAIwAkACEAJAAlACUAJgAnACUAJwAoACkAKgAr
ACkAKwAsACkALAAtAC4ALwAwAC4AMAAeAC4AHgAgAC4AIAAxADEAIQAlADEAJQAoADEAKAApADEAKQAtADEALQAuAFqbAAA/ADsA
yf9X/JH/9/2h/uD9vv4B/cn+OPyU/cT8Cv6S/S7+6P02/Sz+/vy5/bn8TP1r/Oz8GPyf/AT9HfyDARr9HAEO/jQA3P2JAAP9vwA+
/LUBe/yVAxr9rwJD/soB4P1zAvn88AIf/OgDjPyC/48AeACPAHgAKAEs/WT+Hf40/x3+0P+C/9D/gv80/3gANP94AND/8gE0//AC
ZP7wAvYB+AD2AaAB+ALtAGMDyABZA0v/WQN+/6sDaf7jAwf+SgOF/a4C5fwWAif8iwE2/vYBvf6RAjkAkQLD//YBifwxAdz8ygAs
/QQBHf6PAB3+KAGC/ygB8gHQ//IBKAHyAY8AAAABAAIAAAACAAMAAAADAAQABQAGAAcABQAHAAgABQAIAAkABQAJAAoABQAKAAsA
BQALAAwABQAMAA0ADgAPABAADgAQABEADgARABIADgASABMAFAAVABYAFAAWABcAFAAXABgAFAAYABkAGgAbABwAHQAeAB8AIAAh
ACIAIAAiACMAJAAeAB0AJAAdACUAJAAlACYAJwAoACkAJwApACoAJwAqACsAKwAsAC0AKwAtAC4AKwAuAC8AKwAvADAAKwAwADEA
KwAxADIAKwAyADMAKwAzADQANQAyADEANQAxADYANgA3ADgAOAAdADkAOAA5ADoAOwAaABwAOQAdAB8AOQAfACAAOQAgACMAOQAj
ADwAPAAkACYAJwArADQAJwA0ADUAJwA1ADYAJwA2ADgAJwA4ADoAJwA6ADsAJwA7ABwAJwAcAD0APgA5ADwAPgA8ACYAJgAnAD0A
JgA9AD4ArHIAADAALAB3AIICfgDWA2v/1gNk/4MCUv+GAT78hgE+/IMAJv+DAJL8QP0f/Av9j/yi/OT8LPxQ/WP8Dv7d/GH+H/3v
/q79LP/7/ZL/m/4AAJr/jgB//gAB2f2EAUX9zAEC/W4CjPwkAyr8ewOq/OEDGv1/A0P9zAKq/XoC5/3pAXL+sACDAKkDgwCpA4YB
ZQCGAcv+f/9v/tz+V/26/agBv/42AWf/Nv6O/qv9/f2GAhIDpAGyA/gAGwPWAW8CgwLAATsDaAIAAAEAAgAAAAIAAwAAAAMABAAE
AAUABgAEAAYABwAIAAkACgAIAAoACwAIAAsADAAIAAwADQAIAA0ADgAIAA4ADwAIAA8AEAAIABAAEQASABMAFAASABQAFQASABUA
FgASABYAFwASABcAGAASABgAGQAZABoAGwAZABsAHAAZABwAHQAZAB0AHgAfACAAIQAfACEAIgAiAAAABAAiAAQABwAiAAcAIwAi
ACMAJAAlAAgAEQAlABEAEgASABkAHgASAB4AJgASACYAJwASACcAHwASAB8AIgASACIAJAASACQAKAASACgAKQASACkAJQAqACsA
LAAqACwALQAqAC0ALgAqAC4ALwArcwAAVQBTAOoADv/LAQ7/ywHW/y//K/wUAGr9FAA4/uoAOP7qAGr9ywFq/csBOP4UACv8FACQ
/KoCkPyqAjb8mQM2/JkDsAAv/7AAFAAO/xQA1v/qANb/qgI4/qoC1v+qAg7/qgJq/Uz+JgL//hQDRP6tA8T9+gIR/a8DYfwrA9D8
vwIo/VACqvzgASb8gAF8/CoBxvzOAJj9cgHM/ZkAnvwu/yz82P6H/H/+1Pwd/lv9m/7f/TT/Yf0u/Y/8MP2//Lr80Pw+/IX9QfwI
/mD8Wf6h/JP+HP2t/of9xf5E/s7+FP/K/hYAtv7LAJ7+QQF8/rUBdv0YAA79nP+H/Tj9ov1R/dD9AP69/ZP92gPfAdoDwgLgAsIC
4ALVA+wB1QPsAcICzwDCAs8A1QPd/9UD3f/CAur+wgLq/t8B3f/fAd3/8gDPAPIAzwDfAewB3wHsAfIA4ALyAOAC3wEAAAEAAgAD
AAQABQAGAAcACAAGAAgACQADAAoACwAMAA0ADgAMAA4ADwAQAAMAEQAQABEAEgAQABIAEwATAAAAAgARAAMABQARAAUABgARAAYA
CQARAAkAFAAEAAMACwAEAAsADAAPABAAEwAPABMAAgAPAAIAFQAPABUAFgAWABEAFAAXAAQADAAXAAwADwAPABYAFAAPABQAFwAY
ABkAGgAYABoAGwAYABsAHAAYABwAHQAYAB0AHgAYAB4AHwAYAB8AIAAYACAAIQAYACEAIgAYACIAIwAYACMAJAAYACQAJQAmACcA
KAAmACgAKQAmACkAKgAmACoAKwAsAC0ALgAsAC4ALwAsAC8AMAAsADAAMQAsADEAMgAsADIAMwAsADMANAA0ADUANgA0ADYANwA0
ADcAOAA0ADgAOQA0ADkAOgA0ADoAGAA0ABgAJQA0ACUAOwA8ACYAKwA9ACwANAA7ADwAKwA+AD0ANAA0ADsAKwA0ACsAPwA0AD8A
QAA0AEAAPgBBAEIAQwBDAEQARQBDAEUARgBHAEgASQBHAEkASgBKAEsATABKAEwATQBNAE4ATwBNAE8AUABRAFIAUwBRAFMAVABU
AEEAQwBUAEMARgBUAEYARwBUAEcASgBKAE0AUABKAFAAUQBKAFEAVADuaAAAVQBPAI3+i/+N/mwAov1sAKL9i/89/Iv/Pfyx/kj9
sf5n/Kz9D/xs/VX84/x6/ID8zvy//Bv9DP2i/cb9ov0k/I3+JPyN/qj9Ev8i/aX/2/2N/pL+jf6x/qD/sf6g/4v/uvz5/R0Ci/8d
AmwALQFsAC0Bi//g/4v/4P+x/rIAsf6n/3P9Ov8q/Y7/1PzV/3T8NwDA/JIAG/3kAIP9LQH2/S0BJPwdAiT8HQL4/aYCIf0/A3j8
kgPk/PEDQv2QA4r9MgPi/YwCsf66A7H+ugOL/2UAOv4MAM/9bAACA2wA3ANw/9wDcP8CA7H8AgOx/CUCh/4lAu38IgFQ/OoApPyN
AOz8JwCg/XgASv7dAOb+VgFw/94BcP8nAGwAJwBsAOQB/QBaAaAB4QBRAnwACgMtAGMDrQCsA/0ACAMxAWoCdgHXAcgBUwElAk8D
JQJPAwIDDP7CAYL9awEAAAEAAgAAAAIAAwADAAQABQADAAUABgAHAAgACQAHAAkACgAHAAoACwAHAAsADAAHAAwADQANAA4ADwAN
AA8AEAAQABEAEgAQABIAEwAUABUAFgAUABYAAAAUAAAAAwAUAAMABgAUAAYAFwAUABcABwAUAAcADQANABAAEwANABMAFAAYABkA
GgAYABoAGwAbABwAHQAbAB0AHgAfACAAIQAfACEAIgAfACIAIwAfACMAJAAfACQAJQAfACUAJgAmACcAKAAmACgAKQApACoAKwAp
ACsALAApACwALQApAC0ALgApAC4ALwApAC8AMAAwADEAMgAwADIAGAAwABgAGwAwABsAHgAwAB4AMwAwADMANAAwADQAHwAwAB8A
JgAwACYAKQA1ADYANwA1ADcAOAA4ADkAOgA4ADoAOwA8AD0APgA8AD4APwA8AD8AQAA8AEAAQQA8AEEAQgA8AEIAQwBDAEQARQBD
AEUARgBGAEcASABGAEgASQBGAEkASgBGAEoASwBGAEsATABGAEwATQBGAE0ATgBGAE4ATwBGAE8AUABQAFEAUgBQAFIANQBQADUA
OABQADgAOwBQADsAUwBUADwAQwBDAEYAUABDAFAAUwBDAFMAVACxggAAPgA6AGYCb/+fAxUA4ALUABACSgAUAcP/FAFlARwAZQEe
AFv9NwDM/F4AjPx5AHX8wQBV/GABRPzeAkf8NgNa/HkDhPyTA6L8vAP2/NgDaf3rAwD+cwMo/gYDZP7wAoH94AJT/cgCOv2SAi79
FAHe/joBNP0gAUj9FgFw/eoBKAPqAdsD8ADbA/AAKAMz/ygDM//bAzn+2wM5/igDZ/woA2f8NwI5/jcCgfxS/xX8AP/l/E3+nv36
/p79JfyY/iX8mP4yADP/PQGD/nQBM/90ATP/NwLwADcC8ABwAeoBcAHqATcCtAM3ArQDKAPq/LL/e/1XADn+iwHQ/c8AAAABAAIA
AAACAAMAAAADAAQABAAFAAYABAAGAAcABAAHAAgABAAIAAkABAAJAAoABAAKAAsACwAMAA0ACwANAA4ACwAOAA8ACwAPABAACwAQ
ABEACwARABIAEgATABQAEgAUABUAEgAVABYAEgAWABcAEgAXABgAEgAYABkAGgAAAAQAGgAEAAsACwASABkACwAZABsACwAbABwA
CwAcAB0ACwAdABoAHgAfACAAHgAgACEAIgAjACQAIgAkACUAJQAmACcAJQAnACgAKQAqACsAKQArACwALAAtAC4ALAAuAC8ALAAv
ADAALAAwADEAMQAyADMANAA1ADYANAA2ADcANwA4ADkANwA5AB4ANwAeACEANwAhACIANwAiACUAOgApACwAOgAsADEAOgAxADMA
NAA3ACUAOwA6ADMAMwA0ACUAMwAlACgAMwAoADwAMwA8AD0AMwA9ADsAd20AAEoARAAR/XL+QvzD/Cf9OPy6/Yb9Qf7h/nf9a/+3
AOP/jQHj/54BqwBdAuP/P/7j/z/+/v7z/v7+nf74/L//Iv7c//7+oAD+/oYAIv5dASL+dgH+/oz/5/yd/0z9GAJM/dYB8fzaAPX8
BQGR/BcBKPzYASf8UwI4/JgCWvzQApf88gLl/AkDTP3MA0z9zAMi/iQDIv41A/7+4wP+/uMD4/9CA+P/VQOBAbn/CQK3AwkCtwPq
AiAA6gJeAKUDZ//ZAyz/JwPf/n4Cgv7mARf+aAHt/tkAOP81ARH/4//4/+P/DwCrAMUAqwBQAv7+PQIi/v8BEv1r/4EBZQKrAIb9
LQGn/JoBHfzhANr8egBz/QkABv7VAOn9VgMI/csDe/wSAzr9pgLU/TECaf75AgAAAQACAAAAAgADAAAAAwAEAAAABAAFAAYABwAI
AAkACgALAAkACwAMAAwADQAOAAwADgAPABAAEQASABAAEgATAA4ADQAUAA4AFAAVAA4AFQAWABcAGAAZABcAGQAaABcAGgAbABcA
GwAcABcAHAAdABcAHQAeABcAHgAfABcAHwAgACAAIQAiACAAIgAjACAAIwAkACQAJQAmACQAJgAnACQAJwAoACkAKgArACkAKwAs
ACkALAAtACkALQAuACkALgAvACkALwAwACkAMAAxACkAMQAyACkAMgAzACkAMwA0ADQANQA2ADQANgA3ADQANwA4ADgABgAIAAkA
DAAPAAkADwAQAAkAEAATAAkAEwA5ADoADgAWADsAFwAgADsAIAAkADwAKQA0ADwANAA4ADwAOAAIADwACAA9ABYAOwAkABYAJAAo
ACgAPAA9ACgAPQAJACgACQA5ACgAOQA6ACgAOgAWAD4APwBAAD4AQABBAD4AQQBCAD4AQgBDAEQARQBGAEQARgBHAEQARwBIAEQA
SABJAHp6AAA8ADgAev8m/Wj8Jv1o/EH8ngNB/J4DJv1+ACb9fgBh/uwCYf7sAkL/Rf1C/0X9Yf56/2H+f/wCA3/8JQF3/SUBd/0d
Apf+HQLO/FQAYvw+ALD82f/o/Gr/Zv2K/zL+1v+C/gMA/f5sACv/pwBr/y0Bnf8dAmcAHQJsAG8AjAALALYA4P/2AMX/UAG5/6kC
uf8MA8//TgMIAGwDRwCHA9EAAQP8AK8CJwGgArUAhwKTAIcCHQKHAk0BiwNNAYsDAgN+AAIDfgC/A3r/vwN6/wIDcv50AUH+FwF5
/YgAYQEdArv9pwCdAY4AbgGZAGEBwgAe/u4AAAABAAIAAAACAAMAAwAEAAUABgAHAAgABgAIAAkACQAKAAsAAAADAAUAAAAFAAYA
BgAJAAsABgALAAAADAANAA4ADAAOAA8ADAAPABAAEQASABMAEQATABQAEQAUABUAEQAVABYAEQAWABcAEQAXABgAEQAYABkAGQAa
ABsAHAAdAB4AHAAeAB8AHAAfACAAHAAgACEAIQAiACMAIQAjACQAIQAkACUAIQAlACYAJwAoACkAJwApACoAKwAsAC0AKwAtAC4A
KwAuAC8ALwAwADEALwAxADIAMgAMABAAMgAQADMAMgAzADQANQARABkAJgAnACoANgArAC8ANgAvADIANwA1ABkAIQAmACoAIQAq
ADgAIQA4ADkAIQA5ADoAIQA6ADYAOwA3ABkAOwAZABsAHAAhADYAHAA2ADIANAA7ABsAGwAcADIAGwAyADQAH2YAACwALgBD/YsA
Ov5uAjr+2wI6/koBOv67Ad8BSgGl/YsArvw1/0f83P4b/UH+3P0T/5v/E/+b/5P+e/2T/nv9zf2b/839m/8+/Xf8Pv13/Gb8uQNm
/LkDPv2gAD79oADN/dQCzf3UApP+oACT/qAAE/8zAxP/MwPl/6AA5f+gAGUAm/9lAJv/5f9p/uX/pv5YAPf9iwBD/ZoD3wHbAt8B
uwEO/Z3/4wKaA98BbgJi/REA4wKLAAAAAQACAAAAAwAEAAUAAwAAAAUAAAAGAAcACAAJAAcACQAKAAcACgALAAwADQAOAAwADgAP
ABAAEQASABAAEgATABMAFAAVABYAFwAYABYAGAAZABoAGwAcABoAHAAdAB0AHgAfAB0AHwAgACEAIgAjACQAAAACACQAAgAlAAEA
AAAEAAEABAAmACcABwALABAAEwAVABAAFQAWABAAFgAZABAAGQAaABAAGgAdACgAJAAlACgAJQApACkAAQAmACoAJwALAA8AEAAd
ACsAKAApACsAKQAmACsAJgAFAAwADwAdACMAKwAFACMABQAGACMABgAqAAsADAAdAAsAHQAgAAsAIAAhACEAIwAqACEAKgALAOWc
AAA/ADkAdf3S/Mn9oP3h/fT9D/0+/uv8zP25/F39e/z4/DD8ovz6/CT8MP1k/DL/Hf0F/wn+N/7q/Vn+Hv1f/mP8PP+E/JcASv1K
ABz+i//u/cf/NP3o/4v8tgDB/AwCRP2GAVL+0wAW/h0Bg/1RAfz8W/1l/lX+LAJV/ooCVf4rAVX+kgErAuH8bAHp/JQBh/ylASD8
dwIg/L4CK/zwAj38NQN7/GAD8/yCA8z9nQMY/1X+dP/QA3T/0AMjAFX+IwBXADgDoQDLA3T/4ANM/zgDW/04A7ABigKwAZIBXgL2
/LABLAKEAmD9owJl/lX+GP+nAjgDsAErAVX+fwCnAn8AAAABAAIAAAACAAMAAAADAAQAAAAEAAUAAAAFAAYAAAAGAAcAAAAHAAgA
AAAIAAkACgALAAwACgAMAA0ACgANAA4ACgAOAA8AEAARABIAEAASABMAEAATABQAEAAUABUAFgAXABgAFgAYABkAFgAZABoAGwAc
AB0AGwAeAB8AIAAhACIAIAAiACMAIAAjACQAIAAkACUAIAAlACYAIAAmACcAIAAnACgAKAApACoAKwAsAC0AKwAtAC4ALwAwADEA
LwAxADIAMwAbAB0AMwAdADQAHAAbAB8AHAAfADUANgAgACgANgAoACoAMgAzADQANwAcADUAOAA2ACoALwAyADQAOQA4ACoAOQAq
ADoAOwAvADQAOwA0ADcAOwA3ADUAOwA1ADwAGwA5ADoAGwA6ACsAGwArAC4AGwAuAD0APgA7ADwAPgA8AB4AHgAbAD0AHgA9AD4A
jZ8AAFoAWgCI/Cf8c/1S/3P9tP9z/U/+c/2y/nP9J/xz/a79hf7+/PH9Av0e/pf8P/4n/PL+Mfww/0D8ZP9Z/Jr/m/ys/xn9iPxl
ALT+tP+0/rL+tP6u/a3+B/2s/2UAtP5S/7T+T/5LARP9PwFt/UoA2gBQAPD8dgCF/IwAbfzGAEr8SAEz/BgDN/xbA0r8jgNt/MED
w/zdA0n9agNv/WoDAP4/AQD+PwFU/lUDVP5VA+f+PwHn/j8BPf9fAz3/XwPO/z8Bzv8/AX4CrwN+Aq8DSgM/AUoDPwHZA0oA2QNK
AFABZAEB/ZAB/Pw/AQsCbAJQAccC/fxdAwsCbALaAPECG/1dAyAABQNt/T8BIABE/DsDRPxpApX+aQJa/qABjv6TAZf9kwG+/Z4B
hv1pAvP8aQK0/FsC7PyTASP8kwEj/MEA9v/BAPb/kwEm/5MBfP9dAkH/aQLY/2kC2P87A4r+OwOK/tkDlP3ZA5T9OwMAAAEAAgAA
AAMABAAAAAUABgAHAAgACQAHAAkACgAHAAoACwAHAAsADAAHAAwADQAHAA0ADgAHAA4ADwAQAAAAAgAQAAIAEQABAAAABAABAAQA
EgADAAAABgADAAYAEwAUAAcADwAUAA8AFQAVABAAEQAVABEAFgAWAAEAEgAXAAMAEwATABQAFQAVABYAEgAVABIAFwAVABcAEwAY
ABkAGgAYABoAGwAYABsAHAAYABwAHQAYAB0AHgAYAB4AHwAfACAAIQAfACEAIgAfACIAIwAfACMAJAAlACYAJwAoACkAKgAoACoA
KwAsAC0ALgAsAC4ALwAwADEAMgAwADIAMwAzADQANQAzADUANgA3ABgAHwAkACUAJwAwADMANgA4ADcAHwA5ADAANgA5ADYAOgA7
ADgAHwA7AB8AJAA8ADkAOgA8ADoAPQA+ADsAJAA/ADwAPQA/AD0AGgBAAD4AJABAACQAJwBBAD8AGgAZAEAAJwAvAEEAGgAaABkA
JwAaACcAKAAaACgAKwAaACsALAAaACwALwBCAEMARABEAEUARgBHAEgASQBHAEkASgBHAEoASwBHAEsATABMAE0ATgBMAE4ATwBP
AFAAUQBRAFIAUwBTAFQAVQBTAFUAVgBWAFcAWABWAFgAWQBZAEIARABHAEwATwBRAFMAVgBWAFkARABGAEcATwBGAE8AUQBRAFYA
RABRAEQARgBOhgAAXwBZANz/9f3j/wb/9f4G//D+F/7c/tD9s/6F/W/+PP1A/hn9xf3Y/Hf9vPwq/iP8gv5H/A7/mvxE/8n8lP8r
/cT/kf2zAWr9swEE/8MABP/IAAf95gCe/A8BcfwrAWH8ogFI/MQCR/wTA038UgNk/IIDkPylA9T8vgM0/c4DtP1JA+H9+AIO/ukC
Yf3NAi/9uwE3/dUBKf2qAif9dgDdA3j/3QN4/zUCWfzt/DL8p/yk/Gz8DP0l/Df9cvx6/Rz9u/0z/t39qP94/+kAFf7MACr+HQB4
/zkAfv/c/5X/mf+//2r/AQBK/5gANv/UAjn/GgNJ/1ADZv92A5T/kQPU/6IDKgAkA04A1wJ0AMACEwCvAgAAZQBMADsCdAAmAiAB
ZQD8AIACYQFUAtQANQOCAH8DNwHAAwkC+gJCAs4CNQJ2ADUCdgCLAhQDiwIUA1cDdgBXA5b8hf3g/WEBeP9hAYgC8/9lAGEB6Pw1
As38ev6oAPT/fgD9/2cAHgDn/L7/AAABAAIAAAACAAMAAAADAAQAAAAEAAUAAAAFAAYAAAAGAAcACAAJAAoACAAKAAsACAALAAwA
CAAMAA0ACAANAA4ACAAOAA8ADwAAAAcADwAHAAgAEAARABIAEAASABMAEAATABQAEAAUABUAEAAVABYAEAAWABcAFwAYABkAFwAZ
ABoAFwAaABsAFwAbABwAFwAcAB0AFwAdAB4AHwAgACEAHwAhACIAIwAQABcAHgAfACIAJAAjABcAFwAeACIAFwAiACUAFwAlACQA
JgAnACgAKQAqACsAKQArACwAKQAsAC0AKQAtAC4AKQAuAC8AKQAvADAAMQAyADMAMQAzADQAMQA0ADUAMQA1ADYAMQA2ADcAMQA3
ADgAMQA4ADkAOQA6ADsAOQA7ADwAOQA8AD0AOQA9AD4AOQA+AD8AQABBAEIAQABCAEMARABFAEYARABGAEcASABJAEoASABKAEsA
SABLAEwASABMAE0ASABNAE4ASABOAE8AUABRAFIAUABSAFMAUwAmACgAVAApADAAVAAwAFUAVgAxADkAPwBAAEMAPwBDAFcAWABI
AE8AWABPAFAAWABQAFMAWABTACgAWAAoAFkAWgBUAFUAOQA/AFcAOQBXAFsAOQBbAFwAOQBcAF0AXgBaAFUAVgA5AF0AVgBdAEQA
VgBEAEcAVgBHAFgAVgBYAFkAWQBeAFUAWQBVAFYA95YAADwANAB9/3L+dQBy/nUA4f4g/Uz8D/5G/Q/+uf19/7n9ff9G/XUARv11
ALn9D/5M/A/+ifzoAYn86AFa/OQCWvzkAp7/IP2e/w/+cv4P/uH+ff/h/ugBuf3oAeH+6AFy/ugBRv0+/58AWf2fAFn9+f8+//n/
owKfALgAnwC4APn/owL5/4f9jAGH/egAPP/oADz/jAFxAowBuACMAbgA6ABxAugACAO0A/L8tAPy/PECff/xAmH8nQJh/LwAQv28
AEL93AF9/9wBff/G/3UAxv91ANwBtgLcAbYCvACfA7wAnwOdAnUAnQJ1APECCAPxAn3/nQIAAAEAAgADAAQABQAGAAcACAAGAAgA
CQADAAoACwAMAA0ADgAMAA4ADwAQAAMAEQAQABEAEgAQABIAEwATAAAAAgARAAMABQARAAUABgARAAYACQARAAkAFAAEAAMACwAE
AAsADAAPABAAEwAPABMAAgAPAAIAFQAPABUAFgAWABEAFAAXAAQADAAXAAwADwAPABYAFAAPABQAFwAYABkAGgAYABoAGwAcAB0A
HgAcAB4AHwAgACEAIgAgACIAIwAkACUAJgAkACYAJwAoACkAKgAoACoAKwAsAC0ALgAsAC4ALwAsAC8AMAAwADEAMgAwADIAMwA0
ADUANgA0ADYANwA0ADcAOAA5ADoAKAA5ACgAKwA5ACsAOwA7ACwAMAA7ADAAMwA7ADMANAA7ADQAOAA7ADgAOQBQXQAAVABSAGoB
2/3AAKb99QBG/X3/M/3O/SD93/1U/EkBjfxoASj8LgJp/OUBHP17Adv9sgHb/bIBoP9RABQAsgFCAD4B5ADH/7gAFP6nAET+AwB9
/wcAff+g/yv+oP8r/tv95v56/ub+A/+S/wP/kv96/jwAev48AAP/7AB6/n3/2/1RAD39UQCg/+wAA/9RANv9OvwR/QT80Pxl/H/8
u/wi/Pj8bPxa/RH9oP3G/dz93/7x/ej/7wEIAQICcP4iAnr9OgIW/VkCw/yAAoH8rwJR/OcCNPwqAyr8iANB/LQDbPzTA6386QMG
/fwDu/1kA2P+WgN//UQDJf2M/J798v0IASkDLP0XA0n9/AK7/df8gv7tAm/+5gLRAf780QHw/Bz//Pyw/3IA8wJyAN4Dbv/eA27/
8wK3/fMCt/2wA7n8sAO5/CMCPAMjAjwDsAMyArADMgLzAgAAAQACAAMABAAFAAMABQAGAAYABwAIAAYACAAJAAYACQAKAAoACwAM
AA0ADgAPAA0ADwAQAA0AEAARAA0AEQASAA0AEgATAA0AEwAUABUAFgAXABUAFwAYABUAGAAZABkAGgAbABkAGwAcAB0AFwAWAB0A
FgAeAB0AHgADAB8AAwAGAAYACgAMACAADQAUABQAFQAZABQAGQAcABQAHAAhAAMAHwAiAAIAHwAGACAAFAAhAB0AAwAiAB0AIgAA
AAAAAgAGAAAABgAMAAwAIAAhAAwAIQAdAAwAHQAAACMAJAAlACMAJQAmACMAJgAnACMAJwAoACMAKAApACMAKQAqACMAKgArACwA
LQAuACwALgAvACwALwAwACwAMAAxACwAMQAyACwAMgAzACwAMwA0ADQANQA2ADQANgA3ADQANwA4ADQAOAA5ADkAOgA7ADkAOwA8
AD0AIwArAD0AKwA+ADQAOQA8ADQAPAA/ADQAPwBAADQAQABBAEIAPQA+ACwANABBACwAQQBDACwAQwBEACwARABFAEYAQgA+AD4A
LABFAD4ARQBHAD4ARwBGAEgASQBKAEgASgBLAEwATQBOAEwATgBPAEwATwBQAFAAUQBSAFAAUgBTAFAAUwBIAFAASABLAFAASwBM
AFxoAABOAEgAUv8C/qoAn/4AAVz/mgEo/jIApf1MANj9/P81/eT+//wq/5f8Wv8j/BEATPy0AH/8QgG8/L0BBv1tApD89gIj/L4D
1fwpA0D9cgKy/a4CC/7hAm/+LwNc/+gDXP/oAz0AYQE9ALcBDwG1AD0BUgA9APX+PQD1/tD/P/5BAST/QQEk/yoCP/4qAj/+3QNW
/d0DVv0qAkv8KgJL/EEBRf1BAXT8EP8Y/H7+Y/z6/Yz8m/34/Fb+Vv09/1b9Kfw//in8P/6d/73+l/5F/1L/P/9c//P/XP/YAIz9
cQBc/Q/9gADI/MD/MwJc/z/+2ADyAbH+SwPQAeEDVwPbAqYDewJfAgICMwHfAuUAPgBoAtD/iQP3/kwDT/9OAoD/ZQFpAKwB0gGc
Ao0BygOsAKkD4QCgAvgAswHpAdsBAAABAAIAAwABAAAAAAAEAAUABgAHAAgABgAIAAkABgAJAAoABgAKAAsABgALAAwABgAMAA0A
DgAPABAADgAQABEADgARABIAEgATABQAEgAUABUAFQAWABcAFQAXABgAGAAZABoAGAAaABsAGwAcAB0AHgAfACAAHgAgACEAIQAi
ACMAIQAjACQAJAAlACYAJAAmACcAKAApACoAKAAqACsAKAArACwAKAAsAC0ALQAuAC8ALQAvADAAMAAxADIAMAAyADMAMAAzADQA
NAAAAAIAAwAAAAUAAwAFADUANgAGAA0ADQAOABIADQASABUAFQAYABsAFQAbAB0AHgAhACQAHgAkACcAHgAnADcAHgA3ADgAHgA4
ACgAHgAoAC0AMAA0AAIAMAACADkANQA2AA0ANQANABUAOgAeAC0AOgAtADAAAwA1ABUAHQA6ADAAHQAwADkAOwADABUAFQAdADkA
FQA5ADsAPAA9AD4APAA+AD8APAA/AEAAPABAAEEAQgBDAEQAQgBEAEUAQgBFAEYAQgBGAEcASABJAEoASABKAEsASABLAEwASABM
AE0AIlkAAEsASQDc/k3+tPw4/gX95/1H/Yr9Ev7g/Y/+of0C/1j9Bv4a/fv88/w5/Y38aP0j/Or+cfzZ/7/8SADw/BQBZf1uAar9
wAH4/QgCTv5GAqz+pgEA/3oB9/6q//f+qAJL/6gCk/6gA5P+oAMKAGD8CgBg/JP+S/2T/kv9S//N/kv/Xv1y/tgATf7p/7D9Vv8P
/vb/S/9r/v3+8f20/iwA0/1nAP4AOQH+ADkBiQEcAv4A3v3+AP38WgAHA1oABwMqAv38KgLe/YkBtv6JAbb+/gCI//4AiP+JAWcA
iQEcAokBmgOTApoDagPWAWoD1gHdA9oA3QPaAGoDGf9qAxn/3QMh/t0DIf5qA2T8agNk/JMCIf6TAiH+TAIZ/0wCGf+TAtoAkwLa
AEwC1gFMAtYBkwIAAAEAAgAAAAIAAwAAAAMABAAAAAQABQAAAAUABgAHAAgACQAHAAkACgAHAAoACwAHAAsADAAHAAwADQAHAA0A
DgAHAA4ADwAHAA8AEAAQABEAEgAQABIAEwAQABMAFAAQABQAFQAWABcAGAAWABgAGQAWABkAGgAaABsAHAAaABwAHQAaAB0AHgAf
AAEAAAAfAAAAIAAhACIAAAAhAAAABgAGAAcAEAAjABYAGgAjABoAHgAjAB4AJAAjACQAJQAjACUAHwAhAAYAEAAVACMAHwAVAB8A
IAAmACEAEAAQABUAIAAQACAAJgAnACgAKQAqACsALAAqACwALQAqAC0ALgAvACwAKwAvACsAMAAvADAAMQAxADIAMwAxADMANAA1
ACcAKQA2ACoALgA2AC4ALwAvADEANAAvADQANQAvADUAKQAvACkANgA3ADgAOQA5ADoAOwA5ADsAPAA9AD4APwA9AD8AQABAAEEA
QgBAAEIAQwBDAEQARQBDAEUARgBHAEgASQBHAEkASgBKADcAOQBKADkAPABKADwAPQBKAD0AQABAAEMARgBAAEYARwBAAEcASgAx
mwAAtgCuAPD+qgIa/6oCTP/yApL/qgKY/qoCmP4qAuf9rQIF/a0Cl/w0Ah781gFn/CIBzvx5ASz96wEs/QYB4/0GAeP9+gFE/ngB
t/4PAp7+JAJC/5cBQv8FArn+BQK5/hcBGgEXARoBqAFwAUMBuAGUAfkB+AH5AQYBsAIGAbACDQIEA58BWANIAeID0gFnAzIC8wKq
Aq4DqgKuA0wDsAJMA7AC2QP5AdkD+QFMAzQBTAM0AaoCugGqAhoB6wEaAQUCjgAFAo4AlwFCACQCLwEkAi8BqgJCAKoCQgDyAhYB
8gIWAXoDkv96A6n/wAMS/9cD2f5bA5r+BQOa/k4D4/1OA+P92QMs/dkDLP1OA0r8TgNK/K0Cmv6tApr+4wKS/yQCkv+XAX8BUgKS
//ICQgCXAZr9l/2a/e391vzt/dj82vzu/H/8Ef1X/Gv9Nfz8/Sv8jf8s/OL/OfwLAEz8KwBq/FMAy/yUAHz8xgAn/KYBcvwsArD8
2wIj/TwDf/2KA+j9xwIo/oQC1/3/AXH9kwE4/doA9vxTANX8WQD3/AAADv2x/zL9nv/j/H7/zPya/RD9H/9G/RQAiv2S/wL+ZAAC
/mQASf/gAMv+rQEo/0gCiv+sAt7//QEqAKsB7P9EAbT/ZABY/2QA/P+z//z/s/+A/3L/pv8v/23/lP8k/7P/Qf/Z/o7+8v6h/pb+
6/5O/rb+gf6O/n79Q/+t/Rn/9v1S/5r9l/9+/YT/fv38/yz9/P9Q/j8ALf4gAJL+2P/X/h0Aqf4/ALYCPwC2Am//lQNv/5UD7QBW
/O0AVvxv/9T8b/+z/47+0/3L/H79jv6i/d38LP0/ANT8Av6x/sT9j/8B/vgAUP5mAB/+rgDW/egAhv3xAfv9fwJX/tICnv4ZA+v+
YAIw/wAC3P6EAZD+mv6k/wf+/v+z/b//SP5g/4P94v7b/Zf+nv4h/zf/n/6Q/+f+8P5p/3L/9v8H/xcAAAABAAIAAwAEAAUABQAG
AAcABQAHAAgABQAIAAkACQAKAAsACQALAAwADAANAA4ADAAOAA8ADwAQABEADwARABIAEwAUABUAEwAVABYAEwAWABcAGAAZABoA
GAAaABsAGwAcAB0AGwAdAB4AHgAfACAAHgAgACEAHgAhACIAHgAiACMAIwAkACUAIwAlACYAJgAnACgAJgAoACkAKQAqACsAKQAr
ACwALQAuAC8ALQAvADAAMQAyADMAMQAzADQANQA2ADcANQA3ADgAOAA5ADoAOAA6ADsAOAA7ADwAPAA9AD4APgA/AEAAPgBAAEEA
QQBCAEMAQQBDAEQAQQBEAEUARQAAAAIABQAJAAwABQAMAA8ABQAPABIABQASAEYARwATABcAGwAeACMAGwAjACYAGwAmACkAGwAp
ACwAGwAsAEgAGwBIAC0AGwAtADAANAA1ADgAPAA+AEEAPABBAEUAPABFAAIAPAACAEkAAwAFAEYAGAAbADAAMQA0ADgAOAA8AEkA
FwAYADAAFwAwAEoASgAxADgASgA4AEkASgBJAAMASgADAEYASgBGAEcASgBHABcASwBMAE0ASwBNAE4ASwBOAE8ASwBPAFAASwBQ
AFEAUQBSAFMAUQBTAFQAUQBUAFUAUQBVAFYAUQBWAFcAWABZAFoAWABaAFsAWABbAFwAWABcAF0AWABdAF4AXgBfAGAAXgBgAGEA
XgBhAGIAXgBiAGMAZABlAGYAZABmAGcAZABnAGgAZABoAGkAagBrAGwAagBsAG0AbQBuAG8AbwBwAHEAbwBxAHIAbwByAHMAcwB0
AHUAcwB1AHYAcwB2AHcAdwB4AHkAdwB5AHoAegB7AHwAegB8AH0AegB9AH4AfwCAAIEAfwCBAIIAfwCCAIMAhACFAIYAhACGAIcA
hACHAIgAiACJAIoAiwCMAI0AiwCNAI4AiwCOAI8AkACRAJIAkACSAJMAkACTAJQAlACVAJYAWABeAGMAWABjAGQAbwBzAHcAbwB3
AHoAbwB6AH4AbwB+AJcAhACIAIoAjwCQAJQAVwBYAGQAVwBkAGkAVwBpAJgAbQBvAJcAbQCXAH8AbQB/AIMAbQCDAJkAmQCEAIoA
iwCPAJQAUQBXAJgAUQCYAJoAUQCaAGoAmwCLAJQAmwCUAJYAmwCWAJwASwBRAGoAigCbAJwAnQBLAGoAmQCKAJwAmQCcAJ4AngCd
AGoAngBqAG0AngBtAJkAnwCgAKEAnwChAKIAnwCiAKMAnwCjAKQAnwCkAKUAnwClAKYApgCnAKgApgCoAKkApgCpAJ8AqgCrAKwA
qgCsAK0ArQCuAK8ArQCvALAAsACxALIAsACyALMAsACzALQAsAC0ALUAsAC1AKoAsACqAK0AnJ8AAHIAeQAtABEAAQFrAQEB1gGN
/hEAjf6ZALf8mQC3/DIA3f0yAN39+P9Y/Pj/WPyC/939gv/d/UH/rvxB/6782v6N/tr+jf5p/+P+af/j/gz+vP8M/rz/af8tAAz+
AQFO/wEB6f8bAgb/YAKw/9cB0v+rAV7/RgGi/4v+DP6L/pv+t/yb/rf8Mv7d/TL+3f31/Vb89f1W/H39AQHv/W4B6f4FAVz+cwEG
/tcBkP6EAu/93f19/d39NP2u/DT9rvzN/Iv+zfyL/mL9LQBi/S0ABP0BAQT9AQFR/QgDUf3C/x39vP9i/eP+Yv32/sv8Gv+G/FX/
WPyq/zv8ZAAt/LoCL/w/A0f8fANs/LUDx/zUA1b9SQOC/cIAbAJAAQMDpwBuA4MAZQPu/mUDHv+kAzv+0wPh/WMDaf3zAtf8hgIs
/CQC/P1sAmH+yAIFAMgCuv9sAnz83gHB/I0BHv3GAR792AD+/W0B/v3WAeP+bQHj/tgA4/4RALz/EQC8/9YBLQBp/4QCn/7d//P8
4/7WAQEBO//9/+T8LQDWAfkB1gFNANr82gJsAvkBawEwAjL+mALc/NoC2ADLAun8AQHYAOMC+/wBAYYAhALp/0kDhgAAAAEAAgAD
AAQABQAFAAYABwAIAAkACgAIAAoACwAMAA0ADgAMAA4ADwAMAA8AEAARABIAEwARABMAFAAVABYAFwAYABkAGgAYABoAGwAYABsA
HAAYABwAFgAdAB4AHwAfACAAIQAiACMAJAAiACQAJQAmACcAKAAmACgAKQAqACUAJAAqACQAKwAsAC0ALgAsAC4ALwAsAC8AMAAx
ADIAMwAxADMANAAxADQANQA2ADcAOAA2ADgAOQA2ADkAOgA2ADoAOwA2ADsAPAA8AD0APgA8AD4APwA8AD8AQAA8AEAAQQBBAEIA
QwBEAEUARgBEAEYARwBEAEcASABIAEkASgBIAEoASwBIAEsATABIAEwATQBIAE0ATgBIAE4ATwBIAE8AUABIAFAAUQBSAE8ATgBS
AE4AUwBTAFQAVQBVAFYAVwBVAFcAWABZAFcAVgBZAFYAWgBaAFsAXABaAFwAXQADAAUABwADAAcACAADAAgACwADAAsADAADAAwA
EAADABAAEQADABEAFAADABQAXgBfABgAFgAdAB8AIQAdACEAIgAdACIAJQArACwAMAArADAAMQArADEANQBgADYAPABEAEgAUQBE
AFEAUgBEAFIAUwBEAFMAVQBEAFUAWABEAFgAYQBEAGEAWQBZAFoAXQAAAAMAXgAVAB0AJQAVACUAYgAqACsANQBjAGAAPABEAFkA
XQBEAF0AZABEAGQAAABEAAAAAgBEAAIAZQABAAAAXgABAF4AFQAWABUAYgAWAGIAJgAWACYAKQBfACoANQBmAGMAPABmADwAQQBn
AEQAZQBnAGUAaABfABYAKQBfACkAaQBqAGYAQQBrAGcAaABrAGgAAQBsAGoAQQBtAGsAAQBtAAEAFQBuAGwAQQBuAEEAQwBvAG0A
FQBvABUAFwBvABcAcAA1AG4AQwA1AEMAcQBxAG8AcABfADUAcQBfAHEAcABwlAAAfQB7AJYBJv5LAib+SwKm/lX/KPweACj8HgB0
/X0AdP19AEP8MgFD/DIBdP2WAXT9lgFD/EsCQ/xLAnT9rwLy/FEC7vx5Aov8kAIk/AUDLvxTA1X8eAOS/IQD6fyEA1//Vf9f/x4A
Jv4eAKb+fQCm/n0AJv4yASb+MgGm/pYBpv6yAnT9sgKm/rICJv49/dD9+Pw+/2X8Gv+O/Fv+ovyo/av+2f0D/y3/aP5R/yL++v32
/vkBoQAsAmIBCAMsAiwCU/9kAv7+3gIY/twDYf3cAyL9ywEA/NMBUfyKAZX8NAGi/EABovz/AFD9/wBQ/WgAVPxoAFT8mP9Q/Zj/
UP1d/TP8L/1n/FT8GP/d/Af/qv0a/oD9Gv6Y//T+mP/0/mgAGv5oABr+/wDX/v8A1/7LAc7+ywHb/toBG/+BAU//IwHH/3MBOgDP
AToAdwGUAncBlALNAXkDJwG4A5QBAAT3AWQDUQLLAsYCPwJMA8UB2gPsANoDd/xOAuH95gKn/ssB2vzTAij9WgNP/lYCjP9gAhgA
2gKQAFwDKf+l/6f/MwCn/5IA9/8zAH8Apf9/ACEBKf8hAff/kgC4AKX/OgExADoBkgCOATEAFAKl/xQCIQG4ACEBjgGSAE8Cpf/P
AjEAzwKSACUDMQCsA6X/rAMhAU8CIQElA5IAAAABAAIAAwAEAAUABgAHAAgABgAIAAkACgALAAwACgAMAA0ADgAPABAADgAQABEA
DgARABIADgASABMADgATABQADgAUABUADgAVABYAFwADABgAFwAYABkAFwAZABoAGgAbABwAGgAcAB0AHgAAAAIAGAADAAUAGAAF
AAYAGAAGAAkAGAAJAAoAGAAKAA0AGAANAB8AHwAOABYAFgAXABoAFgAaAB0AFgAdAB4AFgAeAAIAFgACACAAFgAgACEAIQAYAB8A
IQAfABYAIgAjACQAIgAkACUAIgAlACYAJwAoACkAJwApACoAKwAsAC0ALgAsACsAKwAvADAAKwAwADEAKwAxADIAMwA0ADUAMwA1
ADYAMwA2ADcAMwA3ADgAMwA4ADkAOgA7ADwAOgA8AD0APgA/AEAAPgBAAEEAPgBBAEIAPgBDAEIAPgBDAEQARABFAEYARABGAEcA
SABJAEoASABKAEsASABLAEwATQBOAE8ATQBPAFAAUABRAFIAUABSAFMAUwBUAFUAUwBVAFYAUwBWAFcAUwBXAFgAUwBYAFkAUwBZ
AFoAUwBaAFsAXAA0ADMAXAAzAF0AXgAzADkAXgA5ADoAPQA+AEQAPQBEAEcAPQBHAEgATABNAFAATABQAFMAXwBcAF0AOgA9AEgA
OgBIAEwAYABfAF0AXgA6AEwAMgBgAF0AMgBdAGEAMgBhAF4AMgBeAEwAKwAyAEwAKwBMAFMAYgArAC0ALgArAFMALgBTAFsAYwBi
AC0ALQAuAFsALQBbAGQALQBkAGMAZQBmAGcAaABmAGUAaABlAGkAaABpAGoAawBlAGcAawBnAGwAbABoAGoAbABqAGsAbQBuAG8A
cABuAG0AcABtAHEAcABxAHIAcwBtAG8AcwBvAHQAdABwAHIAdAByAHMAdQB2AHcAeAB2AHUAeAB1AHkAeAB5AHoAewB1AHcAewB3
AHwAfAB4AHoAfAB6AHsAa5oAAL4AuADV/LT8Cf1I/Rz9pf2i/Mn9ivxf/W/8FP0q/LT8j/xT/OP9wPzE/Wz9pv3F/TX9rP1a/R79
bP2d/Jr+Av1n/oz9Qv7R/dn9sP0L/kD9Lf7Y/Lf87/2D/ZX/g/3S/4P99f6D/Tb/g/1Y/oP9mf4L/lj+Vf/v/T7/Rf3f/uj9gf6+
/bv+YP3k/gT9Ov8y/Qz/0fx2/tH8kP6O/Jz+R/xE/0r8kP9k/L3/lfzf//j83/6Z/r7/mf6+//X+3/71/t/+Nv+z/zb/s/+V/9/+
lf/f/tL/8v/S//L/OwA3/TsAc/15AKT9vwDs/VYBNf2gARL9VQHk/BABZfykANv8OwC3/DsAC/7S/wv+Nv8L/pn+Jf/t/A4AWP4L
/pX/C/71/t/+WP5A/40AGP8rAfT+fAEt/lIBWv7UAG7+XgCtALAAXAA/ASkAhwF0/0oBvP/YAO7/bQB9AL78qgBM/bgApf1AAMn9
FgAd/dv/vvxAAGL8kAHA/GoBbP1HAcX91wCs/QQBIP0YAZ/8SQL9/BICjP3sAdT9hAGw/bgBPf3aAdH88wI6/YgC5v0nArr9ZAJd
/ZACBP1ZAO/9IwGV/yMB0v8jAfX+IwE2/yMBWP4jAZn+ugFY/g4D7/2uAtj8IQLe/D0ClPxLAkn8FQNM/EgDXPxtA3X8nAPD/MAD
cP3WA1j+kAKZ/pUDmf6VA/X+kAL1/pACNv+KAzb/igOV/5AClf+QAtL/tAPS/7QDOwBZADsAugHS/7oBNv+6AZn+1gLo/LoBlf+6
AfX+9AI1/ZACWP5d/ZEBW/4eA1v+UANb/osCW/7AAlv++gFb/i8Ctv/6AYICkQHsAf4AcQGJAc0ASAEcAewAVwGTALgBuwDJAV4A
ugJfAP8CdAA0A5oAWwPZAHQDIgGZA/oBnwAvApICLwKSAosCnwCLAp8AwAKQAsACkAIeA58AHgOfAFAD5AJQA+QCuQNd/bkDtv9Q
A7b/wAK2/y8CLwL/ALb/HgO2/4sCRgIJAVoCIAGfAPoBAAABAAIAAAACAAMAAAADAAQAAAAEAAUAAAAFAAYAAAAGAAcACAAJAAoA
CAAKAAsACAALAAwACAAMAA0ADgAPABAADgAQABEADgARABIADgASABMAFAAVABYAFAAXABgAFAAZABoAGwAZABQAGwAUABwAHQAe
AB8AHQAfACAAHQAgACEAHQAhACIAIwAkACUAIwAlACYAIwAmACcAIwAnACgAIwAoACkAIwApACoAKwAsAC0AKwAtAC4ALwAwADEA
LwAxADIAMwA0ADUAMwA1ADYANgA3ADgANgA4ADkANgA5ADoANgA6ADsANgA7ADwANgA8AD0ANgA9AD4APgA/ABQAPgAUABYAPgAW
AEAAFQAUABgAFQAYAEEAFwAUABoAFwAaAEIAQgAbABwAQwAjACoAQwAqAEQAMgAzADYAMgA2AD4AMgA+AEAAMgBAAEUARQAVAEEA
RgAXAEIARgBCABwAIgBDAEQALwAyAEUALwBFAEEALwBBAEYAHQAiAEQALgAvAEYAHAAdAEQAHABEAEcAKwAuAEYARgAcAEcARgBH
ACsASABJAEoASABKAEsASABLAEwASABMAE0ATgBPAFAATgBQAFEATgBRAFIATgBSAFMAVABVAFYAVABWAFcAVABXAFgAVABYAFkA
VABZAFoAWwBcAF0AWwBdAF4AWwBeAF8AWwBfAGAAYQBiAGMAYQBjAGQAYQBkAGUAYQBlAGYAZwBoAGkAZwBpAGoAZwBqAGsAbABt
AG4AbABvAHAAbABxAHIAcwBxAGwAcwBsAHQAdQB2AHcAdQB3AHgAdQB4AHkAdQB5AHoAdQB6AHsAdQB7AHwAfAB9AH4AfwCAAIEA
fwCBAIIAgwCEAIUAgwCFAIYAhwCIAIkAhwCJAIoAigBsAG4AigBuAIsAbQBsAHAAbQBwAIwAbwBsAHIAbwByAI0AjQBzAHQAjgB1
AHwAjgB8AH4AhgCHAIoAhgCKAIsAhgCLAI8AjwBtAIwAkABvAI0AkACNAHQAkQCOAH4AgwCGAI8AgwCPAIwAgwCMAJAAdACRAH4A
dAB+AJIAggCDAJAAkAB0AJIAkACSAH8AkAB/AIIAkwCUAJUAkwCWAJcAkwCYAJkAmgCYAJMAmgCTAJsAnACdAJ4AnACeAJ8AnACf
AKAAnACgAKEAnAChAKIAnACiAKMAnACjAKQAnACkAKUAnAClAKYApgCnAKgAqQCqAKsAqQCrAKwArQCuAK8ArQCvALAAsQCyALMA
sQCzALQAtACTAJUAtACVALUAlACTAJcAlACXALYAlgCTAJkAlgCZALcAuACcAKYAsQC0ALUAsQC1ALkAuQCUALYAugCWALcAuwC4
AKYAuwCmAKgAsACxALkAsAC5ALYAsAC2ALoAsAC6ALcAsAC3AJoAvAC7AKgArQCwAJoAmwC8AKgAmwCoAL0ArACtAJoAmgCbAL0A
mgC9AKkAmgCpAKwAV5wAAJMAkwAC/dj8M/0V/o/8OP57/I79YPwY/Tf8svwT/Hn8rPwj/Nb8ZPzy/TX93/0s/lD9G/5c/Ub9Vv2E
/O79lPy9/kr9if4w/gH+Gf4r/lP9O/6d/Mz+tvyYAQr+NgIK/jYCCP+UAgr+LQEK/i0BU/2UAlP9lAIn/E0DJ/xNA1P93gNT/d4D
Cv5NAwr+TQMI/78DCP+/A7L/TQOy/00DRwBcAz8ArAOiAO0D3wA8A0MBmQLIAcEDyAHBA4sC2AKLAooDeAPDAsYDhwJFAz4CyALD
AosCCgKLAgoC3QMwAd0DMAGLAoMAiwL/ANICvwBKA2IAxAO8/2oDCgD8AkYAiwKF/4sChf/IAa0AyAELADwBWf/SANv/RwBR/8H+
Uf/IAYv+yAED/84Cff4rA1f+HgPA/R4D6v3AAxP93QPf/AoDpPxmAlT8xwFC/cgBgf1fAvz9XwLA/cgBE/xlAYf8DQGH/Hf+O/14
ADv9DQGY/Q0BmP14AC/+eAAv/g0BO/0y/zv9x/+Y/cf/mP0y/y/+Mv8v/sf/lP4y/xIAqP4e/3f+Af9W/iD/Rf6z/h/+7P6X/RD/
Fv2e/0v9T/8o/p7/7/3A/x3+e//s/DH/vvxk/4L8nv8j/BoAevxRAK78sgAo/dwAbv0jAQ3+QAFm/n0Bm/8MAbT/dQCw/5QANAAS
AEwApQC9ADABSgEwASIACgIiAAoCbQGgAs8AQQNQAJQCUACUArL/mAGy/5QCCP+U/g0BlP7H/38AWP4xALb9v/8k/ZT+eAA8AAj/
pf94/7IACP8AAAEAAgAAAAIAAwAAAAMABAAAAAQABQAAAAUABgAAAAYABwAAAAcACAAJAAoACwAJAAsADAAJAAwADQAJAA0ADgAP
ABAAEQAPABEAEgAPABIAEwAPABMAFAAVABYAFwAYABkAGgAYABoAGwAbABwAHQAbAB0AHgAeAB8AIAAeACAAIQAiACMAJAAiACQA
JQAmACcAKAAoACkAKgAoACoAKwArACwALQArAC0ALgAuAC8AMAAuADAAMQAuADEAMgAuADIAMwA0ADUANgA0ADYANwA4ADkAOgA4
ADoAOwA4ADsAPAA4ADwAPQA4AD0APgA+AD8AQAA+AEAAQQBCAEMARABFAEYARwBHAEgASQBHAEkASgBHAEoASwBLAEwATQBLAE0A
TgBLAE4ATwBLAE8AUABLAFAAUQBLAFEAUgBLAFIAUwBUAFEAUABUAFAAVQBUAFUAVgBWAFcAWABWAFgAWQBaAFsAXABaAFwAXQBX
AF4AXwBgAGEAYgBgAGIAYwBkAF4AVwBlAFcAZgBlAGYAZwBlAGcAaABoAGkAagBoAGoAawBoAGsAbABoAGwAbQBtAG4AbwBwAHEA
cgBwAHIAcwBwAHMAdABwAHQAdQBwAHUAdgBwAHYAdwBwAHcAeABwAHgAeQB5AHoAewB5AHsAfAB8AH0AfgB+AH8AgACAAIEAggCA
AIIAgwCDAIQAhQCFAIYAhwCHAIgAFQCHABUAFwCHABcAiQAYABsAHgAYAB4AIQAYACEAIgAYACIAJQAYACUAJgAmACgAKwArAC4A
MwArADMANAArADQANwArADcAOAArADgAPgArAD4AQQArAEEAQgBHAEsAUwBHAFMAVABHAFQAVgBHAFYAWQBHAFkAWgBHAFoAXQBH
AF0AigBYAFcAXwBYAF8AYABYAGAAYwBYAGMAiwCMAGUAaACMAGgAbQCMAG0AbwCMAG8AjQCOAHAAeQB5AHwAfgCFAIcAiQCFAIkA
GACFABgAJgCFACYAKwBFAEcAigBFAIoAjwCPAFgAiwCNAI4AeQCDAIUAKwCDACsAQgBFAI8AiwBFAIsAZABFAGQAVwBFAFcAZQBF
AGUAkACMAI0AeQCAAIMAQgCAAEIARACRAEUAkACRAJAAkgCSAIwAeQCSAHkAfgB+AIAARAB+AEQAkQB+AJEAkgBpcAAApACaAMT8
VP4s/Kj89vxD/F79i/29/eT+C/1I/3kC5fzmAuX85gKi/tkA5fzVAFD9KwA7/XsA5/30/wf+0QAH/tEAf//V/X//1f0H/on+mP6J
/u7+FADu/hQAmP61/gf+K/7l/VP+cv1s/gf9Fv83/dH+B/6+/wf+ff9C/cj/L/2c/e78wv05/MkApPzJAEH86QNB/OkD5fyyA+X8
DgE8/w4B5fyUAeX8lAGi/s8Bov7PAeX8PgLl/D4Cov55AqL+sgM8/yUDov4lA+X8AQFoAJT9aACU/cT/AQHE/z79HwGe/H0BF/zc
AJ/8gAAL/SEAmv3VAL4DHgAyAyMBnQLiAOQCXgAyAk0AgAI4AcsDOAHLA+gBvgLoAb4CcwKqA3MCqgMdA74CHQO+AscDDgLHAw4C
HQM0AR0DNAFzAg4CcwIOAugBGAHoARgBOAG8ATgBgQE8AA4BMwA0AX3/LAO8/0sDX//pA6n/L/5EAS/+fgOm/X4Dpv3zAlb9PQPG
/KEDN/wKA7L8qgIT/UkCpv3vAv0ArwD9AHMDcABzA3AARAEpAEQBKQCWAVsAlgFbAO8BKQDvASkAMgJVADICVQCKAikAigIpAMsC
WwDLAlsAIwMpACMDKQB+A8//fgPP/yMDo/8jA6P/ywLP/8sCz/+KAqf/igKn/zICz/8yAs//7wGj/+8Bo/+WAc//lgGQ/0QBkP/D
Aw7/wwMO/0QByP6WAfv+lgH7/u8ByP7vAcj+MgL0/jIC9P6KAsj+igLI/ssC+/7LAvv+IwPI/iMDyP5+A27+fgNu/iMDQv4jA0L+
ywJu/ssCbv6KAkb+igJG/jICbv4yAm7+7wFC/u8BQv6WAW7+lgGm/a8Az/9EAW7+RAHI/kQBAAABAAIAAAACAAMAAAADAAQAAAAE
AAUABgAHAAgACQAKAAsACwAMAA0ADQAOAA8AEAARABIAEAASABMAEAATABQAFQASABEAFQARABYAFgAXABgAFgAYABkAFgAZABoA
FgAaABsAHAAdAB4AHgAfACAAHgAgACEAIQAiACMAIQAjACQAIQAkACUAJgAnACgAJgAoACkAJgApACoAKgArACwAKgAsAC0ALgAG
AAgADwAQABQADwAUABUAFQAWABsAFQAbABwALwAmACoALwAqAC0ALwAtAC4ALwAuAAgALwAIADAALwAwADEADQAPABUADQAVABwA
DQAcAB4AJQAvADEACwANAB4ACwAeACEAIQAlADEAIQAxAAkAIQAJAAsAMgAzADQAMgA0ADUANgA3ADgANgA4ADkANgA5ADoANgA6
ADsAPAA9AD4APAA+AD8APAA/AEAAQQBCAEMAQQBDAEQAQQBEAEUARQBGAEcARQBHAEgASABJAEoASABKAEsASwBMAE0ASwBNAE4A
TwBQAFEATwBRAFIATwBSAFMAUwBUAFUAUwBVAFYAVgBXAFgAVgBYADwAVgA8AEAAQABBAEUAQABFAEgAQABIAEsAQABLAE4AQABO
AE8AQABPAFMAQABTAFYAWQBaAFsAWQBbAFwAXABdAF4AXABeAF8AXABfAGAAXABgAGEAXABhAGIAYwBkAGUAYwBlAGYAYwBmAGcA
aABpAGoAaABqAGsAbABtAG4AbABuAG8AcABxAHIAcAByAHMAcwB0AHUAcwB1AHYAdgB3AHgAdgB4AHkAegB7AHwAegB8AH0AfgB/
AIAAfgCAAIEAggCDAIQAggCEAIUAhgCHAIgAhgCIAIkAigCLAIwAigCMAI0AjgCPAJAAjgCQAJEAkQCSAJMAkQCTAJQAlACVAJYA
lACWAJcAmACZAJoAmACaAJsAnACdAJ4AnACeAJ8AWQBcAGIAWQBiAKAAWQCgAGMAcABzAHYAcAB2AHkAcAB5AHoAcAB6AH0AcAB9
AH4AcAB+AIEAcACBAKEAjgCRAJQAjgCUAJcAjgCXAJgAjgCYAJsAjgCbAJwAjgCcAJ8AjgCfAKIAogBZAGMAbwBwAKEAjQCOAKIA
bABvAKEAigCNAKIAawBsAKEAiQCKAKIAaABrAKEAhgCJAKIAZwBoAKEAowCGAKIAowCiAGMAYwBnAKEAYwChAIIAYwCCAIUAYwCF
AKMAJ1kAACkAJwB/ANYDbP/WA2f/lQJX/6EBVvyhAVb8nAAt/5wAofw3/S78/vya/Jn86/wq/Ln9nvxl/iP9sP5r/S//A/6U/6b+
AQCp/4wAif46AZL9xAEG/RECx/y6Aln8FwMq/GsDp/zSAxj9cgND/cMCrv11Au396AF8/rwAnACjA5wAowOhAWYAoQF4AJQC1v6R
/3z+5/5D/pb+Zv23/akBzP47AXn/uf3+/QAAAQACAAAAAgADAAMABAAFAAMABQAGAAcACAAJAAcACQAKAAcACgALAAcACwAMAAcA
DAANAAcADQAOAAcADgAPABAAEQASABAAEgATABAAEwAUABAAFAAVABAAFQAWABAAFgAXABcAGAAZABcAGQAaABcAGgAbABcAGwAc
AB0AHgAfAB0AHwAgACAAIQAAACAAAAADACAAAwAGACAABgAiACAAIgAjACAAIwAkACUABwAPACUADwAQABAAFwAcABAAHAAmABAA
JgAnABAAJwAdABAAHQAgABAAIAAkABAAJAAoABAAKAAlAClZAAAuACwAoQOXA1T8lwNU/JQCYf+UAmH/EgGV/BIBlfwQAD7/EAAL
/aP9GfxM/XH83/y3/Gn8Lf2S/Pz97fxV/iD97v6O/S7/yf2Z/0X+CQAL/5UAJP4GAaL9RgFo/dUBAf0lAtX81gKK/DgDa/yIA+z8
5wNh/X4Dff3BAsX9bgLx/doBWv6rABAAaAMQAGgDEgFuABIBbgCUAqEDlAIQ/4f/cP3W/ZkBlv4qAR7/+gBq/8f+AP9c/oH+GP5F
/gAAAQACAAAAAgADAAQABQAGAAQABgAHAAgACQAKAAgACgALAAgACwAMAAgADAANAAgADQAOAAgADgAPAAgADwAQAAgAEAARAAgA
EQASABIAEwAUABIAFAAVABIAFQAWABIAFgAXABIAFwAYABIAGAAZABIAGQAaABoAGwAcABoAHAAdABoAHQAeABoAHgAfACAAIQAi
ACAAIgAjACQAJQAAACQAAAADACQAAwAEACQABAAHACQABwAmACcACAASABIAGgAfABIAHwAoABIAKAApABIAKQAqABIAKgAgABIA
IAAjABIAIwAkABIAJAAmABIAJgArABIAKwAsABIALAAtABIALQAnACxnAAAoACgAdP+L/n8Ai/5/AFsAGgFm/88Bi/4r/ov+Cfwt
/mv8yP3B/Fv9bP3W/Qv+av4L/ov9dP+L/XT/Jvx/ACb8fwCL/dwBi/3cAX3+gQLi/TQDY/2PA9z99wNG/hwD1P5UAor/pQFcABYB
QgGdA0IBnQNDAn8AQwJ/ANoDdP/aA3T/QwJd/EMCXfxCAd/+QgHg/L/+2v5k/3T/VwCm/Xr/Uv5UAAAAAQACAAIAAwAEAAUABgAH
AAUABwAIAAUACAAJAAUACQAKAAUACgALAAUACwAMAAwADQAOAAwADgAPAA8AEAARABEAEgATABEAEwAUABEAFAAVABEAFQAWABEA
FgAXABEAFwAYABEAGAAZABkAGgAbABkAGwAcABwAHQAeABwAHgAfAB8AIAAhAB8AIQAiACMABgAFACMABQAkACMAJAAlACUAAAAC
AAQABQAMAAQADAAPAAQADwARAAQAEQAZAAQAGQAcAAQAHAAfACYAIwAlAAIABAAfAAIAHwAiAAIAIgAnACcAJgAlACcAJQACABFP
AAAtACsAEP+FAxb+1QOu/e0CLf0TApv8TwH++6wAUPwnAJH8ov89/WEAPf0w/Df+MPw3/tT94f4b/V7/nv3T/zj+QADi/qMAm/+j
ACv8mwEr/JsBx//3AQT/XgJQ/s0Crv1FAyX9nAOU/QIE8f1vA4f+5gI//24CDwAKAu0AwwPtAMMD4QGbAeEBmwG+A6MAvgOjAOEB
if7hAYn+7QBAAO0AN/7MAa3+pwLY/xAAW/9A/8/+h/43/vH9AAABAAIAAAACAAMAAAADAAQAAAAEAAUAAAAFAAYAAAAGAAcAAAAH
AAgACAAJAAoACAAKAAsACwAMAA0ACwANAA4ACwAOAA8ACwAPABAAEAARABIAEAASABMAEwAUABUAEwAVABYAEwAWABcAEwAXABgA
EwAYABkAEwAZABoAEwAaABsAEwAbABwAEwAcAB0AHQAeAB8AHQAfACAAIAAhACIAIAAiACMAIwAkACUAIwAlACYAJwAoAAAAJwAA
AAgAEAATAB0AEAAdACAAEAAgACMAEAAjACYAEAAmACkAEAApACoAEAAqACsAEAArACwALAAnAAgALAAIAAsALAALABAAl2cAADcA
MwCN/iQCjf7ZA5j92QOY/SQCSvwkAkr8NwF0/TcBe/wN/w/8fv5g/O/9jfyI/db87P0c/WH+mP1x/5j9J/yN/if8jf7a/zH/0v7P
/6z/jf4VAY3+NwGj/zcBo/8kAjL9dgDe/Ln/PAIkAjwC2QM+AdkDPgEkAuT/JALk/zcBFgE3AdL/zv5E/zD+n/+r/dP/Sf04ALz9
lwBD/u4A2v4+AX7/PgEn/DwCJ/w8AnX/sAJf/jQDff2NA+f98QNB/oED2f4YA5L/vAJgAG8CNwGwAzcBsAMkAsAAXQBSAIv/AAAB
AAIAAAACAAMAAwAEAAUAAwAFAAYABwAIAAkABwAJAAoABwAKAAsABwALAAwABwAMAA0ADQAOAA8ADQAPABAAEAARABIAEAASABMA
FAAVABYAFAAWAAAAFAAAAAMAFAADAAYAFAAGABcAFAAXABgAFAAYAAcAFAAHAA0ADQAQABMADQATABQAGQAaABsAGQAbABwAHAAd
AB4AHAAeAB8AIAAhACIAIAAiACMAIAAjACQAIAAkACUAIAAlACYAIAAmACcAJwAoACkAJwApACoAKgArACwAKgAsAC0AKgAtAC4A
KgAuAC8AKgAvADAAKgAwADEAKgAxADIAMgAzADQAMgA0ABkAMgAZABwAMgAcAB8AMgAfADUAMgA1ADYAMgA2ACAAMgAgACcAMgAn
ACoAjnAAAGcAWwBjAM//dACDAGf/gwBR/6j/Jv/q/gP/lf7T/kf+lP4A/tf8Jv0r/AD9d/yW/LD8JPzu/X78Rv6i/Nv+8/wa/yD9
g/+C/fP/K/5CAJ/9cABi/d4A+fwfAcz8tQGB/AwCY/xGAyT8hQOm/NUDGv3OAj39YAJZ/f8Bfv2qAar9mQAE/0X+wP3i/Yb9aP1T
/WAB3v0hARr+vgCt/kn+1v6b/pr/zf3d/6X9df9q/RT/Hv3A/sD8fP57/QH+xP00/hv+kP7WATf+4QKL/+cB2f+AASj/BgGD/l4A
SQNtANwDZ//cA1H/DAMn/1oCBP8NAtX+xgGZ/ocBeP3vAEn8qQCR/EMAxfzX///9KADn/pIAJf+8AIv/FwH4/7YBQwAzAXAA+gDa
AJgAGAFuAKgBKQD7AQ4AJAPT/18DTQCrA7wAsQLbAEgC9gDrARcBlACJAkz+TgHs/RsBUwFyARcBqwG4ADYCV/5QAqj+DAPg/U0D
uf3sAoD9kgI3/UQC3PwGAo79gwHV/bQBKv4NAuUBvAHnAhQD+AFWA5QBpAIeAf0BAAABAAIAAAACAAMAAAADAAQAAAAEAAUAAAAF
AAYAAAAGAAcACAAJAAoACAAKAAsACAALAAwACAAMAA0ACAANAA4ACAAOAA8ACAAPABAAEQASABMAEQATABQAEQAUABUAEQAVABYA
EQAWABcAEQAXABgAEQAYABkAGQAaABsAGQAbABwAGQAcAB0AGQAdAB4AHwAAAAcAHwAHACAAHwAgACEAIgAIABAAIgAQABEAEQAZ
AB4AEQAeACMAEQAjACQAEQAkACUAEQAlAB8AEQAfACEAEQAhACIAJgAnACgAJgAoACkAJgApACoAJgAqACsAJgArACwAJgAsAC0A
JgAtAC4AJgAuAC8AMAAxADIAMAAyADMAMAAzADQANQA2ADcANQA3ADgANQA4ADkANQA5ADoANQA6ADsANQA7ADwAPQA+AD8APQA/
AEAAPQBAAEEAPQBBAEIAPQBCAEMAPQBDAEQAPQBEAEUARQBGAEcARQBHAEgARQBIAEkARQBJAEoARQBKAEsARQBLAEwARQBMAE0A
TQBOAE8ATQBPAFAATQBQAFEAUgA1ADwAUgA8AFMAVAA9AEUARQBNAFEARQBRAFUARQBVAFYARQBWAFcARQBXAFIARQBSAFMARQBT
AFQAWABZAFoAWABaAFsAWABbAFwAWABcAF0AWABdAF4AWABeAF8AWABfAGAAWABgAGEAYgBjAGQAYgBkAGUAYgBlAGYADmYAADMA
NwDc/20A1QDEAdUAzgKbAsQB0//E/8sA0v/VAOEAmwLS/7j/F/+D/2z+rP40/Vn+8fy//qP8GP9J/FH/dvy0/9n8JwB//XcAM/6r
AO/+bwJL/VEBTf2HAdb8qQFa/KkCZfz5Anb8OQOT/GcDvPx8A9/8jwMi/d3/twObAs4CmwLhACz/yv2SAlr9lQO3A5sCe/2bAu/+
a/za/VT9jQFU/bUCVP11/1T9rABj/nX/VP3a/VT9kP5r/JoDY/61AmP+rABM/5D+TP+aA2P+jQEAAAEAAgADAAEAAAAAAAQABQAA
AAUABgAHAAUABAAHAAQACAAHAAgACQAKAAsADAAKAAwADQAKAA0ADgAKAA4ADwAKAA8AEAAKABAAEQAKABEAEgATABQAFQATABUA
FgATABYAFwATABcAGAATABgAGQATABkAGgATABoAGwATABsAHAAdAAAAAgAdAAIAHgADAAAABgADAAYAHwAgAAoAEgAhABMAHAAi
AB0AHgAiAB4AAwAiAAMAHwAiAB8ABwAJACAAEgAjACEAHAAjABwAIgAHAAkAEgAHABIAJAAkACMAIgAkACIABwAlACYAJwAlACgA
KQAqACgAJQAlACsALAAtACUAJwAtACcALgAmACUAKQAmACkALwAqACUALAAqACwAMAAqADAAMQAxAC0ALgAxAC4AMgAyACYALwAv
ACoAMQAvADEAMgCpXAAAJQAjAAH+I/z9/lj9/f5Y/v3+I/z9/nf8RwJ3/EcCK/xPAyv8TwM4/5L/AgDWAwIA1gPyAHT88gB0/AIA
Zf4CANX8Vv4q/O/9yPwf/Wv9iP0B/gL+9v1m/2/91v5HAlj9Ev84/0cCWP6lAHgCpQDdA6D/3QOg/3gC5/14Auf9iQPn/IkD5/yR
AWkDkQFpA4kDXgKJA14CeAIAAAEAAgAAAAMABAAFAAYABwAFAAcACAAJAAoACwAJAAsADAAMAA0ADgAPABAAEQAPABEAEgAPABIA
EwATAAAAAgABAAAABAABAAQABQAJAAwADgAJAA4AFAAJABQAFQAJABUADwAJAA8AEwAWAAEABQAWAAUACAAXAAkAEwAXABMAAgAX
AAIAGAAYABYACAAYAAgAFwAZABoAGwAZABsAHAAdAB4AHwAdAB8AIAAdACAAIQAhACIAIwAhACMAJAAhACQAGQAhABkAHAAhABwA
HQA3dQAAOgA8AMj/RwLGAEcCxgDWAln9IQBV/vAAVf6GAcj/hgHI//AAxgDwAMYAhgFAAvAAnv8hAIf/jv/M/I7/zPyt/jX/rf6B
/Xv9cvw3/b/8zfz2/Fr8dP16/E3+w/yp/uz8Q/9J/YL/ff3q/+39EwAq/lMArf7NATv9gwBK/boA2vzVAGP85AFi/GMCbPy6Aon8
9QK3/BYD4/wzAyP9VwOv/XYDe/6OA47/Wf2mA1X+RwJV/tYCyP/WAkAChgFK/tD9GQJO/UcDpgNAAtYCQAJHAtf+Nv47Anj9RwMh
AFMCvf2nACEAewKt/pAAjv8AAAEAAgADAAQABQAGAAcACAAGAAgACQAKAAQAAwAKAAMACwAMAA0ADgAMAA4ADwAQABEAEgAQABIA
EwAQABMAFAAQABQAFQAQABUAFgAQABYAFwAQABcAGAAQABgAGQAQABkAGgAQABoAGwAcAB0AHgAcAB4AHwAcAB8AIAAcACAAIQAc
ACEAIgAcACIAIwAcACMAJAAcACQAJQAlACYAJwAlACcAKAApAAMAKgApACoAKwApACsALAAsAAAAAgAqAAMABQAqAAUABgAqAAYA
CQAqAAkALQAuABAAGwAvABwAJQAwACkALAAwACwAAgAwAAIAMQAwADEAMgAyACoALQAzAC4AGwA0AC8AJQA0ACUAKAA1ADAAMgA1
ADIALQA1AC0ACgAPADMAGwA2ADQAKAA3ADUACgA3AAoACwA3AAsADAA3AAwADwA3AA8AGwA4ADYAKAA4ACgAOQA5ADcAGwA5ABsA
OAB9WQAAQgBAAFYBjgEJAY4BCQGaAEv/mgBL/6v/CQGr/+QAHv3e/yL9FACm/DkAKvznAC/8VgFA/K0BY/zlAZv8+wHW/AQCI/0F
Aqv/1QOr/9UDmgAFApoABQIUAeICBAKiAwYD/gKCA8wCcwOT/3MDk/+MAiQCjALBAQUCBQEt/Tj8xP5R/YX/uP1RAe/9HP8G/Vn+
Fv2c/pb8Kv0y/On8hPyM/Mn8Ivw5/XD8nv3K/Pn9MP1J/qT9sv49/QT/3fyb/6j9OP8T/rb+hf73/kb/Kv8hAE//FwFn/ycC0v5A
Auj9PAIy/sUDR/3eA//8PAIr/DwCK/xRAdH8UQGK/UT+8vx5/Wv+UQFD/df9Ov4jAAAAAQACAAIAAwAEAAIABAAFAAYABwAIAAYA
CAAJAAYACQAKAAYACgALAAYACwAMAAYADAANAAYADQAOAAYADgAPABAAEQASABAAEgATABQAFQAWABQAFgAXABQAFwAYABgAGQAa
ABgAGgAbABwAAAACABwAAgAFABwABQAdAB0ABgAPAB0ADwAQAB0AEAATAB0AEwAUABQAGAAbABQAGwAcABQAHAAdAB4AHwAgACEA
HwAeAB4AIgAjACQAJQAmACQAJgAnACQAJwAoACQAKAApACQAKQAqACQAKgArACwALQAuACwALgAvACwALwAwADAAMQAyADAAMgAz
ADAAMwA0ADAANAA1ADYANwA4ADYAOAA5ADkAOgA7ADkAOwA8ADwAHgAgACEAHgAjACEAIwA9AD4AJAArACsALAAwACsAMAA1ADYA
OQA8ADYAPAAgADYAIAA/AEAAPgArADUANgA/ADUAPwBBAD0AQAArACsANQBBACsAQQAhACsAIQA9AMFUAAAgACAAdvxP/GX9rP1l
/RX/nv6s/WX9T/xl/br8nv66/J7+XPya/1z8mv8GAHb8BgCe/hX/SwBP/DwBrP08ARX/jgKs/TwBT/w8Abr8jgK6/I4CWvyKA1r8
igMGAEsABgCOAhX/mP23AIv+pgGL/sACbgGmAW8CtwBvArEDmP2xA24BwAIAAAEAAgADAAEAAAAAAAQABQAGAAcACAAGAAgACQAK
AAAAAgAKAAIACwADAAAABQADAAUABgADAAYACQAJAAoACwAJAAsAAwAMAA0ADgAPAA0ADAAMABAAEQASABMAFAASABQAFQAWAAwA
DgAWAA4AFwAPAAwAEQAPABEAEgAPABIAFQAVABYAFwAVABcADwAYABkAGgAbABkAGAAbABgAHAAbABwAHQAeABgAGgAeABoAHwAf
ABsAHQAfAB0AHgBxZwAAOAA6AHP/kAB6AJAAegAOAQz9ov4C/l//Av7g/3P/4P9z/1//egBf/3oA4P/8AV//uP6i/in+Kv6F/bz9
1Pxe/R/8E/18/K78zfw//IP9mvw1/gn93P6L/XP/HP5z/yb8egAm/HoAJv4UAZH9vgEK/XMCl/wtAzv8fwOu/OEDFf0oA2D9cwK9
/csBKv45AaL+egBDAqQDQwKkAy4DegAuA3oA2gNz/9oDc/8uA1z8LgNc/EMCc/9DAgz9ywEC/pAAAv4OAXP/DgH8AeD//gKi/v4C
ywFz/8sB/AEOAfwBkAB6AMsBAAABAAIAAwAEAAUABgAHAAgABgAIAAkACgAEAAMACgADAAsACgALAAwACgAMAA0ACgANAA4ACgAO
AA8ACgAPABAAEAARABIAEAASABMAEAATABQAEAAUABUAFQAWABcAFQAXABgAGAAZABoAGAAaABsAGAAbABwAGAAcAB0AGAAdAB4A
GAAeAB8AGAAfACAAGAAgACEAGAAhACIAIwAkACUAIwAlACYAJgAnACgAJgAoACkAKQAqACsAKQArACwALQADAC4ALQAuAC8ALQAv
ADAAMAAAAAIALgADAAUALgAFAAYALgAGAAkALgAJADEACgAQABUACgAVABgACgAYACIACgAiADIACgAyADMAIwAmACkAIwApACwA
IwAsADQANAAtADAANAAwAAIANAACADUANgAuADEAMQAKADMANwAjADQANwA0ADUANgAxADMAMwA3ADUAMwA1ADYA5FMAABgAGAAY
/Sb8Hv54/R7+FP8e/ib8Hv6H/NcBh/zXAS786wIu/OsCAwCKAH0BvwN9Ab8DcwKKAHMCigDaA3b/2gN2/3MCQfxzAkH8fQF2/30B
GP0DANcBFP92/wMA1wF4/YoAAwAAAAEAAgAAAAMABAAFAAYABwAFAAcACAAJAAoACwAJAAsADAAMAA0ADgAMAA4ADwAPABAAEQAP
ABEAEgATAAAAAgATAAIAFAABAAAABAABAAQABQAJAAwADwAJAA8AEgAJABIAFQAVABMAFAAWAAEABQAWAAUACAAXAAkAFQAXABUA
FAAUABYACAAUAAgAFwB5hgAAKgAqAL791P9z/tT/c/5fAf7+1P80/dT/aPy0/jT9tP40/Qb/p/2b/Sf8aP1N/Hf8Tv/5/F7/mPy/
/7j8v/9g/NkDYPzZA0/9VgJP/VYCBQKvAwUCrwP2Aun/9gLp/wUCTAEFAg8AT/2i/7b+5P58/hn/0f2K/rz9iv4sAor+oAOq/aAD
qv0sAmj8LAI0/V8Bvv1fAaf9Bv9MAU/9/v5fAcP/LAKK/gb/w/8G/wAAAQACAAMABAAFAAUABgAHAAgACQAKAAgACgALAAsADAAN
AA0ADgAPAA0ADwAQAA0AEAARABIAEwAUABIAFAAVABUAFgAXABgAGQAaABgAGgAbABgAGwAcAB0AHgAfAB0AHwAgACEABQAEACEA
BAAiACEAIgAjACMAAAACAAMABQAHAAMABwAkAAMAJAAIAAsADQARABIAFQAXABIAFwAlACAAIQAjACAAIwACACAAAgAmABEAEgAl
AB0AIAAmAAsAEQAlAAsAJQAYAAsAGAAcACcAHQAmACcAJgADAAgACwAcAAgAHAAoACkAJwADAAMACAAoAAMAKAApAE5RAABDAEMA
Q//o/0oA6P9lAPMA6QHo//v96P8G/QX/Av8F/6H+YP5F/gH+Dv7W/T79Zf0n/Av9evyi/Lr8MPwy/VT8Av6m/Fz+1fz0/j79M/95
/Zz/+f3G/z/+CADX/g4AF/00AKr8ZgB8/LEAX/xWAVD81gJS/CgDXvxnA3v8qQPL/MUDHv3ZA4v9YAOu/fYC4/3iAmH9vwI5/cwB
Bf8/AYH+1gEC/koCgP3wAiD+fQKT/usBBf/wAgX/8ALTAXQAmQLqAccCPgMCA5MC0ANHAZUDu/9mA2D8KgOE/MMCm/xWAmv/gAJp
/9MBBv3TAfv98wBg//MAbwDTAekB8wBMATT9IgE7/QwBTf0EAX79BAEF/wAAAQACAAMABAAFAAMABQAGAAMABgAHAAMABwAIAAMA
CAAJAAMACQAKAAoACwAMAAoADAANAAoADQAOAAoADgAPAAoADwAQAAoAEAARAAoAEQASAAoAEgATAAoAEwAUAAoAFAAVABUAFgAX
ABUAFwAYABUAGAAZABUAGQAaABoAGwAcABoAHAAdABoAHQAeABoAHgAfABoAHwAgACEAIgAjACEAIwAkACUAJgAnACUAJwAoACUA
KAApACUAKQAqACUAKgArACsALAAtAC4ALwAwAC4AMAAxAC4AMQAyAC4AMgAzAC4AMwA0AC4ANAA1AC4ANQA2AC4ANgA3AC4ANwA4
ADkABQAEADkABAA6ADkAOgA7ADsAAAACAAMACgAVACAAIQAkACUAKwAtADwALgA4ADgAOQA7ADgAOwACADgAAgA9ABoAIAAkABoA
JAA+ABoAPgA/ABoAPwBAADwAOAA9ABUAGgBAABUAQABBABUAQQBCAC0APAA9AC0APQADAAMAFQBCAAMAQgAlAAMAJQAtAA==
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
	local okB64, raw = pcall(function()
		return EncodingService:Base64Decode(buffer.fromstring(cleaned))
	end)
	if not okB64 then
		error("[stage:base64] " .. tostring(raw))
	end
	local rawLen = buffer.len(raw)
	if rawLen < 2 then
		error("[stage:parse] data too short: " .. rawLen .. " bytes")
	end
	local offset = 0
	local count = buffer.readu16(raw, offset)
	offset = offset + (2)
	local data = {}
	for recIndex = 1, count do
		if offset + 8 > rawLen then
			error("[stage:parse] truncated at record " .. recIndex
				.. "/" .. count .. " offset " .. offset .. "/" .. rawLen)
		end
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
	if offset ~= rawLen then
		error("[stage:parse] size mismatch: read " .. offset
			.. " of " .. rawLen .. " bytes")
	end
	print("[文字を盗め] 立体文字データ復元OK: " .. count
		.. "文字 / " .. rawLen .. " bytes")
	return data
end

local function buildGlyphTemplate(glyph)
	local editable = AssetService:CreateEditableMesh()
	if not editable then
		error("[stage:editable] CreateEditableMesh returned nil "
			.. "(memory budget?)")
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
	-- 静的Contentに焼いてからMeshPart化すると、他プレイヤーにも複製される。
	-- CreateDataModelContentAsyncは (CreateContentResult, Content) の
	-- タプルを返す。第1戻り値をContentとして渡すとキャストエラーになる。
	local bakeOk, bakeResult, opaque = pcall(function()
		return AssetService:CreateDataModelContentAsync(
			Content.fromObject(editable))
	end)
	if not bakeOk then
		editable:Destroy()
		error("[stage:bake] " .. tostring(bakeResult))
	end
	if bakeResult ~= Enum.CreateContentResult.Success then
		editable:Destroy()
		error("[stage:bake] CreateContentResult=" .. tostring(bakeResult))
	end
	local partOk, part = pcall(function()
		return AssetService:CreateMeshPartAsync(opaque, {
			CollisionFidelity = Enum.CollisionFidelity.Box,
		})
	end)
	editable:Destroy()
	if not partOk then
		error("[stage:meshpart] " .. tostring(part))
	end
	if not part then
		error("[stage:meshpart] CreateMeshPartAsync returned nil")
	end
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
	-- 1文字の生成失敗で全文字を板文字にしない。
	-- 失敗した文字だけ後でもう一度試し、それでもダメなら
	-- その文字だけ板文字にする。
	local made = 0
	local failedGlyphs = {}
	for codepoint, glyph in pairs(data) do
		local success, part = pcall(buildGlyphTemplate, glyph)
		if success and part then
			glyphTemplates[codepoint] = {
				part = part, width = glyph.width, height = glyph.height,
			}
			made = made + (1)
		else
			glyphMeshError = tostring(part)
			warn("[文字を盗め] 立体文字の生成に失敗（後で再試行）: "
				.. utf8.char(codepoint) .. " " .. tostring(part))
			table.insert(failedGlyphs, { codepoint, glyph })
		end
	end
	for _, entry in ipairs(failedGlyphs) do
		local codepoint, glyph = entry[1], entry[2]
		task.wait(0.5)
		local success, part = pcall(buildGlyphTemplate, glyph)
		if success and part then
			glyphTemplates[codepoint] = {
				part = part, width = glyph.width, height = glyph.height,
			}
			made = made + (1)
		else
			glyphMeshError = tostring(part)
			warn("[文字を盗め] 立体文字の再生成にも失敗。"
				.. "この文字だけ板文字で表示します: "
				.. utf8.char(codepoint) .. " " .. tostring(part))
		end
	end
	if made == 0 then
		glyphMeshFailed = true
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
	-- テンプレートがある文字は立体で出す（生成失敗した文字だけ板へ）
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

-- 生成前に置かれた板文字が残っていたら、定期的に立体へ置き換える
-- （生成完了のタイミングを逃した場合の保険）
task.spawn(function()
	while true do
		task.wait(5)
		if glyphMeshReady then
			upgradeBoardBodies()
		end
	end
end)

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
					-- 自分の基地のマシンだけ使える（他人のマシンでは鍛えられない）
					if base.owner == player
						and root.Position.X > -12.5 and root.Position.X < -0.5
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


-- ===== セーブ（DataStore）=====
-- お金・鍛えた速さ・集めた文字・図鑑・お店レベルを保存する。
-- 合言葉の門は図鑑の発見状況から決まるので、発見を保存すれば門も戻る。
-- 読み込みに失敗したときは初期状態で遊べるが、既存データを
-- 上書きしないよう、そのセッションでは保存しない。
local saveStore = nil
do
	local ok, store = pcall(function()
		return DataStoreService:GetDataStore("MojiSaveV1")
	end)
	if ok then
		saveStore = store
	else
		warn("[文字を盗め] DataStoreを開けませんでした: " .. tostring(store))
	end
end

local function serializePlayer(player)
	local state = playerState[player]
	local baseIndex = playerBase[player]
	if not state or not baseIndex then
		return nil
	end
	local money = getMoney(player)
	local discoveredIds = {}
	for id in pairs(state.discovered) do
		table.insert(discoveredIds, id)
	end
	local chars = {}
	for _, slot in ipairs(bases[baseIndex].slots) do
		local pet = slot.pet
		if pet and pet.hatched and pet.char then
			local color = pet.color or Color3.fromRGB(255, 255, 255)
			table.insert(chars, {
				char = pet.char, reading = pet.reading,
				baseIncome = pet.baseIncome or pet.income,
				sizeTier = pet.sizeTier or 1,
				r = math.floor(color.R * 255 + 0.5),
				g = math.floor(color.G * 255 + 0.5),
				b = math.floor(color.B * 255 + 0.5),
				glow = pet.glow or false,
			})
		end
	end
	return {
		version = 1,
		money = money and money.Value or 0,
		training = state.training,
		shoe = state.shoe, machine = state.machine,
		expand = state.expand, omamori = state.omamori,
		discovered = discoveredIds,
		chars = chars,
	}
end

local function savePlayer(player)
	local state = playerState[player]
	if not saveStore or not state or not state.dataLoaded then
		return -- 読み込み失敗時は既存データを上書きしない
	end
	local data = serializePlayer(player)
	if not data then
		return
	end
	local ok, err = pcall(function()
		saveStore:SetAsync("player_" .. player.UserId, data)
	end)
	if not ok then
		warn("[文字を盗め] セーブに失敗: " .. player.Name
			.. " " .. tostring(err))
	end
end

local function loadPlayerData(player)
	local state = playerState[player]
	if not state then
		return
	end
	if not saveStore then
		state.dataLoaded = false
		return
	end
	local ok, data = pcall(function()
		return saveStore:GetAsync("player_" .. player.UserId)
	end)
	if not ok then
		warn("[文字を盗め] セーブデータの読み込みに失敗。"
			.. "初期状態で開始し、このセッションでは保存しません: "
			.. player.Name .. " " .. tostring(data))
		state.dataLoaded = false
		return
	end
	state.dataLoaded = true
	if type(data) ~= "table" then
		return -- 新規プレイヤー
	end
	-- 値を安全な範囲に収めて復元する
	local function clampInt(value, minValue, maxValue, fallback)
		if type(value) ~= "number" then
			return fallback
		end
		return math.clamp(math.floor(value), minValue, maxValue)
	end
	state.training = clampInt(data.training, 0, 100000, 0)
	state.shoe = clampInt(data.shoe, 0, 100, 0)
	state.machine = clampInt(data.machine, 1, #MACHINE_MULT, 1)
	state.expand = clampInt(data.expand, 0, #EXPAND_SLOTS - 1, 0)
	state.omamori = clampInt(data.omamori, 0, #OMAMORI_PRICES, 0)
	if type(data.discovered) == "table" then
		for _, id in ipairs(data.discovered) do
			if type(id) == "number" and not state.discovered[id] then
				state.discovered[id] = true
				state.discoveredCount = state.discoveredCount + 1
			end
		end
	end
	local money = getMoney(player)
	if money and type(data.money) == "number" then
		money.Value = math.max(0, math.floor(data.money))
	end
	local leaderstats = player:FindFirstChild("leaderstats")
	local found = leaderstats and leaderstats:FindFirstChild("発見")
	if found then
		found.Value = state.discoveredCount
	end
	local baseIndex = playerBase[player]
	if baseIndex then
		local base = bases[baseIndex]
		applyExpansionVisual(base, state.expand)
		updateMachineLabels(base)
		if type(data.chars) == "table" then
			for _, saved in ipairs(data.chars) do
				if type(saved) == "table"
					and type(saved.char) == "string" then
					for _, slot in ipairs(base.slots) do
						if slot.active and not slot.pet then
							placeChar(base, slot, saved.char,
								saved.reading or "",
								math.max(1, math.floor(
									tonumber(saved.baseIncome) or 1)),
								Color3.fromRGB(
									clampInt(saved.r, 0, 255, 255),
									clampInt(saved.g, 0, 255, 255),
									clampInt(saved.b, 0, 255, 255)),
								saved.glow == true,
								clampInt(saved.sizeTier, 1,
									#SIZE_TIERS, 1))
							break
						end
					end
				end
			end
		end
	end
	applySpeed(player)
	print("[文字を盗め] セーブデータを復元: " .. player.Name
		.. " 文字" .. (type(data.chars) == "table" and #data.chars or 0)
		.. "個 図鑑" .. state.discoveredCount)
end

-- 定期セーブ（2分ごと）
task.spawn(function()
	while true do
		task.wait(120)
		for _, player in ipairs(Players:GetPlayers()) do
			task.spawn(savePlayer, player)
		end
	end
end)

-- サーバー終了時にも保存する
game:BindToClose(function()
	for _, player in ipairs(Players:GetPlayers()) do
		savePlayer(player)
	end
end)


-- ===== 文字をあげる・こうかんする =====
-- 台で1個選んで相手に申し込む。相手が承諾したら成立。
-- 申し込みは60秒で期限切れ。1人が同時に出せる申し込みは1件、
-- 受け取れる申し込みも1件まで（混乱と連打の防止）。
local TRADE_EXPIRE = 60
local pendingTrades = {} -- [id] = { from, to, mode, fromSlot, fromPet, expires }
local nextTradeId = 0

local function tradeBusy(player)
	for _, offer in pairs(pendingTrades) do
		if offer.from == player or offer.to == player then
			return true
		end
	end
	return false
end

local function clearTrade(id)
	pendingTrades[id] = nil
end

local function petSnapshot(pet)
	return {
		char = pet.char, reading = pet.reading,
		baseIncome = pet.baseIncome or pet.income,
		income = pet.income, sizeTier = pet.sizeTier or 1,
		sizeName = pet.sizeName or "ふつう",
		color = pet.color, glow = pet.glow,
	}
end

local function freeSlotOf(player)
	local baseIndex = playerBase[player]
	if not baseIndex then
		return nil, nil
	end
	local base = bases[baseIndex]
	for _, slot in ipairs(base.slots) do
		if slot.active and not slot.pet then
			return base, slot
		end
	end
	return base, nil
end

tradeRequestRemote.OnServerInvoke = function(player, mode, index, targetUserId)
	if (mode ~= "gift" and mode ~= "trade")
		or type(index) ~= "number" or type(targetUserId) ~= "number" then
		return { success = false, message = "申し込めなかったよ" }
	end
	local baseIndex = playerBase[player]
	if not baseIndex then
		return { success = false, message = "基地がないよ" }
	end
	local slot = bases[baseIndex].slots[index]
	if not slot or not slot.active or not slot.pet or not slot.pet.hatched then
		return { success = false, message = "その文字は渡せないよ" }
	end
	local target = Players:GetPlayerByUserId(targetUserId)
	if not target or target == player then
		return { success = false, message = "相手が見つからないよ" }
	end
	if tradeBusy(player) then
		return { success = false,
			message = "いま申し込み中だよ。終わってからにしてね" }
	end
	if tradeBusy(target) then
		return { success = false,
			message = target.DisplayName .. " はいま申し込み中みたい" }
	end
	nextTradeId = nextTradeId + 1
	local id = nextTradeId
	pendingTrades[id] = {
		from = player, to = target, mode = mode,
		fromSlot = slot, fromPet = slot.pet,
		expires = os.clock() + TRADE_EXPIRE,
	}
	local snap = petSnapshot(slot.pet)
	tradeOfferRemote:FireClient(target, {
		id = id, mode = mode, fromName = player.DisplayName,
		char = snap.char, reading = snap.reading,
		income = snap.income, sizeName = snap.sizeName,
		expiresIn = TRADE_EXPIRE,
	})
	task.delay(TRADE_EXPIRE, function()
		local offer = pendingTrades[id]
		if offer then
			clearTrade(id)
			if offer.from.Parent then
				announce(offer.from, "⏰ 申し込みの時間切れだよ")
			end
			if offer.to.Parent then
				announce(offer.to, "⏰ 申し込みの時間切れだよ")
				tradeOfferRemote:FireClient(offer.to, { id = id, expired = true })
			end
		end
	end)
	return { success = true,
		message = "📨 " .. target.DisplayName .. " に申し込んだよ（60秒）" }
end

tradeRespondRemote.OnServerInvoke = function(player, id, accept, returnIndex)
	local offer = type(id) == "number" and pendingTrades[id] or nil
	if not offer or offer.to ~= player then
		return { success = false, message = "その申し込みはもうないよ" }
	end
	if os.clock() > offer.expires then
		clearTrade(id)
		return { success = false, message = "時間切れだよ" }
	end
	if not accept then
		clearTrade(id)
		if offer.from.Parent then
			announce(offer.from, "🙏 " .. player.DisplayName .. " が断ったよ")
		end
		return { success = true, message = "断ったよ" }
	end
	-- 申し込んだ文字がまだそのままあるか確認
	local fromSlot = offer.fromSlot
	if not offer.from.Parent or fromSlot.pet ~= offer.fromPet
		or not offer.fromPet.hatched then
		clearTrade(id)
		return { success = false, message = "その文字はもうないみたい" }
	end
	local fromSnap = petSnapshot(offer.fromPet)

	if offer.mode == "gift" then
		local base, freeSlot = freeSlotOf(player)
		if not base then
			return { success = false, message = "基地がないよ" }
		end
		if not freeSlot then
			-- 期限内なら枠を空けてからもう一度承諾できる
			return { success = false,
				message = "🏠 基地がいっぱい！枠を空けてからもう一度押してね" }
		end
		if fromSlot.pet.body then fromSlot.pet.body:Destroy() end
		fromSlot.pet = nil
		placeChar(base, freeSlot, fromSnap.char, fromSnap.reading,
			fromSnap.baseIncome, fromSnap.color, fromSnap.glow,
			fromSnap.sizeTier)
		clearTrade(id)
		tryPlacePending(offer.from)
		task.spawn(savePlayer, offer.from)
		task.spawn(savePlayer, player)
		announce(offer.from, "🎁 「" .. fromSnap.char .. "」を "
			.. player.DisplayName .. " にあげた！")
		return { success = true,
			message = "🎁 「" .. fromSnap.char .. "」をもらった！" }
	end

	-- こうかん: 相手が選んだ文字と入れ替える
	local baseIndex = playerBase[player]
	if not baseIndex or type(returnIndex) ~= "number" then
		return { success = false, message = "交換する文字を選んでね" }
	end
	local myBase = bases[baseIndex]
	local mySlot = myBase.slots[returnIndex]
	if not mySlot or not mySlot.active or not mySlot.pet
		or not mySlot.pet.hatched then
		return { success = false, message = "その文字は交換できないよ" }
	end
	local mySnap = petSnapshot(mySlot.pet)
	local fromBase = bases[playerBase[offer.from]]
	if not fromBase then
		clearTrade(id)
		return { success = false, message = "相手の基地がないよ" }
	end
	if fromSlot.pet.body then fromSlot.pet.body:Destroy() end
	fromSlot.pet = nil
	if mySlot.pet.body then mySlot.pet.body:Destroy() end
	mySlot.pet = nil
	placeChar(myBase, mySlot, fromSnap.char, fromSnap.reading,
		fromSnap.baseIncome, fromSnap.color, fromSnap.glow, fromSnap.sizeTier)
	placeChar(fromBase, fromSlot, mySnap.char, mySnap.reading,
		mySnap.baseIncome, mySnap.color, mySnap.glow, mySnap.sizeTier)
	clearTrade(id)
	task.spawn(savePlayer, offer.from)
	task.spawn(savePlayer, player)
	announce(offer.from, "🔁 「" .. fromSnap.char .. "」と「"
		.. mySnap.char .. "」をこうかんした！")
	return { success = true,
		message = "🔁 「" .. mySnap.char .. "」と「" .. fromSnap.char
			.. "」をこうかんした！" }
end

-- 退室したら関係する申し込みを消す
Players.PlayerRemoving:Connect(function(player)
	for id, offer in pairs(pendingTrades) do
		if offer.from == player or offer.to == player then
			clearTrade(id)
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
		runTrack = nil, runCharacter = nil, dataLoaded = false,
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

	-- セーブデータを読み込んで復元する（失敗しても遊べる）
	task.spawn(loadPlayerData, player)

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
	savePlayer(player)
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
