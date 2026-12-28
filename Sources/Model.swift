import Foundation

struct Country: Identifiable {
    let id, name, iso2, continent: String
    var rings: [[(lon: Double, lat: Double)]] = []

    /// Ray casting; holes (enclaves) count as outside thanks to even-odd.
    func contains(lat: Double, lon: Double) -> Bool {
        var inside = false
        for r in rings where r.count > 2 {
            var j = r.count - 1
            for i in r.indices {
                let a = r[i], b = r[j]
                if (a.lat > lat) != (b.lat > lat),
                   lon < (b.lon - a.lon) * (lat - a.lat) / (b.lat - a.lat) + a.lon { inside.toggle() }
                j = i
            }
        }
        return inside
    }
}

struct City {
    let name, iso2: String
    let lat, lon: Double
    let pop: Int
    let keys: [String]
    var id: String { "city:\(iso2):\(name):\(lat),\(lon)" }
}

enum Status: String, Codable { case visited, wish }

/// Self-contained (name, position) so saved data survives a dataset update.
struct Mark: Codable, Identifiable, Equatable {
    var id: String          // country code (ADM0_A3) or City.id
    var name: String
    var iso2: String
    var lat: Double?        // nil for countries
    var lon: Double?
    var status: Status = .visited
    var date: Date?
    var rating = 0
    var note = ""
    var isCity: Bool { lat != nil }
}

func fold(_ s: String) -> String {
    s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
}

/// Cities are already sorted by population, so the first hits are the relevant ones.
func search(_ query: String, in cities: [City], limit: Int = 40) -> [City] {
    let q = fold(query.trimmingCharacters(in: .whitespaces))
    guard q.count >= 2 else { return [] }
    var exact: [City] = [], prefix: [City] = []
    for c in cities {
        if c.keys.contains(q) { exact.append(c) }
        else if prefix.count < limit, c.keys.contains(where: { $0.hasPrefix(q) }) { prefix.append(c) }
    }
    return Array((exact + prefix).prefix(limit))
}

func parseCities(_ tsv: String) -> [City] {
    tsv.split(separator: "\n").compactMap { line in
        let f = line.split(separator: "\t", omittingEmptySubsequences: false)
        guard f.count == 6, let lat = Double(f[2]), let lon = Double(f[3]), let pop = Int(f[4]) else { return nil }
        return City(name: String(f[0]), iso2: String(f[1]), lat: lat, lon: lon, pop: pop,
                    keys: f[5].split(separator: "|").map { fold(String($0)) })
    }
}

/// A visited city makes its country visited too.
func visitedCountries(_ marks: [Mark], _ countries: [Country]) -> Set<String> {
    let direct = Set(marks.filter { $0.status == .visited && !$0.isCity }.map(\.id))
    let viaCity = Set(marks.filter { $0.status == .visited && $0.isCity }.map(\.iso2))
    return direct.union(countries.filter { viaCity.contains($0.iso2) }.map(\.id))
}
