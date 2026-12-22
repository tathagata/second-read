import SwiftData
import SwiftUI

struct KnowledgeView: View {
    let openArticle: (String, ReadingAnchor?) -> Void
    @Query(sort: \ReadingSave.createdAt, order: .reverse) private var activity: [ReadingSave]
    @Query private var articles: [ReviewedArticle]
    @Query private var articleNotes: [ArticleNote]
    @Query(sort: \LearningCard.createdAt, order: .reverse) private var cards: [LearningCard]
    @State private var reviewing: LearningCard?
    @State private var searchText = ""

    private var groups: [ArticleReviewGroup] {
        let events = Dictionary(grouping: activity, by: \.reference)
        let metadata = Dictionary(grouping: articles, by: \.reference)
        let notes = Dictionary(grouping: articleNotes, by: \.reference)
        let completeCards = Dictionary(grouping: cards.filter(\.isComplete), by: \.articleURL)
        let references = Set(events.keys).union(notes.keys).union(completeCards.keys)
        return references.map { reference in
            ArticleReviewGroup(
                reference: reference,
                article: metadata[reference]?.first,
                activity: events[reference] ?? [],
                notes: notes[reference] ?? [],
                cards: completeCards[reference] ?? []
            )
        }
        .filter { $0.matches(searchText) }
        .sorted { $0.latest == $1.latest ? $0.reference < $1.reference : $0.latest > $1.latest }
    }

    var body: some View {
        NavigationStack {
            let groups = groups
            Group {
                if groups.isEmpty {
                    ContentUnavailableView(
                        searchText.isEmpty ? "Nothing saved yet" : "No matches",
                        systemImage: "rectangle.stack",
                        description: Text(searchText.isEmpty ? "Open an article in Read to start your review timeline." : "Try an article title, author, passage, or topic.")
                    )
                } else {
                    TimelineView(.periodic(from: .now, by: 60)) { time in
                        let due = groups.flatMap(\.cards).filter { ($0.reviewDate ?? .distantFuture) <= time.date }
                        List {
                            if !due.isEmpty {
                                Section("Recall from memory") {
                                    ForEach(due) { card in
                                        Button { reviewing = card } label: {
                                            Label(card.articleTitle, systemImage: "arrow.clockwise.circle.fill")
                                                .font(.headline)
                                        }
                                    }
                                }
                            }
                            Section("Articles") {
                                ForEach(groups) { group in
                                    NavigationLink {
                                        ArticleTimelineView(group: group, openArticle: openArticle)
                                    } label: {
                                        VStack(alignment: .leading, spacing: 5) {
                                            Text(verbatim: group.title).font(.headline).lineLimit(2)
                                            Text(verbatim: group.byline).font(.caption).foregroundStyle(.secondary)
                                            if group.latest != .distantPast {
                                                Text(group.latest, style: .relative).font(.caption2).foregroundStyle(.secondary)
                                            }
                                        }
                                        .padding(.vertical, 5)
                                    }
                                }
                            }
                        }
                        .scrollContentBackground(.hidden)
                        .background(Color.paper)
                    }
                }
            }
            .sheet(item: $reviewing) { RecallSession(card: $0) }
            .navigationTitle("Review")
            .searchable(text: $searchText, prompt: "Search articles and activity")
        }
    }
}

private struct ArticleReviewGroup: Identifiable {
    let reference: String
    let article: ReviewedArticle?
    let activity: [ReadingSave]
    let notes: [ArticleNote]
    let cards: [LearningCard]

    var id: String { reference }
    var title: String {
        article?.title ?? cards.first(where: { !$0.articleTitle.isEmpty })?.articleTitle ?? ReadingSave.sourceLabel(for: reference)
    }
    var byline: String {
        [article?.publisher ?? URL(string: reference)?.host, article?.author].compactMap { $0 }.joined(separator: " · ")
    }
    var latest: Date {
        max(activity.first?.createdAt ?? .distantPast, cards.map { $0.completedAt ?? $0.createdAt }.max() ?? .distantPast)
    }

    func matches(_ query: String) -> Bool {
        guard !query.isEmpty else { return true }
        let metadata = [title, byline, reference, article?.section ?? ""]
        return metadata.contains { $0.localizedCaseInsensitiveContains(query) }
            || activity.contains { event in
                [event.kind.label, event.text, event.question, event.selectedPassage ?? ""]
                    .contains { $0.localizedCaseInsensitiveContains(query) }
            }
            || notes.contains { $0.text.localizedCaseInsensitiveContains(query) }
            || cards.contains { card in
                [card.thesis, card.financialConcepts, card.reusableMentalModel]
                    .contains { $0.localizedCaseInsensitiveContains(query) }
            }
    }
}

