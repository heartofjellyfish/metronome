import SwiftUI

struct TunerYangqin: TunerWireDiagram {
    let selectedCourse: Int?

    struct Course {
        let bridge: Int
        let number: Int
        let pitch: Int
        let wires: Range<Int>
        let y: CGFloat

        let strikesRight: Bool

        var strikeSide: String { tunerText(strikesRight ? "Strike right of bridge" : "Strike left of bridge") }
        var name: String { String(format: tunerText("Bridge %d"), bridge + 1) + " · \(number)" }
    }

    static func oppositeIndex(for index: Int) -> Int? {
        let course = courses[index]
        return courses.firstIndex {
            $0.bridge == course.bridge && $0.number == course.number && $0.strikesRight != course.strikesRight
        }
    }

    var selectedBridge: Int? { selectedCourse.map { Self.courses[$0].bridge + 1 } }
    var showsBridgeDetail: Bool { selectedBridge != nil }

    private struct BridgeDetail {
        let frame: CGRect
        let selected: Course
        let rows: [Course]

        init(frame: CGRect, course: Course) {
            self.frame = frame
            self.selected = course
            let column = TunerYangqin.courses.filter { $0.bridge == course.bridge && $0.strikesRight == course.strikesRight }
            let count = min(7, column.count)
            let start = max(0, min(column.count - count, course.number - 1 - count / 2))
            rows = Array(column[start..<start + count].reversed())
        }

        private var isDoubleSided: Bool { selected.bridge == 1 }

        // Bridge 2 retains its established viewport. The other banks use the
        // full soundboard's bridge slants and roller offsets at each course.
        private func points(for row: Int) -> (left: CGPoint, saddle: CGPoint, right: CGPoint) {
            let step = CGFloat(row)
            if isDoubleSided {
                let y = frame.minY + frame.height * (0.12 + step * 0.126)
                return (
                    CGPoint(x: frame.minX + frame.width * (0.17 - step * 0.005), y: y),
                    CGPoint(x: frame.minX + frame.width * (0.477 - step * 0.0018), y: y),
                    CGPoint(x: frame.minX + frame.width * (0.86 + step * 0.005), y: y)
                )
            }
            let course = rows[row]
            let yFraction = rows.count == 3 ? 0.33 + step * 0.208 : 0.12 + step * 0.126
            let y = frame.minY + frame.height * yFraction
            let endpoints = TunerYangqin.endpoints(course: course, wire: course.wires.lowerBound)
            let offset = TunerYangqin.rollerInset(bridge: course.bridge)
            func projected(_ x: CGFloat) -> CGPoint {
                CGPoint(x: frame.minX + frame.width * (x - 14) / 512, y: y)
            }
            return (projected(endpoints.anchor.x + offset), projected(endpoints.bridge.x), projected(endpoints.pin.x - offset))
        }

        func position(at point: CGPoint) -> Int? {
            let top = points(for: 0).saddle.y
            let spacing = points(for: 1).saddle.y - top
            let row = Int(((point.y - top) / spacing).rounded())
            guard rows.indices.contains(row) else { return nil }
            let (left, saddle, right) = points(for: row)
            guard (left.x - 6...right.x + 6).contains(point.x) else { return nil }
            let strikesRight = point.x >= saddle.x
            let course = rows[row]
            if strikesRight == course.strikesRight { return course.wires.lowerBound }
            return TunerYangqin.oppositeIndex(for: course.wires.lowerBound)
        }

