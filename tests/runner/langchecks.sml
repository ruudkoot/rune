(* Shared compiler/runtime fixture verdicts, separated from inventory creation.
   A judge is given the path a program's siblings are named from, its base:
   `tests/lang/NAME` for a program of tests/lang, `tests/hs/lang/NAME` for
   one of rhc's, whether the program is the file `NAME.hs` or the directory
   `NAME/` (Lang.programsOf). *)
structure LangChecks =
struct
  val env = Sh.env
  val exists = Sh.exists
  val read = Sh.read
  val write = Sh.write
  (* with --accept, a golden file that differs is written, by one way only *)
  fun accept (writes, file, text) =
    if writes andalso !Run.accept then (write (file, text); SOME ("ACCEPTED", "wrote " ^ file)) else NONE
  fun firstLine s = case String.fields (fn c => c = #"\n") s of l :: _ => l | [] => ""
  (* the first line, with its end, as head -1 gives it *)
  fun headLine s = case CharVector.findi (fn (_, c) => c = #"\n") s of
                     SOME (i, _) => String.substring (s, 0, i + 1)
                   | NONE => s

  (* where two texts first differ, for a failure *)
  fun firstDifference (expected, actual) =
    let
      fun go (n, e :: es, a :: as') = if e = a then go (n + 1, es, as') else SOME (n, e, a)
        | go (n, e :: _, []) = SOME (n, e, "(nothing)")
        | go (n, [], a :: _) = SOME (n, "(nothing)", a)
        | go (_, [], []) = NONE
      fun lines s = String.fields (fn c => c = #"\n") s
    in
      case go (1, lines expected, lines actual) of
        SOME (n, e, a) => "\nfirst at line " ^ Int.toString n ^ ":\n  expected: " ^ e ^ "\n  actual:   " ^ a
      | NONE => ""
    end

  (* a program compiled: with nothing said, or with the warnings of its
     `.cwarn` *)
  fun compileJudge (writes, base) (r : Supervisor.result, files as {stderr, ...}) =
    case #outcome r of
      Supervisor.Exited 0 =>
        let
          val cerr = read stderr
          val cwarn = base ^ ".cwarn"
        in
          if exists cwarn then
            if cerr = read cwarn then NONE
            else case accept (writes, cwarn, cerr) of
                   SOME a => SOME a
                 | NONE => SOME ("FAIL", "compiler warnings differ from " ^ cwarn ^ firstDifference (read cwarn, cerr))
          else if cerr = "" then NONE
          else SOME ("FAIL", "unexpected compiler output: " ^ firstLine cerr)
        end
    | Supervisor.Exited _ => SOME ("FAIL", "compile error: " ^ firstLine (read stderr))
    | _ => Run.exitZero (r, files)

  (* a program refused, with the text of its `.expected` in the first line
     of what the compiler says *)
  fun errorJudge (writes, base) (r : Supervisor.result, files as {stderr, ...}) =
    case #outcome r of
      Supervisor.Exited 0 => SOME ("FAIL", "expected a compile error but compilation succeeded")
    | Supervisor.Exited _ =>
        let
          val expected = base ^ ".expected"
          (* as $(cat FILE) gives it: without the newlines at its end *)
          val text = let fun drop (#"\n" :: cs) = drop cs | drop cs = cs
                     in String.implode (rev (drop (rev (String.explode (read expected))))) end
          val line = firstLine (read stderr)
          (* what --accept writes: the line without its place and "error: " *)
          fun message l =
            case CharVector.findi (fn (_, c) => c = #" ") l of
              SOME (i, _) => if String.isPrefix " error: " (String.extract (l, i, NONE))
                             then String.extract (l, i + size " error: ", NONE) else l
            | NONE => l
        in
          if exists expected andalso String.isSubstring text line then NONE
          else case accept (writes, expected, message line ^ "\n") of
                 SOME a => SOME a
               | NONE => if not (exists expected) then SOME ("FAIL", "missing " ^ expected)
                         else SOME ("FAIL", "error message mismatch: " ^ line ^ "\n  expected it to contain: " ^ text)
        end
    | _ => Run.exitZero (r, files)

  (* A program of tests/lang or tests/errors checked with --typecheck-only
     (Lang.typecheck), which makes no code and types every functor
     application by the functor's signature alone (docs/plans/functors-units.md,
     D15): judged as the compile is -- accepted with the warnings of its
     `.cwarn`, or refused with its `.expected` text in the first line -- but
     where a sibling says that the check follows the Definition where the
     compile does not yet (docs/language.md, the deviation Functors): a
     program of tests/lang that it refuses, with the text of its
     `.typecheck-error` in the first line, or one of tests/errors that it
     accepts, saying what its `.typecheck-ok` holds (nothing, mostly).
     `accepts` says which: a program the compile accepts (of tests/lang), or
     one it refuses (of tests/errors) *)
  fun typecheckJudge (accepts, base) (r : Supervisor.result, files as {stderr, ...}) =
    let
      (* as $(cat FILE) gives it: without the newlines at its end *)
      fun text f = let fun drop (#"\n" :: cs) = drop cs | drop cs = cs
                   in String.implode (rev (drop (rev (String.explode (read f))))) end
      fun accepted (warnings, why) =
        case #outcome r of
          Supervisor.Exited 0 =>
            let val err = read stderr
            in
              if err = read warnings then NONE
              else SOME ("FAIL", "--typecheck-only: what it says differs from " ^ (if exists warnings then warnings else "nothing")
                                 ^ firstDifference (read warnings, err))
            end
        | Supervisor.Exited _ => SOME ("FAIL", "--typecheck-only refuses it" ^ why ^ ": " ^ firstLine (read stderr))
        | _ => Run.exitZero (r, files)
      fun refused (expected, why) =
        case #outcome r of
          Supervisor.Exited 0 => SOME ("FAIL", "--typecheck-only accepts it" ^ why)
        | Supervisor.Exited _ =>
            let val line = firstLine (read stderr)
            in
              if exists expected andalso String.isSubstring (text expected) line then NONE
              else SOME ("FAIL", "--typecheck-only: error message mismatch: " ^ line ^ "\n  expected it to contain: " ^ text expected)
            end
        | _ => Run.exitZero (r, files)
    in
      if accepts then
        if exists (base ^ ".typecheck-error") then refused (base ^ ".typecheck-error", ", where its .typecheck-error says it refuses it")
        else accepted (base ^ ".cwarn", ", which the compile accepts")
      else if exists (base ^ ".typecheck-ok") then accepted (base ^ ".typecheck-ok", ", where its .typecheck-ok says it accepts it")
      else refused (base ^ ".expected", ", which the compile refuses")
    end

  (* the exit status a program's `.exitcode` gives, or 0 *)
  fun expectedCode base =
    let val f = base ^ ".exitcode"
    in if exists f then getOpt (Int.fromString (read f), ~1) else 0 end

  (* a program run, by its siblings (Lang's header) *)
  fun runJudge (writes, base) (r : Supervisor.result, files as {stdout, stderr}) =
    let
      val name = OS.Path.file base
      val dir = OS.Path.dir stdout
      (* the first of the checks that fails, in run-tests.sh's order *)
      fun first [] = NONE
        | first ((fails, why) :: rest) = if fails () then SOME ("FAIL", why ()) else first rest
    in
      case #outcome r of
        Supervisor.Exited code =>
          (* the same in a run of the host compilers' bytes: the stack way's run *)
          if exists (dir ^ "/same") then NONE
          else
            let
              val err = read stderr
              val out = read stdout
              val expected = read (base ^ ".expected")
              val restoring = exists (base ^ ".restore")
              val img = dir ^ "/tests/out/" ^ name ^ ".img"
              fun rcode () = getOpt (Int.fromString (read (dir ^ "/restored.code")), ~1)
            in
              first
                [(fn () => code <> expectedCode base,
                  fn () => "exit code " ^ Int.toString code ^ ", expected " ^ Int.toString (expectedCode base) ^ ": "
                           ^ firstLine err),
                 (fn () => not (exists (base ^ ".expected")), fn () => "missing " ^ base ^ ".expected"),
                 (fn () => out <> expected andalso not (isSome (accept (writes, base ^ ".expected", out))),
                  fn () => "stdout differs from " ^ base ^ ".expected" ^ firstDifference (expected, out)),
                 (fn () => exists (base ^ ".stderr") andalso err <> read (base ^ ".stderr"),
                  fn () => "stderr differs from " ^ base ^ ".stderr" ^ firstDifference (read (base ^ ".stderr"), err)),
                 (fn () => exists (base ^ ".stderr-head") andalso headLine err <> read (base ^ ".stderr-head"),
                  fn () => "runtime error differs from " ^ base ^ ".stderr-head: " ^ firstLine err),
                 (fn () => restoring andalso not (exists img), fn () => "no tests/out/" ^ name ^ ".img to restore"),
                 (fn () => restoring andalso rcode () <> 0,
                  fn () => "--restore exited " ^ Int.toString (rcode ()) ^ ": " ^ firstLine (read (dir ^ "/restored.err"))),
                 (fn () => restoring andalso read (dir ^ "/restored") <> read (base ^ ".restore"),
                  fn () => "restored stdout differs from " ^ base ^ ".restore"
                           ^ firstDifference (read (base ^ ".restore"), read (dir ^ "/restored")))]
            end
      | _ => Run.exitZero (r, files)
    end

  (* what ThreadSanitizer (bin/runevm-tsan) said in a run whose standard
     error is `stderr`: its reports go to files tsan.PID in the run's
     directory (`tsanOptions`), so that a child's are seen too, or to
     standard error where a program was started without the options. The
     distinct last lines of the reports, each naming the race's place, with
     how often each came *)
  (* (die_after_fork=0: the child of a process of several threads may start threads of its own) *)
  val tsanOptions = "TSAN_OPTIONS=\"die_after_fork=0:log_path='$PWD/tsan'\"; export TSAN_OPTIONS; "
  fun tsanReports stderr =
    let
      val dir = OS.Path.dir stderr
      val files = List.filter (fn f => String.isPrefix "tsan." f) (Sh.entries dir)
      val said = List.concat (List.map (fn f => Sh.lines (read f)) (stderr :: List.map (fn f => dir ^ "/" ^ f) files))
      fun add (l, []) = [(l, 1)]
        | add (l, (m, n) :: rest) = if l = m then (m, n + 1) :: rest else (m, n) :: add (l, rest)
      val summaries = List.filter (String.isPrefix "SUMMARY: ThreadSanitizer: ") said
      val other = List.filter (String.isSubstring "ThreadSanitizer: ") said
    in List.foldl add [] (if null summaries then other else summaries) end
  (* what AddressSanitizer (bin/runevm-asan) said there, if anything: its report's first line *)
  fun asanReport stderr =
    List.find (fn l => String.isSubstring "ERROR: AddressSanitizer: " l orelse String.isSubstring ": runtime error: " l) (Sh.lines (read stderr))
  val asanOptions = ("ASAN_OPTIONS", "detect_leaks=0")   (* (a fork's child leaves its parent's) *)
  (* a run under it: any report fails it, before `judge` looks at the rest *)
  fun tsanJudge judge (r : Supervisor.result, files as {stdout = _, stderr}) =
    case tsanReports stderr of
      [] => judge (r, files)
    | rs => SOME ("FAIL", String.concatWith "\n" (List.map (fn (l, n) => Int.toString n ^ " times " ^ l) rs))
end
