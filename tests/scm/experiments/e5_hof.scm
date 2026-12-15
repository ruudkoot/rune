;;; E5c: Closure & HOF kernel: deriv x 5000 + cpstak(18,12,6) x 5
(import (scheme base) (scheme cxr) (scheme write))

(define (deriv a)
  (cond ((not (pair? a))
         (if (eq? a 'x) 1 0))
        ((eq? (car a) '+)
         (cons '+ (map deriv (cdr a))))
        ((eq? (car a) '-)
         (cons '- (map deriv (cdr a))))
        ((eq? (car a) '*)
         (list '*
               a
               (cons '+
                     (map (lambda (a) (list '/ (deriv a) a)) (cdr a)))))
        ((eq? (car a) '/)
         (list '-
               (list '/ (deriv (cadr a)) (caddr a))
               (list '/ (cadr a) (list '* (caddr a) (caddr a) (deriv (caddr a))))))
        (else (error "No derivation method available"))))

(define (tree-size e)
  (if (pair? e)
      (+ 1 (tree-size (car e)) (tree-size (cdr e)))
      1))

(define expr '(+ (* 3 x x) (* a x x) (* b x) 5))

(define (run-deriv i acc)
  (if (<= i 0) acc (run-deriv (- i 1) (+ acc (tree-size (deriv expr))))))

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

(define (run-cpstak i acc)
  (if (<= i 0) acc (run-cpstak (- i 1) (+ acc (cpstak 18 12 6)))))

(let ((chk (+ (run-deriv 5000 0) (run-cpstak 5 0))))
  (display "checksum=")
  (display chk)
  (newline))
