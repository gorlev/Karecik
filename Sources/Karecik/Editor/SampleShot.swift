import AppKit
import KarecikKit
import SwiftUI

/// A made-up app window for snapshots of the editor.
enum SampleShot {
    static func make() -> Shot {
        let renderer = ImageRenderer(content: Orchard().frame(width: 1080, height: 560).environment(\.colorScheme, .light))
        renderer.scale = 2
        renderer.isOpaque = true
        return Shot(base: renderer.cgImage!, scale: 2)
    }

    private struct Orchard: View {
        private let ink = Color(red: 0.13, green: 0.15, blue: 0.17), leaf = Color(red: 0.2, green: 0.45, blue: 0.34)
        private let bars: [CGFloat] = [0.42, 0.55, 0.48, 0.7, 0.62, 0.84, 0.78, 0.95, 0.72, 0.6, 0.66, 0.5]

        var body: some View {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Circle().fill(leaf).frame(width: 18, height: 18)
                        Text(verbatim: "Orchard").font(.system(size: 16, weight: .bold))
                    }
                    .padding(.bottom, 22)
                    ForEach(["Overview", "Harvest", "Orders", "Growers", "Reports"], id: \.self) { name in
                        Text(name).font(.system(size: 13, weight: name == "Overview" ? .semibold : .regular))
                            .padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
                            .background(name == "Overview" ? leaf.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 7))
                    }
                    Spacer()
                    Text(verbatim: "Season 2026").font(.system(size: 11)).foregroundStyle(ink.opacity(0.5))
                }
                .padding(20).frame(width: 190).background(Color(red: 0.955, green: 0.96, blue: 0.95))

                VStack(alignment: .leading, spacing: 20) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(verbatim: "Good morning, Melisa").font(.system(size: 24, weight: .bold))
                            Text(verbatim: "Apricots are three days ahead of last year.").font(.system(size: 13)).foregroundStyle(ink.opacity(0.6))
                        }
                        Spacer()
                        Text(verbatim: "New order").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                            .padding(.horizontal, 16).frame(height: 34).background(leaf, in: RoundedRectangle(cornerRadius: 8))
                    }
                    HStack(spacing: 14) {
                        card("Picked today", "1,284 kg", "+12%")
                        card("Open orders", "37", "5 due")
                        card("Revenue", "₺ 86,400", "+8%")
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        Text(verbatim: "Harvest by week").font(.system(size: 13, weight: .semibold))
                        HStack(alignment: .bottom, spacing: 16) {
                            ForEach(bars.indices, id: \.self) { i in
                                RoundedRectangle(cornerRadius: 5).fill(i == 7 ? Color(red: 0.96, green: 0.6, blue: 0.3) : leaf.opacity(0.3)).frame(height: 150 * bars[i])
                            }
                        }
                        .frame(height: 150, alignment: .bottom)
                    }
                    .padding(18).overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(ink.opacity(0.1)))
                    VStack(spacing: 0) {
                        row("Selin Aydın", "selin@orchard.example", "4242 4242 4242 4242", "₺ 2,150")
                        Rectangle().fill(ink.opacity(0.08)).frame(height: 1)
                        row("Mert Kaya", "mert@orchard.example", "5555 5555 5555 4444", "₺ 980")
                    }
                    Spacer(minLength: 0)
                }
                .padding(28)
            }
            .foregroundStyle(ink).background(.white)
        }

        private func card(_ title: String, _ value: String, _ note: String) -> some View {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.system(size: 12)).foregroundStyle(ink.opacity(0.6))
                HStack(alignment: .firstTextBaseline) {
                    Text(value).font(.system(size: 22, weight: .semibold))
                    Spacer()
                    Text(note).font(.system(size: 12, weight: .medium)).foregroundStyle(leaf)
                }
            }
            .padding(16).frame(maxWidth: .infinity).overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(ink.opacity(0.1)))
        }

        private func row(_ name: String, _ mail: String, _ card: String, _ sum: String) -> some View {
            HStack {
                Text(name).font(.system(size: 13, weight: .medium)).frame(width: 150, alignment: .leading)
                Text(mail).frame(width: 220, alignment: .leading)
                Text(card).monospacedDigit()
                Spacer()
                Text(sum).monospacedDigit()
            }
            .font(.system(size: 13)).frame(height: 38)
        }
    }
}
