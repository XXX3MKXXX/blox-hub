local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer

local Config = {
	ApiBase = "https://blox-hub.onrender.com/api/fruits",
	ReportUrl = "https://blox-hub.onrender.com/api/reports",
	ApiKey = "6c930663a6b27bdc3af7d89ae4797586",
	RefreshInterval = 20,
	AutoReportInterval = 30,
	ReportCooldownPerJob = 120,
	CollectInterval = 2.5,
	PendingFile = "bloxhub_pending_join.json",
	WaterPlatform = {
		WaterY = -1.5,
		Size = Vector3.new(28, 1, 28),
		OffsetY = -2.8,
		MinY = -30,
		MaxY = 12,
	},
}

local PlaceLabels = {
	[2753915549] = "S1",
	[4442272183] = "S2",
	[7449423635] = "S3",
	[79091703265657] = "S2-Sub",
	[85211729168715] = "Sub",
	[100117331123089] = "Sub",
}

local FruitCatalog = {
	-- Mythical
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

	-- Legendary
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

	-- Rare
	["Magma"] = "Rare",
	["Ghost"] = "Rare",
	["Rubber"] = "Rare",
	["Light"] = "Rare",

	-- Uncommon
	["Diamond"] = "Uncommon",
	["Eagle"] = "Uncommon",
	["Dark"] = "Uncommon",
	["Sand"] = "Uncommon",
	["Ice"] = "Uncommon",
	["Flame"] = "Uncommon",

	-- Common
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
local espEnabled = true
local autoCollectEnabled = false
local isLoading = false
local isCollecting = false
local lastReportedTimeByJob = {}
local espObjects = {}

-- منصة المشي فوق الماء (تلقائية دائمة بدون أزرار أو خيارات)
local waterPart = Instance.new("Part")
waterPart.Name = "BloxHubWaterWalk"
waterPart.Size = Config.WaterPlatform.Size
waterPart.Anchored = true
waterPart.CanCollide = false
waterPart.Transparency = 1
waterPart.Material = Enum.Material.SmoothPlastic
waterPart.Parent = workspace

RunService.Heartbeat:Connect(function()
	if isCollecting then
		waterPart.CanCollide = false
		return
	end

	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		waterPart.CanCollide = false
		return
	end

	local pos = hrp.Position
	if pos.Y <= Config.WaterPlatform.MaxY and pos.Y >= Config.WaterPlatform.MinY then
		waterPart.CanCollide = true
		local targetY = math.min(Config.WaterPlatform.WaterY, pos.Y + Config.WaterPlatform.OffsetY)
		waterPart.Position = Vector3.new(pos.X, targetY, pos.Z)
	else
		waterPart.CanCollide = false
	end
end)

local function savePendingJoin(placeId, jobId)
	if type(writefile) ~= "function" then return end
	pcall(function()
		writefile(Config.PendingFile, HttpService:JSONEncode({
			placeId = tonumber(placeId),
			jobId = tostring(jobId),
			time = os.time(),
		}))
	end)
end

local function clearPendingJoin()
	if type(delfile) == "function" and type(isfile) == "function" then
		pcall(function()
			if isfile(Config.PendingFile) then delfile(Config.PendingFile) end
		end)
	end
end

local function readPendingJoin()
	if type(readfile) ~= "function" or type(isfile) ~= "function" then return nil end
	local ok, data = pcall(function()
		if not isfile(Config.PendingFile) then return nil end
		return HttpService:JSONDecode(readfile(Config.PendingFile))
	end)
	if ok and type(data) == "table" and data.placeId and data.jobId then
		if (os.time() - (tonumber(data.time) or 0)) <= 180 then
			return data
		end
	end
	return nil
end

local playerGui = player:WaitForChild("PlayerGui")
local oldGui = playerGui:FindFirstChild("BloxHubUI")
if oldGui then
	pcall(function() oldGui:Destroy() end)
end

local gui = Instance.new("ScreenGui")
gui.Name = "BloxHubUI"
gui.ResetOnSpawn = false
gui.Parent = playerGui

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
main.Size = UDim2.fromOffset(580, 400)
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
titleLabel.Text = "Blox Hub - Auto Water Walk"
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
controls.Size = UDim2.new(1, -8, 0, 68)
controls.BackgroundTransparency = 1
controls.Parent = finderPage

local refreshBtn = Instance.new("TextButton")
refreshBtn.Size = UDim2.fromOffset(82, 30)
refreshBtn.Text = "Refresh"
refreshBtn.Parent = controls

local toggleBtn = Instance.new("TextButton")
toggleBtn.Size = UDim2.fromOffset(115, 30)
toggleBtn.Position = UDim2.fromOffset(88, 0)
toggleBtn.Text = "Mythical: ON"
toggleBtn.Parent = controls

local autoRepBtn = Instance.new("TextButton")
autoRepBtn.Size = UDim2.fromOffset(118, 30)
autoRepBtn.Position = UDim2.fromOffset(209, 0)
autoRepBtn.BackgroundColor3 = Color3.fromRGB(38, 120, 72)
autoRepBtn.TextColor3 = Color3.new(1, 1, 1)
autoRepBtn.Text = "Auto Rep: ON"
autoRepBtn.Parent = controls

local espBtn = Instance.new("TextButton")
espBtn.Size = UDim2.fromOffset(92, 30)
espBtn.Position = UDim2.fromOffset(0, 36)
espBtn.BackgroundColor3 = Color3.fromRGB(45, 95, 165)
espBtn.TextColor3 = Color3.new(1, 1, 1)
espBtn.Text = "ESP: ON"
espBtn.Parent = controls

local collectBtn = Instance.new("TextButton")
collectBtn.Size = UDim2.fromOffset(125, 30)
collectBtn.Position = UDim2.fromOffset(98, 36)
collectBtn.BackgroundColor3 = Color3.fromRGB(120, 75, 35)
collectBtn.TextColor3 = Color3.new(1, 1, 1)
collectBtn.Text = "Collect: OFF"
collectBtn.Parent = controls

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -235, 0, 30)
statusLabel.Position = UDim2.fromOffset(232, 36)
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

