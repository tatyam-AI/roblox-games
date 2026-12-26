-- 文字を盗め！ v8（サーバー側）
-- v8の新要素: 学年別エリア（1〜6年＋最果て）、合言葉は人ごとに違う、
--  ヒントをお店で買える、訓読み完成ボーナス、卵のランダム配置、
--  文字の上に金額表示、理屈のある組み合わせを大幅追加
-- v7の要素: 文字をあげる・こうかんする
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
local HINT_PRICES = { 100000, 300000, 1000000, 2000000, 5000000 } -- ヒント（段階制）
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

-- 生まれる文字の色（孵化・組み合わせ・合体のたびにランダム。カラフルな明るい色）
-- 決まった色は pet.color に入り、セーブ・あげる・こうかんでもそのまま残る
local CHAR_COLORS = {
	Color3.fromRGB(255, 105, 120), -- 赤ピンク
	Color3.fromRGB(255, 145, 90),  -- オレンジ
	Color3.fromRGB(255, 195, 70),  -- 山吹
	Color3.fromRGB(250, 225, 90),  -- 黄色
	Color3.fromRGB(175, 230, 90),  -- 黄緑
	Color3.fromRGB(95, 220, 130),  -- 緑
	Color3.fromRGB(80, 225, 190),  -- ミント
	Color3.fromRGB(80, 210, 235),  -- 水色
	Color3.fromRGB(95, 165, 255),  -- 青
	Color3.fromRGB(135, 130, 255), -- 青紫
	Color3.fromRGB(185, 120, 255), -- 紫
	Color3.fromRGB(240, 120, 235), -- マゼンタ
	Color3.fromRGB(255, 140, 200), -- ピンク
	Color3.fromRGB(255, 160, 160), -- 薄紅
	Color3.fromRGB(160, 235, 215), -- 薄ミント
	Color3.fromRGB(165, 205, 255), -- 薄青
}
local function rollCharColor()
	return CHAR_COLORS[math.random(1, #CHAR_COLORS)]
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
		name = "ひらがな", x = 90, guardSpeed = 14, income = 2, guardKind = "cat",
		color = Color3.fromRGB(255, 255, 255),
		nests = {
			{ label = "あ行の巣", z = -80,
				kanji = chars({ "あ", "い", "う", "え", "お" },
					{ ["あ"] = "あ", ["い"] = "い", ["う"] = "う", ["え"] = "え", ["お"] = "お" }) },
			{ label = "か行の巣", z = -40,
				kanji = chars({ "か", "き", "く", "け", "こ", "ぎ" },
					{ ["か"] = "か", ["き"] = "き", ["く"] = "く", ["け"] = "け", ["こ"] = "こ", ["ぎ"] = "ぎ" }) },
			{ label = "さ行の巣", z = 0,
				kanji = chars({ "さ", "し", "す", "せ", "そ", "じ", "ぜ" },
					{ ["さ"] = "さ", ["し"] = "し", ["す"] = "す", ["せ"] = "せ", ["そ"] = "そ", ["じ"] = "じ", ["ぜ"] = "ぜ" }) },
			{ label = "た行の巣", z = 40,
				kanji = chars({ "た", "ち", "つ", "て", "と", "で" },
					{ ["た"] = "た", ["ち"] = "ち", ["つ"] = "つ", ["て"] = "て", ["と"] = "と" }) },
			{ label = "な〜んの巣", z = 80,
				kanji = chars({ "な", "に", "ぬ", "ね", "の", "は", "ひ", "ふ", "へ", "ほ", "ま", "み", "む", "め", "も", "や", "ゆ", "よ", "ら", "り", "る", "れ", "ろ", "わ", "を", "ん" },
					{ ["な"] = "な", ["に"] = "に", ["ぬ"] = "ぬ", ["ね"] = "ね", ["の"] = "の", ["は"] = "は", ["ひ"] = "ひ", ["ふ"] = "ふ", ["へ"] = "へ", ["ほ"] = "ほ", ["ま"] = "ま", ["み"] = "み", ["む"] = "む", ["め"] = "め", ["も"] = "も", ["や"] = "や", ["ゆ"] = "ゆ", ["よ"] = "よ", ["ら"] = "ら", ["り"] = "り", ["る"] = "る", ["れ"] = "れ", ["ろ"] = "ろ", ["わ"] = "わ", ["を"] = "を", ["ん"] = "ん" }) },
		},
	},
	{
		name = "1年生", x = 240, guardSpeed = 19, income = 10, guardKind = "dog",
		color = Color3.fromRGB(180, 255, 180),
		nests = {
			{ label = "oni", z = -88, guardKind = "oni",
				kanji = chars({ "一", "二", "三", "十" },
					{ ["一"] = "いち", ["二"] = "に", ["三"] = "さん", ["十"] = "じゅう" }) },
			{ label = "dog", z = -80,
				kanji = chars({ "一", "二", "三", "十", "大" },
					{ ["一"] = "いち", ["二"] = "に", ["三"] = "さん", ["十"] = "じゅう", ["大"] = "だい" }) },
			{ label = "dog", z = -55,
				kanji = chars({ "人", "山", "川", "木", "火" },
					{ ["人"] = "ひと", ["山"] = "やま", ["川"] = "かわ", ["木"] = "き", ["火"] = "ひ" }) },
			{ label = "dog", z = -30,
				kanji = chars({ "水", "日", "月", "石", "田" },
					{ ["水"] = "みず", ["日"] = "ひ", ["月"] = "つき", ["石"] = "いし", ["田"] = "た" }) },
			{ label = "dog", z = -5,
				kanji = chars({ "力", "女", "小", "天", "中" },
					{ ["力"] = "ちから", ["女"] = "おんな", ["小"] = "ちいさい", ["天"] = "てん", ["中"] = "なか" }) },
			{ label = "dog", z = 20,
				kanji = chars({ "子", "口", "目", "手", "雨" },
					{ ["子"] = "こ", ["口"] = "くち", ["目"] = "め", ["手"] = "て", ["雨"] = "あめ" }) },
			{ label = "dog", z = 45,
				kanji = chars({ "森", "林", "花", "空", "犬" },
					{ ["森"] = "もり", ["林"] = "はやし", ["花"] = "はな", ["空"] = "そら", ["犬"] = "いぬ" }) },
			{ label = "dog", z = 70,
				kanji = chars({ "学", "校", "先", "生", "音" },
					{ ["学"] = "がく", ["校"] = "こう", ["先"] = "さき", ["生"] = "いきる", ["音"] = "おと" }) },
			{ label = "dog", z = 88,
				kanji = chars({ "青", "赤", "白", "早", "車" },
					{ ["青"] = "あお", ["赤"] = "あか", ["白"] = "しろ", ["早"] = "はやい", ["車"] = "くるま" }) },
			{ label = "dog", z = -88,
				kanji = chars({ "糸", "竹", "金", "虫", "五" },
					{ ["糸"] = "いと", ["竹"] = "たけ", ["金"] = "きん", ["虫"] = "むし", ["五"] = "ご" }) },
		},
	},
	{
		name = "2年生", x = 390, guardSpeed = 24, income = 25, guardKind = "bird",
		color = Color3.fromRGB(150, 220, 255),
		nests = {
			{ label = "bird", z = -80,
				kanji = chars({ "海", "空", "星", "鳥", "風" },
					{ ["海"] = "うみ", ["空"] = "そら", ["星"] = "ほし", ["鳥"] = "とり", ["風"] = "かぜ" }) },
			{ label = "bird", z = -55,
				kanji = chars({ "雪", "魚", "馬", "牛", "雲" },
					{ ["雪"] = "ゆき", ["魚"] = "さかな", ["馬"] = "うま", ["牛"] = "うし", ["雲"] = "くも" }) },
			{ label = "bird", z = -30,
				kanji = chars({ "夏", "秋", "冬", "春", "夜" },
					{ ["夏"] = "なつ", ["秋"] = "あき", ["冬"] = "ふゆ", ["春"] = "はる", ["夜"] = "よる" }) },
			{ label = "bird", z = -5,
				kanji = chars({ "明", "東", "古", "声", "色" },
					{ ["明"] = "あかり", ["東"] = "ひがし", ["古"] = "ふるい", ["声"] = "こえ", ["色"] = "いろ" }) },
			{ label = "bird", z = 20,
				kanji = chars({ "歌", "絵", "紙", "船", "電" },
					{ ["歌"] = "うた", ["絵"] = "え", ["紙"] = "かみ", ["船"] = "ふね", ["電"] = "でん" }) },
			{ label = "bird", z = 45,
				kanji = chars({ "岩", "雷", "猫", "友", "家" },
					{ ["岩"] = "いわ", ["雷"] = "かみなり", ["猫"] = "ねこ", ["友"] = "とも", ["家"] = "いえ" }) },
			{ label = "bird", z = 70,
				kanji = chars({ "図", "書", "楽", "心", "思" },
					{ ["図"] = "ず", ["書"] = "しょ", ["楽"] = "たのしい", ["心"] = "こころ", ["思"] = "おもう" }) },
			{ label = "bird", z = 88,
				kanji = chars({ "細", "鳴", "晴", "話", "語" },
					{ ["細"] = "ほそい", ["鳴"] = "なく", ["晴"] = "はれる", ["話"] = "はなし", ["語"] = "かたる" }) },
			{ label = "bird", z = -88,
				kanji = chars({ "毛", "合", "言", "寺", "地" },
					{ ["毛"] = "け", ["合"] = "あう", ["言"] = "いう", ["寺"] = "てら", ["地"] = "ち" }) },
			{ label = "bird", z = 60,
				kanji = chars({ "行", "時", "米", "画", "聞" },
					{ ["行"] = "いく", ["時"] = "とき", ["米"] = "こめ", ["画"] = "が", ["聞"] = "きく" }) },
		},
	},
	{
		name = "3年生", x = 540, guardSpeed = 29, income = 55, guardKind = "fox",
		color = Color3.fromRGB(255, 200, 150),
		nests = {
			{ label = "fox", z = -80,
				kanji = chars({ "島", "湯", "登", "農", "波" },
					{ ["島"] = "しま", ["湯"] = "ゆ", ["登"] = "のぼる", ["農"] = "のう", ["波"] = "なみ" }) },
			{ label = "fox", z = -55,
				kanji = chars({ "箱", "畑", "坂", "板", "皮" },
					{ ["箱"] = "はこ", ["畑"] = "はたけ", ["坂"] = "さか", ["板"] = "いた", ["皮"] = "かわ" }) },
			{ label = "fox", z = -30,
				kanji = chars({ "悲", "美", "鼻", "筆", "氷" },
					{ ["悲"] = "かなしい", ["美"] = "うつくしい", ["鼻"] = "はな", ["筆"] = "ふで", ["氷"] = "こおり" }) },
			{ label = "fox", z = -5,
				kanji = chars({ "表", "病", "品", "服", "福" },
					{ ["表"] = "おもて", ["病"] = "やまい", ["品"] = "しな", ["服"] = "ふく", ["福"] = "ふく" }) },
			{ label = "fox", z = 20,
				kanji = chars({ "相", "詩", "対", "拾", "港" },
					{ ["相"] = "あい", ["詩"] = "し", ["対"] = "たい", ["拾"] = "ひろう", ["港"] = "みなと" }) },
			{ label = "fox", z = 45,
				kanji = chars({ "岸", "銀", "院", "写", "真" },
					{ ["岸"] = "きし", ["銀"] = "ぎん", ["院"] = "いん", ["写"] = "うつす", ["真"] = "まこと" }) },
			{ label = "fox", z = 70,
				kanji = chars({ "族", "虹", "兎", "庫", "湖" },
					{ ["族"] = "ぞく", ["虹"] = "にじ", ["兎"] = "うさぎ", ["庫"] = "くら", ["湖"] = "みずうみ" }) },
			{ label = "fox", z = 88,
				kanji = chars({ "祭", "酒", "守", "神", "深" },
					{ ["祭"] = "まつり", ["酒"] = "さけ", ["守"] = "まもる", ["神"] = "かみ", ["深"] = "ふかい" }) },
		},
	},
	{
		name = "4年生", x = 690, guardSpeed = 34, income = 110, guardKind = "bear",
		color = Color3.fromRGB(210, 180, 150),
		nests = {
			{ label = "bear", z = -80,
				kanji = chars({ "愛", "案", "衣", "位", "囲" },
					{ ["愛"] = "あい", ["案"] = "あん", ["衣"] = "ころも", ["位"] = "くらい", ["囲"] = "かこむ" }) },
			{ label = "bear", z = -55,
				kanji = chars({ "胃", "印", "英", "栄", "塩" },
					{ ["胃"] = "い", ["印"] = "しるし", ["英"] = "えい", ["栄"] = "さかえる", ["塩"] = "しお" }) },
			{ label = "bear", z = -30,
				kanji = chars({ "億", "加", "果", "貨", "課" },
					{ ["億"] = "おく", ["加"] = "くわえる", ["果"] = "くだもの", ["貨"] = "か", ["課"] = "か" }) },
			{ label = "bear", z = -5,
				kanji = chars({ "芽", "改", "械", "害", "街" },
					{ ["芽"] = "め", ["改"] = "あらためる", ["械"] = "かい", ["害"] = "がい", ["街"] = "まち" }) },
			{ label = "bear", z = 20,
				kanji = chars({ "覚", "完", "官", "管", "関" },
					{ ["覚"] = "おぼえる", ["完"] = "かん", ["官"] = "かん", ["管"] = "くだ", ["関"] = "かん" }) },
			{ label = "bear", z = 45,
				kanji = chars({ "達", "清", "静", "席", "積" },
					{ ["達"] = "たつ", ["清"] = "きよい", ["静"] = "しずか", ["席"] = "せき", ["積"] = "つむ" }) },
			{ label = "bear", z = 70,
				kanji = chars({ "折", "節", "説", "浅", "戦" },
					{ ["折"] = "おる", ["節"] = "ふし", ["説"] = "せつ", ["浅"] = "あさい", ["戦"] = "たたかう" }) },
			{ label = "bear", z = 88,
				kanji = chars({ "嵐", "虎", "孫", "帯", "隊" },
					{ ["嵐"] = "あらし", ["虎"] = "とら", ["孫"] = "まご", ["帯"] = "おび", ["隊"] = "たい" }) },
		},
	},
	{
		name = "5年生", x = 840, guardSpeed = 39, income = 220, guardKind = "wolf",
		color = Color3.fromRGB(190, 170, 255),
		nests = {
			{ label = "wolf", z = -80,
				kanji = chars({ "桜", "夢", "圧", "移", "因" },
					{ ["桜"] = "さくら", ["夢"] = "ゆめ", ["圧"] = "あつ", ["移"] = "うつる", ["因"] = "いん" }) },
			{ label = "wolf", z = -55,
				kanji = chars({ "永", "営", "衛", "易", "益" },
					{ ["永"] = "ながい", ["営"] = "いとなむ", ["衛"] = "えい", ["易"] = "やさしい", ["益"] = "えき" }) },
			{ label = "wolf", z = -30,
				kanji = chars({ "液", "演", "応", "往", "可" },
					{ ["液"] = "えき", ["演"] = "えん", ["応"] = "おう", ["往"] = "おう", ["可"] = "か" }) },
			{ label = "wolf", z = -5,
				kanji = chars({ "仮", "価", "河", "過", "賀" },
					{ ["仮"] = "かり", ["価"] = "あたい", ["河"] = "かわ", ["過"] = "すぎる", ["賀"] = "が" }) },
			{ label = "wolf", z = 20,
				kanji = chars({ "快", "解", "格", "確", "額" },
					{ ["快"] = "こころよい", ["解"] = "とく", ["格"] = "かく", ["確"] = "たしか", ["額"] = "ひたい" }) },
			{ label = "wolf", z = 45,
				kanji = chars({ "龍", "情", "精", "製", "税" },
					{ ["龍"] = "りゅう", ["情"] = "じょう", ["精"] = "せい", ["製"] = "せい", ["税"] = "ぜい" }) },
			{ label = "wolf", z = 70,
				kanji = chars({ "績", "接", "設", "絶", "祖" },
					{ ["績"] = "せき", ["接"] = "せつ", ["設"] = "せつ", ["絶"] = "たえる", ["祖"] = "そ" }) },
			{ label = "wolf", z = 88,
				kanji = chars({ "総", "造", "像", "増", "則" },
					{ ["総"] = "そう", ["造"] = "つくる", ["像"] = "ぞう", ["増"] = "ふえる", ["則"] = "のり" }) },
		},
	},
	{
		name = "6年生", x = 990, guardSpeed = 44, income = 430, guardKind = "tiger",
		color = Color3.fromRGB(255, 170, 170),
		nests = {
			{ label = "tiger", z = -80,
				kanji = chars({ "異", "遺", "域", "宇", "映" },
					{ ["異"] = "ことなる", ["遺"] = "のこす", ["域"] = "いき", ["宇"] = "う", ["映"] = "うつる" }) },
			{ label = "tiger", z = -55,
				kanji = chars({ "延", "沿", "我", "灰", "拡" },
					{ ["延"] = "のびる", ["沿"] = "そう", ["我"] = "われ", ["灰"] = "はい", ["拡"] = "かく" }) },
			{ label = "tiger", z = -30,
				kanji = chars({ "革", "閣", "割", "株", "干" },
					{ ["革"] = "かわ", ["閣"] = "かく", ["割"] = "わる", ["株"] = "かぶ", ["干"] = "ほす" }) },
			{ label = "tiger", z = -5,
				kanji = chars({ "巻", "看", "簡", "危", "机" },
					{ ["巻"] = "まく", ["看"] = "みる", ["簡"] = "かん", ["危"] = "あぶない", ["机"] = "つくえ" }) },
			{ label = "tiger", z = 20,
				kanji = chars({ "揮", "貴", "疑", "吸", "供" },
					{ ["揮"] = "き", ["貴"] = "たかい", ["疑"] = "うたがう", ["吸"] = "すう", ["供"] = "そなえる" }) },
			{ label = "tiger", z = 45,
				kanji = chars({ "忘", "困", "従", "衆", "舌" },
					{ ["忘"] = "わすれる", ["困"] = "こまる", ["従"] = "したがう", ["衆"] = "しゅう", ["舌"] = "した" }) },
			{ label = "tiger", z = 70,
				kanji = chars({ "宣", "専", "泉", "洗", "染" },
					{ ["宣"] = "せん", ["専"] = "もっぱら", ["泉"] = "いずみ", ["洗"] = "あらう", ["染"] = "そめる" }) },
			{ label = "tiger", z = 88,
				kanji = chars({ "善", "奏", "窓", "創", "装" },
					{ ["善"] = "よい", ["奏"] = "かなでる", ["窓"] = "まど", ["創"] = "つくる", ["装"] = "そう" }) },
			{ label = "tiger", z = -88,
				kanji = chars({ "亡", "欲", "翌", "乱", "卵" },
					{ ["亡"] = "ない", ["欲"] = "ほしい", ["翌"] = "よく", ["乱"] = "みだれる", ["卵"] = "たまご" }) },
		},
	},
	{
		name = "最果て", x = 1140, guardSpeed = 50, income = 850, guardKind = "dragon",
		color = Color3.fromRGB(255, 205, 60),
		nests = {
			{ label = "dragon", z = -80,
				kanji = chars({ "鬱", "龜", "鑰", "驫", "鱗" },
					{ ["鬱"] = "うつ", ["龜"] = "かめ", ["鑰"] = "かぎ", ["驫"] = "ひょう", ["鱗"] = "うろこ" }) },
			{ label = "dragon", z = -55,
				kanji = chars({ "灩", "麒", "麟", "鳳", "凰" },
					{ ["灩"] = "えん", ["麒"] = "き", ["麟"] = "りん", ["鳳"] = "ほう", ["凰"] = "おう" }) },
			{ label = "dragon", z = -30,
				kanji = chars({ "饕", "餮", "魑", "魅", "魍" },
					{ ["饕"] = "とう", ["餮"] = "てつ", ["魑"] = "ち", ["魅"] = "み", ["魍"] = "もう" }) },
			{ label = "dragon", z = -5,
				kanji = chars({ "魎", "薔", "薇", "檸", "檬" },
					{ ["魎"] = "りょう", ["薔"] = "しょう", ["薇"] = "び", ["檸"] = "ねい", ["檬"] = "もう" }) },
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


-- ===== v8で追加（琴美の注文: 理屈のある合成・訓読み・二文字）=====
combo(1, { "雨", "風" }, "嵐", "あらし", 220, "雨と風がいっしょに来ると")
combo(1, { "火", "田" }, "畑", "はたけ", 90, "火で焼いた田んぼ")
combo(1, { "木", "口" }, "困", "こまる", 200, "木にかこまれた口")
combo(1, { "日", "生" }, "星", "ほし", 90, "日の下に生まれる光")
combo(1, { "十", "日" }, "早", "はやい", 45, "十と日で、朝の早さ")
combo(1, { "田", "心" }, "思", "おもう", 80, "田んぼの心で考える")
combo(1, { "心", "亡" }, "忘", "わすれる", 260, "心が亡くなると")
combo(1, { "木", "目" }, "相", "あい", 110, "木を見る目")
combo(1, { "手", "目" }, "看", "みる", 240, "手をかざして目で見る")
combo(1, { "言", "寺" }, "詩", "し", 120, "言葉のお寺")
combo(1, { "口", "鳥" }, "鳴", "なく", 90, "鳥の口から出る声")
combo(1, { "水", "青" }, "清", "きよい", 160, "青い水は澄んでいる")
combo(1, { "日", "青" }, "晴", "はれる", 90, "青い空に日")
combo(1, { "心", "青" }, "情", "じょう", 260, "青い心の気持ち")
combo(1, { "米", "青" }, "精", "せい", 280, "青い米の精")
combo(1, { "人", "言" }, "信", "しん", 130, "人の言葉を信じる")
combo(1, { "子", "糸" }, "孫", "まご", 150, "子どもの糸のつながり")
combo(1, { "糸", "小" }, "細", "ほそい", 90, "小さい糸は細い")
combo(1, { "竹", "毛" }, "筆", "ふで", 110, "竹と毛で書く道具")
combo(1, { "雨", "田" }, "雷", "かみなり", 110, "田んぼに落ちる雨の音")
combo(1, { "手", "合" }, "拾", "ひろう", 110, "手で合わせて拾う")
combo(1, { "月", "月" }, "朋", "とも", 120, "月が2つ並ぶ友")
combo(1, { "日", "日", "日" }, "晶", "しょう", 300, "日が3つで光る結晶")
combo(1, { "人", "人", "人" }, "衆", "しゅう", 300, "人が3人集まると")
combo(1, { "車", "車", "車" }, "轟", "とどろく", 420, "車が3台で轟く音")
combo(1, { "馬", "馬", "馬" }, "騳", "そう", 460, "馬が3頭走る")
combo(1, { "金", "金", "金" }, "鑫", "きん", 520, "金が3つで大金持ち")
combo(1, { "石", "石", "石" }, "磊", "らい", 440, "石が3つ積み重なる")
combo(1, { "水", "水", "水" }, "淼", "びょう", 440, "水が3つで大海原")
combo(1, { "火", "火", "火" }, "焱", "えん", 440, "火が3つで燃え盛る")
combo(1, { "木", "木", "木", "木" }, "森森", "しんしん", 380, "木が4つ、森の森")
combo(1, { "言", "五", "口" }, "語", "かたる", 110, "言葉を語る")
combo(1, { "日", "寺" }, "時", "とき", 90, "日のお寺で時を知る")
combo(1, { "女", "馬" }, "媽", "ま", 200, "馬に乗る女の人")
combo(1, { "魚", "青" }, "鯖", "さば", 320, "青い魚")
combo(1, { "虫", "青" }, "蜻", "せい", 320, "青い虫、とんぼの仲間")
combo(1, { "言", "青" }, "請", "せい", 300, "青い言葉で請う")
combo(1, { "山", "山" }, "出", "でる", 45, "山が重なって出てくる")
combo(1, { "大", "大" }, "太", "ふとい", 50, "大きいが2つで太い")
combo(1, { "小", "大" }, "尖", "とがる", 140, "上は小、下は大で尖る")
combo(2, { "も", "り" }, "森", "もり", 60, "「も○」と読む、木の集まり")
combo(2, { "は", "や", "し" }, "林", "はやし", 55, "「は○○」と読む、森より小さい")
combo(2, { "う", "ま" }, "馬", "うま", 70, "「う○」と読む、走る動物")
combo(2, { "う", "し" }, "牛", "うし", 70, "「う○」と読む、モー")
combo(2, { "く", "も" }, "雲", "くも", 70, "「く○」と読む、空に浮かぶ")
combo(2, { "な", "つ" }, "夏", "なつ", 70, "「な○」と読む、暑い季節")
combo(2, { "あ", "き" }, "秋", "あき", 70, "「あ○」と読む、紅葉の季節")
combo(2, { "ふ", "ゆ" }, "冬", "ふゆ", 70, "「ふ○」と読む、寒い季節")
combo(2, { "は", "る" }, "春", "はる", 70, "「は○」と読む、桜の季節")
combo(2, { "よ", "る" }, "夜", "よる", 70, "「よ○」と読む、暗い時間")
combo(2, { "こ", "え" }, "声", "こえ", 70, "「こ○」と読む、口から出る")
combo(2, { "い", "ろ" }, "色", "いろ", 70, "「い○」と読む、赤や青")
combo(2, { "う", "た" }, "歌", "うた", 80, "「う○」と読む、歌うもの")
combo(2, { "か", "み" }, "紙", "かみ", 70, "「か○」と読む、書くもの")
combo(2, { "ふ", "ね" }, "船", "ふね", 80, "「ふ○」と読む、海を進む")
combo(2, { "し", "ま" }, "島", "しま", 110, "「し○」と読む、海に浮かぶ陸")
combo(2, { "な", "み" }, "波", "なみ", 110, "「な○」と読む、海のうねり")
combo(2, { "は", "こ" }, "箱", "はこ", 110, "「は○」と読む、入れるもの")
combo(2, { "は", "た", "け" }, "畑", "はたけ", 120, "「は○○」と読む、野菜の場所")
combo(2, { "さ", "か" }, "坂", "さか", 110, "「さ○」と読む、のぼる道")
combo(2, { "い", "た" }, "板", "いた", 110, "「い○」と読む、木の板")
combo(2, { "ふ", "で" }, "筆", "ふで", 120, "「ふ○」と読む、書く道具")
combo(2, { "こ", "お", "り" }, "氷", "こおり", 130, "「こ○○」と読む、凍った水")
combo(2, { "お", "も", "て" }, "表", "おもて", 130, "「お○○」と読む、裏の反対")
combo(2, { "や", "ま", "い" }, "病", "やまい", 130, "「や○○」と読む、具合が悪い")
combo(2, { "し", "な" }, "品", "しな", 110, "「し○」と読む、もの")
combo(2, { "ふ", "く" }, "服", "ふく", 120, "「ふ○」と読む、着るもの")
combo(2, { "あ", "い" }, "愛", "あい", 170, "「あ○」と読む、大切な気持ち")
combo(2, { "こ", "ろ", "も" }, "衣", "ころも", 170, "「こ○○」と読む、着物")
combo(2, { "く", "ら", "い" }, "位", "くらい", 180, "「く○○」と読む、順位")
combo(2, { "し", "る", "し" }, "印", "しるし", 180, "「し○○」と読む、目印")
combo(2, { "し", "お" }, "塩", "しお", 170, "「し○」と読む、しょっぱい")
combo(2, { "お", "く" }, "億", "おく", 200, "「お○」と読む、大きな数")
combo(2, { "ま", "ち" }, "街", "まち", 180, "「ま○」と読む、にぎやかな場所")
combo(3, { "春", "風" }, "春風", "はるかぜ", 260, "春に吹く風")
combo(3, { "夏", "雲" }, "夏雲", "なつぐも", 260, "夏の入道雲")
combo(3, { "秋", "月" }, "秋月", "あきづき", 280, "秋の月")
combo(3, { "冬", "雪" }, "冬雪", "ふゆゆき", 280, "冬の雪")
combo(3, { "山", "海" }, "山海", "さんかい", 280, "山と海")
combo(3, { "花", "火" }, "花火", "はなび", 300, "夏の夜空に咲く花")
combo(3, { "星", "月" }, "星月", "ほしづき", 300, "星と月")
combo(3, { "天", "地" }, "天地", "てんち", 320, "天と地")
combo(3, { "海", "空" }, "海空", "かいくう", 300, "海と空")
combo(3, { "雪", "山" }, "雪山", "ゆきやま", 300, "雪の山")
combo(3, { "雨", "雲" }, "雨雲", "あまぐも", 260, "雨を降らせる雲")
combo(3, { "風", "雲" }, "風雲", "ふううん", 320, "風と雲、波乱の予感")
combo(3, { "電", "車" }, "電車", "でんしゃ", 320, "線路を走る乗り物")
combo(3, { "学", "校" }, "学校", "がっこう", 240, "勉強する場所")
combo(3, { "先", "生" }, "先生", "せんせい", 240, "教えてくれる人")
combo(3, { "友", "達" }, "友達", "ともだち", 340, "仲のいい人")
combo(3, { "家", "族" }, "家族", "かぞく", 340, "いっしょに暮らす人たち")
combo(3, { "音", "楽" }, "音楽", "おんがく", 340, "聞いて楽しむ音")
combo(3, { "映", "画" }, "映画", "えいが", 520, "スクリーンで見る物語")
combo(3, { "写", "真" }, "写真", "しゃしん", 360, "カメラで写す")
combo(3, { "図", "書" }, "図書", "としょ", 300, "本のこと")
combo(3, { "銀", "行" }, "銀行", "ぎんこう", 360, "お金を預ける場所")
combo(3, { "病", "院" }, "病院", "びょういん", 360, "病気を治す場所")
combo(3, { "空", "港" }, "空港", "くうこう", 380, "飛行機の港")
combo(3, { "海", "岸" }, "海岸", "かいがん", 360, "海のきし")
combo(3, { "夢", "空" }, "夢空", "ゆめぞら", 560, "夢の空")
combo(3, { "桜", "雪" }, "桜雪", "さくらゆき", 620, "桜と雪")
combo(3, { "龍", "雲" }, "龍雲", "りゅううん", 700, "龍の形の雲")
combo(3, { "麒", "麟" }, "麒麟", "きりん", 1600, "伝説の聖獣")
combo(3, { "鳳", "凰" }, "鳳凰", "ほうおう", 1600, "伝説の鳥の王")
combo(3, { "饕", "餮" }, "饕餮", "とうてつ", 1700, "最果ての怪物")
combo(3, { "魑", "魅" }, "魑魅", "ちみ", 1700, "山の化け物")
combo(3, { "魍", "魎" }, "魍魎", "もうりょう", 1700, "川の化け物")
combo(3, { "薔", "薇" }, "薔薇", "ばら", 1500, "とげのある花")
combo(3, { "檸", "檬" }, "檸檬", "れもん", 1500, "黄色い酸っぱい果物")
combo(4, { "龍", "星" }, "星龍", "ほしりゅう", 1100, "星をまとう龍")
combo(4, { "虎", "月" }, "月虎", "つきとら", 900, "月の下の虎")
combo(4, { "桜", "鳥" }, "桜鳥", "さくらどり", 950, "桜色の鳥")
combo(4, { "夢", "花" }, "夢花", "ゆめはな", 900, "夢に咲く花")
combo(4, { "海", "星" }, "海星", "ひとで", 850, "海の星、正体は…")
combo(4, { "雪", "花" }, "雪花", "ゆきはな", 850, "雪の花")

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

-- 文字の上の金額表示は控えめに（固まると醜いので、小さく・半透明・近づいたときだけ）
local function makeIncomeLabel(parent, income, offsetY)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.new(0, 140, 0, 36)
	gui.StudsOffset = Vector3.new(0, offsetY, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = 45 -- 近づいたときだけ見える
	gui.Parent = parent
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.SourceSansBold
	label.TextSize = 15
	label.TextColor3 = Color3.fromRGB(255, 240, 150)
	label.TextTransparency = 0.25
	label.TextStrokeTransparency = 0.6
	label.Text = "💰" .. income .. "/秒"
	label.Parent = gui
	return label
end

-- お店のおじさんの吹き出し（白い角丸＋しっぽ、黒文字）
local function makeSpeechBubble(parent, offsetY)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.new(0, 330, 0, 118)
	gui.StudsOffset = Vector3.new(0, offsetY, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 35 -- お店の近くでだけ見える
	gui.Enabled = false
	gui.Parent = parent
	-- しっぽ（45度回した四角を吹き出しの下に置く）
	local tail = Instance.new("Frame")
	tail.Size = UDim2.new(0, 22, 0, 22)
	tail.Position = UDim2.new(0.5, -11, 1, -24)
	tail.Rotation = 45
	tail.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	tail.BorderSizePixel = 0
	tail.ZIndex = 1
	tail.Parent = gui
	local bubble = Instance.new("Frame")
	bubble.Size = UDim2.new(1, 0, 1, -14)
	bubble.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	bubble.BorderSizePixel = 0
	bubble.ZIndex = 2
	bubble.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 18)
	corner.Parent = bubble
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 16)
	padding.PaddingRight = UDim.new(0, 16)
	padding.PaddingTop = UDim.new(0, 10)
	padding.PaddingBottom = UDim.new(0, 10)
	padding.Parent = bubble
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.SourceSansBold
	label.TextSize = 19
	label.TextColor3 = Color3.fromRGB(30, 30, 30)
	label.TextWrapped = true
	label.Text = ""
	label.ZIndex = 3
	label.Parent = bubble
	return gui, label
end

local world = Instance.new("Folder")
world.Name = "MojiGame"
world.Parent = workspace

-- ===== フィールド（v2で大きく拡張）=====
-- 地面: x=-80〜1240（長さ1320）、幅220
makePart("Ground", Vector3.new(1320, 1, 220), Vector3.new(580, -0.5, 0),
	Color3.fromRGB(110, 190, 110), world)
-- 安全地帯の床
makePart("SafeFloor", Vector3.new(90, 1.2, 220), Vector3.new(-35, -0.4, 0),
	Color3.fromRGB(255, 240, 200), world)
local safeLine = makePart("SafeLine", Vector3.new(1, 0.3, 220),
	Vector3.new(SAFE_X, 0.2, 0), Color3.fromRGB(255, 80, 80), world)
safeLine.CanCollide = false

-- 川（2本）と橋。川の中は足が遅くなるので、橋を渡るのが近道
local RIVERS = {
	{ x1 = 442, x2 = 468, bridges = { 34, -52 } },
	{ x1 = 792, x2 = 818, bridges = { -24, 58 } },
	{ x1 = 1092, x2 = 1118, bridges = { 20, -60 } },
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
	{ x = 420, z = -88 }, { x = 660, z = 88 },
	{ x = 960, z = -86 }, { x = 1175, z = 92 },
}
-- 巣の配置はサーバーごとにランダム（横一直線にしない）。
-- 景色の散布より先に位置を決めておく。
local nestRng = Random.new()
local nestPositions = {}
for _, zone in ipairs(ZONES) do
	for _, nestDef in ipairs(zone.nests) do
		local px, pz
		for _ = 1, 40 do
			px = zone.x + nestRng:NextNumber(-38, 38)
			pz = math.clamp(nestDef.z + nestRng:NextNumber(-20, 20), -92, 92)
			local ok = true
			for _, other in ipairs(nestPositions) do
				local dx, dz = px - other.x, pz - other.z
				if dx * dx + dz * dz < 26 * 26 then
					ok = false
					break
				end
			end
			if ok then
				break
			end
		end
		nestDef.posX, nestDef.posZ = px, pz
		table.insert(nestPositions, { x = px, z = pz })
	end
end

local function nearNest(x, z, distance)
	for _, spot in ipairs(HIDDEN_CENTERS) do
		local dx = x - spot.x
		local dz = z - spot.z
		if dx * dx + dz * dz < (distance + 12) ^ 2 then
			return true
		end
	end
	for _, pos in ipairs(nestPositions) do
		local dx = x - pos.x
		local dz = z - pos.z
		if dx * dx + dz * dz < distance * distance then
			return true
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
		local x = rng:NextNumber(30, 1220)
		local z = rng:NextNumber(-100, 100)
		if not nearNest(x, z, 17) and not nearRiver(x) then
			makeOne(x, z)
			placed = placed + 1
		end
	end
end

scatter(140, function(x, z) -- 木（幹はぶつかる、葉はぶつからない）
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

scatter(60, function(x, z) -- 岩（ぶつかる。隠れる・回り込む駆け引き用）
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

scatter(180, function(x, z) -- 花（飾り）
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
for i = 1, 20 do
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
	cloud.Position = Vector3.new(rng:NextNumber(-60, 1240), 55,
		rng:NextNumber(-120, 120))
	cloud.Color = Color3.fromRGB(255, 255, 255)
	cloud.Transparency = 0.35
	cloud.Anchored = true
	cloud.CanCollide = false
	cloud.Parent = world
end

-- 距離の看板（安全地帯まであと何メートルか）
for x = 100, 1200, 100 do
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
	{ kind = "hint", icon = "💡", name = "ヒント",
		desc = "図鑑と合言葉のヒントが詳しくなる" },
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
	elseif kind == "hint" then
		local level = state and state.hint or 0
		return HINT_PRICES[level + 1]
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
-- 猫=ひらがな / 鬼=数字 / 犬=1年生 / 鳥=2年生 / 狐=3年生
-- 熊=4年生 / 狼=5年生 / 虎=6年生 / 龍=最果て（漢検1級）
local GUARD_SPECS = {
	cat = { size = 5.5, color = Color3.fromRGB(245, 170, 90) },
	dog = { size = 6, color = Color3.fromRGB(170, 120, 75) },
	oni = { size = 7.5, color = Color3.fromRGB(200, 70, 70) },
	bird = { size = 6.5, color = Color3.fromRGB(90, 160, 235) },
	fox = { size = 6.5, color = Color3.fromRGB(235, 120, 60) },
	bear = { size = 8, color = Color3.fromRGB(120, 85, 60) },
	wolf = { size = 7.5, color = Color3.fromRGB(130, 140, 165) },
	tiger = { size = 8, color = Color3.fromRGB(245, 140, 40) },
	dragon = { size = 9.5, color = Color3.fromRGB(60, 170, 110) },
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
	elseif kind == "fox" or kind == "wolf" then
		for _, side in ipairs({ -1, 1 }) do -- とがった耳
			guardPart(model, position, "WedgePart", nil,
				Vector3.new(1.5 * u, 2.6 * u, 0.7 * u),
				Vector3.new(side * 1.9 * u, 3.8 * u, 0),
				spec.color, CFrame.Angles(0, math.rad(90), 0))
		end
		guardPart(model, position, "WedgePart", nil, -- とがった鼻先
			Vector3.new(2.2 * u, 1.6 * u, 3 * u),
			Vector3.new(0, -1 * u, -4.2 * u),
			kind == "fox" and Color3.fromRGB(255, 245, 230)
				or Color3.fromRGB(90, 100, 125),
			CFrame.Angles(0, math.rad(180), 0))
		for i = 1, 3 do -- ふさふさのしっぽ
			guardPart(model, position, "Part", Enum.PartType.Ball,
				Vector3.new((1.4 + i * 0.3) * u, (1.4 + i * 0.3) * u,
					(1.4 + i * 0.3) * u),
				Vector3.new(0, (-1 + i * 1.1) * u, (3.6 + i * 0.6) * u),
				i == 3 and Color3.fromRGB(255, 250, 240) or spec.color)
		end
	elseif kind == "bear" then
		for _, side in ipairs({ -1, 1 }) do -- 丸い耳
			guardPart(model, position, "Part", Enum.PartType.Ball,
				Vector3.new(1.9 * u, 1.9 * u, 0.9 * u),
				Vector3.new(side * 2.3 * u, 3.4 * u, 0), spec.color)
			guardPart(model, position, "Part", Enum.PartType.Ball,
				Vector3.new(1 * u, 1 * u, 0.5 * u),
				Vector3.new(side * 2.3 * u, 3.4 * u, -0.5 * u),
				Color3.fromRGB(220, 190, 160))
		end
		guardPart(model, position, "Part", Enum.PartType.Ball, -- 鼻先
			Vector3.new(3.2 * u, 2.2 * u, 1.8 * u),
			Vector3.new(0, -1.2 * u, -3.4 * u),
			Color3.fromRGB(225, 200, 170))
		guardPart(model, position, "Part", Enum.PartType.Ball, -- 鼻
			Vector3.new(1.2 * u, 0.9 * u, 0.8 * u),
			Vector3.new(0, -0.5 * u, -4.4 * u), Color3.fromRGB(40, 30, 30))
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
		local position = Vector3.new(nestDef.posX or zone.x, 0,
			nestDef.posZ or nestDef.z)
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
	local base = Vector3.new(420, 0, -88)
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
		guardKind = "fox", guardSpeed = 31,
		income = 80, color = Color3.fromRGB(150, 220, 255),
		hidden = true, eggScale = 1.15,
		kanji = chars({ "島", "波", "箱", "畑", "虹", "兎" },
			{ ["島"] = "しま", ["波"] = "なみ", ["箱"] = "はこ",
				["畑"] = "はたけ", ["虹"] = "にじ", ["兎"] = "うさぎ" }),
	})
end

-- 廃屋の中: 入口が狭く、守り手は中に入れない。入口で待っている
do
	local center = Vector3.new(660, 0, 88)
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
		guardKind = "wolf", guardSpeed = 41,
		income = 300, color = Color3.fromRGB(210, 160, 255),
		hidden = true, eggScale = 1.25,
		shelter = {
			minX = center.X - 14, maxX = center.X + 14,
			minZ = center.Z - 11, maxZ = center.Z + 11,
			wait = center + Vector3.new(-19, 4, 9),
		},
		kanji = chars({ "桜", "夢", "龍", "情", "精", "製" },
			{ ["桜"] = "さくら", ["夢"] = "ゆめ", ["龍"] = "りゅう",
				["情"] = "じょう", ["精"] = "せい", ["製"] = "せい" }),
	})
end

-- 谷の中: 両側の尾根と、尾根を渡る橋。谷底か橋か、ルートを選ぶ
do
	local center = Vector3.new(960, 0, -86)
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
		guardKind = "tiger", guardSpeed = 46,
		income = 600, color = Color3.fromRGB(210, 160, 255),
		hidden = true, eggScale = 1.25, guardY = 4,
		kanji = chars({ "異", "遺", "映", "忘", "困", "衆" },
			{ ["異"] = "ことなる", ["遺"] = "のこす", ["映"] = "うつる",
				["忘"] = "わすれる", ["困"] = "こまる", ["衆"] = "しゅう" }),
	})
end

-- 山の影: 大きな山の裏側、暗い影の中
do
	local center = Vector3.new(1175, 0, 94)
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
	shadow.CFrame = CFrame.new(Vector3.new(1199, 0.25, 94))
		* CFrame.Angles(0, 0, math.rad(90))
	shadow.Color = Color3.fromRGB(35, 40, 60)
	shadow.Transparency = 0.45
	shadow.Anchored = true
	shadow.CanCollide = false
	shadow.Parent = world
	featherTrail({
		Vector3.new(1139, 0.4, 66), Vector3.new(1157, 0.4, 60),
		Vector3.new(1179, 0.4, 62), Vector3.new(1195, 0.4, 74),
	})
	addNest({
		position = Vector3.new(1199, 0, 94),
		guardHome = Vector3.new(1213, 6, 78),
		guardKind = "dragon", guardSpeed = 52,
		income = 1200, color = Color3.fromRGB(255, 205, 60),
		hidden = true, eggScale = 1.4,
		kanji = chars({ "麒", "麟", "鳳", "凰", "薔", "薇" },
			{ ["麒"] = "き", ["麟"] = "りん", ["鳳"] = "ほう",
				["凰"] = "おう", ["薔"] = "しょう", ["薇"] = "び" }),
	})
end

-- ===== 合言葉の門 =====
-- 特定の組み合わせを発見したプレイヤーだけが先へ進める。
-- 合言葉は門より手前で集められる素材で作れるもの（詰み防止）。
-- 門はエリアの境目に7つ。合言葉は候補が複数あり、
-- プレイヤーごとにランダムに1つ決まる（セーブに記録される）。
-- 候補はどれも門より手前で集められる素材で作れる（詰み防止）。
-- 合言葉の言い換えヒントは石碑には出さず、お店のヒントLv3以上で
-- 買った人の図鑑に、自分の合言葉の分だけ1つ表示される。
local GATES = {
	{ index = 1, x = 165, circles = "○",
		candidates = { "風", "雨", "月" },
		hints = { ["風"] = "頬をなでるもの", ["雨"] = "空から降るもの",
			["月"] = "夜に光るもの" } },
	{ index = 2, x = 315, circles = "○",
		candidates = { "明", "林", "岩" },
		hints = { ["明"] = "太陽と月", ["林"] = "木が2つ",
			["岩"] = "山の大きな石" } },
	{ index = 3, x = 465, circles = "○○",
		candidates = { "星空", "森林", "花鳥" },
		hints = { ["星空"] = "夜の空", ["森林"] = "木がいっぱい",
			["花鳥"] = "花と鳥の絵" } },
	{ index = 4, x = 615, circles = "○○",
		candidates = { "空港", "海岸", "図書" },
		hints = { ["空港"] = "飛行機の港", ["海岸"] = "海のきし",
			["図書"] = "本のこと" } },
	{ index = 5, x = 765, circles = "○○",
		candidates = { "写真", "銀行", "病院" },
		hints = { ["写真"] = "カメラで写す",
			["銀行"] = "お金を預ける場所",
			["病院"] = "病気を治す場所" } },
	{ index = 6, x = 915, circles = "○○",
		candidates = { "桜雪", "夢空", "龍雲" },
		hints = { ["桜雪"] = "桜と雪", ["夢空"] = "夢の空",
			["龍雲"] = "龍の形の雲" } },
	{ index = 7, x = 1065, circles = "○○",
		candidates = { "映画", "星龍", "月虎" },
		hints = { ["映画"] = "スクリーンで見る物語",
			["星龍"] = "星をまとう龍", ["月虎"] = "月の下の虎" } },
}
-- そのプレイヤーの合言葉（未割当ならランダムに決める）
local function gatePassword(player, gate)
	local state = playerState[player]
	if not state then
		return gate.candidates[1]
	end
	state.gatePasswords = state.gatePasswords or {}
	local password = state.gatePasswords[gate.index]
	if not password then
		password = gate.candidates[math.random(1, #gate.candidates)]
		state.gatePasswords[gate.index] = password
	end
	return password
end
for _, gate in ipairs(GATES) do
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
	-- 石碑は置かない。門の「○」札だけが手がかり。
end

local function gateUnlocked(player, gate)
	local state = playerState[player]
	if not state then
		return false
	end
	local password = gatePassword(player, gate)
	for _, entry in ipairs(COMBOS) do
		if entry.result == password and state.discovered[entry.id] then
			return true
		end
	end
	return false
end

-- 次に開ける門（ヒント表示用）
local function nextGate(player)
	for _, gate in ipairs(GATES) do
		if not gateUnlocked(player, gate) then
			return gate
		end
	end
	return nil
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
			local password = gatePassword(player, gate)
			for _, entry in ipairs(COMBOS) do
				if entry.result == password then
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
-- 全350文字の輪郭データをBase64で埋め込み、サーバー起動時に
-- （圧縮なし: Zstdフレームに解凍後サイズが無いとRobloxの
--  DecompressBufferが失敗するため、確実な無圧縮にした）
-- EditableMeshで立体文字を作ってテンプレート化する。
-- Mesh / Image APIsが無効な環境では失敗をログに残し、板文字に戻る。
local AssetService = game:GetService("AssetService")
local EncodingService = game:GetService("EncodingService")
local GLYPH_DATA_B64 = [[
XgFCMAAAUQBTAFv9zP+B/ywABwBMAP78U/+9/NH+mvxK/pX8Bv6O/Sz+oP2c/tX9Av8o/mb/lP6//6P+5/7A/hv+pP3w/aD8pv3R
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
ACUABAAlACYABAAmACcABAAnAB8ABAAfACMAZzAAADEAKwBuAScDcvzCAo38ogEA/t8B8v8aAqr/2QFi/4UBIP8eAev+qADH/iIA
uv6R/8L+I//a/r/+Af9k/jb/Ev52/8n9wP+J/RQAUf3SAP38OgHg/BICwPx1AuD9xwHz/SYBGv6bAFr+YACE/i8CKwIfAzMCHQNA
AwUA7f7m/y7/0/93/9D/CADu/4UAJwD8AHYAaAGnARwC2QDAAUwBAAKbAkcA8wFlAVcBJAGvAZoA+wEAAI4DrgDeAsYBRQJ+AZ8C
+ADxAmMAAAABAAIAAAACAAMAAAADAAQAAAAEAAUAAAAFAAYAAAAGAAcAAAAHAAgAAAAIAAkAAAAJAAoAAAAKAAsACwAMAA0ACwAN
AA4ACwAOAA8ACwAPABAACwAQABEACwARABIACwASABMACwATABQAFAAVABYAFAAWABcAFAAXABgAFAAYABkAGgAbABwAGgAcAAAA
CwAUABkACwAZAB0ACwAdAB4ACwAeAB8ACwAfACAACwAgACEACwAhACIACwAiACMAJAAaAAAAAAALACMAAAAjACUAAAAlACYAAAAm
ACQAJwAoACkAJwApACoAJwAqACsALAAtAC4ALAAuAC8ALAAvADAAajAAAEYAQgBV/uz9Sf/T/VD/9v1v/yP+kv86/tj/T/5V/579
Vv6D/Xb+I/2Q/vr82f62/Df/hvzk/2L8agBj/OEAevw7Aaf8ewHl/JIBCv2wAV39uQHP/T4Ccv3UAu78YQPP/ekCMf5+Anj+rgHc
/qIB8wCbAPMAsgAd/9v/Iv9e/wr/9/7b/sz+vf6J/nT+YP4c/hEAU/67AD7+uwAU/qoArv2DAHb9eP90/VkAXv2x/1n9/v9P/Wv/
YQK2/4ADlf6eA4L+8QJc/j8CdP03Aob8RgKY/FIBDP5MAdz8Ef9g/Gb+Xv3k/d79q/5Z/pD/xv6AAB//ZwGPALABhgCkArr9lQBS
/dH/6AFAAQsDhACgA2EBrQL0AZoBfgITAa4BAAABAAIAAAACAAMAAAADAAQAAAAEAAUABgABAAAABgAAAAcABgAHAAgABgAIAAkA
BgAJAAoABgAKAAsABgALAAwADAANAA4ADAAOAA8ADAAPABAADAAQABEADAARABIADAASABMAFAAVABYAFAAWABcAFAAXABgAFAAY
ABkAGQAaABsAGQAbABwAGQAcAB0AGQAdAB4AGQAeAB8AGQAfACAAGQAgACEAGQAhACIAGQAiAAAAGQAAAAUAGQAFACMAGQAjACQA
GQAkACUAGQAlACYAGQAmACcAKAAGAAwAEwAUABkAEwAZACcAEwAnACkAKgAoAAwADAATACkADAApACsADAArACoALAAtAC4ALAAu
AC8ALAAvADAAMQAyADMAMQAzADQANQA2ADcANQA3ADgANQA4ADkANQA5ADoANQA6ADsAOwA8AD0AOwA9ACwAOwAsADAAOwAwADEA
OwAxADQAOwA0AD4AOwA+AD8AOwA/ADUAQABBAEIAQABCAEMAQABDAEQAQABEAEUAazAAACoAJAAYALH+LwA3/z7/T/8e/5H+Hv8J
/jv/rP1V/4T9nv9A/QYADv1GAPz82wDo/DkC7PxPAw39SQMp/m8CBP7DAfX9CQHz/ZEABP5EACj+HQBc/gj+YQJE/kUDHv1eA8L8
kACx/FH/yvzE/QL9ovz2/bP88/0d/QP+iv2U/m7/Ef7V/7P9//6s/cD/v/2NABQAqgKH/7gCh/+rAU0BmQEOA6sBDgO6AqkBowIA
AAEAAgAAAAIAAwAAAAMABAAAAAQABQAAAAUABgAAAAYABwAAAAcACAAIAAkACgAIAAoACwAIAAsADAAIAAwADQAIAA0ADgAIAA4A
DwAIAA8AEAAIABAAEQAIABEAEgAIABIAEwAIABMAAAAUABUAFgAUABYAFwAUABcAGAAUABgAGQAUABkAGgAaABsAHAAaABwAHQAa
AB0AHgAaAB4AHwAaAB8AIAAaACAAIQAaACEAIgAaACIAFAAjACQAJQAjACUAJgAjACYAJwAnACgAKQAnACkAIwBsMAAAYgBmAKn/
8/2MAPT9mwAY/rsANP7qAEb+jgDK/bH/cP3T/yT9CADo/FAAvPyoAKL8PAGa/I8BqPz8AdX8VwIb/aACd/0zA9T80AOb/XID//3+
AmD+HQMI/yYDvf8hAxwA9gLGAKQCVgEyAscBpAEYAlQBNAKmAE4CygBdA6j/ZgOu/+MCpP85Ain/GAK3/usB7/12AZn9swKj/EwC
Lv3BANL8TQBD/pMAoP7eAAr/HQGC/0wB4v5U/4z80f9W/EP/Pvzb/jD8Mv4h/WD+MP3S/lj9Sf+S/bv/6P0J/0n+Zf4y/Qv+O/zD
/Vv8aP2M/CD9zPzs/Bf9zfxq/cP8s/3L/Pr94vxA/gf9xv50/UH/B/54/1v+2f8Q/zgADgCGAHABDQLl/noBCv/UABD/dgD2/icA
yP7S/2f+UwFD/s4BGf6hAKf9S/3n/cIAjv1h/dn98gCD/Zn92P0vAYf93P37/VYBlf2JAbr9Ov8nABAC9v76AF8BXgE3Aa8B+ADQ
AdAAAgJuABwC+P8fAoD/AAABAAIAAAACAAMAAAADAAQABQABAAAABQAAAAYABQAGAAcABQAHAAgABQAIAAkABQAJAAoACgALAAwA
CgAMAA0ACgANAA4ACgAOAA8ADwAQABEADwARABIADwASABMADwATABQADwAUABUADwAVABYADwAWABcADwAXABgADwAYABkAGQAa
ABsAGQAbABwAHAAdAB4AHAAeAB8AHAAfACAAHAAgACEAHAAhACIAHAAiACMAIwAkACUAIwAlACYAIwAmACcAIwAnACgAIwAoACkA
IwApACoAIwAqACsALAAoACcAJwAtAC4AJwAuAC8AJwAvADAAJwAwADEAJwAxADIAJwAyADMAJwAzADQANAA1ADYANwAxADAANwAw
ADgANwA4ADkANwA5ADoANwA6ADsANwA7ADwANwA8AD0ANwA9AD4ANwA+AD8APwBAAEEAPwBBAEIAPwBCAEMAPwBDAEQAPwBEAEUA
PwBFAEYARwBIAEkARwBJAEoARwBKAEsARwBLAEwARwBMAAAARwAAAAQARwAEAE0ARwBNAE4ATwAFAAoAGQAcACMAGQAjACsALAAn
ADQALAA0ADYAUAA3AD8AUQBPAAoAUgBQAD8AUwBRAAoAUwAKAA8AVABSAD8AVQBTAA8AVgBUAD8AVwBVAA8ANgBWAD8ANgA/AEYA
WABXAA8ALAA2AEYATgBYAA8AWQAsAEYARwBOAA8AKwBZAEYAWgBHAA8AGQArAEYAGQBGAFsAGQBbAFwAGQBcAF0AGQBdAF4AGQBe
AF8AGQBfAGAAGQBgAGEAYQBaAA8AYQAPABkAbTAAAE4ATgCF/yz+ZwAI/nQANv6YAFn+zQBu/m0A4v2G/8X9ov9k/db/Gf0gAOH8
fAC9/OYArPyCAbH8/gHY/GECH/2VAl39wAKn/VkDBv3hA+D9dgNK/gkDof4gA7f/EgOnAOcCQQGiAr4BdgLwAQwCPQLOAVUCQwFp
AtgAXQJsADwCAQAKAmn/qgHg/j0B4v5QAU7/8AEA/1QCLv9/A/v9iQME/tsC+/0qAgj9DwJR/A0CbPwAAev9MAEp/Z3/H/xF/sL8
YP3N/eD+vv13/OD+d/zI/gb+y/4EABMCH/90AUH/5ABC/3YALP/z/+j+0f/J/p//gP5AAXL+4QFB/osAuf3g/Z4AuwCg/YT/ugAc
ACgBtABtARUBfAH5AJX9YQFwAaIBTQHWARQB/QHKABwCOwA+AZr9rgHk/XwBtf0AAAEAAgAAAAIAAwAAAAMABAAFAAEAAAAFAAAA
BgAFAAYABwAFAAcACAAFAAgACQAFAAkACgAFAAoACwALAAwADQALAA0ADgALAA4ADwALAA8AEAAQABEAEgAQABIAEwAQABMAFAAQ
ABQAFQAQABUAFgAQABYAFwAQABcAGAAQABgAGQAQABkAGgAQABoAGwAbABwAHQAbAB0AHgAbAB4AHwAbAB8AIAAbACAAIQAiACMA
JAAkACUAJgAkACYAJwAkACcAKAApACoAKwApACsALAAtAC4ALwAtAC8AMAAwADEAMgAwADIAMwAwADMANAA1ADYANwA1ADcAOAA1
ADgAOQA1ADkAOgA1ADoAOwA1ADsAAAA1AAAABAA1AAQAPAA1ADwAPQA+AAUACwAiACQAKAAiACgAKQAiACkALAAiACwAPwAiAD8A
LQAiAC0AMABAAD4ACwAhACIAMAAhADAANAAhADQAQQAhAEEAQgAhAEIAQwAhAEMARABFAEAACwBFAAsAEAAbACEARAAbAEQARgAb
AEYARwAbAEcASAAbAEgASQAbAEkASgBLAEUAEAAQABsASgAQAEoANQAQADUAPQAQAD0ATAAQAEwATQAQAE0ASwBuMAAAUgBSAHb8
uv+G/RAApf2MAOL9BwE8/nkBif10/4X8Ef+Y/MT+z/w9/vT8A/5K/ab9sP1r/ef9XP1Y/lz9w/6G/fX+qv1S/w7+qP+V/hcAnf9t
AMcAtgA8AtIA8v3N/739agDE/OkA3fzGASv9JQJf/XgCm/3BAt/9/gIr/jADfv5YA9f+dAM3/4oDCQCDA3oAcAPlAE8DSwEiA6kB
6QIAAqUCTwJWApQC/QHOApoB/QItASADuAA1AzoAPAO0/zQDNv8cA77+9AJO/r8C6P1+Aoz9MQI7/doB9/x6AcD8EwGY/KUAfvwx
ALL+2QFF/x8CnP0l/0wBJv6Y/zYCt/3o/oQBSf7Z/bz+5AGd/gD+o/4MAs/+Pv6d/koCQf9//sf+XgKC/7/+Jf9qAsj//v64/2sC
WQBg/wYBUgLcAB8CTwH6AC0CcgH6AdQBrwEAAAEAAgAAAAIAAwAAAAMABAAFAAEAAAAFAAAABgAFAAYABwAFAAcACAAFAAgACQAF
AAkACgAFAAoACwAFAAsADAAMAA0ADgAMAA4ADwAMAA8AEAAMABAAEQAMABEAEgAMABIAEwAMABMAFAAVABYAFwAVABcAGAAVABgA
GQAVABkAGgAVABoAGwAVABsAHAAVABwAHQAVAB0AHgAVAB4AHwAfACAAIQAfACEAIgAfACIAIwAfACMAJAAfACQAJQAfACUAJgAf
ACYAJwAfACcAKAAfACgAKQAfACkAKgAqACsALAAqACwALQAqAC0ALgAqAC4ALwAqAC8AMAAqADAAMQAqADEAMgAqADIAMwAqADMA
NAAqADQANQA1ADYANwA1ADcAOAA1ADgAAAA1AAAABAA1AAQAOQA1ADkAOgA7AAUADAA8ABUAHwAqADUAOgAqADoAPQA+ADsADAA/
ADwAHwBAAD4ADABBAD8AHwBCAEAADABDAEEAHwBEAEIADABFAEMAHwBGAEQADABHAEUAHwBIAEYADABIAAwAFABJAEcAHwBKAEgA
FABLAEkAHwBMAEoAFABNAEsAHwBNAB8AKgA9AEwAFABOAE0AKgAqAD0AFAAqABQATwAqAE8AUAAqAFAAUQAqAFEATgBvMAAARQBD
ALb9OgL4/VQD1vxtA4X80gBr/DP/cvxm/oX8r/2//JP8rf2m/Kj9Av2z/V/9Sv5T/8r9vP9s/eP+ZP2l/4D9zACU/vT9if8P/pD/
Nf6i/1X+0/95/pD/6P2X/r/9tP5i/ez+Fv0S//b8b//G/OP/qPxqAJ786wCp/FEByvyeAf781AFD/fUBl/0EAvb9BAMi/ZUD/v3C
AqX+/QEN/+YBEAEsAzQBLAM6AuYBCgL5AWsDzQBrA9sA8gLeAPcBzv/3Adv+CALb/g4B4AADAe4AU/8hAFj/4P9P/27/Lf89/xT/
7P7V/rT+hv6i/lj+GACN/lEAkv75AHr+sf+9/fkAVf7pAOz96f+i/cQAuP2eAKL9TQCW/QAAAQACAAAAAgADAAAAAwAEAAAABAAF
AAAABQAGAAAABgAHAAcACAAJAAcACQAKAAcACgALAAcACwAMAAcADAANAAcADQAOAAcADgAPAAcADwAAABAAEQASABAAEgATABAA
EwAUABUAEQAQABUAEAAWABUAFgAXABUAFwAYABUAGAAZABUAGQAaABUAGgAbABUAGwAcABwAHQAeABwAHgAfABwAHwAgABwAIAAh
ABwAIQAiACIAIwAkACIAJAAlACIAJQAmACIAJgAnACcAKAApACcAKQAqACoAKwAsACoALAAtACoALQAuAC8AMAAxAC8AMQAyADMA
NAA1ADMANQA2ADMANgA3ADMANwA4ADMAOAA5ADMAOQA6ADMAOgAQADMAEAAUADMAFAA7ADMAOwA8ADMAPAA9AD4AFQAcACcAKgAu
ACcALgAvACcALwAyACcAMgAzACcAMwA9ACcAPQA/ACcAPwBAAEEAPgAcACIAJwBAACIAQABCACIAQgBDAEQAQQAcABwAIgBDABwA
QwBEAHIwAABAAD4AGP0AA2v8/gKA/OwBEf4fAmP9IAED/VUAy/x1/7/80P7W/CL+Fv2U/Xn9Jv34/dj8jP6p/C//mvy5/6P8MwC9
/JwA6Pz2ACH9QgFn/YABuP2xART+1gF3/vAB4v7/AVP/AQI+AHACkP/rAvb+lQPq/wcDgQDNAs0AcAJoARQCTALVAWYDywAdA/AA
rAIUAfEBNAGhADABDQAfAYf/AQEQ/9UAqf6dAFT+gf9UAuL/fQKU/2YDCf9CAxD+GQNXABD+BADe/aP/v/1S/zACNf+1/dX+vf1/
/tf9Nv4E/hj+Iv7q/W7+2/2d/s79C//k/c7/+f7XAR3+fwBD/tAAm/5hAQAAAQACAAAAAgADAAMABAAFAAMABQAGAAMABgAHAAMA
BwAIAAMACAAJAAMACQAKAAoACwAMAAoADAANAAoADQAOAAoADgAPAAoADwAQAAoAEAARAAoAEQASAAoAEgATAAoAEwAUABQAFQAW
ABQAFgAXABQAFwAYABgAGQAaABgAGgAbABgAGwAcABgAHAAdABgAHQAeABgAHgAfABgAHwAgABgAIAAhABgAIQAiABgAIgAjABgA
IwAkABgAJAAlABgAJQAmABgAJgAnABgAJwAoABgAKAApACoAKwAsACoALAAtACoALQAuACoALgAAACoAAAADABQAGAApABQAKQAv
ABQALwAwABQAMAAxADIAKgADAAoAFAAxAAoAMQAzAAoAMwA0AAoANAA1AAoANQA2AAoANgA3AAoANwA4AAoAOAA5AAoAOQA6AAoA
OgA7ADwAMgADAAMACgA7AAMAOwA9AAMAPQA+AAMAPgA/AAMAPwA8AHUwAAA0ACwAxf2w/df+qv43/nf/yf0L/0H9m/6u/DL+IPzc
/b/8+fzCAov94gIb/eADo/2gA0n+RwMD/+ECtv97AkcAmAHQ/94Bbv9BAsD+M/+Q/Vf+vP1//qf8Xf+M/D0Aj/zMALz8GQH0/DgB
Gf1lAXj9dQH1/WoBVv5MAbf+GgEa/38A6P9s/wABnv5UAGH/rv/k/xL/KACi/kYAWP7N/439UQAU/ksA5/05AMT9HgCp/UAA5QG8
/4QBZgDrAJQB1gFVAXoCggDqAjf/dAOc/rMCiP9OAgAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAABQAGAAAABgAHAAgACQAKAAgA
CgALAAgACwAMAAgADAANAAgADQAOAA4ADwAQAA4AEAARAA4AEQAIABIAEwAUABIAFAAVABIAFQAWABIAFgAXABIAFwAYABIAGAAZ
ABIAGQAaABoAGwAcABoAHAAdABoAHQAeABoAHgAfABoAHwAgACAAIQAiACAAIgAjACAAIwAkACAAJAAlACYAEgAaABoAIAAlABoA
JQAnABoAJwAoABoAKAApABoAKQAqABoAKgAmACsALAAtACsALQAuACsALgAvACsALwAwACsAMAAxADEAMgAzADEAMwArAHgwAAAV
ABMAmPwBADD8qf8x/aP+tf1q//j+GwEw/1EBp/8hAW4B/v5aAvj99wJZ/dADVf48AuL/HABBAqz/kgJk/6cCQP+nAvj+lAKM/kgC
/PxoAHX/TgFY/1kBAAABAAIAAAACAAMAAAADAAQAAAAEAAUABgAHAAgABgAIAAkABgAJAAoABgAKAAsABgALAAwABgAMAA0ABgAN
AA4ABgAOAA8ABgAPABAABgAQABEAEgAAAAUAEwAGABEAEQASAAUAEQAFABQAEQAUABMAezAAAEoASACv/iD+mv/z/Z//Jv67/0/+
2/9j/h0Adv6l/9P9sP69/c7+YP0I/xb9Lf/4/Ib/y/wpAKn84ACx/EIBzvxqAeP8qgEa/cEBOv3fAYb96QHz/XwCi/0FAw79jQPz
/SgDSP7AAo/+PwLU/t0B/P7QATcAMQNSADEDRgHOASQBzgEsAgUDRgIFAy8DlAELA9v/BwMd/xEDHf8oAtoAIgLaABkB/v4mAf7+
NADcAC4A5QA2/1wAP//Z/zP/bf8R/xn/3f7c/pr+x/50/lQAef7tAGT+yP+u/eQA8P0TAJT9YQCS/ccAvP2mAKT9u/07Av79VQPa
/G4DivzSAHP8Mv+F/On9nfxC/cX8kvy2/aX8sv0I/cX9e/1U/lL/1P27/3P93P5s/aT/hv3MAAAAAQACAAAAAgADAAAAAwAEAAAA
BAAFAAYAAQAAAAYAAAAHAAYABwAIAAYACAAJAAYACQAKAAYACgALAAYACwAMAAwADQAOAAwADgAPAAwADwAQAAwAEAARAAwAEQAS
AAwAEgATABQAFQAWABQAFgAXABQAFwAYABQAGAAZABQAGQAaABsAHAAdABsAHQAeAB8AIAAhAB8AIQAiAB8AIgAjAB8AIwAkAB8A
JAAlAB8AJQAmAB8AJgAnACcAKAApACcAKQAqACcAKgArACsALAAtACsALQAuACsALgAvACsALwAwACsAMAAxACsAMQAAACsAAAAF
ACsABQAyACsAMgAzADQABgAMABMAFAAaAB4AHwAnAB4AJwArAB4AKwAzAB4AMwA1ADYANAAMAAwAEwAaABsAHgA1ADcANgAMABoA
GwA1ABoANQA4ADkANwAMAAwAGgA4AAwAOAA5ADoAOwA8ADoAPAA9ADoAPQA+ADoAPgA/ADoAPwBAADoAQABBAEEAQgBDAEEAQwBE
AEEARABFAEEARQBGAEEARgBHAEEARwBIAEEASABJAEEASQA6AH4wAABAAEAAEv3N/RL+7v0g/g7+Yf5D/hf+t/0h/Wb9TP0P/W39
6/zD/a/8+P2Y/Hj+efwT/278yP+H/CQAsPxKAMr8gwAK/a4AgP2uAPn9cwGL/VYC1fzuAsH9WgIv/soBhf4hAdP+ogD+/pMA+P+9
AiIAvQIZAY8A5wCPAL8BpALuAaYC3wKYAboCkwCmAqIAkgOG/5IDk/+eAnX+qAI6/cwCQP3dAXP+vwGR/7cBZv7mADD9BgEy/Q8A
YP75/5P/8/+b/zD/y/4z/0D+HP/M/e/+c/2v/jb9X/4i/TL+1P5d/qT/T/4p/pf9j//fAEj+fv2g/8D9jf5l/e3+XP2C/4j9Tv9o
/QAAAQACAAAAAgADAAQAAQAAAAQAAAAFAAQABQAGAAQABgAHAAQABwAIAAQACAAJAAQACQAKAAoACwAMAAoADAANAAoADQAOAAoA
DgAPAAoADwAQAAoAEAARABIAEwAUABIAFAAVABIAFQAWABIAFgAXABIAFwAYABkAGgAbABkAGwAcAB0AHgAfAB0AHwAgAB0AIAAh
ACEAIgAjACEAIwAkACUAJgAnACUAJwAoACUAKAApACoAKwAsACoALAAtACoALQAuAC8AMAAxAC8AMQAyAC8AMgAzAC8AMwA0AC8A
NAA1AC8ANQAAAC8AAAADAC8AAwA2AC8ANgA3ADgABAAKABEAEgAYABEAGAAZAB0AIQAkAB0AJAAlAB0AJQApAB0AKQA5ADkAKgAu
ADkALgAvADkALwA3ADoAOAAKABwAHQA5ABwAOQA3ABwANwA7ADwAOgAKABkAHAA7AD0APAAKABEAGQA7ABEAOwA+ABEAPgA/AD8A
PQAKAD8ACgARAH8wAAA/AD8ARvxn/jn9wv5E/QT/ZP1F/5j9gv9F/Yj+bvzk/b78hf0u/VD9qf1H/SX+ZP10/pb9zv7+/TD/t/67
//f/KACG/Zj/Pf12AIf8MwH8/MgBgf05Ahf+jALA/kADLf66A1H/2QLd/wEDYgHuAYEB8gHuAOgBVQAOAaUAIADcAAABtQI6AfcC
kgB5AyoAXwNX/1EDSv5JA5z9VAOm/UUCuf9mAhH/6gBK/s4AnP2RAAz9NQCg/MD/W/w2/0n86v7g/bb/cP7u/6j++f9l/WX+0gAE
/tUAagJE/hz//v2i/pH9Wf5KAY3+2v14/rj9YP6EAez+rQFM/0AA3f/AALf/AAABAAIAAAACAAMAAAADAAQABQABAAAABQAAAAYA
BQAGAAcABQAHAAgABQAIAAkABQAJAAoACgALAAwACgAMAA0ACgANAA4ADwAQABEADwARABIADwASABMADwATABQADwAUABUAFQAW
ABcAFQAXABgAFQAYABkAFQAZABoAFQAaABsAFQAbABwAFQAcAB0AFQAdAB4AHwAgACEAHwAhACIAHwAiACMAHwAjACQAHwAkACUA
HwAlACYAHwAmACcAHwAnACgAKAApACoAKAAqACsAKAArACwAKAAsAC0AKAAtAC4AKAAuAAAAKAAAAAQAKAAEAC8AKAAvADAAKAAw
ADEAMgAFAAoAMwAPABUANAAfACgANAAoADEANAAxADUANAA1ADYANwAyAAoAOAAzABUAHgA0ADYAHgA2ADkAOgA3AAoAOwA4ABUA
OQA6AAoAOQAKAA4APAA7ABUAPAAVAB4AHgA5AA4AHgAOAD0AHgA9AD4AHgA+ADwAgDAAAFgAVgB3/Ab/UP1Z/1z9rv98/e7/Wv0b
/478mv65/Eb+8/wJ/jj94f2C/c79yv3O/c79Wf3i/RL99f3y/Dj+ufyq/o78WP93/Mj/dPyUAHz8NQGN/JABovz7Acr8SwL7/IMC
Nf2oAnj9vQLH/coCXP7LAhb/pwFu/7UB5v63AVD+nwH3/XUBxP02AaD9vQCD/RIAc/1x/3b9J/+B/c7+Tv4W/9P+N/9v/zn/xv8v
/xQA/f6FAP3+mAG3/68BdADTAXQAzwK3/6MC/f6GAgL/IQMS/4wD7P2MA/z9IwMB/nMCPP14AnD8jgJ+/JgBAf6IAQH++QCM/eoA
Lv2/AOD8fACm/CUAkPzz/3f8g/+s/RgA5/0nABD+HgA3/vj/R/7L/3P97v73/pT93P6v/c/+0f2m/cz+Sf6I/z3+N/8r/gr/Av7a
/tv9yv7oAugBGwKZAtMBywIjAR0C/QFeAdQCeQCQAzoBAAABAAIAAAACAAMABAABAAAABAAAAAUABAAFAAYABAAGAAcABAAHAAgA
BAAIAAkABAAJAAoACgALAAwACgAMAA0ACgANAA4ACgAOAA8ACgAPABAACgAQABEACgARABIACgASABMACgATABQACgAUABUAFQAW
ABcAFQAXABgAFQAYABkAFQAZABoAFQAaABsAFQAbABwAFQAcAB0AFQAdAB4AFQAeAB8AFQAfACAAFQAgACEAFQAhACIAFQAiACMA
FQAjACQAFQAkACUAJgAnACgAJgAoACkAJgApACoAJgAqACsAJgArACwALAAtAC4ALAAuAC8ALAAvADAALAAwADEAMgAzADQAMgA0
ADUAMgA1ADYANwA4ADkANwA5ADoAOwA8AD0AOwA9AD4AOwA+AD8AOwA/AEAAOwBAAEEAOwBBAAAAOwAAAAMAOwADAEIAOwBCAEMA
OwBDAEQAOwBEAEUAOwBFAEYARwAEAAoACgAVACUACgAlAEgACgBIAEkACgBJAEoACgBKACYAJgAsADEAJgAxADIAJgAyADYANgA3
ADoAOgA7AEYASwBHAAoASwAKACYAJgA2ADoAJgA6AEYAJgBGAEwAJgBMAE0AJgBNAE4AJgBOAE8AJgBPAFAAJgBQAEsAUQBSAFMA
UQBTAFQAUQBUAFUAUQBVAFYAUQBWAFcAgTAAAFEAUwBU/ewA1P7zAHL/PgEmAGgBHv86AAj9hQCy/Nv/jfxk/3n86/5t/cT+f/1K
/7T90v8I/k8AZ/5x/8v+vP6D/Vn+evxu/pL8+/3A/J79/fxY/Uf9KP2a/RD9EP4T/Vb+Jf26/lf9/P6I/WL/7P2q/5r9fgBC/goA
wP5fAFP/qwD3/ygBXAHIAJX9+P9y/ZkAfvxpAa/8xwHU/G8CNP30ArT9KQP//VMDU/5yA67+hQMR/4cD1v9kA3wARgPHAPUCTQHC
AocBSALnAbcBLAJnAUMCqgFmA4gAggN/AOwCZQBWAuz/SgJ2/zIC//4MAoj+2AE0/iEDIf3LAlf9TAKu/UcBpP0x/h8Bsf3S/34A
af+l/8H9If6vAfz9Cv4h/hYCXf5q/lf+PAKU/m0CC/+2ARwBAQLcADwCjAB4Akr/ZQIuAHoCxP8AAAEAAgAAAAIAAwAEAAEAAAAE
AAAABQAFAAYABwAFAAcACAAFAAgACQAFAAkACgAFAAoACwAFAAsADAAMAA0ADgAPAAkACAAPAAgAEAAPABAAEQAPABEAEgAPABIA
EwAPABMAFAAPABQAFQAPABUAFgAPABYAFwAXABgAGQAXABkAGgAaABsAHAAaABwAHQAaAB0AHgAaAB4AHwAaAB8AIAAhACIAIwAh
ACMAJAAhACQAJQAhACUAJgAhACYAJwAhACcAKAAhACgAKQApACoAKwApACsALAApACwALQApAC0ALgApAC4ALwApAC8AMAApADAA
MQApADEAMgApADIAMwAzADQANQAzADUANgAzADYANwAzADcAOAAzADgAOQAzADkAOgAzADoAOwA7ADwAPQA7AD0APgA7AD4APwA7
AD8AAAA7AAAAAwAEAAUADAAEAAwADgBAAA8AFwAXABoAIABBACEAKQAzADsAAwAzAAMAQgAzAEIAQwBDAAQADgBEAEAAFwBFAEEA
KQAzAEMADgBGAEQAFwBHAEUAKQBIAEYAFwBJAEcAKQAOAEgAFwAOABcAIABKAEkAKQAzAA4AIAAzACAASwAzAEsATAAzAEwATQBO
AEoAKQApADMATQApAE0ATwApAE8AUAApAFAATgCCMAAAOgA4AGr9RQC+/HQAsPx1/2n9TP9D/jD/Nf53/jn+Cf5e/nv9pP4N/dL+
4vxC/6D8y/97/GcAbvzWAHP8nQGX/PUBtfyIAgj99QJ0/TkD+P1QA47+OgM5//cC3f+FAoYAXQFHALkB5f/pAaL/HAI8/y4C9/41
ArD+KAJe/gECFP7AAdb9P/8h/wYBNP8NAS4ANwAbAFj/FQB8/zMBFQFIAR4BQgKd/yQC2P+BA7D+kgOw/gQDnf4sArn9SgLq/HwC
3vyLAaf9XQGA/j8BXP4gADIBlf22AID9PgB//cP/nP2G/8H9Wv/2/Tn/Xv4AAAEAAgAAAAIAAwAAAAMABAAEAAUABgAEAAYABwAE
AAcACAAEAAgACQAEAAkACgAEAAoACwAEAAsADAAMAA0ADgAMAA4ADwAMAA8AEAAMABAAEQAMABEAEgAMABIAEwAMABMAFAAUABUA
FgAUABYAFwAUABcAGAAUABgAGQAUABkAGgAUABoAGwAUABsAHAAUABwAHQAUAB0AHgAUAB4AHwAgACEAIgAgACIAIwAgACMAJAAl
ACYAJwAlACcAKAAoACkAKgAoACoAKwAoACsALAAtAC4ALwAtAC8AMAAtADAAMQAyAAAABAAMABQAHwAMAB8AMwAMADMANAAMADQA
NQAMADUANgAMADYANwAMADcAOAAlACgALAAlACwALQAlAC0AMQAlADEAMgAlADIABAAEAAwAOAAEADgAOQAEADkAIAAEACAAJAAE
ACQAJQCEMAAANgA0AAH9wQBU/IwA0PyB/0b+PAAC/1X+mP9Q/LgAnPz//7z+M/+vAPYA0/9kAAUAXgD9/vMA1P6hAcL+7wHG/noC
5P63Av3+HwNE/2wDo/+HA9z/qANcAKwDowCcAxgBbQOBASED2wG7AiACOgJMAqMBXAIQAU4CdAApAhoBowKEADED6v+wAyn/KgNK
AB0C0P6IARr+8wIJ/YoCff3fAeH9HwGZ/nj/cAG+/9MBxf9JACIBRgFmAZ0BbAHmAWYBJAJSAVYCNAF6Ag0BkQLfADEC6f+WAocA
dQIqAAAAAQACAAAAAgADAAQABQAGAAQABgAHAAQABwAIAAkACgALAAkACwAMAAkADAANAAkADQAOAAkADgAPAAkADwAQAAkAEAAR
ABEAEgATABEAEwAUABEAFAAVABEAFQAWABEAFgAXABEAFwAYABEAGAAZABEAGQAaABoAGwAcABoAHAAdAB0AHgAfAB0AHwAgAB0A
IAAhAB0AIQAiAB0AIgAjACMAJAAlACMAJQAmACMAJgAnACcAAAADACgABAAIACkACQARABoAHQAjABoAIwAnABoAJwADAAMAKAAI
ACoAKQARABoAAwAIABoACAArABoAKwAsABoALAAtABoALQAuABoALgAvABoALwAwABoAMAAxABoAMQAyADMAKgARABEAGgAyABEA
MgA0ABEANAA1ABEANQAzAIYwAABJAEkA4wDD/vwAV/8LARIAAgGsAY7+1f7V/oP+J/8+/oL/CP5P/7n9Ef9w/cf+L/1x/vX8bf9g
/Mn/rvwXAAT9WABg/Y0Aw/0gAcb9gwHW/dwB8f1zAkH+5AKz/g8D9v5IA47/VgPi/1YDjABHA9oADgNnAbMC3gE3AjsCnwF5Au0A
kwLIAKADtP+aA+//egJA/zwCoP7bARP+WQGf/bcA2P1yAv798ALg/AcD3fyWArP8CQGq/Ov/w/y0/vH82P3g/ff9y/2e/sv9CP/z
/aL/LP4eAH7+lwBU/1b/7f7x/1b+NP+AAef+tv3HAZT/Gv/0ATX/6P4EAWr/XQEEAJoB3v/t/joCp/8JAP7/+v91/20BlQGaAYIB
5QFOAVICNwAwAuUASgKRAAAAAQACAAAAAgADAAAABAAFAAAABQAGAAAABgAHAAAABwAIAAAACAAJAAAACQAKAAoACwAMAAoADAAN
AAoADQAOAAoADgAPAAoADwAQABAAEQASABAAEgATABAAEwAUABAAFAAVABAAFQAWABAAFgAXABAAFwAYABAAGAAZABkAGgAbABkA
GwAcABkAHAAdABkAHQAeABkAHgAfAB8AIAAhAB8AIQAiAB8AIgAjAB8AIwAkAB8AJAAlAB8AJQAmACcAKAApACcAKQAqACcAKgAr
ACcAKwAsACcALAAtAC0ALgAvAC0ALwAwAC0AMAAxAC0AMQAyAC0AMgAzAC0AMwA0ADUANgA3ADUANwAEADgAAAAKADgACgAQADkA
JwAtADoANQAEADsAOAAQADsAEAAZACYAOQAtACYALQA0ACYANAA8ACYAPAA9ACYAPQA+AD8AOgAEAD8ABAAAAD8AAAADAEAAOwAZ
AB8AJgA+AB8APgBBAB8AQQBCAB8AQgA/AB8APwADAB8AAwBDAB8AQwBEAB8ARABFAEYAQAAZABkAHwBFABkARQBHABkARwBIABkA
SABGAIgwAAAzADMA2Pz2/eb9A/7u/S3+Bv5R/kT+ev7v/dX96/x2/SL9FP1K/ez8rP2w/Cb+ivz6/nb8lf+E/AoAqvxeAOX8kwAw
/bcAs/23ACv+uAGS/YcC4fwoA9v9rQJB/hcCpP5qAfz+qgBC/5MAAwHlAiEB3QIbAukBBgKRAPsBpgCKA2n/igOA/5QCkf95/7j+
e/9k/nH/1P1K/2X9DP86/ef++/yQ/uf8X/7F/pX+mf+H/hn+ov09AeT9kv/j/WH+hP1y/6X9UP+K/eT+dv0h/3v9AAABAAIAAAAC
AAMAAAADAAQABQABAAAABQAAAAYABQAGAAcABQAHAAgABQAIAAkABQAJAAoABQAKAAsACwAMAA0ACwANAA4ACwAOAA8ACwAPABAA
CwAQABEAEgATABQAEgAUABUAEgAVABYAEgAWABcAEgAXABgAGQAaABsAGQAbABwAGQAcAB0AHQAeAB8AHQAfACAAHQAgACEAIQAi
ACMAIQAjACQAIQAkACUAIQAlACYAIQAmACcAIQAnACgAIQAoAAAAIQAAAAQAIQAEACkAIQApACoAKwAFAAsALAASABgAGQAdACEA
GQAhACoAGQAqAC0ALgArAAsAEQAsABgAEQAYABkAEQAZAC0AEQAtAC8AEQAvADAAMQAuAAsACwARADAACwAwADIACwAyADEAiTAA
ADgANABB/vf/kP7iAXf9CAJN/T4ADv2c/gD+X/4t/q7+cP4A/+v+YP99/6T/6P/B/1oAz//sAMn/of6F/Qr+lv1a/oP8Kf94/OD/
e/yCAIz8DwGp/IgB0vzuAQX9QQJC/YMCh/21AtT92AIn/usCgP7yAt3+4AJZ/60Cy/+HAv7/IwJWAKIBlwAFAboArAC+AAkAswBr
/44A0/5QAFgBof+QAXf/twFC/84B5P6q/4D9xwGj/rIBaP6QATP+YAED/iMB2v3YALj9HACL/S4AJwOE/ogDQf6MAicAIgKNAeQB
zAHkAgAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAABQAGAAAABgAHAAAABwAIAAAACAAJAAAACQAKAAAACgALAAAACwAMAA0ADgAP
AA0ADwAQAA0AEAARAA0AEQASAA0AEgATAA0AEwAUAA0AFAAVAA0AFQAWABYAFwAYABYAGAAZABYAGQAaABYAGgAbABYAGwAcABYA
HAAdABYAHQAeABYAHgAfABYAHwAgACAAIQAiACAAIgAjACAAIwAkACAAJAAlACAAJQAAACAAAAAMACAADAAmACAAJgAnACAAJwAo
ACAAKAApACoADQAWABYAIAApABYAKQArABYAKwAsABYALAAtABYALQAuABYALgAvABYALwAwABYAMAAxABYAMQAqADIAMwA0ADIA
NAA1ADIANQA2ADIANgA3AIowAAA3ADUApv60Atf+iQO3/ZYDbv2AAHD9kv+H/br+if7L/n3+bf+F/vH/lP46AMf+zQAT/1YBOP+K
/Vv+Xv36/mr8AACs/HUA2vzgABH9QQFR/ZcBmv3hAe/9HwJO/lECt/51Ai3/iwKv/5ICPQCAAhUBagJ1ASgCGwLLAZwCWAH1AhcB
EQPTACMDUQAlA7L/9QJU/7wCAv91AoP+1AFA/5MBqP/0AeH/FgIcACsC+P/L/YQALwLQABICDwHYAUABggFhARIBlwAo/nUBOwBu
AcP/WgFZ/zoB/P4OAav+2ABl/gAAAQACAAAAAgADAAAAAwAEAAAABAAFAAUABgAHAAUABwAIAAUACAAJAAUACQAKAAUACgALAAwA
DQAOAAwADgAPAAwADwAQAAwAEAARAAwAEQASAAwAEgATAAwAEwAUAAwAFAAVABUAFgAXABUAFwAYABUAGAAZABUAGQAaABUAGgAb
ABUAGwAcABUAHAAdABUAHQAeABUAHgAfAB8AIAAhAB8AIQAiAB8AIgAjAB8AIwAkAB8AJAAlACUAAAAFACUABQALACUACwAmACUA
JgAnACUAJwAoACUAKAApACoADAAVAB8AJQApAB8AKQArAB8AKwAsAB8ALAAtAB8ALQAuAB8ALgAvADAAKgAVABUAHwAvABUALwAx
ABUAMQAyABUAMgAzABUAMwA0ABUANAA1ABUANQA2ABUANgAwAIswAABMAEwAS/4W/kH/8v1D/x7+Yv9L/oz/Yf5O/9D9TP65/Vn+
if2M/jX92v7x/EH/vvy9/578SACT/DEBqPyVAcH8PgIO/b0Cef3sArj9KwNG/jsDlP47AzD/KgN3/+0C9//AAi8AUAKNAMUBzwAk
AfIAzAD3AAUA4ACWASICagKyAuEBbQNCAVYDdQBMA5n+QwPa/U0D4/08Ao/+TQKLAGICxfxC/4T9ff5l/l3/2v6y/1f/8f9/Acz9
ZgEs/jgBgv7OAOn+bwAX/zkAJv+J/zD/+/4E/7D+z/54/oz+wv9q/vf/Yv4mAE7+aP+z/U0ALP54AOb9jQCJ/aT/k/3g/xkAeAAn
AO8AHABYAf//sAHP//T/hP3zAZD/HgJD/ykCGP8sAsr+GgJ0/vEBK/60Ae79hACI/QAAAQACAAAAAgADAAAAAwAEAAUAAQAAAAUA
AAAGAAUABgAHAAUABwAIAAUACAAJAAUACQAKAAUACgALAAUACwAMAAwADQAOAAwADgAPAAwADwAQAAwAEAARAAwAEQASAAwAEgAT
AAwAEwAUABQAFQAWABQAFgAXABQAFwAYABQAGAAZABQAGQAaABQAGgAbABQAGwAcAB0AHgAfAB0AHwAgAB0AIAAhAB0AIQAiAB0A
IgAjACMAJAAlACMAJQAmACYAJwAoACYAKAApACYAKQAqACYAKgArACwALQAuACwALgAvACwALwAwACwAMAAxACwAMQAyACwAMgAz
ADMANAA1ADMANQAAADMAAAAEADMABAA2ADMANgA3ADMANwA4ADkABQAMAB0AIwAmACwAMwA4ACwAOAA6ACwAOgA7ACwAOwA8AD0A
OQAMABwAHQAmABwAJgArABwAKwA+ABwAPgA/ABwAPwBAABwAQABBABwAQQBCAEMAPQAMABQAHABCABQAQgBEABQARABFABQARQBG
ABQARgBHABQARwBIABQASABJABQASQBKAEsAQwAMAAwAFABKAAwASgAsAAwALAA8AAwAPABLAIwwAAA8ADoAFP0PAl78DQJ5/AAB
9/0zATb9nf8r/EX+0fxg/dr94P7L/Xf87f53/NT+Bv7W/uX/iQFfAE8Bpv5DAe/9TAGS/XYBI/2kAe383gHJ/CQCtvx0ArX8wgK/
/CsD4PyGAxH91QNP/bMDd/5TAyX+4ALq/YoC4/1uAvP9VwIZ/lcCsv6NAnQAmAImAYQCoQFIAgQCCAIzArUBUgJOAV0C5QBQAnoA
KwIOAPYBdP+QAev+IgHv/lABWv/yAQz/VgI7/38DCP6JAxD+zAII/ioC7f2eAJD/nAAiAA0BrQBUAY4B4AAAAWMBhQELATwBWQFp
ATwBAAABAAIAAAACAAMABAAFAAYABAAGAAcABwAIAAkABwAJAAoABwAKAAsADAANAA4ADAAOAA8ADAAPABAADAAQABEADAARABIA
DAASABMADAATABQADAAUABUAFQAWABcAFQAXABgAFQAYABkAFQAZABoAFQAaABsAFQAbABwAFQAcAB0AFQAdAB4AHwAgACEAHwAh
ACIAHwAiACMAHwAjACQAHwAkACUAHwAlACYAJgAnACgAJgAoACkAJgApACoAJgAqACsALAAtAC4ALgAvADAALgAwADEALgAxADIA
MgAAAAMAMwAEAAcAMwAHAAsAMwALADQAMwA0ADUAMwA1ADYADAAVAB4ADAAeAB8ALAAuADIALAAyAAMALAADADMANwAMAB8ANwAf
ACYAKwAsADMAKwAzADYAKwA2ADgAOQA3ACYAJgArADgAJgA4ADoAJgA6ADsAJgA7ADkAjTAAADcANQCF/j8D2/1IA+D9NAKO/kcC
igBgAi7/KAHG/Dj/if1o/nD+P//r/pj/bv/e//z/DABHABkA0QAaADkBBwC1Acr/kP+g/YH+tv3L/qX8hP+b/C0AnvzFAK38TAHH
/MIB7PwoAhv9fgJV/cQCmP36AuT9IAM4/jcDlf46A0H/KwOF//ACAACTAmcAWAKSAM4B0wArAfUA0QD5AGIA8QAKAN4ABAJlAngC
rALrAWUDYAFPA7oASAN0AKv91QC8/e8BkP8TAkr/dAH0/R8C+/4YArn+AwJ+/uABSf6wARv+AAABAAIAAAACAAMAAAADAAQABQAG
AAcABQAHAAgABQAIAAkABQAJAAoABQAKAAsABQALAAwABQAMAA0ABQANAA4ABQAOAA8AEAARABIAEAASABMAEAATABQAEAAUABUA
EAAVABYAEAAWABcAEAAXABgAEAAYABkAEAAZABoAGgAbABwAGgAcAB0AGgAdAB4AGgAeAB8AGgAfACAAGgAgACEAGgAhACIAGgAi
ACMAIwAkACUAIwAlACYAIwAmACcAKAApACoAKAAqACsAKAArACwAKAAsAAAAKAAAAAQAKAAEAAUALQAQABoAJwAoAAUAJwAFAA8A
LgAtABoAIwAnAA8AIwAPAC8AIwAvADAAMQAuABoAGgAjADAAGgAwADIAGgAyADMAGgAzADQAGgA0ADUAGgA1ADYAGgA2ADEAjzAA
ADsAOQAz/Q8CfPwNApf8AAEW/jMBVP2d/0r8Rf7w/GD9+P3g/ur9d/wL/3f88/4G/vT+6/8kAeT9JQCn/aMAqfySAen8+QET/agC
ev3wArf9LAP8/V4DRv6EA5j+sQNQ/7YDtv+xAwkAiAOeAGcD4AANA1EBmAKmAVUCxAHCAekBQwHsAa4A2AESAKoBdP9cAQn/FQEN
/1ABef/yASv/VAJZ/38DJv6JAy/+zAIm/ioCC/6eAHz/WQAMAK4ApQDkABAB9gCwAST+7AFM/kwCrf6pAewA/QHKAEACmABzAlcA
bwLn/pICDQCdAr3/mAJu/wAAAQACAAAAAgADAAQABQAGAAQABgAHAAcACAAJAAcACQAKAAcACgALAAwADQAOAAwADgAPAAwADwAQ
AAwAEAARAAwAEQASAAwAEgATAAwAEwAUAAwAFAAVABUAFgAXABUAFwAYABUAGAAZABUAGQAaABUAGgAbABUAGwAcABUAHAAdABUA
HQAeAB4AHwAgAB4AIAAhAB4AIQAiAB4AIgAjACQAJQAmACYAJwAoACYAKAApACYAKQAqACoAAAADACsABAAHACsABwALACsACwAs
ACsALAAtACsALQAuACsALgAvADAADAAVACQAJgAqACQAKgADACQAAwArADEAMAAVACMAJAArACMAKwAvADIAMQAVAB4AIwAvAB4A
LwAzAB4AMwA0AB4ANAA1AB4ANQA2ADcAMgAVABUAHgA2ABUANgA4ABUAOAA5ABUAOQA6ABUAOgA3AJIwAABAAD4AbwIOAGkDZgAA
A1oB+wBwALoAygCOAOkAPwAIAan/DwE9//4A9v7oAG7/vgHOANABGwLzAR0C5gL5AMACzf+qAv//fAPq/pMD3P4dA8D+oQLD/aUC
6fy6Aun8xQFl/rgBFP4qAa79nAAv/QoAl/x0/3j9zP47/rP/FAD9/2P/lv/G/hr/df65/j7+Sv4r/sz9Pv5U/Xb++fye/tX8BP+f
/IP/fvxoAG38pwF4/LoCkfzDAqD9LwFt/W4AZf3o/2z9if+D/V//n/1G/8X9QP8S/k3/Q/4tAAv/JQAN/iEBDf4YAX//gP7r/9H+
GQAq/zgAkf9EAOH/LgB7/4j+xv/K/gAAAQACAAAAAgADAAMABAAFAAMABQAGAAMABgAHAAMABwAIAAMACAAJAAoACwAMAAoADAAN
AAoADQAOAAoADgAPAAoADwAQAAoAEAARAAoAEQASAAoAEgATAAoAEwAUAAoAFAAVAAoAFQAWAAoAFgAXAAoAFwAYAAoAGAAZAAoA
GQAaAAoAGgAbAAoAGwAcAAoAHAAdAB4AHwAgAB4AIAAhAB4AIQAiAB4AIgAjAB4AIwAkAB4AJAAlAB4AJQAmACYAJwAoACYAKAAp
ACYAKQAqACYAKgArACYAKwAsACYALAAtACYALQAuACYALgAvACYALwAwACYAMAAxACYAMQAyACYAMgAzACYAMwA0ADUANgA3ADUA
NwA4ADgAAAADADgAAwAJAAkACgAdAAkAHQA5AAkAOQA6AAkAOgA7AAkAOwA8AAkAPAA9AB4AJgA0AB4ANAA+AB4APgA/AB4APwA1
AB4ANQA4ADgACQA9ADgAPQAeAJMwAAAuACwA+/8hApIACANo/4ADbv2G/6r81v1I/OX8cP2A/OT96P05/qf+gv4U/7v+Tv/b/xz/
5v/I/fX/YP0oAPz8hgCw/NwAkvxGAYf8lAGM/CACsvyZAvv8zwIr/S0Dov16AzT+uAPd/tYClv+HAqL+MwIS/u8Bz/3tAAT+3gCg
/8wA6/+YAEAARwB1AN3/iABk/3gA7P5IAPn+eP88/4//cv+R/6D/hP/Q/07/yAG5/Z8Bq/1RAan9DAHK/QAAAQACAAAAAgADAAAA
AwAEAAAABAAFAAUABgAHAAUABwAIAAUACAAJAAUACQAKAAsADAANAAsADQAOAAsADgAPAAsADwAQAAsAEAARAAsAEQASABIAEwAU
ABIAFAAVABIAFQAWABIAFgAXABIAFwAYABgAGQAaABgAGgAbABgAGwAcAB0AHgAfAB0AHwAgAB0AIAAhAB0AIQAiAB0AIgAjACQA
AAAFACQABQAKACQACgAlACQAJQAmACQAJgAnACQAJwAoACkACwASABIAGAAcABIAHAAqABIAKgArABIAKwAsABIALAAtABIALQAd
ABIAHQAjACMAJAAoACMAKAApACMAKQASAABOAAAEAAIAzAOKADT8igA0/Hb/zAN2/wAAAQACAAAAAgADAIxOAAAIAAQAqgMO/aoD
Lv5W/C7+VvwO/fsC3QH7AvICB/3yAgf93QEAAAEAAgAAAAIAAwAEAAUABgAEAAYABwAJTgAADAAGAJQDyvyUA8r9bPzK/Wz8yvxz
/ZL/fAKS/3wCkgBz/ZIA4vw0AiQDNAIkAzYD4vw2AwAAAQACAAAAAgADAAQABQAGAAQABgAHAAgACQAKAAgACgALAEFTAAAMAAoA
gwDaA3D/2gNw/+YAQ/zmAEP84P9w/+D/cP8m/IMAJvyDAOD/vQPg/70D5gCDAOYAAAABAAIAAgADAAQAAgAEAAUABQAGAAcABQAH
AAgACAAJAAoACAAKAAsACwAAAAIACwACAAUACwAFAAgAJ1kAACkAJwB/ANYDbP/WA2f/lQJX/6EBVvyhAVb8nAAt/5wAofw3/S78
/vya/Jn86/wq/Ln9nvxl/iP9sP5r/S//A/6U/6b+AQCp/4wAif46AZL9xAEG/RECx/y6Aln8FwMq/GsDp/zSAxj9cgND/cMCrv11
Au396AF8/rwAnACjA5wAowOhAWYAoQF4AJQC1v6R/3z+5/5D/pb+Zv23/akBzP47AXn/uf3+/QAAAQACAAAAAgADAAMABAAFAAMA
BQAGAAcACAAJAAcACQAKAAcACgALAAcACwAMAAcADAANAAcADQAOAAcADgAPABAAEQASABAAEgATABAAEwAUABAAFAAVABAAFQAW
ABAAFgAXABcAGAAZABcAGQAaABcAGgAbABcAGwAcAB0AHgAfAB0AHwAgACAAIQAAACAAAAADACAAAwAGACAABgAiACAAIgAjACAA
IwAkACUABwAPACUADwAQABAAFwAcABAAHAAmABAAJgAnABAAJwAdABAAHQAgABAAIAAkABAAJAAoABAAKAAlALpOAAAmACQAawC4
A0n/uAM4/3sCDP9QAeL+rACn/gQAV/5c/8/8j/0O/BH9iPyv/OL8SPyv/dv8Wf6A/aP+1/0g/47+hP9M/+//bAA1AKb/kgDg/gkB
IP5QAcX99QEa/VQCzvwvA0j8ggO3/PIDHv08A4T9oQL7/R0Cgv5lADYDb/0e/q8BEv9WAan/DgFCAKsAbQGNAPcBbADfAvD9uf4A
AAEAAgAAAAIAAwAAAAMABAAAAAQABQAAAAUABgAHAAgACQAHAAkACgAHAAoACwAHAAsADAAHAAwADQAHAA0ADgAHAA4ADwAQABEA
EgAQABIAEwAQABMAFAAQABQAFQAQABUAFgAQABYAFwAQABcAGAAYABkAGgAYABoAGwAYABsAHAAdAAAABgAeAAcADwAeAA8AEAAQ
ABgAHAAQABwAHwAQAB8AIAAQACAAIQAQACEAIgAQACIAIwAQACMAJAAQACQAHQAQAB0ABgAQAAYAJQAQACUAHgBxXAAAEAAOAFwD
8AFWAvABVgLe/XkA3v15ALEDcP+xA3D/3v2o/d79qP3rAaT86wGk/E/8qP1P/Kj93PxWAtz8VgJV/FwDVfwAAAEAAgADAAQABQAD
AAUABgAHAAgACQAHAAkACgAKAAsADAANAA4ADwANAA8AAAANAAAAAgANAAIAAwANAAMABgANAAYABwAHAAoADAAHAAwADQDdXQAA
GAASAIH+cACC/q0DgP2tA3/9fwBk/Sb/Pv2A/gP94f2r/Ez9c/wG/eX8sfxL/U/8jP2h/PL9Uf04/g7+Yv7V/nn+of+FAmj8jQNo
/I0DsQOFArEDAgAu/QQBLv0EAVIDAgBSAwAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAABQAGAAcACAAJAAcACQAKAAcACgALAAcA
CwAMAAcADAANAAcADQAOAAcADgAPAA8AAAAGAA8ABgAHABAAEQASABAAEgATABQAFQAWABQAFgAXAChnAAAgAB4AiADaA3v/2gN7
//EBZ/zxAWf89wAO//cA6/xd/gf8xP1r/F39xPzu/Ij9ff0//iz+5v72/nv/1f97/yb8iAAm/IgA4P8dAQL/xQE4/nsCh/08A/b8
lANq/foD0P0XA2j+QgIp/4YBCADsAPcAnwP3AJ8D8QGIAPEBeP4DAL/9If8AAAEAAgACAAMABAACAAQABQAGAAcACAAGAAgACQAG
AAkACgAGAAoACwAGAAsADAAGAAwADQANAA4ADwANAA8AEAAQABEAEgAQABIAEwAQABMAFAAQABQAFQAQABUAFgAQABYAFwAQABcA
GAAQABgAGQAQABkAGgAaABsAHAAaABwAHQAdAAAAAgAdAAIABQAdAAUAHgAdAB4AHwAfAAYADQANABAAGgANABoAHQANAB0AHwBr
cAAANQAvAH8A5QB7AMsDav/LA2b/5QBC/y4AIf/M/7v+Bv90/qT+IP5F/sT8Tf0u/Av9kPyi/OH8NfzD/a38Jf7y/Mr+iP0O/9X9
e/9v/sb//v7w/3n/QgC6/qMAI/7iANX9egE6/ToCrPwhAzX8cgOx/NIDIP03A2H9rwKr/TgC/f3RAVT+pAAvALz97P1J/Zj9eQGw
/vUAb/8l/g4BVf4OAlb9RwI4/ZoBB/38AL78cwBa/AMAP/10/5D9yP/q/V8ArQJ5AHcD4AFgAkkC4gEZAUkBAQAhAqD/AAABAAIA
AAACAAMAAAADAAQAAAAEAAUAAAAFAAYAAAAGAAcAAAAHAAgACQAKAAsACQALAAwACQAMAA0ACQANAA4ACQAOAA8ACQAPABAACQAQ
ABEACQARABIAEwAUABUAEwAVABYAEwAWABcAEwAXABgAEwAYABkAEwAZABoAGgAbABwAGgAcAB0AGgAdAB4AGgAeAB8AIAAAAAgA
IAAIACEAIgAJABIAIgASABMAEwAaAB8AEwAfACMAEwAjACQAEwAkACAAEwAgACEAEwAhACIAJQAmACcAJQAnACgAJQAoACkAJQAp
ACoAJQAqACsAJQArACwAJQAsAC0AJQAtAC4ALwAwADEALwAxADIALwAyADMALwAzADQANGwAADIALgB5/tgBU/zYAVP82QAd/tkA
xv3V/7z8NP4Q/KL9gPxH/eL82/ws/Rb9tf2m/TD+Vv6a/iX/9P4QADn/FgFU/6MBqP7iAU/98f6jAtoAuQPsAcwCkgIIAqQBJAG+
AI8AZAKPANoDgv/aA4H/Xf1T/zr9Dv49/Uv+s/xx/ib8Rf8t/Mj/QfwqAGj8aACo/IMA7PyOAEn9jwDZ/w0B5P6lAQz+WQJU/S0D
v/yHAz398AOo/TkDFP6XApr+CQI5/48B7P/RAIwBcP9B/QAAAQACAAAAAgADAAAAAwAEAAUABgAHAAUABwAIAAUACAAJAAUACQAK
AAUACgALAAUACwAMAAUADAANAAUADQAOAA4ADwAQAA4AEAAAAA4AAAAEAA4ABAARAA4AEQAFABIAEwAUABIAFAAVABIAFQAWABcA
GAAZABcAGQAaABsAHAAdABsAHQAeABsAHgAfABsAHwAgABsAIAAhABsAIQAiABsAIgAjABsAIwAkACUAJgAnACUAJwAoACUAKAAp
ACUAKQAqACoAKwAsACoALAAtACoALQAuAC8AEgAWADAAFwAaADEAGwAkACUAKgAuACUALgAvACUALwAWACUAFgAwACUAMAAaABoA
MQAkABoAJAAlAOVlAAAQABIAI/1y/CX+zQAl/pACJf76/SX+1f8l/nL8Jf78/M4B/PzOAXb83QJ2/N0CjgMj/Y4DzgGQAs4B1f/O
Ac0AzgH6/QAAAQACAAAAAwAEAAAABQAGAAcACAAJAAcACQAKAAsAAAACAAsAAgAMAAEAAAAEAAEABAANAAMAAAAGAAMABgAHAAoA
CwAMAAoADAAOAA4AAQANAA8AAwAHAA8ABwAKAAoADgANAAoADQAPAAhnAAAkACYA//2iAAT/swEE/7MCUAKzAfb99v/e/Ub/9f7D
/wT/wwBQAsP/r/2X/u38VP2j/A79DP25/Gb9V/zq/d78Tv54/Zj+H/7L/s3+DwJg/ZsAZv3ZAOT8BAFe/PIBYvyCAnT87gKZ/CQD
xPxIAwH9XAN0/QD+qQNQArMCYf3v/UMCbv1dA6kDUALDAFACkv1QAs3+AAABAAIAAwABAAAABAAFAAYABAAGAAcACAAGAAUACAAF
AAkACgALAAwACgAMAA0ACgANAA4ACgAOAA8ACgAPABAACgAQABEAEgATABQAEgAUABUAEgAVABYAEgAWABcAEgAXABgAEgAYABkA
EgAZABoAEgAaABsAHAAAAAIAHAACAB0AAAAEAAcAHgAKABEAHwASABsAIAAcAB0AIAAdAAMAAwAAAAcAAwAHACEACQAeABEAIgAf
ABsAIgAbACAAIAADACEAIAAhAAgACAAJABEACAARACMAIwAiACAAIwAgAAgA83cAABsAGwD+/W38/P7f/fz+2//8/m38/P7u/EwC
7vxMAnb8WQN2/FkDzQAC/80Ad/+xAdj/mwLQA5sC0AOTA5D8kwOQ/JsCtv6bAnr8Uf8w/Br/4vxX/nb90f7+/V3/Sv6fAbj9qwAE
/c//TALf/UwC2/8AAAEAAgAAAAMABAAFAAYABwAFAAcACAAJAAoACwALAAwADQALAA0ADgAOAA8AEAARABIAEwARABMAFAARABQA
FQAVAAAAAgABAAAABAABAAQABQALAA4AEAALABAAFgALABYAFwALABcAGAAYABEAFQAYABUAAgAZAAEABQAZAAUACAAJAAsAGAAJ
ABgAAgAJAAIAGgAaABkACAAaAAgACQAwdQAAGAAaAG//yABvAMgAbwCWApD8d/yM/ff9jP3M/2//zP9v//f9bwD3/W8AzP+M/Xf8
jP35/GkC+fxpAnf8cAN3/HADiQOQ/IkDjP3IAIz9lgJv/5YCaQLM/2kClgJpAsgAaQL3/QAAAQACAAMABAAFAAYABwAIAAYACAAJ
AAMACgALAAwADQAOAAwADgAPABAAAwARABAAEQASABAAEgATABMAAAACABEAAwAFABEABQAGABEABgAJABEACQAUAAQAAwALAAQA
CwAMAA8AEAATAA8AEwACAA8AAgAVAA8AFQAWABYAEQAUABcABAAMABcADAAPAA8AFgAUAA8AFAAXAJtSAAAqACgAPgDeAzH/3gMx
/ywCrPwsAqz8KQEn/ykB5vw6/Wv88PzV/I/8Mf0i/Lv9efw1/tf8nv46/fj+o/1E/w/+uP/x/gIA1/8aAEkANgApAbQBP/1eAEj9
mgDH/LQAQ/zCAUP8awJh/K8Cifz0Atz8LAN8/WQDDf+VAywCPgAsAgv/bQDW/qz/gP7t/lL9if3iAU79sP3d/QcCdP1G/o/+MgLs
/VYCxf6EAikBAAABAAIAAgADAAQAAgAEAAUABgAHAAgABgAIAAkABgAJAAoABgAKAAsABgALAAwABgAMAA0ABgANAA4ABgAOAA8A
DwAQABEADwARABIAEwAUABUAEwAVABYAEwAWABcAEwAXABgAEwAYABkAEwAZABoAEwAaABsAGwAcAB0AHgAAAAIAHgACAAUAHgAF
AB8AHgAfACAAHgAgACEAIgAGAA8AIwATABsAJAAiAA8AJQAjABsAJgAkAA8AJgAPABIAJwAlABsAJwAbAB0AIQAmABIAKAAnAB0A
HgAhABIAHgASACkAKQAoAB0AKQAdAB4Ac1kAACcAJwAP/ab+lv54/zz/AgFiAMX+D/5L/jP+mf5N/UT9VPwh/aH8qPzY/CX8BP5c
/Af/pvzl/wX9oQB9/eIBy/zcAiH8mwMM/aECq/1qAU3+xQHa/hECe/9QAjIAhAICAb8DAgG/AwICov8CAkQArQMx/98Dgf4CAkH8
AgJB/AIBGv4CAYX/CP4n/nX9YgECAeT+tf00AVUA+gC8/7QAN/8AAAEAAgADAAEAAAAAAAQABQAGAAcACAAGAAgACQAGAAkACgAG
AAoACwAGAAsADAAGAAwADQAOAA8AEAAOABAAEQAOABEAEgASABMAFAASABQAFQASABUAFgAWABcAGAAWABgAGQAZABoAGwAZABsA
HAAcAB0AHgAcAB4AHwAfAAAAAgADAAAABQADAAUAIAAhAAYADQANAA4AEgANABIAFgAWABkAHAAcAB8AAgAcAAIAIgAjACEADQAW
ABwAIgAWACIAJAAWACQAJQAWACUAJgAWACYAAwAgACMADQANABYAAwANAAMAIAAPXAAAIgAcAOQCEgFlAv4BbQGiAegBrQBWAq3/
qwK3/t8C4P30A03+twMn/1kDGQAX/msAbf63AU/95wEO/b4AwPzY/1z8Bf8M/I7+BP0K/lf9i/7B/W//dADV/IgAb/2IAMoDdf/K
A3T/XP1n/0P9Qf82/eL9Ov0e/rn8R/42/Cj/OvzR/1P8BgBk/EIAivwAAAEAAgAAAAIAAwAAAAMABAAAAAQABQAAAAUABgAAAAYA
BwAAAAcACAAAAAgACQAKAAsADAAKAAwADQAKAA0ADgAKAA4ADwAKAA8AEAAKABAAEQAKABEAEgAKABIAEwAUABUAFgAUABYAFwAU
ABcAGAAUABgAGQAUABkAGgAUABoAGwAUABsAHAAUABwAHQAUAB0AHgAUAB4AHwAUAB8AIAAUACAAIQApWQAALgAsAKEDlwNU/JcD
VPyUAmH/lAJh/xIBlfwSAZX8EAA+/xAAC/2j/Rn8TP1x/N/8t/xp/C39kvz8/e38Vf4g/e7+jv0u/8n9mf9F/gkAC/+VACT+BgGi
/UYBaP3VAQH9JQLV/NYCivw4A2v8iAPs/OcDYf1+A339wQLF/W4C8f3aAVr+qwAQAGgDEABoAxIBbgASAW4AlAKhA5QCEP+H/3D9
1v2ZAZb+KgEe//oAav/H/gD/XP6B/hj+Rf4AAAEAAgAAAAIAAwAEAAUABgAEAAYABwAIAAkACgAIAAoACwAIAAsADAAIAAwADQAI
AA0ADgAIAA4ADwAIAA8AEAAIABAAEQAIABEAEgASABMAFAASABQAFQASABUAFgASABYAFwASABcAGAASABgAGQASABkAGgAaABsA
HAAaABwAHQAaAB0AHgAaAB4AHwAgACEAIgAgACIAIwAkACUAAAAkAAAAAwAkAAMABAAkAAQABwAkAAcAJgAnAAgAEgASABoAHwAS
AB8AKAASACgAKQASACkAKgASACoAIAASACAAIwASACMAJAASACQAJgASACYAKwASACsALAASACwALQASAC0AJwAtTgAAGAAYAHP/
r/9+AK//fgB1AZ38RP6Z/UT+mf23/nP/t/5z/yb8fgAm/H4At/5bArf+WwJO/mMDTv5jA20CfgBtAn4A2gNz/9oDc/9tAp38bQKZ
/a//mf11AXP/dQFbAnUBWwKv/wAAAQACAAMABAAFAAYABwAIAAYACAAJAAoACwAMAAoADAANAA4ADwAQAA4AEAARABIAAwATABIA
EwAUABIAFAAVABUAAAACABMAAwAFABMABQAGABMABgAJABMACQAKABEAEgAVABEAFQACABEAAgAWABcAEwAKABcACgANAA4AEQAW
ABYAFwANABYADQAOAFBbAAAhAB8ALgKVAxP9lQMT/Z0CJwGdAv//zQF9/80Bff9/ADf8fwA3/IH/ff+B/0L/W/3d/WH9HP7g/Ej+
Xfwh/2D8rP9x/BcAk/xcAM38eQAN/YUAZP2FAIH/yQOB/8kDfwCFAH8AhQAGAToBeAHsAfsBlAKGAigDEgNoAqMDmAAwAn3/i/10
/2n9AAABAAIAAAACAAMABAAFAAYABgAHAAgABgAIAAkACgALAAwACgAMAA0ACgANAA4ACgAOAA8ACgAPABAACgAQABEACgARABIA
CgASABMAFAAVABYAFAAWABcAGAAZABoAGAAaABsAGAAbABwAGAAcAB0AGAAdAAAAGAAAAAMAGAADAB4AGAAeAAQAGAAEAAYAGAAG
AAkAGAAJAB8AGAAfACAAIAAKABMAIAATABQAIAAUABcAIAAXABgA41MAAAwADADC/KH8yf1P/sn9XwLJ/aH8yf1N/SoCTf0qAqX8
PgOl/D4DXwPC/F8DKgJfAioCT/4AAAEAAgAAAAMABAAFAAYABwAFAAcACAAJAAAAAgAJAAIACgABAAAABAABAAQABQAIAAkACgAI
AAoACwALAAEABQALAAUACADudgAAFAAYABP9avwS/rEBEv6gAhL+yf8S/sEAEv7k/RL+2v4S/mr8Ev7v/OAB7/zgAWr87QJq/O0C
lgMT/ZYD4AGgAuABwQDgAdr+4AGxAeAByf/gAeT9AAABAAIAAAADAAQAAAAFAAYAAAAHAAgACQAKAAsACQALAAwADQAAAAIADQAC
AA4AAQAAAAQAAQAEAA8AAwAAAAYAAwAGABAABQAAAAgABQAIAAkADAANAA4ADAAOABEAEQABAA8AEgADABAAEwAFAAkAEwAJAAwA
DAARAA8ADAAPABIADAASABAADAAQABMAS2IAACYAJAB9/53/O/yd/zv8pv59/6b+PP8Z/b39H/36/aT8JP4l/F//LvzC/z/8EQBa
/FgAk/x8AO78gwCm/sUDpv7FA53/gwCd/4MAlQBHA5UARwOHAYMAhwGDAJgC1QHIAgYDCQNPAtsDJAGdA7//bAM8/kkDt/wzA938
xwL2/FQCff98An3/hwHM/IcBzPyVAH3/lQBu/yf9ff9T/QAAAQACAAAAAgADAAQABQAGAAQABgAHAAQABwAIAAQACAAJAAQACQAK
AAQACgALAAQACwAMAA0ADgAPAA0ADwAQABEAEgATABEAEwAUABUAFgAXABUAFwAYABUAGAAZABUAGQAaABUAGgAbABUAGwAcABUA
HAAdABUAHQAeABUAHgAfABUAHwAgACAAIQAiACAAIgAjACQABAAMACQADAANACQADQAQABQAFQAgABQAIAAjABQAIwAAABQAAAAD
ABQAAwAlACUAJAAQACUAEAARACUAEQAUAOiWAAAwACwAcQLc/xIBtQCDACYA3gE9/7gDpAK4A5wDSPycA0j8pAJ7/6QCovzfAaL8
ZPyU/WT8lP2V/t/+jP15/yr+JP4h/5T9mf57/9j/L/6yAJ79JgDo/jv/e//S/3v/ffxyAH38cgCZ/ssBl/1iAjj++wAq/3IAqP5D
AkX9QAFH/XEB2vySAWr8nwJ4/P4CkvwxA7P8WgPz/GoDUP1yAKQCe//fAZT99AB7//QAcgD0AGQCTP1yAN8BcAJb/WsD3wFzAvQA
AAABAAIAAAACAAMABAAFAAYABgAHAAgACQAKAAsACQALAAwADAANAA4ADAAOAA8ADAAPABAAEQASABMAEQATABQAEQAUABUAFQAW
ABcAFQAXABgAGAAZABoAGAAaABsAGAAbABwAHQAeAB8AHQAfACAAHQAgACEAHQAhACIAHQAiACMAHQAjACQAHQAkACUAJgAEAAYA
JgAGAAgAJgAIACcACQAMABAACQAQACgACQAoACkAEQAVABgAEQAYABwAEQAcACoAKwAdACUALAAmACcAJwAJACkAKQARACoALQAr
ACUALQAlAC4ALAAnACkALAApACoALAAqAC8ALwAtAC4ALwAuACwA7mgAAFUATwCN/ov/jf5sAKL9bACi/Yv/PfyL/z38sf5I/bH+
Z/ys/Q/8bP1V/OP8evyA/M78v/wb/Qz9ov3G/aL9JPyN/iT8jf6o/RL/Iv2l/9v9jf6S/o3+sf6g/7H+oP+L/7r8+f0dAov/HQJs
AC0BbAAtAYv/4P+L/+D/sf6yALH+p/9z/Tr/Kv2O/9T81f90/DcAwPySABv95ACD/S0B9v0tAST8HQIk/B0C+P2mAiH9PwN4/JID
5PzxA0L9kAOK/TID4v2MArH+ugOx/roDi/9lADr+DADP/WwAAgNsANwDcP/cA3D/AgOx/AIDsfwlAof+JQLt/CIBUPzqAKT8jQDs
/CcAoP14AEr+3QDm/lYBcP/eAXD/JwBsACcAbADkAf0AWgGgAeEAUQJ8AAoDLQBjA60ArAP9AAgDMQFqAnYB1wHIAVMBJQJPAyUC
TwMCAwz+wgGC/WsBAAABAAIAAAACAAMAAwAEAAUAAwAFAAYABwAIAAkABwAJAAoABwAKAAsABwALAAwABwAMAA0ADQAOAA8ADQAP
ABAAEAARABIAEAASABMAFAAVABYAFAAWAAAAFAAAAAMAFAADAAYAFAAGABcAFAAXAAcAFAAHAA0ADQAQABMADQATABQAGAAZABoA
GAAaABsAGwAcAB0AGwAdAB4AHwAgACEAHwAhACIAHwAiACMAHwAjACQAHwAkACUAHwAlACYAJgAnACgAJgAoACkAKQAqACsAKQAr
ACwAKQAsAC0AKQAtAC4AKQAuAC8AKQAvADAAMAAxADIAMAAyABgAMAAYABsAMAAbAB4AMAAeADMAMAAzADQAMAA0AB8AMAAfACYA
MAAmACkANQA2ADcANQA3ADgAOAA5ADoAOAA6ADsAPAA9AD4APAA+AD8APAA/AEAAPABAAEEAPABBAEIAPABCAEMAQwBEAEUAQwBF
AEYARgBHAEgARgBIAEkARgBJAEoARgBKAEsARgBLAEwARgBMAE0ARgBNAE4ARgBOAE8ARgBPAFAAUABRAFIAUABSADUAUAA1ADgA
UAA4ADsAUAA7AFMAVAA8AEMAQwBGAFAAQwBQAFMAQwBTAFQAl2cAADcAMwCN/iQCjf7ZA5j92QOY/SQCSvwkAkr8NwF0/TcBe/wN
/w/8fv5g/O/9jfyI/db87P0c/WH+mP1x/5j9J/yN/if8jf7a/zH/0v7P/6z/jf4VAY3+NwGj/zcBo/8kAjL9dgDe/Ln/PAIkAjwC
2QM+AdkDPgEkAuT/JALk/zcBFgE3AdL/zv5E/zD+n/+r/dP/Sf04ALz9lwBD/u4A2v4+AX7/PgEn/DwCJ/w8AnX/sAJf/jQDff2N
A+f98QNB/oED2f4YA5L/vAJgAG8CNwGwAzcBsAMkAsAAXQBSAIv/AAABAAIAAAACAAMAAwAEAAUAAwAFAAYABwAIAAkABwAJAAoA
BwAKAAsABwALAAwABwAMAA0ADQAOAA8ADQAPABAAEAARABIAEAASABMAFAAVABYAFAAWAAAAFAAAAAMAFAADAAYAFAAGABcAFAAX
ABgAFAAYAAcAFAAHAA0ADQAQABMADQATABQAGQAaABsAGQAbABwAHAAdAB4AHAAeAB8AIAAhACIAIAAiACMAIAAjACQAIAAkACUA
IAAlACYAIAAmACcAJwAoACkAJwApACoAKgArACwAKgAsAC0AKgAtAC4AKgAuAC8AKgAvADAAKgAwADEAKgAxADIAMgAzADQAMgA0
ABkAMgAZABwAMgAcAB8AMgAfADUAMgA1ADYAMgA2ACAAMgAgACcAMgAnACoAsYIAAD4AOgBmAm//nwMVAOAC1AAQAkoAFAHD/xQB
ZQEcAGUBHgBb/TcAzPxeAIz8eQB1/MEAVfxgAUT83gJH/DYDWvx5A4T8kwOi/LwD9vzYA2n96wMA/nMDKP4GA2T+8AKB/eACU/3I
Ajr9kgIu/RQB3v46ATT9IAFI/RYBcP3qASgD6gHbA/AA2wPwACgDM/8oAzP/2wM5/tsDOf4oA2f8KANn/DcCOf43AoH8Uv8V/AD/
5fxN/p79+v6e/SX8mP4l/Jj+MgAz/z0Bg/50ATP/dAEz/zcC8AA3AvAAcAHqAXAB6gE3ArQDNwK0AygD6vyy/3v9VwA5/osB0P3P
AAAAAQACAAAAAgADAAAAAwAEAAQABQAGAAQABgAHAAQABwAIAAQACAAJAAQACQAKAAQACgALAAsADAANAAsADQAOAAsADgAPAAsA
DwAQAAsAEAARAAsAEQASABIAEwAUABIAFAAVABIAFQAWABIAFgAXABIAFwAYABIAGAAZABoAAAAEABoABAALAAsAEgAZAAsAGQAb
AAsAGwAcAAsAHAAdAAsAHQAaAB4AHwAgAB4AIAAhACIAIwAkACIAJAAlACUAJgAnACUAJwAoACkAKgArACkAKwAsACwALQAuACwA
LgAvACwALwAwACwAMAAxADEAMgAzADQANQA2ADQANgA3ADcAOAA5ADcAOQAeADcAHgAhADcAIQAiADcAIgAlADoAKQAsADoALAAx
ADoAMQAzADQANwAlADsAOgAzADMANAAlADMAJQAoADMAKAA8ADMAPAA9ADMAPQA7AHp6AAA8ADgAev8m/Wj8Jv1o/EH8ngNB/J4D
Jv1+ACb9fgBh/uwCYf7sAkL/Rf1C/0X9Yf56/2H+f/wCA3/8JQF3/SUBd/0dApf+HQLO/FQAYvw+ALD82f/o/Gr/Zv2K/zL+1v+C
/gMA/f5sACv/pwBr/y0Bnf8dAmcAHQJsAG8AjAALALYA4P/2AMX/UAG5/6kCuf8MA8//TgMIAGwDRwCHA9EAAQP8AK8CJwGgArUA
hwKTAIcCHQKHAk0BiwNNAYsDAgN+AAIDfgC/A3r/vwN6/wIDcv50AUH+FwF5/YgAYQEdArv9pwCdAY4AbgGZAGEBwgAe/u4AAAAB
AAIAAAACAAMAAwAEAAUABgAHAAgABgAIAAkACQAKAAsAAAADAAUAAAAFAAYABgAJAAsABgALAAAADAANAA4ADAAOAA8ADAAPABAA
EQASABMAEQATABQAEQAUABUAEQAVABYAEQAWABcAEQAXABgAEQAYABkAGQAaABsAHAAdAB4AHAAeAB8AHAAfACAAHAAgACEAIQAi
ACMAIQAjACQAIQAkACUAIQAlACYAJwAoACkAJwApACoAKwAsAC0AKwAtAC4AKwAuAC8ALwAwADEALwAxADIAMgAMABAAMgAQADMA
MgAzADQANQARABkAJgAnACoANgArAC8ANgAvADIANwA1ABkAIQAmACoAIQAqADgAIQA4ADkAIQA5ADoAIQA6ADYAOwA3ABkAOwAZ
ABsAHAAhADYAHAA2ADIANAA7ABsAGwAcADIAGwAyADQArHIAADAALAB3AIICfgDWA2v/1gNk/4MCUv+GAT78hgE+/IMAJv+DAJL8
QP0f/Av9j/yi/OT8LPxQ/WP8Dv7d/GH+H/3v/q79LP/7/ZL/m/4AAJr/jgB//gAB2f2EAUX9zAEC/W4CjPwkAyr8ewOq/OEDGv1/
A0P9zAKq/XoC5/3pAXL+sACDAKkDgwCpA4YBZQCGAcv+f/9v/tz+V/26/agBv/42AWf/Nv6O/qv9/f2GAhIDpAGyA/gAGwPWAW8C
gwLAATsDaAIAAAEAAgAAAAIAAwAAAAMABAAEAAUABgAEAAYABwAIAAkACgAIAAoACwAIAAsADAAIAAwADQAIAA0ADgAIAA4ADwAI
AA8AEAAIABAAEQASABMAFAASABQAFQASABUAFgASABYAFwASABcAGAASABgAGQAZABoAGwAZABsAHAAZABwAHQAZAB0AHgAfACAA
IQAfACEAIgAiAAAABAAiAAQABwAiAAcAIwAiACMAJAAlAAgAEQAlABEAEgASABkAHgASAB4AJgASACYAJwASACcAHwASAB8AIgAS
ACIAJAASACQAKAASACgAKQASACkAJQAqACsALAAqACwALQAqAC0ALgAqAC4ALwBmWwAANwAzAPT/uP99/7j/ff8v/1T8L/9U/Ej+
ff9I/hT/Dv36/RP9Nv6a/GH+IPwp/yP8q/8x/BUAT/xLAHX8bQCq/HwA8/x/AEj+rANI/qwDL/+QAC//hwHa/1YCmgC4ARQBgQEI
Acz9CAHM/S0AmAAtAHz/Lv1y/xf9TABGA+r/4AML/44DVv8MA5L/iAJG/ogCkv6sAkH+NQPS/cED/PxgA439iAJw/IgCcPyFAFv9
hQBb/akBnQKpAZ0ChQCVA4UAlQOIAn0CiAIuA3cDHQLHA80BKANoAYgCKQCIApAAsAIAAAEAAgACAAMABAACAAQABQAGAAcACAAG
AAgACQAGAAkACgAGAAoACwAGAAsADAAGAAwADQAGAA0ADgAGAA4ADwAQABEAEgAQABIAEwATABQAFQATABUAFgATABYAFwAXABgA
GQAXABkAGgAaAAAAAgAaAAIABQAaAAUAGwAcAAYADwAcAA8AEAAcABAAEwAcABMAFwAXABoAGwAXABsAHAAdAB4AHwAdAB8AIAAd
ACAAIQAiACMAJAAiACQAJQAiACUAJgAiACYAJwAnACgAKQApACoAKwAsAC0ALgAsAC4ALwAsAC8AMAAwADEAMgAwADIAMwAwADMA
NAA1ADYAHQA1AB0AIQAnACkAKwAnACsALAAsADAANAAsADQANQAsADUAIQAsACEAIgAsACIAJwAhaAAATgBIAM8CFgD1AUIAvAGU
/2wB8P4OAY3/xAA2ACMACQChAK0ADAFgASkAvgHu/04Bo//fAE7/egDy/iUAnv+D//f/1/9aAPP+0wAm/mv/J/3T/uv8U/8i/O//
Yvx8AK/8+gAI/WoBbP3RAQj9QQKw/LsCZPw/AyT8kAOb/O8DBf1oAzz96gKB/XcC0v0OAi/+iQID/+gC7P8VA5T/6QMOAK4DdgBe
A+kAoQLHAd4BVwFeArsA8/9w/WsAxf03/iwCN/7eA0793gNO/SwCQ/wsAkP8QgE9/UIBbfwR/xH8f/5c/Pv9hPyc/fD8V/5O/T7/
Tv0q/Df+Kvw3/p7/tf6Y/j7/U/83/tkAN/5CARz/QgEc/ywCB/2BAMD8wf/zAbgC8wHeA/sA3gP7ALgCNf+4AjX/0QHDA9EBwwO4
AgAAAQACAAAAAgADAAQABQAGAAYABwAIAAYACAAJAAYACQAKAAYACgALAAYACwAMAAYADAANAAYADQAOAAYADgAPAAYADwAQAAYA
EAARABIAEwAUABIAFAAVABIAFQAWABIAFgAXABIAFwAYABgAGQAaABgAGgAbABgAGwAcABgAHAAdABgAHQAeABgAHgAfABgAHwAg
ABgAIAAhABgAIQAiABgAIgAjABgAIwAkACQAJQAmACQAJgAnACQAJwAoACQAKAApACkAKgArACkAKwAAAAMABAAGAAMABgARACwA
EgAYACQAKQAAACQAAAADACQAAwARACQAEQAtAC0ALAAYAC0AGAAkAC4ALwAwAC4AMAAxADEAMgAzADEAMwA0ADUANgA3ADUANwA4
ADUAOAA5ADUAOQA6ADoAOwA8ADoAPAA9AD0APgA/AD0APwBAAEEAQgBDAEEAQwAuAEEALgAxAEEAMQA0AEEANABEAEEARABFAEEA
RQA1AEEANQA6ADoAPQBAADoAQABBAEYARwBIAEYASABJAEkASgBLAEkASwBMAEwATQBGAEwARgBJAEhRAAA+ADwAhgDgA4b/4AOG
/8MCd/7DArT+jgO0/cEDif0WA0r9YQL6/LQBm/whAXn9rwDQ/TUBHf7RAYb/0QGG/3sAXvx7AF78h/9P/of/Ov4A/xT+gv7X/Q3+
8/xK/Tz8/vyV/JX82vwg/K79hvxN/gH9i/5F/ej+2f0m/3v+iwCH/4wAT/2iAMz8xQCQ/PsAafx5AU78pAJM/CADX/xcA4b8iAPG
/KgDJf3EA/T9NgMn/t8CWf7QAoL9swJD/YkBh/+xA4f/sQN7AIYAewCGANEBCwPRAQsDwwKGAMMCPP12/YkBef2s/df9WP+H/40C
Of3FATn9nAFC/Y4BVv0AAAEAAgADAAQABQADAAUABgADAAYABwADAAcACAADAAgACQADAAkACgADAAoACwADAAsADAADAAwADQAO
AA8AEAAOABAAEQAOABEAEgAOABIAEwAOABMAFAAVABYAFwAVABcAGAAVABgAGQAVABkAGgAVABoAGwAVABsAHAAVABwAHQAeAB8A
IAAeACAAIQAeACEAIgAeACIAIwAjACQAJQAjACUAJgAjACYAJwAjACcAKAAjACgAKQAqACsALAAqACwALQAuAC8AMAAuADAAMQAy
ADMANAAyADQANQA1AAAAAgACAAMADQA2ABUAHQApACoALQA3AC4AMQAyADUAAgAyAAIADQAyAA0ADgAyAA4AFAA4ADYAHQA4AB0A
OQAjACkALQAjAC0AOgAjADoAOwAjADsAPAAjADwAPQAjAD0ANwAjADcAMQAUADgAOQAeACMAMQAyABQAOQA5AB4AMQA5ADEAMgAf
dQAAIAAeAK/+ZgOq/aEDaP3KAhL9/QGq/EYBNfytABj9FgB8/aMA2/1JAZD/1f9S/dX/Uv3h/pD/4f6Q/zn9Yfw5/WH8Q/zLA0P8
ywM5/ZgAOf2YAOH+DgPh/g4D1f+YANX/mABJAWADSQFgAz4CmAA+ApgAvQOQ/70DkP8+Akr+PgKQ/0kBAAABAAIAAAACAAMAAAAD
AAQAAAAEAAUAAAAFAAYAAAAGAAcAAAAHAAgACQAKAAsACQALAAwADQAOAA8ADQAPABAAEAARABIAEwAUABUAEwAVABYAFwAYABkA
FwAZABoAGgAbABwAGgAcAB0AHgAAAAgAHgAIAB8ADQAQABIADQASABMADQATABYADQAWABcADQAXABoAHQAeAB8ADAANABoAGgAd
AB8AGgAfAAkAGgAJAAwA85cAACoAKgB4/Sb8dv6P/nb+Hv92/jv9dv7Q/Xb+Jvx2/mn8owFp/KMBKPysAij8rALw/3j98P+jAR7/
owHQ/aMBj/6jATv9xPwwA8T8UQI4AVEC2wBcARABTwH//k8BN/9cARb/0gHb/lECLf5RAs79PgIE/scBKP5PAU78TwFO/G4AsgNu
ALIDTwHoAU8BXAI+AgECUQJSA1ECUgMwA38AMAN/ANoDdP/aA3T/MAMAAAEAAgAAAAMABAAAAAUABgAHAAgACQAHAAkACgALAAAA
AgALAAIADAABAAAABAABAAQADQADAAAABgADAAYABwAKAAsADAAKAAwADgAOAAEADQAPAAMABwAPAAcACgAKAA4ADQAKAA0ADwAQ
ABEAEgASABMAFAAVABYAFwAVABcAGAAVABgAGQAVABkAGgAVABoAGwAVABsAHAAcAB0AHgAcAB4AHwAfACAAIQAhACIAIwAjACQA
JQAjACUAJgAmACcAKAAmACgAKQApABAAEgAVABwAHwAjACYAKQAjACkAEgAjABIAFAAUABUAHwAUAB8AIQAUACEAIwBSlwAAMAAw
AGr9JPxk/hb/ZP5y/2T+Ef5k/nL+ZP4k/GT+bv2PAff8YQD2/I0Ak/ysACz8rAE0/EMCVPxzAnT8iQKR/JwCyvxq/ScAogFy/6IB
cv6iAW79oQEO/aICJwCiARb/ogER/noAcQN6ANwDev/cA3r/cQPa/HED2vy0Anr/tAJ6/1YCLP1WAiz9owF6/6MBev9AAVz8QAFc
/IMApAODAKQDQAF6AEABegCjAd0CowHdAlYCegBWAnoAtAI5A7QCOQNxAwAAAQACAAAAAwAEAAAABQAGAAcACAAJAAcACQAKAAcA
CgALAAcACwAMAAcADAANAAcADQAOAAcADgAPABAAAAACABAAAgARAAEAAAAEAAEABAASAAMAAAAGAAMABgATABQABwAPABQADwAV
ABUAEAARABUAEQAWABYAAQASABcAAwATABMAFAAVABUAFgASABUAEgAXABUAFwATABgAGQAaABgAGgAbABsAHAAdABsAHQAeAB8A
IAAhAB8AIQAiACMAJAAlACMAJQAmACYAJwAoACkAKgArACkAKwAsAC0ALgAvAC0ALwAYAC0AGAAbAC0AGwAeAC0AHgAfAC0AHwAi
AC0AIgAjACMAJgAoACMAKAApACMAKQAsACMALAAtAGSNAAA9ADcA9/0N/zz+pP8+/eX/C/1n/8T85v5v/G3+EPwG/tr8ef1C/e79
ov14/oMDt/6vAvb/0AGT/4ACdv7+Am/98APg/XwA3wN6/98Dev8HAyX9BwMl/RgCev8YAnr/PwFT/D8BU/xOALT+TgCp/jT/jP6r
/sT9WP0s/d78k/2G/Ov9Ifyb/rT83/4D/UX/qf1p//79mf+q/q//Uf9ZACz9bf8u/Z//sfy//zL8hgA5/O4ATfw+AXT8bQGz/IIB
K/2CAU4AuQNOALkDPwF8AD8BfAAYAgcDGAIHAwcDfAAHA1b+IP7//Zn9bgAw/bT/TgB5AEL9egBOAAAAAQACAAAAAgADAAAAAwAE
AAAABAAFAAAABQAGAAAABgAHAAAABwAIAAAACAAJAAoACwAMAAoADAANAAoADQAOAAoADgAPABAAEQASABIAEwAUABIAFAAVABYA
FwAYABYAGAAZABYAGQAaABYAGgAbABwAHQAeABwAHgAfABwAHwAgABwAIAAhABwAIQAiABwAIgAjABwAIwAkABwAJAAlACYAJwAo
ACYAKAApACYAKQAqACYAKgArACYAKwAsACYALAAtACYALQAuAC8AMAAxAC8AMQAyADMANAA1ADMANQA2ADYAEAASADYAEgAVADYA
FQAWADYAFgAbADYAGwA3ADgAHAAlADkAJgAuAC4ALwAyADMANgA3ADcAOAAlADcAJQA6ADsAOQAuADsALgAyADsAMgAzADMANwA6
ADMAOgA8ADMAPAA7AH12AAAVABcA5fwj/OP9LADj/aIB4/2q/eP9Mv/j/SP84/2r/A4Cq/wOAiX8GwMl/BsDogIaAKIClgCxA0z/
3QMq/0MD+P6iAuX8ogIOAqIBDgIy/w4CLAAOAqr9AAABAAIAAAADAAQAAAAFAAYABwAIAAkABwAJAAoACwAMAA0ACwANAA4ACwAO
AA8AEAAAAAIAEAACABEAAQAAAAQAAQAEABIAAwAAAAYAAwAGAAcADwAQABEAEwABABIAFAADAAcAFAAHAAoACwAPABEAEgAUAAoA
CgALABEACgARABMACgATABIA6WUAABgAGgAM/fP/BP43AgT+zgIE/tAABP5rAeUB0ABx//P/cf8E/zz8BP88/BX+cf8V/nH/U/x2
AFP8dgAV/sQDFf7EAwT/dgAE/wz9rQPlAc4C5QFrAXYA8//qAq0D5QE3AuoC8/8AAAEAAgAAAAMABAAFAAMAAAAFAAAABgAHAAgA
CQAHAAkACgAKAAsADAAKAAwADQANAA4ADwANAA8AEAARAAAAAgARAAIAEgABAAAABAABAAQAEwAHAAoADQAHAA0AEAAHABAAFAAV
ABEAEgAVABIAFgAWAAEAEwAGAAcAFAAXABUAFgAXABYAEwAXABMABQAFAAYAFAAFABQAFwDKjgAALAAuAHH/ngB2AJ4AdgAcARL9
lf4G/mD/Bv7g/3H/4P9x/2D/dgBg/3YA4P/lAWD/cf+V/nH/Jf5A/CX+QPxA/XH/QP1x/yX8dgAl/HYAQP3AA0D9wAMl/nYAJf52
AEwCgQNMAoEDLwN2AC8DdgDbA3H/2wNx/y8DdfwvA3X8TAJx/0wCEv3nAQb+ngAG/hwBcf8cAeUB4P92AJX+cf/nAeUBHAHlAZ4A
4wKV/uMC5wF2AOcBAAABAAIAAwAEAAUABgAHAAgABgAIAAkACgAEAAMACgADAAsACgALAAwADAANAA4ADAAOAA8ADwAQABEADwAR
ABIAEgATABQAEgAUABUAFgAXABgAFgAYABkAGQAaABsAGQAbABwAHAAdAB4AHAAeAB8AIAADACEAIAAhACIAIAAiACMAIwAAAAIA
IQADAAUAIQAFAAYAIQAGAAkAIQAJACQADAAPABIADAASABUADAAVACUAFgAZABwAFgAcAB8AFgAfACYAJgAgACMAJgAjAAIAJgAC
ACcAKAAhACQACgAMACUACgAlACkACgApACoAKwAWACYAKwAmACcAJAAKACoAKgArACcAKgAnACgAKgAoACQA+HwAACwAJgBt/rr9
zv5G/sT9nv5w/Sb+C/2x/Zz8Rv0o/Ov8E/1I/Pz9Mf38Ap/92gGt/v8ALf72ATv9tgJU/KMD4/ya/sABGABiAxb/4AOE/g4D1/0+
Alb9jAKx/NUBrf0qAZj+cgAU/gcAMPwBAFD89v5b/wv/W/8g/GwAIPxsABT/ggIn/+8Chf7YAxb/KAP9/+wBRwEYAckAvAEaAIn/
DgD3AEoBSwKbAkYBIQNrACgCaP8pAQAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAABQAGAAAABgAHAAAABwAIAAkACgALAAkACwAM
AAkADAANAAkADQAOAA8AEAARAA8AEQASAA8AEgATAA8AEwAUAA8AFAAVAA8AFQAWAA8AFgAXABgAGQAaABgAGgAbABsAHAAdABsA
HQAeABsAHgAfAB8AIAAhAB8AIQAiAB8AIgAjACMAJAAlACYAJwAoACYAKAApACYAKQAqACYAKgArACYAKwAPACYADwAXACYAFwAY
ACYAGAAbACYAGwAfAB8AIwAlAB8AJQAmAPl6AAApACcAswGmA7UA2QNrALgCBACqAQQAQgIl/kICjP6kA4L92QND/eMC8Pz5AYv8
JwEW/HoA/fze/2X9hQDF/UoB2P1KAdj9J/zW/if81v5KAdT/SgGV/94AUP+AACYA5/+OAIkA7QBKAaYBLv2ZADT9zACv/OsAK/zJ
ATP8OwJI/JACcPzBArL82AIz/dkCSgHqA0oB6gNCAk4BQgLIATX91gFKAdQBRP0AAAEAAgAAAAIAAwADAAQABQAFAAYABwAFAAcA
CAAFAAgACQAFAAkACgAFAAoACwAFAAsADAAFAAwADQAFAA0ADgAFAA4ADwAFAA8AEAAFABAAEQAFABEAEgAFABIAEwAUABUAFgAU
ABYAFwAUABcAGAAZABoAGwAZABsAHAAZABwAHQAZAB0AHgAZAB4AHwAZAB8AIAAZACAAIQAiACMAJAAiACQAJQAlAAAAAwADAAUA
EwATABQAGAAmABkAIQAiACUAAwADABMAGAADABgAJwAoACYAIQAoACEAIgAiAAMAJwAiACcAKADRkQAANwA3AGv/Gf12ABn9dgC9
/j0BAv7QAFP9WgEZ/VL+Gf38/mT9rv4M/jr+vf4u/r3+b/1t/tT9wP0d/hn9gfwZ/YH8QPx6A0D8egMZ/Z4BGf2LAmb+oAG9/v4C
vf7+Apf/dgCX/3YAZwAHAmcABwLUAKcCaQBIAw0ApAOVAPAD7wD2AmwBBQISAikB2wJrAMADZf/AAxf9cAEQ/NYAfv5DAVD/BgLz
/8gCngAGAnYBQwFn/HIArvwIAOb9zgDm/WcAa/9nAGv/l//q/Jf/6vy9/mv/vf6aAb3+B/4sAtD++AIAAAEAAgADAAQABQAGAAcA
CAAGAAgACQAGAAkACgAGAAoACwAGAAsADAAGAAwADQANAA4ADwANAA8AEAAQABEAEgASABMAFAAUABUAFgAUABYAFwAYABkAGgAa
ABsAHAAaABwAHQAaAB0AHgAaAB4AHwAaAB8AIAAaACAAIQAaACEAIgAaACIAIwAkACUAJgAkACYAJwAkACcAKAAoACkAKgAqACYA
JQArACwALQAtAC4ALwAwADEAMgAwADIAMwAzAAAAAgA0AAMABQAGAA0AEAA1ACQAKAAlACsALQAwADMAAgAwAAIANAAFAAYAEAAF
ABAAEgAFABIAFAA2ADUAKAAqACUALQAqAC0ALwAqAC8AMAA0AAUAFAA0ABQAFwAjADYAKAAjACgAKgAwADQAFwAwABcAGAAaACMA
KgAqADAAGAAqABgAGgBrhgAAIQAhAGb/OgBuADoAbgC6Acz88P7M/fD+zP1I/2b/mv01/IX9X/x8/HkCxPzHAiD8ywON/EcDgP1P
Aub+XgGF/u8Br/0QAkj/EAIL/xsDC/8bA6wCbgCsAm4A4ANm/+ADZv+sAsz8rALM/ToAzP26AWb/ugFm/0j/bgCi/RACugEQAjoA
bgBI/wAAAQACAAMABAAFAAYABwAIAAYACAAJAAkACgALAAkACwAMAAkADAANAA0ADgAPABAAEQASABAAEgATABQAFQAWABQAFgAX
ABgAAwAZABgAGQAaABgAGgAbABsAAAACABkAAwAFABkABQAcAAkADQAPAAkADwAdABcAGAAbABcAGwACABcAAgAeAB8AGQAcAAYA
CQAdAAYAHQAgABQAFwAeABwABgAgABMAFAAeABMAHgAfAB8AHAAgAB8AIAAQAB8AEAATAJROAAAWABQAFP6y/S3/sv2l/+n/XgGy
/VL8sv1S/Lj8rgO4/K4Dsv1kArL9GABQAiMDUAIjA0gDzPxIA8z8UAL9/lACvv7hABH94QAR/en/j/7p/2QC4QBeAen/1f/hAAAA
AQACAAMABAAFAAMABQAGAAYABwAIAAkACgALAAkACwAMAAwADQAOAA8AEAARAA8AEQASABIAAAACAAMABgAIAAMACAATAAkADAAO
AAkADgAPAAkADwASAAkAEgACABQAAwATABQAEwAVABUACQACABUAAgAUAHdtAABKAEQAEf1y/kL8w/wn/Tj8uv2G/UH+4f53/Wv/
twDj/40B4/+eAasAXQLj/z/+4/8//v7+8/7+/p3++Py//yL+3P/+/qAA/v6GACL+XQEi/nYB/v6M/+f8nf9M/RgCTP3WAfH82gD1
/AUBkfwXASj82AEn/FMCOPyYAlr80AKX/PIC5fwJA0z9zANM/cwDIv4kAyL+NQP+/uMD/v7jA+P/QgPj/1UDgQG5/wkCtwMJArcD
6gIgAOoCXgClA2f/2QMs/ycD3/5+AoL+5gEX/mgB7f7ZADj/NQER/+P/+P/j/w8AqwDFAKsAUAL+/j0CIv7/ARL9a/+BAWUCqwCG
/S0Bp/yaAR384QDa/HoAc/0JAAb+1QDp/VYDCP3LA3v8EgM6/aYC1P0xAmn++QIAAAEAAgAAAAIAAwAAAAMABAAAAAQABQAGAAcA
CAAJAAoACwAJAAsADAAMAA0ADgAMAA4ADwAQABEAEgAQABIAEwAOAA0AFAAOABQAFQAOABUAFgAXABgAGQAXABkAGgAXABoAGwAX
ABsAHAAXABwAHQAXAB0AHgAXAB4AHwAXAB8AIAAgACEAIgAgACIAIwAgACMAJAAkACUAJgAkACYAJwAkACcAKAApACoAKwApACsA
LAApACwALQApAC0ALgApAC4ALwApAC8AMAApADAAMQApADEAMgApADIAMwApADMANAA0ADUANgA0ADYANwA0ADcAOAA4AAYACAAJ
AAwADwAJAA8AEAAJABAAEwAJABMAOQA6AA4AFgA7ABcAIAA7ACAAJAA8ACkANAA8ADQAOAA8ADgACAA8AAgAPQAWADsAJAAWACQA
KAAoADwAPQAoAD0ACQAoAAkAOQAoADkAOgAoADoAFgA+AD8AQAA+AEAAQQA+AEEAQgA+AEIAQwBEAEUARgBEAEYARwBEAEcASABE
AEgASQAfZgAALAAuAEP9iwA6/m4COv7bAjr+SgE6/rsB3wFKAaX9iwCu/DX/R/zc/hv9Qf7c/RP/m/8T/5v/k/57/ZP+e/3N/Zv/
zf2b/z79d/w+/Xf8Zvy5A2b8uQM+/aAAPv2gAM391ALN/dQCk/6gAJP+oAAT/zMDE/8zA+X/oADl/6AAZQCb/2UAm//l/2n+5f+m
/lgA9/2LAEP9mgPfAdsC3wG7AQ79nf/jApoD3wFuAmL9EQDjAosAAAABAAIAAAADAAQABQADAAAABQAAAAYABwAIAAkABwAJAAoA
BwAKAAsADAANAA4ADAAOAA8AEAARABIAEAASABMAEwAUABUAFgAXABgAFgAYABkAGgAbABwAGgAcAB0AHQAeAB8AHQAfACAAIQAi
ACMAJAAAAAIAJAACACUAAQAAAAQAAQAEACYAJwAHAAsAEAATABUAEAAVABYAEAAWABkAEAAZABoAEAAaAB0AKAAkACUAKAAlACkA
KQABACYAKgAnAAsADwAQAB0AKwAoACkAKwApACYAKwAmAAUADAAPAB0AIwArAAUAIwAFAAYAIwAGACoACwAMAB0ACwAdACAACwAg
ACEAIQAjACoAIQAqAAsA5ZwAAD8AOQB1/dL8yf2g/eH99P0P/T7+6/zM/bn8Xf17/Pj8MPyi/Pr8JPww/WT8Mv8d/QX/Cf43/ur9
Wf4e/V/+Y/w8/4T8lwBK/UoAHP6L/+79x/80/ej/i/y2AMH8DAJE/YYBUv7TABb+HQGD/VEB/Pxb/WX+Vf4sAlX+igJV/isBVf6S
ASsC4fxsAen8lAGH/KUBIPx3AiD8vgIr/PACPfw1A3v8YAPz/IIDzP2dAxj/Vf50/9ADdP/QAyMAVf4jAFcAOAOhAMsDdP/gA0z/
OANb/TgDsAGKArABkgFeAvb8sAEsAoQCYP2jAmX+Vf4Y/6cCOAOwASsBVf5/AKcCfwAAAAEAAgAAAAIAAwAAAAMABAAAAAQABQAA
AAUABgAAAAYABwAAAAcACAAAAAgACQAKAAsADAAKAAwADQAKAA0ADgAKAA4ADwAQABEAEgAQABIAEwAQABMAFAAQABQAFQAWABcA
GAAWABgAGQAWABkAGgAbABwAHQAbAB4AHwAgACEAIgAgACIAIwAgACMAJAAgACQAJQAgACUAJgAgACYAJwAgACcAKAAoACkAKgAr
ACwALQArAC0ALgAvADAAMQAvADEAMgAzABsAHQAzAB0ANAAcABsAHwAcAB8ANQA2ACAAKAA2ACgAKgAyADMANAA3ABwANQA4ADYA
KgAvADIANAA5ADgAKgA5ACoAOgA7AC8ANAA7ADQANwA7ADcANQA7ADUAPAAbADkAOgAbADoAKwAbACsALgAbAC4APQA+ADsAPAA+
ADwAHgAeABsAPQAeAD0APgComAAASQBHAHP/c/9OAHP/TgBYANgAc//t/nP/LP60/nP/tP5z/9j9zf3B/d794Pw1ASX9WgGW/CgC
3PzuAZb9YwGw/qQAdf7lAPH9TgCuAdYB9gEwAaoChQCFArj/ZwL7/T8COP6EAXP/lwFz/xkBLP4ZAe3+WABz/1gATgDm/U4AGQHY
AFgATgC0/qQBtP6kARkBQPwg/Q781fx5/Jf82vxN/D799vyH/bb9t/2D/t39uP/wAcoC9QFLAAgC3P4wArD9TgI4/XUC1/ymAo/8
4gJj/CgDU/xHA1b8kgN7/LYDrvzQA/b88gPH/aoDIf5lA47+WgO6/U8De/1CA2T9KgN0/QgD7P2N/MH98gLI/ucC8//qArMD9/yz
A8H8b/7m/coC9vyEAOD8JP8AAAEAAgADAAQABQADAAUABgADAAYABwAHAAgACQAHAAkACgAKAAsADAAKAAwADQAKAA0ADgAOAA8A
EAARABIAEwARABMAFAARABQAFQARABUAFgARABYAFwARABcAGAARABgAGQAaAAUABAAaAAQAGwAaABsAHAAcAAAAAgAKAA4AEAAK
ABAAHQAeABEAGQAZABoAHAAZABwAAgAZAAIAHwAHAAoAHQAHAB0AIAAeABkAHwADAAcAIAADACAAIQADACEAIgAiAB4AHwAiAB8A
AwAjACQAJQAjACUAJgAjACYAJwAjACcAKAAjACgAKQAjACkAKgArACwALQArAC0ALgArAC4ALwArAC8AMAArADAAMQArADEAMgAr
ADIAMwArADMANAA0ADUANgA0ADYANwA0ADcAOAA0ADgAOQA0ADkAOgA0ADoAOwA0ADsAPAA0ADwAPQA0AD0APgA0AD4APwBAACMA
KgArADQAPwArAD8AQQArAEEAQgArAEIAQwArAEMARABFAEAAKgBFACoARgBGACsARABGAEQARwBGAEcASABGAEgARQDqlgAAMgAm
ANEBRvzNAkb8zQKl/yL9pf8i/d3+0QHd/tEBev5Q/Xr+UP29/dEBvf3RAVL9Bf1S/QX9ifzRAYn8Wf2fAFn9+f8+//n/Pv+fALgA
nwC4APn/owL5/6MCnwCH/ewAPP/sADz/kAGH/ZABuACQAbgA7ABxAuwAcQKQAfL8ugPy/PcCff/3AmH8oQJh/L4AQv2+AEL93gF9
/94Bff/k/3UA5P91AN4BtgLeAbYCvgCfA74AnwOhAnUAoQJ1APcCCAP3AggDugN9/6ECAAABAAIAAgADAAQAAgAEAAUAAgAFAAYA
BgAHAAgABgAIAAkACgALAAwACgAMAA0ADQAAAAIAAgAGAAkAAgAJAAoAAgAKAA0ADgAPABAADgAQABEAEgATABQAEgAUABUAFgAX
ABgAFgAYABkAGgAbABwAGgAcAB0AHgAfACAAIQAiACMAIQAjACQAIQAkACUAJQAmACcAJQAnACgAKQAqACsAKQArACwAKQAsAC0A
LgAvADAALgAwAB4ALgAeACAALgAgADEAMQAhACUAMQAlACgAMQAoACkAMQApAC0AMQAtAC4AWpsAAD8AOwDJ/1f8kf/3/aH+4P2+
/gH9yf44/JT9xPwK/pL9Lv7o/Tb9LP7+/Ln9ufxM/Wv87PwY/J/8BP0d/IMBGv0cAQ7+NADc/YkAA/2/AD78tQF7/JUDGv2vAkP+
ygHg/XMC+fzwAh/86AOM/IL/jwB4AI8AeAAoASz9ZP4d/jT/Hf7Q/4L/0P+C/zT/eAA0/3gA0P/yATT/8AJk/vAC9gH4APYBoAH4
Au0AYwPIAFkDS/9ZA37/qwNp/uMDB/5KA4X9rgLl/BYCJ/yLATb+9gG9/pECOQCRAsP/9gGJ/DEB3PzKACz9BAEd/o8AHf4oAYL/
KAHyAdD/8gEoAfIBjwAAAAEAAgAAAAIAAwAAAAMABAAFAAYABwAFAAcACAAFAAgACQAFAAkACgAFAAoACwAFAAsADAAFAAwADQAO
AA8AEAAOABAAEQAOABEAEgAOABIAEwAUABUAFgAUABYAFwAUABcAGAAUABgAGQAaABsAHAAdAB4AHwAgACEAIgAgACIAIwAkAB4A
HQAkAB0AJQAkACUAJgAnACgAKQAnACkAKgAnACoAKwArACwALQArAC0ALgArAC4ALwArAC8AMAArADAAMQArADEAMgArADIAMwAr
ADMANAA1ADIAMQA1ADEANgA2ADcAOAA4AB0AOQA4ADkAOgA7ABoAHAA5AB0AHwA5AB8AIAA5ACAAIwA5ACMAPAA8ACQAJgAnACsA
NAAnADQANQAnADUANgAnADYAOAAnADgAOgAnADoAOwAnADsAHAAnABwAPQA+ADkAPAA+ADwAJgAmACcAPQAmAD0APgCsmQAARwBD
ALL9ff3y/Xr+E/23/vX8Lv7H/K79h/w8/TX83fwA/V38Qf2j/Iz9IP1T/3P9Fv94/kL+V/5y/nP9hf6g/Gj/yPzIAKT9bgCN/qv/
Xf70/5H9HgDU/O4ADf0qAvX9sgG+/v0Agf5TAeT9jgFS/U8Cmv1K/ez+Qv5WAkL+2AJC/g4BQv6QAUL+xP9C/ksAvv/E/8MC7P5F
AjH9bgE5/Z4Bx/y0AVD8lAJT/P4CaPwyA4b8VgOo/HED1vyIAxr9rAP6/csDxP+4AEsA6AJLAOgCDgG4AA4BuACQAegCkAHoAlYC
uABWArgA2AIyA9gCMgOwA0r9sAO+/9gCvv+QAb7/SwBjAjb9vv9WAr7/DgF7Akj9kQJy/aQCwv24AMT/AAABAAIAAAACAAMAAAAD
AAQAAAAEAAUAAAAFAAYAAAAGAAcAAAAHAAgAAAAIAAkACgALAAwACgAMAA0ACgANAA4ACgAOAA8AEAARABIAEAASABMAEAATABQA
EAAUABUAFgAXABgAFgAYABkAFgAZABoAFgAaABsAHAAdAB4AHAAfACAAHAAhACIAIwAhABwAIwAcACQAJQAmACcAJQAnACgAJQAo
ACkAJQApACoAJQAqACsAJQArACwAJQAsAC0AJQAtAC4ALgAvADAAMQAyADMAMQAzADQANQA2ADcANQA3ADgAOQA6ADsAOQA7ADwA
PAAcAB4APAAeAD0AHQAcACAAHQAgAD4AHwAcACIAHwAiAD8AQAAlAC4AOQA8AD0AOQA9AEEAQQAdAD4AQgAfAD8AQwBAAC4AQwAu
ADAAOAA5AEEAOABBAD4AOAA+AEIAOABCAD8AOAA/ACMARABDADAANQA4ACMARQBEADAANAA1ACMAJABFADAAJAAwAEYAMQA0ACMA
IwAkAEYAIwBGADEAW3IAABwAGgCwANoDpv/aA6b/dwJN/ncCnf55A5f9rANa/dYCCf0KAqT8VAEw/MAAIf0+AIj90QDm/X8Bpv9/
Aab/2f9R/Nn/Ufzh/qb/4f6m/yb8sAAm/LAA4f7QA+H+0APZ/7AA2f+wAH8BVwN/AVcDdwKwAHcCAAABAAIAAwAEAAUAAwAFAAYA
AwAGAAcAAwAHAAgAAwAIAAkAAwAJAAoAAwAKAAsAAwALAAwAAwAMAA0ADgAPABAADgAQABEAEQASABMAEQATABQAFAAVABYAFAAW
ABcAGAAZABoAGAAaABsAGwAAAAIAAgADAA0ADgARABQADgAUABcADgAXABgADgAYABsAGwACAA0AGwANAA4A8pYAADoALgAiAe39
vwDB/T8BZP3W/lj9wf1T/cL8T/3V/Hn8IAKl/HoCR/xqA7T8vwJP/e4B7f28A+39vAOs/kT8rP5E/O39Hf7t/U7/7f3KArn/PP25
/zz9Av/KAgL/MP+uAGj9rgBo/REAMP8RAJYCrgDBAK4AwQARAJYCEQAy/5oBkv2aAZL9/AAy//wAZQKaAcEAmgHBAPwAZQL8AAkD
uQPx/LkD8fz8An7//AJi/KICYvzIAEP9yABD/ekBfv/pAX7/7/90AO//dADpAbcC6QG3AsgAoAPIAKADogJ0AKICdAD8AgkD/AJ+
/6ICAAABAAIAAwAEAAUAAwAFAAYAAwAGAAcABwAIAAkABwAJAAoABwAKAAsACwAMAA0ACwANAA4ADgAPABAAEAAEAAMAEAADABEA
AgADAAcAAgAHAAsADgAQABEADgARAAAAAAACAAsAAAALAA4AEgATABQAEgAUABUAFgAXABgAFgAYABkAGgAbABwAGgAcAB0AHgAf
ACAAHgAgACEAIgAjACQAIgAkACUAJgAnACgAJgAoACkAKgArACwAKgAsAC0AKgAtAC4ALgAvADAALgAwADEAMgAzADQAMgA0ADUA
MgA1ADYANwA4ACYANwAmACkANwApADkAOQAqAC4AOQAuADEAOQAxADIAOQAyADYAOQA2ADcAD1kAAD4ARAAD/3P+LPxS/n38//2/
/J/9ev3l/R7+Mv6D/tT99P6C/ZL9PP0Z/Bn9T/y3/Hb8T/xH/o78JP++/PT//fyzAL38hAGL/GYCZvxaA0/8mgPE/OcDLv1sAkr9
HwGE/eQBEv44Amf+ggLF/uQBKP+6AR3/cADlAoID5QKCA7EDdvyxA3b85QJd/+UCL/2WAi/9a/8i/rcBIv4JAtEBCQIi/tgAIv4q
ASL++P8i/kwA0QH4/3/+a/8T/hr/6vyM/gUBc/5O/5YC0QEqAdEBTACM/c/+ef8i/lMAlgLRAbcB0QHYAAUA3v3PApYCTAD//c8C
a/9k/x3/rf9r/wAAAQACAAIAAwAEAAIABAAFAAUABgAHAAgACQAKAAgACgALAAgACwAMAAgADAANAAgADQAOAA4ADwAQAA4AEAAR
AA4AEQASAA4AEgATAA4AEwAUAA4AFAAVAA4AFQAWAA4AFgAXAA4AFwAYAA4AGAAZAA4AGQAaAA4AGgAbABwAHQAeABwAHgAfAB8A
IAAhACIAIwAkACIAJAAlACIAJQAmACMAJwAoACMAKQAqACsAKQAjACsAIwAsACsALAAtAC4AAQAAAC4AAAAvAAAAAgAFAAAABQAH
AAcACAAOABwAHwAhABwAIQAwADAAIgAmACQAIwAoACQAKAAxACcAIwAqACcAKgAyADMALgAvADQAAAAHADQABwAOADUAHAAwADUA
MAAmADYAJAAxADcAJwAyAC0AMwAvADgANAAOADkANQAmADkAJgA2ADkANgAxADkAMQA3ADkANwAyADkAMgArADoAOAAOADsAOQAr
AC8AOgAOAC8ADgAbAC8AGwA8AD0AOwArAD0AKwAtAC0ALwA8AC0APAA9AMt5AABNAEcAf/64ApT/CgP2/tIDtP1tAzv8IwNk/MMC
gPxgAov9iAKL/YoBPfyKAT38owBW/aMAaPzf/gv8av5c/Nb9ifxq/RH9N/6L/TP/i/0o/H/+KPx//nb/Af+S/o7/X/9//oUAf/6j
AIX/owCF/4oBf/6KARL9BgDB/Gz/CALeAQ4C2AMlAdgDIwE9AhYB0ADrAJD/xQAC/5IAfv6S/zf9FP/h/G7/ivy4/yj8YQCn/OcA
Ov1NAeH9mAGc/ucB2/1KAjL9xAKk/CMDVPxYAzD8nwOY/PUD9PxsA1P9MQON/csCFf6gAmL+HALd/+0Cpf9fA6cA0APVAdgCDgKE
AuwAGwLf//cBlgBPAAb++/+Z/VcCDP+uABgBvADvAeT/DAK+/+EAmP9YAGb/6v8+AJT/ZQDo/5EAeQAAAAEAAgAAAAIAAwAAAAMA
BAAAAAQABQAAAAUABgAAAAYABwAAAAcACAAIAAkACgAIAAoACwAMAA0ADgAMAA4ADwAMAA8AEAAMABAAEQARABIAEwARABMAFAAU
ABUAFgAUABYAFwAYABkAGgAYABoAGwAbAAAACAAbAAgACwAbAAsAHAAbABwAHQAbAB0ADAAbAAwAEQARABQAFwARABcAGAARABgA
GwAeAB8AIAAeACAAIQAeACEAIgAeACIAIwAeACMAJAAeACQAJQAmACcAKAAmACgAKQAmACkAKgAmACoAKwAmACsALAAmACwALQAt
AC4ALwAtAC8AMAAtADAAMQAtADEAMgAtADIAMwAzADQANQAzADUANgAzADYANwAzADcAOAA5ADoAOwA5ADsAPAA8AD0APgA8AD4A
PwBAAB4AJQBAACUAQQBCACYALQAtADMAOAAtADgAQwAtAEMAOQA5ADwAPwA/AEAAQQA/AEEAQgA/AEIALQA/AC0AOQBEAEUARgBE
AEYARwBEAEcASABEAEgASQBEAEkASgBEAEoASwBEAEsATACsUQAAOQA1AFUAkv3u/fv9Wf0h/c3/rPz2AGL87wEW/H0CBv26AAn/
PP+E/7P+y/79/13+GAHY/aEBof7//M0B4f41AvL+SAKJ/5YBM/xKAf78kwCd/QQBOf6LAbT+DwE+/54A5Pyt/w38fP9W/A3/jfyV
/oD91v5t/ij/T/+O/yMABgDdAKT/pAFQ/3YCCv9SA9T+qgNh//MDu/8qA+X/aAIcALABXQABAaoAgQEhAfQBpAFYAjMCrgLOAv0B
NQPPASgDo/8oA+b/kgPu/uoDZ/4lA7/9bgIyAUgCGAAuAbf97v+A/j4AsQC0AQAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAABQAG
AAcACAAJAAcACQAKAAcACgALAAcACwAMAA0ADgAPABAADgANAA0AEQASAA0AEgATAA0AEwAUABQAFQAWABcAGAAZABcAGQAaABcA
GgAbABcAGwAcABcAHAAdABcAHQAeAB4AHwAgAB4AIAAhAB4AIQAiAB4AIgAjAB4AIwAkAB4AJAAlAB4AJQAmAB4AJgAnAB4AJwAo
AB4AKAApAB4AKQAqAB4AKgArAB4AKwAsAB4ALAAtAB4ALQAuAC8AMAAxAC8AMQAyAC8AMgAzAC8AMwANAC8ADQAPAC8ADwA0ADUA
EAANADUADQAUADUAFAAWADYAFwAeAC4ALwA0ADcANgAeAB4ALgA0AB4ANAA4AB4AOAA1AB4ANQAWAB4AFgA3ACVmAABAAEQAdv7m
AIz/5gC4/00BhQDmAEP85gBD/BgA6v0YAIn9sP8a/VD/0/6t/x7/GABHAa3/nPz3/g38pv5o/Er+sfzd/UX9Nv7K/Zj+yv0m/ML+
av7C/ur+wv4o/cL+tf0wASj9wv4m/ML+ZfwwAWX8MAEu/DQCLvw0Arf+uAJZ/kkDC/6XA3r+8wPd/nMDGf/8AmL/jwK4/ywCGAC6
AxgAugPmAJAB5gBVAU0BAgNNAQIDFAL5/xQCEgB9AkcDfQJHA0UDNgBFA0QAxQNC/9oDM/9FA7X8RQO1/H0CEP99AvT+FAL6/BQC
+vxNAan+TQH5ABgAMAG1/VUATQEwAer+MAFq/gAAAQACAAMABAAFAAMABQAGAAMABgAHAAMABwAIAAgACQAKAAsACQAIAAsACAAM
AAsADAANAAsADQAOAA4ADwAQAA4AEAARABEAEgATABEAEwAUABIAFQAWABcAFQASABIAGAAZABoAGwAcABoAHAAdAB0AHgAfAB0A
HwAgAB0AIAAhAB0AIQAiAB0AIgAjAB0AIwAkAB0AJAAlACUAJgAnACUAJwAoACkAKgArACkAKwAsAC0ALgAvAC0ALwAwAC0AMAAx
AC0AMQAyAC0AMgAzAC0AMwA0ADQANQA2ADcAOAA5ADcAOQA6ADoAAAACAAMACAAKAAMACgA7AAMAOwALAA4AEQAUABMAEgAWABMA
FgA8ABcAEgAZABcAGQAaABcAGgAdABcAHQAlABcAJQAoACgAKQAsAC0ANAA2AC0ANgA3AC0ANwA6AC0AOgACAD0AAwALAAsADgAU
AAsAFAA+AAsAPgA/AD8AEwA8ADwAFwAoACwALQACACwAAgA9ACwAPQALAAsAPwA8AAsAPAAoAAsAKAAsABxZAABCAEIAbf5w/zsA
9P+sAJoAqAA+/xv/wv6o/0T/DwCY/oYA/P2T/2X9gv72/Nr+lPwh/yb8sP9g/DgApPy6APT8NQFQ/awB9PwuAqL8uQJd/E4DJPyc
A5r8+AMF/WcDMv3fAmv9XwKv/ekB/P1tAqT+4AJh/z8DNwCJAyUB5wJxAb0CZgEeAWYBXwHzAcEAHQKxAx0CsQMMA4AADAOAANwD
eP/cA3j/DANe/AwDXvwdAgz+HQKg/O//CPxk/8D8oP5g/UL/YP0o/Fz+KPxc/pgAu/4+AQz/6AFi/h0CCP///xEAq/0s/ZcAkv+q
AGECmgAzAZj+qP1UAQUAZAGQAQf/WgAdAuIBgv8oAggAAAABAAIAAwABAAAAAAAEAAUABQAGAAcACAAJAAoACAAKAAsACAALAAwA
CAAMAA0ACAANAA4ACAAOAA8ADwAQABEADwARABIADwASABMADwATABQADwAUABUADwAVABYADwAWABcADwAXABgADwAYABkADwAZ
ABoADwAaABsADwAbABwADwAcAB0ADwAdAB4ADwAeAB8AIAAhACIAIgAjACQAIgAkACUAJQAmACcAJQAnACgAKAApACoAKAAqACsA
LAAtAC4ALAAuAC8ALwAwADEALwAxADIALwAyADMALwAzADQALwA0ADUANgAAAAIAAwAAAAUAAwAFAAcANwAIAA8AIgAlACgAOAAs
AC8AOAAvADUAOQA2AAIAOQACADoAOwADAAcABwA3AA8AIAAiACgAPAA4ADUAPQA5ADoAOwAHAA8AKwA8ADUAPgA7AA8AKAArADUA
KAA1AD8AQAA+AA8AIAAoAD8AIAA/AD0AIAA9ADoAQQBAAA8AQQAPAB8AHwAgADoAHwA6AEEADmYAADMANwDc/20A1QDEAdUAzgKb
AsQB0//E/8sA0v/VAOEAmwLS/7j/F/+D/2z+rP40/Vn+8fy//qP8GP9J/FH/dvy0/9n8JwB//XcAM/6rAO/+bwJL/VEBTf2HAdb8
qQFa/KkCZfz5Anb8OQOT/GcDvPx8A9/8jwMi/d3/twObAs4CmwLhACz/yv2SAlr9lQO3A5sCe/2bAu/+a/za/VT9jQFU/bUCVP11
/1T9rABj/nX/VP3a/VT9kP5r/JoDY/61AmP+rABM/5D+TP+aA2P+jQEAAAEAAgADAAEAAAAAAAQABQAAAAUABgAHAAUABAAHAAQA
CAAHAAgACQAKAAsADAAKAAwADQAKAA0ADgAKAA4ADwAKAA8AEAAKABAAEQAKABEAEgATABQAFQATABUAFgATABYAFwATABcAGAAT
ABgAGQATABkAGgATABoAGwATABsAHAAdAAAAAgAdAAIAHgADAAAABgADAAYAHwAgAAoAEgAhABMAHAAiAB0AHgAiAB4AAwAiAAMA
HwAiAB8ABwAJACAAEgAjACEAHAAjABwAIgAHAAkAEgAHABIAJAAkACMAIgAkACIABwAlACYAJwAlACgAKQAqACgAJQAlACsALAAt
ACUAJwAtACcALgAmACUAKQAmACkALwAqACUALAAqACwAMAAqADAAMQAxAC0ALgAxAC4AMgAyACYALwAvACoAMQAvADEAMgBxZwAA
OAA6AHP/kAB6AJAAegAOAQz9ov4C/l//Av7g/3P/4P9z/1//egBf/3oA4P/8AV//uP6i/in+Kv6F/bz91Pxe/R/8E/18/K78zfw/
/IP9mvw1/gn93P6L/XP/HP5z/yb8egAm/HoAJv4UAZH9vgEK/XMCl/wtAzv8fwOu/OEDFf0oA2D9cwK9/csBKv45AaL+egBDAqQD
QwKkAy4DegAuA3oA2gNz/9oDc/8uA1z8LgNc/EMCc/9DAgz9ywEC/pAAAv4OAXP/DgH8AeD//gKi/v4CywFz/8sB/AEOAfwBkAB6
AMsBAAABAAIAAwAEAAUABgAHAAgABgAIAAkACgAEAAMACgADAAsACgALAAwACgAMAA0ACgANAA4ACgAOAA8ACgAPABAAEAARABIA
EAASABMAEAATABQAEAAUABUAFQAWABcAFQAXABgAGAAZABoAGAAaABsAGAAbABwAGAAcAB0AGAAdAB4AGAAeAB8AGAAfACAAGAAg
ACEAGAAhACIAIwAkACUAIwAlACYAJgAnACgAJgAoACkAKQAqACsAKQArACwALQADAC4ALQAuAC8ALQAvADAAMAAAAAIALgADAAUA
LgAFAAYALgAGAAkALgAJADEACgAQABUACgAVABgACgAYACIACgAiADIACgAyADMAIwAmACkAIwApACwAIwAsADQANAAtADAANAAw
AAIANAACADUANgAuADEAMQAKADMANwAjADQANwA0ADUANgAxADMAMwA3ADUAMwA1ADYA5FMAABgAGAAY/Sb8Hv54/R7+FP8e/ib8
Hv6H/NcBh/zXAS786wIu/OsCAwCKAH0BvwN9Ab8DcwKKAHMCigDaA3b/2gN2/3MCQfxzAkH8fQF2/30BGP0DANcBFP92/wMA1wF4
/YoAAwAAAAEAAgAAAAMABAAFAAYABwAFAAcACAAJAAoACwAJAAsADAAMAA0ADgAMAA4ADwAPABAAEQAPABEAEgATAAAAAgATAAIA
FAABAAAABAABAAQABQAJAAwADwAJAA8AEgAJABIAFQAVABMAFAAWAAEABQAWAAUACAAXAAkAFQAXABUAFAAUABYACAAUAAgAFwDw
WAAAKQAnAK//+v6lAPr+pQDW/0kC+v4v/vr+LP2y/hL9Mv5x/AH9O/zL/KL8e/z+/CH8Y/2T/LH9Ev3p/Zr9D/4l/kkCJf5JArT9
RwO0/UcDogA4/Sz/Nf7W/6//1v/E/Hb9O/2iAEkC1v+nAEADpwDfA6n/3wOp/0ADkfxAA5H8bAKp/2wCqf/pARr96QEa/RcBZAMX
AWQD6QGnAOkBpwBsAsUDbALFA0ADAAABAAIAAwAEAAUAAwAFAAYABwAIAAkABwAJAAoABwAKAAsABwALAAwABwAMAA0ABwANAA4A
DwAQABEADwARABIAEwAFAAQAEwAEABQAFQAAAAIAFgAHAA4AFwATABQAFwAUABUAFwAVAAIAFwACABgABgAWAA4ABgAOAA8AEgAX
ABgAEgAYAAMAAwAGAA8AAwAPABIAGQAaABsAGQAbABwAHAAdAB4AHAAeAB8AIAAhACIAIAAiACMAIwAkACUAJgAnACgAJgAoABkA
JgAZABwAJgAcAB8AJgAfACAAIAAjACUAIAAlACYAcoIAADcAOQCg/77/nAC+/5wAzwAs/c0AL/1m/Ub97/xa/cD8dv2Y/Mb9Xfw6
/jr81f4q/FICKvzZAjz8PQNj/GQDgPygA878yQM7/eQDyv1mA+/97wIn/tYCmf28Alv9mAIz/UECFv0yAtv+MgKH/jQDh/40A7IB
DAGyAb4B2AIWAUkD5AA6A0z/OgOJ/58Dev7WAxT+LQOM/YAC5PzXARz8PAEg/rIBtf5iAlsAYgLo/7IBffzoANL8hgCg/88Az/4U
/W7+JP08/kr9LP6Q/Sv+2/4r/r7/K/7PADICvv8yAs8AAAABAAIAAwAEAAUAAwAFAAYAAwAGAAcAAwAHAAgAAwAIAAkACQAKAAsA
CQALAAwACQAMAA0ACQANAA4ACQAOAA8ACQAPABAAEAARABIAEAASABMAEAATABQAEAAUABUAEAAVABYAEAAWABcAGAAZABoAGAAa
ABsAHAAdAB4AHAAeAB8AIAAhACIAIAAiACMAIAAjACQAIAAkACUAIAAlACYAIAAmACcAIAAnACgAIAAoACkAKgAnACYAKgAmACsA
KwAsAAMALQAAAAIACQAQABcACQAXAC4ACQAuAC8ACQAvADAACQAwADEAHwAgACkAKgArAAMAAwAJADEAAwAxADIAHAAfACkAHAAp
ACoAHAAqAAMAMwADADIAMwAyABgAGwAcAAMAAwAzADQANQAzABgANQAYABsAGwADADQAGwA0AC0AGwAtAAIAGwACADYAGwA2ADUA
TGsAAFwAXABt/Kv8Iv2w/SL9Mv7O/bD9Iv2r/CL9Dv1t/NL+zv0y/oX+Dv2F/tL+dvxvACr9SgEq/cgBzP1KASr9bwAq/bIAN/6y
AGj+GQAH/x4Aav8wAKX/UwDE/40AhwAPAOIAuQAvAYIBz/8q/2IAKv9iAPj/Gfz4/xn8Kv/w/ir/0P73/CT+9/xL/pX8Zf4t/Bv/
Nfx7/1H8tP+E/M3/0/w2ACn8cwBY/N4Ax/xXAYP9pwE//s8B3v4HAgT+XgJC/d8Ci/xPAyn85wMG/ZcDRv0WA9j95AIo/pcCzf5n
AnD/0QKCAZ8CRwBrAx0AowMhAdIDTAIsA24CBgNlAm4BZQKrAbUDugDXA5cA8wJlABsCIQBYAcr/tQDN/68CTQCvAk0AegMw/HoD
MPyvAvD+rwJ2/F8CzP3IAe7+Bv1OAgMARwKCAfD+5QCD/l8Cz/8W/dv+0ACD/tAAGQBX/ZEA6v1RAYIBSgEHAMAAOP4zAXj/BwHa
/gAAAQACAAMAAQAAAAAABAAFAAYAAAACAAYAAgAHAAMAAAAFAAMABQAIAAMACAAJAAkABgAHAAkABwADAAoACwAMAA0ACwAKAAoA
DgAPABAAEQASABAAEgATABAAEwAUABAAFAAVABUAFgAXABUAFwAYABkAGgAbABkAGwAcABwAHQAeAB8AIAAhAB8AIQAiAB8AIgAj
AB8AIwAkAB8AJAAlAB8AJQAmACYAJwAoACYAKAApACYAKQAqACYAKgArACYAKwAsACwALQAuACwALgAvACwALwAwADAAMQAyADAA
MgAzADAAMwA0ADAANAA1ADAANQA2ADcAOAA5ADcAOQA6ADcAOgA7ADcAOwA8ADcAPAA9ADcAPQA+AD4APwBAAD4AQABBAD4AQQBC
AD4AQgBDAD4AQwBEAEUARgBHAEUARwBIAEgASQBKAEsACgAMAEsADABMAA0ACgAPAA0ADwAQABkAHAAeABkAHgBNAE0AHwAmACwA
MAA2ACwANgBOACwATgBPAE8ANwA+AEUASABKAEUASgBQAFEASwBMAFEATAANAFEADQAQAFIAGQBNAFIATQAmACwATwA+AEQARQBQ
AEQAUABTAEQAUwBUAFQAUQAQAFQAEAAVAFUAUgAmAFUAJgAsAEQAVAAVAEQAFQAYAFYAVQAsAD4ARAAYAD4AGABXAD4AVwBYAFkA
VgAsACwAPgBYACwAWABaACwAWgBbACwAWwBZAHV9AABRAEsABf2S/UP96v5z/BD/QPzc/QP8JP3C/Mj8cf+i/e3+IP88/uj+hP4c
/rb+X/2w/EgAFvxEACv8aP9e/X3/Xv0s/Dr+LPw6/oz/o/6S/73+Kf9r/3b/a/8D/3QAA//e/0r9Cv89/TL/WPzQAq78DwMg/OMD
kfxYA5z9mAKx/tIBTv5fAnr9iwED/7MDA/+zA+D/a//g/2v/jP8k/1wAtv42ARD+8wBa/lkAjv1RAFv+aQEb/4oCTf7mApD9kgFL
/eYBNv6OA1z94AMY/SoDwvxvApL8mwIY/O8Bn/xiARL90QDjAF39LwAf/h0AXAG4AAACYQHkAv0BIgK7AlwB0P6MARr/JgFY/7gA
8/82AfP/gQDwAoEA8AItAWgDzQCuA0QB/QOwAWUDGQLQAqACRQI3A8wB1APjANQDbv8JAgIAnwKCAD4DAAABAAIAAAACAAMAAAAD
AAQAAAAEAAUABgAHAAgABgAIAAkABgAJAAoACwAMAA0ACwANAA4ADgAPABAADgAQABEAEgATABQAFAAVABYAFwAYABkAFwAZABoA
GgAbABwAGgAcAB0AGgAdAB4AHgAfACAAIQAiACMAIQAjACQAIQAkACUAJQAmACcAJQAnACgAJQAoACkAJQApACoAKgArACwAKgAs
AC0AKgAtAC4AKgAuAC8ALwAwADEALwAxADIALwAyADMALwAzADQALwA0ADUALwA1ADYALwA2ADcANwALAA4ANwAOABEAGgAeACAA
GgAgADgAKgAvADcAKgA3ABEAKgARABIAKgASABQAKgAUABYAFwAaADgAFwA4ACEAJQAqABYAOQAXACEAIQAlABYAIQAWADkAOgA7
ADwAPAA9AD4AOgA/AEAAOgBAAEEAOgBBAEIAOgBCAEMAOgBDAEQAOgBEAEUARQBGAEcARQBHAEgARQBIAEkARQBJAEoARQBKAEsA
RQBLAEwARQBMAE0ATgA/ADoATgA6ADwAPgA6AEUAPgBFAE0ATwBOADwAPAA+AE0APABNAFAAPABQAE8AGX0AAFEASwAH/Yz9RP3l
/nL8Cf9L/AD+LPyH/QT8H/3E/MP8jP+i/Q7/Ef9Q/tL+lP4Q/sT+XP2x/0H9nwDMAJ8AUwIa/yH9cv8y/O8B4PzPAb39nwB1/Z8B
3/+9AZT+3AHX/RwC9/xXAo78egJq/McCOvwSAyf8WQM3/HoDTfyzA5f83wMK/fwDqv1FA0H+KwNK/SADM/0VAy798AJS/dICm/2I
At//2gPf/9oDzAB9AswAdwK4AqMDGgPeAtkDpgFsAy0AFAOx/zwDiAF/Ap8A3/+tAkT+lAHMAL38RgAR/D0ANfxf/2X9gP9l/Sj8
RP4o/ET+l//I/qb/8P4m/63/fv9c/1MA4f41AS/+5wB0/mUApv1WAHD+ZQEr/3sCW/7dApj9fwFM/dsBPP6HA1392QMY/SIDv/xm
Ao/8kgIX/OYBo/xXARr9wgAAAAEAAgAAAAIAAwAAAAMABAAAAAQABQAAAAUABgAHAAgACQAHAAkACgAHAAoACwAMAA0ADgAMAA8A
EAAMABAAEQARABIAEwAUABUAFgAUABYAFwAUABcAGAAUABgAGQAUABkAGgAUABoAGwAUABsAHAAcAB0AHgAcAB4AHwAcAB8AIAAc
ACAAIQAcACEAIgAcACIAIwAcACMAJAAcACQAJQAcACUAJgAnACgAKQAnACkAKgArACwALQArAC0ALgArAC4ALwAvADAADAAvAAwA
DgAvAA4AMQAMABEAEwAMABMAMgAUABwAJgAUACYAMwAUADMAJwAUACcAKgAUACoAKwArAC8AMQArADEANAANAAwAMgANADIAFAAU
ACsANAAUADQADQA1ADYANwA1ADcAOAA4ADkAOgA4ADoAOwA4ADsAPAA8AD0APgA8AD4APwA8AD8AQABAAEEAQgBDAEQARQBDAEUA
RgBDAEYARwBDAEcASABIAEkASgBIAEoASwBIAEsATABIAEwATQBIAE0ATgBIAE4ATwBIAE8AUABQADUAOAA8AEAAQgA8AEIAQwBD
AEgAUABDAFAAOABDADgAPAA5ggAATgBIABsALfwEAWL9BAH+/oACYv0EAS38BAF9/IACffyAAjb8dAM2/HQD5/8bAOf/gAL+/lL+
Sf/B/Un/wf2d/VL+nf17/U4Ap/w/ABT8NAAr/Fj/p/xl/5n8bf58/LL9RvwD/RL8m/xy/GP8yfwh/Af9m/xG/W39av1Q/nv9eP+N
/gj96P0K/RH+mvwq/in87f45/CT/TPxP/2v8cv+l/ID/9vyC/6j/0v+w/9D/fgCC/3gAgv/OAlj+zgKw/rMDo/3fA2/9zgKn/M4C
e/36Aab++gGm/pP/pP4a/ab+ZQASAYwBTgF8AnoBfwOLALcDawDRAjwA+gH7/zwBqP+iAAcAWABaAAgAogB6AN4A/AAEA6ECwAK+
A+sBjQMiAosCagKXAccCvgA5Aw8AjQN6AO4D1gCoAzEBaQOeAQAAAQACAAMAAQAAAAAABAAFAAYABwAIAAYACAAJAAoAAAACAAoA
AgALAAMAAAAFAAMABQAGAAMABgAJAAkACgALAAkACwADAAwADQAOAAwADgAPABAAEQASABAAEgATABAAEwAUABAAFAAVABAAFQAW
ABAAFgAXABcAGAAZABcAGQAaABcAGgAbABcAGwAcABcAHAAdABcAHQAeAB8AIAAhAB8AIQAiAB8AIgAjAB8AIwAkAB8AJAAlAB8A
JQAmAB8AJgAnACgAKQAqACgAKgArACsALAAtAC0ALgAvAC0ALwAwADAAMQARADAAEQAQADAAEAAyADAAMgAzABAAFwAeABAAHgA0
ADUAHwAnADUAJwAoADUAKAArAC0AMAAzADYAEAA0ADQANQArACsALQAzACsAMwA2ACsANgA0ADcAOAA5ADcAOQA6ADcAOgA7ADcA
OwA8ADcAPAA9ADcAPQA+ADcAPgA/ADcAPwBAADcAQABBADcAQQBCAEMARABFAEMARQBGAEMARgBHAEMARwBIAEMASABJAEMASQBK
AEoASwBMAEoATABNAEoATQBDAPuWAABOAEYATP8L/z4AC/8+AGf//vwR/fD9F/7w/XT+TP90/kz/F/4+ABf+PgB0/vD9Ef3w/W/9
TP9v/VT/Bf1s/7z8mv+H/N//Zfx8AE/8sAJP/C8DafxqA5D8owPz/MMDkf1UA7D98QLg/eUCdP3OAjT9tgId/f78EQDw/Qv/8P1n
/0z/Z/+8AXT+fwIP/XYAFf22AhEAvAFn/7wBC/+8ARf+SQAv/T4Ab/22Am/9EP/qAEj96gBI/V8AEP9fAG0C6gCeAOoAngBfAG0C
XwBw/bkBcP0xARD/MQEQ/7kBOgK5AZ4AuQGeADEBOgIxAeQCsQPO/LEDzvz2Aln/9gI9/KkCPfz6AB79+gAe/QECWf8BAln/SgBR
AEoAUQABApICAQKSAvoAfAP6AHwDqQJRAKkCUQD2AuQC9gJZ/6kCAAABAAIAAwAEAAUABgAHAAgABgAIAAkAAwAKAAsADAANAA4A
DAAOAA8ADAAPABAADAAQABEADAARABIAEgATABQAEgAUABUAEgAVABYAEgAWABcAFwAYABkAFwAZABoAFwAaABsAHAADAB0AHAAd
AB4AHAAeAB8AHwAAAAIAHQADAAUAHQAFAAYAHQAGAAkAHQAJACAABAADAAsABAALAAwAEgAXABsAEgAbACEAEgAhACIAIwAcAB8A
IwAfAAIAIwACACQAIwAkACUAJQAdACAAJgAEAAwADAASACIADAAiACcADAAnACgAKQAjACUAKQAlACAAKQAgACYAJgAMACgAJgAo
ACkAKgArACwAKgAsAC0ALgAvADAALgAwADEAMgAzADQAMgA0ADUANgA3ADgANgA4ADkAOgA7ADwAOgA8AD0APgA/AEAAPgBAAEEA
PgBBAEIAQgBDAEQAQgBEAEUARgBHAEgARgBIAEkARgBJAEoASwBMADoASwA6AD0ASwA9AE0ATQA+AEIATQBCAEUATQBFAEYATQBG
AEoATQBKAEsAqVwAACUAIwAB/iP8/f5Y/f3+WP79/iP8/f53/EcCd/xHAiv8TwMr/E8DOP+S/wIA1gMCANYD8gB0/PIAdPwCAGX+
AgDV/Fb+Kvzv/cj8H/1r/Yj9Af4C/vb9Zv9v/db+RwJY/RL/OP9HAlj+pQB4AqUA3QOg/90DoP94Auf9eALn/YkD5/yJA+f8kQFp
A5EBaQOJA14CiQNeAngCAAABAAIAAAADAAQABQAGAAcABQAHAAgACQAKAAsACQALAAwADAANAA4ADwAQABEADwARABIADwASABMA
EwAAAAIAAQAAAAQAAQAEAAUACQAMAA4ACQAOABQACQAUABUACQAVAA8ACQAPABMAFgABAAUAFgAFAAgAFwAJABMAFwATAAIAFwAC
ABgAGAAWAAgAGAAIABcAGQAaABsAGQAbABwAHQAeAB8AHQAfACAAHQAgACEAIQAiACMAIQAjACQAIQAkABkAIQAZABwAIQAcAB0A
95YAADwANAB9/3L+dQBy/nUA4f4g/Uz8D/5G/Q/+uf19/7n9ff9G/XUARv11ALn9D/5M/A/+ifzoAYn86AFa/OQCWvzkAp7/IP2e
/w/+cv4P/uH+ff/h/ugBuf3oAeH+6AFy/ugBRv0+/58AWf2fAFn9+f8+//n/owKfALgAnwC4APn/owL5/4f9jAGH/egAPP/oADz/
jAFxAowBuACMAbgA6ABxAugACAO0A/L8tAPy/PECff/xAmH8nQJh/LwAQv28AEL93AF9/9wBff/G/3UAxv91ANwBtgLcAbYCvACf
A7wAnwOdAnUAnQJ1APECCAPxAn3/nQIAAAEAAgADAAQABQAGAAcACAAGAAgACQADAAoACwAMAA0ADgAMAA4ADwAQAAMAEQAQABEA
EgAQABIAEwATAAAAAgARAAMABQARAAUABgARAAYACQARAAkAFAAEAAMACwAEAAsADAAPABAAEwAPABMAAgAPAAIAFQAPABUAFgAW
ABEAFAAXAAQADAAXAAwADwAPABYAFAAPABQAFwAYABkAGgAYABoAGwAcAB0AHgAcAB4AHwAgACEAIgAgACIAIwAkACUAJgAkACYA
JwAoACkAKgAoACoAKwAsAC0ALgAsAC4ALwAsAC8AMAAwADEAMgAwADIAMwA0ADUANgA0ADYANwA0ADcAOAA5ADoAKAA5ACgAKwA5
ACsAOwA7ACwAMAA7ADAAMwA7ADMANAA7ADQAOAA7ADgAOQArcwAAVQBTAOoADv/LAQ7/ywHW/y//K/wUAGr9FAA4/uoAOP7qAGr9
ywFq/csBOP4UACv8FACQ/KoCkPyqAjb8mQM2/JkDsAAv/7AAFAAO/xQA1v/qANb/qgI4/qoC1v+qAg7/qgJq/Uz+JgL//hQDRP6t
A8T9+gIR/a8DYfwrA9D8vwIo/VACqvzgASb8gAF8/CoBxvzOAJj9cgHM/ZkAnvwu/yz82P6H/H/+1Pwd/lv9m/7f/TT/Yf0u/Y/8
MP2//Lr80Pw+/IX9QfwI/mD8Wf6h/JP+HP2t/of9xf5E/s7+FP/K/hYAtv7LAJ7+QQF8/rUBdv0YAA79nP+H/Tj9ov1R/dD9AP69
/ZP92gPfAdoDwgLgAsIC4ALVA+wB1QPsAcICzwDCAs8A1QPd/9UD3f/CAur+wgLq/t8B3f/fAd3/8gDPAPIAzwDfAewB3wHsAfIA
4ALyAOAC3wEAAAEAAgADAAQABQAGAAcACAAGAAgACQADAAoACwAMAA0ADgAMAA4ADwAQAAMAEQAQABEAEgAQABIAEwATAAAAAgAR
AAMABQARAAUABgARAAYACQARAAkAFAAEAAMACwAEAAsADAAPABAAEwAPABMAAgAPAAIAFQAPABUAFgAWABEAFAAXAAQADAAXAAwA
DwAPABYAFAAPABQAFwAYABkAGgAYABoAGwAYABsAHAAYABwAHQAYAB0AHgAYAB4AHwAYAB8AIAAYACAAIQAYACEAIgAYACIAIwAY
ACMAJAAYACQAJQAmACcAKAAmACgAKQAmACkAKgAmACoAKwAsAC0ALgAsAC4ALwAsAC8AMAAsADAAMQAsADEAMgAsADIAMwAsADMA
NAA0ADUANgA0ADYANwA0ADcAOAA0ADgAOQA0ADkAOgA0ADoAGAA0ABgAJQA0ACUAOwA8ACYAKwA9ACwANAA7ADwAKwA+AD0ANAA0
ADsAKwA0ACsAPwA0AD8AQAA0AEAAPgBBAEIAQwBDAEQARQBDAEUARgBHAEgASQBHAEkASgBKAEsATABKAEwATQBNAE4ATwBNAE8A
UABRAFIAUwBRAFMAVABUAEEAQwBUAEMARgBUAEYARwBUAEcASgBKAE0AUABKAFAAUQBKAFEAVADLUwAANwA3AJb/3v+z/Ub/hP3h
/sv8xv0m/CP9nvzQ/P78cfyb/Rj9HP7S/YT+mf7V/mn/Vf+U/u7/3P0A/1j99v37/Dn+qfyF/if8rv+b/DYA4/y2ADb9QQHh/NoB
l/yCAlv8OAMr/IEDpPzaAxL9LwM3/ZECZv0AAqD9ewHk/fMBcv5ZAhP/rgLI//ECkwBFAtwAFgLSAFv/qgGhA6oBoQOgAnj/oAKL
/9kDhf7ZA3T+oAJ4/KACePyqAVn+qgH//RUAoQHe/xD9IP41/uQANf/SAPr/Pf9JAT3/qwB5/loAyP4AAAEAAgADAAQABQADAAUA
BgADAAYABwADAAcACAADAAgACQADAAkACgAKAAsADAANAA4ADwANAA8AEAANABAAEQANABEAEgANABIAEwATABQAFQATABUAFgAT
ABYAFwATABcAGAATABgAGQATABkAGgATABoAGwATABsAHAATABwAHQATAB0AHgATAB4AHwATAB8AIAATACAAIQATACEAIgATACIA
IwAkACUAJgAkACYAJwAkACcAKAAkACgAKQAkACkAKgAkACoAKwArACwALQAuAAEAAAAuAAAALwAwAAMACgAMAA0AEwAkACsALQAk
AC0AMQAkADEALgACADAACgAKAAwAEwAyACQALgAyAC4ALwAAAAIACgAAAAoAEwAjADIALwAzAAAAEwATACMALwATAC8ANAATADQA
NQATADUANgATADYAMwC2WwAAVgBSALYCuf90A0AAsQLqACoCeACNAQUANQH3ACYC9wAmAs0BuP3NAbj99wDn/vcAtP16AGT8IwDm
/F3/4v2s/9r+EAAs/f7+hPzM/r38gf4C/Q3+Sv6a/oD/Sv8k/aL9OPxZ/YH88vy8/If8iP3W/Fv+Of0o/6v94/8m/ir/D/1U/hr9
gf62/Jv+KPxO/yT8sf8s/AMAR/xQAHz8gQCq/KgA5fzGACz92gB8/d8AMv7PAJX+sQD6/oYAXv9LAML/AAAiAKb/fQBWAPcAwwCc
/yABzv5XAW/+1AHE/RsCeP29Avb8GAO//GoDNP3IA5r9OwPn/b4CSf5SAr3+9AFC/1T+tAAO/93/3f1A/xP+B/6C/yT9g/6N//D+
f/60/1L9qP8B/87/gv3h/9j9d/w2A3f8XgFv/V4Bb/1RAnICUQJyAl4BdANeAXQDNgNxADYDcQDcA23/3ANt/zYDAAABAAIAAAAC
AAMAAAADAAQABQAGAAcABQAHAAgACAAJAAoACwAMAA0ACwANAA4ACwAOAA8AEAARABIAEAASABMAEAATABQAEAAUABUAFgAXABgA
FgAYABkAFgAZABoAFgAaABsAFgAbABwAFgAcAB0AHgAfACAAHgAgACEAHgAhACIAHgAiACMAHgAjACQAHgAkACUAHgAlACYAHgAm
ACcAHgAnACgAKAApACoAKAAqACsAKAArACwAKAAsAC0AKAAtAC4AKAAuAC8AKAAvADAAMQAyADMAMQAzADQAMQA0ADUAMQA1ADYA
MQA2ADcAMQA3ADgAMQA4ADkAOQA6ADsAOQA7ADwAOQA8AD0APgAAAAQAPwALAA8APwAPAEAAQQAQABUAQgAWAB0AQwAeACgAMQA5
AD0AMQA9AD4AMQA+AAQAMQAEAAUAMQAFAAgAMQAIAAoAMQAKAD8ARABBABUARQBCAB0ARgBDACgAMAAxAD8AMAA/AEAAQABEABUA
RwBFAB0ASABGACgAMABAABUAMAAVAEcAMABHAB0ASQBIACgAKAAwAB0AKAAdAEkASgBLAEwASgBMAE0ASgBNAE4ATgBPAFAATgBQ
AFEATgBRAFIAUgBTAFQAUgBUAFUAVQBKAE4AVQBOAFIA81YAAAwADAB//FX8ef2d/Xn9uQJ5/VX8ef2r/HgCq/x4AlX8gQNV/IED
qwN//KsDeAK5AngCnf0AAAEAAgAAAAMABAAFAAYABwAFAAcACAAJAAAAAgAJAAIACgABAAAABAABAAQABQAIAAkACgAIAAoACwAL
AAEABQALAAUACAD4ZgAAPAA8AFT9IPxI/t/9SP4t/kj++vxI/k79SP4g/Ej+XfzNAV38zQEg/M0CIPzNAsz+VP3M/s0BLf7NAU79
zQHf/c0B+vx4/3sCdwB7AncAxwLJAXsCTvx7Ak78zQF4/80BeP9/AXcAfwF3AM0ByQF/AQ/9fwEP/eoAeP/qAHj/oQDh/KEA4fwJ
AHj/CQB4/7z/TPy8/0z8Df+0Aw3/tAO8/3cAvP93AAkAGQMJABkDoQB3AKEAdwDqAMMC6gDDAs0BtAPNAbQDewLDAnsCwwJcA3cA
XAN3AOADeP/gA3j/XAMm/VwDJv3HAnj/xwLJAc0ByQHHAgAAAQACAAAAAwAEAAAABQAGAAcACAAJAAcACQAKAAsAAAACAAsAAgAM
AAEAAAAEAAEABAANAAMAAAAGAAMABgAHAAoACwAMAAoADAAOAA4AAQANAA8AAwAHAA8ABwAKAAoADgANAAoADQAPABAAEQASABMA
FAAVABMAFQAWABMAFgAXABcAGAAZABoAGwAcABoAHAAdABoAHQAeAB4AHwAgAB4AIAAhACIAIwAkACIAJAAlACUAJgAnACgAKQAq
ACgAKgArACwALQAuAC4ALwAwAC4AMAAxADEAMgAzADMANAA1ADMANQA2ADYANwA4ADYAOAA5ADkAEAASABMAFwAZABMAGQA6ACIA
JQAnACIAJwAoACIAKAArACIAKwAsADMANgA5ADMAOQASADMAEgA7ACEAIgAsADEAMwA7ADEAOwATADEAEwA6ADEAOgAaAB4AIQAs
AB4ALAAuAC4AMQAaAC4AGgAeAH1pAABIAEYAY/65/0z/uwFM/0gCTP94AEz/BgGnAHgAff+5/33/Lv9W/C7/VvxU/q/+VP7Q/Eb9
HvwK/Xj8pfzI/Db8g/2F/Dn+6vzk/mD9ff/k/X3/J/x9ACf8fQDg/RoBYv3HAfH8fgKR/DgDR/yGA7X84gMb/S4DVP19Ap392AHz
/UkBVP6qA1T+qgMu/30ALv99ALn/mgG5/5oBsgCEAiIAQQOX/94DVAAoA88A9wF4AZoBDQGaARECQAKkAdECHgKhA+4CyQJwAzwC
zQKaATMCmgEHA1kABwOhALkDh//ZA1v/BwNj/gcDpwBIAqcABgF+/ZP9pwC7ASD+7v0a/mUBJPxhAKL8kf9d/pkA0v2kAvb8VwNI
/MYCA/0jAo/9fgFI/iACAAABAAIAAAADAAQABQADAAAABQAAAAYABQAGAAcABwAIAAkABwAJAAoACwAMAA0ACwANAA4ACwAOAA8A
CwAPABAACwAQABEACwARABIAEgATABQAEgAUABUAFQAWABcAFQAXABgAFQAYABkAFQAZABoAFQAaABsAFQAbABwAFQAcAB0AFQAd
AB4AFQAeAB8AHwAgACEAHwAhACIAIwAkACUAJgAnACgAJgAoACkAJgApACoAJgAqACsALAAtAC4ALAAuAC8ALAAvADAALAAwADEA
LAAxADIAMgAzADQANAA1ADYANAA2ADcANwA4AAAANwAAAAIANwACADkAAQAAAAQAAQAEADoAOwALABIAEgAVAB8AEgAfACIAEgAi
ACMAJQAmACsALAAyADQALAA0ADcALAA3ADkALAA5ADwAPAABADoAPQA7ABIAIwAlACsAIwArACwALAA8ADoALAA6AAUACgA9ABIA
CgASACMAIwAsAAUAIwAFAAcAIwAHAAoAPgA/AEAAPgBAAEEAQgBDAEQAQgBEAEUAQgBFAEYAQgBGAEcAw18AADYALgBd/5D9Xf96
AVf+egFY/lL9dP7A/J3+f/y6/mb8B/9F/HD/NvwDATT8dAE//KIBTvzrAYD8IALQ/EQCRP1iAjr+0wFx/ncBqP5qAd79VQFm/T4B
OP0IARz9Zf9E/bn/G/2G/yL9qf2K/9L9sgDd/OUAwvwVAJf8UP9Z/J3+B/wG/vL8ff0w/e79eP2y/vwCfgB7AjcBlAHFAA4CCQB4
Aj3/yQJ1/vsCw/36A0H+wgP0/msDuP+AACIDAf/MA13+CQMe/7YC3v9TAo4A6AEdAYABwgFdAjEBvgIAAAEAAgAAAAIAAwAAAAMA
BAAAAAQABQAAAAUABgAAAAYABwAAAAcACAAIAAkACgAIAAoACwAIAAsADAAIAAwADQAIAA0ADgAOAA8AEAAOABAAEQAOABEAEgAO
ABIAEwAOABMAFAAOABQAFQAWAAAACAAIAA4AFQAIABUAFwAIABcAGAAIABgAFgAZABoAGwAZABsAHAAZABwAHQAZAB0AHgAZAB4A
HwAZAB8AIAAZACAAIQAZACEAIgAjACQAJQAjACUAJgAjACYAJwAjACcAKAAjACgAKQAjACkAKgAjACoAKwAjACsALAAtAC4ALwAt
AC8AMAAtADAAMQAtADEAMgAtADIAMwAtADMANAAtADQANQAdYAAAQgA+ADD/hP0w/+n+Mv7p/jT+W/1B/gP9YP7B/Hf+p/yU/pL8
4f51/Ez/aPzrAGb8TgFt/JsBhfzVAbH8/wH3/BwCWv0vAt79ogEN/kwBPP41AYf9JAFl/T//Xf0MAVP9bP9N/dYAS/1//YX97/3L
/gr9Hf+v/Bj+cvyf/S38Nv0Q/bj8fAP8/b0CLP/dAc3+egLA/bYCOv3dAsX80wMu/Xr/DwJtAA8CbQDCAv/8sv/t/Y0A7f1DAXr/
QwF6/40AbQCNAG0AQwHwAY0Al/+y/wL/KP/q/5T+ngD5/VABpv6jADL/zP+y///8mgPt/Q8C7f3CAnr/wgLwAUMB5wKy/+cCmgPw
AcIC8AEPAgAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAABQAGAAAABgAHAAAABwAIAAAACAAJAAkACgALAAkACwAMAAkADAANAAkA
DQAOAAkADgAPAAkADwAQABEAEgATABEAEwAUABUAAAAJABAAEQAUABAAFAAWABcAFQAJAAkAEAAWAAkAFgAYAAkAGAAXABkAGgAb
ABkAGwAcABkAHAAdABkAHQAeABkAHgAfACAAIQAiACAAIgAjACAAIwAkACAAJAAlACAAJQAmACcAKAApACoAKwAsAC0ALgAvAC0A
LwAwADEAKwAqADEAKgAyADIAMwA0ADIANAA1ADIANQA2ADIANgA3ADIANwA4ADkAKgA6ADkAOgA7ADkAOwA8ADwAJwApADoAKgAs
ADoALAAtADoALQAwADoAMAA9ADEAMgA4ADEAOAA+ADEAPgA/AD8AOQA8AD8APAApAD8AKQBAAD8AQABBAEEAOgA9AD0AMQA/AD0A
PwBBADB9AABDAEMAOv2M/Xb95P6k/Aj/ffwA/l78h/03/B/99vzC/EsBawAnAmsAJwJQAt4CawCfAGsAvv/g/3L/jQAU/zcBXf7n
AJ7+awDd/VwAo/5oAV3/egKN/t0Cyv2CAYH93wFu/ocDj/3ZA0v9JAP0/GkCwfyYAkr86wHs/EIBTP3FAPL8TABG/EEAafxi/5j9
hP+Y/Sf8dv4n/Hb+m//w/qj/Gv8f/77/bf++/4z9nwCZ/Z8Ahv9LAYb/SwGZ/ScCmf0nAob/3gKZ/YX/Sv44/xH/ff7S/tL+2f37
/jb9vv95/b7/QvyfAEL8nwC0/N4CtPzeAlX8yQNV/MkDOQOfAFACSwFQAt4Chv++/zkD3gJQAgAAAQACAAAAAgADAAAAAwAEAAAA
BAAFAAAABQAGAAcACAAJAAoACwAMAAwADQAOAAwADgAPAAwADwAQAAwAEAARABEAEgATABEAEwAUABEAFAAVABEAFQAWABYAFwAY
ABYAGAAZABYAGQAaABYAGgAbABYAGwAcABYAHAAdABYAHQAeAB8AIAAhAB8AIQAiACIAIwAkACIAJAAlACYAJwAoACkAKgArACwA
LQAuACwALgAvADAAKgApACkAMQAyACkAMgAzACkAMwA0ACkANAA1ACkANQA2ADYANwA4ADYAOAA5ADYAOQA6ADoAOwA8ADoAPAA9
AAwACwA+AD8ABwAJABEAFgAeABEAHgAfABEAHwAiABEAIgAlABEAJQAmABEAJgAoACgAKQArADAAKQA2ADAANgA6ADAAOgA9AAwA
EQAoAAwAKAArAAwAKwAsAAwALAAvAAwALwBAAEAAMAA9AEEADAA+AEEAPgA/AEEAPwAJAEEACQBCAAoADABAAAoAQAA9AD0AQQBC
AD0AQgAKAPScAABKAEQAEv/o/F7/sP1z/wb+sP5B/pL+0f1m/mj9Kf4L/dz9vvyQ/kn8zP6C/GwAOf1DABL+jP/v/av/Mv2y/4b8
dACr/IABDP1BAeX9IgEu/oAAAP62AGf91ADY/FACzf0AAlL+ZwEZ/qkBo/3UATL9dgJz/R3/a/4GABoCBgBpAgYAMAEGAIQBNwLl
/IAB6vynAYv8uQEl/I0CKfzOAjb8BwNT/DADgvxFA7T8aQOZ/YEDLv8GAHz/twN8/7cDOwAGADsAWgEYA64BvAOEANsDUgAYAx3/
GAMaAmkCGgKEAWEC+fwaAhoCgAJi/ZYCa/4GAC7/BQMYAxoCMAEGAIQABQOEAEn8tP0n/Un/J/0vAs/9Sf8n/bT9J/1g/kn8GAPP
/S8CsP5g/rD+GAMAAAEAAgAAAAIAAwAAAAMABAAAAAQABQAAAAUABgAAAAYABwAAAAcACAAAAAgACQAKAAsADAAKAAwADQAKAA0A
DgAKAA4ADwAQABEAEgAQABIAEwAQABMAFAAQABQAFQAWABcAGAAWABgAGQAWABkAGgAWABoAGwAcAB0AHgAcAB8AIAAhACIAIwAh
ACMAJAAhACQAJQAhACUAJgAhACYAJwAhACcAKAAhACgAKQApACoAKwAsAC0ALgAsAC4ALwAwADEAMgAwADIAMwA0ABwAHgA0AB4A
NQAdABwAIAAdACAANgA3ACEAKQA3ACkAKwAzADQANQA4AB0ANgA5ADcAKwAwADMANQA6ADkAKwA6ACsAOwA8ADAANQA8ADUAOAA8
ADgANgA8ADYAPQAcADoAOwAcADsALAAcACwALwAcAC8APgA/ADwAPQA/AD0AHwAfABwAPgAfAD4APwBAAEEAQgBDAEEAQABAAEQA
RQBGAEAAQgBGAEIARwBDAEAARQBDAEUASABDAEgASQBJAEYARwBJAEcAQwB0ZgAAPQA/AGr/JfxRABP/UQB4/1EACP5RAG3+UQAl
/FEAZP1XAvH8fwHv/MABJ/yIAi78AANR/BwDZfw4A478RwPD/Gr/KgBiAnj/YgJt/mICZP1iAgb9SwMqAGICE/9iAgj+TvwE/Rz9
5wAc/WkCHP2K/hz9DwDM/Yr+HP0E/Rz9rv1O/EYDzP1pAsz9DwCc/q79nP5GA8z95wCCA40CggNAA8kBQAPJAdsD0wDbA9MAQAMn
/0ADJ/+NAtMAjQLTADkCW/85Alv/kQHTAJEB0wA3AfL+NwHy/oIAsgOCALIDNwHJATcByQGRAVgDkQFYAzkCyQE5AskBjQIAAAEA
AgAAAAMABAAAAAUABgAHAAgACQAHAAkACgAHAAoACwAHAAsADAAHAAwADQAHAA0ADgAPAAAAAgAPAAIAEAABAAAABAABAAQAEQAD
AAAABgADAAYAEgATAAcADgATAA4AFAAUAA8AEAAUABAAFQAVAAEAEQAWAAMAEgASABMAFAAUABUAEQAUABEAFgAUABYAEgAXABgA
GQAXABoAGwAcABoAFwAXAB0AHgAfABcAGQAfABkAIAAYABcAGwAYABsAIQAcABcAHgAcAB4AIgAcACIAIwAjAB8AIAAjACAAJAAk
ABgAIQAhABwAIwAhACMAJAAlACYAJwAnACgAKQAnACkAKgAqACsALAAqACwALQAuAC8AMAAuADAAMQAyADMANAAyADQANQA1ADYA
NwA4ADkAOgA4ADoAOwA8ACUAJwA8ACcAKgA8ACoALQA8AC0ALgA8AC4AMQA8ADEAMgAyADUANwAyADcAOAAyADgAOwAyADsAPABx
igAAOQAxAH/8M/xT/Uz9U/07/jL+TP1T/TP8U/2E/H/8A/8y/jv+Cv+E/Ar/A/8A/y0AhvwtAIb8bv8A/27/wf8w/LAAeP2wAKD+
jwJ4/bAAMPywAJf8jwKX/I8COfyJAzn8iQOB/xoClgDfA5YA3wOGARoChgEaAqcCpgMAA/YC0AM5Ap4DWgFzA3X/NgOf/84Cu/9i
AhcBhAIXAYYBVP+GAVT/lgAXAZYAwf+B/48CoP4XAYH/GgKB/4b8UwGG/JQAAP+UAAD/UwFD/4ICIfyCAiH8ugFD/7oBAP+jA5L8
owOS/OYCAP/mAgAAAQACAAMAAQAAAAAABAAFAAYAAAACAAYAAgAHAAMAAAAFAAMABQAIAAMACAAJAAkABgAHAAkABwADAAoACwAM
AAoADAANAA4ADwAQABEADwAOAA4AEgATABQAFQAWABQAFgAXABgAGQAaABgAGgAbABwAHQAeABwAHgAfABwAHwAgABwAIAAhABwA
IQAiABwAIgAjABwAIwAkABwAJAAlACUAJgAnACUAJwAoACkADgAQACkAEAAqABEADgATABEAEwAUABEAFAAXABsAHAAlABsAJQAo
ABsAKAArACsAKQAqACoAEQAXACoAFwAsABgAGwArACsAKgAsACsALAAYAC0ALgAvAC0ALwAwADEAMgAzADEAMwA0ADUANgA3ADUA
NwA4AJ6KAAA8ADIAf/xG/FP9X/1T/U7+Hf5f/VP9RvxT/Zf8f/wW/x3+Tv7z/pf88/4W/73/Q/yqAHb9qgB4/mMCdv2qAEP8qgCV
/GMClfxjAkz8WQNM/FkDWf+9/1n/YwJ4/uT+QACG/EAAhvyB/+T+gf/k/mYBhvxmAYb8pwDk/qcAKAClABwBpQBBAXsBOQKlACb/
pQAm/8j/3wPI/98DpQArA6UAKwNRAmMBUQJ6AeYClAPmApQDvQNx/70Dcf/mAoQA5gJvAFECk/9RApP/ewFOAHsBOQJ7ATD/lAIh
/JQCIfzNATD/zQHn/rYDkvy2A5L8+QLn/vkCAAABAAIAAwABAAAAAAAEAAUABgAAAAIABgACAAcAAwAAAAUAAwAFAAgAAwAIAAkA
CQAGAAcACQAHAAMACgALAAwADQALAAoACgAOAA8AEAARABIAEAASABMAFAAKAAwAFAAMABUADQAKAA8ADQAPABAADQAQABMAEwAU
ABUAEwAVAA0AFgAXABgAFgAYABkAGgAbABwAGgAcAB0AHgAfACAAIQAiACMAIQAjACQAJAAlACYAJgAnACgAKQAqACsAKQArACwA
LAAtAC4ALwAwADEALwAxADIAMgAeACAAMwAhACQAMwAkACYAMwAmACgAKAApACwAKAAsAC4AKAAuAC8AKAAvADIAKAAyACAAKAAg
ADMANAA1ADYANAA2ADcAOAA5ADoAOAA6ADsA22sAADEALwDk/kD/OPzq/lr89v3k/kr+5v5w/ff+/Pwc/6f8OP+G/IL/WPwsADn8
RgI3/L4CQPwaA178XgOT/I8D4/yxA1D9yAPd/UgDBf7SAkL+swJ5/ZwCUf1mAjP96/9s/ocD5P5lA9H/6/9i/+v/TQAHA7oA4wKl
Aev/QAHr/zYCZQGRArkC/gLnAckDvwBmA1v/DgPW/cQCSfyKAnb8HgKU/KsB5P4EAuT+HAF9/MsAofzX/+T+JwA4ADP9FAA+/f3/
Uf3s/5v9AAABAAIAAAACAAMAAAADAAQAAAAEAAUAAAAFAAYAAAAGAAcAAAAHAAgAAAAIAAkACQAKAAsACQALAAwACQAMAA0ACQAN
AA4ACQAOAA8ADwAQABEADwARABIADwASABMADwATABQADwAUABUAFgAXABgAFgAYABkAGgAbABwAGgAcAB0AHgAfACAAHgAgACEA
HgAhACIAHgAiACMAHgAjACQAHgAkACUAHgAlACYAHgAmACcAHgAnACgAHgAoACkAKQAqACsAKQArACwALAAAAAkACQAPABUACQAV
AC0ACQAtAC4ACQAuAC8ACQAvADAAHQAeACkAHQApACwALAAJADAALAAwABYALAAWABkALAAZABoALAAaAB0ACFQAACQAJABm/Sb8
Xv5S/V7+q/5e/ib8Xv50/J4BdPyeASb8ogIm/KICh/9m/Yf/ngGr/p4BUv0M/OoAVP44AUD/DAL2/+QCswAMAqYBOAFk/IcAq/we
APH97ADx/VkADQJZAA0C7ACuAoAAUAMjAJwDmQD0AwYB+QKCAQgCKgIrAfQCbQDaA2f/2gMV/YYBB/5DAtL+EAMAAAEAAgAAAAMA
BAAFAAYABwAFAAcACAAJAAAAAgAJAAIACgABAAAABAABAAQABQAIAAkACgAIAAoACwALAAEABQALAAUACAAMAA0ADgAMAA4ADwAP
ABAAEQARAA0ADAASABMAFAAUABUAFgAUABYAFwAXABgAGQAXABkAGgAXABoAGwAXABsAHAAXABwAHQAXAB0AHgAXAB4AHwAXAB8A
IAAhAAwADwAMABIAFAAiACEADwARAAwAFAARABQAFwARABcAIAAjACIADwAPABEAIAAPACAAIwAAigAAHAAUAG79WPxj/nD9Y/4v
/mP+WPxj/qL8kAGi/JABX/yWAl/8lgIB/279Af+QAS/+kAFw/Y/9KQCP/WT/cwJk/3MCKQCP/U8Bj/2KAHMCigBzAk8BvQOEAkP8
hAJD/K4BvQOuAU0CqAO3/agDt/3gAk0C4AIAAAEAAgAAAAMABAAFAAYABwAFAAcACAAJAAAAAgAJAAIACgABAAAABAABAAQABQAI
AAkACgAIAAoACwALAAEABQALAAUACAAMAA0ADgAMAA4ADwAQABEAEgAQABIAEwAUABUAFgAUABYAFwAYABkAGgAYABoAGwD6WwAA
LAAqAAz+oP5i/Tn+B/6A/X7+zPxp/2H9Dv/j/Vz+oP6pABv9iv8e/b7/ovze/yT8CAEx/HQBTPyvAW/81AGg/OsB/vzuAaD+kgOg
/pIDkP/uAZD/7gFRAMADUQDAA0ABegBAAXoACAIiAwgCIgP3AnoA9wJ6ANwDcf/cA3H/9wL5/PcC+fwIAnH/CAJx/0ABQPxAAUD8
UQDnAFEA5wCQ/3P8kP9z/KD+5wCg/uAAJ/3nAEL9AAABAAIAAAACAAMAAAADAAQAAAAEAAUAAAAFAAYABwAIAAkABwAJAAoABwAK
AAsABwALAAwABwAMAA0ABwANAA4ABwAOAA8AEAARABIAEAASABMAFAAVABYAFAAWABcAGAAZABoAGAAaABsAGwAcAB0AGwAdAB4A
HgAfACAAHgAgACEAIgAjACQAIgAkACUAJgAnACgAJgAoAAAAJgAAAAYAJgAGACkAKgAHAA8AKgAPABAAKgAQABMAKgATABQAGAAb
AB4AGAAeACEAGAAhACIAKwAqABQAFwAYACIAFwAiACUAKQArABQAFAAXACUAFAAlACYAFAAmACkAMFcAAEcAQwBLADYBSwD5Alv/
+QJb/88Ai/53AOj+mP9b/8r/Xf9k/Xr/yPyn/4T8xv9r/Oz/WPxMAED8xgI7/CYDTfxNA178jAOQ/LkD2vzYA0H97QPG/XkD6/0Q
AyD+8QJi/dsCO/28AiT9dwIa/fkAfQD5APr95AH6/eQB5ABwAh///wEi/x0C0P40Ak7+ywJY/i4DfP5kA7n+eQMF/4UD3f+KA/8B
kwMpAuQCaAKOAi4C5AHkAeQBxQP5AMUD+QB/AcAAGv1+ACP9WwA+/UsAjP1LADEAggIn/5sCMgGOAjz/JP2e/hP8Nf54/Dn9C/9y
/tP+Uf8P/v/+D/7uAOb+7gDm/t4BD/7eAQ/+qAMk/agDJP3eAS783gEu/O4AJP3uAAAAAQACAAAAAgADAAMABAAFAAMABQAGAAMA
BgAHAAMABwAIAAMACAAJAAMACQAKAAMACgALAAMACwAMAAwADQAOAAwADgAPAAwADwAQAAwAEAARAAwAEQASABIAEwAUABIAFAAV
ABIAFQAWABIAFgAXABIAFwAYABIAGAAZABoAGwAcABoAHAAdAB4AHwAgAB4AIAAhAB4AIQAiAB4AIgAjAB4AIwAkAB4AJAAlACUA
JgAnACcAKAApACcAKQAqACcAKgArACsALAAtACsALQAuAC4AAAADAAwAEgAZAAwAGQAvAAwALwAwAAwAMAAxAAwAMQAyADMAGgAd
ADQAHgAlACcAKwAuACcALgADAAMADAAyAAMAMgAzAAMAMwAdAAMAHQA1ADYANAAlADYAJQAnACcAAwA1ACcANQA2ADcAOAA5ADcA
OQA6ADoAOwA8AD0APgA/AD0APwBAAEAAQQBCAEAAQgBDAEMARABFAEMARQBGADcAOgA8ADcAPAA9ADcAPQBAAEAAQwBGAEAARgA3
AEyIAAAqACIAwAItAOEDLQDhAxwBUP8cAVD/LQC9AS0AlAEo/WEALP2QAKz8rgAs/H0BMfz+AUD8YAJg/JICiPyvAsH8vwIq/bsB
Pf2uAS79c/50AFT/tgFk/hIC7v1gAV/9tADB/BoAH/ya/8v8wP53/Vv/d/0k/HP+JPxa/q4CCP93AxX+3AO4/WgDQf3uArz8ewI2
/BsCwvxLAcT9GwKq/3MCqwNzAqsDZAOq/2QDAAABAAIAAAACAAMAAwAEAAUABgAHAAgABgAIAAkABgAJAAoABgAKAAsABgALAAwA
BgAMAA0ABgANAA4ABgAOAA8AAAADAAUAAAAFABAAEQAGAA8ADwAAABAADwAQABEAEgATABQAEgAUABUAEgAVABYAEgAWABcAEgAX
ABgAEgAYABkAEgAZABoAEgAaABsAEgAbABwAHQAeAB8AHQAfACAAHQAgACEAHQAhACIAHQAiACMAHQAjACQAHQAkACUAJgAnACgA
JgAoACkAQmYAADkANwDNABX+IgDe/lr/a/7n/7j9SgAI/SQBiP16Ax4CegP4AtYB+ALWAdkD3wDZA98A+AJH//gCR/8eAt8AHgLf
AGUBAv9lAQL/iADnAYgA5wHW/wb/1v8G//r+5wH6/sUBDv3DABL99ACd/BMBJ/zCASv8MAI6/IcCWfy0An/80AKy/N0C9vzfAvr+
qQP6/qkD1v/fAtb/3wKIALcDiAC3A2UB1gFlAdYBHgLjAR39Sfz//DL9AgEy/XYCMv2b/jL9JgDz/Zv+Mv3//DL9uv1J/FcD8/12
AvP9JgDc/rr93P5XA/P9AgEAAAEAAgAAAAIAAwAAAAMABAAAAAQABQAGAAcACAAIAAkACgAIAAoACwALAAwADQALAA0ADgAPABAA
EQAPABEAEgATABQAFQATABUAFgAXABgAGQAXABkAGgAXABoAGwAXABsAHAAXABwAHQAXAB0AHgAXAB4AHwAXAB8AIAAhACIAIwAh
ACMAJAAlACYAJwAlACcAKAApAAYACAApAAgACwApAAsADgApAA4ADwAqABcAIAAqACAAIQAqACEAJAAqACQAJQAoACkADwAoAA8A
EgAWACoAJQAlACgAEgAlABIAEwAlABMAFgArACwALQArAC4ALwAwAC4AKwArADEAMgAzACsALQAzAC0ANAAsACsALwAsAC8ANQAw
ACsAMgAwADIANgAwADYANwA3ADMANAA3ADQAOAA4ACwANQA1ADAANwA1ADcAOABzfAAALQAnAIMAyQCDANoDdP/aA3T/yQBM/MkA
TPzK/8j+yv/W/L39Ffw//Xj82fzQ/Gv8iP31/Dr+mv3g/lb+dP8i/3T/JvyDACb8gwAp/xsBX/7CAaT9cwL+/CoDdPyFA+n86wNQ
/SwDzP1xAmT+xgES/zQByv+uA8r/rgPJADn+Df+Q/Vr+oALRAWsDEgNRAoAD0QFwAjgBdQEUAhIBUv5XApP9dQOu/BIDTP0TAor9
lAGz/SUBrf6UAQAAAQACAAAAAgADAAMABAAFAAMABQAGAAcACAAJAAcACQAKAAcACgALAAcACwAMAAcADAANAAcADQAOAA4ADwAQ
AA4AEAARABEAEgATABEAEwAUABEAFAAVABEAFQAWABEAFgAXABEAFwAYABEAGAAZABEAGQAaABEAGgAbABsAHAAdABsAHQAAABsA
AAADABsAAwAGABsABgAeAB8ABwAOAA4AEQAbAA4AGwAeAA4AHgAfACAAIQAiACAAIgAjACAAIwAkACAAJAAlACYAJwAoACYAKAAp
ACYAKQAqACYAKgArACYAKwAsADt1AAAoACgAfQJo/HEDaPxxAyYCfQImAn0Cz/2F/c/9hf0mAo/8JgKP/GT8hf1k/IX94Px9AuD8
i/+IAGQAiABkADsBCf5J/tf+F//X/sn/i//J/4v/F/9kABf/ZADJ/xoBF//zAUn+8wEHAncAsQKyA7ECsgOcA078nANO/LECeP+x
Agn+BwLX/ogA1/47AYv/OwEaAcn/eP8HAhoBOwEaAYgAdwAHAgAAAQACAAIAAwAEAAUABgAHAAUABwAIAAgACQAKAAsAAAACAAsA
AgAEAAsABAAFAAUACAAKAAUACgALAAwADQAOAA8AEAARABIAEwAUABIAFAAVABYAEAAPABYADwAXABYAFwAYABkAGgAbABkAGwAc
ABwAHQAeAB8ADwAgAB8AIAAhAB8AIQAiACIADAAOACAADwARACAAEQASACAAEgAVACAAFQAjACMAFgAYABkAHAAeABkAHgAkACQA
HwAiACQAIgAOACQADgAlACYAIAAjACYAIwAYACcAGQAkACcAJAAlACUAJgAYACUAGAAnAF6AAAA/AEYAcv6W/U7/gf9O/9X/Tv+c
/k7/9v5O/6L93/2N/er90vyYAAf9mACJ/HsBifx7AdX/+QHV//kBgQD2/YEA9v3V/3L+1f+YAPb+Tv8R/pgAt/2YANX/mACB/5gA
Ef6YAJz+h/xO/Hz9mwJ8/QIDfP2MAXz9+QF8/U78fP3cAIf8sgPI/gIDyP75AbP/3ACz/7IDyP6bAsj+jAE8ANUAKwGbAisBAgMr
AYgBKwH5AYICiAGCAtUAYQJM/YQBTv2yAdP8zQFW/JECXfzcAmv8GwOE/DsDnPxeA8r8cQMH/XkDVP08ALIDggICA4IC+QF5AlX9
eQOyA4ICmwKBAmf9AAABAAIAAAADAAQABQAGAAcABQAHAAgACAAJAAoACAAKAAsACwAMAA0ACwANAA4ADgAPABAAEAAAAAIAAQAA
AAQAAQAEABEAAAAFABIAEwAFAAgAEwAIAAsADgAQAAIADgACABQAFQABABEAAwAAABIAAwASABYAFgATAAsACwAOABQACwAUABUA
CwAVABEACwARABcAFwADABYAFwAWAAsAGAAZABoAGAAbABwAGAAdAB4AHwAYABoAHwAaACAAGQAYABwAGQAcACEAGwAYAB4AGwAe
ACIAIwAfACAAIwAgACQAJAAZACEAJQAbACIAJQAiACMAIwAkACEAIwAhACUAJgAnACgAJgApACoAKwApACYAKwAmACwALQAuAC8A
LQAvADAALQAwADEALQAxADIALQAyADMALQAzADQALQA0ADUALQA1ADYALQA2ADcAOAAmACgAOAAoADkAJwAmACoAJwAqADoAOwAt
ADcAPAA4ADkAPAA5AD0APQAnADoAPgA7ADcAPgA3ADwAPAA9ADoAPAA6ACsAPAArACwAPAAsAD4A9lwAADIANAAi/Uf+HP4oAhz+
iwIc/iYBHP6PAU79U/1O/RX+afwV/mn8OvxO/Tr8Tv2W/AgBlvwIARf+HgAX/h4AU/0t/1P91AHz/BwB+/xHAZL8WQEj/FMCKfyT
Aj38ywJk/PoCr/wYAx39OQME/k0D/P4c/mL/lwNi/5cDGwAc/hsADgA5A1MAxgMn/90DAf85AyL9OQNeAYsCXgGPAUb+U/0t/0f+
CAII/V4BKAJG/kf+LAJn/UsCR/4c/vz+WgI5A14BJgFaAnoAHP56AAAAAQACAAAAAwAEAAUABgAHAAUABwAIAAgACQAKAAsADAAN
AAsADQAOAAsADgAPABAAEQASABAAEgATABAAEwAUABAAFAAVABAAFQAWABAAFgAXABAAFwAYABgAGQAaABsAHAAdABsAHQAeAB8A
IAAhAB8AIQAiACMAAAACACMAAgAkAAEAAAAEAAEABAAlACYABQAIACYACAAKACYACgALACYACwAPACYADwAnACgAEAAYACgAGAAa
ACIAIwAkACkAAQAlACoAJgAnACsAKAAaAB8AIgAkACwAKwAaACwAGgAtAC4AHwAkAC4AJAApAC4AKQAlAC4AJQAvACcALAAtADAA
LgAvADAALwADACoAJwAtADEAMAADADEAAwAAAAAAKgAtAAAALQAbAAAAGwAeAAAAHgAxAG9uAABLAEcAI/2D/kH82Pwk/UP8GP5G
/rP+wv0h/x/+if+N/tz+Rf1o/vL8Ev9Y/Jn/yfwcAFD9lADp/f0Ajf58AAz9EACs/MYAKPw/AaH8rgEz/RAC2f1iAo3+UAIA/a0B
Bf3WAZz86AEq/JACLvz2AkP8PgN6/G0D4/yPA639VQCx/9wDsf/cA3sAbv57AG7+sf9X/7H/KP5u/lv+5v6W/X3/Sf+n/d0Af/18
Ah79sANP/xoAT//P/gH/AwCN/q3/Fv4yAQH+nQKg/XcBjf60Ao3+lP06Aaz8owEk/OQA6fyAAIn9EAAa/uIAJ//PABIAjAISAO0C
EgCBARIA5AFHAoEBPgPPAD4DnwMn/58DRwLtAkcC5AFHAowCBv5oAx792AOR/BsDWP2yAvj9PAKL/gwDAAABAAIAAAACAAMAAwAE
AAUAAwAFAAYABwAIAAkABwAJAAoABwAKAAsABwALAAwABwAMAA0ADgAPABAADgAQABEADgARABIADgASABMADgATABQAFQAWABcA
FQAXABgAFQAYABkAFQAZABoAFQAaABsAFQAbABwAFQAcAB0AHgAfACAAHgAgACEAIQAiACMAJAAlACYAJAAmAAAAJAAAAAMAJAAD
AAYAJwAHAA0AKAAOABQAKQAVAB0AKQAdACoAKwAeACEAKwAhACMAKwAjACwAKwAsACQAKwAkAAYAKwAGAC0ALgAnAA0ALwAoABQA
MAApACoAKgArAC0ALQAuAA0AMQAvABQAMgAwACoAKgAtAA0AKgANADEAKgAxABQAKgAUADIAMwA0ADUAMwA1ADYAMwA2ADcAMwA3
ADgAOQA6ADsAOQA8AD0APgA8ADkAPgA5AD8APgA/AEAAQQA5ADsAQQA7AEIAOgA5AD0AOgA9AEMAQwA+AEAAQABBAEIAQABCAEQA
RAA6AEMARABDAEAARQBGAEcARQBHAEgARQBIAEkARQBJAEoAe3YAAEQAQgCV/sv+n/0E/voABP6NABv9wwAO/Sb/Dv14/yX9UP+R
/RX/BP6E/gT+Gf7o/VH+ff15/g79e/wO/Xv8PvySAz78kgMO/YABDv36AfP9rAEE/mcCBP5nAk4An/1OAJX+hv9jAYb/YwHL/qgC
ZwG5Az8CAQPCAhUC5wGzAVIC0gIvAxMCtQNBAe4C0gDCA/r/fwN7AH4CHAGXAf7+lwGE/1kC7f8zA0f/hwMd/3wD9fx8A/X8sQKj
/rECCP7jAZf9PAIZ/Y0CkPwCAgf9rQFx/VIBwvzXAAz8eABe/CEAo/zB/5z9UgAR/qsAgP4PAYD+xQCJAcUAiQEeAVwCagDQAh4A
TAPe/5kDTgD0A7AARwMAAQAAAQACAAIAAwAEAAUABgAHAAUABwAIAAUACAAJAAUACQAKAAUACgALAAUACwAMAAwADQAOAAwADgAP
AA8AEAARABEAEgATABMAFAAVABYAAQAAABYAAAAXABYAFwAYABkAAAACABkAAgAEAAUADAAPABUAFgAYABUAGAAZABUAGQAEAAQA
BQAPAAQADwARAAQAEQATAAQAEwAVABoAGwAcABoAHAAdAB4AHwAgAB4AIAAhACEAIgAjACEAIwAkACEAJAAlACYAJwAoACYAKAAp
ACYAKQAqACoAKwAsACoALAAtAC4ALwAwAC4AMAAxAC4AMQAyAC4AMgAzADQANQA2ADQANgA3ADQANwA4ADQAOAA5ADQAOQA6ADoA
OwA8ADoAPAA9AD0APgA/AD0APwBAAD0AQABBAD0AQQBCAD0AQgBDAD0AQwAaAD0AGgAdAD0AHQAeAD0AHgAhAD0AIQAlAD0AJQAm
ACYAKgAtACYALQAuACYALgAzACYAMwA0ACYANAA6ACYAOgA9ALKPAABSAFIAIAHl/eAAJf7i/yX+JwC7/XcAXv1Q/iX9pv0W/cL9
R/ylAJv8oQA0/SYB0vzEAYX8fAJM/E8DJfyPA5X83AP5/PcCF/00Akv9dwPF/QYDJf6wAyX+sAPW/tf91v7f/fz/dwP8/3cDrgDw
/K4A7fwp/8/8I/6S/Fv9T/ze/CT8o/z4/CX8Qv2Y/Hz9Fv2l/Zz9wv0l/mwBrP1G/z79UP4l/kb/Jf5vAiX+Sv67/0r+H//WAh//
1gK7/2oAbgJkAW4CZAHAAgD97wDl/YkB5f3dAav+3QGr/okBoP+JAaD/3QFqAN0BagCJAWQBiQFkAd0BNAKJASUD7wAlA1sDZAFb
A2QB2wNqANsDagBbA6D/WwOg/9sDq/7bA6v+WwMA/VsD5f1uAuX9wAKr/sACq/5uAqD/bgKg/8ACagDAAjQC3QE0AsACNAJuAgAA
AQACAAAAAgADAAAAAwAEAAUABgAHAAUABwAIAAUACAAJAAkACgALAAkACwAMAAkADAANAAkADQAOAAkADgAPAAkADwAQAAkAEAAR
AAkAEQASAAkAEgATABMAFAAVABMAFQAWABcAGAAZABcAGQAaABcAGgAbABcAGwAcABcAHAAdAB4AHwAgAB4AIAAhAB4AIQAiAB4A
IgAjAB4AIwAkACUAAAAEACYABQAJABYAFwAdABYAHQAeABYAHgAkABYAJAAnACcABQAmACcAJgAoAAQAJgAJAAQACQATABYAJwAo
ABYAKAApACUABAATABMAFgApABMAKQAlACoAKwAsACoALAAtAC4ALwAwADEAMgAzADQANQA2ADQANgA3ADgAOQA6ADgAOgA7ADwA
MgAxADwAMQA9ADwAPQA+AD8AQABBAD8AQQBCAEMARABFAEMARQBGAEcAMQBIAEcASABJAEcASQBKAEoASwBMAEoATABNAE4ALgAw
AEgAMQAzAEgAMwA0AEgANAA3AEgANwA4AEgAOAA7AEgAOwBPAE8APAA+AEYARwBKAEYASgBNAEYATQBOAEYATgAwAEYAMABQAFEA
SABPAFEATwA+AEMARgBQAFAAUQA+AFAAPgA/AFAAPwBCAFAAQgBDAOJsAABGAEQALv1//kj81Pwo/T/8zP2J/WX+4f6g/Xj/rf+v
/ygAtf7AANv9IP/4/A7+9Pzd/aj8Tf5w/LH+LPwe//L8c/+O/Lr/JPyfAJT8bgEq/UUClvw+Ayj8iAOZ/OADAP3tAl39GwLf/X8C
bP7WAgz/HwO9/1gDfwC6AsIAjgK6AJ0C3gFWAhwBMAPgAIoDsQHcA6UCIwPPAvkCxwKhAccCoQHcA6kA3AOpAMcCxP7HAsL+CwC1
/7oAtf/eAakA3gGpALoAof6m/lv+mv1b/6D9hP9Q/v7/Wf2hAd4BoQG6AI4A2/8rAtv/7gAm/2gBg/7WASP/KP7RAKr8lgEg/NwA
Df1aAJj9//+g/v4CKP3QA5r8FwOC/Y8CC/4yAgAAAQACAAAAAgADAAAAAwAEAAAABAAFAAYABwAIAAkACgALAAkACwAMAAkADAAN
AAkADQAOAAkADgAPAA8AEAARAA8AEQASABIAEwAUABIAFAAVABIAFQAWABIAFgAXABIAFwAYABIAGAAZABIAGQAaABIAGgAbABIA
GwAcABIAHAAdABIAHQAeAB8AIAAhAB8AIQAiAB8AIgAjAB8AIwAkAB8AJAAlAB8AJQAmACYAJwAoACYAKAApACoAKwAsACoALAAt
ACoALQAuAC8ALAArAC8AKwAwADEACgAJADEACQAyADEAMgAzADEAMwAGADQACQAPADQADwASADUAHwAmADUAJgApADUAKQAqADUA
KgAuADUALgAvADAAMQAGAAgANAASADYANQAvAC8AMAAGAC8ABgA3AC8ANwA4ADkANwAGADkABgAIADkACAASADYALwA4ADoAOQAS
AB4ANgA4ADsAOgASABIAHgA4ABIAOAA7ADwAPQA+ADwAPgA/ADwAPwBAAEEAQgBDAEEAQwBEAEEARABFALF7AABNAE8AEAAk/AMB
xv8DAUgAAwGF/gMBDf8DAT/9AwHM/ZcCP/0DAST8AwF0/JcCdPyXAjD8lwMw/JcDJwEQACcBlwJIAJcCDf+XAsz9lwLG/5cChf6E
ARkDugGmA8QA4gNwABkD/f9iAv3/GwMr/hsDY/6mA3L94gM2/UoD6vy3ApH8MgIu/MIBAv06AWT9tgHC/UkC0v1JAjn+cQHM/XEB
zP2lAHb8pQB2/ML/nv3C/478JP4o/MD9e/xi/cH8/PxK/Zv9zP1b/sz9Hvy+/h78vv6F/mT/rf0DAHD+vv6Y/77+wv/b/8L/2/+l
AL7+pQC+/nEBnP5xARr/qwHR/kkC6v9JAn//2gFVAEsBtwC+ARQBRwJiAUcCvAHAAfsBRwHRAp0BagJHAtgDRwLYAxkD8/yi/lD9
L/8AAAEAAgAAAAMABAAAAAUABgAHAAUAAAAAAAgACQAKAAsADAAKAAwADQAOAAAAAgAOAAIADwABAAAABAABAAQAEAADAAAABgAD
AAYAEQAHAAAACQAHAAkACgAHAAoADQANAA4ADwANAA8AEgASAAEAEAATAAMAEQARAAcADQANABIAEAANABAAEwANABMAEQAUABUA
FgAUABYAFwAUABcAGAAYABkAGgAaABsAHAAaABwAHQAaAB0AHgAaAB4AHwAaAB8AIAAaACAAIQAaACEAIgAaACIAIwAaACMAJAAa
ACQAJQAlACYAJwAnACgAKQAnACkAKgArACwALQArAC0ALgArAC4ALwArAC8AMAAwADEAMgAwADIAMwAzADQANQAzADUANgA3ADgA
OQA3ADkAOgA6ADsAPAA8AD0APgA/AEAAQQA/AEEAQgA/AEIAQwA/AEMARABFAEYARwBFAEcASABIAEkASgBIAEoAFABIABQAGAAl
ACcAKgBLACsAMABLADAAMwBLADMANgBLADYANwBLADcAOgBEAEUASABEAEgAGABMAEsAOgBMADoAPAA/AEQAGAA/ABgAGgAqAEwA
PAAqADwAPgA+AD8AGgA+ABoAJQA+ACUAKgBRdQAAOQA5ADoBgAAdAoAAHQJ8Aqv/U/yQALL9kACX/zoBl/86AbL9HQKy/R0Cl/+Q
AFP8kADJ/NgCyfzYAmb8yQNm/MkDegOr/3oDq/83Avr+fgJ0/hMBdP7AA4n9wAOI/acAf/3w/2b9Of84/Yb+7Pzd/X78QP03/Pf8
k/yh/OP8QPxS/bb8q/01/fD9u/0i/kf+9v4d/aL/zf1b/kP/dP6sAOz+dACr/9IBkACAAJAAfAI6AXwC2AKX/9gCgADYArL92AJ8
Akn9QAFQ/Q0CnvwkAoT8BwFl/IUAOfwbAOn8zv8M/R0AMv2oAAAAAQACAAMABAAFAAYABwAIAAYACAAJAAMACgALAAwADQAOAAwA
DgAPAA8AEAARABEAEgATABMAFAAVABMAFQAWABMAFgAXABMAFwAYABMAGAAZABMAGQAaABsAHAAdABsAHQAeABsAHgAfABsAHwAg
ABsAIAAhABsAIQAiACIAIwAkACIAJAAlACIAJQAmACYAJwAoACgAAwApACgAKQAqACsAAAACACkAAwAFACkABQAGACkABgAJACkA
CQAsAAQAAwALAAQACwAMABoAGwAiABoAIgAmAC0AKQAsAC4ABAAMAC4ADAAPABMAGgAmABMAJgAoABMAKAAqACwALgAPABEAEwAq
AC0ALAAPAA8AEQAqAA8AKgArAA8AKwACAA8AAgAvAA8ALwAtADAAMQAyADAAMgAzADAAMwA0ADAANAA1ADAANQA2ADAANgA3ADAA
NwA4AEJXAAA9ADsAxgCZACf/9/8R/z//Pv4u/fz94vxi/pf8vP4+/CT/wPx3/1L9z/8//vX/4/4WANj/fwDm/v8ADv7f/zz9cv8M
/cb/pvwMADb85gCw/KcBS/1jArL8QQM8/JADtfzvAx/9EQOH/VYCEv7AAsD+GgOF/2EDYgCXA1gB8QKNAcUChAEjAJYCvwOWAr8D
gwMv/4MDLv+nAKP+0/1GAHj9IwCEAWoCmQDo/ob+FwKq/6UB2P4lAaz/Gv3c/hH8fP5w/H396v6Z/rP+fv8F/jj/Bf4RAbz+EQG8
/v4BBf7+AQX+ygMa/coDGv3+AUH8/gFB/BEBGv0RAQAAAQACAAMABAAFAAMABQAGAAMABgAHAAMABwAIAAMACAAJAAMACQAKAAMA
CgALAAsADAANAA4ADwAQAA4AEAARAA4AEQASAA4AEgATABMAFAAVABMAFQAWABMAFgAXABMAFwAYABMAGAAZABMAGQAaABMAGgAb
ABMAGwAcABMAHAAdABMAHQAeABMAHgAfACAAIQAiACAAIgAjACAAIwAkACAAJAABACUAAwALACYADgATACcAIAABACcAAQAAACcA
AAAoACkAJQALAA0AJgATAB8AJwAoAB8AKAAqAAIAKQALAAsADQATABMAHwAqABMAKgArABMAKwAsABMALAAAAAAAAgALAAAACwAT
AC0ALgAvAC0ALwAwADAAMQAyADMANAA1ADMANQA2ADYANwA4ADYAOAA5ADkAOgA7ADkAOwA8AC0AMAAyAC0AMgAzAC0AMwA2ADYA
OQA8ADYAPAAtAH9nAABDAEEAIwFpAI3/XwB3/0L/xP4U/Y3+wvz4/n38V/8r/IT/a/zQ//X8IwDa/VkAzP53AL3/1gDK/ksB8f2s
AFz99//v/DwApPyOACn8QgGe/OIBLP2GApb8RwMh/JUDkfzxA/X8KQNh/YAC8f3iApz+NANe/3UDNgCmAyYBCgNWAeACTgGDAHoC
tAN6ArQDYwOQ/2MDGv/E/YMATgGOAmkAU/+B/kQCiP/gAb/+hQFm/0j+LAJI/t8DW/3fA1v9LAJG/CwCRvxDAUT9QwFu/BL/D/yA
/lz8+v2H/Jf9+Pxc/lv9Uv9b/Sv8SP4r/Ej+pP/R/pn+Xf9c/0j+0gBI/kMBM/9DATP/LAIM/YIAw/zC/wAAAQACAAMABAAFAAMA
BQAGAAMABgAHAAMABwAIAAMACAAJAAMACQAKAAMACgALAAsADAANAA4ADwAQAA4AEAARAA4AEQASAA4AEgATABMAFAAVABMAFQAW
ABMAFgAXABMAFwAYABMAGAAZABMAGQAaABMAGgAbABMAGwAcABMAHAAdABMAHQAeABMAHgAfACAAIQAiACAAIgAjACAAIwABACQA
AwALAA0ADgATACUAIAABACUAAQAAACUAAAAmACcAJAALAAsADQATAB8AJQAmAB8AJgAoAAIAJwALABMAHwAoABMAKAApABMAKQAq
ABMAKgAAAAAAAgALAAAACwATACsALAAtACsALQAuAC4ALwAwAC4AMAAxADIAMwA0ADIANAA1ADIANQA2ADIANgA3ADcAOAA5ADcA
OQA6ADoAOwA8ADoAPAA9AD4APwBAAD4AQAArAD4AKwAuAD4ALgAxAD4AMQBBAD4AQQBCAD4AQgAyAD4AMgA3ADcAOgA9ADcAPQA+
AK52AABAAEAACQAB/4n/wv9//sL/xf41/xT/s/5s/zz+z//Q/cL+Y/2W/Rj95/2n/Cb+LPzQ/ln8c/+R/A4A1PyhACT9MgHQ/NIB
iPyCAk78QwMg/I0DnPznAw/9OwMv/Z0CWf0LAo79hgHM/QsCUv5/Auz+4AKa/y4DXQCGArYAWAKtAGAC5AEQAhQB+wLVAFwDsQG0
A7IC7wLgAsMC2ALLANgCywDgA8b/4APG/9gCAv3YAgD9LwAB/q0AAf7kAcb/5AHG/60AS/wg/Rn81PyF/Ir85/ww/Dr9tPyW/ZP9
0P2D/vj9wv+tAF3+ywDkAZj8xP3LAK0A3vzO/lUB/v7YAcL/mwFc/wAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAABQAGAAcACAAJ
AAcACQAKAAcACgALAAcACwAMAAcADAANAAcADQAOAA4ADwAQAA4AEAARAA4AEQASAA4AEgATAA4AEwAUAA4AFAAVAA4AFQAWAA4A
FgAXAA4AFwAYAA4AGAAZAA4AGQAaAA4AGgAbAA4AGwAcAA4AHAAdAA4AHQAeAB8AIAAhAB8AIQAiAB8AIgAjAB8AIwAkAB8AJAAl
AB8AJQAmACYAJwAoACYAKAApACoAKwAsACoALAAtACoALQAuAC8ALAArADAAMQAyADAAMgAzADAAMwA0ADAANAA1ADAANQA2ADAA
NgA3ADgAAAAGAAYABwAOADkAHwAmADkAJgApADkAKQAqADkAKgAuADkALgAvADoAMAA3ADgABgAOADsAOQAvADsALwArADwAOgA3
AD0AOAAOAB4AOwArACsAPAA3ACsANwA+AD8APQAOAB4AKwA+AD4APwAOAD4ADgAeALJgAABbAFMAV/9a/Vf/sP5d/rD+Xv4k/Wv+
zfyH/oz8nf5z/Nn+Tvwv/zr8ov80/A8BNfxgAUL8nQFh/MsBk/zsAd/8CgKG/ZUBqv0rAd79GgFH/QsBK/1e/y396gAX/X3/Gf0C
Azj+agLa/pgBbf4IAvD9bwJo/cMC4vz7Amj84APg/LoDMf1oA7T9hv/AAJD/UgGQ/8gDov7IA6L+FAOC/BQDgvxGAqL+RgKi/t0B
xvzdAcb8EwGg/hMBlv69AEj8jQBY/L3/Mf7x/zr9Xv+7/D3/O/2h/n78Tf0g/Pn88Pxq/Dj9qvyR/Rv91v2b/Rr+Uv5y/Yz+MP7d
/n3+Df/2/nj/I/+0/2P/NQDy/br/of2I/wz9J/7O/LP9ZAEUA2QBzAN0AMwDdAAT/57/pv/u/hf/t/+C/k8A5v0KAYL+gQAI/2QB
CP9kAdj/nwPY/58DqABkAagAZAETAUkDEwFJA90BZAHdAWQBRgKVA0YClQMUAwAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAABQAG
AAAABgAHAAAABwAIAAgACQAKAAgACgALAAgACwAMAAgADAANAAgADQAOAAgADgAPABAAEQASABAAEgATABQAAAAIAA8AEAATAA8A
EwAVABYAFAAIAAgADwAVAAgAFQAWABcAGAAZABcAGQAaABcAGgAbABcAGwAcABcAHAAdABcAHQAeABcAHgAfABcAHwAgACEAIgAj
ACEAIwAkACEAJAAlACUAJgAnACUAJwAoACkAKgArACkAKwAsAC0ALgAvAC0ALwAwADEAMgAzADQANQA2ADQANgA3ADQANwA4ADQA
OAA5ADQAOQA6ADsAPAA9ADsAPQA+ADsAPgA/ADsAPwBAADsAQAAhACEAJQAoACEAKAApACEAKQAsACEALAAtACEALQAwACEAMABB
AEIAMQAzAEIAMwBDAEQANAA6AEQAOgA7ADsAIQBBADsAQQBCADsAQgBDADsAQwBEAEUARgBHAEUARwBIAEgASQBKAEgASgBLAEgA
SwBMAEgATABNAEgATQBOAEgATgBPAEgATwBQAFAAUQBSAFAAUgBTAFQAVQBWAFQAVgBXAFgAWQBaAFgAWgBFAFgARQBIAEgAUABT
AEgAUwBUAEgAVABXAEgAVwBYAI5/AABCAEAAWQKaA0oB3wMJAWEDuwDnAv4A1ALn/tQCG//sAtr+ZAN+/t0Dn/2FAw7+1AKh/NQC
ofz4AXH/+AFx/40BAv2NAQL9uQBx/7kAcf9OAEv8TgBL/G3/UP9t/zv/6/4+/Ov+PvwQ/tj+EP4h/TX9GPwI/WL8m/yW/CX86/1x
/Ef+kPzi/tb8I//+/I3/Vv23/4f9+v/x/VQAcv2HADv9/QDd/IgBkfyGAkL8UAMh/JMDmvzoAwr98gIm/SYCWv2AAaf9AAEQ/rwD
EP68A+v+RwDr/loAbf+iA23/ogNOAHYATgB2ALkA/AK5APwCjQF2AI0BdgD4AU4D+AFOA9QCxgHUAuj9cP13/rj9AAABAAIAAAAC
AAMAAAADAAQABQAGAAcABQAHAAgABQAIAAkABQAJAAoACgALAAwACgAMAA0ADgAPABAADgAQABEAEgATABQAEgAUABUAFgAXABgA
FgAYABkAGgAbABwAGgAcAB0AGgAdAB4AGgAeAB8AGgAfACAAGgAgACEAGgAhACIAGgAiACMAGgAjACQAJAAlACYAJAAmACcAJAAn
ACgAJAAoACkAJAApACoAJAAqACsAKwAsAC0AKwAtAC4AKwAuAC8AMAAxADIAMAAyADMANAA1ADYANAA2ADcANAA3ADgAOAA5ADoA
OAA6ADsAPAA9AD4APAA+AD8APAA/AAAAPAAAAAQAPAAEAAUAPAAFAAoAPAAKAA0APAANAA4APAAOABEAPAARABIAPAASABUAPAAV
ABYAQAAaACQAJAArAC8AJAAvADAAJAAwADMAJAAzADQAJAA0ADgAJAA4ADsAJAA7ADwAJAA8ABYAJAAWABkAJAAZAEEAJABBAEAA
O58AAEMASQCH/6L/cgCi/3IA4P/E/Hf+sf3+/rH9P/+H/z//h//+/nIA/v5yAD//KwL+/jv+d/47/iH+Lf8h/i3/d/7ZACH+Uvwh
/lL8XP0Y/lz95f0x/Zb9Cv0i/ef8hPzL/NP8d/wT/R386/1a/IT+pvzn/v38HP9c/dkAXP3ZACH80QEh/NEBXP2uA1z9rgMh/tEB
If7RAXf+IwN3/iMDZwDE/GcAsf2i/7H94P+H/+D/KwI//9kAd/4rAuD/KwKi/279pABd/nYCXf61Al3+0gFd/hECXf4qAV3+cAGK
ASoBhgKkAIYCOwNZADsDtgC+A3//4wM+/zsDbv07A4oBtQKKARECigFwAYoBdgKKAdIBAAABAAIAAwAEAAUABgAHAAgABgAIAAkA
CgAEAAMACgADAAsACwAMAA0ACwANAA4ADwAQABEADwARABIADwASABMADwATABQAFQAWABcAFQAXABgAFQAYABkAFQAZABoAFQAa
ABsAFQAbABwAHQAeAB8AHQAfACAAIAAhACIAIAAiACMAJAAlACYAJwADACgAJwAoACkAJwApACoAKgAAAAIAKAADAAUAKAAFAAYA
KAAGAAkAKAAJACsACgALAA4ACgAOACwACgAsAA8AFAAVABwAHQAgACMAHQAjACQAJgAnACoAJgAqAAIAJgACAC0AJgAtAC4ALgAo
ACsADwAUABwADwAcAB0ADwAdACQAJgAuACsAJgArAAoACgAPACQACgAkACYALwAwADEALwAyADMALwA0ADUANgA0AC8ANgAvADcA
NgA3ADgAOQA6ADsAOQA7ADwAPQAvADEAPQAxAD4AMAAvADMAMAAzAD8AMgAvADUAMgA1AEAAQAA2ADgAPAA9AD4AQQAwAD8AQgAy
AEAAQgBAADgAOQA8AD4APwBCADgAOAA5AD4AOAA+AEEAOABBAD8ARnsAAFAATgCG/5QAhgCUAIYA3gDwAZQAT/yUAE/83/+G/9//
hv+O/4YAjv+GAN//8AGO/zb9jv82/d/+hv/f/ob/lv77/Jb++/zd/Yb/3f2G/5H9efyR/Xn81PyG/9T8hv8k/IYAJPyGANT8pgPU
/KYDkf2GAJH9hgDd/R4D3f0eA5b+hgCW/oYA3/7yAt/+8gLf/8wD3//MA5QA8gKUAPICjAGGAIwBhgDuAVQA7gFtAQwCpAGpAXoC
/wEqAncCvAN3ArwDMANSATADiwGhA6IA3ANWAE0D8f/JAvH/MAMu/jADYv6XA3v93AM7/V0D7PzhApP8bgI0/A4CBP2IAb79dwLL
/XcCDv4JAjz+pQEV/+gBxf53Ap//dwI9/ykCsv/uAYb/7gGG/4wBS/2MAUv93gCG/94A8AHf/yABdwLwAd4A0gB3AgAAAQACAAMA
BAAFAAMABQAGAAMABgAHAAcACAAJAAoACwAMAAoADAANAAoADQAOAA4ADwAQAA4AEAARABIAEwAUABIAFAAVABUAFgAXABUAFwAY
ABgAGQAaABgAGgAbABwAHQAeABwAHgAfACAAIQAiACIAIwAkACIAJAAlACUAJgAnACcAKAApACoAKwAsACoALAAtAC0ALgAvAC0A
LwAwADAAMQAyADAAMgAzADAAMwA0ADQANQA2ADYANwA4ADYAOAA5ADYAOQA6ADYAOgA7ADYAOwA8ADYAPAA9ADYAPQA+ADYAPgA/
ADYAPwBAADYAQABBADYAQQBCADYAQgBDADYAQwBEAEQARQBGAEYARwBIAEgASQBKAEgASgBLAEsAAAACAAMABwAJAAMACQBMABIA
FQAYABIAGAAbABIAGwAcABIAHAAfABIAHwAgAE0AKgAtAE0ALQAwAE0AMAA0AE0ANAA2AEYASABLAEYASwACAEYAAgBOABEAEgAg
AE8ATQA2AE8ANgBEAE8ARABGAA4AEQAgAA4AIAAiACkATwBGAAoADgAiAAoAIgAlACcAKQBGACcARgBOAEwACgAlACUAJwBOACUA
TgADACUAAwBMADdsAAA4ADIAYv4SAVz8EgFc/BwA/v0cAKj9Sv+w/Pv9EvyF/Xz8Kf3Y/L38Yf0q/aH9a/0Y/gL+gP6y/tj+ff8d
/18AOP/ZAJD+HAE4/ZP+awLPAKsD+QHAAqMC/wHAAR4B5ACNAG0CjQDcA4j/3AOH/1b9Xf81/Sj+Of1e/q78fv4k/E7/K/zQ/z/8
LwBm/GoAo/yCAOf8jABC/Y0ABQAOAQf/qAEl/lsCY/0rA8b8hQNA/e4DqP05Ax3+lgKt/gYCVv+JARQAzQCkAXz/QP2P/roCdf15
A8X81gLc/QUCdf51ATT/MAIAAAEAAgAAAAIAAwAAAAMABAAFAAYABwAFAAcACAAFAAgACQAFAAkACgAFAAoACwAFAAsADAAFAAwA
DQAFAA0ADgAOAA8AEAAOABAAAAAOAAAABAAOAAQAEQAOABEABQASABMAFAASABQAFQASABUAFgAXABgAGQAXABkAGgAbABwAHQAb
AB0AHgAbAB4AHwAbAB8AIAAbACAAIQAbACEAIgAbACIAIwAbACMAJAAlACYAJwAlACcAKAAlACgAKQAlACkAKgAqACsALAAqACwA
LQAqAC0ALgAvABIAFgAwABcAGgAxABsAJAAlACoALgAlAC4ALwAlAC8AFgAlABYAMAAlADAAGgAaADEAJAAaACQAJQAyADMANAAy
ADQANQAyADUANgAyADYANwBoiAAAPwA9AAz+R/3s/BD9OP0n/OsA+fzUANz9Cv95/Qr/BP+c/2r/HQDY/2wA+v6aAJX+BQHd/UQB
iv3UAfr8JwK7/OMCU/xOAyn8mQOg/PIDCv1eAz792gKC/WYC1f0AAjb+0QKx/qIDPf/QAtr/OAJa/4cB3P4JAfj/pgP4/6YDzgB+
AM4AfgBDARQDQwEUAwsCfgALAn4AeAJlA3gCZQNMA34ATAN+ANkDgP/ZA4D/TAOr/EwDq/x4AoD/eAKA/wsCDv0LAg79QwGA/0MB
gP/OAF78zgBe/Pj/3v74/8788P4O/LT+ZfxS/rD86P1e/Sf+DP51/kEBZP8//pT/jP07/wAAAQACAAAAAgADAAMABAAFAAYABwAI
AAgACQAKAAgACgALAAgACwAMAAgADAANAAgADQAOAAgADgAPAAgADwAQAAgAEAARABEAEgATABEAEwAUABEAFAAVABEAFQAWABYA
FwAYABYAGAAZABYAGQAaABYAGgAbABwAHQAeABwAHgAfACAAIQAiACAAIgAjACQAJQAmACQAJgAnACcAKAApACcAKQAqACoAKwAs
ACoALAAtAC4ALwAwAC4AMAAxADIAMwA0ADIANAA1ADYANwA4ADYAOAA5ADYAOQA6ADYAOgA7AAAAAwAFAAAABQAGAAgAEQAWAAgA
FgAbAAgAGwA8AAgAPAAcAAgAHAAfAAgAHwAgAAgAIAAjAAgAIwAkAAgAJAAnAAgAJwAqAAgAKgAtAAgALQAuAAgALgAxAAgAMQAy
AAgAMgA1AAgANQA9AAgAPQA+AAgAPgA2AAgANgA7ADsAAAAGADsABgAIAMV1AABHAEcAjgDQ/nwB/P6LAU7/qALr/VoAdv7c/iX8
v/8l/L//rP0bADj9dgBx/cIAsP0AAfT9MAE8/iQCRf2oAsH9ZAL+/LkBAv3qAZf8CQIn/NACMPxLA1j8fAOK/JYD6fyTAbkA0wO5
ANMDjQGw/o0BsP65ALkAuQDc/iIAv//z/b//Tv+wAE7/oAIG/bkAIgCoAk7/CAAj/qgCGf2YAyIAkwEiAHP9w/8h/Cb/avw4/lH9
wf64/ET9XvzV/L38iPwS/S38Vv16/MP9Jv3s/YP9Kv5H/k/+Dv9i/tH/Zv4YAt8DGALfA/gC+AD4AvgA2wPv/9sD7//4Anf9/AA6
/aQB6PxMAjL89AGK/CIBwPxhAHf9wwD9/Lz9d/34Ai/9PP4AAAEAAgADAAEAAAADAAAABAAFAAYABwAHAAgACQAHAAkACgAHAAoA
CwAHAAsADAAMAA0ADgAPABAAEQAPABEAEgAPABIAEwAPABMAFAAPABQAFQAPABUAFgAXABgAGQAXABkAGgAaABsAHAAdAAUAHgAd
AB4AHwAdAB8AIAAgAAAAAgAeAAUABwAeAAcADAAhAA8AFgAXABoAHAAXABwAIgAiAB0AIAAiACAAAgAiAAIAIwAkAB4ADAAlACEA
FgAlABYAJgAnABcAIgAnACIAIwAEACQADAAOACUAJgAmACcAIwAmACMAAwADAAQADAADAAwADgADAA4AJgAoACkAKgAoACoAKwAs
AC0ALgAsAC4ALwAsAC8AMAAsADAAMQAsADEAMgAsADIAMwAsADMANAAsADQANQA2ADcAOAA2ADgAOQA5ADoAOwA5ADsAPAA9AD4A
PwA9AD8AQAA9AEAAQQA9AEEAQgA9AEIAQwBEACwANQA2ADkAPAA2ADwARQA2AEUAPQA2AD0AQwA2AEMAKAA2ACgAKwA2ACsARgBG
AEQANQBGADUANgDBVAAAIAAgAHb8T/xl/az9Zf0V/57+rP1l/U/8Zf26/J7+uvye/lz8mv9c/Jr/BgB2/AYAnv4V/0sAT/w8Aaz9
PAEV/44CrP08AU/8PAG6/I4CuvyOAlr8igNa/IoDBgBLAAYAjgIV/5j9twCL/qYBi/7AAm4BpgFvArcAbwKxA5j9sQNuAcACAAAB
AAIAAwABAAAAAAAEAAUABgAHAAgABgAIAAkACgAAAAIACgACAAsAAwAAAAUAAwAFAAYAAwAGAAkACQAKAAsACQALAAMADAANAA4A
DwANAAwADAAQABEAEgATABQAEgAUABUAFgAMAA4AFgAOABcADwAMABEADwARABIADwASABUAFQAWABcAFQAXAA8AGAAZABoAGwAZ
ABgAGwAYABwAGwAcAB0AHgAYABoAHgAaAB8AHwAbAB0AHwAdAB4ADWcAAE8AUQCb/GkAfv3bAX79zgJK/tsBj/wN/3z98f9+/fIA
Sv7x/3z8Wf5d/Kr9D/y8/Hr8iPzb/En8FP3j/D/9kP1w/QT/Lv48/XT9Pv2f/cX8t/1L/H3+V/y8/mn87/6G/An/n/wi/9D8M/9e
/Zz8twNK/s4CSv7yAEf+S/0z/7cDSv4E/8MBSv97AfP/owDz/yMBtP6YAev9HgFw/ZYAEP2p/0v8lgBL/JYA9/zdAKX8FgFP/KcB
tfwpAjL9tgKy/FQDS/ycA7L88QMM/UoDbv24Au39CgOD/lADK/+JA+X/tAOwAB8D4QD3AtgALgL/AU8BBQJ7AZ0BmAEwAYkCNwHZ
AkQBGgNbATsDcAFdA5oBbgPTAan/tQOWAPP/HQKu/ngCCAJzA7UDgQIcAoICzAJdAi//lgDMAqMC8/+WANgAAAABAAIAAwABAAAA
AAAEAAUAAAAFAAYABwAFAAQABwAEAAgACQAKAAsACQALAAwACQAMAA0ACQANAA4ACQAOAA8AEAARABIAEAASABMAEAATABQAEAAU
ABUAEAAVABYAEAAWABcAEAAXABgAEAAYABkAGgAAAAIAGgACABsAAwAAAAYAAwAGABwACAAJAA8AHQAQABkAHQAZAB4AHgAaABsA
HgAbAAMAHgADABwAHgAcAAcABwAIAA8ABwAPAB8AHwAdAB4AHwAeAAcAIAAhACIAIAAiACMAIAAjACQAJQAmACcAJwAoACkAKgAr
ACwAKgAsAC0ALQAuAC8ALQAvADAALQAwADEALQAxADIALQAyADMALQAzADQALQA0ADUALQA1ADYALQA2ADcALQA3ADgALQA4ADkA
OgA7ADwAOgA8AD0AOgA9AD4AOgA+AD8AOgA/AEAAOgBAAEEAOgBBAEIAOgBCAEMARAAnACYARAAmAEUARgAgACQAJQAnACkAJQAp
ACoAJQAqAC0ARwA6AEMARwBDAEgAJAAlAC0ASQBHAEgARgAkAC0ASgBJAEgASgBIAEQASwBGAC0ASwAtADkATABKAEQATQBLADkA
TQA5AE4ATgBMAEQATgBEAEUATgBFAE0Aj3kAAD0APQAmAZT+BwKU/gcCHv9t/yr8VABI/VQA1/0mAdf9JgFI/QcCSP0HAtf9VAAq
/FQAfvzdAn783QIs/NADLPzQA+j/bf/o/23/p/+f/lUAGP8nAXj/BgLr/mACwf5WAmv+VgJr/toDdf3aA3X9VgJ3/FYCd/xzAUP+
cwHE/JT/Kfwl/2r8tf6f/DX+df3m/nX9Jvxr/ib8a/5y/wr/r/5t/zf/VACU/lQAHv8mAR7/3QLX/Vb9IADdApT+3QJI/df9wgDd
Ah7/1v9EALUAAwG1AJgBiwIDAXQDRAB0A1gC1v9YAosCmAFi/4QDYv+wAtcDsALXA4QDAAABAAIAAwAEAAUABgAHAAgABgAIAAkA
AwAKAAsADAANAA4ADAAOAA8ADwAQABEAEgATABQAEgAUABUAEgAVABYAEgAWABcAFwAYABkAFwAZABoAGgAbABwAGgAcAB0AHgAf
ACAAHgAgACEAHgAhACIAIgAjACQAIgAkACUAJQAmACcAJwADACgAJwAoACkAJwApACoAKgAAAAIAKAADAAUAKAAFAAYAKAAGAAkA
KAAJACsABAADAAsABAALAAwAFwAaAB0ALAAeACIALAAiACUALAAlACcALAAnACoALQAoACsALgAEAAwALgAMAA8AEgAXAB0AEgAd
AC8AEgAvACwAKwAuAA8AEQASACwAEQAsACoAEQAqAAIAEQACADAALQArAA8ADwARADAADwAwAC0AMQAyADMANAAyADEANAAxADUA
NAA1ADYANwAxADMANwAzADgAOAA0ADYAOAA2ADcAOQA6ADsAOQA7ADwA+HYAACwALgDm/zf81wB3AdcAeQLXAIX/1wCSANcAlv3X
AKL+1wA3/NcAsfzHArH8xwJD/MMDQ/zDA2kD5v9pA8cCeQLHApIAxwKi/scCdwHHAoX/xwKW/ZT+JwKU/toDov3aA6L9JwJ0/CcC
dPw6AYP9OgGg/Az/Pfx6/or88v21/I/9NP1f/qL9ZP+i/Sb8lP4m/JT+lP8r/4/+vP9b/5T+vACU/joBmv86AZr/JwJI/XkA+/y7
/wAAAQACAAAAAwAEAAAABQAGAAAABwAIAAkACgALAAkACwAMAA0AAAACAA0AAgAOAAEAAAAEAAEABAAPAAMAAAAGAAMABgAQAAUA
AAAIAAUACAAJAAwADQAOAAwADgARABEAAQAPABIAAwAQABMABQAJABMACQAMAAwAEQAPAAwADwASAAwAEgAQAAwAEAATABQAFQAW
ABQAFgAXABcAGAAZABcAGQAaABsAHAAdABsAHQAeABsAHgAfABsAHwAgACAAIQAiACAAIgAjACMAJAAlACMAJQAmACcAKAApACcA
KQAUACcAFAAXACcAFwAaACcAGgAqACcAKgArACcAKwAbACcAGwAgACAAIwAmACAAJgAnAGmKAABFADkAePwq/Ej9Qv1I/TP+Fv5C
/Uj9KvxI/Xz8ePz6/hb+M/7o/nz86P76/vMA9v1gAN/+kv+L/gAA1f1NACr9JwGJ/eP+IwB8/CMAfPxm/+P+Zv8BAiMCjgMjAo4D
BAMBAgQDAQLaAwMB2gMDAQQDh/8EA4f/IwIDASMCAwFqASn/agEp/4MA8QGDAPEB2/8z/9v/M//4/vEB+P7QAQv92QAL/QkBmvwp
ASb80wEq/D4COfyTAlj8vwJ8/NoCr/zmAvL86AL4/sED+P7BA9v/6ALb/+gCgwDiA4MA4gNqAQECagHtARj94/5JAXz8SQF8/IoA
4/6KABr/dQIe/HUCHvywARr/sAHf/pcDhPyXA4T82gLf/toCAAABAAIAAwABAAAAAAAEAAUABgAAAAIABgACAAcAAwAAAAUAAwAF
AAgAAwAIAAkACQAGAAcACQAHAAMACgALAAwACgAMAA0ACgANAA4ACgAOAA8AEAARABIAEAASABMAFAAVABYAFAAWABcAFwAYABkA
FwAZABoAGgAbABwAGgAcAB0AHgAfACAAHgAgACEAIgAjACQAIgAkACUAJgAnACgAJgAoACkAJgApACoAJgAqACsAJgArACwAJgAs
AC0AJgAtAC4AJgAuAC8AMAAxADIAMAAyADMANAA1ADYANAA2ADcAFAAXABoAFAAaAB0AFAAdAB4AFAAeACEAFAAhACIAFAAiACUA
FAAlADgAOAAmAC8AOAAvADAAOAAwADMAOAAzADQAOAA0ADcAOAA3ABQAOQA6ADsAOQA7ADwAPQA+AD8APQA/AEAAQQBCAEMAQQBD
AEQA/lsAADoANABY/xwAoP9gAav+gQGA/qQASP7X/zH9FAF+/IMAL/22/9391/6l/Fj9HPz6/Hj8mfzG/DX8Rf2U/Lb9AP0c/nj9
dv78/Qf/+vzP/6b9cv9J/vb++v6F/Uf+Hf3H/U4BYv+tAGwA5P8MAGgAHv+8AED+lgGt/rf+lAK3/tYDxv3WA8b9lAJW/JQCVvyr
Afn/qwH5/xQBCgIUAeABMf3NADX9/gCt/BoBJvwcAjX8bQJJ/KwCaPzjAqT8AQMd/QQDFAHkAxQB5AMGAgQDBgIEA9oDCgLaAwoC
BgI+AAYCPgCUAvoBN/0HAkn9AAABAAIAAAACAAMAAAADAAQABAAFAAYABAAGAAcABAAHAAgACQAKAAsACQALAAwACQAMAA0ACQAN
AA4ACQAOAA8ACQAPABAAEAARABIAEAASABMAEAATABQAEAAUAAAAEAAAAAQAEAAEAAgAEAAIABUAEAAVABYAEAAWAAkAFwAYABkA
FwAZABoAFwAaABsAFwAbABwAHQAeAB8AHQAfACAAIAAhACIAIAAiACMAIwAkACUAJgAnACgAJgAoACkAJgApACoAJgAqACsAJgAr
ACwAJgAsAC0AJgAtAC4ALwAwADEALwAxADIAMgAzADQAMgA0ADUANgA3AB0ANgAdACAANgAgACMANgAjACUAOAAmAC4ALgAvADIA
LgAyADUANQA2ACUAOQA4AC4ALgA1ACUALgAlADkA/mIAAEAAQABG/yf8OABY/TgAo/42Alj9OAAn/DgAc/w2AnP8NgIt/DQDLfw0
A4j/Rv+I/zYCo/77/zkBrAAKAjQB2QLDAQsCewI5AYP+OwHM/tQAB/9lAMb/BAHG/1oAowJaAKMCEQFmA2sAqQPlAPUDVAFPA8wB
sAJpAh4CHQOhAdkDtADZA+b+hwHm/k4CHP5OAhz+2wMq/dsDKv1OAiz8TgIs/GUBKv1lASr96f8L/Kj/Svy0/ir98f4J/Qb9P/wK
/Wr8l/yF/CX8cP02/ML9U/z4/YH8D/6z/Bz+Ef0c/jL///5z/+H+VgAc/iQAvv5lASb9Fv0c/mUBYgBEA/X/pwJ0/w4CAAABAAIA
AwABAAAAAAAEAAUABgAHAAgABgAIAAkACgAAAAIACgACAAsAAwAAAAUAAwAFAAYAAwAGAAkACQAKAAsACQALAAMADAANAA4ADgAP
ABAADAARABIADAASABMADAATABQADAAUABUADAAVABYADAAWABcAFwAYABkAFwAZABoAFwAaABsAFwAbABwAFwAcAB0AFwAdAB4A
FwAeAB8AIAAhACIAIgAjACQAIgAkACUAJQAmACcAJQAnACgAKQAqACsAKQArACwALQAuAC8ALQAvADAALQAwADEALQAxADIALQAy
ADMALQAzADQALQA0ADUANgA3ADgANgA4ADkAOgARAAwAOgAMAA4AEAAMABcAEAAXAB8AIAAiACUAIAAlACgAOwAtADUAOwA1ADYA
OwA2ADkAOwA5ADwADgAQAB8ADgAfAD0ADgA9AD4ADgA+AD8ADgA/ACAALAA7ADwAOgAOACAAKQAsADwAPAA6ACAAPAAgACgAPAAo
ACkAL24AAFoAWABu/4cBYgCHAWIAJAKGAYcBGP6HARj+pABX/6QAEv80AMH+zP8HAAYAVQCkAOQBBgBm/m//Bf4h/5P9eP8F/UH+
QfzT/CL9PvxI/rD+lP5S/jH/3v6+/5H/vv9D/3kBQ/83/6r+P//m/Fb/m/yC/2b8of9S/PH/N/yeACn8aAIr/MECOPwFA1f8IANu
/EoDr/xnAwz9eQOI/QgDqv2fAt79iAI7/XYCHf1eAk7/zALR/kMDbf6UA9b+8wM0/44Dev8vA9L/2QI3AJACpADLA6QAywOHAX0C
hwF9AiQCjAMkAowDBQN9AgUDfQLXA4YB1wOGAQUDYgAFA2IA1wNu/9cDbv8FA3L+BQPN/XQDB/3TA3r8FgNB/a0C4f03Amr++AJq
/iQCbv8kApYBpABcAg39hgEkAnkBqv4fAgb9awAI/T8AEv0qACj9XgLm/SUA5v19/TQBlfyeAQ383wDT/HsAcv0KAAP+3AAAAAEA
AgADAAQABQADAAUABgADAAYABwADAAcACAAIAAkACgALAAkACAALAAgADAANAA4ADwANAA8AEAANABAAEQANABEAEgANABIAEwAN
ABMAFAANABQAFQAVABYAFwAYABkAGgAYABoAGwAYABsAHAAYABwAHQAYAB0AHgAeAB8AIAAeACAAIQAeACEAIgAeACIAIwAeACMA
JAAeACQAJQAmACcAKAAmACgAKQAqACsALAAqACwALQAqAC0ALgAqAC4ALwAqAC8AMAAqADAAMQAqADEAMgAyADMANAAyADQANQA2
ADcAOAA2ADgAOQA5ADoAOwA5ADsAPAA9AD4APwA9AD8AQABBAEIAQwBBAEMARABBAEQARQBBAEUARgBBAEYARwBBAEcASABBAEgA
SQBJAAAAAgADAAgACgADAAoASgADAEoACwAMAA0AFQAlACYAKQAlACkASwAqADIANQAqADUANgAqADYAOQAqADkAPABAAEEASQBA
AEkAAgBAAAIATABMAAMACwALAAwAFQALABUAFwALABcATQAeACUASwAeAEsATgAeAE4ATwAeAE8AUAAeAFAAUQBSACoAPAA9AEAA
TAAYAB4AUQAYAFEAUwAYAFMAUgA8AD0ATAA8AEwACwBNABgAUgBSADwACwBSAAsATQBUAFUAVgBUAFYAVwBUAFcAWABUAFgAWQC4
XAAALAAmAFwAhP4K/oT+Cv6n/VwAp/1cACX8aQEl/GkBp/3VA6f91QOE/mkBhP5pAST/dgMk/3YD+P9m/vj/Zv4k/1wAJP/o/WcA
twNnALcDRgHs/EYB7PyC/9n8if6//An+lPyL/VT8Fv0r/OD8l/yV/Pf8PPxP/b/8j/1S/cv9P/7l/Sr/oACaAqAA2wOV/9sDlf+a
Au/9mgLv/Y0D8fyNA/H8uwFXA7sBVwONA04CjQNOApoCAAABAAIAAAACAAMAAwAEAAUAAwAFAAYABgAHAAgABgAIAAkACgALAAwA
CgAMAA0ADQAOAA8AAAADAAYAAAAGAAkAAAAJAAoACgANAA8ACgAPAAAAEAARABIAEAASABMAEAATABQAEAAUABUAEAAVABYAEAAW
ABcAGAAZABoAGAAaABsAGAAbABwAGAAcAB0AGAAdAB4AGAAeAB8AHwAQABcAHwAXABgAIAAhACIAIAAiACMAJAAlACYAJAAmACcA
JAAnACgAKAApACoAKAAqACsAKAArACAAKAAgACMAKAAjACQAgJIAAE8AUQBL/Yf+GP1B/3T8F/+k/Fr+vfyn/Wz92v0O/8X9g/8m
/8b+VP92/vH91f9R/cAAHgLAALECwACyAMAASgE0AdT/eQG3/twBwf2O/0X9h/+4/WP+iP1j/pH/ef+R/3n/ZwBj/mcAY/4AAUz/
AAFM/8wBzf9jAkb/AANX/t0Dif3dA0j9XAM//dIBAvzdAVb8jgGe/DMBvfxOAb38AAGJ/QABif1nAGP8ZwBj/JH/if2R/4n9Zv1D
/Db9dvxV/E//2Px5/z789wHY/N4BuP0oAjv9fwLO/OUCcPxcAyP8pQOS/P4D9fyZAy39QQN0/fUCyP20Aij+1gPz/i4Dnf9aAuT+
FALU/4X8VAIU/vACCf/SAfL81wKZ/mIC1f+NA5ICsQKSAkoBwACC/YIDjQOSAh4CwADU/4ID1P+SArIAAAABAAIAAAACAAMAAAAD
AAQAAAAEAAUABgAHAAgABgAIAAkACgALAAwACgANAA4ADwAQABEAEgATABQAFQAWABcAFQAXABgAGQAaABsAGQAbABwAHAAdAB4A
HAAeAB8AHAAfACAAIQAiACMAIQAjACQAIQAkACUAIQAlACYAIQAmACcAKAApACoAKAAqACsALAAtAC4ALAAuAC8ALwAwADEALwAx
ADIAMgAzADQAMgA0ADUAMgA1ADYAMgA2ADcAMgA3ADgAMgA4ADkAMgA5ADoAMgA6ADsAMgA7ADwAMgA8AD0AMgA9AD4AMgA+AD8A
MgA/AEAAQQAiACEAQQAhAEIAQwAhACcAQwAnACgARABBAEIAIABEAEIAHAAgAEIAHABCAEUAHABFAEMAHABDACgAGQAcACgAGQAo
ACsAGQArACwAGAAZACwAFQAYACwAFAAVACwAFAAsAC8AEgAUAC8ACgASAC8ACgAvADIARgAKAAwARgAMAEcACwAKAA4ACwAOAEgA
SQAKADIASgBGAEcASgBHAEsASwALAEgACgBJAEwAEQBJADIAEQAyAEAATQBKAEsATQBLAEgATQBIAE4ATQBOAA0ADQAKAEwADQBM
AA8ADwARAEAAQABNAA0AQAANAA8AYpYAAFMATwBOAif/iwMn/4sDBwDx/gcA8f4n/9j/J//H/ir9NP7y/IL+lfy6/iz8G/9R/Lf/
p/wnABH9dACP/aUAIv5jASf/ZAEs/XQBtPyOAX38twFY/BgCP/z0Aj/8MANO/F8DcfyCA6v8nAP+/LMDtf0xA+T94wIU/t0Cc/3Q
Aiz9M/9w/cgAJ/+3Ahz9fv/E/VcCI/1OAlL9mf/1/b7/Yf4q/vMA4P4wAzz+jgMZ/oQDTfyEA038Kvwp/Sr8Kf2lAs39pQJW/dcA
nv1wAMr9DwDk/Zv/kP3d/i793/5R/Yj+ZP0J/u/9Df45/iL+dv5G/p3+d/67/tH+xP5n/7L+6/94/n0A4/0z/7P95v7V/QL/1P5a
AbL/eQGy/yMCrQJ5AW//WgFv/6EA9AKhAPQCWgGWA1oBlgP5Ap4B+QKeAdYDqADWA6gA+QLU/vkCrQIjAgAAAQACAAAAAgADAAMA
BAAFAAYABwAIAAYACAAJAAYACQAKAAYACgALAAYACwAMAAYADAANAAYADQAOAA8AEAARAA8AEQASAA8AEgATAA8AEwAUABQAFQAW
ABQAFgAXABQAFwAYABQAGAAZABQAGQAaABsAHAAdABsAHQAeAB8ABgAOAB8ADgAgABoAGwAeABoAHgAhACIAHwAgABQAGgAhABQA
IQAjABQAIwAkABQAJAAAACUAIgAgAA8AFAAAAA8AAAADACYAJQAgACAADwADACAAAwAFACAABQAmACcAKAApACcAKQAqACsALAAt
ACsALQAuACsALgAvAC8AMAAxAC8AMQAyAC8AMgAzADQANQA2ADQANgA3ADQANwA4ADQAOAA5ADQAOQA6ADQAOgA7ADQAOwA8ADwA
PQA+ADwAPgA/ADwAPwAnACoAKwAvACoALwAzACoAMwBAAEEANAA8ACcAKgBAAEIAQQA8ADwAJwBAADwAQABCAEMARABFAEYARABD
AEYAQwBHAEYARwBIAEYASABJAEYASQBKAEYASgBLAEYASwBMAE0ATgBPAE0ATwBQAFEAQwBFAFEARQBSAFIARgBMAFIATABNAFIA
TQBQAFIAUABRAJlRAAArACkALgH9/kv8/f5L/Bb+CwEW/jIAN/0E/0b9Pv/Q/Fj/WPy1AFj8HAFr/GABjPycAcP8ygEV/egBb/0L
Ahb+tQMW/rUD/f4oAv3+TgJ/APH+MgEkAjIBJAIKAhv/CgI4/7ICsP6+Ao8CvgKPAqkBlgOpAZYDqANs/KgDbPypAWj9qQFo/b4C
Ov6+Auz9CAGQ/Xv/jv5m/53+pf+eAEH9zf5/AMIAWf0/AaX/3gCF/QAAAQACAAAAAgADAAQABQAGAAQABgAHAAQABwAIAAQACAAJ
AAQACQAKAAQACgALAAQACwAMAAwADQAOAA4ADwAQAA4AEAARAA4AEQASABMAFAAVABMAFQAWABMAFgAXABMAFwAYABkAGgAbABkA
GwAcABkAHAAdAB0AHgAfAB0AHwAgAB0AIAAhACIAIwAkACIAJAAlACYABAAMACYADAAOACcAEwAYABgAGQAdABgAHQAhABgAIQAi
ABgAIgAlACgAJgAOACcAGAAlACcAJQApACoAKAAOACoADgASABIAJwApABIAKQAAABIAAAADABIAAwAqAB93AAAvADEAZgGq/aED
qv2hA3f+Tvx3/k78qv2L/qr9gv0w/UP80fzu/CP8PP6P/N/+1fxq/x/9GgGq/YoAHf3YAZ785AIl/L0DzfwV/mz9pv6q/YP9yf50
/iwBdP6HAXT+RQB0/qAAdP5c/3T+uf+QAVz/kALJ/pACHAJ3AHQCdQN0AnUDRgN3AEYDdwDdA27/3QNu/0YDjfxGA438dAJu/3QC
g/0cApABhwGQAaAAkAG5/27/HAKQASwBkAFFAHcAHAIAAAEAAgAAAAIAAwADAAQABQAGAAcACAAGAAgACQAGAAkACgAGAAoACwAM
AA0ADgAMAA4ADwAMAA8AEAAMABAAAAAMAAAAAwARAAYACwARAAsAEgASAAwAAwASAAMABQASAAUAEQATABQAFQATABYAFwATABgA
GQAaABgAEwAaABMAGwAaABsAHAAdAB4AHwAdAB8AIAAgACEAIgAgACIAIwAjACQAJQAjACUAJgAnABMAFQAnABUAKAAUABMAFwAU
ABcAKQAWABMAGQAWABkAKgAqABoAHAAdACAAIwAdACMAJgAdACYAKwArACcAKAAsABQAKQAtABYAKgAtACoAHAAuAB0AKwAuACsA
KAApAC0AHAAcAC4AKAAcACgALAAcACwAKQDPZQAAWwBXAFEBKQF/AbgBnADsAXQAZgFAAOUA//9xALP/DgB3AI7/8ABNAFUBTQBV
AXT/wP90/8D/lP48AZT+/v8U/Xv/0vzT/4D8HAAo/LoAhPw3Aef8mAFR/d4BwP0oAkH9fwLR/OMCcvxWAyb8nwON/PUD5/xwAzL9
/gKV/aACDf5YApT+vQOU/r0DdP9DAnT/QwJNAJsDTQCbAykBIAFE/vUA9f2SAID9ff6GAn3+1gOJ/dYDif2GAiz8hgIs/J0B+Pyd
Aef8yP+8/Ib+Zvxu/Qv80vxs/IH8u/wi/C795/x//cr9tP3G/tL91f8M/gP9Yf0L/Y39m/yg/Sb8T/4o/L7+Qvzs/mL8C/+H/DL/
5fxG/1L9XP9K/nn/ugA8/50BK/+MAfD/BgFIAHcBnAD9AbQD/QG0A+ACCgHgAlMBqgNuAN4DEQDjApD/BAKQ/4YCiPzG/Sj+DP3o
/Z0BQP4i/eH9ugCH/tX/Y/6q/X7+Av8AAAEAAgAAAAIAAwAAAAMABAAAAAQABQAAAAUABgAAAAYABwAAAAcACAAAAAgACQAKAAsA
DAAKAAwADQAOAA8AEAAOABAAEQAOABEAEgAOABIAEwAOABMAFAAOABQAFQAVABYAFwAVABcAGAAVABgAGQAVABkAGgAVABoAGwAV
ABsAHAAVABwAHQAVAB0AHgAVAB4AHwAfACAAIQAfACEAIgAjACQAJQAjACUAAAAjAAAACQAjAAkACgAjAAoADQAjAA0AJgAjACYA
JwAoAA4AFQAoABUAHwAoAB8AIgAiACMAJwAiACcAKAApACoAKwApACsALAAsAC0ALgAsAC4ALwAsAC8AMAAsADAAMQAyADMANAAy
ADQANQAyADUANgAyADYANwAyADcAOAAyADgAOQA6ADsAPAA6ADwAPQA6AD0APgA6AD4APwA6AD8AQAA6AEAAQQA6AEEAQgA6AEIA
QwBDAEQARQBGAEcASABGAEgASQBGAEkASgBKAEsATABKAEwATQBKAE0ATgBKAE4ATwBKAE8AUABKAFAAUQBRAFIAKQBRACkALABT
ADIAOQBUADoAQwBVAEYASgBVAEoAUQBVAFEALABVACwAMQBVADEAUwBVAFMAOQBWAFQAQwBWAEMARQBXAFUAOQBXADkAWABZAFYA
RQBFAFcAWABFAFgAWgBFAFoAWQB5hgAAKgAqAL791P9z/tT/c/5fAf7+1P80/dT/aPy0/jT9tP40/Qb/p/2b/Sf8aP1N/Hf8Tv/5
/F7/mPy//7j8v/9g/NkDYPzZA0/9VgJP/VYCBQKvAwUCrwP2Aun/9gLp/wUCTAEFAg8AT/2i/7b+5P58/hn/0f2K/rz9iv4sAor+
oAOq/aADqv0sAmj8LAI0/V8Bvv1fAaf9Bv9MAU/9/v5fAcP/LAKK/gb/w/8G/wAAAQACAAMABAAFAAUABgAHAAgACQAKAAgACgAL
AAsADAANAA0ADgAPAA0ADwAQAA0AEAARABIAEwAUABIAFAAVABUAFgAXABgAGQAaABgAGgAbABgAGwAcAB0AHgAfAB0AHwAgACEA
BQAEACEABAAiACEAIgAjACMAAAACAAMABQAHAAMABwAkAAMAJAAIAAsADQARABIAFQAXABIAFwAlACAAIQAjACAAIwACACAAAgAm
ABEAEgAlAB0AIAAmAAsAEQAlAAsAJQAYAAsAGAAcACcAHQAmACcAJgADAAgACwAcAAgAHAAoACkAJwADAAMACAAoAAMAKAApAE5R
AABDAEMAQ//o/0oA6P9lAPMA6QHo//v96P8G/QX/Av8F/6H+YP5F/gH+Dv7W/T79Zf0n/Av9evyi/Lr8MPwy/VT8Av6m/Fz+1fz0
/j79M/95/Zz/+f3G/z/+CADX/g4AF/00AKr8ZgB8/LEAX/xWAVD81gJS/CgDXvxnA3v8qQPL/MUDHv3ZA4v9YAOu/fYC4/3iAmH9
vwI5/cwBBf8/AYH+1gEC/koCgP3wAiD+fQKT/usBBf/wAgX/8ALTAXQAmQLqAccCPgMCA5MC0ANHAZUDu/9mA2D8KgOE/MMCm/xW
Amv/gAJp/9MBBv3TAfv98wBg//MAbwDTAekB8wBMATT9IgE7/QwBTf0EAX79BAEF/wAAAQACAAMABAAFAAMABQAGAAMABgAHAAMA
BwAIAAMACAAJAAMACQAKAAoACwAMAAoADAANAAoADQAOAAoADgAPAAoADwAQAAoAEAARAAoAEQASAAoAEgATAAoAEwAUAAoAFAAV
ABUAFgAXABUAFwAYABUAGAAZABUAGQAaABoAGwAcABoAHAAdABoAHQAeABoAHgAfABoAHwAgACEAIgAjACEAIwAkACUAJgAnACUA
JwAoACUAKAApACUAKQAqACUAKgArACsALAAtAC4ALwAwAC4AMAAxAC4AMQAyAC4AMgAzAC4AMwA0AC4ANAA1AC4ANQA2AC4ANgA3
AC4ANwA4ADkABQAEADkABAA6ADkAOgA7ADsAAAACAAMACgAVACAAIQAkACUAKwAtADwALgA4ADgAOQA7ADgAOwACADgAAgA9ABoA
IAAkABoAJAA+ABoAPgA/ABoAPwBAADwAOAA9ABUAGgBAABUAQABBABUAQQBCAC0APAA9AC0APQADAAMAFQBCAAMAQgAlAAMAJQAt
AKteAABAAEIAQQDK/zAByv8wATEAWP43/jT/0/40/zr/QQA6/0EA0/4wAdP+MAE6/1AC0/5BADf+QQDS/cP90v3D/Qn9QQAJ/UEA
JPwwAST8MAEJ/d8DCf3fA9L9MAHS/TABKwGWAysBlgPoATAB6AEwAVwCzgNcAs4DOAPWADgD1gDcA9D/3APQ/zgDSfz//CH8t/yL
/Hf86vwo/Bf9d/xf/Sj9o/1O/sj92v9BAOgBHf7oAR3+KwFBACsBWP7LADT/yv80/zEAQQAxAFACOv8wATf+iPyb/cv9XAJBAMsA
UAIxAFACyv83Azf+NwPLALH8Q/4wAcsAyvzw/tv8PwDc/DgDQQBcAgAAAQACAAMABAAFAAYABwAIAAYACAAJAAoABAADAAoAAwAL
AAoACwAMAAwADQAOAAwADgAPAA8AEAARAA8AEQASABIAEwAUABIAFAAVABYAFwAYABYAGAAZABoAGwAcABoAHAAdAB0AHgAfAB0A
HwAgACEAIgAjACEAIwAkACEAJAAlACEAJQAmACEAJgAnACEAJwAoACkAKgArACkAKwAsAC0AAwAuAC0ALgAvAC0ALwAwADAAAAAC
AC4AAwAFAC4ABQAGAC4ABgAJAC4ACQAxAAwADwASAAwAEgAVAAwAFQAyABkAGgAdABkAHQAgADMAIQAoADMAKAA0ADUALQAwADUA
MAACADUAAgA2ADcALgAxAAoADAAyAAoAMgA4AAoAOAA5ABYAGQAgADoAMwA0ACwANQA2ADEACgA5ADsAFgAgADwAOgA0ADcAMQA5
AD0APAA0ADYANwA5ADYAOQA7AD4APQA0AD4ANAA/ACwANgA7ACAAPgA/ACkALAA7ADsAIAA/ADsAPwApAFZuAABHAEUAnvxY/V78
zPxD/Uz8xP2W/Tr+7v5x/XL/OQFu/xwCsgEcAsUCGgK+/xwC1QDfAtUA3wK+/x0BfP7aAJH92gArABEAKwARAGwBAgFsAQIBUQIR
AFECEQCoAyz/qAMs/1ECHf5RAh3+bAEs/2wBLP8rAFr+KwBa/sb8MP8t/jD/U/8AAFP/AAAt/jD/xvww/1T9jgD8/FIArPwNAS78
cgHE/LsBbv3sASX+CQLh/rsCGP0HAhz9NQK1/FICTPz4AlL8bAN2/KcDsfy4A+P8vwMj/T8BowPfAsUC3wKyAb8AVP3cAij9wAOj
A98C4f6d/T8Bx/ylAUD88AD2/I8Aiv0lABn+7ADw/WUDG/3SA5D8HwNG/bkC2P1JAmv+DgMAAAEAAgAAAAIAAwAAAAMABAAAAAQA
BQAGAAcACAAHAAYACQAHAAkACgAHAAoACwAMAAkABgAMAAYADQAOAA8AEAARABIAEwARABMAFAAUABUAFgAUABYAFwAXABgAGQAX
ABkAGgAbABwAHQAbAB0AHgAbAB4AHwAbAB8AIAAhAB4AHQAdACIAIwAkACUAJgAkACYAJwAkACcAKAAkACgAKQAkACkAKgArACwA
LQArAC0ALgArAC4ALwArAC8AMAArADAAMQArADEAMgArADIAMwA0AAYACAA0AAgANQA2AAcACwARABQAFwARABcAGgARABoAGwAR
ABsAIAARACAAIQAhAB0AIwAhACMANwA3ACQAKgA4ACsAMwA4ADMAOQA5ADQANQA5ADUANgA5ADYACwA5AAsADAAQABEAIQAQACEA
NwA6ADgAOQA6ADkADAAOABAANwAOADcAKgAqADoADAAqAAwADQAqAA0ADgA7ADwAPQA7AD0APgA7AD4APwA7AD8AQABBAEIAQwBB
AEMARABBAEQARQBBAEUARgBteQAAXQBdABYDZ/0LAk7+OwHV/R0CBP3MAjn8rQPE/MD94vxr/q/9of4H/qf9UP5i/ej9CP2G/aH8
L/0y/Of8Av1B/IgAgf4rA4H+KwNk/+b8ZP/m/IH+iP+B/l7/AP1c/gX9jf6Y/K7+Jvxd/yj8zv80/CoAUfxnAIL8fwC3/IgA/vyD
/wv9GwAAA5IA4AHaAGABLAHsANz8WgAQ/AcATvy8/5T8RP8b/X3/m/3B/xL+DwCC/mgAgv4MAJ4BDACeAXAA/gEdAGkC0//gApP/
YQNd/6kDzP//Ay8AhwNaABoDjgBbAhIBHgP6AcAD+wIeA20D7gJeAyYBXgMmAbQCxQDFA+3/mQMKADADj/9kA2f/WgOQ/loDv/6w
A9T92gOJ/VQDIv3MAqD8SgIO/pICJf6yAg7/sgLF/iECAfzTAWD9zwGs/RsCGf5CAVT8iAGd/DAB4PxiAQL/7ABz/4cBvP8KApT9
zQBm/pgBNwGQAncBHAJjApACwQGyAQAAAQACAAAAAgADAAAAAwAEAAAABAAFAAYABwAIAAYACAAJAAYACQAKAAYACgALAAYACwAM
AAYADAANAAYADQAOAA8AEAARAA8AEQASABIAEwAUABUAFgAXABUAFwAYABUAGAAZABUAGQAaABUAGgAbABUAGwAcABUAHAAdABUA
HQAeAA8AEgAUAA8AFAAfAB8AFQAeAB8AHgAPACAAIQAiACAAIgAjACQAJQAmACQAJgAnACQAJwAoACQAKAApACQAKQAqACQAKgAr
ACsALAAtACsALQAuAC4ALwAwAC4AMAAxAC4AMQAyAC4AMgAzAC4AMwA0AC4ANAA1AC4ANQA2AC4ANgA3AC4ANwA4AC4AOAA5AC4A
OQA6AC4AOgA7ADsAPAA9AD0APgA/AD0APwBAAD0AQABBAD0AQQBCAEMARABFAEMARQBGAEMARgBHAEMARwBIAEMASABJAEMASQBK
AEMASgBLAEwASQBIAEgATQBOAEgATgBPAFAATgBNAFAATQBRAFEAUgBTAFQAVQBWAFQAVgAgAFQAUwBXAFQAVwAkAFQAJAArAFQA
KwAuAEIAQwBLAEIASwBMAEwASABPAEwATwBYAFAAUQBTAFAAUwBUAFAAVAAgACMAVAAuAFgAUAAgACAAIwAuAEwAWAAgAEIATAAg
AEIAIABZAFoAWQAgAFoAIAAuAD0AQgBZAD0AWQBbAFwAWgAuADsAPQBbAFsAXAAuAFsALgA7AFKRAABDAEMACP1U/k/85Pwy/Vf8
yv2i/Vj+/P6O/Yr/CwIqAAUC+ABGAfgASQH7/1UBvv9tAZH/kQF0/8YBY/+tAl7/k/44/Hj/av14/wL+eP84/Hj/kvytApL8rQI6
/J4DOvyeA9IBMQKTAtUDkwLVA3gDXv54A17+CQMC/cgDcfwPA8n9OQJe/gUDXv6TAun/kwLp/9IBxQDSAcUAkwKT/tIBeP+9/3j/
+AARAPgAeP/W/nj/af/M/xX/KABQ/2wAk/+sAAIAyQB1AM4A+ABkAiQArQIC/lABkwJQAdIBEQDFAAYAbADo/ygArQIqAK0C1v6t
Amr9sP/n/zEC0gGtAvgAHf7jALj8nAEr/N8Aiv0TAAAAAQACAAAAAgADAAAAAwAEAAAABAAFAAYABwAIAAYACAAJAAYACQAKAAYA
CgALAAYACwAMAAYADAANAAYADQAOAA8AEAARAA8AEgATABQAFQAWABQAFgAXABgAGQAaABgAGgAbABgAGwAcABwAHQAeABwAHgAf
ABwAHwAgACAAIQAiACIAIwAkACIAJAAlACYADwAnACYAJwAoACYAKAApAA8AKgArACsALAAtACsALQAuACsALgAvACsALwAwACsA
MAAxADIABgAOACoADwARACoAEQAzABAADwATABAAEwAUABgAHAAgACAAIgAlACAAJQA0ADUAJgApADUAKQA2ADUANgA3ADUANwA4
ACcADwArADkAMgAOADoAKgAzADsAEAAUADsAFAAXABgAIAA0ABgANAA1ABgANQA4ABgAOAA8ADwAJwArADwAKwAxADMAOwAXABgA
PAAxADoAMwAXAD0AGAAxAD0AMQA+AA4AOgAXABcAPQA+ABcAPgA5ABcAOQAOAD8AQABBAD8AQQBCAIhbAAApACMAxP7I/gX+mf87
/Rn/9v07/nr+ZP1R//X9Fv9a/qkBwwCpAcYBpQDGAaUAwwBU/MMAVPzO/6UAzv92AB/9HP8j/Vj/j/xy/yX8TwAp/NgAOPwpAU/8
ZgFy/IIBkvyeAdH8qQFJ/akBzv+sA87/rAPDAKAAMf2BANsDdP/bA3T/DQN6/A0DevwZAXr9GQF6/SACcwIgAnMCGQGAAxkBgAMN
A4EADQMAAAEAAgAAAAIAAwAAAAMABAAAAAQABQAAAAUABgAHAAgACQAHAAkACgAKAAsADAAKAAwADQAOAA8AEAAOABAAEQAOABEA
EgAOABIAEwAOABMAFAAOABQAFQAOABUAFgAOABYAFwAOABcAGAAZABoAGwAZABsABwAZAAcACgAZAAoADQAZAA0AHAAcAA4AGAAc
ABgAGQAdAB4AHwAgACEAIgAgACIAIwAgACMAJAAkACUAJgAkACYAJwAkACcAKAAoAB0AHwAfACAAJAAfACQAKABeeQAAOQA7ACoB
3AAcAtwAHAKSAZ3+VQAW/ycBdf8GAun+YAK//lYCaf5WAmn+2gNz/doDc/1WAnX8VgJ1/HMBQf5zAcL8lP8n/CX/aPy1/p38Nf5z
/eb+c/0m/Gn+Jvxp/nL/CP+v/n7/U/9+/xj+YwBK/2MABwAqAQcAKgFK/xwCSv8cAgcAYwAY/mMAav4qAWr+KgEo/BwCKPwcAmr+
5wJq/ucCIv7ZAyL+2QNzAhwCcwIcAtYDKgHWAyoBcwJ+/5b/YwDcAGMAkgEqAZIBU/0gANX9wgDnAkr/5wIHAH7/cwLnApIB5wLc
AAAAAQACAAMABAAFAAMABQAGAAMABgAHAAMABwAIAAgACQAKAAgACgALAAsADAANAAsADQAOAA8AEAARAA8AEQASAA8AEgATABMA
FAAVABMAFQAWABYAFwAYABgAGQAaABgAGgAbABwAHQAeABwAHgAfABkAIAAhACIAIwAkACIAJAAlACYAJwAoACYAKAApACoAKwAs
ACoALAAtAC4ALwAwADEAAAACAAgACwAOADIADwATADIAEwAWADIAFgAYABoAGQAhABoAIQAiABoAIgAlABoAJQAmAAMACAAOAAMA
DgAzAAMAMwAyAAMAMgAYADQAGgAmADQAJgApAC4AAwAYAC4AGAAbADUANAApADYALgAwADYAMAAxADYAMQACADYAAgA3AC8ALgAb
AC8AGwAcAC8AHAAfAC8AHwA1AC0ANgA3ADgALwA1ADgANQApACoALQA3ADcAOAApADcAKQAqAPFtAABaAFAAGv0//k/80fwu/Tz8
1P2H/XH+4P6w/XX/hwGq/4cBfgCPAH4AjwCq/37+qv9+/sn+CADJ/p7+eP0K/i79qv5s/DL/vvyy/yL9JgCW/Y8AGf6PADT8hwE0
/IcBNP7kAa/9TAI1/bwCyvwxA3P8gwPi/OMDQP1kA4v96gLp/XoCVf4aAsn+tQPJ/rUDqv+h/0r+Jv/Y/ZH9MwGd/JcBHfzSAOz8
cQCX/QIAH/7fANICuwLSAh4CtQMeArUDiwOE/osDhP7lAV7/5QFe/7sC9v+7Air/MwFY/vIAnv6YAND+NwAz/1IA0/+XAEUA7QCS
AFYBwADVAVABuwJUAS0BYgHqAH0BuQCpAZgA6AGGACoDhgB0A6cAlwPSALEDEAHKA5oBTAPDAQMD7gH4AnUB5gJRATcCuwJc/08B
pf+RAd8AuwJDAlIBNwJ6Ab7/uAHg/xIC8v1SAwb9zAN1/BQDPv2iAuD9JgJ5/vACAAABAAIAAAACAAMAAAADAAQAAAAEAAUABgAH
AAgABgAIAAkACQAKAAsACQALAAwADQAOAA8ADQAPABAADQAQABEADQARABIADQASABMAEwAUABUAEwAVABYAFgAXABgAFgAYABkA
FgAZABoAFgAaABsAFgAbABwAFgAcAB0AFgAdAB4AFgAeAB8AFgAfACAAIAAhACIAIAAiAAYAIAAGAAkAIAAJAAwAIAAMACMAIAAj
ACQAIAAkAA0AIAANABMAIAATABYAJQAmACcAJQAnACgAJQAoACkAJQApACoAKwAsAC0AKwAtAC4AKwAuAC8ALwAwADEALwAxADIA
LwAyADMANAA1ADYANAA2ADcANAA3ADgANAA4ADkANAA5ADoANAA6ADsANAA7ADwAPQA+AD8APQA/AEAAPQBAAEEAPQBBAEIAQgBD
AEQAQgBEAEUAQgBFAEYAQgBGAEcASABJAEoASABKAEsATAArAC8ATQA0ADwARwBIAEsATgBNADwATgA8AE8AQgBHAEsAQgBLAFAA
QgBQAFEAQgBRAEwAUgBOAE8APQBCAEwAPQBMAC8AUwBSAE8ATwA9AC8ATwAvADMATwAzAFMAVABVAFYAVABWAFcAVABXAFgAVABY
AFkAG2EAAG0AawDu/lX+JP1T/nD8Ef4a/W79Nf7y/fL+Xf2q/Rf9Q/zw/Iz8jPzG/CL8cP5l/Dj/mPz0/9j8rQCX/HQBZPxKAj78
LAMk/HkDrfy9AwX9UQIm/QoBY/3CAfL9EQJH/lYCpP64AQn/jgEB/6L/Af/l/0b/+f9f//L/Yf/SAGL/EQFr/0IBfv92AbP/jAHp
/5oBMQA1AUwA2wByAMwAKgCoABEAZf8jAF//1wB2/tcAd/4oAIb+y/+y/o7/7P5y/9D9pf7oAFX+Z/8C/n7/EwBr/gX/9v+7/XkA
A/7s/aX/VP5EAHT+hwC3/dkAiP2DAEz9MQAC/ej/rPyt/1n9Iv+a/VL/ov/zARIA8wGDAB0CYwB1Ai8A1gKH/vMBxv4OAqn+UgJq
/roCqvxmA938rgKF/bICcP2qAt398wFy/PMBcvxwAGH9cABh/TQBW/80ASv//wDS/6oAVwBLANUA1wBGADQBhAKDAOwB/wBEAYcA
/QHf/4YCNf86A7z/uAJTAH4DUwB+A/MBKQLzAccCywIKAggDGQM2A3EC3gNBAbADz/+MA0D/xQJ6/1sChAI0AcUBAAM0AfMBAAAB
AAIAAAACAAMAAAADAAQAAAAEAAUABgAHAAgABgAIAAkABgAJAAoABgAKAAsABgALAAwADAANAA4ADAAOAA8ADAAPABAADAAQABEA
DAARABIADAASABMADAATABQADAAUABUADAAVABYADAAWABcADAAXABgADAAYABkAGgAbABwAGgAcAB0AHQAeAB8AHQAfACAAHQAg
ACEAHQAhACIAHQAiACMAHQAjACQAJAAlACYAJAAmACcAKAApACoAKAAqACsAKAArACwAKAAsAC0AKAAtAC4ALwABAAAALwAAADAA
MQAAAAUABQAGAAwAHQAkACcAHQAnADIAHQAyACgAHQAoAC4AHQAuADMAHQAzAC8ANAAxAAUANAAFAAwAGgAdAC8AGgAvADAANQA0
AAwAGQAaADAAMAA1AAwAMAAMABkANgA3ADgANgA4ADkANgA5ADoANgA6ADsANgA7ADwANgA8AD0ANgA9AD4ANgA+AD8AQABBAEIA
QABCAEMAQABDAEQARQBGAEcARQBHAEgARQBIAEkASQBKAEsASwBMAE0ATQBOAE8ATwBQAFEAUgBTAFQAUgBUAFUAUgBVAFYAUgBW
AFcAWABZAFoAWABaAFsAWABbAFwAWABcAF0AWABdAF4AWABeAF8AWABfAGAAYQBiAGMAYwBkAGUAYwBlAGYAYwBmAGcAYwBnAEkA
YwBJAEgAYwBIAGgAaQBAAEQARQBJAEsARQBLAE0ATQBPAFEATQBRAFIATQBSAFcATQBXAGoAagBYAGAAagBgAGEAaABpAEQAaABE
AGsARQBNAGoAYwBoAGsAYwBrAGwAbABFAGoAbABqAGEAbABhAGMASGgAAEsASwBj/VoA6v7UACL/HgFyAH4AUP4ZAGz+OQAU/uL/
nvzF/8/8Zf/w/AL/Vf4k/3b/VP92/9D+QfzQ/kH8AP7E/gD+yvwv/Q38Bv1i/KX8qPw6/Gv9dPwp/sL82f4i/Xb/kP12/yf8cgAn
/HIAnf0UASr9ygHH/IsCd/xSAzz8mwOs/PMDEv00Azn9eQJu/cwBsf00AQD+ugMA/roD0P5yAND+cgBg/63/YP+YAKz/pQL8/joD
rP99ATkA2wGiACECHgGTAx4BkwPjAbr/4wEBAEYCOv9+ApICfgKSAgsChAMLAoQDTAN5AEwDeQDZA3v/2QN7/0wDdvxMA3b8CwJf
/QsCX/1+AhD/fgKe/uMBZ/zjAWf8HgEH/h4BMf8NAIP9aP0v/q79EgEeAdAAxwAAAAEAAgADAAEAAAAAAAQABQAGAAcACAAGAAgA
CQAGAAkACgAGAAoACwAMAA0ADgAMAA4ADwAQABEAEgAQABIAEwAQABMAFAAQABQAFQAQABUAFgAQABYAFwAXABgAGQAXABkAGgAa
ABsAHAAaABwAHQAaAB0AHgAaAB4AHwAaAB8AIAAaACAAIQAaACEAIgAaACIAIwAaACMAJAAkACUAJgAkACYAJwAnACgAKQAqACsA
LAAqACwALQAqAC0ALgAqAC4ALwAvADAAMQAvADEAMgAyADMANAA1ADYANwA1ADcAOAA1ADgAOQA5ADoAOwA5ADsAPAA9AD4APwA9
AD8AQAA9AEAAQQBCAEMARABCAEQARQBFAAAAAgADAAAABQADAAUARgBGAAYACwBHABAAFwAXABoAJAAXACQAJwAXACcAKQApACoA
LwA0ADUAOQA0ADkAPAA0ADwAPQA0AD0AQQA0AEEAQgA0AEIARQA0AEUAAgADAEYACwBIAEcAFwAyADQAAgAyAAIASQBKAAMACwAP
AEgAFwAvADIASQAvAEkASgAvAEoACwAMAA8AFwAMABcAKQApAC8ACwApAAsADABjiAAALQArAHcA1wNw/9cDcP+mAlT8pgJU/LUB
Bf+1Aej8EgAT/K7/nvzS/j/9IP/b/Xz/2/1m/bH8NP36/DL89QAE/d4A+f3b/pf92/40AGr/swDs/zkBTADA/6sA2/7nAG/+fAGh
/dcBP/2zAoT8NgMp/IUDpvztAw79MAOF/ZQCBf4VAo7+sAEh/7EC3f+uA7IA1gJOAR4CngBLAfb/1QC1AaEDtQGhA6YCdwCmAmr+
HAGz/Y4ABwHLAAAAAQACAAIAAwAEAAIABAAFAAYABwAIAAYACAAJAAYACQAKAAsADAANAAsADQAOAA4ADwAQABEAEgATABMAFAAV
ABMAFQAWABMAFgAXABMAFwAYABMAGAAZABMAGQAaABMAGgAbABsAHAAdABsAHQAeABsAHgAfACAAIQAiACAAIgAjACAAIwAkACAA
JAAlACYAJwAoACYAKAApACkAAAACACkAAgAFACkABQAqACkAKgArACsABgAKAAsADgAQAAsAEAARABMAGwAfABMAHwAgABMAIAAl
ABMAJQAsABMALAAmABMAJgApABMAKQArABMAKwAKAAoACwARAAoAEQATAE1PAAAkABwAUgFt/Z3+bf2d/n/88gN//PIDbf1IAm39
wgIX/y8D8gAeAh4B2gGJ/6kAHP89AA8BWv/pAK//NP/Y/6790ADi/Zz+ugL3/ocDDP7VA6j99wIs/SUCovxoAQ78ygCU/MP/QP2I
AED9K/ww/iv8MP7wAbUBvgO3AL4DtwBfAsf+XwLH/nABxgNwAcYDXwK1AV8CAAABAAIAAAACAAMAAwAEAAUABQAGAAcABQAHAAgA
BQAIAAkABQAJAAAABQAAAAMACgALAAwACgAMAA0ACgANAA4ACgAOAA8AEAARABIAEAASABMAEAATABQAEAAUABUAEAAVABYAEAAW
ABcAEAAXABgAGAAZABoAGAAaABsAGAAbABAAHAAdAB4AHgAfACAAHgAgACEAIQAiACMAIwAcAB4AIwAeACEA8lYAAAwADAB8/FH8
eP2X/Xj9xgJ4/VH8eP2u/HsCrvx7AlH8hANR/IQDrwN8/K8DewLGAnsCl/0AAAEAAgAAAAMABAAFAAYABwAFAAcACAAJAAAAAgAJ
AAIACgABAAAABAABAAQABQAIAAkACgAIAAoACwALAAEABQALAAUACADDgAAALQAxAF/9Wvxf/lj/X/60/1/+Tf5f/qr+X/5a/F/+
mf2BATH9TQAy/XwAyPycAFz8ngFi/PIBb/w2Aob8ZwKp/H4Cx/ySAgP9X/1xAJYBtP+WAar+lgGZ/ZUBSP2ZAnEAlgFY/5YBTf57
/4sCbACLAmwA9ALb/MoA0P18AdD95wF7/+cBe/98AWwAfAFsAOcBIwJ8ASUDygAlA6YD2/ymA9D9iwLQ/fQCe//0AiMC5wEjAvQC
IwKLAgAAAQACAAAAAwAEAAAABQAGAAcACAAJAAcACQAKAAcACgALAAcACwAMAAcADAANAAcADQAOAAcADgAPAAcADwAQABEAAAAC
ABEAAgASAAEAAAAEAAEABAATAAMAAAAGAAMABgAUABUABwAQABUAEAAWABYAEQASABYAEgAXABcAAQATABgAAwAUABQAFQAWABYA
FwATABYAEwAYABYAGAAUABkAGgAbABwAHQAeAB8AIAAhAB8AIQAiACMAHQAcACMAHAAkACMAJAAlACYAHAAnACYAJwAoACYAKAAp
ACkAGQAbACcAHAAeACcAHgAfACcAHwAiACcAIgAqACoAIwAlACUAJgApACUAKQAbACUAGwArACUAKwAsACwAJwAqACwAKgAlAHBT
AAAjAB8AAQBHAwEAKPz/ACj8/wBNAnMCTQJLAk7+ZAFS/p4B0P3CAUj9YwJO/csCYf0eA4j9UwPG/WgDBf5wA1P+cQNHA3ICa/5m
Alb+tP6NAsr/AAP6/tgDHf5mAxX9+wKP/C4Dj/zn/I395/yN/Y39lP+N/ZT/gf6N/YH+jf0eAJD/HgCQ/xIBjf0SAY39LgIAAAEA
AgAAAAIAAwAAAAMABAAFAAYABwAFAAcACAAFAAgACQAFAAkACgAFAAoACwAFAAsADAAFAAwADQAFAA0ADgAPAAAABAAPAAQAEAAR
AAUADgAOAA8AEAAOABAAEQASABMAFAASABQAFQASABUAFgAWABcAGAAWABgAGQAWABkAGgAaABsAHAAaABwAHQAeAB8AIAAeACAA
IQAiABIAFgAWABoAHQAWAB0AHgAWAB4AIQAWACEAIgDxggAAPQA5AGv/S/92AEv/eABWAPQBS/9J/Ev/Sfxi/h3/Yv66/vf9H/6V
/UP9QP0a/Pn8dPyO/Lj8I/z0/Xz85f7p/JT/Zv0KAPH9nwBI/VgBxPw6AmP8SAMj/I8DnfzmAwz95AI3/QsCfv1aAeH90ABi/q8D
Yv6vA0v/8gJL/3gAMAF4AAICb/8CAm//MAES/TABEv1L/wb+S/8G/lYAb/9WAPQBVgDyAjAB9gE5A/YB3QP8AN0D/AA5A/H+OQPx
/t0D+f3dA/n9OQNe/DkDXvxZAvn9WQL5/Z4B8f6eAfH+WQL8AFkC/ACeAfYBngH2AVkClgNZApYDOQMAAAEAAgADAAQABQADAAUA
BgADAAYABwADAAcACAAJAAoACwAJAAsADAAJAAwADQAJAA0ADgAJAA4ADwAJAA8AEAAQABEAEgAQABIAEwAQABMAFAAQABQAFQAV
ABYAFwAVABcAGAAVABgAGQAaABsAHAAaABwAHQAeAB8AIAAeACAAIQAiACMAJAAiACQAJQAiACUAJgAmAAAAAgAIAAkAEAAQABUA
GQAQABkAGgAhACIAJgAhACYAAgAhAAIAJwADAAgAEAADABAAGgADABoAHQADAB0AKAAeACEAJwAnAAMAKAAnACgAHgApACoAKwAp
ACsALAAtAC4ALwAtAC8AMAAwADEAMgAwADIAMwAzADQANQAzADUANgA3ADgAOQA3ADkAOgA6ADsAPAA6ADwAKQA6ACkALAA6ACwA
LQA6AC0AMAAwADMANgAwADYANwAwADcAOgAEaAAAPAA4AIAACgCAABMBfv8TAX7/CgCO/AoAjvwm//P+Jv/m/JP9FPw6/XT80vzH
/GD8h/3B/D7+O/3n/sr9fv9r/n7/J/yAACf8gABz/hcB0P2/AT79dQLD/DUDYvyJA9j87AND/RoDmf1VAgr+pAGR/g8BJv9/Ayb/
fwMKAF/+jv6t/Qb+VwAqA/P/2QMT/40Dbv/YAqj/MQIO/jECnf50AkX+FwPH/bkD7PxVA1T9xAKj/TECffwxAn38ZwBx/WcAcf1I
AY8CSAGPAmcAjQNnAI0DMQJIAjECQAN6AyYCzgO7AQEDOQE/AmEBMQKu/zEClwCAAgAAAQACAAAAAgADAAMABAAFAAMABQAGAAcA
CAAJAAcACQAKAAcACgALAAcACwAMAAcADAANAAcADQAOAA4ADwAQAA4AEAARABEAEgATABEAEwAUABEAFAAVABEAFQAWABEAFgAX
ABEAFwAYABEAGAAZABEAGQAaABEAGgAbABsAHAAdABsAHQAAABsAAAADABsAAwAGABsABgAeABsAHgAfABsAHwAHABsABwAOABsA
DgARACAAIQAiACAAIgAjACAAIwAkACUAJgAnACUAJwAoACUAKAApACUAKQAqACUAKgArACsALAAtAC0ALgAvADAAMQAyADAAMgAz
ADAAMwA0ADQANQA2ADQANgA3ADQANwA4ADQAOAA5ADoAOwAgADoAIAAkACUAKwAtACUALQAvACUALwAwADAANAA5ADAAOQA6ADAA
OgAkADAAJAAlAGlYAAA4ADYAbAEj/RYCI/0WAlL+jAIj/Sj+I/0o/kD85ANA/OQDI/1rAyP9Cf8b/wn/I/3d/yP93f9S/k8AUv5P
ACP9+QAj/fkAUv5sAVL+jAJS/msDG/9w/3r/VwA5AFcA2gAdAjkAEgN6/xIDlwEQAAICxQMCAsUD3wJ7AN8CtgCHA7r/wAOK/zED
TP+qAsf+4gGp/r8B//3GAf/9ngMY/Z4DGP3GAUr8xgFK/NYAGP3WABj9m/4c/EH+bfxA/ej+Vv6x/j////31/v/91gCp/tYAqf5O
AS3/1ABw/xwBHQLaAM//lwEAAAEAAgADAAQABQADAAUABgAGAAcACAAJAAoACwAJAAsADAAJAAwADQANAA4ADwANAA8AEAARAAAA
AgASAAMABgASAAYACAASAAgAEwASABMACQAJAA0AEAAJABAAEQAJABEAAgAJAAIAEgAUABUAFgAXABUAFAAXABQAGAAXABgAGQAa
ABsAHAAaABwAHQAaAB0AHgAaAB4AHwAaAB8AIAAaACAAIQAaACEAIgAaACIAIwAkACUAJgAkACYAJwAnACgAKQAnACkAKgArACwA
LQArAC0ALgAuAC8AMAAxADIAMwAzADQANQA1ABQAFgA1ABYANgA2ABcAGQA2ABkANwA3ABoAIwA3ACMAJAA3ACQAJwArAC4AMAAr
ADAAMQAzADUANgAzADYANwAzADcAJwAzACcAKgAqACsAMQAqADEAMwAEUQAAWQBRAKYAHP2mABf+wf8X/sL/+fzM/6789f9h/EcA
OPyaAC38xAEr/AkCMPxAAkD8awJf/IwCjvyjAtL8swIs/UkCS/3uAXn93wER/dUB/vyuAPz8vgHw/MgA8Pwn/8j8fP9v/aT/1v3g
/iP+jv5u/Vb+HP0X/tj8zf5V/LsDQ/1AA+H98AI4/jUC1P3MAhP9NQNc/P8DzfwM/3H++v/l//r/OwD6/wj/+v9g/1kCCP+ZAHH+
bQBP/vkA4P1jAW39BQLt/XwBcf4M/9IAWQI7AFkCYP9SA9IAWQLl/1IDcf4G/tsBrf4eA9z+iwPz/dcDkv3+Ahr9MAKS/HYBAfza
AEr8VwCE/Nb/Fv18ABb9KfwG/in8w/43A8P+gAL2AYAClwDlAVIAgAK5/4ACb/9yAqz/5QFv/uUBb/4iAeMDIgHjA+UBpALlAf4C
gAKmA4ACpgM3A6IBNwOiAc4DpADOA6QANwO7AeUBAAABAAIAAAACAAMAAAADAAQAAAAEAAUAAAAFAAYAAAAGAAcABwAIAAkABwAJ
AAoABwAKAAsABwALAAwABwAMAA0ABwANAA4ADwAQABEADwARABIAEwAAAAcADgAPABIADgASABQAFQATAAcABwAOABQABwAUABUA
FgAXABgAFgAYABkAFgAZABoAFgAaABsAFgAbABwAFgAcAB0AHgAfACAAHgAgACEAHgAhACIAHgAiACMAHgAjACQAJQAmACcAJQAo
ACkAKgAoACUAKgAlACsAKgArACwALQAuAC8ALQAvADAAMQAlACcAMQAnADIAJgAlACkAJgApADMALAAtADAANAAxADIANAAyADUA
NQAmADMAKgAsADAAKgAwADYAKgA2ADQANAA1ADMANAAzACoANwA4ADkANwA5ADoANwA6ADsANwA7ADwANwA8AD0ANwA9AD4ANwA+
AD8ANwA/AEAANwBAAEEANwBBAEIANwBCAEMARABFAEYARwBIAEkARwBJAEoARwBKAEsASwBMAE0ASwBNAE4ATgBPAFAAUQBSAFMA
UQBTAFQAVABVAFYAVABWAFcAVwBEAEYARwBLAE4AUABRAFQAVABXAEYAWABHAE4AWABOAFAAUABUAEYAUABGAFgAoFIAADIAMAC4
AGH8qQHl/akBBgK4AuX9qQFh/KkB9Py4AvT8uAJw/LQDcPy0A/kCuAD5ArgCBgJ6/nECfP7LA4X9ywOD/XECi/xxAov8ewGA/XsB
tPx//Uz87vyy/Jr8Bf01/H393vyu/Tz9/f0K/kj+Z/9l/mkAyP5V/fT9Xf0n/t/8O/5h/AX/Yvx4/3z8xf+3/O3/9Pz7/xv9EQCQ
/SgArf5CAHECX/2s/yD9gP7e/M/9dP57Aef+YP0B/3z9Sv97ART/q/06/0X/I/8C/gAAAQACAAMAAQAAAAAABAAFAAYABwAIAAYA
CAAJAAoAAAACAAoAAgALAAMAAAAFAAMABQAGAAMABgAJAAkACgALAAkACwADAAwADQAOAAwADgAPAA8AEAARAA8AEQASABMAFAAV
ABMAFQAWABMAFgAXABMAFwAYABMAGAAZABMAGQAaABMAGgAbABwAHQAeABwAHgAfABwAHwAgABwAIAAhABwAIQAiABwAIgAjABwA
IwAkABwAJAAlACUAJgAnAAwADwASAAwAEgAoAAwAKAApACoAEwAbACoAGwArACwAHAAlACkAKgArAC0ALAAlAAwAKQArAAwAKwAu
AC8ALQAlAC8AJQAnACcADAAuACcALgAwACcAMAAxACcAMQAvAJxnAAA0ADYAf/9TAooAUwKKANgCJP04ACv+CgEr/pABf/+QAX//
CgGKAAoBigCQAdgBCgF//zgAf/+6/1b8uv9W/NX+xv7V/tH8pP0V/GH9cvz7/MH8j/x+/eH8Nv5K/eP+xv1//1D+f/9W/IoAVvyK
AFv+JgHT/dMBWP2JAu/8QQOc/I8DDP3rA3L9NQOy/YICBf7ZAWj+QgHV/q4D1f6uA7r/igC6/yT9qgMr/lMCK/7YAn//2ALYAZAB
iP37/YoAOADrAqoD2AHYAtgBUwIy/mL+6wI4AAAAAQACAAMABAAFAAYABwAIAAYACAAJAAoABAADAAoAAwALAAoACwAMAAwADQAO
AAwADgAPABAAEQASABAAEgATABAAEwAUABAAFAAVABAAFQAWABAAFgAXABcAGAAZABcAGQAaABoAGwAcABoAHAAdABoAHQAeABoA
HgAfABoAHwAgABoAIAAhABoAIQAiABoAIgAjABoAIwAkACQAJQAmACQAJgAnACgAAwApACgAKQAqACgAKgArACsAAAACACkAAwAF
ACkABQAGACkABgAJACkACQAsAC0AEAAXABcAGgAkABcAJAAnABcAJwAuAC8AKAArAC8AKwACAC8AAgAwAC8AMAAxADEAKQAsADIA
LQAXADMALwAxADMAMQAsADMALAAKAA8AMgAXAA8AFwAuAC4AMwAKAC4ACgAMAC4ADAAPAKiMAABGAEYAZv2F/Vr+7P9a/kYAWv4F
/1r+Xf9a/hr+Wv52/usBGv6f/oX9kf0d/Vf80vwS/Rn8a/6P/BL/2/yk/yz94v6F/VIBhf2PABX9xQGV/LMCHPzZA438xAIG/XgB
hf1m/dwA6wFGAOsBXf/rAXb+I/5O/eoC3ADrAez/6wEF/+oChf2wABkDsADFA73/xQPD/9IB6/9uASAARAFtACoB2AAeAc4CHgEf
AygBXgNBAZ4DhQG5A8wBygMsAlsDTAL2AnsC4QIOAtEC+QGwAF4CFgKbAl8D9QKoApsD8AFgA6wC6gG1AAsCAgHpAcgA9QGu/tEC
YP+OA37+5wMG/moDdP32AtH8kAIn/DwC2vyIAbz9EgK8/RABrv4QAQAAAQACAAAAAwAEAAAABQAGAAcABQAAAAcAAAAIAAkACgAL
AAkACwAMAAkADAANAAkADQAOAAkADgAPABAAEQASABAAEgATABAAEwAUABAAFAAVABAAFQAWABcAAAACABcAAgAYAAEAAAAEAAEA
BAAZAAMAAAAGAAMABgAaABsACQAPABwAFwAYABwAGAAdAB0AAQAZAB4AAwAaAAgAGwAPAB8AHAAdAB8AHQAZAB8AGQAeAB8AHgAa
AB8AGgAHAAcACAAPAAcADwAQAAcAEAAWAAcAFgAfACAAIQAiACAAIgAjACAAIwAkACAAJAAlACAAJQAmACYAJwAoACYAKAApACYA
KQAqACYAKgArACYAKwAsACYALAAtAC4ALwAwAC4AMAAxADIAMwA0ADIANAA1ADIANQA2ADIANgAgADIAIAAmAC0ALgAxAC0AMQA3
ADgAMgAmACYALQA3ACYANwA5ACYAOQA6ACYAOgA4ADsAPAA9ADsAPQA+ADsAPgA/ADsAPwBAADsAQABBADsAQQBCADsAQgBDADsA
QwBEADsARABFALKKAABMAEgAdvxXAHb8mv/d/pr/3f5XAP0AXgLVAV4C1QHkAmz/TwBKABYBSgCfAf0AnwH9ABYB1QEWAdUBnwGO
AhYB7gBPAO4A0/8t/9P/Lf/2/ooA9v5y/DX/cvxj/EL9fP1C/W7+D/5u/g/+fP1C/WP8Qv21/OH+tfzh/k79Nf/0/H3/lfzh/+D8
QQA6/e4AEf7uAEj85AFI/OQBJv6JAkz9PwOg/I0DBP3pA139eAOt/QoDEP6kAoD+SwL2/qgD9v6oA9P/5AHT/2z/rANKAF4CSgDk
Av0A5AKOAp8BMgB+/uH+Nf/kAU8AdwOsA44C5AKOAl4C4f5f/XcDTwBZ/639y/8O/nb8dwF2/LgA3f64AN3+dwEU/58CF/yfAhf8
2AEU/9gB2f64A378uAN+/PsC2f77AgAAAQACAAAAAgADAAQABQAGAAcACAAJAAoACwAMAAoADAANAA4ACAAHAA4ABwAPAA4ADwAQ
ABAAEQASABAAEgATABQAFQAWABQAFgAXABQAFwAYABkAFgAVABUAGgAbABsAHAAdAB4AHwAgAB4AIAAhAB4AIQAiACIAIwAkACIA
JAAlACUAJgAnACUAJwAoACUAKAApACUAKQAqACUAKgArACUAKwAsACUALAAtAC0ALgAvAC0ALwAwADEABwAyADEAMgAzADEAMwA0
ADQABAAGADIABwAJADIACQAKADIACgANADIADQA1AA4AEAATAA4AEwA2ADcAFAAYADcAGAAZABkAFQAbABkAGwAdAB0AHgAiACIA
JQAtACIALQAwACIAMAA4ADkAMQA0ADkANAAGADkABgA6ADkAOgA7ADsAMgA1ADwANwAZADwAGQAdADwAHQAiAD0AOQA7AD0AOwA1
AD0ANQAOAD4APAAiADgAPQAOADgADgA2ADgANgA/AD8APgAiAD8AIgA4AEAAQQBCAEAAQgBDAEQARQBGAEQARgBHAEgASQBKAEgA
SgBLAL2CAAA7ADcA/v2n//X+p//1/rEA+gCn/2L8p/9i/MD+ov/A/ir9d/1H/DX9n/zL/Ob8WPwD/sb8Hv9W/SIA//36ALf+ygAS
/Wv/Ff2h/5/8x/8m/OQAL/xBAT78jQFY/M8BjfzwAeH89gHA/rkDwP65A6f/9gGn//YBsQBGA7EARgOUAfP8lAHz/LEA/v2xAAz+
0v3xAB/9+gCxAOL+Qf76AD/9+AFLA/gB2gP8ANoD/ABLAxX/SwMV/9oDG/7aAxv+SwNo/EsDaPxqAhv+agIb/ssBFf/LARX/agL8
AGoC/ADLAfgBywH4AWoCtQNqArUDSwMAAAEAAgADAAQABQADAAUABgAHAAgACQAHAAkACgAHAAoACwAHAAsADAAHAAwADQAHAA0A
DgAPABAAEQAPABEAEgAPABIAEwAPABMAFAAPABQAFQAPABUAFgAPABYAFwAYABkAGgAYABoAGwAcAB0AHgAcAB4AHwAfACAAIQAh
AAAAAgAiAAcADgAjAA8AFwAjABcAGAAjABgAGwAjABsAHAAfACEAAgAfAAIAJAAlACIADgAmACMAHAAcAB8AJAAcACQAAwAGACUA
DgAOACYAHAAOABwAAwAOAAMABgAnACgAKQAnACkAKgArACwALQArAC0ALgAuAC8AMAAuADAAMQAxADIAMwAxADMANAA1ADYANwA1
ADcAOAA4ADkAOgA4ADoAJwA4ACcAKgA4ACoAKwA4ACsALgAuADEANAAuADQANQAuADUAOAA5ZQAASABIADv/PwM2/D8DNvxWAkf+
VgJH/hYBNPwWATr8Iv5e/K79jPx9/c78X/0o/VL9w/5X/Qb/b/06/5r9Yf/e/Xz/PP6P/7n+Fv/i/q7+Gv+e/nf+gP5F/kf+MQBH
/uz/O//s/zv/OgC0/9n/EwBZAGgAVP/SAGr+WP9G/bL+AP0H/5P8S/8i/Or/bPx3AMH89QAi/WUBjf3BASb9KQLJ/J0Cd/weAzD8
bAOn/MwDD/1GA1D9zwKg/WUC/v0HAmr+XgIS/6YCzf/gAp0ADQOBAasDgQGrA28CBAFvAloBrgNSAN4DIwAQA+T/SwKX/5YBO//3
ACn9MQDp/5r9WP4+/nD9Pv45/Uz+Kv2A/mcA+/29AIEBCQKBAQYBYgDLAVwAbQFf/wAAAQACAAAAAgADAAAAAwAEAAUABgAHAAUA
BwAIAAUACAAJAAUACQAKAAoACwAMAAoADAANAAoADQAOAAoADgAPAAoADwAQABEAEgATABEAEwAUABUAFgAXABUAFwAYABgAGQAa
ABoAGwAcAB0AHgAfAB0AHwAgAB0AIAAhAB0AIQAiAB0AIgAjAB0AIwAkACQAJQAmACQAJgAnACQAJwAoACQAKAApACQAKQAqACQA
KgArACQAKwAsACQALAAtACQALQAuACQALgAvACQALwAwACQAMAAxACQAMQAyADIAMwA0ADIANAA1ADUANgA3ADUANwA4ADUAOAA5
ADUAOQA6ADsAAAAEADsABAAFABAAEQAUADwAFQAYADwAGAAaAD0AHQAkADIANQA6AAoAEAAUAAoAFAA+AAoAPgA/AAoAPwBAAAoA
QABBAAoAQQA8AEIAPQAkAAUACgA8AAUAPAAaABwAQgAkABwAJAAyADsABQAaADoAOwBDADoAQwBEAEUAQwA7AEUAOwAaAEUAGgAc
ADIAOgBEADIARABGADIARgBHAEcARQAcAEcAHAAyALBoAABiAF4AI/4UAID+X//k/ur/Av8SACP+KwEj/lEByf5RAcn+OgIj/joC
I/7aAzr92gM6/ToCV/w6Alf8UQE6/VEBcfwJ/xj8fP5l/O39jvyF/en8LP46/fr+Ov0m/CP+Jvw6/TIBBf1yAMH8tf9ZAn0BxgN9
AcYDYAINA2ACVAJgAlYC2gNtAdoDcgFgAgb/YAIG/30BeAF9AZYBkf/OAfT9IgEQ/3wBEP98Aer/IgHq/yIBOAFjADgBYwDq/wgA
6v8IADQBS/80AUv/6v/k/hD/R/8Q/8L+LP2E/tT82v6c/CT/WPxs/8D8uv9p/en/G/4EABD/YwAQ/2MAIP0JASD9iADE/DUBOfyr
AZf8FQIC/WECfPytAkD88AIz/DYDOvyGA2n8vAPL/OgDtf2AA/X9PgMz/iwDWf0eAyT9DQMT/bMC2f0OA4H+WwM7/5sDBgDOA+IA
/gL/AMkCEAB+AjX/8f6I/fYCIf3eAkj9fQGQ/SIBNf0V/+j9N/97/nYCXAO5A8MCdQM6AxgDsgMAAAEAAgAAAAIAAwAAAAMABAAF
AAYABwAFAAcACAAIAAkACgAIAAoACwALAAwADQALAA0ADgAPABAAEQAPABEAEgAPABIAEwAPABMAFAAUABUAFgAUABYAAAAUAAAA
BAAUAAQABQAUAAUACAAIAAsADgAIAA4AFwAIABcAGAAIABgAGQAIABkADwAIAA8AFAAaABsAHAAaABwAHQAaAB0AHgAeAB8AIAAe
ACAAIQAhACIAIwAhACMAJAAhACQAJQAhACUAJgAnACgAKQAnACkAKgAqACsALAAqACwALQAuAC8AMAAuADAAMQAxAAIAMgAxADIA
MwA0ADUANgA0ADYANwA0ADcAOAA0ADgAOQA0ADkAOgA0ADoAOwA8AD0APgA+AD8AQAA+AEAAQQA+AEEAQgBCAEMARABCAEQARQBC
AEUARgBCAEYARwBCAEcASABIAEkASgBIAEoASwBIAEsATABIAEwATQBIAE0ATgBPAFAAUQBPAFEAUgBPAFIAUwBPAFMAVABPAFQA
VQBPAFUAVgAaAB4AIQAaACEAJgAnACoALQAnAC0ALgAnAC4AMQBXADQAOwBCAEgATgBCAE4AWABCAFgAWQBCAFkATwBCAE8AVgBC
AFYAGgBCABoAJgBCACYAWgBCAFoAWwBcAFcAOwA+AEIAWwA+AFsAJwBdAFwAOwA8AD4AJwA8ACcAMQAzAF0AOwA7ADwAMQA7ADEA
MwBeAB0AXwBeAF8AYABeAGAAYQCzWwAAMAAwAHb9Jfxo/iP9aP7F/Wj+Jfxo/mD8nQFg/J0BKfybAin8mwKK/nb9iv6dAcX9nQEj
/YL8dgF6/dYBev1KAnIA1gFyAEQCdP9EAnT/1gF2/XYBdv0VAXT/FQF0/78AHv2/AB79BgB0/wYAdP+o/1T8qP9U/Nz+rAPc/qwD
qP9yAKj/cgAGAPECBgDxAr8AcgC/AHIAFQGKAhUBigJ2AXkDdgF5AyYDdwAmA3cA2wNy/9sDcv8mA4L8JgN3AkoCdwLWAQAAAQAC
AAAAAwAEAAUABgAHAAUABwAIAAkAAAACAAkAAgAKAAEAAAAEAAEABAAFAAgACQAKAAgACgALAAsAAQAFAAsABQAIAAwADQAOAA8A
EAARAA8AEQASABIADQAMABIADAATABIAEwAUABIAFAAVABYAFwAYABYAGAAZABoAGwAcABoAHAAdAB0AHgAfACAAIQAiACAAIgAj
ACQAJQAmACYAJwAoACkAKgArACkAKwAsAC0ADAAOAC0ADgAuAA8AEgAVAA8AFQAWAA8AFgAZAA8AGQAaABoAHQAfABoAHwAgABoA
IAAjABoAIwAkACwALQAuAA8AGgAkAA8AJAAmACkALAAuAC8ADwAmAC8AJgAoACgAKQAuACgALgAvAFeIAABIAD4Ahv+0/Uf+l/1g
/rL8cAEI/ZUBlPyqASf8gQIy/O4CVfwQA2z8MwOY/EwDBP1OA1YA7ANWAOwDNwGqATcBqgFWAFYCVgCiASH9nAHo/XQAy/10AK7+
egGu/noBhP90AIT/dABWAIb/VgCG/4T/gP6E/4D+rv6G/67+VgJA/UwCJf0C/rAAnf7SAb79HgJq/XsBA/3gAI/8VAAU/N7/m/z1
/hv9eP8b/SX8Av4l/HgA8gJ4ANsDiv/bA4r/8gKb/vICm/4iAor/IgKK/1QBc/5UAXP+egCJAXoAiQFUAXgAVAF4ACICaQEiAmkB
8gJ7/UgCNP4rA3H+hwOO/dsDTP1xA/X8BAOS/J0CK/xGAq78iwG5AWoDuQGLAsoDiwLKA2oDAAABAAIAAAACAAMABAAFAAYABAAG
AAcABAAHAAgABAAIAAkABAAJAAoACwAMAA0ACwANAA4ADgAPABAAEQASABMAFAAVABYAFAAWABcAFwAYABkAFwAZABoAGgAbABwA
GgAcAB0AAwAEAAoACwAOABAACwAQAB4AFAAXABoAFAAaAB0AFAAdAAAACgALAB4ACgAeAB8ACgAfABEAEwAUAAAAEwAAAAMAAwAK
ABEAAwARABMAIAAhACIAIAAiACMAIAAjACQAIAAkACUAIAAlACYAIAAmACcAIAAnACgAIAAoACkAIAApACoAKwAsAC0AKwAtAC4A
LgAvADAALgAwADEAMgAzADQAMgA0ADUANQA2ADcAOAA5ADoAOAA6ACsAOAArAC4AOAAuADEAOAAxADIAMgA1ADcAMgA3ADgAOwA8
AD0AOwA9AD4AOwA+AD8AOwA/AEAAOwBAAEEAOwBBAEIAOwBCAEMARABFAEYARABGAEcAmokAAEwATgDH/fX9sP5tALD+zgCw/n7/
sP7e/7D+jP6w/vH+VAGM/or+9f1W/pj9QP0g/TD8/fx6/JT8rvwj/Jr9TfxO/oT8lf6k/AX/8PxQ/0z9a/+A/WcA9f1oABn9dADH
/I4Aify8AF38AQFC/GEBNfy3AjT8LgNC/GgDXvylA6/8vwME/dADdf1bA5j99ALN/eQCQP3FAhj9YQH1/UoC9f1KAmMBx/1jAVQB
zgBUAd7/VAHx/vD9Uv2R//X9VAFtAFQBfv+qARL9awEh/WEBQv1aADgD8f/dAxX/kgOf/40CMP6NApX+uwJC/jwD1P2+A/38XwOQ
/Y0CiPyNAoj8vwBv/b8Ab/2/AZ4CvwGeAr8AjwO/AI8DjQJIAo0CCwN/A/wB0AOhASsDMwGNAuv/jQKPAMoCAAABAAIAAAADAAQA
AAAFAAYABwAFAAAABwAAAAgABwAIAAkACgALAAwACgAMAA0ACgANAA4ACgAOAA8ACgAPABAACgAQABEACgARABIACgASABMAFAAV
ABYAFAAWABcAFAAXABgAFAAYABkAFAAZABoAGgAbABwAGgAcAB0AGgAdAB4AGgAeAB8AGgAfACAAIQAiACMAIQAjACQAJQAmACcA
KAAAAAIAKAACACkAAQAAAAQAAQAEACoAAwAAAAYAAwAGACsALAAKABMALAATAC0AIAAhACQAJwAoACkAJwApAC4ALgABACoALwAD
ACsACQAsAC0AGgAgACQAGgAkADAAGgAwADEAGgAxADIAGgAyACUAJQAnAC4AJQAuACoAJQAqAC8AJQAvACsAJQArAAcABwAJAC0A
BwAtABQABwAUABoABwAaACUAMwA0ADUAMwA1ADYANwA4ADkANwA5ADoANwA6ADsANwA7ADwAPAA9AD4APgA/AEAAQQBCAEMAQQBD
AEQAQQBEAEUARQBGAEcARQBHAEgARQBIAEkASgBLADMASgAzADYAPAA+AEAAPABAAEEAQQBFAEkAQQBJAEoAQQBKADYAQQA2ADcA
QQA3ADwAjFsAADsANQC4AyL/uAMOAF/8DgBf/CL/V/4i/+n8Pf0k/AX9ePyZ/Lf8JPyf/XT8S/7Y/I7+Ev30/pL9Nf8l/nkAIv9+
ABD9kgDC/LYAifzuAGP8cAFJ/LgCSPw2A1n8cgN8/J8Dt/y/Aw393APK/VAD/P35Aiv+6QJt/dwCSf13ASL/Nv1e/coCNf2u/av9
aP8i/6ECLP29AS39jgE1/X0BR/13AWj92/3X/Rv+OP5B/qf+5f2lACcCpQAnAooB5f2KAYwA3AN//9wDf/8SA4T8EgOE/B8Bhf0f
AYX9IwKEAiMChAIfAZADHwGQAxIDjAASAwAAAQACAAIAAwAEAAUABgAHAAUABwAIAAUACAAJAAUACQAKAAUACgALAAUACwAMAAUA
DAANAA4ADwAQAA4AEAARAA4AEQASAA4AEgATABMAFAAVABMAFQAWABMAFgAXABMAFwAYABMAGAAZABoAGwAcABoAHAAdAB4AAAAC
AB8ABQANABkAGgAdABkAHQAgACEAHwANACEADQAiABMAGQAgABMAIAAjABMAIwAkABMAJAAlABMAJQAmABMAJgAnABMAJwAeACgA
IQAiAA4AEwAeAA4AHgACACkAKAAiACIADgACACIAAgAEACIABAAqACIAKgApACsALAAtACsALQAuAC8AMAAxADIAMwA0ADIANAA1
ADIANQA2ADYANwA4ADYAOAA5ADYAOQA6ADoALwAxADEAMgA2ADEANgA6AJhbAAAgACAAxv0q/MD+SwDA/u4AwP5b/cD+D/7A/ir8
wP5+/LoBfvy6ATP8uAIz/LgC7P7G/cUBPAHuADoCxQE8AUsAugFb/ToCdP+6AQ/+wP7s/sD+dP+DANYDdv/WA3b/PAN2/DwDdvw0
AW79NAFu/VECiAJRAogCNAGKAzQBigM8A4MAPAMAAAEAAgAAAAMABAAAAAUABgAHAAgACQAHAAkACgALAAAAAgALAAIADAADAAAA
BgADAAYABwANAAsADAANAAwADgAPAAMABwAPAAcACgAQAA0ADgAQAA4AAQARAA8ACgARAAoAEgATABAAAQATAAEAAAAEABEAEgAS
ABMAAAASAAAABAAUABUAFgAXABgAGQAXABkAGgAXABoAGwAbABwAHQAbAB0AHgAbAB4AHwAfABQAFgAWABcAGwAWABsAHwChewAA
PQA9AMz9HPy8/lH/vP7A/7z+D/28/oX9vP4c/Lz+VPz/AVT8/wEe/PkCHvz5Aj7+zP11AGABwP9aAnUAYAFR//8BD/1aAp7+/wGF
/bz+Pv68/p7+dQFBA6cBqgO4AOQDYwBDA+7/sgLu/0EDGv5BA0r+owNh/eQDJ/1sA9z8+AKG/JACKPw4Avb8sAGg/XkCwv15AiL+
sAEF//EBvv55ArH/eQJ//1EC7v8bAov/GwKL/4oBhPyKAYT85v9w/eb/cP3NALACzQCwAub/qAPm/6gDigF/AIoBbgF5AuoBqwHT
AuwBewJ5AtgDeQLYA0EDfwD7AfIAeQIAAAEAAgAAAAMABAAAAAUABgAHAAgACQAHAAkACgALAAAAAgALAAIADAADAAAABgADAAYA
BwANAAsADAANAAwADgAPAAMABwAPAAcACgAQAA0ADgAQAA4AAQARAA8ACgARAAoAEgATABAAAQATAAEAAAAEABEAEgASABMAAAAS
AAAABAAUABUAFgAUABYAFwAUABcAGAAYABkAGgAaABsAHAAaABwAHQAaAB0AHgAaAB4AHwAaAB8AIAAaACAAIQAaACEAIgAaACIA
IwAaACMAJAAaACQAJQAaACUAJgAaACYAJwAnACgAKQApACoAKwAsAC0ALgAsAC4ALwAsAC8AMAAwADEAMgAwADIAMwAwADMANAA1
ADYANwA1ADcAOAA4ADkAOgA4ADoAFAA4ABQAGAAYABoAJwAYACcAKQArACwAMAArADAANAArADQAOwArADsAPAA1ADgAGAApACsA
PAA8ADUAGAA8ABgAKQCilQAATwBTAIf8Tvx8/Z8CfP0EA3z9lgF8/QICfP1O/Hz96gCH/LIDyP4EA8j+AgKz/+oAs/+yA8j+nwLI
/pYBPADkACsBnwIrAQQDKwGQASsBAgKCApABggLkAOoBN/0UAmP9lAGG/SYBuf1/AEr+CgJK/goC//5ZAP/+WQBu//MBbv/zAR4A
PAEeAJYBoQCvAOAAaAAeAIv/HgBj/34AKf/eAGj+pwCr/h4ACf4eAAn+bv94/27/eP///ur9//7q/Ur+U/9K/l/+h/3E/VL9Fv4D
/Vn+sfzs/ur8Yf8q/bv/bv39/7f9SwBg/acAFv0SAdv8YgG8/IwBrvzNARH9/wFO/MACWvz/Amv8NAOH/E4Dn/xoA878eQNZ/TwA
sgOCAgQDggICAiD/Bf7R/sP9eQOyA4ICnwJ/Akb9YAI1/ckA+v0AAAEAAgAAAAMABAAAAAUABgAHAAAAAgAHAAIACAABAAAABAAB
AAQACQADAAAABgADAAYACgALAAcACAALAAgADAAMAAEACQANAAMACgANAAoACwALAAwACQALAAkADQAOAA8AEAAOABEAEgATABEA
DgATAA4AFAAVABYAFwAVABcAGAAZABoAGwAZABsAHAAdAB4AHwAdAB8AIAAdACAAIQAdACEAIgAdACIAIwAdACMAJAAkACUAJgAk
ACYAJwAkACcAKAAoACkAKgAoACoAKwAsAC0ALgAsAC4ALwAwADEAMgAwADIAMwAwADMANAAwADQANQAwADUANgAwADYANwA3ADgA
OQA3ADkAOgA3ADoAOwA3ADsAPAA3ADwAPQA9AD4APwA9AD8AQAA9AEAAQQA9AEEAQgA9AEIAQwA9AEMARABFAA4AEABFABAARgAP
AA4AEgAPABIARwAcAB0AJAAcACQAKAAcACgAKwAcACsALAAcACwALwAcAC8ASAAcAEgASQBJADAANwBKAEUARgBKAEYASwBLAA8A
RwAZABwASQAZAEkANwBEAEoASwBEAEsARwBEAEcAEwBEABMAFABEABQATABEAEwATQBOABkANwBOADcAPQA9AEQATQA9AE0AFQA9
ABUAGAA9ABgATgBUkAAAUABKABX+ngA2/J4ANvy1/yP9tf8j/er9Hfwo/ZT8Lvyq/Sz97f3j/GL+kvy7/mz8Vv9L/AABPPyUA0j8
tQPH/OMDPf3LASb9nP8u/Q//Rf3A/mL9Ff78/V3+ov1c/jwCXP6GAcQBhgGEAegAtQHbAEcA2wCAAOgAQwCGAW//hgFU/38Bk//b
AH7+2wB+/ikAiwApAIsAyv/S/sr/0v4c/4sAHP+LALn+ef65/nn+A/6LAAP+iwB2/YQBdv2EAQP+pgMD/qYDuf6EAbn+hAEc/1UD
HP9VA8r/hAHK/4QBKQCiAykAogPbAGkC2wDIAnsBmgKGAbkDhgG5AzwChAE8AoQBpQI3A6UCNwNWA4QBVgOEAdIDiwDSA4sAVgPp
/lYD6f6lAosApQKLADwC1v3ZAv38mwM+/AwD8/xeAnv9rQFL/k0CAAABAAIAAAACAAMAAAADAAQABAAFAAYABAAGAAcABAAHAAgA
BAAIAAkABAAJAAoABAAKAAsABAALAAwADAANAA4ADAAOAA8ADAAPABAADAAQABEADAARABIADAASABMAFAAAAAQABAAMABMABAAT
ABUABAAVABQAFgAXABgAGAAZABoAGwAcAB0AGwAdAB4AGwAeAB8AGwAfACAAIAAhACIAIAAiACMAJAAlACYAJAAmACcAKAApACoA
KAAqACsAKwAsAC0AKwAtAC4ALgAvADAALgAwADEAMgAzADQAMgA0ADUANgA3ADgANgA4ADkANgA5ADoANgA6ADsAOwA8AD0AOwA9
AD4APwBAAEEAPwBBAEIAQgBDAEQAQgBEAEUARQBGAEcARQBHAEgASQAWABgAGwAgACMAKAArAC4AKAAuADEAKAAxADIAKAAyADUA
KAA1ADYAPwBCAEUAPwBFAEgAPwBIAEkAGgAbACMAGgAjACQAGgAkACcAGgAnACgAGgAoADYAGgA2ADsAPgA/AEkAPgBJABgAGAAa
ADsAGAA7AD4ASgBLAEwASgBMAE0ASgBNAE4ASgBOAE8ABW4AAEMAPQBY/Yf+X/ze/Dv9QPzt/Yr9lv7i/tf9gP8t/yf8FgBQ/xYA
rv8WAEv+FgCw/hYAJ/wWAKX9SgII/VcBAv2HAYX8mgEr/HMCNPy6AkL89AJa/BEDcPwvA5v8QgME/S3/ZQBTAq7/UwKw/lMCpf1T
Ahv9QwNlAFMCUP9TAkv+n/0pAaj8lwEi/NgA9PxwAJ79/P8v/s4AmAG3ApkDtwKZA2oDmAFqA5gB2QOeANkDngBqA7n+agO5/rcC
ngC3Ap4AZwL0/mcC9P69AZ4AvQGeAGkBdv5pAXb+sgDeA7IA3gNpAZgBaQGYAb0BYAO9AWADZwKYAWcCKv5HAxX9zgOP/BYDXv2o
AgX+LwKW/vwCAAABAAIAAAACAAMAAAADAAQAAAAEAAUABgAHAAgABgAJAAoABgALAAwADQAOAA8ADQAPABAADQAQABEADQARABIA
DQASABMADQATABQADQAUABUADQAVABYAFwAGAAgAFwAIABgABwAGAAoABwAKABkACQAGAAwACQAMABoAGwANABYAGwAWABwAHAAX
ABgAHAAYAB0AHQAHABkAHgAJABoAGgAbABwAHAAdABkAHAAZAB4AHAAeABoAHwAgACEAHwAhACIAHwAiACMAHwAjACQAJQAmACcA
JQAnACgAKAApACoAKAAqACsAKwAsAC0AKwAtAC4ALwAwADEALwAxADIAMwA0ADUAMwA1ADYANgA3ADgAOQA6ADsAOQA7ADwAJQAo
ACsAJQArAC4AJQAuAC8AJQAvADIAJQAyADMAMwA2ADgAMwA4ADkAMwA5ADwAMwA8ACUAPQA+AD8APQA/AEAAPQBAAEEAPQBBAEIA
WZcAAGUAZwCS/CX8bf0k/239gP9t/SH+bf2A/m39Jfxt/X39lv70/Oj98fwS/o78Lv4n/Nf+Mfw//1f8cP+U/ID/Cv2S/DcAn/6A
/5/+gP6f/n39n/4H/YD/NwCf/iT/n/4h/vgARQDhAUUA4QHhAIcCRQDD/0UAw/91//gAdf/4ANT+4QHU/uEBdf+HAtT+CADU/ggA
CP74AAj++AAw/e8AFf0NABL9PQCf/FoAK/w3ATv8hwFX/LMBePzOAab83QHi/OEBCP6HAgj+hwK4/WoDuP1qA3X/3QN1/90DRQBq
A0UAagOsAVACrAH8Ar0CYwIgA0ICFgNhARYDmgGmA70A2wOHAFEDQgDNAvL/VAKX/+sBl/8zAnn+MwJ5/n4Cx/9+Asf/LwN5/i8D
ef7bA5D92wOQ/S8DRPwvA0T8fgKQ/X4CkP0zAnn8MwJ5/IkBkP2JAZD9NwEj/DcBI/yCANz/ggDc/zcBef43AXn+iQGX/4kBl//E
ARUAXwEVAOEA+ADhAIcCdf+HAuEAjQCsAQABWQJaAawBxgFZAgAAAQACAAAAAwAEAAAABQAGAAcACAAJAAcACQAKAAcACgALAAcA
CwAMAAcADAANAAcADQAOAA8AAAACAA8AAgAQAAEAAAAEAAEABAARAAMAAAAGAAMABgASABMABwAOABMADgAUABQADwAQABQAEAAV
ABUAAQARABYAAwASABIAEwAUABQAFQARABQAEQAWABQAFgASABcAGAAZABoAGwAcABoAHAAdABoAHQAeAB4AHwAgACEAIgAjACEA
IwAkACEAJAAlACEAJQAmACYAJwAoACYAKAApACYAKQAqACYAKgArACYAKwAsACYALAAtACYALQAuACYALgAvADAAMQAyADAAMgAz
ADMANAA1ADMANQA2ADYANwA4ADgAOQA6ADgAOgA7ADgAOwA8ADwAPQA+ADwAPgA/ADwAPwBAADwAQABBADwAQQBCAEIAQwBEAEUA
RgBHAEUARwBIAEgASQBKAEgASgBLAEsATABNAEsATQBOAE8AUABRAE8AUQBSAFMAVABVAFMAVQBWAFYAVwBYAFkAWgBbAFwAXQBe
AF4AFwAZABoAHgAgABoAIABfACEAJgAvACEALwAwACEAMAAzACEAMwA2AEUASABLAEUASwBOAEUATgBPAEUATwBSAEUAUgBTAFMA
VgBYAFMAWABZAFsAXABeAFsAXgAZAFsAGQBgAF8AIQA2AEQARQBTAEQAUwBZAEQAWQBbAGEAWwBgABoAXwA2AEIARABbAEIAWwBh
AEIAYQBiAGMAYQBgAGAAGgA2AGAANgA4ADwAQgBiADwAYgBkAGQAYwBgAGQAYAA4AGQAOAA8AC1eAABBAD8AFP9s//3/MQD9/7wA
mAExAFMAbP9TAPT+TP70/kz+ZfxA/2X8QP8e/lMAHv5TACT8SwEk/EsBHv5LAj/9jgFE/bcB2fzRAWn8mwJx/N8Cf/wYA5b8SgPI
/GADEf1LAWz/jAJs/4wCvADJA7wAyQOIAYwCiAGMAiMCmAEjApgBiAH9/4gB/f8jAhT/IwIU/4gBB/6IAQf+vAAU/7wAbQIe/mUC
Rv1kA/T+mAG8AG0CXf1LAfT+2QDcA9P/3APT/xcDTvz8/Cb8rvyS/HD89Pwk/CH9evxo/Tf9rf1w/tH9DgDV/TYC2gM2AtoDFwPZ
ABcDjfym/eP8FwPj/HcA0fwU/7f8W/4AAAEAAgADAAEAAAADAAAABAADAAQABQAGAAcACAAGAAgACQAGAAkACgAKAAsADAAKAAwA
DQAOAA8AEAAOABAAEQAOABEAEgAOABIAEwAOABMAFAAOABQAFQAOABUAFgAXABgAGQAZABoAGwAZABsAHAAcAB0AHgAcAB4AHwAg
ACEAIgAgACIAIwAjACQAJQAjACUAJgAmAAAAAgAFAAYACgAFAAoADQAFAA0AJwAoAA4AFgAoABYAKQAXABkAHAAgACMAJgAgACYA
AgAgAAIAKgArACgAKQAfACAAKgAnACsAKQAnACkALAAcAB8AKgAcACoAAwAFACcALAAFACwAFwAXABwAAwAXAAMABQAtAC4ALwAw
ADEAMgAwADIAMwAwADMANAAwADQANQAwADUANgAwADYANwA4ADkAOgA4ADoAOwA7AC0ALwA8ADAANwA8ADcAOAA4ADsALwA4AC8A
PQA4AD0APgA4AD4APwA4AD8AQAA4AEAAPABNegAAUQBTAJz/ff19AO3/fQBFAH0ABP99AF7/fQAZ/n0Ac/59Ahn+VQB9/ZH/Ev2x
/r78TP8h/Hj/L/yHAKb8SQEh/bwAff08An39uAEf/RUDJ/zxA5/8igJ9/WsDff1rA+EAnP/hAH0CRQB9Al7/fQJz/n0C7f99AgT/
9QDEARj/xAEY/6ABVf69Ak//BwOn/sgDgv1vAyr8LQNy/GwCYf2LAmH9oAFG/KABRvy1AE79tQBp/Of+D/xv/lD8+v2E/ID9+Pwx
/mH9Cv9h/Sv8Vf4r/FX+Yv/E/qP+U/9r/1X+cQBV/rUAJf+1ACX/JgHSAyYB0gPEAfEBxAHxAQsCdQMLAnUDngLxAZ4C8QHlAqYD
5QKmA3wD8QF8A/EB3wP1AN8D9QB8A1n/fANZ/+UC9QDlAvUAngJ//54Cf/8LAvUACwJV/qABv/x4/wAAAQACAAAAAwAEAAAABQAG
AAcABQAAAAcAAAAIAAkACgALAAkACwAMAAkADAANAAkADQAOAAkADgAPABAAEQASABAAEgATABAAEwAUABQAFQAWABcAAAACABcA
AgAYAAEAAAAEAAEABAAZAAMAAAAGAAMABgAaAAgACQAPABYAFwAYABYAGAAbABsAAQAZABwAAwAaAAcACAAPAAcADwAQAAcAEAAU
AAcAFAAWABYAGwAZABYAGQAcABYAHAAaABYAGgAHAB0AHgAfACAAIQAiACAAIgAjACAAIwAkACAAJAAlACAAJQAmACAAJgAnACcA
KAApACcAKQAqACsALAAtACsALQAuACsALgAvACsALwAwADAAMQAyADAAMgAzADMANAA1ADMANQA2ADcAOAA5ADkAOgA7ADkAOwA8
ADkAPAA9AD0APgA/AD0APwBAAEEAQgBDAEEAQwBEAEQARQBGAEQARgBHAEcASABJAEcASQBKAEsATABNAEsATQBOAE8AIAAnAE8A
JwAqAE8AKgBQAE8AUAArAE8AKwAwADAAMwA2ADAANgA3AEEARABHAEEARwBKAEEASgBLAEEASwBOAEEATgAdAE8AMAA3AE8ANwA5
AEAAQQAdAB8ATwA5AD0AQAAdAB0AHwA5AB0AOQA9AJhiAAA4ADQAfAAhA5n/PAOY/zcAf//1/lr/Uv7H/iL9jv7f/Pb+jvxJ/yz8
vv/B/Oz/E/01AMD9dgDP/sEBJwDBASb8uwIm/LsCJwDjAycA4wMWAZUAFgGVAE0CMQKbAq8DCAPyAtID1AFyAx//tP2TACcAQf5N
AkH+2gNJ/doDSf1NAkD8TQJA/GQBSf1kAUn97v8d/Kn/Wvy3/kn99v4h/Qv9XvwP/Yj8m/yj/Cj8Rf0t/Kj9Pfzz/V/8Gv6F/DP+
uPxA/hf9Qf43/zT/e/8X/2IAQf4rAEH+ZAEV/2QBFf9NAkX9HP0AAAEAAgAAAAIAAwAAAAMABAAFAAYABwAFAAcACAAFAAgACQAF
AAkACgAFAAoACwAFAAsADAANAA4ADwANAA8AEAAQABEAEgAQABIAEwAUABUAFgAUABYAFwAUABcAGAAUABgAAAAUAAAABAAZAAUA
DAAZAAwAGgANABAAEwATABQABAATAAQAGQATABkAGgATABoADQAbABwAHQAbAB0AHgAeAB8AIAAeACAAIQAiACMAJAAiACQAJQAm
ACcAKAAmACgAKQAmACkAKgAmACoAKwAmACsALAAmACwALQAmAC0ALgAmAC4ALwAwADEAMgAwADIAMwA0ADUANgA0ADYAGwA0ABsA
HgA0AB4AIQA0ACEAIgA0ACIAJQA0ACUANwA3ACYALwA3AC8AMAA3ADAAMwA3ADMANADAewAATABOANL8Sf27/VgAu/21ALv9Qf+7
/aT/Pfw2/WP8V/xE/9H8f/9H/E8AsPweABz92v+T/S3/ef5q/h/+0f6U/V/+cgEN/70Bwv5jAub/YwKB/wUCTQB4AbEA4wEQAWMC
dAByAXQAKfxiASn8YgGPAKcCjwCFAuv9mAHv/cUBff3gAQb9iQIK/fQCGf1HAzn9cQNe/YoDkv2WA+79KwJyAdQCtQFqAmMCzwNj
As8DHAN7ARwDsgGaA8QA1wNsAB4D9/94Avf/HAMg/hwDV/6YA2z91wMw/VED5vzRAo/8XQIw/PwB/Px0AVr94QG3/WMCyv1jAjn+
cgHS/HIBC/+1AAv/pP+7/Wr98wFyAZ4C8v0L/1gAu/2E/rUB5gGmAgL+lwNyAff/hP5iAWMCC/9B//f/cgEAAAEAAgAAAAMABAAA
AAUABgAAAAYABwAHAAgACQAHAAkACgAHAAoACwAHAAsADAAMAA0ADgAPABAAEQASABMAFAASABQAFQASABUAFgAXABgAGQAXABkA
GgAXABoAGwAcAB0AHgAcAB4AHwAcAB8AIAAcACAAIQAcACEAIgAcACIAIwAcACMAJAAcACQAJQAmACcAKAAoACkAKgAoACoAKwAr
ACwALQArAC0ALgArAC4ALwAvADAAMQAxADIAMwAxADMANAAxADQANQAxADUANgAxADYANwAxADcAOAAxADgAOQAxADkAOgAxADoA
OwAxADsAPAA9AAAAAgA9AAIAPgABAAAABAABAAQAPwAHAAwADgAHAA4AQABBABcAGwBCABwAJQAmACgAKwA8AD0APgBDAAEAPwAA
AAcAQAAAAEAARABFAEEAGwBGAEIAJQBGACUARwADAAAARAADAEQASABJAEUAGwAbAEYARwAbAEcAJgBKAAMASABKAEgASwBJABsA
JgBJACYAKwBJACsALwA/AEoASwAWAEkALwBDAD8ASwASABYALwASAC8AMQA+AEMASwA+AEsADwARABIAMQARADEAPAA8AD4ADwA8
AA8AEQCsigAAVABOAHr8JAB6/GX/2f5l/9n+JABu/3z/YABSAGAAhwGCAlIALQB8/3T8+v50/Cn8SP1D/Uj9Mv4U/jL+FP5D/Uj9
KfxI/Xv86v57/Or+2Pw7/378eP8f/Mf/UvxFAMb8dwAG/cQAkf0KAXv+KwF8/5YBfP+XASn9qAGw/MIBefzsAVT8KAI+/AQDOPxm
A0v8lgNy/KoDj/zUAxL96wPi/WcDE/4XA0P+DgNi/f0CIP2GAnz/hAN8/4QDXwLNAl8CZgOeA2IC4QMrAiwD5AGAAlgCXwKeAF8C
CAGFAsYAKANmANMDh/+LA9X/9QIQAF8Cbv9fAoIChwHq/vr+6v7z/OgCFv2ZAhf9igIj/YYCQ/0m/xn9iP9x/a3/ov3m/wz+FwC8
/nr8SgF6/IsA2f6LANn+SgEk/3gCFfx4AhX8sQEk/7EB2/6aA4f8mgOH/N0C2/7dAgAAAQACAAAAAgADAAQABQAGAAcABQAEAAcA
BAAIAAkACgALAAkACwAMAAkADAANAA4ACwAKAAoADwAQABAAEQASABMAFAAVABMAFQAWABMAFgAXABMAFwAYABMAGAAZABMAGQAa
ABsAHAAdABsAHQAeABsAHgAfABsAHwAgACAAIQAiACAAIgAjACAAIwAkACAAJAAlACAAJQAmACcAKAApACcAKQAqACsALAAtACsA
LQAuAC4ALwAwAC4AMAAxAC4AMQAyAC4AMgAzADQANQA2ADQANgA3ADQANwA4ADQAOAA5ADQAOQA6ADoAOwAEADoABAAGADoABgA8
AD0ACQANAD0ADQAOAA4ACgAQAA4AEAASACYAJwAqADQAOgA8AD4APQAOAD4ADgASAD4AEgATACAAJgAqACAAKgA/ACAAPwBAACAA
QABBACAAQQBCACAAQgArACAAKwAuADMANAA8AEMAPgATAC4AMwA8AC4APAAHAEQAQwATAEQAEwAaACAALgAHAEUARAAaABsAIAAH
AEYARQAaABoAGwAHABoABwAIABoACABHABoARwBGAEgASQBKAEgASgBLAEwATQBOAEwATgBPAFAAUQBSAFAAUgBTAEVtAABSAEsA
A/1H/kL8zvwl/T38xf2R/Vj+9P6O/YX/fP7b/5P+//5jAC3/p/9j/Wb+Bf26/pz8+v4s/CQAkvw1ARX9ogGS/N8BYvwgAj/8ZgIp
/LECIvwsAzP8agNW/IQDcPyvA7n80AMi/eoDr/2DA+b9IgM3/gkDcf36AkX92wIi/bECHf0JAqT9uAJF/koD//5wAmH/yAOD/7ED
VwA3ARwAJgGDAEQDuAAtA4oBCwFVAQABugFdA/UBRgPLApoCugIHAz8DhAKSA+4B3gNjAUEDTAK0AvIAkgLtANQD5//UA/H/ewJz
/lgCiv59AQAAoQEKAD4Bx/4fAd7+SAAmAGgANwAFAGcBRv/KAOf9cgI1/UMCW/2kAX/+EwLq/pL9JwGf/JYBFvzXAOf8bwCO/fv/
H/7NAAr+VwMZ/csDkPwSA139pQIC/iwClf75AgAAAQACAAAAAgADAAAAAwAEAAAABAAFAAYABwAIAAkACgALAAkACwAMAAkADAAN
AAkADQAOAA4ADwAQAA4AEAARAA4AEQASAA4AEgATAA4AEwAUAA4AFAAVAA4AFQAWAA4AFgAXAA4AFwAYABgAGQAaABgAGgAbABgA
GwAcABgAHAAdABgAHQAeABgAHgAfACAAIQAiACMAJAAlACMAJQAmACcAKAApACcAKQAqACsALAAtACsALQAuACsALgAvAC8AMAAx
AC8AMQAyAC8AMgAzADQANQA2ADQANgA3ADQANwA4ADQAOAA5ADQAOQA6ADQAOgA7ADsAPAA9ADsAPQA+ADsAPgA/AD8ABgBAAEAA
BgAIAEAACABBAEEACQAOAA4AGAAfAA4AHwBCAA4AQgBDAA4AQwAgAA4AIAAiACsALwAzACsAMwA0ACsANAA7ACsAOwA/AEQAQABB
AEQAQQAOAEQADgAiACoAKwA/AEUARAAiACcAKgA/ACMARQAiACYAJwA/ACYAPwBAACMAJgBAAEYARwBIAEYASABJAEYASQBKAEYA
SgBLAEwATQBOAEwATgBPAEwATwBQAEwAUABRACZiAABkAF4A+gGpAecB0gP4ANIDEQGOAVIAdwFvAIwAIgGjAEgBVf98ATv+KwAb
/ar/1vwMAIP8YQAm/B0Bo/zKAT/9GwKu/GICZfy1Ajr88gIw/B8DNvxlA2b8kQOm/LoDB/3dA4797APh/YADK/43A3L+HgOg/QsD
bP38Alz93gJi/XwCFv4iAyf/ngNNAOECuACXAvv/OQJG/w0CvgDTA/cAuQPgAaQAbv2/AoD9oQKz/RQBz/3k/b4AuP6+ALj+NgFe
/N3+LP2W/yz9EADk/RAA5P2W/7j+lv+4/hAAaf+W/9b93f7W/WH+FPxh/hT8g/3W/YP91v0o/Mf+KPzH/oP9egCD/XoAYf7H/mH+
QQDd/kEA7wG5/+8BpACOA6L/1ANS//sC7/4uArD/7wFe/O8BLP2+ACz9NgHk/TYBaf8QAMf+3f5p/zYBaf++AHQD7ALnAsEDKAJe
A50CoQLuAu8BuQNeAlD9vgLi/KwDFPxrA2b8swKW/AgCcf1RAsf+ewKB/oEDYP7aA479qgPH/e0C6P1AAgAAAQACAAAAAgADAAAA
AwAEAAAABAAFAAAABQAGAAAABgAHAAAABwAIAAkACgALAAkACwAMAAkADAANAAkADQAOAA4ADwAQAA4AEAARAA4AEQASAA4AEgAT
AA4AEwAUAA4AFAAVAA4AFQAWABYAFwAYABYAGAAZABYAGQAaABYAGgAbABYAGwAcABYAHAAdABYAHQAeAB8AIAAhAB8AIQAiAB8A
IgAjAB8AIwAkACUAJgAnACUAJwAAACUAAAAIACgACQAOACgADgAWACgAFgAeACgAHgApACgAKQAqACgAKgAfACQAJQAIACsAKAAf
AB8AJAAIAB8ACAArACwALQAuAC8AMAAxADIAMwA0ADIANAA1ADYAMAAvADYALwA3ADYANwA4ADgAOQA6ADgAOgA7ADsAPAA9ADsA
PQA+AD4APwBAAD4AQABBAEIAQwBEAEQARQBGAEQARgBHAEQARwBIAEQASABJAEoALwBLAEoASwBMAEoATABNAE0ALAAuAEsALwAx
AEsAMQAyAEsAMgA1AEsANQBOADgAOwA+ADgAPgBBADgAQQBPAEIARABJAEkASgBNAEkATQAuAEkALgBQAEkAUABRAFEASwBOADYA
OABPADYATwBCADYAQgBJAEkAUQBOAEkATgA2AFIAUwBUAFIAVABVAFIAVQBWAFIAVgBXAFgAWQBaAFgAWgBbAFgAWwBcAFgAXABd
AF4AXwBgAF4AYABhAF4AYQBiAF4AYgBjAFBdAABUAFIAagHb/cAApv31AEb9ff8z/c79IP3f/VT8SQGN/GgBKPwuAmn85QEc/XsB
2/2yAdv9sgGg/1EAFACyAUIAPgHkAMf/uAAU/qcARP4DAH3/BwB9/6D/K/6g/yv+2/3m/nr+5v4D/5L/A/+S/3r+PAB6/jwAA//s
AHr+ff/b/VEAPf1RAKD/7AAD/1EA2/06/BH9BPzQ/GX8f/y7/CL8+Pxs/Fr9Ef2g/cb93P3f/vH96P/vAQgBAgJw/iICev06Ahb9
WQLD/IACgfyvAlH85wI0/CoDKvyIA0H8tANs/NMDrfzpAwb9/AO7/WQDY/5aA3/9RAMl/Yz8nv3y/QgBKQMs/RcDSf38Arv91/yC
/u0Cb/7mAtEB/vzRAfD8HP/8/LD/cgDzAnIA3gNu/94Dbv/zArf98wK3/bADufywA7n8IwI8AyMCPAOwAzICsAMyAvMCAAABAAIA
AwAEAAUAAwAFAAYABgAHAAgABgAIAAkABgAJAAoACgALAAwADQAOAA8ADQAPABAADQAQABEADQARABIADQASABMADQATABQAFQAW
ABcAFQAXABgAFQAYABkAGQAaABsAGQAbABwAHQAXABYAHQAWAB4AHQAeAAMAHwADAAYABgAKAAwAIAANABQAFAAVABkAFAAZABwA
FAAcACEAAwAfACIAAgAfAAYAIAAUACEAHQADACIAHQAiAAAAAAACAAYAAAAGAAwADAAgACEADAAhAB0ADAAdAAAAIwAkACUAIwAl
ACYAIwAmACcAIwAnACgAIwAoACkAIwApACoAIwAqACsALAAtAC4ALAAuAC8ALAAvADAALAAwADEALAAxADIALAAyADMALAAzADQA
NAA1ADYANAA2ADcANAA3ADgANAA4ADkAOQA6ADsAOQA7ADwAPQAjACsAPQArAD4ANAA5ADwANAA8AD8ANAA/AEAANABAAEEAQgA9
AD4ALAA0AEEALABBAEMALABDAEQALABEAEUARgBCAD4APgAsAEUAPgBFAEcAPgBHAEYASABJAEoASABKAEsATABNAE4ATABOAE8A
TABPAFAAUABRAFIAUABSAFMAUABTAEgAUABIAEsAUABLAEwAToYAAF8AWQDc//X94/8G//X+Bv/w/hf+3P7Q/bP+hf1v/jz9QP4Z
/cX92Px3/bz8Kv4j/IL+R/wO/5r8RP/J/JT/K/3E/5H9swFq/bMBBP/DAAT/yAAH/eYAnvwPAXH8KwFh/KIBSPzEAkf8EwNN/FID
ZPyCA5D8pQPU/L4DNP3OA7T9SQPh/fgCDv7pAmH9zQIv/bsBN/3VASn9qgIn/XYA3QN4/90DeP81Aln87fwy/Kf8pPxs/Az9Jfw3
/XL8ev0c/bv9M/7d/aj/eP/pABX+zAAq/h0AeP85AH7/3P+V/5n/v/9q/wEASv+YADb/1AI5/xoDSf9QA2b/dgOU/5ED1P+iAyoA
JANOANcCdADAAhMArwIAAGUATAA7AnQAJgIgAWUA/ACAAmEBVALUADUDggB/AzcBwAMJAvoCQgLOAjUCdgA1AnYAiwIUA4sCFANX
A3YAVwOW/IX94P1hAXj/YQGIAvP/ZQBhAej8NQLN/Hr+qAD0/34A/f9nAB4A5/y+/wAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAA
BQAGAAAABgAHAAgACQAKAAgACgALAAgACwAMAAgADAANAAgADQAOAAgADgAPAA8AAAAHAA8ABwAIABAAEQASABAAEgATABAAEwAU
ABAAFAAVABAAFQAWABAAFgAXABcAGAAZABcAGQAaABcAGgAbABcAGwAcABcAHAAdABcAHQAeAB8AIAAhAB8AIQAiACMAEAAXAB4A
HwAiACQAIwAXABcAHgAiABcAIgAlABcAJQAkACYAJwAoACkAKgArACkAKwAsACkALAAtACkALQAuACkALgAvACkALwAwADEAMgAz
ADEAMwA0ADEANAA1ADEANQA2ADEANgA3ADEANwA4ADEAOAA5ADkAOgA7ADkAOwA8ADkAPAA9ADkAPQA+ADkAPgA/AEAAQQBCAEAA
QgBDAEQARQBGAEQARgBHAEgASQBKAEgASgBLAEgASwBMAEgATABNAEgATQBOAEgATgBPAFAAUQBSAFAAUgBTAFMAJgAoAFQAKQAw
AFQAMABVAFYAMQA5AD8AQABDAD8AQwBXAFgASABPAFgATwBQAFgAUABTAFgAUwAoAFgAKABZAFoAVABVADkAPwBXADkAVwBbADkA
WwBcADkAXABdAF4AWgBVAFYAOQBdAFYAXQBEAFYARABHAFYARwBYAFYAWABZAFkAXgBVAFkAVQBWAGtbAABPAEsAAABV/YIAX/6V
/57+KP+7/eP+U/2Z/vr8Z/92/IwDpf3qArH+GAJX/p0Cav34Ao382wPy/C7+DgHf/u4BfP/oAo//kgJ8AJ0CCgD7Ac7/KQIu/4wB
1v/+AG8AZgAE/9P/UP/i/0P/xAAu/pYAPv1wABD8QgBA/FH/Pv1//yH9K/1R/Cz9gfyu/J/8MPw2/Tf8lv1I/OP9bPwL/pX8Iv7L
/C3+K/3x/s//DP/o/toA/f7aADD81AEw/NQBC//wAhr/JgOk/vADHP9zA/X/yALVAA0CbABuAuz/EwHg/yYC4wAoA/MBSgJ3Ar4B
xwEcARABqgB5Ab0BtgKyAtcCkgMEA/wC0AM1AqcDSgGHA1L/XgNp/yMD4v6AA7D+cQNX/HEDV/yIAhv+iAKG/asBPv2rATv9N/0u
/qv/0v/X/wAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAABQAGAAcACAAJAAcACQAKAAcACgALAAcACwAMAA0ADgAPAA8AEAARABIA
EwAUABIAFAAVABIAFQAWABcAGAAZABcAGQAaABcAGgAbABcAGwAcABcAHAAdABcAHQAeAB8AIAAhAB8AIQAiAB8AIgAjAB8AIwAk
AB8AJAAlAB8AJQAmAB8AJgAnAB8AJwAoACkAKgArACsALAAtACsALQAuAC8AMAAxAC8AMQAyAC8AMgAzADMANAA1ADYANwA4ADYA
OAA5ADYAOQA6ADYAOgA7ADYAOwA8AD0APgA/AD0APwBAAD0AQABBAD0AQQBCAD0AQgBDAD0AQwBEAEQARQBGAEQARgBHAEQARwBI
AEQASABJAEQASQBKAEoASwAbAEoAGwAaAEoAGgANAEoADQAPABEAEgAWAEwAHwAoAEwAKABNACkAKwAuACkALgAvAC8AMwA1AC8A
NQA2AEQASgAPAEQADwARAB4ATABNACkALwA2AD0ARAARABcAHgBNABcATQApADwAPQARADwAEQAWAE4AFwApAE4AKQA2ADYAPAAW
ADYAFgBOAC9eAAA9ADsAeP8s/28ALP9vANL/Xv0s/179sPxS/rD8Uv5k/nj/ZP54/yf8bwAn/G8AZP6WAXj91gB7/QQBFf0kAan8
9AGw/DoCvvx1Atb8nwL3/LgCJf3FAnr9xgLN/o8Dzf6PA5sAcfybAHH8zf5a/c3+Wv3S/3j/0v+cAiz/zgFk/sgBgv2cAtL/fv+3
AXEAtwFxAEoCfgG3AXn+twGK/fYAegL2AHoCSgK3A0oCtwMWA3oCFgN6AswDfgHMA34BFgNxABYDcQDZA37/2QN+/xYDef4WA3n+
zAOK/cwDiv0WA0n8FgNJ/EoCiv1KAnn+SgJ+/0oCfgFKAgAAAQACAAMABAAFAAMABQAGAAMABgAHAAcACAAJAAcACQAKAAsADAAN
AAsADQAOAAsADgAPAAsADwAQAAsAEAARAAsAEQASAAsAEgATAAsAEwAUABUAFgAXABgAGQAaABgAGgAbABgAGwAcABwAAAACAB0A
AwAHAB0ABwAKAB0ACgAeAB0AHgAfAB8ACwAUAB8AFAAVAB8AFQAXABcAGAAcABcAHAACABcAAgAgABcAIAAdABcAHQAfACEAIgAj
ACQAJQAmACQAJgAnACQAJwAoACgAKQAqACgAKgArACsALAAtACsALQAuAC8AMAAxAC8AMQAyADMANAA1ADMANQA2ADYANwA4ADYA
OAA5ADkAJgAlADkAJQA6ADsAIQAjADwAJAAoADwAKAArADwAKwAuADwALgAvADwALwAyADwAMgAzADwAMwA2ADYAOQA6ADYAOgA7
ADYAOwAjADYAIwA8AIqWAABmAGYAaP6oAJgADQEfAYsBUAGRAJABpv8sAWIA+P72//L/jQAzAEEAt/5J/6v+yP+M/jEAU/6hABz+
7wDT/i0DL/6LAwv+gQM//IEDP/wn/Bz9J/wc/aICwP2iAkj91ACQ/W0AvP0MANb9mP+C/dr+IP3c/kP9hf5W/Qb+4f0K/iL+G/5Z
/jb+lv6B/rP+8f4D/37+zv8B/5QAn/8W/+79JP55/Xb+Jv28/sv8Sv8Y/dv/dv3qAFT+XgAL/aL/FP3M/7T84v8t/L4AL/wNAUf8
QgFp/JcBy/y+ASX91gGT/dwBU/66ASb//gGA/k4C6v2qAmb9FQP1/GQDXP3BA7T9XAMW/gMDjf62Ahb/cwKu/6wDqgAKA04BMAJ0
AOYBtwGGA7cBhgORAnkCkQIEA5QDFALZA9gBOgOQAaICxQGRAmoAkQKWAKICkAC4AlEAUQMHAM4DPP+JA3z/DwOv/5ECvP6RArz+
twEnALcBU/8fAX//uv/X/Tz/qv3l/sf/Y/6cACT9x/3//jMAuv7EAFv9ugBB/9oAk/3qAPj9AAABAAIAAgADAAQABAAFAAEAAQAA
AAYAAQAGAAcAAQAHAAgACQAKAAsACQALAAwACQAMAA0ADQAOAA8ADQAPABAAEQASABMAEQATABQAEQAUABUAFQAWABcAFQAXABgA
FQAYABkAGgAbABwAGgAcAB0AGgAdAB4AGgAeAB8AGgAfACAAGgAgACEAGgAhACIAIgAjACQAIgAkACUAJgAnACgAJgAoACkAJgAp
ACoAJgAqACsAJgArACwALQAuAC8ALQAvADAALQAwADEALQAxADIALQAyADMALQAzADQALQA0ADUALQA1ADYANgA3ADgAOAA5ADoA
OAA6ADsAOAA7ADwAOAA8AD0AOAA9AD4AOAA+AD8AOAA/AEAAOABAAEEAOABBAEIAOABCAEMAOABDAEQAOABEAEUAOABFAEYARgBH
AEgARgBIAEkARgBJAEoARgBKAEsARgBLAEwATABNAE4ATwBQAFEATwBRAFIATwBSAFMATwBTAFQATwBUAFUATwBVAFYAVgBXAFgA
VgBYAFkAWgAAAAIABAABAAgABAAIAFsAEAARABUAEAAVABkAEAAZAFwAXQAaACIAXQAiACUAXgAmACwAXwAtADYAOABGAEwAOABM
AE4ATwBWAFkAWQBaAAIADQAQAFwAYABdACUAYQBeACwAYgBfADYAYgA2ADgATgBPAFkATgBZAAIATgACAAQACQANAFwACQBcAGAA
CQBgACUAYwBhACwAZABiADgAOABOAAQAWwAJACUAZQBkADgAZQA4AAQABABbACUABAAlAGMABABjACwABAAsAGUAXGgAAE4ASABS
/wL+qgCf/gABXP+aASj+MgCl/UwA2P38/zX95P7//Cr/l/xa/yP8EQBM/LQAf/xCAbz8vQEG/W0CkPz2AiP8vgPV/CkDQP1yArL9
rgIL/uECb/4vA1z/6ANc/+gDPQBhAT0AtwEPAbUAPQFSAD0A9f49APX+0P8//kEBJP9BAST/KgI//ioCP/7dA1b93QNW/SoCS/wq
Akv8QQFF/UEBdPwQ/xj8fv5j/Pr9jPyb/fj8Vv5W/T3/Vv0p/D/+Kfw//p3/vf6X/kX/Uv8//1z/8/9c/9gAjP1xAFz9D/2AAMj8
wP8zAlz/P/7YAPIBsf5LA9AB4QNXA9sCpgN7Al8CAgIzAd8C5QA+AGgC0P+JA/f+TANP/04CgP9lAWkArAHSAZwCjQHKA6wAqQPh
AKAC+ACzAekB2wEAAAEAAgADAAEAAAAAAAQABQAGAAcACAAGAAgACQAGAAkACgAGAAoACwAGAAsADAAGAAwADQAOAA8AEAAOABAA
EQAOABEAEgASABMAFAASABQAFQAVABYAFwAVABcAGAAYABkAGgAYABoAGwAbABwAHQAeAB8AIAAeACAAIQAhACIAIwAhACMAJAAk
ACUAJgAkACYAJwAoACkAKgAoACoAKwAoACsALAAoACwALQAtAC4ALwAtAC8AMAAwADEAMgAwADIAMwAwADMANAA0AAAAAgADAAAA
BQADAAUANQA2AAYADQANAA4AEgANABIAFQAVABgAGwAVABsAHQAeACEAJAAeACQAJwAeACcANwAeADcAOAAeADgAKAAeACgALQAw
ADQAAgAwAAIAOQA1ADYADQA1AA0AFQA6AB4ALQA6AC0AMAADADUAFQAdADoAMAAdADAAOQA7AAMAFQAVAB0AOQAVADkAOwA8AD0A
PgA8AD4APwA8AD8AQAA8AEAAQQBCAEMARABCAEQARQBCAEUARgBCAEYARwBIAEkASgBIAEoASwBIAEsATABIAEwATQAiWQAASwBJ
ANz+Tf60/Dj+Bf3n/Uf9iv0S/uD9j/6h/QL/WP0G/hr9+/zz/Dn9jfxo/SP86v5x/Nn/v/xIAPD8FAFl/W4Bqv3AAfj9CAJO/kYC
rP6mAQD/egH3/qr/9/6oAkv/qAKT/qADk/6gAwoAYPwKAGD8k/5L/ZP+S/1L/83+S/9e/XL+2ABN/un/sP1W/w/+9v9L/2v+/f7x
/bT+LADT/WcA/gA5Af4AOQGJARwC/gDe/f4A/fxaAAcDWgAHAyoC/fwqAt79iQG2/okBtv7+AIj//gCI/4kBZwCJARwCiQGaA5MC
mgNqA9YBagPWAd0D2gDdA9oAagMZ/2oDGf/dAyH+3QMh/moDZPxqA2T8kwIh/pMCIf5MAhn/TAIZ/5MC2gCTAtoATALWAUwC1gGT
AgAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAABQAGAAcACAAJAAcACQAKAAcACgALAAcACwAMAAcADAANAAcADQAOAAcADgAPAAcA
DwAQABAAEQASABAAEgATABAAEwAUABAAFAAVABYAFwAYABYAGAAZABYAGQAaABoAGwAcABoAHAAdABoAHQAeAB8AAQAAAB8AAAAg
ACEAIgAAACEAAAAGAAYABwAQACMAFgAaACMAGgAeACMAHgAkACMAJAAlACMAJQAfACEABgAQABUAIwAfABUAHwAgACYAIQAQABAA
FQAgABAAIAAmACcAKAApACoAKwAsACoALAAtACoALQAuAC8ALAArAC8AKwAwAC8AMAAxADEAMgAzADEAMwA0ADUAJwApADYAKgAu
ADYALgAvAC8AMQA0AC8ANAA1AC8ANQApAC8AKQA2ADcAOAA5ADkAOgA7ADkAOwA8AD0APgA/AD0APwBAAEAAQQBCAEAAQgBDAEMA
RABFAEMARQBGAEcASABJAEcASQBKAEoANwA5AEoAOQA8AEoAPAA9AEoAPQBAAEAAQwBGAEAARgBHAEAARwBKACdXAAAhAB0ANAG3
ADQBXQI2AF0CNgC3AD7+twA+/sn/NgDJ/zYAiP2v/Yj9r/2b/NoDm/zaA4j9NAGI/TQByf9SA8n/UgO3ALADsQKwA6QD9vykA1P8
MP0m/Nz8oPyj/Av9XPw6/bf8hP2A/bj9XP7k/a3/8/3pAPT9sQL0/JUA4vxy/8b8qf6Y/Ob9AAABAAIAAAACAAMAAwAEAAUAAwAF
AAYABwAIAAkABwAJAAoACgALAAwADQAOAA8ADQAPAAAADQAAAAMADQADAAYADQAGAAcABwAKAAwABwAMAA0AEAARABIAEwAUABUA
EwAVABYAEwAWABcAEwAXABgAEwAYABkAEwAZABoAEwAaABsAHAAQABIAHAASAB0AHAAdAB4AHAAeAB8AHAAfACAAIAATABsAIAAb
ABwA+3kAAFoAWgBp/rkCZf8HA7r+yAOP/WUDLfwcA3X8WwJ1/YMCdf2PAUf8jwFH/KYAU/2mAHL85P4a/G/+XPz6/ZD8gP0I/Tr+
df0f/3X9K/xp/iv8af5i/+f+jP54/1T/af5nAGn+pgBJ/6YASf+PAWn+jwHH/HH/P/+0/iAB5/5jASb/+AFL/pIBnf6S/2P+2P8E
/m8AXv6n/xn9DP/5/FP/k/yI/yP8igBr/AIBmfzeAQv9QgJQ/fEC9f08A1b+fgPC/rYDOf/mA7v/RAP8/xgD8/8NAvP/YwKAALkB
oABLAhIBygKYATQDNAKHA+cC5wIvA70CJgOmASYD/gGvAwsB3QO2AGEDRADnArD/dAL6/g8CygA3AvQAXQI7Al0CkwGiAU7/vwGV
/2EBKgC7ARYAwQA0/3wAff8eALb/tP9+APn/OQFQAOT/Df86AEX95QAkAW4Acv+eAib/PwG+/cIAfP3uAfoB4ADf/1QCsv4AAAEA
AgAAAAIAAwAAAAMABAAAAAQABQAAAAUABgAAAAYABwAHAAgACQAHAAkACgALAAwADQALAA0ADgALAA4ADwALAA8AEAAQABEAEgAQ
ABIAEwATABQAFQATABUAFgAXABgAGQAXABkAGgAaAAAABwAaAAcACgAaAAoAGwAaABsACwAaAAsAEAAQABMAFgAQABYAFwAQABcA
GgAcAB0AHgAfACAAHQAfAB0AHAAhACIAIwAkACUAJgAkACYAJwAkACcAKAAkACgAKQAkACkAKgAkACoAKwAkACsALAAsAC0ALgAs
AC4ALwAsAC8AMAAsADAAMQAsADEAMgAzADQANQA1ADYANwA1ADcAOAA1ADgAOQA1ADkAOgA1ADoAOwA8AD0APgA8AD4APwA8AD8A
QAA8AEAAQQA8AEEAQgA8AEIAQwA8AEMARAA8AEQARQBGAEMAQgBHAEgASQBKAEsATABKAEwATQBKAE0ATgBKAE4ATwBQABwAHgAc
ACEAIwBRACQALAA7ADwARQBCAEcASQBSAEoATwBTAFAAHgBTAB4AVAAfABwAIwAfACMAVQBWAFEALAA1ADsARQA1AEUAVwA1AFcA
RgBGAEIASQBGAEkAUgBGAFIATwBYAFMAVABVAFYALAA1AEYATwA1AE8AWAAfAFUALAAzADUAWAAzAFgAVABZAB8ALAAyADMAVABU
AFkALABUACwAMgDgVgAADAAMAHv8VPx3/Zr9d/26Anf9VPx3/aj8fgKo/H4CVPyFA1T8hQOsA3v8rAN+AroCfgKa/QAAAQACAAAA
AwAEAAUABgAHAAUABwAIAAkAAAACAAkAAgAKAAEAAAAEAAEABAAFAAgACQAKAAgACgALAAsAAQAFAAsABQAIADhsAAA6ADYAUv6R
AE38kQBN/KT/5v2k/6f8zP0Y/GT9hfwM/eT8p/yd/Ub9Df7O/Zz+xP7q/oL/Jv9UAH7+mQCS/fD+Jv1S/i4AZAOT/tUDFf4HA07/
qAJ+ADMCb/0zAm/9QQGA/0EBf/9C/Vb/JP06/if9bv6r/JD+K/xV/y/80P8+/C4AYPxsAJv8hADa/I4ALP2PAC7/EQFh/qwBr/1j
Ahn9NwOh/IgDGP3oA4L9OQPU/Z4CPP4VArn+ngFH/50CBwCeA+EAtwKNAf0ByAAkAQgAjwAsAhMB6QGaAdIC9wAcA3X/Lv3SALwA
jwB8AQAAAQACAAAAAgADAAQABQAGAAQABgAHAAQABwAIAAQACAAJAAQACQAKAAQACgALAAQACwAMAAwADQAAAAwAAAADAAwAAwAO
AAwADgAPAAwADwAEABAAEQASABAAEgATABAAEwAUABQAFQAWABQAFgAXABQAFwAYABkAGgAbABkAGwAcABkAHAAdABkAHQAeABkA
HgAfABkAHwAgABkAIAAhABkAIQAiACMAJAAlACMAJQAmACMAJgAnACMAJwAoACgAKQAqACgAKgArACgAKwAsAC0ALgAvAC0ALwAw
AC0AMAAxAC0AMQAyADMANAA1ADMANQA2ADMANgAQADMAEAAUADMAFAAYADcAGQAiADcAIgAjACMAKAAsACMALAAtACMALQAyACMA
MgA4ACMAOAA5ADkAMwAYABgANwAjABgAIwA5ALZVAAAyADIA0v1O/7z+BwC8/pwALQEHAFP/Tv8z/87+Iv3O/iL9IPwU/j39FP72
/e8B9v0U/iD8FP5l/O8BZfzvASL86AIi/OgCzv7S/VMBLQGcACMCUwHvAT39IwJO/y0Azv5mAE7/SgA4A9//4AMD/5UDUf8SA47/
kAJE/pACi/6wAjr+NQPO/b0D9vxgA4P9kAKA/JACgPzRAGf90QBn/bwBjgK8AY4C0QCAA9EAgAOQAlgCkAIQA34DAQLQA64BLQNG
AZAC6P+QAn8AxwIAAAEAAgADAAEAAAADAAAABAADAAQABQAGAAcACAAGAAgACQAGAAkACgAHAAsADAANAA4ADwANAA8AEAARAAAA
AgARAAIAEgAFAAYACgAIAAcADAAIAAwADQATABEAEgATABIAAwAUAAgADQAUAA0AEAAVABMAAwAKABQAEAAKABAAFgAXABUAAwAX
AAMABQAFAAoAFgAFABYAFwAYABkAGgAYABoAGwAYABsAHAAdAB4AHwAdAB8AIAAdACAAIQAdACEAIgAiACMAJAAkACUAJgAnACgA
KQAnACkAKgAnACoAKwArACwALQArAC0ALgArAC4ALwAwADEAGAAwABgAHAAiACQAJgAiACYAJwAnACsALwAnAC8AMAAnADAAHAAn
ABwAHQAnAB0AIgBbiAAAWwBVAMH+vv2A/779gP9N/v7/vv1H/r79R/4I/f7/CP3+/yX83AAl/NwACP2uAQj95wEp/KYCNPzlAkT8
GgNf/EgDlvxeA/38XwNOAPADTgDwAzABuQEwAbkBTgB0Ak4AtwEZ/bcBvv3cAL793ABN/poBTf6aAQT/3AAE/9wAYv+PAWL/jwEZ
AZn+GQGZ/mL/UP8EAFD/egDIAHoAyAAEAP7/Yv/+/wT/iP4E/4j+Tf7B/k3+/v9N/nQCNP1wAh/9YAIX/Sb/JgL8/yYCDwCYAqAA
JgJc/iYCXP7dAZ/9IAJN/YQB6/ztAID8YwAQ/O3/lvwI/w79kf8O/SX88/0l/PP92gBc/poBXP5nAdQBZwHUASYCaQEmAmkBSAMs
AEgDPwDKA2n/2wNW/0gDl/5IA5f+mAI4/5gCoACYAmj9SAIh/isDXv6HA3392wM7/XQD5fwIA4P8ogIf/EoCnfyJAd0BYwPdAYMC
zgODAs4DYwMAAAEAAgADAAQABQADAAUABgAGAAcACAAGAAgACQAKAAsADAAKAAwADQAKAA0ADgAKAA4ADwAKAA8AEAARABIAEwAR
ABMAFAAUABUAFgAXABgAGQAaABsAHAAaABwAHQAeAB8AIAAhACIAIwAhACMAJAAhACQAJQAmACMAIgAmACIAJwAmACcAKAAoACkA
KgAoACoAKwAoACsAAAAoAAAAAgAoAAIALAADAAYACQADAAkACgARABQAFgARABYALQARAC0ALgAgACEAJQAgACUAJgAmACgALAAm
ACwAAwAQABEALgAQAC4ALwAQAC8AFwAeACAAJgAeACYAAwAKABAAFwAKABcAGQAdAB4AAwADAAoAGQADABkAGgADABoAHQAwADEA
MgAzADQANQA1ADYANwA1ADcAOAA1ADgAOQA1ADkAOgA1ADoAOwA1ADsAPAA8AD0APgA8AD4APwA8AD8AQABAAEEAQgBAAEIAQwBA
AEMARABEAEUARgBGAEcASABGAEgASQBJAEoASwBJAEsATABMADAAMgA1ADwAQAA1AEAARABGAEkATABGAEwAMgBGADIATQAzADUA
RABEAEYATQBEAE0AMwBOAE8AUABOAFAAUQBOAFEAUgBOAFIAUwBOAFMAVABOAFQAVQBOAFUAVgBXAFgAWQBXAFkAWgATZgAAPAA+
AJj9XgCN/mkCjf7sAo3+KAGN/qwBAgIoAVD+XgDj/Av/VPy2/hP9Av65/Xf+W/4E/xL/BP+V/ZX9/Pw8/V/95vy3/Yj8aP4E/RH/
mv2r/0b+LwAE/7z/Uf08/+b8AwBL/JAA1PwTAXn9hwE1/uYBBP/2ASb9DgEu/ToBxPxPAVr8DwJX/IYCY/zOAoD8EgPA/EADIP1o
A8D9jQOs/qwD4P+Y/bUDAgLsAgICrAFq/XD/I/4B/i4A0v0cAjH9BAO1AwICaQLl/eL/pP58/pIAZP41Akr9BANeAOQABP9TAoX9
dv9eAHAC6/0e/+D/mwIE/wAAAQACAAAAAwAEAAUAAwAAAAUAAAAGAAcACAAJAAcACQAKAAcACgALAAcACwAMAA0ADgAPAA0ADwAQ
AA0AEAARAA0AEQASAA0AEgATAA0AEwAUABUAFgAXABUAFwAYABUAGAAZABUAGQAaABUAGgAbABwAHQAeABwAHgAfABwAHwAgABwA
IAAhABwAIQAiABwAIgAjABwAIwAkACQAJQAmACQAJgAnACgAAAACACgAAgApAAEAAAAEAAEABAAqACsABwAMACwADQAUAC0AFQAb
AC4AHAAkAC8AKAApAC8AKQAwADAAAQAqADEAKwAMADIALAAUADMALQAbADQALgAkADQAJAAnADUALwAwADUAMAAqADUAKgAFAAYA
MQAMAAwAMgAUADYAMwAbADcANAAnADgANQAFADgABQAGAAYADAAUADkANwAnADoAOAAGADoABgAUADoAFAA2ADoANgAbADoAGwA7
ADsAOQAnADsAJwA6AMp2AAA5ADkARQAj/SwBI/0sAYT+xAEj/Tz8I/08/Ef8wANH/MADI/2tAiP9rQLS/kIDc/6RA97+8AM//0wD
m/+xAg8AJAKVAKoBKAGiAygBogMFAqIBBQKWAmoDiQG5AyQB8AKqADECLAEFAt7+BQJL/zsC5v7uAmD+qQOI/UgD8/2oAk3+BQJc
/AUCXPwoATL+KAGs/In/EPwk//79WP+7/jIAWv8oAZcAKAFAATIACQJY/3j8xf7T/GD+U/2//lP9I/00/iP9NP6E/sn+hP7J/iP9
rv8j/a7/hP5FAIT+Pv0CAMQBhP7B/Y4AAAABAAIAAwAEAAUAAwAFAAYABgAHAAgACQAKAAsACQALAAwACQAMAA0ACQANAA4ACQAO
AA8ACQAPABAAEAARABIAEAASABMAEwAUABUAEwAVABYAEwAWABcAEwAXABgAGQAaABsAGQAbABwAGQAcAB0AGQAdAB4AGQAeAB8A
HwAgACEAHwAhACIAIwAkACUAIwAlACYAIwAmACcAKAApACoAKgAlACQAKgAkACsAKwAsAC0ALQAuAC8ALQAvADAALQAwADEAMQAy
ADMAMQAzADQANQAAAAIAAwAGAAgAAwAIAAkAEAATABgAEAAYABkAEAAZAB8ANgAjACcAKgArAC0AKgAtADEAKgAxADQAKgA0ADUA
KgA1AAIAKgACADcAKgA3AAMAKgADAAkAKgAJABAAOAA2ACcAKAAqABAAKAAQAB8AIgA4ACcAJwAoAB8AJwAfACIAsm0AAFIAUADm
/C/+PPy+/CH9Nvyq/YH9Kv7a/mD9Zf+w/6z//AACAEYBggBKAq7/AgIKAKYBZQAsAQQAmAGI/9ABNP8/Apn/UwFR/7D/zAA0AOUB
eP8aAkf/GgID/3EBqP7DADv+HgDD/ZH/ZP7x/tT+c//U/if8sP/k/LD/R/8bANr+egBD/9AAm/41Af79sP8n/LD/3Pz9/4b8OwAl
/A4BpvzKAUn9fQKm/EYDJ/ygA6D86gPs/BcDYP1dAvn9xQKh/h0DXv9kAzAAmgMXAQUDTgHdAkYBogFGAeEB6QEeARoCwgMaAsID
CQN0AQkDdAHbA3QA2wN0AAkDUv4JA9T9YAMC/cwDc/wWAy/9qgLF/TcCR/7lAkf+GgL6ABoCvwGs/sMAewF4ANcAGwA5AH8AXP2R
AoIAfP0yAaH8mgEW/OEA0Px+AGb9EQD7/dwAAAABAAIAAAACAAMAAAADAAQAAAAEAAUABgAHAAgACQAKAAsACQALAAwACQAMAA0A
CQANAA4ACQAOAA8AEAAHAAYAEQASABMAEQATABQAEQAUABUAEQAVABYAEQAWABcAEQAXABgAEQAYABkAEQAZABoAEQAaABsAGwAc
AB0AHQAeAB8AHwAgACEAGwAiACMAJAAlACYAJAAmACcAJwAoACkAJwApACoAJwAqACsAJwArACwAJwAsAC0AJwAtAC4AJwAuAC8A
JwAvADAAJwAwADEAJwAxADIAJwAyADMANAA1ADYANgA3ADgANgA4ADkANgA5ADoANgA6ADsANgA7ADwANgA8AD0APQA+AD8APQA/
AEAAPQBAAEEAPQBBAEIAPQBCAEMAPQBDAEQAPQBEAEUARgAQAAYABgARABsABgAbAB0ABgAdAB8AHAAbACMAHAAjACQAHAAkACcA
NgA9AEUANgBFAEcANgBHAEgASQAGAAgARgAGAB8ARgAfACEASgAcACcANAA2AEgANABIAEkANABJAAgANAAIAEsAIQBKACcAMwA0
AEsAMwBLAAkARgAhACcAJwAzAAkAJwAJAA8AJwAPAEYATABNAE4ATABOAE8ATABPAFAATABQAFEAFG8AAEsASwAb/Uj+U/zY/Db9
Q/zZ/Y79c/7o/q79f/+ZAJj/iQGY/4kBBwDg/sD9v/96/r//6v6ZAOr+mQB6/okBev6JAer+eAJ6/uP/wP0a/z39If7U/OL+IPzq
/7L8aAAL/dQAaf0AAsD9ZQFb/XUCpfwRAyr84QO3/EwDI/1SAsD9YQPA/WEDwACJASUBEQMlAREDtAHAA7QBwAM4A5MBOAOTAeAD
kQDgA5EAOAOG/jgDhv4QAwD+agMW/dgDjPwdA1P9swL1/T4Chv4MA4b+tAFr/+wBa/9tAs4CbQLOAuwBLv+0AS7/JQGZACUBmQDA
AOD+wAC//5j/v/8HAJkABwB4Aur+iP98/ev/wP14AgcAeAKY/4kBwACR/ToBp/yhAR/85ADm/IAAiP0QABn+4gAAAAEAAgAAAAIA
AwAAAAMABAAAAAQABQAGAAcACAAJAAoACwAMAA0ADgAMAA4ADwAQAAoACQAQAAkAEQASABMAFAASABQAFQASABUAFgASABYAFwAY
ABkAGgAYABoAGwAYABsAHAAYABwAHQAYAB0AHgAeAB8AIAAhACIAIwAjACQAJQAmACcAKAAmACgAKQApACoAKwArACwALQArAC0A
LgArAC4ALwArAC8AMAArADAAMQAxADIAMwAxADMANAAxADQANQA2ADMAMgA2ADIANwA2ADcAOAA2ADgAOQA2ADkAOgA7AAkAPAA7
ADwAPQA7AD0APgA+AAYACAA8AAkACwA8AAsADAA8AAwADwA8AA8APwBAABIAFwBAABcAQQAmACkAKwAmACsAMQAmADEANQA6ADsA
PgA6AD4ACAA6AAgAQgBDADwAPwARAEAAQQAlACYANQAlADUANgAQABEAQQAQAEEAGAAQABgAHgAQAB4AIAAjACUANgA/ABAAIAAh
ACMANgAhADYAOgBDAD8AIABEACEAOgBEADoAQgBCAEMAIABCACAARABFAEYARwBFAEcASABFAEgASQBFAEkASgDcXwAAQgA4AN7+
3P0e/4z/PP69/wj+Y/7c/cb9ov0+/YH+2vys/jf9YACE/WAAXgBm/14AZ/9K/Xz/yPyd/478tP94/PL/Wvx9AEv8lQFN/OIBYPwC
AnP8NQKr/FkCAf1xAnr9gAIZ/vgBTf6jAYD+kwGE/XYBOP1oAEL9gQAu/U8BLP1RAwz/2AL2//cBn/9PAuz+nAIv/tcCev35Atz8
8QND/dkDqf2fA1X+wgDhAsIA2QO8/9kDvP/hAjf8BP0P/Lb8gfx0/On8J/wV/X38XP09/aD9eP7F/RgAyP3yAb0D8gG9A+ECzPzh
Asr8LQCv/MH+dvyu/V8BQQEeAPABdP9KAYkAqABoAQAAHQK9AAAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAABQAGAAAABgAHAAgA
CQAKAAgACgALAAgACwAMAAgADAANAAgADQAOAAgADgAPAAgADwAQABAAEQASABAAEgATABAAEwAUABAAFAAVABAAFQAWABAAFgAX
ABgAGQAaABgAGgAbABwACAAQABcAGAAbAB0AHAAQABAAFwAbABAAGwAeABAAHgAdAB8AIAAhAB8AIQAiAB8AIgAjAB8AIwAkAB8A
JAAlAB8AJQAmAB8AJgAnAB8AJwAoACkAKgArACkAKwAsAC0ALgAvAC0ALwAwAC0AMAAxAC0AMQAyAC0AMgAzAC0AMwA0ADUANgA3
ADUANwApADUAKQAsADUALAA4ADUAOAA5ADUAOQA6ADUAOgA7ADsALQA0ADsANAA1ADwAPQA+ADwAPgA/ADwAPwBAADwAQABBAIBf
AAAvACkASv6sAAv/vQEt/hgCvv18ATr96ACq/GIAF/zx/578AP9W/aL/Vv0l/Er+JfzRAFP9wP5T/cD+YvzpA2L86QNT/d4BU/3e
AeL+dwPi/ncDzv/eAc7/3gFGAZkDRgGZAzMC3AEzAm0CwgLHATwDqwDbA///NwPPALoCiAEzAhT/MwIU/0YB0QBGAdEAzv9A/87/
QP/i/tEA4v7Y/VMC2f54A+r92QOV/WoDJ/34Aqv8jwIs/DcCqvxhAUL90AEAAAEAAgAAAAIAAwAAAAMABAAAAAQABQAAAAUABgAA
AAYABwAAAAcACAAAAAgACQAAAAkACgALAAwADQALAA0ADgAOAA8AEAARABIAEwARABMAFAAVABYAFwAVABcAGAAYABkAGgAYABoA
GwAYABsAHAAYABwAHQAYAB0AHgAeAB8AIAAeACAAIQAeACEAIgAiACMAJAAiACQAJQALAA4AEAALABAAEQALABEAFAALABQAFQAL
ABUAGAALABgAHgAeACIAJQAeACUACwAmACcAKAAmACgAKQAmACkAKgAmACoAKwAmACsALAAmACwALQAmAC0ALgDvUwAAHAAaAAz9
1/0A/mb/AP64AAD+1/0A/nb+DP2nAZP/uACLAHb+iwCnAZP/Zv/EApICtwOSArcDkwNJ/JMDSfySArsBkgKFAXL9+P94/TcA9Pxj
AG38UQFy/AQCivxoArT8pQL5/LcCKf3DAoT9ugGZ/a0Bf/0AAAEAAgAAAAMABAAFAAAAAgAFAAIABgABAAAABAABAAQABwAIAAUA
BgAIAAYACQAJAAEABwAJAAcACAAKAAsADAAKAAwADQANAA4ADwAQABEAEgAQABIAEwAQABMAFAAQABQAFQAQABUAFgAQABYAFwAQ
ABcAGAAQABgAGQAKAA0ADwAKAA8AGgAbABAAGQAZAAoAGgAZABoAGwDuTgAANwA1ANQAawAw/2MAG/9F/3b+Ff1D/sX8rP58/Az/
Jfw3/2T8f//v/M7/1v0BAMv+HQC//44Axf4XAej9aABc/Z//8fz4/5L8QwAl/AoBmPy9AS79eQKc/FIDKfygA5r8/QP//CADaP1j
AvP9ygKd/iIDXv9qAzQAoAMiAQUDWgHZAlIBKgCJAq8DiQKvA3YDMv92A8X+xf0qAFIBgAJrAPv+g/4sAnr/uwGs/ksBWf+R/sAC
7f6NAwL+2wOd/f4CIv0sApf8bgED/NAAivzJ/zb9jwA2/TD8Jf4w/CX+9gEAAAEAAgADAAQABQADAAUABgADAAYABwADAAcACAAD
AAgACQADAAkACgADAAoACwALAAwADQAOAA8AEAAOABAAEQAOABEAEgAOABIAEwATABQAFQATABUAFgATABYAFwATABcAGAATABgA
GQATABkAGgATABoAGwATABsAHAATABwAHQATAB0AHgATAB4AHwAgACEAIgAgACIAIwAgACMAAQAkAAMACwANAA4AEwAlACAAAQAl
AAEAAAAlAAAAJgAnACQACwALAA0AEwAfACUAJgAfACYAKAACACcACwATAB8AKAATACgAKQATACkAKgATACoAAAAAAAIACwAAAAsA
EwArACwALQArAC0ALgArAC4ALwArAC8AMAArADAAMQArADEAMgArADIAMwAzADQANQAzADUANgAzADYAKwChTwAALAAqAIEBpf1W
AqX9VgJKALX+Vfyc/1X8nP/N/OACzfzgAmL81ANi/NQDJgFvAiwC3gMsAt4DDwOg/g8DoP4sAgkALAIJACYB9wAmAfcALAK1/iYB
nP+l/Zz/SgAgAEoAIACl/fUApf31AEoAgQFKAIEBLAKBASYB4AJKAOACpf1vAiYBZv6XAs7+jwPs/dcDkv3/AiX9MAKo/HYBIvza
AKT83P8i/XQAIv0p/A/+KfwP/ukBAAABAAIAAwAEAAUABgAHAAgABgAIAAkACgALAAwACgAMAA0ADQAOAA8ADwAQABEADwARABIA
EwADABQAEwAUABUAEwAVABYAFgAXABgAFgAYABkAGgAAAAIAFAADAAUAFAAFAAYADQAPABIADQASABsAHAATABYAHAAWABkAHAAZ
ABoAHAAaAAIAHAACAB0AHgAUAAYAHgAGAAkACgANABsACgAbABwAHQAeAAkAHQAJAB8AHwAKABwAHwAcAB0AIAAhACIAIAAiACMA
IAAjACQAIAAkACUAIAAlACYAIAAmACcAIAAnACgAKAApACoAKAAqACsAKAArACAAs2wAACoAJABc/Zf+U/z1/Cn9S/zo/ZL9m/7k
/uL9jP/i/gD+xf9t/8X/uQCyAG3/xf8A/sX/jP7i/poBsgC5AJoBjP6aAZoBiP70Agj9ygN5/BYD+f0kAoj+4wKI/nYCTgJ2AgsC
Nv10AD79rwC8/NQANvxIAkX8wgJi/AIDiPw3A9b8SwNM/UwDdgLmA3YC5gNsA4j+bANLAlj9OgJB/TD+vwCj/IsBGvzQAKX97f8A
AAEAAgAAAAIAAwAAAAMABAAAAAQABQAGAAcACAAJAAcABgAGAAoACwAMAAYACAAMAAgADQAJAAYACwAJAAsADgAJAA4ADwAPAAwA
DQAPAA0ACQAQABEAEgAQABIAEwAQABMAFAAUABUAFgAXABgAGQAXABkAGgAXABoAGwAXABsAHAAXABwAHQAXAB0AHgAXAB4AHwAg
ACEAIgAgACIAIwAgACMAEAAgABAAFAAgABQAFgAgABYAJAAlABcAHwAfACAAJAAfACQAJQAmACcAKAAmACgAKQBOkAAAQwA/ABX+
ugA2/LoANvzR/yP90f8j/QX+HfxE/ZT8Svyq/Uj97f3+/GL+rfy7/oj8Vv9m/AABV/yUA2P8tQPi/OMDWf3LAUL9nP9J/Q//Yf3A
/n39Ff4Y/l3+vf2eACkBUAEpAVAB1QGo/ikBqP6R/YL/kf2C/2oAiQJqAO//FADv/wP+pADh/qQAcv9hAXL/YQHh/qQAA/6kAEL+
4QFC/hUCjf3qApv9LQO4/U8D2P1jAwL+bQNQ/m4DKQHSAikBRf+uA0X/KQEgACkBIAD1AvIB9QLyAXMCngBzAvIB1QHyASkBGAIU
ANICrgOJAmX+GAJO/oMCVv7W/fQC/fy2Az78KAPz/HkCe/3JAUv+aAIAAAEAAgAAAAIAAwAAAAMABAAEAAUABgAEAAYABwAEAAcA
CAAEAAgACQAEAAkACgAEAAoACwAEAAsADAAMAA0ADgAMAA4ADwAMAA8AEAAMABAAEQAMABEAEgAMABIAEwAUAAAABAAEAAwAEwAE
ABMAFQAEABUAFAAWABcAGAAZABoAGwAZABsAHAAZABwAHQAeAB8AIAAeACAAIQAeACEAIgAjACAAHwAfACQAJQAmACcAKAAmACgA
KQAmACkAKgAmACoAKwAmACsALAAsAC0ALgAvADAAMQAvADEAMgAvADIAMwA0ADUAFgA0ABYAGAA0ABgANgA3ABkAHQA4AB4AIgA4
ACIAIwAjAB8AJQAjACUAJgA5AC8AMwA5ADMANAA5ADQANgA5ADYANwA5ADcAHQA5AB0AOgA7ADgAIwA7ACMAJgA7ACYALAAuADkA
OgA8ADsALAAsAC4AOgAsADoAPAA9AD4APwA9AD8AQAA9AEAAQQA9AEEAQgDAjAAARgBIAGL9jf1W/vT/Vv5PAFb+Df9W/mb/Vv4i
/lb+f/7nASL+m/6N/Y39Jv1T/Nv8Dv0i/Gb+mPwO/+P8n/81/d7+jf07AY39iwAe/cgBn/zAAib80AOi/MECFP18AY39Yv3kAOcB
TwDnAWb/5wF//h/+V/3lAuQA5wH0/+cBDf/lAo39KQBsAjcAXgOV/l4Dn/7eA7T93gOq/V4DcfxeA3H8lwJ9/ZcCrvylATD8bAF8
/BYBtvy0AGb9DQHl/XsBO/7/AXH+lwLe/uYBPP7sAWT+jwF3/isBRP8sAbj/RgH2/3sBFQDUAVD9OgIN/ekBJv/xAVD/lwI+/xwC
kQAyAXYB7gF2Ab4CkQLuAYMDMgGDA3wDkQB8A5ECvgIAAAEAAgAAAAMABAAAAAUABgAHAAUAAAAHAAAACAAJAAoACwAJAAsADAAJ
AAwADQAJAA0ADgAJAA4ADwAQABEAEgAQABIAEwAQABMAFAAQABQAFQAQABUAFgAXAAAAAgAXAAIAGAABAAAABAABAAQAGQADAAAA
BgADAAYAGgAbAAkADwAcABcAGAAcABgAHQAdAAEAGQAeAAMAGgAIABsADwAfABwAHQAfAB0AGQAfABkAHgAfAB4AGgAfABoABwAH
AAgADwAHAA8AEAAHABAAFgAHABYAHwAgACEAIgAiACMAJAAiACQAJQAlACYAJwAlACcAKAApACoAKwApACsALAApACwALQApAC0A
LgApAC4ALwApAC8AMAAxADIAMwAxADMANAAxADQANQAxADUANgAxADYANwAxADcAOAA4ACAAIgAiACUAKAAiACgAOQAiADkAOgA6
ACkAMAA7ADEAOAAiADoAMAAiADAAPAA9ADsAOAA4ACIAPAA4ADwAPQA+AD8AQABBAD8APgBBAD4AQgBBAEIAQwBEAD4AQABEAEAA
RQBFAEEAQwBFAEMARADrXwAAOgA2AHkANgB3ATYAfQG4AU8CNgCz/jYAs/5G/1UARv8aAJv+t//4/SL/ZP1T/uP8tv6E/Af/IPzK
/6b8YQA+/dIA4v0hAY/+gQHJ/fkBH/2OApL8AwNG/EMDJvyUA6T89wMR/UEDcP2rAvH9MwKP/tgBRv/JA0b/yQM2AEUDNgB9AaEC
fQHgA38A4AN/AKECEv+hAhL/uAF/ALgBfwDHAE8CuAFFA6ECJP0cAiT9LPwe/iz8Hv65AX3+nAAz//IA8f6yAZL+hAIe/lMCHv7g
AyT94AMk/ScCbvxAAkD88AAJ/BgAxPzX//H8jwAAAAEAAgADAAQABQADAAUABgADAAYABwADAAcACAADAAgACQAJAAoACwAJAAsA
DAAJAAwADQAJAA0ADgAJAA4ADwAJAA8AEAAQABEAEgAQABIAEwAQABMAFAAQABQAFQAQABUAFgAWABcAGAAWABgAGQAWABkAGgAb
ABwAHQAbAB0AHgAfACAAIQAfACEAIgAiACMAJAAiACQAJQAmAAAAAgADAAkAEAAQABYAGgAQABoAGwAfACIAJQAfACUAJgAfACYA
AgAfAAIAJwADABAAGwADABsAHgADAB4AKAAoAB8AJwAoACcAAwApACoAKwApACsALAAsAC0ALgAsAC4ALwAsAC8AMAAsADAAMQAx
ADIAMwAxADMANAA0ADUANgA0ADYANwA0ADcAOAA0ADgAOQA0ADkAKQA0ACkALAA0ACwAMQDjiQAAaQBvAOz/DwFPAIIAewCXAPv+
+/w5/v/8Zv6W/IH+K/wm/zL8iP9L/Mv/gfzo/9f87P/Y/pAAgP7kACT/kgFk/gwAZP4MAIz9kgGM/ZIBMPyCAjD8ggKM/ekDjP3p
A2T+ggJk/oICJP+/AyT/vwP4/4IC+P+CArUAkgG1AJIB+P8rAfj/SwF8AJAAogAYAQUBdgF8AbMBBgLYAaICeAKAAdUBiQH8ASYB
DgK9APECxQArA9gAUgPzAHkDKwGWA6sBsgNyAwkAcgMJAKIC9QCiAtcANgLs/z0B7P+/Af/+vwFy/8oC4f4iA8L+GgMF/hoDMf6t
A1D93QMb/SQD1Px0An381gEX/FIBdP2/Ab39WwJm/lsCK/6/Ab38zAC8/Bn/h/1pAIf9BgH//QYB//1pAKT+aQCk/gYBpfwO/oX9
CP+H/bb///22///9CP+k/gj/pP62/xz/CP92/Ef9IvyU/H/8YPzS/CP8E/2e/EL9J/14/U/+F/8G/aICkQEc/wYBHP9pABz/tv8c
/0/+kgEk/7wC4wHs/wD/ywKiAkQAvP+mANYBWgCDAQAAAQACAAMABAAFAAMABQAGAAMABgAHAAMABwAIAAMACAAJAAMACQAKAAsA
DAANAA4ADwAQAA4AEAARABEAEgATABEAEwAUABQAFQAWABQAFgAXABgAGQAaABgAGgAbABsAHAAdABsAHQAeAB8AIAAhACEAIgAj
ACEAIwAkACEAJAAlACYAJwAoACYAKAApACYAKQAqACYAKgArACYAKwAsACYALAAtACYALQAuAC8AMAAxAC8AMQAyAC8AMgAzADQA
NQA2ADYANwA4ADYAOAA5ADYAOQA6ADoAOwA8ADoAPAA9ADoAPQA+ADoAPgA/ADoAPwBAADoAQABBADoAQQBCADoAQgBDAEQAQQBA
AEQAQABFAEUARgBHAEUARwBIAEkASgBLAEkASwBMAEcARgBNAEcATQBOAEcATgBPAEcATwBQAFAAUQBSAFAAUgBTAFQATgBNAFUA
VgBXAFUAVwBYAFUAWABZAFUAWQBaAFUAWgBbAFwAAwAKAFwACgALAA4AEQAUAA4AFAAXAA4AFwAYAA4AGAAbAF0AJgAuAF0ALgAv
ADYAOgBDADYAQwBEADYARABFADYARQBIADYASABJADYASQBMADYATABeAF8ARwBQAF8AUABTAF8AUwBgAE0AVQBbAGEAXAALAGIA
DgAbAGIAGwAeAGIAHgAfAGIAHwAhAGMAXQAvADQANgBeADQAXgBfADQAXwBgADQAYABUAFQATQBbAGQAWwBhAGQAYQALAGQACwAN
AA0AYgAhAGUAYwAvAFQAWwBkAFQAZAAAAGYAZAANAGYADQAhACUAZQAvACUALwAzACUAMwBnACUAZwBoADQAVAAAADQAAAACAAIA
ZgAhAAIAIQAlAAIAJQBoAAIAaAA0ADxoAABHAE0ALP+0AbIAEgK9ACMCAwGaASz/JwJB/icCQf7aA1P92gNT/ScCPvwnAj78PgE+
/T4BB/18AEH+DAFB/j4B9/4+AYr/tgAoAFkB9f6D/z3/5v+//Lv/avwL/wz8ev6B/Jj98fxY/lP9SP9T/Sb8Qf4m/EH+8v+0/if/
x/5C/3AB5v/mAYv/ZwI6/4AAOv80/5z+ov/I/qL/JPyLAEb9iwBl/kICZf5CAkb9iwAk/IsAbfxCAm38QgIq/DUDKvw1A9v+WwPM
/qADOf/0A5z/bgPJ//ICAAAYAocAegIDAdECigEcAxwCWQO6ArkCBAOPAvsCOwH7AoIBmQORANwDTgBEA/v/sgKZ/ysCZwElARoC
IwLFAIoAyAGeAer/8/8AAAEAAgADAAEAAAAAAAQABQAFAAYABwAFAAcACAAIAAkACgAIAAoACwALAAwADQALAA0ADgAPABAAEQAS
ABMADQANAAwAFAANABQAFQANABUAFgAWABcAGAAWABgAGQAZABoAGwAZABsAHAAcAB0AHgAfACAAIQAiAB4AIwAiACMAJAAiACQA
JQAiACUAJgAiACYAJwAiACcAKAApACYAJQAlACoAKwAsAC0ALgAsAC4ALwAvADAAMQAvADEAMgAvADIAMwAvADMANAAvADQANQA1
ADYANwA1ADcAOAA1ADgAOQA1ADkAOgA1ADoAOwA8AD0APgA8AD4APwA8AD8AQAA8AEAAQQBCAAMAAAAAAAUACAAAAAgACwAAAAsA
DgAAAA4ADwAAAA8AEQANABYAGQANABkAHAANABwAHgAeACIAHwAhACIAKAAhACgAKQApACUAKwApACsALAApACwALwA7ADwAQQA7
AEEAAAA7AAAAAgA7AAIAQwBCAAAAEQBCABEARAASAA0AHgASAB4AHwAhACkALwAhAC8ANQA1ADsAQwA1AEMARQA1AEUAQgA1AEIA
RAA1AEQARgA1AEYAEgA1ABIAHwA1AB8AIQC6eAAATgBWADD/LACs/5v/2P+9/9j/JfzFAJP+xQAm/5MBJv/FAEX9xQDa/ZMBRf3F
ACX8xQB3/OwDd/zsA0X9egJF/XoC2v2JA9r9iQOT/noCk/56Aib/iQMm/4kD3v96At7/egJrALcDawC3AzsBrQI7AfwC3wEVAg8C
zAE7AQEDRAIBA5cB3wOXAd8DFgP4ARYDIgKvAzMB2wP8ABYDUP8WA1D/XQNc/F0DXPx4Aif9eAL+/H0BxPyTAMv99AAV/ngCP/94
Aj//lwETAJcBEwBEAqYARAIw/3gAMP/0AHj8wf8U/BH/Uvyv/pv8H/7k/I7+5Px//LD9+/2w/RsAXP77/bD9f/yw/SP9kwHa/awB
RAJc/hsAMP8j/ZMBk/7FAN7/dQDpAeT/HQF8/7UAxQBrAJMB3v8kATsBkwFrAAAAAQACAAIAAwAEAAIABAAFAAIABQAGAAMABwAI
AAkABwADAAMACgALAAsADAANAAsADQAOAAsADgAPAA8AEAARAA8AEQASABMAFAAVABMAFQAWABcAGAAZABcAGQAaABoAGwAcABoA
HAAdAB4AHwAgAB4AIAAhAB4AIQAiACIAIwAkACIAJAAlACYAJwAoACYAKAApACYAKQAqACsALAAtACsALQAuAC8AMAAxAC8AMQAy
AC8AMgAzADQANQAtADQALQAsADYANwA4ADYAOAA5ADYAOQA6ADoAOwA8ADoAPAA9AD4APAA7ADsAPwBAAAAAAgAGAAQAAwAIAAQA
CABBAAkAAwALAAkACwAPAAkADwASAAkAEgATAAkAEwAWAAkAFgAXAAkAFwAaAAkAGgAdAEIAHgAiAEIAIgAlAEIAJQAmACoAKwAu
ACwANgA6ACwAOgA9ACwAPQBDAD4AOwBAAD4AQABEAD4ARAAAAEUABABBAEEACQAdACYAKgAuACYALgAvACYALwAzADQALABDADQA
QwA+ADQAPgAAAEYAAAAGAEUAQQAdAEIAJgAzAEIAMwBHAEIARwBIAEIASABJAEIASQA0AEIANAAAAAAARgBKAEsARgAGAAYARQAd
AEwAQgAAAEwAAABKAEwASgBNAEsABgAdAB0ATABNAB0ATQBLAE2YAABWAFoAewMZ/aMCu/3sAUb9owK1/DYDKPz6A6j8B/yfAI/9
5AC5/RoBIP6FAKb8DAD+/FMAif3q/gf8Fv9N/MD+h/xh/rP8dP6z/FD8h/1n/Yf9KP6D/mf9h/1Q/If9pvxZ/6b80f8s/JkAjvxU
AQ79kAFE/cYAxv0oAEn9W//d/Fv/jf7s/z7/zv4QAEX/wQCe/4wBEP/NAez+wgEm/sIBV/4jAov9WAJG/dYB6/xeAX/89QCH/hoB
i/3y/9L8cv88/nL/g/4o/u7+6v4YAMz9+wDqAPsAagH7ALr/+wA8APsAh/77AAv/mwKH/ogDzP2IAyUCRwK0ArQDtAK0A4oD2f+K
A9n/tAI8AbQCIQElAhgAJQKbAmoBmwI8AJsCC/+bAuoAmwK6/xQCJQJ6/i4Dev7YA5H92AOR/S4DPfwuAz382gEH/doBB/1qAgH/
agIB/9oB0//aAdP/LgMAAAEAAgAAAAIAAwAAAAMABAAAAAQABQAGAAcACAAJAAcABgAGAAoACwAMAA0ADgAMAA4ADwAMAA8AEAAM
ABAAEQARABIAEwAUABIAEQARABUAFgAXABgAGQAXABkAGgAXABoAGwAbABwAHQAbAB0AHgAfACAAIQAhACIAIwAhACMAJAAhACQA
JQAmACcAKAAmACgAKQAmACkAKgAmACoAKwAmACsABgAmAAYACAAmAAgALAAJAAYACwAJAAsALQAuAA0ADAAuAAwALwAMABEAEwAM
ABMAMAAUABEAFgAUABYAFwAXABsAHgAXAB4AHwAXAB8AIQAlACYALAAtAC4ALwAxAAwAMAAxADAAFAAxABQAFwAxABcAIQAhACUA
LAAhACwACQAhAAkALQAhAC0ALwAhAC8AMQAyADMANAAyADUANgAyADcAOAA5ADcAMgA5ADIAOgA5ADoAOwA8AD0APgA8AD4APwA/
AEAAQQBCAEMAMgBCADIANABCADQARAAzADIANgAzADYARQA1ADIAOAA1ADgARgBGADkAOwA8AD8AQQA8AEEAQgBHADMARQBIADUA
RgBIAEYAOwBJADwAQgBJAEIARABFAEgAOwA7AEkARAA7AEQARwA7AEcARQBKAEsATABKAEwATQBNAE4ATwBPAFAAUQBSAFMAVABS
AFQAVQBSAFUASgBSAEoATQBNAE8AUQBNAFEAUgCNnwAAWgBaAIj8J/xz/VL/c/20/3P9T/5z/bL+c/0n/HP9rv2F/v788f0C/R7+
l/w//if88v4x/DD/QPxk/1n8mv+b/Kz/Gf2I/GUAtP60/7T+sv60/q79rf4H/az/ZQC0/lL/tP5P/ksBE/0/AW39SgDaAFAA8Px2
AIX8jABt/MYASvxIATP8GAM3/FsDSvyOA238wQPD/N0DSf1qA2/9agMA/j8BAP4/AVT+VQNU/lUD5/4/Aef+PwE9/18DPf9fA87/
PwHO/z8BfgKvA34CrwNKAz8BSgM/AdkDSgDZA0oAUAFkAQH9kAH8/D8BCwJsAlABxwL9/F0DCwJsAtoA8QIb/V0DIAAFA239PwEg
AET8OwNE/GkClf5pAlr+oAGO/pMBl/2TAb79ngGG/WkC8/xpArT8WwLs/JMBI/yTASP8wQD2/8EA9v+TASb/kwF8/10CQf9pAtj/
aQLY/zsDiv47A4r+2QOU/dkDlP07AwAAAQACAAAAAwAEAAAABQAGAAcACAAJAAcACQAKAAcACgALAAcACwAMAAcADAANAAcADQAO
AAcADgAPABAAAAACABAAAgARAAEAAAAEAAEABAASAAMAAAAGAAMABgATABQABwAPABQADwAVABUAEAARABUAEQAWABYAAQASABcA
AwATABMAFAAVABUAFgASABUAEgAXABUAFwATABgAGQAaABgAGgAbABgAGwAcABgAHAAdABgAHQAeABgAHgAfAB8AIAAhAB8AIQAi
AB8AIgAjAB8AIwAkACUAJgAnACgAKQAqACgAKgArACwALQAuACwALgAvADAAMQAyADAAMgAzADMANAA1ADMANQA2ADcAGAAfACQA
JQAnADAAMwA2ADgANwAfADkAMAA2ADkANgA6ADsAOAAfADsAHwAkADwAOQA6ADwAOgA9AD4AOwAkAD8APAA9AD8APQAaAEAAPgAk
AEAAJAAnAEEAPwAaABkAQAAnAC8AQQAaABoAGQAnABoAJwAoABoAKAArABoAKwAsABoALAAvAEIAQwBEAEQARQBGAEcASABJAEcA
SQBKAEcASgBLAEcASwBMAEwATQBOAEwATgBPAE8AUABRAFEAUgBTAFMAVABVAFMAVQBWAFYAVwBYAFYAWABZAFkAQgBEAEcATABP
AFEAUwBWAFYAWQBEAEYARwBPAEYATwBRAFEAVgBEAFEARABGAMVgAABBAD8ACf8l/PL/H//y/4L/8v8Q/vL/b/7y/yX88v9g/VgC
/PxsAf38lgGS/LABJ/yIAi78zgI8/AcDVPwlA2n8RAOU/FMDzfwJ/zsAaAKC/2gCb/5oAmD9ZwIQ/VgDOwBoAh//aAIQ/vb+ogGB
/rsCCf6JAgn+2wMk/dsDJP0n/An+J/wJ/iQCV/4/Af3+jwH4/poBrQBBAXz+QQF8/o0A5wONAOcDQQGnAUEBpwGaAWsDmgFrA0IC
pwFCAqcBmAKjA5gCowNKA6cBSgOnAdsDrQDbA60ASgO+/koDvv6YAq0AmAKtAEIC9v5CAq0AmgEA/cMAIP0kAnD8OwJR/B0BGfwT
AND81P8AAAEAAgAAAAMABAAAAAUABgAHAAgACQAHAAkACgAHAAoACwAHAAsADAAHAAwADQAHAA0ADgAHAA4ADwAHAA8AEAARAAAA
AgARAAIAEgABAAAABAABAAQAEwADAAAABgADAAYAFAAVAAcAEAAVABAAFgAWABEAEgAWABIAFwAXAAEAEwAYAAMAFAAUABUAFgAW
ABcAEwAWABMAGAAWABgAFAAZABoAGwAbABwAHQAbAB0AHgAeAB8AIAAgACEAIgAgACIAIwAkACUAJgAkACYAJwAnACgAKQAqACsA
LAAqACwALQAuAC8AMAAuADAAMQAxADIAMwAxADMANAA0ADUANgA0ADYANwA4ADkAGQAbAB4AIAAbACAAIwAkACcAKQAkACkAKgAk
ACoALQAkAC0ALgAkAC4AMQAxADQANwAxADcAOAAZABsAIwAZACMAOgA6ACQAMQA6ADEAOAA6ADgAGQA7ADwAPQA7AD0APgA7AD4A
PwA7AD8AQAC+fAAAVABSAK0DjwKtA0ID6wFCA+sB2QP+ANkD/gBCA2X/QgNl/48C/gCPAv4AOwKZ/zsCmf+TAf4AkwH+ADcBKv83
ASr/ggDjA4IA4wM3AesBNwHrAZMBfwOTAX8DOwLrATsC6wGPApn/J/yCABX/ggB6/4IACv6CAG/+ggAn/IIAZv1wAvL8mgHx/MEB
jvzbASn8owIw/B4DU/w6A2j8VgOQ/GkD8fyZ/ywAfAJ6/3wCb/58Amb9fAIE/WoDLAB8AhX/fAIK/jD9OgLi/FkDPvwxA378OQKd
/FIBS/0gAUD8IAFA/DQAJ/00AGn8hP4d/BL+kvwM/fL8vP1L/ZD+S/0w/Cr+MPwq/vz+pv7z/UX/tP5s/tv/MP4kACr+IAAq/jQA
8/40APP+IAEq/iABKv5+Aa7+VgFL/zsDhP5lAyr+vgEq/tMDS/3TA0r9hwFL/X4BsfwN/wAAAQACAAIAAwAEAAIABAAFAAUABgAH
AAUABwAIAAkACgALAAkACwAMAA0ADgAPAA0ADwAQABAAEQASABMAFAAVABMAFQAWABcAAAACABcAAgAFABcABQAIABcACAAJABcA
CQAMABcADAANAA0AEAASAA0AEgATAA0AEwAWAA0AFgAXABgAGQAaABgAGwAcABgAHQAeAB8AIAAhAB8AIQAiAB8AIgAjAB8AIwAk
AB8AJAAlAB8AJQAmAB8AJgAnACgAGAAaACgAGgApABkAGAAcABkAHAAqABsAGAAeABsAHgArACwAHwAnACwAJwAtAC0AKAApAC0A
KQAuAC4AGQAqAC8AGwArACsALAAtAC0ALgAqAC0AKgAvAC0ALwArADAAMQAyADAAMgAzADAAMwA0ADUANgA3ADUANwA4ADkAOgA7
ADkAOwA8ADkAPAA9AD0APgA/AD0APwBAAEAAQQBCAEAAQgBDAEAAQwBEAEAARABFAEYARwBIAEYASABJAEoASwBMAEoATABNAEoA
TQBOAE4ATwBQAE4AUABRAFEAMAA0AFEANABSAFMAOQA9AFMAPQBAAFMAQABFAFMARQBGAFMARgBJAFMASQBKAFMASgBOAE4AUQBS
AE4AUgA1AE4ANQA4AE4AOABTAP2IAABqAGQASvxt/0r8pv6UAqb+zwCm/rH+pv4f/mv+fv05/ib88/1w/Jv9rPw+/Vz9ZP0J/pf9
Cf4h/Tf9Cv1d/Tz8qQC0/J4Aef36/kD9+v75/X7/QP7y/47+SwDy/X4ArP31ADH9OAH7/NABn/wmAnn8ggJX/E8DI/yNA4z82gPs
/OACIv0OAnn9vwLT/WsDPP7aAqb+sgOm/rIDbf97AG3/ewDc/6//3P8KAPb/JwAOADkALgBCAGsAQgBtAc7+twFiALcBYgBhAs7+
YQLO/rMCKwCzAisAVQPO/lUDzv7dA/j93QP4/VUDgP1VA6L9qwPn/NkDpPw3A0P8qgLG/GEC+PxhAi/9swL4/bMC+P1hAkb8YQJG
/LcB+P23AZz8bQGc/ND/Wf3Q/1n91gD4/dYA+P2f/87+n//O/tYAc/9sAPD+aQAr/9j/f//Y/3//bf/4/W0BeP/WABMBRf7O/m0B
ZgHv/QQCSP5QAwQAZANmAGQDzAOCAswDgAJ0AGECYwB3AWUAowEDAMABnf/kAZ3/rwKo/xYDyP8+A+j/vACHA7wAygCdAcoAnQGH
AwAAAQACAAMABAAFAAYABwAIAAYACAAJAAYACQAKAAYACgALAAwADQAOAAwADgAPAA8AEAARABIAEwAUABQAFQAWABQAFgAXABQA
FwAYABQAGAAZABQAGQAaABQAGgAbABQAGwAcABQAHAAdAB0AHgAfAB0AHwAgACAAIQAiACAAIgAjACMAJAAlACMAJQAmACYAJwAo
ACgAKQAqACgAKgArACgAKwAsACgALAAtAC4ALwAwAC4AMAAxADIAMwA0ADIANAA1ADUANgA3ADUANwA4ADkAOgA7ADkAOwA8ADkA
PAA9ADkAPQA+ADkAPgA/ADkAPwBAADkAQABBAEIAQwBEAEIARABFAEYARwBIAEYASABJAEYASQBKAEoASwBMAEoATABNAE4ATwBQ
AE4AUABRAFIAAAACAAUABgALAAUACwAMAAwADwARAAwAEQASABQAHQAgADIANQA4ADIAOAA5ADIAOQBBADIAQQBCADIAQgBFADIA
RQBTAFMARgBKAFMASgBNAFMATQBUAFQATgBRAAUADAASAAUAEgAUADEAMgBTAAMABQAUAC4AMQBTAFUAAwAUAFYALgBTAFYAUwBU
AFcAVQAUAFcAFAAgAFcAIAAjAC0AVgBUAC0AVABRAC0AUQBSAFgAVwAjACgALQBSAAIAWAAjAAIAIwAmACYAKABSACYAUgACAFkA
WgBbAFkAWwBcAFkAXABdAFkAXQBeAFkAXgBfAFkAXwBgAFkAYABhAFkAYQBiAFkAYgBjAFkAYwBkAFkAZABlAGYAZwBoAGYAaABp
AA56AABUAFIAXP62Alj/BAOu/sUDgv1iAyH8GQNo/FgCaP1/Amj9jAE6/IwBOvyjAEf9owBm/OH+Dvxs/k/89/2E/Hz9/Pw3/mj9
HP9o/Sj8XP4o/Fz+X//a/on+a/9R/1z+ZABc/qMAPf+jAD3/jAFc/owBuvxu/4j/Yf94AD4AeABcAYACPgAwAGH/IQDc/iv/NP2h
/uv89v6M/Db/JPyP/1H8IAC6/IoAN/3TAMT9AgFf/poBYf+aATX9qwG7/MYBg/zxAV38VAJD/C8DQ/xsA1P8nAN2/MADsPzaAwX9
8gPA/YED5v0cAyD+FgN9/QgDNP2NAmH/egNh/3oDOAK7AjgCiQOIA4cC3AM4AiMD2AFzAnQCOAKPADgCEwFzAsYAIgNUANgDhP9+
A+L/2AIqADgCiP84AoACXAGQ/4z9KAFh//ACJP3X//D9lQIr/Y0CXP0FAGH+AAABAAIAAAACAAMAAAADAAQAAAAEAAUAAAAFAAYA
AAAGAAcABwAIAAkABwAJAAoACwAMAA0ACwANAA4ACwAOAA8ACwAPABAAEAARABIAEAASABMAEwAUABUAEwAVABYAFwAYABkAFwAZ
ABoAGgAAAAcAGgAHAAoAGgAKABsAGgAbAAsAGgALABAAEAATABYAEAAWABcAEAAXABoAHAAdAB4AHwAdABwAHwAcACAAHwAgACEA
IgAjACQAIgAkACUAIgAlACYAIgAmACcAIgAnACgAIgAoACkAIgApACoAKwAsAC0AKwAtAC4AKwAuAC8AKwAvADAAMAAxADIAMAAy
ADMAMAAzADQAMAA0ADUAMAA1ADYANwA4ADkANwA5ADoAOwA8AD0AOwA9AD4APgA/AEAAPgBAAEEAPgBBAEIAPgBCAEMARABFAEYA
RABGAEcARABHAEgARABIAEkARABJAEoASgBLABwASgAcAB4ASgAeAEwATQAiACoATQAqAE4ANgA3ADoANgA6AE8ARABKAEwAUABN
AE4AMAA2AE8AMABPAFEAMABRAFIAMABSADsAMAA7AD4AQwBEAEwAUwBQAE4APgBDAEwAPgBMAB8AIQBTAE4AMAA+AB8AHwAhAE4A
HwBOACsAHwArADAAPn4AAF0AWQAE/ZH9QP3p/nf8DP9I/Nj9Cvwh/cL8yfxI/zv+/P4b/0v+5P6J/iL+rP5t/Wf/qv2i/339ggDt
/4IARQCCAAT/ggBe/4IAGf6CAHP+gwIZ/loAff2W/xL9tv6+/FL/IfxgAJD84ADW/E4BIf3BAH39QgJ9/b0BH/0aAyf89gOf/I8C
ff1wA339cAPhAKL/4QCDAkUAgwJe/4MCc/6DAu3/gwIE/7b8TgAd/EUALfxr/1z9gv9c/Sn8Nv4p/Db+k/+o/pv/w/4q/4L/fv87
/1UAy/47ARn+9ABc/mcAl/1aAED+PQEh/4cCVP7jApT9jQFT/eEBQf6PA2b93QMk/SgDz/xuAp/8nAIj/PIBkPx7ARL9zAD6AJ4C
hP+eAoT/CwL6AAsC+gDEAR3/xAEd/yYB1wMmAdcDxAH2AcQB9gELAnoDCwJ6A54C9gGeAvYB5QKtA+UCrQN8A/YBfAP2Ad8D+gDf
A/oAfANS/3wDUv/lAvoA5QIAAAEAAgAAAAIAAwAAAAMABAAAAAQABQAGAAcACAAGAAgACQAGAAkACgAGAAoACwAMAA0ADgAMAA8A
EAAMABEAEgATABEADAATAAwAFAAVABYAFwAVABcAGAAVABgAGQAVABkAGgAVABoAGwAcAB0AHgAcAB4AHwAcAB8AIAAgACEAIgAj
AAwADgAjAA4AJAANAAwAEAANABAAJQAPAAwAEgAPABIAJgAUABUAGwAiACMAJAAiACQAJwAnAA0AJQAoAA8AJgATABQAGwATABsA
HAATABwAIAATACAAIgAiACcAJQAiACUAKAAiACgAJgAiACYAEwApACoAKwApACsALAAsAC0ALgAsAC4ALwAwADEAMgAwADIAMwAw
ADMANAA0ADUANgA3ADgAOQA3ADkAOgA3ADoAOwA3ADsAPAA8AD0APgA8AD4APwA8AD8AQAA8AEAAQQA8AEEAQgA8AEIAQwA8AEMA
RABEACkALABEACwALwAvADAANAAvADQANgAvADYANwA3ADwARAA3AEQALwBFAEYARwBFAEcASABJAEoASwBJAEsATABMAE0ATgBP
AFAAUQBPAFEAUgBTAFQAVQBTAFUAVgBWAFcAWABWAFgAWQBZAFoAWwBZAFsAXABIAEkATABIAEwATgBIAE4ATwBIAE8AUgBIAFIA
UwBIAFMAVgBWAFkAXABWAFwARQBWAEUASAClYwAAVgBWAAD/FAMA/z8CBwI/AtgANwHjADkB2ACIAaQAPwLe/z8Cv/85Avz/NwG/
/jcBv/5hAG0AYQDg/sn/0P5QADL+KAAy/mcB1P5nAdT+TgIy/k4CMv7bA0D92wNA/U4CS/xOAkv8ZwFA/WcBQP3r/yH8qv9V/LT+
QP31/iH9Hf1X/B/9hPyj/J/8Kfwh/S38if08/Nr9XPwQ/o78Jv7D/DD+Cf3Q/mf/0P71/s7/9f4y/8P9gABY/tAA9f6HAf79CgB7
/SAAof3O/xn9jP7v/ML+kfzp/iP8yP9H/IgAdfwsAbD8tQH7/IQCj/wmAyf8xgPk/CgDQ/1jAqH9ugI7/vgC9f7dA/X+3QPJ/zcB
yf9+AWEA3wNhAN8DNwGcAjcB/AI/AqsDPwKrAxQD1AEUA9QB3QPWAN0D1gAUAy4Ayf89/Sz9Mv47//4B9f69AGb9TwA7/bkBNwHN
AW7+AAABAAIAAwAEAAUAAwAFAAYAAwAGAAcAAwAHAAgAAwAIAAkACQAKAAsACQALAAwADQAOAA8AEAARABIAEAASABMAEwAUABUA
EwAVABYAFgAXABgAFgAYABkAGgAbABwAGgAcAB0AHgAfACAAHgAgACEAHgAhACIAHgAiACMAHgAjACQAHgAkACUAHgAlACYAHgAm
ACcAKAApACoAKgArACwAKgAsAC0ALgAsACsAKwAvADAAMQAyADMAMQAzADQAMQA0ADUAMQA1ADYAMQA2ADcAMQA3ADgAOQA6ADsA
OQA7ADwAOQA8AD0APQA+AD8APwBAAEEAPwBBAEIAQwBEAEUAQwBFAEYAQwBGAEcARwBIAEkARwBJAEoASgBLAEwASgBMAE0ATQAA
AAIAAwAJAAwAAwAMAE4AEAATABYAEAAWABkAEAAZABoAEAAaAB0AEAAdAE8ATwAeACcATwAnAFAAKAAqAC0AKAAtAFEALgArADAA
LgAwAFIAUwAxADgAOAA5AD0AOAA9AD8ARwBKAE0ARwBNAAIARwACAFQAVAADAE4ADwAQAE8ADwBPAFAADwBQACgAUgBTADgAUgA4
AD8AQwBHAFQAQwBUAE4ADQAPACgADQAoAFEALgBSAD8AQgBDAE4ATgANAFEAVQAuAD8APwBCAE4APwBOAFEAPwBRAFUALYoAAFgA
UgCB/FQAgfyX/wz/l/8M/1QAcf9tAHH/jP8zAoz/CwHe/qAAjP/B/0X/LgCD/rIA2P17/DL/e/xg/FH9ef1R/Wv+MP5r/jD+ef1R
/WD8Uf2y/Aj/svwI/yH9Uf+2/Iz/RPyNAKf8cgEs/UgCpvxAA0T8igO2/OMDHf38Amn9MQLU/ZgCUv7xAuL+OwOF/3QDOwDQAngA
pAJtAMX/bQAjAMAAgQBQAbMA7QHBAFYCxQDfAq4B3wKzAYQBzgEgAfAB9gBAAtQABwPOAGAD3QCNA/wAvQNRAd8DHAJgA0kCFAN2
Ag0D7gEBA7IB7AKkAaMCqgGcArwD2P+8A9j/nAIM/xEBDP90AYH8dAGB/LUADP+1AAz/BAG7/20AbQFv/gj/Mv+cAtYBav++AAj/
I/3C/wgCpv++AXj/dgENAHz92wH0/h38nAId/NQBVv/UAVb/nAKK/LUDivz4Agj/+AII/7UDAAABAAIAAAACAAMABAAFAAYABwAI
AAkABwAJAAoABwAKAAsADAANAA4ADAAOAA8ADAAPABAAEQAOAA0ADQASABMAEwAUABUAFgAXABgAFgAYABkAGQAaABsAGQAbABwA
GQAcAB0AGQAdAB4AGQAeAB8AGQAfACAAGQAgACEAGQAhACIAGQAiACMAGQAjACQAGQAkACUAJgAnACgAJgAoACkAJgApACoAJgAq
ACsALAAtAC4ALAAuAC8ALAAvADAALAAwADEAMQAyADMAMQAzADQAMQA0ADUAMQA1ADYAMQA2ADcAMQA3ADgAMQA4ADkAMQA5ADoA
MQA6ADsAPAA9AD4APwBAAEEAPwBBAEIAQgBDAEQARQAEAAYARgAHAAsARwAMABAARwAQABEAEQANABMAEQATABUAFQAWABkALAAx
ADsALAA7AEgALABIADwAPwBCAEQAPwBEAEkASgBHABEASgARABUASgAVABkAKwAsADwAKwA8AD4AKwA+AEsAKwBLAEwAKwBMAE0A
TQA/AEkATQBJAEUATgBKABkAJgArAE0AJgBNAEUAJgBFAAYACwBOABkAJQAmAAYARgALABkAGQAlAAYAGQAGAE8AGQBPAEYAUABR
AFIAUABSAFMAVABVAFYAVABWAFcAdn0AAFsAVwAT/Yj9UP3g/oD8Bv9O/NL9Efwb/dD8vvx//5n9+/4X/0r+3v6R/hP+xP5W/b38
PwAk/DsAOfxe/2z9c/9s/SP8SP4j/Ej+gv+x/oj/yv4f/33/b/82/0YAxP4sAR7+6QBo/lAAnP1HAGn+XwEp/4ACW/7dAp79iQFZ
/d0BRP6FA2r91wMm/SAD0PxlAqD8kQIm/OUBrPxZASD9yAA6AaL/DgKi/w4CvwCUAKL/q/+A/bL/Cv3K/7L83f+Q/BMAXfxgAD78
BgEw/KECMPwKAzj8WwNU/HsDavytA6r80AMF/e8Dyf1/A+79GQMl/v4CVv3qAiz9zgIV/Y4CCv3sAAz9vALH/rwChP6mA4T+pgOa
AWACmgH1AsoCWgIxAy4CIgM0ASIDZAGcA3AA3QMkABwDxf9kAlb/vQHd/jMBaACaAc0ASgK8AUoCaAGaAav/lQCUAL8AOgG/AK0A
H/2ZAEP9lADH/rwCvwC8AqL/AAABAAIAAAACAAMAAAADAAQAAAAEAAUABgAHAAgABgAIAAkABgAJAAoACwAMAA0ACwANAA4ADgAP
ABAADgAQABEAEgATABQAEgAUABUAEgAVABYAFgAXABgAGQAaABsAGQAbABwAGQAcAB0AGQAdAB4AHgAfACAAHgAgACEAHgAhACIA
HgAiACMAHgAjACQAHgAkACUAHgAlACYAJgALAA4AJgAOABEAEQASABYAEQAWABgAEQAYABkAGQAeACYAGQAmABEAJwAoACkAKgAr
ACwAKgAsAC0AKgAtAC4AKgAuAC8AKgAvADAAMAAxADIAMAAyADMAMAAzADQAMAA0ADUAMAA1ADYAMAA2ADcANwA4ADkANwA5ADoA
NwA6ADsANwA7ADwANwA8AD0ANwA9AD4ANwA+AD8AQABBAEIAQABCAEMARABFAEYARABGAEcARABHAEgASABJAEoASABKAEsASABL
AEwASABMAE0ASABNAE4ASABOAE8ASABPAFAASABQAFEAUgBPAE4AUgBOAFMAUwArACoAUwAqAFQAVQAnACkAMAA3AD8AMAA/AFYA
MABWAFcAMABXAFgARABIAFEARABRAFIARABSAFMARABTAFQARABUAFUARABVACkARAApAFkAKgAwAFgAKgBYAEAAQwBEAFkAQwBZ
AFoAWgAqAEAAWgBAAEMAVnkAAC0ALQDc/0T9zABoAcwAjgLMAFv/zACMAMwARP3MAIH+VgJE/fX+RP31/mP87gNj/O4DRP1VA0T9
3P9vA1YCjgJWAowAVgKB/lUDbwNWAmgBVgJb/2b+VgJm/toDcf3aA3H9VgJg/FYCYPxzATr+cwGx/JP/Evwl/1H8tP6G/DX+/PyN
/nH99P5x/Sb8Zv4m/Gb+Xf8b/3j+tv9I/5f+VQAR/yYBcf8EAuf+YAK9/lYCRv0fAMz9wQAAAAEAAgAAAAMABAAAAAUABgAHAAgA
CQAHAAkACgAKAAsADAANAAAAAgANAAIADgABAAAABAABAAQADwADAAAABgADAAYAEAAQAAcACgAQAAoADAAQAAwAEQARAA0ADgAR
AA4AEgASAAEADwATAAMAEAATABAAEQARABIADwARAA8AEwAUABUAFgAUABYAFwAXABgAGQAXABkAGgAbABwAHQAbAB0AHgAbAB4A
HwAbAB8AIAAgACEAIgAgACIAIwAjACQAJQAjACUAJgAmACcAKAAmACgAKQAmACkAKgAmACoAFAAUABcAGgArABsAIAArACAAIwAr
ACMAJgAmABQAGgAmABoALAAmACwAKwDPfQAAcABgAFMBCf1OAcD+ZwDA/msA2/yEAHn8vgA//CMBKPzyASb8MgIs/GYCQPyPAmT8
rgKe/NICXf0HA9/8JgNw/PgD2PzVA0r9nAPG/QEDvP5CAl3+zAJu/VACm/0JAsb9AgJB/e0BAf1hAfz8Xv+9/e/+Df88/tP+if7k
/a7+Rv1J/3z99/7S/L//fPz1/+j8IQBm/VYAcP6M/5L+Af2Q/T796P5z/An/RPzX/Qj8IP2+/Mj8+wFZ/1UBxv8PAej/dABh/zoB
4f6RAZb+0gFM/ngC4/6y/EQAHfw8AD78Yf9e/X//Xv0o/Db+KPw2/pj/nf6i/8P+Hv+A/3T/Mv9LALr+MgEK/ugAT/5iAJT9VQBf
/mYBHf9/AlL+3gKU/YwBU/3gAT/+igNm/doDI/0lA838agKd/JkCIfzxAaT8YAES/cYATgC4AG3/rwCX/83/mgIHAN0CcP+rA93/
MQPAAIkCqwHKAU0BJALLADMBwADQASwC1ABmAngAIgIFARUDMAF+A0EAuAMLADgDw/++Amz/UgIK//cB0P9gARUApgHWAk8DjQK6
A78BZgN3AlwC4gLgAUoDewGrA+sB+AMwAlIDwgIAAAEAAgAAAAIAAwAAAAMABAAAAAQABQAAAAUABgAAAAYABwAAAAcACAAIAAkA
CgAIAAoACwAIAAsADAANAA4ADwANAA8AEAANABAAEQANABEAEgASABMAFAAVABYAFwAVABcAGAAZAAAACAAMAA0AEgAMABIAFAAM
ABQAFQAMABUAGAAYABkACAAYAAgADAAaABsAHAAaABwAHQAaAB0AHgAaAB4AHwAfACAAIQAfACEAIgAfACIAIwAfACMAJAAkACUA
GgAkABoAHwAmACcAKAAmACgAKQAmACkAKgAmACoAKwAsAC0ALgAsAC4ALwAsAC8AMAAsADAAMQAsADEAMgAsADIAMwA0ADUANgA0
ADYANwA3ADgAOQA3ADkAOgA7ADwAPQA7AD0APgA7AD4APwA/AEAAQQBCAEMARABCAEQARQBCAEUARgBCAEYARwBHAEgASQBHAEkA
SgBHAEoASwBHAEsATABHAEwATQBHAE0ATgBHAE4ATwBPADQANwBPADcAOgA6ADsAPwA6AD8AQQA6AEEAQgBCAEcATwBCAE8AOgBQ
AFEAUgBQAFIAUwBTAFQAVQBTAFUAVgBTAFYAVwBXAFgAWQBaAFsAXABaAFwAUABaAFAAUwBTAFcAWQBTAFkAWgBdAF4AXwBdAF8A
YABdAGAAYQBdAGEAYgBdAGIAYwBdAGMAZABdAGQAZQBdAGUAZgBnAGgAaQBnAGkAagBnAGoAawBnAGsAbABnAGwAbQBtAG4AbwBt
AG8AZwAgkAAAPgA4AC7+ngBE/J4ARPy0/zj9tP84/ff9Fvw2/ZL8MPy+/Sz9B/7j/Fb+qvyu/n78Rv9U/Lr/RvzRAD38mgNJ/LwD
zvzqA0n95gEz/cj/Of03/1D95P5s/Zv+k/0u/gT+X/7F/Rv/sP0RAHf+EQBO/zsCd/5CA7D9QgMXABv/FwA7Ak7/Cv9dARX/XQGb
/w0CpABdAXP+XQFz/ogAwgOIAMIDXQGeAV0BngENAmoDDQJqA+ECngHhAp4B0AOkANADpADhAg8A4QJSAIUDZ/+8AzL/MAPs/qwC
mv40Ajz+0AGkAA0C5v3oAgL9ngNH/AcDCP1iApv9uQFi/mECAAABAAIAAAACAAMAAAADAAQABAAFAAYABAAGAAcABAAHAAgABAAI
AAkABAAJAAoABAAKAAsABAALAAwABAAMAA0ADQAOAA8ADQAPABAADQAQABEADQARABIADQASABMADQATABQADQAUABUAFgAAAAQA
BAANABUABAAVABcABAAXABYAGAAZABoAGwAZABgAGwAYABwAGwAcAB0AHgAYABoAHgAaAB8AHwAbAB0AHwAdAB4AIAAhACIAIwAk
ACUAIwAlACYAJgAnACgAKQAqACsAKQArACwALAAtAC4ALAAuAC8AMAAxADIAMAAyADMAMAAzADQAMAA0ADUAMAA1ADYAMAA2ACAA
MAAgACIAMAAiADcAIwAmACgAIwAoACkAIwApACwALwAwADcANwAjACwANwAsAC8AOAA5ADoAOAA6ADsAOAA7ADwAOAA8AD0Az1AA
AGAAYgDs/fcBjf6TA6T92ANU/fIC8fwYAn/8UgEE/KsAfPya//z8RAD8/Cj87P0o/JoA6gB7AeoAewGKAaUC6gCH/+oApP5AAOj/
QAAV/93/N/6S/8D+7P5i/zD/BwCD/0f/yv5E/mj+tf7K/an/Pv6YANH+xP/8/CL+Iv1q/sz8pP5w/Lb/9PzW/5786v8q/H8AJvzm
ADP8PAFe/IIBo/y2ARX9wwFb/cIB+f2yAU7+cQH6/j8BTv//AJ7/sgDq/1MBQACFAXL/wwGy/jsCtP2fAiX92QLm/FoDevykA+P8
/AM9/ZwDgf1IA9T9/gI0/rwCoP7gA4H/NgMWAGoCWf/oATQCcQL+At4BaQOyAVwDbgBcA58ArgOx/9oDa/9hAw3/4wKY/mgCDf73
AZT/NALy/6UCMAGlAtwANAJa/sgBpP6IAYf/igGaAIoBOgBR/9H+Yv3oALn9WgD0/CUCQAClAooBhP+4/ZkABP2XAzQCLQAc/tEA
Qv2XA0AAvgCH/icBQAAAAAEAAgAAAAIAAwAAAAMABAAAAAQABQAAAAUABgAAAAYABwAAAAcACAAAAAgACQAAAAkACgALAAwADQAO
AA8AEAAOABAAEQAOABEAEgAOABIAEwATABQAFQATABUAFgAXABgAGQAXABkAGgAXABoAGwAcAB0AHgAcAB4AHwAcAB8AIAAcACAA
IQAhACIAIwAhACMAJAAhACQAJQAhACUAJgAhACYAJwAhACcAKAAoACkAKgAoACoAKwAoACsALAAoACwALQAoAC0ALgAvADAAMQAv
ADEAMgAvADIAMwAvADMANAAvADQANQAvADUANgA2ADcAOAA2ADgAOQA2ADkAOgA2ADoAOwA7ADwAPQA7AD0APgA/AEAAQQA/AEEA
QgA/AEIAQwBDAEQARQBDAEUARgBDAEYARwBDAEcASABDAEgASQBDAEkASgBDAEoASwBDAEsATABNAEoASQBNAEkATgBNAE4ATwBP
ABAADwBPAA8AUABRAAsADQBSABcAGwBTAB0AHABTABwAVABVABwAIQAvADYAOwAvADsAPgAvAD4AVgA/AEMATAA/AEwATQA/AE0A
TwA/AE8AUAA/AFAAUQA/AFEADQA/AA0AVwBYAFMAVABZAFUAIQBZACEAKABaAD8AVwBaAFcADgBbAFgAVABcAFkAKABdAFoADgBe
AFsAVABUAFwAKABUACgALgBWAF0ADgBeAFQALgAvAFYADgAbAF4ALgBfAC8ADgBfAA4AEwBfABMAFgBSABsALgAuAF8AFgAuABYA
UgCXWAAAQABCAHv/IfxkADz+ZACb/mQAJf1kAIj9ggIl/WQAIfxkAGD8ggJg/IICI/x1AyP8dQNg/3v/YP+CApv+ggKI/YICPP47
/bD+Pfxc/pX8XP0l/2b+9P5O/yb+Av8m/vIA6P7yAOj+4QEm/uEBJv65Azv9uQM7/eEBa/zhAWv88gA7/fIA9QCJAdwBiQHcAfIB
Hv+2/wEAbwABANwA9QDcAPUAbwDcAW8A3AHcANYCbwDDA7b/wwOqAtECqgJ1A54DcQLfAzMCSwPmAbsCHQKqAq0AqgLoAMACqABJ
A00A1wN0/40D7v+qAh7/qgIBAIkBAQDyAfUA8gHWAtwA1gLyAdYCiQEAAAEAAgAAAAMABAAFAAMAAAAAAAYABwAIAAkACgAIAAoA
CwAMAAAAAgAMAAIADQABAAAABAABAAQADgAFAAAABwAFAAcACAAFAAgACwALAAwADQALAA0ADwAPAAEADgAOAAUACwAOAAsADwAQ
ABEAEgAQABIAEwATABQAFQAWABcAGAAWABgAGQAZABoAGwAZABsAHAAcAB0AHgAcAB4AHwAQABMAFQAQABUAFgAQABYAGQAZABwA
HwAZAB8AEAAgACEAIgAjACQAJQAmACcAKAAmACgAKQAqACQAIwAqACMAKwAqACsALAAtAC4ALwAtAC8AMAAtADAAMQAtADEAMgAz
ADQANQAzADUANgAzADYANwAzADcAOAA4ADkAIwA4ACMAOgA4ADoAOwA4ADsAPAA8ACAAIgA6ACMAJQA6ACUAJgA6ACYAKQA6ACkA
PQA9ACoALAAzADgAPAAzADwAIgAzACIAPgA/ADoAPQA/AD0ALAAyADMAPgA+AD8ALAA+ACwALQA+AC0AMgBHUgAAMgAuAKr93Pwo
/qP9UP72/Vn9O/4m/db95fx0/Zr8Gv1K/M78uPyI/Bz9OfwoAGD9i/85/q/+3/00/xv9kP9f/HcAzPydA8X8tgNM/bYDxwO8AscD
uwJe/bACRv2PAjz9RwE//XsBvvyfAT38JgI+/NoCTfxXA3b8hwOg/MIB8wLNAPMCzQBO/sIBTv7Q/Ez+vf0WAr39wQK9/aEAvf1P
Ab39Lf+9/dv/M/8t/y0ATP4tAKED0PyhAzP/wQIz/08BM//b/zP/FgIz/6EAAAABAAIAAAACAAMAAAADAAQAAAAEAAUAAAAFAAYA
AAAGAAcAAAAHAAgAAAAIAAkACgALAAwACgAMAA0ACgANAA4ACgAOAA8AEAARABIAEAASABMAEAATABQAEAAUABUAEAAVABYAEAAW
ABcAEAAXABgAEAAYABkAEAAZABoAEAAaABsAEAAbABwAEAAcAB0AHgAfACAAHgAgACEAIgAjACQAIgAlACYAIgAnACgAKQAnACIA
KQAiACoAKQAqACsALAAiACQALAAkAC0AIwAiACYAIwAmAC4AJQAiACgAJQAoAC8ALwApACsAKwAsAC0AKwAtADAAMAAjAC4AMQAl
AC8AMQAvACsAKwAwAC4AKwAuADEAcHUAADwAPgB4/4oCbgCKAm4A/gIN/akA/v1kAf792gF4/9oBeP9kAW4AZAFuANoB7AFkASb+
qQAm/hwAJ/8cACf/qQDNABwAyvwcAMr8RP8m/kT/Jv6k/if/pP4n/0T/zQCk/kb8pP5G/Mz9eP7M/Xb9W/1M/AL96/xK/Jn9evxK
/rj88P4B/X//UP3T/sz9/QDM/X8ASv2dAd785gJI/LoD9vzAAl79kAHM/bYDzP22A6T+zQGk/s0BRP86A0T/OgMcAM0BHADNAakA
7QKpAO0CuAMN/bgD/v2KAv79/gJ4//4C7AHaAc0AqQDNAET/7AH+AuwBigIAAAEAAgADAAQABQAGAAcACAAGAAgACQAKAAQAAwAK
AAMACwALAAwADQALAA0ADgAPABAAEQAPABEAEgASABMAFAASABQAFQAWABcAGAAWABgAGQAWABkAGgAaABsAHAAaABwAHQAaAB0A
HgAaAB4AHwAaAB8AIAAaACAAIQAiACMAJAAiACQAJQAiACUAJgAiACYAJwAiACcAKAAoACkAKgAoACoAKwAoACsALAAsAC0ALgAs
AC4ALwAwADEAMgAzAAMANAAzADQANQAzADUANgA2AAAAAgA0AAMABQA0AAUABgA0AAYACQA0AAkANwAKAAsADgAKAA4AOAAKADgA
DwAPABIAFQAPABUAOQAWABoAIQAWACEAIgAWACIAKAAWACgALAAWACwALwAWAC8AMAAWADAAMgAyADMANgAyADYAAgAyAAIAOgAy
ADoAOwA7ADQANwAKAA8AOQAKADkAFgAKABYAMgAyADsANwAyADcACgB6kAAAUgBUAN7+Qv7H/zQAx/95AMf/dv/H/8D/x/+8/sf/
Bf8VArz+x/9C/i3/6/11/qb9/v5C/RD+oQAy/KEAMvy4/x/9uP8f/d39Ifwg/Zb8Lvys/S/97f3m/GD+lfy5/m/8VP9N/P4APvyU
A0r8swPF/N8DNf0KAR39zP8i/Vj/L/0VAJT9uQAP/iIAQv6VAUL+LAEB/gECmP2qAjX9lgOY/TMCQv4JA0L+CQPzAN7+8wAVAnkA
FQLA/xUCBf8Q/vb9FQI0ABUCdv88/rn9cv6H/bL+X/1vAJQCXwGUAl8B6wIoApQCpv+UAsH+EgJvABICbwDRASj+0QEo/jQBuQM0
AbkD0QFfAdEBXwFtA18B0gNvANIDbwBtA8H+bQOm/+sCbwDrAl8BEgIoAusCHAMSAhwDbQPS/dsC+fydAzr8DgPv/GACd/2wAUf+
TwIAAAEAAgAAAAMABAAAAAUABgAHAAUAAAAHAAAACAAJAAoACwAMAA0ADgAMAA4ADwAMAA8AEAAQABEAEgAQABIAEwAQABMAFAAQ
ABQAFQAQABUAFgAQABYAFwAQABcAGAAYABkAGgAYABoAGwAYABsAHAAYABwAHQAYAB0AHgAeAB8AIAAeACAAIQAiACMAJAAiACQA
JQAiACUAJgAiACYAJwAnACgAKQAqAAAAAgAqAAIAKwABAAAABAABAAQALAADAAAABgADAAYALQAIAAkACwAuAAwAEAApACoAKwAp
ACsALwAvAAEALAAwAAMALQAxAC4AEAAnACkALwAnAC8ALAAnACwAMAAnADAALQAnAC0ABwAyADEAEAAiACcABwAzADIAEAAzABAA
GAAhACIABwAhAAcACAAhAAgACwALADMAGAALABgAHgALAB4AIQA0ADUANgA3ADgAOQA3ADkAOgA3ADoAOwA7ADwAPQA7AD0APgA+
AD8AQABBAEIAQwBBAEMARABFADkAOABFADgARgBFAEYARwBHADQANgA7AD4AQAA7AEAASABEAEUARwBEAEcANgBEADYASQA3ADsA
SAA3AEgASgA3AEoASwBBAEQASQBJADcASwBJAEsAQQBMAE0ATgBMAE4ATwBMAE8AUABMAFAAUQDfVwAATQBJAFUDFQCfAyIBvgJK
AYwCgABLAsP/JQLUAb0D1AG9A7kCYAO5AroDDQNTA3UD0wLZA0UCXwP5ArkCHwK5Ah8C2QMtAdkDMgG5ApL+uQKS/tQBOgHUAVkB
/f+SAV7+OgHo/ScBkP5Q/vP9i/4I/QwBsv2MADr9///T/GAAhvy0ADT8UAG0/NwBSf0lAq78TwJ0/H4CSvyyAjD86wIn/DIDLvxs
A0b8mQNy/LwDtvzrA5D9lAPK/UEDG/4qAz39GgMZ/QADFf2GAj/+EANa/+cCJ/3EAmL9zv7F/of/hv+H/4gAJwCG/+oAxf7qAEoB
zv5KAScAiADl/ID+Ffwf/nT8I/2r/mL+Yf5B/9D99f7Q/fYAcP72AHD+5QHQ/eUB0P2+A+X8vgPl/OUBKPzlASj89gDl/PYAAAAB
AAIAAAACAAMAAAADAAQABQAGAAcABQAHAAgABQAIAAkACQAKAAsACQALAAwACQAMAA0ADgAPABAADgAQABEAEQASABMAEQATABQA
EQAUABUAEQAVABYAFwAYABkAFwAZABoAFwAaABsAHAAdAB4AHAAeAB8AHAAfACAAHAAgACEAIQAiACMAIQAjACQAIQAkACUAIQAl
ACYAIQAmACcAIQAnACgAIQAoACkAIQApACoAKgArACwAKgAsAC0AKgAtAC4AKgAuAC8AKgAvADAAMQAyAAAAMQAAAAQABQAJAA0A
BQANAA4ABQAOABEABQARABYAGwAcACEAGwAhACoAGwAqADAAGwAwADMAGwAzADQAGwA0ADEABAAFABYAFwAbADEAMQAEABYAMQAW
ABcANQA2ADcAOAA2ADUAOAA1ADkAOAA5ADoAOwA1ADcAOwA3ADwAPAA4ADoAPAA6ADsAPQA+AD8APQA/AEAAQABBAEIAQwBEAEUA
QwBFAEYARgBHAEgARgBIAEkASQBKAEsASQBLAEwAPQBAAEIAPQBCAEMAPQBDAEYARgBJAEwARgBMAD0Ah1sAACYAIgBy/6D/bvyg
/278sf5y/7H+OP8e/d/9JP0o/pH8TP4m/B7/K/ym/zv8EABc/EgAg/xrALv8fAAH/X8Asf6TA7H+kwOg/38AoP9/AJAAMAKQADAC
eQHC/XkBwv2QAHL/kABq/yz9cv9M/XD8DANw/PUAZ/31AGf9JQKKAiUCigL1AI4D9QCOAwwDfwAMA38A2gNy/9oDcv8MAwAAAQAC
AAAAAgADAAQABQAGAAQABgAHAAQABwAIAAQACAAJAAQACQAKAAQACgALAAQACwAMAAQADAANAA4ADwAQAA4AEAARABIAEwAUABIA
FAAVABUAFgAXABgABAANABgADQAOABgADgARABgAEQASABIAFQAXABIAFwAAABIAAAADABIAAwAZABIAGQAYABoAGwAcABoAHAAd
ABoAHQAeAB4AHwAgAB4AIAAhAB4AIQAiACIAIwAkACIAJAAlACUAGgAeACUAHgAiACBmAAA3ADcAugACAKMBAgCnAcwBYgICANX+
AgDV/h//lAAf/1EAff7h/+j9O/9l/VX+9fyq/pv88v46/NP/qPx+ACn9+gC7/U8BXP6kAaz9DQIT/YwCkvwjAyv8bgOW/MUD9fwn
A1T9pALU/ToCb/7qAR//sAMf/7ADAgBLAwIApwGtAqcB1QPAANUDwACtAj7/rQI+/wIAHAACABwAzAHAAMwBYgLMAUsDrQI7/Ar9
IP0NASD9fgIg/ab+IP0wAMT9pv4g/Qr9IP3F/Tv8YQPE/X4CxP0wAKf+xf2n/mEDxP0NAQAAAQACAAMABAAFAAMABQAGAAMABgAH
AAMABwAIAAkACgALAAkACwAMAAkADAANAAkADQAOAAkADgAPAAkADwAQABAAEQASABAAEgATABAAEwAUABAAFAAVABAAFQAWABAA
FgAXABAAFwAYABAAGAAZABAAGQAaABoAGwAcABoAHAAdAB4AHwAgAB4AIAAhACIAIwAkACIAJAAlACIAJQAmACYAAAACAAgACQAQ
AAgAEAAaAAgAGgAdACEAIgAmACEAJgACACEAAgAnAAMACAAdAAMAHQAoAB4AIQAnACcAAwAoACcAKAAeACkAKgArACkALAAtAC4A
LAApACkALwAwADEAKQArADEAKwAyACoAKQAtACoALQAzAC4AKQAwAC4AMAA0AC4ANAA1ADUAMQAyADUAMgA2ADYAKgAzADMALgA1
ADMANQA2APZeAABCAD4AWv0m/xv9zP9V/Ib/s/yb/iP94P2o/ET9EvzN/Hf8f/zP/CH8W/2X/NT9Lv1I/uX8yP6u/FL/h/zn/2/8
2gBf/I0DXvy0A9/87gNT/TkBTf0bAFz9l/9x/Rz/kv2r/sH9Q/4C/n7+of6u/lT/1P4aAO/+9gBa/hkBp/0TAbD+RAMC/ngD2v1u
Ayn8bgMp/JECYP2RAi38NAAU/fP/OP03AJL9w/7r/TcAxv1y/wcCuQKkAxQD+gLfAyYCqQMqAXoDCv81AzT/zwJO/2UCDQGTAg0B
6f5jAOn+YwC7AXj/uwF4/+n+5P7p/uT+BP7AAwT+wAPp/gcC6f4HAnYAkgN2AJIDUgEHAlIBAAABAAIAAAACAAMAAAADAAQABQAG
AAcABQAHAAgABQAIAAkABQAJAAoACgALAAwACgAMAA0ACgANAA4ACgAOAA8ACgAPABAACgAQABEACgARABIACgASABMACgATABQA
CgAUABUACgAVABYACgAWABcACgAXABgACgAYABkACgAZABoACgAaABsACgAbABwACgAcAB0AHgAfACAAHgAgACEAIQAiACMAIQAj
ACQAIQAkACUAIQAlACYAIQAmACcAKAAAAAQABAAFAAoAHgAhACcAHgAnACkAKAAEAAoAKAAKAB0AHQAeACkAHQApACoAHQAqACgA
KwAsAC0AKwAtAC4AKwAuAC8AKwAvADAAKwAwADEAKwAxADIAKwAyADMAKwAzADQANQA2ADcANQA3ADgAOAA5ADoAOAA6ADsAOwA8
AD0APgA/AEAAPgBAAEEAQQArADQANQA4ADsAPgBBADQANAA1ADsANAA7AD0ANAA9AD4Av2wAADUAKwC3/HH9Xvzp/Db9Q/zv/Yn9
m/7b/uD9f/8K/yj8/v9w/f7/A/8/AnD9/v8o/P7/h/w/Aof8PwIz/D4DM/w+A+z/Cv/s/z8CA/+8/RwBmPyfART84gDw/HcAof0B
ADD+0wBCAOkBmADrAsMAowO0/9IDfv/mAi7/DwLE/lMBQf68AB3/DAB9/34A+/9MAbACugJMAtgDXwGXA7EBkgIaAp0BlgLEACYD
EgCBA4UA7APoAJIDRQE/A7UB8wIyAjr+TAMb/dYDkvwbA2r9rAIZ/jACrP7+AgAAAQACAAAAAgADAAAAAwAEAAAABAAFAAYABwAI
AAkABwAGAAYACgALAAwADQAOAAwADgAPABAABgAIABAACAARAAkABgALAAkACwAMAAkADAAPAA8AEAARAA8AEQAJABIAEwAUABIA
FAAVABIAFQAWABIAFgAXABgAGQAaABgAGgAbABgAGwAcABgAHAAdABgAHQAeABgAHgAfABgAHwAgABgAIAAhABgAIQAiACMAJAAl
ACMAJQAmACMAJgAnACMAJwAoACMAKAApACMAKQAqACoAKwAsACoALAAtACoALQAuACoALgAjAC8AMAAxAC8AMQAyAC8AMgAzAC8A
MwA0ABFiAABSAE4AyQII/2gD/P+LAlwALwLH/8EBPf+EAaIAqwOiAKsDjwFrAY8BWQGuAlYB1QNQANUDaQCPAdD+qgIsAAEDgP/X
A/v9cgM6/CYDZPy+AoH8UgLR/X4C0f2PAUT8jwFE/KIA0f2iANH9hP8d/D//WvxB/tH9iv52/Sz9ivww/b/8sfzi/DL8f/01/P79
RPxK/ln8hv54/K7+pvzK/v380P6//ioACP8ZAOv/0P6w/4AAogCuAHf/6wBr/gYAw/0R/z79cP/b/Lv/dfyEAOv8QQF1/aYBxPzf
AYL8HgJS/GMCNPytAin8AwMy/EkDT/yBA4b8rAPb/MwDVf3jA/f9dwM0/hQDiP74Anv94gI9/cYCKf0LAiz+0P6PAdH9Wv3H/Tf9
lQI7/WUCbv03Ar/90P6iAC0D5QJhAqsDpAErA1ACeQLOAswBmgNZAgAAAQACAAAAAgADAAAAAwAEAAUABgAHAAUABwAIAAkACgAL
AAkACwAMAA0ADgAPAA0ADwAQAA0AEAARAA0AEQASAA0AEgATAA0AEwAUAA0AFAAVABUAFgAXABUAFwAYABkAGgAbABkAGwAcAB0A
HgAfAB0AHwAgAB0AIAAhAB0AIQAiAB0AIgAjAB0AIwAkAB0AJAAlAB0AJQAmACcAKAApACcAKQAqACsALAAtAC4ALwAwAC4AMAAx
AC4AMQAyAC4AMgAzADMANAA1ADMANQA2ADMANgA3ADMANwA4ADMAOAA5ADMAOQA6ADMAOgA7ADMAOwA8ADwAPQA+ADwAPgA/ADwA
PwBAADwAQABBADwAQQBCADwAQgBDAEQAAAAEAAgACQAMAEUADQAVAEUAFQAYAEUAGAAZAEUAGQAcAEUAHABGAEcAHQAmAEcAJgAn
AEcAJwAqAC0ALgAzADMAPABDADMAQwBIADMASABJADMASQBKADMASgBEADMARAAEADMABAAFADMABQAIADMACAAMAEYARwAqAEYA
KgBLACsALQAzACsAMwAMACsADABFAEUARgBLAEUASwArAEwATQBOAEwATgBPAEwATwBQAEwAUABRAHBwAABFAD8AFgFyAR8BbgIj
AG4CGwApAQMADQDr/47/yP8Z/5j/rv4p/l79lv0h/ej9w/wo/lr8I//T/Gf/Af3d/2j9YgAZ/rwA5P4fAQv+dQGP/d4BI/0aAvP8
ogKf/EMDXPyFA8/82AM2/WQDXv38Ao/9ogLK/VMCDv49AWUAWf9M/qT+pP0PAlz+1QGy/nsBev8I//T9Wf9vAIn/NwGp/nQBi/7z
AF/+egAk/gwA2f2u/+T9rQDl/bMCxQOzAsUDpgPn/KYD5/zMANX8V/+7/JX+kPzY/VH8KP0o/Nj8nvyf/An9WvxC/dH8hf2Y/bP9
b/7X/ZP/mP4q/9j+bf8j/+X/8gIQAJcDMAGSAo8BJQKcAKEBvf+AAmX/AAABAAIAAAACAAMAAAADAAQAAAAEAAUAAAAFAAYAAAAG
AAcACAAJAAoACAAKAAsACAALAAwACAAMAA0ACAANAA4ACAAOAA8AEAARABIAEAASABMAEAATABQAEAAUABUAEAAVABYAEAAWABcA
FwAYABkAFwAZABoAFwAaABsAFwAbABwAHQAAAAcAHQAHAB4AHwAIAA8AHwAPABAAEAAXABwAEAAcACAAEAAgACEAEAAhACIAEAAi
AB0AEAAdAB4AEAAeACMAEAAjAB8AJAAlACYAJAAmACcAJAAnACgAJAAoACkAJAApACoAKgArACwALAAtAC4ALAAuAC8ALAAvADAA
LAAwADEALAAxADIALAAyADMANAA1ADYANAA2ADcANAA3ADgANAA4ADkANAA5ADoANAA6ADsAOwA8AD0AOwA9AD4AOwA+ACQAOwAk
ACoAOwAqACwAOwAsADMAOwAzADQAPwBAAEEAPwBBAEIAPwBCAEMAPwBDAEQA4WIAAEIAPAAvA8X+0QKK//sBRf+ZAsX9NAGh/Z0B
Sv/5ARMB8wA7AagAWf8+AIz9nP+A/cb/lvzaAu/8BAMt/O8DffzFAy79gwP2/SL+TAIi/tkDMf3ZAzH9TAI7/EwCO/xlATH9ZQEx
/en/Efyo/0b8sv4x/fP+Ef0b/Uj8Hf11/KH8j/wn/BH9K/x5/Tr8yv1a/AD+jPwW/sH8IP4H/SL+OP/d/m3/wP5OACL+JgAi/mUB
xP5lAcT+TAIt/Sr95AHZA+wA2QPsAIkCVP4C/ST+uPyP/nf88P4r/CT/fvx4/zT9yP9g/uT/LP/z//D/9/+mAbgDpgG4A4kC5AGJ
AqD+pP0H/4kCBf8GAOT+qv4AAAEAAgAAAAIAAwAEAAUABgAEAAYABwAEAAcACAAEAAgACQAJAAoACwAJAAsADAAMAA0ADgAMAA4A
DwAMAA8AEAAMABAAAAAMAAAAAwAMAAMABAAMAAQACQARABIAEwARABMAFAAUABUAFgAUABYAFwAYABkAGgAYABoAGwAcAB0AHgAc
AB4AHwAcAB8AIAAcACAAIQAcACEAIgAcACIAIwAcACMAJAAcACQAJQAmACcAKAAmACgAKQAqACsALAAqACwAEQAqABEAFAAqABQA
FwAqABcAGAAqABgAGwAqABsALQAtABwAJQAtACUAJgAtACYAKQAtACkAKgAuAC8AMAAxADIAMwAxADMANAAxADQANQAxADUANgAx
ADYANwAxADcAOAAxADgAOQA6ADsAPAA6ADwAPQA9AC4AMAA+ADEAOQA+ADkAOgA6AD0AMAA6ADAAPwA6AD8AQAA6AEAAQQA6AEEA
PgBplwAAMAAyAHT/c/97AHP/ewATANUBc/8k/nP/Jv2w/nT/sP50/zb+Q/w2/kP8U/10/1P9dP8l/HsAJfx7AFP9vQNT/b0DNv57
ADb+ewA9AQYCPQEGAmkCmQNpApkDQAMGAkADBgLbAwEB2wMBAUAD7v5AA+7+2wP2/dsD9v1AA2X8QANl/GkC9v1pAvb9PQHu/vYB
7v5pAgEB9gF0/z0BdP/WACb91gAk/hMAdP8TAHsAsP4BAWkC1QETAOQCsP7kAtYAewDWAAAAAQACAAMABAAFAAMABQAGAAMABgAH
AAcACAAJAAcACQAKAAoACwAMAAoADAANAA0ADgAPAA0ADwAQABEAEgATABMAFAAVABMAFQAWABYAFwAYABYAGAAZABoAGwAcABoA
HAAdAB0AHgAfAB0AHwAgACAAIQAiACAAIgAjACQAIgAhACQAIQAlACQAJQAmACcABQAEACcABAAoACcAKAApACkAAAACAAcACgAN
AAcADQAQAAcAEAAqABEAEwAWABoAHQAgABoAIAAjABoAIwArACYAJwApACYAKQACACYAAgAsAAMABwAqAAMAKgAtAAMALQAuABkA
GgArACwAAwAuACwALgAvABYAGQArABYAKwAkACYALAAvACYALwARABEAFgAkABEAJAAmAKOVAABOAFgAU/8HACP+9P+k/av/6/1u
/yb+J//b/p7/X/8r/yf/Rv6m/YX+Fv7l/Xb+A/52/l/8M/8o/TP/pv2vAKb9rwAo/TP/X/wz/4f8rwCH/K8AX/x3AV/8dwEe/ssB
B/5RArf+fAHq/q8AM/85Abz/pQFZACEBoQD9AJgA0/+YAAkA5ACz//UAhPyyA4T8Tvx2/aMCdv0EA8j+BAN2/Z0Bdv0IAnb9Tvx2
/e4AkP5EAIMABwD7/47/if7K/gkAvP4DAUb+s/+yA8j+owLI/ggCMf/uAOv+mQDI/p0BPgDuAC0BowItAQQDLQGdAS0BCAKKAp0B
igLuAGkCRv2WAUj9xAHO/N4BUvy1Al38+QJu/DADi/xMA6X8aQPX/HwDaf0+ALIDigIEA4oCCAKBAk/9fAOyA4oCowKJAmD9AAAB
AAIAAAACAAMAAAADAAQAAAAEAAUAAAAFAAYABwAIAAkABwAJAAoABwAKAAsABwALAAwABwAMAA0ABwANAA4ADwAMAAsACwAQABEA
EgATABQAEgAUABUAFQAWABcAFQAXABgAFQAYABkAGQAaABsAGQAbABwAGQAcAB0AHgAfACAAIQAiACMAIQAjACQAIQAkACUAIgAm
ACcAIgAoACkAKgABAAAAKgAAACsALAAAAAYALQAIAAcALQAHAC4ALwAHAA4ALwAOAA8ADwALABEADwARABIADwASABUAMAAhACUA
MAAlADEAIwAiACcAIwAnADIAJgAiACkAJgApADMANAAqACsABgAtAC4ABgAuAC8ALwAPABUALwAVABkAIAAwADEAMQAjADIANQAm
ADMAMwA0ACsALAAGAC8ALAAvABkAHgAgADEAHgAxADIAHgAyADUAHgA1ADMAHgAzACsAKwAsABkAKwAZAB0AKwAdAB4ANgA3ADgA
NgA5ADoAOwA5ADYAOwA2ADwAPQA+AD8APQA/AEAAPQBAAEEAPQBBAEIAPQBCAEMAPQBDAEQAPQBEAEUAPQBFAEYARwA2ADgARwA4
AEgANwA2ADoANwA6AEkASgA9AEYASwBHAEgASwBIAEwATAA3AEkATQBKAEYATQBGAEsASwBMAEkASwBJADsASwA7ADwASwA8AE0A
clIAAEMAPwDI/C38qv1H/ar9+f1P/0f9qv0t/Kr9jPxP/4z8T/9A/DwAQPw8ALT+yPy0/k//+f2XA7z8rQM+/a4DuQO6ArkDuQJS
/a8CPf2SAjL9bAE2/Z8BtPy+ATL86QEy/MECP/wUA1L8VANv/HUDiPwFAQEDBQFk/vUBZP71AQEDUvy5ATH9ygEx/WUC7v7KAe7+
OwIH/jsCB/7KAbn8uQG5/BkBB/4ZAQf+wQDQ/MEA0PwZAAf+GQAH/r3/WPy9/1j8AP+WAAD/lgC9/+7+vf/u/hkAIwAZACMAwQDu
/sEA7v4ZAT4AGQE+ALkBrQC5Aa0AJAP0/iQD9P7TA/790wP+/SQDUvwkA8T/ZQLE/8oBAAABAAIAAwABAAAAAAAEAAUABgAHAAgA
BgAIAAkACgAAAAIACgACAAsAAwAAAAUAAwAFAAYAAwAGAAkACQAKAAsACQALAAMADAANAA4ADAAOAA8ADAAPABAADAAQABEADAAR
ABIADAASABMADAATABQADAAUABUADAAVABYADAAWABcADAAXABgADAAYABkADAAZABoAGwAcAB0AGwAdAB4AHwAgACEAIgAjACQA
IgAkACUAJQAgAB8AJQAfACYAJQAmACcAJQAnACgAKQAqACsAKQArACwALQAuAC8ALQAvADAAMAAxADIAMwA0ADUAMwA1ADYANwA4
ADkAOQA6ADsAPAA9AD4APAA+AD8APwBAAB8APwAfACEAPwAhAEEAIgAlACgAIgAoACkAIgApACwAIgAsAC0ALQAwADIALQAyADMA
LQAzADYALQA2ADcAPAA/AEEAIgAtADcAIgA3ADkAOwA8AEEAOwBBAEIAQgAiADkAQgA5ADsAKmgAAEcAQwA8/lECPP7aA0T92gNE
/VECM/xRAjP8aAE1/WgBY/wv/wf8nv5K/CH+fvyg/ef8Y/5E/VP/RP0m/Dz+Jvw8/ur/oP4B/zP/q/88/ikBPP5oASv/aAEr/1EC
/vykALf84f+FAG0CsgBJA8r/cQOt/8ICgv8bAkr/hQED/wgByP+KAAoA/wBEAIoBCgGKAQoBaAA8/2gAPP+F/5YAhf8//7L9r/5G
/Qr/6vxZ/4T80//s/EUAav2tAPr9CgGY/goBJvz/ASb8/wGm/pUCff3qAv78RQOT/JkD/Pz6A1n9iwPG/SIDTf7EAuX+dQKF/8ED
hf/BA2gA/wFoAP8BigGKA4oBigNtAv8BbQL/AdoDCgHaAwoBbQLD/zz+NwDa/gAAAQACAAAAAgADAAMABAAFAAMABQAGAAcACAAJ
AAcACQAKAAcACgALAAcACwAMAAwADQAOAAwADgAPAA8AEAARAA8AEQASABMAFAAVABMAFQAAABMAAAADABMAAwAGABMABgAWABMA
FgAXABMAFwAHABMABwAMAAwADwASAAwAEgATABgAGQAaABgAGgAbABgAGwAcABgAHAAdABgAHQAeABgAHgAfABgAHwAgABgAIAAh
ABgAIQAiACMAJAAlACMAJQAmACcAKAApACcAKQAqACcAKgArACcAKwAsACcALAAtACcALQAuAC4ALwAwAC4AMAAxADEAMgAzADEA
MwA0ADEANAA1ADEANQA2ADEANgA3ADEANwA4ADEAOAA5ADEAOQA6ADoAOwA8ADoAPAA9AD4APwBAAD4AQABBAEEAQgBDAEEAQwBE
AEQAGAAiAEUAJwAuAC4AMQA6AC4AOgA9AC4APQA+AC4APgBBAEEARAAiAEEAIgAjAEYARQAuAC4AQQAjAC4AIwAmAC4AJgBGAHJe
AAAQAA4Aaf/PAEv8zwBL/Mb/af/G/2n/afyCAGn8ggDG/7UDxv+1A88AggDPAIIAkgJSA5ICUgOXA7j8lwO4/JICaf+SAgAAAQAC
AAAAAgADAAMABAAFAAMABQAGAAYABwAIAAYACAAJAAoACwAMAAoADAANAA0ADgAPAAAAAwAGAAAABgAJAAAACQAKAAoADQAPAAoA
DwAAAPtdAABSAFIAf/4wAZT/MAHV/8kBnwAwAVb8MAFW/FcA6P1XAIn99P8d/Zf/sf7K/xr/VwB5Acr/pPxB/xz89P56/Jz+xPwz
/n79qv4g/i//IP4H/7oAB//K/Xz+zP0c/d79wvzw/Z78Jf5n/Er+U/zo/jD8igEq/DgCOvyJAlr8xAKS/O0C5PwSA579hALI/SkC
9v0aAnv9CgJG/fIBJf3OARP9ewEL/SX/Df22AYP/agLh/jwDY/6KA9P+5AM1/3ADbf8DA7D/oAL//0UCVwCyA1cAsgMwAaMBMAFV
AckBOgPJAToDmwIuApsCugKAA7ABxwMyAZsCFgCbAlEAvwNP/9YDOP84AxT/mwJu/psCr/6yAnb+OAMe/sEDRv13A4T9CwO1/ZsC
2/ybAtv8yQHM/skBFAFXANz+Hv3H/jv9XgDJAboAfP7E/rn9tgG5/QAAAQACAAMABAAFAAMABQAGAAMABgAHAAMABwAIAAgACQAK
AAsACQAIAAsACAAMAAsADAANAA4ADwAQAA4AEAARABEAEgATABQAFQAWABQAFgAXABQAFwAYABQAGAAZABQAGQAaABoAGwAcABoA
HAAdABoAHQAeABoAHgAfAB8AIAAhAB8AIQAiAB8AIgAjAB8AIwAkAB8AJAAlAB8AJQAmAB8AJgAnAB8AJwAoACkAKgArACkAKwAs
ACkALAAtACkALQAuACkALgAvACkALwAwACkAMAAxADEAMgAzADEAMwA0ADUANgA3ADUANwA4ADUAOAA5ADUAOQA6ADUAOgA7ADUA
OwA8ADwAPQA+ADwAPgA/ADwAPwBAAEEAQgBDAEEAQwBEAEEARABFAEEARQBGAEEARgBHAEcASABJAEcASQBKAEoAAAACAAMACAAK
AAMACgBLAAMASwALAA0ADgARABoAHwAoABoAKABMABoATABNACkAMQA0ACkANAA1ACkANQA8AEEARwBKAEEASgACAEEAAgBOAE4A
AwALAAsADQARAAsAEQATAAsAEwBPABQAGgBNABQATQBQABQAUABRAEAAQQBOAE8AFABRAE8AUQApADwAQABOADwATgALAAsATwAp
AAsAKQA8AAt3AAA1ADkA0vwL/wv/KP8L/4L/BgIo/zf8qP7U/OD9g/1W/hz+3v4c/if8C/8u/gv/iv4GAor+C/8y/Qv/kP0L/yf8
C/9z/AYCc/wGAif8AgMn/AIDPwBZ/5cAyQOXAMkDXwG4/18B2/+5AVYDuQFWA3YCHAB2AjoA2wLcAfgCTQMmA7wC2QOHAbMDFACZ
A/T8hQMT/SkDJP3KAin/0AIN/3YCC/12Agv9uQHM/rkBpP5fAXj8XwF4/JcAOf6XAFz9gf8GApD9Kf8/ANP9BgAGAoL/BgIu/gYC
Mv0AAAEAAgADAAEAAAAAAAQABQAAAAUABgAAAAYABwAHAAgACQAHAAkACgAHAAoACwAIAAwADQAIAA4ADwAQABEAEgAQABIAEwAU
ABUAFgAUABYAFwAUABcAGAAYABkAGgAYABoAGwAYABsAHAAcAB0AHgAcAB4AHwAcAB8AIAAcACAAIQAcACEAIgAcACIAIwAcACMA
JAAcACQAJQAcACUAJgAmACcAKAAmACgAKQAqACsALAAqACwALQAuAAAAAgADAAAABwADAAcACwAJAAgADQAJAA0ALwAMAAgADwAM
AA8AEAAwABQAGAAwABgAHAAwABwAJgAwACYAKQAwACkAKgAwACoALQAwAC0AMQAwADEALgAwAC4AAgAwAAIAMgAzAAkALwA0AAwA
EAA0ABAAEwATADAAMgATADIAAwATAAMACwATAAsAMwATADMALwATAC8ANAAhfAAAUQBXAFcAdP86AdUAOgEaAToBBQA6AU0AkAIF
AJACdP+D/iT/g/6N/Gb/Qv5m/5r+wgCa/mb/Yf1m/7v9wgBh/Wb/jfxm/9T8rgF2/MABHvymAib8GQNG/EcDZfxdA4D8eQPk/FcA
qwGQAhoBkAJNAKEBJP/CAEL+wgC7/YwB1Px7A6sBkALVAKEB+PyOAgn9gwL7/G4C9vzK/B78rf3VAK39GgGt/QUArf1NAK39Hvyt
/XT/yvyrAfr+GgH6/k0A3f90/93/qwH6/tUA+v4FAH0BPAOwAagDwADiA2oAPAP0/6cC9P88AyD+PANQ/qEDZ/3iAy39bAPj/PsC
jfyUAi78PAL8/LQBqP19AsL9fQIe/rgB+v71AbX+fQLI/30Cf/9AAl0AyQEBAX0CuwEVAuwBtgHNAvMBdwJ9AtIDfQLSAzwDcwF9
AgAAAQACAAAAAwAEAAUAAwAAAAUAAAAGAAcACAAJAAcACQAKAAcACgALAAgADAANAA4ADAAIAAgADwAQABEAEgATABEAEwAUABEA
FAAVABEAFQAWABEAFgAXABgAAAACABgAAgAZAAEAAAAEAAEABAAaABsABwALABsACwAcAAkACAANAAkADQAdAA4ACAAQAA4AEAAe
AB4AEQAXAB8AGAAZAB8AGQAgACAAAQAaACEAGwAcABwACQAdAB0ADgAeABcAHwAgABcAIAAaABcAGgAFABcABQAGABcABgAiABcA
IgAjABcAIwAkABcAJAAhACEAHAAdACEAHQAeACEAHgAXACUAJgAnACUAKAApACUAKgArACwAJQAnACwAJwAtACYAJQApACYAKQAu
ACgAJQArACgAKwAvADAALAAtADAALQAxADEAJgAuADIAKAAvADIALwAwADAAMQAuADAALgAyADMANAA1ADMANQA2ADMANgA3ADcA
OAA5ADkAOgA7ADkAOwA8ADkAPAA9ADkAPQA+ADkAPgA/ADkAPwBAADkAQABBADkAQQBCADkAQgBDADkAQwBEADkARABFADkARQBG
AEYARwBIAEYASABJAEoASwBMAEoATABNAE0ATgBPAE0ATwAzAE0AMwA3ADcAOQBGADcARgBJADcASQBQAFAASgBNAFAATQA3AHFT
AABNAEsAy/52AM3+Q/3g/tz88P6z/CT/dPxx/0z83P82/F0CMPwMA0T8XQNs/H0DivyYA678wQMQ/eYD5P1uAwr+/gJD/u8Cp/3f
AmP9xgI4/aICH/1OAhT9NAAW/UABq/6GALT+swBL/sgA2v2VAdv9/gHr/TACAf5dAij+hgJ//qICIP+5AnQA4/8o/c//PP3G/1r9
cAGv/sP/n/+5AZ//iAG7/qcBA/+bAdf+3fzSAU/+6wG//ocCFQDrARr8NwF9/OAA0/x6ADr9zACN/FT9H/zH/Ib8e/zi/B/8JP1r
/I79Fv24/XL99f0y/if+VP8z/gkANP4GAbMDBgGzA+sBOQHrAdIB7gIcAWMD8gBZAzv/WQNn/7EDUv7hA/f9MAN7/X0CbQCHArj8
n/33/D7+Kv0x/zf9zf8AAAEAAgAAAAIAAwAAAAMABAAAAAQABQAAAAUABgAGAAcACAAGAAgACQAGAAkACgAGAAoACwAGAAsADAAM
AA0ADgAMAA4ADwAMAA8AEAAMABAAEQAMABEAEgAMABIAEwAMABMAFAAMABQAFQAWABcAGAAWABgAGQAWABkAGgAWABoAGwAWABsA
HAAWABwAHQAWAB0AHgAeAB8AIAAGAAwAFQAGABUAIQAGACEAIgAGACIAIwAkABYAHgAAAAYAIwAAACMAJQAAACUAJgAnACQAHgAn
AB4AIAAgAAAAJgAgACYAKAAgACgAKQAgACkAJwAqACsALAAtACsAKgAtACoALgAtAC4ALwAvADAAMQAyADMANAAyADQANQAyADUA
NgAyADYANwAyADcAOAAyADgAOQAyADkAOgAyADoAOwA8AD0APgA8AD4APwA/AEAAQQA/AEEAQgBDAEQARQBDAEUARgBDAEYARwBD
AEcAKgBDACoALABDACwASAAtAC8AMQBJADIAOwBJADsAPABCAEMASABCAEgALQBKAEkAPAA/AEIALQA/AC0AMQBLAEoAPAA8AD8A
MQA8ADEATAA8AEwASwA6ZwAAPwA7AO/+Ev2u/sr8Fv9+/HH/KPy4/3j8KQAt/VQAj/2UAFz+ugAu/80A+v/YAXMC2QFa/eIB3vz3
AZf8JQJi/GICRfyXAjv8JgM7/IoDVfy0A3j8zQOg/OoDH/34Ayb+mQNS/kQDi/4+A3r9NAM4/VP/r/2X/1r+0gBzAh4DI/3uAiL9
2gIt/dQCPv3SAmADwf8L/97/YAPW/7z/3v9nAGT+JwJk/toDc/3aA3P9JwI8/CcCPPw6AVP9OgFs/Az/CPx6/lX88v1//I/9A/1k
/nP9bv9z/Sb8ZP4m/GT+lv8A/4/+j/9b/2T+vABk/joBdf86AXX/JwIX/XgAyPy6/wAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAA
BQAGAAAABgAHAAAABwAIAAAACAAJAAoACwAMAAoADAANAAoADQAOAAoADgAPAAoADwAQABAAEQASABAAEgATABAAEwAUABAAFAAV
ABAAFQAWABcAGAAZABcAGQAaABsAAAAJABYAFwAaABwAGwAJABwACQAdABAAFgAaABAAGgAeABAAHgAfABAAHwAgABAAIAAhABAA
IQAiACMAHAAdAAoAEAAiAAoAIgAkACUAIwAdAB0ACgAkAB0AJAAmAB0AJgAlACcAKAApACcAKQAqACoAKwAsACoALAAtAC4ALwAw
AC4AMAAxAC4AMQAyAC4AMgAzADMANAA1ADMANQA2ADYANwA4ADYAOAA5ADoAOwA8ADoAPAAnADoAJwAqADoAKgAtADoALQA9ADoA
PQA+ADoAPgAuADoALgAzADMANgA5ADMAOQA6AO5jAABQAE4A3ADn/8QB5//EAUcAO/9J/hUA7f4VAFD/3ABQ/9wA7f7EAe3+xAFQ
/5YC7f7cAEn+3ADv/bL+7/2y/iP93AAj/dwAJfzEASX8xAEj/d8DI/3fA+/9xAHv/cQBQQGUA0EBlAMFAsQBBQLEAaAC3ACgAtwA
BQIf/wUCH/9BAdwAQQE7/+sAFQDn/xUARwDcAEcAlgJQ/8QBSf7cAOsAlgJHAJYC5/96A0n+egPrAMQB6wDF/mcBxf5OAgb+TgIG
/tsDH/3bAx/9TgJC/E4CQvxnAR/9ZwEf/fz/Ify9/1f8y/4f/QT/A/0O/U38EP13/Jn8jvwn/CP9Lfx9/T/8z/1t/PT9qPwG/hb9
Bv5H/9D+hP+w/mcABv45AAb+ZwEc/Rz9zgLIAs4CLAKzAywCswOLA/X+iwP1/iwC0P8sAtD/yAIAAAEAAgADAAQABQAGAAcACAAG
AAgACQAKAAQAAwAKAAMACwAKAAsADAAMAA0ADgAMAA4ADwAPABAAEQAPABEAEgASABMAFAASABQAFQAWABcAGAAWABgAGQAZABoA
GwAZABsAHAAcAB0AHgAcAB4AHwAgAAMAIQAgACEAIgAgACIAIwAjAAAAAgAhAAMABQAhAAUABgAhAAYACQAhAAkAJAAMAA8AEgAM
ABIAFQAMABUAJQAWABkAHAAWABwAHwAWAB8AJgAmACAAIwAmACMAAgAmAAIAJwAoACEAJAAKAAwAJQAKACUAKQAKACkAKgArABYA
JgArACYAJwAkAAoAKgAqACsAJwAqACcAKAAqACgAJAAsAC0ALgAuAC8AMAAuADAAMQAxADIAMwAxADMANAA1ADYANwA1ADcAOAA5
ADoAOwA5ADsAPAA5ADwAPQA5AD0APgA5AD4APwA5AD8AQAA5AEAAQQBCAEMARABCAEQARQBGACwALgBGAC4AMQBGADEANABGADQA
NQBGADUAOABGADgARwBHADkAQQBHAEEAQgBHAEIARQBHAEUARgBIAEkASgBIAEoASwBIAEsATABMAE0ATgBMAE4ATwBMAE8ASAC0
jAAANwA7AFD9af1G/rH/Rv4FAEb+1/5G/iv/Rv74/Ub+UP7RAfj9cP5p/Wr9Fv0//Nb89vwi/E/+jfz3/tL8if8e/eH+af0rAWn9
dwAH/acBlfyQAij8wQOa/MAC//yMAWn9UP2UANEBBQDRASv/0QFQ/s8ClADRAbH/0QHX/s8Caf2D/3kCfQB5An0A2gLAAXkCUP55
AmX94gGD/+IBg/+WAUr8lgFK/NwAuAPcALgDlgF9AJYBfQBxA30A3gOD/94Dg/9xA2X9cQNQ/toCg//aAn0A4gHAAdoCugLiAboC
cQMAAAEAAgAAAAMABAAAAAUABgAHAAUAAAAHAAAACAAJAAoACwAJAAsADAAJAAwADQAJAA0ADgAJAA4ADwAQABEAEgAQABIAEwAQ
ABMAFAAQABQAFQAQABUAFgAXAAAAAgAXAAIAGAABAAAABAABAAQAGQADAAAABgADAAYAGgAIAAkADwAbABcAGAAbABgAHAAcAAEA
GQAdAAMAGgAHAAgADwAHAA8AEAAHABAAFgAHABYAHgAHAB4AGwAbABwAGQAbABkAHQAbAB0AGgAbABoABwAfACAAIQAiACMAJAAi
ACQAJQAiACUAJgAmACcAKAAmACgAKQApACoAKwAsAC0ALgAsAC4ALwAwACQAIwAwACMAMQAwADEAMgAyAB8AIQAmACkAKwAmACsA
MwAvADAAMgAvADIAIQAvACEANAAiACYAMwAiADMANQAiADUANgAsAC8ANAA0ACIANgA0ADYALACRdQAAcABqALP8Lv/f/C7/RP3H
/6/9Lv9D/C7/Q/xg/pP9YP6M/An9JPzP/Hz8gvzE/DD8Qf1+/KX90vz0/Sz9L/6I/e7+vPyJ/2D9J//E/Xr+XP64/2D+uP8u/4/+
Lv+P/sf/h//H/4f/jwCa/Y8Auf30AOP8IgGU/EwAXPzs/xn8m/+v/cf/A/1q/VX90/3PAHn+6ADH/wwAzv/2/4z+yv++/Xr/Ev0t
/7T86P8r/E0Av/yWAG/9BwHf/F4Bnvy8AXP8WAJS/KgDTfzAA7b85wMZ/boCF/0uAif9LgJN/oQDTf6EAxv/LgIb/9MCNACdAor/
UgNY/5kDEADYA+cAPAMLARsDAgGKAgIB+QJ8AVwC3wEaA5ACtANXAx8DtwPzAqsD8v+rA/L/5wJJAucCjgFIAsAAogItAAsCLwGN
ARsCAgHM/wIBzP80AE8BNABPAaH9CQH+/S4CNABi/qECmv8HA/r+rQNJ/mUDdP0iA3T91QOT/NUDlPzrAaD8mwG5/F8B5Pw2AQH9
JwF+/RABAP8QAUb/HAF8/zYBtf+AAc7/zAHf/zMCcv9UAhT/hQIE/wUC5v7gAXT9aQJ1/QYCof3dAYT95gEAAAEAAgADAAQABQAD
AAUABgAHAAgACQAHAAkACgAHAAoACwAHAAsADAAHAAwADQAHAA0ADgAOAA8AEAAOABAAEQAOABEAEgASABMAFAASABQAFQASABUA
FgAWABcAGAAWABgAGQAZABoAGwAZABsAHAAZABwAHQAZAB0AHgAZAB4AAAAZAAAAAgAZAAIAHwAgAAcADgAgAA4AEgASABYAGQAS
ABkAHwASAB8AAwASAAMABgASAAYAIQASACEAIAAiACMAJAAiACQAJQAiACUAJgAiACYAJwAiACcAKAAiACgAKQAiACkAKgAiACoA
KwAiACsALAAiACwALQAiAC0ALgAuAC8AMAAuADAAMQAuADEAMgAuADIAMwAuADMANAAuADQANQA1ADYANwA1ADcAOAA5ADoAOwA5
ADsAPAA5ADwAPQA5AD0APgA5AD4APwA5AD8AQABAAEEAQgBCAEMARABCAEQARQBCAEUARgBGAEcASABGAEgASQBKAEsATABKAEwA
TQBKAE0ATgBOAE8AUABOAFAAUQBOAFEAUgBTACIALgAuADUAOAAuADgAVABUADkAQABUAEAAQgBCAEYASQBCAEkASgBCAEoATgBC
AE4AUgBSAFMALgBSAC4AVABSAFQAQgBVAFYAVwBVAFcAWABVAFgAWQBZAFoAWwBZAFsAXABZAFwAXQBZAF0AXgBZAF4AXwBZAF8A
YABgAGEAYgBgAGIAYwBgAGMAZABgAGQAZQBgAGUAZgBgAGYAZwBoAGkAagBoAGoAawBsAFUAWQBsAFkAYABnAGgAawBtAGwAYABg
AGcAawBgAGsAbgBgAG4AbwBgAG8AbQA4VAAAQABAAFr/FQFeAPoBZAC1Al4BtQIBAZEA7AF4APcBqgB3AqoAjQAgATj/AwAd/3//
yv6I/pH+GP76/Vb9mv0G/Ur+U/yK/of8+v78/H7/yv3e/7b+HgC2/3wA3P73ABD+PQCU/Wb/OP2+/9P8BwBk/N0AyvybAVP9TgLF
/CMDU/xwA8z8xwM2/fgClv1LAhD+ugK6/hYDfv9gA14AlQNaAfUCkQEfAosBbQKYA74BrQOWAaIDxP6iA8T+tQJo/7UCTP6y/VAC
HgAfAp//0ABKAOUBLP+hAcX+KgGA/zn8/v0Y/ZH/GP1pAsL9kf8Y/f79GP2o/jn8UgPC/WkCpP6o/qT+UgMAAAEAAgADAAQABQAD
AAUABgADAAYABwAIAAEAAAAIAAAACQAIAAkACgAIAAoACwAIAAsADAANAA4ADwANAA8AEAANABAAEQANABEAEgANABIAEwANABMA
FAAUABUAFgAXABgAGQAXABkAGgAXABoAGwAXABsAHAAcAB0AHgAcAB4AHwAcAB8AIAAcACAAIQAcACEAIgAcACIAIwAcACMAJAAc
ACQAJQAcACUAJgAcACYAJwAoACkAKgAoACoAKwArACwALQArAC0ALgAuAAAAAgAvAA0AFAAWABcAHAArAC4AAgArAAIAAwAMAC8A
FAAUABYAHAAoACsAAwAoAAMABwAIAAwAFAAIABQAHAAnACgABwAnAAcAMAAnADAAMQAyAAgAHAAcACcAMQAcADEAMwAcADMANAAc
ADQANQAcADUAMgA2ADcAOAA5ADcANgA2ADoAOwA8ADYAOAA8ADgAPQA5ADYAOwA5ADsAPgA5AD4APwA/ADwAPQA/AD0AOQCbTwAA
MwArAGEDXv15AmL+sAHz/XUCCf0KAyn83gOw/Of/4PyWALr9zwAX/uT/YP6Y/+/9O/+D/dL+IP1j/s38Kf8w/Br+2wHk/o0D9v3X
A5n9+AIm/SMCo/xjARf8wQBh/D8AnPy7/yL9WgAi/Sn8Gv4p/Kv/rP+hAKz/oQBOAdEBrP+P/qz/j/60/ukDtP7pA6z/xwKs/8cC
TgHYA04B2AM/AscCPwLHAs4D0QHOA9EBPwKhAD8CoQDKA6v/ygOr/z8CxP4/AsT+TgGr/04B0QFOAQAAAQACAAAAAgADAAAAAwAE
AAAABAAFAAYABwAIAAYACAAJAAYACQAKAAYACgALAAYACwAMAAYADAANAAYADQAOAA8AEAARAA8AEQASAA8AEgATAA8AEwAUAA8A
FAAVAA8AFQAWAA8AFgAXAA8AFwAYAA8AGAAZAA8AGQAaABsAHAAdAB4AHwAgAB4AIAAhACEAIgAjACQAJQAmACQAJgAnACcAKAAp
ACcAKQAqACsALAAtACsALQAuAC4ALwAwAC4AMAAxADEAGwAdAB4AIQAjAB4AIwAkAB4AJAAnACsALgAxACsAMQAdACsAHQAyADIA
HgAnADIAJwAqADIAKgArANhfAABGAD4ARv9c/Ub/y/5M/sv+Uv73/Hj+jPyr/l/8zf5O/CX/Ovyc/zT8IwE1/HgBRPy4AWT86AGb
/AoC7PwpAp/9sgHE/UkB+f01AU79JQEu/VP/Jv0AARj9ff8X/cP9zf3//Zn+HP3e/vT8U/69/NH9dfxe/Rz8/fzw/HX8M/29/IX9
Pf13A8v9kAL1/rgBkP58Aob9yQL//PsChvzkA/f8gwDZAoMAzAOH/8wDh//ZAnL82QJy/PABX/3wAWj9qwCH/VMAn/0wAOL9/P9A
/tz/vf7N/3D/zP/f/kv/vf+1/h4AY/5mABf+HQG9/n8ASf+z/8z/OgLN/xsD3v8AA8UA2QGxAKT+tgB3/skAW/7wAaYD8AGmA9kC
Xf73AAAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAABQAGAAAABgAHAAcACAAJAAcACQAKAAcACgALAAcACwAMAAcADAANAAcADQAO
AA8AEAARAA8AEQASABMAAAAHAA4ADwASAA4AEgAUABUAEwAHAAcADgAUAAcAFAAVABYAFwAYABYAGAAZABYAGQAaABYAGgAbABYA
GwAcABYAHAAdABYAHQAeABYAHgAfACAAIQAiACAAIgAjACAAIwAkACAAJAAlACAAJQAmACcAKAApACcAKQAqACoAKwAsACoALAAt
AC0ALgAvAC0ALwAwAC0AMAAxAC0AMQAyAC0AMgAzADQANQA2ADQANgA3ADQANwA4ADQAOAA5ADQAOQA6ADQAOgA7ADQAOwA8ADQA
PAA9ADQAPQA+ADQAPgA/ADQAPwBAADQAQABBAEIAQwBEAEIARAAnAEIAJwAqAEIAKgAtADMANABBADMAQQBFAEUAQgAtAEUALQAz
APBWAAAMAAwAfPxR/Hj9l/14/cYCeP1R/Hj9rvx7Aq78ewJR/IQDUfyEA68DfPyvA3sCxgJ7Apf9AAABAAIAAAADAAQABQAGAAcA
BQAHAAgACQAAAAIACQACAAoAAQAAAAQAAQAEAAUACAAJAAoACAAKAAsACwABAAUACwAFAAgAk18AAEUAPwAi/sgAwv7IAeX9GgKH
/YEBE/3vAJT8awAP/Pz/k/wT/zf9rP83/Sf8Iv4n/BgAvf5AABsARP8sAC3/JP/9/jj+rf5u/WH+/vwz/s38m/55/PT+Ifxw/8b8
yv+O/fb/Uv1VAO/8vgCn/DIBdfzyAU/8pgNJ/MoD2PzxAzT9dAI0/eABQP3gAd7+fgPe/n4Dx//gAcf/4AENAbQDDQG0A/wBuAL8
AYoDiQOUAt8DPQIFA9EBOwJ1AvwBewD8AQMBPwKkAAIDIwDOA1P/dgPB/7gCGgD8Afv+/AH7/g0B6AANAUMAYf7oAKP9dAAU/qwA
1f0H/ssCnv6FA8D93wNv/XIDCP0AA5b8lQIi/DkCpvyCAYb9QwIAAAEAAgAAAAIAAwAAAAMABAAAAAQABQAAAAUABgAAAAYABwAA
AAcACAAAAAgACQAAAAkACgALAAwADQALAA0ADgALAA4ADwALAA8AEAALABAAEQALABEAEgALABIAEwALABMAFAALABQAFQALABUA
FgALABYAFwALABcAGAALABgAGQAZABoAGwAZABsAHAAZABwAHQAZAB0AHgAZAB4AHwAZAB8AIAAZACAAIQAhACIAIwAhACMAJAAl
ACYAJwAlACcAKAAlACgAKQApACoAKwApACsALAApACwALQAuAC8AMAAuADAAMQAuADEAMgAuADIAMwAuADMANAA0ADUANgA0ADYA
NwA4AAsAGQAZACEAJAAZACQAJQAlACkALQAlAC0ALgAlAC4ANAAlADQANwAlADcAOQA6ADgAGQAZACUAOQAZADkAOwAZADsAOgA8
AD0APgA8AD4APwA8AD8AQAA8AEAAQQA8AEEAQgA8AEIAQwA8AEMARABGiAAARQA/AML+o/1D/y7+Tf6M/t/9Gv5X/a79wPxN/SX8
/fzv/En8i/2q/Cv+IP3Y/Sj/u/7T/wj/GQAj/ngAvP0kAEL90v80/En/8fyd/ngAZwFKAWcBSgFOAgsCZwFa/GcBWvyCANQAggCK
/9H/Gf5H/73+gP6P/9z+j/8j/IgAI/yIAIj+CwHO/agBL/1eAqz8LwNJ/H4DvvzbAyf9TgNZ/c0Cl/1XAuL97gE4/skCx/6gA2n/
1AL4/yoCYv9lAdD+7QCX/9gBNAA/AYIA0wOCANMDZwEDA2cBVgAiA6IAzAN1/90DP/8iA0D9IgNA/WcBLP5nASz+TgLn/k4C5/5n
Abv/ZwG7/04CeABOAjoAJwALAk4CAwMiAwAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAABQAGAAAABgAHAAAABwAIAAAACAAJAAoA
CwAMAAoADAANAAoADQAOAAoADgAPAAoADwAQAAoAEAARABIAEwAUABUAFgAXABUAFwAYABkAGgAbABkAGwAcABwAHQAeABwAHgAf
AB8AIAAhAB8AIQAiAB8AIgAjAB8AIwAkACQAJQAmACQAJgAnACQAJwAoACQAKAApACkAKgArACkAKwAsACkALAAtACkALQAuAC8A
MAAxADEAMgAzADEAMwA0ADUANgA3ADUANwA4ADkAOgA7ADkAOwA8ADkAPAA9AD0APgA/AD0APwBAAEEAEgAUAEIAGQAcAEIAHAAf
AB8AJAApAB8AKQAuAB8ALgAvAB8ALwAxADgAOQA9ADgAPQBAADgAQABBADgAQQAUADgAFABDABgAQgAfABgAHwAxABgAMQA0ADUA
OABDABUAGAA0ABUANABEAEQANQBDAEQAQwAVAAyCAAAhACEAJP0h/Cb+Yv0m/rT+Jv4h/Cb+ffzPAX38zwE0/N4CNPzeApn/eQCg
AL0DoAC9A4sBeQCLAXkAnALVAdQCCAMkAzYC3wOHAa8DRAB3A9P+UwPW/DsD+vzTAhH9ZQJy/4ACcv+LAUP8iwFD/KAAcv+gACT9
mf/PAbT+cv+Z/88BYv15AJn/AAABAAIAAAADAAQABQAGAAcABQAHAAgACQAKAAsACQALAAwADQAOAA8ADQAPABAADQAQABEADQAR
ABIADQASABMADQATABQADQAUABUADQAVABYADQAWABcADQAXABgAGAAZABoAGAAaABsAHAAAAAIAHAACAB0AAQAAAAQAAQAEAAUA
DAANABgADAAYABsADAAbAB4AHgAcAB0AHwABAAUAHwAFAAgACQAMAB4AHQAfAAgAHQAIACAAIAAJAB4AIAAeAB0Ao1sAACAAHABe
/Cb9XvxD/KIDQ/yiAyb9o/2D/ZX+ZP+V/tX/lf5A/pX+tf5aAUD+WQKD/VkCkgCj/ZIAWgHV/1oBtf5aAWT/w/3CAcP9+wA7AvsA
OwLCAX4AEgN+AL0Dev+9A3r/EgN//BIDf/w+AXX9PgF1/TQChQI0AoUCPgGHAz4BhwMSAwAAAQACAAAAAgADAAQABQAGAAQABwAI
AAkABwAEAAkABAAKAAkACgALAAwABAAGAAwABgANAAUABAAIAAUACAAOAA4ACQALAAsADAANAAsADQAPAA8ABQAOAA8ADgALABAA
EQASABAAEgATABQAFQAWABQAFgAXABgAGQAaABgAGgAbABgAGwAcABwAHQAeABwAHgAfABwAHwAUABwAFAAXABwAFwAYAAJcAAA8
AD4Ae/8NAXIADQFyAHgBDf1U//r9AAD6/WsAe/9rAHv/AAByAAAAcgBrAAQCAAD9AFT//QDk/kP85P5D/BD+Bf4Q/nD9p/0a/hL9
nP59/Gj/Ev3u/pH9Uv4Q/s8A/fy4/wL95/+V/AUAJfwCAS38gwFH/MgBcvzrAbb89AH+/PUBEP69AxD+vQPk/vUB5P71AVT/+wJU
//sCIgJyAIACiAOAAogDUANyAFADcgDbA3v/2wN7/1ADdvxQA3b8gAJ7/4ACDf0iAvr9DQH6/XgBe/94AQQCawD9ABD+8wAG/Xv/
IgIEAngBBAINAf0AHP1yACICAAABAAIAAwAEAAUABgAHAAgABgAIAAkACgAEAAMACgADAAsACgALAAwADAANAA4ADAAOAA8ADwAQ
ABEADwARABIADwASABMADwATABQADwAUABUAFgAXABgAFgAYABkAFgAZABoAFgAaABsAFgAbABwAFgAcAB0AFgAdAB4AHwAgACEA
HwAhACIAIwAkACUAJgAnACgAJgAoACkAKQAqACsAKQArACwALAAtAC4ALAAuAC8AMAADADEAMAAxADIAMAAyADMAMwAAAAIAMQAD
AAUAMQAFAAYAMQAGAAkAMQAJADQADAAPABUADAAVADUANgAWAB4ANgAeAB8ANgAfACIANgAiACMAJgApACwAJgAsAC8AJgAvADcA
NwAwADMANwAzAAIANwACADgAOQAxADQACgAMADUACgA1ADoAOgA2ACMAOgAjACUAOwAmADcAOwA3ADgACgA6ACUAJQA7ADgAJQA4
ADkAJQA5ADQAJQA0AAoAyWwAAEIARABE/1f/pP6W/3r+jv9l/I7/Zfyx/vr9sf6e/TX+K/3I/af8bv0V/Cr9ZvzG/Kb8Wvw+/ar8
yP0M/UL+gf2s/gr+Av+n/nf/Ev13ANv/dwD9/6YAg/81///8Rv4C/Xb+kfyW/h78S/8h/L7/LvwaAE38SgBx/GcAo/x0AOb8dwBI
/gYBqP2uASD9bgKy/EcDX/ySA9X86wM//UsDbv23Aqr9MQL0/bgBSv6WAtX+cwNu/7YC/f/oAv3/6AIhAzwAIQOcALYDbv/iAx7/
IQMe/SEDHv39/xr+6gEa/mIC4gFiAhr+vAAa/jgB4gG8AHj//f9o/wP94gE4AeIB6gGKAv3/HAHf/t8Ba/8AAAEAAgAAAAIAAwAA
AAMABAAAAAQABQAAAAUABgAAAAYABwAIAAkACgAIAAoACwAIAAsADAAIAAwADQAIAA0ADgAIAA4ADwAIAA8AEAAQAAAABwAQAAcA
CAARABIAEwAUABIAEQAVABYAFwAVABcAGAAVABgAGQAVABkAGgAVABoAGwAVABsAHAAVABwAHQAVAB0AHgAfACAAIQAfACEAIgAf
ACIAIwAfACMAJAAkACUAJgAkACYAJwAkACcAKAAkACgAKQApACoAKwApACsALAAsAC0ALgAvADAAMQAvADEAMgAzADQANQAzADUA
NgAzADYANwA0ADgAOQA6ADgANAA6ADQAOwA8ABUAHgAfACQAKQAfACkALAAyADMANwA1ADQAOQA1ADkAPQARADwAHgARAB4AHwAv
ADIANwA+ADUAPQA7ABEAEwAUABEAHwAuAC8ANwAuADcAPgAuAD4APQAuAD0AOgA6ADsAEwA6ABMAPwBAABQAHwBAAB8ALAAsAC4A
OgAsADoAPwAsAD8AQQAsAEEAQAAXbQAATwBHAA79Pv5K/ND8KP03/MX9h/1X/uH+nP1y/0j+DAEk/4EAdv8KAb7/qwGrAIEAdP6B
AHT+kv+z/5L/rP9G/4f/eP5W/wD+mv48/f798vxV/pH8lv4m/E7/ifyX/8L8CgBC/TUAif10ACb+mgDT/q8Akv9iAZL/YwEx/XUB
tvyRAX782wFM/FYCPfxGA0b8gANh/JgDePzMA+P84gNS/e8D4/19Awz+FwNG/gwDaf36Aib9WAKS/8sDkv/LA4EApwGBAKcBqwFx
A6sBcQOZAqcBmQKnAdoDqwDaA6sAmQIOAJkCRACOA0j/vQMg//gC6P4+AqD+lgGrAKsB1/5n/VwCLv00/8n94gIc/XkCHP2P/RkB
nPyWARH84ADi/GoAif3s/xz+tgDy/T0DCf3FA3T8FwM6/ZkC1/0SAnb+1AIAAAEAAgAAAAIAAwAAAAMABAAAAAQABQAGAAcACAAG
AAgACQAKAAsADAAKAAwADQAKAA0ADgAKAA4ADwAKAA8AEAARABIAEwARABMAFAARABQAFQARABUAFgARABYAFwARABcAGAARABgA
GQAZABoAGwAcAB0AHgAcAB4AHwAcAB8AIAAcACAAIQAhACIAIwAhACMAJAAhACQAJQAhACUAJgAhACYAJwAoACkAKgAoACoAKwAs
AC0ALgAsAC4ALwAwADEAMgAwADIAMwAzADQANQAzADUANgA3ADgAOQA3ADkAOgA3ADoAOwA3ADsAPAA3ADwABgA3AAYACQA3AAkA
PQA+ABEAGQAnACgAKwA/ACwALwAwADMANgAwADYANwAwADcAPQAwAD0ACgAwAAoAEAAwABAAQABAAD4AGQBAABkAGwAhACcAKwAh
ACsAQQAhAEEAQgAhAEIAPwAhAD8ALwAwAEAAGwAwABsAHAAcACEALwAcAC8AMABDAEQARQBDAEUARgBDAEYARwBDAEcASABJAEoA
SwBJAEsATABJAEwATQBJAE0ATgDTZwAAVQBNAOwA+gL7ANsD///XA/b/+gK8/voCvP4cAs//HALI/qsAL/5eAI7+AwDd/qT/ff8C
AH3/Tv9W/E7/Vvxv/sb+b/7b/Eb9IPwG/Xn8pPzG/Dr8gv2M/Dn+9Pzk/nD9ff/7/X3/Jfx9ACX8fQD+/RYBdf3CAfz8egKW/DgD
R/yFA7X84AMb/ScDV/10Aqb9zgEE/j4Bb/6qA2/+qgNO/30ATv99AA8Ajv8PAPz/dQBVAO4AmAB6AckAHAKGARwCiwGJAKUBNgDU
AQUACALt/0AC4v8jA+b/fAMIAKIDLQC4A1YAyQOkANgDQQFlA3IBAgOzAfsC7QDwAsUAggK7AHsC+gKU/4gBPv8OAY/9m/3QArMA
Nv7//eX9lQFU/CAADf18/3/+/gBv/WICi/ytAib8BwLr/L4Bkf1wAfr9JgIK/oYDIv3OA8b8LQON/eUCN/6YApj+SgMAAAEAAgAA
AAIAAwADAAQABQADAAUABgAHAAgACQAHAAkACgAHAAoACwAMAA0ADgAMAA4ADwAQABEAEgAQABIAEwAQABMAFAAQABQAFQAQABUA
FgAQABYAFwAXABgAGQAXABkAGgAaABsAHAAaABwAHQAaAB0AHgAaAB4AHwAaAB8AIAAaACAAIQAaACEAIgAaACIAIwAaACMAJAAk
ACUAJgAkACYAJwAnACgAKQApACoAKwApACsALAApACwALQAuAC8AMAAuADAAMQAuADEAMgAuADIAMwAzADQANQAzADUANgAzADYA
NwAzADcAOAAzADgAOQA6ADsAPAA6ADwAPQA+AD8AAAAAAAMABgAAAAYAQAAAAEAAQQBBAAcACwBCABAAFwAXABoAJAAXACQAJwAX
ACcAKQA5ADoAPQA5AD0AQwAAAEEACwBEAEIAFwAzADkAQwAzAEMAPgAPAEQAFwAuADMAPgAuAD4AAAAMAA8AFwAMABcAKQAtAC4A
AAAtAAAACwALAAwAKQALACkALQBFAEYARwBFAEcASABJAEoASwBJAEsATABJAEwATQBJAE0ATgBPAFAAUQBPAFEAUgBPAFIAUwBP
AFMAVACEVQAAPwA9AGH9I/xZ/iX9Wf60/Vn+I/xZ/mT8oQFk/KEBK/ylAiv8pQJz/mH9c/6hAbT9oQEl/Xb/hP97AIT/ewA3AJYB
NwBGAZH/mgGE/3r+hP+3/pP/av43AMb9NwBs/SQAuf2E/0P8hP9D/MP+vQPD/r0DhP9CAoT/owIsAFwCNwB8AzcAfAPvAHsA7wB7
AEEBtAJBAbQC9AF7APQBewBEAjwDRAI8A/oCzwH6Aj4CswM0Ad0DzwD8AtkA+gIB//oCJP8FA/b+bwOz/tsDzv2iAyD++gLE/PoC
xPxEAnb/RAJ2//QBTP30AUz9QQF2/0EBdv/vAIn87wCJ/DcAdv83AAAAAQACAAAAAwAEAAUABgAHAAUABwAIAAkAAAACAAkAAgAK
AAEAAAAEAAEABAAFAAgACQAKAAgACgALAAsAAQAFAAsABQAIAAwADQAOAA8AEAARABIAEwAUABIAFAAVABIAFQAWABIAFgAXABcA
GAAZABcAGQAaABoAGwAcABwAHQAeAB4AHwAgAB4AIAAhACIAIwAkACIAJAAlACYAJwAoACYAKAApACYAKQAqACoAKwAsACoALAAt
AC4ALwAwAC4AMAAxAC4AMQAyAC4AMgAzADMANAA1ADMANQA2ADcAOAA5ADcAOQA6ADsAPAA9ADsAPQA+AD4ADAAOABIAFwAaACYA
KgAtACYALQAuACYALgAzACYAMwA2ACYANgA3ACYANwA6ACYAOgA7ACYAOwA+ABEAEgAaABEAGgAcABEAHAAeACUAJgA+AA8AEQAe
AA8AHgAhACIAJQA+AA4ADwAhACEAIgA+ACEAPgAOAE9ZAABTAFUAeP+k/mMApP5lABT/qgEU/6oBbv8gAgH/pAKk/m/9pP54/Kf+
xfxA/lH9kv5R/eH9G//h/Z79D/2+/Nb8Ev1//Fb9IvxW/mz8Gf/D/KX/JP0EAI39fgAK/RYBpPyOAW/8YAI2/K8CKPzpApX8NQP2
/G4CEv3DAUP9NgGH/cUA4f2oAuH9qAKi/kYDUP6PA8L+6gMk/28DV//+ApX/lgLf/zkCMwDAAzMAwAP7AJoB+wBfAWAB5wJgAecC
JQL4/yUCEwCIAjcDiAI3A00DOwBNA0wAywNJ/94DO/9NA+L8TQPi/IgCE/+IAvf+JQIs/SUCLP1gAab+YAFt/vsAgP/7ALD/YAGb
APsAR/z7AEf8MwDU/TMAd/3b/w79if/B/tP/Cv8zAFIB0/+Z/D7/Fvz6/kf+Uf9H/hT/fv8U/8X+lv1I/k/9DQEzAG8AYAEAAAEA
AgACAAMABAAEAAUABgAHAAgACQAHAAkACgAHAAoACwAHAAsADAANAA4ADwANAA8AEAANABAAEQANABEAEgANABIAEwANABMAFAAU
ABUAFgAUABYAFwAUABcAGAAUABgAGQAUABkAGgAaABsAHAAaABwAHQAaAB0AHgAfACAAIQAhACIAIwAhACMAJAAhACQAJQAhACUA
JgAhACYAJwAhACcAKAAoACkAKgAoACoAKwAsAC0ALgAsAC4ALwAwADEAMgAwADIAMwAwADMANAAwADQANQAwADUANgAwADYANwA3
ADgAOQA6ADsAPAA6ADwAPQA9AD4APwA9AD8AQABBAEIAQwBBAEMARABBAEQARQBBAEUARgBGAEcASABJAEcARgBJAEYASgBJAEoA
SwBLAAgABwBLAAcATABMAE0ATgBOAAAAAgBOAAIABAAGAAcADAAGAAwATwAGAE8AUAAGAFAADQAUABoAHgAUAB4AHwAhACgAKwAh
ACsALAAhACwALwAwADcAOQAwADkAOgAwADoAPQAwAD0AQABBAEYASABBAEgAUQBBAFEASQBJAEsATABJAEwATgBJAE4ABABJAAQA
BgANABQAHwANAB8AIQAvADAAQAAvAEAAUgBSAEEASQBSAEkABgAGAA0AIQAGACEALwAGAC8AUgCTegAAZgBcAFb/Mf1W/1L+YP5S
/mL+C/1u/rr8i/59/KD+ZvwC/zn8Zf8t/N8AK/w3ATH8fAFG/LABbPzWAan88AH+/AACcf2QAZL9KAHF/RYBMP0IARP9Y/8O/fQA
BP2K/wD9wP1G/R/+Lv5H/Xz+Fv0B/tT8jP2A/CT9GvzP/OL8Nvwv/Xn8jf3v/G4Ddv2DAob+sQEd/ncCK/3IAq/8AQNA/OYDtvzu
AqX/ogHKANoAYwBUAfr/Zf/l/xcA7wAR/zABvv6HAFj+3P/5/ND/G/33/p//E/8O/67+yP8c/lgAiP0TARD+igCU/tz/Ff8gAjD/
kwKj/mwDF/+qAvgBPQIqAjICxgEdAqcBPgGwATcBcAI9AHACPgCsAVIARQGIAAUB6gDmAB4C4QB/AuwAsAIBAdYCJAHyAlcBCwPG
AaYDxgGmAzkDjQA5A40A1QOI/9UDiP85A278OQNu/LEBYP2xAWD9cAKZ/nACav1mAXf8MwG8/NkA8fx2AB7+xQCt/goBFv9dAWD/
vwFoAaIBZ/4DAgn+qwGi/3ACqgJwAgAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAABQAGAAAABgAHAAAABwAIAAgACQAKAAgACgAL
AAgACwAMAAgADAANAAgADQAOAAgADgAPABAAEQASABAAEgATABQAAAAIAA8AEAATAA8AEwAVABYAFAAIAAgADwAVAAgAFQAWABcA
GAAZABcAGQAaABcAGgAbABcAGwAcABcAHAAdABcAHQAeABcAHgAfABcAHwAgACEAIgAjACEAIwAkACEAJAAlACEAJQAmACEAJgAn
ACgAKQAqACgAKgArACgAKwAsACwALQAuACwALgAvACwALwAwACwAMAAxACwAMQAyACwAMgAzADMANAA1ADMANQA2ADMANgA3ADMA
NwA4ADMAOAA5ADMAOQA6ADoAOwA8ADoAPAAoADoAKAAsADoALAAzAD0APgA/AD0APwBAAEEAQgBDAEEAQwBEAEEARABFAEEARQBG
AEEARgBHAEEARwBIAEEASABJAEEASQBKAEEASgBLAEsATABNAE0ATgBPAFAAUQBSAFAAUgBTAFQAVQBWAFQAVgBXAFQAVwBYAFkA
WgBbAFkAWwBcAFkAXABdAFkAXQBeAFkAXgBfAFkAXwBgAGEAQQBLAFMAVABYAFMAWABiAGMAWQBgAGMAYABkAEAAYQBLAEAASwBN
AFAAUwBiAFAAYgBjAFAAYwBkAFAAZABlAD0AQABNAD0ATQBPAE8AUABlAE8AZQA9AHVSAABGAEgAuwMD/cEDvAPLArwDygJR/b8C
O/2hAjD9dwE0/akBs/zJATT80wJB/CYDVPxnA3H8lAOZ/KkDvfyR/Tb8Zv4s/Wb+wf3I/yz9Zv42/Gb+d/zI/3f8yP88/KUAPPyl
AHX+8v3yAfL9pgHb/6YB2/8PAksAlwHqAFICRQDsAjP/zANT/swDgv3DAu78QQJQ/k4C5P70Apz/TgI//MwBkvx4Adb8FwEa/UYB
F/2q//L9XgDy/aoAoP+qAKD/XgD4/I/+7P14//D9x/+g/3j/dfwz/Ur89fyh/K/88Pxe/E397/yR/ZL9+P1JA6D/x/+5/Ln9yP/B
/cz9df7b/cn+gQDJ/oEAWgE5/VoB/wDnAv8AQ/7vAUP+7wHnAgAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAABQAGAAAABgAHAAAA
BwAIAAAACAAJAAAACQAKAAAACgALAAAACwAMAAAADAANAA4ADwAQABEADwAOAA4AEgATABQAFQAWABQAFgAXABgAGQAaABgAGgAb
ABsAHAAdABsAHQAeABsAHgAfABsAHwAgACEAIgAjACEAIwAkACUAIwAiACUAIgAmACcAKAApACkAKgArACkAKwAsACkALAAtAC4A
KwAqACoALwAwACoAMAAxADIAMAAvADMANAA1ADMANQA2ADMANgA3ADMANwA4ADgADgAQABEADgATABEAEwAUABEAFAAXADkAIQAk
ACYAJwApAC4AKgAxAC4AMQA6ADsAMwA4ADsAOAAQADwAEQAXADwAFwA9ACAAOQAkACAAJAAlAC8AOwAQAC8AEAA8AC8APAA9AC8A
PQA+ABsAIAAlADIALwA+ADIAPgA/ADIAPwBAABgAGwAlABgAJQAmABgAJgApADoAMgBAAEEAGAApAEEAKQAtAC4AOgBAAEAAQQAt
AEAALQAuAEIAQwBEAEIARABFAMWIAABMAEUA8f/C/ksAGv5/AM/99wBK/TsBD/3VAav8LAKB/IgCXPxXAyL8lgOO/OMD8PzmAi79
EQKP/cAC6v1qA1L+1wLC/r4Dwv6+A4H/egCB/3oAEgB8/xIAfP+B/0T8gf9E/ML+m/7C/nD9Uf4d/Af+Zvyx/aP8VP1Y/X39CP6z
/Qj+KP0b/Qv9QP01/KAAsfyVAH79+v5G/fr+Hv59/2v+Df6E/poCwv4jAWD+4QDC/iYCcv5yAQf+w/2wASP8DAFz/D4A7f3mAO39
5v/W/ub/1v7eA+393gPt/QwBuQMQArkD6ALlAegC5QHeA+cA3gPnAOgCKP/oAij/EALnABAC5wAYAVz/GAFc/0AAgwNAAIMDGAHl
ARgB5QEQAoX9AwPa/H4DSfzvAtr8fQJN/QwC5v2qAgAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAABQAGAAAABgAHAAAABwAIAAAA
CAAJAAkACgALAAkACwAMAAwADQAOAAwADgAPAA8AEAARAA8AEQASABIAEwAUABIAFAAVABUAFgAXABUAFwAYABkAGgAbABkAGwAc
ABkAHAAdABkAHQAeAB8AIAAhAB8AIQAiACIAIwAkACUAJgAAAAAACQAMAA8AEgAVACcAGQAeACcAHgAfAB8AIgAkAB8AJAAlABgA
JwAfABgAHwAlABgAJQAAABUAGAAAABUAAAAoACkAKgAAAA8AFQAoAA8AKAArAA8AKwAsACwAKQAAACwAAAAMACwADAAPAC0ALgAv
AC0ALwAwADAAMQAyADAAMgAzADMANAA1ADUALQAwADUAMAAzADYANwA4ADgAOQA6ADgAOgA7ADsAPAA9ADsAPQA+AD8AQABBAD8A
QQBCAEIAQwBEAEUANgA4AEUAOAA7AEUAOwA+AEUAPgA/AD8AQgBEAD8ARABFAEYARwBIAEYASABJAEYASQBKAEYASgBLAKFOAAAc
ABoAeQC4A3T/uAN0/ysCP/wrAj/8KwEo/SsBK/22/UX9L/1c/fn8ef3L/Mr9hvz+/W78fv5R/B7/SPw4Akj89AJO/HkDXfxaA1v9
MgJC/dv+Q/2A/lT9Wf5t/UD+kf0v/isBwQMrAcEDKwJ5ACsCL/7+/QAAAQACAAIAAwAEAAIABAAFAAUABgAHAAUABwAIAAUACAAJ
AAUACQAKAAUACgALAAUACwAMAAwADQAOAAwADgAPAAwADwAQAAwAEAARAAwAEQASAAwAEgATAAwAEwAUAAwAFAAVAAwAFQAWABcA
GAAZABcAGQAaABoAAAACABoAAgAFAAUADAAWAAUAFgAbAAUAGwAXAAUAFwAaADJrAABUAFQAWf2i//z7sP9W/Fr/ovz3/tD8H//Q
/D78t/2X/bf9wf7T/sH+0/6X/bf9Pvy3/bb8vP91/1MAEQAWAHgAfwAuAN0A0gAtAZUBpf+2/AEAI/yHAI38wADK/CIBS/2LARL+
twGO/s8B9/4MAhP+agJJ/fMCi/xpAyP8BAQC/bADRf0oA+D98wI1/qIC4/5uAo3/3AKVAacCUABtAxcArAMjAeIDWQI6A4MCFQN6
AnEBegKuAbcDqwDdA4gACQNVAD8CEwCJAcD/7QC3/gUC1f0FAoj9bgGb/DwA8v1YAGz+CQFw/6L/vP8s/VMCKABLApUBH/3SAAoA
cP2JAAn++/5YALoAWf5VAZUBTgEwAAYB/v41AZ7/aP0kAvn9EgMp/nQDMf28A/b8QwOs/M8CWPxkAv77CwLG/GEB6//pAi//ygNw
/lcDDf+NAoH/zAFPAE4CAAABAAIAAAACAAMAAAADAAQAAAAEAAUAAAAFAAYAAAAGAAcAAAAHAAgACQAGAAUABQAKAAsADAANAA4A
DgAPABAADgAQABEAEgATABQAEgAUABUAEgAVABYAEgAWABcAEgAXABgAEgAYABkAGQAaABsAGQAbABwAGQAcAB0AHQAeAB8AHQAf
ACAAHQAgACEAHQAhACIAHQAiACMAJAAlACYAJAAmACcAJAAnACgAJAAoACkAJAApACoAJAAqACsAKwAsAC0AKwAtAC4AKwAuAC8A
KwAvADAAKwAwADEAMQAyADMAMQAzADQANQABAAAANQAAADYANQA2ADcAOAAAAAgAOAAIAAkACQAFAAsAOQALABIAOQASABkAGQAd
ACMAGQAjADoAGQA6ADsAOwAkACsAPAA1ADcACQALADkACQA5AAwACQAMAA4APQA5ABkAGQA7ACsANAA8ADcAOAAJAA4APgA9ABkA
MQA0ADcAMQA3AD8AMQA/ADgAMQA4AA4AMQAOABEAQAA+ABkAKwAxABEAKwARAEEAKwBBAEIAQwBAABkAGQArAEIAGQBCAEQAGQBE
AEMARQBGAEcARQBHAEgARQBIAEkARQBJAEoARQBKAEsARQBLAEwARQBMAE0ATgBPAFAATgBQAFEATgBRAFIATgBSAFMAzH8AAE4A
RgB9AHv/fQArAIv/KwCd/1wApP+pAKX/oQN0/KEDdPzUAkT91AK7/HsCMv38AYn9fwE7/v0B6P1nAnr91AKi/p8A6v2hABL+NgAr
/sj/uf7M/xT/2f9Y//X/hf8eAIX/e//p/Hv/6fyi/jwBov78APf9sQBU/R8BOf32/jn9Vf9U/Sj/9v3f/qL+g/6i/ur9ev4p/tr9
Vf45/Ub8Of1G/F/8xwNf/McDOf2nATn9TwKF/skBov4yA6L+MgN7/77+1AK8/q0AaP6wATn86gCg/BoAj/79ABgCxwHq//0AWQAr
AEICEgFeA6EDHAChAxwA1ALAANQCSgCEAskABgIpAYwB1wEQAocBcAIcAdQCXQKfAKcBoQDPATYA5gHI/7sC1f/4Aub/KAMDAE0D
OgBcA4cAdwLUAnUCrgAAAAEAAgACAAMABAACAAQABQAFAAYABwAFAAcACAAIAAkACgAIAAoACwAIAAsADAAIAAwADQAIAA0ADgAP
ABAAEQAPABEAEgAPABIAEwAPABMAFAAPABQAFQAPABUAFgAXABgAGQAXABkAGgAbABwAHQAeAB8AIAAeACAAIQAeACEAIgAeACIA
IwAeACMAJAAeACQAJQAlACYAJwAlACcAKAAoACkAKgAqACsALAAsAC0ALgAsAC4AAAAFAAgADgAFAA4ALwAFAC8AMAAwAA8AFgAW
ABcAGgAaABsAHQAeACUAKAACAAUAMAACADAAFgACABYAGgAdAB4AKAAdACgAKgAdACoALAAAAAIAGgAaAB0ALAAaACwAAAAxADIA
MwAxADMANAA1ADYANwA1ADcAOAA5ADoAOwA5ADsAPAA8AD0APgA8AD4APwA8AD8AQAA8AEAAQQA8AEEAQgBDAEQARQBDAEUARgBD
AEYARwBDAEcASABDAEgASQBDAEkASgBDAEoASwA5ADwAQgA5AEIATAA5AEwATQBNAEMASwBNAEsAOQBxTgAANgA0AL4BSv26AbED
wACxA8IAXf3NAO/85wCe/BEBZvwtAVL8dgE5/L4CMvwaAz78PwNO/HsDgvymA9X8xANI/d4DNv5oA2H++QKh/uMCbP3VAj39tAIf
/dIBJf3xAR39gPxP/Gn9cf1p/br+TP9x/Wn9T/xp/ZL8TP+S/Ez/ZPxCAGT8QgCZ/9f+rgB9AK4AfQCPAdf+jwHX/qoCZAAJA63/
zgP2/poDG/5rAz38JgNn/MQChPxfAuH9hQLh/Y8BIvyPASL8rgDh/a4AgPyZ/0z/uv7h/Zn/1/6Z/wAAAQACAAAAAgADAAAAAwAE
AAAABAAFAAAABQAGAAAABgAHAAAABwAIAAgACQAKAAgACgALAAgACwAMAAgADAANAAgADQAOAA4ADwAQAA4AEAARAA4AEQASAA4A
EgATAA4AEwAUABUAAAAIAAgADgAUAAgAFAAWAAgAFgAVABcAGAAZABoAGAAXABcAGwAcAB0AHgAfAB0AHwAgACEAIgAjACEAIwAk
ACUAJgAnACUAJwAoACUAKAApACUAKQAqACUAKgArACUAKwAsACUALAAtACUALQAuAC4ALwAwAC4AMAAxADIAFwAZADIAGQAzABoA
FwAcABoAHAAdABoAHQAgACQAJQAuACQALgAxACQAMQA0ADQAMgAzADMAGgAgADMAIAA1ACEAJAA0ADQAMwA1ADQANQAhAHVTAAA/
AD0AgwAz/HcBPAF3AUkCugIYAHQCxgAWAnkBdwEz/HcB8ADHAToA+wGY/7oC6P+UAlL+vgFX/ugB1/3/AVb94gJi/SkDc/1kA5D9
gQOq/Z8D3v2uAyD+gwAuA7oCSQK0Al/+sgMuAwb/nAIzADoDZv/iA4b+YwOJ/e0C5/wXA+f8yv5O/LH+h/y3/Zb+M/56/ST95fzY
/EH9gPyP/R78EP5g/H7+qPzb/vf8J/9J/Wb/oP2X//v92P+2/uz/F//9/9j///80AhD/NAIP//f/+P4v/9T99v4b/lkASP6+/w3/
DADT/rsAeP55AdT9PgHU/R8C8f14/dT9CgFP/tL9AAABAAIAAwAEAAUAAwAFAAEAAAAGAAcACAAJAAoACwAMAA0ACwANAA4ACwAO
AA8ACwAPABAACwAQABEACwARABIACwASABMACwATABQAFQAAAAIAFQACABYAAQAAAAcAAQAHAAgAAQAIAAoAFwALABQAFwAUABgA
GAAVABYAGAAWAAMAAwABAAoACgAXABgACgAYAAMAGQAaABsAGQAbABwAGQAcAB0AHQAeAB8AHwAgACEAHwAhACIAIwAkACUAIwAl
ACYAIwAmACcAIwAnACgAIwAoACkAIwApACoAIwAqACsAIwArACwAIwAsAC0ALQAuAC8ALQAvADAALQAwADEALQAxADIALQAyADMA
LQAzADQANQA2ADcANQA3ADgANQA4ADkANQA5ADoAOwAZAB0AOwAdAB8APAAjAC0APQA1ADoAOgA7AB8APgA8AC0APQA6AB8AIgA+
AC0AIgAtADQANAA9AB8ANAAfACIAMZsAALYArgDw/qoCGv+qAkz/8gKS/6oCmP6qApj+KgLn/a0CBf2tApf8NAIe/NYBZ/wiAc78
eQEs/esBLP0GAeP9BgHj/foBRP54Abf+DwKe/iQCQv+XAUL/BQK5/gUCuf4XARoBFwEaAagBcAFDAbgBlAH5AfgB+QEGAbACBgGw
Ag0CBAOfAVgDSAHiA9IBZwMyAvMCqgKuA6oCrgNMA7ACTAOwAtkD+QHZA/kBTAM0AUwDNAGqAroBqgIaAesBGgEFAo4ABQKOAJcB
QgAkAi8BJAIvAaoCQgCqAkIA8gIWAfICFgF6A5L/egOp/8ADEv/XA9n+WwOa/gUDmv5OA+P9TgPj/dkDLP3ZAyz9TgNK/E4DSvyt
Apr+rQKa/uMCkv8kApL/lwF/AVICkv/yAkIAlwGa/Zf9mv3t/db87f3Y/Nr87vx//BH9V/xr/TX8/P0r/I3/LPzi/zn8CwBM/CsA
avxTAMv8lAB8/MYAJ/ymAXL8LAKw/NsCI/08A3/9igPo/ccCKP6EAtf9/wFx/ZMBOP3aAPb8UwDV/FkA9/wAAA79sf8y/Z7/4/x+
/8z8mv0Q/R//Rv0UAIr9kv8C/mQAAv5kAEn/4ADL/q0BKP9IAor/rALe//0BKgCrAez/RAG0/2QAWP9kAPz/s//8/7P/gP9y/6b/
L/9t/5T/JP+z/0H/2f6O/vL+of6W/uv+Tv62/oH+jv5+/UP/rf0Z//b9Uv+a/Zf/fv2E/379/P8s/fz/UP4/AC3+IACS/tj/1/4d
AKn+PwC2Aj8AtgJv/5UDb/+VA+0AVvztAFb8b//U/G//s/+O/tP9y/x+/Y7+ov3d/Cz9PwDU/AL+sf7E/Y//Af74AFD+ZgAf/q4A
1v3oAIb98QH7/X8CV/7SAp7+GQPr/mACMP8AAtz+hAGQ/pr+pP8H/v7/s/2//0j+YP+D/eL+2/2X/p7+If83/5/+kP/n/vD+af9y
//b/B/8XAAAAAQACAAMABAAFAAUABgAHAAUABwAIAAUACAAJAAkACgALAAkACwAMAAwADQAOAAwADgAPAA8AEAARAA8AEQASABMA
FAAVABMAFQAWABMAFgAXABgAGQAaABgAGgAbABsAHAAdABsAHQAeAB4AHwAgAB4AIAAhAB4AIQAiAB4AIgAjACMAJAAlACMAJQAm
ACYAJwAoACYAKAApACkAKgArACkAKwAsAC0ALgAvAC0ALwAwADEAMgAzADEAMwA0ADUANgA3ADUANwA4ADgAOQA6ADgAOgA7ADgA
OwA8ADwAPQA+AD4APwBAAD4AQABBAEEAQgBDAEEAQwBEAEEARABFAEUAAAACAAUACQAMAAUADAAPAAUADwASAAUAEgBGAEcAEwAX
ABsAHgAjABsAIwAmABsAJgApABsAKQAsABsALABIABsASAAtABsALQAwADQANQA4ADwAPgBBADwAQQBFADwARQACADwAAgBJAAMA
BQBGABgAGwAwADEANAA4ADgAPABJABcAGAAwABcAMABKAEoAMQA4AEoAOABJAEoASQADAEoAAwBGAEoARgBHAEoARwAXAEsATABN
AEsATQBOAEsATgBPAEsATwBQAEsAUABRAFEAUgBTAFEAUwBUAFEAVABVAFEAVQBWAFEAVgBXAFgAWQBaAFgAWgBbAFgAWwBcAFgA
XABdAFgAXQBeAF4AXwBgAF4AYABhAF4AYQBiAF4AYgBjAGQAZQBmAGQAZgBnAGQAZwBoAGQAaABpAGoAawBsAGoAbABtAG0AbgBv
AG8AcABxAG8AcQByAG8AcgBzAHMAdAB1AHMAdQB2AHMAdgB3AHcAeAB5AHcAeQB6AHoAewB8AHoAfAB9AHoAfQB+AH8AgACBAH8A
gQCCAH8AggCDAIQAhQCGAIQAhgCHAIQAhwCIAIgAiQCKAIsAjACNAIsAjQCOAIsAjgCPAJAAkQCSAJAAkgCTAJAAkwCUAJQAlQCW
AFgAXgBjAFgAYwBkAG8AcwB3AG8AdwB6AG8AegB+AG8AfgCXAIQAiACKAI8AkACUAFcAWABkAFcAZABpAFcAaQCYAG0AbwCXAG0A
lwB/AG0AfwCDAG0AgwCZAJkAhACKAIsAjwCUAFEAVwCYAFEAmACaAFEAmgBqAJsAiwCUAJsAlACWAJsAlgCcAEsAUQBqAIoAmwCc
AJ0ASwBqAJkAigCcAJkAnACeAJ4AnQBqAJ4AagBtAJ4AbQCZAJ8AoAChAJ8AoQCiAJ8AogCjAJ8AowCkAJ8ApAClAJ8ApQCmAKYA
pwCoAKYAqACpAKYAqQCfAKoAqwCsAKoArACtAK0ArgCvAK0ArwCwALAAsQCyALAAsgCzALAAswC0ALAAtAC1ALAAtQCqALAAqgCt
AJyfAAByAHkALQARAAEBawEBAdYBjf4RAI3+mQC3/JkAt/wyAN39MgDd/fj/WPz4/1j8gv/d/YL/3f1B/678Qf+u/Nr+jf7a/o3+
af/j/mn/4/4M/rz/DP68/2n/LQAM/gEBTv8BAen/GwIG/2ACsP/XAdL/qwFe/0YBov+L/gz+i/6b/rf8m/63/DL+3f0y/t399f1W
/PX9Vvx9/QEB7/1uAen+BQFc/nMBBv7XAZD+hALv/d39ff3d/TT9rvw0/a78zfyL/s38i/5i/S0AYv0tAAT9AQEE/QEBUf0IA1H9
wv8d/bz/Yv3j/mL99v7L/Br/hvxV/1j8qv87/GQALfy6Ai/8PwNH/HwDbPy1A8f81ANW/UkDgv3CAGwCQAEDA6cAbgODAGUD7v5l
Ax7/pAM7/tMD4f1jA2n98wLX/IYCLPwkAvz9bAJh/sgCBQDIArr/bAJ8/N4BwfyNAR79xgEe/dgA/v1tAf791gHj/m0B4/7YAOP+
EQC8/xEAvP/WAS0Aaf+EAp/+3f/z/OP+1gEBATv//f/k/C0A1gH5AdYBTQDa/NoCbAL5AWsBMAIy/pgC3PzaAtgAywLp/AEB2ADj
Avv8AQGGAIQC6f9JA4YAAAABAAIAAwAEAAUABQAGAAcACAAJAAoACAAKAAsADAANAA4ADAAOAA8ADAAPABAAEQASABMAEQATABQA
FQAWABcAGAAZABoAGAAaABsAGAAbABwAGAAcABYAHQAeAB8AHwAgACEAIgAjACQAIgAkACUAJgAnACgAJgAoACkAKgAlACQAKgAk
ACsALAAtAC4ALAAuAC8ALAAvADAAMQAyADMAMQAzADQAMQA0ADUANgA3ADgANgA4ADkANgA5ADoANgA6ADsANgA7ADwAPAA9AD4A
PAA+AD8APAA/AEAAPABAAEEAQQBCAEMARABFAEYARABGAEcARABHAEgASABJAEoASABKAEsASABLAEwASABMAE0ASABNAE4ASABO
AE8ASABPAFAASABQAFEAUgBPAE4AUgBOAFMAUwBUAFUAVQBWAFcAVQBXAFgAWQBXAFYAWQBWAFoAWgBbAFwAWgBcAF0AAwAFAAcA
AwAHAAgAAwAIAAsAAwALAAwAAwAMABAAAwAQABEAAwARABQAAwAUAF4AXwAYABYAHQAfACEAHQAhACIAHQAiACUAKwAsADAAKwAw
ADEAKwAxADUAYAA2ADwARABIAFEARABRAFIARABSAFMARABTAFUARABVAFgARABYAGEARABhAFkAWQBaAF0AAAADAF4AFQAdACUA
FQAlAGIAKgArADUAYwBgADwARABZAF0ARABdAGQARABkAAAARAAAAAIARAACAGUAAQAAAF4AAQBeABUAFgAVAGIAFgBiACYAFgAm
ACkAXwAqADUAZgBjADwAZgA8AEEAZwBEAGUAZwBlAGgAXwAWACkAXwApAGkAagBmAEEAawBnAGgAawBoAAEAbABqAEEAbQBrAAEA
bQABABUAbgBsAEEAbgBBAEMAbwBtABUAbwAVABcAbwAXAHAANQBuAEMANQBDAHEAcQBvAHAAXwA1AHEAXwBxAHAAcJQAAH0AewCW
ASb+SwIm/ksCpv5V/yj8HgAo/B4AdP19AHT9fQBD/DIBQ/wyAXT9lgF0/ZYBQ/xLAkP8SwJ0/a8C8vxRAu78eQKL/JACJPwFAy78
UwNV/HgDkvyEA+n8hANf/1X/X/8eACb+HgCm/n0Apv59ACb+MgEm/jIBpv6WAab+sgJ0/bICpv6yAib+Pf3Q/fj8Pv9l/Br/jvxb
/qL8qP2r/tn9A/8t/2j+Uf8i/vr99v75AaEALAJiAQgDLAIsAlP/ZAL+/t4CGP7cA2H93AMi/csBAPzTAVH8igGV/DQBovxAAaL8
/wBQ/f8AUP1oAFT8aABU/Jj/UP2Y/1D9Xf0z/C/9Z/xU/Bj/3fwH/6r9Gv6A/Rr+mP/0/pj/9P5oABr+aAAa/v8A1/7/ANf+ywHO
/ssB2/7aARv/gQFP/yMBx/9zAToAzwE6AHcBlAJ3AZQCzQF5AycBuAOUAQAE9wFkA1ECywLGAj8CTAPFAdoD7ADaA3f8TgLh/eYC
p/7LAdr80wIo/VoDT/5WAoz/YAIYANoCkABcAyn/pf+n/zMAp/+SAPf/MwB/AKX/fwAhASn/IQH3/5IAuACl/zoBMQA6AZIAjgEx
ABQCpf8UAiEBuAAhAY4BkgBPAqX/zwIxAM8CkgAlAzEArAOl/6wDIQFPAiEBJQOSAAAAAQACAAMABAAFAAYABwAIAAYACAAJAAoA
CwAMAAoADAANAA4ADwAQAA4AEAARAA4AEQASAA4AEgATAA4AEwAUAA4AFAAVAA4AFQAWABcAAwAYABcAGAAZABcAGQAaABoAGwAc
ABoAHAAdAB4AAAACABgAAwAFABgABQAGABgABgAJABgACQAKABgACgANABgADQAfAB8ADgAWABYAFwAaABYAGgAdABYAHQAeABYA
HgACABYAAgAgABYAIAAhACEAGAAfACEAHwAWACIAIwAkACIAJAAlACIAJQAmACcAKAApACcAKQAqACsALAAtAC4ALAArACsALwAw
ACsAMAAxACsAMQAyADMANAA1ADMANQA2ADMANgA3ADMANwA4ADMAOAA5ADoAOwA8ADoAPAA9AD4APwBAAD4AQABBAD4AQQBCAD4A
QwBCAD4AQwBEAEQARQBGAEQARgBHAEgASQBKAEgASgBLAEgASwBMAE0ATgBPAE0ATwBQAFAAUQBSAFAAUgBTAFMAVABVAFMAVQBW
AFMAVgBXAFMAVwBYAFMAWABZAFMAWQBaAFMAWgBbAFwANAAzAFwAMwBdAF4AMwA5AF4AOQA6AD0APgBEAD0ARABHAD0ARwBIAEwA
TQBQAEwAUABTAF8AXABdADoAPQBIADoASABMAGAAXwBdAF4AOgBMADIAYABdADIAXQBhADIAYQBeADIAXgBMACsAMgBMACsATABT
AGIAKwAtAC4AKwBTAC4AUwBbAGMAYgAtAC0ALgBbAC0AWwBkAC0AZABjAGUAZgBnAGgAZgBlAGgAZQBpAGgAaQBqAGsAZQBnAGsA
ZwBsAGwAaABqAGwAagBrAG0AbgBvAHAAbgBtAHAAbQBxAHAAcQByAHMAbQBvAHMAbwB0AHQAcAByAHQAcgBzAHUAdgB3AHgAdgB1
AHgAdQB5AHgAeQB6AHsAdQB3AHsAdwB8AHwAeAB6AHwAegB7AGuaAAC+ALgA1fy0/An9SP0c/aX9ovzJ/Yr8X/1v/BT9Kvy0/I/8
U/zj/cD8xP1s/ab9xf01/az9Wv0e/Wz9nfya/gL9Z/6M/UL+0f3Z/bD9C/5A/S3+2Py3/O/9g/2V/4P90v+D/fX+g/02/4P9WP6D
/Zn+C/5Y/lX/7/0+/0X93/7o/YH+vv27/mD95P4E/Tr/Mv0M/9H8dv7R/JD+jvyc/kf8RP9K/JD/ZPy9/5X83//4/N/+mf6+/5n+
vv/1/t/+9f7f/jb/s/82/7P/lf/f/pX/3/7S//L/0v/y/zsAN/07AHP9eQCk/b8A7P1WATX9oAES/VUB5PwQAWX8pADb/DsAt/w7
AAv+0v8L/jb/C/6Z/iX/7fwOAFj+C/6V/wv+9f7f/lj+QP+NABj/KwH0/nwBLf5SAVr+1ABu/l4ArQCwAFwAPwEpAIcBdP9KAbz/
2ADu/20AfQC+/KoATP24AKX9QADJ/RYAHf3b/778QABi/JABwPxqAWz9RwHF/dcArP0EASD9GAGf/EkC/fwSAoz97AHU/YQBsP24
AT392gHR/PMCOv2IAub9JwK6/WQCXf2QAgT9WQDv/SMBlf8jAdL/IwH1/iMBNv8jAVj+IwGZ/roBWP4OA+/9rgLY/CEC3vw9ApT8
SwJJ/BUDTPxIA1z8bQN1/JwDw/zAA3D91gNY/pACmf6VA5n+lQP1/pAC9f6QAjb/igM2/4oDlf+QApX/kALS/7QD0v+0AzsAWQA7
ALoB0v+6ATb/ugGZ/tYC6Py6AZX/ugH1/vQCNf2QAlj+Xf2RAVv+HgNb/lADW/6LAlv+wAJb/voBW/4vArb/+gGCApEB7AH+AHEB
iQHNAEgBHAHsAFcBkwC4AbsAyQFeALoCXwD/AnQANAOaAFsD2QB0AyIBmQP6AZ8ALwKSAi8CkgKLAp8AiwKfAMACkALAApACHgOf
AB4DnwBQA+QCUAPkArkDXf25A7b/UAO2/8ACtv8vAi8C/wC2/x4Dtv+LAkYCCQFaAiABnwD6AQAAAQACAAAAAgADAAAAAwAEAAAA
BAAFAAAABQAGAAAABgAHAAgACQAKAAgACgALAAgACwAMAAgADAANAA4ADwAQAA4AEAARAA4AEQASAA4AEgATABQAFQAWABQAFwAY
ABQAGQAaABsAGQAUABsAFAAcAB0AHgAfAB0AHwAgAB0AIAAhAB0AIQAiACMAJAAlACMAJQAmACMAJgAnACMAJwAoACMAKAApACMA
KQAqACsALAAtACsALQAuAC8AMAAxAC8AMQAyADMANAA1ADMANQA2ADYANwA4ADYAOAA5ADYAOQA6ADYAOgA7ADYAOwA8ADYAPAA9
ADYAPQA+AD4APwAUAD4AFAAWAD4AFgBAABUAFAAYABUAGABBABcAFAAaABcAGgBCAEIAGwAcAEMAIwAqAEMAKgBEADIAMwA2ADIA
NgA+ADIAPgBAADIAQABFAEUAFQBBAEYAFwBCAEYAQgAcACIAQwBEAC8AMgBFAC8ARQBBAC8AQQBGAB0AIgBEAC4ALwBGABwAHQBE
ABwARABHACsALgBGAEYAHABHAEYARwArAEgASQBKAEgASgBLAEgASwBMAEgATABNAE4ATwBQAE4AUABRAE4AUQBSAE4AUgBTAFQA
VQBWAFQAVgBXAFQAVwBYAFQAWABZAFQAWQBaAFsAXABdAFsAXQBeAFsAXgBfAFsAXwBgAGEAYgBjAGEAYwBkAGEAZABlAGEAZQBm
AGcAaABpAGcAaQBqAGcAagBrAGwAbQBuAGwAbwBwAGwAcQByAHMAcQBsAHMAbAB0AHUAdgB3AHUAdwB4AHUAeAB5AHUAeQB6AHUA
egB7AHUAewB8AHwAfQB+AH8AgACBAH8AgQCCAIMAhACFAIMAhQCGAIcAiACJAIcAiQCKAIoAbABuAIoAbgCLAG0AbABwAG0AcACM
AG8AbAByAG8AcgCNAI0AcwB0AI4AdQB8AI4AfAB+AIYAhwCKAIYAigCLAIYAiwCPAI8AbQCMAJAAbwCNAJAAjQB0AJEAjgB+AIMA
hgCPAIMAjwCMAIMAjACQAHQAkQB+AHQAfgCSAIIAgwCQAJAAdACSAJAAkgB/AJAAfwCCAJMAlACVAJMAlgCXAJMAmACZAJoAmACT
AJoAkwCbAJwAnQCeAJwAngCfAJwAnwCgAJwAoAChAJwAoQCiAJwAogCjAJwAowCkAJwApAClAJwApQCmAKYApwCoAKkAqgCrAKkA
qwCsAK0ArgCvAK0ArwCwALEAsgCzALEAswC0ALQAkwCVALQAlQC1AJQAkwCXAJQAlwC2AJYAkwCZAJYAmQC3ALgAnACmALEAtAC1
ALEAtQC5ALkAlAC2ALoAlgC3ALsAuACmALsApgCoALAAsQC5ALAAuQC2ALAAtgC6ALAAugC3ALAAtwCaALwAuwCoAK0AsACaAJsA
vACoAJsAqAC9AKwArQCaAJoAmwC9AJoAvQCpAJoAqQCsAFecAACTAJMAAv3Y/DP9Ff6P/Dj+e/yO/WD8GP03/LL8E/x5/Kz8I/zW
/GT88v01/d/9LP5Q/Rv+XP1G/Vb9hPzu/ZT8vf5K/Yn+MP4B/hn+K/5T/Tv+nfzM/rb8mAEK/jYCCv42Agj/lAIK/i0BCv4tAVP9
lAJT/ZQCJ/xNAyf8TQNT/d4DU/3eAwr+TQMK/k0DCP+/Awj/vwOy/00Dsv9NA0cAXAM/AKwDogDtA98APANDAZkCyAHBA8gBwQOL
AtgCiwKKA3gDwwLGA4cCRQM+AsgCwwKLAgoCiwIKAt0DMAHdAzABiwKDAIsC/wDSAr8ASgNiAMQDvP9qAwoA/AJGAIsChf+LAoX/
yAGtAMgBCwA8AVn/0gDb/0cAUf/B/lH/yAGL/sgBA//OAn3+KwNX/h4DwP0eA+r9wAMT/d0D3/wKA6T8ZgJU/McBQv3IAYH9XwL8
/V8CwP3IARP8ZQGH/A0Bh/x3/jv9eAA7/Q0BmP0NAZj9eAAv/ngAL/4NATv9Mv87/cf/mP3H/5j9Mv8v/jL/L/7H/5T+Mv8SAKj+
Hv93/gH/Vv4g/0X+s/4f/uz+l/0Q/xb9nv9L/U//KP6e/+/9wP8d/nv/7Pwx/778ZP+C/J7/I/waAHr8UQCu/LIAKP3cAG79IwEN
/kABZv59AZv/DAG0/3UAsP+UADQAEgBMAKUAvQAwAUoBMAEiAAoCIgAKAm0BoALPAEEDUACUAlAAlAKy/5gBsv+UAgj/lP4NAZT+
x/9/AFj+MQC2/b//JP2U/ngAPAAI/6X/eP+yAAj/AAABAAIAAAACAAMAAAADAAQAAAAEAAUAAAAFAAYAAAAGAAcAAAAHAAgACQAK
AAsACQALAAwACQAMAA0ACQANAA4ADwAQABEADwARABIADwASABMADwATABQAFQAWABcAGAAZABoAGAAaABsAGwAcAB0AGwAdAB4A
HgAfACAAHgAgACEAIgAjACQAIgAkACUAJgAnACgAKAApACoAKAAqACsAKwAsAC0AKwAtAC4ALgAvADAALgAwADEALgAxADIALgAy
ADMANAA1ADYANAA2ADcAOAA5ADoAOAA6ADsAOAA7ADwAOAA8AD0AOAA9AD4APgA/AEAAPgBAAEEAQgBDAEQARQBGAEcARwBIAEkA
RwBJAEoARwBKAEsASwBMAE0ASwBNAE4ASwBOAE8ASwBPAFAASwBQAFEASwBRAFIASwBSAFMAVABRAFAAVABQAFUAVABVAFYAVgBX
AFgAVgBYAFkAWgBbAFwAWgBcAF0AVwBeAF8AYABhAGIAYABiAGMAZABeAFcAZQBXAGYAZQBmAGcAZQBnAGgAaABpAGoAaABqAGsA
aABrAGwAaABsAG0AbQBuAG8AcABxAHIAcAByAHMAcABzAHQAcAB0AHUAcAB1AHYAcAB2AHcAcAB3AHgAcAB4AHkAeQB6AHsAeQB7
AHwAfAB9AH4AfgB/AIAAgACBAIIAgACCAIMAgwCEAIUAhQCGAIcAhwCIABUAhwAVABcAhwAXAIkAGAAbAB4AGAAeACEAGAAhACIA
GAAiACUAGAAlACYAJgAoACsAKwAuADMAKwAzADQAKwA0ADcAKwA3ADgAKwA4AD4AKwA+AEEAKwBBAEIARwBLAFMARwBTAFQARwBU
AFYARwBWAFkARwBZAFoARwBaAF0ARwBdAIoAWABXAF8AWABfAGAAWABgAGMAWABjAIsAjABlAGgAjABoAG0AjABtAG8AjABvAI0A
jgBwAHkAeQB8AH4AhQCHAIkAhQCJABgAhQAYACYAhQAmACsARQBHAIoARQCKAI8AjwBYAIsAjQCOAHkAgwCFACsAgwArAEIARQCP
AIsARQCLAGQARQBkAFcARQBXAGUARQBlAJAAjACNAHkAgACDAEIAgABCAEQAkQBFAJAAkQCQAJIAkgCMAHkAkgB5AH4AfgCAAEQA
fgBEAJEAfgCRAJIAaXAAAKQAmgDE/FT+LPyo/Pb8Q/xe/Yv9vf3k/gv9SP95AuX85gLl/OYCov7ZAOX81QBQ/SsAO/17AOf99P8H
/tEAB/7RAH//1f1//9X9B/6J/pj+if7u/hQA7v4UAJj+tf4H/iv+5f1T/nL9bP4H/Rb/N/3R/gf+vv8H/n3/Qv3I/y/9nP3u/ML9
OfzJAKT8yQBB/OkDQfzpA+X8sgPl/A4BPP8OAeX8lAHl/JQBov7PAaL+zwHl/D4C5fw+AqL+eQKi/rIDPP8lA6L+JQPl/AEBaACU
/WgAlP3E/wEBxP8+/R8Bnvx9ARf83ACf/IAAC/0hAJr91QC+Ax4AMgMjAZ0C4gDkAl4AMgJNAIACOAHLAzgBywPoAb4C6AG+AnMC
qgNzAqoDHQO+Ah0DvgLHAw4CxwMOAh0DNAEdAzQBcwIOAnMCDgLoARgB6AEYATgBvAE4AYEBPAAOATMANAF9/ywDvP9LA1//6QOp
/y/+RAEv/n4Dpv1+A6b98wJW/T0DxvyhAzf8CgOy/KoCE/1JAqb97wL9AK8A/QBzA3AAcwNwAEQBKQBEASkAlgFbAJYBWwDvASkA
7wEpADICVQAyAlUAigIpAIoCKQDLAlsAywJbACMDKQAjAykAfgPP/34Dz/8jA6P/IwOj/8sCz//LAs//igKn/4oCp/8yAs//MgLP
/+8Bo//vAaP/lgHP/5YBkP9EAZD/wwMO/8MDDv9EAcj+lgH7/pYB+/7vAcj+7wHI/jIC9P4yAvT+igLI/ooCyP7LAvv+ywL7/iMD
yP4jA8j+fgNu/n4Dbv4jA0L+IwNC/ssCbv7LAm7+igJG/ooCRv4yAm7+MgJu/u8BQv7vAUL+lgFu/pYBpv2vAM//RAFu/kQByP5E
AQAAAQACAAAAAgADAAAAAwAEAAAABAAFAAYABwAIAAkACgALAAsADAANAA0ADgAPABAAEQASABAAEgATABAAEwAUABUAEgARABUA
EQAWABYAFwAYABYAGAAZABYAGQAaABYAGgAbABwAHQAeAB4AHwAgAB4AIAAhACEAIgAjACEAIwAkACEAJAAlACYAJwAoACYAKAAp
ACYAKQAqACoAKwAsACoALAAtAC4ABgAIAA8AEAAUAA8AFAAVABUAFgAbABUAGwAcAC8AJgAqAC8AKgAtAC8ALQAuAC8ALgAIAC8A
CAAwAC8AMAAxAA0ADwAVAA0AFQAcAA0AHAAeACUALwAxAAsADQAeAAsAHgAhACEAJQAxACEAMQAJACEACQALADIAMwA0ADIANAA1
ADYANwA4ADYAOAA5ADYAOQA6ADYAOgA7ADwAPQA+ADwAPgA/ADwAPwBAAEEAQgBDAEEAQwBEAEEARABFAEUARgBHAEUARwBIAEgA
SQBKAEgASgBLAEsATABNAEsATQBOAE8AUABRAE8AUQBSAE8AUgBTAFMAVABVAFMAVQBWAFYAVwBYAFYAWAA8AFYAPABAAEAAQQBF
AEAARQBIAEAASABLAEAASwBOAEAATgBPAEAATwBTAEAAUwBWAFkAWgBbAFkAWwBcAFwAXQBeAFwAXgBfAFwAXwBgAFwAYABhAFwA
YQBiAGMAZABlAGMAZQBmAGMAZgBnAGgAaQBqAGgAagBrAGwAbQBuAGwAbgBvAHAAcQByAHAAcgBzAHMAdAB1AHMAdQB2AHYAdwB4
AHYAeAB5AHoAewB8AHoAfAB9AH4AfwCAAH4AgACBAIIAgwCEAIIAhACFAIYAhwCIAIYAiACJAIoAiwCMAIoAjACNAI4AjwCQAI4A
kACRAJEAkgCTAJEAkwCUAJQAlQCWAJQAlgCXAJgAmQCaAJgAmgCbAJwAnQCeAJwAngCfAFkAXABiAFkAYgCgAFkAoABjAHAAcwB2
AHAAdgB5AHAAeQB6AHAAegB9AHAAfQB+AHAAfgCBAHAAgQChAI4AkQCUAI4AlACXAI4AlwCYAI4AmACbAI4AmwCcAI4AnACfAI4A
nwCiAKIAWQBjAG8AcAChAI0AjgCiAGwAbwChAIoAjQCiAGsAbAChAIkAigCiAGgAawChAIYAiQCiAGcAaAChAKMAhgCiAKMAogBj
AGMAZwChAGMAoQCCAGMAggCFAGMAhQCjAJKeAAB0AHAAigMw/dkCDP4cAqr9sgLi/CQDJfzqA538Qf/L/kH/hP+b/oT/nP4W/a/+
qPzW/n38Gv9r/Kn/bPzp/4j8bwAj/MoAdPwmAdj8vQGw/fYAF/6ZAIT9HQDz/CwAXv3d/3j9mf+f/Yr/FP19/wr9TP8L/UH/Ev4V
AKH+pv8o/0H/Kv0E/tD+BP6E/2T9hP9k/Sz99/wU/TT9V/yK/rj8cf5q/QT+Uf0E/hv+df4b/nX+0P5v/k4A/v5OAP7+AgFW/04A
Mv1OAH/8dv9Q/Ff9Fvyj/K78Ovzo/Nr8Ff2z/Sr9kP4y/Zn//v65Af7+NwJv/jcCb/65ARL+uQES/jcChP03AoT9uQEy/T0CAAA9
AgAABQO2/gUDtv7dA+L93QPi/QUDf/wFAzL9AgGE/QIBhP1OABL+TgAS/gIBb/4CAXb8Zf4y/bkBVv8CAfb/mf/2/7kBmQD3/ngB
nAF4ASYCeAFMAHgB3ABlAkwAeAH3/ngBjP9lAvf+FwD3/hcALP7GAyz+xgP3/kID9/5CAyYCwgMmAsID8gJCA/ICQgPbA2UC2wNl
AvICeAHyAngB2wOZANsDmQDyAjAA8gIwACYCmQAmAmUC3ABlAoz/ZQImAmUCnAEAAAEAAgAAAAIAAwAAAAMABAAAAAQABQAGAAcA
CAAGAAgACQAGAAkACgAGAAoACwAGAAsADAAMAA0ADgAOAA8AEAAOABAAEQAOABEAEgASABMAFAASABQAFQAVABYAFwAVABcAGAAV
ABgAGQAVABkAGgAVABoAGwAcAB0AHgAcAB4ABgAcAAYADAAMAA4AEgAMABIAFQAMABUAGwAMABsAHwAMAB8AHAAgACEAIgAgACIA
IwAjACQAJQAjACUAJgAjACYAJwAjACcAKAAjACgAKQApACoAKwApACsAIAApACAAIwAsAC0ALgAvADAAMQAyADMANAAyADQANQAy
ADUANgAyADYANwAyADcAOAA5ADoAOwA5ADsAPAA9AD4APwA9AD8AQABBAEIAQwBBAEMARABBAEQARQBFAEYARwBIADEAMABIADAA
SQBIAEkASgBKAEsATABKAEwATQBOACwALgBPADIAOABBAEUARwBBAEcASAAxAE8AOABQAEEASABQAEgASgBQAEoATQBQAE0ATgBQ
AE4ALgBQAC4AUQAvADEAOAAvADgAUgAvAFIAUwBAAFAAUQBRAC8AUwBRAFMAOQBRADkAPABRADwAPQBRAD0AQABUAFUAVgBUAFcA
WABZAFcAVABUAFoAWwBcAF0AXgBcAF4AXwBfAGAAYQBiAGMAZABiAGQAZQBlAGYAZwBlAGcAaABpAGoAawBpAGsAbABsAG0AbgBs
AG4AbwBvAFQAVgBVAFQAWABVAFgAcABZAFQAWwBZAFsAcQBxAFwAXwBxAF8AYQBxAGEAYgBxAGIAZQBpAGwAbwBpAG8AVgBpAFYA
cgBzAFUAcABZAHEAZQBoAGkAcgBwAFkAZQBlAGgAcgBlAHIAcwBlAHMAcACfngAAmgCeAPv9zv77/YP/XP2D/1z9Hv3z/An9If1I
/IT+rPxr/l39+/1E/fv9Gv5t/hr+bf7O/tsBBf5uAgX+bgLm/rsCBf5+AQX+fgFC/bsCQv27Aij8dAMo/HQDQv3jA0L94wMF/nQD
Bf50A+b+0APm/tADnv90A57/dANXAGwDVwDyA+gAYQNGAdkCwgHGA8IBxgOCAgkDggKxA3MD8gLHA7QCQANpAr4C5wKCAkQCggJE
AtYDcgHWA3IBggLDAIICRgG8AgoBOAOyALgDCABrA1IA9QKGAIIC/v+CAv7/wgHSAMIB3v/uAN7/uAHv/rgB7/42AmD+NgJg/rgB
CP64AQj+NgJ5/TYCef24ASn9PALp/zwC6f8EA67+BAOu/twD2v3cA9r9BAN3/AQDd/x1/yn9TQAp/QEBef0BAXn9TQAI/k0ACP4B
AWD+AQFg/k0A7/5NAO/+AQE//00ASPxW/Q78ovyl/Dn81fy0/Ab9iv0f/XD+Kf2Y/4YAZAAGAeIAcgF5AXIBJQBEAiUARAJ1AbUC
2QA1A1cAuwJXALsCnv/OAZ7/0AGz/2cBzf/pAMj/CQFNAN7/pwA9ADEAVABAAOkAbP6LALz+Lv/E/i7/g/+M/oP/Lv8N/nj/O/7v
/8D9MgAc/gIA8PwPAEz9wv9m/X7/i/1y///8Yv/2/DH//vyP/uH8oP6Y/Mb+bvwI/178jf9e/L//bvzl/5X8LgAk/F4ASPzcAMz8
IgE5/XcB/P2zAeb+2wHm/mIATAEp/bgBbfxk/tb/2f6X/yf/tQAg/5kAs/27Aub+P/8BARUAZf8VASD/3v+Y/1QARv0AAAEAAgAA
AAIAAwADAAQABQADAAUABgADAAYABwADAAcACAADAAgACQAJAAoACwAJAAsAAAAJAAAAAwAMAA0ADgAPABAAEQAPABEAEgASABMA
FAASABQAFQAVABYAFwAVABcAGAAZABoAGwAZABsAHAAcAB0AHgAeAB8AIAAeACAAIQAhACIAIwAhACMAJAAkACUAJgAkACYAJwAk
ACcAKAAkACgAKQAqACsALAAqACwALQAuAC8AMAAuADAAMQAuADEAMgAuADIAMwAuADMANAA0ADUANgA0ADYANwA4ADkAOgA6ADsA
PAA6ADwAPQA+AD8AQAA+AEAAQQBCAEMARABCAEQARQBCAEUARgBGAEcASABJAEoASwBJAEsATABJAEwATQBNAE4ATwBNAE8AUABR
AFIAUwBRAFMAVABVAEsASgBWAFcAWABWAFgAWQBWAFkAWgBWAFoAWwBWAFsAXABdAF4AXwBfAGAAYQBfAGEAYgBiAGMAZABkAGUA
ZgBnAGgAaQBnAGkAagBqAGsAXQBsAG0AbgBvAHAAcQBxAHIAcwBxAHMAdABxAHQAdQBxAHUAdgBxAHYAdwB4AHkAegB4AHoAewB4
AHsAfAB4AHwAfQB+AHQAcwB+AHMAfwB+AH8AgAB+AIAAgQB+AIEAggB+AIIAgwB+AIMAhAB+AIQAhQCFAIYAhwCFAIcAiACFAIgA
iQCFAIkAigCFAIoAiwCMAAwADgAPABIAFQAPABUAGAAPABgAGQAPABkAHAAPABwAHgAhACQAKQAhACkAKgAhACoALQAhAC0ALgAh
AC4ANAAhADQANwAhADcAjQA4ADoAPQA4AD0APgA4AD4AQQA4AEEAjgBCAEYASABCAEgASQCPAFYAXABsAF0AXwCQAJEAcQCQAHEA
cACQAHAAkgBvAHEAdwBvAHcAkwB9AH4AhQCUAA8AHgCOAEIASQCOAEkATQCOAE0AUACOAFAAUQCOAFEAVACOAFQAlQBKAI8AXACW
AJAAkgCWAJIAlwB4AH0AhQAOAJQAHgA4AI4AlQA4AJUAVQBVAEoAXABVAFwAmABVAJgAbABuAJYAlwCZAHgAhQCZAIUAiwCNADgA
VQCNAFUAbACNAGwAXwBqAF0AbABqAGwAbgBqAG4AlwCTAJkAiwAhAI0AXwAhAF8AYgAhAGIAZABnAGoAlwBnAJcAbwBnAG8AkwBn
AJMAiwBnAIsAjABnAIwADgAeACEAZAAeAGQAZgBmAGcADgBmAA4AHgDznAAAYwBbADz+8fyX/sP9AP77/bf9W/2D/RP9Rf3Y/NT9
d/wC/qP8S//A/Db/5v2s/tr9uf4//bb+svwyAAL97//1/Wv/1P2S/1T9pv/c/A0BVv2sAAr+MgDg/WgAfv2LACH9MP4j/g7/8gAO
/zMBDv83AA7/fADqAPX8SgD9/GoArvx6AFr8SAFc/JgBcvzSAab88QEC/QUCqP0TAqr+Dv/r/vQB6/70AXH/Dv9x/04ABwLYAQcC
2AGaAgT+mgIE/gcCYv8HAjD+twG3ADMBtwB8ABUBCv0kALcBVP+3AbcA8gAtAVn9PQEj/g7/qv6XAbcBtwA3AA7/sv+XAbL/N/wq
/Qj81fx1/Jj81fxN/An9qfxb/XX9lP1T/sX9qf/V/eoACQLfAhQCqP8uAk/+RAK9/WECP/2GAtn8tQKN/O4CXfwzA038hQNk/K0D
jfzLA8v84gMd/fgDw/1wA4j+ZAO0/VIDY/2B/OH91v3fAjkDcf0nA6L9BAPT/rP8pv74AmwB/gKzA+b8swPR/HD/5PyWAAAAAQAC
AAAAAgADAAAAAwAEAAAABAAFAAAABQAGAAAABgAHAAgACQAKAAgACgALAAgACwAMAA0ADgAPAA0ADwAQAA0AEAARABIAEwAUABIA
FAAVABIAFQAWABcAGAAZABcAGgAbABwAHQAeABwAHgAfABwAHwAgABwAIAAhABwAIQAiABwAIgAjACMAJAAlACYAJwAoACYAKAAp
ACoAKwAsACoALAAtAC0ALgAvADAAFwAZADAAGQAxABgAFwAbABgAGwAyADMAHAAjADMAIwAlADQAKgAtADQALQAvADQALwA1ADUA
MAAxADYAGAAyADcAMwAlADQANQAxADgANwAlADgAJQA5ADoANAAxADoAMQA2ADoANgAyADoAMgA7ABcAOAA5ABcAOQAmABcAJgAp
ABcAKQA8AD0AOgA7AD0AOwAaABoAFwA8ABoAPAA9AD4APwBAAD4AQABBAD4AQQBCAD4AQgBDAD4AQwBEAD4ARABFAD4ARQBGAEcA
SABJAEcASQBKAEcASgBLAEcASwBMAEcATABNAEcATQBOAEcATgBPAE8AUABRAE8AUQBSAE8AUgBTAE8AUwBUAFQAVQBWAFQAVgBX
AFgAPgBGAFgARgBZAE8AVABXAE8AVwBaAE8AWgBbAE8AWwBcAF0AWABZAEcATwBcAEcAXABeAEcAXgBfAEcAXwBgAGEAXQBZAFkA
RwBgAFkAYABiAFkAYgBhAPBRAABKAEoAdP9x/iD+cf4g/r79dP++/XT/WP2W/Vj9lv2S/EUCkvxFAlj9ZABY/WQAvv3AAb79wAFx
/mQAcf5kANT+6AHU/ugBiv/0/Yr/9P3U/nT/1P4p/tr/Bf9lAQX/vwEF/3YABf/SANEAdgC2Adr/tgFbAlsAWwKKAMQCsf/dAggC
3QITAq7/LAJa/kECyf1eAk39gwLo/LICnfzrAm78MANe/IIDdPyqA538yAPa/N8DLP31A8/9awOV/mADwf1LA239Ovwq/Qv81fx3
/Jj82PxN/Az9qfxe/XX9mP1T/sj9qf/Y/eoAKf5bAtEAvwHRANIANgN9/RcD+/0DA97+hPzh/dn93QJf/1sC0QBlAfoCDQD+ArMD
6fyzA7b8pv57/90C1Pxw/+f8lgAAAAEAAgAAAAIAAwAEAAUABgAEAAYABwAHAAgACQAKAAsADAAKAAwADQAOAA8AEAAOABAAEQAR
ABIAEwAEAAcACQAEAAkACgAEAAoADQAEAA0ADgAOABEAEwAOABMAAAAOAAAAAwAOAAMABAAUABUAFgAUABcAGAAZABcAFAAZABQA
GgAZABoAGwAcAB0AHgAfACAAIQAfACEAIgAfACIAIwAfACMAJAAfACQAJQAfACUAJgAfACYAJwAnACgAKQAnACkAKgAnACoAKwAn
ACsALAAsAC0ALgAsAC4ALwAwADEAMgAwADIAMwAwADMANAAwADQANQAwADUANgAwADYANwAwADcAOAA5ABQAFgA5ABYAOgAVABQA
GAAVABgAOwA7ABkAGwAnACwALwAnAC8APAAnADwAPQAnAD0APgA/ADAAOAA/ADgAQABBADkAOgBCABUAOwBCADsAGwAfACcAPgAf
AD4AQwAfAEMARAAfAEQARQBGAD8AQABHAEEAOgA6AEIAGwA6ABsAHAA6ABwAHgAeAB8ARQBIAEYAQABHADoAHgBHAB4ARQBJAEgA
QABAAEcARQBAAEUASQBVmQAAlQCbAPMALf2VAFT9kf9U/dL/Ff2h/gD9sv3w/L784/zV/EH8OQCE/DkAzvzSAIj8hAFW/FACNvw1
AyT8aAOE/KkD2/xUAun8QgN2/YkC1/1SAqr9UgLs/nIDoP7dA0z/LANu/3oCnP/LAdj/JgEjAFUBXAB0AZwAkwEwAdIAMAG/ANAA
iACBAEoArwA0AK8AWwADAXgAdwGCAHUCJAEyApsAJwKmAMABJAHJATwBfAFrAVwB2gFLAR8DSwFgA1cBiwNyAZ4DjwGtA80BKAPz
ARgDvQH4ArAB0gHYAaYC5gGcAk0C0AE+AsYCdQKoAhYCTgMEAp4D4AIYA/MC6wHxAusBKANZAygDWQObA+sBmwPrAdwDFwHcAxcB
8QKF//8ANv+vAGX/kAD3/kQAHv+xAD3/dQGQ/bABl/+wAZf/NgIy/DYCMvywAcL8sAFo/MsAKf2tAEf98ABW/vAA8P1/AGb9hwCD
/TwAkv3u/1r+7v9L/YX/af+4//P/GgCCALj/I/w3/+3+cv/t/kj/AAFI/wABcv8d/hT/gfyS/rL97P6h/mX+of6g/msBoP6h/sb9
of4F/qH+VP1jAQ39JAF1AvYBsQHcAbkB0gHPAdABdQLJ//ECsv9WAXn9dQEe/oUA3QEU/2sBZf5rAQX+1gFU/T7+qQBrAcb9yP/O
AaECfACeAisB4QErAegBQgAEAggAPQLp/x4D3/91A+//lAMFAKsDJwDGA5YAKwPPACQDkgAVA3UArAJzAJD8ZgJP/eICT/00A4D+
4gJJ/2YCSf+uA5D8rgOA/jQDAAABAAIAAAACAAMAAwAEAAUABQAGAAcABQAHAAgABQAIAAkACQAKAAsACQALAAwACQAMAA0ACQAN
AA4ACQAOAA8ACQAPABAAEAARABIAEAASABMAFAAVABYAFAAWABcAFAAXABgAFAAYABkAFAAZABoAGgAbABwAGgAcAB0AGgAdAB4A
GgAeAB8AGgAfACAAIAAhACIAIgAjACQAIgAkACUAJgAnACgAJgAoACkAJgApACoAJgAqACsAJgArACwALAAtAC4ALAAuAC8ALAAv
ADAALAAwADEAMQAyADMAMQAzADQANQA2ADcANQA3ADgAOQA6ADsAOQA7ADwAOQA8AD0AOQA9AD4APwBAAEEAPwBBAEIAQgBDAEQA
QgBEAEUARgBHAEgASQBKAEsATABNAE4ATABOAE8ATwBQAFEAUQBSAFMAUQBTAFQAUQBUAFUAVgBXAFgAVgBYAFkAVgBZAFoAWgBb
AFwAWgBcAF0AXgBcAFsAXgBbAF8AYABhAGIAYABiAGMAZABfAGUAZABlAGYAZABmAAUAZAAFAGcAZABnAGgAZABoAGkABQBqAGsA
BQAEAGwAbQAAAAMAbQADAAUAbQAFAAkAbQAJABAAFAAaACAAFAAgACIAbgAmACwALAAxADQALAA0AG8ALABvAHAALABwAHEAcgA5
AD4AcgA+AD8AcgA/AEIAcgBCAEUAcgBFAHMAdABGAEgAdQBMAE8AdQBPAFEAdQBRAFUAdgBWAFoAXwBkAGAAdwBkAGkAdwBpAHgA
ZwAFAGsAZwBrAHkAagAFAGwAagBsAHoAegBtABAAegAQABMAegATABQAbgAsAHEAbgBxADUAbgA1ADgAbgA4AHIAbgByAHMASwB1
AFUASwBVAHsASwB7AHYASwB2AFoAXgBfAGAAXgBgAGMAXgBjAHcAeABnAHkAfABqAHoAfAB6ABQAJQBuAHMAJQBzAH0AJQB9AHQA
JQB0AEgASQBLAFoASQBaAF0AXQBeAHcAdwB4AHkAdwB5AHwAdwB8ABQAdwAUACIAIgAlAEgAIgBIAEkAIgBJAF0AIgBdAHcAfgB/
AIAAfgCAAIEAfgCBAIIAfgCCAIMAfgCDAIQAhACFAIYAhACGAIcAhACHAIgAhACIAIkAhACJAIoAhACKAIsAhACLAIwAhACMAH4A
jQCOAI8AkACOAI0AkACNAJEAkACRAJIAkwCNAI8AkwCPAJQAlACQAJIAlACSAJMALpkAAHsAgQDnAGv9hwCl/Zb/pf32/0D9vf0S
/cb8//zf/EL8YACW/F0A9fz1AKf8owFr/GYCQPw+AyX8cwOF/LYD2vzjAun8IwIG/ToDvv2MAiz+YAIE/mACgv9tAzL/4gPp//IC
HgAGAm0AwALVAFoDUgHFApEBeAJWARkCHwFAAcgA6AD6AGsBLAHtAWoBZAK1AccCCQJCAkICCAIUApwB1QEhAZ8BeQBnAdEABgFX
AF0Bjv9dAev+5QAa/ncAK/0aAF3/UAD7/78AngBQACz81P/o/g0A6P7O/w4Bzv8OARMAHQKb/zv+m//l/Zf/k/wo/739iP+r/tr+
q/4X/3ABF/+r/ij+q/5r/lkBPP2r/iX9cAHa/nABa/6r/qX97gGl/XABKP4e/AsCif0TApj9HgIv/qgBnPyAAQD9twHr/AQBNfzQ
AHH8ggCg/DAAl/2HAHz+BAEB/2wBPf+oAaP/LALM/3YCSv+1Ain/rQIt/q0CzP/sApr/2wL9/zsC7ACzAlUB+wKpAUgDBgL4AnQC
rQJgAzkCzQPhAk4DDQPTAkYDYQKLA/0B2wNLAdsD0ABwA+T/9ALk/5QDY/yUA2P87AJ8/ewC2vxtArP+HgKY/U4BX/7sAkQB+wHx
AWcCKQKaAqcBzgIZAXQCIAAYAoUArAEAAAEAAgAAAAIAAwAEAAUABgAEAAYABwAEAAcACAAIAAkACgAIAAoACwAIAAsADAAIAAwA
DQAIAA0ADgAIAA4ADwAIAA8AEAAIABAAEQARABIAEwAUABUAFgAUABYAFwAUABcAGAAYABkAGgAYABoAGwAYABsAHAAYABwAHQAY
AB0AHgAfACAAIQAfACEAIgAfACIAIwAfACMAJAAfACQAJQAfACUAJgAfACYAJwAfACcAKAAfACgAKQApACoAKwApACsALAApACwA
LQApAC0ALgAuAC8AMAAxAC8ALgAxAC4AMgAzADQANQAzADUANgA3ADgAOQA5ADIAOgA5ADoAOwA5ADsABAA5AAQAPAA5ADwAPQA5
AD0APgAEAD8AQABBAAAAAwBBAAMAQgBBAEIABABBAAQACABBAAgAEQATABQAGAAeAB8AKQApAC4AMAApADAAMQAyADkAMwA3ADkA
PgA3AD4AQwA8AAQAQAA8AEAARAAEAEIARQBGAEEAEQBGABEAEwAeACkAMQAxADIAMwAxADMANgAxADYANwBDADwARAA/AAQARQA/
AEUARgA/AEYAEwAYAB4AMQAYADEANwA3AEMARAA3AEQARwBHAD8AEwATABgANwATADcARwBIAEkASgBLAEkASABIAEwATQBOAE8A
UABOAFAAUQBOAFEAUgBOAFIAUwBOAFMAVABOAFQAVQBOAFUAVgBWAFcAWABWAFgAWQBWAFkAWgBbAFwAXQBbAF0AXgBbAF4AXwBb
AF8AYABgAGEAYgBgAGIAYwBgAGMAZABgAGQAZQBgAGUAZgBgAGYAZwBgAGcAaABgAGgAaQBgAGkAagBgAGoAawBrAGwAbQBrAG0A
bgBrAG4AbwBwAEgASgBwAEoAcQBLAEgATQBLAE0AcgByAE4AVgBbAGAAawBvAHAAcQBLAHIAVgBzAFsAawBzAGsAbwBxAEsAVgBx
AFYAWgBaAHMAbwBaAG8AcQB0AHUAdgB0AHYAdwB0AHcAeAB0AHgAeQB0AHkAegBRmwAAiQCNANwCcv5iAmj/3AE6/wQC7P6OAeH+
8wDV/r4A0P7ZADX+PgJq/lMCL/7cAmX+0wIL/h8CCf5TAm794wJx/TIDfv2a/g3+t/6z/YP/5/2M/7X98v/h/dX/af6g//3+Qf/Z
/l3/aP/d/oX/RP75Ao3+yQOg/esDbv35Al/8+QJf/Kv/Gv2lARr9PgKm/T4Cpv2lAUL+pQFC/j4CGv1mABr9AQGm/QEBpv1mAEL+
ZgBC/gEB1/5mAN/8q/9g/Ar9Efyg/JH8Ffzy/JL8N/0b/XX97/2O/bn+1f2r/9f9LP3p/dT8+/2w/DL+e/xY/mj8vv5O/J7/Qfy+
AkL8TgNW/I8DdPzOA8P87wNC/ZADWv02A4D9WAOO/XcDqP2PA+n9kwMaAGIDdABiA2ACsgJgArICCAHJAAgByQBiATIBEAHFAXUB
LgIlAZ8CfwEwAtMBnwJTAhACfQK4ARsCRAFWAtkAAgJNAcIByQB1AckAYAIcAGACHAB0APv/GgD7/2X9rQBl/a0Ah/8fAYf/yQGH
/9wCHP7X/j4C1/4BAZj8fP2R/av/FAJ0ADoBGgDcAof/1/6lAcr8K/73ARoASQF0AJj/+QLc/NL+mP+r/5r+q/8hAzf9mv41/g8D
GP3hAv78lQL0/BT/+PzH/gn9o/4r/Zv+Tv21/jn+Jf9M/kD/2P5q/1n+U/+m/iECyQNNAckDTQE8A8j/PAPI/5QCsgOUArIDPAMh
AjwDAAABAAIAAAACAAMAAAADAAQAAAAEAAUAAAAFAAYABgAHAAgACAAJAAoACwAMAA0ACwANAA4ACwAOAA8AEAARABIAEgATABQA
EgAUABUAEgAVABYAFwAYABkAGgAbABwAGgAcAB0AHgAfACAAHgAgACEAHgAhACIAIgAjACQAIgAkACUAHwAmACcAKAApACoAKAAq
ACsALAAmAB8ALAAfAC0ALgAvADAALgAwADEALgAxADIALgAyADMALgAzADQANQA2ADcANQA3ADgANQA4ADkANQA5ADoANQA6ADsA
OwA8AD0AOwA9AD4AOwA+AD8AOwA/AEAAQABBAEIAQABCAEMAQwBEAEUAQwBFAEYAQwBGAEcASABJAEoASABKAEsASABLAEwATQBO
AE8ATwBQAFEATwBRAFIATwBSAFMATwBTAFQATwBUAFUATwBVAFYAVgBXAFgAWQBaAFsAWQBbAFwAXQBeAF8AXQBfAGAAXQBgAGEA
YQAFAAQAYQAEAGIAAAAGAAgAAAAIAAoAYwALAA8AHQAeACIAHQAiACUAHQAlAGQAIAAfACcAIAAnACgAIAAoACsAIAArAGUAZgAu
ADQAZgA0AGcAaABIAEwATwBWAFgATwBYAFkAaQBdAGEAaQBhAGIAaQBiAGoACgBjAA8AGgAdAGQAawAgAGUAbABmAGcAbQBoAEwA
TQBPAFkATQBZAFwAbgBpAGoAAAAKAA8AbwAaAGQAbwBkAGsAbwBrAGUAbwBlACwAcABsAGcATABNAFwATABcAG4AagAAAA8AcQBv
ACwALQBwAGcAbQBMAG4AbQBuAGoAcgBxACwALAAtAGcALABnADUARwBtAGoARwBqAA8AcgAsADUAQwBHAA8AQwAPAHMAdAByADUA
QABDAHMAQABzAHUAQAB1AHYAQAB2AHcAQAB3AHgAOwBAAHgAOwB4AHkAOwB5AHoAOwB6AHsANQA7AHsANQB7ABAAdAA1ABAAdAAQ
ABIAfAB0ABIAFwAZAHwAfQB8ABIAfAB9AH4AfwB9ABIAfwASABYAFwB8AH4AFwB+AIAAgAB/ABYAgAAWABcAgQCCAIMAgwCEAIUA
gwCFAIYAhgCHAIgAiACBAIMAiACDAIYARZsAAG8AbwC7/aUBdP6lAXT+MgJl/Kn/Kv1uACr9/QC7/f0Au/1uAHT+bgB0/v0ADv9u
AO78qf9l/DT9D/zI/Fz8dvyc/Bn8Bv2f/DD96Pxv/X79o/1e/rH95/61/an/B/6p/wf+cv0Q/gf9Lf64/EX+mfyK/mr87/5P/Hr/
Q/zvAkf8SgNZ/I0De/y8A7H83AP8/PEDYf2IA379JQOo/RUDVv0EAzL96QIa/agCCf2d/wf92/7f/fj+jf37/9D9DAB4/YgApv1i
AD/+JQDo/q//wv7X/07+f/9E/tX/dP8n/5T/9P4x/tv+qf/Z/6n/2f/3AmH+9wKp/scDrf3nA3j99wJl/PcCKv2lASr9MgK7/TIC
Dv/9AKL8qf0x/w79Bf8b/ev+L/3e/kz92/4v/g7/MgIO/6UB1/xc/uv8BP+IATQBOgA0AToAYAArAWAAwgCQ/0IA5v6hAAH+4QBN
/h4Bqf6IAX3/iAFw/WgCcP1oAq//0ALE/kUDCf6UA2b+7QO3/p8DDP9TA3T/0QJgALIDYACyAzQBaAI0AWgC9QGEA/UBhAPDAmgC
wwJoAroDiAG6A4gBwwJqAMMCagD1AYgB9QEAAAEAAgADAAQABQAGAAcACAAGAAgACQAKAAQAAwAKAAMACwAMAA0ADgAMAA4ADwAM
AA8AEAAMABAAEQAMABEAEgAMABIAEwAMABMAFAAMABQAFQAWABcAGAAWABgAGQAWABkAGgAWABoAGwAWABsAHAAcAB0AHgAcAB4A
HwAcAB8AIAAcACAAIQAcACEAIgAiACMAJAAiACQAJQAiACUAJgAiACYAJwAiACcAKAAiACgAKQAiACkAKgArACwALQAtAC4ALwAt
AC8AMAAtADAAMQAxADIAMwA0ADUANgA0ADYANwA4ADkAOgA7ADwAPQA7AD0APgA/AAMAQAA/AEAAQQA/AEEAQgBCAAAAAgBAAAMA
BQBAAAUABgBAAAYACQBAAAkAQwBEAAwAFQAcACIAKgAcACoARQAcAEUARgAcAEYARwAcAEcASAAtADEAMwAtADMANAAtADQANwAt
ADcASQA+AD8AQgA+AEIAAgA+AAIASgBLAEAAQwBMAEQAFQAWABwASAAWAEgAKwArAC0ASQA7AD4ASgBNAEwAFQAWACsASQAWAEkA
OAA6ADsASgA6AEoASwA6AEsAQwA6AEMACgALAE0AFQA4ADoACgAKAAsAFQAKABUAFgAKABYAOABOAE8AUABOAFAAUQBSAFMAVABS
AFQAVQBSAFUAVgBSAFYAVwBXAFgAWQBXAFkAWgBaAFsAXABaAFwAXQBaAF0AXgBaAF4AXwBaAF8AYABaAGAAYQBhAGIAYwBhAGMA
ZABlAGYAZwBlAGcAaABoAGkAagBoAGoAawBrAGwAbQBrAG0AbgBRAFIAVwBRAFcAWgBRAFoAYQBRAGEAZABRAGQAZQBRAGUAaABo
AGsAbgBoAG4ATgBoAE4AUQBNmwAAgACAAET++QKN/skDoP3rA279+QJf/PkCX/yr/xr9pQEa/T4Cpv0+Aqb9pQFC/qUBQv4+Ahr9
ZgAa/QEBpv0BAab9ZgBC/mYAQv4BAdf+ZgDf/Kv/YPwK/RH8oPyR/BX8xfxS/Bj91vxR/WL9df3v/Y79uf7V/av/1f1j/d39/fz7
/bD8E/6T/Fj+aPy+/k78Sv9D/PUCRvxOA1b8jwN0/M4Dw/zvA0L9jANb/TIDg/0iAzn9EAMZ/fQCBf2zAvb8Zf/0/Jr+C/61/rP9
g//n/Yz/tf3y/+H91f9p/qD//f5B/9n+Xf9o/93+hf/X/j4C1/4BAZj8fP2R/av/9f78/Mf+Cf2r/h39nv47/df+pQHK/Cv+mP/5
Atz80v6Y/6v/mv6r/5r+Nf61/jn+Jf9M/kD/2P5q/1n+U/+m/ncDx/2MAzL+jANgAwUAYAMFAFb9tABW/bQArALWAqwCvAIr/v8B
Lf4iAsz9NgJs/egCdP1BA4/91QJB/s0CMP7TAFkB0wDLAHkBywB5AVcA7gBXAPIAFf/9ANv+EwGy/jUBlv6HAYT+WAKD/pkCjf6K
AiD/oQEa/4kBI/+BAcj/owLI/6MCVwAIAlcACALLALQCywC0AlkBXAJZAcsCYAInAoQC4AFzAToCWQE0AVkBowF5AXcBOQJiAXkC
5ABaAggB1QEdAVkBAAABAAIAAAACAAMABAAFAAYABAAGAAcABAAHAAgACAAJAAoACAAKAAsABQAMAA0ADgAPABAADgAQABEAEgAM
AAUAEgAFABMAFAAVABYAFAAWABcAFAAXABgAFAAYABkAFAAZABoAFAAaABsAHAAdAB4AHAAeAB8AHAAfACAAHAAgACEAHAAhACIA
IgAjACQAIgAkACUAIgAlACYAIgAmACcAJwAoACkAJwApACoAJwAqACsAJwArACwAJwAsAC0AJwAtAC4AJwAuAC8AMAAxADIAMgAz
ADQAMgA0ADUAMgA1ADYANwA4ADkAAwAEAAgAAwAIAAsAAwALADoABgAFAA0ABgANAA4ABgAOABEABgARADsAPAAUABsAPAAbAD0A
IgAnAC8AIgAvAD4AIgA+AD8AIgA/AEAAIgBAAEEAAAADADoAQgAGADsAQwA8AD0AHAAiAEEAHABBADAARAAAADoARAA6AEIARABC
ADsARAA7ABIARQBDAD0ARgBEABIAEwBFAD0ARwBGABIAEgATAD0AEgA9ABwARwASABwASABHABwASAAcADAASAAwADIASQBIADIA
NwA5AEkASgBJADIASQBKAEsATABKADIATAAyADYANwBJAEsANwBLAE0ATQBMADYATQA2ADcATgBPAFAAUQBSAFMAUQBTAFQAUQBU
AFUAVgBXAFgAVgBYAFkAVgBZAFoAVgBaAFsAVgBbAE4AUABRAFUAUABVAFwAXQBWAE4ATgBQAFwATgBcAF0AXgBfAGAAYQBiAGMA
YQBjAGQAYQBkAGUAYQBlAGYAYQBmAGcAZwBoAGkAZwBpAGoAZwBqAGsAZwBrAGwAZwBsAG0AbQBuAG8AbQBvAHAAbQBwAHEAcQBy
AHMAcQBzAHQAcQB0AHUAdQB2AHcAdQB3AHgAeQB6AHsAeQB7AHwAeQB8AH0AeQB9AH4AeQB+AH8AfwBeAGAAYABhAGcAYABnAG0A
YABtAHEAcQB1AHgAcQB4AHkAcQB5AH8AcQB/AGAATpsAAIQAiQBs/1X+Iv9I/rX+Nf45/vkCi/7QA6D96wNj/fkCX/z5Al/8q/8a
/aUBGv0+Aqb9PgKm/aUBQv6lAUL+PgIa/WYAGv0BAab9AQGm/WYAQv5mAEL+AQHX/mYA3/yr/2D8Cv0R/KD8kfwV/MX8UvwY/db8
Uf1i/XX97/2O/bn+1f2r/9X9Y/3d/f38+/2w/BP+k/xY/mj8vv5O/Er/Q/z1Akb8TgNW/I8DdPzOA8P87wNC/YwDW/0yA4P9IgM5
/RADGf30AgX9swL2/GX/9Pya/g3+sf6v/YX/3/2M/7X98v/h/dX/af6g//3+QP/Z/l3/aP/d/oX/1/4+Atf+AQGY/Hz9kf2r//X+
/PzH/gn9q/4d/Z7+O/3X/qUByvwr/pj/+QLc/NL+mP+r/5r+q/+a/jP+zALy/7gC1QAjAtUAIwJkAFwCZABPAfv/PgHVALYA1QC2
AGQA6ABkAPT/cv2WAHL9lgD2/rwAt/7rABP/DgGF/0kBwP5zAQP/cwGL/QgCi/0IAv/+MAK8/mICHf+IApj/owIf/8kCvP71AgP/
8QI//mQCO/6DAuL9kgKH/fkCi/1KA5z9cAOx/YkD0P2eAyj+nwMSAiUCpwKwA6cCsANxA8//cQPP/6cCUwGnAvUCPv9zAUz/yAC0
/5YAK/9TARIC9P8SApYAVwFzAVcBJQISAggCKf8IAlcBOgKz//UCVwEAAAEAAgADAAQABQADAAUABgAHAAgACQAHAAkACgAHAAoA
CwALAAwADQALAA0ADgAIAA8AEAARABIAEwARABMAFAAVAA8ACAAVAAgAFgAXABgAGQAXABkAGgAXABoAGwAXABsAHAAXABwAHQAX
AB0AHgAfACAAIQAfACEAIgAfACIAIwAfACMAJAAfACQAJQAlACYAJwAlACcAKAAlACgAKQAlACkAKgAqACsALAAqACwALQAqAC0A
LgAqAC4ALwAqAC8AMAAqADAAMQAqADEAMgAzADQANQA1ADYANwA1ADcAOAA1ADgAOQA6ADsAPAAGAAcACwAGAAsADgAGAA4APQAJ
AAgAEAAJABAAEQAJABEAFAAJABQAPgA/ABcAHgA/AB4AQAAlACoAMgAlADIAQQAlAEEAQgAlAEIAQwAlAEMARAADAAYAPQBFAAkA
PgBGAD8AQAAfACUARAAfAEQAMwBHAAMAPQBHAD0ARQBHAEUAPgBHAD4AFQBIAEYAQABJAEcAFQAWAEgAQABKAEkAFQAVABYAQAAV
AEAAHwBKABUAHwBLAEoAHwBLAB8AMwBLADMANQACAEsANQA6ADwAAgA6AAIAAQAAAAIANQAAADUAOQA6AAAAOQBMAE0ATgBOAE8A
UABRAFIAUwBTAFQAVQBWAFcAWABYAFkAWgBYAFoAWwBbAFwAXQBdAF4AXwBdAF8AYABgAGEAYgBgAGIAYwBjAGQAZQBjAGUAZgBn
AGgAaQBnAGkAagBnAGoAawBnAGsAbABnAGwAbQBnAG0AbgBnAG4AbwBnAG8AcABxAHIAcwBxAHMAdAB0AHUAdgB3AEwATgB3AE4A
UAB4AFEAUwB4AFMAVQB4AFUAeQB6AFYAWAB6AFgAWwBmAGcAcABxAHQAdgBxAHYAewB8AFYAegB8AHoAfQB8AH0AfgB5AHoAWwB/
AHEAewB7AHwAfgB4AHkAWwB4AFsAXQB4AF0AYAB/AHsAfgB/AH4AeACAAHgAYACAAGAAYwB4AIAAgQCCAIAAYwB/AHgAgQB/AIEA
gwBQAIIAYwBQAGMAZgBwAH8AgwBwAIMAdwB3AFAAZgB3AGYAcACUhQAATQBJACr9Jvwi/v78Iv6U/iL+Jvwi/mP85gFj/OYBJvzo
Aib86AIp/yr9Kf/mAZT+5gH+/P8AKwAlASsAdgFhAL4BowDb/isATP+OAH/+CgGv/lwBKP55AfL9eQG+/S4BeP3sACT9swDE/IMA
P/0rAIv9KwAg/pwAzP4rAFL8KwBS/Gr/rgNq/64DKwC+AisAJQOKABYCGAE2Al4BmAF5AVIDeQFSAzACcAAwAnAAjgJ9/44Cff8w
ArX8MAK1/HkBff95AX3/KwBwACsAcAB5AdAAvQB5AJAAfQF5ARoB8wCOAisAVAEyAawDwwKsA3kD5AF5A+QB2gPqANoD6gB5Awn/
eQMJ/9oDD/7aAw/+eQNS/HkDUvzDAg/+wwIP/lECCf9RAgn/wwLqAMMC6gBLAuQBSwLkAcMCAAABAAIAAAADAAQABQAGAAcABQAH
AAgACQAAAAIACQACAAoAAQAAAAQAAQAEAAUACAAJAAoACAAKAAsACwABAAUACwAFAAgADAANAA4ADAAOAA8AEAARABIAEgATABQA
EgAUABUAEgAVABYAEgAWABcAEgAXABgAEgAYABkAEgAZABoAEgAaABsAEgAbABwAEgAcAB0AHQAeAB8AHQAfACAAIAAhACIAIgAj
ACQAJAAlACYAJgAnACgAJgAoACkAKQAqACsAKQArACwALAAtAC4ALAAuAC8ALwAwADEALwAxADIAMwA0AAwAMwAMAA8AEAASAB0A
EAAdACAAIgAkACYAJgApACwALAAvADIALAAyADUANgAzAA8ANwAQACAANwAgACIANwAiACYAJgAsADUAJgA1ADgAJgA4ADYAJgA2
AA8AJgAPADcAOQA6ADsAOwA8AD0AOwA9AD4APwBAAEEAPwBBAEIAQgBDAEQAQgBEAEUARQBGAEcARQBHAEgASQBKAEsASQBLAEwA
TAA5ADsATAA7AD4ATAA+AD8ATAA/AEIAQgBFAEgAQgBIAEkAQgBJAEwAh4UAAGsAaQDqAN7/+QEyAP8BQQAiAoz/Sv7e/0r+LP/c
ACz/QgHJ/n8BJP9iAVr9TwH1/cAA1v3AANj+lv7Y/pT+8P1X/gH9Ev6f/Gz+bPy+/jD89v57/DD/+vxO/4D9Wf8w/gEArv3E/6H9
8P/e/FMBSf31APz8igC6/CUBH/zJAZv8UQIw/ccCnvxWAyn8nQOP/PED6PycAx39TwNd/c0C+/0yAwf/dQNBAL0DQQC9AxEBOgIR
AWgCBQLTAR4C0wGTAqwDkwKsA24D0wFuA9MB4QPXAOED1wBuAxb/bgMW/+EDHv7hAx7+bgNQ/G4DUPyTAh7+kwIe/hoCFv8aAhb/
kwLXAJMC1wAaAowBGgIUAToAFAHSAXAA0gFwANoAEADaABAAKgJi/yoCYv/aAAX/2gAF/84Bav7OAWr+mQCv/dgAYv1RAP78xf+K
/ED/D/zQ/pr8If4R/ZD+Ef0p/PD9Kfzw/Zf/av5OAGr+OQAUATkA5AH7/Yf+i/0BADD+VgLv/lsBGAGjAkEAggKQ/1790AAG/pMB
Pv7jAWf9LAIo/dAB1vxyAXr8GQEZ/M4ApPwuAAAAAQACAAMAAQAAAAMAAAAEAAMABAAFAAMABQAGAAYABwAIAAkACgALAAwADQAO
AA8AEAARAA8AEQASAA8AEgATAA8AEwAUAA8AFAAVAA8AFQAWABcAGAAZABcAGQAaABsAHAAdABsAHQAeABsAHgAfAB8AIAAhAB8A
IQAiAB8AIgAjAB8AIwAkAB8AJAAlAB8AJQAmAB8AJgAnAB8AJwAoACgAKQAqACgAKgArACsALAAtAC4ALwAwAC4AMAAxADEAMgAz
ADEAMwA0ADUANgA3ADUANwA4ADgAOQA6ADgAOgA7ADsAPAA9ADsAPQA+AD8AQABBAEIAQwBEAEIARABFAEIARQBGAEYARwBIAEYA
SABJAEoASwBMAEoATABNAE0ATgBPAE0ATwBQAE0AUABRAE0AUQBSAE0AUgBTAE0AUwBUAFQAVQBWAFQAVgBXAFQAVwBYAFgAWQBa
AFoAAAACAAMABgAIAAMACABbAFwADwAWAF0AFwAaABoAGwAfAC4AMQA0AC4ANAA1AC4ANQA4ADgAOwA+ADgAPgA/AEIARgBJAEIA
SQBKAEIASgBNAE0AVABYAE0AWABaAF4AAwBbAA4AXAAWAC4AOAA/AC4APwBBAC4AQQBfAEIATQBaAEIAWgACAAwADgAWAAwAFgBd
AC0ALgBfAC0AXwBCAC0AQgACAAsADABdAAsAXQAaACsALQACACsAAgBgAAkACwAaAAkAGgAfACgAKwBgACgAYABhACgAYQBeACgA
XgBbAFsACQAfAFsAHwAoAGIAYwBkAGIAZABlAGIAZQBmAGIAZgBnAGIAZwBoAGIAaABpAGIAaQBqALhqAABsAGIA1QGa/cMDmv3D
A1n+5P5Z/uT+mv3gAJr92AD0/Oz/8PwWAI38MQAk/BsBLfxxAUP8oQFh/MABivzQAcD84AAG/Y4BV/8lAlf/JQLX/4wCV//E/lf/
xP6i/twDov7cA1f/XANX/2L/eQBi/1f/KQBX/ykA1/+OANf/jgBX/yUBV/8lAdf/jgHX/4wC1/9cA3kA1f4+AdX+JwIY/icCGP7c
AzP93AMz/ScCQfwnAkH8PgEi/T4BY/wO/w/8fP5+/Jz93vxO/jP9K/8z/Sj8GP4o/Bj+HACJ/i3/Af/d/xj+PgHx/H4AsPy+/wgB
cQEIAQYCOAAGAjkAWgFKAP4AdwDFAKsAsADyAKYA6AGlAFACtgB0As4AkALzALICbAFTAogBAgKwAfYBawHeAVQBEQFbASEBVAHV
AT8D1QHaA+AA2gPgAD8D8P4/A/D+8wFo//MBIf9yAcL+CgFu/5wAvv/2APv/YAEpAM8Bxv/3Acb/igLmAIoCowBNAiwB9wGYAZ0B
HQIYAoEBigLmAhICagLNAeYCNgFBA6UA8QMMAacDewFDA/MBxQPzAcUDPwPmAooCAAABAAIAAAACAAMAAwAEAAUABgAHAAgABgAI
AAkABgAJAAoABgAKAAsABgALAAwABgAMAA0ABgANAA4ABgAOAAAAAAADAAUAAAAFAA8AAAAPAAYAEAARABIAEwAUABUAEwAVABYA
FgAXABgAGQAaABsAGQAbABwAGQAcAB0AHQAeAB8AHQAfACAAIQAQABIAIgATABYAIgAWABgAIgAYACMAIgAjABkAGQAdACAAGQAg
ACEAGQAhABIAGQASACIAJAAlACYAJgAnACgAJgAoACkAKQAqACsAKQArACwALQAuAC8ALQAvADAALQAwADEAMQAyADMAMQAzADQA
NAA1ADYANAA2ADcANwAkACYANwAmACkANwApACwANwAsADgANwA4ADkANwA5AC0ANwAtADEANwAxADQAOgA7ADwAOgA8AD0AOgA9
AD4AOgA+AD8AOgA/AEAAOgBAAEEAQQBCAEMAQQBDAEQAQQBEAEUAQQBFAEYAQQBGAEcARwBIAEkARwBJAEoASwA6AEEAQQBHAEoA
QQBKAEwAQQBMAEsATQBOAE8ATQBPAFAAUQBSAFMAVABVAFYAVABWAFcAVABXAFgAVABYAFkAVABZAFoAVABaAFsAXABdAF4AXABe
AF8AXABfAGAAXABgAGEAYgBjAGQAYgBkAGUAYgBlAGYAYgBmAGcAYgBnAGgAYgBoAGkAYgBpAGoAUwBUAFsAawBiAGoAawBqAE0A
awBNAFAAawBQAFEAUQBTAFsAUQBbAFwAUQBcAGEAUQBhAGsArGoAAHEAaQCs/vf8TgDq/NAAN/1KAYz9Kv9i/EoA6PxqAJb8fAAl
/DwBK/x8AUL8twFs/PMBvPwUAi79EwK1/QQC/v3FAZP+kwHc/lQBIv8GAWX/iwGq/9MBqf41Asb9twII/SADovxbA3f8oAPY/PID
Lv2kA2D9XAOe/eMCOP7ZA+f+NQN8/48C1v5GAqr/3wOq/98DVAAG/1QABv+q/0EAqv+S/17/2v4f/17/l/5nAAr/p/9k/qH+CP4b
/339DgDk/f4Ab/5S/zH90wDi/JsA4P78/339CQHu/GkBqv+aANX9LgES/SABNP5AATr94v49AeL+JgIX/iYCF/7bAzL92wMy/SYC
QPwmAkD8PQEh/T0BYvwN/w78fP59/J/93fxR/jL9Lv8y/Sf8F/4n/Bf+qv+G/rD+AP9i/xf+0AAX/j0B8Px9AK/8vf8kADcBJACX
AKYClwCmAjcB4QJ6AeECygC+A8oAvgMkAhn/JAIZ/8oA6//KAOv/egG5AqIC0AOiAtADUgO5AlIDuQLbA98B2wPfAVID3wBSA98A
2wMIANsDCABSA/f+UgP3/qICCACiAggAPwLfAD8C3wCiAt8BogLfAT8CuQI/AgAAAQACAAAAAgADAAEAAAAEAAEABAAFAAEABQAG
AAYABwAIAAYACAAJAAYACQAKAAYACgALAAYACwAMAAwADQAOAAwADgAPAAwADwAQAAwAEAARAAwAEQASABMAFAAVABMAFQAWABMA
FgAXABMAFwAYABMAGAAZABkAGgAbABkAGwAcABkAHAAdAB0AHgAfAB0AHwAgACEAIgAjACEAIwAkACQAJQAmACcAKAApACcAKQAq
ACsALAAtACsALQAuACsALgAvADAAAAADADEAAQAGABMAGQAdABMAHQAgABMAIAAhABMAIQAkACYAJwAqACYAKgAyADIAKwAvADMA
MAADADQAMQAGADQABgAMADUAEwAkADUAJAAmACYAMgAvADYAMwADADcANAAMABIANQAmABIAJgAvABIALwA4ADgANgADADkANwAM
AAwAEgA4AAwAOAADAAwAAwA5ADoAOwA8ADwAPQA+ADwAPgA/AD8AQABBAD8AQQBCAEMARABFAEMARQBGAEMARgBHAEcASABJAEcA
SQBKAEoASwBMAEoATABNAE4AOgA8AE4APAA/AE4APwBCAE4AQgBPAE4ATwBQAE4AUABDAE4AQwBHAEcASgBNAEcATQBOAFEAUgBT
AFEAUwBUAFUAVgBXAFUAVwBYAFUAWABZAFkAWgBbAFkAWwBcAFkAXABVAF0AXgBfAF0AXwBgAGAAYQBiAGAAYgBjAGQAZQBmAGQA
ZgBnAGcAaABpAGcAaQBqAGoAawBsAGoAbABtAG4AbwBwAG4AcABdAG4AXQBgAG4AYABjAG4AYwBkAG4AZABnAGcAagBtAGcAbQBu
ACxnAAAoACgAdP+L/n8Ai/5/AFsAGgFm/88Bi/4r/ov+Cfwt/mv8yP3B/Fv9bP3W/Qv+av4L/ov9dP+L/XT/Jvx/ACb8fwCL/dwB
i/3cAX3+gQLi/TQDY/2PA9z99wNG/hwD1P5UAor/pQFcABYBQgGdA0IBnQNDAn8AQwJ/ANoDdP/aA3T/QwJd/EMCXfxCAd/+QgHg
/L/+2v5k/3T/VwCm/Xr/Uv5UAAAAAQACAAIAAwAEAAUABgAHAAUABwAIAAUACAAJAAUACQAKAAUACgALAAUACwAMAAwADQAOAAwA
DgAPAA8AEAARABEAEgATABEAEwAUABEAFAAVABEAFQAWABEAFgAXABEAFwAYABEAGAAZABkAGgAbABkAGwAcABwAHQAeABwAHgAf
AB8AIAAhAB8AIQAiACMABgAFACMABQAkACMAJAAlACUAAAACAAQABQAMAAQADAAPAAQADwARAAQAEQAZAAQAGQAcAAQAHAAfACYA
IwAlAAIABAAfAAIAHwAiAAIAIgAnACcAJgAlACcAJQACABFPAAAtACsAEP+FAxb+1QOu/e0CLf0TApv8TwH++6wAUPwnAJH8ov89
/WEAPf0w/Df+MPw3/tT94f4b/V7/nv3T/zj+QADi/qMAm/+jACv8mwEr/JsBx//3AQT/XgJQ/s0Crv1FAyX9nAOU/QIE8f1vA4f+
5gI//24CDwAKAu0AwwPtAMMD4QGbAeEBmwG+A6MAvgOjAOEBif7hAYn+7QBAAO0AN/7MAa3+pwLY/xAAW/9A/8/+h/43/vH9AAAB
AAIAAAACAAMAAAADAAQAAAAEAAUAAAAFAAYAAAAGAAcAAAAHAAgACAAJAAoACAAKAAsACwAMAA0ACwANAA4ACwAOAA8ACwAPABAA
EAARABIAEAASABMAEwAUABUAEwAVABYAEwAWABcAEwAXABgAEwAYABkAEwAZABoAEwAaABsAEwAbABwAEwAcAB0AHQAeAB8AHQAf
ACAAIAAhACIAIAAiACMAIwAkACUAIwAlACYAJwAoAAAAJwAAAAgAEAATAB0AEAAdACAAEAAgACMAEAAjACYAEAAmACkAEAApACoA
EAAqACsAEAArACwALAAnAAgALAAIAAsALAALABAAjnAAAGcAWwBjAM//dACDAGf/gwBR/6j/Jv/q/gP/lf7T/kf+lP4A/tf8Jv0r
/AD9d/yW/LD8JPzu/X78Rv6i/Nv+8/wa/yD9g/+C/fP/K/5CAJ/9cABi/d4A+fwfAcz8tQGB/AwCY/xGAyT8hQOm/NUDGv3OAj39
YAJZ/f8Bfv2qAar9mQAE/0X+wP3i/Yb9aP1T/WAB3v0hARr+vgCt/kn+1v6b/pr/zf3d/6X9df9q/RT/Hv3A/sD8fP57/QH+xP00
/hv+kP7WATf+4QKL/+cB2f+AASj/BgGD/l4ASQNtANwDZ//cA1H/DAMn/1oCBP8NAtX+xgGZ/ocBeP3vAEn8qQCR/EMAxfzX///9
KADn/pIAJf+8AIv/FwH4/7YBQwAzAXAA+gDaAJgAGAFuAKgBKQD7AQ4AJAPT/18DTQCrA7wAsQLbAEgC9gDrARcBlACJAkz+TgHs
/RsBUwFyARcBqwG4ADYCV/5QAqj+DAPg/U0Duf3sAoD9kgI3/UQC3PwGAo79gwHV/bQBKv4NAuUBvAHnAhQD+AFWA5QBpAIeAf0B
AAABAAIAAAACAAMAAAADAAQAAAAEAAUAAAAFAAYAAAAGAAcACAAJAAoACAAKAAsACAALAAwACAAMAA0ACAANAA4ACAAOAA8ACAAP
ABAAEQASABMAEQATABQAEQAUABUAEQAVABYAEQAWABcAEQAXABgAEQAYABkAGQAaABsAGQAbABwAGQAcAB0AGQAdAB4AHwAAAAcA
HwAHACAAHwAgACEAIgAIABAAIgAQABEAEQAZAB4AEQAeACMAEQAjACQAEQAkACUAEQAlAB8AEQAfACEAEQAhACIAJgAnACgAJgAo
ACkAJgApACoAJgAqACsAJgArACwAJgAsAC0AJgAtAC4AJgAuAC8AMAAxADIAMAAyADMAMAAzADQANQA2ADcANQA3ADgANQA4ADkA
NQA5ADoANQA6ADsANQA7ADwAPQA+AD8APQA/AEAAPQBAAEEAPQBBAEIAPQBCAEMAPQBDAEQAPQBEAEUARQBGAEcARQBHAEgARQBI
AEkARQBJAEoARQBKAEsARQBLAEwARQBMAE0ATQBOAE8ATQBPAFAATQBQAFEAUgA1ADwAUgA8AFMAVAA9AEUARQBNAFEARQBRAFUA
RQBVAFYARQBWAFcARQBXAFIARQBSAFMARQBTAFQAWABZAFoAWABaAFsAWABbAFwAWABcAF0AWABdAF4AWABeAF8AWABfAGAAWABg
AGEAYgBjAGQAYgBkAGUAYgBlAGYAN3UAADoAPADI/0cCxgBHAsYA1gJZ/SEAVf7wAFX+hgHI/4YByP/wAMYA8ADGAIYBQALwAJ7/
IQCH/47/zPyO/8z8rf41/63+gf17/XL8N/2//M389vxa/HT9evxN/sP8qf7s/EP/Sf2C/3396v/t/RMAKv5TAK3+zQE7/YMASv26
ANr81QBj/OQBYvxjAmz8ugKJ/PUCt/wWA+P8MwMj/VcDr/12A3v+jgOO/1n9pgNV/kcCVf7WAsj/1gJAAoYBSv7Q/RkCTv1HA6YD
QALWAkACRwLX/jb+OwJ4/UcDIQBTAr39pwAhAHsCrf6QAI7/AAABAAIAAwAEAAUABgAHAAgABgAIAAkACgAEAAMACgADAAsADAAN
AA4ADAAOAA8AEAARABIAEAASABMAEAATABQAEAAUABUAEAAVABYAEAAWABcAEAAXABgAEAAYABkAEAAZABoAEAAaABsAHAAdAB4A
HAAeAB8AHAAfACAAHAAgACEAHAAhACIAHAAiACMAHAAjACQAHAAkACUAJQAmACcAJQAnACgAKQADACoAKQAqACsAKQArACwALAAA
AAIAKgADAAUAKgAFAAYAKgAGAAkAKgAJAC0ALgAQABsALwAcACUAMAApACwAMAAsAAIAMAACADEAMAAxADIAMgAqAC0AMwAuABsA
NAAvACUANAAlACgANQAwADIANQAyAC0ANQAtAAoADwAzABsANgA0ACgANwA1AAoANwAKAAsANwALAAwANwAMAA8ANwAPABsAOAA2
ACgAOAAoADkAOQA3ABsAOQAbADgAfVkAAEIAQABWAY4BCQGOAQkBmgBL/5oAS/+r/wkBq//kAB793v8i/RQApvw5ACr85wAv/FYB
QPytAWP85QGb/PsB1vwEAiP9BQKr/9UDq//VA5oABQKaAAUCFAHiAgQCogMGA/4CggPMAnMDk/9zA5P/jAIkAowCwQEFAgUBLf04
/MT+Uf2F/7j9UQHv/Rz/Bv1Z/hb9nP6W/Cr9Mvzp/IT8jPzJ/CL8Of1w/J79yvz5/TD9Sf6k/bL+Pf0E/938m/+o/Tj/E/62/oX+
9/5G/yr/IQBP/xcBZ/8nAtL+QALo/TwCMv7FA0f93gP//DwCK/w8Aiv8UQHR/FEBiv1E/vL8ef1r/lEBQ/3X/Tr+IwAAAAEAAgAC
AAMABAACAAQABQAGAAcACAAGAAgACQAGAAkACgAGAAoACwAGAAsADAAGAAwADQAGAA0ADgAGAA4ADwAQABEAEgAQABIAEwAUABUA
FgAUABYAFwAUABcAGAAYABkAGgAYABoAGwAcAAAAAgAcAAIABQAcAAUAHQAdAAYADwAdAA8AEAAdABAAEwAdABMAFAAUABgAGwAU
ABsAHAAUABwAHQAeAB8AIAAhAB8AHgAeACIAIwAkACUAJgAkACYAJwAkACcAKAAkACgAKQAkACkAKgAkACoAKwAsAC0ALgAsAC4A
LwAsAC8AMAAwADEAMgAwADIAMwAwADMANAAwADQANQA2ADcAOAA2ADgAOQA5ADoAOwA5ADsAPAA8AB4AIAAhAB4AIwAhACMAPQA+
ACQAKwArACwAMAArADAANQA2ADkAPAA2ADwAIAA2ACAAPwBAAD4AKwA1ADYAPwA1AD8AQQA9AEAAKwArADUAQQArAEEAIQArACEA
PQDhTwAAKAAeAC7/KfwgAEP9IAAQ/iAAKfwgAHv8fAJ7/HwCMPx6AzD8egPU/i7/1P58AhD+fAJD/VUDAABQ/wAAUP87/1UDO/8y
/vQB9/6LAw7+1wOq/fgCL/0jAqT8ZAEQ/MMAWfxCAJT8wf9D/YgAQ/0t/DL+LfxQ/ywBUP9nAF0DZwBdAywB8ANfAqj+XwKo/pMB
8AOTATcDiQNv/4kDb//EAjcDxAIAAAEAAgAAAAMABAAFAAYABwAFAAcACAAJAAAAAgAJAAIACgABAAAABAABAAQABQAIAAkACgAI
AAoACwALAAEABQALAAUACAAMAA0ADgAMAA4ADwAQABEAEgAQABIAEwAQABMAFAAQABQAFQAQABUAFgAQABYAFwAQABcAGAAQABgA
GQAQABkAGgAQABoAGwAcAB0AHgAcAB4AHwAgACEAIgAgACIAIwAkACUAJgAkACYAJwALZwAAQwBJAKMAnACTAdgBkwHMAsQC2AGQ
AEb/jQECAJMB/ADEAgIAdQCU/tb/+fzn/3D95/+xAwr9sQMK/WoA8f3YAfH9zAL+/swC/v7YAfj8Ev/v/QIA8f38AP7+AgDe/GL+
cvwa/Un80fy0/Jf8FP1T/E39uvyO/Wb9vP0g/uD9If/a/lr9I/5e/U/+7/xp/n38RP+N/JH/qfy//8/8KwCV/I0AT/zpAO78LQGg
/VwBXv56ASH/hQJd/b0BYP3rAeb8BwJo/M4CcfxFA4/8agOk/JIDzPyqAwP9tQNJ/aQAsQPEAswCxAL8AP7+/ACz/Lj9+v5q/a4C
YP23A7EDvgJq/f7+If/EAiH/RwDn/QIARP0AAAEAAgADAAEAAAAAAAQABQAAAAUABgAHAAUABAAHAAQACAAJAAoACwAMAA0ADgAM
AA4ADwAMAA8AEAARAA4ADQANABIAEwANABMAFAAVABMAEgAVABIAFgAXABgAGQAXABkAGgAXABoAGwAXABsAHAAXABwAHQAXAB0A
HgAfACAAIQAfACEAIgAfACIAIwAfACMAJAAfACQAJQAfACUAJgAmACcAKAAmACgAKQAmACkAKgAmACoAKwAsAC0ALgAsAC4ALwAs
AC8AMAAsADAAMQAsADEAMgAsADIAMwAsADMANAAsADQANQA2AAAAAgA2AAIANwADAAAABgADAAYAOAALAAwAEAALABAAEQARAA0A
FAARABQAOQA6ABcAHgA7AB8AJgA8ACwANQA9ADYANwA9ADcAAwA9AAMAOAA9ADgABwAJAAsAEQAJABEAOQAJADkAFQAWADoAHgA+
ADwANQA+ADUAPQAVABYAHgAVAB4APwBAAD4APQBAAD0ABwAJABUAPwAJAD8AOwAJADsAJgAJACYAKwArAEAABwArAAcACAArAAgA
QQArAEEAQgArAEIACQB2ZgAALAAyAIr8Tfx3/a7+d/0w/3f9ZP13/fP9vf5k/Xf9Tfx3/Y78vf6O/L3+V/y0/1f8tP8IAIr8CAC9
/jD/vf7z/b3+rv43AE38KAGu/igBMP8oAWT9KAHz/XoCZP0oAU38KAGO/HoCjvx6Alf8dgNX/HYDCAA3AAgAegIw/3oC8/16Aq7+
nf1nAJD+bgKQ/uUCkP43AZD+rgFUATcBVAJnAFQCswOd/bMDVAHlAlQBrgFUAW4CAAABAAIAAAADAAQABQADAAAAAAAGAAcACAAJ
AAoACAAKAAsADAAAAAIADAACAA0AAQAAAAQAAQAEAA4ABQAAAAcABQAHAAgABQAIAAsACwAMAA0ACwANAA8ADwABAA4ADgAFAAsA
DgALAA8AEAARABIAEAATABQAFQATABAAEAAWABcAGAAZABoAGAAaABsAHAAQABIAHAASAB0AEQAQABQAEQAUAB4AFQAQABcAFQAX
ABgAFQAYABsAGwAcAB0AGwAdAB8AHwARAB4AHgAVABsAHgAbAB8AIAAhACIAIAAjACQAJQAjACAAJQAgACYAJQAmACcAKAAgACIA
KAAiACkAIQAgACQAIQAkACoAKgAlACcAJwAoACkAJwApACsAKwAhACoAKwAqACcAX48AAIQAigCh/Yj+cf6I/nH+wf55/Hn9MP3k
/TD9H/6h/R/+of3k/XH+5P1x/h/+6f7k/aH9ef2h/Tr9Jfw6/SX8rvyh/a78of0l/HH+Jfxx/q78zv+u/M7/Ov1x/jr9cf5n/8n/
Z//J/+3/cf7t/3H+MgCh/TIAof3t/1z87f9c/Gf/of1n/3n8LP8w/Yj+MP3B/qH9wf7p/h/+cf55/aH9LP/p/sH+6f6I/qb/ef2m
/yz/cf4s/20BiP49Aoj+PQLB/kMAef36AOT9+gAf/m0BH/5tAeT9PQLk/T0CH/63AuT9bQF5/W0BOv0EADr9BACu/G0BrvxtASX8
PQIl/D0CrvzbA6782wM6/T0COv09Amf/qQNn/6kD7f89Au3/PQIyAG0BMgBtAe3/GQDt/xkAZ/9tAWf/QwAs//oAiP76AMH+bQHB
/rcCH/49Ann9bQEs/7cCwf63Aoj+dgN5/XYDLP89Aiz/hP8gAnYAIAJ2AFQCPP0VAS7+ggEu/rkBhP+5AYT/ggF2AIIBdgC5AfAB
ggGE/xUBhP/hAFX84QBV/FwAhP9cAIT/CgB2AAoAdgBcALEDXACxA+EAdgDhAHYA+AJOA/gCTgN/A3YAfwN2ANsDhP/bA4T/fwPC
/H8Dwvz4AoT/+AI8/cICLv4gAi7+VAKE/1QC8AG5AXYAFQGE/8IC8AFUAvABIALuAhUB7gLCAnYAwgIAAAEAAgADAAQABQAGAAcA
CAAGAAgACQAKAAQAAwAKAAMACwAKAAsADAAMAA0ADgAMAA4ADwAPABAAEQAPABEAEgASABMAFAASABQAFQAWABcAGAAWABgAGQAZ
ABoAGwAZABsAHAAcAB0AHgAcAB4AHwAgAAMAIQAgACEAIgAgACIAIwAjAAAAAgAhAAMABQAhAAUABgAhAAYACQAhAAkAJAAMAA8A
EgAMABIAFQAMABUAJQAWABkAHAAWABwAHwAWAB8AJgAmACAAIwAmACMAAgAmAAIAJwAoACEAJAAKAAwAJQAKACUAKQAKACkAKgAr
ABYAJgArACYAJwAkAAoAKgAqACsAJwAqACcAKAAqACgAJAAsAC0ALgAvADAAMQAyADMANAAyADQANQA2ADAALwA2AC8ANwA2ADcA
OAA4ADkAOgA4ADoAOwA7ADwAPQA7AD0APgA+AD8AQAA+AEAAQQBCAEMARABCAEQARQBFAEYARwBFAEcASABIAEkASgBIAEoASwBM
AC8ATQBMAE0ATgBMAE4ATwBPACwALgBNAC8AMQBNADEAMgBNADIANQBNADUAUAA4ADsAPgA4AD4AQQA4AEEAUQBCAEUASABCAEgA
SwBCAEsAUgBSAEwATwBSAE8ALgBSAC4AUwBUAE0AUAA2ADgAUQA2AFEAVQA2AFUAVgBXAEIAUgBXAFIAUwBQADYAVgBWAFcAUwBW
AFMAVABWAFQAUABYAFkAWgBbAFwAXQBeAF8AYABeAGAAYQBiAFwAWwBiAFsAYwBiAGMAZABkAGUAZgBkAGYAZwBnAGgAaQBnAGkA
agBqAGsAbABqAGwAbQBuAG8AcABuAHAAcQBxAHIAcwBxAHMAdAB0AHUAdgB0AHYAdwB4AFsAeQB4AHkAegB4AHoAewB7AFgAWgB5
AFsAXQB5AF0AXgB5AF4AYQB5AGEAfABkAGcAagBkAGoAbQBkAG0AfQBuAHEAdABuAHQAdwBuAHcAfgB+AHgAewB+AHsAWgB+AFoA
fwCAAHkAfABiAGQAfQBiAH0AgQBiAIEAggCDAG4AfgCDAH4AfwB8AGIAggCCAIMAfwCCAH8AgACCAIAAfAAzmgAAewB3AIIAIP2l
APb9sAB8/g0ApP7o/4n9rv/i/E4AlPyCARL9awEz/loBlf7IAH7+4gC0/ecA+fzf/Gn9Dv2o/ob80v5k/Oj9LfwM/bz83Pyq/TD9
lP2w/if9pv4y/SP9YwKC/Q8Cvf6EAZX+tgHw/dIBWP1W/nH9Gf7F/q79tP7o/Vz9EwAT/+UAYwLlAN0C5QAmAeUAoAHlAOX/5QBj
AI8B5f/+AhP/9gKA/rEC+v43AsX+eQJH/qQCz/3sAu/9lwIS/ecBGf0OArb8HgJP/MMCT/wSA1z8SQN3/H0DsvyTA+z8ugMA/tMD
5f9bAmMAWQNjAFkDJgFbAiYBWwKgAVkDoAFZA2MCWwJjAlsC3QKYA90CmAOvAxMArwOPAd0CjwGgAY8BYwCwAhr9jwFjAo8BJgHG
AjD92AJo/VsC5f+d/Bv/b/1bAm/94wJv/SQBb/2gAW/96f9v/WkA+f3p/+n+G//e/h3+kP7r/jL+zv6M/rr92v7W/ZD+Cv0G/hD9
Kf61/Dr+VfzO/ln8Lv9t/HH/o/yQ/+z8rv8B/r//6f/F/un/xf5pAJH/aQCR/yQBxf4kAcX+oAGI/6ABiP9bAsX+WwLF/uMCqP/j
Aqj/sQOd/LED+f3jAvn9oAH5/WkAtf4Y/fn9WwL5/SQBy/5M/QAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAABQAGAAcACAAJAAcA
CQAKAAcACgALAAcACwAMAA0ADgAPAA0ADwAQAA0AEAARAA0AEQASABMAFAAVABMAFQAWABcAGAAZABcAGQAaABcAGgAbABwAHQAe
ABwAHgAfACAAIQAiACAAIwAkACAAJQAmACcAJQAgACcAIAAoACkAKgArACkAKwAsACkALAAtACkALQAuAC8AMAAxAC8AMQAyAC8A
MgAzAC8AMwA0AC8ANAA1AC8ANQA2AC8ANgA3ADcAOAA5ADoAOwA8ADoAPAA9AD4APwBAAD4AQABBAEIAQwBEAEIARABFAEUAIAAi
AEUAIgBGACEAIAAkACEAJABHACMAIAAmACMAJgBIAEgAJwAoAEkALwA3AEIARQBGAEIARgBKAEoAIQBHAEsAIwBIAEwASQA3AEwA
NwA5AEEAQgBKAEEASgBHAEEARwBLAEEASwBIAE0ATAA5AD4AQQBIAC4ATQA5AD0APgBIACkALgA5ADoAPQBIACgAKQA5ACgAOQBO
AE4AOgBIAE4ASAAoAE8AUABRAE8AUgBTAE8AVABVAFYAVABPAFYATwBXAFgAWQBaAFgAWgBbAFgAWwBcAF0AXgBfAF0AXwBgAF0A
YABhAF0AYQBiAF0AYgBjAF0AYwBkAGQAZQBmAGQAZgBnAGgAaQBqAGgAagBrAGwAbQBuAGwAbgBvAHAAcQByAHAAcgBzAHMATwBR
AHMAUQB0AFAATwBTAFAAUwB1AFIATwBVAFIAVQB2AHYAVgBXAHcAXQBkAHAAcwB0AHAAdAB4AHgAUAB1AHkAUgB2AHkAdgBXAHoA
dwBkAG8AcAB4AG8AeAB1AG8AdQB5AFwAegBkAGwAbwB5AFgAXABkAGsAbAB5AFcAWABkAFcAZABnAGgAawB5AHkAVwBnAHkAZwBo
AGuUAACLAI4AVQH3/BYC9/wWAqz9mQKs/U8CDv2jAvf82//3/Nv/V/y6A1f8ugP3/OQC9/w/A479xwKs/ZUDrP2VAzz+FgI8/hYC
gv7WAoL+1gK2/nkDa/7pAxf/aANE/+sCfv93AsT/EAIVACwDFQAsA7IAsAGyAAgCMwGUAjMBlALGAWwAxgFsAAkCjAEJAowBTAJb
AgACIQPIAZsDhQK7ArYC3gH9Ag8BWQNXAMoDh//KA1P9sQJp/HQCC/+TAo3/3QL2/ygD7ACTAtL8uwGh/foBbP5IAmz+CQJ//wkC
f//GAVv9xgFb/TMBf/8zAX//sgBsALIAbAAzASkBMwHwALUA+QCyAMz+sgAB/78Ayv4zAVX+MwH+/SABM/6yAN/8sgDf/BUAWgEV
AAcAMP+N/hMA0v0TAIT9y/+l/EP/F/wI/5r9CP9A/nz/TQII/138yv6X/ID+IP3D/iD9gv7G/YL+xv0//nD8P/5w/K79xv2u/cb9
7/x6/vv8ev6u/fT+rv25/hb9/f4E/QX94vyP/Qb9b/1k/Uz9qv29/Ib9+Pzg/EP81fxY/Db8wv99/ML/Ev1I/wr9jv+S/SD/rv3A
/679wP8//nr+P/56/oL+Mf+C/jH/3P5//6H+vP/Y/v//ZP6jALL+owCC/lUBgv5VATz+//88/v//rP24AKz9NgCK/XIA9/zGAPf8
GgEQ/dUArP1VAaz9L/4CAx/9hf/w/mED9P4I/y0BCP+6AX7/yACZ/wAAAQACAAMABAAFAAUABgAHAAUABwAIAAgACQAKAAoACwAM
AAwADQAOAAwADgAPABAAEQASABIAEwAUABIAFAAVABIAFQAWABIAFgAXABIAFwAYABgAGQAaABgAGgAbABwAHQAeABwAHgAfACAA
IQAiACIAIwAkACIAJAAlACIAJQAmACIAJgAnACIAJwAoACIAKAApACIAKQAqACsALAAtACsALQAuACsALgAvADAALQAsACwAMQAy
ACwAMgAzADMANAA1ADYANwA4ADYAOAA5ADkAOgA7ADkAOwA8AD0APgA/AEAAQQBCAEAAQgBDAEAAQwBEAEAARABFAEUARgBHAEUA
RwBIAEkASgBLAEkASwBMAE0ATgBPAE0ATwBQAFEATgBSAFIAUwBUAFQAVQBWAFcAWABZAFcAWQBaAFsAXABdAF4AXwBgAGAAXABb
AGEAYgBjAGEAYwBkAGEAZABlAGEAZQBmAGYAZwBoAGYAaABpAGkAagBrAGsAbABtAG0AbgBvAG0AbwBwAHEAcgBzAHMAdAB1AHUA
dgB3AHcAeAB5AHoAewB8AHoAfAB9AH0AfgB/AH0AfwCAAH0AgACBAH0AgQCCAIMAAAACAAUACAAKAAUACgAMABIAGAAbAIQAKwAv
ADAALAAzADAAMwA1ADAANQA2ADAANgA5AEAARQBIAIUATQBQAFEAUgBUAFsAYQBmAFsAZgBpAHoAfQCCAHoAggCDAHoAgwACAHoA
AgADAAMABQAMAAMADAAPAIYAhAAvAD8AQABIAEwAhQBQAFoAWwBdAGAAWwBpAGAAaQBrAGAAawBtAHkAegADAHkAAwAPAHkADwAQ
AHkAEAASACoAhgAvACoALwAwAD0APwBIAEkATABQAEkAUACHAEkAhwCIAEkAiACJAFcAWgBdAFcAXQBeAF4AYABtAF4AbQBwAHcA
eQASACIAKgAwAIoASQCJAFYAVwBeAFYAXgBwAFYAcABxAFYAcQBzAHUAdwASACAAIgAwACAAMAA5AEgAigCJAEgAiQBRAFQAVgBz
AB8AIAA5AB8AOQA8AB8APAA9AD0ASABRAFEAVABzAFEAcwB1AFEAdQASAFEAEgAbABwAHwA9AD0AUQAbAD0AGwAcAMp4AABFAEcA
xABX/KUBWv2lAQ7+uAJa/aUBV/ylAZT8uAKU/LgCWvydA1r8nQPN/toBUP/iA1D/4gMoACsAKAArAFD/7ABQ/8T/1P3E/83++P3N
/jX+UP/u/1D/7v8qAGP8KgBj/FD/UP1Q/3b8Ef4e/L79pvwE/Rr9e/0a/Vr89P1c/fT9EP7f/lz99P1a/PT9lvzf/pb83/5k/MT/
ZPzE/8H9TQAd/cQAjP2fAc3+sgDg/m0Ae/4dACD+Ef3c/sj8cf7f/hD+uAIO/gn+dgAN/ywBDf+7AegBLAHxAnYA8QJwAon/5QJk
A+UCZAOpA9D8qQPQ/OUCUv7lAt385gFS/KgB+PzpAAn+iQHoAbsBIP9wAuH9hgJk/TECAAABAAIAAwABAAAAAAAEAAUABgAHAAgA
BgAIAAkACgALAAwACgAMAA0ADQAOAA8AEAARABIAEwAUABUAEwAVABYAFgAXABgAGQAaABsAGQAbABwAHAAdAB4AHAAeAB8AIAAe
AB0AHQAhACIAIwAkACUAIwAlACYAJgAnACgAKAAAAAIAAwAAAAUAAwAFAAYAAwAGAAkAKQAKAA0AKQANAA8AKQAPACoAKQAqACsA
KQArACwAKQAsABAAEgATABYAEgAWABgAEgAYAC0AEgAtAC4AEgAuABkAEgAZABwAEgAcAB8AEgAfAC8AIAAdACIAIAAiACMAIAAj
ACYAJgAoAAIAMAADAAkAMAAJACkAEAASAC8AEAAvACAAEAAgACYAEAAmAAIAAgAwACkAAgApABAAMQAyADMANAAyADEANAAxADUA
NAA1ADYANwA4ADkANwA5ADoAOgA7ADwAPQA+AD8APQA/AEAAQAAxADMAQQA0ADYAQQA2AEIANwA6ADwANwA8AEMANwBDAEQANwBE
AD0ANwA9AEAAMwBBAEIAQgA3AEAAQgBAADMA/G0AAHoAdADgAlz+zQNU/x0D5/95Ag7/LgLW/y4CNABEATQARAFg/+AAhv/P/4D/
HP/e/63+/v6e/gj/nv40ALv9NAC7/V7/W/2C/0b8fv9G/K7+6/yu/k78WP0H/Aj9V/zC/J78cfz3/Nz8Rv1j/Yj9BP67/b/+p/0A
/SD9//xG/ZH8Xf0j/P39LfxT/kv8gv55/Jj+u/z9/pL9RP80/cL/6P0p/5D+z/9t/8//sP5oALD+sv9e/WL/EP26/8v8BwB7/GoA
5PzBAGj9CgEH/kQBv/4wAQb9pwAG/c8AlPzkACP8nQEx/OIBTfwIAm78HwKb/CsC1PwuAgr+sQIv/f8C1PxWA4j8oQPy/PoDTf2q
A4H9YQPB/Y38u/26/Qv9nv73/fr/v/1CAQ/9wvwu/jcAMP5X/9QCwP4aA5j+EQPE/BEDxPxEAhL+RAK7/doBUf2BAdj8OAFS/AAB
rfynAPr8RQC7/aoAL/4EAZj+cAHx/vABOv+DAqsB+AEoA+UCUQJ6A74B/QIUAYUCfQBjA30A3QOD/90Dgv8oAV3/EQGJ/hMBtP6m
ANH+NwDB/0MABABUAEoAewBoAKYAeADgAH0A9AH5AGwBhQH2ACMClQDRAkoAGQO2AG8DFwHxAkABfAJzAQ8CsQHBAPACeP8XAQAA
AQACAAAAAgADAAQABQAGAAQABgAHAAcACAAJAAkACgALAAwADQAOAAwADgAPAAwADwAQAAwAEAARAAwAEQASAAwAEgATABQAFQAW
ABQAFgAXABQAFwAYABQAGAAZABQAGQAaABQAGgAbABwAHQAeABwAHgAfABwAHwAgABwAIAAhABwAIQAiABwAIgAjACQAJQAmACQA
JgAnACgAKQAqACsALAAtACsALQAuACsALgAvACsALwAwACsAMAAxACsAMQAyADMANAA1ADMANQA2ADMANgA3ADMANwA4ADMAOAA5
ADMAOQA6ADMAOgA7ADwAPQA+ADwAPgA/ADwAPwBAADwAQABBADwAQQBCADwAQgBDADwAQwAAADwAAAADADwAAwAEADwABAAHAAsA
DAATAEQAFAAbAEUAHAAjAEUAIwBGAEYAJAAnAEYAJwAoAEcAKwAyAEgAMwA7AEgAOwA8AEkARAAbABsARQBGAEoARwAyADIASAA8
ADIAPAAHADIABwAJABMASQAbACoASgAyACoAMgAJAAsAEwAbAAsAGwBGAAsARgAoACgAKgAJACgACQALAEsATABNAEsATQBOAEsA
TgBPAEsATwBQAEsAUABRAEsAUQBSAFMAVABVAFMAVQBWAFMAVgBXAFMAVwBYAFMAWABZAFMAWQBaAFMAWgBbAFsASwBSAFsAUgBT
AFwAXQBeAFwAXgBfAFwAXwBgAGEAYgBjAGEAYwBkAGUAZgBnAGUAZwBoAGUAaABpAGUAaQBqAGUAagBrAGUAawBsAGUAbABtAG4A
bwBwAG4AcABxAG4AcQByAG4AcgBzAG4AcwB0AG4AdAB1AG4AdQB2AG4AdgB3AG4AdwBcAG4AXABgAG4AYAB4AG4AeABhAG4AYQBk
AG4AZAB5AHkAZQBtAHkAbQBuADFxAABvAGMAyADy/u0AfP83ALb/+v8H/8v/uv6R/3z+NwAM/mYAPP6eAJL+Hv2d/nf9gP/H/MX/
fvwU/0z8wv4S/H7+vvwQ/jj/d/7t/37/KP/F/+3+PP+j/rb+CQM8/swDk//sAtb/pQIs/1ICiv4qAjkAjwL8/1ADuQAsAlABUAAs
AoQA9gKgAN8Dm//fA4X/GgNa/3MCN/8qAgj/6AHM/qwBf/52ASH+RgGu/R0BhPzaAMv8dQD//AgAz/03AL38Qf0U/Oj8ZvyO/KP8
J/w5/XX8sP3Q/Az+OP1P/q79LP/o/ND/jv2V/oj+r/4y/8P+PQDi/T0Ajv54ABr/vQCL/wwB4/9nARMCRQA3AUUALAFs/xQBs/7h
ABj+/v80/Tb/5PyD/4n8vf8h/HUAbPwEAcj8bwE0/bsBsv0BAjD9XALE/NACbPxfAyn8nwOb/O4D//xdAzn97AKL/ZcC9v1ZAnf+
M/2t/UoAZP2A/S/+iACa/R4CYv+Z/Xf+ugDW/br9Gf8n/icCmP7SAr3+GgPv/XYDuv0WA3f9ugIm/WcCy/wiApL9mgHS/c0BbwJV
AhgDIAMaAmgDpgHBAh4BJgL8AeEBAAABAAIAAAACAAMAAAADAAQAAAAEAAUAAAAFAAYAAAAGAAcAAAAHAAgACQAKAAsACQALAAwA
CQAMAA0ACQANAA4ACQAOAA8AEAARABIAEAASABMAEAATABQAFQAWABcAFQAXABgAFQAYABkAGgAbABwAGgAcAB0AGgAdAB4AHgAf
ACAAHgAgACEAHgAhACIAHgAiACMAHgAjACQAHgAkACUAHgAlACYAHgAmACcAHgAnACgAKQAqACsAKQArACwAKQAsAC0ALgAvADAA
LgAwADEALgAxADIALgAyADMALgAzADQALgA0ADUANQA2ADcANQA3ADgANQA4ADkANQA5ADoANQA6ADsAOwA8AD0AOwA9AD4AOwA+
AD8AQABBAEIAQABCAEMAQABDAEQARQBGAEcARQBHAEgARQBIAEkARQBJAEoARQBKAEsARQBLAEwATABNAE4ATABOAE8ATABPAFAA
TABQAFEATABRAFIATABSAFMATABTAFQATABUAFUATABVAFYAVgAVABkAKAApAC0AVwAuADUAWABFAEwAWABMAFYAWABWABkAHgAo
AC0AWQBXADUAWgBYABkAWgAZAFsAXABZADUAXQBaAFsAXQBbABoAXgBcADUAXgA1ADsARABdABoALQBeADsALQA7AD8AQABEABoA
QAAaAB4AHgAtAD8AHgA/AEAAXwBgAGEAXwBhAGIAXwBiAGMAXwBjAGQAXwBkAGUAXwBlAGYAXwBmAGcAXwBnAGgAaQBqAGsAaQBr
AGwAaQBsAG0AaQBtAG4AvVoAAGMAYQDY/y/9CQBt/lf/n/5A//T9Jv93/ej+xfyU/2r8+gCK/cQAjP4pAHH+VQCR/WQAwvwIAeL8
8AHG/aMBqv4MAYD+SgG6/WwBAv0OAjL9kP/i/nsANQJ7AK0CewD2AHsAcAF7ALT/ewAyADYBtP/aAuL+zwL3/XMCx/7sAZ3+KwIL
/lMCgv3JAqr9agL7/M0BBv32AZr8CAIn/MsCKvwxA0X8WwNl/HsDj/yZA+78sgPX/ccDtP8dAjIAQQMyAEED9gAdAvYAHQJwAUED
cAFBAzUCHQI1Ah0CrQKQA60CkAOFA5D/hQM2Aa0CNgFwATYBMgCWAgb9NgE1AjYB9gC1AjH9HQK0/0H81v5U/Z//r/1QAer9KP8L
/WD+HP2h/qL8K/1B/O/8j/yO/NL8Jfw7/W78mf3C/Oz9If01/oz9lv4S/Tf/3P2p/nz+5P4//xH/HAAx/xQBRP8qArH+PQLb/TkC
IP7CAy/92wPw/DkCOfw5Ajn8UAHG/FABh/0//vn8d/1Q/lABRf3T/Sn+KAAAAAEAAgAAAAIAAwAAAAMABAAAAAQABQAAAAUABgAH
AAgACQAHAAkACgAHAAoACwAHAAsADAANAA4ADwANAA8AEAANABAAEQANABEAEgATABQAFQATABYAFwATABgAGQAaABgAEwAaABMA
GwAcAB0AHgAcAB4AHwAcAB8AIAAcACAAIQAiACMAJAAiACQAJQAiACUAJgAiACYAJwAiACcAKAAiACgAKQAiACkAKgAqACsALAAt
AC4ALwAtAC8AMAAxADIAMwAxADMANAA1ADYANwA1ADcAOAA4ABMAFQA4ABUAOQAUABMAFwAUABcAOgAWABMAGQAWABkAOwA7ABoA
GwA8ACIAKgA1ADgAOQA1ADkAPQA9ABQAOgA+ABYAOwA/ADwAKgA/ACoALAA0ADUAPQA0AD0AOgA0ADoAPgA0AD4AOwAhAD8ALAAx
ADQAOwAcACEALAAwADEAOwAbABwALAAbACwAQAAtADAAOwA7ABsAQAA7AEAALQBBAEIAQwBEAEIAQQBBAEUARgBHAEgASQBHAEkA
SgBHAEoASwBHAEsATABHAEwATQBHAE0ATgBOAE8AUABOAFAAUQBOAFEAUgBOAFIAUwBOAFMAVABOAFQAVQBOAFUAVgBXAFgAWQBX
AFkAWgBaAFsAXABaAFwAXQBdAEEAQwBEAEEARgBEAEYAXgBfAEcATgBXAFoAXQBXAF0AQwBXAEMAYABhAF8ATgBWAFcAYABWAGAA
YgBWAGIARABeAGEATgBOAFYARABOAEQAXgDWmwAAbABmABb91fxQ/Qn+pPwz/nr8Qf1T/Nf8Hvx+/L38JPzo/GP8JP6X/Bf+xf0J
/iv+bv0Y/oD9RP1+/YD8/v5P/cD+M/4t/hj+X/5S/Xb+mvwU/7n83v9z/YH/UP7u/h7+O/9c/Wz/qPwHAN/8ewGz/iwCs/4sApD/
KQAu/AgBLvwIAfL9igLw/OYB8vwOApD8JwIq/NwCMvw4A078dAOF/IwD3PwpAEIACAGz/ggBkP97AZD/qgLy/aUC+vyOA0IAqgKQ
/6oCs/7E/X0Abv59AG7+/wCa/Hb+W/0+/1v9wv/E/cL/xP0+/27+Pv9u/sL/3/4+/6f/dv6n/8cByP7HAUr/ywLC/ioDmv4dA+X9
HQMP/r0DMf3cAwr9QAPQ/JwCg/z6ASD8ZAFf/ccBov1eAjX+XgLy/ccBmvwGAVv9fQBb/f8AxP3/AN/+wv/f/v8A3/59AFwBPwPy
/z8D8v+MAlwBjAJcAT4CJQA+AiUAkAFcAZABXAFAAcr/QAHK/44A4gOOAOIDQAFNAkABTQKQAZcDkAGXAz4CTQI+Ak0CjAK2A4wC
tgM/A00CPwNNAtwDXAHcAwAAAQACAAAAAgADAAAAAwAEAAAABAAFAAAABQAGAAAABgAHAAgACQAKAAgACgALAAgACwAMAAgADAAN
AA4ADwAQAA4AEAARAA4AEQASAA4AEgATABQAFQAWABQAFgAXABQAFwAYABQAGAAZABoAGwAcAB0AHgAfACAAIQAiACAAIgAjACAA
IwAkACAAJAAlACAAJQAmACAAJgAnACgAHQApACgAKQAqACgAKgArACsAGgAcACkAHQAfACkAHwAsAC0AIAAnAC0AJwAuAC4AKAAr
AC4AKwAcAC4AHAAvAC4ALwAwADAAKQAsACwALQAuACwALgAwADEAMgAzADQANQA2ADcAOAA5ADcAOQA6ADsANQA0ADsANAA8ADsA
PAA9AD4APwBAAD4AQABBAD4AQQBCAEIAQwBEAEIARABFAEIARQBGAEIARgBHAEIARwBIAEIASABJAEIASQBKAEIASgBLAEwASQBI
AEwASABNAE0ANABOAE0ATgBPAE0ATwBQAFAAMQAzAE4ANAA2AE4ANgA3AE4ANwA6AE4AOgBRAFEAOwA9AD4AQgBLAD4ASwBMAD4A
TABNAD4ATQBQAD4AUAAzAD4AMwBSAFMATgBRAFMAUQA9AD0APgBSAD0AUgBTAFQAVQBWAFQAVgBXAFgAWQBaAFgAWgBbAFwAXQBe
AFwAXgBfAF8AYABhAGIAYwBkAGIAZABlAGYAZwBoAGYAaABpAGkAagBrAGkAawBUAGkAVABXAGkAVwBYAGkAWABbAGkAWwBcAFwA
XwBhAFwAYQBiAFwAYgBlAFwAZQBmAFwAZgBpADuHAABRAE8AKwGr/uwBq/7sAYH/uP8k/JoAJPyaAPD9ZAL+/KcBAP3QAZn87AEu
/K4CNvzuAkT8IwNc/D8DcvxaA538bQMc/bj/OACaAKv+mgCB/ysBgf+GAvD9fgIG/W0DOACGAoH/hgKr/oYCHv1y/fv/FP77/xT+
jgGB/vv/C/37/1r84f4L/eH+C/0v/139uf0m/JP9TPyq/Mz+Ff3Z/qL8lv/W/HT/qv0Y/+z+av65/qT+5/0t/loCLf7BA1/9wQNf
/VoCWvxaAgv9jgFy/Y4BXf0v/yv+1P2B/o4BK/4v/zP/L/8z/1oCff9NA33/kgISAZICEgFFAqf/RQKn/5ABEgGQARIBOgFI/zoB
SP9/ANoDfwDaAzoBBAI6AQQCkAGGA5ABhgNFAgQCRQIEApICqgOSAqoDTQMEAk0DBALcAxIB3AMSAU0DAAABAAIAAwAEAAUABgAH
AAgABgAIAAkABgAJAAoABgAKAAsABgALAAwABgAMAA0ABgANAA4ABgAOAA8AEAADABEAEAARABIAEAASABMAEwAAAAIAEQADAAUA
EQAFABQAFQAGAA8AFgAQABMAFgATAAIAFgACABcAFgAXABgAGAARABQAGQAVAA8AGQAPABYAFgAYABQAFgAUABkAGgAbABwAHQAe
AB8AHwAgACEAIgAjACQAIgAkACUAJQAmACcAJQAnACgAJQAoACkAKQAqACsALAAtAC4ALAAuAC8AMAAfAB4AMAAeADEAMAAxADIA
MgAaABwAHQAfACEAHQAhADMAHQAzACIAJQApACsAJQArADQALwAwADIALwAyABwALwAcADUAIgAlADQAIgA0ADYALAAvADUAHQAi
ADYAHQA2ADcAHQA3ADgAOAAsADUAOAA1AB0AOQA6ADsAPAA9AD4APAA+AD8AQABBAEIAQABCAEMAQwBEAEUARgBHAEgARgBIAEkA
SgBLAEwASgBMAE0ATQBOAE8ATQBPAFAAUAA5ADsAPwBAAEMAPwBDAEUAPwBFAEYAPwBGAEkAPwBJAEoAPwBKAE0ATQBQADsATQA7
ADwATQA8AD8Ay4oAAEsAQwCJ/ED8Xf1a/V39S/4z/lr9Xf1A/F39kvyJ/BP/M/5L/gv/kvwL/xP/3f8n/MQAVv/EALL/xABP/sQA
sP7EACf8xACs/UQC8vyWAfP8vgGR/NcBK/ygAjL8CANN/CgDX/xJA4P8YgPe/N3/ZQB5ArL/eQKw/nkCrP1yAvr8ZANlAHkCVv95
Ak/+eQIN/Qf/NACN/DQAjfx4/wf/eP8H/1QBjfxUAY38lQAH/5UATP98Air8fAIq/LUBTP+1AQYCswKuA7MCrgNlAwYCZQMGAtkD
GAHZAxgBZQN//2UDf/+zAhgBswIYAWUCtf9lArX/vQEYAb0BGAFpAU7/aQFO/7UA1gO1ANYDaQEGAmkBBgK9AY4DvQGOA2UCBgJl
AgP/lgOV/JYDlfzZAgP/2QIAAAEAAgADAAEAAAAAAAQABQAGAAAAAgAGAAIABwADAAAABQADAAUACAADAAgACQAJAAYABwAJAAcA
AwAKAAsADAAKAA0ADgAKAA8AEAARABIAEwARABMAFAARABQAFQARABUAFgARABYAFwARABcAGAARABgAGQAaAAoADAAaAAwAGwAL
AAoADgALAA4AHAANAAoAEAANABAAHQAeABEAGQAfABoAGwAfABsAIAAgAAsAHAAhAA0AHQAiAB4AGQAiABkAHwAfACAAHAAfABwA
IQAfACEAHQAfAB0AIgAjACQAJQAjACUAJgAnACgAKQAnACkAKgArACwALQArAC0ALgAvADAAMQAvADEAMgAyADMANAAyADQANQA1
ADYANwA1ADcAOAA5ADoAOwA5ADsAPAA9AD4APwA9AD8AQABAAEEAQgBDAEQARQBDAEUARgAvADIANQAvADUAOAAvADgAOQAvADkA
PAAvADwAPQA9AEAAQgA9AEIAQwA9AEMARgA9AEYALwBHAEgASQBHAEkASgD6UQAAHAAaAAP+HwMH/R8DB/0hALX9ov21/a//tfyv
/7X8MPy1/TD8tf2s/EUCrPxFAjP8SwMz/EsDr/9FAq//RQKi/fcCIQD3AiED7wEhA+8BFgFwABYBcADQA2z/0ANs/xYBA/4WAWz/
IQBs/6L9cACi/XAAIQAAAAEAAgADAAQABQADAAUABgAGAAcACAAJAAoACwAJAAsADAAMAA0ADgAPABAAEQAPABEAEgAPABIAEwAT
ABQAFQATABUAFgAXAAAAAgAXAAIAGAAZAAMABgAZAAYACAAZAAgACQAJAAwADgAJAA4AGgAbAA8AEwAbABMAFgAbABYAFwAbABcA
GAAbABgAGQAZAAkAGgAZABoAGwAqWQAALwAtAGYA2gNT/9oDQv/NAVj8zQFY/MsAHv/LAPf8eP0T/Pz8f/yX/ND8Jvx7/YT8Dv7s
/Iz+Xv32/tn94f/n/GAASPxLAfb8vQCX/cb/ff4U/wH+Zv9//qn/Av8KABQAlADU/gUBFf5EAb790gEf/SEC2PzQAlv8MAMm/IYD
o/ztAxH9jQNA/d4Csv2OAvX9AAKN/tMAywC0A8sAtAPNAVMAzQHt/g0Aov5W/zn+qP5Y/b79wQHi/lIBmf/4/Vb+AAABAAIAAgAD
AAQAAgAEAAUABgAHAAgABgAIAAkABgAJAAoABgAKAAsABgALAAwABgAMAA0ADgAPABAADgAQABEADgARABIADgASABMAEwAUABUA
EwAVABYAFgAXABgAFgAYABkAFgAZABoAFgAaABsAFgAbABwAFgAcAB0AFgAdAB4AHgAfACAAHgAgACEAHgAhACIAHgAiACMAJAAl
ACYAJAAmACcAJwAAAAIAJwACAAUAJwAFACgAJwAoACkAJwApACoAKwAGAA0ADQAOABMADQATABYAFgAeACMAFgAjACwAFgAsAC0A
FgAtACQAFgAkACcAFgAnACoAFgAqAC4AFgAuACsAFgArAA0AFlwAAEMAPQB9AEcBfQDcA4P/3AN9/zQBV/8nAUz+LQGI/qYApP5E
AGj/SwBT/4P/TPyD/0z8ov4W/6L+UP1D/SD8/Pxq/JX8oPwm/Oz9fvxH/qH84f7x/CL/Hv2N/4D9uf+2/f//K/5UAKD9hQBk/fcA
+/yAAaf8JAJl/E8DJPyRA5z84gMJ/cYCNv3lAYj9wACi/q4Dov6uA4P/YACD/3cATwCU/08A8f9iADMAgABcAKgAcwDgACn+of2m
Aav9OgEA/gwBMf68/hb+Yf7F/Vv+SgK+/u0C0P00A339qQIU/SYCnfywAR78TwHl/LEAZv0mAeb9sAEiAxgC7wE6AyEBwwInAr8B
lwI5AegCwADHA0sBAAABAAIAAAACAAMAAAADAAQABAAFAAYABAAGAAcABAAHAAgACQAKAAsACQALAAwADQAOAA8ADQAPABAADQAQ
ABEADQARABIADQASABMADQATABQADQAUABUADQAVABYADQAWABcAFwAYABkAFwAZABoAFwAaABsAFwAbABwAFwAcAB0AFwAdAB4A
HgAfACAAHgAgACEAIgAjACQAIgAkACUAJQAmACcAJwAoACkAJwApACoAJwAqACsAJwArAAAAJwAAAAQAJwAEAAgAJwAIAAkAJwAJ
AAwALAANABcAFwAeACEAFwAhAC0AFwAtAC4AFwAuAC8AFwAvACIAFwAiACUAFwAlACcAFwAnAAwAFwAMADAAFwAwADEAFwAxACwA
MgAzADQAMgA0ADUAMgA1ADYAMgA2ADcAMgA3ADgAMgA4ADkAMgA5ADoAMgA6ADsAPAA9AD4APAA+AD8APAA/AEAAPABAAEEAPABB
AEIA
]]
local glyphTemplates = {} -- コードポイント -> {part, width, height}
local glyphData = nil -- 復元済み輪郭データ（遅延生成用）
local glyphFailedAt = {} -- コードポイント -> 最後に失敗した時刻
local glyphGenerating = {} -- 生成中の文字（同時生成の重複防止）
local glyphFailAnnounced = false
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

-- 遅延生成: 起動時に350文字全部作ると時間がかかり、保存予算も圧迫して
-- 板文字のままになることがある。必要な文字だけその場で作ってキャッシュする。
task.spawn(function()
	local ok, data = pcall(decodeGlyphData)
	if not ok then
		glyphMeshFailed = true
		glyphMeshError = tostring(data)
		warn("[文字を盗め] 立体文字データの復元に失敗。板文字で表示します: "
			.. tostring(data))
		return
	end
	glyphData = data
	glyphMeshReady = true
	print("[文字を盗め] 立体文字データ準備OK（必要な文字だけ生成します）")
	while not upgradeBoardBodies do
		task.wait(0.1)
	end
	upgradeBoardBodies()
end)

local function ensureGlyphTemplate(codepoint)
	local template = glyphTemplates[codepoint]
	if template then
		return template
	end
	if glyphMeshFailed or not glyphData then
		return nil
	end
	local glyph = glyphData[codepoint]
	if not glyph then
		return nil
	end
	-- 失敗した文字は10秒あけて再試行（連打で固めない）
	local failedAt = glyphFailedAt[codepoint]
	if failedAt and os.clock() - failedAt < 10 then
		return nil
	end
	if glyphGenerating[codepoint] then
		return nil -- 生成中。置き換えの保険で後から立体になる
	end
	glyphGenerating[codepoint] = true
	local success, part = pcall(buildGlyphTemplate, glyph)
	glyphGenerating[codepoint] = nil
	if success and part then
		template = {
			part = part, width = glyph.width, height = glyph.height,
		}
		glyphTemplates[codepoint] = template
		glyphFailedAt[codepoint] = nil
		return template
	end
	glyphFailedAt[codepoint] = os.clock()
	glyphMeshError = tostring(part)
	warn("[文字を盗め] 立体文字の生成に失敗（10秒後に再試行）: "
		.. utf8.char(codepoint) .. " " .. tostring(part))
	if not glyphFailAnnounced then
		glyphFailAnnounced = true
		for _, player in ipairs(Players:GetPlayers()) do
			announce(player, "⚠ 立体文字の生成に失敗（板文字で表示中）: "
				.. string.sub(tostring(part), 1, 120))
		end
	end
	return nil
end

local function makeMeshBody(slot, char, color, glow, sizeTier)
	-- テンプレートがある文字は立体で出す（生成失敗した文字だけ板へ）
	local glyphs = {}
	for _, codepoint in utf8.codes(char) do
		local template = ensureGlyphTemplate(codepoint)
		if not template then
			return nil -- 生成失敗、または未知の文字は板文字へ（後で置き換え）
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
					local anchor = body
					if body:IsA("Model") then
						anchor = body.PrimaryPart
							or body:FindFirstChildWhichIsA("BasePart")
					end
					if anchor then
						local tier = SIZE_TIERS[pet.sizeTier or 1]
						makeIncomeLabel(anchor, pet.income,
							3.1 * tier.scale)
					end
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
	-- 文字の上に金額だけ小さく表示する（説明文字は増やさない）
	local anchor = body
	if body:IsA("Model") then
		anchor = body.PrimaryPart or body:FindFirstChildWhichIsA("BasePart")
	end
	if anchor then
		makeIncomeLabel(anchor, income, 3.1 * tier.scale)
	end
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

	-- まず卵の姿で置く（色はこの時点でランダムに決まり、孵化後も同じ色）
	local sizeTier = rollSizeTier()
	local bornColor = rollCharColor()
	local eggScale = 0.9 + sizeTier * 0.18
	local egg = Instance.new("Part")
	egg.Name = "Egg"
	egg.Shape = Enum.PartType.Ball
	egg.Size = Vector3.new(3.5 * eggScale, 4.5 * eggScale, 3.5 * eggScale)
	egg.Color = bornColor
	egg.Anchored = true
	egg.CanCollide = false
	egg.Position = slot.pad.Position + Vector3.new(0, 2.5 * eggScale, 0)
	egg.Parent = world
	slot.pet = { char = nil, income = 0, eggPart = egg, hatched = false,
		sizeTier = sizeTier, color = bornColor }
	announce(player, "🥚 逃げ切った！卵が孵化するよ")

	task.delay(HATCH_TIME, function()
		if not slot.pet or slot.pet.eggPart ~= egg then
			return
		end
		egg:Destroy()
		local pet = placeChar(base, slot, kanji[1], kanji[2], source.income,
			bornColor, false, slot.pet.sizeTier)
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
	local gate = nil
	for _, candidate in ipairs(GATES) do
		if gatePassword(player, candidate) == entry.result then
			gate = candidate
			break
		end
	end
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
	if entry.kind == 2 then
		multiplier = 10 -- 訓読み完成は発見ボーナスも大きめ
	elseif entry.kind == 3 then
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
		rollCharColor(), entry.kind == 4)

	local pet = targetSlot.pet
	local isNew, bonus = registerDiscovery(player, entry)
	-- 訓読み完成ボーナス（発見済みでも毎回もらえる。
	-- エリアが進んでもひらがなを取る理由になる）
	local kunBonus = 0
	if entry.kind == 2 then
		kunBonus = entry.income * 3
		addMoney(player, kunBonus)
	end
	tryPlacePending(player)
	return {
		success = true, isNew = isNew, result = entry.result,
		reading = entry.reading, income = pet.income, bonus = bonus,
		message = "🎉 " .. table.concat(selectedChars, "＋") .. " ＝ 「"
			.. entry.result .. "」（" .. entry.reading .. "）"
			.. (pet.sizeTier > 1 and (pet.sizeName .. "！") or "")
			.. "💰" .. pet.income .. "/秒"
			.. (kunBonus > 0 and (" 訓読みボーナス 💰" .. kunBonus) or "")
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
		color, glow = rollCharColor(), entry.kind == 4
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
		color, glow = rollCharColor(), picked.kind == 4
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

-- 図鑑（未発見の答えは送らない。ヒントを買うと少しずつ詳しくなる）
getZukanRemote.OnServerInvoke = function(player)
	local state = playerState[player]
	local hintLevel = state and state.hint or 0
	local gate = state and nextGate(player) or nil
	local gatePasswordText = gate and gatePassword(player, gate) or nil
	-- 合言葉ヒントは買った人だけに、自分の合言葉の分だけ1つ出す。
	-- Lv3（100万円）で言い換え、Lv4で読み、Lv5で合言葉そのもの。
	local gateHint = nil
	if gate and hintLevel >= 3 then
		local phrase = gate.hints[gatePasswordText]
		if hintLevel >= 5 then
			gateHint = "⛩️ 次の門の合言葉は「" .. gatePasswordText .. "」"
		elseif hintLevel >= 4 then
			local reading = ""
			for _, entry in ipairs(COMBOS) do
				if entry.result == gatePasswordText then
					reading = entry.reading
				end
			end
			gateHint = "⛩️ 次の門の合言葉ヒント「" .. phrase
				.. "」読みは「" .. reading .. "」"
		else
			gateHint = "⛩️ 次の門の合言葉ヒント「" .. phrase .. "」"
		end
	end
	local entries = {}
	for _, entry in ipairs(COMBOS) do
		if state and state.discovered[entry.id] then
			table.insert(entries, {
				id = entry.id, kind = entry.kind, discovered = true,
				materials = entry.recipes[1], result = entry.result,
				reading = entry.reading, income = entry.income,
			})
		else
			local hint = entry.hint
			if hintLevel >= 1 then
				hint = hint .. "（素材" .. #entry.recipes[1] .. "個）"
			end
			if hintLevel >= 2 then
				hint = hint .. " 最初は「" .. entry.recipes[1][1] .. "」"
			end
			if hintLevel >= 3 then
				-- 読み方の最初の一文字だけ（答えそのものは出さない）
				local first = string.sub(entry.reading, 1,
					utf8.offset(entry.reading, 2) - 1)
				hint = hint .. " 読みは「" .. first .. "…」"
			end
			if gate and entry.result == gatePasswordText then
				if hintLevel >= 5 then
					hint = hint .. " ⛩️合言葉は「" .. entry.result .. "」"
				elseif hintLevel >= 4 then
					hint = hint .. " ⛩️合言葉の読みは「"
						.. entry.reading .. "」"
				end
			end
			table.insert(entries, {
				id = entry.id, kind = entry.kind, discovered = false,
				hint = hint,
			})
		end
	end
	-- 種類ごとに並べる（v8追加分は末尾にあるため）
	table.sort(entries, function(a, b)
		if a.kind ~= b.kind then
			return a.kind < b.kind
		end
		return a.id < b.id
	end)
	return {
		gateHint = gateHint,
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
	elseif kind == "hint" then
		return "Lv" .. (state.hint or 0)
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
	elseif kind == "hint" then
		state.hint = (state.hint or 0) + 1
		local hintMessages = {
			"💡 ヒントLv1！図鑑に素材の数が分かるようになった",
			"💡 ヒントLv2！図鑑で素材が1つ見えるようになった",
			"💡 ヒントLv3！図鑑で読み方の最初と、次の門の合言葉ヒントが分かるようになった",
			"💡 ヒントLv4！次の門の合言葉の読み方が図鑑に出る",
			"💡 ヒントLv5！次の門の合言葉そのものが図鑑に出る",
		}
		message = hintMessages[state.hint] or "💡 ヒントを買った"
	else
		state.machine = state.machine + 1
		updateMachineLabels(bases[baseIndex])
		message = "🏃 マシンLv" .. state.machine .. "！効率 "
			.. MACHINE_MULT[state.machine] .. "倍"
	end
	return { success = true, message = message, state = getShopState(player) }
end

-- お店の建物（安全地帯の北のはし）と店員のおじさん
local shopkeeperBubble, shopkeeperLabel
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
	shopkeeperBubble, shopkeeperLabel = makeSpeechBubble(clerkBody, 7.2)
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
	"そういえば昔、『門の合言葉は人によって違う』って言ってたお客さんがいたよ",
	"基地は広いほど、文字もくつろげるってもんだ",
	"昔のお客さんがね、『太陽と月が並ぶと明るくなる』って…",
	"マシンは無理せず、少しずつ鍛えるのがコツだよ",
	"『夜の空を見上げると言葉が見える』って言ってた人がいたなあ",
	"卵ってのは、開けるまで分からないのがいいんだ",
	"そういえば『雨と風が合わさると嵐になる』って聞いたよ",
	"守り手の顔をよく見てごらん。何か分かるかもね",
	"おまもりってのはね、願う気持ちが大事なんだよ",
	"昔のお客さんが、文字と文字をくっつけたら大変なものが生まれたって…",
	"基地がいっぱいなら、文字を売るのも手だよ",
	"ひらがなで読み方を完成させると、いいことがあるらしいよ",
	"ヒントが欲しけりゃ、100万円ほどで売ってるよ",
	"最果てには、漢字検定1級みたいな字が眠ってるって話だよ",
}
task.spawn(function()
	local lineIndex = 0
	local lastSpokeAt = 0
	while true do
		task.wait(5)
		-- お店の近くにプレイヤーがいるときだけ話す（間隔は38秒以上あける）
		local nearPlayers = {}
		for _, player in ipairs(Players:GetPlayers()) do
			local character = player.Character
			local root = character
				and character:FindFirstChild("HumanoidRootPart")
			if root and (root.Position - Vector3.new(-45, 0, 100)).Magnitude < 40 then
				table.insert(nearPlayers, player)
			end
		end
		if #nearPlayers > 0 and os.clock() - lastSpokeAt >= 38 then
			lastSpokeAt = os.clock()
			lineIndex = lineIndex % #CLERK_LINES + 1
			local line = CLERK_LINES[lineIndex]
			if shopkeeperLabel then
				shopkeeperLabel.Text = "「" .. line .. "」"
				shopkeeperBubble.Enabled = true
			end
			-- お店の近くにいる人にだけ聞こえる
			for _, player in ipairs(nearPlayers) do
				announce(player, "おじさん：「" .. line .. "」")
			end
			task.wait(12)
			if shopkeeperLabel then
				shopkeeperLabel.Text = ""
				shopkeeperBubble.Enabled = false
			end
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
	for _, gate in ipairs(GATES) do
		gatePassword(player, gate) -- 合言葉を全部確定させてから保存
	end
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
		version = 2,
		money = money and money.Value or 0,
		training = state.training,
		shoe = state.shoe, machine = state.machine,
		expand = state.expand, omamori = state.omamori,
		hint = state.hint or 0,
		gatePasswords = state.gatePasswords or {},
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
	state.hint = clampInt(data.hint, 0, #HINT_PRICES, 0)
	if type(data.discovered) == "table" then
		for _, id in ipairs(data.discovered) do
			if type(id) == "number" and id >= 1 and id <= #COMBOS
				and not state.discovered[id] then
				state.discovered[id] = true
				state.discoveredCount = state.discoveredCount + 1
			end
		end
	end
	-- 合言葉の復元。v1セーブ（合言葉なし）の場合は、
	-- 候補のうち発見済みのものがあればそれを合言葉にする
	-- （開いていた門が閉まらないように）。なければランダム。
	state.gatePasswords = {}
	if type(data.gatePasswords) == "table" then
		for _, gate in ipairs(GATES) do
			local saved = data.gatePasswords[gate.index]
				or data.gatePasswords[tostring(gate.index)]
			for _, candidate in ipairs(gate.candidates) do
				if saved == candidate then
					state.gatePasswords[gate.index] = candidate
				end
			end
		end
	end
	for _, gate in ipairs(GATES) do
		if not state.gatePasswords[gate.index] then
			for _, candidate in ipairs(gate.candidates) do
				for _, entry in ipairs(COMBOS) do
					if entry.result == candidate
						and state.discovered[entry.id] then
						state.gatePasswords[gate.index] = candidate
						break
					end
				end
				if state.gatePasswords[gate.index] then
					break
				end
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
		omamori = 0, hint = 0, gatePasswords = {},
		pity = 0, pendingEggs = {},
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
