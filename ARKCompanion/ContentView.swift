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

// Stored records contain only an encrypted server payload. The whole index is
// encrypted before it is written to UserDefaults.
private struct StoredServerProfile: Codable, Identifiable {
    var id: UUID = UUID()
    var triggerKey: String
    var displayName: String
    var sealedDetails: String
    var createdAt: Date = Date()
}

// This is the ONLY data put into a shareable JSON file.
// It intentionally contains no server name, address, port, or password.
private struct TriggerShare: Codable {
    var format = "ark-xeno-trigger-v1"
    var triggerKey: String
    var note = "This key selects a profile already saved privately on this device. It does not contain server credentials."
}

private struct CompanionSavedState: Codable {
    var materials: [String: String] = [:]
    var fov = 90.0
    var hour = 12.0
    var crosshair = "Plus"
    var crosshairColor = "ARK Green"
    var menuScale = 1.0
    var openerSize = 54.0
    var backgroundDim = 0.35
    var savedCreatureNotes: [String] = []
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
    @State private var triggerKeyInput = ""
    @State private var savedProfiles: [StoredServerProfile] = []
    @State private var activeTriggerKey: String? = nil
    @State private var status = ""
    private let savedProfilesStorageKey = "app.arkxeno.private-profiles.v1"
    private let companionStorageKey = "app.arkxeno.companion-state.v1"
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
    @State private var dragStartOffset = CGSize.zero
    @State private var isARKMenuOpen = false
    @State private var openerSize = 54.0
    @State private var backgroundDim = 0.35

    private let materialNames = ["Wood", "Thatch", "Fiber", "Stone", "Flint", "Metal", "Metal Ingot", "Crystal", "Obsidian", "Polymer", "Cementing Paste", "Silica Pearls", "Hide", "Chitin / Keratin", "Pelt", "Oil", "Silk", "Electronics", "Black Pearls", "Element"]
    private var accent: Color { Color(red: 0.70, green: 0.86, blue: 0.53) }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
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
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if isARKMenuOpen {
                Color.black.opacity(backgroundDim)
                    .ignoresSafeArea()
                    .onTapGesture { withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) { isARKMenuOpen = false } }
                    .zIndex(5)

