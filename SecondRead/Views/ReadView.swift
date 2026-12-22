import SwiftData
import SafariServices
import SwiftUI
import WebKit

struct BrowserWindow: Identifiable {
    let webView: WKWebView
    let initialHost: String?

    var id: ObjectIdentifier { ObjectIdentifier(webView) }
}

enum ReadingSelectionAction {
    case highlight, note, ask
}

final class ReadingWebView: WKWebView {
    var askMenuTitle = "Ask"
    var onSelectionAction: ((ReadingSelectionAction) -> Void)?

    override func buildMenu(with builder: UIMenuBuilder) {
        super.buildMenu(with: builder)
        guard builder.system == .context, builder.menu(for: .standardEdit) != nil,
              onSelectionAction != nil else { return }

        let actions: [(String, String, ReadingSelectionAction)] = [
            ("Highlight", "highlighter", .highlight),
            ("Note", "note.text", .note),
            (askMenuTitle, "questionmark.bubble", .ask)
        ]
        let menu = UIMenu(
            title: "",
            identifier: UIMenu.Identifier("com.secondread.selection"),
            options: .displayInline,
            children: actions.map { title, icon, action in
                UIAction(title: title, image: UIImage(systemName: icon)) { [weak self] _ in
                    self?.onSelectionAction?(action)
                }
            }
        )
        builder.insertSibling(menu, beforeMenu: .standardEdit)
    }
}

@MainActor
final class BrowserModel: NSObject, ObservableObject, WKUIDelegate {
    @Published var title = "Yahoo Finance"
    @Published var currentURL = URL(string: "https://finance.yahoo.com")!
    @Published var addressText = "https://finance.yahoo.com"
    @Published var isLoading = false
    @Published var canGoBack = false
    @Published var canGoForward = false
    @Published var errorMessage: String?
    @Published private(set) var isSamplePage = false
    @Published private(set) var cleanReadingEnabled = UserDefaults.standard.object(forKey: "cleanReadingEnabled") as? Bool ?? true
    @Published private(set) var isPreparingBrowser = true
    @Published private(set) var readingModeError: String?
    @Published private(set) var newWindow: BrowserWindow?

    @Published var checkpoint: LearningCard?
    var startRecall: ((URL) -> Void)?

    static func reference(_ url: URL) -> String {
        var parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
        parts?.user = nil
        parts?.password = nil
        parts?.query = nil
        parts?.fragment = nil
        return parts?.url?.absoluteString ?? ""
    }

    let webView: ReadingWebView
    weak var readerHost: UIViewController?
    private var readingFilter: WKContentRuleList?
    private var startedInitialLoad = false
    private var reviewDestination: String?
    private var pendingReveal: (reference: String, anchor: ReadingAnchor)?
    private static let sampleURL = URL(string: "https://secondread.invalid/sample")!

