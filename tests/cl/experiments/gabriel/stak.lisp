;;;; Gabriel benchmark: stak (special-variable Takeuchi)

(defvar *stak-x*)
(defvar *stak-y*)
(defvar *stak-z*)

(defun stak-aux ()
  (if (not (< *stak-y* *stak-x*))
      *stak-z*
      (let ((*stak-x* (let ((*stak-x* (1- *stak-x*)))
                        (stak-aux)))
            (*stak-y* (let ((*stak-x* (1- *stak-y*))
                            (*stak-y* *stak-z*)
                            (*stak-z* *stak-x*))
                        (stak-aux)))
            (*stak-z* (let ((*stak-x* (1- *stak-z*))
                            (*stak-y* *stak-x*)
                            (*stak-z* *stak-y*))
                        (stak-aux))))
        (stak-aux))))

(defun stak (x y z)
  (let ((*stak-x* x)
        (*stak-y* y)
        (*stak-z* z))
    (stak-aux)))

(defun run-stak (n)
  (let ((acc 0))
    (dotimes (i n acc)
      (incf acc (stak 18 12 6)))))

(format t "stak=~D~%" (run-stak 10))
