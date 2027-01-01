(* The scaling guard (docs/plans/performance/big-adts.md, M1 and D1;
   docs/testing.md, The scaling guard): the compiler held to time linear
   in a datatype's constructors and a match's arms, stage by stage, by
   counts rather than times.

   Each shape of `rune-generate adt` (its live form, which keeps the match
   alive to the back end) is compiled at 2,000 and at 8,000 on each path:
   the whole program at -O0, -O1, -O2 and -O1 without decision trees, in
   units, at --lint=2 at -O1 and at -O0, loaded by the REPL, and analysed
   by the language server's oracle (a cold check, a comment appended, the
   comment taken away), always without a store (RUNE_CACHE empty). Each
   stage's instructions and bytes allocated come from `--pass-stats=count`
   (the REPL's from `runevm --count`, less an empty session's; the oracle's
   from each check's record), and the ratio of each between the two sizes
   must stay under 6: a linear stage gives 3.2 to 4.6, an N log N one 4.73,
   a quadratic one 7 to 16 (D1).

   tests/scale/expected.tsv lists each (shape, path, stage) still
   quadratic, with the milestone that fixes it. A shape and path none of
   whose stages is listed is in `make check` (`make check-scale`), with its
   whole count held too; the rest are nightly (`make scale-nightly`), where
   their other stages are held, and where a listed stage that no longer
   grows fails, so that the list shrinks as the milestones land. A row
   `SHAPE PATH fails MILESTONE` says the compile at 8,000 stops on a budget,
   or takes more than 900 s, until then. The nightly also compiles every
   shape at 100,000 under a stack of 64 MiB, and runs it (`SHAPE big all
   MILESTONE` lists the shapes expected to fail there; they are not run).
   The shapes all of whose constructors carry an argument go to 65,536
   there, the most the bytecode's tags hold for them (D10). `make check`
   also compiles every shape at 50 on every path and runs what it makes:
   the guard's own machinery, held to work; and the programs of tags past
   65,535 (defect 1, D10; rhc's, the haskell2010 roadmap's D42).

   rhc's shapes (big-adts M11: E5's fn, case, record and decl deriving Eq;
   the haskell2010 roadmap's M31: ofint, pair, list and decl deriving Ix,
   Read and Show; `rune-generate adt SHAPE N live --lang haskell`) are
   compiled by rhc, counted by its own --pass-stats=count, and held on
   every stage, its front end's from the first (startup: reading,
   checking, deriving; desugar, CoreLint's check, the Core passes of the
   level -- core-simplify, core-specialise and core-let-case from -O1, the
   rest at -O2 (ir-and-optimization M2) -- and their checks, coretomid) and those it
   shares with rune, from Mid
   on. They are compiled at 500 and 2,000; fn and case at -O2 at 5,000
   and 20,000, past the cap rhc's Core simplifier had on inlining before
   D42 (sizes). *)
