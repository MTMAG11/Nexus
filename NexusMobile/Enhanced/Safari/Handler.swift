import SafariServices

/// What the extension in Safari asks of Nexus.
final class Handler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        let asked = (context.inputItems.first as? NSExtensionItem)?.userInfo?[SFExtensionMessageKey]
        let item = NSExtensionItem(); item.userInfo = [SFExtensionMessageKey: BesideNexus.answer(asked)]
        context.completeRequest(returningItems: [item])
    }
}
