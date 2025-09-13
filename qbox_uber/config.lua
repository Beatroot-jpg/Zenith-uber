Config = {}

Config.Command = 'uber'

-- Static $2000 payout
Config.Pricing = {
    baseFare = 2000
}

-- Earnings System
Config.EarningsSystem = {
    enabled = true,
    trackInDatabase = true, -- Set to false to only track session earnings
    showTopDrivers = true, -- Show leaderboard
    topDriversCount = 10
}

-- Security Configuration
Config.Security = {
    rateLimits = {
        requestRide = {window = 30000, max = 5},       -- 5 requests per 30 seconds
        registerDriver = {window = 60000, max = 2},    -- 2 registrations per minute
        acceptRide = {window = 5000, max = 5},         -- 5 accepts per 5 seconds
        locationUpdate = {window = 1000, max = 2},     -- 2 updates per second
        getStats = {window = 10000, max = 5}           -- 5 stats requests per 10 seconds
    }
}

-- Debug Configuration
Config.Debug = {
    enabled = false,
    verboseLogging = false,
    showEntityIds = false
}

-- Visual Enhancements
Config.VisualEnhancements = {
    -- Enhanced Blips
    blips = {
        pickup = {
            sprite = 280,
            color = 46, -- Bright green
            scale = 1.2,
            route = true,
            pulseEnabled = true
        },
        destination = {
            sprite = 162,
            color = 1, -- Red
            scale = 1.2,
            route = true,
            pulseEnabled = false
        },
        npc_pickup = {
            sprite = 280,
            color = 5, -- Yellow
            scale = 1.1,
            route = true,
            pulseEnabled = true
        },
        npc_destination = {
            sprite = 162,
            color = 3, -- Blue
            scale = 1.1,
            route = true,
            pulseEnabled = false
        },
        driver_location = {
            sprite = 225,
            color = 2, -- Green
            scale = 1.0,
            route = false,
            pulseEnabled = true
        },
        -- FIXED: Added missing custom blip for Uber depot
        custom = {
            sprite = 198,
            color = 5,
            scale = 0.8,
            route = false,
            pulseEnabled = false
        }
    },
    -- 3D Text
    show3DText = true,
    textDistance = 50.0,
    -- Progress Bars
    showProgressBars = true,
    -- Enhanced Notifications
    detailedNotifications = true,
    notificationDuration = 5000
}

-- Passenger Interaction System
Config.PassengerSystem = {
    enabled = true,
    spawnRealNPCs = true, -- Spawn actual NPCs that get in the car
    -- FIXED: Validated NPC models for better compatibility
    npcModels = {
        'a_f_y_business_01', 'a_f_y_business_02', 'a_f_y_business_03',
        'a_m_y_business_01', 'a_m_y_business_02', 'a_m_y_business_03',
        'a_f_m_business_02', 'a_m_m_business_01', 'a_f_y_hipster_01',
        'a_m_y_hipster_01', 'a_f_y_tourist_01', 'a_m_y_tourist_01',
        -- Added more reliable fallback models
        'a_f_m_tourist_01', 'a_m_m_tourist_01', 'a_f_y_bevhills_01',
        'a_m_y_bevhills_01', 'a_f_m_bevhills_01', 'a_m_m_bevhills_01'
    },
    -- Dialogue system
    dialogue = {
        enabled = true,
        greetings = {
            "Hello! Thank you for picking me up.",
            "Hi there! I'm heading to %s.",
            "Thanks for the ride!",
            "Perfect timing, I really needed a ride.",
            "Great! Let's go to %s please."
        },
        dropoff = {
            "Thank you so much! Have a great day.",
            "Perfect! Thanks for the ride.",
            "Excellent service, thank you!",
            "Much appreciated! Take care.",
            "Thanks! Here's your payment."
        }
    },
    -- Passenger behavior
    waitTime = 3000, -- How long passenger waits before getting in
    exitTime = 2000,  -- FIXED: Added missing exitTime configuration
    tipsEnabled = true,
    tipChance = 0.3, -- 30% chance of tip
    tipAmount = {min = 100, max = 500}
}

-- Uber Depot NPC - Validated model
Config.UberDepot = {
    coords = vec3(900.43, -156.69, 74.17),
    heading = 240.0,
    model = 'a_m_m_business_01', -- Reliable model
    scenario = 'WORLD_HUMAN_CLIPBOARD',
    blip = {
        enabled = true,
        sprite = 198,
        color = 5,
        scale = 0.8,
        label = 'Uber Depot'
    }
}

