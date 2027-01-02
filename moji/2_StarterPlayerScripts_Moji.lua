-- 文字を盗め！ v12（画面側）
-- v12: 消耗品ボタン（鈴・笛・レーダー・花火）、レーダーの光、
--  金文字ボタン、お金の日本式単位表示（万・億・兆…無量大数）。
--  石碑ヒントの文字はこの画面側で作るので、本人にだけ見える。
-- 置き場所: StarterPlayer > StarterPlayerScripts に LocalScript を作って、この中身を貼る
-- お金・速さの表示、組み合わせ台、図鑑、お店、門の結界、アナウンスを出します。

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local leaderstats = player:WaitForChild("leaderstats")
local money = leaderstats:WaitForChild("お金")
local speed = leaderstats:WaitForChild("速さ")
local remotes = ReplicatedStorage:WaitForChild("MojiRemotes")
local getBaseStateRemote = remotes:WaitForChild("GetBaseState")
local tryCombineRemote = remotes:WaitForChild("TryCombine")
local sellCharRemote = remotes:WaitForChild("SellChar")
local fuseCharsRemote = remotes:WaitForChild("FuseChars")
local getZukanRemote = remotes:WaitForChild("GetZukan")
local openBenchRemote = remotes:WaitForChild("OpenBench")
local announceRemote = remotes:WaitForChild("Announce")
local getShopStateRemote = remotes:WaitForChild("GetShopState")
local buyItemRemote = remotes:WaitForChild("BuyItem")
local openShopRemote = remotes:WaitForChild("OpenShop")
local getGateStateRemote = remotes:WaitForChild("GetGateState")
local openGateRemote = remotes:WaitForChild("OpenGate")
local tradeRequestRemote = remotes:WaitForChild("TradeRequest")
local tradeOfferRemote = remotes:WaitForChild("TradeOffer")
local tradeRespondRemote = remotes:WaitForChild("TradeRespond")
local resetSaveRemote = remotes:WaitForChild("ResetSave")
local gateResetRemote = remotes:WaitForChild("GateReset")
local getStoneHintRemote = remotes:WaitForChild("GetStoneHint")
local stoneHintRemote = remotes:WaitForChild("StoneHint")
local makeWordRemote = remotes:WaitForChild("MakeWord")
local breakWordRemote = remotes:WaitForChild("BreakWord")
local convertPairRemote = remotes:WaitForChild("ConvertPair")
local useItemRemote = remotes:WaitForChild("UseItem")
local gildCharRemote = remotes:WaitForChild("GildChar")
local getItemsRemote = remotes:WaitForChild("GetItems")
local radarMarkersRemote = remotes:WaitForChild("RadarMarkers")
local getCallCharsRemote = remotes:WaitForChild("GetCallChars")
local callCharRemote = remotes:WaitForChild("CallChar")
local playSoundRemote = remotes:WaitForChild("PlaySound")
local bagActionRemote = remotes:WaitForChild("BagAction")
local getDictRemote = remotes:WaitForChild("GetDict")
local buyoutKanjiRemote = remotes:WaitForChild("BuyoutKanji")
local warehouseActionRemote = remotes:WaitForChild("WarehouseAction")
local playSfx -- 後で定義（効果音）

local refreshItemBar -- 後で定義（持ち物表示）
local pocketBarRef, refreshPocketBar -- 後で定義（ポケット5枠）
local openCallPicker -- 後で定義
local toggleBagPanel -- 後で定義
local updatePanelHudVisibility -- 後で定義（ウインドウとボタンの重なり回避）
local gui = Instance.new("ScreenGui")
gui.Name = "MojiGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true -- スマホ横画面で上部バー分だけパネルが潰れるのを防ぐ
gui.Parent = player:WaitForChild("PlayerGui")

local function addCorner(instance, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or 10)
	corner.Parent = instance
	return corner
end

local function makeDisplay(position, text, size, textSize)
	local label = Instance.new("TextLabel")
	label.Size = size or UDim2.new(0, 128, 0, 28)
	label.Position = position
	label.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	label.TextColor3 = Color3.fromRGB(0, 0, 0)
	label.Font = Enum.Font.SourceSansBold
	label.TextSize = textSize or 15
	label.Text = text
	label.Parent = gui
	addCorner(label, 7)
	return label
end

local moneyLabel = makeDisplay(UDim2.new(0, 10, 0, 64), "💰 0", UDim2.new(0, 168, 0, 28), 15)
moneyLabel.TextScaled = true
do
	local mtc = Instance.new("UITextSizeConstraint")
	mtc.MinTextSize = 11
	mtc.MaxTextSize = 15
	mtc.Parent = moneyLabel
	local mpad = Instance.new("UIPadding")
	mpad.PaddingLeft = UDim.new(0, 6)
	mpad.PaddingRight = UDim.new(0, 6)
	mpad.Parent = moneyLabel
end
local speedLabel = makeDisplay(UDim2.new(0, 10, 0, 98), "🏃 速さ 16", UDim2.new(0, 94, 0, 25), 13)

-- お金の表示: 日本式の大きな単位（万〜無量大数）でスッキリ表示。
-- 例: 1234→「1,234」、35000000000000000→「3.5京」、10^62→「100那由多」。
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
local function formatMoney(amount)
	amount = math.floor(math.abs(amount or 0) + 0.5)
	if amount == 0 then
		return "0"
	end
	if amount < 10000 then
		return commaNumber(amount)
	end
	local rem = amount
	local parts = {}
	for _, unit in ipairs(MONEY_UNITS) do
		local unitVal = unit[1]
		if unitVal > 1 then
			local chunk = math.floor((rem + unitVal * 1e-12) / unitVal)
			if chunk >= 1 then
				table.insert(parts, tostring(chunk) .. unit[2])
				rem = rem - chunk * unitVal
				if rem < 0 then rem = 0 end
				if #parts >= 3 then
					break
				end
			end
		elseif #parts < 3 and rem >= 1 and rem >= amount * 1e-12 then
			table.insert(parts, tostring(math.floor(rem + 0.5)))
			break
		end
	end
	if #parts == 0 then
		return commaNumber(amount)
	end
	return table.concat(parts, "")
end

-- 所持金ラベル専用: 日本式の単位で並べた表記（例: 2兆152万）
local function formatMoneyLive(amount, _incomePerSec)
	return formatMoney(amount)
end

local function updateHud()
	local inc = player:GetAttribute("IncomePerSec") or 0
	moneyLabel.Text = "💰 " .. formatMoneyLive(money.Value, inc)
	speedLabel.Text = "🏃 速さ " .. speed.Value
end
money.Changed:Connect(updateHud)
speed.Changed:Connect(updateHud)
player:GetAttributeChangedSignal("IncomePerSec"):Connect(updateHud)
updateHud()

-- アナウンス（画面の上に出るお知らせ）
local announceLabel = Instance.new("TextLabel")
announceLabel.AnchorPoint = Vector2.new(0.5, 0)
announceLabel.Size = UDim2.new(0.56, 0, 0, 50) -- 左のステータス・右のアイコン列と重ならない中央幅
announceLabel.Position = UDim2.new(0.5, 0, 0, 64)
announceLabel.BackgroundColor3 = Color3.fromRGB(40, 40, 70)
announceLabel.BackgroundTransparency = 0.14
announceLabel.TextColor3 = Color3.fromRGB(255, 245, 180)
announceLabel.Font = Enum.Font.SourceSansBold
announceLabel.TextSize = 22
announceLabel.TextWrapped = true
announceLabel.Visible = false
announceLabel.ZIndex = 30 -- ウインドウの上でも読めるように
announceLabel.Parent = gui
addCorner(announceLabel, 14)
local announceSizeConstraint = Instance.new("UISizeConstraint")
announceSizeConstraint.MinSize = Vector2.new(210, 44)
announceSizeConstraint.MaxSize = Vector2.new(540, 122)
announceSizeConstraint.Parent = announceLabel
local announcePadding = Instance.new("UIPadding")
announcePadding.PaddingLeft = UDim.new(0, 10)
announcePadding.PaddingRight = UDim.new(0, 10)
announcePadding.PaddingTop = UDim.new(0, 4)
announcePadding.PaddingBottom = UDim.new(0, 4)
announcePadding.Parent = announceLabel

local announceToken = 0
local function showAnnounce(text)
	announceToken = announceToken + 1
	local token = announceToken
	announceLabel.Text = text
	-- 解説付き（2行）のときは高くして長めに出す。
	-- ガチャ結果はみんな同じものが見える。レアなものは金色で目立たせ、
	-- 10連（3行）は少し小さい文字で全部読めるようにする。
	local lineCount = 1
	for _ in string.gmatch(text, "\n") do
		lineCount = lineCount + 1
	end
	local isLegend = string.find(text, "👼", 1, true) ~= nil
	local isSuper = string.find(text, "🌟超激レア", 1, true) ~= nil
		or string.find(text, "🌟✨", 1, true) ~= nil
	local isEpic = string.find(text, "🟣激レア", 1, true) ~= nil
	if isLegend or isSuper then
		announceLabel.BackgroundColor3 = Color3.fromRGB(255, 205, 60)
		announceLabel.BackgroundTransparency = 0.05
		announceLabel.TextColor3 = Color3.fromRGB(90, 50, 0)
	elseif isEpic then
		announceLabel.BackgroundColor3 = Color3.fromRGB(130, 70, 200)
		announceLabel.BackgroundTransparency = 0.08
		announceLabel.TextColor3 = Color3.fromRGB(255, 240, 255)
	else
		announceLabel.BackgroundColor3 = Color3.fromRGB(40, 40, 70)
		announceLabel.BackgroundTransparency = 0.15
		announceLabel.TextColor3 = Color3.fromRGB(255, 245, 180)
	end
	if text == "ギリギリ回避！" or text == "本から文字が生まれる！"
		or text == "基地へ急げ！" or text == "少し重い…"
		or text == "重い！" or text == "超重い!" or text == "マジか！？" then
		announceLabel.TextSize = 20
		announceLabel.AutomaticSize = Enum.AutomaticSize.X
		announceLabel.Size = UDim2.new(0, 0, 0, 38)
		announceSizeConstraint.MinSize = Vector2.new(0, 38)
		announcePadding.PaddingLeft = UDim.new(0, 8)
		announcePadding.PaddingRight = UDim.new(0, 8)
	else
		announceLabel.AutomaticSize = Enum.AutomaticSize.None
		announceSizeConstraint.MinSize = Vector2.new(210, 44)
		announcePadding.PaddingLeft = UDim.new(0, 10)
		announcePadding.PaddingRight = UDim.new(0, 10)
		announceLabel.TextSize = lineCount >= 3 and 17 or (lineCount == 2 and 20 or 22)
		announceLabel.Size = UDim2.new(0.56, 0, 0,
			lineCount >= 3 and 114 or (lineCount == 2 and 86 or 50))
	end
	announceLabel.Visible = true
	local displayDuration = (text == "基地へ急げ！" or text == "少し重い…"
		or text == "重い！" or text == "超重い!" or text == "マジか！？") and 1.5
		or (text == "ギリギリ回避！") and 1.75
		or (lineCount >= 3 and 8 or (lineCount == 2 and 6 or 3.5))
	task.delay(displayDuration,
		function()
			if announceToken == token then
				announceLabel.Visible = false
			end
		end)
end
announceRemote.OnClientEvent:Connect(showAnnounce)

-- パネル（組み合わせ台・図鑑・お店の共通の枠）
-- スマホ横画面（高さ約360px）でも下部のボタンまで収まるよう、
-- 高さは画面の92%を中央に置き、最小高さは小さくする。
-- 横は画面右側のアイコン列（幅56＋右余白12）の分を予約し、
-- 残りの領域の中央に置く。中心を左へ38pxずらし、幅は画面幅-92px
-- （左余白8px、アイコン列との間隔16px）にして、パネルの右端が
-- お店・図鑑などのアイコンと重ならないようにする。
-- 中身は下端基準（1, -○○）で配置しているので、パネルが縮んでも
-- 「ためす！」ボタンや選択中・結果表示は常に見える。
-- 文字スロット一覧は残りの高さに合わせて縮み、スクロールで見る。
local allPanels = {}
local function makePanel(title, hideHeader, hideClose)
	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Size = UDim2.new(1, -92, 0.92, -38)
	panel.Position = UDim2.new(0.5, -38, 0.5, 19)
	panel.BackgroundColor3 = Color3.fromRGB(255, 250, 235)
	panel.Visible = false
	panel.Parent = gui
	table.insert(allPanels, panel)
	-- ウインドウが開いたら、重なる画面上ボタンを隠す（後で定義）
	panel:GetPropertyChangedSignal("Visible"):Connect(function()
		if updatePanelHudVisibility then
			updatePanelHudVisibility()
		end
	end)
	addCorner(panel, 16)
	local constraint = Instance.new("UISizeConstraint")
	constraint.MaxSize = Vector2.new(780, 640)
	constraint.MinSize = Vector2.new(220, 240)
	constraint.Parent = panel

	if hideHeader then
		return panel, nil
	end

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Size = hideClose and UDim2.new(1, -32, 0, 52) or UDim2.new(1, -70, 0, 52)
	titleLabel.Position = UDim2.new(0, 16, 0, 6)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.SourceSansBold
	titleLabel.TextSize = 28
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.TextColor3 = Color3.fromRGB(60, 40, 90)
	titleLabel.Text = title
	titleLabel.Parent = panel

	if not hideClose then
		local closeButton = Instance.new("TextButton")
		closeButton.Size = UDim2.new(0, 48, 0, 48)
		closeButton.Position = UDim2.new(1, -58, 0, 8)
		closeButton.BackgroundColor3 = Color3.fromRGB(230, 90, 90)
		closeButton.TextColor3 = Color3.fromRGB(255, 255, 255)
		closeButton.Font = Enum.Font.SourceSansBold
		closeButton.TextSize = 26
		closeButton.Text = "×"
		closeButton.Parent = panel
		addCorner(closeButton, 12)
		closeButton.MouseButton1Click:Connect(function()
			panel.Visible = false
		end)
	end
	return panel, titleLabel
end

local function makeButton(parent, size, position, text, color)
	local button = Instance.new("TextButton")
	button.Size = size
	button.Position = position
	button.BackgroundColor3 = color
	button.TextColor3 = Color3.fromRGB(255, 255, 255)
	button.Font = Enum.Font.SourceSansBold
	button.TextSize = 22
	button.TextWrapped = true
	button.Text = text
	button.Parent = parent
	addCorner(button, 12)
	return button
end


-- スクロール一覧の共通設定。
-- CanvasSizeの横幅を0にすると中身の幅が潰れてスクロール判定が
-- おかしくなることがあるため、横は枠いっぱい（1, 0）、
-- 縦はレイアウトの実寸に自動で合わせる。
-- スマホではボタンやラベルの上からドラッグしても
-- スクロールできるよう、子要素のドラッグを手動で拾う。
local function setupScroll(frame, layout)
	frame.Active = true
	frame.ScrollingEnabled = true
	frame.ScrollingDirection = Enum.ScrollingDirection.Y
	frame.ScrollBarThickness = 14
	frame.ScrollBarImageColor3 = Color3.fromRGB(120, 90, 180)
	frame.AutomaticCanvasSize = Enum.AutomaticSize.Y
	frame.CanvasSize = UDim2.new(1, 0, 0, 0)
	frame.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
	local function syncCanvas()
		frame.CanvasSize = UDim2.new(1, 0, 0,
			layout.AbsoluteContentSize.Y + 12)
	end
	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(syncCanvas)
	task.defer(syncCanvas)
end

local function makeDragScrollable(child, frame)
	child.Active = true -- ドラッグ入力をここで受けて手動スクロールする
	local dragging = nil
	local lastY = 0
	local moved = 0
	child.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = input
			lastY = input.Position.Y
			moved = 0
		end
	end)
	child.InputChanged:Connect(function(input)
		if dragging and input == dragging then
			local dy = input.Position.Y - lastY
			lastY = input.Position.Y
			moved = moved + math.abs(dy)
			if moved > 14 then
				child:SetAttribute("DraggedAt", os.clock())
				local maxY = math.max(0,
					frame.AbsoluteCanvasSize.Y - frame.AbsoluteWindowSize.Y)
				local newY = math.clamp(frame.CanvasPosition.Y - dy, 0, maxY)
				frame.CanvasPosition = Vector2.new(0, newY)
			end
		end
	end)
	child.InputEnded:Connect(function(input)
		if input == dragging then
			dragging = nil
		end
	end)
end

local function wasDragged(child)
	local at = child:GetAttribute("DraggedAt")
	return at ~= nil and os.clock() - at < 0.3
end

-- ===== 組み合わせ台パネル =====
-- ヘッダー（タイトル・×ボタン・説明行）を省き、一覧エリアを最大化。開閉は右端アイコンのトグル。
local benchPanel = makePanel("", true)

-- 集めた文字のタブ: 全部（金額の高い順）とエリアごと。
-- タブを切り替えても選んだ文字はそのまま（違うエリア同士も組み合わせられる）。
local BENCH_AREA_NAMES = { "全部", "ひらがな", "1年生", "2年生", "3年生",
	"4年生", "5年生", "6年生", "最果て", "ABC", "ABC奥", "カタカナ" }
local benchTab = 0 -- 0=全部、1〜8=エリア
local benchTabButtons = {}
local lastBenchState = nil
local renderBench -- 後で定義
local benchTabRow = Instance.new("Frame")
benchTabRow.Size = UDim2.new(1, -24, 0, 30)
benchTabRow.Position = UDim2.new(0, 12, 0, 8)
benchTabRow.BackgroundTransparency = 1
benchTabRow.Parent = benchPanel
for tabIndex = 0, 11 do
	local tabButton = Instance.new("TextButton")
	tabButton.Size = UDim2.new(1 / 12, -2, 1, 0)
	tabButton.Position = UDim2.new(tabIndex / 12, 1, 0, 0)
	tabButton.BackgroundColor3 = Color3.fromRGB(190, 175, 220)
	tabButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	tabButton.Font = Enum.Font.SourceSansBold
	tabButton.TextSize = 13
	tabButton.TextScaled = true
	tabButton.TextWrapped = true
	tabButton.Text = BENCH_AREA_NAMES[tabIndex + 1]
	local tabTextConstraint = Instance.new("UITextSizeConstraint")
	tabTextConstraint.MinTextSize = 8
	tabTextConstraint.MaxTextSize = 13
	tabTextConstraint.Parent = tabButton
	tabButton.Parent = benchTabRow
	addCorner(tabButton, 6)
	benchTabButtons[tabIndex] = tabButton
	local chosenTab = tabIndex
	tabButton.MouseButton1Click:Connect(function()
		benchTab = chosenTab
		if renderBench and lastBenchState then
			renderBench(lastBenchState, true) -- 選択は保持したまま切り替える
		end
	end)
end

local slotFrame = Instance.new("ScrollingFrame")
slotFrame.Size = UDim2.new(1, -24, 1, -168)
slotFrame.Position = UDim2.new(0, 12, 0, 42)
slotFrame.BackgroundColor3 = Color3.fromRGB(245, 238, 220)
slotFrame.BorderSizePixel = 0
slotFrame.Parent = benchPanel
addCorner(slotFrame, 10)
local slotLayout = Instance.new("UIGridLayout")
slotLayout.CellSize = UDim2.new(0, 72, 0, 50)
slotLayout.CellPadding = UDim2.new(0, 5, 0, 5)
slotLayout.Parent = slotFrame
setupScroll(slotFrame, slotLayout)

local selectedLabel = Instance.new("TextLabel")
selectedLabel.Size = UDim2.new(1, -24, 0, 24)
selectedLabel.Position = UDim2.new(0, 12, 1, -124)
selectedLabel.BackgroundTransparency = 1
selectedLabel.Font = Enum.Font.SourceSansBold
selectedLabel.TextSize = 17
selectedLabel.TextColor3 = Color3.fromRGB(60, 40, 90)
selectedLabel.Text = "選んだ文字：なし"
selectedLabel.TextWrapped = true
selectedLabel.TextXAlignment = Enum.TextXAlignment.Left
selectedLabel.Parent = benchPanel

local resultLabel = Instance.new("TextLabel")
resultLabel.Size = UDim2.new(1, -24, 0, 22)
resultLabel.Position = UDim2.new(0, 12, 1, -98)
resultLabel.BackgroundTransparency = 1
resultLabel.Font = Enum.Font.SourceSansBold
resultLabel.TextSize = 15
resultLabel.TextWrapped = true
resultLabel.TextColor3 = Color3.fromRGB(180, 90, 20)
resultLabel.Text = ""
resultLabel.TextXAlignment = Enum.TextXAlignment.Left
resultLabel.Parent = benchPanel

