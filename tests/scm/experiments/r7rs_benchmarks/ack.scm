;;; Clinger r7rs-benchmarks: ack (Ackermann function)
(import (scheme base) (scheme write))

(define (ack m n)
  (cond ((= m 0) (+ n 1))
        ((= n 0) (ack (- m 1) 1))
        (else (ack (- m 1) (ack m (- n 1))))))

(define (run-n k acc)
  (if (<= k 0)
      acc
      (run-n (- k 1) (+ acc (ack 3 7)))))

(let ((res (run-n 5 0)))
  (display "ack=")
  (display res)
  (newline))