local function getFruitPart(tool)
	if tool:FindFirstChild("Handle") and tool.Handle:IsA("BasePart") then
		return tool.Handle
	end
	for _, d in ipairs(tool:GetDescendants()) do
		if d:IsA("BasePart") then
			return d
		end
	end
	return nil
end

local function findDroppedFruits()
	local results = {}
	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("Tool") and not isInsideCharacterOrBackpack(obj) then
			local lower = string.lower(obj.Name)
			if string.find(lower, "fruit", 1, true) then
				local part = getFruitPart(obj)
				if part then
					table.insert(results, {
						tool = obj,
						part = part,
						name = normalizeFruitName(obj.Name),
					})
				end
			end
		end
	end
	return results
end

local function clearEsp()
	for tool, data in pairs(espObjects) do
		if data.billboard then pcall(function() data.billboard:Destroy() end) end
		if data.highlight then pcall(function() data.highlight:Destroy() end) end
		espObjects[tool] = nil
	end
end

local function updateEsp()
	if not espEnabled then
		clearEsp()
		return
	end

	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local fruits = findDroppedFruits()
	local activeSet = {}

	for _, item in ipairs(fruits) do
		local tool = item.tool
		local part = item.part
		activeSet[tool] = true

		local entry = espObjects[tool]
		if not entry then
			local bb = Instance.new("BillboardGui")
			bb.Size = UDim2.fromOffset(180, 42)
			bb.StudsOffset = Vector3.new(0, 3, 0)
			bb.AlwaysOnTop = true
			bb.Parent = part

			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.fromScale(1, 1)
			lbl.BackgroundTransparency = 0.35
			lbl.BackgroundColor3 = Color3.fromRGB(15, 18, 25)
			lbl.TextColor3 = Color3.fromRGB(255, 225, 90)
			lbl.TextScaled = true
			lbl.Parent = bb

			local hl = Instance.new("Highlight")
			hl.FillColor = Color3.fromRGB(255, 200, 50)
			hl.OutlineColor = Color3.fromRGB(255, 255, 255)
			hl.FillTransparency = 0.45
			hl.Parent = tool

			entry = { billboard = bb, label = lbl, highlight = hl }
			espObjects[tool] = entry
		end

		local distText = ""
		if hrp then
			local dist = math.floor((hrp.Position - part.Position).Magnitude)
			distText = " [" .. tostring(dist) .. "m]"
		end
		entry.label.Text = item.name .. distText
	end

	for tool in pairs(espObjects) do
		if not activeSet[tool] or not tool.Parent then
			local data = espObjects[tool]
			if data.billboard then pcall(function() data.billboard:Destroy() end) end
			if data.highlight then pcall(function() data.highlight:Destroy() end) end
			espObjects[tool] = nil
		end
	end
