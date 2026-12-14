;;; R4RS Core Forms, Data Types, Numeric Tower, and Delay/Force Test Suite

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

;; 1. R4RS case-insensitivity and distinct #f / '()
(DEFINE R4RsMixedCase 42)
(check "r4rs case fold" r4rsmixedcase 42)
(check "r4rs #f vs ()" (list (eq? #f '()) (boolean? '()) (null? #f)) '(#f #f #f))

;; 2. R4RS core & derived forms
(check "cond =>" (cond ((memv 2 '(1 2 3)) => car) (else #f)) 2)
(check "case" (case 'b ((a) 1) ((b c) 2) (else 3)) 2)
(check "do" (do ((i 0 (+ i 1)) (s 0 (+ s i))) ((= i 6) s)) 15)
(check "named let" (let loop ((n 6) (acc 0)) (if (= n 0) acc (loop (- n 1) (+ acc n)))) 21)
(check "quasiquote" `(1 ,(+ 2 3) ,@(list 4 5)) '(1 5 4 5))

;; 3. R4RS list, char, string, vector, math, call/cc
(check "list-tail" (list-tail '(a b c d) 2) '(c d))
(check "string-copy/fill"
       (let ((s (string-copy "abcd")))
         (string-fill! s #\z)
         s)
       "zzzz")
(check "vector->list/fill"
       (let ((v (list->vector '(1 2 3))))
         (vector-fill! v 9)
         (vector->list v))
       '(9 9 9))
(check "rationalize/num/den"
       (list (numerator 6/4) (denominator 6/4) (rationalize 3/10 1/10))
       '(3 2 1/3))
(check "call/cc"
       (call-with-current-continuation (lambda (k) (+ 10 (k 99))))
       99)

;; 4. R4RS delay & force (R4RS 4.2.5, 6.9)
(let ((p1 (delay (+ 1 2)))
      (a-stream (letrec ((next (lambda (n) (cons n (delay (next (+ n 1)))))))
                  (next 0)))
      (stream-head (lambda (s) (car s)))
      (stream-tail (lambda (s) (force (cdr s)))))
  (check "delay/force basic" (force p1) 3)
  (check "delay/force arithmetic" (+ (force (delay (* 3 4))) (force (delay (+ 5 6)))) 23)
  (check "lazy stream"
         (stream-head (stream-tail (stream-tail a-stream)))
         2))

(if (> *failures* 0)
    (error "r4rs core_and_data failed" *failures*)
    (begin
      (display "PASS r4rs/core_and_data (")
      (display *checks*)
      (display " checks)")
      (newline)))
