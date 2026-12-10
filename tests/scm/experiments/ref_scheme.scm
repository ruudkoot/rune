#!r6rs
(import (rnrs))

(define (tak x y z)
  (if (< y x)
      (tak (tak (- x 1) y z)
           (tak (- y 1) z x)
           (tak (- z 1) x y))
      z))

(define (fib n)
  (if (< n 2) n (+ (fib (- n 1)) (fib (- n 2)))))

(define (nrev xs)
  (if (null? xs)
      '()
      (append (nrev (cdr xs)) (list (car xs)))))

(define (mk-list k n)
  (if (> k n) '() (cons k (mk-list (+ k 1) n))))

(define (list-check l pos acc)
  (if (null? l) acc (list-check (cdr l) (+ pos 1) (+ acc (* pos (car l))))))

(define (cpstak x y z)
  (define (tak-k x y z k)
    (if (not (< y x))
        (k z)
        (tak-k (- x 1) y z
               (lambda (v1)
                 (tak-k (- y 1) z x
                        (lambda (v2)
                          (tak-k (- z 1) x y
                                 (lambda (v3)
                                   (tak-k v1 v2 v3 k)))))))))
  (tak-k x y z (lambda (a) a)))

(define (ctak x y z)
  (define (ctak-aux k x y z)
    (if (not (< y x))
        (k z)
        (call-with-current-continuation
          (lambda (k)
            (ctak-aux k
                      (call-with-current-continuation
                        (lambda (k) (ctak-aux k (- x 1) y z)))
                      (call-with-current-continuation
                        (lambda (k) (ctak-aux k (- y 1) z x)))
                      (call-with-current-continuation
                        (lambda (k) (ctak-aux k (- z 1) x y))))))))
  (call-with-current-continuation
    (lambda (k) (ctak-aux k x y z))))

(define l30 (mk-list 1 30))

(define (run-tak i acc) (if (<= i 0) acc (run-tak (- i 1) (+ acc (tak 18 12 6)))))
(define (run-nrev i acc) (if (<= i 0) acc (run-nrev (- i 1) (+ acc (list-check (nrev l30) 1 0)))))
(define (run-cpstak i acc) (if (<= i 0) acc (run-cpstak (- i 1) (+ acc (cpstak 18 12 6)))))
(define (run-ctak i acc) (if (<= i 0) acc (run-ctak (- i 1) (+ acc (ctak 18 12 6)))))

(let* ((c1 (run-tak 10 0))
       (c2 (fib 30))
       (c3 (run-nrev 1000 0))
       (c4 (run-cpstak 5 0))
       (c5 (run-ctak 5 0))
       (chk (+ c1 c2 c3 c4 c5)))
  (display "checksum=")
  (display chk)
  (newline))
