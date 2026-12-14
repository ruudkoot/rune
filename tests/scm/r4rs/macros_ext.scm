;;; R4RS Appendix High-Level Macros (`--language=r4rs --ext=r4rs-macros`)
;;; Verifies `define-syntax`, `let-syntax`, `letrec-syntax`, `syntax-rules`,
;;; literals, ellipsis `...`, hygiene, and referential transparency.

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

;; 1. define-syntax with recursion & ellipsis
(define-syntax my-or
  (syntax-rules ()
    ((my-or) #f)
    ((my-or e) e)
    ((my-or e1 e2 ...)
     (let ((temp e1))
       (if temp temp (my-or e2 ...))))))

;; 2. define-syntax with auxiliary literals (=>, else)
(define-syntax my-cond
  (syntax-rules (else =>)
    ((my-cond (else result1 result2 ...))
     (begin result1 result2 ...))
    ((my-cond (test => result))
     (let ((temp test))
       (if temp (result temp))))
    ((my-cond (test => result) clause1 clause2 ...)
     (let ((temp test))
       (if temp
           (result temp)
           (my-cond clause1 clause2 ...))))
    ((my-cond (test)) test)
    ((my-cond (test) clause1 clause2 ...)
     (let ((temp test))
       (if temp temp (my-cond clause1 clause2 ...))))
    ((my-cond (test result1 result2 ...))
     (if test (begin result1 result2 ...)))
    ((my-cond (test result1 result2 ...) clause1 clause2 ...)
     (if test
         (begin result1 result2 ...)
         (my-cond clause1 clause2 ...)))))

;; 5. Vector pattern in syntax-rules
(define-syntax vec-swap
  (syntax-rules ()
    ((vec-swap #(a b)) (quote #(b a)))))

(check "my-or empty" (my-or) #f)
(check "my-or single" (my-or 42) 42)
(check "my-or multi" (my-or #f #f 7 8) 7)

;; Hygiene: macro-introduced `temp` must not capture user's `temp`
(check "hygiene user temp"
       (let ((temp 99))
         (my-or #f temp))
       99)

;; Hygiene: user shadowing `if` and `let` must not break `my-or`
(check "referential transparency"
       (let ((if (lambda (a b c) 'wrong))
             (let 'shadowed))
         (my-or #f 55))
       55)

(check "my-cond else" (my-cond (#f 1) (else 2 3)) 3)
(check "my-cond =>" (my-cond ((assv 'b '((a 10) (b 20))) => cadr) (else 0)) 20)
(check "my-cond fallthrough" (my-cond (#f 1) ((+ 2 3) => (lambda (x) (* x 2)))) 10)

;; 3. let-syntax (lexical scoping)
(check "let-syntax"
       (let ((x 'outer))
         (let-syntax ((m (syntax-rules () ((m) x))))
           (let ((x 'inner))
             (m))))
       'outer)

;; 4. letrec-syntax (mutually recursive local macros)
(check "letrec-syntax"
       (letrec-syntax
           ((my-and
             (syntax-rules ()
               ((my-and) #t)
               ((my-and test) test)
               ((my-and test1 test2 ...)
                (if test1 (my-and test2 ...) #f))))
            (my-when
             (syntax-rules ()
               ((my-when c e ...)
                (if c (begin e ...))))))
         (let ((res '()))
           (my-when (my-and #t (< 1 2))
             (set! res (cons 'ok res)))
           res))
       '(ok))

(check "vector pattern" (vec-swap #(1 2)) '#(2 1))

(if (> *failures* 0)
    (error "r4rs macros_ext failed" *failures*)
    (begin
      (display "PASS r4rs/macros_ext (")
      (display *checks*)
      (display " checks)")
      (newline)))
