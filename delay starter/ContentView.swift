import SwiftUI
import AppKit
import ServiceManagement
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var secondsInput: String = "15"
    @State private var remainingText: String = "已就绪"
    @State private var countdownTask: Task<Void, Never>?

    @State private var appURLs: [URL] = []
    @State private var selectedAppURL: URL?
    @State private var isTesting: Bool = false

    // 本地开关：打开本软件后是否自动开始倒数（不修改系统设置）
    @State private var autoStartOnOpen: Bool = true
    @State private var hasInitialized: Bool = false

    // 唯一修改系统设置的开关：添加本软件到开机自动启动
    @State private var launchAtLogin: Bool = false
    @State private var loginHint: String?

    private enum Keys {
        static let delaySeconds = "DelayStarter.DelaySeconds"
        static let appBookmarks = "DelayStarter.AppBookmarks"
        static let autoStartOnOpen = "DelayStarter.AutoStartOnOpen"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 顶部：剩余时间 & 延迟时间输入框 + “秒”
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 10) {
                GridRow {
                    Text("剩余时间：")
                        .gridColumnAlignment(.trailing)
                    Text(remainingText)
                        .frame(width: 150, alignment: .leading)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color(nsColor: .controlBackgroundColor))
                        .overlay(
                            Rectangle()
                                .stroke(Color(nsColor: .separatorColor), lineWidth: 1)
                        )
                }

                GridRow {
                    Text("延迟时间：")
                        .gridColumnAlignment(.trailing)
                    HStack(spacing: 6) {
                        TextField("15", text: $secondsInput)
                            .frame(width: 72)
                            .textFieldStyle(.squareBorder)
                            .onChange(of: secondsInput) { _, newValue in
                                if let value = Int(newValue.trimmingCharacters(in: .whitespaces)), value >= 0 {
                                    UserDefaults.standard.set(value, forKey: Keys.delaySeconds)
                                }
                            }

                        Text("秒")
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .center)

            // 待启动软件清单 + 底部 +/- 工具栏
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("待启动软件：")
                    Spacer()
                    Text("拖动可调整顺序")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.bottom, 6)

                List(selection: $selectedAppURL) {
                    ForEach(appURLs, id: \.self) { url in
                        Text(url.lastPathComponent)
                            .lineLimit(1)
                            .tag(url)
                    }
                    .onMove(perform: moveApps)
                }
                .listStyle(.bordered)
                .frame(height: 210)

                HStack(spacing: 0) {
                    Button(action: addApps) {
                        Image(systemName: "plus")
                            .frame(width: 28, height: 22)
                    }
                    .buttonStyle(.borderless)
                    .overlay(Rectangle().stroke(Color(nsColor: .separatorColor), lineWidth: 0.5))

                    Button(action: removeSelectedApp) {
                        Image(systemName: "minus")
                            .frame(width: 28, height: 22)
                    }
                    .buttonStyle(.borderless)
                    .disabled(selectedAppURL == nil)
                    .overlay(Rectangle().stroke(Color(nsColor: .separatorColor), lineWidth: 0.5))

                    Rectangle()
                        .fill(Color(nsColor: .controlBackgroundColor))
                        .frame(height: 22)
                        .overlay(Rectangle().stroke(Color(nsColor: .separatorColor), lineWidth: 0.5))
                }
            }

            // 选项区：打开软件后自动开始倒数 + 开机自动启动（仅后者修改系统设置）
            VStack(alignment: .leading, spacing: 6) {
                Toggle(
                    "启动本软件后自动开始倒数",
                    isOn: Binding(
                        get: { autoStartOnOpen },
                        set: { newValue in
                            autoStartOnOpen = newValue
                            UserDefaults.standard.set(newValue, forKey: Keys.autoStartOnOpen)
                        }
                    )
                )

                Toggle(
                    "添加到开机自动启动（修改系统登录项）",
                    isOn: Binding(
                        get: { launchAtLogin },
                        set: { toggleLaunchAtLogin($0) }
                    )
                )

                if let hint = loginHint {
                    HStack(spacing: 6) {
                        Text(hint)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button("打开系统设置") {
                            SMAppService.openSystemSettingsLoginItems()
                        }
                        .font(.caption)
                        .buttonStyle(.link)
                    }
                }
            }
            .padding(.top, 2)

            // 底部操作按钮：测试启动（左） -> 开始（中） -> 取消启动（右）
            HStack(spacing: 12) {
                Spacer()

                Button(isTesting ? "测试中..." : "测试启动") {
                    testLaunchApps()
                }
                .disabled(appURLs.isEmpty || isTesting)

                Button("开始") {
                    startCountdown()
                }

                Button("取消启动") {
                    cancelCountdown()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()
            }
            .padding(.top, 4)
        }
        .padding(18)
        .frame(width: 390, height: 485)
        .onAppear {
            guard !hasInitialized else {
                refreshLoginStatus()
                return
            }
            hasInitialized = true
            loadSavedSettings()
            refreshLoginStatus()
            if autoStartOnOpen {
                startCountdown()
            } else {
                remainingText = "已就绪"
            }
        }
    }

    // MARK: - 本地记忆（不修改系统设置）
    private func loadSavedSettings() {
        if let savedAutoStart = UserDefaults.standard.object(forKey: Keys.autoStartOnOpen) as? Bool {
            autoStartOnOpen = savedAutoStart
        }

        if let savedSeconds = UserDefaults.standard.object(forKey: Keys.delaySeconds) as? Int {
            secondsInput = String(max(0, savedSeconds))
        }

        guard let bookmarks = UserDefaults.standard.array(forKey: Keys.appBookmarks) as? [Data] else { return }
        var restored: [URL] = []
        var isStale = false

        for data in bookmarks {
            if let url = try? URL(
                resolvingBookmarkData: data,
                options: [.withSecurityScope],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ) {
                restored.append(url)
            }
        }
        appURLs = restored
    }

    private func saveAppBookmarks() {
        let bookmarks: [Data] = appURLs.compactMap { url in
            try? url.bookmarkData(
                options: [.withSecurityScope],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
        }
        UserDefaults.standard.set(bookmarks, forKey: Keys.appBookmarks)
    }

    // MARK: - 倒计时与启动
    private func startCountdown() {
        countdownTask?.cancel()
        let total = max(0, Int(secondsInput.trimmingCharacters(in: .whitespaces)) ?? 15)

        countdownTask = Task {
            for left in stride(from: total, through: 1, by: -1) {
                if Task.isCancelled { return }
                remainingText = "\(left) 秒"
                try? await Task.sleep(for: .seconds(1))
            }
            if !Task.isCancelled {
                remainingText = "正在启动..."
                await launchApps()
                remainingText = "已完成"
                promptQuitIfNeeded()
            }
        }
    }

    private func cancelCountdown() {
        countdownTask?.cancel()
        countdownTask = nil
        remainingText = "已取消"
    }

    private func testLaunchApps() {
        guard !isTesting else { return }
        isTesting = true

        Task {
            defer { isTesting = false }
            await launchApps()
        }
    }

    private func launchApps() async {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false

        for url in appURLs {
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            await withCheckedContinuation { continuation in
                NSWorkspace.shared.openApplication(at: url, configuration: config) { _, _ in
                    continuation.resume()
                }
            }
        }
    }

    private func promptQuitIfNeeded() {
        NSApp.activate(ignoringOtherApps: true)

        let alert = NSAlert()
        alert.messageText = "是否退出延迟启动？"
        alert.informativeText = "清单中的软件已全部启动，是否现在退出本应用？"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "退出")
        alert.addButton(withTitle: "保持打开")

        if alert.runModal() == .alertFirstButtonReturn {
            NSApp.terminate(nil)
        }
    }

    // MARK: - 清单增删与排序
    private func addApps() {
        let panel = NSOpenPanel()
        panel.title = "选择要延迟启动的应用程序"
        panel.prompt = "添加"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")

        if panel.runModal() == .OK {
            for url in panel.urls where !appURLs.contains(url) {
                appURLs.append(url)
            }
            saveAppBookmarks()
        }
    }

    private func removeSelectedApp() {
        guard let target = selectedAppURL else { return }
        appURLs.removeAll { $0 == target }
        selectedAppURL = nil
        saveAppBookmarks()
    }

    private func moveApps(from source: IndexSet, to destination: Int) {
        appURLs.move(fromOffsets: source, toOffset: destination)
        saveAppBookmarks()
    }

    // MARK: - 唯一修改系统设置：开机自动启动
    private func toggleLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            loginHint = "更新登录项失败：\(error.localizedDescription)"
        }
        refreshLoginStatus()
    }

    private func refreshLoginStatus() {
        switch SMAppService.mainApp.status {
        case .enabled:
            launchAtLogin = true
            loginHint = nil
        case .requiresApproval:
            launchAtLogin = true
            loginHint = "需要在“系统设置 > 通用 > 登录项与扩展”中允许。"
        case .notRegistered, .notFound:
            launchAtLogin = false
            loginHint = nil
        @unknown default:
            launchAtLogin = false
        }
    }
}
