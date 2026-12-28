-- The mod shop in the player's game: what fits the car they drive, previews
-- on the car itself, and buying. A car's looks are parts of the game's item
-- catalogue (Vehicles.parts); MODS (catalogue.lua) names the parts we know,
-- CONFIG (config.lua) groups and prices them, NAMES is the vehicles resource's.
--
-- Every slot's first option, "Stock", is the part the car came in with, so a preview
-- can always be undone, also for parts we can't name.

local DRIVER = -1
local LIVE_MS = 250        -- how often an open shop checks the car is still there

local opened = false       -- the page exists
local shown = false
local car, about           -- the vehicle being modded, and what it is
local menu = {}            -- the slots offered: { id, cat, label, section, options }
local slotById = {}
local gameSlot = {}        -- the game's slot -> category, where it lists the parts
local openingSince         -- os.time() when the shop began to ask the game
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

local function has(list, x)
    for _, v in ipairs(list) do
        if v == x then
            return true
        end
    end
    return false
end

-- What the game itself offers vehicle `v`: cat -> its parts' numbers in the
-- game's order, and slot -> cat. Nil when this client can't ask. Takes a few
-- ticks.
local function gameLists(v, model)
    if not Vehicles.slotParts then
        return nil
    end
    local lists, catBySlot = {}, {}
    local own = {}
    for _, cat in ipairs(CONFIG.ownLists) do
        own[cat] = true
    end
    local questions = 0
    -- False when the game can't say.
    local function ask(slot, cat)
        if not slot or catBySlot[slot] or own[cat] or not CONFIG.categories[cat] then
            return true
        end
        local ok, parts = pcall(Vehicles.slotParts, v, slot)
        if not ok then
            Log.info("the game's part lists can't be read: " .. tostring(parts))
            return false
        end
        questions = questions + 1
        if #parts > 200 or questions % 4 == 0 then
            Thread.sleep(0)
        end
        if #parts > 0 then
            catBySlot[slot] = cat
            local list = lists[cat] or {}
            lists[cat] = list
            table.move(parts, 1, #parts, #list + 1, list)
        end
        return true
    end

    local names, seen = {}, {}
    for _, from in ipairs({ CONFIG.everyCar, SLOTS and SLOTS[model] or {} }) do
        for _, name in ipairs(from) do
            if not seen[name] then
                seen[name] = true
                names[#names + 1] = name
            end
        end
    end
    for _, name in ipairs(names) do
        local cat = CONFIG.gameSlots[name]
        if cat and not ask(Hash.joaat(name) & 0xFFFFFFFF, cat) then
            return nil
        end
    end
    if Vehicles.partNames then
        for name, cat in pairs(CONFIG.materialSlots) do
            if not ask(Hash.joaat(name) & 0xFFFFFFFF, cat) then
                return nil
            end
        end
    end
    if Vehicles.partNames then
        for slot, cat in pairs(CONFIG.numberedSlots) do
            if not ask(math.type(slot) == "integer" and slot or Hash.joaat(slot) & 0xFFFFFFFF, cat) then
                return nil
            end
        end
    end
    -- The slots of the parts we know: all of this model's, and the first of
    -- each shared category.
    local sampled = {}
    local function sample(cat, name)
        for _, n in ipairs(fits(name)) do
            local slot, answers = slotOf(n)
            if slot or not answers then
                return ask(slot, cat)
            end
        end
        return true
    end
    for _, row in ipairs(MODS.models[model] or {}) do
        if not sample(row[1], model .. "_" .. row[2]) then
            return nil
        end
    end
    for _, row in ipairs(MODS.shared) do
        if not sampled[row[1]] then
            sampled[row[1]] = true
            if not sample(row[1], row[2]) then
                return nil
            end
        end
    end
    return lists, catBySlot
end

-- Every slot this car may have, each listing its parts as { label, part }.
-- `lists` is what the game offers it, if it could be asked: then a category
-- the game lists has just those parts and the ones made for this model.
local function build(model, kind, lists)
    -- On several slices: a car's lists hold some 3,000 parts.
    local asked, some = lists ~= nil, 0
    local function worked(n)
        some = some + n
        if asked and some >= 300 then
            some = 0
            Thread.sleep(0)
        end
    end
    lists = lists or {}
    local offered = {}  -- the game's part number -> the category it goes in
    local rank = {}     -- and its place there; liveries have an order of their own
    local named = {}    -- and those of them given a name below
    for cat, list in pairs(lists) do
        for i, n in ipairs(list) do
            offered[n] = cat
            rank[n] = cat ~= "livery" and i or nil
        end
        worked(#list)
    end
    local found = {}    -- cat -> list of { label, part }
    local order = {}
    local function add(cat, label, name, shared)
        local numbers = fits(name)
        local game = offered[numbers[1]] or offered[numbers[2]]
        if game then
            cat = game
            named[numbers[1]], named[numbers[2]] = true, true
        elseif shared and lists[cat] then
            return
        end
        if not CONFIG.categories[cat] then
            return
        end
        if not found[cat] then
            found[cat] = {}
            order[#order + 1] = cat
        end
        local list = found[cat]
        list[#list + 1] = { label = label, fits = numbers }
    end

    for _, row in ipairs(MODS.models[model] or {}) do
        add(row[1], row[3], model .. "_" .. row[2])
    end
    for _, row in ipairs(MODS.shared) do
        if lists[row[1]] or suits(model, kind, row[1], row[2]) then
            add(row[1], row[3], row[2], true)
        end
    end
    for _, row in ipairs(MODS.respray) do
        if suits(model, kind, "respray_" .. row[1], row[2]) then
            add("respray_" .. row[1], row[3], row[2], true)
        end
    end

    -- What the game offers and we can't name: numbered, after the named. The
    -- car's own liveries come before all.
    for cat, list in pairs(lists) do
        local rest, from = {}, 1
        if cat == "livery" then
            for i, n in ipairs(list) do
                if n == CONFIG.lastSharedLivery then
                    from = i + 1
                end
            end
        end
        if not found[cat] then
            found[cat] = {}
            order[#order + 1] = cat
        end
        if from > 1 then
            for i = from, #list do
                if not named[list[i]] then
                    named[list[i]] = true
                    table.insert(found[cat], { label = ("This car's %d"):format(i - from + 1), fits = { list[i] } })
                end
            end
        end
        for _, n in ipairs(list) do
            if not named[n] then
                named[n] = true
                rest[#rest + 1] = { label = ("%s %d"):format(CONFIG.unnamed[cat] or CONFIG.categories[cat][1], #rest + 1), fits = { n }, numbered = true }
            end
        end
        table.move(rest, 1, #rest, #found[cat] + 1, found[cat])
        worked(2 * #list)
    end

    local slots = {}
    local function slot(id, cat, label, section, parts)
        local about = CONFIG.categories[cat]
        local price = priceOf(cat)
        local options = { { label = "Stock", price = 0, came = true } }
        if about[3] then
            options[#options + 1] = { label = "None", price = price, none = true }
        end
        for _, p in ipairs(parts) do
            options[#options + 1] = { label = p.label, price = price, fits = p.fits, numbered = p.numbered, rank = rank[p.fits[1]] or rank[p.fits[2]] }
            for k, n in ipairs(p.fits) do
                catOf[n] = cat
                if #p.fits > 1 then
                    wayOf[n] = k
                end
            end
        end
        local s = { id = id, cat = cat, label = label, section = section, options = options, group = CONFIG.groups[cat] }
        slots[#slots + 1] = s
        slotById[id] = s
        worked(2 * #parts)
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

-- What the game's own mechanics call `numbers`, parts or shop items: number ->
-- name, "" for one no shop sells. Nil when the game can't say. Takes some ticks.
local NAMES_AT_ONCE = 256
local waited = 0           -- for the names, this time the shop opens
local function askNames(numbers)
    if not Vehicles.partNames then
        return nil
    end
    local names = {}
    for from = 1, #numbers, NAMES_AT_ONCE do
        local some = table.move(numbers, from, math.min(#numbers, from + NAMES_AT_ONCE - 1), 1, {})
        local ok, got = pcall(Vehicles.partNames, some)
        -- The game loads them the first time.
        while ok and not got and waited < CONFIG.namesWait do
            Thread.sleep(100)
            waited = waited + 100
            ok, got = pcall(Vehicles.partNames, some)
        end
        if not ok or not got then
            Log.info("the game's names for parts can't be read: " .. (ok and "still loading" or tostring(got)))
            return nil
        end
        for i, n in ipairs(some) do
            -- Without the marks for how to draw it ("10~case_lower~s~case_end~ Rims").
            names[n] = got[i]:gsub("~[%w_]+~", "")
        end
        Thread.sleep(0)
    end
    return names
end

-- The same for the parts of `slots`.
local function gameNames(slots)
    local numbers, seen = {}, {}
    for _, s in ipairs(slots) do
        for _, o in ipairs(s.options) do
            -- The part's own number comes first.
            local n = o.fits and o.fits[1]
            if n and not seen[n] then
                seen[n] = true
                numbers[#numbers + 1] = n
            end
        end
    end
    return askNames(numbers)
end

-- Whether a category is what a part is made of.
local function isMaterial(cat)
    return cat:sub(1, 8) == "respray_"
end

-- Puts the parts of a list the game names in the order the game lists them; the
-- ones it doesn't list stay after those.
local function inGameOrder(s, names)
    local parts, named = {}, false
    for i, o in ipairs(s.options) do
        if o.fits then
            parts[#parts + 1] = { o = o, at = o.rank or 100000 + i }
            named = named or (names[o.fits[1]] or "") ~= ""
        end
    end
    if not named then
        return
    end
    table.sort(parts, function(a, b) return a.at < b.at end)
    -- "Stock" and "None" are first already.
    local before = #s.options - #parts
    for i, p in ipairs(parts) do
        s.options[before + i] = p.o
    end
end

-- Gives the options of `slots` the game's names. In a list where it names some,
-- the others go or come last, numbered (CONFIG.nameless). A list it names nothing
-- in keeps our names, those without any last, numbered; one of materials goes.
-- Returns how many got a name, and how many went.
local function applyNames(slots, names)
    local count, gone = 0, 0
    for at = #slots, 1, -1 do
        local s = slots[at]
        local kept, unnamed, times, sold = {}, {}, {}, false
        inGameOrder(s, names)
        for _, o in ipairs(s.options) do
            local name = o.fits and names[o.fits[1]] or ""
            if name ~= "" then
                sold = true
                count = count + 1
                -- Parts may share a name (one shape in several materials).
                times[name] = (times[name] or 0) + 1
                o.label = times[name] > 1 and ("%s %d"):format(name, times[name]) or name
                o.numbered = nil
            end
            -- "Stock" and "None" are no parts.
            local list = o.fits and name == "" and unnamed or kept
            list[#list + 1] = o
        end
        if sold and (CONFIG.nameless == "hide" or CONFIG.soldOnly[s.cat] or isMaterial(s.cat)) then
            gone = gone + #unnamed
            s.options = kept
        elseif isMaterial(s.cat) and not sold then
            table.remove(slots, at)
        else
            local rest = {}
            for _, o in ipairs(unnamed) do
                local list = (o.numbered or sold) and rest or kept
                list[#list + 1] = o
            end
            for i, o in ipairs(rest) do
                o.numbered = true
                o.label = ("%s %d"):format(CONFIG.unnamed[s.cat] or CONFIG.categories[s.cat][1], i)
                kept[#kept + 1] = o
            end
            s.options = kept
        end
        if at % 8 == 0 then
            Thread.sleep(0)
        end
    end
    return count, gone
end

-- The respray (paints.lua) -----------------------------------------------------

-- The respray's lists for vehicle `v`: one for each of the shop's tabs of
-- colours, and one of the paint types. Empty when the game has none for it.
local function paintSlots(v)
    if not Vehicles.partNames then
        return {}
    end
    local function ask(slot)
        slot = math.type(slot) == "integer" and slot or Hash.joaat(slot) & 0xFFFFFFFF
        local ok, list = pcall(Vehicles.slotParts, v, slot)
        Thread.sleep(0)
        return ok and list or {}
    end
    local main = ask(PAINTS.colours[1])
    if #main == 0 then
        return {}
    end
    local lists = { ask(PAINTS.shines[1]), main, ask(PAINTS.colours[2]), ask(PAINTS.colours[3]), ask(PAINTS.shines[2]), ask(PAINTS.shines[3]) }
    local wear = ask(PAINTS.wear)
    local at = {}
    for i, n in ipairs(main) do
        at[n] = i
    end
    local tabs, items = {}, {}
    for _, tab in ipairs(PAINTS.tabs) do
        local colours = {}
        for part, item, looks in tab[3]:gmatch("(%x+) (%x+) (%x+)") do
            part, item = tonumber(part, 16), tonumber(item, 16)
            if at[part] then
                colours[#colours + 1] = { part = part, item = item, looks = "#" .. looks }
                items[#items + 1] = item
            end
        end
        tabs[#tabs + 1] = { id = tab[1], title = tab[2], colours = colours }
    end
    for _, finish in ipairs(PAINTS.finishes) do
        items[#items + 1] = finish[3]
    end
    local names = askNames(items) or {}
    local named, listed = 0, #items - #PAINTS.finishes
    Thread.sleep(0)

    local slots = {}
    local function slot(id, cat, label)
        local s = { id = id, cat = cat, label = label, section = "cosmetics", options = { { label = "Stock", price = 0, came = true } } }
        slots[#slots + 1] = s
        slotById[id] = s
        return s
    end
    local first
    for model, picks in pairs(PAINTS.recommended) do
        if Hash.modelKey(model) == ENTITY.GetEntityModel(v) then
            first = { slot = slot("respray:recommended", "respray", "Recommended"), picks = picks, of = {} }
            first.slot.group, first.slot.swatches = CONFIG.categories.respray[1], true
        end
    end
    local price = priceOf("respray")
    for _, tab in ipairs(tabs) do
        local s = slot("respray:" .. tab.id, "respray", tab.title)
        s.group, s.swatches = CONFIG.categories.respray[1], true
        for k, colour in ipairs(tab.colours) do
            local set = {}
            for _, list in ipairs(lists) do
                local n = #list >= #main and list[at[colour.part] + #list - #main]
                if n then
                    set[#set + 1] = n
                end
            end
            if wear[1] then
                set[#set + 1] = wear[1]
            end
            local label = names[colour.item]
            if label and label ~= "" then
                named = named + 1
            else
                label = ("%s %d"):format(tab.title, k)
            end
            s.options[#s.options + 1] = { label = label, price = price, set = set, looks = colour.looks }
            if first then
                first.of[colour.part] = { label = label, price = price, set = set, looks = colour.looks }
            end
        end
    end
    for _, n in ipairs(first and first.picks or {}) do
        local options = first.slot.options
        options[#options + 1] = first.of[n]
    end
    for at = #slots, 1, -1 do
        if #slots[at].options == 1 then
            slotById[slots[at].id] = nil
            table.remove(slots, at)
        end
    end
    for _, list in ipairs({ lists[1], lists[2], lists[3], lists[4], lists[5], lists[6], wear }) do
        for _, n in ipairs(list) do
            catOf[n] = "respray"
        end
    end
    Thread.sleep(0)

    local types = { ask(PAINTS.types[1]), ask(PAINTS.types[2]), ask(PAINTS.types[3]) }
    local s = slot("painttype", "painttype", CONFIG.categories.painttype[1])
    for _, finish in ipairs(PAINTS.finishes) do
        local want = math.type(finish[1]) == "integer" and finish[1] or Hash.joaat(finish[1]) & 0xFFFFFFFF
        for i, n in ipairs(types[1]) do
            if n == want then
                s.options[#s.options + 1] = { label = (names[finish[3]] or "") ~= "" and names[finish[3]] or finish[2], price = 0, set = { n, types[2][i], types[3][i] } }
            end
        end
    end
    for _, list in ipairs(types) do
        for _, n in ipairs(list) do
            catOf[n] = "painttype"
        end
    end
    Log.info(("mod shop: %d body colours, %d in the shop's tabs, %d named, lists of %d %d %d %d %d %d; %d paint types"):format(
        #main, listed, named, #lists[1], #lists[2], #lists[3], #lists[4], #lists[5], #lists[6], #s.options - 1))
    return slots, names
end

-- Rims' colours and window tints (paints.lua) -----------------------------------

local function hexes(text)
    local list = {}
    for n in text:gmatch("%x+") do
        list[#list + 1] = tonumber(n, 16)
    end
    return list
end

local function slotNumber(slot)
    return math.type(slot) == "integer" and slot or Hash.joaat(slot) & 0xFFFFFFFF
end

-- Puts `slots` after the last one of `cats` in `list`, or last.
local function putAfter(list, slots, cats)
    local at = #list
    for i, s in ipairs(list) do
        if has(cats, s.cat) then
            at = i
        end
    end
    for i, s in ipairs(slots) do
        table.insert(list, at + i, s)
    end
end

-- Adds to `slots`, vehicle `v`'s lists, those for its rims' colours and its
-- windows, where the game has them for it. `names` has the body colours'.
local function addColours(slots, v, names)
    if not Vehicles.partNames then
        return
    end
    -- Every part of a slot is its category's, so the car's own comes off and
    -- goes back.
    local function ask(slot, cat)
        local ok, list = pcall(Vehicles.slotParts, v, slotNumber(slot))
        list = ok and list or {}
        local there = {}
        for _, n in ipairs(list) do
            catOf[n] = cat
            there[n] = true
        end
        Thread.sleep(0)
        return there, #list
    end
    local function make(id, cat, label, section)
        local s = { id = id, cat = cat, label = label, section = section, options = { { label = "Stock", price = 0, came = true } } }
        slotById[id] = s
        return s
    end
    local function add(s, label, set, looks)
        for _, n in ipairs(set) do
            catOf[n] = s.cat
        end
        s.options[#s.options + 1] = { label = label, price = priceOf(s.cat), set = set, looks = looks }
    end
    local rims, tints = PAINTS.rims, PAINTS.tints
    local items = { tints.clear[2] }
    for _, list in ipairs({ rims.styles, rims.layouts }) do
        for _, row in ipairs(list) do
            items[#items + 1] = math.type(row[3]) == "integer" and row[3] or math.type(row[2]) == "integer" and row[2] or nil
        end
    end
    for _, row in ipairs(tints.list) do
        items[#items + 1] = row[2]
    end
    local called = askNames(items) or {}
    local function name(item, label)
        local got = item and called[item] or ""
        return got ~= "" and (got:gsub("%s+", " ")) or label
    end

    -- Windows.
    local front, count = ask(tints.slots[1], "windowtint")
    if count > 0 then
        for i = 2, #tints.slots do
            ask(tints.slots[i], "windowtint")
        end
        local s = make("windowtint", "windowtint", CONFIG.categories.windowtint[1], "body")
        s.swatches = true
        s.options[2] = { label = name(tints.clear[2], tints.clear[1]), price = priceOf("windowtint"), none = true, looks = tints.clear[3] }
        for _, row in ipairs(tints.list) do
            local set = hexes(row[4])
            if front[set[1]] then
                add(s, name(row[2], row[1]), set, row[3])
            end
        end
        putAfter(slots, { s }, { "wing_mirrors", "respray_ext_mirrors" })
    end

    -- Rims. The fifth slot is the first colour's.
    local offered
    offered, count = ask(rims.slots[5], "rimcolour")
    if count == 0 then
        return
    end
    for i, slot in ipairs(rims.slots) do
        if i ~= 5 then
            ask(slot, "rimcolour")
        end
    end
    local looks, item = {}, {}
    for _, tab in ipairs(PAINTS.tabs) do
        for part, sold, colour in tab[3]:gmatch("(%x+) (%x+) (%x+)") do
            part = tonumber(part, 16)
            looks[part], item[part] = "#" .. colour, tonumber(sold, 16)
        end
    end
    local new, total = {}, 0
    for _, tab in ipairs(PAINTS.tabs) do
        local s = make("rimcolour:" .. tab[1], "rimcolour", tab[2], "wheels")
        s.group, s.swatches = CONFIG.categories.rimcolour[1], true
        for row in rims.colours[tab[1]]:gmatch("[^,]+") do
            local set = hexes(row)
            local body = table.remove(set, 1)
            if offered[set[5]] then
                local label = names and names[item[body]] or ""
                add(s, label ~= "" and label or ("%s %d"):format(tab[2], #s.options), set, looks[body])
                s.options[#s.options].body = body
                total = total + 1
            end
        end
        if #s.options > 1 then
            new[#new + 1] = s
        else
            slotById[s.id] = nil
        end
        Thread.sleep(0)
    end
    if #new == 0 then
        return
    end

    local styles = make("rimstyle", "rimstyle", CONFIG.categories.rimstyle[1], "wheels")
    local first = ask(rims.styleSlots[1], "rimstyle")
    ask(rims.styleSlots[2], "rimstyle")
    ask(rims.styleSlots[3], "rimstyle")
    ask(rims.base.slot, "rimstyle")
    for _, row in ipairs(rims.styles) do
        local set = {}
        for i, slot in ipairs(rims.styleSlots) do
            set[i] = Hash.joaat(("cmn_%s_%s"):format(slot, row[1])) & 0xFFFFFFFF
        end
        if first[set[1]] then
            set[#set + 1] = rims.base.part
            add(styles, name(row[3], row[2]), set)
        end
    end
    local layouts = make("rimlayout", "rimlayout", CONFIG.categories.rimlayout[1], "wheels")
    for _, slot in ipairs(rims.layoutSlots) do
        ask(slot, "rimlayout")
    end
    for _, row in ipairs(rims.layouts) do
        add(layouts, name(row[2], row[1]), hexes(row[3]))
    end
    new[#new + 1] = styles
    new[#new + 1] = layouts
    putAfter(slots, new, { "tyres", "rims" })
    Log.info(("mod shop: %d rim colours, %d styles, %d layouts, %d window tints"):format(
        total, #styles.options - 1, #layouts.options - 1, slotById.windowtint and #slotById.windowtint.options - 1 or 0))
end

-- The stance --------------------------------------------------------------------

-- Adds to `slots` vehicle `v`'s lists for how its wheels sit (CONFIG.stance): one
-- for the front wheels and one for the rear, else one for all. `known` learns
-- their slots.
local function addStance(slots, v, known)
    if not Vehicles.slotParts then
        return
    end
    local said = {}
    local function list(about, axle)
        local slot = about.slot
        if axle == "front" then
            slot = about.slotFront or slot .. "_front"
        elseif axle == "rear" then
            slot = about.slotRear or slot .. "_rear"
        end
        slot = slotNumber(slot)
        local ok, parts = pcall(Vehicles.slotParts, v, slot)
        Thread.sleep(0)
        if not ok or #parts == 0 then
            return nil
        end
        local cat = ("stance_%s_%s"):format(about.id, axle)
        local offered = {}
        for _, n in ipairs(parts) do
            offered[n] = true
        end
        local base = "cmn_statmod_" .. about.part .. (axle == "all" and "" or "_" .. axle)
        local ways = about.ways or { "decrease", "increase" }
        -- `bare` is as the car was made: "Stock" once another step was bought.
        local s = { id = cat, cat = cat, label = CONFIG.categories[cat][1], section = "stance", steps = {}, base = 1,
            bare = { label = "Stock", price = priceOf(cat), none = true },
            options = { { label = "Stock", price = 0, came = true } } }
        local function step(way, n, by)
            -- The game spells some without the last line ("increase04").
            local part = Hash.joaat(("%s_%s_%02d"):format(base, way, n)) & 0xFFFFFFFF
            if not offered[part] then
                part = Hash.joaat(("%s_%s%02d"):format(base, way, n)) & 0xFFFFFFFF
            end
            if offered[part] and by == 0 then
                offered[part] = nil
                s.bare.none, s.bare.fits = nil, { part }
            elseif offered[part] then
                offered[part] = nil
                s.steps[#s.steps + 1] = by
                s.options[#s.options + 1] = { price = priceOf(cat), fits = { part },
                    label = ("%s %d"):format(about.says[by < 0 and 1 or 2], n) }
            end
        end
        for n = CONFIG.stanceSteps, 1, -1 do
            step(ways[1], n, -n)
        end
        Thread.sleep(0)
        for n = 0, CONFIG.stanceSteps do
            step(ways[2], n, n)
        end
        Thread.sleep(0)
        local left = {}
        for n in pairs(offered) do
            left[#left + 1] = ("%08X"):format(n)
        end
        said[#said + 1] = ("%s %s %d of %d, %s to %s%s"):format(about.id, axle, #s.steps, #parts, tostring(s.steps[1]), tostring(s.steps[#s.steps]),
            #left > 0 and " (not: " .. table.concat(left, " ", 1, math.min(#left, 6)) .. ")" or "")
        if #s.steps == 0 then
            return nil
        end
        for _, n in ipairs(parts) do
            catOf[n] = cat
        end
        known[slot] = cat
        return s
    end
    for _, about in ipairs(CONFIG.stance) do
        local own = {}
        own[1] = list(about, "front")
        own[#own + 1] = list(about, "rear")
        if #own == 0 then
            own[1] = list(about, "all")
        end
        for _, s in ipairs(own) do
            s.dial = { title = about.title, says = about.says }
            slotById[s.id] = s
            slots[#slots + 1] = s
        end
    end
    Log.info("mod shop: stance: " .. (#said > 0 and table.concat(said, "; ") or "none"))
end

-- Which step of the stance the car had when it came, or was last bought: 1 for
-- none.
local function learnBases()
    local on = {}
    for _, p in ipairs(original) do
        on[p] = true
    end
    for _, s in ipairs(menu) do
        if s.dial then
            s.base = 1
            for i, o in ipairs(s.options) do
                if o.fits and on[o.fits[1]] then
                    s.base = i
                end
            end
        end
    end
end

-- What is picked from a list: its first option, which is as the car came, when
-- nothing is.
local function pickOf(s)
    local i = picks[s.id]
    return i == 1 and s.bare or s.options[i or 1]
end

-- A front window decal goes on with a sunstrip: the car's own, or a clear one.
local function addSunstrips(slots, v, parts)
    local s = slotById.decal_front
    if not s then
        return
    end
    local ok, strips = pcall(Vehicles.slotParts, v, CONFIG.sunstrip.slot)
    Thread.sleep(0)
    if not ok or #strips == 0 then
        return
    end
    local strip = CONFIG.sunstrip.clear
    for _, n in ipairs(strips) do
        catOf[n] = "decal_front"
    end
    for _, p in ipairs(parts) do
        strip = catOf[p] == "decal_front" and p or strip
    end
    for _, o in ipairs(s.options) do
        if o.fits then
            o.set, o.fits = { strip, o.fits[1] }, nil
        end
    end
end

-- Changing parts ---------------------------------------------------------------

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
    -- From the game's own list there is one number, and it is the right one.
    local one = #o.fits == 1
    local order = one and { 1 } or way == 2 and { 2, 1 } or { 1, 2 }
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
            if not one and way ~= k then
                way = k
                Log.info(("parts go on by their %s (%08X for %s)"):format(WAYS[k], o.fits[k], o.label))
            end
            return true
        end
    end
    Log.info(("the game took neither number for %s: %08X, %08X"):format(o.label, o.fits[1], o.fits[2] or 0))
    return false
end

-- Puts all the parts of `want` on for category `cat`. One may bring others of
-- them, so the car is asked before each.
local function fitSet(want, cat)
    for _, p in ipairs(Vehicles.parts(car)) do
        if catOf[p] == cat and not has(want, p) then
            Vehicles.removePart(car, p)
            Thread.sleep(0)
        end
    end
    local brought = 0
    for i, p in ipairs(want) do
        if has(Vehicles.parts(car), p) then
            brought = brought + (i > 1 and 1 or 0)
        else
            Vehicles.addPart(car, p)
        end
        Thread.sleep(0)
    end
    local have, on, list = Vehicles.parts(car), 0, {}
    for i, p in ipairs(want) do
        local there = has(have, p)
        on = on + (there and 1 or 0)
        list[i] = ("%08X%s"):format(p, there and "" or " (not on)")
    end
    Log.info(("mod shop: %s: %d of %d on, %d already there: %s"):format(cat, on, #want, brought, table.concat(list, " ")))
    return on > 0
end

-- Most of a car's own parts have no name we know, so a new part would go on
-- beside them and "Stock" couldn't find them. The game says which slot
-- each part goes in: one in the slot of a category's options is that
-- category's.
local function learnSlots()
    local catBySlot, seen = {}, {}
    for slot, cat in pairs(gameSlot) do
        catBySlot[slot] = cat
        seen[cat] = true
    end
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

-- The car as it came with the other picks on it: what it goes back to when a
-- category that changes the whole car is undone.
local function withoutCat(cat)
    local replaced, want = {}, {}
    for _, s in ipairs(menu) do
        local o = pickOf(s)
        if s.cat ~= cat and not o.came then
            replaced[s.cat] = o
        end
    end
    local have = Vehicles.parts(car)
    Thread.sleep(0)
    for _, p in ipairs(original) do
        if not replaced[catOf[p]] then
            want[#want + 1] = p
        end
    end
    for _, o in pairs(replaced) do
        for _, n in ipairs(o.set or o.fits or {}) do
            if has(have, n) then
                want[#want + 1] = n
            end
        end
    end
    return want
end

-- A parked car's physics sleep, and it hangs in the air when its wheels move up:
-- wakes it to drop onto them, a few times as the new height may take a moment.
local settling = 0
local function settle(v)
    settling = settling + 1
    local mine = settling
    Thread.spawn(function()
        for _ = 1, 5 do
            local ok, err = pcall(function()
                if ENTITY.DoesEntityExist(v) then
                    PHYSICS.ActivatePhysics(v)
                end
            end)
            if not ok then
                Log.info("the car can't be woken to settle: " .. tostring(err))
                return
            end
            Thread.sleep(100)
            if settling ~= mine then
                return
            end
        end
    end)
end

-- Puts a category back as the car came.
local function undo(cat)
    if CONFIG.wholeCar[cat] then
        return change(withoutCat(cat))
    end
    return change(originalOf(cat), cat)
end

-- A style may take off parts picked before it: those leave the basket.
local function dropLost(cat)
    local have = Vehicles.parts(car)
    Thread.sleep(0)
    for _, s in ipairs(menu) do
        local o = pickOf(s)
        if s.cat ~= cat and o.fits then
            local on = false
            for _, n in ipairs(o.fits) do
                on = on or has(have, n)
            end
            if not on then
                picks[s.id] = nil
            end
        end
    end
end

-- The materials a wrap covers, by part number: its category. Paint isn't one.
local covered = {}
local free = {}            -- slot ids whose pick the shop made itself: no charge

local function learnCovered()
    covered = {}
    local paint, cats = {}, {}
    for _, name in ipairs(CONFIG.underWrap) do
        cats[CONFIG.materialSlots[name]] = true
        for n = 1, 3 do
            for _, p in ipairs(fits(("cmn_%s_paint%d"):format(name, n))) do
                paint[p] = true
            end
        end
    end
    for _, s in ipairs(menu) do
        if cats[s.cat] then
            for _, o in ipairs(s.options) do
                if o.fits and not paint[o.fits[1]] then
                    covered[o.fits[1]] = s.cat
                end
            end
        end
    end
end

-- Takes the wrap off for a material it would hide. True if there was one.
local function unwrap()
    local wrapped = false
    for _, p in ipairs(Vehicles.parts(car)) do
        wrapped = wrapped or catOf[p] == "livery"
    end
    Thread.sleep(0)
    if not wrapped then
        return false
    end
    for _, s in ipairs(menu) do
        if s.cat == "livery" then
            for i, o in ipairs(s.options) do
                if o.none then
                    change({}, "livery")
                    picks[s.id] = i
                    free[s.id] = true
                    return true
                end
            end
        end
    end
    return false
end

-- The basket: what is previewed and not yet bought.
local function basket()
    local list, total = {}, 0
    for _, s in ipairs(menu) do
        local o = pickOf(s)
        if not o.came then
            local price = free[s.id] and 0 or o.price
            list[#list + 1] = { slot = CONFIG.categories[s.cat][1], label = o.label, price = price }
            total = total + price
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
    local bases = {}
    for _, s in ipairs(menu) do
        bases[s.id] = s.dial and s.base or nil
    end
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
        bases = bases,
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
                Thread.sleep(0)
                settle(was)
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

local OPTIONS_AT_ONCE = 100
local COLOURS_AT_ONCE = 16  -- 500 paint names would fill the message

local function open()
    if openingSince and os.time() - openingSince < STUCK_S then
        return
    end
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
    local what = byKey[key] or { model = ("0x%016X"):format(key), label = "This vehicle" }
    openingSince = os.time()
    waited = 0
    local asking, lists, slots = pcall(gameLists, v, what.model)
    if not asking then
        Log.warn("asking the game for its parts: " .. tostring(lists))
        lists, slots = nil, nil
    end
    -- Each on a slice of its own: a car has 1,700 liveries.
    local function rest()
        if lists then
            Thread.sleep(0)
        end
    end
    rest()
    local offered = build(what.model, what.kind, lists)
    rest()
    local naming, names = pcall(gameNames, offered)
    openingSince = nil
    if not naming then
        Log.warn("asking the game for its names: " .. tostring(names))
        names = nil
    end
    if names then
        Log.info(("mod shop: the game names %d parts, %d without a name left out"):format(applyNames(offered, names)))
    end
    rest()
    if lists then
        local paints, called = paintSlots(v)
        table.move(offered, 1, #offered, #paints + 1)
        table.move(paints, 1, #paints, 1, offered)
        addSunstrips(offered, v, parts)
        addColours(offered, v, called)
        addStance(offered, v, slots)
    end
    -- That took a few ticks: the player may have gone.
    if shown or busy or driven() ~= v then
        return
    end
    about = what
    car, original = v, parts
    picks, misfits, said = {}, {}, nil
    cashAmount = nil
    gameSlot = slots or {}
    menu = offered
    learnBases()
    if lists then
        local counts = {}
        for cat, list in pairs(lists) do
            counts[#counts + 1] = ("%s %d"):format(cat, #list)
        end
        table.sort(counts)
        Log.info("the game offers: " .. table.concat(counts, ", "))
    end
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

    local sections, long = {}, {}
    for _, section in ipairs(CONFIG.sections) do
        local slots = {}
        for _, s in ipairs(menu) do
            if s.section == section.id then
                -- Names only: a slot's parts cost the same. The numbered
                -- ones, always last, go as a count. A long list follows on
                -- its own: a message to the page holds 64 KiB.
                local options, numbered, looks = {}, 0, nil
                for i, o in ipairs(s.dial and {} or s.options) do
                    local look = o.looks or o.fits and CONFIG.looks[o.fits[1]]
                    if look then
                        looks = looks or {}
                        looks[#looks + 1] = look
                    end
                    if o.numbered then
                        numbered = numbered + 1
                    else
                        options[i] = o.label
                    end
                end
                -- They go by place: all but "Stock" have one, or none do.
                if looks and #looks ~= #s.options - 1 then
                    looks = nil
                end
                if #options > OPTIONS_AT_ONCE or s.swatches and #options > COLOURS_AT_ONCE then
                    long[#long + 1] = { slot = s.id, options = options }
                    options = {}
                end
                local price = priceOf(s.cat)
                local priceText = CONFIG.pay == "cash" and money(price) or "Free"
                slots[#slots + 1] = { id = s.id, label = s.label, options = options, price = price, priceText = priceText, group = s.group,
                    under = (CONFIG.under[s.cat] or {})[1], as = (CONFIG.under[s.cat] or {})[2], tiles = isMaterial(s.cat) or CONFIG.swatches[s.cat] or s.swatches or nil, looks = looks,
                    dial = s.dial, steps = s.steps, variant = CONFIG.variants[s.cat], finish = CONFIG.finishes[s.cat], along = CONFIG.along[s.cat],
                    numbered = numbered, numberedAs = CONFIG.unnamed[s.cat] or CONFIG.categories[s.cat][1] }
            end
        end
        if section.id == "stance" and lists then
            if #slots > 0 then
                slots[#slots + 1] = { id = "stance:stock", act = "stock", label = "Stock Stance", about = "All five as the car was made", options = { "" } }
            end
            -- Buttons, not lists: asks.max.
            table.insert(slots, 1, { id = "max:all", act = "max", what = "all", label = "Max Out", about = "Best parts, body kit, repair", options = { "" } })
            table.insert(slots, 2, { id = "max:performance", act = "max", what = "performance", label = "Max Performance", about = "Best engine parts only", options = { "" } })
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
    for _, l in ipairs(long) do
        for from = 1, #l.options, OPTIONS_AT_ONCE do
            local some = table.move(l.options, from, math.min(#l.options, from + OPTIONS_AT_ONCE - 1), 1, {})
            send("options", { slot = l.slot, from = from, options = some })
        end
    end
    UI.focus(true)
    work(function()
        cashAmount = cash()
        Thread.sleep(0)
        learnSlots()
        Thread.sleep(0)
        learnCovered()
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

-- What goes on along with a pick (CONFIG.along): `chosen` is what the page
-- shows for them, slot -> option.
local function putAlong(cat, chosen)
    for _, id in ipairs(CONFIG.along[cat] or {}) do
        local s = slotById[id]
        local i = s and (math.tointeger(chosen[id]) or picks[id] or 2)
        local o = i and i > 1 and s.options[i]
        if o and picks[id] ~= i then
            picks[id] = i
            if not (o.set and fitSet(o.set, s.cat) or o.fits and fit(o, s.cat)) then
                picks[id] = nil
                undo(s.cat)
            end
            Thread.sleep(0)
        end
    end
end

local function undoAlong(cat)
    for _, id in ipairs(CONFIG.along[cat] or {}) do
        if slotById[id] and picks[id] then
            Thread.sleep(0)
            picks[id] = nil
            undo(slotById[id].cat)
        end
    end
end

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
        free[s.id] = nil
        said = nil
        local ok
        if o.came or o.none then
            if o.came then
                ok = undo(s.cat)
                undoAlong(s.cat)
            else
                ok = change({}, s.cat)
            end
        elseif o.set then
            ok = fitSet(o.set, s.cat)
            if ok and s.cat == "respray" and unwrap() then
                said, saidBad = "The wrap is off: it covered the paint.", false
            end
        else
            ok = fit(o, s.cat)
            if ok and CONFIG.wholeCar[s.cat] then
                dropLost(s.cat)
            end
            if ok and covered[o.fits[1]] and unwrap() then
                said, saidBad = "The wrap is off: it covered this material.", false
            elseif ok and s.cat == "livery" then
                for _, other in ipairs(menu) do
                    local m = other.options[picks[other.id] or 1]
                    if other.cat == "respray" and m.set or m.fits and covered[m.fits[1]] then
                        said, saidBad = "A wrap covers the paint and materials you picked.", false
                    end
                end
            end
        end
        if not ok then
            misfits[s.id] = misfits[s.id] or {}
            misfits[s.id][i] = true
            picks[s.id] = nil
            undo(s.cat)
            undoAlong(s.cat)
            say(("%s doesn't fit this car."):format(o.label), true)
        elseif i > 1 then
            putAlong(s.cat, type(data.along) == "table" and data.along or {})
        end
    end)
end

-- A step of the stance, for the front wheels, the rear ones or both: `picks` is
-- slot -> option.
function asks.stance(data)
    local wanted = {}
    for id, i in pairs(type(data.picks) == "table" and data.picks or {}) do
        local s = slotById[id]
        i = math.tointeger(i)
        if s and s.dial and i and s.options[i] then
            wanted[#wanted + 1] = { s = s, i = i }
        end
    end
    if #wanted == 0 then
        return
    end
    table.sort(wanted, function(a, b) return a.s.id < b.s.id end)
    work(function()
        if not shown then return end
        said, saidBad = nil, false
        for _, w in ipairs(wanted) do
            local s = w.s
            local o = w.i == 1 and s.bare or s.options[w.i]
            local ok
            if w.i == s.base then
                ok = undo(s.cat)
            elseif o.none then
                ok = change({}, s.cat)
            else
                ok = fit(o, s.cat)
            end
            picks[s.id] = ok and w.i ~= s.base and w.i or nil
            if not ok then
                misfits[s.id] = misfits[s.id] or {}
                misfits[s.id][w.i] = true
                undo(s.cat)
                said, saidBad = ("%s: %s doesn't fit this car."):format(s.label, o.label), true
            end
            Thread.sleep(0)
        end
        settle(car)
        said = said or data.say
    end)
end

-- The whole stance as the car was made, also once another was bought.
function asks.stock()
    local all, off = {}, false
    for _, s in ipairs(menu) do
        if s.dial then
            all[s.id] = 1
            off = off or (picks[s.id] or s.base) ~= 1
        end
    end
    if not off then
        return say("The stance is stock already.")
    end
    asks.stance({ picks = all, say = "The stance is stock. Apply to keep it." })
end

-- The best option of a category's list: the last the game lists of those it
-- names, else of all. Nil when it lists none.
local function bestOf(s)
    local best, at
    local want = CONFIG.maxOut.best[s.cat]
    want = want and Hash.joaat(want) & 0xFFFFFFFF
    for i, o in ipairs(s.options) do
        if want and o.fits and o.fits[1] == want then
            return i
        end
        if o.fits and o.rank then
            local value = o.rank + (o.numbered and 0 or 100000)
            if not at or value > at then
                best, at = i, value
            end
        end
    end
    return best
end

-- Max Out: the best performance parts, and with "all" the last of the body's
-- too, and a repair.
function asks.max(data)
    local all = data.what == "all"
    work(function()
        if not shown then return end
        local cats = table.move(CONFIG.maxOut.performance, 1, #CONFIG.maxOut.performance, 1, {})
        if all then
            table.move(CONFIG.maxOut.looks, 1, #CONFIG.maxOut.looks, #cats + 1, cats)
        end
        local new, had, done = 0, 0, {}
        for _, cat in ipairs(cats) do
            local s = slotById[cat]
            local i = s and bestOf(s)
            if not shown then return end
            if i then
                local o = s.options[i]
                -- Each may take a while: this is still the one job.
                busySince = os.time()
                if has(original, o.fits[1]) or has(original, o.fits[2]) then
                    picks[s.id] = nil
                    undo(cat)
                    had = had + 1
                elseif fit(o, cat) then
                    picks[s.id] = i
                    free[s.id] = nil
                    new = new + 1
                    done[#done + 1] = ("%s: %s"):format(cat, o.label)
                else
                    -- What was on before, if that was picked here.
                    local was = pickOf(s)
                    if was.came or not was.fits or not fit(was, cat) then
                        picks[s.id] = nil
                        undo(cat)
                    end
                    done[#done + 1] = ("%s: %s refused"):format(cat, o.label)
                end
                Thread.sleep(0)
            end
        end
        -- One part may push another off.
        dropLost(nil)
        if all then
            local ok, err = pcall(VEHICLE.SetVehicleFixed, car)
            if not ok then
                Log.warn("the mod shop can't repair the car: " .. tostring(err))
            end
        end
        Log.info("mod shop: max out: " .. (#done > 0 and table.concat(done, "; ") or "nothing to add"))
        said, saidBad = new > 0 and ("%d part%s fitted. Apply to keep them."):format(new, new == 1 and "" or "s")
            or had > 0 and "This car already has the best parts." or "The game offers no such parts for this car.", false
    end)
end

-- The rims in the body's colour.
function asks.match(data)
    if not shown then
        return
    end
    local on = {}
    for _, n in ipairs(Vehicles.parts(car)) do
        on[n] = true
    end
    for _, s in ipairs(menu) do
        for i, o in ipairs(s.options) do
            if o.body and on[o.body] then
                asks.pick({ slot = s.id, option = i, along = data.along })
                return
            end
        end
    end
    say("The rims don't come in this car's body color.", true)
end

function asks.revert()
    work(function()
        if not shown then return end
        picks = {}
        said = "Back as it was."
        saidBad = false
        change(original)
        Thread.sleep(0)
        settle(car)
        local now, off = Vehicles.parts(car), 0
        for _, p in ipairs(original) do
            off = off + (has(now, p) and 0 or 1)
        end
        Log.info(("mod shop: restored: %d parts, had %d, %d of those missing"):format(#now, #original, off))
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
        learnBases()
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

-- The page opened a part, or went back to the list (no slot).
function asks.look(data)
    local s = slotById[data.slot]
    ShopCam.look(s and s.cat)
    refresh()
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
