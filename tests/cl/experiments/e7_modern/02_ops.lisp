;;;; E7B Operations & CLOS

(in-package :e7-mod-ops)

(defclass widget ()
  ((val :initarg :val :accessor widget-val)
   (tag :initarg :tag :initform 1 :reader widget-tag)))

(defun make-widget (v)
  (make-instance 'widget :val v))

(defun compute-ops (n)
  (let ((acc 0))
    (loop for i from 1 to n do
      (incf acc (+ (* i i) 3)))
    acc))
