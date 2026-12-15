#!r6rs
(library (rnrs (6))
  (export
    ;; (rnrs base (6))
    quote lambda if set! begin cond case and or
    let let* letrec letrec* let-values let*-values
    quasiquote unquote unquote-splicing
    define define-syntax let-syntax letrec-syntax
    else => assert syntax-rules identifier-syntax ... _
    eq? eqv? equal?
    not boolean? boolean=?
    pair? cons car cdr
    caar cadr cdar cddr
    caaar caadr cadar caddr cdaar cdadr cddar cdddr
    caaaar caaadr caadar caaddr cadaar cadadr caddar cadddr
    cdaaar cdaadr cdadar cdaddr cddaar cddadr cdddar cddddr
    null? list? list length append reverse list-tail list-ref
    map for-each
    symbol? symbol=? symbol->string string->symbol
    char? char->integer integer->char
    char=? char<? char>? char<=? char>=?
    string? make-string string string-length string-ref
    string=? string<? string>? string<=? string>=?
    substring string-append string->list list->string
    string-copy string-for-each
    vector? make-vector vector vector-length vector-ref vector-set!
    vector->list list->vector vector-fill!
    vector-map vector-for-each
    number? complex? real? rational? integer?
    real-valued? rational-valued? integer-valued?
    exact? inexact? exact inexact
    = < > <= >=
    zero? positive? negative? odd? even? finite? infinite? nan?
    max min + * - / abs
    div-and-mod div mod div0-and-mod0 div0 mod0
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
    error assertion-violation

    ;; (rnrs unicode (6))
    char-upcase char-downcase char-titlecase char-foldcase
    char-ci=? char-ci<? char-ci>? char-ci<=? char-ci>=?
    char-alphabetic? char-numeric? char-whitespace?
    char-upper-case? char-lower-case? char-title-case?
    char-general-category
    string-upcase string-downcase string-titlecase string-foldcase
    string-ci=? string-ci<? string-ci>? string-ci<=? string-ci>=?
    string-normalize-nfd string-normalize-nfkd
    string-normalize-nfc string-normalize-nfkc

    ;; (rnrs bytevectors (6))
    endianness native-endianness
    bytevector? make-bytevector bytevector-length bytevector=?
    bytevector-fill! bytevector-copy! bytevector-copy
    bytevector-u8-ref bytevector-s8-ref bytevector-u8-set! bytevector-s8-set!
    bytevector->u8-list u8-list->bytevector
    bytevector-uint-ref bytevector-sint-ref bytevector-uint-set! bytevector-sint-set!
    bytevector->uint-list bytevector->sint-list
    uint-list->bytevector sint-list->bytevector
    bytevector-u16-ref bytevector-s16-ref bytevector-u16-native-ref bytevector-s16-native-ref
    bytevector-u16-set! bytevector-s16-set! bytevector-u16-native-set! bytevector-s16-native-set!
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
    string->utf32 utf32->string

    ;; (rnrs lists (6))
    find for-all exists filter partition
    fold-left fold-right
    remp remove remv remq
    memp member memv memq
    assp assoc assv assq
    cons*

    ;; (rnrs sorting (6))
    list-sort vector-sort vector-sort!

    ;; (rnrs control (6))
    when unless do case-lambda

    ;; (rnrs records procedural (6))
    make-record-type-descriptor make-record-constructor-descriptor
    record-constructor record-predicate record-accessor record-mutator
    record-type-descriptor?

    ;; (rnrs records inspection (6))
    record? record-rtd
    record-type-name record-type-parent record-type-uid
    record-type-generative? record-type-sealed? record-type-opaque?
    record-type-field-names record-field-mutable?

    ;; (rnrs records syntactic (6))
    define-record-type fields mutable immutable parent protocol
    sealed opaque nongenerative parent-rtd
    record-type-descriptor record-constructor-descriptor

    ;; (rnrs exceptions (6))
    with-exception-handler guard raise raise-continuable

    ;; (rnrs conditions (6))
    &condition condition? condition simple-conditions
    condition-predicate condition-accessor
    define-condition-type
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
    &undefined make-undefined-violation undefined-violation?

    ;; (rnrs io ports (6)) & (rnrs io simple (6)) & (rnrs files (6))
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
    i/o-encoding-error-char
    file-options buffer-mode buffer-mode?
    latin-1-codec utf-8-codec utf-16-codec
    eol-style native-eol-style
    error-handling-mode
    make-transcoder transcoder-codec transcoder-eol-style transcoder-error-handling-mode
    native-transcoder
    bytevector->string string->bytevector
    eof-object eof-object?
    port? port-transcoder textual-port? binary-port? transcoded-port
    port-has-port-position? port-position
    port-has-set-port-position!? set-port-position!
    close-port call-with-port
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
    make-custom-binary-input/output-port make-custom-textual-input/output-port
    call-with-input-file call-with-output-file
    with-input-from-file with-output-to-file
    open-input-file open-output-file
    close-input-port close-output-port
    read-char peek-char read
    write-char newline display write
    file-exists? delete-file

    ;; (rnrs programs (6))
    command-line exit

    ;; (rnrs arithmetic fixnums (6))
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
    fxrotate-bit-field fxreverse-bit-field

    ;; (rnrs arithmetic flonums (6))
    flonum? real->flonum
    fl=? fl<? fl>? fl<=? fl>=?
    flinteger? flzero? flpositive? flnegative? flodd? fleven?
    flfinite? flinfinite? flnan?
    flmax flmin fl+ fl- fl* fl/ flabs
    fldiv flmod fldiv-and-mod
    fldiv0 flmod0 fldiv0-and-mod0
    flnumerator fldenominator
    flfloor flceiling fltruncate flround
    flexp fllog flsin flcos fltan flasin flacos flatan flsqrt flexpt
    fixnum->flonum
    &no-infinities make-no-infinities-violation no-infinities-violation?
    &no-nans make-no-nans-violation no-nans-violation?

    ;; (rnrs arithmetic bitwise (6))
    bitwise-not bitwise-and bitwise-ior bitwise-xor bitwise-if
    bitwise-bit-count bitwise-length bitwise-first-bit-set bitwise-bit-set?
    bitwise-copy-bit bitwise-bit-field bitwise-copy-bit-field
    bitwise-arithmetic-shift bitwise-arithmetic-shift-left bitwise-arithmetic-shift-right
    bitwise-rotate-bit-field bitwise-reverse-bit-field

    ;; (rnrs syntax-case (6))
    make-variable-transformer identifier? bound-identifier=? free-identifier=?
    syntax-case syntax quasisyntax unsyntax unsyntax-splicing with-syntax
    datum->syntax syntax->datum generate-temporaries syntax-violation

    ;; (rnrs hashtables (6))
    make-eq-hashtable make-eqv-hashtable make-hashtable
    hashtable? hashtable-size hashtable-ref hashtable-set! hashtable-delete!
    hashtable-contains? hashtable-update! hashtable-copy hashtable-clear!
    hashtable-keys hashtable-entries
    hashtable-equivalence-function hashtable-hash-function hashtable-mutable?
    equal-hash string-hash string-ci-hash symbol-hash

    ;; (rnrs enums (6))
    make-enumeration enum-set-universe enum-set-indexer enum-set-constructor
    enum-set->list enum-set-member? enum-set-subset? enum-set=?
    enum-set-union enum-set-intersection enum-set-difference
    enum-set-complement enum-set-projection
    define-enumeration)

  (import
    (for (rnrs base (6)) run expand)
    (for (rnrs unicode (6)) run expand)
    (for (rnrs bytevectors (6)) run expand)
    (for (rnrs lists (6)) run expand)
    (for (rnrs sorting (6)) run expand)
    (for (rnrs control (6)) run expand)
    (for (rnrs records procedural (6)) run expand)
    (for (rnrs records inspection (6)) run expand)
    (for (rnrs records syntactic (6)) run expand)
    (only (rnrs exceptions (6)) guard)
    (for (except (rnrs exceptions (6)) guard) run expand)
    (for (rnrs conditions (6)) run expand)
    (only (rnrs io ports (6))
          eof-object? input-port? output-port?
          current-input-port current-output-port current-error-port)
    (for (except (rnrs io ports (6))
                 eof-object? input-port? output-port?
                 current-input-port current-output-port current-error-port)
         run expand)
    (for (only (rnrs io simple (6))
               call-with-input-file call-with-output-file
               with-input-from-file with-output-to-file
               open-input-file open-output-file
               close-input-port close-output-port
               read-char peek-char read
               write-char newline display write)
         run expand)
    (for (only (rnrs files (6)) file-exists? delete-file) run expand)
    (for (rnrs programs (6)) run expand)
    (for (rnrs arithmetic fixnums (6)) run expand)
    (for (rnrs arithmetic flonums (6)) run expand)
    (for (rnrs arithmetic bitwise (6)) run expand)
    (for (rnrs syntax-case (6)) run expand)
    (for (rnrs hashtables (6)) run expand)
    (for (rnrs enums (6)) run expand))
)
