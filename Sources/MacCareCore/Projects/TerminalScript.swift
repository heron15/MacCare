// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Opens a command in Terminal through a small file, so MacCare needs no permission to control other apps.
public enum TerminalScript {
    /// The file removes itself when it starts.
    public static func write(command: String?, folder: String, to directory: URL = FileManager.default.temporaryDirectory) throws -> URL {
        let url = directory.appending(path: "MacCare-\(UUID().uuidString.prefix(8)).command")
        try text(command: command, folder: folder).write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
        return url
    }

    /// Uses the user's own shell with their settings, and leaves it open after the command ends.
    static func text(command: String?, folder: String) -> String {
        let start = #"exec "${SHELL:-/bin/zsh}" -i -l"#
        let run = command.map { command in
            let title = AndroidClient.quoted("▶ " + command)
            return "printf '%s\\n\\n' \(title)\n\"${SHELL:-/bin/zsh}\" -i -l -c \(AndroidClient.quoted(command))\n"
        }
        return """
        #!/bin/sh
        rm -f -- "$0"
        cd -- \(AndroidClient.quoted(folder)) || exit 1
        \(run ?? "")\(start)

        """
    }
}
