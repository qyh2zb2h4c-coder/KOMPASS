import SwiftUI
import WebKit

// 4.3 Fusion Phase 4: Clocki-Abgleich aus Tagwerk.
// Clocki läuft unsichtbar mit deiner gespeicherten Anmeldung (bleibt im Web-Speicher dieses iPhones),
// Anchor liest nur deine veröffentlichten Schichten der nächsten 5 Wochen. Zugangsdaten werden nicht gespeichert.
// Die Clocki-Adresse trägst du unter Ich › Anker und Arbeit ein, sie steht nicht im Code.

enum TWClockiScript {
    static let source = """
    (function () {
      if (window.__twSync) return; window.__twSync = true;
      var st = { base: null, key: null, auth: null, emp: null, done: false };
      function post(o) { try { window.webkit.messageHandlers.tw.postMessage(JSON.stringify(o)); } catch (e) {} }
      function hdr(h, name) {
        if (!h) return null;
        if (typeof h.get === 'function') return h.get(name);
        for (var k in h) if (k.toLowerCase() === name) return h[k];
        return null;
      }
      function ymd(d) { return d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0'); }
      function tryFetch() {
        if (st.done || !st.base || !st.key || !st.auth || !st.emp) return;
        st.done = true;
        var from = new Date(); var to = new Date(); to.setDate(to.getDate() + 35);
        var url = st.base + '/rest/v1/shift_plans?select=id,shift_date,start_time,end_time,status&employee_id=eq.' + st.emp +
          '&status=eq.published&shift_date=gte.' + ymd(from) + '&shift_date=lte.' + ymd(to) + '&order=shift_date.asc,start_time.asc';
        of(url, { headers: { apikey: st.key, Authorization: st.auth, Accept: 'application/json' } })
          .then(function (r) { return r.json().then(function (j) { return { ok: r.ok, j: j }; }); })
          .then(function (x) { post(x.ok && Array.isArray(x.j) ? { type: 'shifts', rows: x.j } : { type: 'error', msg: 'HTTP-Fehler' }); })
          .catch(function (e) { post({ type: 'error', msg: String(e) }); });
      }
      var of = window.fetch;
      window.fetch = function (input, init) {
        try {
          var url = typeof input === 'string' ? input : (input && input.url) || '';
          var h = (init && init.headers) || (input && input.headers);
          var m = url.match(/^(https:\\/\\/[a-z0-9]+\\.supabase\\.co)\\/rest\\/v1\\//);
          if (m) {
            st.base = m[1];
            st.key = st.key || hdr(h, 'apikey');
            var a = hdr(h, 'authorization');
            if (a && a !== 'Bearer ' + st.key) st.auth = a;
            var e = url.match(/employee_id=eq\\.([0-9a-f-]{36})/);
            if (e && /shift_plans|stamps/.test(url)) st.emp = e[1];
            setTimeout(tryFetch, 0);
          }
        } catch (err) {}
        return of.apply(this, arguments);
      };
      setTimeout(function () { if (!st.done) post({ type: 'nologin' }); }, 25000);
    })();
    """

    static func url(_ s: String?) -> URL? {
        guard let s = s?.trimmingCharacters(in: .whitespaces), !s.isEmpty else { return nil }
        return URL(string: s.hasPrefix("http") ? s : "https://" + s)
    }
}

struct TWClockiRow: Decodable {
    var id: String
    var shift_date: String
    var start_time: String
    var end_time: String
}

/// Unsichtbarer Abgleich.
@MainActor
final class TWClockiSync: NSObject, ObservableObject, WKScriptMessageHandler, WKNavigationDelegate {
    static let shared = TWClockiSync()
    static let statusKey = "kompass.n.tw.clockiStatus.v1"
    static let lastKey = "kompass.n.tw.clockiLast.v1"

    @Published var status: String = UserDefaults.standard.string(forKey: statusKey) ?? ""
    @Published var last: Date? = UserDefaults.standard.object(forKey: lastKey) as? Date
    private var web: WKWebView?
    private var running = false
    private var timeout: Task<Void, Never>?