private struct ArticleTimelineView: View {
    let group: ArticleReviewGroup
    let openArticle: (String, ReadingAnchor?) -> Void
    @Environment(\.modelContext) private var context
    @Query private var activity: [ReadingSave]
    @State private var saveError = false

    init(group: ArticleReviewGroup, openArticle: @escaping (String, ReadingAnchor?) -> Void) {
        self.group = group
        self.openArticle = openArticle
        let reference = group.reference
        _activity = Query(filter: #Predicate { $0.reference == reference }, sort: \ReadingSave.createdAt, order: .reverse)
    }

    var body: some View {
        List {
            Section {
                Text(verbatim: group.title).font(.title2.bold())
                if !group.byline.isEmpty { Text(verbatim: group.byline).foregroundStyle(.secondary) }
                if let section = group.article?.section { LabeledContent("Section", value: section) }
                if let date = group.article?.publishedAt { LabeledContent("Published", value: publicationLabel(date)) }
                if let canonical = group.article?.canonicalURL {
                    LabeledContent("Canonical link", value: canonical).font(.caption).textSelection(.enabled)
                }
                Button("Open article", systemImage: "book") { openArticle(group.reference, nil) }
            }
            if !activity.isEmpty {
                Section("Activity") {
                    ForEach(activity) { entry in
                        row(entry)
                            .swipeActions {
                                Button("Delete", systemImage: "trash", role: .destructive) { delete(entry) }
                            }
                    }
                }
            }
            if !group.notes.isEmpty && !activity.contains(where: { $0.kind == .note && $0.anchor == nil }) {
                Section("Article note") {
                    ForEach(group.notes) { Text(verbatim: $0.text).textSelection(.enabled) }
                }
            }
            if !group.cards.isEmpty {
                Section("Learning cards") {
                    ForEach(group.cards) { card in
                        NavigationLink("Reading check") { LearningCardEditor(card: card) }
                    }
                }
            }
        }
        .navigationTitle("Article")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Couldn’t delete the activity.", isPresented: $saveError) {}
    }

    private func publicationLabel(_ value: String) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: value) { return date.formatted(date: .abbreviated, time: .omitted) }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: value)?.formatted(date: .abbreviated, time: .omitted) ?? value
    }

    @ViewBuilder
    private func row(_ entry: ReadingSave) -> some View {
        if entry.kind == .highlight {
            Button { openArticle(entry.reference, entry.anchor) } label: {
                HStack {
                    label(entry)
                    Spacer()
                    Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)
        } else if entry.kind.isQuestion || entry.kind == .note || entry.kind == .reviewed {
            NavigationLink {
                SavedReadingDetail(entry: entry) { openArticle(entry.reference, entry.anchor) }
            } label: {
                label(entry)
            }
        } else {
            label(entry)
        }
    }

    private func label(_ entry: ReadingSave) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.kind.label).font(.headline)
                if entry.kind.isQuestion, !entry.question.isEmpty {
                    Text(verbatim: entry.question).lineLimit(2)
                } else if entry.kind == .note {
                    Text(verbatim: entry.text).lineLimit(2)
                } else if let remembered = entry.remembered {
                    Text(remembered ? "Remembered" : "Forgot")
                } else if let stage = entry.traceStage.flatMap(TraceStage.init(rawValue:)) {
                    Text(stage.title)
                }
                Text(entry.createdAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(.vertical, 3)
        } icon: {
            Image(systemName: entry.kind.icon).foregroundStyle(Color.accentColor)
        }
    }

    private func delete(_ entry: ReadingSave) {
        context.delete(entry)
        do { try context.save() } catch {
            context.rollback()
            saveError = true
        }
    }
}

private struct SavedReadingDetail: View {
    let entry: ReadingSave
    let openPassage: () -> Void

