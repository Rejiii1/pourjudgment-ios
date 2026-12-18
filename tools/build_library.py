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
    ("btac-2026", "BTAC 2026", "The whole 2026 Buffalo Trace Antique Collection, side by side: two ryes, three bourbons and the wheater. Half pours, water close.", False,
     ["eh-taylor-bottled-in-bond-btac-2026", "eagle-rare-17-2026", "sazerac-18-2026", "william-larue-weller-2026", "thomas-h-handy-2026", "george-t-stagg-2026"]),
    ("gts-vertical", "George T. Stagg Vertical", "Five falls of George T. Stagg, all about 15 years old. Same recipe, same age, proofs from 130 to almost 143. Can the table pick the year?", True,
     ["george-t-stagg-2022", "george-t-stagg-2023", "george-t-stagg-2024", "george-t-stagg-2025", "george-t-stagg-2026"]),
    ("wlw-vertical", "William Larue Weller Vertical", "The barrel-proof wheater, year after year. The 2023 runs past 133 proof, the 2026 under 122.", True,
     ["william-larue-weller-2022", "william-larue-weller-2023", "william-larue-weller-2024", "william-larue-weller-2025", "william-larue-weller-2026"]),
    ("handy-6-vs-12", "Handy: 6 Years vs. 12", "Thomas H. Handy was a six-year rye until 2026, when it doubled to 12+ years. Taste what six extra years do to barrel-proof rye.", True,
     ["thomas-h-handy-2023", "thomas-h-handy-2024", "thomas-h-handy-2025", "thomas-h-handy-2026"]),
    ("stagg-2026", "Stagg: Every 2026 Batch", "All six 2026 batches of Stagg, 26A to 26F. Same mash, same idea, every batch its own. Find the table's favorite.", True,
     ["stagg-26a", "stagg-26b", "stagg-26c", "stagg-26d", "stagg-26e", "stagg-26f"]),
    ("stagg-hits-misses", "Stagg: Hits and Misses", "Batches the internet loved and one it didn't. Pour blind and see if the table agrees: Jr 12, 18, 25A, 26B and the infamous 24C.", True,
     ["stagg-jr-12", "stagg-18", "stagg-25a", "stagg-26b", "stagg-24c"]),
    ("four-roses-le", "Four Roses Limited Edition Vertical", "Five falls of the Limited Edition Small Batch, each its own blend of old Four Roses recipes. Check the recipes after the reveal.", True,
     ["four-roses-le-small-batch-2022", "four-roses-le-small-batch-2023", "four-roses-le-small-batch-2024", "four-roses-le-small-batch-2025", "four-roses-le-small-batch-2026"]),
    ("ecbp-abc", "Elijah Craig Barrel Proof: A, B, C", "Three batches a year, January, May and September. The 2025 set plus C923, the oldest batch, and A126.", True,
     ["elijah-craig-barrel-proof-a125", "elijah-craig-barrel-proof-b525", "elijah-craig-barrel-proof-c925", "elijah-craig-barrel-proof-c923", "elijah-craig-barrel-proof-a126"]),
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
