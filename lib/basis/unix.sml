(* Unix: running a program and talking to it through pipes.

   Implements: UNIX where type exit_status = Posix.Process.exit_status
   where type signal = Posix.Signal.signal

   Status: optional *)
structure Unix =
struct
  type signal = Posix.Signal.signal
  (* "If an implementation provides both the Posix and Unix structures, then
     Posix.Process.exit_status and exit_status must be the same type." *)
  datatype exit_status = datatype Posix.Process.exit_status

  val fromStatus = Posix.Process.fromStatus

  (* What is left of a process: how to talk to it, and what became of it.
     The two type variables say which kind of stream has been asked for, as
     the specification's signature does; the value is the same either way. *)
  datatype ('a, 'b) proc =
    Proc of {pid : Posix.Process.pid,
             child : RuneChild.child,
             status : Posix.Process.exit_status option ref,
             lock : RuneLock.lock}               (* one fiber waits for its end *)

  local
    val spawn = _prim "posix_spawn" : string * string list * string list * int * int list -> int
    (* The program is started with the ends of two pipes as its standard
       input and output, as fork, dup2 and exec would start it, but by the
       system, without the fork, which not every system has (Windows). "If the
       child process fails to execute the command (i.e., the execve call
       fails), then it should exit with a status code of 126": so it does
       where the system forks a child first (POSIX); where it knows at once
       that the program cannot be run (Windows), this raises SysErr, which the
       specification of executeInEnv allows too. *)
    fun start (path, args, env) =
      let
        val (pid, child) =
          RuneChild.start (fn fds => spawn (path, path :: args, getOpt (env, []), if isSome env then 2 else 0, fds))
      in
        Proc {pid = Posix.Process.wordToPid (SysWord.fromInt pid), child = child, status = ref NONE, lock = RuneLock.lock ()}
      end
  in
    fun executeInEnv (path, args, env) = start (path, args, SOME env)
    fun execute (path, args) = start (path, args, NONE)
  end

  fun textInstreamOf (Proc {child, ...}) = RuneChild.textInstreamOf child
  fun textOutstreamOf (Proc {child, ...}) = RuneChild.textOutstreamOf child
  fun streamsOf p = (textInstreamOf p, textOutstreamOf p)
  fun binInstreamOf (Proc {child, ...}) = RuneChild.binInstreamOf child
  fun binOutstreamOf (Proc {child, ...}) = RuneChild.binOutstreamOf child

  local
    (* The OS.Process.status of an exit_status, which Posix.Process.fromStatus
       turns back into it. *)
    fun number s = SysWord.toInt (Posix.Signal.toWord s)
    fun toStatus W_EXITED = OS.Process.success
      | toStatus (W_EXITSTATUS w) = RuneStatus.fromInt (Word8.toInt w)
      | toStatus (W_SIGNALED s) = RuneStatus.fromInt (256 + number s)
      | toStatus (W_STOPPED s) = RuneStatus.fromInt (512 + number s)
  in
    (* "closes the input and output streams associated with pr, and then
       suspends the current process until the system process corresponding
       to pr terminates"; the status is kept, so that asking twice gives the
       same answer, and so do two fibers that ask at once, of which one
       waits. Without W.untraced, waitpid does not return for a process that
       is only stopped. *)
    fun reap (Proc {pid, child, status, lock}) =
      RuneLock.holding (lock, fn () => case !status of
        SOME s => toStatus s
      | NONE =>
          let
            val () = RuneChild.close child
            val (_, s) = Posix.Process.waitpid (Posix.Process.W_CHILD pid, [])
          in status := SOME s; toStatus s end)
  end

  fun kill (Proc {pid, ...}, signal) = Posix.Process.kill (Posix.Process.K_PROC pid, signal)
  (* "executes all actions registered with OS.Process.atExit, flushes and
     closes all I/O streams opened using the Library, then terminates": the
     VM's exit flushes the files, which is all a stream over one has to
     write, since such a stream holds nothing of its own whatever mode it
     reports. A stream over a writer a program supplied is flushed by the
     library. *)
  local
    val exit' = _prim "exit" : int -> 'a
  in
    fun exit (status : Word8.word) = (RuneExit.run (); exit' (Word8.toInt status))
  end
end