    override init() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        webView = ReadingWebView(frame: .zero, configuration: configuration)
        webView.allowsBackForwardNavigationGestures = true
        super.init()
        webView.uiDelegate = self
    }

    func loadInitialPageIfNeeded() {
        guard !startedInitialLoad else { return }
        startedInitialLoad = true
        Task {
            do {
                let filter = try await ReadingFilter.ruleList()
                readingFilter = filter
                if cleanReadingEnabled {
                    webView.configuration.userContentController.add(filter)
                }
            } catch {
                readingModeError = "Clean Reading is unavailable. The original page will load."
            }
            isPreparingBrowser = false
            if currentURL == Self.sampleURL {
                loadAuthorizedSample()
            } else {
                navigate(to: currentURL)
            }
        }
    }

    var canToggleCleanReading: Bool { readingFilter != nil }

    var shareableURL: URL? {
        guard var components = URLComponents(url: currentURL, resolvingAgainstBaseURL: false),
              ["http", "https"].contains(components.scheme ?? "") else { return nil }
        components.user = nil
        components.password = nil
        if ["barrons.com", "www.barrons.com"].contains(components.host ?? ""),
           components.path.hasPrefix("/articles/") {
            // Barron's article links use the path. Omit referral and session parameters.
            components.query = nil
            components.fragment = nil
        }
        return components.url
    }

    var externalBrowserURL: URL? {
        guard let link = shareableURL,
              var components = URLComponents(url: link, resolvingAgainstBaseURL: false),
              let host = components.host, host != Self.sampleURL.host else { return nil }
        // An external session starts from the page URL without transient sign-in parameters.
        components.query = nil
        components.fragment = nil
        return components.url
    }

    var readerURL: URL? {
        guard !isLoading, !webView.isLoading, errorMessage == nil,
              webView.url == currentURL else { return nil }
        return externalBrowserURL
    }

    func openReader() {
        guard let url = readerURL, let host = readerHost,
              host.viewIfLoaded?.window != nil, host.presentedViewController == nil else { return }
        let configuration = SFSafariViewController.Configuration()
        configuration.entersReaderIfAvailable = true
        let reader = SFSafariViewController(url: url, configuration: configuration)
        reader.dismissButtonStyle = .done
        host.present(reader, animated: true)
    }

    nonisolated func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        // The iOS 17 SDK leaves the main-thread UI delegate unannotated.
        MainActor.assumeIsolated {
            guard webView === self.webView, newWindow == nil, navigationAction.targetFrame == nil,
                  let url = navigationAction.request.url,
                  url.absoluteString == "about:blank" || ["https", "http"].contains(url.scheme ?? "") else { return nil }

            // WebKit loads the request and preserves the opener and website data store.
            let child = WKWebView(frame: .zero, configuration: configuration)
            child.uiDelegate = self
            newWindow = BrowserWindow(webView: child, initialHost: url.host)
            return child
        }
    }

    nonisolated func webViewDidClose(_ webView: WKWebView) {
        MainActor.assumeIsolated {
            if newWindow?.webView === webView { closeNewWindow() }
        }
    }

    func closeNewWindow() {
        newWindow?.webView.stopLoading()
        newWindow = nil
    }

    func toggleCleanReading() {
        guard let readingFilter else { return }
        let controller = webView.configuration.userContentController
        if cleanReadingEnabled {
            controller.remove(readingFilter)
        } else {
            controller.add(readingFilter)
        }
        cleanReadingEnabled.toggle()
        UserDefaults.standard.set(cleanReadingEnabled, forKey: "cleanReadingEnabled")
        refresh()
    }

    func refresh() {
        if isSamplePage {
            loadAuthorizedSample()
        } else if webView.reload() == nil {
            webView.load(URLRequest(url: currentURL, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 30))
        }
    }

    func navigateFromAddressBar() {
        var candidate = addressText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !candidate.contains("://") { candidate = "https://\(candidate)" }
        guard let url = URL(string: candidate), ["http", "https"].contains(url.scheme?.lowercased() ?? "") else {
            errorMessage = "Enter a valid HTTP or HTTPS address."
            return
        }
        navigate(to: url)
    }

    func openSource(_ source: RadarSource) {
        guard webView.url != source.url || errorMessage != nil else { return }
        if isPreparingBrowser { title = source.name }
        navigate(to: source.url)
    }

    private func navigate(to url: URL) {
        errorMessage = nil
        addressText = url.absoluteString
        if isPreparingBrowser {
            // Keep the chosen destination until the web view installs Clean Reading.
            currentURL = url
            return
        }
        webView.load(URLRequest(url: url, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 30))
    }

    func loadAuthorizedSample() {
        let html = """
        <!doctype html><html><meta name='viewport' content='width=device-width,initial-scale=1'>
        <title>Rates and a fictional factory</title>
        <style>body{font:18px -apple-system;padding:24px;line-height:1.55;color:#17213b}aside{background:#eef2ff;padding:14px;border-radius:12px}aside[data-ad-slot]{margin:16px 0;background:#ffedce}</style>
        <body><aside>Authorized sample for trying the reading tools.</aside>
        <h1>Rates and a fictional factory</h1>
        <aside data-ad-slot="sample">Sample advertisement</aside>
        <p>Acme Tools considers a $100 investment expected to return $112 in one year. If its financing cost rises from 5% to 9%, the expected spread falls from $7 to $3. Management may delay the project even though the expected cash receipt did not change.</p>
        <p>Select a sentence and choose Highlight, Note, or Ask in the selection menu.</p></body></html>
        """
        webView.loadHTMLString(html, baseURL: Self.sampleURL)
    }

    struct HighlightedSelection: Decodable, Equatable {
        let anchor: ReadingAnchor
        let passage: String?
    }

    enum SelectionResult: Equatable {
        case none
        case highlighted(HighlightedSelection)
        case passageTooLong
    }

    func highlightSelection(capturePassage: Bool = false) async throws -> SelectionResult {
        try await applyHighlight(capturePassage: capturePassage, anchor: nil)
    }

    func restoreHighlight(_ anchor: ReadingAnchor) async throws -> Bool {
        if case .highlighted = try await applyHighlight(capturePassage: false, anchor: anchor) { return true }
        return false
    }

    private func applyHighlight(capturePassage: Bool, anchor: ReadingAnchor?) async throws -> SelectionResult {
        guard let page = webView.url, !webView.isLoading else { return .none }
        let restore = try anchor.map { String(decoding: try JSONEncoder().encode($0), as: UTF8.self) } ?? ""
        let result = try await webView.callAsyncJavaScript(
            Self.selectionScript,
            arguments: ["capturePassage": capturePassage, "passageLimit": ArticleQuestion.passageLimit, "restore": restore],
            in: nil,
            contentWorld: .defaultClient
        )
        guard !webView.isLoading, webView.url == page else { return .none }
        if let details = result as? [String: Bool], details["tooLong"] == true { return .passageTooLong }
        guard let payload = result as? String else { return .none }
        return .highlighted(try JSONDecoder().decode(HighlightedSelection.self, from: Data(payload.utf8)))
    }

    func openSaved(reference: String, anchor: ReadingAnchor?) {
        guard let url = URL(string: reference), ["https", "http"].contains(url.scheme ?? "") else { return }
        errorMessage = nil
        pendingReveal = anchor.map { (reference, $0) }
        if let current = webView.url, Self.reference(current) == reference, !webView.isLoading {
            Task { await revealSavedIfNeeded() }
        } else {
            reviewDestination = reference
            if url == Self.sampleURL && !isPreparingBrowser {
                loadAuthorizedSample()
            } else {
                navigate(to: url)
            }
        }
    }

    func articleMetadata(for page: URL) async throws -> ArticleMetadata? {
        guard webView.url == page, !webView.isLoading else { return nil }
        let script = """
        const meta = (...keys) => {
            for (const key of keys) {
                const value = document.querySelector('meta[property="' + key + '"],meta[name="' + key + '"]')?.content?.trim();
                if (value) return value.slice(0, 500);
            }
            return null;
        };
        const canonical = document.querySelector('link[rel="canonical"]')?.href;
        let canonicalURL = null;
        if (canonical) {
            const url = new URL(canonical);
            if (url.origin === location.origin) {
                url.username = url.password = url.search = url.hash = '';
                canonicalURL = url.href.slice(0, 2000);
            }
        }
        const publishedAt = meta('article:published_time', 'datePublished', 'pubdate')
            || document.querySelector('article time[datetime]')?.dateTime?.slice(0, 100);
        const article = document.querySelectorAll('article');
        return JSON.stringify({
            title: meta('og:title', 'twitter:title') || document.title.trim().slice(0, 500) || null,
            publisher: meta('og:site_name', 'application-name'),
            author: meta('author', 'byl') || document.querySelector('meta[itemprop="author"]')?.content?.trim()?.slice(0, 500) || null,
            publishedAt: publishedAt || null,
            canonicalURL,
            section: meta('article:section'),
            isArticle: location.pathname !== '/' && (meta('og:type') === 'article'
                || !!publishedAt || (article.length === 1 && !!article[0].querySelector('h1')))
        });
        """
        let result = try await webView.callAsyncJavaScript(script, arguments: [:], in: nil, contentWorld: .defaultClient)
        guard webView.url == page, !webView.isLoading, let payload = result as? String else { return nil }
        return try JSONDecoder().decode(ArticleMetadata.self, from: Data(payload.utf8))
    }

    func recordLoadedArticle(in context: ModelContext) async {
        guard let page = webView.url, ["http", "https"].contains(page.scheme ?? "") else { return }
        let reference = Self.reference(page)
        let fromReview = reviewDestination == reference
        reviewDestination = nil
        do {
            guard let metadata = try await articleMetadata(for: page) else { return }
            let existing = try ReviewedArticle.find(reference: reference, in: context)
            guard metadata.isArticle || existing != nil || fromReview else { return }
            let article = existing ?? ReviewedArticle(reference: reference)
            if existing == nil { context.insert(article) }
            article.update(with: metadata)
            if !fromReview {
                context.insert(try ReadingSave(kind: existing == nil ? .opened : .revisited, reference: reference))
            }
            try context.save()
        } catch {
            context.rollback()
        }
    }

    func revealSavedIfNeeded() async {
        guard let target = pendingReveal else { return }
        pendingReveal = nil
        guard let page = webView.url, Self.reference(page) == target.reference,
              (try? await restoreHighlight(target.anchor)) == true else {
            errorMessage = "Couldn’t locate the saved passage on this page."
            return
        }
    }

    func cancelSavedReveal() {
        pendingReveal = nil
        reviewDestination = nil
    }

    private static let selectionScript = """
    const root = document.body;
    if (!root) return false;
    const selection = window.getSelection();
    const length = node => node.nodeType === Node.TEXT_NODE ? node.length : node.childNodes.length;
    const boundary = (node, offset) => {
        const path = [];
        for (let child = node; child !== root; child = child.parentNode) {
            path.unshift(Array.prototype.indexOf.call(child.parentNode.childNodes, child));
        }
        return { path, offset, length: length(node) };
    };
    const resolve = point => {
        const node = point.path.reduce((parent, index) => parent?.childNodes[index], root);
        return node && length(node) === point.length && point.offset <= point.length ? node : null;
    };
    let range, anchor;
    if (restore) {
        anchor = JSON.parse(restore);
        const start = resolve(anchor.start);
        const end = resolve(anchor.end);
        if (!start || !end) return false;
        range = new Range();
        range.setStart(start, anchor.start.offset);
        range.setEnd(end, anchor.end.offset);
        if (range.collapsed || !range.getClientRects().length) return false;
    } else {
        if (!selection || selection.isCollapsed || selection.rangeCount !== 1) return false;
        range = selection.getRangeAt(0);
        if (!root.contains(range.startContainer) || !root.contains(range.endContainer)) return false;
        const element = range.commonAncestorContainer.nodeType === Node.ELEMENT_NODE
            ? range.commonAncestorContainer : range.commonAncestorContainer.parentElement;
        if (element.closest('input, textarea, [contenteditable]')) return false;
        anchor = { start: boundary(range.startContainer, range.startOffset),
                   end: boundary(range.endContainer, range.endOffset) };
    }
    const passage = capturePassage ? selection.toString() : null;
    if (capturePassage && !passage.trim()) return false;
    if (capturePassage && passage.length > passageLimit) return { tooLong: true };

    const saved = globalThis.secondReadHighlights ??= [];
    const finish = () => {
        if (restore) {
            const node = range.startContainer;
            (node.nodeType === Node.ELEMENT_NODE ? node : node.parentElement).scrollIntoView({ block: 'center' });
        } else {
            selection.removeAllRanges();
        }
        return JSON.stringify({ anchor, passage });
    };
    if (saved.some(item => item.compareBoundaryPoints(Range.START_TO_START, range) === 0
        && item.compareBoundaryPoints(Range.END_TO_END, range) === 0)) return finish();
    if (saved.length >= 50 || range.getClientRects().length > 300) {
        throw new Error('Highlight limit reached');
    }
    saved.push(range.cloneRange());
    if (globalThis.Highlight && globalThis.CSS?.highlights && document.adoptedStyleSheets) {
        if (saved.length === 1) {
            const sheet = new CSSStyleSheet();
            sheet.replaceSync('::highlight(second-read) { background-color: #ffe06a; color: #17213b; }');
            document.adoptedStyleSheets = [...document.adoptedStyleSheets, sheet];
        }
        CSS.highlights.set('second-read', new Highlight(...saved));
    } else {
        // Older WebKit renders the ranges with a non-interactive overlay.
        if (saved.length === 1) {
            const overlay = document.createElement('div');
            overlay.setAttribute('aria-hidden', 'true');
            overlay.style.cssText = 'position:fixed;inset:0;pointer-events:none;z-index:2147483647;overflow:hidden';
            document.documentElement.append(overlay);
            const draw = () => {
                const marks = document.createDocumentFragment();
                for (const item of saved) {
                    if (!item.startContainer.isConnected || item.collapsed) continue;
                    for (const rect of Array.from(item.getClientRects()).slice(0, 300)) {
                        if (rect.bottom <= 0 || rect.top >= innerHeight || !rect.width || !rect.height) continue;
                        const mark = document.createElement('div');
                        mark.style.cssText = `position:absolute;left:${rect.left}px;top:${rect.top}px;width:${rect.width}px;height:${rect.height}px;background:rgba(255,208,34,.38);pointer-events:none`;
                        marks.append(mark);
                    }
                }
                overlay.replaceChildren(marks);
            };
            globalThis.secondReadDrawHighlights = draw;
            let frame;
            const scheduleDraw = () => {
                if (frame) return;
                frame = requestAnimationFrame(() => { frame = null; draw(); });
            };
            window.addEventListener('scroll', scheduleDraw, true);
            window.addEventListener('resize', scheduleDraw);
            new ResizeObserver(scheduleDraw).observe(document.body);
        }
        globalThis.secondReadDrawHighlights();
    }
    return finish();
    """

    func updateNavigationState() {
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
        isLoading = webView.isLoading
        isSamplePage = webView.url == Self.sampleURL
        if let url = webView.url {
            currentURL = url
            addressText = url.absoluteString
        }
        title = currentURL.host ?? "Reading"
    }
}

