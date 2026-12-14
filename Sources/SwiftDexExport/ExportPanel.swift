import AppKit
import SwiftDex
import SwiftUI

/// The exporter's window, opened without arguments: the slides to choose
/// from, the one chosen to look at, the settings for the format, and the
/// arguments that would do the same from a script.
struct ExportPanel<D: Deck>: View {
    @Bindable var model: ExportModel<D>

    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                SlideChooser(model: model)
                    .frame(width: 230)
                Divider()
                SlidePreview(controller: model.preview)
                Divider()
                ExportForm(model: model)
                    .frame(width: 300)
            }
            .disabled(model.isExporting)
            Divider()
            bar
        }
        .frame(minWidth: 1100, minHeight: 620)
    }

    /// The arguments, and exporting.
    private var bar: some View {
        HStack(spacing: 12) {
            Text(model.job.commandLine)
                .font(.system(.callout, design: .monospaced))
                .textSelection(.enabled)
                .lineLimit(1)
                .truncationMode(.middle)
                .help("The arguments that export the same from a script")
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(model.job.commandLine, forType: .string)
            } label: {
                Image(systemName: "doc.on.doc")
            }
            .buttonStyle(.borderless)
            .help("Copy the arguments")
            Spacer(minLength: 12)
            if model.isExporting {
                ProgressView()
                    .controlSize(.small)
            }
            Group {
                if let failure = model.failure {
                    Text(failure)
                        .foregroundStyle(.red)
                }
                else if let hindrance = model.hindrance, !model.isExporting {
                    Text(hindrance)
                        .foregroundStyle(.secondary)
                }
                else {
                    Text(model.status)
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            .truncationMode(.tail)
            Button("Export") {
                model.export {
                    openWindow(id: DeckExporter<D>.recordingID)
                }
            }
            .keyboardShortcut(.defaultAction)
            .disabled(model.isExporting || model.hindrance != nil)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

/// The format, and the slides chosen for it.
private struct SlideChooser<D: Deck>: View {
    @Bindable var model: ExportModel<D>

    var body: some View {
        VStack(spacing: 0) {
            header
            List(0..<model.slideCount, id: \.self, selection: shown) { index in
                row(index)
            }
            .listStyle(.sidebar)
        }
    }

    /// The format, and how many slides are chosen for it, set out as the
    /// settings beside the preview are.
    private var header: some View {
        Form {
            Section("Output Format") {
                Picker("Format", selection: $model.settings.format) {
                    Text("Movie (mov)").tag(ExportSettings.Format.mov)
                    Text("Gif").tag(ExportSettings.Format.gif)
                    Text("PDF").tag(ExportSettings.Format.pdf)
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }
            Section("Slides") {
                LabeledContent("\(model.selection.count) of \(model.slideCount)") {
                    HStack {
                        Button("All") {
                            model.selection = Set(1...model.slideCount)
                        }
                        Button("None") {
                            model.selection = []
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// The slide the preview shows.
    private var shown: Binding<Int?> {
        Binding(
            get: { model.preview.slideNumber },
            set: { index in
                // Clicking the selected row again leaves the slide as it is.
                if let index, index != model.preview.slideNumber {
                    model.preview.randomAccess(slideNumber: index)
                }
            }
        )
    }

    private func row(_ index: Int) -> some View {
        let number = index + 1
        let isChosen = Binding(
            get: { model.selection.contains(number) },
            set: { chosen in
                if chosen {
                    model.selection.insert(number)
                }
                else {
                    model.selection.remove(number)
                }
            }
        )
        return HStack(spacing: 6) {
            Toggle(isOn: isChosen) {
                EmptyView()
            }
            .labelsHidden()
            Text("\(number)")
                .font(.system(.callout, design: .monospaced))
                .frame(width: 22, alignment: .trailing)
            Group {
                if let thumbnail = model.preview.thumbnails[index] {
                    Image(nsImage: thumbnail)
                        .resizable()
                }
                else {
                    Color.gray
                }
            }
            .aspectRatio(D.deckStyle.slideSize, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 3))
        }
        .padding(.vertical, 2)
    }
}

/// The slide chosen, played as in a talk, to step through its clicks: with
/// the buttons below it, a click on its right or left half, or the arrows.
///
/// The arrows are read with `onKeyPress`, so they reach the preview only while
/// the focus is in it: a setting being typed in, beside it, keeps them. Within
/// it they are left to anything typed in that a slide holds, as a talk leaves
/// them.
private struct SlidePreview<D: Deck>: View {
    let controller: DeckController<D>

    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(spacing: 12) {
            DeckView(controller: controller)
                .halfTap {
                    isFocused = true
                    controller.backward()
                } onRight: {
                    isFocused = true
                    controller.forward()
                }
                .aspectRatio(D.deckStyle.slideSize, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .shadow(radius: 2)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack(spacing: 16) {
                Button {
                    controller.backward()
                } label: {
                    Image(systemName: "chevron.left")
                }
                .help("A click back")
                Text("Slide \(controller.slideNumber + 1), click \(controller.currentClick) of \(controller.totalClicks)")
                    .monospacedDigit()
                    .frame(minWidth: 180)
                Button {
                    controller.forward()
                } label: {
                    Image(systemName: "chevron.right")
                }
                .help("A click on")
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background.secondary)
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onAppear {
            isFocused = true
        }
        .onKeyPress(keys: [.leftArrow, .rightArrow], phases: [.down, .repeat]) { press in
            guard press.modifiers.isDisjoint(with: [.command, .option, .control, .shift]),
                !(NSApp.keyWindow?.firstResponder is NSTextInputClient)
            else {
                return .ignored
            }
            if press.key == .rightArrow {
                controller.forward()
            }
            else {
                controller.backward()
            }
            return .handled
        }
    }
}

/// The settings that matter to the format chosen, where files go, and the
/// files written.
private struct ExportForm<D: Deck>: View {
    @Bindable var model: ExportModel<D>

    var body: some View {
        Form {
            if model.settings.format == .pdf {
                Section("Pages") {
                    Picker("A page for", selection: $model.settings.pdfPages) {
                        Text("Each slide, every click played").tag(ExportSettings.PDFPages.last)
                        Text("Each click").tag(ExportSettings.PDFPages.clicks)
                    }
                    .pickerStyle(.radioGroup)
                }
            }
            else {
                Section(model.settings.format == .gif ? "Gif" : "Movie") {
                    LabeledContent("Width") {
                        HStack {
                            TextField("Width", value: positive(\.width), format: .number.grouping(.never))
                                .labelsHidden()
                                .frame(width: 70)
                            Text("× \(Recorder<D>.movieSize(width: model.settings.width).height) pixels")
                                .foregroundStyle(.secondary)
                        }
                    }
                    TextField("Frames a second", value: positive(\.fps), format: .number)
                }
                Section {
                    TextField("Before the first click", value: seconds(\.lead), format: .number)
                    TextField("Each click", value: seconds(\.interval), format: .number)
                    TextField("After the last click", value: seconds(\.tail), format: .number)
                } header: {
                    Text("Seconds")
                }
                Section {
                    Toggle("Slides in a row to one file", isOn: $model.joinsRuns)
                } footer: {
                    Text(
                        model.joinsRuns
                            ? "Slides in a row play one after another, transitions and all."
                            : "Each slide is a file of its own."
                    )
                    .foregroundStyle(.secondary)
                }
            }
            Section("Save to") {
                LabeledContent {
                    Button("Choose…", action: chooseFolder)
                } label: {
                    Text(model.settings.folder.path(percentEncoded: false).abbreviatingHome)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
            }
            if !model.written.isEmpty {
                Section("Written") {
                    ForEach(model.written) { file in
                        LabeledContent {
                            Button("Show in Finder") {
                                NSWorkspace.shared.activateFileViewerSelecting([file.url])
                            }
                        } label: {
                            Text(file.url.lastPathComponent)
                            Text(file.details)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    /// A setting that takes only numbers above zero.
    private func positive(_ setting: WritableKeyPath<ExportSettings, Int>) -> Binding<Int> {
        Binding(
            get: { model.settings[keyPath: setting] },
            set: { value in
                if value > 0 {
                    model.settings[keyPath: setting] = value
                }
            }
        )
    }

    /// A length of time as seconds, which may be zero.
    private func seconds(_ setting: WritableKeyPath<ExportSettings, Duration>) -> Binding<Double> {
        Binding(
            get: { model.settings[keyPath: setting] / .seconds(1) },
            set: { value in
                if value >= 0 {
                    model.settings[keyPath: setting] = .seconds(value)
                }
            }
        )
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = model.settings.folder
        panel.prompt = "Save Here"
        if panel.runModal() == .OK, let url = panel.url {
            model.settings.folder = url
        }
    }
}

extension String {
    /// The path with the home folder written as `~`.
    fileprivate var abbreviatingHome: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path(percentEncoded: false)
        return hasPrefix(home) ? "~/" + dropFirst(home.count) : self
    }
}

/// The window that records movies and gifs, open only while it does.
struct RecordingWindow<D: Deck>: View {
    let model: ExportModel<D>

    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        if let job = model.recording {
            CaptureView(deck: model.deck, settings: job, report: model.take) { succeeded in
                model.finish(succeeded)
                dismissWindow(id: DeckExporter<D>.recordingID)
            }
            .id(model.recordings)
        }
        else {
            // Opened again as the app was left, with nothing to record.
            Color.clear
                .frame(width: 1, height: 1)
                .onAppear {
                    dismissWindow(id: DeckExporter<D>.recordingID)
                }
        }
    }
}
