import SwiftUI

/// Launch Screen view - shown immediately when app starts
/// This is referenced in Info.plist under UILaunchScreen
struct LaunchScreenView: View {
    var body: some View {
        ZStack {
            // Brand background color
            Color(red: 240/255, green: 238/255, blue: 233/255)
                .ignoresSafeArea()
            
            // FUNKHAUS branding
            Text("FUNKHAUS")
                .font(.custom("AllRoundGothicW01-Demi", size: 48))
                .tracking(2)
                .foregroundStyle(Color(red: 250/255, green: 114/255, blue: 0.10))
        }
    }
}

#Preview {
    LaunchScreenView()
}
