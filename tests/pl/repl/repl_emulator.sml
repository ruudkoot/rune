(* Headless Emulator, LineEditFn, ReplScan, ReplHighlight, and ReplComplete
   test suite for the rprolog interactive REPL
   (docs/plans/language/prolog-repl.md, M3, M6, M10).

   Compiled against the rprolog REPL front-end modules (`ReplSession`,
   `ReplFront`, `ReplScan`, `ReplHighlight`, `ReplComplete`) and run headless
   without requiring a TTY or PTY. *)
functor ReplMockDevice (val answers : string list) =
struct
  structure Device =
  struct
    val screen : Emulator.screen ref =
      ref (Emulator.new {columns = 80, rows = 24, policy = Grapheme.ByCluster})
    val reads : string list ref = ref answers
    val written : string ref = ref ""
    val inRaw : bool ref = ref false
    val enters : int ref = ref 0
    val leaves : int ref = ref 0
    val undone : string ref = ref ""

    fun available () = true
    fun size () = {columns = 80, rows = 24}
    fun resizes () = 0
    fun enter {undo} = (enters := !enters + 1; inRaw := true; undone := undo)
    fun quiet () = (inRaw := false; undone := "")
    fun leave () =
      (leaves := !leaves + 1;
       if !undone <> "" then
         (written := !written ^ !undone;
          screen := Emulator.write (!screen, !undone);
          undone := "")
       else ();
       inRaw := false)
    fun read _ =
      case !reads of
        [] => NONE
      | r :: rest => (reads := rest; SOME r)
    fun write s =
      (written := !written ^ s;
       screen := Emulator.write (!screen, s))
    fun clearScreen () = write "\027[2J\027[H"
    fun policy () = Grapheme.ByCluster
  end

  structure L = LineEditFn (structure Device = Device)
end