    func run(force: Bool = false) {
        let store = TWStore.shared
        guard !NVariante.freunde, store.setup.prefs.clockiEnabled == true, !running else { return }
        if !force, let last, Date().timeIntervalSince(last) < 30 * 60, status == "ok" { return }
        guard let url = TWClockiScript.url(store.setup.prefs.clockiURL) else { setStatus("nourl"); return }
        running = true
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        let ucc = WKUserContentController()
        ucc.addUserScript(WKUserScript(source: TWClockiScript.source, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        ucc.add(self, name: "tw")
        cfg.userContentController = ucc
        let w = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 800), configuration: cfg)
        w.navigationDelegate = self
        web = w
        w.load(URLRequest(url: url))
        timeout = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 40_000_000_000)
            self?.finish(status: "nologin")
        }
    }

    nonisolated func userContentController(_ ucc: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let s = message.body as? String else { return }
        Task { @MainActor in self.handle(s) }
    }

    private func handle(_ raw: String) {
        guard let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = obj["type"] as? String else { return }
        if type == "shifts", let rowsAny = obj["rows"],
           let rowsData = try? JSONSerialization.data(withJSONObject: rowsAny),
           let rows = try? JSONDecoder().decode([TWClockiRow].self, from: rowsData) {
            apply(rows)
            finish(status: "ok")
        } else {
            finish(status: type == "nologin" ? "nologin" : "error")
        }
    }

    private func setStatus(_ s: String) {
        status = s
        UserDefaults.standard.set(s, forKey: Self.statusKey)
    }

    private func finish(status s: String) {
        guard running else { return }
        running = false
        timeout?.cancel()
        web?.configuration.userContentController.removeScriptMessageHandler(forName: "tw")
        web?.stopLoading()
        web = nil
        setStatus(s)
        last = Date()
        UserDefaults.standard.set(last, forKey: Self.lastKey)
    }

    private func apply(_ rows: [TWClockiRow]) {
        let store = TWStore.shared
        var setup = store.setup
        let cal = Calendar.twGerman
        if setup.quotas.isEmpty { setup.quotas.append(TWQuota(title: "Nebenjob", weeklyMinutes: 6 * 60)) }
        let quota = setup.quotas[0]
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd"
        func minute(_ hms: String) -> Int {
            let p = hms.split(separator: ":").compactMap { Int($0) }
            return (p.first ?? 0) * 60 + (p.count > 1 ? p[1] : 0)
        }
        let today = store.today
        // Alte Clocki-Schichten ab heute werden ersetzt
        var list = setup.bookings.filter { !($0.clockiID != nil && $0.day >= today) }
        for r in rows {
            guard let d = df.date(from: r.shift_date) else { continue }
            let day = cal.startOfDay(for: d)
            let s = minute(r.start_time)
            var e = minute(r.end_time)
            if e <= s { e += 1440 }
            // Gleiche Schicht von Hand eingetragen: ersetzen
            list.removeAll { $0.clockiID == nil && $0.day == day && $0.quotaID == quota.id && abs($0.minute - s) < 60 }
            list.append(TWBooking(quotaID: quota.id, day: day, minute: s, minutes: e - s, clockiID: r.id))
        }
        setup.bookings = list
        store.setup = setup
    }

    var statusText: String {
        let when = last.map { NFormat.relativeDay($0) + " " + NFormat.time($0) } ?? "noch nie"
        switch status {
        case "ok": return "Abgeglichen: \(when)"
        case "nologin": return "Bitte neu anmelden (zuletzt \(when))"
        case "error": return "Clocki gerade nicht erreichbar"
        case "nourl": return "Clocki-Adresse fehlt"
        default: return "Noch nicht abgeglichen"
        }
    }
}

/// Sichtbares Clocki zum einmaligen Anmelden.
struct TWClockiLoginView: View {
    @ObservedObject private var store = TWStore.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if let url = TWClockiScript.url(store.setup.prefs.clockiURL) {
                    TWClockiWeb(url: url)
                } else {
                    Text("Trag zuerst deine Clocki-Adresse ein.").padding()
                }
            }
            .ignoresSafeArea(edges: .bottom)
            .navigationTitle("Bei Clocki anmelden")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") {
                        store.setup.prefs.clockiEnabled = true
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { TWClockiSync.shared.run(force: true) }
                    }
                }
            }
        }
    }
}

private struct TWClockiWeb: UIViewRepresentable {
    let url: URL
    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        let w = WKWebView(frame: .zero, configuration: cfg)
        w.load(URLRequest(url: url))
        return w
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

/// Ich › Anker und Arbeit: Abschnitt Clocki.
struct TWClockiSection: View {
    @ObservedObject private var store = TWStore.shared
    @ObservedObject private var sync = TWClockiSync.shared
    @State private var login = false

    var body: some View {
        Section {
            TextField("Clocki-Adresse, z. B. clocki.firma.de", text: Binding(
                get: { store.setup.prefs.clockiURL ?? "" },
                set: { store.setup.prefs.clockiURL = $0.isEmpty ? nil : $0 }))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
            if store.setup.prefs.clockiEnabled == true {
                LabeledContent("Status", value: sync.statusText)
                Button("Jetzt abgleichen") { sync.run(force: true) }
                Button("Neu anmelden") { login = true }
                Button("Clocki trennen", role: .destructive) { store.setup.prefs.clockiEnabled = false }
            } else {
                Button("Mit Clocki verbinden") { login = true }
                    .disabled(TWClockiScript.url(store.setup.prefs.clockiURL) == nil)
            }
        } header: {
            Text("Nebenjob-Schichten aus Clocki")
        } footer: {
            Text("Einmal in Clocki anmelden, dann holt Anchor beim Öffnen deine veröffentlichten Schichten der nächsten 5 Wochen. Die Anmeldung bleibt nur auf diesem iPhone.")
        }
        .sheet(isPresented: $login) { TWClockiLoginView() }
    }
}
