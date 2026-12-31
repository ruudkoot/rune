(* Processes: making them, replacing them, waiting for them and ending them.

   `fork` splits the process in two and is the only way a POSIX program makes
   another; the `exec` family replaces the program that a process is running,
   and never returns. The two together are how a program runs another: fork,
   then exec in the child, then `waitpid` in the parent. `UNIX` wraps that up
   for the common case.

   A child that has ended is remembered until it is waited for, and `wait`
   and `waitpid` report how it ended as an `exit_status`.

   Area: The operating system

   Status: optional

   See also: `POSIX`, `UNIX`, `POSIX_SIGNAL`, `OS_PROCESS`

   Erratum: `POSIX_PROCESS/flexible-types`. The types `signal` and
   `pid` are left flexible here, as on the page; `POSIX` fixes `signal` to
   `Posix.Signal.signal`, and the identities stated only in the text are checked in
   the suite rather than written into the signature.

   Pinned by: `Posix:POSIX/FileSys.uid-is-ProcEnv.uid` *)
signature POSIX_PROCESS =
sig
  (* The type of a signal, the one of `Posix.Signal`. *)
  eqtype signal

  (* The type of the number that names a process. *)
  eqtype pid

  (* `wordToPid w` is the process whose number is `w`. *)
  val wordToPid : SysWord.word -> pid

  (* `pidToWord pid` is the number of `pid`.

     Law: `pidToWord (wordToPid w) = w` for `SysWord.<= (w, SysWord.fromInt
     (valOf Int.maxInt))`

     Counterexample: `let val w = SysWord.+ (SysWord.fromInt (valOf
     Int.maxInt), 0w1) in pidToWord (wordToPid w) = w end`, for the number of a
     process is an int. *)
  val pidToWord : pid -> SysWord.word

  (* `fork ()` splits the process in two, and is `NONE` in the child and `SOME` of the child's number in the parent.

     The child has a copy of everything the parent had: its memory, its open
     descriptors and its current directory.

     Implementation: `Posix.Process.fork/one-fiber`. Of a program with
     several fibers (`Fiber`) the child has the one that called `fork`, as
     the child of a process with several threads has one. To the child the
     others have ended: an `unpark` of one of their waits is `false`, and a
     lock that one of them held stays held, so that a child does best to run
     another program. It ends when its fiber does, as by `OS.Process.exit`.

     Raises: `OS.SysErr` if no process can be made.

     Implementation: `Posix.Process.fork/a-second-vm-where-there-is-none`.
     Windows has no `fork`. There the VM starts a second one of itself and
     hands it this one's whole state -- the heap, the stacks, the program,
     the open files, the sockets and the directory streams -- and the child
     carries on from the `fork` as a copy of the process would. That costs
     about 12 milliseconds, and 3 more for each megabyte of live data, where
     a `fork` the kernel makes costs almost nothing.

     Limitation: `Posix.Process.fork/read-ahead-of-a-pipe`. Where the `fork`
     is that second VM, what the C library has read ahead from a pipe or a
     terminal, and the program has not taken yet, stays with the parent
     alone: an input that can seek is put back to where the program had
     read, and a pipe cannot be. A `fork` the kernel makes gives the child a
     copy of it. *)
  val fork : unit -> pid option

  (* `exec (path, args)` replaces the running program by the one at `path`, and does not return.

     Raises: `OS.SysErr` if the program cannot be run.

     Reading: `Posix.Process.exec/args-and-path`. The first item of `args` is
     the new program's argument zero and is passed as it stands, not replaced
     by `path`. And `path` is a pathname: a name with no slash in it is not
     looked for along `PATH`, which is what `execp` is for.

     Pinned by: `Posix.Process.exec/args`, `Posix.Process.exec/not-searched` *)
  val exec : string * string list -> 'a

  (* `exece (path, args, env)` is `exec` with `env` as the new program's environment.

     Each string of `env` is written `"name=value"`, and the new program has
     those variables and no others: an empty `env` is an empty environment.

     Raises: `OS.SysErr` if the program cannot be run. *)
  val exece : string * string list * string list -> 'a

  (* `execp (file, args)` is `exec` with `file` looked for along `PATH` when it holds no slash.

     Raises: `OS.SysErr` if the program cannot be found or run. *)
  val execp : string * string list -> 'a

  (* Which child `waitpid` is to wait for. *)
  datatype waitpid_arg
    = W_ANY_CHILD        (* any child of this process *)
    | W_CHILD of pid     (* that one child *)
    | W_SAME_GROUP       (* any child in this process's group *)
    | W_GROUP of pid     (* any child in that group *)

  (* How a process ended, or why it stopped. *)
  datatype exit_status
    = W_EXITED                  (* it ended of itself, successfully *)
    | W_EXITSTATUS of Word8.word (* it ended of itself, with that status *)
    | W_SIGNALED of signal      (* a signal ended it *)
    | W_STOPPED of signal       (* a signal stopped it; it has not ended *)

  (* `fromStatus st` is what the status `st` says about how the process ended.

     Implementation: `Posix.Process.fromStatus/status-encoding`. An
     `OS.Process.status` is an `int`: the exit code of a process that ended of
     itself, 256 and the number of the signal that ended it, or 512 and the
     number of the signal that stopped it.

     Pinned by: `Posix.Process.fromStatus/system-*`

     Example: `fromStatus OS.Process.success = W_EXITED`

     Example: `fromStatus (OS.Process.system "exit 3") = W_EXITSTATUS 0w3` *)
  val fromStatus : OS.Process.status -> exit_status

  (* The flags that say what `waitpid` is to wait for. *)
  structure W :
  sig
    include BIT_FLAGS

    (* Report a child that has stopped as well as one that has ended.

       Reading: `Posix.Process.W.untraced/needed-for-stopped`. Without it a
       child that is merely stopped does not end the wait: `waitpid_nh`
       gives `NONE`.

       Implementation: `Posix.Process.W/only-untraced`. It is the only flag
       here; the `WNOHANG` of POSIX is what `waitpid_nh` is, and is added by
       that function itself.

       Pinned by: `Posix.Process.W.untraced/waitpid-without-it` *)
    val untraced : flags
  end

  (* `wait ()` waits for any child to end and is its number and how it ended.

     A command that another fiber runs meanwhile is a child as well
     (`OS.Process.system`).

     Raises: `OS.SysErr` if the process has no child. *)
  val wait : unit -> pid * exit_status

  (* `waitpid (arg, flags)` waits for the child that `arg` names and is its number and how it ended.

     Raises: `OS.SysErr` if there is no such child. *)
  val waitpid : waitpid_arg * W.flags list -> pid * exit_status

  (* `waitpid_nh (arg, flags)` is `waitpid` that does not wait: `NONE` when no such child has ended yet.

     Raises: `OS.SysErr` if there is no such child at all. *)
  val waitpid_nh : waitpid_arg * W.flags list -> (pid * exit_status) option

  (* `exit st` ends the process at once with the status `st`.

     Nothing is flushed and no `OS.Process.atExit` action runs; it is the
     `_exit` of POSIX. *)
  val exit : Word8.word -> 'a

  (* Which process `kill` is to signal. *)
  datatype killpid_arg
    = K_PROC of pid    (* that one process *)
    | K_SAME_GROUP     (* every process in this one's group *)
    | K_GROUP of pid   (* every process in that group *)

  (* `kill (arg, s)` sends the signal `s` to the process or the group that `arg` names.

     Raises: `OS.SysErr` if there is no such process, or the signal may not
     be sent to it. *)
  val kill : killpid_arg * signal -> unit

  (* `alarm t` asks for `Posix.Signal.alrm` in `t`, and is the time left of the alarm that was set before.

     In a program that catches the user's interrupt
     (`Runtime.catchInterrupt`) and has spawned a fiber (`Fiber`) the alarm
     is no signal: it raises `SML90.Interrupt` in the fiber that asked for
     it, whether that runs then or waits.

     Reading: `Posix.Process.alarm/zero-cancels`. A time of zero asks for no
     alarm, as POSIX has it, so it cancels the outstanding one and still
     reports the time that was left of it.

     Pinned by: `Posix.Process.alarm/cancelled`

     Reading: `Posix.Process.alarm/part-of-a-second`. POSIX counts an alarm in
     whole seconds, so a part of one is a whole one: the signal never comes
     before `t` has passed, and a time that is not zero cancels nothing.

     Pinned by: `Posix.Process.alarm/part-of-a-second`

     Example: `alarm Time.zeroTime = Time.zeroTime` when no alarm was set *)
  val alarm : Time.time -> Time.time

  (* `pause ()` waits until a signal arrives. *)
  val pause : unit -> unit

  (* `sleep t` waits for the time `t` and is the time left of it.

     It is the fiber that waits (`Fiber`), and the others of the program run
     meanwhile.

     Reading: `Posix.Process.sleep/time-left`. The page does not say what the
     result is; it is POSIX's "time left", which is zero when the wait ran
     out. A signal cuts no wait short and has a rest left: one that the
     program does not catch ends the program or is passed over, and the one
     that it can catch, the user's interrupt (`Runtime.catchInterrupt`), is
     raised here. So the result is always zero.

     Pinned by: `Posix.Process.sleep/*`

     Example: `sleep Time.zeroTime = Time.zeroTime` *)
  val sleep : Time.time -> Time.time
end
