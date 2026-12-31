(* The process itself: its environment, the commands it runs, and how it
   ends.

   `exit` ends the program the orderly way: the actions given to `atExit` are
   run, the streams are flushed, and only then does the process stop.
   `terminate` stops it at once, without any of that.

   Area: The operating system

   See also: `OS`, `UNIX`, `POSIX_PROCESS`, `TIME` *)
signature OS_PROCESS =
sig
  (* The type of what a program ends with, and what a command it ran ended with.

     Implementation: `OS.Process.status/of-a-command`. The status of a
     command that `system` ran is its exit code, or 256 plus the number of
     the signal that ended it, which `Posix.Process.fromStatus` decodes. *)
  type status

  (* The status of a program that did what it was meant to do; there is only one. *)
  val success : status

  (* A status of a program that did not; there are others.

     Example: `isSuccess failure = false` *)
  val failure : status

  (* `isSuccess st` is `true` when `st` is a status of a program that succeeded.

     Reading: `OS.Process.isSuccess/killed-is-not-success`. A command that a
     signal ended has not succeeded: from `UNIX`, this is true only where
     `Posix.Process.fromStatus` gives `W_EXITED`.

     Pinned by: `OS.Process.isSuccess/killed-by-signal`

     Example: `isSuccess success = true` *)
  val isSuccess : status -> bool

  (* `system cmd` runs `cmd` and is the status it ended with.

     A command that the shell cannot find ends with the shell's status 127,
     which is no success.

     Raises: `OS.SysErr` if the command could not be run at all.

     Reading: `OS.Process.system/a-real-shell`. A shell runs the command, so
     redirection, sequencing and variables work; it runs in the current
     directory, and `system` returns only once the command is done. What the
     process has buffered is neither lost nor written twice by running one.

     Pinned by: `OS.Process.system/*`

     Limitation: `OS.Process.system/a-wait-for-any-child`. Of a program with
     several fibers (`Fiber`) the others run while the command does, and it
     is a child of the process like any other: a fiber that waits for any
     child meanwhile (`Posix.Process.wait`) waits for this one too, and may
     be given its end, of which `system` then hears nothing and raises
     `OS.SysErr` (`ECHILD`). One that waits for a child of its own by its
     number does not.

     Example: `isSuccess (system "true") = true`

     Example: `isSuccess (system "exit 3") = false` *)
  val system : string -> status

  (* `atExit f` asks for `f` to be run when the program ends.

     Implementation: `OS.Process.atExit/how-actions-run`. The actions run in
     the reverse of the order they were given in, at a normal end and at
     `exit` but not at `terminate` and not after an uncaught exception. The
     exception of an action that raises is dropped and the others run, and
     an action that calls `atExit` registers nothing. One that calls `exit`
     has the actions after it run first, and the program ends with the status
     that it gives. Of a program with
     several fibers (`Fiber`) the one that calls `exit` runs them, or the
     first where that comes to its end, once: another that calls `exit`
     while they run waits for the end. *)
  val atExit : (unit -> unit) -> unit

  (* `exit st` ends the program with the status `st`, after running the `atExit` actions and flushing the streams.

     Reading: `OS.Process.exit/what-is-flushed`. "Flushes and closes all I/O
     streams" reaches the streams the library still holds output for, over
     writers a program supplied; what a stream on a file holds the VM writes
     itself, whatever ends the program.

     Implementation: `OS.Process.exit/other-fibers`. In a program with
     several fibers (`Fiber`) the others go on until what was written by the
     time that the actions were over has been taken, as by a fiber that reads
     a pipe of the program's own. What they write later is dropped where it
     would have to wait. The same holds where the first fiber comes to its
     end. An uncaught exception waits for the standard output and error
     alone, and the others run no more.

     No interrupt keeps `exit` from ending the program: it raises nothing. A
     `Fiber.interrupt` may cut short an `atExit` action that waits, and
     nothing else of the end. The user's interrupt, where the program
     catches it, is from then on for the fiber that calls `exit`, and also
     ends the wait for what was written.

     Implementation: `OS.Process.exit/status-of-a-command`. The status of a
     command that `system` ran keeps its exit code, and one of a command that
     a signal ended, which no exit code can express, ends the program as
     `failure` does, as the specification's implementation note asks.

     Pinned by: `OS.Process.exit/keeps-the-exit-code-of-a-command`,
     `OS.Process.exit/signal-status-is-failure` *)
  val exit : status -> 'a

  (* `terminate st` ends the program with the status `st` at once.

     No `atExit` action runs and nothing the library holds is flushed. *)
  val terminate : status -> 'a

  (* `getEnv name` is `SOME` of the value of the environment variable `name`, or `NONE`.

     On Windows names and values use WTF-8: Unicode is UTF-8, and lone
     UTF-16 surrogates round-trip as three bytes. Other malformed input
     raises `OS.SysErr` with `ilseq`; an absent variable is `NONE`.

     Reading: `OS.Process.getEnv/the-whole-name`. The whole name must match:
     a name that merely begins with one that is set does not, and neither
     does a name with `"=value"` attached. A command run by `system` inherits
     this environment and cannot change it.

     Pinned by: `OS.Process.getEnv/*`

     Example: `getEnv "A_VARIABLE_THAT_NOBODY_SETS" = NONE` *)
  val getEnv : string -> string option

  (* `sleep t` waits for the time `t`, and returns at once when `t` is not positive.

     Nothing is raised, whatever `t` is, but where the program catches the
     user's interrupt (`Runtime.catchInterrupt`): that ends the wait and is
     raised there. It is the fiber that waits (`Fiber`), and the others of
     the program run meanwhile.

     Example: `(sleep (Time.fromReal ~1.0); "returned") = "returned"` *)
  val sleep : Time.time -> unit
end
