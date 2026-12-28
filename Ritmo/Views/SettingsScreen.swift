import SwiftUI

struct SettingsScreen: View {
    @AppStorage(AppearanceMode.storageKey) private var appearance: AppearanceMode = .defaultValue

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Ajustes")
                    .font(.largeTitle.weight(.heavy))
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 8)

                SettingsSection(title: "Aparência", footer: "No modo Sistema, o Ritmo acompanha a aparência do iPhone.") {
                    AppearancePicker(selection: $appearance)
                }

                SettingsSection(title: "Sobre") {
                    HStack {
                        Text("Versão")
                            .font(.body.weight(.medium))
                            .foregroundStyle(Palette.ink)
                        Spacer()
                        Text(Bundle.main.appVersion)
                            .font(.body.monospacedDigit())
                            .foregroundStyle(Palette.mutedInk)
                    }
                    .padding(.horizontal, 18)
                    .frame(minHeight: 56)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .background(RitmoBackground())
    }
}

// MARK: - Seção

private struct SettingsSection<Content: View>: View {
    let title: String
    var footer: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.caption.weight(.bold))
                .tracking(0.6)
                .foregroundStyle(Palette.accentText)
                .accessibilityAddTraits(.isHeader)
                .padding(.leading, 6)

            VStack(spacing: 0) { content }
                .cardBackground(cornerRadius: 24)

            if let footer {
                Text(footer)
                    .font(.footnote)
                    .foregroundStyle(Palette.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 6)
            }
        }
    }
}

// MARK: - Seletor de aparência

private struct AppearancePicker: View {
    @Binding var selection: AppearanceMode

    var body: some View {
        VStack(spacing: 0) {
            ForEach(AppearanceMode.allCases) { mode in
                Button {
                    withAnimation(.ritmoSpring) { selection = mode }
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: mode.systemImage)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Palette.onSun)
                            .frame(width: 36, height: 36)
                            .background(Palette.sunGradient, in: Circle())
                        Text(mode.title)
                            .font(.body.weight(.medium))
                            .foregroundStyle(Palette.ink)
                        Spacer()
                        if selection == mode {
                            Image(systemName: "checkmark")
                                .font(.body.weight(.bold))
                                .foregroundStyle(Palette.accentText)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    .padding(.horizontal, 18)
                    .frame(minHeight: 60)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(mode.title)
                .accessibilityAddTraits(selection == mode ? .isSelected : [])

                if mode != AppearanceMode.allCases.last {
                    Divider()
                        .overlay(Palette.line)
                        .padding(.leading, 68)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Aparência")
    }
}

// MARK: - Versão

private extension Bundle {
    /// Versão exibida, ex.: "1.0 (1)". Omite o que estiver faltando; "—" se não houver nada.
    var appVersion: String {
        let version = nonEmptyInfoString("CFBundleShortVersionString")
        let build = nonEmptyInfoString("CFBundleVersion")
        switch (version, build) {
        case let (version?, build?): return "\(version) (\(build))"
        case let (version?, nil): return version
        case let (nil, build?): return "Build \(build)"
        case (nil, nil): return "—"
        }
    }

    private func nonEmptyInfoString(_ key: String) -> String? {
        guard let value = infoDictionary?[key] as? String, !value.isEmpty else { return nil }
        return value
    }
}

#Preview("Claro") {
    SettingsScreen()
}

#Preview("Escuro") {
    SettingsScreen()
        .preferredColorScheme(.dark)
}
