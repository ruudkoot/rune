;;;; ANSI Common Lisp reference for E1 workload (SBCL / CLISP)

(declaim (optimize (speed 3) (safety 1)))

(defun loop-one (n)
  (let ((i 1) (acc 0))
    (tagbody
     start
       (when (> i n) (return-from loop-one acc))
       (if (zerop (mod i 2))
           (go even)
           (go odd))
     even
       (incf acc (* i 2))
       (incf i)
       (go start)
     odd
       (incf acc i)
       (incf i)
       (go start))))

(defun run-loop (rep)
  (loop repeat rep sum (loop-one 20000)))

(defun block-one (i)
  (block b0
    (+ 10
       (block b1
         (+ 20
            (block b2
              (+ 30
                 (block b3
                   (let ((m (mod i 4)))
                     (cond ((= m 0) (return-from b0 (+ i 1)))
                           ((= m 1) (return-from b1 (+ i 2)))
                           ((= m 2) (return-from b2 (+ i 3)))
                           (t       (return-from b3 (+ i 4)))))))))))))

(defun run-block (n)
  (loop for i from 1 to n sum (block-one i)))

(defun call-depth (d fn x)
  (if (= d 0)
      (funcall fn x)
      (+ 1 (call-depth (1- d) fn x))))

(defun escape-one (i)
  (block b
    (+ 100 (call-depth 3 (lambda (v) (return-from b (+ v 7))) i))))

(defun run-escape (n)
  (loop for i from 1 to n sum (escape-one i)))

(define-condition warn-cond (condition) ((arg :initarg :arg :reader cond-arg)))
(define-condition abort-cond (condition) ((arg :initarg :arg :reader cond-arg)))

(defvar *cleanup-count* 0)

(defun unwind-one (i)
  (block done
    (handler-bind ((warn-cond (lambda (c) (declare (ignore c)) nil))
                   (abort-cond (lambda (c) (return-from done (+ (cond-arg c) 5)))))
      (unwind-protect
           (progn
             (signal 'warn-cond :arg i)
             (when (zerop (mod i 2))
               (signal 'abort-cond :arg i))
             (+ i 1))
        (incf *cleanup-count*)))))

(defun run-unwind (n)
  (setf *cleanup-count* 0)
  (let ((acc 0))
    (loop for i from 1 to n do (incf acc (unwind-one i)))
    (+ acc *cleanup-count*)))

(let* ((c1 (run-loop 50))
       (c2 (run-block 200000))
       (c3 (run-escape 50000))
       (c4 (run-unwind 50000))
       (chk (+ c1 c2 c3 c4)))
  (format t "checksum=~D~%" chk))
