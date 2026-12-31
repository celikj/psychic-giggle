import SwiftUI

enum SavedDataText {
    static let title = String(localized: "saved_data.title", defaultValue: "My tasks and data")
    static let note = String(localized: "saved_data.note", defaultValue: "Everything you added stays saved. It all works again when Premium starts.")
    static let openTasks = String(localized: "saved_data.open", defaultValue: "To-dos")
    static let doneTasks = String(localized: "saved_data.done", defaultValue: "Done")
    static let dailies = String(localized: "saved_data.dailies", defaultValue: "Dailies")
    static let empty = String(localized: "saved_data.empty", defaultValue: "Nothing saved yet.")
    static let export = String(localized: "saved_data.export", defaultValue: "Export a backup")
    static let manage = String(localized: "saved_data.manage", defaultValue: "Manage Subscription")
    static let close = String(localized: "saved_data.close", defaultValue: "Close")
    static func streak(_ count: Int) -> String {
        count == 1
            ? String(localized: "saved_data.streak.one", defaultValue: "1-day streak")
            : String(localized: "saved_data.streak.other", defaultValue: "\(count)-day streak")
    }
}

public struct SavedData: Equatable {
    public struct Row: Equatable, Identifiable {
        public let id: String
        public let title: String
        public let detail: String
        public let done: Bool
    }

    public let open: [Row]
    public let done: [Row]
    public let dailies: [Row]

    public static let doneLimit = 50

    public var isEmpty: Bool { open.isEmpty && done.isEmpty && dailies.isEmpty }

    public init(tasks: [ToDo], dailies list: [Daily], today: String, locale: Locale = .current) {
        func row(_ task: ToDo) -> Row {
            Row(id: task.id, title: task.title, detail: TasksFormat.fullDate(task.date, locale: locale), done: task.completed)
        }
        open = tasks.filter { !$0.completed }.sorted { $0.date < $1.date }.map(row)
        done = tasks.filter(\.completed).sorted { $0.date > $1.date }.prefix(SavedData.doneLimit).map(row)
        dailies = ItemsFormat.orderDailiesForList(list).map { daily in
            let streak = ItemRules.dailyStreak(daily, today: today)
            let parts = [daily.time.map { ItemsFormat.time($0, locale: locale) }, streak > 0 ? SavedDataText.streak(streak) : nil].compactMap { $0 }
            return Row(id: daily.id, title: [daily.emoji, daily.title].filter { !$0.isEmpty }.joined(separator: " "), detail: parts.joined(separator: " · "), done: (daily.completedDates ?? []).contains(today))
        }
    }
}

public struct SavedDataScreen: View {
    private let data: SavedData
    private let backup: URL?
    private let version: String
    private let gate: AccessGate?
    private let manageSubscription: @MainActor () -> Void
    @Environment(\.dismiss) private var dismiss

    public init(store: PersistedStore = .shared, appName: String, version: String, gate: AccessGate?, now: Date = Date(), manageSubscription: @escaping @MainActor () -> Void) {
        data = SavedData(
            tasks: store.list(ToDo.self, for: .tasks)?.items ?? [],
            dailies: store.list(Daily.self, for: .dailies)?.items ?? [],
            today: TasksFormat.localDay(now)
        )
        backup = Self.backupFile(from: store, appName: appName, now: now)
        self.version = "\(appName) \(SettingsText.version(version))"
        self.gate = gate
        self.manageSubscription = manageSubscription
    }

    static func backupFile(from store: PersistedStore, appName: String, now: Date) -> URL? {
        let saved = BlockerRules.isoString(now)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(BackupArchive.fileName(exportedAt: saved, appName: appName))
        guard let text = try? BackupArchive.text(from: store, exportedAt: saved),
              (try? text.write(to: url, atomically: true, encoding: .utf8)) != nil else { return nil }
        return url
    }

    public var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(data.isEmpty ? SavedDataText.empty : SavedDataText.note)
                        .font(.subheadline)
                        .foregroundStyle(Palette.textSecondary)
                }
                .listRowBackground(Palette.card)
                rows(SavedDataText.openTasks, data.open)
                rows(SavedDataText.dailies, data.dailies)
                rows(SavedDataText.doneTasks, data.done)
                Section {
                    if let backup, !data.isEmpty {
                        ShareLink(item: backup) { Label(SavedDataText.export, icon: "square.and.arrow.up") }
                    }
                    Button { manageSubscription() } label: {
                        Label(SavedDataText.manage, icon: "creditcard.trianglebadge.exclamationmark")
                    }
                } footer: {
                    Text(verbatim: version)
                        .foregroundStyle(Palette.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 16)
                        .testingGroupMenu(gate)
                }
                .listRowBackground(Palette.card)
            }
            .scrollContentBackground(.hidden)
            .background(Palette.groupedPage)
            .navigationTitle(SavedDataText.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { AppIcon.image("xmark") }
                        .accessibilityLabel(SavedDataText.close)
                }
            }
        }
    }

    @ViewBuilder private func rows(_ title: String, _ rows: [SavedData.Row]) -> some View {
        if !rows.isEmpty {
            Section {
                ForEach(rows) { row in
                    HStack(spacing: 12) {
                        Image(systemName: row.done ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(row.done ? AnyShapeStyle(Palette.done) : AnyShapeStyle(Palette.textTertiary))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.title)
                            if !row.detail.isEmpty {
                                Text(row.detail)
                                    .font(.caption)
                                    .foregroundStyle(Palette.textSecondary)
                            }
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(row.done ? .isSelected : [])
                }
            } header: {
                Text(title)
            }
            .listRowBackground(Palette.card)
        }
    }
}

private struct TestingGroupMenu: ViewModifier {
    let gate: AccessGate?
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .onLongPressGesture(minimumDuration: 2) {
                guard let gate else { return }
                Task {
                    guard await gate.offersTesting() else { return }
                    Haptic.success()
                    shown = true
                }
            }
            .confirmationDialog(Text(verbatim: "TestFlight only: how this phone starts"), isPresented: $shown, titleVisibility: .visible) {
                Button { gate?.chooseForTesting(.hard) } label: { Text(verbatim: "New user, needs Premium") }
                Button { gate?.chooseForTesting(.free) } label: { Text(verbatim: "New user, free plan") }
                Button { gate?.chooseForTesting(.existing) } label: { Text(verbatim: "Had the app before 1.3") }
            } message: {
                Text(verbatim: "Now: \(gate?.group?.rawValue ?? "undecided")")
            }
    }
}

extension View {
    func testingGroupMenu(_ gate: AccessGate?) -> some View {
        modifier(TestingGroupMenu(gate: gate))
    }
}
