// Private test overlay. Uses LocalDevVPN's documented app-to-app URL handlers.
// Needs real-device testing; does not change signing, provisioning or app limits.
#if !os(tvOS)
@MainActor
final class SSAutoVPNRefresh: ObservableObject {
    static let shared = SSAutoVPNRefresh()
    private static let enabledKey = "SSAutoVPNRefresh.enabled"
    private static let pendingKey = "SSAutoVPNRefresh.pendingStop"
    private static let attemptKey = "SSAutoVPNRefresh.lastAutoAttempt"

    @Published private(set) var enabled = UserDefaults.standard.bool(forKey: SSAutoVPNRefresh.enabledKey)
    @Published private(set) var busy = false
    @Published private(set) var status = "Chưa chạy"
    @Published private(set) var pendingCleanup = UserDefaults.standard.object(forKey: SSAutoVPNRefresh.pendingKey) != nil
    private let defaults = UserDefaults.standard

    func setEnabled(_ value: Bool) {
        enabled = value
        defaults.set(value, forKey: Self.enabledKey)
    }

    // The default LocalDevVPN interface is 10.7.*. Also honor a configured local address.
    private var localTunnelPresent: Bool {
        let configuredInterface = ConnectionConfig.shared.tunnelIfaceIp
        return Minimuxer.shared.network.activeInterfaces.contains { info in
            info.name.lowercased().hasPrefix("utun") &&
            (info.ip.hasPrefix("10.7.") || (configuredInterface != nil && info.ip == configuredInterface))
        }
    }

    private func ready() -> Bool {
        guard localTunnelPresent else { return false }
        let config = ConnectionConfig.shared
        let peers: [String?] = [config.overrideTunnelPeerIp, config.tunnelPeerIp, "10.7.0.1"]
        let peer = peers
            .compactMap { $0 }.first { !$0.isEmpty } ?? "10.7.0.1"
        return Minimuxer.shared.core.testDeviceConnection(ifaddr: peer, timeout: 200)
    }

    private func openVPN(_ action: String) async -> Bool {
        guard UIApplication.shared.applicationState == .active,
              let url = URL(string: "localdevvpn://\(action)?scheme=sidestore"),
              UIApplication.shared.canOpenURL(url) else { return false }
        return await withCheckedContinuation { continuation in
            UIApplication.shared.open(url, options: [:]) { opened in
                continuation.resume(returning: opened)
            }
        }
    }

    // The VPN callback may return before the tunnel is ready. Poll actual readiness.
    private func waitForForegroundAndTunnel(connected: Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(25)
        repeat {
            if UIApplication.shared.applicationState == .active {
                if connected ? ready() : !localTunnelPresent { return true }
            }
            try? await Task.sleep(nanoseconds: 500_000_000)
        } while Date() < deadline
        return false
    }

    private func rememberStop() {
        defaults.set(Date(), forKey: Self.pendingKey)
        pendingCleanup = true
    }

    private func clearStop() {
        defaults.removeObject(forKey: Self.pendingKey)
        pendingCleanup = false
    }

    private func stopOwnedVPN() async -> Bool {
        guard pendingCleanup else { return true }
        status = "Đang ngắt LocalDevVPN…"
        // Always ask the VPN to stop, even when the tunnel has not appeared yet:
        // a start attempt may still be pending.
        let requested = await openVPN("disable")
        guard requested, await waitForForegroundAndTunnel(connected: false) else {
            status = "Chưa xác nhận VPN đã tắt. Dùng nút Ngắt VPN hoặc kiểm tra LocalDevVPN."
            return false
        }
        clearStop()
        return true
    }

    func foregroundDidActivate() {
        guard !busy, enabled || pendingCleanup else { return }
        // Restore cleanup after SideStore's own reinstall terminates its process.
        if pendingCleanup {
            if let started = defaults.object(forKey: Self.pendingKey) as? Date,
               Date().timeIntervalSince(started) < 900 {
                Task { await recover() }
            } else {
                status = "Phiên VPN cũ chưa được xác nhận. Kiểm tra VPN hoặc nhấn Ngắt VPN."
            }
            return
        }
        guard enabled else { return }
        Task { await run(automatic: true) }
    }

    func recover() async {
        guard !busy, pendingCleanup, !AppManager.shared.isActivelyManagingAnyApp else { return }
        busy = true
        defer { busy = false }
        if !localTunnelPresent {
            clearStop()
            status = "VPN đã ngắt."
        } else if await stopOwnedVPN() {
            status = "Đã ngắt VPN của phiên trước. Kết quả gia hạn xem tại My Apps."
        }
    }

