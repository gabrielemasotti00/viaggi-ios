"""Turns Natural Earth + GeoNames downloads into the two files bundled in the app."""
import json, sys, unicodedata, zipfile

geo, cities_zip = sys.argv[1], sys.argv[2]

features = []
for f in json.load(open(geo, encoding="utf-8"))["features"]:
    p = f["properties"]
    iso2 = p.get("ISO_A2_EH", "")
    features.append({"type": "Feature", "geometry": f["geometry"], "properties": {
        "id": p["ADM0_A3"], "name": p.get("NAME_IT") or p["NAME"],
        "iso2": "" if iso2 == "-99" else iso2, "continent": p["CONTINENT"]}})
assert len(features) > 200
json.dump({"type": "FeatureCollection", "features": features},
          open("data/countries.geojson", "w", encoding="utf-8"), ensure_ascii=False)

def latin(s):
    return all(not c.isalpha() or unicodedata.name(c, "").startswith("LATIN") for c in s)

rows = []
with zipfile.ZipFile(cities_zip) as z:
    for line in z.read("cities15000.txt").decode("utf-8").splitlines():
        c = line.split("\t")
        names = dict.fromkeys(n for n in [c[1], c[2], *c[3].split(",")] if n and latin(n) and "|" not in n)
        rows.append((int(c[14]), "\t".join([c[1], c[8], c[4], c[5], c[14], "|".join(names)])))
assert len(rows) > 20000
rows.sort(key=lambda r: -r[0])
open("data/cities.tsv", "w", encoding="utf-8").write("\n".join(r[1] for r in rows))
