"""Two errors in INDB's recipes, undone from its own recipe file.

1. "Oil for frying" with no amount was entered as 240 or 480 ml, all of it
   counted as eaten: poori came to 78 g of fat per 100 g. The pan oil is taken
   out, and the part that is fried gets the oil that a published dish of the
   same kind has taken up. It also loses (or gains) the water that dish has.
2. "1 cup of stock" was entered as 240 g of dry stock cubes, which have no
   energy in INDB's table but 17 g of fat. It becomes 240 g of made-up stock.

INDB's totals follow exactly from its recipes: solved for the ingredients, all
1,014 dishes are rebuilt to two decimals. So what is taken out here is what was
put in, not an estimate. The oil taken up is an estimate, on this basis:

A published fried dish and the INDB recipe for the same dish, each per gram of
protein + carbohydrate (neither leaves in the pan), give the oil taken up and
the finished weight. Those two are then used for the other dishes of the kind.
References are UK CoFID 2021 (code NN-NNN) and USDA SR Legacy (srNNNNNN).
"""
import re

NUTRIENTS = (
    "energy_kj energy_kcal carb_g protein_g fat_g freesugar_g fibre_g sfa_mg "
    "mufa_mg pufa_mg cholesterol_mg calcium_mg phosphorus_mg magnesium_mg "
    "sodium_mg potassium_mg iron_mg zinc_mg vita_ug vitd2_ug vitd3_ug vitb3_mg "
    "vitb6_mg vitc_mg").split()

# INDB's own values per 100 g, solved from its totals.
_OIL = {"energy_kj": 3761, "energy_kcal": 899, "fat_g": 99.9, "sfa_mg": 12000,
        "mufa_mg": 20500, "pufa_mg": 63300, "iron_mg": 0.1}
_CUBES = {
    "K506": {"protein_g": 15.4, "fat_g": 15.4, "fibre_g": 0.6,
             "sodium_mg": 16300, "potassium_mg": 400, "magnesium_mg": 47,
             "calcium_mg": 120, "iron_mg": 4.9, "zinc_mg": 1.2,
             "phosphorus_mg": 200},
    "K507": {"protein_g": 13.5, "fat_g": 17.3, "fibre_g": 1.8,
             "sodium_mg": 16800, "potassium_mg": 390, "magnesium_mg": 44,
             "calcium_mg": 47, "iron_mg": 2.8, "zinc_mg": 0.4,
             "phosphorus_mg": 120},
}
# Chicken broth from cubes, prepared with water (sr174566), and vegetable
# broth, ready to serve (sr171583).
_STOCK = {
    "K506": {"energy_kcal": 5, "protein_g": 0.39, "fat_g": 0.12, "carb_g": 0.62,
             "sfa_mg": 30, "mufa_mg": 50, "pufa_mg": 40, "sodium_mg": 326,
             "potassium_mg": 10, "magnesium_mg": 1, "calcium_mg": 5,
             "iron_mg": 0.05, "zinc_mg": 0.01, "phosphorus_mg": 5,
             "vita_ug": 1, "vitb3_mg": 0.1},
    "K507": {"energy_kcal": 5, "protein_g": 0.24, "fat_g": 0.07, "carb_g": 0.93,
             "sfa_mg": 30, "mufa_mg": 10, "sodium_mg": 296, "potassium_mg": 19,
             "magnesium_mg": 1, "calcium_mg": 3, "iron_mg": 0.06,
             "zinc_mg": 0.03, "phosphorus_mg": 3, "vita_ug": 12,
             "vitc_mg": 0.4, "vitb6_mg": 0.01, "vitb3_mg": 0.11},
}

# Kind: (INDB recipes, [published dishes: protein + carbohydrate, fat]).
_REFERENCES = {
    # Puri, homemade (11-911)
    "dough": (["ASC107"], [(43.7, 22.3)]),
    # Pakora/bhajia, homemade: cauliflower, onion, potato, spinach
    # (15-827, 828, 831, 832), against the same four in INDB
    "batter": (["ASC353", "ASC352", "ASC351", "ASC355"],
               [(27.4, 23.9), (35.8, 14.7), (37.6, 19.6), (44.6, 22.2)]),
    # Potato croquettes, fried (13-038)
    "cutlet": (["ASC366"], [(25.3, 13.1)]),
    # Scotch eggs (19-518)
    "meat": (["ASC238"], [(25.1, 16.0)]),
    # Chicken portions, battered, deep fried (18-500)
    "chicken": (["BFP420"], [(29.6, 12.8)]),
    # Haddock, in batter, fried (16-055)
    "fish": (["BFP421"], [(27.1, 14.0)]),
    # Falafel, home-prepared (sr172455): ground soaked pulses, fried
    "pulse": (["BFP436"], [(45.15, 17.8)]),
    # Sev/ganthia, homemade (17-836)
    "crisp": (["OSR147"], [(65.9, 25.1)]),
    # Potato crisps (17-671)
    "chips": (["OSR119"], [(62.0, 28.8)]),
}
# Raw potato (protein + carbohydrate, fat) from INDB against homemade chips
# (13-597), and white bread against bread fried in oil (11-1137).
_DIRECT = {"pieces": (16.43, 0.23, 36.3, 6.7), "bread": (57.4, 2.1, 54.9, 32.2)}

