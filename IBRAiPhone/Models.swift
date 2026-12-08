import Foundation

let CATALOG_URL = "https://raw.githubusercontent.com/ibrata2/ibra-iphone/catalog/catalog.json"
let SOURCE_URL = "https://raw.githubusercontent.com/ibrata2/ibra-iphone/catalog/source.json"
let CONTROL_URL = "https://ibraprogram.netlify.app/api/iphone-store"
let SITE_URL = "https://ibraprogram.netlify.app/"

struct IpaFile: Codable, Hashable, Identifiable {
    var name: String
    var url: String
    var size: Int64?
    var id: String { url }
}

struct CatalogApp: Codable, Identifiable, Hashable {
    var repo: String
    var kind: String?
    var name: String
    var description: String?
    var about: String?
    var category: String?
    var version: String?
    var versionName: String?
    var build: String?
    var bundleId: String?
    var minOS: String?
    var size: Int64?
    var icon: String?
    var screenshots: [String]?
    var releaseNotes: String?
    var releasedAt: String?
    var platforms: [String]?
    var ipas: [IpaFile]?
    var isSelf: Bool?

    var id: String { repo }
    var isIPhone: Bool { kind == "ios" }
    var displayVersion: String {
        let v = (versionName?.isEmpty == false ? versionName : version) ?? ""
        return v.hasPrefix("v") || v.hasPrefix("V") ? String(v.dropFirst()) : v
    }
    var files: [IpaFile] { ipas ?? [] }

    enum CodingKeys: String, CodingKey {
        case repo, kind, name, description, about, category, version, versionName, build, bundleId, minOS, size, icon,
             screenshots, releaseNotes, releasedAt, platforms, ipas
        case isSelf = "self"
    }
}

struct Catalog: Codable {
    var generatedAt: String?
    var site: String?
    var apps: [CatalogApp]
}

struct AppControl: Codable {
    var visible: Bool?
    var featured: Bool?
    var order: Int?
    var name: String?
    var description: String?
    var about: String?
    var icon: String?
    var category: String?
}

struct StoreControl: Codable {
    var autoPublish: Bool?
    var showOther: Bool?
    var updatedAt: String?
    var apps: [String: AppControl]?
}

enum AppStatus { case get, update, done, other }

/// Applies the control panel: hidden apps, new apps waiting for approval, names / pictures / order.
func applyControl(_ apps: [CatalogApp], _ control: StoreControl?) -> (shown: [CatalogApp], all: [CatalogApp], showOther: Bool) {
    guard let control, control.updatedAt?.isEmpty == false else { return (apps, apps, true) }
    let ctl = control.apps ?? [:]
    let showOther = control.showOther ?? true
    let all = apps.map { a -> CatalogApp in
        guard let c = ctl[a.repo] else { return a }
        var b = a
        if let v = c.name, !v.isEmpty { b.name = v }
        if let v = c.description, !v.isEmpty { b.description = v }
        if let v = c.about, !v.isEmpty { b.about = v }
        if let v = c.icon, v.hasPrefix("https://") { b.icon = v }
        if let v = c.category, !v.isEmpty { b.category = v }
        return b
    }
    var index: [String: Int] = [:]
    for (i, a) in apps.enumerated() { index[a.repo] = i }
    let shown = all.filter { a in
        let on = ctl[a.repo].map { $0.visible ?? true } ?? (control.autoPublish ?? false)
        return on && (a.isIPhone || showOther)
    }.sorted { x, y in
        let fx = ctl[x.repo]?.featured == true, fy = ctl[y.repo]?.featured == true
        if fx != fy { return fx }
        let ox = ctl[x.repo]?.order ?? 5000 + (index[x.repo] ?? 0)
        let oy = ctl[y.repo]?.order ?? 5000 + (index[y.repo] ?? 0)
        return ox < oy
    }
    return (shown, all, showOther)
}

/// -1 a<b, 0 equal, 1 a>b, nil when unknown.
func compareVersions(_ a: String?, _ b: String?) -> Int? {
    func parts(_ s: String?) -> [Int] {
        guard let s, let r = s.range(of: #"\d+(\.\d+)*"#, options: .regularExpression) else { return [] }
        return s[r].split(separator: ".").map { Int($0) ?? 0 }
    }
    let x = parts(a), y = parts(b)
    if x.isEmpty || y.isEmpty { return nil }
    for i in 0..<max(x.count, y.count) {
        let d = (i < x.count ? x[i] : 0) - (i < y.count ? y[i] : 0)
        if d != 0 { return d > 0 ? 1 : -1 }
    }
    return 0
}

func formatSize(_ b: Int64?) -> String {
    guard let b, b > 0 else { return "" }
    return ByteCountFormatter.string(fromByteCount: b, countStyle: .file)
}
