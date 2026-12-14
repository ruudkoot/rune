#!r6rs
;;; Comprehensive R6RS test suite for the 18-SRFI core bundle:
;;; SRFIs 1, 2, 6, 8, 9, 11, 13, 14, 16, 26, 27, 28, 39, 48, 69, 95, 111, 151.
;;; Run with: rscheme --language=r6rs --ext=srfi srfi_all_r6rs.scm

(import
  (except (rnrs base (6))
          map for-each string-copy string->list string-for-each)
  (rnrs control (6))
  (rnrs exceptions (6))
  (rnrs io simple (6))
  (rnrs programs (6))
  (only (rnrs unicode (6)) char-upper-case? char-alphabetic? char-numeric?)
  (srfi 1)
  (srfi 2)
  (srfi 6)
  (srfi 8)
  (srfi 9)
  (srfi 11)
  (rename (srfi 13) (string-hash s13:string-hash))
  (srfi 14)
  (srfi 16)
  (srfi 26)
  (srfi 27)
  (prefix (srfi 28) fmt28:)
  (srfi 39)
  (srfi 48)
  (srfi 69)
  (srfi 95)
  (srfi 111)
  (srfi 151))

(define *passed* 0)
(define *failed* 0)

(define (check name got expected)
  (if (equal? got expected)
      (set! *passed* (+ *passed* 1))
      (begin
        (set! *failed* (+ *failed* 1))
        (display "FAIL [") (display name) (display "]: expected ")
        (write expected) (display ", got ") (write got) (newline))))

