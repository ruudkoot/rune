;;;; ANSI Common Lisp Chapter 5: Data and Control Flow tests (M11).
;;;; Must produce identical output across ClInterp, runevm (-O0/-O2, --jit=off/all),
;;;; runevm-stack, SBCL, and CLISP.

(defun show (label val)
  (write-string label)
  (write-string ": ")
  (prin1 val)
  (terpri))

(defun show-mv (label form-vals)
  (write-string label)
  (write-string ": ")
  (prin1 form-vals)
  (terpri))

;;; 1. Equality and predicates (direct and first-class #'...)
(show "eq-sym" (eq 'a 'a))
(show "eq-sym2" (eq 'a 'b))
(show "fn-eq" (funcall #'eq 'x 'x))
(show "eql-int" (eql 42 42))
(show "eql-char" (eql #\a #\a))
(show "fn-eql" (funcall #'eql 10 10))
(show "equal-list" (equal '(1 (2 3)) '(1 (2 3))))
(show "equal-str" (equal "hello" "hello"))
(show "fn-equal" (funcall #'equal '(a b) '(a b)))
(show "equalp-str" (equalp "Hello" "hello"))
(show "equalp-num" (equalp 3 3.0))
(show "equalp-list" (equalp '(1 "AB") '(1 "ab")))
(show "fn-equalp" (funcall #'equalp "Foo" "foo"))
(show "not-nil" (not nil))
(show "not-t" (not 123))
(show "fn-not" (funcall #'not nil))
(show "identity" (identity 'ok))
(show "fn-identity" (funcall #'identity 99))

;;; 2. COMPLEMENT, CONSTANTLY, APPLY, FUNCALL
(let ((not-null (complement #'null))
      (always-7 (constantly 7))
      (not-eq (complement #'eq)))
  (show "comp-1" (funcall not-null '(1)))
  (show "comp-2" (funcall not-null nil))
  (show "comp-eq" (list (funcall not-eq 'a 'a) (funcall not-eq 'a 'b)))
  (show "const-0" (funcall always-7))
  (show "const-3" (funcall always-7 1 2 3))
  (show "apply-1" (apply #'+ '(1 2 3 4)))
  (show "apply-spread" (apply #'+ 10 20 '(30 40)))
  (show "fn-apply" (funcall #'apply #'+ 1 2 '(3 4)))
  (show "fn-funcall" (funcall #'funcall #'list 'a 'b 'c)))

;;; 3. DESTRUCTURING-BIND (CLHS §3.4.5)
(destructuring-bind (a b) '(10 20)
  (show "db-basic" (list a b)))

(destructuring-bind (&whole w a (b . c) &optional (d 40 d-p) &rest r)
    '(1 (2 3 4) 5 6)
  (show "db-whole-nested" (list w a b c d d-p r)))

(destructuring-bind (x &optional (y 99 y-p)) '(7)
  (show "db-opt-absent" (list x y y-p)))

(destructuring-bind ((&whole inner u (v)) &body body) '((10 (20)) (f 1) (g 2))
  (show "db-inner-body" (list inner u v body)))

(destructuring-bind (a &key b ((:cx c) 30 c-p) &allow-other-keys)
    '(1 :b 2 :cx 3 :extra 99)
  (show "db-key-allow" (list a b c c-p)))

(destructuring-bind (&key (k 5 k-p)) '(:k 1 :k 2 :other 3 :allow-other-keys t)
  (show "db-key-dup-dyn-aok" (list k k-p)))

(destructuring-bind ((p q) &optional ((r s) '(3 4)) &aux (sum (+ p q r s)))
    '((1 2))
  (show "db-nested-opt-aux" (list p q r s sum)))

(destructuring-bind (a () b) '(10 nil 20)
  (show "db-empty-pat" (list a b)))

(destructuring-bind (x y) '(11 22)
  (declare (ignore x))
  (show "db-declare-ignore" y))

(defun read-db-spec ()
  (declare (special *db-sp*))
  *db-sp*)

(destructuring-bind (*db-sp* z) '(77 88)
  (declare (special *db-sp*))
  (show "db-declare-special" (list (read-db-spec) z)))

;;; 4. Multiple values: VALUES, VALUES-LIST, MVB, MVL, MVS, NTH-VALUE
(show-mv "mv-list" (multiple-value-list (values 10 20 30)))
(show-mv "mv-list-0" (multiple-value-list (values)))
(show "mv-vals-list" (multiple-value-list (values-list '(a b c))))

(multiple-value-bind (a b c d) (values 1 2)
  (show "mvb-pad" (list a b c d)))

(let ((x 0) (y 0) (z 0))
  (let ((ret (multiple-value-setq (x y z) (values 11 22))))
    (show "mvs-pad" (list ret x y z)))
  (let ((ret2 (multiple-value-setq () (progn (setq x 99) (values 1 2))))
        (ret3 (multiple-value-list (multiple-value-setq () (values 5 6)))))
    (show "mvs-empty" (list ret2 ret3 x))))

(let ((order nil))
  (let ((v (nth-value (progn (setq order (cons 'n order)) 2)
                      (progn (setq order (cons 'f order)) (values 'a 'b 'c 'd)))))
    (show "nth-value" (list v (nreverse order))))
  (show "nth-value-oob" (nth-value 5 (values 'a 'b))))

;;; 5. Conditionals: WHEN, UNLESS, COND, AND, OR, CASE, ECASE, CCASE, TYPECASE, ETYPECASE, CTYPECASE
(let ((log nil))
  (show "when-t" (when t (setq log (cons 1 log)) 10))
  (show "when-nil" (when nil (setq log (cons 2 log)) 20))
  (show "unless-t" (unless t (setq log (cons 3 log)) 30))
  (show "unless-nil" (unless nil (setq log (cons 4 log)) 40))
  (show "cond-singleton" (cond (nil 1) ((progn (setq log (cons 'c log)) 55)) (t 99)))
  (show "and-empty" (and))
  (show "and-mv" (multiple-value-list (and 1 2 (values 3 4))))
  (show "or-empty" (or))
  (show "or-short" (or nil (progn (setq log (cons 'o log)) 7) (progn (setq log (cons 'bad log)) 8)))
  (show "or-mv" (multiple-value-list (or nil (values 5 6))))
  (show "cond-log" (nreverse log)))

(let ((cnt 0))
  (labels ((try-case (x)
             (case (progn (setq cnt (1+ cnt)) x)
               ((1 2) 'one-or-two)
               ((nil) 'was-nil)
               (foo 'was-foo)
               (otherwise 'other))))
    (show "case-vals" (list (try-case 2) (try-case nil) (try-case 'foo) (try-case 9) cnt))))

(show "ecase-1" (ecase 'b (a 1) ((b c) 2)))
(let ((x 'y))
  (show "ccase-1" (ccase x (x 10) (y 20))))

(labels ((try-tc (v)
           (typecase v
             (null 'is-null)
             (integer 'is-int)
             (string 'is-str)
             (cons 'is-cons)
             (t 'is-other))))
  (show "typecase-1" (list (try-tc nil) (try-tc 42) (try-tc "hi") (try-tc '(1)) (try-tc #'car))))

(show "etypecase-1" (etypecase 7 (string 's) ((integer 0 10) 'small-int)))
(let ((v "abc"))
  (show "ctypecase-1" (ctypecase v (integer 'i) (string 's))))

;;; 6. Sequencing & Iteration: PROG1, PROG2, PROG, PROG*, DO, DO*, DOTIMES, DOLIST, RETURN
(show "prog1-mv" (multiple-value-list (prog1 (values 1 2 3) 4 5)))
(show "prog2-mv" (multiple-value-list (prog2 1 (values 2 3) 4)))

(show "prog-basic"
      (prog ((a 1) (b 2) c)
         (setq c (+ a b))
         (go step2)
       step1
         (return (+ c 100))
       step2
         (setq c (* c 10))
         (go step1)))

(show "prog*-seq"
      (prog* ((a 3) (b (* a 4)))
         (return (multiple-value-list (values a b)))))

(show "do-parallel"
      (do ((i 0 (1+ i))
           (j 10 i)
           (acc nil (cons (list i j) acc)))
          ((>= i 3) (nreverse acc))))

(show "do*-seq"
      (do* ((i 0 (1+ i))
            (j i i)
            (acc nil (cons (list i j) acc)))
           ((>= i 3) (nreverse acc))))

(show "do-tags-mv"
      (multiple-value-list
       (do ((x 1 (1+ x)))
           ((> x 5) (values x 'done))
         (when (= x 3)
           (return (values 'early x))))))

(show "dotimes-1"
      (let ((sum 0))
        (list (dotimes (i 5 (list 'end i sum))
                (setq sum (+ sum i)))
              (dotimes (j 0 'zero)
                (setq sum 999))
              (dotimes (k 10 'never)
                (when (= k 4) (return k))))))

(show "dolist-1"
      (let ((acc nil))
        (list (dolist (x '(a b c) (list 'done x (nreverse acc)))
                (setq acc (cons x acc)))
              (dolist (y '(1 2 3 4) 'never)
                (when (= y 3) (return y))))))

;;; 7. DEFVAR, DEFPARAMETER, DEFCONSTANT, DEFUN (including SETF), FDEFINITION, FBOUNDP, FMAKUNBOUND, DEFMACRO
(defvar *m11-var* 100)
(defvar *m11-var* 999)
(defparameter *m11-param* 100)
(defparameter *m11-param* 200)
(defconstant +m11-const+ 777)
(show "defs" (list *m11-var* *m11-param* +m11-const+))

(defun m11-box-val (b) (car b))
(defun (setf m11-box-val) (v b) (rplaca b v) v)
(let ((box (list 10)))
  (show "fdef-setf-1" (funcall #'(setf m11-box-val) 42 box))
  (show "fdef-setf-2" (m11-box-val box))
  (show "fboundp-1" (list (not (null (fboundp 'car)))
                          (not (null (fboundp 'nth)))
                          (fboundp 'm11-nonexistent-fn)))
  (show "fdef-get" (funcall (fdefinition 'm11-box-val) box)))

(defun m11-dyn-fn (x) (+ x 1))
(show "dyn-fn-1" (m11-dyn-fn 5))
(setf (fdefinition 'm11-dyn-fn) (lambda (x) (+ x 100)))
(show "dyn-fn-2" (list (not (null (fboundp 'm11-dyn-fn)))
                       (funcall (fdefinition 'm11-dyn-fn) 5)
                       (m11-dyn-fn 5)))
(show "fmakunbound-1" (list (fmakunbound 'm11-dyn-fn) (fboundp 'm11-dyn-fn)))

(defmacro m11-twice (form)
  (let ((g (gensym "TW")))
    `(let ((,g ,form)) (+ ,g ,g))))
(show "defmacro-1" (m11-twice 21))

;;; 8. Limits, LAMBDA-LIST-KEYWORDS, MULTIPLE-VALUE-CALL, MULTIPLE-VALUE-PROG1,
;;;    PROGV, PSETQ, PROCLAIM, FUNCTION-LAMBDA-EXPRESSION
(show "control-limits"
      (list (>= call-arguments-limit 50)
            (>= lambda-parameters-limit 50)
            (>= multiple-values-limit 20)
            (not (null (member '&optional lambda-list-keywords)))
            (not (null (member '&rest lambda-list-keywords)))
            (not (null (member '&key lambda-list-keywords)))
            (not (null (member '&aux lambda-list-keywords)))))

(show "mv-call-prog1"
      (list (multiple-value-call #'list 1 (values 2 3) (values) 4)
            (let ((side nil))
              (list (multiple-value-list
                     (multiple-value-prog1 (values 'a 'b 'c)
                       (setq side :ran)
                       (values 1 2)))
                    side))))

(defvar *ch05-progv-a* 1)
(show "progv-psetq"
      (let ((res-progv (progv '(*ch05-progv-a* *ch05-progv-b*) '(100)
                         (list *ch05-progv-a* (boundp '*ch05-progv-b*))))
            (x 10)
            (y 20))
        (psetq x y y (+ x 1))
        (list res-progv *ch05-progv-a* (boundp '*ch05-progv-b*) x y)))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (proclaim '(special *ch05-proclaimed-sp*)))
(defun ch05-read-sp () *ch05-proclaimed-sp*)
(show "proclaim-and-lambda-expr"
      (list (let ((*ch05-proclaimed-sp* 77))
              (ch05-read-sp))
            (multiple-value-bind (lam clos-p nm) (function-lambda-expression #'car)
              (declare (ignore lam nm))
              (typep clos-p 'boolean))))
