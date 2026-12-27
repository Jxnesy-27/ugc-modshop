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
local rememberedMisfits = {} -- model -> rejected part hashes in this client session
local said, saidBad
local busy = false         -- parts are being changed
local purse                -- last { cash, bank } read; refreshing the page is cheap
local specs = {}
local mine = {}            -- cat -> parts its pick put on the car
local touched = {}         -- cat -> the car's own parts that came off for it

local function kitLabel(name)
    local label = name:gsub("^unique_", ""):gsub("^excon_", ""):gsub("_preset(%d+)$", " %1")
    return (label:gsub("_", " "):gsub("^%l", string.upper):gsub(" %l", string.upper))
end

local function kitEngine(model, name)
    local engines = CONFIG.kitEngines and CONFIG.kitEngines[model]
    return engines and engines[name]
end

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

-- Whether parts cost money ("money", or "cash" from older configs).
local function paid()
    return CONFIG.pay ~= "free"
end

-- What a part of a category costs: nothing unless the shop charges.
local function priceOf(cat)
    return paid() and CONFIG.categories[cat][2] or 0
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
    if kind == "motorcycle" then
        return CONFIG.bikeRims
    elseif kind == "quad" then
        return CONFIG.quadRims
    end
    if kind == "boat" or kind == "aircraft" or kind == "trailer" or kind == "bicycle" or kind == "mobility_scooter" then
        return {}
    end
    local styles = {}
    for _, style in ipairs(CONFIG.rims) do
        if (style[1] ~= "donk" and style[1] ~= "lowrider") or kind == "sedan" or kind == "coupe" or kind == "muscle" then
            styles[#styles + 1] = style
        end
    end
    return styles
end

-- An option's two numbers, worked out when first needed: a car has thousands.
local function numbers(o)
    if not o.fits and o.name then
        o.fits = fits(o.name)
    end
    return o.fits
end

local function tyreFitsKind(model, kind, name)
    if kind == "motorcycle" then return name == "tyre_motorbike_001" end
    if kind == "quad" then return name:match("^tyre_offroad_") or name:match("^tyre_rally_") or name:match("^tyre_mud_") end
    if #rimStyles(kind) == 0 or name == "tyre_motorbike_001" then return false end
    if model == "rebel" then
        return name:match("^tyre_rally_") or name:match("^tyre_offroad_") or name:match("^tyre_mud_") or name:match("^tyre_monster_")
    end
    if name:match("^tyre_truck_") or name:match("^tyre_dump_") or name:match("^tyre_tractor_") then
        return kind == "utility" or kind == "van"
    end
    return true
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
    if CONFIG.blockedForModel[model] and CONFIG.blockedForModel[model][cat] then
        return false
    end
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
    for prefix, kinds in pairs(CONFIG.styleFor or {}) do
        if name:sub(1, #prefix) == prefix and not kinds[kind] then return false end
    end
    -- A common lowrider or donk accessory is a poor candidate for a pickup,
    -- supercar or bike. Keep model-specific parts outside this restriction.
    if name:find("_lr_", 1, true) or name:find("_donk_", 1, true) then
        if kind ~= "sedan" and kind ~= "coupe" and kind ~= "muscle" then return false end
    end
    return only == nil or only[kind] == true
end

-- Every slot this car may have, each listing its parts as { label, part }.
local function build(model, kind)
    local found = {}    -- cat -> list of { label, part }
    local function add(cat, label, name)
        if not CONFIG.categories[cat] then
            return
        end
        if not found[cat] then
            found[cat] = {}
        end
        local list = found[cat]
        list[#list + 1] = { label = label, name = name }
    end

    for _, row in ipairs(MODS.models[model] or {}) do
        add(row[1], row[3], model .. "_" .. row[2])
    end
    local modelCats = {}
    for cat in pairs(found) do modelCats[cat] = true end
    for _, row in ipairs(MODS.shared) do
        if row[1] ~= "plates" and row[1] ~= "engine" and suits(model, kind, row[1], row[2]) and not (CONFIG.preferModelParts[row[1]] and modelCats[row[1]]) then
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
        local extra = parts.extra
        for _, p in ipairs(parts) do
            -- Paints and the like are told by what they change (mine), so
            -- their numbers can wait.
            if not extra then
                for k, n in ipairs(numbers(p)) do
                    catOf[n] = cat
                    wayOf[n] = k
                end
            end
            if not (rememberedMisfits[model] and rememberedMisfits[model][p.name]) then
                options[#options + 1] = { label = p.label, price = price, name = p.name, fits = p.fits, tab = p.tab, swatch = p.swatch }
            end
        end
        if #options == 1 or (#options == 2 and about[3]) then return end
        local s = { id = id, cat = cat, label = label, section = section, options = options, extra = extra }
        slots[#slots + 1] = s
        slotById[id] = s
    end

    -- The categories of extras.lua: a list like the others, or nil.
    local bike = CONFIG.bikeKinds[kind] == true
    local craft = kind == "boat" or kind == "aircraft" or kind == "trailer"
    local function extras(cat)
        local parts = { extra = true }
        local function take(key)
            local e = EXTRAS.cats[key]
            if not e then return end
            for _, row in ipairs(e.items) do
                parts[#parts + 1] = { name = e.prefix .. row[1], label = row[2], tab = row[3], swatch = row[4] }
            end
            if e.palette then
                for _, row in ipairs(EXTRAS.colours) do
                    parts[#parts + 1] = { name = e.prefix .. row[1], label = row[2], tab = row[3], swatch = row[4] }
                end
            end
        end
        if cat == "stripes" or cat == "liveries" then
            for _, row in ipairs(EXTRAS.liveries[model] and EXTRAS.liveries[model][cat] or {}) do
                parts[#parts + 1] = { name = model .. "_livery_" .. row[1], label = row[2], tab = row[3] }
            end
            return parts
        elseif cat == "engine" then
            if not craft and kind ~= "bicycle" then take("engine_" .. (CONFIG.engineFor[kind] or "cmn")) end
            return parts
        elseif cat == "plates" or cat == "platemount" or cat == "sidewall" then
            if craft or kind == "bicycle" then return parts end
            take(bike and cat .. "_bike" or cat)
            if cat == "platemount" and CONFIG.onlyFor.platemount_lr[kind] then take("platemount_lr") end
            return parts
        elseif not EXTRAS.cats[cat] then
            return nil
        end
        if cat == "respray_chs_frame" then
            if bike then take(cat) end
        elseif cat == "paint" or cat == "painttype" then
            if kind ~= "trailer" then take(cat) end
        elseif craft then
            return parts
        elseif not bike or CONFIG.bikeResprays[cat] or cat == "wraps" or cat == "wrapfill" or cat:sub(1, 3) == "rim" then
            local only = CONFIG.onlyFor[cat]
            if not only or only[kind] then take(cat) end
        end
        return parts
    end

    catOf = {}
    wayOf = {}
    slotById = {}
    for _, section in ipairs(CONFIG.sections) do
        Thread.sleep(0)    -- thousands of options: a slice for each section
        for _, cat in ipairs(section.cats) do
            if cat == "tyres" then
                -- The game's own tyre sets by family, then the bare tyres
                -- found with /modparts probe.
                local parts = {}
                for _, row in ipairs(EXTRAS.cats.tyres.items) do
                    local head = row[1]:match("^(%a+)_")
                    local suited
                    if kind == "motorcycle" then suited = head == "motorbike"
                    elseif kind == "bicycle" or kind == "quad" then suited = head == kind
                    else
                        local only = CONFIG.tyresFor[row[3]]
                        suited = #rimStyles(kind) > 0 and head ~= "motorbike" and head ~= "bicycle" and head ~= "quad" and (not only or only[kind])
                    end
                    if suited then parts[#parts + 1] = { name = EXTRAS.cats.tyres.prefix .. row[1], label = row[2], tab = row[3] } end
                end
                for _, t in ipairs(CONFIG.tyres) do
                    if tyreFitsKind(model, kind, t[1]) then
                        parts[#parts + 1] = { label = t[2], name = t[1], tab = "Basic" }
                    end
                end
                slot("tyres", "tyres", CONFIG.categories.tyres[1], section.id, parts)
            elseif cat == "rimsize" and #rimStyles(kind) > 0 then
                -- Smallest to largest.
                local parts = {}
                for n = CONFIG.rimSizes.smallest, 1, -1 do
                    parts[#parts + 1] = { label = ("Smaller %d"):format(n), name = ("cmn_statmod_rim_size_decrease_%02d"):format(n) }
                end
                for n = 0, CONFIG.rimSizes.largest do
                    parts[#parts + 1] = { label = n == 0 and "Standard" or ("Larger %d"):format(n), name = ("cmn_statmod_rim_size_increase_%02d"):format(n) }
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
                            parts[#parts + 1] = { label = ("%s %02d"):format(style[2], n), name = name }
                        end
                        slot("rims:" .. style[1], "rims", style[2], section.id, parts)
                    end
                end
            else
                local parts = extras(cat) or found[cat]
                if parts then
                    slot(cat, cat, CONFIG.categories[cat][1], section.id, parts)
                end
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

-- What is in `a` and not in `b`.
local function without(a, b)
    local there, list = {}, {}
    for _, p in ipairs(b) do there[p] = true end
    for _, p in ipairs(a) do
        if not there[p] then list[#list + 1] = p end
    end
    return list
end
local wayFor = {}          -- cat -> the number (1 or 2) the game took last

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

-- Puts option `o` on, by whichever of its numbers the game takes: "on",
-- "same" when the game took it and nothing changed, or "refused".
-- Many items stand for several parts and never show in the car's list
-- themselves (paints, plates), so what counts is that the list changed. The
-- game swaps out what was in the slot; others of the category are taken off.
local function fit(o, cat)
    local first = wayFor[cat] or way
    local order = first == 2 and { 2, 1 } or { 1, 2 }
    numbers(o)
    local same = false
    for _, k in ipairs(order) do
        local n = o.fits[k]
        local before = Vehicles.parts(car)
        Thread.sleep(0)
        local already = has(before, n)
        local ok, accepted = true, true
        if not already then
            ok, accepted = pcall(Vehicles.addPart, car, n)
            Thread.sleep(0)
            -- Past the time budget the call may still have worked: ask the car.
            if not ok then
                Log.warn(("changing parts: %s"):format(tostring(accepted)))
            end
        end
        local after = Vehicles.parts(car)
        Thread.sleep(0)
        local added = without(after, before)
        if already or has(after, n) or #added > 0 or #without(before, after) > 0 then
            for _, p in ipairs(after) do
                if catOf[p] == cat and p ~= n and not has(added, p) then
                    Vehicles.removePart(car, p)
                    Thread.sleep(0)
                end
            end
            if wayFor[cat] ~= k then
                wayFor[cat] = k
                Log.info(("%s go on by their %s (%08X for %s)"):format(cat, WAYS[k], n, o.label))
            end
            return "on"
        end
        -- It knows this number, so the other one won't do better.
        if ok and accepted then
            same = true
            break
        end
    end
    if same then
        Log.info(("the game took %s and nothing changed: %08X, %08X"):format(o.name, o.fits[1], o.fits[2]))
        return "same"
    end
    Log.info(("the game took neither number for %s: %08X, %08X"):format(o.name, o.fits[1], o.fits[2]))
    return "refused"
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
        if not s.extra and not seen[s.cat] and o.name then
            seen[s.cat] = true
            for _, n in ipairs(numbers(o)) do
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

-- Hides the options of CONFIG.slotChecked that go in a slot this car has no
-- part in (the page leaves misfits out). Only when some options do match: if
-- none does, the car's own parts can't tell us anything, so all stay.
local function checkSlots()
    local own
    for _, s in ipairs(menu) do
        if CONFIG.slotChecked and CONFIG.slotChecked[s.cat] then
            if not own then
                own = {}
                for _, p in ipairs(original) do
                    local slot, answers = slotOf(p)
                    if not answers then return end
                    if slot then own[slot] = true end
                end
            end
            local wrong, right, unknown, slots = {}, 0, 0, {}
            local refused = rememberedMisfits[about.model] or {}
            local kept = {}
            for i, o in ipairs(s.options) do
                if o.name then
                    numbers(o)
                    if refused[o.name] then kept[i] = true end
                    local slot = slotOf(o.fits[1]) or slotOf(o.fits[2])
                    if not slot then
                        unknown = unknown + 1
                    else
                        slots[slot] = (slots[slot] or 0) + 1
                        if own[slot] then right = right + 1 else wrong[#wrong + 1] = i end
                    end
                end
            end
            if not shown then return end
            if right > 0 then
                for _, i in ipairs(wrong) do kept[i] = true end
            end
            misfits[s.id] = next(kept) and kept or nil
            local seen = {}
            for slot, n in pairs(slots) do
                seen[#seen + 1] = ("%08X x%d%s"):format(slot, n, own[slot] and " (on the car)" or "")
            end
            table.sort(seen)
            Log.info(("mod shop slot check: %s on a %s: %d fit the car's slots, %d don't%s, %d unknown: %s"):format(
                s.cat, about.model, right, #wrong, right > 0 and " (hidden)" or " (shown: nothing to compare with)",
                unknown, table.concat(seen, ", ")))
        end
    end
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

-- Puts category `cat` back as the car came, or (`bare`) takes its parts off.
local function undo(cat, bare)
    local own = originalOf(cat)
    for _, p in ipairs(touched[cat] or {}) do
        if not has(own, p) then own[#own + 1] = p end
    end
    for _, p in ipairs(Vehicles.parts(car)) do
        local ours = mine[cat] and mine[cat][p] and not has(original, p)
        if ours or (catOf[p] == cat and (bare or not has(own, p))) then
            Thread.sleep(0)
            Vehicles.removePart(car, p)
        end
    end
    Thread.sleep(0)
    if bare then return end
    local now = Vehicles.parts(car)
    for _, p in ipairs(own) do
        if not has(now, p) then
            Thread.sleep(0)
            Vehicles.addPart(car, p)
        end
    end
    Thread.sleep(0)
end

-- Keeps the books after a pick of `cat` turned `before` into `after`: what is
-- its, and which of the car's own parts it displaced. Another category whose
-- parts are all gone was replaced (a wrap over a livery): its pick goes.
local function note(cat, before, after)
    local set = mine[cat] or {}
    for _, p in ipairs(without(after, before)) do set[p] = true end
    for p in pairs(set) do
        if not has(after, p) then set[p] = nil end
    end
    mine[cat] = set
    touched[cat] = touched[cat] or {}
    for _, p in ipairs(without(before, after)) do
        if has(original, p) and not has(touched[cat], p) then
            table.insert(touched[cat], p)
        end
    end
    for other, parts in pairs(mine) do
        if other ~= cat and next(parts) then
            local left = false
            for p in pairs(parts) do
                if has(after, p) then left = true; break end
            end
            if not left then
                for _, p in ipairs(touched[other] or {}) do
                    if not has(after, p) and not has(touched[cat], p) then table.insert(touched[cat], p) end
                end
                mine[other], touched[other] = nil, nil
                for _, s in ipairs(menu) do
                    if s.cat == other then picks[s.id] = nil end
                end
            end
        end
    end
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

-- The player's cash and bank, read from the game here on the client.
local function readPurse()
    if not paid() then
        return nil
    end
    local ok, m = pcall(LocalPlayer.money)
    return ok and m or nil
end

-- Where a payment of TOTAL comes from: cash if it covers it, else the bank.
local function payer(p, total)
    if p.cash >= total then
        return "cash"
    elseif p.bank and p.bank >= total then
        return "bank"
    end
end

local function take(from, total)
    if from == "cash" then
        return pcall(LocalPlayer.addCash, -total)
    end
    return pcall(LocalPlayer.addBank, -total)
end

-- Changing a car is the server's to allow (CONFIG.approver, server.lua). Waits for its answer: true, or false and why.
local asking = 0
local answers = {}
local ASK_S = 5            -- under the 8 s after which a job counts as lost
local function approve(total, parts)
    asking = asking + 1
    local id = asking
    Net.toServer("modshop:approve", id, about.model, total, parts)
    local deadline = os.clock() + ASK_S
    while not answers[id] do
        if os.clock() > deadline then
            return false, "The server didn't answer."
        end
        Thread.sleep(100)
    end
    local a = answers[id]
    answers[id] = nil
    return a.ok, a.reason
end

Events.on("modshop:approved", function(_, id, ok, reason)
    if math.tointeger(id) then
        answers[id] = { ok = ok == true, reason = type(reason) == "string" and reason or nil }
    end
end)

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
        cash = purse and purse.cash or nil,
        cashText = purse and (purse.bank and ("Cash %s · Bank %s"):format(money(purse.cash), money(purse.bank))
            or ("Cash %s"):format(money(purse.cash))) or "",
        specs = specs,
        busy = busy,
        view = ShopCam.view(),
        said = said or "",
        bad = saidBad == true,
    })
end

-- Native-derived data is optional on different game builds.
local function readSpecs()
    -- Ratings show only where a server adds its own data: ShopRatings.of(model,
    -- parts) and BASE_VEHICLE_RATINGS. The shop comes without any.
    if ShopRatings then
        local read, on = pcall(Vehicles.parts, car)
        Thread.sleep(0)
        if not shown then return end
        if read then
            local worked, ratings = pcall(ShopRatings.of, about.model, on)
            if not worked then Log.warn("the mod shop's ratings: " .. tostring(ratings)) end
            specs.ratings = worked and ratings or nil
            -- What the changes are measured from: the car as it came in.
            specs.ratingsBefore = specs.ratingsBefore or specs.ratings
        end
    end
    Thread.sleep(0)
    if not shown then return end
    local ok, passengers = pcall(function() return VEHICLE.GetVehicleMaxNumberOfPassengers(car) end)
    if ok and type(passengers) == "number" and passengers >= 0 and passengers <= 64 then
        specs.seats = math.floor(passengers) + 1
    end
    Thread.sleep(0)
    if not shown then return end
    local fine, speed = pcall(function() return VEHICLE.GetVehicleEstimatedMaxSpeed(car) end)
    if fine and type(speed) == "number" and speed > 0 and speed < 200 then
        specs.speed = math.floor(speed * 3.6 + 0.5)
        specs.originalSpeed = specs.originalSpeed or specs.speed
    end
    Thread.sleep(0)
    if not shown then return end
    local engineOk, engine = pcall(function() return VEHICLE.GetVehicleEngineHealth(car) end)
    if engineOk and type(engine) == "number" and engine >= 0 and engine <= 1 then
        specs.engineHealth = math.floor(engine * 100 + 0.5)
    end
    Thread.sleep(0)
    if not shown then return end
    local bodyOk, body = pcall(function() return VEHICLE.GetVehicleBodyHealth(car) end)
    if bodyOk and type(body) == "number" and body >= 0 and body <= 1 then
        specs.bodyHealth = math.floor(body * 100 + 0.5)
    end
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
    mine, touched = {}, {}
    purse = nil
    specs = {}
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
    local sections, lists = {}, {}
    local variants = VEHICLE_PRESETS[about.model] or {}
    if #variants > 0 then
        local labels, engines = {}, {}
        for i, name in ipairs(variants) do
            labels[i] = kitLabel(name)
            local engine = kitEngine(about.model, name)
            engines[i] = engine and engine.label or ""
        end
        sections[#sections + 1] = {
            id = "builds", title = "Builds",
            slots = { { id = "fullkits", cat = "fullkits", label = "Full kits", kit = true,
                options = labels, engines = engines,
                priceText = paid() and money(CONFIG.kitPrice) or "Free" } },
        }
    end
    for _, section in ipairs(CONFIG.sections) do
        Thread.sleep(0)
        local slots = {}
        for _, s in ipairs(menu) do
            if s.section == section.id then
                -- Names only: a slot's parts cost the same, and the whole
                -- menu must fit in one message to the page.
                -- A palette's colours go once, for all palettes: `palette`
                -- is how many options come before them.
                local e = EXTRAS.cats[s.cat]
                local palette = e and e.palette and #s.options - #EXTRAS.colours or nil
                if palette and (palette < 1 or s.options[palette + 1].label ~= EXTRAS.colours[1][2]) then palette = nil end
                local options, tabs, tabAt, tabOf, swatches = {}, {}, {}, {}, nil
                for i = 1, palette or #s.options do
                    local o = s.options[i]
                    options[i] = o.label
                    if o.tab and o.tab ~= "" and not tabAt[o.tab] then
                        tabs[#tabs + 1] = o.tab
                        tabAt[o.tab] = #tabs
                    end
                    tabOf[i] = tabAt[o.tab] or 0
                    if o.swatch then
                        swatches = swatches or {}
                        swatches[tostring(i)] = o.swatch
                    end
                end
                lists[#lists + 1] = { id = s.id, options = options, palette = palette, tabs = #tabs > 0 and tabs or nil,
                    tabOf = #tabs > 0 and tabOf or nil, swatches = swatches }
                local price = priceOf(s.cat)
                local priceText = paid() and money(price) or "Free"
                local group = CONFIG.groups and CONFIG.groups[s.cat]
                slots[#slots + 1] = { id = s.id, cat = s.cat, label = s.label, options = {}, price = price, second = CONFIG.secondary[s.cat], priceText = priceText,
                    group = group and group[1], groupTitle = group and group[2], childLabel = group and group[3] }
            end
        end
        if #slots > 0 then
            sections[#sections + 1] = { id = section.id, title = section.title, slots = slots }
        end
    end

    -- Building the menu took a few frames: the player may have driven off.
    if driven() ~= v then
        return
    end
    pcall(VEHICLE.SetVehicleHandbrake, v, true)
    ShopCam.start(v)
    UI.open("ui/modshop.html")
    opened = true
    shown = true
    send("menu", {
        car = { label = about.label, brand = about.brand or "", kind = about.kind or "", known = MODS.models[about.model] ~= nil,
            ratings = BASE_VEHICLE_RATINGS and BASE_VEHICLE_RATINGS[about.model:lower()] or nil },
        sections = sections,
        colours = EXTRAS.colours,
        pay = paid() and "cash" or "free",  -- the page's word for a shop that charges
    })
    -- The options, in as few messages as fit: one holds 64 KiB at most.
    local batch, size = {}, 0
    for _, l in ipairs(lists) do
        local bytes = 200
        for _, o in ipairs(l.options) do bytes = bytes + #o + 24 end
        if size + bytes > 48000 and #batch > 0 then
            send("options", { slots = batch })
            Thread.sleep(0)
            batch, size = {}, 0
        end
        batch[#batch + 1] = l
        size = size + bytes
    end
    send("options", { slots = batch, last = true })
    UI.focus(true)
    work(function()
        purse = readPurse()
        Thread.sleep(0)
        learnSlots()
        if shown then checkSlots() end
        if shown then readSpecs() end
    end)
end

local opening = false
Events.on("modshop:open", function()
    if shown or opening then
        return
    end
    opening = true
    local ok, err = pcall(open)
    opening = false
    if not ok then
        Log.warn("opening the mod shop: " .. tostring(err))
        close(false)
        tell("The mod shop couldn't open. ugc.log says why.")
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

-- Presets are complete builds. Apply only on explicit confirmation, and
-- keep the resulting vehicle as the new baseline for subsequent part edits.
function asks.kit(data)
    local variants = VEHICLE_PRESETS[about.model] or {}
    local i = math.tointeger(data.option)
    local name = i and variants[i]
    if not name or busy or not shown then return end
    if next(picks) then return say("Apply or revert pending modifications first.", true) end
    work(function()
        if not shown then return end
        local price = paid() and CONFIG.kitPrice or 0
        local from
        if price > 0 then
            purse = readPurse()
            Thread.sleep(0)
            if not shown then return end
            if not purse then
                return say("Your money can't be read in this game.", true)
            end
            from = payer(purse, price)
            if not from then
                return say(("Not enough money: %s needed."):format(money(price)), true)
            end
        end
        local allowed, why = approve(price, { "Full kit: " .. kitLabel(name) })
        if not shown then return end
        if not allowed then
            return say(why or "The server refused this change.", true)
        end
        local before = Vehicles.parts(car)
        Thread.sleep(0)
        if not shown then return end
        local hash = Hash.joaat(about.model .. "_" .. name)
        if hash >= 0x80000000 then hash = hash - 0x100000000 end
        _UNNAMED.ApplyVehiclePresetByHash(car, hash)
        Thread.sleep(0)
        local ok, after = pcall(Vehicles.parts, car)
        if not ok then
            close(true)
            return tell("Preset requested. Reopen the shop to read its parts.")
        end
        local engine = kitEngine(about.model, name)
        local engineFailed = false
        if engine and not has(after, engine.part) then
            local fitted, accepted = pcall(Vehicles.addPart, car, engine.part)
            Thread.sleep(0)
            local read, updated = pcall(Vehicles.parts, car)
            if not read then
                close(true)
                return tell("Kit requested. Reopen the shop to check the engine and parts.")
            end
            after = updated
            engineFailed = not has(after, engine.part)
            if engineFailed then
                Log.warn(("full kit engine %s: %s"):format(engine.label, tostring(fitted and accepted)))
            end
        end
        local changed = #before ~= #after
        for _, part in ipairs(after) do
            if not has(before, part) then changed = true; break end
        end
        original = after
        mine, touched = {}, {}
        if not changed then
            return say(engineFailed and "The game refused the kit's engine part." or "The game reported no part changes for this kit.", true)
        end
        if price > 0 then
            local ok, err = take(from, price)
            if not ok then
                Log.warn("taking the kit's price: " .. tostring(err))
                change(before)
                original = before
                return say("Payment failed. Previous parts restored.", true)
            end
            purse[from] = purse[from] - price
        end
        local purchased = { "Full kit: " .. kitLabel(name) }
        if engine and not engineFailed then purchased[#purchased + 1] = "Engine: " .. engine.label end
        Net.toServer("modshop:bought", about.model, price, purchased)
        if shown then
            learnSlots()
            if shown then checkSlots() end
            if shown then readSpecs() end
            specs.originalSpeed = specs.speed
            specs.ratingsBefore = specs.ratings
            if engineFailed then
                say("Full kit installed, but the game refused its engine part.", true)
            elseif engine then
                say("Full kit installed with " .. engine.label:lower() .. ".")
            else
                say("Full kit installed.")
            end
        end
    end)
end

function asks.pick(data)
    local s = slotById[data.slot]
    local i = math.tointeger(data.option)
    local o = s and i and s.options[i]
    if not o then
        return
    end
    work(function()
        if not shown then return end
        if misfits[s.id] and misfits[s.id][i] then return end
        local before = Vehicles.parts(car)
        Thread.sleep(0)
        if not shown then return end
        said = nil
        local result = "on"
        if o.came or o.none then
            undo(s.cat, o.none)
        else
            result = fit(o, s.cat)
        end
        if result == "same" then
            say(("%s changes nothing on this car."):format(o.label), true)
        elseif result == "refused" then
            misfits[s.id] = misfits[s.id] or {}
            misfits[s.id][i] = true
            rememberedMisfits[about.model] = rememberedMisfits[about.model] or {}
            rememberedMisfits[about.model][o.name] = true
            say(("%s doesn't fit this car."):format(o.label), true)
        else
            note(s.cat, before, Vehicles.parts(car))
            Thread.sleep(0)
            if o.came then mine[s.cat], touched[s.cat] = nil, nil end
            for _, other in ipairs(menu) do
                if other.cat == s.cat then picks[other.id] = nil end
            end
            picks[s.id] = i > 1 and i or nil
        end
        if shown then readSpecs() end
    end)
end

function asks.revert()
    work(function()
        if not shown then return end
        picks = {}
        mine, touched = {}, {}
        said = "Back as it was."
        saidBad = false
        change(original)
        if shown then readSpecs() end
    end)
end

function asks.buy()
    local list, total = basket()
    if #list == 0 or busy then
        return
    end
    work(function()
        if not shown then return end
        local names = {}
        for _, b in ipairs(list) do
            names[#names + 1] = ("%s: %s"):format(b.slot, b.label)
        end
        local from
        if paid() and total > 0 then
            purse = readPurse()
            Thread.sleep(0)
            if not shown then return end
            if not purse then
                return say("Your money can't be read in this game.", true)
            end
            from = payer(purse, total)
            if not from then
                return say(("Not enough money: %s needed."):format(money(total)), true)
            end
        end
        local allowed, why = approve(total, names)
        if not shown then return end
        if not allowed then
            return say(why or "The server refused this change.", true)
        end
        if from then
            local ok, err = take(from, total)
            if not ok then
                Log.warn("taking the price: " .. tostring(err))
                return say("The game refused the payment.", true)
            end
            purse[from] = purse[from] - total
            Thread.sleep(0)
        end
        Net.toServer("modshop:bought", about.model, total, names)
        local ok, now = pcall(Vehicles.parts, car)
        original = ok and now or original
        Thread.sleep(0)
        specs.originalSpeed = specs.speed
        specs.ratingsBefore = specs.ratings
        picks = {}
        mine, touched = {}, {}
        if not paid() then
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

function asks.focus(data)
    local s = slotById[data.slot]
    ShopCam.focus(s and s.cat or nil)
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
