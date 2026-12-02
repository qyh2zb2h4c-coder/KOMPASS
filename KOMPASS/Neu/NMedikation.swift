import SwiftUI

// 2.2: Medikation neu. Oben das Wichtigste (heute genommen?), darunter Wirkung,
// Vorrat und Erinnerungen. Gleiche Speicher und Regeln wie bisher:
// Der Vorrat sinkt nur nach einer bestaetigten Einnahme, nie durch eine Erinnerung.

struct NMedikationView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.nPalette) private var p
    @AppStorage(NPrefs.medHours) private var medHours = 0
    @State private var confirmIntake = false
    @State private var notificationsDenied = false
    @State private var status = ""
    @State private var addTime = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var showAddTime = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                today
                if state.takenToday, medHours > 0, let progress = NMedication.progress() { effect(progress) }
                stock
                reminders
                if state.settings.reminderEnabled { later }
                Text("Einnahme und Dosierung nur nach ärztlicher Anweisung. KOMPASS empfiehlt keine Dosis.")
                    .font(.system(size: 12, design: .rounded)).foregroundStyle(p.sub)
                    .padding(.horizontal, 4).padding(.top, 4)
            }
            .padding(16)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .navigationTitle("Medikation")
        .confirmationDialog("Einnahme tatsächlich erfolgt?", isPresented: $confirmIntake, titleVisibility: .visible) {
            Button("Ja, eingenommen (1 Einheit)") {
                let before = state.settings.stock
                if state.markTaken() {
                    NMedication.recordTaken()
                    NHaptic.success(); NSound.shared.play(.tick)
                    status = "Gespeichert. Vorrat \(before) → \(state.settings.stock)."
                } else {
                    status = "Nicht gebucht: schon bestätigt oder kein Vorrat."
                }
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Nur bestätigen, wenn du es wirklich genommen hast.")
        }
        .alert("Mitteilungen nicht erlaubt", isPresented: $notificationsDenied) { Button("Okay", role: .cancel) {} } message: {
            Text("Erlaube Mitteilungen für KOMPASS in den iOS-Einstellungen.")
        }
    }

    // MARK: Heute

    private var today: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: state.takenToday ? "checkmark.circle.fill" : "pills.fill")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(state.takenToday ? p.good : p.accent2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.takenToday ? "Heute genommen" : "Heute noch offen")
                        .font(.system(size: 24, weight: .heavy, design: .rounded)).foregroundStyle(p.ink)
                    Text(subtitle).font(.system(size: 14, design: .rounded)).foregroundStyle(p.sub)
                }
            }
            if state.takenToday {
                Button("Versehentlich? Rückgängig machen") {
                    let before = state.settings.stock
                    if state.undoTaken() {
                        UserDefaults.standard.removeObject(forKey: NPrefs.medTakenAt)
                        status = "Zurückgenommen. Vorrat \(before) → \(state.settings.stock)."
                    }
                }
                .buttonStyle(NQuietButtonStyle(height: 44))
            } else {
                Button("Jetzt eingenommen") { confirmIntake = true }
                    .buttonStyle(NPrimaryButtonStyle(height: 54))
                    .disabled(state.settings.stock == 0)
                if state.settings.stock == 0 {
                    Text("Kein Vorrat eingetragen. Trag unten ein, wie viel du hast.")
                        .font(.system(size: 13, design: .rounded)).foregroundStyle(p.warm)
                }
            }
            if !status.isEmpty {
                Text(status).font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(p.sub)
            }
        }
        .nCard(radius: 24, padding: 18)
    }

    private var subtitle: String {
        let label = state.settings.dailyDoseLabel.isEmpty ? "Medikament" : state.settings.dailyDoseLabel
        if state.takenToday, let at = NMedication.takenAt() { return "\(label), um \(NFormat.time(at)) Uhr" }
        return label
    }

    // MARK: Wirkung

    private func effect(_ progress: Double) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Wirkung").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(p.ink)
                Spacer()
                Text(progress < 1 ? "noch etwa \(NFormat.minutes(Double(medHours * 3600) * (1 - progress)))" : "vorbei")
                    .font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(p.sub)
            }
            NMedCurve(progress: progress).frame(height: 54)
            Text("Grobe Kurve aus deiner eingetragenen Wirkdauer, keine Messung.")
                .font(.system(size: 12, design: .rounded)).foregroundStyle(p.sub)
        }
        .nCard()
    }

    // MARK: Vorrat

    private var daysLeft: Int { state.settings.stock }

    private var stock: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Vorrat").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(p.ink)
                Spacer()
                Text("\(state.settings.stock)").font(.system(size: 30, weight: .heavy, design: .rounded)).monospacedDigit()
                    .foregroundStyle(low ? p.warm : p.ink).contentTransition(.numericText())
                Text("Stück").font(.system(size: 14, design: .rounded)).foregroundStyle(p.sub)
            }
            if low {
                Label("Reicht noch etwa \(daysLeft) \(daysLeft == 1 ? "Tag" : "Tage"). Folgerezept organisieren.", systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(p.warm)
            } else {
                Text("Reicht noch etwa \(daysLeft) Tage, bei einer Einnahme pro Tag.")
                    .font(.system(size: 13, design: .rounded)).foregroundStyle(p.sub)
            }
            HStack(spacing: 8) {
                stockButton("−1") { state.settings.stock = max(0, state.settings.stock - 1) }
                stockButton("+1") { state.settings.stock = min(365, state.settings.stock + 1) }
                stockButton("+10") { state.settings.stock = min(365, state.settings.stock + 10) }
                stockButton("+30") { state.settings.stock = min(365, state.settings.stock + 30) }
            }
            Stepper(value: $state.settings.refillThreshold, in: 1...60) {
                Text("Warnen ab \(state.settings.refillThreshold) Stück").font(.system(size: 14, design: .rounded)).foregroundStyle(p.ink)
            }
        }
        .nCard()
    }

    private var low: Bool { state.settings.stock <= state.settings.refillThreshold }

    private func stockButton(_ label: String, _ action: @escaping () -> Void) -> some View {
        Button {
            withAnimation { action() }
            NHaptic.tap()
        } label: {
            Text(label).font(.system(size: 15, weight: .bold, design: .rounded)).frame(maxWidth: .infinity, minHeight: 40)
                .foregroundStyle(p.chipInk).background(p.chip, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Vorrat \(label)")
    }

    // MARK: Erinnerungen

    private var reminders: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: Binding(
                get: { state.settings.reminderEnabled },
                set: { on in
                    if on {
                        Task {
                            if !(await state.scheduleReminder()) { notificationsDenied = true }
                            else { status = "Erinnerungen sind an." }
                        }
                    } else {
                        state.disableReminder(); status = "Erinnerungen sind aus."
                    }
                })) {
                Text("Erinnerungen").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(p.ink)
            }
            TextField("Name, z. B. Medikinet 20 mg", text: $state.settings.dailyDoseLabel)
                .font(.system(size: 15, design: .rounded))
                .padding(12).background(p.chip, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            DatePicker("Uhrzeit", selection: mainTime, displayedComponents: .hourAndMinute)
                .font(.system(size: 15, design: .rounded))
            ForEach(state.settings.additionalMedicationReminderMinutes.sorted(), id: \.self) { minute in
                HStack {
                    Text(String(format: "Auch um %02d:%02d Uhr", minute / 60, minute % 60)).font(.system(size: 15, design: .rounded))
                    Spacer()
                    Button {
                        state.settings.additionalMedicationReminderMinutes.removeAll { $0 == minute }
                        reschedule()
                    } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(p.sub) }
                    .accessibilityLabel("Erinnerung entfernen")
                }
            }
            if state.settings.additionalMedicationReminderMinutes.count < 2 {
                if showAddTime {
                    HStack {
                        DatePicker("Weitere Uhrzeit", selection: $addTime, displayedComponents: .hourAndMinute).labelsHidden()
                        Spacer()
                        Button("Hinzufügen") { addReminder() }.font(.system(size: 15, weight: .bold, design: .rounded))
                    }
                } else {
                    Button { showAddTime = true } label: { Label("Weitere Uhrzeit", systemImage: "plus") }
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                }
            }
            Stepper(value: $medHours, in: 0...16) {
                Text(medHours == 0 ? "Wirkdauer: keine Kurve" : "Wirkdauer: etwa \(medHours) Std.")
                    .font(.system(size: 14, design: .rounded)).foregroundStyle(p.ink)
            }
            Text("Zusätzliche Uhrzeiten sind nur Erinnerungen, keine weiteren Einnahmen.")
                .font(.system(size: 12, design: .rounded)).foregroundStyle(p.sub)
        }
        .nCard()
    }

    private var later: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Nochmal erinnern").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(p.ink)
            if let date = state.settings.medicationSnoozedReminderAt, date > Date() {
                HStack {
                    Text("Geplant: \(NFormat.time(date)) Uhr").font(.system(size: 14, design: .rounded)).foregroundStyle(p.sub)
                    Spacer()
                    Button("Entfernen") { state.clearMedicationSnooze() }.font(.system(size: 14, weight: .semibold, design: .rounded))
                }
            }
            HStack(spacing: 8) {
                snooze("15 Min.", 15)
                snooze("1 Std.", 60)
                snooze("Morgen", 1440)
            }
            Text("Einmalig zusätzlich. Bestätigst du die Einnahme, fällt eine heutige Nach-Erinnerung weg.")
                .font(.system(size: 12, design: .rounded)).foregroundStyle(p.sub)
        }
        .nCard()
    }

    private func snooze(_ label: String, _ minutes: Int) -> some View {
        Button {
            Task {
                if await state.scheduleMedicationSnooze(afterMinutes: minutes) { status = "Ich erinnere dich nochmal." ; NHaptic.tap() }
                else { notificationsDenied = true }
            }
        } label: {
            Text(label).font(.system(size: 15, weight: .bold, design: .rounded)).frame(maxWidth: .infinity, minHeight: 40)
                .foregroundStyle(p.chipInk).background(p.chip, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(state.takenToday && minutes != 1440)
        .opacity(state.takenToday && minutes != 1440 ? 0.4 : 1)
    }

    private var mainTime: Binding<Date> {
        Binding(get: {
            Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: state.settings.reminderHour, minute: state.settings.reminderMinute)) ?? Date()
        }, set: { date in
            let hour = Calendar.current.component(.hour, from: date), minute = Calendar.current.component(.minute, from: date)
            state.settings.reminderHour = hour
            state.settings.reminderMinute = minute
            state.settings.additionalMedicationReminderMinutes.removeAll { $0 == hour * 60 + minute }
            reschedule()
        })
    }

    private func addReminder() {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: addTime)
        let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        let main = state.settings.reminderHour * 60 + state.settings.reminderMinute
        if minute != main && !state.settings.additionalMedicationReminderMinutes.contains(minute) {
            state.settings.additionalMedicationReminderMinutes.append(minute)
            state.settings.additionalMedicationReminderMinutes.sort()
            reschedule()
        }
        showAddTime = false
    }

    /// Geaenderte Uhrzeiten gelten sofort, kein extra Knopf mehr.
    private func reschedule() {
        guard state.settings.reminderEnabled else { return }
        Task { if !(await state.scheduleReminder()) { notificationsDenied = true } }
    }
}
