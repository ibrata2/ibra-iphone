import SwiftUI
import BackgroundTasks
import UserNotifications

let REFRESH_TASK = "com.ibraprogram.iphone.refresh"

/// Arabic is the default; English via settings.
func T(_ s: String) -> String {
    guard UserDefaults.standard.string(forKey: "lang") == "en" else { return s }
    return EN[s] ?? s
}

let EN: [String: String] = [
    "كل تطبيقات IBRA PROGRAM للآيفون": "All IBRA PROGRAM iPhone apps",
    "ابحث عن تطبيق…": "Search apps…",
    "البحث عن تحديثات للتطبيقات": "Check apps for updates",
    "جاري البحث عن تحديثات…": "Checking for updates…",
    "الكل": "All", "التحديثات": "Updates", "المحمّلة": "Taken", "الألعاب": "Games", "برامج الأجهزة الثانية": "Other devices",
    "تحميل": "Get", "تحديث": "Update", "إعادة": "Retry", "إلغاء": "Cancel", "عرض": "View", "تم": "Done",
    "فتح بتطبيق التوقيع": "Open in signing app", "تحميل مرة ثانية": "Download again",
    "نسخة جديدة من IBRA IPHONE": "New IBRA IPHONE version", "الإصدار %@ جاهز": "Version %@ is ready",
    "صور التطبيق": "Screenshots", "شرح عن التطبيق": "About this app", "ما الجديد بهذه النسخة": "What's new",
    "معلومات": "Information", "الإصدار": "Version", "الحجم": "Size", "تاريخ النشر": "Released",
    "أقل نسخة iOS": "Minimum iOS", "المعرّف": "Bundle ID", "متوفر لـ": "Available for", "عندك": "You have",
    "ماكو تطبيقات هنا": "No apps here", "كل تطبيقاتك محدّثة ✓": "All your apps are up to date ✓",
    "جاري تحميل التطبيقات…": "Loading apps…", "ماكو اتصال بالإنترنت": "No internet connection",
    "معروض من آخر نسخة محفوظة": "Showing the last saved list", "ماكو تحديثات جديدة": "No new updates",
    "لكيت %d تحديث": "Found %d updates",
    "تحديث جديد متوفر": "New update available", "%d تحديثات جديدة متوفرة": "%d updates available",
    "الإعدادات": "Settings", "إشعار عند وجود تحديث": "Notify about updates", "اللغة": "Language",
    "حذف ملفات IPA المحمّلة": "Delete downloaded IPA files", "تم حذف الملفات": "Files deleted",
    "إغلاق": "Close", "حول": "About",
    "برمجة وتطوير ابراهيم الخزرجي": "Developed by Ibrahim Al-Khazraji",
    "متجر تطبيقات IBRA PROGRAM للآيفون: كل تطبيقاتي بمكان واحد مع الاسم والصورة والشرح، تحميل بضغطة وتوقيع بتطبيق التوقيع مالتك، وتنبيه من تنزل نسخة جديدة.":
        "The IBRA PROGRAM store for iPhone: all my apps in one place, one-tap download to sign with your signing app, and alerts when a new version comes out.",
    "موقع تطبيقاتي": "My apps site", "تليكرام": "Telegram", "تيك توك": "TikTok",
    "المصدر لتطبيقات التوقيع": "Source for signing apps",
    "أضف هذا الرابط مرة وحدة بتطبيق التوقيع (ESign، Feather، Scarlet، SideStore…) — تطلع كل تطبيقاتي داخله وتتحدث لحالها.":
        "Add this link once in your signing app (ESign, Feather, Scarlet, SideStore…) — all my apps show up there and update by themselves.",
    "نسخ الرابط": "Copy link", "تم نسخ الرابط ✓": "Link copied ✓",
    "بعد التحميل اختار تطبيق التوقيع مالتك من القائمة حتى توقّع التطبيق وتثبته.": "After downloading, pick your signing app from the list to sign and install it.",
    "الملفات محفوظة أيضاً بتطبيق الملفات ← IBRA IPHONE ← IPA": "Files are also kept in the Files app → IBRA IPHONE → IPA",
    "جاري التحميل": "Downloading", "اختيار النسخة": "Choose a version",
    "نسخة الآيفون مو متوفرة بعد — موجودة لـ:": "No iPhone version yet — available for:",
]

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        BGTaskScheduler.shared.register(forTaskWithIdentifier: REFRESH_TASK, using: nil) { task in
            AppDelegate.schedule()
            let work = Task { @MainActor in
                await Store.shared.backgroundCheck()
                task.setTaskCompleted(success: true)
            }
            task.expirationHandler = { work.cancel() }
        }
        return true
    }

    static func schedule() {
        let r = BGAppRefreshTaskRequest(identifier: REFRESH_TASK)
        r.earliestBeginDate = Date(timeIntervalSinceNow: 4 * 3600)
        try? BGTaskScheduler.shared.submit(r)
    }

    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification, withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .sound])
    }

    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
        NotificationCenter.default.post(name: .openUpdates, object: nil)
        done()
    }
}

extension Notification.Name { static let openUpdates = Notification.Name("ibra.openUpdates") }

@main
struct IBRAiPhoneApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var store = Store.shared
    @AppStorage("lang") private var lang = "ar"
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environment(\.layoutDirection, lang == "en" ? .leftToRight : .rightToLeft)
                .environment(\.locale, Locale(identifier: lang))
                .tint(Color("AccentColor"))
                .id(lang)
                .onAppear {
                    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
                }
        }
        .onChange(of: phase) { p in
            if p == .background { AppDelegate.schedule() }
        }
    }
}
