;;; R5RS Legacy Differential Equivalence Program (`--language=r5rs`)
;;; Deterministic, self-contained, portable R5RS test executed identically on:
;;;   rscheme (ScmInterp, runevm Tiers 0/1/2 + --jit-stress + --deopt-stress,
;;;            native code, runevm-stack, -O0 and -O2)
;;;   AND external reference oracles: plt-r5rs, guile, chezscheme.

(DEFINE DiffCaseVar 17)

;; 1. Case-insensitivity & distinct #f / '()
(write (list diffcasevar (eq? 'MiXeD 'mixed) (eq? #f '()) (boolean? '()) (null? #f)))
(newline)

;; 2. Hygienic syntax-rules, let-syntax, letrec-syntax, vector/dotted patterns
(define-syntax diff-or
  (syntax-rules ()
    ((diff-or) #f)
    ((diff-or e) e)
    ((diff-or e1 e2 ...)
     (let ((t e1)) (if t t (diff-or e2 ...))))))

(define-syntax diff-cond
  (syntax-rules (else =>)
    ((diff-cond (else e ...)) (begin e ...))
    ((diff-cond (test => f) rest ...)
     (let ((v test)) (if v (f v) (diff-cond rest ...))))
    ((diff-cond (test e ...) rest ...)
     (if test (begin e ...) (diff-cond rest ...)))))

(write
  (let ((t 88)
        (if (lambda (a b c) 'bad))
        (x 'outer))
    (list
      (diff-or #f t)
      (diff-cond ((assv 'b '((a 1) (b 42))) => cadr) (else 0))
      (let-syntax ((m (syntax-rules () ((m) x))))
        (let ((x 'inner)) (m)))
      (letrec-syntax
          ((ev (syntax-rules (z s) ((ev z) #t) ((ev (s n)) (od n))))
           (od (syntax-rules (z s) ((od z) #f) ((od (s n)) (ev n)))))
        (list (ev (s (s (s (s z))))) (od (s (s z))))))))
(newline)

;; 3. Numeric tower (exact/inexact, bignums, rationals, rationalize, round-to-even, radices)
(write
  (list
    (* 1000000000000 1000000000000)
    (+ 1/3 1/6)
    (- 5/4 1/2)
    (rationalize 3/10 1/10)
    (rationalize -3/10 1/10)
    (round 7/2)
    (round 5/2)
    (modulo -13 4)
    (remainder -13 4)
    (quotient -13 4)
    (gcd 32 -36)
    (lcm 32 -36)
    (expt 0 0)
    (expt 2 -3)
    (sqrt 9/16)
    (real-part (make-rectangular 3.0 4.0))
    (imag-part (make-rectangular 3.0 4.0))
    (= (real-part (make-rectangular 3 4)) 3)
    (= (imag-part (make-rectangular 3 4)) 4)
    (string->number "ff" 16)
    (number->string 42 2)))
(newline)

;; 4. Pairs/lists, chars, strings, vectors, quasiquote, do
(write
  (list
    (map + '(1 2 3) '(10 20 30))
    (reverse '(1 2 3 4))
    (list-tail '(a b c d) 2)
    (assoc '(2) '(((1) a) ((2) b)))
    (string-append "ab" "cd")
    (substring "abcdef" 1 4)
    (vector->list (list->vector '(x y z)))
    (do ((i 0 (+ i 1)) (s 0 (+ s i))) ((= i 6) s))
    `(1 ,(+ 2 3) ,@(list 6 7))))
(newline)

;; 5. call/cc, values/call-with-values, dynamic-wind, delay/force, TCO
(define (tail-sum n acc)
  (if (= n 0) acc (tail-sum (- n 1) (+ acc n))))

(write
  (list
    (tail-sum 10000 0)
    (call-with-current-continuation (lambda (k) (+ 5 (k 99))))
    (let ((saved #f) (sum 0))
      (let ((v (call-with-current-continuation (lambda (k) (set! saved k) 1))))
        (set! sum (+ sum v))
        (if (< sum 6) (saved 2) sum)))
    (call-with-values (lambda () (values)) (lambda () 'zero))
    (call-with-values (lambda () (values 2 3 4)) *)
    (let ((path '()) (c #f))
      (let ((add (lambda (s) (set! path (cons s path)))))
        (dynamic-wind
          (lambda () (add 'in))
          (lambda () (add (call-with-current-continuation (lambda (k) (set! c k) 'one))))
          (lambda () (add 'out)))
        (if (< (length path) 4) (c 'two) (reverse path))))
    (let ((cnt 0))
      (let ((p (delay (begin (set! cnt (+ cnt 1)) (* 6 7)))))
        (list (force p) (force p) cnt)))))
(newline)

;; 6. eval, scheme-report-environment, null-environment
(write
  (list
    (eval '(+ 1 2 3 4) (scheme-report-environment 5))
    (eval '(let ((a 7)) (* a a)) (scheme-report-environment 5))
    (eval '((lambda (x y) (if #f y x)) 'yes 'no) (null-environment 5))
    (eval '(let ((a #t)) (if a 'small 'big)) (null-environment 5))))
(newline)
