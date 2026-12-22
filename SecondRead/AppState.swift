import Foundation
import SwiftUI

struct RadarSource: Identifiable, Equatable {
    let id: String
    let name: String
    let purpose: String
    let systemImage: String
    let url: URL
}

enum RadarCatalog {
    static let sources = [
        RadarSource(
            id: "barrons",
            name: "Barron’s",
            purpose: "Investing analysis",
            systemImage: "chart.bar.xaxis",
            url: URL(string: "https://www.barrons.com")!
        ),
        RadarSource(
            id: "financial-times",
            name: "Financial Times",
            purpose: "Global markets",
            systemImage: "globe.europe.africa",
            url: URL(string: "https://www.ft.com")!
        ),
        RadarSource(
            id: "yahoo-finance",
            name: "Yahoo Finance",
            purpose: "Market data & news",
            systemImage: "chart.line.uptrend.xyaxis",
            url: URL(string: "https://finance.yahoo.com")!
        ),
        RadarSource(
            id: "wall-street-journal",
            name: "The Wall Street Journal",
            purpose: "Companies & policy",
            systemImage: "building.columns",
            url: URL(string: "https://www.wsj.com")!
        )
    ]

    static func source(for url: URL) -> RadarSource? {
        guard let host = url.host?.lowercased() else { return nil }
        return sources.first { source in
            guard let sourceHost = source.url.host?.lowercased() else { return false }
            let baseHost = sourceHost.hasPrefix("www.") ? String(sourceHost.dropFirst(4)) : sourceHost
            return host == baseHost || host == "www.\(baseHost)" || host.hasSuffix(".\(baseHost)")
        }
    }

    static func next(after source: RadarSource?, completed: Set<String>) -> RadarSource? {
        let startIndex = source.flatMap { current in sources.firstIndex(of: current).map { $0 + 1 } } ?? 0
        return sources.dropFirst(startIndex).first { !completed.contains($0.id) }
            ?? sources.prefix(startIndex).first { !completed.contains($0.id) }
    }
}

@MainActor
final class AppState: ObservableObject {
    enum Tab: Hashable {
        case radar
        case read
        case learn
        case knowledge
        case progress
    }

    @Published var selectedTab: Tab = .radar
    @Published var currentArticleTitle = "Yahoo Finance"
    @Published var currentArticleURL = "https://finance.yahoo.com"
    @Published private(set) var completedRadarSourceIDs: Set<String>

    private let defaults: UserDefaults
    private static let radarDayKey = "radarDayKey"
    private static let radarCompletedKey = "radarCompletedSourceIDs"

    init(defaults: UserDefaults = .standard, now: Date = Date()) {
        self.defaults = defaults
        let today = Self.dayKey(for: now)
        if defaults.string(forKey: Self.radarDayKey) == today {
            completedRadarSourceIDs = Set(defaults.stringArray(forKey: Self.radarCompletedKey) ?? [])
        } else {
            completedRadarSourceIDs = []
            defaults.set(today, forKey: Self.radarDayKey)
            defaults.removeObject(forKey: Self.radarCompletedKey)
        }
    }

    func markRadarSourceScanned(_ source: RadarSource) -> RadarSource? {
        completedRadarSourceIDs.insert(source.id)
        persistRadarProgress()
        return RadarCatalog.next(after: source, completed: completedRadarSourceIDs)
    }

    func resetRadar() {
        completedRadarSourceIDs = []
        defaults.set(Self.dayKey(for: Date()), forKey: Self.radarDayKey)
        persistRadarProgress()
    }

    private func persistRadarProgress() {
        defaults.set(Array(completedRadarSourceIDs).sorted(), forKey: Self.radarCompletedKey)
    }

    private static func dayKey(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}

struct MentorSettings: DynamicProperty {
    @AppStorage("providerChoice") private var choiceRaw = ProviderChoice.mock.rawValue
    @AppStorage("openAIModel") private var openAIModel = OpenAIProvider.defaultModel
    @AppStorage("anthropicModel") private var anthropicModel = AnthropicProvider.defaultModel
    @AppStorage("aiSharingConsent") private var openAIConsent = false
    @AppStorage("anthropicSharingConsent") private var anthropicConsent = false

    var choice: ProviderChoice { ProviderChoice(rawValue: choiceRaw) ?? .mock }
    var choiceBinding: Binding<ProviderChoice> {
        Binding(get: { choice }, set: { choiceRaw = $0.rawValue })
    }
    var model: Binding<String> { choice == .anthropic ? $anthropicModel : $openAIModel }
    var consent: Binding<Bool> { choice == .anthropic ? $anthropicConsent : $openAIConsent }

    var usesRemoteProvider: Bool { choice.keychainAccount != nil }
    var canSendRemoteRequests: Bool { usesRemoteProvider && consent.wrappedValue }
}