    var body: some View {
        Form {
            if !entry.question.isEmpty {
                Section("Your question") { Text(verbatim: entry.question).textSelection(.enabled) }
            }
            if let passage = entry.selectedPassage {
                Section("Selected passage") { Text(verbatim: passage).textSelection(.enabled) }
            }
            if !entry.text.isEmpty {
                Section(entry.kind.isQuestion ? "Answer" : entry.kind.label) {
                    Text(verbatim: entry.text).textSelection(.enabled)
                }
            } else if entry.kind.isQuestion {
                Text(entry.outcome == "failed" ? "The request failed." : "No answer was saved.")
                    .foregroundStyle(.secondary)
            }
            if entry.anchor != nil {
                Button(action: openPassage) { Label("Open passage", systemImage: "book") }
            }
        }
        .navigationTitle(entry.kind.label)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct LearningCardEditor: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var card: LearningCard

    var body: some View {
        Form {
            Section("Article") {
                TextField("Title", text: $card.articleTitle)
                TextField("URL", text: $card.articleURL)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
            }
            if let check = card.readingCheck {
                ForEach(check.reviews ?? [], id: \.date) { review in
                    Section(review.date.formatted()) { Text(review.answer) }
                }
                Section("Reading check") { ReadingCheckComparison(check: check) }
            } else {
                Section("My TRACE answers") {
                    field("Central thesis", text: $card.thesis)
                    field("Evidence and reliability", text: $card.reliability)
                    field("Competing explanation", text: $card.alternatives)
                    field("Causal mechanism", text: $card.causality)
                    field("Transferable principle", text: $card.extraction)
                }
            }
            Section("Learning card") {
                field("Financial concepts learned", text: $card.financialConcepts)
                field("Key evidence and uncertainties", text: $card.keyEvidenceAndUncertainties)
                field("Competing explanation", text: $card.competingExplanation)
                field("Reusable mental model", text: $card.reusableMentalModel)
                field("My conclusion", text: $card.conclusion)
                field("What would change my mind", text: $card.changeMyMind)
                field("Transfer-of-learning question", text: $card.transferQuestion)
                Stepper("Confidence: \(card.confidence) / 5", value: $card.confidence, in: 1...5)
            }
            if card.readingCheck == nil {
                Section("Mentor feedback") {
                    feedback("Thesis", card.thesisFeedback)
                    feedback("Reliability", card.reliabilityFeedback)
                    feedback("Alternatives", card.alternativesFeedback)
                    feedback("Causality", card.causalityFeedback)
                    feedback("Extraction", card.extractionFeedback)
                }
            }
        }
        .navigationTitle("Learning card")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { try? modelContext.save() }
    }

    private func field(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            TextField(title, text: text, axis: .vertical)
                .lineLimit(2...8)
        }
    }

    @ViewBuilder
    private func feedback(_ title: String, _ text: String) -> some View {
        if !text.isEmpty {
            DisclosureGroup(title) { Text(text).font(.callout).textSelection(.enabled) }
        }
    }
}

private struct RecallSession: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    let card: LearningCard
    @State private var answer = ""
    @State private var revealed = false
    @State private var failed = false

    var body: some View {
        ScrollView {
            if let check = card.readingCheck {
                VStack(alignment: .leading, spacing: 20) {
                    Text("FROM MEMORY").font(.caption.bold()).tracking(2)
                    Text(check.recallQuestion).font(.system(.title, design: .serif))
                    TextField("Your answer", text: $answer, axis: .vertical)
                        .lineLimit(4...10).padding().background(.background, in: RoundedRectangle(cornerRadius: 12))
                        .disabled(revealed)
                    if revealed {
                        Text("Your original answer").font(.headline)
                        Text(check.recall)
                        Text(card.conclusion)
                        HStack {
                            Button("Forgot") { rate(false, check) }.buttonStyle(.bordered)
                            Button("Remembered") { rate(true, check) }.buttonStyle(.borderedProminent)
                        }
                    } else {
                        Button("Compare answers") { revealed = true }
                            .buttonStyle(.borderedProminent).disabled(!ReadingCheck.hasAttempt(answer))
                    }
                    if failed { Text("Couldn’t save. Try again.").foregroundStyle(.red) }
                }.padding(24)
            }
        }.background(Color.paper)
    }

    private func rate(_ remembered: Bool, _ original: ReadingCheck) {
        var check = original
        check.reviews = (check.reviews ?? []) + [.init(date: Date(), answer: answer, remembered: remembered)]
        do {
            card.readingCheckData = try JSONEncoder().encode(check)
            let event = try ReadingSave(kind: .reviewed, reference: card.articleURL, text: answer)
            event.remembered = remembered
            event.cardID = card.id
            context.insert(event)
            try context.save()
            dismiss()
        } catch {
            context.rollback()
            failed = true
        }
    }
}
