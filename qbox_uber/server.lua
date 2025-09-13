-- ============================================================================
-- UBER SYSTEM - COMPLETE ROBUST & SECURE SERVER - QBox Compatible
-- ALL ENHANCEMENTS: Refactored structure, Performance optimization, Security hardening
-- QBox FIXES: Updated exports, database syntax, and compatibility
-- ============================================================================

-- FIXED: QBox Compatible Export - Direct function access
local QBCore = exports.qbx_core

-- ============================================================================
-- 1. SECURITY & VALIDATION MANAGER
-- ============================================================================
local SecurityManager = {
    rateLimits = {},
    limits = {
        requestRide = {window = 30000, max = 5},       -- Increased from 3 to 5 for better UX
        registerDriver = {window = 60000, max = 2},    -- 2 registrations per minute
        acceptRide = {window = 5000, max = 5},         -- 5 accepts per 5s
        locationUpdate = {window = 1000, max = 2},     -- 2 location updates per second
        getStats = {window = 10000, max = 5}           -- 5 stats requests per 10s
    },
    
    init = function(self)
        CreateThread(function()
            while true do
                Wait(300000) -- 5 minutes
                self:cleanupRateLimits()
            end
        end)
        print("[UBER] Security Manager initialized")
    end,
    
    checkRateLimit = function(self, playerId, action)
        local limit = self.limits[action]
        if not limit then return true end
        
        local currentTime = GetGameTimer()
        local playerLimits = self.rateLimits[playerId] or {}
        local actionData = playerLimits[action] or {requests = {}}
        
        -- Remove old requests outside window
        local validRequests = {}
        for _, timestamp in ipairs(actionData.requests) do
            if currentTime - timestamp <= limit.window then
                table.insert(validRequests, timestamp)
            end
        end
        
        -- Check if under limit
        if #validRequests >= limit.max then
            print("[UBER] Rate limit exceeded for player " .. playerId .. " action: " .. action)
            return false
        end
        
        -- Add current request
        table.insert(validRequests, currentTime)
        
        -- Update storage
        if not self.rateLimits[playerId] then
            self.rateLimits[playerId] = {}
        end
        self.rateLimits[playerId][action] = {requests = validRequests}
        
        return true
    end,
    
    cleanupRateLimits = function(self)
        local currentTime = GetGameTimer()
        local cleaned = 0
        
        for playerId, playerLimits in pairs(self.rateLimits) do
            local hasActiveLimit = false
            
            for action, actionData in pairs(playerLimits) do
                local limit = self.limits[action]
                if limit then
                    local validRequests = {}
                    for _, timestamp in ipairs(actionData.requests) do
                        if currentTime - timestamp <= limit.window then
                            table.insert(validRequests, timestamp)
                            hasActiveLimit = true
                        end
                    end
                    
                    if #validRequests > 0 then
                        playerLimits[action] = {requests = validRequests}
                    else
                        playerLimits[action] = nil
                    end
                end
            end
            
            if not hasActiveLimit then
                self.rateLimits[playerId] = nil
                cleaned = cleaned + 1
            end
        end
        
        if cleaned > 0 then
            print("[UBER] Security cleanup: " .. cleaned .. " player rate limits cleared")
        end
    end,
    
    validateCoordinates = function(self, coords)
        if type(coords) ~= "vector3" and type(coords) ~= "table" then
            return false
        end
        
        if not coords.x or not coords.y or not coords.z then
            return false
        end
        
        -- Check reasonable coordinate bounds
        if coords.x < -10000 or coords.x > 10000 or 
           coords.y < -10000 or coords.y > 10000 or 
           coords.z < -500 or coords.z > 2000 then
            return false
        end
        
        return true
    end,
    
    validateRideId = function(self, rideId)
        if type(rideId) ~= "string" then return false end
        if #rideId > 50 then return false end
        if not string.match(rideId, "^[a-zA-Z0-9_]+$") then return false end
        return true
    end,
    
    validateVehicleModel = function(self, model)
        if type(model) ~= "string" then return false end
        if #model > 30 then return false end
        if not string.match(model, "^[a-zA-Z0-9_]+$") then return false end
        
        -- Check against allowed vehicles
        for _, vehicle in pairs(Config.TaxiVeh) do
            if vehicle.model == model then
                return true
            end
        end
        return false
    end,
    
    sanitizeInput = function(self, input, maxLength)
        if type(input) ~= "string" then return "" end
        local sanitized = string.gsub(input, "[^%w%s%-_]", "")
        if maxLength and #sanitized > maxLength then
            sanitized = string.sub(sanitized, 1, maxLength)
        end
        return sanitized
    end
}

-- ============================================================================
-- 2. RETRY MECHANISM MANAGER
-- ============================================================================
local RetryManager = {
    maxRetries = 3,
    retryDelay = 1000,
    
    executeWithRetry = function(self, operation, operationName, ...)
        local args = {...}
        local attempt = 1
        
        local function attemptOperation()
            local success, result = pcall(operation, table.unpack(args))
            
            if success then
                if attempt > 1 then
                    print("[UBER] " .. operationName .. " succeeded on attempt " .. attempt)
                end
                return result
            else
                print("[UBER] " .. operationName .. " failed on attempt " .. attempt .. ": " .. tostring(result))
                
                if attempt < self.maxRetries then
                    attempt = attempt + 1
                    local delay = self.retryDelay * (attempt - 1)
                    
                    CreateThread(function()
                        Wait(delay)
                        attemptOperation()
                    end)
                else
                    print("[UBER] " .. operationName .. " failed after " .. self.maxRetries .. " attempts")
                    self:handleFinalFailure(operationName, args)
                    return nil
                end
            end
        end
        
        return attemptOperation()
    end,
    
    handleFinalFailure = function(self, operationName, args)
        local errorData = {
            operation = operationName,
            timestamp = os.time(),
            args = args
        }
        print("[UBER] CRITICAL: Final failure logged for " .. operationName)
    end
}