_ALL = None
# Dish: (kind, positions in the recipe of what is fried). "_wet": it goes into
# a gravy or curd, so its weight is left as it is.
FRIED = {
    **dict.fromkeys(["ASC107", "ASC108", "ASC109", "ASC110", "ASC111", "ASC143",
                     "ASC365", "BFP114", "BFP115", "BFP116", "BFP117", "BFP118",
                     "OSR110", "OSR118"], ("dough", _ALL)),
    "ASC361": ("dough", (0, 10, 13, 14)), "ASC362": ("dough", (0, 6, 9, 10)),
    "ASC363": ("dough", (0, 6, 8, 11)), "BFP431": ("dough", (1, 10, 14, 15, 16)),
    "ASC347": ("dough", (0, 6, 7)), "ASC383": ("dough", (0, 15)),
    "ASC464": ("dough", (0, 1, 3)),
    **dict.fromkeys(["ASC351", "ASC352", "ASC353", "ASC354", "ASC355", "ASC356",
                     "ASC357", "ASC358", "ASC359", "BFP270", "BFP415", "BFP416",
                     "OSR111"], ("batter", _ALL)),
    **dict.fromkeys(["ASC360", "ASC366", "ASC367", "ASC368", "ASC369", "ASC370",
                     "ASC371", "ASC377", "ASC379", "ASC409", "ASC457", "ASC473",
                     "BFP424", "BFP425", "BFP427", "BFP428", "BFP539"],
                    ("cutlet", _ALL)),
    "ASC375": ("cutlet", (1, 3, 4, 6, 7, 8)),
    **dict.fromkeys(["ASC236", "ASC237", "ASC238", "ASC243", "ASC380", "BFP430"],
                    ("meat", _ALL)),
    "BFP420": ("chicken", _ALL),
    **dict.fromkeys(["BFP226", "BFP421", "OSR063"], ("fish", _ALL)),
    "ASC247": ("fish", (0, 3, 4)), "ASC248": ("fish", (0, 4, 5, 6)),
    **dict.fromkeys(["ASC378", "ASC456", "BFP436", "BFP437", "BFP566"],
                    ("pulse", _ALL)),
    "ASC279": ("pulse_wet", (0, 2)), "ASC280": ("pulse_wet", (0, 3)),
    **dict.fromkeys(["ASC364", "ASC458", "ASC460", "BFP564", "BFP568", "OSR113",
                     "OSR147", "OSR148"], ("crisp", _ALL)),
    "ASC277": ("crisp_wet", (1,)), "OSR116": ("crisp_wet", (7,)),
    "OSR108": ("crisp_wet", (27,)), "OSR114": ("crisp_wet", (1, 25)),
    "OSR119": ("chips", _ALL),
    "ASC214": ("pieces_wet", (0,)), "ASC218": ("pieces_wet", (1,)),
    "BFP274": ("pieces_wet", (1,)), "BFP275": ("pieces_wet", (1,)),
    "ASC046": ("bread", (5,)), "ASC372": ("bread", (3,)),
    "OSR152": ("bread", (6,)),
    "ASC168": ("batter_wet", (0, 2, 10)), "ASC198": ("batter_wet", (0, 7)),
    "ASC199": ("batter_wet", (0, 8, 9)), "ASC200": ("batter_wet", (6, 7)),
    "ASC201": ("batter_wet", (1, 8, 9)), "ASC202": ("batter_wet", (7, 13)),
    "ASC203": ("batter_wet", (0, 8)), "ASC204": ("batter_wet", (0, 9)),
    "ASC205": ("batter_wet", (0, 9)), "ASC206": ("batter_wet", (0, 7, 9)),
    "ASC207": ("batter_wet", (1, 8, 9)), "BFP203": ("batter_wet", (7, 9, 10)),
    "BFP246": ("batter_wet", (1, 18)), "BFP249": ("batter_wet", (1, 12)),
    "BFP250": ("batter_wet", (1, 12)), "BFP210": ("cutlet_wet", (2, 4, 16, 17)),
    "ASC137": ("cutlet_wet", (6, 9, 12)), "ASC090": ("meat_wet", (6, 7)),
    "BFP196": ("meat_wet", (27,)), "BFP201": ("meat_wet", (12, 13, 14, 26)),
    "BFP221": ("chicken_wet", (7, 8, 10)),
}
# Left in the pan besides oil: most of a gulab jamun's syrup. The finished one
# has 6.5 g of protein to 49.9 g of carbohydrate (CoFID 11-1081, homemade),
# which tells how much syrup it holds. Position of the sugar; the oil taken up
# is what brings the milk powder one to that dish's 6.6 g of fat.
_SYRUP = {"ASC348": 4, "BFP386": 5}

