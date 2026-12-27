"""Writes extras.lua: paints, rim colours, wraps, liveries, stickers, plates,
upholstery and the like, from NotHGM's gta6-hash-database (its December 2026
contribution of names read from the game's own item catalogue).

    python -I extras.py gta6-hash-database > extras.lua
"""
import colorsys
import pathlib
import re
import sys

db = pathlib.Path(sys.argv[1])
names = set()
for line in (db / "contributions" / "ram-extracted-names.tsv").read_text(encoding="utf-8").splitlines()[1:]:
    n = line.split("\t")[1].lower()
    if n.startswith("vehiclemod_"):
        names.add(n[11:])
for line in (db / "data" / "save" / "items.tsv").read_text(encoding="utf-8").splitlines()[1:]:
    c = line.split("\t")
    if c[1].startswith("vehiclemod_") and c[2] == "confirmed":
        names.add(c[1][11:])
for f in sorted((db / "data" / "community").glob("hashes_*.tsv")):
    for line in f.read_text(encoding="utf-8").splitlines()[1:]:
        _, found, sources = line.split("\t")
        if "game-files" in sources.split(","):
            names.update(n[11:] for n in found.split(",") if n.startswith("vehiclemod_"))
models = sorted((l.split("\t")[1] for l in (db / "data" / "game" / "vehicles.tsv").read_text(encoding="utf-8").splitlines()[1:]), key=len, reverse=True)

