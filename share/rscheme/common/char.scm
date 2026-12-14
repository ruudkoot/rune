;;; Shared character procedures for IEEE 1178-1990, R4RS, and R5RS.
;;; Pure Scheme implementation over `char?`, `char->integer`, `integer->char`.

(define (char-alphabetic? ch)
  (if (not (char? ch))
      (error "char-alphabetic?: expected character" ch)
      (let ((c (char->integer ch)))
        (or (and (>= c 65) (<= c 90))
            (and (>= c 97) (<= c 122))))))

(define (char-numeric? ch)
  (if (not (char? ch))
      (error "char-numeric?: expected character" ch)
      (let ((c (char->integer ch)))
        (and (>= c 48) (<= c 57)))))

(define (char-whitespace? ch)
  (if (not (char? ch))
      (error "char-whitespace?: expected character" ch)
      (let ((c (char->integer ch)))
        (or (= c 32) (= c 9) (= c 10) (= c 11) (= c 12) (= c 13)))))

(define (char-upper-case? ch)
  (if (not (char? ch))
      (error "char-upper-case?: expected character" ch)
      (let ((c (char->integer ch)))
        (and (>= c 65) (<= c 90)))))

(define (char-lower-case? ch)
  (if (not (char? ch))
      (error "char-lower-case?: expected character" ch)
      (let ((c (char->integer ch)))
        (and (>= c 97) (<= c 122)))))

(define (char-upcase ch)
  (if (not (char? ch))
      (error "char-upcase: expected character" ch)
      (let ((c (char->integer ch)))
        (if (and (>= c 97) (<= c 122))
            (integer->char (- c 32))
            ch))))

(define (char-downcase ch)
  (if (not (char? ch))
      (error "char-downcase: expected character" ch)
      (let ((c (char->integer ch)))
        (if (and (>= c 65) (<= c 90))
            (integer->char (+ c 32))
            ch))))

(define char-ci=?
  (let ((fold (lambda (ch)
                (if (not (char? ch))
                    (error "char-ci=?: expected character" ch)
                    (char->integer (char-downcase ch))))))
    (lambda (c1 c2 . rest)
      (let loop ((a (fold c1)) (b (fold c2)) (xs rest) (ok #t))
        (let ((ok2 (and ok (= a b))))
          (if (null? xs) ok2 (loop b (fold (car xs)) (cdr xs) ok2)))))))

(define char-ci<?
  (let ((fold (lambda (ch)
                (if (not (char? ch))
                    (error "char-ci<?: expected character" ch)
                    (char->integer (char-downcase ch))))))
    (lambda (c1 c2 . rest)
      (let loop ((a (fold c1)) (b (fold c2)) (xs rest) (ok #t))
        (let ((ok2 (and ok (< a b))))
          (if (null? xs) ok2 (loop b (fold (car xs)) (cdr xs) ok2)))))))

(define char-ci>?
  (let ((fold (lambda (ch)
                (if (not (char? ch))
                    (error "char-ci>?: expected character" ch)
                    (char->integer (char-downcase ch))))))
    (lambda (c1 c2 . rest)
      (let loop ((a (fold c1)) (b (fold c2)) (xs rest) (ok #t))
        (let ((ok2 (and ok (> a b))))
          (if (null? xs) ok2 (loop b (fold (car xs)) (cdr xs) ok2)))))))

(define char-ci<=?
  (let ((fold (lambda (ch)
                (if (not (char? ch))
                    (error "char-ci<=?: expected character" ch)
                    (char->integer (char-downcase ch))))))
    (lambda (c1 c2 . rest)
      (let loop ((a (fold c1)) (b (fold c2)) (xs rest) (ok #t))
        (let ((ok2 (and ok (<= a b))))
          (if (null? xs) ok2 (loop b (fold (car xs)) (cdr xs) ok2)))))))

(define char-ci>=?
  (let ((fold (lambda (ch)
                (if (not (char? ch))
                    (error "char-ci>=?: expected character" ch)
                    (char->integer (char-downcase ch))))))
    (lambda (c1 c2 . rest)
      (let loop ((a (fold c1)) (b (fold c2)) (xs rest) (ok #t))
        (let ((ok2 (and ok (>= a b))))
          (if (null? xs) ok2 (loop b (fold (car xs)) (cdr xs) ok2)))))))
