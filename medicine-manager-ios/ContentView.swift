import SwiftUI

struct ContentView: View {
    @State private var status: String = ""
    @State private var isLoading: Bool = false
    @State private var events: [PatientTodayResponse.DoseEvent] = []
    @State private var toast: Toast? = nil

    @AppStorage("isPaired") private var isPaired: Bool = false

    // ✅ 追加：今日の一覧では「済」を隠す（デフォルトON）
    @AppStorage("hideTakenOnToday") private var hideTakenOnToday: Bool = true

    private let api = APIClient()

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 14) {
                    header

                    // ✅ 追加：未服薬があるときだけ、最上部に赤い注意カード
                    if missedCount > 0 {
                        missedAlertCard
                    }

                    todayCard

                    Spacer(minLength: 12)
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 24)
            }
            .background(Color(UIColor.systemGroupedBackground))
            .navigationTitle("おくすり")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                NavigationLink {
                    SettingsView(events: $events, status: $status, isLoading: $isLoading)
                } label: {
                    Image(systemName: "gearshape.fill")
                }
            }
            .task {
                // 起動時に一度同期（ペアリング済みの場合のみ）
                if isPaired {
                    await syncToday()
                }
            }
            .overlay {
                if isLoading { loadingOverlay }
            }
            // ✅ これを追加：トースト表示（上部に重ねる）
            .overlay(alignment: .top) {
                if let toast {
                    ToastBanner(toast: toast) {
                        self.toast = nil
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(999)
                }
            }
            .animation(.easeOut(duration: 0.2), value: toast)
        }
    }

    // MARK: - Derived

    private var missedCount: Int {
        events.filter { $0.status == "missed" }.count
    }

    private var takenCount: Int {
        events.filter { $0.status == "taken" }.count
    }

    private func statusWeight(_ s: String) -> Int {
        switch s {
        case "missed": return 0
        case "planned": return 1
        case "skipped": return 2
        case "taken": return 3
        default: return 9
        }
    }

    // ✅ 今日の表示用（済を非表示 + 状態優先 + 時刻順）
    private var visibleEvents: [PatientTodayResponse.DoseEvent] {
        let filtered = events.filter { ev in
            if hideTakenOnToday { return ev.status != "taken" }
            return true
        }

        return filtered.sorted { a, b in
            let wa = statusWeight(a.status)
            let wb = statusWeight(b.status)
            if wa != wb { return wa < wb }

            let da = DateUtil.parseISO(a.plannedAt) ?? .distantFuture
            let db = DateUtil.parseISO(b.plannedAt) ?? .distantFuture
            return da < db
        }
    }

    // MARK: - UI

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("今日の予定")
                .font(.title2).bold()

            Text(isPaired ? "必要なときだけ「今日の予定を同期」してください。" : "まず設定でペアリングしてください。")
                .font(.body)
                .foregroundColor(.secondary)

            if !status.isEmpty {
                Text(status)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 4)
    }

    // ✅ 追加：未服薬があるときだけ出す赤い注意カード（既存UI崩さず）
    private var missedAlertCard: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.title3)
                .foregroundColor(.red)

            VStack(alignment: .leading, spacing: 4) {
                Text("未服薬があります")
                    .font(.headline)
                    .foregroundColor(.red)

                Text("飲めたものは「飲んだ」を押してください。")
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                Text("未服薬：\(missedCount)件")
                    .font(.subheadline).bold()
                    .foregroundColor(.primary)
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.red.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.red.opacity(0.25), lineWidth: 1)
        )
    }

    private var todayCard: some View {
        Card(title: "今日") {
            VStack(alignment: .leading, spacing: 12) {
                Button {
                    Task { await syncToday() }
                } label: {
                    Text(isLoading ? "同期中…" : "今日の予定を同期")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(isLoading || !isPaired)

                // ✅ 追加：済を非表示トグル（既存UI崩さず）
                if isPaired && !events.isEmpty {
                    Toggle(isOn: $hideTakenOnToday) {
                        HStack {
                            Text("服用済は非表示")
                            Spacer()
                            if takenCount > 0 && hideTakenOnToday {
                                Text("服用済 \(takenCount)件")
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .toggleStyle(.switch)
                }

                if !isPaired {
                    Text("設定（⚙️）からペアリングしてください。")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                } else if events.isEmpty {
                    Text("予定がありません（家族側で薬とスケジュールを登録してください）")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                } else if visibleEvents.isEmpty {
                    Text("今日はすべて済です。おつかれさまでした。")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                } else {
                    VStack(spacing: 10) {
                        ForEach(visibleEvents, id: \.id) { ev in
                            DoseEventCard(
                                ev: ev,
                                onTake: {
                                    Task { await take(ev.id) }
                                }
                            )
                        }
                    }
                    .padding(.top, 4)
                }
            }
        }
    }

    private var loadingOverlay: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(spacing: 10) {
                ProgressView()
                Text("処理中…")
                    .font(.headline)
                    .foregroundColor(.primary)
            }
            .padding(16)
            // ✅ ダークモード対応：白固定をやめる
            .background(Color(UIColor.systemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .shadow(radius: 10)
        }
    }

    // MARK: - Actions

    private func syncToday() async {
        guard isPaired else {
            showToast(.warning, "まずペアリングしてください")
            return
        }
        isLoading = true
        defer { isLoading = false }

        do {
            let res = try await api.fetchToday()
            events = res.doseEvents

            // 通知を組み直す（全消し→再登録）
            NotificationScheduler.shared.clearAllPending()
            NotificationScheduler.shared.scheduleDoseNotifications(events: res.doseEvents)

            showToast(.success, "同期しました（\(res.doseEvents.count)件）")
        } catch {
            showToast(.error, "同期に失敗しました：\(error.localizedDescription)")
        }
    }

    private func take(_ doseEventId: String) async {
        isLoading = true
        defer { isLoading = false }

        do {
            let updated = try await api.takeDose(doseEventId: doseEventId)

            // 画面上の状態を即反映
            if let idx = events.firstIndex(where: { $0.id == doseEventId }) {
                events[idx] = updated
            }

            // 該当通知も消す（念のため）
            NotificationScheduler.shared.cancelDoseNotification(doseEventId: doseEventId)

            showToast(.success, "服用を記録しました")
        } catch {
            showToast(.error, "記録に失敗しました：\(error.localizedDescription)")
        }
    }

    @MainActor
    private func showToast(_ kind: Toast.Kind, _ message: String) {
        toast = Toast(kind: kind, message: message)

        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if toast?.message == message {
                toast = nil
            }
        }
    }
}

// MARK: - Components

private struct Card<Content: View>: View {
    let title: String
    let content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)
                .foregroundColor(.primary)

            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(UIColor.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

private struct DoseEventCard: View {
    let ev: PatientTodayResponse.DoseEvent
    let onTake: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(timeText(ev.plannedAt))
                    .font(.title2).bold()
                Spacer()
                StatusPill(status: ev.status)
            }

            Text(ev.schedule.medication.name)
                .font(.title3).bold()

            if let inst = ev.schedule.medication.instructions, !inst.isEmpty {
                Text(inst)
                    .font(.body)
                    .foregroundColor(.secondary)
            }

            let isDone = (ev.status == "taken")
            Button {
                onTake()
            } label: {
                Text(isDone ? "済（飲みました）" : "飲んだ")
                    .font(.title3).bold()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16) // 大きめ
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(isDone)
            .opacity(isDone ? 0.6 : 1.0)
        }
        .padding(14)
        // ✅ ダークモード対応：白固定をやめる
        .background(Color(UIColor.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color(UIColor.separator).opacity(0.25), lineWidth: 1)
        )
    }

    private func timeText(_ iso: String) -> String {
        let d = DateUtil.parseISO(iso) ?? Date()
        return DateUtil.toJstHHmm(d)
    }
}

