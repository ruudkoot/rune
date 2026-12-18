;;;; ANSI Common Lisp reference for E3 workload (SBCL / CLISP)

(declaim (optimize (speed 3) (safety 1)))

(defun sum1 (i n acc)
  (do ((k i (1+ k))
       (s acc (+ s k)))
      ((> k n) s)))

(defun run-sum (rep)
  (loop repeat rep sum (sum1 1 200000 0)))

(defun run-floor (n)
  (let ((acc 0))
    (loop for i from 1 to n do
      (multiple-value-bind (q r) (floor (+ i 17) 7)
        (incf acc (+ q r))))
    acc))

(defun run-gethash (n tbl)
  (let ((acc 0))
    (loop for i from 1 to n do
      (multiple-value-bind (v found) (gethash (mod i 32) tbl)
        (incf acc (if found v 1))))
    acc))

(defun values4 (i)
  (values (+ i 1) (+ i 2) (+ i 3) (+ i 4)))

(defun run-mv4 (n)
  (let ((acc 0))
    (loop for i from 1 to n do
      (multiple-value-bind (a b c d) (values4 i)
        (incf acc (+ a b c d))))
    acc))

(let ((tbl (make-hash-table :test 'eql)))
  (loop for i from 0 below 32 by 2 do (setf (gethash i tbl) (* i 10)))
  (let* ((c1 (run-sum 5))
         (c2 (run-floor 200000))
         (c3 (run-gethash 200000 tbl))
         (c4 (run-mv4 50000))
         (chk (+ c1 c2 c3 c4)))
    (format t "checksum=~D~%" chk)))
