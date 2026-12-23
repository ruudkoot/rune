(* libraries: test/unit collections unicode rational math/float random *)
(* Unit and differential tests for Milestone M15:
   R7RS-small core libraries under share/rscheme/r7rs/scheme/:
   (scheme base), (scheme case-lambda), (scheme char),
   (scheme complex), (scheme cxr), and (scheme inexact). *)
structure R7rsCoreLibsTest =
struct
  structure D = ScmDialect
  structure R = ScmReader
  structure L = ScmLetrec
  structure A = ScmAssignConv
  structure CL = ScmCoreLint
  structure I = ScmInterp
  structure Ex = ScmExpand
  structure Lib = ScmLibrary

  val check = Expect.that
  val r7 = D.configFor D.R7rsSmall

  fun mkOpts () : Lib.options =
    Lib.defaultOptions r7

  fun readAll (path : string) : string =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins
    in
      TextIO.closeIn ins;
      s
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

  fun vstrToString (arr : int array, _ : bool) : string =
    String.concat (Array.foldr (fn (cp, acc) => cpToUtf8 cp :: acc) [] arr)

  fun expectTrue (label : string, src : string) : unit =
    case evalProg ("<test>", src) of
      I.VBool true => ()
    | other => Expect.fail (label ^ ": expected #t, got " ^ I.valueToString other)

  fun expectSchemeErr (label : string, src : string) : unit =
    let
      val wrapped =
        "(import (scheme base))\n" ^
        "(guard (e ((error-object? e) #t) (else #t))\n" ^
        "  (begin " ^ src ^ " #f))\n"
    in
      case evalProg ("<err-test>", wrapped) of
        I.VBool true => ()
      | other => Expect.fail (label ^ ": expected Scheme error, got " ^ I.valueToString other)
    end

  (* ---- 1. Export completeness & zero internal leakage ---- *)

  fun testExportCompleteness () =
    let
      val prog = String.concat [
        "(import (scheme base) (scheme case-lambda) (scheme char)\n",
        "        (scheme complex) (scheme cxr) (scheme inexact))\n",
        "(and\n",
        "  (procedure? +) (procedure? -) (procedure? *) (procedure? /)\n",
        "  (procedure? boolean=?) (procedure? symbol=?) (procedure? exact-integer?)\n",
        "  (procedure? floor/) (procedure? floor-quotient) (procedure? floor-remainder)\n",
        "  (procedure? truncate/) (procedure? truncate-quotient) (procedure? truncate-remainder)\n",
        "  (procedure? exact-integer-sqrt) (procedure? square) (procedure? rationalize) (procedure? expt)\n",
        "  (procedure? error) (procedure? error-object?) (procedure? error-object-message)\n",
        "  (procedure? error-object-irritants) (procedure? read-error?) (procedure? file-error?)\n",
        "  (procedure? make-parameter) (procedure? call-with-port)\n",
        "  (procedure? open-input-string) (procedure? open-output-string) (procedure? get-output-string)\n",
        "  (procedure? open-input-bytevector) (procedure? open-output-bytevector) (procedure? get-output-bytevector)\n",
        "  (procedure? read-bytevector) (procedure? read-bytevector!) (procedure? write-bytevector)\n",
        "  (procedure? read-u8) (procedure? write-u8) (procedure? peek-u8) (procedure? u8-ready?)\n",
        "  (procedure? read-line) (procedure? read-string) (procedure? write-string)\n",
        "  (procedure? port?) (procedure? textual-port?) (procedure? binary-port?)\n",
        "  (procedure? input-port-open?) (procedure? output-port-open?) (procedure? close-port)\n",
        "  (procedure? eof-object) (procedure? features)\n",
        "  (procedure? bytevector) (procedure? bytevector-copy) (procedure? bytevector-copy!)\n",
        "  (procedure? bytevector-append) (procedure? utf8->string) (procedure? string->utf8)\n",
        "  (procedure? vector-map) (procedure? vector-for-each) (procedure? vector-copy)\n",
        "  (procedure? vector-copy!) (procedure? vector-append)\n",
        "  (procedure? vector->string) (procedure? string->vector)\n",
        "  (procedure? string-map) (procedure? string-for-each) (procedure? string-copy) (procedure? string-copy!)\n",
        "  (procedure? list-copy) (procedure? make-list) (procedure? list-set!)\n",
        "  (procedure? char-alphabetic?) (procedure? digit-value) (procedure? string-foldcase)\n",
        "  (procedure? make-polar) (procedure? angle) (procedure? real-part) (procedure? imag-part) (procedure? magnitude)\n",
        "  (procedure? caaaar) (procedure? cddddr)\n",
        "  (procedure? acos) (procedure? asin) (procedure? atan) (procedure? cos)\n",
        "  (procedure? exp) (procedure? finite?) (procedure? infinite?) (procedure? log)\n",
        "  (procedure? nan?) (procedure? sin) (procedure? sqrt) (procedure? tan))\n"
      ]
      val () = expectTrue ("all core exports callable", prog)
      fun checkNotLeakedFrom imp sym =
        let
          val s = imp ^ " " ^ sym
          val leaked = (ignore (Lib.compileProgram (mkOpts (), "<leak>", s)); true)
            handle Ex.ExpandError _ => false
                 | Lib.LibraryError _ => false
        in
          check ("helper not leaked: " ^ sym, not leaked)
        end
    in
      List.app (checkNotLeakedFrom "(import (scheme base))") [
        "%opaque-tag", "%make-rtd", "%parameterize-call",
        "%eof-obj", "%make-error-object", "%base-log"
      ];
      List.app (checkNotLeakedFrom "(import (scheme base) (scheme inexact))") [
        "%sign-bit?", "%copy-sign", "%neg-zero?"
      ]
    end

  (* ---- 2. Records, parameters + call/cc, include/include-ci, errors ---- *)

  fun testBaseSemantics () =
    let
      (* Records: empty, internal define-record-type, distinct RTD instances *)
      val () = expectTrue ("records empty + internal + distinct RTDs", String.concat [
        "(import (scheme base))\n",
        "(define (make-pair-type)\n",
        "  (define-record-type <p> (mk a b) p? (a get-a) (b get-b))\n",
        "  (list mk p? get-a))\n",
        "(let* ((t1 (make-pair-type))\n",
        "       (t2 (make-pair-type))\n",
        "       (a ((car t1) 1 2))\n",
        "       (b ((car t1) 1 2))\n",
        "       (c ((car t2) 1 2)))\n",
        "  (and ((cadr t1) a)\n",
        "       (not ((cadr t2) a))\n",
        "       (not (vector? a))\n",
        "       (not (eqv? a b))\n",
        "       (equal? a b)\n",
        "       (not (equal? a c))))\n"
      ])

      (* Parameterize + call/cc re-entry: converter runs once, swap restores outer on re-entry *)
      val () = expectTrue ("parameterize call/cc re-entry", String.concat [
        "(import (scheme base))\n",
        "(let* ((conv-count 0)\n",
        "       (p (make-parameter 1 (lambda (x) (set! conv-count (+ conv-count 1)) (* x 10))))\n",
        "       (saved-k #f)\n",
        "       (obs '()))\n",
        "  (let ((r (parameterize ((p 2))\n",
        "             (set! obs (cons (p) obs))\n",
        "             (call/cc (lambda (k) (set! saved-k k) 'first))\n",
        "             (set! obs (cons (p) obs))\n",
        "             (p))))\n",
        "    (if (< (length obs) 3)\n",
        "        (parameterize ((p 5))\n",
        "          (saved-k 'second))\n",
        "        (and (= conv-count 3)\n",
        "             (= (p) 10)\n",
        "             (equal? (reverse obs) '(20 20 20))))))\n"
      ])

      (* call-with-port: closes on normal return, does NOT close on continuation escape *)
      val () = expectTrue ("call-with-port normal vs escape", String.concat [
        "(import (scheme base))\n",
        "(let ((p1 (open-output-string))\n",
        "      (p2 (open-output-string)))\n",
        "  (call-with-values\n",
        "   (lambda ()\n",
        "     (call-with-port p1 (lambda (p) (write-string \"hi\" p) (values 1 2))))\n",
        "   (lambda (a b)\n",
        "     (let ((escaped (call/cc (lambda (exit)\n",
        "                               (call-with-port p2 (lambda (p) (write-string \"ok\" p) (exit 'esc)))))))\n",
        "       (and (= a 1) (= b 2)\n",
        "            (not (output-port-open? p1))\n",
        "            (string=? (get-output-string p1) \"hi\")\n",
        "            (eq? escaped 'esc)\n",
        "            (output-port-open? p2)\n",
        "            (begin (close-port p2) (not (output-port-open? p2))))))))\n"
      ])

      (* UTF-8 invalid byte replacement U+FFFD & eof-object singleton *)
      val () = expectTrue ("utf8 invalid bytes and eof singleton", String.concat [
        "(import (scheme base))\n",
        "(let* ((bad (bytevector #x41 #x80 #xc0 #xaf #xed #xa0 #x80 #xf5 #x80 #x80 #x80 #x42))\n",
        "       (cps (map char->integer (string->list (utf8->string bad)))))\n",
        "  (and (eq? (eof-object) (eof-object))\n",
        "       (eqv? (eof-object) (eof-object))\n",
        "       (eof-object? (eof-object))\n",
        "       (not (vector? (eof-object)))\n",
        "       (equal? cps '(65 #xfffd #xfffd #xfffd #xfffd #xfffd #xfffd #xfffd #xfffd #xfffd #xfffd 66))))\n"
      ])

      (* Type validation on boolean=? / symbol=? / vector? opaque rejection *)
      val () = expectSchemeErr ("boolean=? rejects non-bool tail", "(boolean=? #f #t 1)")
      val () = expectSchemeErr ("symbol=? rejects non-sym tail", "(symbol=? 'a 'b 1)")
      val () = expectSchemeErr ("vector-ref rejects record", "(define-record-type <r> (mk x) r? (x rx)) (vector-ref (mk 1) 0)")
      val () = expectSchemeErr ("read-char on closed port", "(let ((p (open-input-string \"a\"))) (close-port p) (read-char p))")
      val () = expectSchemeErr ("read-u8 on textual port", "(read-u8 (open-input-string \"a\"))")
      val () = expectSchemeErr ("read-char on binary port", "(read-char (open-input-bytevector #u8(65)))")
      val () = expectSchemeErr ("write-u8 out of range", "(write-u8 256 (open-output-bytevector))")

      (* features & include / include-ci *)
      val () = expectTrue ("features includes r7rs and rscheme", String.concat [
        "(import (scheme base))\n",
        "(let ((fs (features)))\n",
        "  (and (if (memq 'r7rs fs) #t #f)\n",
        "       (if (memq 'rscheme fs) #t #f)\n",
        "       (if (memq 'full-unicode fs) #t #f)\n",
        "       (if (memq 'ratios fs) #t #f)))\n"
      ])

      (* Default stdout/stdin/stderr & native EPort file round-trip *)
      val tmpTxt = "/tmp/r7rs_core_txt_" ^ LargeInt.toString (Time.toMilliseconds (Time.now ())) ^ ".txt"
      val tmpBin = "/tmp/r7rs_core_bin_" ^ LargeInt.toString (Time.toMilliseconds (Time.now ())) ^ ".bin"
      val () = expectTrue ("native default ports and file EPort integration", String.concat [
        "(import (scheme base)\n",
        "        (scheme write)\n",
        "        (only (rscheme core) open-input-file open-output-file\n",
        "              open-binary-input-file open-binary-output-file delete-file))\n",
        "(let ((ok-defaults\n",
        "       (and (port? (current-input-port))\n",
        "            (input-port? (current-input-port))\n",
        "            (textual-port? (current-input-port))\n",
        "            (input-port-open? (current-input-port))\n",
        "            (port? (current-output-port))\n",
        "            (output-port? (current-output-port))\n",
        "            (textual-port? (current-output-port))\n",
        "            (output-port-open? (current-output-port))\n",
        "            (port? (current-error-port))\n",
        "            (output-port? (current-error-port))\n",
        "            (textual-port? (current-error-port))\n",
        "            (output-port-open? (current-error-port))))\n",
        "      (tf \"" ^ tmpTxt ^ "\")\n",
        "      (bf \"" ^ tmpBin ^ "\"))\n",
        "  (let ((op (open-output-file tf)))\n",
        "    (display \"line1\" op)\n",
        "    (write-string \"-ok\" op)\n",
        "    (newline op)\n",
        "    (write-string \"ab\" op)\n",
        "    (write-char #\\c op)\n",
        "    (flush-output-port op)\n",
        "    (close-output-port op)\n",
        "    (let* ((op-closed? (not (output-port-open? op)))\n",
        "           (ip (open-input-file tf))\n",
        "           (l1 (read-line ip))\n",
        "           (c1 (peek-char ip))\n",
        "           (s2 (read-string 3 ip))\n",
        "           (e1 (read-char ip)))\n",
        "      (close-port ip)\n",
        "      (delete-file tf)\n",
        "      (let ((bp (open-binary-output-file bf)))\n",
        "        (write-u8 65 bp)\n",
        "        (write-bytevector #u8(66 67 68) bp 1 3)\n",
        "        (flush-output-port bp)\n",
        "        (close-port bp)\n",
        "        (let* ((bip (open-binary-input-file bf))\n",
        "               (rdy (u8-ready? bip))\n",
        "               (p0 (peek-u8 bip))\n",
        "               (u0 (read-u8 bip))\n",
        "               (bv (read-bytevector 10 bip))\n",
        "               (e2 (read-u8 bip)))\n",
        "          (close-input-port bip)\n",
        "          (delete-file bf)\n",
        "          (and ok-defaults op-closed?\n",
        "               (string=? l1 \"line1-ok\")\n",
        "               (char=? c1 #\\a)\n",
        "               (string=? s2 \"abc\")\n",
        "               (eof-object? e1)\n",
        "               (eqv? e1 (eof-object))\n",
        "               (not (input-port-open? ip))\n",
        "               (binary-port? bip)\n",
        "               (not (textual-port? bip))\n",
        "               rdy (= p0 65) (= u0 65)\n",
        "               (equal? bv #u8(67 68))\n",
        "               (eof-object? e2)\n",
        "               (eqv? e2 (eof-object))\n",
        "               (not (input-port-open? bip))))))))\n"
      ])
    in
      ()
    end

  (* ---- 3. (scheme char), (scheme inexact), (scheme complex) edge cases ---- *)

  fun testCharComplexInexact () =
    let
      val () = expectTrue ("Unicode 18.0 char & string casing + digit-value", String.concat [
        "(import (scheme base) (scheme char))\n",
        "(and\n",
        "  (= (digit-value #\\0) 0) (= (digit-value #\\9) 9)\n",
        "  (= (digit-value #\\x0665) 5)\n",
        "  (= (digit-value #\\x096b) 5)\n",
        "  (= (digit-value #\\xff17) 7)\n",
        "  (= (digit-value #\\x1d7d2) 4)\n",
        "  (not (digit-value #\\x2160))\n",
        "  (not (char-numeric? #\\x2160))\n",
        "  (char-alphabetic? #\\x2160)\n",
        "  (char-upper-case? #\\x2160)\n",
        "  (char-whitespace? #\\x0085)\n",
        "  (char-whitespace? #\\x2003)\n",
        "  (string=? (string-upcase \"\\x00df;\\x03c2;\") \"SS\\x03a3;\")\n",
        "  (string=? (string-downcase \"\\x03a3;\") \"\\x03c3;\")\n",
        "  (string=? (string-downcase \"A\\x03a3;\") \"a\\x03c2;\")\n",
        "  (string=? (string-downcase \"A\\x03a3;B\") \"a\\x03c3;b\")\n",
        "  (string=? (string-downcase \"A'\\x03a3;'\") \"a'\\x03c2;'\")\n",
        "  (string-ci=? \"Fu\\x00df;\" \"FUSS\")\n",
        "  (string-ci=? \"\\x03a3;\" \"\\x03c2;\"))\n"
      ])

      val () = expectTrue ("inexact + complex edge cases", String.concat [
        "(import (scheme base) (scheme complex) (scheme inexact))\n",
        "(let ((pos-inf (/ 1.0 0.0))\n",
        "      (neg-inf (/ -1.0 0.0))\n",
        "      (nan-val (/ 0.0 0.0)))\n",
        "  (and\n",
        "    (finite? 1e200)\n",
        "    (not (infinite? 1e200))\n",
        "    (infinite? pos-inf)\n",
        "    (infinite? neg-inf)\n",
        "    (nan? nan-val)\n",
        "    (infinite? (make-rectangular pos-inf 1.0))\n",
        "    (not (finite? (make-rectangular 1.0 neg-inf)))\n",
        "    (nan? (make-rectangular 1.0 nan-val))\n",
        "    (infinite? (log 0.0))\n",
        "    (< (log 0.0) 0.0)\n",
        "    (infinite? (log pos-inf))\n",
        "    (< (abs (- (log 1000 10) 3.0)) 1e-12)\n",
        "    (nan? (sin pos-inf))\n",
        "    (nan? (cos neg-inf))\n",
        "    (nan? (tan pos-inf))\n",
        "    (< (abs (- (atan pos-inf) 1.5707963267948966)) 1e-12)\n",
        "    (< (abs (- (atan neg-inf) -1.5707963267948966)) 1e-12)\n",
        "    (let ((s (sqrt -0.0))) (and (= s 0.0) (< (/ 1.0 s) 0.0)))\n",
        "    (exact? (make-polar 5 0))\n",
        "    (= (make-polar 5 0) 5)\n",
        "    (let ((e1 (expt 1 nan-val))\n",
        "          (e2 (expt nan-val 0)))\n",
        "      (and (inexact? e1) (= e1 1.0)\n",
        "           (exact? e2) (= e2 1)))\n",
        "    (let ((z-sqrt (sqrt -1.0-0.0i))\n",
        "          (z-asin (asin 2.0+0.0i))\n",
        "          (z-acos (acos 2.0+0.0i))\n",
        "          (z-atan (atan -0.0+2.0i)))\n",
        "      (and (< (abs (- (real-part z-sqrt) 0.0)) 1e-9)\n",
        "           (< (abs (- (imag-part z-sqrt) -1.0)) 1e-9)\n",
        "           (< (abs (- (real-part z-asin) 1.5707963267948966)) 1e-9)\n",
        "           (< (abs (- (imag-part z-asin) 1.3169578969248166)) 1e-9)\n",
        "           (< (abs (- (real-part z-acos) 0.0)) 1e-9)\n",
        "           (< (abs (- (imag-part z-acos) -1.3169578969248166)) 1e-9)\n",
        "           (< (abs (- (real-part z-atan) -1.5707963267948966)) 1e-9)\n",
        "           (< (abs (- (imag-part z-atan) 0.5493061443340549)) 1e-9)))))\n"
      ])
    in
      ()
    end

  (* ---- 4. Differential comparison against Chibi and Guile ---- *)

  fun runShellStdout (cmd : string) : OS.Process.status * string =
    let
      val tmp = "/tmp/r7rs_diff_out_" ^ LargeInt.toString (Time.toMilliseconds (Time.now ())) ^ ".txt"
      val st = OS.Process.system (cmd ^ " > " ^ tmp ^ " 2>/dev/null")
      val out = readAll tmp handle IO.Io _ => ""
      val () = OS.FileSys.remove tmp handle OS.SysErr _ => ()
    in
      (st, out)
    end

  fun hasCmd (bin : string) : bool =
    OS.Process.isSuccess (OS.Process.system ("command -v " ^ bin ^ " >/dev/null 2>&1"))

  fun testDifferential () =
    let
      val src = readAll "tests/scm/r7rs/core/diff_r7rs_core.scm"
      val got =
        case evalProg ("tests/scm/r7rs/core/diff_r7rs_core.scm", src) of
          I.VStr (arr, mut) => vstrToString (arr, mut)
        | other => Expect.fail ("diff_r7rs_core.scm did not return string: " ^ I.valueToString other)
      val () = check ("diff output non-empty", size got > 100)
      val lines = String.fields (fn c => c = #"\n") got
      val () = check ("diff output has 25 sections", List.length lines >= 25)
      val () =
        if hasCmd "chibi-scheme" then
          let
            val tmpScm = "/tmp/r7rs_chibi_wrap_" ^ LargeInt.toString (Time.toMilliseconds (Time.now ())) ^ ".scm"
            val tailMark = "(run-r7rs-core-diff)\n"
            val prefix =
              String.substring (src, 0, size src - size tailMark)
            val wrapped =
              "(import (scheme write))\n" ^
              prefix ^
              "(display (run-r7rs-core-diff))\n"
            val outs = TextIO.openOut tmpScm
            val () = (TextIO.output (outs, wrapped); TextIO.closeOut outs)
            val (st, chibiOut) = runShellStdout ("chibi-scheme " ^ tmpScm)
            val () = OS.FileSys.remove tmpScm handle OS.SysErr _ => ()
          in
            if OS.Process.isSuccess st then
              Expect.eq (fn s => s) ("diff vs chibi-scheme", chibiOut, fn () => got)
            else
              Expect.fail ("chibi-scheme exited non-zero: " ^ chibiOut)
          end
        else
          ()
      val () =
        if hasCmd "guile" then
          let
            val guileSrc = String.concat [
              "(import (scheme base) (scheme case-lambda) (scheme complex)\n",
              "        (scheme cxr) (scheme inexact))\n",
              "(define-record-type <box> (mkb a b) box? (a box-a set-box-a!) (b box-b))\n",
              "(define p (make-parameter 3 (lambda (x) (* x 2))))\n",
              "(define (run-guile-check)\n",
              "  (let ((b (mkb 10 20))\n",
              "        (f (case-lambda (() 'z) ((x) x) ((x . xs) (cons x xs)))))\n",
              "    (set-box-a! b 42)\n",
              "    (parameterize ((p 5))\n",
              "      (list (box? b) (vector? b) (box-a b) (box-b b)\n",
              "            (p) (f) (f 1) (f 1 2 3)\n",
              "            (caaaar '((((7)))))\n",
              "            (cddddr '(1 2 3 4 5))\n",
              "            (guard (e ((error-object? e) (error-object-message e))) (error \"oops\" 1))\n",
              "            (exact-integer? 4) (square -5)\n",
              "            (floor-quotient -7 3) (floor-remainder -7 3)\n",
              "            (truncate-quotient -7 3) (truncate-remainder -7 3)\n",
              "            (let ((v (vector 1 2 3 4))) (vector-copy! v 1 #(8 9)) v)\n",
              "            (let ((bv (bytevector 1 2 3 4)))\n",
              "              (bytevector-copy! bv 2 #u8(7 8))\n",
              "              (list (bytevector-u8-ref bv 0) (bytevector-u8-ref bv 1)\n",
              "                    (bytevector-u8-ref bv 2) (bytevector-u8-ref bv 3)))\n",
              "            (< (abs (- (log 8 2) 3.0)) 1e-12)\n",
              "            (finite? 1e200) (infinite? (/ 1.0 0.0)) (nan? (/ 0.0 0.0))))))\n",
              "(run-guile-check)\n"
            ]
            val runeVal = I.valueToString (evalProg ("<guile-diff>", guileSrc))
            val tmpGuile = "/tmp/r7rs_guile_wrap_" ^ LargeInt.toString (Time.toMilliseconds (Time.now ())) ^ ".scm"
            val tailMark = "(run-guile-check)\n"
            val prefix = String.substring (guileSrc, 0, size guileSrc - size tailMark)
            val wrapped = "(import (scheme write))\n" ^ prefix ^ "(write (run-guile-check))\n"
            val outs = TextIO.openOut tmpGuile
            val () = (TextIO.output (outs, wrapped); TextIO.closeOut outs)
            val (st, guileOut) = runShellStdout ("guile --no-auto-compile -q --r7rs " ^ tmpGuile)
            val () = OS.FileSys.remove tmpGuile handle OS.SysErr _ => ()
            fun trimTrailingWs s =
              let
                fun dropEnd i =
                  if i <= 0 then ""
                  else
                    let val c = String.sub (s, i - 1) in
                      if c = #"\n" orelse c = #"\r" orelse c = #" " then dropEnd (i - 1)
                      else String.substring (s, 0, i)
                    end
              in
                dropEnd (size s)
              end
          in
            if OS.Process.isSuccess st then
              Expect.eq (fn s => s) ("diff vs guile --r7rs", trimTrailingWs guileOut, fn () => runeVal)
            else
              Expect.fail ("guile exited non-zero: " ^ guileOut)
          end
        else
          ()
    in
      ()
    end

  val tests =
    Test.describe "scm/r7rs/core" [
      Test.it "export completeness and zero helper leakage" testExportCompleteness,
      Test.it "base semantics (records, parameterize+call/cc, ports, utf8, errors)" testBaseSemantics,
      Test.it "char, complex, and inexact edge cases" testCharComplexInexact,
      Test.it "differential comparison vs chibi-scheme" testDifferential
    ]
end

structure R7rsCoreLibsMain = Main (struct val name = "scm/r7rs/core" val tests = R7rsCoreLibsTest.tests end)
val () = R7rsCoreLibsMain.main ()
