"""Writes catalogue.lua from NotHGM's gta6-hash-database.

    git clone --depth 1 https://github.com/NotHGM/gta6-hash-database
    python -I catalogue.py gta6-hash-database > catalogue.lua

Only the database's own work is used, under its MIT licence
(LICENSE-gta6-hash-database): names whose source is `game-files`, and the
confirmed vehicle mod items of its save tables, with their in-game labels. Each part's number is the
joaat of `vehiclemod_<name>`, worked out by the client, so none are listed.
"""
import pathlib
import re
import sys

db = pathlib.Path(sys.argv[1])

names = set()
# model -> the vehicle mod slots the game's catalogue gives it:
# slotid_vmod_<model>_base_<slot>. Each known slot name was tried against
# every model, so a model without one has no such slot.
slots = {}
for f in sorted((db / "data" / "community").glob("hashes_*.tsv")):
    for line in f.read_text(encoding="utf-8").splitlines()[1:]:
        _, found, sources = line.split("\t")
        if "game-files" not in sources.split(","):
            continue
        for n in found.split(","):
            if n.startswith("vehiclemod_"):
                names.add(n[len("vehiclemod_"):])
            m = re.fullmatch(r"slotid_vmod_(.+?)_base_(.+)", n)
            if m:
                slots.setdefault(m.group(1), set()).add(m.group(2))

labels = {}
for line in (db / "data" / "save" / "items.tsv").read_text(encoding="utf-8").splitlines()[1:]:
    cells = line.split("\t")
    if cells[1].startswith("vehiclemod_") and cells[2] == "confirmed":
        names.add(cells[1][len("vehiclemod_"):])
        if cells[3]:
            labels[cells[1][len("vehiclemod_"):]] = cells[3]

# Names read from the game's own item catalogue (contributed December 2026).
for line in (db / "contributions" / "ram-extracted-names.tsv").read_text(encoding="utf-8").splitlines()[1:]:
    n = line.split("\t")[1].lower()
    if n.startswith("vehiclemod_"):
        names.add(n[len("vehiclemod_"):])

models = sorted(
    (line.split("\t")[1] for line in (db / "data" / "game" / "vehicles.tsv").read_text(encoding="utf-8").splitlines()[1:]),
    key=len,
    reverse=True,
)

# A model's part: the category of the first prefix that fits, in this order.
MODEL_PARTS = [
    # Liveries are in extras.lua; stickers and builds aren't parts of a model.
    ("livery", None), ("liver_", None), ("excon", None), ("probuild", None), ("stickers", None), ("pv_preset", None), ("mis_", None),
    ("bodywork_disable", None), ("brand_", None), ("cargo_", None), ("plate_position", None),
    ("bumf_canards", "canards"), ("skirt_split", "skirts"), ("sidestep", "sidesteps"), ("handguards", "handguards"), ("mirrors", "mirrors"),
    ("dmg_", None), ("lights_bon", "lights"), ("lights_roof", "lights"), ("whaletail", "spoiler"),
    ("boot_spoiler", "spoiler"), ("roof_spoiler", "spoiler"), ("bonnet", "bonnet"),
    ("bumf_derby", "derby"), ("frame_derby", "derby"), ("nplate_derby", "derby"), ("scoop_derby", "derby"),
    ("bumf", "bumper_f"), ("bumr", "bumper_r"), ("splitter", "splitter"), ("diffuser", "diffuser"),
    ("skirt", "skirts"), ("spoiler", "spoiler"), ("roof_scoop", "scoop"), ("scoop", "scoop"),
    ("roof_att", "roof"), ("roof_utilityrack", "roof"), ("roof_stock", "roof"), ("roof_vinyl", "roof"),
    ("sunshade", "roof"), ("aerial", "aerials"), ("exhaust", "exhaust"), ("intakes", "intake"),
    ("induction", "intake"), ("wheeliebar", "wheeliebar"), ("drag_chute", "chute"), ("bullbar", "bullbar"),
    ("skidplate", "skidplate"), ("sumpguard", "skidplate"), ("towbar", "towing"), ("towing", "towing"),
    ("tb_", "truckbed"), ("truckbed", "truckbed"), ("int_cage", "cage"), ("seat", "seats"),
    ("body_kit", "bodykit"), ("sprocket", "sprocket"), ("forks", "forks"), ("handlebars", "handlebars"),
    ("fairing", "fairing"), ("mudguard_f", "mudguard_f"), ("mudguard_r", "mudguard_r"), ("mudguard", "mudguard_r"),
    ("sissybar", "sissybar"), ("windshield", "windshield"), ("fuel_tank", "tank"), ("rear_extras", "extras"),
    ("headlightcase", "lights"),
]
# Parts for any car that has room for them; the game refuses the rest.
SHARED_PARTS = [
    ("cmn_stwheel", "steering"), ("cmn_seats", "seats"), ("cmn_bonnet_catch", "catches"),
    ("cmn_plaque", "plaque"), ("cmn_aerial", "aerials"), ("cmn_intake_bk", "intake"),
    ("cmn_towing", "towing"), ("towing", "towing"), ("brakedisc", "brakes"),
    ("cmn_statmod_induction_turbo", "turbo"), ("cmn_statmod_transmission", "transmission"),
    ("offroad_statmod_engine", "engine"), ("nitrous", "nitrous"), ("front_rear_lplate", "plates"),
    ("lplate_mount", "plates"), ("cmn_snorkel_offr", "snorkel"), ("cmn_lights_front", "lights_front"),
    ("cmn_lights_roof", "lights_roof"), ("cmn_lights_truckbed", "lights_bed"),
]
WORDS = {
    "histr": "Street", "offr": "Off-road", "mu": "Muscle", "hrmu": "Hot rod", "retro": "Retro",
    "lr": "Lowrider", "derby": "Derby", "mnt": "mounted", "sml": "small", "xsml": "extra small",
    "med": "medium", "lrg": "large", "xlrg": "extra large", "hiend": "High end", "hr": "Hot rod",
    "donk": "Donk", "street": "Street", "bk": "Bike", "sprtbk": "Sport bike", "offrbk": "Dirt bike",
    "allbk": "", "chopbk": "Chopper", "scootbk": "Scooter", "tourbk": "Tourer", "stndbk": "Standard",
    "quadbk": "Quad", "f": "front", "r": "rear", "x1": "x1", "x2": "x2", "x8": "x8", "att": "",
    "bumf": "front bumper", "bumr": "rear bumper", "tb": "truck bed", "acc": "accessory", "ext": "extension",
    "int": "", "cmn": "", "stwheel": "steering wheel", "uni": "universal", "dside": "driver", "pside": "passenger",
    "vstack": "velocity stacks", "hrmu_blower": "blower", "lplate": "plate", "leo": "Leonida", "canards": "canards", "foglights": "fog lights", "lightbar": "light bar", "spotlight": "spotlights", "alt": "alternate",
}

