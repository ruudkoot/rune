;;; R5RS Normative Hygienic Macros Test Suite (`--language=r5rs`, R5RS 4.3, 5.3)
;;; Verifies `define-syntax`, `let-syntax`, `letrec-syntax`, `syntax-rules`,
;;; literals, ellipsis `...`, vector/improper patterns, hygiene, referential
;;; transparency, and macro-generating macros with NO `--ext` flags.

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

;; 1. Recursive define-syntax with ellipsis
(define-syntax my-or
  (syntax-rules ()
    ((my-or) #f)
    ((my-or e) e)
    ((my-or e1 e2 ...)
     (let ((temp e1))
       (if temp temp (my-or e2 ...))))))

;; 2. Auxiliary literals (else, =>, custom)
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

;; 3. Nested ellipsis patterns & zero repetitions
(define-syntax my-let*
  (syntax-rules ()
    ((my-let* () body1 body2 ...)
     (let () body1 body2 ...))
    ((my-let* ((name1 val1) (name2 val2) ...) body1 body2 ...)
     (let ((name1 val1))
       (my-let* ((name2 val2) ...) body1 body2 ...)))))

;; 4. Vector and dotted patterns
(define-syntax vec-rotate
  (syntax-rules ()
    ((vec-rotate #(first rest ...))
     (quote #(rest ... first)))))

(define-syntax dotted-match
  (syntax-rules ()
    ((dotted-match (a b . tail))
     (list 'a 'b 'tail))))

;; 5. Hygienic swap macro (mutation without variable capture)
(define-syntax swap!
  (syntax-rules ()
    ((swap! x y)
     (let ((tmp x))
       (set! x y)
       (set! y tmp)))))

;; 6. Macro-generating macro (R5RS nested syntax-rules)
(define-syntax define-const-macro
  (syntax-rules ()
    ((define-const-macro name val)
     (define-syntax name
       (syntax-rules ()
         ((name) val))))))

(define-const-macro magic-42 42)

(check "my-or empty/single/multi" (list (my-or) (my-or 42) (my-or #f #f 7 8)) '(#f 42 7))

;; Hygiene: macro-introduced `temp` must not capture user's `temp`
(check "hygiene user temp"
       (let ((temp 99))
         (my-or #f temp))
       99)

;; Hygiene: swap! with `tmp` variable in caller
(check "hygiene swap! tmp"
       (let ((tmp 1) (other 2))
         (swap! tmp other)
         (list tmp other))
       '(2 1))

;; Referential transparency: shadowing `if`, `let`, `begin` at call site
(check "referential transparency"
       (let ((if (lambda (a b c) 'wrong))
             (let 'shadowed)
             (begin 'also-shadowed))
         (my-cond (#f 1) (else (my-or #f 55))))
       55)

;; Auxiliary literals and shadowed literal
(check "my-cond => and else"
       (list (my-cond ((assv 'b '((a 10) (b 20))) => cadr) (else 0))
             (my-cond (#f 1) ((+ 2 3) => (lambda (x) (* x 2))))
             (my-cond (#f 1) (else 2 3)))
       '(20 10 3))

(check "shadowed literal does not match"
       (let ((else #f))
         (my-cond (#f 'a) (else 'should-not-match)))
       (if #f #f))

;; Nested ellipsis
(check "my-let* nested ellipsis"
       (list (my-let* () 99)
             (my-let* ((a 2) (b (+ a 3)) (c (* a b))) (list a b c)))
       '(99 (2 5 10)))

;; Vector and dotted patterns
(check "vector pattern" (vec-rotate #(1 2 3 4)) '#(2 3 4 1))
(check "dotted pattern" (dotted-match (x y z w)) '(x y (z w)))

;; Macro-generating macro
(check "macro-generating macro" (magic-42) 42)

;; let-syntax lexical scoping (R5RS 4.3.1, 4.3.2)
(check "let-syntax lexical scope"
       (let ((x 'outer))
         (let-syntax ((m (syntax-rules () ((m) x))))
           (let ((x 'inner))
             (m))))
       'outer)

;; R5RS 4.3.1 canonical let-syntax shadowing `=>`
(check "let-syntax => hygiene"
       (let-syntax ((given-that
                     (syntax-rules ()
                       ((given-that test stmt1 stmt2 ...)
                        (if test (begin stmt1 stmt2 ...))))))
         (let ((if #t))
           (given-that if (set! if 'now))
           if))
       'now)

;; letrec-syntax mutually recursive local macros (R5RS 4.3.1)
(check "letrec-syntax mutual"
       (letrec-syntax
           ((my-even?
             (syntax-rules (z s)
               ((my-even? z) #t)
               ((my-even? (s n)) (my-odd? n))))
            (my-odd?
             (syntax-rules (z s)
               ((my-odd? z) #f)
               ((my-odd? (s n)) (my-even? n))))
            (my-and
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
           (my-when (my-and (my-even? (s (s z))) (my-odd? (s z)))
             (set! res (cons 'ok res)))
           (list (my-even? z) (my-odd? z) (my-even? (s (s z))) (my-odd? (s (s z))) res)))
       '(#t #f #t #f (ok)))

(if (> *failures* 0)
    (error "r5rs macros_r5rs failed" *failures*)
    (begin
      (display "PASS r5rs/macros_r5rs (")
      (display *checks*)
      (display " checks)")
      (newline)))
