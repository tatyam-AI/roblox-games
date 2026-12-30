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
local playSfx -- 後で定義（効果音）

local refreshItemBar -- 後で定義（持ち物表示）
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

local function makeDisplay(position, text)
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(0, 220, 0, 50)
	label.Position = position
	label.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	label.TextColor3 = Color3.fromRGB(0, 0, 0)
	label.Font = Enum.Font.SourceSansBold
	label.TextSize = 26
	label.Text = text
	label.Parent = gui
	addCorner(label)
	return label
end

local moneyLabel = makeDisplay(UDim2.new(0, 10, 0, 64), "💰 0")
local speedLabel = makeDisplay(UDim2.new(0, 10, 0, 124), "🏃 速さ 16")

-- お金の表示: 3桁カンマ＋4桁ごとの漢字単位（万・億・兆…無量大数）。
-- 例: 1000→「1,000」、30000000→「3,000万」、
-- 表示は上位3単位グループまで（それより下の位は出さない。値は変えない）。
-- 例: 4500010450→「45億1万450」、9845015420000→「9兆8,450億1,542万」。
local MONEY_UNITS = {
	{ 10 ^ 68, "無量大数" }, { 10 ^ 64, "不可思議" },
	{ 10 ^ 60, "那由他" }, { 10 ^ 56, "阿僧祇" },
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
	amount = math.floor(math.abs(amount or 0))
	if amount == 0 then
		return "0"
	end
	local parts = {}
	for _, unit in ipairs(MONEY_UNITS) do
		-- double精度（約15桁）より下の桁は信用できないので出さない
		if #parts > 0 and unit[1] < amount * 1e-13 then
			break
		end
		local group
		if unit[1] == 1 then
			group = amount % 10000
		else
			-- 割り算の丸め誤差で9999と出ないよう少しだけ寄せる
			group = math.floor(amount / unit[1] * (1 + 1e-13)) % 10000
			if unit[1] == 10 ^ 68 then
				group = math.floor(amount / unit[1] * (1 + 1e-13))
			end
		end
		if group > 0 then
			table.insert(parts, commaNumber(group) .. unit[2])
			if #parts >= 3 then
				break
			end
		end
	end
	return table.concat(parts, "")
end

local function updateHud()
	moneyLabel.Text = "💰 " .. formatMoney(money.Value)
	speedLabel.Text = "🏃 速さ " .. speed.Value
end
money.Changed:Connect(updateHud)
speed.Changed:Connect(updateHud)
updateHud()

-- アナウンス（画面の上に出るお知らせ）
local announceLabel = Instance.new("TextLabel")
announceLabel.Size = UDim2.new(0.8, -76, 0, 54) -- 右のアイコン列に重ならないよう狭める
announceLabel.Position = UDim2.new(0.1, 0, 0, 64)
announceLabel.BackgroundColor3 = Color3.fromRGB(40, 40, 70)
announceLabel.BackgroundTransparency = 0.15
announceLabel.TextColor3 = Color3.fromRGB(255, 245, 180)
announceLabel.Font = Enum.Font.SourceSansBold
announceLabel.TextSize = 24
announceLabel.TextWrapped = true
announceLabel.Visible = false
announceLabel.ZIndex = 30 -- ウインドウの上でも読めるように
announceLabel.Parent = gui
addCorner(announceLabel, 14)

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
	announceLabel.TextSize = lineCount >= 3 and 18 or 24
	announceLabel.Size = UDim2.new(0.8, -76, 0,
		lineCount >= 3 and 118 or (lineCount == 2 and 92 or 54))
	announceLabel.Visible = true
	task.delay(lineCount >= 3 and 8 or (lineCount == 2 and 6 or 3.5),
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
local function makePanel(title)
	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Size = UDim2.new(1, -92, 0.92, 0)
	panel.Position = UDim2.new(0.5, -38, 0.5, 0)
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

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Size = UDim2.new(1, -70, 0, 52)
	titleLabel.Position = UDim2.new(0, 16, 0, 6)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.SourceSansBold
	titleLabel.TextSize = 28
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.TextColor3 = Color3.fromRGB(60, 40, 90)
	titleLabel.Text = title
	titleLabel.Parent = panel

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
local benchPanel = makePanel("🧪 組み合わせ台")
local benchInfo = Instance.new("TextLabel")
benchInfo.Size = UDim2.new(1, -32, 0, 28)
benchInfo.Position = UDim2.new(0, 16, 0, 46)
benchInfo.BackgroundTransparency = 1
benchInfo.Font = Enum.Font.SourceSansBold
benchInfo.TextSize = 19
benchInfo.TextXAlignment = Enum.TextXAlignment.Left
benchInfo.TextColor3 = Color3.fromRGB(80, 60, 110)
benchInfo.Text = "ためす／合体／並べる／分解／🔄対変換／売る・あげる"
benchInfo.Parent = benchPanel

-- 集めた文字のタブ: 全部（金額の高い順）とエリアごと。
-- タブを切り替えても選んだ文字はそのまま（違うエリア同士も組み合わせられる）。
local BENCH_AREA_NAMES = { "全部", "ひらがな", "1年生", "2年生", "3年生",
	"4年生", "5年生", "6年生", "最果て", "ABC", "ABC奥", "カタカナ" }
local benchTab = 0 -- 0=全部、1〜8=エリア
local benchTabButtons = {}
local lastBenchState = nil
local renderBench -- 後で定義
local benchTabRow = Instance.new("Frame")
benchTabRow.Size = UDim2.new(1, -32, 0, 34)
benchTabRow.Position = UDim2.new(0, 16, 0, 74)
benchTabRow.BackgroundTransparency = 1
benchTabRow.Parent = benchPanel
for tabIndex = 0, 11 do
	local tabButton = Instance.new("TextButton")
	tabButton.Size = UDim2.new(1 / 12, -4, 1, 0)
	tabButton.Position = UDim2.new(tabIndex / 12, 2, 0, 0)
	tabButton.BackgroundColor3 = Color3.fromRGB(190, 175, 220)
	tabButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	tabButton.Font = Enum.Font.SourceSansBold
	tabButton.TextSize = 15
	tabButton.TextWrapped = true
	tabButton.Text = BENCH_AREA_NAMES[tabIndex + 1]
	tabButton.Parent = benchTabRow
	addCorner(tabButton, 8)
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
slotFrame.Size = UDim2.new(1, -32, 1, -262)
slotFrame.Position = UDim2.new(0, 16, 0, 112)
slotFrame.BackgroundColor3 = Color3.fromRGB(245, 238, 220)
slotFrame.BorderSizePixel = 0
slotFrame.Parent = benchPanel
addCorner(slotFrame, 12)
local slotLayout = Instance.new("UIGridLayout")
slotLayout.CellSize = UDim2.new(0, 76, 0, 60)
slotLayout.CellPadding = UDim2.new(0, 6, 0, 6)
slotLayout.Parent = slotFrame
setupScroll(slotFrame, slotLayout)

local selectedLabel = Instance.new("TextLabel")
selectedLabel.Size = UDim2.new(0.57, -16, 0, 38)
selectedLabel.Position = UDim2.new(0, 16, 1, -150)
selectedLabel.BackgroundTransparency = 1
selectedLabel.Font = Enum.Font.SourceSansBold
selectedLabel.TextSize = 24
selectedLabel.TextColor3 = Color3.fromRGB(60, 40, 90)
selectedLabel.Text = "選んだ文字：なし"
selectedLabel.TextWrapped = true
selectedLabel.Parent = benchPanel

local resultLabel = Instance.new("TextLabel")
resultLabel.Size = UDim2.new(1, -32, 0, 24)
resultLabel.Position = UDim2.new(0, 16, 1, -110)
resultLabel.BackgroundTransparency = 1
resultLabel.Font = Enum.Font.SourceSansBold
resultLabel.TextSize = 21
resultLabel.TextWrapped = true
resultLabel.TextColor3 = Color3.fromRGB(180, 90, 20)
resultLabel.Text = ""
resultLabel.Parent = benchPanel

local selected = {} -- 選んだスロット番号（順番つき）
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
	if selectedTablet then
		selectedLabel.Text = "🪨「" .. selectedTablet.text .. "」（石板）"
	elseif #selected == 0 then
		selectedLabel.Text = "選んだ文字：なし"
	else
		local names = {}
		for _, index in ipairs(selected) do
			table.insert(names, slotChars[index] or "?")
		end
		selectedLabel.Text = "「" .. table.concat(names, "") .. "」（" .. #selected .. "個）"
		-- 対変換できる日本語を1個選んだら、対の英語を見せる
		if #selected == 1 and slotPairEn[selected[1]] then
			selectedLabel.Text = selectedLabel.Text .. "　🔄「"
				.. slotPairEn[selected[1]] .. "」にできるよ"
		end
	end
	-- 対変換ボタンは選択表示の右となりに大きく出す。
	-- 変換できる日本語を1個選んだときだけ明るく光って、
	-- 「「月」→「MOON」にする！」と行き先まで見せる。
	if pairButton then
		if #selected == 1 and slotPairEn[selected[1]] then
			if pendingPairConvert ~= selected[1] then
				pendingPairConvert = nil
			end
			pairButton.BackgroundColor3 = Color3.fromRGB(240, 130, 30)
			pairButton.TextColor3 = Color3.fromRGB(255, 255, 255)
			pairButton.Text = pendingPairConvert == selected[1]
				and ("🔄 もう一度押して「" .. slotPairEn[selected[1]] .. "」に！")
				or ("🔄 「" .. slotPairEn[selected[1]] .. "」にする！")
		else
			pendingPairConvert = nil
			pairButton.BackgroundColor3 = Color3.fromRGB(190, 185, 200)
			pairButton.TextColor3 = Color3.fromRGB(90, 80, 110)
			pairButton.Text = "🔄 対変換"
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
			button.Text = order .. "番目 " .. (button:GetAttribute("BaseText") or "?")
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

function renderBench(state, keepSelection)
	lastBenchState = state
	benchInfo.Text = "ためす／合体／並べる／分解／🔄対変換／売る・あげる　図鑑 "
		.. state.discoveredCount .. "/" .. state.totalCombos
		.. (state.atBench
			and "　🧪台の前：発見ボーナス2倍・大きい文字が出やすい！"
			or "　（実物の台の前だと発見ボーナス2倍）")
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
	if #state.slots == 0 and #(state.tablets or {}) == 0 then
		resultLabel.Text = "まだ文字がないよ。卵を盗んで集めよう！"
	else
		resultLabel.Text = ""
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
		button.TextSize = 19
		button.TextWrapped = true
		makeDragScrollable(button, slotFrame)
		local baseText = slot.char
			.. (slot.sizeName and slot.sizeName ~= "ふつう"
				and ("（" .. slot.sizeName .. "）") or "")
			.. (slot.floor and slot.floor > 1
				and ("（" .. slot.floor .. "階）") or "")
			.. "\n💰" .. formatMoney(slot.income) .. "/秒"
		button.Text = baseText
		button:SetAttribute("BaseText", baseText)
		button.Parent = slotFrame
		addCorner(button, 12)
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
		button.TextSize = 16
		button.TextWrapped = true
		button.Text = "🪨" .. tablet.text .. "\n💰"
			.. formatMoney(tablet.income) .. "/秒"
		button.Parent = slotFrame
		addCorner(button, 12)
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

local tryButton = makeButton(benchPanel, UDim2.new(0.22, 0, 0, 40),
	UDim2.new(0.03, 0, 1, -84), "🧪 ためす！",
	Color3.fromRGB(90, 180, 90))
tryButton.MouseButton1Click:Connect(function()
	if #selected < 2 then
		resultLabel.Text = "ためす文字を2個以上選んでね"
		return
	end
	local ok, result = pcall(function()
		return tryCombineRemote:InvokeServer(selected)
	end)
	if not ok or not result then
		resultLabel.Text = "通信に失敗しちゃった。もう一度ためしてね"
		return
	end
	if playSfx then
		playSfx(result.success and "combine" or "fail")
	end
	local message = result.message
	refreshBench()
	resultLabel.Text = message
end)


-- 並べる: 順番そのまま言葉・石板になる（上限64文字）
local wordButton = makeButton(benchPanel, UDim2.new(0.22, 0, 0, 40),
	UDim2.new(0.27, 0, 1, -84), "🪨 並べる",
	Color3.fromRGB(110, 130, 160))
wordButton.MouseButton1Click:Connect(function()
	if #selected < 1 then
		resultLabel.Text = "文字を並べてね"
		return
	end
	local ok, result = pcall(function()
		return makeWordRemote:InvokeServer(selected)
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

local fuseButton = makeButton(benchPanel, UDim2.new(0.18, 0, 0, 40),
	UDim2.new(0.51, 0, 1, -84), "✨ 合体",
	Color3.fromRGB(200, 120, 220))
fuseButton.MouseButton1Click:Connect(function()
	if #selected < 2 then
		resultLabel.Text = "合体させる文字を2個以上選んでね"
		return
	end
	local ok, result = pcall(function()
		return fuseCharsRemote:InvokeServer(selected)
	end)
	if not ok or not result then
		resultLabel.Text = "通信に失敗しちゃった。もう一度ためしてね"
		return
	end
	if playSfx then
		playSfx(result.success and "combine" or "fail")
	end
	local message = result.message
	refreshBench()
	resultLabel.Text = message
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
	resultLabel.Text = message
end

local sellButton = makeButton(benchPanel, UDim2.new(0.13, 0, 0, 40),
	UDim2.new(0.71, 0, 1, -84), "💰 売る",
	Color3.fromRGB(230, 160, 60))
sellButton.MouseButton1Click:Connect(function()
	sellOrDiscard("sell")
end)

local discardButton = makeButton(benchPanel, UDim2.new(0.12, 0, 0, 40),
	UDim2.new(0.86, 0, 1, -84), "捨てる",
	Color3.fromRGB(170, 120, 120))
discardButton.MouseButton1Click:Connect(function()
	sellOrDiscard("discard")
end)

local clearButton = makeButton(benchPanel, UDim2.new(0.13, 0, 0, 40),
	UDim2.new(0.02, 0, 1, -42), "選びなおす",
	Color3.fromRGB(160, 160, 170))
clearButton.MouseButton1Click:Connect(function()
	selected = {}
	pendingAction = nil
	resultLabel.Text = ""
	refreshSelection()
end)


local undoButton = makeButton(benchPanel, UDim2.new(0.11, 0, 0, 40),
	UDim2.new(0.16, 0, 1, -42), "↩ 戻す",
	Color3.fromRGB(160, 160, 170))
undoButton.MouseButton1Click:Connect(function()
	if selectedTablet then
		selectedTablet = nil
		pendingBreakTablet = nil
		resultLabel.Text = ""
		refreshSelection()
		return
	end
	table.remove(selected) -- 最後に選んだ1個を戻す
	pendingAction = nil
	refreshSelection()
end)

local breakButton = makeButton(benchPanel, UDim2.new(0.11, 0, 0, 40),
	UDim2.new(0.28, 0, 1, -42), "🧩 分解",
	Color3.fromRGB(150, 120, 90))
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
		resultLabel.Text = message
		return
	end
	if #selected ~= 1 or not slotIsWord[selected[1]] then
		resultLabel.Text = "分解できる言葉・石板を1個選んでね"
		return
	end
	local index = selected[1]
	local info = slotDecomposeInfo[index]
	if info and not info.wrenchOwned then
		-- スパナを持っていないと分解できない
		resultLabel.Text = "🔧 「" .. (slotChars[index] or "?")
			.. "」の分解には「" .. info.wrenchName
			.. "」が必要だよ。お店で💰"
			.. formatMoney(info.wrenchPrice)
			.. "円で買えるよ（2回使える）"
		return
	end
	if info and pendingBreakSlot ~= index then
		-- 合成した文字の分解は、使うスパナを見せて確認する
		pendingBreakSlot = index
		resultLabel.Text = "🧩 「" .. (slotChars[index] or "?")
			.. "」を🔧" .. info.wrenchName .. "（残り"
			.. (info.wrenchUses or 0) .. "回）"
			.. "で分解する？もう一度「分解」を押してね（材料が戻るよ）"
		return
	end
	pendingBreakSlot = nil
	local ok, result = pcall(function()
		return breakWordRemote:InvokeServer("slot", index)
	end)
	local message = ok and result and result.message
		or "通信に失敗しちゃった。もう一度ためしてね"
	refreshBench()
	resultLabel.Text = message
end)

-- 金文字化: 文字または石板を1個選んで押す。選んでいなければ石板モードになる
local gildButton = makeButton(benchPanel, UDim2.new(0.13, 0, 0, 40),
	UDim2.new(0.40, 0, 1, -42), "✨ 金文字",
	Color3.fromRGB(220, 170, 50))
gildButton.TextSize = 19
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
		resultLabel.Text = message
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
		resultLabel.Text = message
	else
		gildTabletMode = true
		resultLabel.Text = "✨ 金色にする石板を押してね"
			.. "（文字は1個選んでから「金文字」）"
	end
end)

local function openBench()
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

local giftButton = makeButton(benchPanel, UDim2.new(0.20, 0, 0, 40),
	UDim2.new(0.54, 0, 1, -42), "🎁 あげる",
	Color3.fromRGB(240, 130, 170))
giftButton.MouseButton1Click:Connect(function()
	openPicker("gift")
end)

local tradeButton = makeButton(benchPanel, UDim2.new(0.23, 0, 0, 40),
	UDim2.new(0.75, 0, 1, -42), "🔁 こうかん",
	Color3.fromRGB(80, 180, 200))
tradeButton.MouseButton1Click:Connect(function()
	openPicker("trade")
end)

-- 対変換: 日本語を1個使って対の英語を作る（誤操作防止に2回押し）
-- 以前は2段目右はしの小さいボタンで、実機で見つけてもらえなかった。
-- 選択表示の右となり（「MOONにできるよ」のすぐ横）に大きく出す。
pairButton = makeButton(benchPanel, UDim2.new(0.36, 0, 0, 38),
	UDim2.new(0.62, 0, 1, -150),
	"🔄 対変換",
	Color3.fromRGB(190, 185, 200))
pairButton.TextColor3 = Color3.fromRGB(90, 80, 110)
pairButton.TextSize = 22
pairButton.ZIndex = 5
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
			.. sizeText .. " 💰" .. offer.income .. "/秒 をくれるって！"
		offerList.Visible = false
	else
		offerTitle.Text = "🔁 こうかん"
		offerText.Text = offer.fromName .. " が「" .. offer.char .. "」"
			.. sizeText .. " 💰" .. offer.income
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
local zukanPanel, zukanTitle = makePanel("📖 組み合わせ図鑑")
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
				.. "）💰" .. entry.income .. "/秒"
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
	zukanPanel.Visible = true
	refreshZukan()
end

-- 組み合わせ台パネルから図鑑を開くボタン
local benchZukanButton = makeButton(benchPanel, UDim2.new(0.14, 0, 0, 40),
	UDim2.new(0.84, 0, 1, -42), "📖 図鑑",
	Color3.fromRGB(90, 140, 220))
benchZukanButton.MouseButton1Click:Connect(openZukan)

-- ===== お店パネル =====
local shopPanel = makePanel("🛒 おみせ")
local shopMoneyLabel = Instance.new("TextLabel")
shopMoneyLabel.Size = UDim2.new(1, -32, 0, 36)
shopMoneyLabel.Position = UDim2.new(0, 16, 0, 58)
shopMoneyLabel.BackgroundTransparency = 1
shopMoneyLabel.Font = Enum.Font.SourceSansBold
shopMoneyLabel.TextSize = 22
shopMoneyLabel.TextXAlignment = Enum.TextXAlignment.Left
shopMoneyLabel.TextColor3 = Color3.fromRGB(80, 60, 110)
shopMoneyLabel.Text = ""
shopMoneyLabel.Parent = shopPanel

local shopList = Instance.new("ScrollingFrame")
shopList.Size = UDim2.new(1, -32, 1, -212)
shopList.Position = UDim2.new(0, 16, 0, 100)
shopList.BackgroundTransparency = 1
shopList.BorderSizePixel = 0
shopList.Parent = shopPanel
local shopLayout = Instance.new("UIListLayout")
shopLayout.Padding = UDim.new(0, 8)
shopLayout.Parent = shopList
setupScroll(shopList, shopLayout)

local shopRows = {} -- [kind] = { label, button }
local shopMessage = Instance.new("TextLabel")
shopMessage.Size = UDim2.new(1, -32, 0, 36)
shopMessage.Position = UDim2.new(0, 16, 1, -100)
shopMessage.BackgroundTransparency = 1
shopMessage.Font = Enum.Font.SourceSansBold
shopMessage.TextSize = 21
shopMessage.TextWrapped = true
shopMessage.TextColor3 = Color3.fromRGB(180, 90, 20)
shopMessage.Text = ""
shopMessage.Parent = shopPanel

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
			rowFrame.Size = UDim2.new(1, -16, 0, 76)
			rowFrame.BackgroundTransparency = 1
			rowFrame.LayoutOrder = rowIndex
			rowFrame.Parent = shopList
			local label = Instance.new("TextLabel")
			label.Size = UDim2.new(1, -186, 0, 76)
			label.Position = UDim2.new(0, 0, 0, 0)
			label.BackgroundColor3 = Color3.fromRGB(245, 238, 220)
			label.Font = Enum.Font.SourceSansBold
			label.TextSize = 21
			label.TextWrapped = true
			label.TextXAlignment = Enum.TextXAlignment.Left
			label.TextColor3 = Color3.fromRGB(60, 50, 80)
			label.Parent = rowFrame
			addCorner(label, 12)
			makeDragScrollable(label, shopList)
			local button = makeButton(rowFrame, UDim2.new(0, 170, 0, 76),
				UDim2.new(1, -170, 0, 0), "買う",
				Color3.fromRGB(90, 180, 90))
			local kind = item.kind
			button.MouseButton1Click:Connect(function()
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
		row.label.Text = "　" .. item.icon .. " " .. item.name
			.. "（" .. item.levelText .. "）\n　" .. item.desc
			.. (item.detail and ("\n" .. item.detail) or "")
		-- ガチャの景品一覧は行を高くして、スマホ横画面でも読める文字で出す
		local rowHeight = item.detail and 252 or 76
		row.frame.Size = UDim2.new(1, -16, 0, rowHeight)
		row.label.Size = UDim2.new(1, -186, 0, rowHeight)
		row.label.TextSize = item.detail and 16 or 21
		row.button.Size = UDim2.new(0, 170, 0, rowHeight)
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

local function openShop()
	shopPanel.Visible = true
	shopMessage.Text = ""
	refreshShop(nil)
end
openShopRemote.OnClientEvent:Connect(openShop)

-- ===== セーブを消して最初から（誤タップ防止に小さく・2段階確認）=====
local resetButton = makeButton(shopPanel, UDim2.new(0, 150, 0, 36),
	UDim2.new(1, -166, 1, -52), "🗑 最初から",
	Color3.fromRGB(150, 140, 150))
resetButton.TextSize = 17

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
	local slotButton = makeButton(shopPanel, UDim2.new(0, 150, 0, 36),
		UDim2.new(0, 16, 1, -52), "💾 セーブ",
		Color3.fromRGB(90, 140, 200))
	slotButton.TextSize = 17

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
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root then
				local zIndex = clientZoneIndexAt(root.Position.X, root.Position.Z)
				if lastZone == nil then
					lastZone = zIndex
				elseif zIndex ~= lastZone then
					lastZone = zIndex
					showAreaTitle(zIndex)
				end
			end
		end
	end)
end


-- 画面右上のアイコンボタン（文字なし・小型）
local function makeIconButton(y, icon, color)
	local button = makeButton(gui, UDim2.new(0, 56, 0, 56),
		UDim2.new(1, -68, 0, y), icon, color)
	button.TextSize = 32
	return button
end

local benchButton = makeIconButton(76, "🧪", Color3.fromRGB(150, 100, 200))
benchButton.MouseButton1Click:Connect(openBench)

local zukanButton = makeIconButton(140, "📖", Color3.fromRGB(90, 140, 220))
zukanButton.MouseButton1Click:Connect(openZukan)

local shopButton = makeIconButton(204, "🛒", Color3.fromRGB(230, 160, 60))
shopButton.MouseButton1Click:Connect(openShop)

-- ===== 消耗品ボタン（画面の上まん中。個数つき）=====
-- スマホ横画面でも右アイコン列・左HUDと重ならない位置に置く
local ITEM_BUTTONS = {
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
local itemButtons = {}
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

local function startRadar(markers, length)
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
end
updatePanelHudVisibility()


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
local muteButton = makeIconButton(268, "🔊", Color3.fromRGB(120, 130, 150))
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
