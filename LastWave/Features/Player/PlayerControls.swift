import AVKit
import SwiftUI

extension PlayerControlling {
    var failureMessage: String? {
        if case .failed(let message) = state { message } else { nil }
    }

    /// Loading the next song is not a pause.
    var looksPlaying: Bool { state == .playing || state == .loading }
}

/// A clock time such as "3:07" or "1:02:45".
func playbackTime(_ seconds: TimeInterval) -> String {
    let whole = seconds.isFinite ? max(0, seconds.rounded(.down)) : 0
    return Duration.seconds(whole).formatted(.time(pattern: whole >= 3600 ? .hourMinuteSecond : .minuteSecond))
}

// MARK: - Buttons

/// A button on the cover's colours: a veil of the text colour instead of a grey surface.
struct PlayerButtonStyle: ButtonStyle {
    /// Place in a row of connected buttons.
    enum Shape { case whole, leading, trailing }

    var shape = Shape.whole
    /// Nil fills the width it is offered.
    var width: CGFloat?
    var height: CGFloat
    var isOn = false
    var isClear = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.iconOnly)
            .font(.system(size: width == nil ? 18 : height * 0.4, weight: .semibold))
            .foregroundStyle(isOn ? Color.waveOnAccent : Color.primary)
            .frame(minWidth: width, maxWidth: width ?? .infinity)
            .frame(height: height)
            .background(isOn ? Color.waveAccent : Color.primary.opacity(isClear ? 0 : 0.1), in: outline)
            .contentShape(.rect)
            .modifier(PressEffect(isPressed: configuration.isPressed))
            .animation(.snappy, value: isOn)
    }

    private var outline: UnevenRoundedRectangle {
        let leading = isOn || shape == .whole || shape == .leading ? height / 2 : Metrics.innerRadius
        let trailing = isOn || shape == .whole || shape == .trailing ? height / 2 : Metrics.innerRadius
        return UnevenRoundedRectangle(
            topLeadingRadius: leading, bottomLeadingRadius: leading, bottomTrailingRadius: trailing, topTrailingRadius: trailing,
            style: .continuous
        )
    }
}

/// Translucent full-player button, readable over any album artwork.
struct PlayerGlassCircleStyle: ButtonStyle {
    let side: CGFloat
    var isOn = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.iconOnly)
            .font(.system(size: side * 0.42, weight: .semibold))
            .foregroundStyle(Color.white)
            .frame(width: side, height: side)
            .background {
                Circle()
                    .fill(.ultraThinMaterial)
                    .overlay {
                        Circle().fill(Color.white.opacity(isOn ? 0.24 : 0.06))
                    }
            }
            .overlay { Circle().strokeBorder(.white.opacity(isOn ? 0.5 : 0.18), lineWidth: 1) }
            .contentShape(Circle())
            .modifier(PressEffect(isPressed: configuration.isPressed))
    }
}

/// Bare symbols, as in Apple's player.
struct TransportStyle: ButtonStyle {
    let size: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.iconOnly)
            .font(.system(size: size))
            .foregroundStyle(Color.primary)
            .frame(minWidth: Metrics.minTapTarget, maxWidth: .infinity, minHeight: Metrics.minTapTarget)
            .contentShape(.rect)
            .modifier(PressEffect(isPressed: configuration.isPressed))
    }
}

private struct PressEffect: ViewModifier {
    let isPressed: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(isPressed && !reduceMotion ? 0.94 : 1)
            .opacity(isPressed ? 0.8 : 1)
            .animation(.snappy(duration: 0.2), value: isPressed)
    }
}

/// Play, pause and skip: a symbol with a light tap.
struct HapticButton: View {
    let title: String
    let symbol: String
    var isBusy = false
    let action: () -> Void

    @State private var taps = 0

    var body: some View {
        Button {
            taps += 1
            action()
        } label: {
            Label {
                Text(title)
            } icon: {
                Image(systemName: symbol)
                    .contentTransition(.symbolEffect(.replace))
                    .animation(.snappy, value: symbol)
                    .opacity(isBusy ? 0 : 1)
                    .overlay { if isBusy { ProgressView() } }
            }
        }
        .accessibilityLabel(title)
        .sensoryFeedback(.impact(weight: .light), trigger: taps)
    }
}

struct PlayPauseButton: View {
    let size: CGFloat
    var glassSide: CGFloat? = nil

    @Environment(AppServices.self) private var services

    var body: some View {
        let player = services.player
        let button = HapticButton(
            title: player.looksPlaying ? "Pause" : "Play",
            symbol: player.looksPlaying ? "pause.fill" : "play.fill",
            isBusy: player.state == .loading
        ) { player.togglePlayPause() }
        if let glassSide {
            button.buttonStyle(PlayerGlassCircleStyle(side: glassSide))
        } else {
            button.buttonStyle(TransportStyle(size: size))
        }
    }
}