        func draw(in context: GraphicsContext, surface: Color, drawing: TunerStringDrawing) {
            let finish = TunerArtworkRelief(palette: drawing.palette, outlinesFittings: false)
            let ink = drawing.palette.ink
            let saddleTint = drawing.palette.dark ? Color(hex: 0x68675D) : nil
            let bridgeTint = drawing.palette.dark ? Color(hex: 0x474A43) : nil
            let darkRelief = drawing.relief && drawing.palette.dark
            let rollerTint = darkRelief ? Color(hex: 0x969489) : nil
            let rollerRadius: CGFloat = darkRelief ? 2.2 : 1.75
            let top = points(for: 0)
            let bottom = points(for: rows.count - 1)
            let topY = frame.minY + 7
            let bottomY = frame.maxY - 7
            let leftTop = CGPoint(x: top.left.x - 24, y: topY)
            let rightTop = CGPoint(x: top.right.x + 24, y: topY)
            let leftBottom = CGPoint(x: bottom.left.x - 24, y: bottomY)
            let rightBottom = CGPoint(x: bottom.right.x + 24, y: bottomY)
            let soundboard = Path { path in
                path.move(to: leftTop)
                path.addLine(to: rightTop)
                path.addLine(to: rightBottom)
                path.addLine(to: leftBottom)
                path.closeSubpath()
            }
            let hasFarRim = rows.count == 3
            let topLight = CGPoint(x: frame.midX, y: topY)
            let bottomLight = CGPoint(x: frame.midX, y: bottomY)
            if drawing.relief {
                let tone = drawing.palette.dark ? Color(hex: 0x62635B) : Color(hex: 0xAF9F86)
                let grain = Gradient(stops: [
                    .init(color: tone.opacity(hasFarRim ? 0.24 : 0), location: 0),
                    .init(color: tone.opacity(0.21), location: 0.22),
                    .init(color: tone.opacity(0.12), location: 0.76),
                    .init(color: tone.opacity(0), location: 1)
                ])
                context.fill(soundboard, with: .linearGradient(grain, startPoint: topLight, endPoint: bottomLight))
            }
            let rim = ink.opacity(drawing.relief ? 0.23 : 0.34)
            let contour = Gradient(stops: [
                .init(color: hasFarRim ? rim : .clear, location: 0),
                .init(color: rim, location: 0.22),
                .init(color: rim, location: 0.78),
                .init(color: .clear, location: 1)
            ])
            for (start, end) in [(leftTop, leftBottom), (rightTop, rightBottom)] {
                context.stroke(segment(from: start, to: end),
                               with: .linearGradient(contour, startPoint: topLight, endPoint: bottomLight),
                               style: StrokeStyle(lineWidth: 0.9, lineCap: .round))
            }
            if hasFarRim {
                let crown = Path { path in
                    path.move(to: CGPoint(x: leftTop.x, y: topY + 5))
                    path.addQuadCurve(to: CGPoint(x: leftTop.x + 7, y: topY), control: leftTop)
                    path.addLine(to: CGPoint(x: rightTop.x - 7, y: topY))
                    path.addQuadCurve(to: CGPoint(x: rightTop.x, y: topY + 5), control: rightTop)
                }
                context.stroke(crown, with: .color(rim), style: StrokeStyle(lineWidth: 0.9, lineCap: .round))
            }

            // Only the struck section gets a roller guide on the single-sided banks.
            let beds = [(-1.0, top.left, bottom.left), (1.0, top.right, bottom.right)]
            for (side, upper, lower) in beds where isDoubleSided || (side > 0) == selected.strikesRight {
                let topY = frame.minY + 6
                let bottomY = frame.maxY - 6
                if drawing.relief {
                    let bed = Path { path in
                        path.move(to: CGPoint(x: upper.x + side * 5, y: topY))
                        path.addLine(to: CGPoint(x: upper.x + side * 18, y: topY))
                        path.addLine(to: CGPoint(x: lower.x + side * 18, y: bottomY))
                        path.addLine(to: CGPoint(x: lower.x + side * 5, y: bottomY))
                        path.closeSubpath()
                    }
                    context.fill(bed, with: .linearGradient(
                        Gradient(stops: [
                            .init(color: .clear, location: 0),
                            .init(color: ink.opacity(0.09), location: 0.22),
                            .init(color: ink.opacity(0.055), location: 0.80),
                            .init(color: .clear, location: 1)
                        ]), startPoint: topLight, endPoint: bottomLight))
                }
                let edge = segment(from: CGPoint(x: upper.x + side * 18, y: topY),
                                   to: CGPoint(x: lower.x + side * 18, y: bottomY))
                context.stroke(edge,
                               with: .linearGradient(contour, startPoint: topLight, endPoint: bottomLight),
                               lineWidth: 0.72)
            }

            // The high semitone bank is short and sits near the far rim.
            let slatTop = rows.count == 3 ? top.saddle.y - 13 : frame.minY + 8
            let slatBottom = rows.count == 3 ? bottom.saddle.y + 12 : frame.maxY - 8
            let slat = Path { path in
                path.move(to: CGPoint(x: top.saddle.x - 2.5, y: slatTop))
                path.addLine(to: CGPoint(x: top.saddle.x + 2.5, y: slatTop))
                path.addLine(to: CGPoint(x: bottom.saddle.x + 2.5, y: slatBottom))
                path.addLine(to: CGPoint(x: bottom.saddle.x - 2.5, y: slatBottom))
                path.closeSubpath()
            }
            if drawing.relief {
                finish.raised(slat, in: context, height: 0.55, tint: bridgeTint)
            } else {
                context.stroke(slat, with: .color(ink.opacity(0.53)), lineWidth: 0.75)
            }

            for (row, course) in rows.enumerated() {
                let (left, saddle, right) = points(for: row)
                let roller = course.strikesRight ? right : left
                let playingSection = isDoubleSided ? segment(from: left, to: right) : segment(from: saddle, to: roller)
                let weight: CGFloat = course.bridge == 4 ? 1.10 : 0.85
                context.stroke(playingSection, with: .color(ink.opacity(drawing.relief ? 0.47 : 0.53)), lineWidth: weight)
                if !isDoubleSided {
                    let tail = course.strikesRight ? left : right
                    let continuation = segment(from: saddle, to: tail)
                    context.stroke(continuation, with: .linearGradient(
                        Gradient(colors: [ink.opacity(0.30), ink.opacity(0.07)]),
                        startPoint: saddle, endPoint: tail), lineWidth: 0.65)
                }

                let support = Path(roundedRect: CGRect(x: saddle.x - 4.0, y: saddle.y - 2.8, width: 8, height: 5.6),
                                   cornerRadius: 1.6)
                if drawing.relief {
                    finish.raised(support, in: context, height: 0.48, tint: saddleTint)
                    if darkRelief {
                        let contactHighlight = segment(
                            from: CGPoint(x: saddle.x - 2.4, y: saddle.y - 1.8),
                            to: CGPoint(x: saddle.x + 1.9, y: saddle.y - 1.8))
                        context.stroke(contactHighlight, with: .color(ink.opacity(0.29)),
                                       style: StrokeStyle(lineWidth: 0.65, lineCap: .round))
                    }
                } else {
                    context.fill(support, with: .color(surface))
                    context.stroke(support, with: .color(ink.opacity(0.43)), lineWidth: 0.74)
                }

                for contact in isDoubleSided ? [left, right] : [roller] {
                    let roller = Path(ellipseIn: CGRect(x: contact.x - rollerRadius, y: contact.y - rollerRadius,
                                                        width: rollerRadius * 2, height: rollerRadius * 2))
                    if drawing.relief {
                        finish.raised(roller, in: context, height: 0.33, tint: rollerTint)
                    } else {
                        context.fill(roller, with: .color(surface))
                        context.stroke(roller, with: .color(ink.opacity(0.50)), lineWidth: 0.7)
                    }
                }

                guard course.number == selected.number else { continue }
                let stop = selected.strikesRight ? right : left
                let start = CGPoint(x: saddle.x + (selected.strikesRight ? 4 : -4), y: saddle.y)
                let index = selected.wires.lowerBound
                let color = if drawing.auditioning == index {
                    drawing.palette.tunerReferenceInk
                } else {
                    drawing.completed.contains(index) ? drawing.confirmationColor : ink
                }
                context.stroke(segment(from: start, to: stop), with: .color(color),
                               style: StrokeStyle(lineWidth: 2.35, lineCap: .round))
                context.fill(Path(ellipseIn: CGRect(x: stop.x - 2, y: stop.y - 2, width: 4, height: 4)), with: .color(color))
            }
        }

