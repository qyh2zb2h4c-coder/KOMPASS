import AVFoundation
import PhotosUI
import SwiftUI
import WebKit

// 3.1 Anchor: Uebergang "Einschlag" in die Zentrale. Der Rennwagen kommt von links, schlaegt ins
// Wappen ein, beide zerfallen zu Teilchen und setzen sich vermischt neu zusammen.
// Die Szene ist der freigegebene Entwurf (three.js, lokal im App-Paket unter Einschlag/).
// Das eigene Wappen liegt nur auf dem Geraet (Application Support), nie im Repo.

enum NCrest {
    static var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("zentrale-wappen.png")
    }
    static var image: UIImage? { UIImage(contentsOfFile: url.path) }

    static func save(_ data: Data) -> Bool {
        guard let source = UIImage(data: data) else { return false }
        let side: CGFloat = 1024
        let scale = min(side / source.size.width, side / source.size.height, 1)
        let size = CGSize(width: source.size.width * scale, height: source.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let png = UIGraphicsImageRenderer(size: size, format: format).pngData { _ in source.draw(in: CGRect(origin: .zero, size: size)) }
        return (try? png.write(to: url, options: .atomic)) != nil
    }

    static func remove() { try? FileManager.default.removeItem(at: url) }
}

struct NEinschlag: View {
    let finished: () -> Void
    @State private var visible = false
    @State private var done = false

    var body: some View {
        ZStack {
            Color(red: 0.008, green: 0.012, blue: 0.03).ignoresSafeArea()
            NEinschlagWeb { message in
                if message == "started" { withAnimation(.easeOut(duration: 0.3)) { visible = true } }
                if message == "done" { leave() }
            }
            .ignoresSafeArea()
            .opacity(visible ? 1 : 0)
        }
        .onAppear {
            // Falls WebGL nicht startet: nach drei Sekunden ohne Bild weiter in die Zentrale.
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { if !visible { leave() } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 14) { leave() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Übergang in die Zentrale")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { leave() }
    }

    private func leave() {
        guard !done else { return }
        done = true
        finished()
    }
}

private struct NEinschlagWeb: UIViewRepresentable {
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
        if let folder = Bundle.main.url(forResource: "Einschlag", withExtension: nil) {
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
            if let image = NCrest.image, let png = image.pngData() {
                script += "window.__appCrest('data:image/png;base64,\(png.base64EncodedString())');"
            }
            let sound = NPrefs.bool(NPrefs.sounds, default: true) && NSound.pack != "vibration"
            try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            // Kurz warten, damit das Wappen geladen ist, bevor der Ablauf startet.
            script += "setTimeout(function(){ window.__appStart(\(sound)); }, 250);"
            webView.evaluateJavaScript(script)
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            if let text = message.body as? String { DispatchQueue.main.async { self.message(text) } }
        }
    }
}

/// Auswahl des eigenen Wappens (Einstellungen). Bleibt auf dem Geraet.
struct NCrestPicker: View {
    @Environment(\.nPalette) private var p
    @State private var item: PhotosPickerItem?
    @State private var image = NCrest.image

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let image { Image(uiImage: image).resizable().scaledToFit() }
                else { Image(systemName: "shield.lefthalf.filled").font(.system(size: 20)).foregroundStyle(p.sub) }
            }
            .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text("Eigenes Wappen").font(.system(size: 16, weight: .semibold)).foregroundStyle(p.ink)
                Text("Für den Einschlag. Bleibt nur auf diesem iPhone.").font(.system(size: 13)).foregroundStyle(p.sub)
            }
            Spacer(minLength: 0)
            PhotosPicker(selection: $item, matching: .images) {
                Text(image == nil ? "Wählen" : "Ändern").font(.system(size: 14, weight: .semibold))
            }
            if image != nil {
                Button { NCrest.remove(); image = nil; NHaptic.tap() } label: { Image(systemName: "trash") }
                    .accessibilityLabel("Wappen entfernen")
            }
        }
        .onChange(of: item) { _, newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self), NCrest.save(data) {
                    await MainActor.run { image = NCrest.image; NHaptic.success() }
                }
            }
        }
    }
}