-- ============================================================================
-- 3. BACKUP SYSTEMS MANAGER
-- ============================================================================
local BackupManager = {
    fallbackData = {
        earnings = {},
        sessions = {},
        lastSync = 0
    },
    
    storeEarningsBackup = function(self, citizenId, rideType, earnings)
        if not self.fallbackData.earnings[citizenId] then
            self.fallbackData.earnings[citizenId] = {total = 0, rides = 0}
        end
        
        self.fallbackData.earnings[citizenId].total = self.fallbackData.earnings[citizenId].total + earnings
        self.fallbackData.earnings[citizenId].rides = self.fallbackData.earnings[citizenId].rides + 1
        
        print("[UBER] Earnings stored in backup system for " .. citizenId)
    end,
    
    syncBackupToDatabase = function(self)
        if next(self.fallbackData.earnings) == nil then return end
        
        print("[UBER] Syncing backup data to database...")
        local synced = 0
        
        for citizenId, data in pairs(self.fallbackData.earnings) do
            RetryManager:executeWithRetry(
                function()
                    MySQL.insert('INSERT INTO uber_earnings (citizenid, ride_type, earnings) VALUES (?, ?, ?)', {
                        citizenId,
                        'backup',
                        data.total
                    })
                end,
                "backup_sync_" .. citizenId
            )
            synced = synced + 1
        end
        
        self.fallbackData.earnings = {}
        self.fallbackData.lastSync = os.time()
        
        print("[UBER] Backup sync completed: " .. synced .. " records")
    end,
    
    getBackupStats = function(self, citizenId)
        local backup = self.fallbackData.earnings[citizenId]
        if backup then
            return {
                total_earnings = backup.total,
                total_rides = backup.rides,
                player_rides = 0,
                npc_rides = backup.rides,
                last_ride_date = 'Recent (Backup)'
            }
        end
        return nil
    end
}

-- ============================================================================
-- 4. MEMORY MANAGER
-- ============================================================================
local MemoryManager = {
    limits = {
        maxSessionHistory = 100,
        maxRideHistory = 50,
        sessionRetentionHours = 24,
        rideRetentionHours = 6
    },
    
    storage = {
        completedSessions = {},
        completedRides = {},
        sessionCounter = 1
    },
    
    init = function(self)
        CreateThread(function()
            while true do
                Wait(300000) -- 5 minutes
                self:performCleanup()
            end
        end)
        print("[UBER] Memory Manager initialized")
    end,
    
    performCleanup = function(self)
        local currentTime = os.time()
        local cleaned = {sessions = 0, rides = 0}
        
        -- Clean old sessions
        local sessionCutoff = currentTime - (self.limits.sessionRetentionHours * 3600)
        for sessionId, session in pairs(self.storage.completedSessions) do
            if session.endTime and session.endTime < sessionCutoff then
                self.storage.completedSessions[sessionId] = nil
                cleaned.sessions = cleaned.sessions + 1
            end
        end
        
        -- Clean old rides
        local rideCutoff = currentTime - (self.limits.rideRetentionHours * 3600)
        for rideId, ride in pairs(self.storage.completedRides) do
            if ride.completedAt < rideCutoff then
                self.storage.completedRides[rideId] = nil
                cleaned.rides = cleaned.rides + 1
            end
        end
        
        -- Enforce limits
        self:enforceSessionLimit()
        self:enforceRideLimit()
        
        if cleaned.sessions > 0 or cleaned.rides > 0 then
            print(string.format("[UBER] Memory cleanup: %d sessions, %d rides removed", 
                cleaned.sessions, cleaned.rides))
        end
    end,
    
    enforceSessionLimit = function(self)
        local sessions = {}
        for id, session in pairs(self.storage.completedSessions) do
            table.insert(sessions, {id = id, endTime = session.endTime or 0})
        end
        
        if #sessions > self.limits.maxSessionHistory then
            table.sort(sessions, function(a, b) return a.endTime > b.endTime end)
            
            for i = self.limits.maxSessionHistory + 1, #sessions do
                self.storage.completedSessions[sessions[i].id] = nil
            end
        end
    end,
    
    enforceRideLimit = function(self)
        local rides = {}
        for id, ride in pairs(self.storage.completedRides) do
            table.insert(rides, {id = id, completedAt = ride.completedAt})
        end
        
        if #rides > self.limits.maxRideHistory then
            table.sort(rides, function(a, b) return a.completedAt > b.completedAt end)
            
            for i = self.limits.maxRideHistory + 1, #rides do
                self.storage.completedRides[rides[i].id] = nil
            end
        end
    end,
    
    storeCompletedSession = function(self, sessionData)
        local sessionId = 'session_' .. self.storage.sessionCounter
        self.storage.sessionCounter = self.storage.sessionCounter + 1
        
        sessionData.endTime = os.time()
        self.storage.completedSessions[sessionId] = sessionData
    end,
    
    storeCompletedRide = function(self, rideData)
        rideData.completedAt = os.time()
        self.storage.completedRides[rideData.id] = rideData
    end,
    
    -- FIXED: Add missing memory usage function
    getMemoryUsage = function(self)
        return {
            completedSessions = self:countTable(self.storage.completedSessions),
            completedRides = self:countTable(self.storage.completedRides)
        }
    end,
    
    countTable = function(self, t)
        local count = 0
        for _ in pairs(t) do count = count + 1 end
        return count
    end
}

-- ============================================================================
-- 5. STATISTICS CACHE
-- ============================================================================
local StatisticsCache = {
    cache = {},
    cacheTimeout = 300, -- 5 minutes
    
    getCachedStats = function(self, citizenId, callback)
        local cached = self.cache[citizenId]
        local currentTime = os.time()
        
        if cached and (currentTime - cached.timestamp) < self.cacheTimeout then
            callback(cached.data)
            return true
        end
        
        return false
    end,
    
    setCachedStats = function(self, citizenId, stats)
        self.cache[citizenId] = {
            data = stats,
            timestamp = os.time()
        }
    end,
    
    invalidateCache = function(self, citizenId)
        self.cache[citizenId] = nil
    end,
    
    clearExpiredCache = function(self)
        local currentTime = os.time()
        local cleared = 0
        
        for citizenId, cached in pairs(self.cache) do
            if (currentTime - cached.timestamp) >= self.cacheTimeout then
                self.cache[citizenId] = nil
                cleared = cleared + 1
            end
        end
        
        if cleared > 0 then
            print("[UBER] Statistics cache: " .. cleared .. " expired entries cleared")
        end
    end,
    
    init = function(self)
        CreateThread(function()
            while true do
                Wait(600000) -- 10 minutes
                self:clearExpiredCache()
            end
        end)
        print("[UBER] Statistics Cache initialized")
    end
}

