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
        if viewModel.isUsingICloudAsLiveDirectory { return L("iCloud 主目录", en: "iCloud Live Folder", ja: "iCloud ライブ保存先") }
        if viewModel.isUsingCustomStorage { return L("自定义目录", en: "Custom Folder", ja: "カスタムフォルダ") }
        return L("系统默认", en: "System Default", ja: "システム標準")
    }

    var body: some View {
        let _ = L10n.shared.resolved
        VStack(spacing: 0) {
            if showPageHeader {
                WorkspacePageHeader(
                    title: L("存储与 iCloud 同步", en: "Storage & iCloud Sync", ja: "ストレージと iCloud 同期"),
                    subtitle: L("自定义本地邮件数据库目录，或将全部邮箱账号、加密凭据与数据安全备份至 iCloud 云盘", en: "Customize your local mail storage folder or back up accounts and encrypted vault to iCloud Drive", ja: "ローカル保存先フォルダの変更や、iCloud Drive への安全なバックアップ・復元を行えます"),
                    icon: "externaldrive.badge.icloud",
                    iconTint: .cyan,
                    vibe: viewModel.visualVibe
                ) {
                    HStack(spacing: 8) {
                        Button {
                            showingRestoreConfirm = true
                        } label: {
                            Label(L("从 iCloud 恢复", en: "Restore from iCloud", ja: "iCloud から復元"), systemImage: "icloud.and.arrow.down")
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
                                    Text(L("处理中…"))
                                }
                            } else {
                                Label(L("立即保存至 iCloud", en: "Back Up to iCloud", ja: "今すぐ iCloud に保存"), systemImage: "icloud.and.arrow.up.fill")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .disabled(!viewModel.isICloudDriveAvailable || viewModel.isBusyStorageOperation)

                        if let dismissAction {
                            Button(L("关闭"), action: dismissAction)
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
                            Text(L("本地保存目录", en: "Local Storage Folder", ja: "ローカル保存先フォルダ"))
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(L("当前占用 \(formattedStorageSize)", en: "Using \(formattedStorageSize)", ja: "使用容量 \(formattedStorageSize)"))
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
                                    helpText: L("在访达中打开当前目录", en: "Reveal in Finder", ja: "Finder で表示")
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
                                    Text(L("更改保存目录", en: "Change Storage Folder", ja: "保存先フォルダを変更"))
                                        .font(.system(size: 13.5, weight: .medium))
                                    Text(L("切换后可选择迁移全部邮箱、加密凭据、模板与离线邮件，MCP 同步生效", en: "Optionally migrate all accounts, encrypted vault, templates, and offline mail; MCP updates automatically", ja: "全アカウント・暗号化データ・テンプレート・メールを移行でき、MCP にも即時反映されます"))
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.tertiary)
                                }
                                Spacer()

                                if viewModel.isUsingCustomStorage {
                                    Button(L("恢复默认")) {
                                        pendingTargetDirectory = StorageLocationManager.defaultApplicationSupportDirectory
                                        showingMigrationPrompt = true
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                    .disabled(viewModel.isBusyStorageOperation)
                                }

                                Button(L("选择目录…", en: "Choose Folder…", ja: "フォルダを選択…")) {
                                    pickCustomDirectory()
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .disabled(viewModel.isBusyStorageOperation)
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 14)

                            Divider().padding(.leading, 18)

                            // Row 3: Compact & Optimize SQLite Database (WAL Truncate + VACUUM)
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(L("压缩优化本地数据库", en: "Compact & Optimize Database", ja: "ローカル DB の圧縮と最適化"))
                                        .font(.system(size: 13.5, weight: .medium))
                                    Text(L("立即合并 WAL 日志并回收已删邮件碎片空间，减少 iCloud 云盘同步体积", en: "Merge WAL journal and reclaim deleted message space to keep iCloud Drive sync lightweight", ja: "WAL ログを統合して削除済み領域を回収し、iCloud Drive 同期を軽量化します"))
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.tertiary)
                                }
                                Spacer()

                                Button(L("立即压缩优化", en: "Compact Now", ja: "今すぐ最適化")) {
                                    Task { await viewModel.compactLocalDatabase() }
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
                            Text(L("iCloud 云盘保存", en: "iCloud Drive Backup", ja: "iCloud Drive バックアップ"))
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(viewModel.isICloudDriveAvailable ? Color.green : Color.orange)
                                    .frame(width: 7, height: 7)
                                Text(viewModel.isICloudDriveAvailable ? L("iCloud 云盘已就绪", en: "iCloud Drive Ready", ja: "iCloud Drive 利用可能") : L("未开启 iCloud 云盘", en: "iCloud Drive Unavailable", ja: "iCloud Drive 未設定"))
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
                                        Text(L("已备份 \(summary.accountCount) 个邮箱 · \(summary.messageCount) 封邮件 · \(summary.templateCount) 套模板", en: "Backed up \(summary.accountCount) accounts · \(summary.messageCount) messages · \(summary.templateCount) templates", ja: "\(summary.accountCount) アカウント・\(summary.messageCount) 通・\(summary.templateCount) テンプレートを保存済み"))
                                            .font(.system(size: 13.5, weight: .semibold))
                                        HStack(spacing: 6) {
                                            Text(L("上次保存：\(MailDateFormatter.fullDateTime(summary.backedUpAt))", en: "Last backup: \(MailDateFormatter.fullDateTime(summary.backedUpAt))", ja: "最終保存：\(MailDateFormatter.fullDateTime(summary.backedUpAt))"))
                                                .font(.system(size: 11.5))
                                                .foregroundStyle(.tertiary)
                                            if summary.includesEncryptedVault {
                                                Text(L("· 含 AES-256 加密凭据", en: "· Includes AES-256 Vault", ja: "· AES-256 暗号化認証情報含む"))
                                                    .font(.system(size: 11.5, weight: .medium))
                                                    .foregroundStyle(.green)
                                            }
                                        }
                                    } else {
                                        Text(L("尚未在 iCloud 云盘创建备份", en: "No iCloud Drive backup yet", ja: "iCloud Drive にバックアップはまだありません"))
                                            .font(.system(size: 13.5, weight: .medium))
                                        Text(L("点击「立即保存至 iCloud」即可完整备份所有已添加邮箱、凭据与本地邮件数据", en: "Click “Back Up to iCloud” to snapshot all accounts, encrypted vault, and local mail data", ja: "「今すぐ iCloud に保存」をクリックするとアカウント・暗号化情報・メールを一括保存します"))
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(.tertiary)
                                    }
                                }

                                Spacer()

                                if viewModel.isICloudDriveAvailable {
                                    SubtleIconButton(
                                        systemName: "arrow.up.forward.app",
                                        size: 28,
                                        helpText: L("在访达中查看 iCloud Drive/UniMail", en: "Open iCloud Drive/UniMail in Finder", ja: "Finder で iCloud Drive/UniMail を開く")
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
                                    Text(L("邮箱变动时自动保存至 iCloud", en: "Auto-Backup on Account Changes", ja: "アカウント変更時に自動バックアップ"))
                                        .font(.system(size: 13.5, weight: .medium))
                                    Text(L("添加或更新邮箱账号后自动生成无损快照存入 iCloud Drive/UniMail", en: "Automatically saves a snapshot to iCloud Drive/UniMail when accounts are added or edited", ja: "アカウントの追加・更新時に iCloud Drive/UniMail へ自動保存します"))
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
                                    Text(L("直接以 iCloud 云盘作为实时主目录", en: "Use iCloud Drive as Live Folder", ja: "iCloud Drive をリアルタイム保存先に使用"))
                                        .font(.system(size: 13.5, weight: .medium))
                                    Text("~/Library/Mobile Documents/com~apple~CloudDocs/UniMail")
                                        .font(.system(size: 11.5, design: .monospaced))
                                        .foregroundStyle(.tertiary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                                Spacer()
                                if viewModel.isUsingICloudAsLiveDirectory {
                                    Label(L("使用中"), systemImage: "checkmark.circle.fill")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(.green)
                                } else {
                                    Button(L("设为实时目录", en: "Use as Live Folder", ja: "ライブ保存先に設定")) {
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
                        Label(L("从 iCloud 恢复全部", en: "Restore All from iCloud", ja: "iCloud からすべて復元"), systemImage: "icloud.and.arrow.down")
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
                                Text(L("正在处理…"))
                            }
                        } else {
                            Label(L("立即保存至 iCloud", en: "Back Up to iCloud", ja: "今すぐ iCloud に保存"), systemImage: "icloud.and.arrow.up.fill")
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
        .alert(L("是否迁移现有邮件与邮箱数据？", en: "Migrate existing mail and account data?", ja: "既存のメールとアカウントデータを移行しますか？"), isPresented: $showingMigrationPrompt, presenting: pendingTargetDirectory) { targetDir in
            Button(L("迁移数据并切换（推荐）", en: "Migrate & Switch (Recommended)", ja: "移行して切り替え（推奨）")) {
                Task {
                    await viewModel.switchStorageDirectory(to: targetDir, migrateExisting: true)
                }
            }
            Button(L("仅切换目录（不迁移）", en: "Switch Without Migrating", ja: "移行せずフォルダのみ切替")) {
                Task {
                    await viewModel.switchStorageDirectory(to: targetDir, migrateExisting: false)
                }
            }
            Button(L("取消"), role: .cancel) {}
        } message: { targetDir in
            Text(L("新目录：\(targetDir.abbreviatedHomePath)\n\n选择「迁移数据并切换」会将当前全部已添加邮箱、加密凭据、模板和离线邮件完整复制过去；选择「仅切换目录」则会直接加载新目录的数据。", en: "New folder: \(targetDir.abbreviatedHomePath)\n\n“Migrate & Switch” copies all accounts, encrypted vault, templates, and offline mail to the new folder.", ja: "新しい保存先：\(targetDir.abbreviatedHomePath)\n\n「移行して切り替え」を選ぶと現在のアカウント・暗号化情報・メールをすべてコピーします。"))
        }
        .alert(L("确认从 iCloud 恢复全部数据？", en: "Restore all data from iCloud?", ja: "iCloud からすべてのデータを復元しますか？"), isPresented: $showingRestoreConfirm) {
            Button(L("立即恢复并覆盖当前数据", en: "Restore & Replace Current Data", ja: "今すぐ復元して上書き"), role: .destructive) {
                Task { await viewModel.restoreNowFromICloud() }
            }
            Button(L("取消"), role: .cancel) {}
        } message: {
            Text(L("将从 iCloud Drive/UniMail 恢复全部已添加邮箱账号、加密凭据、发送模板与本地邮件库，并替换当前本地目录中的数据。", en: "This will restore all accounts, encrypted credentials, templates, and local mail from iCloud Drive/UniMail and replace your current local folder.", ja: "iCloud Drive/UniMail から全アカウント・認証情報・テンプレート・メールを復元し、現在のローカルデータを置き換えます。"))
        }
    }

    private func pickCustomDirectory() {
        let panel = NSOpenPanel()
        panel.title = L("选择 UniMail 邮件数据保存目录", en: "Choose UniMail Storage Folder", ja: "UniMail の保存先フォルダを選択")
        panel.prompt = L("选择此目录", en: "Select Folder", ja: "このフォルダを選択")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = viewModel.activeStorageDirectory

        if panel.runModal() == .OK, let selectedURL = panel.url {
            let currentPath = viewModel.activeStorageDirectory.standardizedFileURL.path
            let chosenPath = selectedURL.standardizedFileURL.path
            if currentPath == chosenPath {
                viewModel.showBanner(L("所选目录与当前保存目录相同", en: "Selected folder is already active", ja: "選択したフォルダはすでに現在の保存先です"), isError: false)
                return
            }
            pendingTargetDirectory = selectedURL
            showingMigrationPrompt = true
        }
    }
}
