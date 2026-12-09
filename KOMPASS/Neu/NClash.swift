import AVFoundation
import SwiftUI
import WebKit

// 3.2 Anchor: Einstieg in die Zentrale, der "Split-Clash". Links faehrt der Rennwagen ueber die Strecke,
// rechts rollt der Ball uebers Spielfeld, in der Mitte krachen beide ineinander.
// Die Szene ist der freigegebene Entwurf (Canvas, lokal im App-Paket unter Clash/). Antippen ueberspringt.

struct NClash: View {
    let finished: () -> Void
    @State private var visible = false
    @State private var done = false

    var body: some View {
        ZStack {
            Color(red: 0.008, green: 0.012, blue: 0.03).ignoresSafeArea()
            NClashWeb { message in
                if message == "started" { withAnimation(.easeOut(duration: 0.3)) { visible = true } }
                if message == "impact" { NHaptic.heavy(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { NHaptic.heavy() } }
                if message == "done" { leave() }
            }
            .ignoresSafeArea()
            // Nicht unsichtbar schalten: WebKit pausiert sonst die Animationsschleife. Die Seite ist ohnehin schwarz.
        }
        .onAppear {
            // Falls WebGL nicht startet: nach drei Sekunden ohne Bild weiter in die Zentrale.
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { if !visible { leave() } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 14) { leave() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Einstieg in die Zentrale")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { leave() }
    }

    private func leave() {
        guard !done else { return }
        done = true
        finished()
    }
}

private struct NClashWeb: UIViewRepresentable {
    let message: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(message: message) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.userContentController.add(context.coordinator, name: "anchor")
        let web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.backgroundColor = .black
        web.scrollView.isScrollEnabled = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.navigationDelegate = context.coordinator
        if let folder = Bundle.main.url(forResource: "Clash", withExtension: nil) {
            web.loadFileURL(folder.appendingPathComponent("index.html"), allowingReadAccessTo: folder)
        } else {
            DispatchQueue.main.async { message("done") }
        }
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.evaluateJavaScript("try{document.querySelectorAll('audio').forEach(a=>a.pause())}catch(e){}")
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "anchor")
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        let message: (String) -> Void
        init(message: @escaping (String) -> Void) { self.message = message }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            var script = ""
            let sound = NPrefs.bool(NPrefs.sounds, default: true) && NSound.pack != "vibration"
            try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            script += "setTimeout(function(){ window.__appStart(\(sound)); }, 120);"
            webView.evaluateJavaScript(script)
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            if let text = message.body as? String { DispatchQueue.main.async { self.message(text) } }
        }
    }
}

