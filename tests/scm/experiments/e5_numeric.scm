;;; E5a: Recursive numeric kernel (cont-free, direct-style eligible)
;;; tak(18,12,6) x 10 + fib(30)
(import (scheme base) (scheme write))

(define (tak x y z)
  (if (not (< y x))
      z
      (tak (tak (- x 1) y z)
           (tak (- y 1) z x)
           (tak (- z 1) x y))))

(define (fib n)
  (if (< n 2)
      n
      (+ (fib (- n 1)) (fib (- n 2)))))

(define (run-tak i acc)
  (if (<= i 0) acc (run-tak (- i 1) (+ acc (tak 18 12 6)))))

(let ((chk (+ (run-tak 10 0) (fib 30))))
  (display "checksum=")
  (display chk)
  (newline))