                GeometryReader { proxy in
                    if proxy.size.width < 520 {
                        VStack(spacing: 12) {
                            arkOpenMenuPanel
                                .frame(maxWidth: 300)
                            arkSideMenu
                                .frame(maxWidth: 300)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.top, 62)
                        .padding(.bottom, 18)
                    } else {
                        HStack(alignment: .center, spacing: 18) {
                            arkSideMenu.frame(width: 220)
                            Spacer(minLength: 12)
                            arkOpenMenuPanel.frame(width: 290)
                        }
                        .padding(.horizontal, 24)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .zIndex(6)
            }

            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) { isARKMenuOpen.toggle() }
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: "triangle.fill")
                        .font(.system(size: 14, weight: .black))
                    Text(isARKMenuOpen ? "CLOSE MENU" : "ARK MENU")
                        .font(.system(size: 13, weight: .black))
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .black))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .frame(height: max(42, openerSize * 0.78))
                .background(Color(red: 0.04, green: 0.10, blue: 0.19).opacity(0.96))
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.cyan.opacity(0.85), lineWidth: 1.5))
                .shadow(color: .cyan.opacity(0.22), radius: 10, y: 3)
            }
            .buttonStyle(.plain)
            .padding(.trailing, 16)
            .padding(.top, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .zIndex(7)
        }
        .preferredColorScheme(.dark)
        .onAppear { loadPrivateProfiles(); loadCompanionData() }
        .onChange(of: materials) { _ in saveCompanionData() }
        .onChange(of: fov) { _ in saveCompanionData() }
        .onChange(of: hour) { _ in saveCompanionData() }
        .onChange(of: crosshair) { _ in saveCompanionData() }
        .onChange(of: crosshairColor) { _ in saveCompanionData() }
        .onChange(of: menuScale) { _ in saveCompanionData() }
        .onChange(of: openerSize) { _ in saveCompanionData() }
        .onChange(of: backgroundDim) { _ in saveCompanionData() }
        .onChange(of: savedCreatureNotes) { _ in saveCompanionData() }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json, .plainText]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let text = try String(contentsOf: url, encoding: .utf8)
                profileText = text
                let trigger = try JSONDecoder().decode(TriggerShare.self, from: Data(text.utf8))
                triggerKeyInput = trigger.triggerKey
                activateTriggerKey(trigger.triggerKey)
            } catch {
                status = "Could not import this trigger JSON: \(error.localizedDescription)"
            }
        }
        .sheet(item: $shareItem) { item in ActivityView(activityItems: [item.url]) }
    }

    private var arkSideMenu: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("ARK : XENO").font(.system(size: 22, weight: .black, design: .rounded)).foregroundStyle(.white)
            Text("ARK COMPANION  •  PLAY · MANAGE · EXPLORE")
                .font(.system(size: 8, weight: .black)).tracking(1).foregroundStyle(.cyan)
                .fixedSize(horizontal: false, vertical: true)
            sideMenuButton("PLAY", icon: "play.fill", destination: .server, highlighted: true)
            sideMenuButton("SETTINGS", icon: "gearshape.fill", destination: .view)
            sideMenuButton("MODS", icon: "puzzlepiece.fill", destination: .materials)
            sideMenuButton("SERVERS", icon: "server.rack", destination: .server)
            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) { isARKMenuOpen = false }
            } label: {
                Label("EXIT", systemImage: "rectangle.portrait.and.arrow.right")
                    .font(.system(size: 13, weight: .bold)).foregroundStyle(.white.opacity(0.82))
                    .frame(maxWidth: .infinity, alignment: .leading).padding(13)
                    .background(.white.opacity(0.07)).clipShape(RoundedRectangle(cornerRadius: 9))
            }.buttonStyle(.plain)
            Text("Welcome to ARK : XENO!\nSurvive. Build. Conquer.")
                .font(.caption2).foregroundStyle(.white.opacity(0.7)).padding(.top, 8)
        }
        .padding(13)
        .background(Color(red: 0.025, green: 0.07, blue: 0.13).opacity(0.94))
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color.cyan.opacity(0.55), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 15))
    }

    private func sideMenuButton(_ title: String, icon: String, destination: XenoTab, highlighted: Bool = false) -> some View {
        Button {
            tab = destination
            status = ""
            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) { isARKMenuOpen = false }
        } label: {
            Label(title, systemImage: icon)
                .font(.system(size: 13, weight: .black))
                .foregroundStyle(highlighted ? .white : Color.cyan.opacity(0.9))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 13).padding(.horizontal, 12)
                .background(highlighted ? Color.blue.opacity(0.72) : .white.opacity(0.07))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(highlighted ? Color.cyan : .white.opacity(0.12), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 9))
        }.buttonStyle(.plain)
    }

    private var arkOpenMenuPanel: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 9) {
                Image(systemName: "triangle.fill").foregroundStyle(.cyan)
                Text("ARK MENU").font(.system(size: 18, weight: .black))
                Spacer()
                Button { withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) { isARKMenuOpen = false } } label: {
                    Image(systemName: "xmark").font(.system(size: 16, weight: .black)).foregroundStyle(.white)
                }.buttonStyle(.plain)
            }
            Rectangle().fill(.cyan.opacity(0.35)).frame(height: 1)
            menuActionRow("Quick Join", subtitle: "Open your saved server profile", icon: "gamecontroller.fill", destination: .server)
            menuActionRow("Servers", subtitle: "Server profile and join details", icon: "globe", destination: .server)
            menuActionRow("Settings", subtitle: "Adjust your companion options", icon: "wrench.fill", destination: .view)
            menuActionRow("Mods", subtitle: "Open your materials planner", icon: "cube.fill", destination: .materials)
            menuActionRow("About", subtitle: "Companion info and creature notes", icon: "info.circle.fill", destination: .spyglass)
            Rectangle().fill(.cyan.opacity(0.35)).frame(height: 1).padding(.top, 2)
            HStack(spacing: 7) {
                Circle().fill(.green).frame(width: 8, height: 8)
                VStack(alignment: .leading, spacing: 2) {
                    Text("ARK : XENO v2.0.26").font(.caption.bold()).foregroundStyle(.white)
                    Text("Companion Ready").font(.caption2.bold()).foregroundStyle(.green)
                }
                Spacer()
            }
            HStack(spacing: 6) {
                Label("Drag to move", systemImage: "arrow.up.left.and.arrow.down.right")
                Spacer(minLength: 2)
                Label("Resize in Settings", systemImage: "arrow.up.left.and.arrow.down.right")
            }.font(.system(size: 8, weight: .semibold)).foregroundStyle(.white.opacity(0.58))
        }
        .padding(13)
        .background(Color(red: 0.025, green: 0.07, blue: 0.13).opacity(0.98))
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color.cyan.opacity(0.8), lineWidth: 1.4))
        .clipShape(RoundedRectangle(cornerRadius: 15))
        .shadow(color: .black.opacity(0.5), radius: 18, y: 8)
    }

    private func menuActionRow(_ title: String, subtitle: String, icon: String, destination: XenoTab) -> some View {
        Button {
            tab = destination
            status = ""
            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) { isARKMenuOpen = false }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 19, weight: .bold)).foregroundStyle(.cyan).frame(width: 25)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                    Text(subtitle).font(.system(size: 9)).foregroundStyle(.white.opacity(0.68))
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(.cyan)
            }
            .padding(10)
            .background(Color.blue.opacity(0.16))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(.cyan.opacity(0.22), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 9))
        }.buttonStyle(.plain)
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
            heading("01 / Private Server Trigger")
            Text("Enter a trigger key or import a trigger JSON. The key contains no server credentials and only selects a profile already saved privately on this device.")
                .font(.caption).foregroundStyle(.white.opacity(0.68))
            Button { showImporter = true } label: {
                Label("Import trigger JSON", systemImage: "doc.badge.plus")
            }.buttonStyle(XenoButton(primary: false))
            field("TRIGGER KEY", text: $triggerKeyInput, placeholder: "XENO-…")
            Button("Activate trigger key") { activateTriggerKey() }
                .buttonStyle(XenoButton(primary: true))

            if let active = savedProfiles.first(where: { $0.triggerKey == activeTriggerKey }) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("SELECTED PRIVATE PROFILE").font(.caption2.bold()).foregroundStyle(accent)
                    Text(active.displayName).font(.headline)
                    Text(active.triggerKey).font(.caption.monospaced()).foregroundStyle(.white.opacity(0.6))
                    Text("Server address and password remain encrypted locally.")
                        .font(.caption2).foregroundStyle(.white.opacity(0.6))
                }.padding(11).frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white.opacity(0.06)).clipShape(RoundedRectangle(cornerRadius: 10))
                Button("Prepare connection") { prepareConnection() }
                    .buttonStyle(XenoButton(primary: true))
            }

            if !savedProfiles.isEmpty {
                heading("Saved on this device")
                ForEach(savedProfiles) { record in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(record.displayName).font(.subheadline.bold())
                            Text(record.triggerKey).font(.caption2.monospaced()).foregroundStyle(.white.opacity(0.55))
                        }
                        Spacer()
                        Button("Select") { activateTriggerKey(record.triggerKey) }
                            .font(.caption.bold()).foregroundStyle(accent)
                    }.padding(.vertical, 4)
                }
            }

            Text("Important: sharing the trigger JSON does not share or reveal the IP, port, server name, or password. Another phone must already have its own matching private profile saved.")
                .font(.caption2).foregroundStyle(.white.opacity(0.62))
            Text("Direct ARK Mobile multiplayer joining is not implemented in this build. Prepare connection checks the local profile only; it does not connect to a game server.")
                .font(.caption2).foregroundStyle(.orange)
            statusLine
        }
    }

    private var builderPanel: some View {
        card {
            heading("02 / Private Server Profile Builder")
            Text("Server details are encrypted with AES-GCM and stored locally. The exported trigger JSON contains only a random profile key.")
                .font(.caption).foregroundStyle(.white.opacity(0.68))
            field("PRIVATE SERVER NAME", text: $serverName, placeholder: "My server")
            field("PRIVATE HOST / IP", text: $host, placeholder: "Server host", secure: false)
            field("PRIVATE PORT", text: $port, placeholder: "7777", numeric: true)
            field("PRIVATE SERVER PASSWORD", text: $password, placeholder: "Server password", secure: true)
            Button("Save privately + create trigger key") { savePrivateProfile() }
                .buttonStyle(XenoButton(primary: true))
            Button("Export trigger JSON (no credentials)") { exportTriggerJSON() }
                .buttonStyle(XenoButton(primary: false)).disabled(activeTriggerKey == nil)
            Text("The trigger key is an identifier, not a password or server access token. It cannot provision credentials onto another device. Each device must have its own locally saved profile.")
                .font(.caption2).foregroundStyle(.white.opacity(0.62))
            if !profileText.isEmpty {
                Text("SHAREABLE JSON PREVIEW").font(.caption2.bold()).foregroundStyle(accent)
                TextEditor(text: $profileText).frame(minHeight: 95).scrollContentBackground(.hidden)
                    .padding(7).background(.black.opacity(0.25)).clipShape(RoundedRectangle(cornerRadius: 9))
            }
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
            Button("Save creature note") { guard !creatureName.isEmpty else { status = "Enter a creature name."; return }; savedCreatureNotes.insert("\(creatureName) • Lvl \(creatureLevel.isEmpty ? "?" : creatureLevel)\n\(creatureNotes)", at: 0); creatureName = ""; creatureLevel = ""; creatureNotes = ""; status = "Creature note saved on this device." }.buttonStyle(XenoButton(primary: true))
            ForEach(savedCreatureNotes, id: \.self) { note in Text(note).font(.caption).frame(maxWidth: .infinity, alignment: .leading).padding(10).background(.white.opacity(0.07)).clipShape(RoundedRectangle(cornerRadius: 9)) }
            statusLine
        }
    }

    private func loadCompanionData() {
        guard let data = UserDefaults.standard.data(forKey: companionStorageKey) else { return }
        do {
            let saved = try JSONDecoder().decode(CompanionSavedState.self, from: data)
            materials = saved.materials
            fov = saved.fov
            hour = saved.hour
            crosshair = saved.crosshair
            crosshairColor = saved.crosshairColor
            menuScale = saved.menuScale
            openerSize = saved.openerSize
            backgroundDim = saved.backgroundDim
            savedCreatureNotes = saved.savedCreatureNotes
        } catch {
            status = "Saved companion settings could not be loaded."
        }
    }

    private func saveCompanionData() {
        let saved = CompanionSavedState(
            materials: materials,
            fov: fov,
            hour: hour,
            crosshair: crosshair,
            crosshairColor: crosshairColor,
            menuScale: menuScale,
            openerSize: openerSize,
            backgroundDim: backgroundDim,
            savedCreatureNotes: savedCreatureNotes
        )
        do {
            let data = try JSONEncoder().encode(saved)
            UserDefaults.standard.set(data, forKey: companionStorageKey)
        } catch {
            status = "Could not save companion settings on this device."
        }
    }

    private func loadPrivateProfiles() {
        guard let encryptedIndex = UserDefaults.standard.string(forKey: savedProfilesStorageKey) else { return }
        do {
            savedProfiles = try LocalCrypto.open([StoredServerProfile].self, from: encryptedIndex)
        } catch {
            status = "Saved private profiles could not be decrypted on this device."
        }
    }

    private func savePrivateProfile() {
        let cleanName = serverName.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty, !cleanHost.isEmpty, let validPort = Int(port), (1...65535).contains(validPort) else {
            status = "Enter a server name, host, and valid port."
            return
        }

        do {
            let details = ServerProfile(name: cleanName, host: cleanHost, port: validPort, password: password)
            let sealedDetails = try LocalCrypto.seal(details)
            let key = "XENO-" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
            let record = StoredServerProfile(triggerKey: key, displayName: cleanName, sealedDetails: sealedDetails)
            let updatedProfiles = [record] + savedProfiles
            let encryptedIndex = try LocalCrypto.seal(updatedProfiles)
            UserDefaults.standard.set(encryptedIndex, forKey: savedProfilesStorageKey)
            savedProfiles = updatedProfiles
            activeTriggerKey = key
            triggerKeyInput = key
            let trigger = TriggerShare(triggerKey: key)
            let json = try JSONEncoder.pretty.encode(trigger)
            profileText = String(decoding: json, as: UTF8.self)
            serverName = ""
            host = ""
            port = "7777"
            password = ""
            status = "Profile saved encrypted on this device. The JSON preview contains only its trigger key."
        } catch {
            status = "Could not save the private profile: \(error.localizedDescription)"
        }
    }

    private func activateTriggerKey(_ suppliedKey: String? = nil) {
        let rawKey = suppliedKey ?? triggerKeyInput
        let normalized = rawKey.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        triggerKeyInput = normalized

        guard let match = savedProfiles.first(where: { $0.triggerKey == normalized }) else {
            activeTriggerKey = nil
            status = "No private profile with that trigger key is saved on this device. The key does not contain server credentials."
            return
        }

        do {
            let _: ServerProfile = try LocalCrypto.open(ServerProfile.self, from: match.sealedDetails)
            activeTriggerKey = match.triggerKey
            status = "Trigger matched. Private server profile selected locally."
        } catch {
            activeTriggerKey = nil
            status = "The saved server details could not be decrypted on this device."
        }
    }

    private func exportTriggerJSON() {
        guard let key = activeTriggerKey,
              savedProfiles.contains(where: { $0.triggerKey == key }) else {
            status = "Select a saved private profile first."
            return
        }
        do {
            let json = try JSONEncoder.pretty.encode(TriggerShare(triggerKey: key))
            let text = String(decoding: json, as: UTF8.self)
            profileText = text
            exportText(text, name: "ARK-XENO-trigger.json")
            status = "Exported trigger JSON. It contains no server credentials."
        } catch {
            status = "Could not create trigger JSON: \(error.localizedDescription)"
        }
    }

    private func prepareConnection() {
        guard let key = activeTriggerKey,
              let record = savedProfiles.first(where: { $0.triggerKey == key }) else {
            status = "Activate a trigger key for a profile saved on this device first."
            return
        }
        do {
            let details = try LocalCrypto.open(ServerProfile.self, from: record.sealedDetails)
            status = "Private profile ready: \(details.name) at \(details.host):\(details.port). This build does not contain an ARK Mobile game client or supported external join interface, so no game connection has been started."
        } catch {
            status = "Could not read the selected private profile."
        }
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
