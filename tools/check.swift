// Architecture check: reads the rules in `Telekin - Architecture.json` from the
// spec snapshot and checks the Swift files under Sources/ against them
// (`Telekin - Architecture.md`, *Checks*). Run from the repo root (`make check`).
// Exit 0: every active rule holds. Exit 1: a rule is broken, or the JSON is not
// one this script understands; every finding names file, line and rule.
import Foundation

let rulesPath = "spec/files/Telekin - Architecture.json"
let sourcesPath = "Sources"

struct Rule {
    let rule: String
    let active: Bool
    let note: String?
}

struct ImportRule {
    let rule: Rule
    let allowed: Set<String>
}

struct ForbiddenRule {
    let rule: Rule
    let text: String
}

struct Module {
    let id: String
    let path: String
    let imports: ImportRule?
    let forbidden: [ForbiddenRule]
}

struct Failure: Error { let message: String }

func fail(_ message: String) -> Failure { Failure(message: message) }

/// The object at `value`, with only the keys in `allowed`: an unknown key fails, a rule is never skipped silently.
func object(_ value: Any?, _ context: String, allowed: Set<String>, required: Set<String>) throws -> [String: Any] {
    guard let dictionary = value as? [String: Any] else { throw fail("\(rulesPath): \(context) is not an object") }
    for key in dictionary.keys.sorted() where !allowed.contains(key) {
        throw fail("\(rulesPath): unknown key \"\(key)\" in \(context)")
    }
    for key in required.sorted() where dictionary[key] == nil {
        throw fail("\(rulesPath): \(context) lacks \"\(key)\"")
    }
    return dictionary
}

func string(_ value: Any?, _ context: String) throws -> String {
    guard let string = value as? String else { throw fail("\(rulesPath): \(context) is not a string") }
    return string
}

func parseRule(_ dictionary: [String: Any], _ context: String) throws -> Rule {
    guard let active = dictionary["active"] as? Bool else { throw fail("\(rulesPath): \(context).active is not true or false") }
    let note = try dictionary["note"].map { try string($0, "\(context).note") }
    return Rule(rule: try string(dictionary["rule"], "\(context).rule"), active: active, note: note)
}

func parseModules(_ data: Data) throws -> [Module] {
    let json = try JSONSerialization.jsonObject(with: data)
    let root = try object(json, "the file", allowed: ["version", "modules"], required: ["version", "modules"])
    guard root["version"] as? Int == 1 else { throw fail("\(rulesPath): version is not 1") }
    guard let list = root["modules"] as? [Any] else { throw fail("\(rulesPath): modules is not a list") }
    return try list.enumerated().map { index, entry in
        let context = "modules[\(index)]"
        let module = try object(entry, context, allowed: ["id", "path", "imports", "forbidden"], required: ["id", "path"])
        let imports = try module["imports"].map { value -> ImportRule in
            let dictionary = try object(value, "\(context).imports", allowed: ["rule", "active", "allowed", "note"],
                                        required: ["rule", "active", "allowed"])
            guard let allowed = dictionary["allowed"] as? [String] else { throw fail("\(rulesPath): \(context).imports.allowed is not a list of names") }
            return ImportRule(rule: try parseRule(dictionary, "\(context).imports"), allowed: Set(allowed))
        }
        let forbidden = try (module["forbidden"] as? [Any] ?? []).enumerated().map { number, value -> ForbiddenRule in
            let place = "\(context).forbidden[\(number)]"
            let dictionary = try object(value, place, allowed: ["rule", "text", "active", "note"], required: ["rule", "text", "active"])
            return ForbiddenRule(rule: try parseRule(dictionary, place), text: try string(dictionary["text"], "\(place).text"))
        }
        return Module(id: try string(module["id"], "\(context).id"), path: try string(module["path"], "\(context).path"),
                      imports: imports, forbidden: forbidden)
    }
}

func swiftFiles(under path: String) -> [String] {
    guard let walker = FileManager.default.enumerator(atPath: path) else { return [] }
    return walker.compactMap { $0 as? String }.filter { $0.hasSuffix(".swift") }.map { "\(path)/\($0)" }.sorted()
}

/// The module whose path is the longest prefix of the file's path, on whole path components.
func module(of file: String, in modules: [Module]) -> Module? {
    modules.filter { file.hasPrefix($0.path + "/") }.max { $0.path.count < $1.path.count }
}

let importPattern = try! NSRegularExpression(
    pattern: #"^\s*(?:@\w+(?:\([^)]*\))?\s+)*(?:(?:public|internal|package|private|fileprivate)\s+)?import\s+(?:(?:typealias|struct|class|enum|protocol|let|var|func)\s+)?([A-Za-z_][A-Za-z0-9_]*)"#)

func check(_ modules: [Module]) throws -> [String] {
    var findings: [String] = []
    for module in modules {
        var isDirectory: ObjCBool = false
        if !FileManager.default.fileExists(atPath: module.path, isDirectory: &isDirectory) || !isDirectory.boolValue {
            findings.append("\(module.path): module \(module.id): folder is missing")
        }
    }
    for file in swiftFiles(under: sourcesPath) {
        guard let owner = module(of: file, in: modules) else {
            findings.append("\(file): belongs to no module in \(rulesPath)")
            continue
        }
        let text = try String(contentsOfFile: file, encoding: .utf8)
        for (index, line) in text.components(separatedBy: "\n").enumerated() {
            if let rule = owner.imports, rule.rule.active,
               let match = importPattern.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
               let range = Range(match.range(at: 1), in: line), !rule.allowed.contains(String(line[range])) {
                findings.append("\(file):\(index + 1): \(rule.rule.rule): module \(owner.id) must not import \(line[range]) (allowed: \(rule.allowed.sorted().joined(separator: ", ")))")
            }
            for rule in owner.forbidden where rule.rule.active && line.contains(rule.text) {
                findings.append("\(file):\(index + 1): \(rule.rule.rule): module \(owner.id) must not contain \"\(rule.text)\"")
            }
        }
    }
    return findings
}

func report(inactive modules: [Module]) {
    for module in modules {
        var rules: [(Rule, String)] = module.forbidden.map { ($0.rule, "forbidden \"\($0.text)\"") }
        if let imports = module.imports { rules.append((imports.rule, "imports")) }
        for (rule, what) in rules where !rule.active {
            print("inactive: \(rule.rule) \(what) in \(module.id)\(rule.note.map { " - \($0)" } ?? "")")
        }
    }
}

func main() -> Int32 {
    do {
        let modules = try parseModules(try Data(contentsOf: URL(fileURLWithPath: rulesPath)))
        let findings = try check(modules)
        report(inactive: modules)
        findings.forEach { print($0) }
        if findings.isEmpty { print("make check: all active rules hold") }
        return findings.isEmpty ? 0 : 1
    } catch let failure as Failure {
        print(failure.message)
        return 1
    } catch {
        print("\(rulesPath): \(error.localizedDescription)")
        return 1
    }
}

exit(main())
