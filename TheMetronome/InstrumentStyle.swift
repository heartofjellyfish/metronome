import SwiftUI
import UIKit

enum ControlSkin: String, CaseIterable {
    case sculpted, flat
    static let preference = "appearance.controlSkin"
}

extension EnvironmentValues {
    @Entry var controlSkin: ControlSkin = .sculpted
}

struct InstrumentPalette {
    var dark: Bool
    var body: Color { Color(hex: dark ? 0x343635 : 0xE5E0D5) }
    var ink: Color { Color(hex: dark ? 0xEEE5D1 : 0x262622) }
    var muted: Color { Color(hex: dark ? 0xA8AAA2 : 0x77786F) }
    var pulseSecondary: Color { Color(hex: dark ? 0xB0AC9F : 0x696B60) }
    var pulseWeak: Color { Color(hex: dark ? 0x92958C : 0x7C7E74) }
    var edge: Color { Color(hex: dark ? 0x101210 : 0xA9A292) }
    var top: Color { Color(hex: dark ? 0x414240 : 0xEBE6DB) }
    var bottom: Color { Color(hex: dark ? 0x303230 : 0xDDD7CB) }
    var well: Color { Color(hex: dark ? 0x222422 : 0xD5CFBF) }
    var light: Color { .white.opacity(dark ? 0.10 : 0.65) }
    static let amber = Color(hex: 0xE7A51B)
    static let orange = Color(hex: 0xF5792B)
}
extension Color {
    init(hex: UInt32) { self.init(.sRGB, red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255, opacity: 1) }
}
extension View {
    func technical(_ size: CGFloat = 10, spacing: CGFloat = 2) -> some View {
        font(.system(size: size, weight: .medium, design: .monospaced)).tracking(spacing * L10n.letterSpacingScale)
    }
    func insetPanel(_ p: InstrumentPalette, radius: CGFloat = 21) -> some View {
        background { InstrumentInsetSurface(p: p, radius: radius) }
    }
    func insetPanel(_ p: InstrumentPalette, shape: some InsettableShape, fill: some ShapeStyle) -> some View {
        background {
            shape.fill(fill
                .shadow(.inner(color: .black.opacity(p.dark ? 0.8 : 0.36), radius: 4, x: 2, y: 4))
                .shadow(.inner(color: p.light, radius: 2, x: -1, y: -2)))
        }
        .overlay(shape.stroke(p.light, lineWidth: 1).padding(0.5))
    }
}

private struct InstrumentInsetSurface: View {
    @Environment(\.controlSkin) private var design
    let p: InstrumentPalette
    let radius: CGFloat

    var body: some View {
        let outline = RoundedRectangle(cornerRadius: radius)
        if design == .flat {
            outline.fill(p.well.opacity(0.48))
                .overlay { outline.strokeBorder(p.edge.opacity(0.22), lineWidth: 1) }
        } else {
            outline.fill(p.well
                .shadow(.inner(color: .black.opacity(p.dark ? 0.80 : 0.36), radius: 4, x: 2, y: 4))
                .shadow(.inner(color: p.light, radius: 2, x: -1, y: -2)))
            .overlay { outline.stroke(p.light, lineWidth: 1).padding(0.5) }
        }
    }
}

enum InstrumentType {
    // Compared against the reference: curved 6/9 terminals and condensed bold proportions.
    static func display(_ size: CGFloat) -> Font { .custom("HelveticaNeue-CondensedBold", size: size) }
    static let valueFontName = "HelveticaNeue-Medium"
    static func value(_ size: CGFloat) -> Font { .custom(valueFontName, size: size) }
}

struct ActionIconLabel: View {
    let title: LocalizedStringKey
    let symbol: String

    static var back: Self { Self(title: "Back", symbol: "chevron.backward") }
    static var edit: Self { Self(title: "Edit", symbol: "pencil") }
    static var cancel: Self { Self(title: "Cancel", symbol: "xmark") }
    static var save: Self { Self(title: "Save", symbol: "checkmark") }
    static var done: Self { Self(title: "Done", symbol: "checkmark") }

    var body: some View {
        Label(title, systemImage: symbol)
            .labelStyle(.iconOnly)
            .font(.system(size: 17, weight: .medium))
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }
}

