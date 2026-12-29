import SwiftUI
import UIKit
import UniformTypeIdentifiers
import CryptoKit
import Security

private enum XenoTab: String, CaseIterable, Identifiable {
    case server = "Server"
    case builder = "JSON Builder"
    case materials = "Materials"
    case view = "View & Time"
    case spyglass = "Spyglass Notes"
    var id: String { rawValue }
}

private struct ServerProfile: Codable {
    var version = 1
    var name: String
    var host: String
    var port: Int
    var password: String
}

private struct EncryptedEnvelope: Codable {
    var format = "ark-xeno-encrypted-profile-v1"
    var sealed: String
}

private enum LocalCrypto {
    private static let keyTag = "app.arkxeno.profile-key.v1"
    private static func key() throws -> SymmetricKey {
        var query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrAccount as String: keyTag,
                                    kSecReturnData as String: true,
                                    kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data { return SymmetricKey(data: data) }
        guard status == errSecItemNotFound else { throw NSError(domain: "Keychain", code: Int(status)) }
        let data = Data((0..<32).map { _ in UInt8.random(in: 0...255) })
        query = [kSecClass as String: kSecClassGenericPassword,
                 kSecAttrAccount as String: keyTag,
                 kSecValueData as String: data,
                 kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        let addStatus = SecItemAdd(query as CFDictionary, nil)
        guard addStatus == errSecSuccess else { throw NSError(domain: "Keychain", code: Int(addStatus)) }
        return SymmetricKey(data: data)
    }
    static func seal<T: Encodable>(_ value: T) throws -> String {
        let data = try JSONEncoder().encode(value)
        let box = try AES.GCM.seal(data, using: key())
        guard let combined = box.combined else { throw CocoaError(.fileWriteUnknown) }
        return combined.base64EncodedString()
    }
    static func open<T: Decodable>(_ type: T.Type, from encoded: String) throws -> T {
        guard let data = Data(base64Encoded: encoded) else { throw CocoaError(.fileReadCorruptFile) }
        let box = try AES.GCM.SealedBox(combined: data)
        let clear = try AES.GCM.open(box, using: key())
        return try JSONDecoder().decode(type, from: clear)
    }
}

struct ContentView: View {
    @State private var tab: XenoTab = .server
    @State private var host = ""
    @State private var serverName = ""
    @State private var port = "7777"
    @State private var password = ""
    @State private var profileText = ""
    @State private var status = ""
    @State private var shareItem: ShareItem?
    @State private var importedText = ""
    @State private var showImporter = false
    @State private var materials: [String: String] = [:]
    @State private var fov = 90.0
    @State private var hour = 12.0
    @State private var crosshair = "Plus"
    @State private var crosshairColor = "ARK Green"
    @State private var menuScale = 1.0
    @State private var creatureName = ""
    @State private var creatureLevel = ""
    @State private var creatureNotes = ""
    @State private var savedCreatureNotes: [String] = []
    @State private var dragOffset = CGSize.zero
    @State private var openerSize = 54.0
    @State private var backgroundDim = 0.35

