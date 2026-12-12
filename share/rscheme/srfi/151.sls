#!r6rs
(library (srfi 151)
  (export
    bitwise-not bitwise-and bitwise-ior bitwise-xor bitwise-eqv
    bitwise-nand bitwise-nor
    bitwise-andc1 bitwise-andc2 bitwise-orc1 bitwise-orc2
    arithmetic-shift bit-count integer-length bitwise-if
    bit-set? copy-bit bit-swap any-bit-set? every-bit-set? first-set-bit
    bit-field bit-field-any? bit-field-every?
    bit-field-clear bit-field-set
    bit-field-replace bit-field-replace-same
    bit-field-rotate bit-field-reverse
    bits->list list->bits bits->vector vector->bits bits
    bitwise-fold bitwise-for-each bitwise-unfold make-bitwise-generator)
  (import (rnrs base (6))
          (rnrs control (6))
          (only (rnrs r5rs (6)) quotient modulo remainder))

  (define (%srfi-error msg . args)
    (apply assertion-violation 'srfi-151 msg args))
  (define %quotient quotient)
  (define %modulo modulo)
  (define %remainder remainder)

;;; SRFI-151: Bitwise Operations
;;; Expects: %srfi-error, %quotient, %modulo, %remainder

(define (%check-ei who x)
  (unless (and (integer? x) (exact? x))
    (%srfi-error "expected exact integer" who x))
  x)

(define (%check-nonneg-ei who x)
  (unless (and (integer? x) (exact? x) (>= x 0))
    (%srfi-error "expected non-negative exact integer" who x))
  x)

(define (%pow2 n)
  (let loop ((base 2) (e n) (acc 1))
    (cond
      ((= e 0) acc)
      ((even? e) (loop (* base base) (%quotient e 2) acc))
      (else (loop base (- e 1) (* acc base))))))

(define %and4-tbl
  (let ((v (make-vector 256 0)))
    (let loop-a ((a 0))
      (if (= a 16)
          v
          (begin
            (let loop-b ((b 0))
              (when (< b 16)
                (let ((res (let bit ((i 0) (x a) (y b) (s 1) (acc 0))
                             (if (= i 4)
                                 acc
                                 (bit (+ i 1)
                                      (%quotient x 2)
                                      (%quotient y 2)
                                      (* s 2)
                                      (if (and (odd? x) (odd? y)) (+ acc s) acc))))))
                  (vector-set! v (+ (* a 16) b) res)
                  (loop-b (+ b 1)))))
            (loop-a (+ a 1)))))))

(define %ior4-tbl
  (let ((v (make-vector 256 0)))
    (let loop-a ((a 0))
      (if (= a 16)
          v
          (begin
            (let loop-b ((b 0))
              (when (< b 16)
                (let ((res (let bit ((i 0) (x a) (y b) (s 1) (acc 0))
                             (if (= i 4)
                                 acc
                                 (bit (+ i 1)
                                      (%quotient x 2)
                                      (%quotient y 2)
                                      (* s 2)
                                      (if (or (odd? x) (odd? y)) (+ acc s) acc))))))
                  (vector-set! v (+ (* a 16) b) res)
                  (loop-b (+ b 1)))))
            (loop-a (+ a 1)))))))

(define %xor4-tbl
  (let ((v (make-vector 256 0)))
    (let loop-a ((a 0))
      (if (= a 16)
          v
          (begin
            (let loop-b ((b 0))
              (when (< b 16)
                (let ((res (let bit ((i 0) (x a) (y b) (s 1) (acc 0))
                             (if (= i 4)
                                 acc
                                 (bit (+ i 1)
                                      (%quotient x 2)
                                      (%quotient y 2)
                                      (* s 2)
                                      (if (not (eq? (odd? x) (odd? y))) (+ acc s) acc))))))
                  (vector-set! v (+ (* a 16) b) res)
                  (loop-b (+ b 1)))))
            (loop-a (+ a 1)))))))

(define (bitwise-not ei)
  (%check-ei 'bitwise-not ei)
  (- -1 ei))

(define (%bin-op tbl x y neg-fn)
  (let loop ((a x) (b y) (scale 1) (acc 0))
    (cond
      ((and (= a 0) (= b 0)) acc)
      ((and (= a -1) (= b -1)) (- acc scale))
      ((and (= a 0) (= b -1))
       (if (neg-fn #f #t) (- acc scale) acc))
      ((and (= a -1) (= b 0))
       (if (neg-fn #t #f) (- acc scale) acc))
      (else
       (let* ((na (%modulo a 16))
              (nb (%modulo b 16))
              (qa (%quotient (- a na) 16))
              (qb (%quotient (- b nb) 16))
              (d (vector-ref tbl (+ (* na 16) nb))))
         (loop qa qb (* scale 16) (+ acc (* d scale))))))))

(define (bitwise-and . xs)
  (let loop ((rest xs) (acc -1))
    (if (null? rest)
        acc
        (let ((v (%check-ei 'bitwise-and (car rest))))
          (loop (cdr rest) (%bin-op %and4-tbl acc v (lambda (a b) (and a b))))))))

(define (bitwise-ior . xs)
  (let loop ((rest xs) (acc 0))
    (if (null? rest)
        acc
        (let ((v (%check-ei 'bitwise-ior (car rest))))
          (loop (cdr rest) (%bin-op %ior4-tbl acc v (lambda (a b) (or a b))))))))

(define (bitwise-xor . xs)
  (let loop ((rest xs) (acc 0))
    (if (null? rest)
        acc
        (let ((v (%check-ei 'bitwise-xor (car rest))))
          (loop (cdr rest) (%bin-op %xor4-tbl acc v (lambda (a b) (not (eq? a b)))))))))

(define (bitwise-eqv . xs)
  (let loop ((rest xs) (acc -1))
    (if (null? rest)
        acc
        (let ((v (%check-ei 'bitwise-eqv (car rest))))
          (loop (cdr rest) (bitwise-not (bitwise-xor acc v)))))))

(define (bitwise-nand i j)
  (%check-ei 'bitwise-nand i)
  (%check-ei 'bitwise-nand j)
  (bitwise-not (bitwise-and i j)))

(define (bitwise-nor i j)
  (%check-ei 'bitwise-nor i)
  (%check-ei 'bitwise-nor j)
  (bitwise-not (bitwise-ior i j)))

(define (bitwise-andc1 i j)
  (%check-ei 'bitwise-andc1 i)
  (%check-ei 'bitwise-andc1 j)
  (bitwise-and (bitwise-not i) j))

(define (bitwise-andc2 i j)
  (%check-ei 'bitwise-andc2 i)
  (%check-ei 'bitwise-andc2 j)
  (bitwise-and i (bitwise-not j)))

(define (bitwise-orc1 i j)
  (%check-ei 'bitwise-orc1 i)
  (%check-ei 'bitwise-orc1 j)
  (bitwise-ior (bitwise-not i) j))

(define (bitwise-orc2 i j)
  (%check-ei 'bitwise-orc2 i)
  (%check-ei 'bitwise-orc2 j)
  (bitwise-ior i (bitwise-not j)))

(define (arithmetic-shift i count)
  (%check-ei 'arithmetic-shift i)
  (%check-ei 'arithmetic-shift count)
  (cond
    ((= count 0) i)
    ((> count 0) (* i (%pow2 count)))
    (else
     (let* ((d (%pow2 (- count)))
            (q (%quotient i d))
            (r (%remainder i d)))
       (if (and (< i 0) (not (= r 0)))
           (- q 1)
           q)))))

(define (bit-count i)
  (%check-ei 'bit-count i)
  (let loop ((x (if (< i 0) (bitwise-not i) i)) (cnt 0))
    (if (= x 0)
        cnt
        (let ((nib (%remainder x 16)))
          (loop (%quotient x 16)
                (+ cnt
                   (if (odd? nib) 1 0)
                   (if (odd? (%quotient nib 2)) 1 0)
                   (if (odd? (%quotient nib 4)) 1 0)
                   (if (odd? (%quotient nib 8)) 1 0)))))))

(define (integer-length i)
  (%check-ei 'integer-length i)
  (let loop ((x (if (< i 0) (bitwise-not i) i)) (n 0))
    (if (= x 0)
        n
        (loop (%quotient x 2) (+ n 1)))))

(define (bitwise-if mask i j)
  (%check-ei 'bitwise-if mask)
  (%check-ei 'bitwise-if i)
  (%check-ei 'bitwise-if j)
  (bitwise-ior (bitwise-and mask i)
               (bitwise-and (bitwise-not mask) j)))

(define (bit-set? index i)
  (%check-nonneg-ei 'bit-set? index)
  (%check-ei 'bit-set? i)
  (not (= (bitwise-and i (arithmetic-shift 1 index)) 0)))

(define (copy-bit index i bit)
  (%check-nonneg-ei 'copy-bit index)
  (%check-ei 'copy-bit i)
  (unless (boolean? bit)
    (%srfi-error "expected boolean" 'copy-bit bit))
  (let ((mask (arithmetic-shift 1 index)))
    (if bit
        (bitwise-ior i mask)
        (bitwise-and i (bitwise-not mask)))))

(define (bit-swap index1 index2 i)
  (%check-nonneg-ei 'bit-swap index1)
  (%check-nonneg-ei 'bit-swap index2)
  (%check-ei 'bit-swap i)
  (let ((b1 (bit-set? index1 i))
        (b2 (bit-set? index2 i)))
    (if (eq? b1 b2)
        i
        (copy-bit index2 (copy-bit index1 i b2) b1))))

(define (any-bit-set? test-bits i)
  (%check-ei 'any-bit-set? test-bits)
  (%check-ei 'any-bit-set? i)
  (not (= (bitwise-and test-bits i) 0)))

(define (every-bit-set? test-bits i)
  (%check-ei 'every-bit-set? test-bits)
  (%check-ei 'every-bit-set? i)
  (= (bitwise-and test-bits i) test-bits))

(define (first-set-bit i)
  (%check-ei 'first-set-bit i)
  (if (= i 0)
      -1
      (let loop ((x i) (idx 0))
        (if (odd? x)
            idx
            (loop (arithmetic-shift x -1) (+ idx 1))))))

(define (%check-range who start end)
  (%check-nonneg-ei who start)
  (%check-nonneg-ei who end)
  (when (> start end)
    (%srfi-error "start > end" who start end)))

(define (bit-field i start end)
  (%check-ei 'bit-field i)
  (%check-range 'bit-field start end)
  (let ((mask (- (%pow2 (- end start)) 1)))
    (bitwise-and (arithmetic-shift i (- start)) mask)))

(define (bit-field-any? i start end)
  (%check-ei 'bit-field-any? i)
  (%check-range 'bit-field-any? start end)
  (not (= (bit-field i start end) 0)))

(define (bit-field-every? i start end)
  (%check-ei 'bit-field-every? i)
  (%check-range 'bit-field-every? start end)
  (= (bit-field i start end) (- (%pow2 (- end start)) 1)))

(define (bit-field-clear i start end)
  (%check-ei 'bit-field-clear i)
  (%check-range 'bit-field-clear start end)
  (let ((mask (arithmetic-shift (- (%pow2 (- end start)) 1) start)))
    (bitwise-and i (bitwise-not mask))))

(define (bit-field-set i start end)
  (%check-ei 'bit-field-set i)
  (%check-range 'bit-field-set start end)
  (let ((mask (arithmetic-shift (- (%pow2 (- end start)) 1) start)))
    (bitwise-ior i mask)))

(define (bit-field-replace dest source start end)
  (%check-ei 'bit-field-replace dest)
  (%check-ei 'bit-field-replace source)
  (%check-range 'bit-field-replace start end)
  (let* ((w (- end start))
         (mask (arithmetic-shift (- (%pow2 w) 1) start))
         (src-masked (arithmetic-shift (bit-field source 0 w) start)))
    (bitwise-ior (bitwise-and dest (bitwise-not mask)) src-masked)))

(define (bit-field-replace-same dest source start end)
  (%check-ei 'bit-field-replace-same dest)
  (%check-ei 'bit-field-replace-same source)
  (%check-range 'bit-field-replace-same start end)
  (let* ((w (- end start))
         (mask (arithmetic-shift (- (%pow2 w) 1) start)))
    (bitwise-if mask source dest)))

(define (bit-field-rotate i count start end)
  (%check-ei 'bit-field-rotate i)
  (%check-ei 'bit-field-rotate count)
  (%check-range 'bit-field-rotate start end)
  (let ((w (- end start)))
    (if (<= w 1)
        i
        (let* ((c (%modulo count w))
               (field (bit-field i start end))
               (rot (bitwise-ior
                      (bit-field (arithmetic-shift field c) 0 w)
                      (arithmetic-shift field (- c w)))))
          (bit-field-replace i rot start end)))))

(define (bit-field-reverse i start end)
  (%check-ei 'bit-field-reverse i)
  (%check-range 'bit-field-reverse start end)
  (let ((w (- end start)))
    (if (<= w 1)
        i
        (let loop ((k 0) (f (bit-field i start end)) (acc 0))
          (if (= k w)
              (bit-field-replace i acc start end)
              (loop (+ k 1)
                    (arithmetic-shift f -1)
                    (+ (* acc 2) (if (odd? f) 1 0))))))))

(define (bits->list i . maybe-len)
  (%check-ei 'bits->list i)
  (let ((len (if (null? maybe-len)
                 (integer-length i)
                 (if (null? (cdr maybe-len))
                     (%check-nonneg-ei 'bits->list (car maybe-len))
                     (%srfi-error "too many arguments" 'bits->list maybe-len)))))
    (let loop ((k 0) (x i) (acc '()))
      (if (= k len)
          (reverse acc)
          (loop (+ k 1)
                (arithmetic-shift x -1)
                (cons (odd? x) acc))))))

(define (list->bits bools)
  (let loop ((xs bools) (scale 1) (acc 0))
    (if (null? xs)
        acc
        (let ((b (car xs)))
          (unless (boolean? b)
            (%srfi-error "expected boolean in list->bits" 'list->bits b))
          (loop (cdr xs) (* scale 2) (if b (+ acc scale) acc))))))

(define (bits->vector i . maybe-len)
  (let* ((bs (apply bits->list i maybe-len))
         (n (length bs))
         (v (make-vector n)))
    (let loop ((k 0) (xs bs))
      (if (null? xs)
          v
          (begin
            (vector-set! v k (car xs))
            (loop (+ k 1) (cdr xs)))))))

(define (vector->bits v)
  (unless (vector? v)
    (%srfi-error "expected vector" 'vector->bits v))
  (let ((n (vector-length v)))
    (let loop ((k 0) (scale 1) (acc 0))
      (if (= k n)
          acc
          (let ((b (vector-ref v k)))
            (unless (boolean? b)
              (%srfi-error "expected boolean in vector->bits" 'vector->bits b))
            (loop (+ k 1) (* scale 2) (if b (+ acc scale) acc)))))))

(define (bits . bools)
  (list->bits bools))

(define (bitwise-fold proc seed i)
  (unless (procedure? proc)
    (%srfi-error "expected procedure" 'bitwise-fold proc))
  (%check-ei 'bitwise-fold i)
  (let ((len (integer-length i)))
    (let loop ((k 0) (x i) (acc seed))
      (if (= k len)
          acc
          (loop (+ k 1)
                (arithmetic-shift x -1)
                (proc (odd? x) acc))))))

(define (bitwise-for-each proc i)
  (unless (procedure? proc)
    (%srfi-error "expected procedure" 'bitwise-for-each proc))
  (%check-ei 'bitwise-for-each i)
  (let ((len (integer-length i)))
    (let loop ((k 0) (x i))
      (when (< k len)
        (proc (odd? x))
        (loop (+ k 1) (arithmetic-shift x -1))))))

(define (bitwise-unfold stop? mapper successor seed)
  (unless (and (procedure? stop?) (procedure? mapper) (procedure? successor))
    (%srfi-error "expected procedure arguments" 'bitwise-unfold))
  (let loop ((s seed) (scale 1) (acc 0))
    (if (stop? s)
        acc
        (let ((b (mapper s)))
          (loop (successor s)
                (* scale 2)
                (if b (+ acc scale) acc))))))

(define (make-bitwise-generator i)
  (%check-ei 'make-bitwise-generator i)
  (let ((x i))
    (lambda ()
      (let ((b (odd? x)))
        (set! x (arithmetic-shift x -1))
        b))))
)
