import AppKit
import SwiftDex

/// What the exporter's window is set to, and how exporting it goes: shared
/// by the window and the one that records.
@Observable
@MainActor
final class ExportModel<D: Deck> {
    let deck: D

    /// The settings, but for the slides, which come from ``selection``.
    var settings: ExportSettings

    /// Whether slides in a row are recorded to one movie or gif, transitions
    /// and all, rather than each to its own.
    var joinsRuns: Bool

    /// The slides chosen for each format, numbered from 1; a format not here
    /// has the slides it starts with.
    private var chosen: [ExportSettings.Format: Set<Int>] = [:]

    /// The deck as the window shows it, to look through and to draw PDFs from.
    ///
    /// Made once it is first shown: a deck exported from the command line has
    /// no use for it.
    var preview: DeckController<D> {
        if let madePreview {
            return madePreview
        }
        let made = DeckController(deck: deck)
        madePreview = made
        return made
    }

    @ObservationIgnored private var madePreview: DeckController<D>?

    /// Whether an export is under way.
    private(set) var isExporting = false

    /// The movies or gifs for the recording window to record, while it is
    /// to record them.
    private(set) var recording: ExportSettings?

    /// Counts recordings, so that each is a recording window of its own.
    private(set) var recordings = 0

    /// What is being done, or what was done last.
    private(set) var status = ""

    /// What stopped the last export.
    private(set) var failure: String?

    /// The files the last export wrote.
    private(set) var written: [Written] = []

    struct Written: Identifiable {
        let url: URL
        let details: String

        var id: URL { url }
    }

    /// A model starting from `settings`, as the app was launched with.
    init(deck: D, settings: ExportSettings) {
        self.deck = deck
        self.settings = settings
        joinsRuns = settings.runs.contains { $0.count > 1 }
        if !settings.runs.isEmpty {
            chosen[settings.format] = Set(settings.runs.joined())
        }
    }

    var slideCount: Int {
        preview.slideCount
    }

    /// The slides chosen for the format chosen, numbered from 1.
    ///
    /// A PDF starts with every slide, movies and gifs with none: each is a
    /// file of its own and takes a while to record, so they are chosen.
    var selection: Set<Int> {
        get {
            chosen[settings.format] ?? (settings.format == .pdf ? Set(1...slideCount) : [])
        }
        set {
            chosen[settings.format] = newValue
        }
    }

    /// The settings an export would be run with.
    var job: ExportSettings {
        var job = settings
        job.asksToExport = true
        if settings.format == .pdf {
            // Every slide is what a PDF holds when none are given.
            job.runs = selection.count == slideCount ? [] : ExportSettings.runs(of: selection, joined: true)
        }
        else {
            job.runs = ExportSettings.runs(of: selection, joined: joinsRuns)
        }
        return job
    }

    /// Why nothing can be exported now, if it cannot.
    var hindrance: String? {
        if selection.isEmpty {
            return "Choose the slides to export"
        }
        if settings.format == .gif && Gifski.executable == nil {
            return "Gifs are made with gifski, which is not installed: \(Gifski.installation)"
        }
        return nil
    }

    /// Exports ``job``: a PDF drawn from ``preview``, or movies and gifs
    /// recorded in a window of their own, which `openRecording` opens.
    func export(openRecording: () -> Void) {
        guard !isExporting, hindrance == nil else {
            return
        }
        let job = self.job
        isExporting = true
        failure = nil
        written = []
        status = ""
        if job.format == .pdf {
            Task {
                // The task holds the model until the PDF is drawn; nothing
                // holds the task.
                let recorder = Recorder(controller: preview, slide: nil, settings: job) {
                    self.take($0)
                }
                finish(await recorder.run())
            }
        }
        else {
            recordings += 1
            recording = job
            openRecording()
        }
    }

    /// Takes what a recorder reports.
    func take(_ report: ExportReport) {
        switch report {
        case .doing(let what):
            status = what
        case .wrote(let url, let details):
            written.append(Written(url: url, details: details))
        case .failed(let message):
            failure = message
        }
    }

    /// Ends the export under way.
    func finish(_ succeeded: Bool) {
        isExporting = false
        recording = nil
        status =
            succeeded
            ? "Wrote \(written.count == 1 ? "1 file" : "\(written.count) files")" : ""
    }
}
