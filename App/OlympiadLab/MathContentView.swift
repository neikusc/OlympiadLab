import Foundation
import OlympiadContent
import SwiftUI
import WebKit

struct MathContentView: View {
    let markup: String
    let accessibilityText: String
    let zoom: Double

    @State private var renderingSize = CGSize.zero
    @State private var failed = false

    var body: some View {
        Group {
            if failed || !ContentImporter.isSupportedMathML(markup) {
                Text(verbatim: accessibilityText)
                    .font(StudentReadingStyle.font(StudentReadingStyle.problemSize * zoom))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ScrollView(.horizontal) {
                    EquationWebView(markup: markup, fontSize: StudentReadingStyle.problemSize * zoom) { size in
                        if let size {
                            renderingSize = size
                        } else {
                            failed = true
                        }
                    }
                    .frame(width: max(80, renderingSize.width), height: max(40 * zoom, renderingSize.height))
                    .accessibilityHidden(true)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: accessibilityText))
            }
        }
        .onChange(of: markup) { _, _ in
            failed = false
            renderingSize = .zero
        }
    }
}

private struct EquationWebView: NSViewRepresentable {
    let markup: String
    let fontSize: Double
    let measured: (CGSize?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(measured: measured)
    }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.underPageBackgroundColor = .clear
        view.navigationDelegate = context.coordinator
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        context.coordinator.measured = measured
        let coordinator = context.coordinator
        let html = """
        <!doctype html>
        <html>
        <head>
        <meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
        <meta name="color-scheme" content="light dark">
        <style>
          body { margin: 0; color: CanvasText; background: Canvas; }
          #expression { display: inline-block; padding: 2px 4px; font-size: \(fontSize)px; white-space: nowrap; }
        </style>
        </head>
        <body><div id="expression">\(markup)</div></body>
        </html>
        """
        guard coordinator.currentHTML != html else { return }
        coordinator.currentHTML = html
        coordinator.initialNavigationAllowed = true
        coordinator.activeNavigation = view.loadHTMLString(html, baseURL: nil)
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        var measured: (CGSize?) -> Void
        var currentHTML: String?
        var initialNavigationAllowed = false
        var activeNavigation: WKNavigation?

        init(measured: @escaping (CGSize?) -> Void) {
            self.measured = measured
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard initialNavigationAllowed,
                  navigationAction.targetFrame?.isMainFrame == true,
                  navigationAction.request.url?.absoluteString == "about:blank" else {
                return .cancel
            }
            initialNavigationAllowed = false
            return .allow
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard navigation === activeNavigation else { return }
            let loadedHTML = currentHTML
            Task { @MainActor [weak self, weak webView] in
                guard let self, let webView else { return }
                // This app-authored measurement reads layout only. Imported MathML contains no scripts.
                let metrics = try? await webView.evaluateJavaScript("""
                const rect = document.getElementById('expression').getBoundingClientRect();
                [Math.ceil(rect.width), Math.ceil(rect.height)];
                """)
                guard currentHTML == loadedHTML else { return }
                if let values = metrics as? [Double], values.count == 2, values.allSatisfy({ $0.isFinite && $0 > 0 }) {
                    measured(CGSize(width: values[0] + 4, height: values[1] + 4))
                } else {
                    measured(nil)
                }
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            if navigation === activeNavigation, (error as NSError).code != NSURLErrorCancelled {
                measured(nil)
            }
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            if navigation === activeNavigation, (error as NSError).code != NSURLErrorCancelled {
                measured(nil)
            }
        }
    }
}