/// Equal action slots keep the title on the sheet's centerline even with one action.
extension View {
    /// Custom editor cards live inside overlays. Only their header handles a pull to close.
    func editorHeaderSwipe(_ action: @escaping () -> Void) -> some View {
        contentShape(Rectangle()).simultaneousGesture(DragGesture(minimumDistance: 18).onEnded { value in
            if value.translation.height > 50 && value.translation.height > abs(value.translation.width) {
                action()
            }
        })
    }

    func discardAlert(_ presented: Binding<Bool>, discard: @escaping () -> Void) -> some View {
        alert("Discard changes?", isPresented: presented) {
            Button("Keep editing", role: .cancel) {}
            Button("Discard", role: .destructive, action: discard)
        }
    }

    @ViewBuilder func protectDraftSheet(_ dirty: Bool, discard: @escaping () -> Void) -> some View {
        if #available(iOS 27, *) {
            dismissalConfirmationDialog("Discard changes?", shouldPresent: dirty) {
                Button("Discard", role: .destructive, action: discard)
                Button("Keep editing", role: .cancel) {}
            }
        } else {
            interactiveDismissDisabled(dirty)
        }
    }
}

struct SheetActionHeader<Leading: View, Trailing: View>: View {
    let title: String
    var titleID = "sheet-page-title"
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 8) {
            actionSlot { leading }
            Text(verbatim: title)
                .font(.headline).multilineTextAlignment(.center)
                .lineLimit(2).truncationMode(.tail)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader).accessibilityIdentifier(titleID)
            actionSlot { trailing }
        }.frame(minHeight: 44)
    }

    private func actionSlot<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ZStack {
            Color.clear.frame(width: 44, height: 44).accessibilityHidden(true).allowsHitTesting(false)
            content()
        }
    }
}

