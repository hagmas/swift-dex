import CoreGraphics
import Foundation
import SwiftDex
import SwiftUI

extension Recorder {
    /// Writes `slides`, numbered from 1, to a PDF at `url`, each page as
    /// ``ExportSettings/pdfPages`` says; how many pages it has.
    ///
    /// Pages are drawn rather than captured: `ImageRenderer` hands the slide
    /// to the PDF as shapes and words, so it stays sharp however far it is
    /// zoomed and its words can be selected and searched. Each page is the
    /// slide as it rests at a click, its click counts as the presentation in
    /// the window registered them, so a `Bullets` goes item by item. Views
    /// that cannot be drawn off screen, such as video, stand in as they do in
    /// thumbnails. A page is the size of the deck's slides, in points.
    func writePDF(of slides: [Int], to url: URL) async throws -> Int {
        var box = CGRect(origin: .zero, size: D.deckStyle.slideSize)
        guard let pdf = CGContext(url as CFURL, mediaBox: &box, nil) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: "Could not write \(url.path)"])
        }
        var pages = 0
        for slide in slides {
            report(.doing("Drawing slide \(slide)"))
            go(to: slide - 1)
            // Long enough for the slide to be drawn in the window, which is
            // when it registers how many clicks it takes.
            try await Task.sleep(for: .seconds(0.3))

            switch settings.pdfPages {
            case .last:
                while controller.currentClick < controller.totalClicks {
                    controller.forward()
                    try await Task.sleep(for: .milliseconds(50))
                }
                draw(on: pdf)
                pages += 1
            case .clicks:
                draw(on: pdf)
                pages += 1
                while controller.currentClick < controller.totalClicks {
                    controller.forward()
                    try await Task.sleep(for: .milliseconds(50))
                    draw(on: pdf)
                    pages += 1
                }
            }
        }
        pdf.closePDF()
        return pages
    }

    /// Draws the slide as it stands to a new page of `pdf`.
    private func draw(on pdf: CGContext) {
        let renderer = ImageRenderer(content: SlideSnapshot(controller: controller))
        renderer.render { _, draw in
            pdf.beginPDFPage(nil)
            draw(pdf)
            pdf.endPDFPage()
        }
    }
}
