(* libraries: test/unit *)
(* Differential test suite for Milestone M20 (CHR omega_r):
   leq/2 (reflexivity, antisymmetry, idempotence, transitivity + history),
   gcd/1 (simpagation), primes/1 (sieve), union_find, bool (attributed
   variable wakeup), pragma passive, named rules, multi-headed rules,
   guard non-binding, find_chr_constraint/1, chr_show_store/1, and
   backtracking trail reversibility.

   Verifies WamInterp == Compiled .rbc (runevm Tier 2 + representative
   runevm-stack) == live /usr/bin/swipl (SWI-Prolog 9.0.4). *)
structure ExtChrTest =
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

  fun diffFixture (name : string, plFile : string, checkStack : bool) : unit =
    withTempDir ("ext_m20_" ^ name) (fn dir =>
      let
        val rplFlags = ["--modules=quintus", "--ext=chr,attvar"]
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

  fun testChrOrderAndMath () =
    diffFixture ("chr_order_math", "tests/pl/ext/chr/chr_order_math.pl", true)

  fun testChrUnionFindAndBool () =
    diffFixture ("chr_uf_bool", "tests/pl/ext/chr/chr_uf_bool.pl", true)

  fun testChrFeatures () =
    diffFixture ("chr_features", "tests/pl/ext/chr/chr_features.pl", false)

  val tests =
    Test.describe "pl/ext/chr" [
      Test.it "leq-gcd-primes" testChrOrderAndMath,
      Test.it "union-find-and-bool-wakeup" testChrUnionFindAndBool,
      Test.it "passive-multihead-guards-introspect" testChrFeatures
    ]
end

structure ExtChrMain = Main (struct val name = "pl/ext/chr" val tests = ExtChrTest.tests end)
val () = ExtChrMain.main ()
