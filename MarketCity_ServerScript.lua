-- ============================================================
--  MARKET CITY — ServerScript
--  Place this inside ServerScriptService in Roblox Studio
-- ============================================================

local HttpService   = game:GetService("HttpService")
local TweenService  = game:GetService("TweenService")
local RunService    = game:GetService("RunService")
local Lighting      = game:GetService("Lighting")

-- !! REPLACE THIS with your Render.com URL after deploying !!
local SERVER_URL = "https://your-app-name.onrender.com/market"

local POLL_INTERVAL = 30  -- seconds between fetches

-- ============================================================
--  BUILDING LAYOUT
--  Each ticker maps to a Part (building) in the Workspace.
--  Name your Parts exactly: "Building_AAPL", "Building_TSLA" etc.
-- ============================================================
local TICKERS = {
    "AAPL", "TSLA", "NKE", "NFLX",
    "GOOGL", "META", "SPOT", "DIS", "GME", "AMZN"
}

-- Colours in BrickColor / Color3 form
local BULLISH_COLOR = Color3.fromRGB(50,  205, 50)   -- green
local BEARISH_COLOR = Color3.fromRGB(220, 50,  50)   -- red
local NEUTRAL_COLOR = Color3.fromRGB(180, 180, 180)  -- grey

-- ============================================================
--  HELPERS
-- ============================================================

local function getBuilding(ticker)
    return workspace:FindFirstChild("Building_" .. ticker)
end

-- Smoothly resize a building to a new height
local function tweenHeight(building, targetHeight)
    local goal = { Size = Vector3.new(
        building.Size.X,
        targetHeight,
        building.Size.Z
    )}
    -- Keep base on the ground: move Y position up by half the height delta
    local baseY   = building.Position.Y - building.Size.Y / 2
    local goalPos = Vector3.new(
        building.Position.X,
        baseY + targetHeight / 2,
        building.Position.Z
    )
    local posGoal = { Position = goalPos }

    local info = TweenInfo.new(2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    TweenService:Create(building, info, goal):Play()
    TweenService:Create(building, info, posGoal):Play()
end

-- Set building colour smoothly
local function tweenColor(building, color)
    local info = TweenInfo.new(1.5, Enum.EasingStyle.Linear)
    TweenService:Create(building, info, { Color = color }):Play()
end

-- Update the price label on a building (BillboardGui named "PriceLabel")
local function updateLabel(building, stockData)
    local billboard = building:FindFirstChild("PriceLabel")
    if not billboard then return end

    local nameLabel   = billboard:FindFirstChild("CompanyName")
    local priceLabel  = billboard:FindFirstChild("Price")
    local changeLabel = billboard:FindFirstChild("Change")

    if nameLabel  then nameLabel.Text  = stockData.name end
    if priceLabel then priceLabel.Text = "$" .. tostring(stockData.price) end

    if changeLabel then
        local pct  = stockData.changePct
        local sign = pct >= 0 and "▲ +" or "▼ "
        changeLabel.Text      = sign .. tostring(pct) .. "%"
        changeLabel.TextColor3 = pct >= 0 and BULLISH_COLOR or BEARISH_COLOR
    end
end

-- ============================================================
--  VISUAL EVENTS
-- ============================================================

local function triggerEarthquake(building)
    -- Rapidly shake the building position
    local originalPos = building.Position
    for i = 1, 20 do
        local shake = Vector3.new(
            math.random(-2, 2),
            math.random(-1, 1),
            math.random(-2, 2)
        )
        building.Position = originalPos + shake
        task.wait(0.05)
    end
    building.Position = originalPos
end

local function triggerFire(building)
    -- Remove old fire first
    local oldFire = building:FindFirstChildOfClass("Fire")
    if oldFire then oldFire:Destroy() end

    local fire = Instance.new("Fire")
    fire.Heat  = 10
    fire.Size  = 8
    fire.Color = Color3.fromRGB(255, 80, 0)
    fire.SecondaryColor = Color3.fromRGB(255, 200, 0)
    fire.Parent = building

    -- Auto-extinguish after 15 seconds
    task.delay(15, function()
        if fire and fire.Parent then fire:Destroy() end
    end)
end

local function triggerStorm()
    -- Darken the sky
    local originalBrightness = Lighting.Brightness
    Lighting.Brightness = 0.3
    Lighting.Atmosphere.Density = 0.6
    Lighting.ClockTime = 14  -- overcast afternoon

    task.delay(20, function()
        TweenService:Create(Lighting, TweenInfo.new(5), {
            Brightness = originalBrightness,
        }):Play()
        Lighting.Atmosphere.Density = 0.3
    end)
end

local function triggerGoldenGlow(building)
    -- Remove old sparkles
    local old = building:FindFirstChildOfClass("SelectionBox")
    if old then old:Destroy() end

    -- Add sparkles
    local sparkles = Instance.new("Sparkles")
    sparkles.SparkleColor = Color3.fromRGB(255, 215, 0)
    sparkles.Parent = building

    -- Golden point light
    local light = Instance.new("PointLight")
    light.Color      = Color3.fromRGB(255, 200, 50)
    light.Brightness = 3
    light.Range      = 30
    light.Parent     = building

    task.delay(10, function()
        if sparkles and sparkles.Parent then sparkles:Destroy() end
        if light and light.Parent then light:Destroy() end
    end)
end

local function triggerConfetti(building)
    -- Simple particle burst using ParticleEmitter
    local existing = building:FindFirstChild("ConfettiEmitter")
    if existing then existing:Destroy() end

    local emitter = Instance.new("ParticleEmitter")
    emitter.Name          = "ConfettiEmitter"
    emitter.Rate          = 50
    emitter.Lifetime      = NumberRange.new(2, 4)
    emitter.Speed         = NumberRange.new(10, 25)
    emitter.SpreadAngle   = Vector2.new(45, 45)
    emitter.Color         = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 0)),
        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(0, 255, 100)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(0, 150, 255)),
    })
    emitter.Parent = building

    task.delay(5, function()
        if emitter and emitter.Parent then
            emitter.Rate = 0
            task.delay(4, function()
                if emitter and emitter.Parent then emitter:Destroy() end
            end)
        end
    end)
