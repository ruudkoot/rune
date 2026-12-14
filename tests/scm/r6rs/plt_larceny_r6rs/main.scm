#!r6rs
;;; Comprehensive PLT/Larceny-style R6RS Conformance Suite (`--language=r6rs`)
;;; Covers R6RS Report §§4-12 + all 19 standard libraries + composite (rnrs (6)):
;;;   (rnrs base (6)), (rnrs unicode (6)), (rnrs bytevectors (6)),
;;;   (rnrs lists (6)), (rnrs sorting (6)), (rnrs control (6)),
;;;   (rnrs records procedural/inspection/syntactic (6)),
;;;   (rnrs exceptions (6)), (rnrs conditions (6)),
;;;   (rnrs io ports (6)), (rnrs io simple (6)), (rnrs files (6)),
;;;   (rnrs programs (6)), (rnrs arithmetic fixnums/flonums/bitwise (6)),
;;;   (rnrs syntax-case (6)), (rnrs hashtables (6)), (rnrs enums (6)),
;;;   (rnrs eval (6)), (rnrs mutable-pairs (6)), (rnrs mutable-strings (6)),
;;;   (rnrs r5rs (6)), and composite (rnrs (6)), plus external .sls libraries,
;;;   version constraints, explicit (for ... expand/(meta 2)) phasing, and
;;;   R6RS §8 interleaved top-level program definitions and expressions.

(import
  (rnrs (6))
  (rnrs eval (6))
  (rnrs mutable-pairs (6))
  (rnrs mutable-strings (6))
  (rnrs r5rs (6))
  (plt verlib ((>= 1)))
  (only (plt verlib (and ((>= 1)) (not (2)))) ver-pub)
  (prefix (plt macros (1 0)) m:)
  (plt records_helper (1)))

;; R6RS §8: top-level programs may interleave definitions and expressions
(define *checks* 0)
(define *failures* 0)

(define (test-equal name expect actual)
  (set! *checks* (+ *checks* 1))
  (unless (equal? expect actual)
    (set! *failures* (+ *failures* 1))
    (display "FAIL ")
    (display name)
    (display ": expected ")
    (write expect)
    (display " got ")
    (write actual)
    (newline)))