# Fried, and no published dish of the kind to go by.
NO_REFERENCE = {
    "ASC118": "fried paneer", "ASC148": "pan-fried", "ASC216": "fried paneer",
    "ASC224": "fried paneer", "ASC225": "fried paneer",
    "ASC249": "not clear which part is fried", "ASC349": "fried, then in syrup",
    "ASC461": "pan-fried", "ASC462": "pan-fried",
    "BFP207": "fried bottle gourd", "BFP291": "not clear which part is fried",
    "OSR016": "2 cups of ghee, for frying by the look of it",
    "OSR075": "counts the 960 ml it is boiled in as eaten",
    "OSR076": "counts the 960 ml it is boiled in as eaten",
}

# Protein + carbohydrate, g per g, of what is fried as part of a dish: solved from
# INDB's totals like the values above.
_SOLIDS = {
    "A018": .846, "A019": .747, "A503": .926, "A504": .797, "B003": .741,
    "B506": .088, "C015": .046, "C033": .042, "D007": .022, "D036": .042,
    "D061": .191, "E030": .168, "E503": .136, "F002": .065, "F005": .166,
    "F006": .164, "F018": .198, "G014": .112, "G017": .111, "H007": .101,
    "H011": .325, "L003": .313, "L503": .186, "M001": .133, "M003": .157,
    "N003": .218, "O064": .185, "O502": .191, "P034": .215, "P057": .19,
    "U511": .574, "K505": 0, "T506": 0, "T508": 0,
}

# As INDB converts units, by the first letter of the food code; later wins.
_UNITS = [
    ("g", "*", 1), ("tsp", "GHBU", 2), ("tbsp", "DGHBU", 7), ("tsp", "D", 2),
    ("tbsp", "F", 40), ("ml", "GHIVX", 1), ("tsp", "A", 2.5), ("tsp", "M", 5),
    ("tbsp", "A", 7), ("tsp", "V", 2), ("tsp", "T", 4), ("tbsp", "T", 13.5),
    ("tsp", "XW", 6), ("tbsp", "XW", 20), ("tsp", "I", 4), ("tbsp", "I", 12),
    ("tbsp", "Z", 15), ("tsp", "L", 5), ("tbsp", "L", 15), ("ml", "L", 1),
    ("sprig", "GUCA", 2), ("tsp", "C", 0.5), ("tbsp", "C", 5), ("ml", "T", 1),
    ("C", "*", 240), ("ml", "KE", 1), ("tsp", "KE", 5), ("tbsp", "KE", 15),
    ("tbsp", "V", 8), ("small", "G", 2),
]


def _grams(amount, unit, code, name):
    if not code or not isinstance(amount, (int, float)):
        return 0.0
    if name == "FENUGREEK LEAVES":
        return amount * 2
    if unit == "pinch":
        return 0.125
    grams = 0.0
    for u, letters, per in _UNITS:
        if u == unit and (letters == "*" or code[0] in letters):
            grams = amount * per
    return grams


