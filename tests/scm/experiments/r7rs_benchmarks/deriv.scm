;;; Clinger r7rs-benchmarks: deriv (symbolic differentiation)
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

(define (run-n k acc)
  (if (<= k 0)
      acc
      (run-n (- k 1) (+ acc (tree-size (deriv expr))))))

(let ((res (run-n 5000 0)))
  (display "deriv=")
  (display res)
  (newline))
