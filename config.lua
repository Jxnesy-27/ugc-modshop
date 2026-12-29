-- What owners may want to change. Both sides and the page read it.
CONFIG = {
    -- The command that opens the shop, and a key for it (nil for none).
    command = "modshop",
    key = nil,
    -- true: only players granted command.modshop may open it.
    restricted = false,
    -- Writes the parts of the car you sit in to ugc.log, and what changed
    -- since the last time (partlog.lua). nil turns it off.
    partLogCommand = "modparts",
    -- "free": parts cost nothing and the shop says Apply (another resource
    -- can still charge on modshop:bought, on the server). "cash": players
    -- pay the categories' prices from their pocket.
    pay = "free",
    -- Fastest the car may move when the shop opens, metres a second.
    stillSpeed = 1.5,

    -- Which vehicles get the parts that aren't made for one model (catalogue
    -- shared and respray). Types are the vehicles resource's: sedan, coupe,
    -- muscle, sports, super, suv, pickup, van, utility, motorcycle, ...
    -- Bikes get only shared parts made for bikes (names with _bk) and the
    -- resprays in bikeResprays; every other vehicle gets the rest.
    bikeKinds = { motorcycle = true, bicycle = true, quad = true, mobility_scooter = true },
    bikeResprays = { respray_brake_caliper = true, respray_eng_exh_tips = true },
    -- Categories offered only to these types (a category not here: every car).
    onlyFor = {
        plaque = { sedan = true, coupe = true, muscle = true },  -- lowrider plaques
        respray_ext_bedliner = { pickup = true, utility = true },
    },

    -- Parts that aren't made for one model, offered only to models the game
    -- gives a matching mod slot (SLOTS in catalogue.lua, from the hash
    -- database's slotid_vmod_<model>_base_<slot>): a towbar only where there
    -- is a towing slot. Each slot name was tried against every model, so a
    -- model without it lacks it. A category not here, or a model without slot
    -- data, goes by the vehicle type rules above. Only towing is checked: it
    -- is the one category of shared parts that has a slot of its own in the
    -- data. Seats, steering, brake discs, rims, resprays and bike parts fit
    -- by slots the data doesn't name.
    slotFor = {
        towing = { "towing" },
    },

    -- The game itself lists what fits a car's slot (Vehicles.slotParts, on
    -- clients that have it). Its slots by name, and the category each fills.
    -- Slots not here are found from the catalogue's parts.
    gameSlots = {
        bonnet = "bonnet", bumper_f = "bumper_f", bumper_r = "bumper_r", splitter = "splitter",
        diffuser = "diffuser", skirts = "skirts", skirt_splitter = "skirt_splitter", spoiler = "spoiler",
        roof = "roof", roof_attachments = "roof_attachments", wing_mirrors = "wing_mirrors",
        bullbars = "bullbar", skidplate = "skidplate", towing = "towing", truckbed_accessories = "truckbed",
        exhaust = "exhaust", intakes = "intake", engine = "engine", seats = "seats",
        lights_roof = "lights", aerial_mounts = "aerials",
        roof_accessories = "roof_accessories", roof_spoiler = "roof_spoiler",
        livery = "livery", body_kit = "styles",
    },
    -- What parts are made of: slots every vehicle may have, asked only of
    -- clients that can name parts. A list with no name in it isn't offered.
    materialSlots = {
        respray_ext_bonnet = "respray_ext_bonnet", respray_ext_spoiler_body = "respray_ext_spoiler",
        respray_ext_bumper_f = "respray_ext_bumper_f", respray_ext_bumper_r = "respray_ext_bumper_r",
        respray_ext_mirrors = "respray_ext_mirrors", respray_ext_roof = "respray_ext_roof",
        respray_ext_trim1 = "respray_ext_trim1", respray_ext_bedliner = "respray_ext_bedliner",
        respray_ext_diffuser = "respray_ext_diffuser", respray_ext_skirts = "respray_ext_skirts",
        respray_ext_skirt_splitter = "respray_ext_skirt_splitter", respray_ext_roof_scoop = "respray_ext_scoop",
        respray_eng_exh_tips = "respray_eng_exh_tips", respray_int_stitching = "respray_int_stitching",
        respray_wheel_brake_caliper = "respray_brake_caliper",
    },
    -- The game's own shop's, recorded there; some only by number. The same goes
    -- for them.
    numberedSlots = {
        stickers_windscreen_front = "decal_front", stickers_windscreen_rear = "decal_rear",
        [0x52B492A1] = "glow_front", [0xD0A6F538] = "glow_side", [0x15CEB2AA] = "glow_rear",
        sidesteps = "sidesteps", exhaust_vfx = "exhaust_flame", plate_base = "plate_mount", spare_wheels = "spare_wheels",
        [0x46268FEE] = "stripes", [0xDBA01671] = "headlights", light_tint_front = "headlight_tint",
    },
    -- A front window decal sits on a sunstrip: a clear one, unless the car has
    -- its own.
    sunstrip = { slot = 0x6AE72F96, clear = 0x4260A2CA },
    -- Categories shown as swatches, besides the materials.
    swatches = { headlights = true, exhaust_flame = true, glow_front = true, glow_side = true, glow_rear = true },
    -- What a swatch's name doesn't tell: about how these look, by part (bulbs).
    looks = {
        [0x3762CB7C] = "#d3a76b", [0xA08E90A2] = "#d08b4e", [0x4D158A02] = "#d0b18b", [0x59C886BD] = "#bdc8b0",
        [0x1492985C] = "#829fcb", [0xAA305136] = "#c0392f", [0x3DA870D0] = "#e0c63a",
    },
    -- A wrap covers these: a material other than paint on one shows only with
    -- the wrap off (seen in the game).
    underWrap = { "respray_ext_bonnet", "respray_ext_spoiler_body", "respray_ext_bumper_f", "respray_ext_bumper_r",
        "respray_ext_mirrors", "respray_ext_roof", "respray_ext_diffuser", "respray_ext_skirts", "respray_ext_skirt_splitter",
        "respray_ext_roof_scoop" },
    -- Categories shown together as one row: { the row, this one's name in it }.
    under = {
        bonnet = { "Hood", "Style" }, respray_ext_bonnet = { "Hood", "Material" }, catches = { "Hood", "Hood Catches" },
        spoiler = { "Spoiler", "Style" }, respray_ext_spoiler = { "Spoiler", "Material" },
        bumper_f = { "Front Bumper", "Style" }, respray_ext_bumper_f = { "Front Bumper", "Material" },
        bumper_r = { "Rear Bumper", "Style" }, respray_ext_bumper_r = { "Rear Bumper", "Material" },
        skirts = { "Side Skirts", "Style" }, respray_ext_skirts = { "Side Skirts", "Material" },
        skirt_splitter = { "Skirt Splitters", "Style" }, respray_ext_skirt_splitter = { "Skirt Splitters", "Material" },
        diffuser = { "Diffuser", "Style" }, respray_ext_diffuser = { "Diffuser", "Material" },
        scoop = { "Scoop", "Style" }, respray_ext_scoop = { "Scoop", "Material" },
        roof = { "Roof", "Style" }, respray_ext_roof = { "Roof", "Material" }, roof_attachments = { "Roof", "Attachments" },
        wing_mirrors = { "Mirrors", "Style" }, respray_ext_mirrors = { "Mirrors", "Material" },
        truckbed = { "Truck Bed", "Style" }, respray_ext_bedliner = { "Truck Bed", "Liner" },
        decal_front = { "Decals", "Front Window" }, decal_rear = { "Decals", "Rear Window" }, stripes = { "Decals", "Stripes" },
        plates = { "Plates", "Style" }, plate_mount = { "Plates", "Mount" },
        glow_front = { "Underglow", "Front" }, glow_side = { "Underglow", "Side" }, glow_rear = { "Underglow", "Back" },
        headlights = { "Lights", "Headlights" }, lights = { "Lights", "Roof Lights" },
        exhaust = { "Exhaust", "Style" }, respray_eng_exh_tips = { "Exhaust", "Tips" }, exhaust_flame = { "Exhaust", "Flame" },
    },
    -- Tried on every vehicle; the others where the catalogue gives the model
    -- the slot (SLOTS).
    everyCar = { "livery", "body_kit", "spoiler" },
    -- Categories that keep the catalogue's list: we know their names, and the
    -- game's are too long to browse without.
    ownLists = { "rims", "tyres", "rimsize" },
    -- What an option without a known name is called, before its number; else
    -- the category's name.
    unnamed = { styles = "Style", bonnet = "Hood", livery = "Livery", skirts = "Skirts", brakes = "Discs", steering = "Wheel", lights = "Lights", seats = "Seats" },
    -- A style changes paint, rims and interior at once, so taking it off puts
    -- the rest of the car back too.
    wholeCar = { styles = true },
    -- The livery list is the same for every car up to this one, and then the
    -- car's own (seen on two cars, 2026-12-28). Those are offered first.
    lastSharedLivery = 0xB2BEBA9D,
    -- The camera (camera.lua). Outside it circles the car: angles in degrees
    -- from the car's front (left is positive), distances in metres.
    camera = {
        yaw = 40.0, pitch = 12.0, distance = 6.0, height = 0.4, fov = 45.0,
        lowest = -5.0, highest = 70.0, nearest = 3.0, furthest = 12.0,
        drag = 0.25,   -- degrees a pixel dragged
        step = 0.6,    -- metres a turn of the wheel
        ease = 12.0,   -- how quickly it catches up: higher is snappier
        -- The driver's seat: from the player's position, metres ahead and up.
        seat = { forward = 0.12, up = 0.62, fov = 65.0, pitch = -8.0, lowest = -45.0, highest = 35.0, turn = 150.0 },
        -- Where it goes for a part: degrees to the car's left of ahead, degrees
        -- up, metres away; or "inside", the driver's seat. Others keep the
        -- place above.
        looks = {
            bonnet = { 0, 32, 4.6 }, catches = { 0, 32, 4.6 }, scoop = { 0, 32, 4.6 }, respray_ext_bonnet = { 0, 32, 4.6 }, respray_ext_scoop = { 0, 32, 4.6 },
            engine = { 0, 32, 4.6 }, intake = { 0, 32, 4.6 }, turbo = { 0, 32, 4.6 },
            bumper_f = { 25, 6, 4.8 }, splitter = { 25, 4, 4.8 }, bullbar = { 25, 6, 4.8 }, skidplate = { 25, 2, 4.8 },
            lights = { 25, 6, 4.8 }, headlights = { 12, 4, 4.4 }, windowtint = { 50, 14, 5.2 }, rimcolour = { 78, 2, 3.2 }, respray_ext_bumper_f = { 25, 6, 4.8 }, forks = { 60, 6, 3.8 }, mudguard_f = { 60, 6, 3.8 },
            spoiler = { 150, 16, 5.0 }, respray_ext_spoiler = { 150, 16, 5.0 }, respray_ext_diffuser = { 160, 2, 4.8 },
            bumper_r = { 155, 6, 4.8 }, diffuser = { 160, 2, 4.8 }, towing = { 155, 6, 4.8 },
            truckbed = { 155, 30, 5.4 }, wheeliebar = { 155, 4, 4.8 }, chute = { 155, 8, 4.8 }, exhaust = { 155, 4, 4.6 },
            respray_ext_bumper_r = { 155, 6, 4.8 }, respray_ext_bedliner = { 155, 30, 5.4 }, respray_eng_exh_tips = { 160, 4, 4.4 },
            plates = { 180, 6, 4.4 }, plate_mount = { 180, 6, 4.4 }, sidesteps = { 90, 4, 5.0 }, exhaust_flame = { 155, 4, 4.6 },
            spare_wheels = { 160, 16, 5.0 }, stripes = { 65, 14, 6.0 }, roof_accessories = { 50, 34, 5.4 }, roof_spoiler = { 150, 16, 5.0 }, plaque = { 180, 14, 4.6 }, mudguard_r = { 120, 6, 3.8 },
            respray_ext_skirts = { 90, 4, 5.0 }, respray_ext_skirt_splitter = { 90, 4, 5.0 },
            skirts = { 90, 4, 5.0 }, skirt_splitter = { 90, 4, 5.0 }, wing_mirrors = { 45, 10, 4.4 }, respray_ext_mirrors = { 45, 10, 4.4 },
            roof = { 50, 34, 5.4 }, roof_attachments = { 50, 34, 5.4 }, respray_ext_roof = { 50, 34, 5.4 }, aerials = { 130, 26, 5.4 },
            tyres = { 65, 3, 4.6 }, rims = { 65, 3, 4.6 }, rimsize = { 65, 3, 4.6 }, brakes = { 65, 3, 4.6 }, respray_brake_caliper = { 65, 3, 4.6 },
            livery = { 65, 14, 6.0 }, respray = { 65, 14, 6.0 },
            decal_front = { 0, 16, 4.6 }, decal_rear = { 180, 16, 4.6 },
            glow_front = { 25, 4, 5.4 }, glow_side = { 90, 4, 5.8 }, glow_rear = { 155, 4, 5.4 },
            steering = "inside", seats = "inside", cage = "inside", respray_int_stitching = "inside",
        },
    },

    -- The menu's sections, in order, and the categories in each.
    sections = {
        { id = "cosmetics", title = "Cosmetics", cats = { "livery", "decal_front", "decal_rear", "stripes", "glow_front", "glow_side", "glow_rear", "plates", "plate_mount", "plaque" } },
        { id = "body", title = "Bodywork", cats = { "bonnet", "respray_ext_bonnet", "catches", "spoiler", "respray_ext_spoiler", "bumper_f", "respray_ext_bumper_f", "bumper_r", "respray_ext_bumper_r", "splitter", "skirts", "respray_ext_skirts", "skirt_splitter", "respray_ext_skirt_splitter", "diffuser", "respray_ext_diffuser", "scoop", "respray_ext_scoop", "roof", "respray_ext_roof", "roof_attachments", "roof_accessories", "roof_spoiler", "sidesteps", "wing_mirrors", "respray_ext_mirrors", "respray_ext_trim1", "headlights", "headlight_tint", "lights", "aerials", "bodykit", "bullbar", "skidplate", "towing", "truckbed", "respray_ext_bedliner", "wheeliebar", "chute", "derby" } },
        { id = "engine", title = "Performance", cats = { "engine", "intake", "turbo", "transmission", "nitrous", "exhaust", "respray_eng_exh_tips", "exhaust_flame", "brakes" } },
        { id = "wheels", title = "Wheels", cats = { "tyres", "rims", "rimsize", "respray_brake_caliper", "spare_wheels" } },
        { id = "stance", title = "Stance", cats = {} },
        { id = "interior", title = "Interior", cats = { "steering", "seats", "cage", "respray_int_stitching" } },
        { id = "bike", title = "Bike parts", cats = { "handlebars", "forks", "fairing", "mudguard_f", "mudguard_r", "sissybar", "windshield", "tank", "sprocket", "extras" } },
        { id = "styles", title = "Styles", cats = { "styles" } },
    },
    -- Categories with several lists (rims come by style): one row in the menu
    -- with this name, and the lists as tabs under it.
    groups = { rims = "Rim Style", headlights = "Headlights" },
    -- Lists that change how another looks, not rows of their own: the group they
    -- belong to, and what the menu calls them. Up and down go through them.
    variants = {
        painttype = { "Respray", "Paint type" }, headlight_tint = { "Headlights", "Front tint" }, rimlayout = { "Rim Colors", "Rim layouts" },
    },
    -- The same, but picked first: the rows a group opens to.
    finishes = { rimstyle = "Rim Colors" },
    -- What goes on along with a pick, its first unless the player chose: the game
    -- shows a rim's colour only with a style and a layout.
    along = { headlights = { "headlight_tint" }, rimcolour = { "rimstyle", "rimlayout" } },

    -- Parts go by what the game's own mechanics call them, asked while the shop
    -- opens (Vehicles.partNames); the names below and in the catalogue are for
    -- clients that can't. How long to wait for the game to load them:
    namesWait = 3000,
    -- Parts the game has no name for, in a list where it names others (a car's
    -- factory bumpers; no shop of the game's has them): "last" offers them
    -- numbered after the named, "hide" leaves them out.
    nameless = "last",
    -- Categories where they are always left out: a car lists 1,700 liveries,
    -- about 560 of them sold.
    soldOnly = { livery = true, decal_front = true, decal_rear = true, glow_front = true, glow_side = true, glow_rear = true,
        headlights = true, headlight_tint = true },

    -- { what the menu calls it, price of each part, whether the car may have
    -- none }. A category missing here isn't offered.
    categories = {
        bonnet = { "Hood", 900 }, catches = { "Hood Catches", 150, true },
        bumper_f = { "Front Bumper", 1000 }, bumper_r = { "Rear Bumper", 900 },
        splitter = { "Splitter", 700, true }, diffuser = { "Diffuser", 700, true },
        skirts = { "Side Skirts", 600, true }, spoiler = { "Spoiler", 1200, true },
        scoop = { "Scoop", 600, true }, roof = { "Roof", 500, true }, bodykit = { "Body Kit", 2500, true },
        bullbar = { "Bull Bar", 700, true }, skidplate = { "Skid Plate", 400, true },
        towing = { "Towing", 300, true }, truckbed = { "Truck Bed", 600, true },
        wheeliebar = { "Wheelie Bar", 600, true }, chute = { "Drag Chute", 800, true },
        derby = { "Derby Armor", 900, true },
        -- Only from the game's own lists (gameSlots).
        skirt_splitter = { "Skirt Splitters", 400, true }, roof_attachments = { "Roof Attachments", 400, true },
        wing_mirrors = { "Mirrors", 250 }, styles = { "Styles", 2500 }, livery = { "Curated Wraps", 800, true },
        respray = { "Respray", 475 }, painttype = { "Paint Type", 0 },
        decal_front = { "Front Window Decal", 150, true }, decal_rear = { "Rear Window Decal", 150, true },
        glow_front = { "Front Underglow", 400, true }, glow_side = { "Side Underglow", 400, true }, glow_rear = { "Back Underglow", 400, true },
        rims = { "Rim Style", 1800 }, tyres = { "Tire Style", 700 }, rimsize = { "Rim Size", 500 },
        intake = { "Induction", 900, true }, exhaust = { "Exhaust", 800 }, brakes = { "Brake Discs", 1000 },
        turbo = { "Turbo", 5000, true }, transmission = { "Transmission", 4000 }, engine = { "Full Engine", 6000 },
        nitrous = { "Boost", 3000, true },
        seats = { "Seats", 800 }, steering = { "Steering Wheel", 400 }, cage = { "Roll Cage", 1200, true },
        respray_ext_bonnet = { "Hood Material", 300 }, respray_ext_bumper_f = { "Front Bumper Material", 300 },
        respray_ext_spoiler = { "Spoiler Material", 300 }, respray_ext_skirts = { "Side Skirt Material", 300 },
        respray_ext_skirt_splitter = { "Skirt Splitter Material", 300 }, respray_ext_diffuser = { "Diffuser Material", 300 },
        respray_ext_scoop = { "Scoop Material", 300 },
        respray_ext_bumper_r = { "Rear Bumper Material", 300 }, respray_ext_mirrors = { "Mirror Material", 250 },
        respray_ext_roof = { "Roof Material", 400 }, respray_ext_trim1 = { "Trim", 250 },
        respray_ext_bedliner = { "Bed Liner", 300 }, respray_brake_caliper = { "Calipers", 300 },
        respray_eng_exh_tips = { "Exhaust Tips", 200 }, respray_int_stitching = { "Stitching", 200 },
        lights = { "Roof Lights", 500, true }, headlights = { "Headlights", 90 }, headlight_tint = { "Headlight Tint", 0 },
        windowtint = { "Windows", 150 }, rimcolour = { "Rim Colors", 175 }, rimstyle = { "Rim Color Style", 0 }, rimlayout = { "Rim Layout", 0 }, aerials = { "Aerials", 150, true },
        plaque = { "Plaque", 350, true }, plates = { "Plates", 150, true },
        sidesteps = { "Side Steps", 500, true }, exhaust_flame = { "Exhaust Flame", 600, true }, plate_mount = { "Plate Mount", 150, true },
        spare_wheels = { "Spare Wheels", 400, true }, stripes = { "Stripes", 400, true },
        roof_accessories = { "Roof Accessories", 400, true }, roof_spoiler = { "Roof Spoiler", 700, true },
        handlebars = { "Handlebars", 400 }, forks = { "Forks", 600 }, fairing = { "Fairing", 700, true },
        mudguard_f = { "Front Fender", 250, true }, mudguard_r = { "Rear Fender", 250, true },
        sissybar = { "Sissy Bar", 250, true }, windshield = { "Windshield", 300, true },
        tank = { "Fuel Tank", 500 }, sprocket = { "Sprocket", 300 }, extras = { "Rear Extras", 300, true },
    },

    -- Tyres: { the game's name, what the menu calls it }. Not in the hash
    -- database: found in the game with /modparts probe (N208).
    tyres = {
        { "tyre_car_001", "Standard" }, { "tyre_lowpro_001", "Low profile 1" }, { "tyre_lowpro_002", "Low profile 2" },
        { "tyre_race_001", "Race 1" }, { "tyre_race_002", "Race 2" }, { "tyre_track_001", "Track 1" },
        { "tyre_track_002", "Track 2" }, { "tyre_drift_001", "Drift 1" }, { "tyre_drift_002", "Drift 2" },
        { "tyre_drift_003", "Drift 3" }, { "tyre_drift_004", "Drift 4" }, { "tyre_drift_005", "Drift 5" },
        { "tyre_drag_001", "Drag 1" }, { "tyre_drag_002", "Drag 2" }, { "tyre_vdrag_002", "Vintage drag" },
        { "tyre_muscle_001", "Muscle 1" }, { "tyre_muscle_002", "Muscle 2" }, { "tyre_lowrider_001", "Lowrider 1" },
        { "tyre_lowrider_002", "Lowrider 2" }, { "tyre_vintage_001", "Vintage 1" }, { "tyre_vintage_002", "Vintage 2" },
        { "tyre_rally_001", "Rally 1" }, { "tyre_rally_002", "Rally 2" }, { "tyre_offroad_001", "Off-road 1" },
        { "tyre_offroad_002", "Off-road 2" }, { "tyre_mud_001", "Mud" }, { "tyre_monster_001", "Monster 1" },
        { "tyre_monster_002", "Monster 2" }, { "tyre_truck_001", "Truck" }, { "tyre_dump_001", "Dump truck" },
        { "tyre_tractor_001", "Tractor" }, { "tyre_motorbike_001", "Motorbike" },
    },
    -- Rim size steps the game has: cmn_statmod_rim_size_decrease_01 to _15
    -- and _increase_00 to _20 (found with /modparts probe).
    rimSizes = { smallest = 15, largest = 20 },

    -- Rim styles: { the catalogue's name, what the menu calls it }. Cars get
    -- `rims`, motorcycles `bikeRims`, quads `quadRims`.
    rims = {
        { "street", "Street" }, { "race", "Race" }, { "muscle", "Muscle" }, { "lowrider", "Lowrider" },
        { "offroad", "Off-road" }, { "highend", "High end" }, { "donk", "Donk" }, { "hotrod", "Hot rod" },
        { "retro", "Retro" }, { "uni_10_alloy", "Alloy" }, { "uni_10_sports", "Sport" }, { "uni_10_suv", "SUV" },
        { "uni_00_classic", "Classic" }, { "uni_90_classic", "90s classic" }, { "uni_90_sports", "90s sport" },
        { "uni_70_classic", "70s classic" }, { "uni_80_classic", "80s classic" }, { "uni_80_wire", "Wire" },
        { "uni_steel", "Steel" }, { "industrial", "Industrial" },
    },
    bikeRims = {
        { "motorbike_sports", "Sport" }, { "motorbike_street", "Street" }, { "motorbike_custom", "Custom" },
        { "motorbike_offroad", "Off-road" }, { "motorbike_classic", "Classic" }, { "motorbike_scooter", "Scooter" },
    },
    quadRims = { { "quad", "Quad" } },

    -- The stance: how the wheels sit, a step at a time. Each is a part in a slot
    -- of the front wheels' and one of the rear's (joaat(slot .. "_front")), or on
    -- some vehicles one slot for all. Its steps' names end in one of `ways`, down
    -- and up, and a number; 0 is as the car was made.
    stance = {
        { id = "height", title = "Ride Height", slot = "suspension", part = "suspension", ways = { "lower", "raise" }, says = { "Lower", "Higher" }, price = 600, look = { 90, 4, 5.0 } },
        { id = "camber", title = "Camber", slot = "wheel_camber", part = "wheel_camber", says = { "Less", "More" }, price = 300 },
        { id = "spacing", title = "Wheel Spacing", slot = "wheel_spacing", part = "wheel_spacing", says = { "Narrower", "Wider" }, price = 300 },
        { id = "size", title = "Wheel Size", slot = 0x70CC453C, slotFront = 0x011A656D, slotRear = 0xF58F0E57, part = "wheel_size", says = { "Smaller", "Larger" }, price = 500, look = { 78, 2, 3.6 } },
        { id = "width", title = "Wheel Width", slot = "wheel_width", part = "wheel_width", says = { "Narrower", "Wider" }, price = 500 },
    },
    stanceSteps = 30,          -- the highest number tried
    -- Where the camera goes for the front and the rear wheels.
    stanceLooks = { front = { 18, 3, 4.4 }, rear = { 162, 3, 4.4 } },

    -- Max Out: the last part the game lists in each of these, which for the
    -- first is the best, or the one in `best`: it lists brake discs by name, a
    -- drum last. The rest of the car stays as it is.
    maxOut = {
        best = { brakes = "brakedisc_track_003" },
        performance = { "engine", "transmission", "brakes", "turbo" },
        looks = { "spoiler", "exhaust", "bumper_f", "bumper_r", "bonnet", "skirts" },
    },
}

for _, s in ipairs(CONFIG.stance) do
    for axle, what in pairs({ front = "Front ", rear = "Rear ", all = "" }) do
        local cat = ("stance_%s_%s"):format(s.id, axle)
        CONFIG.categories[cat] = { what .. s.title, s.price }
        CONFIG.camera.looks[cat] = s.look or CONFIG.stanceLooks[axle] or CONFIG.stanceLooks.front
    end
end
