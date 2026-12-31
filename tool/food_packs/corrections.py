"""Corrections to errors in the published food tables.

`write_pack` calls `correct(pack_id, foods)`, so a rebuild does not bring an
error back. The same corrections can be made to packs that are
already built:

    python3 corrections.py ../../assets/food_packs

Nothing here is a guess: every rule says what it rests on.
"""
import json
import re
import sys

from common import COLS, num, write_pack

KCAL, PROTEIN, FAT, CARBS, FIBRE = (
    COLS.index(c) for c in ("kcal", "protein", "fat", "carbs", "fibre"))
PORTIONS = COLS.index("portions")

# Volume measures, in ml. "250ml" and "1 cup" both occur.
_ML = {"ml": 1, "cup": 236.6, "tbsp": 14.8, "tsp": 4.93, "fl oz": 29.6}
_VOLUME = re.compile(r"^\s*(\d+(?:\.\d+)?)(?:/(\d+))?\s*(ml|cup|tbsp|tsp|fl oz)\b", re.I)
# Honey and jam are the heaviest foods in the tables at 1.42 to 1.44 g/ml.
MAX_DENSITY = 1.5


def density(label, grams):
    """Grams per ml of a portion measured by volume, or None. A dry measure
    that says what it yields ("1 cup, dry, yields") weighs what it yields."""
    m = _VOLUME.match(label)
    if not m or "yield" in label:
        return None
    ml = float(m[1]) / float(m[2] or 1) * _ML[m[3].lower()]
    return grams / ml if ml else None


# IFCT 2017 works energy out as 17, 37, 17 and 8 kJ per g of protein, fat,
# available carbohydrate and fibre. The digital copy has 0 for all 14 oils and
# fats, and chicken leg at twice what its own protein and fat give, so these
# take the energy the table's own rule gives. For the oils it is the 884 kcal
# USDA lists for the same oils.
_IFCT_ENERGY = {f"T{n:03}" for n in range(1, 15)} | {"N001"}


def _ifct_energy(row):
    kj = (17 * (row[PROTEIN] or 0) + 37 * (row[FAT] or 0)
          + 17 * (row[CARBS] or 0) + 8 * (row[FIBRE] or 0))
    return num(kj / 4.184, 2)


# INDB counts all the oil a dish is fried in as eaten (poori 78 g of fat per
# 100 g) and stock as dry cubes. indb_fixes.py puts both right from the recipes
# when the pack is built; this is the check behind it. The fattiest fried snack
# in the USDA, UK and Australian tables, potato crisps, has 37 g, so no fried
# dish can have more than 40. The ones below are fat by nature: oil or egg
# dressings, tempered oil and pickles kept in oil.
MAX_DISH_FAT = 40
_INDB_FATTY = {
    "ASC266", "BFP095", "BFP310", "ASC268",  # mayonnaise, tartare, dressings
    "BFP167", "BFP169",  # jeera and mustard tadka
    "OSR052", "OSR059",  # garlic and coconut pickle
}
# Energy must be close to what the dish's own protein, fat and carbohydrate give.
_ENERGY_GAP = 0.25
# Whole-batch weights given as one helping: a cookie of 183 g, a rasgulla of
# 342 g. The most one of these can weigh, in g; the pack's own normal entries
# are well inside (median cookie 86 and biscuit 19, vada 79, samosa 101).
_MAX_UNIT = {
    "biscuit": 60, "cookie": 60, "burfi": 80, "piece": 250, "slice": 350,
    "egg": 250, "kofta": 150,
}
# Above this a helping is the whole dish (a pie, a cake, a chaat for four). Only
# a whole tandoori chicken says so itself.
MAX_HELPING_KCAL = 1200


def _indb_leave_out(row):
    kcal, fat = row[KCAL], row[FAT] or 0
    if fat > MAX_DISH_FAT and row[0] not in _INDB_FATTY:
        return f"{fat} g fat per 100 g"
    own = 4 * (row[PROTEIN] or 0) + 9 * fat + 4 * (row[CARBS] or 0)
    if abs(own - kcal) > max(30, _ENERGY_GAP * kcal):
        return f"{kcal} kcal, but its macros give {own:.0f}"
    return None


def _indb_bad_helping(row, label, grams):
    if grams > _MAX_UNIT.get(label[2:], 1500):
        return True
    return label != "1 chicken" and grams * row[KCAL] / 100 > MAX_HELPING_KCAL


def correct(pack_id, foods):
    """Returns the corrected rows and a line on each change."""
    log = []
    if pack_id == "indb":
        kept_rows = []
        for row in foods:
            why = _indb_leave_out(row)
            if why:
                log.append(f"{row[0]} {row[1]}: left out, {why}")
            else:
                kept_rows.append(row)
        foods = kept_rows
    for row in foods:
        if pack_id == "ifct" and row[0] in _IFCT_ENERGY:
            kcal = _ifct_energy(row)
            if row[KCAL] != kcal:
                log.append(f"{row[1]}: {row[KCAL]} -> {kcal} kcal per 100 g")
                row[KCAL] = kcal
        kept = []
        for label, grams in row[PORTIONS]:
            d = density(label, grams)
            if d is not None and d > MAX_DENSITY:
                log.append(f"{row[1]}: dropped {label} = {grams} g ({d:.1f} g/ml)")
            elif pack_id == "indb" and _indb_bad_helping(row, label, grams):
                log.append(f"{row[0]} {row[1]}: dropped {label} = {grams} g, "
                           f"{grams * row[KCAL] / 100:.0f} kcal")
            else:
                kept.append([label, grams])
        row[PORTIONS] = kept
    return foods, log


def main(folder):
    for pack_id in ("usda", "cnf", "cofid", "afcd", "ifct", "indb"):
        path = f"{folder}/{pack_id}.json"
        with open(path, encoding="utf-8") as f:
            pack = json.load(f)
        foods, log = correct(pack_id, pack["foods"])
        print(f"{pack_id}: {len(log)} corrections")
        for line in log:
            print("  ", line)
        if log:
            meta = {k: v for k, v in pack.items() if k not in ("cols", "foods", "count")}
            if pack_id == "indb":
                meta["version"] = f"INDB, {len(foods)} of 1,014 recipes"
            write_pack(path, meta, foods, cols=pack["cols"])


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