Config.TaxiVeh = {
    {
        model = 'taxi',
        label = 'Classic Taxi',
        description = 'Standard yellow taxi cab'
    },
    {
        model = 'dccasterope',
        label = 'Asterope Taxi',
        description = 'Modern sedan taxi'
    },
    {
        model = 'dcccabby',
        label = 'Cabby Taxi',
        description = 'Large taxi'
    },
    {
        model = 'dccdilettante',
        label = 'Dilettante Taxi',
        description = 'Electric taxi'
    },
}

-- Interval Bonus System
Config.BonusSystem = {
    enabled = true,
    ridesRequired = 5,     -- Every 5 completed rides
    bonusAmount = 5000,    -- $5,000 bonus
    resetOnOffline = false -- Keep progress when going offline
}

-- Vehicle Spawning Configuration - QBox Compatible
Config.VehicleSpawn = {
    coords = vector4(900.73, -187.19, 73.8, 328.56),
    deleteOnOffline = true,
    giveKeys = true,
    teleportToVehicle = true,
    keySystem = 'qbx_vehiclekeys', -- FIXED: Changed to QBox compatible system
}

Config.NPCCallouts = {
    enabled = true,
    minInterval = 5000,  -- 5 seconds for testing
    maxInterval = 10000, -- 10 seconds for testing
    maxDistance = 5000,  -- Increase range for testing
    minDistance = 100,   -- Reduce minimum for testing
    payment = 2000,
    showBlips = true,
}

-- NPC Names for callouts
Config.NPCNames = {
    "Sarah Johnson", "Mike Davis", "Emma Wilson", "Jake Thompson", "Lisa Garcia",
    "David Brown", "Amy Miller", "Chris Anderson", "Maria Rodriguez", "Kevin Lee",
    "Jessica Taylor", "Ryan White", "Ashley Martinez", "Brandon Clark", "Nicole Lewis",
    "Tyler Walker", "Samantha Hall", "Jordan Allen", "Rachel Young", "Alex King"
}

-- Unified locations for both pickups and destinations - Updated with proper ground-level coordinates
Config.RideLocations = {
    { name = 'Jewelry Store', coords = vector3(-635.19, -234.98, 37.95) },
    { name = 'Sandy Fire Station', coords = vector3(1693.55, 3607.28, 35.37) },
    { name = 'Mirror Park Shopping Centre', coords = vector3(1144.80, -465.54, 66.65) },
    { name = 'Weazel Plaza', coords = vector3(-842.96, -415.96, 36.63) },
    { name = 'Pacific Bluffs Petrol Station', coords = vector3(-2071.47, -311.79, 13.31) },
    { name = 'Casino', coords = vector3(924.50, 48.74, 81.10) },
    { name = 'Strawberry Morgue', coords = vector3(233.73, -1387.02, 30.67) },
    { name = 'MRPD', coords = vector3(417.72, -992.02, 29.33) },
    { name = 'Vinewood Sign', coords = vector3(782.47, 1281.19, 360.29) },
    { name = 'Sandy Shores Store', coords = vector3(1966.22, 3737.93, 32.19) },
    { name = 'Airport Upper', coords = vector3(-1037.51, -2737.92, 20.16) },
    { name = 'Master Baiter, Pier', coords = vector3(-1820.67, -1220.02, 13.01) },
    { name = 'Observatory Lookout', coords = vector3(-342.46, 1144.29, 325.72) },
    { name = 'Kortz Center', coords = vector3(-2332.05, 265.79, 169.60) },
    { name = 'University', coords = vector3(-1614.06, 189.40, 60.02) },
    { name = 'Eclipse Towers', coords = vector3(-773.89, 306.47, 85.70) },
    { name = 'Bean Machine', coords = vector3(-629.07, 248.80, 81.58) },
    { name = 'Cinema', coords = vector3(294.60, 184.95, 104.26) },
    { name = 'Pink Cage Motel', coords = vector3(328.28, -203.10, 54.08) },
    { name = 'Davis Monument', coords = vector3(284.81, -1556.78, 29.39) },
    { name = 'Hospital Strawberry', coords = vector3(293.67, -1444.83, 29.96) },
    { name = 'Scrapyard', coords = vector3(-467.26, -1690.98, 18.93) },
    { name = 'Maze Arena', coords = vector3(-232.82, -2042.10, 27.75) },
    { name = 'Docks', coords = vector3(129.09, -2985.27, 6.95) },
    { name = 'Oil Fields', coords = vector3(1709.31, -1571.75, 112.60) }
}

-- Legacy support - keep for player destination menu (now references unified locations)
Config.PopularDestinations = Config.RideLocations