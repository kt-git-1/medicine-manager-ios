import SwiftUI
import UserNotifications

struct SettingsView: View {
    @Binding var events: [PatientTodayResponse.DoseEvent]
    @Binding var status: String
    @Binding var isLoading: Bool

    @AppStorage("isPaired") private var isPaired: Bool = false

    @State private var code: String = ""
    @State private var notifAuthStatus: UNAuthorizationStatus = .notDetermined

    private let api = APIClient()

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                statusCard
                notificationPermissionCard
                pairingCard
                maintenanceCard

                Spacer(minLength: 12)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 24)
        }
        .background(Color(UIColor.systemGroupedBackground))
        .navigationTitle("設定")
        .navigationBarTitleDisplayMode(.large)
        .task {
            await refreshNotificationAuth()
        }
    }

    // MARK: - Cards

    private var statusCard: some View {
        Card(title: "状態") {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 10) {
                    Circle()
                        .fill(isPaired ? Color.green : Color.orange)
                        .frame(width: 10, height: 10)

                    Text(isPaired ? "ペアリング済み" : "未ペアリング")
                        .font(.headline)
                }

                if !status.isEmpty {
                    Text(status)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }

                Text("deviceToken: \(DeviceTokenStore.shared.token)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        }
    }

    private var notificationPermissionCard: some View {
        Card(title: "通知") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(permissionLabel)
                        .font(.headline)
                    Spacer()
                    Text(permissionSubLabel)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }

                if notifAuthStatus != .authorized {
                    Button {
                        requestNotificationPermission()
                    } label: {
                        Text("通知を許可する")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)

                    Text("※ iPhoneの「設定 > 通知」からも変更できます")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    Text("通知はONです。時間になったらお知らせします。")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private var pairingCard: some View {
        Card(title: "ペアリング") {
            VStack(alignment: .leading, spacing: 12) {
                if isPaired {
                    Text("すでにペアリング済みです。")
                        .font(.subheadline)
                        .foregroundColor(.secondary)

                    Button(role: .destructive) {
                        unpairLocal()
                    } label: {
                        Text("ペアリング解除（この端末）")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                } else {
                    Text("家族から渡されたコードを入力してください。")
                        .font(.body)

                    TextField("ペアリングコード", text: $code)
                        .textInputAutocapitalization(.characters)
                        .disableAutocorrection(true)
                        .textFieldStyle(.roundedBorder)
                        .font(.title3)

                    Button {
                        Task { await claim() }
                    } label: {
                        Text(isLoading ? "処理中…" : "ペアリングする")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(isLoading || code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private var maintenanceCard: some View {
        Card(title: "メンテナンス") {
            VStack(alignment: .leading, spacing: 10) {
                Button(role: .destructive) {
                    NotificationScheduler.shared.clearAllPending()
                    status = "通知予約を全削除しました"
                } label: {
                    Text("通知予約を全削除")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .disabled(isLoading)

                Text("同期し直すと、予定に合わせて通知を再作成します。")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }

    // MARK: - Actions

    private func claim() async {
        isLoading = true
        defer { isLoading = false }

        do {
            _ = try await api.claim(code: code.trimmingCharacters(in: .whitespacesAndNewlines))
            isPaired = true
            status = "ペアリング完了"
            code = ""
            // ペアリング成功後は、今日を同期して通知も作る
            await syncTodayFromSettings()
        } catch {
            status = "ペアリング失敗: \(error.localizedDescription)"
        }
    }

    private func syncTodayFromSettings() async {
        guard isPaired else { return }
        isLoading = true
        defer { isLoading = false }

        do {
            let res = try await api.fetchToday()
            events = res.doseEvents

            // 通知を組み直す（全消し→再登録）
            NotificationScheduler.shared.rescheduleDoseNotifications(events: res.doseEvents)

            status = "同期しました（\(res.doseEvents.count)件）"
        } catch {
            status = "同期失敗: \(error.localizedDescription)"
        }
    }

    private func unpairLocal() {
        // 端末側だけ解除（MVP）
        isPaired = false
        code = ""
        events = []
        NotificationScheduler.shared.clearAllPending()
        status = "ペアリングを解除しました"
    }

    // MARK: - Notification Permission

    private var permissionLabel: String {
        switch notifAuthStatus {
        case .authorized: return "許可済み"
        case .denied: return "拒否されています"
        case .notDetermined: return "未設定"
        case .provisional: return "仮許可"
        case .ephemeral: return "一時許可"
        @unknown default: return "不明"
        }
    }

    private var permissionSubLabel: String {
        notifAuthStatus == .authorized ? "ON" : "OFF"
    }

    private func refreshNotificationAuth() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        await MainActor.run {
            notifAuthStatus = settings.authorizationStatus
        }
    }

    private func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in
            Task { await refreshNotificationAuth() }
        }
    }
}

// MARK: - UI Component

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
