#if DEBUG
import NotchCore
import SwiftUI

extension SessionsModule {
    /// The module on made-up sessions. It reads no disk and runs no command.
    static func fixture(context: ModuleContext, scan: SessionScan) -> SessionsModule {
        let module = SessionsModule(
            context: context, makeReader: { FixtureReader() }, stopper: FixtureStopper(),
            now: { SnapshotScene.date },
            // Sessions with a process, and Codex's, are the clickable ones.
            appURL: { $0.pid == nil && $0.tool == .claude ? nil : URL(filePath: "/nowhere") }, open: { _ in })
        module.show(scan)
        return module
    }
}

extension SessionsModule: SnapshotProviding {
    static func snapshots(context: ModuleContext) -> [(name: String, view: AnyView)] {
        func text(_ english: String, _ arabic: String) -> String {
            SnapshotScene.text(english, arabic, context)
        }
        func session(
            _ id: Int, _ title: String?, _ state: SessionState?, _ step: SessionStep? = nil,
            tool: AgentTool = .claude, folder: String = "garden", pid: Int32? = 1, stop: SessionStop? = nil
        ) -> AgentSession {
            AgentSession(
                id: "\(id)", tool: tool, title: title, folder: folder, state: state, step: step,
                changedAt: SnapshotScene.date.addingTimeInterval(TimeInterval(-id)), pid: pid,
                stop: stop ?? (tool == .claude ? pid.map { _ in .process(pid: 500) } : nil))
        }
        func tab(_ sessions: [AgentSession], unreadable: [AgentTool] = []) -> AnyView {
            let module = SessionsModule.fixture(
                context: context, scan: SessionScan(sessions: sessions, unreadable: unreadable))
            let home = HomeModule(context: context, features: [], fixedDate: SnapshotScene.date)
            return SnapshotScene.expanded(context: context, modules: [home, module], tab: .sessions)
        }

        /// The second of two ends while the pointer holds the rows.
        func ended(_ sessions: [AgentSession]) -> AnyView {
            let module = SessionsModule.fixture(context: context, scan: SessionScan(sessions: sessions, unreadable: []))
            module.hold(true)
            module.show(SessionScan(sessions: Array(sessions.prefix(1)), unreadable: []))
            let home = HomeModule(context: context, features: [], fixedDate: SnapshotScene.date)
            return SnapshotScene.expanded(context: context, modules: [home, module], tab: .sessions)
        }

        let planner = session(
            1, text("Plan the spring planting", "خطّة الزراعة الربيعية"), .working,
            .described(text("Count the seedlings in each bed", "عدّ الشتلات في كل حوض")))
        let recipes = session(
            2, text("Sort the recipe cards", "ترتيب بطاقات الوصفات"), .working, .editing, tool: .codex,
            folder: "kitchen", pid: nil)
        let eight = [
            planner, recipes,
            session(3, text("Choose paint for the hallway", "اختيار طلاء الممر"), .waiting, folder: "house"),
            session(4, text("Draft the club newsletter", "مسودة نشرة النادي"), .waiting, folder: "club", pid: nil),
            session(5, text("Index the photo albums", "فهرسة ألبومات الصور"), .idle, folder: "photos"),
            session(6, text("Tidy the reading list", "تنظيم قائمة القراءة"), .idle, tool: .codex, folder: "books"),
            session(7, text("Compare train times", "مقارنة مواعيد القطارات"), .idle, folder: "travel"),
            session(8, text("Check the aquarium log", "مراجعة سجل الحوض"), nil, tool: .codex, folder: "fish"),
        ]
        let long = session(
            1,
            "إعادة تنظيم مكتبة الحي القديمة وفهرسة جميع الكتب حسب الموضوع والمؤلف وسنة النشر ثم إعداد تقرير مفصّل للمتطوعين",
            .working,
            .described("مراجعة قائمة الكتب المستعارة منذ العام الماضي وكتابة رسالة تذكير لكل من تأخّر في إعادتها إلى المكتبة"),
            folder: "مكتبة الحي")
        let longEnglish = session(
            2,
            "Reorganise the whole neighbourhood library by subject, author and year, then write the volunteers a report",
            .working,
            .described("Go through every book lent since last year and draft a friendly reminder for each late one"),
            folder: "a-rather-long-folder-name-for-the-library")
        let mixed = [
            session(1, "إصلاح صفحة checkout قبل الإطلاق", .working, .described("Run the tests again (محاولة ثانية)")),
            session(2, "Review ملف الأسعار (final)!", .waiting, folder: "متجر"),
            session(3, "2026: ميزانية الحديقة", .idle, tool: .codex, folder: "garden"),
        ]
        let untitled = [
            session(1, nil, .working, .searching), session(2, nil, nil, tool: .codex, folder: "kitchen"),
        ]
        /// Three rows, with one of them put into a state of stopping.
        func stopping(_ sessions: [AgentSession], _ edit: (SessionsModule) -> Void) -> AnyView {
            let module = SessionsModule.fixture(context: context, scan: SessionScan(sessions: sessions, unreadable: []))
            edit(module)
            let home = HomeModule(context: context, features: [], fixedDate: SnapshotScene.date)
            return SnapshotScene.expanded(context: context, modules: [home, module], tab: .sessions)
        }
        func confirm(_ module: SessionsModule, _ result: SessionStopResult?) {
            module.ask("1")
            module.change {
                _ = $0.confirm(now: SnapshotScene.date)
                if let result { $0.finished("1", result, now: SnapshotScene.date) }
            }
        }

        let waiting = session(
            3, text("Choose paint for the hallway", "اختيار طلاء الممر"), .waiting, folder: "house",
            stop: .background(id: "3fa94c1e"))
        let three = [planner, recipes, waiting]
        let longTitle = [longEnglish, recipes, waiting]
        let stops: [(name: String, view: AnyView)] = [
            ("sessions-stop-hover", stopping(three) { $0.hover("1", true) }),
            ("sessions-stop-asked-working", stopping(three) { $0.ask("1") }),
            ("sessions-stop-asked-waiting", stopping(three) { $0.ask("3") }),
            ("sessions-stop-asked-long", stopping(longTitle) { $0.ask("2") }),
            ("sessions-stop-asked-long-arabic", stopping([long, recipes]) { $0.ask("1") }),
            ("sessions-stop-stopping", stopping(three) { confirm($0, .requested) }),
            (
                "sessions-stop-still-running",
                stopping(three) { module in
                    confirm(module, .requested)
                    module.change {
                        $0.tick(now: SnapshotScene.date.addingTimeInterval(SessionStopRows.stoppingLimit))
                    }
                }
            ),
            ("sessions-stop-failed", stopping(three) { confirm($0, .failed) }),
            ("sessions-stop-changed", stopping(three) { confirm($0, .changed) }),
            (
                "sessions-stop-ended",
                stopping(three) { module in
                    module.ask("1")
                    module.show(SessionScan(sessions: [recipes, waiting], unreadable: []))
                }
            ),
        ]
        let contrasted = stops.map { scene in
            (
                name: scene.name.replacingOccurrences(of: "sessions-", with: "sessions-contrast-"),
                view: AnyView(scene.view.environment(\.forcedAccessibility, ForcedAccessibility(increasedContrast: true)))
            )
        }
        return stops + contrasted + [
            ("sessions-none", tab([])),
            ("sessions-one", tab([planner])),
            ("sessions-eight", tab(eight)),
            ("sessions-long", tab([long, longEnglish])),
            ("sessions-mixed", tab(mixed)),
            ("sessions-ended", ended([planner, recipes])),
            ("sessions-untitled", tab(untitled)),
            ("sessions-unreadable", tab([], unreadable: [.claude])),
            ("sessions-unreadable-one", tab([recipes], unreadable: [.claude])),
            ("sessions-unreadable-codex", tab([], unreadable: [.codex])),
            ("sessions-unreadable-both", tab([], unreadable: [.claude, .codex])),
        ]
    }
}

private nonisolated struct FixtureStopper: SessionStopping {
    func stop(_ session: AgentSession) async -> SessionStopResult { .failed }
}

private nonisolated struct FixtureReader: SessionReader {
    func read(now: Date) async -> SessionScan { SessionScan(sessions: [], unreadable: []) }
}
#endif
