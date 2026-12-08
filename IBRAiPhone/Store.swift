import Foundation
import UIKit
import UserNotifications

enum DLState: Equatable {
    case downloading(Double)
    case done(URL)
    case failed(String)
}

@MainActor
final class Store: ObservableObject {
    static let shared = Store()

    @Published var apps: [CatalogApp] = []
    @Published var all: [CatalogApp] = []
    @Published var showOther = true
    @Published var loaded = false
    @Published var offline = false
    @Published var checking = false
    @Published var downloads: [String: DLState] = [:]          // file url → state
    @Published var got: [String: String] = UserDefaults.standard.dictionary(forKey: "got") as? [String: String] ?? [:]  // repo → version taken

    private let cacheURL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("catalog.json")
    private let controlURL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("control.json")
    static var ipaFolder: URL {
        let u = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("IPA", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    var currentVersion: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0" }

    init() { loadCached() }

    // MARK: catalog

    private func apply(_ catalog: Catalog, _ control: StoreControl?) {
        let r = applyControl(catalog.apps, control)
        apps = r.shown
        all = r.all
        showOther = r.showOther
        loaded = true
    }

    func loadCached() {
        guard let d = try? Data(contentsOf: cacheURL), let c = try? JSONDecoder().decode(Catalog.self, from: d) else { return }
        let ctl = (try? Data(contentsOf: controlURL)).flatMap { try? JSONDecoder().decode(StoreControl.self, from: $0) }
        apply(c, ctl)
    }

    private func fetch(_ s: String) async throws -> Data {
        var req = URLRequest(url: URL(string: s)!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
        req.setValue("IBRA-IPHONE/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        let (d, r) = try await URLSession.shared.data(for: req)
        guard (r as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return d
    }

    func refresh() async {
        do {
            let d = try await fetch(CATALOG_URL + "?t=\(Int(Date().timeIntervalSince1970 / 60))")
            let c = try JSONDecoder().decode(Catalog.self, from: d)
            try? d.write(to: cacheURL)
            var ctl: StoreControl? = nil
            if let cd = try? await fetch(CONTROL_URL), let parsed = try? JSONDecoder().decode(StoreControl.self, from: cd) {
                ctl = parsed
                try? cd.write(to: controlURL)
            } else if let cd = try? Data(contentsOf: controlURL) {
                ctl = try? JSONDecoder().decode(StoreControl.self, from: cd)
            }
            apply(c, ctl)
            offline = false
        } catch {
            offline = true
            if !loaded { loadCached() }
        }
    }

    /// "البحث عن تحديثات للتطبيقات" — returns how many of the apps you took have a newer version.
    func checkNow() async -> Int? {
        checking = true
        defer { checking = false }
        await refresh()
        if offline { return nil }
        return updates.count
    }

    // MARK: status

    func status(_ a: CatalogApp) -> AppStatus {
        if !a.isIPhone { return .other }
        guard let have = got[a.repo] else { return .get }
        return compareVersions(have, a.displayVersion) == -1 ? .update : .done
    }

    var updates: [CatalogApp] { all.filter { $0.isIPhone && !($0.isSelf ?? false) && status($0) == .update } }

    var selfUpdate: CatalogApp? {
        guard let me = all.first(where: { $0.isSelf == true }) else { return nil }
        return compareVersions(currentVersion, me.displayVersion) == -1 ? me : nil
    }

    func markTaken(_ a: CatalogApp) {
        got[a.repo] = a.displayVersion
        UserDefaults.standard.set(got, forKey: "got")
    }

    func forget(_ a: CatalogApp) {
        got[a.repo] = nil
        UserDefaults.standard.set(got, forKey: "got")
    }

    // MARK: download

    func localFile(_ f: IpaFile) -> URL { Store.ipaFolder.appendingPathComponent(f.name) }

    func download(_ a: CatalogApp, _ f: IpaFile, then: ((URL) -> Void)? = nil) {
        if case .downloading = downloads[f.url] { return }
        guard let url = URL(string: f.url) else { return }
        downloads[f.url] = .downloading(0)
        Downloader.shared.start(url, progress: { p in
            Task { @MainActor in self.downloads[f.url] = .downloading(p) }
        }, done: { tmp, err in
            Task { @MainActor in
                guard let tmp else {
                    self.downloads[f.url] = err == nil ? nil : .failed(err?.localizedDescription ?? "")
                    return
                }
                let dest = self.localFile(f)
                try? FileManager.default.removeItem(at: dest)
                do {
                    try FileManager.default.moveItem(at: tmp, to: dest)
                    self.downloads[f.url] = .done(dest)
                    self.markTaken(a)
                    then?(dest)
                } catch {
                    self.downloads[f.url] = .failed(error.localizedDescription)
                }
            }
        })
    }

    func cancel(_ f: IpaFile) {
        if let u = URL(string: f.url) { Downloader.shared.cancel(u) }
        downloads[f.url] = nil
    }

    /// Deletes the downloaded .ipa files (space), keeps the version list.
    func clearFiles() {
        try? FileManager.default.removeItem(at: Store.ipaFolder)
        downloads = [:]
    }

    // MARK: background

    func backgroundCheck() async {
        let before = Set(updates.map { $0.repo + ($0.displayVersion) })
        await refresh()
        let now = updates
        let fresh = now.filter { !before.contains($0.repo + $0.displayVersion) }
        let key = now.map { $0.repo + $0.displayVersion }.joined(separator: ",")
        let last = UserDefaults.standard.string(forKey: "lastNotified") ?? ""
        guard !fresh.isEmpty || (!now.isEmpty && key != last) else { return }
        UserDefaults.standard.set(key, forKey: "lastNotified")
        guard UserDefaults.standard.object(forKey: "notify") as? Bool ?? true else { return }
        let c = UNMutableNotificationContent()
        c.title = now.count == 1 ? T("تحديث جديد متوفر") : String(format: T("%d تحديثات جديدة متوفرة"), now.count)
        c.body = now.map { $0.name }.joined(separator: "، ")
        c.sound = .default
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "updates", content: c, trigger: nil))
    }
}

/// Classic download task with progress (works on every iOS version).
final class Downloader: NSObject, URLSessionDownloadDelegate {
    static let shared = Downloader()
    private lazy var session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
    private var handlers: [Int: (progress: (Double) -> Void, done: (URL?, Error?) -> Void)] = [:]
    private var byURL: [URL: URLSessionDownloadTask] = [:]
    private let lock = NSLock()

    func start(_ url: URL, progress: @escaping (Double) -> Void, done: @escaping (URL?, Error?) -> Void) {
        var req = URLRequest(url: url)
        req.setValue("IBRA-IPHONE", forHTTPHeaderField: "User-Agent")
        let t = session.downloadTask(with: req)
        lock.lock(); handlers[t.taskIdentifier] = (progress, done); byURL[url] = t; lock.unlock()
        t.resume()
    }

    func cancel(_ url: URL) {
        lock.lock(); let t = byURL[url]; lock.unlock()
        t?.cancel()
    }

    func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didWriteData _: Int64, totalBytesWritten w: Int64, totalBytesExpectedToWrite e: Int64) {
        guard e > 0 else { return }
        lock.lock(); let h = handlers[t.taskIdentifier]; lock.unlock()
        h?.progress(Double(w) / Double(e))
    }

    func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        lock.lock(); let h = handlers[t.taskIdentifier]; lock.unlock()
        // the temp file disappears when this returns — keep a copy first
        let keep = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".ipa")
        do {
            if let code = (t.response as? HTTPURLResponse)?.statusCode, code != 200 { throw URLError(.badServerResponse) }
            try FileManager.default.moveItem(at: location, to: keep)
            h?.done(keep, nil)
        } catch { h?.done(nil, error) }
        lock.lock(); handlers[t.taskIdentifier] = nil; lock.unlock()
    }

    func urlSession(_ s: URLSession, task t: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock(); let h = handlers.removeValue(forKey: t.taskIdentifier)
        if let u = t.originalRequest?.url { byURL[u] = nil }
        lock.unlock()
        if let error {
            let cancelled = (error as NSError).code == NSURLErrorCancelled
            h?.done(nil, cancelled ? nil : error)
        }
    }
}
