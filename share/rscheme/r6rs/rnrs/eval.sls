#!r6rs
(library (rnrs eval (6))
  (export
    eval environment)

  (import
    (rnrs base (6))
    (rnrs control (6))
    (rnrs conditions (6))
    (rnrs exceptions (6))
    (rnrs lists (6))
    (rnrs sorting (6))
    (rnrs hashtables (6))
    (rnrs enums (6))
    (rnrs unicode (6))
    (rnrs bytevectors (6))
    (rnrs records procedural (6))
    (rnrs records inspection (6))
    (rnrs records syntactic (6))
    (rnrs io ports (6))
    (rnrs io simple (6))
    (rnrs files (6))
    (rnrs programs (6))
    (rnrs arithmetic fixnums (6))
    (rnrs arithmetic flonums (6))
    (rnrs arithmetic bitwise (6))
    (rnrs mutable-pairs (6))
    (rnrs mutable-strings (6)))

  (define syntax-violation
    (case-lambda
      ((who msg form) (syntax-violation who msg form #f))
      ((who msg form subform)
       (raise
         (apply condition
           (append
             (list (make-syntax-violation form subform)
                   (make-message-condition msg))
             (if who (list (make-who-condition who)) '())))))))

  (define (%eval-identifier? x) (symbol? x))
  (define (%eval-bound-id=? a b)
    (unless (symbol? a) (assertion-violation 'bound-identifier=? "expected identifier" a))
    (unless (symbol? b) (assertion-violation 'bound-identifier=? "expected identifier" b))
    (eq? a b))
  (define (%eval-free-id=? a b)
    (unless (symbol? a) (assertion-violation 'free-identifier=? "expected identifier" a))
    (unless (symbol? b) (assertion-violation 'free-identifier=? "expected identifier" b))
    (eq? a b))
  (define (%eval-syntax->datum x) x)
  (define (%eval-datum->syntax _ctx d) d)
  (define %gen-counter 0)
  (define (%eval-gen-temps xs)
    (unless (list? xs) (assertion-violation 'generate-temporaries "expected list" xs))
    (map (lambda (_)
           (set! %gen-counter (+ %gen-counter 1))
           (string->symbol (string-append "g" (number->string %gen-counter))))
         xs))
  (define (%eval-make-var-trans proc)
    (unless (procedure? proc) (assertion-violation 'make-variable-transformer "expected procedure" proc))
    proc)

  ;; ---- Records ----

  (define-record-type (%environment %make-env environment?)
    (fields
      (immutable table %env-table)))

  (define-record-type (%r5rs-promise %make-promise %promise?)
    (fields
      (mutable done? %promise-done? %promise-done-set!)
      (mutable vals %promise-vals %promise-vals-set!)
      (mutable thunk %promise-thunk %promise-thunk-set!)))

  (define (r5rs:force obj)
    (unless (%promise? obj)
      (assertion-violation 'force "expected promise" obj))
    (if (%promise-done? obj)
        (apply values (%promise-vals obj))
        (let ((thunk (%promise-thunk obj)))
          (call-with-values
            thunk
            (lambda vals
              (unless (%promise-done? obj)
                (%promise-done-set! obj #t)
                (%promise-vals-set! obj vals)
                (%promise-thunk-set! obj #f))
              (apply values (%promise-vals obj)))))))

  (define (r5rs:exact->inexact z) (inexact z))
  (define (r5rs:inexact->exact z) (exact z))

  (define (%check-int-pair who n1 n2)
    (unless (and (real? n1) (integer? n1))
      (assertion-violation who "expected integer" n1))
    (unless (and (real? n2) (integer? n2) (not (zero? n2)))
      (assertion-violation who "expected non-zero integer" n2)))

  (define (r5rs:quotient n1 n2)
    (%check-int-pair 'quotient n1 n2)
    (let* ((inx (or (inexact? n1) (inexact? n2)))
           (a (exact n1))
           (b (exact n2))
           (q0 (div (abs a) (abs b)))
           (q (if (eq? (< a 0) (< b 0)) q0 (- q0))))
      (if inx (inexact q) q)))

  (define (r5rs:remainder n1 n2)
    (%check-int-pair 'remainder n1 n2)
    (let* ((inx (or (inexact? n1) (inexact? n2)))
           (a (exact n1))
           (b (exact n2))
           (q0 (div (abs a) (abs b)))
           (q (if (eq? (< a 0) (< b 0)) q0 (- q0)))
           (r (- a (* q b))))
      (if inx (inexact r) r)))

  (define (r5rs:modulo n1 n2)
    (%check-int-pair 'modulo n1 n2)
    (let* ((inx (or (inexact? n1) (inexact? n2)))
           (a (exact n1))
           (b (exact n2))
           (q0 (div (abs a) (abs b)))
           (q (if (eq? (< a 0) (< b 0)) q0 (- q0)))
           (r (- a (* q b)))
           (m (if (and (not (zero? r)) (not (eq? (< r 0) (< b 0))))
                  (+ r b)
                  r)))
      (if inx (inexact m) m)))

  ;; ---- Binding helpers ----

  (define-syntax %vals
    (syntax-rules ()
      ((_) '())
      ((_ a rest ...)
       (cons (cons 'a (cons 'val a)) (%vals rest ...)))))

  (define-syntax %syns
    (syntax-rules ()
      ((_) '())
      ((_ a rest ...)
       (cons (cons 'a (cons 'syn 'a)) (%syns rest ...)))))

  (define (%base-syns)
    (%syns
      quote lambda if set! begin cond case and or
      let let* letrec letrec* let-values let*-values
      quasiquote unquote unquote-splicing
      define define-syntax let-syntax letrec-syntax
      else => assert syntax-rules identifier-syntax ... _))

  (define (%base-vals-1)
    (%vals
      eq? eqv? equal?
      not boolean? boolean=?
      pair? cons car cdr
      caar cadr cdar cddr
      caaar caadr cadar caddr cdaar cdadr cddar cdddr
      caaaar caaadr caadar caaddr cadaar cadadr caddar cadddr
      cdaaar cdaadr cdadar cdaddr cddaar cddadr cdddar cddddr
      null? list? list length append reverse list-tail list-ref
      map for-each))

  (define (%base-vals-2)
    (%vals
      symbol? symbol=? symbol->string string->symbol
      char? char->integer integer->char
      char=? char<? char>? char<=? char>=?
      string? make-string string string-length string-ref
      string=? string<? string>? string<=? string>=?
      substring string-append string->list list->string
      string-copy string-for-each
      vector? make-vector vector vector-length vector-ref vector-set!
      vector->list list->vector vector-fill!
      vector-map vector-for-each))

  (define (%base-vals-3)
    (%vals
      number? complex? real? rational? integer?
      real-valued? rational-valued? integer-valued?
      exact? inexact? exact inexact
      = < > <= >=
      zero? positive? negative? odd? even? finite? infinite? nan?
      max min + * - / abs
      div-and-mod div mod div0-and-mod0 div0 mod0))

  (define (%base-vals-4)
    (%vals
      gcd lcm numerator denominator
      floor ceiling truncate round rationalize
      exp log sin cos tan asin acos atan
      sqrt exact-integer-sqrt expt
      make-rectangular make-polar real-part imag-part magnitude angle
      number->string string->number
      procedure? apply
      call-with-current-continuation call/cc
      values call-with-values
      dynamic-wind
      error assertion-violation))

  (define (%base-entries)
    (append (%base-syns) (%base-vals-1) (%base-vals-2) (%base-vals-3) (%base-vals-4)))

  (define (%unicode-entries)
    (%vals
      char-upcase char-downcase char-titlecase char-foldcase
      char-ci=? char-ci<? char-ci>? char-ci<=? char-ci>=?
      char-alphabetic? char-numeric? char-whitespace?
      char-upper-case? char-lower-case? char-title-case?
      char-general-category
      string-upcase string-downcase string-titlecase string-foldcase
      string-ci=? string-ci<? string-ci>? string-ci<=? string-ci>=?
      string-normalize-nfd string-normalize-nfkd
      string-normalize-nfc string-normalize-nfkc))

  (define (%bv-vals-1)
    (%vals
      native-endianness
      bytevector? make-bytevector bytevector-length bytevector=?
      bytevector-fill! bytevector-copy! bytevector-copy
      bytevector-u8-ref bytevector-s8-ref bytevector-u8-set! bytevector-s8-set!
      bytevector-uint-ref bytevector-sint-ref bytevector-uint-set! bytevector-sint-set!
      bytevector->uint-list bytevector->sint-list
      uint-list->bytevector sint-list->bytevector
      bytevector-u16-ref bytevector-s16-ref bytevector-u16-native-ref bytevector-s16-native-ref
      bytevector-u16-set! bytevector-s16-set! bytevector-u16-native-set! bytevector-s16-native-set!))

  (define (%bv-vals-2)
    (%vals
      bytevector-u32-ref bytevector-s32-ref bytevector-u32-native-ref bytevector-s32-native-ref
      bytevector-u32-set! bytevector-s32-set! bytevector-u32-native-set! bytevector-s32-native-set!
      bytevector-u64-ref bytevector-s64-ref bytevector-u64-native-ref bytevector-s64-native-ref
      bytevector-u64-set! bytevector-s64-set! bytevector-u64-native-set! bytevector-s64-native-set!
      bytevector-ieee-single-native-ref bytevector-ieee-single-ref
      bytevector-ieee-single-native-set! bytevector-ieee-single-set!
      bytevector-ieee-double-native-ref bytevector-ieee-double-ref
      bytevector-ieee-double-native-set! bytevector-ieee-double-set!
      string->utf8 utf8->string
      string->utf16 utf16->string
      string->utf32 utf32->string))

  (define (%bytevector-entries)
    (append (%syns endianness) (%bv-vals-1) (%bv-vals-2)))

  (define (%lists-entries)
    (%vals
      find for-all exists filter partition
      fold-left fold-right
      remp remove remv remq
      memp member memv memq
      assp assoc assv assq
      cons*))

  (define (%sorting-entries)
    (%vals list-sort vector-sort vector-sort!))

  (define (%control-entries)
    (%syns when unless do case-lambda))

  (define (%records-proc-entries)
    (%vals
      make-record-type-descriptor
      make-record-constructor-descriptor
      record-constructor record-predicate
      record-accessor record-mutator
      record-type-descriptor?))

  (define (%records-insp-entries)
    (%vals
      record? record-rtd
      record-type-name record-type-parent record-type-uid
      record-type-generative? record-type-sealed? record-type-opaque?
      record-type-field-names record-field-mutable?))

  (define (%records-synt-entries)
    (%syns
      define-record-type fields mutable immutable parent protocol
      sealed opaque nongenerative parent-rtd
      record-type-descriptor record-constructor-descriptor))

  (define (%exceptions-entries)
    (append
      (%syns guard else =>)
      (%vals with-exception-handler raise raise-continuable)))

  (define (%conditions-entries)
    (append
      (%syns define-condition-type)
      (%vals
        &condition condition? condition simple-conditions
        condition-predicate condition-accessor
        &message make-message-condition message-condition? condition-message
        &warning make-warning warning?
        &serious make-serious-condition serious-condition?
        &error make-error error?
        &violation make-violation violation?
        &assertion make-assertion-violation assertion-violation?
        &irritants make-irritants-condition irritants-condition? condition-irritants
        &who make-who-condition who-condition? condition-who
        &non-continuable make-non-continuable-violation non-continuable-violation?
        &implementation-restriction make-implementation-restriction-violation
        implementation-restriction-violation?
        &lexical make-lexical-violation lexical-violation?
        &syntax make-syntax-violation syntax-violation?
        syntax-violation-form syntax-violation-subform
        &undefined make-undefined-violation undefined-violation?)))

  (define (%io-cond-entries)
    (%vals
      &i/o make-i/o-error i/o-error?
      &i/o-read make-i/o-read-error i/o-read-error?
      &i/o-write make-i/o-write-error i/o-write-error?
      &i/o-invalid-position make-i/o-invalid-position-error i/o-invalid-position-error?
      i/o-invalid-position-error-position
      &i/o-filename make-i/o-filename-error i/o-filename-error?
      i/o-filename-error-filename
      &i/o-file-protection make-i/o-file-protection-error i/o-file-protection-error?
      &i/o-file-is-read-only make-i/o-file-is-read-only-error i/o-file-is-read-only-error?
      &i/o-file-already-exists make-i/o-file-already-exists-error i/o-file-already-exists-error?
      &i/o-file-does-not-exist make-i/o-file-does-not-exist-error i/o-file-does-not-exist-error?
      &i/o-port make-i/o-port-error i/o-port-error?
      i/o-port-error-port
      &i/o-decoding make-i/o-decoding-error i/o-decoding-error?
      &i/o-encoding make-i/o-encoding-error i/o-encoding-error?
      i/o-encoding-error-char))

  (define (%io-ports-vals-1)
    (%vals
      buffer-mode?
      latin-1-codec utf-8-codec utf-16-codec
      native-eol-style
      make-transcoder transcoder-codec transcoder-eol-style transcoder-error-handling-mode
      native-transcoder bytevector->string string->bytevector
      eof-object eof-object?
      port? port-transcoder textual-port? binary-port? transcoded-port
      port-has-port-position? port-position
      port-has-set-port-position!? set-port-position!
      close-port call-with-port))

  (define (%io-ports-vals-2)
    (%vals
      input-port? port-eof?
      open-file-input-port open-bytevector-input-port open-string-input-port
      standard-input-port current-input-port
      make-custom-binary-input-port make-custom-textual-input-port
      get-u8 lookahead-u8 get-bytevector-n get-bytevector-n! get-bytevector-some get-bytevector-all
      get-char lookahead-char get-string-n get-string-n! get-string-all get-line get-datum
      output-port? flush-output-port output-port-buffer-mode
      open-file-output-port open-bytevector-output-port open-string-output-port
      standard-output-port standard-error-port current-output-port current-error-port
      make-custom-binary-output-port make-custom-textual-output-port
      put-u8 put-bytevector put-char put-string put-datum
      open-file-input/output-port
      make-custom-binary-input/output-port make-custom-textual-input/output-port))

  (define (%io-ports-entries)
    (append
      (%io-cond-entries)
      (%syns file-options buffer-mode eol-style error-handling-mode)
      (%io-ports-vals-1)
      (%io-ports-vals-2)))

  (define (%io-simple-only-entries)
    (%vals
      call-with-input-file call-with-output-file
      with-input-from-file with-output-to-file
      open-input-file open-output-file
      close-input-port close-output-port
      read-char peek-char read
      write-char newline display write))

  (define (%io-simple-entries)
    (append
      (%io-cond-entries)
      (%vals
        eof-object eof-object?
        input-port? output-port?
        current-input-port current-output-port current-error-port)
      (%io-simple-only-entries)))

  (define (%files-only-entries)
    (%vals file-exists? delete-file))

  (define (%files-entries)
    (append
      (%files-only-entries)
      (remp (lambda (p) (memq (car p) '(&i/o-port make-i/o-port-error i/o-port-error?
                                         i/o-port-error-port &i/o-decoding make-i/o-decoding-error
                                         i/o-decoding-error? &i/o-encoding make-i/o-encoding-error
                                         i/o-encoding-error? i/o-encoding-error-char)))
            (%io-cond-entries))))

  (define (%programs-entries)
    (%vals command-line exit))

  (define (%fixnums-entries)
    (%vals
      fixnum? fixnum-width least-fixnum greatest-fixnum
      fx=? fx<? fx>? fx<=? fx>=?
      fxzero? fxpositive? fxnegative? fxodd? fxeven?
      fxmax fxmin fx+ fx- fx*
      fxdiv fxmod fxdiv-and-mod
      fxdiv0 fxmod0 fxdiv0-and-mod0
      fx+/carry fx-/carry fx*/carry
      fxnot fxand fxior fxxor fxif
      fxbit-count fxlength fxfirst-bit-set fxbit-set? fxcopy-bit
      fxbit-field fxcopy-bit-field
      fxarithmetic-shift fxarithmetic-shift-left fxarithmetic-shift-right
      fxrotate-bit-field fxreverse-bit-field))

  (define (%flonums-entries)
    (%vals
      flonum? real->flonum
      fl=? fl<? fl>? fl<=? fl>=?
      flinteger? flzero? flpositive? flnegative? flodd? fleven?
      flfinite? flinfinite? flnan?
      flmax flmin fl+ fl- fl* fl/
      fldiv flmod fldiv-and-mod
      fldiv0 flmod0 fldiv0-and-mod0
      flnumerator fldenominator
      flfloor flceiling fltruncate flround
      flexp fllog flsin flcos fltan flasin flacos flatan flsqrt flexpt
      fixnum->flonum
      &no-infinities make-no-infinities-violation no-infinities-violation?
      &no-nans make-no-nans-violation no-nans-violation?))

  (define (%bitwise-entries)
    (%vals
      bitwise-not bitwise-and bitwise-ior bitwise-xor bitwise-if
      bitwise-bit-count bitwise-length bitwise-first-bit-set bitwise-bit-set?
      bitwise-copy-bit bitwise-bit-field bitwise-copy-bit-field
      bitwise-arithmetic-shift bitwise-arithmetic-shift-left bitwise-arithmetic-shift-right
      bitwise-rotate-bit-field bitwise-reverse-bit-field))

  (define (%syntax-case-entries)
    (append
      (%syns syntax-case syntax quasisyntax unsyntax unsyntax-splicing with-syntax ... _)
      (list
        (cons 'make-variable-transformer (cons 'val %eval-make-var-trans))
        (cons 'identifier? (cons 'val %eval-identifier?))
        (cons 'bound-identifier=? (cons 'val %eval-bound-id=?))
        (cons 'free-identifier=? (cons 'val %eval-free-id=?))
        (cons 'datum->syntax (cons 'val %eval-datum->syntax))
        (cons 'syntax->datum (cons 'val %eval-syntax->datum))
        (cons 'generate-temporaries (cons 'val %eval-gen-temps))
        (cons 'syntax-violation (cons 'val syntax-violation)))))

  (define (%hashtables-entries)
    (%vals
      make-eq-hashtable make-eqv-hashtable make-hashtable
      hashtable? hashtable-size hashtable-ref hashtable-set! hashtable-delete!
      hashtable-contains? hashtable-update! hashtable-copy hashtable-clear!
      hashtable-keys hashtable-entries
      hashtable-equivalence-function hashtable-hash-function hashtable-mutable?
      equal-hash string-hash string-ci-hash symbol-hash))

  (define (%enums-entries)
    (append
      (%syns define-enumeration)
      (%vals
        make-enumeration enum-set-universe enum-set-indexer enum-set-constructor
        enum-set->list enum-set-member? enum-set-subset? enum-set=?
        enum-set-union enum-set-intersection enum-set-difference
        enum-set-complement enum-set-projection)))

  (define (%mutable-pairs-entries)
    (%vals set-car! set-cdr!))

  (define (%mutable-strings-entries)
    (%vals string-set! string-fill!))

  (define (%rnrs-all-entries)
    (append
      (%base-entries) (%unicode-entries) (%bytevector-entries)
      (%lists-entries) (%sorting-entries) (%control-entries)
      (%records-proc-entries) (%records-insp-entries) (%records-synt-entries)
      (append (%syns guard) (%vals with-exception-handler raise raise-continuable))
      (%conditions-entries)
      (%io-ports-entries) (%io-simple-only-entries) (%files-only-entries) (%programs-entries)
      (%fixnums-entries) (%flonums-entries) (%bitwise-entries)
      (append (%syns syntax-case syntax quasisyntax unsyntax unsyntax-splicing with-syntax)
              (list
                (cons 'make-variable-transformer (cons 'val %eval-make-var-trans))
                (cons 'identifier? (cons 'val %eval-identifier?))
                (cons 'bound-identifier=? (cons 'val %eval-bound-id=?))
                (cons 'free-identifier=? (cons 'val %eval-free-id=?))
                (cons 'datum->syntax (cons 'val %eval-datum->syntax))
                (cons 'syntax->datum (cons 'val %eval-syntax->datum))
                (cons 'generate-temporaries (cons 'val %eval-gen-temps))
                (cons 'syntax-violation (cons 'val syntax-violation))))
      (%hashtables-entries) (%enums-entries)))

  (define (%r5rs-entries)
    (append
      (%syns delay)
      (list
        (cons 'exact->inexact (cons 'val r5rs:exact->inexact))
        (cons 'inexact->exact (cons 'val r5rs:inexact->exact))
        (cons 'quotient (cons 'val r5rs:quotient))
        (cons 'remainder (cons 'val r5rs:remainder))
        (cons 'modulo (cons 'val r5rs:modulo))
        (cons 'force (cons 'val r5rs:force))
        (cons 'null-environment (cons 'val r5rs:null-environment))
        (cons 'scheme-report-environment (cons 'val r5rs:scheme-report-environment)))))

  (define (%lookup-lib name)
    (cond
      ((equal? name '(rnrs)) (%rnrs-all-entries))
      ((equal? name '(rnrs base)) (%base-entries))
      ((equal? name '(rnrs unicode)) (%unicode-entries))
      ((equal? name '(rnrs bytevectors)) (%bytevector-entries))
      ((equal? name '(rnrs lists)) (%lists-entries))
      ((equal? name '(rnrs sorting)) (%sorting-entries))
      ((equal? name '(rnrs control)) (%control-entries))
      ((equal? name '(rnrs records procedural)) (%records-proc-entries))
      ((equal? name '(rnrs records inspection)) (%records-insp-entries))
      ((equal? name '(rnrs records syntactic)) (%records-synt-entries))
      ((equal? name '(rnrs exceptions)) (%exceptions-entries))
      ((equal? name '(rnrs conditions)) (%conditions-entries))
      ((equal? name '(rnrs io ports)) (%io-ports-entries))
      ((equal? name '(rnrs io simple)) (%io-simple-entries))
      ((equal? name '(rnrs files)) (%files-entries))
      ((equal? name '(rnrs programs)) (%programs-entries))
      ((equal? name '(rnrs arithmetic fixnums)) (%fixnums-entries))
      ((equal? name '(rnrs arithmetic flonums)) (%flonums-entries))
      ((equal? name '(rnrs arithmetic bitwise)) (%bitwise-entries))
      ((equal? name '(rnrs syntax-case)) (%syntax-case-entries))
      ((equal? name '(rnrs hashtables)) (%hashtables-entries))
      ((equal? name '(rnrs enums)) (%enums-entries))
      ((equal? name '(rnrs eval)) (%vals eval environment))
      ((equal? name '(rnrs mutable-pairs)) (%mutable-pairs-entries))
      ((equal? name '(rnrs mutable-strings)) (%mutable-strings-entries))
      ((equal? name '(rnrs r5rs)) (%r5rs-entries))
      (else #f)))

  ;; ---- Import spec parser & validator ----

  (define (%nonneg-exact-int? x)
    (and (integer? x) (exact? x) (>= x 0)))

  (define (%match-subver? sub)
    (cond
      ((%nonneg-exact-int? sub) (= sub 6))
      ((and (list? sub) (pair? sub))
       (case (car sub)
         ((>=) (and (= (length sub) 2) (%nonneg-exact-int? (cadr sub)) (>= 6 (cadr sub))))
         ((<=) (and (= (length sub) 2) (%nonneg-exact-int? (cadr sub)) (<= 6 (cadr sub))))
         ((and) (for-all %match-subver? (cdr sub)))
         ((or) (exists %match-subver? (cdr sub)))
         ((not) (and (= (length sub) 2) (not (%match-subver? (cadr sub)))))
         (else (syntax-violation 'environment "invalid sub-version reference" sub))))
      (else (syntax-violation 'environment "invalid sub-version reference" sub))))

  (define (%match-version? vref)
    (cond
      ((null? vref) #t)
      ((not (list? vref))
       (syntax-violation 'environment "invalid version reference" vref))
      ((eq? (car vref) 'and)
       (for-all %match-version? (cdr vref)))
      ((eq? (car vref) 'or)
       (exists %match-version? (cdr vref)))
      ((eq? (car vref) 'not)
       (unless (= (length vref) 2)
         (syntax-violation 'environment "invalid version not reference" vref))
       (not (%match-version? (cadr vref))))
      (else
       (and (%match-subver? (car vref))
            (null? (cdr vref))))))

  (define (%split-lib-ref spec)
    (unless (and (list? spec) (pair? spec))
      (syntax-violation 'environment "invalid library reference" spec))
    (let* ((rev (reverse spec))
           (last (car rev))
           (init (reverse (cdr rev))))
      (if (list? last)
          (begin
            (when (null? init)
              (syntax-violation 'environment "missing library name before version" spec))
            (for-each (lambda (s)
                        (unless (or (symbol? s) (%nonneg-exact-int? s))
                          (syntax-violation 'environment "invalid library name part" s)))
                      init)
            (values init last #t))
          (begin
            (for-each (lambda (s)
                        (unless (or (symbol? s) (%nonneg-exact-int? s))
                          (syntax-violation 'environment "invalid library name part" s)))
                      spec)
            (values spec '() #f)))))

  (define (%valid-level? lvl)
    (or (eq? lvl 'run)
        (eq? lvl 'expand)
        (and (list? lvl) (= (length lvl) 2)
             (eq? (car lvl) 'meta)
             (integer? (cadr lvl))
             (exact? (cadr lvl)))))

  (define (%resolve-import-set spec allow-for?)
    (unless (and (list? spec) (pair? spec))
      (syntax-violation 'environment "invalid import spec" spec))
    (let ((head (car spec))
          (rest (cdr spec)))
      (case head
        ((only)
         (when (null? rest)
           (syntax-violation 'environment "only requires an import set" spec))
         (let ((inner (%resolve-import-set (car rest) #f))
               (ids (cdr rest)))
           (for-each (lambda (id)
                       (unless (symbol? id)
                         (syntax-violation 'environment "only expects identifiers" id))
                       (unless (assq id inner)
                         (assertion-violation 'environment "identifier not exported by import set" id spec)))
                     ids)
           (filter (lambda (e) (memq (car e) ids)) inner)))
        ((except)
         (when (null? rest)
           (syntax-violation 'environment "except requires an import set" spec))
         (let ((inner (%resolve-import-set (car rest) #f))
               (ids (cdr rest)))
           (for-each (lambda (id)
                       (unless (symbol? id)
                         (syntax-violation 'environment "except expects identifiers" id))
                       (unless (assq id inner)
                         (assertion-violation 'environment "identifier not exported by import set" id spec)))
                     ids)
           (remp (lambda (e) (memq (car e) ids)) inner)))
        ((prefix)
         (unless (= (length rest) 2)
           (syntax-violation 'environment "prefix requires import set and identifier" spec))
         (unless (symbol? (cadr rest))
           (syntax-violation 'environment "prefix expects identifier" (cadr rest)))
         (let ((inner (%resolve-import-set (car rest) #f))
               (pfx (symbol->string (cadr rest))))
           (map (lambda (e)
                  (cons (string->symbol (string-append pfx (symbol->string (car e))))
                        (cdr e)))
                inner)))
        ((rename)
         (when (null? rest)
           (syntax-violation 'environment "rename requires an import set" spec))
         (let ((inner (%resolve-import-set (car rest) #f))
               (pairs (cdr rest)))
           (for-each (lambda (p)
                       (unless (and (list? p) (= (length p) 2)
                                    (symbol? (car p)) (symbol? (cadr p)))
                         (syntax-violation 'environment "rename expects (old new) pairs" p))
                       (unless (assq (car p) inner)
                         (assertion-violation 'environment "identifier not exported by import set" (car p) spec)))
                     pairs)
           (map (lambda (e)
                  (let ((m (assq (car e) pairs)))
                    (if m (cons (cadr m) (cdr e)) e)))
                inner)))
        ((library)
         (unless (= (length rest) 1)
           (syntax-violation 'environment "(library ...) expects one reference" spec))
         (%resolve-lib-ref (car rest)))
        ((for)
         (unless allow-for?
           (syntax-violation 'environment "for cannot be nested inside import modifiers" spec))
         (when (null? rest)
           (syntax-violation 'environment "for requires an import set" spec))
         (for-each (lambda (lvl)
                     (unless (%valid-level? lvl)
                       (syntax-violation 'environment "invalid import level" lvl)))
                   (cdr rest))
         (%resolve-import-set (car rest) #f))
        (else (%resolve-lib-ref spec)))))

  (define (%resolve-lib-ref spec)
    (let-values (((name vref has-ver?) (%split-lib-ref spec)))
      (let ((lib (%lookup-lib name)))
        (unless lib
          (assertion-violation 'environment "unknown library" spec))
        (when has-ver?
          (unless (%match-version? vref)
            (assertion-violation 'environment "library version mismatch" spec)))
        lib)))

  (define (environment . specs)
    (let* ((resolved (map (lambda (spec) (%resolve-import-set spec #t)) specs))
           (total (fold-left (lambda (acc es) (+ acc (length es))) 16 resolved))
           (ht (make-eq-hashtable (* total 2))))
      (for-each
        (lambda (entries)
          (for-each
            (lambda (e)
              (let ((nm (car e))
                    (bnd (cdr e)))
                (if (hashtable-contains? ht nm)
                    (let ((prev (hashtable-ref ht nm #f)))
                      (unless (equal? prev bnd)
                        (assertion-violation 'environment "conflicting imported bindings" nm)))
                    (hashtable-set! ht nm bnd))))
            entries))
        resolved)
      (%make-env ht)))

  ;; ---- R5RS environments ----

  (define (r5rs:null-environment version)
    (unless (and (integer? version) (exact? version) (= version 5))
      (assertion-violation 'null-environment "unsupported R5RS version" version))
    (environment
      '(only (rnrs base (6))
             quote lambda if set! begin cond case and or
             let let* letrec quasiquote unquote unquote-splicing
             define define-syntax let-syntax letrec-syntax
             syntax-rules ... _ else =>)
      '(only (rnrs control (6)) do)
      '(only (rnrs r5rs (6)) delay)))

  (define (r5rs:scheme-report-environment version)
    (unless (and (integer? version) (exact? version) (= version 5))
      (assertion-violation 'scheme-report-environment "unsupported R5RS version" version))
    (environment
      '(except (rnrs base (6))
               let-values let*-values letrec* assert identifier-syntax
               boolean=? symbol=? vector-map vector-for-each string-for-each
               real-valued? rational-valued? integer-valued?
               exact inexact finite? infinite? nan?
               div-and-mod div mod div0-and-mod0 div0 mod0
               exact-integer-sqrt error assertion-violation)
      '(only (rnrs control (6)) do)
      '(only (rnrs lists (6)) assoc assq assv member memq memv)
      '(only (rnrs unicode (6))
             char-alphabetic? char-numeric? char-whitespace?
             char-upper-case? char-lower-case?
             char-upcase char-downcase
             char-ci=? char-ci<? char-ci>? char-ci<=? char-ci>=?
             string-ci=? string-ci<? string-ci>? string-ci<=? string-ci>=?)
      '(only (rnrs io simple (6))
             eof-object? call-with-input-file call-with-output-file
             input-port? output-port?
             current-input-port current-output-port
             with-input-from-file with-output-to-file
             open-input-file open-output-file
             close-input-port close-output-port
             read-char peek-char read
             write-char newline display write)
      '(rnrs mutable-pairs (6))
      '(rnrs mutable-strings (6))
      '(rnrs eval (6))
      '(rnrs r5rs (6))))

  ;; ---- Hygiene / Marked Identifier Representation ----

  (define-record-type (%marked %make-marked %marked?)
    (fields
      (immutable sym %marked-sym)
      (immutable mark %marked-mark)
      (immutable lex %marked-lex)))

  (define (%id? x)
    (or (symbol? x) (%marked? x)))

  (define (%id-sym x)
    (if (%marked? x) (%marked-sym x) x))

  (define (%id-mark x)
    (if (%marked? x) (%marked-mark x) 0))

  (define (%unwrap-datum x)
    (cond
      ((%marked? x) (%marked-sym x))
      ((pair? x) (cons (%unwrap-datum (car x)) (%unwrap-datum (cdr x))))
      ((vector? x) (vector-map %unwrap-datum x))
      (else x)))

  ;; ---- Lexical Frame Lookup ----
  ;; lex is (list-of-frames . top-env-hashtable)
  ;; Each frame is an alist of ((sym . mark) . entry)
  ;; entry is (cons 'local box-vec) | (cons 'macro transformer) | (cons 'syn kw)

  (define (%lookup-lex id lex)
    (let ((sym (%id-sym id))
          (mrk (%id-mark id)))
      (let lp ((frames (car lex)))
        (if (null? frames)
            (if (%marked? id)
                (%lookup-lex-sym sym (%marked-lex id))
                (hashtable-ref (cdr lex) sym #f))
            (let lp-f ((al (car frames)))
              (if (null? al)
                  (lp (cdr frames))
                  (let* ((entry (car al))
                         (k (car entry)))
                    (if (and (eq? (car k) sym) (eqv? (cdr k) mrk))
                        (cdr entry)
                        (lp-f (cdr al))))))))))

  (define (%lookup-lex-sym sym lex)
    (let lp ((frames (car lex)))
      (if (null? frames)
          (hashtable-ref (cdr lex) sym #f)
          (let lp-f ((al (car frames)))
            (if (null? al)
                (lp (cdr frames))
                (let* ((entry (car al))
                       (k (car entry)))
                  (if (and (eq? (car k) sym) (eqv? (cdr k) 0))
                      (cdr entry)
                      (lp-f (cdr al)))))))))

  (define (%extend-lex frames-alist lex)
    (cons (cons frames-alist (car lex)) (cdr lex)))

  (define (%kw? x kw lex)
    (and (%id? x)
         (let ((b (%lookup-lex x lex)))
           (and b (eq? (car b) 'syn) (eq? (cdr b) kw)))))

  (define (%kw-unbound-or? x kw lex)
    (and (%id? x)
         (let ((b (%lookup-lex x lex)))
           (if b
               (and (eq? (car b) 'syn) (eq? (cdr b) kw))
               (eq? (%id-sym x) kw)))))

  ;; ---- Syntax-Rules Transformer ----

  (define (%pvar? x pvars)
    (and (symbol? x) (memq x pvars)))

  (define (%ellipsis? x lits)
    (and (%id? x) (eq? (%id-sym x) '...) (not (memq '... lits))))

  (define (%underscore? x lits)
    (and (%id? x) (eq? (%id-sym x) '_) (not (memq '_ lits))))

  (define (%collect-pvars pat lits)
    (cond
      ((%id? pat)
       (let ((s (%id-sym pat)))
         (if (or (memq s lits) (%ellipsis? pat lits) (%underscore? pat lits))
             '()
             (list pat))))
      ((pair? pat)
       (if (and (pair? (cdr pat)) (%ellipsis? (cadr pat) lits))
           (append (%collect-pvars (car pat) lits)
                   (%collect-pvars (cddr pat) lits))
           (append (%collect-pvars (car pat) lits)
                   (%collect-pvars (cdr pat) lits))))
      ((vector? pat)
       (%collect-pvars (vector->list pat) lits))
      (else '())))

  (define (%lit-match? inp lit def-lex use-lex)
    (and (%id? inp)
         (let ((b-in (%lookup-lex inp use-lex))
               (b-lit (%lookup-lex-sym lit def-lex)))
           (cond
             ((and b-in b-lit) (equal? b-in b-lit))
             ((and (not b-in) (not b-lit)) (eq? (%id-sym inp) lit))
             (else #f)))))

  (define (%match-pat pat inp lits def-lex use-lex)
    (cond
      ((%underscore? pat lits) '())
      ((%id? pat)
       (let ((s (%id-sym pat)))
         (if (memq s lits)
             (and (%lit-match? inp s def-lex use-lex) '())
             (list (cons pat inp)))))
      ((pair? pat)
       (if (and (pair? (cdr pat)) (%ellipsis? (cadr pat) lits))
           (let ((subpat (car pat))
                 (tailpat (cddr pat)))
             (if (not (list? inp))
                 #f
                 (let* ((subvars (%collect-pvars subpat lits))
                        (tail-len (let lp ((t tailpat) (n 0))
                                    (if (pair? t) (lp (cdr t) (+ n 1)) n))))
                   (and (>= (length inp) tail-len)
                        (let* ((n-rep (- (length inp) tail-len))
                               (prefix (let lp ((xs inp) (k n-rep) (acc '()))
                                         (if (= k 0) (reverse acc) (lp (cdr xs) (- k 1) (cons (car xs) acc)))))
                               (suffix (list-tail inp n-rep))
                               (m-tail (%match-pat tailpat suffix lits def-lex use-lex)))
                          (and m-tail
                               (let lp ((elems prefix)
                                        (cols (map (lambda (v) (cons v '())) subvars)))
                                 (if (null? elems)
                                     (append (map (lambda (c) (cons (car c) (reverse (cdr c)))) cols)
                                             m-tail)
                                     (let ((m1 (%match-pat subpat (car elems) lits def-lex use-lex)))
                                       (and m1
                                            (lp (cdr elems)
                                                (map (lambda (c)
                                                       (let ((found (assq (car c) m1)))
                                                         (cons (car c) (cons (cdr found) (cdr c)))))
                                                     cols))))))))))))
           (and (pair? inp)
                (let ((m1 (%match-pat (car pat) (car inp) lits def-lex use-lex)))
                  (and m1
                       (let ((m2 (%match-pat (cdr pat) (cdr inp) lits def-lex use-lex)))
                         (and m2 (append m1 m2))))))))
      ((vector? pat)
       (and (vector? inp)
            (%match-pat (vector->list pat) (vector->list inp) lits def-lex use-lex)))
      (else
       (and (equal? pat (%unwrap-datum inp)) '()))))

  (define (%tmpl-pvars tmpl env lits)
    (cond
      ((%id? tmpl)
       (let ((b (assq tmpl env)))
         (if b (list b) '())))
      ((pair? tmpl)
       (append (%tmpl-pvars (car tmpl) env lits)
               (%tmpl-pvars (cdr tmpl) env lits)))
      ((vector? tmpl)
       (%tmpl-pvars (vector->list tmpl) env lits))
      (else '())))

  (define (%mark-gen)
    (let ((c 0))
      (lambda ()
        (set! c (+ c 1))
        c)))

  (define %next-mark (%mark-gen))

  (define (%transcribe tmpl env lits depth mark def-lex)
    (cond
      ((%id? tmpl)
       (let ((b (assq tmpl env)))
         (if b
             (cdr b)
             (if (%marked? tmpl)
                 tmpl
                 (%make-marked tmpl mark def-lex)))))
      ((pair? tmpl)
       (if (and (pair? (cdr tmpl)) (%ellipsis? (cadr tmpl) lits))
           (let* ((sub (car tmpl))
                  (rest (cddr tmpl))
                  (used (%tmpl-pvars sub env lits)))
             (when (null? used)
               (syntax-violation 'syntax-rules "no pattern variables before ellipsis" tmpl))
             (let ((rep-len (length (cdar used))))
               (for-each (lambda (p)
                           (unless (= (length (cdr p)) rep-len)
                             (syntax-violation 'syntax-rules "incompatible ellipsis lengths" tmpl)))
                         used)
               (let lp ((i 0) (acc '()))
                 (if (= i rep-len)
                     (append (reverse acc) (%transcribe rest env lits depth mark def-lex))
                     (let ((sub-env (map (lambda (e)
                                           (if (memq (car e) (map car used))
                                               (cons (car e) (list-ref (cdr e) i))
                                               e))
                                         env)))
                       (lp (+ i 1)
                           (cons (%transcribe sub sub-env lits (+ depth 1) mark def-lex)
                                 acc)))))))
           (cons (%transcribe (car tmpl) env lits depth mark def-lex)
                 (%transcribe (cdr tmpl) env lits depth mark def-lex))))
      ((vector? tmpl)
       (list->vector (%transcribe (vector->list tmpl) env lits depth mark def-lex)))
      (else tmpl)))

  (define (%compile-syntax-rules form def-lex)
    (unless (and (list? form) (>= (length form) 2) (list? (cadr form)))
      (syntax-violation 'syntax-rules "malformed syntax-rules" form))
    (let* ((lits (map %id-sym (cadr form)))
           (rules (cddr form)))
      (for-each (lambda (r)
                  (unless (and (list? r) (= (length r) 2) (pair? (car r)))
                    (syntax-violation 'syntax-rules "malformed syntax-rules clause" r)))
                rules)
      (lambda (call-form use-lex)
        (let lp ((rs rules))
          (if (null? rs)
              (syntax-violation 'syntax-rules "no matching syntax-rules pattern" call-form)
              (let* ((rule (car rs))
                     (pat (cons '_ (cdar rule)))
                     (tmpl (cadr rule))
                     (m (%match-pat pat call-form lits def-lex use-lex)))
                (if m
                    (%transcribe tmpl m lits 0 (%next-mark) def-lex)
                    (lp (cdr rs)))))))))

  ;; ---- Quasiquote ----

  (define (%eval-qq expr depth lex)
    (cond
      ((pair? expr)
       (let ((a (car expr)))
         (cond
           ((%kw-unbound-or? a 'unquote lex)
            (unless (and (list? expr) (= (length expr) 2))
              (syntax-violation 'unquote "invalid unquote" expr))
            (if (= depth 0)
                (%eval (cadr expr) lex)
                (list (%unwrap-datum a) (%eval-qq (cadr expr) (- depth 1) lex))))
           ((%kw-unbound-or? a 'quasiquote lex)
            (unless (and (list? expr) (= (length expr) 2))
              (syntax-violation 'quasiquote "invalid quasiquote" expr))
            (list (%unwrap-datum a) (%eval-qq (cadr expr) (+ depth 1) lex)))
           ((and (pair? a) (%kw-unbound-or? (car a) 'unquote-splicing lex))
            (unless (and (list? a) (= (length a) 2))
              (syntax-violation 'unquote-splicing "invalid unquote-splicing" a))
            (if (= depth 0)
                (let ((vs (%eval (cadr a) lex)))
                  (unless (list? vs)
                    (assertion-violation 'quasiquote "unquote-splicing expected list" vs))
                  (append vs (%eval-qq (cdr expr) depth lex)))
                (cons (list (%unwrap-datum (car a)) (%eval-qq (cadr a) (- depth 1) lex))
                      (%eval-qq (cdr expr) depth lex))))
           (else
            (cons (%eval-qq (car expr) depth lex)
                  (%eval-qq (cdr expr) depth lex))))))
      ((vector? expr)
       (list->vector (%eval-qq (vector->list expr) depth lex)))
      (else (%unwrap-datum expr))))

  ;; ---- Body Evaluator (supports internal define / define-syntax / begin) ----

  (define (%bind-formals formals args-list who)
    (let lp ((f formals) (a args-list) (acc '()))
      (cond
        ((null? f)
         (unless (null? a)
           (assertion-violation who "too many arguments" args-list))
         (reverse acc))
        ((%id? f)
         (reverse (cons (cons (cons (%id-sym f) (%id-mark f)) (cons 'local (vector a))) acc)))
        ((pair? f)
         (unless (pair? a)
           (assertion-violation who "too few arguments" args-list))
         (lp (cdr f) (cdr a)
             (cons (cons (cons (%id-sym (car f)) (%id-mark (car f))) (cons 'local (vector (car a))))
                   acc)))
        (else (syntax-violation who "invalid formals" formals)))))

  (define (%validate-formals formals)
    (let lp ((f formals) (seen '()))
      (cond
        ((null? f) #t)
        ((%id? f)
         (let ((k (cons (%id-sym f) (%id-mark f))))
           (when (member k seen)
             (syntax-violation 'lambda "duplicate parameter" f))
           #t))
        ((pair? f)
         (unless (%id? (car f))
           (syntax-violation 'lambda "expected identifier parameter" (car f)))
         (let ((k (cons (%id-sym (car f)) (%id-mark (car f)))))
           (when (member k seen)
             (syntax-violation 'lambda "duplicate parameter" (car f)))
           (lp (cdr f) (cons k seen))))
        (else (syntax-violation 'lambda "invalid parameter list" formals)))))

  (define (%eval-body forms lex)
    (when (null? forms)
      (syntax-violation 'eval "empty body"))
    (let lp ((fs forms) (defs '()) (syns '()) (cur-lex lex))
      (if (null? fs)
          (syntax-violation 'eval "body contains no expressions" forms)
          (let ((f (car fs)))
            (cond
              ((and (pair? f) (%kw? (car f) 'begin cur-lex))
               (unless (list? f)
                 (syntax-violation 'begin "malformed begin" f))
               (lp (append (cdr f) (cdr fs)) defs syns cur-lex))
              ((and (pair? f) (%kw? (car f) 'define cur-lex))
               (let* ((rest (cdr f))
                      (d (cond
                           ((and (pair? rest) (%id? (car rest)) (= (length rest) 2))
                            (cons (car rest) (cadr rest)))
                           ((and (pair? rest) (pair? (car rest)) (%id? (caar rest)))
                            (cons (caar rest) (cons 'lambda (cons (cdar rest) (cdr rest)))))
                           (else (syntax-violation 'define "malformed internal define" f)))))
                 (lp (cdr fs) (cons d defs) syns cur-lex)))
              ((and (pair? f) (%kw? (car f) 'define-syntax cur-lex))
               (unless (and (list? f) (= (length f) 3) (%id? (cadr f)))
                 (syntax-violation 'define-syntax "malformed internal define-syntax" f))
               (lp (cdr fs) defs (cons (cons (cadr f) (caddr f)) syns) cur-lex))
              ((and (pair? f) (%id? (car f))
                    (let ((b (%lookup-lex (car f) cur-lex)))
                      (and b (eq? (car b) 'macro))))
               (let* ((tr (cdr (%lookup-lex (car f) cur-lex)))
                      (expanded (tr f cur-lex)))
                 (lp (cons expanded (cdr fs)) defs syns cur-lex)))
              (else
               (if (and (null? defs) (null? syns))
                   (%eval-seq fs cur-lex)
                   (let* ((defs (reverse defs))
                          (syns (reverse syns))
                          (frame-boxes
                            (map (lambda (d)
                                   (cons (cons (%id-sym (car d)) (%id-mark (car d)))
                                         (cons 'local (vector '*uninit*))))
                                 defs))
                          (syn-slots
                            (map (lambda (s)
                                   (cons (cons (%id-sym (car s)) (%id-mark (car s)))
                                         (cons 'macro #f)))
                                 syns))
                          (body-lex (%extend-lex (append syn-slots frame-boxes) cur-lex)))
                     (for-each (lambda (slot s)
                                 (set-cdr! (cdr slot) (%compile-syntax-rules (cdr s) body-lex)))
                               syn-slots syns)
                     (for-each (lambda (box d)
                                 (vector-set! (cddr box) 0 (%eval (cdr d) body-lex)))
                               frame-boxes defs)
                     (%eval-seq fs body-lex)))))))))

  (define (%eval-seq forms lex)
    (let lp ((fs forms))
      (if (null? (cdr fs))
          (%eval (car fs) lex)
          (begin
            (%eval (car fs) lex)
            (lp (cdr fs))))))

  ;; ---- Main Expression Evaluator ----

  (define (%eval-cond expr args lex)
    (when (null? args)
      (syntax-violation 'cond "cond requires at least one clause" expr))
    (let lp ((clauses args))
      (if (null? clauses)
          (if #f #f)
          (let ((cl (car clauses)))
            (unless (and (list? cl) (pair? cl))
              (syntax-violation 'cond "malformed cond clause" cl))
            (cond
              ((%kw? (car cl) 'else lex)
               (unless (null? (cdr clauses))
                 (syntax-violation 'cond "else must be last clause" cl))
               (when (null? (cdr cl))
                 (syntax-violation 'cond "else requires body" cl))
               (%eval-seq (cdr cl) lex))
              ((and (= (length cl) 3) (%kw? (cadr cl) '=> lex))
               (let ((v (%eval (car cl) lex)))
                 (if v
                     ((%eval (caddr cl) lex) v)
                     (lp (cdr clauses)))))
              ((null? (cdr cl))
               (let ((v (%eval (car cl) lex)))
                 (or v (lp (cdr clauses)))))
              (else
               (if (%eval (car cl) lex)
                   (%eval-seq (cdr cl) lex)
                   (lp (cdr clauses)))))))))

  (define (%eval-case expr args lex)
    (when (< (length args) 2)
      (syntax-violation 'case "case requires key and clauses" expr))
    (let ((key (%eval (car args) lex)))
      (let lp ((clauses (cdr args)))
        (if (null? clauses)
            (if #f #f)
            (let ((cl (car clauses)))
              (unless (and (list? cl) (>= (length cl) 2))
                (syntax-violation 'case "malformed case clause" cl))
              (cond
                ((%kw? (car cl) 'else lex)
                 (unless (null? (cdr clauses))
                   (syntax-violation 'case "else must be last clause" cl))
                 (%eval-seq (cdr cl) lex))
                ((list? (car cl))
                 (if (memv key (%unwrap-datum (car cl)))
                     (%eval-seq (cdr cl) lex)
                     (lp (cdr clauses))))
                (else (syntax-violation 'case "invalid case datum list" cl))))))))

  (define (%eval-let expr args lex)
    (when (< (length args) 2)
      (syntax-violation 'let "malformed let" expr))
    (if (%id? (car args))
        (begin
          (when (< (length args) 3)
            (syntax-violation 'let "malformed named let" expr))
          (let* ((name (car args))
                 (bindings (cadr args))
                 (body (cddr args)))
            (unless (list? bindings)
              (syntax-violation 'let "malformed bindings" bindings))
            (let* ((vars (map (lambda (b)
                                (unless (and (list? b) (= (length b) 2) (%id? (car b)))
                                  (syntax-violation 'let "malformed binding" b))
                                (car b))
                              bindings))
                   (vals (map (lambda (b) (%eval (cadr b) lex)) bindings))
                   (proc-box (vector '*uninit*))
                   (proc-lex (%extend-lex
                               (list (cons (cons (%id-sym name) (%id-mark name))
                                           (cons 'local proc-box)))
                               lex))
                   (proc (lambda cargs
                           (%eval-body body
                                       (%extend-lex (%bind-formals vars cargs 'let) proc-lex)))))
              (vector-set! proc-box 0 proc)
              (apply proc vals))))
        (let* ((bindings (car args))
               (body (cdr args)))
          (unless (list? bindings)
            (syntax-violation 'let "malformed bindings" bindings))
          (let ((vars (map (lambda (b)
                             (unless (and (list? b) (= (length b) 2) (%id? (car b)))
                               (syntax-violation 'let "malformed binding" b))
                             (car b))
                           bindings))
                (vals (map (lambda (b) (%eval (cadr b) lex)) bindings)))
            (%validate-formals vars)
            (%eval-body body (%extend-lex (%bind-formals vars vals 'let) lex))))))

  (define (%eval-let* expr args lex)
    (when (< (length args) 2)
      (syntax-violation 'let* "malformed let*" expr))
    (let ((bindings (car args))
          (body (cdr args)))
      (unless (list? bindings)
        (syntax-violation 'let* "malformed bindings" bindings))
      (let lp ((bs bindings) (cur-lex lex))
        (if (null? bs)
            (%eval-body body cur-lex)
            (let ((b (car bs)))
              (unless (and (list? b) (= (length b) 2) (%id? (car b)))
                (syntax-violation 'let* "malformed binding" b))
              (let ((v (%eval (cadr b) cur-lex)))
                (lp (cdr bs)
                    (%extend-lex
                      (list (cons (cons (%id-sym (car b)) (%id-mark (car b)))
                                  (cons 'local (vector v))))
                      cur-lex))))))))

  (define (%eval-letrec expr args lex)
    (when (< (length args) 2)
      (syntax-violation 'letrec "malformed letrec" expr))
    (let ((bindings (car args))
          (body (cdr args)))
      (unless (list? bindings)
        (syntax-violation 'letrec "malformed bindings" bindings))
      (let* ((vars (map (lambda (b)
                          (unless (and (list? b) (= (length b) 2) (%id? (car b)))
                            (syntax-violation 'letrec "malformed binding" b))
                          (car b))
                        bindings))
             (_ (%validate-formals vars))
             (slots (map (lambda (v)
                           (cons (cons (%id-sym v) (%id-mark v))
                                 (cons 'local (vector '*uninit*))))
                         vars))
             (nlex (%extend-lex slots lex)))
        (for-each (lambda (slot b)
                    (vector-set! (cddr slot) 0 (%eval (cadr b) nlex)))
                  slots bindings)
        (%eval-body body nlex))))

  (define (%eval-let-values expr args lex)
    (when (< (length args) 2)
      (syntax-violation 'let-values "malformed let-values" expr))
    (let ((bindings (car args))
          (body (cdr args)))
      (unless (list? bindings)
        (syntax-violation 'let-values "malformed bindings" bindings))
      (let ((all-frames
              (apply append
                (map (lambda (b)
                       (unless (and (list? b) (= (length b) 2))
                         (syntax-violation 'let-values "malformed binding" b))
                       (%validate-formals (car b))
                       (call-with-values
                         (lambda () (%eval (cadr b) lex))
                         (lambda vals (%bind-formals (car b) vals 'let-values))))
                     bindings))))
        (%eval-body body (%extend-lex all-frames lex)))))

  (define (%eval-let*-values expr args lex)
    (when (< (length args) 2)
      (syntax-violation 'let*-values "malformed let*-values" expr))
    (let ((bindings (car args))
          (body (cdr args)))
      (unless (list? bindings)
        (syntax-violation 'let*-values "malformed bindings" bindings))
      (let lp ((bs bindings) (cur-lex lex))
        (if (null? bs)
            (%eval-body body cur-lex)
            (let ((b (car bs)))
              (unless (and (list? b) (= (length b) 2))
                (syntax-violation 'let*-values "malformed binding" b))
              (%validate-formals (car b))
              (call-with-values
                (lambda () (%eval (cadr b) cur-lex))
                (lambda vals
                  (lp (cdr bs)
                      (%extend-lex (%bind-formals (car b) vals 'let*-values) cur-lex)))))))))

  (define (%eval-do expr args lex)
    (when (< (length args) 2)
      (syntax-violation 'do "malformed do" expr))
    (let* ((specs (car args))
           (stop (cadr args))
           (cmds (cddr args)))
      (unless (and (list? specs) (list? stop) (pair? stop))
        (syntax-violation 'do "malformed do header" expr))
      (let* ((vars (map (lambda (s)
                          (unless (and (list? s) (or (= (length s) 2) (= (length s) 3)) (%id? (car s)))
                            (syntax-violation 'do "malformed do variable spec" s))
                          (car s))
                        specs))
             (inits (map (lambda (s) (%eval (cadr s) lex)) specs)))
        (%validate-formals vars)
        (let lp ((vals inits))
          (let ((nlex (%extend-lex (%bind-formals vars vals 'do) lex)))
            (if (%eval (car stop) nlex)
                (if (null? (cdr stop)) (if #f #f) (%eval-seq (cdr stop) nlex))
                (begin
                  (for-each (lambda (c) (%eval c nlex)) cmds)
                  (lp (map (lambda (s v)
                             (if (= (length s) 3) (%eval (caddr s) nlex) v))
                           specs vals)))))))))

  (define (%eval-case-lambda args lex)
    (for-each (lambda (cl)
                (unless (and (list? cl) (>= (length cl) 2))
                  (syntax-violation 'case-lambda "malformed clause" cl))
                (%validate-formals (car cl)))
              args)
    (let ((arity-ok? (lambda (f len)
                       (let lp ((f f) (n 0))
                         (cond
                           ((null? f) (= len n))
                           ((pair? f) (lp (cdr f) (+ n 1)))
                           (else (>= len n)))))))
      (lambda cargs
        (let ((n (length cargs)))
          (let lp ((cs args))
            (if (null? cs)
                (assertion-violation 'case-lambda "no matching arity" cargs)
                (let ((cl (car cs)))
                  (if (arity-ok? (car cl) n)
                      (%eval-body (cdr cl)
                                  (%extend-lex (%bind-formals (car cl) cargs 'case-lambda) lex))
                      (lp (cdr cs))))))))))

  (define (%eval-guard expr args lex)
    (when (< (length args) 2)
      (syntax-violation 'guard "malformed guard" expr))
    (let ((spec (car args))
          (body (cdr args)))
      (unless (and (list? spec) (pair? spec) (%id? (car spec)))
        (syntax-violation 'guard "malformed guard spec" spec))
      (let ((var (car spec))
            (clauses (cdr spec)))
        (call/cc
          (lambda (guard-k)
            (with-exception-handler
              (lambda (exn)
                (let ((nlex (%extend-lex
                              (list (cons (cons (%id-sym var) (%id-mark var))
                                          (cons 'local (vector exn))))
                              lex)))
                  (let lp ((cs clauses))
                    (cond
                      ((null? cs) (raise-continuable exn))
                      ((not (and (list? (car cs)) (pair? (car cs))))
                       (syntax-violation 'guard "malformed guard clause" (car cs)))
                      ((%kw? (caar cs) 'else nlex)
                       (let ((res (lambda () (%eval-seq (cdar cs) nlex))))
                         (guard-k (res))))
                      ((and (= (length (car cs)) 3) (%kw? (cadar cs) '=> nlex))
                       (let ((v (%eval (caar cs) nlex)))
                         (if v
                             (let ((f (%eval (caddar cs) nlex)))
                               (guard-k (f v)))
                             (lp (cdr cs)))))
                      ((null? (cdar cs))
                       (let ((v (%eval (caar cs) nlex)))
                         (if v (guard-k v) (lp (cdr cs)))))
                      (else
                       (if (%eval (caar cs) nlex)
                           (let ((res (%eval-seq (cdar cs) nlex)))
                             (guard-k res))
                           (lp (cdr cs))))))))
              (lambda () (%eval-body body lex))))))))

  (define (%eval-let-syntax expr args lex)
    (when (< (length args) 2)
      (syntax-violation 'let-syntax "malformed let-syntax" expr))
    (unless (list? (car args))
      (syntax-violation 'let-syntax "malformed bindings" (car args)))
    (let ((frame (map (lambda (b)
                        (unless (and (list? b) (= (length b) 2) (%id? (car b)))
                          (syntax-violation 'let-syntax "malformed binding" b))
                        (cons (cons (%id-sym (car b)) (%id-mark (car b)))
                              (cons 'macro (%compile-syntax-rules (cadr b) lex))))
                      (car args))))
      (%eval-body (cdr args) (%extend-lex frame lex))))

  (define (%eval-letrec-syntax expr args lex)
    (when (< (length args) 2)
      (syntax-violation 'letrec-syntax "malformed letrec-syntax" expr))
    (unless (list? (car args))
      (syntax-violation 'letrec-syntax "malformed bindings" (car args)))
    (let* ((slots (map (lambda (b)
                         (unless (and (list? b) (= (length b) 2) (%id? (car b)))
                           (syntax-violation 'letrec-syntax "malformed binding" b))
                         (cons (cons (%id-sym (car b)) (%id-mark (car b)))
                               (cons 'macro #f)))
                       (car args)))
           (nlex (%extend-lex slots lex)))
      (for-each (lambda (slot b)
                  (set-cdr! (cdr slot) (%compile-syntax-rules (cadr b) nlex)))
                slots (car args))
      (%eval-body (cdr args) nlex)))

  (define (%eval-file-options args)
    (let ((nc? #f) (nf? #f) (nt? #f))
      (for-each (lambda (a)
                  (unless (%id? a)
                    (syntax-violation 'file-options "invalid file-option" a))
                  (case (%id-sym a)
                    ((no-create) (set! nc? #t))
                    ((no-fail) (set! nf? #t))
                    ((no-truncate) (set! nt? #t))
                    (else (syntax-violation 'file-options "invalid file-option" a))))
                args)
      (cond
        ((and nc? nf? nt?) (file-options no-create no-fail no-truncate))
        ((and nc? nf?) (file-options no-create no-fail))
        ((and nc? nt?) (file-options no-create no-truncate))
        ((and nf? nt?) (file-options no-fail no-truncate))
        (nc? (file-options no-create))
        (nf? (file-options no-fail))
        (nt? (file-options no-truncate))
        (else (file-options)))))

  (define (%eval-quote expr args _lex)
    (unless (= (length args) 1)
      (syntax-violation 'quote "expected 1 operand" expr))
    (%unwrap-datum (car args)))

  (define (%eval-lambda expr args lex)
    (when (< (length args) 2)
      (syntax-violation 'lambda "missing body" expr))
    (let ((formals (car args))
          (body (cdr args)))
      (%validate-formals formals)
      (lambda call-args
        (%eval-body body (%extend-lex (%bind-formals formals call-args 'lambda) lex)))))

  (define (%eval-if expr args lex)
    (unless (or (= (length args) 2) (= (length args) 3))
      (syntax-violation 'if "expected 2 or 3 operands" expr))
    (if (%eval (car args) lex)
        (%eval (cadr args) lex)
        (if (= (length args) 3)
            (%eval (caddr args) lex)
            (if #f #f))))

  (define (%eval-set! expr args lex)
    (unless (and (= (length args) 2) (%id? (car args)))
      (syntax-violation 'set! "malformed set!" expr))
    (let ((vb (%lookup-lex (car args) lex)))
      (unless (and vb (eq? (car vb) 'local))
        (syntax-violation 'set! "cannot mutate unbound or immutable binding" expr (car args)))
      (vector-set! (cdr vb) 0 (%eval (cadr args) lex))))

  (define (%eval-begin expr args lex)
    (when (null? args)
      (syntax-violation 'begin "empty begin expression" expr))
    (%eval-seq args lex))

  (define (%eval-and _expr args lex)
    (if (null? args)
        #t
        (let lp ((xs args))
          (if (null? (cdr xs))
              (%eval (car xs) lex)
              (and (%eval (car xs) lex) (lp (cdr xs)))))))

  (define (%eval-or _expr args lex)
    (if (null? args)
        #f
        (let lp ((xs args))
          (if (null? (cdr xs))
              (%eval (car xs) lex)
              (or (%eval (car xs) lex) (lp (cdr xs)))))))

  (define (%eval-qq-form expr args lex)
    (unless (= (length args) 1)
      (syntax-violation 'quasiquote "expected 1 operand" expr))
    (%eval-qq (car args) 0 lex))

  (define (%eval-when expr args lex)
    (when (< (length args) 2)
      (syntax-violation 'when "malformed when" expr))
    (when (%eval (car args) lex)
      (%eval-seq (cdr args) lex)))

  (define (%eval-unless expr args lex)
    (when (< (length args) 2)
      (syntax-violation 'unless "malformed unless" expr))
    (unless (%eval (car args) lex)
      (%eval-seq (cdr args) lex)))

  (define (%eval-case-lambda-form _expr args lex)
    (%eval-case-lambda args lex))

  (define (%eval-assert expr args lex)
    (unless (= (length args) 1)
      (syntax-violation 'assert "expected 1 operand" expr))
    (let ((v (%eval (car args) lex)))
      (if v v (assertion-violation #f "assertion failed" (%unwrap-datum (car args))))))

  (define (%eval-delay expr args lex)
    (unless (= (length args) 1)
      (syntax-violation 'delay "expected 1 operand" expr))
    (let ((e (car args)))
      (%make-promise #f '() (lambda () (%eval e lex)))))

  (define (%eval-endianness expr args _lex)
    (unless (and (= (length args) 1) (%id? (car args)))
      (syntax-violation 'endianness "expected endianness symbol" expr))
    (let ((s (%id-sym (car args))))
      (unless (memq s '(big little))
        (syntax-violation 'endianness "invalid endianness" s))
      s))

  (define (%eval-file-opts-form _expr args _lex)
    (%eval-file-options args))

  (define (%eval-buffer-mode expr args _lex)
    (unless (and (= (length args) 1) (%id? (car args))
                 (memq (%id-sym (car args)) '(none line block)))
      (syntax-violation 'buffer-mode "invalid buffer-mode" expr))
    (%id-sym (car args)))

  (define (%eval-eol-style expr args _lex)
    (unless (and (= (length args) 1) (%id? (car args))
                 (memq (%id-sym (car args)) '(none lf cr crlf nel crnel ls)))
      (syntax-violation 'eol-style "invalid eol-style" expr))
    (%id-sym (car args)))

  (define (%eval-err-mode expr args _lex)
    (unless (and (= (length args) 1) (%id? (car args))
                 (memq (%id-sym (car args)) '(ignore raise replace)))
      (syntax-violation 'error-handling-mode "invalid error-handling-mode" expr))
    (%id-sym (car args)))

  (define (%eval-def-err expr _args _lex)
    (syntax-violation 'eval "definition not allowed in expression context" expr))

  (define (%lookup-syn-handler kw)
    (assq kw
          (list
            (cons 'quote %eval-quote)
            (cons 'lambda %eval-lambda)
            (cons 'if %eval-if)
            (cons 'set! %eval-set!)
            (cons 'begin %eval-begin)
            (cons 'and %eval-and)
            (cons 'or %eval-or)
            (cons 'cond %eval-cond)
            (cons 'case %eval-case)
            (cons 'let %eval-let)
            (cons 'let* %eval-let*)
            (cons 'letrec %eval-letrec)
            (cons 'letrec* %eval-letrec)
            (cons 'let-values %eval-let-values)
            (cons 'let*-values %eval-let*-values)
            (cons 'quasiquote %eval-qq-form)
            (cons 'when %eval-when)
            (cons 'unless %eval-unless)
            (cons 'do %eval-do)
            (cons 'case-lambda %eval-case-lambda-form)
            (cons 'guard %eval-guard)
            (cons 'assert %eval-assert)
            (cons 'delay %eval-delay)
            (cons 'let-syntax %eval-let-syntax)
            (cons 'letrec-syntax %eval-letrec-syntax)
            (cons 'endianness %eval-endianness)
            (cons 'file-options %eval-file-opts-form)
            (cons 'buffer-mode %eval-buffer-mode)
            (cons 'eol-style %eval-eol-style)
            (cons 'error-handling-mode %eval-err-mode)
            (cons 'define %eval-def-err)
            (cons 'define-syntax %eval-def-err)
            (cons 'define-record-type %eval-def-err)
            (cons 'define-condition-type %eval-def-err)
            (cons 'define-enumeration %eval-def-err))))

  (define (%eval expr lex)
    (cond
      ((or (number? expr) (boolean? expr) (char? expr) (string? expr)
           (bytevector? expr))
       expr)
      ((%id? expr)
       (let ((b (%lookup-lex expr lex)))
         (cond
           ((not b)
            (syntax-violation 'eval "unbound identifier" (%unwrap-datum expr)))
           ((eq? (car b) 'val) (cdr b))
           ((eq? (car b) 'local)
            (let ((v (vector-ref (cdr b) 0)))
              (when (eq? v '*uninit*)
                (assertion-violation 'eval "reference to uninitialized variable" (%unwrap-datum expr)))
              v))
           (else
            (syntax-violation 'eval "invalid use of syntactic keyword" (%unwrap-datum expr))))))
      ((not (pair? expr))
       (syntax-violation 'eval "invalid expression" expr))
      ((not (list? expr))
       (syntax-violation 'eval "malformed expression (improper list)" expr))
      (else
       (let ((head (car expr))
             (args (cdr expr)))
         (let ((b (and (%id? head) (%lookup-lex head lex))))
           (cond
             ((and b (eq? (car b) 'macro))
              (%eval ((cdr b) expr lex) lex))
             ((and b (eq? (car b) 'syn))
              (let ((h (%lookup-syn-handler (cdr b))))
                (if h
                    ((cdr h) expr args lex)
                    (syntax-violation 'eval "invalid syntactic form in expression context" expr))))
             (else
              (let ((proc (%eval head lex))
                    (avals (map (lambda (a) (%eval a lex)) args)))
                (unless (procedure? proc)
                  (assertion-violation 'eval "attempt to call non-procedure" proc))
                (apply proc avals)))))))))

  (define (eval expression env)
    (unless (environment? env)
      (assertion-violation 'eval "expected environment" env))
    (%eval expression (cons '() (%env-table env))))
)
