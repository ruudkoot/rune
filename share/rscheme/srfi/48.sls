#!r6rs
(library (srfi 48)
  (export format)
  (import (rnrs base (6))
          (rnrs control (6))
          (rnrs io ports (6))
          (rnrs io simple (6))
          (only (rnrs r5rs (6)) quotient remainder))

  (define (%srfi-error msg . args)
    (apply assertion-violation 'srfi-48 msg args))
  (define %exact exact)
  (define %inexact inexact)
  (define %quotient quotient)
  (define %remainder remainder)
  (define %write-shared write)
  (define (%with-output-string proc)
    (call-with-values open-string-output-port
      (lambda (p extract)
        (proc p)
        (extract))))

;;; SRFI-48: Intermediate Format Strings
;;; Expects: %srfi-error, %exact, %inexact, %with-output-string,
;;;          %write-shared, %quotient, %remainder,
;;;          output-port?, current-output-port, display, write, write-char.

(define %srfi48-help-string
  (string-append
    "(format [<port>] <format-string> [<arg>...])\n"
    "  ~a / ~A   any (display)\n"
    "  ~s / ~S   slashified (write)\n"
    "  ~w / ~W   write-shared\n"
    "  ~d / ~D   decimal\n"
    "  ~x / ~X   hexadecimal\n"
    "  ~o / ~O   octal\n"
    "  ~b / ~B   binary\n"
    "  ~c / ~C   character\n"
    "  ~f / ~F   fixed float (~[w[,d]]f)\n"
    "  ~e / ~E   exponential float (~[w[,d]]e)\n"
    "  ~y / ~Y   pretty print\n"
    "  ~? / ~K   indirection (fmt-str arg-list)\n"
    "  ~%        newline\n"
    "  ~&        fresh-line\n"
    "  ~_        space (~N_ for N spaces)\n"
    "  ~t / ~T   tab\n"
    "  ~~        tilde\n"
    "  ~\\n       ignore newline and leading whitespace\n"
    "  ~h / ~H   this help text\n"))

(define (%pad-left s width pad-ch)
  (let ((n (string-length s)))
    (if (>= n width)
        s
        (string-append (make-string (- width n) pad-ch) s))))

(define (%pad-right s width pad-ch)
  (let ((n (string-length s)))
    (if (>= n width)
        s
        (string-append s (make-string (- width n) pad-ch)))))

(define (%fmt-radix n radix)
  (cond
    ((and (integer? n) (exact? n))
     (number->string n radix))
    ((and (real? n) (= radix 10))
     (number->string n))
    (else
     (%with-output-string (lambda (p) (display n p))))))

(define (%fmt-fixed val w d)
  (unless (real? val)
    (%srfi-error "expected real number for ~f" 'format val))
  (let ((s
         (cond
           ((or (not (finite? val)) (nan? val))
            (number->string val))
           ((not d)
            (number->string (%inexact val)))
           (else
            (when (< d 0)
              (%srfi-error "negative precision in ~f" 'format d))
            (let* ((neg? (or (< val 0) (and (= val 0) (equal? (number->string (%inexact val)) "-0.0"))))
                   (ax (abs (%exact val)))
                   (pow10 (expt 10 d))
                   (scaled (%exact (round (* ax pow10))))
                   (ip (%quotient scaled pow10))
                   (fp (%remainder scaled pow10))
                   (sign (if neg? "-" ""))
                   (istr (number->string ip)))
              (if (= d 0)
                  (string-append sign istr)
                  (let ((fstr (%pad-left (number->string fp) d #\0)))
                    (string-append sign istr "." fstr))))))))
    (if w (%pad-left s w #\space) s)))

(define (%fmt-exp val w d)
  (unless (real? val)
    (%srfi-error "expected real number for ~e" 'format val))
  (let ((s
         (cond
           ((or (not (finite? val)) (nan? val))
            (number->string val))
           (else
            (let ((prec (or d 6)))
              (when (< prec 0)
                (%srfi-error "negative precision in ~e" 'format prec))
              (let* ((neg? (or (< val 0) (and (= val 0) (equal? (number->string (%inexact val)) "-0.0"))))
                     (sign (if neg? "-" ""))
                     (ax (abs (%exact val))))
                (if (= ax 0)
                    (string-append sign "0" (if (> prec 0) (string-append "." (make-string prec #\0)) "") "e+0")
                    (let* ((e0 (%exact (floor (/ (log (%inexact ax)) (log 10)))))
                           (e1 (let adj ((e e0))
                                 (let ((p (expt 10 e)))
                                   (cond
                                     ((< ax p) (adj (- e 1)))
                                     ((>= ax (* p 10)) (adj (+ e 1)))
                                     (else e)))))
                           (pow-prec (expt 10 prec))
                           (scaled0 (%exact (round (/ (* ax pow-prec) (expt 10 e1)))))
                           (limit (* 10 pow-prec))
                           (e (if (>= scaled0 limit) (+ e1 1) e1))
                           (scaled (if (>= scaled0 limit) (%quotient scaled0 10) scaled0))
                           (lead (%quotient scaled pow-prec))
                           (frac (%remainder scaled pow-prec))
                           (esign (if (>= e 0) "+" "-"))
                           (estr (number->string (abs e))))
                      (string-append
                        sign
                        (number->string lead)
                        (if (> prec 0)
                            (string-append "." (%pad-left (number->string frac) prec #\0))
                            "")
                        "e"
                        esign
                        estr)))))))))
    (if w (%pad-left s w #\space) s)))

;; Parse optional [w[,d]] after `~` starting at idx.
;; Returns (values next-idx w-or-#f d-or-#f remaining-args).
(define (%parse-params fmt idx len args)
  (define (read-int i)
    (let loop ((j i) (has? #f) (val 0))
      (if (and (< j len) (char<=? #\0 (string-ref fmt j)) (char<=? (string-ref fmt j) #\9))
          (loop (+ j 1) #t (+ (* val 10) (- (char->integer (string-ref fmt j)) 48)))
          (values j (if has? val #f)))))
  (define (read-one i rest)
    (cond
      ((>= i len) (values i #f rest))
      ((char=? (string-ref fmt i) #\*)
       (when (null? rest)
         (%srfi-error "too few arguments for * parameter in format" 'format fmt))
       (let ((v (car rest)))
         (unless (and (integer? v) (exact? v))
           (%srfi-error "expected exact integer for * parameter" 'format v))
         (values (+ i 1) v (cdr rest))))
      (else
       (call-with-values
         (lambda () (read-int i))
         (lambda (ni v) (values ni v rest))))))
  (call-with-values
    (lambda () (read-one idx args))
    (lambda (i1 w rest1)
      (if (and (< i1 len) (char=? (string-ref fmt i1) #\,))
          (call-with-values
            (lambda () (read-one (+ i1 1) rest1))
            (lambda (i2 d rest2)
              (values i2 w d rest2)))
          (values i1 w #f rest1)))))

;; Emit string and track whether last char was newline
(define (%emit-str port s at-bol?)
  (let ((n (string-length s)))
    (if (= n 0)
        at-bol?
        (begin
          (display s port)
          (char=? (string-ref s (- n 1)) #\newline)))))

(define (%format48-to port fmt args at-bol?)
  (unless (string? fmt)
    (%srfi-error "expected format string" 'format fmt))
  (let ((len (string-length fmt)))
    (let loop ((i 0) (rest args) (bol? at-bol?))
      (cond
        ((= i len)
         (unless (null? rest)
           (%srfi-error "too many arguments for format string" 'format rest))
         bol?)
        ((char=? (string-ref fmt i) #\~)
         (if (>= (+ i 1) len)
             (%srfi-error "incomplete ~ escape at end of format string" 'format fmt)
             (call-with-values
               (lambda () (%parse-params fmt (+ i 1) len rest))
               (lambda (si w d rest1)
                 (when (>= si len)
                   (%srfi-error "incomplete ~ directive in format string" 'format fmt))
                 (let ((spec (string-ref fmt si))
                       (ni (+ si 1)))
                   (case spec
                     ((#\a #\A)
                      (when (null? rest1) (%srfi-error "too few arguments for ~a" 'format fmt))
                      (let* ((s (%with-output-string (lambda (p) (display (car rest1) p))))
                             (out (if w (%pad-right s w #\space) s)))
                        (loop ni (cdr rest1) (%emit-str port out bol?))))
                     ((#\s #\S)
                      (when (null? rest1) (%srfi-error "too few arguments for ~s" 'format fmt))
                      (let* ((s (%with-output-string (lambda (p) (write (car rest1) p))))
                             (out (if w (%pad-right s w #\space) s)))
                        (loop ni (cdr rest1) (%emit-str port out bol?))))
                     ((#\w #\W)
                      (when (null? rest1) (%srfi-error "too few arguments for ~w" 'format fmt))
                      (let* ((s (%with-output-string (lambda (p) (%write-shared (car rest1) p))))
                             (out (if w (%pad-right s w #\space) s)))
                        (loop ni (cdr rest1) (%emit-str port out bol?))))
                     ((#\y #\Y)
                      (when (null? rest1) (%srfi-error "too few arguments for ~y" 'format fmt))
                      (let ((s (%with-output-string (lambda (p) (write (car rest1) p) (newline p)))))
                        (loop ni (cdr rest1) (%emit-str port s bol?))))
                     ((#\d #\D)
                      (when (null? rest1) (%srfi-error "too few arguments for ~d" 'format fmt))
                      (let* ((s (%fmt-radix (car rest1) 10))
                             (out (if w (%pad-left s w #\space) s)))
                        (loop ni (cdr rest1) (%emit-str port out bol?))))
                     ((#\x #\X)
                      (when (null? rest1) (%srfi-error "too few arguments for ~x" 'format fmt))
                      (let* ((s (%fmt-radix (car rest1) 16))
                             (out (if w (%pad-left s w #\space) s)))
                        (loop ni (cdr rest1) (%emit-str port out bol?))))
                     ((#\o #\O)
                      (when (null? rest1) (%srfi-error "too few arguments for ~o" 'format fmt))
                      (let* ((s (%fmt-radix (car rest1) 8))
                             (out (if w (%pad-left s w #\space) s)))
                        (loop ni (cdr rest1) (%emit-str port out bol?))))
                     ((#\b #\B)
                      (when (null? rest1) (%srfi-error "too few arguments for ~b" 'format fmt))
                      (let* ((s (%fmt-radix (car rest1) 2))
                             (out (if w (%pad-left s w #\space) s)))
                        (loop ni (cdr rest1) (%emit-str port out bol?))))
                     ((#\c #\C)
                      (when (null? rest1) (%srfi-error "too few arguments for ~c" 'format fmt))
                      (let ((c (car rest1)))
                        (unless (char? c) (%srfi-error "expected char for ~c" 'format c))
                        (write-char c port)
                        (loop ni (cdr rest1) (char=? c #\newline))))
                     ((#\f #\F)
                      (when (null? rest1) (%srfi-error "too few arguments for ~f" 'format fmt))
                      (let ((out (%fmt-fixed (car rest1) w d)))
                        (loop ni (cdr rest1) (%emit-str port out bol?))))
                     ((#\e #\E)
                      (when (null? rest1) (%srfi-error "too few arguments for ~e" 'format fmt))
                      (let ((out (%fmt-exp (car rest1) w d)))
                        (loop ni (cdr rest1) (%emit-str port out bol?))))
                     ((#\? #\k #\K)
                      (when (or (null? rest1) (null? (cdr rest1)))
                        (%srfi-error "too few arguments for ~?/ ~k" 'format fmt))
                      (let ((sub-fmt (car rest1))
                            (sub-args (cadr rest1)))
                        (unless (string? sub-fmt)
                          (%srfi-error "expected format string for ~?" 'format sub-fmt))
                        (unless (list? sub-args)
                          (%srfi-error "expected argument list for ~?" 'format sub-args))
                        (let ((new-bol (%format48-to port sub-fmt sub-args bol?)))
                          (loop ni (cddr rest1) new-bol))))
                     ((#\%)
                      (let ((cnt (or w 1)))
                        (let nloop ((k 0))
                          (when (< k cnt)
                            (newline port)
                            (nloop (+ k 1))))
                        (loop ni rest1 (or (> cnt 0) bol?))))
                     ((#\&)
                      (let ((cnt (or w 1)))
                        (when (> cnt 0)
                          (unless bol? (newline port))
                          (let nloop ((k 1))
                            (when (< k cnt)
                              (newline port)
                              (nloop (+ k 1)))))
                        (loop ni rest1 (or (> cnt 0) bol?))))
                     ((#\_)
                      (let ((cnt (or w 1)))
                        (when (> cnt 0)
                          (display (make-string cnt #\space) port))
                        (loop ni rest1 (if (> cnt 0) #f bol?))))
                     ((#\t #\T)
                      (let ((cnt (or w 1)))
                        (when (> cnt 0)
                          (display (make-string cnt #\tab) port))
                        (loop ni rest1 (if (> cnt 0) #f bol?))))
                     ((#\~)
                      (let ((cnt (or w 1)))
                        (when (> cnt 0)
                          (display (make-string cnt #\~) port))
                        (loop ni rest1 (if (> cnt 0) #f bol?))))
                     ((#\h #\H)
                      (loop ni rest1 (%emit-str port %srfi48-help-string bol?)))
                     ((#\newline)
                      (let skip ((k ni))
                        (if (and (< k len)
                                 (let ((c (string-ref fmt k)))
                                   (or (char=? c #\space) (char=? c #\tab))))
                            (skip (+ k 1))
                            (loop k rest1 bol?))))
                     (else
                      (%srfi-error "unrecognized format directive" 'format spec))))))))
        (else
         (let ((c (string-ref fmt i)))
           (write-char c port)
           (loop (+ i 1) rest (char=? c #\newline))))))))

(define (format first . rest)
  (cond
    ((string? first)
     (%with-output-string
       (lambda (p) (%format48-to p first rest #t))))
    ((eq? first #f)
     (when (null? rest)
       (%srfi-error "missing format string" 'format))
     (%with-output-string
       (lambda (p) (%format48-to p (car rest) (cdr rest) #t))))
    ((eq? first #t)
     (when (null? rest)
       (%srfi-error "missing format string" 'format))
     (%format48-to (current-output-port) (car rest) (cdr rest) #t)
     (if #f #f))
    ((output-port? first)
     (when (null? rest)
       (%srfi-error "missing format string" 'format))
     (%format48-to first (car rest) (cdr rest) #t)
     (if #f #f))
    (else
     (%srfi-error "invalid first argument to format" 'format first))))
)
