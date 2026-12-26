-- 文字を盗め！ v8（画面側）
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

local function updateHud()
	moneyLabel.Text = "💰 " .. money.Value
	speedLabel.Text = "🏃 速さ " .. speed.Value
end
money.Changed:Connect(updateHud)
speed.Changed:Connect(updateHud)
updateHud()

-- アナウンス（画面の上に出るお知らせ）
local announceLabel = Instance.new("TextLabel")
announceLabel.Size = UDim2.new(0.8, 0, 0, 54)
announceLabel.Position = UDim2.new(0.1, 0, 0, 64)
announceLabel.BackgroundColor3 = Color3.fromRGB(40, 40, 70)
announceLabel.BackgroundTransparency = 0.15
announceLabel.TextColor3 = Color3.fromRGB(255, 245, 180)
announceLabel.Font = Enum.Font.SourceSansBold
announceLabel.TextSize = 24
announceLabel.TextWrapped = true
announceLabel.Visible = false
announceLabel.Parent = gui
addCorner(announceLabel, 14)

local announceToken = 0
local function showAnnounce(text)
	announceToken = announceToken + 1
	local token = announceToken
	announceLabel.Text = text
	announceLabel.Visible = true
	task.delay(3.5, function()
		if announceToken == token then
			announceLabel.Visible = false
		end
	end)
end
announceRemote.OnClientEvent:Connect(showAnnounce)

-- パネル（組み合わせ台・図鑑・お店の共通の枠）
-- スマホ横画面（高さ約360px）でも下部のボタンまで収まるよう、
-- 画面の92%を中央に置き、最小高さは小さくする。
-- 中身は下端基準（1, -○○）で配置しているので、パネルが縮んでも
-- 「ためす！」ボタンや選択中・結果表示は常に見える。
-- 文字スロット一覧は残りの高さに合わせて縮み、スクロールで見る。
local function makePanel(title)
	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Size = UDim2.new(0.92, 0, 0.92, 0)
	panel.Position = UDim2.new(0.5, 0, 0.5, 0)
	panel.BackgroundColor3 = Color3.fromRGB(255, 250, 235)
	panel.Visible = false
	panel.Parent = gui
	addCorner(panel, 16)
	local constraint = Instance.new("UISizeConstraint")
	constraint.MaxSize = Vector2.new(780, 640)
	constraint.MinSize = Vector2.new(260, 240)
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
			if moved > 8 then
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
benchInfo.Text = "2〜4個ためす／2個合体／1個売る・捨てる・あげる・こうかん"
benchInfo.Parent = benchPanel

local slotFrame = Instance.new("ScrollingFrame")
slotFrame.Size = UDim2.new(1, -32, 1, -224)
slotFrame.Position = UDim2.new(0, 16, 0, 74)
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
selectedLabel.Size = UDim2.new(1, -32, 0, 32)
selectedLabel.Position = UDim2.new(0, 16, 1, -146)
selectedLabel.BackgroundTransparency = 1
selectedLabel.Font = Enum.Font.SourceSansBold
selectedLabel.TextSize = 24
selectedLabel.TextColor3 = Color3.fromRGB(60, 40, 90)
selectedLabel.Text = "選んだ文字：なし"
selectedLabel.Parent = benchPanel

local resultLabel = Instance.new("TextLabel")
resultLabel.Size = UDim2.new(1, -32, 0, 28)
resultLabel.Position = UDim2.new(0, 16, 1, -116)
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
local pendingAction = nil -- 売る・捨てるの確認待ち { index, mode }

local function refreshSelection()
	if #selected == 0 then
		selectedLabel.Text = "選んだ文字：なし"
	else
		local names = {}
		for _, index in ipairs(selected) do
			table.insert(names, slotChars[index] or "?")
		end
		selectedLabel.Text = "選んだ文字：" .. table.concat(names, " ＋ ")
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
			button.BackgroundColor3 = Color3.fromRGB(150, 120, 220)
			button.Text = button:GetAttribute("BaseText") or "?"
		end
	end
end

local function refreshBench()
	local ok, state = pcall(function()
		return getBaseStateRemote:InvokeServer()
	end)
	if not ok or not state then
		resultLabel.Text = "読み込みに失敗しちゃった。もう一度開いてね"
		return
	end
	benchInfo.Text = "2〜4個ためす／2個合体／1個売る・捨てる・あげる・こうかん　図鑑 "
		.. state.discoveredCount .. "/" .. state.totalCombos
	for _, child in ipairs(slotFrame:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	slotButtons = {}
	slotChars = {}
	slotSellPrices = {}
	selected = {}
	pendingAction = nil
	if #state.slots == 0 then
		resultLabel.Text = "まだ文字がないよ。卵を盗んで集めよう！"
	else
		resultLabel.Text = ""
	end
	for _, slot in ipairs(state.slots) do
		local button = Instance.new("TextButton")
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
			.. "\n💰" .. slot.income .. "/秒"
		button.Text = baseText
		button:SetAttribute("BaseText", baseText)
		button.Parent = slotFrame
		addCorner(button, 12)
		slotButtons[slot.index] = button
		slotChars[slot.index] = slot.char
		slotSellPrices[slot.index] = slot.sellPrice or 0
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
				if #selected >= 4 then
					resultLabel.Text = "選べるのは4個までだよ"
					return
				end
				table.insert(selected, slot.index)
				refreshSelection()
			end)
		end
	end
	refreshSelection()
end

