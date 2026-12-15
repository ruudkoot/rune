;;; Clinger r7rs-benchmarks: sum (tail-recursive exact integer loop)
(import (scheme base) (scheme write))

(define (run n)
  (let loop ((i n) (sum 0))
    (if (< i 0)
        sum
        (loop (- i 1) (+ i sum)))))

(define (run-n k acc)
  (if (<= k 0)
      acc
      (run-n (- k 1) (+ acc (run 10000)))))

(let ((res (run-n 20 0)))
  (display "sum=")
  (display res)
  (newline))