        private func segment(from start: CGPoint, to end: CGPoint) -> Path {
            Path { path in
                path.move(to: start)
                path.addLine(to: end)
            }
        }
    }

    // Fig. 4, printed p. 22: https://cloud.hakka.gov.tw/Attachment/1/1122115534871.pdf
    // Helmholtz c¹ = MIDI 60. Each entry is a sounding position, so left and
    // right of the second bridge share a saddle but keep independent pitch targets.
    static let courses: [Course] = {
        let columns: [(bridge: Int, right: Bool, pitches: [Int], top: CGFloat, bottom: CGFloat)] = [
            (0, true,  [85, 87, 89], 39, 84),
            (1, false, [68, 70, 72, 74, 76, 78, 79, 81, 83, 84, 86, 88, 90], 36, 227),
            (1, true,  [61, 63, 65, 67, 69, 71, 73, 75, 77, 80, 82, 91, 93], 36, 227),
            (2, false, [56, 58, 60, 62, 64, 66, 68, 70, 72, 74, 76], 62, 229),
            (3, false, [49, 51, 53, 55, 57, 59, 61, 63, 65, 67], 73, 231),
            (4, false, [41, 43, 45, 47, 48, 50, 52, 54, 56, 58, 60], 75, 242)
        ]
        var result: [Course] = []
        for column in columns {
            for (i, pitch) in column.pitches.enumerated() {
                let slot = result.count
                let y = column.bottom - CGFloat(i) / CGFloat(column.pitches.count - 1) * (column.bottom - column.top)
                result.append(Course(bridge: column.bridge, number: i + 1, pitch: pitch,
                                     wires: slot..<(slot + 1), y: y, strikesRight: column.right))
            }
        }
        return result
    }()