local selected = {} -- 選んだスロット番号（順番つき）
local selectedVariants = {} -- v16: 選択済みひらがなの切替結果（は→ば→ぱ 等）
local HIRAGANA_VARIANTS = {
	["か"] = { "か", "が" }, ["き"] = { "き", "ぎ" }, ["く"] = { "く", "ぐ" }, ["け"] = { "け", "げ" }, ["こ"] = { "こ", "ご" },
	["さ"] = { "さ", "ざ" }, ["し"] = { "し", "じ" }, ["す"] = { "す", "ず" }, ["せ"] = { "せ", "ぜ" }, ["そ"] = { "そ", "ぞ" },
	["た"] = { "た", "だ" }, ["ち"] = { "ち", "ぢ" }, ["つ"] = { "つ", "っ", "づ" }, ["て"] = { "て", "で" }, ["と"] = { "と", "ど" },
	["は"] = { "は", "ば", "ぱ" }, ["ひ"] = { "ひ", "び", "ぴ" }, ["ふ"] = { "ふ", "ぶ", "ぷ" }, ["へ"] = { "へ", "べ", "ぺ" }, ["ほ"] = { "ほ", "ぼ", "ぽ" },
	["あ"] = { "あ", "ぁ" }, ["い"] = { "い", "ぃ" }, ["う"] = { "う", "ぅ" }, ["え"] = { "え", "ぇ" }, ["お"] = { "お", "ぉ" },
	["や"] = { "や", "ゃ" }, ["ゆ"] = { "ゆ", "ゅ" }, ["よ"] = { "よ", "ょ" }, ["わ"] = { "わ", "ゎ" },
}
local function cycleHiragana(baseChar, currentChar)
	local list = HIRAGANA_VARIANTS[baseChar]
	if not list then return currentChar end
	for idx, v in ipairs(list) do
		if v == currentChar then
			return list[(idx % #list) + 1]
		end
	end
	return list[1]
end
local selectedChipsRow = Instance.new("ScrollingFrame")
selectedChipsRow.Size = UDim2.new(1, -24, 0, 28)
selectedChipsRow.Position = UDim2.new(0, 12, 1, -150)
selectedChipsRow.BackgroundTransparency = 1
selectedChipsRow.BorderSizePixel = 0
selectedChipsRow.ScrollingDirection = Enum.ScrollingDirection.X
selectedChipsRow.ScrollBarThickness = 2
selectedChipsRow.AutomaticCanvasSize = Enum.AutomaticSize.X
selectedChipsRow.CanvasSize = UDim2.new(0, 0, 1, 0)
selectedChipsRow.Parent = benchPanel
local selectedChipsLayout = Instance.new("UIListLayout")
selectedChipsLayout.FillDirection = Enum.FillDirection.Horizontal
selectedChipsLayout.Padding = UDim.new(0, 4)
selectedChipsLayout.Parent = selectedChipsRow
local slotButtons = {} -- [スロット番号] = ボタン
local slotChars = {} -- [スロット番号] = 文字
local slotSellPrices = {} -- [スロット番号] = 売値
local slotIsWord = {} -- [スロット番号] = 壊せる言葉かどうか
local slotDecomposeInfo = {} -- [スロット番号] = 分解情報（合成した言葉だけ。必要なスパナ等）
local slotGilded = {} -- [スロット番号] = 金文字かどうか
local slotPairEn = {} -- [スロット番号] = 対の英語（対変換できる日本語だけ）
local gildTabletMode = false -- 次に押した石板を金色にする
local selectedTablet = nil -- 選んだ石板データ
local tabletButtons = {} -- [石板ID] = ボタン
local tabletBaseColors = {} -- [石板ID] = 元の背景色
local pendingBreakTablet = nil -- 石板を壊す確認待ちのID
local pendingBreakSlot = nil -- 分解の確認待ちのスロット番号
local pendingAction = nil -- 売る・捨てるの確認待ち { index, mode }
local pendingPairConvert = nil -- 対変換の確認待ちのスロット番号
local pairButton = nil -- 後で作る（refreshSelectionから見た目を変える）

local function refreshSelection()
	for _, ch in ipairs(selectedChipsRow:GetChildren()) do
		if ch:IsA("GuiObject") then ch:Destroy() end
	end
	if selectedTablet then
		selectedLabel.Text = "🪨「" .. selectedTablet.text .. "」（石板）"
	elseif #selected == 0 then
		selectedLabel.Text = "選んだ文字：なし"
	else
		local names = {}
		for pos, index in ipairs(selected) do
			local baseCh = slotChars[index] or "?"
			local dispCh = selectedVariants[pos] or baseCh
			selectedVariants[pos] = dispCh
			table.insert(names, dispCh)
			-- 選択済み枠のチップ: タップで濁点/半濁点/小文字を循環切替、×で解除
			local chip = Instance.new("Frame")
			chip.Size = UDim2.new(0, HIRAGANA_VARIANTS[baseCh] and 50 or 38, 1, 0)
			chip.BackgroundColor3 = HIRAGANA_VARIANTS[baseCh] and Color3.fromRGB(255, 175, 70) or Color3.fromRGB(160, 130, 220)
			chip.LayoutOrder = pos
			chip.Parent = selectedChipsRow
			addCorner(chip, 6)
			local chBtn = makeButton(chip, UDim2.new(1, -18, 1, 0), UDim2.new(0, 0, 0, 0), dispCh, Color3.fromRGB(0, 0, 0))
			chBtn.BackgroundTransparency = 1
			chBtn.TextSize = 15
			chBtn.MouseButton1Click:Connect(function()
				if HIRAGANA_VARIANTS[baseCh] then
					selectedVariants[pos] = cycleHiragana(baseCh, selectedVariants[pos] or baseCh)
					refreshSelection()
				end
			end)
			local rmBtn = makeButton(chip, UDim2.new(0, 18, 1, 0), UDim2.new(1, -18, 0, 0), "×", Color3.fromRGB(210, 80, 80))
			rmBtn.TextSize = 12
			rmBtn.MouseButton1Click:Connect(function()
				table.remove(selected, pos)
				table.remove(selectedVariants, pos)
				refreshSelection()
			end)
		end
		selectedLabel.Text = "「" .. table.concat(names, "") .. "」（" .. #selected .. "個）"
		-- 対変換できる日本語を1個選んだら、対の英語を見せる
		if #selected == 1 and slotPairEn[selected[1]] then
			selectedLabel.Text = selectedLabel.Text .. "　🔄「"
				.. slotPairEn[selected[1]] .. "」にできるよ"
		end
	end
	-- 対変換ボタンは下段左にコンパクト表示（アイコンなし）。
	-- 変換できる日本語を1個選んだときだけ明るく光らせる。
	if pairButton then
		if #selected == 1 and slotPairEn[selected[1]] then
			if pendingPairConvert ~= selected[1] then
				pendingPairConvert = nil
			end
			pairButton.BackgroundColor3 = Color3.fromRGB(240, 130, 30)
			pairButton.TextColor3 = Color3.fromRGB(255, 255, 255)
			pairButton.Text = pendingPairConvert == selected[1]
				and ("確定→" .. slotPairEn[selected[1]])
				or ("対変換:" .. slotPairEn[selected[1]])
		else
			pendingPairConvert = nil
			pairButton.BackgroundColor3 = Color3.fromRGB(190, 185, 200)
			pairButton.TextColor3 = Color3.fromRGB(90, 80, 110)
			pairButton.Text = "対変換"
		end
	end
	for index, button in pairs(slotButtons) do
		local order = nil
		for position, selectedIndex in ipairs(selected) do
			if selectedIndex == index then
				order = position
				break
			end
		end
		if order then
			button.BackgroundColor3 = Color3.fromRGB(255, 160, 60)
			button.Text = '<font size="11">[' .. order .. ']</font> ' .. (button:GetAttribute("BaseText") or "?")
		else
			button.BackgroundColor3 = slotGilded[index]
				and Color3.fromRGB(230, 180, 60)
				or Color3.fromRGB(150, 120, 220)
			button.Text = button:GetAttribute("BaseText") or "?"
		end
	end
	for tabletId, button in pairs(tabletButtons) do
		if selectedTablet and selectedTablet.id == tabletId then
			button.BackgroundColor3 = Color3.fromRGB(255, 160, 60)
		else
			button.BackgroundColor3 = tabletBaseColors[tabletId]
				or Color3.fromRGB(130, 130, 140)
		end
	end
end

local resultLockUntil = 0
local function setResultMessage(msg, lockSec)
	resultLabel.Text = msg
	resultLockUntil = os.clock() + (lockSec or 2.5)
end

function renderBench(state, keepSelection)
	lastBenchState = state
	for _, child in ipairs(slotFrame:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	slotButtons = {}
	tabletButtons = {}
	tabletBaseColors = {}
	if not keepSelection then
		slotChars = {}
		slotSellPrices = {}
		slotIsWord = {}
		slotDecomposeInfo = {}
		pendingBreakSlot = nil
		selectedTablet = nil
		pendingBreakTablet = nil
		slotGilded = {}
		slotPairEn = {}
		pendingPairConvert = nil
		selected = {}
		selectedVariants = {}
		pendingAction = nil
	end
	-- タブの色と個数（全部＋エリアごと）
	local tabCounts = { [0] = #state.slots + #(state.tablets or {}) }
	for _, slot in ipairs(state.slots) do
		local zone = slot.zoneIndex or 0
		tabCounts[zone] = (tabCounts[zone] or 0) + 1
	end
	for _, tablet in ipairs(state.tablets or {}) do
		local zone = tablet.zoneIndex or 0
		tabCounts[zone] = (tabCounts[zone] or 0) + 1
	end
	for tabIndex = 0, 11 do
		local tabButton = benchTabButtons[tabIndex]
		tabButton.Text = BENCH_AREA_NAMES[tabIndex + 1]
			.. "\n" .. (tabCounts[tabIndex] or 0) .. "個"
		tabButton.BackgroundColor3 = tabIndex == benchTab
			and Color3.fromRGB(240, 160, 60)
			or Color3.fromRGB(190, 175, 220)
	end
	if os.clock() >= resultLockUntil then
		if #state.slots == 0 and #(state.tablets or {}) == 0 then
			resultLabel.Text = "まだ文字がないよ。卵を盗んで集めよう！"
		else
			resultLabel.Text = ""
		end
	end
	-- 集めた文字と石板を混ぜて、もらえる金額の高い順に並べる。
	-- エリアタブではそのエリアで取れる文字だけ出す。
	local benchEntries = {}
	for _, slot in ipairs(state.slots) do
		if benchTab == 0 or (slot.zoneIndex or 0) == benchTab then
			table.insert(benchEntries,
				{ slot = slot, income = slot.income or 0,
					name = slot.char or "" })
		end
	end
	for _, tablet in ipairs(state.tablets or {}) do
		if benchTab == 0 or (tablet.zoneIndex or 0) == benchTab then
			table.insert(benchEntries,
				{ tablet = tablet, income = tablet.income or 0,
					name = tablet.text or "" })
		end
	end
	table.sort(benchEntries, function(a, b)
		if a.income ~= b.income then
			return a.income > b.income
		end
		return a.name < b.name
	end)
	if #benchEntries == 0
		and (#state.slots + #(state.tablets or {})) > 0 then
		resultLabel.Text = BENCH_AREA_NAMES[benchTab + 1]
			.. "エリアの文字はまだないよ"
	end
	for entryIndex, entry in ipairs(benchEntries) do
	if entry.slot then
		local slot = entry.slot
		local button = Instance.new("TextButton")
		button.LayoutOrder = entryIndex
		button.BackgroundColor3 = slot.hatched
			and Color3.fromRGB(150, 120, 220)
			or Color3.fromRGB(180, 180, 180)
		button.TextColor3 = Color3.fromRGB(255, 255, 255)
		button.Font = Enum.Font.SourceSansBold
		button.TextSize = 16
		button.RichText = true
		button.TextWrapped = true
		makeDragScrollable(button, slotFrame)
		local safeChar = tostring(slot.char or ""):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
		local baseText = '<font size="22">' .. safeChar .. '</font>'
			.. '\n<font size="12">💰' .. formatMoney(slot.income) .. '/秒</font>'
		button.Text = baseText
		button:SetAttribute("BaseText", baseText)
		button.Parent = slotFrame
		addCorner(button, 10)
		slotButtons[slot.index] = button
		slotChars[slot.index] = slot.char
		slotSellPrices[slot.index] = slot.sellPrice or 0
		slotIsWord[slot.index] = slot.isWord == true
		slotDecomposeInfo[slot.index] = slot.decompose
		slotGilded[slot.index] = slot.gilded == true
		slotPairEn[slot.index] = slot.pairEn
		if slot.hatched then
			button.MouseButton1Click:Connect(function()
				if wasDragged(button) then
					return -- スクロールのドラッグだった
				end
				-- 選ばれていたら外す、なければ追加（最大4個）
				for position, selectedIndex in ipairs(selected) do
					if selectedIndex == slot.index then
						table.remove(selected, position)
						table.remove(selectedVariants, position)
						refreshSelection()
						return
					end
				end
				pendingAction = nil
				pendingPairConvert = nil
				selectedTablet = nil
				pendingBreakTablet = nil
				if #selected >= 64 then
					resultLabel.Text = "並べられるのは64文字までだよ"
					return
				end
				table.insert(selected, slot.index)
				refreshSelection()
			end)
		end
	else
		-- 石板も一覧で選んで「分解」「金文字」ボタンで操作できるようにする
		local tablet = entry.tablet
		local baseColor = tablet.gilded
			and Color3.fromRGB(255, 205, 70)
			or (tablet.gold and Color3.fromRGB(220, 170, 50)
				or Color3.fromRGB(130, 130, 140))
		local button = Instance.new("TextButton")
		button.LayoutOrder = entryIndex
		button.BackgroundColor3 = baseColor
		button.TextColor3 = Color3.fromRGB(255, 255, 255)
		button.Font = Enum.Font.SourceSansBold
		button.TextSize = 14
		button.RichText = true
		button.TextWrapped = true
		local safeTablet = tostring(tablet.text or ""):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
		button.Text = '<font size="15">🪨' .. safeTablet .. '</font>'
			.. '\n<font size="12">💰' .. formatMoney(tablet.income) .. '/秒</font>'
		button.Parent = slotFrame
		addCorner(button, 10)
		makeDragScrollable(button, slotFrame)
		tabletButtons[tablet.id] = button
		tabletBaseColors[tablet.id] = baseColor
		button.MouseButton1Click:Connect(function()
			if wasDragged(button) then
				return
			end
			if gildTabletMode then
				gildTabletMode = false
				local ok, result = pcall(function()
					return gildCharRemote:InvokeServer("tablet", tablet.id)
				end)
				local message = ok and result and result.message
					or "通信に失敗しちゃった。もう一度ためしてね"
				if ok and result and result.itemCounts
					and refreshItemBar then
					refreshItemBar(result.itemCounts)
				end
				refreshBench()
				resultLabel.Text = message
				return
			end
			if selectedTablet and selectedTablet.id == tablet.id then
				selectedTablet = nil
				pendingBreakTablet = nil
				resultLabel.Text = ""
			else
				selected = {}
				selectedVariants = {}
				pendingAction = nil
				pendingBreakSlot = nil
				pendingPairConvert = nil
				pendingBreakTablet = nil
				selectedTablet = tablet
				resultLabel.Text = "🪨「" .. tablet.text
					.. "」を選んだよ。「分解」を押して戻せるよ"
			end
			refreshSelection()
		end)
	end
	end
	refreshSelection()
end

local function refreshBench()
	local ok, state = pcall(function()
		return getBaseStateRemote:InvokeServer()
	end)
	if not ok or not state then
		resultLabel.Text = "読み込みに失敗しちゃった。もう一度開いてね"
		return
	end
	renderBench(state, false)
end

local function styleCompactBenchButton(button)
	button.TextSize = 15
	button.TextScaled = true
	button.TextWrapped = false
	local corner = button:FindFirstChildOfClass("UICorner")
	if corner then
		corner.CornerRadius = UDim.new(0, 8)
	end
	local tc = Instance.new("UITextSizeConstraint")
	tc.MinTextSize = 10
	tc.MaxTextSize = 15
	tc.Parent = button
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 3)
	pad.PaddingRight = UDim.new(0, 3)
	pad.PaddingTop = UDim.new(0, 2)
	pad.PaddingBottom = UDim.new(0, 2)
	pad.Parent = button
	return button
end

local tryButton = styleCompactBenchButton(makeButton(benchPanel, UDim2.new(0.184, 0, 0, 32),
	UDim2.new(0.796, 0, 1, -74), "ためす",
	Color3.fromRGB(90, 180, 90)))
tryButton.MouseButton1Click:Connect(function()
	if #selected < 2 then
		setResultMessage("ためす文字を2個以上選んでね", 2.2)
		return
	end
	local ok, result = pcall(function()
		return tryCombineRemote:InvokeServer(selected, selectedVariants)
	end)
	if not ok or not result then
		setResultMessage("通信に失敗しちゃった。もう一度ためしてね", 2.2)
		return
	end
	if playSfx then
		playSfx(result.success and "combine" or "fail")
	end
	local message = result.message
	refreshBench()
	setResultMessage(message, 2.5)
end)


-- ならべる: 順番そのまま言葉・石板になる（上限64文字）
local wordButton = styleCompactBenchButton(makeButton(benchPanel, UDim2.new(0.184, 0, 0, 32),
	UDim2.new(0.602, 0, 1, -74), "ならべる",
	Color3.fromRGB(110, 130, 160)))
wordButton.MouseButton1Click:Connect(function()
	if #selected < 1 then
		setResultMessage("文字を並べてね", 2.2)
		return
	end
	local ok, result = pcall(function()
		return makeWordRemote:InvokeServer(selected)
	end)
	if not ok or not result then
		setResultMessage("通信に失敗しちゃった。もう一度ためしてね", 2.2)
		return
	end
	if playSfx and result.success then
		playSfx("combine")
		end
	local message = result.message
	refreshBench()
	setResultMessage(message, 2.5)
end)

local fuseButton = styleCompactBenchButton(makeButton(benchPanel, UDim2.new(0.184, 0, 0, 32),
	UDim2.new(0.796, 0, 1, -38), "合体",
	Color3.fromRGB(200, 120, 220)))
fuseButton.MouseButton1Click:Connect(function()
	if #selected < 2 then
		setResultMessage("合体させる文字を2個以上選んでね", 2.2)
		return
	end
	local ok, result = pcall(function()
		return fuseCharsRemote:InvokeServer(selected)
	end)
	if not ok or not result then
		setResultMessage("通信に失敗しちゃった。もう一度ためしてね", 2.2)
		return
	end
	if playSfx then
		playSfx(result.success and "combine" or "fail")
	end
	local message = result.message
	refreshBench()
	setResultMessage(message, 2.5)
end)

-- 売る・捨てるは誤操作防止に2回押し（1回目で確認表示）
local function sellOrDiscard(mode)
	if #selected ~= 1 then
		resultLabel.Text = (mode == "sell" and "売る" or "捨てる")
			.. "文字を1個選んでね"
		return
	end
	local index = selected[1]
	if not pendingAction or pendingAction.index ~= index
		or pendingAction.mode ~= mode then
		pendingAction = { index = index, mode = mode }
		if mode == "sell" then
			resultLabel.Text = "「" .. (slotChars[index] or "?") .. "」を💰"
				.. formatMoney(slotSellPrices[index] or 0)
				.. "円で売る？もう一度「売る」を押してね"
		else
			resultLabel.Text = "「" .. (slotChars[index] or "?")
				.. "」を捨てる？もう一度「捨てる」を押してね"
		end
		return
	end
	pendingAction = nil
	local ok, result = pcall(function()
		return sellCharRemote:InvokeServer(index, mode)
	end)
	if not ok or not result then
		resultLabel.Text = "通信に失敗しちゃった。もう一度ためしてね"
		return
	end
	local message = result.message
	refreshBench()
	setResultMessage(message, 2.5)
end

local sellButton = styleCompactBenchButton(makeButton(benchPanel, UDim2.new(0.184, 0, 0, 32),
	UDim2.new(0.214, 0, 1, -74), "売る",
	Color3.fromRGB(230, 160, 60)))
sellButton.MouseButton1Click:Connect(function()
	sellOrDiscard("sell")
end)

local discardButton = styleCompactBenchButton(makeButton(benchPanel, UDim2.new(0.184, 0, 0, 32),
	UDim2.new(0.214, 0, 1, -38), "捨てる",
	Color3.fromRGB(170, 120, 120)))
discardButton.MouseButton1Click:Connect(function()
	sellOrDiscard("discard")
end)

local breakButton = styleCompactBenchButton(makeButton(benchPanel, UDim2.new(0.184, 0, 0, 32),
	UDim2.new(0.602, 0, 1, -38), "分解",
	Color3.fromRGB(150, 120, 90)))
breakButton.MouseButton1Click:Connect(function()
	if selectedTablet then
		local tablet = selectedTablet
		local info = tablet.decompose
		if info and not info.wrenchOwned then
			resultLabel.Text = "🔧 石板「" .. tablet.text
				.. "」の分解には「" .. info.wrenchName
				.. "」が必要だよ。お店で💰"
				.. formatMoney(info.wrenchPrice)
				.. "円で買えるよ（2回使える）"
			return
		end
		if info and pendingBreakTablet ~= tablet.id then
			pendingBreakTablet = tablet.id
			resultLabel.Text = "🧩 石板「" .. tablet.text
				.. "」を🔧" .. info.wrenchName .. "（残り"
				.. (info.wrenchUses or 0) .. "回）"
				.. "で分解する？もう一度「分解」を押してね（材料が戻るよ）"
			return
		end
		pendingBreakTablet = nil
		selectedTablet = nil
		local ok, result = pcall(function()
			return breakWordRemote:InvokeServer("tablet", tablet.id)
		end)
		local message = ok and result and result.message
			or "通信に失敗しちゃった。もう一度ためしてね"
		refreshBench()
		setResultMessage(message, 2.5)
		return
	end
	if #selected ~= 1 or not slotIsWord[selected[1]] then
		setResultMessage("分解できる言葉・石板を1個選んでね", 2.2)
		return
	end
	local index = selected[1]
	local info = slotDecomposeInfo[index]
	if info and not info.wrenchOwned then
		-- スパナを持っていないと分解できない
		setResultMessage("🔧 「" .. (slotChars[index] or "?")
			.. "」の分解には「" .. info.wrenchName
			.. "」が必要だよ。お店で💰"
			.. formatMoney(info.wrenchPrice)
			.. "円で買えるよ（2回使える）", 2.5)
		return
	end
	if info and pendingBreakSlot ~= index then
		-- 合成した文字の分解は、使うスパナを見せて確認する
		pendingBreakSlot = index
		setResultMessage("🧩 「" .. (slotChars[index] or "?")
			.. "」を🔧" .. info.wrenchName .. "（残り"
			.. (info.wrenchUses or 0) .. "回）"
			.. "で分解する？もう一度「分解」を押してね（材料が戻るよ）", 2.5)
		return
	end
	pendingBreakSlot = nil
	local ok, result = pcall(function()
		return breakWordRemote:InvokeServer("slot", index)
	end)
	local message = ok and result and result.message
		or "通信に失敗しちゃった。もう一度ためしてね"
	refreshBench()
	setResultMessage(message, 2.5)
end)

-- 金文字化: 文字または石板を1個選んで押す。選んでいなければ石板モードになる
local gildButton = styleCompactBenchButton(makeButton(benchPanel, UDim2.new(0.184, 0, 0, 32),
	UDim2.new(0.408, 0, 1, -38), "金文字",
	Color3.fromRGB(220, 170, 50)))
gildButton.MouseButton1Click:Connect(function()
	if selectedTablet then
		gildTabletMode = false
		local tablet = selectedTablet
		selectedTablet = nil
		local ok, result = pcall(function()
			return gildCharRemote:InvokeServer("tablet", tablet.id)
		end)
		local message = ok and result and result.message
			or "通信に失敗しちゃった。もう一度ためしてね"
		if ok and result and result.itemCounts and refreshItemBar then
			refreshItemBar(result.itemCounts) 
		end
		refreshBench()
		setResultMessage(message, 2.5)
	elseif #selected == 1 then
		gildTabletMode = false
		local ok, result = pcall(function()
			return gildCharRemote:InvokeServer("slot", selected[1])
		end)
		local message = ok and result and result.message
			or "通信に失敗しちゃった。もう一度ためしてね"
		if ok and result and result.itemCounts and refreshItemBar then
			refreshItemBar(result.itemCounts)
		end
		refreshBench()
		setResultMessage(message, 2.5)
	else
		gildTabletMode = true
		resultLabel.Text = "✨ 金色にする石板を押してね"
			.. "（文字は1個選んでから「金文字」）"
	end
end)

local closeOtherMainPanels -- 後で定義（bench / zukan / shop を相互排他にする）
local function openBench()
	if closeOtherMainPanels then
		closeOtherMainPanels(benchPanel)
	end
	benchPanel.Visible = true
	refreshBench()
end
openBenchRemote.OnClientEvent:Connect(openBench)

-- 台を開いたまま卵が孵化しても文字が出てくるよう、
-- 選択していない間は定期的にリストを更新する
task.spawn(function()
	while true do
		task.wait(2)
		if benchPanel.Visible and #selected == 0 and not selectedTablet and not pendingBreakTablet then
			refreshBench()
		end
	end
end)


-- ===== あげる・こうかん =====
-- 台で1個選んで相手を選ぶと申し込みが届く。
-- 受けた側はポップアップで承諾／断る。こうかんは自分の文字も選ぶ。
local tradeMode = nil -- "gift" / "trade"
local tradeIndex = nil

local pickerPanel, pickerTitle = makePanel("相手を選んでね")
local pickerList = Instance.new("ScrollingFrame")
pickerList.Size = UDim2.new(1, -32, 1, -84)
pickerList.Position = UDim2.new(0, 16, 0, 66)
pickerList.BackgroundColor3 = Color3.fromRGB(245, 238, 220)
pickerList.BorderSizePixel = 0
pickerList.Parent = pickerPanel
addCorner(pickerList, 12)
local pickerLayout = Instance.new("UIListLayout")
pickerLayout.Padding = UDim.new(0, 6)
pickerLayout.Parent = pickerList
setupScroll(pickerList, pickerLayout)

local function openPicker(mode)
	if #selected ~= 1 then
		resultLabel.Text = (mode == "gift" and "あげる" or "こうかんする")
			.. "文字を1個選んでね"
		return
	end
	tradeMode = mode
	tradeIndex = selected[1]
	pickerTitle.Text = "「" .. (slotChars[tradeIndex] or "?") .. "」を"
		.. (mode == "gift" and "あげる相手" or "こうかんする相手")
	for _, child in ipairs(pickerList:GetChildren()) do
		if child:IsA("TextButton") or child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	local others = {}
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= player then
			table.insert(others, other)
		end
	end
	if #others == 0 then
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(1, -16, 0, 48)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.SourceSansBold
		label.TextSize = 22
		label.TextColor3 = Color3.fromRGB(120, 100, 140)
		label.Text = "いま他の人がいないよ"
		label.Parent = pickerList
	end
	for _, other in ipairs(others) do
		local button = makeButton(pickerList, UDim2.new(1, -16, 0, 52),
			UDim2.new(0, 0, 0, 0), "👤 " .. other.DisplayName,
			Color3.fromRGB(90, 160, 220))
		makeDragScrollable(button, pickerList)
		button.MouseButton1Click:Connect(function()
			if wasDragged(button) then
				return
			end
			local ok, result = pcall(function()
				return tradeRequestRemote:InvokeServer(
					tradeMode, tradeIndex, other.UserId)
			end)
			pickerPanel.Visible = false
			if ok and result then
				resultLabel.Text = result.message
				if result.success then
					benchPanel.Visible = false
					showAnnounce(result.message)
				end
			else
				resultLabel.Text = "通信に失敗しちゃった。もう一度ためしてね"
			end
		end)
	end
	pickerPanel.Visible = true
end

local giftButton = styleCompactBenchButton(makeButton(benchPanel, UDim2.new(0.184, 0, 0, 32),
	UDim2.new(0.02, 0, 1, -38), "あげる",
	Color3.fromRGB(240, 130, 170)))
giftButton.MouseButton1Click:Connect(function()
	openPicker("gift")
end)

local tradeButton = styleCompactBenchButton(makeButton(benchPanel, UDim2.new(0.184, 0, 0, 32),
	UDim2.new(0.02, 0, 1, -74), "こうかん",
	Color3.fromRGB(80, 180, 200)))
tradeButton.MouseButton1Click:Connect(function()
	openPicker("trade")
end)

-- 対変換: 日本語を1個使って対の英語を作る（誤操作防止に2回押し）
pairButton = styleCompactBenchButton(makeButton(benchPanel, UDim2.new(0.184, 0, 0, 32),
	UDim2.new(0.408, 0, 1, -74),
	"対変換",
	Color3.fromRGB(190, 185, 200)))
pairButton.TextColor3 = Color3.fromRGB(90, 80, 110)
pairButton.MouseButton1Click:Connect(function()
	if #selected ~= 1 or not slotPairEn[selected[1]] then
		resultLabel.Text = "対変換できる日本語を1個選んでね（海→SEAみたいな対）"
		return
	end
	local index = selected[1]
	if pendingPairConvert ~= index then
		pendingPairConvert = index
		resultLabel.Text = "🔄 「" .. (slotChars[index] or "?")
			.. "」を使って「" .. slotPairEn[index]
			.. "」にする？もう一度「対変換」を押してね"
		refreshSelection() -- ボタンも「もう一度押すと…」表示にする
		return
	end
	pendingPairConvert = nil
	local ok, result = pcall(function()
		return convertPairRemote:InvokeServer(index)
	end)
	if not ok or not result then
		resultLabel.Text = "通信に失敗しちゃった。もう一度ためしてね"
		return
	end
	if playSfx and result.success then
		playSfx("combine")
	end
	local message = result.message
	refreshBench()
	resultLabel.Text = message
end)

-- 申し込みポップアップ
local offerPanel, offerTitle = makePanel("📨 申し込み")
-- 他のパネルと同じく右のアイコン列を避け、少し小さめにする
offerPanel.Size = UDim2.new(1, -140, 0.86, 0)
local offerConstraint = offerPanel:FindFirstChildOfClass("UISizeConstraint")
if offerConstraint then
	offerConstraint.MaxSize = Vector2.new(600, 480)
	offerConstraint.MinSize = Vector2.new(220, 260)
end
offerPanel.ZIndex = 10
-- 子要素もパネルより前に出す（ZIndexが小さいと白い枠だけ見える）
local function front(instance, z)
	instance.ZIndex = z or 11
	return instance
end
for _, child in ipairs(offerPanel:GetChildren()) do
	if child:IsA("GuiObject") then
		front(child)
	end
end

local offerText = Instance.new("TextLabel")
offerText.Size = UDim2.new(1, -32, 0, 64)
offerText.Position = UDim2.new(0, 16, 0, 58)
offerText.BackgroundTransparency = 1
offerText.Font = Enum.Font.SourceSansBold
offerText.TextSize = 24
offerText.TextWrapped = true
offerText.TextColor3 = Color3.fromRGB(60, 40, 90)
offerText.ZIndex = 11
offerText.Parent = offerPanel

local offerList = Instance.new("ScrollingFrame")
offerList.Size = UDim2.new(1, -32, 1, -212)
offerList.Position = UDim2.new(0, 16, 0, 126)
offerList.BackgroundColor3 = Color3.fromRGB(245, 238, 220)
offerList.BorderSizePixel = 0
offerList.ZIndex = 11
offerList.Parent = offerPanel
addCorner(offerList, 12)
local offerLayout = Instance.new("UIGridLayout")
offerLayout.CellSize = UDim2.new(0, 76, 0, 60)
offerLayout.CellPadding = UDim2.new(0, 6, 0, 6)
offerLayout.Parent = offerList
setupScroll(offerList, offerLayout)

local offerResult = Instance.new("TextLabel")
offerResult.Size = UDim2.new(1, -32, 0, 28)
offerResult.Position = UDim2.new(0, 16, 1, -84)
offerResult.BackgroundTransparency = 1
offerResult.Font = Enum.Font.SourceSansBold
offerResult.TextSize = 20
offerResult.TextWrapped = true
offerResult.TextColor3 = Color3.fromRGB(180, 90, 20)
offerResult.ZIndex = 11
offerResult.Parent = offerPanel

local currentOffer = nil
local offerReturnIndex = nil
local offerButtons = {}

local function refreshOfferSelection()
	for index, button in pairs(offerButtons) do
		if index == offerReturnIndex then
			button.BackgroundColor3 = Color3.fromRGB(255, 160, 60)
		else
			button.BackgroundColor3 = Color3.fromRGB(150, 120, 220)
		end
	end
end

local function respondOffer(accept)
	if not currentOffer then
		offerPanel.Visible = false
		return
	end
	if accept and currentOffer.mode == "trade" and not offerReturnIndex then
		offerResult.Text = "交換に出す自分の文字を選んでね"
		return
	end
	local ok, result = pcall(function()
		return tradeRespondRemote:InvokeServer(
			currentOffer.id, accept, offerReturnIndex)
	end)
	if not ok or not result then
		offerResult.Text = "通信に失敗しちゃった。もう一度押してね"
		return
	end
	if result.success then
		currentOffer = nil
		offerPanel.Visible = false
		showAnnounce(result.message)
	else
		-- 基地がいっぱい等。期限内なら直して再承諾できる
		offerResult.Text = result.message
	end
end

local acceptButton = makeButton(offerPanel, UDim2.new(0.46, 0, 0, 46),
	UDim2.new(0.03, 0, 1, -54), "✅ 承諾",
	Color3.fromRGB(90, 180, 90))
acceptButton.ZIndex = 12
acceptButton.MouseButton1Click:Connect(function()
	respondOffer(true)
end)

local declineButton = makeButton(offerPanel, UDim2.new(0.46, 0, 0, 46),
	UDim2.new(0.51, 0, 1, -54), "断る",
	Color3.fromRGB(200, 110, 110))
declineButton.ZIndex = 12
declineButton.MouseButton1Click:Connect(function()
	respondOffer(false)
end)

tradeOfferRemote.OnClientEvent:Connect(function(offer)
	if offer.expired then
		if currentOffer and currentOffer.id == offer.id then
			currentOffer = nil
			offerPanel.Visible = false
		end
		return
	end
	currentOffer = offer
	offerPanel.Visible = true
	offerReturnIndex = nil
	offerButtons = {}
	offerResult.Text = ""
	local sizeText = offer.sizeName and offer.sizeName ~= "ふつう"
		and ("（" .. offer.sizeName .. "）") or ""
	if offer.mode == "gift" then
		offerTitle.Text = "🎁 プレゼント"
		offerText.Text = offer.fromName .. " が「" .. offer.char .. "」"
			.. sizeText .. " 💰" .. formatMoney(offer.income) .. "/秒 をくれるって！"
		offerList.Visible = false
	else
		offerTitle.Text = "🔁 こうかん"
		offerText.Text = offer.fromName .. " が「" .. offer.char .. "」"
			.. sizeText .. " 💰" .. formatMoney(offer.income)
			.. "/秒 と交換したいって！\n出す文字を選んでね"
		offerList.Visible = true
		for _, child in ipairs(offerList:GetChildren()) do
			if child:IsA("TextButton") then
				child:Destroy()
			end
		end
		local ok, state = pcall(function()
			return getBaseStateRemote:InvokeServer()
		end)
		if ok and state then
			local offerSlots = {}
			for _, slot in ipairs(state.slots) do
				table.insert(offerSlots, slot)
			end
			table.sort(offerSlots, function(a, b)
				return (a.income or 0) > (b.income or 0)
			end)
			for offerIndex, slot in ipairs(offerSlots) do
				if slot.hatched then
					local button = Instance.new("TextButton")
					button.BackgroundColor3 = Color3.fromRGB(150, 120, 220)
					button.TextColor3 = Color3.fromRGB(255, 255, 255)
					button.Font = Enum.Font.SourceSansBold
					button.TextSize = 19
					button.TextWrapped = true
					button.Text = slot.char
						.. (slot.sizeName and slot.sizeName ~= "ふつう"
							and ("（" .. slot.sizeName .. "）") or "")
						.. "\n💰" .. formatMoney(slot.income) .. "/秒"
					button.ZIndex = 12
					button.LayoutOrder = offerIndex
					button.Parent = offerList
					addCorner(button, 12)
					makeDragScrollable(button, offerList)
					offerButtons[slot.index] = button
					button.MouseButton1Click:Connect(function()
						if wasDragged(button) then
							return
						end
						offerReturnIndex = slot.index
						refreshOfferSelection()
					end)
				end
			end
		end
	end
	offerPanel.Visible = true
end)

-- ===== 図鑑パネル =====
local zukanPanel, zukanTitle = makePanel("📖 組み合わせ図鑑", false, true)
-- お店のヒントを買った人だけに、自分の合言葉ヒントを1つ出す帯
local zukanGateHint = Instance.new("TextLabel")
zukanGateHint.Size = UDim2.new(1, -32, 0, 30)
zukanGateHint.Position = UDim2.new(0, 16, 0, 58)
zukanGateHint.BackgroundColor3 = Color3.fromRGB(255, 240, 200)
zukanGateHint.TextColor3 = Color3.fromRGB(120, 70, 20)
zukanGateHint.Font = Enum.Font.SourceSansBold
zukanGateHint.TextSize = 19
zukanGateHint.TextWrapped = true
zukanGateHint.TextXAlignment = Enum.TextXAlignment.Left
zukanGateHint.Visible = false
zukanGateHint.Parent = zukanPanel
addCorner(zukanGateHint, 10)
local zukanList = Instance.new("ScrollingFrame")
zukanList.Size = UDim2.new(1, -32, 1, -84)
zukanList.Position = UDim2.new(0, 16, 0, 66)
zukanList.BackgroundColor3 = Color3.fromRGB(245, 238, 220)
zukanList.BorderSizePixel = 0
zukanList.Parent = zukanPanel
addCorner(zukanList, 12)
local zukanLayout = Instance.new("UIListLayout")
zukanLayout.Padding = UDim.new(0, 6)
zukanLayout.Parent = zukanList
setupScroll(zukanList, zukanLayout)

local KIND_NAMES = {
	"漢字合体", "ひらがな読み", "言葉づくり", "ひみつの組み合わせ",
	"四字熟語", "ことわざ", "🚉 駅名", "📅 和暦", "🏯 徳川将軍",
	"⭐ 星座", "🗾 都道府県", "🐭 干支", "🪐 惑星", "🍣 寿司ネタ",
	"🦖 恐竜", "🌈 虹の色", "🎵 音階", "🏔️ 日本の山", "🐟 魚へん",
	"🌲 木へん", "🏛️ 県庁所在地", "🐟 魚", "🦁 動物", "🌍 国名",
	"⚽ スポーツ", "👨‍👩‍👧 名字", "🔍 難読名字",
	"👦 男の子の名前", "👧 女の子の名前", "🔤 中学1年", "🔤 中学2年", "🔤 中学3年",
	"🎓 英検4級", "🎓 英検3級", "🎓 英検2級", "👑 英検1級",
	"🔤 基本単語", "📚 英熟語", "⚗️ 元素記号", "🔄 日本語⇄英語",
	"🌍 国名（カタカナ）", "🏙️ 首都（カタカナ）",
}

local function refreshZukan()
	local ok, data = pcall(function()
		return getZukanRemote:InvokeServer()
	end)
	if not ok or not data then
		return
	end
	local percent = data.total > 0
		and math.floor(data.discoveredCount / data.total * 100) or 0
	zukanTitle.Text = "📖 組み合わせ図鑑 " .. data.discoveredCount
		.. "/" .. data.total .. "（" .. percent .. "%）"
	if data.gateHint then
		zukanGateHint.Text = "　" .. data.gateHint
		zukanGateHint.Visible = true
		zukanList.Position = UDim2.new(0, 16, 0, 94)
		zukanList.Size = UDim2.new(1, -32, 1, -112)
	else
		zukanGateHint.Visible = false
		zukanList.Position = UDim2.new(0, 16, 0, 66)
		zukanList.Size = UDim2.new(1, -32, 1, -84)
	end
	for _, child in ipairs(zukanList:GetChildren()) do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	local lastKind = nil
	for _, entry in ipairs(data.entries) do
		if entry.kind ~= lastKind then
			lastKind = entry.kind
			local header = Instance.new("TextLabel")
			header.Size = UDim2.new(1, -12, 0, 36)
			header.BackgroundColor3 = Color3.fromRGB(150, 120, 220)
			header.TextColor3 = Color3.fromRGB(255, 255, 255)
			header.Font = Enum.Font.SourceSansBold
			header.TextSize = 21
			header.TextXAlignment = Enum.TextXAlignment.Left
			header.Text = "　" .. KIND_NAMES[entry.kind]
			header.Parent = zukanList
			addCorner(header, 8)
			makeDragScrollable(header, zukanList)
		end
		local row = Instance.new("TextLabel")
		row.Size = UDim2.new(1, -12, 0, 42)
		row.BackgroundColor3 = entry.discovered
			and Color3.fromRGB(255, 255, 255)
			or Color3.fromRGB(232, 226, 210)
		row.TextColor3 = Color3.fromRGB(60, 50, 80)
		row.Font = Enum.Font.SourceSansBold
		row.TextSize = 20
		row.TextWrapped = true
		row.TextXAlignment = Enum.TextXAlignment.Left
		if entry.discovered then
			row.Text = "　" .. table.concat(entry.materials, "＋")
				.. " ＝ 「" .. entry.result .. "」（" .. entry.reading
				.. "）💰" .. formatMoney(entry.income) .. "/秒"
			if entry.desc then
				-- 解説は小さめの2行目に
				row.RichText = true
				row.Size = UDim2.new(1, -12, 0, 68)
				row.Text = row.Text .. '\n　<font size="15" color="#7a6a9a">💡 '
					.. entry.desc .. "</font>"
			end
		else
			row.Text = "　？？？　ヒント：" .. entry.hint
		end
		row.Parent = zukanList
		addCorner(row, 8)
		makeDragScrollable(row, zukanList)
	end
end

local function openZukan()
	if closeOtherMainPanels then
		closeOtherMainPanels(zukanPanel)
	end
	zukanPanel.Visible = true
	refreshZukan()
end

-- ===== お店パネル =====
-- ヘッダー（タイトル・×ボタン）を省き、セーブ・最初からボタンのすぐ上まで一覧を拡張。開閉は右端アイコンのトグル。
local shopPanel = makePanel("", true)
local shopMoneyLabel = Instance.new("TextLabel")
shopMoneyLabel.Size = UDim2.new(1, -24, 0, 28)
shopMoneyLabel.Position = UDim2.new(0, 12, 0, 8)
shopMoneyLabel.BackgroundTransparency = 1
shopMoneyLabel.Font = Enum.Font.SourceSansBold
shopMoneyLabel.TextSize = 18
shopMoneyLabel.TextXAlignment = Enum.TextXAlignment.Left
shopMoneyLabel.TextColor3 = Color3.fromRGB(80, 60, 110)
shopMoneyLabel.Text = ""
shopMoneyLabel.Parent = shopPanel

local shopList = Instance.new("ScrollingFrame")
shopList.Size = UDim2.new(1, -24, 1, -82)
shopList.Position = UDim2.new(0, 12, 0, 38)
shopList.BackgroundTransparency = 1
shopList.BorderSizePixel = 0
shopList.VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar
shopList.Parent = shopPanel
local shopLayout = Instance.new("UIListLayout")
shopLayout.Padding = UDim.new(0, 8)
shopLayout.Parent = shopList
setupScroll(shopList, shopLayout)
shopList.ScrollBarThickness = 8

local shopRows = {} -- [kind] = { label, button }
local shopMessage = Instance.new("TextLabel")
shopMessage.Size = UDim2.new(1, -24, 0, 22)
shopMessage.Position = UDim2.new(0, 12, 1, -64)
shopMessage.BackgroundTransparency = 1
shopMessage.Font = Enum.Font.SourceSansBold
shopMessage.TextSize = 15
shopMessage.TextWrapped = true
shopMessage.TextXAlignment = Enum.TextXAlignment.Left
shopMessage.TextColor3 = Color3.fromRGB(180, 90, 20)
shopMessage.Text = ""
shopMessage.Visible = false
shopMessage.Parent = shopPanel

local function updateShopListHeight()
	if shopMessage.Text ~= "" then
		shopMessage.Visible = true
		shopList.Size = UDim2.new(1, -24, 1, -106)
	else
		shopMessage.Visible = false
		shopList.Size = UDim2.new(1, -24, 1, -82)
	end
end
shopMessage:GetPropertyChangedSignal("Text"):Connect(updateShopListHeight)

-- お店の行はスクロール一覧の中に固定高さで並べる
-- （スマホ横画面でもスクロールで全部見える）
local function layoutShopRows()
end

local function refreshShop(state)
	if not state then
		local ok, fetched = pcall(function()
			return getShopStateRemote:InvokeServer()
		end)
		if not ok or not fetched then
			shopMessage.Text = "読み込みに失敗しちゃった。もう一度開いてね"
			return
		end
		state = fetched
	end
	shopMoneyLabel.Text = "💰 もっているお金："
		.. formatMoney(state.money) .. "円"
		.. (state.atShop and "　🏪 お店価格 2割引！"
			or "　（実物のお店に行くと2割引）")
	if state.itemCounts and refreshItemBar then
		refreshItemBar(state.itemCounts)
	end
	for rowIndex, item in ipairs(state.items) do
		local row = shopRows[item.kind]
		if not row then
			local rowFrame = Instance.new("Frame")
			rowFrame.Size = UDim2.new(1, -12, 0, 76)
			rowFrame.BackgroundTransparency = 1
			rowFrame.LayoutOrder = rowIndex
			rowFrame.Parent = shopList
			local label = Instance.new("TextLabel")
			label.Size = UDim2.new(0.68, 0, 0, 76)
			label.Position = UDim2.new(0, 0, 0, 0)
			label.BackgroundColor3 = Color3.fromRGB(245, 238, 220)
			label.Font = Enum.Font.SourceSansBold
			label.TextSize = 18
			label.TextWrapped = true
			label.TextXAlignment = Enum.TextXAlignment.Left
			label.TextColor3 = Color3.fromRGB(60, 50, 80)
			local labelPad = Instance.new("UIPadding")
			labelPad.PaddingLeft = UDim.new(0, 8)
			labelPad.PaddingRight = UDim.new(0, 6)
			labelPad.PaddingTop = UDim.new(0, 4)
			labelPad.PaddingBottom = UDim.new(0, 4)
			labelPad.Parent = label
			label.Parent = rowFrame
			addCorner(label, 12)
			makeDragScrollable(label, shopList)
			local button = makeButton(rowFrame, UDim2.new(0.24, 0, 0, 46),
				UDim2.new(0.68, 10, 0.5, 0), "買う",
				Color3.fromRGB(90, 180, 90))
			button.AnchorPoint = Vector2.new(0, 0.5)
			button.TextScaled = true
			local btnSizeConstraint = Instance.new("UISizeConstraint")
			btnSizeConstraint.MinSize = Vector2.new(68, 38)
			btnSizeConstraint.MaxSize = Vector2.new(118, 54)
			btnSizeConstraint.Parent = button
			local btnTextConstraint = Instance.new("UITextSizeConstraint")
			btnTextConstraint.MinTextSize = 10
			btnTextConstraint.MaxTextSize = 15
			btnTextConstraint.Parent = button
			local btnPad = Instance.new("UIPadding")
			btnPad.PaddingLeft = UDim.new(0, 3)
			btnPad.PaddingRight = UDim.new(0, 3)
			btnPad.PaddingTop = UDim.new(0, 2)
			btnPad.PaddingBottom = UDim.new(0, 2)
			btnPad.Parent = button
			local kind = item.kind
			button.MouseButton1Click:Connect(function()
				if (kind == "expand" or kind == "second" or kind == "third") and openExpandConfirm then
					openExpandConfirm(kind)
					return
				end
				local ok, result = pcall(function()
					return buyItemRemote:InvokeServer(kind)
				end)
				if not ok or not result then
					shopMessage.Text = "通信に失敗しちゃった。もう一度ためしてね"
					return
				end
				shopMessage.Text = result.message
				refreshShop(result.state)
			end)
			row = { label = label, button = button, frame = rowFrame,
				index = rowIndex }
			shopRows[item.kind] = row
		end
		row.label.Text = item.icon .. " " .. item.name
			.. "（" .. item.levelText .. "）\n" .. item.desc
			.. (item.detail and ("\n" .. item.detail) or "")
		-- ガチャの景品一覧は行を高くして、スマホ横画面でも読める文字で出す
		local rowHeight = item.detail and 252 or 76
		local hasDiscountLine = item.origPrice and item.origPrice > item.price
		row.frame.Size = UDim2.new(1, -12, 0, rowHeight)
		row.label.Size = UDim2.new(0.68, 0, 0, rowHeight)
		row.label.TextSize = item.detail and 15 or 18
		row.button.Position = UDim2.new(0.68, 10, 0.5, 0)
		row.button.Size = UDim2.new(0.24, 0, 0, hasDiscountLine and 54 or 46)
		row.frame.LayoutOrder = rowIndex
		if item.buttonText then
			row.button.Text = item.buttonText
			row.button.BackgroundColor3 = item.locked
				and Color3.fromRGB(170, 170, 180)
				or Color3.fromRGB(90, 180, 90)
		elseif item.maxed then
			row.button.Text = "最大まで\nアップ済み"
			row.button.BackgroundColor3 = Color3.fromRGB(170, 170, 180)
		else
			row.button.Text = "買う\n💰" .. formatMoney(item.price) .. "円"
				.. (item.origPrice and item.origPrice > item.price
					and "\n🏪2割引（通常" .. formatMoney(item.origPrice) .. "円）"
					or "")
			if state.money >= item.price then
				row.button.BackgroundColor3 = Color3.fromRGB(90, 180, 90)
			else
				row.button.BackgroundColor3 = Color3.fromRGB(190, 170, 140)
			end
		end
	end
	layoutShopRows()
end

closeOtherMainPanels = function(activePanel)
	for _, p in ipairs(allPanels) do
		if p ~= activePanel then
			p.Visible = false
		end
	end
end

local function openShop()
	closeOtherMainPanels(shopPanel)
	shopPanel.Visible = true
	shopMessage.Text = ""
	updateShopListHeight()
	refreshShop(nil)
end
openShopRemote.OnClientEvent:Connect(openShop)

-- ===== 増築の確認ウィンドウ =====
do
local expandConfirmPanel, expandConfirmTitle = makePanel("🏠 増築の確認")
expandConfirmPanel.Size = UDim2.new(0.76, 0, 0.56, 0)
expandConfirmPanel.ZIndex = 24
for _, child in ipairs(expandConfirmPanel:GetChildren()) do
	if child:IsA("GuiObject") then child.ZIndex = 25 end
end
local expandConfirmText = Instance.new("TextLabel")
expandConfirmText.Size = UDim2.new(1, -32, 1, -130)
expandConfirmText.Position = UDim2.new(0, 16, 0, 56)
expandConfirmText.BackgroundTransparency = 1
expandConfirmText.Font = Enum.Font.SourceSansBold
expandConfirmText.TextSize = 19
expandConfirmText.TextWrapped = true
expandConfirmText.TextXAlignment = Enum.TextXAlignment.Left
expandConfirmText.TextYAlignment = Enum.TextYAlignment.Top
expandConfirmText.TextColor3 = Color3.fromRGB(60, 40, 90)
expandConfirmText.Text = "・増築すると、持っている文字（基地・倉庫）がなくなります\n・辞書で文字を買い取っておけば、簡単に作り直せます\n・買取価格は、文字の大きさなどの性能で変わります\n\n増築しますか？"
expandConfirmText.ZIndex = 25
expandConfirmText.Parent = expandConfirmPanel
local pendingExpandKind = nil
local expandYesBtn = makeButton(expandConfirmPanel, UDim2.new(0.46, 0, 0, 46),
	UDim2.new(0.03, 0, 1, -58), "増築する", Color3.fromRGB(90, 180, 90))
expandYesBtn.ZIndex = 26
local expandNoBtn = makeButton(expandConfirmPanel, UDim2.new(0.46, 0, 0, 46),
	UDim2.new(0.51, 0, 1, -58), "しない", Color3.fromRGB(160, 140, 170))
expandNoBtn.ZIndex = 26
openExpandConfirm = function(kind)
	pendingExpandKind = kind
	expandConfirmPanel.Visible = true
end
expandNoBtn.MouseButton1Click:Connect(function()
	pendingExpandKind = nil
	expandConfirmPanel.Visible = false
end)
expandYesBtn.MouseButton1Click:Connect(function()
	local kind = pendingExpandKind
	pendingExpandKind = nil
	expandConfirmPanel.Visible = false
	if not kind then return end
	local ok, result = pcall(function()
		return buyItemRemote:InvokeServer(kind)
	end)
	if not ok or not result then
		shopMessage.Text = "通信に失敗しちゃった。もう一度ためしてね"
		return
	end
	shopMessage.Text = result.message
	refreshShop(result.state)
end)
end

-- ===== セーブを消して最初から（誤タップ防止に小さく・2段階確認）=====
local resetButton = makeButton(shopPanel, UDim2.new(0.46, 0, 0, 34),
	UDim2.new(1, -12, 1, -40), "🗑 最初から",
	Color3.fromRGB(150, 140, 150))
resetButton.AnchorPoint = Vector2.new(1, 0)
resetButton.TextSize = 16
local resetBtnConstraint = Instance.new("UISizeConstraint")
resetBtnConstraint.MaxSize = Vector2.new(150, 34)
resetBtnConstraint.Parent = resetButton

local resetPanel, resetTitle = makePanel("🗑 最初から？")
resetPanel.Size = UDim2.new(0.86, 0, 0.7, 0)
local resetConstraint = resetPanel:FindFirstChildOfClass("UISizeConstraint")
if resetConstraint then
	resetConstraint.MaxSize = Vector2.new(520, 340)
	resetConstraint.MinSize = Vector2.new(280, 220)
end
resetPanel.ZIndex = 20
for _, child in ipairs(resetPanel:GetChildren()) do
	if child:IsA("GuiObject") then
		child.ZIndex = 21
	end
end
local resetText = Instance.new("TextLabel")
resetText.Size = UDim2.new(1, -32, 1, -150)
resetText.Position = UDim2.new(0, 16, 0, 62)
resetText.BackgroundTransparency = 1
resetText.Font = Enum.Font.SourceSansBold
resetText.TextSize = 22
resetText.TextWrapped = true
resetText.TextColor3 = Color3.fromRGB(60, 40, 90)
resetText.ZIndex = 21
resetText.Parent = resetPanel
local resetStage = 0
local resetDeleteButton = makeButton(resetPanel, UDim2.new(0.46, 0, 0, 48),
	UDim2.new(0.03, 0, 1, -62), "消す",
	Color3.fromRGB(200, 80, 80))
resetDeleteButton.ZIndex = 22
local resetCancelButton = makeButton(resetPanel, UDim2.new(0.46, 0, 0, 48),
	UDim2.new(0.51, 0, 1, -62), "やめる",
	Color3.fromRGB(120, 160, 120))
resetCancelButton.ZIndex = 22
local function closeReset()
	resetStage = 0
	resetPanel.Visible = false
end
resetButton.MouseButton1Click:Connect(function()
	resetStage = 1
	resetTitle.Text = "🗑 最初から？"
	resetText.Text = "本当に最初から？\nお金・文字・図鑑・速さが全部消えるよ\n（今のスロットだけ。ほかのスロットは残るよ）"
	resetDeleteButton.Text = "消す"
	resetPanel.Visible = true
end)
resetCancelButton.MouseButton1Click:Connect(closeReset)
resetDeleteButton.MouseButton1Click:Connect(function()
	if resetStage == 1 then
		-- 2段階目: もう一度押さないと消えない
		resetStage = 2
		resetTitle.Text = "⚠ 本当に消す？"
		resetText.Text = "もとに戻せないよ！\n本当に今のスロットを全部消して最初から始める？"
		resetDeleteButton.Text = "本当に消す！"
		return
	end
	if resetStage ~= 2 then
		return
	end
	resetStage = 3 -- 連打防止
	resetDeleteButton.Text = "消してる…"
	local ok, result = pcall(function()
		return resetSaveRemote:InvokeServer()
	end)
	closeReset()
	if ok and result and result.success then
		shopPanel.Visible = false
		if result.itemCounts and refreshItemBar then
			refreshItemBar(result.itemCounts)
		end
		showAnnounce(result.message)
	else
		shopMessage.Text = (result and result.message)
			or "通信に失敗しちゃった。もう一度ためしてね"
	end
end)

-- ===== セーブスロット（3つ。お店パネルの左下から開く）=====
-- 今の状態を今のスロットに保存して、別のスロットで最初から遊び、
-- 切り替えて戻ってこられる。切り替えは確認を挟む。
do
	local saveSlotsRemote = remotes:WaitForChild("SaveSlots")
	local slotButton = makeButton(shopPanel, UDim2.new(0.46, 0, 0, 34),
		UDim2.new(0, 12, 1, -40), "💾 セーブ",
		Color3.fromRGB(90, 140, 200))
	slotButton.TextSize = 16
	local slotBtnConstraint = Instance.new("UISizeConstraint")
	slotBtnConstraint.MaxSize = Vector2.new(150, 34)
	slotBtnConstraint.Parent = slotButton

	local slotPanel = makePanel("💾 セーブスロット")
	slotPanel.ZIndex = 20
	for _, child in ipairs(slotPanel:GetChildren()) do
		if child:IsA("GuiObject") then
			child.ZIndex = 21
		end
	end
	local slotDesc = Instance.new("TextLabel")
	slotDesc.Size = UDim2.new(1, -32, 0, 40)
	slotDesc.Position = UDim2.new(0, 16, 0, 56)
	slotDesc.BackgroundTransparency = 1
	slotDesc.Font = Enum.Font.SourceSansBold
	slotDesc.TextSize = 18
	slotDesc.TextWrapped = true
	slotDesc.TextXAlignment = Enum.TextXAlignment.Left
	slotDesc.TextColor3 = Color3.fromRGB(80, 60, 110)
	slotDesc.Text = "別のスロットで最初から遊んで、切り替えて戻ってこられるよ。今の状態は今のスロットに保存されるよ"
	slotDesc.ZIndex = 21
	slotDesc.Parent = slotPanel

	local slotRows = {}
	local pendingSlot = nil
	local activeSlot = 1
	local confirmText = Instance.new("TextLabel")
	confirmText.Size = UDim2.new(1, -32, 0, 40)
	confirmText.Position = UDim2.new(0, 16, 1, -88)
	confirmText.BackgroundTransparency = 1
	confirmText.Font = Enum.Font.SourceSansBold
	confirmText.TextSize = 19
	confirmText.TextWrapped = true
	confirmText.TextColor3 = Color3.fromRGB(180, 90, 20)
	confirmText.Text = ""
	confirmText.ZIndex = 21
	confirmText.Parent = slotPanel
	local confirmYes = makeButton(slotPanel, UDim2.new(0.46, 0, 0, 40),
		UDim2.new(0.03, 0, 1, -44), "切り替える",
		Color3.fromRGB(90, 160, 90))
	confirmYes.ZIndex = 22
	confirmYes.Visible = false
	local confirmNo = makeButton(slotPanel, UDim2.new(0.46, 0, 0, 40),
		UDim2.new(0.51, 0, 1, -44), "やめる",
		Color3.fromRGB(150, 140, 150))
	confirmNo.ZIndex = 22
	confirmNo.Visible = false

	local function hideConfirm()
		pendingSlot = nil
		confirmText.Text = ""
		confirmYes.Visible = false
		confirmNo.Visible = false
	end
	confirmNo.MouseButton1Click:Connect(hideConfirm)
	confirmYes.MouseButton1Click:Connect(function()
		if not pendingSlot then
			return
		end
		local target = pendingSlot
		confirmYes.Text = "切り替え中…"
		local ok, result = pcall(function()
			return saveSlotsRemote:InvokeServer("switch", target)
		end)
		confirmYes.Text = "切り替える"
		if ok and result and result.success then
			hideConfirm()
			slotPanel.Visible = false
			shopPanel.Visible = false
			if result.itemCounts and refreshItemBar then
				refreshItemBar(result.itemCounts)
			end
			showAnnounce(result.message)
		else
			hideConfirm()
			confirmText.Text = (result and result.message)
				or "通信に失敗しちゃった。もう一度ためしてね"
		end
	end)

	for n = 1, 3 do
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(0.62, -16, 0, 44)
		label.Position = UDim2.new(0, 16, 0, 98 + (n - 1) * 50)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.SourceSansBold
		label.TextSize = 20
		label.TextWrapped = true
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextColor3 = Color3.fromRGB(60, 40, 90)
		label.Text = "スロット" .. n .. "　…"
		label.ZIndex = 21
		label.Parent = slotPanel
		local button = makeButton(slotPanel, UDim2.new(0.34, 0, 0, 44),
			UDim2.new(0.63, 0, 0, 98 + (n - 1) * 50), "…",
			Color3.fromRGB(90, 140, 200))
		button.TextSize = 19
		button.ZIndex = 22
		slotRows[n] = { label = label, button = button }
		button.MouseButton1Click:Connect(function()
			if n == activeSlot then
				return
			end
			pendingSlot = n
			confirmText.Text = "スロット" .. n .. "に切り替える？\n今の状態はスロット"
				.. activeSlot .. "に保存されるよ（運んでる卵は落としちゃう）"
			confirmYes.Visible = true
			confirmNo.Visible = true
		end)
	end

	slotButton.MouseButton1Click:Connect(function()
		hideConfirm()
		slotPanel.Visible = true
		for n = 1, 3 do
			slotRows[n].label.Text = "スロット" .. n .. "　読み込み中…"
			slotRows[n].button.Text = "…"
		end
		task.spawn(function()
			local ok, result = pcall(function()
				return saveSlotsRemote:InvokeServer("list")
			end)
			if not ok or not result or not result.success then
				confirmText.Text = "読み込みに失敗しちゃった。もう一度開いてね"
				return
			end
			activeSlot = result.active or 1
			for n = 1, 3 do
				local info = result.slots and result.slots[n]
				local row = slotRows[n]
				if info and info.current then
					row.label.Text = "スロット" .. n .. "（いまここ）\n💰"
						.. formatMoney(info.money or 0) .. "円　📖図鑑"
						.. (info.discovered or 0) .. "件　文字"
						.. (info.chars or 0) .. "個"
					row.button.Text = "いまここ"
					row.button.BackgroundColor3 =
						Color3.fromRGB(150, 140, 150)
				elseif info and info.exists then
					row.label.Text = "スロット" .. n .. "\n💰"
						.. formatMoney(info.money or 0) .. "円　📖図鑑"
						.. (info.discovered or 0) .. "件　文字"
						.. (info.chars or 0) .. "個"
					row.button.Text = "切り替える"
					row.button.BackgroundColor3 =
						Color3.fromRGB(90, 140, 200)
				elseif info and info.unknown then
					row.label.Text = "スロット" .. n .. "\n読み込めなかった…"
					row.button.Text = "？"
					row.button.BackgroundColor3 =
						Color3.fromRGB(150, 140, 150)
				else
					row.label.Text = "スロット" .. n .. "\nからっぽ（最初から）"
					row.button.Text = "最初から始める"
					row.button.BackgroundColor3 =
						Color3.fromRGB(90, 160, 90)
				end
			end
		end)
	end)
end

-- ===== 合言葉の門の結界（開いた門は自分にだけ見えなくなる）=====
local function hideGateBarrier(gateIndex)
	local world = workspace:WaitForChild("MojiGame")
	for _, child in ipairs(world:GetChildren()) do
		if child.Name == "GateBarrier"
			and child:GetAttribute("GateIndex") == gateIndex then
			child.LocalTransparencyModifier = 1
		end
	end
end
openGateRemote.OnClientEvent:Connect(hideGateBarrier)
-- リセットしたら門の結界を全部再表示する
gateResetRemote.OnClientEvent:Connect(function()
	local world = workspace:WaitForChild("MojiGame")
	for _, child in ipairs(world:GetChildren()) do
		if child.Name == "GateBarrier" then
			child.LocalTransparencyModifier = 0
		end
	end
end)
-- ===== 石碑ヒント（文字は自分の画面にだけ出る）=====
-- 石碑本体はサーバー製で全員に見えるが、文字はここで付けるので
-- 他のプレイヤーには見えない。サーバーからは自分の合言葉の
-- 言い換え1つだけが送られてくる。
local stoneLabels = {}
local stoneHintText = "…"
local function refreshStoneLabels()
	for _, label in ipairs(stoneLabels) do
		label.Text = "『" .. stoneHintText .. "』"
	end
end
local function attachStoneLabel(stone)
	if stone.Name ~= "HintStone" or stone:FindFirstChild("StoneHintGui") then
		return
	end
	-- 文字は石碑の板の表面に貼る（SurfaceGui）。
	-- 以前はBillboardGuiで板の中心に出していたため、文字が板からはみ出し、
	-- 一部が板に隠れて読めなかった（2026-12-28 達也の報告）。
	-- 板は厚さ1.2・高さ6・幅5.4で、西面（門の手前側）が正面。
	-- 帰り道でも読めるよう東面にも同じ文字を貼る。
	for _, face in ipairs({ Enum.NormalId.Left, Enum.NormalId.Right }) do
		local gui = Instance.new("SurfaceGui")
		gui.Name = "StoneHintGui"
		gui.Face = face
		gui.PixelsPerStud = 50 -- 板の面は270x300ピクセル分
		gui.MaxDistance = 28 -- 近づいたときだけ読める
		gui.AlwaysOnTop = false
		gui.Parent = stone
		local label = Instance.new("TextLabel")
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = UDim2.new(0.5, 0, 0.5, 0)
		label.Size = UDim2.new(0.92, 0, 0.92, 0) -- 板の範囲内に収める
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.SourceSansBold
		label.TextScaled = true -- 長い文でも折り返して全部収まる
		label.TextWrapped = true
		label.TextColor3 = Color3.fromRGB(45, 42, 35)
		label.TextStrokeColor3 = Color3.fromRGB(235, 230, 215)
		label.TextStrokeTransparency = 0.35
		label.Parent = gui
		table.insert(stoneLabels, label)
	end
	refreshStoneLabels()
end
task.spawn(function()
	local world = workspace:WaitForChild("MojiGame")
	for _, child in ipairs(world:GetChildren()) do
		attachStoneLabel(child)
	end
	world.ChildAdded:Connect(attachStoneLabel)
end)
stoneHintRemote.OnClientEvent:Connect(function(text)
	if type(text) == "string" then
		stoneHintText = text
		refreshStoneLabels()
	end
end)
task.spawn(function()
	local ok, text = pcall(function()
		return getStoneHintRemote:InvokeServer()
	end)
	if ok and type(text) == "string" then
		stoneHintText = text
		refreshStoneLabels()
	end
end)

task.spawn(function()
	local ok, unlocked = pcall(function()
		return getGateStateRemote:InvokeServer()
	end)
	if ok and unlocked then
		for gateIndex, isUnlocked in pairs(unlocked) do
			if isUnlocked then
				hideGateBarrier(gateIndex)
			end
		end
	end
end)

-- ===== v13: 鳥居の推奨スピード表示 & エリア進入タイトル演出 =====
do
	local TweenService = game:GetService("TweenService")
	local Lighting = game:GetService("Lighting")
	local CLIENT_ZONES = {
		{ name = "ひらがな", baseSpeed = 20.5 },
		{ name = "1年生", baseSpeed = 25 },
		{ name = "2年生", baseSpeed = 28 },
		{ name = "3年生", baseSpeed = 31 },
		{ name = "4年生", baseSpeed = 35 },
		{ name = "5年生", baseSpeed = 39 },
		{ name = "6年生", baseSpeed = 44.5 },
		{ name = "最果て", baseSpeed = 54 },
		{ name = "アルファベット", baseSpeed = 32 },
		{ name = "アルファベット奥", baseSpeed = 39 },
		{ name = "カタカナ", baseSpeed = 34 },
	}
	local GATE_XS = { 242, 467, 692, 917, 1142, 1367, 1592 }
	local function isNightNow()
		return Lighting:GetAttribute("IsNight") == true
	end
	local function recommendedSpeed(baseSpeed)
		if isNightNow() then
			return math.ceil(baseSpeed * 1.10)
		end
		return math.ceil(baseSpeed)
	end
	local function speedCompareColor(currentSpeed, recSpeed)
		if currentSpeed >= recSpeed then
			return Color3.fromRGB(115, 255, 130) -- 足りている：緑
		elseif currentSpeed >= recSpeed - 3 then
			return Color3.fromRGB(255, 190, 75) -- もうちょい：オレンジ
		end
		return Color3.fromRGB(255, 95, 95) -- 足りない：赤
	end
	local function clientZoneIndexAt(x, z)
		if z and z > 110 then
			return 11
		elseif z and z < -275 then
			return 10
		elseif z and z < -110 then
			return 9
		end
		for i, gx in ipairs(GATE_XS) do
			if x <= gx then
				return i
			end
		end
		return #GATE_XS + 1
	end

	-- v13.1: 鳥居の上の推奨スピード看板は撤去し、エリア進入時のふわっとUI表示に一本化

	-- エリア進入時のふわっとタイトル表示
	local areaBanner = Instance.new("Frame")
	areaBanner.Name = "AreaTitleBanner"
	areaBanner.AnchorPoint = Vector2.new(0.5, 0)
	areaBanner.Position = UDim2.new(0.5, 0, 0.13, 0)
	areaBanner.Size = UDim2.new(0, 320, 0, 74)
	areaBanner.BackgroundColor3 = Color3.fromRGB(20, 22, 32)
	areaBanner.BackgroundTransparency = 1
	areaBanner.BorderSizePixel = 0
	areaBanner.Visible = false
	areaBanner.Parent = gui
	addCorner(areaBanner, 14)

	local areaTitleLabel = Instance.new("TextLabel")
	areaTitleLabel.Size = UDim2.new(1, -16, 0, 42)
	areaTitleLabel.Position = UDim2.new(0, 8, 0, 6)
	areaTitleLabel.BackgroundTransparency = 1
	areaTitleLabel.Font = Enum.Font.SourceSansBold
	areaTitleLabel.TextSize = 30
	areaTitleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	areaTitleLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	areaTitleLabel.TextStrokeTransparency = 1
	areaTitleLabel.TextTransparency = 1
	areaTitleLabel.Parent = areaBanner

	local areaSubLabel = Instance.new("TextLabel")
	areaSubLabel.Size = UDim2.new(1, -16, 0, 24)
	areaSubLabel.Position = UDim2.new(0, 8, 0, 46)
	areaSubLabel.BackgroundTransparency = 1
	areaSubLabel.Font = Enum.Font.SourceSansBold
	areaSubLabel.TextSize = 18
	areaSubLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	areaSubLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	areaSubLabel.TextStrokeTransparency = 1
	areaSubLabel.TextTransparency = 1
	areaSubLabel.Parent = areaBanner

	local bannerToken = 0
	local function showAreaTitle(zoneIndex)
		if (player:GetAttribute("CarryCount") or 0) > 0 then
			bannerToken = bannerToken + 1
			areaBanner.Visible = false
			return
		end
		local def = CLIENT_ZONES[zoneIndex]
		if not def then
			return
		end
		bannerToken = bannerToken + 1
		local myToken = bannerToken
		local rec = recommendedSpeed(def.baseSpeed)
		local cur = speed.Value
		local night = isNightNow()
		areaTitleLabel.Text = def.name
		areaSubLabel.Text = "推奨スピード：" .. rec
			.. "（現在：" .. cur .. "）" .. (night and " 🌙" or "")
		areaSubLabel.TextColor3 = speedCompareColor(cur, rec)
		areaBanner.Visible = true
		TweenService:Create(areaBanner, TweenInfo.new(0.25), { BackgroundTransparency = 0.45 }):Play()
		TweenService:Create(areaTitleLabel, TweenInfo.new(0.25), { TextTransparency = 0, TextStrokeTransparency = 0.4 }):Play()
		TweenService:Create(areaSubLabel, TweenInfo.new(0.25), { TextTransparency = 0, TextStrokeTransparency = 0.5 }):Play()
		task.delay(1.5, function()
			if myToken ~= bannerToken then
				return
			end
			local t1 = TweenService:Create(areaBanner, TweenInfo.new(0.45), { BackgroundTransparency = 1 })
			TweenService:Create(areaTitleLabel, TweenInfo.new(0.45), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
			TweenService:Create(areaSubLabel, TweenInfo.new(0.45), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
			t1:Play()
			t1.Completed:Connect(function()
				if myToken == bannerToken then
					areaBanner.Visible = false
				end
			end)
		end)
	end

	task.spawn(function()
		local lastZone = nil
		while true do
			task.wait(0.25)
			if (player:GetAttribute("CarryCount") or 0) > 0 then
				if areaBanner.Visible then
					bannerToken = bannerToken + 1
					areaBanner.Visible = false
				end
			end
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root then
				local zIndex = clientZoneIndexAt(root.Position.X, root.Position.Z)
				if lastZone == nil then
					lastZone = zIndex
				elseif zIndex ~= lastZone then
					lastZone = zIndex
					if (player:GetAttribute("CarryCount") or 0) <= 0 then
						showAreaTitle(zIndex)
					end
				end
			end
		end
	end)
end


-- 画面右上のアイコンボタン（文字なし・小型、スマホのジャンプボタン回避）
local function makeIconButton(y, icon, color)
	local button = makeButton(gui, UDim2.new(0, 42, 0, 42),
		UDim2.new(1, -54, 0, y), icon, color)
	button.TextSize = 24
	button.ZIndex = 2
	return button
end

local function toggleBench()
	if benchPanel.Visible then
		benchPanel.Visible = false
	else
		openBench()
	end
end
local benchButton = makeIconButton(58, "🧪", Color3.fromRGB(150, 100, 200))
benchButton.MouseButton1Click:Connect(toggleBench)

local function toggleZukan()
	if zukanPanel.Visible then
		zukanPanel.Visible = false
	else
		openZukan()
	end
end
local zukanButton = makeIconButton(104, "📖", Color3.fromRGB(90, 140, 220))
zukanButton.MouseButton1Click:Connect(toggleZukan)

local function toggleShop()
	if shopPanel.Visible then
		shopPanel.Visible = false
	else
		openShop()
	end
end
local shopButton = makeIconButton(150, "🛒", Color3.fromRGB(230, 160, 60))
shopButton.MouseButton1Click:Connect(toggleShop)

-- local上限200対策: 辞書・倉庫ブロックを関数化（中身の動作は同じ。
-- 2027-01-02同期時にluau-compileで上限超過を確認したため）
local dictPanel, warehousePanel
local function setupDictWarehouse()
-- ===== v16: 辞書パネル（右端アイコン列に追加）=====
dictPanel = makePanel("📚 辞書", false, true)
local dictTabRow = Instance.new("ScrollingFrame")
dictTabRow.Size = UDim2.new(1, -24, 0, 34)
dictTabRow.Position = UDim2.new(0, 12, 0, 62)
dictTabRow.BackgroundTransparency = 1
dictTabRow.BorderSizePixel = 0
dictTabRow.ScrollingDirection = Enum.ScrollingDirection.X
dictTabRow.ScrollBarThickness = 4
dictTabRow.AutomaticCanvasSize = Enum.AutomaticSize.X
dictTabRow.CanvasSize = UDim2.new(0, 0, 1, 0)
dictTabRow.Parent = dictPanel
local dictTabLayout = Instance.new("UIListLayout")
dictTabLayout.FillDirection = Enum.FillDirection.Horizontal
dictTabLayout.Padding = UDim.new(0, 6)
dictTabLayout.Parent = dictTabRow

local dictBody = Instance.new("ScrollingFrame")
dictBody.Size = UDim2.new(1, -24, 1, -148)
dictBody.Position = UDim2.new(0, 12, 0, 138)
dictBody.BackgroundColor3 = Color3.fromRGB(250, 245, 230)
dictBody.BorderSizePixel = 0
dictBody.ScrollBarThickness = 8
dictBody.VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar
dictBody.Parent = dictPanel
addCorner(dictBody, 10)
local dictBodyPad = Instance.new("UIPadding")
dictBodyPad.PaddingLeft = UDim.new(0, 10)
dictBodyPad.PaddingRight = UDim.new(0, 14)
dictBodyPad.PaddingTop = UDim.new(0, 10)
dictBodyPad.PaddingBottom = UDim.new(0, 10)
dictBodyPad.Parent = dictBody
local dictBodyLayout = Instance.new("UIGridLayout")
dictBodyLayout.CellSize = UDim2.new(0, 74, 0, 44)
dictBodyLayout.CellPadding = UDim2.new(0, 6, 0, 6)
dictBodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
dictBodyLayout.Parent = dictBody
setupScroll(dictBody, dictBodyLayout)

dictPanel:SetAttribute("FirstPageFallback", "合言葉をつくると、次のエリアが開きます。\n\n新しいエリアの漢字は、\nこの辞書に自動で追加されます。\n\n作りたい漢字を見つけて、合体に挑戦しよう！")
local dictPageIndex = 1 -- 1 = 最初のページ（ひらがな案内）、2以降 = 各エリアページ
local lastDictData = nil
local function renderDictPage(pageIdx)
	dictPageIndex = pageIdx
	-- タブボタンの選択色を更新
	for _, ch in ipairs(dictTabRow:GetChildren()) do
		if ch:IsA("TextButton") then
			local tIdx = ch:GetAttribute("TabIdx")
			local visited = ch:GetAttribute("TabVisited")
			if tIdx == pageIdx then
				ch.BackgroundColor3 = Color3.fromRGB(235, 165, 50)
			elseif tIdx == 1 then
				ch.BackgroundColor3 = Color3.fromRGB(130, 100, 190)
			elseif visited then
				ch.BackgroundColor3 = Color3.fromRGB(90, 140, 210)
			else
				ch.BackgroundColor3 = Color3.fromRGB(170, 170, 180)
			end
		end
	end
	for _, ch in ipairs(dictBody:GetChildren()) do
		if ch:IsA("GuiObject") then ch:Destroy() end
	end
	if pageIdx == 1 then
		dictBodyLayout.Parent = nil
		dictBody.CanvasSize = UDim2.new(0, 0, 0, 0)
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -8, 0, 0)
		lbl.AutomaticSize = Enum.AutomaticSize.Y
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.SourceSansBold
		lbl.TextSize = 20
		lbl.LineHeight = 1.25
		lbl.TextWrapped = true
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.TextYAlignment = Enum.TextYAlignment.Top
		lbl.TextColor3 = Color3.fromRGB(60, 40, 90)
		local firstText = (lastDictData and lastDictData.firstPageText and lastDictData.firstPageText ~= "")
			and lastDictData.firstPageText or (dictPanel:GetAttribute("FirstPageFallback") or "")
		lbl.Text = firstText
		lbl.Parent = dictBody
		return
	end
	dictBodyLayout.Parent = dictBody
	if not lastDictData then return end
	local page = lastDictData.pages[pageIdx - 1]
	if not page or not page.visited then
		return
	end
	local searchBox = dictPanel:FindFirstChild("DictSearchBox")
	local q = searchBox and string.gsub(searchBox.Text or "", "^%s*(.-)%s*$", "%1") or ""
	local shown = 0
	for _, info in ipairs(page.items or {}) do
		if q == "" or string.find(info.char, q, 1, true) then
			shown += 1
			local isTarget = (lastDictData and lastDictData.targetKanji == info.char)
			local bg = Color3.fromRGB(255, 255, 255)
			if isTarget then
				bg = Color3.fromRGB(255, 220, 110)
			elseif info.bought then
				bg = Color3.fromRGB(215, 236, 255)
			elseif info.created then
				bg = Color3.fromRGB(225, 246, 220)
			end
			local tile = Instance.new("TextButton")
			tile.LayoutOrder = shown
			tile.BackgroundColor3 = bg
			tile.BorderSizePixel = 0
			tile.AutoButtonColor = true
			tile.Text = info.char
			tile.Font = Enum.Font.SourceSansBold
			tile.TextSize = 22
			tile.TextScaled = true
			tile.TextColor3 = Color3.fromRGB(50, 35, 75)
			tile.Parent = dictBody
			addCorner(tile, 8)
			local tConstraint = Instance.new("UITextSizeConstraint")
			tConstraint.MaxTextSize = 22
			tConstraint.Parent = tile
			if info.created or info.bought then
				local badge = Instance.new("TextLabel")
				badge.Size = UDim2.new(0, 18, 0, 14)
				badge.Position = UDim2.new(1, -19, 0, 2)
				badge.BackgroundTransparency = 1
				badge.Font = Enum.Font.SourceSansBold
				badge.TextSize = 11
				badge.TextColor3 = info.bought and Color3.fromRGB(40, 100, 190) or Color3.fromRGB(55, 140, 65)
				badge.Text = info.bought and "済" or "✓"
				badge.Parent = tile
			end
			local ch = info.char
			tile.MouseButton1Click:Connect(function()
				local now = os.clock()
				local lastChar = dictPanel:GetAttribute("LastTapChar")
				local lastTime = dictPanel:GetAttribute("LastTapTime") or 0
				if lastChar == ch and (now - lastTime) <= 0.45 then
					dictPanel:SetAttribute("LastTapChar", "")
					dictPanel:SetAttribute("LastTapTime", 0)
					local ok = pcall(function()
						return buyoutKanjiRemote:InvokeServer("__TARGET__", ch)
					end)
					if ok then
						local ok2, d = pcall(function() return getDictRemote:InvokeServer() end)
						if ok2 and d then
							lastDictData = d
							renderDictPage(dictPageIndex)
						end
					end
				else
					dictPanel:SetAttribute("LastTapChar", ch)
					dictPanel:SetAttribute("LastTapTime", now)
				end
			end)
		end
	end
end

do
	local sb = Instance.new("TextBox")
	sb.Name = "DictSearchBox"
	sb.Size = UDim2.new(1, -24, 0, 30)
	sb.Position = UDim2.new(0, 12, 0, 102)
	sb.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	sb.BorderSizePixel = 0
	sb.Font = Enum.Font.SourceSans
	sb.TextSize = 16
	sb.PlaceholderText = "🔍 文字でさがす..."
	sb.PlaceholderColor3 = Color3.fromRGB(145, 135, 160)
	sb.Text = ""
	sb.TextColor3 = Color3.fromRGB(50, 35, 75)
	sb.TextXAlignment = Enum.TextXAlignment.Left
	sb.ClearTextOnFocus = false
	sb.Parent = dictPanel
	addCorner(sb, 8)
	local sPad = Instance.new("UIPadding")
	sPad.PaddingLeft = UDim.new(0, 10)
	sPad.PaddingRight = UDim.new(0, 10)
	sPad.Parent = sb
	sb:GetPropertyChangedSignal("Text"):Connect(function()
		if dictPageIndex >= 2 and dictPanel.Visible then
			renderDictPage(dictPageIndex)
		end
	end)
end

local function openDict()
	for _, p in ipairs(allPanels) do
		if p ~= dictPanel then p.Visible = false end
	end
	dictPanel.Visible = true
	if not lastDictData then
		lastDictData = { firstPageText = dictPanel:GetAttribute("FirstPageFallback") or "", pages = {} }
	end
	local ok, data = pcall(function() return getDictRemote:InvokeServer() end)
	if not ok or not data then
		warn("[文字を盗め] 辞書データの取得に失敗:", data)
		renderDictPage(dictPageIndex)
		return
	end
	lastDictData = data
	for _, ch in ipairs(dictTabRow:GetChildren()) do
		if ch:IsA("TextButton") then ch:Destroy() end
	end
	local firstTab = makeButton(dictTabRow, UDim2.new(0, 88, 0, 30), UDim2.new(0, 0, 0, 0),
		"はじめ", Color3.fromRGB(130, 100, 190))
	firstTab.TextSize = 14
	firstTab.LayoutOrder = 1
	firstTab:SetAttribute("TabIdx", 1)
	firstTab:SetAttribute("TabVisited", true)
	firstTab.MouseButton1Click:Connect(function() renderDictPage(1) end)
	local latestVisitedIdx = nil
	for i, page in ipairs(data.pages or {}) do
		local tabBtn = makeButton(dictTabRow, UDim2.new(0, 88, 0, 30), UDim2.new(0, 0, 0, 0),
			page.name, page.visited and Color3.fromRGB(90, 140, 210) or Color3.fromRGB(170, 170, 180))
		tabBtn.TextSize = 14
		tabBtn.LayoutOrder = i + 1
		local targetIdx = i + 1
		tabBtn:SetAttribute("TabIdx", targetIdx)
		tabBtn:SetAttribute("TabVisited", page.visited == true)
		if page.visited then
			latestVisitedIdx = targetIdx
		end
		tabBtn.MouseButton1Click:Connect(function() renderDictPage(targetIdx) end)
	end
	renderDictPage(latestVisitedIdx or 1)
end

local function toggleDict()
	if dictPanel.Visible then
		dictPanel.Visible = false
	else
		openDict()
	end
end
local dictButton = makeIconButton(196, "📚", Color3.fromRGB(110, 170, 120))
dictButton.MouseButton1Click:Connect(toggleDict)

-- 右アイコンから開く各ウインドウは、ウインドウ外タップで閉じる
do
warehousePanel = makePanel("📦 倉庫", false, true)

local whBaseTitle = Instance.new("TextLabel")
whBaseTitle.Size = UDim2.new(1, -24, 0, 18)
whBaseTitle.Position = UDim2.new(0, 12, 0, 48)
whBaseTitle.BackgroundTransparency = 1
whBaseTitle.Font = Enum.Font.SourceSansBold
whBaseTitle.TextSize = 14
whBaseTitle.TextXAlignment = Enum.TextXAlignment.Left
whBaseTitle.TextColor3 = Color3.fromRGB(70, 55, 110)
whBaseTitle.Text = "🏠 基地"
whBaseTitle.Parent = warehousePanel

local whBaseBody = Instance.new("ScrollingFrame")
whBaseBody.Size = UDim2.new(1, -24, 0.5, -76)
whBaseBody.Position = UDim2.new(0, 12, 0, 68)
whBaseBody.BackgroundColor3 = Color3.fromRGB(246, 242, 232)
whBaseBody.BorderSizePixel = 0
whBaseBody.ScrollBarThickness = 6
whBaseBody.VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar
whBaseBody.Parent = warehousePanel
addCorner(whBaseBody, 10)
local whBasePad = Instance.new("UIPadding")
whBasePad.PaddingLeft = UDim.new(0, 6)
whBasePad.PaddingRight = UDim.new(0, 10)
whBasePad.PaddingTop = UDim.new(0, 5)
whBasePad.PaddingBottom = UDim.new(0, 5)
whBasePad.Parent = whBaseBody
local whBaseLayout = Instance.new("UIGridLayout")
whBaseLayout.CellSize = UDim2.new(0, 62, 0, 44)
whBaseLayout.CellPadding = UDim2.new(0, 4, 0, 4)
whBaseLayout.SortOrder = Enum.SortOrder.LayoutOrder
whBaseLayout.Parent = whBaseBody
setupScroll(whBaseBody, whBaseLayout)

local whStoreTitle = Instance.new("TextLabel")
whStoreTitle.Size = UDim2.new(1, -24, 0, 18)
whStoreTitle.Position = UDim2.new(0, 12, 0.5, -4)
whStoreTitle.BackgroundTransparency = 1
whStoreTitle.Font = Enum.Font.SourceSansBold
whStoreTitle.TextSize = 14
whStoreTitle.TextXAlignment = Enum.TextXAlignment.Left
whStoreTitle.TextColor3 = Color3.fromRGB(70, 55, 110)
whStoreTitle.Text = "📦 倉庫 0 / 12個"
whStoreTitle.Parent = warehousePanel

local whStoreBody = Instance.new("ScrollingFrame")
whStoreBody.Size = UDim2.new(1, -24, 0.5, -66)
whStoreBody.Position = UDim2.new(0, 12, 0.5, 16)
whStoreBody.BackgroundColor3 = Color3.fromRGB(238, 244, 252)
whStoreBody.BorderSizePixel = 0
whStoreBody.ScrollBarThickness = 6
whStoreBody.VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar
whStoreBody.Parent = warehousePanel
addCorner(whStoreBody, 10)
local whStorePad = Instance.new("UIPadding")
whStorePad.PaddingLeft = UDim.new(0, 6)
whStorePad.PaddingRight = UDim.new(0, 10)
whStorePad.PaddingTop = UDim.new(0, 5)
whStorePad.PaddingBottom = UDim.new(0, 5)
whStorePad.Parent = whStoreBody
local whStoreLayout = Instance.new("UIGridLayout")
whStoreLayout.CellSize = UDim2.new(0, 62, 0, 44)
whStoreLayout.CellPadding = UDim2.new(0, 4, 0, 4)
whStoreLayout.SortOrder = Enum.SortOrder.LayoutOrder
whStoreLayout.Parent = whStoreBody
setupScroll(whStoreBody, whStoreLayout)

local whMsg = Instance.new("TextLabel")
whMsg.Size = UDim2.new(1, -144, 0, 44)
whMsg.Position = UDim2.new(0, 132, 0, 6)
whMsg.BackgroundTransparency = 1
whMsg.Font = Enum.Font.SourceSans
whMsg.TextSize = 28
whMsg.TextScaled = true
whMsg.TextWrapped = true
whMsg.TextXAlignment = Enum.TextXAlignment.Left
whMsg.TextYAlignment = Enum.TextYAlignment.Center
whMsg.TextColor3 = Color3.fromRGB(90, 55, 130)
whMsg.Text = ""
whMsg.Parent = warehousePanel
local whMsgConstraint = Instance.new("UITextSizeConstraint")
whMsgConstraint.MaxTextSize = 28
whMsgConstraint.Parent = whMsg

local whSwapBtn = makeButton(warehousePanel, UDim2.new(0.32, -8, 0, 36),
	UDim2.new(0, 12, 1, -42), "🔄 移動", Color3.fromRGB(90, 150, 220))
whSwapBtn.TextSize = 16
local whBuyBtn = makeButton(warehousePanel, UDim2.new(0.32, -8, 0, 36),
	UDim2.new(0.34, 4, 1, -42), "📜 買取", Color3.fromRGB(165, 110, 220))
whBuyBtn.TextSize = 16
local whBestBtn = makeButton(warehousePanel, UDim2.new(0.32, -8, 0, 36),
	UDim2.new(0.68, -4, 1, -42), "⚡ 最強", Color3.fromRGB(235, 155, 40))
whBestBtn.TextSize = 16

local selBaseSlot = nil
local selWhIdx = nil
local baseButtons = {}
local whButtons = {}
local baseCharBySlot = {}
local whCharByIdx = {}

local function updateWhSelectionColors()
	for slotIdx, btn in pairs(baseButtons) do
		btn.BackgroundColor3 = (slotIdx == selBaseSlot)
			and Color3.fromRGB(255, 220, 100) or Color3.fromRGB(255, 255, 255)
	end
	for whIdx, btn in pairs(whButtons) do
		btn.BackgroundColor3 = (whIdx == selWhIdx)
			and Color3.fromRGB(160, 215, 255) or Color3.fromRGB(255, 255, 255)
	end
end

local function makeWhTile(parent, order, charText, incomeVal)
	local btn = Instance.new("TextButton")
	btn.LayoutOrder = order
	btn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	btn.BorderSizePixel = 0
	btn.Text = ""
	btn.Parent = parent
	addCorner(btn, 6)
	local cLbl = Instance.new("TextLabel")
	cLbl.Size = UDim2.new(1, -2, 0, 24)
	cLbl.Position = UDim2.new(0, 1, 0, 2)
	cLbl.BackgroundTransparency = 1
	cLbl.Font = Enum.Font.SourceSansBold
	cLbl.TextSize = 20
	cLbl.TextScaled = true
	cLbl.TextColor3 = Color3.fromRGB(50, 35, 75)
	cLbl.Text = charText or "?"
	cLbl.Parent = btn
	local iLbl = Instance.new("TextLabel")
	iLbl.Size = UDim2.new(1, -2, 0, 16)
	iLbl.Position = UDim2.new(0, 1, 0, 26)
	iLbl.BackgroundTransparency = 1
	iLbl.Font = Enum.Font.SourceSansBold
	iLbl.TextSize = 11
	iLbl.TextColor3 = Color3.fromRGB(115, 95, 135)
	iLbl.Text = formatMoney(incomeVal or 0)
	iLbl.Parent = btn
	return btn
end

local function renderWarehouse()
	selBaseSlot = nil
	selWhIdx = nil
	baseButtons = {}
	whButtons = {}
	baseCharBySlot = {}
	whCharByIdx = {}
	for _, ch in ipairs(whBaseBody:GetChildren()) do
		if ch:IsA("GuiObject") then ch:Destroy() end
	end
	for _, ch in ipairs(whStoreBody:GetChildren()) do
		if ch:IsA("GuiObject") then ch:Destroy() end
	end
	local okB, baseRes = pcall(function() return getBaseStateRemote:InvokeServer() end)
	local slots = (okB and baseRes and baseRes.slots) or {}
	local bCount = 0
	for _, s in ipairs(slots) do
		if s.hatched then
			bCount += 1
			local btn = makeWhTile(whBaseBody, bCount, s.char, s.income)
			local slotIdx = s.index
			baseButtons[slotIdx] = btn
			baseCharBySlot[slotIdx] = s.char
			btn.MouseButton1Click:Connect(function()
				selBaseSlot = (selBaseSlot == slotIdx) and nil or slotIdx
				updateWhSelectionColors()
			end)
		end
	end
	whBaseTitle.Text = "🏠 基地 " .. bCount .. "個"

	local okL, listRes = pcall(function() return warehouseActionRemote:InvokeServer("list") end)
	local items = (okL and listRes and listRes.warehouse) or {}
	local cap = (okL and listRes and listRes.cap) or 12
	whStoreTitle.Text = "📦 倉庫 " .. #items .. " / " .. cap .. "個"
	for idx, item in ipairs(items) do
		local btn = makeWhTile(whStoreBody, idx, item.char, item.income)
		local targetIdx = idx
		whButtons[targetIdx] = btn
		whCharByIdx[targetIdx] = item.char
		btn.MouseButton1Click:Connect(function()
			selWhIdx = (selWhIdx == targetIdx) and nil or targetIdx
			updateWhSelectionColors()
		end)
	end
end

whSwapBtn.MouseButton1Click:Connect(function()
	if selBaseSlot and selWhIdx then
		local ok, res = pcall(function()
			return warehouseActionRemote:InvokeServer("swap", selBaseSlot, selWhIdx)
		end)
		whMsg.Text = (ok and res and res.message) or "通信に失敗しちゃった"
		renderWarehouse()
	elseif selBaseSlot then
		local ok, res = pcall(function()
			return warehouseActionRemote:InvokeServer("store", selBaseSlot)
		end)
		whMsg.Text = (ok and res and res.message) or "通信に失敗しちゃった"
		renderWarehouse()
	elseif selWhIdx then
		local ok, res = pcall(function()
			return warehouseActionRemote:InvokeServer("retrieve", selWhIdx)
		end)
		whMsg.Text = (ok and res and res.message) or "通信に失敗しちゃった"
		renderWarehouse()
	else
		whMsg.Text = "移動したい文字を選んでね！（両方で入れ替え）"
	end
end)

local buyoutConfirmModal = Instance.new("Frame")
buyoutConfirmModal.Name = "BuyoutConfirmModal"
buyoutConfirmModal.Size = UDim2.new(0, 340, 0, 250)
buyoutConfirmModal.Position = UDim2.new(0.5, -170, 0.5, -125)
buyoutConfirmModal.BackgroundColor3 = Color3.fromRGB(252, 248, 238)
buyoutConfirmModal.BorderSizePixel = 0
buyoutConfirmModal.Visible = false
buyoutConfirmModal.ZIndex = 32
buyoutConfirmModal.Parent = warehousePanel
addCorner(buyoutConfirmModal, 14)
local bcmStroke = Instance.new("UIStroke")
bcmStroke.Color = Color3.fromRGB(165, 110, 220)
bcmStroke.Thickness = 3
bcmStroke.Parent = buyoutConfirmModal

local bcmText = Instance.new("TextLabel")
bcmText.Size = UDim2.new(1, -28, 1, -76)
bcmText.Position = UDim2.new(0, 14, 0, 14)
bcmText.BackgroundTransparency = 1
bcmText.Font = Enum.Font.SourceSansBold
bcmText.TextSize = 18
bcmText.LineHeight = 1.25
bcmText.TextWrapped = true
bcmText.TextXAlignment = Enum.TextXAlignment.Center
bcmText.TextYAlignment = Enum.TextYAlignment.Center
bcmText.TextColor3 = Color3.fromRGB(55, 38, 80)
bcmText.Text = ""
bcmText.ZIndex = 33
bcmText.Parent = buyoutConfirmModal

local bcmYesBtn = makeButton(buyoutConfirmModal, UDim2.new(0.42, 0, 0, 42),
	UDim2.new(0.06, 0, 1, -54), "はい", Color3.fromRGB(165, 110, 220))
bcmYesBtn.TextSize = 20
bcmYesBtn.ZIndex = 33
local bcmNoBtn = makeButton(buyoutConfirmModal, UDim2.new(0.42, 0, 0, 42),
	UDim2.new(0.52, 0, 1, -54), "いいえ", Color3.fromRGB(150, 150, 165))
bcmNoBtn.TextSize = 20
bcmNoBtn.ZIndex = 33

local pendingBuyoutType = nil
local pendingBuyoutIdx = nil

bcmNoBtn.MouseButton1Click:Connect(function()
	buyoutConfirmModal.Visible = false
	pendingBuyoutType = nil
	pendingBuyoutIdx = nil
end)

bcmYesBtn.MouseButton1Click:Connect(function()
	local srcType, srcIdx = pendingBuyoutType, pendingBuyoutIdx
	buyoutConfirmModal.Visible = false
	pendingBuyoutType = nil
	pendingBuyoutIdx = nil
	if not srcType or not srcIdx then return end
	local ok, res = pcall(function()
		return buyoutKanjiRemote:InvokeServer("", srcType, srcIdx)
	end)
	whMsg.Text = (ok and res and res.message) or "通信に失敗しちゃった"
	renderWarehouse()
end)

whBuyBtn.MouseButton1Click:Connect(function()
	if selBaseSlot and selWhIdx then
		whMsg.Text = "買い取りたい文字は1つだけ選んでね！"
		return
	end
	local srcType, srcIdx, selChar = nil, nil, nil
	if selBaseSlot then
		srcType, srcIdx, selChar = "base", selBaseSlot, baseCharBySlot[selBaseSlot]
	elseif selWhIdx then
		srcType, srcIdx, selChar = "warehouse", selWhIdx, whCharByIdx[selWhIdx]
	else
		whMsg.Text = "買い取りたい文字を基地か倉庫から1つ選んでね！"
		return
	end
	local price = nil
	local okD, d = pcall(function() return getDictRemote:InvokeServer() end)
	if okD and d and d.pages then
		for _, page in ipairs(d.pages) do
			for _, info in ipairs(page.items or {}) do
				if info.char == selChar then
					price = info.buyoutPrice
					break
				end
			end
			if price ~= nil then break end
		end
	end
	local priceStr = (price ~= nil) and (formatMoney(price) .. "円") or "取得中"
	pendingBuyoutType = srcType
	pendingBuyoutIdx = srcIdx
	bcmText.Text = "買取価格 " .. priceStr .. "\n\n買い取った文字は、\nひらがなエリアで同じ性能の文字を\n1つだけ作ることができるようになります。\n\n買い取りますか？"
	buyoutConfirmModal.Visible = true
end)

whBestBtn.MouseButton1Click:Connect(function()
	local ok, res = pcall(function()
		return warehouseActionRemote:InvokeServer("best")
	end)
	whMsg.Text = (ok and res and res.message) or "通信に失敗しちゃった"
	renderWarehouse()
end)

local whButton = makeIconButton(12, "📦", Color3.fromRGB(100, 140, 210))
whButton.MouseButton1Click:Connect(function()
	if warehousePanel.Visible then
		warehousePanel.Visible = false
	else
		for _, p in ipairs(allPanels) do
			if p ~= warehousePanel then p.Visible = false end
		end
		whMsg.Text = "1つ選ぶと移動、上下1つずつ選ぶと入れ替えできるよ"
		warehousePanel.Visible = true
		renderWarehouse()
	end
end)
end
setupDictWarehouse()

-- ===== v16: オフラインボーナス受け取りモーダル（既存アセットに被らない画面中央表示）=====
do
	local offlineFrame = Instance.new("Frame")
	offlineFrame.Name = "OfflineBonusModal"
	offlineFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	offlineFrame.Size = UDim2.new(0, 320, 0, 190)
	offlineFrame.Position = UDim2.new(0.5, 0, 0.5, 0)
	offlineFrame.BackgroundColor3 = Color3.fromRGB(255, 250, 235)
	offlineFrame.BorderSizePixel = 0
	offlineFrame.ZIndex = 30
	offlineFrame.Visible = false
	offlineFrame.Parent = gui
	addCorner(offlineFrame, 16)
	local offlineStroke = Instance.new("UIStroke")
	offlineStroke.Color = Color3.fromRGB(220, 165, 55)
	offlineStroke.Thickness = 3
	offlineStroke.Parent = offlineFrame

	local offlineTitle = Instance.new("TextLabel")
	offlineTitle.Size = UDim2.new(1, -24, 0, 36)
	offlineTitle.Position = UDim2.new(0, 12, 0, 12)
	offlineTitle.BackgroundTransparency = 1
	offlineTitle.Font = Enum.Font.SourceSansBold
	offlineTitle.TextSize = 24
	offlineTitle.TextColor3 = Color3.fromRGB(70, 45, 95)
	offlineTitle.Text = "💰 おかえりなさい！"
	offlineTitle.ZIndex = 31
	offlineTitle.Parent = offlineFrame

	local offlineText = Instance.new("TextLabel")
	offlineText.Size = UDim2.new(1, -28, 0, 68)
	offlineText.Position = UDim2.new(0, 14, 0, 52)
	offlineText.BackgroundTransparency = 1
	offlineText.Font = Enum.Font.SourceSansBold
	offlineText.TextSize = 20
	offlineText.TextWrapped = true
	offlineText.TextColor3 = Color3.fromRGB(55, 35, 75)
	offlineText.Text = ""
	offlineText.ZIndex = 31
	offlineText.Parent = offlineFrame

	local offlineOkBtn = makeButton(offlineFrame, UDim2.new(0, 160, 0, 44),
		UDim2.new(0.5, -80, 1, -56), "OK", Color3.fromRGB(80, 180, 100))
	offlineOkBtn.TextSize = 22
	offlineOkBtn.ZIndex = 31

	local claimingOffline = false
	local function formatElapsedJP(secs)
		local mins = math.floor((secs or 0) / 60)
		local hrs = math.floor(mins / 60)
		local remMins = mins % 60
		if hrs > 0 then
			return remMins > 0 and (hrs .. "時間" .. remMins .. "分") or (hrs .. "時間")
		end
		return math.max(1, mins) .. "分"
	end

	local function refreshOfflineModal()
		local bonus = tonumber(player:GetAttribute("PendingOfflineBonus")) or 0
		if bonus > 0 and not claimingOffline then
			local secs = tonumber(player:GetAttribute("PendingOfflineSecs")) or 0
			offlineText.Text = "留守の間に\n" .. formatMoney(bonus) .. "円 稼いだよ！\n（" .. formatElapsedJP(secs) .. "）"
			offlineOkBtn.Active = true
			offlineOkBtn.Text = "OK"
			offlineFrame.Visible = true
		elseif bonus <= 0 then
			offlineFrame.Visible = false
		end
	end

	offlineOkBtn.MouseButton1Click:Connect(function()
		if claimingOffline then return end
		claimingOffline = true
		offlineOkBtn.Active = false
		local ok, res = pcall(function()
			return buyoutKanjiRemote:InvokeServer("__OFFLINE_CLAIM__")
		end)
		offlineFrame.Visible = false
		claimingOffline = false
		if ok and res and res.success then
			if playSfx then playSfx("buy") end
			if res.message then showAnnounce(res.message) end
		end
	end)

	player:GetAttributeChangedSignal("PendingOfflineBonus"):Connect(refreshOfflineModal)
	task.defer(refreshOfflineModal)
end

local panelBackdrop = Instance.new("TextButton")
panelBackdrop.Name = "PanelBackdrop"
panelBackdrop.Size = UDim2.new(1, 0, 1, 0)
panelBackdrop.BackgroundTransparency = 1
panelBackdrop.Text = ""
panelBackdrop.AutoButtonColor = false
panelBackdrop.ZIndex = 0
panelBackdrop.Visible = false
panelBackdrop.Parent = gui
local rightIconPanels = { benchPanel, zukanPanel, shopPanel, dictPanel, warehousePanel }
local function syncPanelBackdrop()
	local anyOpen = false
	for _, p in ipairs(rightIconPanels) do
		if p and p.Visible then anyOpen = true break end
	end
	panelBackdrop.Visible = anyOpen
end
for _, p in ipairs(rightIconPanels) do
	if p then
		p:GetPropertyChangedSignal("Visible"):Connect(syncPanelBackdrop)
	end
end
panelBackdrop.Activated:Connect(function()
	for _, p in ipairs(rightIconPanels) do
		if p then p.Visible = false end
	end
end)
syncPanelBackdrop()
end

-- local上限200対策: 消耗品・持ち物ブロックを関数化（中身の動作は同じ）
local ITEM_BUTTONS, itemButtons, startRadar
local function setupItemBar()
-- ===== 消耗品ボタン（画面の上まん中。個数つき）=====
-- スマホ横画面でも右アイコン列・左HUDと重ならない位置に置く
ITEM_BUTTONS = {
	{ kind = "bell", icon = "🔔", color = Color3.fromRGB(240, 190, 60) },
	{ kind = "flute", icon = "🎵", color = Color3.fromRGB(110, 190, 140) },
	{ kind = "radar", icon = "📡", color = Color3.fromRGB(80, 170, 230) },
	{ kind = "firework", icon = "🎆", color = Color3.fromRGB(230, 110, 170) },
	-- ガチャ限定の消耗品
	{ kind = "speed", icon = "👟", color = Color3.fromRGB(240, 130, 70) },
	{ kind = "jump", icon = "🦘", color = Color3.fromRGB(120, 200, 110) },
	{ kind = "shield", icon = "🛡️", color = Color3.fromRGB(100, 160, 240) },
	{ kind = "glowup", icon = "🌟", color = Color3.fromRGB(250, 220, 90) },
	{ kind = "income", icon = "💰", color = Color3.fromRGB(230, 190, 80) },
	{ kind = "wing", icon = "🪽", color = Color3.fromRGB(150, 210, 255) },
	{ kind = "call", icon = "📣", color = Color3.fromRGB(255, 170, 80) },
	{ kind = "gild", icon = "✨", color = Color3.fromRGB(255, 205, 70) },
	{ kind = "can", icon = "🥫", name = "空き缶", color = Color3.fromRGB(180, 180, 190) },
	{ kind = "gum", icon = "🍬", name = "噛んだガム", color = Color3.fromRGB(240, 160, 200) },
	{ kind = "squeeze", icon = "🧽", name = "スクイーズ", color = Color3.fromRGB(250, 220, 120) },
}
local ITEM_NAMES = {
	bell = "黄金の空を呼ぶ鈴", flute = "守り手が眠る笛",
	radar = "文字レーダー", firework = "花火",
	speed = "スピードのくつ下", jump = "ジャンプのくつ下",
	shield = "まもりのお守り", glowup = "光りの粉",
	income = "収入アップ", wing = "そらとぶ羽",
	call = "欲しい文字を呼ぶボタン", gild = "金文字チケット",
	can = "空き缶", gum = "噛んだガム", squeeze = "スクイーズ",
}
itemButtons = {}
local radarFolder = nil
local radarToken = 0

local function clearRadarMarkers()
	if radarFolder then
		radarFolder:Destroy()
		radarFolder = nil
	end
end

local function drawRadarMarkers(markers)
	clearRadarMarkers()
	if not markers or #markers == 0 then
		return
	end
	radarFolder = Instance.new("Folder")
	radarFolder.Name = "RadarMarkers"
	radarFolder.Parent = workspace
	for _, marker in ipairs(markers) do
		local beam = Instance.new("Part")
		beam.Name = "RadarBeam"
		beam.Shape = Enum.PartType.Cylinder
		beam.Size = Vector3.new(90, 3, 3)
		beam.CFrame = CFrame.new(marker.x, marker.y + 45, marker.z)
			* CFrame.Angles(0, 0, math.rad(90))
		beam.Color = marker.gate and Color3.fromRGB(255, 210, 60)
			or Color3.fromRGB(90, 220, 255)
		beam.Material = Enum.Material.Neon
		beam.Transparency = 0.45
		beam.Anchored = true
		beam.CanCollide = false
		-- CanQueryがtrueだと、卵の「盗む！」プロンプトの視線判定
		-- （RequiresLineOfSight）が光の柱に塞がれて盗めなくなる
		beam.CanQuery = false
		beam.CanTouch = false
		beam.Parent = radarFolder
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.new(0, 90, 0, 90)
		gui.StudsOffset = Vector3.new(0, 10, 0)
		gui.AlwaysOnTop = true
		gui.Parent = beam
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(1, 0, 1, 0)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.SourceSansBold
		label.TextSize = 52
		label.Text = marker.gate and "⭐" or "📡"
		label.Parent = gui
	end
end

startRadar = function(markers, length)
	radarToken = radarToken + 1
	local token = radarToken
	drawRadarMarkers(markers)
	task.spawn(function()
		local elapsed = 0
		while elapsed < (length or 180) and radarToken == token do
			task.wait(10)
			elapsed = elapsed + 10
			if radarToken ~= token then
				return
			end
			local ok, fresh = pcall(function()
				return radarMarkersRemote:InvokeServer()
			end)
			if not ok or not fresh then
				break
			end
			drawRadarMarkers(fresh)
		end
		if radarToken == token then
			clearRadarMarkers()
		end
	end)
end

do
local lastItemCounts = nil
local bagPanel, bagTitle = makePanel("🎒")
local bagList = Instance.new("ScrollingFrame")
bagList.Size = UDim2.new(1, -32, 1, -130)
bagList.Position = UDim2.new(0, 16, 0, 66)
bagList.BackgroundColor3 = Color3.fromRGB(245, 238, 220)
bagList.BorderSizePixel = 0
bagList.Parent = bagPanel
addCorner(bagList, 12)
local bagLayout = Instance.new("UIListLayout")
bagLayout.Padding = UDim.new(0, 6)
bagLayout.Parent = bagList
setupScroll(bagList, bagLayout)
local bagTargetLabel = Instance.new("TextLabel")
bagTargetLabel.Size = UDim2.new(1, -216, 0, 44)
bagTargetLabel.Position = UDim2.new(0, 16, 1, -56)
bagTargetLabel.BackgroundTransparency = 1
bagTargetLabel.Font = Enum.Font.SourceSansBold
bagTargetLabel.TextSize = 18
bagTargetLabel.TextXAlignment = Enum.TextXAlignment.Left
bagTargetLabel.TextColor3 = Color3.fromRGB(80, 60, 110)
bagTargetLabel.Text = "🎁 -"
bagTargetLabel.Parent = bagPanel
local bagTargetButton = makeButton(bagPanel, UDim2.new(0, 184, 0, 44),
	UDim2.new(1, -200, 1, -56), "🎁 相手", Color3.fromRGB(150, 140, 200))
local bagGiveTarget = nil
local function refreshBagTarget()
	local others = {}
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= player then
			table.insert(others, other)
		end
	end
	if bagGiveTarget and not bagGiveTarget.Parent then
		bagGiveTarget = nil
	end
	if not bagGiveTarget and #others > 0 then
		bagGiveTarget = others[1]
	end
	bagTargetLabel.Text = "🎁 "
		.. (bagGiveTarget and bagGiveTarget.DisplayName or "-")
end
bagTargetButton.Activated:Connect(function()
	local others = {}
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= player then
			table.insert(others, other)
		end
	end
	if #others == 0 then
		return
	end
	local index = 1
	for i, other in ipairs(others) do
		if other == bagGiveTarget then
			index = i % #others + 1
			break
		end
	end
	bagGiveTarget = others[index]
	refreshBagTarget()
end)

local function bagAction(action, kind)
	local ok, result = pcall(function()
		return bagActionRemote:InvokeServer(action, kind,
			bagGiveTarget and bagGiveTarget.UserId or nil)
	end)
	if ok and result and result.itemCounts then
		refreshItemBar(result.itemCounts)
	end
end

local function renderBag()
	for _, child in ipairs(bagList:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	local counts = lastItemCounts or {}
	local bag = counts.bag or {}
	bagTitle.Text = "🎒 " .. (counts.bagTotal or 0) .. "/5"
	refreshBagTarget()
	for _, def in ipairs(ITEM_BUTTONS) do
		local kind = def.kind
		local total = counts[kind] or 0
		local inBag = bag[kind] or 0
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -12, 0, 52)
		row.BackgroundColor3 = total > 0
			and Color3.fromRGB(255, 255, 255)
			or Color3.fromRGB(232, 226, 210)
		row.Parent = bagList
		addCorner(row, 10)
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(1, -372, 1, 0)
		label.Position = UDim2.new(0, 10, 0, 0)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.SourceSansBold
		label.TextSize = 18
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextColor3 = Color3.fromRGB(60, 50, 80)
		label.Text = def.icon .. " " .. (ITEM_NAMES[kind] or kind)
			.. "　🎒" .. inBag .. " / " .. total
		label.Parent = row
		local actions = {}
		if kind ~= "can" and kind ~= "gum" and kind ~= "squeeze"
			and kind ~= "gild" then
			table.insert(actions, { "使う", function()
				if kind == "call" then
					bagPanel.Visible = false
					openCallPicker()
					return
				end
				local ok, result = pcall(function()
					return useItemRemote:InvokeServer(kind)
				end)
				if not ok or not result then
					return
				end
				if result.itemCounts then
					refreshItemBar(result.itemCounts)
				end
				if result.message and result.message ~= "" then
					showAnnounce(result.message)
				end
				if kind == "radar" and result.success then
					startRadar(result.markers, result.radarLength)
				end
			end })
		end
		table.insert(actions, { "入れる", function() bagAction("in", kind) end })
		table.insert(actions, { "出す", function() bagAction("out", kind) end })
		table.insert(actions, { "捨てる", function() bagAction("drop", kind) end })
		table.insert(actions, { "渡す", function() bagAction("give", kind) end })
		for i, action in ipairs(actions) do
			local button = makeButton(row, UDim2.new(0, 68, 0, 40),
				UDim2.new(1, -72 * (#actions - i + 1) - 4, 0, 6),
				action[1], def.color)
			button.TextSize = 16
			button.ZIndex = 5
			local fn = action[2]
			button.Activated:Connect(fn)
			makeDragScrollable(button, bagList)
		end
	end
end

function refreshItemBar(counts)
	if not counts then
		return
	end
	lastItemCounts = counts
	if itemButtons.bag then
		itemButtons.bag.Text = "🎒\n" .. (counts.bagTotal or 0) .. "/5"
	end
	if refreshPocketBar then
		refreshPocketBar(counts)
	end
	if bagPanel.Visible then
		renderBag()
	end
end
toggleBagPanel = function()
	bagPanel.Visible = not bagPanel.Visible
	if bagPanel.Visible then
		local ok, counts = pcall(function()
			return getItemsRemote:InvokeServer()
		end)
		if ok and counts then
			refreshItemBar(counts)
		else
			renderBag()
		end
	end
end
end
end
setupItemBar()


-- local上限200対策: 呼ぶ文字パネルを関数化（中身の動作は同じ）
local function setupCallPanel()
-- ===== 📣 欲しい文字を呼ぶ（ガチャ伝説のボタン）=====
local callPanel = makePanel("📣 欲しい文字を呼ぶ")
local callSearch = Instance.new("TextBox")
callSearch.Size = UDim2.new(1, -32, 0, 40)
callSearch.Position = UDim2.new(0, 16, 0, 58)
callSearch.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
callSearch.Font = Enum.Font.SourceSansBold
callSearch.TextSize = 20
callSearch.PlaceholderText = "文字や読みでさがす（例: 龍、りゅう）"
callSearch.Text = ""
callSearch.Parent = callPanel
addCorner(callSearch, 10)

local callAreaRow = Instance.new("Frame")
callAreaRow.Size = UDim2.new(1, -32, 0, 80)
callAreaRow.Position = UDim2.new(0, 16, 0, 104)
callAreaRow.BackgroundTransparency = 1
callAreaRow.Parent = callPanel
local callAreaLayout = Instance.new("UIGridLayout")
callAreaLayout.CellSize = UDim2.new(0, 70, 0, 36)
callAreaLayout.CellPadding = UDim2.new(0, 4, 0, 4)
callAreaLayout.Parent = callAreaRow

local callList = Instance.new("ScrollingFrame")
callList.Size = UDim2.new(1, -32, 1, -266)
callList.Position = UDim2.new(0, 16, 0, 190)
callList.BackgroundColor3 = Color3.fromRGB(245, 238, 220)
callList.BorderSizePixel = 0
callList.Parent = callPanel
addCorner(callList, 12)
local callGrid = Instance.new("UIGridLayout")
callGrid.CellSize = UDim2.new(0, 68, 0, 58)
callGrid.CellPadding = UDim2.new(0, 6, 0, 6)
callGrid.Parent = callList
setupScroll(callList, callGrid)

local callSelected = Instance.new("TextLabel")
callSelected.Size = UDim2.new(1, -216, 0, 52)
callSelected.Position = UDim2.new(0, 16, 1, -64)
callSelected.BackgroundTransparency = 1
callSelected.Font = Enum.Font.SourceSansBold
callSelected.TextSize = 20
callSelected.TextWrapped = true
callSelected.TextXAlignment = Enum.TextXAlignment.Left
callSelected.TextColor3 = Color3.fromRGB(80, 60, 110)
callSelected.Text = "呼びたい文字を選んでね"
callSelected.Parent = callPanel

local callConfirm = makeButton(callPanel, UDim2.new(0, 184, 0, 52),
	UDim2.new(1, -200, 1, -64), "📣 呼ぶ！",
	Color3.fromRGB(230, 150, 60))
callConfirm.TextSize = 24

local callGroups, callAreaFilter, callChosen = nil, nil, nil
local function refreshCallList()
	for _, child in ipairs(callList:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	if not callGroups then
		return
	end
	local query = callSearch.Text
	for _, group in ipairs(callGroups) do
		if not callAreaFilter or callAreaFilter == group.area then
			for _, entry in ipairs(group.chars) do
				if query == "" or string.find(entry.char, query, 1, true)
					or string.find(entry.reading, query, 1, true) then
					local button = makeButton(callList,
						UDim2.new(0, 68, 0, 58), UDim2.new(0, 0, 0, 0),
						entry.char .. "\n" .. entry.reading,
						callChosen == entry.char
							and Color3.fromRGB(240, 170, 60)
							or Color3.fromRGB(120, 140, 220))
					button.TextSize = 20
					makeDragScrollable(button, callList)
					local char, reading, area =
						entry.char, entry.reading, group.area
					button.MouseButton1Click:Connect(function()
						if wasDragged(button) then
							return
						end
						callChosen = char
						callSelected.Text = "「" .. char .. "」（"
							.. reading .. "・" .. area
							.. "）を呼ぶ？ ボタンは1回でなくなるよ"
						refreshCallList()
					end)
				end
			end
		end
	end
end
callSearch:GetPropertyChangedSignal("Text"):Connect(refreshCallList)

local function refreshCallAreas()
	for _, child in ipairs(callAreaRow:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	if not callGroups then
		return
	end
	local areas = { "全部" }
	for _, group in ipairs(callGroups) do
		table.insert(areas, group.area)
	end
	for _, area in ipairs(areas) do
		local selected = (area == "全部" and not callAreaFilter)
			or callAreaFilter == area
		local button = makeButton(callAreaRow, UDim2.new(0, 72, 0, 38),
			UDim2.new(0, 0, 0, 0), area,
			selected and Color3.fromRGB(240, 170, 60)
				or Color3.fromRGB(150, 140, 180))
		button.TextSize = 16
		button.MouseButton1Click:Connect(function()
			callAreaFilter = area ~= "全部" and area or nil
			refreshCallAreas()
			refreshCallList()
		end)
	end
end

openCallPicker = function()
	local ok, result = pcall(function()
		return getCallCharsRemote:InvokeServer()
	end)
	if not ok or not result then
		showAnnounce("通信に失敗しちゃった。もう一度ためしてね")
		return
	end
	if (result.count or 0) <= 0 then
		showAnnounce("📣 呼ぶボタンを持ってないよ。ガチャの伝説で出るよ")
		return
	end
	callGroups = result.groups
	callAreaFilter = "ひらがな" -- 最初は1エリア分だけ出して軽くする
	callChosen = nil
	callSelected.Text = "呼びたい文字を選んでね（ボタン "
		.. result.count .. "個）"
	callPanel.Visible = true
	refreshCallAreas()
	refreshCallList()
end

callConfirm.MouseButton1Click:Connect(function()
	if not callChosen then
		callSelected.Text = "先に呼びたい文字を選んでね"
		return
	end
	local ok, result = pcall(function()
		return callCharRemote:InvokeServer(callChosen)
	end)
	if not ok or not result then
		showAnnounce("通信に失敗しちゃった。もう一度ためしてね")
		return
	end
	if result.itemCounts and refreshItemBar then
		refreshItemBar(result.itemCounts)
	end
	showAnnounce(result.message)
	if result.success then
		callPanel.Visible = false
		callChosen = nil
	end
end)

itemButtons.bag = makeButton(gui, UDim2.new(0, 56, 0, 56),
	UDim2.new(0.5, -28, 0, 8), "🎒\n0/5",
	Color3.fromRGB(240, 170, 60))
itemButtons.bag.TextSize = 19
itemButtons.bag.ZIndex = 25
itemButtons.bag.Active = true
itemButtons.bag.Activated:Connect(function()
	toggleBagPanel()
end)

task.spawn(function()
	local ok, counts = pcall(function()
		return getItemsRemote:InvokeServer()
	end)
	if ok and counts then
		refreshItemBar(counts)
	end
end)
end
setupCallPanel()

-- ===== ウインドウと画面上ボタンの重なり回避 =====
-- 消耗品ボタン（画面上まん中）と左上のお金・速さ表示は、
-- 図鑑・お店・組み合わせ台などのウインドウに重なるので、
-- どれか1つでも開いている間は隠し、閉じたら戻す。
-- 右側のアイコン列（🧪/📖/🛒）はパネル側が幅を予約して
-- 重ならないようにしてあるので、開いたままでも押せる。
function updatePanelHudVisibility()
	local anyOpen = false
	for _, panel in ipairs(allPanels) do
		if panel.Visible then
			anyOpen = true
			break
		end
	end
	moneyLabel.Visible = not anyOpen
	speedLabel.Visible = not anyOpen
	for _, button in pairs(itemButtons) do
		button.Visible = not anyOpen
	end
	if pocketBarRef then
		local inArenaNow = player:GetAttribute("InArena") == true
		pocketBarRef.Visible = (not anyOpen) and (not inArenaNow)
	end
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	local touchGui = playerGui and playerGui:FindFirstChild("TouchGui")
	if touchGui then
		touchGui.Enabled = not anyOpen
	end
end
updatePanelHudVisibility()

-- ===== 本を持って逃げる時専用: 半透明全体マップ＋守り手との距離 =====
local function setupMiniMap() -- local上限200対策: doブロックを関数化
	local MAP_MIN_X, MAP_MAX_X = -120, 1920
	local MAP_MIN_Z, MAP_MAX_Z = -480, 280
	local MAP_SAFE_X = 10
	local MAP_RIVER_XS = { 678, 1203, 1653 }

	local miniMap = Instance.new("Frame")
	miniMap.Name = "EscapeMiniMap"
	miniMap.AnchorPoint = Vector2.new(1, 0)
	miniMap.Position = UDim2.new(1, -78, 0, 76)
	miniMap.Size = UDim2.new(0, 62, 0, 148)
	miniMap.BackgroundColor3 = Color3.fromRGB(18, 24, 36)
	miniMap.BackgroundTransparency = 0.45
	miniMap.BorderSizePixel = 0
	miniMap.Visible = false
	miniMap.ZIndex = 12
	miniMap.Parent = gui
	addCorner(miniMap, 8)
	local mapStroke = Instance.new("UIStroke")
	mapStroke.Color = Color3.fromRGB(200, 220, 255)
	mapStroke.Transparency = 0.65
	mapStroke.Thickness = 1
	mapStroke.Parent = miniMap

	-- 安全地帯（上端の緑帯：進行方向と同じく上）
	local safeH = math.clamp((MAP_SAFE_X - MAP_MIN_X) / (MAP_MAX_X - MAP_MIN_X), 0.04, 0.25)
	local safeZone = Instance.new("Frame")
	safeZone.Size = UDim2.new(1, -4, safeH, 0)
	safeZone.Position = UDim2.new(0, 2, 0, 2)
	safeZone.BackgroundColor3 = Color3.fromRGB(90, 210, 120)
	safeZone.BackgroundTransparency = 0.72
	safeZone.BorderSizePixel = 0
	safeZone.ZIndex = 13
	safeZone.Parent = miniMap
	addCorner(safeZone, 6)

	-- 川（3本の細い水色ライン：横向き）
	for _, rx in ipairs(MAP_RIVER_XS) do
		local rv = (rx - MAP_MIN_X) / (MAP_MAX_X - MAP_MIN_X)
		local u1 = 1 - (110 - MAP_MIN_Z) / (MAP_MAX_Z - MAP_MIN_Z)
		local u2 = 1 - (-110 - MAP_MIN_Z) / (MAP_MAX_Z - MAP_MIN_Z)
		local riverLine = Instance.new("Frame")
		riverLine.AnchorPoint = Vector2.new(0, 0.5)
		riverLine.Size = UDim2.new(u2 - u1, 0, 0, 2)
		riverLine.Position = UDim2.new(u1, 0, rv, 0)
		riverLine.BackgroundColor3 = Color3.fromRGB(80, 175, 240)
		riverLine.BackgroundTransparency = 0.35
		riverLine.BorderSizePixel = 0
		riverLine.ZIndex = 13
		riverLine.Parent = miniMap
	end

	-- プレイヤー自身（青い点）
	local playerDot = Instance.new("Frame")
	playerDot.AnchorPoint = Vector2.new(0.5, 0.5)
	playerDot.Size = UDim2.new(0, 8, 0, 8)
	playerDot.BackgroundColor3 = Color3.fromRGB(60, 170, 255)
	playerDot.BorderSizePixel = 0
	playerDot.ZIndex = 15
	playerDot.Parent = miniMap
	addCorner(playerDot, 4)

	-- 追ってくる守り手（赤い点プール）
	local guardDots = {}
	local function getGuardDot(idx)
		if not guardDots[idx] then
			local dot = Instance.new("Frame")
			dot.AnchorPoint = Vector2.new(0.5, 0.5)
			dot.Size = UDim2.new(0, 7, 0, 7)
			dot.BackgroundColor3 = Color3.fromRGB(255, 75, 75)
			dot.BorderSizePixel = 0
			dot.ZIndex = 14
			dot.Visible = false
			dot.Parent = miniMap
			addCorner(dot, 4)
			guardDots[idx] = dot
		end
		return guardDots[idx]
	end

	-- バッグアイコンの下の「守り手との距離」表示
	local guardDistLabel = Instance.new("TextLabel")
	guardDistLabel.Name = "GuardDistLabel"
	guardDistLabel.AnchorPoint = Vector2.new(0.5, 0)
	guardDistLabel.Position = UDim2.new(0.5, 0, 0, 66)
	guardDistLabel.Size = UDim2.new(0, 154, 0, 22)
	guardDistLabel.BackgroundColor3 = Color3.fromRGB(20, 24, 34)
	guardDistLabel.BackgroundTransparency = 0.35
	guardDistLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	guardDistLabel.Font = Enum.Font.SourceSansBold
	guardDistLabel.TextSize = 13
	guardDistLabel.Text = ""
	guardDistLabel.Visible = false
	guardDistLabel.ZIndex = 24
	guardDistLabel.Parent = gui
	addCorner(guardDistLabel, 8)

	-- 進行方向（安全地帯＝-X側）が画面の上に来るよう右に90度回転
	local function toMapPos(pos)
		local u = math.clamp(1 - (pos.Z - MAP_MIN_Z) / (MAP_MAX_Z - MAP_MIN_Z), 0.08, 0.92)
		local v = math.clamp((pos.X - MAP_MIN_X) / (MAP_MAX_X - MAP_MIN_X), 0.04, 0.96)
		return UDim2.new(u, 0, v, 0)
	end

	task.spawn(function()
		local myUid = player.UserId
		while true do
			task.wait(0.1)
			local carryingNow = (player:GetAttribute("CarryCount") or 0) > 0
			local inArenaNow = player:GetAttribute("InArena") == true
			local anyOpen = false
			for _, panel in ipairs(allPanels) do
				if panel.Visible then
					anyOpen = true
					break
				end
			end
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if carryingNow and (not anyOpen) and (not inArenaNow) and root then
				miniMap.Visible = true
				playerDot.Position = toMapPos(root.Position)
				local world = workspace:FindFirstChild("MojiGame")
				local dotIdx = 0
				local minDist = nil
				if world then
					for _, child in ipairs(world:GetChildren()) do
						if child:IsA("Model") and child.Name == "守り手"
							and child:GetAttribute("ChasingUserId") == myUid then
							local body = child.PrimaryPart or child:FindFirstChild("Body")
							if body then
								dotIdx = dotIdx + 1
								local dot = getGuardDot(dotIdx)
								dot.Position = toMapPos(body.Position)
								dot.Visible = true
								local catchR = child:GetAttribute("CatchRadius") or 3.5
								local d = math.max(0, math.floor((body.Position - root.Position).Magnitude - catchR + 0.5))
								if not minDist or d < minDist then
									minDist = d
								end
							end
						end
					end
				end
				for i = dotIdx + 1, #guardDots do
					guardDots[i].Visible = false
				end
				if minDist ~= nil then
					guardDistLabel.Text = "守り手との距離：" .. minDist .. "m"
					guardDistLabel.TextColor3 = minDist <= 15
						and Color3.fromRGB(255, 130, 120)
						or Color3.fromRGB(255, 255, 255)
					guardDistLabel.Visible = true
				else
					guardDistLabel.Visible = false
				end
			else
				miniMap.Visible = false
				guardDistLabel.Visible = false
			end
		end
	end)
end
setupMiniMap()


-- ===== 効果音・音楽（Roblox標準サウンドだけ使う）=====
-- 外部アセットIDは使わず、rbxasset://sounds/ 配下の標準音を
-- 音程（PlaybackSpeed）と音量を変えて使い分ける。
-- BGMは標準のピーン音を五音階でゆっくり鳴らす小さなループ。
-- 夜は低くゆっくり、黄金の空は高く明るく変わる。
local SOUND_ASSETS = {
	ping = "rbxasset://sounds/electronicpingshort.wav",
	swoosh = "rbxasset://sounds/swoosh.wav",
	oof = "rbxasset://sounds/uuhhh.mp3",
	land = "rbxasset://sounds/action_jump_land.mp3",
	jump = "rbxasset://sounds/action_jump.mp3",
}
local soundMuted = false
local musicMode = "day" -- day / night / golden
local soundFolder = Instance.new("Folder")
soundFolder.Name = "MojiSounds"
soundFolder.Parent = gui

local function playTone(asset, pitch, volume, delaySeconds)
	if soundMuted then
		return
	end
	local function fire()
		if soundMuted then
			return
		end
		local sound = Instance.new("Sound")
		sound.SoundId = SOUND_ASSETS[asset] or SOUND_ASSETS.ping
		sound.PlaybackSpeed = pitch or 1
		sound.Volume = math.clamp(volume or 0.25, 0, 0.6) -- 音量上限
		sound.Parent = soundFolder
		sound:Play()
		task.delay(3, function()
			sound:Destroy()
		end)
	end
	if delaySeconds and delaySeconds > 0 then
		task.delay(delaySeconds, fire)
	else
		fire()
	end
end

-- 場面ごとの効果音（音量は控えめ。スマホでもうるさくない範囲）
local SFX = {
	dictReady = { { "ding", 1.25, 0.22, 0 }, { "ding", 1.5, 0.24, 0.12 }, { "ding", 1.88, 0.28, 0.24 } },
	steal = { { "swoosh", 1.3, 0.32 }, { "ping", 1.6, 0.18, 0.08 } },
	escape = { { "ping", 1.2, 0.22 }, { "ping", 1.8, 0.22, 0.14 } },
	hatch = { { "ping", 1.5, 0.25 }, { "ping", 2.0, 0.25, 0.13 },
		{ "ping", 2.5, 0.2, 0.26 } },
	discovery = { { "ping", 1.8, 0.28 }, { "ping", 2.4, 0.28, 0.12 },
		{ "ping", 3.0, 0.24, 0.24 } },
	gate = { { "ping", 0.9, 0.3 }, { "ping", 1.35, 0.3, 0.18 },
		{ "ping", 1.8, 0.3, 0.36 }, { "swoosh", 0.8, 0.25, 0.1 } },
	fanfare = { { "ping", 1.2, 0.3 }, { "ping", 1.5, 0.3, 0.14 },
		{ "ping", 1.8, 0.3, 0.28 }, { "ping", 2.4, 0.32, 0.42 } },
	anger = { { "oof", 0.55, 0.34 }, { "oof", 0.45, 0.3, 0.22 } },
	caught = { { "oof", 1.0, 0.45 }, { "land", 0.7, 0.3, 0.05 } },
	shield = { { "ping", 2.2, 0.3 }, { "swoosh", 1.1, 0.25 } },
	gacha = { { "ping", 1.4, 0.24 }, { "ping", 1.9, 0.24, 0.1 },
		{ "ping", 2.3, 0.24, 0.2 } },
	gachaRare = { { "ping", 1.4, 0.3 }, { "ping", 1.9, 0.3, 0.1 },
		{ "ping", 2.3, 0.3, 0.2 }, { "ping", 2.8, 0.32, 0.32 },
		{ "ping", 3.4, 0.3, 0.46 } },
	buy = { { "ping", 1.35, 0.24 }, { "ping", 1.8, 0.2, 0.09 } },
	combine = { { "ping", 1.6, 0.26 }, { "ping", 2.1, 0.24, 0.11 } },
	fail = { { "ping", 0.55, 0.2 }, { "ping", 0.45, 0.18, 0.16 } },
	nearMiss = { { "swoosh", 1.85, 0.24 }, { "ping", 2.15, 0.26, 0.04 }, { "ping", 2.85, 0.22, 0.11 } },
	hit = { { "land", 1.35, 0.42 }, { "swoosh", 1.75, 0.26, 0.02 } },
	hitWeak = { { "ping", 2.55, 0.36 }, { "land", 1.55, 0.4, 0.02 }, { "ping", 3.25, 0.26, 0.07 } },
	hitArmor = { { "land", 0.72, 0.26 }, { "ping", 0.78, 0.18, 0.02 } },
	playerHurt = { { "oof", 0.9, 0.48 }, { "land", 0.6, 0.35, 0.04 } },
	chargeWarn = { { "ping", 0.75, 0.26 }, { "ping", 1.05, 0.28, 0.12 } },
	dizzy = { { "ping", 1.9, 0.2 }, { "ping", 1.4, 0.2, 0.11 }, { "ping", 1.9, 0.2, 0.22 }, { "ping", 1.4, 0.18, 0.33 } },
	knockback = { { "swoosh", 0.75, 0.42 }, { "oof", 0.65, 0.36, 0.05 } },
	fireBreath = { { "swoosh", 0.55, 0.42 }, { "swoosh", 0.95, 0.3, 0.12 } },
	applause = {
		{ "land", 1.8, 0.2 }, { "land", 2.2, 0.18, 0.09 }, { "land", 1.6, 0.2, 0.16 },
		{ "land", 2.0, 0.2, 0.25 }, { "land", 2.4, 0.18, 0.34 }, { "land", 1.7, 0.2, 0.44 },
		{ "land", 2.1, 0.22, 0.56 }, { "land", 1.9, 0.18, 0.68 }, { "land", 2.3, 0.18, 0.82 },
		{ "land", 1.8, 0.16, 0.98 }, { "land", 2.2, 0.14, 1.15 },
	},
}
function playSfx(kind)
	if kind == "night" or kind == "dawn" or kind == "golden" then
		musicMode = kind == "dawn" and "day" or kind
		if kind == "golden" then
			playTone("ping", 2.0, 0.22)
			playTone("ping", 2.6, 0.22, 0.16)
		elseif kind == "night" then
			playTone("ping", 0.8, 0.16)
		else
			playTone("ping", 1.4, 0.18)
		end
		return
	end
	local notes = SFX[kind]
	if not notes then
		return
	end
	for _, note in ipairs(notes) do
		playTone(note[1], note[2], note[3], note[4])
	end
end
playSoundRemote.OnClientEvent:Connect(playSfx)

-- ミュートボタン（右アイコン列の下。パネルと重ならない）
local muteButton = makeIconButton(242, "🔊", Color3.fromRGB(120, 130, 150))
muteButton.MouseButton1Click:Connect(function()
	soundMuted = not soundMuted
	muteButton.Text = soundMuted and "🔇" or "🔊"
	if not soundMuted then
		playTone("ping", 1.6, 0.2)
	end
end)

-- BGM: 五音階の小さなループ。昼・夜・黄金の空で音程と速さが変わる。
task.spawn(function()
	local melody = { 1, 1.125, 1.26, 1.5, 1.68, 1.5, 1.26, 1.125,
		1, 0.89, 1, 1.26, 1.5, 1.26, 1.125, 1 }
	local step = 0
	while true do
		local interval = musicMode == "night" and 0.72
			or (musicMode == "golden" and 0.36 or 0.48)
		task.wait(interval)
		if not soundMuted then
			step = step % #melody + 1
			local base = musicMode == "night" and 0.62
				or (musicMode == "golden" and 1.05 or 0.84)
			-- 4拍に1回だけ低音を添える
			if step % 4 == 1 then
				playTone("ping", base * 0.5, 0.05)
			end
			playTone("ping", base * melody[step],
				musicMode == "night" and 0.055 or 0.075)
		end
	end
end)

-- ===== 足音 =====
-- 自分の足音: 走っている間、速さに合わせて小さく鳴る。
-- 守り手の足音: 距離が近いほど大きく（上限つき）、
-- 追いかけられていると焦る。追加守り手も同じ「守り手」モデル。
task.spawn(function()
	local stepSide = 0
	local lastStepAt = 0
	local guardState = {} -- [model] = { pos, lastStepAt, side }
	while true do
		task.wait(0.08)
		local character = player.Character
		local root = character
			and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character
			and character:FindFirstChildOfClass("Humanoid")
		if root and humanoid and not soundMuted then
			local now = os.clock()
			local vel = root.AssemblyLinearVelocity
			local flatSpeed = math.sqrt(vel.X * vel.X + vel.Z * vel.Z)
			local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
			if flatSpeed > 5 and grounded then
				local interval = math.clamp(7.5 / flatSpeed, 0.22, 0.5)
				if now - lastStepAt >= interval then
					lastStepAt = now
					stepSide = 1 - stepSide
					playTone("land", stepSide == 0 and 0.85 or 0.75,
						math.clamp(0.05 + flatSpeed * 0.003, 0.06, 0.16))
				end
			end
			-- 守り手の足音（距離で音量。近いほど大きく、上限0.5）
			local world = workspace:FindFirstChild("MojiGame")
			if world then
				local seen = {}
				for _, child in ipairs(world:GetChildren()) do
					if child:IsA("Model") and child.Name == "守り手"
						and child.PrimaryPart then
						seen[child] = true
						local body = child.PrimaryPart
						local state = guardState[child]
						if not state then
							state = { pos = body.Position,
								lastStepAt = 0, side = 0 }
							guardState[child] = state
						end
						local moved = (body.Position - state.pos).Magnitude
						state.pos = body.Position
						local guardSpeed = moved / 0.08
						local dist = (body.Position - root.Position).Magnitude
						if guardSpeed > 4 and dist < 95 then
							local interval = math.clamp(
								11 / guardSpeed, 0.24, 0.6)
							if now - state.lastStepAt >= interval then
								state.lastStepAt = now
								state.side = 1 - state.side
								local closeness = math.clamp(
									1 - dist / 95, 0, 1)
								-- 近いほど急に大きくなる（焦る感じ）
								local volume = math.min(0.5,
									0.03 + closeness * closeness * 0.55)
								local size = body.Size.X
								playTone("land",
									(state.side == 0 and 0.62 or 0.55)
										* math.clamp(7 / size, 0.7, 1.25),
									volume)
							end
						end
					end
				end
				for model in pairs(guardState) do
					if not seen[model] then
						guardState[model] = nil
					end
				end
			end
		end
	end
end)

-- ===== 幸運アップ中・走ると星が出るエフェクト（全プレイヤー同期） =====
task.spawn(function()
	local PlayersService = game:GetService("Players")
	local function ensureLuckStars(root)
		local emitter = root:FindFirstChild("LuckRunStars")
		if emitter and emitter:IsA("ParticleEmitter") then
			return emitter
		end
		emitter = Instance.new("ParticleEmitter")
		emitter.Name = "LuckRunStars"
		emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		emitter.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 245, 160)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 212, 70)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 168, 45)),
		})
		emitter.LightEmission = 0.9
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.75),
			NumberSequenceKeypoint.new(0.6, 0.5),
			NumberSequenceKeypoint.new(1, 0),
		})
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.05),
			NumberSequenceKeypoint.new(0.7, 0.25),
			NumberSequenceKeypoint.new(1, 1),
		})
		emitter.Lifetime = NumberRange.new(0.45, 0.8)
		emitter.Rate = 22
		emitter.Speed = NumberRange.new(2, 5)
		emitter.SpreadAngle = Vector2.new(38, 38)
		emitter.Rotation = NumberRange.new(0, 360)
		emitter.RotSpeed = NumberRange.new(-120, 120)
		emitter.Acceleration = Vector3.new(0, 3, 0)
		emitter.Enabled = false
		emitter.Parent = root
		return emitter
	end
	while true do
		task.wait(0.08)
		for _, p in ipairs(PlayersService:GetPlayers()) do
			local char = p.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local isLucky = p:GetAttribute("IsLucky") == true
			if root and hum then
				if isLucky then
					local emitter = ensureLuckStars(root)
					local vel = root.AssemblyLinearVelocity
					local horizSpeed = math.sqrt(vel.X * vel.X + vel.Z * vel.Z)
					local moving = hum.MoveDirection.Magnitude > 0.1 or horizSpeed > 1.8
					emitter.Enabled = moving
				else
					local existing = root:FindFirstChild("LuckRunStars")
					if existing then
						existing:Destroy()
					end
				end
			end
		end
	end
