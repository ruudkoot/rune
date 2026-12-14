#!r6rs
(library (srfi 95)
  (export sorted? merge merge! sort sort!)
  (import (rnrs base (6))
          (rnrs control (6))
          (rnrs mutable-pairs (6))
          (only (rnrs r5rs (6)) quotient))

  (define (%srfi-error msg . args)
    (apply assertion-violation 'srfi-95 msg args))
  (define %quotient quotient)

;;; SRFI-95: Sorting and Merging
;;; Expects: %srfi-error, %quotient, set-cdr!

(define (%key-fn who maybe-key)
  (cond
    ((null? maybe-key) #f)
    ((null? (cdr maybe-key))
     (let ((k (car maybe-key)))
       (if (procedure? k)
           k
           (%srfi-error "expected key procedure" who k))))
    (else (%srfi-error "too many arguments" who maybe-key))))

(define (%check-pred who p)
  (unless (procedure? p)
    (%srfi-error "expected predicate procedure" who p)))

(define (sorted? seq less? . maybe-key)
  (%check-pred 'sorted? less?)
  (let ((key (%key-fn 'sorted? maybe-key)))
    (cond
      ((null? seq) #t)
      ((pair? seq)
       (if key
           (let loop ((prev-k (key (car seq))) (cur (cdr seq)))
             (cond
               ((null? cur) #t)
               ((pair? cur)
                (let ((cur-k (key (car cur))))
                  (if (less? cur-k prev-k)
                      #f
                      (loop cur-k (cdr cur)))))
               (else (%srfi-error "expected proper list" 'sorted? seq))))
           (let loop ((prev (car seq)) (cur (cdr seq)))
             (cond
               ((null? cur) #t)
               ((pair? cur)
                (let ((x (car cur)))
                  (if (less? x prev)
                      #f
                      (loop x (cdr cur)))))
               (else (%srfi-error "expected proper list" 'sorted? seq))))))
      ((vector? seq)
       (let ((n (vector-length seq)))
         (if (<= n 1)
             #t
             (if key
                 (let loop ((i 1) (prev-k (key (vector-ref seq 0))))
                   (if (= i n)
                       #t
                       (let ((cur-k (key (vector-ref seq i))))
                         (if (less? cur-k prev-k)
                             #f
                             (loop (+ i 1) cur-k)))))
                 (let loop ((i 1) (prev (vector-ref seq 0)))
                   (if (= i n)
                       #t
                       (let ((x (vector-ref seq i)))
                         (if (less? x prev)
                             #f
                             (loop (+ i 1) x)))))))))
      (else (%srfi-error "expected list or vector" 'sorted? seq)))))

(define (%merge-lists a b less? key)
  (let loop ((a a) (b b) (acc '()))
    (cond
      ((null? a)
       (let tail ((xs acc) (res b))
         (if (null? xs) res (tail (cdr xs) (cons (car xs) res)))))
      ((null? b)
       (let tail ((xs acc) (res a))
         (if (null? xs) res (tail (cdr xs) (cons (car xs) res)))))
      (else
       (let ((xa (car a)) (xb (car b)))
         (if (if key
                 (less? (key xb) (key xa))
                 (less? xb xa))
             (loop a (cdr b) (cons xb acc))
             (loop (cdr a) b (cons xa acc))))))))

(define (merge a b less? . maybe-key)
  (%check-pred 'merge less?)
  (let ((key (%key-fn 'merge maybe-key)))
    (%merge-lists a b less? key)))

(define (%merge-lists! a b less? key)
  (cond
    ((null? a) b)
    ((null? b) a)
    (else
     (let ((takes-b? (lambda (xa xb)
                       (if key
                           (less? (key xb) (key xa))
                           (less? xb xa)))))
       (let ((head (if (takes-b? (car a) (car b)) b a)))
         (let loop ((tail head)
                    (a (if (eq? head a) (cdr a) a))
                    (b (if (eq? head b) (cdr b) b)))
           (cond
             ((null? a) (set-cdr! tail b) head)
             ((null? b) (set-cdr! tail a) head)
             ((takes-b? (car a) (car b))
              (set-cdr! tail b)
              (loop b a (cdr b)))
             (else
              (set-cdr! tail a)
              (loop a (cdr a) b)))))))))

(define (merge! a b less? . maybe-key)
  (%check-pred 'merge! less?)
  (let ((key (%key-fn 'merge! maybe-key)))
    (%merge-lists! a b less? key)))

(define (%sort-list lst less? key)
  (let ((n (length lst)))
    (define (step lst len)
      (cond
        ((= len 0) (values '() lst))
        ((= len 1) (values (list (car lst)) (cdr lst)))
        (else
         (let ((half (%quotient len 2)))
           (call-with-values
             (lambda () (step lst half))
             (lambda (left rest)
               (call-with-values
                 (lambda () (step rest (- len half)))
                 (lambda (right tail)
                   (values (%merge-lists left right less? key) tail)))))))))
    (call-with-values
      (lambda () (step lst n))
      (lambda (sorted _) sorted))))

(define (%sort-list! lst less? key)
  (if (null? lst)
      '()
      (let ((n (length lst)))
        (define (step lst len)
          (cond
            ((= len 1)
             (let ((tail (cdr lst)))
               (set-cdr! lst '())
               (values lst tail)))
            (else
             (let ((half (%quotient len 2)))
               (call-with-values
                 (lambda () (step lst half))
                 (lambda (left rest)
                   (call-with-values
                     (lambda () (step rest (- len half)))
                     (lambda (right tail)
                       (values (%merge-lists! left right less? key) tail)))))))))
        (call-with-values
          (lambda () (step lst n))
          (lambda (sorted _) sorted)))))

(define (%sort-vector! vec less? key)
  (let ((n (vector-length vec)))
    (when (> n 1)
      (let ((tmp (make-vector n)))
        (define (msort lo hi)
          (when (> (- hi lo) 1)
            (let ((mid (%quotient (+ lo hi) 2)))
              (msort lo mid)
              (msort mid hi)
              (let copy ((i lo))
                (when (< i hi)
                  (vector-set! tmp i (vector-ref vec i))
                  (copy (+ i 1))))
              (let merge-vec ((i lo) (j mid) (k lo))
                (cond
                  ((= i mid)
                   (let tail ((j j) (k k))
                     (when (< j hi)
                       (vector-set! vec k (vector-ref tmp j))
                       (tail (+ j 1) (+ k 1)))))
                  ((= j hi)
                   (let tail ((i i) (k k))
                     (when (< i mid)
                       (vector-set! vec k (vector-ref tmp i))
                       (tail (+ i 1) (+ k 1)))))
                  (else
                   (let ((vi (vector-ref tmp i))
                         (vj (vector-ref tmp j)))
                     (if (if key
                             (less? (key vj) (key vi))
                             (less? vj vi))
                         (begin
                           (vector-set! vec k vj)
                           (merge-vec i (+ j 1) (+ k 1)))
                         (begin
                           (vector-set! vec k vi)
                           (merge-vec (+ i 1) j (+ k 1)))))))))))
        (msort 0 n)))
    vec))

(define (sort seq less? . maybe-key)
  (%check-pred 'sort less?)
  (let ((key (%key-fn 'sort maybe-key)))
    (cond
      ((null? seq) '())
      ((pair? seq) (%sort-list seq less? key))
      ((vector? seq)
       (let* ((n (vector-length seq))
              (v (make-vector n)))
         (let cp ((i 0))
           (when (< i n)
             (vector-set! v i (vector-ref seq i))
             (cp (+ i 1))))
         (%sort-vector! v less? key)))
      (else (%srfi-error "expected list or vector" 'sort seq)))))

(define (sort! seq less? . maybe-key)
  (%check-pred 'sort! less?)
  (let ((key (%key-fn 'sort! maybe-key)))
    (cond
      ((null? seq) '())
      ((pair? seq) (%sort-list! seq less? key))
      ((vector? seq) (%sort-vector! seq less? key))
      (else (%srfi-error "expected list or vector" 'sort! seq)))))
)
