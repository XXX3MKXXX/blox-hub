local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")

local player = Players.LocalPlayer

local Config = {
	-- بدّل هذا الرابط إلى رابط استضافتك بعد الرفع، مثل:
	-- "https://YOUR-SERVICE.onrender.com/api/fruits"
	ApiBase = "https://YOUR-SERVICE.onrender.com/api/fruits",
	RefreshInterval = 20,
	PlaceIds = {
		Sea1 = 2753915549,
		Sea2 = 4442272183,
		Sea3 = 7449423635,
	},
}

local mythicalOnly = true
local isLoading = false

local gui = Instance.new("ScreenGui")
gui.Name = "BloxHubUI"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local main = Instance.new("Frame")
main.Size = UDim2.fromOffset(540, 350)
main.Position = UDim2.fromScale(0.5, 0.5)
main.AnchorPoint = Vector2.new(0.5, 0.5)
main.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
main.Parent = gui

local tabsBar = Instance.new("Frame")
tabsBar.Size = UDim2.new(1, -16, 0, 36)
tabsBar.Position = UDim2.fromOffset(8, 8)
tabsBar.BackgroundTransparency = 1
tabsBar.Parent = main

local content = Instance.new("Frame")
content.Size = UDim2.new(1, -16, 1, -60)
content.Position = UDim2.fromOffset(8, 52)
content.BackgroundColor3 = Color3.fromRGB(30, 34, 43)
content.Parent = main

local Pages = {}
local function createPage(name)
	local page = Instance.new("ScrollingFrame")
	page.Name = name
	page.Size = UDim2.new(1, -12, 1, -12)
	page.Position = UDim2.fromOffset(6, 6)
	page.CanvasSize = UDim2.new(0, 0, 0, 0)
	page.ScrollBarThickness = 5
	page.BackgroundTransparency = 1
	page.Visible = false
	page.Parent = content

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.Parent = page
	return page, layout
end

local finderPage, finderLayout = createPage("Finder")
local teleportsPage, teleportsLayout = createPage("Teleports")
Pages.Finder = finderPage
Pages.Teleports = teleportsPage

local function switchTab(name)
	for k, page in pairs(Pages) do
		page.Visible = (k == name)
	end
end

local function makeTabBtn(text, idx)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(0.5, -6, 1, 0)
	btn.Position = UDim2.new((idx - 1) * 0.5, 3, 0, 0)
	btn.Text = text
	btn.Parent = tabsBar
	btn.MouseButton1Click:Connect(function()
		switchTab(text)
	end)
end
makeTabBtn("Finder", 1)
makeTabBtn("Teleports", 2)

local controls = Instance.new("Frame")
controls.Size = UDim2.new(1, -8, 0, 34)
controls.BackgroundTransparency = 1
controls.Parent = finderPage

local refreshBtn = Instance.new("TextButton")
refreshBtn.Size = UDim2.fromOffset(110, 30)
refreshBtn.Text = "Refresh"
refreshBtn.Parent = controls

local toggleBtn = Instance.new("TextButton")
toggleBtn.Size = UDim2.fromOffset(150, 30)
toggleBtn.Position = UDim2.fromOffset(120, 0)
toggleBtn.Text = "Mythical: ON"
toggleBtn.Parent = controls

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -280, 1, 0)
statusLabel.Position = UDim2.fromOffset(278, 0)
statusLabel.BackgroundTransparency = 1
statusLabel.TextColor3 = Color3.fromRGB(190, 200, 215)
statusLabel.TextXAlignment = Enum.TextXAlignment.Right
statusLabel.TextScaled = true
statusLabel.Text = "Ready"
statusLabel.Parent = controls

local function httpGetSafe(url)
	local ok, res = pcall(function()
		return game:HttpGet(url)
	end)
	if ok and type(res) == "string" then
		return res
	end
	if type(request) == "function" then
		local reqOk, resp = pcall(function()
			return request({ Url = url, Method = "GET" })
		end)
		if reqOk and resp and resp.Body then
			return resp.Body
		end
	end
	return nil
end

local function clearRows()
	for _, child in ipairs(finderPage:GetChildren()) do
		if child:IsA("Frame") and child ~= controls then
			child:Destroy()
		end
	end
end

local function renderServers(servers)
	clearRows()
	for _, srv in ipairs(servers) do
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -8, 0, 44)
		row.BackgroundColor3 = Color3.fromRGB(40, 45, 56)
		row.Parent = finderPage

		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(0.75, -8, 1, 0)
		label.Position = UDim2.fromOffset(8, 0)
		label.BackgroundTransparency = 1
		label.TextColor3 = Color3.fromRGB(240, 244, 248)
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextScaled = true
		label.Text = string.format("%s (%s)", table.concat(srv.fruits or {}, " > "), tostring(srv.age or ""))
		label.Parent = row

		local joinBtn = Instance.new("TextButton")
		joinBtn.Size = UDim2.new(0.23, -6, 0.72, 0)
		joinBtn.Position = UDim2.new(0.76, 0, 0.14, 0)
		joinBtn.Text = "Join"
		joinBtn.Parent = row

		local joining = false
		joinBtn.MouseButton1Click:Connect(function()
			if joining then return end
			joining = true
			joinBtn.Text = "..."
			pcall(function()
				TeleportService:TeleportToPlaceInstance(srv.placeId, srv.jobId, player)
			end)
			task.delay(3, function()
				joining = false
				joinBtn.Text = "Join"
			end)
		end)
	end
	finderPage.CanvasSize = UDim2.fromOffset(0, finderLayout.AbsoluteContentSize.Y + 54)
end

local function reloadFinder()
	if isLoading then return end
	isLoading = true
	statusLabel.Text = "Loading..."

	local url = string.format("%s?mythical_only=%s", Config.ApiBase, tostring(mythicalOnly))
	local raw = httpGetSafe(url)
	if not raw then
		renderServers({})
		statusLabel.Text = "Offline / Check URL"
		isLoading = false
		return
	end

	local ok, decoded = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	if ok and type(decoded) == "table" then
		renderServers(decoded)
		statusLabel.Text = string.format("Servers: %d", #decoded)
	else
		renderServers({})
		statusLabel.Text = "Invalid JSON"
	end
	isLoading = false
end

refreshBtn.MouseButton1Click:Connect(reloadFinder)
toggleBtn.MouseButton1Click:Connect(function()
	mythicalOnly = not mythicalOnly
	toggleBtn.Text = mythicalOnly and "Mythical: ON" or "Mythical: ALL"
	reloadFinder()
end)

local function addSeaBtn(label, placeId)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -8, 0, 38)
	btn.Text = label
	btn.Parent = teleportsPage
	btn.MouseButton1Click:Connect(function()
		pcall(function()
			TeleportService:Teleport(placeId, player)
		end)
	end)
end

addSeaBtn("Go to Sea 1", Config.PlaceIds.Sea1)
addSeaBtn("Go to Sea 2", Config.PlaceIds.Sea2)
addSeaBtn("Go to Sea 3", Config.PlaceIds.Sea3)
teleportsPage.CanvasSize = UDim2.fromOffset(0, teleportsLayout.AbsoluteContentSize.Y + 12)

switchTab("Finder")
reloadFinder()

task.spawn(function()
	while true do
		task.wait(Config.RefreshInterval)
		reloadFinder()
	end
end)
