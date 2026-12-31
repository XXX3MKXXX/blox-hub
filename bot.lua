local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")

local player = Players.LocalPlayer

local HopConfig = {
	HopEverySeconds = 75,
	MinPlayers = 2,
	MaxPlayers = 10,
	HubUrl = "https://raw.githubusercontent.com/XXX3MKXXX/blox-hub/main/hub.lua",
}

-- 1. تشغيل hub.lua تلقائياً للفحص والإبلاغ
pcall(function()
	loadstring(game:HttpGet(HopConfig.HubUrl))()
end)

-- 2. منع الفصل بسبب الخمول (Anti-AFK)
player.Idled:Connect(function()
	pcall(function()
		local vu = game:GetService("VirtualUser")
		vu:CaptureController()
		vu:ClickButton2(Vector2.new())
	end)
end)

-- 3. تغيير السيرفر تلقائياً
local visitedJobs = { [tostring(game.JobId)] = true }

local function fetchServers(cursor)
	local url = string.format(
		"https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100%s",
		game.PlaceId,
		cursor and ("&cursor=" .. cursor) or ""
	)
	local ok, raw = pcall(function()
		return game:HttpGet(url)
	end)
	if not ok or type(raw) ~= "string" then return nil end
	local dOk, data = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	return dOk and data or nil
end

local function hopServer()
	local cursor = nil
	for _ = 1, 5 do
		local page = fetchServers(cursor)
		if not page or type(page.data) ~= "table" then break end

		for _, srv in ipairs(page.data) do
			local id = tostring(srv.id or "")
			local playing = tonumber(srv.playing or 0)
			local maxPlayers = tonumber(srv.maxPlayers or 12)
			if id ~= "" and not visitedJobs[id] and playing >= HopConfig.MinPlayers and playing < math.min(maxPlayers, HopConfig.MaxPlayers) then
				visitedJobs[id] = true
				local ok = pcall(function()
					TeleportService:TeleportToPlaceInstance(game.PlaceId, id, player)
				end)
				if ok then return end
			end
		end

		if not page.nextPageCursor then break end
		cursor = page.nextPageCursor
	end
end

task.spawn(function()
	while true do
		task.wait(HopConfig.HopEverySeconds)
		pcall(hopServer)
	end
end)
