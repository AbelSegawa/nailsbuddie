
import SwiftUI

@main
struct RIANailBaddieApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark)
        }
    }
}

enum RIATheme {
    static let background = Color(red: 0.045, green: 0.045, blue: 0.055)
    static let card = Color(red: 0.105, green: 0.10, blue: 0.115)
    static let gold = Color(red: 0.84, green: 0.69, blue: 0.43)
    static let cream = Color(red: 0.96, green: 0.92, blue: 0.84)
    static let muted = Color.gray
}

extension Int64 {
    var ugx: String {
        "UGX " + self.formatted(.number.locale(Locale(identifier: "en_UG")))
    }
}
