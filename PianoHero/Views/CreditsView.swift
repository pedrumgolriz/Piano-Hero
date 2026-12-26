import SwiftUI

// MARK: - PianoHero Credits, Tip Jar, License & Disclaimer Sheet

struct CreditsView: View {
    @Environment(\.dismiss) private var dismiss

    private let gold = Color(red: 1.0, green: 0.80, blue: 0.18)
    private let coffeeYellow = Color(red: 1.0, green: 0.867, blue: 0.0) // #FFDD00
    private let cyan = Color(red: 0.16, green: 0.90, blue: 1.0)
    private let violet = Color(red: 0.65, green: 0.44, blue: 1.0)

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.05, green: 0.04, blue: 0.10),
                    Color(red: 0.09, green: 0.06, blue: 0.16),
                    Color(red: 0.03, green: 0.03, blue: 0.07)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    headerRow
                    developersCard
                    tipJarCard
                    licenseCard
                    disclaimerCard
                }
                .padding(22)
            }
        }
        #if os(macOS)
        .frame(minWidth: 600, idealWidth: 660, minHeight: 540, idealHeight: 640)
        #endif
        .preferredColorScheme(.dark)
    }

    // MARK: - Header

    private var headerRow: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [gold, Color(red: 1.0, green: 0.48, blue: 0.12)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 44, height: 44)
                    .shadow(color: gold.opacity(0.45), radius: 8)
                Image(systemName: "pianokeys")
                    .font(.system(size: 20, weight: .black))
                    .foregroundStyle(.black)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("PIANOHERO CREDITS")
                    .font(.system(size: 24, weight: .black, design: .rounded))
                    .tracking(1.8)
                    .foregroundStyle(
                        LinearGradient(colors: [.white, gold], startPoint: .top, endPoint: .bottom)
                    )
                Text("OPEN SOURCE • MIT LICENSE • CREATED FOR PIANO PLAYERS")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(.white.opacity(0.55))
            }

            Spacer()

            Button {
                dismiss()
            } label: {
                Text("Done")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(gold, in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Developers & Designers

    private var developersCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 13, weight: .black))
                    .foregroundStyle(gold)
                Text("CREATED, DESIGNED & DEVELOPED BY")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .tracking(1.5)
                    .foregroundStyle(gold)
            }

            HStack(spacing: 14) {
                developerTile(
                    name: "Pedrum Golriz",
                    role: "Creator, Designer & Developer",
                    icon: "person.crop.circle.fill",
                    accent: gold
                )
                developerTile(
                    name: "Grok Bot",
                    role: "Co-Designer & Developer",
                    icon: "cpu.fill",
                    accent: cyan
                )
            }

            Text("Sole developers and designers of PianoHero.")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.72))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(gold.opacity(0.28), lineWidth: 1)
        )
    }

    private func developerTile(name: String, role: String, icon: String, accent: Color) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(accent.opacity(0.18))
                    .frame(width: 42, height: 42)
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(accent)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.system(size: 16, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                Text(role)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.68))
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(accent.opacity(0.25), lineWidth: 1)
        )
    }

    // MARK: - Tip Jar

    private var tipJarCard: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("SUPPORT PIANOHERO")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .tracking(1.5)
                    .foregroundStyle(coffeeYellow)
                Text("Enjoying PianoHero? Leave a tip in the jar to help support future updates.")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.82))
            }

            Spacer(minLength: 8)

            if let url = URL(string: "https://www.buymeacoffee.com/expressed") {
                Link(destination: url) {
                    HStack(spacing: 8) {
                        Image(systemName: "cup.and.saucer.fill")
                            .font(.system(size: 14, weight: .black))
                        Text("Buy me a coffee")
                            .font(.system(size: 14, weight: .black, design: .rounded))
                    }
                    .foregroundStyle(.black)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(coffeeYellow, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.black.opacity(0.35), lineWidth: 1.5))
                    .shadow(color: coffeeYellow.opacity(0.45), radius: 10)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [coffeeYellow.opacity(0.14), Color.white.opacity(0.05)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(coffeeYellow.opacity(0.4), lineWidth: 1)
        )
    }

    // MARK: - Open Source License

    private var licenseCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                Image(systemName: "doc.text.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(cyan)
                Text("OPEN SOURCE LICENSE — MIT")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .tracking(1.5)
                    .foregroundStyle(cyan)
            }

            Text("Free to use, modify, and distribute under the MIT License.")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text("Copyright © 2026 Pedrum Golriz and Grok Bot. Source code available on GitHub.")
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(.white.opacity(0.7))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(cyan.opacity(0.22), lineWidth: 1)
        )
    }

    // MARK: - No Liability / Legal Disclaimer

    private var disclaimerCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: "shield.lefthalf.filled")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(violet)
                Text("LEGAL DISCLAIMER & NO LIABILITY")
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .tracking(1.5)
                    .foregroundStyle(violet)
            }

            Text("NO WARRANTY / NO LIABILITY: This software is provided \"AS IS\", without warranty of any kind, express or implied, including but not limited to the warranties of merchantability, fitness for a particular purpose, and noninfringement. In no event shall the authors or copyright holders be liable for any claim, damages, or other liability, whether in an action of contract, tort, or otherwise, arising from, out of, or in connection with the software or the use or other dealings in the software.")
                .font(.system(size: 11.5, design: .rounded))
                .foregroundStyle(.white.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)

            Text("All product names, hardware names, and trademarks mentioned are the property of their respective owners; PianoHero is an independent open-source project with no affiliation or endorsement.")
                .font(.system(size: 11.5, design: .rounded))
                .foregroundStyle(.white.opacity(0.68))
                .fixedSize(horizontal: false, vertical: true)

            Text("IMPORTED SHEET MUSIC: All bundled songs in the open-source distribution are public-domain compositions. Users are solely responsible for ensuring they have the rights to any third-party MIDI or MusicXML files they import.")
                .font(.system(size: 11.5, design: .rounded))
                .foregroundStyle(.white.opacity(0.68))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        )
    }
}
