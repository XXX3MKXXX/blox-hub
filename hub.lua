local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer

local Config = {
	ApiBase = "https://blox-hub.onrender.com/api/fruits",
	ReportUrl = "https://blox-hub.onrender.com/api/reports",
	ApiKey = "6c930663a6b27bdc3af7d89ae4797586",
	RefreshInterval = 20,
	AutoReportInterval = 35,
	PlaceIds = {
		Sea1 = 2753915549,
		Sea2 = 4442272183,
		Sea3 = 7449423635,
	},
}

local mythicalOnly = true
local autoReportEnabled = true
local isLoading = false
local tpBusy = false
local lastReportedSignature = ""
local lastReportTime = 0

local gui = Instance.new("ScreenGui")
gui.Name = "BloxHubUI"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local toggleOpenBtn = Instance.new("TextButton")
toggleOpenBtn.Name = "OpenHubBtn"
toggleOpenBtn.Size = UDim2.fromOffset(92, 32)
toggleOpenBtn.Position = UDim2.new(0, 12, 0.5, -16)
toggleOpenBtn.BackgroundColor3 = Color3.fromRGB(30, 34, 43)
toggleOpenBtn.TextColor3 = Color3.fromRGB(240, 244, 248)
toggleOpenBtn.Text = "Hub"
toggleOpenBtn.Visible = false
toggleOpenBtn.Parent = gui

local main = Instance.new("Frame")
main.Size = UDim2.fromOffset(540, 380)
main.Position = UDim2.fromScale(0.5, 0.5)
main.AnchorPoint = Vector2.new(0.5, 0.5)
main.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
main.BorderSizePixel = 0
main.Parent = gui

local topBar = Instance.new("Frame")
topBar.Size = UDim2.new(1, 0, 0, 34)
topBar.BackgroundColor3 = Color3.fromRGB(15, 17, 22)
topBar.BorderSizePixel = 0
topBar.Parent = main

local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, -90, 1, 0)
titleLabel.Position = UDim2.fromOffset(10, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.TextColor3 = Color3.fromRGB(235, 240, 248)
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.Text = "Blox Hub — Auto Report"
titleLabel.Parent = topBar

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(36, 26)
closeBtn.Position = UDim2.new(1, -42, 0, 4)
closeBtn.BackgroundColor3 = Color3.fromRGB(170, 45, 55)
closeBtn.TextColor3 = Color3.new(1, 1, 1)
closeBtn.Text = "X"
closeBtn.Parent = topBar

closeBtn.MouseButton1Click:Connect(function()
	main.Visible = false
	toggleOpenBtn.Visible = true
end)

toggleOpenBtn.MouseButton1Click:Connect(function()
	main.Visible = true
	toggleOpenBtn.Visible = false
end)

-- سحب النافذة
do
	local dragging = false
	local dragStart, startPos
	topBar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = main.Position
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
end

local tabsBar = Instance.new("Frame")
tabsBar.Size = UDim2.new(1, -16, 0, 34)
tabsBar.Position = UDim2.fromOffset(8, 40)
tabsBar.BackgroundTransparency = 1
tabsBar.Parent = main

local content = Instance.new("Frame")
content.Size = UDim2.new(1, -16, 1, -86)
content.Position = UDim2.fromOffset(8, 78)
content.BackgroundColor3 = Color3.fromRGB(30, 34, 43)
content.BorderSizePixel = 0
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
refreshBtn.Size = UDim2.fromOffset(80, 30)
refreshBtn.Text = "Refresh"
refreshBtn.Parent = controls

local toggleBtn = Instance.new("TextButton")
toggleBtn.Size = UDim2.fromOffset(115, 30)
toggleBtn.Position = UDim2.fromOffset(86, 0)
toggleBtn.Text = "Mythical: ON"
toggleBtn.Parent = controls

local autoRepBtn = Instance.new("TextButton")
autoRepBtn.Size = UDim2.fromOffset(125, 30)
autoRepBtn.Position = UDim2.fromOffset(207, 0)
autoRepBtn.BackgroundColor3 = Color3.fromRGB(38, 120, 72)
autoRepBtn.TextColor3 = Color3.new(1, 1, 1)
autoRepBtn.Text = "Auto Rep: ON"
autoRepBtn.Parent = controls

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -340, 1, 0)
statusLabel.Position = UDim2.fromOffset(338, 0)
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
	local req = (syn and syn.request) or (http and http.request) or request or http_request
	if type(req) == "function" then
		local reqOk, resp = pcall(function()
			return req({ Url = url, Method = "GET" })
		end)
		if reqOk and resp and resp.Body then
			return resp.Body
		end
	end
	return nil
end

local function httpPostSafe(url, headers, body)
	local req = (syn and syn.request) or (http and http.request) or request or http_request
	if type(req) == "function" then
		local ok, resp = pcall(function()
			return req({
				Url = url,
				Method = "POST",
				Headers = headers,
				Body = body,
			})
		end)
		if ok then return resp end
	end
	return nil
end

local function isInsideCharacterOrBackpack(obj)
	local p = obj.Parent
	while p and p ~= workspace do
		if p:IsA("Model") and Players:GetPlayerFromCharacter(p) then
			return true
		end
		if p:IsA("Backpack") then
			return true
		end
		p = p.Parent
	end
	return false
