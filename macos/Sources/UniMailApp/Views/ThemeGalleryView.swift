import SwiftUI
import UniMailCore

// MARK: - Unified High-Craft Right-Pane Workspace Page Header

struct WorkspacePageHeader<Trailing: View>: View {
    let title: String
    let subtitle: String
    let icon: String
    let iconTint: Color
    let vibe: VisualVibe
    @ViewBuilder let trailing: () -> Trailing
    @Environment(\.colorScheme) private var colorScheme

    init(
        title: String,
        subtitle: String,
        icon: String,
        iconTint: Color,
        vibe: VisualVibe,
        @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }
    ) {
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.iconTint = iconTint
        self.vibe = vibe
        self.trailing = trailing
    }

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(iconTint.opacity(colorScheme == .dark ? 0.22 : 0.13))
                    .frame(width: 40, height: 40)
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(iconTint.opacity(0.28), lineWidth: 1)
                    )
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(iconTint)
            }

            VStack(alignment: .leading, spacing: 2.5) {
                Text(title)
                    .font(.system(size: 18, weight: .bold, design: vibe.headlineFontDesign))
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 12)

            trailing()
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 18)
        .background(vibe.chromeFill(for: colorScheme).opacity(0.65))
    }
}

// MARK: - Dedicated Theme & Appearance Gallery Page

struct ThemeGalleryView: View {
    @Bindable var viewModel: MailViewModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var previewDarkModeOverride: Bool? = nil

    private var previewScheme: ColorScheme {
        if let override = previewDarkModeOverride {
            return override ? .dark : .light
        }
        return colorScheme
    }

