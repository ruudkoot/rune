;;; Clinger r7rs-benchmarks: nqueens (8-queens all solutions)
(import (scheme base) (scheme write))

(define (nqueens n)
  (define (one-to n)
    (let loop ((i n) (l '()))
      (if (= i 0) l (loop (- i 1) (cons i l)))))
  (define (ok? row dist placed)
    (if (null? placed)
        #t
        (and (not (= (car placed) (+ row dist)))
             (not (= (car placed) (- row dist)))
             (ok? row (+ dist 1) (cdr placed)))))
  (define (my-try x y z)
    (if (null? x)
        (if (null? y)
            1
            0)
        (+ (if (ok? (car x) 1 z)
               (my-try (append (cdr x) y) '() (cons (car x) z))
               0)
           (my-try (cdr x) (cons (car x) y) z))))
  (my-try (one-to n) '() '()))

(define (run-n k acc)
  (if (<= k 0)
      acc
      (run-n (- k 1) (+ acc (nqueens 8)))))

(let ((res (run-n 5 0)))
  (display "nqueens=")
  (display res)
  (newline))
