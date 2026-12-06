import Darwin
import Foundation

/// Keeps traversal inside the selected directory and refuses symbolic links at every level.
final class LocalFolder {
    private let descriptor: Int32

    init(_ directory: URL) throws {
        guard directory.isFileURL else { throw ContentError.unreadable("selected folder") }
        descriptor = open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else { throw ContentError.unreadable("selected folder") }
    }

    deinit {
        close(descriptor)
    }

    func read(_ components: [String], limit: Int) throws -> Data {
        let path = components.joined(separator: "/")
        guard let filename = components.last,
              components.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." && !$0.contains("/") && !$0.contains("\0") }) else {
            throw ContentError.unreadable(path)
        }
        var parent = dup(descriptor)
        guard parent >= 0 else { throw ContentError.unreadable(path) }
        defer { close(parent) }
        for component in components.dropLast() {
            let child = openat(parent, component, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard child >= 0 else { throw ContentError.unreadable(path) }
            close(parent)
            parent = child
        }
        let file = openat(parent, filename, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard file >= 0 else { throw ContentError.unreadable(path) }
        let handle = FileHandle(fileDescriptor: file, closeOnDealloc: true)
        var result = stat()
        guard fstat(file, &result) == 0, result.st_mode & S_IFMT == S_IFREG,
              result.st_size >= 0, result.st_size <= limit else {
            throw ContentError.unreadable(path)
        }

        var bytes = Data()
        bytes.reserveCapacity(Int(result.st_size))
        while let chunk = try handle.read(upToCount: min(65_536, limit - bytes.count + 1)), !chunk.isEmpty {
            guard chunk.count <= limit - bytes.count else { throw ContentError.unreadable(path) }
            bytes.append(chunk)
        }
        return bytes
    }
}
