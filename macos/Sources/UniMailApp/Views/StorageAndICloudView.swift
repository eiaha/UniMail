import SwiftUI
import AppKit
import UniMailCore

/// Apple System Settings-inspired Storage Location & iCloud Drive Sync workspace page.
struct StorageAndICloudView: View {
    @Bindable var viewModel: MailViewModel
    var dismissAction: (() -> Void)? = nil
    var showPageHeader: Bool = true

    @Environment(\.colorScheme) private var colorScheme
    @State private var pendingTargetDirectory: URL? = nil
    @State private var showingMigrationPrompt: Bool = false
    @State private var showingRestoreConfirm: Bool = false

    private var accentColor: Color {
        viewModel.visualVibe.accentTint(for: colorScheme)
    }

    private var formattedStorageSize: String {
        ByteCountFormatter.string(fromByteCount: viewModel.storageUsageBytes, countStyle: .file)
    }

    private var locationTag: String {
        if viewModel.isUsingICloudAsLiveDirectory { return "iCloud 主目录" }
        if viewModel.isUsingCustomStorage { return "自定义目录" }
        return "系统默认"
    }

    var body: some View {
        VStack(spacing: 0) {
            if showPageHeader {
                WorkspacePageHeader(
                    title: "存储与 iCloud 同步",
                    subtitle: "自定义本地邮件数据库目录，或将全部邮箱账号、加密凭据与数据安全备份至 iCloud 云盘",
                    icon: "externaldrive.badge.icloud",
                    iconTint: .cyan,
                    vibe: viewModel.visualVibe
                ) {
                    HStack(spacing: 8) {
                        Button {
                            showingRestoreConfirm = true
                        } label: {
                            Label("从 iCloud 恢复", systemImage: "icloud.and.arrow.down")
                                .font(.system(size: 12))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(!viewModel.isICloudDriveAvailable || viewModel.iCloudBackupSummary == nil || viewModel.isBusyStorageOperation)

                        Button {
                            Task { await viewModel.backupNowToICloud(silent: false) }
                        } label: {
                            if viewModel.isBusyStorageOperation {
                                HStack(spacing: 5) {
                                    ProgressView().controlSize(.mini)
                                    Text("处理中…")
                                }
                            } else {
                                Label("立即保存至 iCloud", systemImage: "icloud.and.arrow.up.fill")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .disabled(!viewModel.isICloudDriveAvailable || viewModel.isBusyStorageOperation)

                        if let dismissAction {
                            Button("关闭", action: dismissAction)
                                .keyboardShortcut(.cancelAction)
                        }
                    }
                }
                Divider()
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Section 1: Local Storage Location
                    VStack(alignment: .leading, spacing: 9) {
                        HStack {
                            Text("本地保存目录")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("当前占用 \(formattedStorageSize)")
                                .font(.system(size: 12, weight: .medium).monospacedDigit())
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 4)

                        SettingsGroupContainer {
                            // Row 1: Current path + Reveal in Finder
                            HStack(spacing: 14) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(accentColor.opacity(0.13))
                                        .frame(width: 34, height: 34)
                                    Image(systemName: "folder.fill")
                                        .font(.system(size: 15))
                                        .foregroundStyle(accentColor)
                                }

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 7) {
                                        Text(viewModel.activeStorageDirectory.lastPathComponent)
                                            .font(.system(size: 13.5, weight: .semibold))
                                        Text(locationTag)
                                            .font(.system(size: 10.5, weight: .medium))
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(UniTheme.subtleFill, in: Capsule())
                                    }
                                    Text(viewModel.activeStorageDirectory.abbreviatedHomePath)
                                        .font(.system(size: 11.5, design: .monospaced))
                                        .foregroundStyle(.tertiary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                        .textSelection(.enabled)
                                }

                                Spacer()

                                SubtleIconButton(
                                    systemName: "arrow.up.forward.app",
                                    size: 28,
                                    helpText: "在访达中打开当前目录"
                                ) {
                                    NSWorkspace.shared.activateFileViewerSelecting([viewModel.activeStorageDirectory])
                                }
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 14)

                            Divider().padding(.leading, 66)

                            // Row 2: Change Directory Action
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("更改保存目录")
                                        .font(.system(size: 13.5, weight: .medium))
                                    Text("切换后可选择迁移全部邮箱、加密凭据、模板与离线邮件，MCP 同步生效")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.tertiary)
                                }
                                Spacer()

                                if viewModel.isUsingCustomStorage {
                                    Button("恢复默认") {
                                        pendingTargetDirectory = StorageLocationManager.defaultApplicationSupportDirectory
                                        showingMigrationPrompt = true
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                    .disabled(viewModel.isBusyStorageOperation)
                                }

                                Button("选择目录…") {
                                    pickCustomDirectory()
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .disabled(viewModel.isBusyStorageOperation)
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 14)
                        }
                    }

                    // Section 2: iCloud Drive Sync & Backup
                    VStack(alignment: .leading, spacing: 9) {
                        HStack {
                            Text("iCloud 云盘保存")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(viewModel.isICloudDriveAvailable ? Color.green : Color.orange)
                                    .frame(width: 7, height: 7)
                                Text(viewModel.isICloudDriveAvailable ? "iCloud 云盘已就绪" : "未开启 iCloud 云盘")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, 4)

                        SettingsGroupContainer {
                            // Row 1: Backup Summary Snapshot
                            HStack(spacing: 14) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(Color.cyan.opacity(0.14))
                                        .frame(width: 34, height: 34)
                                    Image(systemName: "icloud.fill")
                                        .font(.system(size: 15))
                                        .foregroundStyle(.cyan)
                                }

                                VStack(alignment: .leading, spacing: 3) {
                                    if let summary = viewModel.iCloudBackupSummary {
                                        Text("已备份 \(summary.accountCount) 个邮箱 · \(summary.messageCount) 封邮件 · \(summary.templateCount) 套模板")
                                            .font(.system(size: 13.5, weight: .semibold))
                                        HStack(spacing: 6) {
                                            Text("上次保存：\(MailDateFormatter.fullDateTime(summary.backedUpAt))")
                                                .font(.system(size: 11.5))
                                                .foregroundStyle(.tertiary)
                                            if summary.includesEncryptedVault {
                                                Text("· 含 AES-256 加密凭据")
                                                    .font(.system(size: 11.5, weight: .medium))
                                                    .foregroundStyle(.green)
                                            }
                                        }
                                    } else {
                                        Text("尚未在 iCloud 云盘创建备份")
                                            .font(.system(size: 13.5, weight: .medium))
                                        Text("点击「立即保存至 iCloud」即可完整备份所有已添加邮箱、凭据与本地邮件数据")
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(.tertiary)
                                    }
                                }

                                Spacer()

                                if viewModel.isICloudDriveAvailable {
                                    SubtleIconButton(
                                        systemName: "arrow.up.forward.app",
                                        size: 28,
                                        helpText: "在访达中查看 iCloud Drive/UniMail"
                                    ) {
                                        let dir = StorageLocationManager.iCloudUniMailDirectory
                                        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                                        NSWorkspace.shared.activateFileViewerSelecting([dir])
                                    }
                                }
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 14)

                            Divider().padding(.leading, 66)

                            // Row 2: Auto-backup switch
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("邮箱变动时自动保存至 iCloud")
                                        .font(.system(size: 13.5, weight: .medium))
                                    Text("添加或更新邮箱账号后自动生成无损快照存入 iCloud Drive/UniMail")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.tertiary)
                                }
                                Spacer()
                                Toggle("", isOn: $viewModel.autoBackupToICloud)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                                    .controlSize(.small)
                                    .disabled(!viewModel.isICloudDriveAvailable)
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 14)

                            Divider().padding(.leading, 66)

                            // Row 3: Use iCloud Drive directly as live directory
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("直接以 iCloud 云盘作为实时主目录")
                                        .font(.system(size: 13.5, weight: .medium))
                                    Text("~/Library/Mobile Documents/com~apple~CloudDocs/UniMail")
                                        .font(.system(size: 11.5, design: .monospaced))
                                        .foregroundStyle(.tertiary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                                Spacer()
                                if viewModel.isUsingICloudAsLiveDirectory {
                                    Label("使用中", systemImage: "checkmark.circle.fill")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(.green)
                                } else {
                                    Button("设为实时目录") {
                                        pendingTargetDirectory = StorageLocationManager.iCloudUniMailDirectory
                                        showingMigrationPrompt = true
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                    .disabled(!viewModel.isICloudDriveAvailable || viewModel.isBusyStorageOperation)
                                }
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 14)
                        }
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 24)
                .frame(maxWidth: 880, alignment: .leading)
                .frame(maxWidth: .infinity)
            }

            if !showPageHeader {
                Divider()

                // Compact Footer inside macOS Settings TabView
                HStack(spacing: 10) {
                    Button {
                        showingRestoreConfirm = true
                    } label: {
                        Label("从 iCloud 恢复全部", systemImage: "icloud.and.arrow.down")
                    }
                    .buttonStyle(.bordered)
                    .disabled(!viewModel.isICloudDriveAvailable || viewModel.iCloudBackupSummary == nil || viewModel.isBusyStorageOperation)

                    Spacer()

                    Button {
                        Task { await viewModel.backupNowToICloud(silent: false) }
                    } label: {
                        if viewModel.isBusyStorageOperation {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text("正在处理…")
                            }
                        } else {
                            Label("立即保存至 iCloud", systemImage: "icloud.and.arrow.up.fill")
                                .fontWeight(.semibold)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!viewModel.isICloudDriveAvailable || viewModel.isBusyStorageOperation)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 14)
                .background(viewModel.visualVibe.chromeFill(for: colorScheme).opacity(0.65))
            }
        }
        .background(
            AmbientAuraBackdrop(
                vibe: viewModel.visualVibe,
                auraColor: accentColor
            )
            .allowsHitTesting(false)
        )
        .onAppear {
            viewModel.refreshStorageStats()
        }
        .alert("是否迁移现有邮件与邮箱数据？", isPresented: $showingMigrationPrompt, presenting: pendingTargetDirectory) { targetDir in
            Button("迁移数据并切换（推荐）") {
                Task {
                    await viewModel.switchStorageDirectory(to: targetDir, migrateExisting: true)
                }
            }
            Button("仅切换目录（不迁移）") {
                Task {
                    await viewModel.switchStorageDirectory(to: targetDir, migrateExisting: false)
                }
            }
            Button("取消", role: .cancel) {}
        } message: { targetDir in
            Text("新目录：\(targetDir.abbreviatedHomePath)\n\n选择「迁移数据并切换」会将当前全部已添加邮箱、加密凭据、模板和离线邮件完整复制过去；选择「仅切换目录」则会直接加载新目录的数据。")
        }
        .alert("确认从 iCloud 恢复全部数据？", isPresented: $showingRestoreConfirm) {
            Button("立即恢复并覆盖当前数据", role: .destructive) {
                Task { await viewModel.restoreNowFromICloud() }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将从 iCloud Drive/UniMail 恢复全部已添加邮箱账号、加密凭据、发送模板与本地邮件库，并替换当前本地目录中的数据。")
        }
    }

    private func pickCustomDirectory() {
        let panel = NSOpenPanel()
        panel.title = "选择 UniMail 邮件数据保存目录"
        panel.prompt = "选择此目录"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = viewModel.activeStorageDirectory

        if panel.runModal() == .OK, let selectedURL = panel.url {
            let currentPath = viewModel.activeStorageDirectory.standardizedFileURL.path
            let chosenPath = selectedURL.standardizedFileURL.path
            if currentPath == chosenPath {
                viewModel.showBanner("所选目录与当前保存目录相同", isError: false)
                return
            }
            pendingTargetDirectory = selectedURL
            showingMigrationPrompt = true
        }
    }
}
