;;;; Full AMOP (Art of the Metaobject Protocol) & Closer-MOP Extension (--ext=mop, M19).
;;;; Layers full introspection and intercession over RLISP-CLOS without modifying
;;;; ANSI clos.lisp or leaking any AMOP-only symbols into COMMON-LISP.
;;;; 100% eval-free (no EVAL, LOAD, COMPILE, COMPILE-FILE, READ, MACROEXPAND).

(defpackage "RLISP-MOP"
  (:use "COMMON-LISP")
  (:nicknames "MOP" "CLOSER-MOP")
  (:import-from "RLISP-CLOS"
   "METAOBJECT"
   "SPECIALIZER"
   "EQL-SPECIALIZER"
   "FUNCALLABLE-STANDARD-OBJECT"
   "FUNCALLABLE-STANDARD-CLASS"
   "SLOT-DEFINITION"
   "DIRECT-SLOT-DEFINITION"
   "EFFECTIVE-SLOT-DEFINITION"
   "STANDARD-SLOT-DEFINITION"
   "STANDARD-DIRECT-SLOT-DEFINITION"
   "STANDARD-EFFECTIVE-SLOT-DEFINITION"
   "METHOD-COMBINATION"
   "ENSURE-CLASS"
   "ENSURE-CLASS-USING-CLASS"
   "VALIDATE-SUPERCLASS"
   "FINALIZE-INHERITANCE"
   "CLASS-FINALIZED-P"
   "CLASS-DIRECT-SUPERCLASSES"
   "CLASS-DIRECT-SUBCLASSES"
   "CLASS-PRECEDENCE-LIST"
   "CLASS-SLOTS"
   "CLASS-DIRECT-SLOTS"
   "CLASS-DEFAULT-INITARGS"
   "CLASS-DIRECT-DEFAULT-INITARGS"
   "COMPUTE-CLASS-PRECEDENCE-LIST"
   "COMPUTE-SLOTS"
   "COMPUTE-EFFECTIVE-SLOT-DEFINITION"
   "COMPUTE-DEFAULT-INITARGS"
   "SLOT-DEFINITION-NAME"
   "SLOT-DEFINITION-INITFORM"
   "SLOT-DEFINITION-INITFUNCTION"
   "SLOT-DEFINITION-INITARGS"
   "SLOT-DEFINITION-ALLOCATION"
   "SLOT-DEFINITION-TYPE"
   "SLOT-DEFINITION-READERS"
   "SLOT-DEFINITION-WRITERS"
   "SLOT-DEFINITION-DOCUMENTATION"
   "SLOT-DEFINITION-LOCATION"
   "SET-FUNCALLABLE-INSTANCE-FUNCTION"
   "STANDARD-INSTANCE-ACCESS"
   "FUNCALLABLE-STANDARD-INSTANCE-ACCESS"
   "SLOT-VALUE-USING-CLASS"
   "SLOT-BOUNDP-USING-CLASS"
   "SLOT-MAKUNBOUND-USING-CLASS"
   "INTERN-EQL-SPECIALIZER"
   "EQL-SPECIALIZER-OBJECT"
   "SUBCLASSP"
   "CLASS-P"
   "ENSURE-GENERIC-FUNCTION-USING-CLASS"
   "COMPUTE-APPLICABLE-METHODS-USING-CLASSES"
   "COMPUTE-DISCRIMINATING-FUNCTION"
   "COMPUTE-EFFECTIVE-METHOD"
   "GENERIC-FUNCTION-NAME"
   "GENERIC-FUNCTION-METHODS"
   "GENERIC-FUNCTION-LAMBDA-LIST"
   "GENERIC-FUNCTION-ARGUMENT-PRECEDENCE-ORDER"
   "GENERIC-FUNCTION-METHOD-CLASS"
   "GENERIC-FUNCTION-METHOD-COMBINATION"
   "GENERIC-FUNCTION-DECLARATIONS"
   "METHOD-GENERIC-FUNCTION"
   "METHOD-LAMBDA-LIST"
   "METHOD-SPECIALIZERS"
   "METHOD-FUNCTION"
   "EXTRACT-LAMBDA-LIST"
   "EXTRACT-SPECIALIZER-NAMES")
  (:export
   ;; Metaobject classes (CL + RLISP-CLOS + AMOP)
   "METAOBJECT"
   "SPECIALIZER"
   "EQL-SPECIALIZER"
   "CLASS"
   "BUILT-IN-CLASS"
   "STRUCTURE-CLASS"
   "FORWARD-REFERENCED-CLASS"
   "STANDARD-CLASS"
   "FUNCALLABLE-STANDARD-CLASS"
   "STANDARD-OBJECT"
   "FUNCALLABLE-STANDARD-OBJECT"
   "SLOT-DEFINITION"
   "DIRECT-SLOT-DEFINITION"
   "EFFECTIVE-SLOT-DEFINITION"
   "STANDARD-SLOT-DEFINITION"
   "STANDARD-DIRECT-SLOT-DEFINITION"
   "STANDARD-EFFECTIVE-SLOT-DEFINITION"
   "GENERIC-FUNCTION"
   "STANDARD-GENERIC-FUNCTION"
   "METHOD"
   "STANDARD-METHOD"
   "STANDARD-ACCESSOR-METHOD"
   "STANDARD-READER-METHOD"
   "STANDARD-WRITER-METHOD"
   "METHOD-COMBINATION"
   "FUNCTION"
   "T"
   ;; Class metaobject readers & lifecycle
   "CLASS-NAME"
   "CLASS-DIRECT-SUPERCLASSES"
   "CLASS-DIRECT-SUBCLASSES"
   "CLASS-PRECEDENCE-LIST"
   "CLASS-DIRECT-SLOTS"
   "CLASS-SLOTS"
   "CLASS-DIRECT-DEFAULT-INITARGS"
   "CLASS-DEFAULT-INITARGS"
   "CLASS-FINALIZED-P"
   "FINALIZE-INHERITANCE"
   "ENSURE-FINALIZED"
   "CLASS-PROTOTYPE"
   "ADD-DIRECT-SUBCLASS"
   "REMOVE-DIRECT-SUBCLASS"
   "COMPUTE-CLASS-PRECEDENCE-LIST"
   "COMPUTE-SLOTS"
   "COMPUTE-EFFECTIVE-SLOT-DEFINITION"
   "DIRECT-SLOT-DEFINITION-CLASS"
   "EFFECTIVE-SLOT-DEFINITION-CLASS"
   "COMPUTE-DEFAULT-INITARGS"
   "VALIDATE-SUPERCLASS"
   "ENSURE-CLASS"
   "ENSURE-CLASS-USING-CLASS"
   "ALLOCATE-INSTANCE"
   "MAKE-INSTANCE"
   "SUBCLASSP"
   ;; Slot definition readers & slot access
   "SLOT-DEFINITION-NAME"
   "SLOT-DEFINITION-INITFORM"
   "SLOT-DEFINITION-INITFUNCTION"
   "SLOT-DEFINITION-INITARGS"
   "SLOT-DEFINITION-TYPE"
   "SLOT-DEFINITION-ALLOCATION"
   "SLOT-DEFINITION-READERS"
   "SLOT-DEFINITION-WRITERS"
   "SLOT-DEFINITION-DOCUMENTATION"
   "SLOT-DEFINITION-LOCATION"
   "SLOT-VALUE-USING-CLASS"
   "SLOT-BOUNDP-USING-CLASS"
   "SLOT-MAKUNBOUND-USING-CLASS"
   "READER-METHOD-CLASS"
   "WRITER-METHOD-CLASS"
   "ACCESSOR-METHOD-SLOT-DEFINITION"
   "STANDARD-INSTANCE-ACCESS"
   "FUNCALLABLE-STANDARD-INSTANCE-ACCESS"
   ;; Specializers
   "INTERN-EQL-SPECIALIZER"
   "EQL-SPECIALIZER-OBJECT"
   "SPECIALIZER-DIRECT-GENERIC-FUNCTIONS"
   "SPECIALIZER-DIRECT-METHODS"
   "ADD-DIRECT-METHOD"
   "REMOVE-DIRECT-METHOD"
   ;; Generic function & method introspection / dispatch
   "GENERIC-FUNCTION-NAME"
   "GENERIC-FUNCTION-LAMBDA-LIST"
   "GENERIC-FUNCTION-METHODS"
   "GENERIC-FUNCTION-METHOD-CLASS"
   "GENERIC-FUNCTION-METHOD-COMBINATION"
   "GENERIC-FUNCTION-ARGUMENT-PRECEDENCE-ORDER"
   "GENERIC-FUNCTION-DECLARATIONS"
   "METHOD-FUNCTION"
   "METHOD-GENERIC-FUNCTION"
   "METHOD-LAMBDA-LIST"
   "METHOD-SPECIALIZERS"
   "METHOD-QUALIFIERS"
   "ENSURE-GENERIC-FUNCTION"
   "ENSURE-GENERIC-FUNCTION-USING-CLASS"
   "COMPUTE-DISCRIMINATING-FUNCTION"
   "COMPUTE-APPLICABLE-METHODS"
   "COMPUTE-APPLICABLE-METHODS-USING-CLASSES"
   "COMPUTE-EFFECTIVE-METHOD"
   "FIND-METHOD-COMBINATION"
   "MAKE-METHOD-LAMBDA"
   "EXTRACT-LAMBDA-LIST"
   "EXTRACT-SPECIALIZER-NAMES"
   "SET-FUNCALLABLE-INSTANCE-FUNCTION"
   "ADD-METHOD"
   "REMOVE-METHOD"
   "FIND-METHOD"
   ;; Dependent protocol
   "MAP-DEPENDENTS"
   "ADD-DEPENDENT"
   "REMOVE-DEPENDENT"
   "UPDATE-DEPENDENT"))

(in-package "RLISP-MOP")

;;; ---- Register *features* entries for --ext=mop ----

