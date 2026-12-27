import SwiftUI

/// What each key does in a talk: the keys that are always the same, and the
/// numbers, which the presenter binds to the demos to show.
struct KeyBindingsView: View {
    let stand: DemoStand

    @AppStorage(DemoStyle.defaultsKey) private var style = DemoStyle.overSlides

    var body: some View {
        Form {
            Section("Default") {
                fixed(["←", "→"], "A click back or on")
                fixed(["G"], "Overview")
                fixed(["esc"], "Close the overview, or end the talk")
            }
            // An app that has nothing to bind them to has no use for these.
            if !stand.sources.isEmpty {
                Section {
                    ForEach(stand.sources, id: \.name) { source in
                        if let missing = source.missing {
                            MissingRow(missing: missing)
                        }
                    }
                    if stand.bound.isEmpty {
                        Text("Add a demo to show it in the talk with ⌘ and a number.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(stand.bound) { demo in
                        BoundDemoRow(demo: demo, stand: stand)
                    }
                } header: {
                    HStack {
                        Text("Custom")
                        Spacer()
                        addMenu
                    }
                }
                Section {
                    Picker("Show Demos", selection: $style) {
                        ForEach(DemoStyle.allCases) { style in
                            Text(style.title)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 400, minHeight: 320)
        // The preview window, which looks too, may be closed.
        .task {
            await stand.watch()
        }
    }

    private func fixed(_ keys: [String], _ action: LocalizedStringKey) -> some View {
        HStack(spacing: 4) {
            HStack(spacing: 4) {
                ForEach(keys, id: \.self) { key in
                    Text(key)
                        .font(.callout.monospaced())
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                }
            }
            .frame(width: 70, alignment: .leading)
            Text(action)
        }
    }

    /// The demos there are, by their source, to bind to the first free key.
    private var addMenu: some View {
        Menu {
            ForEach(stand.sources, id: \.name) { source in
                Menu {
                    if source.demos.isEmpty {
                        Text(source.missing?.title ?? source.problem ?? "None found")
                    }
                    ForEach(source.demos, id: \.id) { demo in
                        Button(demo.detail.map { "\(demo.name) (\($0))" } ?? demo.name) {
                            stand.bind(demo, of: source)
                        }
                        .disabled(stand.isBound(demo, of: source))
                    }
                } label: {
                    Label {
                        Text(source.name)
                    } icon: {
                        source.icon
                    }
                }
            }
        } label: {
            Label("Add", systemImage: "plus")
                .labelStyle(.iconOnly)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled(stand.freeKeys.isEmpty)
        .help("Bind a demo to ⌘ and a number")
    }
}

/// What a kind of demo needs that is not on this Mac, and how to come by it.
///
/// It goes by itself once it is there, at the next look at the demos.
private struct MissingRow: View {
    let missing: DemoRequirement

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 6) {
                Text(missing.title)
                    .fontWeight(.semibold)
                Text(missing.explanation)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let command = missing.command {
                    HStack(spacing: 8) {
                        Text(command)
                            .font(.callout.monospaced())
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Button("Copy", systemImage: "doc.on.doc") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(command, forType: .string)
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .help("Copy the command")
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
                }
            }
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
        }
    }
}

/// A demo with the key it is bound to, and whether it is there.
private struct BoundDemoRow: View {
    let demo: BoundDemo
    let stand: DemoStand

    var body: some View {
        HStack(spacing: 4) {
            // Only the keys that are free, besides its own.
            Picker("Key", selection: Binding(get: { demo.key }, set: { stand.move(demo, to: $0) })) {
                ForEach((stand.freeKeys + [demo.key]).sorted(), id: \.self) { key in
                    Text("⌘\(key)")
                }
            }
            .labelsHidden()
            .fixedSize()
            .frame(width: 70, alignment: .leading)
            Label {
                Text(demo.name)
            } icon: {
                stand.icon(of: demo)
            }
            Spacer()
            status
            Button("Remove", systemImage: "minus.circle") {
                stand.unbind(demo)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help("Free the key, and disconnect from \(demo.name)")
        }
    }

    private var status: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(says)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .help(reason ?? "")
    }

    private var color: Color {
        switch demo.status {
        case .away: .gray
        case .connecting: .yellow
        case .connected: .green
        case .failed: .red
        }
    }

    private var says: LocalizedStringKey {
        switch demo.status {
        case .away: "Not running"
        case .connecting: "Connecting…"
        case .connected: "Connected"
        case .failed: "Could not connect"
        }
    }

    private var reason: String? {
        if case .failed(let reason) = demo.status {
            return reason
        }
        return nil
    }
}
