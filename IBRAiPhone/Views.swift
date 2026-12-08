import SwiftUI
import UIKit

let IBRA_RED = Color(red: 0.902, green: 0, blue: 0.071)

// MARK: - shared bits

struct AppIcon: View {
    let app: CatalogApp
    var size: CGFloat = 60
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 1, green: 0.16, blue: 0.23), Color(red: 0.69, green: 0, blue: 0.05)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Text(String(app.name.trimmingCharacters(in: .whitespaces).prefix(1)))
                .font(.system(size: size * 0.42, weight: .heavy)).foregroundColor(.white)
            if let s = app.icon, let u = URL(string: s) {
                AsyncImage(url: u) { img in img.resizable().scaledToFill() } placeholder: { Color.clear }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.23, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: size * 0.23, style: .continuous).stroke(Color.primary.opacity(0.08)))
    }
}

struct ActionButton: View {
    let title: String
    var tonal = false
    var muted = false
    var big = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: big ? 17 : 14, weight: .bold))
                .lineLimit(1)
                .padding(.horizontal, big ? 24 : 16)
                .padding(.vertical, big ? 13 : 8)
                .frame(minWidth: big ? 0 : 84)
                .frame(maxWidth: big ? .infinity : nil)
                .foregroundColor(muted ? .secondary : tonal ? IBRA_RED : .white)
                .background(muted ? Color.secondary.opacity(0.15) : tonal ? IBRA_RED.opacity(0.12) : IBRA_RED)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Opens the iOS share sheet so the person picks their signing app (ESign, Feather, Scarlet…).
func shareFile(_ url: URL) {
    guard let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene,
          var top = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController else { return }
    while let p = top.presentedViewController { top = p }
    let vc = UIActivityViewController(activityItems: [url], applicationActivities: nil)
    if let pop = vc.popoverPresentationController {
        pop.sourceView = top.view
        pop.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
        pop.permittedArrowDirections = []
    }
    top.present(vc, animated: true)
}

func openURL(_ s: String) { if let u = URL(string: s) { UIApplication.shared.open(u) } }

func platformNames(_ list: [String]?) -> String {
    let ar = ["android": "أندرويد", "windows": "ويندوز", "ios": "آيفون", "mac": "ماك", "linux": "لينكس"]
    let en = ["android": "Android", "windows": "Windows", "ios": "iPhone", "mac": "Mac", "linux": "Linux"]
    let m = UserDefaults.standard.string(forKey: "lang") == "en" ? en : ar
    return (list ?? []).map { m[$0] ?? $0 }.joined(separator: "، ")
}

// MARK: - main screen

enum Tab: String, CaseIterable { case all, updates, taken, games, other }
struct TabItem: Identifiable { let tab: Tab; let title: String; var id: String { tab.rawValue } }

struct ContentView: View {
    @EnvironmentObject var store: Store
    @State private var tab: Tab = .all
    @State private var query = ""
    @State private var toast: String?
    @State private var showSettings = false
    @State private var showAbout = false

    var tabs: [TabItem] {
        var t = [TabItem(tab: .all, title: T("الكل")),
                 TabItem(tab: .updates, title: T("التحديثات") + (store.updates.isEmpty ? "" : " (\(store.updates.count))")),
                 TabItem(tab: .taken, title: T("المحمّلة")),
                 TabItem(tab: .games, title: T("الألعاب"))]
        if store.showOther && store.apps.contains(where: { !$0.isIPhone }) { t.append(TabItem(tab: .other, title: T("برامج الأجهزة الثانية"))) }
        return t
    }

