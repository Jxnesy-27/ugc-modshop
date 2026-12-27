-- /modparts (N208): writes the parts of the car the player sits in to the
-- log, with the names we know, and on the next run what changed. For finding
-- the shop items the catalogue lacks (tyres, rim size): run it, change the
-- car in one of the game's own shops, run it again.
--
-- A number is named if it is the hash of a catalogue part, of a guess at a
-- tyre or rim size item, or of either with "vehiclemod_" in front. Each new
-- part's slot is asked of the game too (VEHICLE.N_0xAC7E989CA0303B7A, what
-- slot an item goes in), when the game answers.
--
-- /modparts check tries a sample of every category in extras.lua.
--
-- /modparts probe needs no shop: it puts each guessed name on the car in
-- turn. The game refuses a number its catalogue doesn't have, so what it
-- takes is real; each is taken off again and the car put back as it was.

local SHOWN_IN_CHAT = 8
local last = {}            -- model key -> the parts at the last run

-- Guesses at the missing items' names, from the hash database's tyre models
-- (tyre_race_001, ...) and its one rim size item.
local function guesses()
    local out = {}
    local families = { "aircraft", "car", "drag", "drift", "dump", "lowpro", "lowrider", "monster",
        "motorbike", "mud", "muscle", "offroad", "race", "rally", "track", "tractor", "truck",
        "vdrag", "vintage", "street", "sport", "sports", "standard", "stock", "slick", "offr" }
    local forms = { "tyre_%s_%03d", "tyres_%s_%03d", "cmn_tyre_%s_%03d", "cmn_tyres_%s_%03d",
        "cmn_tyre_preset_%s_%03d", "tyre_preset_%s_%03d", "cmn_statmod_tyre_%s_%03d", "cmn_statmod_tyres_%s_%03d",
        "tyre_%s_%02d", "cmn_tyre_%s_%02d", "cmn_tyres_%s_%02d", "cmn_tyre_preset_%s_%02d" }
    for _, family in ipairs(families) do
        for _, form in ipairs(forms) do
            for n = 0, 5 do
                out[#out + 1] = form:format(family, n)
            end
        end
    end
    for _, way in ipairs({ "increase", "decrease", "default", "stock" }) do
        for n = 0, 20 do
            out[#out + 1] = ("cmn_statmod_rim_size_%s_%02d"):format(way, n)
            out[#out + 1] = ("cmn_statmod_rim_size_%s_%d"):format(way, n)
        end
    end
    for n = 0, 20 do
        for _, form in ipairs({ "cmn_statmod_rim_size_%02d", "cmn_statmod_wheel_rim_size_%02d", "cmn_rim_size_%02d",
            "cmn_tyres_sidewall_sticker_%02d", "tyres_sidewall_sticker_%02d", "cmn_tyre_sidewall_%02d" }) do
            out[#out + 1] = form:format(n)
        end
    end
    return out
end

-- number -> what it is: "name" or "vehiclemod_name". Built on first use,
-- a slice at a time: it hashes about 20,000 names.
local names
local function known()
    if names then
        return names
    end
    local found, count = {}, 0
    local function add(name)
        for _, full in ipairs({ name, "vehiclemod_" .. name }) do
            local n = Hash.joaat(full)
            found[n] = found[n] or full
        end
        count = count + 1
        if count % 400 == 0 then
            Thread.sleep(0)
        end
    end
    for _, row in ipairs(MODS.shared) do add(row[2]) end
    for _, e in pairs(EXTRAS.cats) do
        for _, row in ipairs(e.items) do add(e.prefix .. row[1]) end
        if e.palette then
            for _, row in ipairs(EXTRAS.colours) do add(e.prefix .. row[1]) end
        end
    end
    for model, lists in pairs(EXTRAS.liveries) do
        for _, rows in pairs(lists) do
            for _, row in ipairs(rows) do add(model .. "_livery_" .. row[1]) end
        end
    end
    for model, rows in pairs(MODS.models) do
        for _, row in ipairs(rows) do add(model .. "_" .. row[2]) end
    end
    for style, numbers in pairs(MODS.rims) do
        for _, n in ipairs(numbers) do
            add(("rim_%s_" .. (#style < 3 and "%02d" or "%03d")):format(style, n))
        end
    end
    for _, name in ipairs(guesses()) do add(name) end
    names = found
    return names
end

local function signed32(n)
    return n >= 0x80000000 and n - 0x100000000 or n
end

local function slotOf(n)
    local ok, slot = pcall(VEHICLE.N_0xAC7E989CA0303B7A, signed32(n))
    if ok and math.tointeger(slot) and slot ~= 0 then
        return ("0x%08X"):format(slot & 0xFFFFFFFF)
    end
    return "?"
end

local function describe(n)
    return ("0x%08X %s slot=%s"):format(n, names[n] or "(unknown)", slotOf(n))
end

local function say(text)
    Events.emit("chat:add", { author = "Mod parts", text = text })
end

-- The car the player sits in, or nil.
local function current()
    local ped = PLAYER.PlayerPedId()
    if PED.IsPedInAnyVehicle(ped, false, false, false) then
        return PED.GetVehiclePedIsUsing(ped, false)
    end
end

-- Puts `car` back to the parts in `was`.
local function restore(car, was)
    local keep = {}
    for _, n in ipairs(was) do keep[n] = true end
    local now = Vehicles.parts(car)
    Thread.sleep(0)
    local have = {}
    for _, n in ipairs(now) do
        have[n] = true
        if not keep[n] then
            pcall(Vehicles.removePart, car, n)
            Thread.sleep(0)
        end
    end
    for _, n in ipairs(was) do
        if not have[n] then
            pcall(Vehicles.addPart, car, n)
            Thread.sleep(0)
        end
    end
end

local probeStart            -- the car's parts when a probe or check began

-- /modparts check: tries two parts of every category of extras.lua, and of the
-- car's own liveries, by both numbers, and logs what each did to the car.
local function check(car)
    local was = Vehicles.parts(car)
    probeStart = was
    Thread.sleep(0)
    known()
    local key, model = ENTITY.GetEntityModel(car), nil
    for _, row in ipairs(NAMES) do
        if Hash.modelKey(row[1]) == key then model = row[1]; break end
    end
    local tries = {}
    for cat, e in pairs(EXTRAS.cats) do
        local rows = #e.items > 0 and e.items or EXTRAS.colours
        for _, i in ipairs({ 1, math.max(2, #rows // 2) }) do
            if rows[i] then tries[#tries + 1] = { cat, e.prefix .. rows[i][1] } end
        end
    end
    for cat, rows in pairs(EXTRAS.liveries[model] or {}) do
        for i = 1, math.min(2, #rows) do tries[#tries + 1] = { cat, model .. "_livery_" .. rows[i][1] } end
    end
    table.sort(tries, function(a, b) return a[1] .. a[2] < b[1] .. b[2] end)
    say(("Trying %d parts on this %s. Stay in it."):format(#tries, model or "car"))
    local took = 0
    for _, t in ipairs(tries) do
        if current() ~= car then
            break
        end
        local result = "refused"
        for _, full in ipairs({ t[2], "vehiclemod_" .. t[2] }) do
            local before = Vehicles.parts(car)
            Thread.sleep(0)
            local ok, accepted = pcall(Vehicles.addPart, car, Hash.joaat(full))
            Thread.sleep(0)
            if ok and accepted then
                local after, there, now, lines = Vehicles.parts(car), {}, {}, {}
                for _, n in ipairs(before) do there[n] = true end
                for _, n in ipairs(after) do
                    now[n] = true
                    if not there[n] then lines[#lines + 1] = "+" .. describe(n) end
                end
                for _, n in ipairs(before) do
                    if not now[n] then lines[#lines + 1] = "-" .. describe(n) end
                end
                result = (#lines > 0 and "changed" or "no change") .. " as " .. full .. ": " .. table.concat(lines, "; ")
                if #lines > 0 then took = took + 1 end
                break
            end
        end
        Log.info(("mod parts check: %s %s: %s"):format(t[1], t[2], result))
        restore(car, was)
        Thread.sleep(0)
    end
    restore(car, was)
    say(("Done: %d of %d changed the car. It is as it was. Details in ugc.log."):format(took, #tries))
end

local probing = false

local function probe(car)
    local was = Vehicles.parts(car)
    probeStart = was
    Thread.sleep(0)
    known()
    local skip = {}
    for _, n in ipairs(was) do skip[n] = true end
    local list = {}
    for _, name in ipairs(guesses()) do
        for _, full in ipairs({ name, "vehiclemod_" .. name }) do
            list[#list + 1] = full
        end
    end
    say(("Trying %d guessed tyre and rim size names on this car. Stay in it; this takes a minute or two."):format(#list))
    Log.info(("mod parts probe: trying %d names"):format(#list))
    local found = {}
    for i, full in ipairs(list) do
        if current() ~= car then
            restore(car, was)
            return say(("Stopped: you left the car after %d of %d. Found %d so far (in ugc.log)."):format(i - 1, #list, #found))
        end
        local n = Hash.joaat(full)
        if not skip[n] then
            local ok, took = pcall(Vehicles.addPart, car, n)
            Thread.sleep(0)
            if ok and took then
                found[#found + 1] = full
                Log.info("mod parts probe: the game has " .. describe(n))
                say("Found " .. full)
                restore(car, was)
            end
        end
        if i % 500 == 0 then
            say(("%d of %d tried, %d found."):format(i, #list, #found))
        end
    end
    restore(car, was)
    Log.info(("mod parts probe: done, %d found: %s"):format(#found, table.concat(found, ", ")))
    say(("Done: the game has %d of the %d names. The car is as it was. Details in ugc.log."):format(#found, #list))
end

local function run()
    local ped = PLAYER.PlayerPedId()
    if not PED.IsPedInAnyVehicle(ped, false, false, false) then
        return say("Get in a vehicle first.")
    end
    local car = PED.GetVehiclePedIsUsing(ped, false)
    local ok, parts = pcall(Vehicles.parts, car)
    if not ok then
        return say("This game client can't read a car's parts.")
    end
    Thread.sleep(0)
    known()
    local key = ENTITY.GetEntityModel(car)
    local model = ("0x%016X"):format(key)
    for _, row in ipairs(NAMES) do
        if Hash.modelKey(row[1]) == key then
            model = row[1]
            break
        end
    end

    Log.info(("mod parts of a %s: %d"):format(model, #parts))
    for i, n in ipairs(parts) do
        Log.info("  " .. describe(n))
        if i % 20 == 0 then Thread.sleep(0) end
    end

    local before = last[key]
    last[key] = parts
    if not before then
        return say(("Logged the %d parts of the %s to ugc.log. Change the car, then run it again to see what changed."):format(#parts, model))
    end
    local was, now = {}, {}
    for _, n in ipairs(before) do was[n] = true end
    for _, n in ipairs(parts) do now[n] = true end
    local lines = {}
    for _, n in ipairs(parts) do
        if not was[n] then lines[#lines + 1] = "+ " .. describe(n) end
    end
    for _, n in ipairs(before) do
        if not now[n] then lines[#lines + 1] = "- " .. describe(n) end
    end
    for _, line in ipairs(lines) do
        Log.info("mod parts changed: " .. line)
    end
    say(("Logged the %d parts of the %s: %d changed since last time."):format(#parts, model, #lines))
    for i = 1, math.min(#lines, SHOWN_IN_CHAT) do
        say(lines[i])
    end
end

Events.on("modshop:partlog", function(_, what)
    if what == "stats" then
        local car = current()
        if not car then return say("Get in a vehicle first.") end
        Thread.spawn(function()
            local reads = {
                { "estimated max speed", function() return VEHICLE.GetVehicleEstimatedMaxSpeed(car) end },
                { "acceleration (selector 0)", function() return VEHICLE.GetVehicleAcceleration(car, 0) end },
                { "engine health", function() return VEHICLE.GetVehicleEngineHealth(car) end },
                { "body health", function() return VEHICLE.GetVehicleBodyHealth(car) end },
            }
            for _, read in ipairs(reads) do
                local ok, value = pcall(read[2])
                Log.info(("mod stats: %s = %s"):format(read[1], ok and tostring(value) or "unavailable"))
                Thread.sleep(0)
            end
            say("Vehicle stat readings written to ugc.log.")
        end)
        return
    end
    if what == "probe" or what == "check" then
        local car = current()
        if not car then
            return say("Get in a vehicle first.")
        end
        if probing then
            return say("A probe is already running.")
        end
        probing = true
        Thread.spawn(function()
            local ok, err = pcall(what == "check" and check or probe, car)
            probing = false
            if not ok then
                Log.warn("/modparts probe: " .. tostring(err))
                say("The probe stopped: " .. tostring(err))
                if probeStart then pcall(restore, car, probeStart) end
            end
        end)
        return
    end
    Thread.spawn(function()
        local ok, err = pcall(run)
        if not ok then
            Log.warn("/modparts: " .. tostring(err))
            say("Couldn't read the parts: " .. tostring(err))
        end
    end)
end)
