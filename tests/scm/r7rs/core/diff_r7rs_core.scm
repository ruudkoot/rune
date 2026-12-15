(import (scheme base)
        (scheme case-lambda)
        (scheme char)
        (scheme complex)
        (scheme cxr)
        (scheme inexact))

(define (%fmt-val v)
  (cond
    ((boolean? v) (if v "#t" "#f"))
    ((null? v) "()")
    ((number? v) (number->string v))
    ((symbol? v) (symbol->string v))
    ((char? v)
     (string-append "#\\x" (number->string (char->integer v) 16)))
    ((string? v)
     (string-append "\"" v "\""))
    ((pair? v)
     (let loop ((cur v) (parts '()))
       (cond
         ((null? cur)
          (string-append "(" (apply string-append (reverse parts)) ")"))
         ((pair? cur)
          (let ((sep (if (null? parts) "" " ")))
            (loop (cdr cur) (cons (string-append sep (%fmt-val (car cur))) parts))))
         (else
          (string-append "("
                         (apply string-append (reverse parts))
                         " . "
                         (%fmt-val cur)
                         ")")))))
    ((vector? v)
     (let ((n (vector-length v)))
       (let loop ((i 0) (parts '()))
         (if (= i n)
             (string-append "#(" (apply string-append (reverse parts)) ")")
             (let ((sep (if (= i 0) "" " ")))
               (loop (+ i 1)
                     (cons (string-append sep (%fmt-val (vector-ref v i))) parts)))))))
    ((bytevector? v)
     (let ((n (bytevector-length v)))
       (let loop ((i 0) (parts '()))
         (if (= i n)
             (string-append "#u8(" (apply string-append (reverse parts)) ")")
             (let ((sep (if (= i 0) "" " ")))
               (loop (+ i 1)
                     (cons (string-append sep (number->string (bytevector-u8-ref v i))) parts)))))))
    ((eof-object? v) "#<eof>")
    ((error-object? v)
     (string-append "#<error " (%fmt-val (error-object-message v))
                    " " (%fmt-val (error-object-irritants v)) ">"))
    ((port? v) "#<port>")
    ((procedure? v) "#<proc>")
    (else "#<other>")))

(define (approx a b tol)
  (< (magnitude (- a b)) tol))

(define-record-type <box>
  (make-box x y)
  box?
  (x box-x set-box-x!)
  (y box-y))

(define-record-type <reordered>
  (make-reordered b a)
  reordered?
  (a reordered-a set-reordered-a!)
  (b reordered-b)
  (c reordered-c set-reordered-c!))

(define-syntax my-swap
  (syntax-rules (=>)
    ((my-swap a b)
     (let ((t a)) (set! a b) (set! b t)))))

(define-syntax my-ellipsis
  (syntax-rules ::: ()
    ((my-ellipsis x :::) (list 'e x :::))))

(cond-expand
  ((and r7rs (library (scheme base)) (library (scheme char))) (define %ce-top-res 'ok))
  (else (define %ce-top-res 'fail)))

(define (run-r7rs-core-diff)
  (let ((out (open-output-string)))
    (define (emit label v)
      (write-string label out)
      (write-string ": " out)
      (write-string (%fmt-val v) out)
      (newline out))

    ;; 1. Core syntax & values
    (emit "when-unless"
          (let ((acc '()))
            (when #t (set! acc (cons 'a acc)))
            (when #f (set! acc (cons 'b acc)))
            (unless #f (set! acc (cons 'c acc)))
            (unless #t (set! acc (cons 'd acc)))
            (reverse acc)))
    (emit "values"
          (call-with-values (lambda () (values 1 2 3)) list))
    (emit "let-values"
          (let-values (((a b) (values 10 20))
                       ((c . d) (values 1 2 3 4)))
            (list a b c d)))
    (emit "let*-values"
          (let*-values (((a b) (values 2 3))
                        ((c) (values (+ a b))))
            (list a b c)))
    (emit "define-values"
          (let ()
            (define-values (x y z) (values 7 8 9))
            (define-values (h . t) (values 1 2 3))
            (list x y z h t)))
    (emit "case-lambda"
          (let ((f (case-lambda
                     (() 'zero)
                     ((a) (list 'one a))
                     ((a b . r) (list 'many a b r)))))
            (list (f) (f 10) (f 1 2 3 4))))
    (emit "cond-expand"
          (list %ce-top-res
                (cond-expand
                  ((and r7rs (or ieee-float full-unicode)) 'ok)
                  (else 'fail))))
    (emit "custom-ellipsis" (my-ellipsis 1 2 3))

    ;; 2. Records & disjointness
    (let ((b1 (make-box 10 20))
          (b2 (make-box 10 20))
          (r1 (make-reordered 'bb 'aa)))
      (set-box-x! b1 99)
      (set-reordered-c! r1 'cc)
      (emit "records"
            (list (box? b1) (vector? b1) (procedure? b1)
                  (box-x b1) (box-y b1)
                  (reordered-a r1) (reordered-b r1) (reordered-c r1)
                  (eqv? b1 b2) (equal? b1 b2)
                  (equal? (make-box 1 2) (make-box 1 2))
                  (equal? b1 r1))))

    ;; 3. Parameters & dynamic-wind
    (let ((p (make-parameter 10 (lambda (x) (* x 2))))
          (log '()))
      (emit "param-init" (list (procedure? p) (p)))
      (parameterize ((p 3))
        (emit "param-in" (p)))
      (emit "param-after" (p))
      (let ((k-saved #f)
            (q (make-parameter 'a)))
        (let ((res
               (dynamic-wind
                 (lambda () (set! log (cons 'in log)))
                 (lambda ()
                   (parameterize ((q 'b))
                     (call/cc (lambda (k)
                                (set! k-saved k)
                                (list (q) 1)))))
                 (lambda () (set! log (cons 'out log))))))
          (emit "param-dw" (list res (q) (reverse log))))))

    ;; 4. Exceptions & guard
    (emit "guard-error"
          (guard (ex
                   ((error-object? ex)
                    (list 'err
                          (error-object-message ex)
                          (error-object-irritants ex)
                          (read-error? ex)
                          (file-error? ex)
                          (vector? ex)
                          (equal? ex (guard (e (else e)) (error "boom" 1 2))))))
            (error "boom" 1 2)))
    (emit "raise-continuable"
          (with-exception-handler
           (lambda (ex) (+ ex 100))
           (lambda () (+ 5 (raise-continuable 7)))))

    ;; 5. Lists, cxr, vectors, strings, bytevectors, UTF-8
    (emit "lists"
          (list (make-list 3 'x)
                (list-copy '(1 2 . 3))
                (let ((xs (list 'a 'b 'c))) (list-set! xs 1 'z) xs)
                (member 2 '(1 2 3) =)
                (assoc 2 '((1 . a) (2 . b)) =)))
    (emit "cxr"
          (let ((tree '((((1 2) (3 4)) ((5 6) (7 8))) (((9 10) (11 12)) ((13 14) (15 16))))))
            (list (caaaar tree) (cddddr '(a b c d e)) (cadaar tree) (cadadr tree) (cadddr '(10 20 30 40 50)))))
    (emit "vectors"
          (let ((v1 (vector 1 2 3 4 5))
                (v2 (vector 'a 'b 'c 'd)))
            (vector-copy! v1 1 v1 0 3)
            (vector-fill! v2 'z 1 3)
            (list v1 v2
                  (vector-append #(1 2) #(3) #())
                  (vector-map + #(1 2 3) #(10 20))
                  (vector->string #(#\h #\i #\!))
                  (string->vector "abc" 1 3))))
    (emit "strings"
          (let ((s (string-copy "abcdef")))
            (string-copy! s 2 s 0 3)
            (list s
                  (string-map char-upcase "ab" )
                  (string<? "abc" "abd" "abe")
                  (string<=? "ab" "ab" "ac")
                  (string>? "z" "b" "a")
                  (string>=? "b" "b" "a"))))
    (emit "bytevectors-utf8"
          (let* ((bv1 (bytevector 1 2 3 4))
                 (bv2 (bytevector-copy bv1 1 3))
                 (u (string->utf8 "A\x00e9;\x4e2d;\x1f600;")))
            (bytevector-copy! bv1 1 bv1 0 3)
            (list bv1 bv2
                  (bytevector-append #u8(1) #u8(2 3))
                  (map char->integer (string->list (utf8->string u))))))

    ;; 6. Ports
    (let* ((ip (open-input-string "hello\r\nworld\rline3\nlast"))
           (l1 (read-line ip))
           (c1 (peek-char ip))
           (l2 (read-line ip))
           (l3 (read-line ip))
           (s4 (read-string 2 ip))
           (s5 (read-string 10 ip))
           (s6 (read-string 5 ip))
           (op (open-output-string)))
      (write-string "ab" op)
      (let ((g1 (get-output-string op)))
        (write-char #\c op)
        (newline op)
        (let ((g2 (get-output-string op)))
          (emit "text-ports"
                (list (port? ip) (input-port? ip) (textual-port? ip) (binary-port? ip)
                      (input-port-open? ip) (output-port-open? op)
                      l1 c1 l2 l3 s4 s5 (eof-object? s6)
                      g1 g2
                      (equal? (open-input-string "a") (open-input-string "a"))
                      (equal? (open-output-string) (open-output-string)))))))
    (let* ((bip (open-input-bytevector #u8(10 20 30 40 50)))
           (p0 (peek-u8 bip))
           (u0 (read-u8 bip))
           (bv (read-bytevector 2 bip))
           (dst (make-bytevector 4 0))
           (nread (read-bytevector! dst bip 1 4))
           (eofv (read-u8 bip))
           (bop (open-output-bytevector)))
      (write-u8 65 bop)
      (write-bytevector #u8(66 67 68) bop 1 3)
      (emit "bin-ports"
            (list (binary-port? bip) (port? bip)
                  p0 u0 bv nread dst (eof-object? eofv)
                  (get-output-bytevector bop))))

    ;; 7. Arithmetic & conversions
    (emit "num-ops"
          (list (exact-integer? 5) (exact-integer? 5.0) (exact-integer? 1/2)
                (square -7)
                (call-with-values (lambda () (floor/ 5 2)) list)
                (call-with-values (lambda () (floor/ -5 2)) list)
                (call-with-values (lambda () (truncate/ -5 2)) list)
                (floor-quotient -5 2) (floor-remainder -5 2)
                (truncate-quotient -5 2) (truncate-remainder -5 2)
                (call-with-values (lambda () (exact-integer-sqrt 0)) list)
                (call-with-values (lambda () (exact-integer-sqrt 27)) list)
                (call-with-values (lambda () (exact-integer-sqrt 100000000000000000001)) list)
                (rationalize 3/10 1/10)
                (expt 2 10) (expt 0 0) (expt 0.0 0)))
    (emit "num-strings"
          (list (number->string 255 16)
                (number->string 3/4)
                (string->number "3/4")
                (string->number "#x1f")
                (string->number "#b10110")
                (string->number "#o755")
                (string->number "#e1.5")
                (string->number "#i3/4")
                (string->number "1+2i")
                (string->number "-i")
                (string->number "+inf.0")
                (string->number "-inf.0")
                (nan? (string->number "+nan.0"))
                (string->number "bad")
                (string->number "1/0")))

    ;; 8. (scheme char)
    (emit "char-props"
          (list (char-alphabetic? #\a) (char-alphabetic? #\x03bb) (char-alphabetic? #\5)
                (char-numeric? #\9) (char-numeric? #\x0665) (char-numeric? #\x2160)
                (digit-value #\7) (digit-value #\x0665) (digit-value #\x096b)
                (digit-value #\xff17) (digit-value #\x1d7d2) (digit-value #\x2160)
                (char-whitespace? #\space) (char-whitespace? #\x0085) (char-whitespace? #\a)
                (char-upper-case? #\A) (char-upper-case? #\x2160)
                (char-lower-case? #\a) (char-lower-case? #\x03c2)
                (char-upcase #\a) (char-downcase #\A) (char-foldcase #\x03a3)
                (char-ci=? #\a #\A) (char-ci<? #\a #\B #\c)))
    (emit "string-case"
          (list (string-upcase "fu\x00df;abc")
                (string-downcase "HELLO \x039f;\x03a3;")
                (string-foldcase "Fu\x00df;\x03a3;")
                (string-ci=? "Fu\x00df;" "FUSS")
                (string-ci=? "\x03a3;" "\x03c2;")
                (string-ci<? "a" "B" "c")))

    ;; 9. (scheme complex) & (scheme inexact)
    (emit "complex-inexact"
          (list (real-part 3+4i) (imag-part 3+4i) (= (magnitude 3+4i) 5)
                (approx (angle -1) 3.141592653589793 1e-12)
                (approx (angle 1+i) 0.7853981633974483 1e-12)
                (approx (make-polar 2 0.7853981633974483) (make-rectangular (sqrt 2) (sqrt 2)) 1e-12)
                (finite? 1+2i) (infinite? (make-rectangular +inf.0 2)) (nan? +nan.0)
                (finite? 1e200) (infinite? 1e200)
                (approx (exp 0) 1 0)
                (approx (exp 1) 2.718281828459045 1e-12)
                (approx (log 8 2) 3.0 1e-12)
                (infinite? (log 0.0))
                (approx (sin 0.5) 0.479425538604203 1e-12)
                (approx (cos 0.5) 0.8775825618903728 1e-12)
                (approx (tan 0.5) 0.5463024898437905 1e-12)
                (approx (asin 0.5) 0.5235987755982989 1e-12)
                (approx (acos 0.5) 1.0471975511965979 1e-12)
                (approx (atan 1) 0.7853981633974483 1e-12)
                (approx (atan -0.0 -1.0) -3.141592653589793 1e-12)
                (sqrt 9/16)
                (sqrt -4)))

    (get-output-string out)))

(run-r7rs-core-diff)