    func run(automatic: Bool) async {
        guard !busy else { return }
        guard !pendingCleanup else {
            status = "Hãy hoàn tất ngắt VPN của phiên trước."
            return
        }
        busy = true
        defer { busy = false }

        if automatic {
            // Avoid repeated attempts caused by the return from the VPN app.
            let last = defaults.object(forKey: Self.attemptKey) as? Date
            if let last = last, Date().timeIntervalSince(last) < 900 { return }
            for _ in 0..<20 {
                if DatabaseManager.shared.isStarted { break }
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
        }

        guard UIApplication.shared.applicationState == .active else { return }
        guard DatabaseManager.shared.isStarted, AuthManager.shared.isAuthenticated else {
            status = "Mở SideStore và đăng nhập Apple ID trước."
            return
        }
        guard !AppManager.shared.isActivelyManagingAnyApp else {
            status = "SideStore đang xử lý ứng dụng khác."
            return
        }
        guard ConnectionConfig.shared.useLocalVPN else {
            status = "Chọn kết nối Local VPN trong SideStore trước."
            return
        }
        guard !UserDefaults.standard.isCellularRefreshEnabled else {
            status = "Tắt Cellular Refresh trong User Customizations để không gọi Phím tắt."
            return
        }

        let context = DatabaseManager.shared.viewContext
        let allApps = InstalledApp.fetchAppsForRefreshingAll(in: context)
        let threshold = Date().addingTimeInterval(3 * 24 * 60 * 60)
        let apps = automatic ? allApps.filter { $0.expirationDate <= threshold } : allApps
        guard !apps.isEmpty else {
            status = automatic ? "Không có ứng dụng hết hạn trong 3 ngày tới." : "Không có ứng dụng cần gia hạn."
            return
        }
        if automatic { defaults.set(Date(), forKey: Self.attemptKey) }

        // No claim of ownership when a suitable VPN already exists.
        let hadTunnel = localTunnelPresent
        if !hadTunnel {
            status = "Đang bật LocalDevVPN…"
            rememberStop()
            guard await openVPN("enable") else {
                clearStop()
                status = "Không mở được LocalDevVPN. Cài app và cấp quyền VPN trước."
                return
            }
        }

        guard await waitForForegroundAndTunnel(connected: true) else {
            if !hadTunnel {
                let stopped = await stopOwnedVPN()
                if stopped { status = "Không kết nối được VPN; đã yêu cầu ngắt VPN." }
            } else {
                status = "VPN có sẵn nhưng chưa kết nối được dịch vụ SideStore."
            }
            return
        }

        guard !AppManager.shared.isActivelyManagingAnyApp else {
            if !hadTunnel { _ = await stopOwnedVPN() }
            if !pendingCleanup { status = "Đã có tác vụ cài/gia hạn khác; thử lại sau." }
            return
        }

        status = "Đang gia hạn \(apps.count) ứng dụng…"
        // Use SideStore's original refresh pipeline. The original app list puts
        // SideStore last because refreshing SideStore may terminate this process.
        // Persisted pendingCleanup survives that termination.
        let message = await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
            do {
                _ = try AppManager.shared.backgroundRefresh(apps, presentsNotifications: true) { result in
                    switch result {
                    case .failure(let error):
                        continuation.resume(returning: "Lỗi gia hạn: " + error.localizedDescription)
                    case .success(let results):
                        var ok = 0
                        var failed = 0
                        for entry in results.values {
                            switch entry {
                            case .success: ok += 1
                            case .failure: failed += 1
                            }
                        }
                        continuation.resume(returning: "Gia hạn: \(ok) thành công, \(failed) lỗi.")
                    }
                }
            } catch {
                continuation.resume(returning: "Lỗi gia hạn: " + error.localizedDescription)
            }
        }

        if !hadTunnel {
            if await stopOwnedVPN() {
                status = message + " Đã ngắt LocalDevVPN."
            } else {
                status = message + " Chưa xác nhận VPN đã ngắt; kiểm tra LocalDevVPN."
            }
        } else {
            status = message + " Giữ nguyên VPN có sẵn."
        }
        if let presenter = UIApplication.shared.topViewController() {
            ToastView(text: status, detailText: nil).show(in: presenter)
        }
    }
}

@MainActor
struct SSAutoVPNRefreshView: View {
    @ObservedObject private var controller = SSAutoVPNRefresh.shared
    @State private var backgroundEnabled = UserDefaults.standard.isBackgroundRefreshEnabled

    var body: some View {
        List {
            Section {
                Toggle("Tự gia hạn chạy nền", isOn: $backgroundEnabled)
                    .onChange(of: backgroundEnabled) { enabled in
                        UserDefaults.standard.isBackgroundRefreshEnabled = enabled
                    }
                    .disabled(controller.busy)
                Toggle("Tự gia hạn khi mở SideStore", isOn: Binding(
                    get: { controller.enabled }, set: { controller.setEnabled($0) }
                ))
                .disabled(controller.busy)
                SwiftUI.Button("Bật VPN – Gia hạn – Tắt VPN") {
                    Task { await controller.run(automatic: false) }
                }
                .disabled(controller.busy || controller.pendingCleanup)
                if controller.pendingCleanup {
                    SwiftUI.Button("Ngắt VPN của phiên trước") {
                        Task { await controller.recover() }
                    }
                    .disabled(controller.busy)
                }
                if controller.busy { ProgressView() }
                Text(controller.status).font(.footnote)
            } header: {
                Text("AUTO VPN REFRESH")
            } footer: {
                Text("Cần LocalDevVPN đã cấp quyền và Wi-Fi. Tắt Cellular Refresh để không dùng Phím tắt. Chế độ tự động chỉ chạy ứng dụng còn tối đa 3 ngày khi SideStore mở. VPN có sẵn sẽ được giữ nguyên; LocalDevVPN có thể thay thế VPN khác. Nếu SideStore tự gia hạn làm app đóng, mở lại để hoàn tất ngắt VPN. Chạy nền và thông báo khi khóa màn hình cần Wi-Fi và VPN đã bật; iOS quyết định thời điểm chạy. Không thể tự mở app VPN từ nền.")
            }
        }
        .navigationTitle("Auto VPN Refresh")
    }
}
#endif
