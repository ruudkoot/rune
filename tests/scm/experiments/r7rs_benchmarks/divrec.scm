;;; Clinger r7rs-benchmarks: divrec (recursive div2)
(import (scheme base) (scheme cxr) (scheme write))

(define (create-n n)
  (do ((n n (- n 1))
       (a '() (cons '() a)))
      ((= n 0) a)))

(define ll (create-n 200))

(define (recursive-div2 l)
  (cond ((null? l) '())
        (else (cons (car l) (recursive-div2 (cddr l))))))

(define (run-n k acc)
  (if (<= k 0)
      acc
      (run-n (- k 1) (+ acc (length (recursive-div2 ll))))))

(let ((res (run-n 2000 0)))
  (display "divrec=")
  (display res)
  (newline))
