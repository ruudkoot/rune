;;; Clinger r7rs-benchmarks: tak (Takeuchi)
(import (scheme base) (scheme write))

(define (tak x y z)
  (if (not (< y x))
      z
      (tak (tak (- x 1) y z)
           (tak (- y 1) z x)
           (tak (- z 1) x y))))

(define (run-n k acc)
  (if (<= k 0)
      acc
      (run-n (- k 1) (+ acc (tak 18 12 6)))))

(let ((res (run-n 10 0)))
  (display "tak=")
  (display res)
  (newline))
