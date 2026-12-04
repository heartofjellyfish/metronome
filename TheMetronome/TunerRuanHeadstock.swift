import SwiftUI

enum TunerRuanHeadstock: String, TunerHeadstockDrawing {
    case alto = "Zhongruan", bass = "Daruan", small = "Xiaoruan", soprano = "Gaoyinruan", contrabass = "Diyinruan"

    // Modern four-string ruan, in the Chinese orchestral tuning used by each size.
    // Order is the front view at the nut, from string 4 (thickest) to string 1.
    static let profiles: [TunerProfile] = [
        .init("Zhongruan", TunerProfile.chineseFamily, [43, 50, 55, 62]),
        .init("Daruan", TunerProfile.chineseFamily, [38, 45, 50, 57]),
        .init("Xiaoruan", TunerProfile.chineseFamily, [50, 57, 62, 69]),
        .init("Gaoyinruan", TunerProfile.chineseFamily, [55, 62, 67, 74]),
        .init("Diyinruan", TunerProfile.chineseFamily, [31, 38, 43, 50]),
    ]

    static func forInstrument(_ id: String, stringCount: Int = 4) -> Self? {
        guard stringCount == 4 else { return nil }
        return Self(rawValue: id)
    }

    private struct Peg {
        let post: CGPoint
        let nutX: CGFloat
        let side: CGFloat

        var key: CGPoint { CGPoint(x: 538 + side * 361, y: post.y) }
        var left: Bool { side < 0 }
    }

    // Front-view 2+2. Each string disappears behind its plain cap.
    private static let pegs: [Peg] = [
        .init(post: CGPoint(x: 468, y: 741), nutX: 460, side: -1),
        .init(post: CGPoint(x: 496, y: 542), nutX: 510, side: -1),
        .init(post: CGPoint(x: 583, y: 621), nutX: 566, side: 1),
        .init(post: CGPoint(x: 618, y: 849), nutX: 610, side: 1),
    ]

    // Keep the head and first fret in the same frame; the smaller models have a slimmer pegbox.
    private var transform: CGAffineTransform {
        let width: CGFloat = switch self { case .small: 0.204; case .soprano: 0.216; default: 0.238 }
        return CGAffineTransform(a: width, b: 0, c: 0, d: 0.259, tx: 180 - 538 * width, ty: -24)
    }
    private static let nutY: CGFloat = 1011
    private static let endY: CGFloat = 1280
    private static let postRadius: CGFloat = 20

    private static let neck = Path(tunerCommands: """
        M 418 478 L 399 973 Q 397 995 405 1011 L 405 1036
        C 423 1057 438 1091 438 1124 L 438 1280 L 638 1280 L 638 1124
        C 638 1094 653 1059 671 1036 L 671 1011 Q 680 994 676 971 L 650 478 L 418 478 Z
        """)
    private static let ruyi = Path(tunerCommands: """
        M 538 123 C 563 123 566 148 615 152 Q 653 153 668 181
        C 679 205 711 197 715 230 C 721 254 706 286 707 311
        C 706 350 733 386 717 414 C 711 430 690 431 682 450
        Q 673 477 647 478 C 609 480 573 488 548 513 Q 538 523 528 513
        C 503 488 467 480 429 478 Q 403 477 394 450
        C 386 431 365 430 359 414 C 343 386 370 350 369 311
        C 370 286 355 254 361 230 C 365 197 397 205 408 181
        Q 423 153 461 152 C 510 148 513 123 538 123 Z
        """)
    private var crown: Path {
        switch self {
        case .alto: return Self.ruyi
        case .bass:
            // Broad upper horns and stepped cheeks on the shield-shaped head.
            return Path(tunerCommands: """
                M 538 153 Q 475 179 411 142 Q 397 136 398 154
                L 405 316 Q 409 369 392 405 Q 389 418 406 424
                Q 452 434 462 466 Q 505 462 538 508 Q 571 462 614 466
                Q 624 434 670 424 Q 687 418 684 405 Q 667 369 671 316
                L 678 154 Q 679 136 665 142 Q 601 179 538 153 Z
                """)
        case .small, .soprano:
            // The rounded carving sits on a short backing with two exposed shoulders.
            return self == .small ? Self.smallCrown : Self.sopranoCrown
        case .contrabass:
            return Path(tunerCommands: """
                M 399 149 Q 535 163 677 149 L 667 408 Q 665 437 640 453
                L 610 480 Q 538 489 466 480 L 436 453 Q 411 437 409 408 Z
                """)
        }
    }

    private static let crownBacking = Path(tunerCommands: "M 390 291 L 403 161 Q 537 132 673 161 L 686 291 L 657 475 L 419 475 Z")
    private static let smallCrown = crownBacking.union(Self.small.roundFace)
    private static let sopranoCrown = crownBacking.union(Self.soprano.roundFace)

    private var roundFace: Path {
        let rect = self == .small ? CGRect(x: 370, y: 185, width: 336, height: 305)
                                  : CGRect(x: 354, y: 160, width: 368, height: 327)
        return Path(ellipseIn: rect)
    }

    private static let nut = Path(tunerCommands: """
        M 405 1011 Q 398 1011 398 1018 L 398 1029 Q 398 1036 405 1036
        L 671 1036 Q 678 1036 678 1029 L 678 1018 Q 678 1011 671 1011 Z
        """)
    private static let handle = Path(tunerCommands: """
        M 117 -19 C 207 -24 331 -61 431 -54 C 473 -51 483 -30 483 0
        C 483 30 473 51 431 54 C 331 61 207 24 117 19
        Q 106 19 106 10 L 106 -10 Q 106 -19 117 -19 Z
        """)
    private static let collar = Path(tunerCommands: "M 140 -20 Q 148 -18 148 -11 L 148 11 Q 148 18 140 20")

