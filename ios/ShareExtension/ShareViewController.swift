// Hands the shared files to the app and opens it right away, where they
// are uploaded like files picked in the app.
//
// The plugin's controller reads every attachment that is text (CSV, TXT,
// HTML, RTF) as a string, not as a file, so such files would arrive empty.
// This controller first loads each attachment as a file of a type the app
// uploads, then hands the plugin plain file URLs, which it copies into the
// App Group and passes to the app as before.
//
// "No such module 'receive_sharing_intent'": in the Runner target's Build
// Phases, move "Embed Foundation Extensions" above "Thin Binary".
import UIKit
import UniformTypeIdentifiers
import receive_sharing_intent

class ShareViewController: RSIShareViewController {
    /// The file types the app uploads (UploadFile in lib/core/upload), as
    /// in NSExtensionActivationRule of Info.plist.
    private static let uploadTypes: [UTType] = [
        "com.adobe.pdf",
        "public.image",
        "public.plain-text",
        "net.daringfireball.markdown",
        "public.comma-separated-values-text",
        "public.tab-separated-values-text",
        "public.html",
        "public.rtf",
        "public.email-message",
        "com.apple.mail.email",
        "org.openxmlformats.wordprocessingml.document",
        "org.openxmlformats.spreadsheetml.sheet",
        "org.openxmlformats.presentationml.presentation",
        "com.microsoft.word.doc",
        "com.microsoft.excel.xls",
        "com.microsoft.powerpoint.ppt",
        "org.oasis-open.opendocument.text",
        "org.oasis-open.opendocument.spreadsheet",
        "org.oasis-open.opendocument.presentation",
    ].compactMap { UTType($0) }

    /// Photos offers a photo as HEIC first; neither Instance Type reads
    /// HEIC, so another image type the photo is offered as comes first.
    private static let heicTypes: [UTType] = ["public.heic", "public.heif"]
        .compactMap { UTType($0) }

    private var filesLoaded = false

    override func shouldAutoRedirect() -> Bool {
        true
    }

    override func viewDidAppear(_ animated: Bool) {
        // The plugin handles the attachments in viewDidAppear; it runs once
        // they have been replaced by files.
        if filesLoaded {
            super.viewDidAppear(animated)
            return
        }
        let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
        let attachments = items.flatMap { $0.attachments ?? [] }
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        var files = [URL?](repeating: nil, count: attachments.count)
        let lock = NSLock()
        let group = DispatchGroup()
        for (index, attachment) in attachments.enumerated() {
            group.enter()
            // One folder per file, so two files of the same name both arrive.
            let fileFolder = folder.appendingPathComponent("\(index)", isDirectory: true)
            Self.loadFile(of: attachment, into: fileFolder) { file in
                lock.lock()
                files[index] = file
                lock.unlock()
                group.leave()
            }
        }
        group.notify(queue: .main) { [weak self] in
            guard let self else { return }
            let loaded = files.compactMap { $0 }
            guard let item = items.first, !loaded.isEmpty else {
                self.extensionContext?.cancelRequest(withError: NSError(
                    domain: "ShareExtension",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "No file could be read"]
                ))
                return
            }
            // The plugin reads the first item only, and a plain file URL as
            // a file whatever its type.
            item.attachments = loaded.map {
                NSItemProvider(item: $0 as NSURL, typeIdentifier: UTType.fileURL.identifier)
            }
            self.filesLoaded = true
            self.viewDidAppear(animated)
        }
    }

    /// Copies the file [attachment] holds into [folder]; nil when it holds
    /// no file of a type the app uploads, or it cannot be read.
    private static func loadFile(
        of attachment: NSItemProvider,
        into folder: URL,
        completion: @escaping (URL?) -> Void
    ) {
        guard let type = uploadType(of: attachment) else {
            completion(nil)
            return
        }
        // The file given here is deleted once the handler returns.
        attachment.loadFileRepresentation(forTypeIdentifier: type.identifier) { url, _ in
            guard let url else {
                completion(nil)
                return
            }
            let target = folder.appendingPathComponent(
                Self.fileName(of: attachment, loadedFrom: url, as: type)
            )
            do {
                try FileManager.default.createDirectory(
                    at: folder,
                    withIntermediateDirectories: true
                )
                try FileManager.default.copyItem(at: url, to: target)
                completion(target)
            } catch {
                completion(nil)
            }
        }
    }

    /// The type to load [attachment] as: the first of its types the app
    /// uploads, HEIC last.
    private static func uploadType(of attachment: NSItemProvider) -> UTType? {
        let uploadable = attachment.registeredTypeIdentifiers
            .compactMap { UTType($0) }
            .filter { type in uploadTypes.contains { type.conforms(to: $0) } }
        let isHeic = { (type: UTType) in heicTypes.contains { type.conforms(to: $0) } }
        return uploadable.first { !isHeic($0) } ?? uploadable.first
    }

    /// The name the file is uploaded with: the one the sending app gave,
    /// with the extension of the type it was loaded as.
    private static func fileName(
        of attachment: NSItemProvider,
        loadedFrom url: URL,
        as type: UTType
    ) -> String {
        let given = attachment.suggestedName ?? url.deletingPathExtension().lastPathComponent
        let name = given.replacingOccurrences(of: "/", with: "-")
        let givenExtension = (name as NSString).pathExtension
        if let givenType = UTType(filenameExtension: givenExtension),
           givenType.conforms(to: type) {
            return name
        }
        let fileExtension = url.pathExtension.isEmpty
            ? type.preferredFilenameExtension
            : url.pathExtension
        guard let fileExtension, !fileExtension.isEmpty else { return name }
        return "\(name).\(fileExtension)"
    }
}
