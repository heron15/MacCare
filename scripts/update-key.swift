// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.
//
// Signs a release so that MacCare can check an update before it installs it.
//
//   swift scripts/update-key.swift public        prints the public key that belongs in AppInfo.swift.
//                                                Creates the private key the first time.
//   swift scripts/update-key.swift sign <file>   prints the signature of a file
//
// The private key is kept in ~/.config/maccare/update-key, or in the file named by MACCARE_UPDATE_KEY.
// Keep a copy somewhere safe and never commit it: without it, installed copies refuse your next version.

import CryptoKit
import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

let keyFile = URL(fileURLWithPath: ProcessInfo.processInfo.environment["MACCARE_UPDATE_KEY"] ?? NSHomeDirectory() + "/.config/maccare/update-key")

func loadKey(createIfMissing: Bool) -> Curve25519.Signing.PrivateKey {
    if let text = try? String(contentsOf: keyFile, encoding: .utf8) {
        guard let data = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: data) else { fail("\(keyFile.path) is not a valid key.") }
        return key
    }
    guard createIfMissing else { fail("No key at \(keyFile.path). Run `swift scripts/update-key.swift public` first.") }
    let key = Curve25519.Signing.PrivateKey()
    do {
        try FileManager.default.createDirectory(at: keyFile.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard FileManager.default.createFile(atPath: keyFile.path, contents: Data(key.rawRepresentation.base64EncodedString().utf8), attributes: [.posixPermissions: 0o600]) else {
            fail("Could not write \(keyFile.path).")
        }
    } catch {
        fail(error.localizedDescription)
    }
    FileHandle.standardError.write(Data("Created a new key at \(keyFile.path). Keep a copy somewhere safe.\n".utf8))
    return key
}

let arguments = Array(CommandLine.arguments.dropFirst())
switch arguments.first {
case "public" where arguments.count == 1:
    print(loadKey(createIfMissing: true).publicKey.rawRepresentation.base64EncodedString())
case "sign" where arguments.count == 2:
    guard let handle = FileHandle(forReadingAtPath: arguments[1]) else { fail("Cannot read \(arguments[1]).") }
    var hash = SHA256()
    while let data = try? handle.read(upToCount: 1 << 20), !data.isEmpty { hash.update(data: data) }
    do {
        print(try loadKey(createIfMissing: false).signature(for: Data(hash.finalize())).base64EncodedString())
    } catch {
        fail(error.localizedDescription)
    }
default:
    fail("Usage: swift scripts/update-key.swift public | sign <file>")
}
