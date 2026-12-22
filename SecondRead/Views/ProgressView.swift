import SwiftData
import SwiftUI

struct ProgressDashboardView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \LearningCard.createdAt) private var cards: [LearningCard]
    @Query(sort: \DailyReflection.date) private var reflections: [DailyReflection]
    @State private var reflectionText = ""
    @State private var showingReview = false

    private var completeCards: [LearningCard] { cards.filter(\.isComplete) }
    private var experimentStart: Date { cards.first?.createdAt ?? Date() }
    private var experimentDay: Int {
        max(1, min(7, (Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: experimentStart), to: Calendar.current.startOfDay(for: Date())).day ?? 0) + 1))
    }
    private var completedDays: Int {
        Set(completeCards.map { Calendar.current.startOfDay(for: $0.completedAt ?? $0.createdAt) }).count
    }
    private var conceptCount: Int {
        completeCards.flatMap { $0.financialConcepts.split(separator: ",") }.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count
    }
    private var mentalModelCount: Int { completeCards.filter { !$0.reusableMentalModel.isEmpty }.count }
    private var averageConfidence: Double {
        guard !completeCards.isEmpty else { return 0 }
        return Double(completeCards.reduce(0) { $0 + $1.confidence }) / Double(completeCards.count)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    experimentHeader
                    metricsGrid
                    reflectionCard
                    reviewCard
                    if !reflections.isEmpty { reflectionHistory }
                }
                .padding()
            }
            .navigationTitle("Seven-day experiment")
            .sheet(isPresented: $showingReview) { DaySevenReviewView(cards: completeCards) }
            .onAppear { loadTodayReflection() }
        }
    }

    private var experimentHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Day \(experimentDay)").font(.largeTitle.bold())
                Text("of 7").font(.headline).foregroundStyle(.secondary)
                Spacer()
                Text("\(completedDays) days learned")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.indigo)
            }
            SwiftUI.ProgressView(value: Double(experimentDay), total: 7)
                .tint(.indigo)
            Text("Progress counts active explanation and reflection, not articles consumed.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
        .background(Color.indigo.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
    }

    private var metricsGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            metric("Sessions", value: "\(completeCards.count)", icon: "checkmark.circle")
            metric("Concepts", value: "\(conceptCount)", icon: "lightbulb")
            metric("Mental models", value: "\(mentalModelCount)", icon: "point.3.connected.trianglepath.dotted")
            metric("Misconceptions", value: "\(completeCards.reduce(0) { $0 + $1.misconceptionsCorrected })", icon: "arrow.triangle.2.circlepath")
            metric("Reflections", value: "\(reflections.filter { !$0.text.isEmpty }.count)", icon: "text.bubble")
            metric("Avg confidence", value: averageConfidence == 0 ? "—" : String(format: "%.1f/5", averageConfidence), icon: "gauge.with.dots.needle.50percent")
        }
    }

    private func metric(_ title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title2.bold())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14))
    }

    private var reflectionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Daily reflection").font(.headline)
            Text("What can I explain today that I could not explain yesterday?")
                .font(.title3.weight(.semibold))
            TextEditor(text: $reflectionText)
                .frame(minHeight: 110)
                .padding(8)
                .background(.background, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.secondary.opacity(0.2)))
            Button("Save reflection") { saveReflection() }
                .buttonStyle(.borderedProminent)
                .disabled(reflectionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding()
        .background(Color.blue.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
    }

    private var reviewCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Day-seven transfer test", systemImage: "graduationcap")
                .font(.headline)
            Text(experimentDay >= 7
                 ? "Use unfamiliar situations to test whether your mental models transfer."
                 : "Unlocks on day seven. The test is generated from your original answers and learning cards.")
                .font(.callout)
            Button(experimentDay >= 7 ? "Begin review" : "Preview review format") { showingReview = true }
                .buttonStyle(.bordered)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
    }

    private var reflectionHistory: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Reflection history").font(.headline)
            ForEach(reflections.reversed()) { reflection in
                VStack(alignment: .leading, spacing: 4) {
                    Text(reflection.date, style: .date).font(.caption).foregroundStyle(.secondary)
                    Text(reflection.text)
                }
                .padding(.vertical, 5)
            }
        }
    }

    private func loadTodayReflection() {
        reflectionText = reflections.first(where: { $0.dayKey == DailyReflection.key(for: Date()) })?.text ?? ""
    }

    private func saveReflection() {
        if let existing = reflections.first(where: { $0.dayKey == DailyReflection.key(for: Date()) }) {
            existing.text = reflectionText
        } else {
            modelContext.insert(DailyReflection(text: reflectionText))
        }
        try? modelContext.save()
    }
}

private struct DaySevenReviewView: View {
    @Environment(\.dismiss) private var dismiss
    let cards: [LearningCard]
    @State private var answers = Array(repeating: "", count: 5)

    private var questions: [String] {
        var generated = cards.prefix(5).map { card in
            let model = card.reusableMentalModel.isEmpty ? card.extraction : card.reusableMentalModel
            return "A different business faces a similar decision. Apply “\(model)” and name one observation that would make the analogy fail."
        }
        if generated.isEmpty {
            generated = [
                "A company reports higher profit while cash flow falls. List two explanations and the evidence that would distinguish them.",
                "Interest rates rise by two percentage points. Trace one direct and one second-order effect on a leveraged business.",
                "A forecast has been accurate twice. What base-rate and calibration evidence would you need before trusting it?"
            ]
        }
        return generated
    }

    var body: some View {
        NavigationStack {
            List(Array(questions.enumerated()), id: \.offset) { index, question in
                VStack(alignment: .leading, spacing: 10) {
                    Text("Transfer question \(index + 1)").font(.caption.bold()).foregroundStyle(.indigo)
                    Text(question).font(.headline)
                    TextEditor(text: $answers[index])
                        .frame(minHeight: 90)
                        .padding(6)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.2)))
                }
                .padding(.vertical, 6)
            }
            .navigationTitle("Seven-day review")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
