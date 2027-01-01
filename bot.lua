local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")

local player = Players.LocalPlayer
local env = (getgenv and getgenv()) or _G

if env._BloxHubBotRunning then
	warn("[BOT] Already running in this session.")
	return
end
env._BloxHubBotRunning = true

local BotConfig = {
	BotUrl = "https://raw.githubusercontent.com/XXX3MKXXX/blox-hub/main/bot.lua",
	ReportUrl = "https://blox-hub.onrender.com/api/reports",
	ApiKey = "6c930663a6b27bdc3af7d89ae4797586",
	ScanDelay = 4,
	HopDelay = 22,
	TeleportCooldown = 35,
	MaxServersPerFetch = 100,
	VisitedFile = "bloxhub_bot_visited.json",
	SendEmptyServerHeartbeat = true,
	AllowedPlaces = {
		2753915549, -- Sea 1
		4442272183, -- Sea 2
		7449423635, -- Sea 3
	},
	FallbackSeaPlaceId = 4442272183, -- Sea 2
}

local visited = {}
local blocked773 = {}
local hopping = false
local lastTpAttempt = 0
local consecutive773 = 0
local queuedOnce = false

local function isAllowedPlace(pid)
	pid = tonumber(pid)
	for _, id in ipairs(BotConfig.AllowedPlaces) do
		if id == pid then return true end
	end
	return false
end

local function loadVisited()
	if type(isfile) == "function" and type(readfile) == "function" and isfile(BotConfig.VisitedFile) then
		pcall(function()
			local data = HttpService:JSONDecode(readfile(BotConfig.VisitedFile))
			if type(data) == "table" then visited = data end
		end)
	end
end

local function saveVisited()
	if type(writefile) == "function" then
		pcall(function()
			writefile(BotConfig.VisitedFile, HttpService:JSONEncode(visited))
		end)
	end
end

local function getRequestFn()
	return (syn and syn.request)
		or (http and http.request)
		or (fluxus and fluxus.request)
		or request
		or http_request
end

local function httpGetJson(url)
	local ok, raw = pcall(function() return game:HttpGet(url) end)
	if ok and type(raw) == "string" and #raw > 0 then
		local decOk, data = pcall(function() return HttpService:JSONDecode(raw) end)
		if decOk and type(data) == "table" then return data end
	end

	local req = getRequestFn()
	if type(req) == "function" then
		local rOk, resp = pcall(function() return req({ Url = url, Method = "GET" }) end)
		if rOk and resp and type(resp.Body) == "string" and #resp.Body > 0 then
			local decOk, data = pcall(function() return HttpService:JSONDecode(resp.Body) end)
			if decOk and type(data) == "table" then return data end
		end
	end
	return nil
end

local function sendReport(fruits)
	local jobId = tostring(game.JobId or "")
	if jobId == "" then return false, 0 end
	if #fruits == 0 and not BotConfig.SendEmptyServerHeartbeat then return false, 0 end

	local payload = HttpService:JSONEncode({
		placeId = tonumber(game.PlaceId),
		jobId = jobId,
		fruits = fruits,
	})
	local headers = {
		["Content-Type"] = "application/json",
		["X-Api-Key"] = BotConfig.ApiKey,
	}
	local req = getRequestFn()
	if type(req) == "function" then
		local ok, resp = pcall(function()
			return req({ Url = BotConfig.ReportUrl, Method = "POST", Headers = headers, Body = payload })
		end)
		if ok and resp then
			local code = tonumber(resp.StatusCode or resp.status_code) or 200
			return code >= 200 and code < 300, code
		end
	end
	return false, 0
end

local function isPlayerOwned(obj)
	local p = obj.Parent
	while p and p ~= workspace do
		if p:IsA("Model") and Players:GetPlayerFromCharacter(p) then return true end
		if p:IsA("Backpack") then return true end
		p = p.Parent
	end
	return false
end

