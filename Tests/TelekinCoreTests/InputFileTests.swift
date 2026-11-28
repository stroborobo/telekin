import Foundation
import Testing
@testable import TelekinCore

// The settings file keeps its format (architecture decision AD-5): an input is written with the `name`, `stick`
// and `stickID` that version 1.2.4 wrote. `golden` was produced by that version's encoder from the inputs of
// both Joy-Cons and of a gamepad: "family|name|stick|stickID" ("-" for no stickID).

private let golden = [
    "jr|ZR|none|-",
    "jr|R|none|-",
    "jr|SL|none|-",
    "jr|SR|none|-",
    "jr|X|none|-",
    "jr|Y|none|-",
    "jr|A|none|-",
    "jr|B|none|-",
    "jr|+|none|-",
    "jr|Home|none|-",
    "jr|Stick press|none|-",
    "jr|Stick ↑|direction|-",
    "jr|Stick ←|direction|-",
    "jr|Stick →|direction|-",
    "jr|Stick ↓|direction|-",
    "jr|Stick|free|-",
    "jl|ZL|none|-",
    "jl|L|none|-",
    "jl|SL|none|-",
    "jl|SR|none|-",
    "jl|Up|none|-",
    "jl|Left|none|-",
    "jl|Right|none|-",
    "jl|Down|none|-",
    "jl|−|none|-",
    "jl|Capture|none|-",
    "jl|Stick press|none|-",
    "jl|Stick ↑|direction|-",
    "jl|Stick ←|direction|-",
    "jl|Stick →|direction|-",
    "jl|Stick ↓|direction|-",
    "jl|Stick|free|-",
    "pad|Left Shoulder|none|-",
    "pad|Right Shoulder|none|-",
    "pad|Left Trigger|none|-",
    "pad|Right Trigger|none|-",
    "pad|Button A|none|-",
    "pad|Button B|none|-",
    "pad|Button X|none|-",
    "pad|Button Y|none|-",
    "pad|Direction Pad Up|none|-",
    "pad|Direction Pad Left|none|-",
    "pad|Direction Pad Right|none|-",
    "pad|Direction Pad Down|none|-",
    "pad|Button Menu|none|-",
    "pad|Button Options|none|-",
    "pad|Button Home|none|-",
    "pad|Left Thumbstick Button|none|-",
    "pad|Left Thumbstick Up|direction|Left Thumbstick",
    "pad|Left Thumbstick Left|direction|Left Thumbstick",
    "pad|Left Thumbstick Right|direction|Left Thumbstick",
    "pad|Left Thumbstick Down|direction|Left Thumbstick",
    "pad|Left Thumbstick|free|Left Thumbstick",
    "pad|Right Thumbstick Button|none|-",
    "pad|Right Thumbstick Up|direction|Right Thumbstick",
    "pad|Right Thumbstick Left|direction|Right Thumbstick",
    "pad|Right Thumbstick Right|direction|Right Thumbstick",
    "pad|Right Thumbstick Down|direction|Right Thumbstick",
    "pad|Right Thumbstick|free|Right Thumbstick",
]

private struct Written { let family: String, name: String, stick: String, stickID: String? }

private let written: [Written] = golden.map { line in
    let parts = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
    return Written(family: parts[0], name: parts[1], stick: parts[2], stickID: parts[3] == "-" ? nil : parts[3])
}

private func inputs(_ family: String) -> [Input] {
    switch family {
    case "jr": JoyConLayout.right.inputs
    case "jl": JoyConLayout.left.inputs
    default: GamepadLayout.inputs
    }
}

private func fields(_ input: Input) throws -> [String: String] {
    try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(input)) as? [String: String])
}

@Test(arguments: ["jr", "jl", "pad"])
func everyInputIsWrittenAsVersion124WroteIt(family: String) throws {
    let expected = written.filter { $0.family == family }
    let actual = inputs(family)
    #expect(actual.count == expected.count)
    for (input, line) in zip(actual, expected) {
        var want = ["name": line.name, "stick": line.stick]
        want["stickID"] = line.stickID
        #expect(try fields(input) == want, "\(line.name)")
    }
}

@Test func everyWrittenInputLoadsToTheInputItCameFrom() throws {
    for family in ["jr", "jl", "pad"] {
        for (input, line) in zip(inputs(family), written.filter { $0.family == family }) {
            var object = ["name": line.name, "stick": line.stick]
            object["stickID"] = line.stickID
            let data = try JSONSerialization.data(withJSONObject: object)
            #expect(try JSONDecoder().decode(Input.self, from: data) == input, "\(line.name)")
        }
    }
}

