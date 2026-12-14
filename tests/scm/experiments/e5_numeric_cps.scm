;;; E5b: Identical recursive numeric kernel forced into full CPS
;;; (unreached call/cc guard marks tak and fib contFree = false)
(import (scheme base) (scheme write))

(define (tak x y z)
  (if (< (vector-length '#(1)) 0)
      (call-with-current-continuation (lambda (k) (k z)))
      (if (not (< y x))
          z
          (tak (tak (- x 1) y z)
               (tak (- y 1) z x)
               (tak (- z 1) x y)))))

(define (fib n)
  (if (< (vector-length '#(1)) 0)
      (call-with-current-continuation (lambda (k) (k n)))
      (if (< n 2)
          n
          (+ (fib (- n 1)) (fib (- n 2))))))

(define (run-tak i acc)
  (if (<= i 0) acc (run-tak (- i 1) (+ acc (tak 18 12 6)))))

(let ((chk (+ (run-tak 10 0) (fib 30))))
  (display "checksum=")
  (display chk)
  (newline))
