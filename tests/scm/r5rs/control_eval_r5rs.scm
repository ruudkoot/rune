;;; R5RS Control (`call/cc`, `values`, `call-with-values`, `dynamic-wind`)
;;; and Eval (`eval`, `scheme-report-environment`, `null-environment`,
;;; `interaction-environment`, `load`) Test Suite (R5RS 6.4, 6.5, 6.6.4).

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

(define env (interaction-environment))
(define ev-inc (eval '(lambda (x) (+ x 1)) env))
(define ev-apply (eval '(lambda (g x) (+ 100 (g x))) env))
(define saved-k #f)
(define save-k (lambda (k) (set! saved-k k)))
(define dw-k #f)
(define save-dw-k (lambda (k) (set! dw-k k)))

;; 1. call/cc & call-with-current-continuation (R5RS 6.4)
(check "call/cc escape"
       (call/cc (lambda (k) (+ 10 (k 99))))
       99)
(check "call-with-current-continuation first-class"
       (let ((f call-with-current-continuation))
         (f (lambda (exit)
              (for-each (lambda (x) (if (< x 0) (exit x))) '(5 4 0 -3 8))
              #t)))
       -3)
(check "call/cc multi-shot"
       (let ((saved #f)
             (count 0))
         (let ((v (call-with-current-continuation
                   (lambda (k) (set! saved k) 1))))
           (set! count (+ count v))
           (if (< count 6)
               (saved 2)
               count)))
       7)

;; 2. values and call-with-values (R5RS 6.4)
(check "values zero"
       (call-with-values (lambda () (values))
                         (lambda () 'zero))
       'zero)
(check "values single"
       (call-with-values (lambda () (values 42))
                         (lambda (x) (+ x 1)))
       43)
(check "values single direct"
       (let ((x (values 99))) (+ x 1))
       100)
(check "values multiple"
       (call-with-values (lambda () (values 1 2 3 4 5)) +)
       15)
(check "call-with-values * -"
       (call-with-values * -)
       -1)
(check "values first-class apply"
       (let ((v values))
         (list (call-with-values (lambda () (apply v '(10 20 30))) *)
               (call-with-values (lambda () (v 'a 'b)) list)))
       '(6000 (a b)))
(check "values through dynamic-wind"
       (let ((log '()))
         (let ((res (call-with-values
                      (lambda ()
                        (dynamic-wind
                          (lambda () (set! log (cons 'b log)))
                          (lambda () (values 10 20))
                          (lambda () (set! log (cons 'a log)))))
                      +)))
           (list res (reverse log))))
       '(30 (b a)))

;; 3. dynamic-wind (R5RS 6.4)
(check "dynamic-wind normal"
       (let ((log '()))
         (let ((v (dynamic-wind
                    (lambda () (set! log (cons 'enter log)))
                    (lambda () (set! log (cons 'body log)) 'ok)
                    (lambda () (set! log (cons 'exit log))))))
           (list v (reverse log))))
       '(ok (enter body exit)))

;; Canonical R5RS 6.4 dynamic-wind + call/cc re-entry example
(check "dynamic-wind R5RS 6.4 re-entry"
       (let ((path '())
             (c #f))
         (let ((add (lambda (s) (set! path (cons s path)))))
           (dynamic-wind
             (lambda () (add 'connect))
             (lambda ()
               (add (call-with-current-continuation
                     (lambda (c0)
                       (set! c c0)
                       'talk1))))
             (lambda () (add 'disconnect)))
           (if (< (length path) 4)
               (c 'talk2)
               (reverse path))))
       '(connect talk1 disconnect connect talk2 disconnect))

;; Nested dynamic-wind LCA rewinding
(check "dynamic-wind nested LCA"
       (let ((log '())
             (k-in #f)
             (jumped #f))
         (let ((rec (lambda (x) (set! log (cons x log)))))
           (dynamic-wind
             (lambda () (rec 'b0))
             (lambda ()
               (dynamic-wind
                 (lambda () (rec 'b1))
                 (lambda ()
                   (call/cc (lambda (k) (set! k-in k) 'init))
                   (rec 'in1))
                 (lambda () (rec 'a1)))
               (if (not jumped)
                   (dynamic-wind
                     (lambda () (rec 'b2))
                     (lambda ()
                       (set! jumped #t)
                       (k-in 'again))
                     (lambda () (rec 'a2)))))
             (lambda () (rec 'a0)))
           (reverse log)))
       '(b0 b1 in1 a1 b2 a2 b1 in1 a1 a0))

;; 4. eval, scheme-report-environment, null-environment, interaction-environment, load (R5RS 6.5, 6.6.4)
(check "eval scheme-report-environment 5"
       (list (eval '(+ 1 2 3) (scheme-report-environment 5))
             (eval '(let ((a 10) (b 20)) (+ a b)) (scheme-report-environment 5))
             (eval '(let-syntax ((m (syntax-rules () ((m x) (+ x 1))))) (m 41))
                   (scheme-report-environment 5)))
       '(6 30 42))

(check "eval null-environment 5"
       (list (eval '((lambda (x y) (let ((z x)) (if #f y z))) 7 8) (null-environment 5))
             (eval '(let-syntax ((m (syntax-rules () ((m a) (quote a))))) (m ok))
                   (null-environment 5)))
       '(7 ok))

(check "first-class eval"
       (let ((e eval))
         (e '(+ 40 2) (scheme-report-environment 5)))
       42)

(eval '(define r5-top-x 10) env)
(eval '(set! r5-top-x (+ r5-top-x 32)) env)
(eval '(define-syntax r5-mac
         (syntax-rules ()
           ((r5-mac a b)
            (let ((t a)) (if t t b)))))
      env)
(check "interaction-environment define/set!/macro hygiene"
       (list (eval 'r5-top-x env)
             (eval '(let ((t 99)) (r5-mac #f t)) env))
       '(42 99))

(load "tests/scm/r5rs/load_fixture.scm")
(check "load into interaction-environment"
       (eval '(let ((t 7)) (r5rs-add-base t)) env)
       107)

;; 5. Cross-boundary closures, values, call/cc, dynamic-wind across eval
(check "cross-boundary HOF + values"
       (list (map ev-inc '(10 20 30))
             (call-with-values (lambda () (eval '(values 3 4 5) env)) +)
             (call/cc (lambda (k) (ev-apply (lambda (n) (k (+ n 5))) 37))))
       '((11 21 31) 12 42))

(check "cross-boundary eval call/cc re-entry"
       (let ((acc '()))
         (let ((v (+ 1000 ((eval '(lambda (save) (+ 1 (call/cc (lambda (k) (save k) 2)))) env) save-k))))
           (set! acc (cons v acc))
           (if saved-k
               (let ((k saved-k))
                 (set! saved-k #f)
                 (k 20)))
           (reverse acc)))
       '(1003 1021))

(check "cross-boundary compiled dynamic-wind around eval call/cc"
       (let ((dw-log '()))
         (dynamic-wind
           (lambda () (set! dw-log (cons 'B dw-log)))
           (lambda ()
             (set! dw-log
                   (cons ((eval '(lambda (save) (+ 10 (call/cc (lambda (k) (save k) 5)))) env) save-dw-k)
                         dw-log)))
           (lambda () (set! dw-log (cons 'A dw-log))))
         (if dw-k
             (let ((k dw-k))
               (set! dw-k #f)
               (k 32)))
         (reverse dw-log))
       '(B 15 A B 42 A))

(if (> *failures* 0)
    (error "r5rs control_eval_r5rs failed" *failures*)
    (begin
      (display "PASS r5rs/control_eval_r5rs (")
      (display *checks*)
      (display " checks)")
      (newline)))
