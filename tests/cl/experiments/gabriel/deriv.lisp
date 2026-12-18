;;;; Gabriel benchmark: deriv (symbolic differentiation)

(defun deriv-aux (a)
  (list '/ (deriv a) a))

(defun deriv (a)
  (cond ((atom a) (if (eq a 'x) 1 0))
        ((eq (car a) '+)
         (cons '+ (mapcar #'deriv (cdr a))))
        ((eq (car a) '-)
         (cons '- (mapcar #'deriv (cdr a))))
        ((eq (car a) '*)
         (list '* a (cons '+ (mapcar #'deriv-aux (cdr a)))))
        ((eq (car a) '/)
         (list '-
               (list '/ (deriv (cadr a)) (caddr a))
               (list '/ (cadr a) (list '* (caddr a) (caddr a) (deriv (caddr a))))))
        (t 'error)))

(defun expr-size (e)
  (if (atom e) 1 (reduce #'+ (cdr e) :key #'expr-size :initial-value 1)))

(defun run-deriv (n)
  (let ((expr '(+ (* 3 x x) (* a x x) (* b x) 5))
        (acc 0))
    (dotimes (i n acc)
      (incf acc (expr-size (deriv expr))))))

(format t "deriv=~D~%" (run-deriv 2000))
