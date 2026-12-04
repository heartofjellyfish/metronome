import SwiftUI
import UIKit

/// Keep each request in the queue through dismissal. A second delivery of the
/// same URL during its review belongs to that review; reopening it later is valid.
@MainActor
final class SongFileRequestQueue {
    private struct Request {
        let source: URL?
        let perform: @MainActor () async -> Void
    }
    private var requests: [Request] = []

    func enqueue(source: URL? = nil, perform: @escaping @MainActor () async -> Void) {
        let source = source?.standardizedFileURL
        if let source, requests.contains(where: { $0.source == source }) { return }
        requests.append(Request(source: source, perform: perform))
        if requests.count == 1 {
            Task {
                while let request = requests.first {
                    await request.perform()
                    requests.removeFirst()
                }
            }
        }
    }
}

@MainActor
final class SongFilePresenter: NSObject, ObservableObject, UIAdaptivePresentationControllerDelegate {
    private let requests = SongFileRequestQueue()
    private weak var window: UIWindow?
    private weak var presented: UIViewController?
    private var lastSharedFile: (url: URL, song: SongShareFile)?
    private var windowReady: CheckedContinuation<Void, Never>?
    private var dismissal: CheckedContinuation<Void, Never>?

    func attach(_ window: UIWindow?) {
        self.window = window
        if window != nil {
            windowReady?.resume()
            windowReady = nil
        }
    }

    func share(_ song: SavedPreset) {
        requests.enqueue {
            do {
                let export = SongShareFile(song)
                let file = try await Task.detached(priority: .userInitiated) {
                    try export.temporaryFile()
                }.value
                self.lastSharedFile = (file, export)
                defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
                let activity = UIActivityViewController(activityItems: [file], applicationActivities: nil)
                activity.completionWithItemsHandler = { [weak activity] _, _, _, _ in
                    self.finished(activity)
                }
                await self.present(activity)
            } catch {
                await self.showError("Couldn’t share song")
            }
        }
    }

    func review(_ url: URL, in model: MetronomeModel) {
        // The system can return our own URL after the activity has finished and
        // removed its file. Keep the most recent export available for that handoff.
        let shared = lastSharedFile.flatMap { $0.url.standardizedFileURL == url.standardizedFileURL ? $0.song : nil }
        if let activity = presented as? UIActivityViewController, activity.presentedViewController == nil,
           lastSharedFile?.url.lastPathComponent == url.lastPathComponent {
            if activity.presentingViewController == nil {
                finished(activity)
            } else if !activity.isBeingDismissed {
                activity.dismiss(animated: true) { self.finished(activity) }
            } else if let transition = activity.transitionCoordinator {
                transition.animate(alongsideTransition: nil) { context in
                    if !context.isCancelled { self.finished(activity) }
                }
            }
        }
        requests.enqueue(source: url) {
            do {
                let song: SongShareFile
                if let shared { song = shared }
                else {
                    song = try await Task.detached(priority: .userInitiated) {
                        try SongShareFile.read(from: url)
                    }.value
                }
                let review = UIHostingController(rootView: SongImportReview(song: song, model: model, close: self.closeReview))
                review.modalPresentationStyle = .formSheet
                review.overrideUserInterfaceStyle = model.dark ? .dark : .light
                if let sheet = review.sheetPresentationController {
                    sheet.detents = [.large()]
                    sheet.prefersGrabberVisible = true
                }
                await self.present(review)
            } catch {
                await self.showError("Couldn’t open song file")
            }
        }
    }

    func review(_ result: Result<URL, Error>, in model: MetronomeModel) {
        switch result {
        case .success(let url):
            review(url, in: model)
        case .failure(let error):
            let error = error as NSError
            if error.domain == NSCocoaErrorDomain && error.code == NSUserCancelledError { return }
            requests.enqueue { await self.showError("Couldn’t open song file") }
        }
    }

