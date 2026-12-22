/// Ties a long-running program to the life of the app, however the app ends.
///
/// The app gives the shell a pipe as standard input and never writes to it. The system closes the
/// pipe when the app dies, even by `kill -9`, and then the shell ends the program. The program
/// alone keeps standard output, so the app sees end-of-file as soon as it dies.
public enum ShellWrapper {
    /// Nothing is spliced into this text: the program and its arguments are `"$@"`.
    ///
    /// The second kill is for a program that misses or ignores the first. The adapter does when
    /// SIGTERM reaches it before its run loop has started.
    public static let script = """
        "$@" &
        child=$!
        exec >&-
        while read -r _; do :; done
        kill "$child" 2>/dev/null
        tries=0
        while kill -0 "$child" 2>/dev/null && [ "$tries" -lt 10 ]; do
            sleep 0.1
            tries=$((tries + 1))
        done
        kill -9 "$child" 2>/dev/null
        exit 0
        """

    public static func command(running program: [String]) -> AdapterCommand {
        AdapterCommand(executable: "/bin/sh", arguments: ["-c", script, "sh"] + program)
    }
}