-- ============================================================================
-- 6. DATABASE MODULE WITH BATCHING AND RETRY - QBox Compatible
-- ============================================================================
local Database = {
    initialized = false,
    batchQueue = {},
    batchSize = 10,
    batchTimeout = 30000,
    lastFlush = 0,
    connectionHealth = {
        lastSuccess = 0,
        consecutiveFailures = 0,
        maxFailures = 5
    },
    
    init = function(self)
        if self.initialized then return end
        
        print("[UBER] Initializing database with QBox compatibility...")
        
        RetryManager:executeWithRetry(
            function()
                local queries = {
                    [[
                        CREATE TABLE IF NOT EXISTS uber_earnings (
                            id int(11) NOT NULL AUTO_INCREMENT,
                            citizenid varchar(50) NOT NULL,
                            ride_type enum('player','npc','backup') NOT NULL DEFAULT 'player',
                            earnings int(11) NOT NULL,
                            ride_time timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
                            PRIMARY KEY (id),
                            KEY citizenid (citizenid),
                            KEY ride_time (ride_time)
                          ) ENGINE=InnoDB AUTO_INCREMENT=1 DEFAULT CHARSET=utf8mb4;
                    ]],
                    [[
                        CREATE VIEW IF NOT EXISTS uber_driver_stats AS
                        SELECT 
                            citizenid,
                            COUNT(*) as total_rides,
                            SUM(earnings) as total_earnings,
                            COUNT(CASE WHEN ride_type = 'player' THEN 1 END) as player_rides,
                            COUNT(CASE WHEN ride_type = 'npc' THEN 1 END) as npc_rides,
                            DATE(MAX(ride_time)) as last_ride_date
                        FROM uber_earnings 
                        GROUP BY citizenid;
                    ]]
                }
                
                -- FIXED: QBox Compatible Database Query Execution
                for i, query in pairs(queries) do 
                    print("[UBER] Executing database query " .. i)
                    local cleanQuery = query:gsub("^%s*(.-)%s*$", "%1")
                    MySQL.query(cleanQuery, {}, function(result)
                        if result then
                            print("[UBER] Database query " .. i .. " executed successfully")
                        else
                            print("[UBER] Database query " .. i .. " failed")
                        end
                    end)
                end
                
                self.connectionHealth.lastSuccess = os.time()
                self.connectionHealth.consecutiveFailures = 0
            end,
            "database_initialization"
        )
        
        self:startBatchProcessor()
        self:startHealthMonitor()
        
        self.initialized = true
        print("[UBER] Database initialization completed")
    end,
    
    startHealthMonitor = function(self)
        CreateThread(function()
            while true do
                Wait(60000) -- Check every minute
                
                if self.connectionHealth.consecutiveFailures >= self.connectionHealth.maxFailures then
                    print("[UBER] Database connection unhealthy, attempting recovery...")
                    
                    RetryManager:executeWithRetry(
                        function()
                            MySQL.query('SELECT 1', {}, function(result)
                                if result then
                                    self.connectionHealth.consecutiveFailures = 0
                                    self.connectionHealth.lastSuccess = os.time()
                                    print("[UBER] Database connection restored")
                                    
                                    BackupManager:syncBackupToDatabase()
                                end
                            end)
                        end,
                        "database_health_check"
                    )
                end
            end
        end)
    end,
    
    startBatchProcessor = function(self)
        CreateThread(function()
            while true do
                Wait(self.batchTimeout)
                self:flushBatch()
            end
        end)
        
        CreateThread(function()
            while true do
                Wait(5000)
                if #self.batchQueue >= self.batchSize then
                    self:flushBatch()
                end
            end
        end)
    end,
    
    queueEarnings = function(self, citizenId, rideType, earnings)
        if not Config.EarningsSystem.enabled or not Config.EarningsSystem.trackInDatabase then 
            return 
        end
        
        table.insert(self.batchQueue, {
            citizenid = citizenId,
            ride_type = rideType,
            earnings = earnings,
            queued_at = os.time()
        })
        
        StatisticsCache:invalidateCache(citizenId)
    end,
    
    flushBatch = function(self)
        if #self.batchQueue == 0 then return end
        
        local batch = {}
        for i, earning in ipairs(self.batchQueue) do
            table.insert(batch, earning)
        end
        self.batchQueue = {}
        
        print("[UBER] Flushing " .. #batch .. " earnings records")
        
        RetryManager:executeWithRetry(
            function()
                for _, earning in ipairs(batch) do
                    MySQL.insert('INSERT INTO uber_earnings (citizenid, ride_type, earnings) VALUES (?, ?, ?)', {
                        earning.citizenid,
                        earning.ride_type,
                        earning.earnings
                    }, function(insertId)
                        if insertId then
                            self.connectionHealth.lastSuccess = os.time()
                            self.connectionHealth.consecutiveFailures = 0
                        else
                            self.connectionHealth.consecutiveFailures = self.connectionHealth.consecutiveFailures + 1
                            BackupManager:storeEarningsBackup(earning.citizenid, earning.ride_type, earning.earnings)
                        end
                    end)
                end
            end,
            "batch_flush"
        )
        
        self.lastFlush = os.time()
    end,
    
    saveEarnings = function(self, citizenId, rideType, earnings)
        self:queueEarnings(citizenId, rideType, earnings)
    end,
    
    getDriverStats = function(self, citizenId, callback)
        if StatisticsCache:getCachedStats(citizenId, callback) then
            return
        end
        
        RetryManager:executeWithRetry(
            function()
                MySQL.query('SELECT * FROM uber_driver_stats WHERE citizenid = ?', {citizenId}, function(result)
                    local stats
                    if result and #result > 0 then
                        stats = result[1]
                        self.connectionHealth.lastSuccess = os.time()
                        self.connectionHealth.consecutiveFailures = 0
                    else
                        stats = {
                            total_rides = 0,
                            total_earnings = 0,
                            player_rides = 0,
                            npc_rides = 0,
                            last_ride_date = 'Never'
                        }
                    end
                    
                    -- FIXED: Add error checking for backup stats
                    local backupStats = BackupManager:getBackupStats(citizenId)
                    if backupStats then
                        stats.total_earnings = stats.total_earnings + backupStats.total_earnings
                        stats.total_rides = stats.total_rides + backupStats.total_rides
                        stats.npc_rides = stats.npc_rides + backupStats.npc_rides
                    end
                    
                    StatisticsCache:setCachedStats(citizenId, stats)
                    callback(stats)
                end)
            end,
            "get_driver_stats"
        )
    end,
    
    getTopDrivers = function(self, limit, callback)
        RetryManager:executeWithRetry(
            function()
                MySQL.query('SELECT citizenid, total_earnings, total_rides FROM uber_driver_stats ORDER BY total_earnings DESC LIMIT ?', {limit}, function(result)
                    local topDrivers = {}
                    if result and #result > 0 then
                        local remaining = #result
                        
                        for i, data in ipairs(result) do
                            MySQL.query('SELECT charinfo FROM players WHERE citizenid = ?', {data.citizenid}, function(playerResult)
                                local name = 'Unknown Driver'
                                if playerResult and #playerResult > 0 then
                                    local charinfo = json.decode(playerResult[1].charinfo)
                                    name = charinfo.firstname .. ' ' .. charinfo.lastname
                                end
                                
                                table.insert(topDrivers, {
                                    rank = i,
                                    name = name,
                                    earnings = data.total_earnings,
                                    rides = data.total_rides
                                })
                                
                                remaining = remaining - 1
                                if remaining == 0 then
                                    table.sort(topDrivers, function(a, b) return a.rank < b.rank end)
                                    callback(topDrivers)
                                end
                            end)
                        end
                        
                        self.connectionHealth.lastSuccess = os.time()
                        self.connectionHealth.consecutiveFailures = 0
                    else
                        callback({})
                    end
                end)
            end,
            "get_top_drivers"
        )
    end,
    
    emergencyFlush = function(self)
        if #self.batchQueue > 0 then
            print("[UBER] Emergency flush of " .. #self.batchQueue .. " pending records")
            self:flushBatch()
        end
    end,
    
    getQueueStatus = function(self)
        return {
            queueSize = #self.batchQueue,
            lastFlush = self.lastFlush,
            timeSinceFlush = os.time() - self.lastFlush,
            connectionHealth = self.connectionHealth
        }
    end
}

-- ============================================================================
-- 7. CONFIGURATION VALIDATION
-- ============================================================================
local function ValidateConfig()
    if not Config.RideLocations or #Config.RideLocations == 0 then
        error("[UBER] Config.RideLocations is missing or empty!")
    end
    
    if not Config.NPCCallouts then
        error("[UBER] Config.NPCCallouts is missing!")
    end
    
    print("[UBER] Configuration validated successfully")
end

-- ============================================================================
-- 8. STATE MANAGEMENT
-- ============================================================================
local UberSystem = {
    drivers = {},
    rides = {
        player = {},
        npc = {}
    },
    sessions = {},
    vehicles = {},
    counters = {
        playerRides = 1,
        npcRides = 1
    },
    calloutThreads = {},
    
    addDriver = function(self, playerId, driverData)
        if type(playerId) ~= "number" or not driverData then return false end
        self.drivers[playerId] = driverData
        print("[UBER] Driver " .. playerId .. " added to system")
        return true
    end,
    
    removeDriver = function(self, playerId)
        if self.drivers[playerId] then
            self.drivers[playerId] = nil
            print("[UBER] Driver " .. playerId .. " removed from system")
            return true
        end
        return false
    end,
    
    createRideId = function(self, rideType)
        local counter = rideType == 'player' and 'playerRides' or 'npcRides'
        local id = rideType .. '_ride_' .. self.counters[counter]
        self.counters[counter] = self.counters[counter] + 1
        return id
    end,
    
    findClosestDriver = function(self, pickupCoords)
        local closestDriver = nil
        local closestDistance = math.huge
        
        for playerId, driver in pairs(self.drivers) do
            if driver.available and driver.coords then
                local distance = #(pickupCoords - driver.coords)
                if distance < closestDistance then
                    closestDistance = distance
                    closestDriver = playerId
                end
            end
        end
        
        return closestDriver, closestDistance
    end,
    
    getSystemStatus = function(self)
        return {
            activeDrivers = self:countTable(self.drivers),
            activePlayerRides = self:countTable(self.rides.player),
            activeNPCRides = self:countTable(self.rides.npc),
            activeSessions = self:countTable(self.sessions),
            spawnedVehicles = self:countTable(self.vehicles),
            calloutThreads = self:countTable(self.calloutThreads)
        }
    end,
    
    countTable = function(self, t)
        local count = 0
        for _ in pairs(t) do count = count + 1 end
        return count
    end
}

-- ============================================================================
-- 9. SESSION MANAGER
-- ============================================================================
local SessionManager = {
    initializeSession = function(self, playerId)
        if not UberSystem.sessions[playerId] then
            UberSystem.sessions[playerId] = {
                earnings = 0,
                rides = 0,
                playerRides = 0,
                npcRides = 0,
                startTime = os.time(),
                completedForBonus = 0,  -- Rides completed toward next bonus
                totalBonuses = 0        -- Total bonuses earned this session
            }
        end
    end,
    
    addRideToSession = function(self, playerId, rideType, earnings)
        self:initializeSession(playerId)
        local session = UberSystem.sessions[playerId]
        
        session.earnings = session.earnings + earnings
        session.rides = session.rides + 1
        
        if rideType == 'player' then
            session.playerRides = session.playerRides + 1
        else
            session.npcRides = session.npcRides + 1
        end
        
        -- NEW: Bonus system logic
        if Config.BonusSystem.enabled then
            session.completedForBonus = session.completedForBonus + 1
            
            if session.completedForBonus >= Config.BonusSystem.ridesRequired then
                -- Award bonus
                local Player = exports.qbx_core:GetPlayer(playerId)
                if Player then
                    Player.Functions.AddMoney('cash', Config.BonusSystem.bonusAmount, 'uber-interval-bonus')
                    session.earnings = session.earnings + Config.BonusSystem.bonusAmount
                    session.totalBonuses = session.totalBonuses + 1
                    session.completedForBonus = 0  -- Reset counter
                    
                    -- Notify driver
                    TriggerClientEvent('uber:client:bonusAwarded', playerId, Config.BonusSystem.bonusAmount, session.totalBonuses)
                end
            end
        end
        
        TriggerClientEvent('uber:client:earningsUpdate', playerId, session)
    end,
    
    endSession = function(self, playerId)
        local session = UberSystem.sessions[playerId]
        if not session then return end
        
        if session.rides > 0 then
            local sessionTime = os.time() - session.startTime
            local hours = math.floor(sessionTime / 3600)
            local minutes = math.floor((sessionTime % 3600) / 60)
            
            TriggerClientEvent('uber:client:sessionSummary', playerId, {
                earnings = session.earnings,
                rides = session.rides,
                playerRides = session.playerRides,
                npcRides = session.npcRides,
                timeWorked = string.format("%dh %dm", hours, minutes)
            })
            
            MemoryManager:storeCompletedSession(session)
        end
        
        UberSystem.sessions[playerId] = nil
    end
}

-- ============================================================================
-- 10. VEHICLE MANAGER - QBox Enhanced
-- ============================================================================
local VehicleManager = {
    spawnVehicle = function(self, playerId, vehicleModel, vehicleLabel)
        local spawnCoords = Config.VehicleSpawn.coords
        print("[UBER] Attempting to spawn " .. vehicleModel .. " for player " .. playerId)
        
        local vehicle = CreateVehicle(vehicleModel, spawnCoords.x, spawnCoords.y, spawnCoords.z, spawnCoords.w, true, false)
        
        if not vehicle or vehicle == 0 then
            print("[UBER] Failed to create vehicle")
            TriggerClientEvent('uber:client:taxiSpawnFailed', playerId)
            return false
        end
        
        -- FIXED: Enhanced entity existence validation with timeout
        local timeout = 0
        while not DoesEntityExist(vehicle) and timeout < 5000 do
            Wait(100)
            timeout = timeout + 100
        end
        
        if not DoesEntityExist(vehicle) then
            print("[UBER] Vehicle entity failed to exist after timeout")
            TriggerClientEvent('uber:client:taxiSpawnFailed', playerId)
            return false
        end
        
        -- FIXED: QBox Routing Bucket Support
        SetEntityRoutingBucket(vehicle, GetPlayerRoutingBucket(playerId))
        
        -- FIXED: Enhanced Network ID validation with retries
        local attempts = 0
        local netId = 0
        while (not netId or netId == 0) and attempts < 50 do
            netId = NetworkGetNetworkIdFromEntity(vehicle)
            Wait(50)
            attempts = attempts + 1
        end
        
        if not netId or netId == 0 then
            print("[UBER] Failed to get network ID after retries")
            DeleteEntity(vehicle)
            TriggerClientEvent('uber:client:taxiSpawnFailed', playerId)
            return false
        end
        
        UberSystem.vehicles[playerId] = netId
        Entity(vehicle).state:set('mission', true, true)
        
        TriggerClientEvent('uber:client:receiveVehicle', playerId, netId, vehicleModel, vehicleLabel)
        
        print("[UBER] Vehicle spawned successfully - NetID: " .. netId)
        return true
    end,
    
    deleteVehicle = function(self, playerId)
        local netId = UberSystem.vehicles[playerId]
        if netId then
            local vehicle = NetworkGetEntityFromNetworkId(netId)
            if DoesEntityExist(vehicle) then
                DeleteEntity(vehicle)
            end
            UberSystem.vehicles[playerId] = nil
            TriggerClientEvent('uber:client:taxiDeleted', playerId)
        end
    end
}

-- ============================================================================
-- 11. NPC MANAGER
-- ============================================================================
local NPCManager = {
    startCallouts = function(self, playerId)
        if UberSystem.calloutThreads[playerId] then return end
        
        print("[UBER] Starting NPC callouts for driver: " .. playerId)
        
        UberSystem.calloutThreads[playerId] = CreateThread(function()
            while UberSystem.drivers[playerId] do
                local waitTime = math.random(Config.NPCCallouts.minInterval, Config.NPCCallouts.maxInterval)
                Wait(waitTime)
                
                if UberSystem.drivers[playerId] and UberSystem.drivers[playerId].available then
                    self:generateCallout(playerId)
                end
            end
            UberSystem.calloutThreads[playerId] = nil
        end)
    end,
    
    stopCallouts = function(self, playerId)
        UberSystem.calloutThreads[playerId] = nil
    end,
    
    generateCallout = function(self, playerId)
        local driver = UberSystem.drivers[playerId]
        if not driver then return end
        
        local availablePickups = {}
        for i, location in pairs(Config.RideLocations) do
            local distance = #(driver.coords - location.coords)
            if distance >= Config.NPCCallouts.minDistance and distance <= Config.NPCCallouts.maxDistance then
                table.insert(availablePickups, {index = i, location = location})
            end
        end
        
        if #availablePickups == 0 then return end
        
        local selectedPickup = availablePickups[math.random(#availablePickups)]
        local availableDestinations = {}
        
        for i, location in pairs(Config.RideLocations) do
            if i ~= selectedPickup.index then
                table.insert(availableDestinations, location)
            end
        end
        
        if #availableDestinations == 0 then return end
        
        local destination = availableDestinations[math.random(#availableDestinations)]
        local npcName = Config.NPCNames[math.random(#Config.NPCNames)]
        
        local rideId = UberSystem:createRideId('npc')
        UberSystem.rides.npc[rideId] = {
            id = rideId,
            driver = nil,
            pickup = selectedPickup.location.coords,
            destination = destination.coords,
            destinationName = destination.name,
            pickupName = selectedPickup.location.name,
            npcName = npcName,
            fare = Config.NPCCallouts.payment,
            status = 'available'
        }
        
        TriggerClientEvent('uber:client:npcCallout', playerId, rideId, 
            selectedPickup.location.coords, destination.coords, destination.name, 
            npcName, Config.NPCCallouts.payment, selectedPickup.location.name)
    end,
    
    acceptCallout = function(self, playerId, rideId)
        local ride = UberSystem.rides.npc[rideId]
        if not ride or ride.status ~= 'available' then
            TriggerClientEvent('QBCore:Notify', playerId, 'This ride is no longer available', 'error')
            return false
        end
        
        ride.driver = playerId
        ride.status = 'accepted'
        UberSystem.drivers[playerId].available = false
        UberSystem.drivers[playerId].currentRide = rideId
        
        TriggerClientEvent('QBCore:Notify', playerId, 'NPC ride accepted!', 'success')
        TriggerClientEvent('uber:client:startNPCRide', playerId, rideId, ride)
        
        return true
    end,
    
    completeRide = function(self, rideId)
        local ride = UberSystem.rides.npc[rideId]
        if not ride then return false end
        
        local driver = exports.qbx_core:GetPlayer(ride.driver)
        if not driver then return false end
        
        local totalPayout = ride.fare
        local tipAmount = 0
        
        if Config.PassengerSystem.tipsEnabled and math.random() < Config.PassengerSystem.tipChance then
            tipAmount = math.random(Config.PassengerSystem.tipAmount.min, Config.PassengerSystem.tipAmount.max)
            totalPayout = totalPayout + tipAmount
        end
        
        driver.Functions.AddMoney('cash', totalPayout, 'uber-npc-payment')
        
        SessionManager:addRideToSession(ride.driver, 'npc', totalPayout)
        Database:saveEarnings(driver.PlayerData.citizenid, 'npc', totalPayout)
        
        MemoryManager:storeCompletedRide(ride)
        
        UberSystem.drivers[ride.driver].available = true
        UberSystem.drivers[ride.driver].currentRide = nil
        
        UberSystem.rides.npc[rideId] = nil
        
        local notificationText = 'NPC ride completed! Earned $' .. ride.fare
        if tipAmount > 0 then
            notificationText = notificationText .. ' + $' .. tipAmount .. ' tip!'
        end
        
        TriggerClientEvent('QBCore:Notify', ride.driver, notificationText, 'success')
        TriggerClientEvent('uber:client:rideCompleted', ride.driver)
        
        return true
    end,
    
    declineCallout = function(self, rideId)
        if UberSystem.rides.npc[rideId] then
            UberSystem.rides.npc[rideId] = nil
        end
    end
}

-- ============================================================================
-- 12. RIDE MANAGER
-- ============================================================================
local RideManager = {
    createPlayerRide = function(self, passengerId, pickup, destination)
        local driverId, distance = UberSystem:findClosestDriver(pickup)
        if not driverId then
            TriggerClientEvent('QBCore:Notify', passengerId, 'No drivers available right now', 'error')
            return nil
        end
        
        local rideId = UberSystem:createRideId('player')
        local Passenger = exports.qbx_core:GetPlayer(passengerId)
        local Driver = exports.qbx_core:GetPlayer(driverId)
        
        UberSystem.rides.player[rideId] = {
            id = rideId,
            passenger = passengerId,
            driver = driverId,
            pickup = pickup,
            destination = destination,
            fare = Config.Pricing.baseFare,
            status = 'requested'
        }
        
        UberSystem.drivers[driverId].available = false
        UberSystem.drivers[driverId].currentRide = rideId
        
        local driverName = Driver.PlayerData.charinfo.firstname .. ' ' .. Driver.PlayerData.charinfo.lastname
        local passengerName = Passenger.PlayerData.charinfo.firstname .. ' ' .. Passenger.PlayerData.charinfo.lastname
        
        TriggerClientEvent('uber:client:rideAccepted', passengerId, rideId, driverName, UberSystem.drivers[driverId].coords)
        TriggerClientEvent('uber:client:startRide', driverId, rideId, pickup, destination, passengerName)
        
        TriggerClientEvent('QBCore:Notify', passengerId, 'Driver found: ' .. driverName, 'success')
        TriggerClientEvent('QBCore:Notify', driverId, 'New ride request accepted!', 'success')
        
        return rideId
    end,
    
    arriveAtPickup = function(self, rideId)
        local ride = UberSystem.rides.player[rideId]
        if not ride then return false end
        
        ride.status = 'pickup'
        TriggerClientEvent('QBCore:Notify', ride.passenger, 'Your driver has arrived!', 'info')
        TriggerClientEvent('uber:client:driverArrived', ride.passenger)
        
        return true
    end,
    
    completePlayerRide = function(self, rideId)
        local ride = UberSystem.rides.player[rideId]
        if not ride then return false end
        
        local passenger = exports.qbx_core:GetPlayer(ride.passenger)
        local driver = exports.qbx_core:GetPlayer(ride.driver)
        
        if not passenger or not driver then
            self:cancelPlayerRide(rideId)
            return false
        end
        
        if passenger.PlayerData.money.cash < ride.fare then
            TriggerClientEvent('QBCore:Notify', ride.passenger, 'Insufficient funds for ride', 'error')
            TriggerClientEvent('QBCore:Notify', ride.driver, 'Passenger cannot pay for ride', 'error')
            return false
        end
        
        local totalPayout = ride.fare
        local tipAmount = 0
        
        if Config.PassengerSystem.tipsEnabled and math.random() < Config.PassengerSystem.tipChance then
            tipAmount = math.random(Config.PassengerSystem.tipAmount.min, Config.PassengerSystem.tipAmount.max)
            totalPayout = totalPayout + tipAmount
        end
        
        passenger.Functions.RemoveMoney('cash', ride.fare, 'uber-ride')
        driver.Functions.AddMoney('cash', totalPayout, 'uber-payment')
        
        SessionManager:addRideToSession(ride.driver, 'player', totalPayout)
        Database:saveEarnings(driver.PlayerData.citizenid, 'player', totalPayout)
        
        MemoryManager:storeCompletedRide(ride)
        
        UberSystem.drivers[ride.driver].available = true
        UberSystem.drivers[ride.driver].currentRide = nil
        
        UberSystem.rides.player[rideId] = nil
        
        local passengerText = 'Ride completed! Paid $' .. ride.fare
        local driverText = 'Ride completed! Earned $' .. ride.fare
        
        if tipAmount > 0 then
            passengerText = passengerText .. ' + $' .. tipAmount .. ' tip'
            driverText = driverText .. ' + $' .. tipAmount .. ' tip!'
        end
        
        TriggerClientEvent('QBCore:Notify', ride.passenger, passengerText, 'success')
        TriggerClientEvent('QBCore:Notify', ride.driver, driverText, 'success')
        
        TriggerClientEvent('uber:client:rideCompleted', ride.passenger)
        TriggerClientEvent('uber:client:rideCompleted', ride.driver)
        
        return true
    end,
    
    cancelPlayerRide = function(self, rideId)
        local ride = UberSystem.rides.player[rideId]
        if not ride then return end
        
        if ride.driver and UberSystem.drivers[ride.driver] then
            UberSystem.drivers[ride.driver].available = true
            UberSystem.drivers[ride.driver].currentRide = nil
            TriggerClientEvent('QBCore:Notify', ride.driver, 'Ride was cancelled', 'error')
            TriggerClientEvent('uber:client:rideCancelled', ride.driver)
        end
        
        TriggerClientEvent('QBCore:Notify', ride.passenger, 'Ride was cancelled', 'error')
        TriggerClientEvent('uber:client:rideCancelled', ride.passenger)
        
        UberSystem.rides.player[rideId] = nil
    end,
    
    cancelNPCRide = function(self, rideId)
        local ride = UberSystem.rides.npc[rideId]
        if not ride then return end
        
        if ride.driver and UberSystem.drivers[ride.driver] then
            UberSystem.drivers[ride.driver].available = true
            UberSystem.drivers[ride.driver].currentRide = nil
        end
        
        UberSystem.rides.npc[rideId] = nil
    end
}

-- ============================================================================
-- 13. DRIVER MANAGER
-- ============================================================================
local DriverManager = {
    register = function(self, playerId, vehicleType)
        local Player = exports.qbx_core:GetPlayer(playerId)
        if not Player then 
            print("[UBER] Player object not found for " .. playerId)
            return false 
        end
        
        SessionManager:initializeSession(playerId)
        
        local driverData = {
            available = true,
            currentRide = nil,
            coords = GetEntityCoords(GetPlayerPed(playerId)),
            vehicleType = vehicleType or 'own'
        }
        
        UberSystem:addDriver(playerId, driverData)
        
        self:startLocationTracking(playerId)
        
        if Config.NPCCallouts.enabled then
            NPCManager:startCallouts(playerId)
        end
        
        TriggerClientEvent('QBCore:Notify', playerId, 'You are now an Uber driver!', 'success')
        TriggerClientEvent('uber:client:driverRegistered', playerId)
        
        return true
    end,
    
    unregister = function(self, playerId)
        local driver = UberSystem.drivers[playerId]
        if not driver then return end
        
        if driver.currentRide then
            if UberSystem.rides.player[driver.currentRide] then
                RideManager:cancelPlayerRide(driver.currentRide)
            elseif UberSystem.rides.npc[driver.currentRide] then
                RideManager:cancelNPCRide(driver.currentRide)
            end
        end
        
        NPCManager:stopCallouts(playerId)
        VehicleManager:deleteVehicle(playerId)
        SessionManager:endSession(playerId)
        UberSystem:removeDriver(playerId)
        
        TriggerClientEvent('QBCore:Notify', playerId, 'You stopped being a driver', 'info')
    end,
    
    startLocationTracking = function(self, playerId)
        CreateThread(function()
            while UberSystem.drivers[playerId] do
                local coords = GetEntityCoords(GetPlayerPed(playerId))
                if UberSystem.drivers[playerId] then
                    UberSystem.drivers[playerId].coords = coords
                end
                Wait(5000)
            end
        end)
    end
}

-- ============================================================================
-- 14. EVENT HANDLERS WITH VALIDATION
-- ============================================================================

-- Driver Management Events
RegisterNetEvent('uber:server:registerDriver', function()
    local src = source
    
    if not SecurityManager:checkRateLimit(src, 'registerDriver') then
        TriggerClientEvent('QBCore:Notify', src, 'Please wait before registering again', 'error')
        return
    end
    
    local Player = exports.qbx_core:GetPlayer(src)
    if not Player then
        print("[UBER] Invalid player attempted driver registration: " .. src)
        return
    end
    
    DriverManager:register(src, 'own')
end)

RegisterNetEvent('uber:server:requestTaxiAndRegister', function(selectedModel)
    local src = source
    
    if not SecurityManager:checkRateLimit(src, 'registerDriver') then
        TriggerClientEvent('QBCore:Notify', src, 'Please wait before requesting a taxi', 'error')
        return
    end
    
    if not SecurityManager:validateVehicleModel(selectedModel) then
        print("[UBER] Invalid vehicle model from player " .. src .. ": " .. tostring(selectedModel))
        TriggerClientEvent('uber:client:taxiSpawnFailed', src)
        return
    end
    
    local vehicleConfig = nil
    for _, vehicle in pairs(Config.TaxiVeh) do
        if vehicle.model == selectedModel then
            vehicleConfig = vehicle
            break
        end
    end
    
    if not vehicleConfig then
        TriggerClientEvent('uber:client:taxiSpawnFailed', src)
        return
    end
    
    if VehicleManager:spawnVehicle(src, vehicleConfig.model, vehicleConfig.label) then
        DriverManager:register(src, 'company')
    end
end)

RegisterNetEvent('uber:server:goOfflineWithTaxi')
AddEventHandler('uber:server:goOfflineWithTaxi', function(netId)
    local src = source
    DriverManager:unregister(src)
    
    -- Delete company vehicle if it exists
    if netId then
        local vehicle = NetworkGetEntityFromNetworkId(netId)
        if DoesEntityExist(vehicle) then
            DeleteEntity(vehicle)
        end
    end


    -- MISSING: Tell client the offline process is complete
    TriggerClientEvent('uber:client:driverOffline', src)
    print("[UBER] Driver " .. src .. " successfully went offline")
end)

RegisterNetEvent('uber:server:goOffline')
AddEventHandler('uber:server:goOffline', function()
    DriverManager:unregister(source)
end)

-- Location Updates
RegisterNetEvent('uber:server:updateLocation', function(coords)
    local src = source
    
    if not SecurityManager:checkRateLimit(src, 'locationUpdate') then
        return
    end
    
    if not SecurityManager:validateCoordinates(coords) then
        return
    end
    
    if UberSystem.drivers[src] then
        UberSystem.drivers[src].coords = coords
    end
end)

-- Player Ride Events
RegisterNetEvent('uber:server:requestRide', function(pickup, destination)
    local src = source
    
    if not SecurityManager:checkRateLimit(src, 'requestRide') then
        TriggerClientEvent('QBCore:Notify', src, 'Please wait before requesting another ride', 'error')
        return
    end
    
    if not SecurityManager:validateCoordinates(pickup) or not SecurityManager:validateCoordinates(destination) then
        print("[UBER] Invalid coordinates from player " .. src)
        TriggerClientEvent('QBCore:Notify', src, 'Invalid location data', 'error')
        return
    end
    
    local Player = exports.qbx_core:GetPlayer(src)
    if not Player then return end
    
    if UberSystem.drivers[src] then
        TriggerClientEvent('QBCore:Notify', src, 'Drivers cannot request rides', 'error')
        return
    end
    
    RideManager:createPlayerRide(src, pickup, destination)
end)

RegisterNetEvent('uber:server:arrivedAtPickup', function(rideId)
    local src = source
    
    if not SecurityManager:validateRideId(rideId) then
        return
    end
    
    RideManager:arriveAtPickup(rideId)
end)

RegisterNetEvent('uber:server:completeRide', function(rideId)
    local src = source
    
    if not SecurityManager:validateRideId(rideId) then
        return
    end
    
    RideManager:completePlayerRide(rideId)
end)

RegisterNetEvent('uber:server:cancelRide', function(rideId)
    local src = source
    
    if not SecurityManager:validateRideId(rideId) then
        return
    end
    
    RideManager:cancelPlayerRide(rideId)
end)

-- NPC Ride Events
RegisterNetEvent('uber:server:acceptNPCRide', function(npcRideId)
    local src = source
    
    if not SecurityManager:checkRateLimit(src, 'acceptRide') then
        TriggerClientEvent('QBCore:Notify', src, 'Please wait before accepting rides', 'error')
        return
    end
    
    if not SecurityManager:validateRideId(npcRideId) then
        print("[UBER] Invalid NPC ride ID from player " .. src .. ": " .. tostring(npcRideId))
        return
    end
    
    NPCManager:acceptCallout(src, npcRideId)
end)

RegisterNetEvent('uber:server:declineNPCRide', function(npcRideId)
    local src = source
    
    if not SecurityManager:validateRideId(npcRideId) then
        return
    end
    
    NPCManager:declineCallout(npcRideId)
    TriggerClientEvent('QBCore:Notify', src, 'NPC ride declined', 'info')
end)

RegisterNetEvent('uber:server:completeNPCRide', function(npcRideId)
    local src = source
    
    if not SecurityManager:validateRideId(npcRideId) then
        return
    end
    
    NPCManager:completeRide(npcRideId)
end)

-- Statistics Events
RegisterNetEvent('uber:server:getEarningsStats', function()
    local src = source
    
    if not SecurityManager:checkRateLimit(src, 'getStats') then
        TriggerClientEvent('QBCore:Notify', src, 'Please wait before checking stats again', 'error')
        return
    end
    
    local Player = exports.qbx_core:GetPlayer(src)
    if not Player then return end
    
    SessionManager:initializeSession(src)
    local sessionStats = UberSystem.sessions[src]
    
    Database:getDriverStats(Player.PlayerData.citizenid, function(lifetimeStats)
        -- FIXED: Add error checking for lifetimeStats
        if not lifetimeStats then
            lifetimeStats = {
                total_rides = 0,
                total_earnings = 0,
                player_rides = 0,
                npc_rides = 0,
                last_ride_date = 'Never'
            }
        end
        
        TriggerClientEvent('uber:client:receiveEarningsStats', src, {
            session = sessionStats,
            lifetime = lifetimeStats
        })
    end)
end)

RegisterNetEvent('uber:server:getTopDrivers', function()
    local src = source
    
    if not Config.EarningsSystem.showTopDrivers or not Config.EarningsSystem.trackInDatabase then
        TriggerClientEvent('uber:client:receiveTopDrivers', src, {})
        return
    end
    
    Database:getTopDrivers(Config.EarningsSystem.topDriversCount, function(topDrivers)
        TriggerClientEvent('uber:client:receiveTopDrivers', src, topDrivers)
    end)
end)

RegisterNetEvent('uber:server:giveVehicleKeys')
AddEventHandler('uber:server:giveVehicleKeys', function(netId, plate)
    local src = source
    print("[UBER] Server received key event - Player: " .. src .. " NetID: " .. netId .. " Plate: " .. plate)
    
    CreateThread(function()
        local attempts = 0
        local vehicle = nil
        
        while attempts < 20 do
            vehicle = NetworkGetEntityFromNetworkId(netId)
            if DoesEntityExist(vehicle) then
                break
            end
            Wait(100)
            attempts = attempts + 1
        end
        
        if not DoesEntityExist(vehicle) then
            print("[UBER] Vehicle entity never materialized")
            return
        end
        
        print("[UBER] Giving keys - Vehicle: " .. vehicle .. " to Player: " .. src)
        
        local success, result = pcall(function()
            exports.qbx_vehiclekeys:GiveKeys(src, vehicle, true)
        end)
        
        if success then
            print("[UBER] Keys given successfully")
        else
            print("[UBER] Key giving failed: " .. tostring(result))
        end
    end)
end)

-- ============================================================================
-- 15. QBOX DEBUG COMMANDS
-- ============================================================================

-- System status command
RegisterCommand('uberstatus', function(source, args, rawCommand)
    if source == 0 then -- Console only
        local systemStatus = UberSystem:getSystemStatus()
        local memoryUsage = MemoryManager:getMemoryUsage()
        local queueStatus = Database:getQueueStatus()
        
        print("=== UBER SYSTEM STATUS (QBox) ===")
        print("Active Drivers: " .. systemStatus.activeDrivers)
        print("Active Player Rides: " .. systemStatus.activePlayerRides)
        print("Active NPC Rides: " .. systemStatus.activeNPCRides)
        print("Active Sessions: " .. systemStatus.activeSessions)
        print("Spawned Vehicles: " .. systemStatus.spawnedVehicles)
        print("Memory - Completed Sessions: " .. (memoryUsage.completedSessions or 0))
        print("Memory - Completed Rides: " .. (memoryUsage.completedRides or 0))
        print("Database Queue Size: " .. queueStatus.queueSize)
        print("Time Since Last Flush: " .. queueStatus.timeSinceFlush .. "s")
        print("DB Connection Health: " .. queueStatus.connectionHealth.consecutiveFailures .. " failures")
    end
end, false)

-- FIXED: QBox-specific restart command
RegisterCommand('uberrestart', function(source, args, rawCommand)
    if source == 0 then -- Console only
        print("[UBER] Performing QBox-specific restart...")
        
        -- Clean up all active rides and drivers
        for playerId, _ in pairs(UberSystem.drivers) do
            DriverManager:unregister(playerId)
        end
        
        -- Flush database
        Database:emergencyFlush()
        
        -- Clear all caches
        StatisticsCache.cache = {}
        
        print("[UBER] QBox system reset complete")
    end
end, false)

-- ============================================================================
-- 16. CLEANUP HANDLERS
-- ============================================================================

-- Player disconnect cleanup
AddEventHandler('playerDropped', function()
    local src = source
    
    DriverManager:unregister(src)
    
    for rideId, ride in pairs(UberSystem.rides.player) do
        if ride.passenger == src then
            RideManager:cancelPlayerRide(rideId)
        end
    end
end)

-- Resource stop cleanup
AddEventHandler('onResourceStop', function(resourceName)
    if GetCurrentResourceName() == resourceName then
        Database:emergencyFlush()
        
        for playerId, netId in pairs(UberSystem.vehicles) do
            local vehicle = NetworkGetEntityFromNetworkId(netId)
            if DoesEntityExist(vehicle) then
                DeleteEntity(vehicle)
            end
        end
        
        print("[UBER] QBox compatible resource stopped - Emergency cleanup completed")
    end
end)

-- ============================================================================
-- 17. INITIALIZATION - QBox COMPATIBLE
-- ============================================================================
CreateThread(function()
    print("[UBER] Starting QBox compatible initialization...")
    
    ValidateConfig()
    SecurityManager:init()
    Database:init()
    StatisticsCache:init()
    MemoryManager:init()
    
    print("[UBER] QBox compatible system initialized successfully!")
end)