end

local function collectNearestFruitOnce()
	if not autoCollectEnabled or isCollecting then return end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end

	local fruits = findDroppedFruits()
	if #fruits == 0 then return end

	table.sort(fruits, function(a, b)
		return (a.part.Position - hrp.Position).Magnitude < (b.part.Position - hrp.Position).Magnitude
	end)

	local target = fruits[1]
	local targetPos = target.part.Position + Vector3.new(0, 2, 0)
	local startPos = hrp.Position
	local dist = (targetPos - startPos).Magnitude

	isCollecting = true
	if dist > 8 then
		local steps = math.clamp(math.ceil(dist / 35), 1, 8)
		for i = 1, steps do
			if not autoCollectEnabled or not target.part.Parent or not hrp.Parent then break end
			local alpha = i / steps
			local stepPos = startPos:Lerp(targetPos, alpha)
			hrp.CFrame = CFrame.new(stepPos)
			task.wait(0.12)
		end
	else
		hrp.CFrame = CFrame.new(targetPos)
	end
	isCollecting = false

	statusLabel.Text = "Collected: " .. target.name
end

local function scanCurrentServerFruits()
	local found = {}
	local seen = {}
	for _, item in ipairs(findDroppedFruits()) do
		if item.name ~= "" and not seen[item.name] then
			seen[item.name] = true
			table.insert(found, item.name)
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