/// A settings file in the format 1.2.4 writes (pretty printed, keys sorted), one mapping per input, written from
/// `golden` and not by the code under test.
private func fileWithEveryInput() -> String {
    func device(_ name: String, family: String?, inputs: [Written], idBlock: Int) -> String {
        let mappings = inputs.enumerated().map { index, line in
            let stickID = line.stickID.map { ",\n            \"stickID\" : \"\($0)\"" } ?? ""
            return """
                    {
                      "enabled" : true,
                      "id" : "00000000-0000-0000-\(String(format: "%04d", idBlock))-\(String(format: "%012d", index))",
                      "input" : {
                        "name" : "\(line.name)",
                        "stick" : "\(line.stick)"\(stickID)
                      },
                      "modifiers" : [

                      ]
                    }
            """
        }.joined(separator: ",\n")
        let family = family.map { "\n        \"family\" : \"\($0)\"," } ?? ""
        return """
            {
              "deadZonePercent" : 15,
              "deviceType" : {\(family)
                "name" : "\(name)"
              },
              "mappings" : [
        \(mappings)
              ],
              "stickMode" : "precise"
            }
        """
    }
    let devices = [
        device("Joy-Con (R)", family: nil, inputs: written.filter { $0.family == "jr" }, idBlock: 0),
        device("Joy-Con (L)", family: nil, inputs: written.filter { $0.family == "jl" }, idBlock: 1),
        device("Xbox One", family: "gamepad", inputs: written.filter { $0.family == "pad" }, idBlock: 2),
    ].joined(separator: ",\n")
    return "{\n  \"devices\" : [\n\(devices)\n  ],\n  \"version\" : 2\n}"
}

@Test func aFileWithEveryInputOfBothJoyConsAndAGamepadIsWrittenBackByteForByte() throws {
    let directory = try temporaryDirectory()
    let url = directory.appendingPathComponent("settings.json")
    let text = fileWithEveryInput()
    try Data(text.utf8).write(to: url)

    let file = SettingsFile(url: url)
    let loaded = file.load()
    #expect(loaded.error == nil)
    #expect(loaded.devices.map(\.mappings.count) == [16, 16, 27])
    #expect(loaded.devices[0].mappings.map { $0.input! } == JoyConLayout.right.inputs)
    #expect(loaded.devices[1].mappings.map { $0.input! } == JoyConLayout.left.inputs)
    #expect(loaded.devices[2].mappings.map { $0.input! } == GamepadLayout.inputs)

    try file.save(loaded.devices)
    #expect(try String(contentsOf: url, encoding: .utf8) == asCurrentVersion(text))
}

