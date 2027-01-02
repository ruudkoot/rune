(* The standing gate (docs/performance.md, The standing gate; D68 of
   docs/plans/concurrent-runtime/concurrent-runtime.md): what a change made of
   the runtime for a program of one thread, against the tree before it or
   against the record of the tree the work began from.

     bin/rune-measure standing-gate BASE [CHANGE] [OPTIONS]

   A side is a built tree or a record an earlier run wrote (--record). Each
   program of tests/perf/gate/programs.tsv is compiled by each side's own
   compiler from the base's sources, and runs on each engine: once under
   `runevm --count`, whose instructions, bytes and objects are to be the same,
   and --runs times under `perf stat`, whose user-mode instructions are to
   stay within the budget in the median of the strict programs and on the
   compiler compiling itself. A program that suspends is reported, in cycles
   too, and held to its counts alone: its price is the owner's to accept.

   Both sides run in directories of the same names, through links to their
   trees, since the compiler's count follows the length of the paths it is
   given; the two sides of a program alternate on one processor. *)
structure MeasureGate =
struct
  open MeasureCommon

  val listFile = "tests/perf/gate/programs.tsv"
  val recordFile = "tests/perf/gate/base.tsv"

  (* --- The programs --- *)

  type program = {label : string, set : string, group : string, kind : string, what : string,
                  args : string, expected : string}
  val groups = ["start", "strict", "compiler", "lazy", "haskell"]
  fun isSet set = List.exists (fn s => s = set) ["quick", "full", "native"]
  (* the compiler compiling itself, which is held to the budget by itself *)
  fun isBoot label = String.isPrefix "bootstrap" label
  fun rowsOf file = List.filter (fn l => not (String.isPrefix "#" l)) (lines (read file))
  fun programs () : program list =
    List.map
      (fn line =>
        case tabs line of
          [label, set, group, kind, what, args, expected] =>
            (need (List.exists (fn g => g = group) groups, listFile ^ ": no group " ^ group);
             need (isSet set, listFile ^ ": no set " ^ set);
             {label = label, set = set, group = group, kind = kind, what = what,
              args = if args = "-" then "" else args, expected = if expected = "-" then "" else expected})
        | _ => raise Failed (listFile ^ ": a malformed line: " ^ line))
      (rowsOf (fromRoot listFile))

  (* --- The engines --- *)

  datatype engine = Interpreter | Tier1 | Tier2 | Native
  val engines = [("interpreter", Interpreter), ("tier1", Tier1), ("tier2", Tier2), ("native", Native)]
  fun engineName e = #1 (valOf (List.find (fn (_, x) => x = e) engines))
  fun engineOf name =
    case List.find (fn (n, _) => n = name) engines of
      SOME (_, e) => e
    | NONE => raise Usage ("no engine " ^ name ^ ": interpreter, tier1, tier2 or native")
  fun jit Interpreter = ["--jit=off"] | jit Tier1 = ["--jit=baseline"] | jit Tier2 = ["--jit=opt"] | jit Native = []

  (* --- A side's figures, and the record of them --- *)

  type row = {program : string, engine : string, count : string list, user : real option, least : real option,
              cycles : real option, result : string}
  type record = {about : (string * string) list, rows : row list}
  val header = "program\tengine\tinstructions\tbytes\tobjects\tuser_instructions\tleast\tleast_cycles\tresult"
  fun whole NONE = "-" | whole (SOME r) = fixed 0 r
  fun line (r : row) =
    String.concatWith "\t" ([#program r, #engine r] @ #count r @ [whole (#user r), whole (#least r), whole (#cycles r), #result r])
  fun writeRecord (file, {about, rows} : record) =
    (mkdirs (OS.Path.dir file);
     write (file, String.concat (List.map (fn (k, v) => "# " ^ k ^ ": " ^ v ^ "\n") about) ^ header ^ "\n"
                  ^ String.concat (List.map (fn r => line r ^ "\n") rows)))
  fun readRecord file : record =
    let
      val () = need (exists file, "no record " ^ file)
      fun about l =
        let val (k, v) = Substring.splitl (fn c => c <> #":") (Substring.full (String.extract (l, 2, NONE)))
        in (Substring.string k, trim (Substring.string (Substring.triml 1 v))) end
      fun number "-" = NONE | number s = SOME (decimal s)
      fun row l : row =
        case tabs l of
          [program, engine, i, b, n, user, least, cycles, result] =>
            {program = program, engine = engine, count = [i, b, n], user = number user, least = number least,
             cycles = number cycles, result = result}
        | _ => raise Failed (file ^ ": a malformed line: " ^ l)
      val all = lines (read file)
      val body = List.filter (fn l => not (String.isPrefix "# " l)) all
    in
      need (not (null body) andalso hd body = header, file ^ " is no record of the standing gate");
      {about = List.map about (List.filter (String.isPrefix "# ") all), rows = List.map row (tl body)}
    end
  fun fact ({about, ...} : record) key = case List.find (fn (k, _) => k = key) about of SOME (_, v) => v | NONE => ""

  fun median [] = NONE
    | median xs =
        let val xs = sortBy Real.< xs val n = length xs
        in SOME (if n mod 2 = 1 then List.nth (xs, n div 2) else (List.nth (xs, n div 2 - 1) + List.nth (xs, n div 2)) / 2.0) end
  fun smallest [] = NONE | smallest (x :: xs) = SOME (List.foldl Real.min x xs)

  (* --- The verdict: of two sides' figures and nothing else --- *)

  type compared = {program : program, engine : string, same : bool, result : bool, ratio : real option,
                   cycles : real option, base : row, this : row}
  (* failures: the runs that ended badly, a line each *)
  type settings = {programs : program list, budget : real, moves : string list, state : string, failures : string list}

  fun compare (settings : settings) (base : record, this : record) : compared list * string list =
    let
      fun find (r : record) (label, engine) =
        List.find (fn (row : row) => #program row = label andalso #engine row = engine) (#rows r)
      fun ratio (SOME a, SOME b) = if a > 0.0 then SOME (b / a) else NONE | ratio _ = NONE
      fun one (p : program, engine) =
        case (find base (#label p, engine), find this (#label p, engine)) of
          (SOME b, SOME t) =>
            (SOME {program = p, engine = engine, same = #count b = #count t, result = #result b = #result t,
                   ratio = ratio (#user b, #user t), cycles = ratio (#cycles b, #cycles t), base = b, this = t}, NONE)
        | (NONE, NONE) => (NONE, NONE)
        | (NONE, _) => (NONE, SOME (#label p ^ " on " ^ engine ^ " has no figures of the base"))
        | (_, NONE) => (NONE, SOME (#label p ^ " on " ^ engine ^ " has no figures of the change"))
      val pairs = List.concat (List.map (fn (e, _) => List.map (fn p => one (p, e)) (#programs settings)) engines)
    in (List.mapPartial #1 pairs, List.mapPartial #2 pairs) end

  fun ratioText r = fixed 5 r

  (* the report, line by line, and the reasons the gate fails for *)
  fun judge (settings : settings) (base : record, this : record) : string list * string list =
    let
      val (all, missing) = compare settings (base, this)
      val limit = 1.0 + #budget settings / 100.0
      fun moved (c : compared) = List.exists (fn m => m = "all" orelse m = #label (#program c)) (#moves settings)
      fun on engine = List.filter (fn (c : compared) => #engine c = engine) all
      fun group (g, cs) = List.filter (fn (c : compared) => #group (#program c) = g) cs
      val used = List.filter (fn e => not (null (on e))) (List.map #1 engines)
      fun known f cs = List.mapPartial (fn c : compared => Option.map (fn r => (r, #label (#program c))) (f c)) cs
      fun span f (g, engine) =
        case sortBy (fn ((a, _), (b, _)) => a < b) (known f (group (g, on engine))) of
          [] => NONE
        | rs => SOME (length rs, valOf (median (List.map #1 rs)), hd rs, List.last rs)
      fun table f (gs, title) =
        let
          val rows = List.concat (List.map (fn e => List.mapPartial (fn g =>
                       Option.map (fn (n, m, (lo, _), (hi, name)) =>
                                     "| " ^ String.concatWith " | " [e, g, Int.toString n, ratioText m, ratioText lo, ratioText hi, name] ^ " |")
                                  (span f (g, e))) gs) used)
        in if null rows then [] else [title, "", "| Engine | Programs | Of them | Median | Least | Most | The most |",
                                      "|---|---|---:|---:|---:|---:|---|"] @ rows @ [""] end
      (* the counts *)
      fun countLine (c : compared) =
        #label (#program c) ^ " on " ^ #engine c ^ ": "
        ^ (if #same c then "the counts are the same and the output is not"
           else String.concatWith " " (#count (#base c)) ^ " was, " ^ String.concatWith " " (#count (#this c)) ^ " is"
                ^ " (instructions, bytes, objects)")
      val differ = List.filter (fn c : compared => not (#same c andalso #result c)) all
      val (said, unsaid) = List.partition moved differ
      (* the budget *)
      fun over (g, e) =
        case (g, span #ratio (g, e)) of
          ("strict", SOME (_, m, _, _)) => if m > limit then [e ^ ": the median of the strict programs is " ^ ratioText m] else []
        | _ => []
      fun boot e =
        List.mapPartial (fn {program, ratio = SOME r, ...} : compared =>
                              if isBoot (#label program) andalso r > limit
                              then SOME (e ^ ": the compiler compiling itself is " ^ ratioText r ^ " (" ^ #label program ^ ")") else NONE
                          | _ => NONE) (on e)
      val budget = List.concat (List.map (fn e => over ("strict", e) @ boot e) used)
      val losers = List.concat (List.map (fn e =>
                     List.map (fn (r, name) => "* " ^ e ^ ": " ^ name ^ " " ^ ratioText r)
                       (List.rev (sortBy (fn ((a, _), (b, _)) => a < b)
                          (List.filter (fn (r, _) => r > 1.01)
                             (known #ratio (List.filter (fn c => #group (#program c) <> "start") (on e))))))) used)
      fun constant (c : compared) =
        case (#user (#base c), #user (#this c)) of
          (SOME b, SOME t) => SOME (#engine c ^ " " ^ (if t >= b then "+" else "") ^ fixed 0 (t - b) ^ " of " ^ fixed 0 b)
        | _ => NONE
      val constants = List.mapPartial constant (group ("start", all))
      val boots = List.filter (fn c : compared => isBoot (#label (#program c))) all
      val reasons = (if null all then ["no program was measured on both sides"] else [])
                    @ #failures settings @ missing @ List.map countLine unsaid @ budget
      fun section (_, []) = [] | section (title, ls) = [title, ""] @ ls @ [""]
      val held = length all
      val report =
        ["The base: " ^ fact base "tree" ^ ", " ^ fact base "commit" ^ ".",
         "The change: " ^ fact this "tree" ^ ", " ^ fact this "commit" ^ "."]
        (* counts hold for every machine, instructions for one processor and C compiler *)
        @ List.mapPartial (fn (key, name) =>
            if fact base key = fact this key then NONE
            else SOME ("The " ^ name ^ " is another, so that machine instructions do not compare: " ^ fact base key ^ " was, " ^ fact this key ^ " is."))
            [("processor", "processor"), ("cc", "C compiler")]
        @ [""]
        @ table #ratio (groups, "User-mode instructions, the change over the base:")
        @ section ("Over 1% more, by name:", losers)
        @ (if null constants then [] else ["What a run costs whatever it does, in user instructions: " ^ String.concatWith "; " constants ^ ".", ""])
        @ table #cycles (["lazy", "haskell"], "User-mode cycles of the programs that suspend, the least of each side (" ^ #state settings ^ "):")
        @ ["Counts and outputs: " ^ Int.toString (held - length differ) ^ " of " ^ Int.toString held ^ " runs the same.", ""]
        @ section ("Moved, as said (--moves):", List.map (fn c => "* " ^ countLine c) said)
        @ (if null boots then [] else
             ["The compiler of its own sources: " ^ (if List.all #result boots then "the same bytes" else "OTHER BYTES") ^ ".", ""])
        @ (if null reasons then ["PASS: every count the same" ^ (if null said then "" else " but those said to move")
                                 ^ (if null (List.mapPartial #ratio all) then "; no machine instructions were counted" else
                                      ", and the budget of " ^ general (#budget settings) ^ "% kept") ^ "."]
           else "FAIL:" :: "" :: List.map (fn r => "* " ^ r) reasons)
    in (report, reasons) end

  (* what the verdict makes of records written here, a fault planted in each (bin/rune-measure standing-gate --self-test) *)
  fun selfTest () =
    let
      fun p (label, group) : program = {label = label, set = "quick", group = group, kind = "source", what = "", args = "", expected = ""}
      val programs = [p ("hello", "start"), p ("bootstrap", "compiler"), p ("bootstrap-native", "compiler"), p ("a", "strict"), p ("b", "strict"), p ("c", "strict"), p ("s", "lazy")]
      fun settings moves : settings = {programs = programs, budget = 1.0, moves = moves, state = "", failures = []}
      fun row (label, instructions, user) : row =
        {program = label, engine = "tier2", count = [instructions, "20", "3"], user = SOME user, least = SOME user, cycles = SOME user, result = "r"}
      fun record rows : record = {about = [], rows = rows}
      val good = List.map (fn {label, ...} : program => row (label, "1000", 1.0e6)) programs
      fun changed f = record (List.map f good)
      fun user names by = changed (fn r => if List.exists (fn n => n = #program r) names then row (#program r, "1000", 1.0e6 * by) else r)
      fun verdict moves this = judge (settings moves) (record good, this)
      fun says (report, text) = List.exists (String.isSubstring text) report
      (* what it is; the change; whether the gate is to pass; what its report is to say *)
      val moved = changed (fn r => if #program r = "b" then row ("b", "1001", 1.0e6) else r)
      val cases =
        [("the same records", verdict [] (record good), true, "PASS"),
         ("one bytecode instruction more", verdict [] moved, false, "* b on tier2: 1000 20 3 was, 1001 20 3 is"),
         ("one more, and said to move", verdict ["b"] moved, true, "Moved, as said"),
         ("one more, and another said to move", verdict ["a"] moved, false, "FAIL"),
         ("a lazy program's count", verdict [] (changed (fn r => if #program r = "s" then row ("s", "999", 1.0e6) else r)), false, "* s on tier2"),
         ("another output", verdict [] (changed (fn {program, engine, count, user, least, cycles, result} =>
             {program = program, engine = engine, count = count, user = user, least = least, cycles = cycles,
              result = if program = "a" then "x" else result})), false, "the counts are the same and the output is not"),
         ("two of three strict programs over the budget", verdict [] (user ["a", "b"] 1.011), false, "the median of the strict programs is 1.01100"),
         ("one of three over it", verdict [] (user ["a"] 1.5), true, "* tier2: a 1.50000"),
         ("the compiler over it", verdict [] (user ["bootstrap"] 1.011), false, "the compiler compiling itself is 1.01100 (bootstrap)"),
         ("the compiler making native code over it", verdict [] (user ["bootstrap-native"] 1.011), false, "the compiler compiling itself is 1.01100 (bootstrap-native)"),
         ("a lazy program over it", verdict [] (user ["s"] 1.5), true, "* tier2: s 1.50000"),
         ("a run that costs more whatever it does", verdict [] (user ["hello"] 1.5), true, "tier2 +500000 of 1000000"),
         ("a program that was not measured", verdict [] (record (tl good)), false, "hello on tier2 has no figures of the change"),
         ("nothing measured", verdict [] (record []), false, "no program was measured on both sides"),
         ("a record of another machine", judge (settings []) ({about = [("processor", "p")], rows = good}, record good), true,
          "The processor is another"),
         ("a run that failed", judge {programs = programs, budget = 1.0, moves = [], state = "", failures = ["a on tier2: exit 1"]}
                                     (record good, record good), false, "* a on tier2: exit 1")]
      val wrong = List.filter (fn (_, (report, reasons), passes, text) => null reasons <> passes orelse not (says (report, text))) cases
      (* the processors a run is pinned to, by what the system lets this process use *)
      val pins = [("0-15", [2, 4, 6, 8, 10, 12]), ("\t0-3", [2]), ("0-1", [0, 1]), ("0,5-6,9", [6]), ("7", [7]), ("", [2, 4, 6, 8, 10, 12])]
      val astray = List.filter (fn (text, wanted) => pinned (allowed text) <> wanted) pins
    in
      List.app (fn (name, (report, _), _, _) =>
        say ("FAIL standing-gate --self-test: " ^ name ^ "\n" ^ String.concat (List.map (fn l => "  " ^ l ^ "\n") report))) wrong;
      List.app (fn (text, _) => say ("FAIL standing-gate --self-test: the processors to pin to of \"" ^ text ^ "\"\n")) astray;
      if null wrong andalso null astray then (say ("PASS standing-gate --self-test: " ^ Int.toString (length cases) ^ " verdicts\n"); 0) else 1
    end

  (* --- Running a side --- *)

  type side = {name : string, tree : string}

  fun clean env = List.filter (fn kv => not (List.exists (fn p => String.isPrefix p kv) ["RUNE", "RHC"])) env
  fun environment extra =
    setEnv ("RUNE_CACHE", "") (setEnv ("LC_ALL", "C") (setEnv ("TZ", "NST3:30NDT,M3.2.0,M11.1.0") (extra @ clean (Posix.ProcEnv.environ ()))))

  fun git (tree, prefix) words = trim (successful (execute root prefix (["git", "-C", tree] @ words)))
  fun aboutTree out tree =
    let
      fun ask words = git (tree, out ^ "/git") words handle Failed _ => "unknown"
      val dirty = length (lines (ask ["status", "--porcelain", "--untracked-files=no"]))
    in [("tree", tree), ("commit", ask ["rev-parse", "HEAD"] ^ (if dirty = 0 then "" else ", " ^ Int.toString dirty ^ " files changed"))] end

  (* The sources every side compiles, as a tree of its own: links into the
     base's, or the files of the commit its record names. The compiler's
     configuration is written here, since the version a tree's own holds is of
     another length at every commit; and the library comes without its frozen
     units and indexes (lib/cache), which a tree has or has not and which say
     when its files were last looked at. *)
  fun sources out (programs : program list) (base : string option, record : record option) =
    let
      val dir = out ^ "/sources"
      val () = mkdirs (dir ^ "/build")
      fun link (tree, name) = Posix.FileSys.symlink {old = tree ^ "/" ^ name, new = dir ^ "/" ^ name}
      val () =
        case (base, record) of
          (SOME tree, _) =>
            (mkdirs (dir ^ "/lib");
             List.app (fn n => if n = "cache" then () else link (tree, "lib/" ^ n)) (entries (tree ^ "/lib"));
             List.app (fn n => link (tree, n)) ["src", "tests", "examples", "scripts", "rune.plan", "rune.build"])
        | (NONE, SOME r) =>
            let
              val commit = hd (String.tokens (fn c => c = #",") (fact r "commit") @ [""])
              val archive = out ^ "/sources.tar"
              (* of the benchmarks, whose data is large, those the programs name *)
              fun named (p : program) =
                if #kind p = "bench" then ["examples/benchmarks/" ^ #what p]
                else if #kind p = "compile" then List.filter (String.isPrefix "examples/") (CommandWords.split (#args p)) else []
              val some = List.concat (List.map named programs)
            in
              ignore (successful (execute root (out ^ "/archive")
                (["git", "archive", "--format=tar", "-o", archive, commit, "lib", "src", "scripts", "rune.plan", "rune.build", "tests/perf",
                  "tests/hs/corpus/vendored/nhc98", "examples/hello.sml", "examples/benchmarks/manifest.tsv", "examples/benchmarks/shared"]
                 @ List.foldr (fn (b, bs) => if List.exists (fn x => x = b) bs then bs else b :: bs) [] some)));
              ignore (successful (execute dir (out ^ "/extract") ["tar", "-xf", archive]));
              OS.FileSys.remove archive
            end
        | _ => raise Failed "no sources"
    in
      write (dir ^ "/build/config.sml", "structure Config =\nstruct\n  val version = \"standing-gate\"\n  val identity = \""
                                        ^ CharVector.tabulate (32, fn _ => #"0") ^ "\"\nend\n");
      dir
    end

  (* a directory to run in: `tree` is the side's, `sources` what all sides compile *)
  fun link (old, new) = if exists new then () else Posix.FileSys.symlink {old = old, new = new}
  fun directory (side : side, sources) dir = (mkdirs dir; link (#tree side, dir ^ "/tree"); link (sources, dir ^ "/sources"); dir)

  (* A directory in /tmp that was not there. The compiler works out paths from
     the one it runs in and asks every directory above for a workspace, so its
     counts go with the lengths of all of them, and a record would hold for one
     place only: a compile runs in a directory of this one, whose path is as
     long in every run. *)
  fun claim () =
    let
      fun try (n, 0) = raise Failed ("no directory can be made in /tmp: " ^ Int.toString n)
        | try (n, left) =
            let val dir = "/tmp/rune-gate-" ^ StringCvt.padLeft #"0" 10 (Int.toString n)
            in (OS.FileSys.mkDir dir; dir) handle OS.SysErr _ => try (n + 1, left - 1) end
    in try (integer (SysWord.fmt StringCvt.DEC (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))), 1000) end

  (* what a program is to a side: how it is made, and how it runs *)
  type made = {build : (engine -> string list) option, buildDir : string, input : string, files : (string * string) list,
               run : engine -> string list * string list, check : {output : string, dir : string} -> string option,
               result : string -> string}

  val library = "library:"
  fun describe out sources (p : program) : made =
    let
      val words = CommandWords.split (#args p)
      fun input text = let val f = out ^ "/inputs/" ^ #label p in mkdirs (OS.Path.dir f); write (f, text); f end
      fun native flags = (["./prog"], ["RUNEVM_NAME=prog.rbc", "RUNEVM_OPTIONS=" ^ String.concatWith " " flags])
      (* a program's own run: its bytecode on the VM, or its executable *)
      fun program args engine =
        case engine of
          Native => let val (command, env) = native [] in (command @ args, env) end
        | _ => (["tree/bin/runevm"] @ jit engine @ ["prog.rbc"] @ args, [])
      fun rune options files engine =
        ["tree/bin/rune"] @ (if engine = Native then ["--native"] else []) @ options @ files
        @ ["-o", if engine = Native then "prog" else "prog.rbc"]
      fun against expected {output, dir = _} =
        if output = expected then NONE else SOME "its output is not the expected one"
      (* of a program whose expected output another system wrote, whose reals end in other digits: what is between its numbers *)
      fun close expected {output, dir} =
        let val words = String.translate (fn c => if Char.isDigit c orelse Char.contains " .-e" c then "" else str c)
        in against (words expected) {output = words output, dir = dir} end
      val file = sources ^ "/"
      fun output dir = Hex.encode (Sha256.digestString (read (dir ^ "/stdout")))
    in
      case #kind p of
        "source" =>   (* its files, and library:NAME for a library that it uses, of the side's own *)
          let val (libraries, files) = List.partition (String.isPrefix library) (fields #"," (#what p))
          in
            {build = SOME (rune (List.concat (List.map (fn l => ["--library", String.extract (l, size library, NONE)]) libraries))
                                (List.map (fn s => "sources/" ^ s) files)),
             buildDir = "", input = "/dev/null", files = [], run = program words,
             check = fn _ => NONE, result = output}
          end
      | "perf" =>
          let
            val budget = file ^ "tests/perf/" ^ #what p ^ ".budget"
            val args = case List.find (String.isPrefix "args ") (lines (read budget)) of
                         SOME l => CommandWords.split (String.extract (l, 5, NONE)) | NONE => []
          in
            {build = SOME (rune [] ["sources/tests/perf/" ^ #what p ^ ".sml"]), buildDir = "", input = "/dev/null", files = [],
             run = program args, check = against (read (file ^ "tests/perf/" ^ #what p ^ ".expected")), result = output}
          end
      | "bench" =>
          let
            val profile = if String.isPrefix "@" (#args p) then String.extract (#args p, 1, NONE) else "normal"
            val entry =
              case List.find (fn e : BenchCatalog.entry => #name e = #what p andalso #profile e = profile)
                             (BenchCatalog.load (file ^ "examples/benchmarks/manifest.tsv")) of
                SOME e => e
              | NONE => raise Failed ("no benchmark " ^ #what p ^ " " ^ profile)
            val given = not (String.isPrefix "@" (#args p))
            val args = if given then #args p else String.concatWith " " (#args entry)
            val expected = if given then #expected p ^ "\n" else read (file ^ "examples/benchmarks/" ^ #expected entry)
          in
            {build = SOME (rune ["-O2"] (List.map (fn s => "sources/examples/benchmarks/" ^ s) (#sources entry))), buildDir = "",
             input = input (#what p ^ "\n" ^ args ^ "\n" ^ expected),
             files = List.map (fn f => (file ^ "examples/benchmarks/" ^ #what p ^ "/" ^ f, f)) (#inputFiles entry),
             run = program [], result = output,
             check = fn {output, ...} => if List.exists (fn l => l = "SUMMARY 1 checks, 0 failed") (lines output) then NONE
                                         else SOME "its result is not the expected one"}
          end
      | "haskell" =>
          let
            val dir = file ^ "tests/hs/corpus/vendored/nhc98/tests/nofib/" ^ #what p
            val name = OS.Path.file (#what p)
            val stdin = dir ^ "/" ^ name ^ ".stdin"
            (* what the program reads beside its modules *)
            val files = List.filter (fn f => not (isDir (dir ^ "/" ^ f) orelse
                          List.exists (fn e => String.isSuffix e f) [".hs", ".lhs", ".stdin", ".stdout"])) (entries dir)
          in
            {build = SOME (fn engine => ["tree/bin/rhc", "--language=haskell98", "--no-store"] @ (if engine = Native then ["--native"] else [])
                                        @ ["sources/tests/hs/corpus/vendored/nhc98/tests/nofib/" ^ #what p ^ "/Main.hs", "-o",
                                           if engine = Native then "prog" else "prog.rbc"]),
             buildDir = "", input = if exists stdin then stdin else "/dev/null", files = List.map (fn f => (dir ^ "/" ^ f, f)) files,
             run = program [], check = (if #expected p = "close" then close else against) (read (dir ^ "/" ^ name ^ ".stdout")), result = output}
          end
      | "compile" =>
          let
            val boot = if List.exists (fn w => w = "@boot") words then
                         lines (successful (execute sources (out ^ "/plan-files") ["sh", "scripts/plan-files.sh", "rune.plan"]))
                       else []
            val words = List.concat (List.map (fn "@boot" => boot | w => [w]) words)
            val heap = ["--heap-size", "67108864"]
            (* the base's library too: what is compiled is the same on both sides *)
            val rest = ["--lib", "lib", "-o", "out.rbc"] @ words
          in
            {build = NONE, buildDir = "", input = "/dev/null", files = [],
             run = fn Native => (["./compiler"] @ rest, ["RUNEVM_NAME=rune.rbc", "RUNEVM_OPTIONS=" ^ String.concatWith " " heap])
                    | engine => (["tree/bin/runevm"] @ jit engine @ heap @ ["tree/bin/rune.rbc"] @ rest, []),
             check = fn {dir, ...} => if exists (dir ^ "/out.rbc") then NONE else SOME "it made no bytecode",
             (* of the bytecode, and of the native code beside it where the words ask for it *)
             result = fn dir => if exists (dir ^ "/out.nat") then Hex.encode (Sha256.digestString (hash (dir ^ "/out.rbc") ^ hash (dir ^ "/out.nat")))
                                else hash (dir ^ "/out.rbc")}
          end
      | kind => raise Failed (listFile ^ ": no kind " ^ kind)
    end

  (* the instructions, bytes and objects that --count wrote *)
  fun countOf text =
    case List.mapPartial (fn l => case String.tokens (fn c => c = #" " orelse c = #",") l of
                                    ["runevm:", "count:", i, "instructions", b, "bytes", n, "objects"] => SOME [i, b, n]
                                  | _ => NONE) (lines text) of
      [] => NONE | cs => SOME (List.last cs)

  datatype step = Build of string | Count | Perf of int
  type job = {label : string, engine : engine, side : string, step : step, dir : string, command : Supervisor.command}

  type options = {programs : program list, engines : engine list, runs : int, jobs : int, cpus : int list, out : string,
                  costs : record option}

  (* measure: the figures of each side that is a tree, and what failed *)
  fun measure ({programs, engines = wanted, runs, jobs, cpus, out, costs} : options) (sides : side list, sources) =
    let
      val taskset = executable "taskset"
      val perf = if runs > 0 then executable (hd (tool "PERF" "perf")) else ""
      val shell = executable "/bin/sh"
      val made = ref ([] : job list)   (* the newest first *)
      val number = ref 0
      fun add {label, engine, side, step, dir, args, env, input, pool, cost, deps} =
        let
          val stem = case step of Build what => what | Count => "count" | Perf n => "perf-" ^ Int.toString n
          (* every run writes the same names in its own directory, and keeps its streams beside them *)
          val command : Supervisor.command =
            {program = hd args, args = args, env = environment env, dir = dir, stdin = input,
             stdout = if step = Count then dir ^ "/stdout" else dir ^ "/" ^ stem ^ ".stdout", stderr = dir ^ "/" ^ stem ^ ".stderr",
             timeout = Time.fromSeconds 3600, cap = 0, cost = cost, cpus = 1, memory = 0, pools = pool, exclusive = false,
             failedLast = false, deps = deps}
          val i = !number
        in
          write (dir ^ "/" ^ stem ^ ".command", String.concatWith " " (List.map quote args) ^ "\n");
          made := {label = label, engine = engine, side = side, step = step, dir = dir, command = command} :: !made;
          number := i + 1; i
        end
      fun prepared side dir = directory (side, sources) dir
      (* the directories of the compiles (claim), each where the run's own is a link to it until all have ended, the newest first *)
      val lent = ref ([] : (string * string) list)
      fun lend dir =
        let
          val top = case !lent of (place, _) :: _ => OS.Path.dir place | [] => claim ()
          val place = top ^ "/" ^ StringCvt.padLeft #"0" 4 (Int.toString (length (!lent)))
        in
          mkdirs place; mkdirs (OS.Path.dir dir); link (place, dir);
          (* its own, or one above it would be asked *)
          write (place ^ "/rune.workspace", "roots lib end\n");
          lent := (place, dir) :: !lent
        end
      fun settle () =
        (List.app (fn (place, dir) => (OS.FileSys.remove dir; ignore (successful (execute root (out ^ "/move") ["mv", place, dir])))) (!lent);
         case !lent of (place, _) :: _ => OS.FileSys.rmDir (OS.Path.dir place) | [] => ())
      (* the compiler as native code, which the compiles run on the engine native *)
      val compilers = ref ([] : (string * int) list)
      fun compiler (side : side) =
        case List.find (fn (n, _) => n = #name side) (!compilers) of
          SOME (_, i) => i
        | NONE =>
            let
              val dir = prepared side (out ^ "/compiler/" ^ #name side)
              val i = add {label = "the compiler", engine = Native, side = #name side, step = Build "build", dir = dir,
                           args = [shell, "-c", "cd tree && exec bin/rune --native --whole --no-cache --build rune.build -o \"$0\"", dir ^ "/rune"],
                           env = [], input = "/dev/null", pool = [], cost = 60.0, deps = []}
            in compilers := (#name side, i) :: !compilers; i end
      (* what a run is thought to take, by the record there is: only the order hangs on it *)
      fun seconds (label, engine) =
        case Option.mapPartial (fn r : record => List.find (fn row : row => #program row = label andalso #engine row = engineName engine) (#rows r)) costs of
          SOME {user = SOME n, ...} => n / 3.0e9
        | _ => (if isBoot label then 12.0 else 2.0) * (if engine = Interpreter then 4.0 else 1.0)
      val lanes = Array.array (jobs, 0.0)
      fun lane cost =
        let val (best, _) = Array.foldli (fn (i, c, (b, least)) => if c < least then (i, c) else (b, least)) (0, Real.posInf) lanes
        in Array.update (lanes, best, Array.sub (lanes, best) + cost); best end
      fun one (p : program) =
        let
          val how = describe out sources p
          val at = out ^ "/run/" ^ #label p
          fun builds engine =
            case #build how of
              NONE => if engine = Native then List.map compiler sides else []
            | SOME command =>
                List.map (fn side : side =>
                            let val dir = prepared side (at ^ "/" ^ (if engine = Native then "native" else "bytecode") ^ "/" ^ #name side)
                            in add {label = #label p, engine = engine, side = #name side, step = Build "build", dir = dir,
                                    args = [shell, "-c", "exec \"$0\" \"$@\""] @ command engine,
                                    env = [], input = "/dev/null", pool = [], cost = 2.0, deps = []} end) sides
          val bytecode = if List.exists (fn e => e <> Native) wanted then builds Interpreter else []
          val native = if List.exists (fn e => e = Native) wanted then builds Native else []
          fun on engine =
            let
              val cost = seconds (#label p, engine)
              val k = lane (cost * Real.fromInt (runs + 1))
              val cpu = Int.toString (List.nth (cpus, k mod length cpus))
              val dirs = List.map (fn side : side =>
                let
                  val dir = at ^ "/" ^ engineName engine ^ "/" ^ #name side
                  val () = if #kind p = "compile" then lend dir else ()
                  val _ = prepared side dir
                  val from = "../../" ^ (if engine = Native then "native" else "bytecode") ^ "/" ^ #name side ^ "/"
                in
                  if isSome (#build how) then
                    link (from ^ (if engine = Native then "prog" else "prog.rbc"), dir ^ "/" ^ (if engine = Native then "prog" else "prog.rbc"))
                  else (List.app (fn n => link ("sources/" ^ n, dir ^ "/" ^ n)) ["lib", "src", "build", "tests", "examples"];
                        if engine = Native then link (out ^ "/compiler/" ^ #name side ^ "/rune", dir ^ "/compiler") else ());
                  List.app (fn (file, name) => copy file (dir ^ "/" ^ name)) (#files how);
                  (side, dir)
                end) sides
              val (command, env) = #run how engine
              fun options given (prog :: args) = if engine = Native then prog :: args else prog :: given @ args
                | options _ [] = []
              (* no turn ends by the clock, so that a program with fibers does the same in every run; a tree
                 from before there were turns (runtime/monitor.c) has no such option *)
              fun calm (side : side) = if exists (#tree side ^ "/runtime/monitor.c") then ["--quantum=0"] else []
              (* what options gives the VM, given to a native program, which reads it there *)
              fun natively given =
                List.map (fn kv => if String.isPrefix "RUNEVM_OPTIONS=" kv then String.concatWith " " (kv :: given) else kv) env
              fun step (which, args, env) ((side : side, dir), deps) =
                [add {label = #label p, engine = engine, side = #name side, step = which, dir = dir, args = args (side, dir), env = env side,
                      input = #input how, pool = ["lane " ^ Int.toString k], cost = cost, deps = deps}]
              val first = List.foldl (step (Count, fn (side, _) => [taskset, "-c", cpu] @ options ("--count" :: calm side) command, fn side => natively ("--count" :: calm side)))
                                     (if engine = Native then native else bytecode) dirs
            in
              ignore (List.foldl (fn (n, deps) =>
                List.foldl (step (Perf n, fn (side, dir) => [perf, "stat", "-x,", "-e", "instructions:u,cycles:u", "-o", dir ^ "/perf-" ^ Int.toString n,
                                                     "--", taskset, "-c", cpu] @ options (calm side) command, fn side => natively (calm side))) deps dirs)
                first (List.tabulate (runs, fn n => n + 1)))
            end
        in List.app on wanted end
      val () = List.app one programs
      val jobsMade = Vector.fromList (List.rev (!made))
      val hows = List.map (fn p : program => (#label p, describe out sources p)) programs
      fun how label = #2 (valOf (List.find (fn (l, _) => l = label) hows))
      val counts = ref ([] : ((string * string * string) * (string list * string)) list)
      val samples = ref ([] : ((string * string * string) * (real * real)) list)
      val failures = ref ([] : string list)
      val log = out ^ "/samples.tsv"
      val () = write (log, "program\tengine\tside\tstep\tinstructions\tbytes\tobjects\tuser_instructions\tuser_cycles\tresult\tload\n")
      val total = Vector.length jobsMade
      val ended = ref 0
      fun finished (i, r : Supervisor.result) =
        let
          val {label, engine, side, step, dir, command} = Vector.sub (jobsMade, i)
          val key = (label, engineName engine, side)
          fun fail why =
            (failures := !failures @ [label ^ " on " ^ engineName engine ^ ", " ^ side ^ ": " ^ why]; Supervisor.NotPassed)
          fun logged fields =
            append (log, String.concatWith "\t" ([label, engineName engine, side, case step of Build s => s | Count => "count" | Perf n => Int.toString n]
                                                 @ fields @ [MeasureQuiet.load ()]) ^ "\n")
          val () = ended := !ended + 1
          val () = if !ended mod 100 = 0 then say (Int.toString (!ended) ^ " of " ^ Int.toString total ^ " runs\n") else ()
        in
          case (#outcome r, step) of
            (Supervisor.Cancelled, _) => Supervisor.NotPassed
          | (Supervisor.Exited 0, Build _) => Supervisor.Passed
          | (Supervisor.Exited 0, Count) =>
              (case (#check (how label) {output = read (#stdout command), dir = dir}, countOf (read (#stderr command))) of
                 (SOME why, _) => fail why
               | (NONE, NONE) => fail "no count"
               | (NONE, SOME count) =>
                   let val result = String.substring (#result (how label) dir, 0, 16)
                   in counts := (key, (count, result)) :: !counts; logged (count @ ["-", "-", result]); Supervisor.Passed end)
          | (Supervisor.Exited 0, Perf n) =>
              (let val values = MeasureLayoutMeasure.counters (read (dir ^ "/perf-" ^ Int.toString n))
                   val user = decimal (MeasureLayoutMeasure.lookup "instructions" values)
                   val cycles = decimal (MeasureLayoutMeasure.lookup "cycles" values)
               in samples := (key, (user, cycles)) :: !samples;
                  logged ["-", "-", "-", fixed 0 user, fixed 0 cycles, "-"]; Supervisor.Passed end
               handle Failed why => fail why)
          | (outcome, _) =>
              fail (Supervisor.outcomeName outcome ^ ": " ^ firstNonEmpty (#stderr command) ^ " (" ^ #stderr command ^ ")")
        end
      val () = say (Int.toString total ^ " runs in " ^ out ^ "\n")
      val () = Supervisor.run {commands = Vector.map #command jobsMade, cpus = jobs, memory = 0, finished = finished, tick = fn _ => ()}
      val () = settle ()
      fun rows (side : side) =
        List.concat (List.map (fn p : program => List.mapPartial (fn engine =>
          let
            val key = (#label p, engineName engine, #name side)
            val mine = List.mapPartial (fn (k, s) => if k = key then SOME s else NONE) (!samples)
          in
            Option.map (fn (_, (count, result)) =>
                          {program = #label p, engine = engineName engine, count = count, user = median (List.map #1 mine),
                           least = smallest (List.map #1 mine), cycles = smallest (List.map #2 mine), result = result} : row)
                       (List.find (fn (k, _) => k = key) (!counts))
          end) wanted) programs)
    in (List.map (fn s => (s, rows s)) sides, !failures) end

  (* --- The command --- *)

  (* a tree that can be measured, and a new directory for a run of a mode *)
  fun built tree =
    List.app (fn f => need (exists (tree ^ "/" ^ f), tree ^ " is not a built tree: no " ^ f)) ["bin/runevm", "bin/rune.rbc", "bin/rune"]
  fun fresh (mode, given) =
    let
      val stamp = Date.fmt "%Y%m%d-%H%M%S" (Date.fromTimeUniv (Time.now ())) ^ "-"
                  ^ SysWord.fmt StringCvt.DEC (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      val out = fromRoot (if given = "" then "tests/out/" ^ mode ^ "/" ^ stamp else given)
    in need (not (exists out) orelse null (entries out), out ^ " is not empty"); mkdirs out; out end

  val usage = "standing-gate BASE [CHANGE] [--set quick|full|native] [--filter TEXT|=LABEL] [--engines LIST] [--runs N] [--jobs N] [--cpus LIST]"
              ^ " [--budget PERCENT] [--moves LABEL,...|all] [--record FILE] [--out DIR]\n"
              ^ "  BASE and CHANGE are built trees or records; CHANGE is this tree where it is not given (docs/performance.md, The standing gate)"

  fun main ["--self-test"] = selfTest ()
    | main args =
    let
      val set = ref "quick" and filter = ref "" and names = ref "interpreter,tier1,tier2,native"
      val runs = ref 5 and jobs = ref 3 and cpus = ref "" and budget = ref 1.0 and moves = ref ""
      val record = ref "" and out = ref "" and given = ref ([] : string list)
      fun parse [] = ()
        | parse ("--set" :: v :: rest) = (set := v; parse rest)
        | parse ("--filter" :: v :: rest) = (filter := v; parse rest)
        | parse ("--engines" :: v :: rest) = (names := v; parse rest)
        | parse ("--runs" :: v :: rest) = (runs := integer v; parse rest)
        | parse ("--jobs" :: v :: rest) = (jobs := integer v; parse rest)
        | parse ("--cpus" :: v :: rest) = (cpus := v; parse rest)
        | parse ("--budget" :: v :: rest) = (budget := decimal v; parse rest)
        | parse ("--moves" :: v :: rest) = (moves := v; parse rest)
        | parse ("--record" :: v :: rest) = (record := v; parse rest)
        | parse ("--out" :: v :: rest) = (out := v; parse rest)
        | parse (v :: rest) = if String.isPrefix "-" v then raise Usage usage else (given := !given @ [v]; parse rest)
      val () = parse args
      val (baseArg, thisArg) = case !given of [b] => (b, root) | [b, t] => (b, t) | _ => raise Usage usage
      val () = need (isSet (!set), "a set is quick, full or native")
      val () = need (!runs >= 0 andalso !jobs >= 1, "a number of runs or jobs out of range")
      val chosen = List.filter (fn p : program => (#set p = !set orelse (!set = "full" andalso #set p = "quick")) andalso BenchCatalog.matches (!filter) (#label p)) (programs ())
      val () = need (not (null chosen), "no program matches")
      val wanted = List.map engineOf (fields #"," (!names))
      val out = fresh ("standing-gate", !out)
      fun side (name, path) =
        let val path = fromRoot path
        in
          if isDir path then
            (built path; (SOME {name = name, tree = OS.FileSys.fullPath path} : side option, NONE))
          else (NONE, SOME (readRecord path))
        end
      val (baseSide, baseRecord) = side ("base", baseArg)
      val (thisSide, thisRecord) = side ("this", thisArg)
      val sides = List.mapPartial (fn s => s) [baseSide, thisSide]
      val costs = case (baseRecord, exists (fromRoot recordFile)) of (SOME r, _) => SOME r | (NONE, true) => SOME (readRecord (fromRoot recordFile)) | _ => NONE
      val timed = not (null sides) andalso !runs > 0
      val first = if timed then SOME (MeasureQuiet.look ()) else NONE
      val (measured, failures) =
        if null sides then ([], [])
        else measure {programs = chosen, engines = wanted, runs = !runs, jobs = !jobs, cpus = processorsOf (!cpus), out = out,
                      costs = costs}
                     (sides, sources out chosen (Option.map #tree baseSide, baseRecord))
      val state = case first of SOME first => MeasureQuiet.text (first, MeasureQuiet.look ()) | NONE => "nothing was timed"
      val cpu = case find "model name" (read "/proc/cpuinfo") of
                  SOME l => trim (List.last (fields #":" l)) | NONE => "unknown"
      fun about tree =
        aboutTree out tree
        @ [("date", Date.fmt "%Y-%m-%dT%H:%M:%SZ" (Date.fromTimeUniv (Time.now ()))), ("processor", cpu),
           ("cc", firstOf (execute root (out ^ "/cc") [env ("CC", "cc"), "--version"])),
           ("runs", Int.toString (!runs) ^ "; user_instructions is their median, least and least_cycles the least"), ("machine", state)]
      and firstOf (r : result) = case lines (#output r) of l :: _ => l | [] => "unknown"
      fun recordOf (SOME (s : side), _) =
            {about = about (#tree s), rows = case List.find (fn (t : side, _) => #name t = #name s) measured of SOME (_, rows) => rows | NONE => []}
        | recordOf (NONE, SOME r) = r
        | recordOf _ = raise Failed "no side"
      fun only (r : record) : record =   (* the engines asked for *)
        {about = #about r, rows = List.filter (fn row : row => List.exists (fn e => engineName e = #engine row) wanted) (#rows r)}
      val base = recordOf (baseSide, baseRecord)
      val this = recordOf (thisSide, thisRecord)
      val () = writeRecord (out ^ "/base.tsv", base)
      val () = writeRecord (out ^ "/this.tsv", this)
      val () = if !record = "" then () else writeRecord (fromRoot (!record), this)
      val settings = {programs = chosen, budget = !budget, moves = if !moves = "" then [] else fields #"," (!moves), state = state, failures = failures}
      val (report, reasons) = judge settings (only base, only this)
      val text = String.concat (List.map (fn l => l ^ "\n") report)
    in
      write (out ^ "/report.md", text);
      say text;
      if null reasons then 0 else 1
    end
end
