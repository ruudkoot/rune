;;; Comprehensive R7RS test suite for the 18-SRFI core bundle:
;;; SRFIs 1, 2, 6, 8, 9, 11, 13, 14, 16, 26, 27, 28, 39, 48, 69, 95, 111, 151.
;;; Run with: rscheme --language=r7rs-small --ext=srfi srfi_all_r7rs.scm

(import
  (except (scheme base)
          string-map string-for-each)
  (scheme write)
  (scheme process-context)
  (except (scheme char)
          string-upcase string-downcase)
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

;;; ---- SRFI-1: List Library ----
(check "srfi1.xcons" (xcons 'a 'b) '(b . a))
(check "srfi1.cons*" (list (cons* 1) (cons* 1 2 3) (cons* 1 2 '(3 4))) '(1 (1 2 . 3) (1 2 3 4)))
(check "srfi1.make-list" (make-list 4 'x) '(x x x x))
(check "srfi1.list-tabulate" (list-tabulate 4 (lambda (i) (* i i))) '(0 1 4 9))
(check "srfi1.iota" (list (iota 4) (iota 4 10) (iota 4 10 -2)) '((0 1 2 3) (10 11 12 13) (10 8 6 4)))
(let ((c (circular-list 1 2 3)))
  (check "srfi1.circular?" (list (circular-list? c) (proper-list? c) (dotted-list? c)) '(#t #f #f))
  (check "srfi1.length+" (list (length+ '(a b c)) (length+ c)) '(3 #f))
  (check "srfi1.take.circ" (take c 5) '(1 2 3 1 2))
  (check "srfi1.map.circ" (map + '(10 20 30 40) c) '(11 22 33 41)))
(check "srfi1.dotted?" (list (dotted-list? '(a . b)) (dotted-list? 'a) (proper-list? '())) '(#t #t #t))
(check "srfi1.not-pair?" (list (not-pair? '()) (not-pair? '(1 . 2))) '(#t #f))
(check "srfi1.null-list?" (list (null-list? '()) (null-list? '(1))) '(#t #f))
(check "srfi1.list=" (list (list= =) (list= = '(1 2) '(1 2)) (list= = '(1 2) '(1 3))) '(#t #t #f))
(check "srfi1.selectors"
       (let ((xs '(1 2 3 4 5 6 7 8 9 10)))
         (list (first xs) (second xs) (third xs) (fourth xs) (fifth xs)
               (sixth xs) (seventh xs) (eighth xs) (ninth xs) (tenth xs)))
       '(1 2 3 4 5 6 7 8 9 10))
(check "srfi1.car+cdr" (call-with-values (lambda () (car+cdr '(1 2 3))) list) '(1 (2 3)))
(check "srfi1.take-drop" (list (take '(a b c d) 2) (drop '(a b c d) 2)
                               (take-right '(a b c d) 2) (drop-right '(a b c d) 2))
       '((a b) (c d) (c d) (a b)))
(check "srfi1.split-at" (call-with-values (lambda () (split-at '(1 2 3 4 5) 2)) list) '((1 2) (3 4 5)))
(check "srfi1.last" (list (last '(1 2 3)) (last-pair '(1 2 3))) '(3 (3)))
(check "srfi1.concatenate" (concatenate '((1 2) () (3 4))) '(1 2 3 4))
(check "srfi1.append!" (append! (list 1 2) (list 3 4) '()) '(1 2 3 4))
(check "srfi1.reverse!" (reverse! (list 1 2 3 4)) '(4 3 2 1))
(check "srfi1.append-rev" (append-reverse '(3 2 1) '(4 5)) '(1 2 3 4 5))
(check "srfi1.zip" (zip '(a b c) '(1 2)) '((a 1) (b 2)))
(check "srfi1.unzip2" (call-with-values (lambda () (unzip2 '((1 a) (2 b)))) list) '((1 2) (a b)))
(check "srfi1.count" (count even? '(1 2 3 4 5 6)) 3)
(check "srfi1.fold" (list (fold cons '() '(1 2 3)) (fold-right cons '() '(1 2 3))) '((3 2 1) (1 2 3)))
(check "srfi1.unfold" (unfold (lambda (x) (> x 4)) (lambda (x) (* x x)) (lambda (x) (+ x 1)) 1) '(1 4 9 16))
(check "srfi1.reduce" (list (reduce + 0 '(1 2 3 4)) (reduce + 99 '())) '(10 99))
(check "srfi1.append-map" (append-map (lambda (x) (list x (- x))) '(1 2 3)) '(1 -1 2 -2 3 -3))
(check "srfi1.filter-map" (filter-map (lambda (x) (and (even? x) (* x 10))) '(1 2 3 4)) '(20 40))
(check "srfi1.filter-part-rem"
       (list (filter even? '(1 2 3 4))
             (remove even? '(1 2 3 4))
             (call-with-values (lambda () (partition even? '(1 2 3 4))) list))
       '((2 4) (1 3) ((2 4) (1 3))))
(check "srfi1.search"
       (list (find even? '(1 3 4 6))
             (find-tail even? '(1 3 4 6))
             (any even? '(1 3 5))
             (every even? '(2 4 6))
             (list-index even? '(1 3 4 6))
             (take-while even? '(2 4 5 6))
             (drop-while even? '(2 4 5 6))
             (call-with-values (lambda () (span even? '(2 4 5 6))) list)
             (call-with-values (lambda () (break even? '(1 3 4 6))) list))
       '(4 (4 6) #f #t 2 (2 4) (5 6) ((2 4) (5 6)) ((1 3) (4 6))))
(check "srfi1.delete"
       (list (delete 2 '(1 2 3 2 4))
             (delete-duplicates '(1 2 1 3 2 4)))
       '((1 3 4) (1 2 3 4)))
(check "srfi1.alist"
       (let ((a (alist-cons 'x 1 '((y . 2) (x . 3)))))
         (list (alist-copy a) (alist-delete 'x a)))
       '(((x . 1) (y . 2) (x . 3)) ((y . 2))))
(check "srfi1.lset"
       (list (lset<= eq? '(a b) '(c b a))
             (lset= eq? '(a b) '(b a a))
             (lset-union eq? '(a b) '(b c))
             (lset-intersection eq? '(a b c) '(b c d))
             (lset-difference eq? '(a b c) '(b d))
             (lset-xor eq? '(a b) '(b c)))
       '(#t #t (c a b) (b c) (a c) (c a)))

;;; ---- SRFI-2: and-let* ----
(check "srfi2.basic"
       (list (and-let* () 42)
             (and-let* ((x 2) (y (+ x 3)) ((> y 4))) (* x y))
             (and-let* ((x 2) (y #f)) (+ x 1))
             (and-let* ((x #f)) x))
       '(42 10 #f #f))

;;; ---- SRFI-6: String Ports ----
(let ((ip (open-input-string "hello 123"))
      (op (open-output-string)))
  (write-char (read-char ip) op)
  (display "i!" op)
  (check "srfi6.out" (get-output-string op) "hi!")
  (display " there" op)
  (check "srfi6.non-destructive" (get-output-string op) "hi! there"))

;;; ---- SRFI-8: receive ----
(check "srfi8.receive"
       (receive (a b . rest) (values 1 2 3 4) (list a b rest))
       '(1 2 (3 4)))

;;; ---- SRFI-9: define-record-type ----
(define-record-type <pt>
  (make-pt x y)
  pt?
  (x pt-x)
  (y pt-y set-pt-y!))
(let ((p (make-pt 3 4)))
  (set-pt-y! p 9)
  (check "srfi9.record" (list (pt? p) (pt? '(3 4)) (pt-x p) (pt-y p)) '(#t #f 3 9)))

;;; ---- SRFI-11: let-values / let*-values ----
(check "srfi11.values"
       (let-values (((a b) (values 1 2))
                    ((c . d) (values 3 4 5)))
         (let*-values (((s) (+ a b c))
                       ((s2) (* s 2)))
           (list s s2 d)))
       '(6 12 (4 5)))

;;; ---- SRFI-14: Character-Set Library ----
(check "srfi14.std"
       (list (char-set-size char-set:ascii)
             (char-set-size char-set:empty)
             (char-set-contains? char-set:letter #\λ)
             (char-set-contains? char-set:lower-case #\λ)
             (char-set-contains? char-set:upper-case #\Λ)
             (char-set-contains? char-set:title-case #\x01C5)
             (char-set-contains? char-set:digit #\9)
             (char-set-contains? char-set:hex-digit #\f)
             (char-set-contains? char-set:whitespace #\newline)
             (char-set-contains? char-set:blank #\tab)
             (char-set-contains? char-set:blank #\newline)
             (char-set-contains? char-set:graphic #\space)
             (char-set-contains? char-set:printing #\space)
             (char-set-contains? char-set:iso-control #\x0007)
             (char-set-contains? char-set:punctuation #\!)
             (char-set-contains? char-set:symbol #\$))
       '(128 0 #t #t #t #t #t #t #t #t #f #f #t #t #t #t))
(check "srfi14.surrogates"
       (list (char-set-size (ucs-range->char-set #xD700 #xE100 #f))
             (char-set= char-set:full (char-set-complement char-set:empty)))
       '(512 #t))
(check-err "srfi14.surrogates.err"
           (lambda () (ucs-range->char-set #xD700 #xE100 #t)))
(let ((cs (char-set #\a #\b #\c)))
  (check "srfi14.ops"
         (list (char-set->string cs)
               (char-set= (char-set-adjoin cs #\d) (string->char-set "abcd"))
               (char-set<= cs (string->char-set "abcde"))
               (char-set->string (char-set-intersection cs (string->char-set "bcd")))
               (char-set->string (char-set-difference cs (string->char-set "b")))
               (char-set->string (char-set-xor cs (string->char-set "bcd")))
               (char-set-count char-upper-case? (string->char-set "aBcDe")))
         '("abc" #t #t "bc" "ac" "ad" 2))
  (check "srfi14.cursor"
         (let loop ((cur (char-set-cursor cs)) (acc '()))
           (if (end-of-char-set? cur)
               (reverse acc)
               (loop (char-set-cursor-next cs cur)
                     (cons (char-set-ref cs cur) acc))))
         '(#\a #\b #\c))
  (check "srfi14.diff+int"
         (call-with-values
           (lambda () (char-set-diff+intersection cs (string->char-set "bd")))
           (lambda (d i) (list (char-set->string d) (char-set->string i))))
         '("ac" "b")))

;;; ---- SRFI-13: String Library ----
(check "srfi13.preds"
       (list (string-null? "")
             (string-null? "a")
             (string-every char-alphabetic? "abc")
             (string-every char-alphabetic? "ab1c")
             (string-any char-numeric? "ab1c"))
       '(#t #f #t #f #t))
(check "srfi13.construct"
       (list (string-tabulate (lambda (i) (integer->char (+ 65 i))) 4)
             (reverse-list->string '(#\c #\b #\a))
             (string-join '("a" "b" "c") ":")
             (string-join '() ":" 'prefix)
             (string-join '("x") ":" 'suffix))
       '("ABCD" "abc" "a:b:c" "" "x:"))
(check "srfi13.slice-trim-pad"
       (list (string-take "abcdef" 2)
             (string-take-right "abcdef" 2)
             (string-drop "abcdef" 2)
             (string-drop-right "abcdef" 2)
             (string-pad "42" 5 #\0)
             (string-pad-right "42" 5 #\.)
             (string-trim "  hi  ")
             (string-trim-right "  hi  ")
             (string-trim-both "  hi  "))
       '("ab" "ef" "cdef" "abcd" "00042" "42..." "hi  " "  hi" "hi"))
(check "srfi13.cmp-search"
       (list (string< "abc" "abd")
             (string-ci= "HeLLo" "hello")
             (string-prefix? "pre" "prefix")
             (string-suffix? "fix" "prefix")
             (string-index "hello world" #\o)
             (string-index-right "hello world" #\o)
             (string-skip "   abc" char-set:whitespace)
             (string-count "banana" #\a)
             (string-contains "hello world" "wor")
             (string-contains-ci "Hello World" "WOR"))
       '(#t #t #t #t 4 7 3 3 6 6))
(check "srfi13.case-rev-tok"
       (list (string-upcase "aBc")
             (string-downcase "aBc")
             (string-titlecase "don't stop 3abc")
             (string-reverse "abcd")
             (string-tokenize "  foo   bar-baz\tqux ")
             (string-filter char-alphabetic? "a1b2c3")
             (string-delete char-numeric? "a1b2c3")
             (xsubstring "abc" -1 5)
             (string-replace "hello world" "there" 6 11))
       '("ABC" "abc" "Don'T Stop 3Abc" "dcba"
         ("foo" "bar-baz" "qux") "abc" "abc" "cabcab" "hello there"))
(check "srfi13.map-fold-kmp"
       (list (string-map char-upcase "abcde" 1 4)
             (string-fold (lambda (c a) (+ a (char->integer c))) 0 "AB")
             (string-unfold zero? (lambda (n) (integer->char (+ 48 n))) (lambda (n) (- n 1)) 3)
             (let* ((pat "ababa")
                    (rv (make-kmp-restart-vector pat)))
               (string-kmp-partial-search pat rv "xxababa" 0))
             (= (s13:string-hash "abc" 100 0 3) (s13:string-hash "xxabcyy" 100 2 5)))
       '("BCD" 131 "321" -7 #t))
(check "srfi13.let-start+end"
       (let-string-start+end (s e) 'test "abcdef" '(1 4) (list s e))
       '(1 4))

;;; ---- SRFI-16: case-lambda ----
(let ((f (case-lambda
           (() 'zero)
           ((x) (list 'one x))
           ((x y . r) (list 'many x y r)))))
  (check "srfi16" (list (f) (f 1) (f 1 2 3 4)) '(zero (one 1) (many 1 2 (3 4)))))

;;; ---- SRFI-26: cut & cute ----
(check "srfi26.cut"
       (list ((cut list 1 <> 3 <> 5) 2 4)
             ((cut list 1 <> <...>) 2 3 4)
             ((cut <> 10 20) +))
       '((1 2 3 4 5) (1 2 3 4) 30))
(let ((n 0))
  (let ((f (cute list (begin (set! n (+ n 1)) n) <>)))
    (check "srfi26.cute" (list n (f 'a) (f 'b) n) '(1 (1 a) (1 b) 1))))

;;; ---- SRFI-27: Sources of Random Bits ----
(let ((rs1 (make-random-source))
      (rs2 (make-random-source)))
  (random-source-pseudo-randomize! rs1 3 7)
  (random-source-pseudo-randomize! rs2 3 7)
  (let* ((g1 (random-source-make-integers rs1))
         (g2 (random-source-make-integers rs2))
         (r1 (random-source-make-reals rs1))
         (seq1 (list (g1 1000) (g1 1000000) (g1 (expt 10 30))))
         (seq2 (list (g2 1000) (g2 1000000) (g2 (expt 10 30))))
         (st (random-source-state-ref rs1))
         (next-a (g1 100000))
         (_ (random-source-state-set! rs1 st))
         (next-b (g1 100000))
         (rv (r1))
         (r-unit ((random-source-make-reals rs1 1/4))))
    (check "srfi27.pseudo" seq1 seq2)
    (check "srfi27.state" next-a next-b)
    (check-true "srfi27.real-bounds" (and (real? rv) (< 0.0 rv 1.0)))
    (check-true "srfi27.unit-bounds" (and (exact? r-unit) (< 0 r-unit 1))))
  (random-source-randomize! rs1)
  (check-true "srfi27.randomize" (random-source? rs1)))

;;; ---- SRFI-28: Basic Format Strings ----
(check "srfi28.basic"
       (list (fmt28:format "hi ~a ~s ~~ ~%" "world" "q")
             (fmt28:format #f "~a=~s" 'x '(1 2)))
       '("hi world \"q\" ~ \n" "x=(1 2)"))
(let ((p (open-output-string)))
  (fmt28:format p "~a:~s" 'k "v")
  (check "srfi28.port" (get-output-string p) "k:\"v\""))

;;; ---- SRFI-39: Parameter Objects ----
(let ((p (make-parameter 10 (lambda (x) (* x 2)))))
  (check "srfi39.init" (p) 20)
  (check "srfi39.param"
         (list (parameterize ((p 5)) (p)) (p))
         '(10 20))
  (guard (ex (#t #t))
    (parameterize ((p 99)) (error "boom")))
  (check "srfi39.unwind" (p) 20))

;;; ---- SRFI-48: Intermediate Format Strings ----
(check "srfi48.all"
       (list (format "~5a|~5d|~x|~o|~b|~c" "hi" 42 255 9 5 #\Z)
             (format "~6,2f|~7,2f|~*,*f" 3.14159 9.999 5 1 1.25)
             (format "~10,2e" 1234.5)
             (format "~?|" "~a:~s" '(1 "a"))
             (format "~3_~2%~&x~&y~ty")
             (format "abc~\n   def")
             (string? (format "~h")))
       '("hi   |   42|ff|11|101|Z"
         "  3.14|  10.00|  1.2"
         "   1.23e+3"
         "1:\"a\"|"
         "   \n\nx\ny\ty"
         "abcdef"
         #t))

;;; ---- SRFI-69: Basic Hash Tables ----
(let ((ht (alist->hash-table '((a . 1) (b . #f) (a . 99)))))
  (check "srfi69.alist-prec"
         (list (hash-table-size ht)
               (hash-table-ref ht 'a)
               (hash-table-ref ht 'b)
               (hash-table-exists? ht 'b)
               (hash-table-ref/default ht 'c 77))
         '(2 1 #f #t 77))
  (hash-table-update! ht 'a (lambda (v) (+ v 10)))
  (hash-table-update!/default ht 'c (lambda (v) (* v 2)) 5)
  (hash-table-delete! ht 'b)
  (check "srfi69.update-del"
         (list (hash-table-ref ht 'a) (hash-table-ref ht 'c) (hash-table-exists? ht 'b))
         '(11 10 #f))
  (let ((ht2 (hash-table-copy ht)))
    (hash-table-set! ht2 'd 40)
    (check "srfi69.copy-indep"
           (list (hash-table-exists? ht 'd) (hash-table-size ht2)
                 (= (hash-table-fold ht2 (lambda (k v a) (+ a v)) 0) 61))
           '(#f 3 #t)))
  (check-true "srfi69.hash-fns"
              (and (= (string-hash "abc" 100) (string-hash "abc" 100))
                   (= (string-ci-hash "AbC" 100) (string-ci-hash "aBc" 100))
                   (procedure? (hash-table-hash-function (make-hash-table eq?))))))

;;; ---- SRFI-95: Sorting and Merging ----
(check "srfi95.sort-merge"
       (list (sorted? '(1 1 2 5) <)
             (sorted? '(1 1 2) <=)
             (sorted? #(1 2 3) <)
             (sorted? #(2 1) <)
             (merge '(1 3 5) '(2 3 4) <)
             (sort '((2 a) (1 x) (2 b) (1 y)) < car)
             (sort #(4 1 3 2) <))
       '(#t #f #t #f (1 2 3 3 4 5) ((1 x) (1 y) (2 a) (2 b)) #(1 2 3 4)))
(let ((xs (list 4 1 3 2))
      (vs (vector 4 1 3 2)))
  (let ((s (sort! xs <)))
    (sort! vs <)
    (check "srfi95.bang" (list s vs) '((1 2 3 4) #(1 2 3 4)))))

;;; ---- SRFI-111: Boxes ----
(let ((b (box 10)))
  (set-box! b 25)
  (check "srfi111" (list (box? b) (box? 25) (unbox b)) '(#t #f 25)))

;;; ---- SRFI-151: Bitwise Operations ----
(check "srfi151.all"
       (list (bitwise-not 0)
             (bitwise-and)
             (bitwise-and #b1100 #b1010)
             (bitwise-and -2 3)
             (bitwise-ior #b1100 #b1010)
             (bitwise-xor #b1100 #b1010)
             (bitwise-eqv)
             (bitwise-eqv 5)
             (bitwise-eqv #b1100 #b1010)
             (bitwise-nand 3 1)
             (bitwise-nor 2 1)
             (bitwise-andc1 #b1010 #b1100)
             (bitwise-andc2 #b1010 #b1100)
             (bitwise-orc1 #b1010 #b1100)
             (bitwise-orc2 #b1010 #b1100)
             (arithmetic-shift 1 100)
             (arithmetic-shift -3 -1)
             (bit-count 15)
             (bit-count -1)
             (bit-count -2)
             (integer-length 0)
             (integer-length -9)
             (bitwise-if #b1010 #b1111 #b0000)
             (bit-set? 2 6)
             (bit-set? 0 6)
             (copy-bit 0 6 #t)
             (copy-bit 1 6 #f)
             (bit-swap 0 1 6)
             (any-bit-set? 3 4)
             (every-bit-set? 3 7)
             (first-set-bit 0)
             (first-set-bit 12)
             (bit-field #b110110 1 4)
             (bit-field-any? #b1001 1 3)
             (bit-field-every? #b1110 1 4)
             (bit-field-clear #b1111 1 3)
             (bit-field-set #b1001 1 3)
             (bit-field-replace #b1111 #b10 1 3)
             (bit-field-replace-same #b1111 #b0100 1 3)
             (bit-field-rotate #b1011 1 0 4)
             (bit-field-rotate #b1011 -1 0 4)
             (bit-field-reverse #b1100 0 4)
             (bits->list 6)
             (bits->list -3)
             (list->bits '(#f #t #t))
             (bits->vector 6 4)
             (vector->bits #(#f #t #t))
             (bits #f #t #t)
             (bitwise-fold cons '() 6)
             (bitwise-unfold (lambda (n) (= n 4)) odd? (lambda (n) (+ n 1)) 0))
       (list -1 -1 8 2 14 6 -1 5 -7 -2 -4 4 2 -3 -5
             1267650600228229401496703205376 -2
             4 0 1 0 4 #b1010 #t #f 7 4 5 #f #t -1 2
             #b011 #f #t #b1001 #b1111 #b1101 #b1101
             #b0111 #b1101 #b0011
             '(#f #t #t) '(#t #f) 6 #(#f #t #t #f) 6 6 '(#t #t #f) #b1010))
(let ((g (make-bitwise-generator 6)))
  (let* ((a (g)) (b (g)) (c (g)) (d (g)))
    (check "srfi151.gen" (list a b c d) '(#f #t #t #f))))

(display "R7RS SRFI suite: ")
(display *passed*) (display " passed, ")
(display *failed*) (display " failed") (newline)
(when (> *failed* 0)
  (exit 1))
