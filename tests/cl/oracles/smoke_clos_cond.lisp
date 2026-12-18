(defstruct pt x y)
(defstruct (pt3 (:include pt)) z)

(defclass shape ()
  ((name :initarg :name :accessor shape-name)))

(defclass colored ()
  ((color :initarg :color :accessor item-color)))

(defclass badge (shape colored) ())

(defgeneric describe-item (obj))

(defmethod describe-item ((obj shape))
  (format nil "~A" (shape-name obj)))

(defmethod describe-item :around ((obj badge))
  (format nil "[~A:~A]" (item-color obj) (call-next-method)))

(define-condition smoke-cond (error)
  ((val :initarg :val :reader smoke-cond-val)))

(let* ((p (make-pt3 :x 1 :y 2 :z 3))
       (b (make-instance 'badge :name "hex" :color "blue"))
       (handled
         (handler-bind ((smoke-cond
                          (lambda (c)
                            (invoke-restart 'use-val (* 2 (smoke-cond-val c))))))
           (restart-case
               (error 'smoke-cond :val 21)
             (use-val (v)
               :interactive (lambda () (list 0))
               v)))))
  (format t "~D ~D ~D ~A ~D~%"
          (pt-x p) (pt-y p) (pt3-z p)
          (describe-item b)
          handled))
