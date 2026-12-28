import Foundation
import MapKit
import Observation

@Observable final class Store {
    private(set) var countries: [Country] = []
    private(set) var shapes: [String: [MKPolygon]] = [:]
    private(set) var cities: [City] = []
    private(set) var marks: [Mark] = []
    var error: String?

    private let file = URL.documentsDirectory.appending(path: "marks.json")

    init() {
        loadCountries()
        Task { @MainActor in cities = await Task.detached { Store.loadCities() }.value }
        if FileManager.default.fileExists(atPath: file.path) {
            do { marks = try JSONDecoder().decode([Mark].self, from: Data(contentsOf: file)) }
            catch {
                // Keep the unreadable file: the next save must not destroy it.
                try? FileManager.default.copyItem(at: file, to: file.appendingPathExtension("bak-\(Int(Date.now.timeIntervalSince1970))"))
                self.error = "Non riesco a leggere i dati salvati. Ne ho tenuta una copia."
            }
        }
    }

    private static func loadCities() -> [City] {
        guard let url = Bundle.main.url(forResource: "cities", withExtension: "tsv"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return parseCities(text)
    }

    private func loadCountries() {
        guard let url = Bundle.main.url(forResource: "countries", withExtension: "geojson"),
              let data = try? Data(contentsOf: url),
              let features = try? MKGeoJSONDecoder().decode(data) as? [MKGeoJSONFeature] else { return }
        for f in features {
            guard let p = f.properties,
                  let info = try? JSONSerialization.jsonObject(with: p) as? [String: String],
                  let id = info["id"] else { continue }
            let polys = f.geometry.flatMap { g -> [MKPolygon] in
                (g as? MKMultiPolygon)?.polygons ?? (g as? MKPolygon).map { [$0] } ?? []
            }
            var c = Country(id: id, name: info["name"] ?? id, iso2: info["iso2"] ?? "", continent: info["continent"] ?? "")
            c.rings = polys.flatMap { [$0] + ($0.interiorPolygons ?? []) }.map { poly in
                let pts = UnsafeBufferPointer(start: poly.points(), count: poly.pointCount)
                return pts.map { ($0.coordinate.longitude, $0.coordinate.latitude) }
            }
            countries.append(c)
            shapes[id] = polys
        }
        countries.sort { $0.name.localizedCompare($1.name) == .orderedAscending }
    }

    func mark(_ id: String) -> Mark? { marks.first { $0.id == id } }

    func save(_ m: Mark) {
        if let i = marks.firstIndex(where: { $0.id == m.id }) { marks[i] = m } else { marks.append(m) }
        persist()
    }

    func remove(_ id: String) {
        marks.removeAll { $0.id == id }
        persist()
    }

    private func persist() {
        do { try JSONEncoder().encode(marks).write(to: file, options: .atomic) }
        catch { self.error = "Salvataggio fallito: \(error.localizedDescription)" }
    }

    var backup: URL { file }

    /// Merges: imported entries win, nothing already saved is dropped.
    func restore(from url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            for m in try JSONDecoder().decode([Mark].self, from: Data(contentsOf: url)) { save(m) }
        } catch { self.error = "Questo file non è un backup di Viaggi." }
    }
}
