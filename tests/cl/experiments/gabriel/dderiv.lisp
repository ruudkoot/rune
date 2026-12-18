;;;; Gabriel benchmark: dderiv (table-driven symbolic differentiation via symbol plists)

(defun dderiv-aux (a)
  (list '/ (dderiv a) a))

(defun dderiv-plus (a)
  (cons '+ (mapcar #'dderiv a)))

(defun dderiv-minus (a)
  (cons '- (mapcar #'dderiv a)))

(defun dderiv-times (a)
  (list '* (cons '* a) (cons '+ (mapcar #'dderiv-aux a))))

(defun dderiv-div (a)
  (list '-
        (list '/ (dderiv (car a)) (cadr a))
        (list '/ (car a) (list '* (cadr a) (cadr a) (dderiv (cadr a))))))

(setf (get '+ 'dderiv) #'dderiv-plus)
(setf (get '- 'dderiv) #'dderiv-minus)
(setf (get '* 'dderiv) #'dderiv-times)
(setf (get '/ 'dderiv) #'dderiv-div)

(defun dderiv (a)
  (cond ((atom a) (if (eq a 'x) 1 0))
        (t (let ((fn (get (car a) 'dderiv)))
             (if fn (funcall fn (cdr a)) 'error)))))

(defun expr-size (e)
  (if (atom e) 1 (reduce #'+ (cdr e) :key #'expr-size :initial-value 1)))

(defun run-dderiv (n)
  (let ((expr '(+ (* 3 x x) (* a x x) (* b x) 5))
        (acc 0))
    (dotimes (i n acc)
      (incf acc (expr-size (dderiv expr))))))

(format t "dderiv=~D~%" (run-dderiv 2000))