local function joinReportServer(placeId, jobId, statusLbl)
	placeId = tonumber(placeId)
	jobId = tostring(jobId or "")
	if not placeId or jobId == "" then
		statusLbl.Text = "Bad server data"
		return
	end

	local currentPlaceId = tonumber(game.PlaceId)
	if currentPlaceId == placeId then
		clearPendingJoin()
		statusLbl.Text = "Joining instance..."
		local ok, err = pcall(function()
			TeleportService:TeleportToPlaceInstance(placeId, jobId, player)
		end)
		if not ok then
			statusLbl.Text = "TP Err: " .. tostring(err)
		end
		return
	end

	savePendingJoin(placeId, jobId)
	statusLbl.Text = "Hopping to Sea..."
	local ok, err = pcall(function()
		TeleportService:Teleport(placeId, player)
	end)
	if not ok then
		statusLbl.Text = "Sea TP Err: " .. tostring(err)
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
		emptyLbl.Text = "No servers found yet. Water Walk + ESP + Auto Report active."
		emptyLbl.Parent = emptyRow
		finderPage.CanvasSize = UDim2.fromOffset(0, 140)
		return
	end

	local currentPlaceId = tonumber(game.PlaceId)

	for _, srv in ipairs(servers) do
		local placeId = tonumber(srv.placeId)
		local jobId = tostring(srv.jobId or "")
		local placeTag = PlaceLabels[placeId] or tostring(placeId or "?")
		local samePlace = (placeId ~= nil and currentPlaceId ~= nil and placeId == currentPlaceId)

		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -8, 0, 44)
		row.BackgroundColor3 = Color3.fromRGB(40, 45, 56)
		row.Parent = finderPage

		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(0.60, -8, 1, 0)
		label.Position = UDim2.fromOffset(8, 0)
		label.BackgroundTransparency = 1
		label.TextColor3 = Color3.fromRGB(240, 244, 248)
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextScaled = true
		label.Text = string.format("[%s] %s (%s)", placeTag, table.concat(srv.fruits or {}, " > "), tostring(srv.age or ""))
		label.Parent = row

		local copyBtn = Instance.new("TextButton")
		copyBtn.Size = UDim2.new(0.14, -4, 0.72, 0)
		copyBtn.Position = UDim2.new(0.61, 0, 0.14, 0)
		copyBtn.Text = "Copy"
		copyBtn.Parent = row

		local joinBtn = Instance.new("TextButton")
		joinBtn.Size = UDim2.new(0.23, -4, 0.72, 0)
		joinBtn.Position = UDim2.new(0.76, 0, 0.14, 0)
		joinBtn.Text = samePlace and "Join" or ("Go " .. placeTag)
		joinBtn.BackgroundColor3 = samePlace and Color3.fromRGB(55, 110, 185) or Color3.fromRGB(145, 95, 35)
		joinBtn.TextColor3 = Color3.new(1, 1, 1)
		joinBtn.Parent = row

		copyBtn.MouseButton1Click:Connect(function()
			if setclipboard then
				setclipboard(string.format("placeId=%s | jobId=%s", tostring(placeId or ""), jobId))
				statusLabel.Text = "Copied IDs"
			end
		end)

		local joining = false
		joinBtn.MouseButton1Click:Connect(function()
			if joining then return end
			joining = true
			joinBtn.Text = "..."
			joinReportServer(placeId, jobId, statusLabel)
			task.delay(3, function()
				joining = false
				joinBtn.Text = samePlace and "Join" or ("Go " .. placeTag)
			end)
		end)
	end
	finderPage.CanvasSize = UDim2.fromOffset(0, finderLayout.AbsoluteContentSize.Y + 88)
end

local function extractServersList(decoded)
	if type(decoded) ~= "table" then return {} end
	if #decoded > 0 then return decoded end
	if type(decoded.servers) =local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer

local Config = {
	ApiBase = "https://blox-hub.onrender.com/api/fruits",
	ReportUrl = "https://blox-hub.onrender.com/api/reports",
	ApiKey = "6c930663a6b27bdc3af7d89ae4797586",
	RefreshInterval = 20,
	AutoReportInterval = 30,
	ReportCooldownPerJob = 120,
	CollectInterval = 2.5,
	PendingFile = "bloxhub_pending_join.json",
	WaterPlatform = {
		WaterY = -1.5,
		Size = Vector3.new(28, 1, 28),
		OffsetY = -2.8,
		MinY = -30,
		MaxY = 12,
	},
}

