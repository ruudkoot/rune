;;; Core helper procedures for R7RS (scheme base):
;;; opaque tagging, control procedures, errors, vectors, lists, strings, bytevectors, UTF-8, features.

(define values
  (case-lambda
    (() (core:values))
    ((a) a)
    ((a b) (core:values a b))
    ((a b c) (core:values a b c))
    (args (core:call/cc (lambda (k) (core:apply k args))))))

(define (call-with-values producer consumer)
  (core:call-with-values producer consumer))

(define (dynamic-wind before thunk after)
  (core:dynamic-wind before thunk after))

(define (with-exception-handler handler thunk)
  (core:with-exception-handler handler thunk))

(define (raise obj)
  (core:raise obj))

(define (raise-continuable obj)
  (core:raise-continuable obj))

(define (call/cc proc)
  (core:call/cc proc))

(define call-with-current-continuation call/cc)

(define %opaque-tag (list 'rscheme-opaque))

(define (%opaque? x)
  (and (core:vector? x)
       (> (core:vector-length x) 0)
       (eq? (core:vector-ref x 0) %opaque-tag)))

(define (%opaque-is? x kind)
  (and (core:vector? x)
       (>= (core:vector-length x) 2)
       (eq? (core:vector-ref x 0) %opaque-tag)
       (eq? (core:vector-ref x 1) kind)))

(define (%opaque-make kind . fields)
  (let* ((n (+ 2 (length fields)))
         (v (core:make-vector n #f)))
    (core:vector-set! v 0 %opaque-tag)
    (core:vector-set! v 1 kind)
    (let loop ((i 2) (xs fields))
      (if (null? xs)
          v
          (begin
            (core:vector-set! v i (car xs))
            (loop (+ i 1) (cdr xs)))))))

;;; ---- Error objects & error ----

(define (%make-error-object kind msg irritants)
  (%opaque-make 'error kind msg irritants))

(define (error-object? obj)
  (%opaque-is? obj 'error))

(define (error-object-message obj)
  (if (error-object? obj)
      (core:vector-ref obj 3)
      (error "error-object-message: expected error object" obj)))

(define (error-object-irritants obj)
  (if (error-object? obj)
      (core:vector-ref obj 4)
      (error "error-object-irritants: expected error object" obj)))

(define (read-error? obj)
  (and (error-object? obj)
       (eq? (core:vector-ref obj 2) 'read)))

(define (file-error? obj)
  (and (error-object? obj)
       (eq? (core:vector-ref obj 2) 'file)))

(define (error msg . irritants)
  (if (not (string? msg))
      (raise (%make-error-object 'runtime "error: expected string message" (cons msg irritants)))
      (raise (%make-error-object 'runtime msg irritants))))

;;; ---- Wrapped equality & vectors ----

(define (boolean=? b1 b2 . rest)
  (if (not (and (boolean? b1) (boolean? b2)))
      (error "boolean=?: expected boolean" b1 b2)
      (let loop ((xs rest) (all-eq (eq? b1 b2)))
        (if (null? xs)
            all-eq
            (let ((x (car xs)))
              (if (not (boolean? x))
                  (error "boolean=?: expected boolean" x)
                  (loop (cdr xs) (and all-eq (eq? b1 x)))))))))

(define (symbol=? s1 s2 . rest)
  (if (not (and (symbol? s1) (symbol? s2)))
      (error "symbol=?: expected symbol" s1 s2)
      (let loop ((xs rest) (all-eq (eq? s1 s2)))
        (if (null? xs)
            all-eq
            (let ((x (car xs)))
              (if (not (symbol? x))
                  (error "symbol=?: expected symbol" x)
                  (loop (cdr xs) (and all-eq (eq? s1 x)))))))))

(define (vector? x)
  (and (core:vector? x) (not (%opaque? x))))

(define (make-vector k . rest)
  (cond
    ((null? rest) (core:make-vector k))
    ((null? (cdr rest)) (core:make-vector k (car rest)))
    (else (error "make-vector: expected 1 or 2 arguments" (cons k rest)))))

(define (vector . args)
  (list->vector args))

(define (vector-length vec)
  (if (vector? vec)
      (core:vector-length vec)
      (error "vector-length: expected vector" vec)))

(define (vector-ref vec k)
  (if (vector? vec)
      (core:vector-ref vec k)
      (error "vector-ref: expected vector" vec)))

(define (vector-set! vec k obj)
  (if (vector? vec)
      (core:vector-set! vec k obj)
      (error "vector-set!: expected vector" vec)))

(define (%check-slice who len rest)
  (cond
    ((null? rest) (values 0 len))
    ((null? (cdr rest))
     (let ((s (car rest)))
       (if (and (integer? s) (exact? s) (<= 0 s) (<= s len))
           (values s len)
           (error (string-append who ": invalid start index") s len))))
    ((null? (cdr (cdr rest)))
     (let ((s (car rest))
           (e (cadr rest)))
       (if (and (integer? s) (exact? s)
                (integer? e) (exact? e)
                (<= 0 s) (<= s e) (<= e len))
           (values s e)
           (error (string-append who ": invalid start/end range") s e len))))
    (else (error (string-append who ": too many arguments") rest))))

;;; ---- Lists & control ----

(define (caar x) (car (car x)))
(define (cadr x) (car (cdr x)))
(define (cdar x) (cdr (car x)))
(define (cddr x) (cdr (cdr x)))

(define (make-list k . rest)
  (if (not (and (integer? k) (exact? k) (>= k 0)))
      (error "make-list: expected non-negative exact integer" k)
      (let ((fill (cond
                    ((null? rest) (if #f #f))
                    ((null? (cdr rest)) (car rest))
                    (else (error "make-list: expected 1 or 2 arguments" (cons k rest))))))
        (let loop ((n k) (acc '()))
          (if (= n 0) acc (loop (- n 1) (cons fill acc)))))))

(define (list-copy obj)
  (if (not (pair? obj))
      obj
      (let ((head (cons (car obj) '())))
        (let loop ((tail head) (cur (cdr obj)))
          (if (pair? cur)
              (let ((next (cons (car cur) '())))
                (set-cdr! tail next)
                (loop next (cdr cur)))
              (begin
                (set-cdr! tail cur)
                head))))))

(define (list-tail lst k)
  (if (not (and (integer? k) (exact? k) (>= k 0)))
      (error "list-tail: expected non-negative exact integer index" k)
      (let loop ((cur lst) (i k))
        (cond
          ((= i 0) cur)
          ((pair? cur) (loop (cdr cur) (- i 1)))
          (else (error "list-tail: index out of range" lst k))))))

(define (list-ref lst k)
  (if (not (and (integer? k) (exact? k) (>= k 0)))
      (error "list-ref: expected non-negative exact integer index" k)
      (let loop ((cur lst) (i k))
        (cond
          ((not (pair? cur)) (error "list-ref: index out of range" lst k))
          ((= i 0) (car cur))
          (else (loop (cdr cur) (- i 1)))))))

(define (list-set! lst k obj)
  (if (not (and (integer? k) (exact? k) (>= k 0)))
      (error "list-set!: expected non-negative exact integer index" k)
      (let loop ((cur lst) (i k))
        (cond
          ((not (pair? cur)) (error "list-set!: index out of range" lst k))
          ((= i 0) (set-car! cur obj))
          (else (loop (cdr cur) (- i 1)))))))

(define (memq obj lst)
  (let loop ((cur lst))
    (cond
      ((null? cur) #f)
      ((pair? cur) (if (eq? obj (car cur)) cur (loop (cdr cur))))
      (else (error "memq: expected proper list" lst)))))

(define (memv obj lst)
  (let loop ((cur lst))
    (cond
      ((null? cur) #f)
      ((pair? cur) (if (eqv? obj (car cur)) cur (loop (cdr cur))))
      (else (error "memv: expected proper list" lst)))))

(define (member obj lst . rest)
  (let ((cmp (cond
               ((null? rest) equal?)
               ((null? (cdr rest))
                (let ((p (car rest)))
                  (if (procedure? p) p (error "member: expected comparator procedure" p))))
               (else (error "member: expected 2 or 3 arguments" (cons obj (cons lst rest)))))))
    (let loop ((cur lst))
      (cond
        ((null? cur) #f)
        ((pair? cur) (if (cmp obj (car cur)) cur (loop (cdr cur))))
        (else (error "member: expected proper list" lst))))))

(define (assq obj alist)
  (let loop ((cur alist))
    (cond
      ((null? cur) #f)
      ((pair? cur)
       (let ((entry (car cur)))
         (if (pair? entry)
             (if (eq? obj (car entry)) entry (loop (cdr cur)))
             (error "assq: expected pair entry in alist" entry))))
      (else (error "assq: expected proper alist" alist)))))

(define (assv obj alist)
  (let loop ((cur alist))
    (cond
      ((null? cur) #f)
      ((pair? cur)
       (let ((entry (car cur)))
         (if (pair? entry)
             (if (eqv? obj (car entry)) entry (loop (cdr cur)))
             (error "assv: expected pair entry in alist" entry))))
      (else (error "assv: expected proper alist" alist)))))

(define (assoc obj alist . rest)
  (let ((cmp (cond
               ((null? rest) equal?)
               ((null? (cdr rest))
                (let ((p (car rest)))
                  (if (procedure? p) p (error "assoc: expected comparator procedure" p))))
               (else (error "assoc: expected 2 or 3 arguments" (cons obj (cons alist rest)))))))
    (let loop ((cur alist))
      (cond
        ((null? cur) #f)
        ((pair? cur)
         (let ((entry (car cur)))
           (if (pair? entry)
               (if (cmp obj (car entry)) entry (loop (cdr cur)))
               (error "assoc: expected pair entry in alist" entry))))
        (else (error "assoc: expected proper alist" alist))))))

(define (map proc lst . rest)
  (if (not (procedure? proc))
      (error "map: expected procedure" proc)
      (if (null? rest)
          (let loop ((cur lst) (acc '()))
            (cond
              ((null? cur) (reverse acc))
              ((pair? cur) (loop (cdr cur) (cons (proc (car cur)) acc)))
              (else (error "map: expected proper list" lst))))
          (let ((all-lists (cons lst rest)))
            (let ((any-null?
                   (lambda (ls)
                     (let check ((xs ls))
                       (cond
                         ((null? xs) #f)
                         ((null? (car xs)) #t)
                         ((pair? (car xs)) (check (cdr xs)))
                         (else (error "map: expected proper list" (car xs)))))))
                  (cars
                   (lambda (ls)
                     (let collect ((xs ls) (acc '()))
                       (if (null? xs) (reverse acc) (collect (cdr xs) (cons (car (car xs)) acc))))))
                  (cdrs
                   (lambda (ls)
                     (let collect ((xs ls) (acc '()))
                       (if (null? xs) (reverse acc) (collect (cdr xs) (cons (cdr (car xs)) acc)))))))
              (let loop ((ls all-lists) (acc '()))
                (if (any-null? ls)
                    (reverse acc)
                    (loop (cdrs ls) (cons (apply proc (cars ls)) acc)))))))))

(define (for-each proc lst . rest)
  (if (not (procedure? proc))
      (error "for-each: expected procedure" proc)
      (if (null? rest)
          (let loop ((cur lst))
            (cond
              ((null? cur) (if #f #f))
              ((pair? cur) (proc (car cur)) (loop (cdr cur)))
              (else (error "for-each: expected proper list" lst))))
          (let ((all-lists (cons lst rest)))
            (let ((any-null?
                   (lambda (ls)
                     (let check ((xs ls))
                       (cond
                         ((null? xs) #f)
                         ((null? (car xs)) #t)
                         ((pair? (car xs)) (check (cdr xs)))
                         (else (error "for-each: expected proper list" (car xs)))))))
                  (cars
                   (lambda (ls)
                     (let collect ((xs ls) (acc '()))
                       (if (null? xs) (reverse acc) (collect (cdr xs) (cons (car (car xs)) acc))))))
                  (cdrs
                   (lambda (ls)
                     (let collect ((xs ls) (acc '()))
                       (if (null? xs) (reverse acc) (collect (cdr xs) (cons (cdr (car xs)) acc)))))))
              (let loop ((ls all-lists))
                (if (any-null? ls)
                    (if #f #f)
                    (begin (apply proc (cars ls)) (loop (cdrs ls))))))))))

;;; ---- Vector procedures ----

(define (vector->list vec . rest)
  (let ((n (vector-length vec)))
    (call-with-values
     (lambda () (%check-slice "vector->list" n rest))
     (lambda (start end)
       (let loop ((i (- end 1)) (acc '()))
         (if (< i start) acc (loop (- i 1) (cons (vector-ref vec i) acc))))))))

(define (list->vector lst)
  (let* ((n (length lst))
         (v (make-vector n)))
    (let loop ((i 0) (cur lst))
      (if (null? cur)
          v
          (begin
            (vector-set! v i (car cur))
            (loop (+ i 1) (cdr cur)))))))

(define (vector-fill! vec fill . rest)
  (let ((n (vector-length vec)))
    (call-with-values
     (lambda () (%check-slice "vector-fill!" n rest))
     (lambda (start end)
       (let loop ((i start))
         (if (= i end)
             (if #f #f)
             (begin
               (vector-set! vec i fill)
               (loop (+ i 1)))))))))

(define (vector-copy vec . rest)
  (let ((n (vector-length vec)))
    (call-with-values
     (lambda () (%check-slice "vector-copy" n rest))
     (lambda (start end)
       (let* ((len (- end start))
              (out (make-vector len)))
         (let loop ((i 0))
           (if (= i len)
               out
               (begin
                 (vector-set! out i (vector-ref vec (+ start i)))
                 (loop (+ i 1))))))))))

(define (vector-copy! to at from . rest)
  (let ((to-len (vector-length to))
        (from-len (vector-length from)))
    (if (not (and (integer? at) (exact? at) (<= 0 at) (<= at to-len)))
        (error "vector-copy!: invalid target index" at to-len)
        (call-with-values
         (lambda () (%check-slice "vector-copy!" from-len rest))
         (lambda (start end)
           (let ((count (- end start)))
             (if (> (+ at count) to-len)
                 (error "vector-copy!: target vector too small" at count to-len)
                 (if (and (eq? to from) (> at start))
                     (let loop ((i (- count 1)))
                       (if (< i 0)
                           (if #f #f)
                           (begin
                             (vector-set! to (+ at i) (vector-ref from (+ start i)))
                             (loop (- i 1)))))
                     (let loop ((i 0))
                       (if (= i count)
                           (if #f #f)
                           (begin
                             (vector-set! to (+ at i) (vector-ref from (+ start i)))
                             (loop (+ i 1)))))))))))))

(define (vector-append . vecs)
  (let ((total (let sum ((vs vecs) (acc 0))
                 (if (null? vs) acc (sum (cdr vs) (+ acc (vector-length (car vs))))))))
    (let ((out (make-vector total)))
      (let outer ((vs vecs) (pos 0))
        (if (null? vs)
            out
            (let* ((v (car vs))
                   (n (vector-length v)))
              (let inner ((i 0))
                (if (= i n)
                    (outer (cdr vs) (+ pos n))
                    (begin
                      (vector-set! out (+ pos i) (vector-ref v i))
                      (inner (+ i 1)))))))))))

(define (vector-map proc vec . rest)
  (if (not (procedure? proc))
      (error "vector-map: expected procedure" proc)
      (if (null? rest)
          (let* ((n (vector-length vec))
                 (out (make-vector n)))
            (let loop ((i 0))
              (if (= i n)
                  out
                  (begin
                    (vector-set! out i (proc (vector-ref vec i)))
                    (loop (+ i 1))))))
          (let* ((all (cons vec rest))
                 (min-len (let mloop ((vs all) (m (vector-length vec)))
                            (if (null? vs)
                                m
                                (let ((l (vector-length (car vs))))
                                  (mloop (cdr vs) (if (< l m) l m))))))
                 (out (make-vector min-len)))
            (let loop ((i 0))
              (if (= i min-len)
                  out
                  (let ((args (let collect ((vs all) (acc '()))
                                (if (null? vs)
                                    (reverse acc)
                                    (collect (cdr vs) (cons (vector-ref (car vs) i) acc))))))
                    (vector-set! out i (apply proc args))
                    (loop (+ i 1)))))))))

(define (vector-for-each proc vec . rest)
  (if (not (procedure? proc))
      (error "vector-for-each: expected procedure" proc)
      (if (null? rest)
          (let ((n (vector-length vec)))
            (let loop ((i 0))
              (if (= i n)
                  (if #f #f)
                  (begin
                    (proc (vector-ref vec i))
                    (loop (+ i 1))))))
          (let* ((all (cons vec rest))
                 (min-len (let mloop ((vs all) (m (vector-length vec)))
                            (if (null? vs)
                                m
                                (let ((l (vector-length (car vs))))
                                  (mloop (cdr vs) (if (< l m) l m)))))))
            (let loop ((i 0))
              (if (= i min-len)
                  (if #f #f)
                  (let ((args (let collect ((vs all) (acc '()))
                                (if (null? vs)
                                    (reverse acc)
                                    (collect (cdr vs) (cons (vector-ref (car vs) i) acc))))))
                    (apply proc args)
                    (loop (+ i 1)))))))))

(define (vector->string vec . rest)
  (let ((n (vector-length vec)))
    (call-with-values
     (lambda () (%check-slice "vector->string" n rest))
     (lambda (start end)
       (let* ((len (- end start))
              (s (make-string len)))
         (let loop ((i 0))
           (if (= i len)
               s
               (let ((c (vector-ref vec (+ start i))))
                 (if (char? c)
                     (begin
                       (string-set! s i c)
                       (loop (+ i 1)))
                     (error "vector->string: vector element is not a char" c))))))))))

(define (string->vector str . rest)
  (if (not (string? str))
      (error "string->vector: expected string" str)
      (let ((n (string-length str)))
        (call-with-values
         (lambda () (%check-slice "string->vector" n rest))
         (lambda (start end)
           (let* ((len (- end start))
                  (v (make-vector len)))
             (let loop ((i 0))
               (if (= i len)
                   v
                   (begin
                     (vector-set! v i (string-ref str (+ start i)))
                     (loop (+ i 1)))))))))))

;;; ---- String procedures ----

(define (string . chars)
  (list->string chars))

(define (%make-string-cmp cmp2 who)
  (lambda (s1 s2 . rest)
    (if (not (and (string? s1) (string? s2)))
        (error (string-append who ": expected string") s1 s2)
        (let loop ((prev s1) (cur s2) (xs rest) (ok #t))
          (let ((step-ok (and ok (cmp2 prev cur))))
            (if (null? xs)
                step-ok
                (let ((nxt (car xs)))
                  (if (not (string? nxt))
                      (error (string-append who ": expected string") nxt)
                      (loop cur nxt (cdr xs) step-ok)))))))))

(define (%str<? a b)
  (let ((la (string-length a))
        (lb (string-length b)))
    (let loop ((i 0))
      (cond
        ((= i la) (< i lb))
        ((= i lb) #f)
        ((char<? (string-ref a i) (string-ref b i)) #t)
        ((char=? (string-ref a i) (string-ref b i)) (loop (+ i 1)))
        (else #f)))))

(define string<? (%make-string-cmp %str<? "string<?"))
(define string<=? (%make-string-cmp (lambda (a b) (not (%str<? b a))) "string<=?"))
(define string>? (%make-string-cmp (lambda (a b) (%str<? b a)) "string>?"))
(define string>=? (%make-string-cmp (lambda (a b) (not (%str<? a b))) "string>=?"))

(define (string->list str . rest)
  (if (not (string? str))
      (error "string->list: expected string" str)
      (let ((n (string-length str)))
        (call-with-values
         (lambda () (%check-slice "string->list" n rest))
         (lambda (start end)
           (let loop ((i (- end 1)) (acc '()))
             (if (< i start) acc (loop (- i 1) (cons (string-ref str i) acc)))))))))

(define (list->string chars)
  (let* ((n (length chars))
         (s (make-string n)))
    (let loop ((i 0) (cur chars))
      (if (null? cur)
          s
          (let ((c (car cur)))
            (if (char? c)
                (begin
                  (string-set! s i c)
                  (loop (+ i 1) (cdr cur)))
                (error "list->string: expected char" c)))))))

(define (string-copy str . rest)
  (if (not (string? str))
      (error "string-copy: expected string" str)
      (let ((n (string-length str)))
        (call-with-values
         (lambda () (%check-slice "string-copy" n rest))
         (lambda (start end) (substring str start end))))))

(define (string-copy! to at from . rest)
  (if (not (and (string? to) (string? from)))
      (error "string-copy!: expected strings" to from)
      (let ((to-len (string-length to))
            (from-len (string-length from)))
        (if (not (and (integer? at) (exact? at) (<= 0 at) (<= at to-len)))
            (error "string-copy!: invalid target index" at to-len)
            (call-with-values
             (lambda () (%check-slice "string-copy!" from-len rest))
             (lambda (start end)
               (let ((count (- end start)))
                 (if (> (+ at count) to-len)
                     (error "string-copy!: target string too small" at count to-len)
                     (if (and (eq? to from) (> at start))
                         (let loop ((i (- count 1)))
                           (if (< i 0)
                               (if #f #f)
                               (begin
                                 (string-set! to (+ at i) (string-ref from (+ start i)))
                                 (loop (- i 1)))))
                         (let loop ((i 0))
                           (if (= i count)
                               (if #f #f)
                               (begin
                                 (string-set! to (+ at i) (string-ref from (+ start i)))
                                 (loop (+ i 1))))))))))))))

(define (string-fill! str fill . rest)
  (if (not (and (string? str) (char? fill)))
      (error "string-fill!: expected string and char" str fill)
      (let ((n (string-length str)))
        (call-with-values
         (lambda () (%check-slice "string-fill!" n rest))
         (lambda (start end)
           (let loop ((i start))
             (if (= i end)
                 (if #f #f)
                 (begin
                   (string-set! str i fill)
                   (loop (+ i 1))))))))))

(define (string-map proc str . rest)
  (if (not (procedure? proc))
      (error "string-map: expected procedure" proc)
      (if (not (string? str))
          (error "string-map: expected string" str)
          (if (null? rest)
              (let* ((n (string-length str))
                     (out (make-string n)))
                (let loop ((i 0))
                  (if (= i n)
                      out
                      (let ((c (proc (string-ref str i))))
                        (if (char? c)
                            (begin
                              (string-set! out i c)
                              (loop (+ i 1)))
                            (error "string-map: proc must return char" c))))))
              (let* ((all (cons str rest))
                     (min-len (let mloop ((ss all) (m (string-length str)))
                                (if (null? ss)
                                    m
                                    (let ((s (car ss)))
                                      (if (not (string? s))
                                          (error "string-map: expected string" s)
                                          (let ((l (string-length s)))
                                            (mloop (cdr ss) (if (< l m) l m))))))))
                     (out (make-string min-len)))
                (let loop ((i 0))
                  (if (= i min-len)
                      out
                      (let* ((args (let collect ((ss all) (acc '()))
                                     (if (null? ss)
                                         (reverse acc)
                                         (collect (cdr ss) (cons (string-ref (car ss) i) acc)))))
                             (c (apply proc args)))
                        (if (char? c)
                            (begin
                              (string-set! out i c)
                              (loop (+ i 1)))
                            (error "string-map: proc must return char" c))))))))))

(define (string-for-each proc str . rest)
  (if (not (procedure? proc))
      (error "string-for-each: expected procedure" proc)
      (if (not (string? str))
          (error "string-for-each: expected string" str)
          (if (null? rest)
              (let ((n (string-length str)))
                (let loop ((i 0))
                  (if (= i n)
                      (if #f #f)
                      (begin
                        (proc (string-ref str i))
                        (loop (+ i 1))))))
              (let* ((all (cons str rest))
                     (min-len (let mloop ((ss all) (m (string-length str)))
                                (if (null? ss)
                                    m
                                    (let ((s (car ss)))
                                      (if (not (string? s))
                                          (error "string-for-each: expected string" s)
                                          (let ((l (string-length s)))
                                            (mloop (cdr ss) (if (< l m) l m)))))))))
                (let loop ((i 0))
                  (if (= i min-len)
                      (if #f #f)
                      (let ((args (let collect ((ss all) (acc '()))
                                    (if (null? ss)
                                        (reverse acc)
                                        (collect (cdr ss) (cons (string-ref (car ss) i) acc))))))
                        (apply proc args)
                        (loop (+ i 1))))))))))

;;; ---- Bytevector procedures & UTF-8 ----

(define (bytevector . bytes)
  (let* ((n (length bytes))
         (bv (make-bytevector n)))
    (let loop ((i 0) (cur bytes))
      (if (null? cur)
          bv
          (begin
            (bytevector-u8-set! bv i (car cur))
            (loop (+ i 1) (cdr cur)))))))

(define (bytevector-copy bv . rest)
  (if (not (bytevector? bv))
      (error "bytevector-copy: expected bytevector" bv)
      (let ((n (bytevector-length bv)))
        (call-with-values
         (lambda () (%check-slice "bytevector-copy" n rest))
         (lambda (start end)
           (let* ((len (- end start))
                  (out (make-bytevector len)))
             (let loop ((i 0))
               (if (= i len)
                   out
                   (begin
                     (bytevector-u8-set! out i (bytevector-u8-ref bv (+ start i)))
                     (loop (+ i 1)))))))))))

(define (bytevector-copy! to at from . rest)
  (if (not (and (bytevector? to) (bytevector? from)))
      (error "bytevector-copy!: expected bytevectors" to from)
      (let ((to-len (bytevector-length to))
            (from-len (bytevector-length from)))
        (if (not (and (integer? at) (exact? at) (<= 0 at) (<= at to-len)))
            (error "bytevector-copy!: invalid target index" at to-len)
            (call-with-values
             (lambda () (%check-slice "bytevector-copy!" from-len rest))
             (lambda (start end)
               (let ((count (- end start)))
                 (if (> (+ at count) to-len)
                     (error "bytevector-copy!: target bytevector too small" at count to-len)
                     (if (and (eq? to from) (> at start))
                         (let loop ((i (- count 1)))
                           (if (< i 0)
                               (if #f #f)
                               (begin
                                 (bytevector-u8-set! to (+ at i) (bytevector-u8-ref from (+ start i)))
                                 (loop (- i 1)))))
                         (let loop ((i 0))
                           (if (= i count)
                               (if #f #f)
                               (begin
                                 (bytevector-u8-set! to (+ at i) (bytevector-u8-ref from (+ start i)))
                                 (loop (+ i 1))))))))))))))

(define (bytevector-append . bvs)
  (let ((total (let sum ((xs bvs) (acc 0))
                 (if (null? xs)
                     acc
                     (let ((b (car xs)))
                       (if (bytevector? b)
                           (sum (cdr xs) (+ acc (bytevector-length b)))
                           (error "bytevector-append: expected bytevector" b)))))))
    (let ((out (make-bytevector total)))
      (let outer ((xs bvs) (pos 0))
        (if (null? xs)
            out
            (let* ((b (car xs))
                   (n (bytevector-length b)))
              (let inner ((i 0))
                (if (= i n)
                    (outer (cdr xs) (+ pos n))
                    (begin
                      (bytevector-u8-set! out (+ pos i) (bytevector-u8-ref b i))
                      (inner (+ i 1)))))))))))

(define (string->utf8 str . rest)
  (if (not (string? str))
      (error "string->utf8: expected string" str)
      (let ((n (string-length str)))
        (call-with-values
         (lambda () (%check-slice "string->utf8" n rest))
         (lambda (start end)
           (let ((byte-count
                  (let loop ((i start) (acc 0))
                    (if (= i end)
                        acc
                        (let ((cp (char->integer (string-ref str i))))
                          (loop (+ i 1)
                                (+ acc (cond
                                         ((<= cp #x7f) 1)
                                         ((<= cp #x7ff) 2)
                                         ((<= cp #xffff) 3)
                                         (else 4)))))))))
             (let ((out (make-bytevector byte-count)))
               (let loop ((i start) (j 0))
                 (if (= i end)
                     out
                     (let ((cp (char->integer (string-ref str i))))
                       (cond
                         ((<= cp #x7f)
                          (bytevector-u8-set! out j cp)
                          (loop (+ i 1) (+ j 1)))
                         ((<= cp #x7ff)
                          (bytevector-u8-set! out j (+ #xc0 (quotient cp 64)))
                          (bytevector-u8-set! out (+ j 1) (+ #x80 (modulo cp 64)))
                          (loop (+ i 1) (+ j 2)))
                         ((<= cp #xffff)
                          (bytevector-u8-set! out j (+ #xe0 (quotient cp 4096)))
                          (bytevector-u8-set! out (+ j 1) (+ #x80 (modulo (quotient cp 64) 64)))
                          (bytevector-u8-set! out (+ j 2) (+ #x80 (modulo cp 64)))
                          (loop (+ i 1) (+ j 3)))
                         (else
                          (bytevector-u8-set! out j (+ #xf0 (quotient cp 262144)))
                          (bytevector-u8-set! out (+ j 1) (+ #x80 (modulo (quotient cp 4096) 64)))
                          (bytevector-u8-set! out (+ j 2) (+ #x80 (modulo (quotient cp 64) 64)))
                          (bytevector-u8-set! out (+ j 3) (+ #x80 (modulo cp 64)))
                          (loop (+ i 1) (+ j 4))))))))))))))

(define (%utf8-cont? b)
  (and (>= b #x80) (<= b #xbf)))

(define (utf8->string bv . rest)
  (if (not (bytevector? bv))
      (error "utf8->string: expected bytevector" bv)
      (let ((n (bytevector-length bv)))
        (call-with-values
         (lambda () (%check-slice "utf8->string" n rest))
         (lambda (start end)
           (let ((fffd (integer->char #xfffd)))
             (let loop ((i start) (acc '()))
               (if (>= i end)
                   (list->string (reverse acc))
                   (let ((b0 (bytevector-u8-ref bv i)))
                     (cond
                       ((<= b0 #x7f)
                        (loop (+ i 1) (cons (integer->char b0) acc)))
                       ((and (>= b0 #xc2) (<= b0 #xdf))
                        (if (< (+ i 1) end)
                            (let ((b1 (bytevector-u8-ref bv (+ i 1))))
                              (if (%utf8-cont? b1)
                                  (let ((cp (+ (* (- b0 #xc0) 64) (- b1 #x80))))
                                    (loop (+ i 2) (cons (integer->char cp) acc)))
                                  (loop (+ i 1) (cons fffd acc))))
                            (loop (+ i 1) (cons fffd acc))))
                       ((and (>= b0 #xe0) (<= b0 #xef))
                        (if (< (+ i 2) end)
                            (let ((b1 (bytevector-u8-ref bv (+ i 1)))
                                  (b2 (bytevector-u8-ref bv (+ i 2))))
                              (let ((b1-ok (cond
                                             ((= b0 #xe0) (and (>= b1 #xa0) (<= b1 #xbf)))
                                             ((= b0 #xed) (and (>= b1 #x80) (<= b1 #x9f)))
                                             (else (%utf8-cont? b1)))))
                                (if (and b1-ok (%utf8-cont? b2))
                                    (let ((cp (+ (* (- b0 #xe0) 4096)
                                                 (* (- b1 #x80) 64)
                                                 (- b2 #x80))))
                                      (loop (+ i 3) (cons (integer->char cp) acc)))
                                    (if (and b1-ok (not (%utf8-cont? b2)))
                                        (loop (+ i 2) (cons fffd acc))
                                        (loop (+ i 1) (cons fffd acc))))))
                            (if (< (+ i 1) end)
                                (let ((b1 (bytevector-u8-ref bv (+ i 1)))
                                      (b1-ok (cond
                                               ((= b0 #xe0) (and (>= (bytevector-u8-ref bv (+ i 1)) #xa0)
                                                                 (<= (bytevector-u8-ref bv (+ i 1)) #xbf)))
                                               ((= b0 #xed) (and (>= (bytevector-u8-ref bv (+ i 1)) #x80)
                                                                 (<= (bytevector-u8-ref bv (+ i 1)) #x9f)))
                                               (else (%utf8-cont? (bytevector-u8-ref bv (+ i 1)))))))
                                  (loop (+ i (if b1-ok 2 1)) (cons fffd acc)))
                                (loop (+ i 1) (cons fffd acc)))))
                       ((and (>= b0 #xf0) (<= b0 #xf4))
                        (if (< (+ i 3) end)
                            (let ((b1 (bytevector-u8-ref bv (+ i 1)))
                                  (b2 (bytevector-u8-ref bv (+ i 2)))
                                  (b3 (bytevector-u8-ref bv (+ i 3))))
                              (let ((b1-ok (cond
                                             ((= b0 #xf0) (and (>= b1 #x90) (<= b1 #xbf)))
                                             ((= b0 #xf4) (and (>= b1 #x80) (<= b1 #x8f)))
                                             (else (%utf8-cont? b1)))))
                                (if (and b1-ok (%utf8-cont? b2) (%utf8-cont? b3))
                                    (let ((cp (+ (* (- b0 #xf0) 262144)
                                                 (* (- b1 #x80) 4096)
                                                 (* (- b2 #x80) 64)
                                                 (- b3 #x80))))
                                      (loop (+ i 4) (cons (integer->char cp) acc)))
                                    (if (not b1-ok)
                                        (loop (+ i 1) (cons fffd acc))
                                        (if (not (%utf8-cont? b2))
                                            (loop (+ i 2) (cons fffd acc))
                                            (loop (+ i 3) (cons fffd acc)))))))
                            (loop (+ i 1) (cons fffd acc))))
                       (else
                        (loop (+ i 1) (cons fffd acc)))))))))))))

;;; ---- Features ----

(cond-expand
  (windows (define %platform-os 'windows))
  (else (define %platform-os 'posix)))

(cond-expand
  (little-endian (define %platform-endian 'little-endian))
  (else (define %platform-endian 'big-endian)))

(define (features)
  (list 'r7rs
        'exact-closed
        'exact-complex
        'ieee-float
        'full-unicode
        'ratios
        %platform-os
        %platform-endian
        'rscheme))