end)

-- ===== v14_asset: ポケット（常時表示クイックスロット5枠） =====
local function setupPocket() -- local上限200対策: doブロックを関数化
	local UserInputService = game:GetService("UserInputService")
	local pocketActionRemote = remotes:WaitForChild("PocketAction")
	local POCKET_USABLE = {
		"flute", "wing", "firework", "speed", "jump",
		"radar", "shield", "glowup", "bell", "income", "call",
	}
	local iconByKind = {}
	local colorByKind = {}
	for _, def in ipairs(ITEM_BUTTONS) do
		iconByKind[def.kind] = def.icon
		colorByKind[def.kind] = def.color
	end

	local pocketBar = Instance.new("Frame")
	pocketBar.Name = "PocketBar"
	pocketBar.AnchorPoint = Vector2.new(0.5, 1)
	pocketBar.Position = UDim2.new(0.5, 0, 1, -12)
	pocketBar.Size = UDim2.new(0, 326, 0, 62)
	pocketBar.BackgroundColor3 = Color3.fromRGB(28, 28, 44)
	pocketBar.BackgroundTransparency = 0.16
	pocketBar.BorderSizePixel = 0
	pocketBar.ZIndex = 20
	pocketBar.Parent = gui
	addCorner(pocketBar, 14)
	local pocketBarStroke = Instance.new("UIStroke")
	pocketBarStroke.Color = Color3.fromRGB(230, 225, 255)
	pocketBarStroke.Thickness = 1.5
	pocketBarStroke.Transparency = 0.55
	pocketBarStroke.Parent = pocketBar
	pocketBarRef = pocketBar

	local pickerFrame = Instance.new("Frame")
	pickerFrame.Name = "PocketPicker"
	pickerFrame.AnchorPoint = Vector2.new(0.5, 1)
	pickerFrame.Position = UDim2.new(0.5, 0, 1, -80)
	pickerFrame.Size = UDim2.new(0, 356, 0, 108)
	pickerFrame.BackgroundColor3 = Color3.fromRGB(40, 36, 58)
	pickerFrame.BackgroundTransparency = 0.08
	pickerFrame.BorderSizePixel = 0
	pickerFrame.Visible = false
	pickerFrame.ZIndex = 26
	pickerFrame.Parent = gui
	addCorner(pickerFrame, 12)
	local pickerTitle = Instance.new("TextLabel")
	pickerTitle.Size = UDim2.new(1, -20, 0, 22)
	pickerTitle.Position = UDim2.new(0, 10, 0, 4)
	pickerTitle.BackgroundTransparency = 1
	pickerTitle.Font = Enum.Font.SourceSansBold
	pickerTitle.TextSize = 15
	pickerTitle.TextColor3 = Color3.fromRGB(255, 240, 180)
	pickerTitle.Text = "ポケットにセットするアイテム"
	pickerTitle.ZIndex = 27
	pickerTitle.Parent = pickerFrame
	local pickerGrid = Instance.new("Frame")
	pickerGrid.Size = UDim2.new(1, -16, 0, 74)
	pickerGrid.Position = UDim2.new(0, 8, 0, 28)
	pickerGrid.BackgroundTransparency = 1
	pickerGrid.ZIndex = 27
	pickerGrid.Parent = pickerFrame
	local pLayout = Instance.new("UIGridLayout")
	pLayout.CellSize = UDim2.new(0, 52, 0, 34)
	pLayout.CellPadding = UDim2.new(0, 5, 0, 5)
	pLayout.Parent = pickerGrid

	local pocketSlots = { "flute", "wing", "firework", "speed", "jump" }
	local latestPocketCounts = {}
	local slotButtons = {}
	local slotCountLabels = {}
	local editingSlot = nil

	local function usePocketSlot(idx)
		local kind = pocketSlots[idx]
		if not kind or kind == "" then
			editingSlot = idx
			pickerTitle.Text = "枠" .. idx .. " にセット（タップで選択）"
			pickerFrame.Visible = true
			return
		end
		if kind == "call" then
			openCallPicker()
			return
		end
		local ok, result = pcall(function()
			return useItemRemote:InvokeServer(kind)
		end)
		if not ok or not result then
			return
		end
		if result.itemCounts then
			refreshItemBar(result.itemCounts)
		end
		if result.message and result.message ~= "" then
			showAnnounce(result.message)
		end
		if kind == "radar" and result.success then
			startRadar(result.markers, result.radarLength)
		end
	end

	local function assignPocketSlot(idx, kind)
		pickerFrame.Visible = false
		editingSlot = nil
		local ok, result = pcall(function()
			return pocketActionRemote:InvokeServer("set", idx, kind)
		end)
		if ok and result and result.itemCounts then
			refreshItemBar(result.itemCounts)
		end
	end

	for _, kind in ipairs(POCKET_USABLE) do
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(0, 52, 0, 34)
		b.BackgroundColor3 = colorByKind[kind] or Color3.fromRGB(140, 140, 160)
		b.Font = Enum.Font.SourceSansBold
		b.TextSize = 18
		b.Text = iconByKind[kind] or "?"
		b.ZIndex = 28
		b.Parent = pickerGrid
		addCorner(b, 8)
		b.Activated:Connect(function()
			if editingSlot then
				assignPocketSlot(editingSlot, kind)
			end
		end)
	end
	local clearBtn = Instance.new("TextButton")
	clearBtn.Size = UDim2.new(0, 52, 0, 34)
	clearBtn.BackgroundColor3 = Color3.fromRGB(110, 95, 110)
	clearBtn.Font = Enum.Font.SourceSansBold
	clearBtn.TextSize = 14
	clearBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	clearBtn.Text = "空"
	clearBtn.ZIndex = 28
	clearBtn.Parent = pickerGrid
	addCorner(clearBtn, 8)
	clearBtn.Activated:Connect(function()
		if editingSlot then
			assignPocketSlot(editingSlot, "")
		end
	end)

	for i = 1, 5 do
		local btn = Instance.new("TextButton")
		btn.Name = "PocketSlot" .. i
		btn.Size = UDim2.new(0, 56, 0, 52)
		btn.Position = UDim2.new(0, 8 + (i - 1) * 63, 0, 5)
		btn.BackgroundColor3 = Color3.fromRGB(58, 56, 82)
		btn.BorderSizePixel = 0
		btn.Font = Enum.Font.SourceSansBold
		btn.TextSize = 26
		btn.TextColor3 = Color3.fromRGB(255, 255, 255)
		btn.Text = ""
		btn.ZIndex = 21
		btn.Parent = pocketBar
		addCorner(btn, 10)
		local slotStroke = Instance.new("UIStroke")
		slotStroke.Color = Color3.fromRGB(240, 235, 255)
		slotStroke.Thickness = 1
		slotStroke.Transparency = 0.7
		slotStroke.Parent = btn

		local keyLbl = Instance.new("TextLabel")
		keyLbl.Size = UDim2.new(0, 14, 0, 14)
		keyLbl.Position = UDim2.new(0, 3, 0, 2)
		keyLbl.BackgroundTransparency = 1
		keyLbl.Font = Enum.Font.SourceSansBold
		keyLbl.TextSize = 12
		keyLbl.TextColor3 = Color3.fromRGB(215, 210, 235)
		keyLbl.Text = tostring(i)
		keyLbl.ZIndex = 22
		keyLbl.Parent = btn

		local cntLbl = Instance.new("TextLabel")
		cntLbl.Size = UDim2.new(0, 22, 0, 16)
		cntLbl.Position = UDim2.new(1, -24, 1, -18)
		cntLbl.BackgroundColor3 = Color3.fromRGB(22, 22, 34)
		cntLbl.BackgroundTransparency = 0.25
		cntLbl.Font = Enum.Font.SourceSansBold
		cntLbl.TextSize = 12
		cntLbl.TextColor3 = Color3.fromRGB(255, 240, 150)
		cntLbl.Text = "0"
		cntLbl.ZIndex = 22
		cntLbl.Parent = btn
		addCorner(cntLbl, 6)

		btn.Activated:Connect(function()
			usePocketSlot(i)
		end)
		btn.MouseButton2Click:Connect(function()
			editingSlot = i
			pickerTitle.Text = "枠" .. i .. " にセット（タップで選択）"
			pickerFrame.Visible = true
		end)
		slotButtons[i] = btn
		slotCountLabels[i] = cntLbl
	end

	refreshPocketBar = function(counts)
		if counts then
			latestPocketCounts = counts
			if type(counts.pocket) == "table" then
				for i = 1, 5 do
					pocketSlots[i] = counts.pocket[i] or ""
				end
			end
		end
		local bag = latestPocketCounts.bag or {}
		for i = 1, 5 do
			local kind = pocketSlots[i]
			local btn = slotButtons[i]
			local cnt = slotCountLabels[i]
			if kind and kind ~= "" then
				local n = bag[kind] or 0
				btn.Text = iconByKind[kind] or "?"
				btn.BackgroundColor3 = (n > 0 and colorByKind[kind]) or Color3.fromRGB(58, 56, 82)
				btn.BackgroundTransparency = (n > 0) and 0.1 or 0.45
				cnt.Text = tostring(n)
				cnt.Visible = true
			else
				btn.Text = "+"
				btn.BackgroundColor3 = Color3.fromRGB(50, 48, 70)
				btn.BackgroundTransparency = 0.45
				cnt.Visible = false
			end
		end
	end
	refreshPocketBar(nil)

	local keyMap = {
		[Enum.KeyCode.One] = 1,
		[Enum.KeyCode.Two] = 2,
		[Enum.KeyCode.Three] = 3,
		[Enum.KeyCode.Four] = 4,
		[Enum.KeyCode.Five] = 5,
	}
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then return end
		local idx = keyMap[input.KeyCode]
		if idx and pocketBar.Visible then
			usePocketSlot(idx)
		end
	end)