# What each colour looks like, near enough for a swatch: judged from the name,
# not read from the game.
HEX = dict(x.split(":") for x in """
admiral_blue:1c3a5e alpine_white:f2f3ef amber_orange:f08a12 anthracite_grey:34383c ash_grey:a9aca8 atomic_pink:ff3d9a azure_blue:1f7fe0
baby_blue:9cc9ec baby_pink:f4bccb beach_sand:d9c6a0 beechwood_brown:6b4a33 biston_brown:4a342a black:0c0c0d black_blue:0c1424 black_purple:180f22
black_red:220c0e black_steel:25282c blaze_red:d8261c blue:1c4fc0 blue_silver:8fa3b8 blush_pink_red:d9596b bold_blue:1746d1 borderline_pink:e889ad
breakfast_blue:5da9d6 bright_blue:1677ff bright_breakfast_blue:45b8f0 bright_green:27c93f bright_orange:ff7a10 bright_red:ee1c1c bright_sky_blue:4fc3ff
brilliant_blue:0f58d6 brilliant_silver:cfd3d6 brown:5a3a26 cabernet_red:5e1220 cadet_grey:8794a0 camel_beige:c19a6b canary_yellow:ffe11f candy_red:c10f22
carrot_orange:ee7c1b cashmere_grey:a39a8f castleton_green:0f5a3c cedar_brown:7a4630 chalk_grey:d6d5cf champagne:e4d3ae charm_pink:e68fac
chartreuse_green:a8e01c choco_brown:3f271b choco_orange:a4531f classic_gold:c59a3d cloud_grey:c3c7ca columbia_blue:9fcbe6 concrete_grey:8f918e
cotton_brown:8c7058 cream:f1e6c8 cream_gold:dcc588 crepe_pink:e7b3a8 crocodile_green:3d5a34 dark_beechwood:463022 dark_beige:a68f6b dark_blue:10264f
dark_brilliant_blue:0d3183 dark_champagne:b59f75 dark_green:10381f dark_ivory:d8cba4 dark_magenta:7a0f5c dark_pink:c23a78 dark_red:6d1015
dark_sea_green:3f7a68 dark_silver:7d8286 denim_blue:3f5f86 desert_brown:8a6844 desert_red:9c4632 desert_tan:c8a878 diamond_blue:6fa6d8
diamond_silver:dadfe3 dodger_blue:1e78e8 dolomite_grey:6a6c6c dusky_pink:b9808a eggplant_purple:3b1a3f electric_blue:0a6cff emerald_green:0f8a4f
faded_brown:8a725d fertility_green:6fae3d fire_orange:fb5a12 foliage_green:4c7a31 forest_green:1c4a2a formula_red:d6121a fossil_grey:85827a
french_blue:2f6fc2 frost_white:e9eff2 fuschia:d81f9a galaxy_blue:1a2a5a garnet_red:7c1626 gasoline_blue_green:0f5f6b gold_orange:e09a22
golden_brown:8f6220 golden_red:b5422a graceful_red:b62a32 granite_grey:5d6063 graphite_black:23252a gray_brown:6f655a green:1c8a3a gunmetal:41474d
harbor_blue:28587a harbor_grey:707a80 hickory_brown:5c4127 highland_green:33543c honey_beige:d9b981 honey_yellow:eab13a hot_pink:ff2f92
hunter_green:26482f ice_green:bfe6d6 iceberg_blue:b5d8e6 inca_silver:b8b5aa indigo:2c2384 ink_black:101218 iron_grey:4c4f52 ivory_beige:e9dfc2
jungle_green:1f6b45 lava_grey:4a4846 lava_red:b3200f lead_grey:5c6166 lemon_yellow:f7e73a light_brown:9a7450 light_deep_pink:ef6bab
light_garnet_red:a53243 light_olive_green:8d9a55 light_turquoise:7fdcd6 lightning_blue:2b9bff lime:b6f01e lime_green:6bdc22 london_grey:747b80
mahogany:571f1a mariner_blue:1c5f9c maroon:560f1c maui_blue_poly:0f93c4 medium_brown:6d4a30 medium_pink:e8709c met_blue:27509a midnight_blue:101d40
midnight_dark_blue:0a1228 midnight_silver:555b64 mist_blue:a9bccb mocha_brown:5b4033 moss_brown:58523a mustard_yellow:d2a21d nautical_blue:1d4a73
navy_blue:12224a night_brown:2b1e18 nightshade_blue:1b1f45 oat_beige:d8c8a6 off_white:eeebe1 off_white2:e5e0d2 olive_army_green:4d5330 olive_drab:5f6130
olive_green:6a7033 onyx_black:141416 orange:f27a1a orange_burst:ff6a1f oyster_beige:d6ccb8 pale_grey_pink:cdb9b9 paradise_pink:e63e74 parakeet_green:3fc64a
pastel_beige:e8dabd pear_green:c3d23a pearl_pink:efc6c9 pearl_river_grey:9aa0a2 persian_pink:f277b6 pistachio_green:a5c97e planet_blue:2c5fa8 plum_red:6b1c3c
plushy_pink:f59ac0 policecar_blue:16305f prussian_blue:0f2c4c pueblo_beige:c9a583 pure_black:050505 pure_violet:6a1fd0 pure_white:ffffff
purple_blue:3a2fa0 purple_met:5b2a86 quartz_grey:6e716f race_yellow:ffcf0a racing_green:0d3f28 raven_black:0f1013 red:c5161c resolution_blue:0f2f86
rhino_grey:686c70 rose_pink:f07a9e russian_violet:34175a rust_orange:b5541c sacramento_green:0c4030 sage_green:93a483 salmon_pink:f2917f saxony_blue:27628f
sea_foam_blue:93d6cf sea_green:2a8f6a sea_wash:b3d2c6 securicor_green:1d6a48 sepia_brown:5c4326 shadow_silver:8a8d90 silver:bcc0c3 slime_green:8be01f
smoke_grey:77797a space_blue:1a2f63 spinnaker_blue:1563b0 squash_orange:e88a2a steel_blue:4a7296 steel_grey:6d757b stone_silver:a7a69e storm_grey:5a636b
straw_beige:dcc791 sun_bleached_sand:dccdaa sunrise_orange:f6652e surf_blue:3aa0d0 tanker_blue:2c4a6a tanker_brown:5c4632 tanker_charcoal:333537
tanker_green:3c5a44 tanker_grey_white:cfd0ca tanker_pewter:83857f tanker_red_oxide:7a3527 tanker_sky_blue:86b4cf tawny_brown:8d5a2e taxi_yellow:f7b90c
tea_green:c4dcb0 thunder_beige:b8a88a torero_red:c91a24 torino_red:cf1a1a turquoise:22c3bd tuscany_yellow:e9bb3c ultra_blue:1531d8 umber_brown:55402c
uniform_green:4b5a3c util_bright_blue:2f74d0 util_green:3a6b45 vermillion_pink:ee4a5a very_dark_blue:0a1530 white:f7f7f5 wine_red:5a0f20 worn_blue:47648a
worn_brown:6e5640 worn_dark_brown:4a3a2c worn_dark_green:2f4634 worn_green:56734f worn_light_orange:d99a5a worn_orange:c4702e worn_red:9c3a34
worn_straw_beige:cbb98c yellow_bird:ffdb1a yellow_bronze:a8843a
""".split())


