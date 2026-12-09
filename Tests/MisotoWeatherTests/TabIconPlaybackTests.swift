import Testing
@testable import MisotoWeather

/// The tab icon's frame player: each trigger plays the four frames twice and rests on frame 0; Reduce Motion and Low
/// Power Mode keep it on frame 0; it never loops on its own.
struct TabIconPlaybackTests {
    static let triggers: [TabIconPlayback.Trigger] = [.becameActive, .familyChanged, .tabSelected]

    /// Every frame shown from a trigger until the player stops asking for more.
    private func run(_ playback: inout TabIconPlayback) -> [Int] {
        var shown = [playback.frame]
        while playback.isPlaying {
            playback.advance()
            shown.append(playback.frame)
        }
        return shown
    }

    @Test(arguments: triggers)
    func eachTriggerPlaysTwoLoopsAndRests(_ trigger: TabIconPlayback.Trigger) {
        var playback = TabIconPlayback()
        playback.trigger(trigger, allowsMotion: true)
        #expect(playback.isPlaying)
        #expect(run(&playback) == [0, 1, 2, 3, 0, 1, 2, 3, 0])
        #expect(!playback.isPlaying)
        #expect(playback.frame == 0)
    }

    /// Resting means resting: stepping a stopped player shows nothing new.
    @Test func itNeverLoopsOnItsOwn() {
        var playback = TabIconPlayback()
        #expect(!playback.isPlaying)
        for _ in 0..<20 { playback.advance() }
        #expect(playback.frame == 0)
        playback.trigger(.becameActive, allowsMotion: true)
        _ = run(&playback)
        for _ in 0..<20 { playback.advance() }
        #expect(playback.frame == 0)
        #expect(playback.stepsLeft == 0)
    }

    @Test func aTriggerMidPlayStartsOver() {
        var playback = TabIconPlayback()
        playback.trigger(.becameActive, allowsMotion: true)
        let firstRun = playback.run
        for _ in 0..<5 { playback.advance() }
        #expect(playback.frame == 1)
        playback.trigger(.familyChanged, allowsMotion: true)
        #expect(playback.run == firstRun + 1)
        #expect(playback.frame == 0)
        #expect(playback.stepsLeft == WeatherFamily.frameCount * TabIconPlayback.loops)
    }

    @Test(arguments: triggers)
    func reduceMotionShowsTheRestFrameOnly(_ trigger: TabIconPlayback.Trigger) {
        var playback = TabIconPlayback()
        let allowed = TabIconPlayback.allowsMotion(reduceMotion: true, lowPower: false)
        playback.trigger(trigger, allowsMotion: allowed)
        #expect(!playback.isPlaying)
        #expect(run(&playback) == [0])
        #expect(playback.run == 0)
    }

    @Test(arguments: triggers)
    func lowPowerShowsTheRestFrameOnly(_ trigger: TabIconPlayback.Trigger) {
        var playback = TabIconPlayback()
        let allowed = TabIconPlayback.allowsMotion(reduceMotion: false, lowPower: true)
        playback.trigger(trigger, allowsMotion: allowed)
        #expect(run(&playback) == [0])
    }

    @Test func motionNeedsBothSwitchesOff() {
        #expect(TabIconPlayback.allowsMotion(reduceMotion: false, lowPower: false))
        #expect(!TabIconPlayback.allowsMotion(reduceMotion: true, lowPower: false))
        #expect(!TabIconPlayback.allowsMotion(reduceMotion: false, lowPower: true))
        #expect(!TabIconPlayback.allowsMotion(reduceMotion: true, lowPower: true))
    }

    /// Reduce Motion or Low Power switched on mid-play drops straight to the rest pose; a still trigger mid-play does
    /// the same.
    @Test func stoppingMidPlayRestsAtOnce() {
        var playback = TabIconPlayback()
        playback.trigger(.tabSelected, allowsMotion: true)
        playback.advance()
        playback.advance()
        playback.stop()
        #expect(playback.frame == 0)
        #expect(!playback.isPlaying)
        playback.trigger(.tabSelected, allowsMotion: true)
        playback.advance()
        playback.trigger(.familyChanged, allowsMotion: false)
        #expect(playback.frame == 0)
        #expect(!playback.isPlaying)
    }

    /// 150–200 ms a frame, 1.4 s for the two loops.
    @Test func timingStaysInRange() {
        let interval = TabIconPlayback.frameInterval
        #expect(interval == .milliseconds(175))
        #expect(TabIconPlayback.loops == 2)
        let total = interval * (WeatherFamily.frameCount * TabIconPlayback.loops)
        #expect(total == .milliseconds(1400))
    }
}
