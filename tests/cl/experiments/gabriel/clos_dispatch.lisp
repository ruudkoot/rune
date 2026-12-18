;;;; Common Lisp microbenchmark: CLOS generic-function dispatch + :around + slot access

(defclass cshape ()
  ((val :initarg :val :reader cshape-val)))

(defclass c-circle (cshape) ())
(defclass c-rect (cshape) ())
(defclass c-tri (cshape) ())
(defclass c-poly (cshape) ())

(defgeneric c-collide (a b))

(defmethod c-collide :around ((a cshape) (b cshape))
  (+ 1 (call-next-method)))

(defmethod c-collide ((a c-circle) (b c-rect))
  (+ (cshape-val a) (cshape-val b) 2))

(defmethod c-collide ((a c-rect) (b c-circle))
  (+ (cshape-val a) (cshape-val b) 10))

(defmethod c-collide ((a c-tri) (b c-poly))
  (+ (cshape-val a) (cshape-val b) 23))

(defmethod c-collide ((a c-poly) (b c-tri))
  (+ (cshape-val a) (cshape-val b) 32))

(defun run-clos-dispatch (n)
  (let ((c0 (make-instance 'c-circle :val 5))
        (c1 (make-instance 'c-rect :val 7))
        (c2 (make-instance 'c-tri :val 11))
        (c3 (make-instance 'c-poly :val 13))
        (acc 0))
    (dotimes (i n acc)
      (incf acc (c-collide c0 c1))
      (incf acc (case (mod i 4)
                  (0 (c-collide c0 c1))
                  (1 (c-collide c1 c0))
                  (2 (c-collide c2 c3))
                  (t (c-collide c3 c2)))))))

(format t "clos_dispatch=~D~%" (run-clos-dispatch 500))