    private let materialNames = ["Wood", "Thatch", "Fiber", "Stone", "Flint", "Metal", "Metal Ingot", "Crystal", "Obsidian", "Polymer", "Cementing Paste", "Silica Pearls", "Hide", "Chitin / Keratin", "Pelt", "Oil", "Silk", "Electronics", "Black Pearls", "Element"]
    private var accent: Color { Color(red: 0.70, green: 0.86, blue: 0.53) }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.10, green: 0.18, blue: 0.13), .black], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            VStack(spacing: 12) {
                header
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(XenoTab.allCases) { item in
                            Button(item.rawValue) { tab = item; status = "" }
                                .font(.caption.bold()).padding(.horizontal, 12).padding(.vertical, 10)
                                .background(tab == item ? accent : .white.opacity(0.10))
                                .foregroundStyle(tab == item ? .black : .white)
                                .clipShape(Capsule())
                        }
                    }
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        switch tab {
                        case .server: serverPanel
                        case .builder: builderPanel
                        case .materials: materialsPanel
                        case .view: viewPanel
                        case .spyglass: spyglassPanel
                        }
                    }.padding(.bottom, 24)
                }
                Text("ARK : XENO • Companion only • No game modification")
                    .font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.55))
            }.padding(.horizontal, 15).padding(.top, 8)
        }
        .preferredColorScheme(.dark)
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json, .plainText]) { result in
            do { let url = try result.get(); let access = url.startAccessingSecurityScopedResource(); defer { if access { url.stopAccessingSecurityScopedResource() } }; importedText = try String(contentsOf: url, encoding: .utf8); profileText = importedText; status = "File loaded. Tap Validate & Open." }
            catch { status = "Could not read file: \(error.localizedDescription)" }
        }
        .sheet(item: $shareItem) { item in ActivityView(activityItems: [item.url]) }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                Text("SURVIVAL EVOLVED MOBILE • COMPANION").font(.system(size: 9, weight: .black)).tracking(1.4).foregroundStyle(accent)
                Text("ARK : XENO").font(.system(size: 27, weight: .black, design: .rounded))
                Text("Standalone iOS companion • Build 0.4").font(.caption).foregroundStyle(.white.opacity(0.6))
            }
            Spacer()
            Image(systemName: "leaf.fill").font(.system(size: 28)).foregroundStyle(accent)
        }.padding(.vertical, 5)
    }

    private var serverPanel: some View {
        card {
            heading("01 / Server Join")
            Text("Import an ARK XENO encrypted profile. This validates and opens the companion session only; it does not join a game server.").font(.caption).foregroundStyle(.white.opacity(0.68))
            Button { showImporter = true } label: { Label("Choose JSON profile", systemImage: "doc.badge.plus") }.buttonStyle(XenoButton(primary: false))
            TextEditor(text: $profileText).frame(minHeight: 145).scrollContentBackground(.hidden).padding(8).background(.black.opacity(0.28)).clipShape(RoundedRectangle(cornerRadius: 10))
            Button("Validate & Open Companion") { validateProfile() }.buttonStyle(XenoButton(primary: true))
            statusLine
        }
    }

    private var builderPanel: some View {
        card {
            heading("02 / Encrypted JSON Builder")
            field("PROFILE NAME", text: $serverName, placeholder: "My server")
            field("HOST / IP", text: $host, placeholder: "Server host", secure: false)
            field("PORT", text: $port, placeholder: "7777", numeric: true)
            field("SERVER PASSWORD", text: $password, placeholder: "Optional", secure: true)
            Button("Create encrypted profile") { createProfile() }.buttonStyle(XenoButton(primary: true))
            Button("Export profile.json") { exportText(profileText, name: "ARK-XENO-profile.json") }.buttonStyle(XenoButton(primary: false)).disabled(profileText.isEmpty)
            Text("Encryption uses AES-256-GCM with a random device-only key stored in iOS Keychain. Profiles made on this device cannot be decrypted on another device. Keep backups of your original server details.").font(.caption2).foregroundStyle(.white.opacity(0.62))
            statusLine
        }
    }

    private var materialsPanel: some View {
        card {
            heading("03 / Materials Planner")
            Text("Planning checklist only. It does not spawn, duplicate, or transfer items in ARK.").font(.caption).foregroundStyle(.white.opacity(0.65))
            ForEach(materialNames, id: \.self) { name in
                HStack { Text(name).font(.subheadline); Spacer(); TextField("0", text: Binding(get: { materials[name, default: "0"] }, set: { materials[name] = $0 })).keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 78).padding(7).background(.black.opacity(0.25)).clipShape(RoundedRectangle(cornerRadius: 8)) }
                Divider().overlay(.white.opacity(0.08))
            }
            Button("Export materials checklist") {
                let rows = materialNames.compactMap { key -> [String: Any]? in let n = Int(materials[key, default: "0"]) ?? 0; return n > 0 ? ["material": key, "quantity": n] : nil }
                if let data = try? JSONSerialization.data(withJSONObject: ["type": "materials_plan", "items": rows], options: [.prettyPrinted, .sortedKeys]), let text = String(data: data, encoding: .utf8) { exportText(text, name: "materials-plan.json") }
            }.buttonStyle(XenoButton(primary: true))
        }
    }

    private var viewPanel: some View {
        card {
            heading("04 / View & Time Preview")
            HStack { Text("Field of view"); Spacer(); Text("\(Int(fov))°").foregroundStyle(accent) }
            Slider(value: $fov, in: 60...120, step: 1).tint(accent)
            Text("Time of Day • Preview").font(.headline)
            ZStack {
                Circle().stroke(.white.opacity(0.15), lineWidth: 16)
                Circle().trim(from: 0, to: hour / 24).stroke(accent, style: StrokeStyle(lineWidth: 16, lineCap: .round)).rotationEffect(.degrees(-90))
                VStack(spacing: 2) { Text(String(format: "%02d:%02d", Int(hour), Int((hour.truncatingRemainder(dividingBy: 1)) * 60))).font(.system(size: 32, weight: .bold, design: .rounded)); Text(hour < 6 ? "NIGHT" : hour < 12 ? "MORNING" : hour < 18 ? "AFTERNOON" : "EVENING").font(.caption2).tracking(2).foregroundStyle(accent) }
            }.frame(height: 190).padding(.vertical, 5)
            Slider(value: $hour, in: 0...24).tint(accent)
            Picker("Crosshair", selection: $crosshair) { ForEach(["Classic", "Plus", "Dot", "Circle", "X", "Four dots"], id: \.self) { Text($0) } }.pickerStyle(.menu)
            Picker("Crosshair colour", selection: $crosshairColor) { ForEach(["ARK Green", "White", "Amber", "Cyan", "Red", "Violet"], id: \.self) { Text($0) } }.pickerStyle(.menu)
            HStack { Spacer(); Text(crosshair == "Dot" ? "•" : crosshair == "Circle" ? "⊙" : crosshair == "X" ? "×" : crosshair == "Four dots" ? "⁙" : crosshair == "Classic" ? "✣" : "+").font(.system(size: 46, weight: .medium)).foregroundStyle(crosshairColor == "White" ? .white : accent).frame(width: 105, height: 105).background(.black.opacity(0.28)).clipShape(RoundedRectangle(cornerRadius: 15)); Spacer() }
            Divider().overlay(.white.opacity(0.12))
            heading("Menu layout preview")
            HStack { Text("Menu scale"); Spacer(); Text("\(Int(menuScale * 100))%") }; Slider(value: $menuScale, in: 0.75...1.35).tint(accent)
            HStack { Text("Opener size"); Spacer(); Text("\(Int(openerSize)) pt") }; Slider(value: $openerSize, in: 36...88).tint(accent)
            HStack { Text("Background dim"); Spacer(); Text("\(Int(backgroundDim * 100))%") }; Slider(value: $backgroundDim, in: 0...0.8).tint(accent)
            Button("Reset layout previews") { menuScale = 1; openerSize = 54; backgroundDim = 0.35; hour = 12; fov = 90; crosshair = "Plus"; crosshairColor = "ARK Green" }.buttonStyle(XenoButton(primary: false))
            Text("These settings preview inside this companion only. They do not change ARK's camera, world clock, HUD, or game interface.").font(.caption2).foregroundStyle(.white.opacity(0.62))
        }
    }

    private var spyglassPanel: some View {
        card {
            heading("05 / Super Spyglass Notes")
            Text("Manual creature notebook. Live in-game scanning is not available without an official supported game integration.").font(.caption).foregroundStyle(.white.opacity(0.65))
            field("CREATURE NAME", text: $creatureName, placeholder: "e.g. Rex")
            field("LEVEL", text: $creatureLevel, placeholder: "Observed level", numeric: true)
            VStack(alignment: .leading, spacing: 5) { Text("NOTES").font(.caption2.bold()).foregroundStyle(.white.opacity(0.65)); TextEditor(text: $creatureNotes).frame(minHeight: 95).scrollContentBackground(.hidden).padding(7).background(.black.opacity(0.25)).clipShape(RoundedRectangle(cornerRadius: 9)) }
            Button("Save creature note") { guard !creatureName.isEmpty else { status = "Enter a creature name."; return }; savedCreatureNotes.insert("\(creatureName) • Lvl \(creatureLevel.isEmpty ? "?" : creatureLevel)\n\(creatureNotes)", at: 0); creatureName = ""; creatureLevel = ""; creatureNotes = ""; status = "Note saved in this session." }.buttonStyle(XenoButton(primary: true))
            ForEach(savedCreatureNotes, id: \.self) { note in Text(note).font(.caption).frame(maxWidth: .infinity, alignment: .leading).padding(10).background(.white.opacity(0.07)).clipShape(RoundedRectangle(cornerRadius: 9)) }
            statusLine
        }
    }

    private func validateProfile() {
        do { let envelope = try JSONDecoder().decode(EncryptedEnvelope.self, from: Data(profileText.utf8)); let _: ServerProfile = try LocalCrypto.open(ServerProfile.self, from: envelope.sealed); status = "Profile verified on this device. Companion tools are ready." }
        catch { status = "Could not decrypt this profile on this device. It may be from another device or invalid." }
    }
    private func createProfile() {
        guard !serverName.isEmpty, !host.isEmpty, let p = Int(port), (1...65535).contains(p) else { status = "Enter a profile name, host, and valid port."; return }
        do { let profile = ServerProfile(name: serverName, host: host, port: p, password: password); let envelope = EncryptedEnvelope(sealed: try LocalCrypto.seal(profile)); let data = try JSONEncoder.pretty.encode(envelope); profileText = String(decoding: data, as: UTF8.self); status = "Encrypted profile created for this device." }
        catch { status = "Encryption failed: \(error.localizedDescription)" }
    }
    private func exportText(_ text: String, name: String) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do { try text.data(using: .utf8)?.write(to: url, options: .atomic); shareItem = ShareItem(url: url) }
        catch { status = "Export failed: \(error.localizedDescription)" }
    }
    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View { VStack(alignment: .leading, spacing: 13, content: content).padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.white.opacity(0.065)).overlay(RoundedRectangle(cornerRadius: 17).stroke(.white.opacity(0.12))).clipShape(RoundedRectangle(cornerRadius: 17)) }
    private func heading(_ value: String) -> some View { Text(value).font(.headline.bold()).foregroundStyle(accent) }
    private func field(_ label: String, text: Binding<String>, placeholder: String, secure: Bool = false, numeric: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 5) { Text(label).font(.caption2.bold()).foregroundStyle(.white.opacity(0.65)); Group { if secure { SecureField(placeholder, text: text) } else { TextField(placeholder, text: text).textInputAutocapitalization(.never).keyboardType(numeric ? .numberPad : .default) } }.padding(11).background(.black.opacity(0.25)).clipShape(RoundedRectangle(cornerRadius: 9)) }
    }
    private var statusLine: some View { Text(status).font(.caption).foregroundStyle(accent).frame(maxWidth: .infinity, alignment: .leading) }
}

private struct ShareItem: Identifiable { let id = UUID(); let url: URL }
private struct ActivityView: UIViewControllerRepresentable {
    let activityItems: [Any]
    init(activityItems: [Any]) { self.activityItems = activityItems }
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: activityItems, applicationActivities: nil) }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
private struct XenoButton: ButtonStyle {
    var primary: Bool
    func makeBody(configuration: Configuration) -> some View { configuration.label.font(.caption.bold()).frame(maxWidth: .infinity).padding(.vertical, 12).background(primary ? Color(red: 0.70, green: 0.86, blue: 0.53) : .white.opacity(0.10)).foregroundStyle(primary ? .black : .white).clipShape(RoundedRectangle(cornerRadius: 10)).opacity(configuration.isPressed ? 0.75 : 1) }
}
private extension JSONEncoder { static var pretty: JSONEncoder { let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; return e } }
