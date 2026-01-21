import SwiftUI

struct RootView: View {
    @State private var showSplash = true

    // 表示時間（秒）
    private let splashSeconds: Double = 1.2

    var body: some View {
        ZStack {
            ContentView()
                .opacity(showSplash ? 0 : 1)

            if showSplash {
                SplashView()
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        .onAppear {
            // Task.sleep が効かない/走らない環境があるので、まずは確実な DispatchQueue を使う
            DispatchQueue.main.asyncAfter(deadline: .now() + splashSeconds) {
                withAnimation(.easeOut(duration: 0.25)) {
                    showSplash = false
                }
            }
        }
    }
}