(define (test-assert name expr)
  (test-equal name #t (if expr #t #f)))

(define (test-approx name expect actual tol)
  (set! *checks* (+ *checks* 1))
  (when (or (not (number? actual))
            (> (magnitude (- actual expect)) tol))
    (set! *failures* (+ *failures* 1))
    (display "FAIL approx ")
    (display name)
    (display ": expected ~")
    (write expect)
    (display " got ")
    (write actual)
    (newline)))

(define-syntax test
  (syntax-rules ()
    ((test expect expr)
     (test-equal 'expr expect expr))))

(define-syntax test-raises
  (syntax-rules ()
    ((test-raises name expr)
     (test-equal name #t
                 (guard (e (else #t))
                   expr
                   #f)))))

(define-syntax test-cond
  (syntax-rules ()
    ((test-cond name pred expr)
     (test-equal name #t
                 (guard (e ((pred e) #t) (else #f))
                   expr
                   #f)))))

;; Interleaved expression before remaining definitions (R6RS §8)
(test '(1 2 3) ver-tag)
(test 42 (ver-add 19 23))
(test 'from-verlib-1.2.3 ver-pub)
(test 55 (m:phase-add-macro 20 35))
(m:define-const-macro meta2-magic 777)
(test 777 (meta2-magic))

;;; =====================================================================
;;; Section 1: Lexical Syntax, Case Sensitivity, Directives (R6RS 4.2)
;;; =====================================================================
(define CaseFoo 11)
(define casefoo 22)
(test '(11 22 #f) (list CaseFoo casefoo (eq? 'Alpha 'alpha)))
(test #f (eq? #f '()))
(test #vu8(1 2 255) (u8-list->bytevector '(1 2 255)))
(test '(#\A #\x00e9 #\newline) (string->list "A\x00e9;\n"))
(test 10 [+ 4 6])
(test 'ok #| outer #| nested |# comment |# #;(skipped form) 'ok)
(test '(foo Bar)
      (let* ((p (open-string-input-port "#!fold-case FOO #!no-fold-case Bar"))
             (a (get-datum p))
             (b (get-datum p)))
        (close-port p)
        (list a b)))

;;; =====================================================================
;;; Section 2: Proper Tail Recursion & letrec* (R6RS 5.11, 11.4.6, 11.20)
;;; =====================================================================
(letrec ((even-tco? (lambda (n) (if (= n 0) #t (odd-tco? (- n 1)))))
         (odd-tco?  (lambda (n) (if (= n 0) #f (even-tco? (- n 1))))))
  (test #t (even-tco? 100000)))

(test '(1 3 12)
      (letrec* ((a 1)
                (b (+ a 2))
                (c (* (+ a b) 3)))
        (list a b c)))

(test-raises "letrec* unassigned variable reference detected"
             (letrec* ((a b) (b 1)) a))

;;; =====================================================================
;;; Section 3: (rnrs base (6)) Core, Equivalence, Arithmetic, Data, Control
;;; =====================================================================
(test 'recipient
      (cond ((assq 'k '((a . 1) (k . recipient))) => cdr)
            (else 'miss)))
(test 'two
      (case (* 2 3)
        ((1 3 5) 'odd)
        ((2 4 6) 'two)
        (else 'other)))
(test 3 (let-values (((a b) (values 1 2))) (+ a b)))
(test '(1 2 3) (let*-values (((a) 1) ((b c) (values (+ a 1) (+ a 2)))) (list a b c)))

;; identifier-syntax & variable transformer
(let ((slot 10))
  (define-syntax slot-box
    (identifier-syntax
      (id slot)
      ((set! id v) (set! slot (* 2 v)))))
  (let ((before slot-box))
    (set! slot-box 21)
    (test '(10 42 42) (list before slot slot-box))))

;; cycle-safe equal?
(let ((c1 (cons 'x '()))
      (c2 (cons 'x (cons 'x '()))))
  (set-cdr! c1 c1)
  (set-cdr! (cdr c2) c2)
  (test #t (equal? c1 c2)))
(test #t (boolean=? #t #t #t))
(test #f (boolean=? #t #f #t))
(test #t (symbol=? 's 's 's))
(test #f (symbol=? 's 't 's))

;; div / mod / div0 / mod0
(test '(-13 7) (call-with-values (lambda () (div-and-mod -123 10)) list))
(test '(-12 -3) (call-with-values (lambda () (div0-and-mod0 -123 10)) list))
(test '(-4 3 -3 -2) (list (div -17 5) (mod -17 5) (div0 -17 5) (mod0 -17 5)))
(test #t (real-valued? 3+0.0i))
(test #f (real? 3+0.0i))
(test #t (rational-valued? 1/2+0i))
(test #t (integer-valued? 5.0+0.0i))
(test #f (integer-valued? 5.5+0.0i))
(test '(#t #f #t #t) (list (finite? 42) (finite? +inf.0) (infinite? -inf.0) (nan? +nan.0)))
(test '(5 4) (call-with-values (lambda () (exact-integer-sqrt 29)) list))
(test 1/3 (rationalize 3/10 1/10))
(test "ff" (number->string 255 16))
(test "0.5" (number->string 0.5 10 10))
(test 255 (string->number "#xff"))
(test-approx "angle(-1)" 3.141592653589793 (angle -1) 1e-12)
(test-approx "atan(1,1)" 0.7853981633974483 (atan 1 1) 1e-12)
(test 3/4 (sqrt 9/16))
(test #t (exact? (sqrt 9/16)))

;; lists, strings, vectors, control
(test '(1 2 3 4) (append '(1 2) '(3 4)))
(test '(3 2 1) (reverse '(1 2 3)))
(test '(12 24 36) (map + '(1 2 3) '(11 22 33)))
(test '#(11 22 33) (vector-map + '#(1 2 3) '#(10 20 30)))
(test "bc" (substring "abcd" 1 3))
(test "a-b" (string-append "a" "-" "b"))
(test 42 (assert (+ 20 22)))
(test-cond "assert #f raises &assertion" assertion-violation? (assert #f))
(test-cond "error raises &error" error? (error 'plt-test "boom" 1 2))
(test-cond "assertion-violation raises &assertion" assertion-violation? (assertion-violation 'plt-test "bad" 'x))

;; call/cc + dynamic-wind
(let ((log '()))
  (let ((res (call/cc
               (lambda (exit-k)
                 (dynamic-wind
                   (lambda () (set! log (cons 'in log)))
                   (lambda () (exit-k 'escaped))
                   (lambda () (set! log (cons 'out log))))))))
    (test '(escaped (out in)) (list res log))))

;;; =====================================================================
;;; Section 4: (rnrs unicode (6)) — All 30 General Categories & Case
;;; =====================================================================
(test '(#\A #\a #\x01c5 #\x03c3)
      (list (char-upcase #\a) (char-downcase #\A) (char-titlecase #\x01c6) (char-foldcase #\x03a3)))
(test '(#t #t #t #t #t)
      (list (char-alphabetic? #\x03bb) (char-numeric? #\x0665) (char-whitespace? #\x2028)
            (char-upper-case? #\A) (char-title-case? #\x01c5)))
(test "FUSS \x03a3;" (string-upcase "Fu\x00df; \x03c2;"))
(test "\x03bf;\x03c2; a\x03c3;b" (string-downcase "\x039f;\x03a3; A\x03a3;B"))
(test "Hello World \x01c5;a A\x03c2;" (string-titlecase "hello world \x01c6;A A\x03a3;"))
(test "fuss ss" (string-foldcase "Fu\x00df; \x1e9e;"))
(test #t (string-ci=? "Fu\x00df;" "FUSS"))
(test "\x00e9;" (string-normalize-nfc "e\x0301;"))
(test "e\x0301;" (string-normalize-nfd "\x00e9;"))
(test "1\x2044;4\x00c5;" (string-normalize-nfkc "\x00bc;\x212b;"))
(test "fi1\x2044;4" (string-normalize-nfkd "\xfb01;\x00bc;"))

;; All 29 non-surrogate Unicode General Categories reachable as R6RS scalar chars
(test '(Lu Ll Lt Lm Lo Mn Mc Me Nd Nl No Ps Pe Pi Pf Pd Pc Po Sc Sm Sk So Zs Zl Zp Cc Cf Co Cn)
      (map char-general-category
           (list #\A #\a #\x01c5 #\x02b0 #\x4e00
                 #\x0301 #\x0903 #\x20dd
                 #\5 #\x2160 #\x00bc
                 #\( #\) #\x00ab #\x00bb #\- #\_ #\!
                 #\$ #\+ #\^ #\x00a9
                 #\space #\x2028 #\x2029
                 #\x0000 #\x200b #\xe000 #\x0378)))
(test-assert "native-endianness is big or little" (memq (native-endianness) '(big little)))

;;; =====================================================================
;;; Section 5: (rnrs bytevectors (6))
;;; =====================================================================
(let ((bv (make-bytevector 16 0)))
  (bytevector-u8-set! bv 0 255)
  (bytevector-s8-set! bv 1 -42)
  (test '(255 -42) (list (bytevector-u8-ref bv 0) (bytevector-s8-ref bv 1)))
  (bytevector-u16-set! bv 0 #x1234 (endianness big))
  (bytevector-s16-set! bv 2 -1234 (endianness little))
  (test '(#x1234 -1234) (list (bytevector-u16-ref bv 0 (endianness big))
                              (bytevector-s16-ref bv 2 (endianness little))))
  (bytevector-u32-set! bv 0 #xdeadbeef (endianness big))
  (bytevector-s32-set! bv 4 -123456789 (endianness little))
  (test '(#xdeadbeef -123456789) (list (bytevector-u32-ref bv 0 (endianness big))
                                       (bytevector-s32-ref bv 4 (endianness little))))
  (bytevector-u64-set! bv 0 #x0123456789abcdef (endianness big))
  (bytevector-s64-set! bv 8 -987654321098765 (endianness little))
  (test '(#x0123456789abcdef -987654321098765)
        (list (bytevector-u64-ref bv 0 (endianness big))
              (bytevector-s64-ref bv 8 (endianness little))))
  (bytevector-u16-native-set! bv 0 #xabcd)
  (test #xabcd (bytevector-u16-native-ref bv 0))
  (bytevector-u32-native-set! bv 0 #x12345678)
  (test #x12345678 (bytevector-u32-native-ref bv 0))
  (bytevector-u64-native-set! bv 0 #x0102030405060708)
  (test #x0102030405060708 (bytevector-u64-native-ref bv 0))
  (bytevector-ieee-single-set! bv 0 -3.5 (endianness big))
  (bytevector-ieee-double-set! bv 8 1.5 (endianness little))
  (test '(-3.5 1.5) (list (bytevector-ieee-single-ref bv 0 (endianness big))
                          (bytevector-ieee-double-ref bv 8 (endianness little)))))

(let ((cbv (u8-list->bytevector '(1 2 3 4 5 6))))
  (bytevector-copy! cbv 0 cbv 2 4)
  (test '(1 2 1 2 3 4) (bytevector->u8-list cbv)))

(let ((abv (make-bytevector 6 0)))
  (bytevector-uint-set! abv 0 #x123456 (endianness big) 3)
  (bytevector-sint-set! abv 3 -123456 (endianness little) 3)
  (test '(#x123456 -123456)
        (list (bytevector-uint-ref abv 0 (endianness big) 3)
              (bytevector-sint-ref abv 3 (endianness little) 3))))

(let ((s "A\x00e9;\x4e2d;\x1f600;"))
  (test #t (string=? s (utf8->string (string->utf8 s))))
  (test #t (string=? s (utf16->string (string->utf16 s (endianness big)) (endianness big))))
  (test #t (string=? s (utf32->string (string->utf32 s (endianness little)) (endianness little))))
  (test '(#x41) (map char->integer (string->list (utf16->string #vu8(#xfe #xff 0 65) (endianness little) #f)))))

;;; =====================================================================
;;; Section 6: (rnrs lists), (rnrs sorting), (rnrs control)
;;; =====================================================================
(test 4 (find even? '(1 3 4 6)))
(test #t (for-all < '(1 2 3) '(2 3 4)))
(test #t (exists = '(1 2 3) '(4 2 6)))
(test '(1 3 5) (filter odd? '(1 2 3 4 5 6)))
(test '((2 4) (1 3 5)) (call-with-values (lambda () (partition even? '(1 2 3 4 5))) list))
(test '(3 2 1) (fold-left (lambda (acc x) (cons x acc)) '() '(1 2 3)))
(test '(1 2 3) (fold-right cons '() '(1 2 3)))
(test '(1 3 5) (remp even? '(1 2 3 4 5)))
(test '((1) (3)) (remove '(2) '((1) (2) (3) (2))))
(test '(1 3) (remv 2 '(1 2 3 2)))
(test '(a c) (remq 'b '(a b c b)))
(test '(2 3) (memp even? '(1 2 3)))
(test '((2) (3)) (member '(2) '((1) (2) (3))))
(test '(2 3) (memv 2 '(1 2 3)))
(test '(b c) (memq 'b '(a b c)))
(test '(2 . b) (assp even? '((1 . a) (2 . b))))
(test '((2) . b) (assoc '(2) '(((1) . a) ((2) . b))))
(test '(2 . b) (assv 2 '((1 . a) (2 . b))))
(test '(b . 2) (assq 'b '((a . 1) (b . 2))))
(test '(1 2 3 4) (cons* 1 2 '(3 4)))

;; Stable O(n log n) sorting
(let ((in '((2 . a) (1 . x) (2 . b) (1 . y) (2 . c))))
  (test '((1 . x) (1 . y) (2 . a) (2 . b) (2 . c))
        (list-sort (lambda (p q) (< (car p) (car q))) in))
  (let ((v (list->vector in)))
    (test '((1 . x) (1 . y) (2 . a) (2 . b) (2 . c))
          (vector->list (vector-sort (lambda (p q) (< (car p) (car q))) v)))
    (vector-sort! (lambda (p q) (< (car p) (car q))) v)
    (test '((1 . x) (1 . y) (2 . a) (2 . b) (2 . c)) (vector->list v))))

(let ((cl (case-lambda (() 0) ((x) x) ((x y . r) (apply + x y r)))))
  (test '(0 5 10) (list (cl) (cl 5) (cl 1 2 3 4))))

;;; =====================================================================
;;; Section 7: (rnrs records procedural/inspection/syntactic)
;;; =====================================================================
(define-record-type ng-local
  (fields (mutable val))
  (nongenerative plt-larceny-box-uid-1))

(test #t (eq? plt-box-rtd (record-type-descriptor ng-local)))
(let ((b (make-plt-box 77))
      (s (make-plt-secret 'hidden)))
  (test #t (ng-local? b))
  (test #t (plt-box? b))
  (test 77 (ng-local-val b))
  (ng-local-val-set! b 88)
  (test 88 (plt-box-val b))
  (test #t (record? b))
  (test #f (record? s))
  (test #t (record-type-opaque? (record-type-descriptor plt-secret)))
  (test #t (record-type-sealed? (record-type-descriptor plt-secret)))
  (test-cond "sealed parent rejected" assertion-violation?
             (make-record-type-descriptor 'bad (record-type-descriptor plt-secret) #f #f #f '#()))
  (test-cond "opaque record-rtd rejected" assertion-violation? (record-rtd s)))

;;; =====================================================================
;;; Section 8: (rnrs exceptions) & (rnrs conditions)
;;; =====================================================================
(define-condition-type &plt-err &error
  make-plt-err plt-err?
  (code plt-err-code))

(let ((c (condition (make-who-condition 'plt)
                    (make-message-condition "msg")
                    (make-irritants-condition '(1 2))
                    (make-plt-err 404))))
  (test #t (condition? c))
  (test #t (error? c))
  (test #t (serious-condition? c))
  (test #t (plt-err? c))
  (test 404 (plt-err-code c))
  (test 4 (length (simple-conditions c))))

(test 121
      (with-exception-handler
        (lambda (e) (+ e 100))
        (lambda () (+ 1 (raise-continuable 20)))))

(test-cond "non-continuable on handler return from raise"
           non-continuable-violation?
           (with-exception-handler
             (lambda (e) 'ignored)
             (lambda () (raise 'boom))))

;; Standard condition types check
(test #t (and (warning? (make-warning))
              (violation? (make-violation))
              (assertion-violation? (make-assertion-violation))
              (implementation-restriction-violation? (make-implementation-restriction-violation))
              (lexical-violation? (make-lexical-violation))
              (syntax-violation? (make-syntax-violation 'f 'sf))
              (undefined-violation? (make-undefined-violation))))

;;; =====================================================================
;;; Section 9: (rnrs io ports), (rnrs io simple), (rnrs files), (rnrs programs)
;;; =====================================================================
(let* ((tc-utf8 (make-transcoder (utf-8-codec) (eol-style lf) (error-handling-mode raise)))
       (tc-lat1 (make-transcoder (latin-1-codec) (eol-style crlf) (error-handling-mode replace)))
       (tc-u16  (make-transcoder (utf-16-codec) (eol-style none) (error-handling-mode ignore)))
       (s-rt (bytevector->string (string->bytevector "a\nb" tc-lat1) tc-lat1)))
  (test "a\r\nb" (utf8->string (string->bytevector "a\nb" tc-lat1)))
  (test "a\nb" s-rt)
  (test "AB" (bytevector->string #vu8(#xfe #xff 0 65 #xdc 0 0 66) tc-u16))
  (test #vu8(65 63 66) (string->bytevector "A\x03bb;B" tc-lat1))
  (test-cond "latin1 raise encoding error" i/o-encoding-error?
             (string->bytevector "A\x03bb;" (make-transcoder (latin-1-codec) (eol-style none) (error-handling-mode raise))))
  (test-cond "utf8 raise decoding error" i/o-decoding-error?
             (bytevector->string #vu8(#xff) tc-utf8)))

;; File I/O, binary/textual ports, transcoded-port, custom ports, io/simple, files
(let ((tmp "_plt_larceny_tmp.dat"))
  (when (file-exists? tmp) (delete-file tmp))
  (call-with-output-file tmp
    (lambda (p)
      (write '(plt r6rs io 99) p)
      (newline p)))
  (test #t (file-exists? tmp))
  (test '(plt r6rs io 99) (call-with-input-file tmp read))
  (delete-file tmp)
  (test #f (file-exists? tmp))
  (test-cond "delete-file missing raises &i/o-file-does-not-exist"
             i/o-file-does-not-exist-error?
             (delete-file tmp)))

(let* ((bp (open-bytevector-input-port (string->utf8 "line1\nline2")))
       (tp (transcoded-port bp (make-transcoder (utf-8-codec) (eol-style lf)))))
  (test '("line1" "line2" #t)
        (list (get-line tp) (get-line tp) (eof-object? (get-char tp))))
  (close-port tp))

(let* ((src #vu8(10 20 30 40))
       (idx 0)
       (cp (make-custom-binary-input-port
             "plt-cbin"
             (lambda (bv start count)
               (if (>= idx (bytevector-length src))
                   0
                   (begin (bytevector-u8-set! bv start (bytevector-u8-ref src idx))
                          (set! idx (+ idx 1))
                          1)))
             (lambda () idx)
             (lambda (np) (set! idx np))
             #f)))
  (test '(10 (20 30) 3) (list (get-u8 cp) (bytevector->u8-list (get-bytevector-n cp 2)) (port-position cp)))
  (set-port-position! cp 1)
  (test '(20 30 40) (bytevector->u8-list (get-bytevector-all cp)))
  (close-port cp))

(test #t (and (pair? (command-line)) (string? (car (command-line)))))

;;; =====================================================================
;;; Section 10: (rnrs arithmetic fixnums / flonums / bitwise)
;;; =====================================================================
(test 63 (fixnum-width))
(test #t (fixnum? (greatest-fixnum)))
(test #t (fixnum? (least-fixnum)))
(test #f (fixnum? (+ (greatest-fixnum) 1)))
(test #f (fixnum? (- (least-fixnum) 1)))
(test-cond "fx+ overflow raises &implementation-restriction"
           implementation-restriction-violation?
           (fx+ (greatest-fixnum) 1))
(test '(1 1) (call-with-values (lambda () (fx+/carry (greatest-fixnum) 2 0))
               (lambda (s c) (list (if (fixnum? s) 1 0) c))))
(test #b10110 (fxrotate-bit-field #b10110 0 5 0))
(test #b111000 (fxreverse-bit-field #b100110 1 5))

(test #t (and (flonum? -0.0) (flzero? -0.0) (not (flpositive? -0.0)) (not (flnegative? -0.0))))
(test #t (flnegative? (fl/ 1.0 -0.0)))
(test #t (flpositive? (fl/ 1.0 (flabs -0.0))))
(test #t (and (no-infinities-violation? (make-no-infinities-violation))
              (no-nans-violation? (make-no-nans-violation))))
(test 1180591620717411303424 (bitwise-arithmetic-shift 1 70))
(test #t (bitwise-bit-set? (bitwise-arithmetic-shift-left 1 100) 100))

;;; =====================================================================
;;; Section 11: (rnrs syntax-case), (rnrs hashtables), (rnrs enums)
;;; =====================================================================
(let ((target 10))
  (define-syntax vtrans
    (make-variable-transformer
      (lambda (stx)
        (syntax-case stx (set!)
          ((set! _ e) #'(set! target (+ e 100)))
          (id (identifier? #'id) #'target)))))
  (let ((before vtrans))
    (set! vtrans 23)
    (test '(10 123 123) (list before vtrans target))))

(let-syntax ((id-eq-test
               (lambda (stx)
                 (syntax-case stx ()
                   ((_ a b)
                    (with-syntax ((ts (car (generate-temporaries '(g)))))
                      #`(list #,(bound-identifier=? #'a #'b)
                              #,(free-identifier=? #'a #'b)
                              #,(identifier? #'a)
                              (let ((ts 42)) ts))))))))
  (test '(#t #t #t 42) (id-eq-test foo foo)))

(let ((ht (make-eq-hashtable))
      (p (cons 1 2)))
  (hashtable-set! ht p 'ok)
  (set-car! p 99)
  (test 'ok (hashtable-ref ht p #f))
  (let ((imm (hashtable-copy ht)))
    (test #f (hashtable-mutable? imm))
    (test-cond "mutate immutable hashtable raises &assertion"
               assertion-violation?
               (hashtable-set! imm 'x 1))))

(define-enumeration color (red green blue) color-set)
(test 'green (color green))
(test '(red blue) (enum-set->list (color-set red blue)))
(let* ((u1 (make-enumeration '(a b c)))
       (u2 (make-enumeration '(b c d)))
       (s1 ((enum-set-constructor u1) '(a b)))
       (s2 ((enum-set-constructor u2) '(b d))))
  (test '(b) (enum-set->list (enum-set-projection s2 s1))))

;;; =====================================================================
;;; Section 12: (rnrs eval), (rnrs mutable-pairs), (rnrs mutable-strings), (rnrs r5rs)
;;; =====================================================================
(test 42 (eval '(let-syntax ((m (syntax-rules () ((m x) (* x 2))))) (m 21))
               (environment '(rnrs (6)))))
(test 55 (eval '(call/cc (lambda (k) (+ 1 (k 55)))) (environment '(rnrs base (6)))))

(let ((p (cons 1 2))
      (s (string-copy "abc")))
  (set-car! p 10)
  (set-cdr! p 20)
  (string-set! s 1 #\Z)
  (test '((10 . 20) "aZc") (list p s))
  (string-fill! s #\!)
  (test "!!!" s))

(test-raises "set-car! rejects immutable literal pair"
             (let ((p '(1 . 2))) (set-car! p 9)))
(test-raises "string-set! rejects immutable literal string"
             (let ((s "abc")) (string-set! s 0 #\Z)))

(test '(0.75 3/4 -3 -1 3 42 -2)
      (list (exact->inexact 3/4)
            (inexact->exact 0.75)
            (quotient -13 4)
            (remainder -13 4)
            (modulo -13 4)
            (force (delay (+ 19 23)))
            (eval '(quotient -9 4) (scheme-report-environment 5))))

;; Complex branch-cut and -0.0 sign preservation (R6RS §11.7.4.3)
(let ((neg-zero? (lambda (x) (and (real? x) (inexact? x) (= x 0.0) (< (/ 1.0 x) 0.0)))))
  (let ((s1 (sqrt -1.0-0.0i))
        (a1 (asin 2.0+0.0i))
        (c1 (acos 2.0+0.0i))
        (t1 (atan -0.0+2.0i)))
    (test-approx "sqrt -1.0-0.0i" 0.0-1.0i s1 1e-12)
    (test-assert "sqrt -1.0-0.0i re sign" (not (neg-zero? (real-part s1))))
    (test-assert "sqrt -1.0-0.0i im sign" (< (imag-part s1) 0.0))
    (test-approx "asin 2.0+0.0i" 1.5707963267948966+1.3169578969248166i a1 1e-12)
    (test-assert "asin 2.0+0.0i im sign" (> (imag-part a1) 0.0))
    (test-approx "acos 2.0+0.0i" 0.0-1.3169578969248166i c1 1e-12)
    (test-assert "acos 2.0+0.0i im sign" (< (imag-part c1) 0.0))
    (test-approx "atan -0.0+2.0i" -1.5707963267948966+0.5493061443340549i t1 1e-12)
    (test-assert "atan -0.0+2.0i re sign" (< (real-part t1) 0.0))))

;; expt NaN / zero edge cases (R6RS §11.7.4.3)
(test-equal "expt 1 +nan.0" 1.0 (expt 1 +nan.0))
(test-equal "expt 1.0 +nan.0" 1.0 (expt 1.0 +nan.0))
(test-assert "expt +nan.0 0 exact 1" (let ((r (expt +nan.0 0))) (and (exact? r) (= r 1))))
(test-assert "expt 0 +nan.0 nan" (nan? (expt 0 +nan.0)))

(if (= *failures* 0)
    (begin
      (display "PASS plt_larceny_r6rs (")
      (display *checks*)
      (display " checks)\n"))
    (begin
      (display "FAIL plt_larceny_r6rs (")
      (display *failures*)
      (display " failures out of ")
      (display *checks*)
      (display " checks)\n")
      (exit 1)))
