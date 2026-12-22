-- 文字を盗め！（画面側）
-- 置き場所: StarterPlayer > StarterPlayerScripts に LocalScript を作って、この中身を貼る
-- お金と速さの表示、遊び方の案内を出します。

local Players = game:GetService("Players")

local player = Players.LocalPlayer
local leaderstats = player:WaitForChild("leaderstats")
local money = leaderstats:WaitForChild("お金")
local speed = leaderstats:WaitForChild("速さ")

local gui = Instance.new("ScreenGui")
gui.Name = "MojiGui"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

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
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = label
	return label
end

local moneyLabel = makeDisplay(UDim2.new(0, 10, 0, 10), "💰 0")
local speedLabel = makeDisplay(UDim2.new(0, 10, 0, 70), "🏃 速さ 16")

local function update()
	moneyLabel.Text = "💰 " .. money.Value
	speedLabel.Text = "🏃 速さ " .. speed.Value
end
money.Changed:Connect(update)
speed.Changed:Connect(update)
update()

local help = Instance.new("TextLabel")
help.Size = UDim2.new(0, 640, 0, 34)
help.Position = UDim2.new(0.5, -320, 1, -44)
help.BackgroundTransparency = 0.4
help.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
help.TextColor3 = Color3.fromRGB(255, 255, 255)
help.Font = Enum.Font.SourceSansBold
help.TextSize = 18
help.Text = "🥚 巣の卵を盗んで安全地帯まで逃げよう！遠いほど難しい漢字だよ"
help.Parent = gui