    var list: [CatalogApp] {
        let q = query.lowercased()
        return store.apps.filter { a in
            let s = store.status(a)
            let okTab: Bool = {
                switch tab {
                case .all: return a.isIPhone
                case .updates: return s == .update
                case .taken: return s == .update || s == .done
                case .games: return a.isIPhone && ((a.category ?? "").contains("ألعاب") || (a.category ?? "").lowercased().contains("game"))
                case .other: return !a.isIPhone
                }
            }()
            let okQ = q.isEmpty || [a.name, a.description ?? "", a.repo, a.category ?? ""].contains { $0.lowercased().contains(q) }
            return okTab && okQ
        }
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 12) {
                    header
                    Button { Task { await check() } } label: {
                        HStack {
                            if store.checking { ProgressView().tint(IBRA_RED) } else { Image(systemName: "arrow.clockwise") }
                            Text(store.checking ? T("جاري البحث عن تحديثات…") : T("البحث عن تحديثات للتطبيقات")).bold()
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .foregroundColor(IBRA_RED).background(IBRA_RED.opacity(0.12)).clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain).disabled(store.checking)

                    if let me = store.selfUpdate { selfBanner(me) }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(tabs) { t in
                                Button { tab = t.tab } label: {
                                    Text(t.title).font(.subheadline.weight(.semibold))
                                        .padding(.horizontal, 14).padding(.vertical, 8)
                                        .foregroundColor(tab == t.tab ? .white : .primary)
                                        .background(tab == t.tab ? IBRA_RED : Color.secondary.opacity(0.12))
                                        .clipShape(Capsule())
                                }.buttonStyle(.plain)
                            }
                        }
                    }

                    if store.offline && store.loaded {
                        Text(T("معروض من آخر نسخة محفوظة")).font(.caption).foregroundColor(.secondary)
                    }

                    if !store.loaded {
                        Text(store.offline ? T("ماكو اتصال بالإنترنت") : T("جاري تحميل التطبيقات…")).foregroundColor(.secondary).padding(.top, 60)
                    } else if list.isEmpty {
                        Text(tab == .updates && query.isEmpty ? T("كل تطبيقاتك محدّثة ✓") : T("ماكو تطبيقات هنا")).foregroundColor(.secondary).padding(.top, 60)
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 12)], spacing: 12) {
                            ForEach(list) { a in
                                NavigationLink(destination: DetailView(app: a)) { AppCard(app: a) }.buttonStyle(.plain)
                            }
                        }
                    }

                    if tab == .all && store.loaded { SourceCard(onCopy: { flash(T("تم نسخ الرابط ✓")) }) }
                }
                .padding(.horizontal, 16).padding(.bottom, 30)
            }
            .refreshable { await store.refresh() }
            .searchable(text: $query, prompt: T("ابحث عن تطبيق…"))
            .navigationBarHidden(false)
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                    Button { showAbout = true } label: { Image(systemName: "info.circle") }
                }
            }
            .overlay(alignment: .bottom) {
                if let toast {
                    Text(toast).padding(.horizontal, 18).padding(.vertical, 12).background(.ultraThinMaterial).clipShape(Capsule()).padding(.bottom, 24)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .navigationViewStyle(.stack)
        .sheet(isPresented: $showSettings) { SettingsView(onDone: { flash($0) }) }
        .sheet(isPresented: $showAbout) { AboutView() }
        .task { await store.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: .openUpdates)) { _ in tab = .updates }
    }

    var header: some View {
        HStack(spacing: 12) {
            Image("Logo").resizable().frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 2) {
                Text("IBRA IPHONE").font(.title2.weight(.heavy))
                Text(T("كل تطبيقات IBRA PROGRAM للآيفون")).font(.caption).foregroundColor(.secondary)
            }
            Spacer()
        }
        .padding(.top, 4)
    }

    func selfBanner(_ me: CatalogApp) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(T("نسخة جديدة من IBRA IPHONE")).bold()
                Text(String(format: T("الإصدار %@ جاهز"), me.displayVersion)).font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            NavigationLink(destination: DetailView(app: me)) {
                Text(T("تحديث")).bold().foregroundColor(.white).padding(.horizontal, 16).padding(.vertical, 8).background(IBRA_RED).clipShape(Capsule())
            }
        }
        .padding(14)
        .background(IBRA_RED.opacity(0.10))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(IBRA_RED.opacity(0.6)))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    func check() async {
        let n = await store.checkNow()
        if n == nil { flash(T("ماكو اتصال بالإنترنت")) }
        else if n == 0 { flash(T("ماكو تحديثات جديدة")) }
        else { flash(String(format: T("لكيت %d تحديث"), n!)); tab = .updates }
    }

    func flash(_ s: String) {
        withAnimation { toast = s }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) { withAnimation { if toast == s { toast = nil } } }
    }
}

