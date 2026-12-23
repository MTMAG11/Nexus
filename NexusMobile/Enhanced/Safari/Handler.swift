import SafariServices

/// Safari asks for one. The extension keeps its data in Safari and sends nothing to the app.
final class Handler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) { context.completeRequest(returningItems: nil) }
}
