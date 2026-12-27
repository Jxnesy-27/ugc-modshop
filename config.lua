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
    -- can still charge on modshop:bought, on the server). "money": players
    -- pay the categories' prices from the game's cash, or from their bank
    -- when the cash doesn't cover it, read and taken on their client.
    pay = "free",
    -- Full-kit price when pay is "money".
    kitPrice = 5000,
    -- A server resource that allows or refuses each change from its own
    -- records (its export modshopApprove: see server.lua). nil allows all.
    approver = nil,
    -- Optional engine parts fitted after a full-kit preset, by exact model
    -- and preset name. The Sanchez part is the Trainer's known two-stroke
    -- engine. These are workshop choices, not claims about factory presets.
    kitEngines = {
        sanchez = {
            char_billy_preset1 = { label = "Two-stroke engine", part = 0x56776C55 },
            csc_ej_billysgang_preset1 = { label = "Two-stroke engine", part = 0x56776C55 },
            csc_sam_billysgang_preset1 = { label = "Two-stroke engine", part = 0x56776C55 },
            unique_grassrivers_supermoto_preset1 = { label = "Two-stroke engine", part = 0x56776C55 },
        },
    },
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
        lights_front = { pickup = true, suv = true, utility = true, van = true },
        lights_roof = { pickup = true, suv = true, utility = true, van = true },
        lights_bed = { pickup = true },
        snorkel = { pickup = true, suv = true, utility = true },
        platemount_lr = { sedan = true, coupe = true, muscle = true },
    },
    -- Confirmed from the native shop: the Rebel has no steering wheel
    -- replacement and its towing choices are model-specific.
    blockedForModel = { rebel = { steering = true } },
    preferModelParts = { towing = true },
    -- Parts named for a style, only on the types that suit it.
    styleFor = {
        cmn_stwheel_offr = { pickup = true, suv = true, utility = true, van = true },
    },
    -- Tyre families (tabs) for some types only; a family not here fits any car.
    tyresFor = {
        ["All-terrain"] = { pickup = true, suv = true, utility = true, van = true }, Extreme = { pickup = true, suv = true, utility = true },
        Sand = { pickup = true, suv = true, utility = true }, Paddle = { pickup = true, suv = true, utility = true },
        Mud = { pickup = true, suv = true, utility = true }, Monster = { pickup = true, suv = true, utility = true },
        Truck = { utility = true, van = true }, Lowrider = { sedan = true, coupe = true, muscle = true },
    },
    -- Which set of engine stages each type gets; the rest get "cmn".
    engineFor = {
        pickup = "offroad", suv = "offroad", utility = "offroad", muscle = "muscle", super = "hiend", sports = "sport", coupe = "street", sedan = "street", compact = "street",
    },
    -- Every car comes with one of these, so once the shop is open the game is
    -- asked which slot each option goes in, and options for a slot the car has
    -- no part in are hidden. ugc.log says what was found ("slot check").
    slotChecked = { steering = true, seats = true, brakes = true },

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
    -- The camera (camera.lua). Outside it circles the car: angles in degrees
    -- from the car's front (left is positive), distances in metres.
    camera = {
        yaw = 48.0, pitch = 10.0, distance = 5.4, height = 0.4, fov = 43.0,
        lowest = -5.0, highest = 70.0, nearest = 3.0, furthest = 12.0,
        drag = 0.25,   -- degrees a pixel dragged
        step = 0.6,    -- metres a turn of the wheel
        ease = 12.0,   -- how quickly it catches up: higher is snappier
        -- The driver's seat: from the player's position, metres ahead and up.
        seat = { forward = 0.12, up = 0.62, fov = 65.0, pitch = -8.0, lowest = -45.0, highest = 35.0, turn = 150.0 },
    },

    -- The menu's sections, in order, and the categories in each.
    sections = {
        { id = "cosmetics", title = "Cosmetics", cats = { "paint", "painttype", "wraps", "wrapfill", "stripes", "liveries", "decal_f", "decal_r", "plates", "platemount" } },
        -- Bikes' own parts come first; other vehicles have none of them.
        { id = "body", title = "Bodywork", cats = { "handlebars", "handguards", "respray_chs_frame", "tank", "fairing", "windshield", "forks", "mudguard_f", "mudguard_r", "sissybar", "sprocket", "extras",
            "bodykit", "bonnet", "respray_ext_bonnet", "catches", "scoop", "bumper_f", "respray_ext_bumper_f", "bullbar", "splitter", "bumper_r", "respray_ext_bumper_r", "diffuser", "canards", "towing", "mirrors", "respray_ext_mirrors", "windows", "truckbed", "respray_ext_bedliner", "roof", "respray_ext_roof", "roofcolour", "respray_ext_trim1", "lights", "lights_front", "lights_roof", "lights_bed", "neon_f", "neon_s", "neon_r", "skirts", "sidesteps", "exhaust", "respray_eng_exh_tips", "snorkel", "aerials", "spoiler", "respray_ext_spoiler_body", "skidplate", "wheeliebar", "chute", "derby" } },
        { id = "performance", title = "Performance", cats = { "engine", "turbo", "intake", "transmission", "nitrous" } },
        { id = "wheels", title = "Wheels", cats = { "tyres", "sidewall", "rims", "rimsize", "rimcolour", "rimlayout", "rimfinish", "rimoem", "respray_brake_caliper", "brakes" } },
        { id = "interior", title = "Interior", cats = { "seats", "uphmat", "uphmatlayout", "uphcolour", "uphlayout", "respray_int_stitching", "inttrim", "steering", "cage", "plaque" } },
    },
    -- Parent component, menu label, child label. Only populated children
    -- appear; a component with a single option group opens directly.
    groups = {
        bonnet = { "hood", "Hood", "Style" },
        respray_ext_bonnet = { "hood", "Hood", "Material" },
        catches = { "hood", "Hood", "Hood catches" },
        scoop = { "hood", "Hood", "Scoops" },
        bumper_f = { "front_bumper", "Front bumper", "Style" },
        respray_ext_bumper_f = { "front_bumper", "Front bumper", "Material" },
        bullbar = { "front_bumper", "Front bumper", "Bull bars" },
        splitter = { "front_bumper", "Front bumper", "Splitter" },
        bumper_r = { "rear_bumper", "Rear bumper", "Style" },
        respray_ext_bumper_r = { "rear_bumper", "Rear bumper", "Material" },
        diffuser = { "rear_bumper", "Rear bumper", "Diffuser" },
        truckbed = { "rear_bed", "Rear bed", "Accessories" },
        respray_ext_bedliner = { "rear_bed", "Rear bed", "Material" },
        roof = { "roof", "Roof", "Accessories" },
        respray_ext_roof = { "roof", "Roof", "Material" },
        exhaust = { "exhaust", "Exhaust", "Style" },
        respray_eng_exh_tips = { "exhaust", "Exhaust", "Tips" },
        intake = { "induction", "Induction", "Intake" },
        turbo = { "induction", "Induction", "Turbo" },
        mudguard_f = { "mudguards", "Mudguards", "Front" },
        mudguard_r = { "mudguards", "Mudguards", "Rear" },
        canards = { "front_bumper", "Front bumper", "Canards" },
        mirrors = { "mirrors", "Mirrors", "Style" },
        respray_ext_mirrors = { "mirrors", "Mirrors", "Material" },
        roofcolour = { "roof", "Roof", "Colour" },
        lights = { "lights", "Lights", "Style" },
        lights_front = { "lights", "Lights", "Front lights" },
        lights_roof = { "lights", "Lights", "Roof lights" },
        lights_bed = { "lights", "Lights", "Bed lights" },
        neon_f = { "lights", "Lights", "Front underglow" },
        neon_s = { "lights", "Lights", "Side underglow" },
        neon_r = { "lights", "Lights", "Rear underglow" },
        spoiler = { "spoiler", "Spoiler", "Style" },
        respray_ext_spoiler_body = { "spoiler", "Spoiler", "Material" },
        wraps = { "wraps", "Wraps", "Patterns" },
        wrapfill = { "wraps", "Wraps", "Solid colours" },
        decal_f = { "decals", "Decals", "Front window" },
        decal_r = { "decals", "Decals", "Rear window" },
        rimcolour = { "rimcolours", "Rim colors", "Color" },
        rimfinish = { "rimcolours", "Rim colors", "Finish" },
        rimoem = { "rimcolours", "Rim colors", "Factory finish" },
    },
    -- A choice made on another category's page with the up and down arrows,
    -- as in the game: rim size on the rims' page, paint type on the paint's.
    secondary = {
        rims = "rimsize", paint = "painttype", plates = "platemount", rimcolour = "rimlayout",
        uphmat = "uphmatlayout", uphcolour = "uphlayout",
    },

    -- { what the menu calls it, price of each part, whether the car may have
    -- none }. A category missing here isn't offered.
    categories = {
        bonnet = { "Hood", 900 }, catches = { "Hood catches", 150, true },
        bumper_f = { "Front bumper", 1000 }, bumper_r = { "Rear bumper", 900 },
        splitter = { "Splitter", 700, true }, diffuser = { "Diffuser", 700, true },
        skirts = { "Side skirts", 600, true }, spoiler = { "Spoiler", 1200, true },
        scoop = { "Scoop", 600, true }, roof = { "Roof", 500, true }, bodykit = { "Body kit", 2500, true },
        bullbar = { "Bull bar", 700, true }, skidplate = { "Skid plate", 400, true },
        towing = { "Towing", 300, true }, truckbed = { "Truck bed", 600, true },
        wheeliebar = { "Wheelie bar", 600, true }, chute = { "Drag chute", 800, true },
        derby = { "Derby armour", 900, true },
        rims = { "Rims", 1800 }, tyres = { "Tire style", 700 }, rimsize = { "Rim size", 500 },
        intake = { "Intakes", 900, true }, exhaust = { "Exhaust", 800 }, brakes = { "Brake discs", 1000 },
        turbo = { "Turbo", 5000, true }, transmission = { "Transmission", 4000 }, engine = { "Full engine", 6000 },
        nitrous = { "Boost", 3000, true },
        seats = { "Seats", 800 }, steering = { "Steering wheel", 400 }, cage = { "Roll cage", 1200, true },
        respray_ext_bonnet = { "Hood material", 300 }, respray_ext_bumper_f = { "Front bumper material", 300 },
        respray_ext_bumper_r = { "Rear bumper material", 300 }, respray_ext_mirrors = { "Mirror material", 250 },
        respray_ext_roof = { "Roof material", 400 }, respray_ext_trim1 = { "Trim", 250 },
        respray_ext_bedliner = { "Bed liner", 300 }, respray_brake_caliper = { "Calipers", 300 },
        respray_eng_exh_tips = { "Exhaust tips", 200 }, respray_int_stitching = { "Stitching", 200 },
        lights = { "Lights", 500, true }, aerials = { "Aerials", 150, true },
        plaque = { "Plaque", 350, true }, plates = { "Plates", 55 },
        handlebars = { "Handlebars", 400 }, forks = { "Forks", 600 }, fairing = { "Fairing", 700, true },
        mudguard_f = { "Front mudguard", 250, true }, mudguard_r = { "Rear mudguard", 250, true },
        sissybar = { "Sissy bar", 250, true }, windshield = { "Windshield", 300, true },
        paint = { "Respray", 400 }, painttype = { "Paint type", 200 }, wraps = { "Wrap", 2600 }, wrapfill = { "Solid wrap", 1500 },
        stripes = { "Customizable liveries", 800 }, liveries = { "Curated liveries", 2700 },
        decal_f = { "Front window sticker", 100 }, decal_r = { "Rear window sticker", 100 }, platemount = { "Plate mount", 30 },
        windows = { "Windows", 300 }, canards = { "Canards", 400, true }, mirrors = { "Mirrors", 250 }, roofcolour = { "Roof colour", 400 },
        lights_front = { "Front lights", 400, true }, lights_roof = { "Roof lights", 500, true }, lights_bed = { "Bed lights", 500, true },
        neon_f = { "Front underglow", 600 }, neon_s = { "Side underglow", 600 }, neon_r = { "Rear underglow", 600 },
        sidesteps = { "Side steps", 400, true }, snorkel = { "Snorkel", 400, true }, respray_ext_spoiler_body = { "Spoiler material", 300 },
        sidewall = { "Tire stickers", 80 }, rimcolour = { "Rim color", 275 }, rimfinish = { "Rim finish", 150 }, rimlayout = { "Rim layout", 150 }, rimoem = { "Factory rim finish", 275 },
        uphmat = { "Upholstery material", 425 }, uphmatlayout = { "Material layout", 100 }, uphcolour = { "Upholstery color", 125 }, uphlayout = { "Upholstery layout", 100 },
        inttrim = { "Trim", 300 }, handguards = { "Hand guards", 200, true }, respray_chs_frame = { "Frame finish", 400 },
        tank = { "Fuel tank", 500 }, sprocket = { "Sprocket", 300 }, extras = { "Rear extras", 300, true },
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
}
