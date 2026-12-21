import Charts
import SwiftUI
import KindlingCore

/// The Stats window. One accent (Ember's color), one corner radius (12),
/// numbers first, then a few charts that each answer one question:
/// how much, when, and how you're doing.
struct StatsView: View {
    @ObservedObject var pet: PetModel
    @ObservedObject var history: HistoryStore
    @State private var period: DictationLog.Period = .week
    @State private var picked: Date?

    private var accent: Color { Color(hex: EmberColors.ramp(pet.settings.palette).b) }
    private var log: DictationLog { history.log }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                headline
                if log.dictationCount == 0 {
                    empty
                } else {
                    wordsChart
                    HStack(alignment: .top, spacing: 14) {
                        whenYouTalk
                        yourDictations
                    }
                    ember
                }
            }
            .padding(24)
        }
        .frame(width: 640, height: 700)
        .tint(accent)
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center) {
            Text("Stats").font(.system(size: 22, weight: .semibold))
            Spacer()
            Picker("", selection: $period) {
                ForEach(DictationLog.Period.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 220)
        }
    }

    /// The four numbers people look for first.
    private var headline: some View {
        HStack(alignment: .top, spacing: 0) {
            big(log.totalWords.formatted(), "words dictated")
            big(ProgressMoments.duration(minutes: log.minutesSaved), "saved vs typing")
            big("\(log.wordsPerMinute)", "words per minute")
            big("\(log.streak())", log.longestStreak() > log.streak() ? "day streak · best \(log.longestStreak())" : "day streak")
        }
    }

    private func big(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 28, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
            Text(label).font(.system(size: 12)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Words over time

    private var wordsChart: some View {
        let bars = log.bars(period)
        let total = bars.reduce(0) { $0 + $1.words }
        let unit: Calendar.Component = period == .year ? .month : .day
        let selected = picked.flatMap { p in bars.first { Calendar.current.isDate($0.start, equalTo: p, toGranularity: unit) } }
        return panel {
            HStack(alignment: .firstTextBaseline) {
                Text(selected.map { "\($0.words.formatted()) words" } ?? "\(total.formatted()) words")
                    .font(.system(size: 15, weight: .semibold)).monospacedDigit()
                Text(selected.map { label(for: $0.start) } ?? periodLabel)
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                Spacer()
            }
            Chart(bars) { bar in
                BarMark(x: .value("When", bar.start, unit: unit), y: .value("Words", bar.words))
                    .cornerRadius(3)
                    .foregroundStyle(bar.isCurrent || selected?.start == bar.start
                                     ? AnyShapeStyle(accent.gradient)
                                     : AnyShapeStyle(Color.primary.opacity(0.16)))
            }
            .chartXSelection(value: $picked)
            .chartYScale(domain: 0...max(10, bars.map(\.words).max() ?? 0))
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine().foregroundStyle(Color.primary.opacity(0.06))
                    AxisValueLabel().font(.system(size: 10)).foregroundStyle(Color.secondary)
                }
            }
            .chartXAxis {
                switch period {
                case .week:
                    AxisMarks(values: .stride(by: .day)) { _ in
                        AxisValueLabel(format: .dateTime.weekday(.abbreviated), centered: true)
                            .font(.system(size: 10)).foregroundStyle(Color.secondary)
                    }
                case .month:
                    AxisMarks(values: .stride(by: .day, count: 7)) { _ in
                        AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                            .font(.system(size: 10)).foregroundStyle(Color.secondary)
                    }
                case .year:
                    AxisMarks(values: .stride(by: .month)) { _ in
                        AxisValueLabel(format: .dateTime.month(.narrow), centered: true)
                            .font(.system(size: 10)).foregroundStyle(Color.secondary)
                    }
                }
            }
            .frame(height: 180)
            .animation(.easeOut(duration: 0.25), value: period)
        }
    }

    private var periodLabel: String {
        switch period {
        case .week: return "last 7 days"
        case .month: return "last 30 days"
        case .year: return "last 12 months"
        }
    }

    private func label(for date: Date) -> String {
        period == .year ? date.formatted(.dateTime.month(.wide).year())
                        : date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }

    // MARK: When you talk

    private var whenYouTalk: some View {
        let hours = log.wordsByHour
        let busiest = log.busiestHour
        return panel {
            Text("When you talk").font(.system(size: 13, weight: .semibold))
            Text(busiest.map { "Most around \(hourName($0))" } ?? "")
                .font(.system(size: 12)).foregroundStyle(.secondary)
            Chart(Array(hours.enumerated()), id: \.offset) { hour, words in
                BarMark(x: .value("Hour", hour), y: .value("Words", words), width: .ratio(0.7))
                    .cornerRadius(2)
                    .foregroundStyle(hour == busiest ? AnyShapeStyle(accent) : AnyShapeStyle(Color.primary.opacity(0.16)))
            }
            .chartYAxis(.hidden)
            .chartXScale(domain: -0.5...23.5)
            .chartXAxis {
                AxisMarks(values: [0, 6, 12, 18, 23]) { value in
                    AxisValueLabel {
                        if let h = value.as(Int.self) { Text(h == 23 ? "11 PM" : hourName(h)) }
                    }
                    .font(.system(size: 10)).foregroundStyle(Color.secondary)
                }
            }
            .frame(height: 96)
        }
        .frame(maxWidth: .infinity)
    }

    private func hourName(_ h: Int) -> String {
        var c = DateComponents(); c.hour = h
        let date = Calendar.current.date(from: c) ?? Date()
        return date.formatted(.dateTime.hour())
    }

    // MARK: Your dictations

    private var yourDictations: some View {
        panel {
            Text("Your dictations").font(.system(size: 13, weight: .semibold))
            VStack(spacing: 9) {
                row("Dictations", log.dictationCount.formatted())
                row("Average length", "\(log.averageDictation) words")
                row("Longest", "\(log.longestDictation.formatted()) words")
                row("Days active", "\(log.days.count)")
            }
            .padding(.top, 4)
        }
        .frame(width: 230)
    }

    private func row(_ name: String, _ value: String) -> some View {
        HStack {
            Text(name).font(.system(size: 12)).foregroundStyle(.secondary)
            Spacer()
            Text(value).font(.system(size: 13, weight: .medium, design: .rounded)).monospacedDigit()
        }
    }

    // MARK: Ember

    private var ember: some View {
        let words = pet.settings.wordsDictated
        let level = PetGrowth.level(forWords: words)
        return panel {
            HStack(alignment: .center, spacing: 14) {
                EmberView(model: pet, size: 54, moodOverride: .idle)
                    .frame(width: 54, height: 54)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Ember · Level \(level)").font(.system(size: 13, weight: .semibold))
                        Spacer()
                        Text(PetGrowth.wordsToNextLevel(from: words).map { "\($0.formatted()) words to level \(level + 1)" } ?? "Top level reached")
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                    ProgressView(value: ProgressMoments.levelProgress(words: words))
                        .progressViewStyle(.linear).tint(accent)
                }
            }
        }
    }

    // MARK: Empty and building blocks

    private var empty: some View {
        panel {
            VStack(spacing: 8) {
                Image(systemName: "waveform").font(.system(size: 26)).foregroundStyle(accent)
                Text("Nothing to show yet").font(.system(size: 14, weight: .semibold))
                Text("Hold Fn + left Control and talk. Your numbers and charts fill in from your first dictation.")
                    .font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .frame(maxWidth: 320)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 40)
        }
    }

    private func panel<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) { content() }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.035)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.5))
    }
}
