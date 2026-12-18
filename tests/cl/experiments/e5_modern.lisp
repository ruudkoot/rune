;;;; E5c: Minimal Modern Common Lisp program (--extensions=modern) without EVAL
;;;; Exercises PLN (:local-nicknames) + AMOP (class-slots) cleanly without eval.layer.

(defpackage :e5-modern
  (:use :cl)
  (:local-nicknames (:m :rlisp-mop)))

(in-package :e5-modern)

(defclass e5-box ()
  ((val :initarg :val :reader e5-val)))

(let ((b (make-instance 'e5-box :val 41)))
  (princ (+ (e5-val b) (length (m:class-slots (find-class 'e5-box)))))
  (terpri))
