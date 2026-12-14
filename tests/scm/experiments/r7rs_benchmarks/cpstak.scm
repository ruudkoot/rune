;;; Clinger r7rs-benchmarks: cpstak (CPS Takeuchi)
(import (scheme base) (scheme write))

(define (cpstak x y z)
  (define (tak x y z k)
    (if (not (< y x))
        (k z)
        (tak (- x 1) y z
             (lambda (v1)
               (tak (- y 1) z x
                    (lambda (v2)
                      (tak (- z 1) x y
                           (lambda (v3)
                             (tak v1 v2 v3 k)))))))))
  (tak x y z (lambda (a) a)))

(define (run-n k acc)
  (if (<= k 0)
      acc
      (run-n (- k 1) (+ acc (cpstak 18 12 6)))))

(let ((res (run-n 5 0)))
  (display "cpstak=")
  (display res)
  (newline))