def hue(hexed):
    r, g, b = (int(hexed[i:i + 2], 16) / 255 for i in (0, 2, 4))
    h, l, s = colorsys.rgb_to_hls(r, g, b)
    h, spread = h * 360, max(r, g, b) - min(r, g, b)
    if l < 0.09:
        return "Black"
    if spread < 0.09:
        return "White" if l > 0.86 else "Gray"
    if h < 14 or h >= 345:
        return "Pink" if l > 0.6 else "Brown" if s < 0.3 else "Red"
    if h < 48:
        if h > 36 and s > 0.6 and l > 0.4:
            return "Yellow"
        return "White" if l > 0.84 else "Beige" if l > 0.6 and s < 0.75 else "Orange" if s > 0.68 and l > 0.38 else "Brown"
    if h < 70:
        return "White" if l > 0.84 else "Yellow" if s > 0.6 and l > 0.4 else "Green"
    return "Green" if h < 172 else "Blue" if h < 252 else "Purple" if h < 300 else "Pink"


FAMILIES = ["Black", "Gray", "White", "Red", "Orange", "Yellow", "Green", "Blue", "Purple", "Pink", "Brown", "Beige"]


def label(text):
    text = re.sub(r"_0*(\d+)$", r" \1", text).replace("_", " ").strip()
    text = re.sub(r"\bhr\b|\bhrmu\b", "hot rod", text)
    text = re.sub(r"([a-z]{3,})(\d+)", r"\1 \2", text)
    text = re.sub(r"\s+0*(\d+)", r" \1", text)
    return text[:1].upper() + text[1:]


def under(prefix):
    return sorted(n[len(prefix):] for n in names if n.startswith(prefix))


wheel = {c[7:] for c in under("cmn_mf_wheel_") if c.startswith("colway_")}
colours = sorted((c for c in under("cmn_mf_premix_") if c in wheel), key=lambda c: (FAMILIES.index(hue(HEX.get(c, "808080"))), c))
missing = [c for c in colours if c not in HEX]
if missing:
    print("no swatch for", missing, file=sys.stderr)

cats = {}       # cat -> { prefix, palette, items: [(name, label, tab)] }


def cat(key, prefix, items=(), palette=False):
    cats[key] = (prefix, palette, list(items))


have = lambda full: full in names

