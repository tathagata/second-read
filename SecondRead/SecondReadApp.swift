import SwiftData
import SwiftUI

@main
struct SecondReadApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(appState)
        }
        .modelContainer(for: [LearningCard.self, DailyReflection.self, ArticleNote.self, ReadingSave.self, ReviewedArticle.self])
    }
}
