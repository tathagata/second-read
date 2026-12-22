import SwiftData
import SwiftUI

struct ReadingCheckWorkspace: View {
    @Environment(\.modelContext) private var modelContext
    var mentor = MentorSettings()
    @State var check: ReadingCheck
    @State private var requestTask: Task<Void, Never>?
    @State private var questionError: String?
    @State private var saveError: String?

    let card: LearningCard
    let onDone: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(card.articleTitle.uppercased()).font(.caption.bold()).tracking(1.5).foregroundStyle(.secondary)
                HStack(spacing: 4) {
                    let steps: [ReadingCheck.Phase] = [.recall, .after, .complete]
                    ForEach(steps.indices, id: \.self) { i in
                        Capsule().fill(i <= (steps.firstIndex(of: check.phase) ?? 0) ? Color.teal : Color.secondary.opacity(0.18)).frame(height: 4)
                    }
                }
                switch check.phase {
                case .setup, .before, .reading, .recall: recall
                case .after: after
                case .complete: comparison
                }
                if let saveError { Text(saveError).font(.footnote).foregroundStyle(.red) }
            }
            .padding(22)
        }
        .background(Color.paper)
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: check) { _, _ in
            if check.phase != .complete { persistDraft() }
        }
        .onDisappear { requestTask?.cancel() }
    }

    private var recall: some View {
        VStack(alignment: .leading, spacing: 16) {
            phaseTitle("After reading", "Try this from memory before looking back.")
            answerField(check.recallQuestion, answer: $check.recall)
                .disabled(requestTask != nil)
            generationControl
                .disabled(!ReadingCheck.hasAttempt(check.recall))
        }
    }

    private var after: some View {
        VStack(alignment: .leading, spacing: 16) {
            phaseTitle("After reading", "Explain what you took from the article and where your thinking landed.")
            ForEach(check.afterQuestions.indices, id: \.self) { index in
                answerField(check.afterQuestions[index], answer: $check.afterAnswers[index])
            }
            confidencePicker($check.afterConfidence)
            Button("Save reading check") { finish() }
                .buttonStyle(.borderedProminent)
                .disabled(!check.afterAnswers.allSatisfy(ReadingCheck.hasAttempt))
        }
    }

    private var comparison: some View {
        VStack(alignment: .leading, spacing: 18) {
            phaseTitle("Reading check saved", "Review what you recalled and how you interpreted the evidence.")
            ReadingCheckComparison(check: check)
            Text("Your first review is due tomorrow.").font(.callout.bold())
            Button("Done", action: onDone).buttonStyle(.borderedProminent)
        }
    }

    private func phaseTitle(_ title: String, _ instruction: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(.largeTitle, design: .serif, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Text(instruction).foregroundStyle(.secondary)
        }
    }

    private func answerField(_ question: String, answer: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(question).font(.headline).fixedSize(horizontal: false, vertical: true)
            TextEditor(text: answer)
                .frame(minHeight: 90)
                .padding(5)
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.secondary.opacity(0.3)))
                .accessibilityLabel(question)
        }
    }

    private func confidencePicker(_ confidence: Binding<Int?>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Confidence (optional)").font(.caption).foregroundStyle(.secondary)
            Picker("Confidence", selection: confidence) {
                Text("Skip").tag(nil as Int?)
                ForEach(1...5, id: \.self) { value in Text("\(value)/5").tag(Optional(value)) }
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("Confidence from one to five, optional")
        }
    }

    private var generationControl: some View {
        VStack(alignment: .leading, spacing: 9) {
            if requestTask != nil {
                ProgressView("Preparing questions")
                Button("Cancel") { requestTask?.cancel() }
            } else {
                Button(mentor.canSendRemoteRequests ? "Generate two questions" : "Continue with on-device prompts") {
                    makeQuestions()
                }
                .buttonStyle(.borderedProminent)
            }

            if mentor.canSendRemoteRequests {
                Text("Shares your typed recall and any saved topic and earlier answers with \(mentor.choice.rawValue).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let questionError {
                Text(questionError).font(.footnote).foregroundStyle(.red)
                Button("Use on-device prompts") { applyQuestions(nil) }
            }
        }
    }

    private func makeQuestions() {
        guard requestTask == nil else { return }
        questionError = nil
        check.topic = check.topic.trimmingCharacters(in: .whitespacesAndNewlines)
        guard mentor.canSendRemoteRequests else {
            applyQuestions(nil)
            return
        }

        requestTask = Task { @MainActor in
            defer { requestTask = nil }
            do {
                let provider = try ProviderFactory.makeRemote(
                    choice: mentor.choice,
                    model: mentor.model.wrappedValue,
                    sharingConsent: mentor.canSendRemoteRequests
                )
                let questions = try await provider.readingQuestions(
                    topic: check.topic,
                    beforeAnswers: check.beforeAnswers,
                    recall: check.recall
                )
                try Task.checkCancellation()
                applyQuestions(questions)
            } catch {
                if !Task.isCancelled {
                    questionError = "\(mentor.choice.rawValue) couldn’t prepare questions. Check the connection in Settings or use on-device prompts."
                }
            }
        }
    }

    private func applyQuestions(_ questions: [String]?) {
        questionError = nil
        check.afterQuestions = questions ?? check.localAfterQuestions
        check.phase = .after
    }

    @discardableResult
    private func persistDraft() -> Bool {
        do {
            card.readingCheckData = try JSONEncoder().encode(check)
            try modelContext.save()
            saveError = nil
            return true
        } catch {
            saveError = "Your reading check couldn’t be saved. Try again."
            return false
        }
    }

    private func finish() {
        var completed = check
        completed.finish()
        guard completed.phase == .complete else { return }
        do {
            card.readingCheckData = try JSONEncoder().encode(completed)
            card.thesis = completed.recall
            card.causality = completed.afterAnswers[0]
            card.conclusion = completed.afterAnswers[1]
            if let confidence = completed.afterConfidence { card.confidence = confidence }
            card.isComplete = true
            card.completedAt = Date()
            let event = try ReadingSave(kind: .recallCompleted, reference: card.articleURL)
            event.cardID = card.id
            modelContext.insert(event)
            try modelContext.save()
            check = completed
            saveError = nil
        } catch {
            modelContext.rollback()
            saveError = "Your reading check couldn’t be saved. Try again."
        }
    }
}

struct ReadingCheckComparison: View {
    let check: ReadingCheck

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            compare("Evidence", before: check.beforeAnswers[0], after: check.afterAnswers[1])
            compare("Mechanism", before: check.beforeAnswers[1], after: check.afterAnswers[0])
            VStack(alignment: .leading, spacing: 4) {
                Text("What you recalled").font(.headline)
                Text(check.recall)
                Text("Check the claim and evidence against the article.").font(.caption).foregroundStyle(.secondary)
            }
            if let before = check.beforeConfidence, let after = check.afterConfidence {
                LabeledContent("Confidence", value: "\(before)/5 → \(after)/5")
            }
        }
        .textSelection(.enabled)
    }

    private func compare(_ title: String, before: String, after: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            if ReadingCheck.hasAttempt(before) {
                Text("Before").font(.caption).foregroundStyle(.secondary)
                Text(before)
                Text("After").font(.caption).foregroundStyle(.secondary)
            }
            Text(after)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.teal.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }
}
