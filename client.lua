-- The mod shop in the player's game: what fits the car they drive, previews
-- on the car itself, and buying. A car's looks are parts of the game's item
-- catalogue (Vehicles.parts); MODS (catalogue.lua) names the parts we know,
-- CONFIG (config.lua) groups and prices them, NAMES is the vehicles resource's.
--
-- Every slot's first option is the part the car came in with, so a preview
-- can always be undone, also for parts we can't name.

local DRIVER = -1
local LIVE_MS = 250        -- how often an open shop checks the car is still there

local opened = false       -- the page exists
local shown = false
local car, about           -- the vehicle being modded, and what it is
local menu = {}            -- the slots offered: { id, cat, label, section, options }
local slotById = {}
local catOf = {}           -- part number -> category, for this car
local original = {}        -- the car's parts when the shop opened, in order
local picks = {}           -- slot id -> the option previewed (1: as it came)
local misfits = {}         -- slot id -> { [option] = true }: refused by the game
local said, saidBad
local busy = false         -- parts are being changed
local cashAmount           -- last cash read; refreshing the page is cheap

local function send(kind, data)
    if opened then
        data.type = kind
        UI.send(data)
    end
end

local function me()
    return PLAYER.PlayerPedId()
end

-- A line in the chat, when the shop isn't open to say it.
local function tell(text)
    Events.emit("chat:add", { author = "Mod shop", text = text })
end

-- The vehicle the player drives, or nil.
local function driven()
    local ped = me()
    if PED.IsPedInAnyVehicle(ped, false, false, false) then
        local v = PED.GetVehiclePedIsUsing(ped, false)
        if VEHICLE.GetPedInVehicleSeat(v, DRIVER) == ped then
            return v
        end
    end
end

-- What vehicles are, by model key ------------------------------------------

local byKey = {}
for _, row in ipairs(NAMES) do
    byKey[Hash.modelKey(row[1])] = { model = row[1], label = row[2] or row[1], brand = row[3], kind = row[4] }
end

-- What a part of a category costs: nothing unless the shop takes cash.
local function priceOf(cat)
    return CONFIG.pay == "cash" and CONFIG.categories[cat][2] or 0
end

local function money(n)
    local text = tostring(math.floor(n))
    repeat
        local done
        text, done = text:gsub("^(%d+)(%d%d%d)", "%1,%2")
    until done == 0
    return "$" .. text
end

-- The menu for one car -------------------------------------------------------

-- A part's two numbers: the hash of the part itself ("rim_race_026"), and of
-- the shop item that fits it ("vehiclemod_rim_race_026"). The game's catalogue
-- knows both; ViceHook finds a part by one of them. We try the part first and
-- remember which one the game took (`way`), for the rest of the session.
local function fits(name)
    return { Hash.joaat(name), Hash.joaat("vehiclemod_" .. name) }
end
local WAYS = { "part name", "item name" }
local way                  -- 1 or 2: the number the game took last
local wayOf = {}           -- number -> 1 or 2, for this car

local function rimStyles(kind)
    if kind == "motorcycle" or kind == "bicycle" then
        return CONFIG.bikeRims
    elseif kind == "quad" then
        return CONFIG.quadRims
    end
    return CONFIG.rims
end

-- Whether the game gives `model` a mod slot for category `cat`: true or false
-- when the catalogue knows (CONFIG.slotFor, SLOTS), nil when it can't say.
local function hasSlot(model, cat)
    local have, wanted = SLOTS and SLOTS[model], CONFIG.slotFor and CONFIG.slotFor[cat]
    if not have or not wanted then
        return nil
    end
    for _, mine in ipairs(have) do
        for _, w in ipairs(wanted) do
            if mine == w then
                return true
            end
        end
    end
    return false
end

-- Whether a part that isn't made for one model suits this vehicle: by its
-- mod slots where the catalogue knows them, else by its type
-- (CONFIG.bikeKinds, bikeResprays, onlyFor).
local function suits(model, kind, cat, name)
    if hasSlot(model, cat) == false then
        return false
    end
    local bike = CONFIG.bikeKinds[kind] == true
    if cat:sub(1, 8) == "respray_" then
        if bike then
            return CONFIG.bikeResprays[cat] == true
        end
    elseif bike ~= (name:find("_bk", 1, true) ~= nil) then
        return false
    end
    local only = CONFIG.onlyFor[cat]
    return only == nil or only[kind] == true