struct AppCard: View {
    @EnvironmentObject var store: Store
    let app: CatalogApp

    var body: some View {
        let st = store.status(app)
        let file = app.files.first
        let dl = file.flatMap { store.downloads[$0.url] }
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                AppIcon(app: app)
                VStack(alignment: .leading, spacing: 3) {
                    Text(app.name).font(.headline).lineLimit(1)
                    Text(app.description ?? app.about ?? "").font(.footnote).foregroundColor(.secondary).lineLimit(2)
                    Text(meta(st)).font(.caption2).foregroundColor(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                if st != .other { cardButton(st, file, dl) }
            }
            if case .downloading(let p) = dl { ProgressView(value: p).tint(IBRA_RED) }
            if case .failed(let m) = dl { Text(m).font(.caption).foregroundColor(IBRA_RED).lineLimit(2) }
        }
        .padding(14)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.primary.opacity(0.06)))
    }

    func meta(_ st: AppStatus) -> String {
        if st == .other { return T("متوفر لـ") + ": " + platformNames(app.platforms) }
        var m = ["v" + app.displayVersion, formatSize(app.size)].filter { !$0.isEmpty }
        if st == .update, let have = store.got[app.repo] { m.append(T("عندك") + " " + have) }
        return m.joined(separator: "  •  ")
    }

    @ViewBuilder
    func cardButton(_ st: AppStatus, _ file: IpaFile?, _ dl: DLState?) -> some View {
        if case .downloading = dl, let file {
            ActionButton(title: T("إلغاء"), tonal: true) { store.cancel(file) }
        } else if app.files.count > 1 {
            ActionButton(title: st == .update ? T("تحديث") : st == .done ? T("تم") : T("عرض"), tonal: st == .done) {}
                .allowsHitTesting(false)       // several versions: the card opens the page to choose
        } else if let file {
            ActionButton(title: st == .update ? T("تحديث") : st == .done ? T("فتح بتطبيق التوقيع") : T("تحميل"), tonal: st == .done) {
                if st == .done, case .done(let u) = dl { shareFile(u); return }
                if st == .done, FileManager.default.fileExists(atPath: store.localFile(file).path) { shareFile(store.localFile(file)); return }
                store.download(app, file) { shareFile($0) }
            }
        }
    }
}

struct SourceCard: View {
    var onCopy: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(T("المصدر لتطبيقات التوقيع"), systemImage: "link").font(.headline)
            Text(T("أضف هذا الرابط مرة وحدة بتطبيق التوقيع (ESign، Feather، Scarlet، SideStore…) — تطلع كل تطبيقاتي داخله وتتحدث لحالها."))
                .font(.footnote).foregroundColor(.secondary)
            Text(SOURCE_URL).font(.caption.monospaced()).lineLimit(2).environment(\.layoutDirection, .leftToRight)
                .padding(10).frame(maxWidth: .infinity, alignment: .leading).background(Color.secondary.opacity(0.1)).clipShape(RoundedRectangle(cornerRadius: 10))
            ActionButton(title: T("نسخ الرابط"), tonal: true) { UIPasteboard.general.string = SOURCE_URL; onCopy() }
        }
        .padding(14)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

// MARK: - app page

struct DetailView: View {
    @EnvironmentObject var store: Store
    let app: CatalogApp
    @State private var viewer: Int?

    var current: CatalogApp { store.all.first(where: { $0.repo == app.repo }) ?? app }

