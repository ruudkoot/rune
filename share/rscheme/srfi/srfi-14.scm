;;; SRFI-14: Character-Set Library
;;; Expects:
;;;   %srfi-error, %make-cs, char-set?, %cs-vec, %cs-set-vec!
;;;   and srfi-14-data.scm range vectors loaded beforehand.

(define (%cs-check who x)
  (if (char-set? x)
      x
      (%srfi-error "expected char-set" who x)))

(define (%char-check who x)
  (if (char? x)
      x
      (%srfi-error "expected char" who x)))

(define (%int-check who x)
  (if (and (integer? x) (exact? x))
      x
      (%srfi-error "expected exact integer" who x)))

;; Binary search in even-length range vector #(lo0 hi0 lo1 hi1 ...)
(define (%ranges-contains? vec cp)
  (let ((n (vector-length vec)))
    (let loop ((lo 0) (hi (- (quotient n 2) 1)))
      (if (> lo hi)
          #f
          (let* ((mid (quotient (+ lo hi) 2))
                 (idx (* mid 2))
                 (a (vector-ref vec idx))
                 (b (vector-ref vec (+ idx 1))))
            (cond
              ((< cp a) (loop lo (- mid 1)))
              ((> cp b) (loop (+ mid 1) hi))
              (else #t)))))))

(define (%ranges-count vec)
  (let ((n (vector-length vec)))
    (let loop ((i 0) (acc 0))
      (if (= i n)
          acc
          (loop (+ i 2)
                (+ acc (- (vector-ref vec (+ i 1)) (vector-ref vec i)) 1))))))

(define (%ranges-equal? v1 v2)
  (let ((n (vector-length v1)))
    (and (= n (vector-length v2))
         (let loop ((i 0))
           (or (= i n)
               (and (= (vector-ref v1 i) (vector-ref v2 i))
                    (loop (+ i 1))))))))

;; Is v1 a subset of v2?
(define (%ranges-subset? v1 v2)
  (let ((n1 (vector-length v1))
        (n2 (vector-length v2)))
    (let loop ((i 0) (j 0))
      (cond
        ((= i n1) #t)
        ((= j n2) #f)
        (else
         (let ((a1 (vector-ref v1 i))
               (b1 (vector-ref v1 (+ i 1)))
               (a2 (vector-ref v2 j))
               (b2 (vector-ref v2 (+ j 1))))
           (cond
             ((< b1 a2) #f)
             ((> a1 b2) (loop i (+ j 2)))
             ((< a1 a2) #f)
             ((<= b1 b2) (loop (+ i 2) j))
             (else #f))))))))

;; Normalize reversed list of (hi . lo) pairs into merged non-adjacent ascending vector.
;; Note: because inputs never contain surrogates (#xD800..#xDFFF),
;; #xD7FF + 1 = #xD800 < #xE000, so #xD7FF and #xE000 will never be merged!
(define (%rev-pairs->vec rev-pairs)
  (if (null? rev-pairs)
      '#()
      (let ((pairs (reverse rev-pairs)))
        (let loop ((rest (cdr pairs))
                   (cur-lo (caar pairs))
                   (cur-hi (cdar pairs))
                   (merged '()))
          (if (null? rest)
              (let* ((final (cons (cons cur-lo cur-hi) merged))
                     (cnt (length final))
                     (v (make-vector (* cnt 2) 0)))
                (let fill ((xs final) (idx (- (* cnt 2) 2)))
                  (if (null? xs)
                      v
                      (begin
                        (vector-set! v idx (caar xs))
                        (vector-set! v (+ idx 1) (cdar xs))
                        (fill (cdr xs) (- idx 2))))))
              (let ((lo (caar rest))
                    (hi (cdar rest)))
                (if (<= lo (+ cur-hi 1))
                    (loop (cdr rest) cur-lo (if (> hi cur-hi) hi cur-hi) merged)
                    (loop (cdr rest) lo hi (cons (cons cur-lo cur-hi) merged)))))))))

(define (%ranges-union v1 v2)
  (let ((n1 (vector-length v1))
        (n2 (vector-length v2)))
    (let loop ((i 0) (j 0) (acc '()))
      (cond
        ((and (= i n1) (= j n2)) (%rev-pairs->vec acc))
        ((= i n1)
         (loop i (+ j 2) (cons (cons (vector-ref v2 j) (vector-ref v2 (+ j 1))) acc)))
        ((= j n2)
         (loop (+ i 2) j (cons (cons (vector-ref v1 i) (vector-ref v1 (+ i 1))) acc)))
        (else
         (let ((a1 (vector-ref v1 i))
               (b1 (vector-ref v1 (+ i 1)))
               (a2 (vector-ref v2 j))
               (b2 (vector-ref v2 (+ j 1))))
           (if (<= a1 a2)
               (loop (+ i 2) j (cons (cons a1 b1) acc))
               (loop i (+ j 2) (cons (cons a2 b2) acc)))))))))

(define (%ranges-intersection v1 v2)
  (let ((n1 (vector-length v1))
        (n2 (vector-length v2)))
    (let loop ((i 0) (j 0) (acc '()))
      (if (or (= i n1) (= j n2))
          (%rev-pairs->vec acc)
          (let ((a1 (vector-ref v1 i))
                (b1 (vector-ref v1 (+ i 1)))
                (a2 (vector-ref v2 j))
                (b2 (vector-ref v2 (+ j 1))))
            (let ((lo (if (> a1 a2) a1 a2))
                  (hi (if (< b1 b2) b1 b2)))
              (let ((acc2 (if (<= lo hi) (cons (cons lo hi) acc) acc)))
                (if (< b1 b2)
                    (loop (+ i 2) j acc2)
                    (loop i (+ j 2) acc2)))))))))

(define (%ranges-difference v1 v2)
  (let ((n1 (vector-length v1))
        (n2 (vector-length v2)))
    (if (= n1 0)
        '#()
        (let loop ((i 0) (j 0) (cur-a (vector-ref v1 0)) (cur-b (vector-ref v1 1)) (acc '()))
          (if (= j n2)
              (let tail ((k (+ i 2)) (acc2 (cons (cons cur-a cur-b) acc)))
                (if (= k n1)
                    (%rev-pairs->vec acc2)
                    (tail (+ k 2)
                          (cons (cons (vector-ref v1 k) (vector-ref v1 (+ k 1))) acc2))))
              (let ((a2 (vector-ref v2 j))
                    (b2 (vector-ref v2 (+ j 1))))
                (cond
                  ((< b2 cur-a)
                   (loop i (+ j 2) cur-a cur-b acc))
                  ((> a2 cur-b)
                   (let ((acc2 (cons (cons cur-a cur-b) acc))
                         (ni (+ i 2)))
                     (if (= ni n1)
                         (%rev-pairs->vec acc2)
                         (loop ni j (vector-ref v1 ni) (vector-ref v1 (+ ni 1)) acc2))))
                  (else
                   (let ((acc2 (if (< cur-a a2)
                                   (cons (cons cur-a (- a2 1)) acc)
                                   acc)))
                     (if (> cur-b b2)
                         (loop i (+ j 2) (+ b2 1) cur-b acc2)
                         (let ((ni (+ i 2)))
                           (if (= ni n1)
                               (%rev-pairs->vec acc2)
                               (loop ni j (vector-ref v1 ni) (vector-ref v1 (+ ni 1)) acc2)))))))))))))

(define %full-scalar-vec '#(0 #xD7FF #xE000 #x10FFFF))

(define (%ranges-complement v)
  (%ranges-difference %full-scalar-vec v))

(define (%ranges-xor v1 v2)
  (%ranges-union (%ranges-difference v1 v2)
                 (%ranges-difference v2 v1)))

;; Build sorted deduplicated range vector from a list of exact scalar code points (no surrogates)
(define (%cps->vec cps)
  (if (null? cps)
      '#()
      (let* ((sorted (%sort-ints cps))
             (len (length sorted))
             (acc '()))
        (let loop ((xs (cdr sorted)) (lo (car sorted)) (hi (car sorted)) (res '()))
          (if (null? xs)
              (%rev-pairs->vec (cons (cons lo hi) res))
              (let ((x (car xs)))
                (cond
                  ((= x hi) (loop (cdr xs) lo hi res))
                  ((= x (+ hi 1)) (loop (cdr xs) lo x res))
                  (else (loop (cdr xs) x x (cons (cons lo hi) res))))))))))

;; Bottom-up merge sort for small/medium integer lists
(define (%sort-ints xs)
  (define (merge a b)
    (let lp ((a a) (b b) (acc '()))
      (cond
        ((null? a) (append (reverse acc) b))
        ((null? b) (append (reverse acc) a))
        ((<= (car a) (car b)) (lp (cdr a) b (cons (car a) acc)))
        (else (lp a (cdr b) (cons (car b) acc))))))
  (define (runs xs)
    (if (null? xs)
        '()
        (if (null? (cdr xs))
            (list xs)
            (let lp ((xs xs) (acc '()))
              (cond
                ((null? xs) (reverse acc))
                ((null? (cdr xs)) (reverse (cons xs acc)))
                ((<= (car xs) (cadr xs))
                 (lp (cddr xs) (cons (list (car xs) (cadr xs)) acc)))
                (else
                 (lp (cddr xs) (cons (list (cadr xs) (car xs)) acc))))))))
  (define (step rs)
    (cond
      ((null? rs) '())
      ((null? (cdr rs)) rs)
      (else (cons (merge (car rs) (cadr rs)) (step (cddr rs))))))
  (let lp ((rs (runs xs)))
    (cond
      ((null? rs) '())
      ((null? (cdr rs)) (car rs))
      (else (lp (step rs))))))

;; Clamp/split [lo, hi] (inclusive) excluding surrogates #xD800..#xDFFF
(define (%split-scalar-range lo hi)
  (cond
    ((> lo hi) '())
    ((or (< hi #xD800) (> lo #xDFFF))
     (list (cons lo hi)))
    (else
     (let ((p1 (if (< lo #xD800) (list (cons lo #xD7FF)) '()))
           (p2 (if (> hi #xDFFF) (list (cons #xE000 hi)) '())))
       (append p1 p2)))))

;;; ---- Public SRFI-14 Procedures ----

(define (char-set= . sets)
  (if (or (null? sets) (null? (cdr sets)))
      (begin
        (for-each (lambda (cs) (%cs-check 'char-set= cs)) sets)
        #t)
      (let ((v0 (%cs-vec (%cs-check 'char-set= (car sets)))))
        (let loop ((rest (cdr sets)))
          (or (null? rest)
              (let ((vi (%cs-vec (%cs-check 'char-set= (car rest)))))
                (and (%ranges-equal? v0 vi)
                     (loop (cdr rest)))))))))

(define (char-set<= . sets)
  (if (or (null? sets) (null? (cdr sets)))
      (begin
        (for-each (lambda (cs) (%cs-check 'char-set<= cs)) sets)
        #t)
      (let loop ((prev (%cs-vec (%cs-check 'char-set<= (car sets))))
                 (rest (cdr sets)))
        (or (null? rest)
            (let ((next (%cs-vec (%cs-check 'char-set<= (car rest)))))
              (and (%ranges-subset? prev next)
                   (loop next (cdr rest))))))))

(define char-set-hash
  (case-lambda
    ((cs) (char-set-hash cs 536870912))
    ((cs bound)
     (%cs-check 'char-set-hash cs)
     (%int-check 'char-set-hash bound)
     (when (< bound 0)
       (%srfi-error "bound must be non-negative" 'char-set-hash bound))
     (let* ((b (if (= bound 0) 536870912 bound))
            (vec (%cs-vec cs))
            (n (vector-length vec)))
       (let loop ((i 0) (h 0))
         (if (= i n)
             (modulo h b)
             (loop (+ i 1)
                   (modulo (+ (* h 131) (vector-ref vec i) 1) 536870911))))))))

;; Cursor operations: cursor is (range-idx . cp) or #f at end
(define (char-set-cursor cs)
  (%cs-check 'char-set-cursor cs)
  (let ((vec (%cs-vec cs)))
    (if (= (vector-length vec) 0)
        #f
        (cons 0 (vector-ref vec 0)))))

(define (end-of-char-set? cursor)
  (not cursor))

(define (char-set-ref cs cursor)
  (%cs-check 'char-set-ref cs)
  (if (not cursor)
      (%srfi-error "char-set-ref on end cursor" 'char-set-ref cursor)
      (integer->char (cdr cursor))))

(define (char-set-cursor-next cs cursor)
  (%cs-check 'char-set-cursor-next cs)
  (if (not cursor)
      (%srfi-error "char-set-cursor-next on end cursor" 'char-set-cursor-next cursor)
      (let* ((vec (%cs-vec cs))
             (idx (car cursor))
             (cp (cdr cursor))
             (hi (vector-ref vec (+ idx 1))))
        (if (< cp hi)
            (cons idx (+ cp 1))
            (let ((next-idx (+ idx 2)))
              (if (< next-idx (vector-length vec))
                  (cons next-idx (vector-ref vec next-idx))
                  #f))))))

(define (char-set-fold kons knil cs)
  (%cs-check 'char-set-fold cs)
  (let* ((vec (%cs-vec cs))
         (n (vector-length vec)))
    (let rloop ((i 0) (acc knil))
      (if (= i n)
          acc
          (let ((hi (vector-ref vec (+ i 1))))
            (let cloop ((cp (vector-ref vec i)) (acc acc))
              (if (> cp hi)
                  (rloop (+ i 2) acc)
                  (cloop (+ cp 1) (kons (integer->char cp) acc)))))))))

(define (char-set-for-each proc cs)
  (%cs-check 'char-set-for-each cs)
  (let* ((vec (%cs-vec cs))
         (n (vector-length vec)))
    (let rloop ((i 0))
      (when (< i n)
        (let ((hi (vector-ref vec (+ i 1))))
          (let cloop ((cp (vector-ref vec i)))
            (if (> cp hi)
                (rloop (+ i 2))
                (begin
                  (proc (integer->char cp))
                  (cloop (+ cp 1))))))))))

(define (char-set-map proc cs)
  (%cs-check 'char-set-map cs)
  (let* ((vec (%cs-vec cs))
         (n (vector-length vec)))
    (let rloop ((i 0) (cps '()))
      (if (= i n)
          (%make-cs (%cps->vec cps))
          (let ((hi (vector-ref vec (+ i 1))))
            (let cloop ((cp (vector-ref vec i)) (cps cps))
              (if (> cp hi)
                  (rloop (+ i 2) cps)
                  (let ((c (proc (integer->char cp))))
                    (%char-check 'char-set-map c)
                    (cloop (+ cp 1) (cons (char->integer c) cps))))))))))

(define char-set-unfold
  (case-lambda
    ((p f g seed)
     (char-set-unfold p f g seed char-set:empty))
    ((p f g seed base-cs)
     (%cs-check 'char-set-unfold base-cs)
     (let loop ((s seed) (cps '()))
       (if (p s)
           (%make-cs (%ranges-union (%cs-vec base-cs) (%cps->vec cps)))
           (let ((c (f s)))
             (%char-check 'char-set-unfold c)
             (loop (g s) (cons (char->integer c) cps))))))))

(define (char-set-unfold! p f g seed base-cs)
  (%cs-check 'char-set-unfold! base-cs)
  (let loop ((s seed) (cps '()))
    (if (p s)
        (begin
          (%cs-set-vec! base-cs (%ranges-union (%cs-vec base-cs) (%cps->vec cps)))
          base-cs)
        (let ((c (f s)))
          (%char-check 'char-set-unfold! c)
          (loop (g s) (cons (char->integer c) cps))))))

(define (char-set-copy cs)
  (%cs-check 'char-set-copy cs)
  (%make-cs (%cs-vec cs)))

(define (char-set . chars)
  (%make-cs (%cps->vec (map (lambda (c) (char->integer (%char-check 'char-set c))) chars))))

(define list->char-set
  (case-lambda
    ((chars) (%make-cs (%cps->vec (map (lambda (c) (char->integer (%char-check 'list->char-set c))) chars))))
    ((chars base-cs)
     (%cs-check 'list->char-set base-cs)
     (let ((v (%cps->vec (map (lambda (c) (char->integer (%char-check 'list->char-set c))) chars))))
       (%make-cs (%ranges-union (%cs-vec base-cs) v))))))

(define (list->char-set! chars base-cs)
  (%cs-check 'list->char-set! base-cs)
  (let ((v (%cps->vec (map (lambda (c) (char->integer (%char-check 'list->char-set! c))) chars))))
    (%cs-set-vec! base-cs (%ranges-union (%cs-vec base-cs) v))
    base-cs))

(define (%string->cps who s)
  (unless (string? s) (%srfi-error "expected string" who s))
  (let ((len (string-length s)))
    (let loop ((i 0) (cps '()))
      (if (= i len)
          cps
          (loop (+ i 1) (cons (char->integer (string-ref s i)) cps))))))

(define string->char-set
  (case-lambda
    ((s) (%make-cs (%cps->vec (%string->cps 'string->char-set s))))
    ((s base-cs)
     (%cs-check 'string->char-set base-cs)
     (%make-cs (%ranges-union (%cs-vec base-cs)
                              (%cps->vec (%string->cps 'string->char-set s)))))))

(define (string->char-set! s base-cs)
  (%cs-check 'string->char-set! base-cs)
  (%cs-set-vec! base-cs (%ranges-union (%cs-vec base-cs)
                                        (%cps->vec (%string->cps 'string->char-set! s))))
  base-cs)

(define (%filter-vec pred cs)
  (let* ((vec (%cs-vec cs))
         (n (vector-length vec)))
    ;; Preserve contiguous matching intervals directly without sorting overhead
    (let rloop ((i 0) (pairs '()))
      (if (= i n)
          (%rev-pairs->vec pairs)
          (let ((lo (vector-ref vec i))
                (hi (vector-ref vec (+ i 1))))
            (let cloop ((cp lo) (in? #f) (start 0) (pairs pairs))
              (if (> cp hi)
                  (rloop (+ i 2) (if in? (cons (cons start hi) pairs) pairs))
                  (let ((ok (pred (integer->char cp))))
                    (cond
                      ((and ok (not in?)) (cloop (+ cp 1) #t cp pairs))
                      ((and (not ok) in?) (cloop (+ cp 1) #f 0 (cons (cons start (- cp 1)) pairs)))
                      (else (cloop (+ cp 1) in? start pairs)))))))))))

(define char-set-filter
  (case-lambda
    ((pred cs)
     (%cs-check 'char-set-filter cs)
     (%make-cs (%filter-vec pred cs)))
    ((pred cs base-cs)
     (%cs-check 'char-set-filter cs)
     (%cs-check 'char-set-filter base-cs)
     (%make-cs (%ranges-union (%cs-vec base-cs) (%filter-vec pred cs))))))

(define (char-set-filter! pred cs base-cs)
  (%cs-check 'char-set-filter! cs)
  (%cs-check 'char-set-filter! base-cs)
  (%cs-set-vec! base-cs (%ranges-union (%cs-vec base-cs) (%filter-vec pred cs)))
  base-cs)

(define (%ucs-range-vec who lower upper error?)
  (%int-check who lower)
  (%int-check who upper)
  (when (> lower upper)
    (%srfi-error "lower bound exceeds upper bound" who lower upper))
  (when error?
    (when (or (< lower 0) (> upper #x110000))
      (%srfi-error "UCS range out of bounds" who lower upper))
    (when (and (< lower #xE000) (> upper #xD800))
      (%srfi-error "UCS range contains surrogate code points" who lower upper)))
  (let ((lo (if (< lower 0) 0 lower))
        (hi (if (> upper #x110000) #x10FFFF (- upper 1))))
    (let ((spans (%split-scalar-range lo hi)))
      (%rev-pairs->vec (reverse spans)))))

(define ucs-range->char-set
  (case-lambda
    ((lower upper)
     (%make-cs (%ucs-range-vec 'ucs-range->char-set lower upper #f)))
    ((lower upper error?)
     (%make-cs (%ucs-range-vec 'ucs-range->char-set lower upper error?)))
    ((lower upper error? base-cs)
     (%cs-check 'ucs-range->char-set base-cs)
     (%make-cs (%ranges-union (%cs-vec base-cs)
                              (%ucs-range-vec 'ucs-range->char-set lower upper error?))))))

(define (ucs-range->char-set! lower upper error? base-cs)
  (%cs-check 'ucs-range->char-set! base-cs)
  (%cs-set-vec! base-cs
                (%ranges-union (%cs-vec base-cs)
                               (%ucs-range-vec 'ucs-range->char-set! lower upper error?)))
  base-cs)

(define (->char-set x)
  (cond
    ((char-set? x) x)
    ((char? x) (char-set x))
    ((string? x) (string->char-set x))
    (else (%srfi-error "cannot convert to char-set" '->char-set x))))

(define (char-set-size cs)
  (%ranges-count (%cs-vec (%cs-check 'char-set-size cs))))

(define (char-set-count pred cs)
  (%cs-check 'char-set-count cs)
  (char-set-fold (lambda (c n) (if (pred c) (+ n 1) n)) 0 cs))

(define (char-set->list cs)
  (%cs-check 'char-set->list cs)
  (let* ((vec (%cs-vec cs))
         (n (vector-length vec)))
    (let rloop ((i (- n 2)) (acc '()))
      (if (< i 0)
          acc
          (let ((lo (vector-ref vec i)))
            (let cloop ((cp (vector-ref vec (+ i 1))) (acc acc))
              (if (< cp lo)
                  (rloop (- i 2) acc)
                  (cloop (- cp 1) (cons (integer->char cp) acc)))))))))

(define (char-set->string cs)
  (list->string (char-set->list (%cs-check 'char-set->string cs))))

(define (char-set-contains? cs ch)
  (%cs-check 'char-set-contains? cs)
  (%char-check 'char-set-contains? ch)
  (%ranges-contains? (%cs-vec cs) (char->integer ch)))

(define (char-set-every pred cs)
  (%cs-check 'char-set-every cs)
  (let* ((vec (%cs-vec cs))
         (n (vector-length vec)))
    (let rloop ((i 0))
      (or (= i n)
          (let ((hi (vector-ref vec (+ i 1))))
            (let cloop ((cp (vector-ref vec i)))
              (if (> cp hi)
                  (rloop (+ i 2))
                  (and (pred (integer->char cp))
                       (cloop (+ cp 1))))))))))

(define (char-set-any pred cs)
  (%cs-check 'char-set-any cs)
  (let* ((vec (%cs-vec cs))
         (n (vector-length vec)))
    (let rloop ((i 0))
      (if (= i n)
          #f
          (let ((hi (vector-ref vec (+ i 1))))
            (let cloop ((cp (vector-ref vec i)))
              (if (> cp hi)
                  (rloop (+ i 2))
                  (or (pred (integer->char cp))
                      (cloop (+ cp 1))))))))))

(define (char-set-adjoin cs . chars)
  (%cs-check 'char-set-adjoin cs)
  (let ((v (%cps->vec (map (lambda (c) (char->integer (%char-check 'char-set-adjoin c))) chars))))
    (%make-cs (%ranges-union (%cs-vec cs) v))))

(define (char-set-adjoin! cs . chars)
  (%cs-check 'char-set-adjoin! cs)
  (let ((v (%cps->vec (map (lambda (c) (char->integer (%char-check 'char-set-adjoin! c))) chars))))
    (%cs-set-vec! cs (%ranges-union (%cs-vec cs) v))
    cs))

(define (char-set-delete cs . chars)
  (%cs-check 'char-set-delete cs)
  (let ((v (%cps->vec (map (lambda (c) (char->integer (%char-check 'char-set-delete c))) chars))))
    (%make-cs (%ranges-difference (%cs-vec cs) v))))

(define (char-set-delete! cs . chars)
  (%cs-check 'char-set-delete! cs)
  (let ((v (%cps->vec (map (lambda (c) (char->integer (%char-check 'char-set-delete! c))) chars))))
    (%cs-set-vec! cs (%ranges-difference (%cs-vec cs) v))
    cs))

(define (char-set-complement cs)
  (%make-cs (%ranges-complement (%cs-vec (%cs-check 'char-set-complement cs)))))

(define (char-set-complement! cs)
  (%cs-check 'char-set-complement! cs)
  (%cs-set-vec! cs (%ranges-complement (%cs-vec cs)))
  cs)

(define (char-set-union . sets)
  (if (null? sets)
      (char-set-copy char-set:empty)
      (let loop ((acc (%cs-vec (%cs-check 'char-set-union (car sets))))
                 (rest (cdr sets)))
        (if (null? rest)
            (%make-cs acc)
            (loop (%ranges-union acc (%cs-vec (%cs-check 'char-set-union (car rest))))
                  (cdr rest))))))

(define (char-set-union! cs . sets)
  (%cs-check 'char-set-union! cs)
  (let loop ((acc (%cs-vec cs)) (rest sets))
    (if (null? rest)
        (begin
          (%cs-set-vec! cs acc)
          cs)
        (loop (%ranges-union acc (%cs-vec (%cs-check 'char-set-union! (car rest))))
              (cdr rest)))))

(define (char-set-intersection . sets)
  (if (null? sets)
      (char-set-copy char-set:full)
      (let loop ((acc (%cs-vec (%cs-check 'char-set-intersection (car sets))))
                 (rest (cdr sets)))
        (if (null? rest)
            (%make-cs acc)
            (loop (%ranges-intersection acc (%cs-vec (%cs-check 'char-set-intersection (car rest))))
                  (cdr rest))))))

(define (char-set-intersection! cs . sets)
  (%cs-check 'char-set-intersection! cs)
  (let loop ((acc (%cs-vec cs)) (rest sets))
    (if (null? rest)
        (begin
          (%cs-set-vec! cs acc)
          cs)
        (loop (%ranges-intersection acc (%cs-vec (%cs-check 'char-set-intersection! (car rest))))
              (cdr rest)))))

(define (char-set-difference cs . sets)
  (%cs-check 'char-set-difference cs)
  (let loop ((acc (%cs-vec cs)) (rest sets))
    (if (null? rest)
        (%make-cs acc)
        (loop (%ranges-difference acc (%cs-vec (%cs-check 'char-set-difference (car rest))))
              (cdr rest)))))

(define (char-set-difference! cs . sets)
  (%cs-check 'char-set-difference! cs)
  (let loop ((acc (%cs-vec cs)) (rest sets))
    (if (null? rest)
        (begin
          (%cs-set-vec! cs acc)
          cs)
        (loop (%ranges-difference acc (%cs-vec (%cs-check 'char-set-difference! (car rest))))
              (cdr rest)))))

(define (char-set-xor . sets)
  (if (null? sets)
      (char-set-copy char-set:empty)
      (let loop ((acc (%cs-vec (%cs-check 'char-set-xor (car sets))))
                 (rest (cdr sets)))
        (if (null? rest)
            (%make-cs acc)
            (loop (%ranges-xor acc (%cs-vec (%cs-check 'char-set-xor (car rest))))
                  (cdr rest))))))

(define (char-set-xor! cs . sets)
  (%cs-check 'char-set-xor! cs)
  (let loop ((acc (%cs-vec cs)) (rest sets))
    (if (null? rest)
        (begin
          (%cs-set-vec! cs acc)
          cs)
        (loop (%ranges-xor acc (%cs-vec (%cs-check 'char-set-xor! (car rest))))
              (cdr rest)))))

(define (char-set-diff+intersection cs . sets)
  (%cs-check 'char-set-diff+intersection cs)
  (if (null? sets)
      (values (char-set-copy cs) (char-set-copy char-set:empty))
      (let ((u (let loop ((acc (%cs-vec (%cs-check 'char-set-diff+intersection (car sets))))
                          (rest (cdr sets)))
                 (if (null? rest)
                     acc
                     (loop (%ranges-union acc (%cs-vec (%cs-check 'char-set-diff+intersection (car rest))))
                           (cdr rest)))))
            (v (%cs-vec cs)))
        (values (%make-cs (%ranges-difference v u))
                (%make-cs (%ranges-intersection v u))))))

(define (char-set-diff+intersection! cs cs2 . sets)
  (%cs-check 'char-set-diff+intersection! cs)
  (%cs-check 'char-set-diff+intersection! cs2)
  (let ((u (let loop ((acc (%cs-vec cs2)) (rest sets))
             (if (null? rest)
                 acc
                 (loop (%ranges-union acc (%cs-vec (%cs-check 'char-set-diff+intersection! (car rest))))
                       (cdr rest)))))
        (v (%cs-vec cs)))
    (%cs-set-vec! cs (%ranges-difference v u))
    (%cs-set-vec! cs2 (%ranges-intersection v u))
    (values cs cs2)))

;;; ---- Standard Character Sets (17) ----

(define char-set:lower-case (%make-cs %srfi14-lower-ranges))
(define char-set:upper-case (%make-cs %srfi14-upper-ranges))
(define char-set:title-case (%make-cs %srfi14-title-ranges))
(define char-set:letter (%make-cs %srfi14-letter-ranges))
(define char-set:digit (%make-cs %srfi14-digit-ranges))
(define char-set:letter+digit
  (char-set-union char-set:letter char-set:digit))
(define char-set:punctuation (%make-cs %srfi14-punct-ranges))
(define char-set:symbol (%make-cs %srfi14-sym-ranges))
(define char-set:graphic
  (char-set-union char-set:letter
                  char-set:digit
                  char-set:punctuation
                  char-set:symbol
                  (%make-cs %srfi14-mark-ranges)
                  (%make-cs %srfi14-other-num-ranges)))
(define char-set:whitespace (%make-cs %srfi14-ws-ranges))
(define char-set:printing
  (char-set-union char-set:graphic char-set:whitespace))
(define char-set:iso-control (%make-cs %srfi14-ctrl-ranges))
(define char-set:hex-digit (%make-cs '#(48 57 65 70 97 102)))
(define char-set:blank (%make-cs %srfi14-blank-ranges))
(define char-set:ascii (%make-cs '#(0 127)))
(define char-set:empty (%make-cs '#()))
(define char-set:full (%make-cs %full-scalar-vec))