(define (check-true name pred)
  (check name (if pred #t #f) #t))

(define (check-err name thunk)
  (let ((raised? (guard (ex (#t #t)) (thunk) #f)))
    (check name raised? #t)))

(define-record-type <pt>
  (make-pt x y)
  pt?
  (x pt-x)
  (y pt-y set-pt-y!))

;;; ---- SRFI-1 ----
(check "srfi1.core"
       (list (xcons 'a 'b)
             (cons* 1 2 '(3 4))
             (make-list 3 'z)
             (list-tabulate 4 (lambda (i) (+ i 1)))
             (iota 4 10 -2)
             (fold cons '() '(1 2 3))
             (zip '(a b) '(1 2 3))
             (lset-union eq? '(a b) '(b c)))
       '((b . a) (1 2 3 4) (z z z) (1 2 3 4) (10 8 6 4) (3 2 1) ((a 1) (b 2)) (c a b)))

(let ((c (circular-list 1 2 3)))
  (check "srfi1.circ"
         (list (circular-list? c) (length+ c) (take c 5) (map + '(10 20 30) c))
         '(#t #f (1 2 3 1 2) (11 22 33))))

;;; ---- SRFI-2 ----
(check "srfi2"
       (list (and-let* ((x 3) (y (+ x 4)) ((> y 5))) (* x y))
             (and-let* ((x 3) (y #f)) x))
       '(21 #f))

;;; ---- SRFI-6 ----
(let ((ip (open-input-string "abc"))
      (op (open-output-string)))
  (write-char (read-char ip) op)
  (display "12" op)
  (let ((s1 (get-output-string op)))
    (display "34" op)
    (check "srfi6" (list s1 (get-output-string op)) '("a12" "a1234"))))

;;; ---- SRFI-8 ----
(check "srfi8"
       (receive (a b . r) (values 10 20 30 40) (list a b r))
       '(10 20 (30 40)))

;;; ---- SRFI-9 ----
(let ((p (make-pt 5 6)))
  (set-pt-y! p 99)
  (check "srfi9" (list (pt? p) (pt? '#(5 6)) (pt-x p) (pt-y p)) '(#t #f 5 99)))

;;; ---- SRFI-11 ----
(check "srfi11"
       (let-values (((a b) (values 1 2)))
         (let*-values (((s) (+ a b)) ((d) (* s 3)))
           (list s d)))
       '(3 9))

;;; ---- SRFI-14 ----
(check "srfi14"
       (list (char-set-size char-set:ascii)
             (char-set-contains? char-set:letter #\λ)
             (char-set-contains? char-set:title-case #\x01C5)
             (char-set-contains? char-set:whitespace #\newline)
             (char-set-contains? char-set:graphic #\space)
             (char-set-contains? char-set:printing #\space)
             (char-set-size (ucs-range->char-set #xD700 #xE100 #f))
             (char-set= char-set:full (char-set-complement char-set:empty)))
       '(128 #t #t #t #f #t 512 #t))
(check-err "srfi14.surr" (lambda () (ucs-range->char-set #xD700 #xE100 #t)))

;;; ---- SRFI-13 ----
(check "srfi13"
       (list (string-join '("x" "y" "z") "-")
             (string-trim-both "  hi  ")
             (string-contains "hello world" "wor")
             (string-titlecase "don't stop 3abc")
             (string-tokenize "  foo   bar-baz\tqux ")
             (string-filter char-alphabetic? "a1b2c3")
             (string-map (lambda (c) (integer->char (+ (char->integer c) 1))) "abcd" 1 3)
             (let-string-start+end (s e) 't "abcdef" '(2 5) (list s e))
             (= (s13:string-hash "abc" 100 0 3) (s13:string-hash "zzabczz" 100 2 5)))
       '("x-y-z" "hi" 6 "Don'T Stop 3Abc" ("foo" "bar-baz" "qux") "abc" "cd" (2 5) #t))

;;; ---- SRFI-16 ----
(let ((f (case-lambda (() 0) ((x) x) ((x y) (+ x y)))))
  (check "srfi16" (list (f) (f 7) (f 3 4)) '(0 7 7)))

;;; ---- SRFI-26 ----
(check "srfi26"
       (list ((cut list 1 <> 3 <>) 2 4)
             ((cut list <> <...>) 10 20 30))
       '((1 2 3 4) (10 20 30)))

;;; ---- SRFI-27 ----
(let ((rs1 (make-random-source))
      (rs2 (make-random-source)))
  (random-source-pseudo-randomize! rs1 4 9)
  (random-source-pseudo-randomize! rs2 4 9)
  (let* ((g1 (random-source-make-integers rs1))
         (g2 (random-source-make-integers rs2))
         (r1 (random-source-make-reals rs1))
         (st (random-source-state-ref rs1))
         (v1 (g1 100000)))
    (random-source-state-set! rs1 st)
    (check "srfi27.pseudo" (list (g1 100) (g1 (expt 10 25)))
                           (list (g2 100) (g2 (expt 10 25))))
    (random-source-state-set! rs1 st)
    (check "srfi27.state" (g1 100000) v1)
    (check-true "srfi27.real" (< 0.0 (r1) 1.0))
    (random-source-randomize! rs1)
    (check-true "srfi27.rs" (random-source? rs1))))

;;; ---- SRFI-28 ----
(check "srfi28"
       (fmt28:format "~a:~s~~ ~%" 'ok "hi")
       "ok:\"hi\"~ \n")

;;; ---- SRFI-39 ----
(let ((p (make-parameter 5 (lambda (x) (+ x 1)))))
  (check "srfi39" (list (p) (parameterize ((p 10)) (p)) (p)) '(6 11 6)))

;;; ---- SRFI-48 ----
(check "srfi48"
       (list (format "~5a|~4d|~x|~o|~b|~c" "a" 7 255 9 5 #\Q)
             (format "~6,2f|~10,2e|~?" 3.14159 1234.5 "~a:~s" '(1 "z")))
       '("a    |   7|ff|11|101|Q"
         "  3.14|   1.23e+3|1:\"z\""))

;;; ---- SRFI-69 ----
(let ((ht (alist->hash-table '((k . 10) (f . #f) (k . 20)))))
  (hash-table-update! ht 'k (lambda (v) (+ v 5)))
  (check "srfi69"
         (list (hash-table-size ht)
               (hash-table-ref ht 'k)
               (hash-table-ref ht 'f)
               (hash-table-ref/default ht 'missing 42)
               (procedure? (hash-table-hash-function (make-hash-table eq?))))
         '(2 15 #f 42 #t)))

;;; ---- SRFI-95 ----
(let ((v (vector 3 1 2)))
  (sort! v <)
  (check "srfi95"
         (list (sorted? '(1 1 2) <)
               (merge '(1 3) '(2 4) <)
               (sort '((2 b) (1 a) (2 c)) < car)
               v)
         '(#t (1 2 3 4) ((1 a) (2 b) (2 c)) #(1 2 3))))

;;; ---- SRFI-111 ----
(let ((b (box 'hello)))
  (set-box! b 'world)
  (check "srfi111" (list (box? b) (unbox b)) '(#t world)))

;;; ---- SRFI-151 ----
(check "srfi151"
       (list (bitwise-not 0)
             (bitwise-and -2 3)
             (bitwise-eqv)
             (bitwise-eqv 5)
             (bit-count -2)
             (bit-set? 2 6)
             (bit-field-rotate #b1011 -1 0 4)
             (bits->list -3)
             (list->bits '(#f #t #t)))
       '(-1 2 -1 5 1 #t 13 (#t #f) 6))

(display "R6RS SRFI suite: ")
(display *passed*) (display " passed, ")
(display *failed*) (display " failed") (newline)
(when (> *failed* 0)
  (exit 1))
