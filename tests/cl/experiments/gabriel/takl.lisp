;;;; Gabriel benchmark: takl (list-length comparison Takeuchi)

(defun listn (n)
  (if (zerop n)
      nil
      (cons n (listn (1- n)))))

(defun shorterp (x y)
  (and y
       (or (null x)
           (shorterp (cdr x) (cdr y)))))

(defun mas (x y z)
  (if (not (shorterp y x))
      z
      (mas (mas (cdr x) y z)
           (mas (cdr y) z x)
           (mas (cdr z) x y))))

(defun run-takl (n)
  (let ((l18 (listn 18))
        (l12 (listn 12))
        (l6 (listn 6))
        (acc 0))
    (dotimes (i n acc)
      (incf acc (length (mas l18 l12 l6))))))

(format t "takl=~D~%" (run-takl 5))
