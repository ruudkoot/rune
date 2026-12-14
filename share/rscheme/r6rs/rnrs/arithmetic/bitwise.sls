#!r6rs
(library (rnrs arithmetic bitwise (6))
  (export
    bitwise-not
    bitwise-and
    bitwise-ior
    bitwise-xor
    bitwise-if
    bitwise-bit-count
    bitwise-length
    bitwise-first-bit-set
    bitwise-bit-set?
    bitwise-copy-bit
    bitwise-bit-field
    bitwise-copy-bit-field
    bitwise-arithmetic-shift
    bitwise-arithmetic-shift-left
    bitwise-arithmetic-shift-right
    bitwise-rotate-bit-field
    bitwise-reverse-bit-field)
  (import (rnrs base (6)))

  (define (%exact-int? x)
    (and (integer? x) (exact? x)))

  (define (%ensure-ei who x)
    (if (%exact-int? x)
        x
        (assertion-violation who "expected exact integer" x)))

  (define (%ensure-nonneg-ei who x)
    (if (and (%exact-int? x) (>= x 0))
        x
        (assertion-violation who "expected non-negative exact integer" x)))

  (define (%ensure-all-ei who xs)
    (let loop ((cur xs))
      (if (null? cur)
          xs
          (begin
            (%ensure-ei who (car cur))
            (loop (cdr cur))))))

  (define (%pow2 n)
    (let loop ((base 2) (e n) (acc 1))
      (cond
        ((= e 0) acc)
        ((even? e) (loop (* base base) (div e 2) acc))
        (else (loop base (- e 1) (* acc base))))))

  ;; 4-bit nibble lookup tables (16x16 = 256 entries)
  (define %and4-tbl
    (let ((v (make-vector 256 0)))
      (let loop-a ((a 0))
        (if (= a 16)
            v
            (begin
              (let loop-b ((b 0))
                (if (< b 16)
                    (let ((res (let bit ((i 0) (x a) (y b) (s 1) (acc 0))
                                 (if (= i 4)
                                     acc
                                     (bit (+ i 1)
                                          (div x 2)
                                          (div y 2)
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
                (if (< b 16)
                    (let ((res (let bit ((i 0) (x a) (y b) (s 1) (acc 0))
                                 (if (= i 4)
                                     acc
                                     (bit (+ i 1)
                                          (div x 2)
                                          (div y 2)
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
                (if (< b 16)
                    (let ((res (let bit ((i 0) (x a) (y b) (s 1) (acc 0))
                                 (if (= i 4)
                                     acc
                                     (bit (+ i 1)
                                          (div x 2)
                                          (div y 2)
                                          (* s 2)
                                          (let ((oa (odd? x)) (ob (odd? y)))
                                            (if (if oa (not ob) ob) (+ acc s) acc)))))))
                      (vector-set! v (+ (* a 16) b) res)
                      (loop-b (+ b 1)))))
              (loop-a (+ a 1)))))))

  ;; 8-bit popcount, bit-length, and ctz tables
  (define %pop8-tbl
    (let ((v (make-vector 256 0)))
      (let loop ((i 1))
        (if (= i 256)
            v
            (begin
              (vector-set! v i (+ (vector-ref v (div i 2)) (if (odd? i) 1 0)))
              (loop (+ i 1)))))))

  (define %len8-tbl
    (let ((v (make-vector 256 0)))
      (let loop ((i 1))
        (if (= i 256)
            v
            (begin
              (vector-set! v i (+ 1 (vector-ref v (div i 2))))
              (loop (+ i 1)))))))

  (define %ctz8-tbl
    (let ((v (make-vector 256 0)))
      (vector-set! v 0 8)
      (let loop ((i 1))
        (if (= i 256)
            v
            (begin
              (vector-set! v i (if (odd? i) 0 (+ 1 (vector-ref v (div i 2)))))
              (loop (+ i 1)))))))

  (define (%floor-div16 x)
    (div x 16))

  (define (%and2 a b)
    (let loop ((a a) (b b) (scale 1) (acc 0))
      (cond
        ((or (= a 0) (= b 0)) acc)
        ((= a -1) (+ acc (* scale b)))
        ((= b -1) (+ acc (* scale a)))
        (else
         (let* ((qa (%floor-div16 a))
                (ra (- a (* qa 16)))
                (qb (%floor-div16 b))
                (rb (- b (* qb 16)))
                (r (vector-ref %and4-tbl (+ (* ra 16) rb))))
           (loop qa qb (* scale 16) (+ acc (* scale r))))))))

  (define (%ior2 a b)
    (let loop ((a a) (b b) (scale 1) (acc 0))
      (cond
        ((= a 0) (+ acc (* scale b)))
        ((= b 0) (+ acc (* scale a)))
        ((or (= a -1) (= b -1)) (- acc scale))
        (else
         (let* ((qa (%floor-div16 a))
                (ra (- a (* qa 16)))
                (qb (%floor-div16 b))
                (rb (- b (* qb 16)))
                (r (vector-ref %ior4-tbl (+ (* ra 16) rb))))
           (loop qa qb (* scale 16) (+ acc (* scale r))))))))

  (define (%xor2 a b)
    (let loop ((a a) (b b) (scale 1) (acc 0))
      (cond
        ((= a 0) (+ acc (* scale b)))
        ((= b 0) (+ acc (* scale a)))
        ((= a -1) (+ acc (* scale (- -1 b))))
        ((= b -1) (+ acc (* scale (- -1 a))))
        (else
         (let* ((qa (%floor-div16 a))
                (ra (- a (* qa 16)))
                (qb (%floor-div16 b))
                (rb (- b (* qb 16)))
                (r (vector-ref %xor4-tbl (+ (* ra 16) rb))))
           (loop qa qb (* scale 16) (+ acc (* scale r))))))))

  (define (bitwise-not ei)
    (- -1 (%ensure-ei "bitwise-not" ei)))

  (define (bitwise-and . xs)
    (%ensure-all-ei "bitwise-and" xs)
    (if (null? xs)
        -1
        (let loop ((acc (car xs)) (rest (cdr xs)))
          (if (null? rest)
              acc
              (loop (%and2 acc (car rest)) (cdr rest))))))

  (define (bitwise-ior . xs)
    (%ensure-all-ei "bitwise-ior" xs)
    (if (null? xs)
        0
        (let loop ((acc (car xs)) (rest (cdr xs)))
          (if (null? rest)
              acc
              (loop (%ior2 acc (car rest)) (cdr rest))))))

  (define (bitwise-xor . xs)
    (%ensure-all-ei "bitwise-xor" xs)
    (if (null? xs)
        0
        (let loop ((acc (car xs)) (rest (cdr xs)))
          (if (null? rest)
              acc
              (loop (%xor2 acc (car rest)) (cdr rest))))))

  (define (bitwise-if ei1 ei2 ei3)
    (%ensure-ei "bitwise-if" ei1)
    (%ensure-ei "bitwise-if" ei2)
    (%ensure-ei "bitwise-if" ei3)
    (%ior2 (%and2 ei1 ei2) (%and2 (- -1 ei1) ei3)))

  (define (%popcount-nonneg n)
    (let loop ((x n) (acc 0))
      (if (< x 256)
          (+ acc (vector-ref %pop8-tbl x))
          (let ((q (div x 256)))
            (loop q (+ acc (vector-ref %pop8-tbl (- x (* q 256)))))))))

  (define (bitwise-bit-count ei)
    (%ensure-ei "bitwise-bit-count" ei)
    (if (>= ei 0)
        (%popcount-nonneg ei)
        (- -1 (%popcount-nonneg (- -1 ei)))))

  (define (bitwise-length ei)
    (%ensure-ei "bitwise-length" ei)
    (let ((mag (if (< ei 0) (- -1 ei) ei)))
      (let loop ((x mag) (acc 0))
        (if (< x 256)
            (+ acc (vector-ref %len8-tbl x))
            (loop (div x 256) (+ acc 8))))))

  (define (bitwise-first-bit-set ei)
    (%ensure-ei "bitwise-first-bit-set" ei)
    (if (= ei 0)
        -1
        (let loop ((x ei) (acc 0))
          (let ((byte (mod x 256)))
            (if (= byte 0)
                (loop (div x 256) (+ acc 8))
                (+ acc (vector-ref %ctz8-tbl byte)))))))

  (define (bitwise-arithmetic-shift-right ei1 ei2)
    (%ensure-ei "bitwise-arithmetic-shift-right" ei1)
    (%ensure-nonneg-ei "bitwise-arithmetic-shift-right" ei2)
    (cond
      ((= ei2 0) ei1)
      ((>= ei2 (bitwise-length ei1)) (if (< ei1 0) -1 0))
      (else (div ei1 (%pow2 ei2)))))

  (define (bitwise-arithmetic-shift-left ei1 ei2)
    (%ensure-ei "bitwise-arithmetic-shift-left" ei1)
    (%ensure-nonneg-ei "bitwise-arithmetic-shift-left" ei2)
    (if (or (= ei1 0) (= ei2 0))
        ei1
        (* ei1 (%pow2 ei2))))

  (define (bitwise-arithmetic-shift ei1 ei2)
    (%ensure-ei "bitwise-arithmetic-shift" ei1)
    (%ensure-ei "bitwise-arithmetic-shift" ei2)
    (if (>= ei2 0)
        (bitwise-arithmetic-shift-left ei1 ei2)
        (bitwise-arithmetic-shift-right ei1 (- ei2))))

  (define (bitwise-bit-set? ei1 ei2)
    (%ensure-ei "bitwise-bit-set?" ei1)
    (%ensure-nonneg-ei "bitwise-bit-set?" ei2)
    (if (>= ei2 (bitwise-length ei1))
        (< ei1 0)
        (odd? (bitwise-arithmetic-shift-right ei1 ei2))))

  (define (bitwise-copy-bit ei1 ei2 ei3)
    (%ensure-ei "bitwise-copy-bit" ei1)
    (%ensure-nonneg-ei "bitwise-copy-bit" ei2)
    (%ensure-ei "bitwise-copy-bit" ei3)
    (if (not (or (= ei3 0) (= ei3 1)))
        (assertion-violation "bitwise-copy-bit" "bit must be 0 or 1" ei3)
        (let ((mask (%pow2 ei2)))
          (bitwise-if mask (* ei3 mask) ei1))))

  (define (bitwise-bit-field ei1 start end)
    (%ensure-ei "bitwise-bit-field" ei1)
    (%ensure-nonneg-ei "bitwise-bit-field" start)
    (%ensure-nonneg-ei "bitwise-bit-field" end)
    (if (< end start)
        (assertion-violation "bitwise-bit-field" "end must be >= start" start end)
        (let ((width (- end start)))
          (cond
            ((= width 0) 0)
            ((and (>= ei1 0) (>= start (bitwise-length ei1))) 0)
            (else
             (mod (bitwise-arithmetic-shift-right ei1 start) (%pow2 width)))))))

  (define (bitwise-copy-bit-field to start end from)
    (%ensure-ei "bitwise-copy-bit-field" to)
    (%ensure-nonneg-ei "bitwise-copy-bit-field" start)
    (%ensure-nonneg-ei "bitwise-copy-bit-field" end)
    (%ensure-ei "bitwise-copy-bit-field" from)
    (if (< end start)
        (assertion-violation "bitwise-copy-bit-field" "end must be >= start" start end)
        (if (= start end)
            to
            (let* ((width (- end start))
                   (low-mask (- (%pow2 width) 1))
                   (shift (%pow2 start))
                   (mask (* low-mask shift))
                   (field (* (mod from (%pow2 width)) shift)))
              (bitwise-if mask field to)))))

  (define (bitwise-rotate-bit-field ei1 start end count)
    (%ensure-ei "bitwise-rotate-bit-field" ei1)
    (%ensure-nonneg-ei "bitwise-rotate-bit-field" start)
    (%ensure-nonneg-ei "bitwise-rotate-bit-field" end)
    (%ensure-nonneg-ei "bitwise-rotate-bit-field" count)
    (if (< end start)
        (assertion-violation "bitwise-rotate-bit-field" "end must be >= start" start end)
        (let ((width (- end start)))
          (if (<= width 1)
              ei1
              (let ((k (mod count width)))
                (if (= k 0)
                    ei1
                    (let* ((field (bitwise-bit-field ei1 start end))
                           (lo-width (- width k))
                           (hi-part (bitwise-arithmetic-shift-left
                                     (bitwise-bit-field field 0 lo-width)
                                     k))
                           (lo-part (bitwise-arithmetic-shift-right field lo-width))
                           (rotated (%ior2 hi-part lo-part)))
                      (bitwise-copy-bit-field ei1 start end rotated))))))))

  (define (bitwise-reverse-bit-field ei1 start end)
    (%ensure-ei "bitwise-reverse-bit-field" ei1)
    (%ensure-nonneg-ei "bitwise-reverse-bit-field" start)
    (%ensure-nonneg-ei "bitwise-reverse-bit-field" end)
    (if (< end start)
        (assertion-violation "bitwise-reverse-bit-field" "end must be >= start" start end)
        (let ((width (- end start)))
          (if (<= width 1)
              ei1
              (let ((field (bitwise-bit-field ei1 start end)))
                (let loop ((i 0) (src field) (acc 0))
                  (if (= i width)
                      (bitwise-copy-bit-field ei1 start end acc)
                      (loop (+ i 1)
                            (div src 2)
                            (+ (* acc 2) (if (odd? src) 1 0)))))))))))
