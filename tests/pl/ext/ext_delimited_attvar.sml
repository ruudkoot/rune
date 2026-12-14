(* libraries: test/unit *)
(* Differential test suite for Milestones M18 (delimited continuations:
   reset/3, shift/1, forward-trail replay, direct-style shift-freedom
   soundness at -O0 and -O2) and M19 (attributed variables & library(coroutining):
   put_attr/3, get_attr/3, del_attr/2, get_attrs/2, put_attrs/2, del_attrs/1,
   attvar/1, attr_unify_hook/2, copy_term/3, attribute_goals//1,
   project_attributes/2, dif/2, freeze/2, frozen/2, when/2).

   Verifies WamInterp == Compiled .rbc (runevm Tier 2 + representative
   runevm-stack) == live /usr/bin/swipl (SWI-Prolog 9.0.4). *)
structure ExtDelimitedAttvarTest =
struct
  val check = Expect.that
  val eqStr = Expect.eq (fn s => s)

  fun fileExists (p : string) : bool =
    (OS.FileSys.access (p, [OS.FileSys.A_READ])) handle OS.SysErr _ => false

  fun readFile (p : string) : string =
    let val ins = TextIO.openIn p in
      TextIO.inputAll ins before TextIO.closeIn ins
    end

  fun shellQuote (s : string) : string =
    let
      fun esc #"'" = "'\\''"
        | esc c = String.str c
    in
      "'" ^ String.translate esc s ^ "'"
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

  fun diffFixture (name : string, swiPl : string, rplPl : string,
                   rplFlags : string list, checkStack : bool, checkOptLevels : bool) : unit =
    withTempDir ("ext_m18_19_" ^ name) (fn dir =>
      let
        val swiRes = runSwipl (dir, swiPl, "main")
        val () = check (name ^ ": swipl 9.0.4 exits 0 (" ^ #stderr swiRes ^ ")", #ok swiRes)
        val swiPairs = parseTaggedLines (#stdout swiRes)
        val () = check (name ^ ": swipl emitted cases", not (null swiPairs))

        val wamRes = runRprolog (dir, rplFlags @ [rplPl, "-g", "main"])
        val () = check (name ^ ": WamInterp exits 0 (" ^ #stderr wamRes ^ ")", #ok wamRes)
        val wamPairs = parseTaggedLines (#stdout wamRes)

        val regRbc = OS.Path.joinDirFile {dir = dir, file = name ^ "_reg.rbc"}
        val cReg = runRprolog (dir, rplFlags @ ["-O2", rplPl, "-g", "main", "-o", regRbc])
        val () = check (name ^ ": compile registers -O2 exits 0 (" ^ #stderr cReg ^ ")", #ok cReg)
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
          if checkOptLevels then
            let
              val o0Rbc = OS.Path.joinDirFile {dir = dir, file = name ^ "_o0.rbc"}
              val cO0 = runRprolog (dir, rplFlags @ ["-O0", "--no-direct", rplPl, "-g", "main", "-o", o0Rbc])
              val () = check (name ^ ": compile -O0 --no-direct exits 0 (" ^ #stderr cO0 ^ ")", #ok cO0)
              val o0Res =
                if #ok cO0 then runCompiledReg (dir, o0Rbc)
                else {ok = false, stdout = "", stderr = "compile failed"}
              val () = check (name ^ ": runevm -O0 exits 0 (" ^ #stderr o0Res ^ ")", #ok o0Res)
            in
              eqStr (name ^ " [Compiled -O0 == Compiled -O2]", #stdout o0Res, fn () => #stdout regRes)
            end
          else ()

        val () =
          if checkStack then
            let
              val stkRbc = OS.Path.joinDirFile {dir = dir, file = name ^ "_stk.rbc"}
              val cStk = runRprolog (dir, rplFlags @ ["--target=stack", rplPl, "-g", "main", "-o", stkRbc])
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

  fun testDelimitedContinuations () =
    diffFixture (
      "delimited",
      "tests/pl/ext/delimited_attvar/delimited.pl",
      "tests/pl/ext/delimited_attvar/delimited.pl",
      ["--ext=delimited"],
      true,
      true
    )

  fun testAttributedVariables () =
    diffFixture (
      "attvar",
      "tests/pl/ext/delimited_attvar/attvar_test.pl",
      "tests/pl/ext/delimited_attvar/attvar_test.pl",
      ["--modules=quintus", "--ext=attvar"],
      true,
      false
    )

  fun testCoroutining () =
    diffFixture (
      "coroutining",
      "tests/pl/ext/delimited_attvar/coro_swi.pl",
      "tests/pl/ext/delimited_attvar/coro_rpl.pl",
      ["--modules=quintus", "--ext=attvar"],
      true,
      false
    )

  val tests =
    Test.describe "pl/ext/delimited_attvar" [
      Test.it "delimited-continuations" testDelimitedContinuations,
      Test.it "attributed-variables" testAttributedVariables,
      Test.it "coroutining-library" testCoroutining
    ]
end

structure ExtDelimitedAttvarMain = Main (struct val name = "pl/ext/delimited_attvar" val tests = ExtDelimitedAttvarTest.tests end)
val () = ExtDelimitedAttvarMain.main ()
