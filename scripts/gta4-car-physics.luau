-- GTA 4 Car Physics 1.1
-- Makes the car you drive lean, dive, slide and brake with GTA 4's handling values.
-- Switch it on or off in the pause menu, under VISE Plugins.

-- 1 = as in GTA 4, 0.5 = half, 2 = double. Used as soon as you save this file.
local SETTINGS = {
    lean = 1.0, -- how far the body leans in corners
    dive = 1.0, -- how far the nose dips when braking and lifts when pulling away
    wobble = 1.0, -- how long the body keeps rocking afterwards
    slide = 1.0, -- how much the car runs wide in corners
    longBrakes = 1.0, -- how much longer it takes to stop
}
local DEBUG = false -- true writes the lean, once a minute, to vise.log

----------------------------------------------------------------------------------------------

local ARM = 0.7 -- metres from the middle at which the body is pushed
local ROLL_K2, PITCH_K2 = 0.35, 1.7 -- how hard a car is to tip sideways and lengthwise (m^2)
local MOST_G = 11.0 -- m/s^2, more than this is a crash and not driving

-- The shape of a car, and how GTA 6's own cars answer
local G = 9.81
local HALF_WIDE, HALF_LONG = 0.75, 1.4 -- m: half the track, half the wheelbase
-- Height of the model's middle in metres, half the track, and how much GTA 6's own car dives
-- (rad per m/s^2). "tall" is set so that GTA 4's Cavalcade rolls about 10 and dips about 5
-- degrees and GTA 6's SUV 2 to 3, as measured in a side by side video of the two games. "low"
-- is set so that its Sentinel leans about 5 degrees driving round in a tight circle.
local SIZES = {
    low = { 0.70, HALF_WIDE, 0.0025 },
    tall = { 0.96, HALF_WIDE, 0.0045 },
    big = { 0.96, 1.0, 0.0045 },
}
local SIZE_OF_KIND: { [string]: string } = { suv = "tall", van = "tall", truck = "big" }
local TALL = "ambulance ambulance2 bobcatxl boxville burrito cavalcade3 contender landstalker2 minivan patriot3 rancher reblagts speedo"
local BIG = "airbus benson biff bus2 coach firetruk2 mule packer phantom3 rentalbus stockade"
-- How a GTA 6 car answers a push. A heavy van feels far less of the same push than a sports car.
-- 26 cars were pushed standing still, and their weight and size say most of it, so this is worked
-- out for whatever car is driven. Each row is a power law: the value of a car of 1800 kg, 2.1 m
-- wide, 5 m long and 1.5 m high, then the powers of its weight, width, length and height.
-- "feels" is the share of a push that arrives; springs and damping are per push.
local ANSWER = {
    rollFeels = { -0.718, 0.16, -0.62, -0.662, -1.203 },
    rollSpring = { 4.831, 0.064 },
    rollDamp = { 2.581, 0.198 },
    pitchFeels = { -0.455, -0.155, 0.13, -1.681, -0.479 },
    pitchSpring = { 4.471, 0.951 },
    pitchDamp = { 2.086, 1.079 },
}
local MIDDLE = { 1800, 2.1, 5, 1.5 }
local SMALLEST, LARGEST = { 1050, 1.85, 4.16, 1.24 }, { 9200, 3.3, 13.25, 3.5 } -- of the cars that were pushed
local ROLL_SELF = 0.45 -- how much cornering leans a car by itself, from driving
local HOLD_LEAN, MOST_LEAN, MOST_DIVE = math.rad(9), math.rad(12), math.rad(6) -- held in a corner, and swinging past it
local FADE_FROM, FADE_TO = math.sin(math.rad(11)), math.sin(math.rad(17))
-- A push that takes more than the car's weight off the inner wheels lifts them, so stay below it.
local LIFT_ROLL = 0.85 * G * HALF_WIDE / ROLL_K2
local LIFT_PITCH = 0.85 * G * HALF_LONG / PITCH_K2
-- Steering the body to GTA 4's lean: the lean against the road is read every tick, and what is
-- missing or too much is added to the push.
local FIX_ROLL, CALM_ROLL, FIX_PITCH, CALM_PITCH = 90, 5, 50, 4
local HOP = 0.3 -- s, wheels off the road for less than this only pause the push

