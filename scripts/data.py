"""Turns Natural Earth + GeoNames downloads into the two files bundled in the app."""
import io, json, sys, unicodedata, zipfile

geo, cities_zip, alt_zip = sys.argv[1:4]

features = []
for f in json.load(open(geo, encoding="utf-8"))["features"]:
    p = f["properties"]
    # Small Australian territories also carry "AU": a city must count Australia only
    iso2 = p.get("ISO_A2_EH", "")
    iso2 = "" if iso2 == "AU" and p["ADM0_A3"] != "AUS" else iso2
    features.append({"type": "Feature", "geometry": f["geometry"], "properties": {
        "id": p["ADM0_A3"], "name": p.get("NAME_IT") or p["NAME"],
        "iso2": "" if iso2 == "-99" else iso2, "continent": p["CONTINENT"]}})
assert len(features) > 200
json.dump({"type": "FeatureCollection", "features": features},
          open("data/countries.geojson", "w", encoding="utf-8"), ensure_ascii=False)

def fold(s):
    return "".join(c for c in unicodedata.normalize("NFD", s) if not unicodedata.combining(c)).casefold()

with zipfile.ZipFile(cities_zip) as z:
    cities = [l.split("\t") for l in z.read("cities1000.txt").decode("utf-8").splitlines()]
assert len(cities) > 100000

# Italian and English names per city; preferred Italian one is what the app shows.
alt = {c[0]: {"it": [], "en": []} for c in cities}
with zipfile.ZipFile(alt_zip) as z, z.open("alternateNamesV2.txt") as f:
    for line in io.TextIOWrapper(f, "utf-8"):
        a = line.rstrip("\n").split("\t")
        if a[1] in alt and a[2] in ("it", "en") and a[6] != "1" and a[7] != "1":
            names = alt[a[1]][a[2]]
            names.insert(0, a[3]) if a[4] == "1" else names.append(a[3])

# French overseas departments belong to France's polygon.
overseas = dict.fromkeys(["GP", "MQ", "GF", "RE", "YT"], "FR")
rows, shown = [], {}
for c in cities:
    it, en = alt[c[0]]["it"], alt[c[0]]["en"]
    name = it[0] if it else c[1]
    iso2 = overseas.get(c[8], c[8])
    keys = dict.fromkeys(fold(n).replace("|", " ") for n in [name, c[1], c[2], *it, *en] if n)
    rows.append((int(c[14]), "\t".join([c[0], name, iso2, c[4], c[5], c[14], "|".join(keys)])))
    shown[c[0]] = name
rows.sort(key=lambda r: -r[0])
open("data/cities.tsv", "w", encoding="utf-8").write("\n".join(r[1] for r in rows))

for gid, expected in {"3169070": "Roma", "3176959": "Firenze", "2643743": "Londra", "2988507": "Parigi"}.items():
    assert shown[gid] == expected, (gid, shown[gid])
codes = [f["properties"]["iso2"] for f in features if f["properties"]["iso2"]]
assert len(codes) == len(set(codes)), sorted(x for x in set(codes) if codes.count(x) > 1)
print("codici citta senza poligono:", sorted({overseas.get(c[8], c[8]) for c in cities} - set(codes)))
for town in ["merzouga", "chefchaouen", "positano"]:
    print(town, any(town in r[1].split("\t")[6] for r in rows))
