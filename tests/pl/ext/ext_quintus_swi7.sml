(* libraries: test/unit *)
(* Differential & isolation test suite for Milestone M17:
   --strict-iso gating, --modules=quintus, --ext=swi-strings,
   --ext=swi-dicts, and --ext=rationals.

   Verifies WamInterp == Compiled .rbc (runevm Tier 2 + representative
   runevm-stack) == live /usr/bin/swipl (SWI-Prolog 9.0.4). *)
structure ExtQuintusSwi7Test =
struct
  val check = Expect.that
  val eqStr = Expect.eq (fn s => s)

  fun fileExists (p : string) : bool =
    (OS.FileSys.access (p, [OS.FileSys.A_READ])) handle OS.SysErr _ => false

  fun readFile (p : string) : string =
    let val ins = TextIO.openIn p in
      TextIO.inputAll ins before TextIO.closeIn ins
    end

  fun writeFile (p : string, content : string) : unit =
    let val outs = TextIO.openOut p in
      TextIO.output (outs, content);
      TextIO.closeOut outs
    end

  fun shellQuote (s : string) : string =
    let
      fun esc #"'" = "'\\''"
        | esc c = String.str c
    in
      "'" ^ String.translate esc s ^ "'"
    end

  fun contains (hay : string, needle : string) : bool =
    let
      val nh = String.size hay
      val nn = String.size needle
      fun go i =
        if i + nn > nh then false
        else if String.substring (hay, i, nn) = needle then true
        else go (i + 1)
    in
      nn = 0 orelse go 0
    end

  fun mkTempDir (tag : string) : string =
    let
      val base = OS.FileSys.tmpName () ^ "." ^ tag
      val () = (OS.FileSys.remove base) handle OS.SysErr _ => ()
      val () = OS.FileSys.mkDir base
    in
      base
    end

  fun rmTree (dir : string) : unit =
    ignore (OS.Process.system ("rm -rf " ^ shellQuote dir))

  fun withTempDir (tag : string) (f : string -> unit) : unit =
    let val dir = mkTempDir tag in
      (f dir before rmTree dir) handle e => (rmTree dir; raise e)
    end

  fun runCmd (cmd : string, dir : string) : {ok : bool, stdout : string, stderr : string} =
    let
      val outF = OS.Path.joinDirFile {dir = dir, file = "stdout.txt"}
      val errF = OS.Path.joinDirFile {dir = dir, file = "stderr.txt"}
      val full = cmd ^ " > " ^ shellQuote outF ^ " 2> " ^ shellQuote errF
      val st = OS.Process.system full
      val outS = if fileExists outF then readFile outF else ""
      val errS = if fileExists errF then readFile errF else ""
    in
      {ok = OS.Process.isSuccess st, stdout = outS, stderr = errS}
    end

  fun runRprolog (dir : string, args : string list) : {ok : bool, stdout : string, stderr : string} =
    let
      val baseArgs = [
        "timeout", "30", "bin/runevm", "--heap-limit", "536870912",
        "bin/rprolog.rbc",
        "--share", "share/rprolog",
        "--support", "bin/rprolog.support.layer",
        "--snapshot", "bin/rprolog.layer",
        "--no-store"
      ]
      val cmd = String.concatWith " " (List.map shellQuote (baseArgs @ args))
    in
      runCmd (cmd, dir)
    end

  fun runCompiledReg (dir : string, rbc : string) : {ok : bool, stdout : string, stderr : string} =
    let
      val cmd = String.concatWith " "
        (List.map shellQuote ["timeout", "30", "bin/runevm", "--heap-limit", "536870912", rbc])
    in
      runCmd (cmd, dir)
    end

  fun runCompiledStack (dir : string, rbc : string) : {ok : bool, stdout : string, stderr : string} =
    let
      val cmd = String.concatWith " "
        (List.map shellQuote ["timeout", "30", "bin/runevm-stack", "--heap-limit", "536870912", rbc])
    in
      runCmd (cmd, dir)
    end

  fun runSwipl (dir : string, plFile : string, goal : string) : {ok : bool, stdout : string, stderr : string} =
    let
      val cmd = String.concatWith " "
        (List.map shellQuote ["timeout", "30", "/usr/bin/swipl", "-q", "-s", plFile, "-g", goal, "-t", "halt"])
    in
      runCmd (cmd, dir)
    end

  fun splitLines (s : string) : string list =
    List.filter (fn l => l <> "") (String.fields (fn c => c = #"\n") s)

  fun parseTaggedLines (s : string) : (string * string) list =
    let
      fun parseOne line =
        let
          val n = String.size line
          fun findColon i =
            if i + 1 >= n then NONE
            else if String.sub (line, i) = #":" andalso String.sub (line, i + 1) = #" " then SOME i
            else findColon (i + 1)
        in
          case findColon 0 of
            SOME i => (String.substring (line, 0, i), String.extract (line, i + 2, NONE))
          | NONE => ("<raw>", line)
        end
    in
      List.map parseOne (splitLines s)
    end

  fun lookupTag (k : string, kvs : (string * string) list) : string =
    case List.find (fn (k', _) => k' = k) kvs of
      SOME (_, v) => v
    | NONE => "<MISSING>"

  fun diffFixture (name : string, plFile : string, rplFlags : string list, checkStack : bool) : unit =
    withTempDir ("ext_m17_" ^ name) (fn dir =>
      let
        val swiRes = runSwipl (dir, plFile, "main")
        val () = check (name ^ ": swipl 9.0.4 exits 0 (" ^ #stderr swiRes ^ ")", #ok swiRes)
        val swiPairs = parseTaggedLines (#stdout swiRes)
        val () = check (name ^ ": swipl emitted cases", not (null swiPairs))

        val wamRes = runRprolog (dir, rplFlags @ [plFile, "-g", "main"])
        val () = check (name ^ ": WamInterp exits 0 (" ^ #stderr wamRes ^ ")", #ok wamRes)
        val wamPairs = parseTaggedLines (#stdout wamRes)

        val regRbc = OS.Path.joinDirFile {dir = dir, file = name ^ "_reg.rbc"}
        val cReg = runRprolog (dir, rplFlags @ [plFile, "-g", "main", "-o", regRbc])
        val () = check (name ^ ": compile registers exits 0 (" ^ #stderr cReg ^ ")", #ok cReg)
        val regRes =
          if #ok cReg then runCompiledReg (dir, regRbc)
          else {ok = false, stdout = "", stderr = "compile failed"}
        val () = check (name ^ ": runevm Tier 2 exits 0 (" ^ #stderr regRes ^ ")", #ok regRes)
        val regPairs = parseTaggedLines (#stdout regRes)

        val () =
          List.app (fn (tag, swiVal) =>
            let
              val wamVal = lookupTag (tag, wamPairs)
              val regVal = lookupTag (tag, regPairs)
            in
              eqStr (name ^ "." ^ tag ^ " [WamInterp == SWI 9.0.4]", swiVal, fn () => wamVal);
              eqStr (name ^ "." ^ tag ^ " [Compiled-Reg == SWI 9.0.4]", swiVal, fn () => regVal);
              eqStr (name ^ "." ^ tag ^ " [Compiled-Reg == WamInterp]", wamVal, fn () => regVal)
            end) swiPairs

        val () =
          if checkStack then
            let
              val stkRbc = OS.Path.joinDirFile {dir = dir, file = name ^ "_stk.rbc"}
              val cStk = runRprolog (dir, rplFlags @ ["--target=stack", plFile, "-g", "main", "-o", stkRbc])
              val () = check (name ^ ": compile stack exits 0 (" ^ #stderr cStk ^ ")", #ok cStk)
              val stkRes =
                if #ok cStk then runCompiledStack (dir, stkRbc)
                else {ok = false, stdout = "", stderr = "compile failed"}
              val () = check (name ^ ": runevm-stack exits 0 (" ^ #stderr stkRes ^ ")", #ok stkRes)
              val stkPairs = parseTaggedLines (#stdout stkRes)
            in
              List.app (fn (tag, swiVal) =>
                let
                  val wamVal = lookupTag (tag, wamPairs)
                  val stkVal = lookupTag (tag, stkPairs)
                in
                  eqStr (name ^ "." ^ tag ^ " [Compiled-Stack == SWI 9.0.4]", swiVal, fn () => stkVal);
                  eqStr (name ^ "." ^ tag ^ " [Compiled-Stack == WamInterp]", wamVal, fn () => stkVal)
                end) swiPairs
            end
          else ()
      in
        ()
      end)

  (* ---- 1. --strict-iso isolation ---- *)

  fun testStrictIsoIsolation () =
    withTempDir "ext_m17_strict" (fn dir =>
      let
        (* Double quotes must be ISO code list [97, 98, 99], in both WamInterp and compiled .rbc *)
        val dqPl = OS.Path.joinDirFile {dir = dir, file = "dq.pl"}
        val () = writeFile (dqPl, "main :- X = \"abc\", (X == [97, 98, 99] -> write(codes_ok) ; write(bad)), nl, halt.\n")
        val dqWam = runRprolog (dir, ["--strict-iso", dqPl, "-g", "main"])
        val () = check ("strict-iso: double_quotes defaults to codes [WamInterp]",
                        #ok dqWam andalso #stdout dqWam = "codes_ok\n")
        val dqRbc = OS.Path.joinDirFile {dir = dir, file = "dq.rbc"}
        val dqC = runRprolog (dir, ["--strict-iso", dqPl, "-g", "main", "-o", dqRbc])
        val () = check ("strict-iso: compile codes test exits 0", #ok dqC)
        val dqReg = if #ok dqC then runCompiledReg (dir, dqRbc) else {ok = false, stdout = "", stderr = ""}
        val () = check ("strict-iso: double_quotes defaults to codes [Compiled-Reg]",
                        #ok dqReg andalso #stdout dqReg = "codes_ok\n")

        (* set_prolog_flag(double_quotes, string) must throw domain_error *)
        val dqFlag = runRprolog (dir, ["--strict-iso", "-g", "set_prolog_flag(double_quotes, string), halt"])
        val () = check ("strict-iso: rejects double_quotes=string",
                        not (#ok dqFlag) andalso contains (#stderr dqFlag, "domain_error"))

        (* Dict literal syntax a{k:1} must be rejected *)
        val dictSyn = runRprolog (dir, ["--strict-iso", "-g", "X = a{k:1}, write(X), nl, halt"])
        val () = check ("strict-iso: rejects dict literal a{k:1}",
                        not (#ok dictSyn) andalso contains (#stderr dictSyn, "syntax_error"))

        (* Rational literal syntax 1r3 must be rejected *)
        val ratSyn = runRprolog (dir, ["--strict-iso", "-g", "X = 1r3, write(X), nl, halt"])
        val () = check ("strict-iso: rejects rational literal 1r3",
                        not (#ok ratSyn) andalso contains (#stderr ratSyn, "syntax_error"))

        (* Quintus :- module(m, [...]) and :- use_module(...) must be rejected *)
        val qmPl = OS.Path.joinDirFile {dir = dir, file = "qm.pl"}
        val () = writeFile (qmPl, ":- module(m, [p/1]).\np(1).\n")
        val qmRes = runRprolog (dir, ["--strict-iso", qmPl, "-g", "p(X), write(X), nl, halt"])
        val () = check ("strict-iso: rejects Quintus module/2",
                        not (#ok qmRes) andalso contains (#stderr qmRes, "permission_error"))

        val umPl = OS.Path.joinDirFile {dir = dir, file = "um.pl"}
        val () = writeFile (umPl, ":- use_module(library(lists)).\nrun :- append([1], [2], _).\n")
        val umRes = runRprolog (dir, ["--strict-iso", umPl, "-g", "run, halt"])
        val () = check ("strict-iso: rejects Quintus use_module/1",
                        not (#ok umRes) andalso contains (#stderr umRes, "permission_error"))

        (* CHR directive & rules must be rejected under --strict-iso *)
        val chrPl = OS.Path.joinDirFile {dir = dir, file = "chr_iso.pl"}
        val () = writeFile (chrPl, ":- chr_constraint c/1.\nc(1) <=> true.\n")
        val chrRes = runRprolog (dir, ["--strict-iso", chrPl, "-g", "c(1), halt"])
        val () = check ("strict-iso: rejects chr_constraint/1 and <=>", not (#ok chrRes))

        (* Tabling directive :- table(p/1) must be rejected under --strict-iso *)
        val tblPl = OS.Path.joinDirFile {dir = dir, file = "tbl_iso.pl"}
        val () = writeFile (tblPl, ":- table(p/1).\np(1).\n")
        val tblRes = runRprolog (dir, ["--strict-iso", tblPl, "-g", "p(X), write(X), nl, halt"])
        val () = check ("strict-iso: rejects :- table(p/1)", not (#ok tblRes))

        (* SWI extension predicates must NOT leak under --strict-iso *)
        val resetRes = runRprolog (dir, ["--strict-iso", "-g", "reset(true, _, C), write(C), nl, halt"])
        val () = check ("strict-iso: reset/3 throws existence_error (must not leak)",
                        not (#ok resetRes) andalso contains (#stderr resetRes, "existence_error"))

        val resetCallRes = runRprolog (dir, ["--strict-iso", "-g", "G = reset(true, _, C), call(G), write(C), nl, halt"])
        val () = check ("strict-iso: call(reset/3) throws existence_error (must not leak)",
                        not (#ok resetCallRes) andalso contains (#stderr resetCallRes, "existence_error"))

        val shiftRes = runRprolog (dir, ["--strict-iso", "-g", "shift(foo), halt"])
        val () = check ("strict-iso: shift/1 throws existence_error(procedure, ...) (not reset)",
                        not (#ok shiftRes) andalso contains (#stderr shiftRes, "procedure"))

        val attRes = runRprolog (dir, ["--strict-iso", "-g", "put_attr(_, m, 1), write(ok), nl, halt"])
        val () = check ("strict-iso: put_attr/3 throws existence_error (must not leak)",
                        not (#ok attRes) andalso contains (#stderr attRes, "existence_error"))

        val strPredRes = runRprolog (dir, ["--strict-iso", "-g", "string(\"abc\"), write(ok), nl, halt"])
        val () = check ("strict-iso: string/1 throws existence_error (must not leak)",
                        not (#ok strPredRes) andalso contains (#stderr strPredRes, "existence_error"))
      in
        ()
      end)

  (* ---- 2. --modules=quintus ---- *)

  fun testQuintusModules () =
    diffFixture ("quintus", "tests/pl/ext/quintus_swi7/q_main.pl", ["--modules=quintus"], true)

  (* ---- 3. --ext=swi-strings ---- *)

  fun testSwiStrings () =
    diffFixture ("swi_strings", "tests/pl/ext/quintus_swi7/swi_strings.pl", ["--ext=swi-strings"], true)

  (* ---- 4. --ext=swi-dicts ---- *)

  fun testSwiDicts () =
    diffFixture ("swi_dicts", "tests/pl/ext/quintus_swi7/swi_dicts.pl", ["--ext=swi-dicts"], false)

  (* ---- 5. --ext=rationals ---- *)

  fun testRationals () =
    diffFixture ("rationals", "tests/pl/ext/quintus_swi7/swi_rationals.pl", ["--ext=rationals"], true)

  val tests =
    Test.describe "pl/ext/quintus_swi7" [
      Test.it "strict-iso-isolation" testStrictIsoIsolation,
      Test.it "quintus-modules" testQuintusModules,
      Test.it "swi-strings" testSwiStrings,
      Test.it "swi-dicts" testSwiDicts,
      Test.it "rationals" testRationals
    ]
end

structure ExtQuintusSwi7Main = Main (struct val name = "pl/ext/quintus_swi7" val tests = ExtQuintusSwi7Test.tests end)
val () = ExtQuintusSwi7Main.main ()
