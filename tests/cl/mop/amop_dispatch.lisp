;;;; AMOP Test Suite 3: Generic Function & Method Introspection, EQL Specializers,
;;;; FUNCALLABLE-STANDARD-OBJECT, Custom COMPUTE-DISCRIMINATING-FUNCTION,
;;;; Custom STANDARD-GENERIC-FUNCTION / STANDARD-METHOD, MAKE-METHOD-LAMBDA,
;;;; and COMPUTE-APPLICABLE-METHODS-USING-CLASSES / COMPUTE-EFFECTIVE-METHOD.
;;;; Differential suite across rlisp (clos.lisp + ext/mop.lisp) and SBCL (SB-MOP).

(in-package "COMMON-LISP-USER")

(defpackage "AMOP-DISPATCH-TEST"
  (:use "COMMON-LISP" #+rlisp "RLISP-MOP" #+sbcl "SB-MOP"))

(in-package "AMOP-DISPATCH-TEST")

(defun assert-true (label val)
  (unless val
    (error (concatenate 'string "FAIL: " label)))
  (write-string "PASS: ")
  (write-string label)
  (terpri))

(defun assert-equal (label got expected)
  (unless (if (and (stringp got) (stringp expected))
              (string= got expected)
              (equal got expected))
    (error (concatenate 'string "FAIL: " label
                        " got=" (prin1-to-string got)
                        " expected=" (prin1-to-string expected))))
  (write-string "PASS: ")
  (write-string label)
  (terpri))

;;; ---- 1. EQL Specializers & Specializer Direct-Methods / GFs ----

(let ((e1 (intern-eql-specializer 42))
      (e2 (intern-eql-specializer 42))
      (e3 (intern-eql-specializer :other)))
  (assert-true "intern-eql-specializer returns eq for eql values" (eq e1 e2))
  (assert-true "intern-eql-specializer distinct for non-eql values" (not (eq e1 e3)))
  (assert-true "eql-specializer typep" (typep e1 'eql-specializer))
  (assert-equal "eql-specializer-object 42" (eql-specializer-object e1) 42)
  (assert-equal "eql-specializer-object :other" (eql-specializer-object e3) :other))

(defclass spec-tag () ())
(defgeneric spec-op (x))
(defmethod spec-op ((x spec-tag)) :cls)
(defmethod spec-op ((x (eql :magic))) :magic)

(let ((st-cls (find-class 'spec-tag))
      (es (intern-eql-specializer :magic))
      (gf (ensure-generic-function 'spec-op)))
  (assert-true "specializer-direct-methods on class"
               (member (find-method gf nil (list st-cls))
                       (specializer-direct-methods st-cls)
                       :test #'eq))
  (assert-true "specializer-direct-generic-functions on class"
               (member gf (specializer-direct-generic-functions st-cls) :test #'eq))
  (assert-true "specializer-direct-methods on eql-specializer"
               (member (find-method gf nil (list es))
                       (specializer-direct-methods es)
                       :test #'eq))
  (assert-true "specializer-direct-generic-functions on eql-specializer"
               (member gf (specializer-direct-generic-functions es) :test #'eq))
  ;; Removing method updates specializer-direct-methods
  (let ((m-es (find-method gf nil (list es))))
    (remove-method gf m-es)
    (assert-true "remove-method removes from specializer-direct-methods"
                 (not (member m-es (specializer-direct-methods es) :test #'eq)))
    (add-method gf m-es)
    (assert-true "re-add-method restores specializer-direct-methods"
                 (member m-es (specializer-direct-methods es) :test #'eq))))

;;; ---- 2. Generic Function & Method Introspection ----

(defgeneric intro-gf (a b &optional c &key k)
  (:argument-precedence-order b a)
  (:method-combination list))

(defmethod intro-gf list ((a integer) (b string) &optional (c 0) &key (k :dflt))
  (list a b c k))

(let* ((gf (ensure-generic-function 'intro-gf))
       (m (find-method gf '(list) (list (find-class 'integer) (find-class 'string)))))
  (assert-equal "generic-function-name" (generic-function-name gf) 'intro-gf)
  (assert-equal "generic-function-lambda-list"
                (generic-function-lambda-list gf) '(a b &optional c &key k))
  (assert-equal "generic-function-argument-precedence-order"
                (generic-function-argument-precedence-order gf) '(b a))
  (assert-equal "generic-function-methods length" (length (generic-function-methods gf)) 1)
  (assert-true "generic-function-method-class"
               (eq (generic-function-method-class gf) (find-class 'standard-method)))
  (assert-true "generic-function-method-combination is method-combination"
               (typep (generic-function-method-combination gf) 'method-combination))
  (assert-true "method-generic-function" (eq (method-generic-function m) gf))
  (assert-equal "method-qualifiers" (method-qualifiers m) '(list))
  (assert-equal "method-lambda-list" (method-lambda-list m) '(a b &optional (c 0) &key (k :dflt)))
  (assert-equal "method-specializers"
                (method-specializers m) (list (find-class 'integer) (find-class 'string)))
  (assert-equal "funcall method-function directly"
                (funcall (method-function m) (list 1 "hi" 2 :k :val) nil)
                '(1 "hi" 2 :val))
  (assert-equal "extract-lambda-list"
                (extract-lambda-list '((x integer) (y (eql 5)) &optional z &key a))
                '(x y &optional z &key a))
  (assert-equal "extract-specializer-names"
                (extract-specializer-names '((x integer) (y (eql 5)) &optional z &key a))
                '(integer (eql 5))))

;;; ---- 3. COMPUTE-APPLICABLE-METHODS-USING-CLASSES & COMPUTE-EFFECTIVE-METHOD ----

(defgeneric camuc-gf (x))
(defmethod camuc-gf ((x number)) :num)
(defmethod camuc-gf ((x integer)) :int)

(multiple-value-bind (meths ok-p)
    (compute-applicable-methods-using-classes #'camuc-gf (list (find-class 'fixnum)))
  (assert-true "camuc certain without eql" ok-p)
  (assert-equal "camuc ordered count" (length meths) 2)
  (assert-equal "camuc most specific first"
                (first (method-specializers (first meths))) (find-class 'integer)))

(defmethod camuc-gf ((x (eql 7))) :seven)
(multiple-value-bind (meths ok-p)
    (compute-applicable-methods-using-classes #'camuc-gf (list (find-class 'fixnum)))
  (declare (ignore meths))
  (assert-true "camuc uncertain when fixnum may match (eql 7)" (not ok-p)))

(let* ((gf (ensure-generic-function 'camuc-gf))
       (mc (generic-function-method-combination gf))
       (ms (compute-applicable-methods gf (list 7)))
       (em (compute-effective-method gf mc ms)))
  (assert-true "compute-effective-method returns call-method form"
               (and (consp em) (eq (car em) 'call-method))))

;;; ---- 4. FUNCALLABLE-STANDARD-OBJECT & SET-FUNCALLABLE-INSTANCE-FUNCTION ----

(defclass adder-fn ()
  ((offset :initarg :offset :accessor adder-offset))
  (:metaclass funcallable-standard-class))

(let ((fn-obj (make-instance 'adder-fn :offset 100)))
  (set-funcallable-instance-function fn-obj (lambda (x) (+ x (adder-offset fn-obj))))
  (assert-true "funcallable instance is functionp" (functionp fn-obj))
  (assert-true "funcallable instance is typep function" (typep fn-obj 'function))
  (assert-equal "funcall on funcallable instance" (funcall fn-obj 23) 123)
  (assert-equal "apply on funcallable instance" (apply fn-obj '(7)) 107)
  (setf (adder-offset fn-obj) 200)
  (assert-equal "funcall reflects slot mutation" (funcall fn-obj 5) 205))

;;; ---- 5. Custom STANDARD-GENERIC-FUNCTION & COMPUTE-DISCRIMINATING-FUNCTION ----

(defclass counting-gf (standard-generic-function)
  ((call-count :initform 0 :accessor cgf-count)
   (last-arg :initform nil :accessor cgf-last-arg))
  (:metaclass funcallable-standard-class))

(defmethod compute-discriminating-function ((gf counting-gf))
  (let ((default-df (call-next-method)))
    (lambda (&rest args)
      (incf (cgf-count gf))
      (setf (cgf-last-arg gf) (car args))
      (apply default-df args))))

(defgeneric traced-double (x)
  (:generic-function-class counting-gf))

(defmethod traced-double ((x integer)) (* 2 x))
(defmethod traced-double ((x string)) (concatenate 'string x x))

(let ((gf (method-generic-function (find-method #'traced-double nil (list (find-class 'integer))))))
  (assert-true "custom GF class instantiated" (typep gf 'counting-gf))
  (assert-equal "counting GF call 1" (traced-double 21) 42)
  (assert-equal "counting GF call 2" (traced-double "ab") "abab")
  (assert-equal "counting GF recorded count" (cgf-count gf) 2)
  (assert-equal "counting GF recorded last arg" (cgf-last-arg gf) "ab"))

;;; ---- 6. Custom STANDARD-METHOD Subclass & MAKE-METHOD-LAMBDA ----

(defclass meta-method (standard-method)
  ((author :initarg :author :initform :system :accessor method-author)))

(defclass custom-mml-gf (standard-generic-function)
  ()
  (:metaclass funcallable-standard-class))

(defmethod make-method-lambda ((gf custom-mml-gf) (m standard-method) lambda-expr env)
  (declare (ignore env))
  (multiple-value-bind (form initargs) (call-next-method)
    (values form (append initargs '(:author :custom-mml)))))

(defgeneric plain-meta-op (x)
  (:method-class meta-method))

(defmethod plain-meta-op ((x integer)) (+ x 10))

(defgeneric mml-op (x)
  (:generic-function-class custom-mml-gf)
  (:method-class meta-method))

(defmethod mml-op ((x integer)) (+ x 10))

(let* ((pm (find-method #'plain-meta-op nil (list (find-class 'integer))))
       (m (find-method #'mml-op nil (list (find-class 'integer))))
       (gf (method-generic-function m)))
  (assert-true "custom method class instantiated" (typep pm 'meta-method))
  (assert-equal "custom method slot initform" (method-author pm) :system)
  (assert-equal "custom method dispatch works" (plain-meta-op 5) 15)
  (assert-equal "custom mml gf dispatch works" (mml-op 5) 15)
  (multiple-value-bind (mform minit)
      (make-method-lambda gf (class-prototype (find-class 'meta-method)) '(lambda (x) (+ x 1)) nil)
    (assert-true "make-method-lambda returns lambda form"
                 (and (consp mform) (eq (car mform) 'lambda)))
    (assert-equal "custom make-method-lambda returns extra initargs"
                  (getf minit ':author) ':custom-mml)))

;;; ---- 7. Programmatic ENSURE-GENERIC-FUNCTION-USING-CLASS + ADD-METHOD ----

(let* ((gf (ensure-generic-function-using-class
            nil 'prog-gf
            :lambda-list '(x)
            :generic-function-class 'counting-gf
            :method-class 'meta-method))
       (m1 (make-instance 'meta-method
                          :author :manual
                          :qualifiers nil
                          :lambda-list '(x)
                          :specializers (list (find-class 'integer))
                          :function (lambda (args next-methods)
                                      (declare (ignore next-methods))
                                      (* (car args) (car args))))))
  (add-method gf m1)
  (assert-equal "programmatic GF dispatch via funcall" (funcall gf 9) 81)
  (assert-equal "programmatic GF custom method slot" (method-author m1) :manual)
  (assert-equal "programmatic counting-gf incremented" (cgf-count gf) 1))

(write-line "ALL_AMOP_DISPATCH_PASS")
