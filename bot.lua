local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")

local player = Players.LocalPlayer

print("[BOT] Booting script...")

local BotConfig = {
	BotUrl = "https://raw.githubusercontent.com/XXX3MKXXX/blox-hub/main/bot.lua",
	ReportUrl = "https://blox-hub.onrender.com/api/reports",
	ApiKey = "6c930663a6b27bdc3af7d89ae4797586",
	ScanDelay = 4,
	HopDelay = 18,
	WatchdogTimeout = 18,
	TeleportCooldown = 16,
	MaxPagesPerHop = 4,
	VisitedFile = "bloxhub_visited_servers.json",
	SendEmptyServerHeartbeat = true,
	SeaCycle = {
		4442272183, -- Sea 2
		7449423635, -- Sea 3
		2753915549, -- Sea 1
	},
	AllowedPlaces = {
		[2753915549] = true,
		[4442272183] = true,
		[7449423635] = true,
	},
}

local visited = {}
local blocked773 = {}
local hopping = false
local lastTpAttempt = 0
local lastCandidateJobId = ""
local consecutiveFail = 0
local seaIndex = 1
local cursorToken = ""
local watchdogToken = 0

local function loadVisited()
	if type(isfile) == "function" and type(readfile) == "function" then
		pcall(function()
			if isfile(BotConfig.VisitedFile) then
				local decoded = HttpService:JSONDecode(readfile(BotConfig.VisitedFile))
				if type(decoded) == "table" then
					visited = decoded
				end
			end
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
		or (getgenv and getgenv().request)
		or request
		or http_request
end

local function httpGetJson(url)
	local ok, raw = pcall(function()
		return game:HttpGet(url, true)
	end)
	if not ok then
		ok, raw = pcall(function()
			return game:HttpGet(url)
		end)
	end
	if ok and type(raw) == "string" and #raw > 0 then
		local decOk, data = pcall(function()
			return HttpService:JSONDecode(raw)
		end)
		if decOk and type(data) == "table" then
			return data
		end
	end

	local req = getRequestFn()
	if type(req) == "function" then
		local rOk, resp = pcall(function()
			return req({ Url = url, Method = "GET" })
		end)
		if rOk and resp and type(resp.Body) == "string" and #resp.Body > 0 then
			local decOk, data = pcall(function()
				return HttpService:JSONDecode(resp.Body)
			end)
			if decOk and type(data) == "table" then
				return data
			end
		end
	end
	return nil
end

local function sendReport(fruits)
	local jobId = tostring(game.JobId or "")
	if jobId == "" then
		return false, 0
	end
	if #fruits == 0 and not BotConfig.SendEmptyServerHeartbeat then
		return false, 0
	end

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
			return req({
				Url = BotConfig.ReportUrl,
				Method = "POST",
				Headers = headers,
				Body = payload,
			})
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

local function normalizeFruitName(raw)
	return tostring(raw or "")
		:gsub("%s*[Ff]ruit%s*$", "")
		:gsub("^%s+", "")
		:gsub("%s+$", "")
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
	local qot = queue_on_teleport
		or (syn and syn.queue_on_teleport)
		or (fluxus and fluxus.queue_on_teleport)
		or (getgenv and getgenv().queue_on_teleport)
	if type(qot) == "function" then
		local code = string.format([[
			if not game:IsLoaded() then game.Loaded:Wait() end
			task.wait(3)
			local ok, src = pcall(function() return game:HttpGet("%s?v=" .. tostring(os.time()), true) end)
			if ok and type(src) == "string" and #src > 0 then
				local fn, err = loadstring(src)
				if fn then fn() else warn("[BOT] Re-load syntax err:", err) end
			end
		]], BotConfig.BotUrl)
		pcall(function()
			qot(code)
		end)
	end
end

local function isBlocked773(jobId)
	local exp = blocked773[jobId]
	if not exp then
		return false
	end
	if os.time() > exp then
		blocked773[jobId] = nil
		return false
	end
	return true
end

local function nextSeaInCycle(excludePlaceId)
	for _ = 1, #BotConfig.SeaCycle do
		local id = BotConfig.SeaCycle[seaIndex]
		seaIndex += 1
		if seaIndex > #BotConfig.SeaCycle then
			seaIndex = 1
		end
		if id ~= excludePlaceId then
			return id
		end
	end
	return BotConfig.SeaCycle[1]
end

local function startWatchdog(startJobId, targetSea)
	watchdogToken += 1
	local token = watchdogToken
	task.delay(BotConfig.WatchdogTimeout, function()
		if token ~= watchdogToken then
			return
		end
		if tostring(game.JobId or "") == startJobId then
			hopping = false
			consecutiveFail += 1
			if lastCandidateJobId ~= "" then
				blocked773[lastCandidateJobId] = os.time() + 3600
				visited[lastCandidateJobId] = true
				saveVisited()
				lastCandidateJobId = ""
			end
			warn("[BOT] Watchdog: JobId unchanged -> Sea TP", targetSea)
			armNextRun()
			local ok, err = pcall(function()
				TeleportService:Teleport(targetSea, player)
			end)
			warn("[BOT] Watchdog Sea TP result:", ok, err)
		end
	end)
end

local function hopServer(forceSeaJump)
	if hopping then
		return
	end
	local now = os.time()
	if not forceSeaJump and (now - lastTpAttempt) < BotConfig.TeleportCooldown then
		return
	end

	hopping = true
	lastTpAttempt = now

	local currentPlace = tonumber(game.PlaceId) or 0
	local currentJob = tostring(game.JobId or "")
	if currentJob ~= "" then
		visited[currentJob] = true
		saveVisited()
	end

	local inAllowed = BotConfig.AllowedPlaces[currentPlace] == true
	local targetSea = nextSeaInCycle(currentPlace)

	if forceSeaJump or not inAllowed or consecutiveFail >= 2 then
		consecutiveFail = 0
		cursorToken = ""
		armNextRun()
		local ok, err = pcall(function()
			TeleportService:Teleport(targetSea, player)
		end)
		warn("[BOT] Sea TP ->", targetSea, "ok=", ok, "err=", err)
		startWatchdog(currentJob, nextSeaInCycle(targetSea))
		task.delay(12, function()
			hopping = false
		end)
		return
	end

	for _ = 1, BotConfig.MaxPagesPerHop do
		local url = string.format(
			"https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Desc&limit=100%s",
			currentPlace,
			cursorToken ~= "" and ("&cursor=" .. HttpService:UrlEncode(cursorToken)) or ""
		)
		local data = httpGetJson(url)
		if not data or type(data.data) ~= "table" then
			break
		end

		cursorToken = tostring(data.nextPageCursor or "")

		for _, srv in ipairs(data.data) do
			local id = tostring(srv.id or "")
			local playing = tonumber(srv.playing) or 0
			local maxPlayers = tonumber(srv.maxPlayers) or 0
			if id ~= "" and id ~= currentJob and not visited[id] and not isBlocked773(id) and playing >= 2 and playing < maxPlayers then
				lastCandidateJobId = id
				armNextRun()
				local ok, err = pcall(function()
					TeleportService:TeleportToPlaceInstance(currentPlace, id, player)
				end)
				warn("[BOT] Hop instance:", id, "ok=", ok, "err=", err)
				if ok then
					startWatchdog(currentJob, targetSea)
					task.delay(12, function()
						hopping = false
					end)
					return
				end
			end
		end

		if cursorToken == "" then
			break
		end
	end

	visited = {}
	saveVisited()
	cursorToken = ""
	hopping = false
	hopServer(true)
end

TeleportService.TeleportInitFailed:Connect(function(plr, result, errCode)
	if plr ~= player then
		return
	end
	watchdogToken += 1
	hopping = false
	consecutiveFail += 1
	local codeStr = tostring(errCode or "")
	if lastCandidateJobId ~= "" then
		blocked773[lastCandidateJobId] = os.time() + 3600
		visited[lastCandidateJobId] = true
		saveVisited()
		lastCandidateJobId = ""
	end
	warn("[BOT] TP failed:", tostring(result), codeStr, "fails=", consecutiveFail)
	task.delay(3, function()
		hopServer(consecutiveFail >= 2)
	end)
end)

loadVisited()

task.spawn(function()
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	if player then
		player:WaitForChild("PlayerGui", 15)
	end
	print("[BOT] Started in", game.PlaceId, game.JobId)
	task.wait(BotConfig.ScanDelay)

	local fruits = scanServerFruits()
	local ok, code = sendReport(fruits)
	warn("[BOT] Report:", ok, code, "Fruits:", table.concat(fruits, ", "))

	while true do
		task.wait(BotConfig.HopDelay)
		hopServer(false)
	end
end)
