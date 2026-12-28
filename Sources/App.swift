import SwiftUI
import MapKit
import UniformTypeIdentifiers

@main struct ViaggiApp: App {
    @State private var store = Store()
    var body: some Scene { WindowGroup { Root().environment(store) } }
}

struct Root: View {
    @Environment(Store.self) private var store
    // Launch argument "-tab N", used by the CI screenshots.
    @State private var tab = UserDefaults.standard.integer(forKey: "tab")
    var body: some View {
        @Bindable var store = store
        TabView(selection: $tab) {
            WorldMap().tabItem { Label("Mappa", systemImage: "globe.europe.africa") }.tag(0)
            Places().tabItem { Label("Luoghi", systemImage: "list.bullet") }.tag(1)
            Stats().tabItem { Label("Statistiche", systemImage: "chart.bar") }.tag(2)
        }
        .alert("Attenzione", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("OK") {}
        } message: { Text(store.error ?? "") }
    }
}

extension Country {
    var draft: Mark { Mark(id: id, name: name, iso2: iso2) }
}
extension City {
    var draft: Mark { Mark(id: id, name: name, iso2: iso2, lat: lat, lon: lon) }
}
func flag(_ iso2: String) -> String {
    iso2.count == 2 ? String(String.UnicodeScalarView(iso2.uppercased().unicodeScalars.compactMap { UnicodeScalar(127397 + $0.value) })) : "🏳️"
}

struct WorldMap: View {
    @Environment(Store.self) private var store
    @State private var editing: Mark?
    var body: some View {
        let visited = visitedCountries(store.marks, store.countries)
        let wished = Set(store.marks.filter { $0.status == .wish && !$0.isCity }.map(\.id))
        MapReader { proxy in
            Map(initialPosition: .region(MKCoordinateRegion(center: .init(latitude: 30, longitude: 12),
                                                            span: .init(latitudeDelta: 120, longitudeDelta: 120)))) {
                ForEach(Array(visited.union(wished)).sorted(), id: \.self) { id in
                    ForEach(store.shapes[id] ?? [], id: \.self) { poly in
                        MapPolygon(poly).foregroundStyle((visited.contains(id) ? Color.teal : .orange).opacity(0.45))
                    }
                }
                ForEach(store.marks.filter(\.isCity)) { m in
                    Marker(m.name, coordinate: .init(latitude: m.lat!, longitude: m.lon!))
                        .tint(m.status == .visited ? .teal : .orange)
                }
            }
            .onTapGesture { point in
                guard let c = proxy.convert(point, from: .local),
                      let country = store.countries.first(where: { $0.contains(lat: c.latitude, lon: c.longitude) })
                else { return }
                editing = store.mark(country.id) ?? country.draft
            }
        }
        .sheet(item: $editing) { Editor(mark: $0) }
    }
}

struct Places: View {
    @Environment(Store.self) private var store
    @State private var query = ""
    @State private var editing: Mark?
    @State private var importing = false