local on = vise.storage.get("on") ~= false

local function call(name: string, sig: string, ...: any): (any, any, any)
    local ok, a, b, c = pcall(vise.native.call, name, sig, ...)
    if ok then
        return a, b, c
    end
    return nil, nil, nil
end

local function clamp(v: number, most: number): number
    return math.max(-most, math.min(most, v))
end

-- CARS ---------------------------------------------------------------------------------------

-- GTA 4's OWN NUMBERS, from its handling.dat: spring strength, damping (average of in and out),
-- height of the weight, tyre grip, brakes. First the typical car of each kind (the middle value
-- of GTA 4's cars of that kind), then the cars that are in both games.
local KINDS: { [string]: { number } } = {
    sports = { 2, 1.35, -0.18, 1.45, 0.34 }, -- 9 cars
    sedan = { 1.5, 1, -0.09, 1.2, 0.22 }, -- 35 cars
    muscle = { 1.2, 0.8, -0.14, 1.2, 0.2 }, -- 7 cars
    classic = { 1.2, 0.75, -0.04, 1.15, 0.15 }, -- 6 cars
    suv = { 1.4, 0.875, -0.16, 1.1, 0.2 }, -- 10 cars
    van = { 2, 1, -0.1, 1.05, 0.2 }, -- 7 cars
    truck = { 1.3, 1, -0.15, 0.9, 0.2 }, -- 9 cars
}
local SAME: { [string]: { number } } = {
    airbus = { 1, 0.85, -0.2, 0.9, 0.15 }, -- BUS
    airtug = { 4, 1.5, -0.2, 1.15, 0.4 }, -- AIRTUG
    ambulance = { 1, 0.95, -0.15, 1.15, 0.3 }, -- AMBULANCE
    ambulance2 = { 1, 0.95, -0.15, 1.15, 0.3 }, -- AMBULANCE
    banshee = { 2, 1.5, -0.18, 1.5, 0.45 }, -- BANSHEE
    benson = { 1, 1.15, -0.1, 0.85, 0.2 }, -- BENSON
    biff = { 1, 0.9, -0.2, 0.85, 0.2 }, -- BIFF
    blista2 = { 1.8, 1.25, -0.13, 1.5, 0.3 }, -- BLISTA
    bobcatxl = { 1.5, 0.7, -0.17, 1.1, 0.19 }, -- BOBCAT
    boxville = { 2, 1, -0.1, 0.95, 0.2 }, -- BOXVILLE
    buccaneer = { 1.3, 0.8, -0.24, 1.15, 0.2 }, -- BUCCANEER
    burrito = { 1.2, 0.85, -0.23, 1.15, 0.2 }, -- BURRITO
    bus2 = { 1, 0.85, -0.2, 0.9, 0.15 }, -- BUS
    cavalcade3 = { 1.1, 0.8, -0.3, 1.1, 0.2 }, -- CAVCADE
    coach = { 1, 0.85, -0.2, 0.9, 0.15 }, -- BUS
    comet7 = { 2.4, 1.7, -0.21, 1.5, 0.34 }, -- COMET
    cometretro = { 2.4, 1.7, -0.21, 1.5, 0.34 }, -- COMET
    contender = { 1.5, 0.9, -0.07, 1.15, 0.2 }, -- CONTENDER
    coquette = { 2, 1.2, -0.05, 1.45, 0.35 }, -- COQUETTE
    coquette2 = { 2, 1.2, -0.05, 1.45, 0.35 }, -- COQUETTE
    coquette4 = { 2, 1.2, -0.05, 1.45, 0.35 }, -- COQUETTE
    emperor = { 1.4, 0.95, -0.05, 1.1, 0.15 }, -- EMPEROR
    feroci = { 1.7, 1.5, -0.02, 1.25, 0.22 }, -- FEROCI
    firetruk2 = { 1, 1.2, -0.35, 0.85, 0.2 }, -- FIRETRUK
    forklift = { 4, 1.5, -0.3, 0.9, 0.2 }, -- FORKLIFT
    futo = { 1.8, 1.1, -0.1, 1.35, 0.23 }, -- FUTO
    infernus2 = { 2, 1.65, -0.18, 1.4, 0.4 }, -- INFERNUS
    intruder = { 1.4, 1.3, -0.15, 1.2, 0.24 }, -- INTRUDER
    landstalker2 = { 1.4, 1, 0.05, 1.05, 0.16 }, -- LANSTALK
    manana = { 1.1, 0.65, -0.08, 1.1, 0.14 }, -- MANANA
    minivan = { 1.6, 1, -0.18, 1.15, 0.2 }, -- MINIVAN
    mule = { 1.4, 1, -0.4, 0.9, 0.15 }, -- MULE
    packer = { 1.4, 1, -0.2, 0.9, 0.2 }, -- PACKER
    patriot3 = { 1.2, 0.8, -0.15, 1.1, 0.22 }, -- PATRIOT
    phantom3 = { 1, 0.6, -0.3, 1.1, 0.2 }, -- PHANTOM
    pmp700 = { 1.4, 0.7, -0.12, 1.25, 0.25 }, -- PMP600
    primo = { 1.2, 0.8, -0.09, 1.05, 0.23 }, -- PRIMO
    rancher = { 1.5, 0.7, -0.1, 1.05, 0.2 }, -- RANCHER
    reblagts = { 1.4, 1.1, -0.18, 1.15, 0.24 }, -- REBLA
    rentalbus = { 1, 0.85, -0.2, 0.9, 0.15 }, -- BUS
    ripley = { 2, 1.9, -0.4, 1.15, 0.1 }, -- RIPLEY
    ruiner = { 1.8, 1.1, -0.32, 1.35, 0.25 }, -- RUINER
    schafter3 = { 1.6, 1.3, -0.09, 1.25, 0.27 }, -- SCHAFTER
    schafters = { 1.6, 1.3, -0.09, 1.25, 0.27 }, -- SCHAFTER
    sentinelclassic2 = { 2, 1.3, -0.26, 1.45, 0.26 }, -- SENTINEL
    speedo = { 2, 1, -0.1, 1.05, 0.2 }, -- SPEEDO
    stallion = { 1.2, 0.7, 0, 1.25, 0.4 }, -- STALLION
    stanier = { 1.5, 0.9, -0.12, 1.2, 0.2 }, -- TAXI
    stanier55 = { 1.5, 0.9, -0.12, 1.2, 0.2 }, -- TAXI
    stanierg2 = { 1.5, 0.9, -0.12, 1.2, 0.2 }, -- TAXI
    stockade = { 1, 0.75, 0.1, 1, 0.15 }, -- STOCKADE
    sultan = { 1.8, 1.05, 0, 1.25, 0.3 }, -- SULTAN
    vigero3 = { 1.4, 0.8, -0.24, 1.2, 0.2 }, -- VIGERO
    willard = { 1.4, 0.7, 0.02, 1.2, 0.15 }, -- WILLARD
}
-- GTA 6's other cars, by kind
local OTHERS: { [string]: string } = {
    sports = "carbonizzare cheetah2 elegy emerus furia growler italirsx jugular lasso neon sungrazer tempesta thrax vitello zorrusso",
    sedan = "akane animus arcturus asterope2 bogan buffalo buffalo6 chavosxs cypher dominator7 drafter fr36 greta grouse hermes hustler impaler5 jubilee lowline meritlx paragon penumbra penumbraff raiden schutzen slamvan sugoi tailgater2 vectre vstr windsor2 zion2",
    muscle = "chino deviant dominator dominator9 dominatorclassic gauntlet4 gauntlet5 phoenix transgressor tulip tulip2 vamos",
    classic = "devanity impaler6 mambagt parkland woodland wymankitcar",
    suv = "aleutian allander astron baller2 baller8 bandito bfinjection4 bison bison1800 bison3800 bison4 bison900 blast blazer4 caracara4x4 crawler declasse500 dominatorbuggy dorado dubsta ganado granger granger3600lx gresleyxt hellion kamacho marshall mesa montagne montagnepu montagnexl outlaw picador rebel reclaimer reclaimerclassic riata riataclassic sandking_4dr sandkingxt swamp toros verus walton wastelander xls yosemite yosemite1500",
    van = "bus2_dmg bus2_frag journey moocher rumpo shifter shuttle spritz taco trotter vivanite voyager youga2 yougaxl",
    truck = "apc baletrailer brigade bulldozer caddy caddy2 cargobob coastguard crake crane digger dump furrowtc2350 golfcarthotrod graintrailer guardiantx2 hauler iota lazer mb210 muckspreader polmav rhino ridgway riot rubble sprayer spreader telehandler tiptruck towtruck tractor2 valkyrie",
}

local car: any = nil -- the car being driven
local body: any = nil -- GTA 4's values for the car being driven, worked out by bodyFor
local lvx, lvy, lvz = 0, 0, 0 -- its speed at the last tick
local side, along = 0, 0 -- smoothed push sideways and lengthwise, m/s^2
local rollX, rollV, pitchX, pitchV = 0, 0, 0, 0 -- the rocking body
local lastTilt = 0
local ease = 0 -- 0..1, fades the push in after a jump or a crash
local driven, pushes, refused = 0, 0, false
local cap = 1 -- the push is turned down when it lifts wheels
local rollPush = 0
local lastNose, noseRate, bodyRate = 0, 0, 0
local wantSum, gotSum, missSum, missTime = 0, 0, 0, 0
local outZ: any, outNormal: any = nil, nil
local hop, hops = 0, 0 -- how long a wheel has been off the road, now and since the last report

local function calm()
    side, along, rollX, rollV, pitchX, pitchV, ease = 0, 0, 0, 0, 0, 0, 0
end

local function report()
    if DEBUG and missTime > 5 then
        vise.log(string.format("gta4-car-physics: %.0f s, lean: GTA 4 %.1f degrees, this car %.1f, off by %.1f on average; a wheel up for %.1f s, push at %.0f%%, %d pushes",
            driven, wantSum / missTime, gotSum / missTime, missSum / missTime, hops, cap * 100, pushes))
    end
    wantSum, gotSum, missSum, missTime = 0, 0, 0, 0
    driven, pushes, hops = 0, 0, 0
end

local function leave()
    if car ~= nil then
        report()
    end
    car, body = nil, nil
    calm()
end

local rows: any = nil -- model number -> { GTA 4's values, what they are, size }

local function rowFor(model: any): any
    if rows == nil then
        rows = {}
        for kind, names in OTHERS do
            for _, name in string.split(names, " ") do
                rows[vise.mm3_64(name)] = { KINDS[kind], name .. ", a GTA 4 " .. kind, SIZE_OF_KIND[kind] or "low" }
            end
        end
        for name, row in SAME do
            rows[vise.mm3_64(name)] = { row, name .. ", the same car in GTA 4", "low" }
        end
        for size, names in { tall = TALL, big = BIG } do
            for _, name in string.split(names, " ") do
                rows[vise.mm3_64(name)][3] = size
            end
        end
    end
    return rows[model] or { KINDS.sedan, "unknown car, a GTA 4 sedan", "low" }
end

-- How a GTA 4 car with these values rocks and leans. Its file says how strong the springs are:
-- 1 / (force * 4 wheels) = how deep, in metres, the car sits in them.
local lowCorner, highCorner = buffer.create(32), buffer.create(32)

-- What the car in the world weighs and measures, put into ANSWER.
local function answerOf(entity: any, model: any): (any, number)
    local mass = call("ENTITY::_GET_ENTITY_MASS", "h->f32", entity)
    buffer.fill(lowCorner, 0, 0)
    buffer.fill(highCorner, 0, 0)
    call("MISC::GET_MODEL_DIMENSIONS", "u64,buf,buf->", model, lowCorner, highCorner)
    local size = { if type(mass) == "number" then mass else 0 }
    for i = 0, 2 do
        size[i + 2] = buffer.readf32(highCorner, i * 4) - buffer.readf32(lowCorner, i * 4)
    end
    local out = {}
    for name, row in ANSWER :: { [string]: { number } } do
        local sum = row[1]
        for i = 2, #row do
            local v = size[i - 1]
            if not (v > 0.1 and v < 1e6) then
                v = MIDDLE[i - 1] -- could not be read
            end
            v = math.max(SMALLEST[i - 1], math.min(LARGEST[i - 1], v))
            sum += row[i] * math.log(v / MIDDLE[i - 1])
        end
        out[name] = math.exp(sum)
    end
    return out, size[1]
end

local function bodyFor(entity: any, model: any): any
    local found = rowFor(model)
    local force, damp, z, grip, brakes = table.unpack(found[1])
    local stiff = 4 * force * G -- per kg, and per metre of travel
    local size = (SIZES :: any)[found[3]]
    local high = size[1] + z -- the weight's height above the road
    local wide, long = size[2] * size[2], HALF_LONG * HALF_LONG
    local answer, mass = answerOf(entity, model)
    return {
        mass = mass,
        rollFeels = answer.rollFeels,
        -- what it takes to get the body going, turned down for the heaviest: more would jerk
        rollStart = math.min(6, 1 / answer.rollFeels),
        rollSpring = answer.rollSpring,
        rollDamp = answer.rollDamp,
        pitchStart = math.min(6, 1 / answer.pitchFeels),
        pitchSpring = answer.pitchSpring,
        pitchDamp = answer.pitchDamp,
        what = found[2],
        rollW = math.sqrt(stiff * HALF_WIDE * HALF_WIDE / 0.5),
        pitchW = math.sqrt(stiff * long / PITCH_K2),
        damping = 4 * damp / 10 * G / (2 * math.sqrt(stiff)),
        lean = high / (stiff * wide), -- rad per m/s^2 of cornering
        dive = high / (stiff * long),
        ownDive = size[3],
        slide = clamp(0.12 + (1.2 - grip) * 0.3, 0.2),
        longBrakes = math.max(0, 0.15 + (0.22 - brakes) * 0.6),
    }
end

-- The road under the car: how much it tilts the car to the side and lengthwise. nil = not known.
local function roadUnder(rx: number, ry: number, rz: number, fx: number, fy: number, fz: number): (any, any)
    local x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", car, false)
    if z == nil then
        return nil, nil
    end
    if outZ == nil then
        outZ, outNormal = buffer.create(16), buffer.create(16)
    end
    if call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD", "v3,buf,buf->b", x, y, z + 0.3, outZ, outNormal) ~= true then
        return nil, nil
    end
    local a, b, c = buffer.readf32(outNormal, 0), buffer.readf32(outNormal, 4), buffer.readf32(outNormal, 8)
    -- a bridge far below, a kerb's edge or a wall is not the road the car stands on
    if not (c > 0.85 and c < 1.01) or math.abs(z - buffer.readf32(outZ, 0)) > 1.5 then
        return nil, nil
    end
    return rx * a + ry * b + rz * c, fx * a + fy * b + fz * c
end

-- One step of GTA 4's body: x and v are where it is and how fast it moves, in m/s^2 of
-- cornering (or braking); a is how hard it is being thrown.
local function rock4(x: number, v: number, push: number, dt: number, w: number, damping: number): (number, number, number)
    local steps = math.max(1, math.ceil(dt / 0.01))
    local h = dt / steps
    local a = 0
    for _ = 1, steps do
        a = w * w * (push - x) - 2 * damping * w * v
        v += a * h
        x += v * h
    end
    return x, v, a
end

-- An impulse for one point of the car, in m/s for its whole mass. 1 = impulse, the
-- directions are the world's, and the third yes/no is "multiply by the car's mass".
local function push(ix: number, iy: number, iz: number, ox: number, oy: number, oz: number)
    local ok, why = pcall(vise.native.call, "ENTITY::APPLY_FORCE_TO_ENTITY", "h,i32,v3,v3,i32,b,b,b,b,b->",
        car, 1, ix, iy, iz, ox, oy, oz, 0, false, false, true, false, false)
    if ok then
        pushes += 1
    elseif not refused then
        refused = true
        vise.log("gta4-car-physics: the game refused a push: " .. tostring(why))
    end
end

local still = 0 -- s, how long the car has been standing

-- Getting in and out: the game moves the door and the driver itself, so the car is left alone
-- once it stands, and as soon as the driver's door opens.
local function handsOff(dt: number, vx: number, vy: number, vz: number): boolean
    local v2 = vx * vx + vy * vy + vz * vz
    if v2 > 3 * 3 then
        still = 0
        return false
    end
    still = if v2 < 0.4 * 0.4 then still + dt else 0
    if still > 1 then
        return true
    end
    local door = call("VEHICLE::GET_VEHICLE_DOOR_ANGLE_RATIO", "h,i32->f32", car, 0)
    return type(door) == "number" and door > 0.01
end

local function drive(dt: number)
    local ped = call("PLAYER::PLAYER_PED_ID", "->h")
    if ped == nil or not vise.native.handle_valid(ped) then
        leave()
        return
    end
    local now = call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
    if now == nil or not vise.native.handle_valid(now) then
        leave()
        return
    end
    local vx, vy, vz = call("ENTITY::GET_ENTITY_SPEED_VECTOR", "h,b->v3", now, false)
    if vz == nil then
        leave()
        return
    end
    if now ~= car then
        leave()
        car = now
        lvx, lvy, lvz = vx, vy, vz
        local model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", now)
        if model ~= nil and call("VEHICLE::IS_THIS_MODEL_A_CAR", "u64->b", model) == true then
            local b = bodyFor(now, model)
            body, cap = b, 1
            vise.log(string.format("gta4-car-physics: %s, %.0f kg, feels %.0f%% of a push, rocks at %.2f a second, leans %.1f degrees at 5 m/s2",
                b.what, b.mass, b.rollFeels * 100, b.rollW / (2 * math.pi), math.deg(b.lean) * 5))
        end
        return
    end
    if body == nil then
        return
    end
    local ax, ay, az = (vx - lvx) / dt, (vy - lvy) / dt, (vz - lvz) / dt
    lvx, lvy, lvz = vx, vy, vz

    local rx, ry, rz = call("ENTITY::_GET_ENTITY_RIGHT_VECTOR", "h->v3", now)
    local fx, fy, fz = call("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", now)
    if rz == nil or fz == nil then
        return
    end
    -- up = right x forward
    local ux, uy, uz = ry * fz - rz * fy, rz * fx - rx * fz, rx * fy - ry * fx

    local grounded = call("VEHICLE::IS_VEHICLE_ON_ALL_WHEELS", "h->b", now) == true
    local driver = call("VEHICLE::GET_DRIVER_OF_VEHICLE", "h->h", now)
    if handsOff(dt, vx, vy, vz) then
        calm()
        rollPush = 0
        lastTilt, lastNose = rz, fz
        return
    end
    if not grounded and rollPush * rz > 0 then
        cap = math.max(0.65, cap * (1 - dt)) -- this push was too much for this car
    else
        cap = math.min(1, cap + 0.15 * dt)
    end
    if not grounded and hop < HOP then
        -- one wheel over a kerb or a bump: wait for it instead of starting over
        hop += dt
        hops += dt
        lastTilt, lastNose = rz, fz
        return
    end
    if grounded then
        hop = 0
    end
    if not grounded or uz < 0.6 or driver ~= ped or ax * ax + ay * ay + az * az > 45 * 45 then
        calm()
        rollPush = 0
        lastTilt, lastNose = rz, fz
        return
    end
    ease = math.min(1, ease + dt * 3)
    local quick = 1 - math.exp(-dt / 0.025)
    bodyRate += (clamp((rz - lastTilt) / dt, 2) - bodyRate) * quick
    noseRate += (clamp((fz - lastNose) / dt, 2) - noseRate) * quick
    lastNose = fz

    local follow = 1 - math.exp(-dt / 0.07)
    side += (clamp(ax * rx + ay * ry + az * rz, MOST_G) - side) * follow
    along += (clamp(ax * fx + ay * fy + az * fz, MOST_G) - along) * follow
    local damping = clamp(body.damping / math.max(0.2, SETTINGS.wobble), 1)
    local leans, dives = body.lean * SETTINGS.lean, body.dive * SETTINGS.dive
    local rollA, pitchA
    rollX, rollV, rollA = rock4(rollX, rollV, clamp(side, HOLD_LEAN / math.max(0.0001, leans)), dt, body.rollW, damping)
    pitchX, pitchV, pitchA = rock4(pitchX, pitchV, along, dt, body.pitchW, damping)
    local wantRoll, wantPitch = clamp(leans * rollX, MOST_LEAN), clamp(dives * pitchX, MOST_DIVE)
    local roll = body.rollStart * leans * rollA + body.rollDamp * leans * rollV + body.rollSpring * wantRoll - ROLL_SELF * side
    local pitch = body.pitchStart * dives * pitchA + body.pitchDamp * dives * pitchV
        + body.pitchSpring * (wantPitch - body.ownDive * along)
    local tilt, nose = roadUnder(rx, ry, rz, fx, fy, fz)
    if tilt ~= nil and ease >= 1 then
        local miss = wantRoll - tilt
        roll += clamp(FIX_ROLL * miss, 14) + CALM_ROLL * (leans * rollV - bodyRate)
        pitch += clamp(FIX_PITCH * (wantPitch - nose), 4) + CALM_PITCH * (dives * pitchV - noseRate)
        wantSum += math.deg(math.abs(wantRoll)) * dt
        gotSum += math.deg(math.abs(tilt)) * dt
        missSum += math.deg(math.abs(miss)) * dt
        missTime += dt
    end
    lastTilt = rz

    local forward = vx * fx + vy * fy + vz * fz
    driven += dt
    if driven > 60 then
        report() -- once a minute, so the log shows whether it works
    end

    -- lean: the outside goes down and the inside comes up, less what the corner does by itself
    local most, byItself = LIFT_ROLL * cap, ROLL_SELF * side
    roll = math.max(-most - byItself, math.min(most - byItself, roll)) * ease
    if roll * rz > 0 then
        roll *= math.max(0, math.min(1, (FADE_TO - math.abs(rz)) / (FADE_TO - FADE_FROM)))
    end
    rollPush = roll
    local r = roll * dt * ROLL_K2 / (2 * ARM)
    if math.abs(roll) > 0.05 then
        push(ux * r, uy * r, uz * r, rx * ARM, ry * ARM, rz * ARM)
        push(-ux * r, -uy * r, -uz * r, -rx * ARM, -ry * ARM, -rz * ARM)
    end
    pitch = clamp(pitch, LIFT_PITCH) * ease
    local p = pitch * dt * PITCH_K2 / (2 * ARM)
    if math.abs(pitch) > 0.05 then
        push(ux * p, uy * p, uz * p, fx * ARM, fy * ARM, fz * ARM)
        push(-ux * p, -uy * p, -uz * p, -fx * ARM, -fy * ARM, -fz * ARM)
    end

    -- grip: a part of what the tyres do is taken back
    local wide = if math.abs(forward) > 4 then -side * clamp(body.slide * SETTINGS.slide, 0.5) * dt * ease else 0
    local long = if forward > 3 and along < -2 then -along * clamp(body.longBrakes * SETTINGS.longBrakes, 0.5) * dt * ease else 0
    if wide ~= 0 or long ~= 0 then
        push(rx * wide + fx * long, ry * wide + fy * long, rz * wide + fz * long, 0, 0, 0)
    end
end

----------------------------------------------------------------------------------------------

local function tellPlugin()
    vise.events.emit("gta4-car-physics:state", { on = on })
end

vise.events.on("gta4-car-physics:set", function(want: any)
    if type(want) == "table" and type(want.on) == "boolean" and want.on ~= on then
        leave()
        on = want.on
        vise.storage.set("on", on)
        vise.log("gta4-car-physics: switched " .. (if on then "on" else "off"))
    end
end)

local told = false

vise.log("gta4-car-physics: ready")

vise.on_tick(function(dt: number)
    if not vise.native.available() then
        return
    end
    if not told then
        told = true
        tellPlugin() -- so the menu shows what was saved
    end
    if on and dt > 0.001 then
        drive(math.min(dt, 0.1))
    end
end)
