"""Builds PourJudgment/Resources/Library.json from the pipe-delimited library_*.txt
files and Flights.json from FLIGHTS below. Run: python3 tools/build_library.py"""
import json, pathlib, sys
here = pathlib.Path(__file__).parent
out = here.parent / "PourJudgment" / "Resources"
bottles = []
for f in sorted(here.glob("library_*.txt")):
    for line in f.read_text().splitlines():
        if not line.strip() or line.startswith("#"):
            continue
        p = line.split("|")
        assert len(p) == 14, (f, line)
        (bid, name, producer, style, proof, age, mash, price, avail, state, nose, palate, finish, about) = p
        varies = proof.endswith("v")
        b = {"id": bid, "name": name, "producer": producer, "style": style,
             "proof": float(proof.rstrip("v")), "proofVaries": varies,
             "mashBill": mash, "price": int(price), "availability": avail, "state": state,
             "nose": nose, "palate": palate, "finish": finish, "about": about}
        if age:
            b["age"] = float(age)
        bottles.append(b)
ids = [b["id"] for b in bottles]
dupes = {i for i in ids if ids.count(i) > 1}
assert not dupes, dupes
bottles.sort(key=lambda b: b["name"].lower())

FLIGHTS = [
    ("age-proof", "Age & Proof Ladder", "Every pour comes off Buffalo Trace's low-rye Mash Bill #1. Only age and proof change, so climb from 90 to barrel proof and taste what time and strength do.", False,
     ["buffalo-trace", "eagle-rare-10", "eagle-rare-12", "eh-taylor-small-batch", "stagg"]),
    ("wheaters", "Eat Your Wheaties", "Wheat replaces rye as the flavoring grain: less pepper, more soft bread, honey and caramel. Can the table tell the big names apart blind?", True,
     ["weller-sr", "makers-mark", "larceny", "wilderness-trail-bib", "weller-antique-107"]),
    ("heavyweights", "Heavyweights", "Five barrel-strength bruisers. Go slow, keep water close, and think half pours.", False,
     ["russells-single-barrel", "weller-full-proof", "knob-creek-single-barrel", "eh-taylor-barrel-proof", "bookers"]),
    ("bonded", "Bottled in Bond", "Every pour is at least four years old, exactly 100 proof, from one distillery and one season. The rules are the same, so the house style is all that's left.", True,
     ["evan-williams-bib", "old-grand-dad-bib", "old-forester-1897", "heaven-hill-7-bib", "eh-taylor-small-batch"]),
    ("bottom-shelf", "Bottom Shelf, Blind", "Everything here costs under $30. Pour blind and find the best bottle to keep in the house.", True,
     ["evan-williams-black", "wild-turkey-101", "buffalo-trace", "old-grand-dad-114", "very-old-barton"]),
    ("hype-check", "Hype Check", "Blanton's, Elmer T. Lee, Rock Hill Farms and Ancient Age all share Buffalo Trace's high-rye Mash Bill #2. One is chased everywhere, one costs $15. Taste them blind and see if the table can find the unicorn.", True,
     ["blantons", "elmer-t-lee", "rock-hill-farms", "ancient-age"]),
    ("turkey", "One Distillery: Wild Turkey", "Same grain, same yeast, same low entry proof. Age, proof and barrel picking make all the difference.", False,
     ["wild-turkey-101", "russells-10", "wild-turkey-kentucky-spirit", "wild-turkey-rare-breed", "russells-single-barrel"]),
    ("rye-vs-bourbon", "Rye vs. Bourbon", "Ryes and high-rye bourbons side by side. Find where the spice stops being bourbon.", True,
     ["four-roses-single-barrel", "old-grand-dad-114", "rittenhouse", "sazerac-rye", "wild-turkey-101-rye"]),
    ("tennessee", "Tennessee vs. Kentucky", "Charcoal mellowing against plain old Kentucky straight bourbon. Is there a Tennessee note you can spot blind?", True,
     ["jack-daniels-7", "george-dickel-8", "uncle-nearest-1856", "evan-williams-bib", "jack-daniels-bib"]),
    ("finished", "Finishing School", "Port casks, toasted barrels, seared staves and a sea voyage. Which finish adds something, and which one hides the bourbon?", False,
     ["makers-mark-46", "woodford-double-oaked", "elijah-craig-toasted", "angels-envy", "jefferson-ocean"]),
]
known = set(ids)
flights = []
for fid, title, blurb, blind, pours in FLIGHTS:
    missing = [p for p in pours if p not in known]
    assert not missing, (fid, missing)
    flights.append({"id": fid, "title": title, "blurb": blurb, "blind": blind, "bottleIDs": pours})

(out / "Library.json").write_text(json.dumps({"version": 1, "bottles": bottles}, indent=1, ensure_ascii=False) + "\n")
(out / "Flights.json").write_text(json.dumps({"version": 1, "flights": flights}, indent=1, ensure_ascii=False) + "\n")
print(len(bottles), "bottles,", len(flights), "flights")
