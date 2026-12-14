;;; IEEE 1178-1990 Core Forms, Equivalence, and TCO Test Suite

(define *failures* 0)
(define *checks* 0)

(define (check name actual expected)
  (set! *checks* (+ *checks* 1))
  (if (not (equal? actual expected))
      (begin
        (set! *failures* (+ *failures* 1))
        (display "FAIL ")
        (display name)
        (display ": expected ")
        (write expected)
        (display " got ")
        (write actual)
        (newline))))

(define (check-true name val)
  (set! *checks* (+ *checks* 1))
  (if (not val)
      (begin
        (set! *failures* (+ *failures* 1))
        (display "FAIL ")
        (display name)
        (display ": expected truthy, got ")
        (write val)
        (newline))))

(DEFINE CaSeTestVar 123)
(define (make-counter init)
  (let ((n init))
    (lambda (delta)
      (set! n (+ n delta))
      n)))
(define c1 (make-counter 10))

(define (with-internal-defs x)
  (define (sq a) (* a a))
  (define y (+ x 1))
  (+ (sq x) (sq y)))
(begin
  (define spliced-a 7)
  (define spliced-b 8))

(define (tco-even n)
  (if (= n 0) #t (tco-odd (- n 1))))
(define (tco-odd n)
  (if (= n 0) #f (tco-even (- n 1))))

;; 1. Case-insensitivity (IEEE 2)
(check "case-fold var" casetestvar 123)
(check "case-fold sym" (eq? 'HeLlO 'hello) #t)
(check "case-fold quoted list" '(A b C) '(a B c))

;; 2. Booleans and truthiness (IEEE 4.1.5, 6.1)
(check "false distinct from nil" (eq? #f '()) #f)
(check "eqv? false nil" (eqv? #f '()) #f)
(check "boolean? nil" (boolean? '()) #f)
(check "null? false" (null? #f) #f)
(check "boolean? #t" (boolean? #t) #t)
(check "boolean? #f" (boolean? #f) #t)
(check "not #f" (not #f) #t)
(check "not #t" (not #t) #f)
(check "not nil" (not '()) #f)
(check "not 0" (not 0) #f)
(check "if 0 truthy" (if 0 'yes 'no) 'yes)
(check "if nil truthy" (if '() 'yes 'no) 'yes)
(check "if empty str truthy" (if "" 'yes 'no) 'yes)
(check "if false" (if #f 'yes 'no) 'no)

;; 3. Lambda and closures (IEEE 4.1.4)
(check "lambda fixed" ((lambda (x y) (+ x y)) 3 4) 7)
(check "lambda rest" ((lambda args (length args)) 10 20 30) 3)
(check "lambda dotted" ((lambda (a b . r) (list a b r)) 1 2 3 4) '(1 2 (3 4)))
(check "lambda dotted empty" ((lambda (a . r) (list a r)) 1) '(1 ()))

;; 4. set! and closure state (IEEE 4.1.6)
(check "counter 1" (c1 5) 15)
(check "counter 2" (c1 -3) 12)

;; 5. cond and case (IEEE 4.2.1)
(check "cond basic"
       (cond ((> 2 3) 'gt)
             ((< 2 3) 'lt)
             (else 'eq))
       'lt)
(check "cond arrow"
       (cond ((assv 'b '((a 10) (b 20) (c 30))) => cadr)
             (else #f))
       20)
(check "cond single test" (cond (#f) (42) (else 99)) 42)
(check "cond multi body" (cond (#t 1 2 3)) 3)
(check "case num"
       (case (* 2 3)
         ((2 3 5 7) 'prime)
         ((1 4 6 8 9) 'composite)
         (else 'other))
       'composite)
(check "case sym else"
       (case 'z
         ((a e i o u) 'vowel)
         (else 'consonant))
       'consonant)

;; 6. and / or (IEEE 4.2.1)
(check "and empty" (and) #t)
(check "and true" (and 1 2 'last) 'last)
(check "and short-circuit"
       (let ((x 0))
         (and #f (set! x 1))
         x)
       0)
(check "or empty" (or) #f)
(check "or first" (or #f 'found (error "should not eval")) 'found)
(check "or all false" (or #f #f) #f)

;; 7. let, named let, let*, letrec (IEEE 4.2.2)
(check "let parallel"
       (let ((x 2) (y 3))
         (let ((x 7) (z (+ x y)))
           (list x z)))
       '(7 5))
(check "named let loop"
       (let loop ((n 5) (acc 1))
         (if (= n 0) acc (loop (- n 1) (* n acc))))
       120)
(check "let* sequential"
       (let* ((a 2) (b (+ a 3)) (a (* b 2)))
         (list a b))
       '(10 5))
(check "letrec mutual"
       (letrec ((even-p (lambda (n) (if (= n 0) #t (odd-p (- n 1)))))
                (odd-p (lambda (n) (if (= n 0) #f (even-p (- n 1))))))
         (list (even-p 10) (odd-p 10) (even-p 9) (odd-p 9)))
       '(#t #f #f #t))

;; 8. begin and internal define (IEEE 4.2.3, 5.2)
(check "internal define" (with-internal-defs 3) 25)
(check "top-level begin" (+ spliced-a spliced-b) 15)

;; 9. do iteration (IEEE 4.2.4)
(check "do vector fill"
       (do ((vec (make-vector 5))
            (i 0 (+ i 1)))
           ((= i 5) vec)
         (vector-set! vec i (* i i)))
       '#(0 1 4 9 16))
(check "do optional step"
       (let ((x '(1 3 5 7 9)))
         (do ((x x (cdr x))
              (sum 0 (+ sum (car x))))
             ((null? x) sum)))
       25)

;; 10. quasiquote (IEEE 4.2.6)
(check "quasiquote basic" `(list ,(+ 1 2) 4) '(list 3 4))
(check "quasiquote splice" `(a ,(+ 1 2) ,@(map abs '(4 -5 6)) b) '(a 3 4 5 6 b))
(check "quasiquote list" `((foo ,(- 10 3)) ,@(cdr '(c)) ,(car '(cons)))
       '((foo 7) cons))
(check "quasiquote vector" `#(10 5 ,(sqrt 4) ,@(map sqrt '(16 9)) 8)
       '#(10 5 2 4 3 8))
(check "quasiquote nested"
       `(a `(b ,(+ 1 2) ,(foo ,(+ 1 3) d) e) f)
       '(a `(b ,(+ 1 2) ,(foo 4 d) e) f))

;; 11. Proper tail recursion (IEEE 3.5)
(check "tco 100000" (tco-even 100000) #t)

;; 12. Equivalence predicates (IEEE 6.1)
(check "eqv? exact vs inexact" (eqv? 2 2.0) #f)
(check "eqv? exact ints" (eqv? 1000000000000 1000000000000) #t)
(check "eqv? chars" (eqv? #\a #\a) #t)
(check "eqv? empty lists" (eqv? '() '()) #t)
(check "equal? nested" (equal? '(1 "abc" #(2 3)) '(1 "abc" #(2 3))) #t)
(check "equal? diff exactness" (equal? '(2) '(2.0)) #f)

(if (> *failures* 0)
    (error "ieee core_forms failed" *failures*)
    (begin
      (display "PASS ieee/core_forms (")
      (display *checks*)
      (display " checks)")
      (newline)))
