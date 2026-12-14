;;; IEEE 1178-1990 Syntax, Lexical Edge Cases, Radix, and I/O Test Suite
;;; Covers IEEE 2.2, 4.1.2, 4.1.5, 4.2.1, 4.2.6, 5.2, 6.5.6, 6.6, 6.7, 6.8, 6.10.1-3.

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

;; 1. Lexical details: whitespace, delimiters, chars, strings, quote sugar (IEEE 2.2, 6.6-6.8)
(check "whitespace and delimiter termination"
       (let((x(+ 1 2))	(y(+ 3 4)))
         (+ x y))
       10)

(check "char literals case-insensitive names"
       (list (char->integer #\a) (char->integer #\A)
             (char=? #\space #\SPACE) (char=? #\newline #\NEWLINE))
       '(97 65 #t #t))

(check "string escapes round-trip"
       (let ((s "say \"hi\" \\ path"))
         (list (string-length s) (string-ref s 4) (string-ref s 9)))
       '(15 #\" #\\))

(check "vector literal"
       (list (vector-length '#(10 20 30)) (vector-ref '#(10 20 30) 2))
       '(3 30))

(check "quote sugar equivalence"
       (list 'x `x `(a ,(+ 1 2) ,@(list 3 4)))
       (list (quote x) (quasiquote x) '(a 3 3 4)))

;; 2. Single-arm if, tail context in and/or, define procedure forms, 1M TCO (IEEE 3.5, 4.1.5, 4.2.1, 5.2)
(let ((x 0))
  (if #f (set! x 1))
  (check "single-arm if false skips body" x 0)
  (if #t (set! x 2))
  (check "single-arm if true runs body" x 2))

(define (and-tco n)
  (if (= n 0)
      #t
      (and #t (and-tco (- n 1)))))

(define (or-tco n)
  (if (= n 0)
      'done
      (or #f (or-tco (- n 1)))))

(check "and tail context 50000" (and-tco 50000) #t)
(check "or tail context 50000" (or-tco 50000) 'done)

(define (proc-dotted a . rest) (cons a rest))
(check "define dotted formals" (proc-dotted 1 2 3) '(1 2 3))

(define (tco-1m n acc)
  (if (= n 0) acc (tco-1m (- n 1) acc)))
(check "tco 1000000" (tco-1m 1000000 'ok) 'ok)

;; 3. Radix conversions (IEEE 6.5.6)
(check "number->string & string->number radices"
       (list (number->string 42 2)
             (number->string 42 8)
             (number->string 42 10)
             (string-ci=? (number->string 255 16) "ff")
             (string->number "101010" 2)
             (string->number "52" 8)
             (string->number "42" 10)
             (string->number "ff" 16)
             (string->number "FF" 16)
             (string->number "not-a-num" 10))
       '("101010" "52" "42" #t 42 42 42 255 255 #f))

;; 4. Port predicates & standard ports (IEEE 6.10.1)
(check "standard ports"
       (list (input-port? (current-input-port))
             (output-port? (current-output-port))
             (input-port? (current-output-port))
             (output-port? (current-input-port))
             (input-port? 42)
             (output-port? "s"))
       '(#t #t #f #f #f #f))

;; 5. File I/O lifecycle & read/write round-trips (IEEE 6.10.1-3)
(define io-file-a "_ieee_test_a.dat")
(define io-file-b "_ieee_test_b.dat")

(let ((out (open-output-file io-file-a)))
  (check "open-output-file is output-port" (output-port? out) #t)
  (display "; header comment" out)
  (newline out)
  (write '(alpha "a\"b\\c" #t #f #\z #\space #\newline (1 . 2) #(7 8)) out)
  (newline out)
  (write-char #\Q out)
  (write-char #\space out)
  (display "123 ; comment at EOF without newline" out)
  (close-output-port out))

(let ((in (open-input-file io-file-a)))
  (check "open-input-file is input-port" (input-port? in) #t)
  (let* ((d1 (read in))
         (ws1 (read-char in))
         (p1 (peek-char in))
         (c1 (read-char in))
         (d2 (read in))
         (d3 (read in)))
    (check "read datum round-trip (after header comment)"
           d1
           '(alpha "a\"b\\c" #t #f #\z #\space #\newline (1 . 2) #(7 8)))
    (check "read-char newline" ws1 #\newline)
    (check "peek-char after newline" p1 #\Q)
    (check "read-char matches peek-char" c1 #\Q)
    (check "read after char and trailing EOF comment" d2 123)
    (check "eof-object? after EOF comment" (eof-object? d3) #t)
    (check "eof-object? on non-eof" (list (eof-object? #f) (eof-object? '())) '(#f #f)))
  (close-input-port in))

(call-with-output-file io-file-b
  (lambda (out)
    (write '(MiXeD CaSe SymBols) out)
    (newline out)
    (display "raw-text" out)))

(check "call-with-input-file + read case-fold"
       (call-with-input-file io-file-b
         (lambda (in)
           (let* ((d (read in))
                  (nl (read-char in))
                  (sym (read in))
                  (eof (read in)))
             (list d nl sym (eof-object? eof)))))
       '((mixed case symbols) #\newline raw-text #t))

(if (> *failures* 0)
    (error "ieee io_and_syntax failed" *failures*)
    (begin
      (display "PASS ieee/io_and_syntax (")
      (display *checks*)
      (display " checks)")
      (newline)))
