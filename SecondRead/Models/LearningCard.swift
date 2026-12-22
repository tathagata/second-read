import Foundation
import SwiftData

enum TraceStage: Int, CaseIterable, Codable, Identifiable {
    case thesis
    case reliability
    case alternatives
    case causality
    case extraction

    var id: Int { rawValue }

    var letter: String {
        switch self {
        case .thesis: "T"
        case .reliability: "R"
        case .alternatives: "A"
        case .causality: "C"
        case .extraction: "E"
        }
    }

    var title: String {
        switch self {
        case .thesis: "Thesis"
        case .reliability: "Reliability"
        case .alternatives: "Alternatives"
        case .causality: "Causality"
        case .extraction: "Extraction"
        }
    }

    var question: String {
        switch self {
        case .thesis:
            "In your own words, what is the author asking you to believe?"
        case .reliability:
            "What evidence supports that thesis, and what makes the evidence credible—or fragile?"
        case .alternatives:
            "What competing explanation could also fit the facts you identified?"
        case .causality:
            "What financial mechanism connects the claimed cause to the claimed outcome?"
        case .extraction:
            "What reusable principle would still help you reason about a different company, market, or cycle?"
        }
    }
}

@Model
final class LearningCard {
    @Attribute(.unique) var id: UUID
    var createdAt: Date
    var completedAt: Date?
    var articleTitle: String
    var articleURL: String
    var currentStageRaw: Int
    var isComplete: Bool
    var readingCheckData: Data?

    var thesis: String
    var reliability: String
    var alternatives: String
    var causality: String
    var extraction: String

    var thesisFeedback: String
    var reliabilityFeedback: String
    var alternativesFeedback: String
    var causalityFeedback: String
    var extractionFeedback: String
    var followUpNotes: String

    var financialConcepts: String
    var keyEvidenceAndUncertainties: String
    var competingExplanation: String
    var reusableMentalModel: String
    var conclusion: String
    var confidence: Int
    var changeMyMind: String
    var transferQuestion: String
    var misconceptionsCorrected: Int

    init(articleTitle: String, articleURL: String) {
        id = UUID()
        createdAt = Date()
        completedAt = nil
        self.articleTitle = articleTitle
        self.articleURL = articleURL
        currentStageRaw = TraceStage.thesis.rawValue
        isComplete = false
        readingCheckData = nil
        thesis = ""
        reliability = ""
        alternatives = ""
        causality = ""
        extraction = ""
        thesisFeedback = ""
        reliabilityFeedback = ""
        alternativesFeedback = ""
        causalityFeedback = ""
        extractionFeedback = ""
        followUpNotes = ""
        financialConcepts = ""
        keyEvidenceAndUncertainties = ""
        competingExplanation = ""
        reusableMentalModel = ""
        conclusion = ""
        confidence = 3
        changeMyMind = ""
        transferQuestion = ""
        misconceptionsCorrected = 0
    }

    var currentStage: TraceStage {
        get { TraceStage(rawValue: currentStageRaw) ?? .thesis }
        set { currentStageRaw = newValue.rawValue }
    }

    var readingCheck: ReadingCheck? {
        readingCheckData.flatMap { try? JSONDecoder().decode(ReadingCheck.self, from: $0) }
    }

    func answer(for stage: TraceStage) -> String {
        switch stage {
        case .thesis: thesis
        case .reliability: reliability
        case .alternatives: alternatives
        case .causality: causality
        case .extraction: extraction
        }
    }

    func setAnswer(_ answer: String, for stage: TraceStage) {
        switch stage {
        case .thesis: thesis = answer
        case .reliability: reliability = answer
        case .alternatives: alternatives = answer
        case .causality: causality = answer
        case .extraction: extraction = answer
        }
    }

    func feedback(for stage: TraceStage) -> String {
        switch stage {
        case .thesis: thesisFeedback
        case .reliability: reliabilityFeedback
        case .alternatives: alternativesFeedback
        case .causality: causalityFeedback
        case .extraction: extractionFeedback
        }
    }

