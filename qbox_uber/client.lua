-- ============================================================================
-- UBER CLIENT - OPTIMIZED & REFACTORED STRUCTURE WITH NPC EXIT SYNCHRONIZATION
-- QBox Compatible Version with Critical Fixes Applied
-- DEPENDENCY ORDER: Each manager can only use managers defined above it
-- FIXED: NPC interaction, dependency order, and vehicle keys issues
-- ============================================================================

-- ============================================================================
-- 0. FRAMEWORK DETECTION AND VALIDATION
-- ============================================================================
local function GetFramework()
    if GetResourceState('qbx_core') == 'started' then
        return 'qbx'
    elseif GetResourceState('qb-core') == 'started' then
        return 'qb'
    end
    return nil
end

local Framework = GetFramework()
if not Framework then
    print("^1[UBER] No compatible framework detected! Resource will not function.^0")
    return
end

print("^2[UBER] Framework detected: " .. Framework .. "^0")

-- ============================================================================
-- 1. STATE MANAGER - FOUNDATION (No Dependencies)
-- ============================================================================
local StateManager = {
    -- Driver State
    isDriver = false,
    isInRide = false,
    currentRideId = nil,
    spawnedTaxiNetId = nil,
    
    -- Session Data
    sessionEarnings = { earnings = 0, rides = 0, playerRides = 0, npcRides = 0 },
    
    -- Entity References
    entities = {
        uberNpc = nil,
        passengerNPC = nil
    },
    
    -- UI State
    progressBarActive = false,
    current3DTexts = {},
    
    -- Getters/Setters
    setDriverStatus = function(self, status)
        self.isDriver = status
    end,
    
    setRideStatus = function(self, status, rideId)
        self.isInRide = status
        self.currentRideId = rideId or nil
    end,
    
    updateSessionEarnings = function(self, earnings)
        self.sessionEarnings = earnings
    end,
    
    addEntity = function(self, key, entity)
        self.entities[key] = entity
    end,
    
    removeEntity = function(self, key)
        if self.entities[key] and DoesEntityExist(self.entities[key]) then
            DeleteEntity(self.entities[key])
        end
        self.entities[key] = nil
    end,
    
    cleanup = function(self)
        for key, _ in pairs(self.entities) do
            self:removeEntity(key)
        end
        self.current3DTexts = {}
        self.currentRideId = nil
        self.spawnedTaxiNetId = nil
    end
}

-- ============================================================================
-- 2. NOTIFICATION MANAGER - LEVEL 1 (No Dependencies)
-- ============================================================================
local NotificationManager = {
    show = function(self, title, description, type, duration)
        if Config.VisualEnhancements.detailedNotifications then
            lib.notify({
                title = title,
                description = description,
                type = type,
                duration = duration or Config.VisualEnhancements.notificationDuration,
                position = 'top'
            })
        else
            lib.notify({
                title = title,
                description = description,
                type = type
            })
        end
    end,
    
    showProgressBar = function(self, label, duration)
        if not Config.VisualEnhancements.showProgressBars then return end
        
        StateManager.progressBarActive = true
        lib.progressBar({
            duration = duration,
            label = label,
            useWhileDead = false,
            canCancel = false,
            disable = {
                car = false,
            }
        })
        StateManager.progressBarActive = false
    end
}

-- ============================================================================
-- 3. BLIP MANAGER - LEVEL 1 (No Dependencies)
-- ============================================================================
local BlipManager = {
    activeBlips = {},
    
    create = function(self, id, coords, blipType, label)
        self:remove(id) -- Remove existing if any
        
        local config = Config.VisualEnhancements.blips[blipType]
        if not config then return nil end
        
        local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
        SetBlipSprite(blip, config.sprite)
        SetBlipColour(blip, config.color)
        SetBlipScale(blip, config.scale)
        SetBlipAsShortRange(blip, true)
        
        if config.route then
            SetBlipRoute(blip, true)
        end
        
        if config.pulseEnabled then
            PulseBlip(blip)
        end
        
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentString(label)
        EndTextCommandSetBlipName(blip)
        
        self.activeBlips[id] = blip
        return blip
    end,
    
    remove = function(self, id)
        if self.activeBlips[id] then
            RemoveBlip(self.activeBlips[id])
            self.activeBlips[id] = nil
        end
    end,
    
    removeAll = function(self)
        for id, blip in pairs(self.activeBlips) do
            RemoveBlip(blip)
        end
        self.activeBlips = {}
    end,
    
    cleanup = function(self)
        self:removeAll()
    end
}