struct TransportRow: View {
    var isCompact = false
    @Environment(AppServices.self) private var services

    var body: some View {
        let player = services.player
        HStack(spacing: 0) {
            Group {
                // Nobody wants to lose an hour-long episode to a tap; the queue still changes it.
                if player.current?.podcast != nil {
                    HapticButton(title: "Back 15 Seconds", symbol: "gobackward.15") { player.seek(to: max(0, player.livePosition(at: .now) - 15)) }
                } else {
                    HapticButton(title: "Previous", symbol: "backward.fill") { player.previous() }
                }
            }
            .buttonStyle(TransportStyle(size: 32))
            PlayPauseButton(size: 40, glassSide: isCompact ? 66 : 88)
            Group {
                if player.current?.podcast != nil {
                    HapticButton(title: "Forward 30 Seconds", symbol: "goforward.30") {
                        player.seek(to: min(player.duration, player.livePosition(at: .now) + 30))
                    }
                } else {
                    HapticButton(title: "Next", symbol: "forward.fill") { player.next() }
                }
            }
            .buttonStyle(TransportStyle(size: 32))
        }
        // Within reach of one thumb, and not spread over the whole width.
        .frame(maxWidth: 314)
        .frame(height: isCompact ? 66 : 88)
    }
}

private struct ShuffleButton: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        let isOn = services.player.isShuffled
        Button("Shuffle", systemImage: "shuffle") { services.player.setShuffled(!isOn) }
            .buttonStyle(PlayerButtonStyle(height: BottomRow.height, isOn: isOn, isClear: true))
            .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct RepeatButton: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        let mode = services.player.repeatMode
        Button("Repeat", systemImage: mode == .one ? "repeat.1" : "repeat") {
            switch mode {
            case .off: services.player.setRepeatMode(.all)
            case .all: services.player.setRepeatMode(.one)
            case .one: services.player.setRepeatMode(.off)
            }
        }
        .buttonStyle(PlayerButtonStyle(height: BottomRow.height, isOn: mode != .off, isClear: true))
        .accessibilityValue(mode == .off ? "Off" : mode == .all ? "All Songs" : "This Song")
    }
}

/// A single glass pill for shuffle, AirPlay, queue and repeat.
struct BottomRow: View {
    fileprivate static let height: CGFloat = 52

    @Environment(Navigator.self) private var navigator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isQueueOpen = navigator.nowPlayingPanel == .queue
        HStack(spacing: 4) {
            ShuffleButton()
            AirPlayButton()
                .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                .frame(maxWidth: .infinity)
            Button("Queue", systemImage: "list.bullet") {
                withAnimation(reduceMotion ? nil : .smooth) { navigator.nowPlayingPanel = isQueueOpen ? nil : .queue }
            }
            .buttonStyle(PlayerButtonStyle(height: Self.height, isOn: isQueueOpen, isClear: true))
            .accessibilityAddTraits(isQueueOpen ? .isSelected : [])
            RepeatButton()
        }
        .padding(3)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay { Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 1) }
    }
}

private struct AirPlayButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = .white
        view.activeTintColor = .white
        return view
    }

    func updateUIView(_ view: AVRoutePickerView, context: Context) {}
}

// MARK: - Seek bar

/// The only part of the controls that reads the position, so nothing else redraws as the song moves.
struct SeekBar: View {
    var showsQuality = false
    private struct Drag: Equatable {
        var origin: TimeInterval
        var target: TimeInterval
    }

    @Environment(AppServices.self) private var services
    @GestureState private var drag: Drag?
    @State private var releases = 0

