;;; Clinger r7rs-benchmarks: primes (Sieve of Eratosthenes)
(import (scheme base) (scheme write))

(define (interval-list m n)
  (if (> m n)
      '()
      (cons m (interval-list (+ m 1) n))))

(define (sieve l)
  (define (remove-multiples n l)
    (if (null? l)
        '()
        (if (= (modulo (car l) n) 0)
            (remove-multiples n (cdr l))
            (cons (car l) (remove-multiples n (cdr l))))))
  (if (null? l)
      '()
      (cons (car l)
            (sieve (remove-multiples (car l) (cdr l))))))

(define (primes<= n)
  (sieve (interval-list 2 n)))

(define (sum-list xs acc)
  (if (null? xs) acc (sum-list (cdr xs) (+ acc (car xs)))))

(define (run-n k acc)
  (if (<= k 0)
      acc
      (run-n (- k 1) (+ acc (sum-list (primes<= 500) 0)))))

(let ((res (run-n 10 0)))
  (display "primes=")
  (display res)
  (newline))
