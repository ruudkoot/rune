;;;; E7A Model (DEFSTRUCT, CLOS DEFCLASS / DEFGENERIC / DEFMETHOD, CONDITIONS)

(in-package :e7-model)

(defstruct metric-node
  (label "node")
  (weight 1))

(defclass shape-item ()
  ((base :initarg :base :reader item-base)))

(defclass box-item (shape-item)
  ((side :initarg :side :reader box-side)))

(defclass ring-item (shape-item)
  ((radius :initarg :radius :reader ring-radius)))

(defgeneric item-score (obj))

(defmethod item-score :around ((obj shape-item))
  (+ 1 (call-next-method)))

(defmethod item-score ((obj box-item))
  (+ (item-base obj) (* 2 (box-side obj))))

(defmethod item-score ((obj ring-item))
  (+ (item-base obj) (* 3 (ring-radius obj))))

(defun compute-total (n)
  (let* ((nd (make-metric-node :label "root" :weight 5))
         (b (make-instance 'box-item :base 10 :side 4))
         (r (make-instance 'ring-item :base 7 :radius 6))
         (acc (metric-node-weight nd)))
    (loop for i from 1 to n do
      (incf acc (if (evenp i) (item-score b) (item-score r))))
    acc))
