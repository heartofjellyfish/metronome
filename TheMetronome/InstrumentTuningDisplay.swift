import SwiftUI

struct InstrumentTuningDisplay<Console: View, Targets: View>: View {
    let profile: TunerProfile
    let p: InstrumentPalette
    let note: Int?
    let reading: TunerReading?
    let status: String
    let notation: TunerPitchNotation
    let strings: [Int]
    let drawing: TunerStringDrawing
    let targetHeight: CGFloat
    let yangqin: TunerYangqin?
    let chooseYangqinCourse: (Int?) -> Void
    let stringName: String?
    let select: (Int, TunerReferenceAction) -> Void
    let auditionNote: ((Int, TunerReferenceAction) -> Void)?
    let previewingNote: Bool
    let openOptions: () -> Void
    @ViewBuilder let console: () -> Console
    @ViewBuilder let targets: () -> Targets

    private var artworkScale: CGFloat {
        switch profile.instrumentName {
        case "Accordion", "Organ", "Steel pan", "Handpan", "Kalimba", "Voice": return 0.90
        default: return 1
        }
    }

    var body: some View {
        let height = 330 - targetHeight
        let scale = artworkScale
        let zither = TunerZither.forInstrument(profile.instrumentName, strings: strings)
        let showsSitar = profile.instrumentName == "Sitar" && (18...20).contains(strings.count)
        let diagram: (any TunerWireDiagram)? = if let zither {
            zither
        } else if let yangqin {
            yangqin
        } else if showsSitar {
            TunerSitar(stringCount: strings.count, horizontal: true)
        } else {
            nil
        }
        let singleRowZither = zither == .guqin
        let isKoto = zither?.isKoto == true
        let diagramWidth: CGFloat = isKoto ? 348 : 336
        let verticalOffset: CGFloat = isKoto ? 38 : singleRowZither ? (drawing.relief ? -70 : -22) : 0
        let targetLift: CGFloat = yangqin != nil ? 3 : isKoto ? 12 : singleRowZither ? (drawing.relief ? 66 : 38) : 0
        let showsConsole = drawing.relief
        let offset: CGFloat = showsConsole ? TunerConsoleMetrics.faceHeight - 637 : 0
        var bounds = CGRect(x: 180 - diagramWidth * scale / 2,
                            y: 310 + offset + height * (1 - scale) / 2 + verticalOffset,
                            width: diagramWidth * scale, height: height * scale)
        if yangqin != nil {
            // Anchor the soundboard to the console regardless of how many wires the course has.
            bounds.size.height = diagramWidth * 284 / 540
            bounds.origin.y = drawing.relief ? TunerConsoleMetrics.controlsY + 58 : 275
        }
        return InstrumentNeedleFace(p: p, note: note, reading: reading, status: status,
                             prefersFlats: strings.isEmpty || profile.prefersFlatStringNotes,
                             notation: notation, showsPitchCheck: strings.isEmpty && yangqin == nil,
                             stringName: stringName, showsStringStatus: drawing.active != nil,
                             readoutScale: showsConsole ? TunerConsoleMetrics.readoutScale : 1,
                             readoutY: showsConsole ? TunerConsoleMetrics.readoutY : 222,
                             showsTuningConsole: showsConsole, faceHeight: 637 + offset,
                             reliefStringStatus: showsConsole && yangqin != nil,
                             auditionNote: auditionNote, previewingNote: previewingNote) {
            if showsConsole { console().position(x: 180, y: TunerConsoleMetrics.controlsY) }
            if let diagram {
                if let yangqin {
                    yangqinDrawing(yangqin, in: bounds)
                } else {
                    wireDrawing(diagram, in: bounds)
                }
                if let bridge = yangqin?.selectedBridge, bridge == 2 {
                    HStack {
                        if drawing.relief {
                            Text(String(format: tunerText("Bridge %d"), bridge))
                                .font(.subheadline.weight(.semibold))
                        }
                        Spacer()
                        Button(tunerText("Full view")) { chooseYangqinCourse(nil) }
                            .font(.subheadline)
                            .foregroundStyle(p.muted)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                            .accessibilityIdentifier("tuner-yangqin-overview")
                    }
                    .buttonStyle(.plain)
                    .frame(width: 336)
                    .position(x: 180, y: bounds.minY - 3)
                }
            } else if let artwork = TunerVectorArtwork.load(profile.tuningArtworkName) {
                let frame = artwork.fitted(in: bounds)
                Button(action: openOptions) {
                    Canvas { context, size in
                        let local = CGRect(origin: .zero, size: size)
                        artwork.draw(in: context, frame: artwork.fitted(in: local), ink: drawing.outline)
                    }
                    .frame(width: max(44, frame.width), height: frame.height)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHidden(true)
                .position(x: frame.midX, y: frame.midY)
            }
            if targetHeight > 0 {
                targets()
                    .frame(width: 340)
                    .position(x: 180, y: 637 + offset - targetHeight / 2 - targetLift)
            }
        }
    }

    private func yangqinDrawing(_ diagram: TunerYangqin, in bounds: CGRect) -> some View {
        let frame = diagram.frame(in: bounds)
        let local = CGRect(origin: .zero, size: frame.size)
        return Canvas { context, _ in
            diagram.draw(in: context, frame: local, surface: p.tunerDrawingSurface, drawing: drawing)
        }
        .frame(width: frame.width, height: frame.height)
        .contentShape(Rectangle())
        .modifier(TunerReferenceGesture { action, point in
            if diagram.selectedCourse == nil {
                if action == .tap { openOptions() }
            } else if let index = diagram.string(at: point, in: local) {
                if action == .tap {
                    chooseYangqinCourse(index)
                } else {
                    select(index, action)
                }
            }
        })
        .accessibilityHidden(true)
        .position(x: frame.midX, y: frame.midY)
    }
    private func wireDrawing(_ diagram: any TunerWireDiagram, in bounds: CGRect) -> some View {
        let frame = diagram.frame(in: bounds)
        let local = CGRect(origin: .zero, size: frame.size)
        return Canvas { context, _ in
            diagram.draw(in: context, frame: local, surface: p.tunerDrawingSurface, drawing: drawing)
        }
        .frame(width: frame.width, height: frame.height)
        .contentShape(Rectangle())
        .modifier(TunerReferenceGesture { action, point in
            if let index = diagram.string(at: point, in: local) { select(index, action) }
        })
        .accessibilityHidden(true)
        .position(x: frame.midX, y: frame.midY)
    }
}
