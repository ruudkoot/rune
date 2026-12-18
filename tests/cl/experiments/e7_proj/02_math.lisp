;;;; E7A Math utilities (LOOP, LABELS, FLOOR multiple-value-bind)

(in-package :e7-math)

(defun poly-eval (a b c x)
  (+ (* a x x) (* b x) c))

(defun sum-divmod (n d)
  (let ((acc 0))
    (loop for i from 1 to n do
      (multiple-value-bind (q r) (floor (+ i 7) d)
        (incf acc (+ (* q 3) r))))
    acc))

(defun factorial-acc (n)
  (labels ((go-fact (k acc)
             (if (<= k 1)
                 acc
                 (go-fact (1- k) (* acc k)))))
    (go-fact n 1)))