cat("paint", "cmn_mf_premix_", palette=True)
TYPES = [("gloss", "Gloss"), ("metallic", "Metallic"), ("matte_solid", "Matte"), ("satin_solid", "Satin"),
         ("pearl", "Pearl"), ("metallic_premium", "Premium metallic"), ("satin_metallic", "Satin metallic"), ("matte_metallic", "Matte metallic"),
         ("gloss_smooth", "Smooth gloss"), ("metal_chrome", "Chrome"), ("metal_brushed", "Brushed metal"), ("metal_brushed_matte", "Matte brushed metal"),
         ("colorshift", "Colour shift"), ("glitter_small_flake", "Small flake"), ("glitter_medium_flake", "Medium flake"), ("glitter_large_flake", "Large flake"),
         ("colourshift_glitter_small", "Colour shift, small flake"), ("colourshift_glitter_medium", "Colour shift, medium flake"),
         ("colourshift_glitter_large", "Colour shift, large flake")] + [(f"x_pop_ior{i:02d}", f"Iridescent {i}") for i in range(1, 11)] + [
         ("raw", "Bare metal"), ("gloss_heavy_peel", "Peeling gloss")]
cat("painttype", "cmn_mf_premix_type_", [(t, l, "") for t, l in TYPES if have("cmn_mf_premix_type_" + t)])

WRAPS = {"abstract": "Abstract", "camo": "Camo", "fade": "Fades", "geometric": "Abstract", "graphic": "Graphic", "hotrod": "Hot rod", "hunt": "Hunting",
         "hunter": "Hunting", "lowrider": "Lowrider", "muscle": "Muscle", "offroad": "Off-road", "skin": "Animal", "street": "Street", "icevinyl": "Vinyl",
         "wrap": "Metal", "brand": "Brand", "vandal": "Damaged", "paintspray": "Damaged", "badwrap": "Damaged", "collabling": "Brand", "smokeflames": "Hot rod"}
wraps, fills = [], []
for n in under("cmm_livery"):
    m = re.search(r"lyr1_fill_(chrome|flip|gloss|matte|met)_(.+)$", n)
    if m:
        fills.append((n, label(m.group(2)), {"flip": "Colour shift", "met": "Metallic"}.get(m.group(1), m.group(1).title()), HEX.get(m.group(2))))
    elif "layer1_fill" not in n:
        t = n.strip("_")
        head = t.split("_")[0]
        tab = next((v for k, v in WRAPS.items() if re.sub(r"\d+$", "", head) == k or head == k), "Other")
        rest = t[len(head):].strip("_") if tab != "Other" and t != head and head not in ("wrap",) else t
        wraps.append((n, label(rest), tab, None))
cat("wraps", "cmm_livery", sorted(wraps, key=lambda w: (w[2] == "Other", w[2] == "Damaged", w[2], w[1])))
cat("wrapfill", "cmm_livery", sorted(fills, key=lambda w: (w[2], w[1])))

STICK = {"oem": "Makers", "jdm": "Import", "offroad": "Off-road", "donk": "Donk", "gang": "Gang", "lowrider": "Lowrider", "muscle": "Muscle", "race": "Race", "tuner": "Tuner", "kolt": "Biker"}


def sticker(n):
    m = re.match(r"(?:[fr]_)?([a-z0-9]+)_(.+)$", n)
    rest = re.sub(r"_(l|\d+x\d+)(?=_|$)", "", m.group(2))
    return (n, re.sub(r" 1$", "", label(rest)), STICK.get(m.group(1), "Other"))


stick = under("cmn_stickers_windscreen_")
order = lambda t: (t[2] == "Other", list(STICK.values()).index(t[2]) if t[2] != "Other" else 0, t[1])
cat("decal_f", "cmn_stickers_windscreen_", sorted((sticker(n) for n in stick if not n.startswith("r_")), key=order))
cat("decal_r", "cmn_stickers_windscreen_", sorted((sticker(n) for n in stick if not n.startswith("f_")), key=order))