end

local function clearEffects(building)
    for _, child in ipairs(building:GetChildren()) do
        if child:IsA("Fire") or child:IsA("Sparkles")
        or child:IsA("PointLight") or child:IsA("ParticleEmitter") then
            child:Destroy()
        end
    end
end

-- ============================================================
--  PROCESS ONE STOCK
-- ============================================================

local function processStock(ticker, stockData)
    local building = getBuilding(ticker)
    if not building then
        warn("⚠️  No building found for " .. ticker .. " — name it Building_" .. ticker)
        return
    end

    -- 1. Resize building
    tweenHeight(building, stockData.buildingHeight)

    -- 2. Colour based on performance
    local pct = stockData.changePct
    if pct > 1 then
        tweenColor(building, BULLISH_COLOR)
    elseif pct < -1 then
        tweenColor(building, BEARISH_COLOR)
    else
        tweenColor(building, NEUTRAL_COLOR)
    end

    -- 3. Update price label
    updateLabel(building, stockData)

    -- 4. Clear old effects then apply new ones
    clearEffects(building)

    local events = stockData.events
    local stormTriggered = false

    for _, event in ipairs(events) do
        if event == "EARTHQUAKE" then
            task.spawn(function() triggerEarthquake(building) end)

        elseif event == "FIRE" then
            task.spawn(function() triggerFire(building) end)

        elseif event == "STORM" and not stormTriggered then
            stormTriggered = true
            task.spawn(triggerStorm)

        elseif event == "GOLDEN_GLOW" then
            task.spawn(function() triggerGoldenGlow(building) end)

        elseif event == "CONFETTI" then
            task.spawn(function() triggerConfetti(building) end)
        end
    end
end

-- ============================================================
--  MAIN POLL LOOP
-- ============================================================

local function fetchAndUpdate()
    print("🌐 Fetching market data...")

    local ok, response = pcall(function()
        return HttpService:GetAsync(SERVER_URL, true)
    end)

    if not ok then
        warn("❌ HTTP request failed: " .. tostring(response))
        return
    end

    local parsed, parseErr = pcall(function()
        return HttpService:JSONDecode(response)
    end)

    if not parsed then
        warn("❌ JSON parse failed: " .. tostring(parseErr))
        return
    end

    local body = parseErr  -- pcall returns (bool, result), so result is in 2nd var
    if not body.ok then
        warn("❌ Server returned error: " .. tostring(body.error))
        return
    end

    print("✅ Got data for " .. #TICKERS .. " companies")

    for _, ticker in ipairs(TICKERS) do
        local stockData = body.data[ticker]
        if stockData then
            task.spawn(function()
                processStock(ticker, stockData)
            end)
        end
    end
end

-- Run immediately on start, then every POLL_INTERVAL seconds
fetchAndUpdate()

while true do
    task.wait(POLL_INTERVAL)
    fetchAndUpdate()
end
