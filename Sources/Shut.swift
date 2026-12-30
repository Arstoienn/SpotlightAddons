import Foundation

// A program asked for its --help, shut in: it may read, but write nothing and reach no network; it has a terminal of
// its own, as some say nothing without one, with no one at it; and after two seconds it is ended, with whatever it
// has started. Only for a program that is installed already, and of which nothing is said anywhere else.
enum Shut {
    private static let rules = "(version 1)(allow default)(deny network*)(deny file-write*)(allow file-write* (regex #\"^/dev/\"))(deny appleevent-send)(deny signal (target others))"

    static func help(_ path: String) -> String? {
        var ours: Int32 = 0, theirs: Int32 = 0, size = winsize(ws_row: 200, ws_col: 160, ws_xpixel: 0, ws_ypixel: 0)
        guard openpty(&ours, &theirs, nil, nil, &size) == 0 else { return nil }
        defer { close(ours) }
        var actions: posix_spawn_file_actions_t?, how: posix_spawnattr_t?
        posix_spawn_file_actions_init(&actions); posix_spawnattr_init(&how)
        defer { posix_spawn_file_actions_destroy(&actions); posix_spawnattr_destroy(&how) }
        for i in 0...2 as ClosedRange<Int32> { posix_spawn_file_actions_adddup2(&actions, theirs, i) }
        // A session of its own, so that all it starts can be ended with it; and nothing of this app's open to it.
        posix_spawnattr_setflags(&how, Int16(POSIX_SPAWN_SETSID | POSIX_SPAWN_CLOEXEC_DEFAULT))
        let words = ["/usr/bin/sandbox-exec", "-p", rules, path, "--help"]
        let place = ["PATH=\((path as NSString).deletingLastPathComponent):/usr/bin:/bin", "HOME=/var/empty", "TERM=dumb", "COLUMNS=160", "PAGER=cat", "NO_COLOR=1", "LANG=en_US.UTF-8"]
        var argv = words.map { strdup($0) } + [nil], envp = place.map { strdup($0) } + [nil]
        defer { (argv + envp).forEach { free($0) } }
        var pid: pid_t = 0
        let started = posix_spawn(&pid, words[0], &actions, &how, &argv, &envp)
        close(theirs)
        guard started == 0 else { return nil }
        var data = Data(), buffer = [UInt8](repeating: 0, count: 65536)
        let end = Date().addingTimeInterval(2)
        while Date() < end, data.count < 400_000 {
            var wait = pollfd(fd: ours, events: Int16(POLLIN), revents: 0)
            guard poll(&wait, 1, 100) > 0 else { continue }
            let n = read(ours, &buffer, buffer.count)
            if n <= 0 { break }
            data.append(contentsOf: buffer[0..<n])
        }
        kill(-pid, SIGKILL)
        var status: Int32 = 0
        waitpid(pid, &status, 0)
        let text = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\r", with: "").replacingOccurrences(of: "\u{1B}\\[[0-9;?]*[A-Za-z]", with: "", options: .regularExpression)
            .components(separatedBy: "\n").map { $0.replacingOccurrences(of: "\t", with: "        ") }.joined(separator: "\n")
        return text.contains(where: \.isLetter) ? text : nil
    }
}
