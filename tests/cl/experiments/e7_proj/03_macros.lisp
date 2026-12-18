;;;; E7A Macros (cross-unit macro serialization in ClIface)

(in-package :e7-macros)

(defparameter *scale-factor* 3)

(defmacro with-scaled ((&rest xs) &body body)
  `(let ((tmp (+ ,@xs)))
     (* *scale-factor* (+ tmp (progn ,@body)))))

(defmacro sum-polys (a b c x0 x1)
  `(+ (poly-eval ,a ,b ,c ,x0)
      (poly-eval ,a ,b ,c ,x1)))
