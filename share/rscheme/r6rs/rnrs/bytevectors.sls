#!r6rs
(library (rnrs bytevectors (6))
  (export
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
    string->utf32 utf32->string)
  (import
    (rnrs base (6))
    (rnrs control (6))
    (for (only (rnrs base (6)) lambda let cond eq? else quote) expand)
    (for (rnrs syntax-case (6)) expand)
    (prefix (only (rscheme core)
              bytevector? make-bytevector bytevector-length
              bytevector-u8-ref bytevector-u8-set!)
            core:)
    (rnrs arithmetic bitwise (6)))

  (define-syntax endianness
    (lambda (stx)
      (syntax-case stx ()
        ((_ name)
         (let ((sym (syntax->datum #'name)))
           (cond
             ((eq? sym 'big) #''big)
             ((eq? sym 'little) #''little)
             (else (syntax-violation 'endianness "invalid endianness" stx #'name))))))))

  (define (native-endianness) 'little)

  (define (bytevector? x) (core:bytevector? x))

  (define (%exact-int? x) (and (integer? x) (exact? x)))

  (define (%ensure-bv who bv)
    (if (bytevector? bv)
        bv
        (assertion-violation who "expected bytevector" bv)))

  (define (%ensure-endian who e)
    (if (or (eq? e 'big) (eq? e 'little))
        e
        (assertion-violation who "expected endianness (big or little)" e)))

  (define (%check-range who bv k width)
    (%ensure-bv who bv)
    (if (not (and (%exact-int? k) (>= k 0)))
        (assertion-violation who "expected non-negative exact integer index" k)
        (let ((n (core:bytevector-length bv)))
          (if (> (+ k width) n)
              (assertion-violation who "index out of range" k width n)
              n))))

  (define make-bytevector
    (case-lambda
      ((k)
       (if (and (%exact-int? k) (>= k 0))
           (core:make-bytevector k)
           (assertion-violation "make-bytevector" "expected non-negative exact integer" k)))
      ((k fill)
       (cond
         ((not (and (%exact-int? k) (>= k 0)))
          (assertion-violation "make-bytevector" "expected non-negative exact integer" k))
         ((not (and (%exact-int? fill) (>= fill -128) (<= fill 255)))
          (assertion-violation "make-bytevector" "fill byte out of range -128..255" fill))
         (else
          (core:make-bytevector k (if (< fill 0) (+ fill 256) fill)))))))

  (define (bytevector-length bv)
    (%ensure-bv "bytevector-length" bv)
    (core:bytevector-length bv))

  (define (bytevector=? bv1 bv2)
    (%ensure-bv "bytevector=?" bv1)
    (%ensure-bv "bytevector=?" bv2)
    (let ((n (core:bytevector-length bv1)))
      (and (= n (core:bytevector-length bv2))
           (let loop ((i 0))
             (or (= i n)
                 (and (= (core:bytevector-u8-ref bv1 i)
                         (core:bytevector-u8-ref bv2 i))
                      (loop (+ i 1))))))))

  (define (bytevector-fill! bv fill)
    (%ensure-bv "bytevector-fill!" bv)
    (if (not (and (%exact-int? fill) (>= fill -128) (<= fill 255)))
        (assertion-violation "bytevector-fill!" "fill byte out of range -128..255" fill)
        (let ((b (if (< fill 0) (+ fill 256) fill))
              (n (core:bytevector-length bv)))
          (let loop ((i 0))
            (if (< i n)
                (begin
                  (core:bytevector-u8-set! bv i b)
                  (loop (+ i 1))))))))

  (define (bytevector-copy! source source-start target target-start k)
    (%ensure-bv "bytevector-copy!" source)
    (%ensure-bv "bytevector-copy!" target)
    (cond
      ((not (and (%exact-int? k) (>= k 0)))
       (assertion-violation "bytevector-copy!" "count must be non-negative exact integer" k))
      ((not (and (%exact-int? source-start) (>= source-start 0)
                 (<= (+ source-start k) (core:bytevector-length source))))
       (assertion-violation "bytevector-copy!" "source range out of bounds" source-start k))
      ((not (and (%exact-int? target-start) (>= target-start 0)
                 (<= (+ target-start k) (core:bytevector-length target))))
       (assertion-violation "bytevector-copy!" "target range out of bounds" target-start k))
      ((<= target-start source-start)
       (let loop ((i 0))
         (if (< i k)
             (begin
               (core:bytevector-u8-set! target (+ target-start i)
                                        (core:bytevector-u8-ref source (+ source-start i)))
               (loop (+ i 1))))))
      (else
       (let loop ((i (- k 1)))
         (if (>= i 0)
             (begin
               (core:bytevector-u8-set! target (+ target-start i)
                                        (core:bytevector-u8-ref source (+ source-start i)))
               (loop (- i 1))))))))

  (define (bytevector-copy bv)
    (%ensure-bv "bytevector-copy" bv)
    (let* ((n (core:bytevector-length bv))
           (out (core:make-bytevector n)))
      (bytevector-copy! bv 0 out 0 n)
      out))

  ;; u8 / s8
  (define (bytevector-u8-ref bv k)
    (%check-range "bytevector-u8-ref" bv k 1)
    (core:bytevector-u8-ref bv k))

  (define (bytevector-s8-ref bv k)
    (%check-range "bytevector-s8-ref" bv k 1)
    (let ((b (core:bytevector-u8-ref bv k)))
      (if (>= b 128) (- b 256) b)))

  (define (bytevector-u8-set! bv k octet)
    (%check-range "bytevector-u8-set!" bv k 1)
    (if (and (%exact-int? octet) (>= octet 0) (<= octet 255))
        (core:bytevector-u8-set! bv k octet)
        (assertion-violation "bytevector-u8-set!" "octet out of range 0..255" octet)))

  (define (bytevector-s8-set! bv k byte)
    (%check-range "bytevector-s8-set!" bv k 1)
    (if (and (%exact-int? byte) (>= byte -128) (<= byte 127))
        (core:bytevector-u8-set! bv k (if (< byte 0) (+ byte 256) byte))
        (assertion-violation "bytevector-s8-set!" "byte out of range -128..127" byte)))

  (define (bytevector->u8-list bv)
    (%ensure-bv "bytevector->u8-list" bv)
    (let loop ((i (- (core:bytevector-length bv) 1)) (acc '()))
      (if (< i 0)
          acc
          (loop (- i 1) (cons (core:bytevector-u8-ref bv i) acc)))))

  (define (u8-list->bytevector lst)
    (let loop ((cur lst) (n 0))
      (cond
        ((null? cur)
         (let ((bv (core:make-bytevector n)))
           (let fill ((xs lst) (i 0))
             (if (null? xs)
                 bv
                 (begin
                   (core:bytevector-u8-set! bv i (car xs))
                   (fill (cdr xs) (+ i 1)))))))
        ((pair? cur)
         (let ((b (car cur)))
           (if (and (%exact-int? b) (>= b 0) (<= b 255))
               (loop (cdr cur) (+ n 1))
               (assertion-violation "u8-list->bytevector" "element out of range 0..255" b))))
        (else
         (assertion-violation "u8-list->bytevector" "expected proper list of octets" lst)))))

  ;; Arbitrary-width uint/sint
  (define (%pow256 k)
    (let loop ((base 256) (e k) (acc 1))
      (cond
        ((= e 0) acc)
        ((even? e) (loop (* base base) (div e 2) acc))
        (else (loop base (- e 1) (* acc base))))))

  (define (%read-uint bv k endian size)
    (if (eq? endian 'big)
        (let loop ((i 0) (acc 0))
          (if (= i size)
              acc
              (loop (+ i 1) (+ (* acc 256) (core:bytevector-u8-ref bv (+ k i))))))
        (let loop ((i (- size 1)) (acc 0))
          (if (< i 0)
              acc
              (loop (- i 1) (+ (* acc 256) (core:bytevector-u8-ref bv (+ k i))))))))

  (define (%write-uint! bv k n endian size)
    (if (eq? endian 'big)
        (let loop ((i (- size 1)) (cur n))
          (if (>= i 0)
              (let ((q (div cur 256)))
                (core:bytevector-u8-set! bv (+ k i) (- cur (* q 256)))
                (loop (- i 1) q))))
        (let loop ((i 0) (cur n))
          (if (< i size)
              (let ((q (div cur 256)))
                (core:bytevector-u8-set! bv (+ k i) (- cur (* q 256)))
                (loop (+ i 1) q))))))

  (define (bytevector-uint-ref bv k endian size)
    (%ensure-endian "bytevector-uint-ref" endian)
    (if (not (and (%exact-int? size) (> size 0)))
        (assertion-violation "bytevector-uint-ref" "size must be positive exact integer" size)
        (begin
          (%check-range "bytevector-uint-ref" bv k size)
          (%read-uint bv k endian size))))

  (define (bytevector-sint-ref bv k endian size)
    (%ensure-endian "bytevector-sint-ref" endian)
    (if (not (and (%exact-int? size) (> size 0)))
        (assertion-violation "bytevector-sint-ref" "size must be positive exact integer" size)
        (begin
          (%check-range "bytevector-sint-ref" bv k size)
          (let* ((u (%read-uint bv k endian size))
                 (top (%pow256 size))
                 (half (div top 2)))
            (if (>= u half) (- u top) u)))))

  (define (bytevector-uint-set! bv k n endian size)
    (%ensure-endian "bytevector-uint-set!" endian)
    (cond
      ((not (and (%exact-int? size) (> size 0)))
       (assertion-violation "bytevector-uint-set!" "size must be positive exact integer" size))
      ((not (%exact-int? n))
       (assertion-violation "bytevector-uint-set!" "expected exact integer" n))
      (else
       (%check-range "bytevector-uint-set!" bv k size)
       (let ((top (%pow256 size)))
         (if (or (< n 0) (>= n top))
             (assertion-violation "bytevector-uint-set!" "integer out of unsigned range" n size)
             (%write-uint! bv k n endian size))))))

  (define (bytevector-sint-set! bv k n endian size)
    (%ensure-endian "bytevector-sint-set!" endian)
    (cond
      ((not (and (%exact-int? size) (> size 0)))
       (assertion-violation "bytevector-sint-set!" "size must be positive exact integer" size))
      ((not (%exact-int? n))
       (assertion-violation "bytevector-sint-set!" "expected exact integer" n))
      (else
       (%check-range "bytevector-sint-set!" bv k size)
       (let* ((top (%pow256 size))
              (half (div top 2)))
         (if (or (< n (- half)) (>= n half))
             (assertion-violation "bytevector-sint-set!" "integer out of signed range" n size)
             (%write-uint! bv k (if (< n 0) (+ n top) n) endian size))))))

  (define (bytevector->uint-list bv endian size)
    (%ensure-bv "bytevector->uint-list" bv)
    (%ensure-endian "bytevector->uint-list" endian)
    (if (not (and (%exact-int? size) (> size 0)))
        (assertion-violation "bytevector->uint-list" "size must be positive exact integer" size)
        (let ((n (core:bytevector-length bv)))
          (if (not (= (mod n size) 0))
              (assertion-violation "bytevector->uint-list" "bytevector length not a multiple of size" n size)
              (let loop ((i (- n size)) (acc '()))
                (if (< i 0)
                    acc
                    (loop (- i size) (cons (%read-uint bv i endian size) acc))))))))

  (define (bytevector->sint-list bv endian size)
    (%ensure-bv "bytevector->sint-list" bv)
    (%ensure-endian "bytevector->sint-list" endian)
    (if (not (and (%exact-int? size) (> size 0)))
        (assertion-violation "bytevector->sint-list" "size must be positive exact integer" size)
        (let ((n (core:bytevector-length bv)))
          (if (not (= (mod n size) 0))
              (assertion-violation "bytevector->sint-list" "bytevector length not a multiple of size" n size)
              (let* ((top (%pow256 size))
                     (half (div top 2)))
                (let loop ((i (- n size)) (acc '()))
                  (if (< i 0)
                      acc
                      (let ((u (%read-uint bv i endian size)))
                        (loop (- i size) (cons (if (>= u half) (- u top) u) acc))))))))))

  (define (uint-list->bytevector lst endian size)
    (%ensure-endian "uint-list->bytevector" endian)
    (if (not (and (%exact-int? size) (> size 0)))
        (assertion-violation "uint-list->bytevector" "size must be positive exact integer" size)
        (let* ((count (length lst))
               (out (core:make-bytevector (* count size))))
          (let loop ((i 0) (xs lst))
            (if (null? xs)
                out
                (begin
                  (bytevector-uint-set! out i (car xs) endian size)
                  (loop (+ i size) (cdr xs))))))))

  (define (sint-list->bytevector lst endian size)
    (%ensure-endian "sint-list->bytevector" endian)
    (if (not (and (%exact-int? size) (> size 0)))
        (assertion-violation "sint-list->bytevector" "size must be positive exact integer" size)
        (let* ((count (length lst))
               (out (core:make-bytevector (* count size))))
          (let loop ((i 0) (xs lst))
            (if (null? xs)
                out
                (begin
                  (bytevector-sint-set! out i (car xs) endian size)
                  (loop (+ i size) (cdr xs))))))))

  ;; Fixed widths u16/s16, u32/s32, u64/s64
  (define (bytevector-u16-ref bv k endian) (bytevector-uint-ref bv k endian 2))
  (define (bytevector-s16-ref bv k endian) (bytevector-sint-ref bv k endian 2))
  (define (bytevector-u16-set! bv k n endian) (bytevector-uint-set! bv k n endian 2))
  (define (bytevector-s16-set! bv k n endian) (bytevector-sint-set! bv k n endian 2))
  (define (bytevector-u16-native-ref bv k) (bytevector-uint-ref bv k 'little 2))
  (define (bytevector-s16-native-ref bv k) (bytevector-sint-ref bv k 'little 2))
  (define (bytevector-u16-native-set! bv k n) (bytevector-uint-set! bv k n 'little 2))
  (define (bytevector-s16-native-set! bv k n) (bytevector-sint-set! bv k n 'little 2))

  (define (bytevector-u32-ref bv k endian) (bytevector-uint-ref bv k endian 4))
  (define (bytevector-s32-ref bv k endian) (bytevector-sint-ref bv k endian 4))
  (define (bytevector-u32-set! bv k n endian) (bytevector-uint-set! bv k n endian 4))
  (define (bytevector-s32-set! bv k n endian) (bytevector-sint-set! bv k n endian 4))
  (define (bytevector-u32-native-ref bv k) (bytevector-uint-ref bv k 'little 4))
  (define (bytevector-s32-native-ref bv k) (bytevector-sint-ref bv k 'little 4))
  (define (bytevector-u32-native-set! bv k n) (bytevector-uint-set! bv k n 'little 4))
  (define (bytevector-s32-native-set! bv k n) (bytevector-sint-set! bv k n 'little 4))

  (define (bytevector-u64-ref bv k endian) (bytevector-uint-ref bv k endian 8))
  (define (bytevector-s64-ref bv k endian) (bytevector-sint-ref bv k endian 8))
  (define (bytevector-u64-set! bv k n endian) (bytevector-uint-set! bv k n endian 8))
  (define (bytevector-s64-set! bv k n endian) (bytevector-sint-set! bv k n endian 8))
  (define (bytevector-u64-native-ref bv k) (bytevector-uint-ref bv k 'little 8))
  (define (bytevector-s64-native-ref bv k) (bytevector-sint-ref bv k 'little 8))
  (define (bytevector-u64-native-set! bv k n) (bytevector-uint-set! bv k n 'little 8))
  (define (bytevector-s64-native-set! bv k n) (bytevector-sint-set! bv k n 'little 8))

  ;; IEEE-754 single & double
  (define %pos-inf (/ 1.0 0.0))
  (define %neg-inf (/ -1.0 0.0))
  (define %nan (/ 0.0 0.0))

  (define (%pow2 n)
    (bitwise-arithmetic-shift-left 1 n))

  (define (%neg-zero? x)
    (and (inexact? x) (= x 0.0) (< (/ 1.0 x) 0.0)))

  (define %pow2-256 (inexact (%pow2 256)))

  (define (%scale-pow2 sig e)
    (let loop ((v (inexact sig)) (k e))
      (cond
        ((= k 0) v)
        ((>= k 256) (loop (* v %pow2-256) (- k 256)))
        ((<= k -256) (loop (/ v %pow2-256) (+ k 256)))
        ((> k 0) (* v (inexact (%pow2 k))))
        (else (/ v (inexact (%pow2 (- k))))))))

  (define (%decode-ieee bits ebits mbits bias)
    (let* ((total (+ 1 ebits mbits))
           (sign (bitwise-bit-set? bits (- total 1)))
           (max-exp (- (%pow2 ebits) 1))
           (exp (bitwise-bit-field bits mbits (- total 1)))
           (mant (bitwise-bit-field bits 0 mbits)))
      (cond
        ((= exp max-exp)
         (if (= mant 0)
             (if sign %neg-inf %pos-inf)
             %nan))
        ((= exp 0)
         (if (= mant 0)
             (if sign -0.0 0.0)
             (let* ((shift (- (+ bias mbits) 1))
                    (mag (%scale-pow2 mant (- shift))))
               (if sign (- mag) mag))))
        (else
         (let* ((sig (+ (%pow2 mbits) mant))
                (e (- exp bias mbits))
                (mag (%scale-pow2 sig e)))
           (if sign (- mag) mag))))))

  (define (%encode-ieee x0 ebits mbits bias qnan-bits)
    (cond
      ((not (= x0 x0)) qnan-bits)
      ((and (inexact? x0) (not (= x0 0.0)) (= x0 (* 2.0 x0)))
       (let ((inf-exp (- (%pow2 ebits) 1))
             (sign-bit (if (< x0 0.0) 1 0)))
         (bitwise-ior (bitwise-arithmetic-shift-left sign-bit (+ ebits mbits))
                      (bitwise-arithmetic-shift-left inf-exp mbits))))
      ((= x0 0)
       (if (%neg-zero? x0)
           (bitwise-arithmetic-shift-left 1 (+ ebits mbits))
           0))
      (else
       (let* ((sign-bit (if (< x0 0) 1 0))
              (q (exact (abs x0)))
              (num (numerator q))
              (den (denominator q))
              (e0 (- (bitwise-length num) (bitwise-length den)))
              (e (let ((lhs (if (>= e0 0) num (* num (%pow2 (- e0)))))
                       (rhs (if (>= e0 0) (* den (%pow2 e0)) den)))
                   (if (< lhs rhs) (- e0 1) e0)))
              (emin (- 1 bias))
              (max-exp (- (%pow2 ebits) 1))
              (shift (if (< e emin) (- mbits emin) (- mbits e)))
              (scaled (if (>= shift 0)
                          (* q (%pow2 shift))
                          (/ q (%pow2 (- shift)))))
              (sn (numerator scaled))
              (sd (denominator scaled))
              (f (div sn sd))
              (r-num (- sn (* f sd)))
              (twice-r (* 2 r-num))
              (m (cond
                   ((< twice-r sd) f)
                   ((> twice-r sd) (+ f 1))
                   ((odd? f) (+ f 1))
                   (else f))))
         (let-values (((bexp mant)
                       (if (< e emin)
                           (if (= m (%pow2 mbits))
                               (values 1 0)
                               (values 0 m))
                           (if (= m (%pow2 (+ mbits 1)))
                               (let ((b (+ e 1 bias)))
                                 (if (>= b max-exp)
                                     (values max-exp 0)
                                     (values b 0)))
                               (let ((b (+ e bias)))
                                 (if (>= b max-exp)
                                     (values max-exp 0)
                                     (values b (- m (%pow2 mbits)))))))))
           (bitwise-ior (bitwise-arithmetic-shift-left sign-bit (+ ebits mbits))
                        (bitwise-arithmetic-shift-left bexp mbits)
                        mant))))))

  (define (bytevector-ieee-single-ref bv k endian)
    (%ensure-endian "bytevector-ieee-single-ref" endian)
    (%check-range "bytevector-ieee-single-ref" bv k 4)
    (%decode-ieee (%read-uint bv k endian 4) 8 23 127))

  (define (bytevector-ieee-single-native-ref bv k)
    (bytevector-ieee-single-ref bv k 'little))

  (define (bytevector-ieee-single-set! bv k x endian)
    (%ensure-endian "bytevector-ieee-single-set!" endian)
    (if (not (real? x))
        (assertion-violation "bytevector-ieee-single-set!" "expected real number" x)
        (begin
          (%check-range "bytevector-ieee-single-set!" bv k 4)
          (%write-uint! bv k (%encode-ieee x 8 23 127 #x7fc00000) endian 4))))

  (define (bytevector-ieee-single-native-set! bv k x)
    (bytevector-ieee-single-set! bv k x 'little))

  (define (bytevector-ieee-double-ref bv k endian)
    (%ensure-endian "bytevector-ieee-double-ref" endian)
    (%check-range "bytevector-ieee-double-ref" bv k 8)
    (%decode-ieee (%read-uint bv k endian 8) 11 52 1023))

  (define (bytevector-ieee-double-native-ref bv k)
    (bytevector-ieee-double-ref bv k 'little))

  (define (bytevector-ieee-double-set! bv k x endian)
    (%ensure-endian "bytevector-ieee-double-set!" endian)
    (if (not (real? x))
        (assertion-violation "bytevector-ieee-double-set!" "expected real number" x)
        (begin
          (%check-range "bytevector-ieee-double-set!" bv k 8)
          (%write-uint! bv k (%encode-ieee x 11 52 1023 #x7ff8000000000000) endian 8))))

  (define (bytevector-ieee-double-native-set! bv k x)
    (bytevector-ieee-double-set! bv k x 'little))

  ;; UTF-8 / UTF-16 / UTF-32 conversions (R6RS §2.9)
  (define (string->utf8 str)
    (if (not (string? str))
        (assertion-violation "string->utf8" "expected string" str)
        (let* ((n (string-length str))
               (byte-count
                (let loop ((i 0) (acc 0))
                  (if (= i n)
                      acc
                      (let ((cp (char->integer (string-ref str i))))
                        (loop (+ i 1)
                              (+ acc (cond
                                       ((<= cp #x7f) 1)
                                       ((<= cp #x7ff) 2)
                                       ((<= cp #xffff) 3)
                                       (else 4))))))))
               (out (core:make-bytevector byte-count)))
          (let loop ((i 0) (j 0))
            (if (= i n)
                out
                (let ((cp (char->integer (string-ref str i))))
                  (cond
                    ((<= cp #x7f)
                     (core:bytevector-u8-set! out j cp)
                     (loop (+ i 1) (+ j 1)))
                    ((<= cp #x7ff)
                     (core:bytevector-u8-set! out j (+ #xc0 (div cp 64)))
                     (core:bytevector-u8-set! out (+ j 1) (+ #x80 (mod cp 64)))
                     (loop (+ i 1) (+ j 2)))
                    ((<= cp #xffff)
                     (core:bytevector-u8-set! out j (+ #xe0 (div cp 4096)))
                     (core:bytevector-u8-set! out (+ j 1) (+ #x80 (mod (div cp 64) 64)))
                     (core:bytevector-u8-set! out (+ j 2) (+ #x80 (mod cp 64)))
                     (loop (+ i 1) (+ j 3)))
                    (else
                     (core:bytevector-u8-set! out j (+ #xf0 (div cp 262144)))
                     (core:bytevector-u8-set! out (+ j 1) (+ #x80 (mod (div cp 4096) 64)))
                     (core:bytevector-u8-set! out (+ j 2) (+ #x80 (mod (div cp 64) 64)))
                     (core:bytevector-u8-set! out (+ j 3) (+ #x80 (mod cp 64)))
                     (loop (+ i 1) (+ j 4))))))))))

  (define (%utf8-cont? b) (and (>= b #x80) (<= b #xbf)))

  (define (utf8->string bv)
    (%ensure-bv "utf8->string" bv)
    (let ((end (core:bytevector-length bv))
          (fffd (integer->char #xfffd)))
      (let loop ((i 0) (acc '()))
        (if (>= i end)
            (list->string (reverse acc))
            (let ((b0 (core:bytevector-u8-ref bv i)))
              (cond
                ((<= b0 #x7f)
                 (loop (+ i 1) (cons (integer->char b0) acc)))
                ((and (>= b0 #xc2) (<= b0 #xdf))
                 (if (< (+ i 1) end)
                     (let ((b1 (core:bytevector-u8-ref bv (+ i 1))))
                       (if (%utf8-cont? b1)
                           (loop (+ i 2) (cons (integer->char (+ (* (- b0 #xc0) 64) (- b1 #x80))) acc))
                           (loop (+ i 1) (cons fffd acc))))
                     (loop (+ i 1) (cons fffd acc))))
                ((and (>= b0 #xe0) (<= b0 #xef))
                 (if (< (+ i 2) end)
                     (let ((b1 (core:bytevector-u8-ref bv (+ i 1)))
                           (b2 (core:bytevector-u8-ref bv (+ i 2))))
                       (let ((b1-ok (cond
                                      ((= b0 #xe0) (and (>= b1 #xa0) (<= b1 #xbf)))
                                      ((= b0 #xed) (and (>= b1 #x80) (<= b1 #x9f)))
                                      (else (%utf8-cont? b1)))))
                         (if (and b1-ok (%utf8-cont? b2))
                             (loop (+ i 3) (cons (integer->char (+ (* (- b0 #xe0) 4096)
                                                                   (* (- b1 #x80) 64)
                                                                   (- b2 #x80))) acc))
                             (if (and b1-ok (not (%utf8-cont? b2)))
                                 (loop (+ i 2) (cons fffd acc))
                                 (loop (+ i 1) (cons fffd acc))))))
                     (if (< (+ i 1) end)
                         (let* ((b1 (core:bytevector-u8-ref bv (+ i 1)))
                                (b1-ok (cond
                                         ((= b0 #xe0) (and (>= b1 #xa0) (<= b1 #xbf)))
                                         ((= b0 #xed) (and (>= b1 #x80) (<= b1 #x9f)))
                                         (else (%utf8-cont? b1)))))
                           (loop (+ i (if b1-ok 2 1)) (cons fffd acc)))
                         (loop (+ i 1) (cons fffd acc)))))
                ((and (>= b0 #xf0) (<= b0 #xf4))
                 (if (< (+ i 3) end)
                     (let ((b1 (core:bytevector-u8-ref bv (+ i 1)))
                           (b2 (core:bytevector-u8-ref bv (+ i 2)))
                           (b3 (core:bytevector-u8-ref bv (+ i 3))))
                       (let ((b1-ok (cond
                                      ((= b0 #xf0) (and (>= b1 #x90) (<= b1 #xbf)))
                                      ((= b0 #xf4) (and (>= b1 #x80) (<= b1 #x8f)))
                                      (else (%utf8-cont? b1)))))
                         (if (and b1-ok (%utf8-cont? b2) (%utf8-cont? b3))
                             (loop (+ i 4) (cons (integer->char (+ (* (- b0 #xf0) 262144)
                                                                   (* (- b1 #x80) 4096)
                                                                   (* (- b2 #x80) 64)
                                                                   (- b3 #x80))) acc))
                             (if (not b1-ok)
                                 (loop (+ i 1) (cons fffd acc))
                                 (if (not (%utf8-cont? b2))
                                     (loop (+ i 2) (cons fffd acc))
                                     (loop (+ i 3) (cons fffd acc)))))))
                     (if (< (+ i 1) end)
                         (let* ((b1 (core:bytevector-u8-ref bv (+ i 1)))
                                (b1-ok (cond
                                         ((= b0 #xf0) (and (>= b1 #x90) (<= b1 #xbf)))
                                         ((= b0 #xf4) (and (>= b1 #x80) (<= b1 #x8f)))
                                         (else (%utf8-cont? b1)))))
                           (if (not b1-ok)
                               (loop (+ i 1) (cons fffd acc))
                               (if (and (< (+ i 2) end) (%utf8-cont? (core:bytevector-u8-ref bv (+ i 2))))
                                   (loop (+ i 3) (cons fffd acc))
                                   (loop (+ i 2) (cons fffd acc)))))
                         (loop (+ i 1) (cons fffd acc)))))
                (else
                 (loop (+ i 1) (cons fffd acc)))))))))

  (define string->utf16
    (case-lambda
      ((str) (string->utf16 str 'big))
      ((str endian)
       (%ensure-endian "string->utf16" endian)
       (if (not (string? str))
           (assertion-violation "string->utf16" "expected string" str)
           (let* ((n (string-length str))
                  (byte-count
                   (let loop ((i 0) (acc 0))
                     (if (= i n)
                         acc
                         (let ((cp (char->integer (string-ref str i))))
                           (loop (+ i 1) (+ acc (if (< cp #x10000) 2 4)))))))
                  (out (core:make-bytevector byte-count))
                  (put16 (lambda (idx u)
                           (let ((hi (div u 256))
                                 (lo (mod u 256)))
                             (if (eq? endian 'big)
                                 (begin
                                   (core:bytevector-u8-set! out idx hi)
                                   (core:bytevector-u8-set! out (+ idx 1) lo))
                                 (begin
                                   (core:bytevector-u8-set! out idx lo)
                                   (core:bytevector-u8-set! out (+ idx 1) hi)))))))
             (let loop ((i 0) (j 0))
               (if (= i n)
                   out
                   (let ((cp (char->integer (string-ref str i))))
                     (if (< cp #x10000)
                         (begin
                           (put16 j cp)
                           (loop (+ i 1) (+ j 2)))
                         (let ((v (- cp #x10000)))
                           (put16 j (+ #xd800 (div v 1024)))
                           (put16 (+ j 2) (+ #xdc00 (mod v 1024)))
                           (loop (+ i 1) (+ j 4))))))))))))

  (define utf16->string
    (case-lambda
      ((bv endian) (utf16->string bv endian #f))
      ((bv endian endianness-mandatory?)
       (%ensure-bv "utf16->string" bv)
       (%ensure-endian "utf16->string" endian)
       (let ((n (core:bytevector-length bv))
             (fffd (integer->char #xfffd)))
         (let-values (((eff-end start)
                       (if (or endianness-mandatory? (< n 2))
                           (values endian 0)
                           (let ((b0 (core:bytevector-u8-ref bv 0))
                                 (b1 (core:bytevector-u8-ref bv 1)))
                             (cond
                               ((and (= b0 #xfe) (= b1 #xff)) (values 'big 2))
                               ((and (= b0 #xff) (= b1 #xfe)) (values 'little 2))
                               (else (values endian 0)))))))
           (let ((read16 (lambda (i)
                           (let ((b0 (core:bytevector-u8-ref bv i))
                                 (b1 (core:bytevector-u8-ref bv (+ i 1))))
                             (if (eq? eff-end 'big)
                                 (+ (* b0 256) b1)
                                 (+ b0 (* b1 256)))))))
             (let loop ((i start) (acc '()))
               (cond
                 ((>= i n) (list->string (reverse acc)))
                 ((>= (+ i 1) n) (list->string (reverse (cons fffd acc))))
                 (else
                  (let ((u (read16 i)))
                    (cond
                      ((and (>= u #xd800) (<= u #xdbff))
                       (if (< (+ i 3) n)
                           (let ((u2 (read16 (+ i 2))))
                             (if (and (>= u2 #xdc00) (<= u2 #xdfff))
                                 (let ((cp (+ #x10000
                                              (* (- u #xd800) 1024)
                                              (- u2 #xdc00))))
                                   (loop (+ i 4) (cons (integer->char cp) acc)))
                                 (loop (+ i 2) (cons fffd acc))))
                           (loop (+ i 2) (cons fffd acc))))
                      ((and (>= u #xdc00) (<= u #xdfff))
                       (loop (+ i 2) (cons fffd acc)))
                      (else
                       (loop (+ i 2) (cons (integer->char u) acc))))))))))))))

  (define string->utf32
    (case-lambda
      ((str) (string->utf32 str 'big))
      ((str endian)
       (%ensure-endian "string->utf32" endian)
       (if (not (string? str))
           (assertion-violation "string->utf32" "expected string" str)
           (let* ((n (string-length str))
                  (out (core:make-bytevector (* n 4))))
             (let loop ((i 0))
               (if (= i n)
                   out
                   (let* ((cp (char->integer (string-ref str i)))
                          (b0 (mod (div cp 16777216) 256))
                          (b1 (mod (div cp 65536) 256))
                          (b2 (mod (div cp 256) 256))
                          (b3 (mod cp 256))
                          (off (* i 4)))
                     (if (eq? endian 'big)
                         (begin
                           (core:bytevector-u8-set! out off b0)
                           (core:bytevector-u8-set! out (+ off 1) b1)
                           (core:bytevector-u8-set! out (+ off 2) b2)
                           (core:bytevector-u8-set! out (+ off 3) b3))
                         (begin
                           (core:bytevector-u8-set! out off b3)
                           (core:bytevector-u8-set! out (+ off 1) b2)
                           (core:bytevector-u8-set! out (+ off 2) b1)
                           (core:bytevector-u8-set! out (+ off 3) b0)))
                     (loop (+ i 1))))))))))

  (define utf32->string
    (case-lambda
      ((bv endian) (utf32->string bv endian #f))
      ((bv endian endianness-mandatory?)
       (%ensure-bv "utf32->string" bv)
       (%ensure-endian "utf32->string" endian)
       (let ((n (core:bytevector-length bv))
             (fffd (integer->char #xfffd)))
         (let-values (((eff-end start)
                       (if (or endianness-mandatory? (< n 4))
                           (values endian 0)
                           (let ((b0 (core:bytevector-u8-ref bv 0))
                                 (b1 (core:bytevector-u8-ref bv 1))
                                 (b2 (core:bytevector-u8-ref bv 2))
                                 (b3 (core:bytevector-u8-ref bv 3)))
                             (cond
                               ((and (= b0 0) (= b1 0) (= b2 #xfe) (= b3 #xff)) (values 'big 4))
                               ((and (= b0 #xff) (= b1 #xfe) (= b2 0) (= b3 0)) (values 'little 4))
                               (else (values endian 0)))))))
           (let ((read32 (lambda (i)
                           (let ((b0 (core:bytevector-u8-ref bv i))
                                 (b1 (core:bytevector-u8-ref bv (+ i 1)))
                                 (b2 (core:bytevector-u8-ref bv (+ i 2)))
                                 (b3 (core:bytevector-u8-ref bv (+ i 3))))
                             (if (eq? eff-end 'big)
                                 (+ (* (+ (* (+ (* b0 256) b1) 256) b2) 256) b3)
                                 (+ (* (+ (* (+ (* b3 256) b2) 256) b1) 256) b0))))))
             (let loop ((i start) (acc '()))
               (cond
                 ((>= i n) (list->string (reverse acc)))
                 ((>= (+ i 3) n) (list->string (reverse (cons fffd acc))))
                 (else
                  (let* ((cp (read32 i))
                         (ch (if (and (>= cp 0) (<= cp #x10ffff)
                                      (not (and (>= cp #xd800) (<= cp #xdfff))))
                                 (integer->char cp)
                                 fffd)))
                    (loop (+ i 4) (cons ch acc)))))))))))))
