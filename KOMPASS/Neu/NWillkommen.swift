import SwiftUI
import UserNotifications

// Freunde-Version: Einfuehrung beim ersten Start. Fuenf ruhige Seiten, ueberspringbar,
// am Ende die ersten Aufgaben fuer heute. Spaeter erneut unter Ich -> Einfuehrung ansehen.

struct NWillkommen: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.nPalette) private var p
    var done: () -> Void

    @State private var page = 0
    @State private var first = ["", "", ""]
    @State private var notifications = false
    @State private var calendar = false
    @FocusState private var field: Int?
    private let pages = 5

    var body: some View {
        ZStack {
            p.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    HStack(spacing: 5) {
                        ForEach(0..<pages, id: \.self) { i in
                            Capsule().fill(i <= page ? AnyShapeStyle(NAnchorColor.orange) : AnyShapeStyle(p.line))
                                .frame(width: i == page ? 22 : 8, height: 6)
                        }
                    }
                    .animation(.spring(response: 0.35, dampingFraction: 0.8), value: page)
                    Spacer()
                    if page < pages - 1 {
                        Button("Überspringen") { go(pages - 1) }
                            .font(.system(size: 15, weight: .semibold)).foregroundStyle(p.sub)
                    }
                }
                .padding(.horizontal, 24).padding(.top, 12)

                TabView(selection: $page) {
                    hello.tag(0)
                    oneByOne.tag(1)
                    headEmpty.tag(2)
                    helpers.tag(3)
                    start.tag(4)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                NPillButton(title: page == pages - 1 ? "Los geht's" : "Weiter", symbol: "arrow.right") {
                    if page == pages - 1 { finish() } else { go(page + 1) }
                }
                .padding(.horizontal, 24).padding(.bottom, 18)
            }
        }
    }

    // MARK: Seiten

    private var hello: some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer()
            NAnchorLogo(size: 96, ink: p.ink)
            Text("Willkommen bei Anchor.")
                .font(.system(size: 38, weight: .bold)).tracking(-1).foregroundStyle(p.ink)
            Text("Dein Anker im Gedankensturm.")
                .font(.system(size: 20, weight: .semibold)).foregroundStyle(NAnchorColor.orangeB)
            Text("Für Köpfe, in denen viel gleichzeitig los ist. Anchor sortiert für dich und zeigt dir immer nur das, was jetzt dran ist.")
                .font(.system(size: 17)).foregroundStyle(p.sub).fixedSize(horizontal: false, vertical: true)
            Spacer(); Spacer()
        }
        .padding(.horizontal, 28)
    }

    private var oneByOne: some View {
        VStack(alignment: .leading, spacing: 22) {
            Spacer()
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .fill(p.card)
                        .frame(height: 170)
                        .scaleEffect(1 - CGFloat(2 - i) * 0.05)
                        .offset(y: CGFloat(2 - i) * 14)
                        .shadow(color: .black.opacity(0.06), radius: 12, y: 6)
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Jetzt dran").font(.system(size: 13, weight: .semibold)).foregroundStyle(NAnchorColor.orangeB)
                    Text("Wäsche aufhängen").font(.system(size: 28, weight: .bold)).tracking(-0.6).foregroundStyle(p.ink)
                    HStack(spacing: 4) {
                        ForEach(0..<5, id: \.self) { i in
                            Capsule().fill(i < 2 ? AnyShapeStyle(NAnchorColor.orange) : AnyShapeStyle(p.line)).frame(height: 7)
                        }
                    }
                }
                .padding(22)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.bottom, 14)
            Text("Eins nach dem anderen.").font(.system(size: 32, weight: .bold)).tracking(-0.8).foregroundStyle(p.ink)
            VStack(alignment: .leading, spacing: 12) {
                point("hand.draw", "Nach rechts wischen: erledigt.")
                point("arrow.uturn.left", "Nach links wischen: später.")
                point("circle.dotted.circle", "Jede erledigte Aufgabe leuchtet in deiner Tagesleiste.")
            }
            Spacer()
        }
        .padding(.horizontal, 28)
    }

    private var headEmpty: some View {
        VStack(alignment: .leading, spacing: 22) {
            Spacer()
            ZStack {
                Circle().fill(p.card).frame(width: 150, height: 150).shadow(color: .black.opacity(0.06), radius: 14, y: 6)
                Image(systemName: "brain.head.profile").font(.system(size: 60, weight: .light)).foregroundStyle(p.ink)
                Image(systemName: "plus").font(.system(size: 22, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 46, height: 46).background(NAnchorColor.orange, in: Circle()).offset(x: 54, y: 52)
            }
            .frame(maxWidth: .infinity)
            Text("Kopf leeren.").font(.system(size: 32, weight: .bold)).tracking(-0.8).foregroundStyle(p.ink)
            VStack(alignment: .leading, spacing: 12) {
                point("plus.circle", "Tippe auf Plus und schreib oder sprich einfach los.")
                point("square.stack.3d.up", "Anchor macht daraus Aufgaben und kleine Schritte.")
                point("lock.shield", "Alles bleibt auf deinem iPhone. Auch die KI.")
            }
            Spacer()
        }
        .padding(.horizontal, 28)
    }

    private var helpers: some View {
        VStack(alignment: .leading, spacing: 22) {
            Spacer()
            Text("Hilfe, wenn es hakt.").font(.system(size: 32, weight: .bold)).tracking(-0.8).foregroundStyle(p.ink)
            VStack(alignment: .leading, spacing: 14) {
                point("timer", "Nur 2 Minuten anfangen. Danach darfst du aufhören.")
                point("list.number", "Schritt für Schritt, mit Tipps und Einwirkzeiten.")
                point("arrow.uturn.left.circle", "Schiebst du etwas oft weg, fragt Anchor freundlich, was hilft.")
                point("gauge.with.dots.needle.67percent", "Ist der Tag zu voll, schlägt Anchor vor, was auf morgen kann.")
                point("heart", "Kein Streak, kein Druck. Ein freier Tag macht nichts kaputt.")
            }
            Spacer()
        }
        .padding(.horizontal, 28)
    }

    private var start: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Was steht heute an?").font(.system(size: 32, weight: .bold)).tracking(-0.8).foregroundStyle(p.ink)
                    .padding(.top, 30)
                Text("Ein, zwei Dinge reichen. Du kannst jederzeit mehr hinzufügen.")
                    .font(.system(size: 16)).foregroundStyle(p.sub)
                VStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { i in
                        TextField(["z. B. Wäsche aufhängen", "z. B. Arzt anrufen", "z. B. Rechnung zahlen"][i], text: $first[i])
                            .focused($field, equals: i)
                            .submitLabel(i < 2 ? .next : .done)
                            .onSubmit { field = i < 2 ? i + 1 : nil }
                            .font(.system(size: 17))
                            .padding(.horizontal, 18).frame(height: 54)
                            .background(p.card, in: Capsule())
                    }
                }
                Text("Darf Anchor helfen?").font(.system(size: 15, weight: .semibold)).foregroundStyle(p.sub).padding(.top, 6)
                permission("bell.badge", "Erinnerungen", "Sanft, nicht ständig.", on: notifications) {
                    Task {
                        notifications = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
                    }
                }
                permission("calendar", "Kalender", "Termine neben deinen Aufgaben sehen.", on: calendar) {
                    Task {
                        await NAppleCalendar.shared.start()
                        calendar = NAppleCalendar.shared.ready
                    }
                }
            }
            .padding(.horizontal, 28).padding(.bottom, 20)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: Bausteine

    private func point(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(p.ink)
                .frame(width: 40, height: 40).background(p.card, in: Circle())
            Text(text).font(.system(size: 17)).foregroundStyle(p.ink).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 9)
        }
    }

    private func permission(_ symbol: String, _ title: String, _ text: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(p.ink)
                    .frame(width: 40, height: 40).background(p.bg, in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(p.ink)
                    Text(text).font(.system(size: 13)).foregroundStyle(p.sub)
                }
                Spacer()
                Image(systemName: on ? "checkmark.circle.fill" : "plus.circle")
                    .font(.system(size: 22)).foregroundStyle(on ? p.good : p.faint)
            }
            .padding(14)
            .background(p.card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(on)
    }

    private func go(_ index: Int) {
        field = nil
        withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) { page = index }
        NHaptic.tap()
    }

    private func finish() {
        field = nil
        let titles = first.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        for title in titles where !state.tasks.contains(where: { $0.title == title && !$0.done }) {
            state.tasks.append(TaskItem(title: title))
        }
        NHaptic.success()
        done()
    }
}
