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
	AutoReportInterval = 30,
	ReportCooldownPerJob = 120,
}

local FruitCatalog = {
	-- Mythical (14 + Dragon variants)
	["Dragon"] = "Mythical",
	["Dragon (East)"] = "Mythical",
	["Dragon (West)"] = "Mythical",
	["Dragon (North)"] = "Mythical",
	["Control"] = "Mythical",
	["Kitsune"] = "Mythical",
	["Magnet"] = "Mythical",
	["Tiger"] = "Mythical",
	["Yeti"] = "Mythical",
	["Spirit"] = "Mythical",
	["Gas"] = "Mythical",
	["Venom"] = "Mythical",
	["Shadow"] = "Mythical",
	["Dough"] = "Mythical",
	["T-Rex"] = "Mythical",
	["Mammoth"] = "Mythical",
	["Gravity"] = "Mythical",

	-- Legendary (11)
	["Blizzard"] = "Legendary",
	["Pain"] = "Legendary",
	["Lightning"] = "Legendary",
	["Portal"] = "Legendary",
	["Phoenix"] = "Legendary",
	["Sound"] = "Legendary",
	["Spider"] = "Legendary",
	["Creation"] = "Legendary",
	["Love"] = "Legendary",
	["Buddha"] = "Legendary",
	["Quake"] = "Legendary",

	-- Rare (4)
	["Magma"] = "Rare",
	["Ghost"] = "Rare",
	["Rubber"] = "Rare",
	["Light"] = "Rare",

	-- Uncommon (6)
	["Diamond"] = "Uncommon",
	["Eagle"] = "Uncommon",
	["Dark"] = "Uncommon",
	["Sand"] = "Uncommon",
	["Ice"] = "Uncommon",
	["Flame"] = "Uncommon",

	-- Common (7)
	["Spike"] = "Common",
	["Smoke"] = "Common",
	["Bomb"] = "Common",
	["Spring"] = "Common",
	["Blade"] = "Common",
	["Spin"] = "Common",
	["Rocket"] = "Common",
}

local function normalizeFruitName(rawName)
	local clean = tostring(rawName or "")
	clean = clean:gsub("%s*[Ff]ruit%s*$", "")
	clean = clean:gsub("^%s+", ""):gsub("%s+$", "")

	local lower = string.lower(clean)
	if string.find(lower, "dragon", 1, true) then
		if string.find(lower, "east", 1, true) then return "Dragon (East)" end
		if string.find(lower, "west", 1, true) then return "Dragon (West)" end
		if string.find(lower, "north", 1, true) then return "Dragon (North)" end
		return "Dragon"
	end

	if FruitCatalog[clean] then
		return clean
	end
	for name in pairs(FruitCatalog) do
		if string.lower(name) == lower then
			return name
		end
	end
	return clean
end

local mythicalOnly = true
local autoReportEnabled = true
local isLoading = false
local lastReportedTimeByJob = {}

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

local content = Instance.new("Frame")
content.Size = UDim2.new(1, -16, 1, -48)
content.Position = UDim2.fromOffset(8, 42)
content.BackgroundColor3 = Color3.fromRGB(30, 34, 43)
content.BorderSizePixel = 0
content.Parent = main

local finderPage = Instance.new("ScrollingFrame")
finderPage.Name = "Finder"
finderPage.Size = UDim2.new(1, -12, 1, -12)
finderPage.Position = UDim2.fromOffset(6, 6)
finderPage.CanvasSize = UDim2.new(0, 0, 0, 0)
finderPage.ScrollBarThickness = 5
finderPage.BackgroundTransparency = 1
finderPage.Parent = content

local finderLayout = Instance.new("UIListLayout")
finderLayout.Padding = UDim.new(0, 6)
finderLayout.Parent = finderPage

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
		if ok and resp then
			local code = resp.StatusCode or resp.status_code or 200
			return code >= 200 and code < 300, code
		end
	end
	return false, 0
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
				local clean = normalizeFruitName(obj.Name)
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
	local jobId = tostring(game.JobId or "")
	if jobId == "" then return end

	local fruits = scanCurrentServerFruits()
	if #fruits == 0 then
		return
	end

	local now = os.time()
	local prevTime = lastReportedTimeByJob[jobId] or 0
	if not force and (now - prevTime) < Config.ReportCooldownPerJob then
		return
	end

	local payload = HttpService:JSONEncode({
		placeId = tonumber(game.PlaceId),
		jobId = jobId,
		fruits = fruits,
	})

	local ok, code = httpPostSafe(Config.ReportUrl, {
		["Content-Type"] = "application/json",
		["X-Api-Key"] = Config.ApiKey,
	}, payload)

	if ok then
		lastReportedTimeByJob[jobId] = now
		statusLabel.Text = "Sent (" .. tostring(code) .. "): " .. tostring(#fruits)
	else
		statusLabel.Text = "Rep Err: " .. tostring(code)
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
			local placeId = tonumber(srv.placeId)
			local jobId = tostring(srv.jobId or "")
			if not placeId or jobId == "" then
				statusLabel.Text = "Bad server data"
				return
			end
			joining = true
			joinBtn.Text = "..."
			local ok, err = pcall(function()
				TeleportService:TeleportToPlaceInstance(placeId, jobId, player)
			end)
			if not ok then
				statusLabel.Text = "TP Err: " .. tostring(err)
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