PLATE = {"leostatecollege": ("School", "Leonida State College"), "vcuni": ("School", "Vice City University"), "novakburgess": ("School", "Novak Burgess"),
         "copperheads": ("Sport", "Copperheads"), "jackals": ("Sport", "Jackals"), "golf": ("Sport", "Golf"), "dive": ("Sport", "Diving"), "cyclist": ("Sport", "Cyclist"),
         "gellhornracing": ("Sport", "Gellhorn Racing"), "griffenshooting": ("Sport", "Griffen Shooting"), "rod": ("Sport", "Rod"), "narcos": ("Sport", "Narcos"),
         "marlin": ("Wildlife", "Marlin"), "beaches": ("Wildlife", "Beaches"), "bends": ("Sport", "Bends"), "flamingos": ("Wildlife", "Flamingos"), "gator": ("Wildlife", "Gator"),
         "makenzi": ("School", "Makenzi"), "poach": ("Wildlife", "Poaching"), "pollenated": ("Wildlife", "Pollinated"), "protectmarine": ("Wildlife", "Protect marine life"),
         "swamp": ("Wildlife", "Swamp"), "marinecorps": ("Military", "Marine Corps"), "usnavy": ("Military", "Navy"), "navyorca": ("Military", "Navy Orca"),
         "usairforce": ("Military", "Air Force"), "usarmy": ("Military", "Army"), "usmarauders": ("Military", "Marauders"), "usspacecorps": ("Military", "Space Corps")}


def plate(n):
    m = re.match(r"(leo|glo)_(modern|classic)_0*(\d+)$", n)
    if m:
        return (n, f"{'Leonida' if m[1] == 'leo' else 'Gloriana'} {m[2]} {m[3]}", "Standard")
    m = re.match(r"sp_([a-z]+)_0*(\d+)$", n)
    if m:
        tab, text = PLATE.get(m[1], ("Other", label(m[1])))
        more = have_more(n)
        return (n, text + (f" {m[2]}" if more else ""), tab)
    m = re.match(r"le_(\w+)$", n)
    return (n, label(m[1]) + " police", "Police") if m else None


have_more = lambda n: f"front_rear_lplate_{n[:-2]}02" in names or f"lplate_motorbike_{n[:-2]}02" in names
TABS = ["Standard", "School", "Sport", "Wildlife", "Military", "Police", "Other"]
pkey = lambda t: (TABS.index(t[2]), t[1].startswith("Gloriana"), "classic" in t[1], t[1])
cat("plates", "front_rear_lplate_", sorted(filter(None, map(plate, under("front_rear_lplate_"))), key=pkey))
cat("plates_bike", "lplate_motorbike_", sorted(filter(None, map(plate, under("lplate_motorbike_"))), key=pkey))
cat("platemount", "", [(n, l, "") for n, l in [("lplate_mount01", "Basic mount"), ("lplate_frame01", "Frame")] if have(n)])
cat("platemount_lr", "cmn_lplate_frame_lr_", [(n, "Lowrider frame " + str(int(n)), "") for n in under("cmn_lplate_frame_lr_")])
cat("platemount_bike", "lplate_motorbike_", [(n, l, "") for n, l in [("mount01", "Basic mount"), ("frame01", "Frame")] if have("lplate_motorbike_" + n)])

cat("windows", "mf_window_", [(n, l, t) for n, l, t in
    [("tint_" + a, b, "Smoke") for a, b in [("light_smoke_20_20", "Light smoke"), ("deep_smoke_40_40", "Deep smoke"), ("dark_smoke_50_50", "Dark smoke"),
     ("very_dark_smoke_60_60", "Very dark smoke"), ("limo_70_70", "Limo"), ("murdered_out_70_90", "Blacked out")]]
    + [("mid_smoke_30_30", "Medium smoke", "Smoke")]
    + [("tint_privacy_glass_" + x, "Privacy glass " + x.replace("_", "/"), "Privacy") for x in ("10_40", "20_50", "20_70", "40_70", "50_70")]
    + [("tint_color_" + x, x.title(), "Colour") for x in ("blue", "cyan", "green", "orange", "pink", "purple", "red", "yellow")] if have("mf_window_" + n)])

