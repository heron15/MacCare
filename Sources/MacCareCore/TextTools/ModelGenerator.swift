// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Writes data classes for a JSON example.
public enum ModelGenerator {
    public enum Language: String, Sendable, CaseIterable, Identifiable {
        case dart = "Dart", typeScript = "TypeScript"

        public var id: Self { self }
    }

    public static func generate(_ json: String, name: String, language: Language) throws -> String {
        let value = try JSONValue(parsing: json)
        var schema = Schema()
        let root = Identifier.type(name.isEmpty ? "Model" : name)
        switch Shape(value) {
        case let .object(fields): schema.addType(root, fields: fields)
        case let .list(.object(fields)): schema.addType(root, fields: fields)
        default: throw TextToolError("Models need a JSON object, or a list of objects.")
        }
        return switch language {
        case .dart: schema.types.map(DartWriter.write).joined(separator: "\n")
        case .typeScript: schema.types.map(TypeScriptWriter.write).joined(separator: "\n")
        }
    }
}

// MARK: - What the example looks like

/// The type of a value. Items of a list are combined, so a field that one item lacks becomes optional.
private indirect enum Shape: Equatable {
    struct Field: Equatable {
        let key: String
        var shape: Shape
        var isOptional = false
    }

    /// Only `null` or an empty list was seen.
    case unknown
    case bool, integer, decimal, string, mixed
    case optional(Shape)
    case list(Shape)
    case object([Field])

    init(_ value: JSONValue) {
        switch value {
        case .null: self = .unknown
        case .bool: self = .bool
        case .string: self = .string
        case let .number(text): self = Int64(text) == nil ? .decimal : .integer
        case let .array(values): self = .list(Self.combine(values))
        case let .object(members):
            var fields: [Field] = []
            // The last one wins when a key appears twice, as in every JSON reader.
            for member in members {
                let field = Field(key: member.key, shape: Shape(member.value))
                if let index = fields.firstIndex(where: { $0.key == member.key }) { fields[index] = field } else { fields.append(field) }
            }
            self = .object(fields)
        }
    }

    private static func combine(_ values: [JSONValue]) -> Shape {
        guard let first = values.first else { return .unknown }
        let hasNull = values.contains(.null)
        let shape = values.dropFirst().reduce(Shape(first)) { $0.merged(with: Shape($1)) }
        if case .optional = shape { return shape }
        return hasNull && shape != .unknown ? .optional(shape) : shape
    }

    private func merged(with other: Shape) -> Shape {
        switch (self, other) {
        case _ where self == other: self
        case let (.optional(shape), other), let (other, .optional(shape)): .optional(other == .unknown ? shape : shape.merged(with: other.required))
        case let (.unknown, shape), let (shape, .unknown): shape
        case (.integer, .decimal), (.decimal, .integer): .decimal
        case let (.list(a), .list(b)): .list(a.merged(with: b))
        case let (.object(a), .object(b)): .object(Self.merge(a, b))
        default: .mixed
        }
    }

    private var required: Shape { if case let .optional(shape) = self { shape } else { self } }

    private static func merge(_ a: [Field], _ b: [Field]) -> [Field] {
        let known = Dictionary(uniqueKeysWithValues: b.map { ($0.key, $0) })
        let names = Set(a.map(\.key))
        return a.map { field in
            guard let other = known[field.key] else { return Field(key: field.key, shape: field.shape, isOptional: true) }
            let hasNull = (field.shape == .unknown) != (other.shape == .unknown)
            return Field(key: field.key, shape: field.shape.merged(with: other.shape), isOptional: field.isOptional || other.isOptional || hasNull)
        } + b.filter { !names.contains($0.key) }.map { Field(key: $0.key, shape: $0.shape, isOptional: true) }
    }
}

// MARK: - Classes to write

private struct ModelType {
    let name: String
    let fields: [ModelField]
}

private struct ModelField {
    let key: String
    let type: FieldType
    let isOptional: Bool
}

private indirect enum FieldType: Equatable {
    case bool, integer, decimal, string, anything
    case optional(FieldType)
    case list(FieldType)
    case model(String)
}

private struct Schema {
    private(set) var types: [ModelType] = []
    private var shapes: [String: [Shape.Field]] = [:]