local PlaceLabels = {
	[2753915549] = "S1",
	[4442272183] = "S2",
	[7449423635] = "S3",
	[79091703265657] = "S2-Sub",
	[85211729168715] = "Sub",
	[100117331123089] = "Sub",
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
local espEnabled = true
local autoCollectEnabled = false
local isLoading = false
local isCollecting = false
local lastReportedTimeByJob = {}
local espObjects = {}

-- منصة المشي فوق الماء (تلقائية دائمة بدون أزرار أو خيارات)
local waterPart = Instance.new("Part")
waterPart.Name = "BloxHubWaterWalk"
waterPart.Size = Config.WaterPlatform.Size
waterPart.Anchored = true
waterPart.CanCollide = false
waterPart.Transparency = 1
waterPart.Material = Enum.Material.SmoothPlastic
waterPart.Parent = workspace

RunService.Heartbeat:Connect(function()
	if isCollecting then
		waterPart.CanCollide = false
		return
	end

	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		waterPart.CanCollide = false
		return
	end

	local pos = hrp.Position
	if pos.Y <= Config.WaterPlatform.MaxY and pos.Y >= Config.WaterPlatform.MinY then
		waterPart.CanCollide = true
		local targetY = math.min(Config.WaterPlatform.WaterY, pos.Y + Config.WaterPlatform.OffsetY)
		waterPart.Position = Vector3.new(pos.X, targetY, pos.Z)
	else
		waterPart.CanCollide = false
	end
end)

local function savePendingJoin(placeId, jobId)
	if type(writefile) ~= "function" then return end
	pcall(function()
		writefile(Config.PendingFile, HttpService:JSONEncode({
			placeId = tonumber(placeId),
			jobId = tostring(jobId),
			time = os.time(),
		}))
	end)
end

local function clearPendingJoin()
	if type(delfile) == "function" and type(isfile) == "function" then
		pcall(function()
			if isfile(Config.PendingFile) then delfile(Config.PendingFile) end
		end)
	end
end

local function readPendingJoin()
	if type(readfile) ~= "function" or type(isfile) ~= "function" then return nil end
	local ok, data = pcall(function()
		if not isfile(Config.PendingFile) then return nil end
		return HttpService:JSONDecode(readfile(Config.PendingFile))
	end)
	if ok and type(data) == "table" and data.placeId and data.jobId then
		if (os.time() - (tonumber(data.time) or 0)) <= 180 then
			return data
		end
	end
	return nil
end

local playerGui = player:WaitForChild("PlayerGui")
local oldGui = playerGui:FindFirstChild("BloxHubUI")
if oldGui then
	pcall(function() oldGui:Destroy() end)
end

local gui = Instance.new("ScreenGui")
gui.Name = "BloxHubUI"
gui.ResetOnSpawn = false
gui.Parent = playerGui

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
main.Size = UDim2.fromOffset(580, 400)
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
titleLabel.Text = "Blox Hub — Auto Water Walk"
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
controls.Size = UDim2.new(1, -8, 0, 68)
controls.BackgroundTransparency = 1
controls.Parent = finderPage

local refreshBtn = Instance.new("TextButton")
refreshBtn.Size = UDim2.fromOffset(82, 30)
refreshBtn.Text = "Refresh"
refreshBtn.Parent = controls

local toggleBtn = Instance.new("TextButton")
toggleBtn.Size = UDim2.fromOffset(115, 30)
toggleBtn.Position = UDim2.fromOffset(88, 0)
toggleBtn.Text = "Mythical: ON"
toggleBtn.Parent = controls

local autoRepBtn = Instance.new("TextButton")
autoRepBtn.Size = UDim2.fromOffset(118, 30)
autoRepBtn.Position = UDim2.fromOffset(209, 0)
autoRepBtn.BackgroundColor3 = Color3.fromRGB(38, 120, 72)
autoRepBtn.TextColor3 = Color3.new(1, 1, 1)
autoRepBtn.Text = "Auto Rep: ON"
autoRepBtn.Parent = controls

local espBtn = Instance.new("TextButton")
espBtn.Size = UDim2.fromOffset(92, 30)
espBtn.Position = UDim2.fromOffset(0, 36)
espBtn.BackgroundColor3 = Color3.fromRGB(45, 95, 165)
espBtn.TextColor3 = Color3.new(1, 1, 1)
espBtn.Text = "ESP: ON"
espBtn.Parent = controls

local collectBtn = Instance.new("TextButton")
collectBtn.Size = UDim2.fromOffset(125, 30)
collectBtn.Position = UDim2.fromOffset(98, 36)
collectBtn.BackgroundColor3 = Color3.fromRGB(120, 75, 35)
collectBtn.TextColor3 = Color3.new(1, 1, 1)
collectBtn.Text = "Collect: OFF"
collectBtn.Parent = controls

local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -235, 0, 30)
statusLabel.Position = UDim2.fromOffset(232, 36)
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

