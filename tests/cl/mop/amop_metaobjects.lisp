;;;; AMOP Test Suite 1: Metaobject Hierarchy, Class Lifecycle, Forward References,
;;;; Custom Metaclasses, CPL/Default-Initargs Intercession, and Dependent Protocol.
;;;; Differential suite across rlisp (clos.lisp + ext/mop.lisp) and SBCL (SB-MOP).

(in-package "COMMON-LISP-USER")

(defpackage "AMOP-METAOBJECTS-TEST"
  (:use "COMMON-LISP" #+rlisp "RLISP-MOP" #+sbcl "SB-MOP"))

(in-package "AMOP-METAOBJECTS-TEST")

(defun assert-true (label val)
  (unless val
    (error (concatenate 'string "FAIL: " label)))
  (write-string "PASS: ")
  (write-string label)
  (terpri))

(defun assert-equal (label got expected)
  (unless (equal got expected)
    (error (concatenate 'string "FAIL: " label
                        " got=" (prin1-to-string got)
                        " expected=" (prin1-to-string expected))))
  (write-string "PASS: ")
  (write-string label)
  (terpri))

(defmacro catch-error (&body body)
  (if (macro-function 'handler-case)
      `(handler-case (progn ,@body :ok)
         (error () :error))
      (let ((blk (gensym "CE"))
            (hb (intern "$HANDLER-BIND" "COMMON-LISP")))
        `(block ,blk
           (,hb
            (list (cons 'error (lambda (c) (declare (ignore c)) (return-from ,blk :error))))
            (lambda () ,@body :ok))))))

;;; ---- 1. Package, *features*, and Zero CL Symbol Leakage ----

(assert-true "MOP package nicknames present"
             #+rlisp (if (fboundp 'find-package)
                         (let ((fp (fdefinition 'find-package)))
                           (and (funcall fp "RLISP-MOP")
                                (eq (funcall fp "MOP") (funcall fp "RLISP-MOP"))
                                (eq (funcall fp "CLOSER-MOP") (funcall fp "RLISP-MOP"))))
                         (and (eq 'metaobject 'mop:metaobject)
                              (eq 'metaobject 'closer-mop:metaobject)))
             #+sbcl (not (null (find-package "SB-MOP"))))

(assert-true "MOP features registered"
             #+rlisp (and (member :rlisp-mop *features*)
                          (member :closer-mop *features*)
                          t)
             #+sbcl t)

(assert-true "no AMOP-only symbols exported from COMMON-LISP"
             (let ((leaked nil))
               (if (fboundp 'find-symbol)
                   (let ((fs (fdefinition 'find-symbol)))
                     (dolist (name '("METAOBJECT" "SPECIALIZER" "EQL-SPECIALIZER"
                                     "FORWARD-REFERENCED-CLASS" "FUNCALLABLE-STANDARD-CLASS"
                                     "FUNCALLABLE-STANDARD-OBJECT" "SLOT-DEFINITION"
                                     "DIRECT-SLOT-DEFINITION" "EFFECTIVE-SLOT-DEFINITION"
                                     "STANDARD-SLOT-DEFINITION"
                                     "STANDARD-DIRECT-SLOT-DEFINITION"
                                     "STANDARD-EFFECTIVE-SLOT-DEFINITION"
                                     "STANDARD-ACCESSOR-METHOD"
                                     "STANDARD-READER-METHOD" "STANDARD-WRITER-METHOD"
                                     "ACCESSOR-METHOD-SLOT-DEFINITION"
                                     "VALIDATE-SUPERCLASS" "FINALIZE-INHERITANCE" "CLASS-FINALIZED-P"
                                     "CLASS-DIRECT-SUPERCLASSES" "CLASS-DIRECT-SUBCLASSES"
                                     "CLASS-PRECEDENCE-LIST" "CLASS-SLOTS" "CLASS-DIRECT-SLOTS"
                                     "CLASS-DEFAULT-INITARGS" "CLASS-DIRECT-DEFAULT-INITARGS"
                                     "CLASS-PROTOTYPE" "ADD-DIRECT-SUBCLASS" "REMOVE-DIRECT-SUBCLASS"
                                     "COMPUTE-SLOTS" "COMPUTE-EFFECTIVE-SLOT-DEFINITION"
                                     "COMPUTE-CLASS-PRECEDENCE-LIST" "COMPUTE-DEFAULT-INITARGS"
                                     "DIRECT-SLOT-DEFINITION-CLASS" "EFFECTIVE-SLOT-DEFINITION-CLASS"
                                     "ENSURE-CLASS" "ENSURE-CLASS-USING-CLASS"
                                     "SLOT-DEFINITION-NAME" "SLOT-DEFINITION-LOCATION"
                                     "SLOT-VALUE-USING-CLASS" "SLOT-BOUNDP-USING-CLASS"
                                     "SLOT-MAKUNBOUND-USING-CLASS" "READER-METHOD-CLASS"
                                     "WRITER-METHOD-CLASS" "STANDARD-INSTANCE-ACCESS"
                                     "FUNCALLABLE-STANDARD-INSTANCE-ACCESS"
                                     "INTERN-EQL-SPECIALIZER" "EQL-SPECIALIZER-OBJECT"
                                     "SPECIALIZER-DIRECT-METHODS" "SPECIALIZER-DIRECT-GENERIC-FUNCTIONS"
                                     "ADD-DIRECT-METHOD" "REMOVE-DIRECT-METHOD"
                                     "COMPUTE-DISCRIMINATING-FUNCTION"
                                     "COMPUTE-APPLICABLE-METHODS-USING-CLASSES"
                                     "COMPUTE-EFFECTIVE-METHOD" "MAKE-METHOD-LAMBDA"
                                     "EXTRACT-LAMBDA-LIST" "EXTRACT-SPECIALIZER-NAMES"
                                     "SET-FUNCALLABLE-INSTANCE-FUNCTION"
                                     "ENSURE-GENERIC-FUNCTION-USING-CLASS"
                                     "ADD-DEPENDENT" "REMOVE-DEPENDENT" "MAP-DEPENDENTS" "UPDATE-DEPENDENT"))
                       (multiple-value-bind (sym status) (funcall fs name "COMMON-LISP")
                         (declare (ignore sym))
                         (when (eq status :external)
                           (push name leaked)))))
                   (dolist (s '(metaobject specializer eql-specializer forward-referenced-class
                                funcallable-standard-class funcallable-standard-object
                                slot-definition direct-slot-definition effective-slot-definition
                                validate-superclass finalize-inheritance class-slots
                                slot-value-using-class intern-eql-specializer
                                compute-discriminating-function add-dependent))
                     (if (fboundp 'symbol-package)
                         (let ((sp (fdefinition 'symbol-package)))
                           (when (eq (funcall sp s) (funcall sp 'cl:car))
                             (push s leaked)))
                         (when (eq s (intern (symbol-name s) "COMMON-LISP"))
                           (push s leaked)))))
               (null leaked)))

;;; ---- 2. Metaobject Class Hierarchy ----

(dolist (cname '(metaobject specializer eql-specializer class built-in-class
                 structure-class forward-referenced-class standard-class
                 funcallable-standard-class standard-object funcallable-standard-object
                 slot-definition direct-slot-definition effective-slot-definition
                 standard-slot-definition standard-direct-slot-definition
                 standard-effective-slot-definition generic-function
                 standard-generic-function method standard-method
                 standard-accessor-method standard-reader-method standard-writer-method
                 method-combination))
  (assert-true (concatenate 'string "metaobject class exists: " (symbol-name cname))
               (not (null (find-class cname nil)))))

(assert-true "specializer subclass of metaobject" (subtypep 'specializer 'metaobject))
(assert-true "eql-specializer subclass of specializer" (subtypep 'eql-specializer 'specializer))
(assert-true "class subclass of specializer" (subtypep 'class 'specializer))
(assert-true "forward-referenced-class subclass of class" (subtypep 'forward-referenced-class 'class))
(assert-true "standard-class subclass of class" (subtypep 'standard-class 'class))
(assert-true "funcallable-standard-class subclass of class" (subtypep 'funcallable-standard-class 'class))
(assert-true "funcallable-standard-object subclass of function" (subtypep 'funcallable-standard-object 'function))
(assert-true "generic-function subclass of funcallable-standard-object"
             (subtypep 'generic-function 'funcallable-standard-object))
(assert-true "standard-generic-function subclass of generic-function"
             (subtypep 'standard-generic-function 'generic-function))
(assert-true "standard-method subclass of method" (subtypep 'standard-method 'method))
(assert-true "standard-reader-method subclass of standard-accessor-method"
             (subtypep 'standard-reader-method 'standard-accessor-method))
(assert-true "standard-writer-method subclass of standard-accessor-method"
             (subtypep 'standard-writer-method 'standard-accessor-method))
(assert-true "standard-direct-slot-definition inherits both"
             (and (subtypep 'standard-direct-slot-definition 'standard-slot-definition)
                  (subtypep 'standard-direct-slot-definition 'direct-slot-definition)))
(assert-true "standard-effective-slot-definition inherits both"
             (and (subtypep 'standard-effective-slot-definition 'standard-slot-definition)
                  (subtypep 'standard-effective-slot-definition 'effective-slot-definition)))

;;; ---- 3. Class Readers, Prototype, and Direct Subclass Protocol ----

(defclass geo-shape ()
  ((color :initarg :color :accessor geo-color))
  (:default-initargs :color :black))

(defclass geo-circle (geo-shape)
  ((radius :initarg :radius :initform 1 :accessor geo-radius)))

(finalize-inheritance (find-class 'geo-shape))
(finalize-inheritance (find-class 'geo-circle))

(assert-true "class-finalized-p true after finalize" (class-finalized-p (find-class 'geo-circle)))
(assert-equal "class-name" (class-name (find-class 'geo-circle)) 'geo-circle)
(assert-equal "class-direct-superclasses"
              (mapcar #'class-name (class-direct-superclasses (find-class 'geo-circle)))
              '(geo-shape))
(assert-true "class-direct-subclasses contains geo-circle"
             (member (find-class 'geo-circle) (class-direct-subclasses (find-class 'geo-shape)) :test #'eq))
(assert-equal "class-precedence-list prefix"
              (subseq (mapcar #'class-name (class-precedence-list (find-class 'geo-circle))) 0 3)
              '(geo-circle geo-shape standard-object))
(assert-equal "class-direct-slots count"
              (length (class-direct-slots (find-class 'geo-circle))) 1)
(assert-equal "class-slots count"
              (length (class-slots (find-class 'geo-circle))) 2)
(assert-equal "class-direct-default-initargs count"
              (length (class-direct-default-initargs (find-class 'geo-shape))) 1)
(assert-equal "class-default-initargs inherited"
              (car (car (class-default-initargs (find-class 'geo-circle))))
              ':color)
(assert-true "class-prototype is instance of class and eq cached"
             (let* ((c (find-class 'geo-circle))
                    (p1 (class-prototype c))
                    (p2 (class-prototype c)))
               (and (eq (class-of p1) c) (eq p1 p2))))

;; add-direct-subclass / remove-direct-subclass
(defclass dummy-sup () ())
(defclass dummy-sub () ())
(add-direct-subclass (find-class 'dummy-sup) (find-class 'dummy-sub))
(assert-true "add-direct-subclass adds subclass"
             (member (find-class 'dummy-sub) (class-direct-subclasses (find-class 'dummy-sup)) :test #'eq))
(remove-direct-subclass (find-class 'dummy-sup) (find-class 'dummy-sub))
(assert-true "remove-direct-subclass removes subclass"
             (not (member (find-class 'dummy-sub) (class-direct-subclasses (find-class 'dummy-sup)) :test #'eq)))

;;; ---- 4. Forward-Referenced Classes ----

(defclass frc-derived (frc-base)
  ((extra :initarg :extra :initform :e :accessor frc-extra)))

(assert-true "forward parent created as forward-referenced-class"
             (typep (find-class 'frc-base) 'forward-referenced-class))
(assert-true "derived class unfinalized while parent is forward-referenced"
             (not (class-finalized-p (find-class 'frc-derived))))
(assert-true "forward parent tracks direct subclass"
             (member (find-class 'frc-derived)
                     (class-direct-subclasses (find-class 'frc-base))
                     :test #'eq))
(assert-equal "make-instance on unfinalizable forward-referenced child errors"
              (catch-error (make-instance 'frc-derived))
              :error)
(assert-equal "finalize-inheritance on forward-referenced-class errors"
              (catch-error (finalize-inheritance (find-class 'frc-base)))
              :error)

(let ((old-frc (find-class 'frc-base)))
  (defclass frc-base ()
    ((base-v :initarg :base-v :initform 100 :accessor frc-base-v)))
  (assert-true "defining forward class preserves class identity"
               (eq old-frc (find-class 'frc-base)))
  (assert-true "upgraded class is now standard-class"
               (eq (class-of (find-class 'frc-base)) (find-class 'standard-class)))
  (finalize-inheritance (find-class 'frc-derived))
  (let ((inst (make-instance 'frc-derived :extra 42)))
    (assert-equal "resolved frc-derived inherits base slot" (frc-base-v inst) 100)
    (assert-equal "resolved frc-derived own slot" (frc-extra inst) 42)))

;;; ---- 5. Custom Metaclass: VALIDATE-SUPERCLASS, Class Options, CPL, Default-Initargs ----

(defclass strict-meta (standard-class)
  ((created-count :initform 0 :accessor meta-created-count)
   (tag-info :initarg :tag-info :initform nil :accessor meta-tag-info)))

;; Before validate-superclass method, inheriting from standard-object must fail
(assert-equal "custom metaclass without validate-superclass rejects standard-object"
              (catch-error
                (ensure-class 'bad-strict-cls
                              :direct-superclasses '(standard-object)
                              :metaclass 'strict-meta))
              :error)

(defmethod validate-superclass ((c strict-meta) (sc standard-class))
  t)

(defmethod make-instance :after ((c strict-meta) &rest initargs)
  (declare (ignore initargs))
  (incf (meta-created-count c)))

(defclass strict-item ()
  ((val :initarg :val :accessor strict-val))
  (:metaclass strict-meta)
  (:tag-info :v1 :alpha))

(let ((cls (find-class 'strict-item)))
  (assert-true "strict-item metaclass is strict-meta"
               (eq (class-of cls) (find-class 'strict-meta)))
  (assert-equal "custom class option passed to metaclass"
                (meta-tag-info cls) '(:v1 :alpha))
  (make-instance 'strict-item :val 1)
  (make-instance 'strict-item :val 2)
  (assert-equal "metaclass make-instance :after counted instances"
                (meta-created-count cls) 2))

;; Custom COMPUTE-CLASS-PRECEDENCE-LIST & COMPUTE-DEFAULT-INITARGS
(defclass reverse-cpl-meta (standard-class) ())
(defmethod validate-superclass ((c reverse-cpl-meta) (sc standard-class)) t)

(defmethod compute-class-precedence-list ((c reverse-cpl-meta))
  ;; Swap the two direct superclasses relative to standard CPL!
  (let ((cpl (call-next-method)))
    (let ((tail (member (second (class-direct-superclasses c)) cpl :test #'eq)))
      (if (and (= (length (class-direct-superclasses c)) 2) tail)
          (let ((first-sup (first (class-direct-superclasses c)))
                (second-sup (second (class-direct-superclasses c))))
            (cons c (cons second-sup (cons first-sup
                                           (remove second-sup
                                                   (remove first-sup (cdr cpl) :test #'eq)
                                                   :test #'eq)))))
          cpl))))

(defmethod compute-default-initargs ((c reverse-cpl-meta))
  (let ((base (call-next-method)))
    (if (assoc :injected base :test #'eq)
        base
        (append base (list (list ':injected 777 (lambda () 777)))))))

(defclass mixin-left () ((who :initform :left :reader who-from)))
(defclass mixin-right () ((who :initform :right :reader who-from)))

(defclass custom-cpl-cls (mixin-left mixin-right)
  ((injected :initarg :injected :reader injected-val))
  (:metaclass reverse-cpl-meta))

(finalize-inheritance (find-class 'custom-cpl-cls))
(assert-equal "custom compute-class-precedence-list reordered mixins"
              (subseq (mapcar #'class-name (class-precedence-list (find-class 'custom-cpl-cls))) 0 3)
              '(custom-cpl-cls mixin-right mixin-left))
(let ((obj (make-instance 'custom-cpl-cls)))
  (assert-equal "custom CPL determines slot initform winner" (who-from obj) :right)
  (assert-equal "custom compute-default-initargs supplies :injected" (injected-val obj) 777))

;; ENSURE-CLASS programmatic creation
(let ((prog-cls (ensure-class 'prog-created-cls
                              :direct-superclasses '(standard-object)
                              :direct-slots (list (list :name 'x
                                                        :initargs '(:x)
                                                        :initform 55
                                                        :initfunction (lambda () 55))))))
  (assert-true "ensure-class registered class" (eq prog-cls (find-class 'prog-created-cls)))
  (let ((inst (make-instance prog-cls)))
    (assert-equal "ensure-class instance slot initform" (slot-value inst 'x) 55)))

;;; ---- 6. Dependent Protocol (Classes & Generic Functions) ----

(defclass dep-recorder ()
  ((events :initform nil :accessor dep-events)))

(defmethod update-dependent (metaobj (dep dep-recorder) &rest initargs)
  (push (list (class-name (class-of metaobj))
              (cond ((typep metaobj 'class) :class-update)
                    ((and (consp initargs) (eq (car initargs) 'add-method)) :add-method)
                    ((and (consp initargs) (eq (car initargs) 'remove-method)) :remove-method)
                    (t :other)))
        (dep-events dep)))

(defclass watched-cls () ((a :initarg :a)))
(let ((rec (make-instance 'dep-recorder))
      (wc (find-class 'watched-cls)))
  (add-dependent wc rec)
  (let ((seen-deps nil))
    (map-dependents wc (lambda (d) (push d seen-deps)))
    (assert-equal "map-dependents visits added dependent" seen-deps (list rec)))
  (defclass watched-cls () ((a :initarg :a) (b :initarg :b)))
  (assert-true "defclass redef notifies dependent"
               (member '(standard-class :class-update) (dep-events rec) :test #'equal))
  (setf (dep-events rec) nil)
  (remove-dependent wc rec)
  (defclass watched-cls () ((a :initarg :a)))
  (assert-equal "remove-dependent stops notifications" (dep-events rec) nil))

(defgeneric watched-gf (x))
(let ((rec (make-instance 'dep-recorder)))
  (add-dependent #'watched-gf rec)
  (defmethod watched-gf ((x integer)) (1+ x))
  (assert-true "defmethod notifies GF dependent"
               (member :add-method (mapcar #'cadr (dep-events rec))))
  (setf (dep-events rec) nil)
  (remove-method #'watched-gf (find-method #'watched-gf nil (list (find-class 'integer))))
  (assert-true "remove-method notifies GF dependent"
               (member :remove-method (mapcar #'cadr (dep-events rec))))
  (remove-dependent #'watched-gf rec))

(write-line "ALL_AMOP_METAOBJECTS_PASS")