local function normalizeFruitName(raw)
	local s = tostring(raw or ""):gsub("%s*[Ff]ruit%s*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
	return s
end

local function scanServerFruits()
	local list, seen = {}, {}
	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("Tool") and not isPlayerOwned(obj) then
			if string.find(string.lower(obj.Name), "fruit", 1, true) then
				local name = normalizeFruitName(obj.Name)
				if name ~= "" and not seen[name] then
					seen[name] = true
					table.insert(list, name)
				end
			end
		end
	end
	table.sort(list)
	return list
end

local function armNextRun()
	if queuedOnce then return end
	local qot = queue_on_teleport
		or (syn and syn.queue_on_teleport)
		or (fluxus and fluxus.queue_on_teleport)
		or (getgenv and getgenv().queue_on_teleport)
	if type(qot) == "function" then
		queuedOnce = true
		local code = string.format([[
			local g = (getgenv and getgenv()) or _G
			g._BloxHubBotRunning = false
			if not game:IsLoaded() then game.Loaded:Wait() end
			task.wait(3)
			loadstring(game:HttpGet("%s?v=" .. tostring(os.time())))()
		]], BotConfig.BotUrl)
		pcall(function() qot(code) end)
	end
end

local function isBlocked773(jobId)
	local exp = blocked773[jobId]
	if not exp then return false end
	if os.time() > exp then
		blocked773[jobId] = nil
		return false
	end
	return true
end

local function hopServer()
	if hopping then
		warn("[BOT] Hop skipped: already hopping")
		return
	end
	local now = os.time()
	if (now - lastTpAttempt) < BotConfig.TeleportCooldown then
		warn("[BOT] Hop skipped: cooldown", BotConfig.TeleportCooldown - (now - lastTpAttempt))
		return
	end

	hopping = true
	lastTpAttempt = now

	local currentPlace = tonumber(game.PlaceId)
	local currentJob = tostring(game.JobId or "")
	if currentJob ~= "" then
		visited[currentJob] = now
		saveVisited()
	end

	local targetPlace = isAllowedPlace(currentPlace) and currentPlace or BotConfig.FallbackSeaPlaceId
	if consecutive773 >= 2 then
		consecutive773 = 0
		targetPlace = (currentPlace == BotConfig.FallbackSeaPlaceId) and 2753915549 or BotConfig.FallbackSeaPlaceId
	end

	local apiUrl = string.format(
		"https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=%d",
		targetPlace,
		BotConfig.MaxServersPerFetch
	)
	local data = httpGetJson(apiUrl)
	if not data or type(data.data) ~= "table" then
		warn("[BOT] Servers API returned nil/invalid for place", targetPlace)
		armNextRun()
		local ok, err = pcall(function()
			TeleportService:Teleport(targetPlace, player)
		end)
		warn("[BOT] Fallback Teleport:", ok, err)
		task.delay(15, function() hopping = false end)
		return
	end

	for _, srv in ipairs(data.data) do
		local id = tostring(srv.id or "")
		local playing = tonumber(srv.playing) or 0
		local maxPlayers = tonumber(srv.maxPlayers) or 0
		if id ~= "" and id ~= currentJob and not visited[id] and not isBlocked773(id) and playing >= 1 and playing < maxPlayers then
			armNextRun()
			local ok, err = pcall(function()
				TeleportService:TeleportToPlaceInstance(targetPlace, id, player)
			end)
			warn("[BOT] Try instance:", id, "ok=", ok, "err=", err)
			if ok then
				task.delay(15, function() hopping = false end)
				return
			end
		end
	end

	warn("[BOT] No candidate JobId -> fallback Sea Teleport", targetPlace)
	armNextRun()
	local ok, err = pcall(function()
		TeleportService:Teleport(targetPlace, player)
	end)
	warn("[BOT] Sea Teleport:", ok, err)
	task.delay(15, function() hopping = false end)
end

TeleportService.TeleportInitFailed:Connect(function(plr, result, errCode)
	if plr ~= player then return end
	hopping = false
	queuedOnce = false
	local codeStr = tostring(errCode or "")
	local jobId = tostring(game.JobId or "")
	warn("[BOT] TP failed:", tostring(result), codeStr)
	if codeStr == "773" or string.find(tostring(result), "Restricted", 1, true) then
		consecutive773 += 1
		if jobId ~= "" then
			blocked773[jobId] = os.time() + 1800
		end
	end
end)

loadVisited()

task.spawn(function()
	if not game:IsLoaded() then game.Loaded:Wait() end
	player:WaitForChild("PlayerGui", 15)
	print("[BOT] Started in", game.PlaceId, game.JobId)
	task.wait(BotConfig.ScanDelay)

	local fruits = scanServerFruits()
	local ok, code = sendReport(fruits)
	warn("[BOT] Report:", ok, code, "Fruits:", table.concat(fruits, ", "))

	while true do
		task.wait(BotConfig.HopDelay)
		hopServer()
	end
end)
