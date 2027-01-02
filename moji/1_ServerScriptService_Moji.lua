-- 文字を盗め！ v12（サーバー側）
-- v12: お金の使い道を追加（基地拡張・石板壁拡張・三階建て、消耗品
--  鈴/笛/レーダー/花火/金文字チケット、金の龍像・カテゴリ記念碑・
--  屋根と旗の色）。お金表示は万・億・兆…無量大数の日本式単位。
--  価格は放置収入で溜まる前提の億単位まで（達也の残高3,000万基準）。
--  石碑ヒント: 次の門の合言葉の言い換えを無料で1つ。文字は本人にだけ見える。
--  守り手の怒り: 近くに張り付かれると少しずつ速くなり、距離を開けると冷める。
--  図鑑カテゴリ追加: 県庁所在地47・魚・動物・国名・スポーツ（漢字表記）。
--  名字100・難読名字・令和7年の人気の名前（男女）を追加。発見時に解説が出る。
--  エリアごとの個性: 草原・森林・海岸・砂漠・洞窟・雪・火山・最果て（不思議な空間）。
--  光る卵: 守り手から逃げ回るほど卵が光り、孵化がレアになる（説明なし）。
--  花火は幸運アップ。夜は昼と同じ長さで暗く、守り手が強く
--  コウモリも出る代わりに、レアがかなり出やすい。ヘッドライトは
--  店で買える買い切りの装備で、夜に進む方向だけを照らす。
--  追加守り手は正面・斜め前から回り込んで挟み撃ちしてくる。
-- v11: 石板は4文字以上（3文字以下は立体の言葉）、合体も無限（2個以上）、
--  レシピ大幅追加＋図鑑カテゴリ追加（駅名・和暦・徳川将軍・星座・都道府県・
--  干支・惑星・寿司ネタ・恐竜・虹の色・音階・日本の山・魚へん・木へん）。
--  1文字カテゴリは入手した時点で図鑑発見になる。
-- v10: 石板＋無限並べ、四字熟語・ことわざで金枠＋基地が二階建て、合言葉の◯札を削除
-- v9: 卵は有限（夜明けに復活）、守り手はエリアに1人、黄金の空、
--  地形と切り返し・突進回避・草むらで逃げ切る技量要素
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
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local TextService = game:GetService("TextService")
local RunService = game:GetService("RunService")

-- ===== 設定 =====
local HATCH_TIME = 5        -- 孵化にかかる時間（秒）
-- 昼と夜は同じ長さ（2026-12-28 達也「守り手が強くなる夜、
-- この時間も昼と同じにしよう」）。合計5分は旧270+30秒と同じで、
-- 夜明けに卵が全部復活するリズムは崩れない。
local DAY_LENGTH = 300      -- 昼の長さ（秒）
local NIGHT_LENGTH = 150    -- 夜の長さ（秒）。夜明けに卵が全部復活する
local GOLDEN_INTERVAL = 1800 -- 黄金の空は実時間30分に1度
local GOLDEN_LENGTH = 120   -- 黄金の空の長さ（秒）
local GOLDEN_EGG_RATE = 0.05 -- 黄金の空に最果ての金の卵が出る確率
local SAFE_X = 10           -- ここより左（マイナス側）が安全地帯
local BASE_WALKSPEED = 16   -- 最初の足の速さ
local STUDIO_START_SPEED = 40 -- Studioテストプレイ時のみの初期スピード
local SPEED_PER_LEVEL = 1   -- トレーニングレベル1つで増える速さ・上限
local MAX_TRAINING_LEVEL = 16 -- トレーニングで上がる上限レベル（+16）
local BASE_SPEED_CAP = 33   -- 初期スピード上限（小3エリアの31までお金・くつ・あし強化で逃げ切れる）
local MAX_SPEED = 49        -- 速さ全体の上限（基本16+鍛錬16+くつ12+あし5）
-- トレーニングはレベルが上がるほど必要点数が増える（指数的）。
-- ランニングマシンで鍛えることで、小4エリア以降に必要なスピード上限（キャップ）を解放できる。
local TRAINING_CUMULATIVE = { 0 } -- [レベル+1] = そのレベル到達までの累計点
for level = 1, MAX_TRAINING_LEVEL do
	local cost = math.floor(120 * 1.35 ^ (level - 1) + 0.5)
	TRAINING_CUMULATIVE[level + 1] = TRAINING_CUMULATIVE[level] + cost
end
local function trainingLevelOf(points)
	local level = 0
	while level < MAX_TRAINING_LEVEL
		and points >= TRAINING_CUMULATIVE[level + 2] do
		level = level + 1
	end
	return level
end
local function getEffectiveBaseSpeed()
	return RunService:IsStudio() and STUDIO_START_SPEED or BASE_WALKSPEED
end
local function speedCapOf(points)
	local cap = BASE_SPEED_CAP + trainingLevelOf(points) * SPEED_PER_LEVEL
	if RunService:IsStudio() then
		cap = math.max(cap, STUDIO_START_SPEED)
	end
	return math.min(MAX_SPEED, cap)
end
local RIVER_SLOW = 0.55     -- 川の中での速さの倍率

-- 買い物の価格（レベルが上がるごとの値段）
local SHOE_PRICES = { 1000, 10000, 100000, 1000000, 10000000, 100000000 } -- くつ（+2ずつ、最大Lv6。後半は億の単位）
-- 2026-12-28 達也「基地を広くするのとランニングマシンがすぐ最大になっちゃう」
-- → 段階ごとにしっかり貯める価格へ（1万→10万→100万→3,000万→3億）
local EXPAND_PRICES = { 10000, 100000, 1000000, 30000000, 300000000 }
-- 基地を広げる（v12で西へ2列追加: 24→30→36個）
local EXPAND_SLOTS = { 8, 12, 16, 24, 30, 36 }            -- 広さごとのスロット数
-- マシンも値上げ＋Lv6・Lv7を追加（2万→20万→200万→2,000万→2億→10億）
local MACHINE_PRICES = { 20000, 200000, 2000000, 20000000, 200000000, 1000000000 }
local MACHINE_MULT = { 1, 2, 3, 4.5, 6.5, 9, 12 }        -- マシンLvごとの効率（伸びは控えめ。2026-12-28 SALメモ）
local OMAMORI_PRICES = { 300, 800, 2000, 5000, 12000 }    -- おまもり（ほしい文字が出やすく）
local HINT_PRICES = { 100000, 300000, 1000000, 2000000, 5000000 } -- ヒント（段階制）
local SELL_MULTIPLIER = 30                                -- 売値 = 収入の何倍か
-- v12: お金の使い道（放置で溜まる前提。最上位は億単位、入口は安く）
-- ※ローカル変数200個制限のため、定数は1つのテーブルにまとめる
local V12 = {
	WALL_PRICES = { 20000000, 200000000, 2000000000 }, -- 石板の壁 18→24→30→36枚（2,000万→2億→20億）
	WALL_CAPS = { 18, 24, 30, 36 },
	WALL_COLS = { 3, 4, 5, 6 },
	SECOND_FLOOR_PRICE = 30000000, -- 二階建て3,000万円（熟語・ことわざ初完成なら無料）
	THIRD_FLOOR_PRICE = 500000000, -- 三階建て5億円
	-- 二階・三階ができたら、そのフロアにも文字が並ぶ（各12個）。
	-- 1階の枠（基地拡張で8〜36個）がいっぱいになったら二階、
	-- 二階もいっぱいになったら三階へ置かれる（2026-12-28 達也
	-- 「せっかく上にフロアができたら、そこに文字が並んでほしい」）。
	FLOOR_SLOTS = 12,
	DRAGON_PRICES = { 5000000, 20000000, 100000000, 500000000, 2000000000, 10 ^ 20 },
	-- 金の龍像（段階で大きく豪華に。最終段階は無量大数の龍像、1垓円）
	MONUMENT_PRICE_MULT = 500, -- 記念碑 = カテゴリボーナス×500
	ROOF_COLORS = { -- 屋根と旗の色（買い切り。持っている色は無料で付け替え）
		{ name = "あか", color = Color3.fromRGB(220, 60, 60), price = 5000 },
		{ name = "あお", color = Color3.fromRGB(60, 110, 230), price = 100000 },
		{ name = "みどり", color = Color3.fromRGB(60, 180, 90), price = 1000000 },
		{ name = "むらさき", color = Color3.fromRGB(150, 80, 220), price = 10000000 },
		{ name = "さくら", color = Color3.fromRGB(255, 150, 190), price = 50000000 },
		{ name = "きん", color = Color3.fromRGB(255, 200, 60), price = 200000000 },
	},
	ITEM_PRICES = { -- 消耗品（繰り返し買える）
		bell = 1000000, -- 🔔 黄金の空を呼ぶ鈴
		flute = 100000, -- 🎵 守り手が眠る笛
		radar = 5000000, -- 📡 文字レーダー（2026-12-28 達也「値段をもっと上げてもいい。1秒6000円の文字が出るとすぐ買えちゃう」→50万から500万円。ガチャ景品はそのまま）
		firework = 5000, -- 🎆 花火（入口価格）
		gild = 5000000, -- ✨ 金文字チケット
		-- ガチャ限定の消耗品（お店では売らない。値段は価値の目安）
		speed = 200000,  -- 👟 スピードのくつ下（60秒だけ速くなる）
		jump = 150000,   -- 🦘 ジャンプのくつ下（60秒だけ高く跳べる）
		shield = 300000, -- 🛡️ まもりのお守り（捕まっても1回だけ卵を落とさない）
		glowup = 200000, -- 🌟 光りの粉（180秒、卵の光りが2倍溜まる）
		income = 300000, -- 💰 収入アップ（300秒、収入2倍）
		wing = 50000000, -- 🪽 そらとぶ羽（伝説。1回だけ25秒飛べる）
		call = 50000000, -- 📣 欲しい文字を呼ぶボタン（伝説。1回使い切り）
		can = 100000, gum = 100000, squeeze = 100000, -- ガラクタ（ガチャのみ）
	},
	-- ガチャ（2026-12-28 達也「文字そのものが出ちゃうとゲームの意味が
	-- 変わるから、盗むのが有利になる何かがもらえるくらいがいい」）。
	-- 何が出るかは店の景品一覧で先に見える。引いた結果は全員に
	-- アナウンスされ、みんな同じものが見える（レア自慢ができる）。
	-- アクセサリーは体につけられて少し速くなる（1つだけ装備、上限+2）。
	-- 伝説（羽・呼ぶボタン）はそれぞれ1%（達也「ゲームバランスに
	-- 関わるから1%くらいでいい」）。
	GACHA_PRICE = 500000,      -- 1回50万円
	GACHA10_PRICE = 5000000,   -- 10連500万円（レア以上1つ確定）
	ACCESSORY_ORDER = { "socks", "hat", "wingsmall", "crown", "cape" },
	ACCESSORIES = {
		socks = { icon = "🧦", name = "はやてのくつ下", bonus = 1 },
		hat = { icon = "🎩", name = "かぜのぼうし", bonus = 1 },
		wingsmall = { icon = "🪽", name = "ちいさな羽", bonus = 2 },
		crown = { icon = "👑", name = "きんの王冠", bonus = 2 },
		cape = { icon = "🌈", name = "にじのマント", bonus = 2 },
	},
	GACHA_PRIZES = { -- {レア度, 確率%, 景品 {kind, 個数, 表示名, 短い名前}}
		{ rarity = "ふつう", icon = "⚪", rate = 58, items = {
			{ "firework", 3, "🎆 花火×3", "🎆花火×3" },
			{ "flute", 1, "🎵 守り手が眠る笛", "🎵笛" },
			{ "jump", 1, "🦘 ジャンプのくつ下", "🦘ジャンプ" },
		} },
		{ rarity = "レア", icon = "🔵", rate = 28, items = {
			{ "radar", 1, "📡 文字レーダー", "📡レーダー" },
			{ "speed", 1, "👟 スピードのくつ下", "👟スピード" },
			{ "glowup", 1, "🌟 光りの粉", "🌟光りの粉" },
			{ "acc:socks", 1, "🧦 はやてのくつ下（速さ+1）", "🧦くつ下+1" },
			{ "acc:hat", 1, "🎩 かぜのぼうし（速さ+1）", "🎩ぼうし+1" },
			{ "can", 1, "🥫 空き缶", "🥫空き缶" },
			{ "gum", 1, "🍬 噛んだガム", "🍬ガム" },
			{ "squeeze", 1, "🧽 スクイーズ", "🧽スクイーズ" },
		} },
		{ rarity = "激レア", icon = "🟣", rate = 10, items = {
			{ "shield", 1, "🛡️ まもりのお守り", "🛡️まもり" },
			{ "bell", 1, "🔔 黄金の空を呼ぶ鈴", "🔔鈴" },
			{ "income", 1, "💰 収入アップ", "💰収入" },
			{ "acc:wingsmall", 1, "🪽 ちいさな羽（速さ+2）", "🪽ちいさな羽+2" },
		} },
		{ rarity = "超激レア", icon = "🌟", rate = 2, items = {
			{ "gild", 1, "✨ 金文字チケット", "✨金文字" },
			{ "shield", 2, "🛡️ まもりのお守り×2", "🛡️まもり×2" },
			{ "acc:crown", 1, "👑 きんの王冠（速さ+2）", "👑王冠+2" },
			{ "acc:cape", 1, "🌈 にじのマント（速さ+2）", "🌈マント+2" },
		} },
		{ rarity = "伝説", icon = "👼", rate = 2, items = {
			{ "wing", 1, "🪽 そらとぶ羽（1回だけ25秒飛べる）", "🪽そらとぶ羽" },
			{ "call", 1, "📣 欲しい文字を呼ぶボタン", "📣呼ぶボタン" },
		} },
	},
	glowBoostUntil = {}, -- [player] = 光りの粉の期限（addGlowから参照）
	-- 実物のお店・組み合わせ台に行くと得する（2026-12-28 達也
	-- 「手元にボタンがあるから実際のお店や台に意味がなくなってる」
	-- →「実物だと得する形にして」）。手元ボタンは今まで通り使える。
	-- お店のカウンター前では全品2割引（ガチャ含む）。
	-- 自分の台の前では発見ボーナス2倍＋サイズ抽選が良くなる。
	SHOP_COUNTER = Vector3.new(-49, 0, 95.2), -- カウンターの位置
	SHOP_RADIUS = 18,      -- この距離以内なら「お店にいる」
	SHOP_DISCOUNT = 0.8,   -- お店価格は2割引
	BENCH_RADIUS = 16,     -- 自分の台からこの距離以内なら「台の前」
	BENCH_BONUS_MULT = 2,  -- 台の前では発見ボーナス2倍
	BENCH_SIZE_GLOW = 0.5, -- 台の前ではサイズ抽選が良くなる
	                       -- （巨大3.5%/特大11.5%/大きい23%/ふつう62%）
	ITEM_MAX = 99,
	BELL_COOLDOWN = 600, -- 鈴はサーバー全体で10分に1回まで
	BELL_EGG_RATE = 0.2, -- 鈴の黄金の空で金の卵が出る確率
	FLUTE_SLEEP = 4, -- 笛で守り手が眠る秒数
	FLUTE_RADIUS = 70,
	RADAR_LENGTH = 180, -- レーダーの持続秒数
	GILD_MULT = 50, -- 金文字化の収入倍率（×50乗算）
	GLOW_MULTS = { [0] = 1, [1] = 3, [2] = 10, [3] = 50 }, -- 光る本ボーナス（乗算）
	TREND_MULTS = { 5, 7, 10 }, -- トレンドお題ボーナス（乗算）
	TREND_CYCLE = 300, -- トレンド切替間隔（秒）
	TREND_ZONE_POOL = { "ひらがな", "1年生", "2年生", "3年生", "4年生", "5年生", "6年生", "最果て", "アルファベット", "アルファベット奥", "カタカナ" },
	currentTrend = { zoneName = "1年生", mult = 5 },
	-- 見えない落とし穴（2026-12-28 達也「ランダムに場所変えたらいいかな」
	-- 「意地悪なところに置いていいよw 草の中とかさw」）。
	-- サーバー開始時と夜明けごとに場所が変わる（下のrelocatePits）。
	-- 草むらの中・門や橋や壁の隙間の手前・逃げ道の途中など、
	-- 意地悪な場所を優先して抽選する。6個目はアルファベット側。
	-- ここにある座標は抽選に失敗したときの予備。手がかりの円と小石は
	-- 穴と一緒に移動する（草の中では見えにくくなる）。守り手は
	-- スクリプト移動なので落とし穴を無視して通る（落ちない）。
	-- （メイン関数のローカル変数上限を避けるためV12テーブルに入れている）
	PITS = {
		{ x = 185, z = -48 },  -- ひらがな→1年生、南側の近道
		{ x = 485, z = 40 },   -- 川1を渡った先、4年生エリア西の近道
		{ x = 745, z = -52 },  -- 5年生エリア東、南側の近道
		{ x = 888, z = 8 },    -- 6年生エリア西の近道
		{ x = 1045, z = -40 }, -- 6年生→最果て、南側の近道
		{ x = 805, z = -235 },  -- アルファベット側（北への逃げ道）
	},
	PIT_RADIUS = 4.2, -- この範囲に足を踏み入れると落ちる（見た目の円より少し小さい）
	-- 狭い隙間の壁: ジャンプ（高さ約7.2）では飛び越えられない高さにする。
	-- ツタのある場所だけ登れるが、登るのは遅い（隙間を通るのが最速）。
	WALL_HEIGHT = 14, -- 壁の高さ（旧7。走りながらの自動ジャンプでも越えられない）
	CLIMB_OFFSET = 18, -- ツタの位置（隙間から南北にこの距離。隙間から離して置く）
	CLIMB_WALKSPEED = 7.5, -- 登っている間のWalkSpeed上限（実際の登りはその70%＝約5.3/秒）
	-- 光る卵（2026-12-28 達也「守りてからたくさん逃げ回ると、
	--  レアな文字が出てくる確率が増す。光るのいいね」）。
	-- ルールは言わない。ぐるぐる逃げ回っていると卵が光りだす。
	-- ゲージ0〜1。段階は0.25/0.55/0.85で見た目が変わる。
	GLOW_STAGES = { 0.25, 0.55, 0.85 },
	GLOW_NEAR_DIST = 20,   -- この距離以内で守り手が近くにいると溜まる
	-- 溜まり方はかなり遅め（2026-12-28 達也「逃げ回って卵が
	-- 光り出すのがやっぱり早い。もっとたくさん逃げたら、やっと
	-- 光るぐらいがいい」）。
	-- ぐるぐる30秒でやっと段階1、段階2は技量イベントを重ねて
	-- 1分近く、最大段階はかなり長く逃げ回ったときだけ。
	GLOW_NEAR_RATE = 0.016, -- 最も近いときの溜まり方（/秒）
	GLOW_CHARGE_BONUS = 0.045, -- 突進を避けた
	GLOW_STUN_BONUS = 0.05,   -- 突進を壁などに当てて気絶させた
	GLOW_GRASS_BONUS = 0.035, -- 草むらで見失わせた
	GLOW_WALL_BONUS = 0.03,   -- 壁の隙間で振り切った
	GLOW_SHELTER_BONUS = 0.025, -- 小屋などに逃げ込んだ
	GLOW_NEARMISS_BONUS = 0.06, -- ギリギリ回避（ニアミス）ボーナス
	GLOW_NEARMISS_RANGE = 6.5,  -- 捕獲半径からこの距離以内で危険圏入り
	GLOW_NEARMISS_ESCAPE = 3.5, -- さらにこの距離だけ離れれば回避成功
	GLOW_NEARMISS_COOLDOWN = 4.0, -- ニアミス演出の連発防止秒数
	-- 怒った守り手が増える（2026-12-28 達也「逃げ回って卵を
	-- 光らせていると、守りてが怒って地面から守りてが生まれて
	-- 複数で追いかけてくる」）。光り段階2以上か怒りほぼ最大のまま
	-- 逃げ回り続けると、地面から追加の守り手が生まれる。
	-- 説明は出さない。追加は少し遅く、追跡が終われば地面に消える。
	EXTRA_GUARD_MAX = 2,        -- 追加は最大2体（合計3体まで）
	EXTRA_GUARD_FIRST = 4,      -- 条件が続いてから1体目が生まれる秒数
	EXTRA_GUARD_NEXT = 8,       -- 2体目までの追加秒数
	EXTRA_GUARD_SPEED = 0.92,   -- 追加の守り手の速さ（本家比）
	-- 花火の幸運（2026-12-28 琴美「花火に意味があってもいい。
	-- 打ち上げたら幸運度が上がってレアが出やすくなるとか」）。
	-- 120秒間、サイズ抽選とほしい文字の重みが光りゲージ換算で
	-- +0.35分良くなる（巨大1%→約2.8%、特大5%→約11%）。
	LUCK_LENGTH = 120,
	LUCK_GLOW = 0.35,
	LUCK_RADIUS = 80,           -- 花火の幸運アップが周囲のプレイヤーに届く範囲（スタッド）
	-- 夜（2026-12-28 達也「夜の意味が少し薄い。夜は守り手以外にも
	-- 邪魔するキャラが出る代わりに、レア文字が出る確率が増える」
	-- 「守り手が強くなる夜、この時間も昼と同じにしよう。もう少し
	-- 暗くして、ヘッドライト買うと少しだけ見やすくなる。サーチ
	-- ライトみたいに、自分が進む方向だけを照らす。夜は敵が強い
	-- けど、レアの確率があがる」）。
	-- 夜に盗んだ卵は光り換算+0.55（旧+0.3。サイズ抽選は巨大3.75%/
	-- 特大12.15%/大きい23.7%、中身の上方引き直し約38.5%）。
	-- 代わりに守り手が強くなり、コウモリもまとわりつく。
	NIGHT_GLOW = 0.55,
	NIGHT_GUARD_SPEED = 1.10, -- 夜の守り手の速さ（旧: 眠くて0.72倍）
	NIGHT_CHARGE_SPEED = 1.05, -- 夜の突進の速さ（旧0.8倍）
	NIGHT_CATCH_BONUS = 0.3, -- 夜の捕獲半径の上乗せ（v13.1で0.8→0.3に縮小）
	NIGHT_TEASE_MULT = 1.5, -- 夜はからかいで怒る速さが1.5倍
	NIGHT_GRASS_MULT = 1.3, -- 夜は草むらで見失わせるのに必要な距離
	-- あし／かばんレベルアップ（2026-12-28 達也が持ち込んだ提案を
	-- 既存のお金・店・セーブに統合。別建てのScoreは作らない。
	-- 購入は店パネルからのみ。同日達也の決定で画面上の専用ボタンは削除）。
	-- あしは恒久+1ずつLv5まで。くつ（+2ずつLv6）・訓練（+16）と重なるが、
	-- 値段を高くして序盤から速くなりすぎないようにし、速さ上限は49。
	-- 追跡加速（最終的にプレイヤー速度の1.08倍以上）があるので、
	-- 直線ではいずれ追いつかれる。技量で逃げる前提は崩れない。
	LEG_PRICES = { 500000, 2000000, 8000000, 30000000, 100000000 },
	-- かばんは同時に運べる卵が1個ずつ増えて最大5個。複数運ぶと
	-- 盗んだ巣の守り手がそれぞれ追いかけてきて、捕まれば全部落とし、
	-- 2個目からは1個ごとに少し足が遅くなる（重さ）。リスクと引き換え。
	CARRY_PRICES = { 300000, 1500000, 7000000, 30000000 },
	CARRY_SLOW = { 0.8, 1.1, 1.4, 1.8 }, -- 2個目以降、卵が増えるほど1個あたり重い（累計-0.8/-1.9/-3.3/-5.1）
	HEADLIGHT_PRICE = 1000000, -- 🔦 ヘッドライト100万円（買い切り。夜に自動点灯。2026-12-28 達也「高すぎたね、100万円だね」）
	-- ヘッドライト改造（2026-12-28 SALメモ）: 距離と範囲を合計10回まで。
	-- 初期42/34度、距離+6/回・範囲+5度/回。5/5で72/59度。
	HEADLIGHT_MOD_PRICES = { 5000000, 10000000, 20000000, 40000000,
		80000000, 150000000, 300000000, 600000000, 1200000000, 2500000000 },
	HEADLIGHT_RESET_PRICE = 50000000,
	-- 合成手数料（結果の収入ランクで決まる。2026-12-28 SALメモ）
	SYNTH_FEES = { { 60, 500 }, { 300, 2500 }, { 700, 15000 },
		{ math.huge, 100000 } },
	BAT_MAX_PER_PLAYER = 2, -- 夜に卵を運ぶ人1人あたりのコウモリ上限
	BAT_SLOW_MULT = 0.75,   -- まとわりつかれた間の足の速さ
	BAT_SLOW_TIME = 2.0,    -- 遅くなる秒数
	BAT_HIT_COOLDOWN = 7,   -- 同じコウモリが次に邪魔できるまでの秒数
	-- 守り手が手を伸ばす（2026-12-28 達也）。近くに来たら前足を
	-- 伸ばして捕まえようとし、その瞬間だけ捕獲範囲が少し広がる。
	-- 正面にいる場合だけ効くので、横へ切り返せば避けられる。
	REACH_TIME = 0.45,      -- 手を伸ばしている秒数
	REACH_BONUS = 0.6,      -- その間の捕獲半径の上乗せ（v13.1で1.6→0.6に縮小）
	-- 追跡が長引くほど守り手が速くなる（2026-12-28 達也「逃げ回れば
	-- 逃げ回るほど、守り手のスピードも上がる。最終的にはテクニックで
	-- 逃げるしかなくなる」「振り切れないじゃなくて、追いつかれちゃう」）。
	-- ただし普通に安全地帯へ逃げるだけなら怒らないし加速もしない
	-- （2026-12-28 達也「普通に逃げるだけなら守りては何もしないで
	-- ただ追いかけるだけ。フィールドを逆向きに走ったり、途中で
	-- 止まったり、守りてをからかうようなことしたら一気に怒り出す」）。
	-- 逆向き・停止・近くをぐるぐる／すれ違う、で一気に怒りが溜まり、
	-- 追跡加速も進む。横へ迂回するだけなら少しだけ溜まる。
	-- 最大では通常速度+12%かつプレイヤー速度の1.08倍以上になり、
	-- 直線では追いつかれる。草むら・避難所ではゆっくり冷める。
	-- 安全地帯・捕獲・見失いでリセット。怒りとは別に重なる。
	ENDURANCE_START = 20,   -- 加速が始まる追跡秒数
	ENDURANCE_FULL = 100,   -- 最大になる追跡秒数
	ENDURANCE_MULT = 0.12,  -- 最大で通常速度に上乗せする割合
	ENDURANCE_CAP = 1.08,   -- 最大速度の下限（プレイヤー速度比）
	-- 合成した文字の分解（2026-12-28 達也「高額でいいから、合成した
	-- 文字を分解できる機能があるといい」「取ってきたエリアごとに、
	-- より難しいエリア用の分解のスパナみたいな工具じゃないと分解
	-- できない。エリアごとに金額が違う。各エリアで30分くらい
	-- 遊んでたら1つ買えるくらい」）。
	-- 並べた言葉・石板を壊すのは今まで通り無料。ためす・合体で
	-- 生まれた言葉・石板は、材料の中で一番難しいエリア用の
	-- スパナを持っていないと分解できない。スパナは2回まで使える
	-- 消耗品（2026-12-28 達也「スパナ無限はサービスしすぎ、2回まで。
	-- お金を稼ぎたいきっかけがないとどんどん溜まる」）。
	-- 分解そのものの料金は無料。
	-- 値段はエリアの収入単価×約2万（=30分×そのエリアの文字
	-- 約10個分の収入）が目安。奥のエリアほど高い。
	WRENCH_PRICES = { 40000, 200000, 500000, 1000000,
		2000000, 4000000, 8000000, 16000000, 1200000, 3600000, 1600000 },
	WRENCH_USES = 2, -- スパナ1つで分解できる回数
	-- エリアごとの個性（2026-12-28 達也「エリア毎に個性はつけたいな。
	-- 最初は草原、砂漠、雪、いわば、海岸、海とか。最果ては不思議な空間」）。
	-- x1〜x2は門の位置で区切る。地面・丘・草むら・景色の色はここで決まる。
	THEMES = {
		{ name = "草原", x1 = 10, x2 = 242, stud = true,
			ground = Color3.fromRGB(36, 121, 32),
			material = Enum.Material.Glacier,
			hill = Color3.fromRGB(95, 185, 95),
			grassBase = Color3.fromRGB(60, 150, 70),
			blade = Color3.fromRGB(45, 160, 60),
			leaf = Color3.fromRGB(50, 155, 60),
			trunk = Color3.fromRGB(120, 80, 45),
			rock = Color3.fromRGB(140, 140, 150),
			accent = Color3.fromRGB(255, 170, 200), flowers = true,
			pit = Color3.fromRGB(96, 158, 88) },
		{ name = "森林", x1 = 242, x2 = 467, stud = true,
			ground = Color3.fromRGB(27, 94, 38),
			material = Enum.Material.Glacier,
			hill = Color3.fromRGB(62, 140, 70),
			grassBase = Color3.fromRGB(40, 118, 56),
			blade = Color3.fromRGB(36, 138, 58),
			leaf = Color3.fromRGB(34, 122, 52),
			trunk = Color3.fromRGB(96, 64, 38),
			rock = Color3.fromRGB(122, 126, 118),
			accent = Color3.fromRGB(255, 190, 120), flowers = true,
			pit = Color3.fromRGB(70, 120, 66) },
		{ name = "海岸", x1 = 467, x2 = 692,
			ground = Color3.fromRGB(238, 214, 155),
			material = Enum.Material.Sand,
			hill = Color3.fromRGB(245, 226, 178),
			grassBase = Color3.fromRGB(196, 202, 122),
			blade = Color3.fromRGB(122, 182, 92),
			leaf = Color3.fromRGB(62, 182, 112),
			trunk = Color3.fromRGB(150, 112, 70),
			rock = Color3.fromRGB(186, 174, 152),
			accent = Color3.fromRGB(255, 150, 90), flowers = true,
			pit = Color3.fromRGB(196, 164, 104) },
		{ name = "砂漠", x1 = 692, x2 = 917,
			ground = Color3.fromRGB(232, 176, 96),
			material = Enum.Material.Sand,
			hill = Color3.fromRGB(242, 192, 112),
			grassBase = Color3.fromRGB(204, 160, 82),
			blade = Color3.fromRGB(172, 162, 72),
			leaf = Color3.fromRGB(92, 162, 82),
			trunk = Color3.fromRGB(140, 104, 62),
			rock = Color3.fromRGB(192, 142, 92),
			accent = Color3.fromRGB(214, 150, 70),
			pit = Color3.fromRGB(190, 132, 66) },
		{ name = "洞窟", x1 = 917, x2 = 1142,
			ground = Color3.fromRGB(78, 72, 80),
			material = Enum.Material.Slate,
			hill = Color3.fromRGB(100, 94, 104),
			grassBase = Color3.fromRGB(66, 104, 92),
			blade = Color3.fromRGB(72, 168, 148),
			leaf = Color3.fromRGB(52, 110, 84),
			trunk = Color3.fromRGB(84, 70, 62),
			rock = Color3.fromRGB(92, 88, 100),
			accent = Color3.fromRGB(130, 225, 255),
			pit = Color3.fromRGB(58, 54, 64) },
		{ name = "雪", x1 = 1142, x2 = 1367,
			ground = Color3.fromRGB(238, 245, 252),
			material = Enum.Material.Snow,
			hill = Color3.fromRGB(232, 240, 250),
			grassBase = Color3.fromRGB(188, 218, 236),
			blade = Color3.fromRGB(198, 230, 246),
			leaf = Color3.fromRGB(222, 240, 250),
			trunk = Color3.fromRGB(96, 66, 44),
			rock = Color3.fromRGB(198, 214, 230),
			accent = Color3.fromRGB(150, 210, 245),
			pit = Color3.fromRGB(168, 196, 220) },
		{ name = "火山", x1 = 1367, x2 = 1592,
			ground = Color3.fromRGB(92, 58, 48),
			material = Enum.Material.Basalt,
			hill = Color3.fromRGB(122, 74, 56),
			grassBase = Color3.fromRGB(82, 62, 56),
			blade = Color3.fromRGB(152, 92, 62),
			leaf = Color3.fromRGB(62, 46, 42),
			trunk = Color3.fromRGB(48, 38, 36),
			rock = Color3.fromRGB(56, 48, 52),
			accent = Color3.fromRGB(255, 110, 40),
			pit = Color3.fromRGB(66, 42, 36) },
		{ name = "最果て", x1 = 1592, x2 = 1855,
			ground = Color3.fromRGB(66, 48, 116),
			material = Enum.Material.Slate,
			hill = Color3.fromRGB(94, 72, 152),
			grassBase = Color3.fromRGB(92, 62, 162),
			blade = Color3.fromRGB(152, 102, 255),
			leaf = Color3.fromRGB(142, 92, 232),
			trunk = Color3.fromRGB(70, 54, 96),
			rock = Color3.fromRGB(102, 86, 142),
			accent = Color3.fromRGB(120, 230, 255),
			pit = Color3.fromRGB(50, 36, 92) },
		-- アルファベット（3年生エリア横・南へ広げた同レベルの道）
		{ name = "アルファベット", x1 = 695, x2 = 915,
			ground = Color3.fromRGB(135, 206, 250),
			material = Enum.Material.SmoothPlastic,
			hill = Color3.fromRGB(170, 225, 255),
			grassBase = Color3.fromRGB(110, 200, 240),
			blade = Color3.fromRGB(255, 255, 255),
			leaf = Color3.fromRGB(120, 210, 250),
			trunk = Color3.fromRGB(150, 110, 70),
			rock = Color3.fromRGB(240, 240, 250),
			accent = Color3.fromRGB(255, 120, 160), flowers = true,
			pit = Color3.fromRGB(90, 170, 220) },
		-- アルファベット奥（3年生エリア横・アルファベットの南に続く道）
		{ name = "アルファベット奥", x1 = 695, x2 = 915,
			ground = Color3.fromRGB(165, 170, 250),
			material = Enum.Material.SmoothPlastic,
			hill = Color3.fromRGB(190, 195, 255),
			grassBase = Color3.fromRGB(140, 150, 235),
			blade = Color3.fromRGB(255, 255, 255),
			leaf = Color3.fromRGB(170, 170, 250),
			trunk = Color3.fromRGB(120, 90, 80),
			rock = Color3.fromRGB(230, 230, 250),
			accent = Color3.fromRGB(255, 205, 60), flowers = true,
			pit = Color3.fromRGB(110, 120, 210) },
		-- カタカナ（4年生エリア横・北へ広げた同レベルの道）
		{ name = "カタカナ", x1 = 920, x2 = 1140,
			ground = Color3.fromRGB(255, 214, 165),
			material = Enum.Material.SmoothPlastic,
			hill = Color3.fromRGB(255, 190, 140),
			grassBase = Color3.fromRGB(240, 180, 120),
			blade = Color3.fromRGB(255, 255, 255),
			leaf = Color3.fromRGB(255, 170, 120),
			trunk = Color3.fromRGB(150, 110, 70),
			rock = Color3.fromRGB(250, 240, 230),
			accent = Color3.fromRGB(230, 80, 90), flowers = true,
			pit = Color3.fromRGB(220, 170, 120) },
	},
	CORE = {
		WAREHOUSE_BASE_CAP = 12,
		DICT_FIRST_PAGE = "合言葉をつくると、次のエリアが開きます。\n\n新しいエリアの漢字は、\nこの辞書に自動で追加されます。\n\n作りたい漢字を見つけて、合体に挑戦しよう！",
		HIRAGANA_50 = {
			"あ","い","う","え","お","か","き","く","け","こ",
			"さ","し","す","せ","そ","た","ち","つ","て","と",
			"な","に","ぬ","ね","の","は","ひ","ふ","へ","ほ",
			"ま","み","む","め","も","や","ゆ","よ","ら","り",
			"る","れ","ろ","わ","を","ん"
		},
		KANJI_BY_READING = {},
		AREA_KANJI_LIST = {},
		ZONE_HIRA_POOL = {},
		BUYOUT_BASE_BY_ZONE = {
			[1] = 1e6, [2] = 5e6, [3] = 2e7, [4] = 1e9,
			[5] = 1e11, [6] = 1e13, [7] = 1e16, [8] = 1e18,
			[9] = 1e14, [10] = 1e17, [11] = 1e15,
		},
		lastDictReady = {},
	},
}

function V12.floorIncomeMult(state)
	if not state then return 1 end
	local mult = 1
	if state.secondFloor then
		mult = mult * 10
	end
	if state.thirdFloor then
		mult = mult * 100
	end
	return mult
end

function V12.trendBonusMult(base, ownerState)
	local tr = V12.currentTrend
	if not tr or not tr.zoneName then return 1 end
	local target = tr.zoneName
	if ownerState and ownerState.tablets and #ownerState.tablets > 0 then
		return tr.mult or 5
	end
	if base and base.slots then
		for _, slot in ipairs(base.slots) do
			if slot.pet and slot.pet.hatched and slot.pet.zoneName == target then
				return tr.mult or 5
			end
		end
	end
	return 1
end

-- 座標xがどのエリアのテーマか（安全地帯は草原扱い）
local function themeOf(x, z)
	if z and z > 110 then
		return V12.THEMES[11], 11 -- 北のカタカナエリア
	elseif z and z < -275 then
		return V12.THEMES[10], 10 -- アルファベット奥
	elseif z and z < -110 then
		return V12.THEMES[9], 9 -- 南のアルファベットエリア
	end
	for index = 1, 8 do
		local theme = V12.THEMES[index]
		if x < theme.x2 then
			return theme, index
		end
	end
	return V12.THEMES[8], 8
end

-- お金の表示: 日本式の大きな単位（万〜無量大数）でスッキリ表示。
-- 例: 1234→「1,234」、35000000000000000→「3.5京」、10^62→「100那由多」。
local function formatMoney(amount)
	local MONEY_UNITS = {
		{ 10 ^ 68, "無量大数" }, { 10 ^ 64, "不可思議" },
		{ 10 ^ 60, "那由多" }, { 10 ^ 56, "阿僧祇" },
		{ 10 ^ 52, "恒河沙" }, { 10 ^ 48, "極" }, { 10 ^ 44, "載" },
		{ 10 ^ 40, "正" }, { 10 ^ 36, "澗" }, { 10 ^ 32, "溝" },
		{ 10 ^ 28, "穣" }, { 10 ^ 24, "𥝱" }, { 10 ^ 20, "垓" },
		{ 10 ^ 16, "京" }, { 10 ^ 12, "兆" }, { 10 ^ 8, "億" },
		{ 10 ^ 4, "万" }, { 1, "" },
	}
	local function commaNumber(n)
		local text = tostring(math.floor(n))
		local result = ""
		while #text > 3 do
			result = "," .. string.sub(text, -3) .. result
			text = string.sub(text, 1, -4)
		end
		return text .. result
	end
	amount = math.floor(math.abs(amount or 0) + 0.5)
	if amount == 0 then
		return "0"
	end
	if amount < 10000 then
		return commaNumber(amount)
	end
	for idx, unit in ipairs(MONEY_UNITS) do
		if unit[1] > 1 and amount >= unit[1] * (1 - 1e-12) then
			local val = amount / unit[1]
			if idx == 1 then
				if val >= 100 then
					return commaNumber(math.floor(val + 0.5)) .. unit[2]
				end
				local r = math.floor(val * 10 + 0.5) / 10
				if r == math.floor(r) then
					return tostring(math.floor(r)) .. unit[2]
				end
				return string.format("%.1f%s", r, unit[2])
			end
			local rounded = math.floor(val * 10 + 0.5) / 10
			if rounded >= 10000 and idx > 1 then
				local nextUnit = MONEY_UNITS[idx - 1]
				return "1" .. nextUnit[2]
			end
			if rounded >= 100 then
				return commaNumber(math.floor(val + 0.5)) .. unit[2]
			end
			if rounded == math.floor(rounded) then
				return tostring(math.floor(rounded)) .. unit[2]
			end
			return string.format("%.1f%s", rounded, unit[2])
		end
	end
	return commaNumber(amount)
end
local FUSION_JACKPOT_RATE = 0.008                         -- 合体の大当たり確率（0.8%）

-- [player] = 1個目の卵 { source, kanji, eggPart, glowGauge, eggs }
-- eggs は運んでいる卵全部のリスト（1個目自身を含む）。かばんLvで
-- 最大5個まで運べる。守り手・怒り・光りの基準は1個目（主卵）で、
-- 2個目以降の巣の守り手もそれぞれ追いかけてくる。
local carrying = {}

function V12.carryCap(state)
	return 1 + ((state and state.carryLevel) or 0)
end

function V12.carryCount(player)
	local carried = carrying[player]
	if not carried then
		return 0
	end
	return carried.eggs and #carried.eggs or 1
end

-- その守り手が、運んでいるどれかの卵の巣の守り手か
function V12.isEggGuard(carried, guard)
	if not carried or not guard then
		return false
	end
	if carried.guard == guard then
		return true
	end
	for _, egg in ipairs(carried.eggs or {}) do
		if egg.guard == guard then
			return true
		end
	end
	return false
end

-- 大きさ抽選（孵化・組み合わせ・合体で生まれる文字）
-- 確率: ふつう78% / 大きい16% / 特大5% / 巨大1%
local SIZE_TIERS = {
	-- tier0「ちいさい」はサイズ抽選では出ない特別サイズ。
	-- 英語の単語を作ったときに生まれる対の漢字だけがこの大きさ
	-- （2026-12-28 達也「英語で文字を作れたら、一番小さい漢字が
	-- 生まれる。普通より小さいやつね」）。収入も1/4。
	[0] = { name = "ちいさい", scale = 0.55, mult = 0.25 },
	{ name = "ふつう", scale = 1, mult = 1 },
	{ name = "大きい", scale = 1.35, mult = 2 },
	{ name = "特大", scale = 1.7, mult = 4 },
	{ name = "巨大", scale = 2.2, mult = 10 },
}
local function rollSizeTier(glow)
	-- glow（光りゲージ0〜1）が高いほど大きい文字が出やすい。
	-- 通常: 巨大1% / 特大5% / 大きい16% / ふつう78%
	-- 最大: 巨大6% / 特大18% / 大きい30% / ふつう46%
	local g = math.clamp(glow or 0, 0, 1)
	local roll = math.random()
	if roll < 0.01 + 0.05 * g then
		return 4
	elseif roll < 0.06 + 0.18 * g then
		return 3
	elseif roll < 0.22 + 0.32 * g then
		return 2
	end
	return 1
end

-- 光る卵の見た目。金の卵（金色＋光の柱）と見分けがつくよう、
-- こちらは白〜水色の光と星屑で、段階が上がるほど強くなる。
-- 説明文は出さない。気づいた人が「あれ？光ってる」と思う形。
function V12.glowStageOf(gauge)
	local stage = 0
	for i, threshold in ipairs(V12.GLOW_STAGES) do
		if (gauge or 0) >= threshold then
			stage = i
		end
	end
	return stage
end

function V12.applyGlowVisual(egg, stage, keepMaterial)
	if not egg or not egg.Parent then
		return
	end
	local light = egg:FindFirstChild("GlowLight")
	local sparkles = egg:FindFirstChild("GlowSparkles")
	if stage <= 0 then
		if light then light:Destroy() end
		if sparkles then sparkles:Destroy() end
		return
	end
	if not light then
		light = Instance.new("PointLight")
		light.Name = "GlowLight"
		light.Color = Color3.fromRGB(190, 235, 255)
		light.Parent = egg
	end
	if not sparkles then
		sparkles = Instance.new("Sparkles")
		sparkles.Name = "GlowSparkles"
		sparkles.SparkleColor = Color3.fromRGB(220, 245, 255)
		sparkles.Parent = egg
	end
	-- 弱い光 → 強い光 → 白く輝く（金の卵の金色とは違う色）
	light.Range = ({ 10, 17, 26 })[stage]
	light.Brightness = ({ 0.9, 1.8, 3.0 })[stage]
	if stage >= 3 and not keepMaterial then
		egg.Material = Enum.Material.Neon
	end
end

-- 運搬中の卵に光りを足す。段階が上がったときだけ見た目を更新する。
function V12.addGlow(player, amount)
	local carried = carrying and carrying[player]
	if not carried or amount <= 0 then
		return
	end
	if (V12.glowBoostUntil[player] or 0) > os.clock() then
		amount = amount * 2 -- 🌟 光りの粉
	end
	-- 運んでいる卵全部に同じだけ光りが溜まる（主卵の守り手基準で
	-- 溜まるので、守り手の人数分だけ速くはならない）
	for _, egg in ipairs(carried.eggs or { carried }) do
		egg.glowGauge = math.min(1, (egg.glowGauge or 0) + amount)
		local stage = V12.glowStageOf(egg.glowGauge)
		if stage ~= (egg.glowStage or 0) then
			egg.glowStage = stage
			local golden = egg.nest and egg.nest.def
				and egg.nest.def.golden
			V12.applyGlowVisual(egg.eggPart, stage, golden)
		end
	end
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
-- 守り手の速さは2026-12-28に達也の要望で全体に+1〜2（スリル寄り）。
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
		name = "ひらがな", x = 126, guardSpeed = 20.5, income = 2, guardKind = "cat",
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
		name = "1年生", x = 355, guardSpeed = 25, income = 10, guardKind = "dog",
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
		name = "2年生", x = 580, guardSpeed = 28, income = 40, guardKind = "bird",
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
				kanji = chars({ "図", "書", "楽", "心", "思", "草", "上", "年", "団", "判", "井" },
					{ ["図"] = "ず", ["書"] = "しょ", ["楽"] = "たのしい", ["心"] = "こころ", ["思"] = "おもう", ["草"] = "くさ", ["上"] = "うえ", ["年"] = "とし", ["団"] = "だん", ["判"] = "はん", ["井"] = "い" }) },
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
		name = "3年生", x = 805, guardSpeed = 31, income = 200, guardKind = "fox",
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
				kanji = chars({ "岸", "銀", "院", "写", "真", "期", "会", "同", "体" },
					{ ["岸"] = "きし", ["銀"] = "ぎん", ["院"] = "いん", ["写"] = "うつす", ["真"] = "まこと", ["期"] = "き", ["会"] = "かい", ["同"] = "どう", ["体"] = "たい" }) },
			{ label = "fox", z = 70,
				kanji = chars({ "族", "虹", "兎", "庫", "湖", "猿", "落", "蛙", "鬼", "棒" },
					{ ["族"] = "ぞく", ["虹"] = "にじ", ["兎"] = "うさぎ", ["庫"] = "くら", ["湖"] = "みずうみ", ["猿"] = "さる", ["落"] = "おちる", ["蛙"] = "かえる", ["鬼"] = "おに", ["棒"] = "ぼう" }) },
			{ label = "fox", z = 88,
				kanji = chars({ "祭", "酒", "守", "神", "深" },
					{ ["祭"] = "まつり", ["酒"] = "さけ", ["守"] = "まもる", ["神"] = "かみ", ["深"] = "ふかい" }) },
		},
	},
	{
		name = "4年生", x = 1030, guardSpeed = 35, income = 1000, guardKind = "bear",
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
				kanji = chars({ "達", "清", "静", "席", "積", "七", "転", "八", "起", "進", "歩" },
					{ ["達"] = "たつ", ["清"] = "きよい", ["静"] = "しずか", ["席"] = "せき", ["積"] = "つむ", ["七"] = "なな", ["転"] = "ころぶ", ["八"] = "はち", ["起"] = "おきる", ["進"] = "すすむ", ["歩"] = "あるく" }) },
			{ label = "bear", z = 70,
				kanji = chars({ "折", "節", "説", "浅", "戦" },
					{ ["折"] = "おる", ["節"] = "ふし", ["説"] = "せつ", ["浅"] = "あさい", ["戦"] = "たたかう" }) },
			{ label = "bear", z = 88,
				kanji = chars({ "嵐", "虎", "孫", "帯", "隊" },
					{ ["嵐"] = "あらし", ["虎"] = "とら", ["孫"] = "まご", ["帯"] = "おび", ["隊"] = "たい" }) },
		},
	},
	{
		name = "5年生", x = 1255, guardSpeed = 39, income = 5000, guardKind = "wolf",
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
		name = "6年生", x = 1480, guardSpeed = 44.5, income = 30000, guardKind = "tiger",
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
		name = "最果て", x = 1723, guardSpeed = 54, income = 200000, guardKind = "dragon",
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
	{
		-- アルファベットエリア（3年生エリア横・南へ広げた同レベルの道）
		name = "アルファベット", x = 805, z = -200, guardSpeed = 32,
		income = 2000000, guardKind = "lion",
		color = Color3.fromRGB(135, 206, 250),
		nests = {
			{ label = "lion", z = -80,
				kanji = chars({ "A", "B", "C", "D", "E" },
					{ ["A"] = "エー", ["B"] = "ビー", ["C"] = "シー", ["D"] = "ディー", ["E"] = "イー" }) },
			{ label = "lion", z = -55,
				kanji = chars({ "F", "G", "H", "I", "J" },
					{ ["F"] = "エフ", ["G"] = "ジー", ["H"] = "エイチ", ["I"] = "アイ", ["J"] = "ジェー" }) },
			{ label = "lion", z = -30,
				kanji = chars({ "K", "L", "M", "N", "O" },
					{ ["K"] = "ケー", ["L"] = "エル", ["M"] = "エム", ["N"] = "エヌ", ["O"] = "オー" }) },
			{ label = "lion", z = -5,
				kanji = chars({ "P", "Q", "R", "S", "T" },
					{ ["P"] = "ピー", ["Q"] = "キュー", ["R"] = "アール", ["S"] = "エス", ["T"] = "ティー" }) },
		},
	},
	{
		-- アルファベット奥（3年生エリア横・アルファベットの南に続く道）
		name = "アルファベット奥", x = 805, z = -365, guardSpeed = 39,
		income = 20000000, guardKind = "eagle",
		color = Color3.fromRGB(180, 160, 255),
		nests = {
			{ label = "eagle", z = -55,
				kanji = chars({ "U", "V", "W" },
					{ ["U"] = "ユー", ["V"] = "ブイ", ["W"] = "ダブリュー" }) },
			{ label = "eagle", z = -25,
				kanji = chars({ "X", "Y", "Z" },
					{ ["X"] = "エックス", ["Y"] = "ワイ", ["Z"] = "ゼット" }) },
			{ label = "eagle", z = 5,
				kanji = chars({ "A", "E", "I", "O" },
					{ ["A"] = "エー", ["E"] = "イー", ["I"] = "アイ", ["O"] = "オー" }) },
			{ label = "eagle", z = 35,
				kanji = chars({ "Q", "J", "S", "T" },
					{ ["Q"] = "キュー", ["J"] = "ジェー", ["S"] = "エス", ["T"] = "ティー" }) },
		},
	},
	{
		-- カタカナエリア（4年生エリア横・北へ広げた同レベルの道）
		name = "カタカナ", x = 1030, z = 200, guardSpeed = 34,
		income = 200000000, guardKind = "panda",
		color = Color3.fromRGB(255, 214, 165),
		nests = {
			{ label = "panda", z = -80,
				kanji = chars({ "ア", "イ", "ウ", "エ", "オ", "ー" }) },
			{ label = "panda", z = -55,
				kanji = chars({ "カ", "キ", "ク", "ケ", "コ",
					"サ", "シ", "ス", "セ", "ソ" }) },
			{ label = "panda", z = -30,
				kanji = chars({ "タ", "チ", "ツ", "テ", "ト",
					"ナ", "ニ", "ヌ", "ネ", "ノ" }) },
			{ label = "panda", z = -5,
				kanji = chars({ "ハ", "ヒ", "フ", "ヘ", "ホ",
					"マ", "ミ", "ム", "メ", "モ" }) },
			{ label = "panda", z = 20,
				kanji = chars({ "ヤ", "ユ", "ヨ", "ラ", "リ", "ル",
					"レ", "ロ", "ワ", "ン", "ャ", "ュ", "ョ", "ッ",
					"ィ", "ペ", "ギ", "ド", "ジ", "プ", "ゼ", "ダ",
					"ブ", "バ", "ビ", "パ", "ベ", "デ", "ゴ" }) },
		},
	},
}

-- ===== コアシステム刷新（v16: ひらがな生成・辞書・買取・倉庫・増築リセット・経済調整）=====
do
	local CORE = V12.CORE
	CORE.HIRA_BASE_MAP = {
		["が"]="か",["ぎ"]="き",["ぐ"]="く",["げ"]="け",["ご"]="こ",
		["ざ"]="さ",["じ"]="し",["ず"]="す",["ぜ"]="せ",["ぞ"]="そ",
		["だ"]="た",["ぢ"]="ち",["づ"]="つ",["っ"]="つ",["で"]="て",["ど"]="と",
		["ば"]="は",["ぱ"]="は",["び"]="ひ",["ぴ"]="ひ",["ぶ"]="ふ",["ぷ"]="ふ",
		["べ"]="へ",["ぺ"]="へ",["ぼ"]="ほ",["ぽ"]="ほ",
		["ぁ"]="あ",["ぃ"]="い",["ぅ"]="う",["ぇ"]="え",["ぉ"]="お",
		["ゃ"]="や",["ゅ"]="ゆ",["ょ"]="よ",["ゎ"]="わ",
	}
	function CORE.isHiraganaChar(ch)
		if type(ch) ~= "string" then return false end
		local cp = utf8.codepoint(ch)
		return cp ~= nil and cp >= 0x3041 and cp <= 0x3096
	end
	function CORE.normalizeHiraForPool(ch)
		return CORE.HIRA_BASE_MAP[ch] or ch
	end
	function CORE.buildIndexes()
		CORE.KANJI_BY_READING = {}
		CORE.AREA_KANJI_LIST = {}
		CORE.ZONE_HIRA_POOL = {}
		local seenByZone = {}
		local hiraSeenByZone = {}
		for zIdx = 2, 8 do
			local z = ZONES[zIdx]
			if z then
				CORE.AREA_KANJI_LIST[zIdx] = {}
				CORE.ZONE_HIRA_POOL[zIdx] = {}
				seenByZone[zIdx] = {}
				hiraSeenByZone[zIdx] = {}
				for _, nest in ipairs(z.nests or {}) do
					for _, pair in ipairs(nest.kanji or {}) do
						local ch, reading = pair[1], pair[2] or ""
						if ch and reading ~= "" and not seenByZone[zIdx][ch] then
							seenByZone[zIdx][ch] = true
							local info = {
								char = ch,
								reading = reading,
								zoneIndex = zIdx,
								income = z.income or 10,
							}
							table.insert(CORE.AREA_KANJI_LIST[zIdx], info)
							CORE.KANJI_BY_READING[reading] = CORE.KANJI_BY_READING[reading] or {}
							table.insert(CORE.KANJI_BY_READING[reading], info)
							for _, cp in utf8.codes(reading) do
								local hc = utf8.char(cp)
								if CORE.isHiraganaChar(hc) then
									local baseHc = CORE.normalizeHiraForPool(hc)
									if not hiraSeenByZone[zIdx][baseHc] then
										hiraSeenByZone[zIdx][baseHc] = true
										table.insert(CORE.ZONE_HIRA_POOL[zIdx], { baseHc, baseHc })
									end
								end
							end
						end
					end
				end
			end
		end
	end
	CORE.buildIndexes()

	function CORE.warehouseCap(state)
		local expand = (state and state.expand) or 0
		return CORE.WAREHOUSE_BASE_CAP + expand * 4
	end

	function CORE.economyPriceMult(state, moneyVal)
		local mult = 1
		if state then
			mult = mult * (1 + (state.expand or 0) * 0.35)
			if state.secondFloor then mult = mult * 1.8 end
			if state.thirdFloor then mult = mult * 3.0 end
			mult = mult * (1 + (state.dragonLevel or 0) * 0.25)
		end
		-- 所持金が兆〜垓規模に膨らんだ際の購入価格変動制（超インフレ抑制）
		local m = moneyVal or 0
		if m >= 10 ^ 12 then
			local logExcess = math.max(0, math.log10(m) - 12)
			mult = mult * (1 + logExcess * 0.6)
		end
		return mult
	end

	function CORE.buyoutPrice(char, zoneIndex, state, moneyVal)
		local base = CORE.BUYOUT_BASE_BY_ZONE[zoneIndex or 2] or 1000
		local mult = CORE.economyPriceMult(state, moneyVal)
		local restored = state and state.prevBuyoutCount or 0
		return math.max(100, math.floor(base * mult * (1 + restored * 0.05) + 0.5))
	end

	function CORE.restorationCost(entry, state)
		if not entry then return 0 end
		-- 基本コスト（元の稼ぎの1.1倍）＋大きさ/金文字等の追加コスト＋買取状態復元コスト
		local origIncome = entry.baseIncome or entry.income or 10
		local baseCost = math.floor(origIncome * 1.1 + 0.5)
		local extra = 0
		if (entry.sizeTier or 1) > 1 then
			extra = extra + origIncome * ((entry.sizeTier or 1) - 1) * 0.5
		end
		if entry.gilded then
			extra = extra + origIncome * 5
		end
		if state and state.purchasedKanji and state.purchasedKanji[entry.char] then
			extra = extra + math.floor((CORE.BUYOUT_BASE_BY_ZONE[entry.zoneIndex or 2] or 1000) * 0.5)
		end
		return math.floor(baseCost + extra + 0.5)
	end

	function CORE.isZoneUnlocked(player, zIdx)
		if zIdx <= 1 then return true end
		local state = CORE._playerState and CORE._playerState[player]
		if not state then return false end
		if state.visitedZones and (state.visitedZones[zIdx] or state.visitedZones[tostring(zIdx)]) then
			return true
		end
		for _, g in ipairs(CORE._GATES or {}) do
			if g.index == zIdx - 1 and CORE._gateUnlocked and CORE._gateUnlocked(player, g) then
				state.visitedZones = state.visitedZones or {}
				state.visitedZones[zIdx] = true
				return true
			end
		end
		return false
	end

	function CORE.clearForExpansion(player, base, state)
		local clearedCount = 0
		if base and base.slots then
			for _, slot in ipairs(base.slots) do
				if slot.pet then
					if slot.pet.body then slot.pet.body:Destroy() end
					slot.pet = nil
					clearedCount = clearedCount + 1
				end
			end
		end
		if state then
			clearedCount = clearedCount + #(state.tablets or {})
			clearedCount = clearedCount + #(state.warehouse or {})
			state.tablets = {}
			state.pendingEggs = {}
			state.warehouse = {}
			-- 増築時も買取実績・効果（purchasedKanji / buyoutTraits）と図鑑の発見記録は残す！
			state.purchasedKanji = state.purchasedKanji or {}
			state.buyoutTraits = state.buyoutTraits or {}
			state.expansionCount = (state.expansionCount or 0) + 1
		end
		return clearedCount
	end

	function CORE.checkDictReadySound(player)
		local baseIndex = CORE._playerBase and CORE._playerBase[player]
		local state = CORE._playerState and CORE._playerState[player]
		if not baseIndex or not state then return end
		local base = CORE._bases and CORE._bases[baseIndex]
		if not base then return end
		-- 一軍＋倉庫のひらがな（基底文字）を集計
		local poolCount = {}
		local function addChar(ch)
			if ch and CORE.isHiraganaChar(ch) then
				local b = CORE.normalizeHiraForPool(ch)
				poolCount[b] = (poolCount[b] or 0) + 1
			end
		end
		for _, slot in ipairs(base.slots or {}) do
			if slot.active and slot.pet and slot.pet.hatched then
				addChar(slot.pet.char)
			end
		end
		for _, item in ipairs(state.warehouse or {}) do
			addChar(item.char)
		end
		local readyAny = false
		for zIdx = 2, 8 do
			if CORE.isZoneUnlocked(player, zIdx) then
				for _, info in ipairs(CORE.AREA_KANJI_LIST[zIdx] or {}) do
					if not (state.createdKanji and state.createdKanji[info.char]) then
						local need = {}
						local ok = true
						for _, cp in utf8.codes(info.reading) do
							local hc = utf8.char(cp)
							if CORE.isHiraganaChar(hc) then
								local b = CORE.normalizeHiraForPool(hc)
								need[b] = (need[b] or 0) + 1
								if (poolCount[b] or 0) < need[b] then
									ok = false
									break
								end
							end
						end
						if ok then
							readyAny = true
							break
						end
					end
				end
			end
			if readyAny then break end
		end
		local wasReady = CORE.lastDictReady[player] == true
		CORE.lastDictReady[player] = readyAny
		if readyAny and not wasReady and V12.playSound then
			V12.playSound(player, "dictReady")
		end
	end
end

-- ===== v11: 巣プール追加（新レシピ・カテゴリの材料）=====
-- エリアの卵候補は全巣の合算なので、巣に足せばそのエリアの卵から出る。
-- 立体文字データは全797文字分を埋め込み済み（2026-12-28再生成）。
do
	local function addToNest(zoneIndex, nestIndex, char, reading)
		-- 巣の数はエリアごとに違う（最果ては4つ）。範囲外の番号は
		-- 巡回させて、存在しない巣を参照してスクリプト全体が
		-- 止まる事故（2026-12-28 ゲーム消失）を防ぐ。
		local nests = ZONES[zoneIndex].nests
		local nest = nests[(nestIndex - 1) % #nests + 1]
		table.insert(nest.kanji, { char, reading })
	end
	-- ひらがなエリアに追加
	addToNest(1, 1, "が", "が")
	addToNest(1, 1, "ぐ", "ぐ")
	addToNest(1, 2, "だ", "だ")
	addToNest(1, 4, "っ", "っ")
	addToNest(1, 1, "ば", "ば")
	addToNest(1, 2, "イ", "イ")
	addToNest(1, 3, "ウ", "ウ")
	addToNest(1, 4, "ェ", "ェ")
	addToNest(1, 1, "ゲ", "ゲ")
	addToNest(1, 2, "ト", "ト")
	addToNest(1, 3, "ー", "ー")
	addToNest(1, 4, "ぁ", "ぁ")
	addToNest(1, 1, "ど", "ど")
	-- 1年生エリアに追加
	addToNest(2, 1, "町", "まち")
	addToNest(2, 1, "気", "き")
	addToNest(2, 2, "文", "ぶん")
	addToNest(2, 3, "字", "じ")
	addToNest(2, 4, "正", "ただしい")
	addToNest(2, 5, "見", "みる")
	addToNest(2, 6, "円", "えん")
	addToNest(2, 7, "入", "いる")
	addToNest(2, 8, "下", "した")
	addToNest(2, 9, "左", "ひだり")
	addToNest(2, 10, "右", "みぎ")
	addToNest(2, 1, "足", "あし")
	addToNest(2, 2, "土", "つち")
	addToNest(2, 3, "王", "おう")
	addToNest(2, 4, "玉", "たま")
	addToNest(2, 5, "千", "せん")
	addToNest(2, 6, "分", "わかる")
	addToNest(2, 7, "立", "たつ")
	addToNest(2, 8, "長", "ながい")
	addToNest(2, 9, "黄", "き")
	-- 2年生エリアに追加
	addToNest(3, 1, "京", "きょう")
	addToNest(3, 2, "新", "あたらしい")
	addToNest(3, 3, "高", "たかい")
	addToNest(3, 4, "黒", "くろ")
	addToNest(3, 5, "西", "にし")
	addToNest(3, 6, "野", "の")
	addToNest(3, 8, "谷", "たに")
	addToNest(3, 9, "池", "いけ")
	addToNest(3, 10, "原", "はら")
	addToNest(3, 1, "場", "ば")
	addToNest(3, 2, "里", "さと")
	addToNest(3, 3, "朝", "あさ")
	addToNest(3, 4, "夕", "ゆう")
	addToNest(3, 5, "国", "くに")
	addToNest(3, 6, "道", "みち")
	addToNest(3, 8, "食", "たべる")
	addToNest(3, 9, "間", "あいだ")
	addToNest(3, 10, "元", "もと")
	addToNest(3, 1, "教", "おしえる")
	addToNest(3, 2, "室", "しつ")
	addToNest(3, 3, "読", "よむ")
	addToNest(3, 4, "南", "みなみ")
	addToNest(3, 5, "北", "きた")
	addToNest(3, 6, "光", "ひかり")
	addToNest(3, 8, "自", "じ")
	addToNest(3, 9, "強", "つよい")
	addToNest(3, 10, "肉", "にく")
	addToNest(3, 1, "知", "しる")
	addToNest(3, 2, "形", "かたち")
	addToNest(3, 3, "広", "ひろい")
	addToNest(3, 4, "頭", "あたま")
	addToNest(3, 5, "尾", "お")
	addToNest(3, 6, "士", "し")
	addToNest(3, 9, "緑", "みどり")
	addToNest(3, 10, "梨", "なし")
	-- 3年生エリアに追加
	addToNest(4, 1, "有", "ある")
	addToNest(4, 2, "橋", "はし")
	addToNest(4, 3, "宿", "やど")
	addToNest(4, 4, "代", "だい")
	addToNest(4, 5, "葉", "は")
	addToNest(4, 8, "反", "はん")
	addToNest(4, 1, "漢", "かん")
	addToNest(4, 2, "勉", "べん")
	addToNest(4, 3, "育", "そだてる")
	addToNest(4, 4, "運", "はこぶ")
	addToNest(4, 5, "動", "うごく")
	addToNest(4, 8, "館", "かん")
	addToNest(4, 1, "業", "ぎょう")
	addToNest(4, 2, "式", "しき")
	addToNest(4, 3, "和", "わ")
	addToNest(4, 4, "平", "たいら")
	addToNest(4, 5, "定", "さだめる")
	addToNest(4, 8, "重", "おもい")
	addToNest(4, 1, "羊", "ひつじ")
	addToNest(4, 2, "物", "もの")
	addToNest(4, 3, "園", "その")
	addToNest(4, 4, "耳", "みみ")
	addToNest(4, 5, "急", "いそぐ")
	addToNest(4, 8, "回", "まわる")
	addToNest(4, 1, "借", "かりる")
	addToNest(4, 2, "油", "あぶら")
	addToNest(4, 3, "注", "そそぐ")
	addToNest(4, 4, "宮", "みや")
	addToNest(4, 5, "県", "けん")
	addToNest(4, 6, "都", "と")
	addToNest(4, 8, "府", "ふ")
	addToNest(4, 1, "根", "ね")
	addToNest(4, 2, "取", "とる")
	addToNest(4, 3, "良", "よい")
	addToNest(4, 4, "茨", "いばら")
	addToNest(4, 5, "城", "しろ")
	addToNest(4, 6, "埼", "さい")
	addToNest(4, 7, "栃", "とち")
	addToNest(4, 8, "群", "ぐん")
	addToNest(4, 1, "富", "とむ")
	addToNest(4, 2, "岐", "ぎ")
	addToNest(4, 3, "岡", "おか")
	addToNest(4, 4, "香", "かおり")
	addToNest(4, 5, "佐", "さ")
	addToNest(4, 6, "奈", "な")
	addToNest(4, 7, "沖", "おき")
	addToNest(4, 8, "縄", "なわ")
	addToNest(4, 1, "穴", "あな")
	addToNest(4, 2, "老", "おいる")
	addToNest(4, 3, "帆", "ほ")
	addToNest(4, 4, "丹", "たん")
	addToNest(4, 5, "杉", "すぎ")
	addToNest(4, 6, "梅", "うめ")
	addToNest(4, 7, "桃", "もも")
	addToNest(4, 8, "柿", "かき")
	addToNest(4, 1, "桐", "きり")
	-- 4年生エリアに追加
	addToNest(5, 1, "松", "まつ")
	addToNest(5, 2, "徒", "と")
	addToNest(5, 3, "健", "すこやか")
	addToNest(5, 4, "康", "こう")
	addToNest(5, 5, "飛", "とぶ")
	addToNest(5, 7, "機", "き")
	addToNest(5, 8, "給", "きゅう")
	addToNest(5, 1, "全", "すべて")
	addToNest(5, 2, "投", "なげる")
	addToNest(5, 3, "球", "たま")
	addToNest(5, 4, "第", "だい")
	addToNest(5, 5, "安", "やすい")
	addToNest(5, 7, "念", "ねん")
	addToNest(5, 8, "当", "あたる")
	addToNest(5, 1, "固", "かためる")
	addToNest(5, 2, "降", "ふる")
	addToNest(5, 3, "令", "れい")
	addToNest(5, 4, "成", "なる")
	addToNest(5, 5, "治", "おさめる")
	addToNest(5, 7, "喜", "よろこぶ")
	addToNest(5, 8, "菜", "な")
	addToNest(5, 1, "鉛", "なまり")
	addToNest(5, 2, "兵", "へい")
	addToNest(5, 3, "滋", "しげる")
	addToNest(5, 4, "媛", "ひめ")
	addToNest(5, 5, "鹿", "しか")
	addToNest(5, 7, "児", "こ")
	addToNest(5, 8, "阜", "ふ")
	addToNest(5, 1, "阪", "さか")
	addToNest(5, 2, "潟", "かた")
	addToNest(5, 3, "熊", "くま")
	addToNest(5, 4, "甲", "こう")
	addToNest(5, 5, "角", "つの")
	addToNest(5, 7, "剣", "つるぎ")
	addToNest(5, 8, "暴", "あばれる")
	addToNest(5, 1, "竜", "りゅう")
	addToNest(5, 2, "首", "くび")
	addToNest(5, 3, "筑", "つく")
	addToNest(5, 4, "岳", "たけ")
	addToNest(5, 5, "阿", "あ")
	addToNest(5, 7, "蘇", "よみがえる")
	addToNest(5, 8, "穂", "ほ")
	addToNest(5, 1, "槍", "やり")
	addToNest(5, 2, "藍", "あい")
	-- 5年生エリアに追加
	addToNest(6, 1, "久", "ひさしい")
	addToNest(6, 2, "保", "たもつ")
	addToNest(6, 3, "比", "くらべる")
	addToNest(6, 4, "由", "ゆう")
	addToNest(6, 5, "在", "ある")
	addToNest(6, 6, "徳", "とく")
	addToNest(6, 7, "吉", "きち")
	addToNest(6, 8, "茂", "しげる")
	addToNest(6, 1, "双", "ふた")
	addToNest(6, 2, "浜", "はま")
	addToNest(6, 3, "崎", "さき")
	addToNest(6, 4, "塚", "つか")
	addToNest(6, 5, "巣", "す")
	addToNest(6, 6, "袋", "ふくろ")
	addToNest(6, 7, "輪", "わ")
	addToNest(6, 8, "込", "こむ")
	addToNest(6, 1, "豚", "ぶた")
	addToNest(6, 2, "珠", "たま")
	addToNest(6, 3, "鶴", "つる")
	addToNest(6, 4, "昭", "しょう")
	addToNest(6, 5, "恵", "めぐみ")
	addToNest(6, 6, "寿", "ことぶき")
	addToNest(6, 7, "渋", "しぶい")
	addToNest(6, 8, "賊", "ぞく")
	addToNest(6, 1, "烏", "からす")
	addToNest(6, 2, "蛸", "たこ")
	addToNest(6, 3, "寅", "とら")
	addToNest(6, 4, "卯", "う")
	addToNest(6, 5, "辰", "たつ")
	addToNest(6, 6, "巳", "み")
	addToNest(6, 7, "午", "うま")
	addToNest(6, 8, "未", "ひつじ")
	addToNest(6, 1, "申", "さる")
	addToNest(6, 2, "酉", "とり")
	addToNest(6, 3, "戌", "いぬ")
	addToNest(6, 4, "亥", "い")
	addToNest(6, 5, "丑", "うし")
	addToNest(6, 6, "翼", "つばさ")
	addToNest(6, 7, "堅", "かたい")
	addToNest(6, 8, "棘", "とげ")
	addToNest(6, 1, "嘴", "くちばし")
	addToNest(6, 2, "橙", "だいだい")
	addToNest(6, 3, "紫", "むらさき")
	addToNest(6, 4, "楓", "かえで")
	addToNest(6, 5, "榎", "えのき")
	-- 6年生エリアに追加
	addToNest(7, 1, "々", "々")
	addToNest(7, 2, "駒", "こま")
	addToNest(7, 3, "鴨", "かも")
	addToNest(7, 4, "鶯", "うぐいす")
	addToNest(7, 5, "御", "お")
	addToNest(7, 6, "端", "はし")
	addToNest(7, 7, "暮", "くれる")
	addToNest(7, 8, "誕", "たん")
	addToNest(7, 9, "卒", "そつ")
	addToNest(7, 1, "脚", "あし")
	addToNest(7, 2, "九", "きゅう")
	addToNest(7, 3, "死", "しぬ")
	addToNest(7, 4, "命", "いのち")
	addToNest(7, 5, "懸", "かける")
	addToNest(7, 6, "塵", "ちり")
	addToNest(7, 7, "仏", "ほとけ")
	addToNest(7, 8, "秀", "ひいでる")
	addToNest(7, 9, "忠", "ちゅう")
	addToNest(7, 1, "綱", "つな")
	addToNest(7, 2, "宗", "むね")
	addToNest(7, 3, "継", "つぐ")
	addToNest(7, 4, "斉", "なり")
	addToNest(7, 5, "慶", "よろこび")
	addToNest(7, 6, "牡", "お")
	addToNest(7, 7, "座", "ざ")
	addToNest(7, 8, "蟹", "かに")
	addToNest(7, 9, "獅", "しし")
	addToNest(7, 1, "乙", "おつ")
	addToNest(7, 2, "秤", "はかり")
	addToNest(7, 3, "蠍", "さそり")
	addToNest(7, 4, "射", "いる")
	addToNest(7, 5, "瓶", "かめ")
	addToNest(7, 6, "方", "ほう")
	addToNest(7, 7, "ヶ", "ヶ")
	addToNest(7, 8, "鮪", "まぐろ")
	addToNest(7, 9, "鯛", "たい")
	addToNest(7, 1, "鮭", "さけ")
	addToNest(7, 2, "鰻", "うなぎ")
	addToNest(7, 3, "鯵", "あじ")
	addToNest(7, 4, "鰯", "いわし")
	addToNest(7, 5, "鮎", "あゆ")
	addToNest(7, 6, "鯉", "こい")
	addToNest(7, 7, "鱸", "すずき")
	-- v12追加カテゴリ（県庁所在地・魚・動物・国名・スポーツ）の材料
	addToNest(2, 1, "名", "な")
	addToNest(2, 2, "本", "ほん")
	addToNest(3, 1, "台", "だい")
	addToNest(3, 2, "戸", "と")
	addToNest(3, 3, "前", "まえ")
	addToNest(3, 4, "刀", "かたな")
	addToNest(3, 5, "丁", "てい")
	addToNest(3, 6, "太", "たい")
	addToNest(3, 7, "弓", "ゆみ")
	addToNest(3, 8, "送", "おく")
	addToNest(4, 1, "横", "よこ")
	addToNest(4, 2, "屋", "や")
	addToNest(4, 3, "利", "り")
	addToNest(4, 4, "度", "ど")
	addToNest(4, 5, "典", "てん")
	addToNest(4, 6, "庭", "にわ")
	addToNest(4, 7, "羽", "はね")
	addToNest(4, 8, "泳", "およ")
	addToNest(4, 1, "陸", "りく")
	addToNest(4, 2, "法", "ほう")
	addToNest(5, 1, "札", "さつ")
	addToNest(5, 2, "沢", "さわ")
	addToNest(5, 3, "泥", "どろ")
	addToNest(5, 4, "象", "ぞう")
	addToNest(5, 5, "牙", "きば")
	addToNest(5, 6, "然", "ぜん")
	addToNest(5, 7, "術", "じゅつ")
	addToNest(6, 1, "津", "つ")
	addToNest(6, 2, "江", "え")
	addToNest(6, 3, "狼", "おおかみ")
	addToNest(6, 4, "狐", "きつね")
	addToNest(6, 5, "狸", "たぬき")
	addToNest(6, 6, "鼠", "ねずみ")
	addToNest(6, 7, "亀", "かめ")
	addToNest(6, 8, "蛇", "へび")
	addToNest(6, 1, "亜", "あ")
	addToNest(6, 2, "独", "どく")
	addToNest(6, 3, "伊", "い")
	addToNest(6, 4, "韓", "かん")
	addToNest(6, 5, "越", "えつ")
	addToNest(6, 6, "墨", "すみ")
	addToNest(6, 7, "及", "きゅう")
	addToNest(6, 8, "希", "き")
	addToNest(6, 1, "威", "い")
	addToNest(6, 2, "克", "こく")
	addToNest(6, 3, "排", "はい")
	addToNest(6, 4, "卓", "たく")
	addToNest(6, 5, "柔", "じゅう")
	addToNest(6, 6, "操", "そう")
	addToNest(6, 7, "滑", "すべ")
	addToNest(7, 1, "幌", "ほろ")
	addToNest(7, 2, "盛", "せい")
	addToNest(7, 3, "仙", "せん")
	addToNest(7, 4, "那", "な")
	addToNest(7, 5, "鰹", "かつお")
	addToNest(7, 6, "鯨", "くじら")
	addToNest(7, 7, "鮫", "さめ")
	addToNest(7, 8, "鱒", "ます")
	addToNest(7, 9, "鮒", "ふな")
	addToNest(7, 1, "鰌", "どじょう")
	addToNest(7, 2, "鰤", "ぶり")
	addToNest(7, 3, "鰈", "かれい")
	addToNest(7, 4, "鱚", "きす")
	addToNest(7, 5, "鮃", "ひらめ")
	addToNest(7, 6, "鱈", "たら")
	addToNest(7, 7, "鯰", "なまず")
	addToNest(7, 8, "鰆", "さわら")
	addToNest(7, 9, "鰊", "にしん")
	addToNest(7, 1, "鮟", "あん")
	addToNest(7, 2, "鯖", "さば")
	addToNest(7, 3, "蝙", "こう")
	addToNest(7, 4, "蝠", "ふく")
	addToNest(7, 5, "駱", "らく")
	addToNest(7, 6, "駝", "だ")
	addToNest(7, 7, "豹", "ひょう")
	addToNest(7, 8, "蘭", "らん")
	addToNest(7, 9, "逸", "いつ")
	addToNest(7, 1, "班", "はん")
	addToNest(7, 2, "葡", "ぶ")
	addToNest(7, 3, "萄", "どう")
	addToNest(7, 4, "露", "ろ")
	addToNest(7, 5, "泰", "たい")
	addToNest(7, 6, "陀", "だ")
	addToNest(7, 7, "哥", "か")
	addToNest(7, 8, "伯", "はく")
	addToNest(7, 9, "埃", "あい")
	addToNest(7, 1, "臘", "ろう")
	addToNest(7, 2, "瑞", "ずい")
	addToNest(7, 3, "諾", "だく")
	addToNest(7, 4, "芬", "ふん")
	addToNest(7, 5, "匈", "きょう")
	addToNest(7, 6, "捷", "しょう")
	addToNest(7, 7, "蹴", "しゅう")
	addToNest(7, 8, "籠", "かご")
	addToNest(7, 9, "撲", "ぼく")
	addToNest(7, 1, "撃", "げき")
	addToNest(7, 2, "拳", "こぶし")
	addToNest(7, 3, "闘", "とう")
	addToNest(7, 4, "拉", "ら")
	addToNest(7, 5, "漕", "こ")
	addToNest(7, 6, "艇", "てい")
	addToNest(8, 1, "覇", "は")
	addToNest(8, 2, "鱇", "こう")
	addToNest(8, 3, "麝", "じゃ")
	addToNest(8, 4, "犀", "さい")
	addToNest(8, 1, "濠", "ごう")
	addToNest(8, 2, "剌", "らつ")
	addToNest(8, 3, "爾", "じ")
	addToNest(8, 4, "墺", "おう")
	-- 名字・難読名字・令和7年の名前の材料
	addToNest(2, 1, "四", "よん")
	addToNest(2, 2, "百", "ひゃく")
	addToNest(2, 3, "村", "むら")
	addToNest(3, 1, "今", "いま")
	addToNest(3, 2, "内", "うち")
	addToNest(3, 3, "市", "いち")
	addToNest(3, 4, "工", "こう")
	addToNest(3, 5, "後", "うしろ")
	addToNest(3, 6, "近", "ちかい")
	addToNest(3, 7, "遠", "とおい")
	addToNest(3, 8, "母", "はは")
	addToNest(4, 1, "部", "ぶ")
	addToNest(4, 2, "使", "つかう")
	addToNest(4, 3, "路", "みち")
	addToNest(4, 4, "遊", "あそぶ")
	addToNest(4, 5, "向", "むく")
	addToNest(4, 6, "陽", "よう")
	addToNest(5, 1, "辺", "へん")
	addToNest(5, 2, "斗", "と")
	addToNest(6, 1, "常", "つね")
	addToNest(6, 2, "武", "ぶ")
	addToNest(7, 1, "渡", "わたる")
	addToNest(7, 2, "藤", "ふじ")
	addToNest(7, 3, "鈴", "すず")
	addToNest(7, 4, "菊", "きく")
	addToNest(7, 5, "柴", "しば")
	addToNest(7, 6, "浦", "うら")
	addToNest(7, 7, "薬", "くすり")
	addToNest(7, 8, "砂", "すな")
	addToNest(7, 1, "者", "もの")
	addToNest(7, 2, "姉", "あね")
	addToNest(7, 3, "奥", "おく")
	addToNest(7, 4, "秦", "はた")
	addToNest(7, 5, "乃", "の")
	addToNest(7, 6, "仁", "じん")
	addToNest(7, 7, "依", "い")
	addToNest(7, 8, "咲", "さく")
	addToNest(7, 1, "彩", "さい")
	addToNest(7, 2, "暖", "だん")
	addToNest(7, 3, "朔", "さく")
	addToNest(7, 4, "湊", "みなと")
	addToNest(7, 5, "琉", "りゅう")
	addToNest(7, 6, "琴", "こと")
	addToNest(7, 7, "碧", "へき")
	addToNest(7, 8, "紗", "しゃ")
	addToNest(7, 1, "結", "むすぶ")
	addToNest(7, 2, "織", "おる")
	addToNest(7, 3, "翔", "かける")
	addToNest(7, 4, "翠", "すい")
	addToNest(7, 5, "茉", "ま")
	addToNest(7, 6, "葵", "あおい")
	addToNest(7, 7, "蒼", "あお")
	addToNest(7, 8, "蓮", "れん")
	addToNest(8, 1, "凸", "でこ")
	addToNest(8, 2, "凹", "くぼ")
	addToNest(8, 3, "杠", "ゆずりは")
	addToNest(8, 4, "勅", "ちょく")
	addToNest(8, 5, "勘", "かん")
	addToNest(8, 6, "斎", "さい")
	addToNest(8, 7, "菅", "すが")
	addToNest(8, 8, "凛", "りん")
	addToNest(8, 1, "凪", "なぎ")
	addToNest(8, 2, "澪", "みお")
	addToNest(8, 3, "紬", "つむぎ")
end

-- ===== 組み合わせ一覧（組み合わせ一覧.md の全件）=====
-- 種類1:漢字合体 種類2:ひらがな読み（順番が大事） 種類3:言葉 種類4:ひみつ
local COMBOS = {}
local function combo(kind, materials, result, reading, income, hint, desc)
	-- descは発見したときに出る簡単な解説（任意。他カテゴリにも付けられる）
	table.insert(COMBOS, {
		id = #COMBOS + 1, kind = kind, recipes = { materials },
		result = result, reading = reading, income = income, hint = hint,
		desc = desc,
		ordered = (kind == 2 or kind >= 5),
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
combo(5, { "花", "鳥", "風", "月" }, "花鳥風月", "かちょうふうげつ", 1500,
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


-- ===== v10追加: 四字熟語（種類5）とことわざ（種類6）=====
-- 並べた順番そのままが答え。完成すると金枠＋基地が二階建てになる。
-- 必要な文字は全部、巣のプールか組み合わせで入手できる。
combo(5, { "一", "石", "二", "鳥" }, "一石二鳥", "いっせきにちょう", 1200, "石1つで鳥が2羽")
combo(5, { "春", "夏", "秋", "冬" }, "春夏秋冬", "しゅんかしゅうとう", 1000, "四つの季節を並べると")
combo(5, { "一", "期", "一", "会" }, "一期一会", "いちごいちえ", 1400, "一度きりの出会い")
combo(5, { "七", "転", "八", "起" }, "七転八起", "しちてんはっき", 1400, "転んでも起き上がる")
combo(5, { "十", "人", "十", "色" }, "十人十色", "じゅうにんといろ", 1000, "人それぞれの色")
combo(5, { "山", "川", "草", "木" }, "山川草木", "さんせんそうもく", 1100, "自然のすべて")
combo(5, { "日", "進", "月", "歩" }, "日進月歩", "にっしんげっぽ", 1300, "日ごとに進む")
combo(5, { "一", "心", "同", "体" }, "一心同体", "いっしんどうたい", 1300, "心も体も一つ")
combo(6, { "猿", "も", "木", "か", "ら", "落", "ち", "る" }, "猿も木から落ちる", "さるもきからおちる", 2500, "木登りの名人でも失敗する")
combo(6, { "石", "の", "上", "に", "も", "三", "年" }, "石の上にも三年", "いしのうえにもさんねん", 2500, "冷たい石も座り続ければ温まる")
combo(6, { "花", "よ", "り", "団", "子" }, "花より団子", "はなよりだんご", 2000, "見た目より実利")
combo(6, { "猫", "に", "小", "判" }, "猫に小判", "ねこにこばん", 2000, "価値の分からない相手には無駄")
combo(6, { "時", "は", "金", "な", "り" }, "時は金なり", "ときはかねなり", 2000, "時間はお金と同じくらい大事")
combo(6, { "井", "の", "中", "の", "蛙" }, "井の中の蛙", "いのなかのかわず", 2200, "狭い世界しか知らない")
combo(6, { "鬼", "に", "金", "棒" }, "鬼に金棒", "おににかなぼう", 2200, "強いものがさらに強くなる")

-- ===== v11追加レシピ（図鑑IDを守るため末尾に追加）=====
-- 言葉づくり追加（2文字・3文字以上）
combo(3, { "青", "空" }, "青空", "あおぞら", 220, "青い空")
combo(3, { "月", "夜" }, "月夜", "つきよ", 260, "月の出た夜")
combo(3, { "大", "海" }, "大海", "たいかい", 240, "大きな海")
combo(3, { "小", "川" }, "小川", "おがわ", 180, "小さな川")
combo(3, { "小", "鳥" }, "小鳥", "ことり", 220, "小さな鳥")
combo(3, { "晴", "天" }, "晴天", "せいてん", 300, "晴れた天")
combo(3, { "風", "船" }, "風船", "ふうせん", 320, "風でふくらむ船？")
combo(3, { "海", "風" }, "海風", "うみかぜ", 300, "海から吹く風")
combo(3, { "春", "雨" }, "春雨", "はるさめ", 300, "春の雨、食べ物にも")
combo(3, { "夜", "空" }, "夜空", "よぞら", 300, "夜の空")
combo(3, { "白", "鳥" }, "白鳥", "はくちょう", 340, "白い鳥")
combo(3, { "金", "魚" }, "金魚", "きんぎょ", 340, "金の魚")
combo(3, { "子", "犬" }, "子犬", "こいぬ", 220, "犬の子ども")
combo(3, { "子", "猫" }, "子猫", "こねこ", 240, "猫の子ども")
combo(3, { "馬", "車" }, "馬車", "ばしゃ", 320, "馬が引く車")
combo(3, { "絵", "本" }, "絵本", "えほん", 260, "絵の本")
combo(3, { "学", "年" }, "学年", "がくねん", 260, "学校の年")
combo(3, { "歌", "声" }, "歌声", "うたごえ", 320, "歌う声")
combo(3, { "電", "話" }, "電話", "でんわ", 340, "電気で話す")
combo(3, { "明", "日" }, "明日", "あした", 300, "明るい日は明日")
combo(3, { "日", "本" }, "日本", "にほん", 300, "日の本の国")
combo(3, { "登", "山" }, "登山", "とざん", 340, "山に登る")
combo(3, { "英", "語" }, "英語", "えいご", 420, "英の言葉")
combo(3, { "大", "人" }, "大人", "おとな", 260, "大きな人")
combo(3, { "子", "供" }, "子供", "こども", 380, "子どもの供")
combo(3, { "友", "人" }, "友人", "ゆうじん", 320, "友の人")
combo(3, { "人", "生" }, "人生", "じんせい", 360, "人の生")
combo(3, { "夢", "中" }, "夢中", "むちゅう", 420, "夢の中")
combo(3, { "朝", "日" }, "朝日", "あさひ", 300, "朝の太陽")
combo(3, { "夕", "日" }, "夕日", "ゆうひ", 300, "夕方の太陽")
combo(3, { "黒", "板" }, "黒板", "こくばん", 340, "黒い板")
combo(3, { "黒", "猫" }, "黒猫", "くろねこ", 340, "黒い猫")
combo(3, { "教", "室" }, "教室", "きょうしつ", 380, "教える部屋")
combo(3, { "読", "書" }, "読書", "どくしょ", 380, "書を読む")
combo(3, { "文", "字" }, "文字", "もじ", 400, "文の字、このゲームの主役")
combo(3, { "漢", "字" }, "漢字", "かんじ", 460, "漢の字")
combo(3, { "言", "葉" }, "言葉", "ことば", 420, "言の葉")
combo(3, { "天", "気" }, "天気", "てんき", 340, "天の気")
combo(3, { "元", "気" }, "元気", "げんき", 360, "元の気")
combo(3, { "時", "間" }, "時間", "じかん", 380, "時の間")
combo(3, { "人", "間" }, "人間", "にんげん", 400, "人の間")
combo(3, { "山", "道" }, "山道", "やまみち", 360, "山の道")
combo(3, { "朝", "食" }, "朝食", "ちょうしょく", 380, "朝の食事")
combo(3, { "自", "由" }, "自由", "じゆう", 480, "自ら由る")
combo(3, { "健", "康" }, "健康", "けんこう", 560, "健やかで康らか")
combo(3, { "正", "月" }, "正月", "しょうがつ", 360, "正しい月")
combo(3, { "新", "年" }, "新年", "しんねん", 380, "新しい年")
combo(3, { "花", "見" }, "花見", "はなみ", 360, "花を見る")
combo(3, { "勉", "強" }, "勉強", "べんきょう", 440, "勉めて強くなる")
combo(3, { "国", "語" }, "国語", "こくご", 380, "国の語")
combo(3, { "体", "育" }, "体育", "たいいく", 440, "体を育てる")
combo(3, { "給", "食" }, "給食", "きゅうしょく", 460, "給わる食事")
combo(3, { "谷", "川" }, "谷川", "たにがわ", 340, "谷の川")
combo(3, { "港", "町" }, "港町", "みなとまち", 420, "港の町")
combo(3, { "雪", "月", "花" }, "雪月花", "せつげっか", 620, "雪と月と花")
combo(3, { "大", "中", "小" }, "大中小", "だいちゅうしょう", 420, "大・中・小")
combo(3, { "夏", "休", "み" }, "夏休み", "なつやすみ", 520, "夏の休み")
combo(3, { "冬", "休", "み" }, "冬休み", "ふゆやすみ", 520, "冬の休み")
combo(3, { "思", "い", "出" }, "思い出", "おもいで", 560, "思いの出てくるもの")
combo(3, { "図", "書", "館" }, "図書館", "としょかん", 620, "図書の館")
combo(3, { "運", "動", "会" }, "運動会", "うんどうかい", 640, "運動の会")
combo(3, { "誕", "生", "日" }, "誕生日", "たんじょうび", 700, "誕生の日")
combo(3, { "飛", "行", "機" }, "飛行機", "ひこうき", 700, "飛んで行く機")
combo(3, { "自", "転", "車" }, "自転車", "じてんしゃ", 620, "自ら転がる車")
combo(3, { "動", "物", "園" }, "動物園", "どうぶつえん", 680, "動物の園")
combo(3, { "映", "画", "館" }, "映画館", "えいがかん", 720, "映画の館")
combo(3, { "雪", "合", "戦" }, "雪合戦", "ゆきがっせん", 640, "雪の合戦")
combo(3, { "卒", "業", "式" }, "卒業式", "そつぎょうしき", 760, "卒業の式")
combo(3, { "入", "学", "式" }, "入学式", "にゅうがくしき", 640, "入学の式")
combo(3, { "花", "火", "大", "会" }, "花火大会", "はなびたいかい", 800, "花火の大会")
combo(3, { "雪", "だ", "る", "ま" }, "雪だるま", "ゆきだるま", 560, "雪のだるま")
combo(3, { "夏", "ま", "つ", "り" }, "夏まつり", "なつまつり", 560, "夏のまつり")
-- 四字熟語追加
combo(5, { "風", "林", "火", "山" }, "風林火山", "ふうりんかざん", 1600, "風・林・火・山")
combo(5, { "風", "花", "雪", "月" }, "風花雪月", "ふうかせつげつ", 1500, "風・花・雪・月")
combo(5, { "大", "同", "小", "異" }, "大同小異", "だいどうしょうい", 1300, "大体同じで少し違う")
combo(5, { "異", "口", "同", "音" }, "異口同音", "いくどうおん", 1300, "違う口でも同じ音")
combo(5, { "東", "西", "南", "北" }, "東西南北", "とうざいなんぼく", 1200, "四つの方角")
combo(5, { "電", "光", "石", "火" }, "電光石火", "でんこうせっか", 1500, "電気の光、石の火")
combo(5, { "花", "好", "月", "円" }, "花好月円", "かこうげつえん", 1400, "花は好く、月は円い")
combo(5, { "自", "由", "自", "在" }, "自由自在", "じゆうじざい", 1500, "自由で自在")
combo(5, { "一", "生", "懸", "命" }, "一生懸命", "いっしょうけんめい", 1500, "一生を懸ける命")
combo(5, { "全", "力", "投", "球" }, "全力投球", "ぜんりょくとうきゅう", 1400, "全ての力で球を投げる")
combo(5, { "心", "機", "一", "転" }, "心機一転", "しんきいってん", 1500, "心の機を一転")
combo(5, { "絶", "体", "絶", "命" }, "絶体絶命", "ぜったいぜつめい", 1600, "体も命も絶える")
combo(5, { "二", "人", "三", "脚" }, "二人三脚", "ににんさんきゃく", 1300, "二人の三つの脚")
combo(5, { "八", "方", "美", "人" }, "八方美人", "はっぽうびじん", 1400, "八方の美人")
combo(5, { "九", "死", "一", "生" }, "九死一生", "きゅうしいっしょう", 1600, "九死んで一生きる")
combo(5, { "一", "朝", "一", "夕" }, "一朝一夕", "いっちょういっせき", 1400, "一つの朝と夕")
combo(5, { "健", "康", "第", "一" }, "健康第一", "けんこうだいいち", 1500, "健康が第一")
combo(5, { "安", "全", "第", "一" }, "安全第一", "あんぜんだいいち", 1400, "安全が第一")
-- ことわざ・慣用句追加
combo(6, { "猫", "の", "手", "も", "借", "り", "た", "い" }, "猫の手も借りたい", "ねこのてもかりたい", 2400, "忙しくて猫の手も借りたい")
combo(6, { "蛙", "の", "子", "は", "蛙" }, "蛙の子は蛙", "かえるのこはかえる", 2200, "蛙の子は蛙になる")
combo(6, { "急", "が", "ば", "回", "れ" }, "急がば回れ", "いそがばまわれ", 2300, "急ぐときほど回り道")
combo(6, { "塵", "も", "積", "も", "れ", "ば", "山", "と", "な", "る" }, "塵も積もれば山となる", "ちりもつもればやまとなる", 2600, "塵も積もれば山")
combo(6, { "犬", "も", "歩", "け", "ば", "棒", "に", "当", "た", "る" }, "犬も歩けば棒に当たる", "いぬもあるけばぼうにあたる", 2600, "歩けば棒に当たる")
combo(6, { "馬", "の", "耳", "に", "念", "仏" }, "馬の耳に念仏", "うまのみみにねんぶつ", 2400, "馬の耳に念仏")
combo(6, { "豚", "に", "真", "珠" }, "豚に真珠", "ぶたにしんじゅ", 2300, "豚に真珠")
combo(6, { "鶴", "の", "一", "声" }, "鶴の一声", "つるのひとこえ", 2400, "鶴の一声で決まる")
combo(6, { "魚", "心", "あ", "れ", "ば", "水", "心" }, "魚心あれば水心", "うおごころあればみずごころ", 2500, "魚の心あれば水の心")
combo(6, { "気", "が", "合", "う" }, "気が合う", "きがあう", 1900, "気が合う二人")
combo(6, { "火", "に", "油", "を", "注", "ぐ" }, "火に油を注ぐ", "ひにあぶらをそそぐ", 2300, "火に油を注ぐ")
combo(6, { "雨", "降", "っ", "て", "地", "固", "ま", "る" }, "雨降って地固まる", "あめふってじかたまる", 2500, "雨降って地固まる")
combo(6, { "山", "あ", "り", "谷", "あ", "り" }, "山あり谷あり", "やまありたにあり", 2200, "山あり谷あり")
combo(6, { "石", "橋", "を", "た", "た", "く" }, "石橋をたたく", "いしばしをたたく", 2300, "石橋をたたいて渡る")
combo(6, { "道", "草", "を", "食", "う" }, "道草を食う", "みちくさをくう", 2100, "道草を食う")
-- 🚉 駅名（山手線30駅）
combo(7, { "東", "京" }, "東京", "とうきょう", 400, "山手線の駅「とうきょう」")
combo(7, { "有", "楽", "町" }, "有楽町", "ゆうらくちょう", 550, "山手線の駅「ゆうらくちょう」")
combo(7, { "新", "橋" }, "新橋", "しんばし", 400, "山手線の駅「しんばし」")
combo(7, { "浜", "松", "町" }, "浜松町", "はままつちょう", 550, "山手線の駅「はままつちょう」")
combo(7, { "田", "町" }, "田町", "たまち", 400, "山手線の駅「たまち」")
combo(7, { "高", "輪", "ゲ", "ー", "ト", "ウ", "ェ", "イ" }, "高輪ゲートウェイ", "たかなわげーとうぇい", 1200, "山手線の駅「たかなわげーとうぇい」")
combo(7, { "品", "川" }, "品川", "しながわ", 400, "山手線の駅「しながわ」")
combo(7, { "大", "崎" }, "大崎", "おおさき", 400, "山手線の駅「おおさき」")
combo(7, { "五", "反", "田" }, "五反田", "ごたんだ", 550, "山手線の駅「ごたんだ」")
combo(7, { "目", "黒" }, "目黒", "めぐろ", 400, "山手線の駅「めぐろ」")
combo(7, { "恵", "比", "寿" }, "恵比寿", "えびす", 550, "山手線の駅「えびす」")
combo(7, { "渋", "谷" }, "渋谷", "しぶや", 400, "山手線の駅「しぶや」")
combo(7, { "原", "宿" }, "原宿", "はらじゅく", 400, "山手線の駅「はらじゅく」")
combo(7, { "代", "々", "木" }, "代々木", "よよぎ", 550, "山手線の駅「よよぎ」")
combo(7, { "新", "宿" }, "新宿", "しんじゅく", 400, "山手線の駅「しんじゅく」")
combo(7, { "新", "大", "久", "保" }, "新大久保", "しんおおくぼ", 700, "山手線の駅「しんおおくぼ」")
combo(7, { "高", "田", "馬", "場" }, "高田馬場", "たかだのばば", 700, "山手線の駅「たかだのばば」")
combo(7, { "目", "白" }, "目白", "めじろ", 400, "山手線の駅「めじろ」")
combo(7, { "池", "袋" }, "池袋", "いけぶくろ", 400, "山手線の駅「いけぶくろ」")
combo(7, { "大", "塚" }, "大塚", "おおつか", 400, "山手線の駅「おおつか」")
combo(7, { "巣", "鴨" }, "巣鴨", "すがも", 400, "山手線の駅「すがも」")
combo(7, { "駒", "込" }, "駒込", "こまごめ", 400, "山手線の駅「こまごめ」")
combo(7, { "田", "端" }, "田端", "たばた", 400, "山手線の駅「たばた」")
combo(7, { "西", "日", "暮", "里" }, "西日暮里", "にしにっぽり", 700, "山手線の駅「にしにっぽり」")
combo(7, { "日", "暮", "里" }, "日暮里", "にっぽり", 550, "山手線の駅「にっぽり」")
combo(7, { "鶯", "谷" }, "鶯谷", "うぐいすだに", 400, "山手線の駅「うぐいすだに」")
combo(7, { "上", "野" }, "上野", "うえの", 400, "山手線の駅「うえの」")
combo(7, { "御", "徒", "町" }, "御徒町", "おかちまち", 550, "山手線の駅「おかちまち」")
combo(7, { "秋", "葉", "原" }, "秋葉原", "あきはばら", 550, "山手線の駅「あきはばら」")
combo(7, { "神", "田" }, "神田", "かんだ", 400, "山手線の駅「かんだ」")
-- 📅 和暦
combo(8, { "明", "治" }, "明治", "めいじ", 600, "和暦「めいじ」")
combo(8, { "大", "正" }, "大正", "たいしょう", 600, "和暦「たいしょう」")
combo(8, { "昭", "和" }, "昭和", "しょうわ", 600, "和暦「しょうわ」")
combo(8, { "平", "成" }, "平成", "へいせい", 600, "和暦「へいせい」")
combo(8, { "令", "和" }, "令和", "れいわ", 600, "和暦「れいわ」")
-- 🏯 徳川将軍（徳川＋名前で石板になる）
combo(9, { "徳", "川", "家", "康" }, "徳川家康", "とくがわいえやす", 800, "徳川将軍「いえやす」")
combo(9, { "徳", "川", "秀", "忠" }, "徳川秀忠", "とくがわひでただ", 800, "徳川将軍「ひでただ」")
combo(9, { "徳", "川", "家", "光" }, "徳川家光", "とくがわいえみつ", 800, "徳川将軍「いえみつ」")
combo(9, { "徳", "川", "家", "綱" }, "徳川家綱", "とくがわいえつな", 800, "徳川将軍「いえつな」")
combo(9, { "徳", "川", "綱", "吉" }, "徳川綱吉", "とくがわつなよし", 800, "徳川将軍「つなよし」")
combo(9, { "徳", "川", "家", "宣" }, "徳川家宣", "とくがわいえのぶ", 800, "徳川将軍「いえのぶ」")
combo(9, { "徳", "川", "家", "継" }, "徳川家継", "とくがわいえつぐ", 800, "徳川将軍「いえつぐ」")
combo(9, { "徳", "川", "吉", "宗" }, "徳川吉宗", "とくがわよしむね", 800, "徳川将軍「よしむね」")
combo(9, { "徳", "川", "家", "重" }, "徳川家重", "とくがわいえしげ", 800, "徳川将軍「いえしげ」")
combo(9, { "徳", "川", "家", "治" }, "徳川家治", "とくがわいえはる", 800, "徳川将軍「いえはる」")
combo(9, { "徳", "川", "家", "斉" }, "徳川家斉", "とくがわいえなり", 800, "徳川将軍「いえなり」")
combo(9, { "徳", "川", "家", "慶" }, "徳川家慶", "とくがわいえよし", 800, "徳川将軍「いえよし」")
combo(9, { "徳", "川", "家", "定" }, "徳川家定", "とくがわいえさだ", 800, "徳川将軍「いえさだ」")
combo(9, { "徳", "川", "家", "茂" }, "徳川家茂", "とくがわいえもち", 800, "徳川将軍「いえもち」")
combo(9, { "徳", "川", "慶", "喜" }, "徳川慶喜", "とくがわよしのぶ", 800, "徳川将軍「よしのぶ」")
-- ⭐ 星座
combo(10, { "牡", "羊", "座" }, "牡羊座", "おひつじざ", 650, "星座「おひつじざ」")
combo(10, { "牡", "牛", "座" }, "牡牛座", "おうしざ", 650, "星座「おうしざ」")
combo(10, { "双", "子", "座" }, "双子座", "ふたござ", 650, "星座「ふたござ」")
combo(10, { "蟹", "座" }, "蟹座", "かにざ", 650, "星座「かにざ」")
combo(10, { "獅", "子", "座" }, "獅子座", "ししざ", 650, "星座「ししざ」")
combo(10, { "乙", "女", "座" }, "乙女座", "おとめざ", 650, "星座「おとめざ」")
combo(10, { "天", "秤", "座" }, "天秤座", "てんびんざ", 650, "星座「てんびんざ」")
combo(10, { "蠍", "座" }, "蠍座", "さそりざ", 650, "星座「さそりざ」")
combo(10, { "射", "手", "座" }, "射手座", "いてざ", 650, "星座「いてざ」")
combo(10, { "山", "羊", "座" }, "山羊座", "やぎざ", 650, "星座「やぎざ」")
combo(10, { "水", "瓶", "座" }, "水瓶座", "みずがめざ", 650, "星座「みずがめざ」")
combo(10, { "魚", "座" }, "魚座", "うおざ", 650, "星座「うおざ」")
-- 🗾 都道府県47（県/府/都/道つき）
combo(11, { "北", "海", "道" }, "北海道", "ほっかいどう", 500, "都道府県「ほっかいどう」")
combo(11, { "青", "森", "県" }, "青森県", "あおもりけん", 500, "都道府県「あおもりけん」")
combo(11, { "岩", "手", "県" }, "岩手県", "いわてけん", 500, "都道府県「いわてけん」")
combo(11, { "宮", "城", "県" }, "宮城県", "みやぎけん", 500, "都道府県「みやぎけん」")
combo(11, { "秋", "田", "県" }, "秋田県", "あきたけん", 500, "都道府県「あきたけん」")
combo(11, { "山", "形", "県" }, "山形県", "やまがたけん", 500, "都道府県「やまがたけん」")
combo(11, { "福", "島", "県" }, "福島県", "ふくしまけん", 500, "都道府県「ふくしまけん」")
combo(11, { "茨", "城", "県" }, "茨城県", "いばらきけん", 500, "都道府県「いばらきけん」")
combo(11, { "栃", "木", "県" }, "栃木県", "とちぎけん", 500, "都道府県「とちぎけん」")
combo(11, { "群", "馬", "県" }, "群馬県", "ぐんまけん", 500, "都道府県「ぐんまけん」")
combo(11, { "埼", "玉", "県" }, "埼玉県", "さいたまけん", 500, "都道府県「さいたまけん」")
combo(11, { "千", "葉", "県" }, "千葉県", "ちばけん", 500, "都道府県「ちばけん」")
combo(11, { "東", "京", "都" }, "東京都", "とうきょうと", 500, "都道府県「とうきょうと」")
combo(11, { "神", "奈", "川", "県" }, "神奈川県", "かながわけん", 650, "都道府県「かながわけん」")
combo(11, { "新", "潟", "県" }, "新潟県", "にいがたけん", 500, "都道府県「にいがたけん」")
combo(11, { "富", "山", "県" }, "富山県", "とやまけん", 500, "都道府県「とやまけん」")
combo(11, { "石", "川", "県" }, "石川県", "いしかわけん", 500, "都道府県「いしかわけん」")
combo(11, { "福", "井", "県" }, "福井県", "ふくいけん", 500, "都道府県「ふくいけん」")
combo(11, { "山", "梨", "県" }, "山梨県", "やまなしけん", 500, "都道府県「やまなしけん」")
combo(11, { "長", "野", "県" }, "長野県", "ながのけん", 500, "都道府県「ながのけん」")
combo(11, { "岐", "阜", "県" }, "岐阜県", "ぎふけん", 500, "都道府県「ぎふけん」")
combo(11, { "静", "岡", "県" }, "静岡県", "しずおかけん", 500, "都道府県「しずおかけん」")
combo(11, { "愛", "知", "県" }, "愛知県", "あいちけん", 500, "都道府県「あいちけん」")
combo(11, { "三", "重", "県" }, "三重県", "みえけん", 500, "都道府県「みえけん」")
combo(11, { "滋", "賀", "県" }, "滋賀県", "しがけん", 500, "都道府県「しがけん」")
combo(11, { "京", "都", "府" }, "京都府", "きょうとふ", 500, "都道府県「きょうとふ」")
combo(11, { "大", "阪", "府" }, "大阪府", "おおさかふ", 500, "都道府県「おおさかふ」")
combo(11, { "兵", "庫", "県" }, "兵庫県", "ひょうごけん", 500, "都道府県「ひょうごけん」")
combo(11, { "奈", "良", "県" }, "奈良県", "ならけん", 500, "都道府県「ならけん」")
combo(11, { "和", "歌", "山", "県" }, "和歌山県", "わかやまけん", 650, "都道府県「わかやまけん」")
combo(11, { "鳥", "取", "県" }, "鳥取県", "とっとりけん", 500, "都道府県「とっとりけん」")
combo(11, { "島", "根", "県" }, "島根県", "しまねけん", 500, "都道府県「しまねけん」")
combo(11, { "岡", "山", "県" }, "岡山県", "おかやまけん", 500, "都道府県「おかやまけん」")
combo(11, { "広", "島", "県" }, "広島県", "ひろしまけん", 500, "都道府県「ひろしまけん」")
combo(11, { "山", "口", "県" }, "山口県", "やまぐちけん", 500, "都道府県「やまぐちけん」")
combo(11, { "徳", "島", "県" }, "徳島県", "とくしまけん", 500, "都道府県「とくしまけん」")
combo(11, { "香", "川", "県" }, "香川県", "かがわけん", 500, "都道府県「かがわけん」")
combo(11, { "愛", "媛", "県" }, "愛媛県", "えひめけん", 500, "都道府県「えひめけん」")
combo(11, { "高", "知", "県" }, "高知県", "こうちけん", 500, "都道府県「こうちけん」")
combo(11, { "福", "岡", "県" }, "福岡県", "ふくおかけん", 500, "都道府県「ふくおかけん」")
combo(11, { "佐", "賀", "県" }, "佐賀県", "さがけん", 500, "都道府県「さがけん」")
combo(11, { "長", "崎", "県" }, "長崎県", "ながさきけん", 500, "都道府県「ながさきけん」")
combo(11, { "熊", "本", "県" }, "熊本県", "くまもとけん", 500, "都道府県「くまもとけん」")
combo(11, { "大", "分", "県" }, "大分県", "おおいたけん", 500, "都道府県「おおいたけん」")
combo(11, { "宮", "崎", "県" }, "宮崎県", "みやざきけん", 500, "都道府県「みやざきけん」")
combo(11, { "鹿", "児", "島", "県" }, "鹿児島県", "かごしまけん", 650, "都道府県「かごしまけん」")
combo(11, { "沖", "縄", "県" }, "沖縄県", "おきなわけん", 500, "都道府県「おきなわけん」")
-- 🐭 干支（1文字は入手で発見）
combo(12, { "子" }, "子", "ね", 300, "干支「ね」。卵から生まれたら図鑑にのる")
combo(12, { "丑" }, "丑", "うし", 300, "干支「うし」。卵から生まれたら図鑑にのる")
combo(12, { "寅" }, "寅", "とら", 300, "干支「とら」。卵から生まれたら図鑑にのる")
combo(12, { "卯" }, "卯", "う", 300, "干支「う」。卵から生まれたら図鑑にのる")
combo(12, { "辰" }, "辰", "たつ", 300, "干支「たつ」。卵から生まれたら図鑑にのる")
combo(12, { "巳" }, "巳", "み", 300, "干支「み」。卵から生まれたら図鑑にのる")
combo(12, { "午" }, "午", "うま", 300, "干支「うま」。卵から生まれたら図鑑にのる")
combo(12, { "未" }, "未", "ひつじ", 300, "干支「ひつじ」。卵から生まれたら図鑑にのる")
combo(12, { "申" }, "申", "さる", 300, "干支「さる」。卵から生まれたら図鑑にのる")
combo(12, { "酉" }, "酉", "とり", 300, "干支「とり」。卵から生まれたら図鑑にのる")
combo(12, { "戌" }, "戌", "いぬ", 300, "干支「いぬ」。卵から生まれたら図鑑にのる")
combo(12, { "亥" }, "亥", "い", 300, "干支「い」。卵から生まれたら図鑑にのる")
-- 🪐 惑星
combo(13, { "水", "星" }, "水星", "すいせい", 600, "惑星「すいせい」")
combo(13, { "金", "星" }, "金星", "きんせい", 600, "惑星「きんせい」")
combo(13, { "地", "球" }, "地球", "ちきゅう", 600, "惑星「ちきゅう」")
combo(13, { "火", "星" }, "火星", "かせい", 600, "惑星「かせい」")
combo(13, { "木", "星" }, "木星", "もくせい", 600, "惑星「もくせい」")
combo(13, { "土", "星" }, "土星", "どせい", 600, "惑星「どせい」")
combo(13, { "天", "王", "星" }, "天王星", "てんのうせい", 600, "惑星「てんのうせい」")
combo(13, { "海", "王", "星" }, "海王星", "かいおうせい", 600, "惑星「かいおうせい」")
-- 🍣 寿司ネタ
combo(14, { "鮪" }, "鮪", "まぐろ", 450, "寿司ネタ「まぐろ」。卵から生まれたら図鑑にのる")
combo(14, { "鯛" }, "鯛", "たい", 450, "寿司ネタ「たい」。卵から生まれたら図鑑にのる")
combo(14, { "海", "老" }, "海老", "えび", 550, "寿司ネタ「えび」")
combo(14, { "穴", "子" }, "穴子", "あなご", 550, "寿司ネタ「あなご」")
combo(14, { "鮭" }, "鮭", "さけ", 450, "寿司ネタ「さけ」。卵から生まれたら図鑑にのる")
combo(14, { "烏", "賊" }, "烏賊", "いか", 550, "寿司ネタ「いか」")
combo(14, { "蛸" }, "蛸", "たこ", 450, "寿司ネタ「たこ」。卵から生まれたら図鑑にのる")
combo(14, { "雲", "丹" }, "雲丹", "うに", 550, "寿司ネタ「うに」")
combo(14, { "帆", "立" }, "帆立", "ほたて", 550, "寿司ネタ「ほたて」")
combo(14, { "鰻" }, "鰻", "うなぎ", 450, "寿司ネタ「うなぎ」。卵から生まれたら図鑑にのる")
combo(14, { "鯵" }, "鯵", "あじ", 450, "寿司ネタ「あじ」。卵から生まれたら図鑑にのる")
combo(14, { "鰯" }, "鰯", "いわし", 450, "寿司ネタ「いわし」。卵から生まれたら図鑑にのる")
combo(14, { "鯖" }, "鯖", "さば", 450, "寿司ネタ「さば」。卵から生まれたら図鑑にのる")
combo(14, { "平", "目" }, "平目", "ひらめ", 550, "寿司ネタ「ひらめ」")
combo(14, { "玉", "子" }, "玉子", "たまご", 550, "寿司ネタ「たまご」")
-- 🦖 恐竜
combo(15, { "暴", "竜" }, "暴竜", "ぼうりゅう", 700, "恐竜「ティラノサウルス」")
combo(15, { "角", "竜" }, "角竜", "かくりゅう", 700, "恐竜「トリケラトプス」")
combo(15, { "剣", "竜" }, "剣竜", "けんりゅう", 700, "恐竜「ステゴサウルス」")
combo(15, { "雷", "竜" }, "雷竜", "らいりゅう", 700, "恐竜「ブロントサウルス」")
combo(15, { "翼", "竜" }, "翼竜", "よくりゅう", 700, "恐竜「プテラノドン」")
combo(15, { "首", "長", "竜" }, "首長竜", "くびながりゅう", 700, "恐竜「プレシオサウルス」")
combo(15, { "甲", "竜" }, "甲竜", "こうりゅう", 700, "恐竜「アンキロサウルス」")
combo(15, { "棘", "竜" }, "棘竜", "きょくりゅう", 700, "恐竜「スピノサウルス」")
combo(15, { "嘴", "竜" }, "嘴竜", "しりゅう", 700, "恐竜「ハドロサウルス」")
combo(15, { "堅", "頭", "竜" }, "堅頭竜", "けんとうりゅう", 700, "恐竜「パキケファロサウルス」")
-- 🌈 虹の色（1文字は入手で発見）
combo(16, { "赤" }, "赤", "あか", 250, "虹の色「あか」。卵から生まれたら図鑑にのる")
combo(16, { "橙" }, "橙", "だいだい", 250, "虹の色「だいだい」。卵から生まれたら図鑑にのる")
combo(16, { "黄" }, "黄", "き", 250, "虹の色「き」。卵から生まれたら図鑑にのる")
combo(16, { "緑" }, "緑", "みどり", 250, "虹の色「みどり」。卵から生まれたら図鑑にのる")
combo(16, { "青" }, "青", "あお", 250, "虹の色「あお」。卵から生まれたら図鑑にのる")
combo(16, { "藍" }, "藍", "あい", 250, "虹の色「あい」。卵から生まれたら図鑑にのる")
combo(16, { "紫" }, "紫", "むらさき", 250, "虹の色「むらさき」。卵から生まれたら図鑑にのる")
-- 🎵 音階
combo(17, { "ど" }, "ど", "ど", 200, "音階「ど」。卵から生まれたら図鑑にのる")
combo(17, { "れ" }, "れ", "れ", 200, "音階「れ」。卵から生まれたら図鑑にのる")
combo(17, { "み" }, "み", "み", 200, "音階「み」。卵から生まれたら図鑑にのる")
combo(17, { "ふ", "ぁ" }, "ふぁ", "ふぁ", 200, "音階「ふぁ」")
combo(17, { "そ" }, "そ", "そ", 200, "音階「そ」。卵から生まれたら図鑑にのる")
combo(17, { "ら" }, "ら", "ら", 200, "音階「ら」。卵から生まれたら図鑑にのる")
combo(17, { "し" }, "し", "し", 200, "音階「し」。卵から生まれたら図鑑にのる")
-- 🏔️ 日本の山
combo(18, { "富", "士", "山" }, "富士山", "ふじさん", 650, "日本の山「ふじさん」")
combo(18, { "立", "山" }, "立山", "たてやま", 650, "日本の山「たてやま」")
combo(18, { "白", "山" }, "白山", "はくさん", 650, "日本の山「はくさん」")
combo(18, { "槍", "ヶ", "岳" }, "槍ヶ岳", "やりがたけ", 650, "日本の山「やりがたけ」")
combo(18, { "穂", "高", "岳" }, "穂高岳", "ほたかだけ", 650, "日本の山「ほたかだけ」")
combo(18, { "阿", "蘇", "山" }, "阿蘇山", "あそさん", 650, "日本の山「あそさん」")
combo(18, { "桜", "島" }, "桜島", "さくらじま", 650, "日本の山「さくらじま」")
combo(18, { "筑", "波", "山" }, "筑波山", "つくばさん", 650, "日本の山「つくばさん」")
combo(18, { "高", "尾", "山" }, "高尾山", "たかおさん", 650, "日本の山「たかおさん」")
combo(18, { "浅", "間", "山" }, "浅間山", "あさまやま", 650, "日本の山「あさまやま」")
-- 🐟 魚へん（1文字は入手で発見）
combo(19, { "鯛" }, "鯛", "たい", 400, "魚へん「たい」。卵から生まれたら図鑑にのる")
combo(19, { "鮪" }, "鮪", "まぐろ", 400, "魚へん「まぐろ」。卵から生まれたら図鑑にのる")
combo(19, { "鮭" }, "鮭", "さけ", 400, "魚へん「さけ」。卵から生まれたら図鑑にのる")
combo(19, { "鯖" }, "鯖", "さば", 400, "魚へん「さば」。卵から生まれたら図鑑にのる")
combo(19, { "鰯" }, "鰯", "いわし", 400, "魚へん「いわし」。卵から生まれたら図鑑にのる")
combo(19, { "鯵" }, "鯵", "あじ", 400, "魚へん「あじ」。卵から生まれたら図鑑にのる")
combo(19, { "鰻" }, "鰻", "うなぎ", 400, "魚へん「うなぎ」。卵から生まれたら図鑑にのる")
combo(19, { "鮎" }, "鮎", "あゆ", 400, "魚へん「あゆ」。卵から生まれたら図鑑にのる")
combo(19, { "鯉" }, "鯉", "こい", 400, "魚へん「こい」。卵から生まれたら図鑑にのる")
combo(19, { "鱸" }, "鱸", "すずき", 400, "魚へん「すずき」。卵から生まれたら図鑑にのる")
-- 🌲 木へん（1文字は入手で発見）
combo(20, { "桜" }, "桜", "さくら", 400, "木へん「さくら」。卵から生まれたら図鑑にのる")
combo(20, { "松" }, "松", "まつ", 400, "木へん「まつ」。卵から生まれたら図鑑にのる")
combo(20, { "杉" }, "杉", "すぎ", 400, "木へん「すぎ」。卵から生まれたら図鑑にのる")
combo(20, { "梅" }, "梅", "うめ", 400, "木へん「うめ」。卵から生まれたら図鑑にのる")
combo(20, { "桃" }, "桃", "もも", 400, "木へん「もも」。卵から生まれたら図鑑にのる")
combo(20, { "梨" }, "梨", "なし", 400, "木へん「なし」。卵から生まれたら図鑑にのる")
combo(20, { "柿" }, "柿", "かき", 400, "木へん「かき」。卵から生まれたら図鑑にのる")
combo(20, { "桐" }, "桐", "きり", 400, "木へん「きり」。卵から生まれたら図鑑にのる")
combo(20, { "楓" }, "楓", "かえで", 400, "木へん「かえで」。卵から生まれたら図鑑にのる")
combo(20, { "榎" }, "榎", "えのき", 400, "木へん「えのき」。卵から生まれたら図鑑にのる")

-- 🏛️ 県庁所在地47（都道府県と違うところが学び）
combo(21, { "札", "幌" }, "札幌", "さっぽろ", 500, "県庁所在地「さっぽろ」")
combo(21, { "青", "森" }, "青森", "あおもり", 500, "県庁所在地「あおもり」")
combo(21, { "盛", "岡" }, "盛岡", "もりおか", 500, "県庁所在地「もりおか」")
combo(21, { "仙", "台" }, "仙台", "せんだい", 500, "県庁所在地「せんだい」")
combo(21, { "秋", "田" }, "秋田", "あきた", 500, "県庁所在地「あきた」")
combo(21, { "山", "形" }, "山形", "やまがた", 500, "県庁所在地「やまがた」")
combo(21, { "福", "島" }, "福島", "ふくしま", 500, "県庁所在地「ふくしま」")
combo(21, { "水", "戸" }, "水戸", "みと", 500, "県庁所在地「みと」")
combo(21, { "宇", "都", "宮" }, "宇都宮", "うつのみや", 650, "県庁所在地「うつのみや」")
combo(21, { "前", "橋" }, "前橋", "まえばし", 500, "県庁所在地「まえばし」")
combo(21, { "さ", "い", "た", "ま" }, "さいたま", "さいたま", 800, "県庁所在地「さいたま」")
combo(21, { "千", "葉" }, "千葉", "ちば", 500, "県庁所在地「ちば」")
combo(21, { "東", "京" }, "東京", "とうきょう", 500, "県庁所在地「とうきょう」")
combo(21, { "横", "浜" }, "横浜", "よこはま", 500, "県庁所在地「よこはま」")
combo(21, { "新", "潟" }, "新潟", "にいがた", 500, "県庁所在地「にいがた」")
combo(21, { "富", "山" }, "富山", "とやま", 500, "県庁所在地「とやま」")
combo(21, { "金", "沢" }, "金沢", "かなざわ", 500, "県庁所在地「かなざわ」")
combo(21, { "福", "井" }, "福井", "ふくい", 500, "県庁所在地「ふくい」")
combo(21, { "甲", "府" }, "甲府", "こうふ", 500, "県庁所在地「こうふ」")
combo(21, { "長", "野" }, "長野", "ながの", 500, "県庁所在地「ながの」")
combo(21, { "岐", "阜" }, "岐阜", "ぎふ", 500, "県庁所在地「ぎふ」")
combo(21, { "静", "岡" }, "静岡", "しずおか", 500, "県庁所在地「しずおか」")
combo(21, { "名", "古", "屋" }, "名古屋", "なごや", 650, "県庁所在地「なごや」")
combo(21, { "津" }, "津", "つ", 450, "県庁所在地「つ」。卵から生まれたら図鑑にのる")
combo(21, { "大", "津" }, "大津", "おおつ", 500, "県庁所在地「おおつ」")
combo(21, { "京", "都" }, "京都", "きょうと", 500, "県庁所在地「きょうと」")
combo(21, { "大", "阪" }, "大阪", "おおさか", 500, "県庁所在地「おおさか」")
combo(21, { "神", "戸" }, "神戸", "こうべ", 500, "県庁所在地「こうべ」")
combo(21, { "奈", "良" }, "奈良", "なら", 500, "県庁所在地「なら」")
combo(21, { "和", "歌", "山" }, "和歌山", "わかやま", 650, "県庁所在地「わかやま」")
combo(21, { "鳥", "取" }, "鳥取", "とっとり", 500, "県庁所在地「とっとり」")
combo(21, { "松", "江" }, "松江", "まつえ", 500, "県庁所在地「まつえ」")
combo(21, { "岡", "山" }, "岡山", "おかやま", 500, "県庁所在地「おかやま」")
combo(21, { "広", "島" }, "広島", "ひろしま", 500, "県庁所在地「ひろしま」")
combo(21, { "山", "口" }, "山口", "やまぐち", 500, "県庁所在地「やまぐち」")
combo(21, { "徳", "島" }, "徳島", "とくしま", 500, "県庁所在地「とくしま」")
combo(21, { "高", "松" }, "高松", "たかまつ", 500, "県庁所在地「たかまつ」")
combo(21, { "松", "山" }, "松山", "まつやま", 500, "県庁所在地「まつやま」")
combo(21, { "高", "知" }, "高知", "こうち", 500, "県庁所在地「こうち」")
combo(21, { "福", "岡" }, "福岡", "ふくおか", 500, "県庁所在地「ふくおか」")
combo(21, { "佐", "賀" }, "佐賀", "さが", 500, "県庁所在地「さが」")
combo(21, { "長", "崎" }, "長崎", "ながさき", 500, "県庁所在地「ながさき」")
combo(21, { "熊", "本" }, "熊本", "くまもと", 500, "県庁所在地「くまもと」")
combo(21, { "大", "分" }, "大分", "おおいた", 500, "県庁所在地「おおいた」")
combo(21, { "宮", "崎" }, "宮崎", "みやざき", 500, "県庁所在地「みやざき」")
combo(21, { "鹿", "児", "島" }, "鹿児島", "かごしま", 650, "県庁所在地「かごしま」")
combo(21, { "那", "覇" }, "那覇", "なは", 500, "県庁所在地「なは」")
-- 🐟 魚（漢字表記。1文字は入手で発見、寿司ネタ・魚へんと重なる分は両方発見）
combo(22, { "鮪" }, "鮪", "まぐろ", 450, "魚「まぐろ」。卵から生まれたら図鑑にのる")
combo(22, { "鰹" }, "鰹", "かつお", 450, "魚「かつお」。卵から生まれたら図鑑にのる")
combo(22, { "鯖" }, "鯖", "さば", 450, "魚「さば」。卵から生まれたら図鑑にのる")
combo(22, { "鰯" }, "鰯", "いわし", 450, "魚「いわし」。卵から生まれたら図鑑にのる")
combo(22, { "秋", "刀", "魚" }, "秋刀魚", "さんま", 650, "魚「さんま」")
combo(22, { "河", "豚" }, "河豚", "ふぐ", 550, "魚「ふぐ」")
combo(22, { "海", "老" }, "海老", "えび", 550, "魚「えび」")
combo(22, { "烏", "賊" }, "烏賊", "いか", 550, "魚「いか」")
combo(22, { "蛸" }, "蛸", "たこ", 450, "魚「たこ」。卵から生まれたら図鑑にのる")
combo(22, { "鯨" }, "鯨", "くじら", 450, "魚「くじら」。卵から生まれたら図鑑にのる")
combo(22, { "鮫" }, "鮫", "さめ", 450, "魚「さめ」。卵から生まれたら図鑑にのる")
combo(22, { "鰻" }, "鰻", "うなぎ", 450, "魚「うなぎ」。卵から生まれたら図鑑にのる")
combo(22, { "鯛" }, "鯛", "たい", 450, "魚「たい」。卵から生まれたら図鑑にのる")
combo(22, { "鮭" }, "鮭", "さけ", 450, "魚「さけ」。卵から生まれたら図鑑にのる")
combo(22, { "鱒" }, "鱒", "ます", 450, "魚「ます」。卵から生まれたら図鑑にのる")
combo(22, { "鯉" }, "鯉", "こい", 450, "魚「こい」。卵から生まれたら図鑑にのる")
combo(22, { "鮒" }, "鮒", "ふな", 450, "魚「ふな」。卵から生まれたら図鑑にのる")
combo(22, { "泥", "鰌" }, "泥鰌", "どじょう", 550, "魚「どじょう」")
combo(22, { "鰤" }, "鰤", "ぶり", 450, "魚「ぶり」。卵から生まれたら図鑑にのる")
combo(22, { "鯵" }, "鯵", "あじ", 450, "魚「あじ」。卵から生まれたら図鑑にのる")
combo(22, { "鰈" }, "鰈", "かれい", 450, "魚「かれい」。卵から生まれたら図鑑にのる")
combo(22, { "鱚" }, "鱚", "きす", 450, "魚「きす」。卵から生まれたら図鑑にのる")
combo(22, { "鮃" }, "鮃", "ひらめ", 450, "魚「ひらめ」。卵から生まれたら図鑑にのる")
combo(22, { "鱈" }, "鱈", "たら", 450, "魚「たら」。卵から生まれたら図鑑にのる")
combo(22, { "鮎" }, "鮎", "あゆ", 450, "魚「あゆ」。卵から生まれたら図鑑にのる")
combo(22, { "鯰" }, "鯰", "なまず", 450, "魚「なまず」。卵から生まれたら図鑑にのる")
combo(22, { "鰆" }, "鰆", "さわら", 450, "魚「さわら」。卵から生まれたら図鑑にのる")
combo(22, { "鰊" }, "鰊", "にしん", 450, "魚「にしん」。卵から生まれたら図鑑にのる")
combo(22, { "鱸" }, "鱸", "すずき", 450, "魚「すずき」。卵から生まれたら図鑑にのる")
combo(22, { "鮟", "鱇" }, "鮟鱇", "あんこう", 550, "魚「あんこう」")
-- 🦁 動物（漢字表記。海豚・河馬みたいな驚き系入り）
combo(23, { "象" }, "象", "ぞう", 400, "動物「ぞう」。卵から生まれたら図鑑にのる")
combo(23, { "虎" }, "虎", "とら", 400, "動物「とら」。卵から生まれたら図鑑にのる")
combo(23, { "狼" }, "狼", "おおかみ", 400, "動物「おおかみ」。卵から生まれたら図鑑にのる")
combo(23, { "狐" }, "狐", "きつね", 400, "動物「きつね」。卵から生まれたら図鑑にのる")
combo(23, { "狸" }, "狸", "たぬき", 400, "動物「たぬき」。卵から生まれたら図鑑にのる")
combo(23, { "熊" }, "熊", "くま", 400, "動物「くま」。卵から生まれたら図鑑にのる")
combo(23, { "鹿" }, "鹿", "しか", 400, "動物「しか」。卵から生まれたら図鑑にのる")
combo(23, { "猿" }, "猿", "さる", 400, "動物「さる」。卵から生まれたら図鑑にのる")
combo(23, { "兎" }, "兎", "うさぎ", 400, "動物「うさぎ」。卵から生まれたら図鑑にのる")
combo(23, { "鼠" }, "鼠", "ねずみ", 400, "動物「ねずみ」。卵から生まれたら図鑑にのる")
combo(23, { "牛" }, "牛", "うし", 400, "動物「うし」。卵から生まれたら図鑑にのる")
combo(23, { "馬" }, "馬", "うま", 400, "動物「うま」。卵から生まれたら図鑑にのる")
combo(23, { "羊" }, "羊", "ひつじ", 400, "動物「ひつじ」。卵から生まれたら図鑑にのる")
combo(23, { "豚" }, "豚", "ぶた", 400, "動物「ぶた」。卵から生まれたら図鑑にのる")
combo(23, { "犬" }, "犬", "いぬ", 400, "動物「いぬ」。卵から生まれたら図鑑にのる")
combo(23, { "猫" }, "猫", "ねこ", 400, "動物「ねこ」。卵から生まれたら図鑑にのる")
combo(23, { "龍" }, "龍", "りゅう", 400, "動物「りゅう」。卵から生まれたら図鑑にのる")
combo(23, { "麒", "麟" }, "麒麟", "きりん", 550, "動物「きりん」")
combo(23, { "鳳", "凰" }, "鳳凰", "ほうおう", 550, "動物「ほうおう」")
combo(23, { "亀" }, "亀", "かめ", 400, "動物「かめ」。卵から生まれたら図鑑にのる")
combo(23, { "蛇" }, "蛇", "へび", 400, "動物「へび」。卵から生まれたら図鑑にのる")
combo(23, { "蛙" }, "蛙", "かえる", 400, "動物「かえる」。卵から生まれたら図鑑にのる")
combo(23, { "蝙", "蝠" }, "蝙蝠", "こうもり", 550, "動物「こうもり」")
combo(23, { "海", "豚" }, "海豚", "いるか", 550, "動物「いるか」")
combo(23, { "河", "馬" }, "河馬", "かば", 550, "動物「かば」")
combo(23, { "駱", "駝" }, "駱駝", "らくだ", 550, "動物「らくだ」")
combo(23, { "麝", "香", "猫" }, "麝香猫", "じゃこうねこ", 650, "動物「じゃこうねこ」")
combo(23, { "獅", "子" }, "獅子", "しし", 550, "動物「しし」")
combo(23, { "豹" }, "豹", "ひょう", 400, "動物「ひょう」。卵から生まれたら図鑑にのる")
combo(23, { "犀" }, "犀", "さい", 400, "動物「さい」。卵から生まれたら図鑑にのる")
-- 🌍 国名（漢字表記。長いものは石板になる）
combo(24, { "亜", "米", "利", "加" }, "亜米利加", "あめりか", 750, "国名「あめりか」")
combo(24, { "英", "吉", "利" }, "英吉利", "いぎりす", 650, "国名「いぎりす」")
combo(24, { "仏", "蘭", "西" }, "仏蘭西", "ふらんす", 650, "国名「ふらんす」")
combo(24, { "独", "逸" }, "独逸", "どいつ", 550, "国名「どいつ」")
combo(24, { "伊", "太", "利", "亜" }, "伊太利亜", "いたりあ", 750, "国名「いたりあ」")
combo(24, { "西", "班", "牙" }, "西班牙", "すぺいん", 650, "国名「すぺいん」")
combo(24, { "葡", "萄", "牙" }, "葡萄牙", "ぽるとがる", 650, "国名「ぽるとがる」")
combo(24, { "露", "西", "亜" }, "露西亜", "ろしあ", 650, "国名「ろしあ」")
combo(24, { "中", "国" }, "中国", "ちゅうごく", 550, "国名「ちゅうごく」")
combo(24, { "韓", "国" }, "韓国", "かんこく", 550, "国名「かんこく」")
combo(24, { "印", "度" }, "印度", "いんど", 550, "国名「いんど」")
combo(24, { "泰" }, "泰", "たい", 450, "国名「たい」。卵から生まれたら図鑑にのる")
combo(24, { "越", "南" }, "越南", "べとなむ", 550, "国名「べとなむ」")
combo(24, { "濠", "太", "剌", "利", "亜" }, "濠太剌利亜", "おーすとらりあ", 850, "国名「おーすとらりあ」")
combo(24, { "加", "奈", "陀" }, "加奈陀", "かなだ", 650, "国名「かなだ」")
combo(24, { "墨", "西", "哥" }, "墨西哥", "めきしこ", 650, "国名「めきしこ」")
combo(24, { "伯", "剌", "西", "爾" }, "伯剌西爾", "ぶらじる", 750, "国名「ぶらじる」")
combo(24, { "亜", "爾", "然", "丁" }, "亜爾然丁", "あるぜんちん", 750, "国名「あるぜんちん」")
combo(24, { "埃", "及" }, "埃及", "えじぷと", 550, "国名「えじぷと」")
combo(24, { "土", "耳", "古" }, "土耳古", "とるこ", 650, "国名「とるこ」")
combo(24, { "希", "臘" }, "希臘", "ぎりしゃ", 550, "国名「ぎりしゃ」")
combo(24, { "和", "蘭" }, "和蘭", "おらんだ", 550, "国名「おらんだ」")
combo(24, { "瑞", "西" }, "瑞西", "すいす", 550, "国名「すいす」")
combo(24, { "瑞", "典" }, "瑞典", "すうぇーでん", 550, "国名「すうぇーでん」")
combo(24, { "諾", "威" }, "諾威", "のるうぇー", 550, "国名「のるうぇー」")
combo(24, { "芬", "蘭" }, "芬蘭", "ふぃんらんど", 550, "国名「ふぃんらんど」")
combo(24, { "墺", "太", "利" }, "墺太利", "おーすとりあ", 650, "国名「おーすとりあ」")
combo(24, { "波", "蘭" }, "波蘭", "ぽーらんど", 550, "国名「ぽーらんど」")
combo(24, { "匈", "牙", "利" }, "匈牙利", "はんがりー", 650, "国名「はんがりー」")
combo(24, { "捷", "克" }, "捷克", "ちぇこ", 550, "国名「ちぇこ」")
-- ⚽ スポーツ（漢字表記）
combo(25, { "野", "球" }, "野球", "やきゅう", 550, "スポーツ「やきゅう」")
combo(25, { "蹴", "球" }, "蹴球", "しゅうきゅう", 550, "スポーツ「サッカー」")
combo(25, { "籠", "球" }, "籠球", "ろうきゅう", 550, "スポーツ「バスケットボール」")
combo(25, { "排", "球" }, "排球", "はいきゅう", 550, "スポーツ「バレーボール」")
combo(25, { "庭", "球" }, "庭球", "ていきゅう", 550, "スポーツ「テニス」")
combo(25, { "卓", "球" }, "卓球", "たっきゅう", 550, "スポーツ「たっきゅう」")
combo(25, { "羽", "球" }, "羽球", "うきゅう", 550, "スポーツ「バドミントン」")
combo(25, { "柔", "道" }, "柔道", "じゅうどう", 550, "スポーツ「じゅうどう」")
combo(25, { "剣", "道" }, "剣道", "けんどう", 550, "スポーツ「けんどう」")
combo(25, { "空", "手" }, "空手", "からて", 550, "スポーツ「からて」")
combo(25, { "相", "撲" }, "相撲", "すもう", 550, "スポーツ「すもう」")
combo(25, { "水", "泳" }, "水泳", "すいえい", 550, "スポーツ「すいえい」")
combo(25, { "陸", "上" }, "陸上", "りくじょう", 550, "スポーツ「りくじょう」")
combo(25, { "体", "操" }, "体操", "たいそう", 550, "スポーツ「たいそう」")
combo(25, { "射", "撃" }, "射撃", "しゃげき", 550, "スポーツ「しゃげき」")
combo(25, { "弓", "道" }, "弓道", "きゅうどう", 550, "スポーツ「きゅうどう」")
combo(25, { "馬", "術" }, "馬術", "ばじゅつ", 550, "スポーツ「ばじゅつ」")
combo(25, { "自", "転", "車" }, "自転車", "じてんしゃ", 650, "スポーツ「じてんしゃ」")
combo(25, { "拳", "闘" }, "拳闘", "けんとう", 550, "スポーツ「ボクシング」")
combo(25, { "氷", "球" }, "氷球", "ひょうきゅう", 550, "スポーツ「アイスホッケー」")
combo(25, { "雪", "滑" }, "雪滑", "せっかつ", 550, "スポーツ「スキー」")
combo(25, { "闘", "球" }, "闘球", "とうきゅう", 550, "スポーツ「ラグビー」")
combo(25, { "送", "球" }, "送球", "そうきゅう", 550, "スポーツ「ハンドボール」")
combo(25, { "馬", "拉", "松" }, "馬拉松", "ばらそん", 650, "スポーツ「マラソン」")
combo(25, { "漕", "艇" }, "漕艇", "そうてい", 550, "スポーツ「ボート」")
combo(25, { "合", "気", "道" }, "合気道", "あいきどう", 650, "スポーツ「あいきどう」")
combo(25, { "拳", "法" }, "拳法", "けんぽう", 550, "スポーツ「けんぽう」")
combo(25, { "登", "山" }, "登山", "とざん", 550, "スポーツ「とざん」")
-- 👨‍👩‍👧 名字（多い順100。解説に順位）
combo(26, { "佐", "藤" }, "佐藤", "さとう", 500, "名字「さとう」", "佐藤：全国で1番目に多い名字")
combo(26, { "鈴", "木" }, "鈴木", "すずき", 500, "名字「すずき」", "鈴木：全国で2番目に多い名字")
combo(26, { "高", "橋" }, "高橋", "たかはし", 500, "名字「たかはし」", "高橋：全国で3番目に多い名字")
combo(26, { "田", "中" }, "田中", "たなか", 500, "名字「たなか」", "田中：全国で4番目に多い名字")
combo(26, { "伊", "藤" }, "伊藤", "いとう", 500, "名字「いとう」", "伊藤：全国で5番目に多い名字")
combo(26, { "渡", "辺" }, "渡辺", "わたなべ", 500, "名字「わたなべ」", "渡辺：全国で6番目に多い名字")
combo(26, { "山", "本" }, "山本", "やまもと", 500, "名字「やまもと」", "山本：全国で7番目に多い名字")
combo(26, { "中", "村" }, "中村", "なかむら", 500, "名字「なかむら」", "中村：全国で8番目に多い名字")
combo(26, { "小", "林" }, "小林", "こばやし", 500, "名字「こばやし」", "小林：全国で9番目に多い名字")
combo(26, { "加", "藤" }, "加藤", "かとう", 500, "名字「かとう」", "加藤：全国で10番目に多い名字")
combo(26, { "吉", "田" }, "吉田", "よしだ", 500, "名字「よしだ」", "吉田：全国で11番目に多い名字")
combo(26, { "山", "田" }, "山田", "やまだ", 500, "名字「やまだ」", "山田：全国で12番目に多い名字")
combo(26, { "佐", "々", "木" }, "佐々木", "ささき", 500, "名字「ささき」", "佐々木：全国で13番目に多い名字")
combo(26, { "山", "口" }, "山口", "やまぐち", 500, "名字「やまぐち」", "山口：全国で14番目に多い名字")
combo(26, { "松", "本" }, "松本", "まつもと", 500, "名字「まつもと」", "松本：全国で15番目に多い名字")
combo(26, { "井", "上" }, "井上", "いのうえ", 500, "名字「いのうえ」", "井上：全国で16番目に多い名字")
combo(26, { "木", "村" }, "木村", "きむら", 500, "名字「きむら」", "木村：全国で17番目に多い名字")
combo(26, { "林" }, "林", "はやし", 500, "名字「はやし」。卵から生まれたら図鑑にのる", "林：全国で18番目に多い名字")
combo(26, { "斎", "藤" }, "斎藤", "さいとう", 500, "名字「さいとう」", "斎藤：全国で19番目に多い名字")
combo(26, { "清", "水" }, "清水", "しみず", 500, "名字「しみず」", "清水：全国で20番目に多い名字")
combo(26, { "山", "崎" }, "山崎", "やまざき", 500, "名字「やまざき」", "山崎：全国で21番目に多い名字")
combo(26, { "森" }, "森", "もり", 500, "名字「もり」。卵から生まれたら図鑑にのる", "森：全国で22番目に多い名字")
combo(26, { "池", "田" }, "池田", "いけだ", 500, "名字「いけだ」", "池田：全国で23番目に多い名字")
combo(26, { "橋", "本" }, "橋本", "はしもと", 500, "名字「はしもと」", "橋本：全国で24番目に多い名字")
combo(26, { "阿", "部" }, "阿部", "あべ", 500, "名字「あべ」", "阿部：全国で25番目に多い名字")
combo(26, { "石", "川" }, "石川", "いしかわ", 500, "名字「いしかわ」", "石川：全国で26番目に多い名字")
combo(26, { "山", "下" }, "山下", "やました", 500, "名字「やました」", "山下：全国で27番目に多い名字")
combo(26, { "中", "島" }, "中島", "なかじま", 500, "名字「なかじま」", "中島：全国で28番目に多い名字")
combo(26, { "石", "井" }, "石井", "いしい", 500, "名字「いしい」", "石井：全国で29番目に多い名字")
combo(26, { "小", "川" }, "小川", "おがわ", 500, "名字「おがわ」", "小川：全国で30番目に多い名字")
combo(26, { "前", "田" }, "前田", "まえだ", 500, "名字「まえだ」", "前田：全国で31番目に多い名字")
combo(26, { "岡", "田" }, "岡田", "おかだ", 500, "名字「おかだ」", "岡田：全国で32番目に多い名字")
combo(26, { "長", "谷", "川" }, "長谷川", "はせがわ", 500, "名字「はせがわ」", "長谷川：全国で33番目に多い名字")
combo(26, { "藤", "田" }, "藤田", "ふじた", 500, "名字「ふじた」", "藤田：全国で34番目に多い名字")
combo(26, { "後", "藤" }, "後藤", "ごとう", 500, "名字「ごとう」", "後藤：全国で35番目に多い名字")
combo(26, { "近", "藤" }, "近藤", "こんどう", 500, "名字「こんどう」", "近藤：全国で36番目に多い名字")
combo(26, { "村", "上" }, "村上", "むらかみ", 500, "名字「むらかみ」", "村上：全国で37番目に多い名字")
combo(26, { "遠", "藤" }, "遠藤", "えんどう", 500, "名字「えんどう」", "遠藤：全国で38番目に多い名字")
combo(26, { "青", "木" }, "青木", "あおき", 500, "名字「あおき」", "青木：全国で39番目に多い名字")
combo(26, { "坂", "本" }, "坂本", "さかもと", 500, "名字「さかもと」", "坂本：全国で40番目に多い名字")
combo(26, { "斉", "藤" }, "斉藤", "さいとう", 500, "名字「さいとう」", "斉藤：全国で41番目に多い名字")
combo(26, { "福", "田" }, "福田", "ふくだ", 500, "名字「ふくだ」", "福田：全国で42番目に多い名字")
combo(26, { "太", "田" }, "太田", "おおた", 500, "名字「おおた」", "太田：全国で43番目に多い名字")
combo(26, { "西", "村" }, "西村", "にしむら", 500, "名字「にしむら」", "西村：全国で44番目に多い名字")
combo(26, { "藤", "井" }, "藤井", "ふじい", 500, "名字「ふじい」", "藤井：全国で45番目に多い名字")
combo(26, { "金", "子" }, "金子", "かねこ", 500, "名字「かねこ」", "金子：全国で46番目に多い名字")
combo(26, { "岡", "本" }, "岡本", "おかもと", 500, "名字「おかもと」", "岡本：全国で47番目に多い名字")
combo(26, { "藤", "原" }, "藤原", "ふじわら", 500, "名字「ふじわら」", "藤原：全国で48番目に多い名字")
combo(26, { "三", "浦" }, "三浦", "みうら", 500, "名字「みうら」", "三浦：全国で49番目に多い名字")
combo(26, { "中", "野" }, "中野", "なかの", 500, "名字「なかの」", "中野：全国で50番目に多い名字")
combo(26, { "中", "川" }, "中川", "なかがわ", 500, "名字「なかがわ」", "中川：全国で51番目に多い名字")
combo(26, { "原", "田" }, "原田", "はらだ", 500, "名字「はらだ」", "原田：全国で52番目に多い名字")
combo(26, { "松", "田" }, "松田", "まつだ", 500, "名字「まつだ」", "松田：全国で53番目に多い名字")
combo(26, { "竹", "内" }, "竹内", "たけうち", 500, "名字「たけうち」", "竹内：全国で54番目に多い名字")
combo(26, { "小", "野" }, "小野", "おの", 500, "名字「おの」", "小野：全国で55番目に多い名字")
combo(26, { "田", "村" }, "田村", "たむら", 500, "名字「たむら」", "田村：全国で56番目に多い名字")
combo(26, { "中", "山" }, "中山", "なかやま", 500, "名字「なかやま」", "中山：全国で57番目に多い名字")
combo(26, { "和", "田" }, "和田", "わだ", 500, "名字「わだ」", "和田：全国で58番目に多い名字")
combo(26, { "石", "田" }, "石田", "いしだ", 500, "名字「いしだ」", "石田：全国で59番目に多い名字")
combo(26, { "森", "田" }, "森田", "もりた", 500, "名字「もりた」", "森田：全国で60番目に多い名字")
combo(26, { "小", "島" }, "小島", "こじま", 500, "名字「こじま」", "小島：全国で61番目に多い名字")
combo(26, { "柴", "田" }, "柴田", "しばた", 500, "名字「しばた」", "柴田：全国で62番目に多い名字")
combo(26, { "原" }, "原", "はら", 500, "名字「はら」。卵から生まれたら図鑑にのる", "原：全国で63番目に多い名字")
combo(26, { "宮", "崎" }, "宮崎", "みやざき", 500, "名字「みやざき」", "宮崎：全国で64番目に多い名字")
combo(26, { "酒", "井" }, "酒井", "さかい", 500, "名字「さかい」", "酒井：全国で65番目に多い名字")
combo(26, { "工", "藤" }, "工藤", "くどう", 500, "名字「くどう」", "工藤：全国で66番目に多い名字")
combo(26, { "横", "山" }, "横山", "よこやま", 500, "名字「よこやま」", "横山：全国で67番目に多い名字")
combo(26, { "宮", "本" }, "宮本", "みやもと", 500, "名字「みやもと」", "宮本：全国で68番目に多い名字")
combo(26, { "内", "田" }, "内田", "うちだ", 500, "名字「うちだ」", "内田：全国で69番目に多い名字")
combo(26, { "高", "木" }, "高木", "たかぎ", 500, "名字「たかぎ」", "高木：全国で70番目に多い名字")
combo(26, { "安", "藤" }, "安藤", "あんどう", 500, "名字「あんどう」", "安藤：全国で71番目に多い名字")
combo(26, { "島", "田" }, "島田", "しまだ", 500, "名字「しまだ」", "島田：全国で72番目に多い名字")
combo(26, { "谷", "口" }, "谷口", "たにぐち", 500, "名字「たにぐち」", "谷口：全国で73番目に多い名字")
combo(26, { "大", "野" }, "大野", "おおの", 500, "名字「おおの」", "大野：全国で74番目に多い名字")
combo(26, { "高", "田" }, "高田", "たかだ", 500, "名字「たかだ」", "高田：全国で75番目に多い名字")
combo(26, { "今", "井" }, "今井", "いまい", 500, "名字「いまい」", "今井：全国で76番目に多い名字")
combo(26, { "河", "野" }, "河野", "こうの", 500, "名字「こうの」", "河野：全国で77番目に多い名字")
combo(26, { "藤", "本" }, "藤本", "ふじもと", 500, "名字「ふじもと」", "藤本：全国で78番目に多い名字")
combo(26, { "村", "田" }, "村田", "むらた", 500, "名字「むらた」", "村田：全国で79番目に多い名字")
combo(26, { "武", "田" }, "武田", "たけだ", 500, "名字「たけだ」", "武田：全国で80番目に多い名字")
combo(26, { "上", "田" }, "上田", "うえだ", 500, "名字「うえだ」", "上田：全国で81番目に多い名字")
combo(26, { "杉", "山" }, "杉山", "すぎやま", 500, "名字「すぎやま」", "杉山：全国で82番目に多い名字")
combo(26, { "増", "田" }, "増田", "ますだ", 500, "名字「ますだ」", "増田：全国で83番目に多い名字")
combo(26, { "小", "山" }, "小山", "こやま", 500, "名字「こやま」", "小山：全国で84番目に多い名字")
combo(26, { "大", "塚" }, "大塚", "おおつか", 500, "名字「おおつか」", "大塚：全国で85番目に多い名字")
combo(26, { "千", "葉" }, "千葉", "ちば", 500, "名字「ちば」", "千葉：全国で86番目に多い名字")
combo(26, { "菅", "原" }, "菅原", "すがわら", 500, "名字「すがわら」", "菅原：全国で87番目に多い名字")
combo(26, { "久", "保" }, "久保", "くぼ", 500, "名字「くぼ」", "久保：全国で88番目に多い名字")
combo(26, { "松", "井" }, "松井", "まつい", 500, "名字「まつい」", "松井：全国で89番目に多い名字")
combo(26, { "木", "下" }, "木下", "きのした", 500, "名字「きのした」", "木下：全国で90番目に多い名字")
combo(26, { "野", "口" }, "野口", "のぐち", 500, "名字「のぐち」", "野口：全国で91番目に多い名字")
combo(26, { "野", "村" }, "野村", "のむら", 500, "名字「のむら」", "野村：全国で92番目に多い名字")
combo(26, { "菊", "地" }, "菊地", "きくち", 500, "名字「きくち」", "菊地：全国で93番目に多い名字")
combo(26, { "佐", "野" }, "佐野", "さの", 500, "名字「さの」", "佐野：全国で94番目に多い名字")
combo(26, { "大", "西" }, "大西", "おおにし", 500, "名字「おおにし」", "大西：全国で95番目に多い名字")
combo(26, { "古", "川" }, "古川", "ふるかわ", 500, "名字「ふるかわ」", "古川：全国で96番目に多い名字")
combo(26, { "浜", "田" }, "浜田", "はまだ", 500, "名字「はまだ」", "浜田：全国で97番目に多い名字")
combo(26, { "市", "川" }, "市川", "いちかわ", 500, "名字「いちかわ」", "市川：全国で98番目に多い名字")
combo(26, { "小", "松" }, "小松", "こまつ", 500, "名字「こまつ」", "小松：全国で99番目に多い名字")
combo(26, { "高", "山" }, "高山", "たかやま", 500, "名字「たかやま」", "高山：全国で100番目に多い名字")
-- 🔍 難読名字（読みは発見してからのお楽しみ）
combo(27, { "小", "鳥", "遊" }, "小鳥遊", "たかなし", 700, "難読名字。読みは作ってからのお楽しみ", "小鳥遊（たかなし）：鷹がいないから小鳥が遊ぶ")
combo(27, { "月", "見", "里" }, "月見里", "やまなし", 700, "難読名字。読みは作ってからのお楽しみ", "月見里（やまなし）：山がないから月がよく見える里")
combo(27, { "四", "月", "一", "日" }, "四月一日", "わたぬき", 800, "難読名字。読みは作ってからのお楽しみ", "四月一日（わたぬき）：衣替えで綿を抜く日だから")
combo(27, { "八", "月", "一", "日" }, "八月一日", "ほづみ", 800, "難読名字。読みは作ってからのお楽しみ", "八月一日（ほづみ）：稲穂を摘むころだから")
combo(27, { "九" }, "九", "いちじく", 700, "難読名字。読みは作ってからのお楽しみ", "九（いちじく）：一字で「九（く）」だから")
combo(27, { "凸" }, "凸", "でこ", 700, "難読名字。読みは作ってからのお楽しみ", "凸（でこ）：形そのままの名字")
combo(27, { "凹" }, "凹", "くぼ", 700, "難読名字。読みは作ってからのお楽しみ", "凹（くぼ）：へこんだ形そのままの名字")
combo(27, { "五", "十", "嵐" }, "五十嵐", "いがらし", 700, "難読名字。読みは作ってからのお楽しみ", "五十嵐（いがらし）：五十に嵐と書く")
combo(27, { "東", "海", "林" }, "東海林", "しょうじ", 700, "難読名字。読みは作ってからのお楽しみ", "東海林（しょうじ）：東の海の林と書く")
combo(27, { "御", "手", "洗" }, "御手洗", "みたらい", 700, "難読名字。読みは作ってからのお楽しみ", "御手洗（みたらい）：神社で手を洗う場所の名前")
combo(27, { "薬", "袋" }, "薬袋", "みない", 700, "難読名字。読みは作ってからのお楽しみ", "薬袋（みない）：薬の袋と書く")
combo(27, { "杠" }, "杠", "ゆずりは", 700, "難読名字。読みは作ってからのお楽しみ", "杠（ゆずりは）：植物のユズリハの名前")
combo(27, { "百", "目", "鬼" }, "百目鬼", "どうめき", 700, "難読名字。読みは作ってからのお楽しみ", "百目鬼（どうめき）：目が百もある鬼と書く")
combo(27, { "雲", "母" }, "雲母", "きらら", 700, "難読名字。読みは作ってからのお楽しみ", "雲母（きらら）：きらきら光る鉱物の名前")
combo(27, { "砂", "子" }, "砂子", "いさご", 700, "難読名字。読みは作ってからのお楽しみ", "砂子（いさご）：細かい砂のこと")
combo(27, { "飛", "鳥", "馬" }, "飛鳥馬", "あすま", 700, "難読名字。読みは作ってからのお楽しみ", "飛鳥馬（あすま）：飛ぶ鳥に馬と書く")
combo(27, { "勘", "解", "由", "小", "路" }, "勘解由小路", "かでのこうじ", 800, "難読名字。読みは作ってからのお楽しみ", "勘解由小路（かでのこうじ）：京都の通りの名前")
combo(27, { "勅", "使", "河", "原" }, "勅使河原", "てしがわら", 800, "難読名字。読みは作ってからのお楽しみ", "勅使河原（てしがわら）：勅使が通った河原と書く")
combo(27, { "春", "夏", "冬" }, "春夏冬", "あきない", 700, "難読名字。読みは作ってからのお楽しみ", "春夏冬（あきない）：秋がないから「あきない」")
combo(27, { "一" }, "一", "にのまえ", 700, "難読名字。読みは作ってからのお楽しみ", "一（にのまえ）：二の前に一があるから")
combo(27, { "二" }, "二", "したなが", 700, "難読名字。読みは作ってからのお楽しみ", "二（したなが）：下の線が長いから")
combo(27, { "十" }, "十", "つなし", 700, "難読名字。読みは作ってからのお楽しみ", "十（つなし）：点（つ）がないから")
combo(27, { "日", "下" }, "日下", "くさか", 700, "難読名字。読みは作ってからのお楽しみ", "日下（くさか）：日の下と書く")
combo(27, { "物", "部" }, "物部", "もののべ", 700, "難読名字。読みは作ってからのお楽しみ", "物部（もののべ）：古代の豪族の名前")
combo(27, { "服", "部" }, "服部", "はっとり", 700, "難読名字。読みは作ってからのお楽しみ", "服部（はっとり）：機を織る仕事の名前")
combo(27, { "武", "者", "小", "路" }, "武者小路", "むしゃのこうじ", 800, "難読名字。読みは作ってからのお楽しみ", "武者小路（むしゃのこうじ）：京都の通りの名前")
combo(27, { "姉", "小", "路" }, "姉小路", "あねがこうじ", 700, "難読名字。読みは作ってからのお楽しみ", "姉小路（あねがこうじ）：京都の通りの名前")
combo(27, { "常", "陸" }, "常陸", "ひたち", 700, "難読名字。読みは作ってからのお楽しみ", "常陸（ひたち）：昔の国の名前（今の茨城）")
combo(27, { "陸", "奥" }, "陸奥", "むつ", 700, "難読名字。読みは作ってからのお楽しみ", "陸奥（むつ）：昔の国の名前（今の東北）")
combo(27, { "秦" }, "秦", "はた", 700, "難読名字。読みは作ってからのお楽しみ", "秦（はた）：大陸から来た人々の氏族の名前")
-- 👦 令和7年の男の子の名前（明治安田生命2025年調査・表記上位20）
combo(28, { "湊" }, "湊", "みなと", 550, "令和7年 人気の男の子の名前「みなと」。卵から生まれたら図鑑にのる", "湊（みなと）：令和7年 男の子で1位")
combo(28, { "伊", "織" }, "伊織", "いおり", 550, "令和7年 人気の男の子の名前「いおり」", "伊織（いおり）：令和7年 男の子で2位")
combo(28, { "結", "翔" }, "結翔", "ゆいと", 550, "令和7年 人気の男の子の名前「ゆいと」", "結翔（ゆいと）：令和7年 男の子で2位")
combo(28, { "琉", "生" }, "琉生", "るい", 550, "令和7年 人気の男の子の名前「るい」", "琉生（るい）：令和7年 男の子で4位")
combo(28, { "蓮" }, "蓮", "れん", 550, "令和7年 人気の男の子の名前「れん」。卵から生まれたら図鑑にのる", "蓮（れん）：令和7年 男の子で5位")
combo(28, { "朔" }, "朔", "さく", 550, "令和7年 人気の男の子の名前「さく」。卵から生まれたら図鑑にのる", "朔（さく）：令和7年 男の子で6位")
combo(28, { "碧" }, "碧", "あお", 550, "令和7年 人気の男の子の名前「あお」。卵から生まれたら図鑑にのる", "碧（あお）：令和7年 男の子で6位")
combo(28, { "陽", "向" }, "陽向", "ひなた", 550, "令和7年 人気の男の子の名前「ひなた」", "陽向（ひなた）：令和7年 男の子で8位")
combo(28, { "陽", "翔" }, "陽翔", "はると", 550, "令和7年 人気の男の子の名前「はると」", "陽翔（はると）：令和7年 男の子で8位")
combo(28, { "藍" }, "藍", "らん", 550, "令和7年 人気の男の子の名前「らん」。卵から生まれたら図鑑にのる", "藍（らん）：令和7年 男の子で8位")
combo(28, { "大", "和" }, "大和", "やまと", 550, "令和7年 人気の男の子の名前「やまと」", "大和（やまと）：令和7年 男の子で11位")
combo(28, { "朝", "陽" }, "朝陽", "あさひ", 550, "令和7年 人気の男の子の名前「あさひ」", "朝陽（あさひ）：令和7年 男の子で11位")
combo(28, { "蒼", "空" }, "蒼空", "そら", 550, "令和7年 人気の男の子の名前「そら」", "蒼空（そら）：令和7年 男の子で13位")
combo(28, { "晴" }, "晴", "はる", 550, "令和7年 人気の男の子の名前「はる」。卵から生まれたら図鑑にのる", "晴（はる）：令和7年 男の子で14位")
combo(28, { "大", "翔" }, "大翔", "ひろと", 550, "令和7年 人気の男の子の名前「ひろと」", "大翔（ひろと）：令和7年 男の子で14位")
combo(28, { "暖" }, "暖", "だん", 550, "令和7年 人気の男の子の名前「だん」。卵から生まれたら図鑑にのる", "暖（だん）：令和7年 男の子で14位")
combo(28, { "凪" }, "凪", "なぎ", 550, "令和7年 人気の男の子の名前「なぎ」。卵から生まれたら図鑑にのる", "凪（なぎ）：令和7年 男の子で14位")
combo(28, { "湊", "斗" }, "湊斗", "みなと", 550, "令和7年 人気の男の子の名前「みなと」", "湊斗（みなと）：令和7年 男の子で14位")
combo(28, { "仁" }, "仁", "じん", 550, "令和7年 人気の男の子の名前「じん」。卵から生まれたら図鑑にのる", "仁（じん）：令和7年 男の子で19位")
combo(28, { "陽" }, "陽", "はる", 550, "令和7年 人気の男の子の名前「はる」。卵から生まれたら図鑑にのる", "陽（はる）：令和7年 男の子で20位")
-- 👧 令和7年の女の子の名前（明治安田生命2025年調査・表記上位20）
combo(29, { "翠" }, "翠", "すい", 550, "令和7年 人気の女の子の名前「すい」。卵から生まれたら図鑑にのる", "翠（すい）：令和7年 女の子で1位")
combo(29, { "陽", "葵" }, "陽葵", "ひまり", 550, "令和7年 人気の女の子の名前「ひまり」", "陽葵（ひまり）：令和7年 女の子で2位")
combo(29, { "紬" }, "紬", "つむぎ", 550, "令和7年 人気の女の子の名前「つむぎ」。卵から生まれたら図鑑にのる", "紬（つむぎ）：令和7年 女の子で3位")
combo(29, { "茉", "白" }, "茉白", "ましろ", 550, "令和7年 人気の女の子の名前「ましろ」", "茉白（ましろ）：令和7年 女の子で4位")
combo(29, { "凛" }, "凛", "りん", 550, "令和7年 人気の女の子の名前「りん」。卵から生まれたら図鑑にのる", "凛（りん）：令和7年 女の子で5位")
combo(29, { "陽", "菜" }, "陽菜", "ひな", 550, "令和7年 人気の女の子の名前「ひな」", "陽菜（ひな）：令和7年 女の子で6位")
combo(29, { "心", "陽" }, "心陽", "こはる", 550, "令和7年 人気の女の子の名前「こはる」", "心陽（こはる）：令和7年 女の子で7位")
combo(29, { "彩", "葉" }, "彩葉", "いろは", 550, "令和7年 人気の女の子の名前「いろは」", "彩葉（いろは）：令和7年 女の子で8位")
combo(29, { "詩" }, "詩", "うた", 550, "令和7年 人気の女の子の名前「うた」。卵から生まれたら図鑑にのる", "詩（うた）：令和7年 女の子で8位")
combo(29, { "琴", "葉" }, "琴葉", "ことは", 550, "令和7年 人気の女の子の名前「ことは」", "琴葉（ことは）：令和7年 女の子で10位")
combo(29, { "結", "菜" }, "結菜", "ゆな", 550, "令和7年 人気の女の子の名前「ゆな」", "結菜（ゆな）：令和7年 女の子で10位")
combo(29, { "葵" }, "葵", "あおい", 550, "令和7年 人気の女の子の名前「あおい」。卵から生まれたら図鑑にのる", "葵（あおい）：令和7年 女の子で12位")
combo(29, { "咲", "茉" }, "咲茉", "えま", 550, "令和7年 人気の女の子の名前「えま」", "咲茉（えま）：令和7年 女の子で12位")
combo(29, { "紗", "菜" }, "紗菜", "さな", 550, "令和7年 人気の女の子の名前「さな」", "紗菜（さな）：令和7年 女の子で12位")
combo(29, { "凪", "咲" }, "凪咲", "なぎさ", 550, "令和7年 人気の女の子の名前「なぎさ」", "凪咲（なぎさ）：令和7年 女の子で12位")
combo(29, { "乃", "愛" }, "乃愛", "のあ", 550, "令和7年 人気の女の子の名前「のあ」", "乃愛（のあ）：令和7年 女の子で12位")
combo(29, { "依", "茉" }, "依茉", "えま", 550, "令和7年 人気の女の子の名前「えま」", "依茉（えま）：令和7年 女の子で17位")
combo(29, { "芽", "生" }, "芽生", "めい", 550, "令和7年 人気の女の子の名前「めい」", "芽生（めい）：令和7年 女の子で17位")
combo(29, { "桜", "都" }, "桜都", "おと", 550, "令和7年 人気の女の子の名前「おと」", "桜都（おと）：令和7年 女の子で17位")
combo(29, { "澪" }, "澪", "みお", 550, "令和7年 人気の女の子の名前「みお」。卵から生まれたら図鑑にのる", "澪（みお）：令和7年 女の子で17位")

-- アルファベットエリアの英単語（中学1〜3年・英検4〜1級の7段階。末尾追加で既存IDは不変）
-- 中学1年
combo(30, { "C", "A", "T" }, "CAT", "キャット", 300, "「キャット」と読む、ねこ", "CAT（キャット）：ねこ")
combo(30, { "D", "O", "G" }, "DOG", "ドッグ", 300, "「ドッグ」と読む、いぬ", "DOG（ドッグ）：いぬ")
combo(30, { "S", "U", "N" }, "SUN", "サン", 300, "「サン」と読む、たいよう", "SUN（サン）：たいよう")
combo(30, { "E", "G", "G" }, "EGG", "エッグ", 300, "「エッグ」と読む、たまご", "EGG（エッグ）：たまご")
combo(30, { "B", "O", "O", "K" }, "BOOK", "ブック", 350, "「ブック」と読む、ほん", "BOOK（ブック）：ほん")
combo(30, { "T", "R", "E", "E" }, "TREE", "ツリー", 350, "「ツリー」と読む、き", "TREE（ツリー）：き")
combo(30, { "R", "A", "I", "N" }, "RAIN", "レイン", 350, "「レイン」と読む、あめ", "RAIN（レイン）：あめ")
combo(30, { "S", "N", "O", "W" }, "SNOW", "スノー", 350, "「スノー」と読む、ゆき", "SNOW（スノー）：ゆき")
combo(30, { "S", "E", "A" }, "SEA", "シー", 300, "「シー」と読む、うみ", "SEA（シー）：うみ")
combo(30, { "S", "K", "Y" }, "SKY", "スカイ", 300, "「スカイ」と読む、そら", "SKY（スカイ）：そら")
combo(30, { "R", "E", "D" }, "RED", "レッド", 300, "「レッド」と読む、あか", "RED（レッド）：あか")
combo(30, { "C", "A", "K", "E" }, "CAKE", "ケーキ", 350, "「ケーキ」と読む、ケーキ", "CAKE（ケーキ）：ケーキ")
-- 中学2年
combo(31, { "A", "P", "P", "L", "E" }, "APPLE", "アップル", 550, "「アップル」と読む、りんご", "APPLE（アップル）：りんご")
combo(31, { "B", "I", "R", "D" }, "BIRD", "バード", 500, "「バード」と読む、とり", "BIRD（バード）：とり")
combo(31, { "F", "I", "S", "H" }, "FISH", "フィッシュ", 500, "「フィッシュ」と読む、さかな", "FISH（フィッシュ）：さかな")
combo(31, { "S", "T", "A", "R" }, "STAR", "スター", 500, "「スター」と読む、ほし", "STAR（スター）：ほし")
combo(31, { "M", "O", "O", "N" }, "MOON", "ムーン", 500, "「ムーン」と読む、つき", "MOON（ムーン）：つき")
combo(31, { "B", "L", "U", "E" }, "BLUE", "ブルー", 500, "「ブルー」と読む、あお", "BLUE（ブルー）：あお")
combo(31, { "M", "I", "L", "K" }, "MILK", "ミルク", 500, "「ミルク」と読む、ぎゅうにゅう", "MILK（ミルク）：ぎゅうにゅう")
combo(31, { "K", "I", "N", "G" }, "KING", "キング", 500, "「キング」と読む、おうさま", "KING（キング）：おうさま")
combo(31, { "Q", "U", "E", "E", "N" }, "QUEEN", "クイーン", 550, "「クイーン」と読む、じょおう", "QUEEN（クイーン）：じょおう")
combo(31, { "P", "A", "N", "D", "A" }, "PANDA", "パンダ", 550, "「パンダ」と読む、パンダ", "PANDA（パンダ）：パンダ")
combo(31, { "M", "U", "S", "I", "C" }, "MUSIC", "ミュージック", 550, "「ミュージック」と読む、おんがく", "MUSIC（ミュージック）：おんがく")
combo(31, { "S", "C", "H", "O", "O", "L" }, "SCHOOL", "スクール", 600, "「スクール」と読む、がっこう", "SCHOOL（スクール）：がっこう")
-- 中学3年
combo(32, { "F", "R", "I", "E", "N", "D" }, "FRIEND", "フレンド", 750, "「フレンド」と読む、ともだち", "FRIEND（フレンド）：ともだち")
combo(32, { "H", "A", "P", "P", "Y" }, "HAPPY", "ハッピー", 700, "「ハッピー」と読む、うれしい", "HAPPY（ハッピー）：うれしい")
combo(32, { "F", "L", "O", "W", "E", "R" }, "FLOWER", "フラワー", 750, "「フラワー」と読む、はな", "FLOWER（フラワー）：はな")
combo(32, { "R", "I", "V", "E", "R" }, "RIVER", "リバー", 700, "「リバー」と読む、かわ", "RIVER（リバー）：かわ")
combo(32, { "O", "C", "E", "A", "N" }, "OCEAN", "オーシャン", 700, "「オーシャン」と読む、うみ", "OCEAN（オーシャン）：うみ")
combo(32, { "F", "O", "R", "E", "S", "T" }, "FOREST", "フォレスト", 750, "「フォレスト」と読む、もり", "FOREST（フォレスト）：もり")
combo(32, { "G", "A", "R", "D", "E", "N" }, "GARDEN", "ガーデン", 750, "「ガーデン」と読む、にわ", "GARDEN（ガーデン）：にわ")
combo(32, { "W", "I", "N", "D", "O", "W" }, "WINDOW", "ウインドウ", 750, "「ウインドウ」と読む、まど", "WINDOW（ウインドウ）：まど")
combo(32, { "S", "C", "I", "E", "N", "C", "E" }, "SCIENCE", "サイエンス", 800, "「サイエンス」と読む、かがく", "SCIENCE（サイエンス）：かがく")
combo(32, { "H", "I", "S", "T", "O", "R", "Y" }, "HISTORY", "ヒストリー", 800, "「ヒストリー」と読む、れきし", "HISTORY（ヒストリー）：れきし")
combo(32, { "E", "N", "G", "L", "I", "S", "H" }, "ENGLISH", "イングリッシュ", 800, "「イングリッシュ」と読む、えいご", "ENGLISH（イングリッシュ）：えいご")
combo(32, { "F", "U", "T", "U", "R", "E" }, "FUTURE", "フューチャー", 750, "「フューチャー」と読む、みらい", "FUTURE（フューチャー）：みらい")
-- 英検4級
combo(33, { "T", "R", "A", "V", "E", "L" }, "TRAVEL", "トラベル", 900, "「トラベル」と読む、りょこう", "TRAVEL（トラベル）：りょこう")
combo(33, { "W", "E", "A", "T", "H", "E", "R" }, "WEATHER", "ウェザー", 950, "「ウェザー」と読む、てんき", "WEATHER（ウェザー）：てんき")
combo(33, { "H", "O", "L", "I", "D", "A", "Y" }, "HOLIDAY", "ホリデー", 950, "「ホリデー」と読む、きゅうじつ", "HOLIDAY（ホリデー）：きゅうじつ")
combo(33, { "L", "I", "B", "R", "A", "R", "Y" }, "LIBRARY", "ライブラリー", 950, "「ライブラリー」と読む、としょかん", "LIBRARY（ライブラリー）：としょかん")
combo(33, { "S", "T", "A", "T", "I", "O", "N" }, "STATION", "ステーション", 950, "「ステーション」と読む、えき", "STATION（ステーション）：えき")
combo(33, { "H", "O", "S", "P", "I", "T", "A", "L" }, "HOSPITAL", "ホスピタル", 1000, "「ホスピタル」と読む、びょういん", "HOSPITAL（ホスピタル）：びょういん")
combo(33, { "B", "R", "E", "A", "K", "F", "A", "S", "T" }, "BREAKFAST", "ブレックファスト", 1050, "「ブレックファスト」と読む、あさごはん", "BREAKFAST（ブレックファスト）：あさごはん")
combo(33, { "H", "O", "M", "E", "W", "O", "R", "K" }, "HOMEWORK", "ホームワーク", 1000, "「ホームワーク」と読む、しゅくだい", "HOMEWORK（ホームワーク）：しゅくだい")
combo(33, { "Q", "U", "E", "S", "T", "I", "O", "N" }, "QUESTION", "クエスチョン", 1000, "「クエスチョン」と読む、しつもん", "QUESTION（クエスチョン）：しつもん")
combo(33, { "A", "N", "S", "W", "E", "R" }, "ANSWER", "アンサー", 900, "「アンサー」と読む、こたえ", "ANSWER（アンサー）：こたえ")
combo(33, { "C", "O", "U", "N", "T", "R", "Y" }, "COUNTRY", "カントリー", 950, "「カントリー」と読む、くに", "COUNTRY（カントリー）：くに")
combo(33, { "L", "I", "O", "N" }, "LION", "ライオン", 800, "「ライオン」と読む、ライオン", "LION（ライオン）：ライオン")
-- 英検3級
combo(34, { "E", "X", "P", "E", "R", "I", "E", "N", "C", "E" }, "EXPERIENCE", "エクスペリエンス", 1250, "「エクスペリエンス」と読む、けいけん", "EXPERIENCE（エクスペリエンス）：けいけん")
combo(34, { "K", "N", "O", "W", "L", "E", "D", "G", "E" }, "KNOWLEDGE", "ナレッジ", 1200, "「ナレッジ」と読む、ちしき", "KNOWLEDGE（ナレッジ）：ちしき")
combo(34, { "E", "D", "U", "C", "A", "T", "I", "O", "N" }, "EDUCATION", "エデュケーション", 1200, "「エデュケーション」と読む、きょういく", "EDUCATION（エデュケーション）：きょういく")
combo(34, { "I", "M", "P", "O", "R", "T", "A", "N", "T" }, "IMPORTANT", "インポータント", 1200, "「インポータント」と読む、たいせつ", "IMPORTANT（インポータント）：たいせつ")
combo(34, { "D", "I", "F", "F", "E", "R", "E", "N", "T" }, "DIFFERENT", "ディファレント", 1200, "「ディファレント」と読む、ちがう", "DIFFERENT（ディファレント）：ちがう")
combo(34, { "P", "O", "S", "S", "I", "B", "L", "E" }, "POSSIBLE", "ポッシブル", 1150, "「ポッシブル」と読む、できる", "POSSIBLE（ポッシブル）：できる")
combo(34, { "L", "A", "N", "G", "U", "A", "G", "E" }, "LANGUAGE", "ランゲージ", 1150, "「ランゲージ」と読む、ことば", "LANGUAGE（ランゲージ）：ことば")
combo(34, { "C", "U", "L", "T", "U", "R", "E" }, "CULTURE", "カルチャー", 1100, "「カルチャー」と読む、ぶんか", "CULTURE（カルチャー）：ぶんか")
combo(34, { "S", "O", "C", "I", "E", "T", "Y" }, "SOCIETY", "ソサエティ", 1100, "「ソサエティ」と読む、しゃかい", "SOCIETY（ソサエティ）：しゃかい")
combo(34, { "E", "C", "O", "N", "O", "M", "Y" }, "ECONOMY", "エコノミー", 1100, "「エコノミー」と読む、けいざい", "ECONOMY（エコノミー）：けいざい")
combo(34, { "P", "O", "L", "I", "T", "I", "C", "S" }, "POLITICS", "ポリティクス", 1150, "「ポリティクス」と読む、せいじ", "POLITICS（ポリティクス）：せいじ")
combo(34, { "T", "E", "C", "H", "N", "O", "L", "O", "G", "Y" }, "TECHNOLOGY", "テクノロジー", 1250, "「テクノロジー」と読む、ぎじゅつ", "TECHNOLOGY（テクノロジー）：ぎじゅつ")
-- 英検2級
combo(35, { "E", "N", "V", "I", "R", "O", "N", "M", "E", "N", "T" }, "ENVIRONMENT", "エンバイロメント", 1450, "「エンバイロメント」と読む、かんきょう", "ENVIRONMENT（エンバイロメント）：かんきょう")
combo(35, { "D", "E", "V", "E", "L", "O", "P", "M", "E", "N", "T" }, "DEVELOPMENT", "デベロップメント", 1450, "「デベロップメント」と読む、はってん", "DEVELOPMENT（デベロップメント）：はってん")
combo(35, { "G", "O", "V", "E", "R", "N", "M", "E", "N", "T" }, "GOVERNMENT", "ガバメント", 1400, "「ガバメント」と読む、せいふ", "GOVERNMENT（ガバメント）：せいふ")
combo(35, { "I", "N", "F", "O", "R", "M", "A", "T", "I", "O", "N" }, "INFORMATION", "インフォメーション", 1450, "「インフォメーション」と読む、じょうほう", "INFORMATION（インフォメーション）：じょうほう")
combo(35, { "O", "P", "P", "O", "R", "T", "U", "N", "I", "T", "Y" }, "OPPORTUNITY", "オポチュニティ", 1450, "「オポチュニティ」と読む、きかい", "OPPORTUNITY（オポチュニティ）：きかい")
combo(35, { "R", "E", "S", "P", "O", "N", "S", "I", "B", "I", "L", "I", "T", "Y" }, "RESPONSIBILITY", "リスポンシビリティ", 1600, "「リスポンシビリティ」と読む、せきにん", "RESPONSIBILITY（リスポンシビリティ）：せきにん")
combo(35, { "C", "O", "M", "M", "U", "N", "I", "C", "A", "T", "I", "O", "N" }, "COMMUNICATION", "コミュニケーション", 1550, "「コミュニケーション」と読む、つたえあうこと", "COMMUNICATION（コミュニケーション）：つたえあうこと")
combo(35, { "I", "N", "T", "E", "R", "N", "A", "T", "I", "O", "N", "A", "L" }, "INTERNATIONAL", "インターナショナル", 1550, "「インターナショナル」と読む、こくさい", "INTERNATIONAL（インターナショナル）：こくさい")
combo(35, { "A", "C", "H", "I", "E", "V", "E", "M", "E", "N", "T" }, "ACHIEVEMENT", "アチーブメント", 1450, "「アチーブメント」と読む、せいか", "ACHIEVEMENT（アチーブメント）：せいか")
combo(35, { "P", "E", "R", "S", "P", "E", "C", "T", "I", "V", "E" }, "PERSPECTIVE", "パースペクティブ", 1450, "「パースペクティブ」と読む、みかた", "PERSPECTIVE（パースペクティブ）：みかた")
combo(35, { "S", "I", "G", "N", "I", "F", "I", "C", "A", "N", "T" }, "SIGNIFICANT", "シグニフィカント", 1450, "「シグニフィカント」と読む、じゅうよう", "SIGNIFICANT（シグニフィカント）：じゅうよう")
combo(35, { "C", "O", "N", "S", "E", "Q", "U", "E", "N", "C", "E" }, "CONSEQUENCE", "コンシクエンス", 1450, "「コンシクエンス」と読む、けっか", "CONSEQUENCE（コンシクエンス）：けっか")
-- 英検1級
combo(36, { "S", "E", "R", "E", "N", "D", "I", "P", "I", "T", "Y" }, "SERENDIPITY", "セレンディピティ", 1600, "「セレンディピティ」と読む、ぐうぜんの発見", "SERENDIPITY（セレンディピティ）：ぐうぜんの発見")
combo(36, { "E", "P", "H", "E", "M", "E", "R", "A", "L" }, "EPHEMERAL", "エフェメラル", 1500, "「エフェメラル」と読む、はかない", "EPHEMERAL（エフェメラル）：はかない")
combo(36, { "U", "B", "I", "Q", "U", "I", "T", "O", "U", "S" }, "UBIQUITOUS", "ユビキタス", 1550, "「ユビキタス」と読む、どこにでもある", "UBIQUITOUS（ユビキタス）：どこにでもある")
combo(36, { "Q", "U", "I", "N", "T", "E", "S", "S", "E", "N", "T", "I", "A", "L" }, "QUINTESSENTIAL", "クインテッセンシャル", 1750, "「クインテッセンシャル」と読む、本質そのもの", "QUINTESSENTIAL（クインテッセンシャル）：本質そのもの")
combo(36, { "J", "U", "X", "T", "A", "P", "O", "S", "I", "T", "I", "O", "N" }, "JUXTAPOSITION", "ジャクスタポジション", 1700, "「ジャクスタポジション」と読む、並置", "JUXTAPOSITION（ジャクスタポジション）：並置")
combo(36, { "E", "X", "A", "C", "E", "R", "B", "A", "T", "E" }, "EXACERBATE", "イグザサーベイト", 1550, "「イグザサーベイト」と読む、悪化させる", "EXACERBATE（イグザサーベイト）：悪化させる")
combo(36, { "P", "E", "R", "S", "P", "I", "C", "A", "C", "I", "O", "U", "S" }, "PERSPICACIOUS", "パースピケイシャス", 1700, "「パースピケイシャス」と読む、洞察力がある", "PERSPICACIOUS（パースピケイシャス）：洞察力がある")
combo(36, { "O", "B", "F", "U", "S", "C", "A", "T", "E" }, "OBFUSCATE", "オブファスケイト", 1500, "「オブファスケイト」と読む、分かりにくくする", "OBFUSCATE（オブファスケイト）：分かりにくくする")
combo(36, { "I", "N", "D", "E", "F", "A", "T", "I", "G", "A", "B", "L", "E" }, "INDEFATIGABLE", "インディファティガブル", 1700, "「インディファティガブル」と読む、疲れを知らない", "INDEFATIGABLE（インディファティガブル）：疲れを知らない")
combo(36, { "M", "N", "E", "M", "O", "N", "I", "C" }, "MNEMONIC", "ニーモニック", 1450, "「ニーモニック」と読む、記憶術", "MNEMONIC（ニーモニック）：記憶術")
combo(36, { "P", "S", "E", "U", "D", "O", "N", "Y", "M" }, "PSEUDONYM", "スードニム", 1500, "「スードニム」と読む、ペンネーム", "PSEUDONYM（スードニム）：ペンネーム")
combo(36, { "Q", "U", "E", "R", "U", "L", "O", "U", "S" }, "QUERULOUS", "クェリュラス", 1500, "「クェリュラス」と読む、文句っぽい", "QUERULOUS（クェリュラス）：文句っぽい")


-- 基本単語（英熟語の材料になる単語。末尾追加で既存IDは不変）
combo(37, { "H", "A", "V", "E" }, "HAVE", "ハブ", 350, "「ハブ」と読む、もっている", "HAVE（ハブ）：もっている")
combo(37, { "T", "O" }, "TO", "トゥー", 300, "「トゥー」と読む、〜へ・〜に", "TO（トゥー）：〜へ・〜に")
combo(37, { "A", "S" }, "AS", "アズ", 300, "「アズ」と読む、〜として・〜のように", "AS（アズ）：〜として・〜のように")
combo(37, { "S", "O", "O", "N" }, "SOON", "スーン", 350, "「スーン」と読む、すぐに", "SOON（スーン）：すぐに")
combo(37, { "T", "A", "K", "E" }, "TAKE", "テイク", 350, "「テイク」と読む、とる", "TAKE（テイク）：とる")
combo(37, { "O", "N" }, "ON", "オン", 300, "「オン」と読む、〜の上に", "ON（オン）：〜の上に")
combo(37, { "L", "O", "O", "K" }, "LOOK", "ルック", 350, "「ルック」と読む、見る", "LOOK（ルック）：見る")
combo(37, { "F", "O", "R" }, "FOR", "フォー", 325, "「フォー」と読む、〜のために", "FOR（フォー）：〜のために")
combo(37, { "G", "E", "T" }, "GET", "ゲット", 325, "「ゲット」と読む、手に入れる", "GET（ゲット）：手に入れる")
combo(37, { "U", "P" }, "UP", "アップ", 300, "「アップ」と読む、上へ", "UP（アップ）：上へ")
combo(37, { "I", "N" }, "IN", "イン", 300, "「イン」と読む、〜の中に", "IN（イン）：〜の中に")
combo(37, { "F", "R", "O", "N", "T" }, "FRONT", "フロント", 375, "「フロント」と読む、前", "FRONT（フロント）：前")
combo(37, { "O", "F" }, "OF", "オブ", 300, "「オブ」と読む、〜の", "OF（オブ）：〜の")
combo(37, { "A", "T" }, "AT", "アット", 300, "「アット」と読む、〜で・〜に", "AT（アット）：〜で・〜に")
combo(37, { "L", "A", "S", "T" }, "LAST", "ラスト", 350, "「ラスト」と読む、最後の", "LAST（ラスト）：最後の")
combo(37, { "C", "O", "U", "R", "S", "E" }, "COURSE", "コース", 400, "「コース」と読む、みち・コース", "COURSE（コース）：みち・コース")
combo(37, { "L", "O", "T" }, "LOT", "ロット", 325, "「ロット」と読む、たくさん", "LOT（ロット）：たくさん")
combo(37, { "C", "A", "R", "E" }, "CARE", "ケア", 350, "「ケア」と読む、せわ", "CARE（ケア）：せわ")
combo(37, { "E", "X", "A", "M", "P", "L", "E" }, "EXAMPLE", "イグザンプル", 425, "「イグザンプル」と読む、例", "EXAMPLE（イグザンプル）：例")
combo(37, { "B", "Y" }, "BY", "バイ", 300, "「バイ」と読む、〜のそばに・〜までに", "BY（バイ）：〜のそばに・〜までに")
combo(37, { "W", "A", "Y" }, "WAY", "ウェイ", 325, "「ウェイ」と読む、みち・方法", "WAY（ウェイ）：みち・方法")
combo(37, { "T", "H", "E" }, "THE", "ザ", 325, "「ザ」と読む、その", "THE（ザ）：その")
combo(37, { "F", "I", "R", "S", "T" }, "FIRST", "ファースト", 375, "「ファースト」と読む、最初の", "FIRST（ファースト）：最初の")
combo(37, { "I", "N", "S", "T", "E", "A", "D" }, "INSTEAD", "インステッド", 425, "「インステッド」と読む、代わりに", "INSTEAD（インステッド）：代わりに")
combo(37, { "B", "E", "C", "A", "U", "S", "E" }, "BECAUSE", "ビコーズ", 425, "「ビコーズ」と読む、なぜなら", "BECAUSE（ビコーズ）：なぜなら")
combo(37, { "A", "D", "D", "I", "T", "I", "O", "N" }, "ADDITION", "アディション", 450, "「アディション」と読む、追加", "ADDITION（アディション）：追加")
combo(37, { "L", "E", "A", "S", "T" }, "LEAST", "リースト", 375, "「リースト」と読む、最も少ない", "LEAST（リースト）：最も少ない")
combo(37, { "R", "I", "G", "H", "T" }, "RIGHT", "ライト", 375, "「ライト」と読む、右・正しい", "RIGHT（ライト）：右・正しい")
combo(37, { "N", "O", "W" }, "NOW", "ナウ", 325, "「ナウ」と読む、今", "NOW（ナウ）：今")
combo(37, { "G", "O", "O", "D" }, "GOOD", "グッド", 350, "「グッド」と読む、よい", "GOOD（グッド）：よい")
combo(37, { "P", "R", "O", "U", "D" }, "PROUD", "プラウド", 375, "「プラウド」と読む、誇らしい", "PROUD（プラウド）：誇らしい")
combo(37, { "F", "U", "L", "L" }, "FULL", "フル", 350, "「フル」と読む、いっぱい", "FULL（フル）：いっぱい")
combo(37, { "G", "I", "V", "E" }, "GIVE", "ギブ", 350, "「ギブ」と読む、与える", "GIVE（ギブ）：与える")
combo(37, { "T", "U", "R", "N" }, "TURN", "ターン", 350, "「ターン」と読む、回る", "TURN（ターン）：回る")
combo(37, { "O", "F", "F" }, "OFF", "オフ", 325, "「オフ」と読む、離れて・消して", "OFF（オフ）：離れて・消して")
combo(37, { "P", "U", "T" }, "PUT", "プット", 325, "「プット」と読む、置く", "PUT（プット）：置く")
combo(37, { "C", "O", "M", "E" }, "COME", "カム", 350, "「カム」と読む、来る", "COME（カム）：来る")
combo(37, { "H", "U", "R", "R", "Y" }, "HURRY", "ハリー", 375, "「ハリー」と読む、急ぐ", "HURRY（ハリー）：急ぐ")
combo(37, { "W", "A", "K", "E" }, "WAKE", "ウェイク", 350, "「ウェイク」と読む、目覚める", "WAKE（ウェイク）：目覚める")
combo(37, { "F", "I", "N", "D" }, "FIND", "ファインド", 350, "「ファインド」と読む、見つける", "FIND（ファインド）：見つける")
combo(37, { "O", "U", "T" }, "OUT", "アウト", 325, "「アウト」と読む、外へ", "OUT（アウト）：外へ")
combo(37, { "P", "A", "R", "T" }, "PART", "パート", 350, "「パート」と読む、部分", "PART（パート）：部分")
-- 英熟語（単語同士を順番に組み合わせる。石板になる）
combo(38, { "HAVE", "TO" }, "HAVE TO", "ハブ トゥー", 1100, "「ハブ トゥー」と読む、〜しなければならない", "HAVE TO（ハブ トゥー）：〜しなければならない")
combo(38, { "AS", "SOON", "AS" }, "AS SOON AS", "アズ スーン アズ", 1250, "「アズ スーン アズ」と読む、〜するとすぐに", "AS SOON AS（アズ スーン アズ）：〜するとすぐに")
combo(38, { "TAKE", "ON" }, "TAKE ON", "テイク オン", 1100, "「テイク オン」と読む、引き受ける", "TAKE ON（テイク オン）：引き受ける")
combo(38, { "LOOK", "FOR" }, "LOOK FOR", "ルック フォー", 1100, "「ルック フォー」と読む、探す", "LOOK FOR（ルック フォー）：探す")
combo(38, { "GET", "UP" }, "GET UP", "ゲット アップ", 1100, "「ゲット アップ」と読む、起きる", "GET UP（ゲット アップ）：起きる")
combo(38, { "IN", "FRONT", "OF" }, "IN FRONT OF", "イン フロント オブ", 1250, "「イン フロント オブ」と読む、〜の前に", "IN FRONT OF（イン フロント オブ）：〜の前に")
combo(38, { "AT", "LAST" }, "AT LAST", "アット ラスト", 1100, "「アット ラスト」と読む、ついに", "AT LAST（アット ラスト）：ついに")
combo(38, { "OF", "COURSE" }, "OF COURSE", "オブ コース", 1100, "「オブ コース」と読む、もちろん", "OF COURSE（オブ コース）：もちろん")
combo(38, { "A", "LOT", "OF" }, "A LOT OF", "ア ロット オブ", 1250, "「ア ロット オブ」と読む、たくさんの", "A LOT OF（ア ロット オブ）：たくさんの")
combo(38, { "TAKE", "CARE", "OF" }, "TAKE CARE OF", "テイク ケア オブ", 1250, "「テイク ケア オブ」と読む、〜の世話をする", "TAKE CARE OF（テイク ケア オブ）：〜の世話をする")
combo(38, { "FOR", "EXAMPLE" }, "FOR EXAMPLE", "フォー イグザンプル", 1100, "「フォー イグザンプル」と読む、例えば", "FOR EXAMPLE（フォー イグザンプル）：例えば")
combo(38, { "BY", "THE", "WAY" }, "BY THE WAY", "バイ ザ ウェイ", 1250, "「バイ ザ ウェイ」と読む、ところで", "BY THE WAY（バイ ザ ウェイ）：ところで")
combo(38, { "AT", "FIRST" }, "AT FIRST", "アット ファースト", 1100, "「アット ファースト」と読む、最初は", "AT FIRST（アット ファースト）：最初は")
combo(38, { "INSTEAD", "OF" }, "INSTEAD OF", "インステッド オブ", 1100, "「インステッド オブ」と読む、〜の代わりに", "INSTEAD OF（インステッド オブ）：〜の代わりに")
combo(38, { "BECAUSE", "OF" }, "BECAUSE OF", "ビコーズ オブ", 1100, "「ビコーズ オブ」と読む、〜のために", "BECAUSE OF（ビコーズ オブ）：〜のために")
combo(38, { "IN", "ADDITION" }, "IN ADDITION", "イン アディション", 1100, "「イン アディション」と読む、加えて", "IN ADDITION（イン アディション）：加えて")
combo(38, { "AT", "LEAST" }, "AT LEAST", "アット リースト", 1100, "「アット リースト」と読む、少なくとも", "AT LEAST（アット リースト）：少なくとも")
combo(38, { "RIGHT", "NOW" }, "RIGHT NOW", "ライト ナウ", 1100, "「ライト ナウ」と読む、今すぐ", "RIGHT NOW（ライト ナウ）：今すぐ")
combo(38, { "GOOD", "AT" }, "GOOD AT", "グッド アット", 1100, "「グッド アット」と読む、〜が得意", "GOOD AT（グッド アット）：〜が得意")
combo(38, { "PROUD", "OF" }, "PROUD OF", "プラウド オブ", 1100, "「プラウド オブ」と読む、〜を誇りに思う", "PROUD OF（プラウド オブ）：〜を誇りに思う")
combo(38, { "FULL", "OF" }, "FULL OF", "フル オブ", 1100, "「フル オブ」と読む、〜でいっぱい", "FULL OF（フル オブ）：〜でいっぱい")
combo(38, { "GIVE", "UP" }, "GIVE UP", "ギブ アップ", 1100, "「ギブ アップ」と読む、あきらめる", "GIVE UP（ギブ アップ）：あきらめる")
combo(38, { "TURN", "ON" }, "TURN ON", "ターン オン", 1100, "「ターン オン」と読む、つける", "TURN ON（ターン オン）：つける")
combo(38, { "TURN", "OFF" }, "TURN OFF", "ターン オフ", 1100, "「ターン オフ」と読む、消す", "TURN OFF（ターン オフ）：消す")
combo(38, { "PUT", "ON" }, "PUT ON", "プット オン", 1100, "「プット オン」と読む、着る", "PUT ON（プット オン）：着る")
combo(38, { "TAKE", "OFF" }, "TAKE OFF", "テイク オフ", 1100, "「テイク オフ」と読む、脱ぐ・離陸する", "TAKE OFF（テイク オフ）：脱ぐ・離陸する")
combo(38, { "HURRY", "UP" }, "HURRY UP", "ハリー アップ", 1100, "「ハリー アップ」と読む、急ぐ", "HURRY UP（ハリー アップ）：急ぐ")
combo(38, { "WAKE", "UP" }, "WAKE UP", "ウェイク アップ", 1100, "「ウェイク アップ」と読む、目覚める", "WAKE UP（ウェイク アップ）：目覚める")
combo(38, { "FIND", "OUT" }, "FIND OUT", "ファインド アウト", 1100, "「ファインド アウト」と読む、見つけ出す", "FIND OUT（ファインド アウト）：見つけ出す")
combo(38, { "TAKE", "PART", "IN" }, "TAKE PART IN", "テイク パート イン", 1250, "「テイク パート イン」と読む、〜に参加する", "TAKE PART IN（テイク パート イン）：〜に参加する")
-- 元素記号（1文字の元素は入手した時点で図鑑登録）
combo(39, { "H" }, "H", "すいそ", 300, "Hは水素の元素記号", "H（水素）：すいそ")
combo(39, { "H", "E" }, "HE", "へりうむ", 350, "HEはヘリウムの元素記号", "HE（ヘリウム）：へりうむ")
combo(39, { "L", "I" }, "LI", "りちうむ", 400, "LIはリチウムの元素記号", "LI（リチウム）：りちうむ")
combo(39, { "B", "E" }, "BE", "べりりうむ", 450, "BEはベリリウムの元素記号", "BE（ベリリウム）：べりりうむ")
combo(39, { "B" }, "B", "ほうそ", 300, "Bはホウ素の元素記号", "B（ホウ素）：ほうそ")
combo(39, { "C" }, "C", "たんそ", 300, "Cは炭素の元素記号", "C（炭素）：たんそ")
combo(39, { "N" }, "N", "ちっそ", 300, "Nは窒素の元素記号", "N（窒素）：ちっそ")
combo(39, { "O" }, "O", "さんそ", 300, "Oは酸素の元素記号", "O（酸素）：さんそ")
combo(39, { "F" }, "F", "ふっそ", 350, "Fはフッ素の元素記号", "F（フッ素）：ふっそ")
combo(39, { "N", "E" }, "NE", "ねおん", 400, "NEはネオンの元素記号", "NE（ネオン）：ねおん")
combo(39, { "N", "A" }, "NA", "なとりうむ", 450, "NAはナトリウムの元素記号", "NA（ナトリウム）：なとりうむ")
combo(39, { "M", "G" }, "MG", "まぐねしうむ", 450, "MGはマグネシウムの元素記号", "MG（マグネシウム）：まぐねしうむ")
combo(39, { "A", "L" }, "AL", "あるみにうむ", 500, "ALはアルミニウムの元素記号", "AL（アルミニウム）：あるみにうむ")
combo(39, { "S", "I" }, "SI", "けいそ", 500, "SIはケイ素の元素記号", "SI（ケイ素）：けいそ")
combo(39, { "P" }, "P", "りん", 350, "Pはリンの元素記号", "P（リン）：りん")
combo(39, { "S" }, "S", "いおう", 350, "Sは硫黄の元素記号", "S（硫黄）：いおう")
combo(39, { "C", "L" }, "CL", "えんそ", 450, "CLは塩素の元素記号", "CL（塩素）：えんそ")
combo(39, { "K" }, "K", "かりうむ", 400, "Kはカリウムの元素記号", "K（カリウム）：かりうむ")
combo(39, { "C", "A" }, "CA", "かるしうむ", 500, "CAはカルシウムの元素記号", "CA（カルシウム）：かるしうむ")
combo(39, { "C", "R" }, "CR", "くろむ", 550, "CRはクロムの元素記号", "CR（クロム）：くろむ")
combo(39, { "M", "N" }, "MN", "まんがん", 550, "MNはマンガンの元素記号", "MN（マンガン）：まんがん")
combo(39, { "F", "E" }, "FE", "てつ", 600, "FEは鉄の元素記号", "FE（鉄）：てつ")
combo(39, { "C", "O" }, "CO", "こばると", 600, "COはコバルトの元素記号", "CO（コバルト）：こばると")
combo(39, { "N", "I" }, "NI", "にっける", 600, "NIはニッケルの元素記号", "NI（ニッケル）：にっける")
combo(39, { "C", "U" }, "CU", "どう", 600, "CUは銅の元素記号", "CU（銅）：どう")
combo(39, { "Z", "N" }, "ZN", "あえん", 600, "ZNは亜鉛の元素記号", "ZN（亜鉛）：あえん")
combo(39, { "B", "R" }, "BR", "しゅうそ", 550, "BRは臭素の元素記号", "BR（臭素）：しゅうそ")
combo(39, { "A", "G" }, "AG", "ぎん", 800, "AGは銀の元素記号", "AG（銀）：ぎん")
combo(39, { "S", "N" }, "SN", "すず", 600, "SNはスズの元素記号", "SN（スズ）：すず")
combo(39, { "I" }, "I", "ようそ", 450, "Iはヨウ素の元素記号", "I（ヨウ素）：ようそ")
combo(39, { "B", "A" }, "BA", "ばりうむ", 650, "BAはバリウムの元素記号", "BA（バリウム）：ばりうむ")
combo(39, { "P", "T" }, "PT", "はっきん", 1000, "PTは白金の元素記号", "PT（白金）：はっきん")
combo(39, { "A", "U" }, "AU", "きん", 1000, "AUは金の元素記号", "AU（金）：きん")
combo(39, { "H", "G" }, "HG", "すいぎん", 800, "HGは水銀の元素記号", "HG（水銀）：すいぎん")
combo(39, { "P", "B" }, "PB", "なまり", 700, "PBは鉛の元素記号", "PB（鉛）：なまり")
combo(39, { "U" }, "U", "うらん", 1000, "Uはウランの元素記号", "U（ウラン）：うらん")
combo(39, { "A", "R" }, "AR", "あるごん", 450, "ARはアルゴンの元素記号", "AR（アルゴン）：あるごん")
combo(39, { "T", "I" }, "TI", "ちたん", 650, "TIはチタンの元素記号", "TI（チタン）：ちたん")
combo(39, { "A", "S" }, "AS", "ひそ", 550, "ASはヒ素の元素記号", "AS（ヒ素）：ひそ")
combo(39, { "I", "N" }, "IN", "いんじうむ", 650, "INはインジウムの元素記号", "IN（インジウム）：いんじうむ")
combo(39, { "A", "T" }, "AT", "あすたちん", 900, "ATはアスタチンの元素記号", "AT（アスタチン）：あすたちん")
-- ===== 種類40: 日本語⇄英語の対（2026-12-28 達也）=====
-- 「日本語と英語は対になっていて、片方で言葉を作ったらもう一方も
-- 作れるのは？漢字で海を持ってたらSEAが作れる。逆に英語で文字を
-- 作れたら、一番小さい漢字が生まれる」
-- ・日本語を1個選んで台の「🔄 対変換」を押すと、その日本語を
--   使って対の英語ができる（消費する。ちいさい漢字は変換できない
--   ＝英語→ちいさい漢字→英語の無限増殖を防ぐ）。
-- ・英語をアルファベット文字から作ると（ためす・合体・並べる）、
--   対の日本語が「ちいさい」サイズ（普通の0.55倍、収入1/4）で
--   一緒に生まれる。対変換で作った英語からは生まれない。
-- 図鑑では「海＝SEA」の対として登録され、既存の英単語カテゴリの
-- 同じ結果も波及で同時発見になる。材料は日本語1個（＋英語の
-- つづりでも作れるよう2つ目のレシピにアルファベットを入れる）。
V12.PAIRS = {
	-- { 日本語, 読み, 日本語の収入, 英語, 英語の読み, 英語の収入 }
	{ "海", "うみ", 70, "SEA", "シー", 300 },
	{ "山", "やま", 25, "MOUNTAIN", "マウンテン", 550 },
	{ "川", "かわ", 25, "RIVER", "リバー", 700 },
	{ "空", "そら", 70, "SKY", "スカイ", 300 },
	{ "星", "ほし", 80, "STAR", "スター", 500 },
	{ "月", "つき", 75, "MOON", "ムーン", 500 },
	{ "太陽", "たいよう", 120, "SUN", "サン", 300 },
	{ "犬", "いぬ", 60, "DOG", "ドッグ", 300 },
	{ "猫", "ねこ", 65, "CAT", "キャット", 300 },
	{ "鳥", "とり", 70, "BIRD", "バード", 500 },
	{ "魚", "さかな", 90, "FISH", "フィッシュ", 500 },
	{ "花", "はな", 70, "FLOWER", "フラワー", 750 },
	{ "雨", "あめ", 55, "RAIN", "レイン", 350 },
	{ "雪", "ゆき", 65, "SNOW", "スノー", 350 },
	{ "本", "ほん", 35, "BOOK", "ブック", 350 },
	{ "学校", "がっこう", 240, "SCHOOL", "スクール", 600 },
	{ "友達", "ともだち", 340, "FRIEND", "フレンド", 750 },
	{ "森", "もり", 60, "FOREST", "フォレスト", 750 },
	{ "島", "しま", 110, "ISLAND", "アイランド", 550 },
	{ "音楽", "おんがく", 340, "MUSIC", "ミュージック", 550 },
	{ "病院", "びょういん", 360, "HOSPITAL", "ホスピタル", 1000 },
	{ "庭", "にわ", 90, "GARDEN", "ガーデン", 750 },
	{ "窓", "まど", 90, "WINDOW", "ウインドウ", 750 },
	{ "図書館", "としょかん", 380, "LIBRARY", "ライブラリー", 950 },
	{ "国", "くに", 180, "COUNTRY", "カントリー", 950 },
	{ "英語", "えいご", 300, "ENGLISH", "イングリッシュ", 800 },
	{ "休日", "きゅうじつ", 300, "HOLIDAY", "ホリデー", 950 },
	{ "赤", "あか", 70, "RED", "レッド", 300 },
	{ "天気", "てんき", 260, "WEATHER", "ウェザー", 950 },
	{ "青", "あお", 70, "BLUE", "ブルー", 500 },
	{ "王", "おう", 100, "KING", "キング", 500 },
	{ "女王", "じょおう", 240, "QUEEN", "クイーン", 550 },
}
V12.PAIR_BY_JP = {}
V12.PAIR_BY_EN = {}
for _, pairData in ipairs(V12.PAIRS) do
	local pair = {
		jp = pairData[1], jpReading = pairData[2],
		jpIncome = pairData[3], en = pairData[4],
		enReading = pairData[5], enIncome = pairData[6],
	}
	pair.entry = combo(40, { pair.jp }, pair.en, pair.enReading,
		pair.enIncome,
		"日本語と英語の対。「" .. pair.jp .. "」の英語は？",
		pair.jp .. "（" .. pair.jpReading .. "）⇄ "
			.. pair.en .. "（" .. pair.enReading .. "）")
	-- つづりからも作れる（MOUNTAIN・ISLANDはこのレシピだけが入口）
	local letters = {}
	for i = 1, #pair.en do
		table.insert(letters, string.sub(pair.en, i, i))
	end
	table.insert(pair.entry.recipes, letters)
	V12.PAIR_BY_JP[pair.jp] = pair
	V12.PAIR_BY_EN[pair.en] = pair
end

-- ===== 種類41/42: カタカナ 国名・首都（2026-12-28 SALメモ）=====
-- 表記だけを置く。カタカナで作ると漢字表記がちいさく出てくる。
combo(41, { "タ", "イ" }, "タイ", "タイ", 470, "🌍", "タイ：バンコク")
combo(41, { "ペ", "ル", "ー" }, "ペルー", "ペルー", 530, "🌍", "ペルー：リマ")
combo(41, { "ケ", "ニ", "ア" }, "ケニア", "ケニア", 530, "🌍", "ケニア：ナイロビ")
combo(41, { "フ", "ラ", "ン", "ス" }, "フランス", "フランス", 590, "🌍", "フランス：パリ")
combo(41, { "イ", "ギ", "リ", "ス" }, "イギリス", "イギリス", 590, "🌍", "イギリス：ロンドン")
combo(41, { "イ", "タ", "リ", "ア" }, "イタリア", "イタリア", 590, "🌍", "イタリア：ローマ")
combo(41, { "ド", "イ", "ツ" }, "ドイツ", "ドイツ", 530, "🌍", "ドイツ：ベルリン")
combo(41, { "エ", "ジ", "プ", "ト" }, "エジプト", "エジプト", 590, "🌍", "エジプト：カイロ")
combo(41, { "ア", "メ", "リ", "カ" }, "アメリカ", "アメリカ", 590, "🌍", "アメリカ：ワシントン")
combo(41, { "イ", "ン", "ド" }, "インド", "インド", 530, "🌍", "インド：ニューデリー")
combo(41, { "チ", "リ" }, "チリ", "チリ", 470, "🌍", "チリ：サンティアゴ")
combo(41, { "オ", "ー", "ス", "ト", "ラ", "リ", "ア" }, "オーストラリア", "オーストラリア", 770, "🌍", "オーストラリア：キャンベラ")
combo(41, { "ア", "ル", "ゼ", "ン", "チ", "ン" }, "アルゼンチン", "アルゼンチン", 710, "🌍", "アルゼンチン：ブエノスアイレス")
combo(41, { "マ", "レ", "ー", "シ", "ア" }, "マレーシア", "マレーシア", 650, "🌍", "マレーシア：クアラルンプール")
combo(41, { "ス", "リ", "ラ", "ン", "カ" }, "スリランカ", "スリランカ", 650, "🌍", "スリランカ：スリジャヤワルダナプラコッテ")
combo(41, { "ス", "ペ", "イ", "ン" }, "スペイン", "スペイン", 590, "🌍", "スペイン：マドリード")
combo(41, { "ロ", "シ", "ア" }, "ロシア", "ロシア", 530, "🌍", "ロシア：モスクワ")
combo(41, { "カ", "ナ", "ダ" }, "カナダ", "カナダ", 530, "🌍", "カナダ：オタワ")
combo(41, { "ブ", "ラ", "ジ", "ル" }, "ブラジル", "ブラジル", 590, "🌍", "ブラジル：ブラジリア")
combo(41, { "ト", "ル", "コ" }, "トルコ", "トルコ", 530, "🌍", "トルコ：アンカラ")
combo(41, { "ギ", "リ", "シ", "ャ" }, "ギリシャ", "ギリシャ", 590, "🌍", "ギリシャ：アテネ")
combo(41, { "オ", "ラ", "ン", "ダ" }, "オランダ", "オランダ", 590, "🌍", "オランダ：アムステルダム")
combo(41, { "ス", "イ", "ス" }, "スイス", "スイス", 530, "🌍", "スイス：ベルン")
combo(42, { "バ", "ン", "コ", "ク" }, "バンコク", "バンコク", 570, "🏙️", "バンコク：タイ")
combo(42, { "リ", "マ" }, "リマ", "リマ", 460, "🏙️", "リマ：ペルー")
combo(42, { "ナ", "イ", "ロ", "ビ" }, "ナイロビ", "ナイロビ", 570, "🏙️", "ナイロビ：ケニア")
combo(42, { "パ", "リ" }, "パリ", "パリ", 460, "🏙️", "パリ：フランス")
combo(42, { "ロ", "ン", "ド", "ン" }, "ロンドン", "ロンドン", 570, "🏙️", "ロンドン：イギリス")
combo(42, { "ロ", "ー", "マ" }, "ローマ", "ローマ", 515, "🏙️", "ローマ：イタリア")
combo(42, { "ベ", "ル", "リ", "ン" }, "ベルリン", "ベルリン", 570, "🏙️", "ベルリン：ドイツ")
combo(42, { "カ", "イ", "ロ" }, "カイロ", "カイロ", 515, "🏙️", "カイロ：エジプト")
combo(42, { "ワ", "シ", "ン", "ト", "ン" }, "ワシントン", "ワシントン", 625, "🏙️", "ワシントン：アメリカ")
combo(42, { "ニ", "ュ", "ー", "デ", "リ", "ー" }, "ニューデリー", "ニューデリー", 680, "🏙️", "ニューデリー：インド")
combo(42, { "サ", "ン", "テ", "ィ", "ア", "ゴ" }, "サンティアゴ", "サンティアゴ", 680, "🏙️", "サンティアゴ：チリ")
combo(42, { "キ", "ャ", "ン", "ベ", "ラ" }, "キャンベラ", "キャンベラ", 625, "🏙️", "キャンベラ：オーストラリア")
combo(42, { "ブ", "エ", "ノ", "ス", "ア", "イ", "レ", "ス" }, "ブエノスアイレス", "ブエノスアイレス", 790, "🏙️", "ブエノスアイレス：アルゼンチン")
combo(42, { "ク", "ア", "ラ", "ル", "ン", "プ", "ー", "ル" }, "クアラルンプール", "クアラルンプール", 790, "🏙️", "クアラルンプール：マレーシア")
combo(42, { "ス", "リ", "ジ", "ャ", "ヤ", "ワ", "ル", "ダ", "ナ", "プ", "ラ", "コ", "ッ", "テ" }, "スリジャヤワルダナプラコッテ", "スリジャヤワルダナプラコッテ", 1120, "🏙️", "スリジャヤワルダナプラコッテ：スリランカ")
combo(42, { "マ", "ド", "リ", "ー", "ド" }, "マドリード", "マドリード", 625, "🏙️", "マドリード：スペイン")
combo(42, { "モ", "ス", "ク", "ワ" }, "モスクワ", "モスクワ", 570, "🏙️", "モスクワ：ロシア")
combo(42, { "オ", "タ", "ワ" }, "オタワ", "オタワ", 515, "🏙️", "オタワ：カナダ")
combo(42, { "ブ", "ラ", "ジ", "リ", "ア" }, "ブラジリア", "ブラジリア", 625, "🏙️", "ブラジリア：ブラジル")
combo(42, { "ア", "ン", "カ", "ラ" }, "アンカラ", "アンカラ", 570, "🏙️", "アンカラ：トルコ")
combo(42, { "ア", "テ", "ネ" }, "アテネ", "アテネ", 515, "🏙️", "アテネ：ギリシャ")
combo(42, { "ア", "ム", "ス", "テ", "ル", "ダ", "ム" }, "アムステルダム", "アムステルダム", 735, "🏙️", "アムステルダム：オランダ")
combo(42, { "ベ", "ル", "ン" }, "ベルン", "ベルン", 515, "🏙️", "ベルン：スイス")
V12.KATA_KANJI = {
	["タイ"] = "泰",
	["フランス"] = "仏蘭西",
	["イギリス"] = "英吉利",
	["イタリア"] = "伊太利亜",
	["ドイツ"] = "独逸",
	["エジプト"] = "埃及",
	["アメリカ"] = "亜米利加",
	["インド"] = "印度",
	["オーストラリア"] = "濠太剌利亜",
	["アルゼンチン"] = "亜爾然丁",
	["スペイン"] = "西班牙",
	["ロシア"] = "露西亜",
	["カナダ"] = "加奈陀",
	["ブラジル"] = "伯剌西爾",
	["トルコ"] = "土耳古",
	["ギリシャ"] = "希臘",
	["オランダ"] = "和蘭",
	["スイス"] = "瑞西",
}

local COMBO_COLORS = {
	Color3.fromRGB(170, 240, 170), -- 種類1 緑
	Color3.fromRGB(255, 210, 230), -- 種類2 ピンク
	Color3.fromRGB(170, 210, 255), -- 種類3 青
	Color3.fromRGB(255, 220, 90),  -- 種類4 金
	Color3.fromRGB(255, 205, 60),  -- 種類5 四字熟語 金
	Color3.fromRGB(255, 190, 40),  -- 種類6 ことわざ 金
	Color3.fromRGB(128, 194, 65),  -- 種類7 駅名 山手線グリーン
	Color3.fromRGB(200, 170, 230), -- 種類8 和暦 紫
	Color3.fromRGB(210, 160, 80),  -- 種類9 徳川将軍 金茶
	Color3.fromRGB(120, 140, 255), -- 種類10 星座 青紫
	Color3.fromRGB(110, 200, 170), -- 種類11 都道府県 緑
	Color3.fromRGB(255, 180, 120), -- 種類12 干支 橙
	Color3.fromRGB(150, 180, 255), -- 種類13 惑星 青
	Color3.fromRGB(255, 150, 150), -- 種類14 寿司ネタ 赤
	Color3.fromRGB(160, 200, 120), -- 種類15 恐竜 黄緑
	Color3.fromRGB(255, 170, 220), -- 種類16 虹の色 ピンク
	Color3.fromRGB(170, 230, 230), -- 種類17 音階 水色
	Color3.fromRGB(190, 190, 200), -- 種類18 日本の山 灰
	Color3.fromRGB(120, 200, 230), -- 種類19 魚へん 水色
	Color3.fromRGB(150, 210, 150), -- 種類20 木へん 緑
	Color3.fromRGB(90, 190, 190),  -- 種類21 県庁所在地 青緑
	Color3.fromRGB(80, 150, 235),  -- 種類22 魚 青
	Color3.fromRGB(245, 165, 90),  -- 種類23 動物 橙
	Color3.fromRGB(140, 130, 235), -- 種類24 国名 藍紫
	Color3.fromRGB(170, 220, 90),  -- 種類25 スポーツ 黄緑
	Color3.fromRGB(245, 200, 130), -- 種類26 名字 クリーム
	Color3.fromRGB(190, 160, 235), -- 種類27 難読名字 紫
	Color3.fromRGB(130, 200, 250), -- 種類28 男の子の名前 水色
	Color3.fromRGB(250, 170, 205), -- 種類29 女の子の名前 ピンク
	Color3.fromRGB(160, 230, 190), -- 種類30 中学1年
	Color3.fromRGB(135, 220, 220), -- 種類31 中学2年
	Color3.fromRGB(135, 206, 250), -- 種類32 中学3年
	Color3.fromRGB(150, 180, 255), -- 種類33 英検4級
	Color3.fromRGB(180, 160, 255), -- 種類34 英検3級
	Color3.fromRGB(220, 150, 255), -- 種類35 英検2級
	Color3.fromRGB(255, 205, 60),  -- 種類36 英検1級 金
	Color3.fromRGB(170, 230, 255), -- 種類37 基本単語 水色
	Color3.fromRGB(255, 180, 230), -- 種類38 英熟語 ピンク
	Color3.fromRGB(190, 255, 210), -- 種類39 元素記号 ミント
	Color3.fromRGB(255, 200, 160), -- 種類40 日本語⇄英語 桃
	Color3.fromRGB(255, 170, 150), -- 種類41 カタカナ国名
	Color3.fromRGB(170, 200, 255), -- 種類42 カタカナ首都
}

-- カテゴリ全件コンプリートの特別ボーナス（種類7以降のコレクション系）
local CATEGORY_COMPLETE = {
	[7] = { name = "🚉 駅名", bonus = 50000 },
	[8] = { name = "📅 和暦", bonus = 20000 },
	[9] = { name = "🏯 徳川将軍", bonus = 40000 },
	[10] = { name = "⭐ 星座", bonus = 30000 },
	[11] = { name = "🗾 都道府県", bonus = 100000 },
	[12] = { name = "🐭 干支", bonus = 30000 },
	[13] = { name = "🪐 惑星", bonus = 30000 },
	[14] = { name = "🍣 寿司ネタ", bonus = 40000 },
	[15] = { name = "🦖 恐竜", bonus = 40000 },
	[16] = { name = "🌈 虹の色", bonus = 20000 },
	[17] = { name = "🎵 音階", bonus = 15000 },
	[18] = { name = "🏔️ 日本の山", bonus = 40000 },
	[19] = { name = "🐟 魚へん", bonus = 30000 },
	[20] = { name = "🌲 木へん", bonus = 30000 },
	[21] = { name = "🏛️ 県庁所在地", bonus = 100000 },
	[22] = { name = "🐟 魚", bonus = 60000 },
	[23] = { name = "🦁 動物", bonus = 60000 },
	[24] = { name = "🌍 国名", bonus = 60000 },
	[25] = { name = "⚽ スポーツ", bonus = 50000 },
	[26] = { name = "👨‍👩‍👧 名字", bonus = 150000 },
	[27] = { name = "🔍 難読名字", bonus = 80000 },
	[28] = { name = "👦 男の子の名前", bonus = 40000 },
	[29] = { name = "👧 女の子の名前", bonus = 40000 },
	[30] = { name = "🔤 中学1年", bonus = 30000 },
	[31] = { name = "🔤 中学2年", bonus = 40000 },
	[32] = { name = "🔤 中学3年", bonus = 50000 },
	[33] = { name = "🎓 英検4級", bonus = 80000 },
	[34] = { name = "🎓 英検3級", bonus = 120000 },
	[35] = { name = "🎓 英検2級", bonus = 200000 },
	[36] = { name = "👑 英検1級", bonus = 500000 },
	[37] = { name = "🔤 基本単語", bonus = 50000 },
	[38] = { name = "📚 英熟語", bonus = 150000 },
	[39] = { name = "⚗️ 元素記号", bonus = 100000 },
	[40] = { name = "🔄 日本語⇄英語", bonus = 80000 },
	[41] = { name = "🌍 国名（カタカナ）", bonus = 80000 },
	[42] = { name = "🏙️ 首都（カタカナ）", bonus = 80000 },
}

-- 1文字カテゴリ（干支・虹の色・音階の一部・寿司/魚へん/木へんの一部）は
-- 組み合わせではなく、入手した時点で図鑑発見になる。
-- 同じ1文字が複数カテゴリにある場合（鯛など）は全部発見になる。
local SINGLE_CHAR_ENTRIES = {}
for _, entry in ipairs(COMBOS) do
	if entry.kind >= 7 and utf8.len(entry.result) == 1 then
		SINGLE_CHAR_ENTRIES[entry.result] =
			SINGLE_CHAR_ENTRIES[entry.result] or {}
		table.insert(SINGLE_CHAR_ENTRIES[entry.result], entry)
	end
end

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
-- ローカル変数200個制限対策: Remoteは1つのテーブルにまとめる
local REM = {
	getBaseState = makeRemote("RemoteFunction", "GetBaseState"),
	tryCombine = makeRemote("RemoteFunction", "TryCombine"),
	sellChar = makeRemote("RemoteFunction", "SellChar"),
	fuseChars = makeRemote("RemoteFunction", "FuseChars"),
	getZukan = makeRemote("RemoteFunction", "GetZukan"),
	openBench = makeRemote("RemoteEvent", "OpenBench"),
	getShopState = makeRemote("RemoteFunction", "GetShopState"),
	buyItem = makeRemote("RemoteFunction", "BuyItem"),
	openShop = makeRemote("RemoteEvent", "OpenShop"),
	getGateState = makeRemote("RemoteFunction", "GetGateState"),
	openGate = makeRemote("RemoteEvent", "OpenGate"),
	announce = makeRemote("RemoteEvent", "Announce"),
	tradeRequest = makeRemote("RemoteFunction", "TradeRequest"),
	tradeOffer = makeRemote("RemoteEvent", "TradeOffer"),
	tradeRespond = makeRemote("RemoteFunction", "TradeRespond"),
	resetSave = makeRemote("RemoteFunction", "ResetSave"),
	gateReset = makeRemote("RemoteEvent", "GateReset"),
	getStoneHint = makeRemote("RemoteFunction", "GetStoneHint"),
	stoneHint = makeRemote("RemoteEvent", "StoneHint"),
	makeWord = makeRemote("RemoteFunction", "MakeWord"),
	breakWord = makeRemote("RemoteFunction", "BreakWord"),
}
local REM12 = {
	useItem = makeRemote("RemoteFunction", "UseItem"),
	gildChar = makeRemote("RemoteFunction", "GildChar"),
	getItems = makeRemote("RemoteFunction", "GetItems"),
	radarMarkers = makeRemote("RemoteFunction", "RadarMarkers"),
	getCallChars = makeRemote("RemoteFunction", "GetCallChars"),
	callChar = makeRemote("RemoteFunction", "CallChar"),
	playSound = makeRemote("RemoteEvent", "PlaySound"),
	convertPair = makeRemote("RemoteFunction", "ConvertPair"),
	saveSlots = makeRemote("RemoteFunction", "SaveSlots"),
	bagAction = makeRemote("RemoteFunction", "BagAction"),
	getDict = makeRemote("RemoteFunction", "GetDict"),
	buyoutKanji = makeRemote("RemoteFunction", "BuyoutKanji"),
	warehouseAction = makeRemote("RemoteFunction", "WarehouseAction"),
}
local savePlayer -- 後で定義（石板の保存に使う）
-- ===== プレイヤーの状態 =====
local playerState = {} -- [player] = { training, shoe, machine, expand, discovered... }
local bases = {}
local playerBase = {}
V12.CORE._playerState = playerState
V12.CORE._bases = bases
V12.CORE._playerBase = playerBase

-- 倉庫アイテムをセーブ可能な形に整える。Color3はDataStoreに直接
-- 保存できない（倉庫に1個でもあるとセーブ全体が失敗する）ので、
-- 色はRGBの数値3つで持つ。旧形式（color=Color3）もここで変換する。
function V12.normalizeWarehouseItem(item)
	if type(item) ~= "table" or type(item.char) ~= "string" then
		return nil
	end
	local r = tonumber(item.r)
	local g = tonumber(item.g)
	local b = tonumber(item.b)
	if (not r or not g or not b) and typeof(item.color) == "Color3" then
		r = math.floor(item.color.R * 255 + 0.5)
		g = math.floor(item.color.G * 255 + 0.5)
		b = math.floor(item.color.B * 255 + 0.5)
	end
	return {
		char = item.char, reading = item.reading or "",
		baseIncome = tonumber(item.baseIncome) or tonumber(item.income) or 0,
		income = tonumber(item.income) or 0,
		sizeTier = tonumber(item.sizeTier) or 1,
		sizeName = item.sizeName or "ふつう",
		zoneIndex = tonumber(item.zoneIndex) or 1,
		zoneName = item.zoneName,
		r = math.clamp(math.floor(r or 255), 0, 255),
		g = math.clamp(math.floor(g or 255), 0, 255),
		b = math.clamp(math.floor(b or 255), 0, 255),
		glow = item.glow == true,
		gold = item.gold == true,
		gilded = item.gilded == true,
		wordKind = tonumber(item.wordKind) or 0,
		materials = type(item.materials) == "table" and item.materials or nil,
		synthesized = item.synthesized == true,
	}
end

-- 実物に近づいているか（サーバー側で位置を確認する。
-- クライアントの申告では得できない）
function V12.playerRoot(player)
	local character = player and player.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end
function V12.nearShop(player)
	local root = V12.playerRoot(player)
	if not root then
		return false
	end
	local dx = root.Position.X - V12.SHOP_COUNTER.X
	local dz = root.Position.Z - V12.SHOP_COUNTER.Z
	return dx * dx + dz * dz <= V12.SHOP_RADIUS * V12.SHOP_RADIUS
end
function V12.nearBench(player)
	local root = V12.playerRoot(player)
	local baseIndex = playerBase[player]
	local base = baseIndex and bases[baseIndex]
	if not root or not base then
		return false
	end
	-- 台は基地中心から東へ15（組み合わせ台の生成位置と合わせる）
	local dx = root.Position.X - (base.center.X + 15)
	local dz = root.Position.Z - base.center.Z
	return dx * dx + dz * dz <= V12.BENCH_RADIUS * V12.BENCH_RADIUS
end
local nests = {}
local guards = {} -- エリア共有の守り手（隠し卵は専用）

-- 後で定義する関数の先行宣言
local stealEgg, placeChar

local function announce(player, text)
	REM.announce:FireClient(player, text)
end

-- 効果音・音楽の合図（音そのものは画面側で標準サウンドを鳴らす）
function V12.playSound(player, kind)
	if player then
		REM12.playSound:FireClient(player, kind)
	end
end
function V12.playSoundAll(kind)
	for _, player in ipairs(Players:GetPlayers()) do
		REM12.playSound:FireClient(player, kind)
	end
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

-- 台の前なら発見ボーナスをもう1回分足して、合計を返す
function V12.benchBonus(player, bonus)
	if bonus and bonus > 0 and V12.nearBench(player) then
		local extra = bonus * (V12.BENCH_BONUS_MULT - 1)
		addMoney(player, extra)
		return bonus + extra, true
	end
	return bonus, false
end

-- 🐉 基地の装飾（金の龍像・屋根と旗・特定組み合わせ）による運ボーナス
local FLAG_LUCK = { 0.3, 0.45, 0.6, 0.8, 1.0, 1.3 }
function V12.decorLuck(player)
	local state = playerState[player]
	if not state then
		return 0
	end
	local dragonLv = math.clamp(state.dragonLevel or 0, 0, 6)
	local roofIdx = state.roofColor or 0
	local luck = dragonLv * 0.35 + (FLAG_LUCK[roofIdx] or 0)
	-- 特定の組み合わせ特別ボーナス（おじさんの独り言でほのめかす）
	if roofIdx == 6 and dragonLv >= 3 then
		-- 黄金の組み合わせ（きんの屋根と旗＋金の龍像Lv3以上）
		luck = luck + 1.5
	elseif roofIdx == 1 and dragonLv >= 1 then
		-- 紅龍の組み合わせ（あかの屋根と旗＋金の龍像Lv1以上）
		luck = luck + 0.6
	end
	return luck
end

-- 🎆 花火の幸運＋基地の装飾（龍像・旗）による光り換算の運値
function V12.luckGlow(player)
	local state = playerState[player]
	local base = 0
	if state and (state.luckUntil or 0) > os.clock() then
		base = V12.LUCK_GLOW
	end
	return base + V12.decorLuck(player)
end

-- 🎆 幸運アップ状態を付与し、クライアントへ属性で同期する
function V12.grantLuck(targetPlayer, duration)
	local tState = playerState[targetPlayer]
	if not tState then
		return
	end
	local now = os.clock()
	local dur = duration or V12.LUCK_LENGTH
	local untilClock = math.max(tState.luckUntil or 0, now + dur)
	tState.luckUntil = untilClock
	local remain = math.max(0, untilClock - now)
	targetPlayer:SetAttribute("IsLucky", true)
	targetPlayer:SetAttribute("LuckyUntil", workspace:GetServerTimeNow() + remain)
	-- 旧の常時点灯Sparklesが残っていれば削除（「走ると星が出る」に統一）
	local oldRoot = targetPlayer.Character
		and targetPlayer.Character:FindFirstChild("HumanoidRootPart")
	local oldSparkles = oldRoot and oldRoot:FindFirstChild("LuckSparkles")
	if oldSparkles then
		oldSparkles:Destroy()
	end
	task.delay(remain + 0.1, function()
		local curState = playerState[targetPlayer]
		if targetPlayer.Parent and curState
			and (curState.luckUntil or 0) <= os.clock() then
			targetPlayer:SetAttribute("IsLucky", false)
		end
	end)
end

-- スパナの残り回数。古いセーブ・古い状態では true（無限）だったので、
-- true は2回分として扱う（移行で損をしない）。
function V12.wrenchUses(state, zoneIndex)
	local value = state and state.wrenches
		and state.wrenches[zoneIndex] or nil
	if value == true then
		return V12.WRENCH_USES
	end
	if type(value) == "number" then
		return math.max(0, math.floor(value))
	end
	return 0
end

-- 分解スパナの名前（エリア名＋スパナ。例: 3年生スパナ）
function V12.wrenchName(zoneIndex)
	local zone = ZONES[zoneIndex]
	return (zone and zone.name or "?") .. "スパナ"
end

-- 文字がどのエリアの文字か（巣に出てくる一番手前のエリア）。
-- 同じ文字が奥の巣にも追加されていることがあるが、取ってこられる
-- 一番手前のエリアで数える。
function V12.charZoneIndex(char)
	if not V12.charZoneCache then
		local cache = {}
		for zoneIndex, zone in ipairs(ZONES) do
			for _, nest in ipairs(zone.nests) do
				for _, entry in ipairs(nest.kanji) do
					if not cache[entry[1]] then
						cache[entry[1]] = zoneIndex
					end
				end
			end
		end
		V12.charZoneCache = cache
	end
	return V12.charZoneCache[char]
end

-- 分解に必要なスパナのエリア番号。材料の中で一番難しいエリア用。
-- materialsが無い古い合成文字は、言葉の1文字ずつで判定する。
-- 巣に出てこない文字（合体で生まれた漢字など）は、材料の収入から
-- エリアを推定する。
function V12.requiredWrenchZone(materials, fallbackText)
	local required = 1
	local function consider(char, baseIncome)
		local zoneIndex = V12.charZoneIndex(char)
		if not zoneIndex and baseIncome then
			zoneIndex = 1
			for index, zone in ipairs(ZONES) do
				if baseIncome >= zone.income then
					zoneIndex = index
				end
			end
		end
		if zoneIndex and zoneIndex > required then
			required = zoneIndex
		end
	end
	if materials and #materials > 0 then
		for _, material in ipairs(materials) do
			if material.char then
				for _, code in utf8.codes(material.char) do
					consider(utf8.char(code), material.baseIncome)
				end
			end
		end
	elseif fallbackText then
		for _, code in utf8.codes(fallbackText) do
			consider(utf8.char(code), nil)
		end
	end
	return required
end

-- 台の一覧に送る分解情報（合成したものだけ。並べたものはnil）
function V12.decomposeInfo(state, materials, fallbackText, synthesized)
	if not synthesized then
		return nil
	end
	local zoneIndex = V12.requiredWrenchZone(materials, fallbackText)
	return {
		wrenchZone = zoneIndex,
		wrenchName = V12.wrenchName(zoneIndex),
		wrenchPrice = V12.WRENCH_PRICES[zoneIndex],
		wrenchUses = V12.wrenchUses(state, zoneIndex),
		wrenchOwned = V12.wrenchUses(state, zoneIndex) > 0,
	}
end

-- 速さ = 基本16 + トレーニングLv + くつLv×2（川の中では遅くなる）
local function applySpeed(player)
	local state = playerState[player]
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not state or not humanoid then
		return
	end
	local trainingLevel = trainingLevelOf(state.training)
	local cap = speedCapOf(state.training)
	local speed = getEffectiveBaseSpeed() + trainingLevel * SPEED_PER_LEVEL
		+ state.shoe * 2 + (state.legLevel or 0)
	speed = math.min(cap, speed)
	-- 卵を複数運ぶと重くて少し遅くなる（2個目から1個ごとに-0.8）
	local eggCount = V12.carryCount(player)
	for i = 2, eggCount do
		speed = speed - (V12.CARRY_SLOW[i - 1] or 1.8)
	end
	-- ガチャのアクセサリー（1つだけ装備。速さ+1〜+2、上限+2）
	local accDef = state.equippedAccessory
		and V12.ACCESSORIES[state.equippedAccessory]
	if accDef then
		speed = speed + math.min(2, accDef.bonus)
	end
	if (state.speedBoostUntil or 0) > os.clock() then
		speed = speed + 4 -- 👟 スピードのくつ下（一時効果）
	end
	-- v16: ゲート通過＋谷通過のスピード連鎖コンボ（エリア退出まで継続・ゲート通過時のみ維持＆加点、最大+6）
	if (state.gateComboBonus or 0) > 0 then
		speed = speed + math.min(6, state.gateComboBonus)
	end
	-- 🦘 ジャンプのくつ下（一時効果）
	humanoid.UseJumpPower = true
	humanoid.JumpPower = (state.jumpBoostUntil or 0) > os.clock()
		and 78 or 50
	if state.inRiver then
		speed = speed * RIVER_SLOW
	end
	if (state.batSlowUntil or 0) > os.clock() then
		speed = speed * V12.BAT_SLOW_MULT -- 🦇 夜のコウモリ
	end
	local shownSpeed = speed
	if state.climbing then
		-- ツタを登るのは遅い。鍛えて速くても登りは速くならない
		-- （Robloxの登り速度はWalkSpeedの70%なので、ここで上限をかける）
		speed = math.min(speed, V12.CLIMB_WALKSPEED)
	end
	humanoid.WalkSpeed = speed
	local leaderstats = player:FindFirstChild("leaderstats")
	local speedValue = leaderstats and leaderstats:FindFirstChild("速さ")
	if speedValue then
		speedValue.Value = math.floor(shownSpeed)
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

local function makeLabel(parent, text, offsetY, textSize, maxDistance)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.new(0, 260, 0, 80)
	gui.StudsOffset = Vector3.new(0, offsetY, 0)
	if maxDistance then
		-- 近づいたときだけ見える（門の「○」が遠くまで並ばないように）
		gui.AlwaysOnTop = false
		gui.MaxDistance = maxDistance
	else
		gui.AlwaysOnTop = true
	end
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
	gui.Name = "IncomeLabel"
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
	label.Text = "💰" .. formatMoney(income) .. "/秒"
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

local world = workspace:FindFirstChild("MojiGame")
if not world then
	world = Instance.new("Folder")
	world.Name = "MojiGame"
	world.Parent = workspace
end

-- ===== ヘッドライト（買い切りの装備）=====
-- 夜だけ自動でつき、サーチライトのように進む方向だけを照らす。
-- 少し見やすくなる程度で、夜が昼になるほど明るくしない
-- （SpotLight 範囲42・角度34度・明るさ1.15）。
-- 向きと点灯の更新は空の状態のところのループで行う。
V12.headlights = {} -- [player] = {part, light, lens, dir}
function V12.applyHeadlight(player)
	local old = V12.headlights[player]
	if old then
		if old.part then old.part:Destroy() end
		if old.lamp then old.lamp:Destroy() end
		V12.headlights[player] = nil
	end
	local state = playerState[player]
	local character = player.Character
	if not state or not state.headlight or not character then
		return
	end
	local head = character:FindFirstChild("Head")
		or character:FindFirstChild("HumanoidRootPart")
	if not head then
		return
	end
	-- 頭の前の小さなランプ（見た目。他のプレイヤーからも見える）
	local lamp = Instance.new("Part")
	lamp.Name = "MojiHeadlightLamp"
	lamp.Size = Vector3.new(0.55, 0.4, 0.3)
	lamp.Color = Color3.fromRGB(45, 45, 55)
	lamp.Material = Enum.Material.SmoothPlastic
	lamp.Anchored = false
	lamp.CanCollide = false
	lamp.CanQuery = false
	lamp.CanTouch = false
	lamp.Massless = true
	lamp.CFrame = head.CFrame * CFrame.new(0, 0.42, -0.62)
	lamp.Parent = character
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = head
	weld.Part1 = lamp
	weld.Parent = lamp
	-- 光源は向きを自由に変えられるよう独立した部品にする
	-- （進む方向へ毎フレーム向け直す。見えない・当たらない）
	local part = Instance.new("Part")
	part.Name = "MojiHeadlight"
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CFrame = head.CFrame * CFrame.new(0, 0.42, -0.8)
	part.Parent = character
	local light = Instance.new("SpotLight")
	light.Name = "HeadlightSpot"
	light.Face = Enum.NormalId.Front -- 部品の正面（-Z）へ照らす
	light.Angle = 34 + (state.headlightAngle or 0) * 5
	light.Range = 42 + (state.headlightRange or 0) * 6
	light.Brightness = 4.0 -- 照射距離・範囲は維持しつつ、範囲内をはっきり明るく
	light.Color = Color3.fromRGB(255, 245, 215)
	light.Shadows = false
	light.Enabled = false -- 夜のループで点灯する
	light.Parent = part
	V12.headlights[player] = { part = part, light = light,
		lamp = lamp, dir = nil }
end

-- ===== ガチャのアクセサリー（体につける見た目）=====
-- サーバー側で部品を付けるので、他のプレイヤーからも見える。
-- 装備は1つだけ。店でつけ替え・はずすことができる。
function V12.applyAccessory(player)
	local state = playerState[player]
	local character = player.Character
	if not character then
		return
	end
	local old = character:FindFirstChild("MojiAccessory")
	if old then
		old:Destroy()
	end
	local id = state and state.equippedAccessory
	if not id or not V12.ACCESSORIES[id]
		or not (state.accessories and state.accessories[id]) then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "MojiAccessory"
	folder.Parent = character
	local function findPart(names)
		for _, name in ipairs(names) do
			local part = character:FindFirstChild(name)
			if part and part:IsA("BasePart") then
				return part
			end
		end
		return character:FindFirstChild("HumanoidRootPart")
	end
	local function addPart(attach, size, offset, color, shape, material, transparency)
		if not attach then
			return nil
		end
		local part = Instance.new("Part")
		part.Name = "AccessoryPart"
		part.Size = size
		part.Color = color
		part.Shape = shape or Enum.PartType.Block
		part.Material = material or Enum.Material.SmoothPlastic
		part.Transparency = transparency or 0
		part.Anchored = false
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Massless = true
		part.CFrame = (attach.CFrame or CFrame.new(attach.Position)) * offset
		part.Parent = folder
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = attach
		weld.Part1 = part
		weld.Parent = part
		return part
	end
	local head = findPart({ "Head" })
	local torso = findPart({ "UpperTorso", "Torso", "HumanoidRootPart" })
	if id == "socks" then
		for _, names in ipairs({ { "LeftFoot", "Left Leg", "LeftLowerLeg" },
			{ "RightFoot", "Right Leg", "RightLowerLeg" } }) do
			local leg = findPart(names)
			local isFoot = leg and (leg.Name == "LeftFoot"
				or leg.Name == "RightFoot")
			addPart(leg, Vector3.new(0.72, 0.5, 1.0),
				CFrame.new(0, isFoot and -0.05 or -0.8, -0.08),
				Color3.fromRGB(80, 220, 235), nil, Enum.Material.Neon)
		end
	elseif id == "hat" then
		addPart(head, Vector3.new(0.16, 1.8, 1.8),
			CFrame.new(0, 0.55, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(70, 120, 230), Enum.PartType.Cylinder)
		addPart(head, Vector3.new(0.6, 1.05, 1.05),
			CFrame.new(0, 0.88, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(90, 150, 255), Enum.PartType.Cylinder)
	elseif id == "wingsmall" or id == "cape" then
		if id == "wingsmall" then
			for _, side in ipairs({ -1, 1 }) do
				addPart(torso, Vector3.new(1.6, 0.7, 0.12),
					CFrame.new(side * 0.95, 0.4, 0.55)
						* CFrame.Angles(0, -side * 0.45, side * 0.55),
					Color3.fromRGB(190, 235, 255), nil,
					Enum.Material.Neon, 0.15)
				addPart(torso, Vector3.new(1.15, 0.5, 0.12),
					CFrame.new(side * 0.8, -0.05, 0.58)
						* CFrame.Angles(0, -side * 0.45, side * 0.25),
					Color3.fromRGB(255, 210, 240), nil,
					Enum.Material.Neon, 0.15)
			end
		else
			local stripes = { Color3.fromRGB(255, 90, 90),
				Color3.fromRGB(255, 190, 70), Color3.fromRGB(90, 220, 120),
				Color3.fromRGB(80, 160, 255), Color3.fromRGB(180, 110, 255) }
			for i, color in ipairs(stripes) do
				addPart(torso, Vector3.new(1.7, 0.46, 0.12),
					CFrame.new(0, 0.75 - i * 0.46, 0.62),
					color, nil, Enum.Material.Neon, 0.05)
			end
		end
	elseif id == "crown" then
		addPart(head, Vector3.new(0.45, 1.2, 1.2),
			CFrame.new(0, 0.62, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(255, 200, 50), Enum.PartType.Cylinder,
			Enum.Material.Neon)
		for i = 0, 5 do
			local angle = i / 6 * math.pi * 2
			addPart(head, Vector3.new(0.3, 0.3, 0.3),
				CFrame.new(math.cos(angle) * 0.55, 0.95,
					math.sin(angle) * 0.55),
				Color3.fromRGB(255, 230, 120), Enum.PartType.Ball,
				Enum.Material.Neon)
		end
	end
end

-- そらとぶ羽を使っている間の大きな羽（使い切りアイテムの演出）
function V12.setFlightWings(player, on)
	local character = player.Character
	if not character then
		return
	end
	local old = character:FindFirstChild("MojiFlightWings")
	if old then
		old:Destroy()
	end
	if not on then
		return
	end
	local torso = character:FindFirstChild("UpperTorso")
		or character:FindFirstChild("Torso")
		or character:FindFirstChild("HumanoidRootPart")
	if not torso then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "MojiFlightWings"
	folder.Parent = character
	for _, side in ipairs({ -1, 1 }) do
		for i = 1, 3 do
			local part = Instance.new("Part")
			part.Name = "FlightWing"
			part.Size = Vector3.new(3.4 - i * 0.55, 0.95 - i * 0.16, 0.14)
			part.Color = i == 1 and Color3.fromRGB(255, 255, 255)
				or Color3.fromRGB(255, 225, 150)
			part.Material = Enum.Material.Neon
			part.Transparency = 0.08
			part.Anchored = false
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
			part.CFrame = (torso.CFrame or CFrame.new(torso.Position))
				* CFrame.new(side * (1.55 - i * 0.18),
					0.75 - i * 0.42, 0.6)
				* CFrame.Angles(0, -side * 0.4, side * (0.75 - i * 0.22))
			part.Parent = folder
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = torso
			weld.Part1 = part
			weld.Parent = part
		end
	end
	local sparkles = Instance.new("Sparkles")
	sparkles.SparkleColor = Color3.fromRGB(255, 230, 150)
	sparkles.Parent = torso
	task.delay(26, function()
		if sparkles.Parent then
			sparkles:Destroy()
		end
	end)
end

-- ===== フィールド（v2で大きく拡張）=====
-- 地面の見た目は、達也がStudioで置いた3Dアセットの「Map」に寄せる
-- （2026-12-28「あんな感じがいいな」）。元のMapは濃い緑(36,121,32)に
-- 「2022 Stud」というスタッズ柄のMaterialVariant、側面は茶色(106,57,9)。
-- 土台や照明は取り込まず、色と素材の見た目だけを再現する。
local function applyStudLook(part)
	part.Material = Enum.Material.Glacier -- 元のMapのBaseMaterial
	pcall(function()
		local materialService = game:GetService("MaterialService")
		if not materialService:FindFirstChild("2022 Stud") then
			local variant = Instance.new("MaterialVariant")
			variant.Name = "2022 Stud"
			variant.BaseMaterial = Enum.Material.Glacier
			variant.StudsPerTile = 1
			pcall(function()
				variant.ColorMap = "rbxassetid://10509831729"
			end)
			pcall(function()
				variant.NormalMap = "rbxassetid://10509831753"
			end)
			variant.Parent = materialService
		end
		part.MaterialVariant = "2022 Stud"
	end)
end
-- 地面: x=-80〜1855（安全地帯より東を1.5倍）、奥行き220。エリアごとに色と素材を変える
-- （草原だけ元のMapのスタッズ柄。他は砂・岩・雪などの素材感）。
do
	for index = 1, 8 do
		local theme = V12.THEMES[index]
		local x1 = (index == 1) and -80 or theme.x1
		local width = theme.x2 - x1
		local segment = makePart("Ground", Vector3.new(width, 1, 220),
			Vector3.new((x1 + theme.x2) / 2, -0.5, 0), theme.ground, world)
		if theme.stud then
			applyStudLook(segment)
		else
			segment.Material = theme.material
		end
		if index == 3 then
			-- 海岸: 南のはしに海と波打ち際
			local sea = makePart("CoastSea",
				Vector3.new(width, 0.4, 14),
				Vector3.new((x1 + theme.x2) / 2, 0.12, -103),
				Color3.fromRGB(54, 128, 178), world)
			sea.Material = Enum.Material.Glass
			sea.Reflectance = 0.15
			sea.CanCollide = false
			sea.Transparency = 0.24
			local foam = makePart("CoastFoam",
				Vector3.new(width, 0.3, 2.0),
				Vector3.new((x1 + theme.x2) / 2, 0.16, -95.5),
				Color3.fromRGB(238, 245, 250), world)
			foam.CanCollide = false
			foam.Transparency = 0.38
		end
	end
end
-- アルファベットエリアの地面（3年生エリア横・南へ広げた同レベルの道）。
-- 本体 x=695〜915、z=-455〜-125。入口の通路 x=785〜825、z=-125〜-110。
do
	local theme = V12.THEMES[9]
	local branch = makePart("AlphabetGround", Vector3.new(220, 1, 330),
		Vector3.new(805, -0.5, -290), Color3.fromRGB(96, 138, 76), world)
	branch.Material = Enum.Material.Grass
	-- 奥エリア（z=-275より南）は落ち着いたスレート色・石系で区別する
	local deep = makePart("AlphabetDeepGround", Vector3.new(220, 1.05, 180),
		Vector3.new(805, -0.45, -365), Color3.fromRGB(92, 86, 132), world)
	deep.Material = Enum.Material.Slate
	-- 手前と奥の境目の壁（真ん中に隙間。奥の守り手は回り込む）
	for _, seg in ipairs({ { 695, 789 }, { 821, 915 } }) do
		local length = seg[2] - seg[1]
		local midW = makePart("AlphabetMidWall", Vector3.new(length, 15, 2.6),
			Vector3.new((seg[1] + seg[2]) / 2, 6.5, -275),
			Color3.fromRGB(92, 88, 108), world)
		midW.Material = Enum.Material.Slate
		local midCap = makePart("AlphabetMidWallCap", Vector3.new(length, 0.9, 3.4),
			Vector3.new((seg[1] + seg[2]) / 2, 14.3, -275),
			Color3.fromRGB(76, 72, 92), world)
		midCap.Material = Enum.Material.Cobblestone
	end
	local path = makePart("AlphabetPath", Vector3.new(40, 1, 16),
		Vector3.new(805, -0.5, -117.5), Color3.fromRGB(172, 160, 136), world)
	path.Material = Enum.Material.Cobblestone
	-- 入口の門（木製・石製のアーチ。メインエリアとデザイン統一）
	for _, side in ipairs({ -1, 1 }) do
		local pBase = makePart("AlphabetGateBase", Vector3.new(4.2, 1.8, 4.2),
			Vector3.new(805 + side * 21, 0.4, -112),
			Color3.fromRGB(118, 114, 108), world)
		pBase.Material = Enum.Material.Cobblestone
		local pPost = makePart("AlphabetGatePost", Vector3.new(2.8, 14, 2.8),
			Vector3.new(805 + side * 21, 7, -112),
			Color3.fromRGB(116, 84, 56), world)
		pPost.Material = Enum.Material.Wood
	end
	local aBeam = makePart("AlphabetGateBeam", Vector3.new(47, 2.0, 3.2),
		Vector3.new(805, 14.5, -112), Color3.fromRGB(108, 104, 98), world)
	aBeam.Material = Enum.Material.Slate
end
-- カタカナエリアの地面（4年生エリア横・北へ広げた同レベルの道）。
-- 本体 x=920〜1140、z=125〜275。入口の通路 x=1010〜1050、z=110〜125。
do
	local theme = V12.THEMES[11]
	local branch = makePart("KatakanaGround", Vector3.new(220, 1, 150),
		Vector3.new(1030, -0.5, 200), Color3.fromRGB(78, 122, 68), world)
	branch.Material = Enum.Material.LeafyGrass
	local path = makePart("KatakanaPath", Vector3.new(40, 1, 16),
		Vector3.new(1030, -0.5, 117.5), Color3.fromRGB(172, 160, 136), world)
	path.Material = Enum.Material.Cobblestone
	for _, side in ipairs({ -1, 1 }) do
		local pBase = makePart("KatakanaGateBase", Vector3.new(4.2, 1.8, 4.2),
			Vector3.new(1030 + side * 21, 0.4, 112),
			Color3.fromRGB(118, 114, 108), world)
		pBase.Material = Enum.Material.Cobblestone
		local pPost = makePart("KatakanaGatePost", Vector3.new(2.8, 14, 2.8),
			Vector3.new(1030 + side * 21, 7, 112),
			Color3.fromRGB(116, 84, 56), world)
		pPost.Material = Enum.Material.Wood
	end
	local kBeam = makePart("KatakanaGateBeam", Vector3.new(47, 2.0, 3.2),
		Vector3.new(1030, 14.5, 112), Color3.fromRGB(108, 104, 98), world)
	kBeam.Material = Enum.Material.Slate
	-- カタカナの飾りブロックは撤去し、メインエリアのアセット（木・丘）へ統一（v14_asset）
end
-- 地面の側面（茶色の土。元のMapの側面の色とスタッズ柄テクスチャ）
do
	local dirtColor = Color3.fromRGB(106, 57, 9)
	local skirts = {
		{ Vector3.new(1935, 4, 1), Vector3.new(887.5, -2, 110.5),
			Enum.NormalId.Front },
		{ Vector3.new(1935, 4, 1), Vector3.new(887.5, -2, -110.5),
			Enum.NormalId.Back },
		{ Vector3.new(1, 4, 220), Vector3.new(1855.5, -2, 0),
			Enum.NormalId.Right },
		{ Vector3.new(1, 4, 220), Vector3.new(-80.5, -2, 0),
			Enum.NormalId.Left },
	}
	for _, skirt in ipairs(skirts) do
		local part = makePart("GroundSide", skirt[1], skirt[2],
			dirtColor, world)
		part.CanCollide = false
		local texture = Instance.new("Texture")
		texture.Texture = "rbxassetid://6372755229"
		texture.Face = skirt[3]
		texture.StudsPerTileU = 8
		texture.StudsPerTileV = 8
		texture.Parent = part
	end
end
-- 安全地帯の床（色は区別のためクリームのまま、柄だけ揃える）
local safeFloor = makePart("SafeFloor", Vector3.new(90, 1.2, 220),
	Vector3.new(-35, -0.4, 0), Color3.fromRGB(255, 240, 200), world)
applyStudLook(safeFloor)
local safeLine = makePart("SafeLine", Vector3.new(1, 0.3, 220),
	Vector3.new(SAFE_X, 0.2, 0), Color3.fromRGB(255, 80, 80), world)
safeLine.CanCollide = false

-- マップ外周の見えない壁（琴美のお願い: 外に落ちないように）。
-- 地面（x=-80〜1855、z=-110〜110）のすぐ外側に置くので、
-- 基地の拡張や卵・守り手の配置には影響しない。高さ80でジャンプでも越えられない。
do
	local function boundaryWall(size, position)
		local wall = makePart("BoundaryWall", size, position,
			Color3.fromRGB(255, 255, 255), world)
		wall.Transparency = 1
		wall.CanCollide = true
		wall.CanTouch = false
		wall.CanQuery = false
		wall.CastShadow = false
	end
	boundaryWall(Vector3.new(2, 80, 224), Vector3.new(-81, 40, 0))
	boundaryWall(Vector3.new(2, 80, 224), Vector3.new(1856, 40, 0))
	-- 南の壁はアルファベットエリア入口（x=785〜825）だけ開ける
	boundaryWall(Vector3.new(867, 80, 2), Vector3.new(351.5, 40, -111))
	boundaryWall(Vector3.new(1032, 80, 2), Vector3.new(1341, 40, -111))
	-- アルファベットエリア外周（x=695〜915、z=-455〜-125）と通路の脇
	boundaryWall(Vector3.new(2, 80, 334), Vector3.new(694, 40, -290))
	boundaryWall(Vector3.new(2, 80, 334), Vector3.new(916, 40, -290))
	boundaryWall(Vector3.new(224, 80, 2), Vector3.new(805, 40, -456))
	boundaryWall(Vector3.new(92, 80, 2), Vector3.new(739, 40, -124))
	boundaryWall(Vector3.new(92, 80, 2), Vector3.new(871, 40, -124))
	boundaryWall(Vector3.new(2, 80, 16), Vector3.new(784, 40, -117.5))
	boundaryWall(Vector3.new(2, 80, 16), Vector3.new(826, 40, -117.5))
	-- 北の壁はカタカナエリア入口（x=1010〜1050）だけ開ける
	boundaryWall(Vector3.new(1092, 80, 2), Vector3.new(464, 40, 111))
	boundaryWall(Vector3.new(807, 80, 2), Vector3.new(1453.5, 40, 111))
	-- カタカナエリア外周（x=920〜1140、z=125〜275）と通路の脇
	boundaryWall(Vector3.new(2, 80, 154), Vector3.new(919, 40, 200))
	boundaryWall(Vector3.new(2, 80, 154), Vector3.new(1141, 40, 200))
	boundaryWall(Vector3.new(224, 80, 2), Vector3.new(1030, 40, 276))
	boundaryWall(Vector3.new(92, 80, 2), Vector3.new(964, 40, 124))
	boundaryWall(Vector3.new(92, 80, 2), Vector3.new(1096, 40, 124))
	boundaryWall(Vector3.new(2, 80, 16), Vector3.new(1009, 40, 117.5))
	boundaryWall(Vector3.new(2, 80, 16), Vector3.new(1051, 40, 117.5))
end

-- 川（3本）と石造りの西洋風橋（門とトーン統一）。川の中は足が遅くなるので、橋を渡るのが近道
local RIVERS = {
	{ x1 = 665, x2 = 691, bridges = { 34, -52 } },
	{ x1 = 1190, x2 = 1216, bridges = { -24, 58 } },
	{ x1 = 1640, x2 = 1666, bridges = { 20, -60 } },
}
for _, river in ipairs(RIVERS) do
	local width = river.x2 - river.x1
	local centerX = (river.x1 + river.x2) / 2
	local water = makePart("River", Vector3.new(width, 0.4, 220),
		Vector3.new(centerX, 0.1, 0), Color3.fromRGB(48, 114, 156), world)
	water.Material = Enum.Material.Glass
	water.Reflectance = 0.16
	water.CanCollide = false
	water.Transparency = 0.28
	-- 両岸の石積みの護岸（門と同じ落ち着いた石色）
	for _, side in ipairs({ -1, 1 }) do
		local bank = makePart("Bank", Vector3.new(4.5, 0.36, 220),
			Vector3.new(centerX + side * (width / 2 + 2.25), 0.06, 0),
			Color3.fromRGB(122, 116, 108), world)
		bank.Material = Enum.Material.Cobblestone
		bank.CanCollide = false
		local curb = makePart("BankCurb", Vector3.new(1.1, 0.55, 220),
			Vector3.new(centerX + side * (width / 2 + 0.5), 0.2, 0),
			Color3.fromRGB(92, 88, 82), world)
		curb.Material = Enum.Material.Slate
		curb.CanCollide = false
	end
	for _, bridgeZ in ipairs(river.bridges) do
		-- 西洋風の石造りの橋（各エリアの門と同トーン）
		local deck = makePart("Bridge", Vector3.new(width + 10, 0.9, 12.6),
			Vector3.new(centerX, 0.72, bridgeZ),
			Color3.fromRGB(124, 118, 110), world)
		deck.Material = Enum.Material.Cobblestone
		local trim = makePart("BridgeTrim", Vector3.new(width + 10.6, 0.45, 13.4),
			Vector3.new(centerX, 0.42, bridgeZ),
			Color3.fromRGB(98, 94, 88), world)
		trim.Material = Enum.Material.Slate
		for _, side in ipairs({ -1, 1 }) do
			local rail = makePart("BridgeRail", Vector3.new(width + 9, 1.5, 1.0),
				Vector3.new(centerX, 1.85, bridgeZ + side * 5.8),
				Color3.fromRGB(118, 112, 104), world)
			rail.Material = Enum.Material.Cobblestone
			local railCap = makePart("BridgeRailCap", Vector3.new(width + 9.4, 0.35, 1.35),
				Vector3.new(centerX, 2.75, bridgeZ + side * 5.8),
				Color3.fromRGB(142, 136, 126), world)
			railCap.Material = Enum.Material.Slate
			-- 両端と中央の石柱（門の柱と同じ質感）
			for _, px in ipairs({ river.x1 - 3.6, centerX, river.x2 + 3.6 }) do
				local pBase = makePart("BridgePillarBase", Vector3.new(2.1, 0.8, 2.1),
					Vector3.new(px, 1.35, bridgeZ + side * 5.8),
					Color3.fromRGB(98, 94, 88), world)
				pBase.Material = Enum.Material.Slate
				local pCol = makePart("BridgePillar", Vector3.new(1.6, 2.8, 1.6),
					Vector3.new(px, 2.65, bridgeZ + side * 5.8),
					Color3.fromRGB(124, 118, 110), world)
				pCol.Material = Enum.Material.Cobblestone
				local pCap = makePart("BridgePillarCap", Vector3.new(2.1, 0.45, 2.1),
					Vector3.new(px, 4.15, bridgeZ + side * 5.8),
					Color3.fromRGB(142, 136, 126), world)
				pCap.Material = Enum.Material.Slate
			end
		end
		-- 橋のたもとの石灯籠風ボラード（道しるべ）
		local postBase = makePart("BridgeSignBase", Vector3.new(2.0, 0.8, 2.0),
			Vector3.new(river.x1 - 6.5, 0.4, bridgeZ + 8.5),
			Color3.fromRGB(98, 94, 88), world)
		postBase.Material = Enum.Material.Slate
		local sign = makePart("BridgeSign", Vector3.new(1.2, 4.2, 1.2),
			Vector3.new(river.x1 - 6.5, 2.9, bridgeZ + 8.5),
			Color3.fromRGB(124, 118, 110), world)
		sign.Material = Enum.Material.Cobblestone
		local lamp = makePart("BridgeSignLamp", Vector3.new(1.4, 0.9, 1.4),
			Vector3.new(river.x1 - 6.5, 5.4, bridgeZ + 8.5),
			Color3.fromRGB(255, 224, 158), world)
		lamp.Material = Enum.Material.Neon
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 208, 132)
		light.Range = 22
		light.Brightness = 1.2
		light.Parent = lamp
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
	{ x = 625, z = -88 }, { x = 660, z = 88 },
	{ x = 1435, z = -86 }, { x = 1758, z = 94 },
}
-- v9: 配置は全部固定。地形を覚えることが技量になる。
-- エリアごとに巣1つ（卵5個）＋散らした卵5個、草むら3か所、
-- 狭い隙間のある壁1枚（プレイヤーは通れるが守り手は回り込む）。
local obstacles = {} -- {x, z, r} 守り手がぶつかる障害物
local walls = {} -- 狭い隙間の壁 {x, gapZ, gapHalf, zMin, zMax}（回り込み経路用）
local grassPatches = {} -- {x, z, r} 隠れられる草むら
local hills = {} -- {x, z, r, rMid, rTop, h} 固定配置の丘（起伏）
local zoneLayouts = {}
local SCATTER_OFFSETS = {
	{ -72, -62 }, { -51, 58 }, { 57, -48 }, { 75, 34 }, { -9, 82 },
}
local GRASS_OFFSETS = { { -87, 18 }, { 36, 66 }, { 87, -78 } }
for zoneIndex, zone in ipairs(ZONES) do
	local flip = (zoneIndex % 2 == 0) and -1 or 1
	local zoneZ = zone.z or 0 -- アルファベットだけ南
	local zScale = (zoneIndex >= 9) and 0.72 or 1
	local layout = { eggs = {}, grass = {}, gapZ = 28 * flip }
	for i = 0, 4 do -- 巣の卵5個（円形に固定）
		local angle = math.rad(i * 72 + zoneIndex * 15)
		table.insert(layout.eggs, {
			x = zone.x + math.cos(angle) * 4.5,
			z = zoneZ + math.sin(angle) * 4.5, inNest = true,
		})
	end
	for _, offset in ipairs(SCATTER_OFFSETS) do
		table.insert(layout.eggs, {
			x = zone.x + offset[1], z = zoneZ + offset[2] * flip * zScale,
		})
	end
	for _, offset in ipairs(GRASS_OFFSETS) do
		local patch = { x = zone.x + offset[1],
			z = zoneZ + offset[2] * flip * zScale, r = 10,
			zoneIndex = zoneIndex }
		table.insert(layout.grass, patch)
		table.insert(grassPatches, patch)
	end
	-- 丘2つ（大きい丘＋小さい丘）。配置は固定＝覚えられる。
	-- 川・門・隠し卵に重なるエリアだけ小さい丘の位置をずらす。
	-- v14_asset: 丘のサイズを半分程度に縮小（頂上の卵高さ egg.y = bigHill.h は自動追従）
	local bigHill = { x = zone.x + 16, z = zoneZ - 30 * flip * zScale,
		r = 10, rMid = 7.5, rTop = 5, h = 3.8, zoneIndex = zoneIndex }
	local smallOffset = { -42, -18 }
	if zoneIndex == 6 then
		smallOffset = { 40, -58 } -- 川(792-818)を避ける
	elseif zoneIndex == 8 then
		smallOffset = { 64, -18 } -- 川(1092-1118)を避ける
	end
	local smallHill = { x = zone.x + smallOffset[1],
		z = zoneZ + smallOffset[2] * flip * zScale,
		r = 8, rMid = 5.8, rTop = 3.5, h = 2.5, zoneIndex = zoneIndex }
	layout.hills = { bigHill, smallHill }
	table.insert(hills, bigHill)
	table.insert(hills, smallHill)
	-- v14_asset: 元の丘を廃止したため、頂上の卵は通常の地面高さへ戻す（空中浮遊防止）
	--[[
	for _, egg in ipairs(layout.eggs) do
		if not egg.inNest and egg.x == zone.x + 38 then
			egg.x, egg.z, egg.y = bigHill.x, bigHill.z, bigHill.h
		end
	end
	]]
	zoneLayouts[zoneIndex] = layout
end
local nestPositions = {}
for zoneIndex, zone in ipairs(ZONES) do
	for _, egg in ipairs(zoneLayouts[zoneIndex].eggs) do
		table.insert(nestPositions, egg)
	end
	for _, patch in ipairs(zoneLayouts[zoneIndex].grass) do
		table.insert(nestPositions, patch)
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
	for _, hill in ipairs(hills) do
		local dx, dz = x - hill.x, z - hill.z
		local avoid = hill.r + 7 -- 坂道の分も空ける
		if dx * dx + dz * dz < avoid * avoid then
			return true
		end
	end
	for _, pit in ipairs(V12.PITS) do
		local dx, dz = x - pit.x, z - pit.z
		if dx * dx + dz * dz < 14 * 14 then
			return true
		end
	end
	return false
end

-- 丘の地面の高さ（守り手が起伏に追随するために使う）
local function groundHeight(x, z)
	local height = 0
	for _, hill in ipairs(hills) do
		local dx, dz = x - hill.x, z - hill.z
		local distSq = dx * dx + dz * dz
		local h = 0
		if distSq <= hill.rTop * hill.rTop then
			h = hill.h
		elseif distSq <= hill.rMid * hill.rMid then
			h = hill.h * 2 / 3
		elseif distSq <= hill.r * hill.r then
			h = hill.h / 3
		end
		if h > height then
			height = h
		end
	end
	return height
end

local function nearRiver(x)
	for _, river in ipairs(RIVERS) do
		if x > river.x1 - 14 and x < river.x2 + 14 then
			return true
		end
	end
	return false
end

-- 落とし穴のランダム配置（サーバー開始時＋夜明けごと）。
-- 達也「意地悪なところに置いていいよw 草の中とかさw」。
-- 本体5個は東西の帯に1個ずつ、6個目はアルファベット側。
-- 候補は意地悪な場所を優先する:
--   草むらの中（手がかりが草に隠れて見えにくい）35%
--   門・橋・壁の隙間・境目の壁の手前など、通る場所 35%
--   巣から安全地帯への逃げ道・丘の麓 20%
--   ふつうの野原 10%
-- ただし理不尽すぎない最低限は守る: 卵のすぐそば（盗む判定の
-- 距離9＋穴の半径4.2より内側）・門の真ん前・石碑の真上・
-- 隠し卵のそば・川の中と橋の上・丘の上・壁や飾りの中・
-- プレイヤーの足元には置かない。手がかりの円と小石は残る。
do
	local PIT_BANDS = { -- 本体の穴ごとのxの範囲（西から東へ1個ずつ）
		{ 35, 285 }, { 305, 545 }, { 565, 805 },
		{ 825, 1045 }, { 1065, 1215 },
	}
	local GATE_XS = { 165, 315, 465, 615, 765, 915, 1065 }
	local STONE_SPOTS = { -- 石碑（安全地帯＋門の手前。門3は西岸）
		{ 0, 12 }, { 151, 14 }, { 301, 14 }, { 431, 14 },
		{ 601, 14 }, { 751, 14 }, { 901, 14 }, { 1051, 14 },
	}
	local function distSq(x, z, ox, oz)
		local dx, dz = x - ox, z - oz
		return dx * dx + dz * dz
	end
	local function pitSpotClear(x, z, selfIndex)
		-- 置ける地面の範囲（本体かアルファベット側）
		local inMain = x >= 20 and x <= 1230 and z >= -98 and z <= 98
		local inAlphabet = x >= 707 and x <= 903
			and z >= -445 and z <= -132
		if not inMain and not inAlphabet then
			return false
		end
		for zoneIndex = 1, #ZONES do -- 卵のすぐそばは避ける
			for _, egg in ipairs(zoneLayouts[zoneIndex].eggs) do
				if distSq(x, z, egg.x, egg.z) < 14 * 14 then
					return false
				end
			end
		end
		for _, spot in ipairs(HIDDEN_CENTERS) do -- 隠し卵のそば
			if distSq(x, z, spot.x, spot.z) < 18 * 18 then
				return false
			end
		end
		for _, hill in ipairs(hills) do -- 丘の上と坂道（麓はOK）
			local avoid = hill.r + 3
			if distSq(x, z, hill.x, hill.z) < avoid * avoid then
				return false
			end
		end
		for _, river in ipairs(RIVERS) do -- 川の中と橋の上（たもとはOK）
			if x > river.x1 - 3 and x < river.x2 + 3 then
				return false
			end
		end
		for _, gateX in ipairs(GATE_XS) do -- 門の真ん前（近くはOK）
			if math.abs(x - gateX) < 10 then
				return false
			end
		end
		if math.abs(z + 275) < 7 and x > 695 and x < 915 then
			return false -- アルファベット境目の壁の中・真ん前
		end
		for _, spot in ipairs(STONE_SPOTS) do -- 石碑の真上
			if distSq(x, z, spot[1], spot[2]) < 9 * 9 then
				return false
			end
		end
		for zoneIndex = 1, #ZONES do
			local zone = ZONES[zoneIndex]
			if zoneIndex >= 9 then
				local wallZ = (zone.z or 0) + ((zoneIndex == 11) and -22 or 22)
				local gapX = zone.x + zoneLayouts[zoneIndex].gapZ
				if distSq(x, z, gapX, wallZ) < 8 * 8 then
					return false
				end
				for _, side in ipairs({ -1, 1 }) do
					if distSq(x, z, gapX + side * V12.CLIMB_OFFSET, wallZ) < 9 * 9 then
						return false
					end
				end
			else
				local wallX = zone.x - 22
				local gapZ = (zone.z or 0) + zoneLayouts[zoneIndex].gapZ
				-- 壁の隙間そのものと、ツタを登り切った着地点は避ける
				if distSq(x, z, wallX, gapZ) < 8 * 8 then
					return false
				end
				for _, side in ipairs({ -1, 1 }) do
					if distSq(x, z, wallX,
						gapZ + side * V12.CLIMB_OFFSET) < 9 * 9 then
						return false
					end
				end
			end
		end
		if distSq(x, z, 58, -62) < 12 * 12 then
			return false -- 金の卵が出る場所の真上
		end
		for _, obstacle in ipairs(obstacles) do -- 木・岩・壁・飾りの中
			local avoid = obstacle.r + 4.5
			if distSq(x, z, obstacle.x, obstacle.z) < avoid * avoid then
				return false
			end
		end
		for index, other in ipairs(V12.PITS) do -- 他の穴と重ならない
			if index ~= selfIndex
				and distSq(x, z, other.x, other.z) < 40 * 40 then
				return false
			end
		end
		for _, player in ipairs(Players:GetPlayers()) do
			local character = player.Character
			local root = character
				and character:FindFirstChild("HumanoidRootPart")
			if root and distSq(x, z, root.Position.X, root.Position.Z)
				< 16 * 16 then
				return false -- 夜明けに足元へ湧いて即落ち、を防ぐ
			end
		end
		return true
	end
	-- 意地悪な候補を1つ作る。index=6はアルファベット側。
	local function pitCandidate(index)
		local band = PIT_BANDS[index]
		local function inBand(x)
			return band and x >= band[1] - 30 and x <= band[2] + 30
		end
		local roll = math.random(1, 100)
		if roll <= 35 then -- 草むらの中（手がかりが隠れる）
			local spots = {}
			for _, patch in ipairs(grassPatches) do
				local ok = (index == 6 and patch.zoneIndex >= 9)
					or (index < 6 and patch.zoneIndex <= 8
						and inBand(patch.x))
				if ok then
					table.insert(spots, patch)
				end
			end
			if #spots > 0 then
				local patch = spots[math.random(#spots)]
				local angle = math.random() * math.pi * 2
				local dist = math.random() * 6
				return patch.x + math.cos(angle) * dist,
					patch.z + math.sin(angle) * dist
			end
		elseif roll <= 70 then -- 通る場所の手前（門・橋・隙間）
			local spots = {}
			if index == 6 then
				-- 境目の壁の隙間（x=789〜821、z=-275）の南北
				for _, side in ipairs({ -1, 1 }) do
					table.insert(spots, { 805 + math.random(-6, 6),
						-275 + side * math.random(11, 19) })
				end
				-- 入口から北へ逃げる通路の途中
				table.insert(spots, { math.random(793, 817),
					math.random(-190, -140) })
				-- 狭い隙間の壁（アルファベット側）の手前
				for zoneIndex = 9, 10 do
					local zone = ZONES[zoneIndex]
					local gapZ = zone.z
						+ zoneLayouts[zoneIndex].gapZ
					for _, side in ipairs({ -1, 1 }) do
						table.insert(spots,
							{ zone.x - 22 + side * math.random(9, 15),
								gapZ + math.random(-4, 4) })
					end
				end
			else
				for _, gateX in ipairs(GATE_XS) do -- 門の近く
					for _, side in ipairs({ -1, 1 }) do
						local x = gateX + side * math.random(12, 24)
						if inBand(x) then
							table.insert(spots,
								{ x, math.random(-16, 16) })
						end
					end
				end
				for _, river in ipairs(RIVERS) do -- 橋のたもと
					for _, bridgeZ in ipairs(river.bridges) do
						for _, side in ipairs({ -1, 1 }) do
							local x = (side < 0)
								and river.x1 - math.random(8, 14)
								or river.x2 + math.random(8, 14)
							if inBand(x) then
								table.insert(spots, { x,
									bridgeZ + math.random(-4, 4) })
							end
						end
					end
				end
				for zoneIndex = 1, 8 do -- 狭い隙間の壁の手前
					local zone = ZONES[zoneIndex]
					local gapZ = zoneLayouts[zoneIndex].gapZ
					for _, side in ipairs({ -1, 1 }) do
						local x = zone.x - 22
							+ side * math.random(9, 15)
						if inBand(x) then
							table.insert(spots,
								{ x, gapZ + math.random(-4, 4) })
						end
					end
				end
			end
			if #spots > 0 then
				local spot = spots[math.random(#spots)]
				return spot[1], spot[2]
			end
		elseif roll <= 90 then -- 逃げ道の途中・丘の麓
			if index == 6 then
				-- 巣から北（入口）へ逃げる途中
				local zone = ZONES[math.random(9, 10)]
				return zone.x + math.random(-16, 16),
					zone.z + math.random(26, 48)
			end
			local spots = {}
			for zoneIndex = 1, 8 do
				local zone = ZONES[zoneIndex]
				local x = zone.x - math.random(20, 38)
				if inBand(x) then -- 巣から西へ逃げる途中
					table.insert(spots,
						{ x, math.random(-20, 20) })
				end
			end
			for _, hill in ipairs(hills) do
				if hill.zoneIndex <= 8 then
					local x = hill.x - hill.r - math.random(8, 14)
					if inBand(x) then -- 丘の西の麓（坂道の下）
						table.insert(spots,
							{ x, hill.z + math.random(-5, 5) })
					end
				end
			end
			if #spots > 0 then
				local spot = spots[math.random(#spots)]
				return spot[1], spot[2]
			end
		end
		-- ふつうの野原（残り10%と、候補が作れなかったとき）
		if index == 6 then
			return math.random(-5, 185), math.random(-440, -140)
		end
		return math.random(band[1], band[2]), math.random(-92, 92)
	end
	local function movePitClue(pit)
		if pit.disc then
			pit.disc.CFrame = CFrame.new(pit.x, 0.08, pit.z)
				* CFrame.Angles(0, 0, math.rad(90))
			local pitTheme = themeOf(pit.x, pit.z)
			pit.disc.Color = pitTheme.ground:Lerp(Color3.new(0, 0, 0), 0.05)
			pit.disc.Material = pitTheme.material
		end
		if pit.pebbles then
			for i, pebble in ipairs(pit.pebbles) do
				local angle = (i / #pit.pebbles) * math.pi * 2
					+ math.random() * 0.6 - 0.3
				local dist = 5.2 + math.random() * 1.2
				pebble.Position = Vector3.new(
					pit.x + math.cos(angle) * dist, 0.25,
					pit.z + math.sin(angle) * dist)
			end
		end
	end
	function V12.relocatePits()
		for index, pit in ipairs(V12.PITS) do
			for _ = 1, 300 do
				local x, z = pitCandidate(index)
				-- 前の場所から25以上離れた所だけ採用（毎回変わる）
				if distSq(x, z, pit.x, pit.z) >= 25 * 25
					and pitSpotClear(x, z, index) then
					pit.x, pit.z = x, z
					break
				end
			end
			movePitClue(pit)
		end
	end
	-- サーバー開始時の配置（木や飾りを散らす前なので、そちらが穴を避ける）
	V12.relocatePits()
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

-- 既存の自動生成木は ServerStorage.Assets の木へ統一したため生成停止（v14_asset）
--[[
scatter(140, function(x, z) -- 木（幹はぶつかる、葉はぶつからない）
	table.insert(obstacles, { x = x, z = z, r = 1.4 })
	local trunkHeight = rng:NextNumber(5, 8)
	local theme = themeOf(x)
	makePart("TreeTrunk", Vector3.new(1.6, trunkHeight, 1.6),
		Vector3.new(x, trunkHeight / 2, z), theme.trunk, world)
	local leaves = Instance.new("Part")
	leaves.Name = "TreeLeaves"
	leaves.Shape = Enum.PartType.Ball
	local size = rng:NextNumber(6, 10)
	leaves.Size = Vector3.new(size, size, size)
	leaves.Position = Vector3.new(x, trunkHeight + size / 3, z)
	leaves.Color = theme.leaf:Lerp(Color3.fromRGB(255, 255, 255),
		rng:NextNumber(0, 0.18))
	leaves.Anchored = true
	leaves.CanCollide = false
	leaves.Parent = world
end)
]]

-- 不要装飾のため一時停止（v14_asset）
--[[
scatter(60, function(x, z) -- 岩（ぶつかる。隠れる・回り込む駆け引き用）
	table.insert(obstacles, { x = x, z = z, r = 3.6 })
	local rock = Instance.new("Part")
	rock.Name = "Rock"
	rock.Shape = Enum.PartType.Ball
	local size = rng:NextNumber(4, 8)
	rock.Size = Vector3.new(size, size * 0.8, size)
	rock.Position = Vector3.new(x, size * 0.3, z)
	rock.Color = themeOf(x).rock:Lerp(Color3.fromRGB(255, 255, 255),
		rng:NextNumber(0, 0.15))
	rock.Anchored = true
	rock.Parent = world
end)
]]

-- 不要装飾のため一時停止（v14_asset: Flower）
--[[
scatter(180, function(x, z) -- 花（飾り）
	local flower = Instance.new("Part")
	flower.Name = "Flower"
	flower.Shape = Enum.PartType.Ball
	flower.Size = Vector3.new(0.9, 0.9, 0.9)
	flower.Position = Vector3.new(x, 0.6, z)
	local theme = themeOf(x)
	if theme.flowers then
		flower.Color = Color3.fromHSV(rng:NextNumber(), 0.7, 1)
	else
		-- 砂漠の乾いた草、雪の氷の粒、海の貝、火山の火の粉、最果ての星屑
		flower.Color = theme.accent:Lerp(Color3.fromRGB(255, 255, 255),
			rng:NextNumber(0, 0.3))
	end
	flower.Anchored = true
	flower.CanCollide = false
	flower.Parent = world
end)
]]

-- 不要装飾のため一時停止（v14_asset: Mountain / Cloud）
--[[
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
]]

-- 落とし穴の手がかり（注意すれば分かる程度）。
-- 周囲より少し茶色く沈んだ円と、縁に転がる小石。穴そのものは見えない。
do
	local pitRng = Random.new(20261228)
	for _, pit in ipairs(V12.PITS) do
		local disc = Instance.new("Part")
		local pitTheme = themeOf(pit.x, pit.z)
		disc.Name = "PitClue"
		disc.Shape = Enum.PartType.Cylinder
		disc.Size = Vector3.new(0.3, 11, 11)
		disc.CFrame = CFrame.new(pit.x, 0.08, pit.z)
			* CFrame.Angles(0, 0, math.rad(90))
		disc.Color = pitTheme.ground:Lerp(Color3.new(0, 0, 0), 0.05)
		disc.Material = pitTheme.material
		pit.disc = disc -- 夜明けの移動で一緒に動かす
		pit.pebbles = {}
		disc.Transparency = 0.45
		disc.Anchored = true
		disc.CanCollide = false
		disc.CanTouch = false
		disc.CanQuery = false
		disc.CastShadow = false
		disc.Parent = world
		-- v14_asset: 周囲の丸い小石（PitPebble）は削除し、地面の色に限りなく近づける
	end
end

-- 距離の看板（安全地帯まであと何メートルか）
for x = 100, 1200, 100 do
	local sign = makePart("DistanceSign", Vector3.new(1, 8, 1),
		Vector3.new(x, 4, 102), Color3.fromRGB(139, 69, 19), world)
end

-- 草むら（固定配置）と狭い隙間の壁（固定の逃げ道）
-- 草むらに入ると守り手が見失う。壁の隙間はプレイヤーだけ通れる。
do
	local grassRng = Random.new(777)
	for _, patch in ipairs(grassPatches) do
		local theme = V12.THEMES[patch.zoneIndex or 1]
		local base = makePart("GrassPatch", Vector3.new(20, 0.3, 20),
			Vector3.new(patch.x, 0.15, patch.z),
			theme.grassBase, world)
		base.CanCollide = false
		base.Shape = Enum.PartType.Cylinder
		base.CFrame = CFrame.new(patch.x, 0.15, patch.z)
			* CFrame.Angles(0, 0, math.rad(90))
		for _ = 1, 46 do
			local angle = grassRng:NextNumber(0, math.pi * 2)
			local dist = grassRng:NextNumber(0, 8.5)
			local blade = Instance.new("WedgePart")
			blade.Name = "TallGrass"
			local h = grassRng:NextNumber(5.5, 8)
			blade.Size = Vector3.new(1.1, h, 2.2)
			blade.Position = Vector3.new(
				patch.x + math.cos(angle) * dist, h / 2,
				patch.z + math.sin(angle) * dist)
			blade.CFrame = CFrame.new(blade.Position)
				* CFrame.Angles(0, grassRng:NextNumber(0, math.pi), 0)
			blade.Color = theme.blade:Lerp(Color3.fromRGB(255, 255, 255),
				grassRng:NextNumber(0, 0.2))
			if patch.zoneIndex == 8 then
				blade.Material = Enum.Material.Neon -- 最果ての光る草
			end
			blade.Anchored = true
			blade.CanCollide = false
			blade.Parent = world
		end
	end
	for zoneIndex, zone in ipairs(ZONES) do
		local layout = zoneLayouts[zoneIndex]
		local zoneZ = zone.z or 0
		local wStyles = {
			[1] = { mat = Enum.Material.Cobblestone, col = Color3.fromRGB(112, 118, 96), cap = Color3.fromRGB(92, 108, 78) },
			[2] = { mat = Enum.Material.Rock,        col = Color3.fromRGB(88, 96, 78),   cap = Color3.fromRGB(68, 86, 62) },
			[3] = { mat = Enum.Material.Sandstone,   col = Color3.fromRGB(196, 178, 136),cap = Color3.fromRGB(170, 152, 112) },
			[4] = { mat = Enum.Material.Sandstone,   col = Color3.fromRGB(184, 140, 88), cap = Color3.fromRGB(156, 114, 68) },
			[5] = { mat = Enum.Material.Slate,       col = Color3.fromRGB(82, 84, 92),   cap = Color3.fromRGB(64, 66, 74) },
			[6] = { mat = Enum.Material.Snow,        col = Color3.fromRGB(214, 224, 236),cap = Color3.fromRGB(176, 206, 228) },
			[7] = { mat = Enum.Material.Basalt,      col = Color3.fromRGB(64, 48, 44),   cap = Color3.fromRGB(92, 54, 42) },
			[8] = { mat = Enum.Material.Slate,       col = Color3.fromRGB(86, 72, 122),  cap = Color3.fromRGB(66, 54, 98) },
		}
		local ws = wStyles[zoneIndex] or { mat = Enum.Material.Cobblestone, col = Color3.fromRGB(132, 126, 118), cap = Color3.fromRGB(108, 102, 94) }
		if zoneIndex >= 9 then
			-- 横エリア（アルファベット/カタカナ）は入口を向くように壁を90度回転（東西方向）
			local wallZ = zoneZ + ((zoneIndex == 11) and -22 or 22)
			local gapX = zone.x + layout.gapZ
			local segments = {
				{ x1 = math.max(zone.x - 98, gapX - 42), x2 = gapX - 2.25 },
				{ x1 = gapX + 2.25, x2 = math.min(zone.x + 98, gapX + 42) },
			}
			table.insert(walls, {
				axis = "z", wallZ = wallZ, gapX = gapX, gapHalf = 2.25,
				xMin = segments[1].x1, xMax = segments[2].x2,
				segments = segments,
			})
			for _, seg in ipairs(segments) do
				local length = seg.x2 - seg.x1
				if length > 4 then
					local wallPart = makePart("NarrowWall",
						Vector3.new(length, V12.WALL_HEIGHT + 1, 2.2),
						Vector3.new((seg.x1 + seg.x2) / 2, (V12.WALL_HEIGHT - 1) / 2, wallZ),
						ws.col, world)
					wallPart.Material = ws.mat
					local capPart = makePart("NarrowWallCap", Vector3.new(length, 0.8, 3),
						Vector3.new((seg.x1 + seg.x2) / 2, V12.WALL_HEIGHT + 0.4, wallZ),
						ws.cap, world)
					capPart.Material = ws.mat
					for x = seg.x1 + 2, seg.x2 - 2, 4 do
						table.insert(obstacles, { x = x, z = wallZ, r = 2.2 })
					end
				end
			end
			for _, side in ipairs({ -1, 1 }) do
				local climbX = gapX + side * V12.CLIMB_OFFSET
				local vine = Instance.new("TrussPart")
				vine.Name = "WallVine"
				vine.Size = Vector3.new(3.2, V12.WALL_HEIGHT + 1, 2.6)
				vine.Position = Vector3.new(climbX, (V12.WALL_HEIGHT + 1) / 2, wallZ)
				vine.Color = Color3.fromRGB(105, 82, 52)
				vine.Material = Enum.Material.Wood
				vine.Anchored = true
				vine.Parent = world
			end
			for _, side in ipairs({ -1, 1 }) do
				local stone = Instance.new("Part")
				stone.Name = "GapStone"
				stone.Shape = Enum.PartType.Ball
				stone.Size = Vector3.new(2.4, 2.4, 2.4)
				stone.Position = Vector3.new(gapX + side * 3.4, 1, wallZ)
				stone.Color = Color3.fromRGB(240, 230, 200)
				stone.Anchored = true
				stone.Parent = world
			end
		else
			local wallX = zone.x - 22
			local gapZ = zoneZ + layout.gapZ
			-- 隙間（幅4.5）を残して南北に壁。守り手は体が大きくて通れない
			local segments = {
				{ z1 = math.max(zoneZ - 104, gapZ - 42), z2 = gapZ - 2.25 },
				{ z1 = gapZ + 2.25, z2 = math.min(zoneZ + 104, gapZ + 42) },
			}
			-- 守り手の回り込み経路用に、壁の範囲と隙間位置を登録しておく
			table.insert(walls, {
				x = wallX, gapZ = gapZ, gapHalf = 2.25,
				zMin = segments[1].z1, zMax = segments[2].z2,
				segments = segments,
			})
			for _, seg in ipairs(segments) do
				local length = seg.z2 - seg.z1
				if length > 4 then
					-- 高さ14: 走りながらのジャンプ（自動ジャンプ含む）では
					-- 飛び越えられない。近くの小さい丘（高さ5）から跳んでも届かない
					-- v14_asset: 周囲の地形に合う素材・色に調整（浮いて見えないように）
					local wallPart = makePart("NarrowWall",
						Vector3.new(2.2, V12.WALL_HEIGHT + 1, length),
						Vector3.new(wallX, (V12.WALL_HEIGHT - 1) / 2,
							(seg.z1 + seg.z2) / 2),
						ws.col, world)
					wallPart.Material = ws.mat
					-- 笠石（少し張り出した天端。登り切ったときの足場にもなる）
					local capPart = makePart("NarrowWallCap", Vector3.new(3, 0.8, length),
						Vector3.new(wallX, V12.WALL_HEIGHT + 0.4,
							(seg.z1 + seg.z2) / 2),
						ws.cap, world)
					capPart.Material = ws.mat
					for z = seg.z1 + 2, seg.z2 - 2, 4 do
						table.insert(obstacles, { x = wallX, z = z, r = 2.2 })
					end
				end
			end
			-- ツタ: 隙間から離れた2か所だけ登れる（TrussPart）。
			-- 登るのは遅く、運搬中でも登れるが守り手に追いつかれる危険がある。
			-- 守り手は登れないので、今まで通り壁の端を回り込む。
			for _, side in ipairs({ -1, 1 }) do
				local climbZ = gapZ + side * V12.CLIMB_OFFSET
				local vine = Instance.new("TrussPart")
				vine.Name = "WallVine"
				vine.Size = Vector3.new(2.6, V12.WALL_HEIGHT + 1, 3.2)
				vine.Position = Vector3.new(wallX,
					(V12.WALL_HEIGHT + 1) / 2, climbZ)
				vine.Color = Color3.fromRGB(105, 82, 52)
				vine.Material = Enum.Material.Wood
				vine.Anchored = true
				vine.Parent = world
				-- 不要装飾のため一時停止（v14_asset: WallVineLeaf ※登れるツタ本体 WallVine は維持）
				--[[
				-- 葉っぱ（飾り。ぶつからない）
				for i, leafY in ipairs({ 2, 5, 8, 11, 13.5 }) do
					local leaf = Instance.new("Part")
					leaf.Name = "WallVineLeaf"
					leaf.Shape = Enum.PartType.Ball
					local leafSize = 2 + (i % 3) * 0.4
					leaf.Size = Vector3.new(leafSize, leafSize * 0.8, leafSize)
					leaf.Position = Vector3.new(
						wallX + ((i % 2 == 0) and 1.5 or -1.5), leafY,
						climbZ + ((i % 3) - 1) * 1.3)
					leaf.Color = Color3.fromRGB(52, 140 + i * 8, 62)
					leaf.Anchored = true
					leaf.CanCollide = false
					leaf.CanTouch = false
					leaf.CanQuery = false
					leaf.Parent = world
				end
				]]
			end
			-- 隙間の目印に小さな石を2つ
			for _, side in ipairs({ -1, 1 }) do
				local stone = Instance.new("Part")
				stone.Name = "GapStone"
				stone.Shape = Enum.PartType.Ball
				stone.Size = Vector3.new(2.4, 2.4, 2.4)
				stone.Position = Vector3.new(wallX, 1, gapZ + side * 3.4)
				stone.Color = Color3.fromRGB(240, 230, 200)
				stone.Anchored = true
				stone.Parent = world
			end
		end
	end
end

-- 丘（起伏）。3段の段丘＋坂道2本。登って飛び降りる、裏に回って撒く。
-- 守り手は障害物としてではなく地形として登ってくる（登りは遅い）。
-- Hill / HillRamp の自動生成を停止（AssetHill へ移行済み）
if false then
	local function shade(color, factor)
		return Color3.new(
			math.min(1, color.R * factor),
			math.min(1, color.G * factor),
			math.min(1, color.B * factor))
	end
	local function makeRamp(hill, outward, color)
		-- てっぺんの縁から麓の外まで下る坂道（板）
		local topDist = hill.rTop - 1
		local bottomDist = hill.r + 6
		local run = bottomDist - topDist
		local length = math.sqrt(run * run + hill.h * hill.h)
		local centerDist = (topDist + bottomDist) / 2
		local center = Vector3.new(
			hill.x + outward.X * centerDist, hill.h / 2,
			hill.z + outward.Z * centerDist)
		local xAxis = (outward * run - Vector3.new(0, hill.h, 0)).Unit
		local zAxis = Vector3.new(-outward.Z, 0, outward.X)
		local yAxis = zAxis:Cross(xAxis).Unit
		local ramp = Instance.new("Part")
		ramp.Name = "HillRamp"
		ramp.Size = Vector3.new(length, 1, 9)
		ramp.CFrame = CFrame.fromMatrix(center, xAxis, yAxis, zAxis)
		ramp.Color = shade(color, 1.08)
		applyStudLook(ramp) -- 地面と柄を揃える（色は丘の方が明るいまま）
		ramp.Anchored = true
		ramp.TopSurface = Enum.SurfaceType.Smooth
		ramp.BottomSurface = Enum.SurfaceType.Smooth
		ramp.Parent = world
	end
	for _, hill in ipairs(hills) do
		local baseColor = V12.THEMES[hill.zoneIndex].hill
		local tiers = {
			{ r = hill.r, h = hill.h / 3, factor = 0.82 },
			{ r = hill.rMid, h = hill.h * 2 / 3, factor = 0.94 },
			{ r = hill.rTop, h = hill.h, factor = 1.06 },
		}
		for _, tier in ipairs(tiers) do
			local part = Instance.new("Part")
			part.Name = "Hill"
			part.Shape = Enum.PartType.Cylinder
			part.Size = Vector3.new(tier.h, tier.r * 2, tier.r * 2)
			part.CFrame = CFrame.new(hill.x, tier.h / 2, hill.z)
				* CFrame.Angles(0, 0, math.rad(90))
			part.Color = shade(baseColor, tier.factor)
			applyStudLook(part)
			part.Anchored = true
			part.TopSurface = Enum.SurfaceType.Smooth
			part.BottomSurface = Enum.SurfaceType.Smooth
			part.Parent = world
		end
		-- 不要装飾のため一時停止（v14_asset: HillFlower）
		--[[
		-- てっぺんに小さな花を散らす（目印）
		for i = 1, 6 do
			local angle = math.rad(i * 60 + hill.zoneIndex * 20)
			local dist = hill.rTop * 0.65
			local flower = Instance.new("Part")
			flower.Name = "HillFlower"
			flower.Shape = Enum.PartType.Ball
			flower.Size = Vector3.new(0.9, 0.9, 0.9)
			flower.Position = Vector3.new(
				hill.x + math.cos(angle) * dist, hill.h + 0.5,
				hill.z + math.sin(angle) * dist)
			local theme = V12.THEMES[hill.zoneIndex]
			if theme.flowers then
				flower.Color = Color3.fromHSV(
					(hill.zoneIndex * 0.13 + i * 0.07) % 1, 0.65, 1)
			else
				flower.Color = theme.accent
			end
			flower.Anchored = true
			flower.CanCollide = false
			flower.Parent = world
		end
		]]
		-- 坂道は西（逃げる方向）と、エリアごとに南北交互
		local flip = (hill.zoneIndex % 2 == 0) and -1 or 1
		makeRamp(hill, Vector3.new(-1, 0, 0), baseColor)
		makeRamp(hill, Vector3.new(0, 0, flip), baseColor)
	end
end

-- 取り込んだアセットの木（ImportedAssets）は ServerStorage.Assets の木へ統一したため、
-- 旧木の障害物登録を停止（v14_asset）。
--[[
do
	for _, pos in ipairs({
		{ 240, -96 }, { 390, 96 }, { 540, -96 }, { 690, 96 },
		{ 840, -96 }, { 990, 96 }, { 1140, -96 },
	}) do
		table.insert(obstacles, { x = pos[1], z = pos[2], r = 2.5 })
	end
end
]]

-- ===== エリアごとの飾り（テーマ小物）=====
-- サボテン・雪だるま・サンゴ・光る結晶など。配置は固定シードで決め、
-- 巣・草むら・丘・落とし穴・川・壁・門・石碑を避ける。
-- ぶつかるものは守り手の障害物にも登録する。
do
	local function prop(name, shape, size, position, color, collide)
		local part = Instance.new("Part")
		part.Name = name
		if shape then
			part.Shape = shape
		end
		part.Size = size
		part.Position = position
		part.Color = color
		part.Anchored = true
		part.CanCollide = collide == true
		part.CanTouch = false
		part.CanQuery = false
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = world
		return part
	end
	local function ball(name, size, position, color, collide)
		return prop(name, Enum.PartType.Ball, size, position, color, collide)
	end
	local function post(name, height, diameter, position, color, collide)
		-- 縦の円柱（幹・サボテン・サンゴの枝など）
		local part = prop(name, Enum.PartType.Cylinder,
			Vector3.new(height, diameter, diameter), position, color, collide)
		part.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
		return part
	end
	local function wedge(name, size, position, color, collide, rotY)
		local part = Instance.new("WedgePart")
		part.Name = name
		part.Size = size
		part.CFrame = CFrame.new(position)
			* CFrame.Angles(0, rotY or 0, 0)
		part.Color = color
		part.Anchored = true
		part.CanCollide = collide == true
		part.CanTouch = false
		part.CanQuery = false
		part.Parent = world
		return part
	end
	-- 置いてよい場所か（ルートと大事なものを塞がない）
	local function clearSpot(zoneIndex, x, z, margin)
		local theme = V12.THEMES[zoneIndex]
		if x < theme.x1 + 9 or x > theme.x2 - 9
			or z < -92 or z > 92 then
			return false
		end
		if nearNest(x, z, margin) or nearRiver(x) then
			return false
		end
		local wallX = ZONES[zoneIndex].x - 22
		if math.abs(x - wallX) < 8 then
			return false
		end
		-- 石碑（門の手前 z=14）
		local stoneX = theme.x2 - 14
		if zoneIndex == 3 then
			stoneX = theme.x2 - 34
		end
		local dx, dz = x - stoneX, z - 14
		if dx * dx + dz * dz < 100 then
			return false
		end
		return true
	end
	local function place(zoneIndex, count, margin, makeOne)
		local theme = V12.THEMES[zoneIndex]
		local decorRng = Random.new(20261229 + zoneIndex * 131)
		local placed, attempts = 0, 0
		while placed < count and attempts < count * 40 do
			attempts = attempts + 1
			local x = decorRng:NextNumber(theme.x1 + 10, theme.x2 - 10)
			local z = decorRng:NextNumber(-90, 90)
			if clearSpot(zoneIndex, x, z, margin) then
				makeOne(x, z, decorRng)
				placed = placed + 1
			end
		end
	end
	local function solid(x, z, r)
		table.insert(obstacles, { x = x, z = z, r = r })
	end

	-- 1 草原: 茂みと花の集まり
	-- 不要装飾のため一時停止（v14_asset: Bush）
	--[[
	place(1, 5, 15, function(x, z, r)
		local size = r:NextNumber(3.5, 5)
		ball("Bush", Vector3.new(size, size * 0.75, size),
			Vector3.new(x, size * 0.32, z),
			Color3.fromRGB(52, 150, 62), true)
		solid(x, z, size * 0.45)
	end)
	]]
	-- 不要装飾のため一時停止（v14_asset）
	--[[
	place(1, 7, 13, function(x, z, r)
		for i = 1, 4 do
			ball("FlowerCluster", Vector3.new(0.9, 0.9, 0.9),
				Vector3.new(x + r:NextNumber(-2, 2), 0.55,
					z + r:NextNumber(-2, 2)),
				Color3.fromHSV(r:NextNumber(), 0.65, 1), false)
		end
	end)
	]]

	-- 2 森林: 木を多めに・倒木・きのこ
	-- 既存の森林の木は ServerStorage.Assets の木へ統一したため生成停止（v14_asset）
	--[[
	place(2, 14, 14, function(x, z, r)
		local height = r:NextNumber(7, 11)
		post("ForestTrunk", height, 1.9, Vector3.new(x, height / 2, z),
			Color3.fromRGB(96, 64, 38), true)
		for i = 1, 3 do
			local size = r:NextNumber(6, 9.5)
			ball("ForestLeaves", Vector3.new(size, size * 0.85, size),
				Vector3.new(x + r:NextNumber(-2, 2),
					height + size * 0.28 + (i - 1) * 1.6,
					z + r:NextNumber(-2, 2)),
				Color3.fromRGB(34, 122, 52):Lerp(
					Color3.fromRGB(80, 170, 80), r:NextNumber()),
				false)
		end
		solid(x, z, 1.8)
	end)
	]]
	place(2, 4, 14, function(x, z, r)
		local log = prop("FallenLog", Enum.PartType.Cylinder,
			Vector3.new(r:NextNumber(7, 10), 1.8, 1.8),
			Vector3.new(x, 0.9, z), Color3.fromRGB(110, 76, 46), true)
		log.CFrame = CFrame.new(log.Position)
			* CFrame.Angles(0, r:NextNumber(0, math.pi), math.rad(90))
		solid(x, z, 2.4)
	end)
	-- 不要装飾のため一時停止（v14_asset）
	--[[
	place(2, 8, 12, function(x, z, r)
		post("MushroomStem", 1.1, 0.7, Vector3.new(x, 0.55, z),
			Color3.fromRGB(245, 238, 220), false)
		ball("MushroomCap", Vector3.new(1.9, 1, 1.9),
			Vector3.new(x, 1.25, z),
			Color3.fromRGB(220, 70, 60):Lerp(
				Color3.fromRGB(255, 170, 90), r:NextNumber()), false)
	end)
	]]

	-- 3 海岸: ヤシの木・貝殻・ヒトデ
	-- 既存のヤシの木は ServerStorage.Assets の木へ統一したため生成停止（v14_asset）
	--[[
	place(3, 5, 15, function(x, z, r)
		local height = r:NextNumber(9, 12)
		local lean = r:NextNumber(-1.6, 1.6)
		local trunk = post("PalmTrunk", height, 1.3,
			Vector3.new(x, height / 2, z),
			Color3.fromRGB(160, 122, 78), true)
		trunk.CFrame = CFrame.new(x, height / 2, z)
			* CFrame.Angles(0, 0, math.rad(90) + lean * 0.06)
		for i = 1, 5 do
			local angle = i / 5 * math.pi * 2
			local leaf = ball("PalmLeaf", Vector3.new(6.5, 1.1, 2.4),
				Vector3.new(x + lean + math.cos(angle) * 2.6,
					height + 0.6, z + math.sin(angle) * 2.6),
				Color3.fromRGB(56, 176, 104), false)
			leaf.CFrame = CFrame.new(leaf.Position)
				* CFrame.Angles(0, -angle, math.rad(-14))
		end
		solid(x, z, 1.4)
	end)
	]]
	place(3, 9, 12, function(x, z, r)
		ball("Shell", Vector3.new(1.5, 0.6, 1.2),
			Vector3.new(x, 0.3, z),
			Color3.fromRGB(255, 224, 210):Lerp(
				Color3.fromRGB(255, 170, 180), r:NextNumber()), false)
	end)
	place(3, 4, 12, function(x, z, r)
		ball("Starfish", Vector3.new(2.4, 0.5, 2.4),
			Vector3.new(x, 0.28, z),
			Color3.fromRGB(255, 150, 80), false)
	end)

	-- 4 砂漠: サボテン・砂の小山・白い骨
	place(4, 7, 15, function(x, z, r)
		local height = r:NextNumber(5.5, 8)
		local green = Color3.fromRGB(64, 158, 84)
		post("Cactus", height, 1.7,
			Vector3.new(x, height / 2, z), green, true)
		ball("CactusTop", Vector3.new(1.7, 1.7, 1.7),
			Vector3.new(x, height, z), green, false)
		for _, side in ipairs({ -1, 1 }) do
			local armY = height * r:NextNumber(0.45, 0.65)
			post("CactusArm", 2.2, 1,
				Vector3.new(x + side * 1.5, armY + 0.8, z), green, false)
			local elbow = prop("CactusElbow", Enum.PartType.Cylinder,
				Vector3.new(1.8, 1, 1),
				Vector3.new(x + side * 0.9, armY, z), green, false)
			elbow.CFrame = CFrame.new(elbow.Position)
				* CFrame.Angles(math.rad(90), 0, 0)
		end
		solid(x, z, 1.6)
	end)
	place(4, 5, 14, function(x, z, r)
		local size = r:NextNumber(9, 14)
		ball("Dune", Vector3.new(size, size * 0.22, size * 0.7),
			Vector3.new(x, 0.1, z),
			Color3.fromRGB(240, 196, 120), false)
	end)
	place(4, 3, 13, function(x, z, r)
		for i = 1, 3 do
			local bone = prop("Bone", Enum.PartType.Cylinder,
				Vector3.new(3.2, 0.55, 0.55),
				Vector3.new(x + (i - 2) * 1.1, 0.35, z),
				Color3.fromRGB(245, 240, 228), false)
			bone.CFrame = CFrame.new(bone.Position)
				* CFrame.Angles(0, r:NextNumber(0, 3), math.rad(90))
		end
	end)

	-- 5 洞窟: 岩のアーチ・鍾乳石風の岩・光る結晶・光るきのこ
	-- （暗くしすぎない。地面は暗めの灰色で、結晶の光で見分けられる）
	place(5, 3, 17, function(x, z, r)
		local rockColor = Color3.fromRGB(96, 92, 104)
		local height = r:NextNumber(8, 10)
		for _, side in ipairs({ -1, 1 }) do
			prop("CaveArchPillar", nil, Vector3.new(3, height, 3),
				Vector3.new(x, height / 2, z + side * 5.5),
				rockColor, true)
			solid(x, z + side * 5.5, 2.4)
		end
		prop("CaveArchTop", nil, Vector3.new(3.6, 2.6, 15),
			Vector3.new(x, height + 1.2, z), rockColor, false)
		-- アーチから垂れる鍾乳石風
		for i = 1, 3 do
			local length = r:NextNumber(2, 3.6)
			local spike = wedge("Stalactite",
				Vector3.new(1.1, length, 1.1),
				Vector3.new(x, height - length / 2 + 0.4,
					z + (i - 2) * 3.4),
				Color3.fromRGB(150, 146, 160), false, 0)
			spike.CFrame = CFrame.new(spike.Position)
				* CFrame.Angles(math.pi, 0, 0)
		end
	end)
	place(5, 7, 14, function(x, z, r)
		local height = r:NextNumber(3.5, 6.5)
		wedge("Stalagmite", Vector3.new(2.2, height, 2.2),
			Vector3.new(x, height / 2, z),
			Color3.fromRGB(128, 124, 140), true,
			r:NextNumber(0, math.pi))
		solid(x, z, 1.7)
	end)
	place(5, 6, 14, function(x, z, r)
		for i = 1, 3 do
			local height = r:NextNumber(2, 4)
			local crystal = wedge("CaveCrystal",
				Vector3.new(1.2, height, 1.2),
				Vector3.new(x + r:NextNumber(-1.4, 1.4), height / 2,
					z + r:NextNumber(-1.4, 1.4)),
				Color3.fromRGB(130, 225, 255), i == 1,
				r:NextNumber(0, math.pi))
			crystal.Material = Enum.Material.Neon
			crystal.Transparency = 0.15
		end
		solid(x, z, 1.5)
	end)
	-- 不要装飾のため一時停止（v14_asset）
	--[[
	place(5, 7, 12, function(x, z, r)
		post("GlowMushroomStem", 1, 0.6, Vector3.new(x, 0.5, z),
			Color3.fromRGB(230, 240, 240), false)
		local cap = ball("GlowMushroomCap", Vector3.new(1.8, 0.95, 1.8),
			Vector3.new(x, 1.15, z),
			Color3.fromRGB(110, 235, 220), false)
		cap.Material = Enum.Material.Neon
	end)
	]]

	-- 6 雪: 雪だるま・氷の塊・雪の木
	place(6, 4, 15, function(x, z, r)
		local white = Color3.fromRGB(252, 253, 255)
		ball("SnowmanBody", Vector3.new(3.4, 3, 3.4),
			Vector3.new(x, 1.4, z), white, true)
		ball("SnowmanHead", Vector3.new(2.2, 2, 2.2),
			Vector3.new(x, 3.9, z), white, false)
		local nose = wedge("SnowmanNose", Vector3.new(0.5, 0.5, 1.4),
			Vector3.new(x, 3.9, z + 1.4),
			Color3.fromRGB(255, 140, 50), false, 0)
		nose.CanCollide = false
		solid(x, z, 1.9)
	end)
	-- 不要装飾のため一時停止（v14_asset）
	--[[
	place(6, 6, 14, function(x, z, r)
		local size = r:NextNumber(2.6, 4.2)
		local ice = prop("IceBlock", nil,
			Vector3.new(size, size * 0.8, size),
			Vector3.new(x, size * 0.38, z),
			Color3.fromRGB(170, 225, 250), true)
		ice.Material = Enum.Material.Ice
		ice.Transparency = 0.3
		solid(x, z, size * 0.5)
	end)
	]]
	-- 既存の雪の木は ServerStorage.Assets の木へ統一したため生成停止（v14_asset）
	--[[
	place(6, 4, 15, function(x, z, r)
		post("SnowTreeTrunk", 4, 1.2, Vector3.new(x, 2, z),
			Color3.fromRGB(96, 66, 44), true)
		ball("SnowTreeTop", Vector3.new(6, 5, 6),
			Vector3.new(x, 6.4, z),
			Color3.fromRGB(226, 242, 250), false)
		solid(x, z, 1.4)
	end)
	]]

	-- 7 火山: 黒い岩・溶岩のひび
	place(7, 6, 15, function(x, z, r)
		local size = r:NextNumber(4.5, 7.5)
		ball("Obsidian", Vector3.new(size, size * 0.85, size),
			Vector3.new(x, size * 0.3, z),
			Color3.fromRGB(52, 44, 50), true)
		solid(x, z, size * 0.48)
	end)
	place(7, 9, 12, function(x, z, r)
		local crack = prop("LavaCrack", nil,
			Vector3.new(r:NextNumber(6, 11), 0.25, 0.9),
			Vector3.new(x, 0.16, z),
			Color3.fromRGB(255, 110, 35), false)
		crack.Material = Enum.Material.Neon
		crack.CFrame = CFrame.new(crack.Position)
			* CFrame.Angles(0, r:NextNumber(0, math.pi), 0)
		crack.CastShadow = false
	end)

	-- 8 最果て: 光る結晶・浮かぶ岩・星屑・霧
	place(8, 7, 15, function(x, z, r)
		local color = Color3.fromRGB(120, 230, 255):Lerp(
			Color3.fromRGB(255, 130, 255), r:NextNumber())
		for i = 1, 3 do
			local height = r:NextNumber(3.4, 6.4)
			local crystal = wedge("Crystal",
				Vector3.new(1.5, height, 1.5),
				Vector3.new(x + r:NextNumber(-1.6, 1.6), height / 2,
					z + r:NextNumber(-1.6, 1.6)),
				color, i == 1, r:NextNumber(0, math.pi))
			crystal.Material = Enum.Material.Neon
			crystal.Transparency = 0.15
		end
		solid(x, z, 1.8)
	end)
	-- 不要装飾のため一時停止（v14_asset: FloatingRock）
	--[[
	place(8, 6, 13, function(x, z, r)
		local size = r:NextNumber(3, 5.5)
		local rock = ball("FloatingRock",
			Vector3.new(size, size * 0.75, size),
			Vector3.new(x, r:NextNumber(9, 16), z),
			Color3.fromRGB(104, 88, 146), false)
		rock.CastShadow = false
	end)
	]]
	place(8, 18, 11, function(x, z, r)
		local star = prop("StarDust", Enum.PartType.Cylinder,
			Vector3.new(0.18, 1.1, 1.1), Vector3.new(x, 0.14, z),
			Color3.fromRGB(200, 230, 255), false)
		star.CFrame = CFrame.new(star.Position)
			* CFrame.Angles(0, 0, math.rad(90))
		star.Material = Enum.Material.Neon
		star.CastShadow = false
	end)
	place(8, 5, 16, function(x, z, r)
		local mist = prop("Mist", nil,
			Vector3.new(r:NextNumber(24, 34), 0.6, r:NextNumber(14, 20)),
			Vector3.new(x, r:NextNumber(2.2, 3.4), z),
			Color3.fromRGB(190, 170, 255), false)
		mist.Transparency = 0.84
		mist.CastShadow = false
	end)
	-- 9 アルファベット: 文字ブロックは撤去し、メインエリアのアセット（木・丘）へ統一（v14_asset）
	--[[
	do
		local letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
		for i = 1, 26 do
			local angle = (i / 26) * math.pi * 2
			local centerZ = (i <= 20) and -200 or -365
			local x = 90 + math.cos(angle) * 88
			local z = centerZ + math.sin(angle) * 62
			if nearNest(x, z, 14) then
				x = 90 + math.cos(angle) * 74
				z = centerZ + math.sin(angle) * 50
			end
			local block = prop("LetterBlock", nil, Vector3.new(6, 6, 6),
				Vector3.new(x, 3, z),
				Color3.fromHSV((i * 0.618) % 1, 0.55, 1), true)
			block.CFrame = CFrame.new(x, 3, z)
				* CFrame.Angles(0, -angle + math.pi / 2, 0)
			local gui = Instance.new("SurfaceGui")
			gui.Face = Enum.NormalId.Front
			gui.Parent = block
			local label = Instance.new("TextLabel")
			label.Size = UDim2.new(1, 0, 1, 0)
			label.BackgroundTransparency = 1
			label.Font = Enum.Font.SourceSansBold
			label.TextScaled = true
			label.TextColor3 = Color3.fromRGB(255, 255, 255)
			label.Text = string.sub(letters, i, i)
			label.Parent = gui
			solid(x, z, 4.2)
		end
	end
	]]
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
-- v12: 拡張の続きは西へ列を足す（石板の壁も一緒に西へ下がる）
for _, col in ipairs({ -1, -2 }) do
	for _, row in ipairs({ 2, 3, 1, 4, 0, 5 }) do
		table.insert(SLOT_ORDER, { row = row, col = col })
	end
end
-- 広さごとの床（深さ・幅と中心のずれ）
local EXPAND_FLOOR = {
	{ depth = 20, zOffset = 0, width = 36, xOffset = 0 },
	{ depth = 26, zOffset = -3.25, width = 36, xOffset = 0 },
	{ depth = 32, zOffset = 0, width = 36, xOffset = 0 },
	{ depth = 44, zOffset = 0, width = 36, xOffset = 0 },
	{ depth = 44, zOffset = 0, width = 43, xOffset = -3.5 },
	{ depth = 44, zOffset = 0, width = 50, xOffset = -7 },
}

-- スロット番号と階の対応: 1〜36=1階、37〜48=二階、49〜60=三階。
-- セーブは文字の並び順だけを保存するので、読み込み時に
-- 1階→二階→三階の順で詰め直され、配置が保たれる。
function V12.floorOfSlot(index)
	if index > 36 + V12.FLOOR_SLOTS then
		return 3
	elseif index > 36 then
		return 2
	end
	return 1
end

-- 置ける文字の総数（1階の拡張分＋二階・三階の分）
function V12.slotCapacity(state)
	local total = EXPAND_SLOTS[(state and state.expand or 0) + 1]
	if state and state.secondFloor then
		total = total + V12.FLOOR_SLOTS
	end
	if state and state.thirdFloor then
		total = total + V12.FLOOR_SLOTS
	end
	return total
end

local function slotPosition(base, index)
	if index <= 36 then
		local cell = SLOT_ORDER[index]
		return base.center + Vector3.new(-2 - 10.5 + cell.col * 7, 1.25,
			-16.25 + cell.row * 6.5)
	end
	-- 二階・三階: 4列×3行。南側の列（階段のレーン z=-20.5）には
	-- 置かず、階段と重ならない。南の行から順に並ぶ。
	local localIndex = index - 36
	local floor = 2
	if localIndex > V12.FLOOR_SLOTS then
		localIndex = localIndex - V12.FLOOR_SLOTS
		floor = 3
	end
	local col = (localIndex - 1) % 4
	local row = math.floor((localIndex - 1) / 4)
	-- 床の上面は二階9.5・三階18.3。台座（厚さ0.5）の中心を置く
	local padY = floor == 2 and 9.75 or 18.55
	return base.center + Vector3.new(-12.5 + col * 7, padY,
		-3.25 + row * 6.5)
end

local function activateSlots(base, count)
	-- count は1階の枠数。二階・三階の枠は所有者の状態で決まる
	-- （退出・リセット時は所有者なし／状態初期化済みで消える）。
	local state = base.owner and playerState[base.owner]
	for index = 1, 36 + V12.FLOOR_SLOTS * 2 do
		local slot = base.slots[index]
		local floor = V12.floorOfSlot(index)
		local active = (floor == 1 and index <= count)
			or (floor == 2 and state and state.secondFloor == true)
			or (floor == 3 and state and state.thirdFloor == true)
		if active and not slot.pad then
			slot.pad = makePart("Slot", Vector3.new(6, 0.5, 6),
				slotPosition(base, index), Color3.fromRGB(255, 255, 255),
				base.model)
			slot.active = true
		elseif not active and slot.pad then
			slot.pad:Destroy()
			slot.pad = nil
			slot.active = false
		end
	end
end

local function applyExpansionVisual(base, expandLevel)
	local floorDef = EXPAND_FLOOR[expandLevel + 1]
	base.floor.Size = Vector3.new(floorDef.width, 1, floorDef.depth)
	base.floor.Position = base.center
		+ Vector3.new(floorDef.xOffset, 0.5, floorDef.zOffset)
	activateSlots(base, EXPAND_SLOTS[expandLevel + 1])
end

-- 石板の壁の西位置（スロット拡張で西へ下がる）
local function tabletWallX(state)
	local expand = state and state.expand or 0
	-- 西の外壁（x=-80）とワープゲートを塞がないよう十分な余白（最大拡張時でも約13.5スタッド）を残す（基地中心 x=-48）
	return math.max(-18.5, -17 - 1.5 * math.max(0, expand - 3))
end
local function tabletCap(state)
	return V12.WALL_CAPS[(state and state.wallLevel or 0) + 1]
end

-- お店で買えるもの
local SHOP_DEFS = {
	{ kind = "shoe", icon = "👟", name = "くつアップグレード",
		desc = "足が速くなる（Lvごとに速さ+2）" },
	{ kind = "leg", icon = "🦵", name = "あしレベルアップ",
		desc = "足そのものが速くなる（Lvごとに速さ+1、最大Lv5）。くつ・訓練と重なる" },
	{ kind = "carry", icon = "🎒", name = "かばんレベルアップ",
		desc = "同時に運べる卵が増える（最大5個）。複数運ぶと守り手も増えて少し遅くなり、捕まれば全部落とす" },
	{ kind = "expand", icon = "🏠", name = "基地を広げる",
		desc = "置ける文字が増える" },
	{ kind = "machine", icon = "🏃", name = "マシンLvアップ",
		desc = "鍛える効率アップ" },
	{ kind = "omamori", icon = "🧧", name = "おまもり",
		desc = "ほしい文字が出やすくなる" },
	{ kind = "hint", icon = "💡", name = "ヒント",
		desc = "次の門の合言葉と図鑑のヒントが詳しくなる（門を開けるとゼロに戻って、門ごとに買い直し）" },
	{ kind = "wall", icon = "🪨", name = "石板の壁を広げる",
		desc = "飾れる石板が増える" },
	{ kind = "second", icon = "🏠", name = "二階建て",
		desc = "基地に二階が建って、文字を12個多く置ける（四字熟語・ことわざ初完成で無料／※今持っている文字・石板はすべて消費、図鑑は残る）" },
	{ kind = "third", icon = "🏯", name = "三階建て",
		desc = "二階の上に三階が建って、文字をさらに12個置ける（※今持っている文字・石板はすべて消費、図鑑は残る）" },
	{ kind = "dragon", icon = "🐉", name = "金の龍像",
		desc = "基地に置く金の像。段階で豪華に" },
	{ kind = "bell", icon = "🔔", name = "黄金の空を呼ぶ鈴",
		desc = "使うと黄金の空になる（消耗品）" },
	{ kind = "flute", icon = "🎵", name = "守り手が眠る笛",
		desc = "近くの守り手が少し眠る（消耗品）" },
	{ kind = "radar", icon = "📡", name = "文字レーダー",
		desc = "合言葉の素材の巣が光る（消耗品）" },
	{ kind = "firework", icon = "🎆", name = "花火",
		desc = "打ち上げると120秒、幸運アップでレアが出やすい（消耗品）" },
	{ kind = "gild", icon = "✨", name = "金文字チケット",
		desc = "組み合わせ台で文字・石板を金色に（収入1.5倍）" },
	{ kind = "headlight", icon = "🔦", name = "ヘッドライト",
		desc = "買い切り。夜になると自動でついて、進む方向だけを少し照らす。夜は守り手が強いけどレアが出やすい" },
	{ kind = "hlrange", icon = "🔦", name = "ヘッドライト・距離",
		desc = "" },
	{ kind = "hlangle", icon = "🔦", name = "ヘッドライト・範囲",
		desc = "" },
	{ kind = "hlreset", icon = "🔦", name = "ヘッドライト・振り直し",
		desc = "" },
	{ kind = "gacha", icon = "🎰", name = "ガチャ",
		desc = "景品一覧と確率は下のとおり（ハズレなし）" },
	{ kind = "gacha10", icon = "🎰", name = "ガチャ10連",
		desc = "10回まわす。レア以上が1つ確定。景品と確率は1回と同じ" },
}

-- カテゴリを全件発見しているか（記念碑の購入条件）
local function categoryComplete(state, kind)
	if not state then
		return false
	end
	local total, foundCount = 0, 0
	for _, entry in ipairs(COMBOS) do
		if entry.kind == kind then
			total = total + 1
			if state.discovered[entry.id] then
				foundCount = foundCount + 1
			end
		end
	end
	return total > 0 and foundCount >= total
end

-- 動的な品目（屋根色・記念碑）も含めた品目定義を返す
local function shopItemDef(kind, state)
	for _, def in ipairs(SHOP_DEFS) do
		if def.kind == kind then
			return def
		end
	end
	local roofIndex = type(kind) == "string"
		and tonumber(string.match(kind, "^roof_(%d+)$")) or nil
	if roofIndex and V12.ROOF_COLORS[roofIndex] then
		return { kind = kind, icon = "🏠",
			name = "屋根と旗「" .. V12.ROOF_COLORS[roofIndex].name .. "」",
			desc = "屋根と旗の色を変える" }
	end
	local accId = type(kind) == "string"
		and string.match(kind, "^acc_(%w+)$") or nil
	if accId and V12.ACCESSORIES[accId] then
		local def = V12.ACCESSORIES[accId]
		return { kind = kind, icon = def.icon,
			name = def.name .. "（速さ+" .. def.bonus .. "）",
			desc = "ガチャのアクセサリー。体につけると少し速くなる" }
	end
	local wrenchZone = type(kind) == "string"
		and tonumber(string.match(kind, "^wrench_(%d+)$")) or nil
	if wrenchZone and ZONES[wrenchZone] then
		return { kind = kind, icon = "🔧",
			name = V12.wrenchName(wrenchZone),
			desc = ZONES[wrenchZone].name
				.. "エリアの文字で合成した言葉を分解できる工具（"
				.. V12.WRENCH_USES .. "回使える）" }
	end
	local monumentKind = type(kind) == "string"
		and tonumber(string.match(kind, "^monument_(%d+)$")) or nil
	if monumentKind and CATEGORY_COMPLETE[monumentKind] then
		return { kind = kind, icon = "🏆",
			name = CATEGORY_COMPLETE[monumentKind].name .. "の記念碑",
			desc = "コンプリートの記念に基地へ建てる" }
	end
	return nil
end

local function shopPrice(kind, state)
	if kind == "shoe" then
		local level = state and state.shoe or 0
		return SHOE_PRICES[level + 1] -- 最大Lv6で打ち止め
	elseif kind == "leg" then
		local level = state and state.legLevel or 0
		return V12.LEG_PRICES[level + 1] -- 最大Lv5で打ち止め
	elseif kind == "carry" then
		local level = state and state.carryLevel or 0
		return V12.CARRY_PRICES[level + 1] -- 最大Lv4（5個）で打ち止め
	elseif kind == "expand" then
		local level = state and state.expand or 0
		return EXPAND_PRICES[level + 1]
	elseif kind == "omamori" then
		local level = state and state.omamori or 0
		return OMAMORI_PRICES[level + 1]
	elseif kind == "hint" then
		local level = state and state.hint or 0
		return HINT_PRICES[level + 1]
	elseif kind == "wall" then
		local level = state and state.wallLevel or 0
		return V12.WALL_PRICES[level + 1]
	elseif kind == "second" then
		if not state or state.secondFloor then
			return nil -- 既に二階建て（熟語・ことわざ完成でもなる）
		end
		return V12.SECOND_FLOOR_PRICE
	elseif kind == "third" then
		if not state or state.thirdFloor or not state.secondFloor then
			return nil -- 二階建てが先。買ったら打ち止め
		end
		return V12.THIRD_FLOOR_PRICE
	elseif kind == "headlight" then
		if not state or state.headlight then
			return nil -- 買い切り（持っていたら打ち止め）
		end
		return V12.HEADLIGHT_PRICE
	elseif kind == "hlrange" or kind == "hlangle" then
		if not state or not state.headlight then
			return nil
		end
		local total = (state.headlightRange or 0)
			+ (state.headlightAngle or 0)
		return V12.HEADLIGHT_MOD_PRICES[total + 1] -- 合計10回まで
	elseif kind == "hlreset" then
		if not state or not state.headlight
			or ((state.headlightRange or 0)
				+ (state.headlightAngle or 0)) == 0 then
			return nil
		end
		return V12.HEADLIGHT_RESET_PRICE
	elseif kind == "dragon" then
		local level = state and state.dragonLevel or 0
		return V12.DRAGON_PRICES[level + 1]
	elseif kind == "gacha" then
		return V12.GACHA_PRICE
	elseif kind == "gacha10" then
		return V12.GACHA10_PRICE
	elseif string.match(kind, "^acc_") then
		local accId = string.match(kind, "^acc_(%w+)$")
		if state and state.accessories and state.accessories[accId] then
			return 0 -- 持っているアクセサリーは無料でつけ替え
		end
		return nil
	elseif V12.ITEM_PRICES[kind] then
		local count = state and state.items and state.items[kind] or 0
		if count >= V12.ITEM_MAX then
			return nil
		end
		return V12.ITEM_PRICES[kind]
	elseif string.match(kind, "^roof_") then
		local index = tonumber(string.match(kind, "^roof_(%d+)$"))
		if not index or not V12.ROOF_COLORS[index] then
			return nil
		end
		if state and state.roofOwned and state.roofOwned[index] then
			return 0 -- 持っている色は無料で付け替え
		end
		return V12.ROOF_COLORS[index].price
	elseif string.match(kind, "^wrench_") then
		local wrenchZone = tonumber(string.match(kind, "^wrench_(%d+)$"))
		if not wrenchZone or not V12.WRENCH_PRICES[wrenchZone] then
			return nil
		end
		-- 消耗品なので、残りがあっても買い足せる（回数が増える）
		return V12.WRENCH_PRICES[wrenchZone]
	elseif string.match(kind, "^monument_") then
		local monumentKind = tonumber(string.match(kind, "^monument_(%d+)$"))
		if not monumentKind or not CATEGORY_COMPLETE[monumentKind]
			or not categoryComplete(state, monumentKind)
			or (state and state.monuments and state.monuments[monumentKind]) then
			return nil
		end
		return CATEGORY_COMPLETE[monumentKind].bonus * V12.MONUMENT_PRICE_MULT
	else
		local level = state and state.machine or 1
		return MACHINE_PRICES[level]
	end
end

-- マシンのグレードで見た目も変える（琴美の要望 2026-12-28）。
-- 購入直後・再入場（セーブ読み込み）・リセット・退室のたびに
-- updateMachineLabels が呼ばれるので、ここで色と飾りを合わせる。
-- 部品はサーバー側にあるので、他のプレイヤーからもグレード通りに見える。
local function updateMachineLabels(base)
	local state = base.owner and playerState[base.owner]
	local machineLevel = state and state.machine or 1
	local treadmill = base.treadmill
	if not treadmill then
		return
	end
	local trainPts = state and state.training or 0
	local tLv = trainingLevelOf(trainPts)
	local cap = speedCapOf(trainPts)
	local curSpeed = BASE_WALKSPEED
	if state then
		curSpeed = math.min(cap, getEffectiveBaseSpeed() + tLv * SPEED_PER_LEVEL + (state.shoe or 0) * 2 + (state.legLevel or 0))
	end
	local mult = MACHINE_MULT[machineLevel] or 1
	local progressLine = "上限 MAX！"
	if tLv < MAX_TRAINING_LEVEL then
		local nextReq = TRAINING_CUMULATIVE[tLv + 2]
		local remain = math.max(0, math.ceil(nextReq - trainPts))
		local remainSec = math.ceil(remain / mult)
		progressLine = "次まで あと" .. remain .. "点（約" .. remainSec .. "秒）"
	end
	local lines = {
		"上限解放マシン Lv" .. machineLevel .. "（効率" .. mult .. "倍）",
		"上限Lv" .. tLv .. " / 速さ " .. curSpeed .. "（上限" .. cap .. "）",
		progressLine,
		"",
		"【ほかのプレイヤー】",
	}
	local othersCount = 0
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= base.owner and othersCount < 5 then
			local oState = playerState[other]
			if oState then
				local oLv = trainingLevelOf(oState.training or 0)
				local oCap = speedCapOf(oState.training or 0)
				local oSpeed = math.min(oCap, getEffectiveBaseSpeed() + oLv * SPEED_PER_LEVEL + (oState.shoe or 0) * 2 + (oState.legLevel or 0))
				local oZukan = 0
				if oState.discovered then
					for _ in pairs(oState.discovered) do oZukan += 1 end
				end
				table.insert(lines, other.DisplayName .. "：速さ" .. oSpeed .. " / 図鑑" .. oZukan)
				othersCount += 1
			end
		end
	end
	if othersCount == 0 then
		table.insert(lines, "今はあなただけ！")
	end
	treadmill.monitorText.Text = table.concat(lines, "\n")
	-- グレードごとの色: Lv1灰色+赤 / Lv2青 / Lv3緑 / Lv4紫 / Lv5金 / Lv6白金 / Lv7虹色っぽい赤紫
	local styles = {
		{ frame = Color3.fromRGB(50, 50, 65),
			rail = Color3.fromRGB(90, 90, 110),
			console = Color3.fromRGB(60, 60, 80),
			screen = Color3.fromRGB(40, 200, 220),
			motor = Color3.fromRGB(200, 80, 80),
			stripe = Color3.fromRGB(240, 240, 240),
			accent = Color3.fromRGB(240, 240, 240) },
		{ frame = Color3.fromRGB(35, 70, 150),
			rail = Color3.fromRGB(80, 150, 255),
			console = Color3.fromRGB(30, 60, 130),
			screen = Color3.fromRGB(120, 220, 255),
			motor = Color3.fromRGB(50, 120, 230),
			stripe = Color3.fromRGB(170, 220, 255),
			accent = Color3.fromRGB(120, 200, 255) },
		{ frame = Color3.fromRGB(25, 110, 80),
			rail = Color3.fromRGB(60, 220, 160),
			console = Color3.fromRGB(20, 90, 70),
			screen = Color3.fromRGB(120, 255, 170),
			motor = Color3.fromRGB(30, 180, 110),
			stripe = Color3.fromRGB(180, 255, 210),
			accent = Color3.fromRGB(80, 255, 170) },
		{ frame = Color3.fromRGB(90, 40, 150),
			rail = Color3.fromRGB(200, 110, 255),
			console = Color3.fromRGB(70, 30, 120),
			screen = Color3.fromRGB(255, 150, 255),
			motor = Color3.fromRGB(160, 70, 230),
			stripe = Color3.fromRGB(255, 190, 255),
			accent = Color3.fromRGB(230, 130, 255) },
		{ frame = Color3.fromRGB(190, 140, 30),
			rail = Color3.fromRGB(255, 205, 60),
			console = Color3.fromRGB(170, 120, 25),
			screen = Color3.fromRGB(255, 230, 130),
			motor = Color3.fromRGB(230, 170, 40),
			stripe = Color3.fromRGB(255, 220, 90),
			accent = Color3.fromRGB(255, 215, 70) },
		{ frame = Color3.fromRGB(210, 220, 235),
			rail = Color3.fromRGB(240, 250, 255),
			console = Color3.fromRGB(170, 190, 215),
			screen = Color3.fromRGB(160, 255, 255),
			motor = Color3.fromRGB(120, 220, 255),
			stripe = Color3.fromRGB(255, 255, 255),
			accent = Color3.fromRGB(140, 240, 255) },
		{ frame = Color3.fromRGB(120, 30, 90),
			rail = Color3.fromRGB(255, 90, 200),
			console = Color3.fromRGB(90, 20, 110),
			screen = Color3.fromRGB(255, 240, 120),
			motor = Color3.fromRGB(255, 70, 90),
			stripe = Color3.fromRGB(255, 200, 90),
			accent = Color3.fromRGB(255, 120, 230) },
	}
	local style = styles[math.clamp(machineLevel, 1, #styles)]
	treadmill.frame.Color = style.frame
	treadmill.console.Color = style.console
	treadmill.screen.Color = style.screen
	treadmill.motorCover.Color = style.motor
	for _, part in ipairs(treadmill.rails) do
		part.Color = style.rail
	end
	if treadmill.mechFrameParts then
		for _, part in ipairs(treadmill.mechFrameParts) do
			part.Color = style.frame
		end
	end
	if treadmill.mechRailParts then
		for _, part in ipairs(treadmill.mechRailParts) do
			part.Color = style.rail
		end
	end
	-- モニター両脇のフィンライトは Lv2 から
	if treadmill.finLights then
		for _, fLight in ipairs(treadmill.finLights) do
			fLight.Color = style.accent
			fLight.Transparency = machineLevel >= 2 and 0 or 1
		end
	end
	-- ベルトのラインは Lv4 から光る
	for _, stripe in ipairs(treadmill.stripes) do
		stripe.Color = style.stripe
		stripe.Material = machineLevel >= 4
			and Enum.Material.Neon or Enum.Material.Plastic
	end
	-- ベルト両脇の光るライン・支柱サイドライトは Lv3 から
	for _, edge in ipairs(treadmill.edgeStrips) do
		edge.Color = style.accent
		edge.Transparency = machineLevel >= 3 and 0 or 1
	end
	if treadmill.pillarLights then
		for _, pLight in ipairs(treadmill.pillarLights) do
			pLight.Color = style.accent
			pLight.Transparency = machineLevel >= 3 and 0 or 1
		end
	end
	-- 手すりのランプ: Lv2 で前の2個、Lv3 から4個全部
	local lampCount = machineLevel >= 3 and 4
		or (machineLevel == 2 and 2 or 0)
	for index, lamp in ipairs(treadmill.lamps) do
		lamp.Color = style.accent
		lamp.Transparency = index <= lampCount and 0 or 1
	end
	-- Lv4 から: アンテナ2本とマシン全体の光
	if treadmill.antennas then
		for _, ant in ipairs(treadmill.antennas) do
			ant.Color = style.rail
			ant.Transparency = machineLevel >= 4 and 0 or 1
		end
		for _, tip in ipairs(treadmill.antennaTips) do
			tip.Color = style.accent
			tip.Transparency = machineLevel >= 4 and 0 or 1
		end
	end
	treadmill.light.Color = style.accent
	treadmill.light.Brightness = machineLevel >= 7 and 3.2
		or (machineLevel >= 6 and 2.6 or (machineLevel >= 5 and 2 or 1.2))
	treadmill.light.Enabled = machineLevel >= 4
	-- Lv5 から: 王冠オーブ・星屑・サイドウイング
	for _, orb in ipairs(treadmill.crownOrbs) do
		orb.Color = style.accent
		orb.Transparency = machineLevel >= 5 and 0 or 1
	end
	if treadmill.wings then
		for _, wing in ipairs(treadmill.wings) do
			wing.Color = style.rail
			wing.Transparency = machineLevel >= 5 and 0 or 1
		end
		for _, wLight in ipairs(treadmill.wingLights) do
			wLight.Color = style.accent
			wLight.Transparency = machineLevel >= 5 and 0 or 1
		end
	end
	-- Lv6 から: 背面のリアエネルギーフレーム
	if treadmill.backRings then
		for _, ring in ipairs(treadmill.backRings) do
			ring.Color = style.accent
			ring.Transparency = machineLevel >= 6 and 0 or 1
		end
	end
	treadmill.sparkles.SparkleColor = style.accent
	treadmill.sparkles.Enabled = machineLevel >= 5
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
	for index = 1, 36 + V12.FLOOR_SLOTS * 2 do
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
			REM.openBench:FireClient(player)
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
	local frame = makePart("Frame", Vector3.new(13.5, 0.8, 7),
		beltCenter + Vector3.new(0, 0.4, 0), Color3.fromRGB(50, 50, 65),
		treadmillModel)
	frame.Material = Enum.Material.DiamondPlate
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
	-- 手すり（左右のバーと前の柱・金属質感）
	local rails = {}
	for _, side in ipairs({ -1, 1 }) do
		local rail = makePart("Handrail",
			Vector3.new(10, 0.4, 0.4),
			Vector3.new(-6, 3.8, center.Z + side * 3.1),
			Color3.fromRGB(90, 90, 110), treadmillModel)
		rail.Material = Enum.Material.Metal
		table.insert(rails, rail)
		local post = makePart("Post",
			Vector3.new(0.5, 3.4, 0.5),
			Vector3.new(-1.2, 2.2, center.Z + side * 3.1),
			Color3.fromRGB(90, 90, 110), treadmillModel)
		post.Material = Enum.Material.Metal
		table.insert(rails, post)
	end
	-- モニターの支柱・台座（画面を左右のバー・ランプより上に持ち上げる）
	local mechFrameParts = {}
	local mechRailParts = {}
	local standBase = makePart("StandBasePlate", Vector3.new(2.2, 0.45, 7.4),
		Vector3.new(0.2, 1.825, center.Z), Color3.fromRGB(50, 50, 65),
		treadmillModel)
	standBase.Material = Enum.Material.DiamondPlate
	table.insert(mechFrameParts, standBase)
	local pillarLights = {}
	for _, side in ipairs({ -1, 1 }) do
		local pillar = makePart("StandPillar", Vector3.new(0.75, 2.8, 0.75),
			Vector3.new(0.2, 3.45, center.Z + side * 2.8),
			Color3.fromRGB(90, 90, 110), treadmillModel)
		pillar.Material = Enum.Material.Metal
		table.insert(mechRailParts, pillar)
		local pLight = makePart("PillarLight", Vector3.new(0.18, 2.2, 0.24),
			Vector3.new(-0.22, 3.45, center.Z + side * 2.8),
			Color3.fromRGB(255, 255, 255), treadmillModel)
		pLight.Material = Enum.Material.Neon
		pLight.CanCollide = false
		pLight.Transparency = 1
		table.insert(pillarLights, pLight)
	end
	local standCross = makePart("StandCrossBar", Vector3.new(0.5, 0.45, 6.0),
		Vector3.new(0.2, 3.6, center.Z), Color3.fromRGB(60, 60, 80),
		treadmillModel)
	standCross.Material = Enum.Material.Metal
	table.insert(mechFrameParts, standCross)
	local standBracket = makePart("StandBracket", Vector3.new(1.2, 0.45, 8.8),
		Vector3.new(0.2, 4.9, center.Z), Color3.fromRGB(50, 50, 65),
		treadmillModel)
	standBracket.Material = Enum.Material.DiamondPlate
	table.insert(mechFrameParts, standBracket)
	-- モニター（東側、バーより上に配置して全行がはっきり見える）
	local console = makePart("Console", Vector3.new(1.4, 6.2, 10.6),
		Vector3.new(0.2, 8.2, center.Z), Color3.fromRGB(60, 60, 80),
		treadmillModel)
	console.Material = Enum.Material.Metal
	local screen = makePart("Screen", Vector3.new(0.3, 5.4, 9.8),
		Vector3.new(-0.6, 8.2, center.Z), Color3.fromRGB(40, 200, 220),
		treadmillModel)
	screen.Material = Enum.Material.Neon
	-- モニター外枠（メカっぽいベゼル装飾）
	for _, bSpec in ipairs({
		{ size = Vector3.new(0.42, 0.42, 10.7), pos = Vector3.new(-0.62, 11.12, center.Z) },
		{ size = Vector3.new(0.42, 0.42, 10.7), pos = Vector3.new(-0.62, 5.28, center.Z) },
		{ size = Vector3.new(0.42, 6.26, 0.42), pos = Vector3.new(-0.62, 8.2, center.Z - 5.14) },
		{ size = Vector3.new(0.42, 6.26, 0.42), pos = Vector3.new(-0.62, 8.2, center.Z + 5.14) },
	}) do
		local bezel = makePart("MonitorBezel", bSpec.size, bSpec.pos,
			Color3.fromRGB(90, 90, 110), treadmillModel)
		bezel.Material = Enum.Material.Metal
		bezel.CanCollide = false
		table.insert(mechRailParts, bezel)
	end
	local surface = Instance.new("SurfaceGui")
	surface.Face = Enum.NormalId.Left -- 西向き（走る人から見える）
	surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	surface.CanvasSize = Vector2.new(760, 420)
	surface.Parent = screen
	local monitorText = Instance.new("TextLabel")
	monitorText.Size = UDim2.new(1, 0, 1, 0)
	monitorText.BackgroundTransparency = 1
	monitorText.Font = Enum.Font.SourceSansBold
	monitorText.TextScaled = false
	monitorText.TextSize = 26
	monitorText.TextWrapped = false
	monitorText.TextXAlignment = Enum.TextXAlignment.Left
	monitorText.TextYAlignment = Enum.TextYAlignment.Top
	monitorText.TextColor3 = Color3.fromRGB(10, 40, 60)
	monitorText.Text = "マシン Lv1"
	monitorText.Parent = surface
	local monitorPad = Instance.new("UIPadding")
	monitorPad.PaddingLeft = UDim.new(0, 18)
	monitorPad.PaddingRight = UDim.new(0, 18)
	monitorPad.PaddingTop = UDim.new(0, 14)
	monitorPad.PaddingBottom = UDim.new(0, 14)
	monitorPad.Parent = monitorText
	-- モーターのカバーと左右の排熱ポッド
	local motorCover = makePart("MotorCover", Vector3.new(2.4, 1.4, 6.4),
		Vector3.new(-0.4, 0.9, center.Z), Color3.fromRGB(200, 80, 80),
		treadmillModel)
	motorCover.Material = Enum.Material.Metal
	for _, side in ipairs({ -1, 1 }) do
		local vent = makePart("MotorVent", Vector3.new(1.8, 1.1, 1.2),
			Vector3.new(-0.4, 0.85, center.Z + side * 3.85),
			Color3.fromRGB(50, 50, 65), treadmillModel)
		vent.Material = Enum.Material.DiamondPlate
		table.insert(mechFrameParts, vent)
	end
	-- モニター両脇の冷却フィン（常時表示）＋ Lv2から光るインジケーター
	local finLights = {}
	for _, side in ipairs({ -1, 1 }) do
		for row = 1, 3 do
			local fy = 6.6 + (row - 1) * 1.6
			local fin = makePart("SideFin", Vector3.new(1.0, 0.55, 0.65),
				Vector3.new(0.1, fy, center.Z + side * 5.6),
				Color3.fromRGB(50, 50, 65), treadmillModel)
			fin.Material = Enum.Material.Metal
			fin.CanCollide = false
			table.insert(mechFrameParts, fin)
			local fLight = makePart("FinLight", Vector3.new(0.2, 0.35, 0.2),
				Vector3.new(-0.45, fy, center.Z + side * 5.6),
				Color3.fromRGB(255, 255, 255), treadmillModel)
			fLight.Material = Enum.Material.Neon
			fLight.CanCollide = false
			fLight.Transparency = 1
			table.insert(finLights, fLight)
		end
	end
	-- グレードで出てくる飾り（最初は隠しておき、Lvで段階的に増えてすごくなる）
	local edgeStrips = {}
	for _, side in ipairs({ -1, 1 }) do
		local edge = makePart("BeltEdgeLight",
			Vector3.new(12, 0.18, 0.35),
			Vector3.new(-7, 1.28, center.Z + side * 2.65),
			Color3.fromRGB(255, 255, 255), treadmillModel)
		edge.Material = Enum.Material.Neon
		edge.CanCollide = false
		edge.Transparency = 1
		table.insert(edgeStrips, edge)
	end
	local lamps = {}
	for _, pos in ipairs({
		Vector3.new(-1.2, 4.45, center.Z - 3.1),
		Vector3.new(-1.2, 4.45, center.Z + 3.1),
		Vector3.new(-10.8, 4.45, center.Z - 3.1),
		Vector3.new(-10.8, 4.45, center.Z + 3.1),
	}) do
		local lamp = makePart("GradeLamp",
			Vector3.new(0.75, 0.75, 0.75), pos,
			Color3.fromRGB(255, 255, 255), treadmillModel)
		lamp.Shape = Enum.PartType.Ball
		lamp.Material = Enum.Material.Neon
		lamp.CanCollide = false
		lamp.Transparency = 1
		table.insert(lamps, lamp)
	end
	-- Lv4から: モニター上部のアンテナ2本＋先端ライト
	local antennas = {}
	local antennaTips = {}
	for _, side in ipairs({ -1, 1 }) do
		local ant = makePart("MechaAntenna", Vector3.new(0.28, 2.2, 0.28),
			Vector3.new(0.2, 12.4, center.Z + side * 4.2),
			Color3.fromRGB(90, 90, 110), treadmillModel)
		ant.Material = Enum.Material.Metal
		ant.CanCollide = false
		ant.Transparency = 1
		table.insert(antennas, ant)
		local tip = makePart("AntennaTip", Vector3.new(0.55, 0.55, 0.55),
			Vector3.new(0.2, 13.65, center.Z + side * 4.2),
			Color3.fromRGB(255, 255, 255), treadmillModel)
		tip.Shape = Enum.PartType.Ball
		tip.Material = Enum.Material.Neon
		tip.CanCollide = false
		tip.Transparency = 1
		table.insert(antennaTips, tip)
	end
	-- Lv5から: モニター両脇のサイドウイング／ブースター
	local wings = {}
	local wingLights = {}
	for _, side in ipairs({ -1, 1 }) do
		local wing = makePart("MechaWing", Vector3.new(0.6, 3.8, 1.8),
			Vector3.new(0.55, 8.8, center.Z + side * 6.4),
			Color3.fromRGB(90, 90, 110), treadmillModel)
		wing.Material = Enum.Material.Metal
		wing.CanCollide = false
		wing.Transparency = 1
		table.insert(wings, wing)
		local wLight = makePart("WingLight", Vector3.new(0.25, 3.0, 0.25),
			Vector3.new(0.15, 8.8, center.Z + side * 7.2),
			Color3.fromRGB(255, 255, 255), treadmillModel)
		wLight.Material = Enum.Material.Neon
		wLight.CanCollide = false
		wLight.Transparency = 1
		table.insert(wingLights, wLight)
	end
	-- Lv6から: モニター背面のリアエネルギーフレーム
	local backRings = {}
	for _, bSpec in ipairs({
		{ size = Vector3.new(0.35, 0.45, 11.4), pos = Vector3.new(1.05, 11.6, center.Z) },
		{ size = Vector3.new(0.35, 0.45, 11.4), pos = Vector3.new(1.05, 4.9, center.Z) },
		{ size = Vector3.new(0.35, 7.1, 0.45), pos = Vector3.new(1.05, 8.25, center.Z - 5.5) },
		{ size = Vector3.new(0.35, 7.1, 0.45), pos = Vector3.new(1.05, 8.25, center.Z + 5.5) },
	}) do
		local ring = makePart("BackEnergyBar", bSpec.size, bSpec.pos,
			Color3.fromRGB(255, 255, 255), treadmillModel)
		ring.Material = Enum.Material.Neon
		ring.CanCollide = false
		ring.Transparency = 1
		table.insert(backRings, ring)
	end
	local crownOrbs = {}
	for _, spec in ipairs({
		{ offset = -1.8, size = 0.8 }, { offset = 0, size = 1.2 },
		{ offset = 1.8, size = 0.8 },
	}) do
		local orb = makePart("CrownOrb",
			Vector3.new(spec.size, spec.size, spec.size),
			Vector3.new(0.2, 12.1, center.Z + spec.offset),
			Color3.fromRGB(255, 215, 70), treadmillModel)
		orb.Shape = Enum.PartType.Ball
		orb.Material = Enum.Material.Neon
		orb.CanCollide = false
		orb.Transparency = 1
		table.insert(crownOrbs, orb)
	end
	local machineLight = Instance.new("PointLight")
	machineLight.Range = 18
	machineLight.Brightness = 1.2
	machineLight.Enabled = false
	machineLight.Parent = console
	local machineSparkles = Instance.new("Sparkles")
	machineSparkles.SparkleColor = Color3.fromRGB(255, 220, 90)
	machineSparkles.Enabled = false
	machineSparkles.Parent = motorCover

	base.treadmill = {
		model = treadmillModel, belt = belt, stripes = stripes,
		frame = frame, rails = rails, console = console,
		screen = screen, motorCover = motorCover,
		edgeStrips = edgeStrips, lamps = lamps,
		crownOrbs = crownOrbs, light = machineLight,
		sparkles = machineSparkles,
		mechFrameParts = mechFrameParts, mechRailParts = mechRailParts,
		finLights = finLights, pillarLights = pillarLights,
		antennas = antennas, antennaTips = antennaTips,
		wings = wings, wingLights = wingLights, backRings = backRings,
		centerZ = center.Z,
		monitorText = monitorText, runner = nil,
	}
	updateMachineLabels(base)
end


-- ===== 石板の壁・二階/三階・装飾（v10〜v12）=====
local MAX_WORD_CHARS = 64    -- 並べられる文字数の上限
local TABLET_MIN_CHARS = 4   -- v11: 4文字以上は石板、3文字以下は立体の言葉
for _, base in ipairs(bases) do
	-- 基地の西側の石の壁。石板はここに飾られる
	local wall = makePart("TabletWall", Vector3.new(1, 17, 21),
		base.center + Vector3.new(-17, 8.5, 0),
		Color3.fromRGB(140, 140, 150), base.model)
	wall.Material = Enum.Material.Slate
	local wallTop = makePart("TabletWallTop", Vector3.new(1.6, 0.8, 22),
		base.center + Vector3.new(-17, 17.4, 0),
		Color3.fromRGB(110, 110, 120), base.model)
	base.tabletWall = wall
	base.tabletWallTop = wallTop
	base.tabletModel = nil
	base.floorModel = nil
	base.decorModel = nil
end

local function renderTablets(base)
	if base.tabletModel then
		base.tabletModel:Destroy()
		base.tabletModel = nil
	end
	local state = base.owner and playerState[base.owner]
	if not state or not state.tablets or #state.tablets == 0 then
		return
	end
	local model = Instance.new("Model")
	model.Name = "Tablets"
	model.Parent = base.model
	base.tabletModel = model
	local cols = V12.WALL_COLS[(state.wallLevel or 0) + 1]
	local wallX = tabletWallX(state)
	for i, tablet in ipairs(state.tablets) do
		local col = (i - 1) % cols
		local row = math.floor((i - 1) / cols)
		local len = utf8.len(tablet.text) or 1
		-- 長い文章ほど石板が縦に大きくなる（複数行で書かれる）
		local height = math.min(2.5, 1.9 + math.floor((len - 1) / 8) * 0.35)
		-- 石板の行はフロアに合わせて並ぶ（床の板に食い込まない高さ）。
		-- 二階だけなら1階2行＋二階4行、三階まであるなら各階2行ずつ。
		local rowY
		if state.thirdFloor then
			rowY = ({ 2.6, 5.4, 11.2, 14.0, 20.0, 22.8 })[row + 1]
				or 22.8
		elseif state.secondFloor then
			rowY = ({ 2.6, 5.4, 10.8, 12.7, 14.6, 16.4 })[row + 1]
				or 16.4
		else
			rowY = 2.4 + row * 2.7
		end
		local pos = base.center + Vector3.new(wallX + 0.7,
			rowY, (col - (cols - 1) / 2) * 6.8)
		if tablet.gold then
			-- レシピ完成の金枠（暗い石＋金の縁）
			local frame = makePart("TabletFrame",
				Vector3.new(0.5, height + 0.5, 6.6),
				pos + Vector3.new(-0.2, 0, 0),
				Color3.fromRGB(255, 200, 60), model)
			frame.Material = Enum.Material.Neon
			frame.CanCollide = false
		end
		local stone = makePart("Tablet", Vector3.new(0.6, height, 6.1),
			pos, tablet.gilded and Color3.fromRGB(255, 205, 70)
				or Color3.fromRGB(105, 105, 115), model)
		-- 金文字化した石板は石そのものが金（金枠とは見分けがつく）
		stone.Material = tablet.gilded and Enum.Material.Metal
			or Enum.Material.Slate
		stone.CanCollide = false
		local surface = Instance.new("SurfaceGui")
		surface.Face = Enum.NormalId.Right -- 東向き（基地の中から読める）
		surface.Parent = stone
		local text = Instance.new("TextLabel")
		text.Size = UDim2.new(1, -8, 1, -4)
		text.Position = UDim2.new(0, 4, 0, 2)
		text.BackgroundTransparency = 1
		text.Font = Enum.Font.SourceSansBold
		text.TextScaled = true
		text.TextWrapped = true
		text.TextColor3 = tablet.gilded
			and Color3.fromRGB(90, 55, 10)
			or (tablet.gold and Color3.fromRGB(255, 230, 140)
				or Color3.fromRGB(240, 240, 235))
		text.TextStrokeTransparency = 0.4
		text.Text = tablet.text
		text.Parent = surface
	end
end

-- 金の龍像（段階で大きく豪華になる。強さには関係ない）
local DECOR = {}
function DECOR.buildDragonStatue(base, level, model)
	if level <= 0 then
		return
	end
	local scale = ({ 0.8, 1.1, 1.5, 2.0, 2.7, 3.6 })[level] or 1
	local gold = Color3.fromRGB(255, 200, 60)
	local origin = base.center + Vector3.new(24, 0, -13) -- 基地の東側
	local function part(name, size, offset, shape, angles)
		local p = makePart(name, size * scale, origin + offset * scale,
			gold, model)
		p.Material = Enum.Material.Metal
		if shape then
			p.Shape = shape
		end
		if angles then
			p.CFrame = CFrame.new(origin + offset * scale) * angles
		end
		return p
	end
	-- 台座
	local pedestal = makePart("DragonPedestal",
		Vector3.new(5, 1.2, 5) * scale,
		origin + Vector3.new(0, 0.6, 0) * scale,
		Color3.fromRGB(120, 120, 135), model)
	pedestal.Material = Enum.Material.Slate
	-- とぐろを巻く体（輪を重ねる）
	for i = 0, 2 do
		local ring = part("DragonBody",
			Vector3.new(1.4, 3.6 - i * 0.7, 3.6 - i * 0.7),
			Vector3.new(0, 1.9 + i * 1.1, 0),
			Enum.PartType.Cylinder, CFrame.Angles(0, 0, math.rad(90)))
		ring.CanCollide = false
	end
	-- 首と頭
	part("DragonNeck", Vector3.new(1.2, 3.2, 1.2),
		Vector3.new(0.8, 5.6, 0), nil, CFrame.Angles(0, 0, math.rad(-18)))
	part("DragonHead", Vector3.new(2.6, 1.5, 1.6),
		Vector3.new(1.7, 7.3, 0))
	part("DragonSnout", Vector3.new(1.4, 0.9, 1.2),
		Vector3.new(3.2, 7.0, 0))
	for _, side in ipairs({ -1, 1 }) do
		-- 角
		part("DragonHorn", Vector3.new(0.35, 1.8, 0.35),
			Vector3.new(0.9, 8.5, side * 0.55), nil,
			CFrame.Angles(math.rad(side * 20), 0, math.rad(25)))
		-- 目（赤く光る。段階が上がると大きく）
		local eye = part("DragonEye",
			Vector3.new(0.4, 0.4, 0.4) * (1 + level * 0.15),
			Vector3.new(2.4, 7.6, side * 0.85),
			Enum.PartType.Ball)
		eye.Color = Color3.fromRGB(255, 60, 60)
		eye.Material = Enum.Material.Neon
		eye.CanCollide = false
		-- 翼
		local wing = part("DragonWing", Vector3.new(0.3, 3.4, 4.6),
			Vector3.new(-0.9, 6.2, side * 2.6), nil,
			CFrame.Angles(math.rad(side * -32), 0, math.rad(14)))
		wing.CanCollide = false
	end
	-- しっぽ
	part("DragonTail", Vector3.new(3.6, 0.9, 0.9),
		Vector3.new(-2.4, 2.2, 1.8), nil,
		CFrame.Angles(0, math.rad(38), math.rad(10)))
	if level >= 4 then
		-- 龍の玉（光る）
		local orb = part("DragonOrb", Vector3.new(1.6, 1.6, 1.6),
			Vector3.new(3.4, 5.6, 0), Enum.PartType.Ball)
		orb.Color = Color3.fromRGB(255, 240, 170)
		orb.Material = Enum.Material.Neon
		orb.CanCollide = false
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 220, 130)
		light.Range = 22
		light.Brightness = 1.6
		light.Parent = orb
	end
	if level >= 5 then
		-- 後光の輪
		local halo = part("DragonHalo", Vector3.new(0.4, 7.5, 7.5),
			Vector3.new(0.4, 7.6, 0), Enum.PartType.Cylinder,
			CFrame.Angles(0, 0, math.rad(90)))
		halo.Color = Color3.fromRGB(255, 235, 160)
		halo.Material = Enum.Material.Neon
		halo.Transparency = 0.55
		halo.CanCollide = false
	end
	if level >= 6 then
		-- 無量大数の龍像（1垓円）: 二重の後光と浮かぶ玉、星屑
		local halo2 = part("DragonHalo2", Vector3.new(0.35, 10, 10),
			Vector3.new(0.4, 7.6, 0), Enum.PartType.Cylinder,
			CFrame.Angles(0, 0, math.rad(90)))
		halo2.Color = Color3.fromRGB(170, 220, 255)
		halo2.Material = Enum.Material.Neon
		halo2.Transparency = 0.7
		halo2.CanCollide = false
		for i = 0, 5 do
			local angle = math.rad(i * 60)
			local orb = part("DragonFloatOrb",
				Vector3.new(0.9, 0.9, 0.9),
				Vector3.new(math.cos(angle) * 5.5, 6 + (i % 2) * 2.4,
					math.sin(angle) * 5.5),
				Enum.PartType.Ball)
			orb.Color = Color3.fromRGB(255, 240, 170)
			orb.Material = Enum.Material.Neon
			orb.CanCollide = false
		end
		local sparkles = Instance.new("Sparkles")
		sparkles.SparkleColor = Color3.fromRGB(255, 230, 150)
		sparkles.Parent = pedestal
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 220, 130)
		light.Range = 40
		light.Brightness = 2.2
		light.Parent = pedestal
	end
end

-- カテゴリ記念碑（北のはしに一列。絵文字だけの小さな碑）
function DECOR.buildMonuments(base, state, model)
	if not state or not state.monuments then
		return
	end
	local kinds = {}
	for kind in pairs(CATEGORY_COMPLETE) do
		table.insert(kinds, kind)
	end
	table.sort(kinds)
	for position, kind in ipairs(kinds) do
		if state.monuments[kind] then
			local pos = base.center + Vector3.new(
				-15 + (position - 1) * 2.3, 0, 20.5)
			local pillar = makePart("Monument",
				Vector3.new(1.7, 4.2, 1.1), pos + Vector3.new(0, 2.1, 0),
				Color3.fromRGB(150, 150, 165), model)
			pillar.Material = Enum.Material.Slate
			local cap = makePart("MonumentCap",
				Vector3.new(2.1, 0.5, 1.5), pos + Vector3.new(0, 4.45, 0),
				Color3.fromRGB(255, 200, 60), model)
			cap.Material = Enum.Material.Metal
			local emoji = string.match(
				CATEGORY_COMPLETE[kind].name, "^(%S+)") or "🏆"
			makeLabel(pillar, emoji, 3.6, 30, 60)
		end
	end
end

-- 基地の見た目を状態に合わせて作り直す（壁・二階/三階・屋根色・
-- 旗・龍像・記念碑）。所有者がいなければ初期状態に戻す。
-- 二階・三階の形（2026-12-28 達也「3階に行く階段がない」への修正）:
-- 旧・三階への階段は三階の床の真下にあって頭がぶつかり登れなかった。
-- 階段は基地の南側レーン（z=-20.5、1階の文字と重ならない場所）に
-- 一直線で置く。1階の東はしから西へ上がって二階の西の踊り場へ、
-- 二階を東へ歩いて東のバルコニーから、同じレーンの上の階段で
-- 三階の西の踊り場へ上がる。段差は約0.75、幅4.2でスマホでも登りやすい。
-- 二階・三階には文字の台座が各12個並ぶ（slotPosition参照）。
local function applyBaseDecor(base)
	local state = base.owner and playerState[base.owner]
	-- 石板の壁（幅と西位置。三階まであるなら壁も高くなる）
	local cols = V12.WALL_COLS[(state and state.wallLevel or 0) + 1]
	local wallDepth = (cols - 1) * 6.8 + 7.5
	local wallX = tabletWallX(state)
	local wallHeight = (state and state.thirdFloor) and 26 or 17
	base.tabletWall.Size = Vector3.new(1, wallHeight, wallDepth)
	base.tabletWall.Position = base.center
		+ Vector3.new(wallX, wallHeight / 2, 0)
	base.tabletWallTop.Size = Vector3.new(1.6, 0.8, wallDepth + 1)
	base.tabletWallTop.Position = base.center
		+ Vector3.new(wallX, wallHeight + 0.4, 0)
	-- 二階・三階の文字枠を状態に合わせる
	activateSlots(base, EXPAND_SLOTS[(state and state.expand or 0) + 1])
	-- 二階・三階・屋根・旗
	if base.floorModel then
		base.floorModel:Destroy()
		base.floorModel = nil
	end
	local roofColor = Color3.fromRGB(170, 80, 70)
	if state and state.roofColor and V12.ROOF_COLORS[state.roofColor] then
		roofColor = V12.ROOF_COLORS[state.roofColor].color
	end
	local model = Instance.new("Model")
	model.Name = "Floors"
	model.Parent = base.model
	base.floorModel = model
	local color = BASE_COLORS[base.index]
	local wood = Color3.fromRGB(116, 84, 56)
	local stairColor = Color3.fromRGB(132, 98, 66)
	local roofY = 18.4

	-- 床の板（x1〜x2、z1〜z2、上面が yTop）
	local function slab(name, x1, x2, z1, z2, yTop)
		local p = makePart(name, Vector3.new(x2 - x1, 1, z2 - z1),
			base.center + Vector3.new((x1 + x2) / 2, yTop - 0.5,
				(z1 + z2) / 2), color, model)
		p.Material = Enum.Material.WoodPlanks
		return p
	end
	-- 手すり（軸に平行な直線だけ）。yTop は立っている床の上面
	local function rail(x1, z1, x2, z2, yTop)
		local length = math.sqrt((x2 - x1) ^ 2 + (z2 - z1) ^ 2)
		makePart("Rail", Vector3.new(
			math.max(math.abs(x2 - x1), 0.3), 0.3,
			math.max(math.abs(z2 - z1), 0.3)),
			base.center + Vector3.new((x1 + x2) / 2, yTop + 1.5,
				(z1 + z2) / 2), wood, model)
		local posts = math.max(1, math.floor(length / 6))
		for i = 0, posts do
			local t = i / posts
			makePart("RailPost", Vector3.new(0.3, 1.5, 0.3),
				base.center + Vector3.new(x1 + (x2 - x1) * t,
					yTop + 0.75, z1 + (z2 - z1) * t), wood, model)
		end
	end
	-- 南側レーンの階段。東はし（x=11.5）から西へ上がり、
	-- 西の踊り場（x=-7.5より西）へ着く。fromTop は下の床の上面。
	local function buildStairs(name, fromTop, toTop, supports)
		local rise = (toTop - fromTop) / 12
		for i = 1, 12 do
			local top = fromTop + rise * i
			local x = 11.5 - (i - 1) * 1.85
			makePart(name, Vector3.new(2, 0.5, 4.2),
				base.center + Vector3.new(x, top - 0.25, -20.5),
				stairColor, model)
			if supports and (i == 2 or i == 6 or i == 10) then
				-- 南側の支柱（1階の文字の台座 z>=-19.25 と重ならない）
				makePart("StairSupport", Vector3.new(0.6, top, 0.6),
					base.center + Vector3.new(x, top / 2, -22.2),
					wood, model)
			end
		end
		-- 南側の斜め手すりと支柱
		local firstTop = fromTop + rise
		local lastTop = fromTop + rise * 12
		local runLength = 11 * 1.85
		local railLength = math.sqrt(runLength ^ 2
			+ (lastTop - firstTop) ^ 2) + 2
		local handrail = makePart("StairRail",
			Vector3.new(railLength, 0.3, 0.3),
			base.center + Vector3.new(1.325,
				(firstTop + lastTop) / 2 + 1.5, -22.7), wood, model)
		handrail.CFrame = CFrame.new(base.center + Vector3.new(1.325,
			(firstTop + lastTop) / 2 + 1.5, -22.7))
			* CFrame.Angles(0, 0,
				-math.atan((lastTop - firstTop) / runLength))
		for _, i in ipairs({ 1, 4, 7, 10, 12 }) do
			local top = fromTop + rise * i
			makePart("StairRailPost", Vector3.new(0.3, 1.5, 0.3),
				base.center + Vector3.new(11.5 - (i - 1) * 1.85,
					top + 0.75, -22.7), wood, model)
		end
	end
	-- 柱（x, z の位置に、y1 から y2 まで）
	local function pillar(name, x, z, y1, y2)
		makePart(name, Vector3.new(0.9, y2 - y1, 0.9),
			base.center + Vector3.new(x, (y1 + y2) / 2, z), wood, model)
	end
	-- 二階／三階の床一式。yTop はその階の床の上面、
	-- belowTop は下の階の床の上面（柱の下端）。
	local function buildFloor(level, yTop, belowTop)
		local name = level == 2 and "Second" or "Third"
		-- 本体の床（文字の台座4列×3行が乗る。西は石板の壁まで）
		slab(name .. "FloorSlab", wallX, 12.5, -6.5, 13.5, yTop)
		-- 東のバルコニー（上の階段の入口）と西の踊り場（階段の出口）
		slab(name .. "EastBalcony", 8.5, 12.5, -22.5, -6.5, yTop)
		slab(name .. "WestLanding", -16, -7.5, -22.5, -6.5, yTop)
		-- 柱（文字の台座・組み合わせ台・記念碑と重ならない位置）
		for _, pos in ipairs({
			{ wallX + 2.2, -5.5 }, { wallX + 2.2, 12.5 },
			{ 12, -5.5 }, { 12, 12.5 },
			{ 12.2, -22.2 }, { -15.5, -22.2 },
		}) do
			pillar(name .. "FloorPillar", pos[1], pos[2],
				belowTop, yTop - 1)
		end
		-- 手すり（西の踊り場と東のバルコニーへの出入り口は開ける）
		rail(-7.5, -6.6, 8.5, -6.6, yTop) -- 本体の南
		rail(12.6, -22.5, 12.6, 13.5, yTop) -- 東（バルコニー含む）
		rail(wallX, 13.6, 12.5, 13.6, yTop) -- 北
		rail(8.5, -22.6, 12.5, -22.6, yTop) -- バルコニーの南
		rail(-16, -22.6, -7.5, -22.6, yTop) -- 踊り場の南
		rail(-16.1, -22.5, -16.1, -6.5, yTop) -- 踊り場の西
	end

	if state and state.secondFloor then
		buildFloor(2, 9.5, 0)
		buildStairs("Stair", 0.17, 9.5, true)
		if state.thirdFloor then
			buildFloor(3, 18.3, 9.5)
			buildStairs("ThirdStair", 9.5, 18.3, false)
			roofY = 26.6
		end
		-- 屋根と、その柱（最上階の床から）
		local topFloorY = state.thirdFloor and 18.3 or 9.5
		for _, pos in ipairs({
			{ wallX + 2.2, -5.5 }, { wallX + 2.2, 12.5 },
			{ 12, -5.5 }, { 12, 12.5 },
		}) do
			pillar("RoofPillar", pos[1], pos[2], topFloorY, roofY - 0.5)
		end
		makePart("Roof", Vector3.new(13.5 - (wallX - 0.5), 1, 22),
			base.center + Vector3.new((wallX - 0.5 + 13.5) / 2, roofY, 3.5),
			roofColor, model)
	end
	-- 旗（屋根の上。二階がなければ石板の壁の上）
	local flagBase = (state and state.secondFloor)
		and Vector3.new(-2, roofY + 0.5, 3.5)
		or Vector3.new(wallX, 17.8, 0)
	makePart("FlagPole", Vector3.new(0.35, 6.5, 0.35),
		base.center + flagBase + Vector3.new(0, 3.25, 0),
		Color3.fromRGB(120, 90, 60), model)
	local flag = makePart("Flag", Vector3.new(0.25, 2.2, 4.2),
		base.center + flagBase + Vector3.new(0, 5.2, 2.2),
		roofColor, model)
	flag.CanCollide = false
	-- 龍像・記念碑
	if base.decorModel then
		base.decorModel:Destroy()
		base.decorModel = nil
	end
	local decor = Instance.new("Model")
	decor.Name = "Decor"
	decor.Parent = base.model
	base.decorModel = decor
	if state then
		DECOR.buildDragonStatue(base, state.dragonLevel or 0, decor)
		DECOR.buildMonuments(base, state, decor)
	end
end
for _, base in ipairs(bases) do
	applyBaseDecor(base)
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
	lion = { size = 8, color = Color3.fromRGB(240, 190, 90) },
	eagle = { size = 8.5, color = Color3.fromRGB(120, 85, 55) },
	panda = { size = 7.5, color = Color3.fromRGB(245, 245, 245) },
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
	elseif kind == "bird" or kind == "eagle" then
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
	elseif kind == "lion" then
		for i = 1, 10 do -- たてがみ
			local angle = (i / 10) * math.pi * 2
			guardPart(model, position, "Part", Enum.PartType.Ball,
				Vector3.new(2.2 * u, 2.2 * u, 1.6 * u),
				Vector3.new(math.cos(angle) * 3.4 * u,
					0.4 * u + math.sin(angle) * 3.4 * u, -2.2 * u),
				Color3.fromRGB(190, 110, 40))
		end
		guardPart(model, position, "Part", Enum.PartType.Ball, -- 鼻先
			Vector3.new(3 * u, 2 * u, 1.6 * u),
			Vector3.new(0, -1.2 * u, -3.6 * u),
			Color3.fromRGB(255, 240, 215))
		for i = 1, 3 do -- 先に房のあるしっぽ
			guardPart(model, position, "Part", Enum.PartType.Ball,
				Vector3.new(1 * u, 1 * u, 1 * u),
				Vector3.new(0, (-0.8 + i) * u, (3.6 + i * 0.4) * u),
				i == 3 and Color3.fromRGB(190, 110, 40) or spec.color)
		end
	elseif kind == "panda" then
		for _, side in ipairs({ -1, 1 }) do -- 黒い丸耳と目のまわり
			guardPart(model, position, "Part", Enum.PartType.Ball,
				Vector3.new(1.9 * u, 1.9 * u, 0.9 * u),
				Vector3.new(side * 2.3 * u, 3.4 * u, 0),
				Color3.fromRGB(35, 35, 40))
			guardPart(model, position, "Part", Enum.PartType.Ball,
				Vector3.new(1.7 * u, 2.1 * u, 0.6 * u),
				Vector3.new(side * 1.4 * u, 1 * u, -3.15 * u),
				Color3.fromRGB(35, 35, 40),
				CFrame.Angles(0, 0, math.rad(side * 18)))
		end
		guardPart(model, position, "Part", Enum.PartType.Ball, -- 鼻
			Vector3.new(1 * u, 0.7 * u, 0.6 * u),
			Vector3.new(0, -0.7 * u, -3.5 * u),
			Color3.fromRGB(35, 35, 40))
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
	-- 前足（手を伸ばして捕まえようとする。動きは守り手ループ側）
	for _, side in ipairs({ -1, 1 }) do
		local arm = guardPart(model, position, "Part", nil,
			Vector3.new(0.95 * u, 0.95 * u, 2.8 * u),
			Vector3.new(side * 2.3 * u, -1.1 * u, -2.6 * u),
			spec.color)
		arm.Name = side < 0 and "ReachArmL" or "ReachArmR"
		local paw = guardPart(model, position, "Part",
			Enum.PartType.Ball,
			Vector3.new(1.5 * u, 1.5 * u, 1.5 * u),
			Vector3.new(side * 2.3 * u, -1.1 * u, -4 * u),
			spec.color)
		paw.Name = side < 0 and "ReachPawL" or "ReachPawR"
	end
	-- 気絶（💫）・眠気（💤）の表示
	local moodGui = Instance.new("BillboardGui")
	moodGui.Name = "GuardMood"
	moodGui.Size = UDim2.new(0, 90, 0, 60)
	moodGui.StudsOffset = Vector3.new(0, size * 0.85, 0)
	moodGui.AlwaysOnTop = true
	moodGui.MaxDistance = 90
	local mood = Instance.new("TextLabel")
	mood.Name = "Mood"
	mood.Size = UDim2.new(1, 0, 1, 0)
	mood.BackgroundTransparency = 1
	mood.Font = Enum.Font.SourceSansBold
	mood.TextSize = 40
	mood.Text = ""
	mood.Parent = moodGui
	moodGui.Parent = body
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
	-- エッグを「文字の入った本」風の見た目に変更（門側が表紙になる向き・基地でも再利用可能）
	function V12.decorateBookPart(egg, baseColor, scale, isGolden)
		local function addBookDeco(name, size, relOffset, color, material)
			local p = Instance.new("Part")
			p.Name = name
			p.Size = size
			p.Color = color
			p.Material = material
			p.Anchored = false
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Massless = true
			p.CastShadow = false
			p.CFrame = egg.CFrame * CFrame.new(relOffset)
			local wc = Instance.new("WeldConstraint")
			wc.Part0 = egg
			wc.Part1 = p
			wc.Parent = p
			p.Parent = egg
			return p
		end
		local bw, bh, bd = 2.8 * scale, 3.6 * scale, 0.95 * scale
		local spineCol = Color3.new(
			math.clamp(baseColor.R * 0.62, 0, 1),
			math.clamp(baseColor.G * 0.62, 0, 1),
			math.clamp(baseColor.B * 0.62, 0, 1)
		)
		local goldCol = isGolden and Color3.fromRGB(255, 240, 140) or Color3.fromRGB(218, 182, 92)
		-- 背表紙
		addBookDeco("BookSpine", Vector3.new(0.45 * scale, bh * 1.01, bd * 1.04),
			Vector3.new(-bw * 0.48, 0, 0), isGolden and goldCol or spineCol, Enum.Material.Leather)
		-- クリーム色のページ束
		addBookDeco("BookPages", Vector3.new(bw * 0.9, bh * 0.92, bd * 0.72),
			Vector3.new(0.16 * scale, 0, 0), Color3.fromRGB(246, 238, 214), Enum.Material.SmoothPlastic)
		-- 上下の金縁バンド
		addBookDeco("BookTrimTop", Vector3.new(bw * 0.96, 0.16 * scale, bd * 1.05),
			Vector3.new(0, bh * 0.36, 0), goldCol, Enum.Material.Metal)
		addBookDeco("BookTrimBottom", Vector3.new(bw * 0.96, 0.16 * scale, bd * 1.05),
			Vector3.new(0, -bh * 0.36, 0), goldCol, Enum.Material.Metal)
		-- 表紙・裏表紙に浮かぶ「文字」モチーフ（中身はネタバレしない）
		for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
			local sg = Instance.new("SurfaceGui")
			sg.Name = "BookGlyphGui"
			sg.Face = face
			sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			sg.PixelsPerStud = 36
			sg.AlwaysOnTop = false
			sg.Parent = egg
			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(1, 0, 1, 0)
			lbl.BackgroundTransparency = 1
			lbl.Font = Enum.Font.Antique
			lbl.TextScaled = true
			lbl.Text = isGolden and "秘" or "文"
			lbl.TextColor3 = goldCol
			lbl.TextStrokeColor3 = Color3.fromRGB(45, 32, 18)
			lbl.TextStrokeTransparency = 0.35
			lbl.Parent = sg
		end
	end
	local egg = Instance.new("Part")
	egg.Name = "Egg"
	egg.Shape = Enum.PartType.Block
	local bw, bh, bd = 2.8 * scale, 3.6 * scale, 0.95 * scale
	egg.Size = Vector3.new(bw, bh, bd)
	egg.Color = def.color
	egg.Material = def.golden and Enum.Material.Neon or Enum.Material.Leather
	egg.Anchored = true
	egg.CanCollide = false
	-- ゲート（門・西側 -X）または横エリアの入口側が表紙になる向きに配置
	local bookYaw = math.rad(90)
	if def.zoneIndex == 9 or def.zoneIndex == 10 then
		bookYaw = math.rad(180) -- アルファベット（入口 +Z 向き）
	elseif def.zoneIndex == 11 then
		bookYaw = 0 -- カタカナ（入口 -Z 向き）
	end
	egg.CFrame = CFrame.new(def.position + Vector3.new(0, 2.35 * scale, 0))
		* CFrame.Angles(0, bookYaw, math.rad(-6))
	egg.Parent = world
	V12.decorateBookPart(egg, def.color, scale, def.golden)
	-- 巣の周囲に TallGrass をランダムな向きで囲うように配置
	if not nest.grassRingBuilt and not def.golden then
		nest.grassRingBuilt = true
		local t, zIdx = themeOf(def.position.X, def.position.Z)
		local baseBlade = (t and t.blade) or Color3.fromRGB(45, 160, 60)
		local nestGrassRng = Random.new()
		local blades = 10
		for ti = 1, blades do
			local ang = (ti / blades) * math.pi * 2 + nestGrassRng:NextNumber(-0.18, 0.18)
			local dist = nestGrassRng:NextNumber(4.2, 5.4)
			local h = nestGrassRng:NextNumber(4.5, 6.8)
			local blade = Instance.new("WedgePart")
			blade.Name = "TallGrass"
			blade.Size = Vector3.new(1.1, h, 2.2)
			blade.CFrame = CFrame.new(
				def.position.X + math.cos(ang) * dist,
				def.position.Y + h / 2,
				def.position.Z + math.sin(ang) * dist
			) * CFrame.Angles(0, nestGrassRng:NextNumber(0, math.pi * 2), 0)
			blade.Color = baseBlade:Lerp(Color3.fromRGB(255, 255, 255), nestGrassRng:NextNumber(0, 0.2))
			if zIdx == 8 then
				blade.Material = Enum.Material.Neon -- 最果ての光る草
			end
			blade.Anchored = true
			blade.CanCollide = false
			blade.CanQuery = false
			blade.CanTouch = false
			blade.Parent = world
		end
	end
	if def.golden then -- 金の卵は強く光る（遠くからでも分かる）
		egg.Material = Enum.Material.Neon
		egg.Color = Color3.fromRGB(255, 205, 40)
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 190, 60)
		light.Range = 42
		light.Brightness = 3
		light.Parent = egg
		local sparkles = Instance.new("Sparkles")
		sparkles.SparkleColor = Color3.fromRGB(255, 220, 90)
		sparkles.Parent = egg
		-- 空へ伸びる光の柱（盗まれたら消える）
		local beam = Instance.new("Part")
		beam.Name = "GoldenBeam"
		beam.Shape = Enum.PartType.Cylinder
		beam.Size = Vector3.new(90, 3.2, 3.2)
		beam.CFrame = CFrame.new(def.position + Vector3.new(0, 45, 0))
			* CFrame.Angles(0, 0, math.rad(90))
		beam.Material = Enum.Material.Neon
		beam.Color = Color3.fromRGB(255, 215, 80)
		beam.Transparency = 0.55
		beam.Anchored = true
		beam.CanCollide = false
		beam.CanQuery = false -- 盗むプロンプトの視線判定を塞がない
		beam.CanTouch = false
		beam.Parent = world
		nest.beam = beam
		-- 光が脈打つ
		task.spawn(function()
			local t = 0
			while egg.Parent and nest.eggPart == egg do
				t = t + task.wait(0.08)
				local pulse = 0.5 + 0.5 * math.sin(t * 4)
				light.Brightness = 2.4 + pulse * 1.6
				beam.Transparency = 0.45 + pulse * 0.25
			end
		end)
	end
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
	prompt.ObjectText = "本"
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
		eggPart = nil, kanji = nil,
	}
	if def.guardRef then
		nest.guardRef = def.guardRef
	else
		-- 守り手を作る（エリア共有 or 隠し卵専用）
		-- 奥のエリアほどミスが許されない: 旋回が鋭く、突進が頻繁で、
		-- 気絶が短く、捕獲半径が大きく、草むらでも見失いにくい。
		local tier = math.clamp(def.tier or 1, 1, 8)
		local guard = {
			tier = tier,
			turnRate = 1.6 + 0.25 * (tier - 1),       -- rad/秒
			accel = 22 + 4 * (tier - 1),
			chargeMin = 9 - 0.8 * (tier - 1),          -- 突進の間隔
			chargeMax = 14 - 1.2 * (tier - 1),
			chargeMult = 1.6 + 0.08 * (tier - 1),      -- 突進の速度倍率
			windupTime = 0.9 - 0.06 * (tier - 1),      -- 予備動作
			stunTime = 4.5 - 0.4 * (tier - 1),         -- 気絶
			catchRadius = 3.1 + 0.15 * (tier - 1),
			grassLoseDist = 10 + 1.2 * (tier - 1),     -- 草むらで見失う距離
			searchTime = 1.5 + 0.3 * (tier - 1),
			kind = def.guardKind,
			speed = def.guardSpeed,
			model = makeGuard(def.guardKind, def.guardHome),
			home = def.guardHome,
			vel = Vector3.zero,
			heading = def.guardHeading or Vector3.new(-1, 0, 0),
			target = nil, queue = {},
			mode = "idle", modeUntil = 0,
			chargeAt = 0, chargeDir = nil,
			lastSeen = nil, searchUntil = 0,
			stuckTime = 0, lastPos = nil, detourUntil = 0,
			detourTarget = nil, navBlocked = false,
			radius = (GUARD_SPECS[def.guardKind] or GUARD_SPECS.dog).size / 2,
			-- 怒り: 近くに張り付かれている間だけ溜まって速くなる。
			-- 距離を開ければ冷めるので、長い帰り道そのものでは速くならない。
			-- 上限は序盤+15%〜最果て+8%（最果ては現状でも厳しい）。
			anger = 0,
			angerMax = 0.15 - 0.01 * (tier - 1),
			-- 距離が大きく開いたときの追いつき（上限付き）。
			-- 序盤+12%〜最果て+7.8%。振り切った感は消さない。
			catchupMax = 0.12 - 0.006 * (tier - 1),
			angerShown = -1,
			baseColor = (GUARD_SPECS[def.guardKind]
				or GUARD_SPECS.dog).color,
		}
		local moodGui = guard.model.PrimaryPart:FindFirstChild("GuardMood")
		guard.mood = moodGui and moodGui:FindFirstChild("Mood")
		nest.guardRef = guard
		table.insert(guards, guard)
	end
	table.insert(nests, nest)
	if not def.noEgg then
		spawnNestEgg(nest)
	end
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
	-- 不要装飾のため一時停止（v14_asset: ZoneSign）
	--[[
	-- エリアの看板（場所だけ。中身は書かない）
	local sign = makePart("ZoneSign", Vector3.new(2, 16, 2),
		Vector3.new(zone.x - 32, 8, (zone.z or 0) - 96),
		Color3.fromRGB(139, 69, 19), world)
	]]

	-- エリア内の全グループを合算した候補（重複除去）
	local candidates, seen = {}, {}
	for _, nestDef in ipairs(zone.nests) do
		for _, entry in ipairs(nestDef.kanji) do
			if not seen[entry[1]] then
				seen[entry[1]] = true
				table.insert(candidates, entry)
			end
		end
	end
	zone.candidates = candidates

	-- 守り手はエリアに1人だけ。巣のそばが定位置（横エリアは入口側を向く）
	local guardHomePos = Vector3.new(zone.x + 15, 4, zone.z or 0)
	local guardHeadingDir = Vector3.new(-1, 0, 0)
	if zoneIndex == 9 or zoneIndex == 10 then
		-- アルファベット（南側・入口は北 +Z）
		guardHomePos = Vector3.new(zone.x, 4, (zone.z or 0) - 15)
		guardHeadingDir = Vector3.new(0, 0, 1)
	elseif zoneIndex == 11 then
		-- カタカナ（北側・入口は南 -Z）
		guardHomePos = Vector3.new(zone.x, 4, (zone.z or 0) + 15)
		guardHeadingDir = Vector3.new(0, 0, -1)
	end
	local homeNest = addNest({
		position = Vector3.new(zone.x, 0, zone.z or 0),
		guardHome = guardHomePos,
		guardHeading = guardHeadingDir,
		zoneIndex = zoneIndex,
		guardKind = zone.guardKind,
		guardSpeed = zone.guardSpeed,
		tier = (zoneIndex == 9 and 4) or (zoneIndex == 10 and 6)
			or (zoneIndex == 11 and 5) or zoneIndex,
		income = zone.income, color = zone.color,
		kanji = candidates, nestPadSize = 15, noEgg = true, noRespawn = true,
	})
	local guard = homeNest.guardRef
	zone.guard = guard
	-- 卵10個（巣に5個＋散らして5個）。取ったら夜明けまで復活しない
	for _, eggPos in ipairs(zoneLayouts[zoneIndex].eggs) do
		addNest({
			position = Vector3.new(eggPos.x, eggPos.y or 0, eggPos.z),
			zoneIndex = zoneIndex,
			guardRef = guard,
			guardKind = zone.guardKind,
			guardSpeed = zone.guardSpeed,
			income = zone.income, color = zone.color,
			kanji = candidates,
			nestPad = eggPos.inNest and true or false,
			nestPadSize = 7,
		})
	end
end

-- ===== 隠し卵（4か所）=====
-- 木の上: はしご（トラス）を登る。降りれば一気に逃げられる
do
	local base = Vector3.new(625, 0, -88)
	local trunk = Instance.new("Part")
	trunk.Name = "BigTreeTrunk"
	trunk.Shape = Enum.PartType.Cylinder
	trunk.Size = Vector3.new(19, 5.5, 5.5)
	trunk.CFrame = CFrame.new(base + Vector3.new(0, 9.5, 0))
		* CFrame.Angles(0, 0, math.rad(90))
	trunk.Color = Color3.fromRGB(86, 58, 36)
	trunk.Material = Enum.Material.Wood
	trunk.Anchored = true
	trunk.Parent = world
	local platform = Instance.new("Part")
	platform.Name = "TreePlatform"
	platform.Shape = Enum.PartType.Cylinder
	platform.Size = Vector3.new(2, 21, 21)
	platform.CFrame = CFrame.new(base + Vector3.new(0, 17, 0))
		* CFrame.Angles(0, 0, math.rad(90))
	platform.Color = Color3.fromRGB(116, 82, 52)
	platform.Material = Enum.Material.WoodPlanks
	platform.Anchored = true
	platform.Parent = world
	local canopyDefs = {
		{ off = Vector3.new(0, 26.5, 0),    sz = Vector3.new(17, 10.5, 16), col = Color3.fromRGB(48, 108, 52), mat = Enum.Material.LeafyGrass, rot = Vector3.new(0.08, 0.2, -0.05) },
		{ off = Vector3.new(-8.5, 22.8, -5),sz = Vector3.new(14, 9.2, 12),  col = Color3.fromRGB(38, 92, 46),  mat = Enum.Material.LeafyGrass, rot = Vector3.new(-0.1, 0.7, 0.08) },
		{ off = Vector3.new(8.2, 23.0, 5.2),sz = Vector3.new(13.5, 8.8, 14),col = Color3.fromRGB(56, 118, 56), mat = Enum.Material.Grass,      rot = Vector3.new(0.06, -0.5, -0.08) },
		{ off = Vector3.new(6.8, 23.8, -7), sz = Vector3.new(13, 8.5, 11.5),col = Color3.fromRGB(44, 100, 48), mat = Enum.Material.LeafyGrass, rot = Vector3.new(-0.08, 1.1, 0.06) },
		{ off = Vector3.new(-7.5, 23.5, 7), sz = Vector3.new(14.5, 9.0, 13),col = Color3.fromRGB(64, 126, 58), mat = Enum.Material.Grass,      rot = Vector3.new(0.05, -0.9, 0.05) },
		{ off = Vector3.new(0.5, 29.2, -1), sz = Vector3.new(11.5, 7.2, 11),col = Color3.fromRGB(72, 134, 62), mat = Enum.Material.Grass,      rot = Vector3.new(0.04, 0.4, -0.04) },
		{ off = Vector3.new(-4, 21.8, -9),  sz = Vector3.new(10.5, 7.0, 10),col = Color3.fromRGB(36, 86, 44),  mat = Enum.Material.LeafyGrass, rot = Vector3.new(0.1, 0.3, 0.05) },
		{ off = Vector3.new(4.5, 22.0, 9.2),sz = Vector3.new(10.8, 7.2, 10),col = Color3.fromRGB(50, 112, 54), mat = Enum.Material.LeafyGrass, rot = Vector3.new(-0.06, -0.4, -0.06) },
	}
	for _, cd in ipairs(canopyDefs) do
		local leaves = Instance.new("Part")
		leaves.Name = "BigTreeLeaves"
		leaves.Shape = Enum.PartType.Ball
		leaves.Size = cd.sz
		leaves.CFrame = CFrame.new(base + cd.off) * CFrame.Angles(cd.rot.X, cd.rot.Y, cd.rot.Z)
		leaves.Color = cd.col
		leaves.Material = cd.mat
		leaves.Anchored = true
		leaves.CanCollide = false
		leaves.Parent = world
	end
	local ladder = Instance.new("TrussPart")
	ladder.Name = "TreeLadder"
	ladder.Size = Vector3.new(2, 18, 2)
	ladder.Position = base + Vector3.new(0, 9, 11.5)
	ladder.Color = Color3.fromRGB(132, 94, 56)
	ladder.Material = Enum.Material.Wood
	ladder.Anchored = true
	ladder.Parent = world
	table.insert(obstacles, { x = base.X, z = base.Z, r = 3.2 })
	featherTrail({
		base + Vector3.new(-9, 0.4, 14), base + Vector3.new(-4, 0.4, 12),
		base + Vector3.new(2, 0.4, 13),
	})
	addNest({
		position = base + Vector3.new(0, 18, 0),
		guardHome = base + Vector3.new(17, 21, 0),
		guardKind = "fox", guardSpeed = 32.5, tier = 4,
		income = 80, color = Color3.fromRGB(150, 220, 255),
		hidden = true, eggScale = 1.15,
		kanji = chars({ "島", "波", "箱", "畑", "虹", "兎" },
			{ ["島"] = "しま", ["波"] = "なみ", ["箱"] = "はこ",
				["畑"] = "はたけ", ["虹"] = "にじ", ["兎"] = "うさぎ" }),
	})
end

-- ログハウスの中: 外見は取り込んだアセット（ImportedAssets、convert_assets.py参照）。
-- 入口は西側（z=82.6付近、幅5.5）で、守り手は中に入れない。入口で待っている
do
	local center = Vector3.new(660, 0, 88)
	-- ログハウスの外周（x=645〜675、z=77〜99）を守り手の障害物にする
	for z = -10, 10, 4 do
		table.insert(obstacles, { x = center.X - 14.5, z = center.Z + z, r = 1.6 })
		table.insert(obstacles, { x = center.X + 14.5, z = center.Z + z, r = 1.6 })
	end
	for x = -14, 14, 4 do
		table.insert(obstacles, { x = center.X + x, z = center.Z - 11, r = 1.6 })
		table.insert(obstacles, { x = center.X + x, z = center.Z + 11, r = 1.6 })
	end
	featherTrail({
		center + Vector3.new(-24, 0.4, -2), center + Vector3.new(-19, 0.4, -4),
		center + Vector3.new(-15.5, 0.4, -5.4),
	})
	addNest({
		position = center + Vector3.new(4, 1, 0),
		guardHome = center + Vector3.new(-24, 4, -8),
		guardKind = "wolf", guardSpeed = 40.5, tier = 5,
		income = 300, color = Color3.fromRGB(210, 160, 255),
		hidden = true, eggScale = 1.25,
		shelter = {
			minX = center.X - 14, maxX = center.X + 14,
			minZ = center.Z - 10.5, maxZ = center.Z + 10.5,
			wait = center + Vector3.new(-19, 4, -5.4),
		},
		kanji = chars({ "桜", "夢", "龍", "情", "精", "製" },
			{ ["桜"] = "さくら", ["夢"] = "ゆめ", ["龍"] = "りゅう",
				["情"] = "じょう", ["精"] = "せい", ["製"] = "せい" }),
	})
end

-- 谷の中（火山地帯に合わせて玄武岩・火山灰・西洋風石橋に統一）: 両側の尾根と、尾根を渡る橋
do
	local center = Vector3.new(1435, 0, -86)
	for _, side in ipairs({ -1, 1 }) do
		local ridge = makePart("ValleyRidge", Vector3.new(66, 9, 9),
			center + Vector3.new(0, 4.5, side * 14.5),
			Color3.fromRGB(62, 48, 44), world)
		ridge.Material = Enum.Material.Basalt
		local ridgeTop = makePart("ValleyRidgeTop", Vector3.new(66, 1.1, 10),
			center + Vector3.new(0, 9.5, side * 14.5),
			Color3.fromRGB(84, 64, 56), world)
		ridgeTop.Material = Enum.Material.Rock
		-- 火山らしい溶岩脈のワンポイント
		local vein = makePart("ValleyLavaVein", Vector3.new(58, 1.2, 0.6),
			center + Vector3.new(0, 4.2, side * 9.8),
			Color3.fromRGB(196, 76, 30), world)
		vein.Material = Enum.Material.CrackedLava
		vein.CanCollide = false
	end
	-- 尾根を渡る石造りの橋（南北・門と同トーン）
	local vBridge = makePart("ValleyBridge", Vector3.new(8.4, 1.0, 46),
		center + Vector3.new(-5, 10.5, 0), Color3.fromRGB(122, 116, 108), world)
	vBridge.Material = Enum.Material.Cobblestone
	local vBridgeTrim = makePart("ValleyBridgeTrim", Vector3.new(9.0, 0.45, 46.6),
		center + Vector3.new(-5, 9.95, 0), Color3.fromRGB(92, 88, 82), world)
	vBridgeTrim.Material = Enum.Material.Slate
	for _, side in ipairs({ -1, 1 }) do
		local vRail = makePart("ValleyBridgeRail", Vector3.new(0.85, 1.6, 46),
			center + Vector3.new(-5 + side * 3.85, 11.8, 0),
			Color3.fromRGB(116, 110, 102), world)
		vRail.Material = Enum.Material.Cobblestone
		local vRailCap = makePart("ValleyBridgeRailCap", Vector3.new(1.15, 0.35, 46.4),
			center + Vector3.new(-5 + side * 3.85, 12.7, 0),
			Color3.fromRGB(142, 136, 126), world)
		vRailCap.Material = Enum.Material.Slate
		for _, pz in ipairs({ -22, 0, 22 }) do
			local pCol = makePart("ValleyBridgePillar", Vector3.new(1.4, 2.8, 1.4),
				center + Vector3.new(-5 + side * 3.85, 12.2, pz),
				Color3.fromRGB(108, 102, 96), world)
			pCol.Material = Enum.Material.Slate
		end
	end
	-- 谷底から橋への石階段（西側）と、橋の両端の石階段
	for i = 1, 5 do
		local step = makePart("ValleyStep", Vector3.new(3, i * 2, 7.2),
			center + Vector3.new(-19 + i * 2.6, i, 0),
			Color3.fromRGB(94, 88, 84), world)
		step.Material = Enum.Material.Slate
	end
	for _, endSide in ipairs({ -1, 1 }) do
		for i = 1, 5 do
			local step = makePart("ValleyStep", Vector3.new(7.2, (6 - i) * 2, 3),
				center + Vector3.new(-5, (6 - i), endSide * (23 + i * 2.6)),
				Color3.fromRGB(94, 88, 84), world)
			step.Material = Enum.Material.Slate
		end
	end
	for _, side in ipairs({ -1, 1 }) do
		for x = -32, 32, 5 do
			table.insert(obstacles,
				{ x = center.X + x, z = center.Z + side * 14.5, r = 4.5 })
		end
	end
	featherTrail({
		center + Vector3.new(-30, 0.4, 2), center + Vector3.new(-24, 0.4, -2),
		center + Vector3.new(-12, 0.4, 3),
	})
	addNest({
		position = center + Vector3.new(10, 0, 0),
		guardHome = center + Vector3.new(26, 4, 0),
		guardKind = "tiger", guardSpeed = 47, tier = 6,
		income = 600, color = Color3.fromRGB(210, 160, 255),
		hidden = true, eggScale = 1.25, guardY = 4,
		kanji = chars({ "異", "遺", "映", "忘", "困", "衆" },
			{ ["異"] = "ことなる", ["遺"] = "のこす", ["映"] = "うつる",
				["忘"] = "わすれる", ["困"] = "こまる", ["衆"] = "しゅう" }),
	})
end

-- 山の影: 大きな山の裏側、暗い影の中
do
	local center = Vector3.new(1758, 0, 94)
	-- 不要装飾のため一時停止（v14_asset: ShadowMountain / SnowCap）
	--[[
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
	]]
	local shadow = Instance.new("Part")
	shadow.Name = "MountainShadow"
	shadow.Shape = Enum.PartType.Cylinder
	shadow.Size = Vector3.new(0.4, 44, 34)
	shadow.CFrame = CFrame.new(Vector3.new(1794, 0.25, 94))
		* CFrame.Angles(0, 0, math.rad(90))
	shadow.Color = Color3.fromRGB(35, 40, 60)
	shadow.Transparency = 0.45
	shadow.Anchored = true
	shadow.CanCollide = false
	shadow.Parent = world
	table.insert(obstacles, { x = center.X, z = center.Z, r = 26 })
	featherTrail({
		Vector3.new(1722, 0.4, 66), Vector3.new(1740, 0.4, 60),
		Vector3.new(1762, 0.4, 62), Vector3.new(1778, 0.4, 74),
	})
	addNest({
		position = Vector3.new(1794, 0, 94),
		guardHome = Vector3.new(1815, 6, 78),
		guardKind = "dragon", guardSpeed = 56, tier = 8,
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
-- 合言葉の言い換えヒントは石碑に無料で1つだけ出る。ただし文字は
-- クライアント側で作るので、読む本人にだけ見える（候補一覧は出さない）。
-- お店のヒントLv3では図鑑にも同じ言い換えが出て、Lv4で読み、Lv5で答え。
-- 言い換え文には答えの漢字そのものを含めない。
local GATES = {
	{ index = 1, x = 242, circles = "○○",
		candidates = { "かぜ", "あめ", "つき" },
		hints = { ["かぜ"] = "ほおをなでるもの", ["あめ"] = "そらからふるもの",
			["つき"] = "よるにひかるもの" } },
	{ index = 2, x = 467, circles = "○",
		candidates = { "明", "林", "岩" },
		hints = { ["明"] = "太陽と月", ["林"] = "木が2つ",
			["岩"] = "山の大きな石" } },
	{ index = 3, x = 692, circles = "○○",
		candidates = { "星空", "春風", "花鳥" },
		hints = { ["星空"] = "夜の天井に光る粒々",
			["春風"] = "花の季節にふくあたたかい流れ",
			["花鳥"] = "春の色と羽の絵" } },
	{ index = 4, x = 917, circles = "○○",
		candidates = { "空港", "海岸", "家族" },
		hints = { ["空港"] = "飛行機が発着する場所",
			["海岸"] = "波が寄せる陸のへり",
			["家族"] = "いっしょに暮らす人たち" } },
	{ index = 5, x = 1142, circles = "○○",
		candidates = { "友達", "英語", "雪虎" },
		hints = { ["友達"] = "いつも仲よしの相手",
			["英語"] = "海の向こうで話すことば",
			["雪虎"] = "白い冬と縞模様の獣" } },
	{ index = 6, x = 1367, circles = "○○",
		candidates = { "桜雪", "夢空", "龍雲" },
		hints = { ["桜雪"] = "春の花と冬の白いもの",
			["夢空"] = "眠る夜に見る天井",
			["龍雲"] = "天に浮かぶ伝説の生き物の形" } },
	{ index = 7, x = 1592, circles = "○○",
		candidates = { "映画", "子供", "大同小異" },
		hints = { ["映画"] = "スクリーンで見る物語",
			["子供"] = "おとなになる前の人",
			["大同小異"] = "ほとんどおなじで少しちがう" } },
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
-- 石碑本体（文字は付けない。クライアントが本人用に付ける）
local function makeHintStone(x, z)
	local base = makePart("HintStoneBase", Vector3.new(3.4, 1, 7),
		Vector3.new(x, 0.5, z), Color3.fromRGB(120, 118, 112), world)
	base.Material = Enum.Material.Slate
	local slab = makePart("HintStone", Vector3.new(1.2, 6, 5.4),
		Vector3.new(x, 4, z), Color3.fromRGB(145, 143, 136), world)
	slab.Material = Enum.Material.Slate
	local cap = makePart("HintStoneCap", Vector3.new(1.8, 0.7, 6.2),
		Vector3.new(x, 7.3, z), Color3.fromRGB(120, 118, 112), world)
	cap.Material = Enum.Material.Slate
	table.insert(obstacles, { x = x, z = z, r = 2.6 })
	return slab
end
for _, gate in ipairs(GATES) do
	-- 西洋風の石造アーチ門＋不透明でエリアに馴染む扉壁（v14_asset）
	-- ※GateBarrier / GateIndex / 石碑 / 判定・UIロジックはそのまま維持
	local gateWallStyles = {
		[1] = { mat = Enum.Material.Wood,        col = Color3.fromRGB(108, 82, 54) },
		[2] = { mat = Enum.Material.Cobblestone, col = Color3.fromRGB(92, 98, 82) },
		[3] = { mat = Enum.Material.Sandstone,   col = Color3.fromRGB(192, 172, 128) },
		[4] = { mat = Enum.Material.Sandstone,   col = Color3.fromRGB(178, 134, 82) },
		[5] = { mat = Enum.Material.Slate,       col = Color3.fromRGB(78, 80, 90) },
		[6] = { mat = Enum.Material.Snow,        col = Color3.fromRGB(210, 224, 238) },
		[7] = { mat = Enum.Material.Basalt,      col = Color3.fromRGB(62, 48, 44) },
		[8] = { mat = Enum.Material.Slate,       col = Color3.fromRGB(82, 68, 118) },
	}
	local gw = gateWallStyles[gate.index] or { mat = Enum.Material.Cobblestone, col = Color3.fromRGB(112, 108, 102) }
	for _, side in ipairs({ -1, 1 }) do
		local base = makePart("GateBase", Vector3.new(4.8, 2.0, 4.8),
			Vector3.new(gate.x, 0.5, side * 9.5), Color3.fromRGB(98, 94, 88), world)
		base.Material = Enum.Material.Slate
		local pillar = makePart("GatePillar", Vector3.new(3.4, 13.5, 3.4),
			Vector3.new(gate.x, 7.8, side * 9.5), Color3.fromRGB(124, 118, 110), world)
		pillar.Material = Enum.Material.Cobblestone
		local capital = makePart("GateCapital", Vector3.new(4.2, 1.2, 4.2),
			Vector3.new(gate.x, 14.8, side * 9.5), Color3.fromRGB(98, 94, 88), world)
		capital.Material = Enum.Material.Slate
	end
	-- 石造りのアーチ（9分割の迫石＋中央の要石）
	local archSegments = 9
	local archRadiusZ = 9.5
	local archRadiusY = 4.6
	local archCenterY = 14.6
	for s = 1, archSegments do
		local t = (s - 0.5) / archSegments
		local angle = math.pi * t
		local az = math.cos(angle) * archRadiusZ
		local ay = archCenterY + math.sin(angle) * archRadiusY
		local isKeystone = (s == 5)
		local seg = makePart(isKeystone and "GateKeystone" or "GateArch",
			Vector3.new(isKeystone and 3.6 or 3.1, isKeystone and 2.8 or 2.2, 3.8),
			Vector3.new(gate.x, ay, az),
			isKeystone and Color3.fromRGB(142, 136, 126) or Color3.fromRGB(118, 112, 104),
			world)
		seg.Material = isKeystone and Enum.Material.Slate or Enum.Material.Cobblestone
		local slope = math.atan2(math.cos(angle) * archRadiusY, -math.sin(angle) * archRadiusZ)
		seg.CFrame = CFrame.new(gate.x, ay, az) * CFrame.Angles(-slope, 0, 0)
	end
	-- v10: 合言葉の「○」札は撤去（達也「なくてもいいかな」）
	-- 合言葉で開く不透明の扉壁（開けた本人だけ LocalTransparencyModifier=1 で消える）
	local barrier = makePart("GateBarrier", Vector3.new(1.4, 16, 220),
		Vector3.new(gate.x, 8, 0), gw.col, world)
	barrier.CanCollide = false
	barrier.Transparency = 0
	barrier.Material = gw.mat
	barrier:SetAttribute("GateIndex", gate.index)
	for z = -100, 100, 25 do
		if math.abs(z) > 12 then
			local postBase = makePart("GatePost", Vector3.new(2.2, 1.2, 2.2),
				Vector3.new(gate.x, 0.3, z), Color3.fromRGB(98, 94, 88), world)
			postBase.Material = Enum.Material.Slate
			local post = makePart("GatePost", Vector3.new(1.5, 7.2, 1.5),
				Vector3.new(gate.x, 3.6, z), gw.col, world)
			post.Material = gw.mat
		end
	end
	-- 石碑（門の手前、安全地帯側）。石碑自体は全員に見えるが、
	-- 文字はクライアント側で作るので読む本人にだけ見える。
	-- 門3は川の中なので、西岸まで下げる。
	local stoneX = gate.x - 14
	if gate.index == 3 then
		stoneX = gate.x - 34
	end
	makeHintStone(stoneX, 14)
end
-- 安全地帯の石碑（序盤、お金がないうちから読めるように）
makeHintStone(0, 12)

local function gateUnlocked(player, gate)
	local state = playerState[player]
	if not state then
		return false
	end
	if state.visitedZones and state.visitedZones[gate.index + 1] == true then
		return true
	end
	local password = gatePassword(player, gate)
	for _, entry in ipairs(COMBOS) do
		if (entry.result == password or (gate.index == 1 and entry.reading == password))
			and state.discovered[entry.id] then
			return true
		end
	end
	return false
end
V12.CORE._GATES = GATES
V12.CORE._gateUnlocked = gateUnlocked

-- 次に開ける門（ヒント表示用）
local function nextGate(player)
	for _, gate in ipairs(GATES) do
		if not gateUnlocked(player, gate) then
			return gate
		end
	end
	return nil
end

-- x座標からエリア番号（1=ひらがな〜8=最果て）。門が境目。
-- 安全地帯（門1より西）はひらがなエリア扱い。
local function zoneIndexAtX(x, z)
	if z and z > 110 then
		return 11 -- 北のカタカナエリア
	elseif z and z < -275 then
		return 10 -- アルファベット奥
	elseif z and z < -110 then
		return 9 -- 南のアルファベットエリア
	end
	for _, gate in ipairs(GATES) do
		if x <= gate.x then
			return gate.index
		end
	end
	return #GATES + 1
end

-- ヒントは今の門（次の合言葉）に対してだけ有効（2026-12-28 達也
-- 「一度買うとずっと有効なのはサービスしすぎ。エリア超えたら
-- ヒントはまたゼロから」）。門を開けたらレベルはゼロに戻り、
-- 次の門用に買い直す。図鑑のヒント表示（素材の数・素材1つ・
-- 読みの頭）も同じレベルで出るので、門を越えると一緒に消える。
-- 石碑の無料ヒント（言い換え1つ）は今まで通り常に出る。
-- hintGate は「いまのヒントがどの門の分か」。門の開き方が
-- どの経路でも、ずれたらゼロに戻す保険として使う。
function V12.syncHint(player)
	local state = playerState[player]
	if not state then
		return 0
	end
	local gate = nextGate(player)
	local gateIndex = gate and gate.index or 0
	if state.hintGate == nil then
		state.hintGate = gateIndex -- 旧セーブ等は今の門の分として引き継ぐ
	elseif state.hintGate ~= gateIndex then
		state.hint = 0
		state.hintGate = gateIndex
	end
	return state.hint or 0
end

-- v13: 合言葉の素材文字が出るエリア名（文字そのものは隠したまま）を返す
local function gatePasswordAreaHint(player, gate)
	if not gate then
		return ""
	end
	local password = gatePassword(player, gate)
	local recipe = nil
	for _, entry in ipairs(COMBOS) do
		if entry.result == password and entry.recipes and entry.recipes[1] then
			recipe = entry.recipes[1]
			break
		end
	end
	if not recipe then
		return ""
	end
	local seenZones, areaNames = {}, {}
	for _, ch in ipairs(recipe) do
		local found = false
		for zIndex, zone in ipairs(ZONES) do
			for _, nest in ipairs(zone.nests or {}) do
				for _, entry in ipairs(nest.kanji or {}) do
					if entry[1] == ch then
						if not seenZones[zIndex] then
							seenZones[zIndex] = true
							table.insert(areaNames, zone.name)
						end
						found = true
						break
					end
				end
				if found then break end
			end
			if found then break end
		end
	end
	if #areaNames == 0 then
		return ""
	end
	return "（素材エリア：" .. table.concat(areaNames, "・") .. "）"
end

-- 石碑に出す無料ヒント（次の門の合言葉の言い換え1つ＋素材エリア手がかり）。
-- 本人の分だけを本人に送る。候補一覧や他人の合言葉は送らない。
local function stoneHintText(player)
	if V12.arenaStoneHintOverride then
		local arenaOverride = V12.arenaStoneHintOverride(player)
		if arenaOverride then
			return arenaOverride
		end
	end
	local gate = nextGate(player)
	if not gate then
		return "…"
	end
	local phrase = gate.hints[gatePassword(player, gate)] or "…"
	return phrase .. gatePasswordAreaHint(player, gate)
end
local function sendStoneHint(player)
	REM.stoneHint:FireClient(player, stoneHintText(player))
end
REM.getStoneHint.OnServerInvoke = function(player)
	return stoneHintText(player)
end

REM.getGateState.OnServerInvoke = function(player)
	local unlocked = {}
	local isStudio = RunService:IsStudio()
	for _, gate in ipairs(GATES) do
		unlocked[gate.index] = isStudio or gateUnlocked(player, gate)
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
					local z = root.Position.Z
					local prevX = state.prevX
					for _, gate in ipairs(GATES) do
						if not RunService:IsStudio()
							and prevX <= gate.x and x > gate.x
							and not gateUnlocked(player, gate) then
							root.CFrame = CFrame.new(gate.x - 4,
								math.max(root.Position.Y, 4),
								z)
							x = gate.x - 4
							local now = os.clock()
							if not state.gateAnnounceAt
								or now - state.gateAnnounceAt > 6 then
								state.gateAnnounceAt = now
								announce(player,
									"⛩️ 門が開かない…合言葉がいるみたい")
							end
						elseif (prevX <= gate.x and x > gate.x) or (prevX >= gate.x and x < gate.x) then
							local enteredZone = (x > gate.x) and (gate.index + 1) or gate.index
							if math.abs(z) <= 12 and (RunService:IsStudio() or gateUnlocked(player, gate)) then
								-- ゲート（アーチ内）を通過して隣エリアへ → ボーナスを維持しつつ、このエリアの谷通過で加点可能に
								state.gateComboArmedZone = enteredZone
								state.gateComboHitZone = nil
							else
								-- ゲートをくぐらずにエリア境界を越えた → コンボ＆加速を0にリセット
								if (state.gateComboCount or 0) > 0 or (state.gateComboBonus or 0) > 0 or state.gateComboArmedZone then
									state.gateComboArmedZone = nil
									state.gateComboHitZone = nil
									state.gateComboCount = 0
									state.gateComboBonus = 0
									state.gateComboUntil = 0
									applySpeed(player)
								end
							end
						end
					end
					-- ゲート通過済みエリア内で走りながら谷を通過したら、そのエリアを出るまでスピード+コンボ段数（最大+6）
					local armedZone = state.gateComboArmedZone
					if armedZone and state.gateComboHitZone ~= armedZone and V12.VALLEY_ZONES then
						local vMag = root.AssemblyLinearVelocity.Magnitude
						if vMag > 4 then
							for _, v in ipairs(V12.VALLEY_ZONES) do
								if v.zoneIndex == armedZone then
									local dx = (x - v.x) / math.max(1, v.rx)
									local dz = (z - v.z) / math.max(1, v.rz)
									if dx * dx + dz * dz <= 1.0 then
										state.gateComboHitZone = armedZone
										state.gateComboCount = math.min(6, (state.gateComboCount or 0) + 1)
										state.gateComboBonus = state.gateComboCount
										state.gateComboUntil = 0
										applySpeed(player)
										break
									end
								end
							end
						end
					end
					-- 基地（安全地帯）に戻ったらコンボ＆加速をリセット
					if x < 24 and ((state.gateComboCount or 0) > 0 or (state.gateComboBonus or 0) > 0 or state.gateComboArmedZone) then
						state.gateComboArmedZone = nil
						state.gateComboHitZone = nil
						state.gateComboCount = 0
						state.gateComboBonus = 0
						state.gateComboUntil = 0
						applySpeed(player)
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
	local function addMissing(entry, target, always)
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
		-- あと1つで完成する組み合わせだけを対象にする。
		-- 全部を対象にすると候補のほぼ全てが「ほしい文字」になって
		-- 重み付けが効かなくなるため（合言葉だけは常に対象）。
		if always or (bestMissing and #bestMissing == 1) then
			for _, char in ipairs(bestMissing or {}) do
				target[char] = true
				needed[char] = true
			end
		end
	end
	for _, entry in ipairs(COMBOS) do
		-- 対変換（種類40）は材料1個なので、ほしい文字には数えない
		if not state.discovered[entry.id] and entry.kind ~= 40 then
			addMissing(entry, needed)
		end
	end
	-- 次の合言葉の素材は特に優先する
	for _, gate in ipairs(GATES) do
		if not gateUnlocked(player, gate) then
			local password = gatePassword(player, gate)
			for _, entry in ipairs(COMBOS) do
				if entry.result == password then
					addMissing(entry, gateNeeded, true)
				end
			end
			break
		end
	end
	return needed, gateNeeded, owned
end

local function pickEggChar(player, candidates, glow, nestDef, bonusGlow)
	-- v16: 1年生〜最果て（2〜8）の本からは漢字を直接出さず、そのエリアの読みに使うひらがなを出す
	if nestDef and not nestDef.golden and not nestDef.hidden then
		local zIdx = zoneIndexAtX(nestDef.position.X, nestDef.position.Z)
		local hiraPool = V12.CORE.ZONE_HIRA_POOL and V12.CORE.ZONE_HIRA_POOL[zIdx]
		if zIdx >= 2 and zIdx <= 8 and hiraPool and #hiraPool > 0 then
			candidates = hiraPool
		end
	end
	local state = playerState[player]
	local needed, gateNeeded, owned = neededChars(player)
	local omamori = state and state.omamori or 0
	local pity = state and state.pity or 0
	-- 序盤救済: ひらがなエリアで10回盗んだら、合言葉を作るための文字を最低1つ出す
	if not glow and state and nestDef and not nestDef.golden and not nestDef.hidden
		and zoneIndexAtX(nestDef.position.X, nestDef.position.Z) == 1 then
		local gate1 = GATES and GATES[1]
		if gate1 and not gateUnlocked(player, gate1) then
			state.hiraStealCount = (state.hiraStealCount or 0) + 1
			if state.hiraStealCount >= 10 then
				local pw = gatePassword(player, gate1) or ""
				local pwSet = {}
				for _, cp in utf8.codes(pw) do
					pwSet[V12.CORE.normalizeHiraForPool(utf8.char(cp))] = true
				end
				local pwPool = {}
				for _, cand in ipairs(candidates) do
					if pwSet[V12.CORE.normalizeHiraForPool(cand[1])] then
						table.insert(pwPool, cand)
					end
				end
				if #pwPool > 0 then
					state.hiraStealCount = 0
					return pwPool[math.random(#pwPool)]
				end
			end
		else
			state.hiraStealCount = 0
		end
	end
	-- glow指定時（光る卵の上振れ再抽選）は、レーダー・pity保証・
	-- pityの増減には触らない。盗んだ時点の抽選で既に数えているため。
	-- 📡 レーダー中: 合言葉の素材がこの巣にいれば必ずそれが出る
	-- （卵の中身は盗んだ瞬間に決まる仕様なので、抽選を寄せる形）。
	-- 2026-12-28 達也「レーダーが強すぎる。反応するのは合言葉の
	-- 文字だけでいい」→ 図鑑未発見素材には効かせない。金の卵
	-- （中身は最果て）や、今いるエリアより先の卵にも効かせない。
	if not glow and state and state.radarUntil
		and os.clock() < state.radarUntil
		and nestDef and not nestDef.golden then
		local character = player.Character
		local root = character
			and character:FindFirstChild("HumanoidRootPart")
		local playerZone = root and zoneIndexAtX(root.Position.X, root.Position.Z) or 1
		if zoneIndexAtX(nestDef.position.X, nestDef.position.Z) <= playerZone then
			local pool = {}
			for _, candidate in ipairs(candidates) do
				if gateNeeded[candidate[1]] then
					table.insert(pool, candidate)
				end
			end
			if #pool > 0 then
				state.pity = 0
				return pool[math.random(#pool)]
			end
		end
	end
	-- 出ない期間が長いほど強く寄せる。12回外れたら次は必ず
	-- ほしい文字（合言葉優先）が出る。
	if not glow and pity >= 12 then
		local pool = {}
		for _, candidate in ipairs(candidates) do
			if gateNeeded[candidate[1]] then
				table.insert(pool, candidate)
			end
		end
		if #pool == 0 then
			for _, candidate in ipairs(candidates) do
				if needed[candidate[1]] then
					table.insert(pool, candidate)
				end
			end
		end
		if #pool > 0 then
			if state then
				state.pity = 0
			end
			return pool[math.random(#pool)]
		end
	end
	-- 夜（bonusGlowに夜分が入っている）: 合言葉の素材が
	-- この巣にいれば約50%でそれが出る（2026-12-28 SALメモ）。
	if not glow and bonusGlow and bonusGlow >= V12.NIGHT_GLOW
		and math.random() < 0.5 then
		local pool = {}
		for _, candidate in ipairs(candidates) do
			if gateNeeded[candidate[1]] then
				table.insert(pool, candidate)
			end
		end
		if #pool > 0 then
			if state then state.pity = 0 end
			return pool[math.random(#pool)]
		end
	end
	local totalWeight, weights = 0, {}
	-- v14_asset: 手持ちの文字と繋がりやすい未発見レシピの文字を少し出やすくする
	-- （おまもり・救済・呼ぶボタンのバランスを崩さない控えめな段階補正）
	local synergyScore = {}
	if owned and state then
		for _, entry in ipairs(COMBOS) do
			if not state.discovered[entry.id] and entry.recipes and entry.kind ~= 40 then
				for _, recipe in ipairs(entry.recipes) do
					local counts, missing = {}, {}
					local ownedHit = 0
					for _, ch in ipairs(recipe) do
						counts[ch] = (counts[ch] or 0) + 1
					end
					for ch, needCount in pairs(counts) do
						local have = owned[ch] or 0
						if have > 0 then
							ownedHit = ownedHit + 1
						end
						if have < needCount then
							table.insert(missing, ch)
						end
					end
					if ownedHit > 0 and #missing > 0 then
						local bonus = (#missing == 1) and 2.1 or 1.1
						for _, ch in ipairs(missing) do
							if (owned[ch] or 0) < 2 then
								synergyScore[ch] = math.min(3.5, (synergyScore[ch] or 0) + bonus)
							end
						end
					end
				end
			end
		end
	end
	-- 光り＋夜ボーナス＋花火の幸運を合わせた抽選の良さ
	local effGlow = math.clamp((glow or 0) + (bonusGlow or 0)
		+ V12.luckGlow(player), 0, 1)
	for i, candidate in ipairs(candidates) do
		local weight = 1
		local g = effGlow
		if gateNeeded[candidate[1]] then
			-- 光るほど合言葉の素材が強く寄る（最大で約3倍）
			weight = (14 + omamori * 4 + pity * 1.5) * (1 + 2 * g)
		elseif needed[candidate[1]] then
			-- 図鑑未発見の素材も寄る（最大で約2.5倍）
			weight = (6 + omamori * 2 + pity * 0.8) * (1 + 1.5 * g)
		elseif owned and (owned[candidate[1]] or 0) >= 2 then
			weight = 0.25 -- もう2つ以上持ってる文字は出にくく
		elseif g > 0 and not (owned and owned[candidate[1]]) then
			-- 持っていない文字（新しい文字）も少し寄る
			weight = 1 + g
		end
		local syn = synergyScore[candidate[1]]
		if syn and syn > 0 then
			weight = weight + syn
		end
		-- v16: 50冊以上ひらがなを引いたら、まだ出ていない50音文字を少し優先的に出現させる
		if state and (state.hiraganaTotal or 0) >= 50
			and V12.CORE.isHiraganaChar(candidate[1]) then
			local baseH = V12.CORE.normalizeHiraForPool(candidate[1])
			if not (state.hiraganaSeen and state.hiraganaSeen[baseH]) then
				weight = weight * 2.5
			end
		end
		-- v16: 辞書で選んだ「探したい文字」の出現率ブースト（買取済みならひらがなエリアで常に強化／未買取なら該当エリアで50回外れ後に強化＋龍像・旗の運ボーナス）
		if state and state.targetKanji and nestDef and V12.CORE.isHiraganaChar(candidate[1]) then
			local tChar = state.targetKanji
			local tInfo = nil
			for zi = 2, 8 do
				for _, inf in ipairs(V12.CORE.AREA_KANJI_LIST[zi] or {}) do
					if inf.char == tChar then tInfo = inf break end
				end
				if tInfo then break end
			end
			if tInfo then
				local cZone = zoneIndexAtX(nestDef.position.X, nestDef.position.Z)
				local isBought = state.purchasedKanji and state.purchasedKanji[tChar] == true
				local decorLuck = player and V12.decorLuck(player) or 0
				local decorMult = 1 + decorLuck * 0.45
				local isPity = (isBought and cZone == 1) or (not isBought and cZone == tInfo.zoneIndex and (state.targetMissCount or 0) >= 50)
				local isDecorArea = (not isBought and cZone == tInfo.zoneIndex and decorLuck > 0)
				if isPity or isDecorArea then
					local baseH = V12.CORE.normalizeHiraForPool(candidate[1])
					for _, cp in utf8.codes(tInfo.reading or "") do
						if V12.CORE.normalizeHiraForPool(utf8.char(cp)) == baseH then
							weight = weight * (isPity and (8 * decorMult) or decorMult)
							break
						end
					end
				end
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
	if state and not glow and V12.CORE.isHiraganaChar(picked[1]) then
		state.hiraganaSeen = state.hiraganaSeen or {}
		local baseH = V12.CORE.normalizeHiraForPool(picked[1])
		state.hiraganaSeen[baseH] = (state.hiraganaSeen[baseH] or 0) + 1
		state.hiraganaTotal = (state.hiraganaTotal or 0) + 1
	end
	if state and not glow then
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
		-- v16: 辞書目標の未出現カウンター（該当エリアで未買取ターゲットの必要ひらがなが出なかったらカウント）
		if state.targetKanji and nestDef and V12.CORE.isHiraganaChar(picked[1]) then
			local tChar = state.targetKanji
			local isBought = state.purchasedKanji and state.purchasedKanji[tChar] == true
			if not isBought then
				local tInfo = nil
				for zi = 2, 8 do
					for _, inf in ipairs(V12.CORE.AREA_KANJI_LIST[zi] or {}) do
						if inf.char == tChar then tInfo = inf break end
					end
					if tInfo then break end
				end
				if tInfo and zoneIndexAtX(nestDef.position.X, nestDef.position.Z) == tInfo.zoneIndex then
					local basePicked = V12.CORE.normalizeHiraForPool(picked[1])
					local hit = false
					for _, cp in utf8.codes(tInfo.reading or "") do
						if V12.CORE.normalizeHiraForPool(utf8.char(cp)) == basePicked then
							hit = true
							break
						end
					end
					state.targetMissCount = hit and 0 or ((state.targetMissCount or 0) + 1)
				end
			end
		end
	end
	return picked
end

-- ===== 盗む・運ぶ・逃げる =====
local placeKanji -- 後で定義

-- ===== 空の状態（昼・夜・黄金の空）=====
local isStudioTest = game:GetService("RunService"):IsStudio()
local isNight = false
local isGolden = false
local function applyLighting()
	if isStudioTest then
		-- Studioテストプレイ時のみ常に昼間（ClockTime = 13.5）で固定
		isNight = false
		Lighting:SetAttribute("IsNight", false)
		Lighting.ClockTime = 13.5
		Lighting.Brightness = 2
		Lighting.Ambient = Color3.fromRGB(160, 160, 160)
		Lighting.OutdoorAmbient = Color3.fromRGB(170, 170, 170)
		Lighting.FogColor = Color3.fromRGB(200, 220, 240)
		Lighting.FogEnd = 900
		return
	end
	local goal
	if isGolden then
		goal = { ClockTime = 17.6, Brightness = 2.6,
			Ambient = Color3.fromRGB(255, 190, 110),
			OutdoorAmbient = Color3.fromRGB(255, 200, 120),
			FogColor = Color3.fromRGB(255, 205, 130), FogEnd = 900 }
	elseif isNight then
		-- 旧よりかなり暗い（Brightness 0.7→0.25、霧も濃く）。
		-- ヘッドライトの明かりが少しだけ頼りになる程度。
		goal = { ClockTime = 0, Brightness = 0.25,
			Ambient = Color3.fromRGB(18, 22, 45),
			OutdoorAmbient = Color3.fromRGB(15, 20, 42),
			FogColor = Color3.fromRGB(10, 14, 32), FogEnd = 420 }
	else
		goal = { ClockTime = 13.5, Brightness = 2,
			Ambient = Color3.fromRGB(160, 160, 160),
			OutdoorAmbient = Color3.fromRGB(170, 170, 170),
			FogColor = Color3.fromRGB(200, 220, 240), FogEnd = 900 }
	end
	Lighting:SetAttribute("IsNight", isNight)
	TweenService:Create(Lighting,
		TweenInfo.new(3, Enum.EasingStyle.Sine), goal):Play()
end
Lighting:SetAttribute("IsNight", false)
Lighting.ClockTime = 13.5
Lighting.Brightness = 2
Lighting.Ambient = Color3.fromRGB(160, 160, 160)
Lighting.OutdoorAmbient = Color3.fromRGB(170, 170, 170)
Lighting.FogColor = Color3.fromRGB(200, 220, 240)
Lighting.FogEnd = 900

local function announceAll(text)
	for _, player in ipairs(Players:GetPlayers()) do
		announce(player, text)
	end
end

-- 金の卵（黄金の空のときだけ、ひらがなエリアに低確率で出る）
local goldenNest = nil
local function removeGoldenEgg()
	if goldenNest and goldenNest.eggPart then
		goldenNest.eggPart:Destroy()
		goldenNest.eggPart = nil
		if goldenNest.beam then
			goldenNest.beam:Destroy()
			goldenNest.beam = nil
		end
	end
end

-- 昼150秒 → 夜150秒。数字カウントダウンを出さず、太陽・月の動きと空の色の変化で表現。
-- 夜明けに卵が全部復活する（Studioテストプレイ時は昼固定）。
if not isStudioTest then
	local function lerpNum(a, b, t)
		return a + (b - a) * t
	end
	local function lerpColor(c1, c2, t)
		return c1:Lerp(c2, math.clamp(t, 0, 1))
	end
	local function setSkyState(clockTime, brightness, ambient, outdoor, fogColor, fogEnd)
		Lighting.ClockTime = clockTime % 24
		Lighting.Brightness = brightness
		Lighting.Ambient = ambient
		Lighting.OutdoorAmbient = outdoor
		Lighting.FogColor = fogColor
		Lighting.FogEnd = fogEnd
	end
	task.spawn(function()
		local step = 0.5
		while true do
			-- 昼フェーズ（0..DAY_LENGTH）: 日の出(6.0) → 真昼(12.5) → 夕暮れ(18.2)
			local tDay = 0
			while tDay < DAY_LENGTH do
				if not isGolden then
					local u = math.clamp(tDay / DAY_LENGTH, 0, 1)
					local clock = lerpNum(6.0, 18.2, u)
					local br, amb, out, fog, fogEnd
					if u < 0.18 then
						local k = u / 0.18
						br = lerpNum(1.2, 2.1, k)
						amb = lerpColor(Color3.fromRGB(220, 165, 130), Color3.fromRGB(160, 160, 160), k)
						out = lerpColor(Color3.fromRGB(235, 175, 135), Color3.fromRGB(170, 170, 170), k)
						fog = lerpColor(Color3.fromRGB(240, 195, 155), Color3.fromRGB(200, 220, 240), k)
						fogEnd = lerpNum(750, 900, k)
					elseif u > 0.78 then
						local k = (u - 0.78) / 0.22
						br = lerpNum(2.1, 0.85, k)
						amb = lerpColor(Color3.fromRGB(160, 160, 160), Color3.fromRGB(210, 118, 86), k)
						out = lerpColor(Color3.fromRGB(170, 170, 170), Color3.fromRGB(190, 108, 88), k)
						fog = lerpColor(Color3.fromRGB(200, 220, 240), Color3.fromRGB(180, 105, 86), k)
						fogEnd = lerpNum(900, 620, k)
					else
						br = 2.1
						amb = Color3.fromRGB(160, 160, 160)
						out = Color3.fromRGB(170, 170, 170)
						fog = Color3.fromRGB(200, 220, 240)
						fogEnd = 900
					end
					setSkyState(clock, br, amb, out, fog, fogEnd)
				end
				task.wait(step)
				tDay = tDay + step
			end

			isNight = true
			Lighting:SetAttribute("IsNight", true)
			if isGolden then
				applyLighting()
			end
			announceAll("🌙")
			V12.playSoundAll("night")

			-- 夜フェーズ（0..NIGHT_LENGTH）: 宵(18.2) → 真夜中(24.0) → 明け方(30.0=6.0)
			local tNight = 0
			while tNight < NIGHT_LENGTH do
				if not isGolden then
					local u = math.clamp(tNight / NIGHT_LENGTH, 0, 1)
					local clock = lerpNum(18.2, 30.0, u)
					local br, amb, out, fog, fogEnd
					if u < 0.16 then
						local k = u / 0.16
						br = lerpNum(0.85, 0.25, k)
						amb = lerpColor(Color3.fromRGB(120, 78, 92), Color3.fromRGB(18, 22, 45), k)
						out = lerpColor(Color3.fromRGB(108, 72, 90), Color3.fromRGB(15, 20, 42), k)
						fog = lerpColor(Color3.fromRGB(85, 58, 78), Color3.fromRGB(10, 14, 32), k)
						fogEnd = lerpNum(620, 420, k)
					elseif u > 0.80 then
						local k = (u - 0.80) / 0.20
						br = lerpNum(0.25, 1.15, k)
						amb = lerpColor(Color3.fromRGB(18, 22, 45), Color3.fromRGB(190, 145, 130), k)
						out = lerpColor(Color3.fromRGB(15, 20, 42), Color3.fromRGB(205, 155, 135), k)
						fog = lerpColor(Color3.fromRGB(10, 14, 32), Color3.fromRGB(215, 170, 145), k)
						fogEnd = lerpNum(420, 740, k)
					else
						br = 0.25
						amb = Color3.fromRGB(18, 22, 45)
						out = Color3.fromRGB(15, 20, 42)
						fog = Color3.fromRGB(10, 14, 32)
						fogEnd = 420
					end
					setSkyState(clock, br, amb, out, fog, fogEnd)
				end
				task.wait(step)
				tNight = tNight + step
			end

			isNight = false
			Lighting:SetAttribute("IsNight", false)
			if isGolden then
				applyLighting()
			end
			-- 夜明け: 全部の守り手の追跡は終わり。巣の守り手だけが
			-- 従来通り追い続け、他は自分の場所へ帰る。
			for _, guard in ipairs(guards) do
				local target = guard.target
				if target and carrying[target]
					and not V12.isEggGuard(carrying[target], guard)
					and not guard.extra then
					guard.target = nil
					guard.mode = "idle"
				end
				for i = #guard.queue, 1, -1 do
					local queuedPlayer = guard.queue[i]
					if carrying[queuedPlayer]
						and not V12.isEggGuard(
							carrying[queuedPlayer], guard) then
						table.remove(guard.queue, i)
					end
				end
			end
			for _, nest in ipairs(nests) do
				if not nest.eggPart and not nest.def.noRespawn
					and not nest.def.golden then
					spawnNestEgg(nest)
				end
			end
			V12.relocatePits() -- 夜明けごとに落とし穴の場所が変わる
			announceAll("🌅")
			V12.playSoundAll("dawn")
		end
	end)
end

-- ヘッドライトの向きと点灯: 夜（黄金の空でないとき）だけつき、
-- 進む方向（止まっているときは体の向き）へ少し下向きに照らす。
task.spawn(function()
	while true do
		task.wait()
		local on = isNight and not isGolden
		for player, entry in pairs(V12.headlights) do
			local character = player.Character
			local root = character
				and character:FindFirstChild("HumanoidRootPart")
			local head = character
				and (character:FindFirstChild("Head") or root)
			if not player.Parent or not entry.part.Parent then
				if entry.part then entry.part:Destroy() end
				if entry.lamp then entry.lamp:Destroy() end
				V12.headlights[player] = nil
			elseif root and head then
				entry.light.Enabled = on
				entry.lamp.Material = on and Enum.Material.Neon
					or Enum.Material.SmoothPlastic
				entry.lamp.Color = on
					and Color3.fromRGB(255, 240, 190)
					or Color3.fromRGB(45, 45, 55)
				local vel = root.AssemblyLinearVelocity
				local flat = Vector3.new(vel.X, 0, vel.Z)
				local want
				if flat.Magnitude > 2 then
					want = flat.Unit -- 進む方向
				else
					local look = root.CFrame.LookVector
					look = Vector3.new(look.X, 0, look.Z)
					want = look.Magnitude > 0.1 and look.Unit
						or entry.dir or Vector3.new(0, 0, -1)
				end
				-- 向きはなめらかに追従（急に振り回さない）
				local dir = entry.dir
				if dir and dir:Dot(want) > -0.9 then
					dir = (dir + (want - dir) * 0.35).Unit
				else
					dir = want
				end
				entry.dir = dir
				local origin = head.Position
					+ Vector3.new(0, 0.42, 0) + dir * 0.8
				entry.part.CFrame = CFrame.lookAt(origin,
					origin + dir * 10 + Vector3.new(0, -1.6, 0))
			else
				entry.light.Enabled = false
			end
		end
	end
end)

-- 黄金の空（実時間30分に1度、2分間。🔔鈴でも呼べる）
local GOLDEN_SKY = { token = 0, lastBellAt = -math.huge }
local function startGoldenSky(eggRate)
	if isGolden then
		return false
	end
	isGolden = true
	GOLDEN_SKY.token = GOLDEN_SKY.token + 1
	local token = GOLDEN_SKY.token
	applyLighting()
	announceAll("🌇")
	V12.playSoundAll("golden")
	if math.random() < eggRate then
		if not goldenNest then
			goldenNest = addNest({
				position = Vector3.new(58, 0, -62),
				guardRef = ZONES[1].guard,
				guardKind = ZONES[1].guardKind,
				guardSpeed = ZONES[1].guardSpeed,
				income = ZONES[8].income, -- 最果て
				color = Color3.fromRGB(255, 205, 60),
				kanji = ZONES[8].candidates,
				nestPad = false, golden = true, noRespawn = true,
				noEgg = true,
			})
		end
		if not goldenNest.eggPart then
			spawnNestEgg(goldenNest)
		end
	end
	task.delay(GOLDEN_LENGTH, function()
		if GOLDEN_SKY.token == token then
			isGolden = false
			applyLighting()
			removeGoldenEgg()
		end
	end)
	return true
end
task.spawn(function()
	while true do
		task.wait(GOLDEN_INTERVAL)
		startGoldenSky(GOLDEN_EGG_RATE)
	end
end)

function stealEgg(nest, player)
	if not nest.eggPart then
		return
	end
	local state = playerState[player]
	local cap = V12.carryCap(state)
	if V12.carryCount(player) >= cap then
		announce(player, "🎒 カバンがいっぱい！卵を" .. cap
			.. "個運んでるよ。安全地帯へ持ち帰ろう")
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end

	local egg = nest.eggPart
	nest.eggPart = nil
	if nest.beam then
		nest.beam:Destroy()
		nest.beam = nil
	end
	local entry = { source = nest.source, nest = nest,
		guard = nest.guardRef,
		-- 夜に盗んだ卵はレアが出やすい（代わりにコウモリが出る）
		kanji = pickEggChar(player, nest.def.kanji, nil, nest.def,
			isNight and V12.NIGHT_GLOW or 0),
		eggPart = egg, nightStolen = isNight,
		glowGauge = 0, glowStage = 0, glowWallAt = 0 }
	local carried = carrying[player]
	if carried then
		carried.eggs = carried.eggs or { carried }
		table.insert(carried.eggs, entry)
		-- 2個目以降も光りの段階を主卵に合わせる（見た目もそろえる）
		entry.glowGauge = carried.glowGauge or 0
		entry.glowStage = carried.glowStage or 0
	else
		entry.eggs = { entry }
		carrying[player] = entry
		carried = entry
	end
	local eggIndex = #carried.eggs

	-- 本を今の半分くらいのサイズにして、視界を遮りにくい後ろ寄りの位置にふわふわ浮かせて追従させる
	egg.Anchored = false
	egg.Massless = true
	egg.CanCollide = false
	egg.CanTouch = false
	egg.CanQuery = false
	for _, desc in ipairs(egg:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.CanCollide = false
			desc.CanTouch = false
			desc.CanQuery = false
			desc.Massless = true
		end
	end
	for _, desc in ipairs(egg:GetChildren()) do
		if desc.Name == "BookSpine" or desc.Name == "BookPages"
			or desc.Name == "BookTrimTop" or desc.Name == "BookTrimBottom"
			or desc.Name == "BookGlyphGui" then
			desc:Destroy()
		end
	end
	local carryScale = (nest.eggScale or 1) * 0.30
	egg.Size = egg.Size * 0.30
	V12.decorateBookPart(egg, nest.def.color, carryScale, nest.def.golden)
	local offsets = {
		{ 1.85, 0.85, 1.15 },
		{ -1.85, 0.85, 1.15 },
		{ 2.25, 1.45, 0.85 },
		{ -2.25, 1.45, 0.85 },
		{ 1.95, 0.25, 1.45 },
	}
	local offset = offsets[math.min(eggIndex, #offsets)]
	local baseVec = Vector3.new(offset[1], offset[2], offset[3])
	local currentVec = baseVec
	local weld = Instance.new("Weld")
	weld.Name = "CarryBookWeld"
	weld.Part0 = root
	weld.Part1 = egg
	weld.C0 = CFrame.new(baseVec)
	weld.Parent = egg
	player:SetAttribute("CarryCount", eggIndex)
	task.spawn(function()
		local phase = eggIndex * 1.15
		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		rayParams.IgnoreWater = true
		while weld and weld.Parent and egg and egg.Parent and root and root.Parent do
			-- 壁や木・オブジェクトの近くでは本をキャラ側に寄せて引っかかり・はみ出しを防ぐ
			rayParams.FilterDescendantsInstances = { character, egg }
			local desiredWorld = root.CFrame:PointToWorldSpace(baseVec)
			local dirWorld = desiredWorld - root.Position
			local targetVec = baseVec
			if dirWorld.Magnitude > 0.2 then
				local hit = workspace:Raycast(root.Position, dirWorld, rayParams)
				if hit then
					local safeDist = math.max(0.85, hit.Distance - 0.45)
					local clampedWorld = root.Position + dirWorld.Unit * safeDist
					targetVec = root.CFrame:PointToObjectSpace(clampedWorld)
				end
			end
			currentVec = currentVec:Lerp(targetVec, 0.28)
			local t = os.clock()
			local bob = math.sin(t * 2.8 + phase) * 0.15
			local tilt = math.sin(t * 2.0 + phase) * 0.06
			weld.C0 = CFrame.new(currentVec + Vector3.new(0, bob, 0)) * CFrame.Angles(0, tilt, tilt * 0.45)
			task.wait(0.03)
		end
	end)
	if (entry.glowStage or 0) > 0 then
		V12.applyGlowVisual(egg, entry.glowStage,
			nest.def and nest.def.golden)
	end
	local prompt = egg:FindFirstChildOfClass("ProximityPrompt")
	if prompt then prompt.Enabled = false end

	-- 守り手が追いかけてくる！（他を追っていたら順番待ち）
	-- 夜はそのエリアだけでなく全部の守り手が追いかけてくる
	-- （2026-12-28 達也「夜は、盗んだら全部の敵が追いかけて
	-- くるくらいでいいな」）。遠くの守り手は到着まで時間が
	-- かかる。安全地帯に入る・捕まる・夜明けで止まる。
	local function sendGuard(guard)
		if not guard.target then
			guard.target = player
			guard.anger = 0
			guard.mode = "chase"
			guard.chargeAt = os.clock()
				+ math.random(guard.chargeMin, guard.chargeMax)
			guard.lastSeen = root.Position
		elseif guard.target ~= player then
			local queued = false
			for _, queuedPlayer in ipairs(guard.queue) do
				if queuedPlayer == player then
					queued = true
				end
			end
			if not queued then
				table.insert(guard.queue, player)
			end
		end
	end
	if isNight then
		for _, guard in ipairs(guards) do
			if not guard.extra then
				sendGuard(guard)
			end
		end
	elseif nest.guardRef then
		sendGuard(nest.guardRef)
	end
	if eggIndex >= 5 then
		announce(player, "マジか！？")
	elseif eggIndex == 4 then
		announce(player, "超重い!")
	elseif eggIndex == 3 then
		announce(player, "重い！")
	elseif eggIndex == 2 then
		announce(player, "少し重い…")
	else
		announce(player, "基地へ急げ！")
	end
	applySpeed(player) -- 卵の重さで少し遅くなる
	V12.playSound(player, "steal")
	-- v16: 全エリアで本が無限に湧く（ひらがなエリア2.5秒／その他エリア8秒後に再出現）
	if nest.def and not nest.def.noRespawn and not nest.def.golden then
		local zIdx = zoneIndexAtX(nest.def.position.X, nest.def.position.Z)
		local respawnWait = (zIdx == 1) and 2.5 or 8
		task.delay(respawnWait, function()
			if not nest.eggPart then
				spawnNestEgg(nest)
			end
		end)
	end
end

local function endCarry(player, success)
	local carried = carrying[player]
	if not carried then
		return
	end
	carrying[player] = nil
	player:SetAttribute("CarryCount", 0)
	local eggs = carried.eggs or { carried }
	for _, egg in ipairs(eggs) do
		if egg.eggPart then
			egg.eggPart:Destroy()
		end
	end
	applySpeed(player) -- 重さがなくなって速さが戻る
	for _, guard in ipairs(guards) do
		if guard.target == player then
			guard.target = nil
			guard.mode = "idle"
		end
		for i = #guard.queue, 1, -1 do
			if guard.queue[i] == player then
				table.remove(guard.queue, i)
			end
		end
	end
	if success then
		-- 運んでいた卵全部が孵化する（かばんで複数運んだ分も）
		for _, eggEntry in ipairs(eggs) do
		local gauge = eggEntry.glowGauge or 0
		local kanji = eggEntry.kanji
		-- 光った卵は孵化前に上振れ再抽選。ほしい文字・合言葉素材が
		-- 出たらそちらに替わる。元の方がほしい文字なら替えない
		-- （光って損をすることはない）。夜に盗んだ卵と、花火の幸運が
		-- 効いている間も、同じように上振れのチャンスがある。
		local bonusGlow = (eggEntry.nightStolen and V12.NIGHT_GLOW or 0)
			+ V12.luckGlow(player)
		if (gauge >= V12.GLOW_STAGES[1] or bonusGlow > 0)
			and eggEntry.nest and eggEntry.nest.def
			and eggEntry.nest.def.kanji
			and math.random() < math.min(0.65,
				gauge * 0.7 + bonusGlow * 0.7) then
			local needed, gateNeeded = neededChars(player)
			local again = pickEggChar(player,
				eggEntry.nest.def.kanji, gauge, eggEntry.nest.def,
				eggEntry.nightStolen and V12.NIGHT_GLOW or 0)
			local againGood = gateNeeded[again[1]]
				or needed[again[1]]
			local origGood = gateNeeded[kanji[1]]
				or needed[kanji[1]]
			if againGood or not origGood then
				kanji = again
			end
		end
		placeKanji(player, eggEntry.source, kanji, gauge,
			eggEntry.nightStolen and V12.NIGHT_GLOW or 0)
		end
	end
end

-- 草むらの中か
local function inGrass(position)
	for _, patch in ipairs(grassPatches) do
		local dx, dz = position.X - patch.x, position.Z - patch.z
		if dx * dx + dz * dz < patch.r * patch.r
			and position.Y < 9 then
			return true
		end
	end
	return false
end

-- 障害物との衝突解決（押し出して回り込む）。ぶつかったらtrueと法線を返す
local function resolveObstacles(guard, position)
	local hit = false
	local hitNormal = nil
	for _, obstacle in ipairs(obstacles) do
		local dx, dz = position.X - obstacle.x, position.Z - obstacle.z
		local minDist = obstacle.r + guard.radius * 0.8
		local distSq = dx * dx + dz * dz
		if distSq < minDist * minDist and distSq > 0.001 then
			local dist = math.sqrt(distSq)
			position = Vector3.new(
				obstacle.x + dx / dist * minDist, position.Y,
				obstacle.z + dz / dist * minDist)
			hit = true
			hitNormal = Vector3.new(dx / dist, 0, dz / dist)
		end
	end
	return position, hit, hitNormal
end

-- 守り手から目標への直線が「狭い隙間の壁」に遮られていたら、
-- 壁沿いに回り込むための中継点を返す（遮られていなければnil）。
-- 隙間はプレイヤー専用で守り手は通れないので、隙間の方向へ壁沿いに
-- 進みつつ、実際に越えられる壁の端（南北どちらか近い方）を回る。
-- 中継点は「隙間寄りの壁沿いの点」→「壁の端の外側」の順に選ばれる:
-- まず壁に沿って隙間／端のうち目標に近い方へ寄り、端を越えたら直行する。
local function wallDetour(guard, fromPos, targetPos)
	for _, wall in ipairs(walls) do
		if wall.axis == "z" then
			local sideFrom = fromPos.Z - wall.wallZ
			local sideTo = targetPos.Z - wall.wallZ
			if sideFrom * sideTo < 0 then
				local t = (wall.wallZ - fromPos.Z) / (targetPos.Z - fromPos.Z)
				local crossX = fromPos.X + (targetPos.X - fromPos.X) * t
				local blocked = false
				for _, seg in ipairs(wall.segments) do
					if crossX >= seg.x1 - guard.radius
						and crossX <= seg.x2 + guard.radius then
						blocked = true
						break
					end
				end
				if blocked then
					local clear = guard.radius + 4
					local best, bestCost = nil, math.huge
					for _, endX in ipairs({ wall.xMin - clear, wall.xMax + clear }) do
						local waypoint = Vector3.new(endX, targetPos.Y, wall.wallZ)
						local cost = (waypoint - fromPos).Magnitude
							+ (targetPos - waypoint).Magnitude
						if cost < bestCost then
							best, bestCost = waypoint, cost
						end
					end
					return best
				end
			end
		else
			local sideFrom = fromPos.X - wall.x
			local sideTo = targetPos.X - wall.x
			if sideFrom * sideTo < 0 then -- 壁を挟んでいる
				local t = (wall.x - fromPos.X) / (targetPos.X - fromPos.X)
				local crossZ = fromPos.Z + (targetPos.Z - fromPos.Z) * t
				local blocked = false
				for _, seg in ipairs(wall.segments) do
					if crossZ >= seg.z1 - guard.radius
						and crossZ <= seg.z2 + guard.radius then
						blocked = true
						break
					end
				end
				if blocked then
					-- 回り込めるのは壁の端だけ。両端のうち
					-- 「自分→端→目標」が短い方を選ぶ（隙間が近い側の端が
					-- 自然に選ばれやすく、壁沿いに隙間方向へ進む動きになる）
					local clear = guard.radius + 4
					local best, bestCost = nil, math.huge
					for _, endZ in ipairs({ wall.zMin - clear, wall.zMax + clear }) do
						local waypoint = Vector3.new(wall.x, targetPos.Y, endZ)
						local cost = (waypoint - fromPos).Magnitude
							+ (targetPos - waypoint).Magnitude
						if cost < bestCost then
							best, bestCost = waypoint, cost
						end
					end
					return best
				end
			end
		end
	end
	return nil
end

-- 怒った守り手が増える: 光り段階2以上か怒りほぼ最大のまま逃げ回り
-- 続けると、地面から追加の守り手（同エリアの動物）が生まれて一緒に
-- 追いかけてくる。追加は少し遅く、突進の間隔も長め。追跡が終われば
-- （安全地帯・捕獲・落とし穴・草むらで見失う等）地面に消える。
-- 対象はそのプレイヤーだけ（複数プレイヤーでも混ざらない）。
local function dustBurst(position)
	for _ = 1, 7 do
		local dust = makePart("GuardDust",
			Vector3.new(2.5, 1.6, 2.5),
			position + Vector3.new(math.random(-4, 4), 0.8,
				math.random(-4, 4)),
			Color3.fromRGB(150, 118, 82), world)
		dust.Shape = Enum.PartType.Ball
		dust.CanCollide = false
		dust.CanQuery = false
		dust.CanTouch = false
		dust.Transparency = 0.35
		task.spawn(function()
			for step = 1, 8 do
				task.wait(0.07)
				if not dust.Parent then
					return
				end
				dust.Size = dust.Size * 1.22
				dust.Position = dust.Position
					+ Vector3.new(0, 0.55, 0)
				dust.Transparency = 0.35 + step * 0.08
			end
			dust:Destroy()
		end)
	end
end

local function spawnExtraGuard(parent, player, now)
	local body = parent.model.PrimaryPart
	local character = player.Character
	local root = character
		and character:FindFirstChild("HumanoidRootPart")
	if not body or not root then
		return
	end
	-- 挟み撃ち: 本家が後ろから追い、追加はプレイヤーの進行方向の
	-- 正面・斜め前から生まれて回り込む（2026-12-28 達也「守りては
	-- 挟み撃ちとかされたらびっくりしそう」）。1体目は正面（pincer）、
	-- 2体目は斜め前（flank）。横へ逃げれば抜けられる余地は残す。
	local existing = 0
	for _, other in ipairs(guards) do
		if other.extra and other.parentGuard == parent then
			existing = existing + 1
		end
	end
	local role = existing == 0 and "pincer" or "flank"
	local vel = root.AssemblyLinearVelocity
	local moveDir = Vector3.new(vel.X, 0, vel.Z)
	if moveDir.Magnitude < 3 then
		moveDir = root.Position - body.Position
		moveDir = Vector3.new(moveDir.X, 0, moveDir.Z)
	end
	moveDir = moveDir.Magnitude > 0.1 and moveDir.Unit
		or Vector3.new(-1, 0, 0)
	local side = Vector3.new(-moveDir.Z, 0, moveDir.X)
	local sign = math.random() < 0.5 and 1 or -1
	local pos
	if role == "pincer" then
		pos = root.Position + moveDir * 27 + side * sign * 7
	else
		pos = root.Position + moveDir * 19 - side * sign * 17
	end
	if (pos - root.Position).Magnitude < 18 then
		pos = root.Position + moveDir * 24 + side * sign * 10
	end
	pos = Vector3.new(
		math.clamp(pos.X, -60, 1220),
		groundHeight(pos.X, pos.Z) + 4
			- (GUARD_SPECS[parent.kind] or GUARD_SPECS.dog).size,
		math.clamp(pos.Z, -100, 100))
	local extra = {
		tier = parent.tier,
		turnRate = parent.turnRate * 0.9,
		accel = parent.accel,
		chargeMin = parent.chargeMin * 1.5,
		chargeMax = parent.chargeMax * 1.5,
		chargeMult = parent.chargeMult,
		windupTime = parent.windupTime + 0.15,
		stunTime = parent.stunTime,
		catchRadius = parent.catchRadius,
		grassLoseDist = parent.grassLoseDist,
		searchTime = parent.searchTime,
		kind = parent.kind,
		speed = parent.speed * V12.EXTRA_GUARD_SPEED,
		model = makeGuard(parent.kind, pos),
		home = pos, vel = Vector3.zero,
		heading = (root.Position - pos).Magnitude > 0.1
			and Vector3.new(root.Position.X - pos.X, 0,
				root.Position.Z - pos.Z).Unit or parent.heading,
		target = player, queue = {},
		mode = "rising", modeUntil = now + 0.9,
		chargeAt = now + math.random(parent.chargeMin,
			parent.chargeMax) + 3,
		chargeDir = nil, lastSeen = root.Position, searchUntil = 0,
		stuckTime = 0, lastPos = nil, detourUntil = 0,
		detourTarget = nil, navBlocked = false,
		radius = parent.radius,
		anger = 0.6, angerMax = parent.angerMax,
		catchupMax = parent.catchupMax * 0.7,
		angerShown = -1, baseColor = parent.baseColor,
		extra = true, parentGuard = parent,
		extraRole = role, flankSign = sign,
		chaseTime = (parent.chaseTime or 0) * 0.7,
	}
	local moodGui = extra.model.PrimaryPart:FindFirstChild("GuardMood")
	extra.mood = moodGui and moodGui:FindFirstChild("Mood")
	if extra.mood then
		extra.mood.Text = "💢"
	end
	table.insert(guards, extra)
	dustBurst(Vector3.new(pos.X, groundHeight(pos.X, pos.Z) + 1, pos.Z))
end

-- 追跡が終わった追加の守り手は地面に沈んで消える
local function despawnExtraGuards()
	for i = #guards, 1, -1 do
		local guard = guards[i]
		if guard.extra then
			local parent = guard.parentGuard
			local carried = guard.target and carrying[guard.target]
			local alive = carried and carried.guard == parent
				and parent.target == guard.target
			if not alive then
				table.remove(guards, i)
				local model = guard.model
				local body = model.PrimaryPart
				if body then
					dustBurst(Vector3.new(body.Position.X,
						groundHeight(body.Position.X,
							body.Position.Z) + 1, body.Position.Z))
				end
				task.spawn(function()
					for _ = 1, 10 do
						task.wait(0.06)
						if not model.Parent then
							return
						end
						local pivot = model:GetPivot()
						model:PivotTo(pivot
							+ Vector3.new(0, -0.9, 0))
					end
					model:Destroy()
				end)
			end
		end
	end
end

-- 守り手の動き
-- 技量要素: 慣性と旋回限界（切り返しが効く）、障害物で回り込む、
-- 川で大きく遅くなる、予備動作つき突進（避ければ空振り・壁で気絶）、
-- 草むらで見失う。夜は逆に強くなる（速い・怒りやすい・
-- 捕獲範囲が広い・草むらでも見失いにくい）。
task.spawn(function()
	while true do
		local deltaTime = task.wait(0.05)
		local now = os.clock()
		despawnExtraGuards()
		for _, guard in ipairs(guards) do
			local body = guard.model.PrimaryPart
			local sleeping = guard.sleepUntil ~= nil
				and now < guard.sleepUntil
			-- 次の運搬者を追う
			if not guard.target then
				while #guard.queue > 0 do
					local nextPlayer = table.remove(guard.queue, 1)
					if carrying[nextPlayer]
						and (V12.isEggGuard(
								carrying[nextPlayer], guard)
							or (isNight
								and carrying[nextPlayer].nightStolen)) then
						guard.target = nextPlayer
						guard.anger = 0
						guard.mode = "chase"
						guard.chargeAt = now + math.random(guard.chargeMin, guard.chargeMax)
						break
					end
				end
			end

			local targetPosition = guard.home
			local speed = guard.speed * 0.8
			local chasing = false
			local hidden = false
			local angerFactor = 1
			local catchupFactor = 0
			if guard.target then
				local character = guard.target.Character
				local root = character
					and character:FindFirstChild("HumanoidRootPart")
				if root and carrying[guard.target] then
					chasing = true
					speed = guard.speed
					if isNight then
						speed = speed * V12.NIGHT_GUARD_SPEED -- 夜は強い
					end
					targetPosition = root.Position + Vector3.new(0, 1, 0)
					local nestDef = carrying[guard.target].nest
						and carrying[guard.target].nest.def
					local shelter = nestDef and nestDef.shelter
					local inShelter = shelter
						and root.Position.X > shelter.minX
						and root.Position.X < shelter.maxX
						and root.Position.Z > shelter.minZ
						and root.Position.Z < shelter.maxZ
						and root.Position.Y < 13
					if inShelter then
						targetPosition = shelter.wait
					elseif inGrass(root.Position)
						and (body.Position - root.Position).Magnitude
							> guard.grassLoseDist
								* (isNight and V12.NIGHT_GRASS_MULT or 1) then
						-- 草むらで見失った。最後に見た場所を探す
						hidden = true
						targetPosition = guard.lastSeen or root.Position
						if (body.Position - targetPosition).Magnitude < 7 then
							if guard.searchUntil == 0 then
								guard.searchUntil = now + guard.searchTime
							elseif now > guard.searchUntil then
								-- 諦めた（運搬は続いている）
								guard.target = nil
								guard.mode = "idle"
								guard.searchUntil = 0
								chasing = false
								targetPosition = guard.home
							end
						end
					else
						guard.lastSeen = root.Position
						guard.searchUntil = 0
					end
					-- 追加守り手は一列に追わず、進行方向の先へ回り込む
					-- （挟み撃ち）。本家が後ろ、追加が正面・斜め前。
					-- 近づいたら直接捕まえに来る。横へ逃げれば抜けられる。
					if guard.extra and not hidden and not inShelter then
						local vel = root.AssemblyLinearVelocity
						local moveDir = Vector3.new(vel.X, 0, vel.Z)
						local distToPlayer = (body.Position
							- root.Position).Magnitude
						if moveDir.Magnitude > 3
							and distToPlayer > 13 then
							moveDir = moveDir.Unit
							local sideDir = Vector3.new(
								-moveDir.Z, 0, moveDir.X)
							if guard.extraRole == "flank" then
								targetPosition = root.Position
									+ moveDir * 13
									+ sideDir * (guard.flankSign or 1) * 13
							else -- pincer: 正面で待ち伏せ気味に回り込む
								targetPosition = root.Position
									+ moveDir * 19
									+ sideDir * (guard.flankSign or 1) * 5
							end
							targetPosition = Vector3.new(
								math.clamp(targetPosition.X, -55, 1225),
								root.Position.Y + 1,
								math.clamp(targetPosition.Z, -102, 102))
						end
						-- 本家と重なって一列にならないよう、近すぎたらずれる
						local parentBody = guard.parentGuard
							and guard.parentGuard.model.PrimaryPart
						if parentBody then
							local away = body.Position - parentBody.Position
							away = Vector3.new(away.X, 0, away.Z)
							if away.Magnitude > 0.1
								and away.Magnitude < 11 then
								targetPosition = targetPosition
									+ away.Unit * (11 - away.Magnitude)
							end
						end
					end
					-- 怒りの更新: 普通に安全地帯（西）へ逃げるだけでは
					-- 怒らず、ただ追いかけるだけ。からかう行動で一気に
					-- 怒る: 逆向き（東／守り手の方へ走る）、近くで止まる、
					-- 近くをぐるぐる回る・すれ違う。横への迂回は少しだけ。
					-- 草むら・避難所・気絶・笛の眠りでは約3.5秒で冷める。
					-- 予備動作・突進中は溜まらない（回避が報われる）。
					-- 卵を光らせるには西へ進まず逃げ回る必要があるので、
					-- 光らせるほど怒らせるリスクも背負う形になる。
					local flatDx = body.Position.X - root.Position.X
					local flatDz = body.Position.Z - root.Position.Z
					local flatDist = math.sqrt(
						flatDx * flatDx + flatDz * flatDz)
					local vel = root.AssemblyLinearVelocity
					local flatSpeed = math.sqrt(
						vel.X * vel.X + vel.Z * vel.Z)
					-- 帰り道の向き: 本体は西、アルファベットは北
					local westward = flatSpeed > 1
						and ((root.Position.Z < -110)
							and vel.Z / flatSpeed
							or -vel.X / flatSpeed) or 0
					local humanoid = character
						and character:FindFirstChildOfClass("Humanoid")
					local climbing = humanoid
						and humanoid:GetState()
							== Enum.HumanoidStateType.Climbing
					local targetState = playerState[guard.target]
					local flying = targetState
						and (targetState.flyUntil or 0) > now
					-- 止まっている時間（少しの停止は許す。ツタ登り・
					-- 飛行中はからかい扱いしない）
					if flatSpeed < 2 and not climbing and not flying then
						guard.stopTime = (guard.stopTime or 0) + deltaTime
					else
						guard.stopTime = 0
					end
					-- からかい判定と怒りの溜まる速さ（/秒）
					local teaseRate = 0
					if not climbing and not flying then
						local toGuardX = flatDist > 0.1
							and flatDx / flatDist or 0
						local toGuardZ = flatDist > 0.1
							and flatDz / flatDist or 0
						local towardGuard = flatSpeed > 4
							and (vel.X * toGuardX + vel.Z * toGuardZ)
								/ flatSpeed or 0
						local reverseRun = (root.Position.Z < -110)
							and vel.Z < -4
							or (root.Position.Z > 110) and vel.Z > 4
							or (math.abs(root.Position.Z) <= 110)
								and vel.X > 4
						if flatDist <= 50 and (reverseRun
							or towardGuard > 0.55) then
							-- 逆向き／守り手の方へ走る
							teaseRate = math.max(teaseRate, 0.34)
						end
						if flatDist <= 32
							and (guard.stopTime or 0) > 0.6 then
							-- 近くで止まってからかう
							teaseRate = math.max(teaseRate, 0.42)
						end
						if flatDist <= 18 and flatSpeed >= 4
							and westward < 0.35 then
							-- 近くをぐるぐる回る・すれ違う
							teaseRate = math.max(teaseRate, 0.3)
						end
						if teaseRate > 0 then
							-- 近いほど一気に怒る
							teaseRate = teaseRate
								* (1 + math.clamp(
									(25 - flatDist) / 25, 0, 1))
								* (isNight and V12.NIGHT_TEASE_MULT or 1) -- 夜は怒りやすい
						end
					end
					local calmFlee = westward >= 0.5 and flatSpeed >= 6
					guard.teaseFactor = teaseRate > 0 and 1
						or (calmFlee and 0 or 0.25)
					if sleeping or hidden or inShelter
						or guard.mode == "stun" then
						guard.anger = math.max(0,
							guard.anger - deltaTime / 3.5)
						guard.teaseFactor = 0
					elseif guard.mode == "windup"
						or guard.mode == "charge" then
						-- 止まっている／突進中は怒りが増えない
					elseif teaseRate > 0 then
						guard.anger = math.min(1,
							guard.anger + deltaTime * teaseRate)
					elseif calmFlee then
						-- 普通に逃げるだけでは怒らない（ゆっくり冷める）
						guard.anger = math.max(0,
							guard.anger - deltaTime / 8)
					elseif flatDist <= 25 then
						-- 横への迂回などは少しだけ溜まる
						guard.anger = math.min(1, guard.anger
							+ deltaTime
								* math.clamp((25 - flatDist) / 15, 0, 1)
								/ 24)
					elseif flatDist > 30 then
						guard.anger = math.max(0,
							guard.anger - deltaTime / 3.5)
					end
					if guard.anger >= 0.95
						and now - (guard.angerSoundAt or 0) > 12 then
						guard.angerSoundAt = now
						V12.playSound(guard.target, "anger")
					end
					angerFactor = 1 + guard.anger * guard.angerMax
					-- 追いつき: 距離45から110にかけて上限まで。
					-- 安全地帯が近づいたら効かせない（逃げ切りを尊重）。
					if not hidden and not inShelter
						and flatDist > 45
						and root.Position.X > SAFE_X + 60 then
						catchupFactor = guard.catchupMax
							* math.clamp((flatDist - 45) / 65, 0, 1)
					end
					speed = speed * (angerFactor + catchupFactor)
					-- 追跡が長引くほど速くなる（距離が開いても下がらない。
					-- 草むら・避難所・気絶・眠りではゆっくり冷める）
					if guard.chaseTarget ~= guard.target then
						guard.chaseTarget = guard.target
						guard.chaseTime = guard.extra
							and (guard.chaseTime or 0) or 0
					end
					if sleeping or hidden or inShelter
						or guard.mode == "stun" then
						guard.chaseTime = math.max(0,
							(guard.chaseTime or 0) - deltaTime * 0.5)
					elseif (guard.teaseFactor or 0.25) <= 0 then
						-- 普通に逃げるだけでは加速しない（ゆっくり冷める）
						guard.chaseTime = math.max(0,
							(guard.chaseTime or 0) - deltaTime * 0.5)
					else
						-- からかうほど速く、横への迂回はゆっくり進む
						guard.chaseTime = (guard.chaseTime or 0)
							+ deltaTime
								* (guard.teaseFactor >= 1 and 1.5
									or guard.teaseFactor)
					end
					local ramp = math.clamp(
						((guard.chaseTime or 0) - V12.ENDURANCE_START)
							/ (V12.ENDURANCE_FULL - V12.ENDURANCE_START),
						0, 1)
					guard.enduranceRamp = ramp
					if ramp > 0 then
						local state = playerState[guard.target]
						local playerSpeed = getEffectiveBaseSpeed()
						if state then
							local cap = speedCapOf(state.training)
							playerSpeed = math.min(cap,
								getEffectiveBaseSpeed()
									+ trainingLevelOf(state.training)
										* SPEED_PER_LEVEL
									+ state.shoe * 2
									+ (state.legLevel or 0))
							local accDef = state.equippedAccessory
								and V12.ACCESSORIES[state.equippedAccessory]
							if accDef then
								playerSpeed = playerSpeed
									+ math.min(2, accDef.bonus)
							end
							if (state.speedBoostUntil or 0) > now then
								playerSpeed = playerSpeed + 4
							end
						end
						-- 通常速度への上乗せと、プレイヤーより速い下限の
						-- 大きい方まで、時間をかけて上がっていく
						local boosted = speed
							* (1 + V12.ENDURANCE_MULT * ramp)
						local floorSpeed = speed + (playerSpeed
							* V12.ENDURANCE_CAP - speed) * ramp
						speed = math.max(boosted, floorSpeed, speed)
					end
					-- 光る卵: 守り手が近くにいる間、少しずつ光りが溜まる。
					-- 安全地帯へまっすぐ走るだけではほとんど溜まらず、
					-- ぐるぐる逃げ回る（西へ進んでいない）ほど溜まる。
					do
						local carried = carrying[guard.target]
						if carried and not sleeping
							and not guard.extra
							and guard == carried.guard
							and guard.mode ~= "stun" then
							if hidden and not carried.wasHidden then
								V12.addGlow(guard.target,
									V12.GLOW_GRASS_BONUS)
							end
							if inShelter and not carried.wasShelter then
								V12.addGlow(guard.target,
									V12.GLOW_SHELTER_BONUS)
							end
							carried.wasHidden = hidden
							carried.wasShelter = inShelter
							if not hidden and not inShelter
								and flatDist <= V12.GLOW_NEAR_DIST then
								local closeness = 1
									- flatDist / V12.GLOW_NEAR_DIST
								local vel = root.AssemblyLinearVelocity
								local flatSpeed = math.sqrt(
									vel.X * vel.X + vel.Z * vel.Z)
								-- 西（安全地帯）へまっすぐ進むほど溜まりにくい
								local westward = flatSpeed > 1
									and math.clamp(
										(root.Position.Z < -110)
											and vel.Z / flatSpeed
											or -vel.X / flatSpeed,
										0, 1)
									or 0
								local factor = 1 - 0.8 * westward
								V12.addGlow(guard.target,
									deltaTime * V12.GLOW_NEAR_RATE
										* (0.35 + 0.65 * closeness)
										* factor
										-- 怒らせるほど光りも少し速く溜まる
										* (1 + guard.anger * 0.5))
							end
						end
					end
					if nestDef and nestDef.guardY then
						targetPosition = Vector3.new(targetPosition.X,
							nestDef.guardY, targetPosition.Z)
					end
				-- 手を伸ばす: 近くに来たら前足を伸ばして捕まえようとする。
				-- その瞬間だけ、正面にいる場合に限り捕獲範囲が少し広がる。
				if chasing and not inShelter and not hidden
					and not sleeping and guard.mode == "chase"
					and flatDist > guard.catchRadius + 0.5
					and flatDist < guard.catchRadius + 5
					and now >= (guard.reachCooldownUntil or 0) then
					guard.reachUntil = now + V12.REACH_TIME
					guard.reachCooldownUntil = now
						+ math.max(2.2, 3.4 - 0.15 * guard.tier)
				end
				local reachActive = (guard.reachUntil or 0) > now
				local toPlayer = root.Position - body.Position
				toPlayer = Vector3.new(toPlayer.X, 0, toPlayer.Z)
				local inFront = toPlayer.Magnitude < 0.1
					or guard.heading:Dot(toPlayer.Unit) > 0.2
				local effectiveCatch = guard.catchRadius
					+ (isNight and V12.NIGHT_CATCH_BONUS or 0)
					+ (reachActive and inFront and V12.REACH_BONUS or 0)
				if chasing and not inShelter and not hidden
					and not sleeping
						and guard.mode ~= "stun"
						and guard.mode ~= "rising"
						and (body.Position - root.Position).Magnitude < effectiveCatch then
						local caught = guard.target
						local caughtState = playerState[caught]
						if caughtState and caughtState.shield then
							-- 🛡️ まもりのお守り: 1回だけ卵を落とさない。
							-- 守り手は弾かれて少し気絶する（逃げる隙）
							caughtState.shield = false
							guard.mode = "stun"
							guard.modeUntil = now + 2.5
							guard.vel = Vector3.zero
							guard.anger = 0
							announce(caught,
								"🛡️ まもりのお守りが光った！卵を落とさなかった！")
							V12.playSound(caught, "shield")
							task.spawn(savePlayer, caught)
						else
						endCarry(caught, false)
						announce(caught, "捕まっちゃった！卵を落としちゃった…")
						V12.playSound(caught, "caught")
						local baseIndex = playerBase[caught]
						if baseIndex and root then
							root.CFrame = CFrame.new(
								bases[baseIndex].center
									+ Vector3.new(21, 4, 7))
						end
						chasing = false
						targetPosition = guard.home
						end
					end
					-- ギリギリ回避（ニアミス）ボーナス：捕獲圏のすぐ外をすり抜けて離脱したら光りが大きく溜まる
					do
						local nmCarried = guard.target and carrying[guard.target]
						if nmCarried and chasing and not sleeping and not inShelter and not hidden
							and guard.mode ~= "stun" and guard.mode ~= "rising" then
							local enterDist = effectiveCatch + V12.GLOW_NEARMISS_RANGE
							local exitDist = enterDist + V12.GLOW_NEARMISS_ESCAPE
							if flatDist <= enterDist then
								nmCarried.nearMissArmedAt = now
							elseif nmCarried.nearMissArmedAt
								and flatDist >= exitDist
								and (now - nmCarried.nearMissArmedAt) <= 3.5
								and (now - (nmCarried.nearMissCoolAt or 0)) >= V12.GLOW_NEARMISS_COOLDOWN then
								nmCarried.nearMissArmedAt = nil
								nmCarried.nearMissCoolAt = now
								V12.addGlow(guard.target, V12.GLOW_NEARMISS_BONUS)
								V12.playSound(guard.target, "nearMiss")
								announce(guard.target, "ギリギリ回避！")
								for _, nmEgg in ipairs(nmCarried.eggs or { nmCarried }) do
									if nmEgg.eggPart and nmEgg.eggPart.Parent then
										local burst = nmEgg.eggPart:FindFirstChild("NearMissBurst")
										if not burst then
											burst = Instance.new("Sparkles")
											burst.Name = "NearMissBurst"
											burst.SparkleColor = Color3.fromRGB(255, 245, 150)
											burst.Parent = nmEgg.eggPart
										end
										local bRef = burst
										task.delay(0.85, function()
											if bRef and bRef.Parent then bRef:Destroy() end
										end)
									end
								end
							end
						end
					end
				else
					guard.target = nil
					guard.mode = "idle"
				end
			end

			-- ガラクタを持っている人が近くにいると、そちらへ寄る
			if not sleeping and guard.mode ~= "stun"
				and guard.mode ~= "rising" then
				local bestRoot, bestDist
				for _, other in ipairs(Players:GetPlayers()) do
					local otherState = playerState[other]
					local bag = otherState and otherState.bagItems
					if other ~= guard.target and bag
						and ((bag.can or 0) + (bag.gum or 0)
							+ (bag.squeeze or 0)) > 0 then
						local char = other.Character
						local root = char and char:FindFirstChild(
							"HumanoidRootPart")
						if root and root.Position.X > SAFE_X then
							local dist = (body.Position
								- root.Position).Magnitude
							if dist < 100
								and (not bestDist or dist < bestDist) then
								bestRoot, bestDist = root, dist
							end
						end
					end
				end
				if bestRoot then
					targetPosition = bestRoot.Position
						+ Vector3.new(0, 1, 0)
					chasing = true
					speed = guard.speed
						* (isNight and V12.NIGHT_GUARD_SPEED or 1)
					if guard.mode == "idle" then
						guard.mode = "chase"
					end
				end
			end

			if not chasing then
				-- 自分の場所から遠いときは速く帰る（夜に全員で
				-- 追いかけたあと、昼の守りが空にならないように）
				local homeDist = (body.Position - guard.home).Magnitude
				if homeDist > 60 then
					speed = guard.speed * 1.6
				end
				guard.chaseTime = 0
				guard.chaseTarget = nil
				guard.enduranceRamp = 0
				guard.anger = math.max(0,
					guard.anger - deltaTime / 3.5)
				angerFactor = 1 + guard.anger * guard.angerMax
			end

			-- 壁を挟んでいたら、壁沿いに端へ回り込む中継点を目指す
			-- （壁を挟んで止まってしまう勝利確定を防ぐ）
			local moveTarget = targetPosition
			local detour = nil
			if guard.mode ~= "charge" and guard.mode ~= "windup"
				and guard.mode ~= "stun" then
				detour = wallDetour(guard, body.Position, targetPosition)
			end
			guard.navBlocked = detour ~= nil
			-- 壁の隙間で振り切った（守り手が壁に遮られた）ら光りが増える。
			-- 連発防止に8秒の間隔を置く。
			if guard.navBlocked and chasing and guard.target
				and carrying[guard.target]
				and not carrying[guard.target].wasNavBlocked
				and now - (carrying[guard.target].glowWallAt or 0) > 8
				and (body.Position
					- (guard.lastSeen or body.Position)).Magnitude < 55 then
				carrying[guard.target].glowWallAt = now
				V12.addGlow(guard.target, V12.GLOW_WALL_BONUS)
			end
			if guard.target and carrying[guard.target] then
				carrying[guard.target].wasNavBlocked = guard.navBlocked
			end
			if detour then
				moveTarget = detour
				guard.detourTarget = nil -- 壁の回り込みが優先
			elseif guard.detourTarget and now < guard.detourUntil then
				moveTarget = guard.detourTarget -- スタック脱出中
				if (body.Position - moveTarget).Magnitude < 5 then
					guard.detourTarget = nil
					moveTarget = targetPosition
				end
			else
				guard.detourTarget = nil
			end

			-- 突進の状態遷移
			if guard.mode == "rising" and now > guard.modeUntil then
				-- 地面からせり上がり終わったら追いかけ始める
				guard.mode = chasing and "chase" or "idle"
			end
			if guard.mode == "stun" and now > guard.modeUntil then
				guard.mode = chasing and "chase" or "idle"
				guard.chargeAt = now + math.random(guard.chargeMin, guard.chargeMax)
			end
			if chasing and not hidden and not sleeping
				and guard.mode == "chase"
				and not guard.navBlocked
				and now >= guard.chargeAt then
				local dist = (targetPosition - body.Position).Magnitude
				if guard.extra and guard.lastSeen then
					-- 先回り先ではなく、プレイヤー本人との距離で判定
					dist = (guard.lastSeen - body.Position).Magnitude
				end
				if dist > 16 and dist < 58 then
					guard.mode = "windup"
					guard.modeUntil = now + guard.windupTime
				else
					guard.chargeAt = now + 1.5
				end
			end
			if guard.mode == "windup" and now > guard.modeUntil then
				if chasing then
					local dir = targetPosition - body.Position
					dir = Vector3.new(dir.X, 0, dir.Z)
					guard.chargeDir = dir.Magnitude > 0.1
						and dir.Unit or guard.heading
					guard.mode = "charge"
					guard.modeUntil = now + 0.65
				else
					guard.mode = "idle"
				end
			end
			if guard.mode == "charge" and now > guard.modeUntil then
				-- 突進を避け切った（捕まらずに終わった）ら光りが増える
				if chasing and guard.target and carrying[guard.target] then
					V12.addGlow(guard.target, V12.GLOW_CHARGE_BONUS)
				end
				guard.mode = chasing and "chase" or "idle"
				guard.chargeAt = now + math.random(guard.chargeMin, guard.chargeMax)
			end

			-- 移動（慣性＋旋回限界）
			local isFlyingGuard = (guard.kind == "bird" or guard.kind == "dragon" or guard.kind == "eagle")
			local guardInRiver = (not isFlyingGuard) and isInRiver(body.Position)
			local chasingUid = (chasing and guard.target and guard.target.UserId) or 0
			if guard.model:GetAttribute("ChasingUserId") ~= chasingUid then
				guard.model:SetAttribute("ChasingUserId", chasingUid)
			end
			local curCatchR = guard.catchRadius + (isNight and V12.NIGHT_CATCH_BONUS or 0)
			if guard.model:GetAttribute("CatchRadius") ~= curCatchR then
				guard.model:SetAttribute("CatchRadius", curCatchR)
			end
			local desiredVelocity = Vector3.zero
			if now < (guard.hopUntil or 0) and guard.hopDir
				and not sleeping and guard.mode ~= "stun"
				and guard.mode ~= "windup" and guard.mode ~= "rising"
				and guard.mode ~= "charge" then
				-- 引っかかって跳んでいる最中: 横へまっすぐ抜ける
				desiredVelocity = guard.hopDir * speed * 1.15 * (guardInRiver and RIVER_SLOW or 1)
			elseif sleeping then
				desiredVelocity = Vector3.zero -- 🎵 笛で眠っている
			elseif guard.mode == "stun" then
				desiredVelocity = Vector3.zero
			elseif guard.mode == "windup" then
				desiredVelocity = Vector3.zero -- 止まって震える
			elseif guard.mode == "rising" then
				desiredVelocity = Vector3.zero -- せり上がり中
			elseif guard.mode == "charge" and guard.chargeDir then
				local chargeSpeed = guard.speed * guard.chargeMult
					* (isNight and V12.NIGHT_CHARGE_SPEED or 1) * angerFactor
				if guardInRiver then
					chargeSpeed = chargeSpeed * RIVER_SLOW -- 地上守り手は川で減速（飛行型は対象外）
				end
				local ahead = body.Position + guard.chargeDir * 8
				if groundHeight(ahead.X, ahead.Z)
					- groundHeight(body.Position.X, body.Position.Z) > 1 then
					chargeSpeed = chargeSpeed * 0.55 -- 突進も登りは鈍る
				end
				desiredVelocity = guard.chargeDir * chargeSpeed
			else
				local offset = moveTarget - body.Position
				local flat = Vector3.new(offset.X, 0, offset.Z)
				if flat.Magnitude > 0.6 then
					-- 向きを少しずつ変える（急な切り返しについていけない）
					local wantDir = flat.Unit
					local turnRate = guard.turnRate -- rad/秒（奥ほど鋭い）
					local dot = math.clamp(
						guard.heading:Dot(wantDir), -1, 1)
					local angle = math.acos(dot)
					local maxTurn = turnRate * deltaTime
					if angle > maxTurn and angle > 0.001 then
						local axis = guard.heading:Cross(wantDir)
						local sign = axis.Y >= 0 and 1 or -1
						local cosA, sinA = math.cos(maxTurn * sign),
							math.sin(maxTurn * sign)
						local h = guard.heading
						guard.heading = Vector3.new(
							h.X * cosA + h.Z * sinA, 0,
							-h.X * sinA + h.Z * cosA).Unit
					else
						guard.heading = wantDir
					end
					local align = math.max(0.25,
						guard.heading:Dot(wantDir))
					local moveSpeed = speed * align
					if guardInRiver then
						moveSpeed = moveSpeed * RIVER_SLOW -- プレイヤーと同条件で川の中は減速（飛行型は対象外）
					end
					-- 登りは遅い（丘の上から飛び降りて撒ける）
					local ahead = body.Position + guard.heading * 7
					local climb = groundHeight(ahead.X, ahead.Z)
						- groundHeight(body.Position.X, body.Position.Z)
					if climb > 0.4 then
						moveSpeed = moveSpeed
							* math.max(0.42, 1 - climb * 0.11)
					end
					desiredVelocity = guard.heading * moveSpeed
				end
			end
			-- 加速・減速にも限界（慣性）
			local accel = (guard.mode == "charge" or guard.mode == "windup") and 90 or guard.accel
			local diff = desiredVelocity - guard.vel
			local maxChange = accel * deltaTime
			if diff.Magnitude > maxChange then
				diff = diff.Unit * maxChange
			end
			guard.vel = guard.vel + diff
			if guard.vel.Magnitude > 0.1
				and guard.mode ~= "windup" then
				guard.heading = Vector3.new(
					guard.vel.X, 0, guard.vel.Z).Unit
			end

			local newPosition = body.Position + guard.vel * deltaTime
			-- 高さは目標へなめらかに。丘の上では地形に沿う（埋まらない）
			local targetY = chasing and targetPosition.Y or guard.home.Y
			local terrainY = groundHeight(newPosition.X, newPosition.Z) + 4
			if terrainY > targetY then
				targetY = terrainY
			end
			-- 跳びの高さは平滑化の外で足す（足しっぱなしだと
			-- どんどん浮き上がってしまうため、前回分を引いてから計算）
			local baseY = body.Position.Y - (guard.hopOffset or 0)
			local hopOffset = 0
			if now < (guard.hopUntil or 0) then
				local phase = 1 - (guard.hopUntil - now) / 0.45
				hopOffset = math.sin(math.clamp(phase, 0, 1)
					* math.pi) * 2.4
			end
			guard.hopOffset = hopOffset
			newPosition = Vector3.new(newPosition.X,
				baseY + (targetY - baseY)
					* math.min(1, deltaTime * 2.5) + hopOffset,
				newPosition.Z)
			local hitObstacle, hitNormal
			newPosition, hitObstacle, hitNormal =
				resolveObstacles(guard, newPosition)
			if hitObstacle and hitNormal and guard.mode ~= "charge" then
				-- 壁・障害物へ向かう速度成分だけ消して、沿って滑らせる
				local into = guard.vel:Dot(hitNormal)
				if into < 0 then
					guard.vel = guard.vel - hitNormal * into
				end
			end
			-- スタック検知: 木や障害物に引っかかって進めなくなったら、
			-- ランダムで左右どちらかへ跳んで抜ける（2026-12-28 達也
			-- 「守りてが木にひっかかりすぎw 引っかかったらランダムで
			-- 左右に飛ぶくらいでいいかなw」）。追跡・捜索・帰還の
			-- どれでも効く。跳んでいる間も障害物の押し戻しは効くので、
			-- 狭い隙間の壁を跳び越えてしまうことはない。
			if guard.mode ~= "stun" and guard.mode ~= "windup"
				and guard.mode ~= "charge" and guard.mode ~= "rising"
				and not sleeping then
				local moved = guard.lastPos
					and (newPosition - guard.lastPos).Magnitude or 0
				local wantMove = (moveTarget - body.Position).Magnitude > 4
				if wantMove and moved < speed * deltaTime * 0.4 then
					guard.stuckTime = guard.stuckTime + deltaTime
				elseif wantMove and hitObstacle and not guard.navBlocked then
					-- 進んではいるが障害物に擦り続けている（木の横で
					-- 滑っているだけ）場合も、少し遅れて引っかかり扱い。
					-- 壁沿いに回り込んでいる最中（navBlocked）は除く。
					guard.stuckTime = guard.stuckTime + deltaTime * 0.7
				else
					guard.stuckTime = 0
				end
				if guard.stuckTime > 0.4
					and now >= (guard.hopCooldownUntil or 0) then
					guard.stuckTime = 0
					guard.hopCooldownUntil = now + 1.1
					local toTarget = moveTarget - body.Position
					toTarget = Vector3.new(toTarget.X, 0, toTarget.Z)
					local baseDir = toTarget.Magnitude > 0.1
						and toTarget.Unit or guard.heading
					local side = Vector3.new(-baseDir.Z, 0, baseDir.X)
					local sign = math.random() < 0.5 and 1 or -1
					guard.hopDir = (side * sign + baseDir * 0.35).Unit
					guard.hopUntil = now + 0.45
					guard.vel = guard.hopDir * speed * 1.1
					guard.heading = guard.hopDir
					-- 跳んだ先からそのまま回り込めるよう中継点も置く
					-- （壁の回り込み中はそちらが優先される）
					guard.detourTarget = body.Position
						+ side * sign * 16 + baseDir * 5
					guard.detourUntil = now + 1.6
					dustBurst(Vector3.new(body.Position.X,
						groundHeight(body.Position.X, body.Position.Z) + 1,
						body.Position.Z))
				end
			else
				guard.stuckTime = 0
			end
			guard.lastPos = newPosition
			if hitObstacle and guard.mode == "charge" then
				-- 突進が障害物に当たって気絶。光りも大きく増える
				if guard.target and carrying[guard.target] then
					V12.addGlow(guard.target, V12.GLOW_STUN_BONUS)
				end
				guard.mode = "stun"
				guard.modeUntil = now + guard.stunTime
				guard.vel = Vector3.zero
			end
			local lookDir = guard.heading
			if guard.mode == "windup" then
				newPosition = newPosition + Vector3.new(
					math.random(-3, 3) * 0.06, 0,
					math.random(-3, 3) * 0.06)
			end
			guard.model:PivotTo(CFrame.lookAt(newPosition,
				newPosition + lookDir))
			-- 前足の動き（手を伸ばすときだけ前に出る）
			do
				if not guard.armParts then
					guard.armParts = {}
					for _, child in ipairs(guard.model:GetChildren()) do
						if string.sub(child.Name, 1, 5) == "Reach" then
							guard.armParts[child.Name] = child
						end
					end
				end
				local amount = 0
				if (guard.reachUntil or 0) > now then
					local phase = 1 - (guard.reachUntil - now)
						/ V12.REACH_TIME
					amount = math.sin(math.clamp(phase, 0, 1)
						* math.pi)
				end
				guard.reachAmount = amount
				local u = guard.radius * 2 / 7
				for _, side in ipairs({ -1, 1 }) do
					local arm = guard.armParts[side < 0
						and "ReachArmL" or "ReachArmR"]
					local paw = guard.armParts[side < 0
						and "ReachPawL" or "ReachPawR"]
					if arm then
						arm.CFrame = body.CFrame * CFrame.new(
							side * 2.3 * u, -1.1 * u,
							-(2.6 + amount * 1.9) * u)
					end
					if paw then
						paw.CFrame = body.CFrame * CFrame.new(
							side * (2.3 - amount * 0.7) * u,
							(-1.1 + amount * 0.4) * u,
							-(4 + amount * 3.4) * u)
					end
				end
			end
			if guard.mood then
				guard.mood.Text = sleeping and "💤"
					or (guard.mode == "stun" and "💫"
						or (guard.anger >= 0.95 and "💢💢"
							or (guard.anger >= 0.25 and "💢"
								or ((guard.enduranceRamp or 0) >= 0.5
									and "💨"
									or (isNight and "👀" or "")))))
				-- 怒るほど💢が大きくなる
				guard.mood.TextSize = guard.anger >= 0.25
					and math.floor(34 + guard.anger * 38) or 40
			end
			-- 怒ると体が少し赤くなる（説明は出さない）
			if math.abs(guard.anger - guard.angerShown) >= 0.03 then
				guard.angerShown = guard.anger
				local base = guard.baseColor
				local k = guard.anger * 0.5
				body.Color = Color3.new(
					base.R + (1 - base.R) * k,
					base.G * (1 - k * 0.75),
					base.B * (1 - k * 0.75))
			end
		end

		-- 怒った守り手が増える: 光り段階2以上か怒りほぼ最大のまま
		-- 逃げ回り続けると、地面から追加の守り手が生まれる。
		-- 条件が途切れたらタイマーは戻る（まっすぐ逃げ切れば生まれない）。
		for _, guard in ipairs(guards) do
			if not guard.extra then
				local player = guard.target
				local carried = player and carrying[player]
				local hot = carried and carried.guard == guard
					and ((carried.glowStage or 0) >= 2
						or guard.anger >= 0.95)
					and guard.mode ~= "stun"
				if hot then
					if guard.extraFor ~= player then
						guard.extraFor = player
						guard.extraTimer = 0
						guard.extraSpawned = 0
					end
					guard.extraTimer = (guard.extraTimer or 0)
						+ deltaTime
					local alive = 0
					for _, other in ipairs(guards) do
						if other.extra
							and other.parentGuard == guard then
							alive = alive + 1
						end
					end
					local need = alive == 0
						and V12.EXTRA_GUARD_FIRST
						or V12.EXTRA_GUARD_FIRST
							+ V12.EXTRA_GUARD_NEXT
					if alive < V12.EXTRA_GUARD_MAX
						and guard.extraTimer >= need then
						guard.extraSpawned =
							(guard.extraSpawned or 0) + 1
						spawnExtraGuard(guard, player, now)
						V12.playSound(player, "anger")
					end
				else
					guard.extraFor = nil
					guard.extraTimer = 0
					guard.extraSpawned = 0
				end
			end
		end

		-- 光る卵は少し脈打つ（段階が上がるほど強く）
		for player, carried in pairs(carrying) do
			for _, egg in ipairs(carried.eggs or { carried }) do
				if (egg.glowStage or 0) >= 1 and egg.eggPart
					and egg.eggPart.Parent then
					local light = egg.eggPart:FindFirstChild("GlowLight")
					if light then
						local base = ({ 0.9, 1.8, 3.0 })[egg.glowStage]
						light.Brightness = base
							* (0.85 + 0.3 * math.sin(now * 5))
					end
				end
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


-- 夜のコウモリ（2026-12-28 達也「夜は守り手以外にも邪魔する
-- キャラが出る代わりに、レア文字が出る確率が増える」）。
-- 夜に卵を運んでいる人の周りを飛び回り、まとわりつくと少しの間
-- 足が遅くなる。夜明け・逃げ切り・捕獲でいなくなる。
do
	local bats = {} -- {model, body, wingL, wingR, target, phase, hitAt, retreatUntil}
	local function makeBat(position)
		local model = Instance.new("Model")
		model.Name = "NightBat"
		local body = makePart("BatBody", Vector3.new(1.8, 1.8, 2.4),
			position, Color3.fromRGB(70, 55, 110), model)
		body.Shape = Enum.PartType.Ball
		body.CanCollide = false
		body.CanQuery = false
		body.CanTouch = false
		model.PrimaryPart = body
		local wings = {}
		for _, side in ipairs({ -1, 1 }) do
			local wing = makePart("BatWing",
				Vector3.new(4.2, 0.18, 2.2),
				position + Vector3.new(side * 2.6, 0.4, 0),
				Color3.fromRGB(95, 75, 145), model)
			wing.CanCollide = false
			wing.CanQuery = false
			wing.CanTouch = false
			wings[side] = wing
			local eye = makePart("BatEye",
				Vector3.new(0.35, 0.35, 0.35),
				position + Vector3.new(side * 0.45, 0.3, -1.05),
				Color3.fromRGB(255, 70, 70), model)
			eye.Shape = Enum.PartType.Ball
			eye.Material = Enum.Material.Neon
			eye.CanCollide = false
			eye.CanQuery = false
			eye.CanTouch = false
			local ear = makePart("BatEar",
				Vector3.new(0.5, 1.1, 0.3),
				position + Vector3.new(side * 0.6, 1.1, 0),
				Color3.fromRGB(70, 55, 110), model)
			ear.CanCollide = false
			ear.CanQuery = false
			ear.CanTouch = false
		end
		model.Parent = world
		return model, body, wings[-1], wings[1]
	end
	task.spawn(function()
		while true do
			local deltaTime = task.wait(0.05)
			local now = os.clock()
			-- 夜に卵を運ぶ人へ、コウモリを寄せる（1人あたり上限あり）
			if isNight then
				for player in pairs(carrying) do
					local character = player.Character
					local root = character
						and character:FindFirstChild("HumanoidRootPart")
					if root and root.Position.X >= SAFE_X then
						local count = 0
						for _, bat in ipairs(bats) do
							if bat.target == player then
								count = count + 1
							end
						end
						if count < V12.BAT_MAX_PER_PLAYER
							and math.random() < deltaTime * 0.25 then
							local side = math.random() < 0.5 and -1 or 1
							local pos = root.Position + Vector3.new(
								side * 34, 13, math.random(-18, 18))
							local model, body, wingL, wingR = makeBat(pos)
							table.insert(bats, {
								model = model, body = body,
								wingL = wingL, wingR = wingR,
								target = player,
								phase = math.random() * math.pi * 2,
								hitAt = 0, retreatUntil = 0,
							})
						end
					end
				end
			end
			for i = #bats, 1, -1 do
				local bat = bats[i]
				local player = bat.target
				local character = player and player.Character
				local root = character
					and character:FindFirstChild("HumanoidRootPart")
				local active = isNight and root and carrying[player]
					and root.Position.X >= SAFE_X
				local goal
				if active and now >= bat.retreatUntil then
					-- 頭の周りをぐるぐる回って、ときどき近づく
					bat.phase = bat.phase + deltaTime * 2.6
					local radius = 5.5 + math.sin(now * 1.7
						+ bat.phase) * 2.2
					goal = root.Position + Vector3.new(
						math.cos(bat.phase) * radius,
						4.6 + math.sin(now * 3.1 + bat.phase) * 1.4,
						math.sin(bat.phase) * radius)
				elseif active then
					goal = bat.body.Position + Vector3.new(0, 14, 0)
				else
					goal = bat.body.Position + Vector3.new(0, 22, 0)
				end
				local offset = goal - bat.body.Position
				local step = math.min(offset.Magnitude, 31 * deltaTime)
				local newPos = bat.body.Position
					+ (offset.Magnitude > 0.1 and offset.Unit * step
						or Vector3.zero)
				local look = active and root.Position or newPos
					+ Vector3.new(0, 1, -1)
				bat.model:PivotTo(CFrame.lookAt(newPos, look))
				-- 羽ばたき
				local flap = math.sin(now * 18 + bat.phase) * 0.65
				bat.wingL.CFrame = bat.body.CFrame
					* CFrame.new(-2.6, 0.4, 0)
					* CFrame.Angles(0, 0, flap)
				bat.wingR.CFrame = bat.body.CFrame
					* CFrame.new(2.6, 0.4, 0)
					* CFrame.Angles(0, 0, -flap)
				-- まとわりついたら少しだけ足が遅くなる
				if active and now >= bat.retreatUntil
					and now - bat.hitAt >= V12.BAT_HIT_COOLDOWN
					and (bat.body.Position - root.Position).Magnitude < 4.2 then
					bat.hitAt = now
					bat.retreatUntil = now + 2.6
					local state = playerState[player]
					if state then
						state.batSlowUntil = now + V12.BAT_SLOW_TIME
						applySpeed(player)
						task.delay(V12.BAT_SLOW_TIME + 0.05, function()
							if player.Parent then
								applySpeed(player)
							end
						end)
					end
					announce(player,
						"🦇 コウモリにまとわりつかれた！足が少し遅い！")
				end
				if not active and bat.body.Position.Y > 46 then
					bat.model:Destroy()
					table.remove(bats, i)
				end
			end
		end
	end)
end

-- 落とし穴とマップ外の保険。
-- 落とし穴に落ちたら運搬中の卵を失い、安全地帯（自分の基地前）に戻される。
-- ジャンプで飛び越えれば落ちない（手がかりの円と小石を見て回避）。
-- 万一マップ外に出ても同じように戻す（外に落ち続けることはない）。
do
	local pitCooldown = {} -- [player] = 次に落ちられる時刻
	local function returnToBase(player)
		if V12.resetArenaPlayer then
			V12.resetArenaPlayer(player, "", false)
		end
		local character = player.Character
		local root = character
			and character:FindFirstChild("HumanoidRootPart")
		if not root then
			return
		end
		local baseIndex = playerBase[player]
		if baseIndex and bases[baseIndex] then
			root.CFrame = CFrame.new(
				bases[baseIndex].center + Vector3.new(21, 4, 7))
		else
			root.CFrame = CFrame.new(-20, 4, 0)
		end
		root.AssemblyLinearVelocity = Vector3.zero
	end
	task.spawn(function()
		while true do
			task.wait(0.1)
			for _, player in ipairs(Players:GetPlayers()) do
				local character = player.Character
				local root = character
					and character:FindFirstChild("HumanoidRootPart")
				local humanoid = character
					and character:FindFirstChildOfClass("Humanoid")
				if root and humanoid and humanoid.Health > 0 then
					local pos = root.Position
					-- マップ外（壁をすり抜けた等の保険。円形闘技場: 中心(-420,42,0)・半径60+余裕70は除外）
					local adx = pos.X - (-420)
					local adz = pos.Z
					local inArenaBox = player:GetAttribute("InArena") == true
						and pos.Y >= 20 and (adx * adx + adz * adz) <= (70 * 70)
					local inAlphabetBounds = pos.Z < -125 and pos.Z >= -470
						and pos.X >= 685 and pos.X <= 925
					local inKatakanaBounds = pos.Z > 125 and pos.Z <= 290
						and pos.X >= 910 and pos.X <= 1150
					if not inArenaBox and (pos.Y < -20 or pos.X < -95 or pos.X > 1870
						or pos.Z > 290 or pos.Z < -470
						or (math.abs(pos.Z) > 125
							and not inAlphabetBounds and not inKatakanaBounds)) then
						if carrying[player] then
							endCarry(player, false)
						end
						returnToBase(player)
					elseif (pitCooldown[player] or 0) < os.clock()
						and humanoid.FloorMaterial ~= Enum.Material.Air
						and pos.Y < 4 then
						for _, pit in ipairs(V12.PITS) do
							local dx, dz = pos.X - pit.x, pos.Z - pit.z
							if dx * dx + dz * dz
								< V12.PIT_RADIUS * V12.PIT_RADIUS then
								pitCooldown[player] = os.clock() + 3
								local hadEgg = carrying[player] ~= nil
								if hadEgg then
									endCarry(player, false)
								end
								announce(player, hadEgg
									and "🕳️ 落とし穴！卵を落としちゃった…"
									or "🕳️ 落とし穴に落ちた！")
								-- 少し沈んでから安全地帯へ戻す
								root.Anchored = true
								local sink = TweenService:Create(root,
									TweenInfo.new(0.35,
										Enum.EasingStyle.Quad,
										Enum.EasingDirection.In),
									{ CFrame = root.CFrame
										* CFrame.new(0, -7, 0) })
								sink:Play()
								task.delay(0.4, function()
									if root.Parent then
										root.Anchored = false
										returnToBase(player)
									end
								end)
								break
							end
						end
					end
				end
			end
		end
	end)
end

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
				local humanoid = character
					and character:FindFirstChildOfClass("Humanoid")
				local climbing = humanoid ~= nil
					and humanoid:GetState()
						== Enum.HumanoidStateType.Climbing
				if climbing ~= (state.climbing or false) then
					state.climbing = climbing
					applySpeed(player)
				end
				local inRiver = isInRiver(root.Position)
				if inRiver ~= state.inRiver then
					state.inRiver = inRiver
					applySpeed(player)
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
-- 全797文字の輪郭データはGlyphData1〜4モジュールにBase64で分割埋め込み
-- （1スクリプト1MB制限を超えたため分割。2026-12-28 地面消失の原因）
-- （圧縮なし: Zstdフレームに解凍後サイズが無いとRobloxの
--  DecompressBufferが失敗するため、確実な無圧縮にした）
-- EditableMeshで立体文字を作ってテンプレート化する。
-- Mesh / Image APIsが無効な環境では失敗をログに残し、板文字に戻る。
local AssetService = game:GetService("AssetService")
local EncodingService = game:GetService("EncodingService")
local GLYPH_DATA_B64 = require(script.Parent:WaitForChild("GlyphData1"))
	.. require(script.Parent:WaitForChild("GlyphData2"))
	.. require(script.Parent:WaitForChild("GlyphData3"))
	.. require(script.Parent:WaitForChild("GlyphData4"))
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

-- 遅延生成: 起動時に733文字全部作ると時間がかかり、保存予算も圧迫して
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

local registerDiscoveryByChar -- 後で定義（1文字カテゴリの入手発見）
local materialSnapshot -- 後で定義（石板・言葉の材料保存）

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
	-- 1文字カテゴリ（干支など）は入手した時点で図鑑発見
	if base.owner and registerDiscoveryByChar then
		registerDiscoveryByChar(base.owner, char)
	end
	return slot.pet
end

-- 英語をアルファベット文字から作ったとき、対の日本語が
-- 「ちいさい」サイズで一緒に生まれる。対変換で作った英語や、
-- できあがった英単語を並べ直しただけでは生まれない
-- （材料が全部1文字のアルファベットで、つづりが合うときだけ）。
function V12.spawnTinyPair(player, base, resultText, selectedChars)
	-- カタカナ国名を作ると、漢字表記がちいさく出てくる
	local kanji = V12.KATA_KANJI and V12.KATA_KANJI[resultText]
	if kanji and selectedChars
		and table.concat(selectedChars) == resultText then
		for _, slot in ipairs(base.slots) do
			if slot.active and not slot.pet then
				local tiny = placeChar(base, slot, kanji,
					resultText, 300, rollCharColor(), false, 0)
				return "　「" .. kanji .. "」💰"
					.. formatMoney(tiny.income) .. "/秒"
			end
		end
		return nil
	end
	local pair = V12.PAIR_BY_EN[resultText]
	if not pair or not selectedChars then
		return nil
	end
	for _, char in ipairs(selectedChars) do
		if #char ~= 1 or not string.match(char, "%u") then
			return nil
		end
	end
	if table.concat(selectedChars) ~= resultText then
		return nil
	end
	for _, slot in ipairs(base.slots) do
		if slot.active and not slot.pet then
			local tiny = placeChar(base, slot, pair.jp,
				pair.jpReading, pair.jpIncome, rollCharColor(),
				false, 0)
			return "　🔄 ちいさい「" .. pair.jp .. "」も生まれた！💰"
				.. formatMoney(tiny.income) .. "/秒"
		end
	end
	return nil -- 枠がなければ生まれない（文字の材料を消費した分は空くはず）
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
			placeKanji(player, pending.source, pending.kanji, pending.glow,
			pending.nightBonus)
			return
		end
	end
end

function placeKanji(player, source, kanji, glow, nightBonus)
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
				{ source = source, kanji = kanji, glow = glow,
					nightBonus = nightBonus })
			announce(player, "基地がいっぱいです！")
		else
			announce(player, "基地がいっぱいです！")
		end
		return
	end

	-- まず本の姿で置く（色はこの時点でランダムに決まり、孵化後も同じ色）
	-- 光った卵は大きい文字が出やすく、強く光った卵からは光る文字が生まれる
	-- 夜に盗んだ卵と花火の幸運も、サイズ抽選に上乗せされる
	local sizeTier = rollSizeTier((glow or 0) + (nightBonus or 0)
		+ V12.luckGlow(player))
	local bornColor = rollCharColor()
	local eggScale = 0.9 + sizeTier * 0.18
	local egg = Instance.new("Part")
	egg.Name = "Egg"
	egg.Shape = Enum.PartType.Block
	egg.Size = Vector3.new(2.8 * eggScale, 3.6 * eggScale, 0.95 * eggScale)
	egg.Color = bornColor
	egg.Material = Enum.Material.Leather
	egg.Anchored = true
	egg.CanCollide = false
	egg.CFrame = CFrame.new(slot.pad.Position + Vector3.new(0, 2.35 * eggScale, 0))
		* CFrame.Angles(0, math.rad(90), math.rad(-6))
	egg.Parent = world
	V12.decorateBookPart(egg, bornColor, eggScale, false)
	slot.pet = { char = nil, income = 0, eggPart = egg, hatched = false,
		sizeTier = sizeTier, color = bornColor }
	-- 逃げ回って光った卵は、基地に置いても孵化まで光り続ける
	V12.applyGlowVisual(egg, V12.glowStageOf(glow))
	announce(player, "本から文字が生まれる！")
	V12.playSound(player, "escape")

	task.delay(HATCH_TIME, function()
		if not slot.pet or slot.pet.eggPart ~= egg then
			return
		end
		egg:Destroy()
		local glowStage = V12.glowStageOf(glow)
		local glowMult = (source and source.golden) and 50
			or ((V12.GLOW_MULTS and V12.GLOW_MULTS[glowStage]) or 1)
		local boostedBase = math.floor((source.income or 0) * glowMult)
		local pet = placeChar(base, slot, kanji[1], kanji[2], boostedBase,
			bornColor, glowStage >= 2 or (source and source.golden), slot.pet.sizeTier)
		if pet and source and source.zoneName then
			pet.zoneName = source.zoneName
		end
		V12.playSound(player, "hatch")
		if pet.sizeTier >= 3 then
			announce(player, "✨ " .. pet.sizeName .. "な「" .. pet.char
				.. "」が生まれた！💰" .. formatMoney(pet.income) .. "/秒")
		elseif pet.sizeTier == 2 then
			announce(player, "🥚 大きい「" .. pet.char .. "」が生まれた！")
		end
	end)
end

-- ===== お金が増える（毎秒）＋基地の毎秒収入ボード＋トレンドお題 =====
task.spawn(function()
	local trendElapsed = 0
	local baseIncomeBoards = {}
	local function ensureIncomeBoard(base)
		if baseIncomeBoards[base.index] then
			return baseIncomeBoards[base.index]
		end
		local anchor = Instance.new("Part")
		anchor.Name = "IncomeBoardPanel"
		anchor.Size = Vector3.new(0.8, 5.2, 16) -- 薄い横長の電光掲示板（+Xの正面を向く）
		anchor.Color = Color3.fromRGB(28, 24, 42)
		anchor.Material = Enum.Material.SmoothPlastic
		anchor.Transparency = 1 -- オーナー不在時はパネル自体も非表示
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.Position = base.center + Vector3.new(tabletWallX(nil), 27.5, 0)
		anchor.Parent = base.model
		local gui = Instance.new("SurfaceGui")
		gui.Name = "BaseIncomeBoard"
		gui.Face = Enum.NormalId.Right -- 基地の正面（東 / +X方向）から見たときだけ見える
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 28
		gui.LightInfluence = 0
		gui.Enabled = false
		gui.Parent = anchor
		local bg = Instance.new("Frame")
		bg.Size = UDim2.new(1, 0, 1, 0)
		bg.BackgroundColor3 = Color3.fromRGB(24, 20, 38)
		bg.BackgroundTransparency = 0.2
		bg.BorderSizePixel = 0
		bg.Parent = gui
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 12)
		corner.Parent = bg
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(255, 210, 75)
		stroke.Thickness = 2.5
		stroke.Parent = bg
		local ownerLbl = Instance.new("TextLabel")
		ownerLbl.Name = "OwnerLabel"
		ownerLbl.Size = UDim2.new(1, -12, 0.34, 0)
		ownerLbl.Position = UDim2.new(0, 6, 0, 4)
		ownerLbl.BackgroundTransparency = 1
		ownerLbl.Font = Enum.Font.SourceSansBold
		ownerLbl.TextScaled = true
		ownerLbl.TextColor3 = Color3.fromRGB(255, 244, 195)
		ownerLbl.Text = ""
		ownerLbl.Parent = bg
		local valLbl = Instance.new("TextLabel")
		valLbl.Name = "IncomeLabel"
		valLbl.Size = UDim2.new(1, -12, 0.62, 0)
		valLbl.Position = UDim2.new(0, 6, 0.34, 0)
		valLbl.BackgroundTransparency = 1
		valLbl.Font = Enum.Font.SourceSansBold
		valLbl.TextScaled = true
		valLbl.TextColor3 = Color3.fromRGB(255, 220, 65)
		valLbl.TextStrokeTransparency = 0.25
		valLbl.Text = ""
		valLbl.Parent = bg
		local entry = { anchor = anchor, gui = gui, ownerLbl = ownerLbl, valLbl = valLbl }
		baseIncomeBoards[base.index] = entry
		return entry
	end
	while true do
		task.wait(1)
		trendElapsed = trendElapsed + 1
		if trendElapsed >= (V12.TREND_CYCLE or 300) then
			trendElapsed = 0
			local pool = V12.TREND_ZONE_POOL or { "1年生" }
			local mults = V12.TREND_MULTS or { 5, 7, 10 }
			V12.currentTrend = {
				zoneName = pool[math.random(1, #pool)],
				mult = mults[math.random(1, #mults)],
			}
		end
		for _, base in ipairs(bases) do
			local board = ensureIncomeBoard(base)
			if base.owner then
				local income = 0
				for _, slot in ipairs(base.slots) do
					if slot.pet then
						income = income + (slot.pet.income or 0)
					end
				end
				local ownerState = playerState[base.owner]
				if ownerState and ownerState.tablets then
					for _, tablet in ipairs(ownerState.tablets) do
						income = income + (tablet.income or 0)
					end
				end
				-- 増築乗数（既存基地にも自動適用：2階×10、3階×100 → 累計×1,000）
				local floorMult = V12.floorIncomeMult and V12.floorIncomeMult(ownerState) or 1
				income = income * floorMult
				-- トレンドお題乗数（×5〜×10）
				local trendMult = V12.trendBonusMult and V12.trendBonusMult(base, ownerState) or 1
				income = income * trendMult
				if ownerState
					and (ownerState.incomeBoostUntil or 0)
						> os.clock() then
					income = income * 2 -- 💰 収入アップ
				end
				income = math.floor(income)
				if base.owner:GetAttribute("IncomePerSec") ~= income then
					base.owner:SetAttribute("IncomePerSec", income)
				end
				if income > 0 then
					addMoney(base.owner, income)
				end
				-- 各基地の石板と旗の真上に固定表示（増築時は屋根の旗の上に自動追従）
				local wx = tabletWallX(ownerState)
				local flagTopOffset = Vector3.new(wx, 27.5, 0)
				if ownerState and ownerState.thirdFloor then
					flagTopOffset = Vector3.new(-2, 36.5, 3.5)
				elseif ownerState and ownerState.secondFloor then
					flagTopOffset = Vector3.new(-2, 28.3, 3.5)
				end
				board.anchor.Position = base.center + flagTopOffset
				board.anchor.Transparency = 0
				board.ownerLbl.Text = (base.owner.DisplayName or base.owner.Name)
					.. (floorMult > 1 and (" (×" .. floorMult .. ")") or "")
				board.valLbl.Text = "💰 " .. formatMoney(income) .. "/秒"
				board.gui.Enabled = true
			else
				board.anchor.Transparency = 1
				board.gui.Enabled = false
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
local registerKanjiLink -- 後で定義
local function registerDiscovery(player, entry)
	local state = playerState[player]
	if not state or state.discovered[entry.id] then
		return false, 0
	end
	-- この発見で「次の門」が開くなら、ヒントはゼロに戻す（門ごとに買い直し）。
	-- 先の門の合言葉を先に見つけただけでは戻さない（まだ越えていない）。
	local openedGate = nil
	for _, candidate in ipairs(GATES) do
		if gatePassword(player, candidate) == entry.result then
			if not gateUnlocked(player, candidate) then
				local isNext = true
				for _, earlier in ipairs(GATES) do
					if earlier.index < candidate.index
						and not gateUnlocked(player, earlier) then
						isNext = false
						break
					end
				end
				if isNext then
					openedGate = candidate
				end
			end
			break
		end
	end
	-- 同じ結果の別カテゴリ発見（波及）で解説が消えないよう、
	-- 一番外側の発見アナウンスに解説をまとめて出す
	state.discoveryDepth = (state.discoveryDepth or 0) + 1
	if entry.desc and not state.loading and not state.pendingDesc then
		state.pendingDesc = entry.desc
	end
	state.discovered[entry.id] = true
	state.discoveredCount = state.discoveredCount + 1
	if state.loading then
		state.loadDiscoveries = (state.loadDiscoveries or 0) + 1
	end
	if (entry.kind == 5 or entry.kind == 6) and not state.secondFloor then
		-- 四字熟語・ことわざの初完成で基地が二階建てになる
		state.secondFloor = true
		local baseIndex = playerBase[player]
		if baseIndex then
			applyBaseDecor(bases[baseIndex])
			tryPlacePending(player)
		end
		task.delay(1.6, function()
			if player.Parent then
				announce(player, "🏠 基地が二階建てになった！南の階段から上がれて、二階にも文字を12個置けるよ")
			end
		end)
	end
	local bonus = discoveryBonus(entry)
	addMoney(player, bonus)
	-- 同じ結果が別カテゴリにもある場合はそちらも発見にする
	-- （東京=駅名と県庁所在地、海老=寿司ネタと魚、麒麟=言葉と動物など。
	--  組み合わせ判定は先に見つかった方しか返さないため）
	for _, candidate in ipairs(COMBOS) do
		if candidate.id ~= entry.id and candidate.result == entry.result
			and (entry.kind >= 7 or candidate.kind >= 7)
			and not state.discovered[candidate.id] then
			local _, cascadeBonus = registerDiscovery(player, candidate)
			bonus = bonus + cascadeBonus
		end
	end
	-- カテゴリ全件コンプリートの特別ボーナス
	local category = CATEGORY_COMPLETE[entry.kind]
	if category then
		local total, foundCount = 0, 0
		for _, candidate in ipairs(COMBOS) do
			if candidate.kind == entry.kind then
				total = total + 1
				if state.discovered[candidate.id] then
					foundCount = foundCount + 1
				end
			end
		end
		if foundCount >= total then
			addMoney(player, category.bonus)
			if not state.loading then
				announce(player, "🎉 " .. category.name
					.. "コンプリート！ボーナス 💰" .. formatMoney(category.bonus))
				V12.playSound(player, "fanfare")
			end
		end
	end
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
	if V12.onArenaWordDiscovered and not state.loading then
		V12.onArenaWordDiscovered(player, entry.result)
	end
	if gate and not state.loading then
		REM.openGate:FireClient(player, gate.index)
		sendStoneHint(player) -- 石碑は次の門のヒントに切り替わる
		local hadHint = openedGate ~= nil and (state.hint or 0) > 0
		if openedGate then
			-- 次の門用にヒントはゼロから買い直し
			state.hint = 0
			local gateAfter = nextGate(player)
			state.hintGate = gateAfter and gateAfter.index or 0
		end
		if gate.index == 7 and V12.unlockWarpRoad then
			V12.unlockWarpRoad(player)
		end
		task.delay(1.2, function()
			announce(player, "⛩️ 合言葉だ！門が開いた気がする…"
				.. (hadHint and "\n💡 ヒントは次の門用にゼロに戻ったよ" or ""))
			V12.playSound(player, "gate")
		end)
	end
	state.discoveryDepth = state.discoveryDepth - 1
	if not state.loading and state.discoveryDepth == 0 then
		local descText = state.pendingDesc
		state.pendingDesc = nil
		if state.discoveredCount >= #COMBOS then
			announce(player, "👑 図鑑コンプリート！称号「文字マスター」！")
			V12.playSound(player, "fanfare")
		else
			local text = "✨ 新発見！「" .. entry.result .. "」図鑑 "
				.. state.discoveredCount .. "/" .. #COMBOS
			if descText then
				text = text .. "\n💡 " .. descText
			end
			announce(player, text)
			V12.playSound(player, "discovery")
		end
	end
	return true, bonus
end

-- 1文字カテゴリの入手発見（placeCharから呼ばれる）
function registerDiscoveryByChar(player, char)
	local entries = SINGLE_CHAR_ENTRIES[char]
	if not entries then
		return
	end
	for _, entry in ipairs(entries) do
		registerDiscovery(player, entry)
	end
end

registerKanjiLink = function(player, resultText)
	local kanji = V12.KATA_KANJI and V12.KATA_KANJI[resultText]
	if not kanji then
		return
	end
	for _, entry in ipairs(COMBOS) do
		if entry.result == kanji and entry.kind == 24 then
			registerDiscovery(player, entry)
			return
		end
	end
end

function discoveryBonus(entry)
	local multiplier = 4
	if entry.kind == 2 then
		multiplier = 10 -- 訓読み完成は発見ボーナスも大きめ
	elseif entry.kind == 3 then
		multiplier = 5
	elseif entry.kind == 4 then
		multiplier = 8
	elseif entry.kind == 5 then
		multiplier = 6
	elseif entry.kind == 6 then
		multiplier = 8
	elseif entry.kind >= 7 then
		multiplier = 6 -- コレクション系（駅名・都道府県など）
	end
	return entry.income * multiplier
end

-- 自分の基地の文字一覧をクライアントに渡す
REM.getBaseState.OnServerInvoke = function(player)
	local baseIndex = playerBase[player]
	local state = playerState[player]
	local result = { slots = {}, tablets = {}, discoveredCount = 0,
		totalCombos = #COMBOS, secondFloor = false,
		atBench = V12.nearBench(player) }
	if state then
		result.discoveredCount = state.discoveredCount
		result.secondFloor = state.secondFloor == true
		for _, tablet in ipairs(state.tablets or {}) do
			local decompose = V12.decomposeInfo(state, tablet.materials,
				tablet.text, tablet.synthesized == true)
			table.insert(result.tablets, {
				id = tablet.id, text = tablet.text,
				gold = tablet.gold == true,
				gilded = tablet.gilded == true,
				income = tablet.income or 0,
				-- エリアタブ用: 材料の中で一番難しいエリア
				zoneIndex = decompose and decompose.wrenchZone
					or V12.requiredWrenchZone(tablet.materials, tablet.text),
				decompose = decompose,
			})
		end
	end
	if not baseIndex then
		return result
	end
	for _, slot in ipairs(bases[baseIndex].slots) do
		if slot.active and slot.pet then
			local decompose = V12.decomposeInfo(state, slot.pet.materials,
				slot.pet.char, slot.pet.synthesized == true
					or (not slot.pet.materials and slot.pet.char
						and (utf8.len(slot.pet.char) or 0) >= 2))
			table.insert(result.slots, {
				index = slot.index,
				floor = V12.floorOfSlot(slot.index),
				char = slot.pet.char or "🥚",
				reading = slot.pet.reading or "孵化中",
				income = slot.pet.income,
				sizeName = slot.pet.sizeName or "ふつう",
				sellPrice = math.max(10,
					slot.pet.income * SELL_MULTIPLIER),
				hatched = slot.pet.hatched,
				isWord = slot.pet.materials ~= nil
					or (slot.pet.char
						and (utf8.len(slot.pet.char) or 0) >= 2),
				-- エリアタブ用: その文字が取れるエリア
				-- （言葉は材料の中で一番難しいエリア）
				zoneIndex = decompose and decompose.wrenchZone
					or V12.requiredWrenchZone(slot.pet.materials,
						slot.pet.char),
				decompose = decompose,
				gold = slot.pet.gold == true,
				gilded = slot.pet.gilded == true,
				-- 対変換できる日本語なら、対の英語を送る
				-- （ちいさい漢字は変換できないので送らない）
				pairEn = slot.pet.sizeTier ~= 0
					and slot.pet.char
					and V12.PAIR_BY_JP[slot.pet.char]
					and V12.PAIR_BY_JP[slot.pet.char].en or nil,
			})
		end
	end
	return result
end

-- ===== v11: 結果の置き方（3文字以下は立体、4文字以上は石板）=====
-- ためす・合体・並べるの共通処理。素材スロットを消費して結果を置く。
-- 材料はどの作り方でも記録する。並べた言葉・石板は無料で壊せて、
-- ためす・合体で生まれたものはエリア対応スパナで分解できる（synthesized印）。
local function tabletFull(state)
	return #(state.tablets or {}) >= tabletCap(state)
end

local function consumeAndDeliver(player, base, state, selectedSlots,
		text, reading, income, color, glow, sizeTier, gold, kind,
		keepMaterials)
	local materials = {}
	for _, slot in ipairs(selectedSlots) do
		for _, material in ipairs(materialSnapshot(slot.pet)) do
			table.insert(materials, material)
		end
		if slot.pet.body then
			slot.pet.body:Destroy()
		end
		slot.pet = nil
	end
	if (utf8.len(text) or 0) >= TABLET_MIN_CHARS then
		state.tablets = state.tablets or {}
		state.nextTabletId = (state.nextTabletId or 0) + 1
		table.insert(state.tablets, {
			id = state.nextTabletId, text = text,
			gold = gold == true, kind = kind or 0,
			income = income, materials = materials,
			synthesized = not keepMaterials,
		})
		renderTablets(base)
		return nil, true
	end
	local targetSlot = selectedSlots[1]
	for _, slot in ipairs(selectedSlots) do
		if slot.index < targetSlot.index then
			targetSlot = slot
		end
	end
	local pet = placeChar(base, targetSlot, text, reading, income,
		color, glow, sizeTier)
	pet.materials = materials
	pet.synthesized = not keepMaterials
	pet.gold = gold == true
	pet.wordKind = kind or 0
	return pet, false
end

-- 選択スロットの検証（ためす・合体・並べる共通）
local function validateSelection(base, selectedIndices, minCount)
	if type(selectedIndices) ~= "table"
		or #selectedIndices < minCount
		or #selectedIndices > MAX_WORD_CHARS then
		return nil
	end
	local seen, selectedSlots, selectedChars = {}, {}, {}
	for _, index in ipairs(selectedIndices) do
		if type(index) ~= "number" or seen[index] then
			return nil
		end
		seen[index] = true
		local slot = base.slots[index]
		if not slot or not slot.active or not slot.pet
			or not slot.pet.hatched or not slot.pet.char then
			return nil
		end
		table.insert(selectedSlots, slot)
		table.insert(selectedChars, slot.pet.char)
	end
	return selectedSlots, selectedChars
end

-- 合成手数料: 結果のランク（収入）で決まる。足りなければ作れない。
function V12.synthFee(income)
	for _, tier in ipairs(V12.SYNTH_FEES) do
		if (income or 0) <= tier[1] then
			return tier[2]
		end
	end
	return 100000
end
function V12.chargeSynth(player, income)
	local fee = V12.synthFee(income)
	local money = getMoney(player)
	if not money or money.Value < fee then
		return nil, fee
	end
	money.Value = money.Value - fee
	return fee, fee
end

-- 組み合わせを試す（サーバーで検証する）
REM.tryCombine.OnServerInvoke = function(player, selectedIndices, selectedVariants)
	local baseIndex = playerBase[player]
	local state = playerState[player]
	if not baseIndex or not state then
		return { success = false, message = "文字を2個以上選んでね" }
	end
	local base = bases[baseIndex]
	local selectedSlots, selectedChars =
		validateSelection(base, selectedIndices, 2)
	if not selectedSlots then
		return { success = false, message = "その文字は使えないよ" }
	end
	-- v16修正: 小1ゲート（ひらがな合言葉）判定を既存レシピ検索より先に行う
	-- （「か」+「ぜ」が既存の「風」レシピに吸われてゲートが開かない不具合の防止）
	do
		local gate1 = GATES and GATES[1]
		if gate1 and not gateUnlocked(player, gate1) then
			local allHiraPre = true
			local preParts = {}
			for i = 1, #selectedSlots do
				local ch = selectedChars[i]
				if not V12.CORE.isHiraganaChar(ch) then
					allHiraPre = false
					break
				end
				local v = (type(selectedVariants) == "table" and selectedVariants[i]) or ch
				if type(v) == "string" and V12.CORE.isHiraganaChar(v)
					and V12.CORE.normalizeHiraForPool(v) == V12.CORE.normalizeHiraForPool(ch) then
					table.insert(preParts, v)
				else
					table.insert(preParts, ch)
				end
			end
			if allHiraPre and #preParts >= 1 then
				local preReading = table.concat(preParts, "")
				local pw = gatePassword(player, gate1)
				local normPreParts = {}
				for _, ch in ipairs(preParts) do
					table.insert(normPreParts, V12.CORE.normalizeHiraForPool(ch))
				end
				local normPwParts = {}
				for _, cp in utf8.codes(pw) do
					table.insert(normPwParts, V12.CORE.normalizeHiraForPool(utf8.char(cp)))
				end
				local normMatch = table.concat(normPreParts, "") == table.concat(normPwParts, "")
				if pw == preReading or normMatch then
					state.visitedZones = state.visitedZones or { [1] = true }
					state.visitedZones[2] = true
					REM.openGate:FireClient(player, gate1.index)
					sendStoneHint(player)
					V12.playSound(player, "gate")
					announce(player, "⛩️ 合言葉「" .. pw .. "」だ！1年生エリアへの門が開いた！")
					task.spawn(savePlayer, player)
					return {
						success = true, isNew = false, result = pw,
						message = "⛩️ 合言葉「" .. pw .. "」成功！1年生エリアへのゲートが開き、辞書にページが追加されたよ！"
					}
				end
			end
		end
	end
	local entry = findCombo(selectedChars)
	if not entry then
		-- v16: ひらがな読みで Gate 1 合言葉 or 漢字生成（既存合成レシピを壊さない）
		local allHira = true
		local readingParts = {}
		local fromHiraganaAreaOnly = true
		for i, slot in ipairs(selectedSlots) do
			local ch = selectedChars[i]
			if not V12.CORE.isHiraganaChar(ch) then
				allHira = false
				break
			end
			local v = (type(selectedVariants) == "table" and selectedVariants[i]) or ch
			if type(v) == "string" and V12.CORE.isHiraganaChar(v)
				and V12.CORE.normalizeHiraForPool(v) == V12.CORE.normalizeHiraForPool(ch) then
				table.insert(readingParts, v)
			else
				table.insert(readingParts, ch)
			end
			local zIdx = (slot.pet and slot.pet.zoneIndex) or 1
			if zIdx ~= 1 then
				fromHiraganaAreaOnly = false
			end
		end
		if allHira and #readingParts >= 1 then
			local readingStr = table.concat(readingParts, "")
			-- 1) 小1ゲート（ひらがな合言葉）判定
			local gate1 = GATES and GATES[1]
			if gate1 and not gateUnlocked(player, gate1) and gatePassword(player, gate1) == readingStr then
				state.visitedZones = state.visitedZones or { [1] = true }
				state.visitedZones[2] = true
				REM.openGate:FireClient(player, gate1.index)
				sendStoneHint(player)
				V12.playSound(player, "gate")
				announce(player, "⛩️ 合言葉「" .. readingStr .. "」だ！1年生エリアへの門が開いた！")
				task.spawn(savePlayer, player)
				return {
					success = true, isNew = false, result = readingStr,
					message = "⛩️ 合言葉「" .. readingStr .. "」成功！1年生エリアへのゲートが開き、辞書にページが追加されたよ！"
				}
			end
			-- 2) 音訓（読み）から漢字生成
			local candidates = V12.CORE.KANJI_BY_READING[readingStr]
			if candidates and #candidates > 0 then
				local chosen = nil
				for _, info in ipairs(candidates) do
					if V12.CORE.isZoneUnlocked(player, info.zoneIndex) then
						chosen = info
						break
					end
				end
				if not chosen then
					-- 未解放エリアに属する漢字 → 手元のひらがなを消さずに返す
					local lockedInfo = candidates[1]
					local zName = (ZONES[lockedInfo.zoneIndex] and ZONES[lockedInfo.zoneIndex].name) or "先のエリア"
					return {
						success = false,
						message = "🔒 「" .. readingStr .. "」の漢字は「" .. zName .. "」エリアだよ。まだ解放されていない！（文字は消えません）"
					}
				end
				if fromHiraganaAreaOnly and not (state.purchasedKanji and state.purchasedKanji[chosen.char]) then
					local zName = (ZONES[chosen.zoneIndex] and ZONES[chosen.zoneIndex].name) or "そのエリア"
					return {
						success = false,
						message = "🔒 「" .. chosen.char .. "」は「" .. zName .. "」のひらがなで作るか、辞書で先に買い取ろう！（文字は消えません）"
					}
				end
				local fee = V12.chargeSynth(player, chosen.income)
				if not fee then
					return { success = false,
						message = "💰 " .. formatMoney(V12.synthFee(chosen.income)) .. "円" }
				end
				local atBench = V12.nearBench(player)
				local luck = V12.luckGlow(player)
				local savedTrait = (state.purchasedKanji and state.purchasedKanji[chosen.char])
					and state.buyoutTraits and state.buyoutTraits[chosen.char] or nil
				local spawnIncome = (savedTrait and savedTrait.baseIncome) or chosen.income
				local spawnColor = rollCharColor()
				if savedTrait and type(savedTrait.color) == "table" and #savedTrait.color == 3 then
					spawnColor = Color3.new(savedTrait.color[1], savedTrait.color[2], savedTrait.color[3])
				end
				local spawnGlow = savedTrait and savedTrait.glow == true or false
				local spawnSize = (savedTrait and savedTrait.sizeTier)
					or ((atBench or luck > 0) and rollSizeTier((atBench and V12.BENCH_SIZE_GLOW or 0) + luck) or nil)
				local spawnGold = savedTrait and (savedTrait.gold == true or savedTrait.gilded == true) or false
				local pet = consumeAndDeliver(player, base, state,
					selectedSlots, chosen.char, chosen.reading, spawnIncome,
					spawnColor, spawnGlow, spawnSize,
					spawnGold, 1, false)
				if pet and savedTrait and savedTrait.gilded then
					pet.gilded = true
				end
				state.createdKanji = state.createdKanji or {}
				state.createdKanji[chosen.char] = true
				state.visitedZones = state.visitedZones or { [1] = true }
				state.visitedZones[chosen.zoneIndex] = true
				if state.targetKanji == chosen.char then
					state.targetKanji = nil
					state.targetMissCount = 0
				end
				tryPlacePending(player)
				V12.CORE.checkDictReadySound(player)
				task.spawn(savePlayer, player)
				local income = pet and pet.income or spawnIncome
				return {
					success = true, isNew = true, result = chosen.char,
					reading = chosen.reading, income = income,
					message = (savedTrait and "✨ 買取済み「" or "🎉 「") .. (savedTrait and (chosen.char .. "」が元の効果で復活したよ！") or (readingStr .. "」から漢字「" .. chosen.char .. "」が生まれた！"))
						.. " 💰" .. formatMoney(income) .. "/秒 -" .. formatMoney(fee) .. "円"
				}
			end
		end
		-- 外れても文字は消えない
		return { success = false,
			message = "はずれ… " .. table.concat(selectedChars, "＋")
				.. " では何も生まれなかった" }
	end
	local isPhrase = entry.kind == 5 or entry.kind == 6
	if (utf8.len(entry.result) or 0) >= TABLET_MIN_CHARS
		and tabletFull(state) then
		return { success = false,
			message = "🪨 石板の壁がいっぱい！壊して場所を空けてね" }
	end
	local fee = V12.chargeSynth(player, entry.income)
	if not fee then
		return { success = false,
			message = "💰 " .. formatMoney(V12.synthFee(entry.income)) .. "円" }
	end
	local atBench = V12.nearBench(player)
	local luck = V12.luckGlow(player)
	local pet, isTablet = consumeAndDeliver(player, base, state,
		selectedSlots, entry.result, entry.reading, entry.income,
		isPhrase and COMBO_COLORS[entry.kind] or rollCharColor(),
		isPhrase or entry.kind == 4,
		(atBench or luck > 0) and rollSizeTier(
			(atBench and V12.BENCH_SIZE_GLOW or 0) + luck) or nil,
		isPhrase, entry.kind, false)
	local isNew, bonus = registerDiscovery(player, entry)
	local benchDoubled
	bonus, benchDoubled = V12.benchBonus(player, bonus)
	local tinyMessage = V12.spawnTinyPair(player, base,
		entry.result, selectedChars)
	registerKanjiLink(player, entry.result)
	-- 訓読み完成ボーナス（発見済みでも毎回もらえる。
	-- エリアが進んでもひらがなを取る理由になる）
	local kunBonus = 0
	if entry.kind == 2 then
		kunBonus = entry.income * 3
		addMoney(player, kunBonus)
	end
	tryPlacePending(player)
	task.spawn(savePlayer, player)
	local income = pet and pet.income or entry.income
	return {
		success = true, isNew = isNew, result = entry.result,
		reading = entry.reading, income = income, bonus = bonus,
		message = "🎉 " .. table.concat(selectedChars, "＋") .. " ＝ 「"
			.. entry.result .. "」（" .. entry.reading .. "）"
			.. (pet and pet.sizeTier > 1 and (pet.sizeName .. "！") or "")
			.. (isTablet and "🪨石板に飾った！" or "")
			.. "💰" .. formatMoney(income) .. "/秒"
			.. (kunBonus > 0 and (" 訓読みボーナス 💰" .. formatMoney(kunBonus)) or "")
			.. " -" .. formatMoney(fee) .. "円"
			.. (bonus > 0 and (" 発見ボーナス 💰" .. formatMoney(bonus)
				.. (benchDoubled and "（🧪台の前で2倍！）" or "")) or "")
			.. (tinyMessage or ""),
	}
end

-- ===== v16: 辞書・買取・倉庫ハンドラ =====
REM12.getDict.OnServerInvoke = function(player)
	local state = playerState[player]
	local money = getMoney(player)
	if not state then
		return { firstPageText = V12.CORE.DICT_FIRST_PAGE, pages = {} }
	end
	local pages = {}
	for zIdx = 2, 8 do
		local z = ZONES[zIdx]
		if z then
			local visited = V12.CORE.isZoneUnlocked(player, zIdx)
			local seenUnvisited = state.unvisitedSeenZones and state.unvisitedSeenZones[zIdx] == true
			if visited or seenUnvisited then
				local items = {}
				if visited then
					for _, info in ipairs(V12.CORE.AREA_KANJI_LIST[zIdx] or {}) do
						local created = state.createdKanji and state.createdKanji[info.char] == true
						local bought = state.purchasedKanji and state.purchasedKanji[info.char] == true
						local price = V12.CORE.buyoutPrice(info.char, zIdx, state, money and money.Value or 0)
						table.insert(items, {
							char = info.char,
							reading = info.reading,
							zoneIndex = zIdx,
							created = created,
							bought = bought,
							buyoutPrice = price,
						})
					end
				end
				table.insert(pages, {
					zoneIndex = zIdx,
					name = z.name,
					visited = visited,
					items = items, -- 未訪問エリア（visited == false）は空（白紙ページ）
				})
			end
		end
	end
	return {
		firstPageText = V12.CORE.DICT_FIRST_PAGE,
		pages = pages,
		warehouseCap = V12.CORE.warehouseCap(state),
		warehouseCount = #(state.warehouse or {}),
		targetKanji = state.targetKanji,
		targetMissCount = state.targetMissCount or 0,
	}
end

REM12.buyoutKanji.OnServerInvoke = function(player, char, sourceType, sourceIndex)
	local state = playerState[player]
	local money = getMoney(player)
	if not state or not money or type(char) ~= "string" then
		return { success = false, message = "買取できないみたい" }
	end
	-- v16: オフラインボーナス受け取り
	if char == "__OFFLINE_CLAIM__" then
		local bonus = math.max(0, math.floor(tonumber(state.pendingOfflineBonus) or 0))
		if bonus <= 0 then
			player:SetAttribute("PendingOfflineBonus", 0)
			player:SetAttribute("PendingOfflineSecs", 0)
			return { success = false, message = "受け取れるボーナスはないよ" }
		end
		state.pendingOfflineBonus = 0
		state.pendingOfflineSecs = 0
		player:SetAttribute("PendingOfflineBonus", 0)
		player:SetAttribute("PendingOfflineSecs", 0)
		money.Value = money.Value + bonus
		V12.playSound(player, "buy")
		task.spawn(savePlayer, player)
		return {
			success = true,
			amount = bonus,
			message = "💰 留守中のボーナス " .. formatMoney(bonus) .. "円 を受け取ったよ！",
		}
	end
	-- v16: 辞書からの「探す」ターゲット設定
	if char == "__TARGET__" then
		local tChar = sourceType
		if type(tChar) ~= "string" or tChar == "" or state.targetKanji == tChar then
			state.targetKanji = nil
			state.targetMissCount = 0
			task.spawn(savePlayer, player)
			return { success = true, targetKanji = nil, message = "探索を解除したよ" }
		end
		state.targetKanji = tChar
		state.targetMissCount = 0
		task.spawn(savePlayer, player)
		local isBought = state.purchasedKanji and state.purchasedKanji[tChar] == true
		return {
			success = true, targetKanji = tChar,
			message = isBought
				and ("🎯 「" .. tChar .. "」を目標にした！ひらがなエリアでひらがなが集まりやすくなるよ！")
				or ("🎯 「" .. tChar .. "」を目標にした！該当エリアで50回出なかったら出現率アップ！")
		}
	end
	local traitSrc = nil
	local baseIndex = playerBase[player]
	local base = baseIndex and bases[baseIndex]
	if sourceType == "base" and base and type(sourceIndex) == "number" then
		local slot = base.slots and base.slots[sourceIndex]
		if slot and slot.pet and slot.pet.hatched then
			traitSrc = slot.pet
			char = slot.pet.char or char
		end
	elseif sourceType == "warehouse" and type(sourceIndex) == "number" then
		local item = state.warehouse and state.warehouse[sourceIndex]
		if item then
			traitSrc = item
			char = item.char or char
		end
	end
	local zIdx = nil
	for zi = 2, 8 do
		for _, info in ipairs(V12.CORE.AREA_KANJI_LIST[zi] or {}) do
			if info.char == char then
				zIdx = zi
				break
			end
		end
		if zIdx then break end
	end
	if not zIdx then
		return { success = false, message = "「" .. char .. "」は買取できない文字だよ" }
	end
	state.createdKanji = state.createdKanji or {}
	if not state.createdKanji[char] and not traitSrc then
		return { success = false, message = "先に一度「" .. char .. "」を作ってから買い取ろう！" }
	end
	state.purchasedKanji = state.purchasedKanji or {}
	state.buyoutTraits = state.buyoutTraits or {}
	if state.purchasedKanji[char] then
		return { success = false, message = "「" .. char .. "」はもう買取済みだよ" }
	end
	local price = V12.CORE.buyoutPrice(char, zIdx, state, money.Value)
	if money.Value < price then
		return { success = false, message = "💰 お金が足りないよ（必要: " .. formatMoney(price) .. "円）" }
	end
	money.Value = money.Value - price
	state.purchasedKanji[char] = true
	state.createdKanji[char] = true
	if traitSrc then
		local col = traitSrc.color
		local colArr = nil
		if typeof(col) == "Color3" then
			colArr = { col.R, col.G, col.B }
		elseif type(col) == "table" and #col == 3 then
			colArr = { col[1], col[2], col[3] }
		end
		state.buyoutTraits[char] = {
			sizeTier = traitSrc.sizeTier or 1,
			gilded = traitSrc.gilded == true,
			gold = traitSrc.gold == true,
			glow = traitSrc.glow == true,
			baseIncome = traitSrc.baseIncome or traitSrc.income,
			color = colArr,
		}
	end
	task.spawn(savePlayer, player)
	return {
		success = true,
		message = "📜 「" .. char .. "」を " .. formatMoney(price) .. "円で買い取った！効果つきでひらがなエリアから復活できるよ！"
	}
end

REM12.warehouseAction.OnServerInvoke = function(player, action, index, secondIndex)
	local baseIndex = playerBase[player]
	local state = playerState[player]
	if not baseIndex or not state then
		return { success = false, message = "いまは倉庫を使えないよ" }
	end
	local base = bases[baseIndex]
	state.warehouse = state.warehouse or {}
	local cap = V12.CORE.warehouseCap(state)
	local function packPet(pet)
		-- 色はColor3のまま入れない（セーブ全体が失敗する）。
		-- RGB数値で持ち、熟語の金印（gold）やzoneNameも落とさない。
		local color = pet.color or Color3.fromRGB(255, 255, 255)
		return {
			char = pet.char, reading = pet.reading,
			baseIncome = pet.baseIncome or pet.income,
			income = pet.income or 0, sizeTier = pet.sizeTier or 1,
			sizeName = pet.sizeName or "ふつう",
			zoneIndex = pet.zoneIndex or 1,
			zoneName = pet.zoneName,
			r = math.floor(color.R * 255 + 0.5),
			g = math.floor(color.G * 255 + 0.5),
			b = math.floor(color.B * 255 + 0.5),
			glow = pet.glow == true,
			gold = pet.gold == true,
			gilded = pet.gilded == true, wordKind = pet.wordKind or 0,
			materials = pet.materials,
			synthesized = pet.synthesized == true,
		}
	end
	local function restorePet(targetSlot, item)
		local ok, pet = pcall(function()
			return placeChar(
				base, targetSlot,
				item.char, item.reading or "",
				item.baseIncome or item.income or 0,
				(typeof(item.color) == "Color3" and item.color)
					or Color3.fromRGB(
						math.clamp(math.floor(tonumber(item.r) or 255), 0, 255),
						math.clamp(math.floor(tonumber(item.g) or 255), 0, 255),
						math.clamp(math.floor(tonumber(item.b) or 255), 0, 255)),
				item.glow == true,
				item.sizeTier or 1
			)
		end)
		if not ok or not pet then
			warn("[文字を盗め] 倉庫から基地への配置に失敗: " .. tostring(pet))
			return nil
		end
		pet.zoneIndex = item.zoneIndex or 1
		pet.zoneName = item.zoneName
		pet.gold = item.gold == true
		pet.gilded = item.gilded == true
		pet.wordKind = item.wordKind
		pet.materials = item.materials
		pet.synthesized = item.synthesized
		return pet
	end
	if action == "store" then
		local slot = base.slots[index]
		if not slot or not slot.active or not slot.pet or not slot.pet.hatched then
			return { success = false, message = "その文字は倉庫に入れられないよ" }
		end
		if #state.warehouse >= cap then
			return { success = false, message = "倉庫がいっぱいだよ！（上限 " .. cap .. "個）" }
		end
		local pet = slot.pet
		table.insert(state.warehouse, packPet(pet))
		if pet.body then pet.body:Destroy() end
		slot.pet = nil
		tryPlacePending(player)
		V12.CORE.checkDictReadySound(player)
		task.spawn(savePlayer, player)
		return { success = true, message = "📦 「" .. pet.char .. "」を倉庫（収入なし・保護）に預けたよ！", warehouse = state.warehouse, cap = cap }
	elseif action == "retrieve" then
		local item = state.warehouse[index]
		if not item then
			return { success = false, message = "その文字は見つからないよ" }
		end
		local emptySlot = nil
		for _, s in ipairs(base.slots) do
			if s.active and not s.pet then
				emptySlot = s
				break
			end
		end
		if not emptySlot then
			return { success = false, message = "基地の枠がいっぱいだよ！" }
		end
		local placed = restorePet(emptySlot, item)
		if not placed then
			return { success = false, message = "配置に失敗したよ（文字は倉庫のまま残ってるよ）", warehouse = state.warehouse, cap = cap }
		end
		table.remove(state.warehouse, index)
		V12.CORE.checkDictReadySound(player)
		task.spawn(savePlayer, player)
		return { success = true, message = "🏠 「" .. item.char .. "」を基地に戻したよ！", warehouse = state.warehouse, cap = cap }
	elseif action == "swap" then
		local slot = base.slots[index]
		local whIdx = secondIndex
		local whItem = whIdx and state.warehouse[whIdx] or nil
		if not slot or not slot.active or not slot.pet or not slot.pet.hatched then
			return { success = false, message = "基地で入れ替えたい文字を選んでね" }
		end
		if not whItem then
			return { success = false, message = "倉庫で入れ替えたい文字を選んでね" }
		end
		local fromBase = packPet(slot.pet)
		local oldBody = slot.pet.body
		slot.pet = nil
		local placed = restorePet(slot, whItem)
		if not placed then
			-- 失敗時は元の文字を安全に戻す
			restorePet(slot, fromBase)
			return { success = false, message = "入れ替えに失敗したよ（文字はそのまま残ってるよ）", warehouse = state.warehouse, cap = cap }
		end
		if oldBody then oldBody:Destroy() end
		state.warehouse[whIdx] = fromBase
		V12.CORE.checkDictReadySound(player)
		task.spawn(savePlayer, player)
		return { success = true,
			message = "🔄 「" .. fromBase.char .. "」と「" .. whItem.char .. "」を入れ替えたよ！",
			warehouse = state.warehouse, cap = cap }
	elseif action == "best" then
		local targetSlots = {}
		local pool = {}
		for _, s in ipairs(base.slots) do
			if s.active then
				if not s.pet then
					table.insert(targetSlots, s)
				elseif s.pet.hatched then
					table.insert(targetSlots, s)
					table.insert(pool, packPet(s.pet))
					if s.pet.body then s.pet.body:Destroy() end
					s.pet = nil
				end
			end
		end
		for _, item in ipairs(state.warehouse) do
			table.insert(pool, item)
		end
		table.sort(pool, function(a, b)
			return (a.income or 0) > (b.income or 0)
		end)
		local placedCount = 0
		local newWh = {}
		for _, item in ipairs(pool) do
			if placedCount < #targetSlots then
				local targetSlot = targetSlots[placedCount + 1]
				if restorePet(targetSlot, item) then
					placedCount += 1
				else
					table.insert(newWh, item)
				end
			else
				table.insert(newWh, item)
			end
		end
		state.warehouse = newWh
		V12.CORE.checkDictReadySound(player)
		task.spawn(savePlayer, player)
		return { success = true,
			message = "⚡ 収入が高い順に " .. placedCount .. "個を基地へ配置したよ！",
			warehouse = state.warehouse, cap = cap }
	elseif action == "list" then
		return { success = true, warehouse = state.warehouse, cap = cap }
	end
	return { success = false, message = "不明な操作だよ" }
end

-- 対変換: 日本語を1個使って、対の英語を作る（2026-12-28 達也）。
-- 日本語は消費される。ちいさい漢字は変換できない。
-- 対変換で作った英語からは、ちいさい漢字は生まれない。
REM12.convertPair.OnServerInvoke = function(player, index)
	local baseIndex = playerBase[player]
	local state = playerState[player]
	if not baseIndex or not state or type(index) ~= "number" then
		return { success = false, message = "対変換する文字を1個選んでね" }
	end
	local base = bases[baseIndex]
	local slot = base.slots[index]
	if not slot or not slot.active or not slot.pet
		or not slot.pet.hatched or not slot.pet.char then
		return { success = false, message = "その文字は対変換できないよ" }
	end
	local pair = V12.PAIR_BY_JP[slot.pet.char]
	if not pair then
		return { success = false,
			message = "「" .. slot.pet.char
				.. "」には対の英語がないみたい（海→SEAみたいな対だけ）" }
	end
	if slot.pet.sizeTier == 0 then
		return { success = false,
			message = "ちいさい「" .. pair.jp .. "」は対変換できないよ" }
	end
	if (utf8.len(pair.en) or 0) >= TABLET_MIN_CHARS
		and tabletFull(state) then
		return { success = false,
			message = "🪨 石板の壁がいっぱい！壊して場所を空けてね" }
	end
	local atBench = V12.nearBench(player)
	local luck = V12.luckGlow(player)
	local pet, isTablet = consumeAndDeliver(player, base, state,
		{ slot }, pair.en, pair.enReading, pair.enIncome,
		rollCharColor(), false,
		(atBench or luck > 0) and rollSizeTier(
			(atBench and V12.BENCH_SIZE_GLOW or 0) + luck) or nil,
		false, 40, false)
	local isNew, bonus = registerDiscovery(player, pair.entry)
	local benchDoubled
	bonus, benchDoubled = V12.benchBonus(player, bonus)
	tryPlacePending(player)
	task.spawn(savePlayer, player)
	local income = pet and pet.income or pair.enIncome
	return {
		success = true, isNew = isNew, result = pair.en,
		income = income, bonus = bonus,
		message = "🔄 「" .. pair.jp .. "」を使って「" .. pair.en
			.. "」（" .. pair.enReading .. "）ができた！"
			.. (pet and pet.sizeTier > 1
				and (pet.sizeName .. "！") or "")
			.. (isTablet and "🪨石板に飾った！" or "")
			.. "💰" .. formatMoney(income) .. "/秒 -" .. formatMoney(fee) .. "円"
			.. (bonus > 0 and (" 発見ボーナス 💰" .. formatMoney(bonus)
				.. (benchDoubled and "（🧪台の前で2倍！）" or "")) or ""),
	}
end

-- 文字を売る・捨てる（枠を空ける）
REM.sellChar.OnServerInvoke = function(player, index, mode)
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
			message = "💰 「" .. char .. "」を " .. formatMoney(price) .. "円で売った！" }
	end
	return { success = true, message = "「" .. char .. "」を手放した" }
end

-- 合体: 持っている文字を2個以上くっつけると、必ず何か生まれる（v11で無限化）。
-- 決まった組み合わせに当たれば必ずその結果（図鑑発見も兼ねる）。
-- 外れても材料は失われず、結果の「格」は材料で決まる:
--  一番格の高い材料を軸に、他の材料は4割ずつ上乗せ、
--  個数が多いほど少しボーナス（最大+30%）。同じ材料の組み合わせからは
--  必ず同じ文字が生まれる（ランダムなのは大きさ・色と、ごく低確率の大当たりだけ）。
-- 大当たり確率は材料が多いほど少し上がる（0.8%〜3%）。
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

-- 材料の収入から結果の格（目標収入）を決める
local function fuseTargetIncome(incomes)
	local sum, strongest = 0, 0
	for _, value in ipairs(incomes) do
		sum = sum + value
		strongest = math.max(strongest, value)
	end
	local power = strongest + 0.4 * (sum - strongest)
	local countBonus = 1 + 0.05 * math.min(math.max(#incomes - 2, 0), 6)
	return math.min(2200,
		math.max(1, math.floor(power * 0.95 * countBonus)))
end

-- 同じ材料の組み合わせからは必ず同じ結果になるためのハッシュ
local function materialHash(chars)
	local sorted = {}
	for _, char in ipairs(chars) do
		table.insert(sorted, char)
	end
	table.sort(sorted)
	local hash = 5381
	for _, char in ipairs(sorted) do
		for _, codepoint in utf8.codes(char) do
			hash = (hash * 33 + codepoint) % 2147483647
		end
		hash = (hash * 33 + #chars) % 2147483647
	end
	return hash
end

REM.fuseChars.OnServerInvoke = function(player, selectedIndices)
	local baseIndex = playerBase[player]
	local state = playerState[player]
	if not baseIndex or not state then
		return { success = false, message = "合体させる文字を2個以上選んでね" }
	end
	local base = bases[baseIndex]
	local selectedSlots, selectedChars =
		validateSelection(base, selectedIndices, 2)
	if not selectedSlots then
		return { success = false, message = "その文字は合体できないよ" }
	end
	local incomes, materialSize = {}, 1
	for _, slot in ipairs(selectedSlots) do
		table.insert(incomes,
			slot.pet.sizeTier == 0 and slot.pet.income
				or slot.pet.baseIncome or slot.pet.income)
		materialSize = math.max(materialSize, slot.pet.sizeTier or 1)
	end
	local entry = findCombo(selectedChars)
	-- 決まった組み合わせに当たったら必ずそれができる
	local luck = V12.luckGlow(player) -- 🎆 花火の幸運
	local jackpotRate = math.min(0.04,
		FUSION_JACKPOT_RATE + 0.002 * (#selectedSlots - 2)
		+ (luck > 0 and 0.01 or 0))
	local jackpot = not entry and math.random() < jackpotRate

	-- 大きい素材の合体は、たまに大きさを引き継ぐ
	-- 実物の台の前ではサイズ抽選が良くなる
	local sizeTier = rollSizeTier(
		(V12.nearBench(player) and V12.BENCH_SIZE_GLOW or 0) + luck)
	if materialSize > sizeTier and math.random() < 0.35 then
		sizeTier = materialSize
	end

	local resultChar, resultReading, resultIncome, color, glow
	local gold, kind = false, 0
	local discoveryEntry = entry
	if jackpot then
		local prize = JACKPOT_POOL[math.random(1, #JACKPOT_POOL)]
		resultChar, resultReading, resultIncome =
			prize.char, prize.reading, prize.income
		color, glow = COMBO_COLORS[4], true
		sizeTier = math.max(sizeTier, 3)
		-- 大当たりが図鑑の言葉なら発見として記録する
		for _, candidate in ipairs(COMBOS) do
			if candidate.result == resultChar then
				discoveryEntry = candidate
				break
			end
		end
		if discoveryEntry then
			kind = discoveryEntry.kind
			gold = kind == 5 or kind == 6
		end
	elseif entry then
		resultChar, resultReading, resultIncome =
			entry.result, entry.reading, entry.income
		kind = entry.kind
		gold = kind == 5 or kind == 6
		color = gold and COMBO_COLORS[kind] or rollCharColor()
		glow = gold or kind == 4
	else
		-- 外れても必ず生まれる。格は材料で決まり、同じ材料なら同じ結果。
		-- 熟語・ことわざ・コレクション系はランダムでは出ない（並べて作るもの）。
		local target = fuseTargetIncome(incomes)
		local pool = {}
		for _, candidate in ipairs(COMBOS) do
			if candidate.kind <= 4
				and candidate.income >= target * 0.45
				and candidate.income <= target * 1.2 then
				table.insert(pool, candidate)
			end
		end
		if #pool == 0 then
			for _, candidate in ipairs(COMBOS) do
				if candidate.kind <= 4
					and candidate.income <= math.max(target * 1.2, 30) then
					table.insert(pool, candidate)
				end
			end
		end
		if #pool == 0 then
			pool = { COMBOS[1] }
		end
		table.sort(pool, function(a, b)
			if a.income ~= b.income then
				return a.income < b.income
			end
			return a.id < b.id
		end)
		local picked = pool[materialHash(selectedChars) % #pool + 1]
		resultChar, resultReading = picked.result, picked.reading
		resultIncome = math.max(picked.income, target)
		kind = picked.kind
		color, glow = rollCharColor(), picked.kind == 4
	end

	if (utf8.len(resultChar) or 0) >= TABLET_MIN_CHARS
		and tabletFull(state) then
		return { success = false,
			message = "🪨 石板の壁がいっぱい！壊して場所を空けてね" }
	end
	local fee = V12.chargeSynth(player, resultIncome)
	if not fee then
		return { success = false,
			message = "💰 " .. formatMoney(V12.synthFee(resultIncome)) .. "円" }
	end
	local pet, isTablet = consumeAndDeliver(player, base, state,
		selectedSlots, resultChar, resultReading, resultIncome,
		color, glow, sizeTier, gold, kind, false)
	local isNew, bonus = false, 0
	if discoveryEntry then
		isNew, bonus = registerDiscovery(player, discoveryEntry)
	end
	local benchDoubled
	bonus, benchDoubled = V12.benchBonus(player, bonus)
	local tinyMessage = V12.spawnTinyPair(player, base,
		resultChar, selectedChars)
	registerKanjiLink(player, resultChar)
	tryPlacePending(player)
	task.spawn(savePlayer, player)
	local income = pet and pet.income or resultIncome
	local sizeName = pet and pet.sizeName or SIZE_TIERS[sizeTier].name
	if jackpot then
		announce(player, "🌟 大当たり！！「"
			.. table.concat(selectedChars, "＋") .. "」から「"
			.. resultChar .. "」が生まれた！！")
		return { success = true, jackpot = true, isNew = isNew,
			result = resultChar, income = income, bonus = bonus,
			message = "🌟 大当たり！！ " .. table.concat(selectedChars, "＋")
				.. " ＝ 「" .. resultChar .. "」（" .. resultReading
				.. "）" .. sizeName .. "！"
				.. (isTablet and "🪨石板に飾った！" or "")
				.. "💰" .. formatMoney(income) .. "/秒 -" .. formatMoney(fee) .. "円" }
	end
	return { success = true, isNew = isNew, result = resultChar,
		income = income, bonus = bonus,
		message = "✨ 合体！ " .. table.concat(selectedChars, "＋")
			.. " ＝ 「" .. resultChar .. "」（" .. resultReading .. "）"
			.. (sizeTier > 1 and (sizeName .. "！") or "")
			.. (isTablet and "🪨石板に飾った！" or "")
			.. "💰" .. formatMoney(income) .. "/秒"
			.. (bonus > 0 and (" 発見ボーナス 💰" .. formatMoney(bonus)
				.. (benchDoubled and "（🧪台の前で2倍！）" or "")) or "")
			.. (tinyMessage or "") }
end


-- ===== 無限並べ（言葉・石板づくり）=====
-- 並べた順番そのままが言葉になる。3文字以下は立体の言葉、
-- 4文字以上は石板になって壁に飾られる。自由な文章もそのまま残せる。
function materialSnapshot(pet)
	if pet.materials then
		return pet.materials -- 言葉を素材にしたら元の文字に戻して数える
	end
	local color = pet.color or Color3.fromRGB(255, 255, 255)
	return { {
		char = pet.char, reading = pet.reading or "",
		-- ちいさい文字は、材料としても小さい価値で数える
		baseIncome = pet.sizeTier == 0 and pet.income
			or pet.baseIncome or pet.income,
		sizeTier = pet.sizeTier or 1,
		r = math.floor(color.R * 255 + 0.5),
		g = math.floor(color.G * 255 + 0.5),
		b = math.floor(color.B * 255 + 0.5),
		glow = pet.glow or false,
	} }
end

local function filterFreeText(player, text)
	-- 自由文章は他の人にも見えるので、Robloxのフィルタを通す。
	-- 失敗したら安全側に倒して作らせない。
	local ok, result = pcall(function()
		return TextService:FilterStringAsync(text, player.UserId)
	end)
	if not ok or not result then
		return nil
	end
	local ok2, filtered = pcall(function()
		return result:GetNonChatStringForBroadcastAsync()
	end)
	if not ok2 then
		return nil
	end
	return filtered
end

REM.makeWord.OnServerInvoke = function(player, selectedIndices)
	local baseIndex = playerBase[player]
	local state = playerState[player]
	if not baseIndex or not state then
		return { success = false, message = "文字を並べてね" }
	end
	local base = bases[baseIndex]
	local selectedSlots, tokens =
		validateSelection(base, selectedIndices, 1)
	if not selectedSlots then
		return { success = false, message = "その文字は使えないよ" }
	end
	local totalChars = 0
	for _, token in ipairs(tokens) do
		totalChars = totalChars + (utf8.len(token) or 1)
	end
	if totalChars < 2 then
		return { success = false, message = "2文字以上並べてね" }
	end
	if totalChars > MAX_WORD_CHARS then
		return { success = false,
			message = "並べられるのは" .. MAX_WORD_CHARS .. "文字までだよ" }
	end
	local text = table.concat(tokens)
	-- 決まった組み合わせ・熟語・ことわざ・カテゴリに一致するか
	local entry = findCombo(tokens)
	-- 対変換のレシピ（材料は日本語1個）に、言葉そのものを
	-- 並べただけでは当たらないようにする（発見の誤登録防止）
	if entry and entry.kind == 40 and text ~= entry.result then
		entry = nil
	end
	if not entry then
		for _, candidate in ipairs(COMBOS) do
			if candidate.result == text then
				entry = candidate
				break
			end
		end
	end
	local isPhrase = entry ~= nil
		and (entry.kind == 5 or entry.kind == 6)
	if totalChars >= TABLET_MIN_CHARS and tabletFull(state) then
		return { success = false,
			message = "🪨 石板の壁がいっぱい！壊して場所を空けてね" }
	end
	if not entry then
		local filtered = filterFreeText(player, text)
		if filtered == nil then
			return { success = false,
				message = "いまは言葉を作れないみたい。少し待ってね" }
		end
		if filtered ~= text then
			return { success = false,
				message = "その言葉は飾れないみたい。並べ替えてみてね" }
		end
	end
	-- 材料の収入合計（自由な言葉の収入計算用）
	local materialIncome = 0
	for _, slot in ipairs(selectedSlots) do
		for _, material in ipairs(materialSnapshot(slot.pet)) do
			materialIncome = materialIncome + (material.baseIncome or 0)
		end
	end
	local isTablet = totalChars >= TABLET_MIN_CHARS
	local income
	if entry then
		income = entry.income
	elseif isTablet then
		income = math.max(5,
			math.floor(materialIncome * 0.5) + totalChars * 2)
	else
		income = math.max(5, math.floor(materialIncome * 0.8))
	end
	local fee = 0
	if entry then
		fee = V12.chargeSynth(player, entry.income)
		if not fee then
			return { success = false,
				message = "💰 " .. formatMoney(V12.synthFee(entry.income)) .. "円" }
		end
	end
	local pet = consumeAndDeliver(player, base, state, selectedSlots,
		text, entry and entry.reading or text, income,
		isPhrase and COMBO_COLORS[entry.kind] or rollCharColor(),
		isPhrase, 1, isPhrase, entry and entry.kind or 0, true)
	local isNew, bonus = false, 0
	if entry then
		isNew, bonus = registerDiscovery(player, entry)
	end
	local benchDoubled
	bonus, benchDoubled = V12.benchBonus(player, bonus)
	local tinyMessage = V12.spawnTinyPair(player, base, text, tokens)
	registerKanjiLink(player, text)
	local message
	if isTablet then
		message = (isPhrase and "🌟 " or "🪨 ") .. "石板「" .. text
			.. "」を飾った！💰" .. income .. "/秒"
	else
		message = (isPhrase and "🌟 " or "✨ ") .. "「" .. text
			.. "」ができた！💰" .. formatMoney(pet and pet.income or income) .. "/秒"
	end
	if fee > 0 then
		message = message .. " -" .. formatMoney(fee) .. "円"
	end
	if bonus > 0 then
		message = message .. " 発見ボーナス 💰" .. formatMoney(bonus)
			.. (benchDoubled and "（🧪台の前で2倍！）" or "")
	end
	if tinyMessage then
		message = message .. tinyMessage
	end
	tryPlacePending(player)
	task.spawn(savePlayer, player)
	return { success = true, isNew = isNew, result = text,
		gold = isPhrase, message = message }
end

-- 石板・言葉を壊すと、使った文字が全部戻ってくる
REM.breakWord.OnServerInvoke = function(player, kind, id)
	local baseIndex = playerBase[player]
	local state = playerState[player]
	if not baseIndex or not state then
		return { success = false, message = "いまはできないみたい" }
	end
	local base = bases[baseIndex]
	local materials, text = nil, nil
	local tabletIndex = nil
	local wordSlot = nil
	local synthesized = false
	-- 材料が記録されていない合成文字（この機能より前に作ったもの）は、
	-- レシピの材料、それも分からなければ1文字ずつに戻す
	local function fallbackMaterials(word, baseIncome, color)
		local chars = nil
		for _, entry in ipairs(COMBOS) do
			if entry.result == word and entry.recipes[1] then
				chars = entry.recipes[1]
				break
			end
		end
		if not chars then
			chars = {}
			for _, code in utf8.codes(word) do
				table.insert(chars, utf8.char(code))
			end
		end
		local catalog = V12.callCatalog and V12.callCatalog()
		local list = {}
		for _, char in ipairs(chars) do
			local known = catalog and catalog.byChar[char]
			table.insert(list, {
				char = char,
				reading = known and known.reading or char,
				baseIncome = known and known.income
					or math.max(1, math.floor(
						(baseIncome or #chars) / #chars)),
				sizeTier = 1,
				r = math.floor((color and color.R or 1) * 255 + 0.5),
				g = math.floor((color and color.G or 1) * 255 + 0.5),
				b = math.floor((color and color.B or 1) * 255 + 0.5),
				glow = false,
			})
		end
		return list
	end
	if kind == "tablet" and type(id) == "number" then
		for i, tablet in ipairs(state.tablets or {}) do
			if tablet.id == id then
				tabletIndex = i
				materials = tablet.materials
				text = tablet.text
				synthesized = tablet.synthesized == true
				if not materials then
					materials = fallbackMaterials(text,
						tablet.income, nil)
					synthesized = true
				end
				break
			end
		end
	elseif kind == "slot" and type(id) == "number" then
		local slot = base.slots[id]
		if slot and slot.pet and slot.pet.hatched and slot.pet.char
			and (slot.pet.materials
				or (utf8.len(slot.pet.char) or 0) >= 2) then
			wordSlot = slot
			materials = slot.pet.materials
			text = slot.pet.char
			synthesized = slot.pet.synthesized == true
				or not slot.pet.materials
			if not materials then
				materials = fallbackMaterials(text,
					slot.pet.baseIncome or slot.pet.income,
					slot.pet.color)
			end
		end
	end
	if not materials or #materials == 0 then
		return { success = false, message = "壊せる言葉が見つからないよ" }
	end
	-- 合成した文字の分解には、材料の中で一番難しいエリア用の
	-- スパナが必要（2回まで使える消耗品。分解料金は無料）。
	-- 並べた言葉・石板は今まで通り無料で壊せる。
	local wrenchZone = synthesized
		and V12.requiredWrenchZone(materials, text) or nil
	if wrenchZone and V12.wrenchUses(state, wrenchZone) <= 0 then
		return { success = false,
			message = "🔧 分解には「" .. V12.wrenchName(wrenchZone)
				.. "」が必要だよ。お店で💰"
				.. formatMoney(V12.WRENCH_PRICES[wrenchZone])
				.. "円で買えるよ（" .. V12.WRENCH_USES .. "回使える）" }
	end
	-- 戻る文字の数だけ空き枠が要る（言葉自身の枠も数える）
	local freeSlots = {}
	for _, slot in ipairs(base.slots) do
		if slot.active and (not slot.pet or slot == wordSlot) then
			table.insert(freeSlots, slot)
		end
	end
	if #freeSlots < #materials then
		return { success = false,
			message = "🏠 基地の空きが足りないよ（あと"
				.. (#materials - #freeSlots) .. "枠）" }
	end
	-- 分解が確定したのでスパナの残り回数を1つ減らす
	local wrenchLeft = nil
	if wrenchZone then
		state.wrenches = state.wrenches or {}
		wrenchLeft = V12.wrenchUses(state, wrenchZone) - 1
		state.wrenches[wrenchZone] = wrenchLeft
	end
	if tabletIndex then
		table.remove(state.tablets, tabletIndex)
		renderTablets(base)
	end
	if wordSlot then
		if wordSlot.pet.body then
			wordSlot.pet.body:Destroy()
		end
		wordSlot.pet = nil
	end
	for i, material in ipairs(materials) do
		placeChar(base, freeSlots[i], material.char,
			material.reading or "",
			math.max(1, math.floor(material.baseIncome or 1)),
			Color3.fromRGB(material.r or 255, material.g or 255,
				material.b or 255),
			material.glow == true,
			math.clamp(material.sizeTier or 1, 0, #SIZE_TIERS))
	end
	task.spawn(savePlayer, player)
	return { success = true,
		message = (wrenchZone and "🧩 " or "🔨 ") .. "「" .. text
			.. "」を" .. (wrenchZone and "分解して" or "壊して")
			.. "、文字が" .. #materials .. "個戻ってきた"
			.. (wrenchZone and ("（🔧" .. V12.wrenchName(wrenchZone)
				.. " 残り" .. (wrenchLeft or 0) .. "回）") or "") }
end

-- 図鑑（未発見の答えは送らない。ヒントを買うと少しずつ詳しくなる）
REM.getZukan.OnServerInvoke = function(player)
	local state = playerState[player]
	local hintLevel = state and V12.syncHint(player) or 0
	local gate = state and nextGate(player) or nil
	local gatePasswordText = gate and gatePassword(player, gate) or nil
	-- 合言葉ヒントは買った人だけに、自分の合言葉の分だけ1つ出す。
	-- Lv3（100万円）で言い換え、Lv4で読み、Lv5で合言葉そのもの。
	local gateHint = nil
	if gate and hintLevel >= 3 then
		local phrase = gate.hints[gatePasswordText]
		local areaClue = gatePasswordAreaHint(player, gate)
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
				.. "」読みは「" .. reading .. "」" .. areaClue
		else
			gateHint = "⛩️ 次の門の合言葉ヒント「" .. phrase .. "」" .. areaClue
		end
	end
	local entries = {}
	for _, entry in ipairs(COMBOS) do
		if state and state.discovered[entry.id] then
			table.insert(entries, {
				id = entry.id, kind = entry.kind, discovered = true,
				materials = entry.recipes[1], result = entry.result,
				reading = entry.reading, income = entry.income,
				desc = entry.desc,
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
function V12.bagTotal(state)
	local total = 0
	for _, n in pairs(state and state.bagItems or {}) do
		total = total + n
	end
	return total
end
-- 手に入れたら、枠が空いていればそのまま持ち物へ入れる
function V12.autoBag(state, kind, count)
	if not state then return end
	state.bagItems = state.bagItems or {}
	local room = 5 - V12.bagTotal(state)
	local add = math.min(room, count or 1)
	if add > 0 then
		state.bagItems[kind] = (state.bagItems[kind] or 0) + add
	end
end
local function ensurePocket(state)
	if not state then
		return { "flute", "wing", "firework", "speed", "jump" }
	end
	if type(state.pocket) ~= "table" then
		state.pocket = { "flute", "wing", "firework", "speed", "jump" }
	end
	for i = 1, 5 do
		if type(state.pocket[i]) ~= "string" then
			state.pocket[i] = ""
		end
	end
	return state.pocket
end
local function itemCounts(state)
	local counts = {}
	for kind in pairs(V12.ITEM_PRICES) do
		counts[kind] = state and state.items and state.items[kind] or 0
	end
	counts.bag = {}
	for kind in pairs(V12.ITEM_PRICES) do
		counts.bag[kind] = state and state.bagItems
			and state.bagItems[kind] or 0
	end
	counts.bagTotal = V12.bagTotal(state)
	local pocket = ensurePocket(state)
	counts.pocket = {}
	for i = 1, 5 do
		counts.pocket[i] = pocket[i] or ""
	end
	return counts
end

local function shopLevelText(kind, state)
	if kind == "shoe" then
		return "Lv" .. state.shoe
	elseif kind == "leg" then
		return "Lv" .. (state.legLevel or 0)
	elseif kind == "carry" then
		return "Lv" .. (state.carryLevel or 0)
			.. "（" .. V12.carryCap(state) .. "個）"
	elseif kind == "expand" then
		return V12.slotCapacity(state) .. "個"
	elseif kind == "omamori" then
		return "Lv" .. state.omamori
	elseif kind == "hint" then
		return "Lv" .. (state.hint or 0)
	elseif kind == "wall" then
		return tabletCap(state) .. "枚"
	elseif kind == "second" then
		return state.secondFloor and "二階建て" or "まだ一階"
	elseif kind == "third" then
		return state.thirdFloor and "三階建て"
			or (state.secondFloor and "二階建て" or "まだ一階")
	elseif kind == "headlight" then
		return state.headlight and "ついてる" or "まだ"
	elseif kind == "hlrange" then
		return "距離 " .. (state.headlightRange or 0)
	elseif kind == "hlangle" then
		return "範囲 " .. (state.headlightAngle or 0)
	elseif kind == "hlreset" then
		return "距離 " .. (state.headlightRange or 0)
			.. " / 範囲 " .. (state.headlightAngle or 0)
	elseif kind == "dragon" then
		return (state.dragonLevel or 0) > 0
			and ("段階" .. state.dragonLevel) or "まだない"
	elseif kind == "gacha" then
		return "1回"
	elseif kind == "gacha10" then
		return "10回"
	elseif string.match(kind, "^acc_") then
		local accId = string.match(kind, "^acc_(%w+)$")
		return state.equippedAccessory == accId and "つけてる" or "もってる"
	elseif V12.ITEM_PRICES[kind] then
		return "もってる " .. (state.items and state.items[kind] or 0) .. "個"
	elseif string.match(kind, "^roof_") then
		local index = tonumber(string.match(kind, "^roof_(%d+)$"))
		if state.roofColor == index then
			return "いまこれ"
		end
		return (state.roofOwned and state.roofOwned[index])
			and "もってる" or "まだ"
	elseif string.match(kind, "^wrench_") then
		local wrenchZone = tonumber(string.match(kind, "^wrench_(%d+)$"))
		local uses = V12.wrenchUses(state, wrenchZone)
		return uses > 0 and ("残り" .. uses .. "回") or "まだ"
	elseif string.match(kind, "^monument_") then
		local monumentKind = tonumber(string.match(kind, "^monument_(%d+)$"))
		return (state.monuments and state.monuments[monumentKind])
			and "建ってる" or "コンプリート済み"
	else
		return "Lv" .. state.machine
	end
end

-- ガチャの景品一覧と確率（店で先に見える。景品表から自動生成）
function V12.gachaDetailText()
	local lines = { "🎰 景品一覧（1回ごとの確率）" }
	for _, tier in ipairs(V12.GACHA_PRIZES) do
		local names = {}
		for _, prize in ipairs(tier.items) do
			table.insert(names, prize[3])
		end
		table.insert(lines, tier.icon .. tier.rarity .. " "
			.. tier.rate .. "%： " .. table.concat(names, "／"))
	end
	table.insert(lines,
		"※同じレア度の中では均等。伝説は羽1%・呼ぶボタン1%。")
	table.insert(lines,
		"※アクセサリーは1つだけ装備（店でつけ替え）。重複したら🛡️まもりに変換。")
	table.insert(lines, "※引いた結果は全員にアナウンスされるよ。")
	return table.concat(lines, "\n")
end

local function getShopState(player)
	local state = playerState[player]
	if state then
		V12.syncHint(player) -- 門を越えていたらヒント表示もゼロから
	end
	local money = getMoney(player)
	local items = {}
	-- 実物のお店（カウンター前）で開くと全品2割引。
	-- 位置はサーバー側で確認するので、手元ボタンでは通常価格。
	local atShop = V12.nearShop(player)
	local function addItem(def)
		local price = state and shopPrice(def.kind, state) or nil
		local origPrice = price
		if atShop and price and price > 0 then
			price = math.floor(price * V12.SHOP_DISCOUNT)
		end
		local item = {
			kind = def.kind, icon = def.icon, name = def.name,
			desc = def.desc,
			levelText = state and shopLevelText(def.kind, state) or "",
			price = price or 0, maxed = price == nil,
			origPrice = origPrice or 0,
		}
		if def.kind == "dragon" and state
			and (state.dragonLevel or 0) >= 5 then
			-- 最終段階は1垓円の無量大数の龍像
			item.name = "無量大数の龍像"
			item.desc = "金の龍像の最終段階。まじかよ、の値段"
		end
		if def.kind == "gacha" or def.kind == "gacha10" then
			item.detail = V12.gachaDetailText()
		end
		if string.match(def.kind, "^acc_") then
			local accId = string.match(def.kind, "^acc_(%w+)$")
			item.buttonText = state
				and state.equippedAccessory == accId
				and "はずす" or "つける"
		end
		if def.kind == "third" and state and not state.secondFloor then
			item.locked = true
			item.buttonText = "二階建てに\nなってから"
		elseif def.kind == "headlight" and state and state.headlight then
			item.locked = true
			item.buttonText = "購入済み"
		elseif (def.kind == "hlrange" or def.kind == "hlangle" or def.kind == "hlreset")
			and state and not state.headlight then
			item.locked = true
			item.buttonText = "先に購入"
		elseif def.kind == "hlreset" and state and state.headlight
			and ((state.headlightRange or 0) + (state.headlightAngle or 0)) == 0 then
			item.locked = true
			item.buttonText = "初期状態"
		elseif string.match(def.kind, "^roof_") and price == 0 then
			item.buttonText = "つける"
		end
		table.insert(items, item)
	end
	for _, def in ipairs(SHOP_DEFS) do
		addItem(def)
	end
	-- 分解スパナ（エリアごと。材料の一番難しいエリア用が必要）
	for zoneIndex in ipairs(ZONES) do
		addItem(shopItemDef("wrench_" .. zoneIndex, state))
	end
	-- 持っているアクセサリー（つけ替え用に店に並ぶ）
	if state and state.accessories then
		for _, accId in ipairs(V12.ACCESSORY_ORDER) do
			if state.accessories[accId] then
				addItem(shopItemDef("acc_" .. accId, state))
			end
		end
	end
	-- 屋根と旗の色
	for index in ipairs(V12.ROOF_COLORS) do
		addItem(shopItemDef("roof_" .. index, state))
	end
	-- 記念碑はコンプリートしたカテゴリだけ並ぶ
	if state then
		local kinds = {}
		for kind in pairs(CATEGORY_COMPLETE) do
			table.insert(kinds, kind)
		end
		table.sort(kinds)
		for _, kind in ipairs(kinds) do
			if categoryComplete(state, kind)
				or (state.monuments and state.monuments[kind]) then
				addItem(shopItemDef("monument_" .. kind, state))
			end
		end
	end
	return { money = money and money.Value or 0, items = items,
		itemCounts = itemCounts(state), atShop = atShop }
end

REM.getShopState.OnServerInvoke = function(player)
	return getShopState(player)
end

REM12.getItems.OnServerInvoke = function(player)
	return itemCounts(playerState[player])
end

-- 持ち物: 入れる/出す/捨てる/渡す（最大5個。卵の枠とは別）
REM12.bagAction.OnServerInvoke = function(player, action, kind, targetUserId)
	local state = playerState[player]
	if not state or not V12.ITEM_PRICES[kind] then
		return { success = false, itemCounts = itemCounts(state) }
	end
	state.items = state.items or {}
	state.bagItems = state.bagItems or {}
	local bag = state.bagItems[kind] or 0
	if action == "in" then
		if bag >= (state.items[kind] or 0)
			or V12.bagTotal(state) >= 5 then
			return { success = false, itemCounts = itemCounts(state) }
		end
		state.bagItems[kind] = bag + 1
	elseif action == "out" then
		if bag <= 0 then
			return { success = false, itemCounts = itemCounts(state) }
		end
		state.bagItems[kind] = bag - 1
	elseif action == "drop" then
		if (state.items[kind] or 0) <= 0 then
			return { success = false, itemCounts = itemCounts(state) }
		end
		state.items[kind] = state.items[kind] - 1
		if bag > state.items[kind] then
			state.bagItems[kind] = state.items[kind]
		end
	elseif action == "give" then
		local target
		for _, other in ipairs(Players:GetPlayers()) do
			if other.UserId == targetUserId and other ~= player then
				target = other
				break
			end
		end
		local targetState = target and playerState[target]
		if not targetState or (state.items[kind] or 0) <= 0 then
			return { success = false, itemCounts = itemCounts(state) }
		end
		targetState.items = targetState.items or {}
		if (targetState.items[kind] or 0) >= V12.ITEM_MAX then
			return { success = false, itemCounts = itemCounts(state) }
		end
		state.items[kind] = state.items[kind] - 1
		if bag > state.items[kind] then
			state.bagItems[kind] = state.items[kind]
		end
		targetState.items[kind] = (targetState.items[kind] or 0) + 1
		V12.autoBag(targetState, kind, 1)
		task.spawn(savePlayer, target)
	else
		return { success = false, itemCounts = itemCounts(state) }
	end
	task.spawn(savePlayer, player)
	return { success = true, itemCounts = itemCounts(state) }
end

REM.buyItem.OnServerInvoke = function(player, kind)
	local state = playerState[player]
	local money = getMoney(player)
	local baseIndex = playerBase[player]
	local def = type(kind) == "string" and shopItemDef(kind, state) or nil
	if not state or not money or not baseIndex or not def then
		return { success = false, message = "いまは買えないみたい",
			state = getShopState(player) }
	end
	V12.syncHint(player) -- 門を越えていたらヒントはゼロから買い直し
	local price = shopPrice(kind, state)
	local defName = def.icon .. " " .. def.name
	if not price then
		local message = defName .. " は最大までアップ済み！"
		if (kind == "hlrange" or kind == "hlangle"
			or kind == "hlreset") and not state.headlight then
			message = "🔦 ヘッドライト"
		elseif kind == "headlight" and state.headlight then
			message = "🔦 ヘッドライトはもう持ってるよ。夜になると自動でつくよ"
		elseif kind == "third" and not state.secondFloor then
			message = "🏯 三階建ては二階建てになってから。二階建てはお店で買えるし、四字熟語・ことわざ完成でも無料でなるよ"
		elseif string.match(kind, "^wrench_") then
			message = defName .. " はいま買えないみたい"
		elseif V12.ITEM_PRICES[kind] then
			message = defName .. " はもういっぱい持ってるよ"
		end
		return { success = false, message = message,
			state = getShopState(player) }
	end
	-- 実物のお店にいれば2割引（位置はサーバー側で確認）
	local discounted = false
	if price > 0 and V12.nearShop(player) then
		price = math.floor(price * V12.SHOP_DISCOUNT)
		discounted = true
	end
	if money.Value < price then
		return { success = false,
			message = "💰 お金が足りない… " .. defName .. " は "
				.. formatMoney(price) .. "円（あと "
				.. formatMoney(price - money.Value) .. "円）"
				.. (discounted and "（🏪お店価格）" or ""),
			state = getShopState(player) }
	end
	money.Value = money.Value - price
	local base = bases[baseIndex]
	local message
	if kind == "shoe" then
		state.shoe = state.shoe + 1
		applySpeed(player)
		message = "👟 くつLv" .. state.shoe .. "！足が速くなった"
	elseif kind == "leg" then
		state.legLevel = (state.legLevel or 0) + 1
		applySpeed(player)
		message = "🦵 あしLv" .. state.legLevel .. "！足が速くなった"
	elseif kind == "carry" then
		state.carryLevel = (state.carryLevel or 0) + 1
		message = "🎒 かばんLv" .. state.carryLevel
			.. "！卵を" .. V12.carryCap(state) .. "個まで運べる"
	elseif kind == "expand" then
		-- v16: 増築時は一軍・倉庫・買取実績をリセット（図鑑の発見記録は残す）
		local clearedCount = V12.CORE.clearForExpansion(player, base, state)
		renderTablets(base)
		state.expand = state.expand + 1
		applyExpansionVisual(base, state.expand)
		applyBaseDecor(base) -- 石板の壁も西へ下がる
		renderTablets(base)
		tryPlacePending(player)
		message = "🏠 基地が広くなった！置ける文字 "
			.. V12.slotCapacity(state) .. "個"
			.. (clearedCount > 0 and ("（基地・倉庫" .. clearedCount .. "個・買取実績をリセット。図鑑はそのまま！）") or "（買取実績をリセット。図鑑はそのまま！）")
	elseif kind == "omamori" then
		state.omamori = state.omamori + 1
		message = "🧧 おまもりLv" .. state.omamori
			.. "！ほしい文字が出やすくなった気がする"
	elseif kind == "hint" then
		state.hint = (state.hint or 0) + 1
		local hintMessages = {
			"💡 ヒントLv1！図鑑に素材の数が分かるようになった",
			"💡 ヒントLv2！図鑑で素材が1つ見えるようになった",
			"💡 ヒントLv3！図鑑に合言葉ヒントと読み方の最初が出るようになった",
			"💡 ヒントLv4！次の門の合言葉の読み方が図鑑に出る",
			"💡 ヒントLv5！次の門の合言葉そのものが図鑑に出る",
		}
		message = (hintMessages[state.hint] or "💡 ヒントを買った")
			.. "（門を開けるとゼロに戻って買い直しだよ）"
	elseif kind == "wall" then
		state.wallLevel = (state.wallLevel or 0) + 1
		applyBaseDecor(base)
		renderTablets(base)
		message = "🪨 石板の壁が広くなった！飾れる石板 "
			.. tabletCap(state) .. "枚"
	elseif kind == "second" then
		-- v16: 増築時は一軍・倉庫・買取実績・石板・保留卵をすべてリセット（図鑑の発見記録は残す）
		local clearedCount = V12.CORE.clearForExpansion(player, base, state)
		renderTablets(base)
		state.secondFloor = true
		applyBaseDecor(base)
		message = "🏠 基地が二階建てになった！南の階段から上がれて、二階にも文字を12個置けるよ"
			.. (clearedCount > 0 and ("（基地・倉庫" .. clearedCount .. "個・買取実績をリセット。図鑑はそのまま！）") or "（買取実績をリセット。図鑑はそのまま！）")
	elseif kind == "third" then
		local clearedCount = V12.CORE.clearForExpansion(player, base, state)
		renderTablets(base)
		state.thirdFloor = true
		applyBaseDecor(base)
		message = "🏯 基地が三階建てになった！二階の東から階段で上がれて、三階にも文字を12個置けるよ"
			.. (clearedCount > 0 and ("（基地・倉庫" .. clearedCount .. "個・買取実績をリセット。図鑑はそのまま！）") or "（買取実績をリセット。図鑑はそのまま！）")
	elseif kind == "dragon" then
		state.dragonLevel = (state.dragonLevel or 0) + 1
		applyBaseDecor(base)
		if state.dragonLevel >= 6 then
			message = "🐉✨ 無量大数の龍像（1垓円）を基地に置いた！まじかよ！"
		else
			message = "🐉 金の龍像（段階" .. state.dragonLevel
				.. "）を基地に置いた！"
		end
	elseif kind == "headlight" then
		state.headlight = true
		V12.applyHeadlight(player)
		message = "🔦 ヘッドライトを買った！夜になると自動でついて、進む方向だけを照らすよ"
	elseif kind == "hlrange" or kind == "hlangle" then
		if kind == "hlrange" then
			state.headlightRange = (state.headlightRange or 0) + 1
		else
			state.headlightAngle = (state.headlightAngle or 0) + 1
		end
		V12.applyHeadlight(player)
		message = "🔦 距離 " .. (state.headlightRange or 0)
			.. " / 範囲 " .. (state.headlightAngle or 0)
	elseif kind == "hlreset" then
		state.headlightRange = 0
		state.headlightAngle = 0
		V12.applyHeadlight(player)
		message = "🔦 距離 0 / 範囲 0"
	elseif string.match(kind, "^acc_") then
		local accId = string.match(kind, "^acc_(%w+)$")
		local def = V12.ACCESSORIES[accId]
		if state.equippedAccessory == accId then
			state.equippedAccessory = nil
			message = def.icon .. " " .. def.name .. " をはずした"
		else
			state.equippedAccessory = accId
			message = def.icon .. " " .. def.name
				.. " をつけた！速さ+" .. def.bonus
		end
		V12.applyAccessory(player)
		applySpeed(player)
	elseif kind == "gacha" or kind == "gacha10" then
		-- ガチャ: 何が出るかは店の一覧で先に見える。引いた結果は
		-- 全員にアナウンスして、みんな同じものが見える。
		-- 10連はレア以上が1つ確定（全部ふつうなら最後をレアに繰り上げ）
		local rolls = kind == "gacha10" and 10 or 1
		local results = {}
		local bestRarity = 1
		state.accessories = state.accessories or {}
		for roll = 1, rolls do
			local pick = math.random() * 100
			local rarityIndex = 1
			local acc = 0
			for index, tier in ipairs(V12.GACHA_PRIZES) do
				acc = acc + tier.rate
				if pick <= acc then
					rarityIndex = index
					break
				end
			end
			if kind == "gacha10" and roll == rolls
				and bestRarity == 1 and rarityIndex == 1 then
				rarityIndex = 2 -- レア以上確定
			end
			bestRarity = math.max(bestRarity, rarityIndex)
			local tier = V12.GACHA_PRIZES[rarityIndex]
			local prize = tier.items[math.random(1, #tier.items)]
			local prizeName, shortName = prize[3], prize[4] or prize[3]
			local accId = string.match(prize[1], "^acc:(%w+)$")
			if accId then
				if state.accessories[accId] then
					-- 重複したアクセサリーはまもりに変換（損をしない）
					state.items = state.items or {}
					state.items.shield = math.min(V12.ITEM_MAX,
						(state.items.shield or 0) + 1)
					prizeName = prizeName
						.. "（持ってたので🛡️まもりのお守りに変換）"
					shortName = "🛡️まもり(変換)"
				else
					state.accessories[accId] = true
					local current = state.equippedAccessory
						and V12.ACCESSORIES[state.equippedAccessory]
					if not current
						or V12.ACCESSORIES[accId].bonus > current.bonus then
						state.equippedAccessory = accId
					end
				end
			else
				state.items = state.items or {}
				state.items[prize[1]] = math.min(V12.ITEM_MAX,
					(state.items[prize[1]] or 0) + prize[2])
				V12.autoBag(state, prize[1], prize[2])
			end
			table.insert(results, { icon = tier.icon,
				rarity = tier.rarity, name = prizeName, short = shortName })
		end
		V12.applyAccessory(player)
		applySpeed(player)
		if rolls == 1 then
			local r = results[1]
			message = "🎰 " .. player.DisplayName .. " がガチャで "
				.. r.icon .. r.rarity .. "「" .. r.name .. "」を引いた！"
		else
			local line1, line2 = {}, {}
			for i, r in ipairs(results) do
				table.insert(i <= 5 and line1 or line2,
					r.icon .. r.short)
			end
			message = "🎰 " .. player.DisplayName .. " のガチャ10連！\n"
				.. table.concat(line1, "　") .. "\n"
				.. table.concat(line2, "　")
		end
		if bestRarity >= 5 then
			message = "👼✨👼 " .. message .. " 👼✨👼"
		elseif bestRarity >= 4 then
			message = "🌟✨ " .. message .. " ✨🌟"
		end
		announceAll(message)
		V12.playSoundAll(bestRarity >= 4 and "gachaRare" or "gacha")
	elseif string.match(kind, "^wrench_") then
		local wrenchZone = tonumber(string.match(kind, "^wrench_(%d+)$"))
		state.wrenches = state.wrenches or {}
		local uses = V12.wrenchUses(state, wrenchZone) + V12.WRENCH_USES
		state.wrenches[wrenchZone] = uses
		message = "🔧 " .. V12.wrenchName(wrenchZone)
			.. "を買った！" .. ZONES[wrenchZone].name
			.. "エリアの文字で合成した言葉を分解できる（残り"
			.. uses .. "回）"
	elseif V12.ITEM_PRICES[kind] then
		state.items = state.items or {}
		state.items[kind] = (state.items[kind] or 0) + 1
		V12.autoBag(state, kind, 1)
		message = defName .. " を買った！（もってる "
			.. state.items[kind] .. "個）"
	elseif string.match(kind, "^roof_") then
		local index = tonumber(string.match(kind, "^roof_(%d+)$"))
		state.roofOwned = state.roofOwned or {}
		state.roofOwned[index] = true
		state.roofColor = index
		applyBaseDecor(base)
		message = "🏠 屋根と旗を「" .. V12.ROOF_COLORS[index].name
			.. "」にした！"
	elseif string.match(kind, "^monument_") then
		local monumentKind = tonumber(string.match(kind, "^monument_(%d+)$"))
		state.monuments = state.monuments or {}
		state.monuments[monumentKind] = true
		applyBaseDecor(base)
		message = "🏆 " .. CATEGORY_COMPLETE[monumentKind].name
			.. "の記念碑を建てた！"
	else
		state.machine = state.machine + 1
		updateMachineLabels(base)
		message = "🏃 マシンLv" .. state.machine .. "！効率 "
			.. MACHINE_MULT[state.machine] .. "倍"
	end
	if discounted then
		message = message .. "（🏪お店価格2割引！）"
	end
	task.spawn(savePlayer, player)
	if kind ~= "gacha" and kind ~= "gacha10" then
		V12.playSound(player, "buy")
	end
	return { success = true, message = message, state = getShopState(player) }
end

do
-- ===== 消耗品を使う（画面上のアイコンボタン）=====
local function radarMarkers(player)
	local state = playerState[player]
	if not state or not state.radarUntil
		or os.clock() >= state.radarUntil then
		return nil
	end
	local _, gateNeeded = neededChars(player)
	-- 2026-12-28 達也「レーダーが強すぎる。自分が今いるエリアより
	-- 先の卵は反応しなくていい。反応するのは合言葉の文字だけでいい」
	-- → 反応は次の門の合言葉の素材だけ。今いるエリアと手前の
	-- エリアの卵だけ（金の卵は中身が最果てなので反応させない）。
	-- 同じエリアの卵10個は候補プールを共有しているので、プール
	-- ごとに一番近い卵1個だけに絞り、合計5本までにする。
	local character = player.Character
	local root = character
		and character:FindFirstChild("HumanoidRootPart")
	local origin = root and root.Position or Vector3.zero
	local playerZone = zoneIndexAtX(origin.X, origin.Z)
	local bestByPool = {}
	for _, nest in ipairs(nests) do
		if nest.eggPart and nest.def and nest.def.kanji
			and not nest.def.golden
			and zoneIndexAtX(nest.def.position.X, nest.def.position.Z) <= playerZone then
			local hit = false
			for _, candidate in ipairs(nest.def.kanji) do
				if gateNeeded[candidate[1]] then
					hit = true
					break
				end
			end
			if hit then
				local pos = nest.def.position
				local dist = (pos - origin).Magnitude
				local current = bestByPool[nest.def.kanji]
				if not current or dist < current.dist then
					bestByPool[nest.def.kanji] = {
						x = pos.X, y = pos.Y, z = pos.Z,
						gate = true, dist = dist,
					}
				end
			end
		end
	end
	local markers = {}
	for _, marker in pairs(bestByPool) do
		table.insert(markers, marker)
	end
	-- 近い順。光の柱は5本まで
	table.sort(markers, function(a, b)
		return a.dist < b.dist
	end)
	while #markers > 5 do
		table.remove(markers)
	end
	for _, marker in ipairs(markers) do
		marker.dist = nil
	end
	return markers
end

REM12.radarMarkers.OnServerInvoke = function(player)
	return radarMarkers(player)
end

local function launchFirework(player)
	local character = player.Character
	local root = character
		and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return false
	end
	local startPos = root.Position + Vector3.new(0, 3, 0)
	local hue = math.random()
	task.spawn(function()
		local rocket = makePart("FireworkRocket",
			Vector3.new(0.7, 1.6, 0.7), startPos,
			Color3.fromHSV(hue, 0.7, 1), world)
		rocket.Material = Enum.Material.Neon
		rocket.CanCollide = false
		local burstPos = startPos + Vector3.new(
			math.random(-6, 6), 42, math.random(-6, 6))
		for i = 1, 16 do
			rocket.Position = startPos
				+ (burstPos - startPos) * (i / 16)
			task.wait(0.05)
		end
		rocket:Destroy()
		local sparks = {}
		for i = 1, 42 do
			local spark = makePart("FireworkSpark",
				Vector3.new(0.55, 0.55, 0.55), burstPos,
				Color3.fromHSV((hue + math.random() * 0.15) % 1, 0.75, 1),
				world)
			spark.Shape = Enum.PartType.Ball
			spark.Material = Enum.Material.Neon
			spark.CanCollide = false
			local theta = math.random() * math.pi * 2
			local phi = math.acos(math.random() * 2 - 1)
			local speed = 16 + math.random() * 14
			table.insert(sparks, { part = spark, vel = Vector3.new(
				math.sin(phi) * math.cos(theta) * speed,
				math.cos(phi) * speed,
				math.sin(phi) * math.sin(theta) * speed) })
		end
		local light = Instance.new("PointLight")
		light.Color = Color3.fromHSV(hue, 0.6, 1)
		light.Range = 70
		light.Brightness = 3
		local lightPart = makePart("FireworkLight",
			Vector3.new(0.2, 0.2, 0.2), burstPos,
			Color3.fromRGB(255, 255, 255), world)
		lightPart.Transparency = 1
		lightPart.CanCollide = false
		light.Parent = lightPart
		for step = 1, 24 do
			for _, spark in ipairs(sparks) do
				spark.vel = spark.vel + Vector3.new(0, -22 * 0.05, 0)
				spark.part.Position = spark.part.Position
					+ spark.vel * 0.05
				spark.part.Transparency = step / 24
			end
			light.Brightness = 3 * (1 - step / 24)
			task.wait(0.05)
		end
		for _, spark in ipairs(sparks) do
			spark.part:Destroy()
		end
		lightPart:Destroy()
	end)
	return true
end

REM12.useItem.OnServerInvoke = function(player, kind)
	local state = playerState[player]
	if not state or not V12.ITEM_PRICES[kind] or kind == "gild" then
		return { success = false, message = "いまは使えないみたい",
			itemCounts = itemCounts(state) }
	end
	state.items = state.items or {}
	if kind == "can" or kind == "gum" or kind == "squeeze" then
		return { success = false, message = "",
			itemCounts = itemCounts(state) }
	end
	if (state.items[kind] or 0) <= 0
		or ((state.bagItems or {})[kind] or 0) <= 0 then
		return { success = false,
			message = "🎒 " .. V12.bagTotal(state) .. "/5",
			itemCounts = itemCounts(state) }
	end
	local now = os.clock()
	local message, markers
	if kind == "bell" then
		if isGolden then
			return { success = false,
				message = "🔔 いま黄金の空だよ",
				itemCounts = itemCounts(state) }
		end
		if now - GOLDEN_SKY.lastBellAt < V12.BELL_COOLDOWN then
			local remain = math.ceil((V12.BELL_COOLDOWN - (now - GOLDEN_SKY.lastBellAt)) / 60)
			return { success = false,
				message = "🔔 鈴は休憩中（あと約" .. remain .. "分）",
				itemCounts = itemCounts(state) }
		end
		GOLDEN_SKY.lastBellAt = now
		startGoldenSky(V12.BELL_EGG_RATE)
		announceAll("🔔 " .. player.DisplayName .. " が鈴を鳴らした！")
		message = "🔔 黄金の空を呼んだ！"
	elseif kind == "flute" then
		if state.fluteCooldownUntil and now < state.fluteCooldownUntil then
			return { success = false, message = "🎵 少し待ってね",
				itemCounts = itemCounts(state) }
		end
		local character = player.Character
		local root = character
			and character:FindFirstChild("HumanoidRootPart")
		if not root then
			return { success = false, message = "いまは使えないみたい",
				itemCounts = itemCounts(state) }
		end
		local slept = 0
		for _, guard in ipairs(guards) do
			local body = guard.model.PrimaryPart
			if body and (body.Position - root.Position).Magnitude
				<= V12.FLUTE_RADIUS then
				guard.sleepUntil = now + V12.FLUTE_SLEEP
				slept = slept + 1
			end
		end
		if slept == 0 then
			return { success = false,
				message = "🎵 近くに守り手がいないよ",
				itemCounts = itemCounts(state) }
		end
		state.fluteCooldownUntil = now + 10
		message = "🎵 守り手が眠った！いまのうち！"
	elseif kind == "radar" then
		state.radarUntil = now + V12.RADAR_LENGTH
		markers = radarMarkers(player)
		message = "📡 レーダー開始！合言葉の素材の巣が光るよ（"
			.. V12.RADAR_LENGTH .. "秒）"
	elseif kind == "firework" then
		if state.fireworkCooldownUntil
			and now < state.fireworkCooldownUntil then
			return { success = false, message = "🎆 少し待ってね",
				itemCounts = itemCounts(state) }
		end
		if not launchFirework(player) then
			return { success = false, message = "いまは使えないみたい",
				itemCounts = itemCounts(state) }
		end
		state.fireworkCooldownUntil = now + 3
		-- 🎆 幸運アップ: 120秒、レアが出やすくなる（本人＋周囲のプレイヤーにも付与）
		V12.grantLuck(player, V12.LUCK_LENGTH)
		local launcherRoot = player.Character
			and player.Character:FindFirstChild("HumanoidRootPart")
		local sharedCount = 0
		if launcherRoot then
			for _, other in ipairs(Players:GetPlayers()) do
				if other ~= player and playerState[other] then
					local otherRoot = other.Character
						and other.Character:FindFirstChild("HumanoidRootPart")
					if otherRoot
						and (otherRoot.Position - launcherRoot.Position).Magnitude
							<= V12.LUCK_RADIUS then
						V12.grantLuck(other, V12.LUCK_LENGTH)
						announce(other,
							"🎆 " .. player.DisplayName .. "の花火で幸運アップ！"
								.. V12.LUCK_LENGTH .. "秒、走ると星が出るよ")
						sharedCount = sharedCount + 1
					end
				end
			end
		end
		if sharedCount > 0 then
			message = "🎆 花火を打ち上げた！まわり" .. sharedCount
				.. "人にも幸運アップ（" .. V12.LUCK_LENGTH .. "秒・走ると星が出るよ）"
		else
			message = "🎆 花火を打ち上げた！幸運アップ！"
				.. V12.LUCK_LENGTH .. "秒、走ると星が出るよ"
		end
	elseif kind == "speed" then
		state.speedBoostUntil = now + 60
		applySpeed(player)
		task.delay(60, function()
			if player.Parent then
				applySpeed(player)
			end
		end)
		message = "👟 スピードのくつ下！60秒だけ足が速い！"
	elseif kind == "jump" then
		state.jumpBoostUntil = now + 60
		applySpeed(player)
		task.delay(60, function()
			if player.Parent then
				applySpeed(player)
			end
		end)
		message = "🦘 ジャンプのくつ下！60秒だけ高く跳べる！"
	elseif kind == "shield" then
		if state.shield then
			return { success = false,
				message = "🛡️ まもりはもう効いてるよ",
				itemCounts = itemCounts(state) }
		end
		state.shield = true
		message = "🛡️ まもりのお守り！捕まっても1回だけ卵を落とさない"
	elseif kind == "glowup" then
		V12.glowBoostUntil[player] = now + 180
		message = "🌟 光りの粉！180秒、卵の光りが2倍溜まる"
	elseif kind == "income" then
		state.incomeBoostUntil = now + 300
		message = "💰 収入アップ！300秒、収入が2倍"
	elseif kind == "call" then
		return { success = false,
			message = "📣 ボタンは画面の📣から使ってね",
			itemCounts = itemCounts(state) }
	elseif kind == "wing" then
		-- 🪽 そらとぶ羽: 1回だけ25秒飛べる。卵を持ったまま飛べるが、
		-- 飛ぶ速さは走るより少し遅く、離陸と着陸のときは捕まる。
		if state.flyUntil and now < state.flyUntil then
			return { success = false, message = "🪽 いま飛んでるよ",
				itemCounts = itemCounts(state) }
		end
		local character = player.Character
		local root = character
			and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character
			and character:FindFirstChildOfClass("Humanoid")
		if not root or not humanoid then
			return { success = false, message = "いまは使えないみたい",
				itemCounts = itemCounts(state) }
		end
		state.flyUntil = now + 25
		V12.setFlightWings(player, true)
		announceAll("🪽 " .. player.DisplayName
			.. " がそらとぶ羽で空を飛んだ！")
		message = "🪽 そらとぶ羽！25秒だけ空を飛べる！"
		task.spawn(function()
			local startY = root.Position.Y
			while state.flyUntil and os.clock() < state.flyUntil
				and player.Parent and root.Parent
				and humanoid.Health > 0 do
				local remain = state.flyUntil - os.clock()
				local targetY = startY + (remain < 2.5 and 2 or 18)
				local move = humanoid.MoveDirection
				local vy = math.clamp((targetY - root.Position.Y) * 2,
					-12, 16)
				root.AssemblyLinearVelocity = Vector3.new(
					move.X * 38, vy, move.Z * 38)
				task.wait()
			end
			state.flyUntil = nil
			V12.setFlightWings(player, false)
			if player.Parent then
				announce(player, "🪽 羽の効果が終わったよ")
			end
		end)
	end
	state.items[kind] = state.items[kind] - 1
	state.bagItems[kind] = math.max(0, (state.bagItems[kind] or 1) - 1)
	task.spawn(savePlayer, player)
	return { success = true, message = message,
		itemCounts = itemCounts(state), markers = markers,
		radarLength = kind == "radar" and V12.RADAR_LENGTH or nil }
end


-- ===== 📣 欲しい文字を呼ぶボタン（ガチャ伝説・1%）=====
-- 巣に出てくる文字の中から選んで、自分の基地に生まれる。1回使い切り。
function V12.callCatalog()
	if V12.callCatalogCache then
		return V12.callCatalogCache
	end
	local byChar, groups = {}, {}
	for zoneIndex, zone in ipairs(ZONES) do
		local group = { area = zone.name, chars = {} }
		groups[zoneIndex] = group
		for _, nest in ipairs(zone.nests) do
			for _, entry in ipairs(nest.kanji) do
				local existing = byChar[entry[1]]
				if not existing then
					local item = { char = entry[1], reading = entry[2],
						area = zone.name, income = zone.income,
						zoneIndex = zoneIndex }
					byChar[entry[1]] = item
					table.insert(group.chars, item)
				elseif zone.income > existing.income then
					-- 同じ文字が奥のエリアにも出るなら、収入の高い方で呼ぶ
					existing.income = zone.income
					existing.area = zone.name
					existing.zoneIndex = zoneIndex
				end
			end
		end
	end
	V12.callCatalogCache = { byChar = byChar, groups = groups }
	return V12.callCatalogCache
end

REM12.getCallChars.OnServerInvoke = function(player)
	local state = playerState[player]
	local catalog = V12.callCatalog()
	local groups = {}
	for _, group in ipairs(catalog.groups) do
		table.insert(groups, { area = group.area, chars = {} })
	end
	-- 奥のエリアにも出る文字は、収入の高い方のエリアに1回だけ出す
	for _, group in ipairs(catalog.groups) do
		for _, item in ipairs(group.chars) do
			table.insert(groups[item.zoneIndex].chars,
				{ char = item.char, reading = item.reading })
		end
	end
	return { count = state and state.items and state.items.call or 0,
		groups = groups }
end

REM12.callChar.OnServerInvoke = function(player, char)
	local state = playerState[player]
	local baseIndex = playerBase[player]
	if not state or not baseIndex or type(char) ~= "string" then
		return { success = false, message = "いまは呼べないみたい",
			itemCounts = itemCounts(state) }
	end
	state.items = state.items or {}
	state.bagItems = state.bagItems or {}
	if (state.items.call or 0) <= 0
		or (state.bagItems.call or 0) <= 0 then
		return { success = false,
			message = "📣 呼ぶボタンを持ってないよ",
			itemCounts = itemCounts(state) }
	end
	local entry = V12.callCatalog().byChar[char]
	if not entry then
		return { success = false, message = "その文字は呼べないよ",
			itemCounts = itemCounts(state) }
	end
	local base = bases[baseIndex]
	local slot = nil
	for _, s in ipairs(base.slots) do
		if s.active and not s.pet then
			slot = s
			break
		end
	end
	if not slot and #(state.pendingEggs or {}) >= 3 then
		return { success = false,
			message = "🏠 基地も一時置き場もいっぱい！先に空けてね",
			itemCounts = itemCounts(state) }
	end
	state.items.call = state.items.call - 1
	state.bagItems.call = state.bagItems.call - 1
	if slot then
		placeChar(base, slot, entry.char, entry.reading, entry.income,
			rollCharColor(), true, rollSizeTier())
	else
		state.pendingEggs = state.pendingEggs or {}
		table.insert(state.pendingEggs, {
			source = { income = entry.income },
			kanji = { entry.char, entry.reading }, glow = 0 })
	end
	announceAll("📣 " .. player.DisplayName .. " が「" .. entry.char
		.. "」を呼んだ！")
	task.spawn(savePlayer, player)
	return { success = true,
		message = "📣 「" .. entry.char .. "」が基地に来た！",
		itemCounts = itemCounts(state) }
end

-- ===== 金文字化（チケット1枚で文字・石板を金色に、収入1.5倍）=====
REM12.gildChar.OnServerInvoke = function(player, kind, id)
	local state = playerState[player]
	local baseIndex = playerBase[player]
	if not state or not baseIndex then
		return { success = false, message = "いまはできないみたい" }
	end
	state.items = state.items or {}
	state.bagItems = state.bagItems or {}
	if (state.items.gild or 0) <= 0
		or (state.bagItems.gild or 0) <= 0 then
		return { success = false,
			message = "✨ 金文字チケットを持ってないよ。お店で買ってね",
			itemCounts = itemCounts(state) }
	end
	local base = bases[baseIndex]
	if kind == "slot" and type(id) == "number" then
		local slot = base.slots[id]
		local pet = slot and slot.pet
		if not pet or not pet.hatched or not pet.char then
			return { success = false, message = "その文字は金色にできないよ",
				itemCounts = itemCounts(state) }
		end
		if pet.gilded then
			return { success = false,
				message = "✨ 「" .. pet.char .. "」はもう金文字だよ",
				itemCounts = itemCounts(state) }
		end
		pet.gilded = true
		pet.baseIncome = math.floor((pet.baseIncome or pet.income)
			* V12.GILD_MULT)
		pet.income = math.floor(pet.baseIncome
			* SIZE_TIERS[pet.sizeTier or 1].mult)
		pet.color = Color3.fromRGB(255, 205, 70)
		pet.glow = true
		if pet.body then
			local parts = pet.body:IsA("BasePart") and { pet.body }
				or pet.body:GetDescendants()
			for _, part in ipairs(parts) do
				if part:IsA("BasePart") then
					part.Color = pet.color
					part.Material = Enum.Material.Metal
				end
			end
			local labelGui = pet.body:FindFirstChild("IncomeLabel", true)
			local label = labelGui
				and labelGui:FindFirstChildOfClass("TextLabel")
			if label then
				label.Text = "💰" .. formatMoney(pet.income) .. "/秒"
			end
		end
		state.items.gild = state.items.gild - 1
		state.bagItems.gild = state.bagItems.gild - 1
		task.spawn(savePlayer, player)
		return { success = true,
			message = "✨ 「" .. pet.char .. "」が金文字になった！💰"
				.. formatMoney(pet.income) .. "/秒",
			itemCounts = itemCounts(state) }
	elseif kind == "tablet" and type(id) == "number" then
		for _, tablet in ipairs(state.tablets or {}) do
			if tablet.id == id then
				if tablet.gilded then
					return { success = false,
						message = "✨ その石板はもう金色だよ",
						itemCounts = itemCounts(state) }
				end
				tablet.gilded = true
				tablet.income = math.floor((tablet.income or 0)
					* V12.GILD_MULT)
				state.items.gild = state.items.gild - 1
		state.bagItems.gild = state.bagItems.gild - 1
				renderTablets(base)
				task.spawn(savePlayer, player)
				return { success = true,
					message = "✨ 石板「" .. tablet.text
						.. "」が金色になった！💰"
						.. formatMoney(tablet.income) .. "/秒",
					itemCounts = itemCounts(state) }
			end
		end
		return { success = false, message = "その石板が見つからないよ",
			itemCounts = itemCounts(state) }
	end
	return { success = false, message = "いまはできないみたい",
		itemCounts = itemCounts(state) }
end

end

-- お店（安全地帯の北のはし）と店員のおじさん。
-- 建物は達也がStudioで置いた無料アセット「Shop」を取り込んだもの
-- （WorkspaceのImportedAssetsに入っている。convert_assets.py参照）。
-- ここでは店員とカウンター（買い物の入口）だけを作る。
local shopkeeperBubble, shopkeeperLabel
do
	-- 店員は店の中、カウンターの向こう（2026-12-28 達也「お店のおじさんが
	-- 外にでてきてるw」）。出入口は正面西寄り（x=-52〜-47.5、convert_assets.py）。
	-- カウンターは店内の西側、店員はその奥（北側）に立つ。
	local counter = makePart("ShopCounter", Vector3.new(7, 3.2, 2.2),
		Vector3.new(-49, 1.6, 95.2), Color3.fromRGB(160, 115, 70), world)
	local clerk = Instance.new("Model")
	clerk.Name = "Shopkeeper"
	clerk.Parent = world
	local clerkPos = Vector3.new(-49, 0, 97.8)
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
		REM.openShop:FireClient(player)
	end)
end

-- おじさんが時々ぽろっと言う（ヒントや小ネタは日常のぼやきに混ぜてランダム抽選）
local CLERK_LINES = {
	-- 既存セリフ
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
	"石碑の文字は、読む人によって違うらしいよ",
	"最果てには、漢字検定1級みたいな字が眠ってるって話だよ",
	-- ヒント・小ネタ（v16追加）
	"ワシが若い頃は逃げていてもちゃんと礼儀を守ったもんだ",
	"落とし穴には気をつけろよ？落とし穴の場所は毎日変わるんだ",
	"地面の丸い跡に乗ると足を滑らすぞ？まあ、そのおかげで逃げ切れたってやつもいたけどな",
	"辞書は見るだけじゃだめだ。ちゃんと使えよ",
	"エリアの境目にある門。あそこには神様がいるんだ。礼儀を通すヤツには、神様もご褒美をくれるってもんだ",
	"昔、きん色の屋根と旗に立派な龍の像を合わせてたお客さんがいたんだが…やけに羽振りが良さそうだったな",
	"あかい旗の下に龍の像を置いたヤツも、けっこう楽しそうだったぞ。まあ、気のせいかもな",
	-- ごまかし
	"ワシの話を信じるのか？変わったヤツがいたものだな",
	-- 日常のぼやき・世間話・それっぽいダミー
	"靴は自分にあったものがいちばんだ",
	"今日もいい天気だなあ。こういう日は昼寝がしたくなるよ",
	"朝ごはんは食べたか？腹が減っては足も動かんぞ",
	"昔はもっと木が多かった気がするんだが…気のせいかねえ",
	"風が強い日は、遠くの方まで聞こえる気がするんだ",
	"カウンターの裏に何か隠してないかって？ホコリくらいだ",
	"赤いくつのほうが速く走れる気がするヤツ、けっこう多いんだよな",
	"店の前に立つとき、右足から入ると運が上がる…かもしれないぞ",
	"たまには基地に帰って、文字たちの顔を見てやるといい",
	"夜になると腰が痛むんだ。まあ、年のせいだろうな",
	"急いでるときほど、変な石につまずくもんだよ",
	"この前、変な形の雲を見たんだ。文字に見えたような、見えなかったような…",
	"高いものを買えば偉いってもんでもないぞ。使いこなしてこそだ",
	"ワシが若い頃は、走ってる途中にあいさつを欠かさなかったもんさ",
}
task.spawn(function()
	local lastLineIndex = 0
	local lastSpokeAt = 0
	while true do
		task.wait(5)
		-- お店の近くにプレイヤーがいるときだけ話す（間隔は38秒以上あける）
		local nearPlayers = {}
		for _, player in ipairs(Players:GetPlayers()) do
			local character = player.Character
			local root = character
				and character:FindFirstChild("HumanoidRootPart")
			if root and (root.Position - Vector3.new(-49, 0, 95)).Magnitude < 40 then
				table.insert(nearPlayers, player)
			end
		end
		if #nearPlayers > 0 and os.clock() - lastSpokeAt >= 38 then
			lastSpokeAt = os.clock()
			local lineIndex = math.random(1, #CLERK_LINES)
			if #CLERK_LINES > 1 and lineIndex == lastLineIndex then
				lineIndex = lineIndex % #CLERK_LINES + 1
			end
			lastLineIndex = lineIndex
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
					local beforeLevel = trainingLevelOf(state.training)
					state.training = state.training
						+ deltaTime * multiplier
					state.popupAcc = state.popupAcc
						+ deltaTime * multiplier
					local afterLevel = trainingLevelOf(state.training)
					if afterLevel > beforeLevel then
						applySpeed(player)
						local newCap = speedCapOf(state.training)
						trainingPopup(player, "🔓 上限Lv" .. afterLevel .. " (最大" .. newCap .. ")")
					elseif state.popupAcc >= multiplier * 2 then
						trainingPopup(player,
							"+" .. math.floor(state.popupAcc) .. "点")
						state.popupAcc = 0
					end
					if not state.monitorRefreshAt or elapsed >= state.monitorRefreshAt then
						state.monitorRefreshAt = elapsed + 0.5
						for _, b in ipairs(bases) do
							if b.owner == player then
								updateMachineLabels(b)
								break
							end
						end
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

-- セーブスロット（2026-12-28 達也「セーブ状態を複数もつことは
-- できるのかな。今の状態をセーブして、最初からスタート、みたいな」）。
-- スロットは3つ。スロット1は今までのキー（player_ユーザーID）そのままで、
-- 今のセーブがそのままスロット1になる。2・3は末尾に _s2 / _s3。
-- どのスロットを使っているかは _meta キーに保存し、次に入ったときも
-- 同じスロットから始まる。
local SaveSlot = { count = 3 }
function SaveSlot.key(player, slot)
	if slot and slot > 1 then
		return "player_" .. player.UserId .. "_s" .. slot
	end
	return "player_" .. player.UserId
end
function SaveSlot.metaKey(player)
	return "player_" .. player.UserId .. "_meta"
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
				materials = pet.materials,
				synthesized = pet.synthesized or false,
				gold = pet.gold or false,
				gilded = pet.gilded or false,
				wordKind = pet.wordKind or 0,
			})
		end
	end
	local monumentKinds, roofOwnedList, accessoryList = {}, {}, {}
	local wrenchList = {}
	for zoneIndex in pairs(state.wrenches or {}) do
		local uses = V12.wrenchUses(state, zoneIndex)
		if uses > 0 then
			table.insert(wrenchList,
				{ zone = zoneIndex, uses = uses })
		end
	end
	for accId in pairs(state.accessories or {}) do
		table.insert(accessoryList, accId)
	end
	for kind in pairs(state.monuments or {}) do
		table.insert(monumentKinds, kind)
	end
	for index in pairs(state.roofOwned or {}) do
		table.insert(roofOwnedList, index)
	end
	return {
		version = 3,
		saveSlot = state.saveSlot or 1,
		money = money and money.Value or 0,
		training = state.training,
		shoe = state.shoe, machine = state.machine,
		legLevel = state.legLevel or 0,
		carryLevel = state.carryLevel or 0,
		expand = state.expand, omamori = state.omamori,
		hint = state.hint or 0,
		hintGate = state.hintGate or 0,
		gatePasswords = state.gatePasswords or {},
		discovered = discoveredIds,
		chars = chars,
		tablets = state.tablets or {},
		secondFloor = state.secondFloor or false,
		nextTabletId = state.nextTabletId or 0,
		-- v12
		wallLevel = state.wallLevel or 0,
		thirdFloor = state.thirdFloor or false,
		dragonLevel = state.dragonLevel or 0,
		monuments = monumentKinds,
		roofColor = state.roofColor or 0,
		roofOwned = roofOwnedList,
		items = state.items or {},
		shield = state.shield or false,
		headlight = state.headlight or false,
		headlightRange = state.headlightRange or 0,
		headlightAngle = state.headlightAngle or 0,
		bagItems = state.bagItems or {},
		accessories = accessoryList,
		equippedAccessory = state.equippedAccessory,
		wrenchUses = wrenchList,
		-- v16: 倉庫・買取・辞書・ひらがな偏り補正（既存DataStoreキーは維持）
		-- 倉庫はColor3等を含まない形に整えてから保存する
		warehouse = (function()
			local list = {}
			for _, item in ipairs(state.warehouse or {}) do
				local normalized = V12.normalizeWarehouseItem(item)
				if normalized then
					table.insert(list, normalized)
				end
			end
			return list
		end)(),
		purchasedKanji = state.purchasedKanji or {},
		buyoutTraits = state.buyoutTraits or {},
		targetKanji = state.targetKanji,
		targetMissCount = state.targetMissCount or 0,
		createdKanji = state.createdKanji or {},
		visitedZones = state.visitedZones or { [1] = true },
		unvisitedSeenZones = state.unvisitedSeenZones or {},
		hiraganaSeen = state.hiraganaSeen or {},
		hiraganaTotal = state.hiraganaTotal or 0,
		prevBuyoutCount = state.prevBuyoutCount or 0,
		expansionCount = state.expansionCount or 0,
		-- v16: オフラインボーナス用タイムスタンプ＆終了時秒間収入
		lastLogoutAt = os.time(),
		lastIncomePerSec = math.max(0, math.floor(tonumber(player:GetAttribute("IncomePerSec")) or 0)),
	}
end

function savePlayer(player)
	local state = playerState[player]
	if not saveStore or not state or not state.dataLoaded
		or state.resetting then
		-- 読み込み失敗時・リセット中は既存データを上書きしない
		return false
	end
	local generation = state.saveGeneration or 0
	local data = serializePlayer(player)
	if not data then
		return false
	end
	local written = false
	local ok, err = pcall(function()
		-- リセット・スロット切替が始まっていたら古いデータを書かない
		if (state.saveGeneration or 0) ~= generation
			or state.resetting then
			return
		end
		saveStore:SetAsync(SaveSlot.key(player, state.saveSlot), data)
		written = true
	end)
	if not ok then
		warn("[文字を盗め] セーブに失敗: " .. player.Name
			.. " " .. tostring(err))
		return false
	end
	return written
end

-- セーブデータを今の状態へ適用する（入室時とスロット切替で共通）。
-- 呼ぶ前に状態は初期化済み（新規入室 or clearPlayerState）であること。
local function applySaveData(player, data)
	local state = playerState[player]
	if not state or type(data) ~= "table" then
		return
	end
	-- 値を安全な範囲に収めて復元する
	local function clampInt(value, minValue, maxValue, fallback)
		if type(value) ~= "number" then
			return fallback
		end
		return math.clamp(math.floor(value), minValue, maxValue)
	end
	if type(data.version) == "number" and data.version >= 3 then
		state.training = math.clamp(
			type(data.training) == "number" and data.training or 0,
			0, TRAINING_CUMULATIVE[MAX_TRAINING_LEVEL + 1])
	else
		-- 旧体系（10点で+1、上限Lv30）からの換算:
		-- 旧レベルをそのまま新レベルとして引き継ぐ（上限16）。
		-- 速度が一気に初期化されないための措置。
		local oldLevel = math.clamp(math.floor(
			(type(data.training) == "number" and data.training or 0) / 10),
			0, MAX_TRAINING_LEVEL)
		state.training = TRAINING_CUMULATIVE[oldLevel + 1]
	end
	state.shoe = clampInt(data.shoe, 0, #SHOE_PRICES, 0)
	-- 旧セーブには無いのでLv0（あし・かばんはスロットごとに保存）
	state.legLevel = clampInt(data.legLevel, 0, #V12.LEG_PRICES, 0)
	state.carryLevel = clampInt(data.carryLevel, 0, #V12.CARRY_PRICES, 0)
	state.machine = clampInt(data.machine, 1, #MACHINE_MULT, 1)
	state.expand = clampInt(data.expand, 0, #EXPAND_SLOTS - 1, 0)
	state.omamori = clampInt(data.omamori, 0, #OMAMORI_PRICES, 0)
	state.hint = clampInt(data.hint, 0, #HINT_PRICES, 0)
	-- v12（旧セーブには無いので初期値になる）
	state.wallLevel = clampInt(data.wallLevel, 0, #V12.WALL_PRICES, 0)
	state.secondFloor = data.secondFloor == true
	state.thirdFloor = data.thirdFloor == true and state.secondFloor
	state.dragonLevel = clampInt(data.dragonLevel, 0, #V12.DRAGON_PRICES, 0)
	state.roofColor = clampInt(data.roofColor, 0, #V12.ROOF_COLORS, 0)
	state.monuments = {}
	if type(data.monuments) == "table" then
		for _, kind in ipairs(data.monuments) do
			if CATEGORY_COMPLETE[kind] then
				state.monuments[kind] = true
			end
		end
	end
	state.roofOwned = {}
	if type(data.roofOwned) == "table" then
		for _, index in ipairs(data.roofOwned) do
			if V12.ROOF_COLORS[index] then
				state.roofOwned[index] = true
			end
		end
	end
	state.items = {}
	if type(data.items) == "table" then
		for kind in pairs(V12.ITEM_PRICES) do
			state.items[kind] = clampInt(data.items[kind], 0, V12.ITEM_MAX, 0)
		end
	end
	state.shield = data.shield == true
	state.headlight = data.headlight == true -- 旧セーブには無い
	state.headlightRange = clampInt(data.headlightRange, 0, 10, 0)
	state.headlightAngle = clampInt(data.headlightAngle, 0,
		10 - state.headlightRange, 0)
	state.bagItems = {}
	if type(data.bagItems) == "table" then
		local total = 0
		for kind in pairs(V12.ITEM_PRICES) do
			local n = clampInt(data.bagItems[kind], 0,
				math.min(5 - total, state.items[kind] or 0), 0)
			if n > 0 then state.bagItems[kind] = n end
			total = total + n
		end
	end
	state.accessories = {}
	if type(data.accessories) == "table" then
		for _, accId in ipairs(data.accessories) do
			if V12.ACCESSORIES[accId] then
				state.accessories[accId] = true
			end
		end
	end
	state.equippedAccessory = state.accessories[data.equippedAccessory]
		and data.equippedAccessory or nil
	state.wrenches = {}
	if type(data.wrenchUses) == "table" then
		for _, entry in ipairs(data.wrenchUses) do
			if type(entry) == "table"
				and V12.WRENCH_PRICES[entry.zone] then
				state.wrenches[entry.zone] = math.clamp(
					math.floor(tonumber(entry.uses) or 0), 0, 999)
			end
		end
	elseif type(data.wrenches) == "table" then
		-- 古いセーブ: 持っているエリア番号のリスト（無限だった）。
		-- 移行として2回分に変換する。
		for key, value in pairs(data.wrenches) do
			local zoneIndex = type(value) == "number" and value
				or tonumber(key)
			if zoneIndex and V12.WRENCH_PRICES[zoneIndex] then
				state.wrenches[zoneIndex] = type(value) == "number"
					and value ~= zoneIndex
					and math.clamp(math.floor(value), 0, 999)
					or V12.WRENCH_USES
			end
		end
	end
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
	-- ヒントは門ごと。旧セーブ（hintGateなし）は今の門の分として
	-- 引き継ぎ、門がずれていたらゼロに戻す。
	local hintGateNow = nextGate(player)
	local hintGateIndex = hintGateNow and hintGateNow.index or 0
	if type(data.hintGate) == "number" then
		state.hintGate = clampInt(data.hintGate, 0, #GATES, hintGateIndex)
	else
		state.hintGate = hintGateIndex
	end
	if state.hintGate ~= hintGateIndex then
		state.hint = 0
		state.hintGate = hintGateIndex
	end
	-- v16: 倉庫・買取・辞書・ひらがな偏り補正（旧セーブにも安全に対応）
	state.warehouse = {}
	if type(data.warehouse) == "table" then
		for _, item in ipairs(data.warehouse) do
			local normalized = V12.normalizeWarehouseItem(item)
			if normalized then
				table.insert(state.warehouse, normalized)
			end
		end
	end
	state.purchasedKanji = type(data.purchasedKanji) == "table" and data.purchasedKanji or {}
		state.buyoutTraits = type(data.buyoutTraits) == "table" and data.buyoutTraits or {}
	state.targetKanji = type(data.targetKanji) == "string" and data.targetKanji or nil
	state.targetMissCount = type(data.targetMissCount) == "number" and data.targetMissCount or 0
	state.createdKanji = type(data.createdKanji) == "table" and data.createdKanji or {}
	-- エリア番号キーはセーブ往復で文字列になるので数値に戻す
	local function zoneKeyTable(saved)
		local result = {}
		if type(saved) == "table" then
			for key, value in pairs(saved) do
				local zoneIndex = tonumber(key)
				if zoneIndex and value == true then
					result[zoneIndex] = true
				end
			end
		end
		return result
	end
	state.visitedZones = zoneKeyTable(data.visitedZones)
	state.visitedZones[1] = true
	state.unvisitedSeenZones = zoneKeyTable(data.unvisitedSeenZones)
	state.hiraganaSeen = type(data.hiraganaSeen) == "table" and data.hiraganaSeen or {}
	state.hiraganaTotal = type(data.hiraganaTotal) == "number" and data.hiraganaTotal or 0
	state.prevBuyoutCount = type(data.prevBuyoutCount) == "number" and data.prevBuyoutCount or 0
	state.expansionCount = type(data.expansionCount) == "number" and data.expansionCount or 0
	-- v16: オフラインボーナス算出（3分未満は出さない／最大8時間／効率15%）
	state.pendingOfflineBonus = 0
	state.pendingOfflineSecs = 0
	if type(data.lastLogoutAt) == "number" and type(data.lastIncomePerSec) == "number"
		and data.lastLogoutAt > 0 and data.lastIncomePerSec > 0 then
		local elapsed = math.max(0, os.time() - data.lastLogoutAt)
		if elapsed >= 180 then
			local capped = math.min(elapsed, 28800)
			local bonus = math.floor(data.lastIncomePerSec * capped * 0.15)
			if bonus > 0 then
				state.pendingOfflineBonus = bonus
				state.pendingOfflineSecs = capped
				player:SetAttribute("PendingOfflineBonus", bonus)
				player:SetAttribute("PendingOfflineSecs", capped)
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
	-- 読み込み中の発見（1文字カテゴリの遡及など）は通知をまとめ、
	-- ボーナスだけ先に渡す
	state.loading = true
	state.loadDiscoveries = 0
	-- 石板の復元を先に行う（v11移行で空き枠を数えるため）
	state.tablets = {}
	if type(data.tablets) == "table" then
		for _, tablet in ipairs(data.tablets) do
			if type(tablet) == "table"
				and type(tablet.text) == "string"
				and type(tablet.materials) == "table"
				and #state.tablets < tabletCap(state) then
				table.insert(state.tablets, {
					id = tonumber(tablet.id) or (#state.tablets + 1),
					text = tablet.text, gold = tablet.gold == true,
					gilded = tablet.gilded == true,
					kind = tonumber(tablet.kind) or 0,
					income = math.max(0,
						math.floor(tonumber(tablet.income) or 0)),
					materials = tablet.materials,
					synthesized = tablet.synthesized == true,
				})
			end
		end
	end
	state.nextTabletId = math.max(0,
		math.floor(tonumber(data.nextTabletId) or 0))
	for _, tablet in ipairs(state.tablets) do
		state.nextTabletId = math.max(state.nextTabletId, tablet.id or 0)
	end
	if baseIndex then
		local base = bases[baseIndex]
		applyExpansionVisual(base, state.expand)
		updateMachineLabels(base)
		if type(data.chars) == "table" then
			for _, saved in ipairs(data.chars) do
				if type(saved) == "table"
					and type(saved.char) == "string" then
					local baseIncome = math.max(1, math.floor(
						tonumber(saved.baseIncome) or 1))
					local sizeTier = clampInt(saved.sizeTier, 0,
						#SIZE_TIERS, 1)
					-- v11移行: 4文字以上の立体の言葉は、石板に空きが
					-- あれば石板へ移す。満杯なら立体のまま残り、
					-- 壊して材料を戻すこともできる。
					if (utf8.len(saved.char) or 0) >= TABLET_MIN_CHARS
						and #state.tablets < tabletCap(state) then
						local materials = saved.materials
						if type(materials) ~= "table" then
							materials = { {
								char = saved.char,
								reading = saved.reading or "",
								baseIncome = baseIncome,
								sizeTier = sizeTier,
								r = clampInt(saved.r, 0, 255, 255),
								g = clampInt(saved.g, 0, 255, 255),
								b = clampInt(saved.b, 0, 255, 255),
								glow = saved.glow == true,
							} }
						end
						local wordKind = tonumber(saved.wordKind) or 0
						local gold = saved.gold == true
							or wordKind == 5 or wordKind == 6
						if not gold and wordKind == 0 then
							for _, candidate in ipairs(COMBOS) do
								if candidate.result == saved.char
									and (candidate.kind == 5
										or candidate.kind == 6) then
									gold = true
									wordKind = candidate.kind
									break
								end
							end
						end
						state.nextTabletId = state.nextTabletId + 1
						table.insert(state.tablets, {
							id = state.nextTabletId, text = saved.char,
							gold = gold, gilded = saved.gilded == true,
							kind = wordKind,
							income = math.floor(baseIncome
								* SIZE_TIERS[sizeTier].mult),
							materials = materials,
						})
					else
						for _, slot in ipairs(base.slots) do
							if slot.active and not slot.pet then
								local restoredPet = placeChar(base, slot,
									saved.char, saved.reading or "",
									baseIncome,
									Color3.fromRGB(
										clampInt(saved.r, 0, 255, 255),
										clampInt(saved.g, 0, 255, 255),
										clampInt(saved.b, 0, 255, 255)),
									saved.glow == true, sizeTier)
								restoredPet.gilded = saved.gilded == true
								if type(saved.materials) == "table" then
									restoredPet.materials = saved.materials
									restoredPet.gold = saved.gold == true
									restoredPet.wordKind =
										saved.wordKind or 0
								end
								restoredPet.synthesized =
									saved.synthesized == true
								break
							end
						end
					end
				end
			end
		end
	end
	if baseIndex then
		applyBaseDecor(bases[baseIndex])
		renderTablets(bases[baseIndex])
	end
	state.loading = false
	sendStoneHint(player) -- 読み込み前の仮表示を正しい合言葉の分に直す
	if (state.loadDiscoveries or 0) > 0 then
		announce(player, "📖 図鑑に" .. state.loadDiscoveries
			.. "件のっていたよ！")
	end
	V12.applyAccessory(player)
	V12.applyHeadlight(player)
	applySpeed(player)
	print("[文字を盗め] セーブデータを復元: " .. player.Name
		.. " スロット" .. (state.saveSlot or 1)
		.. " 文字" .. (type(data.chars) == "table" and #data.chars or 0)
		.. "個 図鑑" .. state.discoveredCount)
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
	local generation = state.saveGeneration or 0
	-- まず、どのスロットを使っていたかを読む。読めなかったら
	-- 違うスロットへ上書きしてしまう恐れがあるので、初期状態で
	-- 遊べるがこのセッションでは保存しない（従来の安全策）。
	local metaOk, meta = pcall(function()
		return saveStore:GetAsync(SaveSlot.metaKey(player))
	end)
	if (state.saveGeneration or 0) ~= generation then
		return
	end
	if not metaOk then
		warn("[文字を盗め] セーブスロット情報の読み込みに失敗。"
			.. "初期状態で開始し、このセッションでは保存しません: "
			.. player.Name .. " " .. tostring(meta))
		state.dataLoaded = false
		return
	end
	if type(meta) == "table" and type(meta.activeSlot) == "number" then
		state.saveSlot = math.clamp(math.floor(meta.activeSlot),
			1, SaveSlot.count)
	else
		state.saveSlot = 1 -- 今までのセーブはスロット1
	end
	local ok, data = pcall(function()
		return saveStore:GetAsync(SaveSlot.key(player, state.saveSlot))
	end)
	if (state.saveGeneration or 0) ~= generation then
		return -- 読み込み中にリセットされたら古いデータを復元しない
	end
	if not ok then
		warn("[文字を盗め] セーブデータの読み込みに失敗。"
			.. "初期状態で開始し、このセッションでは保存しません: "
			.. player.Name .. " " .. tostring(data))
		state.dataLoaded = false
		return
	end
	state.dataLoaded = true
	if type(data) ~= "table" then
		return -- 新規プレイヤー（または空のスロット）
	end
	applySaveData(player, data)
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
		materials = pet.materials, synthesized = pet.synthesized,
		gold = pet.gold,
		gilded = pet.gilded, wordKind = pet.wordKind,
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

REM.tradeRequest.OnServerInvoke = function(player, mode, index, targetUserId)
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
	REM.tradeOffer:FireClient(target, {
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
				REM.tradeOffer:FireClient(offer.to, { id = id, expired = true })
			end
		end
	end)
	return { success = true,
		message = "📨 " .. target.DisplayName .. " に申し込んだよ（60秒）" }
end

REM.tradeRespond.OnServerInvoke = function(player, id, accept, returnIndex)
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
			return { success = false, message = "基地がいっぱいです！" }
		end
		if fromSlot.pet.body then fromSlot.pet.body:Destroy() end
		fromSlot.pet = nil
		local gifted = placeChar(base, freeSlot, fromSnap.char,
			fromSnap.reading, fromSnap.baseIncome, fromSnap.color,
			fromSnap.glow, fromSnap.sizeTier)
		gifted.materials = fromSnap.materials
		gifted.synthesized = fromSnap.synthesized
		gifted.gold = fromSnap.gold
		gifted.gilded = fromSnap.gilded
		gifted.wordKind = fromSnap.wordKind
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
	local received = placeChar(myBase, mySlot, fromSnap.char,
		fromSnap.reading, fromSnap.baseIncome, fromSnap.color,
		fromSnap.glow, fromSnap.sizeTier)
	received.materials = fromSnap.materials
	received.synthesized = fromSnap.synthesized
	received.gold = fromSnap.gold
	received.gilded = fromSnap.gilded
	received.wordKind = fromSnap.wordKind
	local returned = placeChar(fromBase, fromSlot, mySnap.char,
		mySnap.reading, mySnap.baseIncome, mySnap.color,
		mySnap.glow, mySnap.sizeTier)
	returned.materials = mySnap.materials
	returned.synthesized = mySnap.synthesized
	returned.gold = mySnap.gold
	returned.gilded = mySnap.gilded
	returned.wordKind = mySnap.wordKind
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

-- 状態・基地・お金を初期化する（セーブデータ自体は消さない）。
-- 「最初から」とセーブスロット切替の両方で使う。
-- saveSlot / dataLoaded / saveGeneration / resetting は触らない
-- （呼び出し側が管理する）。
local function clearPlayerState(player)
	local state = playerState[player]
	if not state then
		return
	end
	-- 運搬中・交換申し込み中を破棄する
	endCarry(player, false)
	for id, offer in pairs(pendingTrades) do
		if offer.from == player or offer.to == player then
			clearTrade(id)
			REM.tradeOffer:FireClient(offer.to,
				{ id = id, expired = true })
			local other = offer.from == player and offer.to or offer.from
			if other and other.Parent then
				announce(other, "🙏 申し込みは取り消されたよ")
			end
		end
	end
	-- 状態を初期化（合言葉は空にして再抽選させる）
	state.training = 0
	state.shoe = 0
	state.legLevel = 0
	state.carryLevel = 0
	state.machine = 1
	state.expand = 0
	state.omamori = 0
	state.hint = 0
	state.hintGate = 1
	state.gatePasswords = {}
	state.pity = 0
	state.pendingEggs = {}
	state.discovered = {}
	state.discoveredCount = 0
	state.tablets = {}
	state.secondFloor = false
	state.nextTabletId = 0
	state.wallLevel = 0
	state.thirdFloor = false
	state.dragonLevel = 0
	state.monuments = {}
	state.roofColor = 0
	state.roofOwned = {}
	state.items = {}
	state.shield = false
	state.headlight = false
	state.headlightRange = 0
	state.headlightAngle = 0
	state.warehouse = {}
	state.purchasedKanji = {}
	state.visitedZones = { [1] = true }
	state.hiraStealCount = 0
	state.pendingOfflineBonus = 0
	state.pendingOfflineSecs = 0
	state.buyoutTraits = {}
	state.targetKanji = nil
	state.targetMissCount = 0
	player:SetAttribute("PendingOfflineBonus", 0)
	player:SetAttribute("PendingOfflineSecs", 0)
	state.bagItems = {}
	state.accessories = {}
	state.equippedAccessory = nil
	state.wrenches = {}
	state.flyUntil = nil
	V12.setFlightWings(player, false)
	V12.applyAccessory(player)
	V12.applyHeadlight(player)
	state.speedBoostUntil = nil
	state.jumpBoostUntil = nil
	state.incomeBoostUntil = nil
	V12.glowBoostUntil[player] = nil
	state.radarUntil = nil
	state.inRiver = false
	state.prevX = nil
	state.gateComboArmedZone = nil
	state.gateComboHitZone = nil
	state.gateComboCount = 0
	state.gateComboBonus = 0
	state.gateComboUntil = 0
	state.gateAnnounceAt = nil
	state.loading = false
	state.loadDiscoveries = 0
	local leaderstats = player:FindFirstChild("leaderstats")
	if leaderstats then
		local money = leaderstats:FindFirstChild("お金")
		if money then money.Value = 0 end
		local found = leaderstats:FindFirstChild("発見")
		if found then found.Value = 0 end
	end
	-- 基地の文字を全消去して初期状態に戻す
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
		applyExpansionVisual(base, 0)
		applyBaseDecor(base)
		renderTablets(base)
		updateMachineLabels(base)
	end
end

-- ===== セーブデータを消して最初から（今のスロットだけ）=====
-- Roblox標準の削除機能はないので、ゲーム内でDataStoreのキーを消し、
-- 状態・基地・門を初期化する。他プレイヤー・他のスロットには影響しない。
REM.resetSave.OnServerInvoke = function(player)
	local state = playerState[player]
	if not state then
		return { success = false, message = "いまはできないみたい" }
	end
	if state.resetting then
		return { success = false, message = "いま消しているところだよ" }
	end
	state.resetting = true
	state.saveGeneration = (state.saveGeneration or 0) + 1
	-- まず保存データを消す。失敗したら状態は変えずに中止する
	if saveStore then
		local ok, err = pcall(function()
			-- 消すのは今のスロットだけ。他のスロットは残る
			saveStore:RemoveAsync(SaveSlot.key(player, state.saveSlot))
		end)
		if not ok then
			state.resetting = false
			warn("[文字を盗め] セーブ削除に失敗: " .. player.Name
				.. " " .. tostring(err))
			return { success = false,
				message = "消せなかった…もう一度ためしてね" }
		end
	end
	clearPlayerState(player)
	-- 門の結界を自分にだけ再表示し、安全地帯へ戻す
	REM.gateReset:FireClient(player)
	sendStoneHint(player) -- 石碑も最初の門のヒントに戻す
	applySpeed(player)
	local character = player.Character
	local root = character
		and character:FindFirstChild("HumanoidRootPart")
	local baseIndex = playerBase[player]
	if root and baseIndex then
		root.CFrame = CFrame.lookAt(
			bases[baseIndex].center + Vector3.new(21, 4, 7),
			bases[baseIndex].center + Vector3.new(100, 4, 7))
	end
	-- リセット直後の状態を保存する（古いデータで上書きされないよう
	-- 世代を進めたうえで、ここで初めて保存を再開する）
	state.dataLoaded = true
	state.resetting = false
	savePlayer(player)
	local message = "🌱 スロット" .. (state.saveSlot or 1)
		.. "で最初からスタート！"
	announce(player, message)
	return { success = true, message = message,
		itemCounts = itemCounts(state) }
end

-- ===== セーブスロットの一覧・切替 =====
-- 一覧: 各スロットのお金・図鑑・文字の数（今のスロットは現在の状態）。
-- 切替: 今の状態を今のスロットへ保存してから、相手スロットを
-- 読み込んで状態・基地・門・装備をそちらに置き換える。
-- 保存や読み込みに失敗したら切り替えず、今の状態のままにする
-- （データが消える方向には進まない）。
REM12.saveSlots.OnServerInvoke = function(player, action, slot)
	local state = playerState[player]
	if not state then
		return { success = false, message = "いまはできないみたい" }
	end
	local active = state.saveSlot or 1
	if action == "list" then
		local slots = {}
		for n = 1, SaveSlot.count do
			if n == active then
				local money = getMoney(player)
				local chars = #(state.tablets or {})
				local baseIndex = playerBase[player]
				if baseIndex then
					for _, baseSlot in ipairs(bases[baseIndex].slots) do
						if baseSlot.pet and baseSlot.pet.hatched then
							chars = chars + 1
						end
					end
				end
				slots[n] = { slot = n, exists = true, current = true,
					money = money and money.Value or 0,
					discovered = state.discoveredCount or 0,
					chars = chars }
			elseif saveStore then
				local ok, data = pcall(function()
					return saveStore:GetAsync(SaveSlot.key(player, n))
				end)
				if ok and type(data) == "table" then
					slots[n] = { slot = n, exists = true,
						money = type(data.money) == "number"
							and data.money or 0,
						discovered = type(data.discovered) == "table"
							and #data.discovered or 0,
						chars = (type(data.chars) == "table"
							and #data.chars or 0)
							+ (type(data.tablets) == "table"
							and #data.tablets or 0) }
				elseif ok then
					slots[n] = { slot = n, exists = false }
				else
					slots[n] = { slot = n, unknown = true }
				end
			else
				slots[n] = { slot = n, unknown = true }
			end
		end
		return { success = true, active = active, slots = slots }
	end
	if action ~= "switch" then
		return { success = false, message = "いまはできないみたい" }
	end
	slot = type(slot) == "number" and math.floor(slot) or 0
	if slot < 1 or slot > SaveSlot.count or slot == active then
		return { success = false, message = "そのスロットには変えられないよ" }
	end
	if state.resetting then
		return { success = false, message = "いま切り替え中だよ" }
	end
	if not saveStore or not state.dataLoaded then
		-- 読み込みに失敗したセッションでは、保存先を取り違えて
		-- 既存データを上書きしないよう切り替えない
		return { success = false,
			message = "セーブの読み込みに失敗してるから切り替えられないよ" }
	end
	-- 1. 今の状態を今のスロットへ保存する（失敗したら中止）
	if not savePlayer(player) then
		return { success = false,
			message = "今の状態を保存できなかった…切り替えはやめたよ" }
	end
	-- 2. 相手スロットを読む（失敗したら中止。状態はまだ無傷）
	local readOk, data = pcall(function()
		return saveStore:GetAsync(SaveSlot.key(player, slot))
	end)
	if not readOk then
		warn("[文字を盗め] スロット読み込みに失敗: " .. player.Name
			.. " " .. tostring(data))
		return { success = false,
			message = "スロット" .. slot .. "を読めなかった…もう一度ためしてね" }
	end
	-- 3. 次に入ったときも同じスロットになるよう先に記録する
	local metaOk, metaErr = pcall(function()
		saveStore:SetAsync(SaveSlot.metaKey(player),
			{ activeSlot = slot })
	end)
	if not metaOk then
		warn("[文字を盗め] スロット情報の保存に失敗: " .. player.Name
			.. " " .. tostring(metaErr))
		return { success = false,
			message = "切り替えを保存できなかった…もう一度ためしてね" }
	end
	-- 4. 状態を初期化して相手スロットを適用する。
	-- 切り替え中は定期セーブを止め、古い状態で上書きしない。
	state.resetting = true
	state.saveGeneration = (state.saveGeneration or 0) + 1
	clearPlayerState(player)
	state.saveSlot = slot
	state.dataLoaded = true
	if type(data) == "table" then
		applySaveData(player, data)
	end
	-- 門の結界をこのスロットの開通状況に合わせる
	REM.gateReset:FireClient(player)
	local isStudio = RunService:IsStudio()
	for _, gate in ipairs(GATES) do
		if isStudio or gateUnlocked(player, gate) then
			REM.openGate:FireClient(player, gate.index)
		end
	end
	sendStoneHint(player)
	applySpeed(player)
	local character = player.Character
	local root = character
		and character:FindFirstChild("HumanoidRootPart")
	local baseIndex = playerBase[player]
	if root and baseIndex then
		root.CFrame = CFrame.lookAt(
			bases[baseIndex].center + Vector3.new(21, 4, 7),
			bases[baseIndex].center + Vector3.new(100, 4, 7))
	end
	state.resetting = false
	savePlayer(player) -- 空のスロットなら初期状態で作っておく
	local message = "💾 スロット" .. slot .. "に切り替えたよ！"
	announce(player, message)
	return { success = true, message = message, active = slot,
		itemCounts = itemCounts(state) }
end

-- ===== プレイヤーが入る・出る =====
Players.PlayerAdded:Connect(function(player)
	task.delay(3, function()
		if glyphMeshFailed and player.Parent then
			announce(player, "⚠ 立体文字の生成に失敗（板文字で表示中）: "
				.. string.sub(tostring(glyphMeshError), 1, 120))
		end
	end)
	playerState[player] = {
		training = 0, shoe = 0, legLevel = 0, carryLevel = 0,
		machine = 1, expand = 0,
		omamori = 0, hint = 0, hintGate = 1, gatePasswords = {},
		pity = 0, pendingEggs = {},
		discovered = {}, discoveredCount = 0,
		tablets = {}, secondFloor = false, nextTabletId = 0,
		wallLevel = 0, thirdFloor = false, dragonLevel = 0,
		monuments = {}, roofColor = 0, roofOwned = {}, items = {},
		accessories = {}, equippedAccessory = nil, wrenches = {},
		headlight = false, headlightRange = 0, headlightAngle = 0,
		bagItems = {}, saveSlot = 1,
		onTreadmill = false, inRiver = false, popupAcc = 0, prevX = nil,
		runTrack = nil, runCharacter = nil, dataLoaded = false,
	}
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	leaderstats.Parent = player
	-- 垓の単位まで扱うためNumberValue（IntValueでは溢れる）
	local money = Instance.new("NumberValue")
	money.Name = "お金"
	money.Value = 0
	money.Parent = leaderstats
	local speed = Instance.new("IntValue")
	speed.Name = "速さ"
	speed.Value = getEffectiveBaseSpeed()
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
		V12.applyAccessory(player)
		local humanoid = character:WaitForChild("Humanoid")
		character:WaitForChild("Head", 5)
		V12.applyHeadlight(player)
		if state then
			state.climbing = false
		end
		-- ツタを登り始めたらすぐ遅く、降りたら元に戻す
		humanoid.StateChanged:Connect(function(_, newState)
			local playerStateNow = playerState[player]
			if not playerStateNow then
				return
			end
			local climbing = newState
				== Enum.HumanoidStateType.Climbing
			if climbing ~= (playerStateNow.climbing or false) then
				playerStateNow.climbing = climbing
				applySpeed(player)
			end
		end)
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
		if base.tabletModel then
			base.tabletModel:Destroy()
			base.tabletModel = nil
		end
		base.owner = nil
		playerBase[player] = nil
		applyExpansionVisual(base, 0) -- 次の人のために元に戻す
		applyBaseDecor(base)
		updateMachineLabels(base)
	end
	playerState[player] = nil
end)

-- ===== v14_asset: 安全チェック・色味調整・垂直維持の自動配置・外周壁 =====
-- 手動で配置・削除・グループ化したアセットを上書き・消去しないよう OFF にしています。
-- テストプレイ中の自動配置を一度だけコピー（ベイク）したいときは true に戻してください。
local ENABLE_AUTO_ASSET_PLACEMENT = true
task.spawn(function()
	if not ENABLE_AUTO_ASSET_PLACEMENT then
		print("[文字を盗め v14_asset] 自動配置は OFF（Studioの手動配置・グループ化をそのまま維持）")
		return
	end
	local ServerStorage = game:GetService("ServerStorage")
	local rng = Random.new(14002)

	-- 1. Workspace.Assets の安全チェック（ImportedAssets / FallbackGround は絶対に触らない）
	local removedScripts = 0
	local removedExtras = 0
	local function sanitizeAsset(obj)
		local list = obj:GetDescendants()
		for _, desc in ipairs(list) do
			if desc:IsA("BaseScript") or desc:IsA("ModuleScript") then
				desc:Destroy()
				removedScripts = removedScripts + 1
			elseif desc:IsA("Camera") or desc:IsA("Lighting") or desc:IsA("SpawnLocation") then
				desc:Destroy()
				removedExtras = removedExtras + 1
			elseif desc:IsA("BasePart") then
				desc.Anchored = true
			end
		end
		if obj:IsA("BasePart") then
			obj.Anchored = true
		end
	end

	-- 1. 素材フォルダを ServerStorage.Assets に一本化
	-- （Workspace 側に重複した Assets や、地面に置かれたサンプル木・景観モデルが残っていたら
	--   すべて ServerStorage.Assets へ退避してゲーム画面に出さない）
	local assetsFolder = ServerStorage:FindFirstChild("Assets")
	if not assetsFolder then
		assetsFolder = Instance.new("Folder")
		assetsFolder.Name = "Assets"
		assetsFolder.Parent = ServerStorage
	end

	local movedFromWs = 0
	for _, child in ipairs(workspace:GetChildren()) do
		if child:IsA("Folder") and child.Name == "Assets" then
			sanitizeAsset(child)
			for _, sub in ipairs(child:GetChildren()) do
				sub.Parent = assetsFolder
				movedFromWs = movedFromWs + 1
			end
			child:Destroy()
		end
	end

	local protectedWsNames = {
		ImportedAssets = true,
		FallbackGround = true,
		MojiGame = true,
		Shop = true,
		["ReNew Log House"] = true,
		SpawnLocation = true,
		Lantern = true,
		Baseplate = true,
		Terrain = true,
		Camera = true,
		Hill = true,
		hill = true,
		WaterFall = true,
		["Water Fall"] = true,
		["Water Fall "] = true,
		["Hills snow"] = true,
		Hills_snow = true,
		Volcano = true,
	}
	local sampleKeywords = {
		"tree", "forest", "grass", "bush", "flower", "rock",
		"snow", "winter", "desert", "cactus", "palm",
		"beach", "cave", "crystal", "mystic",
		"rocks_cave", "sketchfab_model",
	}
	local function looksLikeSampleAsset(name)
		local lower = string.lower(name)
		for _, kw in ipairs(sampleKeywords) do
			if string.find(lower, kw, 1, true) then
				return true
			end
		end
		return false
	end
	local hillRenameIdx = 0
	local function renameHillIfNeeded(obj)
		local lower = string.lower(obj.Name)
		if string.find(lower, "hill", 1, true) then
			hillRenameIdx = hillRenameIdx + 1
			obj.Name = "AssetHill_" .. hillRenameIdx
		end
	end
	for _, child in ipairs(workspace:GetChildren()) do
		if (child:IsA("Model") or child:IsA("BasePart"))
			and not protectedWsNames[child.Name]
			and looksLikeSampleAsset(child.Name) then
			sanitizeAsset(child)
			renameHillIfNeeded(child)
			child.Parent = assetsFolder
			movedFromWs = movedFromWs + 1
		end
	end
	if movedFromWs > 0 then
		print("[文字を盗め v14_asset] Workspaceの元サンプル " .. movedFromWs .. " 件を ServerStorage.Assets へ退避しました")
	end

	-- 地面（FallbackGround）の上面Y座標を実測して接地に使う（地面自体は変更しない）
	local groundTopY = -1.1
	local fallbackGround = workspace:FindFirstChild("FallbackGround")
	if fallbackGround and fallbackGround:IsA("BasePart") then
		groundTopY = fallbackGround.Position.Y + fallbackGround.Size.Y * 0.5
	end

	-- 1.5. 既存の木（ImportedAssets 内の古い木・残存 TreeTrunk/TreeLeaves）のみを削除
	-- ※Shop / ReNew Log House 等の建物や非ツリー小物は絶対に削除しない
	local OLD_IMPORTED_TREE_SPOTS = {
		{ 355, -96 }, { 580, 96 }, { 805, -96 }, { 1030, 96 },
		{ 1255, -96 }, { 1480, 96 }, { 1723, -96 },
	}
	local removedOldTrees = 0
	local function isProtectedBuildingName(name)
		local lower = string.lower(name)
		return lower == "shop"
			or lower == "renew log house"
			or string.find(lower, "shop") ~= nil
			or string.find(lower, "house") ~= nil
			or string.find(lower, "building") ~= nil
			or string.find(lower, "lantern") ~= nil
	end
	local function isNearOldTreeSpot(pos)
		for _, spot in ipairs(OLD_IMPORTED_TREE_SPOTS) do
			local dx, dz = pos.X - spot[1], pos.Z - spot[2]
			if dx * dx + dz * dz <= 12 * 12 then
				return true
			end
		end
		return false
	end
	local importedFolder = workspace:FindFirstChild("ImportedAssets")
	if importedFolder then
		for _, child in ipairs(importedFolder:GetChildren()) do
			if not isProtectedBuildingName(child.Name) then
				local lower = string.lower(child.Name)
				local matchesName = string.find(lower, "tree") ~= nil
					or string.find(lower, "treetrunk") ~= nil
					or string.find(lower, "treeleaves") ~= nil
				local matchesSpot = false
				if child:IsA("Model") then
					matchesSpot = isNearOldTreeSpot(child:GetPivot().Position)
				elseif child:IsA("BasePart") then
					matchesSpot = isNearOldTreeSpot(child.Position)
				end
				if matchesName or matchesSpot then
					child:Destroy()
					removedOldTrees = removedOldTrees + 1
				end
			end
		end
	end
	for _, child in ipairs(world:GetChildren()) do
		if child.Name == "TreeTrunk" or child.Name == "TreeLeaves" then
			child:Destroy()
			removedOldTrees = removedOldTrees + 1
		end
	end

	local templates = {}
	local templateOrder = {}
	local templateFolder = ServerStorage:FindFirstChild("AssetTemplates_v14")
	if templateFolder then
		templateFolder:Destroy()
	end
	templateFolder = Instance.new("Folder")
	templateFolder.Name = "AssetTemplates_v14"
	templateFolder.Parent = ServerStorage

	-- セット（パック）の中身を再帰的に展開して個別アセットとして収集する
	local function isPackContainer(obj)
		if obj:IsA("Folder") then
			return true
		end
		if obj:IsA("Model") then
			local subModels = 0
			for _, ch in ipairs(obj:GetChildren()) do
				if ch:IsA("Model") or ch:IsA("Folder") then
					subModels = subModels + 1
				end
			end
			-- 子に2つ以上のModel/Folderを持つ場合はパックとみなして中身を展開
			return subModels >= 2
		end
		return false
	end

	local unpackedCount = 0
	local function collectAssets(container, depth)
		if not container or depth > 4 then
			return
		end
		for _, child in ipairs(container:GetChildren()) do
			if isPackContainer(child) then
				collectAssets(child, depth + 1)
			elseif child:IsA("Model") or child:IsA("BasePart") then
				-- 空モデル（BasePartが1つもないもの）はスキップ
				local hasPart = child:IsA("BasePart")
				if not hasPart then
					for _, desc in ipairs(child:GetDescendants()) do
						if desc:IsA("BasePart") then
							hasPart = true
							break
						end
					end
				end
				if hasPart then
					local clone = child:Clone()
					clone.Parent = templateFolder
					table.insert(templateOrder, clone)
					templates[clone.Name] = clone
					unpackedCount = unpackedCount + 1
				end
			end
		end
	end

	if assetsFolder then
		sanitizeAsset(assetsFolder)
		collectAssets(assetsFolder, 0)
		print("[文字を盗め v14_asset] ServerStorage.Assets から個別アセット " .. unpackedCount .. " 件を展開しました")
	end
	-- ServerStorage 直下にある指定アセット（DecorationPack / DecorationPack2 / Volcano / Water Fall / hill / Hills_snow 等）も元を残したまま複製収集
	local extraSsNames = {
		"DecorationPack", "DecorationPack2", "Hills_snow", "Hills snow",
		"Water Fall", "Water Fall ", "WaterFall", "hill", "Volcano",
	}
	for _, sName in ipairs(extraSsNames) do
		local found = ServerStorage:FindFirstChild(sName)
		if found and found ~= assetsFolder and found ~= templateFolder then
			if isPackContainer(found) then
				collectAssets(found, 0)
			elseif found:IsA("Model") or found:IsA("BasePart") then
				local clone = found:Clone()
				sanitizeAsset(clone)
				clone.Parent = templateFolder
				table.insert(templateOrder, clone)
				templates[clone.Name] = clone
				unpackedCount = unpackedCount + 1
			end
		end
	end

	-- 2. アセット名・色・形から配置エリアと建物判定を行う
	local function isBuildingAsset(name)
		local lower = string.lower(name)
		return string.find(lower, "house") ~= nil
			or string.find(lower, "cabin") ~= nil
			or string.find(lower, "tower") ~= nil
			or string.find(lower, "temple") ~= nil
			or string.find(lower, "shrine") ~= nil
			or string.find(lower, "building") ~= nil
			or string.find(lower, "statue") ~= nil
			or string.find(lower, "bridge") ~= nil
	end

	local function avgColorAndShape(obj)
		local rSum, gSum, bSum, count = 0, 0, 0, 0
		local function addPart(part)
			if part:IsA("BasePart") and part.Transparency < 0.99 then
				rSum = rSum + part.Color.R
				gSum = gSum + part.Color.G
				bSum = bSum + part.Color.B
				count = count + 1
			end
		end
		addPart(obj)
		for _, desc in ipairs(obj:GetDescendants()) do
			addPart(desc)
		end
		if count == 0 then
			return 0.5, 0.5, 0.5
		end
		return rSum / count, gSum / count, bSum / count
	end

	local function targetZonesForAsset(obj)
		local lower = string.lower(obj.Name)
		-- まず名前キーワードで優先判定
		if string.find(lower, "grass") or string.find(lower, "meadow") or string.find(lower, "bush") or string.find(lower, "flower") then
			return { 1, 2 }
		elseif string.find(lower, "beach") or string.find(lower, "palm") or string.find(lower, "coast") or string.find(lower, "sand") then
			return { 3 }
		elseif string.find(lower, "desert") or string.find(lower, "cactus") or string.find(lower, "dune") then
			return { 4 }
		elseif string.find(lower, "cave") or string.find(lower, "crystal") then
			return { 5 }
		elseif string.find(lower, "snow") or string.find(lower, "winter") or string.find(lower, "ice") then
			return { 6 }
		elseif string.find(lower, "volcano") or string.find(lower, "lava") or string.find(lower, "magma") or string.find(lower, "fire") then
			return { 7 }
		elseif string.find(lower, "mystic") or string.find(lower, "magic") or string.find(lower, "star") then
			return { 8 }
		elseif string.find(lower, "forest") or string.find(lower, "tree") or string.find(lower, "wood") or string.find(lower, "pine") then
			return { 1, 2 }
		elseif string.find(lower, "rock") or string.find(lower, "stone") then
			return { 4, 5, 7 }
		end
		-- 名前で判断できない場合は平均カラーで雰囲気を推定
		local r, g, b = avgColorAndShape(obj)
		if r > 0.75 and g > 0.78 and b > 0.80 then
			return { 6 } -- 雪
		elseif (r > 0.55 and r > g * 1.45) or (r < 0.22 and g < 0.20 and b < 0.20) then
			return { 7 } -- 火山
		elseif b > g * 1.2 and r > g * 1.1 then
			return { 8 } -- 最果て
		elseif r > 0.62 and g > 0.48 and b < 0.48 then
			return { 3, 4 } -- 海岸 / 砂漠
		elseif math.abs(r - g) < 0.08 and math.abs(g - b) < 0.08 and r < 0.45 then
			return { 5 } -- 洞窟
		end
		-- 判断に迷う汎用的な木や草は草原または森林
		return { 1, 2 }
	end

	local function zoneBounds(zoneIdx)
		local ranges = {
			[1] = { 42, 214 },
			[2] = { 270, 440 },
			[3] = { 495, 665 },
			[4] = { 720, 890 },
			[5] = { 945, 1115 },
			[6] = { 1170, 1340 },
			[7] = { 1395, 1565 },
			[8] = { 1620, 1815 },
		}
		return ranges[zoneIdx]
	end

	-- 薄い緑色の木や草を、エリアに合わせて自然な濃さ・深さに調整
	-- 雪エリア（zoneIdx == 6）の木は葉を白くし、下の端だけ緑を残す
	local function tuneFoliageColor(obj, zoneIdx)
		local leafParts = {}
		local minLeafY, maxLeafY = math.huge, -math.huge
		local function collectPart(part)
			if not part:IsA("BasePart") then
				return
			end
			local c = part.Color
			local lower = string.lower(part.Name)
			local isLeafy = (c.G > c.R and c.G > c.B and c.G > 0.30)
				or string.find(lower, "leaf") ~= nil
				or string.find(lower, "foliage") ~= nil
				or string.find(lower, "canopy") ~= nil
				or string.find(lower, "bush") ~= nil
			if isLeafy then
				table.insert(leafParts, part)
				if part.Position.Y < minLeafY then minLeafY = part.Position.Y end
				if part.Position.Y > maxLeafY then maxLeafY = part.Position.Y end
			end
		end
		collectPart(obj)
		for _, desc in ipairs(obj:GetDescendants()) do
			collectPart(desc)
		end
		local span = math.max(0.01, maxLeafY - minLeafY)
		for _, part in ipairs(leafParts) do
			if zoneIdx == 6 then
				local rel = (part.Position.Y - minLeafY) / span
				if rel < 0.35 then
					part.Color = Color3.fromRGB(46, 102, 58)
				else
					part.Color = Color3.fromRGB(238, 246, 252)
				end
			elseif zoneIdx == 1 then
				local c = part.Color
				part.Color = Color3.new(
					math.clamp(c.R * 0.78, 0, 1),
					math.clamp(c.G * 0.88, 0, 1),
					math.clamp(c.B * 0.68, 0, 1)
				)
			else
				local c = part.Color
				part.Color = Color3.new(
					math.clamp(c.R * 0.62, 0, 1),
					math.clamp(c.G * 0.76, 0, 1),
					math.clamp(c.B * 0.56, 0, 1)
				)
			end
		end
	end

	-- 実パーツのワールド座標から最も低いY座標（底面）を正確に求める
	local function computeLowestVisibleY(obj)
		local minY = math.huge
		local function checkPart(part)
			if not part:IsA("BasePart") or part.Transparency >= 0.99 then
				return
			end
			local cf = part.CFrame
			local half = part.Size * 0.5
			local yExtent = math.abs(cf.RightVector.Y) * half.X
				+ math.abs(cf.UpVector.Y) * half.Y
				+ math.abs(cf.LookVector.Y) * half.Z
			local bottomY = cf.Position.Y - yExtent
			if bottomY < minY then
				minY = bottomY
			end
		end
		checkPart(obj)
		for _, desc in ipairs(obj:GetDescendants()) do
			checkPart(desc)
		end
		if minY == math.huge then
			return 0
		end
		return minY
	end

	local rescuedVolcanoes = {}
	local extractedRockMeshes = {}
	local function collectRockMeshesFrom(rootObj)
		for _, desc in ipairs(rootObj:GetDescendants()) do
			if desc:IsA("MeshPart") and desc:FindFirstChildOfClass("SurfaceAppearance") then
				local cloned = desc:Clone()
				for _, ch in ipairs(cloned:GetChildren()) do
					if not ch:IsA("SurfaceAppearance") then
						ch:Destroy()
					end
				end
				cloned.Anchored = true
				cloned.CanCollide = true
				cloned.CanQuery = true
				cloned.CanTouch = true
				table.insert(extractedRockMeshes, cloned)
			end
		end
	end
	local function destroyFreeAssetsIn(container)
		if not container then return end
		for _, desc in ipairs(container:GetDescendants()) do
			if desc.Name == "FREEASSETS" then
				desc:Destroy()
			end
		end
	end
	destroyFreeAssetsIn(world)
	destroyFreeAssetsIn(workspace)
	destroyFreeAssetsIn(assetsFolder)
	local decoFolder = world:FindFirstChild("AssetLandscape")
	if decoFolder then
		for _, ch in ipairs(decoFolder:GetChildren()) do
			local lower = string.lower(ch.Name)
			if string.find(lower, "volcano", 1, true) then
				for _, d in ipairs(ch:GetDescendants()) do
					if d:IsA("BasePart") then d.Anchored = true end
				end
				if ch:IsA("BasePart") then ch.Anchored = true end
				table.insert(rescuedVolcanoes, ch)
				ch.Parent = world
			elseif string.find(lower, "sketchfab_model", 1, true) or string.find(lower, "desert_rock", 1, true) then
				collectRockMeshesFrom(ch)
				ch:Destroy()
			end
		end
		decoFolder:Destroy()
	end
	decoFolder = Instance.new("Folder")
	decoFolder.Name = "AssetLandscape"
	decoFolder.Parent = world
	for _, v in ipairs(rescuedVolcanoes) do
		v.Parent = decoFolder
	end

	local placed = {}
	local mainSpawn = workspace:FindFirstChild("SpawnLocation")
	for _, desc in ipairs(workspace:GetDescendants()) do
		if desc:IsA("SpawnLocation") and desc ~= mainSpawn then
			desc.Enabled = false
		end
	end
	local spawnPos = (mainSpawn and mainSpawn:IsA("BasePart")) and mainSpawn.Position or Vector3.new(-35, -0.6, 0)
	-- 自動生成ではない手動配置アセット（workspace直下）の座標を収集し、重なりを防止する
	-- ※ マップ全体や地面・闘技場などの巨大なModelで全域が塞がらないよう、半径40未満の単体プロップのみ対象にする
	local manualAssetAvoid = {}
	for _, ch in ipairs(workspace:GetChildren()) do
		if ch ~= world and ch ~= mainSpawn and ch.Name ~= "Baseplate" and ch.Name ~= "Terrain"
			and not string.find(string.lower(ch.Name), "arena", 1, true)
			and not string.find(string.lower(ch.Name), "ground", 1, true)
			and not string.find(string.lower(ch.Name), "map", 1, true) then
			if ch:IsA("Model") then
				local okB, cf, sz = pcall(function() return ch:GetBoundingBox() end)
				if okB and cf and sz then
					local halfSpan = math.max(sz.X, sz.Z) * 0.5
					if halfSpan <= 40 then
						table.insert(manualAssetAvoid, { x = cf.Position.X, z = cf.Position.Z, r = halfSpan + 6 })
					end
				end
			elseif ch:IsA("BasePart") then
				local halfSpan = math.max(ch.Size.X, ch.Size.Z) * 0.5
				if halfSpan <= 40 then
					table.insert(manualAssetAvoid, { x = ch.Position.X, z = ch.Position.Z, r = halfSpan + 6 })
				end
			end
		end
	end
	local function isClear(x, z, minSpacing)
		-- 通路・安全地帯・スポーン周囲・鳥居・川・巣・手動配置アセットをしっかり避ける
		if x < 24 or math.abs(z) < 28 then
			return false
		end
		do
			local sdx, sdz = x - spawnPos.X, z - spawnPos.Z
			if sdx * sdx + sdz * sdz < 20 * 20 then
				return false
			end
		end
		for _, gate in ipairs(GATES) do
			if math.abs(x - gate.x) < 22 then
				return false
			end
		end
		for _, obs in ipairs(obstacles) do
			local dx, dz = x - obs.x, z - obs.z
			if dx * dx + dz * dz < (obs.r + 10) ^ 2 then
				return false
			end
		end
		for _, m in ipairs(manualAssetAvoid) do
			local dx, dz = x - m.x, z - m.z
			if dx * dx + dz * dz < m.r * m.r then
				return false
			end
		end
		for _, nest in ipairs(nests or {}) do
			local pos = nest.def and nest.def.position
			if pos then
				local dx, dz = x - pos.X, z - pos.Z
				if dx * dx + dz * dz < 18 ^ 2 then
					return false
				end
			end
		end
		for _, p in ipairs(placed) do
			local dx, dz = x - p.x, z - p.z
			if dx * dx + dz * dz < (minSpacing or 28) ^ 2 then
				return false
			end
		end
		return true
	end

	-- エリア拡張に合わせて木・岩・石の障害物を増量（遮蔽として逃げ道に活用できる密度）
	local ZONE_MAX_TOTAL = {
		[1] = 8,  -- 草原
		[2] = 12, -- 森林
		[3] = 8,  -- 海岸
		[4] = 7,  -- 砂漠
		[5] = 7,  -- 洞窟
		[6] = 8,  -- 雪
		[7] = 7,  -- 火山
		[8] = 7,  -- 最果て
	}
	-- 2.2. 不要な装飾パーツ（FlowerCluster / Rock / Mushroom / IceBlock 等）が万一 world に残っていれば削除
	local unwantedWorldNames = {
		FlowerCluster = true,
		Rock = true,
		MushroomStem = true,
		MushroomCap = true,
		GlowMushroomStem = true,
		GlowMushroomCap = true,
		IceBlock = true,
		HillFlower = true,
		WallVineLeaf = true,
		Flower = true,
		SeamShrub = true,
		Bush = true,
		SeamRock = true,
		Mountain = true,
		SeamSlab = true,
		Cloud = true,
		ShadowMountain = true,
		SnowCap = true,
		FloatingRock = true,
		ZoneSign = true,
	}
	for _, ch in ipairs(world:GetChildren()) do
		if unwantedWorldNames[ch.Name] then
			ch:Destroy()
		end
	end

	local function isVolcanoAsset(name)
		return string.find(string.lower(name), "volcano") ~= nil
	end
	local function isHillAsset(name)
		return string.find(string.lower(name), "hill") ~= nil
	end
	local function isCaveRockAsset(name)
		local lower = string.lower(name)
		return string.find(lower, "rocks_cave") ~= nil
			or string.find(lower, "caverock") ~= nil
			or string.find(lower, "cave_rock") ~= nil
	end
	local function isWaterfallAsset(name)
		local lower = string.lower(name)
		return string.find(lower, "water fall") ~= nil
			or string.find(lower, "waterfall") ~= nil
	end

	local function tintHillToZone(obj, zIdx)
		local colors = {
			[1] = { col = Color3.fromRGB(98, 148, 72),  mat = Enum.Material.Grass },
			[2] = { col = Color3.fromRGB(64, 108, 58),  mat = Enum.Material.LeafyGrass },
			[3] = { col = Color3.fromRGB(205, 188, 142),mat = Enum.Material.Sand },
			[4] = { col = Color3.fromRGB(196, 152, 98), mat = Enum.Material.Sandstone },
			[5] = { col = Color3.fromRGB(92, 94, 104),  mat = Enum.Material.Slate },
			[6] = { col = Color3.fromRGB(228, 236, 245),mat = Enum.Material.Snow },
			[7] = { col = Color3.fromRGB(68, 52, 48),   mat = Enum.Material.Basalt },
			[8] = { col = Color3.fromRGB(98, 82, 138),  mat = Enum.Material.Slate },
		}
		local st = colors[zIdx] or colors[1]
		local function paintPart(part)
			if part:IsA("BasePart") and part.Transparency < 0.99 then
				part.Color = st.col
				part.Material = st.mat
			end
		end
		paintPart(obj)
		for _, desc in ipairs(obj:GetDescendants()) do
			paintPart(desc)
		end
	end

	local volcanoTpls = {}
	local hillTpls = {}
	local caveRockTpls = {}
	local waterfallTpls = {}
	local zoneTotalCount = {}
	local placedCounts = {}
	local totalPlaced = 0
	local function isVolcanoRockChunk(obj)
		local lower = string.lower(obj.Name)
		if string.find(lower, "sketchfab_model", 1, true) or string.find(lower, "desert_rock", 1, true) then
			return true
		end
		return false
	end
	-- 地面（Groundパーツ）の上面は Y=0.0。VolcanoやHill・谷の接地は Y=0.0 基準で合わせる
	local visualGroundY = 0.0
	for _, tpl in ipairs(templateOrder) do
		local name = tpl.Name
		if isVolcanoRockChunk(tpl) then
			-- v14_asset: 火山地帯の岩の塊は配置しない
		elseif isVolcanoAsset(name) then
			table.insert(volcanoTpls, tpl)
		elseif isHillAsset(name) then
			table.insert(hillTpls, tpl)
		elseif isCaveRockAsset(name) then
			table.insert(caveRockTpls, tpl)
		elseif isWaterfallAsset(name) then
			table.insert(waterfallTpls, tpl)
		else
			local building = isBuildingAsset(name)
			local zoneList = targetZonesForAsset(tpl)
			local minSpacing = building and 32 or 18
			local origPivotRot = tpl:IsA("Model") and tpl:GetPivot().Rotation or tpl.CFrame.Rotation

			for _, zIdx in ipairs(zoneList) do
				local bounds = zoneBounds(zIdx)
				local cap = ZONE_MAX_TOTAL[zIdx] or 6
				local used = zoneTotalCount[zIdx] or 0
				if bounds and used < cap then
					for _attempt = 1, 35 do
						local x = rng:NextNumber(bounds[1], bounds[2])
						local side = rng:NextInteger(0, 1) == 0 and -1 or 1
						local z = side * rng:NextNumber(36, 98)
						if isClear(x, z, minSpacing) then
							local obj = tpl:Clone()
							local isSoftFoliage = string.find(string.lower(name), "flower") ~= nil
								or string.find(string.lower(name), "grass") ~= nil
							local shouldCollide = not isSoftFoliage
							if obj:IsA("Model") then
								if not building then
									local scale = rng:NextNumber(0.88, 1.12)
									pcall(function()
										obj:ScaleTo(obj:GetScale() * scale)
									end)
								end
								-- 元の垂直軸（origPivotRot）を保持したままY軸のみ回転
								local yaw = math.rad(rng:NextNumber(0, 360))
								obj:PivotTo(CFrame.new(x, 0, z) * CFrame.Angles(0, yaw, 0) * origPivotRot)
								-- 全パーツの実際の最下端Yを計測して地面上面に確実に接地（-0.25で浮き防止）
								local lowestY = computeLowestVisibleY(obj)
								obj:PivotTo(obj:GetPivot() + Vector3.new(0, (visualGroundY - 3) - lowestY, 0))
								for _, desc in ipairs(obj:GetDescendants()) do
									if desc:IsA("BasePart") then
										desc.Anchored = true
										desc.CanCollide = shouldCollide
										desc.CanQuery = shouldCollide
										desc.CanTouch = shouldCollide
									end
								end
							else
								obj.Anchored = true
								obj.CanCollide = shouldCollide
								obj.CanQuery = shouldCollide
								obj.CanTouch = shouldCollide
								local yaw = math.rad(rng:NextNumber(0, 360))
								obj.CFrame = CFrame.new(x, visualGroundY, z) * CFrame.Angles(0, yaw, 0) * origPivotRot
								local lowestY = computeLowestVisibleY(obj)
								obj.CFrame = obj.CFrame + Vector3.new(0, (visualGroundY - 3) - lowestY, 0)
							end
							tuneFoliageColor(obj, zIdx)
							obj.Parent = decoFolder
							table.insert(placed, { x = x, z = z })
							placedCounts[name] = (placedCounts[name] or 0) + 1
							zoneTotalCount[zIdx] = used + 1
							totalPlaced = totalPlaced + 1
							break
						end
					end
				end
			end
		end
	end

	-- v16: ServerStorageの木・岩・自然アセットをエリアにふさわしい種類＋エリア色に絞ってランダム配置
	-- （森林/草原＝木と岩、火山/洞窟＝岩のみ、海岸＝ヤシ/岩、砂漠＝サボテン/岩 等）
	do
		local treeTpls, rockTpls, palmTpls, cactusTpls, pineTpls = {}, {}, {}, {}, {}
		for _, tpl in ipairs(templateOrder) do
			local lower = string.lower(tpl.Name)
			if not isVolcanoRockChunk(tpl)
				and not isVolcanoAsset(tpl.Name)
				and not isHillAsset(tpl.Name)
				and not isWaterfallAsset(tpl.Name)
				and not isBuildingAsset(tpl.Name) then
				if string.find(lower, "rock") ~= nil or string.find(lower, "stone") ~= nil then
					table.insert(rockTpls, tpl)
				end
				if string.find(lower, "palm") ~= nil then
					table.insert(palmTpls, tpl)
				elseif string.find(lower, "cactus") ~= nil then
					table.insert(cactusTpls, tpl)
				elseif string.find(lower, "pine") ~= nil then
					table.insert(pineTpls, tpl)
					table.insert(treeTpls, tpl)
				elseif string.find(lower, "tree") ~= nil
					or string.find(lower, "bush") ~= nil
					or string.find(lower, "wood") ~= nil then
					table.insert(treeTpls, tpl)
				end
			end
		end
		local function mergePools(...)
			local out = {}
			for _, pool in ipairs({ ... }) do
				for _, t in ipairs(pool) do
					table.insert(out, t)
				end
			end
			return out
		end
		local zonePools = {
			[1] = { count = 6, pool = mergePools(treeTpls, rockTpls) }, -- 草原: 木と岩
			[2] = { count = 8, pool = mergePools(treeTpls, rockTpls) }, -- 森林: 木と岩を多め
			[3] = { count = 6, pool = (#palmTpls > 0) and mergePools(palmTpls, rockTpls) or rockTpls }, -- 海岸: ヤシと岩
			[4] = { count = 6, pool = (#cactusTpls > 0) and mergePools(cactusTpls, rockTpls) or rockTpls }, -- 砂漠: サボテンと岩
			[5] = { count = 6, pool = rockTpls }, -- 洞窟: 岩のみ
			[6] = { count = 6, pool = (#pineTpls > 0) and mergePools(pineTpls, rockTpls) or mergePools(treeTpls, rockTpls) }, -- 雪: 松/木と岩
			[7] = { count = 7, pool = rockTpls }, -- 火山: 岩のみ
			[8] = { count = 6, pool = mergePools(treeTpls, rockTpls) }, -- 最果て: 木と岩
		}
		local zoneRockTint = {
			[1] = Color3.fromRGB(115, 152, 86),
			[2] = Color3.fromRGB(72, 112, 66),
			[3] = Color3.fromRGB(214, 192, 146),
			[4] = Color3.fromRGB(198, 152, 98),
			[5] = Color3.fromRGB(98, 102, 114),
			[6] = Color3.fromRGB(224, 236, 248),
			[7] = Color3.fromRGB(74, 54, 48),
			[8] = Color3.fromRGB(118, 92, 168),
		}
		local function tintNatureToZone(obj, zIdx)
			local target = zoneRockTint[zIdx]
			if not target then return end
			local function applyTint(part)
				if not part:IsA("BasePart") or part.Transparency >= 0.99 then return end
				local lower = string.lower(part.Name)
				local isTrunk = string.find(lower, "trunk") ~= nil or string.find(lower, "bark") ~= nil or string.find(lower, "stem") ~= nil
				if isTrunk then return end
				part.Color = part.Color:Lerp(target, 0.55)
			end
			applyTint(obj)
			for _, desc in ipairs(obj:GetDescendants()) do
				applyTint(desc)
			end
		end
		for zIdx = 1, 8 do
			local cfg = zonePools[zIdx]
			local pool = cfg and cfg.pool
			if not pool or #pool == 0 then
				pool = (#rockTpls > 0) and rockTpls or treeTpls
			end
			local bounds = zoneBounds(zIdx)
			if bounds and pool and #pool > 0 then
				local extraAdded = 0
				for _try = 1, 180 do
					if extraAdded >= cfg.count then break end
					local x = rng:NextNumber(bounds[1], bounds[2])
					local side = rng:NextInteger(0, 1) == 0 and -1 or 1
					local z = side * rng:NextNumber(34, 98)
					if isClear(x, z, 14) then
						local tpl = pool[rng:NextInteger(1, #pool)]
						local obj = tpl:Clone()
						local origPivotRot = tpl:IsA("Model") and tpl:GetPivot().Rotation or tpl.CFrame.Rotation
						if obj:IsA("Model") then
							local scale = rng:NextNumber(0.90, 1.18)
							pcall(function() obj:ScaleTo(obj:GetScale() * scale) end)
							local yaw = math.rad(rng:NextNumber(0, 360))
							obj:PivotTo(CFrame.new(x, 0, z) * CFrame.Angles(0, yaw, 0) * origPivotRot)
							local lowestY = computeLowestVisibleY(obj)
							obj:PivotTo(obj:GetPivot() + Vector3.new(0, (visualGroundY - 3) - lowestY, 0))
							for _, desc in ipairs(obj:GetDescendants()) do
								if desc:IsA("BasePart") then
									desc.Anchored = true
									desc.CanCollide = true
									desc.CanQuery = true
									desc.CanTouch = true
								end
							end
						else
							obj.Anchored = true
							obj.CanCollide = true
							obj.CanQuery = true
							obj.CanTouch = true
							local yaw = math.rad(rng:NextNumber(0, 360))
							obj.CFrame = CFrame.new(x, visualGroundY, z) * CFrame.Angles(0, yaw, 0) * origPivotRot
							local lowestY = computeLowestVisibleY(obj)
							obj.CFrame = obj.CFrame + Vector3.new(0, (visualGroundY - 3) - lowestY, 0)
						end
						tuneFoliageColor(obj, zIdx)
						tintNatureToZone(obj, zIdx)
						obj.Parent = decoFolder
						table.insert(placed, { x = x, z = z })
						extraAdded = extraAdded + 1
						totalPlaced = totalPlaced + 1
					end
				end
			end
		end
	end

	-- 2.25. 元の円柱丘（Hill / HillRamp）が残っていた場合は完全に削除（AssetHill等は触らない）
	for _, ch in ipairs(world:GetChildren()) do
		if ch:IsA("BasePart") and (ch.Name == "Hill" or ch.Name == "HillRamp") then
			ch:Destroy()
		end
	end

	-- 2.3. 火山（Volcano）: Workspace / MojiGame / AssetLandscape に手動配置があれば自動生成をスキップする
	local placedVolcanoes = #rescuedVolcanoes
	local hasManualVolcano = (placedVolcanoes > 0)
	if not hasManualVolcano then
		for _, container in ipairs({ workspace, world }) do
			if container then
				for _, ch in ipairs(container:GetChildren()) do
					if ch ~= decoFolder and ch ~= assetsFolder
						and string.find(string.lower(ch.Name), "volcano", 1, true)
						and (ch:IsA("Model") or ch:IsA("BasePart"))
					then
						hasManualVolcano = true
						break
					end
				end
			end
			if hasManualVolcano then break end
		end
	end
	if not hasManualVolcano then
		local vTpl = templates["Volcano"] or ServerStorage:FindFirstChild("Volcano", true)
		if vTpl and (vTpl:IsA("Model") or vTpl:IsA("BasePart")) then
			local vObj = vTpl:Clone()
			local vx, vz = 1480, -108 -- 6年生（火山エリア）の北壁に自然埋め込み
			local origRot = vObj:IsA("Model") and vObj:GetPivot().Rotation or vObj.CFrame.Rotation
			if vObj:IsA("Model") then
				vObj:PivotTo(CFrame.new(vx, 0, vz) * origRot)
				local lowestY = computeLowestVisibleY(vObj)
				vObj:PivotTo(vObj:GetPivot() + Vector3.new(0, (groundTopY - 0.6) - lowestY, 0))
				for _, d in ipairs(vObj:GetDescendants()) do
					if d:IsA("BasePart") then
						d.Anchored = true
						d.CanCollide = true
					end
				end
			else
				vObj.Anchored = true
				vObj.CanCollide = true
				vObj.CFrame = CFrame.new(vx, groundTopY, vz) * origRot
				local lowestY = computeLowestVisibleY(vObj)
				vObj.CFrame = vObj.CFrame + Vector3.new(0, (groundTopY - 0.6) - lowestY, 0)
			end
			vObj.Parent = decoFolder
			placedVolcanoes = 1
			totalPlaced = totalPlaced + 1
		end
	end

	-- 2.4. 丘アセット（Hill / Hills_snow 等）は配置はそのままに、スピード感を損なわないよう高さを低く調整
	local function flattenHillHeight(obj, yRatio)
		local lowestY = computeLowestVisibleY(obj)
		local function squashPart(part)
			if not part:IsA("BasePart") then return end
			local relY = part.Position.Y - lowestY
			part.Size = Vector3.new(part.Size.X, math.max(0.6, part.Size.Y * yRatio), part.Size.Z)
			local rot = part.CFrame - part.CFrame.Position
			part.CFrame = CFrame.new(part.Position.X, lowestY + relY * yRatio, part.Position.Z) * rot
		end
		squashPart(obj)
		for _, desc in ipairs(obj:GetDescendants()) do
			squashPart(desc)
		end
	end

	local placedAssetHills = 0
	if #hillTpls > 0 then
		for zIdx = 1, 8 do
			local bounds = zoneBounds(zIdx)
			if bounds then
				local targetCount = rng:NextInteger(2, 3)
				local got = 0
				for _attempt = 1, 50 do
					if got >= targetCount then break end
					local x = rng:NextNumber(bounds[1], bounds[2])
					local side = rng:NextInteger(0, 1) == 0 and -1 or 1
					local z = side * rng:NextNumber(42, 92)
					if isClear(x, z, 26) then
						local tpl = hillTpls[rng:NextInteger(1, #hillTpls)]
						local origPivotRot = tpl:IsA("Model") and tpl:GetPivot().Rotation or tpl.CFrame.Rotation
						local obj = tpl:Clone()
						if obj:IsA("Model") then
							local scale = rng:NextNumber(0.45, 0.55)
							pcall(function()
								obj:ScaleTo(obj:GetScale() * scale)
							end)
							local yaw = math.rad(rng:NextNumber(0, 360))
							obj:PivotTo(CFrame.new(x, 0, z) * CFrame.Angles(0, yaw, 0) * origPivotRot)
							flattenHillHeight(obj, 0.52)
							local lowestY = computeLowestVisibleY(obj)
							obj:PivotTo(obj:GetPivot() + Vector3.new(0, (visualGroundY - 3) - lowestY, 0))
							for _, desc in ipairs(obj:GetDescendants()) do
								if desc:IsA("BasePart") then
									desc.Anchored = true
									desc.CanCollide = true
								end
							end
						else
							obj.Anchored = true
							obj.CanCollide = true
							obj.Size = Vector3.new(obj.Size.X * 0.5, math.max(0.6, obj.Size.Y * 0.26), obj.Size.Z * 0.5)
							obj.CFrame = CFrame.new(x, visualGroundY, z) * origPivotRot
							local lowestY = computeLowestVisibleY(obj)
							obj.CFrame = obj.CFrame + Vector3.new(0, (visualGroundY - 3) - lowestY, 0)
						end
						tintHillToZone(obj, zIdx)
						obj.Parent = decoFolder
						table.insert(placed, { x = x, z = z })
						got = got + 1
						placedAssetHills = placedAssetHills + 1
						totalPlaced = totalPlaced + 1
					end
				end
			end
		end
	end

	local function tintColorEarly(baseColor, delta)
		return Color3.new(
			math.clamp(baseColor.R + delta, 0, 1),
			math.clamp(baseColor.G + delta, 0, 1),
			math.clamp(baseColor.B + delta, 0, 1)
		)
	end

	-- 2.41. 谷（窪地）を各エリアに自然に追加（通行不能・ハマり込み防止のため段差なし・CanCollide=false）
	local placedValleys = 0
	do
		local valleyFolder = world:FindFirstChild("AssetValleys")
		if valleyFolder then valleyFolder:Destroy() end
		valleyFolder = Instance.new("Folder")
		valleyFolder.Name = "AssetValleys"
		valleyFolder.Parent = world

		local valleyStyles = {
			[1] = { floor = Color3.fromRGB(58, 92, 48),   rim = Color3.fromRGB(82, 122, 62),  fMat = Enum.Material.Mud,       rMat = Enum.Material.Grass },
			[2] = { floor = Color3.fromRGB(44, 68, 42),   rim = Color3.fromRGB(60, 92, 52),   fMat = Enum.Material.Mud,       rMat = Enum.Material.LeafyGrass },
			[3] = { floor = Color3.fromRGB(168, 152, 114),rim = Color3.fromRGB(204, 186, 138),fMat = Enum.Material.Sand,      rMat = Enum.Material.Sandstone },
			[4] = { floor = Color3.fromRGB(148, 108, 68), rim = Color3.fromRGB(186, 140, 88), fMat = Enum.Material.Sandstone, rMat = Enum.Material.Sand },
			[5] = { floor = Color3.fromRGB(48, 50, 58),   rim = Color3.fromRGB(82, 84, 94),   fMat = Enum.Material.Slate,     rMat = Enum.Material.Rock },
			[6] = { floor = Color3.fromRGB(178, 202, 224),rim = Color3.fromRGB(220, 232, 244),fMat = Enum.Material.Ice,       rMat = Enum.Material.Snow },
			[7] = { floor = Color3.fromRGB(42, 30, 28),   rim = Color3.fromRGB(72, 50, 44),   fMat = Enum.Material.Basalt,    rMat = Enum.Material.Rock },
			[8] = { floor = Color3.fromRGB(52, 42, 86),   rim = Color3.fromRGB(88, 72, 132),  fMat = Enum.Material.Slate,     rMat = Enum.Material.Basalt },
		}

		for zIdx = 1, 8 do
			local bounds = zoneBounds(zIdx)
			local st = valleyStyles[zIdx] or valleyStyles[1]
			if bounds then
				local targetValleys = rng:NextInteger(3, 4)
				local got = 0
				for _attempt = 1, 55 do
					if got >= targetValleys then break end
					local vx = rng:NextNumber(bounds[1] + 8, bounds[2] - 8)
					local side = rng:NextInteger(0, 1) == 0 and -1 or 1
					local vz = side * rng:NextNumber(42, 88)
					if isClear(vx, vz, 26) then
						local rx = rng:NextNumber(20, 30)
						local rz = rng:NextNumber(16, 22)
						local yaw = rng:NextNumber(0, math.pi * 2)
						-- すり鉢状の谷（外側がやや高く、内側に向けて段階的に下がる）
						local rimRing = Instance.new("Part")
						rimRing.Name = "ValleyOuterStep_" .. zIdx .. "_" .. (got + 1)
						rimRing.Shape = Enum.PartType.Cylinder
						rimRing.Size = Vector3.new(0.45, rz * 1.15, rx * 1.15)
						rimRing.Material = st.rMat
						rimRing.Color = tintColorEarly(st.rim, -0.02)
						rimRing.Anchored = true
						rimRing.CanCollide = false
						rimRing.CanTouch = false
						rimRing.CanQuery = false
						rimRing.CFrame = CFrame.new(vx, 0.22, vz) * CFrame.Angles(0, yaw, math.rad(90))
						rimRing.Parent = valleyFolder

						local midRing = Instance.new("Part")
						midRing.Name = "ValleyMidStep_" .. zIdx .. "_" .. (got + 1)
						midRing.Shape = Enum.PartType.Cylinder
						midRing.Size = Vector3.new(0.32, rz * 0.88, rx * 0.88)
						midRing.Material = st.fMat
						midRing.Color = tintColorEarly(st.floor, 0.04)
						midRing.Anchored = true
						midRing.CanCollide = false
						midRing.CanTouch = false
						midRing.CanQuery = false
						midRing.CFrame = CFrame.new(vx, 0.34, vz) * CFrame.Angles(0, yaw, math.rad(90))
						midRing.Parent = valleyFolder

						local basin = Instance.new("Part")
						basin.Name = "ValleyBasin_" .. zIdx .. "_" .. (got + 1)
						basin.Shape = Enum.PartType.Cylinder
						basin.Size = Vector3.new(0.18, rz * 0.62, rx * 0.62)
						basin.Material = st.fMat
						basin.Color = tintColorEarly(st.floor, -0.06)
						basin.Anchored = true
						basin.CanCollide = false
						basin.CanTouch = false
						basin.CanQuery = false
						basin.CFrame = CFrame.new(vx, 0.40, vz) * CFrame.Angles(0, yaw, math.rad(90))
						basin.Parent = valleyFolder
						V12.VALLEY_ZONES = V12.VALLEY_ZONES or {}
						table.insert(V12.VALLEY_ZONES, { x = vx, z = vz, rx = rx * 0.58, rz = rz * 0.58, zoneIndex = zIdx })

						-- 窪地の外周になだらかな高低差を作る土手（通り抜け可能でハマらない）
						for k = 1, 8 do
							local ang = yaw + (k - 1) * (math.pi * 2 / 8) + rng:NextNumber(-0.14, 0.14)
							local ox = math.cos(ang) * (rx * 0.56)
							local oz = math.sin(ang) * (rz * 0.56)
							local rim = Instance.new("Part")
							rim.Name = "ValleyRim"
							rim.Shape = Enum.PartType.Ball
							local rw = rng:NextNumber(10, 16)
							local rh = rng:NextNumber(2.8, 4.4)
							local rd = rng:NextNumber(7, 12)
							rim.Size = Vector3.new(rw, rh, rd)
							rim.Material = st.rMat
							rim.Color = tintColorEarly(st.rim, rng:NextNumber(-0.05, 0.05))
							rim.Anchored = true
							rim.CanCollide = false
							rim.CanTouch = false
							rim.CanQuery = false
							rim.CFrame = CFrame.new(vx + ox, rh * 0.18, vz + oz) * CFrame.Angles(0, ang, 0)
							rim.Parent = valleyFolder
						end

						table.insert(placed, { x = vx, z = vz })
						got = got + 1
						placedValleys = placedValleys + 1
					end
				end
			end
		end
	end

	-- 2.42. Sketchfab_model の塊は残さず、中の個別 MeshPart（SurfaceAppearance付き）だけを抜き出して分散配置
	local placedVolcanoRocks = 0
	do
		for _, ch in ipairs(decoFolder:GetChildren()) do
			local lower = string.lower(ch.Name)
			if string.find(lower, "sketchfab_model", 1, true) or string.find(lower, "desert_rock", 1, true) then
				collectRockMeshesFrom(ch)
				ch:Destroy()
			end
		end
		for _, ch in ipairs(workspace:GetChildren()) do
			local lower = string.lower(ch.Name)
			if string.find(lower, "sketchfab_model", 1, true) or string.find(lower, "desert_rock", 1, true) then
				collectRockMeshesFrom(ch)
				ch:Destroy()
			end
		end
		for _, tpl in ipairs(templateOrder) do
			if isVolcanoRockChunk(tpl) then
				collectRockMeshesFrom(tpl)
			end
		end
		if #extractedRockMeshes > 0 then
			local rockZones = { 7, 4 }
			local targetRocks = math.min(18, #extractedRockMeshes)
			for rIdx = 1, targetRocks do
				local rockPart = extractedRockMeshes[rIdx]
				local zIdx = rockZones[((rIdx - 1) % #rockZones) + 1]
				local bounds = zoneBounds(zIdx)
				if bounds then
					for _attempt = 1, 40 do
						local x = rng:NextNumber(bounds[1], bounds[2])
						local side = rng:NextInteger(0, 1) == 0 and -1 or 1
						local z = side * rng:NextNumber(40, 96)
						if isClear(x, z, 18) then
							local yaw = math.rad(rng:NextNumber(0, 360))
							local scale = rng:NextNumber(0.75, 1.15)
							rockPart.Size = rockPart.Size * scale
							rockPart.Anchored = true
							rockPart.CanCollide = true
							rockPart.CanQuery = true
							rockPart.CanTouch = true
							rockPart.CFrame = CFrame.new(x, visualGroundY, z) * CFrame.Angles(0, yaw, 0)
							local lowestY = computeLowestVisibleY(rockPart)
							rockPart.CFrame = rockPart.CFrame + Vector3.new(0, (visualGroundY - 3) - lowestY, 0)
							rockPart.Parent = decoFolder
							table.insert(placed, { x = x, z = z })
							placedVolcanoRocks = placedVolcanoRocks + 1
							totalPlaced = totalPlaced + 1
							break
						end
					end
				end
			end
			for rIdx = targetRocks + 1, #extractedRockMeshes do
				extractedRockMeshes[rIdx]:Destroy()
			end
		end
	end

	-- 2.45. 洞窟エリアの rocks_cave を個別パーツとして壁際・空きスペースに分散配置
	local placedCaveRocks = 0
	if #caveRockTpls > 0 then
		local caveParts = {}
		for _, tpl in ipairs(caveRockTpls) do
			if tpl:IsA("Model") then
				local subFound = false
				for _, ch in ipairs(tpl:GetChildren()) do
					if ch:IsA("Model") or ch:IsA("BasePart") then
						table.insert(caveParts, ch)
						subFound = true
					end
				end
				if not subFound then
					table.insert(caveParts, tpl)
				end
			else
				table.insert(caveParts, tpl)
			end
		end
		local cBounds = zoneBounds(5)
		if cBounds and #caveParts > 0 then
			local targetCaveRocks = math.min(8, math.max(5, #caveParts))
			for _k = 1, targetCaveRocks do
				local tpl = caveParts[rng:NextInteger(1, #caveParts)]
				for _attempt = 1, 40 do
					local x = rng:NextNumber(cBounds[1], cBounds[2])
					local side = rng:NextInteger(0, 1) == 0 and -1 or 1
					local z = side * rng:NextNumber(52, 99)
					if isClear(x, z, 18) then
						local origPivotRot = tpl:IsA("Model") and tpl:GetPivot().Rotation or tpl.CFrame.Rotation
						local obj = tpl:Clone()
						if obj:IsA("Model") then
							local scale = rng:NextNumber(0.72, 1.08)
							pcall(function()
								obj:ScaleTo(obj:GetScale() * scale)
							end)
							local yaw = math.rad(rng:NextNumber(0, 360))
							obj:PivotTo(CFrame.new(x, 0, z) * CFrame.Angles(0, yaw, 0) * origPivotRot)
							local lowestY = computeLowestVisibleY(obj)
							obj:PivotTo(obj:GetPivot() + Vector3.new(0, (groundTopY - 0.25) - lowestY, 0))
							for _, desc in ipairs(obj:GetDescendants()) do
								if desc:IsA("BasePart") then
									desc.Anchored = true
									desc.CanCollide = true
									desc.CanQuery = true
									desc.CanTouch = true
								end
							end
						else
							obj.Anchored = true
							obj.CanCollide = true
							obj.CanQuery = true
							obj.CanTouch = true
							obj.CFrame = CFrame.new(x, visualGroundY, z) * CFrame.Angles(0, math.rad(rng:NextNumber(0, 360)), 0) * origPivotRot
							local lowestY = computeLowestVisibleY(obj)
							obj.CFrame = obj.CFrame + Vector3.new(0, (visualGroundY - 3) - lowestY, 0)
						end
						obj.Parent = decoFolder
						table.insert(placed, { x = x, z = z })
						placedCaveRocks = placedCaveRocks + 1
						totalPlaced = totalPlaced + 1
						break
					end
				end
			end
		end
	end

	-- 2.48. Water Fall（滝）: Workspace / MojiGame 内に手動配置があれば自動生成をスキップする
	local placedWaterfall = 0
	local hasManualWaterfall = false
	for _, container in ipairs({ workspace, world }) do
		if container then
			for _, ch in ipairs(container:GetChildren()) do
				if ch ~= decoFolder and ch ~= assetsFolder then
					local lower = string.lower(ch.Name)
					if (string.find(lower, "water fall", 1, true) or string.find(lower, "waterfall", 1, true))
						and (ch:IsA("Model") or ch:IsA("BasePart"))
					then
						hasManualWaterfall = true
						break
					end
				end
			end
		end
		if hasManualWaterfall then break end
	end
	if not hasManualWaterfall and #waterfallTpls > 0 then
		local tpl = waterfallTpls[1]
		local origPivotRot = tpl:IsA("Model") and tpl:GetPivot().Rotation or tpl.CFrame.Rotation
		local obj = tpl:Clone()
		local wx, wz = 304, -101
		if obj:IsA("Model") then
			local scale = 0.85
			pcall(function()
				obj:ScaleTo(obj:GetScale() * scale)
			end)
			obj:PivotTo(CFrame.new(wx, 0, wz) * origPivotRot)
			local lowestY = computeLowestVisibleY(obj)
			obj:PivotTo(obj:GetPivot() + Vector3.new(0, (groundTopY - 0.2) - lowestY, 0))
			for _, desc in ipairs(obj:GetDescendants()) do
				if desc:IsA("BasePart") then
					desc.Anchored = true
					desc.CanCollide = false
				end
			end
		else
			obj.Anchored = true
			obj.CanCollide = false
			obj.CFrame = CFrame.new(wx, groundTopY, wz) * origPivotRot
			local lowestY = computeLowestVisibleY(obj)
			obj.CFrame = obj.CFrame + Vector3.new(0, (groundTopY - 0.2) - lowestY, 0)
		end
		obj.Parent = decoFolder
		table.insert(placed, { x = wx, z = wz })
		placedWaterfall = 1
		totalPlaced = totalPlaced + 1
	end

	if placedVolcanoes > 0 or placedAssetHills > 0 or placedCaveRocks > 0 or placedWaterfall > 0 then
		print("[文字を盗め v14_asset] 火山=" .. placedVolcanoes
			.. " / 丘アセット=" .. placedAssetHills
			.. " / 洞窟岩分散=" .. placedCaveRocks
			.. " / 滝移動=" .. placedWaterfall)
	end

	-- 2.5. 元の ImportedAssets の木の跡地（7か所）に、エリアに合う追加アセットの木を補完配置
	local function pickReplacementTemplate(zIdx)
		local candidates = {}
		local fallback = {}
		for _, tpl in ipairs(templateOrder) do
			if not isBuildingAsset(tpl.Name) then
				local lower = string.lower(tpl.Name)
				local looksTree = string.find(lower, "tree") ~= nil
					or string.find(lower, "pine") ~= nil
					or string.find(lower, "palm") ~= nil
					or string.find(lower, "forest") ~= nil
					or string.find(lower, "wood") ~= nil
					or string.find(lower, "cactus") ~= nil
				if looksTree then
					table.insert(fallback, tpl)
					local zList = targetZonesForAsset(tpl)
					for _, tz in ipairs(zList) do
						if tz == zIdx then
							table.insert(candidates, tpl)
							break
						end
					end
				end
			end
		end
		if #candidates > 0 then
			return candidates[rng:NextInteger(1, #candidates)]
		elseif #fallback > 0 then
			return fallback[rng:NextInteger(1, #fallback)]
		elseif #templateOrder > 0 then
			return templateOrder[rng:NextInteger(1, #templateOrder)]
		end
		return nil
	end

	local function zoneIndexAtX(x)
		if x < 242 then return 1
		elseif x < 467 then return 2
		elseif x < 692 then return 3
		elseif x < 917 then return 4
		elseif x < 1142 then return 5
		elseif x < 1367 then return 6
		elseif x < 1592 then return 7
		else return 8
		end
	end

	local replacedOldTrees = 0
	for _, spot in ipairs(OLD_IMPORTED_TREE_SPOTS) do
		local sx, sz = spot[1], spot[2]
		if isClear(sx, sz, 18) then
			local zIdx = zoneIndexAtX(sx)
			local tpl = pickReplacementTemplate(zIdx)
			if tpl then
				local origPivotRot = tpl:IsA("Model") and tpl:GetPivot().Rotation or tpl.CFrame.Rotation
				local obj = tpl:Clone()
				if obj:IsA("Model") then
					local scale = rng:NextNumber(0.92, 1.12)
					pcall(function()
						obj:ScaleTo(obj:GetScale() * scale)
					end)
					local yaw = math.rad(rng:NextNumber(0, 360))
					obj:PivotTo(CFrame.new(sx, 0, sz) * CFrame.Angles(0, yaw, 0) * origPivotRot)
					local lowestY = computeLowestVisibleY(obj)
					obj:PivotTo(obj:GetPivot() + Vector3.new(0, (groundTopY - 0.2) - lowestY, 0))
					for _, desc in ipairs(obj:GetDescendants()) do
						if desc:IsA("BasePart") then
							desc.Anchored = true
							desc.CanCollide = true
							desc.CanQuery = true
							desc.CanTouch = true
						end
					end
				else
					obj.Anchored = true
					obj.CanCollide = true
					obj.CanQuery = true
					obj.CanTouch = true
					local yaw = math.rad(rng:NextNumber(0, 360))
					obj.CFrame = CFrame.new(sx, visualGroundY, sz) * CFrame.Angles(0, yaw, 0) * origPivotRot
					local lowestY = computeLowestVisibleY(obj)
					obj.CFrame = obj.CFrame + Vector3.new(0, (visualGroundY - 3) - lowestY, 0)
				end
				tuneFoliageColor(obj, zIdx)
				obj.Parent = decoFolder
				table.insert(placed, { x = sx, z = sz })
				replacedOldTrees = replacedOldTrees + 1
				totalPlaced = totalPlaced + 1
			end
		end
	end

	-- 3. 地面の質感（Material）設定・エリア境界の継ぎ目ぼかし・岩積み/崖風の外周壁
	-- ※FallbackGround の位置・サイズ・当たり判定やスポーン高さは一切変更しない
	local zoneGroundMaterials = {
		[1] = { primary = Enum.Material.Grass,     secondary = Enum.Material.LeafyGrass, color = Color3.fromRGB(92, 130, 74),   accent = Color3.fromRGB(70, 112, 58) },
		[2] = { primary = Enum.Material.LeafyGrass,secondary = Enum.Material.Mud,        color = Color3.fromRGB(64, 98, 62),    accent = Color3.fromRGB(82, 64, 48) },
		[3] = { primary = Enum.Material.Sand,      secondary = Enum.Material.Sandstone,  color = Color3.fromRGB(205, 188, 145), accent = Color3.fromRGB(178, 158, 118) },
		[4] = { primary = Enum.Material.Sandstone, secondary = Enum.Material.Sand,       color = Color3.fromRGB(190, 145, 92),  accent = Color3.fromRGB(164, 118, 72) },
		[5] = { primary = Enum.Material.Slate,     secondary = Enum.Material.Rock,       color = Color3.fromRGB(72, 74, 82),    accent = Color3.fromRGB(96, 98, 108) },
		[6] = { primary = Enum.Material.Snow,      secondary = Enum.Material.Ice,        color = Color3.fromRGB(218, 228, 240), accent = Color3.fromRGB(165, 212, 238) },
		[7] = { primary = Enum.Material.Basalt,    secondary = Enum.Material.CrackedLava,color = Color3.fromRGB(58, 44, 42),    accent = Color3.fromRGB(190, 72, 32) },
		[8] = { primary = Enum.Material.Slate,     secondary = Enum.Material.Basalt,     color = Color3.fromRGB(78, 62, 118),   accent = Color3.fromRGB(128, 105, 215) },
	}

	local function zoneAtX(x)
		if x < 242 then return 1
		elseif x < 467 then return 2
		elseif x < 692 then return 3
		elseif x < 917 then return 4
		elseif x < 1142 then return 5
		elseif x < 1367 then return 6
		elseif x < 1592 then return 7
		else return 8
		end
	end

	-- 3a. 各エリア地面（Ground）に標準Materialを適用（SmoothPlastic / Stud感を解消）
	local updatedGrounds = 0
	for _, ch in ipairs(world:GetChildren()) do
		if ch:IsA("BasePart") and ch.Name == "Ground" then
			local zIdx = zoneAtX(ch.Position.X)
			local zm = zoneGroundMaterials[zIdx]
			if zm then
				ch.MaterialVariant = ""
				ch.Material = zm.primary
				updatedGrounds = updatedGrounds + 1
			end
		end
	end

	-- 3b. エリア同士の境界線（直線）を岩・土塊・低木・丸太で自然にぼかす
	local seamFolder = world:FindFirstChild("ZoneSeamBlend")
	if seamFolder then
		seamFolder:Destroy()
	end
	seamFolder = Instance.new("Folder")
	seamFolder.Name = "ZoneSeamBlend"
	seamFolder.Parent = world

	local function tintColor(baseColor, delta)
		return Color3.new(
			math.clamp(baseColor.R + delta, 0, 1),
			math.clamp(baseColor.G + delta, 0, 1),
			math.clamp(baseColor.B + delta, 0, 1)
		)
	end

	local function isSeamSafe(x, z)
		-- 通路・安全地帯・鳥居・巣の邪魔にならない端・周囲のみ
		if x < 20 or math.abs(z) < 30 or math.abs(z) > 104 then
			return false
		end
		for _, nest in ipairs(nests or {}) do
			local pos = nest.def and nest.def.position
			if pos then
				local dx, dz = x - pos.X, z - pos.Z
				if dx * dx + dz * dz < 16 ^ 2 then
					return false
				end
			end
		end
		for _, gate in ipairs(GATES) do
			if math.abs(x - gate.x) < 12 and math.abs(z) < 34 then
				return false
			end
		end
		return true
	end

	local seamCount = 0
	local seamXs = { 242, 467, 692, 917, 1142, 1367, 1592 }
	for i, bx in ipairs(seamXs) do
		local leftStyle = zoneGroundMaterials[i]
		local rightStyle = zoneGroundMaterials[i + 1]
		for _, side in ipairs({ -1, 1 }) do
			-- 各境界の南北サイドに10個ずつ自然に散らす
			for _k = 1, 10 do
				local sx = bx + rng:NextNumber(-8, 8)
				local sz = side * rng:NextNumber(32, 102)
				if isSeamSafe(sx, sz) then
					local useRight = rng:NextNumber() > 0.5
					local st = useRight and rightStyle or leftStyle
					local kind = rng:NextInteger(1, 4)
					local p = Instance.new("Part")
					p.Anchored = true
					p.CanCollide = false
					p.CanTouch = false
					p.CanQuery = false
					p.TopSurface = Enum.SurfaceType.Smooth
					p.BottomSurface = Enum.SurfaceType.Smooth

					if kind == 1 then
						-- 不要装飾のため一時停止（v14_asset: SeamRock）
						p:Destroy()
						p = nil
					elseif kind == 2 then
						-- 土塊・地形の段差クッション
						p.Name = "SeamMound"
						local w = rng:NextNumber(9, 17)
						local h = rng:NextNumber(1.0, 2.4)
						local d = rng:NextNumber(7, 13)
						p.Shape = Enum.PartType.Ball
						p.Size = Vector3.new(w, h, d)
						p.Material = st.secondary
						p.Color = tintColor(st.color, rng:NextNumber(-0.06, 0.06))
						p.CFrame = CFrame.new(sx, h * 0.06, sz)
							* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
					elseif kind == 3 then
						-- 低木または結晶アクセント（エリアに合わせる）
						if i == 7 then
							p.Name = "SeamCrystal"
							local h = rng:NextNumber(3.0, 6.0)
							p.Size = Vector3.new(rng:NextNumber(1.2, 2.4), h, rng:NextNumber(1.2, 2.4))
							p.Material = (rng:NextNumber() > 0.5) and Enum.Material.Neon or Enum.Material.ForceField
							p.Transparency = (p.Material == Enum.Material.ForceField) and 0.25 or 0.15
							p.Color = st.accent
							p.CFrame = CFrame.new(sx, h * 0.35, sz)
								* CFrame.Angles(rng:NextNumber(-0.22, 0.22), rng:NextNumber(0, math.pi * 2), rng:NextNumber(-0.22, 0.22))
						elseif i <= 2 then
							-- 不要装飾のため一時停止（v14_asset: SeamShrub）
							p:Destroy()
							p = nil
						else
							-- 不要装飾のため一時停止（v14_asset: SeamSlab）
							p:Destroy()
							p = nil
						end
					else
						-- 丸太（草原〜森林）または溶岩/氷アクセント（奥のエリア）
						if i <= 2 then
							p.Name = "SeamLog"
							p.Shape = Enum.PartType.Cylinder
							local len = rng:NextNumber(6, 11)
							local dia = rng:NextNumber(1.6, 2.6)
							p.Size = Vector3.new(len, dia, dia)
							p.Material = Enum.Material.Wood
							p.Color = tintColor(Color3.fromRGB(108, 76, 48), rng:NextNumber(-0.08, 0.08))
							p.CFrame = CFrame.new(sx, dia * 0.34, sz)
								* CFrame.Angles(0, rng:NextNumber(0, math.pi), math.rad(rng:NextNumber(-6, 6)))
						else
							p.Name = "SeamAccentRock"
							local h = rng:NextNumber(2.0, 4.4)
							p.Size = Vector3.new(rng:NextNumber(4, 7), h, rng:NextNumber(4, 7))
							p.Material = (i == 5 and Enum.Material.Ice) or (i == 6 and Enum.Material.CrackedLava) or st.secondary
							p.Color = tintColor(st.accent, rng:NextNumber(-0.06, 0.06))
							p.CFrame = CFrame.new(sx, h * 0.25, sz)
								* CFrame.Angles(rng:NextNumber(-0.16, 0.16), rng:NextNumber(0, math.pi * 2), rng:NextNumber(-0.16, 0.16))
						end
					end

					if p then
						p.Parent = seamFolder
						seamCount = seamCount + 1
					end
				end
			end
		end
	end

	-- 3c. 外周の壁を「単色の板」から「岩積み・崖」風にする
	-- （見えない当たり判定壁で隙間抜けを完全に防ぎつつ、手前に岩・崖ブロックをランダム積層）
	local wallFolder = world:FindFirstChild("PerimeterWalls")
	if wallFolder then
		wallFolder:Destroy()
	end
	wallFolder = Instance.new("Folder")
	wallFolder.Name = "PerimeterWalls"
	wallFolder.Parent = world

	local WALL_H = 42
	local WALL_T = 6
	local function makeBarrier(name, size, pos)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Position = pos
		p.Anchored = true
		p.CanCollide = true
		p.Transparency = 1
		p.Parent = wallFolder
		return p
	end

	local function buildCliffRowX(prefix, x0, x1, zEdge, inwardSign, st)
		local cursor = x0
		local segIdx = 0
		while cursor < x1 do
			segIdx = segIdx + 1
			local w = math.min(rng:NextNumber(14, 26), x1 - cursor)
			if x1 - (cursor + w) < 8 then
				w = x1 - cursor
			end
			local cx = cursor + w * 0.5
			local h = rng:NextNumber(30, 50)
			local d = rng:NextNumber(10, 18)
			local mat = (rng:NextNumber() > 0.32) and st.primary or st.secondary
			local baseCol = (rng:NextNumber() > 0.35) and st.color or st.accent

			local rock = Instance.new("Part")
			rock.Name = prefix .. "_Cliff_" .. segIdx
			rock.Size = Vector3.new(w * rng:NextNumber(1.06, 1.24), h, d)
			rock.Anchored = true
			rock.CanCollide = true
			rock.Material = mat
			rock.Color = tintColor(baseCol, rng:NextNumber(-0.08, 0.08))
			rock.TopSurface = Enum.SurfaceType.Smooth
			rock.BottomSurface = Enum.SurfaceType.Smooth
			local zPos = zEdge + (-inwardSign) * (d * 0.38 + rng:NextNumber(-1.5, 2.0))
			rock.CFrame = CFrame.new(cx, groundTopY + h * 0.44, zPos)
				* CFrame.Angles(rng:NextNumber(-0.06, 0.06), rng:NextNumber(-0.14, 0.14), rng:NextNumber(-0.05, 0.05))
			rock.Parent = wallFolder

			-- 手前の低い岩段（段差をつけて崖らしさを強調）
			if rng:NextNumber() > 0.25 then
				local lh = rng:NextNumber(9, 20)
				local lw = rng:NextNumber(8, 16)
				local ld = rng:NextNumber(6, 11)
				local ledge = Instance.new("Part")
				ledge.Name = prefix .. "_Ledge_" .. segIdx
				ledge.Size = Vector3.new(lw, lh, ld)
				ledge.Anchored = true
				ledge.CanCollide = true
				ledge.Material = (rng:NextNumber() > 0.5) and st.secondary or st.primary
				ledge.Color = tintColor(st.color, rng:NextNumber(-0.09, 0.07))
				ledge.CFrame = CFrame.new(cx + rng:NextNumber(-4, 4), groundTopY + lh * 0.42, zEdge + inwardSign * rng:NextNumber(0.5, 3.0))
					* CFrame.Angles(rng:NextNumber(-0.08, 0.08), rng:NextNumber(-0.22, 0.22), rng:NextNumber(-0.06, 0.06))
				ledge.Parent = wallFolder
			end

			cursor = cursor + w
		end
	end

	local function buildCliffRowZ(prefix, z0, z1, xEdge, inwardSign, st)
		local cursor = z0
		local segIdx = 0
		while cursor < z1 do
			segIdx = segIdx + 1
			local w = math.min(rng:NextNumber(14, 24), z1 - cursor)
			if z1 - (cursor + w) < 8 then
				w = z1 - cursor
			end
			local cz = cursor + w * 0.5
			local h = rng:NextNumber(32, 52)
			local d = rng:NextNumber(10, 18)
			local mat = (rng:NextNumber() > 0.35) and st.primary or st.secondary
			local baseCol = (rng:NextNumber() > 0.35) and st.color or st.accent

			local rock = Instance.new("Part")
			rock.Name = prefix .. "_Cliff_" .. segIdx
			rock.Size = Vector3.new(d, h, w * rng:NextNumber(1.06, 1.24))
			rock.Anchored = true
			rock.CanCollide = true
			rock.Material = mat
			rock.Color = tintColor(baseCol, rng:NextNumber(-0.08, 0.08))
			local xPos = xEdge + (-inwardSign) * (d * 0.38 + rng:NextNumber(-1.5, 2.0))
			rock.CFrame = CFrame.new(xPos, groundTopY + h * 0.44, cz)
				* CFrame.Angles(rng:NextNumber(-0.05, 0.05), rng:NextNumber(-0.14, 0.14), rng:NextNumber(-0.06, 0.06))
			rock.Parent = wallFolder
			cursor = cursor + w
		end
	end

	local zoneWallStyles = {
		{ idx = 1, x0 = -80,  x1 = 242,  name = "Wall_Grassland" },
		{ idx = 2, x0 = 242,  x1 = 467,  name = "Wall_Forest" },
		{ idx = 3, x0 = 467,  x1 = 692,  name = "Wall_Beach" },
		{ idx = 4, x0 = 692,  x1 = 917,  name = "Wall_Desert" },
		{ idx = 5, x0 = 917,  x1 = 1142, name = "Wall_Cave" },
		{ idx = 6, x0 = 1142, x1 = 1367, name = "Wall_Snow" },
		{ idx = 7, x0 = 1367, x1 = 1592, name = "Wall_Volcano" },
		{ idx = 8, x0 = 1592, x1 = 1855, name = "Wall_Mystic" },
	}
	for _, entry in ipairs(zoneWallStyles) do
		local st = zoneGroundMaterials[entry.idx]
		-- 草原は岩・崖寄りの質感を混ぜる
		if entry.idx == 1 then
			st = { primary = Enum.Material.Rock, secondary = Enum.Material.Grass, color = st.color, accent = Color3.fromRGB(108, 108, 98) }
		elseif entry.idx == 2 then
			st = { primary = Enum.Material.Rock, secondary = Enum.Material.LeafyGrass, color = st.color, accent = Color3.fromRGB(88, 92, 82) }
		end
		local segX0 = entry.x0
		local segX1 = entry.x1
		local w = segX1 - segX0
		local cx = (segX0 + segX1) * 0.5
		-- 抜け防止の見えない当たり判定壁（Z=-110..+110。連絡口のみ開口）
		if entry.idx == 4 then
			-- 3年生エリア（x=692..917）南側（Z=-110）のアルファベット連絡口（785..825）を開口
			makeBarrier(entry.name .. "_Barrier_NL", Vector3.new(785 - segX0, WALL_H, WALL_T), Vector3.new((segX0 + 785) * 0.5, groundTopY + WALL_H * 0.5, -110 - WALL_T * 0.5))
			makeBarrier(entry.name .. "_Barrier_NR", Vector3.new(segX1 - 825, WALL_H, WALL_T), Vector3.new((825 + segX1) * 0.5, groundTopY + WALL_H * 0.5, -110 - WALL_T * 0.5))
			makeBarrier(entry.name .. "_Barrier_S", Vector3.new(w, WALL_H, WALL_T), Vector3.new(cx, groundTopY + WALL_H * 0.5,  110 + WALL_T * 0.5))
			buildCliffRowX(entry.name .. "_NL", segX0, 783, -110,  1, st)
			buildCliffRowX(entry.name .. "_NR", 827, segX1, -110,  1, st)
			buildCliffRowX(entry.name .. "_S", segX0, segX1,  110, -1, st)
		elseif entry.idx == 5 then
			-- 4年生エリア（x=917..1142）北側（Z=+110）のカタカナ連絡口（1010..1050）を開口
			makeBarrier(entry.name .. "_Barrier_N", Vector3.new(w, WALL_H, WALL_T), Vector3.new(cx, groundTopY + WALL_H * 0.5, -110 - WALL_T * 0.5))
			makeBarrier(entry.name .. "_Barrier_SL", Vector3.new(1010 - segX0, WALL_H, WALL_T), Vector3.new((segX0 + 1010) * 0.5, groundTopY + WALL_H * 0.5,  110 + WALL_T * 0.5))
			makeBarrier(entry.name .. "_Barrier_SR", Vector3.new(segX1 - 1050, WALL_H, WALL_T), Vector3.new((1050 + segX1) * 0.5, groundTopY + WALL_H * 0.5,  110 + WALL_T * 0.5))
			buildCliffRowX(entry.name .. "_N", segX0, segX1, -110,  1, st)
			buildCliffRowX(entry.name .. "_SL", segX0, 1008,  110, -1, st)
			buildCliffRowX(entry.name .. "_SR", 1052, segX1,  110, -1, st)
		else
			makeBarrier(entry.name .. "_Barrier_N", Vector3.new(w, WALL_H, WALL_T), Vector3.new(cx, groundTopY + WALL_H * 0.5, -110 - WALL_T * 0.5))
			makeBarrier(entry.name .. "_Barrier_S", Vector3.new(w, WALL_H, WALL_T), Vector3.new(cx, groundTopY + WALL_H * 0.5,  110 + WALL_T * 0.5))
			buildCliffRowX(entry.name .. "_N", segX0, segX1, -110,  1, st)
			buildCliffRowX(entry.name .. "_S", segX0, segX1,  110, -1, st)
		end
	end
	makeBarrier("Wall_West_Barrier", Vector3.new(WALL_T, WALL_H + 4, 220 + WALL_T * 2), Vector3.new(-80 - WALL_T * 0.5, groundTopY + (WALL_H + 4) * 0.5, 0))
	makeBarrier("Wall_East_Barrier", Vector3.new(WALL_T, WALL_H + 4, 220 + WALL_T * 2), Vector3.new(1855 + WALL_T * 0.5, groundTopY + (WALL_H + 4) * 0.5, 0))
	buildCliffRowZ("Wall_West", -114, 114, -80,  1, { primary = Enum.Material.Rock, secondary = Enum.Material.Grass, color = Color3.fromRGB(92, 130, 74), accent = Color3.fromRGB(108, 108, 98) })
	buildCliffRowZ("Wall_East", -114, 114, 1855, -1, zoneGroundMaterials[8])

	-- 3d. カタカナ・アルファベットエリアの地面質感・岩積み外周壁・境界ぼかし・アセット配置
	local alphaStyle = { primary = Enum.Material.Rock, secondary = Enum.Material.Grass, color = Color3.fromRGB(86, 126, 72), accent = Color3.fromRGB(106, 108, 98) }
	local alphaDeepStyle = { primary = Enum.Material.Slate, secondary = Enum.Material.Basalt, color = Color3.fromRGB(84, 78, 122), accent = Color3.fromRGB(112, 102, 168) }
	local kataStyle = { primary = Enum.Material.Rock, secondary = Enum.Material.LeafyGrass, color = Color3.fromRGB(74, 112, 66), accent = Color3.fromRGB(98, 96, 88) }

	-- 地面 Material の統一
	local ag = world:FindFirstChild("AlphabetGround")
	if ag and ag:IsA("BasePart") then ag.MaterialVariant = ""; ag.Material = Enum.Material.Grass; ag.Color = Color3.fromRGB(96, 138, 76) end
	local adg = world:FindFirstChild("AlphabetDeepGround")
	if adg and adg:IsA("BasePart") then adg.MaterialVariant = ""; adg.Material = Enum.Material.Slate; adg.Color = Color3.fromRGB(92, 86, 132) end
	local ap = world:FindFirstChild("AlphabetPath")
	if ap and ap:IsA("BasePart") then ap.MaterialVariant = ""; ap.Material = Enum.Material.Cobblestone; ap.Color = Color3.fromRGB(172, 160, 136) end
	local kg = world:FindFirstChild("KatakanaGround")
	if kg and kg:IsA("BasePart") then kg.MaterialVariant = ""; kg.Material = Enum.Material.LeafyGrass; kg.Color = Color3.fromRGB(78, 122, 68) end
	local kp = world:FindFirstChild("KatakanaPath")
	if kp and kp:IsA("BasePart") then kp.MaterialVariant = ""; kp.Material = Enum.Material.Cobblestone; kp.Color = Color3.fromRGB(172, 160, 136) end

	-- Alphabet 外周壁（X=695..915, Z=-455..-125。入口 X=785..825 は開口）
	makeBarrier("Alpha_Barrier_W", Vector3.new(WALL_T, WALL_H, 330 + WALL_T * 2), Vector3.new(695 - WALL_T * 0.5, groundTopY + WALL_H * 0.5, -290))
	makeBarrier("Alpha_Barrier_E", Vector3.new(WALL_T, WALL_H, 330 + WALL_T * 2), Vector3.new(915 + WALL_T * 0.5, groundTopY + WALL_H * 0.5, -290))
	makeBarrier("Alpha_Barrier_S", Vector3.new(220 + WALL_T * 2, WALL_H, WALL_T), Vector3.new(805, groundTopY + WALL_H * 0.5, -455 - WALL_T * 0.5))
	makeBarrier("Alpha_Barrier_NL", Vector3.new(88, WALL_H, WALL_T), Vector3.new(739, groundTopY + WALL_H * 0.5, -125 + WALL_T * 0.5))
	makeBarrier("Alpha_Barrier_NR", Vector3.new(88, WALL_H, WALL_T), Vector3.new(871, groundTopY + WALL_H * 0.5, -125 + WALL_T * 0.5))
	buildCliffRowZ("Alpha_W", -275, -125, 695,  1, alphaStyle)
	buildCliffRowZ("Alpha_W_Deep", -455, -275, 695,  1, alphaDeepStyle)
	buildCliffRowZ("Alpha_E", -275, -125, 915, -1, alphaStyle)
	buildCliffRowZ("Alpha_E_Deep", -455, -275, 915, -1, alphaDeepStyle)
	buildCliffRowX("Alpha_S", 695, 915, -455,  1, alphaDeepStyle)
	buildCliffRowX("Alpha_NL", 695, 783, -125, -1, alphaStyle)
	buildCliffRowX("Alpha_NR", 827, 915, -125, -1, alphaStyle)

	-- Katakana 外周壁（X=920..1140, Z=125..275。入口 X=1010..1050 は開口）
	makeBarrier("Kata_Barrier_W", Vector3.new(WALL_T, WALL_H, 150 + WALL_T * 2), Vector3.new(920 - WALL_T * 0.5, groundTopY + WALL_H * 0.5, 200))
	makeBarrier("Kata_Barrier_E", Vector3.new(WALL_T, WALL_H, 150 + WALL_T * 2), Vector3.new(1140 + WALL_T * 0.5, groundTopY + WALL_H * 0.5, 200))
	makeBarrier("Kata_Barrier_N", Vector3.new(220 + WALL_T * 2, WALL_H, WALL_T), Vector3.new(1030, groundTopY + WALL_H * 0.5, 275 + WALL_T * 0.5))
	makeBarrier("Kata_Barrier_SL", Vector3.new(88, WALL_H, WALL_T), Vector3.new(964, groundTopY + WALL_H * 0.5, 125 - WALL_T * 0.5))
	makeBarrier("Kata_Barrier_SR", Vector3.new(88, WALL_H, WALL_T), Vector3.new(1096, groundTopY + WALL_H * 0.5, 125 - WALL_T * 0.5))
	buildCliffRowZ("Kata_W", 125, 275, 920,  1, kataStyle)
	buildCliffRowZ("Kata_E", 125, 275, 1140, -1, kataStyle)
	buildCliffRowX("Kata_N", 920, 1140, 275, -1, kataStyle)
	buildCliffRowX("Kata_SL", 920, 1008, 125,  1, kataStyle)
	buildCliffRowX("Kata_SR", 1052, 1140, 125,  1, kataStyle)

	-- 連絡口（メイン⇔ABC / メイン⇔カタカナ）の継ぎ目ぼかし
	for _, jz in ipairs({ -114, -121 }) do
		for _, jx in ipairs({ 779, 782, 828, 831 }) do
			local m = Instance.new("Part")
			m.Name = "JunctionMound"
			m.Shape = Enum.PartType.Ball
			local mw = rng:NextNumber(6, 10)
			local mh = rng:NextNumber(1.6, 3.0)
			m.Size = Vector3.new(mw, mh, rng:NextNumber(5, 9))
			m.Material = Enum.Material.Grass
			m.Color = tintColor(alphaStyle.color, rng:NextNumber(-0.07, 0.07))
			m.Anchored = true
			m.CanCollide = false
			m.CanTouch = false
			m.CanQuery = false
			m.CFrame = CFrame.new(jx + rng:NextNumber(-2, 2), mh * 0.16, jz + rng:NextNumber(-2, 2))
				* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
			m.Parent = seamFolder
		end
	end
	for _, jz in ipairs({ 114, 121 }) do
		for _, jx in ipairs({ 1004, 1007, 1053, 1056 }) do
			local m = Instance.new("Part")
			m.Name = "JunctionMound"
			m.Shape = Enum.PartType.Ball
			local mw = rng:NextNumber(6, 10)
			local mh = rng:NextNumber(1.6, 3.0)
			m.Size = Vector3.new(mw, mh, rng:NextNumber(5, 9))
			m.Material = Enum.Material.LeafyGrass
			m.Color = tintColor(kataStyle.color, rng:NextNumber(-0.07, 0.07))
			m.Anchored = true
			m.CanCollide = false
			m.CanTouch = false
			m.CanQuery = false
			m.CFrame = CFrame.new(jx + rng:NextNumber(-2, 2), mh * 0.16, jz + rng:NextNumber(-2, 2))
				* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
			m.Parent = seamFolder
		end
	end

	-- ABC・カタカナエリアにメインエリアのアセット（木・丘）を違和感なく少し配置
	local sidePlaced = 0
	local sideAreas = {
		{ x0 = 709, x1 = 901, z0 = -260, z1 = -140, zIdx = 1, max = 5, cx = 805 },
		{ x0 = 709, x1 = 901, z0 = -438, z1 = -290, zIdx = 8, max = 4, cx = 805 },
		{ x0 = 934, x1 = 1126, z0 = 140,  z1 = 260,  zIdx = 2, max = 5, cx = 1030 },
	}
	for _, sa in ipairs(sideAreas) do
		local got = 0
		for _attempt = 1, 70 do
			if got >= sa.max or #templateOrder == 0 then break end
			local sx = rng:NextNumber(sa.x0, sa.x1)
			local sz = rng:NextNumber(sa.z0, sa.z1)
			-- 連絡通路・中央ライン・巣を回避
			local clearSide = (math.abs(sx - sa.cx) > 26)
			if clearSide then
				for _, nest in ipairs(nests or {}) do
					local pos = nest.def and nest.def.position
					if pos then
						local dx, dz = sx - pos.X, sz - pos.Z
						if dx * dx + dz * dz < 18 ^ 2 then clearSide = false; break end
					end
				end
			end
			if clearSide then
				local tpl = pickReplacementTemplate(sa.zIdx) or templateOrder[rng:NextInteger(1, #templateOrder)]
				if tpl and not isVolcanoAsset(tpl.Name) and not isWaterfallAsset(tpl.Name) and not isBuildingAsset(tpl.Name) then
					local origPivotRot = tpl:IsA("Model") and tpl:GetPivot().Rotation or tpl.CFrame.Rotation
					local obj = tpl:Clone()
					if obj:IsA("Model") then
						local scale = isHillAsset(tpl.Name) and rng:NextNumber(0.45, 0.55) or rng:NextNumber(0.86, 1.08)
						pcall(function() obj:ScaleTo(obj:GetScale() * scale) end)
						local yaw = math.rad(rng:NextNumber(0, 360))
						obj:PivotTo(CFrame.new(sx, 0, sz) * CFrame.Angles(0, yaw, 0) * origPivotRot)
						local lowestY = computeLowestVisibleY(obj)
						obj:PivotTo(obj:GetPivot() + Vector3.new(0, (groundTopY - 0.22) - lowestY, 0))
						for _, desc in ipairs(obj:GetDescendants()) do
							if desc:IsA("BasePart") then desc.Anchored = true; desc.CanCollide = false end
						end
					else
						obj.Anchored = true
						obj.CanCollide = false
						local yaw = math.rad(rng:NextNumber(0, 360))
						obj.CFrame = CFrame.new(sx, groundTopY, sz) * CFrame.Angles(0, yaw, 0) * origPivotRot
						local lowestY = computeLowestVisibleY(obj)
						obj.CFrame = obj.CFrame + Vector3.new(0, (groundTopY - 0.22) - lowestY, 0)
					end
					if isHillAsset(tpl.Name) then
						tintHillToZone(obj, sa.zIdx)
					else
						tuneFoliageColor(obj, sa.zIdx)
					end
					obj.Parent = decoFolder
					got = got + 1
					sidePlaced = sidePlaced + 1
				end
			end
		end
	end

	-- 3e. 基地周り（安全地帯 X < 10）のブラッシュアップ（石垣土台・四隅の石柱・石畳アプローチ・ランタン）
	local baseDecorFolder = world:FindFirstChild("BaseFoundations")
	if baseDecorFolder then
		baseDecorFolder:Destroy()
	end
	baseDecorFolder = Instance.new("Folder")
	baseDecorFolder.Name = "BaseFoundations"
	baseDecorFolder.Parent = world

	local baseFoundCount = 0
	for _, base in ipairs(bases or {}) do
		local fl = base.floor
		if fl and fl:IsA("BasePart") then
			local fSize = fl.Size
			local fPos = fl.Position
			local topY = fPos.Y - fSize.Y * 0.5
			local baseBotY = groundTopY - 1.2
			local h = math.max(1.8, topY - baseBotY + 0.35)

			-- 下段の石垣土台（フィールドの地面にしっかり馴染む幅広のベース）
			local plinth = Instance.new("Part")
			plinth.Name = "BaseStonePlinth"
			plinth.Size = Vector3.new(fSize.X + 3.2, h * 0.65, fSize.Z + 3.2)
			plinth.Position = Vector3.new(fPos.X, baseBotY + h * 0.32, fPos.Z)
			plinth.Material = Enum.Material.Slate
			plinth.Color = Color3.fromRGB(98, 94, 88)
			plinth.Anchored = true
			plinth.CanCollide = false
			plinth.CanTouch = false
			plinth.CanQuery = false
			plinth.Parent = baseDecorFolder

			-- 上段の石積み基礎
			local found = Instance.new("Part")
			found.Name = "BaseStoneFoundation"
			found.Size = Vector3.new(fSize.X + 1.8, h, fSize.Z + 1.8)
			found.Position = Vector3.new(fPos.X, baseBotY + h * 0.5, fPos.Z)
			found.Material = Enum.Material.Cobblestone
			found.Color = Color3.fromRGB(124, 118, 110)
			found.Anchored = true
			found.CanCollide = false
			found.CanTouch = false
			found.CanQuery = false
			found.Parent = baseDecorFolder

			-- 基地の外周の縁石フレーム（北・南・西。東側入口は開ける）
			local edgeColor = Color3.fromRGB(112, 106, 98)
			for _, sideZ in ipairs({ -1, 1 }) do
				local curb = Instance.new("Part")
				curb.Name = "BaseBorderCurb"
				curb.Size = Vector3.new(fSize.X + 2.2, 0.75, 0.9)
				curb.Position = Vector3.new(fPos.X, 0.42, fPos.Z + sideZ * (fSize.Z * 0.5 + 0.55))
				curb.Material = Enum.Material.Slate
				curb.Color = edgeColor
				curb.Anchored = true
				curb.CanCollide = false
				curb.CanTouch = false
				curb.CanQuery = false
				curb.Parent = baseDecorFolder
			end

			-- 四隅の石柱（各エリアの門・石橋と統一された西洋風トーン）
			for _, sx in ipairs({ -1, 1 }) do
				for _, sz in ipairs({ -1, 1 }) do
					local px = fPos.X + sx * (fSize.X * 0.5 + 0.8)
					local pz = fPos.Z + sz * (fSize.Z * 0.5 + 0.8)
					local pBase = Instance.new("Part")
					pBase.Name = "BaseCornerBase"
					pBase.Size = Vector3.new(2.2, 0.8, 2.2)
					pBase.Position = Vector3.new(px, 0.35, pz)
					pBase.Material = Enum.Material.Slate
					pBase.Color = Color3.fromRGB(98, 94, 88)
					pBase.Anchored = true
					pBase.CanCollide = true
					pBase.CanTouch = false
					pBase.CanQuery = false
					pBase.Parent = baseDecorFolder

					local pillar = Instance.new("Part")
					pillar.Name = "BaseCornerPillar"
					pillar.Size = Vector3.new(1.5, 3.0, 1.5)
					pillar.Position = Vector3.new(px, 2.1, pz)
					pillar.Material = Enum.Material.Cobblestone
					pillar.Color = Color3.fromRGB(124, 118, 110)
					pillar.Anchored = true
					pillar.CanCollide = true
					pillar.CanTouch = false
					pillar.CanQuery = false
					pillar.Parent = baseDecorFolder

					local cap = Instance.new("Part")
					cap.Name = "BaseCornerCap"
					cap.Size = Vector3.new(2.1, 0.45, 2.1)
					cap.Position = Vector3.new(px, 3.75, pz)
					cap.Material = Enum.Material.Slate
					cap.Color = Color3.fromRGB(142, 136, 126)
					cap.Anchored = true
					cap.CanCollide = true
					cap.CanTouch = false
					cap.CanQuery = false
					cap.Parent = baseDecorFolder

					-- 東側入口の両脇には暖かいランタンを配置（夜の帰還目印にもなる）
					if sx == 1 then
						local lamp = Instance.new("Part")
						lamp.Name = "BaseEntryLantern"
						lamp.Size = Vector3.new(1.05, 0.78, 1.05)
						lamp.Position = Vector3.new(px, 4.35, pz)
						lamp.Material = Enum.Material.Neon
						lamp.Color = Color3.fromRGB(255, 224, 152)
						lamp.Anchored = true
						lamp.CanCollide = true
						lamp.CanTouch = false
						lamp.CanQuery = false
						lamp.Parent = baseDecorFolder
						local light = Instance.new("PointLight")
						light.Color = Color3.fromRGB(255, 206, 128)
						light.Range = 22
						light.Brightness = 1.15
						light.Parent = lamp
						local topCap = Instance.new("Part")
						topCap.Name = "BaseEntryLanternCap"
						topCap.Size = Vector3.new(1.45, 0.28, 1.45)
						topCap.Position = Vector3.new(px, 4.88, pz)
						topCap.Material = Enum.Material.Slate
						topCap.Color = Color3.fromRGB(78, 74, 70)
						topCap.Anchored = true
						topCap.CanCollide = true
						topCap.CanTouch = false
						topCap.CanQuery = false
						topCap.Parent = baseDecorFolder
					end
				end
			end

			-- 東側入口の石畳アプローチ（フィールド側への動線）
			local apron = Instance.new("Part")
			apron.Name = "BaseEntryApron"
			apron.Size = Vector3.new(6.5, 0.3, math.min(12, fSize.Z * 0.65))
			apron.Position = Vector3.new(fPos.X + fSize.X * 0.5 + 3.4, 0.08, fPos.Z)
			apron.Material = Enum.Material.Cobblestone
			apron.Color = Color3.fromRGB(154, 146, 132)
			apron.Anchored = true
			apron.CanCollide = false
			apron.CanTouch = false
			apron.CanQuery = false
			apron.Parent = baseDecorFolder

			-- 基地の外周の角に小さな石を添えて地面に馴染ませる（東側入口は開ける）
			local westX = fPos.X - fSize.X * 0.5 - 1.8
			for _, sideZ in ipairs({ -1, 1 }) do
				local cz = fPos.Z + sideZ * (fSize.Z * 0.5 + 1.5)
				local stone = Instance.new("Part")
				stone.Name = "BaseEdgeStone"
				stone.Shape = Enum.PartType.Ball
				local sw = rng:NextNumber(2.8, 4.4)
				local sh = rng:NextNumber(1.4, 2.3)
				stone.Size = Vector3.new(sw, sh, rng:NextNumber(2.8, 4.2))
				stone.Material = Enum.Material.Rock
				stone.Color = tintColor(Color3.fromRGB(118, 112, 104), rng:NextNumber(-0.07, 0.07))
				stone.Anchored = true
				stone.CanCollide = false
				stone.CanTouch = false
				stone.CanQuery = false
				stone.CFrame = CFrame.new(westX, sh * 0.25, cz)
					* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
				stone.Parent = baseDecorFolder
			end
			baseFoundCount = baseFoundCount + 1
		end
	end

	-- 4. 自動配置アセットの一律 Y-3 沈め込みは地面下への突き出し原因になるため停止
	local shiftedCount = 0

	print("[文字を盗め v14_asset] 安全チェック完了(削除Script=" .. removedScripts
		.. ", 削除Camera/Lighting=" .. removedExtras
		.. ") / 既存木削除=" .. removedOldTrees
		.. " / 跡地補完=" .. replacedOldTrees
		.. " / 地面Y=" .. string.format("%.2f", groundTopY)
		.. " / 地面Material更新=" .. updatedGrounds
		.. " / 境界ぼかし配置=" .. seamCount
		.. " / サイド配置=" .. sidePlaced
		.. " / 基地土台=" .. baseFoundCount
		.. " / 自動配置数=" .. totalPlaced
		.. " / Y-3調整=" .. shiftedCount .. "(停止)"
		.. " / 岩積み外周壁作成完了")
end)

-- ===== v14_asset: ポケット（クイックスロット5枠）同期 =====
do
	local pocketActionRemote = makeRemote("RemoteFunction", "PocketAction")
	local POCKET_ALLOWED = {
		flute = true, wing = true, firework = true, speed = true,
		jump = true, radar = true, shield = true, glowup = true,
		bell = true, income = true, call = true,
	}
	pocketActionRemote.OnServerInvoke = function(player, action, slotIndex, kind)
		local state = playerState[player]
		if not state then
			return { success = false, itemCounts = itemCounts(state) }
		end
		local pocket = ensurePocket(state)
		if action == "set" then
			local idx = tonumber(slotIndex)
			if not idx or idx < 1 or idx > 5 then
				return { success = false, itemCounts = itemCounts(state) }
			end
			idx = math.floor(idx)
			if kind == "" or kind == nil then
				pocket[idx] = ""
			elseif type(kind) == "string" and POCKET_ALLOWED[kind] then
				pocket[idx] = kind
			else
				return { success = false, itemCounts = itemCounts(state) }
			end
			return { success = true, itemCounts = itemCounts(state) }
		elseif action == "get" then
			return { success = true, itemCounts = itemCounts(state) }
		end
		return { success = false, itemCounts = itemCounts(state) }
	end
end

-- ===== v14_asset: 闘技場（文字を集めて合言葉 → ゲート出現 → 8連戦＆高度AI守り手＆ドラゴン撃破演出） =====
task.spawn(function()
	local TweenService = game:GetService("TweenService")
	local arenaEventRemote = makeRemote("RemoteEvent", "ArenaEvent")
	local arenaActionRemote = makeRemote("RemoteFunction", "ArenaAction")

	local ARENA_CENTER = Vector3.new(-420, 42, 0)
	local ARENA_RADIUS = 60
	local ARENA_WALL_COUNT = 24
	local RETURN_POS = Vector3.new(-62, 4, -48)
	local GATE_VIEW_POS = Vector3.new(-57.5, 4, -48)
	local GATE_POS = Vector3.new(-77.5, 0, -48)
	local MONSTER_ATTACK_DMG = 15
	local MONSTER_ATTACK_INTERVAL = 1.6
	local PLAYER_MAX_HP = 100

	local ARENA_STAGES = {
		{ kind = "cat", name = "ひらがなの守り手", maxHp = 100, speed = 20.5, dmg = 10, reward = 150000 },
		{ kind = "dog", name = "1年生の守り手", maxHp = 130, speed = 25, dmg = 12, reward = 250000 },
		{ kind = "bird", name = "2年生の守り手", maxHp = 160, speed = 28, dmg = 14, reward = 400000 },
		{ kind = "fox", name = "3年生の守り手", maxHp = 190, speed = 31, dmg = 16, reward = 600000 },
		{ kind = "bear", name = "4年生の守り手", maxHp = 230, speed = 35, dmg = 18, reward = 900000 },
		{ kind = "wolf", name = "5年生の守り手", maxHp = 270, speed = 39, dmg = 20, reward = 1300000 },
		{ kind = "tiger", name = "6年生の守り手", maxHp = 320, speed = 44.5, dmg = 22, reward = 1800000 },
		{ kind = "dragon", name = "最果てのドラゴン", maxHp = 420, speed = 50, dmg = 26, reward = 3000000 },
	}

	-- 既存のCOMBOSで実際に文字を集めて作れる四字熟語を合言葉に使用
	local ARENA_RIDDLE_POOL = {
		{
			word = "花鳥風月",
			hints = {
				"自然の美しい景色を表す四字熟語",
				"春の象徴・空を飛ぶ生き物・頬をなでるもの・夜の光（4文字）",
				"最初の2文字は「花鳥」",
				"4文字すべて並べると「花・鳥・風・月」",
			},
			prices = { 100000, 300000, 1000000 },
		},
		{
			word = "一石二鳥",
			hints = {
				"ひとつの行動で二つのよい結果を得る四字熟語",
				"ひとつの硬いものと、二羽の飛ぶ生き物（4文字）",
				"最初の2文字は「一石」",
				"4文字すべて並べると「一・石・二・鳥」",
			},
			prices = { 100000, 300000, 1000000 },
		},
		{
			word = "七転八起",
			hints = {
				"何度失敗してもあきらめずに立ち上がる四字熟語",
				"数字の7・ころぶ・数字の8・おきる（4文字）",
				"最初の2文字は「七転」",
				"4文字すべて並べると「七・転・八・起」",
			},
			prices = { 100000, 300000, 1000000 },
		},
	}

	local arenaSessions = {}
	local arenaUnlockedPlayers = {}
	local arenaBeatenStages = {} -- [player] = { [stageIdx] = true } 一度勝った相手からは賞金なし
	local arenaRiddleData = {}
	local arenaEnteredBefore = {}
	local lockedMoveStats = {}

	local function ensureArenaRiddle(player)
		local r = arenaRiddleData[player]
		if not r then
			local def = ARENA_RIDDLE_POOL[math.random(1, #ARENA_RIDDLE_POOL)]
			r = {
				word = def.word,
				hints = def.hints,
				prices = def.prices,
				hintLevel = 0,
				discovered = false,
			}
			arenaRiddleData[player] = r
		end
		return r
	end

	local function currentArenaHintText(player)
		local r = ensureArenaRiddle(player)
		local idx = math.clamp((r.hintLevel or 0) + 1, 1, #r.hints)
		return r.hints[idx] or "…"
	end

	local function pushArenaStoneHint(player)
		local r = arenaRiddleData[player]
		if r and r.discovered and not arenaUnlockedPlayers[player] then
			REM.stoneHint:FireClient(player, "【闘技場の謎】" .. currentArenaHintText(player))
		end
	end

	V12.arenaStoneHintOverride = function(player)
		local r = arenaRiddleData[player]
		if r and r.discovered and not arenaUnlockedPlayers[player] then
			return "【闘技場の謎】" .. currentArenaHintText(player)
		end
		return nil
	end

	local function hasDiscoveredArenaWord(player, word)
		local state = playerState[player]
		if not state or not word then return false end
		for _, entry in ipairs(COMBOS) do
			if entry.result == word and state.discovered and state.discovered[entry.id] then
				return true
			end
		end
		return false
	end

	local function buyArenaHint(player)
		local r = ensureArenaRiddle(player)
		r.discovered = true
		local nextLevel = (r.hintLevel or 0) + 1
		local maxLevel = #r.hints - 1
		if nextLevel > maxLevel then
			return {
				success = false,
				message = "これ以上ヒントはないよ",
				hint = currentArenaHintText(player),
				hintLevel = r.hintLevel,
				maxHintLevel = maxLevel,
				nextPrice = nil,
			}
		end
		local price = r.prices[nextLevel] or 100000
		local money = getMoney(player)
		if not money or money.Value < price then
			return {
				success = false,
				message = "お金がたりないよ（" .. tostring(price) .. "円ひつよう）",
				hint = currentArenaHintText(player),
				hintLevel = r.hintLevel,
				maxHintLevel = maxLevel,
				nextPrice = price,
			}
		end
		money.Value = money.Value - price
		r.hintLevel = nextLevel
		pushArenaStoneHint(player)
		V12.playSound(player, "win")
		return {
			success = true,
			message = "💡 ヒントLv" .. nextLevel .. "を解放！石板にも刻まれたよ",
			hint = currentArenaHintText(player),
			hintLevel = r.hintLevel,
			maxHintLevel = maxLevel,
			nextPrice = r.prices[r.hintLevel + 1],
		}
	end

	local function setPlayerMoveLocked(player, locked)
		local char = player and player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if locked then
			if hum and not lockedMoveStats[player] then
				lockedMoveStats[player] = {
					walk = hum.WalkSpeed,
					jump = hum.JumpPower,
				}
			end
			if hum then
				hum.WalkSpeed = 0
				hum.JumpPower = 0
			end
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if root then
				root.AssemblyLinearVelocity = Vector3.zero
			end
		else
			local saved = lockedMoveStats[player]
			lockedMoveStats[player] = nil
			if hum then
				if saved and saved.walk and saved.walk > 0 then
					hum.WalkSpeed = saved.walk
				end
				if saved and saved.jump and saved.jump > 0 then
					hum.JumpPower = saved.jump
				end
			end
		end
	end

	local arenaGateRevealed = false
	local arenaGateRevealedAt = 0
	local activeMonsterModel = nil
	local activeHpGui = nil
	local activeHpText = nil
	local activeStatusText = nil
	local activeMonsterPos = ARENA_CENTER + Vector3.new(29, 5, 0)
	local activeMonsterBaseY = ARENA_CENTER.Y + 4
	local activeMonsterLook = Vector3.new(-1, 0, 0)

	local existingArena = world:FindFirstChild("MojiArena")
	if existingArena then existingArena:Destroy() end
	local arenaFolder = Instance.new("Folder")
	arenaFolder.Name = "MojiArena"
	arenaFolder.Parent = world

	-- 円形闘技場本体（半径60）
	local floor = Instance.new("Part")
	floor.Name = "ArenaFloor"
	floor.Shape = Enum.PartType.Cylinder
	floor.Size = Vector3.new(2, ARENA_RADIUS * 2, ARENA_RADIUS * 2)
	floor.CFrame = CFrame.new(ARENA_CENTER) * CFrame.Angles(0, 0, math.rad(90))
	floor.Material = Enum.Material.Slate
	floor.Color = Color3.fromRGB(68, 62, 82)
	floor.Anchored = true
	floor.CanCollide = true
	floor.Parent = arenaFolder

	local ring = Instance.new("Part")
	ring.Name = "ArenaRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.4, ARENA_RADIUS * 1.6, ARENA_RADIUS * 1.6)
	ring.CFrame = CFrame.new(ARENA_CENTER + Vector3.new(0, 1.05, 0))
		* CFrame.Angles(0, 0, math.rad(90))
	ring.Material = Enum.Material.Cobblestone
	ring.Color = Color3.fromRGB(110, 102, 134)
	ring.Anchored = true
	ring.CanCollide = false
	ring.Parent = arenaFolder

	local segAngle = (math.pi * 2) / ARENA_WALL_COUNT
	local segLen = 2 * ARENA_RADIUS * math.tan(segAngle * 0.5) + 1.2
	for i = 0, ARENA_WALL_COUNT - 1 do
		local ang = i * segAngle
		local wx = math.cos(ang) * ARENA_RADIUS
		local wz = math.sin(ang) * ARENA_RADIUS
		local pos = ARENA_CENTER + Vector3.new(wx, 6, wz)
		local wall = Instance.new("Part")
		wall.Name = "ArenaWall"
		wall.Size = Vector3.new(segLen, 12, 3)
		wall.CFrame = CFrame.lookAt(pos, Vector3.new(ARENA_CENTER.X, pos.Y, ARENA_CENTER.Z))
		wall.Material = Enum.Material.Slate
		wall.Color = (i % 2 == 0) and Color3.fromRGB(54, 48, 70) or Color3.fromRGB(66, 58, 84)
		wall.Anchored = true
		wall.CanCollide = true
		wall.Parent = arenaFolder
	end

	-- 出口ポータル（非表示・無効）
	local exitPad = Instance.new("Part")
	exitPad.Name = "ArenaExitPad"
	exitPad.Size = Vector3.new(6, 0.5, 6)
	exitPad.Position = ARENA_CENTER + Vector3.new(-42, 1.25, 0)
	exitPad.Material = Enum.Material.Neon
	exitPad.Color = Color3.fromRGB(120, 220, 255)
	exitPad.Transparency = 1
	exitPad.Anchored = true
	exitPad.CanCollide = false
	exitPad.Parent = arenaFolder
	local exitPrompt = Instance.new("ProximityPrompt")
	exitPrompt.ActionText = "安全地帯に戻る"
	exitPrompt.ObjectText = "出口ゲート"
	exitPrompt.HoldDuration = 0.2
	exitPrompt.MaxActivationDistance = 12
	exitPrompt.Enabled = false
	exitPrompt.Parent = exitPad

	local function clearActiveMonster()
		if activeMonsterModel and activeMonsterModel.Parent then
			activeMonsterModel:Destroy()
		end
		activeMonsterModel = nil
		activeHpGui = nil
		activeHpText = nil
		activeStatusText = nil
	end

	local function setMonsterStatusLabel(text, color)
		if not activeStatusText then return end
		if text and text ~= "" then
			activeStatusText.Text = text
			activeStatusText.TextColor3 = color or Color3.fromRGB(255, 240, 120)
			activeStatusText.Visible = true
		else
			activeStatusText.Text = ""
			activeStatusText.Visible = false
		end
	end

	-- 安全地帯の西の岩壁（Wall_West）に同化させた隠れた石碑
	local riddleStone = Instance.new("Part")
	riddleStone.Name = "ArenaRiddleStone"
	riddleStone.Size = Vector3.new(4.2, 7.6, 5.4)
	riddleStone.Position = GATE_POS + Vector3.new(-0.8, 3.6, 0)
	riddleStone.Material = Enum.Material.Rock
	riddleStone.Color = Color3.fromRGB(106, 106, 96)
	riddleStone.Anchored = true
	riddleStone.CanCollide = true
	riddleStone.Parent = arenaFolder
	local riddlePrompt = Instance.new("ProximityPrompt")
	riddlePrompt.ActionText = "しらべる"
	riddlePrompt.ObjectText = "壁の岩"
	riddlePrompt.HoldDuration = 0.25
	riddlePrompt.MaxActivationDistance = 7
	riddlePrompt.RequiresLineOfSight = false
	riddlePrompt.Parent = riddleStone

	-- 最果ての奥の壁のヒント仕掛け
	local endHintPart = Instance.new("Part")
	endHintPart.Name = "EndWallHintTrigger"
	endHintPart.Size = Vector3.new(2.2, 8, 5.2)
	endHintPart.Position = Vector3.new(1852, 4, 0)
	endHintPart.Material = Enum.Material.Slate
	endHintPart.Color = Color3.fromRGB(72, 58, 106)
	endHintPart.Transparency = 0.15
	endHintPart.Anchored = true
	endHintPart.CanCollide = false
	endHintPart.Parent = arenaFolder
	local endHintPrompt = Instance.new("ProximityPrompt")
	endHintPrompt.ActionText = "石碑を読む"
	endHintPrompt.ObjectText = "古びた石碑"
	endHintPrompt.HoldDuration = 0.25
	endHintPrompt.MaxActivationDistance = 5.5
	endHintPrompt.RequiresLineOfSight = false
	endHintPrompt.Parent = endHintPart
	endHintPrompt.Triggered:Connect(function(player)
		local r = ensureArenaRiddle(player)
		r.discovered = true
		pushArenaStoneHint(player)
		announce(player, "……『始まりの地、西の岩壁に隠された石に、古の言葉が刻まれている』")
	end)
	local endHintCooldown = {}
	task.spawn(function()
		while true do
			task.wait(0.8)
			local now = os.clock()
			for _, player in ipairs(Players:GetPlayers()) do
				local char = player.Character
				local root = char and char:FindFirstChild("HumanoidRootPart")
				if root
					and math.abs(root.Position.X - endHintPart.Position.X) <= 4.5
					and math.abs(root.Position.Z - endHintPart.Position.Z) <= 3.5 then
					if not endHintCooldown[player] or now - endHintCooldown[player] >= 25 then
						endHintCooldown[player] = now
						local r = ensureArenaRiddle(player)
						r.discovered = true
						pushArenaStoneHint(player)
						announce(player, "……『始まりの地、西の岩壁に隠された石に、古の言葉が刻まれている』")
					end
				end
			end
		end
	end)

	-- 背景の西壁から出現する闘技場ゲート（初期は地面の下）
	local gateModel = Instance.new("Model")
	gateModel.Name = "ArenaGate"
	gateModel.Parent = arenaFolder
	local gateParts = {}
	for _, side in ipairs({ -1, 1 }) do
		local p = Instance.new("Part")
		p.Name = "GatePillar"
		p.Size = Vector3.new(3, 14, 3)
		p.Position = GATE_POS + Vector3.new(1.5, -7, side * 6)
		p.Material = Enum.Material.Cobblestone
		p.Color = Color3.fromRGB(115, 78, 165)
		p.Anchored = true
		p.CanCollide = false
		p.Parent = gateModel
		table.insert(gateParts, p)
	end
	local topBar = Instance.new("Part")
	topBar.Name = "GateTop"
	topBar.Size = Vector3.new(3, 3, 15)
	topBar.Position = GATE_POS + Vector3.new(1.5, -1.5, 0)
	topBar.Material = Enum.Material.Slate
	topBar.Color = Color3.fromRGB(150, 110, 210)
	topBar.Anchored = true
	topBar.CanCollide = false
	topBar.Parent = gateModel
	table.insert(gateParts, topBar)
	local portal = Instance.new("Part")
	portal.Name = "ArenaPortal"
	portal.Size = Vector3.new(0.5, 12, 10)
	portal.Position = GATE_POS + Vector3.new(1.5, -8, 0)
	portal.Material = Enum.Material.Neon
	portal.Color = Color3.fromRGB(165, 95, 255)
	portal.Transparency = 0.25
	portal.Anchored = true
	portal.CanCollide = false
	portal.Parent = gateModel
	local gatePrompt = Instance.new("ProximityPrompt")
	gatePrompt.ActionText = "闘技場に入る"
	gatePrompt.ObjectText = "闘技場ゲート"
	gatePrompt.HoldDuration = 0.25
	gatePrompt.MaxActivationDistance = 12
	gatePrompt.RequiresLineOfSight = false
	gatePrompt.Enabled = false
	gatePrompt.Parent = portal
	table.insert(gateParts, portal)

	local portalTouchCooldown = {}

	local function movePlayerToGateView(player)
		local char = player and player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root then
			root.AssemblyLinearVelocity = Vector3.zero
			root.CFrame = CFrame.lookAt(GATE_VIEW_POS, Vector3.new(GATE_POS.X, GATE_VIEW_POS.Y, GATE_POS.Z))
		end
	end

	local function revealArenaGate(player)
		if not arenaGateRevealed then
			arenaGateRevealed = true
			arenaGateRevealedAt = os.clock()
			-- ゲート出現後は石碑の「調べる」アイコンを非表示にする
			riddleStone:SetAttribute("GateRevealed", true)
			riddlePrompt.Enabled = false
			for _, p in ipairs(gateParts) do
				TweenService:Create(p, TweenInfo.new(2.0, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Position = p.Position + Vector3.new(0, 14, 0),
				}):Play()
			end
			task.delay(2.0, function()
				if gatePrompt and gatePrompt.Parent then
					gatePrompt.Enabled = true
				end
			end)
			announceAll("⚡ 背景の地面から『闘技場ゲート』が姿を現した！")
		end
	end

	-- Studioテストプレイ時は最初から闘技場ゲートを出現させて入れるようにする
	if isStudioTest and not arenaGateRevealed then
		arenaGateRevealed = true
		arenaGateRevealedAt = os.clock()
		riddleStone:SetAttribute("GateRevealed", true)
		riddlePrompt.Enabled = false
		for _, p in ipairs(gateParts) do
			p.Position = p.Position + Vector3.new(0, 14, 0)
		end
		gatePrompt.Enabled = true
	end

	local function hasReachedEnd(player)
		if isStudioTest then return true end
		local g7 = GATES and GATES[7]
		if not g7 then return false end
		return gateUnlocked(player, g7)
	end

	local function celebrateDragonVictory(player)
		arenaEventRemote:FireClient(player, "dragon_victory", {})
		V12.playSound(player, "fanfare")
		V12.playSound(player, "applause")
		task.spawn(function()
			local center = RETURN_POS
			-- 花火を6発打ち上げ
			for f = 1, 6 do
				task.delay((f - 1) * 0.42, function()
					local startPos = center + Vector3.new(math.random(-22, 22), 2, math.random(-22, 22))
					local hue = math.random()
					local rocket = makePart("VictoryFirework", Vector3.new(0.8, 1.8, 0.8), startPos, Color3.fromHSV(hue, 0.8, 1), world)
					rocket.Material = Enum.Material.Neon
					rocket.CanCollide = false
					local burstPos = startPos + Vector3.new(math.random(-5, 5), 34 + math.random(0, 14), math.random(-5, 5))
					for i = 1, 12 do
						rocket.Position = startPos + (burstPos - startPos) * (i / 12)
						task.wait(0.04)
					end
					rocket:Destroy()
					local sparks = {}
					for i = 1, 32 do
						local spark = makePart("VictorySpark", Vector3.new(0.6, 0.6, 0.6), burstPos, Color3.fromHSV((hue + math.random() * 0.16) % 1, 0.85, 1), world)
						spark.Shape = Enum.PartType.Ball
						spark.Material = Enum.Material.Neon
						spark.CanCollide = false
						local theta = math.random() * math.pi * 2
						local phi = math.acos(math.random() * 2 - 1)
						local spd = 14 + math.random() * 16
						table.insert(sparks, { part = spark, vel = Vector3.new(
							math.sin(phi) * math.cos(theta) * spd,
							math.cos(phi) * spd,
							math.sin(phi) * math.sin(theta) * spd
						) })
					end
					for step = 1, 20 do
						for _, sp in ipairs(sparks) do
							sp.vel = sp.vel + Vector3.new(0, -20 * 0.05, 0)
							sp.part.Position = sp.part.Position + sp.vel * 0.05
							sp.part.Transparency = step / 20
						end
						task.wait(0.05)
					end
					for _, sp in ipairs(sparks) do sp.part:Destroy() end
				end)
			end
			-- 3D紙吹雪
			local confetti = {}
			local colors = {
				Color3.fromRGB(255, 95, 110), Color3.fromRGB(255, 215, 75),
				Color3.fromRGB(90, 220, 150), Color3.fromRGB(95, 185, 255),
				Color3.fromRGB(215, 125, 255),
			}
			for c = 1, 45 do
				local p = makePart("VictoryConfetti3D", Vector3.new(0.8, 0.15, 1.2), center + Vector3.new(math.random(-24, 24), 22 + math.random(0, 16), math.random(-24, 24)), colors[math.random(1, #colors)], world)
				p.Material = Enum.Material.SmoothPlastic
				p.CanCollide = false
				table.insert(confetti, {
					part = p,
					vel = Vector3.new((math.random() * 2 - 1) * 4, -6 - math.random() * 5, (math.random() * 2 - 1) * 4),
					rot = Vector3.new(math.random() * 4, math.random() * 4, math.random() * 4),
				})
			end
			for step = 1, 56 do
				for _, cf in ipairs(confetti) do
					if cf.part and cf.part.Parent then
						cf.part.CFrame = (cf.part.CFrame + cf.vel * 0.06) * CFrame.Angles(cf.rot.X * 0.06, cf.rot.Y * 0.06, cf.rot.Z * 0.06)
						if step > 40 then cf.part.Transparency = (step - 40) / 16 end
					end
				end
				task.wait(0.06)
			end
			for _, cf in ipairs(confetti) do
				if cf.part and cf.part.Parent then cf.part:Destroy() end
			end
		end)
	end

	local function resetArenaPlayer(player, reasonText, teleportToBase)
		local hadSession = arenaSessions[player] ~= nil
		arenaSessions[player] = nil
		portalTouchCooldown[player] = os.clock() + 1.5
		if player then
			player:SetAttribute("InArena", false)
		end
		local anyActive = false
		for _, s in pairs(arenaSessions) do
			if s and s.active then
				anyActive = true
				break
			end
		end
		if not anyActive then
			clearActiveMonster()
		end
		if teleportToBase and hadSession and player and player.Character then
			local root = player.Character:FindFirstChild("HumanoidRootPart")
			if root then
				root.AssemblyLinearVelocity = Vector3.zero
				root.CFrame = CFrame.new(RETURN_POS)
			end
		end
		if player then
			portalTouchCooldown[player] = os.clock() + 1.5
			arenaEventRemote:FireClient(player, "state", { active = false })
			if reasonText and reasonText ~= "" then
				announce(player, reasonText)
			end
		end
	end
	V12.resetArenaPlayer = resetArenaPlayer

	local function exitArena(player, reasonText)
		resetArenaPlayer(player, reasonText, true)
	end

	local function finishArenaRun(player, wonAll)
		local session = arenaSessions[player]
		if not session then return end
		local payout = session.pendingReward or 0
		local money = getMoney(player)
		if payout > 0 and money then
			money.Value = money.Value + payout
		end
		if wonAll then
			local msg = payout > 0
				and ("🏆 最果てのドラゴン撃破！全制覇！賞金 +" .. tostring(payout) .. "円！")
				or "🏆 最果てのドラゴン撃破！全制覇！（獲得済みの賞金は重複なし）"
			exitArena(player, msg)
			celebrateDragonVictory(player)
		else
			local msg
			if payout > 0 then
				msg = "💦 " .. session.stageDef.name .. " にやられてしまった… ここまでの賞金 +" .. tostring(payout) .. "円を獲得！"
			else
				msg = "💦 " .. session.stageDef.name .. " にやられてしまった… 次はまたひらがなから挑戦しよう！"
			end
			exitArena(player, msg)
		end
	end

	local function pushArenaState(player, session)
		if not player or not session then return end
		arenaEventRemote:FireClient(player, "state", {
			active = session.active,
			stage = session.stage,
			maxStage = #ARENA_STAGES,
			monsterName = session.stageDef.name,
			playerHp = session.playerHp,
			playerMaxHp = PLAYER_MAX_HP,
			monsterHp = session.monsterHp,
			monsterMaxHp = session.stageDef.maxHp,
		})
	end

	local function applyPlayerDamageAndKnockback(player, session, dmg, fromPos, kbSpeed, wallCrashBonus)
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if not root then return end
		session.playerHp = math.max(0, session.playerHp - dmg)
		local diff = root.Position - fromPos
		local flat = Vector3.new(diff.X, 0, diff.Z)
		local dir = flat.Magnitude > 0.1 and flat.Unit or Vector3.new(-1, 0, 0)
		root.AssemblyLinearVelocity = Vector3.new(dir.X * (kbSpeed or 38), 20, dir.Z * (kbSpeed or 38))
		V12.playSound(player, kbSpeed and kbSpeed >= 50 and "knockback" or "playerHurt")
		local crashedWall = false
		if wallCrashBonus and wallCrashBonus > 0 then
			local projected = root.Position + dir * 14
			local dx = projected.X - ARENA_CENTER.X
			local dz = projected.Z - ARENA_CENTER.Z
			if math.sqrt(dx * dx + dz * dz) >= ARENA_RADIUS - 5.5 then
				crashedWall = true
				session.playerHp = math.max(0, session.playerHp - wallCrashBonus)
				announce(player, "🧱 壁に激突した！ -" .. tostring(wallCrashBonus))
			end
		end
		arenaEventRemote:FireClient(player, "player_hurt", {
			intensity = crashedWall and 1.85 or ((kbSpeed and kbSpeed >= 50) and 1.35 or 1.0),
			wallCrash = crashedWall,
		})
		pushArenaState(player, session)
		if session.playerHp <= 0 then
			finishArenaRun(player, false)
		end
	end

	local function clampToArena(pos, margin)
		local dx = pos.X - ARENA_CENTER.X
		local dz = pos.Z - ARENA_CENTER.Z
		local maxR = ARENA_RADIUS - (margin or 6.5)
		local dist = math.sqrt(dx * dx + dz * dz)
		if dist > maxR then
			local ux, uz = dx / dist, dz / dist
			return Vector3.new(ARENA_CENTER.X + ux * maxR, pos.Y, ARENA_CENTER.Z + uz * maxR), true, Vector3.new(ux, 0, uz)
		end
		return pos, false, Vector3.zero
	end

	local applyMonsterHit -- 前方宣言

	local function spawnArenaMonster(stageDef)
		clearActiveMonster()
		local spec = GUARD_SPECS[stageDef.kind] or GUARD_SPECS.cat
		activeMonsterBaseY = ARENA_CENTER.Y + 1 + spec.size * 0.5
		-- プレイヤー(-29, 0)と半径ほど(58 studs)離れた正面(+29, 0)にスポーン
		activeMonsterPos = ARENA_CENTER + Vector3.new(29, 1 + spec.size * 0.5, 0)
		activeMonsterLook = Vector3.new(-1, 0, 0)
		local model = makeGuard(stageDef.kind, activeMonsterPos)
		model.Name = "ArenaGuard_" .. stageDef.kind
		model.Parent = arenaFolder
		local body = model.PrimaryPart or model:FindFirstChild("Body")
		if body then
			model:PivotTo(CFrame.lookAt(activeMonsterPos, Vector3.new(ARENA_CENTER.X - 29, activeMonsterPos.Y, ARENA_CENTER.Z)))
		end
		for _, desc in ipairs(model:GetDescendants()) do
			if desc:IsA("BasePart") then
				desc.Anchored = true
				desc.CanCollide = false
				local cd = Instance.new("ClickDetector")
				cd.MaxActivationDistance = 90
				cd.Parent = desc
				local partKind = "body"
				if desc.Name == "Body" then
					partKind = "body"
				elseif desc.Name == "ReachArmL" or desc.Name == "ReachArmR" or desc.Name == "ReachPawL" or desc.Name == "ReachPawR" then
					partKind = "armor"
				else
					partKind = "weak"
				end
				cd.MouseClick:Connect(function(clickingPlayer)
					if applyMonsterHit then
						applyMonsterHit(clickingPlayer, partKind)
					end
				end)
			end
		end
		if body then
			local hpGui = Instance.new("BillboardGui")
			hpGui.Name = "MonsterStatusGui"
			hpGui.Size = UDim2.new(0, 170, 0, 56)
			hpGui.StudsOffset = Vector3.new(0, spec.size * 0.8 + 2.2, 0)
			hpGui.MaxDistance = 120
			hpGui.Enabled = true
			hpGui.AlwaysOnTop = true
			hpGui.Parent = body
			local statusText = Instance.new("TextLabel")
			statusText.Size = UDim2.new(1, 0, 0, 26)
			statusText.Position = UDim2.new(0, 0, 0, 0)
			statusText.BackgroundTransparency = 1
			statusText.Font = Enum.Font.SourceSansBold
			statusText.TextSize = 20
			statusText.TextStrokeTransparency = 0.4
			statusText.TextColor3 = Color3.fromRGB(255, 240, 110)
			statusText.Text = ""
			statusText.Visible = false
			statusText.Parent = hpGui
			activeStatusText = statusText
			activeHpGui = hpGui
			activeHpText = nil
		end
		activeMonsterModel = model
	end

	local function initSessionAi(session)
		local now = os.clock()
		session.aiState = "chase"
		session.aiUntil = now + 2.5
		session.nextSpecialAt = now + 3.0 + math.random() * 2.0
		session.chargeDir = Vector3.new(-1, 0, 0)
		session.chargePower = 1.0
		session.wanderAngle = math.random() * math.pi * 2
		session.orbitPrevAngle = nil
		session.orbitAccum = 0
		session.orbitWarned = false
		session.hitCombo = 0
		session.lastHitComboAt = 0
		session.hitShakeUntil = 0
		session.shakeOffUntil = 0
		session.jumpTimes = {}
		session.nextFireAt = now + 3.8 + math.random() * 2.0
		setMonsterStatusLabel("")
	end

	local function launchDragonFireball(player, session, targetPos)
		if not player or not session or not session.active then return end
		V12.playSound(player, "fireBreath")
		local origin = activeMonsterPos + activeMonsterLook * 5 + Vector3.new(0, 1.5, 0)
		local dirFlat = Vector3.new(targetPos.X - origin.X, 0, targetPos.Z - origin.Z)
		local dir = dirFlat.Magnitude > 0.1 and dirFlat.Unit or Vector3.new(-1, 0, 0)
		task.spawn(function()
			local ball = makePart("DragonFireball", Vector3.new(3.2, 3.2, 3.2), origin, Color3.fromRGB(255, 110, 25), arenaFolder)
			ball.Shape = Enum.PartType.Ball
			ball.Material = Enum.Material.Neon
			ball.CanCollide = false
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 120, 30)
			light.Range = 22
			light.Brightness = 3
			light.Parent = ball
			local speed = 58
			for step = 1, 36 do
				if not session.active or arenaSessions[player] ~= session then break end
				ball.Position = ball.Position + dir * (speed * 0.04)
				local char = player.Character
				local root = char and char:FindFirstChild("HumanoidRootPart")
				if root and (root.Position - ball.Position).Magnitude <= 5.2 then
					applyPlayerDamageAndKnockback(player, session, 18, ball.Position, 44, 0)
					break
				end
				local dx = ball.Position.X - ARENA_CENTER.X
				local dz = ball.Position.Z - ARENA_CENTER.Z
				if math.sqrt(dx * dx + dz * dz) >= ARENA_RADIUS - 1 then break end
				task.wait(0.04)
			end
			if ball and ball.Parent then ball:Destroy() end
		end)
	end

	local function enterArena(player, skipFirstConfirm)
		if not arenaUnlockedPlayers[player] and not hasReachedEnd(player) then
			announce(player, "⛩️ 最果ての門を開いたあとで挑戦できるみたい")
			return
		end
		if arenaSessions[player] and arenaSessions[player].active then
			return
		end
		for other, sess in pairs(arenaSessions) do
			if other ~= player and sess.active then
				announce(player, "⚔️ いま他のプレイヤーが挑戦中だよ")
				return
			end
		end
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not root or not hum or hum.Health <= 0 then return end

		if not skipFirstConfirm and not arenaEnteredBefore[player] then
			setPlayerMoveLocked(player, true)
			movePlayerToGateView(player)
			portalTouchCooldown[player] = os.clock() + 10.0
			arenaEventRemote:FireClient(player, "confirm_first", {})
			return
		end
		arenaEnteredBefore[player] = true
		setPlayerMoveLocked(player, false)

		-- 常にひらがなの守り手（stage 1）からスタート
		local stageIdx = 1
		local stageDef = ARENA_STAGES[stageIdx]
		local session = {
			active = true,
			stage = stageIdx,
			stageDef = stageDef,
			monsterHp = stageDef.maxHp,
			playerHp = PLAYER_MAX_HP,
			pendingReward = 0,
			lastAtk = 0,
			lastMonAtk = os.clock() + 1.1,
		}
		initSessionAi(session)
		arenaSessions[player] = session
		player:SetAttribute("InArena", true)
		spawnArenaMonster(stageDef)

		-- 守り手(+29,0)と向かい合ってスポーン＋3・2・1・Fight！カウントダウン
		local spawnPos = ARENA_CENTER + Vector3.new(-29, 4.5, 0)
		root.AssemblyLinearVelocity = Vector3.zero
		root.CFrame = CFrame.lookAt(spawnPos, Vector3.new(activeMonsterPos.X, spawnPos.Y, activeMonsterPos.Z))
		session.countdownUntil = os.clock() + 3.0
		session.lastMonAtk = os.clock() + 3.4
		setPlayerMoveLocked(player, true)
		pushArenaState(player, session)
		arenaEventRemote:FireClient(player, "countdown", {
			stage = stageIdx,
			maxStage = #ARENA_STAGES,
			monsterName = stageDef.name,
			fromPos = { spawnPos.X, spawnPos.Y, spawnPos.Z },
			lookAt = { activeMonsterPos.X, activeMonsterPos.Y, activeMonsterPos.Z },
		})
		task.delay(3.0, function()
			if arenaSessions[player] == session and session.active then
				setPlayerMoveLocked(player, false)
			end
		end)
		announce(player, "⚔️ 第1戦：" .. stageDef.name .. "！")
	end

	local function checkAndUnlockArenaByWords(player)
		if arenaUnlockedPlayers[player] then
			revealArenaGate(player)
			return true
		end
		if not hasReachedEnd(player) then
			announce(player, "『まだこの扉を開く力が足りない……』（最果ての門を開けよう）")
			return false
		end
		local r = ensureArenaRiddle(player)
		if hasDiscoveredArenaWord(player, r.word) then
			arenaUnlockedPlayers[player] = true
			revealArenaGate(player)
			announce(player, "⚡ 合言葉が響いた！背景のゲートがせり上がる…")
			return true
		end
		return false
	end

	V12.onArenaWordDiscovered = function(player, word)
		if arenaUnlockedPlayers[player] then return end
		local r = arenaRiddleData[player]
		if r and word == r.word and hasReachedEnd(player) then
			arenaUnlockedPlayers[player] = true
			revealArenaGate(player)
			announce(player, "⚡ 合言葉「" .. word .. "」が完成した！背景のゲートがせり上がる…")
		end
	end

	riddlePrompt.Triggered:Connect(function(player)
		if arenaGateRevealed then return end
		movePlayerToGateView(player)
		if arenaUnlockedPlayers[player] then
			revealArenaGate(player)
		elseif hasReachedEnd(player) then
			if checkAndUnlockArenaByWords(player) then
				return
			end
			local r = ensureArenaRiddle(player)
			r.discovered = true
			pushArenaStoneHint(player)
			local nextPrice = r.prices[r.hintLevel + 1]
			arenaEventRemote:FireClient(player, "riddle", {
				hint = currentArenaHintText(player),
				hintLevel = r.hintLevel,
				maxHintLevel = #r.hints - 1,
				nextPrice = nextPrice,
			})
			announce(player, "『始まりの石碑に、古の言葉の謎が浮かび上がった――』")
		else
			announce(player, "『最果ての門を開けた者だけが、この石碑の声を読める』")
		end
	end)
	gatePrompt.Triggered:Connect(enterArena)
	portal.Touched:Connect(function(hit)
		if not arenaGateRevealed then return end
		if os.clock() - arenaGateRevealedAt < 2.5 then return end
		local char = hit and hit.Parent
		local p = char and Players:GetPlayerFromCharacter(char)
		if not p or arenaSessions[p] then return end
		local now = os.clock()
		if portalTouchCooldown[p] and now < portalTouchCooldown[p] then return end
		portalTouchCooldown[p] = now + 2.0
		enterArena(p)
	end)
	exitPrompt.Triggered:Connect(function(player)
		exitArena(player, "🚪 安全地帯に戻ったよ")
	end)

	local function onPlayerAddedArena(player)
		player.CharacterAdded:Connect(function()
			setPlayerMoveLocked(player, false)
			if arenaSessions[player] or player:GetAttribute("InArena") == true then
				resetArenaPlayer(player, "", false)
			end
		end)
	end
	for _, p in ipairs(Players:GetPlayers()) do onPlayerAddedArena(p) end
	Players.PlayerAdded:Connect(onPlayerAddedArena)
	Players.PlayerRemoving:Connect(function(player)
		if arenaSessions[player] then
			resetArenaPlayer(player, "", false)
		end
		setPlayerMoveLocked(player, false)
		arenaUnlockedPlayers[player] = nil
		arenaBeatenStages[player] = nil
		arenaRiddleData[player] = nil
		arenaEnteredBefore[player] = nil
		lockedMoveStats[player] = nil
		portalTouchCooldown[player] = nil
	end)

	applyMonsterHit = function(player, partKind)
		local session = arenaSessions[player]
		if not session or not session.active then
			return { success = false }
		end
		local now = os.clock()
		if now < (session.countdownUntil or 0) then
			return { success = false }
		end
		if now - session.lastAtk < 0.36 then
			return { success = false }
		end
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if not root or (root.Position - activeMonsterPos).Magnitude > 50 then
			return { success = false, message = "もう少し近づこう！" }
		end
		session.lastAtk = now
		local stageDef = session.stageDef
		local dmg = 18
		local hitMsg = "💥 命中！ -18"
		if partKind == "weak" then
			dmg = 34
			hitMsg = "⚡ 弱点！ -34"
			V12.playSound(player, "hitWeak")
		elseif partKind == "armor" then
			dmg = 8
			hitMsg = "🛡️ 腕で防がれた！ -8"
			V12.playSound(player, "hitArmor")
		else
			V12.playSound(player, "hit")
		end
		session.monsterHp = math.max(0, session.monsterHp - dmg)
		session.hitShakeUntil = now + 0.18
		arenaEventRemote:FireClient(player, "hit_monster", { partKind = partKind, dmg = dmg })

		-- 連続被弾カウント（5連続で「ブルブル！」と引き剥がす）
		if now - (session.lastHitComboAt or 0) <= 2.2 then
			session.hitCombo = (session.hitCombo or 0) + 1
		else
			session.hitCombo = 1
		end
		session.lastHitComboAt = now

		local pushDir = (activeMonsterPos - root.Position)
		local push = Vector3.new(pushDir.X, 0, pushDir.Z)
		if push.Magnitude > 0.1 then
			local np = clampToArena(activeMonsterPos + push.Unit * (partKind == "weak" and 3.0 or 1.6), 7.5)
			activeMonsterPos = Vector3.new(np.X, activeMonsterBaseY, np.Z)
		end

		if session.monsterHp <= 0 then
			arenaBeatenStages[player] = arenaBeatenStages[player] or {}
			local firstWin = not arenaBeatenStages[player][session.stage]
			if firstWin then
				arenaBeatenStages[player][session.stage] = true
				session.pendingReward = (session.pendingReward or 0) + (stageDef.reward or 200000)
			end
			V12.playSound(player, "win")
			local nextIdx = session.stage + 1
			if nextIdx > #ARENA_STAGES then
				finishArenaRun(player, true)
				return { success = true, won = true }
			else
				-- 外に出ず連戦で次の守り手へ
				local nextDef = ARENA_STAGES[nextIdx]
				session.stage = nextIdx
				session.stageDef = nextDef
				session.monsterHp = nextDef.maxHp
				session.playerHp = math.min(PLAYER_MAX_HP, session.playerHp + 25)
				session.hitCombo = 0
				session.shakeOffUntil = 0
				session.countdownUntil = os.clock() + 3.0
				session.lastMonAtk = os.clock() + 3.4
				initSessionAi(session)
				spawnArenaMonster(nextDef)
				local spawnPos = ARENA_CENTER + Vector3.new(-29, 4.5, 0)
				root.AssemblyLinearVelocity = Vector3.zero
				root.CFrame = CFrame.lookAt(spawnPos, Vector3.new(activeMonsterPos.X, spawnPos.Y, activeMonsterPos.Z))
				setPlayerMoveLocked(player, true)
				pushArenaState(player, session)
				arenaEventRemote:FireClient(player, "countdown", {
					stage = nextIdx,
					maxStage = #ARENA_STAGES,
					monsterName = nextDef.name,
					fromPos = { spawnPos.X, spawnPos.Y, spawnPos.Z },
					lookAt = { activeMonsterPos.X, activeMonsterPos.Y, activeMonsterPos.Z },
				})
				task.delay(3.0, function()
					if arenaSessions[player] == session and session.active then
						setPlayerMoveLocked(player, false)
					end
				end)
				local bonusNote = firstWin and ("（賞金 +" .. tostring(stageDef.reward) .. "円）") or "（獲得済み）"
				announce(player, "🏆 " .. stageDef.name .. " 撃破！" .. bonusNote .. " → 第" .. nextIdx .. "戦：" .. nextDef.name .. "！")
				return { success = true, nextStage = nextIdx }
			end
		end

		-- 5連続被弾で引き剥がし発動（ハメ技対策）
		if session.hitCombo >= 5 then
			session.hitCombo = 0
			session.shakeOffUntil = now + 0.55
			setMonsterStatusLabel("ブルブル！", Color3.fromRGB(255, 165, 85))
			V12.playSound(player, "knockback")
			announce(player, "💢 ブルブル！" .. stageDef.name .. "に弾き飛ばされた！")
			if (root.Position - activeMonsterPos).Magnitude <= 22 then
				local dir = Vector3.new(root.Position.X - activeMonsterPos.X, 0, root.Position.Z - activeMonsterPos.Z)
				local u = dir.Magnitude > 0.1 and dir.Unit or Vector3.new(-1, 0, 0)
				root.AssemblyLinearVelocity = Vector3.new(u.X * 56, 22, u.Z * 56)
				arenaEventRemote:FireClient(player, "player_hurt", { intensity = 1.25, wallCrash = false })
			end
		end

		pushArenaState(player, session)
		announce(player, hitMsg)
		return { success = true, monsterHp = session.monsterHp, message = hitMsg }
	end

	local function triggerTauntReaction(player)
		local session = arenaSessions[player]
		if not session or not session.active then return end
		if session.aiState == "dizzy" or session.aiState == "stunned" then return end
		local now = os.clock()
		session.aiState = "taunt_enrage"
		session.aiUntil = now + 2.4
		setMonsterStatusLabel("💢 挑発に乗った！", Color3.fromRGB(255, 95, 95))
		V12.playSound(player, "anger")
		announce(player, "💢 " .. session.stageDef.name .. "が怒って手を伸ばしてきた！")
	end

	arenaActionRemote.OnServerInvoke = function(player, action, payload)
		if action == "check_unlock" then
			local ok = checkAndUnlockArenaByWords(player)
			return { success = ok }
		elseif action == "buy_hint" then
			return buyArenaHint(player)
		elseif action == "confirm_enter" then
			setPlayerMoveLocked(player, false)
			if payload == true then
				arenaEnteredBefore[player] = true
				enterArena(player, true)
				return { success = true, entered = true }
			else
				portalTouchCooldown[player] = os.clock() + 2.5
				movePlayerToGateView(player)
				return { success = true, entered = false }
			end
		elseif action == "attack" then
			return applyMonsterHit(player, tostring(payload or "body"))
		elseif action == "taunt" then
			triggerTauntReaction(player)
			return { success = true }
		elseif action == "jump" then
			local session = arenaSessions[player]
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if session and session.active and root and (root.Position - activeMonsterPos).Magnitude <= 30 then
				local now = os.clock()
				session.jumpTimes = session.jumpTimes or {}
				table.insert(session.jumpTimes, now)
				for i = #session.jumpTimes, 1, -1 do
					if now - session.jumpTimes[i] > 4.0 then
						table.remove(session.jumpTimes, i)
					end
				end
				if #session.jumpTimes >= 3 then
					session.jumpTimes = {}
					triggerTauntReaction(player)
				end
			end
			return { success = true }
		end
		return { success = false }
	end

	task.spawn(function()
		local lastStep = os.clock()
		while true do
			task.wait(0.05)
			local now = os.clock()
			local dt = math.clamp(now - lastStep, 0.01, 0.15)
			lastStep = now
			for player, session in pairs(arenaSessions) do
				if session.active then
					local char = player.Character
					local root = char and char:FindFirstChild("HumanoidRootPart")
					local hum = char and char:FindFirstChildOfClass("Humanoid")
					if not root or not hum or hum.Health <= 0 then
						finishArenaRun(player, false)
					elseif root.Position.Y < ARENA_CENTER.Y - 12 then
						finishArenaRun(player, false)
					elseif now < (session.countdownUntil or 0) then
						-- カウントダウン中は両者とも向かい合って待機
						if activeMonsterModel and activeMonsterModel.Parent then
							activeMonsterModel:PivotTo(CFrame.lookAt(activeMonsterPos, Vector3.new(root.Position.X, activeMonsterPos.Y, root.Position.Z)))
						end
					else
						local stageDef = session.stageDef
						local diff = root.Position - activeMonsterPos
						local flat = Vector3.new(diff.X, 0, diff.Z)
						local distToPlayer = flat.Magnitude
						local dirToPlayer = distToPlayer > 0.1 and flat.Unit or Vector3.new(-1, 0, 0)

						-- プレイヤーの周回判定（約2周で予兆、約5周で目を回す）
						if session.aiState ~= "dizzy" and session.aiState ~= "stunned" and distToPlayer <= 36 then
							local curAng = math.atan2(flat.Z, flat.X)
							if session.orbitPrevAngle ~= nil then
								local delta = curAng - session.orbitPrevAngle
								while delta > math.pi do delta = delta - math.pi * 2 end
								while delta < -math.pi do delta = delta + math.pi * 2 end
								session.orbitAccum = (session.orbitAccum or 0) + math.abs(delta)
								if not session.orbitWarned and session.orbitAccum >= math.pi * 4 then
									session.orbitWarned = true
									setMonsterStatusLabel("🌀? 目が回りそう…", Color3.fromRGB(255, 230, 120))
								end
								if session.orbitAccum >= math.pi * 10 then
									-- ドラゴン(stage 8)=1.0秒、ひらがな(stage 1)=4.5秒
									local stunDur = 1.0 + (#ARENA_STAGES - session.stage) * 0.5
									session.aiState = "dizzy"
									session.aiUntil = now + stunDur
									session.orbitAccum = 0
									session.orbitWarned = false
									setMonsterStatusLabel("💫 目が回った！", Color3.fromRGB(160, 225, 255))
									V12.playSound(player, "dizzy")
									announce(player, "💫 " .. stageDef.name .. "が目を回して止まった！（" .. string.format("%.1f", stunDur) .. "秒）")
								end
							end
							session.orbitPrevAngle = curAng
						else
							session.orbitAccum = math.max(0, (session.orbitAccum or 0) - dt * 0.9)
							if session.orbitAccum < math.pi * 2 then
								session.orbitWarned = false
							end
							session.orbitPrevAngle = nil
						end

						-- ドラゴンの火を吐く攻撃
						if stageDef.kind == "dragon" and session.aiState ~= "dizzy" and session.aiState ~= "stunned" and now >= (session.nextFireAt or 0) then
							session.nextFireAt = now + 4.5 + math.random() * 2.0
							launchDragonFireball(player, session, root.Position)
						end

						-- AI状態遷移・移動
						local lookTarget = Vector3.new(root.Position.X, activeMonsterPos.Y, root.Position.Z)
						local st = session.aiState or "chase"
						if st == "dizzy" or st == "stunned" then
							if now >= (session.aiUntil or 0) then
								session.aiState = "chase"
								setMonsterStatusLabel("")
							end
						elseif st == "charge_windup" then
							activeMonsterLook = dirToPlayer
							if now >= (session.aiUntil or 0) then
								session.aiState = "charge_dash"
								session.chargeDir = dirToPlayer
								session.aiUntil = now + 1.0
								setMonsterStatusLabel("⚡ 突進！", Color3.fromRGB(255, 115, 70))
							end
						elseif st == "charge_dash" then
							local dashSpeed = stageDef.speed * (1.85 + (session.chargePower or 1.0) * 0.7)
							local np, hitWall = clampToArena(activeMonsterPos + session.chargeDir * (dashSpeed * dt), 6.0)
							activeMonsterPos = Vector3.new(np.X, activeMonsterBaseY, np.Z)
							activeMonsterLook = session.chargeDir
							lookTarget = activeMonsterPos + activeMonsterLook * 10
							if distToPlayer <= 8.8 and now - session.lastMonAtk >= 0.9 then
								session.lastMonAtk = now
								local cDmg = math.floor((stageDef.dmg or MONSTER_ATTACK_DMG) * (1.2 + (session.chargePower or 1.0) * 0.5))
								applyPlayerDamageAndKnockback(player, session, cDmg, activeMonsterPos, 54 + (session.chargePower or 1.0) * 18, 12)
								session.aiState = "chase"
								setMonsterStatusLabel("")
							elseif hitWall then
								session.aiState = "stunned"
								session.aiUntil = now + 2.2
								setMonsterStatusLabel("😵 壁激突！気絶", Color3.fromRGB(255, 220, 120))
								V12.playSound(player, "dizzy")
								announce(player, "💫 かわした！" .. stageDef.name .. "が壁に激突して気絶している！")
							elseif now >= (session.aiUntil or 0) then
								session.aiState = "chase"
								setMonsterStatusLabel("")
							end
						elseif st == "ambush" then
							-- 近づくまで待ってから急に襲いかかる
							activeMonsterLook = dirToPlayer
							if distToPlayer <= 20 then
								session.aiState = "charge_dash"
								session.chargeDir = dirToPlayer
								session.chargePower = 0.8
								session.aiUntil = now + 0.65
								setMonsterStatusLabel("❗ 急襲！", Color3.fromRGB(255, 95, 95))
								V12.playSound(player, "chargeWarn")
							elseif now >= (session.aiUntil or 0) then
								session.aiState = "chase"
								setMonsterStatusLabel("")
							end
						elseif st == "taunt_enrage" then
							if distToPlayer > 2.2 then
								local np = clampToArena(activeMonsterPos + dirToPlayer * (stageDef.speed * 1.32 * dt), 7.5)
								activeMonsterPos = Vector3.new(np.X, activeMonsterBaseY, np.Z)
								activeMonsterLook = dirToPlayer
							end
							if distToPlayer <= 12.0 and now - session.lastMonAtk >= 1.1 then
								session.lastMonAtk = now
								applyPlayerDamageAndKnockback(player, session, math.floor((stageDef.dmg or MONSTER_ATTACK_DMG) * 1.25), activeMonsterPos, 48, 0)
							end
							if now >= (session.aiUntil or 0) then
								session.aiState = "chase"
								setMonsterStatusLabel("")
							end
						else
							-- 視界チェック（正面120度外ならウロウロ探す）
							local dot = activeMonsterLook:Dot(dirToPlayer)
							local inSight = (distToPlayer <= 14) or (dot >= -0.25)
							if not inSight then
								session.wanderAngle = (session.wanderAngle or 0) + (math.random() - 0.5) * 3.0 * dt
								local wDir = Vector3.new(math.cos(session.wanderAngle), 0, math.sin(session.wanderAngle))
								local np = clampToArena(activeMonsterPos + wDir * (stageDef.speed * 0.55 * dt), 8.0)
								activeMonsterPos = Vector3.new(np.X, activeMonsterBaseY, np.Z)
								activeMonsterLook = wDir
								lookTarget = activeMonsterPos + wDir * 10
								if not session.orbitWarned then
									setMonsterStatusLabel("？ 探している…", Color3.fromRGB(220, 220, 255))
								end
							else
								if not session.orbitWarned and now >= (session.shakeOffUntil or 0) then
									setMonsterStatusLabel("")
								end
								if distToPlayer > 2.0 then
									local moveDist = math.min(distToPlayer - 1.6, stageDef.speed * dt)
									local np = clampToArena(activeMonsterPos + dirToPlayer * moveDist, 7.5)
									activeMonsterPos = Vector3.new(np.X, activeMonsterBaseY, np.Z)
									activeMonsterLook = dirToPlayer
								end
								if distToPlayer <= 8.8 and now - session.lastMonAtk >= MONSTER_ATTACK_INTERVAL then
									session.lastMonAtk = now
									applyPlayerDamageAndKnockback(player, session, stageDef.dmg or MONSTER_ATTACK_DMG, activeMonsterPos, 38, 0)
								end
								if now >= (session.nextSpecialAt or 0) then
									session.nextSpecialAt = now + 4.5 + math.random() * 2.5
									local roll = math.random()
									if roll < 0.62 then
										local windup = 0.6 + math.random() * 1.2
										session.aiState = "charge_windup"
										session.chargePower = (windup - 0.6) / 1.2
										session.aiUntil = now + windup
										setMonsterStatusLabel("⚠️ ため中…", Color3.fromRGB(255, 195, 85))
										V12.playSound(player, "chargeWarn")
									else
										session.aiState = "ambush"
										session.aiUntil = now + 2.8
										setMonsterStatusLabel("…じっ", Color3.fromRGB(205, 185, 255))
									end
								end
							end
						end

						-- モデルの描画更新（被弾・引き剥がし・気絶時の揺れ演出）
						if activeMonsterModel and activeMonsterModel.Parent then
							local shakeOffset = Vector3.zero
							if now < (session.hitShakeUntil or 0) or now < (session.shakeOffUntil or 0) then
								local mag = (now < (session.shakeOffUntil or 0)) and 1.4 or 0.7
								shakeOffset = Vector3.new((math.random() * 2 - 1) * mag, 0, (math.random() * 2 - 1) * mag)
							end
							local baseCF = CFrame.lookAt(activeMonsterPos + shakeOffset, Vector3.new(lookTarget.X, activeMonsterPos.Y, lookTarget.Z))
							if session.aiState == "dizzy" then
								baseCF = baseCF * CFrame.Angles(0, math.sin(now * 10) * 0.25, math.sin(now * 8) * 0.14)
							elseif session.aiState == "charge_windup" then
								baseCF = baseCF * CFrame.new(0, -0.5, 0)
							end
							activeMonsterModel:PivotTo(baseCF)
						end
					end
				end
			end
		end
	end)
end)

-- ===== 秘密の一方通行「ワープロード」（最果てゲート開放後に4基地の石板の後ろへ出現）=====
task.spawn(function()
	local WARP_DEST = Vector3.new(902, 4, 0) -- 4年生ゲート（x=917）の手前
	local WARP_LOOK = Vector3.new(917, 4, 0)
	local warpEv = ReplicatedStorage:FindFirstChild("WarpRoadEvent")
	if not warpEv then
		warpEv = Instance.new("RemoteEvent")
		warpEv.Name = "WarpRoadEvent"
		warpEv.Parent = ReplicatedStorage
	end
	local warpFolder = Instance.new("Folder")
	warpFolder.Name = "WarpRoad"
	warpFolder.Parent = world
	local warpRevealed = false
	local warping = {}
	local entrances = {}

	local function buildEntranceForBase(base)
		local st = base.owner and playerState[base.owner] or nil
		local wx = tabletWallX(st)
		local pos = base.center + Vector3.new(wx - 4.2, 4.6, 0)
		local portal = Instance.new("Part")
		portal.Name = "WarpPortal_Base" .. base.index
		portal.Size = Vector3.new(0.8, 9.2, 6.2)
		portal.Position = pos
		portal.Material = Enum.Material.Neon
		portal.Color = Color3.fromRGB(255, 255, 255)
		portal.Transparency = 1 -- 初期は完全に非表示
		portal.Anchored = true
		portal.CanCollide = false
		portal.CanQuery = false
		portal.Parent = warpFolder

		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(235, 245, 255)
		light.Brightness = 0
		light.Range = 18
		light.Parent = portal

		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "光の中に入る"
		prompt.ObjectText = "最果てへの道"
		prompt.HoldDuration = 0.2
		prompt.MaxActivationDistance = 12
		prompt.RequiresLineOfSight = false
		prompt.Enabled = false
		prompt.Parent = portal

		local entry = { base = base, portal = portal, light = light, prompt = prompt }
		table.insert(entrances, entry)

		prompt.Triggered:Connect(function(player)
			if not warpRevealed and not RunService:IsStudio() then return end
			if warping[player] then return end
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if not root or not hum then return end
			warping[player] = true

			-- クライアント側で暗転→白発光＋光の粒＋シュワー音＋その場走り（2秒）
			warpEv:FireClient(player, "warp")
			task.wait(2.0)
			-- 真っ白になった瞬間に4年生ゲート付近へワープ
			if root.Parent then
				root.AssemblyLinearVelocity = Vector3.zero
				root.CFrame = CFrame.lookAt(WARP_DEST, WARP_LOOK)
			end
			task.delay(0.8, function()
				warping[player] = nil
			end)
		end)
	end

	for _, base in ipairs(bases) do
		buildEntranceForBase(base)
	end

	-- 増築で石板壁が後ろにずれた場合に位置を追従させる
	task.spawn(function()
		while true do
			task.wait(2)
			for _, e in ipairs(entrances) do
				local st = e.base.owner and playerState[e.base.owner] or nil
				local wx = tabletWallX(st)
				e.portal.Position = e.base.center + Vector3.new(wx - 4.2, 4.6, 0)
			end
		end
	end)

	function V12.unlockWarpRoad(triggerPlayer)
		if warpRevealed then return end
		warpRevealed = true
		for _, e in ipairs(entrances) do
			TweenService:Create(e.portal, TweenInfo.new(1.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Transparency = 0.2,
			}):Play()
			TweenService:Create(e.light, TweenInfo.new(1.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Brightness = 3.2,
			}):Play()
			e.prompt.Enabled = true
		end
		warpEv:FireAllClients("unlock")
	end

	Players.PlayerAdded:Connect(function(pl)
		warping[pl] = nil
	end)
	Players.PlayerRemoving:Connect(function(pl)
		warping[pl] = nil
	end)

	-- Studioテストプレイ時は最初から全基地の石板裏にワープ入口を表示して入れるようにする
	if RunService:IsStudio() then
		warpRevealed = true
		for _, e in ipairs(entrances) do
			e.portal.Transparency = 0.2
			e.light.Brightness = 3.2
			e.prompt.Enabled = true
		end
	end
end)
