import AppKit
import CoreServices
import Foundation
import Security

let keychainService = "be.wielerpraat.velodrome.oauth.v1"
let scheme = "be.wielerpraat.velodrome"

func vault(_ operation: String, _ account: String) -> OSStatus {
    let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: keychainService,
        kSecAttrAccount as String: account,
    ]
    switch operation {
    case "get":
        var read = query
        read[kSecReturnData as String] = true
        read[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(read as CFDictionary, &item)
        if let bytes = item as? Data, status == errSecSuccess {
            FileHandle.standardOutput.write(bytes)
        }
        return status == errSecItemNotFound ? errSecSuccess : status
    case "set":
        let payload = FileHandle.standardInput.readDataToEndOfFile()
        let update: [String: Any] = [kSecValueData as String: payload]
        let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if status != errSecItemNotFound { return status }
        return SecItemAdd(query.merging(update) { _, rhs in rhs } as CFDictionary, nil)
    case "del":
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecItemNotFound ? errSecSuccess : status
    default:
        return errSecParam
    }
}

final class RedirectHandler: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 18) { NSApp.terminate(nil) }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first, url.scheme == scheme, url.host == nil,
              url.path == "/callback", url.fragment == nil,
              let state = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "state" })?.value,
              state.range(of: "^[A-Za-z0-9_-]{20,128}$", options: .regularExpression) != nil
        else { application.terminate(nil); return }
        let root = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Velodrome OAuth")
        guard let content = try? String(contentsOf: root.appendingPathComponent(state), encoding: .utf8),
              let port = UInt16(content), port > 0,
              let endpoint = URL(string: "http://127.0.0.1:\(port)/oauth/callback")
        else { application.terminate(nil); return }
        let session = URLSession(configuration: .ephemeral)
        var request = URLRequest(url: endpoint)
        request.timeoutInterval = 15
        request.httpMethod = "POST"
        request.setValue("text/plain", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(url.absoluteString.utf8)
        session.dataTask(with: request) { _, _, _ in
            DispatchQueue.main.async { application.terminate(nil) }
        }.resume()
    }
}

let args = CommandLine.arguments
if args.count == 4 && args[1] == "--vault" {
    exit(vault(args[2], args[3]) == errSecSuccess ? 0 : 1)
}
if args.count == 2 && args[1] == "--register" {
    exit(LSRegisterURL(Bundle.main.bundleURL as CFURL, true) == noErr ? 0 : 1)
}
let app = NSApplication.shared
let delegate = RedirectHandler()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
