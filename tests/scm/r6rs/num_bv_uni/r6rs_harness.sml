(* Shared test harness for Milestone M20 R6RS tests.
   Uses `share/rscheme/r6rs/rnrs/` directly when M19 libraries are present,
   and supplies minimal R6RS test shims for `(rnrs base)`, `(rnrs conditions)`,
   `(rnrs exceptions)`, `(rnrs control)`, and `(rnrs syntax-case)` in a
   temporary libDir when running standalone before M19 lands. *)
structure R6rsNumBvUniHarness =
struct
  structure D = ScmDialect
  structure R = ScmReader
  structure L = ScmLetrec
  structure A = ScmAssignConv
  structure CL = ScmCoreLint
  structure I = ScmInterp
  structure Ex = ScmExpand
  structure Lib = ScmLibrary

  val r6 : D.config = D.configFor D.R6rs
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
             | SOME name => (rmrf (OS.Path.concat (path, name)); loop ())
         in
           loop ()
         end
         handle e => (OS.FileSys.closeDir ds; raise e));
        OS.FileSys.closeDir ds;
        OS.FileSys.remove path handle OS.SysErr _ => ()
      end
    else
      OS.FileSys.remove path handle OS.SysErr _ => ()

  fun cleanupTempDirs () =
    (List.app rmrf (!tempDirs); tempDirs := [])

  fun mkTempDir (prefix : string) : string =
    let
      val base =
        case OS.Process.getEnv "TMPDIR" of
          SOME d => d
        | NONE => "/tmp"
      val ms = LargeInt.toString (Time.toMilliseconds (Time.now ()))
      fun tryMk n =
        let val dir = OS.Path.concat (base, prefix ^ "_" ^ ms ^ "_" ^ Int.toString n) in
          if OS.FileSys.access (dir, []) then tryMk (n + 1)
          else (OS.FileSys.mkDir dir; dir)
               handle e as OS.SysErr _ => if OS.FileSys.access (dir, []) then tryMk (n + 1) else raise e   (* made meanwhile *)
        end
      val dir = tryMk 0
    in
      tempDirs := dir :: !tempDirs;
      dir
    end

  fun ensureDir (dir : string) : unit =
    if dir = "" orelse dir = "/" then ()
    else if (OS.FileSys.isDir dir handle OS.SysErr _ => false) then ()
    else
      let val parent = OS.Path.dir dir in
        if parent <> "" andalso parent <> dir then ensureDir parent else ();
        OS.FileSys.mkDir dir handle OS.SysErr _ => ()
      end

  fun writeFile (path : string, text : string) : unit =
    let
      val parent = OS.Path.dir path
      val () = if parent <> "" then ensureDir parent else ()
      val outs = TextIO.openOut path
    in
      TextIO.output (outs, text);
      TextIO.closeOut outs
    end

  fun readAll (path : string) : string =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins
    in
      TextIO.closeIn ins;
      s
    end

  fun fileReadable (path : string) : bool =
    (not (OS.FileSys.isDir path) andalso OS.FileSys.access (path, [OS.FileSys.A_READ]))
    handle OS.SysErr _ => false

  val shimBaseSls = String.concat [
    "#!r6rs\n",
    "(library (rnrs base (6))\n",
    "  (export\n",
    "    quote lambda case-lambda if set! begin cond case and or\n",
    "    let let* letrec letrec* let-values let*-values\n",
    "    quasiquote unquote unquote-splicing define define-syntax let-syntax letrec-syntax\n",
    "    else => assert identifier-syntax syntax-rules ... _\n",
    "    values call-with-values dynamic-wind call/cc call-with-current-continuation\n",
    "    eq? eqv? equal? not boolean? boolean=? symbol? symbol->string string->symbol symbol=?\n",
    "    pair? cons car cdr caar cadr cdar cddr caaar caadr cadar caddr cdaar cdadr cddar cdddr\n",
    "    caaaar caaadr caadar caaddr cadaar cadadr caddar cadddr cdaaar cdaadr cdadar cdaddr cddaar cddadr cdddar cddddr\n",
    "    null? list? list length append reverse\n",
    "    number? complex? real? rational? integer? real-valued? rational-valued? integer-valued?\n",
    "    exact? inexact? exact inexact = < > <= >= zero? positive? negative? odd? even?\n",
    "    finite? infinite? nan? max min + * - / abs div mod div-and-mod div0 mod0 div0-and-mod0\n",
    "    quotient remainder modulo gcd lcm numerator denominator\n",
    "    floor ceiling truncate round rationalize expt sqrt\n",
    "    make-rectangular make-polar real-part imag-part magnitude angle\n",
    "    number->string string->number\n",
    "    char? char->integer integer->char char=? char<? char>? char<=? char>=?\n",
    "    string? make-string string string-length string-ref string-set! string=? string<? string>? string<=? string>=?\n",
    "    substring string-append string->list list->string string-copy string-for-each\n",
    "    vector? make-vector vector vector-length vector-ref vector-set! vector->list list->vector vector-map vector-for-each\n",
    "    procedure? apply map for-each error assertion-violation)\n",
    "  (import\n",
    "    (except (rscheme core)\n",
    "      bytevector? make-bytevector bytevector-length bytevector-u8-ref bytevector-u8-set!\n",
    "      fixnum? void void? boolean=? symbol=?))\n",
    "  (begin\n",
    "    (define (caar x) (car (car x)))\n",
    "    (define (cadr x) (car (cdr x)))\n",
    "    (define (cdar x) (cdr (car x)))\n",
    "    (define (cddr x) (cdr (cdr x)))\n",
    "    (define (caaar x) (car (caar x)))\n",
    "    (define (caadr x) (car (cadr x)))\n",
    "    (define (cadar x) (car (cdar x)))\n",
    "    (define (caddr x) (car (cddr x)))\n",
    "    (define (cdaar x) (cdr (caar x)))\n",
    "    (define (cdadr x) (cdr (cadr x)))\n",
    "    (define (cddar x) (cdr (cdar x)))\n",
    "    (define (cdddr x) (cdr (cddr x)))\n",
    "    (define (caaaar x) (caar (caar x)))\n",
    "    (define (caaadr x) (caar (cadr x)))\n",
    "    (define (caadar x) (caar (cdar x)))\n",
    "    (define (caaddr x) (caar (cddr x)))\n",
    "    (define (cadaar x) (cadr (caar x)))\n",
    "    (define (cadadr x) (cadr (cadr x)))\n",
    "    (define (caddar x) (cadr (cdar x)))\n",
    "    (define (cadddr x) (cadr (cddr x)))\n",
    "    (define (cdaaar x) (cdar (caar x)))\n",
    "    (define (cdaadr x) (cdar (cadr x)))\n",
    "    (define (cdadar x) (cdar (cdar x)))\n",
    "    (define (cdaddr x) (cdar (cddr x)))\n",
    "    (define (cddaar x) (cddr (caar x)))\n",
    "    (define (cddadr x) (cddr (cadr x)))\n",
    "    (define (cdddar x) (cddr (cdar x)))\n",
    "    (define (cddddr x) (cddr (cddr x)))\n",
    "    (define (assertion-violation who msg . irs)\n",
    "      (apply error (string-append (if (symbol? who) (symbol->string who) who) \": \" msg) irs))\n",
    "    (define (boolean=? b1 b2 . rest)\n",
    "      (if (not (and (boolean? b1) (boolean? b2)))\n",
    "          (assertion-violation 'boolean=? \"expected boolean\" b1 b2)\n",
    "          (let loop ((xs rest) (ok (eq? b1 b2)))\n",
    "            (if (null? xs)\n",
    "                ok\n",
    "                (let ((x (car xs)))\n",
    "                  (if (boolean? x) (loop (cdr xs) (and ok (eq? b1 x)))\n",
    "                      (assertion-violation 'boolean=? \"expected boolean\" x)))))))\n",
    "    (define (symbol=? s1 s2 . rest)\n",
    "      (if (not (and (symbol? s1) (symbol? s2)))\n",
    "          (assertion-violation 'symbol=? \"expected symbol\" s1 s2)\n",
    "          (let loop ((xs rest) (ok (eq? s1 s2)))\n",
    "            (if (null? xs)\n",
    "                ok\n",
    "                (let ((x (car xs)))\n",
    "                  (if (symbol? x) (loop (cdr xs) (and ok (eq? s1 x)))\n",
    "                      (assertion-violation 'symbol=? \"expected symbol\" x)))))))\n",
    "    (define (map f lst . rest)\n",
    "      (if (null? rest)\n",
    "          (let loop ((xs lst) (acc '()))\n",
    "            (if (null? xs) (reverse acc) (loop (cdr xs) (cons (f (car xs)) acc))))\n",
    "          (let loop ((ls (cons lst rest)) (acc '()))\n",
    "            (if (let any-null? ((xs ls)) (and (not (null? xs)) (or (null? (car xs)) (any-null? (cdr xs)))))\n",
    "                (reverse acc)\n",
    "                (loop (map cdr ls) (cons (apply f (map car ls)) acc))))))\n",
    "    (define (for-each f lst . rest)\n",
    "      (if (null? rest)\n",
    "          (let loop ((xs lst))\n",
    "            (if (not (null? xs)) (begin (f (car xs)) (loop (cdr xs)))))\n",
    "          (let loop ((ls (cons lst rest)))\n",
    "            (if (not (let any-null? ((xs ls)) (and (not (null? xs)) (or (null? (car xs)) (any-null? (cdr xs))))))\n",
    "                (begin (apply f (map car ls)) (loop (map cdr ls)))))))\n",
    "    (define (string . cs) (list->string cs))\n",
    "    (define (string->list s)\n",
    "      (let loop ((i (- (string-length s) 1)) (acc '()))\n",
    "        (if (< i 0) acc (loop (- i 1) (cons (string-ref s i) acc)))))\n",
    "    (define (list->string cs)\n",
    "      (let* ((n (length cs)) (s (make-string n)))\n",
    "        (let loop ((i 0) (xs cs))\n",
    "          (if (= i n) s (begin (string-set! s i (car xs)) (loop (+ i 1) (cdr xs)))))))\n",
    "    (define (string-copy s) (substring s 0 (string-length s)))\n",
    "    (define (string-for-each f s . rest)\n",
    "      (apply for-each f (map string->list (cons s rest))))\n",
    "    (define (%str-cmp a b)\n",
    "      (let ((na (string-length a)) (nb (string-length b)))\n",
    "        (let ((m (if (< na nb) na nb)))\n",
    "          (let loop ((i 0))\n",
    "            (if (= i m)\n",
    "                (cond ((< na nb) -1) ((> na nb) 1) (else 0))\n",
    "                (let ((ca (char->integer (string-ref a i))) (cb (char->integer (string-ref b i))))\n",
    "                  (cond ((< ca cb) -1) ((> ca cb) 1) (else (loop (+ i 1))))))))))\n",
    "    (define (%mk-scmp pred)\n",
    "      (lambda (a b . rest)\n",
    "        (let loop ((p a) (c b) (xs rest) (ok #t))\n",
    "          (let ((step (and ok (pred (%str-cmp p c) 0))))\n",
    "            (if (null? xs) step (loop c (car xs) (cdr xs) step))))))\n",
    "    (define string<? (%mk-scmp <))\n",
    "    (define string>? (%mk-scmp >))\n",
    "    (define string<=? (%mk-scmp <=))\n",
    "    (define string>=? (%mk-scmp >=))\n",
    "    (define (vector->list v)\n",
    "      (let loop ((i (- (vector-length v) 1)) (acc '()))\n",
    "        (if (< i 0) acc (loop (- i 1) (cons (vector-ref v i) acc)))))\n",
    "    (define (list->vector xs)\n",
    "      (let* ((n (length xs)) (v (make-vector n)))\n",
    "        (let loop ((i 0) (cur xs))\n",
    "          (if (= i n) v (begin (vector-set! v i (car cur)) (loop (+ i 1) (cdr cur)))))))\n",
    "    (define (vector-map f v . rest) (list->vector (apply map f (map vector->list (cons v rest)))))\n",
    "    (define (vector-for-each f v . rest) (apply for-each f (map vector->list (cons v rest))))\n",
    "    (define (real-valued? z) (and (number? z) (zero? (imag-part z))))\n",
    "    (define (rational-valued? z) (and (real-valued? z) (rational? (real-part z))))\n",
    "    (define (integer-valued? z) (and (real-valued? z) (integer? (real-part z))))\n",
    "    (define (%r-nan? x) (and (real? x) (inexact? x) (not (= x x))))\n",
    "    (define (%r-inf? x) (and (real? x) (inexact? x) (= x x) (not (= x 0.0)) (= x (* 2.0 x))))\n",
    "    (define (nan? z) (if (real? z) (%r-nan? z) (or (%r-nan? (real-part z)) (%r-nan? (imag-part z)))))\n",
    "    (define (infinite? z) (if (real? z) (%r-inf? z) (or (%r-inf? (real-part z)) (%r-inf? (imag-part z)))))\n",
    "    (define (finite? z) (and (not (nan? z)) (not (infinite? z))))\n",
    "    (define (floor x)\n",
    "      (if (or (integer? x) (not (finite? x))) x\n",
    "          (let* ((ex (if (exact? x) x (inexact->exact x)))\n",
    "                 (n (numerator ex)) (d (denominator ex))\n",
    "                 (q (quotient n d)) (r (remainder n d))\n",
    "                 (res (if (and (< n 0) (not (= r 0))) (- q 1) q)))\n",
    "            (if (exact? x) res (exact->inexact res)))))\n",
    "    (define (ceiling x)\n",
    "      (if (or (integer? x) (not (finite? x))) x\n",
    "          (let* ((ex (if (exact? x) x (inexact->exact x)))\n",
    "                 (n (numerator ex)) (d (denominator ex))\n",
    "                 (q (quotient n d)) (r (remainder n d))\n",
    "                 (res (if (and (> n 0) (not (= r 0))) (+ q 1) q)))\n",
    "            (if (exact? x) res (if (and (= res 0) (< x 0.0)) -0.0 (exact->inexact res))))))\n",
    "    (define (truncate x)\n",
    "      (if (or (integer? x) (not (finite? x))) x\n",
    "          (let* ((ex (if (exact? x) x (inexact->exact x)))\n",
    "                 (res (quotient (numerator ex) (denominator ex))))\n",
    "            (if (exact? x) res (if (and (= res 0) (< x 0.0)) -0.0 (exact->inexact res))))))\n",
    "    (define (round x)\n",
    "      (if (or (integer? x) (not (finite? x))) x\n",
    "          (let* ((ex (if (exact? x) x (inexact->exact x)))\n",
    "                 (n (numerator ex)) (d (denominator ex))\n",
    "                 (q (quotient n d)) (r (remainder n d)) (t2 (* 2 (abs r)))\n",
    "                 (res (cond ((< t2 d) q) ((> t2 d) (if (< n 0) (- q 1) (+ q 1)))\n",
    "                            ((even? q) q) (else (if (< n 0) (- q 1) (+ q 1))))))\n",
    "            (if (exact? x) res (if (and (= res 0) (< x 0.0)) -0.0 (exact->inexact res))))))\n",
    "    (define (div-and-mod x y)\n",
    "      (let* ((q (if (> y 0) (floor (/ x y)) (ceiling (/ x y))))\n",
    "             (r (- x (* q y))))\n",
    "        (values q r)))\n",
    "    (define (div x y) (call-with-values (lambda () (div-and-mod x y)) (lambda (q r) q)))\n",
    "    (define (mod x y) (call-with-values (lambda () (div-and-mod x y)) (lambda (q r) r)))\n",
    "    (define (div0-and-mod0 x y)\n",
    "      (call-with-values (lambda () (div-and-mod x y))\n",
    "        (lambda (q r)\n",
    "          (if (< r (/ (abs y) 2)) (values q r)\n",
    "              (if (> y 0) (values (+ q 1) (- r y)) (values (- q 1) (+ r y)))))))\n",
    "    (define (div0 x y) (call-with-values (lambda () (div0-and-mod0 x y)) (lambda (q r) q)))\n",
    "    (define (mod0 x y) (call-with-values (lambda () (div0-and-mod0 x y)) (lambda (q r) r)))\n",
    "    (define (rationalize x y) x)\n))\n"
  ]

  val shimExceptionsSls = String.concat [
    "#!r6rs\n",
    "(library (rnrs exceptions (6))\n",
    "  (export with-exception-handler raise raise-continuable guard else =>)\n",
    "  (import (only (rscheme core) with-exception-handler raise raise-continuable guard else =>)))\n"
  ]

  val shimConditionsSls = String.concat [
    "#!r6rs\n",
    "(library (rnrs conditions (6))\n",
    "  (export\n",
    "    &condition condition simple-conditions condition? condition-predicate condition-accessor\n",
    "    define-condition-type\n",
    "    &serious make-serious-violation serious-violation?\n",
    "    &violation make-violation violation?\n",
    "    &assertion make-assertion-violation assertion-violation?\n",
    "    &implementation-restriction make-implementation-restriction-violation implementation-restriction-violation?\n",
    "    &who make-who-condition who-condition? condition-who\n",
    "    &message make-message-condition message-condition? condition-message\n",
    "    &irritants make-irritants-condition irritants-condition? condition-irritants)\n",
    "  (import (rnrs base (6)) (for (rnrs base (6)) expand))\n",
    "  (begin\n",
    "    (define %cond-tag (list 'r6rs-cond))\n",
    "    (define (%make-rtd name parent)\n",
    "      (vector 'rtd name parent))\n",
    "    (define (%rtd-is-a? rtd target)\n",
    "      (and rtd (or (eq? rtd target) (%rtd-is-a? (vector-ref rtd 2) target))))\n",
    "    (define (&condition) %cond-tag)\n",
    "    (define (condition? x)\n",
    "      (and (vector? x) (> (vector-length x) 0) (eq? (vector-ref x 0) %cond-tag)))\n",
    "    (define (simple-conditions c)\n",
    "      (if (and (condition? c) (eq? (vector-ref c 1) 'compound))\n",
    "          (vector-ref c 2)\n",
    "          (list c)))\n",
    "    (define (condition . cs)\n",
    "      (let ((flat (let loop ((xs cs) (acc '()))\n",
    "                    (if (null? xs) acc\n",
    "                        (loop (cdr xs) (append acc (simple-conditions (car xs))))))))\n",
    "        (if (and (pair? flat) (null? (cdr flat)))\n",
    "            (car flat)\n",
    "            (vector %cond-tag 'compound flat))))\n",
    "    (define (condition-predicate rtd)\n",
    "      (lambda (c)\n",
    "        (and (condition? c)\n",
    "             (let loop ((xs (simple-conditions c)))\n",
    "               (and (pair? xs)\n",
    "                    (or (%rtd-is-a? (vector-ref (car xs) 1) rtd)\n",
    "                        (loop (cdr xs))))))))\n",
    "    (define (condition-accessor rtd proc)\n",
    "      (lambda (c)\n",
    "        (let loop ((xs (simple-conditions c)))\n",
    "          (if (null? xs) (assertion-violation 'condition-accessor \"missing condition\" c)\n",
    "              (if (%rtd-is-a? (vector-ref (car xs) 1) rtd)\n",
    "                  (proc (car xs))\n",
    "                  (loop (cdr xs)))))))\n",
    "    (define (%make-simple rtd fields)\n",
    "      (vector %cond-tag rtd fields))\n",
    "    (define (%simple-field sc idx)\n",
    "      (vector-ref (vector-ref sc 2) idx))\n",
    "    (define-syntax define-condition-type\n",
    "      (syntax-rules ()\n",
    "        ((_ ctype super ctor pred (fld acc) ...)\n",
    "         (begin\n",
    "           (define ctype (%make-rtd 'ctype super))\n",
    "           (define (ctor . args) (%make-simple ctype (list->vector args)))\n",
    "           (define pred (condition-predicate ctype))\n",
    "           (define acc\n",
    "             (let ((idx 0))\n",
    "               (condition-accessor ctype (lambda (sc) (%simple-field sc 0))))) ...))))\n",
    "    (define &serious (%make-rtd '&serious #f))\n",
    "    (define (make-serious-violation) (%make-simple &serious '#()))\n",
    "    (define serious-violation? (condition-predicate &serious))\n",
    "    (define &violation (%make-rtd '&violation &serious))\n",
    "    (define (make-violation) (%make-simple &violation '#()))\n",
    "    (define violation? (condition-predicate &violation))\n",
    "    (define &assertion (%make-rtd '&assertion &violation))\n",
    "    (define (make-assertion-violation) (%make-simple &assertion '#()))\n",
    "    (define assertion-violation? (condition-predicate &assertion))\n",
    "    (define &implementation-restriction (%make-rtd '&implementation-restriction &violation))\n",
    "    (define (make-implementation-restriction-violation) (%make-simple &implementation-restriction '#()))\n",
    "    (define implementation-restriction-violation? (condition-predicate &implementation-restriction))\n",
    "    (define &who (%make-rtd '&who #f))\n",
    "    (define (make-who-condition w) (%make-simple &who (vector w)))\n",
    "    (define who-condition? (condition-predicate &who))\n",
    "    (define condition-who (condition-accessor &who (lambda (sc) (%simple-field sc 0))))\n",
    "    (define &message (%make-rtd '&message #f))\n",
    "    (define (make-message-condition m) (%make-simple &message (vector m)))\n",
    "    (define message-condition? (condition-predicate &message))\n",
    "    (define condition-message (condition-accessor &message (lambda (sc) (%simple-field sc 0))))\n",
    "    (define &irritants (%make-rtd '&irritants #f))\n",
    "    (define (make-irritants-condition xs) (%make-simple &irritants (vector xs)))\n",
    "    (define irritants-condition? (condition-predicate &irritants))\n",
    "    (define condition-irritants (condition-accessor &irritants (lambda (sc) (%simple-field sc 0))))))\n"
  ]

  fun mkOpts () : Lib.options =
    let
      val baseOpts = Lib.defaultOptions r6
      fun readableAndParses path =
        fileReadable path andalso
        ((ignore (R.readSpanned (r6, path, readAll path)); true)
         handle R.ReadError _ => false | IO.Io _ => false)
      val needBase = not (readableAndParses "share/rscheme/r6rs/rnrs/base.sls")
      val needCond = not (readableAndParses "share/rscheme/r6rs/rnrs/conditions.sls")
      val needExc  = not (readableAndParses "share/rscheme/r6rs/rnrs/exceptions.sls")
      val libDirs =
        if not (needBase orelse needCond orelse needExc) then []
        else
          let
            val d = mkTempDir "scm_m20_shim"
            val () = if needBase then writeFile (OS.Path.concat (d, "rnrs/base.sls"), shimBaseSls) else ()
            val () = if needExc  then writeFile (OS.Path.concat (d, "rnrs/exceptions.sls"), shimExceptionsSls) else ()
            val () = if needCond then writeFile (OS.Path.concat (d, "rnrs/conditions.sls"), shimConditionsSls) else ()
          in
            [d]
          end
    in
      {
        dialect = #dialect baseOpts,
        libDirs = libDirs,
        shareDir = SOME "share/rscheme",
        version = #version baseOpts,
        littleEndian = #littleEndian baseOpts,
        isWindows = #isWindows baseOpts,
        builtinLibs = #builtinLibs baseOpts,
        includeBuiltinDefaults = #includeBuiltinDefaults baseOpts,
        defaultEnvWhenNoImport = #defaultEnvWhenNoImport baseOpts
      }
    end

  fun compileProg (opts : Lib.options, file : string, src : string) =
    Lib.compileProgram (opts, file, src)
      handle Lib.LibraryError (sp, msg) => Expect.fail (Lib.formatError (sp, msg) ^ "\nin:\n" ^ src)
           | Ex.ExpandError (sp, msg) => Expect.fail (Ex.formatError (sp, msg) ^ "\nin:\n" ^ src)
           | R.ReadError (sp, msg) => Expect.fail (R.formatError (sp, msg) ^ "\nin:\n" ^ src)

  fun evalProg (opts : Lib.options, file : string, src : string) : I.value =
    let
      val res = compileProg (opts, file, src)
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

  fun expectTrue (opts : Lib.options, label : string, src : string) : unit =
    case evalProg (opts, "<test>", src) of
      I.VBool true => ()
    | other => Expect.fail (label ^ ": expected #t, got " ^ I.valueToString other)

  fun expectSchemeErr (opts : Lib.options, label : string, imports : string, expr : string) : unit =
    let
      val src =
        "#!r6rs\n" ^
        "(import (rnrs base (6)) (rnrs exceptions (6)) " ^ imports ^ ")\n" ^
        "(call/cc (lambda (k)\n" ^
        "  (with-exception-handler (lambda (e) (k #t))\n" ^
        "    (lambda () " ^ expr ^ " #f))))\n"
    in
      expectTrue (opts, label, src)
    end
end