cat("rimcolour", "cmn_mf_wheel_colway_", palette=True)
cat("rimfinish", "cmn_mf_wheel_paint_type_", [(n, l, "") for n, l in [("gloss", "Gloss"), ("matte_solid", "Matte solid"), ("satin_solid", "Satin solid"), ("metallic", "Metallic"),
    ("satin_metallic", "Satin metallic"), ("matte_metallic", "Matte metallic"), ("anodized", "Anodized")]])
cat("rimlayout", "cmn_mf_wheel_layout_", [(n, l, "") for n, l in [("00_basic_colour", "Basic"), ("01_full_colour", "Colour fill"), ("02_colour_chrome_lip", "Chrome lip"),
    ("03_colour_gold_lip", "Gold lip"), ("04_lip_bl_face", "Coloured lip, black face"), ("05_face_bl_lip", "Coloured face, black lip"),
    ("06_accentline_bl_face", "Accent line, black face"), ("07_full_body_colour", "Match body colour")]])
OEM = {"ano": "Anodized", "anopol": "Polished anodized", "gls": "Gloss", "mat": "Matte"}
cat("rimoem", "cmn_mf_wheel_color_oem_", [(n, label("_".join(OEM.get(w, w) for w in n.split("_"))), "") for n in under("cmn_mf_wheel_color_oem_")])

MAT = {"90s1": "90s 1", "90s2": "90s 2", "htooth": "houndstooth", "sessant": "Sessanta", "snowlep": "snow leopard", "crocskin": "crocodile", "hunter": "hunter camo"}
mats = []
for n in under("cmn_mf_int_material_shop_"):
    head, _, rest = n.partition("_")
    if head in ("cloth", "leather", "suede", "velvet"):
        text = " ".join(MAT.get(w, w) for w in rest.split("_")) if rest else "plain"
        mats.append((n, label(re.sub(r"(\D)(\d)$", r"\1 \2", head + " " + text)), head.title()))
cat("uphmat", "cmn_mf_int_material_shop_", mats)
cat("uphmatlayout", "cmn_mf_int_layout_full_mat_fill_shop_", [("01", "Layout 1", ""), ("02", "Layout 2", ""), ("04", "Layout 3", "")])
cat("uphcolour", "cmn_mf_int_colourway_", palette=True)
cat("uphlayout", "cmn_mf_int_full_layout_", [("solid_1", "Solid", ""), ("sport_1", "Sport", ""), ("twotone_1", "Two-tone 1", ""), ("twotone_2", "Two-tone 2", "")])
cat("inttrim", "cmn_mf_int_layout_trim_", [("plastic_plastic_1", "Plastic", ""), ("chrome_plastic_1", "Chrome and plastic", ""), ("chrome_mahogany_1", "Chrome and mahogany", ""),
    ("carbon_plastic_1", "Carbon and plastic", "")])
cat("respray_int_stitching", "cmn_respray_int_stitching_colour_", palette=True)

# Panel materials: metal, carbon, plastic and paint.
METAL = {"gold_brs": "brushed gold", "gold_trn": "worn gold", "rosegold": "rose gold"}


def material(n):
    tab = "Carbon" if "carbon" in n else "Plastic" if "plastic" in n else "Paint" if "paint" in n else "Metal" if "metal" in n else "Other"
    if tab == "Carbon":
        text = "carbon " + ("forged " if "forge" in n else "plain weave " if "plain" in n else "") + ("light " if "_l_" in n + "_" else "") + \
            ("matte" if n.endswith(("dry", "matte")) else "gloss")
    else:
        text = n
        for a, b in METAL.items():
            text = text.replace(a, b)
        text = re.sub(r"^(metal|painted)_(?=.)", "", text)
        text = re.sub(r"^paint_?(\d)$", r"body colour \1", text)
    return (n, label(text), tab)


MTAB = ["Paint", "Metal", "Carbon", "Plastic", "Other"]
for panel in ("ext_bonnet", "ext_bumper_f", "ext_bumper_r", "ext_mirrors", "ext_trim1", "ext_spoiler_body", "ext_bedliner", "brake_caliper", "eng_exh_tips", "chs_frame"):
    cat("respray_" + panel, f"cmn_respray_{panel}_", sorted(map(material, under(f"cmn_respray_{panel}_")), key=lambda t: (MTAB.index(t[2]), t[1])))
