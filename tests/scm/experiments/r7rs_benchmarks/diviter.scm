;;; Clinger r7rs-benchmarks: diviter (iterative div2)
(import (scheme base) (scheme cxr) (scheme write))

(define (create-n n)
  (do ((n n (- n 1))
       (a '() (cons '() a)))
      ((= n 0) a)))

(define ll (create-n 200))

(define (iterative-div2 l)
  (do ((l l (cddr l))
       (a '() (cons (car l) a)))
      ((null? l) a)))

(define (run-n k acc)
  (if (<= k 0)
      acc
      (run-n (- k 1) (+ acc (length (iterative-div2 ll))))))

(let ((res (run-n 2000 0)))
  (display "diviter=")
  (display res)
  (newline))
