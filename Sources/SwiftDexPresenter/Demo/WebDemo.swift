import SwiftUI
import WebKit

/// A web page shown in a talk, live: it can be clicked, scrolled and typed
/// in.
///
/// It is loaded when its key is bound, before the talk, and stays as it was
/// left while it is hidden.
@Observable
@MainActor
public final class WebDemo: Demo {
    /// What the presenter knows it by, which is also what its key is kept by
    /// from one launch to the next: no two pages of a deck share one.
    public let name: String

    /// The page it opens with.
    public let url: URL

    /// What it is told from others by.
    public var id: String { name }

    /// Where the page is.
    public var detail: String? {
        url.host().map { host in url.port.map { "\(host):\($0)" } ?? host }
    }

    /// The symbol that stands for it on a button.
    public let systemImage = "globe"

    /// The page, while it is connected.
    private(set) var page: WebPage?

    /// Makes a demo of a page.
    ///
    /// - Parameters:
    ///   - name: What the presenter knows it by, different from the deck's
    ///     other pages.
    ///   - url: The page to open.
    public init(_ name: String, url: URL) {
        self.name = name
        self.url = url
    }

    /// Loads the page.
    ///
    /// It fails if there is no page to be had, such as from a server on this
    /// Mac that has not been started.
    public func connect() async throws {
        let page = WebPage()
        self.page = page
        do {
            for try await event in page.load(url) where event == .finished {
                break
            }
        }
        catch WebPage.NavigationError.failedProvisionalNavigation(let reason) {
            throw reason
        }
    }

    /// Closes the page.
    public func disconnect() {
        page?.stopLoading()
        page = nil
    }

    /// The page, over the whole of the space.
    public var body: some View {
        ZStack {
            if let page {
                WebView(page)
                    .webViewBackForwardNavigationGestures(.enabled)
                    // Another page is another view.
                    .id(ObjectIdentifier(page))
            }
            else {
                // Not behind the page too: it would show at its edges.
                Color.white
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    /// Buttons to go back and on, and to load the page again.
    public var controls: some View {
        WebControls(demo: self)
    }
}

/// The buttons of a web page, in a bar.
private struct WebControls: View {
    let demo: WebDemo

    /// Where the page has been.
    ///
    /// WebKit does not say when it changes, though it can be read as if it
    /// did: what changes with it, and is said to, is read as well.
    private var history: WebPage.BackForwardList? {
        _ = demo.page?.url
        _ = demo.page?.isLoading
        return demo.page?.backForwardList
    }

    var body: some View {
        HStack(spacing: 4) {
            button("Back", systemImage: "chevron.left", to: history?.backList.last)
            button("Forward", systemImage: "chevron.right", to: history?.forwardList.first)
            Button {
                demo.page?.reload()
            } label: {
                label("arrow.clockwise")
            }
            .buttonStyle(.plain)
            .help("Load the page again")
            .accessibilityLabel("Load the page again")
            .disabled(demo.page == nil)
        }
        .padding(6)
        .glassEffect(.regular, in: .capsule)
    }

    private func button(
        _ title: LocalizedStringKey,
        systemImage: String,
        to item: WebPage.BackForwardList.Item?
    ) -> some View {
        Button {
            if let item {
                demo.page?.load(item)
            }
        } label: {
            label(systemImage)
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .disabled(item == nil)
    }

    private func label(_ systemImage: String) -> some View {
        Image(systemName: systemImage)
            .font(.title3)
            .frame(width: 40, height: 36)
            .contentShape(.rect)
    }
}

extension DemoSource where Self == WebSource {
    /// Web pages, each a demo to show in a talk.
    ///
    /// - Parameter pages: The pages, each with a name of its own.
    /// - Returns: The source of them.
    public static func web(_ pages: [WebDemo]) -> WebSource {
        WebSource(pages)
    }
}

/// The web pages a deck's talk can show, as its code lists them.
///
/// ```swift
/// DeckScenes(deck: MyDeck(), demos: [
///     .web([WebDemo("Docs", url: docsURL)])
/// ])
/// ```
@Observable
@MainActor
public final class WebSource: DemoSource {
    /// What the menu they are added from calls them.
    public let name = "Web"

    /// The symbol that stands for them in that menu.
    public let systemImage = "globe"

    /// The pages, which are always there.
    public let demos: [any Demo]

    /// Why there are none: never said, as the deck lists them itself.
    public var problem: String? { nil }

    /// Makes a source of the given pages.
    ///
    /// - Parameter pages: The pages, each with a name of its own.
    public init(_ pages: [WebDemo]) {
        demos = pages
    }

    /// Does nothing: the pages stay the same.
    public func refresh() async {}
}