(defvar cl:*features* '(:ansi-cl :common-lisp :ieee-floating-point :rlisp))
(pushnew ':rlisp-mop cl:*features*)
(pushnew ':closer-mop cl:*features*)

;;; ---- Low-level Function Helpers (before NOTINLINE on funcall/apply/functionp) ----

(defun %prim-functionp (x) (cl:functionp x))
(defun %prim-apply (fn arg-list) (cl:apply fn arg-list))

(defvar *%orig-dispatch-gf* #'rlisp-clos::%dispatch-gf)
(defvar *%orig-resolve-effective-runner* #'rlisp-clos::%resolve-effective-runner)
(defvar *%resolving-gfs* nil)
(defvar *%mop-dispatch-epoch* 0)
(defvar *%orig-compute-cpl* #'compute-class-precedence-list)
(defvar *%orig-compute-default-initargs* #'compute-default-initargs)
(defvar *%orig-compute-effective-method* #'compute-effective-method)
(defvar *%orig-compute-applicable-methods* #'rlisp-clos::%compute-applicable-methods-impl)
(defvar *%orig-compute-applicable-methods-using-classes* #'compute-applicable-methods-using-classes)
(defvar *%orig-make-instance* #'rlisp-clos::%base-make-instance)
(defvar *%orig-add-method* #'rlisp-clos::%add-method-impl)
(defvar *%orig-remove-method* #'rlisp-clos::%remove-method-impl)
(defvar *%orig-find-method* #'rlisp-clos::%find-method-impl)
(defvar *%orig-slot-value-using-class* #'slot-value-using-class)
(defvar *%orig-setf-slot-value-using-class* #'(setf slot-value-using-class))
(defvar *%orig-slot-boundp-using-class* #'slot-boundp-using-class)
(defvar *%orig-slot-makunbound-using-class* #'slot-makunbound-using-class)

;;; ---- MOP State Tables ----

(defvar *%mop-initialized* t)

(defun %mop-ensure-init ()
  (unless *%mop-initialized*
    (cl::%ensure-subsys 6)))

(defvar *%dependents-table* (if (cl::%ctrl-compiled-runtime-p) nil (make-hash-table :test #'eq)))
(defvar *%class-prototypes* (if (cl::%ctrl-compiled-runtime-p) nil (make-hash-table :test #'eq)))
(defvar *%specializer-direct-methods* (if (cl::%ctrl-compiled-runtime-p) nil (make-hash-table :test #'eq)))
(defvar *%mc-metaobj-cache* (if (cl::%ctrl-compiled-runtime-p) nil (make-hash-table :test #'equal)))
(defvar *%legacy-4arg-methods* (if (cl::%ctrl-compiled-runtime-p) nil (make-hash-table :test #'eq)))
(defvar *%gf-discrim-table* (if (cl::%ctrl-compiled-runtime-p) nil (make-hash-table :test #'eq)))

(defvar *%current-gf* nil)
(defvar *%current-method* nil)

(defvar *%forward-referenced-class* nil)
(defvar *%standard-accessor-method-class* nil)
(defvar *%standard-reader-method-class* nil)
(defvar *%standard-writer-method-class* nil)

;;; ---- Funcallable-Standard-Object Support in FUNCALL / APPLY / FUNCTIONP ----

(unless rlisp-clos::*%clos-native-ok*
  (declaim (notinline cl:functionp cl:funcall cl:apply)))

(defun cl:functionp (x)
  (or (%prim-functionp x)
      (rlisp-clos::%rt-funcallable-p x)))

(defun cl:funcall (fn &rest args)
  (let ((real-fn
         (cond
           ((and (not rlisp-clos::*%clos-native-ok*)
                 (rlisp-clos::%rt-funcallable-p fn))
            (svref fn 4))
           ((symbolp fn) (fdefinition fn))
           (t fn))))
    (%prim-apply real-fn args)))

(defun cl:apply (fn arg &rest more-args)
  (let ((real-fn
         (cond
           ((and (not rlisp-clos::*%clos-native-ok*)
                 (rlisp-clos::%rt-funcallable-p fn))
            (svref fn 4))
           ((symbolp fn) (fdefinition fn))
           (t fn))))
    (if (null more-args)
        (%prim-apply real-fn arg)
        (labels ((gather (x rest)
                   (if (null rest)
                       x
                       (cons x (gather (car rest) (cdr rest))))))
          (%prim-apply real-fn (gather arg more-args))))))

(unless rlisp-clos::*%clos-native-ok*
  (cl::%clear-fmakunbound 'cl:functionp)
  (cl::%set-fdef-entry 'cl:functionp #'cl:functionp)
  (cl::%clear-fmakunbound 'cl:funcall)
  (cl::%set-fdef-entry 'cl:funcall #'cl:funcall)
  (cl::%clear-fmakunbound 'cl:apply)
  (cl::%set-fdef-entry 'cl:apply #'cl:apply))

;;; ---- Mark Existing Methods as Legacy 4-arg & Populate Specializer Index ----

(defun %record-existing-clos-state ()
  (dolist (gf rlisp-clos::*%all-gfs*)
    ;; Update existing GF funcallable-fn to invoke *%orig-dispatch-gf* directly
    ;; so upgrading %dispatch-gf never creates a circular call.
    (let ((g gf))
      (rlisp-clos::%rt-set-funcallable-fn
       g
       (lambda (&rest args) (%prim-apply *%orig-dispatch-gf* (list g args)))))
    (dolist (m (rlisp-clos::%gf-methods gf))
      (setf (gethash m *%legacy-4arg-methods*) t)
      (dolist (sp (rlisp-clos::%m-specializers m))
        (let ((cur (gethash sp *%specializer-direct-methods*)))
          (unless (rlisp-clos::%memq m cur)
            (setf (gethash sp *%specializer-direct-methods*) (cons m cur)))))))
  ;; Repair any bootstrap class whose wrapper lacks its effective instance slots
  ;; (e.g., funcallable-standard-class whose clos.lisp wrapper had 0 slot-names).
  (maphash (lambda (cname cls)
             (declare (ignore cname))
             (when (and (rlisp-clos::%cls-finalized-p cls)
                        (rlisp-clos::%cls-wrapper cls))
               (let* ((w (rlisp-clos::%cls-wrapper cls))
                      (inst-names (rlisp-clos::%instance-slot-names-of
                                   (rlisp-clos::%cls-effective-slots cls))))
                 (when (and inst-names
                            (< (length (rlisp-clos::%rt-wrapper-slot-names w))
                               (length inst-names)))
                   (rlisp-clos::%set-cls-wrapper
                    cls
                    (rlisp-clos::%rt-make-wrapper
                     cls (rlisp-clos::%cls-name cls) inst-names nil))))))
           rlisp-clos::*%class-table*))

;;; ---- Fast-path SUBCLASSP & SUBTYPEP Hook for AMOP Classes ----

(let ((orig-subclassp #'rlisp-clos::subclassp))
  (defun rlisp-clos::subclassp (c1 c2)
    (and c1 c2
         (or (eq c1 c2)
             (if (rlisp-clos::%cls-finalized-p c1)
                 (if (rlisp-clos::%memq c2 (rlisp-clos::%cls-cpl c1)) t nil)
                 (%prim-apply orig-subclassp (list c1 c2)))))))

(let ((orig-st-hook cl::*%subtypep-ext-hook*))
  (setq cl::*%subtypep-ext-hook*
        (lambda (t1 t2 env)
          (let ((res (and orig-st-hook (%prim-apply orig-st-hook (list t1 t2 env)))))
            (if (and res (car res))
                res
                (if rlisp-clos::*%clos-initialized*
                    (let ((c1 (and (symbolp t1) (cl:find-class t1 nil)))
                          (c2 (and (symbolp t2) (cl:find-class t2 nil))))
                      (if (and c1 c2)
                          (cons (if (rlisp-clos::subclassp c1 c2) t nil) t)
                          res))
                    res))))))

;;; ---- Define New AMOP Metaobject Classes ----

(defun %mop-init-classes ()
  (defclass forward-referenced-class (class) ())

  (defclass standard-accessor-method (standard-method)
    ((slot-definition
      :initarg :slot-definition
      :initform nil)))

  (defclass standard-reader-method (standard-accessor-method) ())
  (defclass standard-writer-method (standard-accessor-method) ())

  (setq *%forward-referenced-class* (find-class 'forward-referenced-class))
  (setq *%standard-accessor-method-class* (find-class 'standard-accessor-method))
  (setq *%standard-reader-method-class* (find-class 'standard-reader-method))
  (setq *%standard-writer-method-class* (find-class 'standard-writer-method)))

;;; ---- Upgrade Method Invocation, Next-Method, and GF Dispatch ----

(defun rlisp-clos::%invoke-method-obj (gf method-obj args next-methods)
  (cond
    ((rlisp-clos::%synth-method-p method-obj)
     (%prim-apply (svref method-obj 1) (list gf method-obj args next-methods)))
    ((or (not *%mop-initialized*)
         (gethash method-obj *%legacy-4arg-methods*))
     (%prim-apply (rlisp-clos::%m-function method-obj) (list gf method-obj args next-methods)))
    (t
     (let ((*%current-gf* gf)
           (*%current-method* method-obj))
       (%prim-apply (rlisp-clos::%m-function method-obj) (list args next-methods))))))

(defun rlisp-clos::%invoke-next-method-dyn (orig-args cnm-args next-methods)
  (rlisp-clos::%invoke-next-method *%current-gf* *%current-method* orig-args cnm-args next-methods))

(defun %make-fast-em-runner (gf applicable em-form)
  (if (and applicable
           em-form
           (consp em-form)
           (eq (car em-form) 'cl:call-method)
           (consp (cdr em-form))
           (or (null (cddr em-form)) (null (caddr em-form)))
           (not (rlisp-clos::%gf-key-p gf))
           (not (rlisp-clos::%synth-method-p (cadr em-form)))
           (null (rlisp-clos::%m-keywords (cadr em-form))))
      (let* ((m (cadr em-form))
             (fn (rlisp-clos::%m-function m)))
        (if (or (not *%mop-initialized*) (gethash m *%legacy-4arg-methods*))
            (lambda (&rest call-args)
              (%prim-apply fn (list gf m call-args nil)))
            (lambda (&rest call-args)
              (let ((*%current-gf* gf)
                    (*%current-method* m))
                (%prim-apply fn (list call-args nil))))))
      (if (or (null applicable) (null em-form))
          (lambda (&rest call-args)
            (apply #'cl:no-applicable-method gf call-args))
          (lambda (&rest call-args)
            (rlisp-clos::%validate-gf-call-keywords gf applicable call-args)
            (rlisp-clos::%eval-em-form em-form nil gf call-args)))))

(defun %resolve-effective-runner-ex (gf args)
  (setq rlisp-clos::*%clos-has-cached-pic* t)
  (if (rlisp-clos::%memq gf *%resolving-gfs*)
      (let* ((applicable (%prim-apply *%orig-compute-applicable-methods* (list gf args)))
             (mc (rlisp-clos::%gf-mc gf))
             (mc-spec (if (consp mc) mc (cons (%mc-name-of mc) (%mc-options-of mc)))))
        (if (null applicable)
            (values (lambda (&rest call-args)
                      (apply #'cl:no-applicable-method gf call-args))
                    nil)
            (let ((em-form (%prim-apply *%orig-compute-effective-method* (list gf mc-spec applicable))))
              (values (%make-fast-em-runner gf applicable em-form) nil))))
      (let ((*%resolving-gfs* (cons gf *%resolving-gfs*)))
        (let* ((req (rlisp-clos::%gf-req-count gf))
               (cacheable nil)
               (applicable
                (if (and (> req 0) (>= (length args) req))
                    (let ((arg-classes nil)
                          (cur args)
                          (i 0))
                      (tagbody
                       lp
                         (when (< i req)
                           (push (cl:class-of (car cur)) arg-classes)
                           (setq cur (cdr cur))
                           (setq i (1+ i))
                           (go lp)))
                      (multiple-value-bind (meths ok-p)
                          (compute-applicable-methods-using-classes gf (nreverse arg-classes))
                        (if ok-p
                            (progn (setq cacheable t) meths)
                            (cl:compute-applicable-methods gf args))))
                    (cl:compute-applicable-methods gf args))))
          (if (null applicable)
              (values (lambda (&rest call-args)
                        (apply #'cl:no-applicable-method gf call-args))
                      cacheable)
              (let ((em-form (compute-effective-method
                              gf
                              (generic-function-method-combination gf)
                              applicable)))
                (values (%make-fast-em-runner gf applicable em-form) cacheable)))))))

(defun rlisp-clos::%resolve-effective-runner (gf args)
  (if (not *%mop-initialized*)
      (%prim-apply *%orig-resolve-effective-runner* (list gf args))
      (multiple-value-bind (runner cacheable)
          (%resolve-effective-runner-ex gf args)
        (declare (ignore cacheable))
        runner)))

(defun %make-standard-df (gf)
  (let ((req (rlisp-clos::%gf-req-count gf)))
    (cond
      ((<= req 0)
       (lambda (&rest args) (%prim-apply *%orig-dispatch-gf* (list gf args))))
      ((= req 1)
       (let ((cache nil)
             (epoch *%mop-dispatch-epoch*))
         (lambda (&rest args)
           (if (null args)
               (%prim-apply *%orig-dispatch-gf* (list gf args))
               (progn
                 (unless cache
                   (setq cache (make-hash-table :test #'eq)))
                 (unless (= epoch *%mop-dispatch-epoch*)
                   (clrhash cache)
                   (setq epoch *%mop-dispatch-epoch*))
                 (let* ((c0 (cl:class-of (car args)))
                        (runner (gethash c0 cache)))
                   (if runner
                       (%prim-apply runner args)
                       (multiple-value-bind (new-r ok) (%resolve-effective-runner-ex gf args)
                         (when ok (setf (gethash c0 cache) new-r))
                         (%prim-apply new-r args)))))))))
      ((= req 2)
       (let ((cache nil)
             (epoch *%mop-dispatch-epoch*))
         (lambda (&rest args)
           (if (null (cdr args))
               (%prim-apply *%orig-dispatch-gf* (list gf args))
               (progn
                 (unless cache
                   (setq cache (make-hash-table :test #'eq)))
                 (unless (= epoch *%mop-dispatch-epoch*)
                   (clrhash cache)
                   (setq epoch *%mop-dispatch-epoch*))
                 (let* ((c0 (cl:class-of (car args)))
                        (c1 (cl:class-of (cadr args)))
                        (t1 (gethash c0 cache))
                        (runner (and t1 (gethash c1 t1))))
                   (if runner
                       (%prim-apply runner args)
                       (multiple-value-bind (new-r ok) (%resolve-effective-runner-ex gf args)
                         (when ok
                           (unless t1
                             (setq t1 (make-hash-table :test #'eq))
                             (setf (gethash c0 cache) t1))
                           (setf (gethash c1 t1) new-r))
                         (%prim-apply new-r args)))))))))
      ((= req 3)
       (let ((cache nil)
             (epoch *%mop-dispatch-epoch*))
         (lambda (&rest args)
           (if (null (cddr args))
               (%prim-apply *%orig-dispatch-gf* (list gf args))
               (progn
                 (unless cache
                   (setq cache (make-hash-table :test #'eq)))
                 (unless (= epoch *%mop-dispatch-epoch*)
                   (clrhash cache)
                   (setq epoch *%mop-dispatch-epoch*))
                 (let* ((c0 (cl:class-of (car args)))
                        (c1 (cl:class-of (cadr args)))
                        (c2 (cl:class-of (caddr args)))
                        (t1 (gethash c0 cache))
                        (t2 (and t1 (gethash c1 t1)))
                        (runner (and t2 (gethash c2 t2))))
                   (if runner
                       (%prim-apply runner args)
                       (multiple-value-bind (new-r ok) (%resolve-effective-runner-ex gf args)
                         (when ok
                           (unless t1
                             (setq t1 (make-hash-table :test #'eq))
                             (setf (gethash c0 cache) t1))
                           (unless t2
                             (setq t2 (make-hash-table :test #'eq))
                             (setf (gethash c1 t1) t2))
                           (setf (gethash c2 t2) new-r))
                         (%prim-apply new-r args)))))))))
      ((= req 4)
       (let ((cache nil)
             (epoch *%mop-dispatch-epoch*))
         (lambda (&rest args)
           (if (null (cdddr args))
               (%prim-apply *%orig-dispatch-gf* (list gf args))
               (progn
                 (unless cache
                   (setq cache (make-hash-table :test #'eq)))
                 (unless (= epoch *%mop-dispatch-epoch*)
                   (clrhash cache)
                   (setq epoch *%mop-dispatch-epoch*))
                 (let* ((c0 (cl:class-of (car args)))
                        (c1 (cl:class-of (cadr args)))
                        (c2 (cl:class-of (caddr args)))
                        (c3 (cl:class-of (cadddr args)))
                        (t1 (gethash c0 cache))
                        (t2 (and t1 (gethash c1 t1)))
                        (t3 (and t2 (gethash c2 t2)))
                        (runner (and t3 (gethash c3 t3))))
                   (if runner
                       (%prim-apply runner args)
                       (multiple-value-bind (new-r ok) (%resolve-effective-runner-ex gf args)
                         (when ok
                           (unless t1
                             (setq t1 (make-hash-table :test #'eq))
                             (setf (gethash c0 cache) t1))
                           (unless t2
                             (setq t2 (make-hash-table :test #'eq))
                             (setf (gethash c1 t1) t2))
                           (unless t3
                             (setq t3 (make-hash-table :test #'eq))
                             (setf (gethash c2 t2) t3))
                           (setf (gethash c3 t3) new-r))
                         (%prim-apply new-r args)))))))))
      (t
       (let ((cache nil)
             (epoch *%mop-dispatch-epoch*))
         (lambda (&rest args)
           (if (< (length args) req)
               (%prim-apply *%orig-dispatch-gf* (list gf args))
               (progn
                 (unless cache
                   (setq cache (make-hash-table :test #'equal)))
                 (unless (= epoch *%mop-dispatch-epoch*)
                   (clrhash cache)
                   (setq epoch *%mop-dispatch-epoch*))
                 (let ((key nil) (cur args) (i 0))
                   (tagbody lp
                     (when (< i req)
                       (push (cl:class-of (car cur)) key)
                       (setq cur (cdr cur))
                       (setq i (1+ i))
                       (go lp)))
                   (setq key (nreverse key))
                   (let ((runner (gethash key cache)))
                     (if runner
                         (%prim-apply runner args)
                         (multiple-value-bind (new-r ok) (%resolve-effective-runner-ex gf args)
                           (when ok (setf (gethash key cache) new-r))
                           (%prim-apply new-r args)))))))))))))

(defun rlisp-clos::%dispatch-gf (gf args)
  (let ((df (if rlisp-clos::*%clos-native-ok*
                (and *%gf-discrim-table* (gethash gf *%gf-discrim-table*))
                (and (simple-vector-p gf) (svref gf 4)))))
    (if df
        (%prim-apply df args)
        (%prim-apply *%orig-dispatch-gf* (list gf args)))))

(defun set-funcallable-instance-function (funcallable-instance function)
  (%mop-ensure-init)
  (unless (rlisp-clos::%rt-instance-p funcallable-instance)
    (rlisp-clos::%err "set-funcallable-instance-function: expected CLOS instance" funcallable-instance))
  (unless (subclassp (cl:class-of funcallable-instance) rlisp-clos::*%funcallable-standard-object-class*)
    (rlisp-clos::%err "set-funcallable-instance-function: instance is not a funcallable-standard-object" funcallable-instance))
  (unless (cl:functionp function)
    (rlisp-clos::%err "set-funcallable-instance-function: expected function" function))
  (setf (gethash funcallable-instance *%gf-discrim-table*) function)
  (rlisp-clos::%rt-set-funcallable-fn funcallable-instance function))

;;; ---- Atomic MOP Generic Function Constructor (Zero Bootstrap Gaps) ----

(defun %parse-gf-ll-info (ll)
  (rlisp-clos::%parse-gf-lambda-list ll))

(defun %make-mop-method (gf-name quals ord-ll specs keywords aok-p fn)
  (let* ((m-cls rlisp-clos::*%standard-method-class*)
         (w (rlisp-clos::%cls-wrapper m-cls))
         (m (rlisp-clos::%rt-make-instance w 8 nil)))
    (declare (ignore gf-name))
    (rlisp-clos::%set-m-gf m nil)
    (rlisp-clos::%set-m-qualifiers m quals)
    (rlisp-clos::%set-m-lambda-list m ord-ll)
    (rlisp-clos::%set-m-specializers m specs)
    (rlisp-clos::%set-m-function m fn)
    (rlisp-clos::%set-m-keywords m keywords)
    (rlisp-clos::%set-m-allow-other-p m aok-p)
    (rlisp-clos::%set-m-doc m nil)
    m))

(defun %atomic-install-gf-pre (name lambda-list req-n opt-n rest-p key-p key-names aok-p apo-idx method-specs)
  (let* ((gf-cls rlisp-clos::*%standard-generic-function-class*)
         (w (rlisp-clos::%cls-wrapper gf-cls))
         (gf (rlisp-clos::%rt-make-instance w 17 nil)))
    (rlisp-clos::%set-gf-name gf name)
    (rlisp-clos::%set-gf-lambda-list gf lambda-list)
    (rlisp-clos::%set-gf-req-count gf req-n)
    (rlisp-clos::%set-gf-opt-count gf opt-n)
    (rlisp-clos::%set-gf-rest-p gf rest-p)
    (rlisp-clos::%set-gf-key-p gf key-p)
    (rlisp-clos::%set-gf-key-names gf key-names)
    (rlisp-clos::%set-gf-allow-other-p gf aok-p)
    (rlisp-clos::%set-gf-apo gf apo-idx)
    (rlisp-clos::%set-gf-mc gf '(standard))
    (rlisp-clos::%set-gf-method-class gf rlisp-clos::*%standard-method-class*)
    (rlisp-clos::%set-gf-methods gf nil)
    (rlisp-clos::%set-gf-defgeneric-methods gf nil)
    (rlisp-clos::%set-gf-decls gf nil)
    (rlisp-clos::%set-gf-doc gf nil)
    (rlisp-clos::%set-gf-pic4
     gf
     (if (> req-n 0)
         (rlisp-clos::%rt-make-pic4
          req-n
          (lambda (a) (rlisp-clos::%resolve-effective-runner gf a)))
         nil))
    (let ((mlist nil))
      (dolist (ms method-specs)
        (let* ((quals (car ms))
               (ord-ll (cadr ms))
               (specs (caddr ms))
               (kws (cadddr ms))
               (m-aok (car (cddddr ms)))
               (fn (cadr (cddddr ms)))
               (m (%make-mop-method name quals ord-ll specs kws m-aok fn)))
          (push m mlist)
          (rlisp-clos::%set-m-gf m gf)
          (dolist (sp specs)
            (let ((cur (gethash sp *%specializer-direct-methods*)))
              (unless (rlisp-clos::%memq m cur)
                (setf (gethash sp *%specializer-direct-methods*) (cons m cur)))))))
      (rlisp-clos::%set-gf-methods gf (nreverse mlist)))
    (let ((df (lambda (&rest args) (%prim-apply *%orig-dispatch-gf* (list gf args)))))
      (setf (gethash gf *%gf-discrim-table*) df)
      (rlisp-clos::%rt-set-funcallable-fn gf df))
    (push gf rlisp-clos::*%all-gfs*)
    (setf (gethash name rlisp-clos::*%gf-table*) gf)
    (rlisp-clos::%install-gf-fdef name gf)
    gf))

(defun %atomic-install-gf-impl (name lambda-list method-specs)
  (let* ((parsed (%parse-gf-ll-info lambda-list))
         (req-vars (getf parsed ':req-vars))
         (req-n (length req-vars))
         (opt-n (getf parsed ':opt-count))
         (rest-p (getf parsed ':rest-p))
         (key-p (getf parsed ':key-p))
         (key-names (getf parsed ':key-names))
         (aok-p (getf parsed ':allow-other-keys-p))
         (apo-idx (rlisp-clos::%compute-apo-indices req-vars nil)))
    (%atomic-install-gf-pre name lambda-list req-n opt-n rest-p key-p key-names aok-p apo-idx method-specs)))

(defmacro %atomic-install-gf (name-form ll-form method-specs-expr)
  (let ((name (if (and (consp name-form) (eq (car name-form) 'quote))
                  (cadr name-form)
                  name-form)))
    (if (and (consp ll-form) (eq (car ll-form) 'quote) (consp (cdr ll-form)) (null (cddr ll-form)))
        (let* ((ll (cadr ll-form))
               (parsed (rlisp-clos::%parse-gf-lambda-list ll))
               (req-vars (getf parsed ':req-vars))
               (req-n (length req-vars))
               (opt-n (getf parsed ':opt-count))
               (rest-p (getf parsed ':rest-p))
               (key-p (getf parsed ':key-p))
               (key-names (getf parsed ':key-names))
               (aok-p (getf parsed ':allow-other-keys-p))
               (apo-idx (rlisp-clos::%compute-apo-indices req-vars nil)))
          `(progn
             ,(rlisp-clos::%make-gf-static-defun name)
             (%atomic-install-gf-pre ,name-form ,ll-form ,req-n ,opt-n ',rest-p ',key-p ',key-names ',aok-p ',apo-idx ,method-specs-expr)))
        `(progn
           ,(rlisp-clos::%make-gf-static-defun name)
           (%atomic-install-gf-impl ,name-form ,ll-form ,method-specs-expr)))))

(defun %m-spec (quals ord-ll specs fn &optional kws aok)
  (list quals ord-ll specs kws aok fn))

;;; ---- Forward-Referenced & Superclass Helpers ----

(defun %has-forward-referenced-ancestor-p (class)
  (let ((visited nil)
        (queue (list class))
        (found nil))
    (tagbody
     lp
       (when (and (null found) queue)
         (let ((cur (pop queue)))
           (unless (rlisp-clos::%memq cur visited)
             (push cur visited)
             (if (eq (cl:class-of cur) *%forward-referenced-class*)
                 (setq found t)
                 (dolist (sup (rlisp-clos::%cls-direct-supers cur))
                   (push sup queue)))))
         (go lp)))
    found))

(defun %make-forward-referenced-class (name)
  (or (cl:find-class name nil)
      (let ((cls (funcall *%orig-make-instance* *%forward-referenced-class*
                          :name name
                          :direct-superclasses nil)))
        (rlisp-clos::%set-cls-wrapper cls (rlisp-clos::%rt-make-wrapper cls name nil nil))
        (rlisp-clos::%set-cls-finalized-p cls nil)
        (setf (gethash name rlisp-clos::*%class-table*) cls)
        cls)))

(defun %resolve-superclass-designator (s)
  (cond
    ((class-p s) s)
    ((symbolp s)
     (or (cl:find-class s nil)
         (%make-forward-referenced-class s)))
    (t (rlisp-clos::%err "ensure-class: invalid superclass" s))))

(defun %ensure-list-of-dsds (class raw-direct-slots)
  (mapcar
   (lambda (spec)
     (if (and (rlisp-clos::%rt-instance-p spec)
              (subclassp (cl:class-of spec) rlisp-clos::*%direct-slot-definition-class*))
         spec
         (let* ((dsd-cls (apply #'direct-slot-definition-class class spec))
                (cleaned (let ((cur spec) (acc nil))
                           (tagbody
                            lp
                              (when (consp cur)
                                (push (car cur) acc)
                                (push (cadr cur) acc)
                                (setq cur (cddr cur))
                                (go lp)))
                           (nreverse acc))))
           (apply #'cl:make-instance dsd-cls cleaned))))
   raw-direct-slots))

(defun %extract-extra-initargs (plist excluded-keys)
  (let ((cur plist)
        (acc nil))
    (tagbody
     lp
       (when (consp cur)
         (let ((k (car cur))
               (v (cadr cur)))
           (unless (rlisp-clos::%memq k excluded-keys)
             (push k acc)
             (push v acc)))
         (setq cur (cddr cur))
         (go lp)))
    (nreverse acc)))

;;; ---- Method Combination Metaobject Helpers ----

(defun %ensure-mc-metaobj (mc-name mc-options)
  (let ((key (cons mc-name mc-options)))
    (or (gethash key *%mc-metaobj-cache*)
        (let* ((mc-cls rlisp-clos::*%method-combination-class*)
               (w (rlisp-clos::%cls-wrapper mc-cls))
               (mc (rlisp-clos::%rt-make-instance w (length (rlisp-clos::%rt-wrapper-slot-names w)) nil)))
          (setf (standard-instance-access mc 0) mc-name)
          (setf (standard-instance-access mc 1) mc-options)
          (setf (gethash key *%mc-metaobj-cache*) mc)
          mc))))

(defun %mc-name-of (mc)
  (cond
    ((and (rlisp-clos::%rt-instance-p mc)
          (subclassp (cl:class-of mc) rlisp-clos::*%method-combination-class*))
     (rlisp-clos::%rt-slot-ref-or mc 0 'standard))
    ((consp mc) (car mc))
    ((symbolp mc) mc)
    (t 'standard)))

(defun %mc-options-of (mc)
  (cond
    ((and (rlisp-clos::%rt-instance-p mc)
          (subclassp (cl:class-of mc) rlisp-clos::*%method-combination-class*))
     (rlisp-clos::%rt-slot-ref-or mc 1 nil))
    ((consp mc) (cdr mc))
    (t nil)))

;;; ---- 1. Install Dependent Protocol GFs ----

(defvar *%class-t* nil)
(defvar *%class-fn* nil)
(defvar *%class-sym* nil)
(defvar *%class-null* nil)
(defvar *%class-metaobj* nil)
(defvar *%class-spec* nil)
(defvar *%class-eql-spec* nil)
(defvar *%class-cls* nil)
(defvar *%class-std-cls* nil)
(defvar *%class-fsc* nil)
(defvar *%class-std-obj* nil)
(defvar *%class-fso* nil)
(defvar *%class-sd* nil)
(defvar *%class-dsd* nil)
(defvar *%class-esd* nil)
(defvar *%class-gf* nil)
(defvar *%class-sgf* nil)
(defvar *%class-meth* nil)
(defvar *%class-smeth* nil)
(defvar *%class-mc* nil)

(defun %mop-init-gfs-1 ()
  (%atomic-install-gf
   'add-dependent '(metaobject dependent)
 (list
  (%m-spec nil '(metaobject dependent) (list *%class-metaobj* *%class-t*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (let* ((mo (car args))
                    (dep (cadr args))
                    (cur (gethash mo *%dependents-table*)))
               (unless (rlisp-clos::%memq dep cur)
                 (setf (gethash mo *%dependents-table*) (cons dep cur)))
               dep)))
  (%m-spec nil '(metaobject dependent) (list *%class-fn* *%class-t*)
           (lambda (args next-methods)
             (let ((gf (rlisp-clos::%resolve-gf (car args))))
               (if gf
                   (add-dependent gf (cadr args))
                   (rlisp-clos::%invoke-next-method-dyn args nil next-methods)))))))

(%atomic-install-gf
 'remove-dependent '(metaobject dependent)
 (list
  (%m-spec nil '(metaobject dependent) (list *%class-metaobj* *%class-t*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (let* ((mo (car args))
                    (dep (cadr args))
                    (cur (gethash mo *%dependents-table*)))
               (setf (gethash mo *%dependents-table*) (remove dep cur :test #'eq))
               mo)))
  (%m-spec nil '(metaobject dependent) (list *%class-fn* *%class-t*)
           (lambda (args next-methods)
             (let ((gf (rlisp-clos::%resolve-gf (car args))))
               (if gf
                   (remove-dependent gf (cadr args))
                   (rlisp-clos::%invoke-next-method-dyn args nil next-methods)))))))

(%atomic-install-gf
 'map-dependents '(metaobject function)
 (list
  (%m-spec nil '(metaobject function) (list *%class-metaobj* *%class-t*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (let ((mo (car args))
                   (fn (cadr args)))
               (dolist (dep (copy-list (gethash mo *%dependents-table*)))
                 (funcall fn dep))
               nil)))
  (%m-spec nil '(metaobject function) (list *%class-fn* *%class-t*)
           (lambda (args next-methods)
             (let ((gf (rlisp-clos::%resolve-gf (car args))))
               (if gf
                   (map-dependents gf (cadr args))
                   (rlisp-clos::%invoke-next-method-dyn args nil next-methods)))))))

(%atomic-install-gf
 'update-dependent '(metaobject dependent &rest initargs)
 (list
  (%m-spec nil '(metaobject dependent &rest initargs) (list *%class-t* *%class-t*)
           (lambda (args next-methods)
             (declare (ignore args next-methods))
             nil))))

;;; ---- 2. Install Specializer & Direct-Method GFs ----

(%atomic-install-gf
 'eql-specializer-object '(specializer)
 (list
  (%m-spec nil '(specializer) (list *%class-eql-spec*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (rlisp-clos::%rt-slot-ref-or (car args) 0 nil)))))

(%atomic-install-gf
 'add-direct-method '(specializer method)
 (list
  (%m-spec nil '(specializer method) (list *%class-spec* *%class-meth*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (let* ((sp (car args))
                    (m (cadr args))
                    (cur (gethash sp *%specializer-direct-methods*)))
               (unless (rlisp-clos::%memq m cur)
                 (setf (gethash sp *%specializer-direct-methods*) (cons m cur)))
               m)))))

(%atomic-install-gf
 'remove-direct-method '(specializer method)
 (list
  (%m-spec nil '(specializer method) (list *%class-spec* *%class-meth*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (let* ((sp (car args))
                    (m (cadr args))
                    (cur (gethash sp *%specializer-direct-methods*)))
               (setf (gethash sp *%specializer-direct-methods*) (remove m cur :test #'eq))
               m)))))

(%atomic-install-gf
 'specializer-direct-methods '(specializer)
 (list
  (%m-spec nil '(specializer) (list *%class-spec*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (copy-list (gethash (car args) *%specializer-direct-methods*))))))

(%atomic-install-gf
 'specializer-direct-generic-functions '(specializer)
 (list
  (%m-spec nil '(specializer) (list *%class-spec*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (let ((gfs nil))
               (dolist (m (specializer-direct-methods (car args)))
                 (let ((gf (method-generic-function m)))
                   (when (and gf (not (rlisp-clos::%memq gf gfs)))
                     (push gf gfs))))
               (nreverse gfs))))))

;;; ---- 3. Install Class Introspection Readers & Lifecycle GFs ----

(%atomic-install-gf
 'cl:class-name '(class)
 (list
  (%m-spec nil '(class) (list *%class-cls*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (rlisp-clos::%cls-name (car args))))))

(%atomic-install-gf
 '(setf cl:class-name) '(new-value class)
 (list
  (%m-spec nil '(new-value class) (list *%class-t* *%class-cls*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (let ((new-v (car args))
                   (cls (cadr args)))
               (rlisp-clos::%set-cls-name cls new-v)
               (map-dependents cls (lambda (dep) (update-dependent cls dep :name new-v)))
               new-v)))))

(%atomic-install-gf
 'class-direct-superclasses '(class)
 (list
  (%m-spec nil '(class) (list *%class-cls*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (copy-list (rlisp-clos::%cls-direct-supers (car args)))))))

(%atomic-install-gf
 'class-direct-subclasses '(class)
 (list
  (%m-spec nil '(class) (list *%class-cls*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (copy-list (rlisp-clos::%cls-direct-subs (car args)))))))

(%atomic-install-gf
 'class-direct-slots '(class)
 (list
  (%m-spec nil '(class) (list *%class-cls*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (copy-list (rlisp-clos::%cls-direct-slots (car args)))))))

(%atomic-install-gf
 'class-direct-default-initargs '(class)
 (list
  (%m-spec nil '(class) (list *%class-cls*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (copy-list (rlisp-clos::%cls-direct-default-initargs (car args)))))))

(%atomic-install-gf
 'class-finalized-p '(class)
 (list
  (%m-spec nil '(class) (list *%class-cls*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (if (rlisp-clos::%cls-finalized-p (car args)) t nil)))))

(%atomic-install-gf
 'class-precedence-list '(class)
 (list
  (%m-spec nil '(class) (list *%class-cls*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (let ((cls (car args)))
               (unless (rlisp-clos::%cls-finalized-p cls)
                 (finalize-inheritance cls))
               (copy-list (rlisp-clos::%cls-cpl cls)))))))

(%atomic-install-gf
 'class-slots '(class)
 (list
  (%m-spec nil '(class) (list *%class-cls*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (let ((cls (car args)))
               (unless (rlisp-clos::%cls-finalized-p cls)
                 (finalize-inheritance cls))
               (copy-list (rlisp-clos::%cls-effective-slots cls)))))))

(%atomic-install-gf
 'class-default-initargs '(class)
 (list
  (%m-spec nil '(class) (list *%class-cls*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (let ((cls (car args)))
               (unless (rlisp-clos::%cls-finalized-p cls)
                 (finalize-inheritance cls))
               (copy-list (rlisp-clos::%cls-default-initargs cls)))))))

(%atomic-install-gf
 'add-direct-subclass '(superclass subclass)
 (list
  (%m-spec nil '(superclass subclass) (list *%class-cls* *%class-cls*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (let* ((sup (car args))
                    (sub (cadr args))
                    (subs (rlisp-clos::%cls-direct-subs sup)))
               (unless (rlisp-clos::%memq sub subs)
                 (rlisp-clos::%set-cls-direct-subs sup (cons sub subs)))
               sub)))))

(%atomic-install-gf
 'remove-direct-subclass '(superclass subclass)
 (list
  (%m-spec nil '(superclass subclass) (list *%class-cls* *%class-cls*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (let ((sup (car args))
                   (sub (cadr args)))
               (rlisp-clos::%set-cls-direct-subs
                sup
                (remove sub (rlisp-clos::%cls-direct-subs sup) :test #'eq))
               sup)))))

(%atomic-install-gf
 'compute-class-precedence-list '(class)
 (list
  (%m-spec nil '(class) (list *%class-cls*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (funcall *%orig-compute-cpl* (car args))))))

(%atomic-install-gf
 'compute-default-initargs '(class)
 (list
  (%m-spec nil '(class) (list *%class-cls*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (funcall *%orig-compute-default-initargs* (car args))))))

(%atomic-install-gf
 'direct-slot-definition-class '(class &rest initargs)
 (list
  (%m-spec nil '(class &rest initargs) (list *%class-std-cls*)
           (lambda (args next-methods)
             (declare (ignore args next-methods))
             rlisp-clos::*%standard-direct-slot-definition-class*))
  (%m-spec nil '(class &rest initargs) (list *%class-fsc*)
           (lambda (args next-methods)
             (declare (ignore args next-methods))
             rlisp-clos::*%standard-direct-slot-definition-class*))
  (%m-spec nil '(class &rest initargs) (list *%class-cls*)
           (lambda (args next-methods)
             (declare (ignore args next-methods))
             rlisp-clos::*%standard-direct-slot-definition-class*))))

(%atomic-install-gf
 'effective-slot-definition-class '(class &rest initargs)
 (list
  (%m-spec nil '(class &rest initargs) (list *%class-std-cls*)
           (lambda (args next-methods)
             (declare (ignore args next-methods))
             rlisp-clos::*%standard-effective-slot-definition-class*))
  (%m-spec nil '(class &rest initargs) (list *%class-fsc*)
           (lambda (args next-methods)
             (declare (ignore args next-methods))
             rlisp-clos::*%standard-effective-slot-definition-class*))
  (%m-spec nil '(class &rest initargs) (list *%class-cls*)
           (lambda (args next-methods)
             (declare (ignore args next-methods))
             rlisp-clos::*%standard-effective-slot-definition-class*))))

(%atomic-install-gf
 'compute-effective-slot-definition '(class name direct-slot-definitions)
 (list
  (%m-spec nil '(class name direct-slot-definitions) (list *%class-cls* *%class-t* *%class-t*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (let* ((class (car args))
                    (name (cadr args))
                    (direct-slots (caddr args))
                    (first-sd (car direct-slots))
                    (alloc (slot-definition-allocation first-sd))
                    (initform nil)
                    (initfn nil)
                    (found-init nil)
                    (initargs nil)
                    (types nil)
                    (doc nil))
               (dolist (sd direct-slots)
                 (when (and (not found-init) (slot-definition-initfunction sd))
                   (setq found-init t)
                   (setq initform (slot-definition-initform sd))
                   (setq initfn (slot-definition-initfunction sd)))
                 (dolist (ia (slot-definition-initargs sd))
                   (unless (rlisp-clos::%memq ia initargs)
                     (push ia initargs)))
                 (let ((ty (slot-definition-type sd)))
                   (unless (eq ty t)
                     (push ty types)))
                 (when (and (null doc) (slot-definition-documentation sd))
                   (setq doc (slot-definition-documentation sd))))
               (setq initargs (nreverse initargs))
               (setq types (nreverse types))
               (let* ((merged-type
                       (cond ((null types) t)
                             ((null (cdr types)) (car types))
                             (t (cons 'and types))))
                      (esd-initargs
                       (list ':name name
                             ':initform initform
                             ':initfunction initfn
                             ':initargs initargs
                             ':allocation alloc
                             ':type merged-type
                             ':documentation doc))
                      (esd-cls (apply #'effective-slot-definition-class class esd-initargs)))
                 (apply #'cl:make-instance esd-cls esd-initargs))))))))

(defun %assign-slot-locations (class esds)
  (let ((inst-idx 0)
        (shared-alist nil)
        (own-direct (rlisp-clos::%cls-direct-slots class)))
    (dolist (esd esds)
      (let ((alloc (rlisp-clos::%sd-alloc esd))
            (nm (rlisp-clos::%sd-name esd)))
        (cond
          ((eq alloc ':instance)
           (rlisp-clos::%set-sd-location esd inst-idx)
           (setq inst-idx (1+ inst-idx)))
          ((eq alloc ':class)
           (let ((has-own nil))
             (dolist (d own-direct)
               (when (eq (rlisp-clos::%sd-name d) nm) (setq has-own t) (return)))
             (let ((cell
                    (if has-own
                        (let ((existing (rlisp-clos::%assq nm (rlisp-clos::%cls-shared-slots class))))
                          (if existing
                              existing
                              (let ((val (if (rlisp-clos::%sd-initfn esd)
                                             (funcall (rlisp-clos::%sd-initfn esd))
                                             rlisp-clos::*%unbound-sentinel*)))
                                (cons nm val))))
                        (or (rlisp-clos::%find-inherited-class-slot-cell class nm)
                            (let ((val (if (rlisp-clos::%sd-initfn esd)
                                           (funcall (rlisp-clos::%sd-initfn esd))
                                           rlisp-clos::*%unbound-sentinel*)))
                              (cons nm val))))))
               (push cell shared-alist)
               (rlisp-clos::%set-sd-location esd cell))))
          (t nil))))
    (rlisp-clos::%set-cls-shared-slots class (nreverse shared-alist))
    esds))

(defun %default-compute-slots-list (class)
  (let* ((cpl (rlisp-clos::%cls-cpl class))
         (rev-cpl (reverse cpl))
         (slot-order nil)
         (grouped nil))
    (dolist (c rev-cpl)
      (dolist (dsd (rlisp-clos::%cls-direct-slots c))
        (let ((nm (rlisp-clos::%sd-name dsd)))
          (unless (rlisp-clos::%memq nm slot-order)
            (push nm slot-order)))))
    (setq slot-order (nreverse slot-order))
    (dolist (nm slot-order)
      (let ((dsds nil))
        (dolist (c cpl)
          (dolist (dsd (rlisp-clos::%cls-direct-slots c))
            (when (eq (rlisp-clos::%sd-name dsd) nm)
              (push dsd dsds))))
        (push (cons nm (nreverse dsds)) grouped)))
    (setq grouped (nreverse grouped))
    (let ((esds nil))
      (dolist (entry grouped)
        (push (compute-effective-slot-definition class (car entry) (cdr entry)) esds))
      (nreverse esds))))

(defun %mop-init-gfs-2 ()
  (%atomic-install-gf
   'compute-slots '(class)
 (list
  (%m-spec nil '(class) (list *%class-cls*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (%default-compute-slots-list (car args))))
  (%m-spec '(:around) '(class) (list *%class-std-cls*)
           (lambda (args next-methods)
             (let ((esds (rlisp-clos::%invoke-next-method-dyn args nil next-methods)))
               (%assign-slot-locations (car args) esds))))
  (%m-spec '(:around) '(class) (list *%class-fsc*)
           (lambda (args next-methods)
             (let ((esds (rlisp-clos::%invoke-next-method-dyn args nil next-methods)))
               (%assign-slot-locations (car args) esds))))))

(%atomic-install-gf
 'validate-superclass '(class superclass)
 (remove
  nil
  (list
   (%m-spec nil '(class superclass) (list *%class-cls* *%class-cls*)
            (lambda (args next-methods)
              (declare (ignore next-methods))
              (let ((class (car args))
                    (superclass (cadr args)))
                (or (eq superclass *%class-t*)
                    (eq (cl:class-of class) (cl:class-of superclass))))))
   (%m-spec nil '(class superclass) (list *%class-cls* *%forward-referenced-class*)
            (lambda (args next-methods)
              (declare (ignore args next-methods))
              t))
   (%m-spec nil '(class superclass) (list *%class-std-cls* *%class-fsc*)
            (lambda (args next-methods)
              (declare (ignore args next-methods))
              t))
   (%m-spec nil '(class superclass) (list *%class-fsc* *%class-std-cls*)
            (lambda (args next-methods)
              (declare (ignore args next-methods))
              t))
   (when (find-package "RLISP-GRAY")
     (%m-spec nil '(class superclass)
              (list *%class-std-cls* (rlisp-clos:intern-eql-specializer (cl:find-class 'cl:stream)))
              (lambda (args next-methods) (declare (ignore args next-methods)) t)))
   (when (find-package "RLISP-GRAY")
     (%m-spec nil '(class superclass)
              (list *%class-fsc* (rlisp-clos:intern-eql-specializer (cl:find-class 'cl:stream)))
              (lambda (args next-methods) (declare (ignore args next-methods)) t)))
   (when (find-package "RLISP-SEQUENCE")
     (%m-spec nil '(class superclass)
              (list *%class-std-cls* (rlisp-clos:intern-eql-specializer (cl:find-class 'cl:sequence)))
              (lambda (args next-methods) (declare (ignore args next-methods)) t)))
   (when (find-package "RLISP-SEQUENCE")
     (%m-spec nil '(class superclass)
              (list *%class-fsc* (rlisp-clos:intern-eql-specializer (cl:find-class 'cl:sequence)))
              (lambda (args next-methods) (declare (ignore args next-methods)) t))))))

(%atomic-install-gf
 'finalize-inheritance '(class)
 (list
  (%m-spec nil '(class) (list *%forward-referenced-class*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (rlisp-clos::%err "Cannot finalize forward-referenced-class"
                               (rlisp-clos::%cls-name (car args)))))
  (%m-spec nil '(class) (list *%class-cls*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (let ((class (car args)))
               (when (%has-forward-referenced-ancestor-p class)
                 (rlisp-clos::%err "Cannot finalize class with forward-referenced superclass"
                                   (rlisp-clos::%cls-name class)))
               (dolist (sup (rlisp-clos::%cls-direct-supers class))
                 (unless (validate-superclass class sup)
                   (rlisp-clos::%err "Invalid superclass for class" (rlisp-clos::%cls-name class)))
                 (unless (rlisp-clos::%cls-finalized-p sup)
                   (finalize-inheritance sup)))
               (let* ((old-w (rlisp-clos::%cls-wrapper class))
                      (cpl (compute-class-precedence-list class)))
                 (rlisp-clos::%set-cls-cpl class cpl)
                 (let* ((esds (compute-slots class))
                        (dinit (compute-default-initargs class))
                        (inst-names (rlisp-clos::%instance-slot-names-of esds))
                        (new-w (rlisp-clos::%rt-make-wrapper class (rlisp-clos::%cls-name class) inst-names nil)))
                   (rlisp-clos::%set-cls-effective-slots class esds)
                   (rlisp-clos::%set-cls-default-initargs class dinit)
                   (rlisp-clos::%set-cls-wrapper class new-w)
                   (rlisp-clos::%set-cls-finalized-p class t)
                   (when (and old-w (not (eq old-w new-w)))
                     (rlisp-clos::%rt-set-wrapper-update-fn
                      old-w
                      (rlisp-clos::%make-obsolete-migration-fn old-w class esds))
                     (rlisp-clos::%rt-mark-obsolete old-w))))
               (dolist (sub (rlisp-clos::%cls-direct-subs class))
                 (when (rlisp-clos::%cls-finalized-p sub)
                   (finalize-inheritance sub)))
               (rlisp-clos::%invalidate-all-gfs)
               class)))))

(%atomic-install-gf
 'ensure-finalized '(class &optional errorp)
 (list
  (%m-spec nil '(class &optional (errorp t)) (list *%class-cls*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (let ((class (car args))
                   (errorp (if (cdr args) (cadr args) t)))
               (unless (rlisp-clos::%cls-finalized-p class)
                 (if (or (eq (cl:class-of class) *%forward-referenced-class*)
                         (%has-forward-referenced-ancestor-p class))
                     (when errorp
                       (finalize-inheritance class))
                     (finalize-inheritance class)))
               class))))))

(defun %builtin-class-prototype (class)
  (let ((nm (rlisp-clos::%cls-name class)))
    (case nm
      (null nil)
      (symbol 'symbol)
      (list nil)
      (sequence nil)
      (cons (cons nil nil))
      (integer 0)
      (fixnum 0)
      (bignum (1+ most-positive-fixnum))
      (ratio (/ 1 2))
      (rational 0)
      (real 0)
      (number 0)
      (single-float (float 0.0 1.0f0))
      (double-float 0.0d0)
      (float 0.0d0)
      (complex (complex 0 0))
      (character #\Space)
      (string "")
      (bit-vector #*)
      (vector #())
      (array #())
      (hash-table (make-hash-table))
      (function #'identity)
      (package (if (fboundp 'find-package)
                   (funcall (fdefinition 'find-package) "COMMON-LISP")
                   (symbol-package 'cl:car)))
      (pathname (pathname ""))
      (stream *standard-output*)
      (random-state *random-state*)
      (otherwise (rlisp-clos::%err "No class-prototype for built-in class" nm)))))

(defun %mop-init-gfs-3 ()
  (%atomic-install-gf
   'class-prototype '(class)
 (list
  (%m-spec nil '(class) (list *%class-cls*)
           (lambda (args next-methods)
             (declare (ignore next-methods))
             (let ((class (car args)))
               (unless (rlisp-clos::%cls-finalized-p class)
                 (finalize-inheritance class))
               (or (gethash class *%class-prototypes*)
                   (let ((proto
                          (cond
                            ((eq (cl:class-of class) rlisp-clos::*%built-in-class*)
                             (%builtin-class-prototype class))
                            ((eq (cl:class-of class) rlisp-clos::*%structure-class*)
                             (rlisp-clos::%err "No default class-prototype for structure-class"
                                               (rlisp-clos::%cls-name class)))
                            (t (cl:allocate-instance class)))))
                     (setf (gethash class *%class-prototypes*) proto)
                     proto)))))))

;;; ---- 4. Install Slot Definition Readers & Slot-Access GFs ----

(%atomic-install-gf
 'slot-definition-name '(slot)
 (list (%m-spec nil '(slot) (list *%class-sd*)
                (lambda (args nm) (declare (ignore nm)) (rlisp-clos::%sd-name (car args))))))
(%atomic-install-gf
 'slot-definition-initform '(slot)
 (list (%m-spec nil '(slot) (list *%class-sd*)
                (lambda (args nm) (declare (ignore nm)) (rlisp-clos::%sd-initform (car args))))))
(%atomic-install-gf
 'slot-definition-initfunction '(slot)
 (list (%m-spec nil '(slot) (list *%class-sd*)
                (lambda (args nm) (declare (ignore nm)) (rlisp-clos::%sd-initfn (car args))))))
(%atomic-install-gf
 'slot-definition-initargs '(slot)
 (list (%m-spec nil '(slot) (list *%class-sd*)
                (lambda (args nm) (declare (ignore nm)) (rlisp-clos::%sd-initargs (car args))))))
(%atomic-install-gf
 'slot-definition-allocation '(slot)
 (list (%m-spec nil '(slot) (list *%class-sd*)
                (lambda (args nm) (declare (ignore nm)) (rlisp-clos::%sd-alloc (car args))))))
(%atomic-install-gf
 'slot-definition-type '(slot)
 (list (%m-spec nil '(slot) (list *%class-sd*)
                (lambda (args nm) (declare (ignore nm)) (rlisp-clos::%sd-type (car args))))))
(%atomic-install-gf
 'slot-definition-readers '(slot)
 (list (%m-spec nil '(slot) (list *%class-sd*)
                (lambda (args nm) (declare (ignore nm)) (rlisp-clos::%sd-readers (car args))))))
(%atomic-install-gf
 'slot-definition-writers '(slot)
 (list (%m-spec nil '(slot) (list *%class-sd*)
                (lambda (args nm) (declare (ignore nm)) (rlisp-clos::%sd-writers (car args))))))
(%atomic-install-gf
 'slot-definition-documentation '(slot)
 (list (%m-spec nil '(slot) (list *%class-sd*)
                (lambda (args nm) (declare (ignore nm)) (rlisp-clos::%sd-doc (car args))))))
(%atomic-install-gf
 'slot-definition-location '(slot)
 (list (%m-spec nil '(slot) (list *%class-sd*)
                (lambda (args nm) (declare (ignore nm)) (rlisp-clos::%sd-location (car args))))))
(%atomic-install-gf
 '(setf slot-definition-location) '(new-value slot)
 (list (%m-spec nil '(new-value slot) (list *%class-t* *%class-sd*)
                (lambda (args nm)
                  (declare (ignore nm))
                  (rlisp-clos::%set-sd-location (cadr args) (car args))
                  (car args)))))

(%atomic-install-gf
 'reader-method-class '(class direct-slot &rest initargs)
 (list
  (%m-spec nil '(class direct-slot &rest initargs) (list *%class-std-cls* *%class-dsd*)
           (lambda (args nm) (declare (ignore args nm)) *%standard-reader-method-class*))
  (%m-spec nil '(class direct-slot &rest initargs) (list *%class-fsc* *%class-dsd*)
           (lambda (args nm) (declare (ignore args nm)) *%standard-reader-method-class*))
  (%m-spec nil '(class direct-slot &rest initargs) (list *%class-cls* *%class-t*)
           (lambda (args nm) (declare (ignore args nm)) *%standard-reader-method-class*))))

(%atomic-install-gf
 'writer-method-class '(class direct-slot &rest initargs)
 (list
  (%m-spec nil '(class direct-slot &rest initargs) (list *%class-std-cls* *%class-dsd*)
           (lambda (args nm) (declare (ignore args nm)) *%standard-writer-method-class*))
  (%m-spec nil '(class direct-slot &rest initargs) (list *%class-fsc* *%class-dsd*)
           (lambda (args nm) (declare (ignore args nm)) *%standard-writer-method-class*))
  (%m-spec nil '(class direct-slot &rest initargs) (list *%class-cls* *%class-t*)
           (lambda (args nm) (declare (ignore args nm)) *%standard-writer-method-class*))))

(%atomic-install-gf
 'accessor-method-slot-definition '(method)
 (list
  (%m-spec nil '(method) (list *%standard-accessor-method-class*)
           (lambda (args nm)
             (declare (ignore nm))
             (cl:slot-value (car args) 'slot-definition))))))

(defun %default-svuc (class instance slotd)
  (let ((alloc (rlisp-clos::%sd-alloc slotd))
        (loc (rlisp-clos::%sd-location slotd)))
    (if (eq alloc ':class)
        (let ((v (cdr loc)))
          (if (eq v rlisp-clos::*%unbound-sentinel*)
              (cl:slot-unbound class instance (rlisp-clos::%sd-name slotd))
              v))
        (let ((v (rlisp-clos::%rt-slot-ref-or instance loc rlisp-clos::*%unbound-sentinel*)))
          (if (eq v rlisp-clos::*%unbound-sentinel*)
              (cl:slot-unbound class instance (rlisp-clos::%sd-name slotd))
              v)))))

(defun %default-setf-svuc (new-value class instance slotd)
  (declare (ignore class))
  (let ((alloc (rlisp-clos::%sd-alloc slotd))
        (loc (rlisp-clos::%sd-location slotd)))
    (if (eq alloc ':class)
        (progn (rplacd loc new-value) new-value)
        (if (subclassp (cl:class-of instance) *%class-fso*)
            (setf (funcallable-standard-instance-access instance loc) new-value)
            (setf (standard-instance-access instance loc) new-value)))))

(defun %default-sbuc (class instance slotd)
  (declare (ignore class))
  (let ((alloc (rlisp-clos::%sd-alloc slotd))
        (loc (rlisp-clos::%sd-location slotd)))
    (if (eq alloc ':class)
        (not (eq (cdr loc) rlisp-clos::*%unbound-sentinel*))
        (rlisp-clos::%rt-slot-boundp-at instance loc))))

(defun %default-smuc (class instance slotd)
  (declare (ignore class))
  (let ((alloc (rlisp-clos::%sd-alloc slotd))
        (loc (rlisp-clos::%sd-location slotd)))
    (if (eq alloc ':class)
        (progn (rplacd loc rlisp-clos::*%unbound-sentinel*) instance)
        (progn (rlisp-clos::%rt-slot-makunbound-at instance loc) instance))))

(defun %mop-init-gfs-4 ()
  (%atomic-install-gf
   'slot-value-using-class '(class object slot)
 (list
  (%m-spec nil '(class object slot) (list *%class-std-cls* *%class-std-obj* *%class-esd*)
           (lambda (args nm) (declare (ignore nm)) (%default-svuc (car args) (cadr args) (caddr args))))
  (%m-spec nil '(class object slot) (list *%class-fsc* *%class-fso* *%class-esd*)
           (lambda (args nm) (declare (ignore nm)) (%default-svuc (car args) (cadr args) (caddr args))))
  (%m-spec nil '(class object slot) (list *%class-cls* *%class-t* *%class-esd*)
           (lambda (args nm) (declare (ignore nm)) (%default-svuc (car args) (cadr args) (caddr args))))))

(%atomic-install-gf
 '(setf slot-value-using-class) '(new-value class object slot)
 (list
  (%m-spec nil '(new-value class object slot) (list *%class-t* *%class-std-cls* *%class-std-obj* *%class-esd*)
           (lambda (args nm)
             (declare (ignore nm))
             (%default-setf-svuc (car args) (cadr args) (caddr args) (cadddr args))))
  (%m-spec nil '(new-value class object slot) (list *%class-t* *%class-fsc* *%class-fso* *%class-esd*)
           (lambda (args nm)
             (declare (ignore nm))
             (%default-setf-svuc (car args) (cadr args) (caddr args) (cadddr args))))
  (%m-spec nil '(new-value class object slot) (list *%class-t* *%class-cls* *%class-t* *%class-esd*)
           (lambda (args nm)
             (declare (ignore nm))
             (%default-setf-svuc (car args) (cadr args) (caddr args) (cadddr args))))))

(%atomic-install-gf
 'slot-boundp-using-class '(class object slot)
 (list
  (%m-spec nil '(class object slot) (list *%class-std-cls* *%class-std-obj* *%class-esd*)
           (lambda (args nm) (declare (ignore nm)) (%default-sbuc (car args) (cadr args) (caddr args))))
  (%m-spec nil '(class object slot) (list *%class-fsc* *%class-fso* *%class-esd*)
           (lambda (args nm) (declare (ignore nm)) (%default-sbuc (car args) (cadr args) (caddr args))))
  (%m-spec nil '(class object slot) (list *%class-cls* *%class-t* *%class-esd*)
           (lambda (args nm) (declare (ignore nm)) (%default-sbuc (car args) (cadr args) (caddr args))))))

(%atomic-install-gf
 'slot-makunbound-using-class '(class object slot)
 (list
  (%m-spec nil '(class object slot) (list *%class-std-cls* *%class-std-obj* *%class-esd*)
           (lambda (args nm) (declare (ignore nm)) (%default-smuc (car args) (cadr args) (caddr args))))
  (%m-spec nil '(class object slot) (list *%class-fsc* *%class-fso* *%class-esd*)
           (lambda (args nm) (declare (ignore nm)) (%default-smuc (car args) (cadr args) (caddr args))))
  (%m-spec nil '(class object slot) (list *%class-cls* *%class-t* *%class-esd*)
           (lambda (args nm) (declare (ignore nm)) (%default-smuc (car args) (cadr args) (caddr args))))))

;;; ---- 5. Install MAKE-INSTANCE & ENSURE-CLASS-USING-CLASS ----

(%atomic-install-gf
 'cl:make-instance '(class &rest initargs)
 (list
  (%m-spec nil '(class &rest initargs) (list *%class-sym*)
           (lambda (args nm)
             (declare (ignore nm))
             (apply #'cl:make-instance (cl:find-class (car args)) (cdr args))))
  (%m-spec nil '(class &rest initargs) (list *%class-cls*)
           (lambda (args nm)
             (declare (ignore nm))
             (apply *%orig-make-instance* args))))))

(defun %remove-class-accessor-methods (class)
  (dolist (dsd (rlisp-clos::%cls-direct-slots class))
    (let ((specs1 (list class))
          (specs2 (list *%class-t* class)))
      (dolist (r (slot-definition-readers dsd))
        (let ((gf (gethash r rlisp-clos::*%gf-table*)))
          (when gf
            (let ((m (cl:find-method gf nil specs1 nil)))
              (when (and m (subclassp (cl:class-of m) *%standard-accessor-method-class*))
                (cl:remove-method gf m))))))
      (dolist (w (slot-definition-writers dsd))
        (let ((gf (gethash w rlisp-clos::*%gf-table*)))
          (when gf
            (let ((m (cl:find-method gf nil specs2 nil)))
              (when (and m (subclassp (cl:class-of m) *%standard-accessor-method-class*))
                (cl:remove-method gf m)))))))))

(defun %mop-install-accessor-methods (class dsds)
  (dolist (dsd dsds)
    (let ((sname (slot-definition-name dsd)))
      (dolist (r (slot-definition-readers dsd))
        (let* ((gf (let ((existing (gethash r rlisp-clos::*%gf-table*)))
                     (if existing
                         (progn (rlisp-clos::%install-gf-fdef r existing) existing)
                         (cl:ensure-generic-function r :lambda-list '(object)))))
               (rm-cls (reader-method-class class dsd))
               (rm (cl:make-instance rm-cls
                                     :qualifiers nil
                                     :lambda-list '(object)
                                     :specializers (list class)
                                     :slot-definition dsd
                                     :function (lambda (args next-methods)
                                                 (declare (ignore next-methods))
                                                 (cl:slot-value (car args) sname)))))
          (cl:add-method gf rm)))
      (dolist (w (slot-definition-writers dsd))
        (let* ((gf (let ((existing (gethash w rlisp-clos::*%gf-table*)))
                     (if existing
                         (progn (rlisp-clos::%install-gf-fdef w existing) existing)
                         (cl:ensure-generic-function w :lambda-list '(new-value object)))))
               (wm-cls (writer-method-class class dsd))
               (wm (cl:make-instance wm-cls
                                     :qualifiers nil
                                     :lambda-list '(new-value object)
                                     :specializers (list *%class-t* class)
                                     :slot-definition dsd
                                     :function (lambda (args next-methods)
                                                 (declare (ignore next-methods))
                                                 (funcall #'(setf cl:slot-value) (car args) (cadr args) sname)))))
          (cl:add-method gf wm))))))

(defun %configure-class-from-ensure (target supers raw-direct-slots direct-default-initargs documentation name is-redef raw-initargs)
  (dolist (sup supers)
    (unless (validate-superclass target sup)
      (rlisp-clos::%err (concatenate 'string "Class "
                                     (prin1-to-string name)
                                     " cannot inherit from superclass "
                                     (prin1-to-string (rlisp-clos::%cls-name sup))))))
  (when is-redef
    (%remove-class-accessor-methods target)
    (dolist (old-sup (rlisp-clos::%cls-direct-supers target))
      (remove-direct-subclass old-sup target)))
  (let ((dsds (%ensure-list-of-dsds target raw-direct-slots)))
    (rlisp-clos::%set-cls-name target name)
    (rlisp-clos::%set-cls-direct-supers target supers)
    (dolist (sup supers)
      (add-direct-subclass sup target))
    (rlisp-clos::%set-cls-direct-slots target dsds)
    (rlisp-clos::%set-cls-direct-default-initargs target direct-default-initargs)
    (rlisp-clos::%set-cls-doc target documentation)
    (unless (rlisp-clos::%cls-wrapper target)
      (rlisp-clos::%set-cls-wrapper target (rlisp-clos::%rt-make-wrapper target name nil nil)))
    (when name
      (setf (gethash name rlisp-clos::*%class-table*) target))
    (if (%has-forward-referenced-ancestor-p target)
        (rlisp-clos::%set-cls-finalized-p target nil)
        (finalize-inheritance target))
    (dolist (dsd dsds)
      (let ((sname (slot-definition-name dsd)))
        (dolist (r (slot-definition-readers dsd))
          (rlisp-clos::%register-accessor-slot r target sname))
        (dolist (w (slot-definition-writers dsd))
          (rlisp-clos::%register-accessor-slot w target sname))))
    (%mop-install-accessor-methods target dsds)
    (when is-redef
      (setq *%mop-dispatch-epoch* (1+ *%mop-dispatch-epoch*))
      (map-dependents target (lambda (dep) (apply #'update-dependent target dep raw-initargs))))
    target))

(defun %mop-init-gfs-5 ()
  (%atomic-install-gf
   'ensure-class-using-class
 '(class name &key direct-superclasses direct-slots metaclass documentation direct-default-initargs &allow-other-keys)
 (list
  (%m-spec nil
           '(class name &rest args &key direct-superclasses direct-slots metaclass documentation direct-default-initargs &allow-other-keys)
           (list *%class-null* *%class-t*)
           (lambda (args nm)
             (declare (ignore nm))
             (let* ((name (cadr args))
                    (rest-args (cddr args))
                    (direct-superclasses (getf rest-args ':direct-superclasses))
                    (direct-slots (getf rest-args ':direct-slots))
                    (metaclass (getf rest-args ':metaclass))
                    (documentation (getf rest-args ':documentation))
                    (direct-default-initargs (getf rest-args ':direct-default-initargs))
                    (meta (cond ((null metaclass) rlisp-clos::*%standard-class*)
                                ((symbolp metaclass) (cl:find-class metaclass))
                                ((class-p metaclass) metaclass)
                                (t (rlisp-clos::%err "ensure-class: invalid metaclass" metaclass))))
                    (raw-supers (if (null direct-superclasses)
                                    (if (subclassp meta rlisp-clos::*%funcallable-standard-class*)
                                        (list rlisp-clos::*%funcallable-standard-object-class*)
                                        (list rlisp-clos::*%standard-object-class*))
                                    direct-superclasses))
                    (supers (mapcar #'%resolve-superclass-designator raw-supers)))
               (when (eq meta rlisp-clos::*%built-in-class*)
                 (rlisp-clos::%err "Cannot define built-in-class via ensure-class" name))
               (let* ((extra (%extract-extra-initargs
                              rest-args
                              '(:direct-superclasses :direct-slots :metaclass :documentation :direct-default-initargs)))
                      (target (apply #'cl:make-instance meta :name name extra)))
                 (rlisp-clos::%set-cls-wrapper target (rlisp-clos::%rt-make-wrapper target name nil nil))
                 (%configure-class-from-ensure
                  target supers direct-slots direct-default-initargs documentation name nil rest-args))))
           '(:direct-superclasses :direct-slots :metaclass :documentation :direct-default-initargs) t)
  (%m-spec nil
           '(class name &rest args &key direct-superclasses direct-slots metaclass documentation direct-default-initargs &allow-other-keys)
           (list *%forward-referenced-class* *%class-t*)
           (lambda (args nm)
             (declare (ignore nm))
             (let* ((class (car args))
                    (name (cadr args))
                    (rest-args (cddr args))
                    (direct-superclasses (getf rest-args ':direct-superclasses))
                    (direct-slots (getf rest-args ':direct-slots))
                    (metaclass (getf rest-args ':metaclass))
                    (documentation (getf rest-args ':documentation))
                    (direct-default-initargs (getf rest-args ':direct-default-initargs))
                    (meta (cond ((null metaclass) rlisp-clos::*%standard-class*)
                                ((symbolp metaclass) (cl:find-class metaclass))
                                ((class-p metaclass) metaclass)
                                (t (rlisp-clos::%err "ensure-class: invalid metaclass" metaclass))))
                    (raw-supers (if (null direct-superclasses)
                                    (if (subclassp meta rlisp-clos::*%funcallable-standard-class*)
                                        (list rlisp-clos::*%funcallable-standard-object-class*)
                                        (list rlisp-clos::*%standard-object-class*))
                                    direct-superclasses))
                    (supers (mapcar #'%resolve-superclass-designator raw-supers))
                    (extra (%extract-extra-initargs
                            rest-args
                            '(:direct-superclasses :direct-slots :metaclass :documentation :direct-default-initargs))))
               (when (eq meta rlisp-clos::*%built-in-class*)
                 (rlisp-clos::%err "Cannot define built-in-class via ensure-class" name))
               (apply #'cl:change-class class meta extra)
               (apply #'cl:reinitialize-instance class extra)
               (%configure-class-from-ensure
                class supers direct-slots direct-default-initargs documentation name t rest-args)))
           '(:direct-superclasses :direct-slots :metaclass :documentation :direct-default-initargs) t)
  (%m-spec nil
           '(class name &rest args &key direct-superclasses direct-slots metaclass documentation direct-default-initargs &allow-other-keys)
           (list *%class-cls* *%class-t*)
           (lambda (args nm)
             (declare (ignore nm))
             (let* ((class (car args))
                    (name (cadr args))
                    (rest-args (cddr args))
                    (direct-superclasses (getf rest-args ':direct-superclasses))
                    (direct-slots (getf rest-args ':direct-slots))
                    (metaclass (getf rest-args ':metaclass))
                    (documentation (getf rest-args ':documentation))
                    (direct-default-initargs (getf rest-args ':direct-default-initargs))
                    (meta (cond ((null metaclass) rlisp-clos::*%standard-class*)
                                ((symbolp metaclass) (cl:find-class metaclass))
                                ((class-p metaclass) metaclass)
                                (t (rlisp-clos::%err "ensure-class: invalid metaclass" metaclass))))
                    (raw-supers (if (null direct-superclasses)
                                    (if (subclassp meta rlisp-clos::*%funcallable-standard-class*)
                                        (list rlisp-clos::*%funcallable-standard-object-class*)
                                        (list rlisp-clos::*%standard-object-class*))
                                    direct-superclasses))
                    (supers (mapcar #'%resolve-superclass-designator raw-supers))
                    (extra (%extract-extra-initargs
                            rest-args
                            '(:direct-superclasses :direct-slots :metaclass :documentation :direct-default-initargs))))
               (unless (eq (cl:class-of class) meta)
                 (rlisp-clos::%err "Cannot change metaclass of existing class" name))
               (apply #'cl:reinitialize-instance class extra)
               (%configure-class-from-ensure
                class supers direct-slots direct-default-initargs documentation name t rest-args)))
           '(:direct-superclasses :direct-slots :metaclass :documentation :direct-default-initargs) t)))

;;; ---- 6. Install Generic Function & Method MOP GFs ----

(%atomic-install-gf
 'generic-function-name '(generic-function)
 (list
  (%m-spec nil '(gf) (list *%class-gf*)
           (lambda (args nm) (declare (ignore nm)) (rlisp-clos::%gf-name (car args))))
  (%m-spec nil '(gf) (list *%class-fn*)
           (lambda (args nm)
             (let ((gf (rlisp-clos::%resolve-gf (car args))))
               (if gf (generic-function-name gf) (rlisp-clos::%invoke-next-method-dyn args nil nm)))))))

(%atomic-install-gf
 '(setf generic-function-name) '(new-name generic-function)
 (list
  (%m-spec nil '(new-name gf) (list *%class-t* *%class-gf*)
           (lambda (args nm)
             (declare (ignore nm))
             (rlisp-clos::%set-gf-name (cadr args) (car args))
             (car args)))
  (%m-spec nil '(new-name gf) (list *%class-t* *%class-fn*)
           (lambda (args nm)
             (let ((gf (rlisp-clos::%resolve-gf (cadr args))))
               (if gf
                   (funcall #'(setf generic-function-name) (car args) gf)
                   (rlisp-clos::%invoke-next-method-dyn args nil nm)))))))

(%atomic-install-gf
 'generic-function-lambda-list '(generic-function)
 (list
  (%m-spec nil '(gf) (list *%class-gf*)
           (lambda (args nm) (declare (ignore nm)) (rlisp-clos::%gf-lambda-list (car args))))
  (%m-spec nil '(gf) (list *%class-fn*)
           (lambda (args nm)
             (let ((gf (rlisp-clos::%resolve-gf (car args))))
               (if gf (generic-function-lambda-list gf) (rlisp-clos::%invoke-next-method-dyn args nil nm)))))))

(%atomic-install-gf
 'generic-function-methods '(generic-function)
 (list
  (%m-spec nil '(gf) (list *%class-gf*)
           (lambda (args nm) (declare (ignore nm)) (copy-list (rlisp-clos::%gf-methods (car args)))))
  (%m-spec nil '(gf) (list *%class-fn*)
           (lambda (args nm)
             (let ((gf (rlisp-clos::%resolve-gf (car args))))
               (if gf (generic-function-methods gf) (rlisp-clos::%invoke-next-method-dyn args nil nm)))))))

(%atomic-install-gf
 'generic-function-method-class '(generic-function)
 (list
  (%m-spec nil '(gf) (list *%class-gf*)
           (lambda (args nm) (declare (ignore nm)) (rlisp-clos::%gf-method-class (car args))))
  (%m-spec nil '(gf) (list *%class-fn*)
           (lambda (args nm)
             (let ((gf (rlisp-clos::%resolve-gf (car args))))
               (if gf (generic-function-method-class gf) (rlisp-clos::%invoke-next-method-dyn args nil nm)))))))

(%atomic-install-gf
 'generic-function-method-combination '(generic-function)
 (list
  (%m-spec nil '(gf) (list *%class-gf*)
           (lambda (args nm)
             (declare (ignore nm))
             (let ((raw (rlisp-clos::%gf-mc (car args))))
               (if (and (rlisp-clos::%rt-instance-p raw)
                        (subclassp (cl:class-of raw) *%class-mc*))
                   raw
                   (%ensure-mc-metaobj (%mc-name-of raw) (%mc-options-of raw))))))
  (%m-spec nil '(gf) (list *%class-fn*)
           (lambda (args nm)
             (let ((gf (rlisp-clos::%resolve-gf (car args))))
               (if gf (generic-function-method-combination gf) (rlisp-clos::%invoke-next-method-dyn args nil nm)))))))

(%atomic-install-gf
 'generic-function-argument-precedence-order '(generic-function)
 (list
  (%m-spec nil '(gf) (list *%class-gf*)
           (lambda (args nm)
             (declare (ignore nm))
             (let* ((g (car args))
                    (ll (rlisp-clos::%gf-lambda-list g))
                    (apo (rlisp-clos::%gf-apo g))
                    (req nil))
               (dolist (x ll)
                 (when (member x '(&optional &rest &key &allow-other-keys &aux) :test #'eq)
                   (return))
                 (push x req))
               (setq req (nreverse req))
               (if apo
                   (mapcar (lambda (idx) (nth idx req)) apo)
                   req))))
  (%m-spec nil '(gf) (list *%class-fn*)
           (lambda (args nm)
             (let ((gf (rlisp-clos::%resolve-gf (car args))))
               (if gf (generic-function-argument-precedence-order gf) (rlisp-clos::%invoke-next-method-dyn args nil nm)))))))

(%atomic-install-gf
 'generic-function-declarations '(generic-function)
 (list
  (%m-spec nil '(gf) (list *%class-gf*)
           (lambda (args nm) (declare (ignore nm)) (rlisp-clos::%gf-decls (car args))))
  (%m-spec nil '(gf) (list *%class-fn*)
           (lambda (args nm)
             (let ((gf (rlisp-clos::%resolve-gf (car args))))
               (if gf (generic-function-declarations gf) (rlisp-clos::%invoke-next-method-dyn args nil nm)))))))

(%atomic-install-gf
 'method-generic-function '(method)
 (list (%m-spec nil '(m) (list *%class-meth*)
                (lambda (args nm) (declare (ignore nm)) (rlisp-clos::%m-gf (car args))))))
(%atomic-install-gf
 'cl:method-qualifiers '(method)
 (list (%m-spec nil '(m) (list *%class-meth*)
                (lambda (args nm) (declare (ignore nm)) (rlisp-clos::%m-qualifiers (car args))))))
(%atomic-install-gf
 'method-lambda-list '(method)
 (list (%m-spec nil '(m) (list *%class-meth*)
                (lambda (args nm) (declare (ignore nm)) (rlisp-clos::%m-lambda-list (car args))))))
(%atomic-install-gf
 'method-specializers '(method)
 (list (%m-spec nil '(m) (list *%class-meth*)
                (lambda (args nm) (declare (ignore nm)) (rlisp-clos::%m-specializers (car args))))))
(%atomic-install-gf
 'method-function '(method)
 (list (%m-spec nil '(m) (list *%class-meth*)
                (lambda (args nm)
                  (declare (ignore nm))
                  (let* ((m (car args))
                         (raw (rlisp-clos::%m-function m)))
                    (if (gethash m *%legacy-4arg-methods*)
                        (lambda (m-args next-methods)
                          (funcall raw (method-generic-function m) m m-args next-methods))
                        raw))))))

(%atomic-install-gf
 'find-method-combination '(generic-function method-combination-type-name method-combination-options)
 (list
  (%m-spec nil '(gf mc-name mc-opts) (list *%class-gf* *%class-sym* *%class-t*)
           (lambda (args nm)
             (declare (ignore nm))
             (%ensure-mc-metaobj (cadr args) (caddr args))))
  (%m-spec nil '(gf mc-name mc-opts) (list *%class-fn* *%class-sym* *%class-t*)
           (lambda (args nm)
             (let ((gf (rlisp-clos::%resolve-gf (car args))))
               (if gf
                   (find-method-combination gf (cadr args) (caddr args))
                   (rlisp-clos::%invoke-next-method-dyn args nil nm)))))))

(%atomic-install-gf
 'compute-effective-method '(generic-function method-combination methods)
 (list
  (%m-spec nil '(gf mc methods) (list *%class-gf* *%class-t* *%class-t*)
           (lambda (args nm)
             (declare (ignore nm))
             (let* ((gf (car args))
                    (mc (cadr args))
                    (methods (caddr args))
                    (mc-spec (cons (%mc-name-of mc) (%mc-options-of mc))))
               (funcall *%orig-compute-effective-method* gf mc-spec methods))))
  (%m-spec nil '(gf mc methods) (list *%class-fn* *%class-t* *%class-t*)
           (lambda (args nm)
             (let ((gf (rlisp-clos::%resolve-gf (car args))))
               (if gf
                   (compute-effective-method gf (cadr args) (caddr args))
                   (rlisp-clos::%invoke-next-method-dyn args nil nm)))))))

(%atomic-install-gf
 'compute-applicable-methods-using-classes '(generic-function classes)
 (list
  (%m-spec nil '(gf classes) (list *%class-gf* *%class-t*)
           (lambda (args nm)
             (declare (ignore nm))
             (let* ((gf (car args))
                    (classes (cadr args))
                    (req (rlisp-clos::%gf-req-count gf)))
               (when (< (length classes) req)
                 (rlisp-clos::%err "Too few argument classes for generic function"
                                   (rlisp-clos::%gf-name gf)))
               (let ((req-classes (subseq classes 0 req))
                     (uncertain nil)
                     (applicable nil))
                 (dolist (m (rlisp-clos::%gf-methods gf))
                   (let* ((specs (rlisp-clos::%m-specializers m))
                          (match t)
                          (saw-eql nil)
                          (cs req-classes)
                          (ss specs))
                     (tagbody
                      lp
                        (when (and match (consp cs))
                          (let ((c (car cs))
                                (s (car ss)))
                            (cond
                              ((rlisp-clos::%eql-specializer-p s)
                               (let ((eql-cls (cl:class-of (eql-specializer-object s))))
                                 (when (if (rlisp-clos::%cls-finalized-p c)
                                           (rlisp-clos::%memq eql-cls (rlisp-clos::%cls-cpl c))
                                           (subclassp c eql-cls))
                                   (setq saw-eql t)
                                   (setq match nil))))
                              ((not (if (rlisp-clos::%cls-finalized-p c)
                                        (rlisp-clos::%memq s (rlisp-clos::%cls-cpl c))
                                        (subclassp c s)))
                               (setq match nil))))
                          (setq cs (cdr cs))
                          (setq ss (cdr ss))
                          (go lp)))
                     (when saw-eql
                       (setq uncertain t)
                       (return))
                     (when match
                       (push m applicable))))
                 (if uncertain
                     (values nil nil)
                     (values (rlisp-clos::%sort-methods (nreverse applicable)
                                                        req-classes
                                                        (rlisp-clos::%gf-apo gf))
                             t))))))
  (%m-spec nil '(gf classes) (list *%class-fn* *%class-t*)
           (lambda (args nm)
             (let ((gf (rlisp-clos::%resolve-gf (car args))))
               (if gf
                   (compute-applicable-methods-using-classes gf (cadr args))
                   (rlisp-clos::%invoke-next-method-dyn args nil nm)))))))

(%atomic-install-gf
 'cl:compute-applicable-methods '(generic-function arguments)
 (list
  (%m-spec nil '(gf args) (list *%class-gf* *%class-t*)
           (lambda (args nm)
             (declare (ignore nm))
             (funcall *%orig-compute-applicable-methods* (car args) (cadr args))))
  (%m-spec nil '(gf args) (list *%class-fn* *%class-t*)
           (lambda (args nm)
             (let ((gf (rlisp-clos::%resolve-gf (car args))))
               (if gf
                   (cl:compute-applicable-methods gf (cadr args))
                   (rlisp-clos::%invoke-next-method-dyn args nil nm)))))))

(%atomic-install-gf
 'compute-discriminating-function '(generic-function)
 (list
  (%m-spec nil '(gf) (list *%class-sgf*)
           (lambda (args nm)
             (declare (ignore nm))
             (%make-standard-df (car args))))
  (%m-spec nil '(gf) (list *%class-fn*)
           (lambda (args nm)
             (let ((gf (rlisp-clos::%resolve-gf (car args))))
               (if gf
                   (compute-discriminating-function gf)
                   (rlisp-clos::%invoke-next-method-dyn args nil nm)))))))

(%atomic-install-gf
 'cl:add-method '(generic-function method)
 (list
  (%m-spec nil '(gf method) (list *%class-sgf* *%class-meth*)
           (lambda (args nm)
             (declare (ignore nm))
             (let ((gf (car args))
                   (method (cadr args)))
               (unless (= (length (method-specializers method)) (rlisp-clos::%gf-req-count gf))
                 (rlisp-clos::%err "add-method: method specializer count mismatch" (generic-function-name gf)))
               (when (and (rlisp-clos::%m-gf method) (not (eq (rlisp-clos::%m-gf method) gf)))
                 (rlisp-clos::%err "add-method: method already belongs to another generic function" method))
               (let ((quals (cl:method-qualifiers method))
                     (specs (method-specializers method))
                     (filtered nil))
                 (dolist (existing (rlisp-clos::%gf-methods gf))
                   (if (and (equal (cl:method-qualifiers existing) quals)
                            (equal (method-specializers existing) specs))
                       (progn
                         (dolist (sp (method-specializers existing))
                           (remove-direct-method sp existing))
                         (when (eq (rlisp-clos::%m-gf existing) gf)
                           (rlisp-clos::%set-m-gf existing nil)))
                       (push existing filtered)))
                 (rlisp-clos::%set-gf-methods gf (cons method (nreverse filtered))))
               (rlisp-clos::%set-m-gf method gf)
               (dolist (sp (method-specializers method))
                 (add-direct-method sp method))
               (when (rlisp-clos::%gf-pic4 gf)
                 (rlisp-clos::%rt-invalidate-pic4 (rlisp-clos::%gf-pic4 gf)))
               (when (rlisp-clos::%memq (rlisp-clos::%gf-name gf)
                                        '(compute-applicable-methods-using-classes
                                          cl:compute-applicable-methods
                                          compute-effective-method
                                          generic-function-method-combination
                                          find-method-combination))
                 (setq *%mop-dispatch-epoch* (1+ *%mop-dispatch-epoch*)))
               (set-funcallable-instance-function gf (compute-discriminating-function gf))
               (map-dependents gf (lambda (dep) (update-dependent gf dep 'cl:add-method method)))
               gf)))
  (%m-spec nil '(gf method) (list *%class-fn* *%class-meth*)
           (lambda (args nm)
             (let ((gf (rlisp-clos::%resolve-gf (car args))))
               (if gf
                   (cl:add-method gf (cadr args))
                   (rlisp-clos::%invoke-next-method-dyn args nil nm)))))))

(%atomic-install-gf
 'cl:remove-method '(generic-function method)
 (list
  (%m-spec nil '(gf method) (list *%class-sgf* *%class-meth*)
           (lambda (args nm)
             (declare (ignore nm))
             (let ((gf (car args))
                   (method (cadr args)))
               (rlisp-clos::%set-gf-methods gf (remove method (rlisp-clos::%gf-methods gf) :test #'eq))
               (rlisp-clos::%set-gf-defgeneric-methods
                gf
                (remove method (rlisp-clos::%gf-defgeneric-methods gf) :test #'eq))
               (when (eq (rlisp-clos::%m-gf method) gf)
                 (rlisp-clos::%set-m-gf method nil))
               (dolist (sp (method-specializers method))
                 (remove-direct-method sp method))
               (when (rlisp-clos::%gf-pic4 gf)
                 (rlisp-clos::%rt-invalidate-pic4 (rlisp-clos::%gf-pic4 gf)))
               (when (rlisp-clos::%memq (rlisp-clos::%gf-name gf)
                                        '(compute-applicable-methods-using-classes
                                          cl:compute-applicable-methods
                                          compute-effective-method
                                          generic-function-method-combination
                                          find-method-combination))
                 (setq *%mop-dispatch-epoch* (1+ *%mop-dispatch-epoch*)))
               (set-funcallable-instance-function gf (compute-discriminating-function gf))
               (map-dependents gf (lambda (dep) (update-dependent gf dep 'cl:remove-method method)))
               gf)))
  (%m-spec nil '(gf method) (list *%class-fn* *%class-meth*)
           (lambda (args nm)
             (let ((gf (rlisp-clos::%resolve-gf (car args))))
               (if gf
                   (cl:remove-method gf (cadr args))
                   (rlisp-clos::%invoke-next-method-dyn args nil nm)))))))

(%atomic-install-gf
 'cl:find-method '(generic-function method-qualifiers specializers &optional errorp)
 (list
  (%m-spec nil '(gf qualifiers specializers &optional (errorp t)) (list *%class-gf* *%class-t* *%class-t*)
           (lambda (args nm)
             (declare (ignore nm))
             (let ((gf (car args))
                   (qualifiers (cadr args))
                   (specializers (caddr args))
                   (errorp (if (cdddr args) (cadddr args) t)))
               (funcall *%orig-find-method* gf qualifiers specializers errorp))))
  (%m-spec nil '(gf qualifiers specializers &optional (errorp t)) (list *%class-fn* *%class-t* *%class-t*)
           (lambda (args nm)
             (let ((gf (rlisp-clos::%resolve-gf (car args))))
               (if gf
                   (apply #'cl:find-method gf (cdr args))
                   (rlisp-clos::%invoke-next-method-dyn args nil nm))))))))

(defun %configure-gf-from-ensure (target function-name args)
  (let* ((ll-p (not (eq (getf args ':lambda-list '%_absent_) '%_absent_)))
         (lambda-list (getf args ':lambda-list))
         (apo-p (not (eq (getf args ':argument-precedence-order '%_absent_) '%_absent_)))
         (apo-val (getf args ':argument-precedence-order))
         (mc-p (not (eq (getf args ':method-combination '%_absent_) '%_absent_)))
         (mc-val (getf args ':method-combination))
         (mcls-p (not (eq (getf args ':method-class '%_absent_) '%_absent_)))
         (mcls-val (getf args ':method-class))
         (decls-p (not (eq (getf args ':declarations '%_absent_) '%_absent_)))
         (decls-val (getf args ':declarations))
         (doc-p (not (eq (getf args ':documentation '%_absent_) '%_absent_)))
         (doc-val (getf args ':documentation)))
    (when mcls-p
      (let ((m-cls (if (symbolp mcls-val) (cl:find-class mcls-val) mcls-val)))
        (rlisp-clos::%set-gf-method-class target m-cls)))
    (when ll-p
      (let* ((parsed (%parse-gf-ll-info lambda-list))
             (req-vars (getf parsed ':req-vars))
             (req-n (length req-vars))
             (opt-n (getf parsed ':opt-count))
             (rest-p (getf parsed ':rest-p))
             (key-p (getf parsed ':key-p))
             (key-names (getf parsed ':key-names))
             (aok-p (getf parsed ':allow-other-keys-p))
             (apo-idx (rlisp-clos::%compute-apo-indices req-vars (when apo-p apo-val))))
        (dolist (m (rlisp-clos::%gf-methods target))
          (unless (= (length (rlisp-clos::%m-specializers m)) req-n)
            (rlisp-clos::%err "New lambda list incompatible with existing methods on generic function"
                              function-name)))
        (rlisp-clos::%set-gf-lambda-list target lambda-list)
        (rlisp-clos::%set-gf-req-count target req-n)
        (rlisp-clos::%set-gf-opt-count target opt-n)
        (rlisp-clos::%set-gf-rest-p target rest-p)
        (rlisp-clos::%set-gf-key-p target key-p)
        (rlisp-clos::%set-gf-key-names target key-names)
        (rlisp-clos::%set-gf-allow-other-p target aok-p)
        (rlisp-clos::%set-gf-apo target apo-idx)
        (rlisp-clos::%set-gf-pic4
         target
         (if (> req-n 0)
             (rlisp-clos::%rt-make-pic4
              req-n
              (lambda (a) (rlisp-clos::%resolve-effective-runner target a)))
             nil))))
    (when (and apo-p (not ll-p))
      (let* ((ll (rlisp-clos::%gf-lambda-list target))
             (parsed (%parse-gf-ll-info ll))
             (apo-idx (rlisp-clos::%compute-apo-indices (getf parsed ':req-vars) apo-val)))
        (rlisp-clos::%set-gf-apo target apo-idx)))
    (when mc-p
      (let* ((mc-name (if (consp mc-val) (car mc-val) mc-val))
             (mc-opts (if (consp mc-val) (cdr mc-val) nil)))
        (unless (gethash mc-name rlisp-clos::*%method-combinations*)
          (cl:method-combination-error "Unknown method combination"))
        (rlisp-clos::%set-gf-mc target (find-method-combination target mc-name mc-opts))))
    (when decls-p (rlisp-clos::%set-gf-decls target decls-val))
    (when doc-p (rlisp-clos::%set-gf-doc target doc-val))
    (set-funcallable-instance-function target (compute-discriminating-function target))
    (when (rlisp-clos::%gf-pic4 target)
      (rlisp-clos::%rt-invalidate-pic4 (rlisp-clos::%gf-pic4 target)))
    (when function-name
      (setf (gethash function-name rlisp-clos::*%gf-table*) target)
      (rlisp-clos::%install-gf-fdef function-name target))
    target))

(defun %mop-init-gfs-6 ()
  (%atomic-install-gf
   'ensure-generic-function-using-class
 '(generic-function function-name &key argument-precedence-order declarations documentation
                                      generic-function-class lambda-list method-class
                                      method-combination &allow-other-keys)
 (list
  (%m-spec nil
           '(gf function-name &rest args
             &key (generic-function-class rlisp-clos::*%standard-generic-function-class*)
                  (method-class rlisp-clos::*%standard-method-class*)
             &allow-other-keys)
           (list *%class-null* *%class-t*)
           (lambda (args nm)
             (declare (ignore nm))
             (let* ((function-name (cadr args))
                    (rest-args (cddr args))
                    (gf-cls-spec (or (getf rest-args ':generic-function-class)
                                     rlisp-clos::*%standard-generic-function-class*))
                    (gf-cls (if (symbolp gf-cls-spec) (cl:find-class gf-cls-spec) gf-cls-spec))
                    (m-cls-spec (or (getf rest-args ':method-class)
                                    rlisp-clos::*%standard-method-class*))
                    (m-cls (if (symbolp m-cls-spec) (cl:find-class m-cls-spec) m-cls-spec))
                    (extra (%extract-extra-initargs
                            rest-args
                            '(:argument-precedence-order :declarations :documentation
                              :generic-function-class :lambda-list :method-class
                              :method-combination)))
                    (target (apply #'cl:make-instance gf-cls
                                   :name function-name
                                   :method-class m-cls
                                   :method-combination (%ensure-mc-metaobj 'standard nil)
                                   extra)))
               (push target rlisp-clos::*%all-gfs*)
               (%configure-gf-from-ensure target function-name rest-args)))
           '(:generic-function-class :method-class) t)
  (%m-spec nil
           '(gf function-name &rest args &key generic-function-class &allow-other-keys)
           (list *%class-gf* *%class-t*)
           (lambda (args nm)
             (declare (ignore nm))
             (let* ((gf (car args))
                    (function-name (cadr args))
                    (rest-args (cddr args))
                    (gf-cls-spec (getf rest-args ':generic-function-class))
                    (gf-cls (when gf-cls-spec
                              (if (symbolp gf-cls-spec) (cl:find-class gf-cls-spec) gf-cls-spec))))
               (when (and gf-cls (not (eq (cl:class-of gf) gf-cls)))
                 (cl:change-class gf gf-cls))
               (%configure-gf-from-ensure gf function-name rest-args)
               (map-dependents gf (lambda (dep) (apply #'update-dependent gf dep rest-args)))
               gf))
           '(:generic-function-class) t)
  (%m-spec nil
           '(gf function-name &rest args)
           (list *%class-fn* *%class-t*)
           (lambda (args nm)
             (let ((gf (rlisp-clos::%resolve-gf (car args))))
               (if gf
                   (apply #'ensure-generic-function-using-class gf (cdr args))
                   (rlisp-clos::%invoke-next-method-dyn args nil nm))))
           nil t)))

;;; ---- 7. MAKE-METHOD-LAMBDA (100% eval-free) & DEFMETHOD / DEFCLASS Upgrades ----

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun %ensure-allow-other-keys-in-ll (ll)
    (if (and (member '&key ll :test #'eq)
             (not (member '&allow-other-keys ll :test #'eq)))
        (let ((aux-pos nil)
              (cur ll)
              (pre nil))
          (tagbody
           lp
             (when (consp cur)
               (if (eq (car cur) '&aux)
                   (setq aux-pos cur)
                   (progn (push (car cur) pre) (setq cur (cdr cur)) (go lp)))))
          (append (nreverse pre) (list '&allow-other-keys) aux-pos))
        ll))

  (defun %default-make-method-lambda-form (lambda-expr)
    (unless (and (consp lambda-expr) (eq (car lambda-expr) 'lambda) (consp (cdr lambda-expr)))
      (rlisp-clos::%err "make-method-lambda: expected (lambda ...)" lambda-expr))
    (let* ((ll (cadr lambda-expr))
           (body (cddr lambda-expr))
           (split (rlisp-clos::%split-method-body body))
           (decls (cadr split))
           (forms (caddr split))
           (inner-ll (%ensure-allow-other-keys-in-ll ll)))
      (values
       `(lambda (.method-args. .next-methods.)
          (flet ((cl:next-method-p () (not (null .next-methods.)))
                 (cl:call-next-method (&rest %cnm-args)
                   (rlisp-clos::%invoke-next-method-dyn .method-args. %cnm-args .next-methods.)))
            (apply (lambda ,inner-ll
                     ,@decls
                     ,@forms)
                   .method-args.)))
       nil))))

(%atomic-install-gf
 'make-method-lambda '(generic-function method lambda-expression environment)
 (list
  (%m-spec nil '(gf m lambda-expression env) (list *%class-sgf* *%class-smeth* *%class-t* *%class-t*)
           (lambda (args nm)
             (declare (ignore nm))
             (%default-make-method-lambda-form (caddr args))))
  (%m-spec nil '(gf m lambda-expression env) (list *%class-fn* *%class-t* *%class-t* *%class-t*)
           (lambda (args nm)
             (let ((gf (rlisp-clos::%resolve-gf (car args))))
               (if gf
                   (make-method-lambda gf (cadr args) (caddr args) (cadddr args))
                   (rlisp-clos::%invoke-next-method-dyn args nil nm))))))))

(defvar *%orig-build-standard-method* #'rlisp-clos::%build-standard-method)

(defun rlisp-clos::%build-standard-method (gf-name quals ord-ll specs keywords aok-p doc runner-fn)
  (if (not *%mop-initialized*)
      (%prim-apply *%orig-build-standard-method*
                   (list gf-name quals ord-ll specs keywords aok-p doc runner-fn))
      (let* ((gf (gethash gf-name rlisp-clos::*%gf-table*))
             (m-cls (if gf (generic-function-method-class gf) rlisp-clos::*%standard-method-class*))
             (m (cl:make-instance m-cls
                                  :qualifiers quals
                                  :lambda-list ord-ll
                                  :specializers specs
                                  :function runner-fn
                                  :keywords keywords
                                  :allow-other-keys-p aok-p
                                  :documentation doc)))
        (setf (gethash m *%legacy-4arg-methods*) t)
        m)))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *%mop-compile-time-mml-ready* nil)

  (defun rlisp-clos::%expand-method-lambda (sll body &optional gf-name)
    (let* ((parsed (rlisp-clos::%parse-specialized-lambda-list sll))
           (split (rlisp-clos::%split-method-body body))
           (doc (car split))
           (decls (cadr split))
           (forms (caddr split))
           (spec-exprs
            (mapcar (lambda (sp)
                      (cond
                        ((and (consp sp) (eq (car sp) 'eql)
                              (consp (cdr sp)) (null (cddr sp)))
                         `(intern-eql-specializer ,(cadr sp)))
                        ((symbolp sp)
                         `(or (cl:find-class ',sp nil)
                              (rlisp-mop::%make-forward-referenced-class ',sp)))
                        (t (rlisp-clos::%err "defmethod: invalid specializer" sp))))
                    (getf parsed ':req-specs)))
           (base-lambda `(lambda ,(getf parsed ':inner-ll)
                           ,@decls
                           ,@forms))
           (runner-info
            (if *%mop-compile-time-mml-ready*
                (let* ((gf-tbl rlisp-clos::*%gf-table*)
                       (gf-proto (or (and gf-name gf-tbl (gethash gf-name gf-tbl))
                                     (class-prototype rlisp-clos::*%standard-generic-function-class*)))
                       (m-cls (generic-function-method-class gf-proto))
                       (m-proto (class-prototype m-cls)))
                  (multiple-value-list (make-method-lambda gf-proto m-proto base-lambda nil)))
                (multiple-value-list (%default-make-method-lambda-form base-lambda)))))
      (list parsed doc spec-exprs (car runner-info) (cadr runner-info))))

  (defun %mop-parse-slot-spec (spec)
    (cond
      ((symbolp spec)
       (when (or (null spec) (eq spec t) (keywordp spec))
         (rlisp-clos::%err "defclass: invalid slot name" spec))
       (list ':name spec ':has-initform nil ':initform nil
             ':initargs nil ':readers nil ':writers nil
             ':allocation ':instance ':has-alloc nil
             ':type t ':has-type nil ':doc nil ':has-doc nil
             ':extra-alist nil))
      ((consp spec)
       (let ((nm (car spec))
             (opts (cdr spec))
             (has-initform nil) (initform nil)
             (initargs nil) (readers nil) (writers nil)
             (alloc ':instance) (has-alloc nil)
             (ty t) (has-type nil)
             (doc nil) (has-doc nil)
             (extra-alist nil))
         (unless (and (symbolp nm) (not (null nm)) (not (eq nm t)) (not (keywordp nm)))
           (rlisp-clos::%err "defclass: invalid slot name" nm))
         (let ((cur opts))
           (tagbody
            lp
              (when (consp cur)
                (unless (consp (cdr cur))
                  (rlisp-clos::%err "defclass: odd slot option list" spec))
                (let ((k (car cur))
                      (v (cadr cur)))
                  (case k
                    (:reader
                     (unless (symbolp v) (rlisp-clos::%err "defclass: :reader must be symbol" v))
                     (push v readers))
                    (:writer
                     (unless (or (symbolp v)
                                 (and (consp v) (eq (car v) 'setf) (consp (cdr v))
                                      (symbolp (cadr v)) (null (cddr v))))
                       (rlisp-clos::%err "defclass: invalid :writer name" v))
                     (push v writers))
                    (:accessor
                     (unless (symbolp v) (rlisp-clos::%err "defclass: :accessor must be symbol" v))
                     (push v readers)
                     (push (list 'setf v) writers))
                    (:initarg
                     (unless (symbolp v) (rlisp-clos::%err "defclass: :initarg must be symbol" v))
                     (push v initargs))
                    (:initform
                     (when has-initform (rlisp-clos::%err "defclass: duplicate :initform in slot" nm))
                     (setq has-initform t)
                     (setq initform v))
                    (:allocation
                     (when has-alloc (rlisp-clos::%err "defclass: duplicate :allocation in slot" nm))
                     (setq has-alloc t)
                     (setq alloc v))
                    (:type
                     (when has-type (rlisp-clos::%err "defclass: duplicate :type in slot" nm))
                     (setq has-type t)
                     (setq ty v))
                    (:documentation
                     (when has-doc (rlisp-clos::%err "defclass: duplicate :documentation in slot" nm))
                     (unless (stringp v) (rlisp-clos::%err "defclass: :documentation must be string" v))
                     (setq has-doc t)
                     (setq doc v))
                    (otherwise
                     (let ((cell (assoc k extra-alist :test #'eq)))
                       (if cell
                           (setf (cdr cell)
                                 (if (and (consp (cdr cell)) (eq (cadr cell) ':single))
                                     (list ':multi (cddr cell) v)
                                     (cons ':multi (append (cddr cell) (list v)))))
                           (push (cons k (cons ':single v)) extra-alist))))))
                (setq cur (cddr cur))
                (go lp))))
         (list ':name nm
               ':has-initform has-initform ':initform initform
               ':initargs (nreverse initargs)
               ':readers (nreverse readers)
               ':writers (nreverse writers)
               ':allocation alloc ':has-alloc has-alloc
               ':type ty ':has-type has-type
               ':doc doc ':has-doc has-doc
               ':extra-alist (nreverse extra-alist))))
      (t (rlisp-clos::%err "defclass: invalid slot specifier" spec))))

  (defun %mop-parse-class-options (options)
    (let ((has-doc nil) (doc nil)
          (has-meta nil) (meta nil)
          (has-dinit nil) (dinit nil)
          (extra-opts nil))
      (dolist (opt options)
        (unless (consp opt)
          (rlisp-clos::%err "defclass: invalid class option" opt))
        (case (car opt)
          (:documentation
           (when has-doc (rlisp-clos::%err "defclass: duplicate :documentation option"))
           (unless (and (consp (cdr opt)) (null (cddr opt)) (stringp (cadr opt)))
             (rlisp-clos::%err "defclass: invalid :documentation option" opt))
           (setq has-doc t)
           (setq doc (cadr opt)))
          (:metaclass
           (when has-meta (rlisp-clos::%err "defclass: duplicate :metaclass option"))
           (unless (and (consp (cdr opt)) (null (cddr opt)) (symbolp (cadr opt)))
             (rlisp-clos::%err "defclass: invalid :metaclass option" opt))
           (setq has-meta t)
           (setq meta (cadr opt)))
          (:default-initargs
           (when has-dinit (rlisp-clos::%err "defclass: duplicate :default-initargs option"))
           (setq has-dinit t)
           (let ((cur (cdr opt))
                 (pairs nil))
             (tagbody
              lp
                (when (consp cur)
                  (unless (and (consp (cdr cur)) (symbolp (car cur)))
                    (rlisp-clos::%err "defclass: malformed :default-initargs" opt))
                  (push (list (car cur) (cadr cur)) pairs)
                  (setq cur (cddr cur))
                  (go lp)))
             (setq dinit (nreverse pairs))))
          (otherwise
           (push (cons (car opt) (cdr opt)) extra-opts))))
      (list has-doc doc has-meta meta has-dinit dinit (nreverse extra-opts))))

) ;; end eval-when

(defmacro cl:defclass (name direct-superclasses direct-slots &rest options)
  (unless (symbolp name)
    (rlisp-clos::%err "defclass: class name must be a symbol" name))
  (let* ((parsed-slots (mapcar #'%mop-parse-slot-spec direct-slots))
         (parsed-opts (%mop-parse-class-options options))
         (has-doc (car parsed-opts))
         (doc (cadr parsed-opts))
         (has-meta (caddr parsed-opts))
         (meta (cadddr parsed-opts))
         (has-dinit (car (cddddr parsed-opts)))
         (dinit (cadr (cddddr parsed-opts)))
         (extra-opts (caddr (cddddr parsed-opts))))
    (let ((slot-forms
           (mapcar (lambda (ps)
                     (let ((extra-pairs nil))
                       (dolist (entry (getf ps ':extra-alist))
                         (let ((k (car entry))
                               (v (cdr entry)))
                           (push `',k extra-pairs)
                           (push `',(cdr v) extra-pairs)))
                       (setq extra-pairs (nreverse extra-pairs))
                       `(list ':name ',(getf ps ':name)
                              ':allocation ',(getf ps ':allocation)
                              ,@(when (getf ps ':initargs)
                                  `(':initargs ',(getf ps ':initargs)))
                              ,@(when (getf ps ':readers)
                                  `(':readers ',(getf ps ':readers)))
                              ,@(when (getf ps ':writers)
                                  `(':writers ',(getf ps ':writers)))
                              ,@(when (getf ps ':has-initform)
                                  `(':initform ',(getf ps ':initform)
                                    ':initfunction (lambda () ,(getf ps ':initform))))
                              ,@(when (getf ps ':has-type)
                                  `(':type ',(getf ps ':type)))
                              ,@(when (getf ps ':has-doc)
                                  `(':documentation ,(getf ps ':doc)))
                              ,@extra-pairs)))
                   parsed-slots))
          (extra-cls-forms
           (let ((acc nil))
             (dolist (eo extra-opts)
               (push `',(car eo) acc)
               (push `',(cdr eo) acc))
             (nreverse acc))))
      `(ensure-class ',name
         :direct-superclasses ',direct-superclasses
         :direct-slots (list ,@slot-forms)
         ,@(when has-meta `(:metaclass ',meta))
         ,@(when has-doc `(:documentation ,doc))
         ,@(when has-dinit
             `(:direct-default-initargs
               (list ,@(mapcar (lambda (pair)
                                 `(list ',(car pair) ',(cadr pair) (lambda () ,(cadr pair))))
                               dinit))))
         ,@extra-cls-forms))))

(defmacro cl:defmethod (function-name &rest args)
  (unless (rlisp-clos::%valid-fn-name-p function-name)
    (rlisp-clos::%err "defmethod: invalid function name" function-name))
  (let ((quals nil)
        (cur args))
    (tagbody
     lp
       (when (and (consp cur) (not (listp (car cur))))
         (push (car cur) quals)
         (setq cur (cdr cur))
         (go lp)))
    (unless (consp cur)
      (rlisp-clos::%err "defmethod: missing specialized lambda list" args))
    (setq quals (nreverse quals))
    (let* ((sll (car cur))
           (body (cdr cur))
           (exp (rlisp-clos::%expand-method-lambda sll body function-name))
           (parsed (car exp))
           (doc (cadr exp))
           (spec-exprs (caddr exp))
           (runner-expr (cadddr exp))
           (extra-initargs (car (cddddr exp)))
           (gf-var (gensym "DM-GF"))
           (m-var (gensym "DM-M")))
      `(let ((,gf-var (let ((ex (and (cl:fboundp ',function-name)
                                     (gethash ',function-name rlisp-clos::*%gf-table*))))
                        (if (and ex
                                 (not (and (symbolp ',function-name)
                                           (or (cl:special-operator-p ',function-name)
                                               (rlisp-clos::%symbol-is-macro-p ',function-name))))
                                 (let ((cur-fn (cl:fdefinition ',function-name)))
                                   (or (eq cur-fn ex)
                                       (eq (rlisp-clos::%resolve-gf cur-fn) ex))))
                            ex
                            (cl:ensure-generic-function
                             ',function-name
                             :lambda-list ',(getf parsed ':gf-ll))))))
         (rlisp-clos::%check-ll-congruence-fast
          ,gf-var
          ,(length (getf parsed ':req-vars))
          ,(getf parsed ':opt-count)
          ',(getf parsed ':rest-p)
          ',(getf parsed ':key-p)
          ',(getf parsed ':key-names)
          ',(getf parsed ':allow-other-keys-p))
         (let ((,m-var (cl:make-instance
                        (generic-function-method-class ,gf-var)
                        :qualifiers ',quals
                        :lambda-list ',(getf parsed ':ordinary-ll)
                        :specializers (list ,@spec-exprs)
                        :function ,runner-expr
                        :keywords ',(getf parsed ':key-names)
                        :allow-other-keys-p ',(getf parsed ':allow-other-keys-p)
                        :documentation ',doc
                        ,@extra-initargs)))
           (cl:add-method ,gf-var ,m-var)
           ,m-var)))))

;;; ---- Register Upgraded CL Functions in Function Table ----

(unless (cl::%ctrl-compiled-runtime-p)
  (dolist (pair
           (list (cons 'cl:class-name #'cl:class-name)
                 (cons '(setf cl:class-name) #'(setf cl:class-name))
                 (cons 'cl:make-instance #'cl:make-instance)
                 (cons 'cl:compute-applicable-methods #'cl:compute-applicable-methods)
                 (cons 'cl:method-qualifiers #'cl:method-qualifiers)
                 (cons 'cl:add-method #'cl:add-method)
                 (cons 'cl:remove-method #'cl:remove-method)
                 (cons 'cl:find-method #'cl:find-method)))
    (cl::%clear-fmakunbound (car pair))
    (cl::%set-fdef-entry (car pair) (cdr pair))))

;;; ---- Upgrade Existing GFs to Fast Nested Hash Discriminating Functions ----

(defun %mop-init ()
  (cl::%cond-ensure-init)
  (unless *%dependents-table*
    (setq *%dependents-table* (make-hash-table :test #'eq)))
  (unless *%class-prototypes*
    (setq *%class-prototypes* (make-hash-table :test #'eq)))
  (unless *%specializer-direct-methods*
    (setq *%specializer-direct-methods* (make-hash-table :test #'eq)))
  (unless *%mc-metaobj-cache*
    (setq *%mc-metaobj-cache* (make-hash-table :test #'equal)))
  (unless *%legacy-4arg-methods*
    (setq *%legacy-4arg-methods* (make-hash-table :test #'eq)))
  (unless *%gf-discrim-table*
    (setq *%gf-discrim-table* (make-hash-table :test #'eq)))
  (setq *%class-t* rlisp-clos::*%t-class*)
  (setq *%class-fn* (cl:find-class 'cl:function))
  (setq *%class-sym* (cl:find-class 'cl:symbol))
  (setq *%class-null* (cl:find-class 'cl:null))
  (setq *%class-metaobj* rlisp-clos::*%metaobject-class*)
  (setq *%class-spec* rlisp-clos::*%specializer-class*)
  (setq *%class-eql-spec* rlisp-clos::*%eql-specializer-class*)
  (setq *%class-cls* rlisp-clos::*%class-class*)
  (setq *%class-std-cls* rlisp-clos::*%standard-class*)
  (setq *%class-fsc* rlisp-clos::*%funcallable-standard-class*)
  (setq *%class-std-obj* rlisp-clos::*%standard-object-class*)
  (setq *%class-fso* rlisp-clos::*%funcallable-standard-object-class*)
  (setq *%class-sd* rlisp-clos::*%slot-definition-class*)
  (setq *%class-dsd* rlisp-clos::*%standard-direct-slot-definition-class*)
  (setq *%class-esd* rlisp-clos::*%standard-effective-slot-definition-class*)
  (setq *%class-gf* rlisp-clos::*%generic-function-class*)
  (setq *%class-sgf* rlisp-clos::*%standard-generic-function-class*)
  (setq *%class-meth* rlisp-clos::*%method-class*)
  (setq *%class-smeth* rlisp-clos::*%standard-method-class*)
  (setq *%class-mc* rlisp-clos::*%method-combination-class*)
  (setq *%mop-initialized* t)
  (%record-existing-clos-state)
  (%mop-init-classes)
  (%mop-init-gfs-1)
  (%mop-init-gfs-2)
  (%mop-init-gfs-3)
  (%mop-init-gfs-4)
  (setq rlisp-clos::*%install-accessor-methods-hook* #'%mop-install-accessor-methods)
  (%mop-init-gfs-5)
  (%mop-init-gfs-6)
  (let ((std-mc (%ensure-mc-metaobj 'standard nil)))
    (dolist (gf rlisp-clos::*%all-gfs*)
      (when (equal (rlisp-clos::%gf-mc gf) '(standard))
        (rlisp-clos::%set-gf-mc gf std-mc))
      (let ((df (%make-standard-df gf)))
        (setf (gethash gf *%gf-discrim-table*) df)
        (rlisp-clos::%rt-set-funcallable-fn gf df)))))

(if (cl::%ctrl-compiled-runtime-p)
    (progn
      (setq *%mop-initialized* nil)
      (cl::%register-subsys 6 #'%mop-init))
    (%mop-init))

(setq *%mop-compile-time-mml-ready* t)

(in-package "COMMON-LISP")
