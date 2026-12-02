import Foundation
import UniMailCore

/// Native stdio JSON-RPC 2.0 MCP Server executable (`unimail-mcp`).
/// Connects directly to UniMail's local SQLite store and AES-256-GCM encrypted vault.
@main
struct UniMailMCPMain {
    static func main() async {
        // Ensure stdout is unbuffered for responsive MCP stdio streaming
        setbuf(stdout, nil)

        do {
            let store = try MailStore()
            let secretStore = LocalEncryptedSecretStore(migrateFromLegacyKeychain: false)
            let handler = UniMailMCPHandler(store: store, secretStore: secretStore)

            while let line = readLine(strippingNewline: true) {
                if let responseData = await handler.handleLine(line) {
                    FileHandle.standardOutput.write(responseData)
                    FileHandle.standardOutput.write(Data("\n".utf8))
                }
            }
        } catch {
            let errText = "unimail-mcp startup error: \(error.localizedDescription)\n"
            FileHandle.standardError.write(Data(errText.utf8))
            exit(1)
        }
    }
}