def label(name):
    if name in labels:
        return labels[name]
    words = [WORDS.get(t, t.replace("statmod", "").strip()) for t in name.split("_")]
    text = " ".join(w for w in words if w).replace("  ", " ").strip()
    return text[:1].upper() + text[1:]

def category(name, rules):
    """The category, and the rest of the name after the prefix that matched."""
    for prefix, cat in rules:
        if name.startswith(prefix):
            return cat or "skip", name[len(prefix):]
    return None, name

def short(name, rest):
    """What a part is called in its category's list: its family and number."""
    if name in labels:
        return labels[name]
    text = label(rest.strip("_")) if rest.strip("_") else ""
    return text if text and not text[0].isdigit() else ("Style " + text).strip()

rims, shared, by_model, respray, left = {}, [], {}, [], []
for name in sorted(names):
    m = re.fullmatch(r"rim_(.+)_(\d{2,3})", name)
    if m:
        rims.setdefault(m.group(1), []).append(int(m.group(2)))
        continue
    m = re.fullmatch(r"cmn_respray_(ext_trim1|ext_bumper_[fr]|eng_exh_tips|brake_caliper|(?:ext|int)_[a-z]+)_(.+)", name)
    if m:
        continue  # panel materials and paints: extras.lua
    cat, after = category(name, SHARED_PARTS)
    if cat:
        shared.append((cat, name, short(name, after)))
        continue
    model = next((x for x in models if name.startswith(x + "_")), None)
    if model:
        rest = name[len(model) + 1:]
        cat, after = category(rest, MODEL_PARTS)
        if cat and cat != "skip":
            by_model.setdefault(model, []).append((cat, rest, short(name, after)))
            continue
        if cat == "skip":
            continue
    left.append(name)

def q(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'

out = sys.stdout
out.write("-- Written by catalogue.py from NotHGM's gta6-hash-database (MIT License,\n")
out.write("-- Copyright (c) 2026 NotHGM: LICENSE-gta6-hash-database). Don't edit by hand.\n")
out.write("-- A part's name is vehiclemod_<name>; its number is the joaat of that.\n")
out.write("MODS = {\n    -- style -> the numbers of its rims: vehiclemod_rim_<style>_<NNN>\n    rims = {\n")
for style in sorted(rims):
    out.write(f"        [{q(style)}] = {{ {', '.join(map(str, sorted(rims[style])))} }},\n")
out.write("    },\n    -- { panel, name, label }: paints the database names\n    respray = {\n")
for panel, name, lab in respray:
    out.write(f"        {{ {q(panel)}, {q(name)}, {q(lab)} }},\n")
out.write("    },\n    -- { category, name, label } that may fit any car\n    shared = {\n")
for cat, name, lab in shared:
    out.write(f"        {{ {q(cat)}, {q(name)}, {q(lab)} }},\n")
out.write("    },\n    -- model -> { category, name after vehiclemod_<model>_, label }\n    models = {\n")
for model in sorted(by_model):
    out.write(f"        [{q(model)}] = {{\n")
    for cat, rest, lab in by_model[model]:
        out.write(f"            {{ {q(cat)}, {q(rest)}, {q(lab)} }},\n")
    out.write("        },\n")
out.write("    },\n}\n\n")
out.write("-- model -> its vehicle mod slots that the database names\n")
out.write("-- (slotid_vmod_<model>_base_<slot>); each slot name was tried on every model.\n")
out.write("SLOTS = {\n")
for model in sorted(slots):
    out.write(f"    [{q(model)}] = {{ {', '.join(q(x) for x in sorted(slots[model]))} }},\n")
out.write("}\n")
print(f"{len(names)} names, {len(left)} left out: {' '.join(left)}", file=sys.stderr)
