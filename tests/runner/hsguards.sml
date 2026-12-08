(* D14's oracle test (the haskell2010 roadmap's M8, D14's C, the owner's
   "use A as an oracle"): at -O2 a pattern guard's test is one of Sestoft's
   trees (HsMatch.guarded), held to A's translation, every guard in its
   clause's right-hand side as the Report's order has it, which
   `--guards=opaque` keeps at -O2 too. A program is compiled at -O2 both
   ways, and both bytecodes run on the register VM print the same and both
   end in a value or both in a bottom; where the bytecodes are the same
   bytes, the trees took no test of the program's, and nothing is run.

   hs2010/guards/NAME: each program of tests/hs2010/guards (its README),
   compiled with -XHaskell2010, the 2010 language over Haskell 98's library,
   which checks where the 2010 library does not yet: both ways print
   NAME.expected with NAME.stdin as input and end with NAME.exitcode, 0
   where there is none, and the trees change its bytes, each program being
   there for a test they take. One with NAME.budget is a sharing budget
   instead, as those of tests/hs/perf (HsPerf): each way's bytecode run on
   its lines a and b under bin/runevm --count, the first's instructions at
   most the ratio times the second's; its bytes are not asked of.

   hs2010/guards/table: each run program of tests/hs2010/lang that has a
   pattern guard (rhc --dump-ast, a guard's `p <- e`), compiled with
   --language=haskell2010, run with its .stdin and .vmargs where the trees
   change its bytes; one both ways refuse is counted, not compared.

   hs2010/guards/corpus, nightly, with the 2010 corpus (RUNE_HS_CORPUS):
   the same over E8's run tier (tests/hs2010/corpus/run.tsv), each
   program's modules where its oracles have them (HsOracles2010.prepare),
   run with its arguments and input; and over the programs g10 accepts that
   their suites expect to compile (accept.tsv; Hackage's with
   RUNE_HS_HACKAGE), compiled both ways, not run. E8's run tier has no
   pattern guard (0 of its 90 programs, by rhc's tree at the pin).

   The last two are pending until rhc checks a 2010 program
   (HsConformance.language2010). *)
structure HsGuards =
struct
  open Sh

  val dir = "tests/hs2010/guards"
  val rhc = "bin/rhc"

  fun fail s = say ("FAIL " ^ s ^ "\n")

  fun workFor (kind, name) =
    let val w = run ^ "/hs2010-guards/" ^ kind ^ "/" ^ String.map (fn #"/" => #"_" | c => c) name
    in rmTree w; mkdirs w; w end

  (* the two ways: the guards' tests in the trees, and each guard in its
     clause, A's *)
  val ways = [("tree", "--guards=tree"), ("opaque", "--guards=opaque")]

  (* `src` compiled at -O2 each way into w/WAY.rbc, with `flags`, in the
     directory `cwd`: the ways that refuse it, with what rhc said *)
  fun compile (flags, src, cwd, w) =
    List.mapPartial
      (fn (way, g) =>
         let
           val f = w ^ "/" ^ way
           val c = exec {cmd = [fromRoot rhc] @ flags @ ["-O2", g, src, "-o", f ^ ".rbc"], dir = SOME cwd, stdin = "",
                         stdout = f ^ ".c.err", stderr = f ^ ".c.err", timeout = 900}
         in if c = 0 then NONE else SOME (way ^ ": " ^ firstNonEmpty (f ^ ".c.err")) end)
      ways

  fun sameBytes w = same (w ^ "/tree.rbc", w ^ "/opaque.rbc")

  (* each way's bytecode run on the register VM: its stdout and status *)
  fun runBoth (vmargs, args, stdin, cwd, w) =
    List.map
      (fn (way, _) =>
         let
           val f = w ^ "/" ^ way
           val c = exec {cmd = [fromRoot "bin/runevm"] @ vmargs @ [f ^ ".rbc"] @ args, dir = SOME cwd, stdin = stdin,
                         stdout = f ^ ".out", stderr = f ^ ".err", timeout = 600}
         in (way, read (f ^ ".out"), c) end)
      ways

  fun ends c = if c = 0 then "a value" else "a bottom (status " ^ Int.toString c ^ ")"

  (* the two runs held to each other: NONE where they agree *)
  fun disagree runs =
    case runs of
      [(_, a, ca), (_, b, cb)] =>
        if a <> b then SOME "the trees' run prints otherwise than A's (tree.out, opaque.out)"
        else if (ca = 0) <> (cb = 0) then SOME ("the trees' run ends in " ^ ends ca ^ ", A's in " ^ ends cb)
        else NONE
    | _ => SOME "not two runs"

  (* ---- tests/hs2010/guards ---- *)

  fun stdinOf base = if exists (fromRoot (base ^ ".stdin")) then fromRoot (base ^ ".stdin") else ""
  fun statusOf base =
    if exists (fromRoot (base ^ ".exitcode")) then getOpt (Int.fromString (firstNonEmpty (fromRoot (base ^ ".exitcode"))), 0)
    else 0

  fun field (text, key) =
    case List.find (String.isPrefix (key ^ ":")) (lines text) of
      SOME l => SOME (String.extract (l, size key + 1, NONE))
    | NONE => NONE

  (* a program's sharing budget, HsPerf's form, held by each way's
     bytecode: NONE where both keep it *)
  fun budget (base, w) =
    let
      val text = read (fromRoot (base ^ ".budget"))
      fun f x = w ^ "/" ^ x
      fun count (way, tag, input) =
        let
          val () = write (f (tag ^ ".in"), String.concatWith " " (String.tokens Char.isSpace input) ^ "\n")
          val g = f (way ^ "." ^ tag ^ ".count")
          val c = exec {cmd = [fromRoot "bin/runevm", "--count", f (way ^ ".rbc")], dir = SOME w, stdin = f (tag ^ ".in"),
                        stdout = g ^ ".out", stderr = g ^ ".err", timeout = 1200}
        in if c = 0 then HsPerf.instructions (g ^ ".err") else NONE end
      fun keeps (a, b, ratio) (way, _) =
        case (count (way, "a", a), count (way, "b", b)) of
          (SOME na, SOME nb) =>
            if Real.fromLargeInt na <= ratio * Real.fromLargeInt nb then NONE
            else SOME (way ^ ": " ^ LargeInt.toString na ^ " instructions against " ^ LargeInt.toString nb
                       ^ ", above its ratio " ^ Real.toString ratio)
        | _ => SOME (way ^ ": a counted run failed or gave no count")
    in
      case (field (text, "a"), field (text, "b"), Option.mapPartial Real.fromString (field (text, "ratio"))) of
        (SOME a, SOME b, SOME ratio) => List.find (fn _ => true) (List.mapPartial (keeps (a, b, ratio)) ways)
      | _ => SOME "its budget wants lines a:, b: and ratio:"
    end

  fun own name () =
    let
      val base = dir ^ "/" ^ name
      val what = "hs2010/guards/" ^ name
      val w = workFor ("own", name)
      val hasBudget = exists (fromRoot (base ^ ".budget"))
      val want = statusOf base
      val expected = read (fromRoot (base ^ ".expected"))
    in
      case compile (["-XHaskell2010"], fromRoot (base ^ ".hs"), w, w) of
        e :: _ => fail (what ^ ": rhc does not compile it at -O2, " ^ e)
      | [] =>
          if not hasBudget andalso sameBytes w then
            fail (what ^ ": the trees take none of its guards' tests, its bytes the same both ways (" ^ w ^ ")")
          else
            let
              val runs = runBoth ([], [], stdinOf base, w, w)
              val wrong =
                List.find (fn (_, out, c) => out <> expected orelse (c = 0) <> (want = 0)) runs
            in
              case (disagree runs, wrong) of
                (SOME why, _) => fail (what ^ ": " ^ why ^ " (" ^ w ^ ")")
              | (NONE, SOME (way, out, c)) =>
                  fail (what ^ ": " ^ (if out <> expected then "the " ^ way ^ " run prints otherwise than " ^ base ^ ".expected"
                                       else "the " ^ way ^ " run ends in " ^ ends c ^ ", where " ^ ends want ^ " is wanted")
                        ^ " (" ^ w ^ ")")
              | (NONE, NONE) =>
                  if hasBudget then
                    case budget (base, w) of
                      SOME why => fail (what ^ ": its budget: " ^ why ^ " (" ^ w ^ ")")
                    | NONE => rmTree w
                  else rmTree w
            end
    end

  fun names () = List.map (fn p => OS.Path.base (OS.Path.file p)) (glob (fromRoot dir, ".hs"))

  (* ---- the 2010 table's programs and the corpus ---- *)

  (* whether the tree `rhc --dump-ast` prints of a file has a pattern
     guard: an SBind whose parent is a Guard *)
  fun patternGuard (file, w) =
    let
      val out = w ^ "/ast.txt"
      val c = exec {cmd = [fromRoot rhc, "--language=haskell2010", "--dump-ast", "--no-spans", file], dir = SOME w, stdin = "",
                    stdout = out, stderr = w ^ "/ast.err", timeout = 300}
      fun indent l = let fun go i = if i < size l andalso String.sub (l, i) = #" " then go (i + 1) else i in go 0 end
      fun label l = String.extract (l, indent l, NONE)
      (* the open lines above, nearest first: their indents and labels *)
      fun go ([], _) = false
        | go (l :: rest, stack) =
            let
              val i = indent l
              val stack' = List.filter (fn (j, _) => j < i) stack
            in
              (label l = "SBind" andalso (case stack' of (_, "Guard") :: _ => true | _ => false))
              orelse go (rest, (i, label l) :: stack')
            end
    in
      c = 0 andalso String.isSubstring "SBind" (read out) andalso go (lines (read out), [])
    end

  (* the files of a program: its source, or each .hs of its directory *)
  fun filesOf (p : Lang.program) =
    if String.isSuffix "/Main.hs" (#src p) orelse String.isSuffix "/Main.lhs" (#src p) then
      List.map fromRoot (glob (fromRoot (#base p), ".hs") @ glob (fromRoot (#base p), ".lhs"))
    else [fromRoot (#src p)]

  (* one program both ways: NONE where it agrees, or where both refuse it
     (counted in `refused`), else why not; one that is not `run`, where
     both ways compile it *)
  fun differential ({flags, src, cwd, vmargs, args, stdin, run} :
                    {flags : string list, src : string, cwd : string, vmargs : string list, args : string list, stdin : string,
                     run : bool},
                    w, refused, changed) =
    case compile (flags, src, cwd, w) of
      [_, _] => (refused := !refused + 1; NONE)
    | [e] => SOME ("one way refuses it, " ^ e)
    | _ :: _ => SOME "rhc refuses it"
    | [] =>
        if sameBytes w then NONE
        else (changed := !changed + 1; if run then disagree (runBoth (vmargs, args, stdin, cwd, w)) else NONE)

  fun table () =
    let
      val w0 = run ^ "/hs2010-guards/table"
      val () = (rmTree w0; mkdirs w0)
      val ps = Lang.programsOf ("tests/hs2010/lang", [".hs", ".lhs"], ["Main.hs", "Main.lhs"])
      val withGuards = List.filter (fn p => List.exists (fn f => String.isSubstring "<-" (read f)
                                                                   andalso patternGuard (f, w0)) (filesOf p)) ps
      val refused = ref 0
      val changed = ref 0
      val failures =
        List.mapPartial
          (fn (p : Lang.program) =>
             let val w = workFor ("table", #name p)
             in
               case differential ({flags = ["--language=haskell2010"], src = fromRoot (#src p), cwd = w,
                                   vmargs = HsLang.vmargsOf p, args = [], stdin = stdinOf (#base p), run = true},
                                  w, refused, changed) of
                 SOME why => SOME (#name p ^ ": " ^ why ^ " (" ^ w ^ ")")
               | NONE => (rmTree w; NONE)
             end)
          withGuards
    in
      case failures of
        [] => say ("PASS hs2010/guards/table: " ^ Int.toString (length ps) ^ " run programs, "
                   ^ Int.toString (length withGuards) ^ " with a pattern guard, " ^ Int.toString (!changed)
                   ^ " changed by the trees, each run the same both ways, " ^ Int.toString (!refused) ^ " refused both ways\n")
      | _ => List.app (fn s => fail ("hs2010/guards/table: " ^ s)) failures
    end

  (* E8's run tier, and the programs g10 accepts that their suites expect
     to compile, Hackage's where RUNE_HS_HACKAGE is set: each program's
     modules where its oracles' runs have them (HsOracles2010.prepare), and
     its input beside them; the accepted ones compiled, not run *)
  fun corpus () =
    let
      val w0 = run ^ "/hs2010-guards/corpus"
      val () = (rmTree w0; mkdirs w0)
      val runIds = List.map (fn r => HsOracles2010.field r "id") (HsOracles2010.table "run.tsv")
      val hackage = case OS.Process.getEnv "RUNE_HS_HACKAGE" of SOME d => d <> "" | NONE => false
      val accepted =
        List.filter (fn id => not (List.exists (fn x => x = id) runIds))
          (List.map (fn r => HsOracles2010.field r "id")
             (List.filter (fn r => hackage orelse HsOracles2010.field r "set" <> "hackage") (HsOracles2010.table "accept.tsv")))
      val cands = HsOracles2010.byId (HsOracles2010.table "candidates.tsv")
      val refused = ref 0
      val changed = ref 0
      val count = ref 0
      fun one (id, ran) =
        let
          val c = case HsOracles2010.lookup (cands, id) of
                    SOME row => HsOracles2010.candidate row
                  | NONE => raise HsOracles2010.Bad (id ^ " is no candidate")
          val (seen, _) = HsOracles2010.gather c
        in
          if not (List.exists (fn (f, _) => String.isSubstring "<-" (read f) andalso patternGuard (f, w0)) seen) then NONE
          else
            let
              val () = count := !count + 1
              val w = workFor ("corpus", id)
              val src = w ^ "/src"
              val main = case HsOracles2010.prepare (c, seen, {ext = false, rebind = false}, src) of
                           m :: _ => src ^ "/" ^ m
                         | [] => raise HsOracles2010.Bad (id ^ " has no main")
              val stdin =
                if #stdin c = "" then ""
                else (HsCorpus.copyFile (HsOracles2010.place (#root c) ^ "/" ^ #stdin c, src ^ "/" ^ OS.Path.file (#stdin c));
                      src ^ "/" ^ OS.Path.file (#stdin c))
            in
              case differential ({flags = ["--language=haskell2010"], src = main, cwd = src, vmargs = [],
                                  args = String.tokens Char.isSpace (#args c), stdin = stdin, run = ran},
                                 w, refused, changed) of
                SOME why => SOME (id ^ ": " ^ why ^ " (" ^ w ^ ")")
              | NONE => (rmTree w; NONE)
            end
        end
      val failures = List.mapPartial one (List.map (fn id => (id, true)) runIds @ List.map (fn id => (id, false)) accepted)
    in
      case failures of
        [] => say ("PASS hs2010/guards/corpus: " ^ Int.toString (length runIds) ^ " run programs and "
                   ^ Int.toString (length accepted) ^ " compiled ones, " ^ Int.toString (!count) ^ " with a pattern guard, "
                   ^ Int.toString (!changed) ^ " changed by the trees, each run the same both ways and each compiled "
                   ^ "both ways, " ^ Int.toString (!refused) ^ " refused both ways\n")
      | _ => List.app (fn s => fail ("hs2010/guards/corpus: " ^ s)) failures
    end
    handle HsOracles2010.Bad why => fail ("hs2010/guards/corpus: " ^ why)

  fun command args =
    case args of
      ["hs2010-guards", "table"] => SOME table
    | ["hs2010-guards", "corpus"] => SOME corpus
    | ["hs2010-guards", name] => SOME (own name)
    | _ => NONE

  val covers = ["covers:tests/runner/hsguards.sml", "covers:tests/hs2010/guards/*", "covers:lib/language/haskell/*",
                "covers:src/rhc/*"]

  fun job (name, args, timeout) = Test.requires ["rhc"] (Oracles.job (name, ["hs2010-guards"] @ args, [], 1, 800, timeout))

  fun tree () =
    let
      fun held t = case HsConformance.language2010 () of SOME why => Test.pending why t | NONE => t
    in
      List.foldl (fn (c, t) => Test.tag c t)
        (Test.tag "hs" (Test.describe "hs2010/guards"
           [Test.tag "check" (Test.describe "" (List.map (fn n => job (n, [n], 1800)) (names ()))),
            Test.tag "check" (held (job ("table", ["table"], 3600))),
            Test.tag "nightly" (Test.requires ["hs2010-corpus"] (held (job ("corpus", ["corpus"], 14400))))]))
        covers
    end
end
