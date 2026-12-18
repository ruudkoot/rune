;;;; Gabriel benchmark: ctak (CATCH/THROW Takeuchi)

(defun ctak-aux (x y z)
  (if (not (< y x))
      (throw 'ctak z)
      (ctak-aux
       (catch 'ctak (ctak-aux (1- x) y z))
       (catch 'ctak (ctak-aux (1- y) z x))
       (catch 'ctak (ctak-aux (1- z) x y)))))

(defun ctak (x y z)
  (catch 'ctak (ctak-aux x y z)))

(defun run-ctak (n)
  (let ((acc 0))
    (dotimes (i n acc)
      (incf acc (ctak 18 12 6)))))

(format t "ctak=~D~%" (run-ctak 5))
