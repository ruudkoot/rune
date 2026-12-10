(define (fact n acc)
  (if (= n 0)
      acc
      (fact (- n 1) (* n acc))))
(display (list (eq? #f '()) (boolean? '()) (fact 10 1) (expt 2 70)))
(newline)
(call-with-current-continuation
  (lambda (k)
    (dynamic-wind
      (lambda () (display "in "))
      (lambda () (display "body ") (k 'done))
      (lambda () (display "out ")))))
(newline)