    func setFeedback(_ feedback: String, for stage: TraceStage) {
        switch stage {
        case .thesis: thesisFeedback = feedback
        case .reliability: reliabilityFeedback = feedback
        case .alternatives: alternativesFeedback = feedback
        case .causality: causalityFeedback = feedback
        case .extraction: extractionFeedback = feedback
        }
    }

    func complete() {
        isComplete = true
        completedAt = Date()
        currentStageRaw = TraceStage.extraction.rawValue
        keyEvidenceAndUncertainties = reliability
        competingExplanation = alternatives
        reusableMentalModel = extraction
        if conclusion.isEmpty { conclusion = thesis }
        if transferQuestion.isEmpty {
            transferQuestion = "Where else might this mechanism appear, and what evidence would distinguish it from the main alternative?"
        }
    }
}

struct ReadingCheck: Codable, Equatable {
    enum Phase: String, Codable {
        case setup, before, reading, recall, after, complete
    }

    var phase: Phase = .setup
    var topic = ""
    var beforeQuestions: [String] = []
    var beforeAnswers = ["", ""]
    var beforeConfidence: Int?
    var recall = ""
    var afterQuestions: [String] = []
    var afterAnswers = ["", ""]
    var afterConfidence: Int?

    struct Review: Codable, Equatable {
        let date: Date
        let answer: String
        let remembered: Bool
    }
    var reviews: [Review]?

    func due(from completion: Date) -> Date {
        let intervals = [1, 3, 7, 14, 30, 60]
        let streak = reviews?.reversed().prefix(while: { $0.remembered }).count ?? 0
        let base = reviews?.last?.date ?? completion
        return Calendar.current.date(byAdding: .day, value: intervals[min(streak, intervals.count - 1)], to: base) ?? base
    }

    static func hasAttempt(_ answer: String) -> Bool {
        !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var recallQuestion: String {
        topic.isEmpty
            ? "What was the author’s main claim, and what evidence do you remember?"
            : "What was the author’s main claim about \(topic), and what evidence do you remember?"
    }

    var localBeforeQuestions: [String] {
        [
            "What do you expect to happen with \(topic)?",
            "What financial mechanism leads you to that expectation?"
        ]
    }

    var localAfterQuestions: [String] {
        guard beforeAnswers.allSatisfy(Self.hasAttempt) else {
            return [
                "What mechanism or reasoning connects the evidence to the author’s main claim?",
                "Which evidence did you find most convincing, and what remains uncertain?"
            ]
        }
        return [
            "How does the detail you recalled help explain what happened with \(topic)?",
            "How did your expectation about \(topic) change, and what evidence caused that shift?"
        ]
    }

    mutating func beginRecall() {
        switch phase {
        case .setup, .before, .reading: phase = .recall
        case .recall, .after, .complete: break
        }
    }

    mutating func startReading() {
        guard phase == .before, beforeAnswers.allSatisfy(Self.hasAttempt) else { return }
        phase = .reading
    }

    mutating func finish() {
        guard phase == .after, Self.hasAttempt(recall), afterAnswers.allSatisfy(Self.hasAttempt) else { return }
        phase = .complete
    }
}

@Model
final class DailyReflection {
    @Attribute(.unique) var dayKey: String
    var date: Date
    var text: String

    init(date: Date = Date(), text: String = "") {
        self.date = date
        dayKey = Self.key(for: date)
        self.text = text
    }

    static func key(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}

extension LearningCard {
    var reviewDate: Date? {
        guard isComplete else { return nil }
        return readingCheck?.due(from: completedAt ?? createdAt)
    }
}

@Model
final class ArticleNote {
    @Attribute(.unique) var reference: String
    var text: String

    init(reference: String, text: String) {
        self.reference = reference
        self.text = text
    }
}

struct ReadingAnchor: Codable, Equatable {
    struct Boundary: Codable, Equatable {
        let path: [Int]
        let offset: Int
        let length: Int
    }

