;;; E5e: First-class call/cc & dynamic-wind kernel: ctak(18,12,6) x 5 + bounded yin-yang
(import (scheme base) (scheme write))

(define (ctak x y z)
  (call-with-current-continuation
   (lambda (k) (ctak-aux k x y z))))

(define (ctak-aux k x y z)
  (if (not (< y x))
      (k z)
      (call-with-current-continuation
       (lambda (k)
         (ctak-aux
          k
          (call-with-current-continuation
           (lambda (k) (ctak-aux k (- x 1) y z)))
          (call-with-current-continuation
           (lambda (k) (ctak-aux k (- y 1) z x)))
          (call-with-current-continuation
           (lambda (k) (ctak-aux k (- z 1) x y))))))))

(define (run-ctak i acc)
  (if (<= i 0) acc (run-ctak (- i 1) (+ acc (ctak 18 12 6)))))

;; Bounded yin-yang multi-shot call/cc + dynamic-wind stress (stops after limit steps)
(define (yin-yang limit)
  (let ((steps 0)
        (winds 0)
        (acc 0))
    (call-with-current-continuation
     (lambda (exit)
       (let* ((yin
               ((lambda (cc)
                  (set! acc (+ acc 1))
                  cc)
                (call-with-current-continuation (lambda (c) c))))
              (yang
               (dynamic-wind
                 (lambda () (set! winds (+ winds 1)))
                 (lambda ()
                   ((lambda (cc)
                      (set! acc (+ acc 10))
                      cc)
                    (call-with-current-continuation (lambda (c) c))))
                 (lambda () (set! winds (+ winds 100))))))
         (set! steps (+ steps 1))
         (if (>= steps limit)
             (exit (+ acc winds))
             (yin yang)))))))

(let ((chk (+ (run-ctak 5 0) (yin-yang 200))))
  (display "checksum=")
  (display chk)
  (newline))
