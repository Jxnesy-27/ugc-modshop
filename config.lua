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
    },

    -- The menu's sections, in order, and the categories in each.
    sections = {
        { id = "body", title = "Bodywork", cats = { "bonnet", "catches", "bumper_f", "bumper_r", "splitter", "diffuser", "skirts", "spoiler", "scoop", "roof", "bodykit", "bullbar", "skidplate", "towing", "truckbed", "wheeliebar", "chute", "derby" } },
        { id = "wheels", title = "Wheels", cats = { "rims", "tyres", "rimsize" } },
        { id = "engine", title = "Engine", cats = { "intake", "exhaust", "brakes", "turbo", "transmission", "engine", "nitrous" } },
        { id = "interior", title = "Interior", cats = { "seats", "steering", "cage" } },
        { id = "respray", title = "Respray", cats = { "respray_ext_bonnet", "respray_ext_bumper_f", "respray_ext_bumper_r", "respray_ext_mirrors", "respray_ext_roof", "respray_ext_trim1", "respray_ext_bedliner", "respray_brake_caliper", "respray_eng_exh_tips", "respray_int_stitching" } },
        { id = "extras", title = "Extras", cats = { "lights", "aerials", "plaque", "plates" } },
        { id = "bike", title = "Bike parts", cats = { "handlebars", "forks", "fairing", "mudguard_f", "mudguard_r", "sissybar", "windshield", "tank", "sprocket", "extras" } },
    },

    -- { what the menu calls it, price of each part, whether the car may have
    -- none }. A category missing here isn't offered.
    categories = {
        bonnet = { "Bonnet", 900 }, catches = { "Bonnet catches", 150, true },
        bumper_f = { "Front bumper", 1000 }, bumper_r = { "Rear bumper", 900 },
        splitter = { "Splitter", 700, true }, diffuser = { "Diffuser", 700, true },
        skirts = { "Side skirts", 600, true }, spoiler = { "Spoiler", 1200, true },
        scoop = { "Scoop", 600, true }, roof = { "Roof", 500, true }, bodykit = { "Body kit", 2500, true },
        bullbar = { "Bull bar", 700, true }, skidplate = { "Skid plate", 400, true },
        towing = { "Towing", 300, true }, truckbed = { "Truck bed", 600, true },
        wheeliebar = { "Wheelie bar", 600, true }, chute = { "Drag chute", 800, true },
        derby = { "Derby armour", 900, true },
        rims = { "Rims", 1800 }, tyres = { "Tyres", 700 }, rimsize = { "Rim size", 500 },
        intake = { "Intakes", 900, true }, exhaust = { "Exhaust", 800 }, brakes = { "Brake discs", 1000 },
        turbo = { "Turbo", 5000, true }, transmission = { "Transmission", 4000 }, engine = { "Engine", 6000 },
        nitrous = { "Nitrous", 3000, true },
        seats = { "Seats", 800 }, steering = { "Steering wheel", 400 }, cage = { "Roll cage", 1200, true },
        respray_ext_bonnet = { "Bonnet paint", 300 }, respray_ext_bumper_f = { "Front bumper paint", 300 },
        respray_ext_bumper_r = { "Rear bumper paint", 300 }, respray_ext_mirrors = { "Mirrors", 250 },
        respray_ext_roof = { "Roof paint", 400 }, respray_ext_trim1 = { "Trim", 250 },
        respray_ext_bedliner = { "Bed liner", 300 }, respray_brake_caliper = { "Brake calipers", 300 },
        respray_eng_exh_tips = { "Exhaust tips", 200 }, respray_int_stitching = { "Stitching", 200 },
        lights = { "Lights", 500, true }, aerials = { "Aerials", 150, true },
        plaque = { "Plaque", 350, true }, plates = { "Plates", 150, true },
        handlebars = { "Handlebars", 400 }, forks = { "Forks", 600 }, fairing = { "Fairing", 700, true },
        mudguard_f = { "Front mudguard", 250, true }, mudguard_r = { "Rear mudguard", 250, true },
        sissybar = { "Sissy bar", 250, true }, windshield = { "Windshield", 300, true },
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
