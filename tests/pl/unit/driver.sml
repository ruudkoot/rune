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
      Test.it "compiles-outside-the-tree-root" testOutsideTreeRoot
    ]
end

structure RprologDriverMain = Main (struct val name = "prolog/driver" val tests = RprologDriverTest.tests end)
val () = RprologDriverMain.main ()