    private func showError(_ title: String) async {
        let alert = UIAlertController(title: L10n.text(title), message: nil, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L10n.text("OK"), style: .default) { [weak alert] _ in
            self.finished(alert)
        })
        await present(alert)
    }

    private func closeReview() {
        guard let presented, !presented.isBeingDismissed else { return }
        presented.dismiss(animated: true) { self.finished(presented) }
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        finished(presentationController.presentedViewController)
    }

    private func finished(_ controller: UIViewController?) {
        guard let controller, controller === presented, let dismissal else { return }
        self.dismissal = nil
        dismissal.resume()
    }

    private func presentationHost() -> UIViewController? {
        guard let window, presented?.presentingViewController == nil, var host = window.rootViewController else { return nil }
        if let scene = window.windowScene, scene.activationState != .foregroundActive { return nil }
        while true {
            guard !host.isBeingDismissed, !host.isBeingPresented, host.transitionCoordinator == nil else { return nil }
            guard let next = host.presentedViewController else { break }
            host = next
        }
        guard host.viewIfLoaded?.window != nil, !(host is UIDocumentPickerViewController) else { return nil }
        return host
    }

    private func waitForHost() async -> UIViewController {
        while true {
            if let host = presentationHost() { return host }
            if window == nil {
                await withCheckedContinuation { windowReady = $0 }
            } else {
                // File providers and SwiftUI sheets can still be completing their transition.
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    private func present(_ controller: UIViewController) async {
        let host = await waitForHost()
        if let popover = controller.popoverPresentationController {
            popover.sourceView = host.view
            popover.sourceRect = CGRect(x: host.view.bounds.midX, y: host.view.bounds.midY, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        await withCheckedContinuation { continuation in
            dismissal = continuation
            presented = controller
            host.present(controller, animated: true)
            controller.presentationController?.delegate = self
        }
    }
}

struct SongFileAnchor: UIViewControllerRepresentable {
    let presenter: SongFilePresenter

    func makeUIViewController(context: Context) -> AnchorController {
        AnchorController(presenter: presenter)
    }

    func updateUIViewController(_ controller: AnchorController, context: Context) {}

    final class AnchorController: UIViewController {
        private weak var presenter: SongFilePresenter?

        init(presenter: SongFilePresenter) {
            self.presenter = presenter
            super.init(nibName: nil, bundle: nil)
        }

        required init?(coder: NSCoder) { nil }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            presenter?.attach(view.window)
        }
    }
}

private struct SongImportReview: View {
    let song: SongShareFile
    @ObservedObject var model: MetronomeModel
    let close: () -> Void
    @AppStorage(ControlSkin.preference) private var skin = ControlSkin.sculpted
    @State private var savedName: String?
    private var importName: String { savedName ?? model.availableSongName(song.name) }
    private var p: InstrumentPalette { InstrumentPalette(dark: model.dark) }

    private var display = ChartDisplayPreferences()
    @State private var previewShapes: Bool?

    var body: some View {
        let chart = display.resolved(song.chart ?? SongChart())
        let rhythm = song.rhythm.performanceCopy
        VStack(spacing: 8) {
            SheetActionHeader(title: L10n.text(savedName == nil ? "Import song" : "Added to song library"),
                              titleID: savedName == nil ? "sheet-page-title" : "import-song-saved") {
                if savedName == nil {
                    Button(action: close) { ActionIconLabel.cancel }
                        .buttonStyle(HardwareButtonStyle(p: p))
                        .accessibilityIdentifier("import-song-cancel")
                }
            } trailing: {
                if savedName != nil {
                    Button(action: close) { ActionIconLabel.done }
                        .buttonStyle(HardwareButtonStyle(p: p))
                        .accessibilityIdentifier("import-song-done")
                } else {
                    Button(action: importSong) {
                        ActionIconLabel(title: "Import song", symbol: "checkmark")
                    }.buttonStyle(HardwareButtonStyle(p: p, charcoal: true))
                        .accessibilityIdentifier("import-song-confirm")
                }
            }.padding(.horizontal, 4)
            SongChartSheet(title: importName, bpm: rhythm.bpm, beats: rhythm.beats, denominator: rhythm.denominator,
                           chart: chart, letters: previewShapes != nil || chart.prefersChordNames == true,
                           showsShapes: previewShapes ?? (chart.capoFret > 0 && chart.prefersCapoShapes != false),
                           editing: false, sectionID: nil, selectedChord: nil, selectSection: { _ in },
                           selectChord: { _, _ in }, setKey: {}, setLocalKey: { _ in }, setShapes: { previewShapes = $0 },
                           addSection: {}, repeatRow: { _, _ in }, titleIdentifier: "import-song-title",
                           notes: song.notes, dark: p.dark, display: display)
                .foregroundStyle(SongPaper.ink(p.dark))
                .chartPaperSurface(p, skin: skin)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .padding(.horizontal, 14).padding(.top, 18).padding(.bottom, 8)
        .foregroundStyle(p.ink)
        .background { InstrumentBody(p: p).ignoresSafeArea() }
        .environment(\.controlSkin, skin)
    }

    private func importSong() {
        guard savedName == nil else { return }
        let name = importName
        if model.createLibrarySong(name, rhythm: song.rhythm, notes: song.notes, chart: song.chart) != nil {
            savedName = name
        }
    }
}
