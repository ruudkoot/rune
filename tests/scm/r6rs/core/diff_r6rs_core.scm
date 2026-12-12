#!r6rs
(import
  (rnrs base)
  (for (rnrs base) expand)
  (rnrs control)
  (rnrs exceptions)
  (rnrs conditions)
  (rnrs records procedural)
  (rnrs records inspection)
  (rnrs records syntactic)
  (for (rnrs syntax-case) expand))

(define-syntax catch-cond
  (syntax-rules ()
    ((_ expr)
     (guard (e
              ((assertion-violation? e) 'assertion)
              ((error? e) 'error)
              ((non-continuable-violation? e) 'non-continuable)
              ((condition? e) 'other-cond))
       (list 'ok expr)))))

;; ---- 1. (rnrs base) numeric tower ----
(define t-divmod
  (list
    (call-with-values (lambda () (div-and-mod 123 10)) list)
    (call-with-values (lambda () (div-and-mod -123 10)) list)
    (call-with-values (lambda () (div-and-mod 123 -10)) list)
    (call-with-values (lambda () (div-and-mod -123 -10)) list)
    (div -123 10) (mod -123 10)
    (div 123 -10) (mod 123 -10)
    (call-with-values (lambda () (div0-and-mod0 5 10)) list)
    (call-with-values (lambda () (div0-and-mod0 -5 10)) list)
    (call-with-values (lambda () (div0-and-mod0 5 -10)) list)
    (call-with-values (lambda () (div0-and-mod0 -5 -10)) list)
    (div0 123 10) (mod0 123 10)
    (div0 -123 10) (mod0 -123 10)
    (div -123.0 10) (mod -123.0 10)))

(define t-num-preds
  (list
    (real-valued? 3) (real-valued? 3+0.0i) (real-valued? 3+1i) (real-valued? +nan.0+0.0i)
    (rational-valued? 3+0.0i) (rational-valued? 1/2+0i) (rational-valued? +inf.0) (rational-valued? +nan.0)
    (integer-valued? 3.0+0.0i) (integer-valued? 3.5+0.0i) (integer-valued? +inf.0) (integer-valued? +nan.0)
    (finite? 42) (finite? +inf.0) (finite? +nan.0)
    (infinite? 42) (infinite? +inf.0) (infinite? -inf.0) (infinite? +nan.0)
    (nan? 42) (nan? +inf.0) (nan? +nan.0)
    (catch-cond (finite? 1+inf.0i))
    (catch-cond (infinite? 1+inf.0i))
    (catch-cond (nan? 1+nan.0i))))

(define t-num-ops
  (list
    (floor -3.5) (ceiling -3.5) (truncate -3.5) (round -3.5) (round 2.5) (round 3.5)
    (rationalize 3/10 1/10)
    (call-with-values (lambda () (exact-integer-sqrt 20)) list)
    (call-with-values (lambda () (exact-integer-sqrt 0)) list)
    (expt 2 10) (expt 0 0) (expt 0 5)
    (exact (log 1)) (exact (log 8 2))
    (exact (exp 0)) (exact (sin 0)) (exact (cos 0)) (exact (tan 0))
    (exact (asin 0)) (exact (acos 1)) (exact (atan 0))
    (sqrt 9/16) (exact? (sqrt 9/16))
    (number->string 255 10)
    (string->number "ff" 16)
    (catch-cond (/ 1 0))))

;; ---- 2. (rnrs base) core forms, equality, vectors, strings, lists ----
(define t-base-ops
  (list
    (boolean=? #t #t #t) (boolean=? #t #f #t)
    (symbol=? 'a 'a 'a) (symbol=? 'a 'b 'a)
    (letrec* ((a 1) (b (+ a 2)) (c (* b 3))) (list a b c))
    (letrec* ((even? (lambda (n) (if (= n 0) #t (odd? (- n 1)))))
              (odd? (lambda (n) (if (= n 0) #f (even? (- n 1))))))
      (even? 8))
    (begin (assert (+ 40 2)) 'assert-ok)
    (catch-cond (assert #f))
    (guard (e ((error? e)
               (list 'error (who-condition? e)
                     (if (who-condition? e) (condition-who e) #f)
                     (message-condition? e)
                     (condition-message e)
                     (irritants-condition? e)
                     (condition-irritants e))))
      (error 'my-fn "boom" 1 2))
    (guard (e ((assertion-violation? e)
               (list 'assertion (who-condition? e)
                     (if (who-condition? e) (condition-who e) #f)
                     (message-condition? e)
                     (condition-message e)
                     (irritants-condition? e)
                     (condition-irritants e))))
      (assertion-violation 'my-fn "bad arg" 'x))
    (vector-map (lambda (x y) (+ x y)) '#(1 2 3) '#(10 20 30))
    (let ((acc '()))
      (vector-for-each (lambda (x y) (set! acc (cons (+ x y) acc))) '#(1 2 3) '#(4 5 6))
      acc)
    (let ((acc '()))
      (string-for-each (lambda (c1 c2) (set! acc (cons (list c1 c2) acc))) "abc" "xyz")
      acc)
    (map + '(1 2 3) '(10 20 30))
    (caaaar '((((42)))))
    (cddddr '(1 2 3 4 5))))

(define t-id-syntax
  (let ((x 10))
    (define-syntax x-box
      (identifier-syntax
        (var x)
        ((set! var e) (set! x (* 2 e)))))
    (let ((before x-box))
      (set! x-box 21)
      (list before x x-box))))

;; ---- 3. (rnrs control) ----
(define t-control
  (let ((log '()))
    (when #t (set! log (cons 'w1 log)) (set! log (cons 'w2 log)))
    (when #f (set! log (cons 'bad log)))
    (unless #f (set! log (cons 'u1 log)))
    (unless #t (set! log (cons 'bad log)))
    (let ((do-res
            (do ((i 0 (+ i 1))
                 (s 0 (+ s i)))
                ((= i 5) s)))
          (cl
            (case-lambda
              (() 'zero)
              ((x) (list 'one x))
              ((x y . rest) (list 'many x y rest)))))
      (list (reverse log) do-res (cl) (cl 7) (cl 1 2 3 4)))))

;; ---- 4. (rnrs exceptions) & (rnrs conditions) ----
(define-condition-type &my-err &error
  make-my-err my-err?
  (code my-err-code))

(define t-exn-cond
  (let* ((c1 (condition (make-error) (make-who-condition 'w) (make-message-condition "m")
                        (make-irritants-condition '(1 2))))
         (c2 (condition c1 (make-my-err 99)))
         (simples (simple-conditions c2)))
    (list
      (condition? c1)
      (condition? (condition))
      (length (simple-conditions (condition)))
      (condition? 42)
      (error? c2)
      (serious-condition? c2)
      (who-condition? c2) (condition-who c2)
      (message-condition? c2) (condition-message c2)
      (irritants-condition? c2) (condition-irritants c2)
      (my-err? c2) (my-err-code c2)
      (length simples)
      (warning? (make-warning))
      (violation? (make-violation))
      (assertion-violation? (make-assertion-violation))
      (non-continuable-violation? (make-non-continuable-violation))
      (implementation-restriction-violation? (make-implementation-restriction-violation))
      (lexical-violation? (make-lexical-violation))
      (let ((s (make-syntax-violation 'form 'sub)))
        (list (syntax-violation? s) (syntax-violation-form s) (syntax-violation-subform s)))
      (undefined-violation? (make-undefined-violation))
      (my-err? c2)
      ;; with-exception-handler + raise-continuable
      (with-exception-handler
        (lambda (e) (+ e 100))
        (lambda ()
          (+ 1 (raise-continuable 20))))
      ;; guard => and multiple values
      (call-with-values
        (lambda ()
          (guard (e ((and (pair? e) (pair? (car e)) (eq? (caar e) 'k) (car e)) => cdr))
            (raise '((k . 77)))))
        list)
      ;; non-continuable exception when handler returns from raise
      (guard (e ((non-continuable-violation? e) 'caught-non-cont))
        (with-exception-handler
          (lambda (e) 'ignored-return)
          (lambda () (raise 'boom)))))))

;; ---- 5. (rnrs records procedural / inspection / syntactic) ----
(define-record-type point
  (fields x (mutable y)))

(define-record-type (point3d make-p3d p3d?)
  (parent point)
  (fields z)
  (protocol
    (lambda (n)
      (lambda (x y z)
        ((n x (* y 10)) (+ z 1))))))

(define-record-type secret-box
  (fields val)
  (opaque #t)
  (sealed #t))

(define-record-type ng-a
  (fields a (mutable b))
  (nongenerative my-ng-uid-19))

(define ng-rtd-2
  (make-record-type-descriptor 'ng-a #f 'my-ng-uid-19 #f #f '#((immutable a) (mutable b))))

(define t-records
  (let* ((p (make-point 3 4))
         (p3 (make-p3d 3 4 5))
         (sb (make-secret-box 'hi))
         (na (make-ng-a 1 2))
         (nb ((record-constructor (make-record-constructor-descriptor ng-rtd-2 #f #f)) 1 2))
         (prtd (make-record-type-descriptor 'dyn #f #f #f #f '#((immutable a) (mutable b))))
         (prcd (make-record-constructor-descriptor prtd #f #f))
         (dmk (record-constructor prcd))
         (dpred (record-predicate prtd))
         (da (record-accessor prtd 0))
         (db (record-accessor prtd 1))
         (dsetb (record-mutator prtd 1))
         (dinst (dmk 10 20)))
    (point-y-set! p 40)
    (dsetb dinst 200)
    (list
      (point? p) (point? p3) (p3d? p) (p3d? p3)
      (point-x p) (point-y p)
      (point-x p3) (point-y p3) (point3d-z p3)
      (vector? p) (vector? sb) (vector? (record-type-descriptor point))
      (record? p) (record? p3) (record? sb) (record? '#(1 2))
      (eq? (record-rtd p) (record-type-descriptor point))
      (catch-cond (record-rtd sb))
      (record-type-name (record-type-descriptor point3d))
      (eq? (record-type-parent (record-type-descriptor point3d))
           (record-type-descriptor point))
      (record-type-sealed? (record-type-descriptor secret-box))
      (record-type-opaque? (record-type-descriptor secret-box))
      (record-type-generative? (record-type-descriptor point))
      (record-type-generative? (record-type-descriptor ng-a))
      (record-type-uid (record-type-descriptor ng-a))
      (eq? (record-type-descriptor ng-a) ng-rtd-2)
      (ng-a? nb)
      (record-type-field-names (record-type-descriptor point3d))
      (record-field-mutable? (record-type-descriptor point) 0)
      (record-field-mutable? (record-type-descriptor point) 1)
      (equal? (make-point 1 2) (make-point 1 2))
      (dpred dinst) (da dinst) (db dinst)
      ;; sealed parent rejection
      (catch-cond (make-record-type-descriptor 'sub (record-type-descriptor secret-box) #f #f #f '#()))
      ;; immutable mutator rejection
      (catch-cond (record-mutator prtd 0)))))

;; ---- 6. (rnrs syntax-case) ----
(define-syntax qs-mac
  (lambda (stx)
    (syntax-case stx ()
      ((_ x y ...)
       (with-syntax ((rev (datum->syntax #'x (reverse (syntax->datum #'(y ...))))))
         (quasisyntax
           (list (quote (unsyntax #'x)) (quote ((unsyntax-splicing (syntax->datum #'rev)))))))))))

(define t-syntax-case
  (let ((acc '())
        (target 10))
    (define-syntax vtrans
      (make-variable-transformer
        (lambda (stx)
          (syntax-case stx (set!)
            ((set! _ e) #'(set! target (+ e 100)))
            (id (identifier? #'id) #'target)))))
    (let-syntax ((check-ids
                   (lambda (stx)
                     (syntax-case stx ()
                       ((_ a b)
                        (let ((ts (generate-temporaries '(t1 t2))))
                          (with-syntax ((t1 (car ts)) (t2 (car (cdr ts))))
                            #`(list (let ((t1 1) (t2 2)) (+ t1 t2))
                                    #,(bound-identifier=? #'a #'b)
                                    #,(free-identifier=? #'a #'b)
                                    #,(identifier? #'a)))))))))
      (let ((v0 vtrans))
        (set! vtrans 23)
        (list
          (qs-mac a 1 2 3)
          (check-ids foo foo)
          (list v0 vtrans target))))))

;; Emit final deterministic result value
(list
  'divmod t-divmod
  'num-preds t-num-preds
  'num-ops t-num-ops
  'base-ops t-base-ops
  'id-syntax t-id-syntax
  'control t-control
  'exn-cond t-exn-cond
  'records t-records
  'syntax-case t-syntax-case)