local tryButton = makeButton(benchPanel, UDim2.new(0.30, 0, 0, 40),
	UDim2.new(0.03, 0, 1, -84), "🧪 ためす！",
	Color3.fromRGB(90, 180, 90))
tryButton.MouseButton1Click:Connect(function()
	if #selected < 2 then
		resultLabel.Text = "文字を2個以上選んでね"
		return
	end
	local ok, result = pcall(function()
		return tryCombineRemote:InvokeServer(selected)
	end)
	if not ok or not result then
		resultLabel.Text = "通信に失敗しちゃった。もう一度ためしてね"
		return
	end
	local message = result.message
	refreshBench()
	resultLabel.Text = message
end)

local fuseButton = makeButton(benchPanel, UDim2.new(0.20, 0, 0, 40),
	UDim2.new(0.35, 0, 1, -84), "✨ 合体",
	Color3.fromRGB(200, 120, 220))
fuseButton.MouseButton1Click:Connect(function()
	if #selected ~= 2 then
		resultLabel.Text = "合体させる文字を2個選んでね"
		return
	end
	local ok, result = pcall(function()
		return fuseCharsRemote:InvokeServer(selected)
	end)
	if not ok or not result then
		resultLabel.Text = "通信に失敗しちゃった。もう一度ためしてね"
		return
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
				.. (slotSellPrices[index] or 0)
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

local sellButton = makeButton(benchPanel, UDim2.new(0.20, 0, 0, 40),
	UDim2.new(0.57, 0, 1, -84), "💰 売る",
	Color3.fromRGB(230, 160, 60))
sellButton.MouseButton1Click:Connect(function()
	sellOrDiscard("sell")
end)

local discardButton = makeButton(benchPanel, UDim2.new(0.18, 0, 0, 40),
	UDim2.new(0.79, 0, 1, -84), "捨てる",
	Color3.fromRGB(170, 120, 120))
discardButton.MouseButton1Click:Connect(function()
	sellOrDiscard("discard")
end)

local clearButton = makeButton(benchPanel, UDim2.new(0.22, 0, 0, 40),
	UDim2.new(0.03, 0, 1, -42), "選びなおす",
	Color3.fromRGB(160, 160, 170))
clearButton.MouseButton1Click:Connect(function()
	selected = {}
	pendingAction = nil
	resultLabel.Text = ""
	refreshSelection()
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
		if benchPanel.Visible and #selected == 0 then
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

local giftButton = makeButton(benchPanel, UDim2.new(0.22, 0, 0, 40),
	UDim2.new(0.27, 0, 1, -42), "🎁 あげる",
	Color3.fromRGB(240, 130, 170))
giftButton.MouseButton1Click:Connect(function()
	openPicker("gift")
end)

local tradeButton = makeButton(benchPanel, UDim2.new(0.22, 0, 0, 40),
	UDim2.new(0.51, 0, 1, -42), "🔁 こうかん",
	Color3.fromRGB(80, 180, 200))
tradeButton.MouseButton1Click:Connect(function()
	openPicker("trade")
end)

-- 申し込みポップアップ
local offerPanel, offerTitle = makePanel("📨 申し込み")
offerPanel.Size = UDim2.new(0.86, 0, 0.86, 0)
local offerConstraint = offerPanel:FindFirstChildOfClass("UISizeConstraint")
if offerConstraint then
	offerConstraint.MaxSize = Vector2.new(600, 480)
	offerConstraint.MinSize = Vector2.new(280, 260)
end
offerPanel.ZIndex = 10

local offerText = Instance.new("TextLabel")
offerText.Size = UDim2.new(1, -32, 0, 64)
offerText.Position = UDim2.new(0, 16, 0, 58)
offerText.BackgroundTransparency = 1
offerText.Font = Enum.Font.SourceSansBold
offerText.TextSize = 24
offerText.TextWrapped = true
offerText.TextColor3 = Color3.fromRGB(60, 40, 90)
offerText.Parent = offerPanel

local offerList = Instance.new("ScrollingFrame")
offerList.Size = UDim2.new(1, -32, 1, -212)
offerList.Position = UDim2.new(0, 16, 0, 126)
offerList.BackgroundColor3 = Color3.fromRGB(245, 238, 220)
offerList.BorderSizePixel = 0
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
acceptButton.MouseButton1Click:Connect(function()
	respondOffer(true)
end)

local declineButton = makeButton(offerPanel, UDim2.new(0.46, 0, 0, 46),
	UDim2.new(0.51, 0, 1, -54), "断る",
	Color3.fromRGB(200, 110, 110))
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
			for _, slot in ipairs(state.slots) do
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
						.. "\n💰" .. slot.income .. "/秒"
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
local benchZukanButton = makeButton(benchPanel, UDim2.new(0.22, 0, 0, 40),
	UDim2.new(0.75, 0, 1, -42), "📖 図鑑",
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
shopList.Size = UDim2.new(1, -32, 1, -164)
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
shopMessage.Size = UDim2.new(1, -32, 0, 44)
shopMessage.Position = UDim2.new(0, 16, 1, -56)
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
	shopMoneyLabel.Text = "💰 もっているお金：" .. state.money .. "円"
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
			row = { label = label, button = button, index = rowIndex }
			shopRows[item.kind] = row
		end
		row.label.Text = "　" .. item.icon .. " " .. item.name
			.. "（" .. item.levelText .. "）\n　" .. item.desc
		if item.maxed then
			row.button.Text = "最大まで\nアップ済み"
			row.button.BackgroundColor3 = Color3.fromRGB(170, 170, 180)
		else
			row.button.Text = "買う\n💰" .. item.price .. "円"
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
