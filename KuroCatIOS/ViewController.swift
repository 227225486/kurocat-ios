import UIKit
import WebKit

final class ViewController: UIViewController, WKNavigationDelegate, WKScriptMessageHandler {
    private var webView: WKWebView!
    private var webRoot: URL?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.07, green: 0.08, blue: 0.11, alpha: 1)

        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default() // localStorage persists across launches
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = [] // purr / piano audio autoplay
        config.preferences.javaScriptCanOpenWindowsAutomatically = false

        let shim = WKUserScript(
            source: BridgeShim.script,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        )
        config.userContentController.addUserScript(shim)
        config.userContentController.add(self, name: "kuroNative")

        webView = WKWebView(frame: view.bounds, configuration: config)
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        webView.navigationDelegate = self
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.bounces = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        view.addSubview(webView)

        loadMainPage()
    }

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }

    // MARK: - Pages

    private func webDirectory() -> URL? {
        if let root = webRoot { return root }
        guard let resourceURL = Bundle.main.resourceURL else { return nil }
        let dir = resourceURL.appendingPathComponent("web", isDirectory: true)
        webRoot = dir
        return dir
    }

    private func loadPage(_ fileName: String, query: String? = nil) {
        guard let dir = webDirectory() else { return }
        var page = dir.appendingPathComponent(fileName)
        if let query, var components = URLComponents(url: page, resolvingAgainstBaseURL: false) {
            components.query = query
            if let withQuery = components.url { page = withQuery }
        }
        webView.loadFileURL(page, allowingReadAccessTo: dir)
    }

    private func loadMainPage() {
        loadPage("android-web.html")
    }

    // MARK: - WKNavigationDelegate

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }
        if url.isFileURL || url.scheme == "about" || url.scheme == "data" || url.scheme == "blob" {
            decisionHandler(.allow)
            return
        }
        // External links (skill plaza, source pages, ...) open in Safari.
        if url.scheme == "http" || url.scheme == "https" {
            UIApplication.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.cancel)
    }

    // MARK: - WKScriptMessageHandler (bridge shim -> native)

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard message.name == "kuroNative",
              let body = message.body as? [String: Any],
              let type = body["type"] as? String
        else { return }

        switch type {
        case "persist":
            if let key = body["key"] as? String, let value = body["value"] as? String {
                UserDefaults.standard.set(value, forKey: "kuro_ios_" + key)
            }
        case "openSkill":
            let skillId = (body["skillId"] as? String) ?? ""
            let encoded = skillId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            loadPage("android-skill-host.html", query: encoded.isEmpty ? nil : "skillId=\(encoded)")
        case "closeWindow":
            loadMainPage()
        case "saveImage":
            if let dataUrl = body["dataUrl"] as? String, let image = image(fromDataURL: dataUrl) {
                presentShareSheet(items: [image])
            }
        case "copyImage":
            if let dataUrl = body["dataUrl"] as? String, let image = image(fromDataURL: dataUrl) {
                UIPasteboard.general.image = image
            }
        case "saveText":
            let filename = (body["filename"] as? String) ?? "kurocat.txt"
            let content = (body["content"] as? String) ?? ""
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
            try? content.write(to: url, atomically: true, encoding: .utf8)
            presentShareSheet(items: [url])
        default:
            break
        }
    }

    // MARK: - Helpers

    private func image(fromDataURL dataUrl: String) -> UIImage? {
        guard let comma = dataUrl.firstIndex(of: ",") else { return nil }
        let base64 = String(dataUrl[dataUrl.index(after: comma)...])
        guard let data = Data(base64Encoded: base64) else { return nil }
        return UIImage(data: data)
    }

    private func presentShareSheet(items: [Any]) {
        let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }
}
