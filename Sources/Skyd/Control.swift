import Foundation

// Only the logged-in user's GUI process operates Skydive. Each CLI invocation
// creates a private reply FIFO. A request fits in one atomic PIPE_BUF write.
struct Control {
    var directory = Control.defaultDirectory
    private static var defaultDirectory: String {
        let name = Bundle.main.bundleIdentifier == "com.github.azu.skyd.preview" ? "skyd-preview" : "skyd"
        return "/tmp/\(name)-\(getuid())"
    }
    private var path: String { directory + "/control" }

    private var privateDirectory: Bool {
        var info = stat()
        return lstat(directory, &info) == 0 && info.st_uid == getuid() &&
            info.st_mode & S_IFMT == S_IFDIR && info.st_mode & 0o077 == 0
    }

    private func pipeFD(_ path: String, _ flags: Int32) -> Int32 {
        let fd = open(path, flags | O_NOFOLLOW | O_CLOEXEC)
        var info = stat()
        guard fd >= 0 else { return -1 }
        guard fstat(fd, &info) == 0, info.st_uid == getuid(), info.st_mode & S_IFMT == S_IFIFO else {
            close(fd)
            return -1
        }
        return fd
    }

    private func send(_ line: String, _ fd: Int32) -> Bool {
        let payload = line + "\n"
        return payload.withCString { write(fd, $0, payload.utf8.count) == payload.utf8.count }
    }

    private func readLine(_ fd: Int32) -> String? {
        var bytes = [UInt8]()
        var byte: UInt8 = 0
        while bytes.count < 2048 && read(fd, &byte, 1) == 1 {
            if byte == 10 { return String(bytes: bytes, encoding: .utf8) }
            bytes.append(byte)
        }
        return nil
    }

    func request(_ command: Command) -> (Bool, String) {
        let missing = (false, localized("Skyd.app を同じユーザーで起動してください"))
        guard privateDirectory else { return missing }
        let fd = pipeFD(path, O_WRONLY | O_NONBLOCK)
        guard fd >= 0 else { return missing }
        defer { close(fd) }
        let id = UUID().uuidString
        let replyPath = directory + "/" + id
        guard mkfifo(replyPath, 0o600) == 0 else { return (false, localized("応答用パイプを作成できません")) }
        defer { unlink(replyPath) }
        let reply = pipeFD(replyPath, O_RDWR | O_NONBLOCK)
        guard reply >= 0 else { return (false, localized("応答用パイプを開けません")) }
        defer { close(reply) }
        guard send(id + " " + command.rawValue, fd) else { return (false, localized("要求を送信できません")) }
        var item = pollfd(fd: reply, events: Int16(POLLIN), revents: 0)
        guard poll(&item, 1, 20_000) > 0, let line = readLine(reply) else { return (false, localized("Skyd が応答しません")) }
        return (line.hasPrefix("ok "), line)
    }

    func start(handler: @escaping (Command, @escaping (Report) -> Void) -> Void) -> Bool {
        _ = mkdir(directory, 0o700)
        guard privateDirectory, mkfifo(path, 0o600) == 0 || errno == EEXIST else { return false }
        let server = pipeFD(path, O_RDWR)
        guard server >= 0 else { return false }
        DispatchQueue.global(qos: .utility).async {
            while true {
                guard let line = readLine(server) else { continue }
                let parts = line.split(separator: " ")
                guard parts.count == 2, let id = UUID(uuidString: String(parts[0])),
                      let command = Command(rawValue: String(parts[1])) else { continue }
                let client = pipeFD(directory + "/" + id.uuidString, O_WRONLY | O_NONBLOCK)
                guard client >= 0 else { continue }
                handler(command) { report in
                    _ = send((report.ok ? "ok " : "error ") + report.message, client)
                    close(client)
                }
            }
        }
        return true
    }
}