    var isHeadless: Bool { false }
    var stringHitHeight: CGFloat { 44 }

    var positions: [TunerHeadstock.StringPosition] {
        Self.pegs.map { peg in
            let key = peg.key.applying(transform)
            return .init(post: peg.post.applying(transform), key: key,
                         nutX: CGPoint(x: peg.nutX, y: 0).applying(transform).x,
                         label: CGPoint(x: peg.left ? 35 : 325, y: key.y), left: peg.left)
        }
    }

    func draw(in context: GraphicsContext, surface: Color, drawing: TunerStringDrawing) {
        render(in: context, transform: transform, ink: drawing.outline,
               picker: false, drawing: drawing)
    }

    func pickerIcon(_ p: InstrumentPalette, selected: Bool) -> some View {
        Canvas { context, size in
            let scale = size.height / 1250
            let transform = CGAffineTransform(a: scale, b: 0, c: 0, d: scale,
                                              tx: size.width / 2 - 538 * scale, ty: -79 * scale)
            render(in: context, transform: transform, ink: selected ? Color(hex: 0xF5F0E2) : p.ink, picker: true)
        }
        .frame(width: 35, height: 32)
    }

    var referenceWires: [Path] { Self.pegs.map { Self.stringPath(for: $0).applying(transform) } }

    private static func stringPath(for peg: Peg) -> Path {
        Path { path in
            path.move(to: CGPoint(x: peg.nutX, y: endY))
            path.addLine(to: CGPoint(x: peg.nutX, y: nutY))
            let dx = peg.nutX - peg.post.x, dy = nutY - peg.post.y
            let scale = postRadius / hypot(dx, dy)
            path.addLine(to: CGPoint(x: peg.post.x + dx * scale, y: peg.post.y + dy * scale))
        }
    }

    private func render(in context: GraphicsContext, transform: CGAffineTransform, ink: Color,
                        picker: Bool, drawing: TunerStringDrawing? = nil) {
        func stroke(_ path: Path, color: Color, width: CGFloat, in canvas: GraphicsContext? = nil) {
            (canvas ?? context).stroke(path.applying(transform), with: .color(color),
                           style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        }

        let width: CGFloat = picker ? 0.78 : 1.32
        let finish = drawing.flatMap { $0.relief ? TunerArtworkRelief(palette: $0.palette, darkWood: $0.palette.dark, outlinesFittings: false) : nil }
        let neck = Self.neck.applying(transform)
        let crest = crown.applying(transform)
        if let finish {
            finish.raisedBody(neck, in: context, tint: drawing?.completedBodyTint)
            finish.raisedBody(crest, in: context, tint: drawing?.completedBodyTint)
        }
        if finish == nil {
            var below = context
            below.clip(to: crest, options: .inverse)
            stroke(Self.neck, color: ink, width: width, in: below)
            stroke(crown, color: ink, width: width)
        }
        if !picker {
            if self == .small || self == .soprano {
                let inset = roundFace
                finish?.raised(inset.applying(transform), in: context, height: 0.36, tint: drawing?.completedBodyTint)
                if finish == nil { stroke(inset, color: ink.opacity(0.75), width: 0.88) }
            }
            let nut = Self.nut.applying(transform)
            finish?.raisedNut(nut, in: context)
            if finish == nil { stroke(Self.nut, color: ink, width: 0.95) }
            // The visible fret has a top surface and a body-facing lip, behind the four strings.
            let fret = Path(roundedRect: CGRect(x: 438, y: 1177, width: 200, height: 14), cornerRadius: 2)
            finish?.raisedNut(fret.applying(transform), in: context)
            if finish == nil { stroke(fret, color: ink.opacity(0.78), width: 0.82) }
        }

        var outside = context
        outside.clip(to: neck, options: .inverse)
        outside.clip(to: crest, options: .inverse)
        for (index, peg) in Self.pegs.enumerated() {
            let color = drawing?.color(for: index) ?? ink
            let placement = CGAffineTransform(a: peg.side, b: 0, c: 0, d: 1, tx: 538, ty: peg.post.y)
            let grip = Self.handle.applying(placement)
            finish?.raised(grip.applying(transform), in: outside, height: 0.74, tint: drawing?.fittingTint(for: index))
            if finish == nil { stroke(grip, color: color, width: width, in: outside) }
            guard let drawing else { continue }
            stroke(Self.collar.applying(placement), color: finish?.edge ?? color, width: 0.7, in: outside)
            let cap = Path(ellipseIn: CGRect(x: peg.post.x - Self.postRadius, y: peg.post.y - Self.postRadius,
                                             width: Self.postRadius * 2, height: Self.postRadius * 2))
            finish?.raised(cap.applying(transform), in: context, height: 0.42, tint: drawing.fittingTint(for: index))
            if finish == nil { stroke(cap, color: color, width: 1.08) }
            let normal = 1.10 - 0.10 * CGFloat(index)
            stroke(Self.stringPath(for: peg), color: drawing.stringColor(for: index),
                   width: drawing.lineWidth(for: index, normal: normal, focused: 1.65))
            let bearing = CGPoint(x: peg.nutX, y: Self.nutY).applying(transform)
            drawing.drawContacts([bearing], for: index, in: context, diameter: 1.9)
        }
    }
}