structure ReplEmulatorTest =
struct
  val check = Expect.that

  fun dirExists (p : string) : bool =
    (OS.FileSys.isDir p) handle OS.SysErr _ => false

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

  fun hasSub (hay : string, needle : string) : bool =
    String.isSubstring needle hay

  fun member (x : string, xs : string list) : bool =
    List.exists (fn y => y = x) xs

  (* Create a shared live SWI ReplSession once for highlight/complete/editor tests. *)
  val sharedSessRef : ReplSession.session option ref = ref NONE

  fun getSharedSession () : ReplSession.session =
    case !sharedSessRef of
      SOME s => s
    | NONE =>
        let
          val baseArgs = [
            "--extensions=swi", "--no-store", "--no-init", "--no-history",
            "--quiet", "--share", "share/rprolog"
          ]
          val args =
            if dirExists "bin/rprolog.layer" then
              baseArgs @ ["--snapshot", "bin/rprolog.layer"]
            else baseArgs
          val opts = RprologOptions.parse args
          val sess = ReplSession.create (opts, "rprolog")
          (* Install synthetic custom predicates into `user` and `mymod` so
             completion and hint tests have deterministic unique matches. *)
          val customSrc =
            ":- module(mymod, [my_unique_pred/2, my_other_pred/1]).\n\
            \my_unique_pred(X, Y) :- Y is X + 1.\n\
            \my_other_pred(ok).\n"
          val customProg =
            PlCompile.compileSourceWithExt (PlCompile.swiConfig, PlCompile.allExtFlags, "<mymod>", customSrc)
          val userSrc =
            "my_local_goal(42).\n\
            \my_local_alt(1).\n\
            \my_local_alt(2).\n"
          val userProg =
            PlCompile.compileSourceWithExt (PlCompile.swiConfig, PlCompile.allExtFlags, "<user>", userSrc)
          val () = WamInterp.loadProcedures (#vm sess, customProg)
          val () = WamInterp.loadProcedures (#vm sess, userProg)
          val () = ReplSession.setVarBinding (sess, "MyUniqueAns", PlTerm.Int (IntInf.fromInt 42))
          val () = ReplSession.setVarBinding (sess, "MyPairA", PlTerm.Int (IntInf.fromInt 1))
          val () = ReplSession.setVarBinding (sess, "MyPairB", PlTerm.Int (IntInf.fromInt 2))
          val () = sharedSessRef := SOME sess
        in
          sess
        end

  (* ---- 1. ReplScan completeness & :command detection ---- *)

  fun testReplScan () =
    let
      val isoCfg = #lexer PlParser.strictIsoState
      val swiCfg = #lexer PlParser.swiState
      fun isoOk s = ReplScan.isComplete (isoCfg, s)
      fun swiOk s = ReplScan.isComplete (swiCfg, s)
    in
      (* :command detection *)
      check (":help is command", ReplScan.isCommand ":help");
      check ("leading whitespace :ext swi is command", ReplScan.isCommand "  \t :ext swi");
      check (":q is command", ReplScan.isCommand ":q");
      check ("bare colon is not command", not (ReplScan.isCommand ":"));
      check (":123 is not command", not (ReplScan.isCommand ":123"));
      check (":- foo. is not command", not (ReplScan.isCommand ":- foo."));
      check ("mod:pred. is not command", not (ReplScan.isCommand "mod:pred."));

      (* Blank lines and :commands *)
      check ("empty string is complete", isoOk "");
      check ("whitespace-only line is complete", isoOk "   \t  \n  ");
      check (":help complete without full stop", isoOk ":help");
      check (":ext swi complete without full stop", isoOk "  :ext swi");

      (* Simple single-line goals *)
      check ("simple goal with full stop complete", isoOk "X = 1.");
      check ("simple goal with spaced full stop complete", isoOk "true .");
      check ("simple goal with trailing whitespace complete", isoOk "append([1], [2], R).  \n");
      check ("simple goal without full stop incomplete", not (isoOk "X = 1"));
      check ("goal without full stop incomplete", not (isoOk "append([1], [2], R)"));

      (* Multi-line clauses and goals *)
      check ("multi-line clause line 1 incomplete", not (isoOk "foo(X) :-"));
      check ("multi-line clause body without dot incomplete", not (isoOk "foo(X) :-\n  bar(X),\n  baz(X)"));
      check ("multi-line clause with dot complete", isoOk "foo(X) :-\n  bar(X),\n  baz(X).");
      check ("multi-line goal complete", isoOk "X = 1,\nY = 2,\nZ is X + Y.");

      (* Decimal floats *)
      check ("float 3.14 without full stop incomplete", not (isoOk "X = 3.14"));
      check ("float 3.14 with full stop complete", isoOk "X = 3.14.");
      check ("scientific float without full stop incomplete", not (isoOk "Y is 1.5e-3"));
      check ("scientific float with full stop complete", isoOk "Y is 1.5e-3.");

      (* Range operator 1..5 *)
      check ("range op 1..5 without full stop incomplete", not (swiOk "X in 1..5"));
      check ("range op 1..5 with full stop complete", swiOk "X in 1..5.");
      check ("multiple ranges with full stop complete", swiOk "X in 1..5,\nY in 2..10.");

      (* Quoted atoms, strings, and char-code literals containing '.' *)
      check ("quoted atom 'a.b' incomplete", not (isoOk "X = 'a.b'"));
      check ("quoted atom 'a.b.' incomplete", not (isoOk "X = 'a.b.'"));
      check ("quoted atom 'a.b.'. complete", isoOk "X = 'a.b.'.");
      check ("double-quoted string containing dot incomplete (ISO)", not (isoOk "X = \"hello. \""));
      check ("double-quoted string containing dot complete (ISO)", isoOk "X = \"hello. \".");
      check ("SWI string containing dot incomplete", not (swiOk "S = \"a.b.\""));
      check ("SWI string containing dot complete", swiOk "S = \"a.b.\".");
      check ("char code 0'. incomplete", not (isoOk "C = 0'."));
      check ("char code 0'. . complete", isoOk "C = 0'. .");
      check ("unterminated single quote incomplete", not (isoOk "X = 'abc."));
      check ("unterminated double quote incomplete", not (swiOk "S = \"abc."));

      (* Comments containing '.' *)
      check ("line comment with dot incomplete", not (isoOk "foo(X) % trailing.\n"));
      check ("line comment followed by dot complete", isoOk "foo(X) % trailing.\n.");
      check ("block comment with dot incomplete", not (isoOk "foo(/* . */ X)"));
      check ("block comment with dot and full stop complete", isoOk "foo(/* . */ X).");
      check ("unterminated block comment incomplete", not (isoOk "foo(/* unclosed ."));

      (* Unbalanced delimiters even with a full stop *)
      check ("unbalanced open paren with dot incomplete", not (isoOk "foo(a."));
      check ("unbalanced open bracket with dot incomplete", not (isoOk "[1, 2."));
      check ("unbalanced open brace with dot incomplete", not (isoOk "{a."));
      check ("nested unbalanced parens incomplete", not (isoOk "foo(bar(1)."));
      check ("balanced paren with dot complete", isoOk "foo(a).");
      check ("balanced list with dot complete", isoOk "[1, 2].");
      check ("balanced braces with dot complete", isoOk "{a}.");

      (* Non-unterminated lexer error submits immediately so parser reports it *)
      check ("invalid escape error submits", isoOk "X = '\\z'.")
    end

  (* ---- 2. ReplHighlight token spans and color roles ---- *)

  fun testReplHighlight () =
    let
      val sess = getSharedSession ()
      val savedTheme = !ReplFront.theme
      val savedCache = !ReplFront.styleCache
      val () =
        (ReplFront.theme := SOME Color.Dark;
         ReplFront.styleCache := StringMap.empty)

      fun roleStyle r = ReplFront.styleOf r
      fun findSpan (spans : (int * int * Style.style) list, text : string, sub : string)
                   : (int * int * Style.style) option =
        List.find (fn (a, b, _) =>
          a >= 0 andalso b <= String.size text andalso b >= a
          andalso String.substring (text, a, b - a) = sub) spans

      fun hasRole (label : string, text : string, sub : string, role : string) : unit =
        let
          val spans = ReplHighlight.highlight sess text
          val want = roleStyle role
        in
          case findSpan (spans, text, sub) of
            SOME (_, _, st) =>
              check (label ^ " (" ^ sub ^ " -> " ^ role ^ ")", st = want andalso st <> Style.plain)
          | NONE =>
              Expect.fail (label ^ ": missing span for '" ^ sub ^ "' in '" ^ text ^ "'")
        end

      fun runChecks () =
        let
          val s1 = "X = _Foo, _ = $Ans, Y is 42 + 3.14 + 1r3."
          val () = hasRole ("variable X", s1, "X", "syn.type")
          val () = hasRole ("named anon _Foo", s1, "_Foo", "syn.tyvar")
          val () = hasRole ("anon _", s1, "_", "repl.hint")
          val () = hasRole ("$Var binding $Ans", s1, "$Ans", "syn.constructor")
          val () = hasRole ("keyword is", s1, "is", "syn.keyword")
          val () = hasRole ("int 42", s1, "42", "syn.number")
          val () = hasRole ("float 3.14", s1, "3.14", "syn.number")
          val () = hasRole ("rational 1r3", s1, "1r3", "syn.number")

          val s2 = "p(X) :- lists:append(\"hi\", 'quoted atom', R), \\+ false ; true -> !."
          val () = hasRole ("neck :-", s2, ":-", "syn.keyword")
          val () = hasRole ("module prefix lists", s2, "lists", "syn.module")
          val () = hasRole ("string literal", s2, "\"hi\"", "syn.string")
          val () = hasRole ("quoted atom", s2, "'quoted atom'", "syn.string")
          val () = hasRole ("negation \\+", s2, "\\+", "syn.keyword")
          val () = hasRole ("false keyword", s2, "false", "syn.keyword")
          val () = hasRole ("disjunction ;", s2, ";", "syn.keyword")
          val () = hasRole ("true keyword", s2, "true", "syn.keyword")
          val () = hasRole ("arrow ->", s2, "->", "syn.keyword")
          val () = hasRole ("cut !", s2, "!", "syn.keyword")

          val s3 = "/* block */ X = 1 % line comment"
          val () = hasRole ("block comment", s3, "/* block */", "syn.comment")
          val () = hasRole ("line comment", s3, "% line comment", "syn.comment")
          val () = hasRole ("var after comment", s3, "X", "syn.type")

          val s4 = ":ext +clpfd"
          val () = hasRole (":command keyword", s4, ":ext", "syn.keyword")
          val () = hasRole (":keys argument", ":keys vi", "vi", "syn.type")
          val () = hasRole (":command numeric arg", ":help 123", "123", "syn.number")

          val s5 = "X = 'unclosed"
          val () = hasRole ("unclosed quote error", s5, "'unclosed", "syn.error")

          val s6 = "X = /* unclosed block"
          val () = hasRole ("unclosed block comment", s6, "/* unclosed block", "syn.comment")

          (* Empty input returns no spans *)
          val () = check ("empty input has no spans", null (ReplHighlight.highlight sess ""))
        in
          ()
        end
    in
      (runChecks ()
       before (ReplFront.theme := savedTheme; ReplFront.styleCache := savedCache))
      handle e => (ReplFront.theme := savedTheme; ReplFront.styleCache := savedCache; raise e)
    end

  (* ---- 3. ReplComplete Tab completions & single-match faint hints ---- *)

  fun testReplComplete () =
    let
      val sess = getSharedSession ()
      fun comp text = ReplComplete.complete sess (text, String.size text)
      fun hint text = ReplComplete.hint sess text
    in
      (* :commands and arguments *)
      let
        val c1 = comp ":ke"
        val c2 = comp ":keys v"
        val c3 = comp ":color a"
        val c4 = comp ":ext +clpf"
        val c5 = comp ":wam my_local_g"
      in
        check (":ke completes to :keys", #start c1 = 0 andalso #candidates c1 = [":keys"]);
        check (":ke hint is SOME \"ys\"", hint ":ke" = SOME "ys");
        check (":keys v completes to vi", #candidates c2 = ["vi"] andalso hint ":keys v" = SOME "i");
        check (":color a completes to always, auto", #candidates c3 = ["always", "auto"] andalso hint ":color a" = NONE);
        check (":ext +clpf completes to +clpfd", #candidates c4 = ["+clpfd"] andalso hint ":ext +clpf" = SOME "d");
        check (":wam my_local_g completes to my_local_goal/1",
               #candidates c5 = ["my_local_goal/1"] andalso hint ":wam my_local_g" = SOME "oal/1")
      end;

      (* library(...) completion *)
      let
        val cLib1 = comp "use_module(library(clpf"
        val cLib2 = comp "use_module(library(lis"
      in
        check ("library(clpf completes to clpfd", #candidates cLib1 = ["clpfd"]);
        check ("library(clpf hint is SOME \"d\"", hint "use_module(library(clpf" = SOME "d");
        check ("library(lis includes lists", member ("lists", #candidates cLib2))
      end;

      (* Mod: qualified predicate completion *)
      let
        val cMod1 = comp "mymod:my_uni"
        val cMod2 = comp "lists:appe"
      in
        check ("mymod:my_uni completes to my_unique_pred",
               #candidates cMod1 = ["my_unique_pred"] andalso hint "mymod:my_uni" = SOME "que_pred");
        check ("lists:appe includes append", member ("append", #candidates cMod2))
      end;

      (* Prolog flags inside set_prolog_flag / current_prolog_flag *)
      let
        val cF1 = comp "set_prolog_flag(toplevel_print_an"
        val cF2 = comp "current_prolog_flag(double_quo"
      in
        check ("set_prolog_flag(toplevel_print_an completes",
               #candidates cF1 = ["toplevel_print_anon"]
               andalso hint "set_prolog_flag(toplevel_print_an" = SOME "on");
        check ("current_prolog_flag(double_quo completes",
               #candidates cF2 = ["double_quotes"]
               andalso hint "current_prolog_flag(double_quo" = SOME "tes")
      end;

      (* $Var top-level binding completion *)
      let
        val cV1 = comp "X = $MyUni"
        val cV2 = comp "X = $MyPair"
      in
        check ("$MyUni completes to MyUniqueAns",
               #candidates cV1 = ["MyUniqueAns"] andalso hint "X = $MyUni" = SOME "queAns");
        check ("$MyPair completes to both bindings, no single hint",
               #candidates cV2 = ["MyPairA", "MyPairB"] andalso hint "X = $MyPair" = NONE)
      end;

      (* Loaded predicates in goal position and spy(/listing( *)
      let
        val cG1 = comp "my_local_g"
        val cG2 = comp "my_local_"
        val cSpy = comp "spy(my_local_g"
        val cList = comp "listing(my_local_a"
      in
        check ("goal my_local_g completes + hints",
               #candidates cG1 = ["my_local_goal"] andalso hint "my_local_g" = SOME "oal");
        check ("goal my_local_ lists both local predicates",
               #candidates cG2 = ["my_local_alt", "my_local_goal"] andalso hint "my_local_" = NONE);
        check ("spy(my_local_g includes arity",
               #candidates cSpy = ["my_local_goal/1"] andalso hint "spy(my_local_g" = SOME "oal/1");
        check ("listing(my_local_a includes arity",
               #candidates cList = ["my_local_alt/1"])
      end;

      (* Trailing space/punctuation suppresses hint *)
      check ("trailing dot suppresses hint", hint "my_local_g." = NONE);
      check ("trailing space suppresses hint", hint "my_local_g " = NONE);

      (* Single-quoted .pl file path completion in temp directory and subdir in CWD *)
      let
        val cSub = comp "consult('sha"
        val () = check ("CWD directory completion includes share/", member ("share/", #candidates cSub))
        val dir = mkTempDir "rpl_comp_files"
      in
        (let
           val () = writeFile (OS.Path.joinDirFile {dir = dir, file = "alpha.pl"}, "a(1).\n")
           val () = writeFile (OS.Path.joinDirFile {dir = dir, file = "beta.pl"}, "b(2).\n")
           val () = writeFile (OS.Path.joinDirFile {dir = dir, file = "notes.txt"}, "ignore\n")
           val prefix = "consult('" ^ dir ^ "/"
           val cFiles = comp prefix
           val wantAlpha = OS.Path.joinDirFile {dir = dir, file = "alpha.pl"}
           val wantBeta = OS.Path.joinDirFile {dir = dir, file = "beta.pl"}
           val wantNotes = OS.Path.joinDirFile {dir = dir, file = "notes.txt"}
         in
           check ("file completion finds alpha.pl", member (wantAlpha, #candidates cFiles));
           check ("file completion finds beta.pl", member (wantBeta, #candidates cFiles));
           check ("consult file completion filters out .txt", not (member (wantNotes, #candidates cFiles)))
         end)
        before rmTree dir
      end
    end

  (* ---- 4. Headless LineEditFn + Emulator (editing, highlighting, hints, readKey typeahead) ---- *)

  (* Mock headless LineEditFn instances for Emulator and readKey typeahead tests *)
  structure M1 = ReplMockDevice (val answers = [])
  structure Burst = ReplMockDevice (val answers = ["member(X, [1, 2]).\r;w\t\r"])

  fun testHeadlessEmulator () =
    let
      val sess = getSharedSession ()
      val savedTheme = !ReplFront.theme
      val savedCache = !ReplFront.styleCache
      val () =
        (ReplFront.theme := SOME Color.Dark;
         ReplFront.styleCache := StringMap.empty)

      fun runEditorTests () =
        let
          val lexCfg = #lexer (ReplSession.parserState sess)

          val cfg : M1.L.config = {
            prompt = "?- ",
            continuation = "|    ",
            isComplete = fn t => ReplScan.isComplete (lexCfg, t),
            complete = ReplComplete.complete sess,
            hint = ReplComplete.hint sess,
            highlight = ReplHighlight.highlight sess,
            styles = ReplFront.defaultStyles (),
            bindings = #bindings M1.L.defaults,
            escapeTimeout = Time.fromMilliseconds 50,
            policy = Grapheme.ByCluster,
            basic = false,
            keys = M1.L.Emacs
          }

          fun typed s = List.map (fn c => Key.Char (c, Key.none)) (Utf8.explode s)
          val enterKey = Key.Named (Key.Enter, Key.none)
          val tabKey = Key.Named (Key.Tab, Key.none)
          val rightKey = Key.Named (Key.Right, Key.none)

          (* Step through multi-line Prolog input, drawing diffs onto an Emulator screen *)
          val scr = ref (Emulator.new {columns = 80, rows = 24, policy = Grapheme.ByCluster})
          val prevFrame : M1.L.frame option ref = ref NONE
          val drawn = ref 0
          fun drawState s =
            let
              val f = M1.L.layout (cfg, s, 80)
              val (bytes, d') = M1.L.diff {old = !prevFrame, new = f, columns = 80, drawn = !drawn}
            in
              scr := Emulator.write (!scr, bytes);
              prevFrame := SOME f;
              drawn := d'
            end

          fun feedEvents (s0, evs) =
            List.foldl (fn (ev, (s, _)) =>
              let val (s', out) = M1.L.step (cfg, s, ev) in
                drawState s';
                (s', out)
              end) (s0, M1.L.Continue) evs

          val s0 = M1.L.start (Vector.fromList [], "")
          val () = drawState s0

          (* Line 1: `foo(X) :-` + Enter -> incomplete, moves to continuation line *)
          val (s1, out1) = feedEvents (s0, typed "foo(X) :-" @ [enterKey])
          val () = check ("Enter on incomplete clause returns Continue", out1 = M1.L.Continue)
          val () = check ("Buffer has newline after line 1", M1.L.text s1 = "foo(X) :-\n")
          val () = check ("Emulator shows prompt and continuation",
                          Emulator.text (!scr) = "?- foo(X) :-\n|    ")

          (* Line 2: `X = 42.` -> check highlighting cell styles on Emulator *)
          val (s2, out2) = feedEvents (s1, typed "X = 42.")
          val () = check ("Still editing before Enter", out2 = M1.L.Continue)
          val () = check ("Emulator shows both lines",
                          Emulator.text (!scr) = "?- foo(X) :-\n|    X = 42.")

          val row0 = Emulator.row (!scr, 0)
          val row1 = Emulator.row (!scr, 1)
          fun cellStyleAt (cells : Emulator.cell list, col : int) : Style.style =
            #style (List.nth (cells, col))
          val () = check ("Prompt cell styled with repl.prompt",
                          cellStyleAt (row0, 0) = ReplFront.styleOf "repl.prompt")
          val () = check ("Variable X on row 0 styled with syn.type",
                          cellStyleAt (row0, 7) = ReplFront.styleOf "syn.type")
          val () = check ("Neck :- on row 0 styled with syn.keyword",
                          cellStyleAt (row0, 10) = ReplFront.styleOf "syn.keyword")
          val () = check ("Number 42 on row 1 styled with syn.number",
                          cellStyleAt (row1, 9) = ReplFront.styleOf "syn.number")

          (* Final Enter submits the complete 2-line buffer *)
          val (_, out3) = M1.L.step (cfg, s2, enterKey)
          val () = check ("Enter on complete 2-line buffer accepts",
                          out3 = M1.L.Accept "foo(X) :-\nX = 42.")

          (* Faint inline hint shown on Emulator and accepted via Right arrow *)
          val scrHint = ref (Emulator.new {columns = 80, rows = 24, policy = Grapheme.ByCluster})
          val (sh1, _) =
            List.foldl (fn (ev, (s, _)) => M1.L.step (cfg, s, ev))
                       (M1.L.start (Vector.fromList [], ""), M1.L.Continue)
                       (typed "my_local_g")
          val fh1 = M1.L.layout (cfg, sh1, 80)
          val (bHint, _) = M1.L.diff {old = NONE, new = fh1, columns = 80, drawn = 0}
          val () = scrHint := Emulator.write (!scrHint, bHint)
          val () = check ("Emulator renders faint inline hint my_local_goal",
                          Emulator.text (!scrHint) = "?- my_local_goal")
          val hintRow = Emulator.row (!scrHint, 0)
          val () = check ("Hint suffix styled with repl.hint",
                          cellStyleAt (hintRow, 13) = ReplFront.styleOf "repl.hint")
          val (sh2, _) = M1.L.step (cfg, sh1, rightKey)
          val () = check ("Right arrow accepts inline hint", M1.L.text sh2 = "my_local_goal")

          (* Tab completion in LineEditFn for :command *)
          val (sc1, _) =
            List.foldl (fn (ev, (s, _)) => M1.L.step (cfg, s, ev))
                       (M1.L.start (Vector.fromList [], ""), M1.L.Continue)
                       (typed ":ke" @ [tabKey])
          val () = check ("Tab completes :ke to :keys", M1.L.text sc1 = ":keys")

          (* Shared typeahead across readLine -> readKey (;, w, Tab, Enter, EOF)
             using mock Device wired directly to Emulator *)
          val () =
            if Burst.L.basic Burst.L.defaults then ()
            else
              let
                val burstCfg : Burst.L.config = {
                  prompt = "?- ",
                  continuation = "|    ",
                  isComplete = fn t => ReplScan.isComplete (lexCfg, t),
                  complete = ReplComplete.complete sess,
                  hint = ReplComplete.hint sess,
                  highlight = ReplHighlight.highlight sess,
                  styles = ReplFront.defaultStyles (),
                  bindings = #bindings Burst.L.defaults,
                  escapeTimeout = Time.fromMilliseconds 50,
                  policy = Grapheme.ByCluster,
                  basic = false,
                  keys = Burst.L.Emacs
                }
                val rLine = Burst.L.readLine (burstCfg, NONE)
                fun rk () =
                  Burst.L.readKey {
                    prompt = "",
                    promptStyle = Style.plain,
                    basic = false,
                    escapeTimeout = Time.fromMilliseconds 50
                  }
                val k1 = rk ()
                val k2 = rk ()
                val k3 = rk ()
                val k4 = rk ()
                val k5 = rk ()
                val scrTxt = Emulator.text (!Burst.Device.screen)
              in
                check ("readLine returned complete query from burst",
                       rLine = Burst.L.Line "member(X, [1, 2]).");
                check ("Emulator drew query during readLine",
                       hasSub (scrTxt, "?- member(X, [1, 2])."));
                check ("readKey 1 got queued ';'",
                       k1 = Burst.L.KeyEvent (Key.Char (Char.ord #";", Key.none)));
                check ("readKey 2 got queued 'w'",
                       k2 = Burst.L.KeyEvent (Key.Char (Char.ord #"w", Key.none)));
                check ("readKey 3 got queued Tab",
                       k3 = Burst.L.KeyEvent (Key.Named (Key.Tab, Key.none)));
                check ("readKey 4 got queued Enter",
                       k4 = Burst.L.KeyEvent (Key.Named (Key.Enter, Key.none)));
                check ("readKey 5 got EOF", k5 = Burst.L.KeyEnd)
              end
        in
          ()
        end
    in
      (runEditorTests ()
       before (ReplFront.theme := savedTheme; ReplFront.styleCache := savedCache))
      handle e => (ReplFront.theme := savedTheme; ReplFront.styleCache := savedCache; raise e)
    end

  (* ---- 5. B53 Regression: Keyword Highlight Scaling & Completion Sorting ---- *)

  fun testRegressionB53HighlightAndComplete () =
    let
      val sess = getSharedSession ()
      val savedTheme = !(ReplFront.theme)
      val savedCache = !(ReplFront.styleCache)
      val () =
        (ReplFront.theme := SOME Color.Dark;
         ReplFront.styleCache := StringMap.empty)
      fun runChecks () =
        let
          fun buildLong (i, acc) =
            if i >= 200 then List.rev acc
            else
              buildLong (i + 1,
                ("X" ^ Int.toString i ^ " is " ^ Int.toString i ^ " + 1, true") :: acc)
          val bigQuery = String.concatWith ", " (buildLong (0, [])) ^ ", false."
          val spans = ReplHighlight.highlight sess bigQuery
          val kwStyle = ReplFront.styleOf "syn.keyword"
          val kwCount =
            List.length (List.filter (fn (_, _, st) => st = kwStyle) spans)
          val cands = #candidates (ReplComplete.complete sess ("a", 1))
          fun isStrictlySorted [] = true
            | isStrictlySorted [_] = true
            | isStrictlySorted (x :: y :: xs) =
                String.compare (x, y) = LESS andalso isStrictlySorted (y :: xs)
        in
          check ("B53 highlights >= 400 keyword tokens in 200-clause query", kwCount >= 400);
          check ("B53 Tab completion returns multiple sorted unique candidates for 'a'",
                 List.length cands >= 5 andalso isStrictlySorted cands)
        end
    in
      (runChecks ()
       before (ReplFront.theme := savedTheme; ReplFront.styleCache := savedCache))
      handle e => (ReplFront.theme := savedTheme; ReplFront.styleCache := savedCache; raise e)
    end

  val tests =
    Test.describe "prolog/repl/emulator" [
      Test.it "repl-scan-completeness" testReplScan,
      Test.it "repl-highlight-spans" testReplHighlight,
      Test.it "repl-complete-and-hints" testReplComplete,
      Test.it "headless-lineedit-emulator-and-typeahead" testHeadlessEmulator,
      Test.it "b53-highlight-and-complete-scaling" testRegressionB53HighlightAndComplete
    ]
end

structure ReplEmulatorMain = Main (struct val name = "prolog/repl/emulator" val tests = ReplEmulatorTest.tests end)
val () = ReplEmulatorMain.main ()
