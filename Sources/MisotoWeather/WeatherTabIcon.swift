import MisotoMotion
import SwiftUI

/// A tab icon that wears the sky: the family's frame from the app's ``WeatherFrameCatalog``, stepped through its four
/// frames twice when the app comes to the front, when the sky changes and when the tab is selected, then resting on
/// frame 0. It holds frame 0 under Reduce Motion and in Low Power Mode. The native tab bar plays no symbol effects, so
/// the motion is whole images swapped with no crossfade; only a new sky gets the `.replace` transition. Without
/// weather it shows the plain sun (`sun.max`, `sun.max.fill` while selected).
///
/// Use it as a `Tab` label's image. The frame lives in this view's own state, so a frame step redraws the label
/// alone, never the `TabView` around it.
public struct WeatherTabIcon: View {
    private let family: WeatherFamily?
    private let selected: Bool
    private let activations: Int
    private let frames: WeatherFrameCatalog

    @ReduceMotion private var reduceMotion
    @State private var lowPower = LowPowerMode.shared
    @State private var playback = TabIconPlayback()

    /// - Parameters:
    ///   - family: the sky to wear, usually ``WeatherStore/family``; nil shows the plain sun.
    ///   - selected: whether the icon's tab is selected: the filled frames, and a play when it becomes selected.
    ///   - activations: a count that rises each time the app comes to the front, usually
    ///     ``WeatherStore/activations``; each rise plays the loops.
    ///   - frames: where the app keeps its drawn frames.
    public init(family: WeatherFamily?, selected: Bool, activations: Int, frames: WeatherFrameCatalog) {
        self.family = family
        self.selected = selected
        self.activations = activations
        self.frames = frames
    }

    public var body: some View {
        image
            .animation(Motion.quick, value: family)
            .onAppear { play(.becameActive) }
            .onChange(of: activations) { _, _ in play(.becameActive) }
            .onChange(of: family) { _, _ in play(.familyChanged) }
            .onChange(of: selected) { _, isSelected in
                if isSelected { play(.tabSelected) }
            }
            .onChange(of: allowsMotion) { _, allowed in
                if !allowed { playback.stop() }
            }
            .task(id: playback.run) { await drive() }
    }

    @ViewBuilder
    private var image: some View {
        if let family {
            Image(frames.assetName(family, frame: playback.frame, filled: selected), bundle: frames.bundle)
                .contentTransition(.symbolEffect(.replace))
        } else {
            Image(systemName: selected ? "sun.max.fill" : "sun.max")
                .contentTransition(.symbolEffect(.replace))
        }
    }

    private var allowsMotion: Bool {
        TabIconPlayback.allowsMotion(reduceMotion: reduceMotion, lowPower: lowPower.isEnabled)
    }

    private func play(_ trigger: TabIconPlayback.Trigger) {
        guard family != nil else {
            playback.stop()
            return
        }
        playback.trigger(trigger, allowsMotion: allowsMotion)
    }

    /// Steps the frames, each swap outside any animation so the bar cuts from one image to the next. Ends on its own
    /// once the icon rests.
    private func drive() async {
        while playback.isPlaying {
            do {
                try await Task.sleep(for: TabIconPlayback.frameInterval)
            } catch {
                return
            }
            var step = Transaction()
            step.disablesAnimations = true
            withTransaction(step) { playback.advance() }
        }
    }
}
