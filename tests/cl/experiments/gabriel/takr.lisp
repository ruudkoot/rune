;;;; Gabriel benchmark: takr (100-function cyclic call graph Takeuchi)

(macrolet ((def-takr-all ()
             `(progn
                ,@(loop for i from 0 below 100
                        collect (let ((fn (intern (format nil "TAK~D" i)))
                                      (f1 (intern (format nil "TAK~D" (mod (+ i 1) 100))))
                                      (f2 (intern (format nil "TAK~D" (mod (+ i 2) 100))))
                                      (f3 (intern (format nil "TAK~D" (mod (+ i 3) 100))))
                                      (f4 (intern (format nil "TAK~D" (mod (+ i 4) 100)))))
                                  `(defun ,fn (x y z)
                                     (if (not (< y x))
                                         z
                                         (,f4 (,f1 (1- x) y z)
                                              (,f2 (1- y) z x)
                                              (,f3 (1- z) x y)))))))))
  (def-takr-all))

(defun run-takr (n)
  (let ((acc 0))
    (dotimes (i n acc)
      (incf acc (tak0 18 12 6)))))

(format t "takr=~D~%" (run-takr 10))