end

-- Every slot this car may have, each listing its parts as { label, part }.
local function build(model, kind)
    local found = {}    -- cat -> list of { label, part }
    local order = {}
    local function add(cat, label, name)
        if not CONFIG.categories[cat] then
            return
        end
        if not found[cat] then
            found[cat] = {}
            order[#order + 1] = cat
        end
        local list = found[cat]
        list[#list + 1] = { label = label, fits = fits(name) }
    end

    for _, row in ipairs(MODS.models[model] or {}) do
        add(row[1], row[3], model .. "_" .. row[2])
    end
    for _, row in ipairs(MODS.shared) do
        if suits(model, kind, row[1], row[2]) then
            add(row[1], row[3], row[2])
        end
    end
    for _, row in ipairs(MODS.respray) do
        if suits(model, kind, "respray_" .. row[1], row[2]) then
            add("respray_" .. row[1], row[3], row[2])
        end
    end

    local slots = {}
    local function slot(id, cat, label, section, parts)
        local about = CONFIG.categories[cat]
        local price = priceOf(cat)
        local options = { { label = "As it came", price = 0, came = true } }
        if about[3] then
            options[#options + 1] = { label = "None", price = price, none = true }
        end
        for _, p in ipairs(parts) do
            options[#options + 1] = { label = p.label, price = price, fits = p.fits }
            for k, n in ipairs(p.fits) do
                catOf[n] = cat
                wayOf[n] = k
            end
        end
        local s = { id = id, cat = cat, label = label, section = section, options = options }
        slots[#slots + 1] = s
        slotById[id] = s
    end

    catOf = {}
    wayOf = {}
    slotById = {}
    for _, section in ipairs(CONFIG.sections) do
        for _, cat in ipairs(section.cats) do
            if cat == "tyres" then
                local parts = {}
                for _, t in ipairs(CONFIG.tyres) do
                    parts[#parts + 1] = { label = t[2], fits = fits(t[1]) }
                end
                slot("tyres", "tyres", CONFIG.categories.tyres[1], section.id, parts)
            elseif cat == "rimsize" then
                -- Smallest to largest.
                local parts = {}
                for n = CONFIG.rimSizes.smallest, 1, -1 do
                    parts[#parts + 1] = { label = ("Smaller %d"):format(n), fits = fits(("cmn_statmod_rim_size_decrease_%02d"):format(n)) }
                end
                for n = 0, CONFIG.rimSizes.largest do
                    parts[#parts + 1] = { label = n == 0 and "Standard" or ("Larger %d"):format(n), fits = fits(("cmn_statmod_rim_size_increase_%02d"):format(n)) }
                end
                slot("rimsize", "rimsize", CONFIG.categories.rimsize[1], section.id, parts)
            elseif cat == "rims" then
                -- One slot a style, all of them the car's one set of rims.
                for _, style in ipairs(rimStyles(kind)) do
                    local numbers = MODS.rims[style[1]]
                    if numbers then
                        local parts = {}
                        for _, n in ipairs(numbers) do
                            local digits = #style[1] < 3 and "%02d" or "%03d"
                            local name = ("rim_%s_" .. digits):format(style[1], n)
                            parts[#parts + 1] = { label = ("%s %02d"):format(style[2], n), fits = fits(name) }
                        end
                        slot("rims:" .. style[1], "rims", style[2], section.id, parts)
                    end
                end
            elseif found[cat] then
                slot(cat, cat, CONFIG.categories[cat][1], section.id, found[cat])
            end
        end
    end
    return slots
end

-- Changing parts ---------------------------------------------------------------

local function has(list, x)
    for _, v in ipairs(list) do
        if v == x then
            return true
        end
    end
    return false
end

-- Turns the parts of category `cat` (or all of them, without one) into `want`.
-- Takes off before putting on. Returns false if the game refused a part.
local function change(want, cat)
    local have = Vehicles.parts(car)
    Thread.sleep(0)
    local inCat = function(p) return cat == nil or catOf[p] == cat end
    for _, p in ipairs(have) do
        if inCat(p) and not has(want, p) then
            Vehicles.removePart(car, p)
            Thread.sleep(0)
        end
    end
    local fitted = true
    for _, p in ipairs(want) do
        if not has(have, p) then
            if not Vehicles.addPart(car, p) then
                fitted = false
            end
            Thread.sleep(0)
        end
    end
    return fitted
end

-- Puts option `o` on, by whichever of its numbers the game takes.
local function fit(o, cat)
    local order = way == 2 and { 2, 1 } or { 1, 2 }
    for _, k in ipairs(order) do
        local ok, fitted = pcall(change, { o.fits[k] }, cat)
        -- Past the time budget the call may still have worked: ask the car.
        if not ok then
            Thread.sleep(0)
            Log.warn(("changing parts: %s"):format(tostring(fitted)))
            fitted = has(Vehicles.parts(car), o.fits[k])
            Thread.sleep(0)
        end
        if fitted then
            if way ~= k then
                way = k
                Log.info(("parts go on by their %s (%08X for %s)"):format(WAYS[k], o.fits[k], o.label))
            end
            return true
        end
    end
    Log.info(("the game took neither number for %s: %08X, %08X"):format(o.label, o.fits[1], o.fits[2]))
    return false
end

-- The slot the game puts part `n` in (nil if none), and false if the game
-- can't say at all.
local asked = 0
local function slotOf(n)
    local ok, slot = pcall(VEHICLE.N_0xAC7E989CA0303B7A, n >= 0x80000000 and n - 0x100000000 or n)
    asked = asked + 1
    if asked % 10 == 0 then
        Thread.sleep(0)
    end
    if not ok then
        return nil, false
    end
    if math.tointeger(slot) and slot ~= 0 then
        return slot & 0xFFFFFFFF, true
    end
    return nil, true
end

-- Most of a car's own parts have no name we know, so a new part would go on
-- beside them and "As it came" couldn't find them. The game says which slot
-- each part goes in: one in the slot of a category's options is that
-- category's.
local function learnSlots()
    local catBySlot, seen = {}, {}
    for _, s in ipairs(menu) do
        local o = s.options[#s.options]
        if not seen[s.cat] and o.fits then
            seen[s.cat] = true
            for _, n in ipairs(o.fits) do
                local slot, answers = slotOf(n)
                if not answers then
                    return
                end
                if slot then
                    catBySlot[slot] = catBySlot[slot] or s.cat
                    break
                end
            end
        end
    end
    local learnt = 0
    for _, p in ipairs(original) do
        if not catOf[p] then
            local slot = slotOf(p)
            if slot and catBySlot[slot] then
                catOf[p] = catBySlot[slot]
                learnt = learnt + 1
            end
        end
    end
    Log.info(("mod shop: %d of the car's own parts placed by slot"):format(learnt))
end

local function originalOf(cat)
    local list = {}
    for _, p in ipairs(original) do
        if catOf[p] == cat then
            list[#list + 1] = p
        end
    end
    return list
end

-- The basket: what is previewed and not yet bought.
local function basket()
    local list, total = {}, 0
    for _, s in ipairs(menu) do
        local o = s.options[picks[s.id] or 1]
        if not o.came then
            list[#list + 1] = { slot = CONFIG.categories[s.cat][1], label = o.label, price = o.price }
            total = total + o.price
        end
    end
    return list, total
end

local function cash()
    if CONFIG.pay ~= "cash" then
        return nil
    end
    local ok, m = pcall(LocalPlayer.money)
    return ok and m.cash or nil
end

local function refresh()
    if not opened then
        return
    end
    local list, total = basket()
    local bad = {}
    for id, set in pairs(misfits) do
        local l = {}
        for i in pairs(set) do
            l[#l + 1] = i
        end
        bad[id] = l
    end
    send("state", {
        shown = shown,
        picks = picks,
        misfits = bad,
        basket = list,
        total = total,
        totalText = total > 0 and money(total) or "",
        cash = cashAmount,
        cashText = cashAmount and money(cashAmount) or "",
        busy = busy,
        view = ShopCam.view(),
        said = said or "",
        bad = saidBad == true,
    })
end

local function say(text, bad)
    said, saidBad = text, bad
    refresh()
end

-- Runs `fn` with the parts to itself: one change at a time. Asked while
-- busy, the last ask waits its turn and those before it are dropped.
local waiting
local job = 0              -- counts jobs, so a lost one can be told apart
local busySince            -- os.time() when the running job began
local STUCK_S = 8          -- a job this old is lost: the page stops waiting

local function work(fn)
    if busy then
        waiting = fn
        return
    end
    busy = true
    job = job + 1
    busySince = os.time()
    local mine = job
    Thread.spawn(function()
        while fn do
            local ok, err = pcall(fn)
            -- Even a refused call can be slow. Finish the bookkeeping on
            -- a fresh script slice before reporting or taking another job.
            Thread.sleep(0)
            if not ok then
                Log.warn("changing parts: " .. tostring(err))
                said, saidBad = "The game wouldn't change that part.", true
            end
            fn, waiting = waiting, nil
            busySince = os.time()
        end
        if job == mine then
            busy = false
            refresh()
        end
    end)
    refresh()
end

-- Opening and closing --------------------------------------------------------

local function close(keep)
    if not shown then
        return
    end
    shown = false
    local was = car
    if was and not keep and ENTITY.DoesEntityExist(was) then
        -- Back to what was bought.
        work(function()
            if ENTITY.DoesEntityExist(was) then
                change(original)
            end
        end)
    end
    picks, misfits = {}, {}
    ShopCam.stop()
    if was then
        pcall(VEHICLE.SetVehicleHandbrake, was, false)
    end
    UI.focus(false)
    UI.close()
    opened = false
end

local function open()
    if busy then
        tell("Wait for the previous mod shop change to finish.")
        return
    end
    local v = driven()
    if not v then
        tell("Get in the driver's seat of a car to open the mod shop.")
        return
    end
    if ENTITY.GetEntitySpeed(v) > CONFIG.stillSpeed then
        tell("Stop the car to open the mod shop.")
        return
    end
    local ok, parts = pcall(Vehicles.parts, v)
    if not ok then
        Log.warn("the mod shop can't read the car: " .. tostring(parts))
        tell("This game client can't change a car's parts.")
        return
    end
    local key = ENTITY.GetEntityModel(v)
    about = byKey[key] or { model = ("0x%016X"):format(key), label = "This vehicle" }
    car, original = v, parts
    picks, misfits, said = {}, {}, nil
    cashAmount = nil
    menu = build(about.model, about.kind)
    -- Which of a part's numbers the car's own list holds: the log says, for
    -- whoever checks a new game build.
    local known, sample = { 0, 0 }, {}
    for i, n in ipairs(parts) do
        if wayOf[n] then
            known[wayOf[n]] = known[wayOf[n]] + 1
        end
        if i <= 6 then
            sample[#sample + 1] = ("%08X"):format(n)
        end
    end
    Log.info(("mod shop on a %s: %d parts, %d known by part name, %d by item name (%s)"):format(
        about.model, #parts, known[1], known[2], table.concat(sample, " ")))
    if way == nil and known[1] ~= known[2] then
        way = known[1] > known[2] and 1 or 2
    end
    pcall(VEHICLE.SetVehicleHandbrake, v, true)
    ShopCam.start(v)

    local sections = {}
    for _, section in ipairs(CONFIG.sections) do
        local slots = {}
        for _, s in ipairs(menu) do
            if s.section == section.id then
                -- Names only: a slot's parts cost the same, and the whole
                -- menu must fit in one message to the page.
                local options = {}
                for i, o in ipairs(s.options) do
                    options[i] = o.label
                end
                local price = priceOf(s.cat)
                local priceText = CONFIG.pay == "cash" and money(price) or "Free"
                slots[#slots + 1] = { id = s.id, label = s.label, options = options, price = price, priceText = priceText }
            end
        end
        if #slots > 0 then
            sections[#sections + 1] = { id = section.id, title = section.title, slots = slots }
        end
    end

    UI.open("ui/modshop.html")
    opened = true
    shown = true
    send("menu", {
        car = { label = about.label, brand = about.brand or "", kind = about.kind or "", known = MODS.models[about.model] ~= nil },
        sections = sections,
        pay = CONFIG.pay,
    })
    UI.focus(true)
    work(function()
        cashAmount = cash()
        Thread.sleep(0)
        learnSlots()
    end)
end

Events.on("modshop:open", function()
    if not shown then
        open()
    end
end)

Events.on("modshop:told", function(_, text, bad)
    if shown then
        say(text, bad)
    else
        tell(text)
    end
end)

Commands.register {
    name = CONFIG.command,
    help = "Open the mod shop for the car you drive",
    key = CONFIG.key,
    run = function()
        if shown then
            close(false)
        else
            Net.toServer("modshop:ask")
        end
    end,
}

-- What the page asks for -----------------------------------------------------

local asks = {}

function asks.pick(data)
    local s = slotById[data.slot]
    local i = math.tointeger(data.option)
    local o = s and i and s.options[i]
    if not o then
        return
    end
    work(function()
        if not shown then return end
        -- One choice a category, including rim styles. The basket changes
        -- only when this request actually runs, so a skipped preview stays
        -- out of the basket.
        for _, other in ipairs(menu) do
            if other.cat == s.cat then
                picks[other.id] = nil
            end
        end
        picks[s.id] = i > 1 and i or nil
        said = nil
        local ok
        if o.came or o.none then
            ok = change(o.came and originalOf(s.cat) or {}, s.cat)
        else
            ok = fit(o, s.cat)
        end
        if not ok then
            misfits[s.id] = misfits[s.id] or {}
            misfits[s.id][i] = true
            picks[s.id] = nil
            change(originalOf(s.cat), s.cat)
            say(("%s doesn't fit this car."):format(o.label), true)
        end
    end)
end

function asks.revert()
    work(function()
        if not shown then return end
        picks = {}
        said = "Back as it was."
        saidBad = false
        change(original)
    end)
end

function asks.buy()
    local list, total = basket()
    if #list == 0 or busy then
        return
    end
    work(function()
        if not shown then return end
        if CONFIG.pay == "cash" and total > 0 then
            local have = cash()
            cashAmount = have
            Thread.sleep(0)
            if not shown then return end
            if not have then
                return say("Your cash can't be read in this game.", true)
            end
            -- The game keeps at least 1 in a pocket.
            if have <= total then
                return say(("Not enough cash: %s needed."):format(money(total)), true)
            end
            local ok, err = pcall(LocalPlayer.setCash, have - total)
            if not ok then
                Log.warn("taking cash: " .. tostring(err))
                return say("The game refused the payment.", true)
            end
            cashAmount = have - total
            Thread.sleep(0)
        end
        local names = {}
        for _, b in ipairs(list) do
            names[#names + 1] = ("%s: %s"):format(b.slot, b.label)
        end
        Net.toServer("modshop:bought", about.model, total, names)
        local ok, now = pcall(Vehicles.parts, car)
        original = ok and now or original
        Thread.sleep(0)
        picks = {}
        if CONFIG.pay ~= "cash" then
            say("Installed.")
        else
            say(total > 0 and ("Bought for %s."):format(money(total)) or "Done.")
        end
    end)
end

function asks.close()
    close(false)
end

-- The camera: dragged, zoomed, or switched to the driver's seat (camera.lua).
-- A drag from the page: a sane number of pixels.
local function clampDrag(n)
    return math.max(-2000, math.min(2000, n))
end

function asks.turn(data)
    local dx, dy = tonumber(data.dx), tonumber(data.dy)
    if dx and dy then
        ShopCam.turn(clampDrag(dx), clampDrag(dy))
    end
end

function asks.zoom(data)
    local by = tonumber(data.by)
    if by then
        ShopCam.zoom(by > 0 and 1 or by < 0 and -1 or 0)
    end
end

function asks.view()
    ShopCam.switch()
    refresh()
end

Events.on("ui:message", function(_, data)
    local act = shown and type(data) == "table" and asks[data.ask]
    if act then
        act(data)
    end
end)

-- An open shop closes when the player leaves the car, or it goes.
Thread.spawn(function()
    while true do
        Thread.sleep(LIVE_MS)
        if shown and (not ENTITY.DoesEntityExist(car) or driven() ~= car) then
            close(false)
        end
        -- A job that died (a script error past its time budget ends the
        -- thread) would leave the page on "Fitting…" for good.
        if busy and busySince and os.time() - busySince >= STUCK_S then
            Log.warn("a part change never finished; the shop stops waiting for it")
            job = job + 1
            busy, waiting = false, nil
            said, saidBad = "The game didn't finish changing that part.", true
            refresh()
        end
    end
end)

Events.on("resource:stopping", function()
    close(false)
end)
