(* libraries: test/unit unicode language/prolog *)
(* End-to-end integration tests for Milestones M10 (`rprolog` CLI driver) and
   M15 (separate compilation, `RprologStore`, `RprologIface`, `RprologUnits`,
   `--whole`, `--verify-store`, `--show-units`, `--snapshot`, `--prune-store`).

   Runs against the built `rprolog` bytecode (`RPROLOG_RBC`, `bin/rprolog.rbc`,
   or `build/test-rprolog.rbc`) under `bin/runevm --heap-limit 536870912`,
   testing both `WamInterp` execution and (when the frozen support layer is
   present) compiled `.rbc` equivalence and `--whole` vs cached byte-identity. *)
structure RprologDriverTest =
struct
  val check = Expect.that

  fun fileExists (p : string) : bool =
    (OS.FileSys.access (p, [OS.FileSys.A_READ])) handle OS.SysErr _ => false

  fun dirExists (p : string) : bool =
    (OS.FileSys.isDir p) handle OS.SysErr _ => false

  fun readFile (p : string) : string =
    let val ins = TextIO.openIn p in
      TextIO.inputAll ins before TextIO.closeIn ins
    end

  fun readBytes (p : string) : string =
    let val ins = BinIO.openIn p in
      Byte.bytesToString (BinIO.inputAll ins) before BinIO.closeIn ins
    end

  fun writeBytes (p : string, content : string) : unit =
    let val outs = BinIO.openOut p in
      BinIO.output (outs, Byte.stringToBytes content);
      BinIO.closeOut outs
    end

  fun corruptLastByte (p : string) : unit =
    let
      val s = readBytes p
      val n = String.size s
    in
      if n > 0 then
        let
          val last = Char.ord (String.sub (s, n - 1))
          val flipped = Char.chr ((last + 1) mod 256)
        in
          writeBytes (p, String.substring (s, 0, n - 1) ^ String.str flipped)
        end
      else ()
    end

  fun listStoreEntryFiles (dir : string) : string list =
    let
      fun walk (d, acc) =
        let
          val ds = OS.FileSys.openDir d
          fun loop a =
            case OS.FileSys.readDir ds of
              NONE => a
            | SOME name =>
                let val p = OS.Path.joinDirFile {dir = d, file = name} in
                  if (OS.FileSys.isDir p handle OS.SysErr _ => false) then
                    loop (walk (p, a))
                  else if name = "about" then
                    loop a
                  else
                    loop (p :: a)
                end
        in
          loop acc before OS.FileSys.closeDir ds
        end
        handle OS.SysErr _ => acc
    in
      walk (dir, [])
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

  fun findRprologRbc () : string =
    case OS.Process.getEnv "RPROLOG_RBC" of
      SOME p => p
    | NONE =>
        if fileExists "bin/rprolog.rbc" then "bin/rprolog.rbc"
        else if fileExists "build/test-rprolog.rbc" then "build/test-rprolog.rbc"
        else "bin/rprolog.rbc"

  fun findRunevm () : string =
    if fileExists "bin/runevm" then "bin/runevm" else "runevm"

  fun runCmd (cmd : string, dir : string) : {ok : bool, stdout : string, stderr : string} =
    let
      val outF = OS.Path.joinDirFile {dir = dir, file = "stdout.txt"}
      val errF = OS.Path.joinDirFile {dir = dir, file = "stderr.txt"}
      val full = "timeout 60 " ^ cmd ^ " > " ^ shellQuote outF ^ " 2> " ^ shellQuote errF
      val st = OS.Process.system full
      val outS = if fileExists outF then readFile outF else ""
      val errS = if fileExists errF then readFile errF else ""
    in
      {ok = OS.Process.isSuccess st, stdout = outS, stderr = errS}
    end

  fun runRprolog (dir : string, args : string list) : {ok : bool, stdout : string, stderr : string} =
    let
      val vm = findRunevm ()
      val rbc = findRprologRbc ()
      val cmd =
        String.concatWith " "
          ([shellQuote vm, "--heap-limit", "536870912", shellQuote rbc] @ List.map shellQuote args)
    in
      runCmd (cmd, dir)
    end

  fun findRunevmStack () : string =
    if fileExists "bin/runevm-stack" then "bin/runevm-stack" else "runevm-stack"

  fun runCompiledRbc (dir : string, rbcPath : string) : {ok : bool, stdout : string, stderr : string} =
    let
      val vm = findRunevm ()
      val cmd = String.concatWith " " [shellQuote vm, "--heap-limit", "536870912", shellQuote rbcPath]
    in
      runCmd (cmd, dir)
    end

  fun runCompiledRbcCount (dir : string, rbcPath : string) : {ok : bool, stdout : string, instrs : IntInf.int option} =
    let
      val vm = findRunevm ()
      val cmd = String.concatWith " " [shellQuote vm, "--heap-limit", "536870912", "--count", shellQuote rbcPath]
      val {ok, stdout, stderr} = runCmd (cmd, dir)
      fun parseCount s =
        let
          val lines = String.fields (fn c => c = #"\n") s
          fun scan [] = NONE
            | scan (ln :: rest) =
                if String.isPrefix "runevm: count: " ln then
                  let
                    val tail = String.extract (ln, String.size "runevm: count: ", NONE)
                    val tok = List.hd (String.tokens (fn c => c = #" ") tail) handle Empty => ""
                  in
                    IntInf.fromString tok
                  end
                else scan rest
        in
          scan lines
        end
    in
      {ok = ok, stdout = stdout, instrs = parseCount stderr}
    end

  fun runCompiledRbcStack (dir : string, rbcPath : string) : {ok : bool, stdout : string, stderr : string} =
    let
      val vm = findRunevmStack ()
      val cmd = String.concatWith " " [shellQuote vm, "--heap-limit", "536870912", shellQuote rbcPath]
    in
      runCmd (cmd, dir)
    end

  (* ---- 1. Administrative CLI flags and error handling ---- *)

  fun testAdminAndErrors () =
    let
      val dir = mkTempDir "rpl_admin"
    in
      (let
         val h = runRprolog (dir, ["--help"])
         val () = check ("--help exits 0", #ok h)
         val () = check ("--help mentions --all-solutions", contains (#stdout h, "--all-solutions"))
         val () = check ("--help mentions --verify-store", contains (#stdout h, "--verify-store"))

         val v = runRprolog (dir, ["--version"])
         val () = check ("--version exits 0", #ok v)
         val () = check ("--version prints rprolog", contains (#stdout v, "rprolog "))

         val id = runRprolog (dir, ["--identity"])
         val () = check ("--identity exits 0", #ok id)
         val () = check ("--identity non-empty", String.size (#stdout id) > 4)

         val bad = runRprolog (dir, ["--no-such-flag"])
         val () = check ("unknown flag exits non-zero", not (#ok bad))
         val () = check ("unknown flag reports error on stderr", contains (#stderr bad, "unknown option"))

         val badPl = OS.Path.joinDirFile {dir = dir, file = "bad.pl"}
         val () = writeFile (badPl, "foo(1, 2 :- bar.\n")
         val syn = runRprolog (dir, ["--no-store", "--parse-only", badPl])
         val () = check ("syntax error exits non-zero", not (#ok syn))
         val () = check ("syntax error reported", contains (#stderr syn, "syntax_error"))
       in
         ()
       end)
      before rmTree dir
    end

  (* ---- 2. Front-end inspection dumps and --read-wam ---- *)

  fun testFrontendDumpsAndReadWam () =
    let
      val dir = mkTempDir "rpl_dumps"
    in
      (let
         val srcF = OS.Path.joinDirFile {dir = dir, file = "app.pl"}
         val () = writeFile (srcF,
           "append([], Y, Y).\n\
           \append([H|T], Y, [H|R]) :- append(T, Y, R).\n")

         val po = runRprolog (dir, ["--parse-only", srcF])
         val () = check ("--parse-only exits 0", #ok po)

         val pr = runRprolog (dir, ["--print", srcF])
         val () = check ("--print exits 0", #ok pr)
         val () = check ("--print contains append", contains (#stdout pr, "append"))

         val pc = runRprolog (dir, ["--print-canonical", srcF])
         val () = check ("--print-canonical exits 0", #ok pc)
         val () = check ("--print-canonical uses canonical cons", contains (#stdout pc, "'.'("))

         val dt = runRprolog (dir, ["--dump-tokens", srcF])
         val () = check ("--dump-tokens exits 0", #ok dt)
         val () = check ("--dump-tokens mentions TokAtom", contains (#stdout dt, "append"))

         val da = runRprolog (dir, ["--dump-ast", srcF])
         val () = check ("--dump-ast exits 0", #ok da)
         val () = check ("--dump-ast mentions Clause", contains (#stdout da, "Clause"))

         val di = runRprolog (dir, ["--no-store", "--standalone", "--dump-iface", srcF])
         val () = check ("--dump-iface exits 0", #ok di)
         val () = check ("--dump-iface prints module user", contains (#stdout di, "module user"))

         val du = runRprolog (dir, ["--no-store", "--standalone", "--dump-usages", srcF])
         val () = check ("--dump-usages exits 0", #ok du)
         val () = check ("--dump-usages prints unit mod:user", contains (#stdout du, "unit mod:user"))

         val dw = runRprolog (dir, ["--no-store", "--standalone", "--lint=3", "--dump-wam", srcF,
                                    "-g", "append([1, 2], [3], R)"])
         val () = check ("--dump-wam --lint=3 exits 0", #ok dw)
         val () = check ("--dump-wam emits wam", contains (#stdout dw, "(wam\n"))

         val wamF = OS.Path.joinDirFile {dir = dir, file = "app.wam"}
         val () = writeFile (wamF, #stdout dw)
         val rw = runRprolog (dir, ["--standalone", "--read-wam", wamF])
         val () = check ("--read-wam executes dumped WAM", #ok rw)
         val () = check ("--read-wam standalone output exact", #stdout rw = "R = [1|[2|[3|[]]]].\n")

         val ds = runRprolog (dir, ["--no-store", "--standalone", "--dump-after=wam", "--pass-stats",
                                    srcF, "-g", "append([1], [2], R)"])
         val () = check ("--dump-after=wam --pass-stats exits 0", #ok ds)
         val () = check ("--dump-after=wam emits WAM dump", contains (#stdout ds, "(* after wam *)"))
         val () = check ("--pass-stats prints pass timings", contains (#stderr ds, "pass wam:"))

         val co = runRprolog (dir, ["--no-store", "--standalone", "--check-only", srcF])
         val () = check ("--check-only exits 0", #ok co)
         val () = check ("--check-only produces empty stdout", #stdout co = "")
       in
         ()
       end)
      before rmTree dir
    end

  (* ---- 3. WamInterp core execution, ISO arithmetic, occurs_check, unknown ---- *)

  fun testCoreExecution () =
    let
      val dir = mkTempDir "rpl_core"
    in
      (let
         val storeD = OS.Path.joinDirFile {dir = dir, file = "store"}
         val appF = OS.Path.joinDirFile {dir = dir, file = "list.pl"}
         val () = writeFile (appF,
           "append([], Y, Y).\n\
           \append([H|T], Y, [H|R]) :- append(T, Y, R).\n\
           \nrev([], []).\n\
           \nrev([H|T], R) :- nrev(T, RT), append(RT, [H], R).\n")

         val r1 = runRprolog (dir, ["--store", storeD, appF, "-g", "nrev([1, 2, 3, 4], R)"])
         val () = check ("nrev succeeds", #ok r1)
         val () = check ("nrev output exact", #stdout r1 = "R = [4, 3, 2, 1].\n")

         val rAll = runRprolog (dir, ["--store", storeD, appF, "-g", "append(A, B, [1, 2])", "--all-solutions"])
         val () = check ("append --all-solutions succeeds", #ok rAll)
         val () = check ("append --all-solutions exact",
                         #stdout rAll = "A = [], B = [1, 2] ;\nA = [1], B = [2] ;\nA = [1, 2], B = [] ;\nfalse.\n")

         val rNoDir = runRprolog (dir, ["--store", storeD, "--no-direct", appF,
                                        "-g", "append(A, B, [1, 2])", "--all-solutions"])
         val () = check ("--no-direct matches default output", #ok rNoDir andalso #stdout rNoDir = #stdout rAll)

         (* ISO arithmetic: 2 + 3 * 4, round(-0.5), 2^(-1) strict error *)
         val rArith1 = runRprolog (dir, ["--store", storeD, appF, "-g", "X is 2 + 3 * 4, Y is round(-0.5)"])
         val () = check ("ISO arithmetic succeeds", #ok rArith1)
         val () = check ("ISO arithmetic exact (X = 14, Y = 0)", #stdout rArith1 = "X = 14, Y = 0.\n")

         val rPowErr = runRprolog (dir, ["--store", storeD, appF, "-g", "X is 2 ^ (-1)"])
         val () = check ("2^(-1) strict ISO error exits non-zero", not (#ok rPowErr))
         val () = check ("2^(-1) reports type_error(float, 2)", contains (#stderr rPowErr, "type_error"))

         (* occurs_check modes *)
         val rOcFalse = runRprolog (dir, ["--store", storeD, "--occurs-check=false", appF,
                                          "-g", "X = f(X), \\+ acyclic_term(X)"])
         val () = check ("--occurs-check=false allows cyclic term", #ok rOcFalse)
         val () = check ("--occurs-check=false succeeds", contains (#stdout rOcFalse, "X = "))

         val rOcTrue = runRprolog (dir, ["--store", storeD, "--occurs-check=true", appF, "-g", "X = f(X)"])
         val () = check ("--occurs-check=true fails cleanly", #ok rOcTrue andalso #stdout rOcTrue = "false.\n")

         val rOcErr = runRprolog (dir, ["--store", storeD, "--occurs-check=error", appF, "-g", "X = f(X)"])
         val () = check ("--occurs-check=error throws error", not (#ok rOcErr))
         val () = check ("--occurs-check=error reports representation_error",
                         contains (#stderr rOcErr, "representation_error"))

         (* unknown modes *)
         val unkF = OS.Path.joinDirFile {dir = dir, file = "unk.pl"}
         val () = writeFile (unkF, "go :- no_such_pred(1).\n")
         val rUnkErr = runRprolog (dir, ["--store", storeD, "--unknown=error", unkF, "-g", "go"])
         val () = check ("--unknown=error throws existence_error",
                         not (#ok rUnkErr) andalso contains (#stderr rUnkErr, "existence_error"))
         val rUnkFail = runRprolog (dir, ["--store", storeD, "--unknown=fail", unkF, "-g", "go"])
         val () = check ("--unknown=fail fails cleanly", #ok rUnkFail andalso #stdout rUnkFail = "false.\n")

         (* initialization/1 + -g GOAL ordering *)
         val initF = OS.Path.joinDirFile {dir = dir, file = "init.pl"}
         val () = writeFile (initF,
           ":- initialization((write(boot_ok), nl)).\n\
           \ans(42).\n")
         val rInit = runRprolog (dir, ["--store", storeD, initF, "-g", "ans(X)"])
         val () = check ("initialization runs before -g GOAL",
                         #ok rInit andalso #stdout rInit = "boot_ok\nX = 42.\n")

         (* Step limit *)
         val loopF = OS.Path.joinDirFile {dir = dir, file = "loop.pl"}
         val () = writeFile (loopF, "inf :- inf.\n")
         val rStep = runRprolog (dir, ["--no-store", "--standalone", "--steps=200", loopF, "-g", "inf"])
         val () = check ("--steps stops runaway recursion",
                         not (#ok rStep) andalso contains (#stderr rStep, "step limit"))
       in
         ()
       end)
      before rmTree dir
    end

  (* ---- 4. Dynamic DB (Logical Update View), findall/3, and ISO DCGs ---- *)

  fun testDynamicAndDcg () =
    let
      val dir = mkTempDir "rpl_dyn_dcg"
    in
      (let
         val storeD = OS.Path.joinDirFile {dir = dir, file = "store"}
         val dynF = OS.Path.joinDirFile {dir = dir, file = "dyn.pl"}
         val () = writeFile (dynF,
           ":- dynamic(p/1).\n\
           \p(1).\n\
           \p(2).\n\
           \luv_test(Xs, Rem) :-\n\
           \    assertz(p(3)),\n\
           \    findall(X, (p(X), retract(p(X))), Xs),\n\
           \    findall(Y, p(Y), Rem).\n")

         val rDyn = runRprolog (dir, ["--store", storeD, dynF, "-g", "luv_test(Xs, Rem)"])
         val () = check ("dynamic LUV succeeds", #ok rDyn)
         val () = check ("dynamic LUV sees frozen [1, 2, 3] and leaves []",
                         #stdout rDyn = "Xs = [1, 2, 3], Rem = [].\n")

         val dcgF = OS.Path.joinDirFile {dir = dir, file = "dcg.pl"}
         val () = writeFile (dcgF,
           "as([]) --> [].\n\
           \as([a|T]) --> [a], as(T).\n")
         val rDcg = runRprolog (dir, ["--store", storeD, dcgF, "-g", "phrase(as(L), [a, a, a])"])
         val () = check ("ISO DCG phrase/2 succeeds", #ok rDcg)
         val () = check ("ISO DCG output exact", #stdout rDcg = "L = [a, a, a].\n")
       in
         ()
       end)
      before rmTree dir
    end

  (* ---- 5. ISO 13211-2 modules & --modules=quintus ---- *)

  fun testModules () =
    let
      val dir = mkTempDir "rpl_mods"
    in
      (let
         val storeD = OS.Path.joinDirFile {dir = dir, file = "store"}
         val isoF = OS.Path.joinDirFile {dir = dir, file = "iso_mod.pl"}
         val () = writeFile (isoF,
           ":- module(arith).\n\
           \:- export([dbl/2]).\n\
           \:- end_module(arith).\n\
           \:- body(arith).\n\
           \secret(99).\n\
           \dbl(X, Y) :- Y is X * 2.\n\
           \:- end_body(arith).\n")

         val rOk = runRprolog (dir, ["--store", storeD, isoF, "-g", "arith:dbl(6, Y)"])
         val () = check ("ISO 13211-2 exported call succeeds", #ok rOk andalso #stdout rOk = "Y = 12.\n")

         val rPriv = runRprolog (dir, ["--store", storeD, isoF, "-g", "arith:secret(Y)"])
         val () = check ("ISO 13211-2 private call rejected",
                         not (#ok rPriv) andalso contains (#stderr rPriv, "permission_error"))

         (* Quintus module rejected in strict ISO, accepted under --modules=quintus *)
         val qLib = OS.Path.joinDirFile {dir = dir, file = "helper.pl"}
         val () = writeFile (qLib,
           ":- module(helper, [triple/2]).\n\
           \triple(X, Y) :- Y is X * 3.\n")
         val qMain = OS.Path.joinDirFile {dir = dir, file = "main.pl"}
         val () = writeFile (qMain,
           ":- use_module(helper).\n\
           \:- use_module(library(lists)).\n\
           \run(R) :- triple(4, T), append([T], [1], R).\n")

         val rIsoRej = runRprolog (dir, ["--store", storeD, qMain, "-g", "run(R)"])
         val () = check ("Quintus use_module rejected in strict ISO",
                         not (#ok rIsoRej) andalso contains (#stderr rIsoRej, "permission_error"))

         val rQuintus = runRprolog (dir, ["--store", storeD, "--modules=quintus", qMain, "-g", "run(R)"])
         val () = check ("--modules=quintus succeeds", #ok rQuintus)
         val () = check ("--modules=quintus output exact", #stdout rQuintus = "R = [12, 1].\n")
       in
         ()
       end)
      before rmTree dir
    end

  (* ---- 6. SWI-Prolog parity extensions (--extensions=swi) ---- *)

  fun testSwiExtensions () =
    let
      val dir = mkTempDir "rpl_swi"
    in
      (let
         val storeD = OS.Path.joinDirFile {dir = dir, file = "store"}

         (* Delimited control reset/3 + shift/1 *)
         val delF = OS.Path.joinDirFile {dir = dir, file = "delim.pl"}
         val () = writeFile (delF,
           "gen :- shift(10), shift(20).\n\
           \collect(Goal, Vs) :-\n\
           \    reset(Goal, Ball, Cont),\n\
           \    (   Cont == 0\n\
           \    ->  Vs = []\n\
           \    ;   Vs = [Ball|Rest],\n\
           \        collect(call_continuation(Cont), Rest)\n\
           \    ).\n")
         val rDel = runRprolog (dir, ["--store", storeD, "--extensions=swi", delF,
                                      "-g", "collect(gen, Vs)"])
         val () = check ("reset/3 + shift/1 succeeds", #ok rDel)
         val () = check ("reset/3 + shift/1 collects [10, 20]", #stdout rDel = "Vs = [10, 20].\n")

         (* CLP(FD) *)
         val fdF = OS.Path.joinDirFile {dir = dir, file = "fd.pl"}
         val () = writeFile (fdF,
           ":- use_module(library(clpfd)).\n\
           \solve(X, Y) :- X in 1..4, Y in 1..4, X + Y #= 5, X #< Y, label([X, Y]).\n")
         val rFd = runRprolog (dir, ["--store", storeD, "--extensions=swi", fdF,
                                     "-g", "solve(X, Y)", "--all-solutions"])
         val () = check ("CLP(FD) succeeds", #ok rFd)
         val () = check ("CLP(FD) solutions exact",
                         #stdout rFd = "X = 1, Y = 4 ;\nX = 2, Y = 3 ;\nfalse.\n")

         (* CLP(B) *)
         val bF = OS.Path.joinDirFile {dir = dir, file = "clpb_test.pl"}
         val () = writeFile (bF,
           ":- use_module(library(clpb)).\n\
           \run(X, Y, T) :- sat(X * ~Y), taut(X + ~X, T).\n")
         val rB = runRprolog (dir, ["--store", storeD, "--extensions=swi", bF,
                                    "-g", "run(X, Y, T)"])
         val () = check ("CLP(B) succeeds", #ok rB)
         val () = check ("CLP(B) output exact", #stdout rB = "X = 1, Y = 0, T = 1.\n")

         (* CLP(Q) *)
         val qF = OS.Path.joinDirFile {dir = dir, file = "clpq_test.pl"}
         val () = writeFile (qF,
           ":- use_module(library(clpq)).\n\
           \run(X, Y) :- {X + Y = 10, X - Y = 2}.\n")
         val rQ = runRprolog (dir, ["--store", storeD, "--extensions=swi", qF,
                                    "-g", "run(X, Y)"])
         val () = check ("CLP(Q) succeeds", #ok rQ)
         val () = check ("CLP(Q) output exact", #stdout rQ = "X = 6, Y = 4.\n")

         (* SLG Tabling (ground queries over cyclic graph) *)
         val tblF = OS.Path.joinDirFile {dir = dir, file = "tbl.pl"}
         val () = writeFile (tblF,
           ":- table(path/2).\n\
           \edge(a, b).\n\
           \edge(b, c).\n\
           \edge(c, a).\n\
           \path(X, Y) :- edge(X, Y).\n\
           \path(X, Z) :- path(X, Y), edge(Y, Z).\n")
         val rTbl1 = runRprolog (dir, ["--store", storeD, "--extensions=swi", tblF, "-g", "path(a, c)"])
         val () = check ("SLG tabling terminates on cyclic path(a, c)",
                         #ok rTbl1 andalso #stdout rTbl1 = "true.\n")
         val rTbl2 = runRprolog (dir, ["--store", storeD, "--extensions=swi", tblF, "-g", "path(a, a)"])
         val () = check ("SLG tabling terminates on cyclic path(a, a)",
                         #ok rTbl2 andalso #stdout rTbl2 = "true.\n")
         val rTbl3 = runRprolog (dir, ["--store", storeD, "--extensions=swi", tblF, "-g", "path(a, d)"])
         val () = check ("SLG tabling rejects unreachable path(a, d)",
                         #ok rTbl3 andalso #stdout rTbl3 = "false.\n")

         (* SWI-7 strings, dicts, and rationals *)
         val rSwi7 = runRprolog (dir, ["--store", storeD, "--extensions=swi",
                                       "-g", "string_concat(\"foo\", \"bar\", S), get_dict(x, pt{x:10, y:20}, V), R is 1r3 + 1r6"])
         val () = check ("SWI-7 strings/dicts/rationals succeed", #ok rSwi7)
         val () = check ("SWI-7 strings/dicts/rationals exact",
                         #stdout rSwi7 = "S = \"foobar\", V = 10, R = 1r2.\n")

         (* CHR *)
         val chrF = OS.Path.joinDirFile {dir = dir, file = "chr_test.pl"}
         val () = writeFile (chrF,
           ":- chr_constraint leq/2.\n\
           \refl @ leq(X, X) <=> true.\n\
           \anti @ leq(X, Y), leq(Y, X) <=> X = Y.\n")
         val rChr = runRprolog (dir, ["--store", storeD, "--extensions=swi", chrF,
                                      "-g", "leq(A, B), leq(B, A), A = 7"])
         val () = check ("CHR antisymmetry rule fires", #ok rChr)
         val () = check ("CHR binds A = 7, B = 7", #stdout rChr = "A = 7, B = 7.\n")
       in
         ()
       end)
      before rmTree dir
    end

  (* ---- 7. Milestone M15: Store caching, snapshot, --verify-store, --whole, --prune-store ---- *)

  fun testStoreAndSnapshot () =
    let
      val dir = mkTempDir "rpl_store"
    in
      (let
         val storeD = OS.Path.joinDirFile {dir = dir, file = "store"}
         val modA = OS.Path.joinDirFile {dir = dir, file = "moda.pl"}
         val modB = OS.Path.joinDirFile {dir = dir, file = "modb.pl"}
         val () = writeFile (modA, ":- module(moda, [val_a/1]).\nval_a(10).\n")
         val () = writeFile (modB, ":- use_module(moda).\nval_b(Y) :- val_a(X), Y is X + 5.\n")

         (* Cold build into storeD *)
         val cold = runRprolog (dir, ["--store", storeD, "--modules=quintus", "--show-units",
                                      modB, "-g", "val_b(Y)"])
         val () = check ("cold store run succeeds", #ok cold andalso #stdout cold = "Y = 15.\n")
         val () = check ("cold run compiles units", contains (#stderr cold, "unit mod:moda: compiled"))

         (* Warm hit against storeD *)
         val warm = runRprolog (dir, ["--store", storeD, "--modules=quintus", "--show-units",
                                      modB, "-g", "val_b(Y)"])
         val () = check ("warm store run succeeds", #ok warm andalso #stdout warm = "Y = 15.\n")
         val () = check ("warm run caches moda", contains (#stderr warm, "unit mod:moda: cached"))
         val () = check ("warm run caches user", contains (#stderr warm, "unit mod:user: cached"))
         val () = check ("warm run caches iso/boot", contains (#stderr warm, "unit iso/boot: cached"))

         (* --verify-store confirms byte-identical entries *)
         val ver = runRprolog (dir, ["--store", storeD, "--modules=quintus", "--verify-store",
                                     modB, "-g", "val_b(Y)"])
         val () = check ("--verify-store passes", #ok ver andalso #stdout ver = "Y = 15.\n")

         (* Read-only --snapshot + --no-store hits snapshot *)
         val snap = runRprolog (dir, ["--no-store", "--snapshot", storeD, "--modules=quintus",
                                      "--show-units", modB, "-g", "val_b(Y)"])
         val () = check ("--snapshot --no-store succeeds", #ok snap andalso #stdout snap = "Y = 15.\n")
         val () = check ("--snapshot serves cached moda", contains (#stderr snap, "unit mod:moda: cached"))

         (* --whole matches warm WAM output byte-for-byte *)
         val wamWarm = runRprolog (dir, ["--store", storeD, "--modules=quintus", "--dump-wam",
                                         modB, "-g", "val_b(Y)"])
         val wamWhole = runRprolog (dir, ["--whole", "--modules=quintus", "--dump-wam",
                                          modB, "-g", "val_b(Y)"])
         val () = check ("--whole and warm store produce identical WAM",
                         #ok wamWarm andalso #ok wamWhole andalso #stdout wamWarm = #stdout wamWhole)

         (* Source edit invalidates edited unit *)
         val () = writeFile (modA, ":- module(moda, [val_a/1]).\nval_a(20).\n")
         val edited = runRprolog (dir, ["--store", storeD, "--modules=quintus", "--show-units",
                                        modB, "-g", "val_b(Y)"])
         val () = check ("edited module produces updated result", #ok edited andalso #stdout edited = "Y = 25.\n")
         val () = check ("edited moda recompiled", contains (#stderr edited, "unit mod:moda: compiled"))

         (* Corrupting section bytes in a writable overlay auto-recovers by recompiling *)
         val entryFiles = listStoreEntryFiles storeD
         val () = check ("store contains cached entry files", not (null entryFiles))
         val () = List.app corruptLastByte entryFiles
         val recov = runRprolog (dir, ["--store", storeD, "--modules=quintus", "--show-units",
                                       modB, "-g", "val_b(Y)"])
         val () = check ("corrupted overlay entry auto-recovers",
                         #ok recov andalso #stdout recov = "Y = 25.\n"
                         andalso contains (#stderr recov, "unit mod:moda: compiled"))

         (* Corrupting section bytes inside a read-only --layer fails with damaged-store error *)
         val roDir = OS.Path.joinDirFile {dir = dir, file = "ro_layer"}
         val () = ignore (OS.Process.system ("cp -r " ^ shellQuote storeD ^ " " ^ shellQuote roDir))
         val () = List.app corruptLastByte (listStoreEntryFiles roDir)
         val dmg = runRprolog (dir, ["--no-store", "--layer", roDir, "--modules=quintus",
                                     modB, "-g", "val_b(Y)"])
         val () = check ("corrupted read-only layer fails cleanly",
                         not (#ok dmg) andalso contains (#stderr dmg, "damaged"))

         (* --prune-store removes foreign compiler identity configs *)
         val fakeCfg = OS.Path.joinDirFile {dir = storeD, file = "deadbeef00000000"}
         val fakeUnits = OS.Path.joinDirFile {dir = fakeCfg, file = "units"}
         val () = OS.FileSys.mkDir fakeCfg
         val () = OS.FileSys.mkDir fakeUnits
         val () = writeFile (OS.Path.joinDirFile {dir = fakeUnits, file = "about"},
                             "tool rprolog\nidentity ffffffffffffffffffffffffffffffff\n")
         val pr = runRprolog (dir, ["--prune-store", storeD])
         val () = check ("--prune-store exits 0", #ok pr)
         val () = check ("--prune-store reports 1 dropped", contains (#stdout pr, "1 other configurations dropped"))
         val () = check ("foreign config removed", not (dirExists fakeCfg))
       in
         ()
       end)
      before rmTree dir
    end

  (* ---- 8. Optional compiled .rbc differential equivalence (when enabled/support layer present) ---- *)

  fun testCompiledEquivalence () =
    case OS.Process.getEnv "RPROLOG_TEST_COMPILE" of
      NONE => ()
    | SOME "" => ()
    | SOME supDir =>
        let
          val dir = mkTempDir "rpl_compile"
        in
          (let
             val storeD = OS.Path.joinDirFile {dir = dir, file = "store"}
             val appF = OS.Path.joinDirFile {dir = dir, file = "app.pl"}
             val () = writeFile (appF,
               "append([], Y, Y).\n\
               \append([H|T], Y, [H|R]) :- append(T, Y, R).\n\
               \nrev([], []).\n\
               \nrev([H|T], R) :- nrev(T, RT), append(RT, [H], R).\n")

             (* 1. Standalone pure WAM kernels on BOTH registers and stack targets *)
             val outSolo = OS.Path.joinDirFile {dir = dir, file = "solo.rbc"}
             val cSolo = runRprolog (dir, ["--no-store", "--standalone", appF,
                                           "-g", "nrev([1, 2, 3], R)", "-o", outSolo])
             val () = check ("standalone registers -o compiles cleanly", #ok cSolo)
             val runSolo = runCompiledRbc (dir, outSolo)
             val interpSolo = runRprolog (dir, ["--no-store", "--standalone", appF,
                                                "-g", "nrev([1, 2, 3], R)"])
             val () = check ("standalone registers compiled == WamInterp",
                             #ok runSolo andalso #ok interpSolo andalso #stdout runSolo = #stdout interpSolo)

             val outSoloStk = OS.Path.joinDirFile {dir = dir, file = "solo_stack.rbc"}
             val cSoloStk = runRprolog (dir, ["--no-store", "--standalone", "--target=stack", appF,
                                              "-g", "nrev([1, 2, 3], R)", "-o", outSoloStk])
             val () = check ("standalone stack -o compiles cleanly", #ok cSoloStk)
             val runSoloStk = runCompiledRbcStack (dir, outSoloStk)
             val () = check ("standalone stack compiled == WamInterp",
                             #ok runSoloStk andalso #stdout runSoloStk = #stdout interpSolo)

             (* 2. --dump-after=wamtmid + --pass-stats *)
             val outDump = OS.Path.joinDirFile {dir = dir, file = "dump.rbc"}
             val cDump = runRprolog (dir, ["--no-store", "--standalone", "--dump-after=wamtmid",
                                           "--pass-stats", appF, "-g", "append([1], [2], R)",
                                           "-o", outDump])
             val () = check ("--dump-after=wamtmid --pass-stats exits 0", #ok cDump)
             val () = check ("--dump-after=wamtmid prints Mid dump",
                             contains (#stdout cDump, "(* after wamtmid *)"))
             val () = check ("--pass-stats prints wamtmid stats",
                             contains (#stderr cDump, "pass wamtmid:"))

             (* 3. Full support-layer compiled --all-solutions + --whole byte identity + --verify-store *)
             val outWarm1 = OS.Path.joinDirFile {dir = dir, file = "warm1.rbc"}
             val outWarm2 = OS.Path.joinDirFile {dir = dir, file = "warm2.rbc"}
             val outWhole = OS.Path.joinDirFile {dir = dir, file = "whole.rbc"}
             val outVer = OS.Path.joinDirFile {dir = dir, file = "ver.rbc"}
             val cW1 = runRprolog (dir, ["--store", storeD, "--support", supDir, appF,
                                         "-g", "append(A, B, [1, 2])", "--all-solutions", "-o", outWarm1])
             val () = check ("support -o cold compiles cleanly", #ok cW1)
             val cW2 = runRprolog (dir, ["--store", storeD, "--support", supDir, "--show-units", appF,
                                         "-g", "append(A, B, [1, 2])", "--all-solutions", "-o", outWarm2])
             val () = check ("support -o warm hits link cache",
                             #ok cW2 andalso contains (#stderr cW2, "link: cached"))
             val cWh = runRprolog (dir, ["--whole", "--support", supDir, appF,
                                         "-g", "append(A, B, [1, 2])", "--all-solutions", "-o", outWhole])
             val () = check ("support -o --whole compiles cleanly", #ok cWh)
             val () = check ("--whole == warm store byte-for-byte .rbc",
                             readBytes outWarm1 = readBytes outWhole
                             andalso readBytes outWarm2 = readBytes outWhole)
             val cVer = runRprolog (dir, ["--store", storeD, "--support", supDir, "--verify-store", appF,
                                          "-g", "append(A, B, [1, 2])", "--all-solutions", "-o", outVer])
             val () = check ("--verify-store -o passes", #ok cVer andalso readBytes outVer = readBytes outWhole)

             val runComp = runCompiledRbc (dir, outWarm1)
             val runInt = runRprolog (dir, ["--store", storeD, appF,
                                            "-g", "append(A, B, [1, 2])", "--all-solutions"])
             val () = check ("compiled .rbc == WamInterp for --all-solutions",
                             #ok runComp andalso #ok runInt andalso #stdout runComp = #stdout runInt)

             (* 4. Support-layer stack target equivalence (when stack/ support subdir exists) *)
             val () =
               if dirExists (OS.Path.joinDirFile {dir = supDir, file = "stack"}) then
                 let
                   val outStk = OS.Path.joinDirFile {dir = dir, file = "full_stack.rbc"}
                   val cStk = runRprolog (dir, ["--store", storeD, "--support", supDir, "--target=stack",
                                                appF, "-g", "nrev([1, 2, 3, 4], R)", "-o", outStk])
                   val () = check ("support stack -o compiles cleanly", #ok cStk)
                   val rStk = runCompiledRbcStack (dir, outStk)
                 in
                   check ("support stack compiled output exact",
                          #ok rStk andalso #stdout rStk = "R = [4, 3, 2, 1].\n")
                 end
               else ()

             (* 5. Compiled .rbc == WamInterp on dynamic LUV + SWI CLP(FD) *)
             val fdF = OS.Path.joinDirFile {dir = dir, file = "fd_comp.pl"}
             val () = writeFile (fdF,
               ":- use_module(library(clpfd)).\n\
               \solve(X, Y) :- X in 1..4, Y in 1..4, X + Y #= 5, X #< Y, label([X, Y]).\n")
             val outFd = OS.Path.joinDirFile {dir = dir, file = "fd_comp.rbc"}
             val cFd = runRprolog (dir, ["--store", storeD, "--support", supDir, "--extensions=swi",
                                         fdF, "-g", "solve(X, Y)", "--all-solutions", "-o", outFd])
             val () = check ("compiled CLP(FD) builds cleanly", #ok cFd)
             val rFdComp = runCompiledRbc (dir, outFd)
             val rFdInt = runRprolog (dir, ["--store", storeD, "--extensions=swi",
                                            fdF, "-g", "solve(X, Y)", "--all-solutions"])
             val () = check ("compiled CLP(FD) == WamInterp",
                             #ok rFdComp andalso #ok rFdInt andalso #stdout rFdComp = #stdout rFdInt)
           in
             ()
           end)
          before rmTree dir
        end

  (* ---- 9. Compiled from outside the tree's root ---- *)

  (* The support layer's manifest names each unit by its path from the tree's
     root (`bin/rprolog.support.layer/registers/0000-initial.rbu`); `bin/rprolog`
     run from another directory finds each unit by its name in the layer's
     directory (mid-proposals M8). *)
  fun testOutsideTreeRoot () =
    let
      val root = OS.FileSys.getDir ()
      val rprolog = root ^ "/bin/rprolog"
      val dir = mkTempDir "rpl_outside"
      fun here (args : string list) : {ok : bool, stdout : string, stderr : string} =
        runCmd ("sh -c " ^ shellQuote ("cd " ^ shellQuote dir ^ " && exec "
                                       ^ String.concatWith " " (List.map shellQuote args)),
                dir)
    in
      (let
         val () = check ("bin/rprolog and its support layer are built",
                         fileExists rprolog
                         andalso fileExists (root ^ "/bin/rprolog.support.layer/registers/units"))
         val () = writeFile (OS.Path.joinDirFile {dir = dir, file = "app.pl"},
           "app([], Y, Y).\n\
           \app([H|T], Y, [H|R]) :- app(T, Y, R).\n\
           \nrev([], []).\n\
           \nrev([H|T], R) :- nrev(T, RT), app(RT, [H], R).\n")
         val c = here [rprolog, "--no-store", "-O2", "app.pl", "-g", "nrev([1, 2, 3], R)", "-o", "app.rbc"]
         val () = check ("compiles from outside the tree's root", #ok c)
         val () = check ("no InvalidArc", not (contains (#stderr c, "InvalidArc")))
         val r = here [root ^ "/bin/runevm", "--heap-limit", "536870912", "app.rbc"]
       in
         check ("the program compiled there runs", #ok r andalso #stdout r = "R = [3, 2, 1].\n")
       end)
      before rmTree dir
    end

  (* ---- 9b. A program edited and compiled again with one store ---- *)

  (* Each program prints `one`, and `two` once one of its files is edited so
     that no interface changes: what comes of the store is then the program
     as it is now, interpreted and compiled. The first is also compiled again
     as it was, which takes it from the store, and once more without a store,
     which makes the same bytes. *)
  fun testEditedProgram () =
    let
      val root = OS.FileSys.getDir ()
      val quintus = ["--modules=quintus"]
      val prints = "main :- p(X), write(X), nl.\n"
      fun module (name, value) = ":- module(" ^ name ^ ", [p/1]).\np(" ^ value ^ ").\n"
      fun imports name = ":- use_module(" ^ name ^ ", [p/1]).\nmain :- G =.. [p, X], call(G), write(X), nl.\n"
      (* name, options, the files, the one that is edited and what it is then *)
      val cases = [
        ("a clause", [], [("a.pl", "p(one).\n" ^ prints)], ("a.pl", "p(two).\n" ^ prints)),
        ("a second file", [], [("a.pl", prints), ("b.pl", "p(one).\n")], ("b.pl", "p(two).\n")),
        ("a file included", [], [("a.pl", ":- include(inc).\n" ^ prints), ("inc.pl", "p(one).\n")], ("inc.pl", "p(two).\n")),
        ("a file loaded", [], [("a.pl", ":- ensure_loaded(inc).\n" ^ prints), ("inc.pl", "p(one).\n")], ("inc.pl", "p(two).\n")),
        ("the body of a module", quintus, [("a.pl", ":- use_module(m).\n" ^ prints), ("m.pl", module ("m", "one"))],
         ("m.pl", module ("m", "two"))),
        ("a file that a module includes", quintus,
         [("a.pl", ":- use_module(m).\n" ^ prints), ("m.pl", ":- module(m, [p/1]).\n:- include(inc).\n"), ("inc.pl", "p(one).\n")],
         ("inc.pl", "p(two).\n")),
        ("where an import is from", quintus,
         [("a.pl", ":- use_module(n, []).\n" ^ imports "m"), ("m.pl", module ("m", "one")), ("n.pl", module ("n", "two"))],
         ("a.pl", ":- use_module(m, []).\n" ^ imports "n"))]

      fun one (name, options, files, (edited, content)) =
        let
          val dir = mkTempDir "rpl_edited"
          fun here (args : string list) : {ok : bool, stdout : string, stderr : string} =
            runCmd ("sh -c " ^ shellQuote ("cd " ^ shellQuote dir ^ " && exec "
                                           ^ String.concatWith " " (List.map shellQuote args)),
                    dir)
          fun write (f, text) = writeFile (OS.Path.joinDirFile {dir = dir, file = f}, text)
          val given = "a.pl" :: (if edited = "b.pl" then ["b.pl"] else [])
          fun rprolog (args : string list) =
            here ([root ^ "/bin/rprolog"] @ options @ args @ given @ ["-g", "main"])
          fun says (what, value, r : {ok : bool, stdout : string, stderr : string}) =
            check (name ^ ", " ^ what ^ ": " ^ #stdout r ^ #stderr r, #ok r andalso String.isPrefix (value ^ "\n") (#stdout r))
          fun compiled (what, value) =
            let val c = rprolog ["--store", "store", "--show-units", "-o", "app.rbc"]
            in
              check (name ^ ", " ^ what ^ ", compiles: " ^ #stderr c, #ok c);
              says (what ^ ", compiled", value, here [root ^ "/bin/runevm", "--heap-limit", "536870912", "app.rbc"]);
              #stderr c
            end
        in
          (let
             val () = List.app write files
             val first = name = "a clause"
             fun unchanged () =
               let val again = compiled ("unchanged", "one")
               in
                 check (name ^ ", unchanged, is taken from the store: " ^ again,
                        contains (again, "link: cached") andalso contains (again, "unit mod:user: cached"))
               end
             fun fresh () =
               let
                 val c = rprolog ["--no-store", "-o", "fresh.rbc"]
                 fun bytes f = readBytes (OS.Path.joinDirFile {dir = dir, file = f})
               in
                 check (name ^ ", edited, is the build without a store", #ok c andalso bytes "app.rbc" = bytes "fresh.rbc")
               end
             val _ = compiled ("as it was first", "one")
             val () = if first then unchanged () else ()
             val () = write (edited, content)
             val () = says ("edited, interpreted", "two", rprolog ["--store", "store"])
             val _ = compiled ("edited", "two")
           in
             if first then fresh () else ()
           end)
          before rmTree dir
        end
    in
      List.app one cases
    end

  (* ---- 10. Precompiled stdlib (.pli/.rbu/RLB1), --stdlib/--no-stdlib, & cross-unit semantics ---- *)

  fun testPerUnitAndStdlib () =
    case OS.Process.getEnv "RPROLOG_TEST_COMPILE" of
      NONE => ()
    | SOME "" => ()
    | SOME supDir =>
        let
          val dir = mkTempDir "rpl_stdlib"
        in
          (let
             val stdlibD = OS.Path.joinDirFile {dir = dir, file = "stdlib"}
             val storeD = OS.Path.joinDirFile {dir = dir, file = "store"}
             val layerD = OS.Path.joinDirFile {dir = dir, file = "layer"}
             val em = runRprolog (dir, ["--support", supDir, "--emit-stdlib", stdlibD])
             val () = check ("--emit-stdlib exits 0", #ok em)
             val regD = OS.Path.joinDirFile {dir = stdlibD, file = "registers"}
             val isoBase = OS.Path.joinDirFile {dir = regD, file = "base_iso.rbl"}
             val swiBase = OS.Path.joinDirFile {dir = regD, file = "base_swi.rbl"}
             val () = check ("--emit-stdlib creates manifest.tsv",
                             fileExists (OS.Path.joinDirFile {dir = stdlibD, file = "manifest.tsv"}))
             val () = check ("--emit-stdlib writes iso_boot.pli and .rbu",
                             fileExists (OS.Path.joinDirFile {dir = regD, file = "iso_boot.pli"})
                             andalso fileExists (OS.Path.joinDirFile {dir = regD, file = "iso_boot.rbu"})
                             andalso fileExists (OS.Path.joinDirFile {dir = regD, file = "ext_swi.rbu"}))
             val () = check ("--emit-stdlib writes base_iso.rbl and base_swi.rbl RLB1 headers",
                             fileExists isoBase andalso fileExists swiBase
                             andalso contains (String.substring (readBytes isoBase, 0, 16), "RLB1")
                             andalso contains (String.substring (readBytes swiBase, 0, 16), "RLB1"))

             (* Test -O1 byte-identity: --whole == warm == snapshot == --stdlib (base_iso.rbl) == --no-stdlib *)
             val isoF = OS.Path.joinDirFile {dir = dir, file = "iso_app.pl"}
             val () = writeFile (isoF,
               ":- dynamic(note/1).\n\
               \app([], Y, Y).\n\
               \app([H|T], Y, [H|R]) :- app(T, Y, R).\n")

             val o1Whole = OS.Path.joinDirFile {dir = dir, file = "o1_whole.rbc"}
             val o1Warm = OS.Path.joinDirFile {dir = dir, file = "o1_warm.rbc"}
             val o1Snap = OS.Path.joinDirFile {dir = dir, file = "o1_snap.rbc"}
             val o1Std = OS.Path.joinDirFile {dir = dir, file = "o1_std.rbc"}
             val o1NoStd = OS.Path.joinDirFile {dir = dir, file = "o1_nostd.rbc"}

             val cWh = runRprolog (dir, ["--whole", "--no-stdlib", "--support", supDir, isoF,
                                         "-g", "app([1, 2], [3], R)", "-o", o1Whole])
             val cW1 = runRprolog (dir, ["--store", layerD, "--no-stdlib", "--support", supDir, isoF,
                                         "-g", "app([1, 2], [3], R)", "-o", o1Warm])
             val cSn = runRprolog (dir, ["--layer", layerD, "--no-store", "--no-stdlib", "--support", supDir,
                                         isoF, "-g", "app([1, 2], [3], R)", "-o", o1Snap])
             val cSt = runRprolog (dir, ["--stdlib", stdlibD, "--no-store", "--support", supDir,
                                         isoF, "-g", "app([1, 2], [3], R)", "-o", o1Std])
             val cNs = runRprolog (dir, ["--no-stdlib", "--no-store", "--support", supDir,
                                         isoF, "-g", "app([1, 2], [3], R)", "-o", o1NoStd])
             val () = check ("ISO -O1 variants all compile cleanly",
                             #ok cWh andalso #ok cW1 andalso #ok cSn andalso #ok cSt andalso #ok cNs)
             val bWh = readBytes o1Whole
             val () = check ("-O1 --whole == warm == snapshot == --stdlib == --no-stdlib byte-for-byte",
                             readBytes o1Warm = bWh
                             andalso readBytes o1Snap = bWh
                             andalso readBytes o1Std = bWh
                             andalso readBytes o1NoStd = bWh)

             (* An option that changes the code changes the library's units too:
                they are not taken from the layer, compiled without it *)
             val inlWhole = OS.Path.joinDirFile {dir = dir, file = "inl_whole.rbc"}
             val inlStd = OS.Path.joinDirFile {dir = dir, file = "inl_std.rbc"}
             val cIw = runRprolog (dir, ["--inline-size=0", "--whole", "--no-stdlib", "--no-store", "--support", supDir,
                                         isoF, "-g", "app([1, 2], [3], R)", "-o", inlWhole])
             val cIs = runRprolog (dir, ["--inline-size=0", "--stdlib", stdlibD, "--no-store", "--support", supDir,
                                         isoF, "-g", "app([1, 2], [3], R)", "-o", inlStd])
             val () = check ("--inline-size=0: --whole == --stdlib byte-for-byte, and not the code without it",
                             #ok cIw andalso #ok cIs andalso readBytes inlStd = readBytes inlWhole
                             andalso readBytes inlWhole <> bWh)

             (* Test -O0 byte-identity: --whole == warm == snapshot *)
             val o0Whole = OS.Path.joinDirFile {dir = dir, file = "o0_whole.rbc"}
             val o0Warm = OS.Path.joinDirFile {dir = dir, file = "o0_warm.rbc"}
             val o0Snap = OS.Path.joinDirFile {dir = dir, file = "o0_snap.rbc"}
             val c0Wh = runRprolog (dir, ["-O0", "--whole", "--support", supDir, isoF,
                                          "-g", "app([1], [2], R)", "-o", o0Whole])
             val c0Wm = runRprolog (dir, ["-O0", "--store", storeD, "--support", supDir, isoF,
                                          "-g", "app([1], [2], R)", "-o", o0Warm])
             val c0Sn = runRprolog (dir, ["-O0", "--layer", storeD, "--no-store", "--support", supDir, isoF,
                                          "-g", "app([1], [2], R)", "-o", o0Snap])
             val () = check ("-O0 --whole == warm == snapshot byte-for-byte",
                             #ok c0Wh andalso #ok c0Wm andalso #ok c0Sn
                             andalso readBytes o0Warm = readBytes o0Whole
                             andalso readBytes o0Snap = readBytes o0Whole)

             (* Test SWI base_swi.rbl == --whole byte-identity + partial --ext=attvar *)
             val swiStd = OS.Path.joinDirFile {dir = dir, file = "swi_std.rbc"}
             val swiWhole = OS.Path.joinDirFile {dir = dir, file = "swi_whole.rbc"}
             val cSwS = runRprolog (dir, ["--extensions=swi", "--stdlib", stdlibD, "--no-store",
                                          "--support", supDir, isoF, "-g", "app([1], [2], R)", "-o", swiStd])
             val cSwW = runRprolog (dir, ["--extensions=swi", "--whole", "--no-stdlib",
                                          "--support", supDir, isoF, "-g", "app([1], [2], R)", "-o", swiWhole])
             val () = check ("SWI --stdlib (base_swi.rbl) == --whole byte-for-byte",
                             #ok cSwS andalso #ok cSwW andalso readBytes swiStd = readBytes swiWhole)

             val attF = OS.Path.joinDirFile {dir = dir, file = "att_app.pl"}
             val () = writeFile (attF,
               "go(R) :- freeze(X, Y is X + 1), X = 41, R = Y.\n")
             val attOut = OS.Path.joinDirFile {dir = dir, file = "att_part.rbc"}
             val cAtt = runRprolog (dir, ["--ext=attvar", "--stdlib", stdlibD, "--no-store",
                                          "--support", supDir, attF, "-g", "go(R)", "-o", attOut])
             val () = check ("partial --ext=attvar with --stdlib builds cleanly", #ok cAtt)
             val rAtt = runCompiledRbc (dir, attOut)
             val () = check ("partial --ext=attvar freeze/2 runs cleanly",
                             #ok rAtt andalso #stdout rAtt = "R = 42.\n")

             (* Cross-unit catch/throw, reset/shift, cut barriers, dynamic LUV, unknown, and meta_call *)
             val libF = OS.Path.joinDirFile {dir = dir, file = "mod_lib.pl"}
             val () = writeFile (libF,
               ":- module(mod_lib, [emit_choice/1, throw_from_lib/1, shift_from_lib/1, dyn_add/1, dyn_get/1]).\n\
               \:- dynamic(dyn_item/1).\n\
               \emit_choice(a).\n\
               \emit_choice(b).\n\
               \throw_from_lib(B) :- throw(B).\n\
               \shift_from_lib(V) :- shift(V).\n\
               \dyn_add(X) :- asserta(dyn_item(X)).\n\
               \dyn_get(X) :- dyn_item(X).\n\
               \priv_secret(hidden).\n")
             val userF = OS.Path.joinDirFile {dir = dir, file = "user_app.pl"}
             val () = writeFile (userF,
               ":- use_module(mod_lib).\n\
               \test_all(R) :-\n\
               \  catch(throw_from_lib(caught_ok), B, R1 = B),\n\
               \  reset(shift_from_lib(sh_ok), Term, Cont),\n\
               \  (Cont == 0 -> R2 = done ; R2 = Term),\n\
               \  (G = (!, fail), (call(G) ; R3 = barrier_ok)),\n\
               \  dyn_add(d1), call(mod_lib:dyn_get(R4)),\n\
               \  R = [R1, R2, R3, R4].\n")
             val xOut = OS.Path.joinDirFile {dir = dir, file = "xunit.rbc"}
             val cX = runRprolog (dir, ["--extensions=swi", "--stdlib", stdlibD, "--no-store",
                                        "--support", supDir, libF, userF, "-g", "test_all(R)", "-o", xOut])
             val () = check ("cross-unit program compiles cleanly with --stdlib", #ok cX)
             val rXComp = runCompiledRbc (dir, xOut)
             val rXInt = runRprolog (dir, ["--extensions=swi", "--no-store", libF, userF, "-g", "test_all(R)"])
             val () = check ("cross-unit .rbc == WamInterp",
                             #ok rXComp andalso #ok rXInt
                             andalso #stdout rXComp = #stdout rXInt
                             andalso #stdout rXComp = "R = [caught_ok, sh_ok, barrier_ok, d1].\n")
           in
             ()
           end)
          before rmTree dir
        end

  (* ---- 11. Whole-program --whole -O2 mode ---- *)

  fun testWholeO2 () =
    let
      val dir = mkTempDir "rpl_whole_o2"
    in
      (let
         (* Standalone --whole -O2 pure kernel equivalence & size reduction *)
         val kernF = OS.Path.joinDirFile {dir = dir, file = "kern.pl"}
         val () = writeFile (kernF,
           "sum_down(0, Acc, Acc) :- !.\n\
           \sum_down(N, Acc, R) :- N > 0, N1 is N - 1, Acc1 is Acc + N, sum_down(N1, Acc1, R).\n\
           \dead_unused_helper(X, Y) :- Y is X + 1.\n")
         val stO1 = OS.Path.joinDirFile {dir = dir, file = "st_o1.rbc"}
         val stO2 = OS.Path.joinDirFile {dir = dir, file = "st_o2.rbc"}
         val cSt1 = runRprolog (dir, ["--standalone", "--whole", "-O1", kernF, "-g", "sum_down(50, 0, R)", "-o", stO1])
         val cSt2 = runRprolog (dir, ["--standalone", "--whole", "-O2", kernF, "-g", "sum_down(50, 0, R)", "-o", stO2])
         val () = check ("--standalone --whole -O1 & -O2 compile cleanly", #ok cSt1 andalso #ok cSt2)
         val rSt1 = runCompiledRbc (dir, stO1)
         val rSt2 = runCompiledRbc (dir, stO2)
         val () = check ("--standalone --whole -O2 matches -O1",
                         #ok rSt1 andalso #ok rSt2
                         andalso #stdout rSt1 = "R = 1275.\n"
                         andalso #stdout rSt2 = #stdout rSt1)

         val supOpt =
           case OS.Process.getEnv "RPROLOG_TEST_COMPILE" of
             SOME "" => NONE
           | SOME d => SOME d
           | NONE =>
               if dirExists "bin/rprolog.support.layer" then SOME "bin/rprolog.support.layer"
               else NONE
       in
         case supOpt of
           NONE => ()
         | SOME supDir =>
             let
               (* Multi-module ISO + SWI `--whole -O2` vs incremental `-O1` *)
               val isoF = OS.Path.joinDirFile {dir = dir, file = "iso_o2.pl"}
               val () = writeFile (isoF,
                 "rev_acc([], Acc, Acc).\n\
                 \rev_acc([H|T], Acc, R) :- rev_acc(T, [H|Acc], R).\n\
                 \sum_list([], 0).\n\
                 \sum_list([H|T], S) :- sum_list(T, S1), S is H + S1.\n\
                 \dead_iso_proc(X, X).\n\
                 \go(R) :- rev_acc([1, 2, 3, 4], [], Rev), sum_list(Rev, S), R = pair(Rev, S).\n")
               val isoO1 = OS.Path.joinDirFile {dir = dir, file = "iso_o1.rbc"}
               val isoO2 = OS.Path.joinDirFile {dir = dir, file = "iso_o2.rbc"}
               val cI1 = runRprolog (dir, ["--no-store", "--no-stdlib", "--support", supDir, "-O1",
                                          isoF, "-g", "go(R)", "-o", isoO1])
               val cI2 = runRprolog (dir, ["--whole", "-O2", "--support", supDir,
                                          isoF, "-g", "go(R)", "-o", isoO2])
               val () = check ("ISO --whole -O2 compiles cleanly", #ok cI1 andalso #ok cI2)
               val rI1 = runCompiledRbcCount (dir, isoO1)
               val rI2 = runCompiledRbcCount (dir, isoO2)
               val () = check ("ISO --whole -O2 runs identically to -O1",
                               #ok rI1 andalso #ok rI2
                               andalso #stdout rI2 = "R = pair([4, 3, 2, 1], 10).\n"
                               andalso #stdout rI2 = #stdout rI1)
               val () = check ("ISO --whole -O2 beats per-unit -O1 (.rbc size and instr count)",
                               String.size (readBytes isoO2) < String.size (readBytes isoO1)
                               andalso (case (#instrs rI2, #instrs rI1) of
                                          (SOME n2, SOME n1) => IntInf.< (n2, n1)
                                        | _ => false))

               val modAF = OS.Path.joinDirFile {dir = dir, file = "mod_a.pl"}
               val () = writeFile (modAF,
                 ":- module(mod_a, [fold_sum/3]).\n\
                 \fold_sum([], Acc, Acc).\n\
                 \fold_sum([H|T], Acc, R) :- Acc1 is Acc + H, fold_sum(T, Acc1, R).\n\
                 \dead_a_priv(X) :- X > 0.\n")
               val modBF = OS.Path.joinDirFile {dir = dir, file = "mod_b.pl"}
               val () = writeFile (modBF,
                 ":- module(mod_b, [build_and_sum/2, caught_check/1]).\n\
                 \:- use_module(mod_a).\n\
                 \mk_seq(0, Acc, Acc) :- !.\n\
                 \mk_seq(N, Acc, R) :- N > 0, N1 is N - 1, mk_seq(N1, [N|Acc], R).\n\
                 \build_and_sum(N, Sum) :- mk_seq(N, [], Xs), fold_sum(Xs, 0, Sum).\n\
                 \caught_check(R) :- catch(throw(o2_ok), B, R = B).\n")
               val appF = OS.Path.joinDirFile {dir = dir, file = "app_o2.pl"}
               val () = writeFile (appF,
                 ":- use_module(mod_b).\n\
                 \main(R) :- build_and_sum(50, S), caught_check(C), R = res(S, C).\n")
               val swiO1 = OS.Path.joinDirFile {dir = dir, file = "swi_o1.rbc"}
               val swiO2 = OS.Path.joinDirFile {dir = dir, file = "swi_o2.rbc"}
               val cS1 = runRprolog (dir, ["--extensions=swi", "--no-store", "--no-stdlib", "--support", supDir, "-O1",
                                          modAF, modBF, appF, "-g", "main(R)", "-o", swiO1])
               val cS2 = runRprolog (dir, ["--extensions=swi", "--whole", "-O2", "--support", supDir,
                                          modAF, modBF, appF, "-g", "main(R)", "-o", swiO2])
               val () = check ("SWI multi-module --whole -O2 compiles cleanly", #ok cS1 andalso #ok cS2)
               val rS1 = runCompiledRbcCount (dir, swiO1)
               val rS2 = runCompiledRbcCount (dir, swiO2)
               val rSInt = runRprolog (dir, ["--extensions=swi", "--no-store", modAF, modBF, appF, "-g", "main(R)"])
               val () = check ("SWI --whole -O2 == -O1 == WamInterp",
                               #ok rS1 andalso #ok rS2 andalso #ok rSInt
                               andalso #stdout rS2 = "R = res(1275, o2_ok).\n"
                               andalso #stdout rS2 = #stdout rS1
                               andalso #stdout rS2 = #stdout rSInt)
               val () = check ("SWI multi-module --whole -O2 beats per-unit -O1 (.rbc size and instr count)",
                               String.size (readBytes swiO2) < String.size (readBytes swiO1)
                               andalso (case (#instrs rS2, #instrs rS1) of
                                          (SOME n2, SOME n1) => IntInf.< (n2, n1)
                                        | _ => false))
               val () =
                 if dirExists (OS.Path.joinDirFile {dir = supDir, file = "stack"}) then
                   let
                     val stkO2 = OS.Path.joinDirFile {dir = dir, file = "swi_o2_stk.rbc"}
                     val cStk = runRprolog (dir, ["--extensions=swi", "--whole", "-O2", "--target=stack",
                                                  "--support", supDir, modAF, modBF, appF,
                                                  "-g", "main(R)", "-o", stkO2])
                     val rStk = runCompiledRbcStack (dir, stkO2)
                   in
                     check ("SWI --whole -O2 --target=stack compiles & matches",
                            #ok cStk andalso #ok rStk andalso #stdout rStk = "R = res(1275, o2_ok).\n")
                   end
                 else ()
             in
               ()
             end
       end)
      before rmTree dir
    end

  val tests =
    Test.describe "prolog/driver" [
      Test.it "admin-and-errors" testAdminAndErrors,
      Test.it "frontend-dumps-and-read-wam" testFrontendDumpsAndReadWam,
      Test.it "core-execution-and-iso-flags" testCoreExecution,
      Test.it "dynamic-luv-and-dcg" testDynamicAndDcg,
      Test.it "modules-iso-and-quintus" testModules,
      Test.it "swi-parity-extensions" testSwiExtensions,
      Test.it "store-snapshot-verify-whole-prune" testStoreAndSnapshot,
      Test.it "compiled-bytecode-equivalence" testCompiledEquivalence,
      Test.it "compiles-outside-the-tree-root" testOutsideTreeRoot,
      Test.it "edited-and-compiled-again" testEditedProgram,
      Test.it "per-unit-and-stdlib-layer" testPerUnitAndStdlib,
      Test.it "whole-program-o2" testWholeO2
    ]
end

structure RprologDriverMain = Main (struct val name = "prolog/driver" val tests = RprologDriverTest.tests end)
val () = RprologDriverMain.main ()
