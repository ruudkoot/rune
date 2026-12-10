;;; Clinger r7rs-benchmarks: sumfp (tail-recursive flonum loop)
(import (scheme base) (scheme write))

(define (run n)
  (let loop ((i n) (sum 0.0))
    (if (< i 0.0)
        sum
        (loop (- i 1.0) (+ i sum)))))

(define (run-n k acc)
  (if (<= k 0)
      acc
      (run-n (- k 1) (+ acc (exact (round (run 10000.0)))))))

(let ((res (run-n 20 0)))
  (display "sumfp=")
  (display res)
  (newline))