-- ============================================================================
-- 4. TEXT MANAGER - LEVEL 2 (Depends: StateManager)
-- ============================================================================
local TextManager = {
    add = function(self, coords, text, distance)
        if not Config.VisualEnhancements.show3DText then return end
        
        table.insert(StateManager.current3DTexts, {
            coords = coords,
            text = text,
            distance = distance or Config.VisualEnhancements.textDistance
        })
    end,
    
    clear = function(self)
        StateManager.current3DTexts = {}
    end,
    
    -- Rendering thread started in initialization
    startRenderThread = function(self)
        CreateThread(function()
            while true do
                local playerCoords = GetEntityCoords(PlayerPedId())
                
                for _, textData in pairs(StateManager.current3DTexts) do
                    local distance = #(playerCoords - textData.coords)
                    
                    if distance <= textData.distance then
                        local onScreen, x, y = World3dToScreen2d(textData.coords.x, textData.coords.y, textData.coords.z + 1.0)
                        
                        if onScreen then
                            SetTextScale(0.35, 0.35)
                            SetTextFont(4)
                            SetTextProportional(1)
                            SetTextColour(255, 255, 255, 215)
                            SetTextEntry("STRING")
                            SetTextCentre(1)
                            AddTextComponentString(textData.text)
                            DrawText(x, y)
                            
                            local factor = (string.len(textData.text)) / 370
                            DrawRect(x, y + 0.0125, 0.015 + factor, 0.03, 0, 0, 0, 68)
                        end
                    end
                end
                
                Wait(0)
            end
        end)
    end
}

-- ============================================================================
-- 5. VEHICLE MANAGER - LEVEL 2 (FIXED: Removed all client-side key handling)
-- ============================================================================
local VehicleManager = {
    handleVehicleReceived = function(self, netId, vehicleModel, vehicleLabel)
        local vehicle = NetToVeh(netId)
        
        local timeout = 0
        while not DoesEntityExist(vehicle) and timeout < 5000 do
            Wait(100)
            timeout = timeout + 100
            vehicle = NetToVeh(netId)
        end
        
        if DoesEntityExist(vehicle) then
            local plate = GetVehicleNumberPlateText(vehicle)
            
            SetEntityAsMissionEntity(vehicle, true, true)
            SetVehicleDirtLevel(vehicle, 0.0)
            
            if Config.VehicleSpawn.teleportToVehicle then
                local playerPed = PlayerPedId()
                TaskWarpPedIntoVehicle(playerPed, vehicle, -1)
            end
            
            StateManager.spawnedTaxiNetId = netId
            
            -- FIXED: Server-side key handling only
            if Config.VehicleSpawn.giveKeys then
                print("^3[UBER] Triggering server key event for NetID: " .. netId .. " Plate: " .. plate .. "^0")
                TriggerServerEvent('uber:server:giveVehicleKeys', netId, plate)
            end
            
            local displayName = vehicleLabel or vehicleModel or "Company Vehicle"
            NotificationManager:show('Uber', displayName .. ' provided with keys!', 'success')
            
            print("^2[UBER] " .. displayName .. " received on client^0")
        else
            print("^1[UBER] Failed to receive vehicle on client^0")
        end
    end
    -- REMOVED: All client-side key handling functions
}

-- ============================================================================
-- 6. UI MANAGER - LEVEL 3 (Forward Declaration - Defined Later)
-- ============================================================================
local UIManager = {} -- Forward declaration