struct BrowserWebView: UIViewControllerRepresentable {
    @ObservedObject var model: BrowserModel
    let askMenuTitle: String
    let onSelectionAction: (ReadingSelectionAction) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        controller.view = model.webView
        model.readerHost = controller
        model.webView.navigationDelegate = context.coordinator
        context.coordinator.modelContext = context.environment.modelContext
        model.webView.onSelectionAction = { [weak coordinator = context.coordinator] action in
            coordinator?.onSelectionAction?(action)
        }
        model.loadInitialPageIfNeeded()
        return controller
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {
        model.webView.askMenuTitle = askMenuTitle
        context.coordinator.onSelectionAction = onSelectionAction
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        let model: BrowserModel
        var onSelectionAction: ((ReadingSelectionAction) -> Void)?
        var modelContext: ModelContext?

        init(model: BrowserModel) { self.model = model }

        nonisolated func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            Task { @MainActor [weak self] in
                self?.model.errorMessage = nil
                self?.model.isLoading = true
                self?.model.updateNavigationState()
            }
        }

        nonisolated func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
            Task { @MainActor [weak self] in self?.model.updateNavigationState() }
        }

        nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            Task { @MainActor [weak self] in
                self?.model.updateNavigationState()
                guard let self else { return }
                await model.revealSavedIfNeeded()
                if let modelContext { await model.recordLoadedArticle(in: modelContext) }
            }
        }

        nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            Task { @MainActor [weak self] in
                self?.model.cancelSavedReveal()
                self?.model.isLoading = false
                self?.model.errorMessage = error.localizedDescription
                self?.model.updateNavigationState()
            }
        }

        nonisolated func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            Task { @MainActor [weak self] in
                self?.model.cancelSavedReveal()
                self?.model.isLoading = false
                self?.model.errorMessage = error.localizedDescription
                self?.model.updateNavigationState()
            }
        }
    }
}

