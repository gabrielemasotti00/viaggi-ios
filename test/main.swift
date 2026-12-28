// swiftc Sources/Model.swift test/main.swift -o check && ./check
import Foundation
func check(_ ok: Bool, _ what: String) { if !ok { print("FAIL: \(what)"); exit(1) } }

let cities = parseCities("London\tGB\t51.5\t-0.12\t8000000\tLondon|Londra\nForlì\tIT\t44.2\t12.0\t118000\tForlì\nbad line")
check(cities.count == 2, "parse skips bad lines")
check(search("londra", in: cities).first?.name == "London", "italian alias")
check(search("forli", in: cities).first?.name == "Forlì", "accents ignored")
check(search("l", in: cities).isEmpty, "one letter returns nothing")

var sq = Country(id: "AAA", name: "A", iso2: "GB", continent: "Europe")
sq.rings = [[(0, 0), (10, 0), (10, 10), (0, 10)], [(4, 4), (6, 4), (6, 6), (4, 6)]]
check(sq.contains(lat: 2, lon: 2), "inside")
check(!sq.contains(lat: 5, lon: 5), "hole is outside")
check(!sq.contains(lat: 20, lon: 2), "outside")

var m = Mark(id: cities[0].id, name: "London", iso2: "GB", lat: 51.5, lon: -0.12)
check(visitedCountries([m], [sq]) == ["AAA"], "city marks its country")
m.status = .wish
check(visitedCountries([m], [sq]).isEmpty, "wishlist does not count")
let back = try! JSONDecoder().decode([Mark].self, from: JSONEncoder().encode([m]))
check(back == [m], "backup round trip")
print("OK")