    var body: some View {
        let a = current
        let st = store.status(a)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 16) {
                    AppIcon(app: a, size: 100)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(a.name).font(.title2.weight(.heavy))
                        Text("IBRA PROGRAM").font(.subheadline.weight(.bold)).foregroundColor(IBRA_RED)
                        Text(sub(a, st)).font(.caption).foregroundColor(.secondary)
                    }
                }
                if let d = a.description, !d.isEmpty { Text(d).font(.body) }

                if st == .other {
                    Text(T("نسخة الآيفون مو متوفرة بعد — موجودة لـ:") + " " + platformNames(a.platforms)).foregroundColor(.secondary)
                    ActionButton(title: T("موقع تطبيقاتي"), big: true) { openURL(SITE_URL) }
                } else {
                    if a.files.count > 1 { Text(T("اختيار النسخة")).font(.headline) }
                    ForEach(a.files) { f in fileRow(a, f, st) }
                    Text(T("بعد التحميل اختار تطبيق التوقيع مالتك من القائمة حتى توقّع التطبيق وتثبته.")).font(.caption).foregroundColor(.secondary)
                }

                if let shots = a.screenshots, !shots.isEmpty {
                    Text(T("صور التطبيق")).font(.title3.bold()).padding(.top, 8)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(Array(shots.enumerated()), id: \.offset) { i, s in
                                AsyncImage(url: URL(string: s)) { img in img.resizable().scaledToFit() } placeholder: { Color.secondary.opacity(0.12) }
                                    .frame(height: 260).clipShape(RoundedRectangle(cornerRadius: 14))
                                    .onTapGesture { viewer = i }
                            }
                        }
                    }
                }

                Text(T("شرح عن التطبيق")).font(.title3.bold()).padding(.top, 8)
                Text(a.about?.isEmpty == false ? a.about! : (a.description ?? "")).foregroundColor(.secondary).textSelection(.enabled)

                if let n = a.releaseNotes, !n.isEmpty {
                    Text(T("ما الجديد بهذه النسخة")).font(.title3.bold()).padding(.top, 8)
                    Text(n).foregroundColor(.secondary).textSelection(.enabled)
                }

                Text(T("معلومات")).font(.title3.bold()).padding(.top, 8)
                VStack(alignment: .leading, spacing: 6) {
                    info(T("الإصدار"), a.displayVersion)
                    info(T("الحجم"), formatSize(a.size))
                    info(T("تاريخ النشر"), String((a.releasedAt ?? "").prefix(10)))
                    info(T("أقل نسخة iOS"), a.minOS ?? "")
                    info(T("المعرّف"), a.bundleId ?? "")
                    info(T("عندك"), store.got[a.repo] ?? "")
                    info(T("متوفر لـ"), platformNames(a.platforms))
                }
            }
            .padding(18)
        }
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: Binding(get: { viewer.map { ViewerIndex(i: $0) } }, set: { viewer = $0?.i })) { v in
            ImageViewer(urls: a.screenshots ?? [], index: v.i) { viewer = nil }
        }
    }

    func sub(_ a: CatalogApp, _ st: AppStatus) -> String {
        [a.category ?? "", st == .other ? platformNames(a.platforms) : "v" + a.displayVersion, formatSize(a.size)].filter { !$0.isEmpty }.joined(separator: "  •  ")
    }

    @ViewBuilder func info(_ k: String, _ v: String) -> some View {
        if !v.isEmpty { HStack(alignment: .top) { Text(k + ":").bold(); Text(v).foregroundColor(.secondary).textSelection(.enabled) }.font(.subheadline) }
    }

    @ViewBuilder
    func fileRow(_ a: CatalogApp, _ f: IpaFile, _ st: AppStatus) -> some View {
        let dl = store.downloads[f.url]
        let have = FileManager.default.fileExists(atPath: store.localFile(f).path)
        VStack(alignment: .leading, spacing: 8) {
            if a.files.count > 1 {
                Text(f.name).font(.subheadline.bold()).environment(\.layoutDirection, .leftToRight)
                Text(formatSize(f.size)).font(.caption).foregroundColor(.secondary)
            }
            switch dl {
            case .downloading(let p):
                ProgressView(value: p).tint(IBRA_RED)
                HStack { Text(T("جاري التحميل") + " \(Int(p * 100))%").font(.caption).foregroundColor(.secondary); Spacer()
                    ActionButton(title: T("إلغاء"), tonal: true) { store.cancel(f) } }
            case .done(let u):
                ActionButton(title: T("فتح بتطبيق التوقيع"), big: true) { shareFile(u) }
            default:
                if case .failed(let m) = dl { Text(m).font(.caption).foregroundColor(IBRA_RED) }
                if have && st == .done {
                    ActionButton(title: T("فتح بتطبيق التوقيع"), big: true) { shareFile(store.localFile(f)) }
                    ActionButton(title: T("تحميل مرة ثانية"), tonal: true, big: true) { store.download(a, f) { shareFile($0) } }
                } else {
                    ActionButton(title: st == .update ? T("تحديث") : T("تحميل"), big: true) { store.download(a, f) { shareFile($0) } }
                }
            }
        }
        .padding(a.files.count > 1 ? 12 : 0)
        .background(a.files.count > 1 ? AnyView(RoundedRectangle(cornerRadius: 14).fill(Color.secondary.opacity(0.08))) : AnyView(EmptyView()))
    }
}