end

local function scanCurrentServerFruits()
	local found = {}
	local seen = {}

	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("Tool") and not isInsideCharacterOrBackpack(obj) then
			local lower = string.lower(obj.Name)
			if string.find(lower, "fruit", 1, true) then
				local clean = obj.Name:gsub("%s*[Ff]ruit%s*$", "")
				clean = clean:gsub("^%s+", ""):gsub("%s+$", "")
				if clean ~= "" and not seen[clean] then
					seen[clean] = true
					table.insert(found, clean)
				end
			end
		end
	end
	table.sort(found)
	return found
end

local function reportCurrentServer(force)
	if not autoReportEnabled and not force then return end
	local fruits = scanCurrentServerFruits()
	if #fruits == 0 then
		return
	end

	local signature = tostring(game.JobId) .. "|" .. table.concat(fruits, ",")
	local now = os.time()
	if not force and signature == lastReportedSignature and (now - lastReportTime) < 300 then
		return
	end

	local payload = HttpService:JSONEncode({
		placeId = game.PlaceId,
		jobId = tostring(game.JobId),
		fruits = fruits,
	})

	local resp = httpPostSafe(Config.ReportUrl, {
		["Content-Type"] = "application/json",
		["X-Api-Key"] = Config.ApiKey,
	}, payload)

	if resp then
		lastReportedSignature = signature
		lastReportTime = now
		statusLabel.Text = "Reported: " .. tostring(#fruits)
	end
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
	if #servers == 0 then
		local emptyRow = Instance.new("Frame")
		emptyRow.Size = UDim2.new(1, -8, 0, 56)
		emptyRow.BackgroundColor3 = Color3.fromRGB(36, 40, 50)
		emptyRow.Parent = finderPage

		local emptyLbl = Instance.new("TextLabel")
		emptyLbl.Size = UDim2.new(1, -16, 1, 0)
		emptyLbl.Position = UDim2.fromOffset(8, 0)
		emptyLbl.BackgroundTransparency = 1
		emptyLbl.TextColor3 = Color3.fromRGB(200, 210, 225)
		emptyLbl.TextWrapped = true
		emptyLbl.Text = "لا توجد سيرفرات مسجلة حالياً. الفحص التلقائي شغال ويرفع أي فاكهة حقيقية تظهر."
		emptyLbl.Parent = emptyRow
		finderPage.CanvasSize = UDim2.fromOffset(0, 110)
		return
	end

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
			local ok = pcall(function()
				TeleportService:TeleportToPlaceInstance(srv.placeId, srv.jobId, player)
			end)
			if not ok then
				statusLabel.Text = "TP failed"
			end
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
		statusLabel.Text = "Offline"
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
		statusLabel.Text = "Bad JSON"
	end
	isLoading = false
end

refreshBtn.MouseButton1Click:Connect(function()
	reportCurrentServer(true)
	reloadFinder()
end)

toggleBtn.MouseButton1Click:Connect(function()
	mythicalOnly = not mythicalOnly
	toggleBtn.Text = mythicalOnly and "Mythical: ON" or "Mythical: ALL"
	reloadFinder()
end)

autoRepBtn.MouseButton1Click:Connect(function()
	autoReportEnabled = not autoReportEnabled
	autoRepBtn.Text = autoReportEnabled and "Auto Rep: ON" or "Auto Rep: OFF"
	autoRepBtn.BackgroundColor3 = autoReportEnabled and Color3.fromRGB(38, 120, 72) or Color3.fromRGB(110, 50, 50)
end)

local tpStatus = Instance.new("TextLabel")
tpStatus.Size = UDim2.new(1, -8, 0, 32)
tpStatus.BackgroundTransparency = 1
tpStatus.TextColor3 = Color3.fromRGB(205, 215, 230)
tpStatus.TextXAlignment = Enum.TextXAlignment.Left
tpStatus.TextWrapped = true
tpStatus.Text = "اختر بحراً للانتقال:"
tpStatus.Parent = teleportsPage

local function addSeaBtn(label, placeId)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -8, 0, 40)
	btn.Text = string.format("%s (%d)", label, placeId)
	btn.Parent = teleportsPage
	btn.MouseButton1Click:Connect(function()
		if tpBusy then return end
		tpBusy = true
		tpStatus.Text = "جاري الانتقال إلى " .. label .. "..."
		local ok, err = pcall(function()
			TeleportService:Teleport(placeId, player)
		end)
		if not ok then
			tpStatus.Text = "فشل الانتقال: " .. tostring(err)
		end
		task.delay(4, function()
			tpBusy = false
		end)
	end)
end

addSeaBtn("Sea 1", Config.PlaceIds.Sea1)
addSeaBtn("Sea 2", Config.PlaceIds.Sea2)
addSeaBtn("Sea 3", Config.PlaceIds.Sea3)
teleportsPage.CanvasSize = UDim2.fromOffset(0, teleportsLayout.AbsoluteContentSize.Y + 20)

switchTab("Finder")
reloadFinder()

task.spawn(function()
	while true do
		pcall(reportCurrentServer, false)
		task.wait(Config.AutoReportInterval)
	end
end)

task.spawn(function()
	while true do
		task.wait(Config.RefreshInterval)
		reloadFinder()
	end
end)
