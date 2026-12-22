import Foundation

struct ExportCard: Codable {
    let articleTitle: String
    let articleURL: String
    let date: Date
    let centralThesis: String
    let financialConcepts: String
    let keyEvidenceAndUncertainties: String
    let competingExplanation: String
    let causalMechanism: String
    let reusableMentalModel: String
    let conclusion: String
    let confidence: Int
    let changeMyMind: String
    let transferQuestion: String
    let readingCheck: ReadingCheck?
}

struct ExportReflection: Codable {
    let date: Date
    let text: String
}

struct LearningExport: Codable {
    let exportedAt: Date
    let cards: [ExportCard]
    let reflections: [ExportReflection]
}

enum ExportService {
    static func makeData(cards: [LearningCard], reflections: [DailyReflection]) throws -> Data {
        let payload = LearningExport(
            exportedAt: Date(),
            cards: cards.filter(\.isComplete).map {
                ExportCard(
                    articleTitle: $0.articleTitle,
                    articleURL: $0.articleURL,
                    date: $0.completedAt ?? $0.createdAt,
                    centralThesis: $0.thesis,
                    financialConcepts: $0.financialConcepts,
                    keyEvidenceAndUncertainties: $0.keyEvidenceAndUncertainties,
                    competingExplanation: $0.competingExplanation,
                    causalMechanism: $0.causality,
                    reusableMentalModel: $0.reusableMentalModel,
                    conclusion: $0.conclusion,
                    confidence: $0.confidence,
                    changeMyMind: $0.changeMyMind,
                    transferQuestion: $0.transferQuestion,
                    readingCheck: $0.readingCheck
                )
            },
            reflections: reflections.map { ExportReflection(date: $0.date, text: $0.text) }
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(payload)
    }

    static func writeTemporaryFile(cards: [LearningCard], reflections: [DailyReflection]) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("second-read-export.json")
        try makeData(cards: cards, reflections: reflections).write(to: url, options: .atomic)
        return url
    }
}
