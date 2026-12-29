import ImageIO
import OSLog
import UIKit
import UniformTypeIdentifiers

final class ShareViewController: UIViewController {
    private let log = Logger(subsystem: "com.animalRecord.animalRecord", category: "SharedFiles")
    private let appGroup = "group.com.animalRecord.animalRecord.shared"
    private let queueFile = "shared_files.json"
    private let processingQueue = DispatchQueue(label: "com.animalrecord.share.processing")
    private var didStartProcessing = false
    private let statusLabel = UILabel()
    private let doneButton = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        statusLabel.text = "Preparando archivo para Animal Record..."
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        doneButton.setTitle("Listo", for: .normal)
        doneButton.titleLabel?.font = .preferredFont(forTextStyle: .headline)
        doneButton.isHidden = true
        doneButton.addTarget(
            self,
            action: #selector(closeExtension),
            for: .touchUpInside
        )

        let stack = UIStackView(arrangedSubviews: [statusLabel, doneButton])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            doneButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !didStartProcessing else { return }
        didStartProcessing = true
        importAttachments()
    }

    private func importAttachments() {
        guard let extensionItems = extensionContext?.inputItems as? [NSExtensionItem]
        else {
            finish(importSucceeded: false)
            return
        }

        let providers = extensionItems.flatMap { $0.attachments ?? [] }
        let attachments = providers.compactMap { provider in
            supportedTypeIdentifier(for: provider).map { (provider, $0) }
        }
        guard attachments.count == 1, let (provider, identifier) = attachments.first else {
            finish(importSucceeded: false)
            return
        }
        log.info("Extension received a photo")
        loadAttachment(from: provider, typeIdentifier: identifier) { [weak self] file in
            guard let self else { return }
            self.processingQueue.async {
                let saved = file.map { self.persist([$0]) } ?? false
                if !saved, let path = file?["path"] {
                    try? FileManager.default.removeItem(atPath: path)
                }
                DispatchQueue.main.async {
                    self.finish(importSucceeded: saved)
                }
            }
        }
    }

    private func supportedTypeIdentifier(for provider: NSItemProvider) -> String? {
        provider.registeredTypeIdentifiers.first {
            UTType($0)?.conforms(to: .image) == true
        } ?? (provider.hasItemConformingToTypeIdentifier(UTType.image.identifier)
            ? UTType.image.identifier : nil)
    }

    private func loadAttachment(
        from provider: NSItemProvider,
        typeIdentifier: String,
        completion: @escaping ([String: String]?) -> Void
    ) {
        // The temporary file is only valid during the provider callback.
        provider.loadFileRepresentation(forTypeIdentifier: typeIdentifier) { [weak self] url, _ in
            guard let self else { return }
            if let url,
               let source = CGImageSourceCreateWithURL(url as CFURL, nil),
               let file = self.savePhoto(source, name: provider.suggestedName, write: { destination in
                   try FileManager.default.copyItem(at: url, to: destination)
               }) {
                completion(file)
                return
            }

            provider.loadDataRepresentation(forTypeIdentifier: typeIdentifier) { data, _ in
                if let data, let file = self.savePhotoData(data, name: provider.suggestedName) {
                    completion(file)
                    return
                }
                guard provider.canLoadObject(ofClass: UIImage.self) else {
                    completion(nil)
                    return
                }
                provider.loadObject(ofClass: UIImage.self) { object, _ in
                    guard let image = object as? UIImage,
                          let data = image.jpegData(compressionQuality: 0.95) else {
                        completion(nil)
                        return
                    }
                    completion(self.savePhotoData(data, name: provider.suggestedName))
                }
            }
        }
    }

    private func savePhotoData(_ data: Data, name: String?) -> [String: String]? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return savePhoto(source, name: name) { try data.write(to: $0, options: .atomic) }
    }

    // A provider can report public.image or suggest a filename that does not
    // match the bytes. Use the encoded format for both MIME and extension.
    private func savePhoto(
        _ source: CGImageSource,
        name: String?,
        write: (URL) throws -> Void
    ) -> [String: String]? {
        guard let identifier = CGImageSourceGetType(source),
              let type = UTType(identifier as String), type.conforms(to: .image),
              let suffix = type.preferredFilenameExtension,
              let mime = type.preferredMIMEType,
              let container = FileManager.default.containerURL(
                  forSecurityApplicationGroupIdentifier: appGroup
              ) else { return nil }

        let directory = container.appendingPathComponent("shared_files", isDirectory: true)
        let stem = ((name ?? "") as NSString).lastPathComponent as NSString
        let base = stem.deletingPathExtension.trimmingCharacters(in: .whitespacesAndNewlines)
        let filename = (base.isEmpty ? "image" : base) + "." + suffix
        let destination = directory.appendingPathComponent(UUID().uuidString + "." + suffix)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try write(destination)
            return ["path": destination.path, "name": filename, "mimeType": mime]
        } catch {
            log.error("Photo write failed, code: \((error as NSError).code)")
            return nil
        }
    }

    private func persist(_ newFiles: [[String: String]]) -> Bool {
        guard !newFiles.isEmpty,
              let container = FileManager.default.containerURL(
                  forSecurityApplicationGroupIdentifier: appGroup
              )
        else { return false }

        let queueURL = container.appendingPathComponent(queueFile)
        var files: [[String: String]] = []
        if let data = try? Data(contentsOf: queueURL),
           let existingFiles = try? JSONSerialization.jsonObject(with: data)
               as? [[String: String]] {
            files = existingFiles
        }
        files.append(contentsOf: newFiles)

        do {
            let data = try JSONSerialization.data(withJSONObject: files)
            try data.write(to: queueURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    private func finish(importSucceeded: Bool) {
        guard importSucceeded, let url = URL(string: "animalrecord-share://shared") else {
            log.error("Photo import failed")
            statusLabel.text = "No se pudo guardar la foto. Inténtalo con una sola imagen."
            doneButton.isHidden = false
            return
        }

        log.info("Photo queued for Runner")
        // A share extension cannot rely on iOS launching its containing app.
        statusLabel.text = "Archivo preparado. Abre Animal Record para completar la subida."
        doneButton.isHidden = false
        extensionContext?.open(url) { [weak self] opened in
            guard opened else {
                self?.log.info("iOS declined the open request")
                return
            }
            DispatchQueue.main.async { self?.closeExtension() }
        }
    }

    @objc private func closeExtension() {
        guard doneButton.isEnabled else { return }
        doneButton.isEnabled = false
        extensionContext?.completeRequest(returningItems: nil)
    }
}
