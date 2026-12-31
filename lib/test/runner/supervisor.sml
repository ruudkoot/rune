(* The supervisor: children in groups, reaped with what they cost, ended
   for their time or their output, and the scheduler's admission. *)
structure Supervisor :> SUPERVISOR =
struct
  type command = {program : string, args : string list, env : string list, dir : string,
                  stdin : string, stdout : string, stderr : string, timeout : Time.time, cap : int,
                  cost : real, cpus : int, memory : int, pools : string list, exclusive : bool,
                  failedLast : bool, deps : int list}
  datatype outcome = Exited of int | Signalled of int | TimedOut | Capped | Cancelled | Failed of string
  datatype verdict = Passed | NotPassed | Again
  type result = {outcome : outcome, wall : Time.time, user : Time.time, system : Time.time,
                 peakResident : int, outputBytes : int, leaked : bool}

  fun outcomeName (Exited n) = "exit " ^ Int.toString n
    | outcomeName (Signalled s) = "signal " ^ Int.toString s
    | outcomeName TimedOut = "timeout"
    | outcomeName Capped = "output cap"
    | outcomeName Cancelled = "cancelled"
    | outcomeName (Failed m) = "not started: " ^ m

  val maxInt = Option.getOpt (Int.maxInt, 1073741823)

  fun addSat (a : int, b : int) : int =
    if a >= maxInt - b then maxInt else a + b

  fun size path =
    (Position.toInt (OS.FileSys.fileSize path)
     handle Overflow => maxInt
          | OS.SysErr _ => 0)

  (* a file's descriptor, by number, for Subprocess; and the descriptor to close *)
  fun openIn path = Posix.FileSys.openf (path, Posix.FileSys.O_RDONLY, Posix.FileSys.O.flags [])
  fun create path = Posix.FileSys.creat (path, Posix.FileSys.S.flags [Posix.FileSys.S.irusr, Posix.FileSys.S.iwusr,
                                                                      Posix.FileSys.S.irgrp, Posix.FileSys.S.iroth])
  fun number fd = SysWord.toInt (Posix.FileSys.fdToWord fd)
  fun closeQuiet fd = Posix.IO.close fd handle OS.SysErr _ => ()

  val term = Posix.Signal.term
  val kill = Posix.Signal.kill
  val probe = Posix.Signal.fromWord 0w0
  (* the grace a group has between TERM and KILL *)
  val grace = Time.fromSeconds 2

  datatype state =
      Waiting
    | Running of {pid : int, start : Time.time, killedAt : Time.time option,
                  sigkilled : bool, why : outcome option, others : int list}
    | Done of bool

  fun signalGroup (pid, s) = (Subprocess.kill (pid, s); true) handle OS.SysErr _ => false

  fun elapsed (now, start) =
    if Time.>= (now, start) then Time.- (now, start) else Time.zeroTime

  (* The groups of the processes under these, apart from their own: a job
     may start a program in a group of its own, to end it as one, and a
     signal to the job's group does not reach that. From Linux' /proc, each
     process with its parent and its group; none where there is no /proc.
     Asked before the job is sent anything, since a process whose parent
     has ended is under nobody. Never the runner's own group. *)
  fun processes () =
    let
      val dir = OS.FileSys.openDir "/proc"
      fun one name =
        let
          val file = TextIO.openIn ("/proc/" ^ name ^ "/stat")
          val line = TextIO.inputAll file before TextIO.closeIn file
          (* PID (NAME) STATE PARENT GROUP ..., and a name may have any character *)
          val (_, rest) = Substring.splitr (fn c => c <> #")") (Substring.full line)
        in
          case String.tokens Char.isSpace (Substring.string rest) of
            _ :: parent :: group :: _ =>
              (case (Int.fromString name, Int.fromString parent, Int.fromString group) of
                 (SOME p, SOME q, SOME g) => SOME (p, q, g)
               | _ => NONE)
          | _ => NONE
        end
        handle IO.Io _ => NONE   (* it has ended *)
      fun all found =
        case OS.FileSys.readDir dir of
          NONE => found
        | SOME name =>
            all (if CharVector.all Char.isDigit name then case one name of SOME p => p :: found | NONE => found else found)
    in all [] before OS.FileSys.closeDir dir end
    handle OS.SysErr _ => []
  fun groupsUnder pids =
    let
      val table = processes ()
      fun mem (x : int, xs) = List.exists (fn y => y = x) xs
      fun under known =
        case List.filter (fn (pid, parent, _) => mem (parent, known) andalso not (mem (pid, known))) table of
          [] => known
        | more => under (List.map #1 more @ known)
      val tree = under pids
      val mine = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpgrp ()))
    in
      List.foldl (fn ((pid, _, group), groups) =>
                    if mem (pid, tree) andalso group > 1 andalso group <> mine andalso not (mem (group, pids))
                       andalso not (mem (group, groups))
                    then group :: groups else groups)
                 [] table
    end

  (* A child's address space: 16 GiB, so that a test that grows without
     end stops there rather than taking the machine's memory, and every
     process it starts with it (a soft limit, which a child may lower but
     not raise past). None for a sanitizer's job, which reserves terabytes
     for its shadow memory: one whose program, arguments or environment
     name a sanitizer (asan, msan, tsan, ubsan, -fsanitize). None too where
     an int cannot hold it (a host's 32-bit int), as nothing spawns there. *)
  fun sanitizer (c : command) =
    List.exists (fn s =>
      let val low = String.map Char.toLower s
      in List.exists (fn w => String.isSubstring w low) ["asan", "msan", "tsan", "ubsan", "sanitize"] end)
      (#program c :: #args c @ #env c)

  fun addressSpace (c : command) =
    case Int.precision of
      SOME p => if p > 40 andalso not (sanitizer c) then SOME (16 * 1024 * 1024 * 1024) else NONE
    | NONE => if sanitizer c then NONE else SOME (16 * 1024 * 1024 * 1024)

  fun start (c : command) =
    let
      val i = openIn (#stdin c)
      val out = create (#stdout c) handle e => (closeQuiet i; raise e)
      val err = create (#stderr c) handle e => (closeQuiet i; closeQuiet out; raise e)
      val pid =
        Subprocess.spawn {program = #program c, args = #args c, env = SOME (#env c), search = false,
                          dir = SOME (#dir c), stdin = SOME (number i), stdout = SOME (number out),
                          stderr = SOME (number err), group = true,
                          limits = {addressSpace = addressSpace c, cpuTime = NONE,
                                    fileSize = if #cap c > 0 then SOME (#cap c) else NONE, core = SOME 0}}
        handle e => (closeQuiet i; closeQuiet out; closeQuiet err; raise e)
    in
      closeQuiet i; closeQuiet out; closeQuiet err; pid
    end

  fun run {commands : command vector, cpus, memory, finished, tick} =
    let
      val n = Vector.length commands
      val plan =
        Scheduler.plan (Vector.map (fn (c : command) =>
                                      {cost = #cost c, cpus = #cpus c, memory = #memory c, pools = #pools c,
                                       exclusive = #exclusive c, failedLast = #failedLast c, deps = #deps c})
                                   commands)
      val sched = Scheduler.start plan
      val state = Array.array (n, Waiting)
      val running : (int * int) list ref = ref []   (* pid, index *)
      val lastLook = ref (Runtime.clock ())
      fun command i = Vector.sub (commands, i)
      fun nothing () = {outcome = Cancelled, wall = Time.zeroTime, user = Time.zeroTime, system = Time.zeroTime,
                        peakResident = 0, outputBytes = 0, leaked = false}
      (* a job ended: told, and the jobs that waited for it cancelled when
         it did not end well *)
      fun finish (i, r) =
        case finished (i, r) of
          Again => (Array.update (state, i, Waiting); Scheduler.retry (sched, i))
        | v =>
            let val ok = v = Passed
            in
              Array.update (state, i, Done ok);
              List.app (fn j => (Array.update (state, j, Done false); ignore (finished (j, nothing ()))))
                       (Scheduler.ended (sched, i, ok))
            end
      fun admit () =
        let
          fun launch i =
            (let val pid = start (command i)
             in Array.update (state, i, Running {pid = pid, start = Runtime.clock (), killedAt = NONE,
                                                 sigkilled = false, why = NONE, others = []});
                running := (pid, i) :: !running
             end)
            handle OS.SysErr (m, _) => finish (i, {outcome = Failed m, wall = Time.zeroTime, user = Time.zeroTime,
                                                   system = Time.zeroTime, peakResident = 0, outputBytes = 0,
                                                   leaked = false})
        in
          List.app launch (Scheduler.admit (sched, {cpus = cpus, memory = memory}))
        end
      fun reap () =
        if null (!running) then false
        else
          case Subprocess.poll NONE of
            NONE => false
          | SOME {pid, status, user, system, peakResident} =>
              (case List.find (fn (p, _) => p = pid) (!running) of
                 NONE => true   (* a child this loop did not start *)
               | SOME (_, i) =>
                   let
                     val () = running := List.filter (fn (p, _) => p <> pid) (!running)
                     val (startT, why, others) = case Array.sub (state, i) of
                                                   Running {start, why, others, ...} => (start, why, others)
                                                 | _ => (Runtime.clock (), NONE, [])
                     (* the group outlived its leader: kill the rest *)
                     val leaked = signalGroup (pid, probe) andalso (ignore (signalGroup (pid, kill)); true)
                     val () = List.app (fn g => ignore (signalGroup (g, kill))) others
                     val c = command i
                     val outcome =
                       case why of
                         SOME w => w
                       | NONE =>
                           case status of
                             Posix.Process.W_EXITED => Exited 0
                           | Posix.Process.W_EXITSTATUS w => Exited (Word8.toInt w)
                           | Posix.Process.W_SIGNALED s => Signalled (SysWord.toInt (Posix.Signal.toWord s))
                           | Posix.Process.W_STOPPED s =>
                               (ignore (signalGroup (pid, kill));
                                (ignore (Subprocess.wait (SOME pid)) handle OS.SysErr _ => ());
                                Signalled (SysWord.toInt (Posix.Signal.toWord s)))
                     val outBytes = size (#stdout c)
                     val errBytes = size (#stderr c)
                     val bytes = addSat (outBytes, errBytes)
                     (* output that hit RLIMIT_FSIZE or exceeded the combined cap is Capped *)
                     val capped =
                       #cap c > 0
                       andalso (outBytes >= #cap c orelse errBytes >= #cap c orelse bytes > #cap c)
                     val outcome = if capped andalso not (isSome why) then Capped else outcome
                     val r = {outcome = outcome, wall = elapsed (Runtime.clock (), startT), user = user, system = system,
                              peakResident = peakResident, outputBytes = bytes, leaked = leaked}
                   in
                     finish (i, r); true
                   end)
      fun watch () =
        let
          val now = Runtime.clock ()
          val look = Time.> (elapsed (now, !lastLook), Time.fromMilliseconds 50)
          val () = if look then lastLook := now else ()
          fun one (_, i) =
            case Array.sub (state, i) of
              Running {pid, start = startT, killedAt, sigkilled, why, others} =>
                (case (why, killedAt) of
                   (NONE, _) =>
                     let
                       val c = command i
                       val reason =
                         if Time.> (elapsed (now, startT), #timeout c) then SOME TimedOut
                         else if look andalso #cap c > 0
                                 andalso addSat (size (#stdout c), size (#stderr c)) > #cap c then SOME Capped
                         else NONE
                     in
                       case reason of
                         NONE => ()
                       | SOME w =>
                           let val others = groupsUnder [pid]
                           in List.app (fn g => ignore (signalGroup (g, term))) (pid :: others);
                              Array.update (state, i, Running {pid = pid, start = startT, killedAt = SOME now,
                                                               sigkilled = false, why = SOME w, others = others})
                           end
                     end
                 | (SOME _, SOME k) =>
                     if not sigkilled andalso Time.> (elapsed (now, k), grace) then
                       (List.app (fn g => ignore (signalGroup (g, kill))) (pid :: others);
                        Array.update (state, i, Running {pid = pid, start = startT, killedAt = killedAt,
                                                         sigkilled = true, why = why, others = others}))
                     else ()
                 | _ => ())
            | _ => ()
        in
          List.app one (!running)
        end
      fun busy () = not (Scheduler.finished sched)
      fun loop () =
        if not (busy ()) then ()
        else
          (admit ();
           if reap () then ()
           else (watch (); tick (length (!running)); OS.Process.sleep (Time.fromMilliseconds 2));
           loop ())
    in
      loop ()
      handle e =>
        (let val pids = List.map #1 (!running)
         in List.app (fn g => ignore (signalGroup (g, kill))) (pids @ groupsUnder pids) end;
         List.app (fn (pid, _) => ignore (Subprocess.wait (SOME pid)) handle OS.SysErr _ => ()) (!running);
         raise e)
    end
end