class Recipes:
    """INDB's recipes and servings, with the corrected totals of a dish."""

    def __init__(self, dishes, recipe_rows, serving_rows):
        self.dishes = dishes  # code: {nutrient: per 100 g}
        self.items = {}
        for r in recipe_rows[1:]:
            r = list(r) + [None] * (13 - len(r))
            if r[1]:
                self.items.setdefault(r[1], []).append({
                    "said": f"{r[4]} {r[5]}", "code": r[9],
                    "g": _grams(r[11], r[12], r[9], r[10])})
        self.servings = {}
        for r in serving_rows[1:]:
            r = list(r) + [None] * (13 - len(r))
            try:
                self.servings[r[1]] = float(r[6]) * float(r[8])
            except (TypeError, ValueError):
                pass
        self.factors = {k: self._factor(*v) for k, v in _REFERENCES.items()}
        for kind, (raw, fat, ref, ref_fat) in _DIRECT.items():
            self.factors[kind] = (100 / ref, ref_fat / ref - fat / raw, fat / raw)

    def pan_oil(self, code):
        return sum(i["g"] for i in self.items[code]
                   if (i["code"] or "").startswith("T5") and i["g"] >= 100
                   and (re.search(r"fry", i["said"], re.I)
                        or (code == "OSR063" and i["g"] == 500)))

    def _bare(self, code):
        """Weight and nutrients of the whole dish, without pan oil or cubes."""
        items = self.items[code]
        grams = sum(i["g"] for i in items)
        total = {n: (self.dishes[code].get(n) or 0) * grams / 100
                 for n in NUTRIENTS}
        oil = self.pan_oil(code)
        for n, v in _OIL.items():
            total[n] -= v * oil / 100
        for i in items:
            if i["code"] in _CUBES:
                for n, v in _CUBES[i["code"]].items():
                    total[n] -= v * i["g"] / 100
                for n, v in _STOCK[i["code"]].items():
                    total[n] += v * i["g"] / 100
        return grams - oil, {n: max(v, 0) for n, v in total.items()}

    def _factor(self, codes, published):
        """Finished weight, oil taken up and fat of its own, all per g of
        protein + carbohydrate."""
        pairs = []
        for code, (solids, fat) in zip(codes, published):
            _, t = self._bare(code)
            own = t["protein_g"] + t["carb_g"]
            fat_own = t["fat_g"] / own
            pairs.append((100 / solids, fat / solids - fat_own, fat_own))
        return tuple(sum(p) / len(pairs) for p in zip(*pairs))

    def fix(self, code):
        """(values per 100 g, grams of one serving or None, what was done) for
        a dish with either error, (None, None, why) if it cannot be put right,
        or None if it has neither."""
        items = self.items.get(code, [])
        if code in NO_REFERENCE:
            return None, None, NO_REFERENCE[code]
        cubes = any(i["code"] in _CUBES for i in items)
        oil = self.pan_oil(code)
        if not cubes and not oil:
            return None
        weight, total = self._bare(code)
        said = []
        if cubes:
            said.append("stock made up, not dry cubes")
        if oil:
            if code in _SYRUP:
                weight, eaten = self._syrup(code, total)
            else:
                kind, parts = FRIED[code]
                wet = kind.endswith("_wet")
                per_weight, per_oil, per_fat = self.factors[
                    kind.removesuffix("_wet")]
                richer = 0
                if parts is None:
                    raw = weight
                    solids = total["protein_g"] + total["carb_g"]
                    # Shortening or paneer beyond the reference's adds weight.
                    richer = total["fat_g"] - per_fat * solids
                else:
                    raw = sum(items[i]["g"] for i in parts)
                    solids = sum(items[i]["g"] * _SOLIDS[items[i]["code"]]
                                 for i in parts)
                eaten = per_oil * solids
                weight += (eaten if wet else
                           per_weight * solids + richer - raw)
            for n, v in _OIL.items():
                total[n] += v * eaten / 100
            said.append(f"{eaten:.0f} g of the {oil:.0f} g pan oil counted")
        per100 = {n: v / weight * 100 for n, v in total.items()}
        n = self.servings.get(code)
        return per100, weight / n if n else None, ", ".join(said)

    def _syrup(self, code, total):
        """Gulab jamun: drops the syrup left in the pan from [total], returns
        the finished weight and the oil taken up."""
        carbs = total["protein_g"] * 49.9 / 6.5
        left = total["carb_g"] - carbs
        # Sugar, white: 105 g carbohydrate, 394 kcal per 100 g in INDB.
        total["carb_g"] = carbs
        total["freesugar_g"] = max(total["freesugar_g"] - left, 0)
        total["energy_kcal"] -= left * 394 / 105
        total["energy_kj"] -= left * 1680 / 105
        weight = (total["protein_g"] + carbs) / (0.499 + 0.065)
        _, powder = self._bare("BFP386")
        finished = powder["protein_g"] / 0.065
        dough = [sum(i["g"] for i in self.items[c][:_SYRUP[c]]
                     if i["code"] and i["code"][0] != "T") for c in _SYRUP]
        dough = dict(zip(_SYRUP, dough))
        eaten = max(finished * 0.066 - powder["fat_g"], 0)
        return weight, eaten / dough["BFP386"] * dough[code]
