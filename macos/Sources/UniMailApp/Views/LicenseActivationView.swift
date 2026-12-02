import SwiftUI
import AppKit
import UniMailCore

// MARK: - Direct Distribution Commerce Links (Replace with your live 爱发电 / 面包多 URLs before publishing)

enum UniMailCommerceConfig {
    /// 爱发电主页 / 早鸟买断商品链接（支持微信 / 支付宝自动发货卡密）
    static let afdianEarlyBirdURL = URL(string: "https://afdian.com/a/unimail")!
    /// 面包多个人买断商品链接（支持微信 / 支付宝自动发货卡密）
    static let mbreadPersonalURL = URL(string: "https://mbd.pub/o/unimail")!
    /// 团队多设备包购买链接（5 台 Mac）
    static let teamPackURL = URL(string: "https://afdian.com/a/unimail")!
    /// 官网主页
    static let officialWebsiteURL = URL(string: "https://unimail.51clb.com")!
}

// MARK: - Dedicated Right-Pane Pro License & Activation Page

struct LicenseActivationView: View {
    @Bindable var viewModel: MailViewModel
    @Environment(\.colorScheme) private var colorScheme

    @State private var keyInput: String = ""
    @State private var activationError: String? = nil
    @State private var showingDeactivateConfirm: Bool = false

    private var accentColor: Color {
        viewModel.visualVibe.accentTint(for: colorScheme)
    }