struct ReadView: View {
    @Environment(\.modelContext) private var context
    @EnvironmentObject private var appState: AppState
    @Environment(\.openURL) private var openURL
    @ObservedObject var browser: BrowserModel
    @FocusState private var addressFocused: Bool
    @State private var linkCopied = false
    @State private var isFocusMode = false
    @State private var annotationSheet: AnnotationSheet?
    @State private var selectionMessage: String?
    @State private var isCheckingSelection = false
    @State private var savedHighlights = 0
    private var mentor = MentorSettings()

    private enum AnnotationSheet: Identifiable {
        case notes(String)
        case selectionNote(reference: String, anchor: ReadingAnchor)
        case question(reference: String, selection: BrowserModel.HighlightedSelection)

        var id: Int {
            switch self {
            case .notes: 0
            case .selectionNote: 1
            case .question: 2
            }
        }
    }

    init(browser: BrowserModel) {
        self.browser = browser
    }

    private var radarSource: RadarSource? { RadarCatalog.source(for: browser.currentURL) }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 0) {
                if !isFocusMode { addressBar }
                if let error = browser.errorMessage ?? browser.readingModeError {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(Color.red.opacity(0.08))
                }

                BrowserWebView(
                    model: browser,
                    askMenuTitle: mentor.choice == .anthropic ? "Ask Claude" : "Ask",
                    onSelectionAction: useSelection
                )

                if !isFocusMode { browserToolbar }
            }
            if isFocusMode {
                Button {
                    isFocusMode = false
                } label: {
                    Label("Exit focus", systemImage: "arrow.down.right.and.arrow.up.left")
                        .labelStyle(.iconOnly)
                        .frame(width: 44, height: 44)
                        .background(.regularMaterial, in: Circle())
                }
                .buttonStyle(.plain)
                .padding(12)
                .accessibilityLabel("Exit focus mode")
            }
        }
        .toolbar(isFocusMode ? .hidden : .visible, for: .tabBar)
        .sensoryFeedback(.success, trigger: savedHighlights)
        .alert("Article link copied", isPresented: $linkCopied) {}
        .alert("Reading selection", isPresented: Binding(
            get: { selectionMessage != nil },
            set: { if !$0 { selectionMessage = nil } }
        )) {
            Button("OK", role: .cancel) { selectionMessage = nil }
        } message: {
            Text(selectionMessage ?? "")
        }
        .sheet(item: $annotationSheet) { sheet in
            switch sheet {
            case let .notes(reference): ArticleNotesView(reference: reference)
            case let .selectionNote(reference, anchor):
                SelectionNoteView(reference: reference, anchor: anchor)
                    .presentationDetents([.medium, .large])
            case let .question(reference, selection):
                ArticleQuestionView(reference: reference, selection: selection)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
        }
        .sheet(item: Binding(
            get: { browser.newWindow },
            set: { if $0 == nil { browser.closeNewWindow() } }
        )) { window in
            BrowserWindowSheet(window: window, onClose: browser.closeNewWindow)
        }
    }

    private var addressBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                TextField("Website", text: $browser.addressText)
                    .font(.subheadline)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                    .autocorrectionDisabled()
                    .focused($addressFocused)
                    .submitLabel(.go)
                    .onSubmit {
                        browser.navigateFromAddressBar()
                        addressFocused = false
                    }
                    .disabled(browser.isPreparingBrowser)
                if browser.isLoading || browser.isPreparingBrowser {
                    SwiftUI.ProgressView().controlSize(.small)
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(Color(uiColor: .secondarySystemFill), in: RoundedRectangle(cornerRadius: 12))

            let isOn = browser.canToggleCleanReading && browser.cleanReadingEnabled
            Button {
                addressFocused = false
                browser.toggleCleanReading()
            } label: {
                Label("Clean", systemImage: "text.alignleft")
                    .font(.subheadline.weight(.semibold))
                    .labelStyle(.titleAndIcon)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .foregroundStyle(isOn ? Color.white : Color.primary)
                    .background(isOn ? Color.ink : Color(uiColor: .secondarySystemFill), in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .disabled(!browser.canToggleCleanReading || browser.isLoading)
            .accessibilityLabel("Clean Reading")
            .accessibilityValue(isOn ? "On" : "Off")
            .accessibilityAddTraits(isOn ? .isSelected : [])
            .accessibilityHint("Reloads this page with ads filtered or restored.")

            Button {
                addressFocused = false
                isFocusMode = true
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .frame(width: 44, height: 44)
                    .background(Color(uiColor: .secondarySystemFill), in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Enter focus mode")
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private func useSelection(_ action: ReadingSelectionAction) {
        guard !isCheckingSelection, annotationSheet == nil, let page = browser.webView.url,
              ["http", "https"].contains(page.scheme ?? "") else { return }
        isCheckingSelection = true
        let reference = BrowserModel.reference(page)
        let capturePassage = action == .ask && mentor.choice == .anthropic && mentor.canSendRemoteRequests
        Task {
            defer { isCheckingSelection = false }
            do {
                switch try await browser.highlightSelection(capturePassage: capturePassage) {
                case .none:
                    selectionMessage = "Select text on the page first."
                case .passageTooLong:
                    selectionMessage = "Select a shorter passage to send to Claude."
                case let .highlighted(selection):
                    await rememberArticle(page: page, reference: reference)
                    switch action {
                    case .highlight:
                        try saveHighlight(reference: reference, anchor: selection.anchor)
                    case .note:
                        annotationSheet = .selectionNote(reference: reference, anchor: selection.anchor)
                    case .ask:
                        annotationSheet = .question(reference: reference, selection: selection)
                    }
                }
            } catch {
                selectionMessage = "Couldn’t complete the reading action."
            }
        }
    }

    private func rememberArticle(page: URL, reference: String) async {
        guard let metadata = try? await browser.articleMetadata(for: page) else { return }
        do {
            let existing = try ReviewedArticle.find(reference: reference, in: context)
            let article = existing ?? ReviewedArticle(reference: reference)
            if existing == nil {
                context.insert(article)
                context.insert(try ReadingSave(kind: .opened, reference: reference))
            }
            article.update(with: metadata)
            try context.save()
        } catch {
            context.rollback()
        }
    }

    private func saveHighlight(reference: String, anchor: ReadingAnchor) throws {
        let kind = ReadingSave.Kind.highlight.rawValue
        let matches = FetchDescriptor<ReadingSave>(
            predicate: #Predicate { $0.reference == reference && $0.kindRaw == kind }
        )
        if try !context.fetch(matches).contains(where: { $0.anchor == anchor }) {
            context.insert(try ReadingSave(kind: .highlight, reference: reference, anchor: anchor))
            do {
                try context.save()
            } catch {
                context.rollback()
                throw error
            }
        }
        savedHighlights += 1
    }

    private var browserToolbar: some View {
        HStack {
            Button { browser.webView.goBack() } label: { Image(systemName: "chevron.backward") }
                .disabled(!browser.canGoBack)
                .accessibilityLabel("Back")
            Spacer()
            Button { browser.webView.goForward() } label: { Image(systemName: "chevron.forward") }
                .disabled(!browser.canGoForward)
                .accessibilityLabel("Forward")
            Spacer()
            Button { browser.refresh() } label: { Image(systemName: "arrow.clockwise") }
                .accessibilityLabel("Reload")
            Spacer()
            Menu {
                if let link = browser.externalBrowserURL {
                    Button("Open in Browser", systemImage: "safari") { openURL(link) }
                }
                if let link = browser.shareableURL, !browser.isSamplePage {
                    Button("Copy article link", systemImage: "doc.on.doc") {
                        UIPasteboard.general.string = link.absoluteString
                        linkCopied = true
                    }
                    ShareLink(item: link) { Label("Share article link", systemImage: "square.and.arrow.up") }
                }
                Button("Article notes", systemImage: "note.text") {
                    annotationSheet = .notes(BrowserModel.reference(browser.currentURL))
                }
                Button("Authorized sample") { browser.loadAuthorizedSample() }
            } label: { Image(systemName: "ellipsis.circle") }
            .accessibilityLabel("Reading tools")
            Spacer()
            if !browser.isSamplePage {
                Button("Reader", systemImage: "doc.plaintext") {
                    addressFocused = false
                    browser.openReader()
                }
                .buttonStyle(.borderedProminent)
                .disabled(browser.readerURL == nil)
                .accessibilityHint("Opens Apple’s Reader when available for this page.")
                Spacer()
            }
            Button("Recall after reading", systemImage: "bookmark") {
                addressFocused = false
                browser.startRecall?(browser.currentURL)
            }
            .labelStyle(.iconOnly)
            .disabled(browser.isLoading || browser.webView.isLoading || browser.errorMessage != nil || browser.webView.url != browser.currentURL)
            if let radarSource, !appState.completedRadarSourceIDs.contains(radarSource.id) {
                Spacer()
                Button {
                    openNext(after: radarSource)
                } label: {
                    Label("Next", systemImage: "checkmark")
                }
                .buttonStyle(.bordered)
                .accessibilityHint("Marks \(radarSource.name) scanned and opens the next source.")
            }
        }
        .disabled(browser.isPreparingBrowser)
        .padding(.horizontal)
        .padding(.vertical, 9)
        .background(.bar)
    }

    private func openNext(after source: RadarSource) {
        guard let next = appState.markRadarSourceScanned(source) else {
            appState.selectedTab = .radar
            return
        }
        appState.currentArticleTitle = next.name
        appState.currentArticleURL = next.url.absoluteString
        browser.openSource(next)
    }
}

private struct BrowserWindowSheet: View {
    let window: BrowserWindow
    let onClose: @MainActor () -> Void
    @State private var currentHost: String?

    var body: some View {
        NavigationStack {
            WindowWebView(webView: window.webView)
                .navigationTitle(currentHost ?? window.initialHost ?? "New window")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { onClose() }
                    }
                }
                .onReceive(window.webView.publisher(for: \.url)) { url in
                    currentHost = url?.host
                }
        }
    }
}

private struct WindowWebView: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

private struct ArticleNotesView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var notes: [ArticleNote]
    @State private var text = ""
    @State private var errorMessage: String?
    let reference: String

    init(reference: String) {
        self.reference = reference
        _notes = Query(filter: #Predicate<ArticleNote> { $0.reference == reference })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $text)
                        .frame(minHeight: 180)
                        .accessibilityLabel("Article notes")
                } footer: {
                    Text("Write in your own words. For a voice note, tap the microphone on the iPhone keyboard to dictate.")
                }
                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
            }
            .navigationTitle("Article notes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                }
            }
            .onAppear { text = notes.first?.text ?? "" }
        }
    }

    private func save() {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let previous = notes.first?.text ?? ""
        if cleaned == previous {
            dismiss()
            return
        }
        if let note = notes.first {
            if cleaned.isEmpty {
                context.delete(note)
            } else {
                note.text = cleaned
            }
        } else if !cleaned.isEmpty {
            context.insert(ArticleNote(reference: reference, text: cleaned))
        }

        do {
            context.insert(try ReadingSave(kind: cleaned.isEmpty ? .noteRemoved : .note, reference: reference, text: cleaned))
            try context.save()
            dismiss()
        } catch {
            context.rollback()
            errorMessage = "Couldn’t save the article notes."
        }
    }
}