    var body: some View {
        NavigationStack {
            List {
                if query.isEmpty {
                    section("Visitati", store.marks.filter { $0.status == .visited })
                    section("Da visitare", store.marks.filter { $0.status == .wish })
                } else {
                    let q = fold(query)
                    Section("Paesi") {
                        ForEach(store.countries.filter { fold($0.name).contains(q) }) { c in
                            row(store.mark(c.id) ?? c.draft, detail: nil)
                        }
                    }
                    Section("Città") {
                        ForEach(search(query, in: store.cities), id: \.id) { c in
                            row(store.mark(c.id) ?? c.draft,
                                detail: store.countries.first { $0.iso2 == c.iso2 }?.name ?? c.iso2)
                        }
                    }
                }
            }
            .overlay {
                if query.isEmpty && store.marks.isEmpty {
                    ContentUnavailableView("Nessun luogo", systemImage: "airplane",
                                           description: Text("Cerca un paese o una città qui sopra, oppure tocca un paese sulla mappa."))
                }
            }
            .navigationTitle("Luoghi")
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Paese o città")
            .autocorrectionDisabled()
            .toolbar {
                Menu("Backup", systemImage: "ellipsis.circle") {
                    if !store.marks.isEmpty { ShareLink("Esporta", item: store.backup) }
                    Button("Importa", systemImage: "square.and.arrow.down") { importing = true }
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                if case .success(let url) = result { store.restore(from: url) }
            }
            .sheet(item: $editing) { Editor(mark: $0) }
        }
    }

    @ViewBuilder func section(_ title: String, _ marks: [Mark]) -> some View {
        if !marks.isEmpty {
            Section("\(title) (\(marks.count))") {
                ForEach(marks.sorted { $0.name < $1.name }) { row($0, detail: nil) }
                    .onDelete { i in
                        let sorted = marks.sorted { $0.name < $1.name }
                        i.map { sorted[$0].id }.forEach(store.remove)
                    }
            }
        }
    }

    func row(_ m: Mark, detail: String?) -> some View {
        Button { editing = m } label: {
            HStack {
                Text(flag(m.iso2))
                VStack(alignment: .leading) {
                    Text(m.name).foregroundStyle(.primary)
                    if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer()
                if store.mark(m.id) != nil {
                    Image(systemName: m.status == .visited ? "checkmark.circle.fill" : "star.fill")
                        .foregroundStyle(m.status == .visited ? .teal : .orange)
                        .accessibilityLabel(m.status == .visited ? "Visitato" : "Da visitare")
                }
            }
        }
    }
}

struct Editor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var mark: Mark
    var body: some View {
        NavigationStack {
            Form {
                Picker("Stato", selection: $mark.status) {
                    Text("Visitato").tag(Status.visited)
                    Text("Da visitare").tag(Status.wish)
                }.pickerStyle(.segmented)
                if mark.status == .visited {
                    Toggle("Ricordo la data", isOn: Binding(get: { mark.date != nil }, set: { mark.date = $0 ? .now : nil }))
                    if mark.date != nil {
                        DatePicker("Data", selection: Binding(get: { mark.date ?? .now }, set: { mark.date = $0 }),
                                   in: ...Date.now, displayedComponents: .date)
                    }
                    Picker("Voto", selection: $mark.rating) {
                        Text("Nessuno").tag(0)
                        ForEach(1...5, id: \.self) { Text(String(repeating: "★", count: $0)).tag($0) }
                    }
                }
                TextField("Note", text: $mark.note, axis: .vertical).lineLimit(3...8)
                if store.mark(mark.id) != nil {
                    Button("Rimuovi", role: .destructive) { store.remove(mark.id); dismiss() }
                }
            }
            .navigationTitle("\(flag(mark.iso2)) \(mark.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Salva") { store.save(mark); dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct Stats: View {
    @Environment(Store.self) private var store
    private let names = ["Europe": "Europa", "Asia": "Asia", "Africa": "Africa", "North America": "Nord America",
                         "South America": "Sud America", "Oceania": "Oceania"]
    var body: some View {
        let visited = visitedCountries(store.marks, store.countries)
        NavigationStack {
            List {
                Section("Totale") {
                    LabeledContent("Paesi e territori", value: "\(visited.count) di \(store.countries.count)")
                    LabeledContent("Città", value: "\(store.marks.filter { $0.isCity && $0.status == .visited }.count)")
                }
                Section("Continenti") {
                    ForEach(names.keys.sorted { names[$0]! < names[$1]! }, id: \.self) { key in
                        let all = store.countries.filter { $0.continent == key }
                        let n = all.filter { visited.contains($0.id) }.count
                        ProgressView(value: Double(n), total: Double(max(all.count, 1))) {
                            LabeledContent(names[key]!, value: "\(n) di \(all.count)")
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Text("Dati: GeoNames (CC BY 4.0), Natural Earth").font(.caption2).foregroundStyle(.secondary)
            }
            .navigationTitle("Statistiche")
        }
    }
}
