(defun fact (n acc)
  (if (zerop n)
      acc
      (fact (1- n) (* n acc))))

(multiple-value-bind (q r) (floor -7 3)
  (format t "~S ~S ~S ~S ~D ~D ~S ~D ~D ~D~%"
          (symbolp nil) (listp nil) (eq nil '())
          (fact 10 1)
          (expt 2 70)
          (+ 1/3 1/6)
          (loop for i from 1 to 5 sum (* i i))
          q r
          char-code-limit))

(catch 'done
  (unwind-protect
      (progn
        (princ "in ")
        (throw 'done (princ "body ")))
    (princ "out")))
(terpri)