local function getFruitPart(tool)
	if tool:FindFirstChild("Handle") and tool.Handle:IsA("BasePart") then
		return tool.Handle
	end
	for _, d in ipairs(tool:GetDescendants()) do
		if d:IsA("BasePart") then
			return d
		end
	end
	return nil
end

local function findDroppedFruits()
	local results = {}
	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("Tool") and not isInsideCharacterOrBackpack(obj) then
			local lower = string.lower(obj.Name)
			if string.find(lower, "fruit", 1, true) then
				local part = getFruitPart(obj)
				if part then
					table.insert(results, {
						tool = obj,
						part = part,
						name = normalizeFruitName(obj.Name),
					})
				end
			end
		end
	end
	return results
end

local function clearEsp()
	for tool, data in pairs(espObjects) do
		if data.billboard then pcall(function() data.billboard:Destroy() end) end
		if data.highlight then pcall(function() data.highlight:Destroy() end) end
		espObjects[tool] = nil
	end
end

local function updateEsp()
	if not espEnabled then
		clearEsp()
		return
	end

	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local fruits = findDroppedFruits()
	local activeSet = {}

	for _, item in ipairs(fruits) do
		local tool = item.tool
		local part = item.part
		activeSet[tool] = true

		local entry = espObjects[tool]
		if not entry then
			local bb = Instance.new("BillboardGui")
			bb.Size = UDim2.fromOffset(180, 42)
			bb.StudsOffset = Vector3.new(0, 3, 0)
			bb.AlwaysOnTop = true
			bb.Parent = part

			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.fromScale(1, 1)
			lbl.BackgroundTransparency = 0.35
			lbl.BackgroundColor3 = Color3.fromRGB(15, 18, 25)
			lbl.TextColor3 = Color3.fromRGB(255, 225, 90)
			lbl.TextScaled = true
			lbl.Parent = bb

			local hl = Instance.new("Highlight")
			hl.FillColor = Color3.fromRGB(255, 200, 50)
			hl.OutlineColor = Color3.fromRGB(255, 255, 255)
			hl.FillTransparency = 0.45
			hl.Parent = tool

			entry = { billboard = bb, label = lbl, highlight = hl }
			espObjects[tool] = entry
		end

		local distText = ""
		if hrp then
			local dist = math.floor((hrp.Position - part.Position).Magnitude)
			distText = " [" .. tostring(dist) .. "m]"
		end
		entry.label.Text = item.name .. distText
	end

	for tool in pairs(espObjects) do
		if not activeSet[tool] or not tool.Parent then
			local data = espObjects[tool]
			if data.billboard then pcall(function() data.billboard:Destroy() end) end
			if data.highlight then pcall(function() data.highlight:Destroy() end) end
			espObjects[tool] = nil
		end
	end
end

local function collectNearestFruitOnce()
	if not autoCollectEnabled or isCollecting then return end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then return end

	local fruits = findDroppedFruits()
	if #fruits == 0 then return end

	table.sort(fruits, function(a, b)
		return (a.part.Position - hrp.Position).Magnitude < (b.part.Position - hrp.Position).Magnitude
	end)

	local target = fruits[1]
	local targetPos = target.part.Position + Vector3.new(0, 2, 0)
	local startPos = hrp.Position
	local dist = (targetPos - startPos).Magnitude

	isCollecting = true
	if dist > 8 then
		local steps = math.clamp(math.ceil(dist / 35), 1, 8)
		for i = 1, steps do
			if not autoCollectEnabled or not target.part.Parent or not hrp.Parent then break end
			local alpha = i / steps
			local stepPos = Vector3.lerp(startPos, targetPos, alpha)
			hrp.CFrame = CFrame.new(stepPos)
			task.wait(0.12)
		end
	else
		hrp.CFrame = CFrame.new(targetPos)
	end
	isCollecting = false

	statusLabel.Text = "Collected: " .. target.name
end

