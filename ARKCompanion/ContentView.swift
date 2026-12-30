import SwiftUI

private enum XenoTab: String, CaseIterable {
    case play = "PLAY"
    case settings = "SETTINGS"
}

struct ContentView: View {
    @State private var selectedTab: XenoTab = .play
    @State private var serverCode = ""
    @State private var connectionStatus = ""

    @AppStorage("arkxeno.sensitivity") private var sensitivity = 1.0
    @AppStorage("arkxeno.cameraShake") private var cameraShake = true
    @AppStorage("arkxeno.graphics") private var graphics = "High"
    @AppStorage("arkxeno.resolution") private var resolution = "Default"
    @AppStorage("arkxeno.fov") private var fov = 90.0

    private let accent = Color(red: 0.70, green: 0.86, blue: 0.53)

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.10, green: 0.18, blue: 0.13), .black],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 22) {
                header

                HStack(spacing: 10) {
                    ForEach(XenoTab.allCases, id: \.self) { item in
                        Button {
                            selectedTab = item
                            connectionStatus = ""
                        } label: {
                            Text(item.rawValue)
                                .font(.system(size: 13, weight: .black))
                                .tracking(1.2)
                                .foregroundStyle(selectedTab == item ? .black : .white.opacity(0.8))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(selectedTab == item ? accent : .white.opacity(0.09))
                                .clipShape(RoundedRectangle(cornerRadius: 11))
                        }
                        .buttonStyle(.plain)
                    }
                }

                ScrollView {
                    if selectedTab == .play {
                        playPanel
                    } else {
                        settingsPanel
                    }
                }

                Text("ARK : XENO  •  COMPANION")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.1)
                    .foregroundStyle(.white.opacity(0.45))
                    .padding(.bottom, 4)
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .frame(maxWidth: 560)
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("SURVIVAL EVOLVED MOBILE")
                    .font(.system(size: 9, weight: .black))
                    .tracking(1.5)
                    .foregroundStyle(accent)
                Text("ARK : XENO")
                    .font(.system(size: 29, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                Text("Companion")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.55))
            }
            Spacer()
            Image(systemName: "leaf.fill")
                .font(.system(size: 27, weight: .bold))
                .foregroundStyle(accent)
        }
        .padding(.vertical, 8)
    }

    private var playPanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("PLAY")
                .font(.system(size: 18, weight: .black))
                .foregroundStyle(accent)

            Text("PASTE THE SV CODE HERE")
                .font(.system(size: 10, weight: .bold))
                .tracking(1.1)
                .foregroundStyle(.white.opacity(0.65))

            TextField("Enter server code", text: $serverCode, axis: .vertical)
                .lineLimit(1...3)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.system(size: 14, weight: .medium, design: .monospaced))
                .padding(15)
                .background(.black.opacity(0.32))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(accent.opacity(0.45), lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 10))

            Button {
                let code = serverCode.trimmingCharacters(in: .whitespacesAndNewlines)
                connectionStatus = code.isEmpty
                    ? "Paste a server code first."
                    : "Code entered. Live ARK server connection is not implemented in this build."
            } label: {
                HStack {
                    Image(systemName: "play.fill")
                    Text("CONNECT")
                }
                .font(.system(size: 13, weight: .black))
                .tracking(1)
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(accent)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)

            if !connectionStatus.isEmpty {
                Text(connectionStatus)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.065))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(.white.opacity(0.12), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var settingsPanel: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("SETTINGS")
                .font(.system(size: 18, weight: .black))
                .foregroundStyle(accent)

            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    settingLabel("SENSITIVITY")
                    Spacer()
                    settingValue(String(format: "%.1f", sensitivity))
                }
                Slider(value: $sensitivity, in: 0.1...3.0, step: 0.1)
                    .tint(accent)
            }

            Toggle(isOn: $cameraShake) {
                settingLabel("CAMERA SHAKE")
            }
            .tint(accent)

            settingPicker("GRAPHICS", selection: $graphics, choices: ["Low", "Medium", "High", "Epic"])
            settingPicker("RESOLUTION", selection: $resolution, choices: ["Low", "Default", "High", "Ultra"])

            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    settingLabel("FIELD OF VIEW")
                    Spacer()
                    settingValue("\(Int(fov))°")
                }
                Slider(value: $fov, in: 60...120, step: 1)
                    .tint(accent)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.065))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(.white.opacity(0.12), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func settingPicker(_ title: String, selection: Binding<String>, choices: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            settingLabel(title)
            Picker(title, selection: selection) {
                ForEach(choices, id: \.self) { choice in
                    Text(choice).tag(choice)
                }
            }
            .pickerStyle(.menu)
            .tint(accent)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(.black.opacity(0.25))
            .clipShape(RoundedRectangle(cornerRadius: 9))
        }
    }

    private func settingLabel(_ value: String) -> some View {
        Text(value)
            .font(.system(size: 11, weight: .bold))
            .tracking(0.8)
            .foregroundStyle(.white.opacity(0.75))
    }

    private func settingValue(_ value: String) -> some View {
        Text(value)
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .foregroundStyle(accent)
    }
}
