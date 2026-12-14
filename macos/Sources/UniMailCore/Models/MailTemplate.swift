import Foundation

/// Reusable email sending template supporting smart variable placeholders
/// such as `{{日期}}`, `{{发件人}}`, `{{收件人}}`, and `{{项目名}}`.
public struct MailTemplate: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var category: String
    public var subject: String
    public var body: String
    public var isBuiltIn: Bool
    public var defaultAccountId: UUID?
    public var defaultSenderName: String?
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        category: String = "自定义",
        subject: String,
        body: String,
        isBuiltIn: Bool = false,
        defaultAccountId: UUID? = nil,
        defaultSenderName: String? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.subject = subject
        self.body = body
        self.isBuiltIn = isBuiltIn
        self.defaultAccountId = defaultAccountId
        let cleanSender = defaultSenderName?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.defaultSenderName = (cleanSender?.isEmpty == false) ? cleanSender : nil
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    private static let placeholderRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"\{\{\s*([^{}\r\n]+?)\s*\}\}"#
    )

    /// Extracts ordered, de-duplicated `{{variable}}` names across one or more texts (#05).
    public static func extractPlaceholders(in texts: [String]) -> [String] {
        guard let regex = placeholderRegex else { return [] }
        var ordered: [String] = []
        var seen = Set<String>()
        for text in texts {
            let ns = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
            for m in matches where m.numberOfRanges > 1 {
                let raw = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
                if !raw.isEmpty && seen.insert(raw).inserted {
                    ordered.append(raw)
                }
            }
        }
        return ordered
    }

    /// Replaces `{{key}}` occurrences in `text` for non-empty values in `values` (#05).
    public static func applyVariables(_ values: [String: String], to text: String) -> String {
        var out = text
        for (key, val) in values where !val.isEmpty {
            let escaped = NSRegularExpression.escapedPattern(for: key)
            let pattern = #"\{\{\s*"# + escaped + #"\s*\}\}"#
            out = out.replacingOccurrences(of: pattern, with: val, options: .regularExpression)
        }
        return out
    }

    /// Renders `{{日期}}`, `{{发件人}}`, `{{收件人}}`, and custom variables into concrete subject & body.
    public func rendered(
        senderName: String,
        recipientName: String? = nil,
        extraVariables: [String: String] = [:]
    ) -> (subject: String, body: String) {
        let df = DateFormatter()
        df.locale = Locale(identifier: "zh_CN")
        df.dateFormat = "yyyy年M月d日"
        let today = df.string(from: Date())

        let effectiveSender = (defaultSenderName?.isEmpty == false) ? defaultSenderName! : senderName
        var vars: [String: String] = [
            "日期": today,
            "date": today,
            "发件人": effectiveSender,
            "sender": effectiveSender
        ]
        if let recipientName, !recipientName.isEmpty {
            vars["收件人"] = recipientName
            vars["recipient"] = recipientName
        }
        for (k, v) in extraVariables {
            vars[k] = v
        }

        return (Self.applyVariables(vars, to: subject), Self.applyVariables(vars, to: body))
    }

    /// Renders realistic sample values for read-only template preview (#06).
    public func samplePreviewRendered(senderName: String) -> (subject: String, body: String) {
        var sampleExtras: [String: String] = [
            "项目名": "Q4 战略合作项目",
            "project": "Q4 Partnership",
            "客户姓名": "张总",
            "对方姓名": "张总"
        ]
        for key in Self.extractPlaceholders(in: [subject, body]) {
            if sampleExtras[key] == nil && !["日期", "date", "发件人", "sender", "收件人", "recipient"].contains(key) {
                sampleExtras[key] = "示例\(key)"
            }
        }
        return rendered(
            senderName: senderName,
            recipientName: "张总",
            extraVariables: sampleExtras
        )
    }
}

public enum BuiltInTemplates {
    public static let all: [MailTemplate] = [
        MailTemplate(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000001")!,
            name: "工作周报汇报",
            category: "工作沟通",
            subject: "【周报】{{发件人}} - {{日期}} 本周工作进展与下周计划",
            body: """
            各位好：

            以下为 {{日期}} 本周工作总结与下周计划，请查收：

            一、本周核心完成
            1. 
            2. 

            二、进行中与下周计划
            1. 
            2. 

            三、风险与需要协助
            - 暂无 / 请在此补充

            此致
            {{发件人}}
            """,
            isBuiltIn: true
        ),
        MailTemplate(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000002")!,
            name: "会议纪要与待办",
            category: "工作沟通",
            subject: "【会议纪要】{{项目名}} 对齐会 - {{日期}}",
            body: """
            各位参会同事：

            感谢今天参加讨论，以下是本次会议核心结论与行动项：

            【会议时间】{{日期}}
            【核心结论】
            1. 
            2. 

            【行动项（Action Items）】
            - [ ] 负责人：___ | 事项：___ | 截止日期：___
            - [ ] 负责人：___ | 事项：___ | 截止日期：___

            如有遗漏或补充，欢迎直接回复本邮件。

            Best regards,
            {{发件人}}
            """,
            isBuiltIn: true
        ),
        MailTemplate(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000003")!,
            name: "商务合作跟进",
            category: "商务合作",
            subject: "关于 {{项目名}} 合作方案沟通与后续安排",
            body: """
            {{收件人}} 您好：

            非常感谢此前愉快的沟通！附件/下文为您整理的 {{项目名}} 合作方案与报价说明，供您内部评估参考：

            - 合作亮点：
            - 预计排期：

            不知您本周哪天方便，我们可以约 20 分钟线上会议进一步确认细节？期待您的回复！

            祝商祺
            {{发件人}}
            """,
            isBuiltIn: true
        ),
        MailTemplate(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000004")!,
            name: "请假 / 调休申请",
            category: "行政办公",
            subject: "【请假申请】{{发件人}} - {{日期}}",
            body: """
            主管您好：

            因个人事宜，现申请休假/调休，具体安排如下：

            - 请假类型：年假 / 调休 / 事假
            - 起止时间：____年__月__日 至 ____年__月__日（共 __ 天）
            - 工作交接：期间常规事项已同步交接给 ____，紧急事务可通过手机/微信联系。

            望批准，感谢！

            {{发件人}}
            """,
            isBuiltIn: true
        ),
        MailTemplate(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000005")!,
            name: "面试邀约 / 感谢跟进",
            category: "求职招聘",
            subject: "感谢安排面试与后续沟通 - {{发件人}}",
            body: """
            {{收件人}} 您好：

            非常感谢今天抽出宝贵时间与我交流，通过本次沟通我对贵团队的业务方向与技术文化有了更深入的了解，也更加期待有机会加入团队贡献价值。

            如后续需要补充作品集、代码或任何资料，请随时告知。祝您工作顺利！

            此致
            {{发件人}}
            """,
            isBuiltIn: true
        ),
        MailTemplate(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000006")!,
            name: "English Follow-Up",
            category: "English",
            subject: "Quick Follow-Up: {{项目名}}",
            body: """
            Hi {{收件人}},

            Hope your week is going well. I'm writing to briefly follow up on {{项目名}} and check if you need any additional details from our side.

            Please let me know a convenient time to connect if you'd like to walk through the next steps together.

            Best regards,
            {{发件人}}
            """,
            isBuiltIn: true
        )
    ]
}
