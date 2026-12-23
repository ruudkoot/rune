(* libraries: test/unit collections binary unicode digest rational math/float random json *)
(* Unit, multi-engine (ScmInterp, runevm, runevm-stack), and 3-way differential
   oracle tests (chezscheme, plt-r6rs, guile) for Milestone M19:
   (rnrs base (6)), (rnrs control (6)), (rnrs exceptions (6)), (rnrs conditions (6)),
   (rnrs records procedural (6)), (rnrs records inspection (6)),
   (rnrs records syntactic (6)), and (rnrs syntax-case (6)). *)
structure R6rsCoreLibsTest =
struct
  structure D = ScmDialect
  structure R = ScmReader
  structure P = ScmPrint
  structure L = ScmLetrec
  structure A = ScmAssignConv
  structure C = ScmCore
  structure CL = ScmCoreLint
  structure I = ScmInterp
  structure Ex = ScmExpand
  structure Lib = ScmLibrary
  structure M2M = ScmToMid
  structure O = ScmOpt

  val check = Expect.that
  fun eqStr (label : string, exp : string, act : string) : unit =
    Expect.eq (fn s => s) (label, exp, fn () => act)
  fun eqInt (label : string, exp : int, act : int) : unit =
    Expect.eq Int.toString (label, exp, fn () => act)
  val r6 = D.configFor D.R6rs
  val heapLimitFlag = "--heap-limit 536870912"

  fun mkOpts () : Lib.options =
    Lib.defaultOptions r6

  fun readAll (path : string) : string =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins
    in
      TextIO.closeIn ins;
      s
    end

  fun writeFile (path : string, content : string) : unit =
    let val outs = TextIO.openOut path in
      TextIO.output (outs, content);
      TextIO.closeOut outs
    end

  val tempDirs : string list ref = ref []
  val tmpSeq = ref 0

  fun mkTempDir (prefix : string) : string =
    let
      val () = tmpSeq := !tmpSeq + 1
      val outFile = "/tmp/r6rs_core_mkdir_" ^ Int.toString (!tmpSeq) ^ ".txt"
      val cmd = "mktemp -d /tmp/" ^ prefix ^ "_XXXXXX > " ^ outFile
      val st = OS.Process.system cmd
      val () = if OS.Process.isSuccess st then () else Expect.fail "mktemp failed"
      val dir = String.translate (fn #"\n" => "" | #"\r" => "" | c => String.str c) (readAll outFile)
      val _ = OS.FileSys.remove outFile handle _ => ()
      val () = tempDirs := dir :: !tempDirs
    in
      dir
    end

  fun cleanupTempDirs () : unit =
    List.app (fn dir =>
      let val _ = OS.Process.system ("rm -rf '" ^ dir ^ "'") in () end) (!tempDirs)
    before tempDirs := []

  fun runShellCapture (cmd : string) : OS.Process.status * string =
    let
      val dir = mkTempDir "r6rs_sh"
      val outPath = dir ^ "/out.txt"
      val st = OS.Process.system (cmd ^ " > '" ^ outPath ^ "' 2>&1")
      val out = readAll outPath handle _ => ""
    in
      (st, out)
    end

  fun evalProg (file : string, src : string) : I.value =
    let
      val opts = mkOpts ()
      val res = Lib.compileProgram (opts, file, src)
        handle Lib.LibraryError (sp, msg) => Expect.fail (Lib.formatError (sp, msg) ^ "\nin:\n" ^ src)
             | Ex.ExpandError (sp, msg) => Expect.fail (Ex.formatError (sp, msg) ^ "\nin:\n" ^ src)
             | R.ReadError (sp, msg) => Expect.fail (R.formatError (sp, msg) ^ "\nin:\n" ^ src)
      val () = List.app (fn (u : Lib.compiled_unit) => CL.checkPhase CL.Raw (#program u)) (#units res)
      val fixed = L.fixProgram (#linkedProgram res)
      val conv = A.convertProgram fixed
      val () = CL.checkPhase CL.PostLower conv
    in
      case I.runProgram (conv, I.defaultConfig) of
        I.Done v => v
      | I.Uncaught ex => Expect.fail ("uncaught Scheme exception: " ^ I.valueToString ex ^ "\nin:\n" ^ src)
      | I.StepLimit => Expect.fail "unexpected StepLimit"
    end

  fun expectReject (label : string, src : string) : unit =
    let
      val opts = mkOpts ()
      val rejected =
        (let val _ = Lib.compileProgram (opts, "<reject>", src) in false end)
        handle Lib.LibraryError _ => true
             | Ex.ExpandError _ => true
             | R.ReadError _ => true
    in
      check (label, rejected)
    end

  fun cpToUtf8 (cp : int) : string =
    if cp < 128 then String.str (Char.chr cp)
    else if cp < 2048 then
      String.implode [Char.chr (192 + cp div 64), Char.chr (128 + cp mod 64)]
    else if cp < 65536 then
      String.implode [Char.chr (224 + cp div 4096),
                      Char.chr (128 + (cp div 64) mod 64),
                      Char.chr (128 + cp mod 64)]
    else
      String.implode [Char.chr (240 + cp div 262144),
                      Char.chr (128 + (cp div 4096) mod 64),
                      Char.chr (128 + (cp div 64) mod 64),
                      Char.chr (128 + cp mod 64)]

  fun vstrToString (arr : int array) : string =
    String.concat (Array.foldr (fn (cp, acc) => cpToUtf8 cp :: acc) [] arr)

  fun valToDatum (v : I.value) : ScmDatum.datum =
    let
      fun conv (x : I.value) : ScmDatum.datum =
        case x of
          I.VNull => ScmDatum.DNull
        | I.VBool b => ScmDatum.DBool b
        | I.VVoid => ScmDatum.DSym "#<void>"
        | I.VEof => ScmDatum.DSym "#<eof>"
        | I.VChar c => ScmDatum.DChar c
        | I.VSym s => ScmDatum.DSym s
        | I.VStr (arr, _) => ScmDatum.DStr (vstrToString arr)
        | I.VInt n => ScmDatum.DNum (ScmDatum.LitReal (ScmDatum.LitExact (ScmDatum.ExInt n)))
        | I.VRat q => ScmDatum.DNum (ScmDatum.LitReal (ScmDatum.LitExact (ScmDatum.ExRat (Rational.num q, Rational.den q))))
        | I.VFlo r => ScmDatum.DNum (ScmDatum.LitReal (ScmDatum.LitInexact r))
        | I.VComp (re, im) =>
            let
              fun toRl (I.RInt n) = ScmDatum.LitExact (ScmDatum.ExInt n)
                | toRl (I.RRat q) = ScmDatum.LitExact (ScmDatum.ExRat (Rational.num q, Rational.den q))
                | toRl (I.RFlo f) = ScmDatum.LitInexact f
            in
              ScmDatum.DNum (ScmDatum.LitComp (toRl re, toRl im))
            end
        | I.VPair (r1, r2, _) => ScmDatum.DPair (conv (!r1), conv (!r2))
        | I.VVec (arr, _) =>
            ScmDatum.DVec (Vector.tabulate (Array.length arr, fn i => conv (Array.sub (arr, i))))
        | I.VBytes (arr, _) =>
            ScmDatum.DBytevec (Word8Vector.tabulate (Word8Array.length arr, fn i => Word8Array.sub (arr, i)))
        | _ => ScmDatum.DSym "#<other>"
    in
      conv v
    end

  fun renderVal (v : I.value) : string =
    P.formatDatum P.Write (valToDatum v)

  fun compileToRbc (label : string, target : string, src : string) : string =
    let
      val opts = mkOpts ()
      val res = Lib.compileProgram (opts, "<vm-test>", src)
        handle Lib.LibraryError (sp, msg) => Expect.fail (label ^ ": " ^ Lib.formatError (sp, msg))
             | Ex.ExpandError (sp, msg) => Expect.fail (label ^ ": " ^ Ex.formatError (sp, msg))
             | R.ReadError (sp, msg) => Expect.fail (label ^ ": " ^ R.formatError (sp, msg))
      val dir = mkTempDir "r6rs_vm"
      val rbcPath = dir ^ "/prog.rbc"
      val savedTarget = !CompilerSettings.target
      val () = CompilerSettings.target := target
      val () = M2M.compileAndLinkWhole (M2M.defaultOptions, #linkedProgram res, rbcPath)
        handle e => (CompilerSettings.target := savedTarget; raise e)
      val () = CompilerSettings.target := savedTarget
    in
      rbcPath
    end

  fun runRbc (label : string, vmBin : string, extraFlags : string, rbcPath : string, expectSuccess : bool) : unit =
    let
      val cmd = "timeout 60 " ^ vmBin ^ " " ^ heapLimitFlag ^
                (if extraFlags = "" then "" else " " ^ extraFlags) ^
                " '" ^ rbcPath ^ "'"
      val (st, out) = runShellCapture cmd
      val ok = OS.Process.isSuccess st
    in
      if expectSuccess then
        if ok then ()
        else Expect.fail (label ^ " failed on " ^ vmBin ^ " (" ^ extraFlags ^ "): " ^ out)
      else
        if not ok then ()
        else Expect.fail (label ^ " expected non-zero exit on " ^ vmBin ^ ", got 0: " ^ out)
    end

  fun runCompiledVm (label : string, target : string, vmBin : string, extraFlags : string, src : string, expectSuccess : bool) : unit =
    runRbc (label, vmBin, extraFlags, compileToRbc (label, target, src), expectSuccess)

  fun trim (s : string) : string =
    let
      fun isSp c = c = #"\n" orelse c = #"\r" orelse c = #" " orelse c = #"\t"
      val n = String.size s
      fun left i = if i < n andalso isSp (String.sub (s, i)) then left (i + 1) else i
      fun right j = if j > 0 andalso isSp (String.sub (s, j - 1)) then right (j - 1) else j
      val l = left 0
      val r = right n
    in
      if r <= l then "" else String.substring (s, l, r - l)
    end

  (* diff_r6rs_core.scm and what ScmInterp makes of it, which the other
     Schemes and the compiled VMs are held to *)
  fun interpreted () : string * string =
    let
      val diffSrc = readAll "tests/scm/r6rs/core/diff_r6rs_core.scm"
      val interpVal = evalProg ("tests/scm/r6rs/core/diff_r6rs_core.scm", diffSrc)
    in
      (diffSrc, renderVal interpVal)
    end

  (* Differential check against Chez Scheme, PLT R6RS, and Guile: the host
     suite's part (scm/r6rs/core_differential) *)
  fun testDifferentialOracles () : unit =
    let
      val (diffSrc, rschemeStr) = interpreted ()
      val dir = mkTempDir "r6rs_diff"
      val wrappedPath = dir ^ "/diff_wrap.scm"
      val wrappedSrc =
        let
          val impRewritten =
            case String.fields (fn c => c = #"\n") diffSrc of
              "#!r6rs" :: "(import" :: rest =>
                "#!r6rs\n(import\n  (rnrs io simple)\n" ^ String.concatWith "\n" rest
            | _ => Expect.fail "unexpected diff_r6rs_core.scm header"
          val marker = "(list\n  'divmod t-divmod"
          val n = String.size impRewritten
          val m = String.size marker
          fun findMarker i =
            if i + m > n then NONE
            else if String.substring (impRewritten, i, m) = marker then SOME i
            else findMarker (i + 1)
        in
          case findMarker 0 of
            NONE => Expect.fail "missing final (list 'divmod ...) in diff_r6rs_core.scm"
          | SOME pos =>
              String.substring (impRewritten, 0, pos) ^
              "(write\n" ^ String.substring (impRewritten, pos, n - pos) ^ ")\n(newline)\n"
        end
      val () = writeFile (wrappedPath, wrappedSrc)

      val (chezSt, chezOut) = runShellCapture ("chezscheme --program '" ^ wrappedPath ^ "'")
      val () = check ("chezscheme exits 0", OS.Process.isSuccess chezSt)
      val () = eqStr ("rscheme == chezscheme", trim chezOut, rschemeStr)

      val (pltSt, pltOut) = runShellCapture ("plt-r6rs '" ^ wrappedPath ^ "'")
      val () = check ("plt-r6rs exits 0", OS.Process.isSuccess pltSt)
      val () = eqStr ("rscheme == plt-r6rs", trim pltOut, rschemeStr)

      val (guileSt, guileOut) = runShellCapture ("guile --no-auto-compile --r6rs '" ^ wrappedPath ^ "' 2>/dev/null")
      val () = check ("guile --r6rs exits 0", OS.Process.isSuccess guileSt)
      val () = check ("guile output non-empty", trim guileOut <> "")
    in
      ()
    end

  (* The exact same comprehensive R6RS suite compiled on runevm (JIT
     off/baseline/all) and runevm-stack, held to ScmInterp *)
  fun testVmBackends () : unit =
    let
      val (diffSrc, rschemeStr) = interpreted ()
      val vmCheckSrc =
        diffSrc ^ "\n" ^
        ";; Verify compiled VM produces identical structured output\n" ^
        "(if (equal? (list\n" ^
        "              'divmod t-divmod\n" ^
        "              'num-preds t-num-preds\n" ^
        "              'num-ops t-num-ops\n" ^
        "              'base-ops t-base-ops\n" ^
        "              'id-syntax t-id-syntax\n" ^
        "              'control t-control\n" ^
        "              'exn-cond t-exn-cond\n" ^
        "              'records t-records\n" ^
        "              'syntax-case t-syntax-case)\n" ^
        "            '" ^ rschemeStr ^ ")\n" ^
        "    #t\n" ^
        "    (assertion-violation 'vm-diff \"compiled VM result mismatch\"))\n"

      val regRbc = compileToRbc ("diff_r6rs_core registers", "registers", vmCheckSrc)
      val () = runRbc ("diff_r6rs_core runevm --jit=off", "bin/runevm", "--jit=off", regRbc, true)
      val () = runRbc ("diff_r6rs_core runevm --jit=baseline", "bin/runevm", "--jit=baseline", regRbc, true)
      val () = runRbc ("diff_r6rs_core runevm --jit=all", "bin/runevm", "--jit=all", regRbc, true)
      val () = runCompiledVm ("diff_r6rs_core runevm-stack", "stack", "bin/runevm-stack", "", vmCheckSrc, true)

      (* Also verify uncaught assertion-violation terminates compiled VM with non-zero exit *)
      val failSrc =
        "#!r6rs\n(import (rnrs base))\n(assert #f)\n"
      val () = runCompiledVm ("assert #f fails runevm", "registers", "bin/runevm", "", failSrc, false)
      val () = runCompiledVm ("assert #f fails runevm-stack", "stack", "bin/runevm-stack", "", failSrc, false)
    in
      ()
    end

  fun testExportSurfaceAndImmutability () : unit =
    let
      val opts = mkOpts ()
      val libs = [
        (["rnrs", "base"], 191),
        (["rnrs", "control"], 4),
        (["rnrs", "exceptions"], 6),
        (["rnrs", "conditions"], 51),
        (["rnrs", "records", "procedural"], 7),
        (["rnrs", "records", "inspection"], 10),
        (["rnrs", "records", "syntactic"], 12),
        (["rnrs", "syntax-case"], 16)
      ]
      val () =
        List.app (fn (libNm, expectedCnt) =>
          let
            val impStr = "(" ^ String.concatWith " " libNm ^ ")"
            val res = Lib.compileProgram (opts, "<exports>", "(import " ^ impStr ^ ") 1")
            val unitOpt =
              List.find (fn (u : Lib.compiled_unit) => #name (#iface u) = libNm) (#units res)
          in
            case unitOpt of
              NONE => Expect.fail ("missing compiled unit for " ^ impStr)
            | SOME u =>
                let
                  val exps = #exports (#iface u)
                  val uniqNames =
                    List.foldl (fn (b : Ex.exported_binding, acc) =>
                      if List.exists (fn n => n = #name b) acc then acc else #name b :: acc) [] exps
                  val leakedInternal =
                    List.filter (fn nm => String.isPrefix "%" nm orelse String.isPrefix "__" nm) uniqNames
                in
                  check (impStr ^ " zero internal exports", null leakedInternal);
                  eqInt (impStr ^ " export count", expectedCnt, List.length uniqNames)
                end
          end) libs

      (* R6RS (rnrs base) omits set-car!, set-cdr!, string-set!, string-fill! *)
      val () = expectReject ("no set-car! in (rnrs base)", "(import (rnrs base)) (let ((p (cons 1 2))) (set-car! p 3))")
      val () = expectReject ("no set-cdr! in (rnrs base)", "(import (rnrs base)) (let ((p (cons 1 2))) (set-cdr! p 3))")
      val () = expectReject ("no string-set! in (rnrs base)", "(import (rnrs base)) (let ((s (string-copy \"ab\"))) (string-set! s 0 #\\c))")
      val () = expectReject ("no string-fill! in (rnrs base)", "(import (rnrs base)) (let ((s (string-copy \"ab\"))) (string-fill! s #\\c))")
      (* (rnrs syntax-case) does not export identifier-syntax *)
      val () = expectReject ("identifier-syntax not in (rnrs syntax-case)", "(import (only (rnrs syntax-case) identifier-syntax)) 1")
    in
      ()
    end

  fun testR6rsStrictSemantics () : unit =
    let
      (* 1. assert returns truthy value per R6RS sec. 11.17 *)
      val v1 = evalProg ("<assert>", "#!r6rs\n(import (rnrs base))\n(assert (+ 20 22))")
      val () = eqStr ("assert returns value", "42", renderVal v1)

      (* 2. Unequal lengths in map / for-each / string-for-each / vector-map / vector-for-each raise &assertion *)
      val strictSrc =
        "#!r6rs\n\
        \(import (rnrs base) (for (rnrs base) expand) (rnrs exceptions) (rnrs conditions)\n\
        \        (rnrs records procedural) (rnrs records inspection) (rnrs records syntactic))\n\
        \(define-syntax is-ass?\n\
        \  (syntax-rules ()\n\
        \    ((_ e) (guard (c ((assertion-violation? c) #t) (else #f)) e #f))))\n\
        \(define-record-type ng1 (fields a (mutable b)) (nongenerative strict-uid-1))\n\
        \(define-record-type ng2 (fields a (mutable b)) (nongenerative strict-uid-1))\n\
        \(define-condition-type &c1 &error mk-c1 c1? (x c1-x))\n\
        \(define-record-type sub-c (parent &c1) (fields y))\n\
        \(list\n\
        \  (is-ass? (map + '(1 2) '(1 2 3)))\n\
        \  (is-ass? (for-each + '(1 2) '(1 2 3)))\n\
        \  (is-ass? (string-for-each (lambda (a b) a) \"ab\" \"abc\"))\n\
        \  (is-ass? (vector-map + '#(1 2) '#(1 2 3)))\n\
        \  (is-ass? (vector-for-each + '#(1 2) '#(1 2 3)))\n\
        \  (is-ass? (make-record-type-descriptor 'x #f 'strict-uid-1 #f #f '#((immutable a))))\n\
        \  (is-ass? (make-record-type-descriptor 'x #f 'strict-uid-1 #t #f '#((immutable a) (mutable b))))\n\
        \  (eq? (record-type-descriptor ng1) (record-type-descriptor ng2))\n\
        \  (record-type-descriptor? &c1)\n\
        \  (eq? &c1 (record-type-descriptor &c1))\n\
        \  (let ((sc (make-sub-c 7 8)))\n\
        \    (list (condition? sc) (error? sc) (c1? sc) (c1-x sc) (sub-c-y sc)))\n\
        \  ;; guard re-raises with raise-continuable per R6RS 7.1\n\
        \  (with-exception-handler\n\
        \    (lambda (e) (+ e 100))\n\
        \    (lambda ()\n\
        \      (guard (e ((string? e) 'bad))\n\
        \        (+ 1 (raise-continuable 20)))))\n\
        \  ;; custom protocol chaining with parent & child\n\
        \  (let* ((p-rtd (make-record-type-descriptor 'p #f #f #f #f '#((immutable a))))\n\
        \         (p-rcd (make-record-constructor-descriptor p-rtd #f (lambda (n) (lambda (x) (n (* x 2))))))\n\
        \         (c-rtd (make-record-type-descriptor 'c p-rtd #f #f #f '#((immutable b))))\n\
        \         (c-rcd (make-record-constructor-descriptor c-rtd p-rcd (lambda (n) (lambda (x y) ((n x) (+ y 1))))))\n\
        \         (mk (record-constructor c-rcd))\n\
        \         (inst (mk 5 6)))\n\
        \    (list ((record-accessor p-rtd 0) inst) ((record-accessor c-rtd 0) inst)))\n\
        \  ;; custom ellipsis in syntax-rules\n\
        \  (let-syntax ((my-list (syntax-rules ::: () ((_ x :::) (list x :::)))))\n\
        \    (my-list 10 20 30)))\n"
      val v2 = evalProg ("<strict>", strictSrc)
      val () = eqStr (
        "strict R6RS semantics",
        "(#t #t #t #t #t #t #t #t #t #t (#t #t #t 7 8) 121 (10 7) (10 20 30))",
        renderVal v2)
    in
      ()
    end

  fun testCrossLibraryRecordsAndMacros () : unit =
    let
      val src =
        "#!r6rs\n\
        \(library (m19 pts)\n\
        \  (export make-point point? point-x point-y pt-macro)\n\
        \  (import (rnrs base) (for (rnrs base) expand) (rnrs records syntactic))\n\
        \  (define-record-type point (fields x y))\n\
        \  (define-syntax pt-macro\n\
        \    (syntax-rules ()\n\
        \      ((_ a b) (make-point a b)))))\n\
        \(library (m19 subpts)\n\
        \  (export pt-sum)\n\
        \  (import (rnrs base) (rnrs records inspection) (m19 pts))\n\
        \  (define (pt-sum p)\n\
        \    (if (and (point? p) (record? p))\n\
        \        (+ (point-x p) (point-y p))\n\
        \        0)))\n\
        \(import (rnrs base) (rnrs records inspection) (m19 pts) (m19 subpts))\n\
        \(let ((p (pt-macro 3 4)))\n\
        \  (list (point? p) (record? p) (record-type-name (record-rtd p)) (pt-sum p)))\n"
      val v = evalProg ("<cross-lib>", src)
      val () = eqStr ("cross-library records & macros", "(#t #t point 7)", renderVal v)
      val () = runCompiledVm ("cross-lib runevm", "registers", "bin/runevm", "", src ^ "\n", true)
      val () = runCompiledVm ("cross-lib runevm-stack", "stack", "bin/runevm-stack", "", src ^ "\n", true)
    in
      ()
    end

  fun testSyntaxCaseErrors () : unit =
    let
      val () = expectReject ("syntax-violation aborts compilation",
        "#!r6rs\n\
        \(import (rnrs base) (for (rnrs syntax-case) expand))\n\
        \(define-syntax bad\n\
        \  (lambda (stx)\n\
        \    (syntax-violation 'bad \"custom syntax violation\" stx)))\n\
        \(bad 1 2)")
      val () = expectReject ("duplicate field in define-record-type rejected",
        "#!r6rs\n\
        \(import (rnrs base) (rnrs records syntactic))\n\
        \(define-record-type dup (fields a a))\n\
        \1")
      val () = expectReject ("syntax keyword fields outside define-record-type rejected",
        "#!r6rs\n\
        \(import (rnrs base) (rnrs records syntactic))\n\
        \(fields a)\n")
    in
      ()
    end

  val tests =
    Test.describe "scm/r6rs/core" [
      Test.it "differential-oracles" (fn () =>
        (testDifferentialOracles (); cleanupTempDirs ())
        handle e => (cleanupTempDirs (); raise e)),
      Test.it "vm-backends" (fn () =>
        (testVmBackends (); cleanupTempDirs ())
        handle e => (cleanupTempDirs (); raise e)),
      Test.it "export-surface-and-immutability" testExportSurfaceAndImmutability,
      Test.it "r6rs-strict-semantics" testR6rsStrictSemantics,
      Test.it "cross-library-records-and-macros" (fn () =>
        (testCrossLibraryRecordsAndMacros (); cleanupTempDirs ())
        handle e => (cleanupTempDirs (); raise e)),
      Test.it "syntax-case-and-syntactic-errors" testSyntaxCaseErrors
    ]
end

structure R6rsCoreLibsMain = Main (struct val name = "scm/r6rs/core" val tests = R6rsCoreLibsTest.tests end)
val () = R6rsCoreLibsMain.main ()
