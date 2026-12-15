(* The foreign function interface of Haskell 2010 (the Report's chapter 8;
   the haskell2010 roadmap's M15, D27, D31, D32 and D33): foreign imports
   compiled to Core's CorePrimFfi over Rune's `foreign`, and run on both VMs
   and on Core's interpreter.

   Each program is compiled with `--language=haskell2010` over a farm of
   share/rhc with tests/hs/ffi/share laid over it: the test's sliver of
   Foreign.* (FfiSliver, E10's prototype's), C's types as newtypes of
   Data.Int's and Data.Word's and C's strings, which M16b and M16c replace,
   over the library's Foreign.Ptr, Foreign.Storable and
   Foreign.Marshal.Alloc (M16a).

   - `hs/ffi/programs/NAME`: each program of tests/hs/ffi/programs, a
     directory of its Main.hs and modules, compiled and run in each of its
     ways (the lines of its `ways`, or `-O0`, `-O1`, `-O2`, `-O1
     --target=stack`, `units -O1`, a unit at a time into a store of its
     own, and `interp`, checked and run on Core's interpreter; the words
     of a way are rhc's options, after `units` and `interp`), every
     compiled program run twice, at level 2: each run prints its
     `expected`, its standard output, its standard error's lines marked
     `stderr: `, then `status N`. E10's matrix programs (results/E10), the
     exceptions of callbacks, TwoUnits' pending exception across units,
     Opt's seven configurations, imports of each basic type, Int64's and
     Word64's among them (Wide), and pointers as addresses (Gaps, FarPeek).
   - `hs/ffi/refused/NAME`: each program of tests/hs/ffi/refused, refused
     by rhc: what it prints and its status, `expected`, the same by units
     and `--whole` (8.4.2's visibility crosses the interfaces). Its `flags`,
     if any, are rhc's in place of `--language=haskell2010`.
   - `hs/ffi/ending/NAME`: each program of tests/hs/ffi/ending, whose
     file `ending` says whether its modules include Foreign.ForeignPtr,
     which runs its main under rtMain (RhcDesugar.atExit): its Core by
     units and `--whole` names rtMain exactly then, its bytecode by units
     with no store and into a store, cold and warm, the same bytes, and
     it runs to its `expected`, from the store and `--whole` (the
     haskell2010 roadmap's D30, M16).
   - `hs/ffi/cost`: Cost.hs at `-O2`, a call of a pure import against
     Haskell's own `abs` under `bin/runevm --count`, held to E10's marginal
     figures (results/E10/out/units.log: 146.6 instructions, 344 bytes and
     19 objects a call).

   Written again with --accept. Every job is pending, as the 2010 suites'
   programs are, until bin/rhc checks a 2010 Main
   (HsConformance.language2010). *)
structure HsFfiJobs =
struct
  open Sh

  val accepting = env ("RUNE_TEST_ACCEPT", "") = "1"
  fun fail s = say ("FAIL " ^ s ^ "\n")

  val dir = "tests/hs/ffi"
  val out = run ^ "/hs-ffi"

  (* ---- the farm: share/rhc with tests/hs/ffi/share over it ---- *)

  fun unique xs = List.foldr (fn (x, acc) => if List.exists (fn y => y = x) acc then acc else x :: acc) [] xs

  (* a directory of links to the entries of the sources, a later source's
     over an earlier's, and a directory of several sources a farm of them *)
  fun overlay (srcs, d) =
    (mkdirs d;
     List.app (fn n =>
                 let val paths = List.map (fn s => s ^ "/" ^ n) (List.filter (fn s => exists (s ^ "/" ^ n)) srcs)
                 in
                   case paths of
                     [p] => Posix.FileSys.symlink {old = p, new = d ^ "/" ^ n}
                   | _ => if List.all isDir paths then overlay (paths, d ^ "/" ^ n)
                          else Posix.FileSys.symlink {old = List.last paths, new = d ^ "/" ^ n}
                 end)
       (sort (unique (List.concat (List.map entries srcs)))))

  fun farm d = (rmTree d handle OS.SysErr _ => (); overlay ([fromRoot "share/rhc", fromRoot (dir ^ "/share")], d))

  (* the files of a directory, copied *)
  fun copyFiles (src, dst) =
    (mkdirs dst; List.app (fn n => let val s = src ^ "/" ^ n in if isDir s then () else write (dst ^ "/" ^ n, read s) end) (entries src))

  (* ---- running rhc and programs ---- *)

  fun level2 e = setEnv ("RUNE_LINT", "2") (unsetEnv ["RHC_STORE"] e)

  (* rhc over the farm in d: its status, what it printed in LOG.out and LOG.err *)
  fun rhcIn (d, share, args, log) =
    execEnv level2
      {cmd = [fromRoot "bin/runevm", fromRoot "bin/rhc.rbc", "--share", share] @ args, dir = SOME d, stdin = "",
       stdout = log ^ ".out", stderr = log ^ ".err", timeout = 900}

  fun status n = "status " ^ Int.toString n ^ "\n"

  (* what a run said: its standard output, its standard error marked, its status *)
  fun said (log, n) =
    read (log ^ ".out") ^ String.concat (List.map (fn l => "stderr: " ^ l ^ "\n") (lines (read (log ^ ".err")))) ^ status n

  fun ways d =
    if exists (d ^ "/ways") then lines (read (d ^ "/ways"))
    else ["-O0", "-O1", "-O2", "-O1 --target=stack", "units -O1", "interp"]

  fun tagOf way = String.map (fn c => if Char.isAlphaNum c orelse c = #"-" orelse c = #"=" then c else #"_") way

  (* a way's runs: what each said, two of a compiled program, one of the
     interpreter's *)
  fun runWay (d, share, way) =
    let
      val tag = tagOf way
      val flags = String.tokens Char.isSpace way
      val lang = "--language=haskell2010"
      fun runs (prog, vm) =
        List.map (fn i => let val log = d ^ "/" ^ tag ^ ".run" ^ Int.toString i
                              val n = exec {cmd = [fromRoot ("bin/" ^ vm), prog], dir = SOME d, stdin = "", stdout = log ^ ".out",
                                            stderr = log ^ ".err", timeout = 600}
                          in said (log, n) end)
          [1, 2]
      fun compiled (args, vm) =
        let
          val prog = d ^ "/" ^ tag ^ ".rbc"
          val log = d ^ "/" ^ tag ^ ".compile"
          val n = rhcIn (d, share, [lang] @ args @ ["Main.hs", "-o", prog], log)
        in
          if n <> 0 then ["compile: " ^ read (log ^ ".out") ^ read (log ^ ".err") ^ status n] else runs (prog, vm)
        end
    in
      case flags of
        "interp" :: rest => let val log = d ^ "/" ^ tag in [said (log, rhcIn (d, share, [lang] @ rest @ ["Main.hs"], log))] end
      | "units" :: rest => compiled (["--store", d ^ "/store"] @ rest, "runevm")
      | _ => compiled (["--whole", "--no-store"] @ flags,
                       if List.exists (fn f => f = "--target=stack") flags then "runevm-stack" else "runevm")
    end

  (* ---- the programs ---- *)

  fun namesIn sub =
    let val d = fromRoot (dir ^ "/" ^ sub)
    in List.filter (fn c => exists (d ^ "/" ^ c ^ "/Main.hs")) (sort (entries d)) end

  fun programOne name =
    let
      val src = fromRoot (dir ^ "/programs/" ^ name)
      val d = out ^ "/programs/" ^ name
      val share = d ^ "/share"
      val () = (rmTree d handle OS.SysErr _ => (); copyFiles (src, d); farm share)
      val expected = src ^ "/expected"
      val results = List.map (fn w => (w, runWay (d, share, w))) (ways d)
    in
      if accepting then (case results of (_, s :: _) :: _ => write (expected, s) | _ => ())
      else
        List.app (fn (w, ss) =>
                    List.app (fn s =>
                                if s = read expected then ()
                                else
                                  (write (d ^ "/" ^ tagOf w ^ ".said", s);
                                   fail ("hs/ffi/programs/" ^ name ^ " (" ^ w ^ "): not what `expected` says: " ^
                                         difference (d ^ "/" ^ tagOf w ^ ".said", expected))))
                      ss)
          results
    end

  (* ---- the refusals ---- *)

  fun refusedOne name =
    let
      val src = fromRoot (dir ^ "/refused/" ^ name)
      val d = out ^ "/refused/" ^ name
      (* a case with a file `plain` is compiled over share/rhc alone, the
         library's own Data.Int and Data.Word, without the sliver *)
      val plain = exists (src ^ "/plain")
      val share = if plain then fromRoot "share/rhc" else d ^ "/share"
      val () = (rmTree d handle OS.SysErr _ => (); copyFiles (src, d); if plain then () else farm share)
      val flags = if exists (d ^ "/flags") then String.tokens Char.isSpace (read (d ^ "/flags")) else ["--language=haskell2010"]
      fun way (args, log) =
        let val n = rhcIn (d, share, flags @ args @ ["Main.hs", "-o", d ^ "/" ^ log ^ ".rbc"], d ^ "/" ^ log)
        in read (d ^ "/" ^ log ^ ".out") ^ read (d ^ "/" ^ log ^ ".err") ^ status n end
      val units = way (["--store", d ^ "/store"], "units")
      val whole = way (["--whole", "--no-store"], "whole")
      val () = (write (d ^ "/units.said", units); write (d ^ "/whole.said", whole))
      val expected = src ^ "/expected"
    in
      if accepting then write (expected, units)
      else if units <> read expected then
        fail ("hs/ffi/refused/" ^ name ^ ": by units, not what `expected` says: " ^ difference (d ^ "/units.said", expected))
      else if whole <> units then
        fail ("hs/ffi/refused/" ^ name ^ ": --whole prints otherwise than by units: " ^
              difference (d ^ "/whole.said", d ^ "/units.said"))
      else if String.isSuffix "status 0\n" units then fail ("hs/ffi/refused/" ^ name ^ ": rhc accepted it")
      else ()
    end

  (* ---- the end of a program with finalizers ---- *)

  (* RhcDesugar.atExit's criterion (the haskell2010 roadmap's D30, M16):
     Core's main runs the program's under rtMain exactly where the
     program's modules include Foreign.ForeignPtr, which each program of
     tests/hs/ffi/ending says in its file `ending`, yes or no: its Core,
     by units and `--whole`, with no store, names rtMain or not; its
     bytecode by units with no store, into a store of its own, and again
     from that store (the link taken) are the same bytes; and the program
     run, from the store and `--whole`, prints its `expected` *)
  fun endingOne name =
    let
      val src = fromRoot (dir ^ "/ending/" ^ name)
      val d = out ^ "/ending/" ^ name
      val share = d ^ "/share"
      val () = (rmTree d handle OS.SysErr _ => (); copyFiles (src, d); farm share)
      val lang = "--language=haskell2010"
      val job = "hs/ffi/ending/" ^ name ^ ": "
      fun compile (args, tag) =
        let val n = rhcIn (d, share, [lang] @ args @ ["Main.hs", "-o", d ^ "/" ^ tag ^ ".rbc"], d ^ "/" ^ tag)
        in
          if n <> 0 then NONE
          else
            let val i = BinIO.openIn (d ^ "/" ^ tag ^ ".rbc")
            in SOME (Byte.bytesToString (BinIO.inputAll i)) before BinIO.closeIn i end
        end
      val wants = String.isPrefix "yes" (read (src ^ "/ending"))
      (* its Core after the desugaring, by units and whole: whether it
         names rtMain *)
      fun dump (args, tag) =
        let
          val n = rhcIn (d, share, [lang, "--no-store"] @ args @ ["--desugar-only", "--dump-after=desugar", "Main.hs", "-o",
                                                                   d ^ "/" ^ tag ^ ".rbc"],
                         d ^ "/" ^ tag)
        in
          if n <> 0 then NONE else SOME (String.isSubstring "PreludeRuntime2010.rtMain" (read (d ^ "/" ^ tag ^ ".out")))
        end
      val dumps = [("by units", "core", dump ([], "core")), ("whole", "corewhole", dump (["--whole"], "corewhole"))]
      val noStore = compile (["--no-store"], "nostore")
      val cold = compile (["--store", d ^ "/store"], "cold")
      val warm = compile (["--store", d ^ "/store", "--show-units"], "warm")
      val whole = compile (["--whole", "--no-store"], "whole")
      (* the program run from `tag`.rbc, what it says against `expected` *)
      fun run tag =
        let
          val log = d ^ "/run" ^ tag
          val n = exec {cmd = [fromRoot "bin/runevm", d ^ "/" ^ tag ^ ".rbc"], dir = SOME d, stdin = "", stdout = log ^ ".out",
                        stderr = log ^ ".err", timeout = 600}
          val s = said (log, n)
          val expected = src ^ "/expected"
        in
          if accepting then write (expected, s)
          else if s = read expected then ()
          else (write (log ^ ".said", s); fail (job ^ tag ^ ".rbc: not what `expected` says: " ^ difference (log ^ ".said", expected)))
        end
      (* whether each dump names rtMain as `ending` says, a failure said
         where one does not *)
      fun checkDumps [] = true
        | checkDumps ((how, tag, NONE) :: _) =
            (fail (job ^ "its Core " ^ how ^ " is not made: " ^ read (d ^ "/" ^ tag ^ ".err")); false)
        | checkDumps ((how, _, SOME hooked) :: rest) =
            if hooked <> wants then
              (fail (job ^ "its Core " ^ how ^ (if hooked then " names" else " does not name") ^
                     " rtMain, where its `ending` says " ^ (if wants then "yes" else "no"));
               false)
            else checkDumps rest
    in
      if not (checkDumps dumps) then ()
      else
        case (noStore, cold, warm, whole) of
          (SOME a, SOME b, SOME c, SOME _) =>
            if a <> b then fail (job ^ "its bytecode into a store is not the one with no store")
            else if c <> a then fail (job ^ "its bytecode from the store is not the one with no store")
            else if not (String.isSubstring "rhc: link: taken" (read (d ^ "/warm.err"))) then
              fail (job ^ "the second compile into the store did not take the link: " ^ read (d ^ "/warm.err"))
            else (run "warm"; run "whole")
        | _ => fail (job ^ "a compile is refused: " ^ read (d ^ "/nostore.err") ^ read (d ^ "/cold.err") ^
                     read (d ^ "/warm.err") ^ read (d ^ "/whole.err"))
    end

  (* ---- the cost of a call ---- *)

  (* E10's marginal figures of a pure import's call over Haskell's own
     `abs`, at -O2 (results/E10/out/units.log:36-42), for 100,000 calls *)
  val budget = {instructions = 14660000, bytes = 34400000, objects = 1900000}

  fun costOne () =
    let
      val src = fromRoot (dir ^ "/cost")
      val d = out ^ "/cost"
      val share = d ^ "/share"
      val () = (rmTree d handle OS.SysErr _ => (); copyFiles (src, d); farm share)
      val prog = d ^ "/cost.rbc"
      val n = rhcIn (d, share, ["--language=haskell2010", "--whole", "--no-store", "-O2", "Main.hs", "-o", prog], d ^ "/compile")
      (* `runevm: count: I instructions, B bytes, O objects` *)
      fun count (part, k) =
        let
          val log = d ^ "/" ^ part ^ Int.toString k
          val _ = exec {cmd = [fromRoot "bin/runevm", "--count", prog, part, Int.toString k], dir = SOME d, stdin = "",
                        stdout = log ^ ".out", stderr = log ^ ".err", timeout = 600}
          val ns = List.mapPartial Int.fromString (String.tokens (fn c => not (Char.isDigit c)) (countOf (log ^ ".err")))
        in
          case ns of [i, b, n] => SOME (i, b, n) | _ => NONE
        end
      fun marginal part =
        case (count (part, 100000), count (part, 200000)) of
          (SOME (i1, b1, o1), SOME (i2, b2, o2)) => SOME (i2 - i1, b2 - b1, o2 - o1)
        | _ => NONE
    in
      if n <> 0 then fail ("hs/ffi/cost: Cost.hs is refused: " ^ read (d ^ "/compile.err"))
      else
        case (marginal "pure", marginal "haskell") of
          (SOME (ip, bp, np), SOME (ih, bh, nh)) =>
            let
              val (i, b, n) = (ip - ih, bp - bh, np - nh)
              val text = "100,000 calls over Haskell's abs: " ^ Int.toString i ^ " instructions, " ^ Int.toString b ^
                         " bytes, " ^ Int.toString n ^ " objects"
            in
              write (d ^ "/marginal", text ^ "\n");
              if i > #instructions budget orelse b > #bytes budget orelse n > #objects budget then
                fail ("hs/ffi/cost: " ^ text ^ ", over E10's " ^ Int.toString (#instructions budget) ^ ", " ^
                      Int.toString (#bytes budget) ^ " and " ^ Int.toString (#objects budget))
              else ()
            end
        | _ => fail "hs/ffi/cost: runevm --count printed no count"
    end

  (* ---- the tree ---- *)

  (* rhc's foreign imports test rhc and the VM's foreign calls *)
  val components = ["component:rhc", "component:ffi"]

  fun tree () =
    let
      fun tagged tags t = List.foldl (fn (tag, t) => Test.tag tag t) t tags
      val programs = List.map (fn p => Tools.job ("programs/" ^ p, ["hs-ffi-program", p], [], 700, 2400)) (namesIn "programs")
      val refused = List.map (fn p => Tools.job ("refused/" ^ p, ["hs-ffi-refused", p], [], 600, 900)) (namesIn "refused")
      val cost = Tools.job ("cost", ["hs-ffi-cost"], [], 600, 1200)
      val ending = List.map (fn p => Tools.job ("ending/" ^ p, ["hs-ffi-ending", p], [], 600, 1800)) (namesIn "ending")
      (* pending, as the 2010 suites' programs are, until bin/rhc checks a
         2010 Main *)
      fun held t = case HsConformance.language2010 () of SOME why => Test.pending why t | NONE => t
    in
      tagged (["hs"] @ components)
        ((Test.requires ["ffi-runtime"] o Test.needs ["bin/rhc", "bin/runevm", "bin/runevm-stack"])
           (Test.describe "hs/ffi" (List.map (held o tagged ["check"]) (programs @ refused @ ending @ [cost]))))
    end

  fun command args =
    case args of
      ["hs-ffi-program", name] => SOME (fn () => programOne name)
    | ["hs-ffi-refused", name] => SOME (fn () => refusedOne name)
    | ["hs-ffi-ending", name] => SOME (fn () => endingOne name)
    | ["hs-ffi-cost"] => SOME costOne
    | _ => NONE
end
