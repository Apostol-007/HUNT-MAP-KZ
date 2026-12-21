import SwiftUI

/// Reusable UI primitives matching the eight-screen HUNT MAP KZ visual reference.
/// Pure presentation: never fabricates GPS, weather, wildlife or geographic data.
enum HuntReference {
    // QAZ TRAIL UI 8: one palette for iPhone, tablet and web.
    static let background = Color(red: 0.055, green: 0.067, blue: 0.063)   // #0E1110
    static let card = Color(red: 0.094, green: 0.114, blue: 0.106)         // #181D1B
    static let raised = Color(red: 0.133, green: 0.157, blue: 0.149)       // #222826
    /// Accent (amber #F2B33D). Kept under the old name so every screen follows the new palette.
    static let green = Color(red: 0.949, green: 0.702, blue: 0.239)
    static let accent = green
    static let mint = Color(red: 1.0, green: 0.824, blue: 0.478)           // #FFD27A
    static let good = Color(red: 0.271, green: 0.769, blue: 0.525)         // #45C486, precise GPS
    static let sos = Color(red: 0.839, green: 0.227, blue: 0.251)          // #D63A40
    static let muted = Color(red: 0.663, green: 0.690, blue: 0.671)        // #A9B0AB
    static let separator = Color.white.opacity(0.07)
}

struct ReferenceActionCard: View {
    let title: String
    let subtitle: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 9) {
                Image(systemName: symbol)
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(HuntReference.green)
                    .frame(width: 43, height: 43)
                    .background(HuntReference.green.opacity(0.13), in: RoundedRectangle(cornerRadius: 14))
                Spacer(minLength: 0)
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.leading)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(HuntReference.muted)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 122, alignment: .leading)
            .padding(15)
            .background(HuntReference.card, in: RoundedRectangle(cornerRadius: 21, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct ReferencePrimaryButton: View {
    let title: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(HuntReference.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct ReferenceChip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(selected ? Color.black : .white.opacity(0.82))
                .padding(.horizontal, 18)
                .frame(height: 34)
                .background(selected ? HuntReference.green : HuntReference.card, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct ReferencePageHeader: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 29, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            if let subtitle {
                Text(subtitle).font(.footnote).foregroundStyle(HuntReference.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ReferenceLayerRow: View {
    let symbol: String
    let title: String
    let detail: String
    @Binding var enabled: Bool
    var available = true

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(available ? HuntReference.green : HuntReference.muted)
                .frame(width: 40, height: 40)
                .background(HuntReference.green.opacity(0.10), in: RoundedRectangle(cornerRadius: 13))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.bold()).foregroundStyle(.white)
                Text(detail).font(.caption2).foregroundStyle(HuntReference.muted)
            }
            Spacer(minLength: 4)
            Toggle(title, isOn: $enabled)
                .labelsHidden()
                .tint(HuntReference.green)
                .disabled(!available)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(HuntReference.card, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .opacity(available ? 1 : 0.65)
    }
}

struct ReferenceMenuRow: View {
    let symbol: String
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 15) {
                Image(systemName: symbol)
                    .font(.system(size: 21, weight: .medium))
                    .foregroundStyle(HuntReference.green)
                    .frame(width: 30)
                Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.white)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(HuntReference.muted)
            }
            .frame(minHeight: 54)
            .padding(.horizontal, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct ReferenceEmptyCard: View {
    let title: String
    let detail: String
    let symbol: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 32))
                .foregroundStyle(HuntReference.green)
            Text(title).font(.headline).foregroundStyle(.white)
            Text(detail).font(.footnote).foregroundStyle(HuntReference.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(28)
        .background(HuntReference.card, in: RoundedRectangle(cornerRadius: 20))
    }
}

/// Prominent button for the amber accent: dark label (white on amber is unreadable in sunlight).
struct HuntProminentButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(Color(red: 0.102, green: 0.078, blue: 0.020))
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(HuntReference.accent.opacity(configuration.isPressed ? 0.8 : 1),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(isEnabled ? 1 : 0.45)
    }
}
