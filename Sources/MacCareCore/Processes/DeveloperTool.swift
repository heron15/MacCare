// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Developer tools the app recognises and explains.
/// Declaration order is priority: a group is named after its most specific member.
public enum DeveloperTool: Int, Sendable, CaseIterable, Comparable {
    case nextJS, vite, django, flutter, gradle, docker
    case postgres, mysql, redis, mongoDB
    case go, node, python, java

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    public var displayName: String {
        switch self {
        case .nextJS: "Next.js"
        case .vite: "Vite"
        case .django: "Django"
        case .flutter: "Flutter / Dart"
        case .gradle: "Gradle"
        case .docker: "Docker"
        case .postgres: "PostgreSQL"
        case .mysql: "MySQL"
        case .redis: "Redis"
        case .mongoDB: "MongoDB"
        case .go: "Go"
        case .node: "Node.js"
        case .python: "Python"
        case .java: "Java"
        }
    }

    public var explanation: String {
        switch self {
        case .nextJS: "A Next.js server. Stop it when you are not working on this project."
        case .vite: "A Vite dev server. Stop it when you are not working on this project."
        case .django: "A Django server. Stop it when you are not working on this project."
        case .flutter: "Flutter or Dart tooling, such as a running app or the editor's code analysis."
        case .gradle: "Gradle stays in memory after an Android build to speed up the next one. Fine to stop when no build is running."
        case .docker: "Docker's background engine. Stopping it also stops your containers."
        case .postgres, .mysql, .redis, .mongoDB: "A local database server. Apps that use it lose their connection when it stops."
        case .go: "A Go program or Go tooling, such as a local server or the editor's code analysis."
        case .node: "A Node.js program, such as a script, dev server or editor tool."
        case .python: "A Python program, such as a script or local server."
        case .java: "A Java program, often an editor's Java support."
        }
    }

    /// Killing a database without a clean shutdown can lose or damage data.
    public var isDatabase: Bool {
        switch self {
        case .postgres, .mysql, .redis, .mongoDB: true
        default: false
        }
    }

    /// Identifies a tool from its executable and command line.
    static func identify(path: String, arguments: [String]) -> DeveloperTool? {
        let name = path.lastPathComponent.lowercased()
        let commandLine = arguments.joined(separator: " ")

        switch name {
        case "node", "bun", "deno":
            if ["next-server", "/.bin/next", "/next/dist/"].contains(where: commandLine.contains) { return .nextJS }
            if ["/.bin/vite", "/vite/bin/"].contains(where: commandLine.contains) { return .vite }
            return .node
        case "java":
            return commandLine.contains("GradleDaemon") || commandLine.contains("GradleWrapperMain") ? .gradle : .java
        case "dart", "dartvm", "dartaotruntime", "flutter_tester": return .flutter
        case "go", "gopls", "air", "dlv": return .go
        case "postgres": return .postgres
        case "mysqld", "mariadbd": return .mysql
        case "redis-server": return .redis
        case "mongod": return .mongoDB
        default: break
        }
        if name.hasPrefix("python") { return commandLine.contains("manage.py") ? .django : .python }
        if name.hasPrefix("com.docker.") { return .docker }
        // `go run` compiles into a temporary go-build folder.
        if path.contains("/go-build"), path.contains("/exe/") { return .go }
        return nil
    }
}