cat("respray_ext_roof", "cmn_respray_ext_roof_", sorted((material(n) for n in under("cmn_respray_ext_roof_") if not n.startswith("colour_")), key=lambda t: (MTAB.index(t[2]), t[1])))
cat("roofcolour", "cmn_respray_ext_roof_colour_", palette=True)

# Tyres, by what they are for.
TYRE = [("offroad_allterrain", "All-terrain"), ("offroad_extreme", "Extreme"), ("offroad_sand", "Sand"), ("offroad_paddle", "Paddle"), ("car_rally", "Rally"),
        ("car_mud", "Mud"), ("car_monster", "Monster"), ("car_std", "Standard"), ("car_sport", "Sport"), ("car_race", "Race"), ("car_drift", "Drift"), ("car_drag", "Drag"),
        ("car_musc", "Muscle"), ("car_loride", "Lowrider"), ("car_vintage", "Vintage"), ("truck_std", "Truck"), ("industrial", "Truck"), ("tractor", "Truck"),
        ("quad_race", "Quad race"), ("quad_extreme_staggered", "Quad extreme"), ("quad_paddle", "Quad paddle"), ("motorbike_american", "Cruiser"),
        ("motorbike_offroad_extreme", "Dirt bike"), ("motorbike_sport", "Sport bike"), ("motorbike_vintage", "Vintage bike"), ("bicycle", "Bicycle")]
tyres = []
for i, (p, tab) in enumerate(TYRE):
    for n in under("tyre_preset_"):
        if n.startswith(p + "_") and not n.endswith("noscale"):
            rest = n[len(p) + 1:]
            tyres.append((n, label(rest if tab != "Bicycle" else rest).replace("Nvspeed", "NVSpeed").replace("Bj ", "BJ "), tab))
cat("tyres", "tyre_preset_", tyres)

walls = []
for n in under("cmn_sidewall_sticker_"):
    m = re.match(r"(mc_)?(redline|whiteline|whitewall)_0*(\d+)$", n)
    bike = n.startswith(("mc_", "motorbike_"))
    if m:
        walls.append((n, f"{m[2].title()} {m[3]}", m[2].title(), bike))
    else:
        text = re.sub(r"^(car|large|offroad|truck|motorbike)_", "", n).replace("_spray", "").replace("_dump", "")
        text = re.sub(r"^(drag|muscle|offroad|race|rally|sport)_(.+)", r"\2 \1", text)
        text = re.sub(r"_0*(\d+)(?=_| |$)", lambda k: f" {k[1]}" if k[1] != "1" else "", text)
        walls.append((n, label(text), "Large lettering" if n.startswith("large_") else "Lettering", bike))
wkey = lambda t: (["Lettering", "Large lettering", "Whitewall", "Whiteline", "Redline"].index(t[2]), t[1])
cat("sidewall", "cmn_sidewall_sticker_", [t[:3] for t in sorted((w for w in walls if not w[3]), key=wkey)])
cat("sidewall_bike", "cmn_sidewall_sticker_", [t[:3] for t in sorted((w for w in walls if w[3]), key=wkey)])

for side, key in (("front", "neon_f"), ("side", "neon_s"), ("back", "neon_r")):
    cat(key, f"cmn_lightmod_neonlights_{side}_", [(n, n.title(), "") for n in under(f"cmn_lightmod_neonlights_{side}_")])
for style in ("cmn", "offroad", "street", "sport", "hiend", "muscle", "retro", "donk", "lowrider"):
    cat("engine_" + style, f"{style}_statmod_engine", [(n, f"Engine upgrade stage {n}", "") for n in under(f"{style}_statmod_engine") if n.isdigit()])