    private struct BridgeRow {
        let upperX: CGFloat
        let lowerX: CGFloat

        func x(at y: CGFloat) -> CGFloat {
            upperX + (lowerX - upperX) * (y - 37) / 204
        }
    }

    private static let size = CGSize(width: 540, height: 284)
    // The left rows converge toward the near edge and the right rows fan out.
    private static let bridgeRows = [
        BridgeRow(upperX: 180, lowerX: 163), BridgeRow(upperX: 230, lowerX: 225),
        BridgeRow(upperX: 294, lowerX: 299), BridgeRow(upperX: 335, lowerX: 351),
        BridgeRow(upperX: 371, lowerX: 401)
    ]

    private static func endpoints(course: Course, wire: Int) -> (anchor: CGPoint, bridge: CGPoint, pin: CGPoint) {
        let offset = CGFloat(wire - course.wires.lowerBound)
        let y = course.y + (offset - CGFloat(course.wires.count - 1) / 2) * 0.98
        let left = 120 - (y - 9) * 0.304
        let right = 540 - left
        return (CGPoint(x: left, y: y),
                CGPoint(x: Self.bridgeRows[course.bridge].x(at: y), y: y),
                CGPoint(x: right, y: y))
    }

    private static func rollerInset(bridge: Int) -> CGFloat { 8 + CGFloat(bridge) * 4.5 }

