(* rhc's mutants (D55; the haskell98 roadmap's *rhc's mutants*;
   docs/testing.md, rhc's mutants): which job sees which bug seeded in rhc.
   CompilerMutants' machinery with rhc in Rune's place: a mutant
   (tests/runner/hsmutantlist.sml) is exact edits of rhc's sources, built by
   the good Rune as make builds bin/rhc.rbc, from rhc.build (`build` below;
   rhc never compiles itself, so there is no stage two), into an rhc of its
   own.

   Its corpus is rhc's suites, an even sample of the files of tests/hs/accept,
   errors and lang: what rhc says of each by the commands that show a stage
   (its tokens, its tree, its check), against what the good rhc says. The
   checks run with --share, against the library, and a store each side's
   own, which a one-line Main's check fills first (outputs): where that
   Main does not pass, the library does not compile under that rhc, and
   no file's check is run, nor its line made. Under the good rhc, the good
   side keeps no baseline, and its job is ERROR, as is a mutant judged
   against none; under a mutant, the corpus catches it, the tokens and
   trees alone compared (judge). An output that differs exercises the
   mutant. What must see it are the jobs
   it names, run as they are in a tree of the root's files in which bin/rhc is
   the mutant's (links but for bin/rhc, bin/rhc.rbc, bin/rhc.layer, an empty
   file, and tests/out, so that the mutant goes the whole way, the library's
   units made by it, not taken from the good rhc's snapshot), by a run that
   makes nothing (mutantTree, runJob): one of them failing
   is CAUGHT; none, UNCAUGHT, or UNEXERCISED where no output differs; a
   mutant that does not build is STILLBORN; one whose run made a target, or
   lacked one its tests need, or judged against no baseline, is ERROR,
   judged by no job; one that names no
   job, its note
   arguing that no program tells it from rhc (`equivalent: ...`), is
   EQUIVALENT once it builds. Each but CAUGHT fails its job,
   and a job named that does not run (no such job, or one held while its
   rows are Planned) fails it too: an UNCAUGHT mutant is a missing test or a
   redundant line of code, settled as one or the other.

   Jobs: prepare (each mutant's old text once in a file of rhc.plan) and
   built-ID (it builds), the first in make check, a canary that holds the
   mutants to the sources, and the rest with good, tree (the tree's own
   check, treeCheck), baseline (the corpus's, of a good side with no
   baseline: baselineCheck), ID and final in the tier
   test-rhc-mutants (make test-rhc-mutants, nightly). HS_MUTANTS=HL01,HP02 runs those alone.
   `bin/rune-test hs-mutant-tree ID` builds a mutant and its tree and says
   where, for any job to be run against it by hand. *)
structure HsMutants =
struct
  open Sh
  exception Failed of string
  fun need (ok, why) = if ok then () else raise Failed why
  type mutant = HsMutantList.mutant

  fun dirOf name = run ^ "/hs-mutants/" ^ name
  val vm = fromRoot "bin/runevm"
  val good = fromRoot "bin/rhc.rbc"
  fun selected () =
    case String.tokens (fn c => c = #",") (env ("HS_MUTANTS", "")) of
      [] => HsMutantList.mutants
    | ids => List.filter (fn (m : mutant) => List.exists (fn i => i = #id m) ids) HsMutantList.mutants
  fun named id = case List.find (fn (m : mutant) => #id m = id) HsMutantList.mutants of
                   SOME m => m
                 | NONE => raise Failed ("no mutant " ^ id)
  fun slug s = String.translate (fn #"/" => "_" | c => str c) s

  (* rhc's sources, in the order rhc.plan gives them *)
  fun sources tag =
    let
      val out = dirOf (tag ^ ".sources")
      val () = mkdirs (dirOf "")
      val code = Children.exec Subprocess.unlimited (fn e => e)
                   {cmd = ["sh", "scripts/plan-files.sh", "rhc.plan"], dir = SOME root, stdin = "", stdout = out,
                    stderr = out ^ ".err", timeout = 60}
    in
      need (code = 0, "scripts/plan-files.sh rhc.plan failed: " ^ firstNonEmpty (out ^ ".err"));
      String.tokens Char.isSpace (read out)
    end
  (* rhc with `edits`, built in the directory d, which the build empties
     first, into d/rhc.rbc: by the good Rune from rhc.build (`--build`), as
     make builds bin/rhc.rbc, so that the build file's annotations hold, which
     a list of rhc.plan's files does not carry (src/rhc/address.sml's
     allowAddress, docs/ffi/addresses.md, The interpreter's door). In d/tree,
     a tree of links to the root's files, each directory of a file edited a
     real one of links and the file a copy with its edits, each edit's old
     text there once; with no store (--no-cache), so that no entry is read
     or written. hs-standing's planted faults are built so too *)
  fun buildRhc {id, edits : CompilerMutantList.edit list, srcs, dir = d} : string option * string =
    let
      val () = (rmTree d; mkdirs d)
      val t = d ^ "/tree"
      val () = mkdirs t
      fun linkAll rel = List.app (fn e => Posix.FileSys.symlink {old = root ^ "/" ^ rel ^ e, new = t ^ "/" ^ rel ^ e})
                                 (entries (root ^ "/" ^ rel))
      val () = linkAll ""
      (* the directory of path rel, and each above it, made a real one of links *)
      fun shadow rel =
        List.foldl (fn (part, pre) =>
                      let val p = pre ^ part
                      in
                        if (OS.FileSys.isLink (t ^ "/" ^ p) handle OS.SysErr _ => false)
                        then (OS.FileSys.remove (t ^ "/" ^ p); OS.FileSys.mkDir (t ^ "/" ^ p); linkAll (p ^ "/"))
                        else ();
                        p ^ "/"
                      end)
                   "" (List.rev (tl (List.rev (String.fields (fn c => c = #"/") rel))))
      fun edit file ({old, new, ...} : CompilerMutantList.edit, text) =
        case CompilerMutants.places (text, old) of
          [i] => String.substring (text, 0, i) ^ new ^ String.extract (text, i + size old, NONE)
        | _ => raise Failed (id ^ ": its old text is not in " ^ file ^ " once")
      val files = List.foldl (fn ({file, ...} : CompilerMutantList.edit, fs) =>
                                if List.exists (fn f => f = file) fs then fs else fs @ [file]) [] edits
      fun apply file =
        let val text = List.foldl (edit file) (read (fromRoot file)) (List.filter (fn e => #file e = file) edits)
        in
          need (List.exists (fn s => s = file) srcs, id ^ ": " ^ file ^ " is no file of rhc.plan");
          ignore (shadow file);
          OS.FileSys.remove (t ^ "/" ^ file);
          write (t ^ "/" ^ file, text)
        end
      val () = List.app apply files
      val err = d ^ "/build.err"
      val code = CompilerMutants.execute (900, [CompilerMutants.vm, "--heap-size", "67108864", CompilerMutants.good,
                                                "--lib", t ^ "/lib", "--no-cache", "--build", t ^ "/rhc.build",
                                                "-o", d ^ "/rhc.rbc"], t, "", err, err)
    in
      if code = 0 then (SOME (d ^ "/rhc.rbc"), "built") else (NONE, "stillborn: " ^ CompilerMutants.errLine (read err))
    end
  (* a mutant built in a directory of its own, dirOf dir: ID's job builds in
     ID and built-ID's in built-ID, since the tier may run the two at once,
     and in one directory each removed the other's files
     (docs/bugreport/rune/hs-mutants-built-race) *)
  fun build (m : mutant, dir) = buildRhc {id = #id m, edits = #edits m, srcs = sources dir, dir = dirOf dir}

  (* ---- the corpus *)
  val sample = 160
  fun corpus () =
    let
      val files = List.concat (List.map (fn d => glob ("tests/hs/" ^ d, ".hs") @ glob ("tests/hs/" ^ d, ".lhs"))
                                        ["accept", "errors", "lang"])
    in CompilerMutants.evenSample (files, sample) end
  (* what an rhc says of the files of the corpus: lines FILE TAB COMMAND TAB
     its exit, its output's hash and its first line of error, for its
     tokens, its tree and its check; and, where the library does not
     compile under it, why (library).

     A check is a program's against the library (--share SHARE, the
     library's directory), with a store of the side's own, in its scratch,
     which a one-line Main's check fills first, so that the library is
     compiled once a side and not once a file: a mutant's rhc has the good
     rhc's Config, which keys a store, and so may not share the good rhc's.
     Where that Main does not pass, the library does not compile, and the
     files' checks are not run: their lines are none, never made up, and
     library says why *)
  type said = {lines : string list, library : string option}
  fun outputs (rbc, share, scratch, files) : said =
    let
      val () = (rmTree scratch; mkdirs scratch)
      val out = scratch ^ "/out"
      val err = scratch ^ "/err"
      val main = scratch ^ "/Main.hs"
      val () = write (main, "main :: IO ()\nmain = return ()\n")
      val check = ["--share", share, "--store", scratch ^ "/store", "--typecheck-only"]
      (* no --language: the runner's RHC_LANGUAGE (its wrapper's pin, the
         haskell2010 roadmap's D3) makes each side's every run Haskell 98's,
         the corpus's and the one-line Main's, whatever rhc's default *)
      fun execute (args, file) = CompilerMutants.execute (60, [vm, rbc] @ args @ [file], root, "", out, err)
      val library =
        case execute (check, main) of
          0 => NONE
        | code => SOME ("the check of a one-line Main exits " ^ Int.toString code ^ ": " ^ CompilerMutants.errLine (read err))
      val commands = [("tokens", ["--dump-tokens"]), ("tree", ["--dump-ast", "--no-spans"])]
                     @ (if isSome library then [] else [("check", check)])
      fun one file (k, args) =
        let val code = execute (args, file)
        in String.concatWith "\t" [file, k, Int.toString code, CompilerMutants.hash out, CompilerMutants.errLine (read err)] end
    in
      {lines = List.concat (List.map (fn f => List.map (one f) commands) files), library = library} before rmTree scratch
    end
  val share = "share/rhc"
  fun commandOf line = case String.fields (fn c => c = #"\t") line of _ :: k :: _ => k | _ => ""

  (* the good side, the baseline a mutant is judged against: the good
     rhc's lines (good.tsv), or, where the library does not compile under
     it, why there is none (good.error), each removing the other; at names
     a file of the directory *)
  datatype baseline = Lines of string list | NoBaseline of string
  fun keep (at, s : said) =
    (List.app (fn f => OS.FileSys.remove (at f) handle OS.SysErr _ => ()) ["good.tsv", "good.error"];
     case #library s of
       SOME why => write (at "good.error", why ^ "\n")
     | NONE => write (at "good.tsv", String.concat (List.map (fn l => l ^ "\n") (#lines s))))
  fun baseline at =
    if exists (at "good.error") then NoBaseline ("the library does not compile under the good rhc: " ^ firstNonEmpty (at "good.error"))
    else if exists (at "good.tsv") then Lines (lines (read (at "good.tsv")))
    else NoBaseline "hs-mutants/good has not run"
  (* what the good job says of its side: an ERROR line where it keeps no
     baseline, which its judge (goodJudge) makes its verdict *)
  fun goodSays (s : said, files) =
    case #library s of
      SOME why => "ERROR hs-mutants: the library does not compile under the good rhc, so the corpus has no baseline: " ^ why ^ "\n"
    | NONE => "PASS hs-mutants: the good rhc on " ^ Int.toString files ^ " files\n"
  fun goodJudge (r : Supervisor.result, files as {stdout, ...}) =
    case (#outcome r, List.find (String.isPrefix "ERROR ") (lines (read stdout))) of
      (Supervisor.Exited 0, SOME l) => SOME ("ERROR", l)
    | _ => failLines (r, files)

  (* ---- a tree in which bin/rhc is the mutant's *)
  (* Its runs make nothing (runJob): a make in a tree of links writes
     through them, the root's Config among them, and remakes bin/rhc.rbc
     from the sources unedited, so that the jobs would judge the good rhc.
     So the tree is as up to date as the root: bin/rhc.rbc the mutant's,
     then bin/rhc.layer an empty file, which bin/rhc's test of a directory
     passes over (the mutant makes the library's units itself, not taken
     from the good rhc's snapshot), then bin/rhc a copy of the root's, each
     newer than what make makes it from. (The runner's jobs run rhc with
     no store, bin/rune-test's RHC_STORE, so none keeps units beside a
     program of the root's.) *)
  fun mutantTree (d, rbc) =
    let
      val t = d ^ "/tree"
      val () = (rmTree t; mkdirs (t ^ "/bin"); mkdirs (t ^ "/tests/out"))
      fun link (dir, except) =
        List.app (fn e => if List.exists (fn x => x = e) except then ()
                          else Posix.FileSys.symlink {old = root ^ "/" ^ dir ^ e, new = t ^ "/" ^ dir ^ e})
                 (entries (root ^ "/" ^ dir))
      val () = (link ("", ["bin", "tests"]); link ("bin/", ["rhc.rbc", "rhc.layer", "rhc"]); link ("tests/", ["out"]))
      fun copy (from, to) =
        need (exec {cmd = ["cp", from, to], dir = NONE, stdin = "", stdout = "", stderr = "", timeout = 60} = 0,
              "cannot copy " ^ from)
    in
      copy (rbc, t ^ "/bin/rhc.rbc");
      write (t ^ "/bin/rhc.layer", "");
      copy (fromRoot "bin/rhc", t ^ "/bin/rhc");
      t
    end

  (* a job run in the tree as make check runs it, but making nothing
     (--no-build, and RUNE_TEST_NO_BUILD for the runs of its tests), its
     history the tree's: its verdict there, or "none" where the run has no
     such job; and the first line where the run says it made targets, or
     that targets its tests need are missing or out of date, which is no
     verdict on the mutant *)
  type ran = {verdict : string, make : string option, out : string}
  fun runJob (t, job) : ran =
    let
      val out = t ^ "/../job-" ^ slug job
      val _ = Children.exec (CompilerMutants.limits 1800)
                (fn e => setEnv ("RUNE_TEST_ROOT", t) (setEnv ("RUNE_TEST_NO_BUILD", t)
                           (unsetEnv ["RUNE_TEST_RUN", "RUNE_TEST_ACCEPT", "HS_MUTANTS"] e)))
                {cmd = [t ^ "/bin/rune-test", "run", "--no-build", "--history", t ^ "/tests/out/history.tsv", job],
                 dir = SOME t, stdin = "", stdout = out, stderr = out, timeout = 1800}
      val said = read out
      val make = List.find (fn l => String.isPrefix "rune-test: making" l
                                    orelse (String.isPrefix "rune-test: " l andalso String.isSubstring "missing or out of date" l))
                           (lines said)
      val events =
        case CompilerMutants.places (said, "events in ") of
          i :: _ => SOME (hd (String.tokens (fn c => c = #";" orelse c = #"," orelse Char.isSpace c) (String.extract (said, i + 10, NONE))))
        | [] => NONE
      val key = "\"path\":\"" ^ job ^ "\""
      val verdict =
        case events of
          NONE => "none"
        | SOME e =>
            case List.find (String.isSubstring key) (lines (read (if OS.Path.isAbsolute e then e else t ^ "/" ^ e))) of
              NONE => "none"
            | SOME l => List.foldl (fn (v, acc) => if String.isSubstring ("\"verdict\":\"" ^ v ^ "\"") l then v else acc)
                                   "?" ["PASS", "FAIL", "SKIP", "ERROR"]
    in
      {verdict = verdict, make = make, out = out}
    end

  (* the targets the jobs a mutant names need beside bin/rhc's, which the
     runs in its tree do not make (runJob), so that its own job needs them
     (Test.needs) and the run that holds it makes them in the root, which
     the tree's links reach: the round trips' bin/rune-hs-syntax
     (HsRoundtrip), which a parser mutant's jobs run *)
  fun targetsOf (m : mutant) =
    if List.exists (String.isPrefix "hs/roundtrip/") (#caughtBy m) then ["bin/rune-hs-syntax", "bin/runevm"] else []

  (* of the runs of a mutant's jobs, the first that made or lacked a target:
     why its verdict is ERROR, neither a catch nor a pass *)
  fun unmade (ran : (string * ran) list) =
    case List.find (fn (_, r : ran) => isSome (#make r)) ran of
      SOME (j, r) => SOME ("the run of " ^ j ^ " in its tree, which makes nothing, says \"" ^ valOf (#make r)
                           ^ "\" (" ^ #out r ^ ")")
    | NONE => NONE

  (* a mutant's verdict and the FAIL lines of its job, from the baseline,
     what the mutant says of the corpus (mine) and its jobs' runs: ERROR
     where the good side kept no baseline, whatever the mutant's side and
     its runs; ERROR where a run made or lacked a target; else CAUGHT by
     the first job that fails, or by the corpus where the library does not
     compile under the mutant (it does under the good rhc, which kept a
     baseline: the mutant's checks are not run, and only the tokens and
     trees are compared); else UNEXERCISED where no output differs, or
     UNCAUGHT. A job named that does not run is a FAIL line too *)
  fun judge (id, what, base, mine : said, ran : (string * ran) list) : {verdict : string, fails : string list} =
    case base of
      NoBaseline why => {verdict = "ERROR " ^ what ^ ": no baseline: " ^ why, fails = [id ^ ": no baseline: " ^ why]}
    | Lines goodLines =>
        let
          val theirs = if isSome (#library mine) then List.filter (fn l => commandOf l <> "check") goodLines else goodLines
          val () = need (length theirs = length (#lines mine), "the good rhc's outputs are not this corpus's: rerun hs-mutants/good")
          val differ = length (List.filter (fn (a, b) => a <> b) (ListPair.zip (theirs, #lines mine)))
          val files = length (List.filter (fn l => commandOf l = "tokens") (#lines mine))
          val exercised =
            Int.toString differ ^ " of " ^ Int.toString (length (#lines mine)) ^ " outputs differ"
            ^ (case #library mine of
                 SOME why => "; library does not compile under the mutant (the good rhc's does): " ^ Int.toString files
                             ^ (if files = 1 then " check" else " checks") ^ " not run (" ^ why ^ ")"
               | NONE => "")
          val verdicts = List.map (fn (j, r : ran) => (j, #verdict r)) ran
          val unrun = List.map (fn (j, v) => id ^ " names " ^ j ^ ", which "
                                             ^ (if v = "none" then "is no job" else "does not run (" ^ v ^ ")"))
                               (List.filter (fn (_, v) => v <> "PASS" andalso v <> "FAIL") verdicts)
        in
          case (unmade ran, List.find (fn (_, v) => v = "FAIL") verdicts, #library mine) of
            (SOME why, _, _) => {verdict = "ERROR " ^ what ^ ": " ^ why, fails = [id ^ ": " ^ why]}
          | (NONE, SOME (j, _), _) => {verdict = "CAUGHT " ^ what ^ " by " ^ j ^ "; " ^ exercised, fails = unrun}
          | (NONE, NONE, SOME _) => {verdict = "CAUGHT " ^ what ^ " by the corpus; " ^ exercised, fails = unrun}
          | (NONE, NONE, NONE) =>
              if differ = 0 then {verdict = "UNEXERCISED " ^ what ^ ": no output of the corpus differs",
                                  fails = unrun @ [id ^ " is unexercised"]}
              else {verdict = "UNCAUGHT " ^ what ^ "; " ^ exercised ^ ", and the jobs it names pass",
                    fails = unrun @ [id ^ " is uncaught"]}
        end

  (* ---- the jobs *)
  fun prepare () =
    let
      val srcs = sources "prepare"
      val ms = HsMutantList.mutants
    in
      List.app (fn (m : mutant) =>
                  (need (length (List.filter (fn (n : mutant) => #id n = #id m) ms) = 1, #id m ^ " is twice");
                   need (not (null (#caughtBy m)) orelse String.isPrefix "equivalent: " (#note m),
                         #id m ^ " names no job to catch it, and its note argues no equivalence");
                   List.app (fn {file, old, ...} =>
                               (need (List.exists (fn s => s = file) srcs, #id m ^ ": " ^ file ^ " is no file of rhc.plan");
                                need (length (CompilerMutants.places (read (fromRoot file), old)) = 1,
                                      #id m ^ ": its old text is not in " ^ file ^ " once")))
                            (#edits m)))
               ms;
      say ("PASS hs-mutants: prepared " ^ Int.toString (length ms) ^ " mutants\n")
    end

  fun builtJob id () =
    let val (rbc, status) = build (named id, "built-" ^ id)
    in
      rmTree (dirOf ("built-" ^ id));
      need (isSome rbc, id ^ " no longer compiles: " ^ status);
      say ("PASS hs-mutants: " ^ id ^ " builds\n")
    end

  fun goodJob () =
    let
      val () = need (exists good, "no bin/rhc.rbc")
      val files = corpus ()
      val s = outputs (good, share, dirOf "good-scratch", files)
    in
      keep (dirOf, s);
      say (goodSays (s, length files))
    end

  fun mutantJob id () =
    let
      val m = named id
      val d = dirOf id
      val (rbc, status) = build (m, id)
      fun verdict text = (mkdirs (dirOf "verdicts"); write (dirOf "verdicts/" ^ id, text ^ "\n"); say (text ^ "\n"))
      val what = id ^ " (" ^ #stage m ^ ": " ^ #note m ^ ")"
    in
      case rbc of
        NONE => (verdict ("STILLBORN " ^ what ^ ": " ^ status); raise Failed (id ^ " no longer compiles: " ^ status))
      | SOME rbc =>
          if null (#caughtBy m) then verdict ("EQUIVALENT " ^ what)
          else
          let
            val base = baseline dirOf
            (* against no baseline, nothing of the mutant's is run *)
            val (mine, ran) =
              case base of
                NoBaseline _ => ({lines = [], library = NONE}, [])
              | Lines _ =>
                  let
                    val mine = outputs (rbc, share, d ^ "/scratch", corpus ())
                    val t = mutantTree (d, rbc)
                    val ran = List.map (fn j => (j, runJob (t, j))) (#caughtBy m)
                  in
                    (* a tree whose run made or lacked a target is kept *)
                    if isSome (unmade ran) then () else rmTree t;
                    (mine, ran)
                  end
            val {verdict = v, fails} = judge (id, what, base, mine, ran)
          in
            verdict v;
            List.app (fn l => say ("FAIL hs-mutants: " ^ l ^ "\n")) fails
          end
    end

  fun final () =
    let
      val vs = List.map (fn (m : mutant) => firstNonEmpty (dirOf ("verdicts/" ^ #id m))) (selected ())
      val text = String.concat (List.map (fn v => (if v = "" then "no verdict" else v) ^ "\n") vs)
    in
      write (fromRoot "tests/out/hs-mutants.txt", text);
      say ("PASS hs-mutants: " ^ Int.toString (length (List.filter (String.isPrefix "CAUGHT") vs)) ^ " of "
           ^ Int.toString (length vs) ^ " caught (tests/out/hs-mutants.txt)\n")
    end

  (* the tree's own check, of the good rhc's tree: up to date, its run
     makes nothing and passes a job of the checker's on the rhc that runs
     without the snapshot; with bin/rhc.layer older than bin/rhc.rbc, the
     run says so, which is a mutant's ERROR; and neither run writes the
     root's Config, its bytes or its times *)
  val configs = ["build/config.sml", "lib/compiler/config.sml", "runtime/version.h", "src/rhc/config.sml"]
  fun stamp f = (read (fromRoot f), SOME (OS.FileSys.modTime (fromRoot f)) handle OS.SysErr _ => NONE)
  fun sameStamp ((a, s), (b, u)) =
    a = b andalso (case (s, u) of (SOME x, SOME y) => Time.compare (x, y) = EQUAL | (NONE, NONE) => true | _ => false)
  fun treeCheck () =
    let
      val job = "hs/hslint/dump/simple"
      val d = dirOf "tree"
      val () = (rmTree d; mkdirs d)
      val prior = List.map stamp configs
      val t = mutantTree (d, good)
      val () = need (not (isDir (t ^ "/bin/rhc.layer")), "the tree's bin/rhc.layer is a directory, the snapshot bin/rhc takes")
      val fresh = runJob (t, job)
      val () = case unmade [(job, fresh)] of SOME why => raise Failed ("the good rhc's tree, just made: " ^ why) | NONE => ()
      val () = need (#verdict fresh = "PASS", "in the good rhc's tree " ^ job ^ " is " ^ #verdict fresh ^ " (" ^ #out fresh ^ ")")
      val () = need (exec {cmd = ["touch", "-t", "197001020000", t ^ "/bin/rhc.layer"], dir = NONE, stdin = "", stdout = "",
                           stderr = "", timeout = 60} = 0, "cannot touch the tree's bin/rhc.layer")
      val stale = runJob (t, job)
      val why = case unmade [(job, stale)] of
                  SOME w => w
                | NONE => raise Failed ("bin/rhc.layer older than bin/rhc.rbc, and the run of " ^ job ^ " says nothing of it ("
                                        ^ #out stale ^ ")")
      val changed = List.mapPartial (fn (f, b, a) => if sameStamp (b, a) then NONE else SOME f)
                                    (ListPair.map (fn (f, (b, a)) => (f, b, a)) (configs, ListPair.zip (prior, List.map stamp configs)))
    in
      need (null changed, "the tree's runs wrote the root's " ^ String.concatWith ", " changed);
      rmTree d;
      say ("PASS hs-mutants: the good rhc's tree makes nothing and passes " ^ job ^ " without the snapshot; stale, it is an ERROR: "
           ^ why ^ "; the root's Config unwritten\n")
    end

  (* the corpus's fault check, of a good side under which the library does
     not compile: the good rhc, run against a copy of share/rhc whose
     Prelude has a type error, on one file of the corpus, says why and runs
     no check; kept, that is no baseline, and the good job's verdict is
     ERROR; and a mutant judged against it is ERROR, though the library does
     not compile under it either and the job it names fails or passes,
     which against a baseline is CAUGHT, by the job or by the corpus *)
  fun baselineCheck () =
    let
      val d = dirOf "baseline"
      val () = (rmTree d; mkdirs d)
      val broken = d ^ "/share"
      val () = need (exec {cmd = ["cp", "-R", fromRoot share, broken], dir = NONE, stdin = "", stdout = "", stderr = "",
                           timeout = 60} = 0, "cannot copy " ^ share)
      val prelude = broken ^ "/haskell98/Prelude.hs"
      val () = write (prelude, read prelude ^ "\nbrokenByTheBaselineCheck :: Int\nbrokenByTheBaselineCheck = True\n")
      val files = List.take (corpus (), 1)
      val s = outputs (good, broken, d ^ "/scratch", files)
      val why = case #library s of
                  SOME w => w
                | NONE => raise Failed ("the good rhc's one-line Main passes against a Prelude with a type error (" ^ broken ^ ")")
      val () = need (List.all (fn l => commandOf l <> "check") (#lines s) andalso length (#lines s) = 2 * length files,
                     "against a library that does not compile, the good rhc's lines are not its tokens' and trees' alone")
      fun at f = d ^ "/" ^ f
      val () = keep (at, s)
      val base = baseline at
      val () = case base of NoBaseline _ => () | Lines _ => raise Failed "a good side whose library does not compile is a baseline"
      val said = at "good.out"
      val () = write (said, goodSays (s, length files))
      val result = {outcome = Supervisor.Exited 0, wall = Time.zeroTime, user = Time.zeroTime, system = Time.zeroTime,
                    peakResident = 0, outputBytes = 0, leaked = false}
      val goodVerdict = case goodJudge (result, {stdout = said, stderr = said}) of SOME (v, _) => v | NONE => "PASS"
      val () = need (goodVerdict = "ERROR", "the good job, its library not compiling, is " ^ goodVerdict ^ ", not ERROR")
      val job = "hs/hslint/dump/simple"
      fun ran v = [(job, {verdict = v, make = NONE, out = at "job"})]
      val cases = [(base, "FAIL", "ERROR "), (base, "PASS", "ERROR "),
                   (Lines (#lines s), "FAIL", "CAUGHT FAULT (the check's) by " ^ job ^ ";"),
                   (Lines (#lines s), "PASS", "CAUGHT FAULT (the check's) by the corpus;")]
      fun judged (b, v, _) = judge ("FAULT", "FAULT (the check's)", b, s, ran v)
      val wrong = List.filter (fn c as (_, _, want) => not (String.isPrefix want (#verdict (judged c)))) cases
      val () = case wrong of
                 [] => ()
               | (b, v, want) :: _ =>
                   raise Failed ("against " ^ (case b of NoBaseline _ => "no baseline" | Lines _ => "a baseline") ^ ", with "
                                 ^ job ^ " " ^ v ^ ", a mutant's verdict is \"" ^ #verdict (judged (b, v, want)) ^ "\", not "
                                 ^ want ^ "...")
      val () = need (List.all (fn c as (b, _, _) => case b of NoBaseline _ => not (null (#fails (judged c))) | Lines _ => true)
                              cases, "a mutant's ERROR against no baseline passes its job")
    in
      rmTree d;
      say ("PASS hs-mutants: a good side under which the library does not compile (" ^ why ^ ") runs no check, keeps no baseline"
           ^ " and is ERROR; a mutant against it is ERROR, its job failing or passing, which against a baseline is CAUGHT"
           ^ " by the job or by the corpus\n")
    end

  fun treeCommand id () =
    let val m = named id
        val (rbc, status) = build (m, id)
    in
      need (isSome rbc, id ^ " does not build: " ^ status);
      say ("hs-mutants: " ^ id ^ "'s tree is " ^ mutantTree (dirOf id, valOf rbc)
           ^ "\n  run a job against it: RUNE_TEST_ROOT=THAT THAT/bin/rune-test run --no-build --history THAT/tests/out/history.tsv JOB,"
           ^ " with RUNE_TEST_RUN unset (a make there would write through its links)\n")
    end

  (* a job that stops says why in a FAIL line: Failed's reason, or any other
     exception by Sh.exnText (an OS.SysErr of a file, say), rather than end
     uncaught, with a trace that names the end of this handler's rule
     (docs/bugreport/rune/handler-reraise-position) *)
  fun protect f () = f () handle Failed why => say ("FAIL hs-mutants: " ^ why ^ "\n")
                               | e => say ("FAIL hs-mutants: " ^ exnText e ^ "\n")
  fun command args =
    case args of
      ["hs-mutants-prepare"] => SOME (protect prepare)
    | ["hs-mutant-built", id] => SOME (protect (builtJob id))
    | ["hs-mutants-good"] => SOME (protect goodJob)
    | ["hs-mutant", id] => SOME (protect (mutantJob id))
    | ["hs-mutants-final"] => SOME (protect final)
    | ["hs-mutants-tree-check"] => SOME (protect treeCheck)
    | ["hs-mutants-baseline-check"] => SOME (protect baselineCheck)
    | ["hs-mutant-tree", id] => SOME (protect (treeCommand id))
    | _ => NONE

  val components = ["component:rhc"]
  fun tree () =
    let
      val ms = List.map #id (selected ())
      val job = CompilerMutants.job
      (* the good job's verdict is ERROR where it keeps no baseline *)
      val goodTest = CompilerMutants.judgedJob goodJudge
      val nightly = Test.tag "test-rhc-mutants" o Test.needs ["bin/rhc"]
    in
      (* rhc's bytecode and layer, beside the compiler's (Test.needs) *)
      List.foldl (fn (c, t) => Test.tag c t)
        (Test.needs ["bin/rhc"] (Test.describe "hs-mutants"
           (Test.tag "test-rhc-mutants" (Test.tag "check" (job ("prepare", ["hs-mutants-prepare"], [], 300)))
            (* the first mutant's build in make check, a canary of the
               sources; the others' with their runs (the roadmap's D56, the
               lead's ruling 45) *)
            :: List.map (fn i => Test.tag (if SOME i = List.find (fn _ => true) ms then "check" else "test-rhc-mutants")
                                   (job ("built-" ^ i, ["hs-mutant-built", i], ["hs-mutants/prepare"], 1500))) ms
            @ List.map nightly
                (goodTest ("good", ["hs-mutants-good"], ["hs-mutants/prepare"], 1500)
                 :: job ("tree", ["hs-mutants-tree-check"], [], 1500)
                 :: job ("baseline", ["hs-mutants-baseline-check"], [], 1500)
                 :: List.map (fn i => Test.needs (targetsOf (named i)) (job (i, ["hs-mutant", i], ["hs-mutants/good"], 2500))) ms
                 @ [job ("final", ["hs-mutants-final"], List.map (fn i => "hs-mutants/" ^ i) ms, 300)]))))
        components
    end
end
