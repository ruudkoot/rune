(* The coverage guard (docs/testing.md, The coverage guard; the testing-time
   roadmap's D11 and M11): what the milestone set finds, held to a baseline
   in the tree, against what the campaign level's tests of the tag check
   find, the tests the milestone is drawn from (D11 as ruled on 2026-12-13);
   and what the campaign's other tests, of the tag nightly alone, reach
   beyond those, measured apart.

     bin/rune-test guard coverage [OPTIONS]
     bin/rune-test guard coverage-nightly [OPTIONS]
     bin/rune-test guard mutants [OPTIONS] [--ids ID,ID] [--all]
     bin/rune-test guard faults [OPTIONS] [--replay]
     bin/rune-test guard check [--out DIR] [--baseline FILE] [--write]
     bin/rune-test guard sets [OPTIONS]

   OPTIONS: `--milestone SET`, the milestone set (`GUARD_MILESTONE`, by
   default `level:milestone`); `--campaign SET`, the campaign level
   (`GUARD_CAMPAIGN`, by default `level:campaign`); `-j N`, the processors
   of a run (4); `--out DIR`, where the figures go
   (build/guard/out); `--work DIR`, where the trees, runs and compilers go
   (build/guard: two commands at once each need their own). A SET is
   `set:FILE` (a test's path a line, as `bin/rune-test --set` reads them),
   `tier:NAME` or `level:NAME`: its tests and the tests they wait for, by
   `bin/rune-test list`. Of a level, the tests it holds in every window of
   the programs that rotate (docs/testing.md, Levels): its lists at the
   seeds 0 and 1, whose windows do not meet, both; so that a figure does
   not move with the commit that picks the window.

   Each measure runs tests through the runner, `bin/rune-test run --set`,
   in a tree of its own under WORK/trees: links to this tree's files but
   for bin/ and tests/out (as tests/runner/hsmutants.sml's), and in bin/
   links but for what the measure puts there and bin/rune-stack (the
   Makefile's names this tree's bin/rune by its absolute path), each at
   the time of the file it stands for. The runs make nothing
   (`--no-build`): what their tests need (`Test.needs`) is made in this
   tree first, as the nightly's build makes it (a dry run, a make of what
   is missing or out of date). So this tree is never changed but by that
   make, and a run sees what make check's does.

   - coverage: the C runtime's lines and branch arcs that the runs of
     tests/lang's programs reach, each on the gcov build of its way's VM
     (build/guard/VARIANT/runevm, make guard-vms, in the place of the VM by
     a wrapper that sends a program's run there: `--checked`, `--restore`),
     and the compiler's positions (the line table's entries of
     bin/rune.rbc, as file, line and column) that the compiles run, on the
     VM built with RUNE_PCCOV (build/guard/pccov/runevm: it marks each
     instruction it runs into the map RUNE_PCCOV names,
     runtime/sys/sys_posix.c). Of the tests/lang family (compile/*, errors/*,
     lang/* but the ways of the hosts' compilers, of native code, of other
     machines and of the sanitizer's VM, which run neither): the milestone
     set's tests, then the campaign level's others of the tag check, so
     that the campaign's figure is the union.
     Into OUT/coverage.tsv, what the campaign's tests of check reach that
     the milestone set does not into OUT/unreached.txt, and all they reach
     into OUT/reached.txt.
   - coverage-nightly: the same measure of the campaign level's tests of
     the family that are not of the tag check (the collector's programs in
     its ways, tests/lang in the stress ways), which the milestone can never
     hold: what they reach that its tests of check do not (by
     OUT/reached.txt, as coverage last wrote it), into
     OUT/coverage-nightly.tsv and OUT/nightly-only.txt. A figure of the
     campaign alone, which check reports and does not judge.
   - mutants: each mutant of the compiler (tests/runner/compilermutantlist.sml)
     that the baseline says the campaign level kills (every one with
     `--all`, those named with `--ids`), built as make check's
     compiler-mutants/built-ID builds it, put as bin/rune.rbc of a tree,
     and run through the milestone set's own tests and judges: first the
     test that killed it last (the baseline's) and those the level names
     as its catchers (tests/runner/levels.tsv), then the stages of
     tests/lang's family (the compiles; the default way; the other ways;
     the differential checks: levels, units, units-stack and positions),
     each in batches, in an order by the mutant's name, until
     a test fails that passes with the good compiler. Into OUT/mutants.tsv,
     with the stage, the test and the CPU of the runs (not the build).
   - faults: each fault of tests/guard/faults.tsv (E1's catalogue: the
     faults of Rune a test found, with the tests that failed) is caught by
     a set that holds one of its tests (of the campaign, its tests of the
     tag check; a fault its other tests alone catch is said); with
     `--replay`, a fault with a patch (tests/guard/faults/ID.patch, its fix
     reverted on today's compiler) is built as a mutant is and run as one,
     its own tests first.
     Into OUT/faults.tsv.

   check holds OUT's figures to tests/guard/baseline.tsv and fails where
   the milestone set's is below it: a mutant it killed that it does not
   kill, a fault it caught that it misses, or, of coverage, more of what
   the campaign's tests of check reach unreached by the milestone set than
   the baseline has, beyond its tolerance. A coverage figure whose
   campaign the baseline has as `-` is to be measured: check says so and
   does not judge it. The rows `nightly` (coverage-nightly's) are
   reported, never judged. `--write` writes the baseline from OUT instead;
   a baseline lowered so needs the owner's word. *)
structure Guard =
struct
  open Sh
  exception Failed of string
  fun need (ok, why) = if ok then () else raise Failed why

  (* the VMs make guard-vms builds; and where a command's trees, runs and
     compilers go (`--work`: two commands at once each need their own) *)
  val vms = fromRoot "build/guard"
  val work = ref vms
  val pid = SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))

  (* ---- the command line *)
  fun option (name, default) args =
    let fun go (a :: v :: rest) = if a = name then v else go (v :: rest) | go _ = default in go args end
  fun flag name args = List.exists (fn a => a = name) args
  type opts = {milestone : string, campaign : string, jobs : int, out : string, baseline : string, args : string list}
  (* the options, and a word that is none of them a mistake, as the
     runner's (lib/test/runner/cli.sml) *)
  val valued = ["--milestone", "--campaign", "-j", "--out", "--work", "--baseline", "--ids"]
  val flags = ["--all", "--replay", "--write"]
  fun unknown args =
    case args of
      a :: rest => if List.exists (fn x => x = a) valued then (case rest of _ :: more => unknown more | [] => NONE)
                   else if List.exists (fn x => x = a) flags then unknown rest
                   else SOME a
    | [] => NONE
  fun opts args : opts =
    (case unknown args of SOME a => raise Failed ("no option " ^ a ^ " of bin/rune-test guard") | NONE => ();
     work := fromRoot (option ("--work", "build/guard") args);
    {milestone = option ("--milestone", env ("GUARD_MILESTONE", "level:milestone")) args,
     campaign = option ("--campaign", env ("GUARD_CAMPAIGN", "level:campaign")) args,
     jobs = getOpt (Int.fromString (option ("-j", "4") args), 4),
     out = fromRoot (option ("--out", "build/guard/out") args),
     baseline = fromRoot (option ("--baseline", "tests/guard/baseline.tsv") args),
     args = args})

  fun fields l = String.fields (fn c => c = #"\t") l
  fun rows file = List.map fields (List.filter (fn l => not (String.isPrefix "#" l)) (lines (read file)))
  fun table (file, header, rs) =
    (mkdirs (OS.Path.dir file);
     write (file, String.concat (List.map (fn r => String.concatWith "\t" r ^ "\n") (header :: rs))))
  fun int n = Int.toString n
  (* a row's column `i`, or "" *)
  fun col (r, i) = if length r > i then List.nth (r, i) else ""
  fun under prefixes p = List.exists (fn x => String.isPrefix x p) prefixes

  (* sets of strings, sorted without repeats (the runner sees no
     collections library) *)
  structure StringSet =
  struct
    type set = string vector
    fun fromList xs =
      let fun go (a :: (r as b :: _), acc) = go (r, if a = b then acc else a :: acc)
            | go ([a], acc) = a :: acc
            | go ([], acc) = acc
      in Vector.fromList (List.rev (go (sort xs, []))) end
    val empty = fromList []
    fun toList (s : set) = Vector.foldr (op ::) [] s
    fun numItems (s : set) = Vector.length s
    fun member (s : set, x) =
      let fun go (lo, hi) = lo < hi andalso
                            (let val mid = (lo + hi) div 2
                             in case String.compare (Vector.sub (s, mid), x) of
                                  EQUAL => true | LESS => go (mid + 1, hi) | GREATER => go (lo, mid) end)
      in go (0, Vector.length s) end
    fun union (a, b) = fromList (toList a @ toList b)
    fun difference (a, b) = Vector.fromList (List.filter (fn x => not (member (b, x))) (toList a))
  end

  (* ---- sets *)
  (* the tests `bin/rune-test list WORDS` names, each with its tags (a line
     `PATH  [TAG,TAG]`) *)
  fun listing words : (string * string list) list =
    let
      val () = mkdirs (!work)
      val out = !work ^ "/list-" ^ pid ^ ".out"
      val code = exec {cmd = [fromRoot "bin/rune-test", "list"] @ words, dir = SOME root, stdin = "", stdout = out,
                       stderr = out, timeout = 900}
      val ls = lines (read out)
      fun test l =
        let val (_, tags) = Substring.position "  [" (Substring.full l)
        in
          if Substring.isEmpty tags then NONE
          else SOME (hd (String.tokens Char.isSpace l),
                     String.tokens (fn c => c = #"," orelse c = #"]") (Substring.string (Substring.triml 3 tags)))
        end
    in
      need (code = 0, "bin/rune-test list " ^ String.concatWith " " words ^ ": "
                      ^ (case ls of l :: _ => l | [] => "exit " ^ int code));
      List.mapPartial test ls
    end
  fun resolveTagged spec : (string * string list) list =
    let
      val (k, a) = Substring.splitl (fn c => c <> #":") (Substring.full spec)
      val arg = Substring.string (Substring.triml 1 a)
    in
      case Substring.string k of
        "set" => listing ["--set", fromRoot arg]
      | "tier" => listing ["--tier", arg]
      | "level" =>
          (* the level's tests in every window of its programs that rotate
             (docs/testing.md, Levels): its lists at the seeds 0 and 1,
             whose windows do not meet, both *)
          let
            val second = StringSet.fromList (List.map #1 (listing ["--level", arg, "--seed", "1"]))
          in
            case List.filter (fn (p, _) => StringSet.member (second, p)) (listing ["--level", arg, "--seed", "0"]) of
              [] => raise Failed ("no test in the level " ^ arg)
            | ts => ts
          end
      | _ => raise Failed ("a set is set:FILE, tier:NAME or level:NAME, not " ^ spec)
    end
  fun resolve spec = List.map #1 (resolveTagged spec)
  (* the campaign's tests of the tag check, the tests the milestone is drawn
     from and against which the nightly part holds it (D11 as ruled on
     2026-12-13), and its others, of the tag nightly alone, which the
     milestone can never hold: the weekly part measures their coverage
     apart *)
  fun campaignParts spec =
    let
      val ts = resolveTagged spec
      fun ofCheck (_, tags) = List.exists (fn t => t = "check") tags
    in (List.map #1 (List.filter ofCheck ts), List.map #1 (List.filter (not o ofCheck) ts)) end
  (* tests/lang's family, but the ways that run neither bin/rune.rbc nor
     the VMs of make guard-vms: the hosts' compilers (compile/HOST,
     errors/HOST, lang/host-HOST), native code and the VMs of other
     machines *)
  fun family p =
    case String.fields (fn c => c = #"/") p of
      top :: way :: _ :: _ =>
        (top = "compile" orelse top = "errors") andalso not (List.exists (fn h => h = way) Lang.hosts)
        orelse top = "lang" andalso not (List.exists (fn x => String.isPrefix x way) ["host-", "native", "port-"])
    | _ => false
  (* of those, coverage's: not the ways of a VM the guard does not count
     (the sanitizer's), which reach nothing it measures *)
  val counted = ["bin/runevm", "bin/runevm-stack", "bin/runevm-gcbits", "bin/runevm-cards", "bin/runevm-escape",
                 "bin/runevm-stack-escape"]
  fun otherVm way =
    List.exists (fn (w : Lang.way) =>
                   #name w = way andalso (case String.tokens Char.isSpace (#vm w) of
                                            v :: _ => not (List.exists (fn c => c = v) counted)
                                          | [] => true))
                Lang.ways
  fun coverageFamily p =
    family p andalso (case String.fields (fn c => c = #"/") p of
                        "lang" :: way :: _ => not (otherVm way)
                      | _ => true)
  val differential = under ["levels/", "units/", "units-stack/", "positions/"]

  (* ---- trees of their own *)
  val executable = Posix.FileSys.S.flags [Posix.FileSys.S.irwxu, Posix.FileSys.S.irgrp, Posix.FileSys.S.ixgrp,
                                          Posix.FileSys.S.iroth, Posix.FileSys.S.ixoth]
  fun script (path, text) = (write (path, "#!/bin/sh\n" ^ text); Posix.FileSys.chmod (path, executable))
  (* build/guard/trees/NAME: links to this tree's files but bin/ and
     tests/out, and in bin/ links but the files `own` makes there and
     bin/rune-stack, which names its tree's bin/rune by its absolute path
     (the Makefile's) *)
  fun tree (name, own : (string * (string -> unit)) list) =
    let
      val t = !work ^ "/trees/" ^ name
      val () = (rmTree t; mkdirs (t ^ "/bin"); mkdirs (t ^ "/tests/out"))
      fun link (sub, except) =
        List.app (fn e => if List.exists (fn x => x = e) except then ()
                          else Posix.FileSys.symlink {old = root ^ "/" ^ sub ^ e, new = t ^ "/" ^ sub ^ e})
                 (entries (root ^ "/" ^ sub))
    in
      link ("", ["bin", "tests"]); link ("bin/", "rune-stack" :: List.map #1 own); link ("tests/", ["out"]);
      script (t ^ "/bin/rune-stack", "exec " ^ quote (t ^ "/bin/rune") ^ " --target=stack \"$@\"\n");
      List.app (fn (n, make) => make (t ^ "/bin/" ^ n)) own;
      (* each file made here at the time of the file it stands for, so that
         make, which the runs only question (--no-build), finds the tree as
         up to date as this one *)
      List.app (fn n => if exists (root ^ "/bin/" ^ n)
                        then ignore (exec {cmd = ["touch", "-r", root ^ "/bin/" ^ n, t ^ "/bin/" ^ n], dir = NONE,
                                           stdin = "", stdout = "", stderr = "", timeout = 60})
                        else ())
               ("rune-stack" :: List.map #1 own);
      t
    end
  fun copyTo src dst =
    need (exec {cmd = ["cp", src, dst], dir = NONE, stdin = "", stdout = "", stderr = "", timeout = 60} = 0,
          "cannot copy " ^ src)

  (* the paths, a file of them for --set *)
  fun setFile (file, paths) = write (file, String.concat (List.map (fn p => p ^ "\n") paths))
  (* what the tests `paths` (and those they wait for) need made, made in
     this tree, before the trees run them without a make (--no-build): a
     make in a tree of links would write through them, with the tree's
     compiler, a mutant's among them. As the nightly's build makes what
     the level campaign needs: a dry run, a make of what it says is
     missing or out of date, and a dry run without building that must say
     nothing is *)
  fun makeNeeds (label, paths, jobs) =
    let
      val d = !work ^ "/runs/" ^ label ^ "-needs"
      val () = (rmTree d; mkdirs d)
      val set = d ^ "/set.txt"
      val () = setFile (set, paths)
      val stale = "  (missing or out of date)"
      fun dry extra =
        let
          val out = d ^ "/dry-run" ^ String.concat extra ^ ".txt"
          val code = exec {cmd = [fromRoot "bin/rune-test", "run", "--set", set, "--dry-run"] @ extra, dir = SOME root,
                           stdin = "", stdout = out, stderr = out, timeout = 1800}
        in
          need (code = 0, "bin/rune-test run --dry-run ended " ^ int code ^ " (" ^ out ^ ")");
          List.mapPartial (fn l => if String.isPrefix "make " l andalso String.isSuffix stale l
                                   then SOME (String.substring (l, 5, size l - 5 - size stale)) else NONE)
                          (lines (read out))
        end
      val targets = dry []
      val make = case OS.Process.getEnv "MAKE" of SOME m => if m = "" then "make" else m | NONE => "make"
      val log = d ^ "/make.log"
    in
      if null targets then ()
      else
        (say ("guard: making " ^ int (length targets) ^ " targets the tests need (" ^ log ^ ")\n");
         ignore (exec {cmd = [make, "-k", "-j", int jobs] @ targets, dir = SOME root, stdin = "", stdout = log,
                       stderr = log, timeout = 4 * 3600}));
      case dry ["--no-build"] of
        [] => ()
      | left => raise Failed ("still missing or out of date after the make: " ^ String.concatWith " " left ^ " (" ^ log ^ ")")
    end

  (* ---- runs *)
  type event = {path : string, verdict : string, cpu : real}
  fun member (Json.Object fs, k) = (case List.find (fn (n, _) => n = k) fs of SOME (_, v) => SOME v | NONE => NONE)
    | member _ = NONE
  fun text v = case v of SOME (Json.String s) => s | _ => ""
  fun number v = case v of SOME (Json.Number s) => getOpt (Real.fromString s, 0.0) | _ => 0.0
  fun events dir : event list =
    List.concat
      (List.map (fn r =>
                   (* a test's events, not the run's (its first line, `run`) *)
                   List.mapPartial (fn l => (let val v = Json.parse l
                                             in case text (member (v, "path")) of
                                                  "" => NONE
                                                | path => SOME {path = path, verdict = text (member (v, "verdict")),
                                                                cpu = number (member (v, "user")) + number (member (v, "system"))}
                                             end handle _ => NONE))
                                   (lines (read (dir ^ "/" ^ r ^ "/events.jsonl"))))
                (entries dir))
  fun failing v = not (List.exists (fn x => x = v) ["PASS", "SKIP", "ACCEPTED", "FLAKY", "QUARANTINED", "PENDING"])
  fun cpuOf (ev : event list) = List.foldl (fn (e, s) => s + #cpu e) 0.0 ev

  (* the tests `paths` and those they wait for, run in the tree `t` as make
     check runs them (a history of their own, this tree's to start from),
     what they need made in this tree before (makeNeeds): their events *)
  fun runIn (t, label, paths, jobs) : event list =
    if null paths then []
    else
      let
        val d = !work ^ "/runs/" ^ label
        val () = (rmTree d; mkdirs d)
        val set = d ^ "/set.txt"
        val () = setFile (set, paths)
        val history = d ^ "/history.tsv"
        val () = write (history, read (fromRoot "build/test-history.tsv"))
        val log = d ^ "/runner.log"
        val code = Children.exec Subprocess.unlimited
                     (fn e => setEnv ("RUNE_TEST_ROOT", t) (unsetEnv ["RUNE_TEST_RUN", "RUNE_TEST_ACCEPT"] e))
                     {cmd = [t ^ "/bin/rune-test", "run", "--no-build", "--set", set, "-j", int jobs, "--out", d ^ "/r",
                             "--history", history],
                      dir = SOME t, stdin = "", stdout = log, stderr = log, timeout = 8 * 3600}
        val ev = events (d ^ "/r")
      in
        (* a run that fails tests ends 1; anything else is the runner's *)
        need ((code = 0 orelse code = 1) andalso not (null ev),
              "the runner in " ^ t ^ " ended " ^ int code ^ ": " ^ (case List.rev (lines (read log)) of l :: _ => l | [] => "")
              ^ " (" ^ log ^ ")");
        ev
      end

  (* ---- coverage *)
  val variants = [("runevm", "register"), ("runevm-stack", "stack"), ("runevm-gcbits", "gcbits"),
                  ("runevm-cards", "cards"), ("runevm-escape", "escape"), ("runevm-stack-escape", "stack-escape")]
  (* a VM's wrapper: a program's run on the gcov build, its counters under
     `gcov`; a compile (an argument that is bin/rune.rbc) on the pccov VM,
     its map in `pccov` (runevm's alone runs the compiler); anything else
     on the VM itself *)
  fun wrapper (vm, variant, gcov, pccov) path =
    let
      val strip = length (String.tokens (fn c => c = #"/") root)
      val compiles =
        if vm <> "runevm" then ""
        else "for a in \"$@\"; do [ \"$a\" -ef " ^ quote (root ^ "/bin/rune.rbc") ^ " ] && RUNE_PCCOV=" ^ quote pccov
             ^ " exec " ^ quote (vms ^ "/pccov/runevm") ^ " \"$@\"; done\n"
    in
      script (path, String.concat
        ["# the coverage guard's ", vm, " (tests/runner/guard.sml)\n",
         "case \" $* \" in\n",
         "*\" --checked \"*|*\" --restore \"*) GCOV_PREFIX=", quote gcov, " GCOV_PREFIX_STRIP=", int strip,
         " exec ", quote (vms ^ "/" ^ variant ^ "/runevm"), " \"$@\" ;;\n",
         "esac\n",
         compiles,
         "exec ", quote (root ^ "/bin/" ^ vm), " \"$@\"\n"])
    end

  (* every file under `dir` whose name ends with `suffix` *)
  fun filesUnder (dir, suffix) =
    List.concat (List.map (fn e => let val p = dir ^ "/" ^ e
                                   in if isDir p then filesUnder (p, suffix)
                                      else if String.isSuffix suffix e then [p] else [] end)
                          (entries dir))

  (* the runtime's lines and branch arcs (FILE:LINE, FILE:LINE:K) that the
     counters under `gcov` reached, and all those of the objects that ran,
     by gcov's JSON for each object of each VM *)
  fun runtimeCover gcov =
    let
      val rel = String.extract (vms, size root + 1, NONE)
      fun add (s, x) = x :: s
      fun object (gcda, (lines', arcs, allLines, allArcs)) =
        let
          val gcno = String.substring (gcda, 0, size gcda - 5) ^ ".gcno"
          val () = copyTo (root ^ "/" ^ String.extract (gcno, size gcov + 1, NONE)) gcno
          val out = gcda ^ ".json"
          val _ = exec {cmd = ["gcov", "--json-format", "--stdout", "--branch-probabilities", "--object-directory", OS.Path.dir gcda, gcda],
                        dir = SOME root, stdin = "", stdout = out, stderr = "", timeout = 600}
          fun file (f, acc) =
            let
              val name = text (member (f, "file"))
              val name = case CompilerMutants.places (name, "runtime/") of i :: _ => String.extract (name, i, NONE) | [] => ""
              fun line (l, (ls, bs, al, ab)) =
                let
                  val n = int (getOpt (Option.mapPartial Json.toInt (member (l, "line_number")), 0))
                  val key = name ^ ":" ^ n
                  val count = getOpt (Option.mapPartial Json.toInt (member (l, "count")), 0)
                  val branches = case member (l, "branches") of SOME (Json.Array bs) => bs | _ => []
                  val (bs, ab, _) =
                    List.foldl (fn (b, (bs, ab, k)) =>
                                  let val arc = key ^ ":" ^ int k
                                      val taken = getOpt (Option.mapPartial Json.toInt (member (b, "count")), 0) > 0
                                  in (if taken then add (bs, arc) else bs, add (ab, arc), k + 1) end)
                               (bs, ab, 0) branches
                in (if count > 0 then add (ls, key) else ls, bs, add (al, key), ab) end
            in
              (* the runtime's own files, not the system's or GMP's *)
              case (name, member (f, "lines")) of ("", _) => acc | (_, SOME (Json.Array ls)) => List.foldl line acc ls | _ => acc
            end
          fun doc (l, acc) =
            case (SOME (Json.parse l) handle _ => NONE) of
              SOME d => (case member (d, "files") of SOME (Json.Array fs) => List.foldl file acc fs | _ => acc)
            | NONE => acc
        in List.foldl doc (lines', arcs, allLines, allArcs) (lines (read out)) end
      val gcdas = List.concat (List.map (fn (_, v) => filesUnder (gcov ^ "/" ^ rel ^ "/" ^ v ^ "/obj", ".gcda")) variants)
      val (ls, bs, al, ab) = List.foldl object ([], [], [], []) gcdas
    in (StringSet.fromList ls, StringSet.fromList bs, StringSet.fromList al, StringSet.fromList ab) end

  (* the compiler's positions (FILE:LINE:COL of bin/rune.rbc's line table)
     whose instructions ran, by the pccov VM's map and positions in `dir`,
     and all of them *)
  fun compilerCover dir =
    let
      val entries' =
        Vector.fromList
          (List.mapPartial (fn l => case fields l of
                                      [pc, f, ln, col] => Option.map (fn p => (p, f ^ ":" ^ ln ^ ":" ^ col)) (Int.fromString pc)
                                    | _ => NONE)
                           (lines (read (dir ^ "/positions"))))
      val ran = (let val s = BinIO.openIn (dir ^ "/map") in BinIO.inputAll s before BinIO.closeIn s end)
                handle IO.Io _ => Word8Vector.fromList []
      val n = Vector.length entries'
      fun endOf i = let val pc = #1 (Vector.sub (entries', i))
                        fun go j = if j >= n then Word8Vector.length ran
                                   else if #1 (Vector.sub (entries', j)) > pc then #1 (Vector.sub (entries', j)) else go (j + 1)
                    in go (i + 1) end
      fun any (a, b) = a < b andalso a < Word8Vector.length ran andalso (Word8Vector.sub (ran, a) <> 0w0 orelse any (a + 1, b))
      fun go (i, reached, all) =
        if i >= n then (reached, all)
        else let val (pc, key) = Vector.sub (entries', i)
             in go (i + 1, if any (pc, endOf i) then key :: reached else reached, key :: all) end
      val (reached, all) = go (0, [], [])
    in (StringSet.fromList reached, StringSet.fromList all) end

  fun needVms () =
    (List.app (fn (vm, v) => need (not (exists (fromRoot ("bin/" ^ vm))) orelse exists (vms ^ "/" ^ v ^ "/runevm"),
                                   "no build/guard/" ^ v ^ "/runevm: make guard-vms")) variants;
     need (exists (vms ^ "/pccov/runevm"), "no build/guard/pccov/runevm: make guard-vms"))

  (* the runtime's lines and arcs and the compiler's positions that the
     tests `tests` reach, run in a tree of their own whose VMs count them
     (WORK/cov/NAME), and all of those in what ran *)
  fun measure (g : opts, name, tests) =
    let
      val d = !work ^ "/cov/" ^ name
      val () = (rmTree d; mkdirs (d ^ "/gcov"); mkdirs (d ^ "/pccov"))
      val own = List.mapPartial (fn (vm, v) => if exists (fromRoot ("bin/" ^ vm))
                                               then SOME (vm, wrapper (vm, v, d ^ "/gcov", d ^ "/pccov")) else NONE) variants
      val start = Time.now ()
      val ev = runIn (tree ("cov-" ^ name, own), "cov-" ^ name, tests, #jobs g)
      val bad = List.filter (fn e => failing (#verdict e)) ev
      val () = say ("guard coverage: the " ^ name ^ ": " ^ int (length ev) ^ " tests, " ^ Real.fmt (StringCvt.FIX (SOME 0)) (cpuOf ev)
                    ^ " s of CPU, " ^ LargeInt.toString (Time.toSeconds (Time.- (Time.now (), start))) ^ " s; "
                    ^ int (length bad) ^ " did not pass"
                    ^ String.concat (List.map (fn e => " " ^ #path e) (List.take (bad, Int.min (8, length bad)))) ^ "\n")
    in
      if null tests then {lines = StringSet.empty, arcs = StringSet.empty, positions = StringSet.empty,
                          all = (StringSet.empty, StringSet.empty, StringSet.empty)}
      else
        let
          val (ls, bs, al, ab) = runtimeCover (d ^ "/gcov")
          val (ps, ap) = compilerCover (d ^ "/pccov")
        in {lines = ls, arcs = bs, positions = ps, all = (al, ab, ap)} end
    end

  (* what the milestone set and the campaign's tests of check reached, as
     coverage last wrote it (OUT/reached.txt: a kind and an item a line),
     for coverage-nightly *)
  fun reachedFile (g : opts) = #out g ^ "/reached.txt"
  fun readReached file =
    if not (exists file) then NONE
    else
      let
        val rs = rows file
        fun ofKind k = StringSet.fromList (List.mapPartial (fn r => case r of [k', x] => if k' = k then SOME x else NONE | _ => NONE) rs)
      in SOME (ofKind "line", ofKind "arc", ofKind "position") end
  fun items (kind, s) = List.map (fn x => kind ^ "\t" ^ x ^ "\n") (StringSet.toList s)

  fun coverage (g : opts) =
    let
      val () = needVms ()
      val m = List.filter coverageFamily (resolve (#milestone g))
      val inM = StringSet.fromList m
      val (check, _) = campaignParts (#campaign g)
      val rest = List.filter (fn p => not (StringSet.member (inM, p))) (List.filter coverageFamily check)
      val () = say ("guard coverage: " ^ int (length m) ^ " tests of the milestone set, " ^ int (length rest)
                    ^ " more of the campaign level's tests of the tag check\n")
      val () = makeNeeds ("cov", m @ rest, #jobs g)
      val mi = measure (g, "milestone", m)
      val re = measure (g, "rest", rest)
      val u = StringSet.union
      val cl = u (#lines mi, #lines re) and cb = u (#arcs mi, #arcs re) and cp = u (#positions mi, #positions re)
      val (al, ab, ap) = #all re
      val (al', ab', ap') = #all mi
      fun row (name, a, b, all) = ["coverage", name, int (StringSet.numItems a), int (StringSet.numItems b), int (StringSet.numItems all)]
      val () = table (#out g ^ "/coverage.tsv", ["kind", "name", "milestone", "campaign", "of"],
                      [row ("runtime-lines", #lines mi, cl, u (al, al')), row ("runtime-branches", #arcs mi, cb, u (ab, ab')),
                       row ("compiler-positions", #positions mi, cp, u (ap, ap'))])
      fun unreached (kind, a, b) = items (kind, StringSet.difference (b, a))
    in
      write (#out g ^ "/unreached.txt",
             "# what the campaign level's tests of the tag check reach and the milestone set does not\n"
             ^ String.concat (unreached ("line", #lines mi, cl) @ unreached ("arc", #arcs mi, cb)
                              @ unreached ("position", #positions mi, cp)));
      write (reachedFile g,
             "# what the milestone set and the campaign level's tests of the tag check reach (guard coverage-nightly's)\n"
             ^ String.concat (items ("line", cl) @ items ("arc", cb) @ items ("position", cp)));
      say ("guard coverage: the runtime's lines " ^ int (StringSet.numItems (#lines mi)) ^ " of the campaign's "
           ^ int (StringSet.numItems cl) ^ ", branch arcs " ^ int (StringSet.numItems (#arcs mi)) ^ " of "
           ^ int (StringSet.numItems cb) ^ ", the compiler's positions " ^ int (StringSet.numItems (#positions mi)) ^ " of "
           ^ int (StringSet.numItems cp) ^ " (" ^ #out g ^ "/coverage.tsv)\n")
    end

  (* the weekly part's: the coverage of the campaign level's tests of the
     family not of the tag check, set against what coverage found its tests
     of check reach (OUT/reached.txt); without that file, what they reach
     is said and the figures are `-` *)
  fun coverageNightly (g : opts) =
    let
      val () = needVms ()
      val (check, others) = campaignParts (#campaign g)
      val inCheck = StringSet.fromList check
      val tests = List.filter (fn p => coverageFamily p andalso not (StringSet.member (inCheck, p))) others
      val () = say ("guard coverage-nightly: " ^ int (length tests) ^ " tests of the campaign level not of the tag check\n")
      val () = makeNeeds ("cov-nightly", tests, #jobs g)
      val ni = measure (g, "nightly", tests)
      val reached = readReached (reachedFile g)
      val measures = [("runtime-lines", "line", #lines ni), ("runtime-branches", "arc", #arcs ni),
                      ("compiler-positions", "position", #positions ni)]
      fun ofCheck kind =
        case reached of
          NONE => NONE
        | SOME (l, a, p) => SOME (case kind of "line" => l | "arc" => a | _ => p)
      fun row (name, kind, n) =
        case ofCheck kind of
          SOME c => ["nightly", name, "-", int (StringSet.numItems (StringSet.difference (n, c))),
                     int (StringSet.numItems (StringSet.union (c, n)))]
        | NONE => ["nightly", name, "-", "-", "-"]
      val rs = List.map row measures
    in
      table (#out g ^ "/coverage-nightly.tsv", ["kind", "name", "milestone", "campaign", "of"], rs);
      write (#out g ^ "/nightly-only.txt",
             "# what the campaign level's tests not of the tag check reach and its tests of check do not\n"
             ^ String.concat (List.concat (List.map (fn (_, kind, n) =>
                                                       case ofCheck kind of
                                                         SOME c => items (kind, StringSet.difference (n, c))
                                                       | NONE => []) measures)));
      case reached of
        NONE => say ("guard coverage-nightly: no " ^ reachedFile g ^ " (guard coverage writes it): they reach "
                     ^ String.concatWith ", " (List.map (fn (_, kind, n) => int (StringSet.numItems n) ^ " " ^ kind ^ "s") measures)
                     ^ ", not set against the tests of check\n")
      | SOME _ =>
          say ("guard coverage-nightly: beyond the campaign's tests of check, the runtime's lines " ^ col (List.nth (rs, 0), 3)
               ^ " of the campaign's " ^ col (List.nth (rs, 0), 4) ^ ", branch arcs " ^ col (List.nth (rs, 1), 3) ^ " of "
               ^ col (List.nth (rs, 1), 4) ^ ", the compiler's positions " ^ col (List.nth (rs, 2), 3) ^ " of "
               ^ col (List.nth (rs, 2), 4) ^ " (" ^ #out g ^ "/coverage-nightly.tsv)\n")
    end

  (* ---- compilers with a fault: the mutants and the faults' patches *)
  fun planSources () =
    let
      val () = mkdirs (!work)
      val out = !work ^ "/plan-files-" ^ pid ^ ".txt"
      val code = exec {cmd = ["sh", "scripts/plan-files.sh", "rune.plan"], dir = SOME root, stdin = "", stdout = out,
                       stderr = "", timeout = 60}
    in need (code = 0, "scripts/plan-files.sh failed"); String.tokens Char.isSpace (read out) end

  (* the compiler with `edits`, built as compiler-mutants/built-ID builds
     it, in a tree of its own: the tree, or NONE and why *)
  fun withCompiler (id, edits) : string option * string =
    let
      val d = !work ^ "/compilers/" ^ id
      val (rbc, said) = CompilerMutants.buildFrom {id = id, edits = edits, srcs = planSources (), dir = d, out = "rune.rbc"}
                        handle CompilerMutants.Failed why => (NONE, why)
    in
      case rbc of
        NONE => (NONE, said)
      | SOME rbc => (SOME (tree (id, [("rune.rbc", copyTo rbc)])), said)
    end

  (* an order of `xs` of its own for each `seed` (FNV-1a of the seed and the
     path, as HsLang's sample) *)
  fun shuffle (seed, xs) =
    let
      fun h s = CharVector.foldl (fn (c, h) => Word32.* (Word32.xorb (h, Word32.fromInt (ord c)), 0w16777619)) 0w2166136261 s
      val keyed = List.map (fn x => StringCvt.padLeft #"0" 8 (Word32.toString (h (seed ^ "/" ^ x))) ^ " " ^ x) xs
    in List.map (fn k => String.extract (k, 9, NONE)) (sort keyed) end

  val stages =
    [("compiles", under ["compile/", "errors/", "lang/typecheck/"]),
     ("default way", under ["lang/register/"]),
     ("other ways", fn p => family p andalso String.isPrefix "lang/" p andalso not (under ["lang/register/", "lang/typecheck/"] p)),
     ("differential checks", differential)]
  fun stageOf p = case List.find (fn (_, f) => f p) stages of SOME (s, _) => s | NONE => "own tests"

  (* the first test of `tests` that fails in the tree `t` and passes in the
     good tree `good`: `first` (a run of its own), then each stage in
     batches; and the CPU it took *)
  fun search {t, good, label, seed, first, tests, jobs} : (string * string) option * real =
    let
      val inSet = StringSet.fromList tests
      val spent = ref 0.0
      val badAnyway = ref (StringSet.fromList [])
      fun try batch =
        let
          val ev = runIn (t, label, batch, jobs)
          val () = spent := !spent + cpuOf ev
          val failed = List.mapPartial (fn {path, verdict, ...} =>
                                          if failing verdict andalso StringSet.member (inSet, path)
                                             andalso not (StringSet.member (!badAnyway, path)) then SOME path else NONE) ev
        in
          if null failed then NONE
          else
            let
              val gev = runIn (good, label ^ "-good", failed, jobs)
              val () = spent := !spent + cpuOf gev
              val bad = List.mapPartial (fn {path, verdict, ...} => if failing verdict then SOME path else NONE) gev
              val () = badAnyway := StringSet.union (!badAnyway, StringSet.fromList bad)
            in List.find (fn p => not (StringSet.member (!badAnyway, p))) failed end
        end
      fun batches (_, []) = NONE
        | batches (size, xs) =
            let val n = Int.min (size, length xs)
            in case try (List.take (xs, n)) of
                 SOME p => SOME p
               | NONE => batches (Int.min (2 * size, 256), List.drop (xs, n))
            end
      fun stagesFrom [] = NONE
        | stagesFrom ((name, f) :: more) =
            case batches (16, shuffle (seed ^ "/" ^ name, List.filter (fn p => f p andalso not (List.exists (fn x => x = p) first)) tests)) of
              SOME p => SOME (stageOf p, p)
            | NONE => stagesFrom more
      val firsts = List.filter (fn p => StringSet.member (inSet, p)) first
      val found = case (if null firsts then NONE else try firsts) of
                    SOME p => SOME (stageOf p, p)
                  | NONE => stagesFrom stages
    in (found, !spent) end

  fun baseline file = if exists file then rows file else []
  fun baselineOf (rs, kind, name) =
    List.find (fn r => case r of k :: n :: _ => k = kind andalso n = name | _ => false) rs

  (* the tests the level milestone names as a mutant's catcher
     (tests/runner/levels.tsv, `catch PATH CPU IDS`), tried first after the
     baseline's *)
  fun catchers id =
    List.mapPartial (fn r => case r of
                               "catch" :: path :: _ :: ids :: _ =>
                                 if List.exists (fn x => x = id) (String.tokens (fn c => c = #",") ids) then SOME path else NONE
                             | _ => NONE)
                    (rows (fromRoot "tests/runner/levels.tsv"))

  fun mutants (g : opts) =
    let
      val base = baseline (#baseline g)
      val all = CompilerMutantList.mutants
      (* those the campaign level kills, by the baseline *)
      fun killed (m : CompilerMutantList.mutant) =
        case baselineOf (base, "mutant", #id m) of SOME r => col (r, 3) = "1" | NONE => true
      val ids =
        case option ("--ids", "") (#args g) of
          "" => List.map #id (if flag "--all" (#args g) then all else List.filter killed all)
        | s => String.tokens (fn c => c = #",") s
      val tests = List.filter (fn p => family p orelse differential p) (resolve (#milestone g))
      val () = say ("guard mutants: " ^ int (length ids) ^ " mutants through " ^ int (length tests) ^ " tests of the milestone set\n")
      val () = makeNeeds ("mutants", tests, #jobs g)
      val good = tree ("good-mutants", [])
      val out = #out g ^ "/mutants.tsv"
      fun one (id, acc) =
        let
          val start = Time.now ()
          val m = case List.find (fn (m : CompilerMutantList.mutant) => #id m = id) all of
                    SOME m => m
                  | NONE => raise Failed ("no mutant " ^ id)
          val campaign = case baselineOf (base, "mutant", id) of SOME r => col (r, 3) | NONE => "-"
          val hint = (case baselineOf (base, "mutant", id) of SOME r => List.filter (fn x => x <> "" andalso x <> "-") [col (r, 5)] | NONE => [])
                     @ catchers id
          val row =
            case withCompiler (id, #edits m) of
              (NONE, why) => (say ("guard mutants: " ^ id ^ " does not build: " ^ why ^ "\n");
                              ["mutant", id, "-", campaign, "0", "-", "stillborn", "0"])
            | (SOME t, _) =>
                let
                  val (found, cpu) = search {t = t, good = good, label = "mutant-" ^ id, seed = id, first = hint, tests = tests, jobs = #jobs g}
                  val secs = LargeInt.toString (Time.toSeconds (Time.- (Time.now (), start)))
                  val cpuText = Real.fmt (StringCvt.FIX (SOME 0)) cpu
                in
                  say ("guard mutants: " ^ id ^ (case found of SOME (s, p) => " killed in the " ^ s ^ " by " ^ p | NONE => " not killed")
                       ^ " (" ^ cpuText ^ " s of CPU, " ^ secs ^ " s)\n");
                  rmTree t; rmTree (!work ^ "/compilers/" ^ id);
                  ["mutant", id, if isSome found then "1" else "0", campaign, "0",
                   case found of SOME (_, p) => p | NONE => "-", case found of SOME (s, _) => s | NONE => "-", cpuText]
                end
          val acc = acc @ [row]
        in table (out, ["kind", "name", "milestone", "campaign", "tolerance", "by", "stage", "cpu"], acc); acc end
      val rs = List.foldl one [] ids
    in
      say ("guard mutants: the milestone set kills " ^ int (length (List.filter (fn r => col (r, 2) = "1") rs)) ^ " of "
           ^ int (length rs) ^ " (" ^ out ^ ")\n")
    end

  (* ---- the catalogue of faults *)
  type fault = {id : string, tests : string list, patch : string}
  fun faultList () : fault list =
    List.mapPartial (fn r => case r of
                               id :: _ :: _ :: tests :: patch :: _ =>
                                 if id = "id" then NONE
                                 else SOME {id = id, tests = List.filter (fn t => t <> "-") (String.tokens (fn c => c = #";") tests),
                                            patch = patch}
                             | _ => NONE)
                    (rows (fromRoot "tests/guard/faults.tsv"))

  (* a patch's edits: each file it changes, whole, before and after *)
  fun patchEdits (id, patch) : CompilerMutantList.edit list =
    let
      val d = !work ^ "/patched/" ^ id
      val () = (rmTree d; mkdirs d)
      val files = List.mapPartial (fn l => if String.isPrefix "+++ b/" l then SOME (String.extract (l, 6, NONE)) else NONE)
                                  (lines (read patch))
      val () = List.app (fn f => (mkdirs (OS.Path.dir (d ^ "/" ^ f)); copyTo (fromRoot f) (d ^ "/" ^ f))) files
      val code = exec {cmd = ["patch", "-p1", "--quiet", "-d", d, "-i", patch], dir = SOME root, stdin = "",
                       stdout = d ^ ".out", stderr = d ^ ".out", timeout = 60}
      val () = need (code = 0, id ^ ": the patch does not apply: " ^ firstNonEmpty (d ^ ".out"))
    in List.map (fn f => {file = f, old = read (fromRoot f), new = read (d ^ "/" ^ f)}) files end

  fun faults (g : opts) =
    let
      val m = StringSet.fromList (resolve (#milestone g))
      (* the campaign's tests of check, against which the milestone is
         held, and its others, of the tag nightly alone *)
      val (check, others) = campaignParts (#campaign g)
      val c = StringSet.fromList check
      val n = StringSet.fromList others
      val replay = flag "--replay" (#args g)
      val base = baseline (#baseline g)
      val tests = List.filter (fn p => family p orelse differential p) (StringSet.toList m)
      val fs = faultList ()
      (* a replayed fault's own tests of the milestone set run too *)
      val own = List.concat (List.map (fn (f : fault) => if #patch f = "-" then []
                                                          else List.filter (fn p => StringSet.member (m, p)) (#tests f)) fs)
      val () = if replay then makeNeeds ("faults", tests @ own, #jobs g) else ()
      val good = if replay then SOME (tree ("good-faults", [])) else NONE
      fun held (s, f : fault) = List.find (fn p => StringSet.member (s, p)) (#tests f)
      fun counted (f : fault) =
        ["fault", #id f, if isSome (held (m, f)) then "1" else "0", if isSome (held (c, f)) then "1" else "0", "0",
         getOpt (held (m, f), "-")]
      fun replayed (f : fault) =
        if #patch f = "-" then []
        else
          let
            val campaign = case baselineOf (base, "replay", #id f) of SOME r => col (r, 3) | NONE => "-"
            val hint = case baselineOf (base, "replay", #id f) of SOME r => [col (r, 5)] | NONE => []
            val first = List.filter (fn x => x <> "" andalso x <> "-") hint @ List.filter (fn p => StringSet.member (m, p)) (#tests f)
          in
            case withCompiler ("fault-" ^ #id f, patchEdits (#id f, fromRoot ("tests/guard/" ^ #patch f))) of
              (NONE, why) => (say ("guard faults: " ^ #id f ^ " does not build: " ^ why ^ "\n");
                              [["replay", #id f, "-", campaign, "0", "stillborn"]])
            | (SOME t, _) =>
                let
                  val (found, cpu) = search {t = t, good = valOf good, label = "fault-" ^ #id f, seed = #id f, first = first,
                                             tests = tests @ List.filter (fn p => StringSet.member (m, p)) (#tests f), jobs = #jobs g}
                in
                  say ("guard faults: " ^ #id f ^ " replayed: " ^ (case found of SOME (s, p) => "caught in the " ^ s ^ " by " ^ p | NONE => "missed")
                       ^ " (" ^ Real.fmt (StringCvt.FIX (SOME 0)) cpu ^ " s of CPU)\n");
                  rmTree t; rmTree (!work ^ "/compilers/fault-" ^ #id f);
                  [["replay", #id f, if isSome found then "1" else "0", campaign, "0", case found of SOME (_, p) => p | NONE => "-"]]
                end
          end
      val rs = List.map counted fs @ (if replay then List.concat (List.map replayed fs) else [])
      val count = List.filter (fn r => col (r, 0) = "fault") rs
    in
      table (#out g ^ "/faults.tsv", ["kind", "name", "milestone", "campaign", "tolerance", "by"], rs);
      List.app (fn r => if col (r, 2) = "0" andalso col (r, 3) = "1"
                        then say ("guard faults: the milestone set misses " ^ col (r, 1)
                                  ^ ", which the campaign level's tests of the tag check catch\n") else ()) count;
      (case List.filter (fn f => not (isSome (held (c, f))) andalso isSome (held (n, f))) fs of
         [] => ()
       | alone => say ("guard faults: the campaign level's tests not of the tag check alone catch "
                       ^ String.concatWith " " (List.map #id alone) ^ " (not held against the milestone set)\n"));
      say ("guard faults: the milestone set catches " ^ int (length (List.filter (fn r => col (r, 2) = "1") count)) ^ " of "
           ^ int (length count) ^ ", the campaign level's tests of the tag check "
           ^ int (length (List.filter (fn r => col (r, 3) = "1") count)) ^ " (" ^ #out g ^ "/faults.tsv)\n")
    end

  (* ---- the baseline *)
  fun measured out =
    List.concat (List.map (fn t => List.filter (fn r => length r >= 4 andalso col (r, 0) <> "kind") (rows (out ^ "/" ^ t)))
                          ["coverage.tsv", "coverage-nightly.tsv", "mutants.tsv", "faults.tsv"])
  fun toInt s = Int.fromString s
  fun check (g : opts) =
    let
      val base = baseline (#baseline g)
      val now = measured (#out g)
      val () = need (not (null now), "nothing measured in " ^ #out g)
    in
      if flag "--write" (#args g) then
        let
          val header = List.filter (fn l => String.isPrefix "#" l) (lines (read (#baseline g)))
          fun keep r = case baselineOf (base, col (r, 0), col (r, 1)) of SOME b => col (b, 4) | NONE => "0"
          val rs = List.map (fn r => [col (r, 0), col (r, 1), col (r, 2), col (r, 3),
                                      case col (r, 0) of "coverage" => keep r | "nightly" => "-" | _ => "0",
                                      case col (r, 0) of
                                        "coverage" => "of " ^ col (r, 4)
                                      | "nightly" => "of the campaign's " ^ col (r, 4)
                                      | _ => col (r, 5)]) now
          val kept = List.filter (fn b => not (List.exists (fn r => col (r, 0) = col (b, 0) andalso col (r, 1) = col (b, 1)) now)) base
          val all = List.filter (fn b => col (b, 0) <> "kind") kept @ rs
        in
          write (#baseline g, String.concat (List.map (fn l => l ^ "\n") header)
                              ^ String.concat (List.map (fn r => String.concatWith "\t" r ^ "\n")
                                                        (["kind", "name", "milestone", "campaign", "tolerance", "by"] :: all)));
          say ("guard check: wrote " ^ int (length rs) ^ " figures into " ^ #baseline g ^ "\n")
        end
      else
        let
          fun judge (r, (n, bad)) =
            case baselineOf (base, col (r, 0), col (r, 1)) of
              NONE => (say ("guard check: " ^ col (r, 0) ^ " " ^ col (r, 1) ^ " is not in the baseline\n"); (n, bad))
            | SOME b =>
              if col (r, 0) = "nightly" then
                (* a figure of the campaign alone: reported, not judged *)
                (say ("guard check: nightly " ^ col (r, 1) ^ ": " ^ col (r, 3) ^ " reached by the campaign's tests not of check alone, of its "
                      ^ col (r, 4) ^ "; the baseline " ^ col (b, 3) ^ ", " ^ col (b, 5) ^ " (reported, not judged)\n");
                 (n, bad))
              else if col (r, 0) = "coverage" andalso not (isSome (toInt (col (b, 3)))) then
                (say ("guard check: coverage " ^ col (r, 1) ^ ": the milestone set " ^ col (r, 2) ^ " of the campaign's " ^ col (r, 3)
                      ^ "; the baseline " ^ col (b, 2) ^ ", its campaign's to be measured: not judged\n");
                 (n, bad))
              else
                case (toInt (col (r, 2)), toInt (col (r, 3)), toInt (col (b, 2)), toInt (col (b, 3)), toInt (col (b, 4))) of
                  (SOME m, c, SOME bm, bc, tol) =>
                    let
                      val tol = getOpt (tol, 0)
                      val drop =
                        if col (r, 0) = "coverage" then
                          (* what the campaign reaches and the milestone not *)
                          (case (c, bc) of
                             (SOME c, SOME bc) => if c - m > bc - bm + tol
                                                  then SOME (int (c - m) ^ " of the campaign's " ^ int c ^ " unreached, the baseline "
                                                             ^ int (bc - bm) ^ " (and " ^ int tol ^ ")")
                                                  else NONE
                           | _ => NONE)
                        else if m < bm - tol then SOME ("the milestone set " ^ int m ^ ", the baseline " ^ int bm)
                        else NONE
                    in
                      case drop of
                        SOME why => (say ("FAIL guard: " ^ col (r, 0) ^ " " ^ col (r, 1) ^ ": " ^ why ^ "\n"); (n + 1, bad + 1))
                      | NONE => (n + 1, bad)
                    end
                | _ => (say ("guard check: " ^ col (r, 0) ^ " " ^ col (r, 1) ^ " not measured (" ^ col (r, 2) ^ ")\n"); (n, bad))
          val (n, bad) = List.foldl judge (0, 0) now
        in
          say ("guard check: " ^ int n ^ " figures against " ^ #baseline g ^ ", " ^ int bad ^ " below it\n");
          if bad > 0 then OS.Process.exit OS.Process.failure else ()
        end
    end

  fun sets (g : opts) =
    let
      val m = resolve (#milestone g)
      val (check, others) = campaignParts (#campaign g)
      val inC = StringSet.fromList check
      fun part (name, ts) =
        say (name ^ ": " ^ int (length ts) ^ " tests, " ^ int (length (List.filter family ts)) ^ " of tests/lang's family ("
             ^ int (length (List.filter coverageFamily ts)) ^ " of coverage's), " ^ int (length (List.filter differential ts))
             ^ " differential checks\n")
    in
      part ("milestone " ^ #milestone g, m);
      part ("campaign " ^ #campaign g ^ ", its tests of the tag check", check);
      part ("campaign " ^ #campaign g ^ ", its others (coverage-nightly's)", others);
      say ("in the milestone set but not the campaign's tests of check: "
           ^ int (length (List.filter (fn p => not (StringSet.member (inC, p))) m)) ^ "\n")
    end

  fun guarded f () = f () handle Failed why => (say ("FAIL guard: " ^ why ^ "\n"); OS.Process.exit OS.Process.failure)
  fun command args =
    case args of
      "guard" :: "coverage" :: rest => SOME (guarded (fn () => coverage (opts rest)))
    | "guard" :: "coverage-nightly" :: rest => SOME (guarded (fn () => coverageNightly (opts rest)))
    | "guard" :: "mutants" :: rest => SOME (guarded (fn () => mutants (opts rest)))
    | "guard" :: "faults" :: rest => SOME (guarded (fn () => faults (opts rest)))
    | "guard" :: "check" :: rest => SOME (guarded (fn () => check (opts rest)))
    | "guard" :: "sets" :: rest => SOME (guarded (fn () => sets (opts rest)))
    | "guard" :: _ => SOME (fn () => (say "usage: bin/rune-test guard coverage|coverage-nightly|mutants|faults|check|sets [OPTIONS]\n";
                                      OS.Process.exit OS.Process.failure))
    | _ => NONE
end