private struct SelectionNoteView: View {
    let reference: String
    let anchor: ReadingAnchor
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @FocusState private var focused: Bool
    @State private var text = ""
    @State private var saveFailed = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Write or dictate a note", text: $text, axis: .vertical)
                        .lineLimit(3...8)
                        .focused($focused)
                } footer: {
                    Text("Use the keyboard microphone to dictate. Your note appears in Review.")
                }
                if saveFailed { Text("Couldn’t save your note. Try again.").foregroundStyle(.red) }
            }
            .navigationTitle("Note")
            .navigationBarTitleDisplayMode(.inline)
            .defaultFocus($focused, true)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func save() {
        do {
            let note = try ReadingSave(
                kind: .note, reference: reference, anchor: anchor,
                text: text.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            context.insert(note)
            try context.save()
            dismiss()
        } catch {
            context.rollback()
            saveFailed = true
        }
    }
}

private struct ArticleQuestionView: View {
    let reference: String
    let selection: BrowserModel.HighlightedSelection

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    private var mentor = MentorSettings()
    @State private var question = ""
    @State private var answer: String?
    @State private var savedAnswer = false
    @State private var pendingEntry: ReadingSave?
    @State private var errorMessage: String?
    @FocusState private var questionFocused: Bool
    @State private var request: Task<Void, Never>?

