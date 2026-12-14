#!r6rs
(library (rnrs hashtables (6))
  (export
    make-eq-hashtable make-eqv-hashtable make-hashtable
    hashtable? hashtable-size
    hashtable-ref hashtable-set! hashtable-delete!
    hashtable-contains? hashtable-update!
    hashtable-copy hashtable-clear!
    hashtable-keys hashtable-entries
    hashtable-equivalence-function hashtable-hash-function
    hashtable-mutable?
    equal-hash string-hash string-ci-hash symbol-hash)

  (import
    (rnrs base (6))
    (rnrs control (6))
    (rnrs unicode (6))
    (rnrs bytevectors (6))
    (rnrs records syntactic (6)))

  (define *hash-mod* 536870911)

  (define (%mix h v)
    (mod (+ (* (mod h 1048576) 33)
            (mod v *hash-mod*)
            17)
         *hash-mod*))

  (define (string-hash s)
    (unless (string? s)
      (assertion-violation 'string-hash "expected string" s))
    (let ((n (string-length s)))
      (let lp ((i 0) (h 5381))
        (if (= i n)
            h
            (lp (+ i 1) (%mix h (char->integer (string-ref s i))))))))

  (define (string-ci-hash s)
    (unless (string? s)
      (assertion-violation 'string-ci-hash "expected string" s))
    (string-hash (string-foldcase s)))

  (define (symbol-hash sym)
    (unless (symbol? sym)
      (assertion-violation 'symbol-hash "expected symbol" sym))
    (string-hash (symbol->string sym)))

  (define (%hash-real x)
    (cond
      ((nan? x) 999983)
      ((infinite? x) (if (positive? x) 999979 999961))
      ((and (inexact? x) (zero? x))
       (if (< (/ 1.0 x) 0.0) 999953 999931))
      ((exact? x)
       (let* ((num (numerator x))
              (den (denominator x))
              (sgn (if (negative? num) 1 0))
              (anum (abs num))
              (h (mod (+ (* (mod anum *hash-mod*) 131)
                         (mod den *hash-mod*)
                         sgn)
                      *hash-mod*)))
         (%mix h 701)))
      (else
       (let* ((ex (exact x))
              (num (numerator ex))
              (den (denominator ex))
              (sgn (if (negative? num) 1 0))
              (anum (abs num))
              (h (mod (+ (* (mod anum *hash-mod*) 137)
                         (mod den *hash-mod*)
                         sgn)
                      *hash-mod*)))
         (%mix h 709)))))

  (define (%hash-number x)
    (if (real? x)
        (%hash-real x)
        (%mix (%hash-real (real-part x)) (%hash-real (imag-part x)))))

  (define (%hash-bytevector bv)
    (let* ((n (bytevector-length bv))
           (limit (min n 64)))
      (let lp ((i 0) (h (%mix 811 n)))
        (if (= i limit)
            h
            (lp (+ i 1) (%mix h (bytevector-u8-ref bv i)))))))

  (define (%equal-hash-go x fuel)
    (if (<= fuel 0)
        17
        (cond
          ((boolean? x) (if x 101 103))
          ((null? x) 107)
          ((char? x) (mod (+ 200 (char->integer x)) *hash-mod*))
          ((symbol? x) (symbol-hash x))
          ((string? x) (string-hash x))
          ((bytevector? x) (%hash-bytevector x))
          ((number? x) (%hash-number x))
          ((pair? x)
           (let ((h1 (%equal-hash-go (car x) (- fuel 1)))
                 (h2 (%equal-hash-go (cdr x) (- fuel 1))))
             (%mix (%mix 503 h1) h2)))
          ((vector? x)
           (let* ((n (vector-length x))
                  (sub-fuel (max 1 (div (- fuel 1) (max 1 (min n 8)))))
                  (limit (min n 32)))
             (let lp ((i 0) (h (%mix 509 n)))
               (if (= i limit)
                   h
                   (lp (+ i 1) (%mix h (%equal-hash-go (vector-ref x i) sub-fuel)))))))
          ((procedure? x) 401)
          (else 419))))

  (define (equal-hash obj)
    (%equal-hash-go obj 32))

  (define (%eqv-hash obj)
    (cond
      ((boolean? obj) (if obj 101 103))
      ((null? obj) 107)
      ((char? obj) (mod (+ 200 (char->integer obj)) *hash-mod*))
      ((symbol? obj) (symbol-hash obj))
      ((number? obj) (%hash-number obj))
      ((pair? obj) 307)
      ((vector? obj) 311)
      ((string? obj) 313)
      ((bytevector? obj) 317)
      ((procedure? obj) 331)
      (else 337)))

  (define-record-type (%hashtable %make-ht hashtable?)
    (fields
      (immutable equiv %ht-equiv)
      (immutable user-hash %ht-user-hash)
      (immutable hash-fn %ht-hash-fn)
      (immutable mutable? %ht-mutable?)
      (mutable size %ht-size %ht-size-set!)
      (mutable buckets %ht-buckets %ht-buckets-set!)))

  (define (%check-capacity who k)
    (unless (and (integer? k) (exact? k) (>= k 0))
      (assertion-violation who "expected exact non-negative integer capacity" k))
    (let lp ((cap 16))
      (if (>= cap k) cap (lp (* cap 2)))))

  (define (%check-ht who ht)
    (unless (hashtable? ht)
      (assertion-violation who "expected hashtable" ht)))

  (define (%check-mutable who ht)
    (%check-ht who ht)
    (unless (%ht-mutable? ht)
      (assertion-violation who "hashtable is immutable" ht)))

  (define (%call-hash who ht key)
    (let ((h ((%ht-hash-fn ht) key)))
      (unless (and (integer? h) (exact? h) (>= h 0))
        (assertion-violation who "hash function must return exact non-negative integer" h))
      h))

  (define (%bucket-idx h len)
    (mod h len))

  (define (%resize! ht new-cap)
    (let ((old (%ht-buckets ht))
          (nb (make-vector new-cap '())))
      (let ((old-len (vector-length old)))
        (let lp-i ((i 0))
          (when (< i old-len)
            (let lp-e ((entries (vector-ref old i)))
              (when (pair? entries)
                  (let ((e (car entries)))
                    (let* ((idx (%bucket-idx (vector-ref e 2) new-cap)))
                      (vector-set! nb idx (cons e (vector-ref nb idx))))
                    (lp-e (cdr entries)))))
            (lp-i (+ i 1)))))
      (%ht-buckets-set! ht nb)))

  (define make-eq-hashtable
    (case-lambda
      (() (make-eq-hashtable 16))
      ((k)
       (let ((cap (%check-capacity 'make-eq-hashtable k)))
         (%make-ht eq? #f %eqv-hash #t 0 (make-vector cap '()))))))

  (define make-eqv-hashtable
    (case-lambda
      (() (make-eqv-hashtable 16))
      ((k)
       (let ((cap (%check-capacity 'make-eqv-hashtable k)))
         (%make-ht eqv? #f %eqv-hash #t 0 (make-vector cap '()))))))

  (define make-hashtable
    (case-lambda
      ((hash-fn equiv)
       (make-hashtable hash-fn equiv 16))
      ((hash-fn equiv k)
       (unless (procedure? hash-fn)
         (assertion-violation 'make-hashtable "expected hash procedure" hash-fn))
       (unless (procedure? equiv)
         (assertion-violation 'make-hashtable "expected equivalence procedure" equiv))
       (let ((cap (%check-capacity 'make-hashtable k)))
         (%make-ht equiv hash-fn hash-fn #t 0 (make-vector cap '()))))))

  (define (hashtable-size ht)
    (%check-ht 'hashtable-size ht)
    (%ht-size ht))

  (define (hashtable-equivalence-function ht)
    (%check-ht 'hashtable-equivalence-function ht)
    (%ht-equiv ht))

  (define (hashtable-hash-function ht)
    (%check-ht 'hashtable-hash-function ht)
    (%ht-user-hash ht))

  (define (hashtable-mutable? ht)
    (%check-ht 'hashtable-mutable? ht)
    (%ht-mutable? ht))

  ;; Entry representation: #(key val cached-hash)
  (define (%find-entry who ht key)
    (let* ((h (%call-hash who ht key))
           (buckets (%ht-buckets ht))
           (idx (%bucket-idx h (vector-length buckets)))
           (equiv (%ht-equiv ht)))
      (let lp ((entries (vector-ref buckets idx)))
        (cond
          ((null? entries) (values #f h))
          ((let ((e (car entries)))
             (equiv key (vector-ref e 0)))
           (values (car entries) h))
          (else (lp (cdr entries)))))))

  (define (hashtable-ref ht key default)
    (%check-ht 'hashtable-ref ht)
    (let-values (((entry _h) (%find-entry 'hashtable-ref ht key)))
      (if entry (vector-ref entry 1) default)))

  (define (hashtable-contains? ht key)
    (%check-ht 'hashtable-contains? ht)
    (let-values (((entry _h) (%find-entry 'hashtable-contains? ht key)))
      (if entry #t #f)))

  (define (hashtable-set! ht key obj)
    (%check-mutable 'hashtable-set! ht)
    (let-values (((entry h) (%find-entry 'hashtable-set! ht key)))
      (if entry
          (vector-set! entry 1 obj)
          (let* ((buckets (%ht-buckets ht))
                 (len (vector-length buckets))
                 (idx (%bucket-idx h len)))
            (vector-set! buckets idx (cons (vector key obj h) (vector-ref buckets idx)))
            (let ((sz (+ (%ht-size ht) 1)))
              (%ht-size-set! ht sz)
              (when (>= (* sz 4) (* len 3))
                (%resize! ht (* len 2))))))))

  (define (hashtable-delete! ht key)
    (%check-mutable 'hashtable-delete! ht)
    (let* ((h (%call-hash 'hashtable-delete! ht key))
           (buckets (%ht-buckets ht))
           (idx (%bucket-idx h (vector-length buckets)))
           (equiv (%ht-equiv ht)))
      (let lp ((entries (vector-ref buckets idx)) (rev-kept '()) (deleted? #f))
        (cond
          ((null? entries)
           (when deleted?
             (vector-set! buckets idx (reverse rev-kept))
             (%ht-size-set! ht (- (%ht-size ht) 1))))
          ((and (not deleted?) (equiv key (vector-ref (car entries) 0)))
           (lp (cdr entries) rev-kept #t))
          (else
           (lp (cdr entries) (cons (car entries) rev-kept) deleted?))))))

  (define (hashtable-update! ht key proc default)
    (%check-mutable 'hashtable-update! ht)
    (unless (procedure? proc)
      (assertion-violation 'hashtable-update! "expected procedure" proc))
    (let* ((cur (hashtable-ref ht key default))
           (new-val (proc cur)))
      (hashtable-set! ht key new-val)))

  (define hashtable-copy
    (case-lambda
      ((ht) (hashtable-copy ht #f))
      ((ht mutable)
       (%check-ht 'hashtable-copy ht)
       (let* ((src (%ht-buckets ht))
              (len (vector-length src))
              (dst (make-vector len '())))
         (let lp-i ((i 0))
           (when (< i len)
             (vector-set! dst i
               (map (lambda (e) (vector (vector-ref e 0) (vector-ref e 1) (vector-ref e 2)))
                    (vector-ref src i)))
             (lp-i (+ i 1))))
         (%make-ht (%ht-equiv ht)
                   (%ht-user-hash ht)
                   (%ht-hash-fn ht)
                   (if mutable #t #f)
                   (%ht-size ht)
                   dst)))))

  (define hashtable-clear!
    (case-lambda
      ((ht)
       (%check-mutable 'hashtable-clear! ht)
       (%ht-buckets-set! ht (make-vector 16 '()))
       (%ht-size-set! ht 0))
      ((ht k)
       (%check-mutable 'hashtable-clear! ht)
       (let ((cap (%check-capacity 'hashtable-clear! k)))
         (%ht-buckets-set! ht (make-vector cap '()))
         (%ht-size-set! ht 0)))))

  (define (hashtable-keys ht)
    (%check-ht 'hashtable-keys ht)
    (let* ((sz (%ht-size ht))
           (keys (make-vector sz))
           (buckets (%ht-buckets ht))
           (len (vector-length buckets)))
      (let lp-i ((i 0) (pos 0))
        (if (= i len)
            keys
            (let lp-e ((es (vector-ref buckets i)) (pos pos))
              (if (null? es)
                  (lp-i (+ i 1) pos)
                  (begin
                    (vector-set! keys pos (vector-ref (car es) 0))
                    (lp-e (cdr es) (+ pos 1)))))))))

  (define (hashtable-entries ht)
    (%check-ht 'hashtable-entries ht)
    (let* ((sz (%ht-size ht))
           (keys (make-vector sz))
           (vals (make-vector sz))
           (buckets (%ht-buckets ht))
           (len (vector-length buckets)))
      (let lp-i ((i 0) (pos 0))
        (if (= i len)
            (values keys vals)
            (let lp-e ((es (vector-ref buckets i)) (pos pos))
              (if (null? es)
                  (lp-i (+ i 1) pos)
                  (let ((e (car es)))
                    (vector-set! keys pos (vector-ref e 0))
                    (vector-set! vals pos (vector-ref e 1))
                    (lp-e (cdr es) (+ pos 1)))))))))
)
