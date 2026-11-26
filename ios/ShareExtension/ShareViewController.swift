// Hands the shared PDFs and images to the app and opens it right away,
// where they land in the upload form.
//
// "No such module 'receive_sharing_intent'": in the Runner target's Build
// Phases, move "Embed Foundation Extensions" above "Thin Binary".
import receive_sharing_intent

class ShareViewController: RSIShareViewController {
    override func shouldAutoRedirect() -> Bool {
        true
    }
}
