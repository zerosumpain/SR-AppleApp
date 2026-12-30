import SwiftUI
import UIKit
import WebKit

/// A made page or drawing, on this iPhone with scripts off and no network
/// (`ResearchSeal`). A link in it opens outside the app; nothing else is
/// loaded.
struct ResearchWebPage: UIViewRepresentable {
    let html: String

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        config.websiteDataStore = .nonPersistent()
        let web = WKWebView(frame: .zero, configuration: config)
        // A preview would fetch the address.
        web.allowsLinkPreview = false
        web.navigationDelegate = context.coordinator
        web.loadHTMLString(ResearchSeal.sealed(html), baseURL: nil)
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {}

    static func dismantleUIView(_ web: WKWebView, coordinator: Coordinator) {
        web.stopLoading()
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let url = action.request.url else { return .cancel }
            // The document itself, and a jump within it.
            if url.scheme == "about" { return .allow }
            if action.navigationType == .linkActivated, ResearchCitations.mayLeave(url) {
                _ = await UIApplication.shared.open(url)
            }
            return .cancel
        }
    }
}

/// The page or drawing full screen.
struct ResearchPageSheet: View {
    let title: String
    let html: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ResearchWebPage(html: html)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { dismiss() }
                    }
                }
        }
    }
}