    /// Returns the name used, which has a number when another class already has the name.
    @discardableResult
    mutating func addType(_ wanted: String, fields: [Shape.Field]) -> String {
        if let same = shapes.first(where: { $0.value == fields && $0.key.hasPrefix(wanted) })?.key { return same }
        var name = wanted
        var number = 2
        while shapes[name] != nil {
            name = "\(wanted)\(number)"
            number += 1
        }
        shapes[name] = fields
        // Kept before the classes it uses, so the file reads from the top down.
        let index = types.count
        types.append(ModelType(name: name, fields: []))
        types[index] = ModelType(name: name, fields: fields.map { field in
            var type = fieldType(field.shape, key: field.key)
            var isOptional = field.isOptional
            if case let .optional(inner) = type { (type, isOptional) = (inner, true) }
            return ModelField(key: field.key, type: type, isOptional: isOptional)
        })
        return name
    }

    private mutating func fieldType(_ shape: Shape, key: String) -> FieldType {
        switch shape {
        case .unknown, .mixed: .anything
        case .bool: .bool
        case .integer: .integer
        case .decimal: .decimal
        case .string: .string
        case let .optional(shape): .optional(fieldType(shape, key: key))
        case let .list(shape): .list(fieldType(shape, key: Identifier.singular(key)))
        case let .object(fields): .model(addType(Identifier.type(key), fields: fields))
        }
    }
}

private enum Identifier {
    static func type(_ text: String) -> String {
        let name = words(text).map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
        if name.isEmpty { return "Model" }
        let safe = name.first!.isNumber ? "Model" + name : name
        // These names belong to the languages themselves.
        return ["String", "Object", "List", "Map", "Set", "Function", "Type", "Date", "Array", "Number", "Boolean", "Record", "Error", "Symbol", "Promise", "Null"]
            .contains(safe) ? safe + "Model" : safe
    }

    static func variable(_ text: String) -> String {
        let words = words(text)
        guard let first = words.first else { return "field" }
        let name = first.prefix(1).lowercased() + first.dropFirst() + words.dropFirst().map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
        return name.first!.isNumber ? "value" + name : name
    }

    static func singular(_ text: String) -> String {
        let lower = text.lowercased()
        if lower.hasSuffix("ies"), lower.count > 4 { return text.dropLast(3) + "y" }
        if ["sses", "shes", "ches", "xes"].contains(where: lower.hasSuffix) { return String(text.dropLast(2)) }
        if lower.hasSuffix("s"), !["ss", "us", "is"].contains(where: lower.hasSuffix) { return String(text.dropLast()) }
        return text
    }

    /// Letters and digits only. Text all in capitals becomes normal words.
    private static func words(_ text: String) -> [String] {
        text.split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }.map { part in
            part.allSatisfy { !$0.isLowercase } ? part.lowercased() : String(part)
        }
    }
}

// MARK: - Dart

private enum DartWriter {
    private static let reserved: Set<String> = [
        "abstract", "as", "assert", "async", "await", "base", "break", "case", "catch", "class", "const", "continue", "covariant", "default",
        "deferred", "do", "dynamic", "else", "enum", "export", "extends", "extension", "external", "factory", "false", "final", "finally", "for",
        "get", "hide", "if", "implements", "import", "in", "interface", "is", "late", "library", "mixin", "new", "null", "on", "operator", "part",
        "required", "rethrow", "return", "sealed", "set", "show", "static", "super", "switch", "sync", "this", "throw", "true", "try", "typedef",
        "var", "void", "when", "while", "with", "yield", "hashCode", "runtimeType", "toString", "noSuchMethod", "toJson",
    ]