    init(reference: String, selection: BrowserModel.HighlightedSelection) {
        self.reference = reference
        self.selection = selection
    }

    private var selectedPassage: String? { selection.passage }

    private var sendLabel: String {
        switch mentor.choice {
        case .anthropic: "Ask Claude"
        case .openAI: "Send to OpenAI"
        case .mock: "Ask mock mentor"
        case .manual: "Ask"
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What would you like explained?", text: $question, axis: .vertical)
                        .focused($questionFocused)
                        .lineLimit(3...8)
                } footer: {
                    if mentor.choice == .anthropic, selectedPassage != nil {
                        Text("Ask Claude sends your question and the highlighted passage.")
                    } else if mentor.usesRemoteProvider {
                        Text("The highlight stays on the page.")
                    }
                }

                if mentor.choice == .manual {
                    Text("Manual mode. Work through the question yourself or switch modes in Settings.")
                } else {
                    Button(sendLabel, action: ask)
                        .disabled(request != nil || question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                  || question.count > 1600 || (mentor.usesRemoteProvider && !mentor.canSendRemoteRequests)
                                  || (mentor.choice == .anthropic && selectedPassage == nil))

                    if mentor.usesRemoteProvider && !mentor.canSendRemoteRequests {
                        Text("Enable sharing for this provider in Settings to send a question.")
                    }
                    if question.count > 1600 { Text("Keep your question within 1,600 characters.") }
                }

                if request != nil { SwiftUI.ProgressView("Waiting for answer") }
                if let answer {
                    Section("Answer") {
                        Text(verbatim: answer)
                        if savedAnswer {
                            Label("Saved to Review", systemImage: "checkmark.circle")
                                .font(.caption).foregroundStyle(.secondary)
                        } else if let pendingEntry {
                            Button("Retry saving to Review") { saveAnswer(answer, entry: pendingEntry) }
                        }
                    }
                }
                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
            }
            .navigationTitle("Ask about this passage")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .defaultFocus($questionFocused, true)
            .onDisappear { request?.cancel() }
        }
    }

    private func ask() {
        let text = question.trimmingCharacters(in: .whitespacesAndNewlines)
        questionFocused = false
        answer = nil
        savedAnswer = false
        pendingEntry = nil
        errorMessage = nil
        if mentor.usesRemoteProvider {
            send(text)
        } else {
            let result = "Mock prompt: identify the term or claim in your question. What would a small numerical example look like, and what would change if one assumption were reversed?"
            answer = result
            do {
                let entry = try recordQuestion(text, kind: .mockQuestion, passage: nil)
                saveAnswer(result, entry: entry)
            } catch {
                errorMessage = "Couldn’t save this question to Review."
            }
        }
    }

    private func send(_ text: String) {
        let choice = mentor.choice
        let model = mentor.model.wrappedValue
        let consent = mentor.consent.wrappedValue
        request = Task {
            defer { request = nil }
            do {
                guard consent else { throw AIProviderError.sharingNotAllowed }
                let passage = choice == .anthropic ? selectedPassage : nil
                _ = try recordQuestion(text, kind: choice == .anthropic ? .claude : .openAI, passage: passage)
                let provider = try ProviderFactory.makeRemote(choice: choice, model: model, sharingConsent: consent)
                let result = try await provider.answerArticleQuestion(ArticleQuestion(
                    question: text,
                    selectedPassage: choice == .anthropic ? selectedPassage : nil
                ))
                if Task.isCancelled {
                    finishRequest(outcome: "cancelled")
                    return
                }
                answer = result
                if let pendingEntry { saveAnswer(result, entry: pendingEntry) }
            } catch {
                finishRequest(outcome: Task.isCancelled ? "cancelled" : "failed")
                if !Task.isCancelled { errorMessage = error.localizedDescription }
            }
        }
    }

    private func recordQuestion(_ text: String, kind: ReadingSave.Kind, passage: String?) throws -> ReadingSave {
        let entry = try ReadingSave(
            kind: kind, reference: reference, anchor: selection.anchor, question: text, selectedPassage: passage
        )
        entry.outcome = "requested"
        context.insert(entry)
        do {
            try context.save()
            pendingEntry = entry
            return entry
        } catch {
            context.rollback()
            throw error
        }
    }

    private func finishRequest(outcome: String) {
        guard let pendingEntry else { return }
        pendingEntry.outcome = outcome
        pendingEntry.finishedAt = .now
        do { try context.save() } catch { context.rollback() }
    }

    private func saveAnswer(_ answer: String, entry: ReadingSave) {
        entry.text = answer
        entry.outcome = "completed"
        entry.finishedAt = .now
        do {
            try context.save()
            savedAnswer = true
            pendingEntry = nil
            errorMessage = nil
        } catch {
            context.rollback()
            errorMessage = "Couldn’t save this answer to Review."
        }
    }

}
