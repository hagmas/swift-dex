import SwiftUI

/// The menu a demo is chosen from, before the talk: those there are, the one
/// chosen ticked, and how it is shown.
struct DemoMenu: View {
    let stand: DemoStand

    @AppStorage(DemoStyle.defaultsKey) private var style = DemoStyle.overSlides

    var body: some View {
        Menu {
            if let problem = stand.problem {
                Text(problem)
            }
            ForEach(stand.sources, id: \.name) { source in
                // Named only where there are others to tell it from.
                if stand.sources.count > 1 {
                    Section(source.name) { demos(of: source) }
                }
                else {
                    demos(of: source)
                }
            }
            // Chosen before a demo is as well as after.
            Picker("Show", selection: $style) {
                ForEach(DemoStyle.allCases) { style in
                    Text(style.title)
                }
            }
            .pickerStyle(.inline)
            if stand.chosen != nil {
                Divider()
                Button("Disconnect") {
                    stand.letGo()
                }
            }
        } label: {
            label
                .labelStyle(.titleAndIcon)
        }
        .help("What to show in the talk, with S")
    }

    @ViewBuilder private var label: some View {
        if let demo = stand.chosen {
            Label(demo.name, systemImage: demo.systemImage)
        }
        else if let source = stand.sources.first, stand.sources.count == 1 {
            Label(source.name, systemImage: source.systemImage)
                .symbolVariant(.slash)
        }
        else {
            Label("Demo", systemImage: "rectangle.on.rectangle")
                .symbolVariant(.slash)
        }
    }

    @ViewBuilder private func demos(of source: any DemoSource) -> some View {
        if source.demos.isEmpty, let problem = source.problem {
            Text(problem)
        }
        ForEach(source.demos, id: \.id) { demo in
            Toggle(
                isOn: Binding(
                    get: { stand.chosen === demo },
                    set: { isOn in
                        if isOn {
                            Task { await stand.choose(demo) }
                        }
                        else {
                            stand.letGo()
                        }
                    }
                )
            ) {
                Text(demo.detail.map { "\(demo.name) (\($0))" } ?? demo.name)
            }
        }
    }
}