    func frame(in bounds: CGRect) -> CGRect {
        if showsBridgeDetail {
            let height = bounds.height * 0.83
            return CGRect(x: bounds.minX, y: bounds.midY - height / 2 + 5, width: bounds.width, height: height)
        }
        let scale = min(bounds.width / Self.size.width, bounds.height / Self.size.height)
        let size = CGSize(width: Self.size.width * scale, height: Self.size.height * scale)
        return CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                      width: size.width, height: size.height)
    }

    private func transform(_ frame: CGRect) -> CGAffineTransform {
        CGAffineTransform(a: frame.width / Self.size.width, b: 0, c: 0, d: frame.height / Self.size.height,
                          tx: frame.minX, ty: frame.minY)
    }

    func draw(in context: GraphicsContext, frame: CGRect, surface: Color, drawing: TunerStringDrawing) {
        if let selectedCourse {
            let course = Self.courses[selectedCourse]
            BridgeDetail(frame: frame, course: course).draw(in: context, surface: surface, drawing: drawing)
            return
        }
        let ink = drawing.outline
        let transform = transform(frame)
        let outline = Path(tunerCommands: """
            M 116 7 C 98 9 77 10 61 16 Q 49 21 44 37
            L 8 233 C 4 257 16 270 36 271 L 504 271
            C 524 270 536 257 532 233 L 496 37 Q 491 21 479 16
            C 463 10 442 9 424 7 Q 421 7 419 12 L 121 12 Q 119 7 116 7 Z
            """).applying(transform)
        let finish = drawing.relief ? TunerArtworkRelief(palette: drawing.palette, darkWood: drawing.palette.dark, outlinesFittings: false) : nil
        if let finish {
            finish.raisedBody(outline, in: context, tint: drawing.completedBodyTint)
        } else {
            context.stroke(outline, with: .color(ink),
                           style: StrokeStyle(lineWidth: 1.30, lineCap: .round, lineJoin: .round))
        }
        // The hinged cheeks cover the hitch and tuning pins. The fittings visible
        // inboard of them are rollers, not exposed tuning keys along a seam.
        let leftCover = Path(tunerCommands: """
            M 116 7 C 98 9 77 10 61 16 Q 49 21 44 37 L 8 233
            C 4 257 16 270 36 271 L 116 7 Z
            """)
        let mirror = CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: Self.size.width, ty: 0)
        for cover in [leftCover, leftCover.applying(mirror)] {
            let shape = cover.applying(transform)
            if let finish {
                finish.raised(shape, in: context, height: 0.65, tint: drawing.completedBodyTint)
            } else {
                context.fill(shape, with: .color(ink.opacity(0.045)))
                context.stroke(shape, with: .color(ink), lineWidth: 0.9)
            }
        }
        // In plan the roller beds are narrow strips. A tonal difference keeps
        // them distinct from the five rows of raised bridge saddles.
        let bed = Path(tunerCommands: "M 121 12 L 157 12 L 79 269 L 41 269 Z")
        let middle = Path(tunerCommands: "M 253 13 L 268 13 L 269 269 L 251 269 Z")
        for strip in [bed, bed.applying(mirror), middle] {
            context.fill(strip.applying(transform), with: .color(ink.opacity(drawing.relief ? 0.10 : 0.055)))
        }
        for index in Self.bridgeRows.indices {
            let bridge = Self.bridgeRows[index]
            let courses = Self.courses.filter { $0.bridge == index }
            guard let upper = courses.map(\.y).min(), let lower = courses.map(\.y).max() else { continue }
            let top = upper - 6, bottom = lower + 6
            let slat = Path(tunerCommands: """
                M \(bridge.x(at: top) - 2.7) \(top)
                L \(bridge.x(at: bottom) - 2.7) \(bottom)
                Q \(bridge.x(at: bottom)) \(bottom + 3) \(bridge.x(at: bottom) + 2.7) \(bottom)
                L \(bridge.x(at: top) + 2.7) \(top)
                Q \(bridge.x(at: top)) \(top - 3) \(bridge.x(at: top) - 2.7) \(top) Z
                """)
            if let finish {
                finish.raised(slat.applying(transform), in: context, height: 0.45)
            } else {
                context.fill(slat.applying(transform), with: .color(ink.opacity(0.55)))
            }

        }

        // Each wire crosses the open spaces in the other bridges. Lay it over
        // the stems first, then put the bearing for its actual course on top.
        for course in Self.courses {
            for index in course.wires where !drawing.highlights(index) {
                drawWire(index, in: course, context: context, transform: transform, drawing: drawing)
            }
        }
        for course in Self.courses {
            let x = Self.bridgeRows[course.bridge].x(at: course.y)
            let height = CGFloat(course.wires.count - 1) * 0.98 + 2.4
            let saddle = Path(roundedRect: CGRect(x: x - 3.65, y: course.y - height / 2,
                                                  width: 7.3, height: height), cornerRadius: 1.4)
                .applying(transform)
            let confirmed = drawing.isConfirmed(course.wires)
            context.fill(saddle, with: .color(confirmed ? drawing.confirmationColor : surface))
            if let finish {
                finish.bevel(saddle, in: context, width: 0.6)
            } else {
                context.stroke(saddle, with: .color(ink.opacity(0.65)), lineWidth: 0.45)
            }
        }
        for course in Self.courses {
            for index in drawing.paintOrder(course.wires) where drawing.highlights(index) {
                drawWire(index, in: course, context: context, transform: transform, drawing: drawing)
            }
        }

    }

    private func drawWire(_ index: Int, in course: Course, context: GraphicsContext,
                          transform: CGAffineTransform, drawing: TunerStringDrawing) {
        let ends = Self.endpoints(course: course, wire: index)
        let highlighted = drawing.highlights(index)
        let color = drawing.color(for: index)
        let path = Path { path in
            path.move(to: ends.bridge)
            path.addLine(to: course.strikesRight ? ends.pin : ends.anchor)
        }
        let width = drawing.lineWidth(for: index, normal: course.bridge == 4 ? 0.34 : 0.24, focused: 1.35)
        context.stroke(path.applying(transform), with: .color(color.opacity(highlighted ? 1 : 0.33)),
                       lineWidth: width)
        // Offset the rollers within their beds. Keep contacts on the wire so a
        // confirmed course can be followed right up to the covered ends.
        let inset = Self.rollerInset(bridge: course.bridge)
        let rollerX = course.strikesRight ? ends.pin.x - inset : ends.anchor.x + inset
        let roller = CGPoint(x: rollerX, y: ends.bridge.y)
        if index == course.wires.lowerBound {
            let height = CGFloat(course.wires.count - 1) * 0.98 + 1.8
            let fitting = Path(roundedRect: CGRect(x: rollerX - 1.6, y: roller.y - 0.9,
                                                   width: 3.2, height: height), cornerRadius: 1)
            context.fill(fitting.applying(transform), with: .color(drawing.outline.opacity(0.58)))
        }
        drawing.drawContacts([roller, ends.bridge].map { $0.applying(transform) },
                             for: index, in: context, diameter: 1.9)
    }

    func string(at point: CGPoint, in frame: CGRect) -> Int? {
        if let selectedCourse {
            return BridgeDetail(frame: frame, course: Self.courses[selectedCourse]).position(at: point)
        }
        return nil
    }
}


