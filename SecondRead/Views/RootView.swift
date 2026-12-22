import SwiftUI
import SwiftData

extension Color {
    static let ink = Color(red: 0.04, green: 0.23, blue: 0.22)
    static let paper = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? .systemBackground : UIColor(red: 0.98, green: 0.97, blue: 0.93, alpha: 1)
    })
}

struct RootView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var context
    @StateObject private var browser = BrowserModel()
    @State private var trace = false
    @State private var discard = false
    @State private var recallError = false
    @State private var reviewActivityError = false

    var body: some View {
        TabView(selection: $appState.selectedTab) {
            RadarView(browser: browser)
                .tag(AppState.Tab.radar)
                .tabItem { Label("Today", systemImage: "sun.max") }
            ReadView(browser: browser)
                .tag(AppState.Tab.read)
                .tabItem { Label("Read", systemImage: "book") }
            KnowledgeView(openArticle: openReviewedArticle)
                .tag(AppState.Tab.knowledge)
                .tabItem { Label("Review", systemImage: "rectangle.stack") }
            ProgressDashboardView()
                .tag(AppState.Tab.progress)
                .tabItem { Label("Progress", systemImage: "chart.bar") }
        }
        .onAppear {
            browser.startRecall = { [weak browser, context] url in
                guard let browser, browser.checkpoint == nil else { return }
                let reference = BrowserModel.reference(url)
                let drafts = FetchDescriptor<LearningCard>(
                    predicate: #Predicate { !$0.isComplete && $0.articleURL == reference },
                    sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
                )
                do {
                    let draft = try context.fetch(drafts).first(where: { $0.readingCheck != nil })
                    let card = draft ?? LearningCard(articleTitle: url.host ?? "Article", articleURL: reference)
                    var check = card.readingCheck ?? ReadingCheck()
                    check.beginRecall()
                    card.readingCheckData = try JSONEncoder().encode(check)
                    if draft == nil { context.insert(card) }
                    let event = try ReadingSave(kind: .recallStarted, reference: reference)
                    event.cardID = card.id
                    context.insert(event)
                    try context.save()
                    browser.checkpoint = card
                } catch {
                    context.rollback()
                    recallError = true
                }
            }
        }
        .alert("Couldn’t open your reading check. Try again.", isPresented: $recallError) {}
        .alert("Couldn’t record your article revisit.", isPresented: $reviewActivityError) {}
        .fullScreenCover(item: $browser.checkpoint) { card in
            if let check = card.readingCheck {
                NavigationStack {
                    ReadingCheckWorkspace(check: check, card: card) {
                        browser.checkpoint = nil
                    }
                    .navigationTitle("Second Read")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        if !card.isComplete {
                            Button("Discard") { discard = true }
                            Button("Close") { browser.checkpoint = nil }
                        } else {
                            Button("TRACE") {
                                appState.currentArticleTitle = card.articleTitle
                                appState.currentArticleURL = card.articleURL
                                trace = true
                            }
                        }
                    }
                    .confirmationDialog("Discard this unfinished check?", isPresented: $discard, titleVisibility: .visible) {
                        Button("Discard draft", role: .destructive) {
                            context.delete(card)
                            do {
                                let event = try ReadingSave(kind: .recallDiscarded, reference: card.articleURL)
                                event.cardID = card.id
                                context.insert(event)
                                try context.save()
                                browser.checkpoint = nil
                            } catch {
                                context.rollback()
                                browser.errorMessage = "Couldn’t discard draft."
                            }
                        }
                    }
                    .sheet(isPresented: $trace) { LearnView() }
                }
            }
        }
        .tint(Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? .systemMint : UIColor(Color.ink) }))
    }

    private func openReviewedArticle(_ reference: String, anchor: ReadingAnchor?) {
        guard let url = URL(string: reference), ["http", "https"].contains(url.scheme ?? ""), url.host != nil else { return }
        let sanitized = BrowserModel.reference(url)
        do {
            context.insert(try ReadingSave(kind: .revisited, reference: sanitized))
            try context.save()
        } catch {
            context.rollback()
            reviewActivityError = true
        }
        browser.openSaved(reference: sanitized, anchor: anchor)
        appState.selectedTab = .read
    }

}