structure Scale =
struct
  open Sh

  val shapes = ["decl", "fn", "args", "ofint", "ofstring", "eq", "eqargs", "sig", "sigopen", "pair", "list", "missing",
                "sparse", "mixed", "wildfirst"]

  (* rhc's shapes, each the generator's shape and options for it, and its
     paths: rhc's levels *)
  val hsShapes = [("hs-fn", ["fn"]), ("hs-case", ["case"]), ("hs-record", ["record"]), ("hs-eq", ["decl", "--deriving", "Eq"]),
                  ("hs-ofint", ["ofint"]), ("hs-pair", ["pair"]), ("hs-list", ["list"]),
                  ("hs-ix", ["decl", "--deriving", "Ix"]), ("hs-read", ["decl", "--deriving", "Read"]),
                  ("hs-show", ["decl", "--deriving", "Show"])]
  (* rhc's shapes of a Bool evaluated k times with nothing asked of it,
     held to bytes linear in k (hsBools) *)
  val hsBoolShapes = [("hs-strict", ["strict"]), ("hs-seq", ["seq"])]
  fun isHs shape = List.exists (fn (s, _) => s = shape) (hsShapes @ hsBoolShapes)
  val hsPaths = [("O1", "-O1"), ("O2", "-O2")]
  fun hsLevel path =
    case List.find (fn (p, _) => p = path) hsPaths of SOME (_, l) => l | NONE => raise Fail ("scale: no rhc path " ^ path)

  (* how a path compiles: rune with these options, the REPL, the oracle *)
  datatype way = Compile of string list | Repl | Lsp
  val paths =
    [("O0", Compile ["-O0"]), ("O1", Compile []), ("O2", Compile ["-O2"]),
     (* -O1's optional passes, but trees: MatchComp by backtracking *)
     ("notrees", Compile ["--passes=expand,shake,lift,workers,simplify,inline,specialise,equality,refs,uncurry"]),
     ("units", Compile ["--units"]), ("lint2", Compile ["--lint=2"]),
     (* the lints with no optional pass but shake, -O0 before trees came
        down to it (ir-and-optimization M2), where no Simplify takes away
        the chains of tests a match by backtracking makes (big-adts M8:
        LowShapes, n^3 there) *)
     ("O0lint2", Compile ["-O0", "--passes=shake", "--lint=2"]), ("repl", Repl), ("lsp", Lsp)]
  fun wayOf path = case List.find (fn (p, _) => p = path) paths of SOME (_, w) => w | NONE => raise Fail ("scale: no path " ^ path)

  val small = 2000
  val large = 8000
  (* the two sizes a shape is compiled at on a path: rhc's at 500 and
     2,000, since its front end takes minutes at 8,000 on -O1; fn and case
     on -O2 at 5,000 and 20,000, past the 400 inlinings a declaration had
     before D42 bounded them by its size
     (lib/language/haskell/coresimplify_simp.sml, budget) *)
  fun sizes (shape, path) =
    if not (isHs shape) then (small, large)
    else if path = "O2" andalso (shape = "hs-fn" orelse shape = "hs-case") then (5000, 20000)
    else (500, 2000)
  val bound = 6.0
  (* a stage held: one of at least a million instructions or bytes at the
     larger size; below that its ratio says nothing *)
  val floor = 1000000
  val tiny = 50
  (* the size of the nightly's run: the bytecode's tags hold 65,536
     constructors that carry an argument (D10) *)
  fun bigN shape = if List.exists (fn s => s = shape) ["args", "eqargs", "sigopen"] then 65536 else 100000
  val bigStack = "67108864"
  (* the seconds a compile may take: one that is listed to stop at 8,000
     stops there, or by then, and one that no longer stops takes seconds *)
  val slow = 7200
  val stops = 900
  val heapLimit = "6000000000"

  fun fail s = say ("FAIL " ^ s ^ "\n")
  exception Stop of string

  (* ---- tests/scale/expected.tsv ---- *)

  type row = {shape : string, path : string, stage : string, milestone : string}
  val expectedFile = "tests/scale/expected.tsv"

  (* its rows: SHAPE PATH STAGE MILESTONE, by tabs; # begins a comment *)
  fun expected () : row list =
    let
      fun milestone m =
        size m >= 2 andalso String.sub (m, 0) = #"M"
        andalso (case Int.fromString (String.extract (m, 1, NONE)) of SOME n => n >= 2 andalso n <= 11 | NONE => false)
      fun row (n, line) =
        case String.fields (fn c => c = #"\t") line of
          [shape, path, stage, m] =>
            if not (List.exists (fn s => s = shape) shapes orelse isHs shape) then
              raise Stop (expectedFile ^ ":" ^ Int.toString n ^ ": no shape " ^ shape)
            else if isHs shape andalso not (List.exists (fn (p, _) => p = path) hsPaths) then
              raise Stop (expectedFile ^ ":" ^ Int.toString n ^ ": no path " ^ path ^ " for rhc's " ^ shape)
            else if not (path = "big" orelse List.exists (fn (p, _) => p = path) paths) then
              raise Stop (expectedFile ^ ":" ^ Int.toString n ^ ": no path " ^ path)
            else if path = "big" andalso stage <> "all" then raise Stop (expectedFile ^ ":" ^ Int.toString n ^ ": big's stage is all")
            else if stage = "" then raise Stop (expectedFile ^ ":" ^ Int.toString n ^ ": no stage")
            else if not (milestone m) then raise Stop (expectedFile ^ ":" ^ Int.toString n ^ ": " ^ m ^ " is no milestone M2 to M11")
            else {shape = shape, path = path, stage = stage, milestone = m}
        | _ => raise Stop (expectedFile ^ ":" ^ Int.toString n ^ ": not SHAPE, PATH, STAGE and MILESTONE by tabs")
      fun go (_, [], acc) = List.rev acc
        | go (n, l :: ls, acc) =
            if l = "" orelse String.isPrefix "#" l then go (n + 1, ls, acc) else go (n + 1, ls, row (n, l) :: acc)
      val rows = go (1, String.fields (fn c => c = #"\n") (read (fromRoot expectedFile)), [])
      fun key (r : row) = #shape r ^ " " ^ #path r ^ " " ^ #stage r
      fun dup [] = ()
        | dup (r :: rs) = if List.exists (fn r' => key r' = key r) rs then raise Stop (expectedFile ^ ": " ^ key r ^ " twice") else dup rs
    in dup rows; rows end

  fun listed (rows : row list, shape, path) = List.filter (fn r => #shape r = shape andalso #path r = path) rows

  (* ---- what a program prints ---- *)

  (* what SHAPE N live prints, run with no argument *)
  fun prints (shape, n) =
    let
      val last = n - 1
      val k5 = if n mod 5 = 0 then n - 5 else n - n mod 5
      val i = Int.toString
    in
      case shape of
        "decl" => "decl ok"
      | "fn" => "C" ^ i last ^ "C" ^ i last
      | "args" => i (2 * (1 + last))
      | "ofint" => "C" ^ i last ^ "C" ^ i last
      | "ofstring" => "C" ^ i last ^ "C" ^ i last
      | "eq" => "true"
      | "eqargs" => "true"
      | "sig" => "2"
      | "sigopen" => "2"
      | "pair" => "false"
      | "list" => i n
      | "missing" => "C0C0"
      | "sparse" => i (2 * k5)
      | "mixed" => i (2 * (1 + last))
      | "wildfirst" => i (2 * (1 + last))
      (* rhc's: the declaration's then prints what main applies to the
         last constructor *)
      | "hs-fn" => "C" ^ i last ^ "C" ^ i last
      | "hs-case" => "C" ^ i last ^ "C" ^ i last
      | "hs-ofint" => "C" ^ i last ^ "C" ^ i last
      | "hs-record" => "3"
      | "hs-pair" => "False"
      | "hs-list" => i n
      | "hs-eq" => "decl ok True"
      | "hs-ix" => "decl ok " ^ i last
      | "hs-read" => "decl ok read ok"
      | "hs-show" => "decl ok C" ^ i last
      | "hs-strict" => "True"
      | "hs-seq" => "1"
      | _ => raise Fail ("scale: no shape " ^ shape)
    end
  (* and run with arguments, as in the REPL, whose arguments the program
     sees: the value that is not live *)
  fun printsOff shape =
    case shape of
      "decl" => "decl ok"
    | "fn" => "C0C0"
    | "args" => "0"
    | "ofint" => "C0C0"
    | "ofstring" => "C0C0"
    | "eq" => "false"
    | "eqargs" => "false"
    | "sig" => "0"
    | "sigopen" => "0"
    | "pair" => "true"
    | "list" => "0"
    | "missing" => "C1C1"
    | "sparse" => "0"
    | "mixed" => "0"
    | "wildfirst" => "2"
    | _ => raise Fail ("scale: no shape " ^ shape)

  (* ---- one compile, measured ---- *)

  (* the compiles' environment: no store, and the lint of the path alone *)
  val envf = setEnv ("RUNE_CACHE", "") o unsetEnv ["RUNE_LINT"]
  val vm = "bin/runevm"

  fun generate (dir, shape, n) =
    let
      val (ext, gen) =
        case List.find (fn (s, _) => s = shape) (hsShapes @ hsBoolShapes) of
          SOME (_, g :: opts) => (".hs", [g, Int.toString n, "live", "--lang", "haskell"] @ opts)
        | _ => (".sml", [shape, Int.toString n, "live"])
      val prog = dir ^ "/" ^ shape ^ "-" ^ Int.toString n ^ ext
      val status = exec {cmd = ["bin/rune-generate", "adt"] @ gen, dir = NONE, stdin = "",
                         stdout = prog, stderr = prog ^ ".err", timeout = 300}
    in
      if status = 0 then prog
      else raise Stop ("the generator exited " ^ Int.toString status ^ ": " ^ firstLine (prog ^ ".err"))
    end

  (* a number of a line's words, as the compiler prints it *)
  fun number w = case Int.fromString w of SOME k => SOME k | NONE => NONE

  (* the counts of the stages, from --pass-stats=count's lines and runevm's
     count, summed by stage over the units *)
  fun stagesOf (file : string) : (string * (int * int)) list =
    let
      fun add (name, i, b) acc =
        case List.partition (fn (s, _) => s = name) acc of
          ([(_, (i0, b0))], rest) => (name, (i0 + i, b0 + b)) :: rest
        | _ => (name, (i, b)) :: acc
      fun counts ws =
        let
          fun go (k :: "instructions," :: b :: "bytes" :: _) = (case (number k, number b) of (SOME i, SOME b) => SOME (i, b) | _ => NONE)
            | go (k :: "instructions," :: b :: "bytes," :: _) = (case (number k, number b) of (SOME i, SOME b) => SOME (i, b) | _ => NONE)
            | go (_ :: rest) = go rest
            | go [] = NONE
        in go ws end
      fun line (l, acc) =
        case String.tokens Char.isSpace l of
          "pass" :: name :: rest =>
            (case counts rest of SOME (i, b) => add (String.substring (name, 0, size name - 1), i, b) acc | NONE => acc)
        | "check" :: key :: rest =>
            (case counts rest of SOME (i, b) => add ("check:" ^ String.substring (key, 0, size key - 1), i, b) acc | NONE => acc)
        | ["runevm:", "count:", i, "instructions,", b, "bytes,", _, "objects"] =>
            (case (number i, number b) of (SOME i, SOME b) => add ("total", i, b) acc | _ => acc)
        | _ => acc
    in
      List.rev (List.foldl line [] (lines (read file)))
    end

  fun countLine file =
    case List.mapPartial (fn l => case String.tokens Char.isSpace l of
                                    ["runevm:", "count:", i, "instructions,", b, "bytes,", _, "objects"] =>
                                      (case (number i, number b) of (SOME i, SOME b) => SOME (i, b) | _ => NONE)
                                  | _ => NONE)
                         (lines (read file)) of
      c :: _ => c
    | [] => raise Stop (file ^ ": no count")

  (* the oracle's records: each check's instructions and bytes allocated *)
  fun checksOf (file : string) : (string * (int * int)) list =
    let
      fun field (name, v) = Json.member (name, v)
      fun int v = case v of SOME (Json.Number n) => number n | _ => NONE
      fun one l =
        let val v = Json.decode l
        in
          case (field ("scenario", v), int (field ("instructions", v)), int (field ("allocated", v))) of
            (SOME (Json.String s), SOME i, SOME b) =>
              SOME (if s = "cold" then "cold" else if String.isSuffix "-restore" s then "restore" else "edit", (i, b))
          | _ => NONE
        end
        handle _ => NONE
    in List.mapPartial one (lines (read file)) end

  (* a compile of SHAPE at N on a path, in dir: its stages' counts, and the
     bytecode it made, if any. A failure raises Stop with what it said *)
  fun measure {dir, shape, path, n, stack, limit} : (string * (int * int)) list * string option =
    let
      val prog = generate (dir, shape, n)
      val stem = dir ^ "/" ^ path ^ "-" ^ Int.toString n
      val stackArgs = case stack of SOME s => ["--stack-size", s] | NONE => []
      val () = List.app (fn s => rmTree (stem ^ s)) [".rbc", ".out", ".err"]
      fun run (cmd, timeout) =
        execEnv envf {cmd = cmd, dir = NONE, stdin = "", stdout = stem ^ ".out", stderr = stem ^ ".err", timeout = timeout}
      fun failed (what, status) =
        raise Stop (shape ^ " at " ^ Int.toString n ^ " on " ^ path ^ ": " ^ what
                    ^ (if status = 124 then " timed out" else " exited " ^ Int.toString status) ^ ": "
                    ^ (case List.filter (fn l => String.isSubstring "error" l orelse String.isPrefix "uncaught" l)
                                        (lines (read (stem ^ ".err")) @ lines (read (stem ^ ".out"))) of
                         l :: _ => l
                       | [] => firstLine (stem ^ ".err"))
                    ^ " (" ^ stem ^ ".err)")
    in
      if isHs shape then
        (* rhc's compile, counted, as bin/rhc runs it: with its library's
           snapshot where it is built *)
        let
          val snapshot = if isDir "bin/rhc.layer" then ["--snapshot", "bin/rhc.layer"] else []
          val status = run ([vm, "--count", "--heap-limit", heapLimit, "bin/rhc.rbc", "--share", "share/rhc"] @ snapshot
                            @ [hsLevel path, "--no-store", "--pass-stats=count", "-o", stem ^ ".rbc", prog], limit)
        in
          if status <> 0 then failed ("rhc's compile", status)
          else (stagesOf (stem ^ ".err"), SOME (stem ^ ".rbc"))
        end
      else
      case wayOf path of
        Compile flags =>
          let
            val status = run ([vm, "--count", "--heap-limit", heapLimit] @ stackArgs
                              @ ["bin/rune.rbc", "--lib", "lib", "--pass-stats=count"] @ flags @ ["-o", stem ^ ".rbc", prog], limit)
          in
            if status <> 0 then failed ("the compile", status) else (stagesOf (stem ^ ".err"), SOME (stem ^ ".rbc"))
          end
      | Repl =>
          let
            fun session files =
              run ([vm, "--count", "--heap-limit", heapLimit, "--heap-size", "67108864", "--restore", "bin/rune-repl.img", "--",
                    "-q", "--no-init"] @ files @ ["-e", "val () = ()"], limit)
            val status = session []
            val () = if status <> 0 then failed ("the empty session", status) else ()
            val (i0, b0) = countLine (stem ^ ".err")
            val status = session [prog]
            val () = if status <> 0 then failed ("the REPL", status) else ()
            val (i1, b1) = countLine (stem ^ ".err")
            val () = if List.exists (fn l => l = printsOff shape) (lines (read (stem ^ ".out"))) then ()
                     else raise Stop (shape ^ " at " ^ Int.toString n ^ " on repl: it did not print " ^ printsOff shape)
          in
            ([("total", (i1 - i0, b1 - b0))], NONE)
          end
      | Lsp =>
          let
            val d = stem ^ ".lsp"
            val () = (rmTree d; mkdirs d)
            val () = write (d ^ "/prog.sml", read prog)
            val () = write (d ^ "/prog.build", "prog.sml\n")
            val () = write (d ^ "/one.tsv", "leaf-comment\t1\tLAST\tappend\n")
            val status = run ([vm, "--count", "--heap-limit", heapLimit, "bin/rune-lsp-oracle.rbc", "--lib", fromRoot "lib",
                               "--build", d ^ "/prog.build", "--scenarios", d ^ "/one.tsv", "--out", d ^ "/out.jsonl", "--no-fresh"],
                              limit)
            val () = if status <> 0 then failed ("the oracle", status) else ()
            val checks = checksOf (d ^ "/out.jsonl")
          in
            if length checks = 3 then (checks, NONE)
            else raise Stop (shape ^ " at " ^ Int.toString n ^ " on lsp: " ^ Int.toString (length checks) ^ " checks, not 3")
          end
    end

  (* the bytecode run: it prints what the shape prints *)
  fun runs {dir, shape, n, rbc, stack} =
    let
      val out = dir ^ "/run-" ^ Int.toString n
      val stackArgs = case stack of SOME s => ["--stack-size", s] | NONE => []
      val status = exec {cmd = [vm, "--heap-limit", heapLimit] @ stackArgs @ [rbc], dir = NONE, stdin = "", stdout = out ^ ".out",
                         stderr = out ^ ".err", timeout = 600}
      val want = prints (shape, n) ^ "\n"
    in
      if status <> 0 then raise Stop (shape ^ " at " ^ Int.toString n ^ ": its program exited " ^ Int.toString status ^ ": "
                                      ^ firstLine (out ^ ".err"))
      else if read (out ^ ".out") <> want then
        raise Stop (shape ^ " at " ^ Int.toString n ^ ": its program printed " ^ firstLine (out ^ ".out") ^ ", not " ^ prints (shape, n))
      else ()
    end

  (* ---- the judgements ---- *)

  fun ratio (a, b) = if a <= 0 then (if b <= 0 then 1.0 else Real.posInf) else Real.fromInt b / Real.fromInt a
  fun fmt r = if Real.isFinite r then Real.fmt (StringCvt.FIX (SOME 2)) r else "inf"
  fun pad (n, s) = StringCvt.padLeft #" " n s

  (* SHAPE on PATH at 2,000 and 8,000, against the rows listed for it: a
     line for each stage, and FAIL for a stage that grows unlisted, a
     listed one that does not, and a listed one that is not there *)
  fun pair (shape, path) =
    let
      val rows = expected ()
      val mine = listed (rows, shape, path)
      val dir = run ^ "/scale/" ^ shape ^ "-" ^ path
      val () = (rmTree dir; mkdirs dir)
      val fails = List.find (fn r => #stage r = "fails") mine
      val (small, large) = sizes (shape, path)
      val (s1, _) = measure {dir = dir, shape = shape, path = path, n = small, stack = NONE, limit = slow}
      (* the stages at 8,000, or NONE where the compile stops as listed *)
      val at8 =
        SOME (#1 (measure {dir = dir, shape = shape, path = path, n = large, stack = NONE,
                       limit = if isSome fails then stops else slow}))
        handle Stop msg =>
          case fails of
            SOME r => (say ("ok   " ^ shape ^ " " ^ path ^ ": the compile at " ^ Int.toString large ^ " stops, as listed until "
                            ^ #milestone r ^ ": " ^ msg ^ "\n");
                       NONE)
          | NONE => raise Stop msg
    in
      case (at8, fails) of
        (NONE, _) => ()
      | (SOME _, SOME r) =>
          fail (shape ^ " " ^ path ^ ": the compile at " ^ Int.toString large ^ " no longer stops (listed until " ^ #milestone r
                ^ "): take its line fails out of " ^ expectedFile ^ ", and list what grows")
      | (SOME s4, NONE) =>
          let
            (* a compile's whole count is held where no stage is listed;
               the REPL's is its stage *)
            val compiles = isHs shape orelse (case wayOf path of Compile _ => true | _ => false)
            val held = List.filter (fn (name, _) => name <> "total" orelse null mine orelse not compiles) s4
            fun one (name, (i4, b4)) =
              let
                val (i1, b1) = case List.find (fn (s, _) => s = name) s1 of SOME (_, c) => c | NONE => (0, 0)
                val ri = ratio (i1, i4) and rb = ratio (b1, b4)
                val grows = (i4 >= floor andalso ri >= bound) orelse (b4 >= floor andalso rb >= bound)
                val row = List.find (fn r => #stage r = name) mine
                val () = say ("     " ^ StringCvt.padRight #" " 22 name ^ pad (15, Int.toString i4) ^ " instructions x" ^ pad (6, fmt ri)
                              ^ pad (15, Int.toString b4) ^ " bytes x" ^ pad (6, fmt rb)
                              ^ (case row of SOME r => "  listed until " ^ #milestone r | NONE => "") ^ "\n")
              in
                case (row, grows) of
                  (NONE, true) =>
                    fail (shape ^ " " ^ path ^ ": " ^ name ^ " grows from " ^ Int.toString small ^ " to " ^ Int.toString large
                          ^ ": instructions x" ^ fmt ri ^ ", bytes x" ^ fmt rb ^ " (" ^ dir ^ ")")
                | (SOME r, false) =>
                    fail (shape ^ " " ^ path ^ ": " ^ name ^ " no longer grows (instructions x" ^ fmt ri ^ ", bytes x" ^ fmt rb
                          ^ "): take it out of " ^ expectedFile ^ " (listed until " ^ #milestone r ^ ")")
                | _ => ()
              end
            val () = say (shape ^ " on " ^ path ^ ", " ^ Int.toString small ^ " to " ^ Int.toString large ^ ":\n")
            val () = List.app one held
            val absent = List.filter (fn r => not (List.exists (fn (name, _) => name = #stage r) held)) mine
          in
            List.app (fn r => fail (shape ^ " " ^ path ^ ": " ^ #stage r ^ " is listed and is no stage of the compile")) absent
          end
    end
    handle Stop msg => fail msg

  (* SHAPE at 100,000 (65,536 for those of arguments), compiled under a
     stack of 64 MiB and run; not where it is listed to fail *)
  fun big shape =
    let
      val n = bigN shape
      val dir = run ^ "/scale/" ^ shape ^ "-big"
    in
      case List.find (fn r => #stage r = "all") (listed (expected (), shape, "big")) of
        SOME r => say ("ok   " ^ shape ^ " at " ^ Int.toString n ^ ": listed to fail until " ^ #milestone r ^ ", not run\n")
      | NONE =>
          let
            val () = (rmTree dir; mkdirs dir)
            val (_, rbc) = measure {dir = dir, shape = shape, path = "O1", n = n, stack = SOME bigStack, limit = slow}
          in
            runs {dir = dir, shape = shape, n = n, rbc = valOf rbc, stack = SOME bigStack};
            say ("ok   " ^ shape ^ " at " ^ Int.toString n ^ "\n")
          end
    end
    handle Stop msg => fail msg

  (* SHAPE at 50 on every path: it compiles, and what it makes runs and
     prints what it should *)
  fun smoke shape =
    let
      val dir = run ^ "/scale/" ^ shape ^ "-smoke"
      val () = (rmTree dir; mkdirs dir)
      fun one path =
        let val (stages, rbc) = measure {dir = dir, shape = shape, path = path, n = tiny, stack = NONE, limit = 600}
        in
          if null stages then fail (shape ^ " on " ^ path ^ ": no stage counted") else ();
          case rbc of SOME f => runs {dir = dir, shape = shape, n = tiny, rbc = f, stack = NONE} | NONE => ()
        end
        handle Stop msg => fail msg
    in
      List.app one (if isHs shape then List.map #1 hsPaths else List.map #1 paths)
    end

  (* the expectations parse, and each names a shape and path there are *)
  fun check () = (ignore (expected ()); say "ok   expected.tsv\n") handle Stop msg => fail msg

  (* A match of very many rules is one jump on what it matches, and stays
     one where a rule of it has an or-pattern: pair at 17,000, and at 1,023
     with two alternatives in one rule (1,025 rows, past the 1,024 that
     or-patterns may add, though this one adds one), run their two matches
     in fewer instructions than a tenth of their rules, which trying the
     rules in turn cannot *)
  fun jumps () =
    let
      val dir = run ^ "/scale/jumps"
      val () = (rmTree dir; mkdirs dir)
      fun holds (what, n, options, change) =
        let
          val prog = generate (dir, "pair", n)
          val stem = dir ^ "/" ^ what
          val () = write (stem ^ ".sml", change (read prog))
          val status = exec {cmd = [vm, "--heap-limit", heapLimit, "bin/rune.rbc", "--lib", "lib"] @ options
                                   @ ["-o", stem ^ ".rbc", stem ^ ".sml"],
                             dir = NONE, stdin = "", stdout = stem ^ ".out", stderr = stem ^ ".err", timeout = 600}
          val () = if status = 0 then () else raise Stop (what ^ ": does not compile: " ^ firstLine (stem ^ ".err"))
          val () = runs {dir = dir, shape = "pair", n = n, rbc = stem ^ ".rbc", stack = NONE}
          val _ = exec {cmd = [vm, "--count", stem ^ ".rbc"], dir = NONE, stdin = "", stdout = stem ^ ".run", stderr = stem ^ ".count",
                        timeout = 600}
          val count =
            case String.tokens (fn c => c = #" ") (firstLine (stem ^ ".count")) of
              "runevm:" :: "count:" :: i :: "instructions," :: _ => valOf (Int.fromString i)
            | _ => raise Stop (what ^ ": no count: " ^ firstLine (stem ^ ".count"))
        in
          if count < n div 10 then say ("ok   " ^ what ^ " at " ^ Int.toString n ^ ": " ^ Int.toString count ^ " instructions\n")
          else fail (what ^ " at " ^ Int.toString n ^ ": " ^ Int.toString count ^ " instructions, as if its rules were tried in turn")
        end
        handle Stop msg => fail msg
      (* the program with (C1, (C1 | C0)) for the pattern (C1, C1) *)
      fun orPattern text =
        let
          val rule = "(C1, C1) =>"
          val (first, rest) = Substring.position rule (Substring.full text)
        in
          if Substring.isEmpty rest then raise Stop ("pair has no rule " ^ rule)
          else Substring.concat [first, Substring.full "(C1, (C1 | C0)) =>", Substring.triml (size rule) rest]
        end
    in
      holds ("pair", 17000, [], fn text => text);
      holds ("pair-or", 1023, ["--or-patterns"], orPattern)
    end

  (* big-adts, defect 1 and D10: fn at 70,001, at -O0, names nullary
     constructors' tags past 65,535, which an immediate holds and the
     loaders take to 2^30 - 1: it compiles and runs. args at 70,001 has
     more constructors with an argument than an object's header tells
     apart: elaboration refuses its datatype, at the place in the source
     that declares it, once (its constructors bound all the same, so that no
     use of one errs again), where the loaders would refuse the program.
     The elaborator and the back end compile both in seconds. And rhc's
     (the haskell2010 roadmap's D42, A of (d)): args at 65,537 in Haskell,
     whose constructor at position 65,536 has a field, which rhc's tags,
     the constructor's position, cannot tell apart in 16 bits: rhc refuses
     that constructor, once, where it is declared, in half a minute *)
  fun tags () =
    let
      val dir = run ^ "/scale/tags"
      val () = (rmTree dir; mkdirs dir)
      fun compile shape =
        let
          val prog = generate (dir, shape, 70001)
          val stem = dir ^ "/" ^ shape
          val status = execEnv envf {cmd = [vm, "--heap-limit", heapLimit, "bin/rune.rbc", "--lib", "lib", "-O0", "-o",
                                             stem ^ ".rbc", prog],
                                     dir = NONE, stdin = "", stdout = stem ^ ".out", stderr = stem ^ ".err", timeout = 900}
        in (prog, stem, status) end
      fun nullary () =
        let val (_, stem, status) = compile "fn"
        in
          if status <> 0 then fail ("fn at 70001: does not compile: " ^ firstLine (stem ^ ".err"))
          else (runs {dir = dir, shape = "fn", n = 70001, rbc = stem ^ ".rbc", stack = NONE};
                say "ok   fn at 70001: compiled and run\n")
        end
        handle Stop msg => fail msg
      fun boxed () =
        let
          val (prog, stem, status) = compile "args"
          val said = lines (read (stem ^ ".err"))
        in
          case (status, said) of
            (0, _) => fail "args at 70001: compiled, though it has more constructors with an argument than a header tells apart"
          | (_, [l]) =>
              if String.isSubstring "has 70001 constructors with an argument: at most 65536 can be told apart" l
                 andalso String.isSubstring (OS.Path.file prog ^ ":") l
              then say ("ok   args at 70001: " ^ l ^ "\n")
              else fail ("args at 70001: stopped otherwise: " ^ l)
          | (_, ls) => fail ("args at 70001: " ^ Int.toString (List.length ls) ^ " lines, not one: " ^ String.concatWith " / " ls)
        end
        handle Stop msg => fail msg
      fun hsBoxed () =
        let
          val n = 65537
          val prog = dir ^ "/hs-args-" ^ Int.toString n ^ ".hs"
          val stem = dir ^ "/hs-args"
          val status = exec {cmd = ["bin/rune-generate", "adt", "args", Int.toString n, "--lang", "haskell"], dir = NONE,
                             stdin = "", stdout = prog, stderr = prog ^ ".err", timeout = 300}
          val () = if status = 0 then () else raise Stop ("the generator exited " ^ Int.toString status ^ ": " ^ firstLine (prog ^ ".err"))
          val snapshot = if isDir "bin/rhc.layer" then ["--snapshot", "bin/rhc.layer"] else []
          val status = execEnv envf {cmd = [vm, "--heap-limit", heapLimit, "bin/rhc.rbc", "--share", "share/rhc"] @ snapshot
                                           @ ["--no-store", "-o", stem ^ ".rbc", prog],
                                     dir = NONE, stdin = "", stdout = stem ^ ".out", stderr = stem ^ ".err", timeout = 900}
          val said = lines (read (stem ^ ".err"))
        in
          case (status, said) of
            (0, _) => fail "rhc's args at 65537: compiled, though its constructor at 65536 has a field"
          | (_, [l]) =>
              if String.isSubstring "the constructor `C65536` of `T` has fields and is at position 65536" l
                 andalso String.isSubstring (OS.Path.file prog ^ ":3:") l
              then say ("ok   rhc's args at 65537: " ^ l ^ "\n")
              else fail ("rhc's args at 65537: stopped otherwise: " ^ l)
          | (_, ls) => fail ("rhc's args at 65537: " ^ Int.toString (List.length ls) ^ " lines, not one: " ^ String.concatWith " / " ls)
        end
        handle Stop msg => fail msg
    in
      nullary ();
      boxed ();
      hsBoxed ()
    end

  (* rhc's Bools (the haskell2010 roadmap's D42, (e)): a case of a Bool
     evaluated with nothing asked of it, which Core to Mid once made an if
     with the rest in both arms, so that k of them nested, as a constructor
     of k strict Bool fields makes them when it is built (rune-generate's
     strict) and a function that seqs k Bool arguments (seq), grew as 2^k.
     Each is compiled at 12 and 16 on -O1 and -O2 and run; bytes linear in
     k, a + b k with a and b at least 0, grow from 12 to 16 by 16/12 at
     most *)
  fun hsBools () =
    let
      val dir = run ^ "/scale/hs-bools"
      val () = (rmTree dir; mkdirs dir)
      fun at (shape, path, k) =
        let
          val d = dir ^ "/" ^ shape ^ "-" ^ path
          val () = mkdirs d
          val rbc = valOf (#2 (measure {dir = d, shape = shape, path = path, n = k, stack = NONE, limit = 900}))
        in
          runs {dir = d, shape = shape, n = k, rbc = rbc, stack = NONE};
          Position.toInt (OS.FileSys.fileSize rbc)
        end
      fun one (shape, _) (path, _) =
        let
          val b12 = at (shape, path, 12)
          val b16 = at (shape, path, 16)
          val said = shape ^ " on " ^ path ^ ": " ^ Int.toString b12 ^ " bytes at 12, " ^ Int.toString b16 ^ " at 16"
        in
          if b16 * 12 <= b12 * 16 then say ("ok   " ^ said ^ "\n")
          else fail (said ^ ", x" ^ fmt (ratio (b12, b16)) ^ ": more than linear in the Bools, which allows x"
                     ^ fmt (16.0 / 12.0) ^ " (" ^ dir ^ ")")
        end
        handle Stop msg => fail msg
    in
      List.app (fn s => List.app (one s) hsPaths) hsBoolShapes
    end

  fun command args =
    case args of
      ["scale-one", shape, "big"] => SOME (fn () => big shape)
    | ["scale-one", shape, path] => SOME (fn () => pair (shape, path))
    | ["scale-smoke", shape] => SOME (fn () => smoke shape)
    | ["scale-expected"] => SOME check
    | ["scale-tags"] => SOME tags
    | ["scale-jumps"] => SOME jumps
    | ["scale-hs-bools"] => SOME hsBools
    | _ => NONE

  fun job (name, args, memory, timeout, tags) =
    List.foldl (fn (t, tree) => Test.tag t tree)
      (Test.needs (["bin/rune", "bin/runevm", "bin/rune.rbc", "bin/rune-generate"]
                   @ (if args = ["scale-expected"] then [] else ["bin/rhc", "bin/rune-lsp-oracle.rbc", "bin/rune-repl.img"]))
       (Test.it name
         {program = "/bin/sh",
          args = ["sh", "-c", "exec \"$RUNE_TEST_ROOT\"/bin/rune-test " ^ String.concatWith " " (List.map quote args)],
          env = NONE, dir = SOME ".", stdin = NONE, timeout = Time.fromSeconds timeout, cap = 0, cpus = 1, memory = memory,
          pools = [], exclusive = false, after = [], judge = failLines} : Run.command Test.tree))
      tags

  val checkTags = ["check", "check-scale"]
  val nightlyTags = ["nightly", "scale-nightly"]

  (* every shape on every path, in make check where nothing of it is
     listed and nightly where something is; the nightly's 100,000; the
     smoke; the file *)
  fun tree () =
    let
      val rows = expected () handle Stop _ => []
      fun pairJob shape (path, _) =
        if null (listed (rows, shape, path)) then job (path, ["scale-one", shape, path], 2000, 3600, checkTags)
        else job (path, ["scale-one", shape, path], 3000, 14400, nightlyTags)
    in
      Test.tag "component:perf"
        (Test.describe "scale"
           ([job ("expected", ["scale-expected"], 100, 60, checkTags),
             job ("tags", ["scale-tags"], 2000, 1800, checkTags),
             job ("jumps", ["scale-jumps"], 1000, 1800, checkTags),
             job ("hs-bools", ["scale-hs-bools"], 2000, 1800, checkTags)]
            @ List.map (fn shape =>
                          Test.describe shape
                            (List.map (pairJob shape) paths
                             @ [job ("big", ["scale-one", shape, "big"], 6000, 9000, nightlyTags),
                                job ("smoke", ["scale-smoke", shape], 1000, 1800, checkTags)]))
                       shapes
            (* rhc's, on its two levels *)
            @ List.map (fn (shape, _) =>
                          Test.describe shape
                            (List.map (pairJob shape) hsPaths @ [job ("smoke", ["scale-smoke", shape], 1000, 1800, checkTags)]))
                       hsShapes))
    end
end
