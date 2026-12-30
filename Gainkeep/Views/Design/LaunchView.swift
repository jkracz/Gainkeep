import SwiftUI

/// The launch animation: the ring builds clockwise, then the dumbbell slides out of the
/// G's upright. It picks up from the launch screen's plain violet, takes under a second and
/// stops exactly on the logo. With Reduce Motion the logo is just there.
struct LaunchView: View {
    /// Called when the mark has settled.
    let finished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Turning this on starts every part at once, each with its own delay. They share one
    /// clock, so a busy launch can drop frames but never play the parts out of order.
    @State private var isPlaying = false

    private static let size: CGFloat = 200
    private static let stations: [LogoPart] = [.topStation, .cornerStation, .leftStation]
    private static let duration = 0.95

    private var isBuilt: Bool { isPlaying || reduceMotion }

    var body: some View {
        ZStack {
            // Under the stations, so it comes out from behind the upright.
            LogoPart.dumbbell
                .fill(Color(.volt))
                .offset(x: isBuilt ? 0 : 76)
                .animation(.timingCurve(0.3, 0.7, 0.2, 1, duration: 0.26).delay(0.47), value: isPlaying)
                .opacity(isBuilt ? 1 : 0)
                .animation(.linear(duration: 0.01).delay(0.47), value: isPlaying)
                .clipShape(.rect.size(width: 170, height: Self.size))
            ForEach(Array(Self.stations.enumerated()), id: \.element) { index, station in
                let delay = Double(index) * 0.11
                station
                    .fill(Color(.onBrand))
                    .rotationEffect(.degrees(isBuilt ? 0 : -38))
                    .animation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.3).delay(delay), value: isPlaying)
                    .opacity(isBuilt ? 1 : 0)
                    .animation(.linear(duration: 0.15).delay(delay), value: isPlaying)
            }
        }
        .frame(width: Self.size, height: Self.size)
        .keyframeAnimator(initialValue: 1, trigger: isPlaying) { mark, scale in
            mark.scaleEffect(reduceMotion ? 1 : scale)
        } keyframes: { _ in
            // The dumbbell lands and the mark lifts a touch, then settles.
            LinearKeyframe(1, duration: 0.66)
            CubicKeyframe(1.045, duration: 0.095)
            CubicKeyframe(1, duration: 0.095)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.brand))
        .ignoresSafeArea()
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: "Gainkeep"))
        .task {
            // One beat first, so the opening frames aren't lost to launch work.
            try? await Task.sleep(for: .milliseconds(80))
            isPlaying = true
        }
        .onAnimationEnd(of: isPlaying, after: reduceMotion ? 0.4 : Self.duration, perform: finished)
    }
}

/// Reports when a stretch of animation time has passed, on the same clock as the
/// animations rather than the wall clock.
private struct AnimationTimer: ViewModifier, Animatable {
    var progress: Double
    let action: () -> Void

    var animatableData: Double {
        get { progress }
        set {
            progress = newValue
            if newValue >= 1 { Task { @MainActor [action] in action() } }
        }
    }

    func body(content: Content) -> some View { content }
}

private extension View {
    func onAnimationEnd(of isPlaying: Bool, after seconds: Double, perform action: @escaping () -> Void) -> some View {
        modifier(AnimationTimer(progress: isPlaying ? 1 : 0, action: action))
            .animation(.linear(duration: seconds), value: isPlaying)
    }
}

#Preview {
    LaunchView {}
}
