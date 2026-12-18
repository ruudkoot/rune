;;;; Gabriel benchmark: frpoly (polynomial exponentiation (r + x + y + z)^n)

(defvar *frpoly-var-order* '(x y z))

(defun pvar< (v1 v2)
  (< (or (position v1 *frpoly-var-order* :test #'eq) 99)
     (or (position v2 *frpoly-var-order* :test #'eq) 99)))

(defun pzero? (p) (and (numberp p) (zerop p)))

(defun make-poly (var terms)
  (if (null terms)
      0
      (if (and (null (cdr terms)) (eql (caar terms) 0))
          (cdar terms)
          (cons var terms))))

(defun pplus (p1 p2)
  (cond ((pzero? p1) p2)
        ((pzero? p2) p1)
        ((numberp p1)
         (if (numberp p2)
             (+ p1 p2)
             (make-poly (car p2) (pplus-const p1 (cdr p2)))))
        ((numberp p2)
         (make-poly (car p1) (pplus-const p2 (cdr p1))))
        ((eq (car p1) (car p2))
         (make-poly (car p1) (pplus-terms (cdr p1) (cdr p2))))
        ((pvar< (car p1) (car p2))
         (make-poly (car p1) (pplus-const p2 (cdr p1))))
        (t
         (make-poly (car p2) (pplus-const p1 (cdr p2))))))

(defun pplus-const (c terms)
  (cond ((null terms) (if (pzero? c) nil (list (cons 0 c))))
        ((eql (caar terms) 0)
         (let ((s (pplus c (cdar terms))))
           (if (pzero? s) (cdr terms) (cons (cons 0 s) (cdr terms)))))
        (t
         (let ((rest (pplus-const c (cdr terms))))
           (cons (car terms) rest)))))

(defun pplus-terms (t1 t2)
  (cond ((null t1) t2)
        ((null t2) t1)
        ((> (caar t1) (caar t2))
         (cons (car t1) (pplus-terms (cdr t1) t2)))
        ((< (caar t1) (caar t2))
         (cons (car t2) (pplus-terms t1 (cdr t2))))
        (t
         (let ((s (pplus (cdar t1) (cdar t2))))
           (if (pzero? s)
               (pplus-terms (cdr t1) (cdr t2))
               (cons (cons (caar t1) s) (pplus-terms (cdr t1) (cdr t2))))))))

(defun ptimes (p1 p2)
  (cond ((or (pzero? p1) (pzero? p2)) 0)
        ((numberp p1)
         (if (numberp p2)
             (* p1 p2)
             (make-poly (car p2) (ptimes-const p1 (cdr p2)))))
        ((numberp p2)
         (make-poly (car p1) (ptimes-const p2 (cdr p1))))
        ((eq (car p1) (car p2))
         (make-poly (car p1) (ptimes-terms (cdr p1) (cdr p2))))
        ((pvar< (car p1) (car p2))
         (make-poly (car p1) (ptimes-const p2 (cdr p1))))
        (t
         (make-poly (car p2) (ptimes-const p1 (cdr p2))))))

(defun ptimes-const (c terms)
  (let ((acc nil))
    (dolist (tm terms (nreverse acc))
      (let ((p (ptimes c (cdr tm))))
        (unless (pzero? p)
          (push (cons (car tm) p) acc))))))

(defun ptimes-term (e c terms)
  (let ((acc nil))
    (dolist (tm terms (nreverse acc))
      (let ((p (ptimes c (cdr tm))))
        (unless (pzero? p)
          (push (cons (+ e (car tm)) p) acc))))))

(defun ptimes-terms (t1 t2)
  (let ((acc nil))
    (dolist (tm t1 acc)
      (setf acc (pplus-terms acc (ptimes-term (car tm) (cdr tm) t2))))))

(defun pexpt (p n)
  (cond ((= n 0) 1)
        ((= n 1) p)
        ((evenp n)
         (let ((half (pexpt p (truncate n 2))))
           (ptimes half half)))
        (t
         (ptimes p (pexpt p (1- n))))))

(defun pcount-terms (p)
  (if (numberp p)
      1
      (reduce #'+ (cdr p) :key (lambda (tm) (pcount-terms (cdr tm))) :initial-value 0)))

(defun run-frpoly (n)
  (let* ((px '(x (1 . 1)))
         (py '(y (1 . 1)))
         (pz '(z (1 . 1)))
         (r (pplus 1 (pplus px (pplus py pz))))
         (p (pexpt r n)))
    (pcount-terms p)))

(format t "frpoly=~D~%" (run-frpoly 10))
