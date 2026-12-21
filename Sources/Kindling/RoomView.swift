import SwiftUI
import KindlingCore

/// Ember's Room: change how Ember looks and behaves, and see it grow.
struct RoomView: View {
    @ObservedObject var model: PetModel
    @ObservedObject var history: HistoryStore

    var body: some View {
        let level = model.growthLevel
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header(level: level)
                section("Color") {
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(38), spacing: 8), count: 5), alignment: .leading, spacing: 8) {
                        ForEach(PetSettings.Palette.allCases, id: \.self) { p in
                            swatch(p, locked: PetGrowth.unlockLevel(p) > level)
                        }
                    }
                }
                section("Wear") {
                    chips(PetSettings.Accessory.allCases, selected: model.settings.accessory, level: level,
                          unlock: PetGrowth.unlockLevel, title: \.title) { a in
                        var s = model.settings; s.accessory = a; return s
                    } pick: { model.settings.accessory = $0 }
                }
                section("Keep nearby") {
                    chips(PetSettings.Trinket.allCases, selected: model.settings.trinket, level: level,
                          unlock: PetGrowth.unlockLevel, title: \.title) { t in
                        var s = model.settings; s.trinket = t; return s
                    } pick: { model.settings.trinket = $0 }
                }
                section("Effect") {
                    chips(PetSettings.Effect.allCases, selected: model.settings.effect, level: level,
                          unlock: PetGrowth.unlockLevel, title: \.title) { e in
                        var s = model.settings; s.effect = e; return s
                    } pick: { model.settings.effect = $0 }
                }
                section("On screen") {
                    VStack(alignment: .leading, spacing: 10) {
                        Picker("Show Ember", selection: $model.settings.presence) {
                            ForEach(PetSettings.Presence.allCases, id: \.self) { Text($0.title).tag($0) }
                        }
                        Picker("Size", selection: $model.settings.size) {
                            ForEach(PetSettings.Size.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        Toggle("Show the listening bar at the bottom of the screen", isOn: $model.settings.showListeningBar)
                        Toggle("Open Kindling when you log in", isOn: Binding(
                            get: { LoginItem.isOn }, set: { LoginItem.set($0); model.objectWillChange.send() }))
                        snoozeRow
                    }
                }
            }
            .padding(24)
        }
        .frame(width: 460, height: 620)
    }

    private func header(level: Int) -> some View {
        HStack(spacing: 18) {
            EmberView(model: model, size: 96, moodOverride: .idle)
                .background(RoundedRectangle(cornerRadius: 16).fill(Color.primary.opacity(0.05)))
            VStack(alignment: .leading, spacing: 6) {
                Text("Ember").font(.title2.weight(.semibold))
                Text("Level \(level)  ·  \(model.settings.wordsDictated.formatted()) words")
                    .foregroundStyle(.secondary)
                HStack(spacing: 14) {
                    stat("\(history.log.streak())", "day streak")
                    stat("\(history.log.wordsPerMinute)", "words/min")
                    stat("\(history.log.minutesSaved)", "min saved")
                }
                if let toGo = PetGrowth.wordsToNextLevel(from: model.settings.wordsDictated) {
                    let lo = PetGrowth.thresholds[level - 1], hi = PetGrowth.thresholds[level]
                    ProgressView(value: Double(model.settings.wordsDictated - lo), total: Double(hi - lo))
                    Text("\(toGo.formatted()) words to level \(level + 1). New things unlock as Ember grows.")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Fully grown. Everything is unlocked.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(.system(.headline, design: .rounded))
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(.secondary).tracking(0.6)
            content()
        }
    }

    private func swatch(_ p: PetSettings.Palette, locked: Bool) -> some View {
        let ramp = EmberColors.ramp(p)
        return Button {
            if !locked { model.settings.palette = p }
        } label: {
            ZStack {
                Circle().fill(LinearGradient(colors: [Color(hex: ramp.d), Color(hex: ramp.b)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 30, height: 30)
                    .opacity(locked ? 0.35 : 1)
                if locked { Image(systemName: "lock.fill").font(.system(size: 10)).foregroundStyle(.secondary) }
            }
            .overlay(Circle().strokeBorder(Color.accentColor, lineWidth: model.settings.palette == p ? 2.5 : 0).padding(-4))
        }
        .buttonStyle(.plain)
        .help(locked ? "\(p.title) unlocks at level \(PetGrowth.unlockLevel(p))" : p.title)
    }

    private func chips<Item: Hashable>(_ items: [Item], selected: Item, level: Int,
                                       unlock: @escaping (Item) -> Int, title: KeyPath<Item, String>,
                                       preview: @escaping (Item) -> PetSettings,
                                       pick: @escaping (Item) -> Void) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
            ForEach(items, id: \.self) { item in
                let locked = unlock(item) > level
                Button { if !locked { pick(item) } } label: {
                    VStack(spacing: 3) {
                        EmberView(model: model, size: 52, moodOverride: .idle, settingsOverride: preview(item))
                            .opacity(locked ? 0.35 : 1)
                        Text(item[keyPath: title])
                            .font(.caption).lineLimit(1)
                            .foregroundStyle(locked ? .secondary : .primary)
                        if locked {
                            Label("Level \(unlock(item))", systemImage: "lock.fill")
                                .font(.system(size: 9)).foregroundStyle(.secondary)
                        }
                    }
                    .padding(6)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 10)
                        .fill(item == selected ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.04)))
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder private var snoozeRow: some View {
        if model.settings.isSnoozed(at: Date()), let until = model.settings.snoozedUntil {
            HStack {
                Text("Snoozing until \(until.formatted(date: .omitted, time: .shortened))").foregroundStyle(.secondary)
                Spacer()
                Button("Wake Ember") { model.wake() }
            }
        } else {
            HStack {
                Text("Snooze Ember").foregroundStyle(.secondary)
                Spacer()
                Button("1 hour") { model.snooze(hours: 1) }
                Button("Until tomorrow") { model.snoozeUntilTomorrow() }
            }
        }
    }
}
