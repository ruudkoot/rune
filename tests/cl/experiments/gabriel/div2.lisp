;;;; Gabriel benchmark: div2 (iterative and recursive list halving)

(defun create-n (n)
  (do ((n n (1- n))
       (a nil (push nil a)))
      ((= n 0) a)))

(defun iterative-div2 (l)
  (do ((l l (cddr l))
       (a nil (push (car l) a)))
      ((null l) a)))

(defun recursive-div2 (l)
  (cond ((null l) nil)
        (t (cons (car l) (recursive-div2 (cddr l))))))

(defun run-div2 (n)
  (let ((l (create-n 200))
        (acc 0))
    (dotimes (i n acc)
      (incf acc (length (iterative-div2 l)))
      (incf acc (length (recursive-div2 l))))))

(format t "div2=~D~%" (run-div2 1000))
