import SwiftData
import SwiftUI

struct RadarView: View {
    @EnvironmentObject private var appState: AppState
    @Query private var cards: [LearningCard]
    @ObservedObject var browser: BrowserModel
    @State private var showingSettings = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(Date.now.formatted(.dateTime.weekday(.wide).month().day()).uppercased())
                        .font(.caption.bold()).tracking(2)
                    Text("Second Read").font(.system(.largeTitle, design: .serif, weight: .black))
                    TimelineView(.periodic(from: .now, by: 60)) { time in
                        let due = cards.filter { ($0.reviewDate ?? .distantFuture) <= time.date }.count
                        Button {
                            appState.selectedTab = due > 0 ? .knowledge : .read
                        } label: {
                            VStack(alignment: .leading, spacing: 14) {
                                Label(due > 0 ? "RECALL" : "TODAY’S PRACTICE", systemImage: "bookmark.fill")
                                    .font(.caption.bold()).tracking(1).foregroundStyle(.mint)
                                Text(due > 0 ? "\(due) ready to revisit" : "What do you expect to learn?")
                                    .font(.system(.title, design: .serif, weight: .medium))
                                Text(due > 0 ? "Recall an idea before checking your notes." : "Choose a story. Make a prediction. Come back to it from memory.")
                                    .font(.callout)
                                HStack {
                                    Text(due > 0 ? "Review now" : "Open reader").bold()
                                    Spacer()
                                    Image(systemName: "arrow.right")
                                }
                            }
                            .multilineTextAlignment(.leading)
                            .padding(22).foregroundStyle(.white).background(Color.ink, in: RoundedRectangle(cornerRadius: 18))
                        }.buttonStyle(.plain)
                    }
                    Text("THE READING LIST").font(.caption.bold()).tracking(1.5)
                    VStack(spacing: 0) {
                        ForEach(RadarCatalog.sources) { source in
                            sourceTile(source)
                        }
                    }
                    scanStatus
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color.paper)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape") { showingSettings = true }
                        .labelStyle(.iconOnly)
                }
            }
            .sheet(isPresented: $showingSettings) { SettingsView() }
        }
    }

    private func sourceTile(_ source: RadarSource) -> some View {
        let scanned = appState.completedRadarSourceIDs.contains(source.id)
        return Button {
            appState.currentArticleTitle = source.name
            appState.currentArticleURL = source.url.absoluteString
            browser.openSource(source)
            appState.selectedTab = .read
        } label: {
            VStack(spacing: 0) {
                Divider()
                HStack(spacing: 16) {
                    Text(String(format: "%02d", (RadarCatalog.sources.firstIndex(of: source) ?? 0) + 1))
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(source.name).font(.system(.title3, design: .serif, weight: .bold))
                        Text(source.purpose).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: scanned ? "checkmark.circle.fill" : "arrow.up.right")
                }.padding(.vertical, 14)
            }.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(scanned ? "Scanned today" : "Not scanned today")
        .accessibilityHint("Opens the publisher in Read.")
    }

    @ViewBuilder
    private var scanStatus: some View {
        let count = appState.completedRadarSourceIDs.count
        if count == RadarCatalog.sources.count {
            HStack {
                Label("Daily scan complete", systemImage: "checkmark.circle")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Scan again") { appState.resetRadar() }
            }
            .font(.subheadline)
        } else if count > 0 {
            Text("\(count) of \(RadarCatalog.sources.count) scanned today")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