end
setupPocket()

-- ===== v14_asset: 闘技場 HUD（合言葉案内＋初回2段階確認＋上端HPゲージ＋タップ攻撃＋演出） =====
local function setupArenaHud() -- local上限200対策: doブロックを関数化
	local TweenService = game:GetService("TweenService")
	local UserInputService = game:GetService("UserInputService")
	local arenaEventRemote = remotes:WaitForChild("ArenaEvent")
	local arenaActionRemote = remotes:WaitForChild("ArenaAction")

	-- 画面上端の体力ゲージ（左：自分 / 右：敵）
	local arenaHud = Instance.new("Frame")
	arenaHud.Name = "ArenaBattleHud"
	arenaHud.AnchorPoint = Vector2.new(0.5, 0)
	arenaHud.Position = UDim2.new(0.5, 0, 0, 12)
	arenaHud.Size = UDim2.new(0.86, 0, 0, 44)
	arenaHud.BackgroundTransparency = 1
	arenaHud.Visible = false
	arenaHud.ZIndex = 26
	arenaHud.Parent = gui

	local arenaHudConstraint = Instance.new("UISizeConstraint")
	arenaHudConstraint.MaxSize = Vector2.new(760, 48)
	arenaHudConstraint.MinSize = Vector2.new(300, 38)
	arenaHudConstraint.Parent = arenaHud

	local function makeHpBar(name, pos, size, fillColor, alignRight)
		local bg = Instance.new("Frame")
		bg.Name = name
		bg.Position = pos
		bg.Size = size
		bg.BackgroundColor3 = Color3.fromRGB(28, 22, 38)
		bg.BackgroundTransparency = 0.2
		bg.BorderSizePixel = 0
		bg.ZIndex = 26
		bg.Parent = arenaHud
		addCorner(bg, 10)
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(235, 220, 195)
		stroke.Thickness = 1.5
		stroke.Transparency = 0.35
		stroke.Parent = bg

		local fill = Instance.new("Frame")
		fill.Name = "Fill"
		fill.Size = UDim2.new(1, -6, 1, -6)
		fill.Position = UDim2.new(0, 3, 0, 3)
		fill.BackgroundColor3 = fillColor
		fill.BorderSizePixel = 0
		fill.ZIndex = 27
		fill.Parent = bg
		addCorner(fill, 7)

		local label = Instance.new("TextLabel")
		label.Name = "Label"
		label.Size = UDim2.new(1, -16, 1, 0)
		label.Position = UDim2.new(0, 8, 0, 0)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.SourceSansBold
		label.TextSize = 15
		label.TextColor3 = Color3.fromRGB(255, 250, 240)
		label.TextStrokeTransparency = 0.55
		label.TextXAlignment = alignRight and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left
		label.Text = ""
		label.ZIndex = 28
		label.Parent = bg

		return bg, fill, label
	end

	local _, playerHpFill, playerHpLabel = makeHpBar(
		"PlayerHpBar",
		UDim2.new(0, 0, 0, 0),
		UDim2.new(0.46, 0, 1, 0),
		Color3.fromRGB(72, 200, 120),
		false
	)
	local _, monsterHpFill, monsterHpLabel = makeHpBar(
		"MonsterHpBar",
		UDim2.new(0.54, 0, 0, 0),
		UDim2.new(0.46, 0, 1, 0),
		Color3.fromRGB(225, 78, 72),
		true
	)

	-- 被弾時の赤いフラッシュ
	local hurtFlash = Instance.new("Frame")
	hurtFlash.Name = "ArenaHurtFlash"
	hurtFlash.Size = UDim2.new(1, 0, 1, 0)
	hurtFlash.BackgroundColor3 = Color3.fromRGB(220, 40, 40)
	hurtFlash.BackgroundTransparency = 1
	hurtFlash.BorderSizePixel = 0
	hurtFlash.ZIndex = 36
	hurtFlash.Active = false
	hurtFlash.Parent = gui

	-- カメラ揺れ演出
	local shakeToken = 0
	local function triggerCameraShake(intensity, duration)
		shakeToken = shakeToken + 1
		local myToken = shakeToken
		local cam = workspace.CurrentCamera
		if not cam then return end
		local startAt = os.clock()
		local dur = duration or 0.28
		task.spawn(function()
			while shakeToken == myToken do
				local elapsed = os.clock() - startAt
				if elapsed >= dur then break end
				local decay = 1 - (elapsed / dur)
				local mag = (intensity or 1.0) * decay
				local ox = (math.random() * 2 - 1) * mag * 0.9
				local oy = (math.random() * 2 - 1) * mag * 0.9
				local rot = (math.random() * 2 - 1) * mag * 0.035
				cam.CFrame = cam.CFrame * CFrame.new(ox, oy, 0) * CFrame.Angles(0, 0, rot)
				task.wait(0.025)
			end
		end)
	end

	local function flashMonsterHit(partKind)
		task.spawn(function()
			local world = workspace:FindFirstChild("MojiGame")
			local arenaFolder = world and world:FindFirstChild("MojiArena")
			if not arenaFolder then return end
			local targetModel = nil
			for _, ch in ipairs(arenaFolder:GetChildren()) do
				if ch:IsA("Model") and string.sub(ch.Name, 1, 11) == "ArenaGuard_" then
					targetModel = ch
					break
				end
			end
			if not targetModel then return end
			local hl = targetModel:FindFirstChild("HitFlashHighlight")
			if not hl then
				hl = Instance.new("Highlight")
				hl.Name = "HitFlashHighlight"
				hl.Parent = targetModel
			end
			hl.FillColor = (partKind == "weak")
				and Color3.fromRGB(255, 238, 88)
				or (partKind == "armor" and Color3.fromRGB(165, 195, 230) or Color3.fromRGB(255, 115, 92))
			hl.OutlineColor = Color3.fromRGB(255, 255, 255)
			hl.FillTransparency = (partKind == "weak") and 0.12 or 0.22
			hl.OutlineTransparency = 0.0
			TweenService:Create(hl, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				FillTransparency = 1,
				OutlineTransparency = 1,
			}):Play()
		end)
	end

	local function playUiConfetti()
		local colors = {
			Color3.fromRGB(255, 95, 110),
			Color3.fromRGB(255, 215, 75),
			Color3.fromRGB(90, 220, 150),
			Color3.fromRGB(95, 185, 255),
			Color3.fromRGB(215, 125, 255),
		}
		for i = 1, 48 do
			task.spawn(function()
				task.wait(math.random() * 1.4)
				local p = Instance.new("Frame")
				p.Name = "VictoryConfetti"
				p.Size = UDim2.new(0, math.random(7, 13), 0, math.random(10, 18))
				local sx = math.random()
				p.Position = UDim2.new(sx, 0, -0.05, 0)
				p.Rotation = math.random(0, 360)
				p.BackgroundColor3 = colors[math.random(1, #colors)]
				p.BorderSizePixel = 0
				p.ZIndex = 45
				p.Parent = gui
				local dur = 2.4 + math.random() * 1.6
				local drift = (math.random() * 2 - 1) * 0.14
				local tw = TweenService:Create(p, TweenInfo.new(dur, Enum.EasingStyle.Sine, Enum.EasingDirection.In), {
					Position = UDim2.new(math.clamp(sx + drift, 0, 1), 0, 1.08, 0),
					Rotation = p.Rotation + math.random(180, 540),
					BackgroundTransparency = 0.25,
				})
				tw:Play()
				tw.Completed:Wait()
				p:Destroy()
			end)
		end
	end

	-- タップ・クリックだけで攻撃（攻撃ボタンは廃止）
	local lastClientAtk = 0
	local function performTapAttack(screenPos)
		if player:GetAttribute("InArena") ~= true then return end
		local now = os.clock()
		if now - lastClientAtk < 0.18 then return end
		lastClientAtk = now

		local partKind = "body"
		local cam = workspace.CurrentCamera
		if cam and screenPos then
			local world = workspace:FindFirstChild("MojiGame")
			local arenaFolder = world and world:FindFirstChild("MojiArena")
			local guardModel = nil
			if arenaFolder then
				for _, ch in ipairs(arenaFolder:GetChildren()) do
					if ch:IsA("Model") and string.sub(ch.Name, 1, 11) == "ArenaGuard_" then
						guardModel = ch
						break
					end
				end
			end
			if guardModel then
				local ray = cam:ScreenPointToRay(screenPos.X, screenPos.Y)
				local params = RaycastParams.new()
				params.FilterType = Enum.RaycastFilterType.Include
				params.FilterDescendantsInstances = { guardModel }
				local hit = workspace:Raycast(ray.Origin, ray.Direction * 120, params)
				if hit and hit.Instance then
					local n = hit.Instance.Name
					if n == "Body" then
						partKind = "body"
					elseif n == "ReachArmL" or n == "ReachArmR" or n == "ReachPawL" or n == "ReachPawR" then
						partKind = "armor"
					else
						partKind = "weak"
					end
				end
			end
		end

		task.spawn(function()
			local ok, res = pcall(function()
				return arenaActionRemote:InvokeServer("attack", partKind)
			end)
			if ok and res and res.message and res.success == false then
				showAnnounce(res.message)
			end
		end)
	end

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then return end
		if player:GetAttribute("InArena") ~= true then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			performTapAttack(Vector2.new(input.Position.X, input.Position.Y))
		end
	end)

	-- ジャンプ＆挑発エモート検知（守り手の目の前でジャンプ3回 or エモートで挑発）
	local function bindCharacterArenaHooks(char)
		local hum = char:WaitForChild("Humanoid", 5)
		if not hum then return end
		hum.StateChanged:Connect(function(_, newState)
			if newState == Enum.HumanoidStateType.Jumping and player:GetAttribute("InArena") == true then
				task.spawn(function()
					pcall(function()
						arenaActionRemote:InvokeServer("jump")
					end)
				end)
			end
		end)
		local animator = hum:FindFirstChildOfClass("Animator") or hum:WaitForChild("Animator", 5)
		if animator then
			animator.AnimationPlayed:Connect(function(track)
				if player:GetAttribute("InArena") ~= true then return end
				local name = string.lower(track and track.Name or "")
				if string.find(name, "emote") or string.find(name, "wave") or string.find(name, "dance")
					or string.find(name, "cheer") or string.find(name, "laugh") or string.find(name, "point")
					or string.find(name, "taunt") then
					task.spawn(function()
						pcall(function()
							arenaActionRemote:InvokeServer("taunt")
						end)
					end)
				end
			end)
		end
	end
	if player.Character then
		task.spawn(bindCharacterArenaHooks, player.Character)
	end
	player.CharacterAdded:Connect(function(char)
		arenaHud.Visible = false
		task.spawn(bindCharacterArenaHooks, char)
	end)
	player.Chatted:Connect(function(msg)
		if player:GetAttribute("InArena") ~= true then return end
		if type(msg) == "string" and string.sub(msg, 1, 3) == "/e " then
			task.spawn(function()
				pcall(function()
					arenaActionRemote:InvokeServer("taunt")
				end)
			end)
		end
	end)

	local function resetArenaClientHud()
		arenaHud.Visible = false
		hurtFlash.BackgroundTransparency = 1
		shakeToken = shakeToken + 1
		local pg = player:FindFirstChild("PlayerGui")
		if pg then
			local cdGui = pg:FindFirstChild("ArenaCountdownGui")
			if cdGui then cdGui:Destroy() end
		end
		if updatePanelHudVisibility then
			updatePanelHudVisibility()
		end
	end
	player:GetAttributeChangedSignal("InArena"):Connect(function()
		if updatePanelHudVisibility then
			updatePanelHudVisibility()
		end
		if player:GetAttribute("InArena") ~= true then
			resetArenaClientHud()
		end
	end)

	-- 闘技場ゲート前の石碑UI（テキスト直接入力なし：文字を集めて言葉を作る方式）
	local riddleFrame = Instance.new("Frame")
	riddleFrame.Name = "ArenaRiddleFrame"
	riddleFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	riddleFrame.Position = UDim2.new(0.5, 0, 0.5, 0)
	riddleFrame.Size = UDim2.new(0, 360, 0, 232)
	riddleFrame.BackgroundColor3 = Color3.fromRGB(36, 30, 54)
	riddleFrame.Visible = false
	riddleFrame.ZIndex = 32
	riddleFrame.Parent = gui
	addCorner(riddleFrame, 14)

	local riddleText = Instance.new("TextLabel")
	riddleText.Size = UDim2.new(1, -24, 0, 88)
	riddleText.Position = UDim2.new(0, 12, 0, 10)
	riddleText.BackgroundTransparency = 1
	riddleText.Font = Enum.Font.SourceSansBold
	riddleText.TextSize = 17
	riddleText.TextWrapped = true
	riddleText.TextColor3 = Color3.fromRGB(255, 240, 180)
	riddleText.Text = "『闘技場の石碑に刻まれた謎』"
	riddleText.ZIndex = 33
	riddleText.Parent = riddleFrame

	local riddleGuide = Instance.new("TextLabel")
	riddleGuide.Size = UDim2.new(1, -24, 0, 34)
	riddleGuide.Position = UDim2.new(0, 12, 0, 98)
	riddleGuide.BackgroundColor3 = Color3.fromRGB(52, 44, 78)
	riddleGuide.BackgroundTransparency = 0.25
	riddleGuide.Font = Enum.Font.SourceSansBold
	riddleGuide.TextSize = 14
	riddleGuide.TextWrapped = true
	riddleGuide.TextColor3 = Color3.fromRGB(220, 210, 255)
	riddleGuide.Text = "文字を集めて言葉を作ると、ゲートが開くよ"
	riddleGuide.ZIndex = 33
	riddleGuide.Parent = riddleFrame
	addCorner(riddleGuide, 8)

	local buyHintBtn = makeButton(riddleFrame, UDim2.new(1, -24, 0, 36),
		UDim2.new(0, 12, 0, 140), "💡 追加ヒントを買う", Color3.fromRGB(215, 165, 55))
	buyHintBtn.ZIndex = 33
	local checkWordBtn = makeButton(riddleFrame, UDim2.new(0, 156, 0, 38),
		UDim2.new(0, 16, 1, -46), "✨ 言葉をたしかめる", Color3.fromRGB(150, 100, 220))
	checkWordBtn.ZIndex = 33
	local closeRiddleBtn = makeButton(riddleFrame, UDim2.new(0, 120, 0, 38),
		UDim2.new(1, -136, 1, -46), "閉じる", Color3.fromRGB(110, 105, 130))
	closeRiddleBtn.ZIndex = 33

	local function refreshRiddleUi(data)
		if not data then return end
		local hint = data.hint or "…"
		local lv = data.hintLevel or 0
		local maxLv = data.maxHintLevel or 3
		riddleText.Text = "『闘技場の合言葉』（ヒントLv" .. lv .. "/" .. maxLv .. "）\n" .. hint
		if data.nextPrice then
			buyHintBtn.Visible = true
			buyHintBtn.Text = "💡 追加ヒントを買う（" .. tostring(data.nextPrice) .. "円）"
		else
			buyHintBtn.Visible = false
		end
	end

	buyHintBtn.Activated:Connect(function()
		local ok, res = pcall(function()
			return arenaActionRemote:InvokeServer("buy_hint")
		end)
		if ok and res then
			refreshRiddleUi(res)
			if res.message then
				showAnnounce(res.message)
			end
		end
	end)
	checkWordBtn.Activated:Connect(function()
		local ok, res = pcall(function()
			return arenaActionRemote:InvokeServer("check_unlock")
		end)
		if ok and res and res.success then
			riddleFrame.Visible = false
		else
			showAnnounce("まだ合言葉の言葉ができていないみたい……文字を集めて作ろう！")
		end
	end)
	closeRiddleBtn.Activated:Connect(function()
		riddleFrame.Visible = false
	end)

	-- 初回入場時の2段階確認演出（はい / いいえ を選ぶまで操作ロック）
	local controlsModule = nil
	local function setClientControlsEnabled(enabled)
		pcall(function()
			if not controlsModule then
				local ps = player:WaitForChild("PlayerScripts", 3)
				local pm = ps and ps:FindFirstChild("PlayerModule")
				if pm then
					controlsModule = require(pm):GetControls()
				end
			end
			if controlsModule then
				if enabled then
					controlsModule:Enable()
				else
					controlsModule:Disable()
				end
			end
		end)
	end

	local confirmOverlay = Instance.new("Frame")
	confirmOverlay.Name = "ArenaFirstConfirm"
	confirmOverlay.AnchorPoint = Vector2.new(0.5, 0.5)
	confirmOverlay.Position = UDim2.new(0.5, 0, 0.48, 0)
	confirmOverlay.Size = UDim2.new(0, 400, 0, 168)
	confirmOverlay.BackgroundColor3 = Color3.fromRGB(24, 14, 38)
	confirmOverlay.BackgroundTransparency = 1
	confirmOverlay.Visible = false
	confirmOverlay.ZIndex = 40
	confirmOverlay.Parent = gui
	addCorner(confirmOverlay, 16)
	local confirmStroke = Instance.new("UIStroke")
	confirmStroke.Color = Color3.fromRGB(255, 195, 110)
	confirmStroke.Thickness = 2
	confirmStroke.Transparency = 1
	confirmStroke.Parent = confirmOverlay
	local confirmLabel = Instance.new("TextLabel")
	confirmLabel.Size = UDim2.new(1, -32, 0, 78)
	confirmLabel.Position = UDim2.new(0, 16, 0, 18)
	confirmLabel.BackgroundTransparency = 1
	confirmLabel.Font = Enum.Font.SourceSansBold
	confirmLabel.TextSize = 21
	confirmLabel.TextWrapped = true
	confirmLabel.TextColor3 = Color3.fromRGB(255, 240, 195)
	confirmLabel.TextTransparency = 1
	confirmLabel.Text = ""
	confirmLabel.ZIndex = 41
	confirmLabel.Parent = confirmOverlay
	local yesBtn = makeButton(confirmOverlay, UDim2.new(0, 130, 0, 44),
		UDim2.new(0, 52, 1, -58), "はい", Color3.fromRGB(205, 75, 75))
	yesBtn.Visible = false
	yesBtn.ZIndex = 41
	local noBtn = makeButton(confirmOverlay, UDim2.new(0, 130, 0, 44),
		UDim2.new(1, -182, 1, -58), "いいえ", Color3.fromRGB(95, 92, 120))
	noBtn.Visible = false
	noBtn.ZIndex = 41

	local confirmToken = 0
	local function runFirstConfirmSequence()
		confirmToken = confirmToken + 1
		local myToken = confirmToken
		setClientControlsEnabled(false)
		yesBtn.Visible = false
		noBtn.Visible = false
		confirmLabel.Text = "この門は、勝者か敗者を生むまで閉ざされる"
		confirmOverlay.Visible = true
		confirmOverlay.BackgroundTransparency = 1
		confirmStroke.Transparency = 1
		confirmLabel.TextTransparency = 1
		TweenService:Create(confirmOverlay, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = 0.1,
		}):Play()
		TweenService:Create(confirmStroke, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Transparency = 0.15,
		}):Play()
		TweenService:Create(confirmLabel, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			TextTransparency = 0,
		}):Play()

		task.delay(2.0, function()
			if confirmToken ~= myToken then return end
			local fadeOut = TweenService:Create(confirmLabel, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				TextTransparency = 1,
			})
			fadeOut:Play()
			fadeOut.Completed:Connect(function()
				if confirmToken ~= myToken then return end
				task.wait(0.5)
				if confirmToken ~= myToken then return end
				confirmLabel.Text = "それでも、この先へ進むか？"
				TweenService:Create(confirmLabel, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					TextTransparency = 0,
				}):Play()
				yesBtn.Visible = true
				noBtn.Visible = true
			end)
		end)
	end

	local function closeConfirmAndRespond(accepted)
		confirmToken = confirmToken + 1
		confirmOverlay.Visible = false
		yesBtn.Visible = false
		noBtn.Visible = false
		setClientControlsEnabled(true)
		pcall(function()
			arenaActionRemote:InvokeServer("confirm_enter", accepted)
		end)
	end
	yesBtn.Activated:Connect(function()
		closeConfirmAndRespond(true)
	end)
	noBtn.Activated:Connect(function()
		closeConfirmAndRespond(false)
	end)

	arenaEventRemote.OnClientEvent:Connect(function(kind, data)
		if kind == "riddle" then
			refreshRiddleUi(data)
			riddleFrame.Visible = true
		elseif kind == "confirm_first" then
			runFirstConfirmSequence()
		elseif kind == "hit_monster" and data then
			flashMonsterHit(data.partKind)
			local pk = data.partKind
			triggerCameraShake(pk == "weak" and 0.55 or (pk == "armor" and 0.14 or 0.28), pk == "weak" and 0.15 or 0.11)
			if data.dmg then
				local pop = Instance.new("TextLabel")
				pop.Name = "ArenaHitPopup"
				pop.AnchorPoint = Vector2.new(0.5, 0.5)
				local rx = 0.5 + (math.random() * 2 - 1) * 0.08
				pop.Position = UDim2.new(rx, 0, 0.34, 0)
				pop.Size = UDim2.new(0, 120, 0, 44)
				pop.BackgroundTransparency = 1
				pop.Font = Enum.Font.GothamBlack
				pop.TextSize = (pk == "weak") and 34 or ((pk == "armor") and 20 or 26)
				pop.TextColor3 = (pk == "weak") and Color3.fromRGB(255, 238, 95)
					or ((pk == "armor") and Color3.fromRGB(185, 205, 230) or Color3.fromRGB(255, 255, 255))
				pop.TextStrokeColor3 = Color3.fromRGB(30, 20, 40)
				pop.TextStrokeTransparency = 0.2
				pop.Text = (pk == "weak") and ("-" .. tostring(data.dmg) .. "!") or ("-" .. tostring(data.dmg))
				pop.ZIndex = 38
				pop.Parent = gui
				local tw = TweenService:Create(pop, TweenInfo.new(0.52, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Position = UDim2.new(rx, 0, 0.25, 0),
					TextTransparency = 1,
					TextStrokeTransparency = 1,
				})
				tw:Play()
				tw.Completed:Connect(function()
					if pop.Parent then pop:Destroy() end
				end)
			end
		elseif kind == "player_hurt" and data then
			triggerCameraShake(data.intensity or 1.15, data.wallCrash and 0.42 or 0.28)
			hurtFlash.BackgroundTransparency = data.wallCrash and 0.55 or 0.72
			TweenService:Create(hurtFlash, TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				BackgroundTransparency = 1,
			}):Play()
		elseif kind == "countdown" and data then
			-- カメラを敵と真っ直ぐ向かい合う後ろ視点に合わせる
			if data.fromPos and data.lookAt then
				local cam = workspace.CurrentCamera
				if cam then
					local fp = Vector3.new(data.fromPos[1], data.fromPos[2], data.fromPos[3])
					local lp = Vector3.new(data.lookAt[1], data.fromPos[2], data.lookAt[3])
					local dir = (lp - fp)
					if dir.Magnitude > 0.1 then
						local back = dir.Unit * -13 + Vector3.new(0, 6.2, 0)
						cam.CFrame = CFrame.lookAt(fp + back, lp + Vector3.new(0, 1.5, 0))
					end
				end
			end
			-- 画面中央に 3 → 2 → 1 → Fight！
			task.spawn(function()
				local pg = player:FindFirstChild("PlayerGui")
				if not pg then return end
				local old = pg:FindFirstChild("ArenaCountdownGui")
				if old then old:Destroy() end
				local cdGui = Instance.new("ScreenGui")
				cdGui.Name = "ArenaCountdownGui"
				cdGui.IgnoreGuiInset = true
				cdGui.ResetOnSpawn = false
				cdGui.DisplayOrder = 95
				cdGui.Parent = pg
				local lbl = Instance.new("TextLabel")
				lbl.Size = UDim2.new(0.6, 0, 0, 140)
				lbl.AnchorPoint = Vector2.new(0.5, 0.5)
				lbl.Position = UDim2.new(0.5, 0, 0.44, 0)
				lbl.BackgroundTransparency = 1
				lbl.Font = Enum.Font.GothamBlack
				lbl.TextScaled = true
				lbl.TextStrokeColor3 = Color3.fromRGB(25, 18, 42)
				lbl.TextStrokeTransparency = 0.15
				lbl.Parent = cdGui
				local steps = {
					{ text = "3", color = Color3.fromRGB(255, 240, 140), sfx = "ping", waitTime = 0.92 },
					{ text = "2", color = Color3.fromRGB(255, 200, 95), sfx = "ping", waitTime = 0.92 },
					{ text = "1", color = Color3.fromRGB(255, 130, 80), sfx = "ping", waitTime = 0.92 },
					{ text = "Fight！", color = Color3.fromRGB(255, 255, 255), sfx = "swoosh", waitTime = 0.72 },
				}
				for _, st in ipairs(steps) do
					lbl.Text = st.text
					lbl.TextColor3 = st.color
					lbl.TextTransparency = 0
					lbl.Size = UDim2.new(0.28, 0, 0, 85)
					if playSfx then
						pcall(playSfx, st.sfx)
					end
					TweenService:Create(lbl, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
						Size = UDim2.new(0.56, 0, 0, 145),
					}):Play()
					task.wait(st.waitTime)
				end
				TweenService:Create(lbl, TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					TextTransparency = 1,
					TextStrokeTransparency = 1,
				}):Play()
				task.delay(0.36, function()
					if cdGui.Parent then cdGui:Destroy() end
				end)
			end)
		elseif kind == "dragon_victory" then
			playUiConfetti()
			if playSfx then
				playSfx("fanfare")
				playSfx("applause")
			end
		elseif kind == "state" and data then
			local active = data.active == true
			arenaHud.Visible = active
			if active then
				local php = math.max(0, data.playerHp or 100)
				local pmax = math.max(1, data.playerMaxHp or 100)
				local mhp = math.max(0, data.monsterHp or 0)
				local mmax = math.max(1, data.monsterMaxHp or 100)
				local mname = data.monsterName or "守り手"
				local stage = data.stage or 1
				local maxStage = data.maxStage or 8
				local pRatio = math.clamp(php / pmax, 0, 1)
				local mRatio = math.clamp(mhp / mmax, 0, 1)
				TweenService:Create(playerHpFill, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Size = UDim2.new(pRatio, -6 * (pRatio > 0 and 1 or 0), 1, -6),
				}):Play()
				TweenService:Create(monsterHpFill, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Size = UDim2.new(mRatio, -6 * (mRatio > 0 and 1 or 0), 1, -6),
				}):Play()
				playerHpLabel.Text = "❤️ " .. php .. "/" .. pmax
				monsterHpLabel.Text = "[" .. stage .. "/" .. maxStage .. "] " .. mname .. " " .. mhp .. "/" .. mmax
			end
		end
	end)

	-- v14_asset: 石碑にピッタリくっついて約3秒止まると「しらべる」が出る（ゲート出現後は出さない）
	task.spawn(function()
		local world = workspace:WaitForChild("MojiGame")
		local arenaFolder = world:WaitForChild("MojiArena")
		local stone = arenaFolder:WaitForChild("ArenaRiddleStone")
		local prompt = stone:WaitForChild("ProximityPrompt")
		prompt.Enabled = false
		local dwell = 0
		local lastTick = os.clock()
		while true do
			task.wait(0.15)
			local now = os.clock()
			local dt = math.clamp(now - lastTick, 0, 0.5)
			lastTick = now
			if stone:GetAttribute("GateRevealed") == true then
				dwell = 0
				prompt.Enabled = false
			else
				local char = player.Character
				local root = char and char:FindFirstChild("HumanoidRootPart")
				if root and stone and stone.Parent then
					local dx = root.Position.X - stone.Position.X
					local dz = root.Position.Z - stone.Position.Z
					local dist = math.sqrt(dx * dx + dz * dz)
					if dist <= 6.2 then
						dwell = dwell + dt
						if dwell >= 3.0 then
							prompt.Enabled = true
						end
					else
						dwell = 0
						prompt.Enabled = false
					end
				else
					dwell = 0
					prompt.Enabled = false
				end
			end
		end
	end)