# A model's own liveries: lyr2 ones take colours (the game's customizable
# liveries), the rest are finished designs.
LIV = {"dualstripes": "Twin stripe", "dualstripesshade": "Twin stripe, shaded", "dualtrimstripes": "Twin stripe, trimmed", "widestripes": "Wide stripe", "sidestripes": "Side stripe",
       "middlestripes": "Centre stripe", "highendstripes": "High end stripes", "highend_stripes": "High end stripes", "highend": "High end", "offroad": "Off-road", "badpaint": "Bad paint",
       "mudclubracers": "Mud Club Racers", "streetracers": "Street Racers", "gellhornracers": "Gellhorn Racers", "gellhornraces": "Gellhorn Races", "gellhornrace": "Gellhorn Race",
       "gellhorn_racers": "Gellhorn Racers", "excon": "Ex-con", "cubanflag": "Cuban flag", "streetart": "Street art", "hrflames": "Hot rod flames", "rallycross": "Rallycross"}
by_model = {}
for n in sorted(names):
    m = next((x for x in models if n.startswith(x + "_livery_")), None)
    if not m:
        continue
    rest = n[len(m) + 8:]
    custom = rest.startswith("lyr2_")
    body = rest[5:] if custom else rest
    base = re.sub(r"\d*(_\d+)?$", "", body)
    text = LIV.get(base) or label(base)
    nums = [str(int(x)) for x in re.findall(r"\d+", body[len(base):])]
    if nums == ["1"] and custom and "_" not in body[len(base):]:
        nums = []
    tab = "Stripes" if "stripe" in base else "Designs" if custom else {"retro": "Factory", "basic": "Factory", "factory": "Factory", "badpaint": "Worn"}.get(re.sub(r"\d+$", "", base), "Designs")
    by_model.setdefault(m, {}).setdefault("stripes" if custom else "liveries", []).append((rest, (text + " " + "-".join(nums)).strip(), tab))

q = lambda s: '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'
out = sys.stdout
out.write("-- Written by extras.py from NotHGM's gta6-hash-database (MIT License,\n-- Copyright (c) 2026 NotHGM: LICENSE-gta6-hash-database). Don't edit by hand.\n")
out.write("-- A category's part is named prefix .. name. The swatches are guesses from\n-- the colours' names.\nEXTRAS = {\n    -- { name, label, tab, swatch }: the colours every palette category has\n    colours = {\n")
for c in colours:
    out.write(f"        {{ {q(c)}, {q(label(c))}, {q(hue(HEX.get(c, '808080')))}, {q(HEX.get(c, '808080'))} }},\n")
out.write("    },\n    -- { prefix, palette, { name, label, tab, swatch }... }\n    cats = {\n")
for key, (prefix, palette, items) in cats.items():
    out.write(f"        {key} = {{ prefix = {q(prefix)}, palette = {'true' if palette else 'false'}, items = {{\n")
    for it in items:
        out.write("            { " + ", ".join(q(x) for x in it if x is not None) + " },\n")
    out.write("        } },\n")
out.write("    },\n    -- model -> its liveries: { name after <model>_livery_, label, tab }\n    liveries = {\n")
for m in sorted(by_model):
    out.write(f"        [{q(m)}] = {{\n")
    for key in ("stripes", "liveries"):
        if key in by_model[m]:
            out.write(f"            {key} = {{ " + ", ".join("{ " + ", ".join(map(q, it)) + " }" for it in sorted(by_model[m][key], key=lambda t: (t[2] == "Worn", t[2] != "Stripes", t[2], [int(x) if x.isdigit() else x for x in re.split(r"(\d+)", t[1])]))) + " },\n")
    out.write("        },\n")
out.write("    },\n}\n")
print({k: len(v[2]) + (len(colours) if v[1] else 0) for k, v in cats.items()}, "colours", len(colours), "models", len(by_model), file=sys.stderr)