@Test func aFileAsVersion124WroteItWithModifiersIsWrittenBackByteForByte() throws {
    let url = try temporaryDirectory().appendingPathComponent("settings.json")
    let text = #"""
{
  "devices" : [
    {
      "deadZonePercent" : 15,
      "deviceType" : {
        "name" : "Joy-Con (R)"
      },
      "mappings" : [
        {
          "action" : {
            "effect" : "keyCombo",
            "keys" : {
              "key" : "F12",
              "modifiers" : [
                "command"
              ]
            }
          },
          "enabled" : true,
          "id" : "00000000-0000-0000-0000-000000000001",
          "input" : {
            "name" : "Stick ↑",
            "stick" : "direction"
          },
          "modifiers" : [
            {
              "name" : "ZR",
              "stick" : "none"
            }
          ]
        },
        {
          "action" : {
            "effect" : "scroll"
          },
          "enabled" : false,
          "id" : "00000000-0000-0000-0000-000000000002",
          "input" : {
            "name" : "Stick",
            "stick" : "free"
          },
          "modifiers" : [

          ]
        }
      ],
      "stickMode" : "precise"
    },
    {
      "deadZonePercent" : 20,
      "deviceType" : {
        "family" : "gamepad",
        "name" : "Xbox One"
      },
      "mappings" : [
        {
          "enabled" : true,
          "id" : "00000000-0000-0000-0000-000000000003",
          "input" : {
            "name" : "Right Thumbstick Left",
            "stick" : "direction",
            "stickID" : "Right Thumbstick"
          },
          "modifiers" : [
            {
              "name" : "Left Thumbstick Button",
              "stick" : "none"
            }
          ]
        },
        {
          "action" : {
            "effect" : "mouseMove"
          },
          "enabled" : true,
          "id" : "00000000-0000-0000-0000-000000000004",
          "input" : {
            "name" : "Left Thumbstick",
            "stick" : "free",
            "stickID" : "Left Thumbstick"
          },
          "modifiers" : [

          ]
        }
      ],
      "stickMode" : "precise"
    }
  ],
  "version" : 2
}
"""#
    try Data(text.utf8).write(to: url)
    let file = SettingsFile(url: url)
    let loaded = file.load()
    #expect(loaded.error == nil)
    #expect(loaded.devices[0].mappings[0].modifiers == [.button("ZR")])
    #expect(loaded.devices[0].mappings[0].input == .stick(.up))
    #expect(loaded.devices[1].mappings[0].modifiers == [.press(.left)])
    #expect(loaded.devices[1].mappings[0].input == .direction(.left, .right))
    #expect(loaded.devices[1].mappings[1].input == .free(.left))
    try file.save(loaded.devices)
    #expect(try String(contentsOf: url, encoding: .utf8) == asCurrentVersion(text))
}

// MARK: refused files

private func fileWith(modifier: String? = nil, input: String) -> String {
    #"""
    {"version": 2, "devices": [{"deviceType": {"name": "Joy-Con (R)"}, "deadZonePercent": 15, "stickMode": "precise",
    "mappings": [{"id": "00000000-0000-0000-0000-000000000001", "enabled": true, "modifiers": [\#(modifier ?? "")],
    "input": \#(input)}]}]}
    """#
}

@Test func aFileWithTheFreeStickAsModifierIsRefusedAndMovedAside() throws {
    let directory = try temporaryDirectory()
    let url = directory.appendingPathComponent("settings.json")
    try Data(fileWith(modifier: #"{"name": "Stick", "stick": "free"}"#, input: #"{"name": "A", "stick": "none"}"#).utf8).write(to: url)
    let loaded = SettingsFile(url: url).load()
    #expect(loaded.error != nil)
    #expect(loaded.devices.isEmpty)
    #expect(!FileManager.default.fileExists(atPath: url.path), "moved aside, never overwritten")
    #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).contains { $0.hasPrefix("settings.broken-") })
}

@Test func aFileWithAGamepadFreeStickAsModifierIsRefused() throws {
    let url = try temporaryDirectory().appendingPathComponent("settings.json")
    let free = #"{"name": "Left Thumbstick", "stick": "free", "stickID": "Left Thumbstick"}"#
    try Data(fileWith(modifier: free, input: #"{"name": "A", "stick": "none"}"#).utf8).write(to: url)
    #expect(SettingsFile(url: url).load().error != nil)
}

@Test(arguments: [
    #"{"name": "Stick", "stick": "direction"}"#,
    #"{"name": "A", "stick": "free"}"#,
    #"{"name": "A", "stick": "direction"}"#,
    #"{"name": "Stick ↑", "stick": "free"}"#,
    #"{"name": "Stick ↑", "stick": "none"}"#,
    #"{"name": "Stick", "stick": "free", "stickID": "Left Thumbstick"}"#,
    #"{"name": "Stick ↑", "stick": "direction", "stickID": "Left Thumbstick"}"#,
    #"{"name": "Left Thumbstick Up", "stick": "direction"}"#,
    #"{"name": "Left Thumbstick Up", "stick": "direction", "stickID": "Right Thumbstick"}"#,
    #"{"name": "Left Thumbstick Up", "stick": "direction", "stickID": "Middle Thumbstick"}"#,
    #"{"name": "Left Thumbstick", "stick": "free"}"#,
    #"{"name": "Button A", "stick": "none", "stickID": "Left Thumbstick"}"#,
    #"{"name": "A", "stick": "sideways"}"#,
])
func aFileWithAnInputThatDoesNotFitItsStickIsRefused(input: String) throws {
    let url = try temporaryDirectory().appendingPathComponent("settings.json")
    try Data(fileWith(input: input).utf8).write(to: url)
    let loaded = SettingsFile(url: url).load()
    #expect(loaded.error != nil, "\(input)")
    #expect(loaded.devices.isEmpty)
}

@Test func theFreeStickLoadsAsTheMappingsInputButNotAsAModifier() throws {
    let directory = try temporaryDirectory()
    let url = directory.appendingPathComponent("settings.json")
    try Data(fileWith(input: #"{"name": "Stick", "stick": "free"}"#).utf8).write(to: url)
    let loaded = SettingsFile(url: url).load()
    #expect(loaded.error == nil)
    #expect(loaded.devices[0].mappings[0].input == .freeStick)
}

/// What a version 2 file is written back as: the same, with no apps and the current version (4, spec 1.4.0).
private func asCurrentVersion(_ text: String) -> String {
    text.replacingOccurrences(of: "{\n  \"devices\"", with: "{\n  \"apps\" : [\n\n  ],\n  \"devices\"")
        .replacingOccurrences(of: "\"version\" : 2", with: "\"version\" : 4")
}