    var body: some View {
        let player = services.player
        let duration = player.duration.isFinite ? max(0, player.duration) : 0
        let position = drag?.target ?? min(max(0, player.position.isFinite ? player.position : 0), duration)
        VStack(spacing: 6) {
            bar(position: position, duration: duration)
            HStack(spacing: 8) {
                Text(playbackTime(position))
                    .fixedSize()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .allowsHitTesting(false)
                if showsQuality { QualityLabel().layoutPriority(1) }
                Text(duration > 0 ? "-" + playbackTime(duration.rounded(.down) - position.rounded(.down)) : "--:--")
                    .fixedSize()
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .allowsHitTesting(false)
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(Color.primary.opacity(PlayerInk.secondary))
        }
        .onChange(of: drag) { old, new in
            guard new == nil, let old, old.target != old.origin else { return }
            player.seek(to: old.target)
            releases += 1
        }
        .sensoryFeedback(.selection, trigger: releases)
    }

    private func bar(position: TimeInterval, duration: TimeInterval) -> some View {
        let player = services.player
        let fraction = duration > 0 ? min(1, max(0, position / duration)) : 0
        return GeometryReader { proxy in
            let width = proxy.size.width
            let marker = min(max(CGFloat(fraction) * width, 2), max(2, width - 2))
            ZStack(alignment: .leading) {
                // Stylized waveform bars represent progress, not measured audio amplitude.
                SwiftUI.Canvas { context, size in
                    let count = max(1, Int(size.width / 4))
                    let strideWidth = size.width / CGFloat(count)
                    for index in 0..<count {
                        let wave = CGFloat((index * 37 + index * index * 11) % 21) / 20
                        let height = 6 + wave * 15
                        let x = CGFloat(index) * strideWidth
                        let rect = CGRect(x: x, y: (size.height - height) / 2,
                                          width: min(2.2, strideWidth * 0.65), height: height)
                        let played = Double(index) / Double(count) <= fraction
                        context.fill(Path(roundedRect: rect, cornerRadius: 1.2),
                                     with: .color(.white.opacity(played ? 0.88 : 0.28)))
                    }
                }
                .accessibilityHidden(true)
                Capsule()
                    .fill(.white)
                    .frame(width: 3, height: drag == nil ? 32 : 38)
                    .offset(x: marker - 1.5)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).updating($drag) { value, state, _ in
                    guard duration > 0, width > 0 else { return }
                    let origin = state?.origin ?? position
                    let target = Double(min(1, max(0, value.location.x / width))) * duration
                    state = Drag(origin: origin, target: target)
                }
            )
        }
        .frame(height: 42)
        .accessibilityElement()
        .accessibilityLabel("Track Position")
        .accessibilityValue("\(spoken(position)) of \(spoken(duration))")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: player.seek(to: min(player.position + 10, duration))
            case .decrement: player.seek(to: max(player.position - 10, 0))
            @unknown default: break
            }
        }
    }

    private func spoken(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds.rounded(.down)).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))
    }
}

struct QualityLabel: View {
    @Environment(AppServices.self) private var services
    @State private var showsDetail = false

    var body: some View {
        if let quality = services.player.streamQuality {
            Button { showsDetail = true } label: {
                ViewThatFits(in: .horizontal) {
                    Text(quality.badge).fixedSize()
                    Text(quality.shortLabel).fixedSize()
                }
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.primary.opacity(0.14), in: .rect(cornerRadius: 5, style: .continuous))
                .contentShape(Rectangle().inset(by: -13))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows audio details")
            .popover(isPresented: $showsDetail) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(quality.badge).waveFont(.section)
                    Text(quality.detail).font(.subheadline)
                    if let provider = services.player.streamProvider {
                        Text("From \(provider)").font(.footnote).foregroundStyle(Color.secondary)
                    }
                }
                .foregroundStyle(Color.primary)
                .padding()
                .presentationCompactAdaptation(.popover)
            }
        }
    }
}

extension StreamQuality {
    /// For large text, for example "Hi-Res".
    var shortLabel: String { badge == "Hi-Res Lossless" ? "Hi-Res" : badge }
}

// MARK: - Menus

struct SpeedPicker: View {
    @Environment(AppServices.self) private var services

    private static let rates: [Float] = [0.5, 0.75, 1, 1.25, 1.5, 2]

    var body: some View {
        let rate = Binding { services.player.rate } set: { services.player.setRate($0) }
        Picker("Playback Speed", systemImage: "gauge.with.dots.needle.67percent", selection: rate) {
            ForEach(Self.rates, id: \.self) { rate in
                Text("\(rate.formatted())×").tag(rate)
            }
        }
        .pickerStyle(.menu)
    }
}

/// Contents of the sleep timer menus.
struct SleepTimerOptions: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        let player = services.player
        Section {
            ForEach([15, 30, 45, 60], id: \.self) { minutes in
                Button(minutes == 60 ? "1 Hour" : "\(minutes) Minutes") {
                    player.setSleepTimer(.at(Date(timeIntervalSinceNow: Double(minutes) * 60)))
                }
            }
            Button("End of Song") { player.setSleepTimer(.endOfTrack) }
        } header: {
            switch player.sleepTimer {
            case .at(let date): Text("Music Stops at \(date, format: .dateTime.hour().minute())")
            case .endOfTrack: Text("Music Stops After This Song")
            case nil: Text("Stop Playing In")
            }
        }
        if player.sleepTimer != nil {
            Button("Turn Off Timer", systemImage: "xmark", role: .destructive) { player.setSleepTimer(nil) }
        }
    }
}