    let start: Boundary
    let end: Boundary
}

@Model
final class ReadingSave {
    enum Kind: String {
        case opened, revisited, highlight, note, noteRemoved, claude, openAI, mockQuestion
        case recallStarted, recallCompleted, recallDiscarded, reviewed
        case traceStarted, traceStep, traceFeedback, traceCompleted

        var label: String {
            switch self {
            case .opened: "Opened article"
            case .revisited: "Revisited article"
            case .highlight: "Highlight"
            case .note: "Note"
            case .noteRemoved: "Removed article note"
            case .claude: "Asked Claude"
            case .openAI: "Asked OpenAI"
            case .mockQuestion: "Asked mock mentor"
            case .recallStarted: "Started recall"
            case .recallCompleted: "Completed recall"
            case .recallDiscarded: "Discarded recall draft"
            case .reviewed: "Reviewed from memory"
            case .traceStarted: "Started TRACE"
            case .traceStep: "Completed TRACE step"
            case .traceFeedback: "Received TRACE feedback"
            case .traceCompleted: "Saved TRACE card"
            }
        }

        var isQuestion: Bool { self == .claude || self == .openAI || self == .mockQuestion }

        var icon: String {
            switch self {
            case .opened: "book"
            case .revisited: "arrow.uturn.backward"
            case .highlight: "highlighter"
            case .note: "note.text"
            case .noteRemoved: "eraser"
            case .claude, .openAI, .mockQuestion: "bubble.left"
            case .recallStarted, .recallCompleted, .recallDiscarded: "bookmark"
            case .reviewed: "arrow.clockwise.circle"
            case .traceStarted, .traceStep, .traceFeedback, .traceCompleted: "brain.head.profile"
            }
        }
    }

    var kindRaw: String
    var reference: String
    var anchorData: Data
    var createdAt: Date
    var text: String
    var question: String
    var selectedPassage: String?
    var outcome: String?
    var remembered: Bool?
    var finishedAt: Date?
    var cardID: UUID?
    var traceStage: Int?

    var kind: Kind { Kind(rawValue: kindRaw) ?? .highlight }
    var anchor: ReadingAnchor? { try? JSONDecoder().decode(ReadingAnchor.self, from: anchorData) }

    init(
        kind: Kind, reference: String, anchor: ReadingAnchor? = nil,
        text: String = "", question: String = "", selectedPassage: String? = nil
    ) throws {
        kindRaw = kind.rawValue
        self.reference = reference
        anchorData = try anchor.map { try JSONEncoder().encode($0) } ?? Data()
        createdAt = .now
        self.text = text
        self.question = question
        self.selectedPassage = selectedPassage
    }

    static func sourceLabel(for reference: String) -> String {
        guard let url = URL(string: reference) else { return "Article" }
        let slug = url.lastPathComponent.replacingOccurrences(of: "-", with: " ")
        return slug.isEmpty || slug == "/" ? (url.host ?? "Article") : slug
    }
}

struct ArticleMetadata: Decodable {
    let title: String?
    let publisher: String?
    let author: String?
    let publishedAt: String?
    let canonicalURL: String?
    let section: String?
    let isArticle: Bool
}

@Model
final class ReviewedArticle {
    @Attribute(.unique) var reference: String
    var title: String?
    var publisher: String?
    var author: String?
    var publishedAt: String?
    var canonicalURL: String?
    var section: String?

    init(reference: String) {
        self.reference = reference
    }

    func update(with metadata: ArticleMetadata) {
        title = metadata.title ?? title
        publisher = metadata.publisher ?? publisher
        author = metadata.author ?? author
        publishedAt = metadata.publishedAt ?? publishedAt
        canonicalURL = metadata.canonicalURL ?? canonicalURL
        section = metadata.section ?? section
    }

    @MainActor
    static func find(reference: String, in context: ModelContext) throws -> ReviewedArticle? {
        var descriptor = FetchDescriptor<ReviewedArticle>(predicate: #Predicate { $0.reference == reference })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }
}