end
setupArenaHud()

-- ===== 秘密のワープロード演出（開放時の地響き＋黒→白ワープ演出）=====
task.spawn(function()
	local RunService = game:GetService("RunService")
	local SoundService = game:GetService("SoundService")
	local TweenService = game:GetService("TweenService")
	local warpEv = ReplicatedStorage:WaitForChild("WarpRoadEvent", 30)
	if not warpEv then return end

	local warpGui = Instance.new("ScreenGui")
	warpGui.Name = "WarpRoadGui"
	warpGui.IgnoreGuiInset = true
	warpGui.ResetOnSpawn = false
	warpGui.DisplayOrder = 100
	warpGui.Parent = player:WaitForChild("PlayerGui")

	-- 開放時のふわっとメッセージ
	local unlockLabel = Instance.new("TextLabel")
	unlockLabel.Size = UDim2.new(0.8, 0, 0, 80)
	unlockLabel.Position = UDim2.new(0.1, 0, 0.38, 0)
	unlockLabel.BackgroundTransparency = 1
	unlockLabel.Font = Enum.Font.SourceSansBold
	unlockLabel.TextScaled = true
	unlockLabel.TextColor3 = Color3.fromRGB(255, 250, 225)
	unlockLabel.TextStrokeColor3 = Color3.fromRGB(30, 24, 52)
	unlockLabel.TextStrokeTransparency = 1
	unlockLabel.TextTransparency = 1
	unlockLabel.Text = "最果てへの道がひらいた"
	unlockLabel.Parent = warpGui

	-- ワープ用の全画面フレーム（真っ黒→真っ白）
	local veil = Instance.new("Frame")
	veil.Size = UDim2.new(1, 0, 1, 0)
	veil.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	veil.BackgroundTransparency = 1
	veil.BorderSizePixel = 0
	veil.Visible = false
	veil.Parent = warpGui

	local function playRumble()
		local s = Instance.new("Sound")
		s.SoundId = "rbxasset://sounds/swoosh.wav"
		s.Volume = 0.9
		s.PlaybackSpeed = 0.25
		s.Looped = true
		s.Parent = SoundService
		pcall(function() s:Play() end)
		task.delay(2.4, function()
			TweenService:Create(s, TweenInfo.new(0.6), { Volume = 0 }):Play()
			task.delay(0.65, function()
				s:Stop()
				s:Destroy()
			end)
		end)
	end

	local function playShake(duration)
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not hum then return end
		local start = os.clock()
		task.spawn(function()
			while os.clock() - start < duration and hum.Parent do
				local t = (os.clock() - start) / duration
				local amp = (1 - t) * 0.9
				hum.CameraOffset = Vector3.new(
					(math.random() * 2 - 1) * amp,
					(math.random() * 2 - 1) * amp,
					0
				)
				RunService.RenderStepped:Wait()
			end
			if hum.Parent then
				hum.CameraOffset = Vector3.zero
			end
		end)
	end

	local function playUnlockEffect()
		playRumble()
		playShake(2.2)
		unlockLabel.TextTransparency = 1
		unlockLabel.TextStrokeTransparency = 1
		TweenService:Create(unlockLabel, TweenInfo.new(1.0, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
			TextTransparency = 0,
			TextStrokeTransparency = 0.25,
		}):Play()
		task.delay(3.5, function()
			TweenService:Create(unlockLabel, TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.In), {
				TextTransparency = 1,
				TextStrokeTransparency = 1,
			}):Play()
		end)
	end

	local function playWarpEffect()
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local origAnchored = root and root.Anchored or false
		local runTrack = nil

		-- その場で走る動作を続ける
		if hum and root then
			root.Anchored = true
			pcall(function()
				local animate = char:FindFirstChild("Animate")
				local runFolder = animate and animate:FindFirstChild("run")
				local runAnim = runFolder and runFolder:FindFirstChildOfClass("Animation")
				local animator = hum:FindFirstChildOfClass("Animator") or hum
				if runAnim then
					runTrack = animator:LoadAnimation(runAnim)
					runTrack.Looped = true
					runTrack:Play(0.05, 1, 2.2)
				end
			end)
		end

		-- シュワー音（クレシェンド）
		local whoosh = Instance.new("Sound")
		whoosh.SoundId = "rbxasset://sounds/swoosh.wav"
		whoosh.Volume = 0.1
		whoosh.PlaybackSpeed = 0.65
		whoosh.Looped = true
		whoosh.Parent = SoundService
		pcall(function() whoosh:Play() end)

		-- 真っ黒から開始
		veil.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
		veil.BackgroundTransparency = 0
		veil.Visible = true

		-- 白い小さな光を画面の中心から縁に向けてランダムに流す
		local particles = {}
		local numDots = 42
		for i = 1, numDots do
			local dot = Instance.new("Frame")
			local sz = math.random(3, 7)
			dot.Size = UDim2.new(0, sz, 0, sz)
			dot.AnchorPoint = Vector2.new(0.5, 0.5)
			dot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			dot.BorderSizePixel = 0
			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(1, 0)
			c.Parent = dot
			dot.Parent = veil
			local angle = math.random() * math.pi * 2
			table.insert(particles, {
				frame = dot,
				dx = math.cos(angle),
				dy = math.sin(angle),
				dist = math.random() * 0.65,
				speed = 0.35 + math.random() * 0.55,
			})
		end

		local dur = 2.0
		local t0 = os.clock()
		local last = t0
		while os.clock() - t0 < dur do
			local now = os.clock()
			local dt = math.min(now - last, 0.05)
			last = now
			local p = math.clamp((now - t0) / dur, 0, 1)
			local ease = p * p
			-- 真っ黒(0,0,0) → 真っ白(255,255,255)
			local cVal = math.floor(ease * 255)
			veil.BackgroundColor3 = Color3.fromRGB(cVal, cVal, cVal)
			-- 音のクレシェンド＋ピッチ上昇
			whoosh.Volume = 0.12 + ease * 0.88
			whoosh.PlaybackSpeed = 0.8 + ease * 2.2
			-- 光の粒を加速しながら中心→縁へ流す
			local speedBoost = 1 + ease * 7.5
			for _, pt in ipairs(particles) do
				pt.dist = pt.dist + pt.speed * speedBoost * dt
				if pt.dist > 0.78 then
					pt.dist = 0.02 + math.random() * 0.06
					local a = math.random() * math.pi * 2
					pt.dx = math.cos(a)
					pt.dy = math.sin(a)
				end
				pt.frame.Position = UDim2.new(0.5 + pt.dx * pt.dist, 0, 0.5 + pt.dy * pt.dist, 0)
				local sc = 0.6 + pt.dist * 2.2
				pt.frame.Size = UDim2.new(0, 4 * sc, 0, 4 * sc)
				pt.frame.BackgroundTransparency = math.clamp(0.1 + (1 - p) * 0.25, 0, 0.8)
			end
			RunService.RenderStepped:Wait()
		end

		-- 真っ白になった瞬間
		veil.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		for _, pt in ipairs(particles) do
			pt.frame:Destroy()
		end
		if runTrack then
			pcall(function() runTrack:Stop(0.1) end)
		end
		if root and root.Parent then
			root.Anchored = origAnchored
		end
		whoosh:Stop()
		whoosh:Destroy()

		-- 白い画面がすっと晴れて4年生ゲート前が見える
		TweenService:Create(veil, TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = 1,
		}):Play()
		task.delay(0.7, function()
			veil.Visible = false
		end)
	end

	warpEv.OnClientEvent:Connect(function(kind)
		if kind == "unlock" then
			playUnlockEffect()
		elseif kind == "warp" then
			playWarpEffect()
		end
	end)
end)