-- ============================================================================
-- 7. NPC MANAGER - LEVEL 3 (Depends: StateManager, NotificationManager, TextManager)
-- FIXED: Target setup and dependency issues
-- ============================================================================
local NPCManager = {
    spawnUberNPC = function(self)
        if StateManager.entities.uberNpc and DoesEntityExist(StateManager.entities.uberNpc) then
            return
        end
        
        local modelHash = GetHashKey(Config.UberDepot.model)
        
        -- FIXED: Add model validation
        if not IsModelValid(modelHash) then
            print("^1[UBER] Invalid NPC model: " .. Config.UberDepot.model .. "^0")
            return
        end
        
        RequestModel(modelHash)
        
        local timeout = 0
        while not HasModelLoaded(modelHash) and timeout < 10000 do
            Wait(100)
            timeout = timeout + 100
        end
        
        if not HasModelLoaded(modelHash) then
            print("^1[UBER] Failed to load NPC model: " .. Config.UberDepot.model .. "^0")
            return
        end
        
        local npc = CreatePed(4, modelHash, Config.UberDepot.coords.x, Config.UberDepot.coords.y, Config.UberDepot.coords.z - 1.0, Config.UberDepot.heading, false, true)
        
        -- FIXED: Enhanced entity existence validation
        local attempts = 0
        while not DoesEntityExist(npc) and attempts < 50 do
            Wait(100)
            attempts = attempts + 1
        end
        
        if not DoesEntityExist(npc) then
            print("^1[UBER] Failed to create NPC entity after 5 seconds^0")
            return
        end
        
        -- Configure NPC
        FreezeEntityPosition(npc, true)
        SetEntityInvincible(npc, true)
        SetBlockingOfNonTemporaryEvents(npc, true)
        SetPedDiesWhenInjured(npc, false)
        SetPedCanPlayAmbientAnims(npc, false)
        SetPedCanRagdollFromPlayerImpact(npc, false)
        SetEntityCanBeDamaged(npc, false)
        TaskStartScenarioInPlace(npc, Config.UberDepot.scenario, 0, true)
        
        StateManager:addEntity('uberNpc', npc)
        
        -- Create blip
        if Config.UberDepot.blip.enabled then
            BlipManager:create('uberBlip', Config.UberDepot.coords, 'custom', Config.UberDepot.blip.label)
        end
        
        -- FIXED: Proper target setup with error handling and timing
        self:setupNPCInteraction(npc)
        
        print("^2[UBER] NPC created successfully^0")
    end,
    
    -- FIXED: Separated and improved target setup
    setupNPCInteraction = function(self, npc)
        CreateThread(function()
            Wait(2000) -- Give time for NPC to fully initialize
            
            -- Check if ox_target is available
            if not exports.ox_target then
                print("^1[UBER] ox_target export not available, falling back to proximity interaction^0")
                self:setupProximityInteraction(npc)
                return
            end
            
            -- Attempt to set up ox_target interaction
            local success, result = pcall(function()
                exports.ox_target:addLocalEntity(npc, {
                    {
                        name = 'uber_depot',
                        icon = 'fas fa-taxi',
                        label = 'Access Uber Depot',
                        distance = 2.0,
                        onSelect = function()
                            UIManager:openUberMenu()
                        end
                    }
                })
            end)
            
            if success then
                print("^2[UBER] ox_target interaction added successfully^0")
            else
                print("^1[UBER] ox_target setup failed: " .. tostring(result) .. "^0")
                print("^3[UBER] Falling back to proximity interaction^0")
                self:setupProximityInteraction(npc)
            end
        end)
    end,
    
    -- FIXED: Fallback proximity interaction system
    setupProximityInteraction = function(self, npc)
        CreateThread(function()
            local interactionActive = false
            
            while DoesEntityExist(npc) do
                local playerPos = GetEntityCoords(PlayerPedId())
                local npcPos = GetEntityCoords(npc)
                local distance = #(playerPos - npcPos)
                
                if distance < 3.0 then
                    if not interactionActive then
                        interactionActive = true
                    end
                    
                    -- Draw help text
                    BeginTextCommandDisplayHelp('STRING')
                    AddTextComponentSubstringPlayerName('Press ~INPUT_CONTEXT~ to access Uber Depot')
                    EndTextCommandDisplayHelp(0, false, true, -1)
                    
                    -- Check for interaction
                    if IsControlJustPressed(0, 38) then -- E key
                        UIManager:openUberMenu()
                    end
                else
                    if interactionActive then
                        interactionActive = false
                    end
                end
                
                Wait(0)
            end
        end)
    end,
    
    spawnPassengerNPC = function(self, coords, rideData)
        if not Config.PassengerSystem.enabled or not Config.PassengerSystem.spawnRealNPCs then
            return
        end
        
        -- Remove existing passenger
        StateManager:removeEntity('passengerNPC')
        
        -- FIXED: NPC Model Validation
        local models = Config.PassengerSystem.npcModels
        local validModels = {}
        
        for _, model in ipairs(models) do
            if IsModelValid(GetHashKey(model)) then
                table.insert(validModels, model)
            end
        end
        
        if #validModels == 0 then
            print("^1[UBER] No valid NPC models found in config^0")
            return
        end
        
        local selectedModel = validModels[math.random(#validModels)]
        local modelHash = GetHashKey(selectedModel)
        
        RequestModel(modelHash)
        local timeout = 0
        while not HasModelLoaded(modelHash) and timeout < 5000 do
            Wait(100)
            timeout = timeout + 100
        end
        
        if not HasModelLoaded(modelHash) then
            print("^1[UBER] Failed to load passenger NPC model: " .. selectedModel .. "^0")
            return
        end
        
        -- Create passenger
        local passenger = CreatePed(4, modelHash, coords.x, coords.y, coords.z, 0.0, true, true)
        
        -- FIXED: Enhanced entity validation
        local attempts = 0
        while not DoesEntityExist(passenger) and attempts < 50 do
            Wait(100)
            attempts = attempts + 1
        end
        
        if DoesEntityExist(passenger) then
            SetEntityAsMissionEntity(passenger, true, true)
            SetBlockingOfNonTemporaryEvents(passenger, true)
            SetPedFleeAttributes(passenger, 0, 0)
            SetPedCombatAttributes(passenger, 17, 1)
            TaskStartScenarioInPlace(passenger, "WORLD_HUMAN_SMOKING", 0, true)
            
            StateManager:addEntity('passengerNPC', passenger)
            TextManager:add(coords, "Waiting for Uber", 30.0)
            
            -- Show greeting dialogue
            if Config.PassengerSystem.dialogue.enabled and rideData then
                CreateThread(function()
                    Wait(2000)
                    local greeting = Config.PassengerSystem.dialogue.greetings[math.random(#Config.PassengerSystem.dialogue.greetings)]
                    greeting = string.gsub(greeting, "%%s", rideData.destinationName or "destination")
                    NotificationManager:show('Passenger', greeting, 'info', 4000)
                end)
            end
            
            print("^2[UBER] Passenger NPC spawned successfully^0")
            return passenger
        else
            print("^1[UBER] Failed to create passenger NPC after timeout^0")
            return nil
        end
    end,
    
    makePassengerEnterVehicle = function(self)
        local passenger = StateManager.entities.passengerNPC
        if not passenger or not DoesEntityExist(passenger) then return end
        
        local playerPed = PlayerPedId()
        local vehicle = GetVehiclePedIsIn(playerPed, false)
        
        if not vehicle or vehicle == 0 then return end
        
        -- Find empty seat
        local seat = -1
        for i = 0, GetVehicleMaxNumberOfPassengers(vehicle) - 1 do
            if IsVehicleSeatFree(vehicle, i) then
                seat = i
                break
            end
        end
        
        if seat == -1 then return end
        
        ClearPedTasks(passenger)
        TaskEnterVehicle(passenger, vehicle, 10000, seat, 1.0, 1, 0)
        
        NotificationManager:showProgressBar("Passenger getting in...", Config.PassengerSystem.waitTime)
        
        -- Monitor entry
        CreateThread(function()
            local timeout = 0
            while not IsPedInVehicle(passenger, vehicle, false) and timeout < 15000 do
                Wait(500)
                timeout = timeout + 500
            end
            
            if IsPedInVehicle(passenger, vehicle, false) then
                NotificationManager:show('Uber Driver', 'Passenger is aboard! Drive to the destination.', 'success')
                TextManager:clear()
            end
        end)
    end,
    
    -- CORRECTED: Enhanced NPC exit with completion callback
    removePassengerAtDestination = function(self, destinationCoords, onComplete)
        local passenger = StateManager.entities.passengerNPC
        if not passenger or not DoesEntityExist(passenger) then 
            if onComplete then onComplete() end
            return 
        end
        
        local playerPed = PlayerPedId()
        local vehicle = GetVehiclePedIsIn(playerPed, false)
        
        if vehicle and vehicle ~= 0 and IsPedInVehicle(passenger, vehicle, false) then
            TaskLeaveVehicle(passenger, vehicle, 0)
            
            -- Show dialogue
            if Config.PassengerSystem.dialogue.enabled then
                CreateThread(function()
                    Wait(Config.PassengerSystem.exitTime)
                    local farewell = Config.PassengerSystem.dialogue.dropoff[math.random(#Config.PassengerSystem.dialogue.dropoff)]
                    NotificationManager:show('Passenger', farewell, 'success', 4000)
                end)
            end
            
            -- Handle exit and walking with completion callback
            CreateThread(function()
                local timeout = 0
                
                -- PHASE 1: Wait for exit from vehicle
                while IsPedInVehicle(passenger, vehicle, false) and timeout < 10000 do
                    Wait(500)
                    timeout = timeout + 500
                end
                
                -- PHASE 2: Handle walking to destination (if NPC system enabled)
                if DoesEntityExist(passenger) and destinationCoords then
                    TaskGoStraightToCoord(passenger, destinationCoords.x, destinationCoords.y, destinationCoords.z, 1.0, -1, 0.0, 0.0)
                    
                    -- Monitor walking progress
                    local walkTimeout = 0
                    local maxWalkTime = 30000 -- 30 seconds max walk time
                    
                    while DoesEntityExist(passenger) and walkTimeout < maxWalkTime do
                        local npcCoords = GetEntityCoords(passenger)
                        local distanceToDestination = #(npcCoords - destinationCoords)
                        
                        -- Check if NPC reached destination (within 5 units)
                        if distanceToDestination < 5.0 then
                            break
                        end
                        
                        Wait(1000)
                        walkTimeout = walkTimeout + 1000
                    end
                else
                    -- No destination coords, just wait for exit
                    Wait(2000)
                end
                
                -- PHASE 3: Cleanup and signal completion
                StateManager:removeEntity('passengerNPC')
                
                -- CRITICAL: Signal that NPC exit process is complete
                if onComplete then 
                    onComplete() 
                end
                
                print("^2[UBER] NPC exit process completed^0")
            end)
        else
            -- NPC not in vehicle, complete immediately
            StateManager:removeEntity('passengerNPC')
            if onComplete then onComplete() end
        end
    end
}

-- ============================================================================
-- 8. UI MANAGER - LEVEL 4 (Full Definition - Depends: StateManager, NotificationManager)
-- FIXED: Dependency order and forward declaration issues
-- ============================================================================
UIManager.openUberMenu = function(self)
    local options = {}
    
    if not StateManager.isDriver then
        table.insert(options, {
            title = 'Become a Driver',
            description = 'Start driving for Uber and earn money',
            icon = 'fas fa-car',
            onSelect = function()
                self:openVehicleSelectionMenu()
            end
        })
    else
        table.insert(options, {
            title = 'Stop Driving',
            description = 'Go offline as an Uber driver',
            icon = 'fas fa-stop-circle',
            onSelect = function()
                TriggerServerEvent('uber:server:goOfflineWithTaxi', StateManager.spawnedTaxiNetId)
                -- RideManager cleanup will be set after RideManager is defined
                if RideManager then
                    RideManager:cleanup()
                end
            end
        })
    end
    
    -- Earnings options
    if Config.EarningsSystem.enabled then
        table.insert(options, {
            title = 'View Earnings',
            description = 'Check your driving statistics and earnings',
            icon = 'fas fa-chart-line',
            onSelect = function()
                TriggerServerEvent('uber:server:getEarningsStats')
            end
        })
        
        if StateManager.isDriver then
            table.insert(options, {
                title = 'Session Stats',
                description = string.format('Session: $%d | Rides: %d', 
                    StateManager.sessionEarnings.earnings, StateManager.sessionEarnings.rides),
                icon = 'fas fa-clock',
                onSelect = function()
                    self:showSessionStats()
                end
            })
        end
        
        if Config.EarningsSystem.showTopDrivers then
            table.insert(options, {
                title = 'Top Drivers',
                description = 'View the top earning drivers leaderboard',
                icon = 'fas fa-trophy',
                onSelect = function()
                    TriggerServerEvent('uber:server:getTopDrivers')
                end
            })
        end
    end
    
    -- Passenger options
    if not StateManager.isInRide and not StateManager.isDriver then
        table.insert(options, {
            title = 'Request Ride',
            description = 'Request an Uber to your destination',
            icon = 'fas fa-taxi',
            onSelect = function()
                self:openDestinationMenu()
            end
        })
    end
    
    if StateManager.isInRide then
        table.insert(options, {
            title = 'Cancel Ride',
            description = 'Cancel your current ride',
            icon = 'fas fa-times',
            onSelect = function()
                TriggerServerEvent('uber:server:cancelRide', StateManager.currentRideId)
            end
        })
    end
    
    lib.registerContext({
        id = 'uber_main_menu',
        title = 'Uber Depot',
        options = options
    })
    
    lib.showContext('uber_main_menu')
end

UIManager.openVehicleSelectionMenu = function(self)
    local vehicleOptions = {}
    
    for _, vehicle in pairs(Config.TaxiVeh) do
        table.insert(vehicleOptions, {
            value = vehicle.model,
            label = vehicle.label,
            description = vehicle.description
        })
    end
    
    table.insert(vehicleOptions, {
        value = 'own',
        label = 'Use My Own Vehicle',
        description = 'Drive with your current vehicle'
    })
    
    local input = lib.inputDialog('Uber Driver Registration', {
        {
            type = 'select',
            label = 'Choose your taxi:',
            description = 'Select a company vehicle or use your own',
            options = vehicleOptions,
            required = true
        }
    })
    
    if not input then return end
    
    local selectedVehicle = input[1]
    
    if selectedVehicle == 'own' then
        TriggerServerEvent('uber:server:registerDriver')
    else
        TriggerServerEvent('uber:server:requestTaxiAndRegister', selectedVehicle)
    end
end

UIManager.openDestinationMenu = function(self)
    local options = {}
    
    for _, destination in pairs(Config.PopularDestinations) do
        table.insert(options, {
            title = destination.name,
            description = 'Request ride to ' .. destination.name,
            icon = 'fas fa-map-marker-alt',
            onSelect = function()
                local pickup = GetEntityCoords(PlayerPedId())
                TriggerServerEvent('uber:server:requestRide', pickup, destination.coords)
                NotificationManager:show('Uber', 'Looking for drivers nearby...', 'info')
            end
        })
    end
    
    table.insert(options, {
        title = 'Custom Destination',
        description = 'Use your waypoint as destination',
        icon = 'fas fa-crosshairs',
        onSelect = function()
            local waypoint = GetFirstBlipInfoId(8)
            if not DoesBlipExist(waypoint) then
                NotificationManager:show('Uber', 'Set a waypoint on your map first!', 'error')
                return
            end
            
            local coords = GetBlipInfoIdCoord(waypoint)
            local pickup = GetEntityCoords(PlayerPedId())
            TriggerServerEvent('uber:server:requestRide', pickup, coords)
            NotificationManager:show('Uber', 'Looking for drivers nearby...', 'info')
        end
    })
    
    lib.registerContext({
        id = 'uber_destination_menu',
        title = 'Choose Destination',
        menu = 'uber_main_menu',
        options = options
    })
    
    lib.showContext('uber_destination_menu')
end

UIManager.showSessionStats = function(self)
    local bonusText = "nigger"
    if Config.BonusSystem.enabled then
        local remaining = Config.BonusSystem.ridesRequired - (StateManager.sessionEarnings.completedForBonus or 0)
        bonusText = string.format('\nBonus Progress: %d/%d rides\nBonuses Earned: %d', 
            (StateManager.sessionEarnings.completedForBonus or 0), 
            Config.BonusSystem.ridesRequired,
            (StateManager.sessionEarnings.totalBonuses or 0))
    end
    
    NotificationManager:show('Session Statistics', 
        string.format('Earnings: $%d\nTotal Rides: %d\nPlayer Rides: %d\nNPC Rides: %d%s', 
        StateManager.sessionEarnings.earnings, StateManager.sessionEarnings.rides, 
        StateManager.sessionEarnings.playerRides, StateManager.sessionEarnings.npcRides, bonusText), 'info', 10000)
end

UIManager.showNPCCallout = function(self, npcRideId, pickup, destination, destinationName, npcName, fare, pickupName)
    local pickupLocationName = pickupName or "Unknown Location"
    
    lib.registerContext({
        id = 'uber_npc_callout',
        title = 'NPC Ride Request',
        options = {
            {
                title = 'Accept Ride',
                description = string.format('Passenger: %s\nPickup: %s\nDestination: %s\nFare: $%d', 
                    npcName, pickupLocationName, destinationName, fare),
                icon = 'fas fa-check',
                onSelect = function()
                    TriggerServerEvent('uber:server:acceptNPCRide', npcRideId)
                end
            },
            {
                title = 'Decline',
                description = 'Decline this NPC ride',
                icon = 'fas fa-times',
                onSelect = function()
                    TriggerServerEvent('uber:server:declineNPCRide', npcRideId)
                end
            }
        }
    })
    
    lib.showContext('uber_npc_callout')
    PlaySoundFrontend(-1, "Menu_Accept", "Phone_SoundSet_Default", 1)
end

-- ============================================================================
-- 9. RIDE MANAGER - LEVEL 5 (Depends: StateManager, NotificationManager, BlipManager, TextManager, NPCManager)
-- ============================================================================
local RideManager = {
    startLocationUpdates = function(self)
        CreateThread(function()
            while StateManager.isDriver do
                local coords = GetEntityCoords(PlayerPedId())
                TriggerServerEvent('uber:server:updateLocation', coords)
                Wait(5000)
            end
        end)
    end,
    
    startNPCRide = function(self, npcRideId, rideData)
        StateManager:setRideStatus(true, npcRideId)
        
        NotificationManager:show('Uber Driver', 'NPC ride: ' .. rideData.npcName .. ' to ' .. rideData.destinationName, 'info')
        
        if Config.NPCCallouts.showBlips then
            BlipManager:create('npcPickup', rideData.pickup, 'npc_pickup', 'NPC Pickup: ' .. rideData.npcName)
        end
        
        SetNewWaypoint(rideData.pickup.x, rideData.pickup.y)
        
        if Config.PassengerSystem.enabled then
            NPCManager:spawnPassengerNPC(rideData.pickup, rideData)
        end
        
        self:monitorNPCPickupArrival(rideData.pickup, rideData.destination, rideData.destinationName, npcRideId)
    end,
    
    monitorNPCPickupArrival = function(self, pickup, destination, destinationName, npcRideId)
        CreateThread(function()
            while StateManager.currentRideId == npcRideId do
                local playerPos = GetEntityCoords(PlayerPedId())
                local distance = #(playerPos - pickup)
                
                if distance < 15.0 then
                    BlipManager:remove('npcPickup')
                    TextManager:clear()
                    
                    if Config.PassengerSystem.enabled and StateManager.entities.passengerNPC then
                        NPCManager:makePassengerEnterVehicle()
                    else
                        NotificationManager:show('Uber Driver', 'NPC picked up! Going to ' .. destinationName, 'success')
                    end
                    
                    if Config.NPCCallouts.showBlips then
                        BlipManager:create('npcDestination', destination, 'npc_destination', 'NPC Destination: ' .. destinationName)
                    end
                    
                    SetNewWaypoint(destination.x, destination.y)
                    TextManager:add(destination, "Drop off passenger", 50.0)
                    
                    self:monitorNPCDestinationArrival(destination, npcRideId)
                    break
                end
                
                Wait(2000)
            end
        end)
    end,
    
    -- CORRECTED: NPC destination arrival with proper synchronization
    monitorNPCDestinationArrival = function(self, destination, npcRideId)
        CreateThread(function()
            while StateManager.currentRideId == npcRideId do
                local playerPos = GetEntityCoords(PlayerPedId())
                local distance = #(playerPos - destination)
                
                if distance < 25.0 then
                    NotificationManager:show('Uber Driver', 'NPC destination reached! Waiting for passenger to exit...', 'info')
                    
                    if Config.PassengerSystem.enabled and StateManager.entities.passengerNPC then
                        -- CRITICAL: Wait for NPC exit completion before finishing ride
                        NPCManager:removePassengerAtDestination(destination, function()
                            -- This callback is triggered when NPC has fully exited and walked away
                            NotificationManager:show('Uber Driver', 'Passenger exited safely! Ride completed.', 'success')
                            TextManager:clear()
                            TriggerServerEvent('uber:server:completeNPCRide', npcRideId)
                        end)
                    else
                        -- No NPC system, complete immediately
                        NotificationManager:show('Uber Driver', 'NPC ride completed!', 'success')
                        TextManager:clear()
                        TriggerServerEvent('uber:server:completeNPCRide', npcRideId)
                    end
                    
                    break
                end
                
                Wait(2000)
            end
        end)
    end,
    
    startPlayerRide = function(self, rideId, pickup, destination, passengerName)
        StateManager:setRideStatus(true, rideId)
        
        NotificationManager:show('Uber Driver', 'New ride: ' .. passengerName, 'info')
        
        BlipManager:create('pickup', pickup, 'pickup', 'Passenger Pickup')
        SetNewWaypoint(pickup.x, pickup.y)
        TextManager:add(pickup, "Pick up " .. passengerName, 50.0)
        
        self:monitorPickupArrival(pickup, destination, rideId)
    end,
    
    monitorPickupArrival = function(self, pickup, destination, rideId)
        CreateThread(function()
            while StateManager.currentRideId == rideId do
                local playerPos = GetEntityCoords(PlayerPedId())
                local distance = #(playerPos - pickup)
                
                if distance < 15.0 then
                    BlipManager:remove('pickup')
                    TextManager:clear()
                    TriggerServerEvent('uber:server:arrivedAtPickup', rideId)
                    
                    NotificationManager:show('Uber Driver', 'Arrived at pickup! Wait for passenger.', 'success')
                    
                    BlipManager:create('destination', destination, 'destination', 'Destination')
                    SetNewWaypoint(destination.x, destination.y)
                    TextManager:add(destination, "Drop off passenger", 50.0)
                    
                    self:monitorDestinationArrival(destination, rideId)
                    break
                end
                
                Wait(2000)
            end
        end)
    end,
    
    monitorDestinationArrival = function(self, destination, rideId)
        CreateThread(function()
            while StateManager.currentRideId == rideId do
                local playerPos = GetEntityCoords(PlayerPedId())
                local distance = #(playerPos - destination)
                
                if distance < 25.0 then
                    NotificationManager:show('Uber Driver', 'Destination reached! Completing ride...', 'success')
                    TextManager:clear()
                    TriggerServerEvent('uber:server:completeRide', rideId)
                    break
                end
                
                Wait(2000)
            end
        end)
    end,
    
    cleanup = function(self)
        StateManager:setRideStatus(false)
        StateManager:setDriverStatus(false)
        BlipManager:cleanup()
        TextManager:clear()
        StateManager:cleanup()
    end
}

-- ============================================================================
-- 10. INITIALIZATION MANAGERS
-- ============================================================================
local InitManager = {
    start = function(self)
        CreateThread(function()
            Wait(2000)
            NPCManager:spawnUberNPC()
            TextManager:startRenderThread()
        end)
    end
}

-- ============================================================================
-- 11. EVENT HANDLERS - ALL EVENT LISTENERS WITH QBOX COMPATIBILITY
-- ============================================================================

-- Initialization Events
AddEventHandler('onResourceStart', function(resourceName)
    if GetCurrentResourceName() == resourceName then
        InitManager:start()
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if GetCurrentResourceName() == resourceName then
        RideManager:cleanup()
    end
end)

-- FIXED: QBox Compatible Player Loading Events
local function initializeUberSystem()
    CreateThread(function()
        Wait(3000)
        NPCManager:spawnUberNPC()
    end)
end

-- QBox primary event
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', initializeUberSystem)

-- QBox alternative event (if available)
if Framework == 'qbx' then
    RegisterNetEvent('qbx_core:client:playerLoaded', initializeUberSystem)
end

-- Driver Events
RegisterNetEvent('uber:client:driverRegistered')
AddEventHandler('uber:client:driverRegistered', function()
    StateManager:setDriverStatus(true)
    RideManager:startLocationUpdates()
    NotificationManager:show('Uber Driver', 'You are now online! Wait for ride requests and NPC callouts.', 'success')
end)

-- Vehicle Events
RegisterNetEvent('uber:client:receiveVehicle')
AddEventHandler('uber:client:receiveVehicle', function(netId, vehicleModel, vehicleLabel)
    VehicleManager:handleVehicleReceived(netId, vehicleModel, vehicleLabel)
end)

RegisterNetEvent('uber:client:taxiSpawnFailed')
AddEventHandler('uber:client:taxiSpawnFailed', function()
    NotificationManager:show('Uber', 'Failed to spawn company taxi!', 'error')
end)

RegisterNetEvent('uber:client:taxiDeleted')
AddEventHandler('uber:client:taxiDeleted', function()
    StateManager.spawnedTaxiNetId = nil
    NotificationManager:show('Uber', 'Company taxi returned.', 'info')
end)

RegisterNetEvent('uber:client:driverOffline')
AddEventHandler('uber:client:driverOffline', function()
    print("^2[UBER] Driver offline confirmed by server^0")
    RideManager:cleanup()
    NotificationManager:show('Uber', 'You are now offline', 'info')
end)

-- NPC Ride Events
RegisterNetEvent('uber:client:npcCallout')
AddEventHandler('uber:client:npcCallout', function(npcRideId, pickup, destination, destinationName, npcName, fare, pickupName)
    UIManager:showNPCCallout(npcRideId, pickup, destination, destinationName, npcName, fare, pickupName)
end)

RegisterNetEvent('uber:client:startNPCRide')
AddEventHandler('uber:client:startNPCRide', function(npcRideId, rideData)
    RideManager:startNPCRide(npcRideId, rideData)
end)

-- Player Ride Events
RegisterNetEvent('uber:client:rideAccepted')
AddEventHandler('uber:client:rideAccepted', function(rideId, driverName, driverCoords)
    StateManager:setRideStatus(true, rideId)
    NotificationManager:show('Uber', 'Driver found: ' .. driverName, 'success')
    BlipManager:create('driver', driverCoords, 'driver_location', 'Your Uber Driver')
end)

RegisterNetEvent('uber:client:driverArrived')
AddEventHandler('uber:client:driverArrived', function()
    BlipManager:remove('driver')
    NotificationManager:show('Uber', 'Your driver has arrived! Get in the vehicle.', 'info')
end)

RegisterNetEvent('uber:client:startRide')
AddEventHandler('uber:client:startRide', function(rideId, pickup, destination, passengerName)
    RideManager:startPlayerRide(rideId, pickup, destination, passengerName)
end)

-- Completion Events
RegisterNetEvent('uber:client:rideCompleted')
AddEventHandler('uber:client:rideCompleted', function()
    BlipManager:removeAll()
    TextManager:clear()
    StateManager:removeEntity('passengerNPC')
    
    if StateManager.isDriver then
        StateManager:setRideStatus(false)
        NotificationManager:show('Uber Driver', 'Ride completed! You are now available for new rides.', 'success')
    else
        StateManager:setRideStatus(false)
        NotificationManager:show('Uber', 'Thank you for using Uber!', 'success')
    end
end)

RegisterNetEvent('uber:client:rideCancelled')
AddEventHandler('uber:client:rideCancelled', function()
    BlipManager:removeAll()
    TextManager:clear()
    StateManager:setRideStatus(false)
    NotificationManager:show('Uber', 'Ride was cancelled', 'error')
end)

-- Earnings Events
RegisterNetEvent('uber:client:earningsUpdate')
AddEventHandler('uber:client:earningsUpdate', function(earnings)
    StateManager:updateSessionEarnings(earnings)
end)

-- Add this new event handler to your client event handlers section
RegisterNetEvent('uber:client:bonusAwarded')
AddEventHandler('uber:client:bonusAwarded', function(bonusAmount, totalBonuses)
    NotificationManager:show('Bonus Earned!', 
        string.format('Interval bonus: $%d\nTotal bonuses: %d', bonusAmount, totalBonuses), 
        'success', 8000)
    
    -- Optional: Play sound effect
    PlaySoundFrontend(-1, "CHECKPOINT_PERFECT", "HUD_MINI_GAME_SOUNDSET", 1)
end)

RegisterNetEvent('uber:client:sessionSummary')
AddEventHandler('uber:client:sessionSummary', function(summary)
    NotificationManager:show('Session Complete', 
        string.format('Total: $%d | Rides: %d | Players: %d | NPCs: %d | Time: %s', 
        summary.earnings, summary.rides, summary.playerRides, 
        summary.npcRides, summary.timeWorked), 'success', 10000)
end)

RegisterNetEvent('uber:client:receiveEarningsStats')
AddEventHandler('uber:client:receiveEarningsStats', function(stats)
    local options = {}
    
    table.insert(options, {
        title = 'Session Statistics',
        description = string.format('Earnings: $%d | Rides: %d | Player: %d | NPC: %d', 
            stats.session.earnings, stats.session.rides, 
            stats.session.playerRides, stats.session.npcRides),
        icon = 'fas fa-clock'
    })
    
    if Config.EarningsSystem.trackInDatabase then
        table.insert(options, {
            title = 'Lifetime Statistics',
            description = string.format('Total: $%d | Rides: %d | Last: %s', 
                stats.lifetime.total_earnings or 0, stats.lifetime.total_rides or 0, 
                stats.lifetime.last_ride_date or 'Never'),
            icon = 'fas fa-chart-bar'
        })
    end
    
    lib.registerContext({
        id = 'uber_earnings_menu',
        title = 'Driver Earnings',
        menu = 'uber_main_menu',
        options = options
    })
    
    lib.showContext('uber_earnings_menu')
end)

RegisterNetEvent('uber:client:receiveTopDrivers')
AddEventHandler('uber:client:receiveTopDrivers', function(topDrivers)
    local options = {}
    
    if #topDrivers == 0 then
        table.insert(options, {
            title = 'No Data Available',
            description = 'No drivers have completed rides yet',
            icon = 'fas fa-info-circle'
        })
    else
        for _, driver in ipairs(topDrivers) do
            local medal = ''
            if driver.rank == 1 then medal = '🥇 '
            elseif driver.rank == 2 then medal = '🥈 '
            elseif driver.rank == 3 then medal = '🥉 '
            end
            
            table.insert(options, {
                title = medal .. driver.name,
                description = string.format('Rank #%d | $%d earned | %d rides', 
                    driver.rank, driver.earnings, driver.rides),
                icon = 'fas fa-user'
            })
        end
    end
    
    lib.registerContext({
        id = 'uber_top_drivers_menu',
        title = 'Top Drivers Leaderboard',
        menu = 'uber_main_menu',
        options = options
    })
    
    lib.showContext('uber_top_drivers_menu')
end)

-- ============================================================================
-- 12. COMMANDS AND KEYMAPPING
-- ============================================================================
RegisterCommand(Config.Command, function()
    UIManager:openUberMenu()
end, false)

RegisterKeyMapping(Config.Command, 'Open Uber App', 'keyboard', 'F6')