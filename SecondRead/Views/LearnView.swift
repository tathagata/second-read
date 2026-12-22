import SwiftData
import SwiftUI

struct LearnView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var appState: AppState
    @Query(sort: \LearningCard.createdAt, order: .reverse) private var cards: [LearningCard]
    private var mentor = MentorSettings()

    @State private var workingAnswer = ""
    @State private var followUp = ""
    @State private var manualFeedback = ""
    @State private var isRequesting = false
    @State private var errorMessage: String?
    @State private var showingFinishSheet = false

    private var draft: LearningCard? { cards.first(where: { !$0.isComplete && $0.readingCheckData == nil }) }
    private var choice: ProviderChoice { mentor.choice }
    private var needsConsent: Bool { mentor.usesRemoteProvider && !mentor.canSendRemoteRequests }

    var body: some View {
        NavigationStack {
            Group {
                if let draft {
                    workspace(for: draft)
                } else {
                    startView
                }
            }
            .navigationTitle("TRACE")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        appState.selectedTab = .read
                        dismiss()
                    } label: {
                        Label("Article", systemImage: "book")
                    }
                }
            }
        }
    }

    private var startView: some View {
        ContentUnavailableView {
            Label("Start a close read", systemImage: "brain.head.profile")
        } description: {
            Text("TRACE turns your interpretation—not publisher text—into a five-step learning exercise.")
        } actions: {
            Button("Start from current article") { startSession() }
                .buttonStyle(.borderedProminent)
        }
    }

    @ViewBuilder
    private func workspace(for card: LearningCard) -> some View {
        let stage = card.currentStage
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                articleHeader(card)
                stageStrip(current: stage)

                VStack(alignment: .leading, spacing: 10) {
                    Text("\(stage.letter) — \(stage.title)")
                        .font(.headline)
                        .foregroundStyle(.indigo)
                    Text(stage.question)
                        .font(.title3.weight(.semibold))
                    Text("Answer first. Mentor feedback stays locked until you attempt the question.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                TextEditor(text: $workingAnswer)
                    .frame(minHeight: 150)
                    .padding(8)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.secondary.opacity(0.2)))
                    .onChange(of: workingAnswer) { _, newValue in
                        card.setAnswer(newValue, for: stage)
                        try? modelContext.save()
                    }

                if choice == .manual {
                    manualMode(card: card, stage: stage)
                } else if !card.feedback(for: stage).isEmpty {
                    feedbackPanel(card: card, stage: stage)
                } else {
                    Button {
                        Task { await requestFeedback(card: card, stage: stage, followUp: nil) }
                    } label: {
                        if isRequesting {
                            ProgressView().frame(maxWidth: .infinity)
                        } else {
                            Label("Get mentor feedback", systemImage: "sparkles")
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(workingAnswer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isRequesting || needsConsent)

                }

                if needsConsent {
                    Label("Allow sharing with \(choice.rawValue) in Settings before sending your answer.", systemImage: "hand.raised")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }

                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .foregroundStyle(.red)
                }
            }
            .padding()
        }
        .onAppear { workingAnswer = card.answer(for: stage) }
        .onChange(of: card.currentStageRaw) { _, _ in
            workingAnswer = card.answer(for: card.currentStage)
            followUp = ""
            manualFeedback = card.feedback(for: card.currentStage)
            errorMessage = nil
        }
        .sheet(isPresented: $showingFinishSheet) {
            FinishCardView(card: card) {
                card.complete()
                guard saveActivity(.traceCompleted, card: card) else { return }
                showingFinishSheet = false
                appState.selectedTab = .knowledge
                dismiss()
            }
        }
    }

    private func articleHeader(_ card: LearningCard) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(card.articleTitle.isEmpty ? "Untitled article" : card.articleTitle)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
            Text(card.articleURL)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.indigo.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }

    private func stageStrip(current: TraceStage) -> some View {
        HStack {
            ForEach(TraceStage.allCases) { stage in
                VStack(spacing: 4) {
                    Text(stage.letter)
                        .font(.caption.bold())
                        .frame(width: 30, height: 30)
                        .background(stage.rawValue <= current.rawValue ? Color.indigo : Color.secondary.opacity(0.15))
                        .foregroundStyle(stage.rawValue <= current.rawValue ? .white : .secondary)
                        .clipShape(Circle())
                    Text(stage.title)
                        .font(.system(size: 9))
                        .lineLimit(1)
                }
                if stage != .extraction { Spacer(minLength: 4) }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func feedbackPanel(card: LearningCard, stage: TraceStage) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(choice.rawValue, systemImage: "sparkles")
                .font(.headline)
            Text(card.feedback(for: stage))
                .textSelection(.enabled)

            TextField("Ask a follow-up", text: $followUp, axis: .vertical)
                .textFieldStyle(.roundedBorder)
            Button("Ask follow-up") {
                Task { await requestFeedback(card: card, stage: stage, followUp: followUp) }
            }
            .disabled(followUp.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isRequesting || needsConsent)

            Button(stage == .extraction ? "Review and save card" : "Continue") {
                advance(card: card, stage: stage)
            }
            .buttonStyle(.borderedProminent)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding()
        .background(Color.indigo.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }

    private func manualMode(card: LearningCard, stage: TraceStage) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Manual self-review", systemImage: "pencil.and.outline")
                .font(.headline)
            Text("Stress-test your answer: separate facts from inference, name an alternative, and write what evidence could prove you wrong.")
                .font(.callout)
            TextEditor(text: $manualFeedback)
                .frame(minHeight: 100)
                .padding(8)
                .background(.background, in: RoundedRectangle(cornerRadius: 10))
                .onChange(of: manualFeedback) { _, value in
                    card.setFeedback(value, for: stage)
                    try? modelContext.save()
                }
            Button(stage == .extraction ? "Review and save card" : "Continue") {
                if card.feedback(for: stage).isEmpty {
                    card.setFeedback("Completed in manual mode.", for: stage)
                }
                advance(card: card, stage: stage)
            }
            .buttonStyle(.borderedProminent)
            .disabled(workingAnswer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding()
        .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }

    private func startSession() {
        let card = LearningCard(articleTitle: appState.currentArticleTitle, articleURL: appState.currentArticleURL)
        modelContext.insert(card)
        guard saveActivity(.traceStarted, card: card) else { return }
        workingAnswer = ""
    }

    private func advance(card: LearningCard, stage: TraceStage) {
        card.setAnswer(workingAnswer, for: stage)
        if let next = TraceStage(rawValue: stage.rawValue + 1) { card.currentStage = next }
        guard saveActivity(.traceStep, card: card, stage: stage) else { return }
        if stage == .extraction { showingFinishSheet = true }
    }

    private func saveActivity(_ kind: ReadingSave.Kind, card: LearningCard, stage: TraceStage? = nil) -> Bool {
        do {
            try addActivity(kind, card: card, stage: stage)
            try modelContext.save()
            return true
        } catch {
            modelContext.rollback()
            errorMessage = "Couldn’t save your TRACE progress."
            return false
        }
    }

    private func addActivity(_ kind: ReadingSave.Kind, card: LearningCard, stage: TraceStage?) throws {
        let event = try ReadingSave(kind: kind, reference: card.articleURL)
        event.cardID = card.id
        event.traceStage = stage?.rawValue
        modelContext.insert(event)
    }

    @MainActor
    private func requestFeedback(card: LearningCard, stage: TraceStage, followUp: String?) async {
        guard !isRequesting else { return }
        isRequesting = true
        errorMessage = nil
        defer { isRequesting = false }
        do {
            let provider = try ProviderFactory.make(
                choice: choice,
                model: mentor.model.wrappedValue,
                sharingConsent: mentor.canSendRemoteRequests
            )
            let result = try await provider.feedback(for: MentorRequest(stage: stage, question: stage.question, answer: workingAnswer, followUp: followUp))
            if let followUp, !followUp.isEmpty {
                card.followUpNotes += "\nQ: \(followUp)\nA: \(result)\n"
                card.setFeedback(card.feedback(for: stage) + "\n\nFollow-up\n" + result, for: stage)
                self.followUp = ""
            } else {
                card.setFeedback(result, for: stage)
            }
            try addActivity(.traceFeedback, card: card, stage: stage)
            try modelContext.save()
        } catch is CancellationError {
            errorMessage = "The request was cancelled."
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct FinishCardView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var card: LearningCard
    let onSave: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("Make the learning card useful tomorrow") {
                    TextField("Financial concepts learned", text: $card.financialConcepts, axis: .vertical)
                    TextField("My conclusion", text: $card.conclusion, axis: .vertical)
                    TextField("What would change my mind?", text: $card.changeMyMind, axis: .vertical)
                    TextField("Transfer question", text: $card.transferQuestion, axis: .vertical)
                }
                Section("Confidence") {
                    Stepper("\(card.confidence) / 5", value: $card.confidence, in: 1...5)
                }
                Section {
                    Text("The card already includes your TRACE answers. You can edit every field later in Knowledge.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Finish session")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Back") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { onSave() } }
            }
        }
    }
}