    var body: some View {
        VStack(spacing: 0) {
            WorkspacePageHeader(
                title: L("主题与外观"),
                subtitle: L("挑选 8 套全界面氛围主题，实时预览三栏配色、卡片圆角与字体风格", en: "Choose from 8 curated full-window themes with live 3-pane palette, corner, and typography previews", ja: "8 種類のこだわりテーマから選択し、配色・角丸・フォントをリアルタイムに切り替え"),
                icon: "paintpalette.fill",
                iconTint: viewModel.visualVibe.accentTint(for: colorScheme),
                vibe: viewModel.visualVibe
            ) {
                HStack(spacing: 8) {
                    Picker(L("外观模式", en: "Appearance", ja: "外観モード"), selection: $viewModel.appearance) {
                        ForEach(AppAppearance.allCases) { mode in
                            Text(mode.localizedTitle).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 210)
                }
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Quick Display & Language Preferences Strip
                    VStack(spacing: 12) {
                        HStack(spacing: 14) {
                            displayControlCard(title: L10n.shared.languageMenuTitle, icon: "globe") {
                                Picker("", selection: Bindable(L10n.shared).preference) {
                                    ForEach(AppLanguage.allCases) { lang in
                                        Text(lang.displayName).tag(lang)
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.segmented)
                                .frame(maxWidth: 320)
                            }

                            displayControlCard(title: L("开机自动启动", en: "Launch at Login", ja: "自動起動"), icon: "power") {
                                HStack(spacing: 10) {
                                    Toggle(
                                        L("静默驻留菜单栏", en: "Menu Bar", ja: "メニューバー"),
                                        isOn: Bindable(LaunchAtLoginService.shared).launchMinimized
                                    )
                                    .toggleStyle(.checkbox)
                                    .font(.system(size: 11.5))
                                    .disabled(!LaunchAtLoginService.shared.isEnabled)

                                    Toggle(
                                        "",
                                        isOn: Binding(
                                            get: { LaunchAtLoginService.shared.isEnabled },
                                            set: { newValue in
                                                switch LaunchAtLoginService.shared.setEnabled(newValue) {
                                                case .success(let nowEnabled):
                                                    viewModel.showBanner(
                                                        nowEnabled
                                                            ? L("已开启开机自动启动", en: "Launch at Login enabled", ja: "ログイン時の自動起動を有効にしました")
                                                            : L("已关闭开机自动启动", en: "Launch at Login disabled", ja: "ログイン時の自動起動を無効にしました"),
                                                        isError: false
                                                    )
                                                case .failure(let err):
                                                    viewModel.showBanner(
                                                        L("设置开机启动失败：\(err.localizedDescription)", en: "Failed to update Launch at Login: \(err.localizedDescription)", ja: "自動起動の設定に失敗：\(err.localizedDescription)"),
                                                        isError: true
                                                    )
                                                }
                                            }
                                        )
                                    )
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                                    .controlSize(.small)
                                }
                            }
                        }

                        HStack(spacing: 14) {
                            displayControlCard(title: L("列表密度"), icon: "list.bullet.rectangle") {
                                Picker("", selection: $viewModel.listDensity) {
                                    ForEach(ListDensity.allCases) { d in
                                        Text(d.localizedTitle).tag(d)
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.segmented)
                                .frame(width: 150)
                            }

                            displayControlCard(title: L("阅读字号", en: "Reader Font Size", ja: "本文フォントサイズ"), icon: "textformat.size") {
                                HStack(spacing: 6) {
                                    Button {
                                        viewModel.adjustReaderFontScale(delta: -0.1)
                                    } label: {
                                        Image(systemName: "minus")
                                            .frame(width: 22, height: 20)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)

                                    Text("\(Int((viewModel.readerFontScale * 100).rounded()))%")
                                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                        .frame(width: 42)

                                    Button {
                                        viewModel.adjustReaderFontScale(delta: 0.1)
                                    } label: {
                                        Image(systemName: "plus")
                                            .frame(width: 22, height: 20)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                            }

                            displayControlCard(title: L("预览卡片明暗", en: "Preview Mode", ja: "プレビュー配色"), icon: "circle.lefthalf.filled") {
                                HStack(spacing: 4) {
                                    previewTogglePill(L("当前"), isSelected: previewDarkModeOverride == nil) {
                                        previewDarkModeOverride = nil
                                    }
                                    previewTogglePill(L("浅色"), isSelected: previewDarkModeOverride == false) {
                                        previewDarkModeOverride = false
                                    }
                                    previewTogglePill(L("深色"), isSelected: previewDarkModeOverride == true) {
                                        previewDarkModeOverride = true
                                    }
                                }
                            }
                        }
                    }

                    // 8-Theme Visual Gallery Grid with Live Miniature 3-Column Previews
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text(L("精选主题风格（\(VisualVibe.allCases.count) 套）", en: "Curated Themes (\(VisualVibe.allCases.count))", ja: "厳選テーマ（\(VisualVibe.allCases.count) 種）"))
                                .font(.system(size: 13.5, weight: .bold))
                            Spacer()
                            Text(L("点击任意卡片立即切换全窗口主题", en: "Click any card to switch instantly", ja: "カードをクリックして即座に適用"))
                                .font(.system(size: 11.5))
                                .foregroundStyle(.tertiary)
                        }

                        LazyVGrid(
                            columns: [
                                GridItem(.flexible(minimum: 260), spacing: 18),
                                GridItem(.flexible(minimum: 260), spacing: 18)
                            ],
                            spacing: 18
                        ) {
                            ForEach(VisualVibe.allCases) { vibe in
                                let unlocked = viewModel.isThemeUnlocked(vibe)
                                ThemePreviewCard(
                                    vibe: vibe,
                                    previewScheme: previewScheme,
                                    isSelected: viewModel.visualVibe == vibe,
                                    isLockedPro: !unlocked
                                ) {
                                    if unlocked {
                                        withAnimation(.easeInOut(duration: 0.28)) {
                                            viewModel.visualVibe = vibe
                                        }
                                        viewModel.showBanner(L("已切换主题：\(vibe.localizedTitle)", en: "Theme switched to \(vibe.localizedTitle)", ja: "テーマを「\(vibe.localizedTitle)」に切り替えました"), isError: false)
                                    } else {
                                        viewModel.openTool(.license)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(28)
                .frame(maxWidth: 1040)
                .frame(maxWidth: .infinity)
            }
        }
        .background(
            AmbientAuraBackdrop(
                vibe: viewModel.visualVibe,
                auraColor: viewModel.visualVibe.accentTint(for: colorScheme)
            )
            .allowsHitTesting(false)
        )
    }

    @ViewBuilder
    private func displayControlCard<Content: View>(title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            Spacer(minLength: 4)
            content()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(UniTheme.hairline, lineWidth: 1))
    }

    private func previewTogglePill(_ label: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(isSelected ? .white : .secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(
                    isSelected ? viewModel.visualVibe.accentTint(for: colorScheme) : UniTheme.subtleFill,
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
    }
}

/// Live vector miniature 3-column UniMail preview card showing exact chrome, sidebar, list, paper, accent & typography.
private struct ThemePreviewCard: View {
    let vibe: VisualVibe
    let previewScheme: ColorScheme
    let isSelected: Bool
    var isLockedPro: Bool = false
    let onSelect: () -> Void

    @State private var isHovered = false

    private var accent: Color { vibe.accentTint(for: previewScheme) }
    private var inkPrimary: Color { previewScheme == .dark ? Color.white.opacity(0.90) : Color.black.opacity(0.84) }
    private var inkSecondary: Color { previewScheme == .dark ? Color.white.opacity(0.42) : Color.black.opacity(0.35) }
    private var dividerColor: Color { previewScheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.08) }

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 12) {
                // Authentic Miniature 3-Column macOS App Window Mockup
                VStack(spacing: 0) {
                    // Mini Top Chrome Bar with macOS traffic lights
                    HStack(spacing: 4.5) {
                        Circle().fill(Color(red: 1.0, green: 0.37, blue: 0.34)).frame(width: 6.5, height: 6.5)
                        Circle().fill(Color(red: 1.0, green: 0.74, blue: 0.18)).frame(width: 6.5, height: 6.5)
                        Circle().fill(Color(red: 0.15, green: 0.79, blue: 0.25)).frame(width: 6.5, height: 6.5)
                        Spacer()
                        HStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 2).fill(inkSecondary.opacity(0.4)).frame(width: 10, height: 6)
                            RoundedRectangle(cornerRadius: 2).fill(accent.opacity(0.75)).frame(width: 10, height: 6)
                            RoundedRectangle(cornerRadius: 2).fill(inkSecondary.opacity(0.4)).frame(width: 10, height: 6)
                        }
                    }
                    .padding(.horizontal, 9)
                    .frame(height: 20)
                    .background(vibe.chromeFill(for: previewScheme))

                    Rectangle().fill(dividerColor).frame(height: 0.75)

                    // Mini 3-Column Body (1 : 1.5 : 3.5 proportions!)
                    HStack(spacing: 0) {
                        // Col 1: Sidebar
                        VStack(alignment: .leading, spacing: 5) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(accent.opacity(0.22))
                                .frame(height: 11)
                                .overlay(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 1.5)
                                        .fill(accent)
                                        .frame(width: 24, height: 4)
                                        .padding(.leading, 4)
                                }
                            ForEach(0..<3, id: \.self) { i in
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill([Color.blue, Color.orange, Color.green][i].opacity(0.75))
                                        .frame(width: 4.5, height: 4.5)
                                    RoundedRectangle(cornerRadius: 1.5)
                                        .fill(inkSecondary.opacity(0.55))
                                        .frame(width: i == 1 ? 26 : 20, height: 3.5)
                                }
                                .padding(.leading, 3)
                            }
                            Spacer()
                        }
                        .padding(6)
                        .frame(width: 56)
                        .background(vibe.sidebarFill(for: previewScheme))

                        Rectangle().fill(dividerColor).frame(width: 0.75)

                        // Col 2: Message List
                        VStack(spacing: 4.5) {
                            // Selected message card
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 3.5) {
                                    Circle().fill(accent).frame(width: 4.5, height: 4.5)
                                    RoundedRectangle(cornerRadius: 1.5).fill(inkPrimary).frame(width: 42, height: 4.5)
                                    Spacer()
                                }
                                RoundedRectangle(cornerRadius: 1.5).fill(inkSecondary).frame(width: 64, height: 3.5)
                                RoundedRectangle(cornerRadius: 1.5).fill(inkSecondary.opacity(0.55)).frame(width: 52, height: 3)
                            }
                            .padding(5.5)
                            .background(
                                RoundedRectangle(cornerRadius: max(3, vibe.cardCornerRadius * 0.55), style: .continuous)
                                    .fill(accent.opacity(0.16))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: max(3, vibe.cardCornerRadius * 0.55), style: .continuous)
                                    .strokeBorder(accent.opacity(0.45), lineWidth: 0.75)
                            )

                            // Unselected rows
                            ForEach(0..<2, id: \.self) { idx in
                                VStack(alignment: .leading, spacing: 3) {
                                    RoundedRectangle(cornerRadius: 1.5).fill(inkPrimary.opacity(0.65)).frame(width: idx == 0 ? 38 : 48, height: 4)
                                    RoundedRectangle(cornerRadius: 1.5).fill(inkSecondary.opacity(0.5)).frame(width: 60, height: 3)
                                }
                                .padding(.horizontal, 5)
                                .padding(.vertical, 3.5)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            Spacer()
                        }
                        .padding(6)
                        .frame(width: 96)
                        .background(vibe.listFill(for: previewScheme))

                        Rectangle().fill(dividerColor).frame(width: 0.75)

                        // Col 3: Reader Paper with live Ambient Glow
                        ZStack(alignment: .topLeading) {
                            vibe.paperFill(for: previewScheme)

                            // Subtle theme aura
                            RadialGradient(
                                colors: [accent.opacity(previewScheme == .dark ? 0.28 : 0.16), Color.clear],
                                center: .topTrailing,
                                startRadius: 4,
                                endRadius: 105
                            )

                            VStack(alignment: .leading, spacing: 7) {
                                HStack(spacing: 5) {
                                    Text(L("季度产品路线图", en: "Q4 Product Roadmap", ja: "製品ロードマップ"))
                                        .font(.system(size: 10.5, weight: .bold, design: vibe.headlineFontDesign))
                                        .foregroundStyle(inkPrimary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(L("重要", en: "VIP", ja: "重要"))
                                        .font(.system(size: 7.5, weight: .semibold))
                                        .foregroundStyle(accent)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1.5)
                                        .background(accent.opacity(0.16), in: Capsule())
                                }

                                HStack(spacing: 5) {
                                    Circle().fill(accent.opacity(0.22)).frame(width: 14, height: 14)
                                    VStack(alignment: .leading, spacing: 2) {
                                        RoundedRectangle(cornerRadius: 1.5).fill(inkPrimary.opacity(0.75)).frame(width: 44, height: 3.5)
                                        RoundedRectangle(cornerRadius: 1.5).fill(inkSecondary.opacity(0.6)).frame(width: 62, height: 2.5)
                                    }
                                }

                                Rectangle().fill(dividerColor).frame(height: 0.6)

                                VStack(alignment: .leading, spacing: 4) {
                                    RoundedRectangle(cornerRadius: 1.5).fill(inkPrimary.opacity(0.55)).frame(maxWidth: .infinity).frame(height: 3.5)
                                    RoundedRectangle(cornerRadius: 1.5).fill(inkPrimary.opacity(0.45)).frame(width: 118, height: 3.5)
                                    RoundedRectangle(cornerRadius: 1.5).fill(inkPrimary.opacity(0.45)).frame(width: 96, height: 3.5)
                                    RoundedRectangle(cornerRadius: 1.5).fill(inkSecondary.opacity(0.45)).frame(width: 72, height: 3.5)
                                }
                                Spacer()
                            }
                            .padding(10)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 138)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(dividerColor, lineWidth: 1)
                )
                .shadow(color: .black.opacity(previewScheme == .dark ? 0.25 : 0.07), radius: 6, y: 2)

                // Theme Title, Subtitle, Color Swatches & Selected Pill
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: vibe.symbol)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(accent)
                        .frame(width: 28, height: 28)
                        .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(vibe.localizedTitle)
                                .font(.system(size: 14, weight: .bold, design: vibe.headlineFontDesign))
                                .foregroundStyle(.primary)
                            if isSelected {
                                Label(L("当前使用", en: "Active", ja: "使用中"), systemImage: "checkmark.circle.fill")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(accent)
                            } else if isLockedPro {
                                Text("PRO")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(.orange)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(Color.orange.opacity(0.14), in: Capsule())
                            }
                        }
                        Text(vibe.localizedSubtitle)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    // 4-Dot Palette Swatch
                    HStack(spacing: -3) {
                        swatchDot(vibe.sidebarFill(for: previewScheme))
                        swatchDot(vibe.listFill(for: previewScheme))
                        swatchDot(vibe.paperFill(for: previewScheme))
                        swatchDot(accent)
                    }
                }
            }
            .padding(14)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(
                        isSelected ? accent : (isHovered ? accent.opacity(0.45) : UniTheme.hairline),
                        lineWidth: isSelected ? 2 : 1
                    )
            )
            .scaleEffect(isHovered ? 1.008 : 1.0)
            .shadow(color: isSelected ? accent.opacity(0.18) : .black.opacity(0.05), radius: isSelected ? 12 : 4, y: 2)
        }
        .buttonStyle(.plain)
        .onHover { h in
            withAnimation(.easeOut(duration: 0.14)) { isHovered = h }
        }
    }

    private func swatchDot(_ color: Color) -> some View {
        Circle()
            .fill(color)
            .frame(width: 14, height: 14)
            .overlay(Circle().strokeBorder(Color.primary.opacity(0.18), lineWidth: 0.8))
    }
}
