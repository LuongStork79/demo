// Private local diagnostics prototype. No system mutations, no app-limit bypass.
// Appended to an existing SwiftUI view by apply_demo.py (no project file changes).

private struct SSResearchCapabilityProbeView: View {
    @State private var report: [String] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Kiểm tra quyền truy cập")
                    .font(.headline)
                Text("Chỉ kiểm tra bundle của ứng dụng này và vùng tạm của chính nó. Không sửa chứng chỉ, metadata hay giới hạn cài đặt.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                SwiftUI.Button("Chạy kiểm tra") {
                    report = SSResearchCapabilityProbe.run()
                }
                .buttonStyle(.borderedProminent)
                if !report.isEmpty {
                    Text(report.joined(separator: "\n"))
                        .font(.system(.footnote, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Text("Kết quả quyền ghi chỉ là đánh giá của FileManager. Không phải bằng chứng sửa metadata thành công hoặc cài được ứng dụng thứ tư.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
            .padding()
        }
        .navigationTitle("App Limit Lab")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private enum SSResearchCapabilityProbe {
    static func run() -> [String] {
        let manager = FileManager.default
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let bundle = Bundle.main.bundleURL
        let profile = bundle.appendingPathComponent("embedded.mobileprovision", isDirectory: false)
        var report = [
            "App Limit Lab / read-only bundle probe",
            "iOS: \(os.majorVersion).\(os.minorVersion).\(os.patchVersion)",
            "Target iOS 26.2: \(yesNo(os.majorVersion == 26 && os.minorVersion == 2))",
            "Bundle read check: \(yesNo(manager.isReadableFile(atPath: bundle.path)))",
            "Bundle write check (estimate): \(yesNo(manager.isWritableFile(atPath: bundle.path)))",
            "App profile exists: \(yesNo(manager.fileExists(atPath: profile.path)))",
            "App profile read check: \(yesNo(manager.isReadableFile(atPath: profile.path)))",
            "App profile write check (estimate): \(yesNo(manager.isWritableFile(atPath: profile.path)))"
        ]
        // Only write to a uniquely named temporary directory owned by this app.
        // No path provided by the UI, no paths belonging to other apps, no
        // mutation of an installed app's bundle or its provisioning profile.
        let directory = manager.temporaryDirectory.appendingPathComponent("SSResearch-\(UUID().uuidString)", isDirectory: true)
        do {
            try manager.createDirectory(at: directory, withIntermediateDirectories: false)
            defer { try? manager.removeItem(at: directory) }
            let sample = directory.appendingPathComponent("probe.txt", isDirectory: false)
            let marker = Data("temporary test".utf8)
            try marker.write(to: sample, options: .withoutOverwriting)
            let actual = try Data(contentsOf: sample)
            report.append("Own temporary-file round trip: \(actual == marker ? "PASS" : "FAIL")")
        } catch {
            let problem = error as NSError
            report.append("Own temporary-file round trip: FAIL (\(problem.domain), \(problem.code))")
        }
        report.append("Erosion-specific access: NOT TESTED")
        report.append("System metadata mutation: NOT ATTEMPTED")
        report.append("Fourth-app install result: NOT TESTED")
        report.append("3-app bypass: NOT VERIFIED")
        return report
    }

    private static func yesNo(_ value: Bool) -> String {
        value ? "YES" : "NO"
    }
}
