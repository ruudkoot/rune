(* libraries: test/unit *)
(* Unit and end-to-end tests for Milestone M10:
   On-demand eval support layer (`bin/rscheme.eval.layer`), delta unit
   filtering with zero duplicate unit identities, static eval-reachability,
   runtime hygienic macros, and cross-boundary higher-order closures /
   `call/cc` / `dynamic-wind` / `with-exception-handler`
   (docs/plans/language/scheme.md, D7, M10). *)
structure ScmEvalLayerTest =
struct
  val check = Expect.that
  val vmHeapLimitFlag = "--heap-limit 536870912"

  val tempDirs : string list ref = ref []

  fun rmrf path =
    if OS.FileSys.isDir path handle OS.SysErr _ => false then
      let val ds = OS.FileSys.openDir path in
        (let
           fun loop () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME "." => loop ()
             | SOME ".." => loop ()
             | SOME name => (rmrf (path ^ "/" ^ name); loop ())
         in
           loop ()
         end
         handle e => (OS.FileSys.closeDir ds; raise e));
        OS.FileSys.closeDir ds;
        OS.FileSys.remove path handle OS.SysErr _ => ()
      end
    else
      OS.FileSys.remove path handle OS.SysErr _ => ()

  fun cleanupTempDirs () : unit =
    (List.app rmrf (!tempDirs); tempDirs := [])

  fun mkTempDir (prefix : string) : string =
    let
      val base =
        case OS.Process.getEnv "TMPDIR" of
          SOME d => d
        | NONE => "/tmp"
      val ms = LargeInt.toString (Time.toMilliseconds (Time.now ()))
      fun tryMk n =
        let val dir = base ^ "/" ^ prefix ^ "_" ^ ms ^ "_" ^ Int.toString n in
          if OS.FileSys.access (dir, []) then tryMk (n + 1)
          else (OS.FileSys.mkDir dir; dir)
               handle e as OS.SysErr _ => if OS.FileSys.access (dir, []) then tryMk (n + 1) else raise e   (* made meanwhile *)
        end
      val dir = tryMk 0
    in
      tempDirs := dir :: !tempDirs;
      dir
    end

  fun shellQuote (s : string) : string =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"

  fun readAllText (path : string) : string =
    let val ins = TextIO.openIn path in
      TextIO.inputAll ins before TextIO.closeIn ins
    end handle IO.Io _ => ""

  fun readAllBytes (path : string) : Word8Vector.vector =
    let val ins = BinIO.openIn path in
      BinIO.inputAll ins before BinIO.closeIn ins
    end

  fun writeFile (path : string, text : string) : unit =
    let val outs = TextIO.openOut path in
      TextIO.output (outs, text);
      TextIO.closeOut outs
    end

  fun runCmd (cmd : string) : bool * string =
    let
      val dir = mkTempDir "scm_eval_cmd"
      val outFile = dir ^ "/out.txt"
      val st = OS.Process.system (cmd ^ " </dev/null >" ^ shellQuote outFile ^ " 2>&1")
      val out = readAllText outFile
    in
      (OS.Process.isSuccess st, out)
    end

  fun needCmd (label : string, cmd : string) : string =
    let val (ok, out) = runCmd cmd in
      if ok then out
      else Expect.fail (label ^ " failed (" ^ cmd ^ "): " ^ out)
    end

  fun fileSize (path : string) : int =
    Word8Vector.length (readAllBytes path)

  (* ---- Parse RUNU v4 header to extract Link.unitCode.identity ---- *)

  fun u32At (vec : Word8Vector.vector, off : int) : int =
    let
      fun b i = Word8.toInt (Word8Vector.sub (vec, off + i))
    in
      b 0 + 256 * (b 1 + 256 * (b 2 + 256 * b 3))
    end

  fun readUnitIdentity (rbuPath : string) : string =
    let
      val vec = readAllBytes rbuPath
      val magic = Byte.bytesToString (Word8Vector.tabulate (4, fn i => Word8Vector.sub (vec, i)))
      val () = if magic = "RUNU" then () else Expect.fail ("bad RUNU magic in " ^ rbuPath)
      val ver = u32At (vec, 4)
      val () = if ver = 4 then () else Expect.fail ("unexpected RUNU version in " ^ rbuPath)
      val idLen = u32At (vec, 16)
    in
      Byte.bytesToString (Word8Vector.tabulate (idLen, fn i => Word8Vector.sub (vec, 20 + i)))
    end

  fun readManifestPaths (dir : string) : string list =
    let
      val content = readAllText (dir ^ "/units")
      val rawLines = String.fields (fn c => c = #"\n") content
      fun resolve l =
        if OS.FileSys.access (l, []) then l
        else
          let val rel = dir ^ "/" ^ l in
            if OS.FileSys.access (rel, []) then rel
            else dir ^ "/" ^ OS.Path.file l
          end
    in
      List.mapPartial (fn l =>
        let val t = String.translate (fn c => if Char.isSpace c then "" else String.str c) l in
          if t = "" then NONE else SOME (resolve t)
        end) rawLines
    end

  (* ---- Helper: run program across ScmInterp, runevm tiers, and runevm-stack ---- *)

  fun verifyAllEngines (label : string, langFlag : string, scmFile : string, expected : string) : unit =
    let
      val dir = mkTempDir ("scm_eval_eng_" ^ label)
      val regO2 = dir ^ "/reg_o2.rbc"
      val regO0 = dir ^ "/reg_o0.rbc"
      val stkO2 = dir ^ "/stk_o2.rbc"

      val interpOut = needCmd (label ^ " ScmInterp",
        "timeout 60 bin/rscheme " ^ langFlag ^ " " ^ shellQuote scmFile)
      val () = Expect.eq (fn s => s) (label ^ " ScmInterp", expected, fn () => interpOut)

      val _ = needCmd (label ^ " compile reg -O2",
        "timeout 120 bin/rscheme " ^ langFlag ^ " -O2 --lint=2 " ^ shellQuote scmFile ^ " -o " ^ shellQuote regO2)
      val _ = needCmd (label ^ " compile reg -O0",
        "timeout 120 bin/rscheme " ^ langFlag ^ " -O0 --lint=2 " ^ shellQuote scmFile ^ " -o " ^ shellQuote regO0)
      val _ = needCmd (label ^ " compile stack -O2",
        "timeout 120 bin/rscheme " ^ langFlag ^ " --target=stack -O2 --lint=2 " ^ shellQuote scmFile ^ " -o " ^ shellQuote stkO2)

      val rT0 = needCmd (label ^ " runevm --jit=off",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " --jit=off " ^ shellQuote regO2)
      val rT1 = needCmd (label ^ " runevm --jit=baseline",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " --jit=baseline --jit-calls=1 " ^ shellQuote regO2)
      val rT2 = needCmd (label ^ " runevm --jit=all",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " --jit=all " ^ shellQuote regO2)
      val rO0 = needCmd (label ^ " runevm -O0",
        "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote regO0)
      val sO2 = needCmd (label ^ " runevm-stack",
        "timeout 60 bin/runevm-stack " ^ vmHeapLimitFlag ^ " " ^ shellQuote stkO2)
    in
      Expect.eq (fn s => s) (label ^ " runevm jit=off", expected, fn () => rT0);
      Expect.eq (fn s => s) (label ^ " runevm jit=baseline", expected, fn () => rT1);
      Expect.eq (fn s => s) (label ^ " runevm jit=all", expected, fn () => rT2);
      Expect.eq (fn s => s) (label ^ " runevm -O0", expected, fn () => rO0);
      Expect.eq (fn s => s) (label ^ " runevm-stack", expected, fn () => sO2)
    end

  (* ---- 1. Delta layer identities & zero duplicate units ---- *)

  fun testDeltaLayerIdentities () : unit =
    let
      fun checkTarget tgt =
        let
          val supDir = "bin/rscheme.support.layer/" ^ tgt
          val evalDir = "bin/rscheme.eval.layer/" ^ tgt
          val supPaths = readManifestPaths supDir
          val evalPaths = readManifestPaths evalDir
          val supIds = List.map readUnitIdentity supPaths
          val evalIds = List.map readUnitIdentity evalPaths
          val evalNames = List.map OS.Path.file evalPaths

          fun mem (x, xs) = List.exists (fn y => y = x) xs
          fun hasDup [] = false
            | hasDup (x :: xs) = mem (x, xs) orelse hasDup xs

          val overlap = List.filter (fn eid => mem (eid, supIds)) evalIds
          val forbiddenPrefixes = [
            "initial", "pervasive", "basis", "scm_val", "scm_num",
            "scm_control", "scm_support", "support_entry", "epilogue"
          ]
          val badUnits =
            List.filter (fn fnm =>
              List.exists (fn p => String.isSubstring p fnm) forbiddenPrefixes) evalNames
        in
          check (tgt ^ " support.layer non-empty", not (null supIds));
          check (tgt ^ " eval.layer non-empty", not (null evalIds));
          (* 71: 48 prior + 11 split *_sig.sml units across syntax/core/expand/
             scm_eval_bridge + 12 transitive library units pulled in by Sexpr
             migration (list_sort_{sig,}, binary_search_{sig,}, graph_{sig,},
             width_data, display_width_{sig,}, source_pos_{sig,}, pretty_{sig,},
             sexpr_{sig,}) *)
          check (tgt ^ " eval.layer has <= 71 delta units (got " ^ Int.toString (List.length evalIds) ^ ")",
                 List.length evalIds <= 71 andalso List.length evalIds < List.length supIds);
          check (tgt ^ " eval.layer has zero duplicate identities within self", not (hasDup evalIds));
          check (tgt ^ " eval.layer has zero overlapping identities with support.layer", null overlap);
          check (tgt ^ " eval.layer excludes shared runtime/basis/epilogue units", null badUnits);
          check (tgt ^ " eval.layer contains scm_eval_bridge",
                 List.exists (fn f => String.isSubstring "scm_eval_bridge" f) evalNames);
          check (tgt ^ " eval.layer contains eval_entry",
                 List.exists (fn f => String.isSubstring "eval_entry" f) evalNames);
          check (tgt ^ " eval.layer contains scm_expand",
                 List.exists (fn f => String.isSubstring "scm_expand" f) evalNames);
          check (tgt ^ " eval.layer contains scm_interp",
                 List.exists (fn f => String.isSubstring "scm_interp" f) evalNames)
        end
    in
      checkTarget "registers";
      checkTarget "stack"
    end

  (* ---- 2. Static eval-reachability & .rbc size check ---- *)

  fun testStaticEvalReachability () : unit =
    let
      val dir = mkTempDir "scm_eval_reach"
      val nonEvalFile = dir ^ "/non_eval.scm"
      val shadowFile = dir ^ "/shadow_eval.scm"
      val quotedFile = dir ^ "/quoted_eval.scm"
      val directEvalFile = dir ^ "/direct_eval.scm"
      val hofEvalFile = dir ^ "/hof_eval.scm"
      val applyEvalFile = dir ^ "/apply_eval.scm"

      val () = writeFile (nonEvalFile, "(display (+ 1 2)) (newline)\n")
      val () = writeFile (shadowFile, "(let ((eval (lambda (x) (+ x 1)))) (display (eval 41)) (newline))\n")
      val () = writeFile (quotedFile, "(write '(eval load environment interaction-environment)) (newline)\n")
      val () = writeFile (directEvalFile, "(display (eval '(+ 1 2) (interaction-environment))) (newline)\n")
      val () = writeFile (hofEvalFile, "(let ((f eval)) (display (f '(+ 1 2) (interaction-environment))) (newline))\n")
      val () = writeFile (applyEvalFile, "(display (apply eval (list '(+ 1 2) (interaction-environment)))) (newline)\n")

      val nonEvalReg = dir ^ "/non_eval_reg.rbc"
      val shadowReg = dir ^ "/shadow_reg.rbc"
      val quotedReg = dir ^ "/quoted_reg.rbc"
      val directReg = dir ^ "/direct_reg.rbc"
      val hofReg = dir ^ "/hof_reg.rbc"
      val applyReg = dir ^ "/apply_reg.rbc"
      val nonEvalStk = dir ^ "/non_eval_stk.rbc"
      val directStk = dir ^ "/direct_stk.rbc"

      (* Non-eval R5RS programs must NOT touch eval.layer (even when --eval-support is nonexistent!) *)
      val _ = needCmd ("non-eval r5rs omits eval.layer",
        "timeout 120 bin/rscheme --language=r5rs --eval-support /tmp/nonexistent_eval_layer_xyz "
        ^ shellQuote nonEvalFile ^ " -o " ^ shellQuote nonEvalReg)
      val _ = needCmd ("shadowed eval omits eval.layer",
        "timeout 120 bin/rscheme --language=r5rs --eval-support /tmp/nonexistent_eval_layer_xyz "
        ^ shellQuote shadowFile ^ " -o " ^ shellQuote shadowReg)
      val _ = needCmd ("quoted eval omits eval.layer",
        "timeout 120 bin/rscheme --language=r5rs --eval-support /tmp/nonexistent_eval_layer_xyz "
        ^ shellQuote quotedFile ^ " -o " ^ shellQuote quotedReg)
      val _ = needCmd ("non-eval stack",
        "timeout 120 bin/rscheme --language=r5rs --target=stack --eval-support /tmp/nonexistent_eval_layer_xyz "
        ^ shellQuote nonEvalFile ^ " -o " ^ shellQuote nonEvalStk)

      (* Eval-referencing program MUST reject missing eval.layer *)
      val (okMissing, errMissing) = runCmd (
        "timeout 60 bin/rscheme --language=r5rs --eval-support /tmp/nonexistent_eval_layer_xyz "
        ^ shellQuote directEvalFile ^ " -o " ^ shellQuote (dir ^ "/fail.rbc"))
      val () = check ("eval program fails when eval.layer missing",
        not okMissing andalso String.isSubstring "eval" errMissing)

      (* Direct, higher-order, and apply references to eval MUST link eval.layer *)
      val _ = needCmd ("direct eval reg",
        "timeout 120 bin/rscheme --language=r5rs " ^ shellQuote directEvalFile ^ " -o " ^ shellQuote directReg)
      val _ = needCmd ("hof eval reg",
        "timeout 120 bin/rscheme --language=r5rs " ^ shellQuote hofEvalFile ^ " -o " ^ shellQuote hofReg)
      val _ = needCmd ("apply eval reg",
        "timeout 120 bin/rscheme --language=r5rs " ^ shellQuote applyEvalFile ^ " -o " ^ shellQuote applyReg)
      val _ = needCmd ("direct eval stack",
        "timeout 120 bin/rscheme --language=r5rs --target=stack " ^ shellQuote directEvalFile ^ " -o " ^ shellQuote directStk)

      val szNonEvalReg = fileSize nonEvalReg
      val szShadowReg = fileSize shadowReg
      val szDirectReg = fileSize directReg
      val szHofReg = fileSize hofReg
      val szApplyReg = fileSize applyReg
      val szNonEvalStk = fileSize nonEvalStk
      val szDirectStk = fileSize directStk
    in
      check ("non-eval reg rbc (" ^ Int.toString szNonEvalReg ^ ") strictly smaller than eval reg rbc ("
             ^ Int.toString szDirectReg ^ ")", szNonEvalReg < szDirectReg);
      check ("shadowed eval reg rbc strictly smaller than eval reg rbc", szShadowReg < szDirectReg);
      check ("non-eval stack rbc (" ^ Int.toString szNonEvalStk ^ ") strictly smaller than eval stack rbc ("
             ^ Int.toString szDirectStk ^ ")", szNonEvalStk < szDirectStk);
      check ("hof eval reg rbc links eval.layer", szHofReg > szNonEvalReg);
      check ("apply eval reg rbc links eval.layer", szApplyReg > szNonEvalReg);

      Expect.eq (fn s => s) ("non-eval out", "3\n", fn () =>
        needCmd ("run non-eval", "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote nonEvalReg));
      Expect.eq (fn s => s) ("shadowed eval out", "42\n", fn () =>
        needCmd ("run shadow", "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote shadowReg));
      Expect.eq (fn s => s) ("quoted eval out", "(eval load environment interaction-environment)\n", fn () =>
        needCmd ("run quoted", "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote quotedReg));
      Expect.eq (fn s => s) ("direct eval out", "3\n", fn () =>
        needCmd ("run direct", "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote directReg));
      Expect.eq (fn s => s) ("hof eval out", "3\n", fn () =>
        needCmd ("run hof", "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote hofReg));
      Expect.eq (fn s => s) ("apply eval out", "3\n", fn () =>
        needCmd ("run apply", "timeout 60 bin/runevm " ^ vmHeapLimitFlag ^ " " ^ shellQuote applyReg));
      Expect.eq (fn s => s) ("direct eval stack out", "3\n", fn () =>
        needCmd ("run direct stk", "timeout 60 bin/runevm-stack " ^ vmHeapLimitFlag ^ " " ^ shellQuote directStk))
    end

  (* ---- 3. Runtime eval, load, hygienic macros & environments ---- *)

  fun testRuntimeEvalAndMacros () : unit =
    let
      val dir = mkTempDir "scm_eval_mac"
      val loadTarget = dir ^ "/loaded_lib.scm"
      val () = writeFile (loadTarget,
        "(define loaded-base 100)\n\
        \(define-syntax add-base\n\
        \  (syntax-rules ()\n\
        \    ((add-base x) (let ((t loaded-base)) (+ x t)))))\n")

      val progFile = dir ^ "/eval_macros.scm"
      val () = writeFile (progFile,
        "(define env (interaction-environment))\n\
        \(eval '(define x 10) env)\n\
        \(eval '(set! x (+ x 32)) env)\n\
        \(display (eval 'x env))\n\
        \(display \" \")\n\
        \(eval '(define-syntax my-or\n\
        \         (syntax-rules ()\n\
        \           ((my-or a b)\n\
        \            (let ((t a)) (if t t b)))))\n\
        \      env)\n\
        \(display (eval '(let ((t 99)) (my-or #f t)) env))\n\
        \(display \" \")\n\
        \(load " ^ shellQuoteDouble loadTarget ^ ")\n\
        \(display (eval '(let ((t 7)) (add-base t)) env))\n\
        \(display \" \")\n\
        \(display (eval '((lambda (a) a) 55) (null-environment 5)))\n\
        \(display \" \")\n\
        \(display (eval '(let-syntax ((m (syntax-rules () ((m z) (quote z))))) (m ok)) (null-environment 5)))\n\
        \(display \" \")\n\
        \(display (eval '(+ 20 22) (scheme-report-environment 5)))\n\
        \(display \" \")\n\
        \(display (eval '(let ()\n\
        \                  (define-syntax r6-inc\n\
        \                    (lambda (stx)\n\
        \                      (syntax-case stx ()\n\
        \                        ((_ e) (quasisyntax (+ (unsyntax (syntax e)) 1))))))\n\
        \                  (r6-inc 40))\n\
        \                (environment '(rnrs))))\n\
        \(newline)\n")
    in
      verifyAllEngines ("eval-macros", "--language=r7rs-small", progFile, "42 99 107 55 ok 42 41\n")
    end

  and shellQuoteDouble (s : string) : string =
    "\"" ^ String.translate (fn #"\"" => "\\\"" | #"\\" => "\\\\" | c => String.str c) s ^ "\""

  (* ---- 4. Cross-boundary closures, call/cc, dynamic-wind & exceptions ---- *)

  fun testCrossBoundaryControl () : unit =
    let
      val dir = mkTempDir "scm_eval_ctrl"
      val progFile = dir ^ "/cross_ctrl.scm"
      val () = writeFile (progFile,
        "(define env (interaction-environment))\n\
        \(define ev-inc (eval '(lambda (x) (+ x 1)) env))\n\
        \(define ev-apply (eval '(lambda (g x) (+ 100 (g x))) env))\n\
        \(define saved-k #f)\n\
        \(define save-k (lambda (k) (set! saved-k k)))\n\
        \(define dw-k #f)\n\
        \(define save-dw-k (lambda (k) (set! dw-k k)))\n\
        \(define runner\n\
        \  (eval '(lambda (thunk)\n\
        \           (dynamic-wind\n\
        \             (lambda () (display \"EB:\"))\n\
        \             thunk\n\
        \             (lambda () (display \":EA \"))))\n\
        \        env))\n\
        \(define edw-k #f)\n\
        \(define ev-with-exn\n\
        \  (eval '(lambda (h th)\n\
        \           (with-exception-handler h th))\n\
        \        env))\n\
        \;; 1. Compiled HOF calling eval'd lambda\n\
        \(write (map ev-inc '(10 20 30)))\n\
        \(display \" \")\n\
        \;; 2. Eval'd HOF calling compiled closure\n\
        \(display (ev-apply (lambda (n) (* n 3)) 7))\n\
        \(display \" \")\n\
        \;; 3. Compiled call/cc escaping from inside eval'd HOF\n\
        \(display (call/cc (lambda (k) (ev-apply (lambda (n) (k (+ n 5))) 37))))\n\
        \(display \" \")\n\
        \;; 4a. Eval'd lambda call/cc captured via compiled callback and re-invoked from compiled code\n\
        \(display (+ 1000 ((eval '(lambda (save) (+ 1 (call/cc (lambda (k) (save k) 2)))) env) save-k)))\n\
        \(display \" \")\n\
        \(if saved-k\n\
        \    (let ((k saved-k))\n\
        \      (set! saved-k #f)\n\
        \      (k 20)))\n\
        \;; 4b. Direct eval top-level call/cc captured inside eval and re-invoked from compiled code\n\
        \(eval '(define ek #f) env)\n\
        \(display (+ 2000 (eval '(+ 1 (call/cc (lambda (k) (set! ek k) 2))) env)))\n\
        \(display \" \")\n\
        \(let ((k (eval 'ek env)))\n\
        \  (if k\n\
        \      (begin\n\
        \        (eval '(set! ek #f) env)\n\
        \        (k 20))))\n\
        \;; 5. Compiled dynamic-wind wrapping eval'd call/cc\n\
        \(dynamic-wind\n\
        \  (lambda () (display \"B:\"))\n\
        \  (lambda ()\n\
        \    (display ((eval '(lambda (save) (+ 10 (call/cc (lambda (k) (save k) 5)))) env) save-dw-k)))\n\
        \  (lambda () (display \":A \")))\n\
        \(if dw-k\n\
        \    (let ((k dw-k))\n\
        \      (set! dw-k #f)\n\
        \      (k 32)))\n\
        \;; 6. Eval'd dynamic-wind wrapping compiled call/cc\n\
        \(display (runner (lambda () (+ 1 (call/cc (lambda (k) (set! edw-k k) 10))))))\n\
        \(display \" \")\n\
        \(if edw-k\n\
        \    (let ((k edw-k))\n\
        \      (set! edw-k #f)\n\
        \      (k 99)))\n\
        \;; 7. Cross-boundary with-exception-handler (compiled -> eval raise, eval -> compiled raise-continuable)\n\
        \(display\n\
        \  (call/cc (lambda (esc)\n\
        \    (with-exception-handler\n\
        \      (lambda (e) (esc (+ e 200)))\n\
        \      (lambda () (eval '(raise 7) env))))))\n\
        \(display \" \")\n\
        \(display\n\
        \  (ev-with-exn (eval '(lambda (e) (+ e 10)) env)\n\
        \               (lambda () (+ 1 (raise-continuable 50)))))\n\
        \(display \" \")\n\
        \;; 8. Cross-boundary values / call-with-values\n\
        \(display (call-with-values (lambda () (eval '(values 3 4 5) env)) +))\n\
        \(newline)\n")
      val expected = "(11 21 31) 121 42 1003 1021 2003 2021 B:15:A B:42:A EB::EA 11 EB::EA 100 207 61 12\n"
    in
      verifyAllEngines ("cross-ctrl", "--language=r7rs-small", progFile, expected)
    end
end

structure ScmEvalLayerTestMain = Main (struct
  val name = "scm-eval-layer"
  val tests = Test.describe "scm-eval-layer" [
    Test.it "delta-layer-identities" (fn () =>
      (ScmEvalLayerTest.testDeltaLayerIdentities (); ScmEvalLayerTest.cleanupTempDirs ())
      handle e => (ScmEvalLayerTest.cleanupTempDirs (); raise e)),
    Test.it "static-eval-reachability" (fn () =>
      (ScmEvalLayerTest.testStaticEvalReachability (); ScmEvalLayerTest.cleanupTempDirs ())
      handle e => (ScmEvalLayerTest.cleanupTempDirs (); raise e)),
    Test.it "runtime-eval-and-macros" (fn () =>
      (ScmEvalLayerTest.testRuntimeEvalAndMacros (); ScmEvalLayerTest.cleanupTempDirs ())
      handle e => (ScmEvalLayerTest.cleanupTempDirs (); raise e)),
    Test.it "cross-boundary-control" (fn () =>
      (ScmEvalLayerTest.testCrossBoundaryControl (); ScmEvalLayerTest.cleanupTempDirs ())
      handle e => (ScmEvalLayerTest.cleanupTempDirs (); raise e))
  ]
end)
val () = ScmEvalLayerTestMain.main ()
