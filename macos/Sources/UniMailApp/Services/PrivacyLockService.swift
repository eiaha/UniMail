import Foundation
import LocalAuthentication

/// Native macOS Touch ID / Apple Watch / Login Password authentication service for UniMail Privacy Lock.
@MainActor
enum PrivacyLockService {
    static var biometryLabel: String {
        let context = LAContext()
        var err: NSError?
        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err) {
            switch context.biometryType {
            case .touchID: return "Touch ID"
            case .faceID: return "Face ID"
            default: return L("生物识别")
            }
        }
        return L("系统密码")
    }

    static func authenticate(reason: String? = nil) async -> (success: Bool, errorMessage: String?) {
        let resolvedReason = reason ?? L("解锁 UniMail 以查看您的邮件")
        let context = LAContext()
        context.localizedFallbackTitle = L("使用登录密码")
        var canError: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &canError) else {
            return (false, canError?.localizedDescription ?? L("当前设备不支持系统解锁认证"))
        }
        return await withCheckedContinuation { continuation in
            context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: resolvedReason) { success, error in
                if success {
                    continuation.resume(returning: (true, nil))
                } else {
                    let nsErr = error as NSError?
                    let isCancelled = nsErr?.code == LAError.userCancel.rawValue
                        || nsErr?.code == LAError.appCancel.rawValue
                        || nsErr?.code == LAError.systemCancel.rawValue
                    continuation.resume(returning: (false, isCancelled ? nil : error?.localizedDescription))
                }
            }
        }
    }
}