private struct StatusPill: View {
    let status: String

    var body: some View {
        let (label, color) = map(status)
        Text(label)
            .font(.subheadline).bold()
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(color.opacity(0.15))
            .foregroundColor(color)
            .clipShape(Capsule())
    }

    private func map(_ s: String) -> (String, Color) {
        switch s {
        case "taken": return ("済", .green)
        case "missed": return ("未服薬", .red)
        case "skipped": return ("スキップ", .blue)
        default: return ("予定", .gray)
        }
    }
}

// ✅ 追加：トースト表示用View（UIを変えずに「表示」だけ足す）
private struct ToastBanner: View {
    let toast: Toast
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: toast.iconName)
                .font(.headline)
                .foregroundColor(toast.tint)

            Text(toast.message)
                .font(.subheadline).bold()
                .foregroundColor(.primary)
                .lineLimit(2)

            Spacer(minLength: 0)

            Button {
                onDismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.bold))
                    .foregroundColor(.secondary)
                    .padding(8)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 12)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color(UIColor.separator).opacity(0.25), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.12), radius: 10, x: 0, y: 6)
        .onTapGesture { onDismiss() }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Toast model (そのまま)

struct Toast: Equatable {
    enum Kind {
        case success
        case error
        case warning
        case info
    }

    let kind: Kind
    let message: String

    var tint: Color {
        switch kind {
        case .success: return .green
        case .error: return .red
        case .warning: return .orange
        case .info: return .blue
        }
    }

    var iconName: String {
        switch kind {
        case .success: return "checkmark.circle.fill"
        case .error: return "xmark.octagon.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .info: return "info.circle.fill"
        }
    }
}
