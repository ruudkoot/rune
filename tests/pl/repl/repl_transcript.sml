(* libraries: test/unit *)
(* End-to-end scripted transcript test suite for the rprolog interactive REPL
   and Byrd 6-port debugger (docs/plans/language/prolog-repl.md, M3-M10).

   Runs `bin/runevm --heap-limit 536870912 bin/rprolog.rbc ... --basic` across
   every interactive feature: single-key answer actions, `$Var` reuse, rich
   answer rendering (cyclic factoring, attributed-variable residuals, WFS
   undefined programs), code loading & live `make/0` hot-reload, full Byrd
   6-port debugger, nested `break/0` & `abort/0`, utilities & `:commands`,
   strict-ISO gating (D3), and a live differential oracle against `swipl`. *)
structure ReplTranscriptTest =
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

  fun has (hay : string, needle : string) : bool =
    String.isSubstring needle hay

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

  fun withTempDir (tag : string, f : string -> 'a) : 'a =
    let val dir = mkTempDir tag in
      (f dir before rmTree dir)
      handle e => (rmTree dir; raise e)
    end

  fun findRprologRbc () : string =
    case OS.Process.getEnv "RPROLOG_RBC" of
      SOME p => p
    | NONE =>
        if fileExists "bin/rprolog.rbc" then "bin/rprolog.rbc"
        else if fileExists "build/test-rprolog.rbc" then "build/test-rprolog.rbc"
        else "bin/rprolog.rbc"

  fun findRunevm () : string =
    if fileExists "bin/runevm" then "bin/runevm" else "runevm"

  fun exitCodeOf (st : OS.Process.status) : int =
    case Posix.Process.fromStatus st of
      Posix.Process.W_EXITED => 0
    | Posix.Process.W_EXITSTATUS w => Word8.toInt w
    | Posix.Process.W_SIGNALED s => 128 + SysWord.toInt (Posix.Signal.toWord s)
    | Posix.Process.W_STOPPED s => 128 + SysWord.toInt (Posix.Signal.toWord s)

  type run_result = {
    code : int,
    ok : bool,
    stdout : string,
    stderr : string
  }

  fun baseRprologArgs () : string list =
    let
      val base = ["--share", "share/rprolog"]
      val withSup =
        if dirExists "bin/rprolog.support.layer" then
          base @ ["--support", "bin/rprolog.support.layer"]
        else base
      val withSnap =
        if dirExists "bin/rprolog.layer" then
          withSup @ ["--snapshot", "bin/rprolog.layer"]
        else withSup
    in
      withSnap @ ["--basic", "--no-history"]
    end

  val runSeq : int ref = ref 0

  fun runShellWithInput (dir : string, envPrefix : string, cmd : string, stdinText : string) : run_result =
    let
      val seq = !runSeq
      val () = runSeq := seq + 1
      val pfx = "r" ^ Int.toString seq ^ "_"
      val inF = OS.Path.joinDirFile {dir = dir, file = pfx ^ "in.txt"}
      val outF = OS.Path.joinDirFile {dir = dir, file = pfx ^ "out.txt"}
      val errF = OS.Path.joinDirFile {dir = dir, file = pfx ^ "err.txt"}
      val () = writeFile (inF, stdinText)
      val prefix = if envPrefix = "" then "" else envPrefix ^ " "
      val full =
        prefix ^ "timeout 60 " ^ cmd
        ^ " < " ^ shellQuote inF
        ^ " > " ^ shellQuote outF
        ^ " 2> " ^ shellQuote errF
      val st = OS.Process.system full
      val code = exitCodeOf st
      val outS = if fileExists outF then readFile outF else ""
      val errS = if fileExists errF then readFile errF else ""
    in
      {code = code, ok = code = 0, stdout = outS, stderr = errS}
    end

  fun runRepl (dir : string, envPrefix : string, extraArgs : string list, stdinText : string) : run_result =
    let
      val vm = findRunevm ()
      val rbc = findRprologRbc ()
      val allArgs = baseRprologArgs () @ extraArgs
      val cmd =
        String.concatWith " "
          ([shellQuote vm, "--heap-limit", "536870912", shellQuote rbc] @ List.map shellQuote allArgs)
    in
      runShellWithInput (dir, envPrefix, cmd, stdinText)
    end

  fun runSwiRepl (dir : string, stdinText : string) : run_result =
    runRepl (dir, "", ["--extensions=swi", "--no-init", "-q"], stdinText)

  fun hasSwipl () : bool =
    OS.Process.isSuccess (OS.Process.system "command -v swipl > /dev/null 2>&1")

  (* ---- 1. Answers & single-key actions ---- *)

  fun testAnswerActions () =
    withTempDir ("rpl_ans", fn dir =>
      let
        (* Deterministic true/false/binding + single-key actions ;, Space, n, f, ., c, Enter, a, *, b, h, ? *)
        val r1 = runSwiRepl (dir,
          "true.\n\
          \fail.\n\
          \X = 42.\n\
          \member(A, [1,2,3,4,5,6,7,8,9]).\n\
          \;\n\
          \ \n\
          \n\n\
          \f\n\
          \.\n\
          \member(B, [10,20,30]).\n\
          \a\n\
          \member(C, [a,b]).\n\
          \c\n\
          \member(D, [x,y]).\n\
          \\n\
          \member(E, [100,200]).\n\
          \*\n\
          \h\n\
          \?\n\
          \b\n\
          \W is 6 * 7.\n\
          \end_of_file.\n\
          \.\n\
          \halt.\n")
        val o1 = #stdout r1
        val () = check ("answer actions session exits 0", #ok r1)
        val () = check ("deterministic true.", has (o1, "?- true.\n"))
        val () = check ("deterministic false.", has (o1, "?- false.\n"))
        val () = check ("deterministic X = 42.", has (o1, "?- X = 42.\n"))
        val () = check ("; Space n f stepped A=1..9",
                        has (o1, "A = 1 ;") andalso has (o1, "A = 2 ;")
                        andalso has (o1, "A = 3 ;") andalso has (o1, "A = 4 ;")
                        andalso has (o1, "A = 5 ;") andalso has (o1, "A = 9."))
        val () = check ("a printed all remaining B=10,20,30 then false.",
                        has (o1, "B = 10 ;\nB = 20 ;\nB = 30 ;\nfalse."))
        val () = check ("c stopped at C = a.", has (o1, "C = a.\n"))
        val () = check ("Enter stopped at D = x.", has (o1, "D = x.\n"))
        val () = check ("* displayed active choicepoints",
                        has (o1, "% Active choicepoints") andalso has (o1, "member'/2"))
        val () = check ("h/? displayed Actions help", has (o1, "Actions:\n  ;  Space  n  Tab"))
        val () = check ("b entered break level 1, evaluated W=42, exited cleanly",
                        has (o1, "% Break level 1") andalso has (o1, "[1] ?- W = 42.")
                        andalso has (o1, "% Exit break (level 1)") andalso has (o1, "E = 100."))

        (* w (write untruncated / no portray) and p (print with portray) *)
        val r2 = runSwiRepl (dir,
          "assertz((portray(box(V)) :- format('<BOX:~w>', [V]))).\n\
          \member(X, [box(1), box(2)]).\n\
          \w\n\
          \p\n\
          \.\n\
          \member(L, [[1,2,3,4,5,6,7,8,9,10,11,12], []]).\n\
          \w\n\
          \p\n\
          \.\n\
          \halt.\n")
        val o2 = #stdout r2
        val () = check ("w/p session exits 0", #ok r2)
        val () = check ("portray shown by default and after p", has (o2, "X = <BOX:1>"))
        val () = check ("w disables portray", has (o2, "X = box(1)"))
        val () = check ("default max_depth(10) truncates deep list", has (o2, "..."))
        val () = check ("w displays full untruncated list",
                        has (o2, "L = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]"))

        (* t (trace & redo) from answer prompt *)
        val r3 = runSwiRepl (dir,
          "member(X, [1, 2]).\n\
          \t\n\
          \c\n\
          \c\n\
          \.\n\
          \notrace.\n\
          \halt.\n")
        val o3 = #stdout r3
        val () = check ("t (trace & redo) exits 0", #ok r3)
        val () = check ("t traces next solution and produces X = 2.",
                        has (o3, "X = 1 ;") andalso has (o3, "Call:")
                        andalso has (o3, "Exit:") andalso has (o3, "X = 2."))

        (* Clean EOF termination at top-level prompt and mid-answer prompt *)
        val rEof1 = runSwiRepl (dir, "X is 2 + 2.\n")
        val () = check ("EOF at top-level exits 0 cleanly",
                        #ok rEof1 andalso has (#stdout rEof1, "X = 4."))

        val rEof2 = runSwiRepl (dir, "member(X, [1, 2, 3]).\n")
        val () = check ("EOF at paused answer prompt accepts and exits 0 cleanly",
                        #ok rEof2 andalso has (#stdout rEof2, "X = 1."))
      in
        ()
      end)

  (* ---- 2. $Var reuse & rich rendering (cyclic, attvars, CLP, WFS) ---- *)

  fun testTopVarsAndRichRendering () =
    withTempDir ("rpl_render", fn dir =>
      let
        val r1 = runSwiRepl (dir,
          "X = 42.\n\
          \Y is $X + 1.\n\
          \set_prolog_flag(toplevel_var_size, 3).\n\
          \Small = f(1).\n\
          \Big = [1, 2, 3, 4, 5].\n\
          \A = $Small.\n\
          \B = $Big.\n\
          \set_prolog_flag(toplevel_bindings, false).\n\
          \C = $Small.\n\
          \set_prolog_flag(toplevel_bindings, true).\n\
          \U = V.\n\
          \P = Q, Q = 42.\n\
          \_A = 1, M = 2.\n\
          \set_prolog_flag(toplevel_print_anon, false).\n\
          \_A = 1, N = 2.\n\
          \set_prolog_flag(toplevel_print_anon, true).\n\
          \Cyc1 = f(Cyc1).\n\
          \Cyc2 = f(Cyc3), Cyc3 = g(Cyc2).\n\
          \set_prolog_flag(toplevel_print_factorized, true).\n\
          \set_prolog_flag(toplevel_print_anon, false).\n\
          \Fac = p(_S, _S), _S = f(1, 2).\n\
          \set_prolog_flag(toplevel_print_factorized, false).\n\
          \set_prolog_flag(toplevel_print_anon, true).\n\
          \dif(DX, 1).\n\
          \freeze(FX, FX > 0).\n\
          \use_module(library(clpfd)).\n\
          \FD in 1..5, FD #> 3.\n\
          \use_module(library(clpb)).\n\
          \sat(BX # BY).\n\
          \halt.\n")
        val o1 = #stdout r1
        val () = check ("rich rendering session exits 0", #ok r1)
        val () = check ("$Var reuse Y is $X + 1 -> Y = 43.", has (o1, "Y = 43."))
        val () = check ("toplevel_var_size keeps Small -> A = f(1).", has (o1, "A = f(1)."))
        val () = check ("toplevel_var_size skips Big -> B = $(Big).", has (o1, "B = $(Big)."))
        val () = check ("toplevel_bindings=false disables $Small -> C = $(Small).", has (o1, "C = $(Small)."))
        val () = check ("equal unbound variables U = V.", has (o1, "U = V."))
        val () = check ("equal bound variables P = Q, Q = 42.", has (o1, "P = Q, Q = 42."))
        val () = check ("toplevel_print_anon=true shows _A = 1", has (o1, "_A = 1,\nM = 2."))
        val () = check ("toplevel_print_anon=false hides _A", has (o1, "?- N = 2."))
        val () = check ("cyclic rational tree Cyc1 = f(Cyc1).", has (o1, "Cyc1 = f(Cyc1)."))
        val () = check ("mutual cyclic tree renders finitely",
                        has (o1, "Cyc2 = f(Cyc3),\nCyc3 = g(f(Cyc3))."))
        val () = check ("toplevel_print_factorized factors shared subterm into _S1",
                        has (o1, "Fac = p(_S1, _S1),\n_S1 = f(1, 2)."))
        val () = check ("dif/2 residual goal rendered", has (o1, "dif(DX, 1)."))
        val () = check ("freeze/2 residual goal rendered", has (o1, "freeze(FX, FX > 0)."))
        val () = check ("CLP(FD) residual goal rendered",
                        has (o1, "FD in 4 .. 5") andalso has (o1, "FD #> 3"))
        val () = check ("CLP(B) residual goal rendered", has (o1, "sat(BX # BY)."))

        (* WFS undefined residual program *)
        val rWfs = runSwiRepl (dir,
          "[user].\n\
          \:- table p/0.\n\
          \p :- tnot(p).\n\
          \end_of_file.\n\
          \p.\n\
          \\n\
          \halt.\n")
        val oWfs = #stdout rWfs
        val () = check ("WFS session exits 0", #ok rWfs)
        val () = check ("WFS prints % Undefined: residual program",
                        has (oWfs, "% Undefined:") andalso has (oWfs, "p :- tnot(p)"))
      in
        ()
      end)

  (* ---- 3. Code loading, make/0, listing, module, cwd, protocol, init.pl, edit/1 ---- *)

  fun testCodeLoadingAndSessionWorkflow () =
    withTempDir ("rpl_load", fn dir =>
      let
        val origDir = OS.FileSys.getDir ()
        val fooPl = OS.Path.joinDirFile {dir = dir, file = "foo.pl"}
        val mod1Pl = OS.Path.joinDirFile {dir = dir, file = "mod1.pl"}
        val mod2Pl = OS.Path.joinDirFile {dir = dir, file = "mod2.pl"}
        val protoLog = OS.Path.joinDirFile {dir = dir, file = "proto.log"}
        val xdgDir = OS.Path.joinDirFile {dir = dir, file = "xdg"}
        val xdgRpl = OS.Path.joinDirFile {dir = xdgDir, file = "rprolog"}
        val initPl = OS.Path.joinDirFile {dir = xdgRpl, file = "init.pl"}
        val () = OS.FileSys.mkDir xdgDir
        val () = OS.FileSys.mkDir xdgRpl
        val () = writeFile (initPl, "init_loaded(yes).\n")

        val () = writeFile (fooPl,
          ":- table reach/2.\n\
          \edge(a, b).\n\
          \reach(X, Y) :- edge(X, Y).\n\
          \reach(X, Z) :- reach(X, Y), edge(Y, Z).\n\
          \hello(v1).\n\
          \old_only(99).\n")

        val () = writeFile (mod1Pl,
          ":- module(mod1, [double/2, secret_unused/1]).\n\
          \double(X, Y) :- Y is X * 2.\n\
          \secret_unused(1).\n")

        val () = writeFile (mod2Pl,
          ":- module(mod2, [triple/2]).\n\
          \triple(X, Y) :- Y is X * 3.\n")

        (* A. XDG init.pl and --no-init *)
        val xdgEnv = "XDG_CONFIG_HOME=" ^ shellQuote xdgDir
        val rInitOn = runRepl (dir, xdgEnv, ["--extensions=swi", "-q"], "init_loaded(X).\nhalt.\n")
        val () = check ("XDG init.pl loads automatically",
                        #ok rInitOn andalso has (#stdout rInitOn, "X = yes."))

        val rInitOff = runRepl (dir, xdgEnv, ["--extensions=swi", "--no-init", "-q"], "init_loaded(X).\nhalt.\n")
        val () = check ("--no-init skips XDG init.pl",
                        #ok rInitOff andalso has (#stderr rInitOff, "existence_error"))

        (* B. consult, [File], [-File], ensure_loaded, load_files, use_module/1,2,
              [user] multi-line, make/0 (reload + abolish + table invalidation),
              listing/0,1 (static + dynamic), portray_clause/1, source_file/1,2,
              module/1, pwd/cd/working_directory, protocol/noprotocol, edit/1 *)
        val updateCmd =
          "sleep 1 && printf \":- table reach/2.\\nedge(a, b).\\nedge(b, c).\\n\
          \reach(X, Y) :- edge(X, Y).\\nreach(X, Z) :- reach(X, Y), edge(Y, Z).\\n\
          \hello(v2).\\n\" > " ^ fooPl
        val script =
          "protocol('" ^ protoLog ^ "').\n" ^
          "consult('" ^ fooPl ^ "').\n" ^
          "hello(H1).\n" ^
          "old_only(O1).\n" ^
          "reach(a, c).\n" ^
          "reach(a, b).\n\n" ^
          "use_module('" ^ mod1Pl ^ "', [double/2]).\n" ^
          "double(6, D).\n" ^
          "catch(secret_unused(_), error(existence_error(procedure, _), _), write(import_filtered_ok)), nl.\n" ^
          "use_module('" ^ mod2Pl ^ "').\n" ^
          "triple(5, T).\n" ^
          "ensure_loaded('" ^ fooPl ^ "').\n" ^
          "load_files('" ^ fooPl ^ "', [silent(true)]).\n" ^
          "[user].\n" ^
          "sum2(A, B, C) :-\n" ^
          "    C is A + B.\n" ^
          "end_of_file.\n" ^
          "sum2(19, 23, S).\n" ^
          "shell('" ^ updateCmd ^ "').\n" ^
          "make.\n" ^
          "hello(H2).\n" ^
          "reach(a, c).\n\n" ^
          "catch(old_only(_), error(existence_error(procedure, _), _), write(abolished_ok)), nl.\n" ^
          "[-'" ^ fooPl ^ "'].\n" ^
          "hello(H3).\n" ^
          "assertz(dyn_p(10)).\n" ^
          "listing(hello/1).\n" ^
          "listing(dyn_p/1).\n" ^
          "listing.\n" ^
          "portray_clause((a(X) :- b(X), c(X))).\n" ^
          "source_file(SF).\na\n" ^
          "source_file(hello(_), SF2).\n\n" ^
          "module(mod2).\n" ^
          "module(CM).\n" ^
          "module(user).\n" ^
          "pwd.\n" ^
          "working_directory(OldDir, '" ^ dir ^ "'), pwd, cd(OldDir).\n" ^
          "edit(hello/1).\n" ^
          "noprotocol.\n" ^
          "halt.\n"

        val rFlow = runRepl (dir, "env -u VISUAL EDITOR=/bin/true", ["--extensions=swi", "--no-init", "-q"], script)
        val oFlow = #stdout rFlow
        val () = check ("M5 session workflow exits 0", #ok rFlow)
        val () = check ("initial consult hello(v1) and old_only(99)",
                        has (oFlow, "H1 = v1.") andalso has (oFlow, "O1 = 99."))
        val () = check ("use_module/2 selective import works and filters unimported pred",
                        has (oFlow, "D = 12.") andalso has (oFlow, "import_filtered_ok"))
        val () = check ("use_module/1 imports triple/2", has (oFlow, "T = 15."))
        val () = check ("[user] multi-line clause works", has (oFlow, "S = 42."))
        val () = check ("make/0 reloaded modified file hello(v2)", has (oFlow, "H2 = v2."))
        val () = check ("make/0 invalidated tabled reach/2 cache",
                        has (oFlow, "?- false.\n?- true.") andalso has (oFlow, "H2 = v2.\n?- true."))
        val () = check ("make/0 abolished removed predicate old_only/1", has (oFlow, "abolished_ok"))
        val () = check ("[-File] reload succeeded", has (oFlow, "H3 = v2."))
        val () = check ("listing/1 shows static PlAst clause", has (oFlow, "hello(v2)."))
        val () = check ("listing/1 shows dynamic PlDb clause",
                        has (oFlow, ":- dynamic('dyn_p'/1).") andalso has (oFlow, "dyn_p(10)."))
        val () = check ("portray_clause/1 formats indented clause",
                        has (oFlow, "a(A) :-\n    b(A),\n    c(A)."))
        val () = check ("source_file/1,2 reports loaded files",
                        has (oFlow, "SF = '" ^ fooPl ^ "'")
                        andalso has (oFlow, "SF2 = '" ^ fooPl ^ "'."))
        val () = check ("module/1 switches prompt and reads current module",
                        has (oFlow, "mod2: ?- CM = mod2."))
        val () = check ("pwd / working_directory / cd work and restore",
                        has (oFlow, "% " ^ dir ^ "/")
                        andalso has (oFlow, "OldDir = '" ^ origDir ^ "'."))
        val () = check ("protocol/1 wrote clean transcript without ANSI escapes",
                        fileExists protoLog
                        andalso let val ptxt = readFile protoLog in
                          has (ptxt, "H1 = v1.")
                          andalso has (ptxt, "H2 = v2.")
                          andalso not (has (ptxt, "\027"))
                        end)
      in
        ()
      end)

  (* ---- 4. Full Byrd 6-port debugger ---- *)

  fun testByrd6PortDebugger () =
    withTempDir ("rpl_dbg", fn dir =>
      let
        (* Session A: all 6 ports (Call, Unify, Exit, Redo, Fail, Exception) +
           trace/notrace/debug/nodebug/debugging/spy/nospy/nospyall/leash/visible +
           c, s, l, u, f, g, [N] g, A, w, p, [N] d, +, -, L, m, C, b, a, n, h *)
        val rA = runSwiRepl (dir,
          "[user].\n\
          \p(X) :- q(X).\n\
          \q(1).\n\
          \q(2).\n\
          \step_chain(X) :- helper(X), finish(X).\n\
          \helper(X) :- inner_h(X).\n\
          \inner_h(5).\n\
          \finish(5).\n\
          \boom :- throw(my_boom).\n\
          \safe_boom :- catch(boom, my_boom, true).\n\
          \end_of_file.\n\
          \trace.\n\
          \p(X).\n\
          \c\n\
          \c\n\
          \c\n\
          \c\n\
          \;\n\
          \c\n\
          \c\n\
          \c\n\
          \c\n\
          \p(99).\n\
          \c\n\
          \c\n\
          \c\n\
          \c\n\
          \notrace.\n\
          \debug.\n\
          \spy(inner_h/1).\n\
          \debugging.\n\
          \step_chain(Y).\n\
          \l\n\
          \g\n\
          \1\n\
          \g\n\
          \A\n\
          \w\n\
          \p\n\
          \5\n\
          \d\n\
          \C\n\
          \C\n\
          \L\n\
          \+\n\
          \-\n\
          \b\n\
          \K is 3 + 4.\n\
          \end_of_file.\n\
          \h\n\
          \u\n\
          \c\n\
          \c\n\
          \c\n\
          \c\n\
          \spy(inner_h/1).\n\
          \nospy(inner_h/1).\n\
          \spy(helper/1).\n\
          \nospyall.\n\
          \leash(full).\n\
          \visible(+unify).\n\
          \trace.\n\
          \step_chain(S).\n\
          \c\n\
          \s\n\
          \c\n\
          \f\n\
          \c\n\
          \n\n\
          \trace.\n\
          \safe_boom.\n\
          \l\n\
          \m\n\
          \a\n\
          \nodebug.\n\
          \halt.\n")
        val oA = #stdout rA
        val () = check ("Byrd debugger session A exits 0", #ok rA)
        val () = check ("all 6 Byrd ports observed (Call, Unify, Exit, Redo, Fail, Exception)",
                        has (oA, "Call:") andalso has (oA, "Unify:")
                        andalso has (oA, "Exit:") andalso has (oA, "Redo:")
                        andalso has (oA, "Fail:") andalso has (oA, "Exception:"))
        val () = check ("spy/debugging output includes spy point and ports",
                        has (oA, "% Spy point placed on 'inner_h'/1")
                        andalso has (oA, "% Debug mode is on")
                        andalso has (oA, "% Leashed ports:")
                        andalso has (oA, "% Visible ports:"))
        val () = check ("leap stopped at spied * Call: inner_h",
                        has (oA, "* Call:") andalso has (oA, "inner_h"))
        val () = check ("g printed full backtrace (inner_h, helper, step_chain)",
                        has (oA, "% Goal stack (innermost first):")
                        andalso has (oA, "helper(5)") andalso has (oA, "step_chain(5)"))
        val () = check ("1 g printed single-frame backtrace", has (oA, "? 1\n% Goal stack"))
        val () = check ("A displayed alternatives/choicepoints", has (oA, "choicepoints"))
        val () = check ("w / p / 5 d toggled write, print, max_depth=5",
                        has (oA, "[write]") andalso has (oA, "[print]") andalso has (oA, "[max_depth=5]"))
        val () = check ("C toggled module context on ([user]) and off",
                        has (oA, "[context=on]") andalso has (oA, "[user] inner_h")
                        andalso has (oA, "[context=off]"))
        val () = check ("L listed predicate clauses", has (oA, "\ninner_h(5).\n"))
        val () = check ("+ and - toggled spy point inside tracer",
                        has (oA, "% Spy point removed from 'inner_h'/1"))
        val () = check ("b entered break level inside tracer and returned",
                        has (oA, "% Break level 1") andalso has (oA, "K = 7.")
                        andalso has (oA, "% Exit break (level 1)"))
        val () = check ("h displayed tracer help", has (oA, "Byrd 6-port debugger commands:"))
        val () = check ("s (skip) skipped inner_h and exited helper", has (oA, "skip\n"))
        val () = check ("u (up) stepped up to parent", has (oA, "up\n"))
        val () = check ("f (fail) forced failure", has (oA, "fail\n"))
        val () = check ("n (nodebug) disabled debugging", has (oA, "nodebug\n"))
        val () = check ("m displayed exception details my_boom", has (oA, "% Exception: my_boom"))
        val () = check ("a aborted traced query", has (oA, "% Execution Aborted"))
        val () = check ("nospyall removed all spies", has (oA, "% All spy points removed"))

        (* Session B: exact trail-rewinding retry `r` and ancestor `[N] r` + active `A` with choicepoints *)
        val rB = runSwiRepl (dir,
          "[user].\n\
          \outer(X) :- mid(X).\n\
          \mid(X) :- inner(X).\n\
          \inner(42).\n\
          \alt_p(1).\n\
          \alt_p(2).\n\
          \end_of_file.\n\
          \trace.\n\
          \outer(X).\n\
          \c\n\
          \c\n\
          \r\n\
          \c\n\
          \c\n\
          \1\n\
          \r\n\
          \c\n\
          \c\n\
          \c\n\
          \c\n\
          \c\n\
          \c\n\
          \alt_p(Z).\n\
          \c\n\
          \A\n\
          \n\
          \.\n\
          \halt.\n")
        val oB = #stdout rB
        val () = check ("Byrd retry/alternatives session B exits 0", #ok rB)
        val () = check ("r retried current inner(3) goal",
                        has (oB, "Call: (3) inner(_0) ? retry\n   Call: (3) inner(_0)"))
        val () = check ("1 r rewound trail and retried ancestor outer(1) with unbound _0",
                        has (oB, "Exit: (2) mid(42) ? 1retry\n   Call: (1) outer(_0)"))
        val () = check ("retried outer(X) succeeded with X = 42.", has (oB, "X = 42."))
        val () = check ("A showed active choicepoint on alt_p/1",
                        has (oB, "% Active choicepoints (innermost first):")
                        andalso has (oB, "'alt_p'/1"))
      in
        ()
      end)

  (* ---- 5. Break, abort, halt(N), utilities & :commands ---- *)

  fun testBreakAbortUtilitiesAndCommands () =
    withTempDir ("rpl_util", fn dir =>
      let
        val printFile = OS.Path.joinDirFile {dir = dir, file = "printed.txt"}
        val r1 = runSwiRepl (dir,
          "break.\n\
          \break.\n\
          \X is 2 + 2.\n\
          \end_of_file.\n\
          \Y is 3 + 3.\n\
          \end_of_file.\n\
          \break.\n\
          \abort.\n\
          \Z is 4 + 4.\n\
          \time(TD is 6 * 7).\n\
          \time(member(TN, [1, 2])).\n\
          \;\n\
          \.\n\
          \statistics.\n\
          \statistics(inferences, Inf).\n\
          \statistics(atoms, Ats).\n\
          \format('hi ~w ~2f ~d~n', [world, 3.14159, 42]).\n\
          \format(atom(At), '~q-~d', ['a b', 7]).\n\
          \assertz((portray(tag(V)) :- format('<TAG:~w>', [V]))).\n\
          \print(tag(5)), nl.\n\
          \open('" ^ printFile ^ "', write, SOut), print(SOut, tag(8)), close(SOut).\n\
          \print_term(tag(5), [portray(true)]), nl.\n\
          \print_term(tag(5), [portray(false)]), nl.\n\
          \help.\n\
          \help(trace).\n\
          \apropos(listing).\n\
          \:help\n\
          \:help debugger\n\
          \:keys\n\
          \:keys vi\n\
          \:keys emacs\n\
          \:color\n\
          \:color never\n\
          \:wam member/2\n\
          \:clear\n\
          \:quit\n")
        val o1 = #stdout r1
        val () = check ("utilities & :commands session exits 0", #ok r1)
        val () = check ("nested break levels [1] and [2] work and unwind",
                        has (o1, "% Break level 1") andalso has (o1, "[1] ?- % Break level 2")
                        andalso has (o1, "[2] ?- X = 4.") andalso has (o1, "% Exit break (level 2)")
                        andalso has (o1, "[1] ?- Y = 6.") andalso has (o1, "% Exit break (level 1)"))
        val () = check ("abort/0 unwinds break level to level 0",
                        has (o1, "% Execution Aborted\n?- Z = 8."))
        val () = check ("time/1 reports inferences and Lips for det and nondet goals",
                        has (o1, "inferences,") andalso has (o1, "Lips)")
                        andalso has (o1, "TD = 42.") andalso has (o1, "TN = 1 ;") andalso has (o1, "TN = 2."))
        val () = check ("statistics/0 and statistics/2 report live counters",
                        has (o1, "seconds cpu time for") andalso has (o1, "Inf = ") andalso has (o1, "Ats = "))
        val () = check ("format/2 and format/3 work",
                        has (o1, "hi world 3.14 42") andalso has (o1, "At = '\\'a b\\'-7'."))
        val () = check ("print/1, print/2, print_term/2 honor portray/1",
                        has (o1, "<TAG:5>\ntrue.")
                        andalso has (o1, "tag(5)\ntrue.")
                        andalso fileExists printFile andalso readFile printFile = "<TAG:8>")
        val () = check ("help/0, help/1, apropos/1 output documentation",
                        has (o1, "rprolog Interactive Top-Level Help")
                        andalso has (o1, "trace/0  [Debugger]")
                        andalso has (o1, "listing/1  [REPL]"))
        val () = check (":keys, :color, :wam, :quit work",
                        has (o1, "% Keys set to vi") andalso has (o1, "% Keys set to emacs")
                        andalso has (o1, "% Color set to never")
                        andalso has (o1, "(proc (pi \"lists\" \"member\" 2)"))

        (* halt(7) exit status *)
        val rHalt7 = runSwiRepl (dir, "halt(7).\n")
        val () = check ("halt(7) exits with status 7", #code rHalt7 = 7)
      in
        ()
      end)

  (* ---- 6. Strict-ISO gating (D3) and live :ext switching ---- *)

  fun testStrictIsoGating () =
    withTempDir ("rpl_iso", fn dir =>
      let
        (* Default REPL has NO --extensions=swi: strict ISO active *)
        val r = runRepl (dir, "", ["--no-init", "-q"],
          "X = \"ab\".\n\
          \Y is - 1.\n\
          \Z = 1r3.\n\
          \D = pt{x:1}.\n\
          \:ext\n\
          \:ext swi\n\
          \S = \"ab\".\n\
          \R is 1r3 + 1r6.\n\
          \D2 = pt{x:1}, get_dict(x, D2, V).\n\
          \:ext iso\n\
          \X2 = \"ab\".\n\
          \Z2 = 1r3.\n\
          \halt.\n")
        val out = #stdout r
        val err = #stderr r
        val () = check ("strict-ISO gating session exits 0", #ok r)
        val () = check ("default REPL parses double quotes as ISO codes", has (out, "X = [97, 98]."))
        val () = check ("default REPL accepts ISO `- 1`", has (out, "Y = -1."))
        val () = check ("default REPL rejects SWI rationals and dicts",
                        has (err, "syntax_error") andalso has (err, "r3") andalso has (err, "`{`"))
        val () = check (":ext reports strict ISO initially",
                        has (out, "% Standard: strict ISO 13211-1..4 (modules=iso)"))
        val () = check (":ext swi enables SWI strings, rationals, and dicts mid-session",
                        has (out, "S = \"ab\".") andalso has (out, "R = 1r2.") andalso has (out, "V = 1."))
        val () = check (":ext iso restores strict ISO double quotes mid-session",
                        has (out, "X2 = [97, 98]."))
      in
        ()
      end)

  (* ---- 7. Live differential oracle vs /usr/bin/swipl ---- *)

  fun splitLines (s : string) : string list =
    String.fields (fn c => c = #"\n") s

  fun extractTracePorts (text : string) : (string * string) list =
    let
      val ports = ["Call:", "Exit:", "Redo:", "Fail:"]
      fun parseLine line =
        let val toks = String.tokens Char.isSpace line in
          case toks of
            pt :: inv :: goal :: _ =>
              if List.exists (fn p => p = pt) ports andalso String.isPrefix "(" inv then
                let
                  val predName =
                    case String.fields (fn c => c = #"(") goal of
                      nm :: _ => nm
                    | [] => goal
                in
                  if predName = "p" orelse predName = "q" orelse predName = "r" then
                    SOME (pt, predName)
                  else NONE
                end
              else NONE
          | _ => NONE
        end
    in
      List.mapPartial parseLine (splitLines text)
    end

  fun isSubsequence (small : (string * string) list, big : (string * string) list) : bool =
    case (small, big) of
      ([], _) => true
    | (_, []) => false
    | (x :: xs, y :: ys) =>
        if x = y then isSubsequence (xs, ys)
        else isSubsequence (x :: xs, ys)

  fun testSwiplDifferentialOracle () =
    if not (hasSwipl ()) then ()
    else
      withTempDir ("rpl_swipl", fn dir =>
        let
          val trPl = OS.Path.joinDirFile {dir = dir, file = "tr.pl"}
          val () = writeFile (trPl,
            "p(X) :- q(X), r(X).\n\
            \q(1).\n\
            \q(2).\n\
            \r(3).\n")

          (* A. Answer formatting + $Var reuse + format/2 *)
          val ansScript =
            "A = B, B = 42.\n\
            \_X = 1, Y = 2.\n\
            \X = f(X).\n\
            \X = 10.\n\
            \Y is $X + 5.\n\
            \format('~w ~q ~2f ~d~n', [hi, 'a b', 3.14159, 42]).\n\
            \halt.\n"
          val swiA = runShellWithInput (dir, "", "swipl -q", ansScript)
          val rplA = runSwiRepl (dir, ansScript)
          val () = check ("swipl and rprolog answer oracle both exit 0", #ok swiA andalso #ok rplA)
          val () = check ("both format `A = B, B = 42.` identically",
                          has (#stdout swiA, "A = B, B = 42.") andalso has (#stdout rplA, "A = B, B = 42."))
          val () = check ("both format `_X = 1,\\nY = 2.` identically",
                          has (#stdout swiA, "_X = 1,\nY = 2.") andalso has (#stdout rplA, "_X = 1,\nY = 2."))
          val () = check ("both format cyclic `X = f(X).` identically",
                          has (#stdout swiA, "X = f(X).") andalso has (#stdout rplA, "X = f(X)."))
          val () = check ("both evaluate `$X` reuse to `Y = 15`",
                          has (#stdout swiA, "Y = 15") andalso has (#stdout rplA, "Y = 15."))
          val () = check ("both produce identical format/2 line",
                          has (#stdout swiA, "hi 'a b' 3.14 42\n")
                          andalso has (#stdout rplA, "hi 'a b' 3.14 42\n"))

          (* B. listing/1 and Byrd 4-port trace port sequence *)
          val dbgScript =
            "consult('" ^ trPl ^ "').\n" ^
            "listing(q/1).\n" ^
            "leash(-all), visible(-unify), trace, p(X).\n" ^
            "notrace.\n" ^
            "halt.\n"
          val swiD = runShellWithInput (dir, "", "swipl -q", dbgScript)
          val rplD = runSwiRepl (dir, dbgScript)
          val () = check ("swipl and rprolog listing/trace oracle both exit 0", #ok swiD andalso #ok rplD)
          val () = check ("both listing(q/1) emit `q(1).\\nq(2).`",
                          has (#stdout swiD, "q(1).\nq(2).") andalso has (#stdout rplD, "q(1).\nq(2)."))
          val swiPorts = extractTracePorts (#stdout swiD ^ "\n" ^ #stderr swiD)
          val rplPorts = extractTracePorts (#stdout rplD ^ "\n" ^ #stderr rplD)
          val () = check ("swipl trace emitted Call/Exit/Redo/Fail ports",
                          List.length swiPorts >= 10
                          andalso List.exists (fn (pt, _) => pt = "Call:") swiPorts
                          andalso List.exists (fn (pt, _) => pt = "Exit:") swiPorts
                          andalso List.exists (fn (pt, _) => pt = "Redo:") swiPorts
                          andalso List.exists (fn (pt, _) => pt = "Fail:") swiPorts)
          val () = check ("rprolog Byrd trace matches swipl's Call/Exit/Redo/Fail sequence",
                          isSubsequence (swiPorts, rplPorts))
        in
          ()
        end)

  (* ---- 8. B47 / B53 Regression: big arity use_module & cyclic/DAG answers ---- *)

  fun testRegressionB47AndB53 () =
    withTempDir ("rpl_b47_b53", fn dir =>
      let
        val modPl = OS.Path.joinDirFile {dir = dir, file = "huge_imp.pl"}
        val () = writeFile (modPl, ":- module(huge_imp, [ok/1]).\nok(yes).\n")
        val script =
          "use_module('" ^ modPl ^ "', [ok/1, big/99999999999999999999999999999999]).\n\
          \ok(A).\n\
          \use_module('" ^ modPl ^ "', except([big//99999999999999999999999999999999])).\n\
          \ok(B).\n\
          \[user].\n\
          \mk_dag(0, leaf(1)) :- !.\n\
          \mk_dag(N, node(X, X)) :- N > 0, N1 is N - 1, mk_dag(N1, X).\n\
          \mk_cyc(0, Root, Root) :- !.\n\
          \mk_cyc(N, Root, step(N, Next)) :- N > 0, N1 is N - 1, mk_cyc(N1, Root, Next).\n\
          \end_of_file.\n\
          \set_prolog_flag(toplevel_print_factorized, true).\n\
          \mk_dag(30, Dag).\n\
          \mk_cyc(300, Cyc, Cyc), Cyc = step(300, _).\n\
          \halt.\n"
        val res = runSwiRepl (dir, script)
        val out = #stdout res
      in
        check ("B47/B53 session exits 0 without Overflow or hang", #ok res);
        check ("B47 use_module with oversized / arity still imports ok/1 -> A = yes.",
               has (out, "A = yes."));
        check ("B47 use_module with oversized // except arity keeps ok/1 -> B = yes.",
               has (out, "B = yes."));
        check ("B53 factorized 2^30 DAG formats with shared bindings",
               has (out, "Dag = node(_S") andalso has (out, "leaf(1)"));
        check ("B53 300-step cycle terminates and prints Cyc =",
               has (out, "Cyc = step(300,"))
      end)

  val tests =
    Test.describe "prolog/repl/transcript" [
      Test.it "answers-and-single-key-actions" testAnswerActions,
      Test.it "topvars-and-rich-rendering" testTopVarsAndRichRendering,
      Test.it "code-loading-make-listing-workflow" testCodeLoadingAndSessionWorkflow,
      Test.it "byrd-6-port-debugger" testByrd6PortDebugger,
      Test.it "break-abort-utilities-and-commands" testBreakAbortUtilitiesAndCommands,
      Test.it "strict-iso-gating" testStrictIsoGating,
      Test.it "swipl-differential-oracle" testSwiplDifferentialOracle,
      Test.it "b47-b53-regressions" testRegressionB47AndB53
    ]
end

structure ReplTranscriptMain = Main (struct val name = "prolog/repl/transcript" val tests = ReplTranscriptTest.tests end)
val () = ReplTranscriptMain.main ()
