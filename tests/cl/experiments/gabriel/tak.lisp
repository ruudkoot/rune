;;;; Gabriel benchmark: tak (Takeuchi function)

(defun tak (x y z)
  (if (not (< y x))
      z
      (tak (tak (1- x) y z)
           (tak (1- y) z x)
           (tak (1- z) x y))))

(defun run-tak (n)
  (let ((acc 0))
    (dotimes (i n acc)
      (incf acc (tak 18 12 6)))))

(format t "tak=~D~%" (run-tak 20))
