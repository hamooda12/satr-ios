import Foundation

/// Every extension needs a program, but nothing ever calls this one: satr.js does all the work inside Safari.
final class Handler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) { context.completeRequest(returningItems: nil) }
}
