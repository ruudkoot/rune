;;;; AMOP Test Suite 2: Slot Definitions, Custom Direct/Effective Slot Classes,
;;;; COMPUTE-SLOTS, READER/WRITER-METHOD-CLASS, SLOT-VALUE-USING-CLASS Intercession,
;;;; and STANDARD-INSTANCE-ACCESS / FUNCALLABLE-STANDARD-INSTANCE-ACCESS.
;;;; Differential suite across rlisp (clos.lisp + ext/mop.lisp) and SBCL (SB-MOP).

(in-package "COMMON-LISP-USER")

(defpackage "AMOP-SLOTS-TEST"
  (:use "COMMON-LISP" #+rlisp "RLISP-MOP" #+sbcl "SB-MOP"))

(in-package "AMOP-SLOTS-TEST")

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

;;; ---- 1. Standard Slot-Definition & Accessor-Method Introspection ----

(defclass rec-box ()
  ((width :initarg :w :initarg :width :initform 10 :type integer
          :reader rec-width :writer set-rec-width :accessor rec-w-acc)
   (shared-tag :allocation :class :initform :default-tag :accessor rec-tag)))

(let* ((cls (find-class 'rec-box))
       (dsds (progn (finalize-inheritance cls) (class-direct-slots cls)))
       (esds (class-slots cls))
       (w-dsd (find 'width dsds :key #'slot-definition-name))
       (w-esd (find 'width esds :key #'slot-definition-name))
       (t-esd (find 'shared-tag esds :key #'slot-definition-name)))
  (assert-equal "dsd name" (slot-definition-name w-dsd) 'width)
  (assert-equal "dsd initform" (slot-definition-initform w-dsd) 10)
  (assert-true "dsd initfunction callable" (= (funcall (slot-definition-initfunction w-dsd)) 10))
  (assert-true "dsd initargs"
               (let ((ias (slot-definition-initargs w-dsd)))
                 (and (= (length ias) 2)
                      (member ':w ias :test #'eq)
                      (member ':width ias :test #'eq))))
  (assert-equal "dsd type" (slot-definition-type w-dsd) 'integer)
  (assert-equal "dsd allocation" (slot-definition-allocation w-dsd) ':instance)
  (assert-true "dsd readers contains rec-width and rec-w-acc"
               (and (member 'rec-width (slot-definition-readers w-dsd) :test #'eq)
                    (member 'rec-w-acc (slot-definition-readers w-dsd) :test #'eq)))
  (assert-true "dsd writers contains set-rec-width and (setf rec-w-acc)"
               (and (member 'set-rec-width (slot-definition-writers w-dsd) :test #'eq)
                    (member '(setf rec-w-acc) (slot-definition-writers w-dsd) :test #'equal)))
  (assert-true "esd instance location is non-negative integer"
               (and (integerp (slot-definition-location w-esd))
                    (>= (slot-definition-location w-esd) 0)))
  (assert-true "esd :class location is cons cell"
               (consp (slot-definition-location t-esd)))
  ;; Accessor method classes and accessor-method-slot-definition
  (let ((rm (find-method #'rec-width nil (list cls)))
        (wm (find-method #'set-rec-width nil (list (find-class t) cls))))
    (assert-true "reader method is standard-reader-method"
                 (typep rm 'standard-reader-method))
    (assert-true "writer method is standard-writer-method"
                 (typep wm 'standard-writer-method))
    (assert-true "reader accessor-method-slot-definition eq dsd"
                 (eq (accessor-method-slot-definition rm) w-dsd))
    (assert-true "writer accessor-method-slot-definition eq dsd"
                 (eq (accessor-method-slot-definition wm) w-dsd))))

;;; ---- 2. STANDARD-INSTANCE-ACCESS & FUNCALLABLE-STANDARD-INSTANCE-ACCESS ----

(let* ((cls (find-class 'rec-box))
       (esds (class-slots cls))
       (w-loc (slot-definition-location (find 'width esds :key #'slot-definition-name)))
       (obj (make-instance 'rec-box :width 42)))
  (assert-equal "standard-instance-access read"
                (standard-instance-access obj w-loc) 42)
  (setf (standard-instance-access obj w-loc) 99)
  (assert-equal "setf standard-instance-access write"
                (rec-width obj) 99))

(defclass fn-slot-obj ()
  ((scale :initarg :scale :initform 3 :accessor fn-scale))
  (:metaclass funcallable-standard-class))

(let* ((cls (find-class 'fn-slot-obj))
       (esds (progn (finalize-inheritance cls) (class-slots cls)))
       (s-loc (slot-definition-location (find 'scale esds :key #'slot-definition-name)))
       (f (make-instance 'fn-slot-obj :scale 5)))
  (set-funcallable-instance-function f (lambda (x) (* x (funcallable-standard-instance-access f s-loc))))
  (assert-equal "funcallable-standard-instance-access read via funcall" (funcall f 7) 35)
  (setf (funcallable-standard-instance-access f s-loc) 10)
  (assert-equal "setf funcallable-standard-instance-access write" (funcall f 7) 70))

;;; ---- 3. Custom Direct/Effective Slot Classes, COMPUTE-SLOTS, Audited SVUC ----

(defclass audited-dsd (standard-direct-slot-definition)
  ((scale-factor :initarg :scale-factor :initform 1 :reader dsd-scale-factor)))

(defclass audited-esd (standard-effective-slot-definition)
  ((scale-factor :initarg :scale-factor :initform 1 :accessor esd-scale-factor)))

(defclass audited-reader-method (standard-reader-method) ())
(defclass audited-writer-method (standard-writer-method) ())

(defclass audited-class (standard-class) ())
(defmethod validate-superclass ((c audited-class) (sc standard-class)) t)

(defmethod direct-slot-definition-class ((c audited-class) &rest initargs)
  (declare (ignore initargs))
  (find-class 'audited-dsd))

(defmethod effective-slot-definition-class ((c audited-class) &rest initargs)
  (declare (ignore initargs))
  (find-class 'audited-esd))

(defmethod reader-method-class ((c audited-class) (dsd audited-dsd) &rest initargs)
  (declare (ignore initargs))
  (find-class 'audited-reader-method))

(defmethod writer-method-class ((c audited-class) (dsd audited-dsd) &rest initargs)
  (declare (ignore initargs))
  (find-class 'audited-writer-method))

(defmethod compute-effective-slot-definition ((c audited-class) name direct-slots)
  (let ((esd (call-next-method))
        (sf 1))
    (dolist (dsd direct-slots)
      (when (typep dsd 'audited-dsd)
        (let ((v (dsd-scale-factor dsd)))
          (when (/= v 1)
            (setq sf v)
            (return)))))
    (setf (esd-scale-factor esd) sf)
    esd))

(defvar *slot-audit-log* nil)

(defmethod slot-value-using-class ((c audited-class) obj (esd audited-esd))
  (push (list :read (slot-definition-name esd)) *slot-audit-log*)
  (* (call-next-method) (esd-scale-factor esd)))

(defmethod (setf slot-value-using-class) (new-val (c audited-class) obj (esd audited-esd))
  (push (list :write (slot-definition-name esd) new-val) *slot-audit-log*)
  (call-next-method new-val c obj esd))

(defmethod slot-boundp-using-class ((c audited-class) obj (esd audited-esd))
  (push (list :boundp (slot-definition-name esd)) *slot-audit-log*)
  (call-next-method))

(defmethod slot-makunbound-using-class ((c audited-class) obj (esd audited-esd))
  (push (list :makunbound (slot-definition-name esd)) *slot-audit-log*)
  (call-next-method))

(defclass meter ()
  ((raw :initarg :raw :initform 5 :accessor meter-raw :scale-factor 10)
   (plain :initarg :plain :accessor meter-plain))
  (:metaclass audited-class))

(let ((cls (find-class 'meter)))
  (finalize-inheritance cls)
  (assert-true "custom reader-method-class used"
               (typep (find-method #'meter-raw nil (list cls)) 'audited-reader-method))
  (assert-true "custom writer-method-class used"
               (typep (find-method #'(setf meter-raw) nil (list (find-class t) cls)) 'audited-writer-method))
  (let* ((dsd (find 'raw (class-direct-slots cls) :key #'slot-definition-name))
         (esd (find 'raw (class-slots cls) :key #'slot-definition-name)))
    (assert-true "custom dsd class instantiated" (typep dsd 'audited-dsd))
    (assert-true "custom esd class instantiated" (typep esd 'audited-esd))
    (assert-equal "custom slot option propagated to dsd" (dsd-scale-factor dsd) 10)
    (assert-equal "custom compute-effective-slot-definition propagated scale-factor"
                  (esd-scale-factor esd) 10)))

(setq *slot-audit-log* nil)
(let ((m (make-instance 'meter :plain 3)))
  (assert-equal "audited SVUC read applies scale-factor on initform" (meter-raw m) 50)
  (setf (meter-raw m) 7)
  (assert-equal "audited SVUC write + read" (slot-value m 'raw) 70)
  (assert-true "audited slot-boundp-using-class true" (slot-boundp m 'plain))
  (slot-makunbound m 'plain)
  (assert-true "audited slot-boundp-using-class false after makunbound" (not (slot-boundp m 'plain)))
  (assert-true "audit log recorded write, read, boundp, makunbound"
               (and (member '(:write raw 7) *slot-audit-log* :test #'equal)
                    (member '(:read raw) *slot-audit-log* :test #'equal)
                    (member '(:boundp plain) *slot-audit-log* :test #'equal)
                    (member '(:makunbound plain) *slot-audit-log* :test #'equal))))

;;; ---- 4. Custom COMPUTE-SLOTS with Virtual (:allocation :dynamic) Slot ----

(defclass virtual-esd (standard-effective-slot-definition) ())

(defclass virtual-slot-class (standard-class) ())
(defmethod validate-superclass ((c virtual-slot-class) (sc standard-class)) t)

(defvar *virtual-store* (make-hash-table :test #'eq))

(defmethod compute-slots ((c virtual-slot-class))
  (let ((esds (call-next-method)))
    (append esds
            (list (make-instance 'virtual-esd
                                 :name 'computed-tag
                                 :allocation :virtual
                                 :initargs '(:computed-tag)
                                 :initfunction nil
                                 :initform nil)))))

(defmethod slot-value-using-class ((c virtual-slot-class) obj (esd virtual-esd))
  (multiple-value-bind (v present) (gethash obj *virtual-store*)
    (if present v (slot-unbound c obj (slot-definition-name esd)))))

(defmethod (setf slot-value-using-class) (new-val (c virtual-slot-class) obj (esd virtual-esd))
  (setf (gethash obj *virtual-store*) new-val))

(defmethod slot-boundp-using-class ((c virtual-slot-class) obj (esd virtual-esd))
  (multiple-value-bind (v present) (gethash obj *virtual-store*)
    (declare (ignore v))
    present))

(defclass virt-item ()
  ((base :initarg :base :initform 1 :accessor virt-base))
  (:metaclass virtual-slot-class))

(let ((vi (make-instance 'virt-item :base 12)))
  (assert-equal "regular slot works alongside virtual slot" (virt-base vi) 12)
  (assert-true "virtual slot initially unbound" (not (slot-boundp vi 'computed-tag)))
  (setf (slot-value vi 'computed-tag) :hello-virtual)
  (assert-true "virtual slot bound after setf" (slot-boundp vi 'computed-tag))
  (assert-equal "virtual slot value read" (slot-value vi 'computed-tag) :hello-virtual))

(write-line "ALL_AMOP_SLOTS_PASS")
