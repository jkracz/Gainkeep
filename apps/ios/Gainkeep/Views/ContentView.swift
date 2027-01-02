import SwiftUI

struct ContentView: View {
    @Environment(SyncCoordinator.self) private var coordinator
    @State private var hasPlayedLaunch = false

    /// The logo stays up until the animation has finished and there's something to show.
    private var isLaunching: Bool { !hasPlayedLaunch || !coordinator.hasLoaded }

    var body: some View {
        ZStack {
            if !coordinator.hasLoaded {
                Color(.canvas).ignoresSafeArea()
            } else if coordinator.isSetUp {
                HomeView()
            } else {
                SetupView()
            }
            if isLaunching {
                LaunchView { hasPlayedLaunch = true }
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .animation(.easeOut(duration: 0.25), value: isLaunching)
        .statusBarHidden(isLaunching)
        .tint(Color(.accent))
    }
}