    var body: some View {
        VStack(spacing: 0) {
            WorkspacePageHeader(
                title: viewModel.isProUnlocked ? "UniMail Pro 已激活" : "升级 UniMail Pro",
                subtitle: viewModel.isProUnlocked
                    ? "感谢支持独立开发！您已永久解锁全部专业功能与离线授权权益"
                    : "一次性买断 · 无月费订阅 · 微信 / 支付宝购买自动发卡，1 秒离线激活",
                icon: viewModel.isProUnlocked ? "checkmark.seal.fill" : "crown.fill",
                iconTint: viewModel.isProUnlocked ? .green : .orange,
                vibe: viewModel.visualVibe
            ) {
                if let license = viewModel.activeLicense {
                    HStack(spacing: 8) {
                        Text(license.tier.shortBadge)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.green)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.green.opacity(0.14), in: Capsule())

                        Button("取消本机激活", role: .destructive) {
                            showingDeactivateConfirm = true
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if let license = viewModel.activeLicense {
                        activatedLicenseCard(license)
                    } else {
                        activationInputCard
                        pricingCardsSection
                    }

                    featureComparisonCard
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 24)
                .frame(maxWidth: 960, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
        .background(
            AmbientAuraBackdrop(
                vibe: viewModel.visualVibe,
                auraColor: viewModel.isProUnlocked ? .green : .orange
            )
            .allowsHitTesting(false)
        )
        .alert("确定取消本机的 Pro 授权激活吗？", isPresented: $showingDeactivateConfirm) {
            Button("取消激活", role: .destructive) {
                viewModel.deactivateLicense()
            }
            Button("保留激活", role: .cancel) {}
        } message: {
            Text("取消后本机将切回免费版（已有邮箱与本地邮件数据不会被删除），您随时可以重新输入原激活码恢复 Pro。")
        }
    }

    // MARK: - Activated Status Card

    private func activatedLicenseCard(_ license: VerifiedLicense) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.green.opacity(colorScheme == .dark ? 0.22 : 0.14))
                        .frame(width: 50, height: 50)
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(.green)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(license.tier.displayName)
                        .font(.system(size: 16, weight: .bold))
                    Text("已通过本地 Ed25519 非对称加密离线验签，无需联网，永久有效")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            Divider()

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                licenseMetaCell(title: "授权编号", value: "#\(license.licenseId)", mono: true)
                licenseMetaCell(title: "支持设备数", value: "最多 \(license.maxSeats) 台 Mac", mono: false)
                licenseMetaCell(
                    title: "免费大版本更新",
                    value: license.updatesUntil.map { MailDateFormatter.fullDateTime($0) } ?? "永久免费更新",
                    mono: false
                )
            }

            HStack {
                Text("提示：开启「存储与 iCloud 同步」时，您的授权文件会随配置自动备份至 iCloud Drive，换机恢复免重复输入。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.tertiary)
                Spacer()
                Button {
                    viewModel.copyToClipboard(license.rawKey, label: "Pro 激活码")
                } label: {
                    Label("复制备份激活码", systemImage: "doc.on.doc")
                        .font(.system(size: 11.5))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(20)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.green.opacity(0.35), lineWidth: 1)
        )
    }

    private func licenseMetaCell(title: String, value: String, mono: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: mono ? .monospaced : .default))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(UniTheme.subtleFill.opacity(0.75), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: - Offline Key Activation Input Card

    private var activationInputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "key.fill")
                    .font(.system(size: 13.5))
                    .foregroundStyle(.orange)
                Text("已有激活码？立即离线激活")
                    .font(.system(size: 14, weight: .bold))
                Spacer()
                Text("支持 Ed25519 本地离线验签 · 无需翻墙")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }

            HStack(spacing: 10) {
                TextField("粘贴以 UNIMAIL-V1- 开头的激活码…", text: $keyInput)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12.5, design: .monospaced))
                    .onSubmit { submitActivation() }

                Button("粘贴") {
                    if let clip = NSPasteboard.general.string(forType: .string) {
                        keyInput = clip.trimmingCharacters(in: .whitespacesAndNewlines)
                        activationError = nil
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)

                Button {
                    submitActivation()
                } label: {
                    Label("激活 Pro", systemImage: "checkmark.seal.fill")
                        .font(.system(size: 12.5, weight: .semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .controlSize(.regular)
                .disabled(keyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if let activationError {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11.5))
                    Text(activationError)
                        .font(.system(size: 12))
                }
                .foregroundStyle(.red)
            }
        }
        .padding(18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(UniTheme.hairline, lineWidth: 1)
        )
    }

    // MARK: - Pricing & Purchase Cards (Domestic WeChat/Alipay Auto-Delivery)

    private var pricingCardsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("选择买断授权（微信 / 支付宝自动发码）")
                    .font(.system(size: 14, weight: .bold))
                Spacer()
                Text("1. 扫码付款 → 2. 自动获取卡密 → 3. 粘贴即永久激活")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }

            HStack(alignment: .top, spacing: 14) {
                pricingCard(
                    badge: "限时早鸟 · 最划算",
                    title: "早鸟首发 Pro",
                    price: "¥68",
                    originalPrice: "¥98",
                    subtitle: "一次买断 · 永久免费更新 · 3 台 Mac",
                    highlights: [
                        "无限邮箱账号（QQ/163/企业邮/Gmail）",
                        "原生 MCP Server（14 个 AI Agent 工具）",
                        "全部 8 套主题画廊 + 附件中心 + 自动规则",
                        "定时发送、群发单显、iCloud 备份、隐私锁"
                    ],
                    buttonTitle: "微信 / 支付宝购买（爱发电）",
                    isFeatured: true
                ) {
                    NSWorkspace.shared.open(UniMailCommerceConfig.afdianEarlyBirdURL)
                }

                pricingCard(
                    badge: "个人标准",
                    title: "个人买断版",
                    price: "¥98",
                    originalPrice: nil,
                    subtitle: "一次买断 · 含 1 年更新 · 3 台 Mac",
                    highlights: [
                        "永久使用已购版本，到期不强制续费",
                        "支持 3 台个人 Mac（iCloud 同步授权）",
                        "解锁全部 Pro 功能与 14 个 MCP 工具",
                        "国内面包多平台，微信/支付宝秒发卡密"
                    ],
                    buttonTitle: "微信 / 支付宝购买（面包多）",
                    isFeatured: false
                ) {
                    NSWorkspace.shared.open(UniMailCommerceConfig.mbreadPersonalURL)
                }

                pricingCard(
                    badge: "团队 / 多机",
                    title: "多设备授权包",
                    price: "¥268",
                    originalPrice: nil,
                    subtitle: "一次买断 · 5 台 Mac · 优先支持",
                    highlights: [
                        "单码支持最多 5 台 Mac 设备同时使用",
                        "适合小团队、工作室或多设备开发者",
                        "包含全部 Pro 功能与 MCP 自动化工具",
                        "独立开发者 1 对 1 邮件技术支持"
                    ],
                    buttonTitle: "购买 5 设备授权包",
                    isFeatured: false
                ) {
                    NSWorkspace.shared.open(UniMailCommerceConfig.teamPackURL)
                }
            }
        }
    }

    private func pricingCard(
        badge: String,
        title: String,
        price: String,
        originalPrice: String?,
        subtitle: String,
        highlights: [String],
        buttonTitle: String,
        isFeatured: Bool,
        action: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(badge)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(isFeatured ? .white : accentColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(isFeatured ? Color.orange : accentColor.opacity(0.12), in: Capsule())
                Spacer()
            }

            Text(title)
                .font(.system(size: 15, weight: .bold))

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(price)
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .foregroundStyle(isFeatured ? Color.orange : Color.primary)
                if let originalPrice {
                    Text(originalPrice)
                        .font(.system(size: 13))
                        .strikethrough()
                        .foregroundStyle(.tertiary)
                }
                Text("买断")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }

            Text(subtitle)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)

            Divider()

            VStack(alignment: .leading, spacing: 7) {
                ForEach(highlights, id: \.self) { line in
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(isFeatured ? .orange : .green)
                            .padding(.top, 2)
                        Text(line)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            Spacer(minLength: 8)

            Button(action: action) {
                Text(buttonTitle)
                    .font(.system(size: 12, weight: .semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(isFeatured ? .orange : accentColor)
            .controlSize(.regular)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 318, alignment: .topLeading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(isFeatured ? Color.orange.opacity(0.55) : UniTheme.hairline, lineWidth: isFeatured ? 1.5 : 1)
        )
    }

    // MARK: - Free vs Pro Comparison Card

    private var featureComparisonCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Free 免费版与 Pro 买断版权益对比")
                .font(.system(size: 13.5, weight: .bold))

            VStack(spacing: 0) {
                comparisonRow("功能模块", free: "Free 免费版", pro: "Pro 买断版", isHeader: true)
                Divider()
                comparisonRow("接入邮箱账号数量", free: "最多 2 个", pro: "无限制")
                Divider()
                comparisonRow("核心收发 / 富文本 / 独立多窗 / 往来邮件", free: "完整支持", pro: "完整支持")
                Divider()
                comparisonRow("全界面主题风格", free: "2 套基础主题", pro: "全部 8 套主题画廊")
                Divider()
                comparisonRow("原生 MCP Server（14 个 AI Agent 工具）", free: "预览配置", pro: "完整解锁")
                Divider()
                comparisonRow("自动规则 / 附件中心 / 定时发送 / 群发单显", free: "基础体验", pro: "完整解锁")
                Divider()
                comparisonRow("iCloud 自动备份 / 自定义存储目录 / 隐私锁", free: "本地默认", pro: "完整解锁")
            }
            .background(UniTheme.subtleFill.opacity(0.45), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(UniTheme.hairline, lineWidth: 0.8))
        }
        .padding(18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(UniTheme.hairline, lineWidth: 1)
        )
    }

    private func comparisonRow(_ feature: String, free: String, pro: String, isHeader: Bool = false) -> some View {
        HStack {
            Text(feature)
                .font(.system(size: 12, weight: isHeader ? .semibold : .regular))
                .foregroundStyle(isHeader ? .secondary : .primary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(free)
                .font(.system(size: 12, weight: isHeader ? .semibold : .regular))
                .foregroundStyle(.secondary)
                .frame(width: 120, alignment: .center)
            Text(pro)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isHeader ? Color.secondary : Color.orange)
                .frame(width: 130, alignment: .center)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    private func submitActivation() {
        activationError = nil
        switch viewModel.activateLicense(rawKey: keyInput) {
        case .success:
            keyInput = ""
        case .failure(let error):
            activationError = error.localizedDescription
        }
    }
}
