(* The foreign function interface of Haskell 2010 (the Report's chapter 8;
   the haskell2010 roadmap's M15, D27, D31, D32 and D33): foreign imports
   compiled to Core's CorePrimFfi over Rune's `foreign`, and run on both VMs
   and on Core's interpreter.

   Each program is compiled with `--language=haskell2010` over a farm of
   share/rhc with tests/hs/ffi/share laid over it: the test's sliver of
   Foreign.* (FfiSliver, E10's prototype's), C's strings, which M16c
   replaces, over the library's Foreign.Ptr, Foreign.Storable and
   Foreign.Marshal.Alloc (M16a) and Foreign.C.Types (M16b).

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
     Word64's among them (Wide), pointers as addresses (Gaps, FarPeek), and
     chapter 8's strlen and sin over Foreign.C.Types (Report8), and
     Foreign.C.Error's guards and their retries over errno set through
     glibc's pointer to it (Errno). A program's `requires`, if it has one,
     names the capabilities it runs only where the host has: Errno's
     `linux`, since __errno_location is Linux's C libraries' name alone.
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
   - `hs/ffi/profiles/sizes/P`, for each profile --ffi-profile names (M16b):
     tests/hs/ffi/profiles/Sizes on Core's interpreter by bin/rhc under P,
     each C type's size, alignment, signedness and bounds and Storable's
     that differ between targets, StablePtr's among them, held to
     ffi/targets's facts of P's layout
     and to the layout's `LAYOUT.expected`; native's layout the one whose
     facts are the host's (RuneForeign.abiFacts), and where none is, rhc
     refuses Foreign.C.Types naming --ffi-profile.
   - `hs/ffi/profiles/snapshot`: Plain, a 2010 program of no Foreign.*,
     compiled with no store under no profile named, native, linux32 and
     ppc64, takes every unit of the library from bin/rhc's snapshot and
     compiles to the same bytes each time; `--ffi-profile=sparc` is refused.
   - `hs/ffi/profiles/store`: Sizes compiled into one store under native
     (where the host has a layout), linux32 and windows64 in turn, twice,
     each compile's bytes its profile's with no store, every unit taken the
     second time round, and two layouts' bytes different: no unit's
     configuration names the profile, and ForeignProfile's text keeps the
     units that read it apart.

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

  (* ---- the C ABI's profiles (M16b) ---- *)

  (* --ffi-profile's names, each a layout of ffi/targets, but native, the
     host's *)
  val profiles =
    [("native", NONE), ("linux32", SOME "linux-x86"), ("windows32", SOME "windows-x86"),
     ("windows64", SOME "windows-x86_64"), ("aarch64", SOME "linux-aarch64"), ("ppc64", SOME "linux-ppc64")]
  val layouts = ["linux-x86_64", "linux-x86", "windows-x86", "windows-x86_64", "linux-aarch64", "linux-ppc64"]

  fun bytesOf p = (let val i = BinIO.openIn p in Byte.bytesToString (BinIO.inputAll i) before BinIO.closeIn i end)
                  handle IO.Io _ => ""

  (* bin/rhc, the snapshot's, on a 2010 program in d *)
  fun binRhc (d, args, log) =
    execEnv level2
      {cmd = [fromRoot "bin/rhc", "--language=haskell2010"] @ args, dir = SOME d, stdin = "", stdout = log ^ ".out",
       stderr = log ^ ".err", timeout = 900}

  (* what --show-units said of each unit: its name and how it was had *)
  fun unitsSaid text =
    List.mapPartial (fn l => if String.isPrefix "rhc: unit " l
                             then case String.tokens (fn c => c = #" " orelse c = #",") (String.extract (l, 10, NONE)) of
                                    n :: how :: _ => SOME (String.substring (n, 0, size n - 1), how)
                                  | _ => NONE
                             else NONE)
      (lines text)

  fun isLibraryUnit n = List.exists (fn c => c = #":") (String.explode (hd (String.fields (fn c => c = #"+") n)))

  (* a layout's facts, ffi/targets/LAYOUT.json's: its architecture as
     RuneForeign.abiFacts names it, char's signedness, and each C type's
     width and alignment *)
  fun factsOf layout =
    let
      val file = "ffi/targets/" ^ layout ^ ".json"
      val root = Json.decode (read (fromRoot file))
      fun get k = case Json.member (k, root) of SOME v => v | NONE => raise Fail (file ^ ": no " ^ k)
      fun ints v =
        case v of Json.Object fs => List.mapPartial (fn (n, x) => Option.map (fn i => (n, i)) (Json.toInt x)) fs | _ => []
      val arch = case get "triple" of Json.String t => hd (String.fields (fn c => c = #"-") t) | _ => ""
    in
      {architecture = if arch = "i686" then "x86" else arch, charSigned = get "charSigned" = Json.Bool true,
       widths = ints (get "widths"), alignments = ints (get "alignments")}
    end

  (* native's layout: the one whose facts are the host's, by ffi/targets's
     own, apart from rhc's table; NONE where none is *)
  fun hostLayout () =
    let
      val {architecture, charSigned, scalars, ...} = RuneForeign.abiFacts ()
      fun fits l =
        let val f = factsOf l
        in
          #architecture f = architecture andalso #charSigned f = charSigned andalso
          List.all (fn {name, size, ...} => List.exists (fn (n, w) => n = name andalso w = size) (#widths f)) scalars
        end
    in
      List.find fits layouts
    end
    handle _ => NONE

  fun layoutOf p = case List.find (fn (n, _) => n = p) profiles of SOME (_, SOME l) => SOME l | _ => hostLayout ()

  (* each line of Sizes: its type's facts in ffi/targets, its signedness
     where C fixes it, CChar's the layout's char's *)
  val keys =
    [("CChar", "char"), ("CSChar", "char"), ("CUChar", "char"), ("CShort", "short"), ("CUShort", "short"),
     ("CInt", "int"), ("CUInt", "int"), ("CLong", "long"), ("CULong", "long"), ("CPtrdiff", "pointer"),
     ("CSize", "size"), ("CWchar", "wchar"), ("CSigAtomic", "int"), ("CLLong", "longLong"), ("CULLong", "longLong"),
     ("CIntPtr", "pointer"), ("CUIntPtr", "pointer"), ("CIntMax", "longLong"), ("CUIntMax", "longLong"),
     ("CFloat", "float"), ("CDouble", "double"), ("Ptr", "pointer"), ("FunPtr", "pointer"), ("StablePtr", "pointer"),
     ("IntPtr", "pointer"), ("WordPtr", "pointer"), ("Int64", "longLong"), ("Word64", "longLong"), ("Double", "double")]
  val signedTypes = ["CSChar", "CShort", "CInt", "CLong", "CPtrdiff", "CSigAtomic", "CLLong", "CIntPtr", "CIntMax",
                     "IntPtr", "CClock", "CTime"]
  val unsignedTypes = ["CUChar", "CUShort", "CUInt", "CULong", "CSize", "CULLong", "CUIntPtr", "CUIntMax", "WordPtr"]

  (* the lines of Sizes that are not as the layout's facts say *)
  fun againstFacts (layout, text) =
    let
      val f = factsOf layout
      fun fact (table, k) = Option.map #2 (List.find (fn (n, _) => n = k) table)
      val pointer = valOf (fact (#widths f, "pointer"))
      fun line l =
        case String.tokens Char.isSpace l of
          ["nullPtr", p] => if p = "0x" ^ CharVector.tabulate (2 * pointer, fn _ => #"0") then [] else [l]
        | name :: size :: align :: rest =>
            let
              val n = Int.fromString size
              val key = Option.map #2 (List.find (fn (t, _) => t = name) keys)
              val width = Option.mapPartial (fn k => fact (#widths f, k)) key
              val alignment = Option.mapPartial (fn k => fact (#alignments f, if k = "size" then "pointer" else k)) key
              val signed =
                if name = "CChar" then SOME (#charSigned f)
                else if List.exists (fn t => t = name) signedTypes then SOME true
                else if List.exists (fn t => t = name) unsignedTypes then SOME false
                else NONE
              val two = IntInf.pow (2, 8 * getOpt (n, 0) - (case rest of "signed" :: _ => 1 | _ => 0))
              fun ok (SOME x, SOME y) = x = y | ok _ = true
              val bounds =
                case rest of
                  ["signed", lo, hi] => IntInf.fromString lo = SOME (~ two) andalso IntInf.fromString hi = SOME (two - 1)
                | ["unsigned", lo, hi] => lo = "0" andalso IntInf.fromString hi = SOME (two - 1)
                | _ => true
              val sign = case (signed, rest) of
                           (SOME true, s :: _) => s = "signed"
                         | (SOME false, s :: _) => s = "unsigned"
                         | _ => true
            in
              if ok (n, width) andalso ok (Int.fromString align, alignment) andalso sign andalso bounds then [] else [l]
            end
        | _ => [l]
    in
      List.concat (List.map line (lines text))
    end

  (* `hs/ffi/profiles/sizes/P`: Sizes on Core's interpreter under the
     profile P, its lines held to ffi/targets's facts of P's layout and to
     the layout's `expected`; native's layout the host's, and where none
     is, refused by name *)
  fun sizesOne p =
    let
      val src = fromRoot (dir ^ "/profiles/Sizes")
      val d = out ^ "/profiles/sizes/" ^ p
      val () = (rmTree d handle OS.SysErr _ => (); mkdirs d; write (d ^ "/Main.hs", read (src ^ "/Main.hs")))
      val n = binRhc (d, ["--ffi-profile=" ^ p, "--no-store", "Main.hs"], d ^ "/run")
      val text = read (d ^ "/run.out")
      val job = "hs/ffi/profiles/sizes/" ^ p
    in
      case layoutOf p of
        NONE =>
          if n = 1 andalso String.isSubstring "--ffi-profile=P" (read (d ^ "/run.err")) then ()
          else fail (job ^ ": the host's facts are no layout's, and rhc does not refuse Foreign.C.Types by name: status " ^
                     Int.toString n ^ ", " ^ firstLine (d ^ "/run.err"))
      | SOME layout =>
          let val expected = src ^ "/" ^ layout ^ ".expected"
          in
            if n <> 0 then fail (job ^ ": status " ^ Int.toString n ^ ": " ^ firstLine (d ^ "/run.err"))
            else
              (case againstFacts (layout, text) of
                 [] => ()
               | ls => fail (job ^ ": not as ffi/targets/" ^ layout ^ ".json says: " ^ String.concatWith "; " ls);
               if accepting then write (expected, text)
               else if text = read expected then ()
               else fail (job ^ ": not what " ^ layout ^ ".expected says: " ^ difference (d ^ "/run.out", expected)))
          end
    end

  (* `hs/ffi/profiles/snapshot`: Plain, a 2010 program of no Foreign.*,
     compiled with no store under no profile named, native, linux32 and
     ppc64, takes every unit of the library from bin/rhc's snapshot and
     compiles to the same bytes each time; and a profile rhc does not know
     is refused by name *)
  fun snapshotOne () =
    let
      val d = out ^ "/profiles/snapshot"
      val () = (rmTree d handle OS.SysErr _ => (); copyFiles (fromRoot (dir ^ "/profiles/Plain"), d))
      val job = "hs/ffi/profiles/snapshot"
      fun compile (tag, flags) =
        let
          val n = binRhc (d, flags @ ["--no-store", "--show-units", "Main.hs", "-o", tag ^ ".rbc"], d ^ "/" ^ tag)
          val lib = List.filter (fn (u, _) => isLibraryUnit u) (unitsSaid (read (d ^ "/" ^ tag ^ ".err")))
        in
          if n <> 0 then (fail (job ^ " (" ^ tag ^ "): status " ^ Int.toString n ^ ": " ^ firstLine (d ^ "/" ^ tag ^ ".err")); NONE)
          else if null lib then (fail (job ^ " (" ^ tag ^ "): no unit of the library said"); NONE)
          else
            (List.app (fn (u, how) => if how = "taken" then () else fail (job ^ " (" ^ tag ^ "): the library's unit " ^ u ^ " is " ^ how))
               lib;
             SOME (bytesOf (d ^ "/" ^ tag ^ ".rbc")))
        end
      val ways = [("default", []), ("native", ["--ffi-profile=native"]), ("linux32", ["--ffi-profile=linux32"]),
                  ("ppc64", ["--ffi-profile=ppc64"])]
      val made = List.map (fn (tag, flags) => (tag, compile (tag, flags))) ways
      val bogus = binRhc (d, ["--ffi-profile=sparc", "--no-store", "Main.hs", "-o", "bogus.rbc"], d ^ "/bogus")
    in
      case made of
        (_, SOME first) :: rest =>
          List.app (fn (tag, SOME b) => if b = first then () else fail (job ^ " (" ^ tag ^ "): its bytes are not the default's")
                     | _ => ())
            rest
      | _ => ();
      if bogus = 1 andalso firstLine (d ^ "/bogus.err") = "rhc: --ffi-profile takes native, linux32, windows32, windows64, " ^
                                                         "aarch64, ppc64: sparc"
      then ()
      else fail (job ^ ": --ffi-profile=sparc: status " ^ Int.toString bogus ^ ", " ^ firstLine (d ^ "/bogus.err"))
    end

  (* `hs/ffi/profiles/store`: Sizes, of Foreign.C.Types, compiled into one
     store under native (where the host's facts are a layout's), linux32
     and windows64 in turn, twice: each compile's bytes are the profile's
     compile with no store, the second time round every unit taken; and
     two profiles of different layouts compile to different bytes, so
     that the text of ForeignProfile alone keeps their units apart *)
  fun storeOne () =
    let
      val d = out ^ "/profiles/store"
      val () = (rmTree d handle OS.SysErr _ => (); mkdirs d;
                write (d ^ "/Main.hs", read (fromRoot (dir ^ "/profiles/Sizes/Main.hs"))))
      val job = "hs/ffi/profiles/store"
      val ps = List.mapPartial (fn p => Option.map (fn l => (p, l)) (layoutOf p)) ["native", "linux32", "windows64"]
      fun compile (tag, p, store) =
        let val n = binRhc (d, ["--ffi-profile=" ^ p] @ store @ ["--show-units", "Main.hs", "-o", tag ^ ".rbc"], d ^ "/" ^ tag)
        in
          if n = 0 then SOME (bytesOf (d ^ "/" ^ tag ^ ".rbc"), unitsSaid (read (d ^ "/" ^ tag ^ ".err")))
          else (fail (job ^ " (" ^ tag ^ "): status " ^ Int.toString n ^ ": " ^ firstLine (d ^ "/" ^ tag ^ ".err")); NONE)
        end
      val cold = List.map (fn (p, l) => (p, l, compile ("cold-" ^ p, p, ["--no-store"]))) ps
      val first = List.map (fn (p, _) => (p, compile ("warm1-" ^ p, p, ["--store", "st"]))) ps
      val second = List.map (fn (p, _) => (p, compile ("warm2-" ^ p, p, ["--store", "st"]))) ps
      fun bytes (p, xs) = case List.find (fn (q, _) => q = p) xs of SOME (_, SOME (b, _)) => SOME b | _ => NONE
    in
      List.app
        (fn (p, _, c) =>
           case c of
             SOME (b, _) =>
               (if bytes (p, first) = SOME b then () else fail (job ^ " (" ^ p ^ "): the first warm compile's bytes are not the cold one's");
                if bytes (p, second) = SOME b then () else fail (job ^ " (" ^ p ^ "): the second warm compile's bytes are not the cold one's"))
           | NONE => ())
        cold;
      List.app (fn (p, SOME (_, units)) =>
                     List.app (fn (u, how) => if how = "taken" then ()
                                              else fail (job ^ " (" ^ p ^ "): the second time round, the unit " ^ u ^ " is " ^ how))
                       units
                 | _ => ())
        second;
      List.app (fn (p, l, SOME (b, _)) =>
                     List.app (fn (q, m, SOME (c, _)) =>
                                    if String.< (p, q) andalso l <> m andalso b = c then
                                      fail (job ^ ": " ^ p ^ " and " ^ q ^ ", of different layouts, compile to the same bytes")
                                    else ()
                                | _ => ())
                       cold
                 | _ => ())
        cold
    end

  (* ---- the tree ---- *)

  (* what a program's `requires` may name: Errno reads errno through
     glibc's pointer to it, __errno_location, as Linux's C libraries name it *)
  val capabilities =
    [{name = "linux", probe = "test \"$(uname -s)\" = Linux",
      hint = "the program reads errno through __errno_location, Linux's C library's: it runs on Linux alone"}]

  (* rhc's foreign imports test rhc and the VM's foreign calls *)
  val components = ["component:rhc", "component:ffi"]

  fun tree () =
    let
      fun tagged tags t = List.foldl (fn (tag, t) => Test.tag tag t) t tags
      (* a program's `requires`, if any, the capabilities it runs only
         where the host has *)
      fun required p =
        let val f = fromRoot (dir ^ "/programs/" ^ p ^ "/requires")
        in if exists f then Test.requires (String.tokens Char.isSpace (read f)) else fn t => t end
      val programs =
        List.map (fn p => required p (Tools.job ("programs/" ^ p, ["hs-ffi-program", p], [], 700, 2400))) (namesIn "programs")
      val refused = List.map (fn p => Tools.job ("refused/" ^ p, ["hs-ffi-refused", p], [], 600, 900)) (namesIn "refused")
      val cost = Tools.job ("cost", ["hs-ffi-cost"], [], 600, 1200)
      val ending = List.map (fn p => Tools.job ("ending/" ^ p, ["hs-ffi-ending", p], [], 600, 1800)) (namesIn "ending")
      val sizes = List.map (fn (p, _) => Tools.job ("profiles/sizes/" ^ p, ["hs-ffi-sizes", p], [], 600, 900)) profiles
      val snapshot = Tools.job ("profiles/snapshot", ["hs-ffi-snapshot"], [], 600, 900)
      val store = Tools.job ("profiles/store", ["hs-ffi-store"], [], 600, 1800)
      (* pending, as the 2010 suites' programs are, until bin/rhc checks a
         2010 Main *)
      fun held t = case HsConformance.language2010 () of SOME why => Test.pending why t | NONE => t
    in
      tagged (["hs"] @ components)
        ((Test.requires ["ffi-runtime"] o Test.needs ["bin/rhc", "bin/runevm", "bin/runevm-stack"])
           (Test.describe "hs/ffi" (List.map (held o tagged ["check"])
                                      (programs @ refused @ ending @ [cost] @ sizes @ [snapshot, store]))))
    end

  fun command args =
    case args of
      ["hs-ffi-program", name] => SOME (fn () => programOne name)
    | ["hs-ffi-refused", name] => SOME (fn () => refusedOne name)
    | ["hs-ffi-ending", name] => SOME (fn () => endingOne name)
    | ["hs-ffi-cost"] => SOME costOne
    | ["hs-ffi-sizes", p] => SOME (fn () => sizesOne p)
    | ["hs-ffi-snapshot"] => SOME snapshotOne
    | ["hs-ffi-store"] => SOME storeOne
    | _ => NONE
end
