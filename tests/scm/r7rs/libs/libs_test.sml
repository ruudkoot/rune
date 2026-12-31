(* libraries: test/unit language/scheme collections unicode rational math/float random *)
(* Unit, multi-engine (ScmInterp, runevm, runevm-stack), and differential tests
   for Milestone M16 (the remaining 10 R7RS-small standard libraries):
     (scheme eval), (scheme file), (scheme lazy), (scheme load),
     (scheme process-context), (scheme r5rs), (scheme read), (scheme repl),
     (scheme time), (scheme write). *)
structure ScmR7rsLibsTest =
struct
  structure D = ScmDialect
  structure C = ScmCore
  structure CL = ScmCoreLint
  structure L = ScmLetrec
  structure A = ScmAssignConv
  structure CT = ScmCoreText
  structure I = ScmInterp
  structure V = ScmVal
  structure Ex = ScmExpand
  structure Lib = ScmLibrary
  structure Sc = ScmScopes

  val check = Expect.that
  val vmHeapLimit = "--heap-limit 536870912"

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
          else
            (OS.FileSys.mkDir dir;
             tempDirs := dir :: (!tempDirs);
             dir)
            handle e as OS.SysErr _ => if OS.FileSys.access (dir, []) then tryMk (n + 1) else raise e   (* made meanwhile *)
        end
    in
      tryMk 0
    end

  fun readAll path =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins
      val () = TextIO.closeIn ins
    in
      s
    end handle _ => ""

  fun writeAll (path, content) =
    let
      val outs = TextIO.openOut path
      val () = TextIO.output (outs, content)
      val () = TextIO.closeOut outs
    in
      ()
    end

  fun runCmd cmd =
    let
      val dir = mkTempDir "scm_libs_cmd"
      val outPath = dir ^ "/out.txt"
      val st = OS.Process.system (cmd ^ " > " ^ outPath ^ " 2>&1")
      val out = readAll outPath
    in
      (OS.Process.isSuccess st, out)
    end

  fun r7Opts () : Lib.options =
    let val base = Lib.defaultOptions (D.configFor D.R7rsSmall) in
      {
        dialect = #dialect base,
        shareDir = SOME "share/rscheme",
        libDirs = #libDirs base,
        builtinLibs = #builtinLibs base,
        includeBuiltinDefaults = #includeBuiltinDefaults base,
        defaultEnvWhenNoImport = #defaultEnvWhenNoImport base,
        isWindows = #isWindows base,
        littleEndian = #littleEndian base,
        version = #version base
      }
    end

  fun compileR7WithOpts (opts : Lib.options, src : string) : C.program =
    let
      val res =
        Lib.compileProgram (opts, "<r7rs-libs-test>", src)
        handle Ex.ExpandError (sp, msg) =>
                 raise Fail ("ExpandError at " ^ ScmSource.formatSpan sp ^ ": " ^ msg)
             | ScmReader.ReadError (sp, msg) =>
                 raise Fail ("ReadError at " ^ ScmSource.formatSpan sp ^ ": " ^ msg)
             | Lib.LibraryError (sp, msg) =>
                 raise Fail ("LibraryError at " ^ ScmSource.formatSpan sp ^ ": " ^ msg)
      val raw = #linkedProgram res
      val fixed = A.convertProgram (L.fixProgram raw)
      val () = CL.checkPhase CL.Raw fixed
    in
      fixed
    end

  fun decodeVStr (cps : int array) : string =
    String.implode (List.tabulate (Array.length cps, fn i => Char.chr (Array.sub (cps, i))))

  fun evalInterp (src : string) : I.value =
    let
      val prog = compileR7WithOpts (r7Opts (), src)
    in
      case I.runProgram (prog, I.defaultConfig) of
        I.Done v => v
      | I.Uncaught v => raise Fail ("ScmInterp uncaught: " ^ I.valueToString v)
      | I.StepLimit => raise Fail "ScmInterp step limit"
    end

  fun evalInterpStr (src : string) : string =
    case evalInterp src of
      I.VStr (cps, _) => decodeVStr cps
    | v => raise Fail ("expected VStr from ScmInterp, got: " ^ I.valueToString v)

  fun unquoteVmOutput (raw : string) : string =
    let
      val n = String.size raw
      val trimmed =
        if n > 0 andalso String.sub (raw, n - 1) = #"\n" then
          String.substring (raw, 0, n - 1)
        else
          raw
    in
      case ScmReader.readOne (ScmReader.openString (D.configFor D.R7rsSmall, "<vm-out>", trimmed)) of
        (SOME (ScmDatum.DStr s, _), _) => s
      | _ => trimmed
    end handle _ => raw

  fun runOnVmsWithOpts (name : string, opts : Lib.options, src : string, expected : string) : unit =
    let
      val prog = compileR7WithOpts (opts, src)
      val sp = {file = "<vm>", line = 0, col = 0}
      val stamp = C.maxStampProg prog + 1
      val vmProg : C.program = {
        globals = #globals prog,
        init =
          C.Let ([(stamp, #init prog)],
            C.If (C.PrimOp ("string=?", [C.Var stamp, C.Lit (C.CStr expected)], sp),
                  C.Lit (C.CBool true),
                  C.PrimOp ("error", [C.Lit (C.CStr ("VM output mismatch: " ^ name)),
                                      C.Var stamp,
                                      C.Lit (C.CStr expected)], sp)))
      }
      val dir = mkTempDir "scm_libs_vm"
      val corePath = dir ^ "/prog.core"
      val regRbc = dir ^ "/prog_reg.rbc"
      val stkRbc = dir ^ "/prog_stk.rbc"
      val () = writeAll (corePath, CT.show vmProg)
      val (okCompReg, outCompReg) =
        runCmd ("bin/rscheme --no-store --read-core " ^ corePath ^ " -o " ^ regRbc)
      val () = check (name ^ ": compile reg rbc (" ^ outCompReg ^ ")", okCompReg)
      val (okCompStk, outCompStk) =
        runCmd ("bin/rscheme --no-store --read-core " ^ corePath ^ " --target=stack -o " ^ stkRbc)
      val () = check (name ^ ": compile stack rbc (" ^ outCompStk ^ ")", okCompStk)

      val interpVal =
        case I.runProgram (prog, I.defaultConfig) of
          I.Done (I.VStr (cps, _)) => decodeVStr cps
        | I.Done v => raise Fail (name ^ " interp expected VStr, got " ^ I.valueToString v)
        | I.Uncaught v => raise Fail (name ^ " interp uncaught: " ^ I.valueToString v)
        | I.StepLimit => raise Fail (name ^ " interp step limit")
      val () = check (name ^ ": ScmInterp output match", interpVal = expected)

      val (okReg, outReg) = runCmd ("bin/runevm " ^ vmHeapLimit ^ " " ^ regRbc)
      val () = check (name ^ ": runevm exit ok (" ^ outReg ^ ")", okReg)

      val (okBase, outBase) = runCmd ("bin/runevm --jit=baseline " ^ vmHeapLimit ^ " " ^ regRbc)
      val () = check (name ^ ": runevm --jit=baseline exit ok (" ^ outBase ^ ")", okBase)

      val (okOff, outOff) = runCmd ("bin/runevm --jit=off " ^ vmHeapLimit ^ " " ^ regRbc)
      val () = check (name ^ ": runevm --jit=off exit ok (" ^ outOff ^ ")", okOff)

      val (okStk, outStk) = runCmd ("bin/runevm-stack " ^ vmHeapLimit ^ " " ^ stkRbc)
      val () = check (name ^ ": runevm-stack exit ok (" ^ outStk ^ ")", okStk)
    in
      ()
    end

  fun runOnVms (name : string, src : string, expected : string) : unit =
    runOnVmsWithOpts (name, r7Opts (), src, expected)

  fun mustFailCompile (label : string, src : string) : unit =
    let
      val failed =
        (ignore (compileR7WithOpts (r7Opts (), src)); false)
        handle _ => true
    in
      check (label, failed)
    end

  (* ---- Test 1: Export completeness, isolation, and helper leakage ---- *)
  fun testExportsAndIsolation () : unit =
    let
      fun libExportNames (libName : string list) : string list =
        let
          val importClause = String.concatWith " " libName
          val src = "(import (" ^ importClause ^ ")) #t"
          val res =
            Lib.compileProgram (r7Opts (), "<export-check>", src)
            handle Ex.ExpandError (sp, msg) =>
                     raise Fail ("export ExpandError(" ^ importClause ^ ") at " ^
                                 ScmSource.formatSpan sp ^ ": " ^ msg)
                 | ScmReader.ReadError (sp, msg) =>
                     raise Fail ("export ReadError(" ^ importClause ^ ") at " ^
                                 ScmSource.formatSpan sp ^ ": " ^ msg)
                 | Lib.LibraryError (sp, msg) =>
                     raise Fail ("export LibraryError(" ^ importClause ^ ") at " ^
                                 ScmSource.formatSpan sp ^ ": " ^ msg)
          val units = #units res
          fun findUnit [] = raise Fail ("missing compiled unit: " ^ importClause)
            | findUnit (u :: us) =
                if #name (#iface u) = libName then u else findUnit us
          val u = findUnit units
        in
          List.map #name (#exports (#iface u))
        end

      fun assertExactExports (libName : string list, expected : string list) =
        let
          val actual = libExportNames libName
          val label = "(" ^ String.concatWith " " libName ^ ")"
          val () = check (label ^ " export count", List.length actual = List.length expected)
          val () =
            List.app
              (fn sym => check (label ^ " exports " ^ sym, List.exists (fn a => a = sym) actual))
              expected
          val () =
            List.app
              (fn sym =>
                 check (label ^ " no unexpected export " ^ sym,
                        List.exists (fn e => e = sym) expected))
              actual
        in
          ()
        end

      val () = assertExactExports (["scheme", "eval"], ["environment", "eval"])
      val () = assertExactExports (["scheme", "file"],
        ["call-with-input-file", "call-with-output-file", "delete-file", "file-exists?",
         "open-binary-input-file", "open-binary-output-file", "open-input-file",
         "open-output-file", "with-input-from-file", "with-output-to-file"])
      val () = assertExactExports (["scheme", "lazy"],
        ["delay", "delay-force", "force", "make-promise", "promise?"])
      val () = assertExactExports (["scheme", "load"], ["load"])
      val () = assertExactExports (["scheme", "process-context"],
        ["command-line", "emergency-exit", "exit",
         "get-environment-variable", "get-environment-variables"])
      val () = assertExactExports (["scheme", "read"], ["read"])
      val () = assertExactExports (["scheme", "repl"], ["interaction-environment"])
      val () = assertExactExports (["scheme", "time"],
        ["current-jiffy", "current-second", "jiffies-per-second"])
      val () = assertExactExports (["scheme", "write"],
        ["display", "write", "write-shared", "write-simple"])

      val r5Exports = libExportNames ["scheme", "r5rs"]
      val expectedR5 = [
        "-", "...", "*", "/", "+", "<", "<=", "=", "=>", ">", ">=", "_",
        "abs", "acos", "and", "angle", "append", "apply", "asin", "assoc", "assq", "assv", "atan",
        "begin", "boolean?",
        "caaaar", "caaadr", "caadar", "caaddr", "cadaar", "cadadr", "caddar", "cadddr",
        "cdaaar", "cdaadr", "cdadar", "cdaddr", "cddaar", "cddadr", "cdddar", "cddddr",
        "caaar", "caadr", "cadar", "caddr", "cdaar", "cdadr", "cddar", "cdddr",
        "caar", "cadr", "cdar", "cddr",
        "call-with-current-continuation", "call-with-input-file", "call-with-output-file",
        "call-with-values", "car", "case", "cdr", "ceiling",
        "char->integer", "char-alphabetic?", "char-ci<?", "char-ci<=?", "char-ci=?",
        "char-ci>?", "char-ci>=?", "char-downcase", "char-lower-case?", "char-numeric?",
        "char-ready?", "char-upcase", "char-upper-case?", "char-whitespace?",
        "char?", "char<?", "char<=?", "char=?", "char>?", "char>=?",
        "close-input-port", "close-output-port", "complex?", "cond", "cons", "cos",
        "current-input-port", "current-output-port",
        "define", "define-syntax", "delay", "denominator", "display", "do", "dynamic-wind",
        "else", "eof-object?", "eq?", "equal?", "eqv?", "eval", "even?",
        "exact->inexact", "exact?", "exp", "expt",
        "floor", "for-each", "force", "gcd", "if", "imag-part",
        "inexact->exact", "inexact?", "input-port?", "integer->char", "integer?",
        "interaction-environment", "lambda", "lcm", "length", "let", "let-syntax",
        "let*", "letrec", "letrec-syntax", "list", "list->string", "list->vector",
        "list-ref", "list-tail", "list?", "load", "log",
        "magnitude", "make-polar", "make-rectangular", "make-string", "make-vector",
        "map", "max", "member", "memq", "memv", "min", "modulo",
        "negative?", "newline", "not", "null-environment", "null?",
        "number->string", "number?", "numerator",
        "odd?", "open-input-file", "open-output-file", "or", "output-port?",
        "pair?", "peek-char", "positive?", "procedure?",
        "quasiquote", "quote", "quotient",
        "rational?", "rationalize", "read", "read-char", "real-part", "real?",
        "remainder", "reverse", "round",
        "scheme-report-environment", "set-car!", "set-cdr!", "set!", "sin", "sqrt",
        "string", "string->list", "string->number", "string->symbol",
        "string-append", "string-ci<?", "string-ci<=?", "string-ci=?",
        "string-ci>?", "string-ci>=?", "string-copy", "string-fill!",
        "string-length", "string-ref", "string-set!", "string?",
        "string<?", "string<=?", "string=?", "string>?", "string>=?", "substring",
        "symbol->string", "symbol?", "syntax-rules", "tan", "truncate",
        "unquote", "unquote-splicing",
        "values", "vector", "vector->list", "vector-fill!", "vector-length",
        "vector-ref", "vector-set!", "vector?",
        "with-input-from-file", "with-output-to-file", "write", "write-char", "zero?"
      ]
      fun dedup [] = []
        | dedup (x :: xs) = if List.exists (fn y => y = x) xs then dedup xs else x :: dedup xs
      val uniqueR5 = dedup r5Exports
      val () =
        List.app
          (fn sym => check ("(scheme r5rs) exports " ^ sym, List.exists (fn a => a = sym) r5Exports))
          expectedR5
      val () =
        List.app
          (fn sym =>
             check ("(scheme r5rs) no extra export " ^ sym,
                    List.exists (fn e => e = sym) expectedR5))
          r5Exports
      val () = check ("(scheme r5rs) unique export count (" ^
                      Int.toString (List.length uniqueR5) ^ " vs " ^
                      Int.toString (List.length expectedR5) ^ ")",
                      List.length uniqueR5 = List.length expectedR5)

      (* Zero helper leakage and R5RS isolation checks *)
      val () = mustFailCompile ("no %make-promise-rec leak", "(import (scheme lazy)) %make-promise-rec")
      val () = mustFailCompile ("no %write-emit leak", "(import (scheme write)) %write-emit")
      val () = mustFailCompile ("no %read-datum leak", "(import (scheme read)) %read-datum")
      val () = mustFailCompile ("no %file-close-input leak", "(import (scheme file)) %file-close-input")
      val () = mustFailCompile ("r5rs omits delay-force", "(import (scheme r5rs)) (delay-force (delay 1))")
      val () = mustFailCompile ("r5rs omits write-shared", "(import (scheme r5rs)) write-shared")
      val () = mustFailCompile ("r5rs omits bytevector", "(import (scheme r5rs)) bytevector")
      val () = mustFailCompile ("r5rs omits when", "(import (scheme r5rs)) (when #t 1)")
      val () = mustFailCompile ("r5rs omits current-jiffy", "(import (scheme r5rs)) current-jiffy")
      val () = mustFailCompile ("r5rs omits guard", "(import (scheme r5rs)) (guard (e (#t 1)) 2)")
    in
      ()
    end

  (* ---- Test 2: (scheme lazy) deep semantics & 120k space-safety ---- *)
  fun testLazy () : unit =
    let
      val src =
        "(import (scheme base) (scheme lazy) (scheme write))\n\
        \(let ((out (open-output-string)))\n\
        \  (define-record-type <box> (make-box v) box? (v box-v))\n\
        \  (define (emit k v) (write-string k out) (write-string \": \" out) (write v out) (newline out))\n\
        \  ;; 120,000 iterative delay-force chain (space safety)\n\
        \  (define (count-down n)\n\
        \    (delay-force (if (= n 0) (delay 'zero) (count-down (- n 1)))))\n\
        \  (emit \"space-120k\" (force (count-down 120000)))\n\
        \  ;; Non-promise force & disjointness\n\
        \  (emit \"force-non-promise\" (force 42))\n\
        \  (emit \"disjoint\" (list (promise? (make-box 1)) (promise? '(1)) (promise? #(1)) (promise? (lambda () 1))))\n\
        \  ;; Memoization & shared tail updates\n\
        \  (let ((ticks 0))\n\
        \    (define tail (delay (begin (set! ticks (+ ticks 1)) 99)))\n\
        \    (define head (delay-force tail))\n\
        \    (let* ((a (force head)) (b (force tail)) (c (force head)))\n\
        \      (emit \"shared-force\" (list a b c ticks))))\n\
        \  ;; Re-entrant multiple-value delay\n\
        \  (let ((mv (delay (values 10 20 30)))\n\
        \        (mv0 (delay (values))))\n\
        \    (emit \"mv-1\" (call-with-values (lambda () (force mv)) list))\n\
        \    (emit \"mv-2\" (call-with-values (lambda () (force mv)) list))\n\
        \    (emit \"mv-0\" (call-with-values (lambda () (force mv0)) (lambda xs (length xs)))))\n\
        \  ;; delay-force yielding non-promise raises error\n\
        \  (emit \"non-promise-df-err\"\n\
        \        (guard (e ((error-object? e) 'ok)) (force (delay-force 123))))\n\
        \  (get-output-string out))"
      val expected =
        "space-120k: zero\n\
        \force-non-promise: 42\n\
        \disjoint: (#f #f #f #f)\n\
        \shared-force: (99 99 99 1)\n\
        \mv-1: (10 20 30)\n\
        \mv-2: (10 20 30)\n\
        \mv-0: 0\n\
        \non-promise-df-err: ok\n"
    in
      runOnVms ("lazy-120k", src, expected)
    end

  (* ---- Test 3: (scheme write) & (scheme read) cycles, sharing, formatting, errors ---- *)
  fun testReadWrite () : unit =
    let
      val src =
        "(import (scheme base) (scheme read) (scheme write))\n\
        \(let ((out (open-output-string)))\n\
        \  (define (emit k v) (write-string k out) (write-string \": \" out) (write v out) (newline out))\n\
        \  (define (str-write proc obj) (let ((p (open-output-string))) (proc obj p) (get-output-string p)))\n\
        \  ;; Exact formatting checks\n\
        \  (let ((dag-sub (list 1 2)))\n\
        \    (let ((dag (list dag-sub dag-sub)))\n\
        \      (emit \"dag-write\" (str-write write dag))\n\
        \      (emit \"dag-shared\" (str-write write-shared dag))\n\
        \      (emit \"dag-simple\" (str-write write-simple dag))))\n\
        \  (let ((cyc (list 1 2)))\n\
        \    (set-cdr! (cdr cyc) cyc)\n\
        \    (emit \"cyc-write\" (str-write write cyc))\n\
        \    (emit \"cyc-display\" (str-write display cyc)))\n\
        \  (let ((vcyc (vector 1 #f)))\n\
        \    (vector-set! vcyc 1 vcyc)\n\
        \    (emit \"vcyc-write\" (str-write write vcyc)))\n\
        \  ;; Named characters, string escapes, symbol quoting, bytevectors, opaque\n\
        \  (emit \"fmt-chars\"\n\
        \        (str-write write (list (integer->char 0) (integer->char 7) (integer->char 8)\n\
        \                               (integer->char 9) (integer->char 10) (integer->char 13)\n\
        \                               (integer->char 27) (integer->char 32) (integer->char 127)\n\
        \                               (integer->char 1))))\n\
        \  (emit \"fmt-syms\"\n\
        \        (str-write write (list '+ '- '... '->foo (string->symbol \"+i\")\n\
        \                               (string->symbol \"+inf.0\") (string->symbol \".\")\n\
        \                               (string->symbol \"a b\") (string->symbol \"\")\n\
        \                               (string->symbol \"a|b\\\\c\"))))\n\
        \  (emit \"fmt-opaque\"\n\
        \        (list (str-write write (lambda (x) x))\n\
        \              (str-write write (open-input-string \"\"))\n\
        \              (str-write write (eof-object))))\n\
        \  (emit \"display-raw\"\n\
        \        (str-write display (list \"hi\\n\" #\\space (string->symbol \"a b\"))))\n\
        \  ;; Mutually cyclic pairs and vectors round-trip\n\
        \  (let* ((raw \"#0=(#1=(#0# . #1#) . #1#)\")\n\
        \         (r (read (open-input-string raw))))\n\
        \    (emit \"mutual-cycle\"\n\
        \          (list (eq? (caar r) r) (eq? (cdar r) (car r)) (eq? (cdr r) (car r)))))\n\
        \  ;; Forward label alias + vector fixups\n\
        \  (let ((r (read (open-input-string \"#1=#(a b (#0=#1#))\"))))\n\
        \    (emit \"vec-alias\" (list (eq? (car (vector-ref r 2)) r) (vector-ref r 0))))\n\
        \  ;; String escapes + line continuation + unicode scalar\n\
        \  (let* ((nl (string (integer->char 10)))\n\
        \         (bs (string (integer->char 92)))\n\
        \         (dq (string (integer->char 34)))\n\
        \         (raw (string-append dq \"a\" bs dq \"b\" bs bs \"c\" bs \"t\" bs \"n\" bs \"r\" bs \"x41;\" bs nl \"  z\" dq))\n\
        \         (r (read (open-input-string raw))))\n\
        \    (emit \"str-escapes\" r))\n\
        \  ;; Reader radix prefixes & specials\n\
        \  (let ((p (open-input-string \"#xFF #b1011 #o77 #d42 #\\\\x41 #\\\\ALARM #true #false\")))\n\
        \    (emit \"radices\" (list (read p) (read p) (read p) (read p) (char->integer (read p)) (char->integer (read p)) (read p) (read p))))\n\
        \  ;; Reader error cases\n\
        \  (let ((bad-inputs '(\"(1 2\" \")\" \".\" \"(1 .)\" \"(1 . 2 3)\" \"#9#\" \"(#0=1 #0=2)\" \"#0=#0#\" \"#u8(256)\" \"#| unterminated\" \"\\\"unterminated\")))\n\
        \    (emit \"read-errors\"\n\
        \          (map (lambda (s)\n\
        \                 (guard (e ((error-object? e) #t) (else #f))\n\
        \                   (read (open-input-string s))\n\
        \                   #f))\n\
        \               bad-inputs)))\n\
        \  (get-output-string out))"
      val expected =
        "dag-write: \"((1 2) (1 2))\"\n\
        \dag-shared: \"(#0=(1 2) #0#)\"\n\
        \dag-simple: \"((1 2) (1 2))\"\n\
        \cyc-write: \"#0=(1 2 . #0#)\"\n\
        \cyc-display: \"#0=(1 2 . #0#)\"\n\
        \vcyc-write: \"#0=#(1 #0#)\"\n\
        \fmt-chars: \"(#\\\\null #\\\\alarm #\\\\backspace #\\\\tab #\\\\newline #\\\\return #\\\\escape #\\\\space #\\\\delete #\\\\x1)\"\n\
        \fmt-syms: \"(+ - ... ->foo |+i| |+inf.0| |.| |a b| || |a\\\\|b\\\\\\\\c|)\"\n\
        \fmt-opaque: (\"#<procedure>\" \"#<port>\" \"#<eof>\")\n\
        \display-raw: \"(hi\\n   a b)\"\n\
        \mutual-cycle: (#t #t #t)\n\
        \vec-alias: (#t a)\n\
        \str-escapes: \"a\\\"b\\\\c\\t\\n\\rAz\"\n\
        \radices: (255 11 63 42 65 7 #t #f)\n\
        \read-errors: (#t #t #t #t #t #t #t #t #t #t #t)\n"
    in
      runOnVms ("read-write", src, expected)
    end

  (* ---- Test 4: (scheme r5rs) full compatibility ---- *)
  fun testR5rs () : unit =
    let
      val src =
        "(import (scheme r5rs))\n\
        \(define (add2 a b) (+ a b))\n\
        \(define-syntax when5\n\
        \  (syntax-rules ()\n\
        \    ((when5 test e1 e2 ...) (if test (begin e1 e2 ...)))))\n\
        \(let ((v (vector 1 2 3))\n\
        \      (s (string-copy \"abc\"))\n\
        \      (acc 0))\n\
        \  (vector-fill! v 9)\n\
        \  (string-fill! s #\\z)\n\
        \  (when5 (= (vector-ref v 0) 9) (set! acc (+ acc 10)))\n\
        \  (let ((qq `(1 ,(+ 2 3) ,@(list 6 7)))\n\
        \        (dw (let ((log '()))\n\
        \              (dynamic-wind\n\
        \                (lambda () (set! log (cons 'in log)))\n\
        \                (lambda () (set! log (cons 'body log)))\n\
        \                (lambda () (set! log (cons 'out log))))\n\
        \              (reverse log)))\n\
        \        (mv (call-with-values (lambda () (values 4 5)) *))\n\
        \        (k (call-with-current-continuation (lambda (exitk) (exitk 88) 99)))\n\
        \        (pr (force (delay (+ 3 4))))\n\
        \        (deep '((((a) b) c) d)))\n\
        \    (if (and (equal? qq '(1 5 6 7))\n\
        \             (equal? dw '(in body out))\n\
        \             (= mv 20)\n\
        \             (= k 88)\n\
        \             (= pr 7)\n\
        \             (eq? (caaaar deep) 'a)\n\
        \             (= (quotient -17 5) -3)\n\
        \             (= (remainder -17 5) -2)\n\
        \             (= (modulo -17 5) 3)\n\
        \             (= (inexact->exact (exact->inexact 12)) 12)\n\
        \             (equal? (vector->list v) '(9 9 9))\n\
        \             (string=? s \"zzz\")\n\
        \             (= acc 10))\n\
        \        \"ok\"\n\
        \        \"fail\")))"
    in
      runOnVms ("r5rs", src, "ok")
    end

  (* ---- Test 5: (scheme file/time/process-context/eval/load/repl) & cond-expand ---- *)
  fun testSystemAndCondExpand () : unit =
    let
      (* 5a: All unimplemented runtime-prim procedures compile cleanly and raise error-objects *)
      val stubSrc =
        "(import (scheme base) (scheme file) (scheme time) (scheme process-context)\n\
        \        (scheme eval) (scheme load) (scheme repl) (prefix (scheme r5rs) r5:))\n\
        \(define (fails? thunk)\n\
        \  (guard (e ((error-object? e) #t) (else #f)) (thunk) #f))\n\
        \(if (and (fails? current-jiffy)\n\
        \         (fails? current-second)\n\
        \         (fails? jiffies-per-second)\n\
        \         (fails? command-line)\n\
        \         (fails? exit)\n\
        \         (fails? (lambda () (exit 0)))\n\
        \         (fails? emergency-exit)\n\
        \         (fails? (lambda () (emergency-exit 1)))\n\
        \         (fails? (lambda () (get-environment-variable \"PATH\")))\n\
        \         (fails? get-environment-variables)\n\
        \         (fails? (lambda () (open-input-file \"/tmp/no\")))\n\
        \         (fails? (lambda () (open-output-file \"/tmp/no\")))\n\
        \         (fails? (lambda () (file-exists? \"/tmp/no\")))\n\
        \         (fails? (lambda () (delete-file \"/tmp/no\")))\n\
        \         (fails? (lambda () (open-binary-input-file \"/tmp/no\")))\n\
        \         (fails? (lambda () (open-binary-output-file \"/tmp/no\")))\n\
        \         (fails? (lambda () (eval 1 '())))\n\
        \         (fails? (lambda () (environment '(scheme base))))\n\
        \         (fails? (lambda () (load \"/tmp/no\")))\n\
        \         (fails? (lambda () (load \"/tmp/no\" '())))\n\
        \         (fails? interaction-environment)\n\
        \         (fails? (lambda () (r5:null-environment 5)))\n\
        \         (fails? (lambda () (r5:scheme-report-environment 5))))\n\
        \    \"ok\"\n\
        \    \"fail\")"
      val () = runOnVms ("runtime-stubs", stubSrc, "ok")

      (* 5b: Verify cond-expand ((library (rscheme ...))) hooks work for (rscheme time) & (rscheme file) on -I *)
      val libDir = mkTempDir "scm_libs_cond"
      val () = OS.FileSys.mkDir (libDir ^ "/rscheme")
      val () = writeAll (libDir ^ "/rscheme/time.sld",
        "(define-library (rscheme time)\n\
        \  (export current-jiffy current-second jiffies-per-second)\n\
        \  (import (scheme base))\n\
        \  (begin\n\
        \    (define (current-jiffy) 1000)\n\
        \    (define (current-second) 1700000000.0)\n\
        \    (define (jiffies-per-second) 1000000)))\n")
      val () = writeAll (libDir ^ "/rscheme/file.sld",
        "(define-library (rscheme file)\n\
        \  (export open-input-file open-output-file\n\
        \          open-binary-input-file open-binary-output-file\n\
        \          file-exists? delete-file)\n\
        \  (import (scheme base))\n\
        \  (begin\n\
        \    (define *fs* '())\n\
        \    (define (file-exists? path) (if (assoc path *fs*) #t #f))\n\
        \    (define (delete-file path)\n\
        \      (set! *fs* (let loop ((xs *fs*) (acc '()))\n\
        \                   (cond ((null? xs) acc)\n\
        \                         ((string=? (caar xs) path) (loop (cdr xs) acc))\n\
        \                         (else (loop (cdr xs) (cons (car xs) acc)))))))\n\
        \    (define (open-output-file path)\n\
        \      (let ((p (open-output-string)))\n\
        \        (set! *fs* (cons (cons path p) *fs*))\n\
        \        p))\n\
        \    (define (open-input-file path)\n\
        \      (let ((e (assoc path *fs*)))\n\
        \        (if e (open-input-string (get-output-string (cdr e)))\n\
        \            (error \"no such file\" path))))\n\
        \    (define (open-binary-input-file path) (open-input-bytevector #u8()))\n\
        \    (define (open-binary-output-file path) (open-output-bytevector))))\n")
      val baseOpts = r7Opts ()
      val condOpts : Lib.options = {
        dialect = #dialect baseOpts,
        shareDir = #shareDir baseOpts,
        libDirs = libDir :: (#libDirs baseOpts),
        builtinLibs = #builtinLibs baseOpts,
        includeBuiltinDefaults = #includeBuiltinDefaults baseOpts,
        defaultEnvWhenNoImport = #defaultEnvWhenNoImport baseOpts,
        isWindows = #isWindows baseOpts,
        littleEndian = #littleEndian baseOpts,
        version = #version baseOpts
      }
      val mockProgSrc =
        "(import (scheme base) (scheme time) (scheme file) (scheme write) (scheme read))\n\
        \(call-with-output-file \"/mem/a.scm\" (lambda (p) (write '(hello 123) p)))\n\
        \(let ((v1 (call-with-input-file \"/mem/a.scm\" read)))\n\
        \  (with-output-to-file \"/mem/b.scm\" (lambda () (write '(world 456))))\n\
        \  (let ((v2 (with-input-from-file \"/mem/b.scm\" read)))\n\
        \    (if (and (= (current-jiffy) 1000)\n\
        \             (= (jiffies-per-second) 1000000)\n\
        \             (> (current-second) 1.0)\n\
        \             (file-exists? \"/mem/a.scm\")\n\
        \             (equal? v1 '(hello 123))\n\
        \             (equal? v2 '(world 456))\n\
        \             (begin (delete-file \"/mem/a.scm\") (not (file-exists? \"/mem/a.scm\"))))\n\
        \        \"ok\"\n\
        \        \"fail\")))"
      val () = runOnVmsWithOpts ("cond-expand-time-file-hooks", condOpts, mockProgSrc, "ok")
    in
      ()
    end

  (* ---- Test 6: Differential comparison vs chibi-scheme and guile --r7rs ---- *)
  fun testDifferential () : unit =
    let
      val diffSrc = readAll "tests/scm/r7rs/libs/diff_r7rs_libs.scm"
      val () = check ("diff_r7rs_libs.scm readable", String.size diffSrc > 0)
      val interpOut = evalInterpStr diffSrc
      val () = runOnVms ("diff_r7rs_libs", diffSrc, interpOut)

      (* Compare against chibi-scheme when available *)
      val (hasChibi, _) = runCmd "command -v chibi-scheme"
      val () =
        if hasChibi then
          let
            val cmd =
              "chibi-scheme -e '(import (scheme base) (scheme read) (scheme file) (scheme eval) (scheme write))' " ^
              "-e '(let* ((p (open-input-file \"tests/scm/r7rs/libs/diff_r7rs_libs.scm\")) " ^
              "(imp (read p)) (body (read p))) (close-input-port p) " ^
              "(display (eval body (apply environment (cdr imp)))))'"
            val (ok, chibiOut) = runCmd cmd
          in
            check ("chibi-scheme succeeded", ok);
            check ("Rune matches chibi-scheme byte-for-byte", interpOut = chibiOut)
          end
        else
          ()

      (* Compare shared non-#0= lazy/r5rs/write/read checks against guile --r7rs *)
      val (hasGuile, _) = runCmd "command -v guile"
      val () =
        if hasGuile then
          let
            val gBody =
              "(let ((out (open-output-string)))\n" ^
              "  (define (emit k v) (write-string k out) (write-string \": \" out) (write v out) (newline out))\n" ^
              "  (let ((count 0) (x 5))\n" ^
              "    (define p (delay (begin (set! count (+ count 1)) (if (> count x) count (force p)))))\n" ^
              "    (emit \"reentrant\" (list (force p) count)))\n" ^
              "  (let ()\n" ^
              "    (define (count-down n) (delay-force (if (= n 0) (delay 'done) (count-down (- n 1)))))\n" ^
              "    (emit \"df-5000\" (force (count-down 5000))))\n" ^
              "  (let ((cyc (list 1 2)))\n" ^
              "    (set-cdr! (cdr cyc) cyc)\n" ^
              "    (let ((s (open-output-string)))\n" ^
              "      (write cyc s)\n" ^
              "      (emit \"cyc-write-terminates\" (> (string-length (get-output-string s)) 0))))\n" ^
              "  (emit \"fold\" (let* ((ip (open-input-string \"#!fold-case FOO |BAR| #!no-fold-case Baz\"))\n" ^
              "                        (a (read ip)) (b (read ip)) (c (read ip))) (list a b c)))\n" ^
              "  (emit \"r5\" (list (r5:exact->inexact 2) (r5:inexact->exact 3.0) (r5:char-ci=? #\\A #\\a)))\n" ^
              "  (get-output-string out))\n"
            val gExpr =
              "(import (scheme base) (scheme lazy) (scheme read) (scheme write) (prefix (scheme r5rs) r5:))\n" ^
              gBody
            val runeOut = evalInterpStr gExpr
            val dir = mkTempDir "scm_libs_guile"
            val gFile = dir ^ "/g.scm"
            val () = writeAll (gFile,
              "(import (scheme base) (scheme lazy) (scheme read) (scheme write) (prefix (scheme r5rs) r5:))\n" ^
              "(display\n" ^ gBody ^ ")\n")
            val (ok, guileOut) = runCmd ("sh -c 'guile --no-auto-compile -q --r7rs " ^ gFile ^ " 2>/dev/null'")
          in
            check ("guile --r7rs succeeded (" ^ guileOut ^ ")", ok);
            check ("Rune matches guile --r7rs\nRune:\n" ^ runeOut ^ "Guile:\n" ^ guileOut, runeOut = guileOut)
          end
        else
          ()
    in
      ()
    end
end

structure ScmR7rsLibsTestMain = Main (struct
  val name = "scm/r7rs/libs"
  val tests = Test.describe "scm/r7rs/libs" [
    Test.it "exports and isolation" (fn () =>
      (ScmR7rsLibsTest.testExportsAndIsolation (); ScmR7rsLibsTest.cleanupTempDirs ())
      handle e => (ScmR7rsLibsTest.cleanupTempDirs (); raise e)),
    Test.it "lazy 120k space-safety and semantics" (fn () =>
      (ScmR7rsLibsTest.testLazy (); ScmR7rsLibsTest.cleanupTempDirs ())
      handle e => (ScmR7rsLibsTest.cleanupTempDirs (); raise e)),
    Test.it "read and write cycles, sharing, formatting, and errors" (fn () =>
      (ScmR7rsLibsTest.testReadWrite (); ScmR7rsLibsTest.cleanupTempDirs ())
      handle e => (ScmR7rsLibsTest.cleanupTempDirs (); raise e)),
    Test.it "r5rs compatibility library" (fn () =>
      (ScmR7rsLibsTest.testR5rs (); ScmR7rsLibsTest.cleanupTempDirs ())
      handle e => (ScmR7rsLibsTest.cleanupTempDirs (); raise e)),
    Test.it "system libs stubs, file interp, and cond-expand hooks" (fn () =>
      (ScmR7rsLibsTest.testSystemAndCondExpand (); ScmR7rsLibsTest.cleanupTempDirs ())
      handle e => (ScmR7rsLibsTest.cleanupTempDirs (); raise e)),
    Test.it "differential comparison vs chibi-scheme and guile" (fn () =>
      (ScmR7rsLibsTest.testDifferential (); ScmR7rsLibsTest.cleanupTempDirs ())
      handle e => (ScmR7rsLibsTest.cleanupTempDirs (); raise e))
  ]
end)
val () = ScmR7rsLibsTestMain.main ()