struct ViewerIndex: Identifiable { let i: Int; var id: Int { i } }

struct ImageViewer: View {
    let urls: [String]
    @State var index: Int
    let close: () -> Void
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            TabView(selection: $index) {
                ForEach(Array(urls.enumerated()), id: \.offset) { i, s in
                    AsyncImage(url: URL(string: s)) { img in img.resizable().scaledToFit() } placeholder: { ProgressView() }.tag(i)
                }
            }
            .tabViewStyle(.page)
            Button(action: close) { Image(systemName: "xmark.circle.fill").font(.largeTitle).foregroundColor(.white.opacity(0.8)) }.padding()
        }
    }
}

// MARK: - settings & about

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @AppStorage("notify") var notify = true
    @AppStorage("lang") var lang = "ar"
    var onDone: (String) -> Void

    var body: some View {
        NavigationView {
            Form {
                Toggle(T("إشعار عند وجود تحديث"), isOn: $notify).tint(IBRA_RED)
                Picker(T("اللغة"), selection: $lang) {
                    Text("العربية").tag("ar")
                    Text("English").tag("en")
                }
                Section(footer: Text(T("الملفات محفوظة أيضاً بتطبيق الملفات ← IBRA IPHONE ← IPA"))) {
                    Button(T("حذف ملفات IPA المحمّلة"), role: .destructive) { store.clearFiles(); onDone(T("تم حذف الملفات")) }
                }
                Section(header: Text(T("المصدر لتطبيقات التوقيع"))) {
                    Text(SOURCE_URL).font(.caption.monospaced()).environment(\.layoutDirection, .leftToRight)
                    Button(T("نسخ الرابط")) { UIPasteboard.general.string = SOURCE_URL; onDone(T("تم نسخ الرابط ✓")) }
                }
            }
            .navigationTitle(T("الإعدادات"))
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(T("إغلاق")) { dismiss() } } }
        }
    }
}

struct AboutView: View {
    @Environment(\.dismiss) var dismiss
    var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "" }
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 14) {
                    Image("Logo").resizable().frame(width: 110, height: 110).padding(.top, 20)
                    Text("IBRA IPHONE").font(.title.weight(.heavy))
                    Text(T("الإصدار") + " " + version).font(.caption).foregroundColor(.secondary)
                    Text(T("برمجة وتطوير ابراهيم الخزرجي")).font(.headline).foregroundColor(IBRA_RED)
                    Text(T("متجر تطبيقات IBRA PROGRAM للآيفون: كل تطبيقاتي بمكان واحد مع الاسم والصورة والشرح، تحميل بضغطة وتوقيع بتطبيق التوقيع مالتك، وتنبيه من تنزل نسخة جديدة."))
                        .multilineTextAlignment(.center).foregroundColor(.secondary)
                    ActionButton(title: T("موقع تطبيقاتي"), big: true) { openURL("https://ibraprogram.netlify.app/") }
                    HStack {
                        ActionButton(title: T("تليكرام"), tonal: true, big: true) { openURL("https://t.me/ibraprogram") }
                        ActionButton(title: T("تيك توك"), tonal: true, big: true) { openURL("https://www.tiktok.com/@ibraprogram") }
                    }
                }
                .padding(20)
            }
            .navigationTitle(T("حول"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(T("إغلاق")) { dismiss() } } }
        }
    }
}
