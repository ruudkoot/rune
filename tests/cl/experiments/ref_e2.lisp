;;;; ANSI Common Lisp reference for E2 workload (SBCL / CLISP)

(declaim (optimize (speed 3) (safety 1)))

(defun fib (n)
  (if (< n 2) n (+ (fib (- n 1)) (fib (- n 2)))))

(defun sumdf (n)
  (let ((acc 0.0d0))
    (loop for i from 1 to n do
      (setf acc (+ acc (coerce i 'double-float))))
    (truncate acc)))

(defun sumsf (n)
  (let ((acc 0.0f0))
    (loop for i from 1 to n do
      (setf acc (+ acc (coerce i 'single-float))))
    (truncate acc)))

(defun nrev (xs)
  (if (null xs)
      nil
      (append (nrev (cdr xs)) (list (car xs)))))

(defun mk-list (k n)
  (if (> k n) nil (cons k (mk-list (+ k 1) n))))

(defun list-check (l pos acc)
  (if (null l) acc (list-check (cdr l) (+ pos 1) (+ acc (* pos (car l))))))

(defun deriv (e)
  (cond ((numberp e) 0)
        ((symbolp e) (if (eq e 'x) 1 0))
        ((consp e)
         (let ((op (car e)) (a (cadr e)) (b (caddr e)))
           (if (eq op '+)
               (list '+ (deriv a) (deriv b))
               (list '+ (list '* (deriv a) b) (list '* a (deriv b))))))
        (t 0)))

(defun deriv-size (e)
  (cond ((numberp e) 1)
        ((symbolp e) 1)
        ((consp e) (+ (deriv-size (cadr e)) (deriv-size (caddr e)) 1))
        (t 0)))

(let* ((l30 (mk-list 1 30))
       (expr (let* ((xx (list '* 'x 'x))
                    (twox (list '* 2 'x))
                    (sum1 (list '+ xx twox))
                    (e1 (list '+ sum1 1))
                    (e2 (list '* e1 e1)))
               (list '* e2 e1)))
       (c1 (fib 30))
       (c2 (sumdf 100000))
       (c3 (sumsf 100000))
       (c4 (loop repeat 1000 sum (list-check (nrev l30) 1 0)))
       (c5 (loop repeat 10000 sum (deriv-size (deriv expr))))
       (c6 (loop repeat 200000 sum (if (eq l30 l30) 1 0)))
       (chk (+ c1 c2 c3 c4 c5 c6)))
  (format t "checksum=~D~%" chk))
