(* bin/rhc against the whole program (the haskell98 roadmap's D45, its A;
   rulings 66 and 67; src/rhc/driver.sml, RhcDriver.front): bin/rhc takes
   the library's units from its snapshot, bin/rhc.layer, made by make, and
   reads, checks and desugars only a program's own modules, a unit at a
   time; `--whole` reads and checks the library too, the reference. The
   two must print the same.

   - `hs/snapshot/layer`: bin/rhc.layer holds the units of this rhc
     (`bin/rhc --identity`) and of no other, and is newer than every file
     of share/rhc, which `make bin/rhc` holds it to.
   - `hs/snapshot/languages`: the one snapshot holds every language's
     library (the haskell2010 roadmap's D1 and M6): of each, a Main of its
     language importing every module it lists (`bin/rhc --language=L
     --library-modules`), checked with no store, takes every unit of the
     library from it, and names no other library's (`--show-units`); and a
     program of both languages, compiled under 98, 2010, 98 and 2010 with a
     store of its own, takes its library's units each time and every unit
     and the link the second time round, each language's configuration
     kept beside the other's (E13).
   - `hs/snapshot/accept/K-of-N`, `hs/snapshot/errors/K-of-N`,
     `hs/snapshot/lang/K-of-N`: every program of the directory checked
     both ways, `bin/rhc --typecheck-only --lint=2` with its `.cargs`,
     prints the same, standard output and error, and ends with the same
     status; at level 2, the runner's own (RUNE_LINT=2), HsLint replays
     each way the records of the modules the program reaches, against the
     snapshot each unit after the parts of those before. A program's own
     options that shape the library's reading (`--cycle-default=scc`)
     send both ways whole. A program of tests/hs/lang is also run both
     ways on Core's interpreter, its `.stdin` its standard input, as deep
     as its `.vmargs` let the VM go (HsLang.depthOf), in a directory of its
     own, to the same output and status (a program the interpreter cannot
     run in time, `-- interp: slow: REASON`, HsInterpVm, is not run, and a
     run out of its time fails: nothing is compared), and every
     eighth of a shard has its Core compared too (`--desugar-only
     --dump-after=desugar --canonical-core`): what main reaches of the
     units, the library's taken from the snapshot, is what main reaches of
     the Core a whole desugaring gives, declaration by declaration. Not
     their order, which differs: the units are joined in their order, each
     unit's types before its values, and a whole desugaring puts every type
     before every value; nor a value main does not reach, which a whole
     desugaring may keep (a constructor's function of the constructor's
     name where only the constructor is made); their bytecode is the same
     (hs/units' comparisons). tests/hs/lang's shards are twice as many.

   The programs of a directory are judged in `shards` jobs, the K-th
   taking every N-th from the K-th, each a line FAIL for each program
   that differs, all nightly; make check's job of a directory, `sample`,
   takes the sample of ruling 47 (HsLang.sampled: one program in
   HsLang.sampleOneIn, by its name's hash, never one of lang-nightly.txt)
   (the roadmap's D56, the lead's rulings 45 and 47), and of
   tests/hs/lang every fourth of the sample has its Core compared too.
   `bin/rune-test hs-snapshot-one KIND NAME` judges one. *)
structure HsSnapshotJobs =
struct
  open Sh

  fun fail s = say ("FAIL " ^ s ^ "\n")

  val suffixes = [".hs", ".lhs"]
  val mains = ["Main.hs", "Main.lhs"]
  val kinds = ["accept", "errors", "lang"]
  val shards = 4

  fun programs kind = Lang.programsOf ("tests/hs/" ^ kind, suffixes, mains)

  fun rhc () = fromRoot "bin/rhc"

  (* the first line where `a` and `b` differ, `a` from `way`, `b` whole *)
  fun firstDifferenceBy way (a, b) =
    let
      fun go (n, x :: xs, y :: ys) = if x = y then go (n + 1, xs, ys) else (n, x, y)
        | go (n, x :: _, []) = (n, x, "(nothing)")
        | go (n, [], y :: _) = (n, "(nothing)", y)
        | go (n, [], []) = (n, "", "")
      val (n, x, y) = go (1, String.fields (fn c => c = #"\n") a, String.fields (fn c => c = #"\n") b)
    in
      "line " ^ Int.toString n ^ ": `" ^ x ^ "` " ^ way ^ ", `" ^ y ^ "` whole"
    end

  val firstDifference = firstDifferenceBy "against the snapshot"

  (* a command of rhc's on a program both ways, `way` with `flags` and
     whole: `stage` names it, `args` are its own, before the program's
     `.cargs` and file; its standard output, error and status alike *)
  fun compareStage {family : string, way : string, flags : string list} (stage, args, stdin) (kind, p : Lang.program) =
    let
      val out = run ^ "/" ^ String.translate (fn #"/" => "-" | c => str c) family ^ "/" ^ kind ^ "/" ^ #name p
      val () = mkdirs out
      val cargs = words (#base p ^ ".cargs")
      fun one (tag, flags) =
        let
          val file = out ^ "/" ^ stage ^ "-" ^ tag
          (* in a directory of its own, where a program writes its files *)
          val here = out ^ "/" ^ stage ^ "-" ^ tag ^ ".dir"
          val () = (rmTree here; mkdirs here)
          val status = exec {cmd = [rhc ()] @ flags @ args @ cargs @ [fromRoot (#src p)], dir = SOME here, stdin = stdin,
                             stdout = file ^ ".out", stderr = file ^ ".err", timeout = 600}
        in
          (status, read (file ^ ".out"), read (file ^ ".err"))
        end
      (* a check at level 2, where HsLint replays the records each way
         gives; a run and its Core at level 0, what they print the point *)
      val lint = if stage = "check" then "--lint=2" else "--lint=0"
      val (s1, o1, e1) = one ("way", flags @ [lint])
      val (s2, o2, e2) = one ("whole", ["--whole", lint])
      val what = family ^ "/" ^ kind ^ "/" ^ #name p ^ (if stage = "check" then "" else " (" ^ stage ^ ")")
    in
      (* two runs out of their time agree on nothing: 124 is the timeout's
         status (Sh.exec), not the program's *)
      if s1 = 124 orelse s2 = 124 then
        fail (what ^ ": rhc ran out of its 600 s " ^ (if s1 = 124 then way else "whole") ^ ", so nothing is compared")
      else if s1 <> s2 then
        fail (what ^ ": status " ^ Int.toString s1 ^ " " ^ way ^ ", " ^ Int.toString s2 ^ " whole")
      else if o1 <> o2 then fail (what ^ ": standard output: " ^ firstDifferenceBy way (o1, o2))
      else if e1 <> e2 then fail (what ^ ": standard error: " ^ firstDifferenceBy way (e1, e2))
      else ()
    end

  (* a program checked both ways: `way`, with `flags`, and whole; the
     family's jobs are `family/KIND/...` *)
  fun compareWith way (kind, p) = compareStage way ("check", ["--typecheck-only"], "") (kind, p)

  (* a program's Core both ways, as desugaring leaves it in its canonical
     form (`--desugar-only --dump-after=desugar --canonical-core`): what
     main reaches, each declaration by name, so that neither the order the
     units are joined in nor a declaration main does not reach, which a
     whole desugaring may keep, tells them apart *)
  fun compareCore way (kind, p : Lang.program) =
    compareStage way ("core", ["--desugar-only", "--dump-after=desugar", "--canonical-core"], "") (kind, p)

  (* a run program of tests/hs/lang run both ways, on Core's interpreter,
     its `.stdin` file its standard input, as deep as its `.vmargs` let the
     VM go, but one the interpreter cannot run in time (`-- interp: slow:
     REASON`, tests/runner/hsinterp.sml); with `core`, its Core too *)
  fun compareRun way core (kind, p : Lang.program) =
    let val stdin = if exists (#base p ^ ".stdin") then #base p ^ ".stdin" else ""
    in
      if isSome (HsInterpVm.tooSlow (fromRoot (#src p))) then ()
      else compareStage way ("run", HsLang.depthOf p, stdin) (kind, p);
      if core then compareCore way (kind, p) else ()
    end

  val snapshot = {family = "hs/snapshot", way = "against the snapshot", flags = []}

  (* a program of the directory checked both ways *)
  fun compareOne (kind, p) = compareWith snapshot (kind, p)

  (* and for tests/hs/lang run, and its Core compared where `core` *)
  fun compareOneWith core (kind, p) =
    (compareOne (kind, p); if kind = "lang" then compareRun snapshot core (kind, p) else ())

  fun shardOf (kind, k, n) =
    let
      val ps = programs kind
      val names = sort (List.map #name ps)
      val sorted = List.mapPartial (fn nm => List.find (fn (p : Lang.program) => #name p = nm) ps) names
    in
      List.mapPartial (fn (i, p) => if i mod n = k - 1 then SOME p else NONE)
        (ListPair.zip (List.tabulate (length sorted, fn i => i), sorted))
    end

  (* a shard, every eighth program's Core compared too *)
  fun compareShard (kind, k, n) =
    List.app (fn (i, p) => compareOneWith (i mod 8 = 0) (kind, p))
      (let val ps = shardOf (kind, k, n) in ListPair.zip (List.tabulate (length ps, fn i => i), ps) end)
  (* make check's sample, checked both ways; of tests/hs/lang, every
     fourth program of it has its Core compared too *)
  fun compareSample kind =
    let val ps = List.filter (fn (p : Lang.program) => HsLang.sampled (#name p)) (programs kind)
    in
      List.app (fn (i, p) => (compareOne (kind, p); if kind = "lang" andalso i mod 4 = 0 then compareCore snapshot (kind, p) else ()))
        (ListPair.zip (List.tabulate (length ps, fn i => i), ps))
    end

  fun compareNamed (kind, name) =
    case List.find (fn (p : Lang.program) => #name p = name) (programs kind) of
      SOME p => compareOne (kind, p)
    | NONE => fail ("hs/snapshot: no program " ^ name ^ " in tests/hs/" ^ kind)

  (* the layer: of this rhc alone, and newer than what it is made of *)
  fun layer () =
    let
      val out = run ^ "/hs-snapshot"
      val () = mkdirs out
      val said = out ^ "/identity.out"
      val _ = exec {cmd = [rhc (), "--identity"], dir = SOME root, stdin = "", stdout = said, stderr = said, timeout = 300}
      val identity = firstLine said
      val dir = fromRoot "bin/rhc.layer"
      fun mtime f = OS.FileSys.modTime f
      fun files dir =
        List.concat (List.map (fn e => let val p = dir ^ "/" ^ e in if isDir p then files p else [p] end) (entries dir))
      (* the configurations of the layer, by the identity their about names *)
      val identities =
        if not (isDir dir) then []
        else List.mapPartial
          (fn c => case List.find (String.isPrefix "identity ") (lines (read (dir ^ "/" ^ c ^ "/units/about"))) of
                     SOME l => SOME (String.extract (l, size "identity ", NONE))
                   | NONE => NONE)
          (entries dir)
      val stale =
        if not (isDir dir) then []
        else List.mapPartial (fn f => if Time.> (mtime f, mtime dir) then SOME (f ^ " is newer") else NONE)
               (files (fromRoot "share/rhc"))
    in
      if not (isDir dir) then fail "hs/snapshot/layer: bin/rhc.layer is not there: make bin/rhc"
      else if identity = "" then fail ("hs/snapshot/layer: bin/rhc --identity says nothing")
      else if not (List.exists (fn i => i = identity) identities) then
        fail ("hs/snapshot/layer: bin/rhc.layer holds no unit of this rhc (identity " ^ identity ^ "): make bin/rhc")
      else
        case List.filter (fn i => i <> identity) identities of
          [] => ()
        | i :: _ => fail ("hs/snapshot/layer: bin/rhc.layer holds units of another rhc (identity " ^ i ^ ")");
      case stale of
        [] => ()
      | f :: _ => fail ("hs/snapshot/layer: bin/rhc.layer is stale, " ^ f ^ ": make bin/rhc")
    end

  (* the languages (the haskell2010 roadmap's D1 and M6): the one snapshot
     holds every language's library, each in configurations of its own *)
  val languageNames = ["haskell98", "haskell2010"]

  fun languages () =
    let
      val job = "hs/snapshot/languages: "
      val out = run ^ "/hs-snapshot/languages"
      val () = (rmTree out; mkdirs out)
      fun f x = out ^ "/" ^ x
      (* each unit --show-units names, with how it was had, and the link *)
      fun units file =
        let
          fun how (l, prefix) = String.tokens (fn c => c = #" " orelse c = #",") (String.extract (l, size prefix, NONE))
        in
          List.mapPartial
            (fn l =>
               if String.isPrefix "rhc: unit " l then
                 case how (l, "rhc: unit ") of
                   n :: h :: _ => SOME (String.substring (n, 0, size n - 1), h)
                 | _ => NONE
               else if String.isPrefix "rhc: link: " l then
                 case how (l, "rhc: link: ") of
                   h :: _ => SOME ("the link", h)
                 | _ => NONE
               else NONE)
            (lines (read file))
        end
      (* bin/rhc under `language` with --show-units, in `dir`: the units *)
      fun rhcUnder (language, dir, args, tag) =
        let
          val st = exec {cmd = [rhc (), "--language=" ^ language, "--show-units"] @ args, dir = SOME dir, stdin = "",
                         stdout = f (tag ^ ".out"), stderr = f (tag ^ ".err"), timeout = 600}
        in
          if st = 0 then SOME (units (f (tag ^ ".err")))
          else (fail (job ^ tag ^ ": status " ^ Int.toString st ^ ", not 0: " ^ firstLine (f (tag ^ ".err"))); NONE)
        end
      fun ofLibrary l (n : string) = String.isPrefix (l ^ ":") n
      (* every unit of the library of `language` taken, and none of
         another's named *)
      fun libraryTaken (tag, language, us) =
        let val (lib, rest) = List.partition (fn (n, _) => ofLibrary language n) us
        in
          if null lib then fail (job ^ tag ^ ": --show-units names no unit of the " ^ language ^ " library (" ^ f (tag ^ ".err") ^ ")")
          else List.app (fn (n, h) => if h = "taken" then ()
                                      else fail (job ^ tag ^ ": the library's unit " ^ n ^ " is " ^ h ^ ", not taken from the snapshot"))
                 lib;
          List.app (fn (n, _) => if List.exists (fn l => ofLibrary l n) languageNames
                                 then fail (job ^ tag ^ ": a unit of another language's library, " ^ n) else ())
            rest
        end
      (* a Main of `language` that imports every module its library
         lists, checked with no store: every unit of its library taken *)
      fun library language =
        let
          val dir = f language
          val () = mkdirs dir
          val said = f (language ^ "-modules.out")
          val st = exec {cmd = [rhc (), "--language=" ^ language, "--library-modules"], dir = SOME dir, stdin = "",
                         stdout = said, stderr = said, timeout = 300}
          val ms = lines (read said)
        in
          if st <> 0 orelse null ms then fail (job ^ language ^ ": --library-modules: status " ^ Int.toString st ^ ": " ^ firstLine said)
          else
            (write (dir ^ "/Main.hs", String.concat (List.map (fn m => "import " ^ m ^ "\n") ms) ^ "main :: IO ()\nmain = return ()\n");
             case rhcUnder (language, dir, ["--no-store", "--typecheck-only", dir ^ "/Main.hs"], language ^ "-library") of
               SOME us => libraryTaken (language ^ "-library", language, us)
             | NONE => ())
        end
      (* E13: a program of both languages compiled under each in turn,
         twice, with a store of its own: its library's units taken each
         time, and the second time round every unit and the link, each
         language's configuration kept beside the other's *)
      val both = f "both"
      val () = mkdirs both
      val () = write (both ^ "/Main.hs", "module Main (main) where\n\nmain :: IO ()\nmain = print (sum [1 .. 10 :: Int])\n")
      fun switch (round, language) =
        let val tag = "both-" ^ Int.toString round ^ "-" ^ language
        in
          case rhcUnder (language, both, ["--store", both ^ "/store", both ^ "/Main.hs", "-o", f (tag ^ ".rbc")], tag) of
            NONE => ()
          | SOME us =>
              (libraryTaken (tag, language, us);
               if round = 1 then ()
               else
                 List.app (fn (n, h) => if h = "taken" then ()
                                        else fail (job ^ tag ^ ": " ^ n ^ " is " ^ h ^ ", not taken from the store or the snapshot"))
                   us)
        end
    in
      List.app library languageNames;
      List.app switch [(1, "haskell98"), (1, "haskell2010"), (2, "haskell98"), (2, "haskell2010")]
    end

  (* ---- the tree ---- *)

  fun job (name, cmd, timeout) =
    Test.it name
      {program = "/bin/sh", args = ["sh", "-c", "exec " ^ cmd],
       env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds timeout, cap = 0, cpus = 1, memory = 500,
       pools = [], exclusive = false, after = [], judge = failLines} : Run.command Test.tree

  fun tagged tags t = List.foldl (fn (tag, t) => Test.tag tag t) t tags

  val components = ["component:rhc"]

  fun tree () =
    let
      val cmd = "\"$RUNE_TEST_ROOT\"/bin/rune-test "
      (* tests/hs/lang's, which run and compare Core too, in twice as many *)
      fun shardsOf kind = if kind = "lang" then 2 * shards else shards
      fun shardJobs kind =
        Test.tag "check" (job (kind ^ "/sample", cmd ^ "hs-snapshot-shard " ^ kind ^ " sample", 3600))
        :: List.tabulate (shardsOf kind, fn i =>
                                    let val k = Int.toString (i + 1) ^ "-of-" ^ Int.toString (shardsOf kind)
                                    in Test.tag "nightly" (job (kind ^ "/" ^ k, cmd ^ "hs-snapshot-shard " ^ kind ^ " " ^ k, 3600)) end)
    in
      Test.describe "hs/snapshot"
        [tagged (["hs"] @ components)
           (Test.needs ["bin/rhc"]
              (Test.describe ""
                 (Test.tag "check" (job ("layer", cmd ^ "hs-snapshot-layer", 300))
                  :: Test.tag "check" (job ("languages", cmd ^ "hs-snapshot-languages", 600))
                  :: List.concat (List.map shardJobs kinds))))]
    end

  fun command args =
    case args of
      ["hs-snapshot-layer"] => SOME layer
    | ["hs-snapshot-languages"] => SOME languages
    | ["hs-snapshot-one", kind, name] => SOME (fn () => compareNamed (kind, name))
    | ["hs-snapshot-shard", kind, "sample"] => SOME (fn () => compareSample kind)
    | ["hs-snapshot-shard", kind, kn] =>
        (case String.fields (fn c => c = #"-") kn of
           [k, "of", n] =>
             (case (Int.fromString k, Int.fromString n) of
                (SOME k, SOME n) => SOME (fn () => compareShard (kind, k, n))
              | _ => NONE)
         | _ => NONE)
    | _ => NONE
end
