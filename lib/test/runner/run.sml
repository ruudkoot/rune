(* A run of commands: directories, the environment, verdicts, retention
   and the history. *)
structure Run :> RUN =
struct
  type command = {program : string, args : string list, env : string list option, dir : string option,
                  stdin : string option, timeout : Time.time, cap : int, cpus : int, memory : int,
                  pools : string list, exclusive : bool, after : string list,
                  judge : Supervisor.result * {stdout : string, stderr : string} -> (string * string) option}

  val maxInt = Option.getOpt (Int.maxInt, 1073741823)

  fun addSat (a : int, b : int) : int =
    if a >= maxInt - b then maxInt else a + b

  fun index names =
    let
      val order = Vector.fromList (ListSort.sort
                                    (fn (a, b) => String.compare (Vector.sub (names, a), Vector.sub (names, b)))
                                    (List.tabulate (Vector.length names, fn i => i)))
      fun find p =
        Option.map (fn pos => Vector.sub (order, pos))
          (BinarySearch.find (fn (i, key) => String.compare (Vector.sub (names, i), key)) (order, p))
    in find end

  fun lines file =
    let
      val s = TextIO.openIn file
      val txt = TextIO.inputAll s handle e => (TextIO.closeIn s handle _ => (); raise e)
      val () = TextIO.closeIn s
    in String.fields (fn c => c = #"\n") txt end
    handle IO.Io _ => []

  fun stripNl l =
    if String.isSuffix "\n" l then String.substring (l, 0, size l - 1) else l

  (* bounded-memory ring buffer tail: safe for n <= 0 and huge log files *)
  fun tail (n, file) =
    if n <= 0 then ""
    else
      let
        val s = TextIO.openIn file
        val ring = Array.array (n, "")
        fun go (pos, count) =
          case TextIO.inputLine s of
            NONE => (pos, count)
          | SOME l => (Array.update (ring, pos, stripNl l); go ((pos + 1) mod n, count + 1))
        val (pos, count) = go (0, 0) handle e => (TextIO.closeIn s handle _ => (); raise e)
        val () = TextIO.closeIn s
        val kept = Int.min (n, count)
        val start = if count < n then 0 else pos
      in
        String.concatWith "\n" (List.tabulate (kept, fn i => Array.sub (ring, (start + i) mod n)))
      end
      handle IO.Io _ => ""

  fun ending {stdout, stderr} =
    case (tail (12, stderr), tail (12, stdout)) of
      ("", "") => ""
    | ("", out) => "\n" ^ out
    | (err, _) => "\n" ^ err

  fun exitZero (r : Supervisor.result, files) =
    case (#outcome r, #leaked r) of
      (Supervisor.Exited 0, false) => NONE
    | (Supervisor.Exited 0, true) => SOME ("LEAK", "passed, but left processes behind")
    | (Supervisor.Exited n, _) => SOME ("FAIL", "exit " ^ Int.toString n ^ ending files)
    | (Supervisor.Signalled s, _) => SOME ("CRASH", "ended by signal " ^ Int.toString s ^ ending files)
    | (Supervisor.TimedOut, _) => SOME ("TIMEOUT", "ran past its time" ^ ending files)
    | (Supervisor.Capped, _) => SOME ("FAIL", "its output passed its cap")
    | (Supervisor.Cancelled, _) => SOME ("SKIP", "a test it waits for did not pass")
    | (Supervisor.Failed m, _) => SOME ("ERROR", "not started: " ^ m)

  fun shell (script, cpus) =
    {program = "/bin/sh", args = ["sh", "-c", script], env = NONE, dir = SOME ".", stdin = NONE,
     timeout = Time.fromSeconds 3600, cap = 0, cpus = cpus, memory = 0, pools = [], exclusive = false, after = [],
     judge = exitZero}

  (* ---- files and directories *)
  fun isLink p = OS.FileSys.isLink p handle OS.SysErr _ => false
  fun isDir p = OS.FileSys.isDir p handle OS.SysErr _ => false
  fun entries path =
    let
      val d = OS.FileSys.openDir path
      fun go acc = case OS.FileSys.readDir d of NONE => acc | SOME n => go (n :: acc)
      val res = go [] handle e => (OS.FileSys.closeDir d handle _ => (); raise e)
      val () = OS.FileSys.closeDir d
    in res end
    handle OS.SysErr _ => []
  (* a tree, each directory opened to its owner before its entries go: a
     test may leave one that is not writable, as an install's staged tree *)
  fun rmTree path =
    if isLink path then OS.FileSys.remove path
    else if isDir path then
      ((Posix.FileSys.chmod (path, Posix.FileSys.S.flags [Posix.FileSys.ST.mode (Posix.FileSys.stat path), Posix.FileSys.S.irwxu])
        handle OS.SysErr _ => ());
       List.app (fn n => rmTree (path ^ "/" ^ n)) (entries path); OS.FileSys.rmDir path)
    else OS.FileSys.remove path handle OS.SysErr _ => ()
  fun treeBytes path =
    if isLink path then 0
    else if isDir path then List.foldl (fn (n, s) => addSat (s, treeBytes (path ^ "/" ^ n))) 0 (entries path)
    else (Position.toInt (OS.FileSys.fileSize path) handle Overflow => maxInt | OS.SysErr _ => 0)
  (* a directory and its parents. Two jobs may create one directory at the
     same time: the second finds it there, which is what it wanted. *)
  fun mkdirs path =
    let
      fun go (_, []) = ()
        | go (pre, a :: rest) =
            let val p = if pre = "" then (if a = "" then "/" else a) else if pre = "/" then "/" ^ a else pre ^ "/" ^ a
            in
              if a = "" orelse isDir p then ()
              else (OS.FileSys.mkDir p handle e as OS.SysErr _ => if isDir p then () else raise e);
              go (p, rest)
            end
    in go ("", String.fields (fn c => c = #"/") path) end

  val accept = ref false

  (* the runs kept in the directory of runs, this one among them *)
  val keepRuns = 5

  (* a word as the shell reads it back *)
  fun quote w =
    if w <> "" andalso CharVector.all (fn c => Char.isAlphaNum c orelse Char.contains "/._-=+:,@%" c) w then w
    else "'" ^ String.translate (fn #"'" => "'\\''" | c => str c) w ^ "'"

  fun pad5 i = StringCvt.padLeft #"0" 5 (Int.toString i)
  fun safe path =
    let
      val cleaned =
        String.translate (fn #"/" => "__" | #"\\" => "__" | #" " => "_" | #"\000" => "_" | c => str c) path
    in
      if cleaned = "" orelse cleaned = "." orelse cleaned = ".." then "_" ^ cleaned else cleaned
    end

  (* the runner's environment, without what would make a make inside a job
     part of the runner's own make, or force colour: MAKEFLAGS keeps the
     variables set on make's command line, and loses its jobs and its
     jobserver *)
  fun makeflags kv =
    let
      val words = String.tokens (fn c => c = #" ") (String.extract (kv, size "MAKEFLAGS=", NONE))
      val kept = List.filter (fn w => not (String.isPrefix "-j" w orelse String.isPrefix "--jobserver" w)) words
    in if List.all (fn w => w = "--") kept then NONE else SOME ("MAKEFLAGS=" ^ String.concatWith " " kept) end
  fun defaultEnv () =
    List.mapPartial (fn kv => if String.isPrefix "MAKEFLAGS=" kv then makeflags kv
                              else if List.exists (fn p => String.isPrefix p kv)
                                                  ["MAKELEVEL=", "MFLAGS=", "FORCE_COLOR=", "CLICOLOR_FORCE="] then NONE
                              else SOME kv)
                    (Posix.ProcEnv.environ ())

  (* the verdicts that fail a run *)
  fun failing v = not (List.exists (fn x => x = v) ["PASS", "SKIP", "ACCEPTED", "FLAKY", "QUARANTINED"])

  (* ---- the targets the tests need (testing-time M8) *)
  type make = {command : string, forced : string list, build : bool}

  fun say s = (TextIO.output (TextIO.stdOut, s); TextIO.flushOut TextIO.stdOut)

  (* the words of xs, sorted, each once *)
  fun distinct xs = ListSort.sortUnique String.compare xs

  (* make's environment: the runner's, without the programs a test gives
     the commands it runs (a run inside a test, as the matrix of
     native/basis-stress or portability/matrix, has RUNE=bin/rune-stack):
     the targets are made as the tree's Makefile makes them, and the
     scripts it writes from these (bin/rune-stack from RUNE) do not run
     what the test was given. A variable on make's command line stays, in
     MAKEFLAGS. *)
  val testPrograms = ["RUNE", "RUNEVM", "RUNEVM_REGISTER", "RUNEDOC", "RUNE_HEAP"]
  fun makeEnv () =
    List.filter (fn kv => not (List.exists (fn v => String.isPrefix (v ^ "=") kv) testPrograms)) (defaultEnv ())

  (* a make in the tree, alone and to its end, its output and errors to the
     file log: whether it exited with 0. The make is the command line's
     words, which the shell splits; Ctrl-C ends it, and is raised again *)
  fun makeAlone (command, root, args, log) =
    let
      val ended = ref false
      val c = {program = "/bin/sh", args = ["sh", "-c", "exec 2>&1; exec " ^ command ^ " \"$@\"", "make"] @ args,
               env = makeEnv (), dir = root, stdin = "/dev/null", stdout = log, stderr = "/dev/null",
               timeout = Time.fromSeconds (24 * 3600), cap = 0, cost = 1.0, cpus = 1, memory = 0, pools = [],
               exclusive = false, failedLast = false, deps = []} : Supervisor.command
    in
      Supervisor.run {commands = Vector.fromList [c], cpus = 1, memory = 0,
                      finished = fn (_, r) => (ended := (#outcome r = Supervisor.Exited 0); Supervisor.Passed),
                      tick = fn _ => ()};
      !ended
    end

  fun forcedArgs forced = List.concat (List.map (fn f => ["-o", f]) forced)

  (* the target a line of make's --debug=b says it must remake: Must remake
     target 'T'. (a backquote before T before make 4) *)
  fun remade line =
    let val prefix = "Must remake target "
    in
      if String.isPrefix prefix line andalso size line >= size prefix + 4 andalso String.isSuffix "'." line
      then SOME (String.substring (line, size prefix + 1, size line - size prefix - 3))
      else NONE
    end

  fun stale {make = {command, forced, ...} : make, root, targets, log} =
    if null targets then []
    else
      let
        val _ = makeAlone (command, root, ["-n", "-k", "--debug=b"] @ forcedArgs forced @ targets, log)
        val ls = lines log
        val must = StringSet.fromList (List.mapPartial remade ls)
      in
        (* a make that did not get as far as its goals says nothing of them *)
        if not (List.exists (String.isPrefix "Updating goal targets") ls) then targets
        else List.filter (fn t => StringSet.member (must, t)) targets
      end

  (* a target as make reads it, in a rule *)
  fun escape t = String.translate (fn #"$" => "$$" | c => str c) t

  (* make's options beside -k and -j: each recipe's output in one piece,
     printed when it ends (--output-sync=target), not cut into by another's,
     and before it why its target was made (--trace) *)
  val makeOptions = ["--output-sync=target", "--trace"]

  (* Makes targets, -k and on cpus processors, and is those it made: each
     target is the prerequisite of a phony goal of its own whose recipe says
     it was made, which make runs only when the target was made or up to
     date. The goals are in a makefile of their own, read after the tree's
     (the log's name and .mk), not in --eval, which make passes on in
     MAKEFLAGS to every command of a recipe: an environment that large is
     more than a Rune program's Posix.ProcEnv.environ gives whole. A goal
     writes its target to a file of its own as well (the log's name and
     .made), which is what the run reads: in make's output its line could
     begin in the middle of another's, as it did beside MLKit, which writes
     "[reading source file: F", "]" and the line's end apart (nightly
     49151800718). *)
  fun build {command, root, cpus, targets, log} =
    let
      val goal = fn t => "rune-test-made/" ^ escape t
      val madeFile = OS.Path.mkAbsolute {path = log ^ ".made", relativeTo = OS.FileSys.getDir ()}
      val qMade = escape (quote madeFile)
      val rules = ".PHONY:" ^ String.concat (List.map (fn t => " " ^ goal t) targets) ^ "\n"
                  ^ String.concat (List.map (fn t =>
                                               let val qt = escape (quote t)
                                               in goal t ^ ": " ^ escape t ^ " ; @printf '%s\\n' " ^ qt ^ " >> "
                                                  ^ qMade ^ "; echo " ^ escape (quote ("rune-test made " ^ t)) ^ "\n"
                                               end)
                                            targets)
      val goals = OS.Path.mkAbsolute {path = log ^ ".mk", relativeTo = OS.FileSys.getDir ()}
      val () = FileIo.writeTextAtomic (goals, rules)
      val () = FileIo.writeText (madeFile, "")
      val makefile =
        case List.find (fn m => OS.FileSys.access (root ^ "/" ^ m, [])) ["GNUmakefile", "makefile", "Makefile"] of
          SOME m => m
        | NONE => "Makefile"
      val _ = makeAlone (command, root, ["-k", "-j", Int.toString (Int.max (1, cpus))] @ makeOptions
                                        @ ["-f", makefile, "-f", goals]
                                        @ List.map (fn t => "rune-test-made/" ^ t) targets, log)
      val made = StringSet.fromList (lines madeFile)
    in List.filter (fn t => StringSet.member (made, t)) targets end

  (* make's errors in the file log of its output (makeOptions): each line of
     make's that says a recipe failed ("make: *** [FILE:LINE: T] Error N")
     after the output of that recipe, from the line where --trace said why
     T was made, at most n lines of it (its first and its last); and each
     that says a target has no rule. The first count of them, and how many
     there were. Under -k and -j the end of make's output is whatever
     finished last, MLKit's build of another target say, not the failure. *)
  fun makeErrors (n, count, log) =
    let
      val ls = Vector.fromList (lines log)
      fun isError l = String.isSubstring ": *** " l andalso not (String.isSuffix "(ignored)" l)
      (* the text after the last sep in s, or s, in O(|s|) without allocating substrings *)
      fun afterLast (sep, s) =
        let
          val slen = size sep
          val nlen = size s
          fun matchAt (i, k) =
            k >= slen orelse (String.sub (s, i + k) = String.sub (sep, k) andalso matchAt (i, k + 1))
          fun go i =
            if i < 0 then s
            else if matchAt (i, 0) then String.extract (s, i + slen, NONE)
            else go (i - 1)
        in if slen = 0 orelse slen > nlen then s else go (nlen - slen) end
      (* T of "*** [FILE:LINE: T] ...", the target whose recipe failed *)
      fun failedTarget l =
        let val (_, from) = Substring.position "*** [" (Substring.full l)
        in
          if Substring.isEmpty from then NONE
          else
            let
              val inner = Substring.string (Substring.triml 5 from)
              fun close i = if i < 0 then NONE else if String.sub (inner, i) = #"]" then SOME i else close (i - 1)
            in Option.map (fn i => afterLast (": ", String.substring (inner, 0, i))) (close (size inner - 1)) end
        end
      (* the line where --trace began T's output, the nearest before i *)
      fun start (i, t) =
        let
          val key = "target '" ^ t ^ "'"
          fun go j = if j < 0 then NONE
                     else let val l = Vector.sub (ls, j)
                          in if String.isSubstring key l andalso not (isError l)
                                andalso not (String.isSubstring "not remade because of errors" l)
                             then SOME j else go (j - 1) end
        in go (i - 1) end
      fun block i =
        let
          val from = case failedTarget (Vector.sub (ls, i)) of
                       NONE => i
                     | SOME t => getOpt (start (i, t), Int.max (0, i - n + 1))
          (* a line of --trace names every prerequisite newer than its target *)
          val cut = fn l => if size l > 300 then String.substring (l, 0, 300) ^ " ..." else l
          val span = List.tabulate (i - from + 1, fn k => cut (Vector.sub (ls, from + k)))
          val k = length span
        in if k <= n then span else hd span :: "..." :: List.drop (span, k - (n - 2)) end
      val errors = List.filter (fn i => isError (Vector.sub (ls, i))) (List.tabulate (Vector.length ls, fn i => i))
    in (List.map block (List.take (errors, Int.min (count, length errors))), length errors) end

  (* what a run says of the targets make could not make: make's errors
     (makeErrors), or the end of its output where it said none *)
  fun couldNot (failed, log) =
    let val (blocks, total) = makeErrors (14, 6, log)
    in
      "rune-test: make could not make " ^ String.concatWith " " failed
      ^ (if null blocks then "; the end of its output:\n" ^ tail (20, log)
         else "; make's errors, each after the output of the recipe that failed:\n"
              ^ String.concatWith "\n" (List.concat blocks)
              ^ (if total > length blocks
                 then "\n(" ^ Int.toString (total - length blocks) ^ " more errors in " ^ log ^ ")" else ""))
      ^ "\n"
    end

  (* One make at a time in a tree, among runs too: a lock on a file of its
     build directory, which ends with the process that holds it. Where the
     system has no such locks, nothing waits. *)
  fun locked (root, f) =
    let
      val () = mkdirs (root ^ "/build")
      val file = root ^ "/build/rune-test-make.lock"
      val fd = SOME (Posix.FileSys.creat (file, Posix.FileSys.S.flags [Posix.FileSys.S.irusr, Posix.FileSys.S.iwusr]))
               handle OS.SysErr _ => NONE
      fun lock t = Posix.IO.FLock.flock {ltype = t, whence = Posix.IO.SEEK_SET, start = Position.fromInt 0,
                                         len = Position.fromInt 0, pid = NONE}
      val () =
        case fd of
          NONE => ()
        | SOME d =>
            (ignore (Posix.IO.setlk (d, lock Posix.IO.F_WRLCK))
             handle OS.SysErr _ =>
               (say ("rune-test: waiting for another run's make in this tree (" ^ file ^ ")\n");
                ignore (Posix.IO.setlkw (d, lock Posix.IO.F_WRLCK)) handle OS.SysErr _ => ()))
      fun release () = case fd of NONE => () | SOME d => (Posix.IO.close d handle OS.SysErr _ => ())
    in (f () before release ()) handle e => (release (); raise e) end

  fun seconds t = Real.fmt (StringCvt.FIX (SOME 1)) (Time.toReal t) ^ " s"

  (* the targets of the tests that will run, made or questioned: those
     that are not made or are out of date, and why *)
  fun prepare {make as {command, build = building, ...} : make, root, runDir, cpus, targets} =
    if null targets then []
    else if not building then
      let
        val log = runDir ^ "/make-question.log"
        val out = stale {make = make, root = root, targets = targets, log = log}
      in
        say ("rune-test: " ^ Int.toString (length targets) ^ " targets needed, not made (--no-build)"
             ^ (if null out then ", all up to date\n"
                else "; missing or out of date: " ^ String.concatWith " " out ^ "\n"));
        List.map (fn t => (t, "is missing or out of date, and the run does not build (--no-build): make " ^ t)) out
      end
    else
      let
        val log = runDir ^ "/make.log"
        val () = say ("rune-test: making " ^ Int.toString (length targets) ^ " targets the tests need ("
                      ^ command ^ " -k -j " ^ Int.toString cpus ^ " " ^ String.concatWith " " makeOptions
                      ^ "; its output in " ^ log ^ ")\n")
        val t0 = Time.now ()
        val made = StringSet.fromList (locked (root, fn () => build {command = command, root = root, cpus = cpus, targets = targets, log = log}))
        val failed = List.filter (fn t => not (StringSet.member (made, t))) targets
      in
        if null failed then (say ("rune-test: made in " ^ seconds (Time.- (Time.now (), t0)) ^ "\n"); [])
        else
          (say (couldNot (failed, log));
           List.map (fn t => (t, "make could not make it: make " ^ t ^ " (the run's output of make: " ^ log ^ ")"))
                    failed)
      end

  fun makeFirst {make as {command, ...} : make, root, cpus, targets} =
    if null targets then false
    else
      let
        val () = mkdirs (root ^ "/build")
        val log = root ^ "/build/rune-test-first.log"
        val out = stale {make = make, root = root, targets = targets, log = log}
      in
        if null out then false
        else
          let
            val () = say ("rune-test: making first " ^ Int.toString (length out) ^ " targets the inventory lists tests from ("
                          ^ command ^ " -k -j " ^ Int.toString (Int.max (1, cpus)) ^ "; its output in " ^ log ^ ")\n")
            val made = StringSet.fromList (locked (root, fn () => build {command = command, root = root, cpus = cpus, targets = out, log = log}))
            val failed = List.filter (fn t => not (StringSet.member (made, t))) out
          in
            if null failed then () else say (couldNot (failed, log));
            true
          end
      end

  fun run {tests, root, out, history, cpus, memory, keep, reader, capabilities, strict, quarantine, about, make} =
    let
      val cpus = Int.max (1, cpus)
      val memory = Int.max (0, memory)
      val stamp = Date.fmt "%Y%m%d-%H%M%S" (Date.fromTimeLocal (Time.now ()))
                  ^ "-" ^ SysWord.fmt StringCvt.DEC (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      val runDir = out ^ "/" ^ stamp
      (* Only finished runs take part in retention. Another invocation can
         still be writing an older directory, regardless of its age or how
         many newer runs have finished. Legacy runs have both reports and
         no running marker. An interrupted run is left for explicit cleanup. *)
      val () = mkdirs out
      fun completed n =
        let val dir = out ^ "/" ^ n
        in OS.FileSys.access (dir ^ "/complete", []) orelse
           (not (OS.FileSys.access (dir ^ "/running", [])) andalso
            OS.FileSys.access (dir ^ "/summary.md", []) andalso
            OS.FileSys.access (dir ^ "/junit.xml", [])) end
      val earlier = ListSort.sort (fn (a, b) => String.compare (b, a))
                      (List.filter (fn n => size n > 15 andalso Char.isDigit (String.sub (n, 0))
                                            andalso completed n) (entries out))
      (* an old run that cannot be removed stays, and is said: the run goes on *)
      fun prune n =
        rmTree (out ^ "/" ^ n)
        handle e => (TextIO.output (TextIO.stdErr, "rune-test: cannot remove the old run " ^ out ^ "/" ^ n ^ ": "
                                                   ^ (case e of OS.SysErr (m, _) => m | _ => exnMessage e) ^ "\n");
                     TextIO.flushOut TextIO.stdErr)
      val () = List.app prune (List.drop (earlier, Int.min (length earlier, keepRuns - 1)))
      val () = mkdirs (runDir ^ "/j")
      val () = FileIo.writeText (runDir ^ "/running", "")
      (* the run's directory and the tree's, as a job finds them *)
      val absRun = OS.FileSys.fullPath runDir
      val absRoot = OS.FileSys.fullPath root
      val hist = ref (TestHistory.read history)
      val (pending, runnable) = List.partition (fn (_, m : Test.meta, _) => isSome (#pending m)) tests
      val runnable = Vector.fromList runnable
      val n = Vector.length runnable
      (* what each test needs and the machine lacks: such a test does not
         run, and is skipped, or fails when the run must be complete *)
      val unmet = Vector.map (fn (_, meta : Test.meta, _) => Requirements.missing (capabilities, #requires meta)) runnable
      (* the targets the tests that run need, made first: a test whose
         target is not made does not run, and is an error *)
      (* Ctrl-C raises Interrupt, in the make and in the loop, which ends
         every group *)
      val _ = Runtime.catchInterrupt ()
      val unmade =
        SOME (prepare {make = make, root = absRoot, runDir = absRun, cpus = cpus,
                       targets = distinct (List.concat (List.tabulate (n, fn i =>
                                                          if null (Vector.sub (unmet, i)) then #needs (#2 (Vector.sub (runnable, i)))
                                                          else [])))})
        handle SML90.Interrupt => NONE
      val makeInterrupted = not (isSome unmade)
      val unmadeMap = StringMap.fromList (getOpt (unmade, []))
      val unmadeOf = Vector.map (fn (_, meta : Test.meta, _) =>
                                   List.mapPartial (fn t => StringMap.find (unmadeMap, t))
                                                   (distinct (#needs meta)))
                                runnable
      (* what a test that does not run is: a capability it lacks, then a
         target it lacks *)
      val blocked =
        Vector.mapi (fn (i, (path, meta : Test.meta, _)) =>
                       case (Vector.sub (unmet, i), Vector.sub (unmadeOf, i)) of
                         ([], []) => NONE
                       | ([], whys) => SOME ("ERROR", "needs a target that " ^ String.concatWith "; " whys)
                       | (needs, _) =>
                           SOME (if strict {path = path, tags = #tags meta} then "ERROR" else "SKIP",
                                 "needs " ^ String.concatWith "; " (List.map (fn (cap, hint) => cap ^ " (" ^ hint ^ ")") needs)))
                    runnable
      (* a test's suite and tags, for its event *)
      fun label (path, meta : Test.meta) = {suite = Costs.suite {path = path, tags = #tags meta}, tags = #tags meta}
      val labels = Vector.map (fn (path, meta, _) => label (path, meta)) runnable
      (* a test tagged flaky runs once more when it fails, and is FLAKY when
         it passes then *)
      val retried = Array.array (n, false)
      val today = Date.fmt "%Y-%m-%d" (Date.fromTimeLocal (Time.now ()))
      val index = index (Vector.map #1 runnable)
      val env = defaultEnv ()
      fun jobDir i = runDir ^ "/j/" ^ pad5 i
      fun place d = if String.isPrefix "/" d then d else if d = "." then absRoot else absRoot ^ "/" ^ d
      val commands =
        Vector.mapi (fn (i, (path, meta : Test.meta, c : command)) =>
                       let
                         (* no more CPUs than the run has, and the job told how many *)
                         val n = Int.max (1, Int.min (cpus, getOpt (#cpus meta, #cpus c)))
                       in
                         mkdirs (jobDir i);
                         {program = if isSome (Vector.sub (blocked, i)) then "/bin/sh" else #program c,
                          args = if isSome (Vector.sub (blocked, i)) then ["sh", "-c", "exit 0"] else #args c,
                          env = ("RUNE_TEST_CPUS=" ^ Int.toString n) :: ("RUNE_TEST_RUN=" ^ absRun)
                                :: ("RUNE_TEST_ROOT=" ^ absRoot)
                                :: (if !accept then ["RUNE_TEST_ACCEPT=1"] else [])
                                @ (if #build make then [] else ["RUNE_TEST_NO_BUILD=" ^ absRoot])
                                @ getOpt (#env c, env),
                          dir = case #dir c of NONE => jobDir i | SOME d => place d,
                          stdin = getOpt (#stdin c, "/dev/null"), stdout = jobDir i ^ "/stdout",
                          stderr = jobDir i ^ "/stderr", timeout = getOpt (#timeout meta, #timeout c), cap = #cap c,
                          cost = getOpt (TestHistory.cost (!hist, path), 1.0), cpus = n,
                          memory = getOpt (#memory meta, #memory c), pools = #pools c, exclusive = #exclusive c,
                          failedLast = TestHistory.failedLast (!hist, path),
                          deps = List.mapPartial index (#after c)} : Supervisor.command
                       end)
                    runnable
      (* validate dependency graph before opening events.jsonl so cycles do not leak FDs *)
      val _ =
        if makeInterrupted then ()
        else
          ignore (Scheduler.plan (Vector.map (fn (c : Supervisor.command) =>
                                                {cost = #cost c, cpus = #cpus c, memory = #memory c, pools = #pools c,
                                                 exclusive = #exclusive c, failedLast = #failedLast c, deps = #deps c})
                                             commands))
      val report = Report.start {reader = reader, events = runDir ^ "/events.jsonl", total = length tests, about = about}
      val freed = ref 0 and kept = ref 0
      val () =
        List.app (fn (path, meta : Test.meta, _) =>
                    let val {suite, tags} = label (path, meta)
                    in
                      Report.test (report, {path = path, suite = suite, tags = tags, verdict = "SKIP",
                                            reason = valOf (#pending meta), wall = Time.zeroTime, user = Time.zeroTime,
                                            system = Time.zeroTime, peakResident = 0, outputBytes = 0, kept = [],
                                            command = "", rerun = ""})
                    end)
                 pending
      fun finished (i, r : Supervisor.result) =
        let
          val (path, meta : Test.meta, c) = Vector.sub (runnable, i)
          val sc = Vector.sub (commands, i)
          val files = {stdout = #stdout sc, stderr = #stderr sc}
          val cancelled = #outcome r = Supervisor.Cancelled
          val verdict =
            if cancelled then SOME ("SKIP", "a test it waits for did not pass")
            else case Vector.sub (blocked, i) of
                   NONE => #judge c (r, files)
                 | why => why
          val flaky = List.exists (fn t => t = "flaky") (#tags meta) andalso not (isSome (Vector.sub (blocked, i)))
        in
          (* a flaky test's first failure: run it again, in a fresh directory *)
          if flaky andalso not (Array.sub (retried, i)) andalso (case verdict of SOME (v, _) => failing v | NONE => false)
             andalso not cancelled
          then (Array.update (retried, i, true); rmTree (jobDir i); mkdirs (jobDir i); Supervisor.Again)
          else conclude (i, r, path, c, sc, files, cancelled, verdict)
        end
      and conclude (i, r, path, c, sc, files, cancelled, verdict) =
        let
          val verdict =
            case verdict of
              NONE => if Array.sub (retried, i) then SOME ("FLAKY", "failed, then passed when run again") else NONE
            | SOME (v, why) =>
                if not (failing v) then verdict
                else
                  (* a failure that a quarantine covers fails nothing until its date *)
                  case Expectations.judge (quarantine, {way = "rune-test", path = path, label = NONE, passed = false, today = today}) of
                    Expectations.Quarantined l => SOME ("QUARANTINED", why ^ "\n  quarantined: " ^ #reason l)
                  | Expectations.Expired l => SOME (v, why ^ "\n  its quarantine has ended: " ^ Expectations.describe l)
                  | _ => verdict
          val bytes = treeBytes (jobDir i)
          val keptDirs =
            if cancelled orelse (not (isSome verdict) andalso not keep) then (freed := addSat (!freed, bytes); rmTree (jobDir i); [])
            else
              let
                val baseTarget = runDir ^ "/" ^ (if isSome verdict then "failed/" else "passed/") ^ safe path
                val target = if OS.FileSys.access (baseTarget, []) then baseTarget ^ "-" ^ pad5 i else baseTarget
              in kept := addSat (!kept, bytes); mkdirs (OS.Path.dir target); OS.FileSys.rename {old = jobDir i, new = target}; [target] end
              handle OS.SysErr _ => [jobDir i]
          val (v, reason) = getOpt (verdict, ("PASS", ""))
          val {suite, tags} = Vector.sub (labels, i)
        in
          if cancelled then ()
          else hist := TestHistory.record (!hist, {path = path, wall = Time.toReal (#wall r), passed = not (failing v)});
          (if not (isSome verdict) orelse v = "FLAKY" then Supervisor.Passed else Supervisor.NotPassed) before
          Report.test (report, {path = path, suite = suite, tags = tags, verdict = v, reason = reason, wall = #wall r, user = #user r,
                                system = #system r, peakResident = #peakResident r, outputBytes = #outputBytes r,
                                kept = keptDirs,
                                command = "cd " ^ (if #dir sc = jobDir i then (case keptDirs of [d] => d | _ => #dir sc)
                                                   else #dir sc)
                                          ^ " && RUNE_TEST_ROOT=" ^ quote absRoot ^ " RUNE_TEST_RUN="
                                          ^ quote absRun ^ " " ^ String.concatWith " " (List.map quote (#args c)),
                                rerun = "bin/rune-test run '" ^ path ^ "'"})
        end
      val interrupted =
        makeInterrupted orelse
        ((Supervisor.run {commands = commands, cpus = cpus, memory = memory, finished = finished,
                          tick = fn running => Report.tick (report, running)}; false)
         handle SML90.Interrupt => true)
      val () = TestHistory.write (history, !hist) handle IO.Io _ => () | OS.SysErr _ => ()
      val ok = Report.finish (report, {cpus = cpus, freed = !freed, keptBytes = !kept})
      val () = if interrupted then () else
        OS.FileSys.rename {old = runDir ^ "/running", new = runDir ^ "/complete"}
    in
      ok andalso not interrupted
    end
end
