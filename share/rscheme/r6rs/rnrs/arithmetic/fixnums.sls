#!r6rs
(library (rnrs arithmetic fixnums (6))
  (export
    fixnum?
    fixnum-width
    least-fixnum
    greatest-fixnum
    fx=? fx<? fx>? fx<=? fx>=?
    fxzero? fxpositive? fxnegative? fxodd? fxeven?
    fxmax fxmin
    fx+ fx- fx*
    fxdiv fxmod fxdiv-and-mod
    fxdiv0 fxmod0 fxdiv0-and-mod0
    fx+/carry fx-/carry fx*/carry
    fxnot fxand fxior fxxor fxif
    fxbit-count fxlength fxfirst-bit-set fxbit-set? fxcopy-bit
    fxbit-field fxcopy-bit-field
    fxarithmetic-shift fxarithmetic-shift-left fxarithmetic-shift-right
    fxrotate-bit-field fxreverse-bit-field)
  (import
    (rnrs base (6))
    (rnrs control (6))
    (rnrs conditions (6))
    (rnrs exceptions (6))
    (rnrs arithmetic bitwise (6)))

  (define %fx-width 63)
  (define %fx-min -4611686018427387904)
  (define %fx-max 4611686018427387903)
  (define %fx-mod 9223372036854775808)

  (define (fixnum? x)
    (and (integer? x) (exact? x) (>= x %fx-min) (<= x %fx-max)))

  (define (fixnum-width) %fx-width)
  (define (least-fixnum) %fx-min)
  (define (greatest-fixnum) %fx-max)

  (define (%ensure-fx who x)
    (if (fixnum? x)
        x
        (assertion-violation who "expected fixnum" x)))

  (define (%ensure-all-fx who xs)
    (let loop ((cur xs))
      (if (null? cur)
          xs
          (begin
            (%ensure-fx who (car cur))
            (loop (cdr cur))))))

  (define (%raise-overflow who irs)
    (raise
      (condition
        (make-implementation-restriction-violation)
        (make-who-condition who)
        (make-message-condition "fixnum overflow")
        (make-irritants-condition irs))))

  (define (%check-fx-result who v irs)
    (if (and (>= v %fx-min) (<= v %fx-max))
        v
        (%raise-overflow who irs)))

  (define (%make-fx-cmp cmp who)
    (lambda (a b . rest)
      (%ensure-fx who a)
      (%ensure-fx who b)
      (%ensure-all-fx who rest)
      (let loop ((prev a) (cur b) (xs rest))
        (if (cmp prev cur)
            (if (null? xs)
                #t
                (loop cur (car xs) (cdr xs)))
            #f))))

  (define fx=? (%make-fx-cmp = "fx=?"))
  (define fx<? (%make-fx-cmp < "fx<?"))
  (define fx>? (%make-fx-cmp > "fx>?"))
  (define fx<=? (%make-fx-cmp <= "fx<=?"))
  (define fx>=? (%make-fx-cmp >= "fx>=?"))

  (define (fxzero? fx) (%ensure-fx "fxzero?" fx) (= fx 0))
  (define (fxpositive? fx) (%ensure-fx "fxpositive?" fx) (> fx 0))
  (define (fxnegative? fx) (%ensure-fx "fxnegative?" fx) (< fx 0))
  (define (fxodd? fx) (%ensure-fx "fxodd?" fx) (odd? fx))
  (define (fxeven? fx) (%ensure-fx "fxeven?" fx) (even? fx))

  (define (fxmax fx1 . rest)
    (%ensure-fx "fxmax" fx1)
    (%ensure-all-fx "fxmax" rest)
    (let loop ((m fx1) (xs rest))
      (if (null? xs)
          m
          (let ((x (car xs)))
            (loop (if (> x m) x m) (cdr xs))))))

  (define (fxmin fx1 . rest)
    (%ensure-fx "fxmin" fx1)
    (%ensure-all-fx "fxmin" rest)
    (let loop ((m fx1) (xs rest))
      (if (null? xs)
          m
          (let ((x (car xs)))
            (loop (if (< x m) x m) (cdr xs))))))

  (define (fx+ fx1 fx2)
    (%ensure-fx "fx+" fx1)
    (%ensure-fx "fx+" fx2)
    (%check-fx-result "fx+" (+ fx1 fx2) (list fx1 fx2)))

  (define fx-
    (case-lambda
      ((fx1)
       (%ensure-fx "fx-" fx1)
       (%check-fx-result "fx-" (- fx1) (list fx1)))
      ((fx1 fx2)
       (%ensure-fx "fx-" fx1)
       (%ensure-fx "fx-" fx2)
       (%check-fx-result "fx-" (- fx1 fx2) (list fx1 fx2)))))

  (define (fx* fx1 fx2)
    (%ensure-fx "fx*" fx1)
    (%ensure-fx "fx*" fx2)
    (%check-fx-result "fx*" (* fx1 fx2) (list fx1 fx2)))

  (define (%exact-div-mod who x y)
    (if (= y 0)
        (assertion-violation who "division by zero" x y)
        (div-and-mod x y)))

  (define (%exact-div0-mod0 who x y)
    (if (= y 0)
        (assertion-violation who "division by zero" x y)
        (div0-and-mod0 x y)))

  (define (fxdiv-and-mod fx1 fx2)
    (%ensure-fx "fxdiv-and-mod" fx1)
    (%ensure-fx "fxdiv-and-mod" fx2)
    (call-with-values
      (lambda () (%exact-div-mod "fxdiv-and-mod" fx1 fx2))
      (lambda (q r)
        (values (%check-fx-result "fxdiv-and-mod" q (list fx1 fx2))
                (%check-fx-result "fxdiv-and-mod" r (list fx1 fx2))))))

  (define (fxdiv fx1 fx2)
    (%ensure-fx "fxdiv" fx1)
    (%ensure-fx "fxdiv" fx2)
    (call-with-values
      (lambda () (%exact-div-mod "fxdiv" fx1 fx2))
      (lambda (q r)
        (%check-fx-result "fxdiv" q (list fx1 fx2)))))

  (define (fxmod fx1 fx2)
    (%ensure-fx "fxmod" fx1)
    (%ensure-fx "fxmod" fx2)
    (call-with-values
      (lambda () (%exact-div-mod "fxmod" fx1 fx2))
      (lambda (q r)
        (%check-fx-result "fxmod" r (list fx1 fx2)))))

  (define (fxdiv0-and-mod0 fx1 fx2)
    (%ensure-fx "fxdiv0-and-mod0" fx1)
    (%ensure-fx "fxdiv0-and-mod0" fx2)
    (call-with-values
      (lambda () (%exact-div0-mod0 "fxdiv0-and-mod0" fx1 fx2))
      (lambda (q r)
        (values (%check-fx-result "fxdiv0-and-mod0" q (list fx1 fx2))
                (%check-fx-result "fxdiv0-and-mod0" r (list fx1 fx2))))))

  (define (fxdiv0 fx1 fx2)
    (%ensure-fx "fxdiv0" fx1)
    (%ensure-fx "fxdiv0" fx2)
    (call-with-values
      (lambda () (%exact-div0-mod0 "fxdiv0" fx1 fx2))
      (lambda (q r)
        (%check-fx-result "fxdiv0" q (list fx1 fx2)))))

  (define (fxmod0 fx1 fx2)
    (%ensure-fx "fxmod0" fx1)
    (%ensure-fx "fxmod0" fx2)
    (call-with-values
      (lambda () (%exact-div0-mod0 "fxmod0" fx1 fx2))
      (lambda (q r)
        (%check-fx-result "fxmod0" r (list fx1 fx2)))))

  (define (fx+/carry fx1 fx2 fx3)
    (%ensure-fx "fx+/carry" fx1)
    (%ensure-fx "fx+/carry" fx2)
    (%ensure-fx "fx+/carry" fx3)
    (call-with-values
      (lambda () (%exact-div0-mod0 "fx+/carry" (+ fx1 fx2 fx3) %fx-mod))
      (lambda (s1 s0)
        (values s0 s1))))

  (define (fx-/carry fx1 fx2 fx3)
    (%ensure-fx "fx-/carry" fx1)
    (%ensure-fx "fx-/carry" fx2)
    (%ensure-fx "fx-/carry" fx3)
    (call-with-values
      (lambda () (%exact-div0-mod0 "fx-/carry" (- fx1 fx2 fx3) %fx-mod))
      (lambda (d1 d0)
        (values d0 d1))))

  (define (fx*/carry fx1 fx2 fx3)
    (%ensure-fx "fx*/carry" fx1)
    (%ensure-fx "fx*/carry" fx2)
    (%ensure-fx "fx*/carry" fx3)
    (call-with-values
      (lambda () (%exact-div0-mod0 "fx*/carry" (+ (* fx1 fx2) fx3) %fx-mod))
      (lambda (p1 p0)
        (values p0 p1))))

  ;; Fixnum bitwise operations
  (define (fxnot fx)
    (%ensure-fx "fxnot" fx)
    (bitwise-not fx))

  (define (fxand . xs)
    (%ensure-all-fx "fxand" xs)
    (apply bitwise-and xs))

  (define (fxior . xs)
    (%ensure-all-fx "fxior" xs)
    (apply bitwise-ior xs))

  (define (fxxor . xs)
    (%ensure-all-fx "fxxor" xs)
    (apply bitwise-xor xs))

  (define (fxif fx1 fx2 fx3)
    (%ensure-fx "fxif" fx1)
    (%ensure-fx "fxif" fx2)
    (%ensure-fx "fxif" fx3)
    (bitwise-if fx1 fx2 fx3))

  (define (fxbit-count fx)
    (%ensure-fx "fxbit-count" fx)
    (bitwise-bit-count fx))

  (define (fxlength fx)
    (%ensure-fx "fxlength" fx)
    (bitwise-length fx))

  (define (fxfirst-bit-set fx)
    (%ensure-fx "fxfirst-bit-set" fx)
    (bitwise-first-bit-set fx))

  (define (fxbit-set? fx1 fx2)
    (%ensure-fx "fxbit-set?" fx1)
    (%ensure-fx "fxbit-set?" fx2)
    (if (< fx2 0)
        (assertion-violation "fxbit-set?" "bit index must be non-negative" fx2)
        (bitwise-bit-set? fx1 fx2)))

  (define (fxcopy-bit fx1 fx2 fx3)
    (%ensure-fx "fxcopy-bit" fx1)
    (%ensure-fx "fxcopy-bit" fx2)
    (%ensure-fx "fxcopy-bit" fx3)
    (cond
      ((or (< fx2 0) (>= fx2 %fx-width))
       (assertion-violation "fxcopy-bit" "bit index out of range" fx2))
      ((not (or (= fx3 0) (= fx3 1)))
       (assertion-violation "fxcopy-bit" "bit must be 0 or 1" fx3))
      (else
       (%check-fx-result "fxcopy-bit" (bitwise-copy-bit fx1 fx2 fx3) (list fx1 fx2 fx3)))))

  (define (fxbit-field fx1 start end)
    (%ensure-fx "fxbit-field" fx1)
    (%ensure-fx "fxbit-field" start)
    (%ensure-fx "fxbit-field" end)
    (if (or (< start 0) (< end start) (>= end %fx-width))
        (assertion-violation "fxbit-field" "invalid bit field range" start end)
        (bitwise-bit-field fx1 start end)))

  (define (fxcopy-bit-field to start end from)
    (%ensure-fx "fxcopy-bit-field" to)
    (%ensure-fx "fxcopy-bit-field" start)
    (%ensure-fx "fxcopy-bit-field" end)
    (%ensure-fx "fxcopy-bit-field" from)
    (if (or (< start 0) (< end start) (>= end %fx-width))
        (assertion-violation "fxcopy-bit-field" "invalid bit field range" start end)
        (%check-fx-result "fxcopy-bit-field"
          (bitwise-copy-bit-field to start end from)
          (list to start end from))))

  (define (fxarithmetic-shift fx1 fx2)
    (%ensure-fx "fxarithmetic-shift" fx1)
    (%ensure-fx "fxarithmetic-shift" fx2)
    (if (>= (abs fx2) %fx-width)
        (assertion-violation "fxarithmetic-shift" "shift count out of range" fx2)
        (%check-fx-result "fxarithmetic-shift"
          (bitwise-arithmetic-shift fx1 fx2)
          (list fx1 fx2))))

  (define (fxarithmetic-shift-left fx1 fx2)
    (%ensure-fx "fxarithmetic-shift-left" fx1)
    (%ensure-fx "fxarithmetic-shift-left" fx2)
    (if (or (< fx2 0) (>= fx2 %fx-width))
        (assertion-violation "fxarithmetic-shift-left" "shift count out of range" fx2)
        (%check-fx-result "fxarithmetic-shift-left"
          (bitwise-arithmetic-shift-left fx1 fx2)
          (list fx1 fx2))))

  (define (fxarithmetic-shift-right fx1 fx2)
    (%ensure-fx "fxarithmetic-shift-right" fx1)
    (%ensure-fx "fxarithmetic-shift-right" fx2)
    (if (or (< fx2 0) (>= fx2 %fx-width))
        (assertion-violation "fxarithmetic-shift-right" "shift count out of range" fx2)
        (bitwise-arithmetic-shift-right fx1 fx2)))

  (define (fxrotate-bit-field fx1 start end count)
    (%ensure-fx "fxrotate-bit-field" fx1)
    (%ensure-fx "fxrotate-bit-field" start)
    (%ensure-fx "fxrotate-bit-field" end)
    (%ensure-fx "fxrotate-bit-field" count)
    (if (or (< start 0) (< end start) (>= end %fx-width) (< count 0) (>= count %fx-width))
        (assertion-violation "fxrotate-bit-field" "invalid bit field or count" start end count)
        (%check-fx-result "fxrotate-bit-field"
          (bitwise-rotate-bit-field fx1 start end count)
          (list fx1 start end count))))

  (define (fxreverse-bit-field fx1 start end)
    (%ensure-fx "fxreverse-bit-field" fx1)
    (%ensure-fx "fxreverse-bit-field" start)
    (%ensure-fx "fxreverse-bit-field" end)
    (if (or (< start 0) (< end start) (>= end %fx-width))
        (assertion-violation "fxreverse-bit-field" "invalid bit field range" start end)
        (%check-fx-result "fxreverse-bit-field"
          (bitwise-reverse-bit-field fx1 start end)
          (list fx1 start end)))))
