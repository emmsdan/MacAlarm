import SwiftUI

extension Color {
    static let brand = Color(red: 0.86, green: 0.18, blue: 0.16)
    static let brandDeep = Color(red: 0.42, green: 0.05, blue: 0.07)
}

/// The red field behind the next alarm and behind a ringing one: lit from above, with a fine dot
/// grid. Entirely static, so it is drawn once.
struct BrandField: View {
    var body: some View {
        LinearGradient(colors: [.brand, .brandDeep], startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                EllipticalGradient(
                    colors: [Color(red: 1, green: 0.55, blue: 0.35).opacity(0.55), .clear],
                    center: .topLeading, startRadiusFraction: 0, endRadiusFraction: 0.75
                )
            }
            .overlay {
                Canvas { context, size in
                    var dots = Path()
                    for x in stride(from: 7.0, to: size.width, by: 14) {
                        for y in stride(from: 7.0, to: size.height, by: 14) {
                            dots.addEllipse(in: CGRect(x: x, y: y, width: 1.5, height: 1.5))
                        }
                    }
                    context.fill(dots, with: .color(.white.opacity(0.13)))
                }
            }
            .accessibilityHidden(true)
    }
}

extension Locale {
    /// The app is in English, so its weekday and month names are too; clock times follow the system.
    static let app = Locale(identifier: "en_US")
}

extension View {
    /// Surface for grouped content, visible in both light and dark mode.
    func panel() -> some View {
        background(Color(nsColor: .controlBackgroundColor))
            .clipShape(.rect(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.separator) }
    }
}

enum Countdown {
    /// "in 7 h 12 min"; rounds up, so it never says 0 while there is time left.
    static func text(until date: Date, from now: Date = Date()) -> String {
        let minutes = Int(min(date.timeIntervalSince(now) / 60, 1e9).rounded(.up))
        if minutes < 1 { return "now" }
        let (days, hours, rest) = (minutes / 1440, minutes % 1440 / 60, minutes % 60)
        let parts = days > 0
            ? ["\(days) d", hours > 0 ? "\(hours) h" : nil]
            : [hours > 0 ? "\(hours) h" : nil, rest > 0 ? "\(rest) min" : nil]
        return "in " + parts.compactMap { $0 }.joined(separator: " ")
    }
}
