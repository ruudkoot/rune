#!r6rs
(library (srfi 1)
  (export
    ;; Constructors
    cons list xcons cons* make-list list-tabulate list-copy circular-list iota
    ;; Predicates
    pair? null? proper-list? circular-list? dotted-list? not-pair? null-list? list=
    ;; Selectors
    car cdr caar cadr cdar cddr
    caaar caadr cadar caddr cdaar cdadr cddar cdddr
    caaaar caaadr caadar caaddr cadaar cadadr caddar cadddr
    cdaaar cdaadr cdadar cdaddr cddaar cddadr cdddar cddddr
    list-ref first second third fourth fifth sixth seventh eighth ninth tenth
    car+cdr take drop take-right drop-right take! drop-right!
    split-at split-at! last last-pair
    ;; Misc
    length length+ append concatenate reverse
    append! concatenate! reverse! append-reverse append-reverse!
    zip unzip1 unzip2 unzip3 unzip4 unzip5 count
    ;; Fold, unfold & map
    fold fold-right pair-fold pair-fold-right
    reduce reduce-right unfold unfold-right
    map for-each append-map append-map! map! pair-for-each filter-map map-in-order
    ;; Filtering & partitioning
    filter partition remove filter! partition! remove!
    ;; Searching
    find find-tail any every list-index
    take-while drop-while take-while! span break span! break!
    member memq memv
    ;; Deleting
    delete delete-duplicates delete! delete-duplicates!
    ;; Association lists
    assoc assq assv alist-cons alist-copy alist-delete alist-delete!
    ;; Set operations
    lset<= lset= lset-adjoin lset-union lset-intersection lset-difference
    lset-xor lset-diff+intersection
    lset-union! lset-intersection! lset-difference! lset-xor! lset-diff+intersection!
    ;; Primitive side-effects
    set-car! set-cdr!)
  (import
    (except (rnrs base (6)) map for-each)
    (only (rnrs lists (6)) memq memv assq assv)
    (rnrs mutable-pairs (6)))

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

  (define (xcons d a) (cons a d))

  (define (cons* first . rest)
    (let loop ((x first) (xs rest))
      (if (null? xs)
          x
          (cons x (loop (car xs) (cdr xs))))))

  (define (make-list n . maybe-fill)
    (let ((fill (if (null? maybe-fill) #f (car maybe-fill))))
      (if (not (and (integer? n) (exact? n) (>= n 0)))
          (assertion-violation 'make-list "expected non-negative exact integer" n)
          (let loop ((i n) (acc '()))
            (if (= i 0) acc (loop (- i 1) (cons fill acc)))))))

  (define (list-tabulate n init-proc)
    (if (not (and (integer? n) (exact? n) (>= n 0)))
        (assertion-violation 'list-tabulate "expected non-negative exact integer" n)
        (if (not (procedure? init-proc))
            (assertion-violation 'list-tabulate "expected procedure" init-proc)
            (let loop ((i (- n 1)) (acc '()))
              (if (< i 0) acc (loop (- i 1) (cons (init-proc i) acc)))))))

  (define (circular-list val1 . vals)
    (let ((head (cons val1 vals)))
      (let loop ((cur head))
        (if (null? (cdr cur))
            (begin (set-cdr! cur head) head)
            (loop (cdr cur))))))

  (define (iota count . maybe-start-step)
    (if (not (and (integer? count) (exact? count) (>= count 0)))
        (assertion-violation 'iota "expected non-negative exact integer count" count)
        (let* ((start (if (null? maybe-start-step) 0 (car maybe-start-step)))
               (step (if (or (null? maybe-start-step) (null? (cdr maybe-start-step)))
                         1
                         (cadr maybe-start-step))))
          (let loop ((i (- count 1)) (acc '()))
            (if (< i 0)
                acc
                (loop (- i 1) (cons (+ start (* i step)) acc)))))))

  (define (proper-list? x)
    (let loop ((slow x) (fast x))
      (cond
        ((null? fast) #t)
        ((not (pair? fast)) #f)
        ((null? (cdr fast)) #t)
        ((not (pair? (cdr fast))) #f)
        (else
         (let ((slow1 (cdr slow))
               (fast2 (cdr (cdr fast))))
           (if (eq? slow1 fast2)
               #f
               (loop slow1 fast2)))))))

  (define (circular-list? x)
    (let loop ((slow x) (fast x))
      (cond
        ((not (pair? fast)) #f)
        ((not (pair? (cdr fast))) #f)
        (else
         (let ((slow1 (cdr slow))
               (fast2 (cdr (cdr fast))))
           (if (eq? slow1 fast2)
               #t
               (loop slow1 fast2)))))))

  (define (dotted-list? x)
    (let loop ((slow x) (fast x))
      (cond
        ((null? fast) #f)
        ((not (pair? fast)) #t)
        ((null? (cdr fast)) #f)
        ((not (pair? (cdr fast))) #t)
        (else
         (let ((slow1 (cdr slow))
               (fast2 (cdr (cdr fast))))
           (if (eq? slow1 fast2)
               #f
               (loop slow1 fast2)))))))

  (define (not-pair? x) (not (pair? x)))

  (define (null-list? l)
    (cond
      ((pair? l) #f)
      ((null? l) #t)
      (else (assertion-violation 'null-list? "argument out of domain" l))))

  (define (list= elt= . lists)
    (if (not (procedure? elt=))
        (assertion-violation 'list= "expected equality procedure" elt=)
        (let outer ((ls lists))
          (if (or (null? ls) (null? (cdr ls)))
              #t
              (let ((a (car ls))
                    (b (cadr ls)))
                (let inner ((xs a) (ys b))
                  (cond
                    ((null? xs) (and (null? ys) (outer (cdr ls))))
                    ((null? ys) #f)
                    ((and (pair? xs) (pair? ys))
                     (and (elt= (car xs) (car ys))
                          (inner (cdr xs) (cdr ys))))
                    (else #f))))))))

  (define (first x) (car x))
  (define (second x) (car (cdr x)))
  (define (third x) (car (cdr (cdr x))))
  (define (fourth x) (car (cdr (cdr (cdr x)))))
  (define (fifth x) (car (cddddr x)))
  (define (sixth x) (cadr (cddddr x)))
  (define (seventh x) (caddr (cddddr x)))
  (define (eighth x) (cadddr (cddddr x)))
  (define (ninth x) (car (cddddr (cddddr x))))
  (define (tenth x) (cadr (cddddr (cddddr x))))

  (define (car+cdr p) (values (car p) (cdr p)))

  (define (take x k)
    (if (not (and (integer? k) (exact? k) (>= k 0)))
        (assertion-violation 'take "expected non-negative exact integer" k)
        (let loop ((cur x) (i k) (acc '()))
          (if (= i 0)
              (reverse acc)
              (if (pair? cur)
                  (loop (cdr cur) (- i 1) (cons (car cur) acc))
                  (assertion-violation 'take "list too short" x k))))))

  (define (drop x k)
    (if (not (and (integer? k) (exact? k) (>= k 0)))
        (assertion-violation 'drop "expected non-negative exact integer" k)
        (let loop ((cur x) (i k))
          (if (= i 0)
              cur
              (if (pair? cur)
                  (loop (cdr cur) (- i 1))
                  (assertion-violation 'drop "list too short" x k))))))

  (define (take! x k)
    (if (not (and (integer? k) (exact? k) (>= k 0)))
        (assertion-violation 'take! "expected non-negative exact integer" k)
        (if (= k 0)
            '()
            (let ((tail (drop x (- k 1))))
              (if (pair? tail)
                  (begin (set-cdr! tail '()) x)
                  (assertion-violation 'take! "list too short" x k))))))

  (define (take-right flist k)
    (if (not (and (integer? k) (exact? k) (>= k 0)))
        (assertion-violation 'take-right "expected non-negative exact integer" k)
        (let ((lead (drop flist k)))
          (let loop ((lag flist) (lead lead))
            (if (pair? lead)
                (loop (cdr lag) (cdr lead))
                lag)))))

  (define (drop-right flist k)
    (if (not (and (integer? k) (exact? k) (>= k 0)))
        (assertion-violation 'drop-right "expected non-negative exact integer" k)
        (let ((lead (drop flist k)))
          (let loop ((lag flist) (lead lead) (acc '()))
            (if (pair? lead)
                (loop (cdr lag) (cdr lead) (cons (car lag) acc))
                (reverse acc))))))

  (define (drop-right! flist k)
    (if (not (and (integer? k) (exact? k) (>= k 0)))
        (assertion-violation 'drop-right! "expected non-negative exact integer" k)
        (let ((lead (drop flist k)))
          (if (not (pair? lead))
              '()
              (let loop ((prev flist) (lead (cdr lead)))
                (if (pair? lead)
                    (loop (cdr prev) (cdr lead))
                    (begin (set-cdr! prev '()) flist)))))))

  (define (split-at x k)
    (if (not (and (integer? k) (exact? k) (>= k 0)))
        (assertion-violation 'split-at "expected non-negative exact integer" k)
        (let loop ((cur x) (i k) (acc '()))
          (if (= i 0)
              (values (reverse acc) cur)
              (if (pair? cur)
                  (loop (cdr cur) (- i 1) (cons (car cur) acc))
                  (assertion-violation 'split-at "list too short" x k))))))

  (define (split-at! x k)
    (if (not (and (integer? k) (exact? k) (>= k 0)))
        (assertion-violation 'split-at! "expected non-negative exact integer" k)
        (if (= k 0)
            (values '() x)
            (let ((prev (drop x (- k 1))))
              (if (not (pair? prev))
                  (assertion-violation 'split-at! "list too short" x k)
                  (let ((tail (cdr prev)))
                    (set-cdr! prev '())
                    (values x tail)))))))

  (define (last-pair p)
    (if (not (pair? p))
        (assertion-violation 'last-pair "expected pair" p)
        (let loop ((cur p))
          (if (pair? (cdr cur))
              (loop (cdr cur))
              cur))))

  (define (last p) (car (last-pair p)))

  (define (length+ x)
    (let loop ((slow x) (fast x) (len 0))
      (cond
        ((null? fast) len)
        ((not (pair? fast)) (assertion-violation 'length+ "expected proper or circular list" x))
        ((null? (cdr fast)) (+ len 1))
        ((not (pair? (cdr fast))) (assertion-violation 'length+ "expected proper or circular list" x))
        (else
         (let ((slow1 (cdr slow))
               (fast2 (cdr (cdr fast))))
           (if (eq? slow1 fast2)
               #f
               (loop slow1 fast2 (+ len 2))))))))

  (define (append! . lists)
    (let loop ((ls lists))
      (cond
        ((null? ls) '())
        ((null? (cdr ls)) (car ls))
        ((null? (car ls)) (loop (cdr ls)))
        (else
         (let ((head (car ls)))
           (let find-end ((cur head) (rest (cdr ls)))
             (let ((tail (last-pair cur)))
               (let next ((rs rest))
                 (cond
                   ((null? rs) head)
                   ((null? (cdr rs)) (set-cdr! tail (car rs)) head)
                   ((null? (car rs)) (next (cdr rs)))
                   (else (set-cdr! tail (car rs))
                         (find-end (car rs) (cdr rs))))))))))))

  (define (concatenate lists)
    (let loop ((ls (reverse lists)) (acc '()))
      (if (null? ls)
          acc
          (loop (cdr ls) (append (car ls) acc)))))

  (define (concatenate! lists)
    (apply append! lists))

  (define (reverse! lis)
    (let loop ((cur lis) (prev '()))
      (if (null? cur)
          prev
          (let ((next (cdr cur)))
            (set-cdr! cur prev)
            (loop next cur)))))

  (define (append-reverse rev-head tail)
    (let loop ((cur rev-head) (acc tail))
      (if (null? cur)
          acc
          (loop (cdr cur) (cons (car cur) acc)))))

  (define (append-reverse! rev-head tail)
    (let loop ((cur rev-head) (acc tail))
      (if (null? cur)
          acc
          (let ((next (cdr cur)))
            (set-cdr! cur acc)
            (loop next cur)))))

  (define (%any-null? ls)
    (let loop ((xs ls))
      (cond
        ((null? xs) #f)
        ((null? (car xs)) #t)
        (else (loop (cdr xs))))))

  (define (%cars+cdrs lists)
    (let loop ((ls lists) (cars '()) (cdrs '()))
      (if (null? ls)
          (values (reverse cars) (reverse cdrs))
          (let ((p (car ls)))
            (loop (cdr ls) (cons (car p) cars) (cons (cdr p) cdrs))))))

  (define (zip clist1 . clists)
    (apply map list clist1 clists))

  (define (unzip1 lis) (map car lis))

  (define (unzip2 lis)
    (let loop ((xs (reverse lis)) (a '()) (b '()))
      (if (null? xs)
          (values a b)
          (let ((e (car xs)))
            (loop (cdr xs) (cons (car e) a) (cons (cadr e) b))))))

  (define (unzip3 lis)
    (let loop ((xs (reverse lis)) (a '()) (b '()) (c '()))
      (if (null? xs)
          (values a b c)
          (let ((e (car xs)))
            (loop (cdr xs) (cons (car e) a) (cons (cadr e) b) (cons (caddr e) c))))))

  (define (unzip4 lis)
    (let loop ((xs (reverse lis)) (a '()) (b '()) (c '()) (d '()))
      (if (null? xs)
          (values a b c d)
          (let ((e (car xs)))
            (loop (cdr xs) (cons (car e) a) (cons (cadr e) b) (cons (caddr e) c) (cons (cadddr e) d))))))

  (define (unzip5 lis)
    (let loop ((xs (reverse lis)) (a '()) (b '()) (c '()) (d '()) (e5 '()))
      (if (null? xs)
          (values a b c d e5)
          (let ((e (car xs)))
            (loop (cdr xs) (cons (car e) a) (cons (cadr e) b) (cons (caddr e) c)
                  (cons (cadddr e) d) (cons (car (cddddr e)) e5))))))

  (define (count pred clist1 . clists)
    (if (null? clists)
        (let loop ((xs clist1) (n 0))
          (if (null? xs)
              n
              (loop (cdr xs) (if (pred (car xs)) (+ n 1) n))))
        (let loop ((ls (cons clist1 clists)) (n 0))
          (if (%any-null? ls)
              n
              (call-with-values
                (lambda () (%cars+cdrs ls))
                (lambda (cars cdrs)
                  (loop cdrs (if (apply pred cars) (+ n 1) n))))))))

  (define (fold kons knil clist1 . clists)
    (if (null? clists)
        (let loop ((xs clist1) (acc knil))
          (if (null? xs)
              acc
              (loop (cdr xs) (kons (car xs) acc))))
        (let loop ((ls (cons clist1 clists)) (acc knil))
          (if (%any-null? ls)
              acc
              (call-with-values
                (lambda () (%cars+cdrs ls))
                (lambda (cars cdrs)
                  (loop cdrs (apply kons (append cars (list acc))))))))))

  (define (fold-right kons knil clist1 . clists)
    (if (null? clists)
        (let loop ((xs clist1))
          (if (null? xs)
              knil
              (kons (car xs) (loop (cdr xs)))))
        (let loop ((ls (cons clist1 clists)))
          (if (%any-null? ls)
              knil
              (call-with-values
                (lambda () (%cars+cdrs ls))
                (lambda (cars cdrs)
                  (apply kons (append cars (list (loop cdrs))))))))))

  (define (pair-fold kons knil clist1 . clists)
    (if (null? clists)
        (let loop ((xs clist1) (acc knil))
          (if (null? xs)
              acc
              (let ((next (cdr xs)))
                (loop next (kons xs acc)))))
        (let loop ((ls (cons clist1 clists)) (acc knil))
          (if (%any-null? ls)
              acc
              (let ((cdrs (map cdr ls)))
                (loop cdrs (apply kons (append ls (list acc)))))))))

  (define (pair-fold-right kons knil clist1 . clists)
    (if (null? clists)
        (let loop ((xs clist1))
          (if (null? xs)
              knil
              (kons xs (loop (cdr xs)))))
        (let loop ((ls (cons clist1 clists)))
          (if (%any-null? ls)
              knil
              (apply kons (append ls (list (loop (map cdr ls)))))))))

  (define (reduce f ridentity lis)
    (if (null? lis)
        ridentity
        (fold f (car lis) (cdr lis))))

  (define (reduce-right f ridentity lis)
    (if (null? lis)
        ridentity
        (let loop ((head (car lis)) (tail (cdr lis)))
          (if (null? tail)
              head
              (f head (loop (car tail) (cdr tail)))))))

  (define (unfold p f g seed . maybe-tail-gen)
    (let ((tail-gen (if (null? maybe-tail-gen)
                        (lambda (x) '())
                        (car maybe-tail-gen))))
      (let loop ((s seed))
        (if (p s)
            (tail-gen s)
            (cons (f s) (loop (g s)))))))

  (define (unfold-right p f g seed . maybe-tail)
    (let ((tail (if (null? maybe-tail) '() (car maybe-tail))))
      (let loop ((s seed) (acc tail))
        (if (p s)
            acc
            (loop (g s) (cons (f s) acc))))))

  (define (map f clist1 . clists)
    (if (null? clists)
        (let loop ((xs clist1) (acc '()))
          (if (null? xs)
              (reverse acc)
              (loop (cdr xs) (cons (f (car xs)) acc))))
        (let loop ((ls (cons clist1 clists)) (acc '()))
          (if (%any-null? ls)
              (reverse acc)
              (call-with-values
                (lambda () (%cars+cdrs ls))
                (lambda (cars cdrs)
                  (loop cdrs (cons (apply f cars) acc))))))))

  (define (for-each f clist1 . clists)
    (if (null? clists)
        (let loop ((xs clist1))
          (if (null? xs)
              (if #f #f)
              (begin (f (car xs)) (loop (cdr xs)))))
        (let loop ((ls (cons clist1 clists)))
          (if (%any-null? ls)
              (if #f #f)
              (call-with-values
                (lambda () (%cars+cdrs ls))
                (lambda (cars cdrs)
                  (apply f cars)
                  (loop cdrs)))))))

  (define (map-in-order f clist1 . clists)
    (apply map f clist1 clists))

  (define (append-map f clist1 . clists)
    (concatenate (apply map f clist1 clists)))

  (define (append-map! f clist1 . clists)
    (concatenate! (apply map f clist1 clists)))

  (define (map! f clist1 . clists)
    (if (null? clists)
        (let loop ((xs clist1))
          (if (null? xs)
              clist1
              (begin
                (set-car! xs (f (car xs)))
                (loop (cdr xs)))))
        (let loop ((cur clist1) (rest clists))
          (if (or (null? cur) (%any-null? rest))
              clist1
              (call-with-values
                (lambda () (%cars+cdrs rest))
                (lambda (cars cdrs)
                  (set-car! cur (apply f (cons (car cur) cars)))
                  (loop (cdr cur) cdrs)))))))

  (define (pair-for-each f clist1 . clists)
    (if (null? clists)
        (let loop ((xs clist1))
          (if (null? xs)
              (if #f #f)
              (let ((next (cdr xs)))
                (f xs)
                (loop next))))
        (let loop ((ls (cons clist1 clists)))
          (if (%any-null? ls)
              (if #f #f)
              (let ((cdrs (map cdr ls)))
                (apply f ls)
                (loop cdrs))))))

  (define (filter-map f clist1 . clists)
    (if (null? clists)
        (let loop ((xs clist1) (acc '()))
          (if (null? xs)
              (reverse acc)
              (let ((v (f (car xs))))
                (loop (cdr xs) (if v (cons v acc) acc)))))
        (let loop ((ls (cons clist1 clists)) (acc '()))
          (if (%any-null? ls)
              (reverse acc)
              (call-with-values
                (lambda () (%cars+cdrs ls))
                (lambda (cars cdrs)
                  (let ((v (apply f cars)))
                    (loop cdrs (if v (cons v acc) acc)))))))))

  (define (filter pred lis)
    (let loop ((xs lis) (acc '()))
      (if (null? xs)
          (reverse acc)
          (let ((x (car xs)))
            (loop (cdr xs) (if (pred x) (cons x acc) acc))))))

  (define (remove pred lis)
    (let loop ((xs lis) (acc '()))
      (if (null? xs)
          (reverse acc)
          (let ((x (car xs)))
            (loop (cdr xs) (if (pred x) acc (cons x acc)))))))

  (define (partition pred lis)
    (let loop ((xs lis) (ts '()) (fs '()))
      (if (null? xs)
          (values (reverse ts) (reverse fs))
          (let ((x (car xs)))
            (if (pred x)
                (loop (cdr xs) (cons x ts) fs)
                (loop (cdr xs) ts (cons x fs)))))))

  (define (filter! pred lis)
    (let find-head ((xs lis))
      (cond
        ((null? xs) '())
        ((not (pred (car xs))) (find-head (cdr xs)))
        (else
         (let loop ((prev xs) (cur (cdr xs)))
           (cond
             ((null? cur) xs)
             ((pred (car cur))
              (set-cdr! prev cur)
              (loop cur (cdr cur)))
             (else
              (let skip ((s (cdr cur)))
                (cond
                  ((null? s) (set-cdr! prev '()) xs)
                  ((pred (car s))
                   (set-cdr! prev s)
                   (loop s (cdr s)))
                  (else (skip (cdr s))))))))))))

  (define (remove! pred lis)
    (filter! (lambda (x) (not (pred x))) lis))

  (define (partition! pred lis)
    (let loop ((cur lis) (t-head #f) (t-tail #f) (f-head #f) (f-tail #f))
      (if (null? cur)
          (begin
            (if t-tail (set-cdr! t-tail '()) #f)
            (if f-tail (set-cdr! f-tail '()) #f)
            (values (or t-head '()) (or f-head '())))
          (let ((next (cdr cur)))
            (if (pred (car cur))
                (if t-tail
                    (begin (set-cdr! t-tail cur) (loop next t-head cur f-head f-tail))
                    (loop next cur cur f-head f-tail))
                (if f-tail
                    (begin (set-cdr! f-tail cur) (loop next t-head t-tail f-head cur))
                    (loop next t-head t-tail cur cur)))))))

  (define (find-tail pred clist)
    (let loop ((xs clist))
      (cond
        ((null? xs) #f)
        ((pred (car xs)) xs)
        (else (loop (cdr xs))))))

  (define (find pred clist)
    (let ((tail (find-tail pred clist)))
      (and tail (car tail))))

  (define (any pred clist1 . clists)
    (if (null? clists)
        (if (null? clist1)
            #f
            (let loop ((xs clist1))
              (if (null? (cdr xs))
                  (pred (car xs))
                  (let ((v (pred (car xs))))
                    (if v v (loop (cdr xs)))))))
        (let ((ls0 (cons clist1 clists)))
          (if (%any-null? ls0)
              #f
              (let loop ((ls ls0))
                (call-with-values
                  (lambda () (%cars+cdrs ls))
                  (lambda (cars cdrs)
                    (if (%any-null? cdrs)
                        (apply pred cars)
                        (let ((v (apply pred cars)))
                          (if v v (loop cdrs)))))))))))

  (define (every pred clist1 . clists)
    (if (null? clists)
        (if (null? clist1)
            #t
            (let loop ((xs clist1))
              (if (null? (cdr xs))
                  (pred (car xs))
                  (and (pred (car xs)) (loop (cdr xs))))))
        (let ((ls0 (cons clist1 clists)))
          (if (%any-null? ls0)
              #t
              (let loop ((ls ls0))
                (call-with-values
                  (lambda () (%cars+cdrs ls))
                  (lambda (cars cdrs)
                    (if (%any-null? cdrs)
                        (apply pred cars)
                        (and (apply pred cars) (loop cdrs))))))))))

  (define (list-index pred clist1 . clists)
    (if (null? clists)
        (let loop ((xs clist1) (i 0))
          (cond
            ((null? xs) #f)
            ((pred (car xs)) i)
            (else (loop (cdr xs) (+ i 1)))))
        (let loop ((ls (cons clist1 clists)) (i 0))
          (if (%any-null? ls)
              #f
              (call-with-values
                (lambda () (%cars+cdrs ls))
                (lambda (cars cdrs)
                  (if (apply pred cars)
                      i
                      (loop cdrs (+ i 1)))))))))

  (define (take-while pred clist)
    (let loop ((xs clist) (acc '()))
      (if (and (pair? xs) (pred (car xs)))
          (loop (cdr xs) (cons (car xs) acc))
          (reverse acc))))

  (define (take-while! pred clist)
    (if (or (null? clist) (not (pred (car clist))))
        '()
        (let loop ((prev clist) (cur (cdr clist)))
          (if (and (pair? cur) (pred (car cur)))
              (loop cur (cdr cur))
              (begin (set-cdr! prev '()) clist)))))

  (define (drop-while pred clist)
    (let loop ((xs clist))
      (if (and (pair? xs) (pred (car xs)))
          (loop (cdr xs))
          xs)))

  (define (span pred clist)
    (let loop ((xs clist) (acc '()))
      (if (and (pair? xs) (pred (car xs)))
          (loop (cdr xs) (cons (car xs) acc))
          (values (reverse acc) xs))))

  (define (span! pred clist)
    (if (or (null? clist) (not (pred (car clist))))
        (values '() clist)
        (let loop ((prev clist) (cur (cdr clist)))
          (if (and (pair? cur) (pred (car cur)))
              (loop cur (cdr cur))
              (begin
                (set-cdr! prev '())
                (values clist cur))))))

  (define (break pred clist)
    (span (lambda (x) (not (pred x))) clist))

  (define (break! pred clist)
    (span! (lambda (x) (not (pred x))) clist))

  (define (member x lis . maybe=)
    (let ((= (if (null? maybe=) equal? (car maybe=))))
      (let loop ((xs lis))
        (cond
          ((null? xs) #f)
          ((= x (car xs)) xs)
          (else (loop (cdr xs)))))))

  (define (delete x lis . maybe=)
    (let ((= (if (null? maybe=) equal? (car maybe=))))
      (remove (lambda (y) (= x y)) lis)))

  (define (delete! x lis . maybe=)
    (let ((= (if (null? maybe=) equal? (car maybe=))))
      (remove! (lambda (y) (= x y)) lis)))

  (define (delete-duplicates lis . maybe=)
    (let ((= (if (null? maybe=) equal? (car maybe=))))
      (let loop ((xs lis) (acc '()))
        (if (null? xs)
            (reverse acc)
            (let ((x (car xs)))
              (if (member x acc =)
                  (loop (cdr xs) acc)
                  (loop (cdr xs) (cons x acc))))))))

  (define (delete-duplicates! lis . maybe=)
    (let ((= (if (null? maybe=) equal? (car maybe=))))
      (let loop ((cur lis))
        (if (pair? cur)
            (begin
              (set-cdr! cur (delete! (car cur) (cdr cur) =))
              (loop (cdr cur)))
            #f))
      lis))

  (define (assoc key alist . maybe=)
    (let ((= (if (null? maybe=) equal? (car maybe=))))
      (let loop ((xs alist))
        (if (null? xs)
            #f
            (let ((entry (car xs)))
              (if (= key (car entry))
                  entry
                  (loop (cdr xs))))))))

  (define (alist-cons key datum alist)
    (cons (cons key datum) alist))

  (define (alist-copy alist)
    (map (lambda (p) (cons (car p) (cdr p))) alist))

  (define (alist-delete key alist . maybe=)
    (let ((= (if (null? maybe=) equal? (car maybe=))))
      (remove (lambda (entry) (= key (car entry))) alist)))

  (define (alist-delete! key alist . maybe=)
    (let ((= (if (null? maybe=) equal? (car maybe=))))
      (remove! (lambda (entry) (= key (car entry))) alist)))

  (define (%lset-mem? = x lis)
    (let loop ((xs lis))
      (cond
        ((null? xs) #f)
        ((= x (car xs)) #t)
        (else (loop (cdr xs))))))

  (define (lset<= = . lists)
    (let outer ((ls lists))
      (if (or (null? ls) (null? (cdr ls)))
          #t
          (let ((a (car ls))
                (b (cadr ls)))
            (and (or (eq? a b)
                     (every (lambda (x) (%lset-mem? = x b)) a))
                 (outer (cdr ls)))))))

  (define (lset= = . lists)
    (let outer ((ls lists))
      (if (or (null? ls) (null? (cdr ls)))
          #t
          (let ((a (car ls))
                (b (cadr ls)))
            (and (or (eq? a b)
                     (and (every (lambda (x) (%lset-mem? = x b)) a)
                          (every (lambda (x) (%lset-mem? = x a)) b)))
                 (outer (cdr ls)))))))

  (define (lset-adjoin = lis . elts)
    (let loop ((es elts) (acc lis))
      (if (null? es)
          acc
          (let ((e (car es)))
            (loop (cdr es) (if (%lset-mem? = e acc) acc (cons e acc)))))))

  (define (lset-union = . lists)
    (reduce (lambda (b a)
              (if (null? a)
                  b
                  (let loop ((xs b) (acc a))
                    (if (null? xs)
                        acc
                        (let ((x (car xs)))
                          (loop (cdr xs) (if (%lset-mem? = x acc) acc (cons x acc))))))))
            '()
            lists))

  (define (lset-union! = . lists)
    (reduce (lambda (b a)
              (cond
                ((null? a) b)
                ((null? b) a)
                (else
                 (let loop ((xs b) (acc a))
                   (if (null? xs)
                       acc
                       (let ((next (cdr xs)))
                         (if (%lset-mem? = (car xs) acc)
                             (loop next acc)
                             (begin (set-cdr! xs acc) (loop next xs)))))))))
            '()
            lists))

  (define (lset-intersection = lis1 . lists)
    (let ((lists (delete lis1 lists eq?)))
      (cond
        ((any null? lists) '())
        ((null? lists) lis1)
        (else
         (filter (lambda (x) (every (lambda (l) (%lset-mem? = x l)) lists)) lis1)))))

  (define (lset-intersection! = lis1 . lists)
    (let ((lists (delete lis1 lists eq?)))
      (cond
        ((any null? lists) '())
        ((null? lists) lis1)
        (else
         (filter! (lambda (x) (every (lambda (l) (%lset-mem? = x l)) lists)) lis1)))))

  (define (lset-difference = lis1 . lists)
    (let ((lists (filter pair? lists)))
      (cond
        ((null? lists) lis1)
        ((memq lis1 lists) '())
        (else
         (remove (lambda (x) (any (lambda (l) (%lset-mem? = x l)) lists)) lis1)))))

  (define (lset-difference! = lis1 . lists)
    (let ((lists (filter pair? lists)))
      (cond
        ((null? lists) lis1)
        ((memq lis1 lists) '())
        (else
         (remove! (lambda (x) (any (lambda (l) (%lset-mem? = x l)) lists)) lis1)))))

  (define (lset-xor = . lists)
    (reduce (lambda (b a)
              (let ((a-in-b (remove (lambda (x) (%lset-mem? = x b)) a))
                    (b-in-a (remove (lambda (x) (%lset-mem? = x a)) b)))
                (cond
                  ((null? a-in-b) b-in-a)
                  ((null? b-in-a) a-in-b)
                  (else (append b-in-a a-in-b)))))
            '()
            lists))

  (define (lset-xor! = . lists)
    (reduce (lambda (b a)
              (let ((a-only (remove! (lambda (x) (%lset-mem? = x b)) a))
                    (b-only (remove! (lambda (x) (%lset-mem? = x a)) b)))
                (append! b-only a-only)))
            '()
            lists))

  (define (lset-diff+intersection = lis1 . lists)
    (cond
      ((every null-list? lists) (values lis1 '()))
      ((memq lis1 lists) (values '() lis1))
      (else
       (partition (lambda (x) (not (any (lambda (l) (%lset-mem? = x l)) lists))) lis1))))

  (define (lset-diff+intersection! = lis1 . lists)
    (cond
      ((every null-list? lists) (values lis1 '()))
      ((memq lis1 lists) (values '() lis1))
      (else
       (partition! (lambda (x) (not (any (lambda (l) (%lset-mem? = x l)) lists))) lis1))))
)