    static func write(_ type: ModelType) -> String {
        var used: Set<String> = []
        let fields = type.fields.map { ($0, name: uniqueName(for: $0.key, used: &used)) }
        guard !fields.isEmpty else {
            return """
            class \(type.name) {
              const \(type.name)();

              factory \(type.name).fromJson(Map<String, dynamic> json) => const \(type.name)();

              Map<String, dynamic> toJson() => {};
            }

            """
        }
        func lines(_ line: (ModelField, String) -> String) -> String { fields.map { line($0.0, $0.name) }.joined(separator: "\n") }
        return """
        class \(type.name) {
        \(lines { "  final \(typeName($0.type, isOptional: $0.isOptional)) \($1);" })

          const \(type.name)({
        \(lines { $0.isOptional || $0.type == .anything ? "    this.\($1)," : "    required this.\($1)," })
          });

          factory \(type.name).fromJson(Map<String, dynamic> json) {
            return \(type.name)(
        \(lines { "      \($1): \(read("json[\(quoted($0.key))]", $0.type, isOptional: $0.isOptional))," })
            );
          }

          Map<String, dynamic> toJson() {
            return {
        \(lines { "      \(quoted($0.key)): \(write($1, $0.type, isOptional: $0.isOptional))," })
            };
          }
        }

        """
    }

    private static func uniqueName(for key: String, used: inout Set<String>) -> String {
        var name = Identifier.variable(key)
        if reserved.contains(name) { name += "Value" }
        let base = name
        var number = 2
        while !used.insert(name).inserted {
            name = "\(base)\(number)"
            number += 1
        }
        return name
    }

    private static func typeName(_ type: FieldType, isOptional: Bool = false) -> String {
        let name = switch type {
        case .bool: "bool"
        case .integer: "int"
        case .decimal: "double"
        case .string: "String"
        case .anything: "dynamic"
        case let .optional(type): typeName(type, isOptional: true)
        case let .list(type): "List<\(typeName(type))>"
        case let .model(name): name
        }
        return isOptional && !name.hasSuffix("?") && name != "dynamic" ? name + "?" : name
    }

    private static func read(_ source: String, _ type: FieldType, isOptional: Bool) -> String {
        let mark = isOptional ? "?" : ""
        switch type {
        case .bool, .integer, .string: return "\(source) as \(typeName(type))\(mark)"
        case .decimal: return "(\(source) as num\(mark))\(mark).toDouble()"
        case .anything: return source
        case let .optional(type): return read(source, type, isOptional: true)
        case let .list(type):
            let item = read("e", type, isOptional: false)
            guard item != "e" else { return "\(source) as List<dynamic>\(mark)" }
            return "(\(source) as List<dynamic>\(mark))\(mark).map((e) => \(item)).toList()"
        case let .model(name):
            let model = "\(name).fromJson(\(source) as Map<String, dynamic>)"
            return isOptional ? "\(source) == null ? null : \(model)" : model
        }
    }

    private static func write(_ source: String, _ type: FieldType, isOptional: Bool) -> String {
        let mark = isOptional ? "?" : ""
        switch type {
        case .bool, .integer, .decimal, .string, .anything: return source
        case let .optional(type): return write(source, type, isOptional: true)
        case .model: return "\(source)\(mark).toJson()"
        case let .list(type):
            let item = write("e", type, isOptional: false)
            return item == "e" ? source : "\(source)\(mark).map((e) => \(item)).toList()"
        }
    }

    private static func quoted(_ text: String) -> String {
        let escaped = [("\\", "\\\\"), ("'", "\\'"), ("$", "\\$"), ("\n", "\\n"), ("\r", "\\r")]
            .reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
        return "'\(escaped)'"
    }
}

// MARK: - TypeScript

private enum TypeScriptWriter {
    static func write(_ type: ModelType) -> String {
        let fields = type.fields.map { field in
            // A field that is null in the example can be missing or null in real answers.
            "  \(key(field.key))\(field.isOptional ? "?" : ""): \(typeName(field.type))\(field.isOptional && field.type != .anything ? " | null" : "");"
        }
        return (["export interface \(type.name) {"] + fields + ["}"]).joined(separator: "\n") + "\n"
    }

    private static func key(_ text: String) -> String {
        let isPlain = text.wholeMatch(of: /[A-Za-z_$][A-Za-z0-9_$]*/) != nil
        return isPlain ? text : JSONValue.quoted(text)
    }

    private static func typeName(_ type: FieldType) -> String {
        switch type {
        case .bool: return "boolean"
        case .integer, .decimal: return "number"
        case .string: return "string"
        case .anything: return "unknown"
        case let .optional(type): return "\(typeName(type)) | null"
        case let .list(type):
            let name = typeName(type)
            return name.contains(" ") ? "(\(name))[]" : "\(name)[]"
        case let .model(name): return name
        }
    }
}