struct HardwareButtonStyle: ButtonStyle {
    var p: InstrumentPalette
    var charcoal = false
    var green = false
    var radius: CGFloat = 10
    var shallow = false
    var capHeight: CGFloat? = nil
    var lift: CGFloat = 1
    var faceColor: Color? = nil
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(green ? Color(hex: 0x243326) : (charcoal || faceColor != nil) ? Color(hex: 0xF5F0E2) : p.ink)
            // Press/release animates the hardware, not replacement text or symbols.
            // A glyph may still own its explicit animation (the transport contour).
            .transaction { $0.animation = nil }
            .background {
                HardwareKeySurface(p: p, charcoal: charcoal, green: green, radius: radius,
                                   pressed: configuration.isPressed, shallow: shallow, lift: lift, faceColor: faceColor)
                    .frame(height: capHeight)
                    .id("\(p.dark)-\(charcoal)-\(green)")
            }
            .offset(y: configuration.isPressed ? 1.6 : 0)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

struct HardwareKeySurface: View {
    @Environment(\.controlSkin) private var skin
    let p: InstrumentPalette
    var charcoal = false
    var green = false
    var radius: CGFloat = 10
    var pressed = false
    var shallow = false
    var lift: CGFloat = 1
    var lightFaceColors: [Color]?
    var faceColor: Color? = nil
    private var r: CGFloat { max(4, radius) }
    private var dark: Bool { !green && (charcoal || p.dark) }
    var body: some View {
        let outline = RoundedRectangle(cornerRadius: r, style: .continuous)
        if skin == .flat {
            let color = green ? Color(hex: 0xAFC7A1)
                : charcoal ? Color(hex: 0x41423D) : p.top
            outline.fill(faceColor ?? color)
                .overlay { outline.strokeBorder(p.edge.opacity(0.30), lineWidth: 0.8) }
                .overlay { outline.fill(.black.opacity(pressed ? 0.08 : 0)) }
        } else if shallow {
            outline.fill(LinearGradient(colors: [p.top, p.body], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay { outline.strokeBorder(LinearGradient(colors: [p.light, p.edge.opacity(0.24)], startPoint: .top, endPoint: .bottom), lineWidth: 0.7) }
                .shadow(color: .black.opacity(pressed ? 0.08 : 0.18), radius: 2, y: pressed ? 0 : 2)
        } else {
            sculptedFace(outline)
        }
    }

    private var faceColors: [Color] {
        if let faceColor { return [faceColor, faceColor] }
        if green { return [Color(hex: 0xAFC7A1), Color(hex: 0x8DA97D)] }
        if charcoal && p.dark { return [Color(hex: 0x252725), Color(hex: 0x181A18)] }
        if dark { return [Color(hex: 0x3D3F3D), Color(hex: 0x303230)] }
        return lightFaceColors ?? [Color(hex: 0xEAE6DD), Color(hex: 0xDDD9CE)]
    }

    private func sculptedFace(_ outline: some InsettableShape) -> some View {
        // A painted face catches one diffuse bevel highlight. Stacked white rims read as stripes on red.
        let rimLight: Color = faceColor == nil ? .white : .clear
        let bevelLight = faceColor == nil ? (dark ? 0.16 : 0.85) : 0.23
        return ZStack {
            // A narrow contact seam, not a thick extruded shelf beneath the key.
            outline.fill(dark ? Color(hex: 0x0A0C0B) : Color(hex: 0x9A9587))
                .offset(y: pressed ? 0 : 0.8 * lift)
                .shadow(color: .black.opacity(dark ? 0.65 : 0.24 * lift), radius: pressed ? 0.6 : 2.1, x: 0.6, y: pressed ? 0.4 : 2.1)
                .shadow(color: .black.opacity(dark ? 0.25 : 0.13), radius: pressed ? 1 : 5, x: 1.3, y: pressed ? 1 : 4)
            outline
                .fill(LinearGradient(colors: faceColors, startPoint: .topLeading, endPoint: .bottomTrailing)
                    .shadow(.inner(color: .white.opacity(bevelLight), radius: 1.6, x: 1.4, y: 1.8))
                    .shadow(.inner(color: .black.opacity(dark ? 0.5 : 0.20), radius: 2.5, x: -1.7, y: -2.3)))
                .overlay(MaterialGrain().opacity(dark ? 0.065 : 0.035).blendMode(.overlay).clipShape(outline))
                .overlay {
                    outline.strokeBorder(LinearGradient(stops: [
                        .init(color: rimLight.opacity(dark ? 0.21 : 0.9), location: 0),
                        .init(color: rimLight.opacity(dark ? 0.08 : 0.35), location: 0.38),
                        .init(color: .black.opacity(dark ? 0.65 : 0.28 / lift), location: 1)
                    ], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8)
                }
                .overlay {
                    if faceColor == nil {
                        outline.inset(by: 2.6)
                            .stroke(LinearGradient(colors: [.white.opacity(dark ? 0.10 : 0.60), .white.opacity(0)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2)
                            .blur(radius: 0.4)
                    }
                }
                .padding(0.65)
        }
    }
}

struct LED: View {
    var on: Bool
    var color = InstrumentPalette.orange
    var size: CGFloat = 7
    var intensity: Double = 1
    var body: some View {
        let light = on ? min(1, max(0, intensity)) : 0
        ZStack {
            // A recessed socket, tinted diffuser and tiny reflected highlight.
            Circle().fill(LinearGradient(colors: [Color.black.opacity(0.65), Color.white.opacity(0.28)], startPoint: .top, endPoint: .bottom))
            Circle().fill(Color(hex: 0x65513A)).padding(size * 0.12)
            Circle().fill(color.opacity(on ? 0.80 + light * 0.20 : 0.12)).padding(size * 0.12)
            Circle().fill(RadialGradient(colors: [Color(hex: 0xFFF5C6).opacity(light * 0.96), .clear], center: .center, startRadius: 0, endRadius: size * 0.54)).padding(size * 0.14)
            Ellipse().fill(.white.opacity(0.25 + light * 0.25))
                .frame(width: size * 0.30, height: size * 0.15).offset(x: -size * 0.13, y: -size * 0.20)
        }
        .frame(width: size, height: size)
        .shadow(color: color.opacity(light * 0.62), radius: size * 0.38)
        .shadow(color: color.opacity(light * 0.20), radius: size * 0.85)
        .accessibilityHidden(true)
    }
}
struct SectionLabel: View {
    let text: String
    let p: InstrumentPalette
    var body: some View {
        HStack(spacing: 14) {
            Text(L10n.text(text)).technical(9, spacing: 2).fixedSize()
            Rectangle().fill(p.edge.opacity(0.65)).frame(height: 0.5)
        }.foregroundStyle(p.ink)
    }
}
struct TempoDial: View {
    @ObservedObject var model: MetronomeModel
    let p: InstrumentPalette
    private let tracking = DialInteraction.Tracking.appDefault
    @State private var interaction = DialInteraction()
    @State private var touching = false
    @GestureState private var dragging = false
    private var pressed: Bool { touching || dragging }
    private var angle: Double {
        if dragging, let pointerAngle = interaction.pointerAngle { return pointerAngle }
        return TempoScale.angle(for: model.bpm, progressive: tracking == .progressive)
    }
    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            let centerDeadZone = side * 0.10
            ZStack {
                DialTicks(p: p, knurl: false, progressive: tracking == .progressive, emphasizeStops: pressed)
                    .accessibilityHidden(true)
                VStack {
                    Spacer()
                    HStack {
                        Text("20").frame(width: 32)
                        Spacer()
                        Text("300").frame(width: 32)
                    }.font(InstrumentType.value(10)).foregroundStyle(p.muted).padding(.horizontal, 20)
                }.padding(.bottom, 3)

                Circle().fill(p.edge).padding(9).offset(y: 4)
                    .shadow(color: .black.opacity(p.dark ? 0.5 : 0.24), radius: 5, x: 3, y: 7)
                Circle().fill(LinearGradient(colors: [p.top, p.bottom], startPoint: .topLeading, endPoint: .bottomTrailing)).padding(9)
                    .overlay { DialTicks(p: p, knurl: true) }
                Circle().fill(LinearGradient(colors: [p.top, p.bottom], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .padding(15).overlay(MaterialGrain().opacity(p.dark ? 0.028 : 0.015).blendMode(.overlay).clipShape(Circle()).padding(15)).overlay(Circle().stroke(p.light, lineWidth: 0.75).padding(15))
                VStack(spacing: 0) {
                    Capsule().fill(InstrumentPalette.amber).frame(width: 4, height: 15)
                    Capsule().fill(p.ink).frame(width: 4, height: 10)
                    Spacer()
                }.padding(.top, 17).padding(.bottom, 17).rotationEffect(.degrees(angle))

            }.frame(width: side, height: side)
                .overlay {
                    if pressed {
                        DialScaleLabels(p: p, progressive: tracking == .progressive, radius: Double(side) / 2 + 8)
                            .frame(width: side + 56, height: side + 56)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                        // The outer marker stays visible when a hand covers the dial.
                        DialPosition(angle: angle)
                            .frame(width: side, height: side)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(Circle())
                .simultaneousGesture(DragGesture(minimumDistance: 0).updating($dragging) { _, active, _ in
                    active = true
                }.onChanged { value in
                    let offset = dialOffset(value.location, side: side)
                    guard tracking.accepts(offset, outside: centerDeadZone) else { interaction.end(); return }
                    if !interaction.isTracking {
                        guard hypot(value.translation.width, value.translation.height) >= 2 else { return }
                        interaction.begin(at: offset, bpm: model.bpm)
                        model.prepareTempoFeedback()
                    } else if let bpm = interaction.move(to: offset, tracking: tracking), bpm != model.bpm {
                        model.setBPM(bpm, rotary: true)
                    }
                })
                .onLongPressGesture(minimumDuration: 60, pressing: { touching = $0 }, perform: {})
                .onChange(of: dragging) { _, active in
                    if !active { interaction.end() }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Tempo")
                .accessibilityIdentifier("tempoDial")
                .accessibilityValue(L10n.format("%d beats per minute", model.bpm))
                .accessibilityAdjustableAction { direction in model.setBPM(model.bpm + (direction == .increment ? 1 : -1)) }
        }.aspectRatio(1, contentMode: .fit)
    }

    private func dialOffset(_ location: CGPoint, side: CGFloat) -> CGPoint {
        CGPoint(x: location.x - side / 2, y: location.y - side / 2)
    }
}

struct DialPosition: View {
    let angle: Double
    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            // Place the marker on the tick track, clear of the exterior numerals.
            let radius = min(size.width, size.height) / 2 - 6
            let theta = (angle - 90) * .pi / 180
            var marker = Path()
            marker.move(to: CGPoint(x: center.x + cos(theta) * (radius - 2),
                                   y: center.y + sin(theta) * (radius - 2)))
            marker.addLine(to: CGPoint(x: center.x + cos(theta) * (radius + 4),
                                      y: center.y + sin(theta) * (radius + 4)))
            context.stroke(marker, with: .color(InstrumentPalette.amber),
                           style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
    }
}

private struct DialScaleLabels: View {
    let p: InstrumentPalette
    let progressive: Bool
    let radius: Double

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            for bpm in TempoScale.labelTempos(progressive: progressive) {
                let theta = (TempoScale.angle(for: bpm, progressive: progressive) - 90) * .pi / 180
                let point = CGPoint(x: Double(center.x) + cos(theta) * radius, y: Double(center.y) + sin(theta) * radius)
                context.draw(Text(bpm.formatted(.number.grouping(.never)))
                    .font(InstrumentType.value(11).weight(.semibold))
                    .foregroundStyle(p.ink), at: point)
            }
        }
    }
}

struct DialTicks: View {
    let p: InstrumentPalette
    let knurl: Bool
    var progressive = false
    var emphasizeStops = false

    var body: some View {
        Canvas { context, size in
            let tempos = progressive ? TempoScale.progressiveTickTempos : Array(stride(from: 20, through: 300, by: 5))
            let markedTempos = emphasizeStops ? TempoScale.labelTempos(progressive: progressive) : []
            let count = knurl ? 150 : tempos.count
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius: Double = Double(min(size.width, size.height)) / 2 - (knurl ? 11 : 2)
            for n in 0..<count {
                let degrees = knurl ? Double(n) / 150 * 360 : TempoScale.angle(for: tempos[n], progressive: progressive) - 90
                let theta = degrees * .pi / 180
                let major = !knurl && markedTempos.contains(tempos[n])
                let length: Double = knurl ? 4 : major ? 6 : 3
                let start = CGPoint(x: Double(center.x) + cos(theta) * (radius - length), y: Double(center.y) + sin(theta) * (radius - length))
                let end = CGPoint(x: Double(center.x) + cos(theta) * radius, y: Double(center.y) + sin(theta) * radius)
                var path = Path(); path.move(to: start); path.addLine(to: end)
                let color = knurl ? p.edge.opacity(0.6) : p.ink.opacity(major ? 0.9 : 0.6)
                context.stroke(path, with: .color(color), lineWidth: major ? 1.1 : 0.7)
            }
        }
    }
}

struct InstrumentBody: View {
    @Environment(\.controlSkin) private var design
    let p: InstrumentPalette
    var body: some View {
        if design == .flat {
            p.body
        } else {
            sculptedBody
        }
    }

    private var sculptedBody: some View {
        ZStack {
            LinearGradient(colors: p.dark ? [Color(hex: 0x444643), Color(hex: 0x303231), Color(hex: 0x262827)] : [Color(hex: 0xE9E4DA), Color(hex: 0xE5E0D5), Color(hex: 0xDDD8CB)], startPoint: .topLeading, endPoint: .bottomTrailing)
            MaterialGrain().opacity(p.dark ? 0.025 : 0.015).blendMode(.overlay)
        }
    }
}
struct MaterialGrain: View {
    private static let texture: CGImage = {
        let side = 192
        var bytes = [UInt8](repeating: 0, count: side * side)
        var seed: UInt64 = 73
        for i in bytes.indices { seed = seed &* 6364136223846793005 &+ 1; bytes[i] = UInt8((seed >> 32) & 255) }
        let data = Data(bytes) as CFData
        let provider = CGDataProvider(data: data)!
        return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0), provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }()
    var body: some View { Image(decorative: Self.texture, scale: 2).resizable(resizingMode: .tile).allowsHitTesting(false).accessibilityHidden(true) }
}

/// Quiet list rows still acknowledge a press without moving the next screen.
struct InsetRowButtonStyle: ButtonStyle {
    let p: InstrumentPalette
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(p.ink.opacity(configuration.isPressed ? 0.09 : 0), in: RoundedRectangle(cornerRadius: 8))
            .transaction { $0.animation = nil }
    }
}

func dismissTextInput() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

/// Observe touches on the app window so short, non-scrolling forms also dismiss naturally.
struct KeyboardGestures: UIViewRepresentable {
    final class Observer: UIView, UIGestureRecognizerDelegate {
        private weak var attached: UIWindow?
        private lazy var tap = UITapGestureRecognizer(target: self, action: #selector(hide))
        private lazy var swipe: UISwipeGestureRecognizer = {
            let gesture = UISwipeGestureRecognizer(target: self, action: #selector(hide))
            gesture.direction = .down
            return gesture
        }()
        override func didMoveToWindow() {
            super.didMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            for gesture in [tap, swipe] as [UIGestureRecognizer] { attached?.removeGestureRecognizer(gesture) }
            attached = window
            guard let window else { return }
            for gesture in [tap, swipe] as [UIGestureRecognizer] {
                gesture.delegate = self
                gesture.cancelsTouchesInView = false
                gesture.isEnabled = false
                window.addGestureRecognizer(gesture)
            }
            for event in [UITextField.textDidBeginEditingNotification, UITextView.textDidBeginEditingNotification] {
                NotificationCenter.default.addObserver(self, selector: #selector(beganEditing(_:)), name: event, object: nil)
            }
            NotificationCenter.default.addObserver(self, selector: #selector(toggle(_:)), name: UIResponder.keyboardWillShowNotification, object: nil)
            NotificationCenter.default.addObserver(self, selector: #selector(toggle(_:)), name: UIResponder.keyboardWillHideNotification, object: nil)
        }
        private weak var focusedInput: UIView?
        private weak var adjustedScroll: UIScrollView?
        private var originalInset: CGFloat = 0
        private func restoreInset() {
            adjustedScroll?.contentInset.bottom = originalInset
            adjustedScroll = nil
        }
        private func revealInput(over keyboard: CGRect) {
            guard let window = attached, let input = focusedInput, input.isFirstResponder else { return }
            var ancestor = input.superview
            while let view = ancestor {
                if let scroll = view as? UIScrollView, !(scroll is UITextView) {
                    let frame = scroll.convert(scroll.bounds, to: window)
                    let obstruction = frame.intersection(window.convert(keyboard, from: window.screen.coordinateSpace))
                    guard !obstruction.isNull else { return }
                    if adjustedScroll !== scroll {
                        restoreInset()
                        adjustedScroll = scroll
                        originalInset = scroll.contentInset.bottom
                    }
                    scroll.contentInset.bottom = max(originalInset, obstruction.height)
                    scroll.scrollRectToVisible(input.convert(input.bounds, to: scroll).insetBy(dx: 0, dy: -10), animated: false)
                    return
                }
                ancestor = view.superview
            }
        }
        @objc private func beganEditing(_ note: Notification) {
            guard let field = note.object as? UIView, field.window === attached else { return }
            focusedInput = field
            if let keyboardFrame { revealInput(over: keyboardFrame) }
        }
        private var keyboardFrame: CGRect?
        @objc private func toggle(_ note: Notification) {
            tap.isEnabled = note.name == UIResponder.keyboardWillShowNotification
            swipe.isEnabled = tap.isEnabled
            if tap.isEnabled, let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect {
                keyboardFrame = frame
                revealInput(over: frame)
            } else { keyboardFrame = nil; restoreInset() }
        }
        @objc private func hide() { attached?.endEditing(true) }
        func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            var view = touch.view
            while let current = view {
                if current is UITextField || current is UITextView { return false }
                view = current.superview
            }
            return true
        }
        func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
    func makeUIView(context: Context) -> Observer { Observer() }
    func updateUIView(_ view: Observer, context: Context) {}
}

struct InstrumentSelectionButtonStyle: ButtonStyle {
    let p: InstrumentPalette
    let selected: Bool
    var capHeight: CGFloat? = nil
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(selected ? Color(hex: 0xF5F0E2) : p.ink)
            .background {
                if selected || configuration.isPressed {
                    HardwareKeySurface(p: p, charcoal: selected, radius: 10, pressed: true)
                        .frame(height: capHeight)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 10))
            .offset(y: configuration.isPressed ? 1 : 0)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}
