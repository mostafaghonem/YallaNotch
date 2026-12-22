import Darwin

/// The processes above a session's, to find the app it runs in.
public enum ProcessAncestry {
    /// `pid` and its parents, nearest first, up to the system's own.
    public static func chain(from pid: Int32, parent: (Int32) -> Int32?) -> [Int32] {
        var chain: [Int32] = []
        var next: Int32? = pid
        while let current = next, current > 1, !chain.contains(current) {
            chain.append(current)
            next = parent(current)
        }
        return chain
    }

    /// Nil for a process that is not there.
    public static func parent(of pid: Int32) -> Int32? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var query = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&query, u_int(query.count), &info, &size, nil, 0) == 0, size > 0, info.kp_proc.p_pid == pid
        else { return nil }
        return info.kp_eproc.e_ppid
    }
}
