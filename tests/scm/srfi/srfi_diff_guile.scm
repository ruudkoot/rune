;;; Differential test program for R7RS SRFIs supported by both Rune and Guile:
;;; 1, 2, 6, 8, 9, 11, 13, 14, 16, 26, 27, 28, 39, 69, 111.

(import
  (except (scheme base) string-map string-for-each)
  (except (scheme char) string-upcase string-downcase)
  (scheme write)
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
  (srfi 28)
  (srfi 39)
  (srfi 69)
  (srfi 111))

(define-record-type <pair-box>
  (mk-pb a b)
  pb?
  (a pb-a)
  (b pb-b set-pb-b!))

(define (emit tag val)
  (write (list tag val))
  (newline))

;; SRFI-1
(emit 'srfi1
      (list (xcons 'a 'b)
            (cons* 1 2 '(3 4))
            (iota 5 2 3)
            (list-tabulate 4 (lambda (i) (* i 2)))
            (take (drop '(a b c d e) 1) 3)
            (fold cons '() '(1 2 3))
            (fold-right cons '() '(1 2 3))
            (zip '(a b) '(1 2 3))
            (append-map (lambda (x) (list x (+ x 10))) '(1 2))
            (filter even? '(1 2 3 4 5))
            (remove even? '(1 2 3 4 5))
            (find even? '(1 3 4 6))
            (list-index even? '(1 3 4 6))
            (delete-duplicates '(1 2 1 3 2 4))
            (alist-cons 'x 1 '((y . 2)))))

;; SRFI-2
(emit 'srfi2
      (list (and-let* () 9)
            (and-let* ((x 3) (y (+ x 2)) ((> y 4))) (* x y))
            (and-let* ((x 3) (y #f)) x)))

;; SRFI-6
(let ((ip (open-input-string "hello"))
      (op (open-output-string)))
  (write-char (read-char ip) op)
  (display "i" op)
  (let ((a (get-output-string op)))
    (display "!" op)
    (emit 'srfi6 (list a (get-output-string op)))))

;; SRFI-8
(emit 'srfi8
      (receive (x y . z) (values 'a 'b 'c 'd) (list x y z)))

;; SRFI-9
(let ((v (mk-pb 1 2)))
  (set-pb-b! v 9)
  (emit 'srfi9 (list (pb? v) (pb? '(1 2)) (pb-a v) (pb-b v))))

;; SRFI-11
(emit 'srfi11
      (let-values (((a b) (values 3 4)))
        (let*-values (((s) (+ a b)) ((p) (* s 2)))
          (list s p))))

;; SRFI-13
(emit 'srfi13
      (list (string-null? "")
            (string-every char-alphabetic? "abc")
            (string-any char-numeric? "a1b")
            (string-join '("a" "b" "c") ":")
            (string-join '() ":" 'prefix)
            (string-take "abcdef" 3)
            (string-take-right "abcdef" 2)
            (string-drop "abcdef" 2)
            (string-pad "42" 5 #\0)
            (string-pad-right "42" 5 #\.)
            (string-trim-both "  hi  ")
            (string-prefix? "ab" "abcd")
            (string-suffix? "cd" "abcd")
            (string-index "hello" #\l)
            (string-index-right "hello" #\l)
            (string-contains "hello world" "wor")
            (string-upcase "aBc")
            (string-downcase "aBc")
            (string-titlecase "don't stop")
            (string-reverse "abcd")
            (string-tokenize "  foo   bar-baz\tqux ")
            (string-filter char-alphabetic? "a1b2c3")
            (string-delete char-numeric? "a1b2c3")
            (xsubstring "abc" -1 5)
            (string-replace "hello world" "there" 6 11)))

;; SRFI-14
(let ((cs (char-set #\a #\b #\c)))
  (emit 'srfi14
        (list (char-set-size char-set:ascii)
              (char-set-size char-set:empty)
              (char-set-size char-set:hex-digit)
              (char-set-size char-set:iso-control)
              (map (lambda (c) (char-set-contains? char-set:letter c)) '(#\a #\Z #\λ #\0 #\!))
              (char-set-contains? char-set:whitespace #\newline)
              (char-set-contains? char-set:blank #\tab)
              (char-set-contains? char-set:blank #\newline)
              (char-set-contains? char-set:graphic #\space)
              (char-set-contains? char-set:printing #\space)
              (char-set= (char-set-union cs (string->char-set "cd"))
                         (string->char-set "abcd"))
              (char-set= (char-set-intersection cs (string->char-set "bcd"))
                         (string->char-set "bc"))
              (char-set= (char-set-difference cs (string->char-set "b"))
                         (string->char-set "ac"))
              (char-set= (char-set-xor cs (string->char-set "bcd"))
                         (string->char-set "ad")))))

;; SRFI-16
(let ((f (case-lambda (() 'z) ((a) a) ((a b) (+ a b)))))
  (emit 'srfi16 (list (f) (f 5) (f 3 4))))

;; SRFI-26
(emit 'srfi26
      (list ((cut list 1 <> 3 <>) 2 4)
            ((cut list 1 <> <...>) 2 3 4)
            ((cute + 10 <>) 5)))

;; SRFI-27
(let ((s1 (make-random-source))
      (s2 (make-random-source)))
  (random-source-pseudo-randomize! s1 1 2)
  (random-source-pseudo-randomize! s2 1 2)
  (let* ((g1 (random-source-make-integers s1))
         (g2 (random-source-make-integers s2))
         (r1 (random-source-make-reals s1))
         (st (random-source-state-ref s1))
         (a (g1 1000))
         (_ (random-source-state-set! s1 st))
         (b (g1 1000))
         (same-next? (= (g1 500) (begin (g2 1000) (g2 500))))
         (x (r1)))
    (emit 'srfi27
          (list same-next?
                (= a b)
                (and (integer? a) (<= 0 a 999))
                (and (real? x) (< 0.0 x 1.0))))))

;; SRFI-28
(emit 'srfi28 (format "a=~a s=~s ~~ ~%" 42 "hi"))

;; SRFI-39
(let ((p (make-parameter 10 (lambda (x) (* x 2)))))
  (emit 'srfi39 (list (p) (parameterize ((p 3)) (p)) (p))))

;; SRFI-69
(let ((ht (alist->hash-table '((a . 1) (b . #f) (a . 9)))))
  (hash-table-update! ht 'a (lambda (v) (+ v 10)))
  (hash-table-update!/default ht 'c (lambda (v) (+ v 1)) 4)
  (emit 'srfi69
        (list (hash-table? ht)
              (hash-table-size ht)
              (hash-table-ref ht 'a)
              (hash-table-ref ht 'b)
              (hash-table-ref ht 'c)
              (hash-table-ref/default ht 'z 99)
              (hash-table-fold ht (lambda (k v acc) (if v (+ acc v) acc)) 0))))

;; SRFI-111
(let ((b (box 7)))
  (set-box! b 11)
  (emit 'srfi111 (list (box? b) (box? 11) (unbox b))))
