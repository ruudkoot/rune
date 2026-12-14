(define-library (scheme r5rs)
  (export
    - ... * / + < <= = => > >= _
    abs acos and angle append apply asin assoc assq assv atan
    begin boolean?
    caaaar caaadr caadar caaddr cadaar cadadr caddar cadddr
    cdaaar cdaadr cdadar cdaddr cddaar cddadr cdddar cddddr
    caaar caadr cadar caddr cdaar cdadr cddar cdddr
    caar cadr cdar cddr
    call-with-current-continuation call-with-input-file
    call-with-output-file call-with-values
    car case cdr ceiling
    char->integer char-alphabetic? char-ci<? char-ci<=? char-ci=?
    char-ci>? char-ci>=? char-downcase char-lower-case?
    char-numeric? char-ready? char-upcase char-upper-case?
    char-whitespace? char? char<? char<=? char=? char>? char>=?
    close-input-port close-output-port complex? cond cons cos
    current-input-port current-output-port
    define define-syntax delay denominator display do dynamic-wind
    else eof-object? eq? equal? eqv? eval even?
    exact->inexact exact? exp expt
    floor for-each force
    gcd
    if imag-part inexact->exact inexact? input-port?
    integer->char integer? interaction-environment
    lambda lcm length let let-syntax let* letrec letrec-syntax
    list list->string list->vector list-ref list-tail list?
    load log
    magnitude make-polar make-rectangular make-string make-vector
    map max member memq memv min modulo
    negative? newline not null-environment null?
    number->string number? numerator
    odd? open-input-file open-output-file or output-port?
    pair? peek-char positive? procedure?
    quasiquote quote quotient
    rational? rationalize read read-char real-part real?
    remainder reverse round
    scheme-report-environment set-car! set-cdr! set! sin sqrt
    string string->list string->number string->symbol
    string-append string-ci<? string-ci<=? string-ci=?
    string-ci>? string-ci>=? string-copy string-fill!
    string-length string-ref string-set! string?
    string<? string<=? string=? string>? string>=? substring
    symbol->string symbol? syntax-rules
    tan truncate
    unquote unquote-splicing
    values vector vector->list vector-fill! vector-length
    vector-ref vector-set! vector?
    with-input-from-file with-output-to-file write write-char
    zero?)
  (import
    (prefix (only (scheme base) error) base:)
    (only (scheme base)
          - ... * / + < <= = => > >= _
          abs and append apply assoc assq assv
          begin boolean?
          caar cadr cdar cddr
          call-with-current-continuation call-with-values
          car case cdr ceiling
          char->integer char-ready? char? char<? char<=? char=? char>? char>=?
          close-input-port close-output-port complex? cond cons
          current-input-port current-output-port
          define define-syntax denominator do dynamic-wind
          else eof-object? eq? equal? eqv? even?
          exact exact? expt
          floor for-each
          gcd
          if inexact inexact? input-port? integer->char integer?
          lambda lcm length let let-syntax let* letrec letrec-syntax
          list list->string list->vector list-ref list-tail list?
          make-string make-vector map max member memq memv min modulo
          negative? newline not null? number->string number? numerator
          odd? or output-port?
          pair? peek-char positive? procedure?
          quasiquote quote quotient
          rational? rationalize read-char real? remainder reverse round
          set-car! set-cdr! set!
          string string->list string->number string->symbol
          string-append string-copy string-fill! string-length
          string-ref string-set! string?
          string<? string<=? string=? string>? string>=? substring
          symbol->string symbol? syntax-rules
          truncate
          unquote unquote-splicing
          values vector vector->list vector-fill! vector-length
          vector-ref vector-set! vector?
          write-char zero?)
    (scheme cxr)
    (only (scheme char)
          char-alphabetic? char-ci<? char-ci<=? char-ci=?
          char-ci>? char-ci>=? char-downcase char-lower-case?
          char-numeric? char-upcase char-upper-case? char-whitespace?
          string-ci<? string-ci<=? string-ci=? string-ci>? string-ci>=?)
    (scheme complex)
    (only (scheme inexact)
          acos asin atan cos exp log sin sqrt tan)
    (only (scheme eval) eval)
    (only (scheme file)
          call-with-input-file call-with-output-file
          open-input-file open-output-file
          with-input-from-file with-output-to-file)
    (only (scheme lazy) delay force)
    (only (scheme load) load)
    (only (scheme read) read)
    (only (scheme repl) interaction-environment)
    (only (scheme write) display write))
  (cond-expand
    ((library (rscheme r5rs-env))
     (import (rscheme r5rs-env)))
    (else
     (begin
       (define (null-environment version)
         (if (not (and (integer? version) (exact? version) (= version 5)))
             (base:error "null-environment: expected version 5" version))
         (base:error "null-environment: requires (rscheme r5rs-env) runtime support" version))
       (define (scheme-report-environment version)
         (if (not (and (integer? version) (exact? version) (= version 5)))
             (base:error "scheme-report-environment: expected version 5" version))
         (base:error "scheme-report-environment: requires (rscheme r5rs-env) runtime support" version)))))
  (begin
    (define exact->inexact inexact)
    (define inexact->exact exact)))
