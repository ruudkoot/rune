(* HsLint on rhc's programs (the haskell98 roadmap's M16, D54;
   docs/testing.md, rhc's tests): its second inference held to what it
   must find, by `bin/rhc --dump-hslint`, which prints what it infers or
   REFUSED and why. Each is a job of bin/rune-test that prints a line FAIL
   for what it finds.

   - `hs/hslint/dump/NAME[/MODE]`: each program of tests/hs/hslint, a file
     `NAME.hs` or a directory `NAME` with its `Main.hs`, against
     `NAME.expected`, and under `--cycle-default=scc` against
     `NAME.scc.expected`, with the library's unsigned bindings
     (`--dump-hslint=library`) against `NAME.library.expected`, where
     those are; reviewed line by line, and written again with --accept.
     Then the compile of it at level 2 as far as Core (`--desugar-only
     --lint=2`), where HsLint replays the checker's records and holds them
     to the second inference, and holds the Core to it (the target check):
     it accepts what the dump infers and refuses, with the checker's own
     error, what the dump refuses, so that a bug seeded in the checker
     that its records or its Core show (rhc's mutants HK01 to HK05) fails
     the job.
   - `hs/hslint/accept/K-of-N`, `hs/hslint/lang/K-of-N`: every program of
     tests/hs/accept and tests/hs/lang infers, whatever its rows' status,
     since the second inference does not wait on the checker; a program
     whose names rhc refuses is noted, not judged.
   - `hs/hslint/errors/K-of-N`: every program of tests/hs/errors whose row
     is of the classes static, prelude or library, the type errors, is
     refused, by HsLint or before it.

   The programs of a directory are judged in `shards` jobs, the K-th
   taking every N-th program from the K-th, since a job of bin/rune-test
   costs several times what rhc does on one program; each prints a line
   FAIL for each program it fails, and `bin/rune-test hs-hslint-expect
   KIND NAME` judges one. The shards are nightly; make check's job of a
   directory, `sample`, takes the sample of ruling 47 (HsLang.sampled: one
   program in HsLang.sampleOneIn, by its name's hash, never one of
   lang-nightly.txt) (the roadmap's D56, the lead's rulings 45 and 47).

   - `hs/hslint/faults`: each rule of HsLint's comparison, of its replay
     and of its target check refuses its fault (as `astlintFaults` holds
     AstLint's), against bin/rhc's snapshot, where HsLint takes its
     inference of the library from the parts of the snapshot's units,
     whole (`--whole`), where it infers the library too, and in units with
     a store (`--units`, one of its own each time), where it takes them
     from the snapshot's entries too (rulings 66 and 67):
     tests/hs/hslint/faults.hs, desugared, its checker's
     records replayed and held to the second inference, its Core held to
     it, and held by `--hslint-claims` to its own expected dump, is
     accepted, and with RHC_HSLINT_FAULT=RULE, which reads the first claim,
     record or Core type RULE checks corrupted, refused with `lint after
     hslint` and `[RULE]`; and the faults are the rules `bin/rhc
     --hslint-rules` names, all three ways. tests/hs/hslint/mptc.hs and
     flexdict.hs (the haskell2010 roadmap's M22) the same, with the
     faults of the rules whose paths of classes of several parameters and
     of instances found by matching they reach: `dict super` and `super`,
     and `dict inst`; and reuse.hs (M21b) the same, with `dict inst` of a
     dictionary reused whole and `dict tuple` of a default's own context.

   - `hs/hslint/lint-level`: the run's RUNE_LINT is 2, in make check and
     nightly, so that G2's line (HsLint, CoreLint and MidLint clean at level
     2 over every suite) is not passed by a run that does not look.
   - `hs/hslint/levels`: each fixture the dump infers, built (`-o`) at
     level 2, HsLint's checks with it, and at level 0: the same status and
     bytes, since no check changes what rhc makes.

   The same jobs run the checker alone (`--typecheck-only --lint=off`)
   beside HsLint's second inference alone, and want one verdict of the two
   judges; tests/hs/hslint/judges.tsv lists where they part, each with why.

   A program on which HsLint and its expectation disagree is a finding: a
   reading, a bug of HsLint's, or a program that does not mean what it
   says. tests/hs/hslint/disagreements.tsv lists those not settled yet,
   each with why, and its job holds the disagreement to still being there,
   so that a fix on either side is seen. *)
structure HsLintJobs =
struct
  open Sh

  val accepting = env ("RUNE_TEST_ACCEPT", "") = "1"
  fun fail s = say ("FAIL " ^ s ^ "\n")

  val dir = "tests/hs/hslint"
  val suffixes = [".hs", ".lhs"]
  val mains = ["Main.hs", "Main.lhs"]

  (* the modes of a fixture: its expected file's middle name, its flags *)
  val modes = [("", ["--dump-hslint"]), ("scc", ["--dump-hslint", "--cycle-default=scc"]),
               ("library", ["--dump-hslint=library"])]

  fun expectedOf (base, mode) = base ^ (if mode = "" then "" else "." ^ mode) ^ ".expected"

  fun programs d = Lang.programsOf (d, suffixes, mains)

  (* the fixtures of tests/hs/hslint, each with the modes it has an
     expected file of *)
  fun fixtures () =
    List.filter (fn (_, ms) => not (null ms))
      (List.map (fn (p : Lang.program) =>
                   (p, List.filter (fn (m, _) => exists (fromRoot (expectedOf (#base p, m)))) modes))
         (programs dir))

  (* a run of `bin/rhc FLAGS FILE` from the root: its status and output *)
  fun rhc (flags, src, out) =
    let
      val () = mkdirs (OS.Path.dir out)
      val status = exec {cmd = [fromRoot "bin/rhc"] @ flags @ [src], dir = SOME root, stdin = "", stdout = out,
                         stderr = out ^ ".err", timeout = 600}
    in
      (status, read out)
    end

  fun slug s = String.translate (fn #"/" => "-" | c => str c) s

  fun dumpOne (name, mode) =
    case List.find (fn ((p : Lang.program), _) => #name p = name) (fixtures ()) of
      NONE => fail ("hs/hslint/dump/" ^ name ^ ": no such fixture")
    | SOME (p, ms) =>
        case List.find (fn (m, _) => m = mode) ms of
          NONE => fail ("hs/hslint/dump/" ^ name ^ ": no expected file for " ^ mode)
        | SOME (_, flags) =>
            let
              val file = fromRoot (expectedOf (#base p, mode))
              val job = "hs/hslint/dump/" ^ name ^ (if mode = "" then "" else "/" ^ mode)
              val out = run ^ "/hs-hslint/dump/" ^ slug name ^ (if mode = "" then "" else "." ^ mode) ^ ".out"
              val (_, got) = rhc (flags, #src p, out)
            in
              if accepting then (write (file, got); say ("ACCEPTED " ^ file ^ "\n"))
              else if got = read file then checked (job, p, mode, String.isPrefix "REFUSED" got, out)
              else fail (job ^ ": the dump differs from " ^ expectedOf (#base p, mode) ^ ": " ^ out)
            end

  (* the compile of a fixture at level 2 as far as Core, where HsLint
     replays the checker's records and holds them and the Core to the
     second inference (HsLint.check, HsLint.target): it accepts what the
     dump infers, or refuses with the checker's error what the dump
     refuses *)
  and checked (job, p : Lang.program, mode, refused, out) =
    if mode = "library" then ()
    else
      let
        val checkOut = out ^ ".check"
        val (status, text) = rhc (["--desugar-only", "--lint=2"] @ (if mode = "scc" then ["--cycle-default=scc"] else []),
                                  #src p, checkOut)
        val text = text ^ read (checkOut ^ ".err")
        val first = case lines text of l :: _ => l | [] => ""
      in
        if String.isSubstring "lint after hslint" text then
          fail (job ^ ": the checker accepts, and HsLint refuses at level 2: " ^ first ^ " (" ^ checkOut ^ ")")
        else if refused andalso status = 0 then
          fail (job ^ ": the checker accepts what HsLint refuses (" ^ checkOut ^ ")")
        else if not refused andalso status <> 0 then
          fail (job ^ ": the checker refuses: " ^ first ^ " (" ^ checkOut ^ ")")
        else ()
      end

  (* ---- the expectations of tests/hs ---- *)

  (* the disagreements listed: the program, from tests/hs, and why *)
  fun disagreements () =
    List.mapPartial (fn l => case String.fields (fn c => c = #"\t") l of
                               p :: why :: _ => if String.isPrefix "#" p orelse p = "program" then NONE else SOME (p, why)
                             | _ => NONE)
      (lines (read (fromRoot (dir ^ "/disagreements.tsv"))))

  (* the class of the row a program's name gives, from the table *)
  fun classes () =
    List.mapPartial (fn l => case String.fields (fn c => c = #"\t") l of
                               id :: _ :: _ :: cls :: _ => SOME (id, cls)
                             | _ => NONE)
      (lines (read (fromRoot "tests/hs/conformance.tsv")))

  fun rowOf (p : Lang.program) = hd (String.fields (fn c => c = #"_") (#name p))

  val typeClasses = ["static", "prelude", "library"]

  fun errorPrograms () =
    let val cls = classes ()
    in
      List.filter (fn p => case List.find (fn (id, _) => id = rowOf p) cls of
                             SOME (_, c) => List.exists (fn t => t = c) typeClasses
                           | NONE => false)
        (programs "tests/hs/errors")
    end

  (* the judges' disagreements listed: the program, from tests/hs, and why *)
  fun judgeDisagreements () =
    List.mapPartial (fn l => case String.fields (fn c => c = #"\t") l of
                               p :: why :: _ => if String.isPrefix "#" p orelse p = "program" then NONE else SOME (p, why)
                             | _ => NONE)
      (lines (read (fromRoot (dir ^ "/judges.tsv"))))

  (* `expectOne (kind, name)`: a program of tests/hs/KIND, accept or lang
     inferred, errors refused; and the two judges, the checker alone
     (`--typecheck-only --lint=off`) and HsLint's second inference alone
     (`--dump-hslint`), of one verdict *)
  fun expectOne (kind, name) =
    case List.find (fn (p : Lang.program) => #name p = name) (programs ("tests/hs/" ^ kind)) of
      NONE => fail ("hs/hslint/" ^ kind ^ "/" ^ name ^ ": no such program")
    | SOME p =>
        let
          val key = kind ^ "/" ^ name
          val listed = List.find (fn (q, _) => q = key) (disagreements ())
          val out = run ^ "/hs-hslint/" ^ kind ^ "/" ^ slug name ^ ".out"
          val (status, got) = rhc (["--dump-hslint"], #src p, out)
          val refused = String.isPrefix "REFUSED" got
          val first = case lines got of l :: _ => l | [] => firstLine (out ^ ".err")
          val disagrees = if kind = "errors" then status = 0 else refused
        in
          (case (disagrees, listed) of
            (false, NONE) =>
              if kind <> "errors" andalso status <> 0 then say ("NOTE " ^ key ^ ": refused before HsLint: " ^ first ^ "\n")
              else ()
          | (true, SOME (_, why)) => say ("NOTE " ^ key ^ ": a listed disagreement: " ^ why ^ "\n")
          | (true, NONE) =>
              fail ("hs/hslint/" ^ key ^ ": " ^
                    (if kind = "errors" then "HsLint accepts a program of a type error's row"
                     else "HsLint refuses: " ^ first) ^ " (" ^ out ^ ")")
          | (false, SOME _) =>
              fail ("hs/hslint/" ^ key ^ ": listed in " ^ dir ^ "/disagreements.tsv, and HsLint and its expectation agree " ^
                    "now: remove the line"));
          judges (key, p, status <> 0, out)
        end

  (* the checker's verdict against HsLint's, refused or not *)
  and judges (key, p : Lang.program, hslintRefuses, out) =
    let
      val checkerOut = out ^ ".checker"
      val (checked, _) = rhc (["--typecheck-only", "--lint=off"], #src p, checkerOut)
      val checkerRefuses = checked <> 0
      val listed = List.find (fn (q, _) => q = key) (judgeDisagreements ())
    in
      case (checkerRefuses = hslintRefuses, listed) of
        (true, NONE) => ()
      | (false, SOME (_, why)) => say ("NOTE " ^ key ^ ": a listed disagreement of the judges: " ^ why ^ "\n")
      | (false, NONE) =>
          fail ("hs/hslint/" ^ key ^ ": the judges part: " ^
                (if checkerRefuses then "the checker refuses (" ^ firstLine (checkerOut ^ ".err") ^ ") and HsLint accepts"
                 else "HsLint refuses and the checker accepts") ^ " (" ^ out ^ ")")
      | (true, SOME _) =>
          fail ("hs/hslint/" ^ key ^ ": listed in " ^ dir ^ "/judges.tsv, and the judges agree now: remove the line")
    end

  (* the K-th shard of N of a directory's programs *)
  val shards = 4

  fun shardOf (kind, k, n) =
    let
      val ps = if kind = "errors" then errorPrograms () else programs ("tests/hs/" ^ kind)
      val names = sort (List.map #name ps)
      val sorted = List.mapPartial (fn n => List.find (fn (p : Lang.program) => #name p = n) ps) names
    in
      List.mapPartial (fn (i, p) => if i mod n = k - 1 then SOME p else NONE)
        (ListPair.zip (List.tabulate (length sorted, fn i => i), sorted))
    end

  fun expectShard (kind, k, n) = List.app (fn (p : Lang.program) => expectOne (kind, #name p)) (shardOf (kind, k, n))
  fun expectSample kind =
    List.app (fn (p : Lang.program) => expectOne (kind, #name p))
             (List.filter (fn (p : Lang.program) => HsLang.sampled (#name p))
                          (if kind = "errors" then errorPrograms () else programs ("tests/hs/" ^ kind)))

  (* ---- the faults of the comparison's rules ---- *)

  val faultProgram = dir ^ "/faults.hs"
  val faultClaims = dir ^ "/faults.expected"

  (* each rule's fault: the rule it must reach *)
  val faults = ["kind", "derive", "binding", "rule1", "type", "numeric", "standard", "rule2", "default",
                "bindg", "dict tuple", "dict var", "dict inst", "dict super", "super", "method", "slot", "scc",
                "target", "dictionary", "dfun"]

  (* the haskell2010 roadmap's M22: programs each held to its own
     expected dump, with the faults of the rules whose new paths they
     reach first: mptc.hs, a class of two parameters with superclasses and
     instances found by matching, a superclass by its tagged selector
     (`dict super`) and the superclasses of such an instance (`super`);
     flexdict.hs, the dictionary of an instance at a head not of Haskell
     98's shape (`dict inst`); and M21b's reuse.hs, a dictionary reused
     whole, GND's and DerivingVia's, held to HsLint's representation
     (`dict inst`), and a default's dictionaries to its own context
     (`dict tuple`) *)
  val more = [(dir ^ "/mptc.hs", dir ^ "/mptc.expected", ".mptc", ["dict super", "super"]),
              (dir ^ "/flexdict.hs", dir ^ "/flexdict.expected", ".flexdict", ["dict inst"]),
              (dir ^ "/reuse.hs", dir ^ "/reuse.expected", ".reuse", ["dict inst", "dict tuple"])]

  fun faultsAll () =
    let
      val out = run ^ "/hs-hslint/faults"
      val () = mkdirs out
      (* against the snapshot, HsLint taking its inference of the library
         from the parts of its units, whole (`--whole`), inferring the
         library too, or in units with a store (`--units`), one of its own
         each time so that the program's unit is made: each fault refused
         all three ways *)
      datatype way = Snapshot | Whole | Units
      fun rhcWith ((program, claims), fault, file, way) =
        let
          val store = file ^ ".store"
          val () = rmTree store
        in
          execEnv (fn e => if fault = "" then unsetEnv ["RHC_HSLINT_FAULT"] e else setEnv ("RHC_HSLINT_FAULT", fault) e)
            {cmd = [fromRoot "bin/rhc"] @
                   (case way of
                      Snapshot => ["--desugar-only"]
                    | Whole => ["--whole", "--desugar-only"]
                    | Units => ["--units", "--store", store, "-o", file ^ ".rbc"]) @
                   ["--lint=2", "--hslint-claims=" ^ claims, program],
             dir = SOME root, stdin = "", stdout = file, stderr = file, timeout = 600}
          before rmTree store
        end
      val ways = [(Snapshot, ""), (Whole, ".whole"), (Units, ".units")]
      val listed = out ^ "/rules"
      val _ = exec {cmd = [fromRoot "bin/rhc", "--hslint-rules"], dir = SOME root, stdin = "", stdout = listed,
                    stderr = listed ^ ".err", timeout = 300}
      val rules = List.mapPartial (fn l => case String.fields (fn c => c = #"\t") l of r :: _ => SOME r | [] => NONE)
                    (lines (read listed))
      val clean = out ^ "/none.out"
      fun program (prog, name, fs) =
        List.app
          (fn (how, way) =>
             (if rhcWith (prog, "", clean ^ name ^ way, how) = 0 then ()
              else fail ("hs/hslint/faults: the program" ^ name ^ " is refused with its own claims" ^ way ^ ": " ^
                         firstLine (clean ^ name ^ way));
              List.app
                (fn f =>
                   let
                     val file = out ^ "/" ^ f ^ name ^ way ^ ".out"
                     val status = rhcWith (prog, f, file, how)
                     val text = read file
                   in
                     if status = 0 then fail ("hs/hslint/faults: " ^ f ^ name ^ way ^ ": accepted")
                     else if String.isSubstring "lint after hslint" text andalso String.isSubstring ("[" ^ f ^ "]") text then ()
                     else fail ("hs/hslint/faults: " ^ f ^ name ^ way ^ ": not refused by [" ^ f ^ "]: " ^ firstLine file)
                   end)
                fs))
          ways
    in
      if null rules then fail ("hs/hslint/faults: bin/rhc --hslint-rules names no rule: " ^ firstLine (listed ^ ".err")) else ();
      List.app (fn r => if List.exists (fn f => f = r) faults then ()
                        else fail ("hs/hslint/faults: the rule " ^ r ^ " has no fault")) rules;
      List.app (fn f => if List.exists (fn r => r = f) rules then ()
                        else fail ("hs/hslint/faults: the fault " ^ f ^ " is no rule of bin/rhc --hslint-rules")) faults;
      program ((faultProgram, faultClaims), "", faults);
      List.app (fn (prog, claims, name, fs) => program ((prog, claims), name, fs)) more
    end

  (* ---- a linted build is a plain one ---- *)

  (* each fixture the dump infers, compiled (`-o`) at level 2, HsLint's
     checks and CoreLint's with it, and at level 0 (RUNE_LINT empty): the
     same status and the same bytes, since no check changes what rhc
     makes (the roadmap's M16, as levelsOne holds Rune's) *)
  fun levelsAll () =
    let
      val out = run ^ "/hs-hslint/levels"
      val () = mkdirs out
      fun build (level, p : Lang.program) =
        let
          val file = out ^ "/" ^ slug (#name p) ^ "." ^ level
          val log = file ^ ".log"
          val status =
            execEnv (fn e => if level = "2" then setEnv ("RUNE_LINT", "2") e else unsetEnv ["RUNE_LINT"] e)
              {cmd = [fromRoot "bin/rhc", "-o", file, #src p], dir = SOME root, stdin = "", stdout = log, stderr = log,
               timeout = 600}
        in
          (status, file, log)
        end
      val inferred =
        List.filter (fn ((p : Lang.program), ms) =>
                       List.exists (fn (m, _) => m = "") ms
                       andalso not (String.isPrefix "REFUSED" (read (fromRoot (expectedOf (#base p, ""))))))
          (fixtures ())
    in
      if null inferred then fail "hs/hslint/levels: no fixture to build" else ();
      List.app
        (fn (p : Lang.program, _) =>
           let
             val (s2, f2, l2) = build ("2", p)
             val (s0, f0, l0) = build ("0", p)
           in
             if s2 <> s0 then
               fail ("hs/hslint/levels: " ^ #name p ^ ": built at level 2 with status " ^ Int.toString s2 ^ " (" ^
                     firstLine l2 ^ ") and at level 0 with " ^ Int.toString s0 ^ " (" ^ firstLine l0 ^ ")")
             else if s2 = 0 andalso not (same (f2, f0)) then
               fail ("hs/hslint/levels: " ^ #name p ^ ": the build at level 2 is not the build at level 0: " ^ f2 ^ ", " ^ f0)
             else ()
           end)
        inferred
    end

  (* ---- G2's line: every suite under RUNE_LINT=2 ---- *)

  (* the run's lint level: the roadmap's G2 holds HsLint, CoreLint and
     MidLint clean at level 2 over every suite, which bin/rune-test's own
     RUNE_LINT=2 gives every job; a run that sets it otherwise checks less,
     and says so here rather than pass G2's line by not looking *)
  fun lintLevel () =
    case env ("RUNE_LINT", "") of
      "2" => ()
    | v => fail ("hs/hslint/lint-level: this run's RUNE_LINT is " ^ (if v = "" then "unset" else v) ^
                 ", and G2 holds HsLint, CoreLint and MidLint clean at level 2 over every suite " ^
                 "(bin/rune-test sets RUNE_LINT=2 unless told otherwise)")

  (* ---- the tree ---- *)

  fun job (name, cmd, timeout) =
    Test.it name
      {program = "/bin/sh", args = ["sh", "-c", "exec " ^ cmd],
       env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds timeout, cap = 0, cpus = 1, memory = 500,
       pools = [], exclusive = false, after = [], judge = failLines} : Run.command Test.tree

  fun tagged tags t = List.foldl (fn (tag, t) => Test.tag tag t) t tags

  val covers = ["covers:lib/language/haskell/*", "covers:src/rhc/*", "covers:share/rhc/*", "covers:tests/hs/hslint/*",
                "covers:tests/hs/accept/*", "covers:tests/hs/lang/*", "covers:tests/hs/errors/*",
                "covers:tests/runner/hslint.sml", "covers:rhc.build", "covers:rhc.plan"]

  fun tree () =
    let
      val cmd = "\"$RUNE_TEST_ROOT\"/bin/rune-test "
      val dumps =
        List.concat
          (List.map (fn ((p : Lang.program), ms) =>
                       List.map (fn (m, _) =>
                                   job ("dump/" ^ #name p ^ (if m = "" then "" else "/" ^ m),
                                        cmd ^ "hs-hslint-dump " ^ quote (#name p) ^ " " ^ quote m, 600))
                         ms)
             (fixtures ()))
      (* a directory's sample (ruling 47) in make check, its shards nightly
         (the roadmap's D56, the lead's rulings 45 and 47: about 10% of make
         check for rhc's families) *)
      fun expect kind =
        Test.tag "check" (job (kind ^ "/sample", cmd ^ "hs-hslint-expect-shard " ^ kind ^ " sample", 3600))
        :: List.tabulate (shards, fn i =>
                                    let val k = Int.toString (i + 1) ^ "-of-" ^ Int.toString shards
                                    in Test.tag "nightly" (job (kind ^ "/" ^ k, cmd ^ "hs-hslint-expect-shard " ^ kind ^ " " ^ k, 3600)) end)
    in
      Test.describe "hs/hslint"
        [tagged (["hs"] @ covers)
           (Test.requires ["rhc"]
              (Test.describe ""
                 (List.map (Test.tag "check")
                    (dumps @ [job ("faults", cmd ^ "hs-hslint-faults", 1200), job ("levels", cmd ^ "hs-hslint-levels", 1800)])
                  @ [Test.tag "check" (Test.tag "nightly" (job ("lint-level", cmd ^ "hs-hslint-lint-level", 60)))]
                  @ expect "accept" @ expect "lang" @ expect "errors")))]
    end

  fun command args =
    case args of
      ["hs-hslint-dump", name, mode] => SOME (fn () => dumpOne (name, mode))
    | ["hs-hslint-faults"] => SOME faultsAll
    | ["hs-hslint-levels"] => SOME levelsAll
    | ["hs-hslint-lint-level"] => SOME lintLevel
    | ["hs-hslint-expect", kind, name] => SOME (fn () => expectOne (kind, name))
    | ["hs-hslint-expect-shard", kind, "sample"] => SOME (fn () => expectSample kind)
    | ["hs-hslint-expect-shard", kind, kn] =>
        (case String.fields (fn c => c = #"-") kn of
           [k, "of", n] =>
             (case (Int.fromString k, Int.fromString n) of
                (SOME k, SOME n) => SOME (fn () => expectShard (kind, k, n))
              | _ => NONE)
         | _ => NONE)
    | _ => NONE
end