local function scanCurrentServerFruits()
	local found = {}
	local seen = {}
	for _, item in ipairs(findDroppedFruits()) do
		if item.name ~= "" and not seen[item.name] then
			seen[item.name] = true
			table.insert(found, item.name)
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

local function joinReportServer(placeId, jobId, statusLbl)
	placeId = tonumber(placeId)
	jobId = tostring(jobId or "")
	if not placeId or jobId == "" then
		statusLbl.Text = "Bad server data"
		return
	end

	local currentPlaceId = tonumber(game.PlaceId)
	if currentPlaceId == placeId then
		clearPendingJoin()
		statusLbl.Text = "Joining instance..."
		local ok, err = pcall(function()
			TeleportService:TeleportToPlaceInstance(placeId, jobId, player)
		end)
		if not ok then
			statusLbl.Text = "TP Err: " .. tostring(err)
		end
		return
	end

	savePendingJoin(placeId, jobId)
	statusLbl.Text = "Hopping to Sea..."
	local ok, err = pcall(function()
		TeleportService:Teleport(placeId, player)
	end)
	if not ok then
		statusLbl.Text = "Sea TP Err: " .. tostring(err)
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
		emptyLbl.Text = "لا توجد سيرفرات مسجلة حالياً. Water Walk + ESP + Auto Report شغالان."
		emptyLbl.Parent = emptyRow
		finderPage.CanvasSize = UDim2.fromOffset(0, 140)
		return
	end

	local currentPlaceId = tonumber(game.PlaceId)

	for _, srv in ipairs(servers) do
		local placeId = tonumber(srv.placeId)
		local jobId = tostring(srv.jobId or "")
		local placeTag = PlaceLabels[placeId] or tostring(placeId or "?")
		local samePlace = (placeId ~= nil and currentPlaceId ~= nil and placeId == currentPlaceId)

		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -8, 0, 44)
		row.BackgroundColor3 = Color3.fromRGB(40, 45, 56)
		row.Parent = finderPage

		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(0.60, -8, 1, 0)
		label.Position = UDim2.fromOffset(8, 0)
		label.BackgroundTransparency = 1
		label.TextColor3 = Color3.fromRGB(240, 244, 248)
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextScaled = true
		label.Text = string.format("[%s] %s (%s)", placeTag, table.concat(srv.fruits or {}, " > "), tostring(srv.age or ""))
		label.Parent = row

		local copyBtn = Instance.new("TextButton")
		copyBtn.Size = UDim2.new(0.14, -4, 0.72, 0)
		copyBtn.Position = UDim2.new(0.61, 0, 0.14, 0)
		copyBtn.Text = "Copy"
		copyBtn.Parent = row

		local joinBtn = Instance.new("TextButton")
		joinBtn.Size = UDim2.new(0.23, -4, 0.72, 0)
		joinBtn.Position = UDim2.new(0.76, 0, 0.14, 0)
		joinBtn.Text = samePlace and "Join" or ("Go " .. placeTag)
		joinBtn.BackgroundColor3 = samePlace and Color3.fromRGB(55, 110, 185) or Color3.fromRGB(145, 95, 35)
		joinBtn.TextColor3 = Color3.new(1, 1, 1)
		joinBtn.Parent = row

		copyBtn.MouseButton1Click:Connect(function()
			if setclipboard then
				setclipboard(string.format("placeId=%s | jobId=%s", tostring(placeId or ""), jobId))
				statusLabel.Text = "Copied IDs"
			end
		end)

		local joining = false
		joinBtn.MouseButton1Click:Connect(function()
			if joining then return end
			joining = true
			joinBtn.Text = "..."
			joinReportServer(placeId, jobId, statusLabel)
			task.delay(3, function()
				joining = false
				joinBtn.Text = samePlace and "Join" or ("Go " .. placeTag)
			end)
		end)
	end
	finderPage.CanvasSize = UDim2.fromOffset(0, finderLayout.AbsoluteContentSize.Y + 88)
end

local function reloadFinder()
	if isLoading then return end
	isLoading = true
	statusLabel.Text = "Loa