struct TunerYangqinMap: View {
    let p: InstrumentPalette
    let selected: Int?
    let drawing: TunerStringDrawing
    let choose: (Int?) -> Void
    let options: () -> Void
    let close: () -> Void


    private var columns: [[Int]] {
        [(0, true), (1, false), (1, true), (2, false), (3, false), (4, false)].map { bridge, right in
            TunerYangqin.courses.indices.filter { TunerYangqin.courses[$0].bridge == bridge && TunerYangqin.courses[$0].strikesRight == right }
        }
    }

    private var headings: [String] {
        ["Ⅰ", "Ⅱ " + tunerText("Bridge left"), "Ⅱ " + tunerText("Bridge right"), "Ⅲ", "Ⅳ", "Ⅴ"]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(tunerText("Note map")).font(InstrumentType.value(24))
                Spacer()
                Button(action: close) { Image(systemName: "xmark").frame(width: 44, height: 44) }
                    .buttonStyle(HardwareButtonStyle(p: p)).accessibilityLabel(L10n.text("Close"))
                    .accessibilityIdentifier("tuner-close-options")
            }
            let columns = columns
            VStack(spacing: 0) {
                HStack(alignment: .bottom, spacing: 3) {
                    Color.clear.frame(width: 20, height: 1)
                    ForEach(headings, id: \.self) { name in
                        Text(verbatim: name).font(.caption.weight(.medium)).foregroundStyle(p.muted)
                            .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                    }
                }.padding(.bottom, 8)
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach((1...13).reversed(), id: \.self) { number in
                                Divider()
                                HStack(spacing: 3) {
                                    Text(String(number)).font(.caption.monospacedDigit()).foregroundStyle(p.muted)
                                        .frame(width: 20)
                                    ForEach(columns.indices, id: \.self) { bridge in
                                        if let index = columns[bridge].first(where: { TunerYangqin.courses[$0].number == number }) {
                                            cell(index)
                                        } else {
                                            Color.clear.frame(maxWidth: .infinity, minHeight: 44).accessibilityHidden(true)
                                        }
                                    }
                                }.id(number)
                            }
                        }
                    }.scrollBounceBehavior(.basedOnSize)
                    .onAppear {
                        if let selected { proxy.scrollTo(TunerYangqin.courses[selected].number, anchor: .center) }
                    }
                }
            }
            HStack {
                Button(tunerText("Auto")) { choose(nil) }
                    .accessibilityIdentifier("tuner-yangqin-auto")
                Spacer()
                Button(tunerText("Other note"), action: options)
            }
            .font(.subheadline).buttonStyle(.plain).frame(minHeight: 44)
        }
        .padding(20)
    }

    private func cell(_ index: Int) -> some View {
        let course = TunerYangqin.courses[index]
        let label = TunerPitch.label(course.pitch, flats: true)
        let done = drawing.isConfirmed(course.wires)
        return Button { choose(index) } label: {
            Text(label).font(InstrumentType.value(16))
                .foregroundStyle(done ? drawing.confirmationColor : p.ink)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 7).fill(p.ink.opacity(selected == index ? 0.13 : 0)))
            .modifier(YangqinCourseCheck(done: done, color: drawing.confirmationColor))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(course.name + ", " + label)
        .accessibilityValue(done ? tunerText("In tune") : "")
        .accessibilityAddTraits(index == selected ? .isSelected : [])
        .accessibilityIdentifier("tuner-yangqin-course-\(index)")
    }
}

struct YangqinCourseCheck: ViewModifier {
    let done: Bool
    let color: Color

    func body(content: Content) -> some View {
        content.overlay(alignment: .topTrailing) {
            if done {
                Image(systemName: "checkmark")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(color)
                    .padding(2)
                    .accessibilityHidden(true)
            }
        }
    }
}
