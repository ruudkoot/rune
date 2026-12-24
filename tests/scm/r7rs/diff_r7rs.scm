;;; R7RS-small Differential Equivalence Program (`--language=r7rs-small`)
;;; Covers all 16 R7RS-small standard libraries and executes identically across:
;;;   - rscheme (ScmInterp, runevm Tiers 0/1/2 + --jit-stress + --deopt-stress,
;;;              native code, runevm-stack, -O0 and -O2)
;;;   - GNU Guile 3.0.9 (`guile --no-auto-compile -q --r7rs`)
;;;   - Chibi Scheme (`chibi-scheme`, optional via Test.requires)

(import (scheme base)
        (scheme case-lambda)
        (scheme char)
        (scheme complex)
        (scheme cxr)
        (scheme eval)
        (scheme file)
        (scheme inexact)
        (scheme lazy)
        (scheme load)
        (scheme process-context)
        (prefix (scheme r5rs) r5:)
        (scheme read)
        (scheme repl)
        (scheme time)
        (scheme write))

(define (approx a b tol)
  (< (magnitude (- a b)) tol))

;; 1. Lexical case sensitivity, pipe symbols, booleans, chars, bytevectors
(write
  (list
    (eq? 'Alpha 'alpha)
    (symbol->string '|two words|)
    (eq? #f '())
    (boolean=? #t #true #t)
    (map char->integer '(#\alarm #\backspace #\newline #\space #\tab #\x41))
    (bytevector-length #u8(1 2 255))
    (bytevector-u8-ref #u8(10 20 30) 1)))
(newline)

;; 2. Control, bindings, parameters, exceptions, hygiene, records
(define-record-type <diff-box>
  (make-diff-box a b)
  diff-box?
  (a diff-box-a set-diff-box-a!)
  (b diff-box-b))

(define-syntax diff-ellip
  (syntax-rules ::: ()
    ((_ x :::) (list 'ok x :::))))

(let* ((p (make-parameter 3 (lambda (x) (* x 2))))
       (b1 (make-diff-box 10 20))
       (b2 (make-diff-box 99 20))
       (_ (set-diff-box-a! b1 99))
       (p-in (parameterize ((p 5)) (p)))
       (p-out (p))
       (err-msg (guard (e ((error-object? e) (error-object-message e)))
                  (error "boom" 1 2)))
       (cont-res (with-exception-handler
                   (lambda (ex) (+ ex 100))
                   (lambda () (+ 5 (raise-continuable 7)))))
       (letrec-res (letrec* ((x 2) (y (+ x 3)) (z (* x y))) (list x y z)))
       (mv-res (let-values (((a b) (values 4 5))
                            ((c . d) (values 6 7 8)))
                 (list a b c d))))
  (write
    (list
      (diff-ellip 1 2 3)
      (list (diff-box? b1) (vector? b1) (diff-box-a b1) (diff-box-b b1)
            (equal? b1 b2) (eqv? b1 b2))
      (list p-in p-out)
      err-msg
      cont-res
      letrec-res
      mv-res)))
(newline)

;; 3. Numbers, complex, inexact, case-lambda, cxr
(let ((f (case-lambda
           (() 'zero)
           ((x) (list 'one x))
           ((x y . r) (list 'many x y r))))
      (d '((((1 . 2) . (3 . 4)) . ((5 . 6) . (7 . 8)))
           . (((9 . 10) . (11 . 12)) . ((13 . 14) . (15 . 16))))))
  (write
    (list
      (list (f) (f 9) (f 1 2 3 4))
      (list (exact-integer? 5) (exact-integer? 5.0) (square -7)
            (floor-quotient -7 3) (floor-remainder -7 3)
            (truncate-quotient -7 3) (truncate-remainder -7 3)
            (rationalize 3/10 1/10)
            (call-with-values (lambda () (exact-integer-sqrt 27)) list))
      (list (= (real-part 3+4i) 3) (= (imag-part 3+4i) 4)
            (= (magnitude 3+4i) 5)
            (approx (angle -1) 3.141592653589793 1e-12)
            (approx (log 8 2) 3.0 1e-12)
            (finite? 1e200) (infinite? (/ 1.0 0.0)) (nan? (/ 0.0 0.0))
            (approx (sqrt 9/16) 0.75 1e-12))
      (list (caaaar d) (cdaaar d) (cadaar d) (cddaar d)
            (caadar d) (cdadar d) (caddar d) (cdddar d)
            (caaadr d) (cdaadr d) (cadadr d) (cddadr d)
            (caaddr d) (cdaddr d) (cadddr d) (cddddr d)))))
(newline)

;; 4. Unicode chars, strings, vectors, bytevectors, string/bytevector ports
(let* ((v (vector 1 2 3 4))
       (_ (vector-copy! v 1 #(8 9)))
       (s (string-copy "abcd"))
       (_ (string-copy! s 1 "XY"))
       (bv (bytevector 1 2 3 4))
       (_ (bytevector-copy! bv 2 #u8(7 8)))
       (bv-list (list (bytevector-u8-ref bv 0)
                      (bytevector-u8-ref bv 1)
                      (bytevector-u8-ref bv 2)
                      (bytevector-u8-ref bv 3)))
       (ip (open-input-string "alpha\nbeta"))
       (l1 (read-line ip))
       (l2 (read-line ip))
       (op (open-output-string))
       (_ (write-string "ok" op))
       (bop (open-output-bytevector))
       (_ (write-bytevector #u8(65 66) bop))
       (bip (open-input-bytevector (get-output-bytevector bop)))
       (b1 (read-u8 bip))
       (b2 (read-u8 bip))
       (be (eof-object? (read-u8 bip))))
  (write
    (list
      (list (digit-value #\7) (digit-value #\x0665) (digit-value #\x2160)
            (string-upcase "fu\x00df;")
            (string-downcase "A\x03a3;")
            (string-downcase "A\x03a3;B")
            (char-ci=? #\a #\A))
      v s bv-list l1 l2 (get-output-string op) (list b1 b2 be)
      (utf8->string (string->utf8 "hello!" 1 5)))))
(newline)

;; 5. lazy, eval, file, load, repl, process-context, time, r5rs, read, write
(let* ((ticks 0)
       (p (delay (begin (set! ticks (+ ticks 1)) (* 6 7))))
       (a (force p))
       (b (force p))
       (c ticks)
       (mp (force (make-promise 99)))
       (ev (eval '(let-syntax ((m (syntax-rules () ((m x) (+ x 1))))) (m 41))
                 (environment '(scheme base))))
       (tmp-f "_diff_r7rs_tmp.scm")
       (_ (when (file-exists? tmp-f) (delete-file tmp-f)))
       (_ (with-output-to-file tmp-f
            (lambda () (write '(hello-file 77)) (newline))))
       (ex-before (file-exists? tmp-f))
       (file-datum (with-input-from-file tmp-f read))
       (_ (delete-file tmp-f))
       (ex-after (file-exists? tmp-f))
       (_ (eval '(define diff-repl-v 88) (interaction-environment)))
       (repl-v (eval 'diff-repl-v (interaction-environment)))
       (fold-read (let* ((rp (open-input-string "#!fold-case FOO #!no-fold-case Bar"))
                         (r1 (read rp))
                         (r2 (read rp)))
                    (list r1 r2)))
       (r5-res (list (r5:exact->inexact 3/4)
                     (r5:inexact->exact 0.75)
                     (r5:quotient -13 4)
                     (r5:remainder -13 4)
                     (r5:modulo -13 4)))
       (proc-ok (and (pair? (command-line))
                     (string? (car (command-line)))
                     (list? (get-environment-variables))))
       (time-ok (and (> (jiffies-per-second) 0)
                     (integer? (current-jiffy))
                     (> (current-second) 0))))
  (write
    (list
      (list (promise? p) a b c mp)
      ev
      (list ex-before ex-after file-datum repl-v)
      fold-read
      r5-res
      proc-ok
      time-ok)))
(newline)
