import Foundation
import Testing
@testable import EnvFileClaimKit

/// The parsers against what Docker did with the same bytes (`Scripts/oracle/readers.py` and `extra.py`, Docker
/// Compose 2.32.4, Engine 27.4.0): every key of every case, for `env_file:`, the project `.env` and `docker run`.
struct ParityTests {
    struct Reader: Decodable {
        let exit: Int
        let stderr: String
        let values: [String: String?]
    }

    struct Case: Decodable {
        let bytes: String
        let host: [String: String]
        let keys: [String]
        let dotenv: Reader
        let envfile: Reader
        let dockerrun: Reader

        /// The file's bytes: the JSON holds them as Latin-1 text.
        var text: String {
            let data = Data(bytes.unicodeScalars.map { UInt8($0.value) })
            return String(decoding: data, as: UTF8.self)
        }
    }

    static func load(_ name: String) throws -> [String: Case] {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Oracle"))
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any] ?? [:]
        var cases: [String: Case] = [:]
        for (key, value) in object where !key.hasPrefix("_") {
            let data = try JSONSerialization.data(withJSONObject: value)
            cases[key] = try JSONDecoder().decode(Case.self, from: data)
        }
        return cases
    }

    static func flat(_ value: String??) -> String? {
        value.flatMap(\.self)
    }

    static func compare(_ reader: Reader, _ parse: EnvFileParse, keys: [String], name: String) {
        #expect((reader.exit != 0) == (parse.error != nil), "\(name): exit \(reader.exit), error \(parse.error ?? "-")")
        guard reader.exit == 0 else { return }
        for key in keys {
            #expect(flat(parse.value(of: key)) == reader.values[key].flatMap(\.self), "\(name) \(key)")
        }
    }

    @Test(arguments: ["readers", "extra", "extra2"])
    func everyCase(file: String) throws {
        let cases = try Self.load(file)
        #expect(cases.count >= 9)
        for (name, item) in cases.sorted(by: { $0.key < $1.key }) {
            let compose = EnvFileParser.parse(item.text, syntax: .compose, host: item.host)
            Self.compare(item.envfile, compose, keys: item.keys, name: "\(name) env_file")
            Self.compare(item.dockerrun, EnvFileParser.parse(item.text, syntax: .dockerRun, host: item.host),
                         keys: item.keys, name: "\(name) docker run")
            // The `.env` harness could not name every key in `${...}`; it reports the rest as unset or not at all.
            guard !item.dotenv.stderr.contains("must be a mapping") else { continue }
            #expect((item.dotenv.exit != 0) == (compose.error != nil), "\(name) .env")
            for key in item.keys where key == key.trimmed && !key.contains("\u{FEFF}") && item.dotenv.exit == 0 {
                let seen = item.dotenv.values[key].flatMap(\.self)
                #expect(Self.flat(compose.value(of: key)) == (seen == "__UNSET__" ? nil : seen), "\(name) .env \(key)")
            }
        }
    }

    /// `env_file:` with `format: raw` (`extra.json` and `extra2.json`'s raw cases) and `docker compose --env-file`.
    @Test func rawAndFlag() throws {
        let raw = EnvFileParser.parse("A=one\nV='${A}' # note\nW=\"q\"\n", syntax: .composeRaw)
        #expect(raw.value(of: "V") == .some("'${A}' # note"))
        #expect(raw.value(of: "W") == .some("\"q\""))
        #expect(raw.keys == ["A", "V", "W"])
        let flag = EnvFileParser.parse("V='hello world' # note\n", syntax: .compose)
        #expect(flag.value(of: "V") == .some("hello world"))
        let url = try #require(Bundle.module.url(forResource: "extra2", withExtension: "json", subdirectory: "Oracle"))
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any] ?? [:]
        let cases = try #require(object["_raw"] as? [String: [String: Any]])
        #expect(cases.count == 13)
        for (name, item) in cases {
            let bytes = try #require(item["bytes"] as? String)
            let text = String(decoding: Data(bytes.unicodeScalars.map { UInt8($0.value) }), as: UTF8.self)
            let parse = EnvFileParser.parse(text, syntax: .composeRaw, host: ["V": "fromhost"])
            let exit = try #require(item["exit"] as? Int)
            #expect((exit != 0) == (parse.error != nil), "\(name)")
            guard exit == 0, let values = item["values"] as? [String: Any] else { continue }
            for key in ["V", "W"] {
                #expect(Self.flat(parse.value(of: key)) == values[key] as? String, "\(name) \(key)")
            }
        }
    }
}
