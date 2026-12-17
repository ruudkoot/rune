(* rhc on the 2010 corpus (the haskell2010 roadmap's G2, its line `The corpus`): each
   row of E8's tests/hs2010/corpus/accept.tsv, the 355 Hackage components
   g10 accepts among them, compiled by `bin/rhc --language=haskell2010`,
   and each row of reject.tsv put through the same compile and held to be
   refused. Nothing a compile makes is run.

   A candidate is gathered and copied as the oracles copy it for g10
   (HsOracles2010.gather and prepare: its modules at their paths, its
   pragmas blanked, no rebinding, which only g10's shim needs), after the
   untrusted-code filter, as D40's switch has it; one that asks for CPP is
   compiled with -XCPP. In the copy, each main whose module is Main is
   compiled to a program of its own, and the other mains (a Hackage
   library's exposed modules, a test's module) are imported by one Main of
   `main = return ()` the harness writes beside them, all against one store
   in the copy. A compile ends in accept, reject (a diagnostic of the
   program's, `FILE:LINE:COL: error: ...`, status 1), timeout or crash; a
   candidate's outcome is its first compile's that does not accept, or
   filtered where the filter keeps it out.

   An accept row rhc does not compile (label `compile`) and a reject row it
   does not refuse (label `refuse`) is a finding: it fails its job unless a
   line of tests/hs/rhc-corpus2010.txt, beside tests/hs/oracles.txt and in
   its form (Expectations: `rhc | ID::compile | RUNE-DEV | reject: ...`),
   gives its cause, the reason beginning with the outcome it explains; a
   line that explains no failure of a job that ran is stale. The judging,
   the results and `@stale` are HsRhcCorpus's, over this family's results
   and file. Nightly, each set's rows in shards (a row to the shard of its
   place in the set's rows, modulo their count), by the capability of the
   set's trees (HsOracles2010.capabilityOf); `data`, in make check, holds
   the file to its form and the shards to the sets, and the harness to a
   fake rhc on planted rows (`faults`). *)
structure HsRhcCorpus2010 =
struct
  open Sh

  (* where the jobs write and what explains their findings, by the
     environment, or set by a check of the harness that runs it in its own
     process *)
  val outOverride = ref (NONE : string option)
  val expectOverride = ref (NONE : string option)
  fun out () = case !outOverride of SOME d => d | NONE => fromRoot (env ("RUNE_HS2010_RHC_OUT", run ^ "/hs-rhc-corpus2010"))
  fun expectations () =
    case !expectOverride of SOME f => f | NONE => env ("RUNE_HS2010_RHC_TXT", fromRoot "tests/hs/rhc-corpus2010.txt")
  fun tell s = HsRhcCorpus.tell s
  val member = HsOracles2010.member
  val field = HsOracles2010.field
  val gib = 1024 * 1024 * 1024
  val limits = {addressSpace = SOME (6 * gib), cpuTime = NONE, fileSize = SOME gib, core = SOME 0}

  (* ---- The shards ---- *)

  (* the jobs of each table's sets: KIND-SET/K for K in 1 to the count; a
     set's rows in the table's order, the Nth (from 0) to shard N mod the
     count plus one. A Hackage component is the costliest row, so its sets
     have the most shards. The tree reads no data, so that a run with other
     data builds it; `data` holds every set of the tables to a line here *)
  val shards =
    [("accept", "ghc-h2010", 1), ("accept", "h98-accept", 16), ("accept", "hackage", 18), ("accept", "mhs-tests", 1),
     ("accept", "nofib-2025", 1),
     ("reject", "ghc-h2010", 2), ("reject", "h98-accept", 8), ("reject", "h98-corpus", 1), ("reject", "hackage", 4),
     ("reject", "mhs-tests", 4), ("reject", "nofib-2025", 1)]
  fun countOf (kind, set) = case List.find (fn (k, s, _) => k = kind andalso s = set) shards of SOME (_, _, n) => SOME n | NONE => NONE

  (* what a row's compile is held to, by its table *)
  fun labelOf "accept" = "compile"
    | labelOf _ = "refuse"
  fun wantOf "accept" = "accept"
    | wantOf _ = "reject"
  fun wordsOf "accept" = "g10 accepts it (accept.tsv)"
    | wordsOf _ = "g10 refuses it (reject.tsv)"

  (* a shard's rows, each with its candidate *)
  fun rowsOf (kind, set, k, n) =
    let
      val cands = HsOracles2010.byId (HsOracles2010.table "candidates.tsv")
      val rows = List.filter (fn r => field r "set" = set) (HsOracles2010.table (kind ^ ".tsv"))
      val (_, mine) = List.foldl (fn (r, (i, acc)) => (i + 1, if i mod n = k - 1 then r :: acc else acc)) (0, []) rows
      fun cand r = case HsOracles2010.lookup (cands, field r "id") of
                     SOME c => HsOracles2010.candidate c
                   | NONE => raise HsOracles2010.Bad ("no candidate " ^ field r "id")
    in List.map cand (List.filter (fn r => HsOracles.only (field r "id")) (rev mine)) end

  (* ---- rhc on a candidate ---- *)

  (* the Main the harness writes for the mains that are not Main *)
  val synthetic = "RhcCorpusMain2010.hs"
  fun mainOf modules =
    "module Main (main) where\n" ^ String.concat (List.map (fn m => "import " ^ m ^ " ()\n") modules)
    ^ "main :: IO ()\nmain = return ()\n"

  (* one compile in the copy, never run *)
  fun compileOne (work, log, cppOn) (file, n) =
    let
      val log = log ^ "." ^ Int.toString n
      val () = mkdirs (OS.Path.dir log)
      val status = execProcess false limits (fn e => e)
                     {cmd = [HsRhcCorpus.rhc (), "--language=haskell2010", "--store", work ^ "/.rhc-store"]
                            @ (if cppOn then ["-XCPP"] else []) @ [file, "-o", ".rhc-prog" ^ Int.toString n ^ ".rbc"],
                      dir = SOME work, stdin = "", stdout = log ^ ".out", stderr = log ^ ".err", timeout = 1800}
      val err = read (log ^ ".err")
      val errors = List.filter (fn l => String.isSubstring ": error: " l) (lines err)
    in
      if status = 0 then ("accept", "")
      else if status = 124 then ("timeout", file ^ " past 1800 s")
      else if status = 1 andalso not (null errors) andalso not (String.isSubstring "uncaught exception" err)
      then ("reject", hd errors)
      else ("crash", "status " ^ Int.toString status ^ ": " ^ firstNonEmpty (log ^ ".err"))
    end

  fun one kind (c : HsOracles2010.candidate) : HsRhcCorpus.outcome =
    let
      val id = #id c
      val work = out () ^ "/work/" ^ HsOracles2010.safe id
      val log = out () ^ "/logs/" ^ HsOracles2010.safe id
      val (seen, _) = HsOracles2010.gather c
      val scans = List.map #2 seen
      val flags = HsOracles2010.flagsOf c
      val why = HsFilter.untrustedWith {cpp = !HsOracles2010.cpp} (scans, flags)
      val cppOn = !HsOracles2010.cpp andalso not (null (HsOracles2010.asksOf (scans, flags)))
      fun moduleOf m = case List.find (fn (f, _) => f = m) seen of
                         SOME (_, s) => #module s
                       | NONE => raise HsOracles.Failed ("no module " ^ m)
      fun compile () =
        let
          val ms = ListPair.zip (HsOracles2010.mainsOf c, HsOracles2010.prepare (c, seen, {ext = false, rebind = false}, work))
          val programs = List.filter (fn (m, _) => moduleOf m = "Main") ms
          val others = HsSource.dedup (List.map (fn (m, _) => moduleOf m) (List.filter (fn (m, _) => moduleOf m <> "Main") ms))
          val () = if null others then ()
                   else if exists (work ^ "/" ^ synthetic) then raise Fail (synthetic ^ " is the candidate's")
                   else write (work ^ "/" ^ synthetic, mainOf others)
          val files = List.map #2 programs @ (if null others then [] else [synthetic])
          (* a main the scan takes for Main and rhc reads as another module
             (`module`, U+00A0, its name: white space to 2010's lexer, D26's
             (ii), not to the scan's) is copied to its module's path and
             imported by a Main of its own *)
          fun held said =
            case String.fields (fn ch => ch = #"`") said of
              [_, "Main", mid, m, _] => if String.isSuffix "holds the module " mid then SOME m else NONE
            | _ => NONE
          fun go ([], _) = ("accept", "")
            | go (f :: fs, n) =
                case compileOne (work, log, cppOn) (f, n) of
                  ("accept", _) => go (fs, n + 1)
                | r as (_, said) =>
                    case (String.isPrefix "RhcCorpusMain2010" f, held said) of
                      (false, SOME m) =>
                        let
                          val main = "RhcCorpusMain2010_" ^ Int.toString n ^ ".hs"
                          val placed = work ^ "/" ^ String.map (fn #"." => #"/" | ch => ch) m
                                       ^ (if String.isSuffix ".lhs" f then ".lhs" else ".hs")
                        in
                          if exists placed then () else (mkdirs (OS.Path.dir placed); write (placed, read (work ^ "/" ^ f)));
                          write (work ^ "/" ^ main, mainOf [m]); go (main :: fs, n + 1)
                        end
                    | _ => r
        in go (files, 1) end
      val (got, said) =
        if why <> "" then ("filtered", why)
        else if cppOn andalso List.exists (fn (f, _) => HsOracles2010.readsFile (HsSource.universal (read f))) seen
        then ("filtered", "its text would have cpp read a file")
        else compile ()
    in
      rmTree work;
      {id = id, label = labelOf kind, got = got, said = said, passed = got = wantOf kind, judged = true, want = wordsOf kind}
    end
    handle e as HsOracles.Failed _ => raise e
         | e => (HsOracles.note (out () ^ "/logs/" ^ HsOracles2010.safe (#id c) ^ ".exn", exnText e ^ "\n");
                 rmTree (out () ^ "/work/" ^ HsOracles2010.safe (#id c));
                 {id = #id c, label = labelOf kind, got = "harness-error", said = exnText e, passed = false, judged = true,
                  want = wordsOf kind})

  (* HsRhcCorpus's judging and results, over this family's *)
  fun withOut f =
    (HsRhcCorpus.outOverride := SOME (out ()); HsRhcCorpus.expectOverride := SOME (expectations ());
     HsOracles2010.outOverride := SOME (out () ^ "/oracles"); f ())

  fun check (kind, set, k, n) =
    let val job = kind ^ "-" ^ set ^ "-" ^ Int.toString k
    in
      withOut (fn () =>
        let val cs = rowsOf (kind, set, k, n)
        in
          HsOracles2010.pinned cs;
          if not (exists (HsRhcCorpus.rhc ())) then tell ("FAIL rhc " ^ job ^ ": no " ^ HsRhcCorpus.rhc () ^ " (make bin/rhc)\n")
          else HsRhcCorpus.report (job, List.map (one kind) cs)
        end)
      handle HsOracles.Failed m => tell ("FAIL rhc " ^ job ^ ": " ^ m ^ "\n")
           | HsOracles2010.Bad m => tell ("FAIL rhc " ^ job ^ ": " ^ m ^ "\n")
    end

  fun stale () = withOut HsRhcCorpus.stale

  (* ---- The file's form ---- *)

  (* a line of tests/hs/rhc-corpus2010.txt names rhc, a row of the table
     its label is held to (compile: accept.tsv, refuse: reject.tsv), an
     outcome that is not the one wanted, and a cause after it; and every
     set of the tables has its shards *)
  fun data () =
    let
      val errors = ref []
      fun need (ok, why) = if ok then () else errors := why :: !errors
      val accept = HsOracles2010.table "accept.tsv"
      val reject = HsOracles2010.table "reject.tsv"
      val ids = {compile = List.map (fn r => field r "id") accept, refuse = List.map (fn r => field r "id") reject}
      fun one (l : Expectations.line) =
        let
          val what = Expectations.describe l
          val word = HsOracles.firstWord (#reason l)
          val cause = HsOracles.trim (String.extract (#reason l, Int.min (size (#reason l), size word + 1), NONE))
          fun names rows = List.exists (fn id => Expectations.glob (#path l, id)) rows
        in
          need (#way l = "rhc", what ^ ": the way is rhc");
          need ((case Expectations.meaning (#category l) of
                  SOME Expectations.Strict => true | SOME Expectations.Lenient => true | _ => false),
                what ^ ": a category that is strict or lenient");
          need (size cause >= 10, what ^ ": a finding is listed with its cause, never alone");
          case #label l of
            SOME "compile" =>
              (need (names (#compile ids), what ^ ": names no row of accept.tsv");
               need (member word ["reject", "crash", "timeout", "filtered", "harness-error"],
                     what ^ ": the outcome is reject, crash, timeout, filtered or harness-error"))
          | SOME "refuse" =>
              (need (names (#refuse ids), what ^ ": names no row of reject.tsv");
               need (member word ["accept", "crash", "timeout", "filtered", "harness-error"],
                     what ^ ": the outcome is accept, crash, timeout, filtered or harness-error"))
          | _ => need (false, what ^ ": the label is compile or refuse")
        end
      val () = List.app one (Expectations.read (expectations ()))
      fun covered (kind, rows) =
        List.app (fn s => need (isSome (countOf (kind, s)), kind ^ ".tsv: the set " ^ s ^ " has no shards (HsRhcCorpus2010.shards)"))
                 (HsSource.dedup (List.map (fn r => field r "set") rows))
      val () = (covered ("accept", accept); covered ("reject", reject))
      val () = if exists (expectations ()) then () else need (false, "no " ^ expectations ())
    in
      List.app (fn m => tell ("FAIL " ^ m ^ "\n")) (rev (!errors));
      if null (!errors) then tell ("PASS " ^ expectations () ^ " and the shards of rhc's 2010 corpus\n") else ()
    end
    handle HsOracles2010.Bad m => tell ("FAIL " ^ m ^ "\n")
         | Expectations.Parse m => tell ("FAIL " ^ m ^ "\n")

  (* ---- The harness on a fake rhc ---- *)

  (* a fake rhc, which must be asked for 2010 and a program: it refuses a
     copy where a module says REFUSE, with a diagnostic, and ends with an
     uncaught exception where one says CRASH; it reads a Main that says
     NAMED as the module Named, which an import finds only at Named.hs; and
     it notes each file it is given, beside the copy *)
  val fakeRhc =
    "#!/bin/sh\ncase \" $* \" in *\" --language=haskell2010 \"*\" -o \"*) ;; *) echo 'rhc: not asked for 2010' >&2; exit 3;; esac\n"
    ^ "for a; do case $a in *.hs) file=$a;; esac; done\necho \"$file\" >> ../compiled\n"
    ^ "if grep -q NAMED \"$file\"; then echo \"$file: error: a program's module is \\`Main\\`, and $file holds the module \\`Named\\`\" >&2; exit 1; fi\n"
    ^ "if grep -q '^import Named' \"$file\" && [ ! -f Named.hs ]; then echo \"$file:2:1: error: no module Named\" >&2; exit 1; fi\n"
    ^ "if grep -rq CRASH --include='*.hs' .; then echo 'rhc: uncaught exception Fail' >&2; exit 1; fi\n"
    ^ "if grep -rq REFUSE --include='*.hs' .; then echo \"$file:1:1: error: planted\" >&2; exit 1; fi\nexit 0\n"

  (* planted rows of each table, as KIND-SET/1 runs them: A a Main, L a
     library of two modules, one of them REFUSE's, imported by the
     harness's Main, T a module with Template Haskell, which the filter
     keeps from rhc, K one rhc crashes on, N a Main to the scan that rhc
     reads as another module; B refused and C accepted, reject rows *)
  fun faults () =
    let
      val errors = ref []
      fun need (ok, why) = if ok then () else errors := why :: !errors
      val d = run ^ "/hs-rhc-corpus2010-faults"
      val () = (rmTree d; mkdirs d)
      val corpus = d ^ "/corpus"
      val x = corpus ^ "/ghc/testsuite/tests/x"
      val dataDir = d ^ "/data"
      val () = (mkdirs (x ^ "/L/Lib"); mkdirs dataDir)
      val () = List.app (fn (n, t) => write (x ^ "/" ^ n, t))
                 [("A.hs", "main = print 1\n"), ("L/Lib/One.hs", "module Lib.One (one) where\nimport Lib.Two\none = two\n"),
                  ("L/Lib/Two.hs", "module Lib.Two (two) where\n-- REFUSE\ntwo = 2\n"),
                  ("T.hs", "{-# LANGUAGE TemplateHaskell #-}\nmain = print 3\n"), ("B.hs", "-- REFUSE\nmain = print 4\n"),
                  ("C.hs", "main = print 5\n"), ("K.hs", "-- CRASH\nmain = print 6\n"), ("N.hs", "-- NAMED\nmain = print 7\n")]
      fun row (n, root, main) = String.concatWith "\t" ["ghc/x/" ^ n, "ghc-h2010", root, main, "compile", "", "", "", "", "", "-"] ^ "\n"
      val () = write (dataDir ^ "/trees.tsv", "tree\tupstream\tcommit\tlicence\tsets\nghc\t-\t-\t-\tghc-h2010\n")
      val () = write (dataDir ^ "/candidates.tsv",
                      "id\tset\troot\tmain\texpect\texpect_src\ttflags\targs\tstdin\tstdout\tparent\n"
                      ^ String.concat (List.map row [("A", "ghc/testsuite/tests/x", "A.hs"), ("L", "ghc/testsuite/tests/x/L", "Lib/One.hs"),
                                                     ("T", "ghc/testsuite/tests/x", "T.hs"), ("B", "ghc/testsuite/tests/x", "B.hs"),
                                                     ("C", "ghc/testsuite/tests/x", "C.hs"), ("K", "ghc/testsuite/tests/x", "K.hs"),
                                                     ("N", "ghc/testsuite/tests/x", "N.hs")]))
      val () = write (dataDir ^ "/accept.tsv", "id\tset\nghc/x/A\tghc-h2010\nghc/x/L\tghc-h2010\nghc/x/T\tghc-h2010\nghc/x/K\tghc-h2010\n"
                                                 ^ "ghc/x/N\tghc-h2010\n")
      val () = write (dataDir ^ "/reject.tsv", "id\tset\nghc/x/B\tghc-h2010\nghc/x/C\tghc-h2010\n")
      val rhc = d ^ "/rhc"
      val () = (write (rhc, fakeRhc); Posix.FileSys.chmod (rhc, Posix.FileSys.S.irwxu))
      val counter = ref 0
      (* the jobs run here, in this process, on the planted data: what they
         say is taken, not printed, so that their planted failures are not
         the check's *)
      fun job (runs, ls) =
        let
          val () = counter := !counter + 1
          val n = Int.toString (!counter)
          val txt = d ^ "/rhc-corpus2010-" ^ n ^ ".txt"
          val () = write (txt, String.concatWith "\n" ls ^ "\n")
          val said = ref []
          fun set (data, root, r, outDir, expect, sink) =
            (HsOracles2010.dataOverride := data; HsOracles2010.rootOverride := root; HsRhcCorpus.rhcOverride := r;
             outOverride := outDir; expectOverride := expect; HsRhcCorpus.sink := sink;
             HsRhcCorpus.outOverride := NONE; HsRhcCorpus.expectOverride := NONE; HsOracles2010.outOverride := NONE)
          fun reset () = set (NONE, NONE, NONE, NONE, NONE, say)
          val () = set (SOME dataDir, SOME corpus, SOME rhc, SOME (d ^ "/out-" ^ n), SOME txt, fn s => said := s :: !said)
          val () = (List.app (fn f => f ()) runs; reset ()) handle e => (reset (); raise e)
        in String.concat (rev (!said)) end
      val accept = fn () => check ("accept", "ghc-h2010", 1, 1)
      val reject = fn () => check ("reject", "ghc-h2010", 1, 1)
      fun saw (what, text, s) = need (String.isSubstring s text, what ^ ": no " ^ String.toString s ^ " in " ^ String.toString text)
      fun not' (what, text, s) = need (not (String.isSubstring s text), what ^ ": " ^ String.toString s ^ " in " ^ String.toString text)
      val explained = ["rhc | ghc/x/L::compile | RUNE-DEV | reject: planted in Lib.Two",
                       "rhc | ghc/x/T::compile | RUNE-DEV | filtered: planted Template Haskell",
                       "rhc | ghc/x/K::compile | RUNE-DEV | crash: planted exception",
                       "rhc | ghc/x/C::refuse | RUNE-DEV | accept: planted acceptance"]
      val t = job ([accept], [])
      val () = saw ("an accept row refused, its refusal in a library module", t, "FAIL rhc ghc/x/L::compile: reject")
      val () = saw ("an accept row the filter keeps out", t, "FAIL rhc ghc/x/T::compile: filtered")
      val () = saw ("an accept row rhc crashes on", t, "FAIL rhc ghc/x/K::compile: crash")
      val () = not' ("an accept row compiled", t, "ghc/x/A")
      val () = not' ("a main rhc reads as another module, imported by a Main of its own", t, "ghc/x/N")
      val compiled = read (d ^ "/out-" ^ Int.toString (!counter) ^ "/work/compiled")
      val () = need (String.isSubstring "A.hs" compiled andalso String.isSubstring synthetic compiled,
                     "the compiles: A.hs and the harness's Main, not " ^ String.toString compiled)
      val () = need (String.isSubstring "RhcCorpusMain2010_1.hs" compiled,
                     "N.hs, read as Named, then a Main of its own: " ^ String.toString compiled)
      val () = need (not (String.isSubstring "T.hs" compiled), "the filter runs before rhc: rhc was given T.hs")
      val t = job ([reject], [])
      val () = saw ("a reject row compiled", t, "FAIL rhc ghc/x/C::refuse: accept")
      val () = not' ("a reject row refused", t, "ghc/x/B")
      val t = job ([accept, reject, stale], explained)
      val () = not' ("lines that explain each finding", t, "FAIL")
      val () = saw ("lines that explain each finding", t, "3 refusals explained")
      val t = job ([accept], ["rhc | ghc/x/L::compile | RUNE-DEV | crash: planted"])
      val () = saw ("a line of another outcome", t, "says crash")
      val t = job ([accept], explained @ ["rhc | ghc/x/A::compile | RUNE-DEV | reject: planted"])
      val () = saw ("a line for what rhc compiles", t, "FAIL rhc ghc/x/A::compile: accept, where")
      val t = job ([accept, reject, stale], explained @ ["rhc | ghc/x/* | RUNE-DEV | reject: planted again"])
      val () = saw ("a line that no finding uses", t, "FAIL stale rhc")
      val t = job ([fn () => check ("accept", "nofib-2025", 1, 1)], [])
      val () = saw ("a set with no row", t, "nothing was checked")
    in
      List.app (fn m => tell ("FAIL rhc's 2010 corpus on a fake rhc: " ^ m ^ "\n")) (rev (!errors));
      if null (!errors) then tell "PASS rhc's 2010 corpus on a fake rhc\n" else ()
    end

  (* ---- The jobs ---- *)

  fun jobName (kind, set, k) = kind ^ "-" ^ set ^ "/" ^ Int.toString k
  fun tree () =
    let
      val job = HsOracles.job
      val all = List.concat (List.map (fn (kind, set, n) => List.tabulate (n, fn i => (kind, set, i + 1))) shards)
      fun shard (kind, set, k) =
        Test.requires [HsOracles2010.capabilityOf set]
          (job (jobName (kind, set, k), ["hs-rhc-corpus2010", kind, set, Int.toString k], [], 14400, 3000))
    in
      Components.tag ["rhc"]
        (Test.describe "hs-rhc-corpus2010"
          (Test.tag "check" (job ("data", ["hs-rhc-corpus2010", "data"], [], 600, 500))
           :: List.map (Test.tag "nightly")
                (List.map (Test.needs ["bin/rhc"] o shard) all
                 @ [job ("@stale", ["hs-rhc-corpus2010", "stale"], List.map (fn x => "hs-rhc-corpus2010/" ^ jobName x) all,
                         300, 100)])))
    end

  fun command ["hs-rhc-corpus2010", "data"] = SOME (fn () => (data (); faults ()))
    | command ["hs-rhc-corpus2010", "stale"] = SOME stale
    | command ["hs-rhc-corpus2010", kind, set, k] =
        (case (countOf (kind, set), Int.fromString k) of
           (SOME n, SOME i) => if i >= 1 andalso i <= n then SOME (fn () => check (kind, set, i, n)) else NONE
         | _ => NONE)
    | command _ = NONE
end
