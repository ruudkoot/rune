;;;; ANSI Common Lisp Chapter 7: Object System (CLOS Part 1 — M17).
;;;; Metaobject-first bootstrap, built-in & structure classes, CLHS §4.3.5 CPL,
;;;; DEFCLASS / ENSURE-CLASS, slots (:instance / :class), instance lifecycle.
;;;; 100% eval-free; internal MOP symbols kept in RLISP-CLOS (no CL export leakage).

(defpackage "RLISP-CLOS"
  (:use "COMMON-LISP")
  (:export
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
   "EXTRACT-SPECIALIZER-NAMES"
   "METHOD-COMBINATION"
   "FIND-GENERIC-FUNCTION"
   "*%CLOS-GF-READY*"
   "*%CLOS-NATIVE-OK*"
   "*%GF-DISPATCH-HOOK*"
   "*%ALLOCATE-INSTANCE-HOOK*"
   "*%INITIALIZE-INSTANCE-HOOK*"
   "*%SHARED-INITIALIZE-HOOK*"
   "*%REINITIALIZE-INSTANCE-HOOK*"
   "*%SLOT-MISSING-HOOK*"
   "*%SLOT-UNBOUND-HOOK*"
   "*%SLOT-VALUE-USING-CLASS-HOOK*"
   "*%SETF-SLOT-VALUE-USING-CLASS-HOOK*"
   "*%SLOT-BOUNDP-USING-CLASS-HOOK*"
   "*%SLOT-MAKUNBOUND-USING-CLASS-HOOK*"))

(in-package "RLISP-CLOS")

;;; ---- Runtime Backend Abstraction (ClClosRt primitives vs ClInterp fallback) ----

;; Native %CLOS-* backend enabled for both ClInterp and compiled runevm.
(defvar *%clos-native-ok* t)
(defvar *%unbound-sentinel* (list ':clos-unbound))
(defvar *%rt-wrapper-seq* 0)
(defvar *%rt-instance-seq* 0)

(defun %list->vec (lst)
  (let* ((n (length lst))
         (v (make-array n))
         (i 0))
    (dolist (x lst)
      (setf (svref v i) x)
      (setq i (1+ i)))
    v))

(defun %vec->list (vec)
  (let ((i (1- (length vec)))
        (acc nil))
    (tagbody
     lp
       (when (>= i 0)
         (push (svref vec i) acc)
         (setq i (1- i))
         (go lp)))
    acc))

(defun %rt-make-wrapper (class-obj class-name slot-names &optional update-fn)
  (if *%clos-native-ok*
      (cl::%clos-make-wrapper class-obj class-name slot-names update-fn)
      (progn
        (setq *%rt-wrapper-seq* (1+ *%rt-wrapper-seq*))
        (let ((vec (make-array 7)))
          (setf (svref vec 0) '%__rlisp-clos-wrapper__)
          (setf (svref vec 1) *%rt-wrapper-seq*)
          (setf (svref vec 2) class-obj)
          (setf (svref vec 3) class-name)
          (setf (svref vec 4) (%list->vec slot-names))
          (setf (svref vec 5) nil)
          (setf (svref vec 6) update-fn)
          vec))))

(defun %rt-wrapper-id (w)
  (if *%clos-native-ok*
      (cl::%clos-wrapper-id w)
      (svref w 1)))

(defun %rt-wrapper-obsolete-p (w)
  (if *%clos-native-ok*
      (cl::%clos-wrapper-obsolete-p w)
      (svref w 5)))

(defun %rt-mark-obsolete (w)
  (if *%clos-native-ok*
      (cl::%clos-mark-obsolete w)
      (progn (setf (svref w 5) t) nil)))

(defun %rt-wrapper-class (w)
  (if *%clos-native-ok*
      (cl::%clos-wrapper-class w)
      (svref w 2)))

(defun %rt-set-wrapper-class (w cls)
  (if *%clos-native-ok*
      (cl::%clos-set-wrapper-class w cls)
      (setf (svref w 2) cls)))

(defun %rt-wrapper-class-name (w)
  (if *%clos-native-ok*
      (cl::%clos-wrapper-class-name w)
      (svref w 3)))

(defun %rt-wrapper-slot-names (w)
  (if *%clos-native-ok*
      (cl::%clos-wrapper-slot-names w)
      (%vec->list (svref w 4))))

(defun %rt-set-wrapper-update-fn (w fn)
  (if *%clos-native-ok*
      (cl::%clos-set-wrapper-update-fn w fn)
      (progn (setf (svref w 6) fn) nil)))

(defun %rt-make-instance (w n-slots &optional funcallable-fn)
  (if *%clos-native-ok*
      (cl::%clos-make-instance w n-slots funcallable-fn)
      (progn
        (setq *%rt-instance-seq* (1+ *%rt-instance-seq*))
        (let ((vec (make-array 5))
              (slots (make-array (if (< n-slots 0) 0 n-slots) :initial-element *%unbound-sentinel*)))
          (setf (svref vec 0) '%__rlisp-clos-instance__)
          (setf (svref vec 1) *%rt-instance-seq*)
          (setf (svref vec 2) w)
          (setf (svref vec 3) slots)
          (setf (svref vec 4) funcallable-fn)
          vec))))

(defun %rt-instance-p (x)
  (if *%clos-native-ok*
      (cl::%clos-instance-p x)
      (and (simple-vector-p x)
           (= (cl::%prim-length x) 5)
           (eq (svref x 0) '%__rlisp-clos-instance__))))

(defun %rt-ensure-current (inst)
  (if *%clos-native-ok*
      (cl::%clos-ensure-current inst)
      (let ((w (svref inst 2)))
        (when (svref w 5)
          (let ((fn (svref w 6)))
            (when fn
              (funcall fn inst))))
        (svref inst 2))))

(defun %rt-instance-wrapper (inst)
  (if *%clos-native-ok*
      (cl::%clos-instance-wrapper inst)
      (svref inst 2)))

(defun %rt-instance-class (inst)
  (if *%clos-native-ok*
      (cl::%clos-instance-class inst)
      (%rt-wrapper-class (%rt-ensure-current inst))))

(defun %rt-instance-slot-count (inst)
  (if *%clos-native-ok*
      (cl::%clos-instance-slot-count inst)
      (length (svref inst 3))))

(defun %rt-slot-index (w slot-sym)
  (if *%clos-native-ok*
      (cl::%clos-slot-index w slot-sym)
      (let* ((vec (svref w 4))
             (n (length vec))
             (i 0)
             (found nil))
        (tagbody
         lp
           (when (and (null found) (< i n))
             (if (eq (svref vec i) slot-sym)
                 (setq found i)
                 (progn (setq i (1+ i)) (go lp)))))
        found)))

(defun %rt-slot-ref-or (inst idx fallback)
  (if *%clos-native-ok*
      (cl::%clos-slot-ref-or inst idx fallback)
      (let ((v (svref (svref inst 3) idx)))
        (if (eq v *%unbound-sentinel*) fallback v))))

(defun %rt-slot-set-at (inst idx val)
  (if *%clos-native-ok*
      (cl::%clos-slot-set-at inst idx val)
      (setf (svref (svref inst 3) idx) val)))

(defun %rt-slot-boundp-at (inst idx)
  (if *%clos-native-ok*
      (cl::%clos-slot-boundp-at inst idx)
      (not (eq (svref (svref inst 3) idx) *%unbound-sentinel*))))

(defun %rt-slot-makunbound-at (inst idx)
  (if *%clos-native-ok*
      (cl::%clos-slot-makunbound-at inst idx)
      (progn
        (setf (svref (svref inst 3) idx) *%unbound-sentinel*)
        inst)))

(defun %rt-reset-slots (inst new-w new-len idx-val-alist)
  (if *%clos-native-ok*
      (cl::%clos-reset-slots inst new-w new-len idx-val-alist)
      (let ((arr (make-array (if (< new-len 0) 0 new-len) :initial-element *%unbound-sentinel*)))
        (dolist (pair idx-val-alist)
          (setf (svref arr (car pair)) (cdr pair)))
        (setf (svref inst 3) arr)
        (setf (svref inst 2) new-w)
        inst)))

(defun %rt-set-funcallable-fn (inst fn)
  (if *%clos-native-ok*
      (cl::%clos-set-funcallable-fn inst fn)
      (progn (setf (svref inst 4) fn) inst)))

(defun %rt-funcallable-p (x)
  (if *%clos-native-ok*
      (cl::%clos-funcallable-p x)
      (and (%rt-instance-p x) (not (null (svref x 4))))))

(defun %rt-pic4-key (v)
  (cond
    ((%rt-instance-p v) (%rt-wrapper-id (%rt-ensure-current v)))
    (t (%rt-wrapper-id (%cls-wrapper (cl:class-of v))))))

(defun %rt-make-pic4 (arity resolve-fn)
  (if *%clos-native-ok*
      (cl::%clos-make-pic4 arity resolve-fn)
      (let ((p (make-array 6)))
        (setf (svref p 0) '%__rlisp-pic4__)
        (setf (svref p 1) arity)
        (setf (svref p 2) (make-array 4 :initial-element nil))
        (setf (svref p 3) (make-array 4 :initial-element nil))
        (setf (svref p 4) 0)
        (setf (svref p 5) resolve-fn)
        p)))

(defun %rt-invalidate-pic4 (pic)
  (if *%clos-native-ok*
      (cl::%clos-invalidate-pic4 pic)
      (let ((ks (svref pic 2))
            (fns (svref pic 3)))
        (dotimes (i 4)
          (setf (svref ks i) nil)
          (setf (svref fns i) nil))
        (setf (svref pic 4) 0)
        nil)))

(defun %rt-pic4-keys-match-p (cached-keys args arity)
  (and cached-keys
       (let ((cur-args args)
             (cur-keys cached-keys)
             (i 0)
             (ok t))
         (tagbody
          lp
            (when (and ok (< i arity))
              (if (and (consp cur-args) (consp cur-keys)
                       (eql (%rt-pic4-key (car cur-args)) (car cur-keys)))
                  (progn
                    (setq cur-args (cdr cur-args))
                    (setq cur-keys (cdr cur-keys))
                    (setq i (1+ i))
                    (go lp))
                  (setq ok nil))))
         ok)))

(defun %rt-pic4-extract-keys (args arity)
  (let ((acc nil)
        (cur args)
        (i 0))
    (tagbody
     lp
       (when (and (< i arity) (consp cur))
         (push (%rt-pic4-key (car cur)) acc)
         (setq cur (cdr cur))
         (setq i (1+ i))
         (go lp)))
    (nreverse acc)))

(defun %rt-pic4-dispatch (pic args)
  (if *%clos-native-ok*
      (let ((n (length args)))
        (case n
          (0 (cl::%clos-pic4-dispatch pic))
          (1 (cl::%clos-pic4-dispatch pic (car args)))
          (2 (cl::%clos-pic4-dispatch pic (car args) (cadr args)))
          (3 (cl::%clos-pic4-dispatch pic (car args) (cadr args) (caddr args)))
          (4 (cl::%clos-pic4-dispatch pic (car args) (cadr args) (caddr args) (cadddr args)))
          (5 (cl::%clos-pic4-dispatch pic (nth 0 args) (nth 1 args) (nth 2 args) (nth 3 args) (nth 4 args)))
          (6 (cl::%clos-pic4-dispatch pic (nth 0 args) (nth 1 args) (nth 2 args) (nth 3 args) (nth 4 args) (nth 5 args)))
          (7 (cl::%clos-pic4-dispatch pic (nth 0 args) (nth 1 args) (nth 2 args) (nth 3 args) (nth 4 args) (nth 5 args) (nth 6 args)))
          (8 (cl::%clos-pic4-dispatch pic (nth 0 args) (nth 1 args) (nth 2 args) (nth 3 args) (nth 4 args) (nth 5 args) (nth 6 args) (nth 7 args)))
          (otherwise (%err "%rt-pic4-dispatch: too many arguments" n))))
      (let* ((arity (svref pic 1))
             (ks (svref pic 2))
             (fns (svref pic 3))
             (hit-fn nil))
        (when (>= (length args) arity)
          (dotimes (i 4)
            (when (and (svref fns i) (%rt-pic4-keys-match-p (svref ks i) args arity))
              (setq hit-fn (svref fns i))
              (return))))
        (if hit-fn
            (apply hit-fn args)
            (let* ((resolved (funcall (svref pic 5) args))
                   (slot (svref pic 4)))
              (when (>= (length args) arity)
                (setf (svref ks slot) (%rt-pic4-extract-keys args arity))
                (setf (svref fns slot) resolved)
                (setf (svref pic 4) (mod (1+ slot) 4)))
              (apply resolved args))))))

;;; ---- Extension / Generic-Function Hooks (upgraded by M18/M19) ----

(defvar *%gf-dispatch-hook* nil)
(defvar *%make-instance-hook* nil)
(defvar *%allocate-instance-hook* nil)
(defvar *%initialize-instance-hook* nil)
(defvar *%shared-initialize-hook* nil)
(defvar *%reinitialize-instance-hook* nil)
(defvar *%slot-missing-hook* nil)
(defvar *%slot-unbound-hook* nil)
(defvar *%slot-value-using-class-hook* nil)
(defvar *%setf-slot-value-using-class-hook* nil)
(defvar *%slot-boundp-using-class-hook* nil)
(defvar *%slot-makunbound-using-class-hook* nil)

;;; ---- Small List / Set Helpers ----

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun %memq (item lst)
    (labels ((lp (xs)
               (cond ((null xs) nil)
                     ((eq item (car xs)) xs)
                     (t (lp (cdr xs))))))
      (lp lst)))

  (defun %remq-one (item lst)
    (let ((acc nil)
          (cur lst))
      (tagbody
       lp
         (when (consp cur)
           (unless (eq item (car cur))
             (push (car cur) acc))
           (setq cur (cdr cur))
           (go lp)))
      (nreverse acc)))

  (defun %assq (key alist)
    (labels ((lp (xs)
               (cond ((null xs) nil)
                     ((eq key (caar xs)) (car xs))
                     (t (lp (cdr xs))))))
      (lp alist)))

  (defun %dedup-eq (lst)
    (let ((acc nil))
      (dolist (x lst)
        (unless (%memq x acc)
          (push x acc)))
      (nreverse acc)))

  (defun %dedup-equal (lst)
    (let ((acc nil))
      (dolist (x lst)
        (unless (member x acc :test #'equal)
          (push x acc)))
      (nreverse acc)))

  (defun %err (msg &optional datum)
    (if datum
        (error (concatenate 'string msg ": " (prin1-to-string datum)))
        (error msg)))

  (defun %prog-err (msg &optional datum)
    (declare (ignore msg datum))
    (error 'program-error)))

;;; ---- Metaobject Slot Layouts & Fast Bootstrap Accessors ----

(defvar *%class-slot-names*
  '(name
    direct-superclasses
    direct-subclasses
    precedence-list
    direct-slots
    effective-slots
    wrapper
    finalized-p
    direct-default-initargs
    default-initargs
    documentation
    shared-slots))

(defvar *%slot-def-slot-names*
  '(name
    initform
    initfunction
    initargs
    allocation
    type
    readers
    writers
    documentation
    location))

(defvar *%eql-spec-slot-names* '(object))

(defvar *%gf-slot-names*
  '(name
    lambda-list
    required-count
    optional-count
    rest-p
    key-p
    key-names
    allow-other-keys-p
    argument-precedence-order
    method-combination
    method-class
    methods
    defgeneric-methods
    declarations
    documentation
    pic4
    has-eql-p))

(defvar *%method-slot-names*
  '(generic-function
    qualifiers
    lambda-list
    specializers
    function
    keywords
    allow-other-keys-p
    documentation))

(defvar *%mc-slot-names* '(name options))

(defun %cls-name (cls) (%rt-slot-ref-or cls 0 nil))
(defun %set-cls-name (cls v) (%rt-slot-set-at cls 0 v))
(defun %cls-direct-supers (cls) (%rt-slot-ref-or cls 1 nil))
(defun %set-cls-direct-supers (cls v) (%rt-slot-set-at cls 1 v))
(defun %cls-direct-subs (cls) (%rt-slot-ref-or cls 2 nil))
(defun %set-cls-direct-subs (cls v) (%rt-slot-set-at cls 2 v))
(defun %cls-cpl (cls) (%rt-slot-ref-or cls 3 nil))
(defun %set-cls-cpl (cls v) (%rt-slot-set-at cls 3 v))
(defun %cls-direct-slots (cls) (%rt-slot-ref-or cls 4 nil))
(defun %set-cls-direct-slots (cls v) (%rt-slot-set-at cls 4 v))
(defun %cls-effective-slots (cls) (%rt-slot-ref-or cls 5 nil))
(defun %set-cls-effective-slots (cls v) (%rt-slot-set-at cls 5 v))
(defun %cls-wrapper (cls) (%rt-slot-ref-or cls 6 nil))
(defun %set-cls-wrapper (cls v) (%rt-slot-set-at cls 6 v))
(defun %cls-finalized-p (cls) (%rt-slot-ref-or cls 7 nil))
(defun %set-cls-finalized-p (cls v) (%rt-slot-set-at cls 7 v))
(defun %cls-direct-default-initargs (cls) (%rt-slot-ref-or cls 8 nil))
(defun %set-cls-direct-default-initargs (cls v) (%rt-slot-set-at cls 8 v))
(defun %cls-default-initargs (cls) (%rt-slot-ref-or cls 9 nil))
(defun %set-cls-default-initargs (cls v) (%rt-slot-set-at cls 9 v))
(defun %cls-doc (cls) (%rt-slot-ref-or cls 10 nil))
(defun %set-cls-doc (cls v) (%rt-slot-set-at cls 10 v))
(defun %cls-shared-slots (cls) (%rt-slot-ref-or cls 11 nil))
(defun %set-cls-shared-slots (cls v) (%rt-slot-set-at cls 11 v))

(defun %sd-name (sd) (%rt-slot-ref-or sd 0 nil))
(defun %sd-initform (sd) (%rt-slot-ref-or sd 1 nil))
(defun %sd-initfn (sd) (%rt-slot-ref-or sd 2 nil))
(defun %sd-initargs (sd) (%rt-slot-ref-or sd 3 nil))
(defun %sd-alloc (sd) (%rt-slot-ref-or sd 4 ':instance))
(defun %sd-type (sd) (%rt-slot-ref-or sd 5 t))
(defun %sd-readers (sd) (%rt-slot-ref-or sd 6 nil))
(defun %sd-writers (sd) (%rt-slot-ref-or sd 7 nil))
(defun %sd-doc (sd) (%rt-slot-ref-or sd 8 nil))
(defun %sd-location (sd) (%rt-slot-ref-or sd 9 nil))
(defun %set-sd-location (sd v) (%rt-slot-set-at sd 9 v))

;;; ---- Global Class Registry & EQL Specializer Registry ----

(defvar *%clos-initialized* t)

(defun %clos-ensure-init ()
  (unless *%clos-initialized*
    (cl::%ensure-subsys 2)))

(defvar *%class-table* (if (cl::%ctrl-compiled-runtime-p) nil (make-hash-table :test #'eq)))
(defvar *%eql-spec-table* (if (cl::%ctrl-compiled-runtime-p) nil (make-hash-table :test #'eql)))

(defvar *%t-class* nil)
(defvar *%standard-object-class* nil)
(defvar *%structure-object-class* nil)
(defvar *%metaobject-class* nil)
(defvar *%specializer-class* nil)
(defvar *%eql-specializer-class* nil)
(defvar *%class-class* nil)
(defvar *%built-in-class* nil)
(defvar *%structure-class* nil)
(defvar *%standard-class* nil)
(defvar *%condition-class* nil)
(defvar *%funcallable-standard-object-class* nil)
(defvar *%funcallable-standard-class* nil)
(defvar *%slot-definition-class* nil)
(defvar *%direct-slot-definition-class* nil)
(defvar *%effective-slot-definition-class* nil)
(defvar *%standard-slot-definition-class* nil)
(defvar *%standard-direct-slot-definition-class* nil)
(defvar *%standard-effective-slot-definition-class* nil)
(defvar *%generic-function-class* nil)
(defvar *%standard-generic-function-class* nil)
(defvar *%method-class* nil)
(defvar *%standard-method-class* nil)
(defvar *%method-combination-class* nil)

(defvar *%accessor-dispatch-table* (if (cl::%ctrl-compiled-runtime-p) nil (make-hash-table :test #'equal)))
(defvar *%method-fast1-table* (if (cl::%ctrl-compiled-runtime-p) nil (make-hash-table :test #'eq)))
(defvar *%method-fast2-table* (if (cl::%ctrl-compiled-runtime-p) nil (make-hash-table :test #'eq)))
(defvar *%method-accessor-table* (if (cl::%ctrl-compiled-runtime-p) nil (make-hash-table :test #'eq)))

(defun %register-method-fast (m arity cnm-p fn)
  (when m
    (cond
      ((= arity 1)
       (when *%method-fast1-table*
         (setf (gethash m *%method-fast1-table*) (cons cnm-p fn))))
      ((= arity 2)
       (when *%method-fast2-table*
         (setf (gethash m *%method-fast2-table*) (cons cnm-p fn))))))
  m)

(defun %register-method-accessor (m slot-name kind)
  (when (and m *%method-accessor-table*)
    (setf (gethash m *%method-accessor-table*) (cons slot-name kind)))
  m)

;;; ---- CLHS §4.3.5 Class Precedence List Topological Sort ----

(defun %collect-all-superclasses (cls)
  (let ((visited nil))
    (labels ((visit (c)
               (unless (%memq c visited)
                 (push c visited)
                 (dolist (sup (%cls-direct-supers c))
                   (visit sup)))))
      (visit cls))
    visited))

(defun %dedup-edges (edges)
  (let ((acc nil))
    (dolist (e edges)
      (let ((u (car e))
            (v (cdr e))
            (dup nil))
        (dolist (a acc)
          (when (and (eq (car a) u) (eq (cdr a) v))
            (setq dup t)
            (return)))
        (unless dup
          (push e acc))))
    (nreverse acc)))

(defun compute-class-precedence-list (class)
  (let* ((all (%collect-all-superclasses class))
         (edges nil))
    ;; Build local precedence order pairs (u . v) meaning u precedes v.
    (dolist (c all)
      (let ((supers (%cls-direct-supers c)))
        (when supers
          (let ((prev c))
            (dolist (s supers)
              (push (cons prev s) edges)
              (setq prev s))))))
    (setq edges (%dedup-edges edges))
    (let ((remaining all)
          (rev-cpl nil))
      (tagbody
       lp
         (when remaining
           ;; Candidates in remaining with no incoming edge from any remaining node.
           (let ((minimal nil))
             (dolist (cand remaining)
               (let ((blocked nil))
                 (dolist (e edges)
                   (when (and (eq (cdr e) cand) (%memq (car e) remaining))
                     (setq blocked t)
                     (return)))
                 (unless blocked
                   (push cand minimal))))
             (when (null minimal)
               (%err "Inconsistent class precedence list" (%cls-name class)))
             (let ((chosen
                    (if (null (cdr minimal))
                        (car minimal)
                        ;; CLHS §4.3.5.2 tie-breaker: most recently added class in partial CPL
                        ;; that has a direct superclass in minimal.
                        (let ((found nil))
                          (dolist (prev rev-cpl)
                            (dolist (ds (%cls-direct-supers prev))
                              (when (%memq ds minimal)
                                (setq found ds)
                                (return)))
                            (when found (return)))
                          (or found (car minimal))))))
               (push chosen rev-cpl)
               (setq remaining (%remq-one chosen remaining))
               (go lp)))))
      (nreverse rev-cpl))))

(defun subclassp (sub sup)
  (cond ((eq sub sup) t)
        ((null sub) nil)
        ((null sup) nil)
        (t (let ((cpl (%cls-cpl sub)))
             (if cpl
                 (if (%memq sup cpl) t nil)
                 (let ((visited nil) (queue (list sub)) (found nil))
                   (tagbody
                    lp
                      (when (and (null found) queue)
                        (let ((cur (pop queue)))
                          (unless (%memq cur visited)
                            (push cur visited)
                            (dolist (p (%cls-direct-supers cur))
                              (if (eq p sup)
                                  (setq found t)
                                  (push p queue)))))
                        (go lp)))
                   found))))))

(defun class-p (x)
  (and (%rt-instance-p x)
       (let ((mc (%rt-instance-class x)))
         (or (eq mc *%standard-class*)
             (eq mc *%built-in-class*)
             (eq mc *%structure-class*)
             (eq mc *%funcallable-standard-class*)
             (and *%class-class* (subclassp mc *%class-class*))))))

;;; ---- Slot Definition Construction & Merging ----

(defun %make-slot-def-inst (metaclass name initform initfn initargs alloc type readers writers doc loc)
  (let* ((w (%cls-wrapper metaclass))
         (inst (%rt-make-instance w 10 nil)))
    (%rt-slot-set-at inst 0 name)
    (%rt-slot-set-at inst 1 initform)
    (%rt-slot-set-at inst 2 initfn)
    (%rt-slot-set-at inst 3 initargs)
    (%rt-slot-set-at inst 4 (or alloc ':instance))
    (%rt-slot-set-at inst 5 (if type type t))
    (%rt-slot-set-at inst 6 readers)
    (%rt-slot-set-at inst 7 writers)
    (%rt-slot-set-at inst 8 doc)
    (%rt-slot-set-at inst 9 loc)
    inst))

(defun %make-direct-slot-def (spec-plist)
  (let ((name nil)
        (initform nil)
        (initfn nil)
        (initargs nil)
        (alloc ':instance)
        (ty t)
        (readers nil)
        (writers nil)
        (doc nil)
        (cur spec-plist))
    (tagbody
     lp
       (when (consp cur)
         (let ((k (car cur))
               (v (cadr cur)))
           (case k
             (:name (setq name v))
             (:initform (setq initform v))
             (:initfunction (setq initfn v))
             (:initargs (setq initargs v))
             (:allocation (when v (setq alloc v)))
             (:type (setq ty (if v v nil)))
             (:readers (setq readers v))
             (:writers (setq writers v))
             (:documentation (setq doc v))))
         (setq cur (cddr cur))
         (go lp)))
    (%make-slot-def-inst *%standard-direct-slot-definition-class*
                         name initform initfn initargs alloc ty readers writers doc nil)))

(defun compute-effective-slot-definition (class name direct-slots)
  (declare (ignore class))
  ;; direct-slots ordered most-specific first (in CPL order).
  (let* ((first-sd (car direct-slots))
         (alloc (%sd-alloc first-sd))
         (initform nil)
         (initfn nil)
         (found-init nil)
         (initargs nil)
         (types nil)
         (doc nil))
    (dolist (sd direct-slots)
      (when (and (not found-init) (%sd-initfn sd))
        (setq found-init t)
        (setq initform (%sd-initform sd))
        (setq initfn (%sd-initfn sd)))
      (dolist (ia (%sd-initargs sd))
        (unless (%memq ia initargs)
          (push ia initargs)))
      (let ((ty (%sd-type sd)))
        (unless (eq ty t)
          (push ty types)))
      (when (and (null doc) (%sd-doc sd))
        (setq doc (%sd-doc sd))))
    (setq initargs (nreverse initargs))
    (setq types (nreverse types))
    (let ((merged-type
           (cond ((null types) t)
                 ((null (cdr types)) (car types))
                 (t (cons 'and types)))))
      (%make-slot-def-inst *%standard-effective-slot-definition-class*
                           name initform initfn initargs alloc merged-type
                           nil nil doc nil))))

(defun %find-inherited-class-slot-cell (class slot-name)
  ;; Search proper superclasses in CPL order for an existing :class shared cell.
  (let ((cpl (cdr (%cls-cpl class)))
        (found nil))
    (dolist (sup cpl)
      (let ((cell (%assq slot-name (%cls-shared-slots sup))))
        (when cell
          ;; Only inherit if sup actually defines or shares this slot as :class.
          (let ((sup-esd nil))
            (dolist (esd (%cls-effective-slots sup))
              (when (eq (%sd-name esd) slot-name)
                (setq sup-esd esd)
                (return)))
            (when (and sup-esd (eq (%sd-alloc sup-esd) ':class))
              (setq found cell)
              (return))))))
    found))

(defun compute-slots (class)
  ;; Gather direct slot definitions in CPL order (most-specific first),
  ;; preserving deterministic slot order (most-general first introduction).
  (let* ((cpl (%cls-cpl class))
         (rev-cpl (reverse cpl))
         (slot-order nil)
         (grouped nil))
    (dolist (c rev-cpl)
      (dolist (dsd (%cls-direct-slots c))
        (let ((nm (%sd-name dsd)))
          (unless (%memq nm slot-order)
            (push nm slot-order)))))
    (setq slot-order (nreverse slot-order))
    (dolist (nm slot-order)
      (let ((dsds nil))
        (dolist (c cpl)
          (dolist (dsd (%cls-direct-slots c))
            (when (eq (%sd-name dsd) nm)
              (push dsd dsds))))
        (push (cons nm (nreverse dsds)) grouped)))
    (setq grouped (nreverse grouped))
    (let ((esds nil)
          (inst-idx 0)
          (shared-alist nil)
          (own-direct (%cls-direct-slots class)))
      (dolist (entry grouped)
        (let* ((nm (car entry))
               (dsds (cdr entry))
               (esd (compute-effective-slot-definition class nm dsds))
               (alloc (%sd-alloc esd)))
          (cond
            ((eq alloc ':instance)
             (%set-sd-location esd inst-idx)
             (setq inst-idx (1+ inst-idx)))
            ((eq alloc ':class)
             ;; If class itself declares a direct slot for nm, allocate a fresh cell;
             ;; otherwise share superclass cell (preserving existing shared state if redefining).
             (let ((has-own nil))
               (dolist (d own-direct)
                 (when (eq (%sd-name d) nm) (setq has-own t) (return)))
               (let ((cell
                      (if has-own
                          (let ((existing (%assq nm (%cls-shared-slots class))))
                            (if existing
                                existing
                                (let ((val (if (%sd-initfn esd)
                                               (funcall (%sd-initfn esd))
                                               *%unbound-sentinel*)))
                                  (cons nm val))))
                          (or (%find-inherited-class-slot-cell class nm)
                              (let ((val (if (%sd-initfn esd)
                                             (funcall (%sd-initfn esd))
                                             *%unbound-sentinel*)))
                                (cons nm val))))))
                 (push cell shared-alist)
                 (%set-sd-location esd cell))))
            (t (%err "Unsupported slot allocation" alloc)))
          (push esd esds)))
      (%set-cls-shared-slots class (nreverse shared-alist))
      (nreverse esds))))

(defun compute-default-initargs (class)
  (let ((cpl (%cls-cpl class))
        (seen nil)
        (res nil))
    (dolist (c cpl)
      (dolist (entry (%cls-direct-default-initargs c))
        (let ((key (car entry)))
          (unless (%memq key seen)
            (push key seen)
            (push entry res)))))
    (nreverse res)))

(defun %instance-slot-names-of (esds)
  (let ((acc nil))
    (dolist (esd esds)
      (when (eq (%sd-alloc esd) ':instance)
        (push (%sd-name esd) acc)))
    (nreverse acc)))

(defvar *%clos-gf-ready* nil)
(defvar *%clos-has-cached-pic* nil)
(defvar *%all-gfs* nil)
(defvar *%gf-table* (if (cl::%ctrl-compiled-runtime-p) nil (make-hash-table :test #'equal)))
(defvar *%method-combinations* (if (cl::%ctrl-compiled-runtime-p) nil (make-hash-table :test #'eq)))
(defvar *%redef-migration-hook* nil)

(defun %invalidate-all-gfs ()
  (when *%clos-has-cached-pic*
    (setq *%clos-has-cached-pic* nil)
    (dolist (gf *%all-gfs*)
      (let ((pic (%rt-slot-ref-or gf 15 nil)))
        (when pic
          (%rt-invalidate-pic4 pic))))))

(defun %make-obsolete-migration-fn (old-wrapper new-class new-esds)
  (lambda (inst)
    (let* ((new-w (%cls-wrapper new-class))
           (new-names (%rt-wrapper-slot-names new-w))
           (old-names (%rt-wrapper-slot-names old-wrapper))
           (n-new (length new-names))
           (init-pairs nil)
           (added nil)
           (discarded nil)
           (plist nil)
           (new-idx 0))
      (dolist (onm old-names)
        (unless (%memq onm new-names)
          (push onm discarded)
          (let ((old-idx (%rt-slot-index old-wrapper onm)))
            (when old-idx
              (let ((v (%rt-slot-ref-or inst old-idx *%unbound-sentinel*)))
                (unless (eq v *%unbound-sentinel*)
                  (push onm plist)
                  (push v plist)))))))
      (setq discarded (nreverse discarded))
      (setq plist (nreverse plist))
      (dolist (esd new-esds)
        (when (eq (%sd-alloc esd) ':instance)
          (let* ((nm (%sd-name esd))
                 (old-idx (%rt-slot-index old-wrapper nm)))
            (if old-idx
                (let ((v (%rt-slot-ref-or inst old-idx *%unbound-sentinel*)))
                  (unless (eq v *%unbound-sentinel*)
                    (push (cons new-idx v) init-pairs)))
                (progn
                  (push nm added)
                  (when (and (null *%redef-migration-hook*) (%sd-initfn esd))
                    (push (cons new-idx (funcall (%sd-initfn esd))) init-pairs)))))
          (setq new-idx (1+ new-idx))))
      (%rt-reset-slots inst new-w n-new (nreverse init-pairs))
      (when *%redef-migration-hook*
        (funcall *%redef-migration-hook* inst (nreverse added) discarded plist)))))

(defvar *%forward-ref-table* (if (cl::%ctrl-compiled-runtime-p) nil (make-hash-table :test #'eq)))

(defun %forward-ref-p (cls)
  (if (gethash cls *%forward-ref-table*) t nil))

(defun %has-forward-ref-super-p (cls)
  (or (%forward-ref-p cls)
      (let ((found nil))
        (dolist (sup (%cls-direct-supers cls))
          (when (%has-forward-ref-super-p sup)
            (setq found t)
            (return)))
        found)))

(defun %ensure-forward-ref-class (name)
  (or (cl:find-class name nil)
      (let ((cls (%bootstrap-make-raw-class *%standard-class* name nil)))
        (setf (gethash cls *%forward-ref-table*) t)
        (when name
          (setf (gethash name *%class-table*) cls))
        cls)))

(defun finalize-inheritance (class)
  (when (%forward-ref-p class)
    (%err "Cannot finalize forward-referenced class" (%cls-name class)))
  (dolist (sup (%cls-direct-supers class))
    (when (%forward-ref-p sup)
      (%err "Cannot finalize class with forward-referenced superclass" (%cls-name sup)))
    (unless (%cls-finalized-p sup)
      (finalize-inheritance sup)))
  (let* ((old-w (%cls-wrapper class))
         (cpl (compute-class-precedence-list class)))
    (%set-cls-cpl class cpl)
    (let* ((esds (compute-slots class))
           (dinit (compute-default-initargs class))
           (inst-names (%instance-slot-names-of esds))
           (new-w (%rt-make-wrapper class (%cls-name class) inst-names nil)))
      (%set-cls-effective-slots class esds)
      (%set-cls-default-initargs class dinit)
      (%set-cls-wrapper class new-w)
      (%set-cls-finalized-p class t)
      (when (and old-w (not (eq old-w new-w)))
        (%rt-set-wrapper-update-fn old-w (%make-obsolete-migration-fn old-w class esds))
        (%rt-mark-obsolete old-w)))
    ;; Propagate finalization to already-finalized subclasses
    (dolist (sub (%cls-direct-subs class))
      (when (%cls-finalized-p sub)
        (finalize-inheritance sub)))
    (%invalidate-all-gfs)
    class))

(defun class-finalized-p (class)
  (if (%cls-finalized-p class) t nil))

;;; ---- Metaobject-First Bootstrap ----

(defun %bootstrap-make-raw-class (metaclass name direct-supers &key doc)
  (let* ((w-meta (%cls-wrapper metaclass))
         (inst (%rt-make-instance w-meta 12 nil)))
    (%set-cls-name inst name)
    (%set-cls-direct-supers inst direct-supers)
    (%set-cls-direct-subs inst nil)
    (%set-cls-cpl inst nil)
    (%set-cls-direct-slots inst nil)
    (%set-cls-effective-slots inst nil)
    (%set-cls-wrapper inst (%rt-make-wrapper inst name nil nil))
    (%set-cls-finalized-p inst nil)
    (%set-cls-direct-default-initargs inst nil)
    (%set-cls-default-initargs inst nil)
    (%set-cls-doc inst doc)
    (%set-cls-shared-slots inst nil)
    (dolist (s direct-supers)
      (let ((subs (%cls-direct-subs s)))
        (unless (%memq inst subs)
          (%set-cls-direct-subs s (cons inst subs)))))
    (when name
      (setf (gethash name *%class-table*) inst))
    inst))

(defun %bootstrap-clos ()
  ;; Step 1: Circular metaobject-first bootstrap of STANDARD-CLASS.
  (let* ((w-std-cls (%rt-make-wrapper nil 'standard-class *%class-slot-names* nil))
         (std-cls (%rt-make-instance w-std-cls (length *%class-slot-names*) nil)))
    (%rt-set-wrapper-class w-std-cls std-cls)
    (%set-cls-name std-cls 'standard-class)
    (%set-cls-direct-supers std-cls nil)
    (%set-cls-direct-subs std-cls nil)
    (%set-cls-cpl std-cls nil)
    (%set-cls-direct-slots std-cls nil)
    (%set-cls-effective-slots std-cls nil)
    (%set-cls-wrapper std-cls w-std-cls)
    (%set-cls-finalized-p std-cls nil)
    (%set-cls-direct-default-initargs std-cls nil)
    (%set-cls-default-initargs std-cls nil)
    (%set-cls-doc std-cls nil)
    (%set-cls-shared-slots std-cls nil)
    (setq *%standard-class* std-cls)
    (setf (gethash 'standard-class *%class-table*) std-cls))

  ;; Step 2: Built-in-class, structure-class, funcallable-standard-class as instances of standard-class.
  (setq *%built-in-class* (%bootstrap-make-raw-class *%standard-class* 'built-in-class nil))
  (%set-cls-wrapper *%built-in-class*
                    (%rt-make-wrapper *%built-in-class* 'built-in-class *%class-slot-names* nil))
  (setq *%structure-class* (%bootstrap-make-raw-class *%standard-class* 'structure-class nil))
  (%set-cls-wrapper *%structure-class*
                    (%rt-make-wrapper *%structure-class* 'structure-class *%class-slot-names* nil))
  (setq *%funcallable-standard-class* (%bootstrap-make-raw-class *%standard-class* 'funcallable-standard-class nil))
  (%set-cls-wrapper *%funcallable-standard-class*
                    (%rt-make-wrapper *%funcallable-standard-class* 'funcallable-standard-class *%class-slot-names* nil))
  (setq *%condition-class* (%bootstrap-make-raw-class *%standard-class* 'condition-class nil))
  (%set-cls-wrapper *%condition-class*
                    (%rt-make-wrapper *%condition-class* 'condition-class *%class-slot-names* nil))

  ;; Step 3: Core class & metaobject hierarchy.
  (setq *%t-class* (%bootstrap-make-raw-class *%built-in-class* 't nil))
  (setq *%standard-object-class* (%bootstrap-make-raw-class *%standard-class* 'standard-object (list *%t-class*)))
  (setq *%structure-object-class* (%bootstrap-make-raw-class *%structure-class* 'structure-object (list *%t-class*)))
  (setq *%metaobject-class* (%bootstrap-make-raw-class *%standard-class* 'metaobject (list *%standard-object-class*)))
  (setq *%specializer-class* (%bootstrap-make-raw-class *%standard-class* 'specializer (list *%metaobject-class*)))
  (setq *%eql-specializer-class* (%bootstrap-make-raw-class *%standard-class* 'eql-specializer (list *%specializer-class*)))
  (setq *%class-class* (%bootstrap-make-raw-class *%standard-class* 'class (list *%specializer-class*)))

  ;; Wire superclasses of the metaclasses now that CLASS exists.
  (%set-cls-direct-supers *%built-in-class* (list *%class-class*))
  (%set-cls-direct-supers *%structure-class* (list *%class-class*))
  (%set-cls-direct-supers *%standard-class* (list *%class-class*))
  (%set-cls-direct-supers *%funcallable-standard-class* (list *%class-class*))
  (%set-cls-direct-supers *%condition-class* (list *%class-class*))
  (%set-cls-direct-subs *%class-class*
                        (list *%built-in-class* *%structure-class*
                              *%standard-class* *%funcallable-standard-class*
                              *%condition-class*))

  ;; Slot-definition metaobject classes.
  (setq *%slot-definition-class*
        (%bootstrap-make-raw-class *%standard-class* 'slot-definition (list *%metaobject-class*)))
  (setq *%direct-slot-definition-class*
        (%bootstrap-make-raw-class *%standard-class* 'direct-slot-definition (list *%slot-definition-class*)))
  (setq *%effective-slot-definition-class*
        (%bootstrap-make-raw-class *%standard-class* 'effective-slot-definition (list *%slot-definition-class*)))
  (setq *%standard-slot-definition-class*
        (%bootstrap-make-raw-class *%standard-class* 'standard-slot-definition (list *%slot-definition-class*)))
  (setq *%standard-direct-slot-definition-class*
        (%bootstrap-make-raw-class *%standard-class* 'standard-direct-slot-definition
                                   (list *%standard-slot-definition-class* *%direct-slot-definition-class*)))
  (setq *%standard-effective-slot-definition-class*
        (%bootstrap-make-raw-class *%standard-class* 'standard-effective-slot-definition
                                   (list *%standard-slot-definition-class* *%effective-slot-definition-class*)))

  ;; Replace wrappers of slot-definition & class metaobjects with proper slot layouts.
  (%set-cls-wrapper *%standard-direct-slot-definition-class*
                    (%rt-make-wrapper *%standard-direct-slot-definition-class*
                                      'standard-direct-slot-definition *%slot-def-slot-names* nil))
  (%set-cls-wrapper *%standard-effective-slot-definition-class*
                    (%rt-make-wrapper *%standard-effective-slot-definition-class*
                                      'standard-effective-slot-definition *%slot-def-slot-names* nil))
  (%set-cls-wrapper *%eql-specializer-class*
                    (%rt-make-wrapper *%eql-specializer-class* 'eql-specializer *%eql-spec-slot-names* nil))

  ;; Give CLASS & STANDARD-SLOT-DEFINITION & EQL-SPECIALIZER direct slots so (slot-value cls 'name) works!
  (labels ((make-dsds (names)
             (mapcar (lambda (nm)
                       (%make-direct-slot-def
                        (list ':name nm ':initargs (list (intern (symbol-name nm) "KEYWORD")) ':allocation ':instance)))
                     names)))
    (%set-cls-direct-slots *%class-class* (make-dsds *%class-slot-names*))
    (%set-cls-direct-slots *%slot-definition-class* (make-dsds *%slot-def-slot-names*))
    (%set-cls-direct-slots *%eql-specializer-class* (make-dsds *%eql-spec-slot-names*)))

  ;; Built-in ANSI value classes (registered before funcallable-standard-object so FUNCTION exists).
  (labels ((reg-bi (nm super-names)
             (let* ((supers (mapcar (lambda (s) (gethash s *%class-table*)) super-names))
                    (c (%bootstrap-make-raw-class *%built-in-class* nm supers)))
               (%set-cls-cpl c (compute-class-precedence-list c))
               (%set-cls-finalized-p c t)
               c)))
    (%set-cls-cpl *%t-class* (list *%t-class*))
    (%set-cls-finalized-p *%t-class* t)
    (reg-bi 'symbol '(t))
    (reg-bi 'sequence '(t))
    (reg-bi 'list '(sequence))
    (reg-bi 'cons '(list))
    (reg-bi 'null '(symbol list))
    (reg-bi 'number '(t))
    (reg-bi 'real '(number))
    (reg-bi 'rational '(real))
    (reg-bi 'integer '(rational))
    (reg-bi 'fixnum '(integer))
    (reg-bi 'bignum '(integer))
    (reg-bi 'ratio '(rational))
    (reg-bi 'float '(real))
    (reg-bi 'single-float '(float))
    (reg-bi 'double-float '(float))
    (reg-bi 'complex '(number))
    (reg-bi 'character '(t))
    (reg-bi 'array '(t))
    (reg-bi 'vector '(array sequence))
    (reg-bi 'string '(vector))
    (reg-bi 'bit-vector '(vector))
    (reg-bi 'hash-table '(t))
    (reg-bi 'function '(t))
    (reg-bi 'package '(t))
    (reg-bi 'readtable '(t))
    (reg-bi 'pathname '(t))
    (reg-bi 'logical-pathname '(pathname))
    (reg-bi 'stream '(t))
    (reg-bi 'file-stream '(stream))
    (reg-bi 'string-stream '(stream))
    (reg-bi 'synonym-stream '(stream))
    (reg-bi 'broadcast-stream '(stream))
    (reg-bi 'concatenated-stream '(stream))
    (reg-bi 'two-way-stream '(stream))
    (reg-bi 'echo-stream '(stream))
    (reg-bi 'random-state '(t))
    (reg-bi 'restart '(t))
    (reg-bi 'condition '(t))
    (reg-bi 'serious-condition '(condition))
    (reg-bi 'error '(serious-condition))
    (reg-bi 'simple-error '(error))
    (reg-bi 'type-error '(error))
    (reg-bi 'cell-error '(error))
    (reg-bi 'unbound-slot '(cell-error))
    (reg-bi 'program-error '(error))
    (reg-bi 'control-error '(error)))

  ;; Funcallable-standard-object inherits from standard-object and function.
  (setq *%funcallable-standard-object-class*
        (%bootstrap-make-raw-class *%standard-class* 'funcallable-standard-object
                                   (list *%standard-object-class* (gethash 'function *%class-table*))))

  ;; Generic-function / method / method-combination classes (M18).
  (let* ((gf (%bootstrap-make-raw-class *%funcallable-standard-class* 'generic-function
                                        (list *%metaobject-class* *%funcallable-standard-object-class*)))
         (sgf (%bootstrap-make-raw-class *%funcallable-standard-class* 'standard-generic-function (list gf)))
         (meth (%bootstrap-make-raw-class *%standard-class* 'method (list *%metaobject-class*)))
         (smeth (%bootstrap-make-raw-class *%standard-class* 'standard-method (list meth)))
         (mc (%bootstrap-make-raw-class *%standard-class* 'method-combination (list *%metaobject-class*))))
    (labels ((make-dsds (names)
               (mapcar (lambda (nm)
                         (%make-direct-slot-def
                          (list ':name nm ':initargs (list (intern (symbol-name nm) "KEYWORD")) ':allocation ':instance)))
                       names)))
      (%set-cls-direct-slots gf (make-dsds *%gf-slot-names*))
      (%set-cls-direct-slots meth (make-dsds *%method-slot-names*))
      (%set-cls-direct-slots mc (make-dsds *%mc-slot-names*)))
    (setq *%generic-function-class* gf)
    (setq *%standard-generic-function-class* sgf)
    (setq *%method-class* meth)
    (setq *%standard-method-class* smeth)
    (setq *%method-combination-class* mc))

  ;; Finalize all bootstrap standard classes in order (saving existing wrappers for already-allocated metaobjects).
  (dolist (c (list *%standard-object-class*
                   *%structure-object-class*
                   *%metaobject-class*
                   *%specializer-class*
                   *%eql-specializer-class*
                   *%class-class*
                   *%built-in-class*
                   *%structure-class*
                   *%standard-class*
                   *%funcallable-standard-class*
                   *%condition-class*
                   *%slot-definition-class*
                   *%direct-slot-definition-class*
                   *%effective-slot-definition-class*
                   *%standard-slot-definition-class*
                   *%standard-direct-slot-definition-class*
                   *%standard-effective-slot-definition-class*
                   *%funcallable-standard-object-class*
                   *%generic-function-class*
                   *%standard-generic-function-class*
                   *%method-class*
                   *%standard-method-class*
                   *%method-combination-class*))
    (let ((existing-w (%cls-wrapper c)))
      (%set-cls-cpl c (compute-class-precedence-list c))
      (%set-cls-effective-slots c (compute-slots c))
      (%set-cls-default-initargs c (compute-default-initargs c))
      ;; Preserve bootstrap wrapper identity on already-instantiated metaobjects
      ;; (whose instances were allocated during bootstrap before finalize).
      (let ((esd-names (%instance-slot-names-of (%cls-effective-slots c))))
        (when (or (null existing-w)
                  (not (equal (%rt-wrapper-slot-names existing-w) esd-names)))
          (unless (or (eq c *%standard-class*)
                      (eq c *%built-in-class*)
                      (eq c *%structure-class*)
                      (eq c *%funcallable-standard-class*)
                      (eq c *%condition-class*)
                      (eq c *%standard-direct-slot-definition-class*)
                      (eq c *%standard-effective-slot-definition-class*))
            (%set-cls-wrapper c (%rt-make-wrapper c (%cls-name c) esd-names nil)))))
      (%set-cls-finalized-p c t))))

;;; ---- Structure-Class Materialization (defstruct integration) ----

(defun %materialize-structure-class (sym desc)
  (let* ((parent-sym (or (cl::%ds-desc-parent desc) 'structure-object))
         (parent-cls (cl:find-class parent-sym))
         (dsds (mapcar (lambda (slot-desc)
                         (let* ((snm (cl::%ds-slot-name slot-desc))
                                (sif (cl::%ds-slot-initform slot-desc))
                                (sty (cl::%ds-slot-type slot-desc)))
                           (%make-slot-def-inst *%standard-direct-slot-definition-class*
                                                snm sif nil
                                                (list (intern (symbol-name snm) "KEYWORD"))
                                                ':instance sty nil nil nil nil)))
                       (cl::%ds-desc-slots desc)))
         (cls (%bootstrap-make-raw-class *%structure-class* sym (list parent-cls))))
    (%set-cls-direct-slots cls dsds)
    (finalize-inheritance cls)
    cls))

;;; ---- ANSI Class Lookup & Naming ----

(defun cl:find-class (symbol &optional (errorp t) environment)
  (declare (ignore environment))
  (%clos-ensure-init)
  (unless (symbolp symbol)
    (%err "find-class: expected symbol" symbol))
  (let ((found (gethash symbol *%class-table*)))
    (cond
      (found found)
      (t
       (let ((desc (cl::%ds-find-desc symbol)))
         (if (and desc (eq (cl::%ds-desc-type-kind desc) ':standard))
             (%materialize-structure-class symbol desc)
             (if errorp
                 (%err "There is no class named" symbol)
                 nil)))))))

(defun (setf cl:find-class) (new-value symbol &optional errorp environment)
  (declare (ignore errorp environment))
  (%clos-ensure-init)
  (unless (symbolp symbol)
    (%err "(setf find-class): expected symbol" symbol))
  (cond
    ((null new-value)
     (remhash symbol *%class-table*)
     nil)
    ((class-p new-value)
     (setf (gethash symbol *%class-table*) new-value)
     new-value)
    (t (%err "(setf find-class): expected class or nil" new-value))))

(defun cl:class-name (class)
  (%clos-ensure-init)
  (if *%clos-gf-ready*
      (%dispatch-gf (gethash 'cl:class-name *%gf-table*) (list class))
      (progn
        (unless (class-p class)
          (%err "class-name: expected class" class))
        (%cls-name class))))

(defun (setf cl:class-name) (new-value class)
  (%clos-ensure-init)
  (if *%clos-gf-ready*
      (%dispatch-gf (gethash '(setf cl:class-name) *%gf-table*) (list new-value class))
      (progn
        (unless (class-p class)
          (%err "(setf class-name): expected class" class))
        (%set-cls-name class new-value))))

(defun %stream-class-name (x)
  (let ((tag (if *%clos-native-ok*
                 (cl::$stream-class-tag x)
                 nil)))
    (case tag
      (:synonym-stream 'synonym-stream)
      (:broadcast-stream 'broadcast-stream)
      (:concatenated-stream 'concatenated-stream)
      (:two-way-stream 'two-way-stream)
      (:echo-stream 'echo-stream)
      (:string-stream 'string-stream)
      (:file-stream 'file-stream)
      (otherwise 'stream))))

(defun cl:class-of (x)
  (%clos-ensure-init)
  (cond
    ((%rt-instance-p x) (%rt-instance-class x))
    ((cl::%struct-instance-p x)
     (cl:find-class (cl::%struct-type x)))
    ((null x) (gethash 'null *%class-table*))
    ((symbolp x) (gethash 'symbol *%class-table*))
    ((consp x) (gethash 'cons *%class-table*))
    ((integerp x)
     (if (cl::fixnump x)
         (gethash 'fixnum *%class-table*)
         (gethash 'bignum *%class-table*)))
    ((cl::ratiop x) (gethash 'ratio *%class-table*))
    ((cl::single-float-p x) (gethash 'single-float *%class-table*))
    ((cl::double-float-p x) (gethash 'double-float *%class-table*))
    ((complexp x) (gethash 'complex *%class-table*))
    ((characterp x) (gethash 'character *%class-table*))
    ((stringp x) (gethash 'string *%class-table*))
    ((bit-vector-p x) (gethash 'bit-vector *%class-table*))
    ((hash-table-p x) (gethash 'hash-table *%class-table*))
    ((pathnamep x)
     (if (cl::%logical-pathname-p x)
         (gethash 'logical-pathname *%class-table*)
         (gethash 'pathname *%class-table*)))
    ((and (fboundp 'packagep) (funcall (fdefinition 'packagep) x))
     (gethash 'package *%class-table*))
    ((and (fboundp 'streamp) (funcall (fdefinition 'streamp) x))
     (gethash (%stream-class-name x) *%class-table*))
    ((and (fboundp 'random-state-p) (funcall (fdefinition 'random-state-p) x))
     (gethash 'random-state *%class-table*))
    ((and (fboundp 'readtablep) (funcall (fdefinition 'readtablep) x))
     (gethash 'readtable *%class-table*))
    ((vectorp x) (gethash 'vector *%class-table*))
    ((arrayp x) (gethash 'array *%class-table*))
    ((functionp x) (gethash 'function *%class-table*))
    (t *%t-class*)))

;;; ---- MOP Introspection Readers ----

(defun class-direct-superclasses (class) (%cls-direct-supers class))
(defun class-direct-subclasses (class) (%cls-direct-subs class))
(defun class-precedence-list (class)
  (unless (%cls-finalized-p class) (finalize-inheritance class))
  (%cls-cpl class))
(defun class-slots (class)
  (unless (%cls-finalized-p class) (finalize-inheritance class))
  (%cls-effective-slots class))
(defun class-direct-slots (class) (%cls-direct-slots class))
(defun class-default-initargs (class)
  (unless (%cls-finalized-p class) (finalize-inheritance class))
  (%cls-default-initargs class))
(defun class-direct-default-initargs (class) (%cls-direct-default-initargs class))

(defun slot-definition-name (sd) (%sd-name sd))
(defun slot-definition-initform (sd) (%sd-initform sd))
(defun slot-definition-initfunction (sd) (%sd-initfn sd))
(defun slot-definition-initargs (sd) (%sd-initargs sd))
(defun slot-definition-allocation (sd) (%sd-alloc sd))
(defun slot-definition-type (sd) (%sd-type sd))
(defun slot-definition-readers (sd) (%sd-readers sd))
(defun slot-definition-writers (sd) (%sd-writers sd))
(defun slot-definition-documentation (sd) (%sd-doc sd))
(defun slot-definition-location (sd) (%sd-location sd))

(defun intern-eql-specializer (object)
  (%clos-ensure-init)
  (or (gethash object *%eql-spec-table*)
      (let* ((w (%cls-wrapper *%eql-specializer-class*))
             (inst (%rt-make-instance w 1 nil)))
        (%rt-slot-set-at inst 0 object)
        (setf (gethash object *%eql-spec-table*) inst)
        inst)))

(defun eql-specializer-object (spec)
  (%rt-slot-ref-or spec 0 nil))

(defun set-funcallable-instance-function (funcallable-instance function)
  (unless (%rt-instance-p funcallable-instance)
    (%err "set-funcallable-instance-function: expected CLOS instance" funcallable-instance))
  (unless (subclassp (cl:class-of funcallable-instance) *%funcallable-standard-object-class*)
    (%err "set-funcallable-instance-function: instance is not a funcallable-standard-object" funcallable-instance))
  (unless (functionp function)
    (%err "set-funcallable-instance-function: expected function" function))
  (%rt-set-funcallable-fn funcallable-instance function))

;;; ---- Slot Access & Missing / Unbound ----

(defun %find-esd (cls slot-name)
  (unless (%cls-finalized-p cls)
    (finalize-inheritance cls))
  (let ((found nil))
    (dolist (esd (%cls-effective-slots cls))
      (when (eq (%sd-name esd) slot-name)
        (setq found esd)
        (return)))
    found))

(defun cl:slot-missing (class object slot-name operation &optional new-value)
  (declare (ignore new-value))
  (when *%slot-missing-hook*
    (return-from cl:slot-missing
      (funcall *%slot-missing-hook* class object slot-name operation new-value)))
  (%err (concatenate 'string "When attempting to "
                     (symbol-name operation)
                     " the slot "
                     (prin1-to-string slot-name)
                     " of "
                     (prin1-to-string object)
                     ", the slot is missing from the class "
                     (prin1-to-string (%cls-name class)))))

(defun cl:slot-unbound (class instance slot-name)
  (when *%slot-unbound-hook*
    (return-from cl:slot-unbound
      (funcall *%slot-unbound-hook* class instance slot-name)))
  (if (fboundp 'cl::make-condition)
      (error (funcall (fdefinition 'cl::make-condition)
                      'cl:unbound-slot
                      :instance instance
                      :name slot-name))
      (%err (concatenate 'string "The slot "
                         (prin1-to-string slot-name)
                         " is unbound in the object of class "
                         (prin1-to-string (%cls-name class))))))

(defun cl:unbound-slot-instance (condition)
  (if (%rt-instance-p condition)
      (cl:slot-value condition 'instance)
      (%err "unbound-slot-instance: unsupported condition object" condition)))

(defun slot-value-using-class (class instance slotd)
  (when *%slot-value-using-class-hook*
    (return-from slot-value-using-class
      (funcall *%slot-value-using-class-hook* class instance slotd)))
  (let ((alloc (%sd-alloc slotd))
        (loc (%sd-location slotd)))
    (if (eq alloc ':class)
        (let ((v (cdr loc)))
          (if (eq v *%unbound-sentinel*)
              (values (cl:slot-unbound class instance (%sd-name slotd)))
              v))
        (let ((v (%rt-slot-ref-or instance loc *%unbound-sentinel*)))
          (if (eq v *%unbound-sentinel*)
              (values (cl:slot-unbound class instance (%sd-name slotd)))
              v)))))

(defun (setf slot-value-using-class) (new-value class instance slotd)
  (when *%setf-slot-value-using-class-hook*
    (return-from slot-value-using-class
      (funcall *%setf-slot-value-using-class-hook* new-value class instance slotd)))
  (let ((alloc (%sd-alloc slotd))
        (loc (%sd-location slotd)))
    (if (eq alloc ':class)
        (progn (rplacd loc new-value) new-value)
        (%rt-slot-set-at instance loc new-value))))

(defun slot-boundp-using-class (class instance slotd)
  (declare (ignore class))
  (when *%slot-boundp-using-class-hook*
    (return-from slot-boundp-using-class
      (funcall *%slot-boundp-using-class-hook* class instance slotd)))
  (let ((alloc (%sd-alloc slotd))
        (loc (%sd-location slotd)))
    (if (eq alloc ':class)
        (not (eq (cdr loc) *%unbound-sentinel*))
        (%rt-slot-boundp-at instance loc))))

(defun slot-makunbound-using-class (class instance slotd)
  (declare (ignore class))
  (when *%slot-makunbound-using-class-hook*
    (return-from slot-makunbound-using-class
      (funcall *%slot-makunbound-using-class-hook* class instance slotd)))
  (let ((alloc (%sd-alloc slotd))
        (loc (%sd-location slotd)))
    (if (eq alloc ':class)
        (progn (rplacd loc *%unbound-sentinel*) instance)
        (progn (%rt-slot-makunbound-at instance loc) instance))))

(defun standard-instance-access (instance location)
  (%rt-ensure-current instance)
  (%rt-slot-ref-or instance location nil))

(defun (setf standard-instance-access) (new-value instance location)
  (%rt-ensure-current instance)
  (%rt-slot-set-at instance location new-value))

(defun funcallable-standard-instance-access (instance location)
  (%rt-ensure-current instance)
  (%rt-slot-ref-or instance location nil))

(defun (setf funcallable-standard-instance-access) (new-value instance location)
  (%rt-ensure-current instance)
  (%rt-slot-set-at instance location new-value))

(defun cl:slot-exists-p (object slot-name)
  (cond
    ((%rt-instance-p object)
     (let ((cls (cl:class-of object)))
       (if (%find-esd cls slot-name) t nil)))
    ((cl::%struct-instance-p object)
     (let ((cls (cl:class-of object)))
       (if (%find-esd cls slot-name) t nil)))
    (t nil)))

(defun %struct-slot-index-of (object slot-name)
  (let ((desc (cl::%ds-find-desc (cl::%struct-type object))))
    (when desc
      (let ((found nil))
        (dolist (sd (cl::%ds-desc-slots desc))
          (when (eq (cl::%ds-slot-name sd) slot-name)
            (setq found (cl::%ds-slot-index sd))
            (return)))
        found))))

(defun cl:slot-value (object slot-name)
  (cond
    ((cl::%struct-instance-p object)
     (let ((idx (%struct-slot-index-of object slot-name)))
       (if idx
           (svref (cl::%struct-slots object) idx)
           (values (cl:slot-missing (cl:class-of object) object slot-name 'cl:slot-value)))))
    ((not (%rt-instance-p object))
     (values (cl:slot-missing (cl:class-of object) object slot-name 'cl:slot-value)))
    (t
     (let* ((cls (%rt-instance-class object))
            (esd (%find-esd cls slot-name)))
       (if esd
           (slot-value-using-class cls object esd)
           (values (cl:slot-missing cls object slot-name 'cl:slot-value)))))))

(defun (setf cl:slot-value) (new-value object slot-name)
  (cond
    ((cl::%struct-instance-p object)
     (let ((idx (%struct-slot-index-of object slot-name)))
       (if idx
           (setf (svref (cl::%struct-slots object) idx) new-value)
           (progn
             (cl:slot-missing (cl:class-of object) object slot-name 'setf new-value)
             new-value))))
    ((not (%rt-instance-p object))
     (cl:slot-missing (cl:class-of object) object slot-name 'setf new-value)
     new-value)
    (t
     (let* ((cls (%rt-instance-class object))
            (esd (%find-esd cls slot-name)))
       (if esd
           (funcall #'(setf slot-value-using-class) new-value cls object esd)
           (progn
             (cl:slot-missing cls object slot-name 'setf new-value)
             new-value))))))

(defun cl:slot-boundp (object slot-name)
  (cond
    ((cl::%struct-instance-p object)
     (let ((idx (%struct-slot-index-of object slot-name)))
       (if idx
           t
           (if (cl:slot-missing (cl:class-of object) object slot-name 'cl:slot-boundp) t nil))))
    ((not (%rt-instance-p object))
     (if (cl:slot-missing (cl:class-of object) object slot-name 'cl:slot-boundp) t nil))
    (t
     (let* ((cls (%rt-instance-class object))
            (esd (%find-esd cls slot-name)))
       (if esd
           (slot-boundp-using-class cls object esd)
           (if (cl:slot-missing cls object slot-name 'cl:slot-boundp) t nil))))))

(defun cl:slot-makunbound (object slot-name)
  (cond
    ((cl::%struct-instance-p object)
     (let ((idx (%struct-slot-index-of object slot-name)))
       (if idx
           (progn (setf (svref (cl::%struct-slots object) idx) nil) object)
           (progn
             (cl:slot-missing (cl:class-of object) object slot-name 'cl:slot-makunbound)
             object))))
    ((not (%rt-instance-p object))
     (cl:slot-missing (cl:class-of object) object slot-name 'cl:slot-makunbound)
     object)
    (t
     (let* ((cls (%rt-instance-class object))
            (esd (%find-esd cls slot-name)))
       (if esd
           (slot-makunbound-using-class cls object esd)
           (progn
             (cl:slot-missing cls object slot-name 'cl:slot-makunbound)
             object))))))

;;; ---- Reader / Writer Dispatch (Multi-class + M18 GF Hookable) ----

(defun %register-accessor-slot (fn-name class slot-name)
  (let* ((existing (gethash fn-name *%accessor-dispatch-table*))
         (updated nil)
         (replaced nil))
    (dolist (pair existing)
      (if (eq (car pair) class)
          (progn (push (cons class slot-name) updated) (setq replaced t))
          (push pair updated)))
    (unless replaced
      (push (cons class slot-name) updated))
    (setf (gethash fn-name *%accessor-dispatch-table*) (nreverse updated))))

(defun %lookup-accessor-slot (fn-name obj)
  (let ((entries (gethash fn-name *%accessor-dispatch-table*)))
    (when entries
      (let* ((cls (cl:class-of obj))
             (cpl (class-precedence-list cls))
             (found nil))
        (dolist (c cpl)
          (let ((pair (%assq c entries)))
            (when pair
              (setq found (cdr pair))
              (return))))
        found))))

(defun %dispatch-reader (fn-name object)
  (when *%gf-dispatch-hook*
    (let ((res (funcall *%gf-dispatch-hook* fn-name (list object))))
      (when (car res)
        (return-from %dispatch-reader (cdr res)))))
  (let ((slot-name (%lookup-accessor-slot fn-name object)))
    (if slot-name
        (cl:slot-value object slot-name)
        (%err (concatenate 'string "No applicable method for reader "
                           (prin1-to-string fn-name)
                           " on "
                           (prin1-to-string object))))))

(defun %dispatch-writer (fn-name new-value object)
  (when *%gf-dispatch-hook*
    (let ((res (funcall *%gf-dispatch-hook* fn-name (list new-value object))))
      (when (car res)
        (return-from %dispatch-writer (cdr res)))))
  (let ((slot-name (%lookup-accessor-slot fn-name object)))
    (if slot-name
        (setf (cl:slot-value object slot-name) new-value)
        (%err (concatenate 'string "No applicable method for writer "
                           (prin1-to-string fn-name)
                           " on "
                           (prin1-to-string object))))))

;;; ---- Instance Lifecycle: ALLOCATE-INSTANCE / MAKE-INSTANCE / INITIALIZE ----

(defun cl:allocate-instance (class &rest initargs)
  (%clos-ensure-init)
  (when *%allocate-instance-hook*
    (return-from cl:allocate-instance
      (apply *%allocate-instance-hook* class initargs)))
  (unless (class-p class)
    (%err "allocate-instance: expected class" class))
  (let ((mc (cl:class-of class)))
    (when (eq mc *%built-in-class*)
      (%err "Cannot allocate-instance of built-in-class" (%cls-name class)))
    (when (eq mc *%structure-class*)
      (%err "Cannot allocate-instance of structure-class" (%cls-name class))))
  (unless (%cls-finalized-p class)
    (finalize-inheritance class))
  (let* ((w (%cls-wrapper class))
         (n (length (%rt-wrapper-slot-names w)))
         (funcallable-p (subclassp class *%funcallable-standard-object-class*))
         (default-fn (if funcallable-p
                         (lambda (&rest args)
                           (declare (ignore args))
                           (%err "Funcallable instance function has not been set" (%cls-name class)))
                         nil)))
    (%rt-make-instance w n default-fn)))

(defun %find-initarg-value (key plist)
  ;; Scans plist left-to-right; returns (t . val) for first matching key, else nil.
  (let ((cur plist)
        (found nil))
    (tagbody
     lp
       (when (consp cur)
         (unless (consp (cdr cur))
           (%prog-err "Odd number of initargs in property list" plist))
         (if (eq (car cur) key)
             (setq found (cons t (cadr cur)))
             (progn (setq cur (cddr cur)) (go lp)))))
    found))

(defun %validate-initargs-plist (plist)
  (let ((cur plist))
    (tagbody
     lp
       (when (consp cur)
         (unless (consp (cdr cur))
           (%prog-err "Odd number of initargs" plist))
         (unless (symbolp (car cur))
           (%prog-err "Initarg key must be a symbol" (car cur)))
         (setq cur (cddr cur))
         (go lp)))))

(defun %merge-default-initargs (class initargs)
  (let ((defaults (class-default-initargs class))
        (extra nil))
    (dolist (entry defaults)
      (let ((key (car entry))
            (initfn (caddr entry)))
        (unless (%find-initarg-value key initargs)
          (push key extra)
          (push (funcall initfn) extra))))
    (if extra
        (append initargs (nreverse extra))
        initargs)))

(defun %check-valid-initargs (class initargs)
  ;; Allow if :allow-other-keys is truthy (first occurrence wins per CLHS §3.4.1.4.1).
  (let ((aok (%find-initarg-value ':allow-other-keys initargs)))
    (when (and aok (cdr aok))
      (return-from %check-valid-initargs t)))
  ;; Metaobject classes accept arbitrary initargs.
  (when (subclassp class *%metaobject-class*)
    (return-from %check-valid-initargs t))
  (let ((valid-keys (list ':allow-other-keys)))
    (dolist (esd (class-slots class))
      (dolist (ia (%sd-initargs esd))
        (push ia valid-keys)))
    (let ((cur initargs))
      (tagbody
       lp
         (when (consp cur)
           (let ((k (car cur)))
             (unless (%memq k valid-keys)
               (%prog-err "Invalid initialization argument" k)))
           (setq cur (cddr cur))
           (go lp))))))

(defun cl:shared-initialize (instance slot-names &rest initargs)
  (when *%shared-initialize-hook*
    (return-from cl:shared-initialize
      (apply *%shared-initialize-hook* instance slot-names initargs)))
  (%validate-initargs-plist initargs)
  (let ((cls (cl:class-of instance)))
    (dolist (esd (class-slots cls))
      (let* ((sname (%sd-name esd))
             (ias (%sd-initargs esd))
             (matched nil))
        ;; Leftmost initarg in initargs matching any of esd's :initargs wins (CLHS §7.1.2).
        (let ((cur initargs))
          (tagbody
           lp
             (when (and (null matched) (consp cur))
               (if (%memq (car cur) ias)
                   (setq matched (cons t (cadr cur)))
                   (progn (setq cur (cddr cur)) (go lp))))))
        (cond
          (matched
           (funcall #'(setf slot-value-using-class) (cdr matched) cls instance esd))
          ((and (or (eq slot-names t) (%memq sname slot-names))
                (not (slot-boundp-using-class cls instance esd))
                (%sd-initfn esd))
           (funcall #'(setf slot-value-using-class)
                    (funcall (%sd-initfn esd))
                    cls instance esd))))))
  instance)

(defun cl:initialize-instance (instance &rest initargs)
  (when *%initialize-instance-hook*
    (return-from cl:initialize-instance
      (apply *%initialize-instance-hook* instance initargs)))
  (apply #'cl:shared-initialize instance t initargs))

(defun cl:reinitialize-instance (instance &rest initargs)
  (when *%reinitialize-instance-hook*
    (return-from cl:reinitialize-instance
      (apply *%reinitialize-instance-hook* instance initargs)))
  (%validate-initargs-plist initargs)
  (%check-valid-initargs (cl:class-of instance) initargs)
  (apply #'cl:shared-initialize instance nil initargs))

(defvar *%valid-initargs-hook* nil)

(defun %base-make-instance (class &rest initargs)
  (when (symbolp class)
    (setq class (cl:find-class class)))
  (unless (class-p class)
    (%err "make-instance: expected class or class name" class))
  (let ((mc (cl:class-of class)))
    (when (eq mc *%built-in-class*)
      (%err "Cannot make-instance of built-in-class" (%cls-name class)))
    (when (eq mc *%structure-class*)
      (%err "Cannot make-instance of structure-class" (%cls-name class))))
  (%validate-initargs-plist initargs)
  (unless (%cls-finalized-p class)
    (finalize-inheritance class))
  (let ((merged (%merge-default-initargs class initargs)))
    (if *%valid-initargs-hook*
        (funcall *%valid-initargs-hook* class merged)
        (%check-valid-initargs class merged))
    (let ((inst (apply #'cl:allocate-instance class merged)))
      (apply #'cl:initialize-instance inst merged)
      inst)))

(defun cl:make-instance (class &rest initargs)
  (%clos-ensure-init)
  (when *%make-instance-hook*
    (return-from cl:make-instance
      (apply *%make-instance-hook* class initargs)))
  (apply #'%base-make-instance class initargs))

;;; ---- ENSURE-CLASS / VALIDATE-SUPERCLASS / DEFCLASS ----

(defun validate-superclass (class superclass)
  (let ((mc (cl:class-of class))
        (msc (cl:class-of superclass)))
    (cond
      ((eq msc *%built-in-class*)
       (eq mc *%built-in-class*))
      ((eq msc *%structure-class*)
       (eq mc *%structure-class*))
      ((eq mc *%standard-class*)
       (or (eq msc *%standard-class*) (eq msc *%funcallable-standard-class*)))
      ((eq mc *%funcallable-standard-class*)
       (or (eq msc *%standard-class*) (eq msc *%funcallable-standard-class*)))
      ((eq mc *%condition-class*)
       (or (eq msc *%condition-class*) (eq superclass *%t-class*)))
      ((eq msc *%condition-class*)
       (eq mc *%condition-class*))
      (t t))))

(defun %unlink-from-superclasses (cls)
  (dolist (sup (%cls-direct-supers cls))
    (%set-cls-direct-subs sup (remove cls (%cls-direct-subs sup) :test #'eq))))

(defun %link-to-superclasses (cls supers)
  (dolist (sup supers)
    (let ((subs (%cls-direct-subs sup)))
      (unless (%memq cls subs)
        (%set-cls-direct-subs sup (cons cls subs))))))

(defvar *%install-accessor-methods-hook* nil)

(defun ensure-class-using-class (class name &key direct-superclasses direct-slots
                                                  metaclass documentation direct-default-initargs)
  (let* ((meta (cond ((null metaclass) *%standard-class*)
                     ((symbolp metaclass) (cl:find-class metaclass))
                     ((class-p metaclass) metaclass)
                     (t (%err "ensure-class: invalid metaclass" metaclass))))
         (raw-supers (if (null direct-superclasses)
                         (cond
                           ((subclassp meta *%funcallable-standard-class*)
                            (list *%funcallable-standard-object-class*))
                           ((subclassp meta *%condition-class*)
                            (list (cl:find-class 'cl:condition)))
                           (t (list *%standard-object-class*)))
                         direct-superclasses))
         (supers (mapcar (lambda (s)
                           (cond ((class-p s) s)
                                 ((symbolp s)
                                  (or (cl:find-class s nil)
                                      (%ensure-forward-ref-class s)))
                                 (t (%err "ensure-class: invalid superclass" s))))
                         raw-supers))
         (dsds (mapcar #'%make-direct-slot-def direct-slots)))
    (when (eq meta *%built-in-class*)
      (%err "Cannot redefine or define built-in-class via ensure-class" name))
    (let* ((was-fwd (and class (%forward-ref-p class)))
           (target
            (cond
              ((null class)
               (%bootstrap-make-raw-class meta name nil :doc documentation))
              (was-fwd
               (remhash class *%forward-ref-table*)
               (unless (eq (cl:class-of class) meta)
                 (let* ((w (%cls-wrapper meta))
                        (n (length (%rt-wrapper-slot-names w)))
                        (pairs nil))
                   (dotimes (i n)
                     (let ((v (%rt-slot-ref-or class i *%unbound-sentinel*)))
                       (unless (eq v *%unbound-sentinel*)
                         (push (cons i v) pairs))))
                   (%rt-reset-slots class w n (nreverse pairs))))
               class)
              ((not (eq (cl:class-of class) meta))
               (%err "Cannot change metaclass of existing class" name))
              (t class))))
      (dolist (sup supers)
        (unless (or (%forward-ref-p sup) (validate-superclass target sup))
          (%err (concatenate 'string "Class "
                             (prin1-to-string name)
                             " cannot inherit from superclass "
                             (prin1-to-string (%cls-name sup))))))
      (when class
        (%unlink-from-superclasses target))
      (%set-cls-name target name)
      (%set-cls-direct-supers target supers)
      (%link-to-superclasses target supers)
      (%set-cls-direct-slots target dsds)
      (%set-cls-direct-default-initargs target direct-default-initargs)
      (%set-cls-doc target documentation)
      (when name
        (setf (gethash name *%class-table*) target))
      (if (%has-forward-ref-super-p target)
          (%set-cls-finalized-p target nil)
          (finalize-inheritance target))
      ;; Register reader & writer dispatch entries for each direct slot
      (dolist (dsd dsds)
        (let ((sname (%sd-name dsd)))
          (dolist (r (%sd-readers dsd))
            (%register-accessor-slot r target sname))
          (dolist (w (%sd-writers dsd))
            (%register-accessor-slot w target sname))))
      (when (and *%clos-gf-ready* *%install-accessor-methods-hook*)
        (funcall *%install-accessor-methods-hook* target dsds))
      target)))

(defun ensure-class (name &rest args)
  (%clos-ensure-init)
  (let* ((found (if name (cl:find-class name nil) nil))
         ;; CLHS DEFCLASS: only redefine an existing class if it is properly named by NAME.
         (existing (if (and found (eq (%cls-name found) name)) found nil)))
    (apply #'ensure-class-using-class existing name args)))

;;; ---- DEFCLASS Macro ----

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun %parse-slot-spec (spec)
    (cond
      ((symbolp spec)
       (when (or (null spec) (eq spec t) (keywordp spec))
         (%prog-err "defclass: invalid slot name" spec))
       (list ':name spec ':has-initform nil ':initform nil
             ':initargs nil ':readers nil ':writers nil
             ':allocation ':instance ':has-alloc nil
             ':type t ':has-type nil ':doc nil ':has-doc nil))
      ((consp spec)
       (let ((nm (car spec))
             (opts (cdr spec))
             (has-initform nil) (initform nil)
             (initargs nil) (readers nil) (writers nil)
             (alloc ':instance) (has-alloc nil)
             (ty t) (has-type nil)
             (doc nil) (has-doc nil))
         (unless (and (symbolp nm) (not (null nm)) (not (eq nm t)) (not (keywordp nm)))
           (%prog-err "defclass: invalid slot name" nm))
         (let ((cur opts))
           (tagbody
            lp
              (when (consp cur)
                (unless (consp (cdr cur))
                  (%prog-err "defclass: odd slot option list" spec))
                (let ((k (car cur))
                      (v (cadr cur)))
                  (case k
                    (:reader
                     (unless (symbolp v) (%prog-err "defclass: :reader must be symbol" v))
                     (push v readers))
                    (:writer
                     (unless (or (symbolp v)
                                 (and (consp v) (eq (car v) 'setf) (consp (cdr v))
                                      (symbolp (cadr v)) (null (cddr v))))
                       (%prog-err "defclass: invalid :writer name" v))
                     (push v writers))
                    (:accessor
                     (unless (symbolp v) (%prog-err "defclass: :accessor must be symbol" v))
                     (push v readers)
                     (push (list 'setf v) writers))
                    (:initarg
                     (unless (symbolp v) (%prog-err "defclass: :initarg must be symbol" v))
                     (push v initargs))
                    (:initform
                     (when has-initform (%prog-err "defclass: duplicate :initform in slot" nm))
                     (setq has-initform t)
                     (setq initform v))
                    (:allocation
                     (when has-alloc (%prog-err "defclass: duplicate :allocation in slot" nm))
                     (unless (or (eq v ':instance) (eq v ':class))
                       (%prog-err "defclass: invalid :allocation" v))
                     (setq has-alloc t)
                     (setq alloc v))
                    (:type
                     (when has-type (%prog-err "defclass: duplicate :type in slot" nm))
                     (setq has-type t)
                     (setq ty v))
                    (:documentation
                     (when has-doc (%prog-err "defclass: duplicate :documentation in slot" nm))
                     (unless (stringp v) (%prog-err "defclass: :documentation must be string" v))
                     (setq has-doc t)
                     (setq doc v))
                    (otherwise (%prog-err "defclass: unknown slot option" k))))
                (setq cur (cddr cur))
                (go lp))))
         (list ':name nm
               ':has-initform has-initform ':initform initform
               ':initargs (nreverse initargs)
               ':readers (nreverse readers)
               ':writers (nreverse writers)
               ':allocation alloc ':has-alloc has-alloc
               ':type ty ':has-type has-type
               ':doc doc ':has-doc has-doc)))
      (t (%prog-err "defclass: invalid slot specifier" spec))))

  (defun %parse-class-options (options)
    (let ((has-doc nil) (doc nil)
          (has-meta nil) (meta nil)
          (has-dinit nil) (dinit nil))
      (dolist (opt options)
        (unless (consp opt)
          (%prog-err "defclass: invalid class option" opt))
        (case (car opt)
          (:documentation
           (when has-doc (%prog-err "defclass: duplicate :documentation option"))
           (unless (and (consp (cdr opt)) (null (cddr opt)) (stringp (cadr opt)))
             (%prog-err "defclass: invalid :documentation option" opt))
           (setq has-doc t)
           (setq doc (cadr opt)))
          (:metaclass
           (when has-meta (%prog-err "defclass: duplicate :metaclass option"))
           (unless (and (consp (cdr opt)) (null (cddr opt)) (symbolp (cadr opt)))
             (%prog-err "defclass: invalid :metaclass option" opt))
           (setq has-meta t)
           (setq meta (cadr opt)))
          (:default-initargs
           (when has-dinit (%prog-err "defclass: duplicate :default-initargs option"))
           (setq has-dinit t)
           (let ((cur (cdr opt))
                 (seen-keys nil)
                 (pairs nil))
             (tagbody
              lp
                (when (consp cur)
                  (unless (and (consp (cdr cur)) (symbolp (car cur)))
                    (%prog-err "defclass: malformed :default-initargs" opt))
                  (when (%memq (car cur) seen-keys)
                    (%prog-err "defclass: duplicate key in :default-initargs" (car cur)))
                  (push (car cur) seen-keys)
                  (push (list (car cur) (cadr cur)) pairs)
                  (setq cur (cddr cur))
                  (go lp)))
             (when cur (%prog-err "defclass: improper :default-initargs" opt))
             (setq dinit (nreverse pairs))))
          (otherwise
           (%prog-err "defclass: unknown class option" (car opt)))))
      (list has-doc doc has-meta meta has-dinit dinit))))

(defmacro cl:defclass (name direct-superclasses direct-slots &rest options)
  (unless (symbolp name)
    (%prog-err "defclass: class name must be a symbol" name))
  (let* ((parsed-slots (mapcar #'%parse-slot-spec direct-slots))
         (parsed-opts (%parse-class-options options))
         (has-doc (car parsed-opts))
         (doc (cadr parsed-opts))
         (has-meta (caddr parsed-opts))
         (meta (cadddr parsed-opts))
         (has-dinit (car (cddddr parsed-opts)))
         (dinit (cadr (cddddr parsed-opts)))
         (seen-slot-names nil)
         (all-readers nil)
         (all-writers nil))
    (dolist (ps parsed-slots)
      (let ((snm (getf ps ':name)))
        (when (%memq snm seen-slot-names)
          (%prog-err "defclass: duplicate slot name" snm))
        (push snm seen-slot-names))
      (dolist (r (getf ps ':readers))
        (unless (%memq r all-readers) (push r all-readers)))
      (dolist (w (getf ps ':writers))
        (unless (member w all-writers :test #'equal) (push w all-writers))))
    (setq all-readers (nreverse all-readers))
    (setq all-writers (nreverse all-writers))
    (let ((slot-forms
           (mapcar (lambda (ps)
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
                                `(':documentation ,(getf ps ':doc)))))
                   parsed-slots))
          (reader-defs
           (unless *%clos-gf-ready*
             (mapcar (lambda (r)
                       `(progn
                          (declaim (notinline ,r))
                          (defun ,r (object)
                            (%dispatch-reader ',r object))
                          (cl::%set-fdef-entry ',r (function ,r))))
                     all-readers)))
          (writer-defs
           (unless *%clos-gf-ready*
             (mapcar (lambda (w)
                       (if (symbolp w)
                           `(progn
                              (declaim (notinline ,w))
                              (defun ,w (new-value object)
                                (%dispatch-writer ',w new-value object))
                              (cl::%set-fdef-entry ',w (function ,w)))
                           `(progn
                              (defun ,w (new-value object)
                                (%dispatch-writer ',w new-value object))
                              (cl::%set-fdef-entry ',w (function ,w)))))
                     all-writers))))
      `(progn
         (eval-when (:compile-toplevel)
           (when (cl:fboundp 'rlisp-clos::%ensure-forward-ref-class)
             (rlisp-clos::%ensure-forward-ref-class ',name)))
         ,@reader-defs
         ,@writer-defs
         (ensure-class ',name
           :direct-superclasses ',direct-superclasses
           :direct-slots (list ,@slot-forms)
           ,@(when has-meta `(:metaclass ',meta))
           ,@(when has-doc `(:documentation ,doc))
           ,@(when has-dinit
               `(:direct-default-initargs
                 (list ,@(mapcar (lambda (pair)
                                   `(list ',(car pair) ',(cadr pair) (lambda () ,(cadr pair))))
                                 dinit)))))))))

;;; ---- WITH-SLOTS and WITH-ACCESSORS (CLHS §7.7) ----

(defmacro cl:with-slots (slot-entries instance-form &body body)
  (let ((inst-var (gensym "WITH-SLOTS-INST"))
        (bindings nil))
    (dolist (entry slot-entries)
      (cond
        ((symbolp entry)
         (push (list entry `(cl:slot-value ,inst-var ',entry)) bindings))
        ((and (consp entry) (consp (cdr entry)) (null (cddr entry))
              (symbolp (car entry)) (symbolp (cadr entry)))
         (push (list (car entry) `(cl:slot-value ,inst-var ',(cadr entry))) bindings))
        (t (%err "with-slots: invalid slot entry" entry))))
    `(let ((,inst-var ,instance-form))
       (symbol-macrolet ,(nreverse bindings)
         ,@body))))

(defmacro cl:with-accessors (slot-entries instance-form &body body)
  (let ((inst-var (gensym "WITH-ACCESSORS-INST"))
        (bindings nil))
    (dolist (entry slot-entries)
      (unless (and (consp entry) (consp (cdr entry)) (null (cddr entry))
                   (symbolp (car entry)) (symbolp (cadr entry)))
        (%err "with-accessors: invalid slot entry" entry))
      (push (list (car entry) (list (cadr entry) inst-var)) bindings))
    `(let ((,inst-var ,instance-form))
       (symbol-macrolet ,(nreverse bindings)
         ,@body))))

;;; ---- Integration Hooks with types.lisp (TYPEP, SUBTYPEP, TYPE-OF, Class Hierarchy) ----

(defvar *%prev-class-hierarchy-hook* cl::*%class-hierarchy-hook*)
(defvar *%prev-typep-ext-hook* cl::*%typep-ext-hook*)
(defvar *%prev-subtypep-ext-hook* cl::*%subtypep-ext-hook*)
(defvar *%prev-type-of-ext-hook* cl::*%type-of-ext-hook*)

(defun %clos-class-hierarchy-hook (sym)
  (let ((prev (and *%prev-class-hierarchy-hook*
                   (funcall *%prev-class-hierarchy-hook* sym))))
    (when prev
      (return-from %clos-class-hierarchy-hook prev)))
  ;; Let types.lisp handle its built-in tables directly
  (when (or (member sym cl::*%builtin-atoms* :test #'eq)
            (cl::%type-assoc-eq sym cl::*%clos-supers*)
            (cl::%type-assoc-eq sym cl::*%cond-supers*)
            (eq sym 'structure-object))
    (return-from %clos-class-hierarchy-hook nil))
  (%clos-ensure-init)
  (let ((cls (gethash sym *%class-table*)))
    (when (and cls
               (not (eq (cl:class-of cls) *%built-in-class*))
               (not (eq (cl:class-of cls) *%structure-class*)))
      (let ((supers (mapcar #'%cls-name (%cls-direct-supers cls))))
        (cons ':standard (or supers (list 'standard-object)))))))

(defun %clos-typep-ext-hook (object type-spec env)
  (cond
    ((class-p type-spec)
     (%clos-ensure-init)
     (if (subclassp (cl:class-of object) type-spec) t nil))
    ((symbolp type-spec)
     (unless *%clos-initialized*
       (when *%prev-typep-ext-hook*
         (multiple-value-bind (res handled)
             (funcall *%prev-typep-ext-hook* object type-spec env)
           (when handled
             (return-from %clos-typep-ext-hook (values res t)))))
       (%clos-ensure-init))
     (let ((cls (gethash type-spec *%class-table*)))
       (cond
         ;; For CLOS instances, handle any registered class (including standard-object / function / etc.)
         ((and cls (%rt-instance-p object))
          (if (subclassp (%rt-instance-class object) cls) t nil))
         ;; For user-defined standard/funcallable classes on non-CLOS objects -> nil
         ((and cls
               (not (eq (cl:class-of cls) *%built-in-class*))
               (not (eq (cl:class-of cls) *%structure-class*)))
          nil)
         ;; Otherwise delegate to previous hook (defstruct, pathnames, etc.)
         (*%prev-typep-ext-hook*
          (funcall *%prev-typep-ext-hook* object type-spec env))
         (t nil))))
    (*%prev-typep-ext-hook*
     (funcall *%prev-typep-ext-hook* object type-spec env))
    (t nil)))

(defun %clos-rewrite-class-in-ts (ts)
  (cond
    ((class-p ts)
     (let ((nm (%cls-name ts)))
       (if (and nm (eq (gethash nm *%class-table*) ts))
           nm
           ts)))
    ((consp ts)
     (if (member (car ts) '(and or not) :test #'eq)
         (cons (car ts) (mapcar #'%clos-rewrite-class-in-ts (cdr ts)))
         ts))
    (t ts)))

(defun %clos-contains-class-obj-p (ts)
  (cond
    ((class-p ts) t)
    ((consp ts)
     (and (member (car ts) '(and or not) :test #'eq)
          (some #'%clos-contains-class-obj-p (cdr ts))))
    (t nil)))

(defun %clos-subtypep-ext-hook (t1 t2 env)
  (when (and (class-p t1) (class-p t2))
    (return-from %clos-subtypep-ext-hook
      (cons (if (subclassp t1 t2) t nil) t)))
  (when (and (class-p t1) (eq t2 t))
    (return-from %clos-subtypep-ext-hook (cons t t)))
  (when (and (eq t1 nil) (class-p t2))
    (return-from %clos-subtypep-ext-hook (cons t t)))
  (when (or (%clos-contains-class-obj-p t1) (%clos-contains-class-obj-p t2))
    (let ((r1 (%clos-rewrite-class-in-ts t1))
          (r2 (%clos-rewrite-class-in-ts t2)))
      ;; Avoid infinite loop if anonymous class could not be rewritten to symbol
      (when (and (not (%clos-contains-class-obj-p r1))
                 (not (%clos-contains-class-obj-p r2)))
        (multiple-value-bind (sub cert) (cl:subtypep r1 r2 env)
          (return-from %clos-subtypep-ext-hook (cons sub cert))))
      ;; Fallback for anonymous classes against symbol class names
      (when (and (class-p t1) (symbolp t2))
        (let ((c2 (cl:find-class t2 nil)))
          (when c2
            (return-from %clos-subtypep-ext-hook (cons (if (subclassp t1 c2) t nil) t)))))
      (when (and (symbolp t1) (class-p t2))
        (let ((c1 (cl:find-class t1 nil)))
          (when c1
            (return-from %clos-subtypep-ext-hook (cons (if (subclassp c1 t2) t nil) t)))))))
  (when *%prev-subtypep-ext-hook*
    (funcall *%prev-subtypep-ext-hook* t1 t2 env)))

(defun %clos-type-of-ext-hook (object)
  (cond
    ((%rt-instance-p object)
     (let* ((cls (%rt-instance-class object))
            (nm (%cls-name cls)))
       (if (and nm (eq (gethash nm *%class-table*) cls))
           nm
           cls)))
    (*%prev-type-of-ext-hook*
     (funcall *%prev-type-of-ext-hook* object))
    (t nil)))

(setq cl::*%class-hierarchy-hook* #'%clos-class-hierarchy-hook)
(setq cl::*%typep-ext-hook* #'%clos-typep-ext-hook)
(setq cl::*%subtypep-ext-hook* #'%clos-subtypep-ext-hook)
(setq cl::*%type-of-ext-hook* #'%clos-type-of-ext-hook)

(defvar *%prev-typep-fn* (fdefinition 'cl:typep))

(defun cl:typep (object type-specifier &optional environment)
  (cond
    ((class-p type-specifier)
     (if (subclassp (cl:class-of object) type-specifier) t nil))
    ((and (consp type-specifier)
          (member (car type-specifier) '(and or not) :test #'eq)
          (%clos-contains-class-obj-p type-specifier))
     (case (car type-specifier)
       (and (every (lambda (sub) (cl:typep object sub environment)) (cdr type-specifier)))
       (or (some (lambda (sub) (cl:typep object sub environment)) (cdr type-specifier)))
       (not (not (cl:typep object (cadr type-specifier) environment)))))
    (t
     (funcall *%prev-typep-fn* object type-specifier environment))))

;;; ---- Register CL Functions in Function Table (fdefinition / fboundp) ----

(progn
  (dolist (pair
           (list (cons 'cl:find-class #'cl:find-class)
                 (cons '(setf cl:find-class) #'(setf cl:find-class))
                 (cons 'cl:class-name #'cl:class-name)
                 (cons '(setf cl:class-name) #'(setf cl:class-name))
                 (cons 'cl:class-of #'cl:class-of)
                 (cons 'cl:slot-exists-p #'cl:slot-exists-p)
                 (cons 'cl:slot-value #'cl:slot-value)
                 (cons '(setf cl:slot-value) #'(setf cl:slot-value))
                 (cons 'cl:slot-boundp #'cl:slot-boundp)
                 (cons 'cl:slot-makunbound #'cl:slot-makunbound)
                 (cons 'cl:slot-missing #'cl:slot-missing)
                 (cons 'cl:slot-unbound #'cl:slot-unbound)
                 (cons 'cl:unbound-slot-instance #'cl:unbound-slot-instance)
                 (cons 'cl:allocate-instance #'cl:allocate-instance)
                 (cons 'cl:make-instance #'cl:make-instance)
                 (cons 'cl:initialize-instance #'cl:initialize-instance)
                 (cons 'cl:shared-initialize #'cl:shared-initialize)
                 (cons 'cl:reinitialize-instance #'cl:reinitialize-instance)
                 (cons 'cl:typep #'cl:typep)))
    (cl::%clear-fmakunbound (car pair))
    (cl::%set-fdef-entry (car pair) (cdr pair))))

;;; ============================================================================
;;; CLOS Part 2 (M18): Generic Functions, Methods, Method Combinations,
;;; Multi-Method Dispatch, PIC4 Caching, Dynamic Class Changes
;;; ============================================================================

;;; ---- Metaobject Accessors: Generic Function & Method ----

(defun %gf-name (gf) (%rt-slot-ref-or gf 0 nil))
(defun %set-gf-name (gf v) (%rt-slot-set-at gf 0 v))
(defun %gf-lambda-list (gf) (%rt-slot-ref-or gf 1 nil))
(defun %set-gf-lambda-list (gf v) (%rt-slot-set-at gf 1 v))
(defun %gf-req-count (gf) (%rt-slot-ref-or gf 2 0))
(defun %set-gf-req-count (gf v) (%rt-slot-set-at gf 2 v))
(defun %gf-opt-count (gf) (%rt-slot-ref-or gf 3 0))
(defun %set-gf-opt-count (gf v) (%rt-slot-set-at gf 3 v))
(defun %gf-rest-p (gf) (%rt-slot-ref-or gf 4 nil))
(defun %set-gf-rest-p (gf v) (%rt-slot-set-at gf 4 v))
(defun %gf-key-p (gf) (%rt-slot-ref-or gf 5 nil))
(defun %set-gf-key-p (gf v) (%rt-slot-set-at gf 5 v))
(defun %gf-key-names (gf) (%rt-slot-ref-or gf 6 nil))
(defun %set-gf-key-names (gf v) (%rt-slot-set-at gf 6 v))
(defun %gf-allow-other-p (gf) (%rt-slot-ref-or gf 7 nil))
(defun %set-gf-allow-other-p (gf v) (%rt-slot-set-at gf 7 v))
(defun %gf-apo (gf) (%rt-slot-ref-or gf 8 nil))
(defun %set-gf-apo (gf v) (%rt-slot-set-at gf 8 v))
(defun %gf-mc (gf) (%rt-slot-ref-or gf 9 '(standard)))
(defun %set-gf-mc (gf v) (%rt-slot-set-at gf 9 v))
(defun %gf-method-class (gf) (%rt-slot-ref-or gf 10 *%standard-method-class*))
(defun %set-gf-method-class (gf v) (%rt-slot-set-at gf 10 v))
(defun %gf-methods (gf) (%rt-slot-ref-or gf 11 nil))
(defun %set-gf-methods (gf v) (%rt-slot-set-at gf 11 v))
(defun %gf-defgeneric-methods (gf) (%rt-slot-ref-or gf 12 nil))
(defun %set-gf-defgeneric-methods (gf v) (%rt-slot-set-at gf 12 v))
(defun %gf-decls (gf) (%rt-slot-ref-or gf 13 nil))
(defun %set-gf-decls (gf v) (%rt-slot-set-at gf 13 v))
(defun %gf-doc (gf) (%rt-slot-ref-or gf 14 nil))
(defun %set-gf-doc (gf v) (%rt-slot-set-at gf 14 v))
(defun %gf-pic4 (gf) (%rt-slot-ref-or gf 15 nil))
(defun %set-gf-pic4 (gf v) (%rt-slot-set-at gf 15 v))
(defun %gf-has-eql-p (gf) (%rt-slot-ref-or gf 16 nil))
(defun %set-gf-has-eql-p (gf v) (%rt-slot-set-at gf 16 v))

(defun %m-gf (m) (%rt-slot-ref-or m 0 nil))
(defun %set-m-gf (m v) (%rt-slot-set-at m 0 v))
(defun %m-qualifiers (m) (%rt-slot-ref-or m 1 nil))
(defun %set-m-qualifiers (m v) (%rt-slot-set-at m 1 v))
(defun %m-lambda-list (m) (%rt-slot-ref-or m 2 nil))
(defun %set-m-lambda-list (m v) (%rt-slot-set-at m 2 v))
(defun %m-specializers (m) (%rt-slot-ref-or m 3 nil))
(defun %set-m-specializers (m v) (%rt-slot-set-at m 3 v))
(defun %m-function (m) (%rt-slot-ref-or m 4 nil))
(defun %set-m-function (m v) (%rt-slot-set-at m 4 v))
(defun %m-keywords (m) (%rt-slot-ref-or m 5 nil))
(defun %set-m-keywords (m v) (%rt-slot-set-at m 5 v))
(defun %m-allow-other-p (m) (%rt-slot-ref-or m 6 nil))
(defun %set-m-allow-other-p (m v) (%rt-slot-set-at m 6 v))
(defun %m-doc (m) (%rt-slot-ref-or m 7 nil))
(defun %set-m-doc (m v) (%rt-slot-set-at m 7 v))

(defvar *%gf-fn-to-name* (if (cl::%ctrl-compiled-runtime-p) nil (make-hash-table :test #'eq)))

(defun %register-gf-fn (fn name)
  (setf (gethash fn *%gf-fn-to-name*) name)
  fn)

(defun %resolve-gf (x)
  (cond
    ((%gf-p x) x)
    ((functionp x)
     (let ((nm (gethash x *%gf-fn-to-name*)))
       (and nm (gethash nm *%gf-table*))))
    (t nil)))

(defun %pos-eq (item lst)
  (let ((i 0) (found nil))
    (dolist (x lst)
      (when (eq x item) (setq found i) (return))
      (setq i (1+ i)))
    found))

(defun generic-function-name (gf) (%gf-name (%resolve-gf gf)))
(defun (setf generic-function-name) (new-name gf) (%set-gf-name (%resolve-gf gf) new-name))
(defun generic-function-methods (gf) (%gf-methods (%resolve-gf gf)))
(defun generic-function-lambda-list (gf) (%gf-lambda-list (%resolve-gf gf)))
(defun generic-function-argument-precedence-order (gf)
  (let* ((g (%resolve-gf gf))
         (ll (%gf-lambda-list g))
         (apo (%gf-apo g))
         (req nil))
    (dolist (x ll)
      (when (member x '(&optional &rest &key &allow-other-keys &aux) :test #'eq)
        (return))
      (push x req))
    (setq req (nreverse req))
    (if apo
        (mapcar (lambda (idx) (nth idx req)) apo)
        req)))
(defun generic-function-method-class (gf) (%gf-method-class (%resolve-gf gf)))
(defun generic-function-method-combination (gf) (%gf-mc (%resolve-gf gf)))
(defun generic-function-declarations (gf) (%gf-decls (%resolve-gf gf)))

(defun method-generic-function (m) (%m-gf m))
(defun %method-qualifiers-impl (m) (%m-qualifiers m))
(defun cl:method-qualifiers (m) (%method-qualifiers-impl m))
(defun method-lambda-list (m) (%m-lambda-list m))
(defun method-specializers (m) (%m-specializers m))
(defun method-function (m) (%m-function m))
(defun %function-keywords-impl (m)
  (values (%m-keywords m) (if (%m-allow-other-p m) t nil)))
(defun cl:function-keywords (m)
  (%function-keywords-impl m))

(defun find-generic-function (name &optional (errorp t))
  (let ((gf (gethash name *%gf-table*)))
    (if gf
        gf
        (if errorp
            (%err "No generic function named" name)
            nil))))

(defun %gf-p (x)
  (and (%rt-instance-p x)
       (subclassp (cl:class-of x) *%generic-function-class*)))

(defun %method-p (x)
  (and (%rt-instance-p x)
       (subclassp (cl:class-of x) *%method-class*)))

(defun %eql-specializer-p (x)
  (and (%rt-instance-p x)
       (eq (cl:class-of x) *%eql-specializer-class*)))

;;; ---- Lambda-List Parsing & Congruence (compile/load/execute) ----

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun %valid-fn-name-p (name)
    (or (and (symbolp name) (not (null name)) (not (eq name t)))
        (and (consp name) (eq (car name) 'setf)
             (consp (cdr name)) (null (cddr name))
             (symbolp (cadr name)) (not (null (cadr name))) (not (eq (cadr name) t)))))

  (defun %ll-keyword-p (sym)
    (member sym '(&optional &rest &key &allow-other-keys &aux) :test #'eq))

  (defun %parse-specialized-lambda-list (sll)
    (let ((sec ':req)
          (req-vars nil)
          (req-specs nil)
          (opt-items nil)
          (rest-var nil)
          (has-key nil)
          (key-items nil)
          (key-names nil)
          (allow-other nil)
          (aux-items nil)
          (cur sll))
      (tagbody
       lp
         (when (consp cur)
           (let ((item (car cur)))
             (setq cur (cdr cur))
             (cond
               ((eq item '&optional)
                (unless (eq sec ':req) (%prog-err "Misplaced &optional in method lambda list" sll))
                (setq sec ':opt))
               ((eq item '&rest)
                (unless (or (eq sec ':req) (eq sec ':opt))
                  (%prog-err "Misplaced &rest in method lambda list" sll))
                (unless (and (consp cur) (symbolp (car cur)) (not (%ll-keyword-p (car cur))))
                  (%prog-err "Missing variable after &rest" sll))
                (setq rest-var (car cur))
                (setq cur (cdr cur))
                (setq sec ':after-rest))
               ((eq item '&key)
                (unless (or (eq sec ':req) (eq sec ':opt) (eq sec ':after-rest))
                  (%prog-err "Misplaced &key in method lambda list" sll))
                (setq has-key t)
                (setq sec ':key))
               ((eq item '&allow-other-keys)
                (unless (eq sec ':key)
                  (%prog-err "Misplaced &allow-other-keys in method lambda list" sll))
                (setq allow-other t)
                (setq sec ':after-allow))
               ((eq item '&aux)
                (setq sec ':aux))
               (t
                (case sec
                  (:req
                   (cond
                     ((symbolp item)
                      (push item req-vars)
                      (push 't req-specs))
                     ((and (consp item) (consp (cdr item)) (null (cddr item)) (symbolp (car item)))
                      (push (car item) req-vars)
                      (push (cadr item) req-specs))
                     (t (%prog-err "Invalid specialized parameter" item))))
                  (:opt (push item opt-items))
                  (:key
                   (push item key-items)
                   (let ((kw (cond
                               ((symbolp item) (intern (symbol-name item) "KEYWORD"))
                               ((and (consp item) (consp (car item)) (symbolp (caar item)))
                                (caar item))
                               ((and (consp item) (symbolp (car item)))
                                (intern (symbol-name (car item)) "KEYWORD"))
                               (t (%prog-err "Invalid &key parameter" item)))))
                     (push kw key-names)))
                  (:aux (push item aux-items))
                  (otherwise (%prog-err "Unexpected parameter in lambda list" item))))))
           (go lp)))
      (when cur (%prog-err "Improper lambda list" sll))
      (setq req-vars (nreverse req-vars))
      (setq req-specs (nreverse req-specs))
      (setq opt-items (nreverse opt-items))
      (setq key-items (nreverse key-items))
      (setq key-names (nreverse key-names))
      (setq aux-items (nreverse aux-items))
      (let* ((ord-ll (append req-vars
                             (when opt-items (cons '&optional opt-items))
                             (when rest-var (list '&rest rest-var))
                             (when has-key (cons '&key key-items))
                             (when allow-other '(&allow-other-keys))
                             (when aux-items (cons '&aux aux-items))))
             (inner-ll (append req-vars
                               (when opt-items (cons '&optional opt-items))
                               (when rest-var (list '&rest rest-var))
                               (when has-key
                                 (append (cons '&key key-items) '(&allow-other-keys)))
                               (when aux-items (cons '&aux aux-items))))
             (gf-ll (append req-vars
                            (when opt-items
                              (cons '&optional
                                    (mapcar (lambda (o) (if (consp o) (car o) o)) opt-items)))
                            (when rest-var (list '&rest rest-var))
                            (when has-key
                              (append (cons '&key
                                            (mapcar (lambda (k)
                                                      (cond ((symbolp k) k)
                                                            ((consp (car k)) (list (caar k) (cadar k)))
                                                            (t (car k))))
                                                    key-items))
                                      (when allow-other '(&allow-other-keys)))))))
        (list ':req-vars req-vars
              ':req-specs req-specs
              ':opt-count (length opt-items)
              ':rest-p (if rest-var t nil)
              ':key-p has-key
              ':key-names key-names
              ':allow-other-keys-p allow-other
              ':ordinary-ll ord-ll
              ':inner-ll inner-ll
              ':gf-ll gf-ll))))

  (defun %parse-gf-lambda-list (ll)
    (let ((sec ':req)
          (req-vars nil)
          (opt-vars nil)
          (rest-var nil)
          (has-key nil)
          (key-items nil)
          (key-names nil)
          (allow-other nil)
          (cur ll))
      (tagbody
       lp
         (when (consp cur)
           (let ((item (car cur)))
             (setq cur (cdr cur))
             (cond
               ((eq item '&optional)
                (unless (eq sec ':req) (%prog-err "defgeneric: misplaced &optional" ll))
                (setq sec ':opt))
               ((eq item '&rest)
                (unless (or (eq sec ':req) (eq sec ':opt))
                  (%prog-err "defgeneric: misplaced &rest" ll))
                (unless (and (consp cur) (symbolp (car cur)) (not (%ll-keyword-p (car cur))))
                  (%prog-err "defgeneric: invalid &rest" ll))
                (setq rest-var (car cur))
                (setq cur (cdr cur))
                (setq sec ':after-rest))
               ((eq item '&key)
                (unless (or (eq sec ':req) (eq sec ':opt) (eq sec ':after-rest))
                  (%prog-err "defgeneric: misplaced &key" ll))
                (setq has-key t)
                (setq sec ':key))
               ((eq item '&allow-other-keys)
                (unless (eq sec ':key) (%prog-err "defgeneric: misplaced &allow-other-keys" ll))
                (setq allow-other t)
                (setq sec ':after-allow))
               ((eq item '&aux)
                (%prog-err "defgeneric: &aux not allowed in generic function lambda list" ll))
               (t
                (case sec
                  (:req
                   (unless (symbolp item)
                     (%prog-err "defgeneric: required parameter must be symbol" item))
                   (push item req-vars))
                  (:opt
                   (unless (or (symbolp item) (and (consp item) (null (cdr item)) (symbolp (car item))))
                     (%prog-err "defgeneric: optional parameter cannot have initform" item))
                   (push (if (consp item) (car item) item) opt-vars))
                  (:key
                   (push item key-items)
                   (cond
                     ((symbolp item)
                      (push (intern (symbol-name item) "KEYWORD") key-names))
                     ((and (consp item) (null (cdr item)) (symbolp (car item)))
                      (push (intern (symbol-name (car item)) "KEYWORD") key-names))
                     ((and (consp item) (null (cdr item)) (consp (car item))
                           (consp (cdar item)) (null (cddar item))
                           (symbolp (caar item)) (symbolp (cadar item)))
                      (push (caar item) key-names))
                     (t (%prog-err "defgeneric: invalid &key parameter" item))))
                  (otherwise (%prog-err "defgeneric: unexpected parameter" item))))))
           (go lp)))
      (when cur (%prog-err "defgeneric: improper lambda list" ll))
      (list ':req-vars (nreverse req-vars)
            ':opt-count (length opt-vars)
            ':rest-p (if rest-var t nil)
            ':key-p has-key
            ':key-names (nreverse key-names)
            ':allow-other-keys-p allow-other)))

  (defun %split-method-body (body)
    (let ((doc nil)
          (decls nil)
          (cur body))
      (tagbody
       lp
         (when (consp cur)
           (let ((form (car cur)))
             (cond
               ((and (stringp form) (null doc) (consp (cdr cur)))
                (setq doc form)
                (setq cur (cdr cur))
                (go lp))
               ((and (consp form) (eq (car form) 'declare))
                (push form decls)
                (setq cur (cdr cur))
                (go lp))))))
      (list doc (nreverse decls) cur)))

  (defun extract-lambda-list (specialized-lambda-list)
    (getf (%parse-specialized-lambda-list specialized-lambda-list) ':ordinary-ll))

  (defun extract-specializer-names (specialized-lambda-list)
    (getf (%parse-specialized-lambda-list specialized-lambda-list) ':req-specs)))

(defun %compute-apo-indices (req-vars apo)
  (if (null apo)
      (let ((res nil) (i 0))
        (dolist (v req-vars)
          (declare (ignore v))
          (push i res)
          (setq i (1+ i)))
        (nreverse res))
      (progn
        (unless (= (length apo) (length req-vars))
          (%prog-err ":argument-precedence-order length mismatch" apo))
        (let ((indices nil))
          (dolist (sym apo)
            (let ((pos (%pos-eq sym req-vars)))
              (unless pos
                (%prog-err ":argument-precedence-order unknown parameter" sym))
              (when (%memq pos indices)
                (%prog-err ":argument-precedence-order duplicate parameter" sym))
              (push pos indices)))
          (nreverse indices)))))

(defun %check-ll-congruence-fast (gf m-req m-opt m-rest m-key m-keys m-aok)
  (let ((gf-req (%gf-req-count gf))
        (gf-opt (%gf-opt-count gf))
        (gf-rest (%gf-rest-p gf))
        (gf-key (%gf-key-p gf))
        (gf-keys (%gf-key-names gf)))
    (unless (= gf-req m-req)
      (%err "Method required parameter count not congruent with generic function" (%gf-name gf)))
    (unless (= gf-opt m-opt)
      (%err "Method optional parameter count not congruent with generic function" (%gf-name gf)))
    (unless (eq (or gf-rest gf-key) (or m-rest m-key))
      (%err "Method &rest/&key presence not congruent with generic function" (%gf-name gf)))
    (when (and gf-key m-key (not m-aok))
      (dolist (gk gf-keys)
        (unless (%memq gk m-keys)
          (%err "Method missing required generic function keyword parameter" gk))))))

(defun %check-lambda-list-congruence (gf parsed-m)
  (%check-ll-congruence-fast
   gf
   (length (getf parsed-m ':req-vars))
   (getf parsed-m ':opt-count)
   (getf parsed-m ':rest-p)
   (getf parsed-m ':key-p)
   (getf parsed-m ':key-names)
   (getf parsed-m ':allow-other-keys-p)))

;;; ---- Method Applicability, Specificity & Dispatch ----

(defun %specializer-matches-val-p (val spec)
  (cond
    ((%eql-specializer-p spec)
     (eql val (eql-specializer-object spec)))
    ((class-p spec)
     (subclassp (cl:class-of val) spec))
    (t nil)))

(defun %specializer-matches-class-p (cls spec)
  (if (class-p spec)
      (subclassp cls spec)
      nil))

(defun %cpl-pos (target cpl)
  (let ((i 0)
        (found nil))
    (dolist (c cpl)
      (when (eq c target)
        (setq found i)
        (return))
      (setq i (1+ i)))
    (or found 999999)))

(defun %method-more-specific-p (m1 m2 arg-classes apo)
  (let ((sp1 (%m-specializers m1))
        (sp2 (%m-specializers m2))
        (decided nil)
        (res nil))
    (dolist (pos apo)
      (let ((s1 (nth pos sp1))
            (s2 (nth pos sp2)))
        (unless (eq s1 s2)
          (cond
            ((%eql-specializer-p s1)
             (unless (%eql-specializer-p s2)
               (setq decided t)
               (setq res t)))
            ((%eql-specializer-p s2)
             (setq decided t)
             (setq res nil))
            (t
             (let* ((cpl (class-precedence-list (nth pos arg-classes)))
                    (p1 (%cpl-pos s1 cpl))
                    (p2 (%cpl-pos s2 cpl)))
               (when (/= p1 p2)
                 (setq decided t)
                 (setq res (< p1 p2))))))
          (when decided (return)))))
    res))

(defun %sort-methods (methods arg-classes apo)
  ;; Insertion sort (stable, deterministic, small method lists).
  (let ((sorted nil))
    (dolist (m methods)
      (let ((inserted nil)
            (prefix nil)
            (cur sorted))
        (tagbody
         lp
           (when (and (not inserted) (consp cur))
             (if (%method-more-specific-p m (car cur) arg-classes apo)
                 (progn
                   (setq sorted (append (nreverse prefix) (cons m cur)))
                   (setq inserted t))
                 (progn
                   (push (car cur) prefix)
                   (setq cur (cdr cur))
                   (go lp)))))
        (unless inserted
          (setq sorted (append (nreverse prefix) (list m))))))
    sorted))

(defun compute-applicable-methods-using-classes (gf classes)
  (let* ((gf (%resolve-gf gf))
         (req (%gf-req-count gf)))
    (unless gf (%err "compute-applicable-methods-using-classes: expected generic-function" gf))
    (when (< (length classes) req)
      (%err "Too few argument classes for generic function" (%gf-name gf)))
    (let ((req-classes (subseq classes 0 req))
          (uncertain nil)
          (applicable nil))
      (dolist (m (%gf-methods gf))
        (let ((specs (%m-specializers m))
              (match t)
              (saw-eql nil))
          (let ((cs req-classes)
                (ss specs))
            (tagbody
             lp
               (when (and match (consp cs))
                 (let ((c (car cs))
                       (s (car ss)))
                   (cond
                     ((%eql-specializer-p s)
                      (when (subclassp c (cl:class-of (eql-specializer-object s)))
                        (setq saw-eql t)
                        (setq match nil)))
                     ((not (subclassp c s))
                      (setq match nil))))
                 (setq cs (cdr cs))
                 (setq ss (cdr ss))
                 (go lp))))
          (when saw-eql
            (setq uncertain t)
            (return))
          (when match
            (push m applicable))))
      (if uncertain
          (values nil nil)
          (values (%sort-methods (nreverse applicable) req-classes (%gf-apo gf)) t)))))

(defun %compute-applicable-methods-impl (gf args)
  (let* ((gf (%resolve-gf gf))
         (req (%gf-req-count gf)))
    (unless gf (%err "compute-applicable-methods: expected generic-function" gf))
    (when (< (length args) req)
      (error 'program-error))
    (let ((req-args (subseq args 0 req))
          (arg-classes nil)
          (applicable nil))
      (dolist (a req-args)
        (push (cl:class-of a) arg-classes))
      (setq arg-classes (nreverse arg-classes))
      (dolist (m (%gf-methods gf))
        (let ((specs (%m-specializers m))
              (as req-args)
              (ok t))
          (tagbody
           lp
             (when (and ok (consp as))
               (unless (%specializer-matches-val-p (car as) (car specs))
                 (setq ok nil))
               (setq as (cdr as))
               (setq specs (cdr specs))
               (go lp)))
          (when ok (push m applicable))))
      (%sort-methods (nreverse applicable) arg-classes (%gf-apo gf)))))

;;; ---- Synthetic Methods, CALL-NEXT-METHOD & Eval-Free Effective-Method Evaluator ----

(defun %make-synthetic-method (runner-fn)
  ;; Lightweight synthetic method token for MAKE-METHOD inside effective methods.
  (vector '%__rlisp-synth-method__ runner-fn))

(defun %synth-method-p (x)
  (and (simple-vector-p x)
       (= (cl::%prim-length x) 2)
       (eq (svref x 0) '%__rlisp-synth-method__)))

(defun %invoke-method-obj (gf method-obj args next-methods)
  (if (%synth-method-p method-obj)
      (funcall (svref method-obj 1) gf method-obj args next-methods)
      (funcall (%m-function method-obj) gf method-obj args next-methods)))

(defun %invoke-next-method (gf cur-method orig-args cnm-args next-methods)
  (if (null next-methods)
      (apply #'cl:no-next-method gf cur-method (or cnm-args orig-args))
      (let ((call-args
             (if (null cnm-args)
                 orig-args
                 (progn
                   (when (< (length cnm-args) (%gf-req-count gf))
                     (%err "call-next-method: too few arguments" (%gf-name gf)))
                   (when (and (not (%gf-rest-p gf))
                              (not (%gf-key-p gf))
                              (> (length cnm-args) (+ (%gf-req-count gf) (%gf-opt-count gf))))
                     (%err "call-next-method: too many arguments" (%gf-name gf)))
                   ;; CLHS §7.6.6: ordered applicable methods must match unless classes unchanged
                   (let ((orig-meths (%compute-applicable-methods-impl gf orig-args))
                         (new-meths (%compute-applicable-methods-impl gf cnm-args)))
                     (unless (equal orig-meths new-meths)
                       (%err "call-next-method: new arguments change applicable methods" (%gf-name gf))))
                   cnm-args))))
        (%invoke-method-obj gf (car next-methods) call-args (cdr next-methods)))))

(defun %resolve-em-method-ref (ref env gf all-args)
  (cond
    ((or (%method-p ref) (%synth-method-p ref)) ref)
    ((and (consp ref) (eq (car ref) 'cl:make-method))
     (let ((subform (cadr ref)))
       (%make-synthetic-method
        (lambda (%g %m %a %nm)
          (declare (ignore %g %m %nm))
          (%eval-em-form subform env %g %a)))))
    (t (%eval-em-form ref env gf all-args))))

(defun %eval-em-apply-builtin (op evaled-args)
  (case op
    (+ (apply #'+ evaled-args))
    (- (apply #'- evaled-args))
    (* (apply #'* evaled-args))
    (/ (apply #'/ evaled-args))
    (1+ (1+ (car evaled-args)))
    (1- (1- (car evaled-args)))
    (max (apply #'max evaled-args))
    (min (apply #'min evaled-args))
    (list evaled-args)
    (append (apply #'append evaled-args))
    (nconc (apply #'nconc evaled-args))
    (cons (cons (car evaled-args) (cadr evaled-args)))
    (not (not (car evaled-args)))
    (null (null (car evaled-args)))
    (car (car (car evaled-args)))
    (cdr (cdr (car evaled-args)))
    (eq (eq (car evaled-args) (cadr evaled-args)))
    (eql (eql (car evaled-args) (cadr evaled-args)))
    (equal (equal (car evaled-args) (cadr evaled-args)))
    (values (values-list evaled-args))
    (otherwise (apply (fdefinition op) evaled-args))))

(defun %eval-em-progn (forms env gf all-args)
  (cond
    ((null forms) nil)
    ((null (cdr forms)) (%eval-em-form (car forms) env gf all-args))
    (t (%eval-em-form (car forms) env gf all-args)
       (%eval-em-progn (cdr forms) env gf all-args))))

(defun %eval-em-form (form env gf all-args)
  (cond
    ((or (null form) (eq form t) (numberp form) (stringp form)
         (characterp form) (keywordp form) (%method-p form)
         (%synth-method-p form) (functionp form))
     form)
    ((symbolp form)
     (let ((cell (%assq form env)))
       (if cell
           (cdr cell)
           (%err "Effective method form: unbound variable" form))))
    ((consp form)
     (let ((op (car form))
           (args (cdr form)))
       (case op
         (quote (car args))
         (function
          (let ((target (car args)))
            (if (or (symbolp target) (and (consp target) (eq (car target) 'setf)))
                (fdefinition target)
                (%err "Effective method form: unsupported function form" target))))
         (cl:call-method
          (let* ((m-obj (%resolve-em-method-ref (car args) env gf all-args))
                 (next-list (mapcar (lambda (nr) (%resolve-em-method-ref nr env gf all-args))
                                    (cadr args))))
            (%invoke-method-obj gf m-obj all-args next-list)))
         (cl:make-method
          (%make-synthetic-method
           (lambda (%g %m %a %nm)
             (declare (ignore %g %m %nm))
             (%eval-em-form (car args) env %g %a))))
         (%with-mc-args
          (let ((new-env (%eval-mc-args-bindings (car args) (cadr args) all-args env gf)))
            (%eval-em-form (caddr args) new-env gf all-args)))
         (progn (%eval-em-progn args env gf all-args))
         (prog1
          (if (null args)
              nil
              (let ((res (%eval-em-form (car args) env gf all-args)))
                (dolist (f (cdr args)) (%eval-em-form f env gf all-args))
                res)))
         (multiple-value-prog1
          (if (null args)
              nil
              (let ((vals (multiple-value-list (%eval-em-form (car args) env gf all-args))))
                (dolist (f (cdr args)) (%eval-em-form f env gf all-args))
                (values-list vals))))
         (if
          (if (%eval-em-form (car args) env gf all-args)
              (%eval-em-form (cadr args) env gf all-args)
              (when (consp (cddr args))
                (%eval-em-form (caddr args) env gf all-args))))
         (when
          (when (%eval-em-form (car args) env gf all-args)
            (%eval-em-progn (cdr args) env gf all-args)))
         (unless
          (unless (%eval-em-form (car args) env gf all-args)
            (%eval-em-progn (cdr args) env gf all-args)))
         (and
          (if (null args)
              t
              (let ((cur args))
                (tagbody
                 lp
                   (when (consp (cdr cur))
                     (unless (%eval-em-form (car cur) env gf all-args)
                       (return-from %eval-em-form nil))
                     (setq cur (cdr cur))
                     (go lp)))
                (%eval-em-form (car cur) env gf all-args))))
         (or
          (if (null args)
              nil
              (let ((cur args))
                (tagbody
                 lp
                   (when (consp (cdr cur))
                     (let ((v (%eval-em-form (car cur) env gf all-args)))
                       (when v (return-from %eval-em-form v)))
                     (setq cur (cdr cur))
                     (go lp)))
                (%eval-em-form (car cur) env gf all-args))))
         (cond
          (let ((res nil))
            (dolist (cl args)
              (let ((test-val (%eval-em-form (car cl) env gf all-args)))
                (when test-val
                  (setq res (if (null (cdr cl))
                                test-val
                                (%eval-em-progn (cdr cl) env gf all-args)))
                  (return))))
            res))
         (let
          (let ((new-env env))
            (dolist (b (car args))
              (if (symbolp b)
                  (push (cons b nil) new-env)
                  (push (cons (car b) (%eval-em-form (cadr b) env gf all-args)) new-env)))
            (%eval-em-progn (cdr args) new-env gf all-args)))
         (let*
          (let ((new-env env))
            (dolist (b (car args))
              (if (symbolp b)
                  (push (cons b nil) new-env)
                  (push (cons (car b) (%eval-em-form (cadr b) new-env gf all-args)) new-env)))
            (%eval-em-progn (cdr args) new-env gf all-args)))
         (block
          (let* ((bname (car args))
                 (tag (gensym "EM-BLK"))
                 (new-env (cons (cons (cons ':block bname) tag) env)))
            (catch tag
              (%eval-em-progn (cdr args) new-env gf all-args))))
         (return-from
          (let* ((bname (car args))
                 (cell (assoc (cons ':block bname) env :test #'equal)))
            (unless cell (%err "Effective method form: unknown block" bname))
            (throw (cdr cell)
              (if (consp (cdr args))
                  (%eval-em-form (cadr args) env gf all-args)
                  nil))))
         (unwind-protect
          (unwind-protect
              (%eval-em-form (car args) env gf all-args)
            (%eval-em-progn (cdr args) env gf all-args)))
         (apply
          (let ((fn (let ((f (%eval-em-form (car args) env gf all-args)))
                      (if (symbolp f) (fdefinition f) f)))
                (evaled (mapcar (lambda (a) (%eval-em-form a env gf all-args)) (cdr args))))
            (apply #'apply fn evaled)))
         (funcall
          (let ((fn (let ((f (%eval-em-form (car args) env gf all-args)))
                      (if (symbolp f) (fdefinition f) f)))
                (evaled (mapcar (lambda (a) (%eval-em-form a env gf all-args)) (cdr args))))
            (apply fn evaled)))
         (otherwise
          (let ((evaled (mapcar (lambda (a) (%eval-em-form a env gf all-args)) args)))
            (%eval-em-apply-builtin op evaled))))))
    (t form)))

;;; ---- Built-in & User Method Combinations (10 ANSI Built-ins + Short/Long Forms) ----

(defun cl:invalid-method-error (method format-control &rest format-arguments)
  (declare (ignore format-arguments))
  (%err (concatenate 'string "Invalid method " (prin1-to-string method) ": " format-control)))

(defun cl:method-combination-error (format-control &rest format-arguments)
  (declare (ignore format-arguments))
  (%err (concatenate 'string "Method combination error: " format-control)))

(defun %wrap-around-methods (around-methods core-form)
  (if (null around-methods)
      core-form
      `(cl:call-method ,(car around-methods)
                       ,(append (cdr around-methods)
                                (list (list 'cl:make-method core-form))))))

(defun %compute-standard-em (gf methods)
  (declare (ignore gf))
  (let ((around nil)
        (before nil)
        (primary nil)
        (after nil))
    (dolist (m methods)
      (let ((qs (%m-qualifiers m)))
        (cond
          ((null qs) (push m primary))
          ((equal qs '(:around)) (push m around))
          ((equal qs '(:before)) (push m before))
          ((equal qs '(:after)) (push m after))
          (t (cl:invalid-method-error m "Invalid qualifier for STANDARD method combination")))))
    (setq around (nreverse around))
    (setq before (nreverse before))
    (setq primary (nreverse primary))
    (setq after (nreverse after))
    (when (null primary)
      (return-from %compute-standard-em nil))
    (let* ((primary-form `(cl:call-method ,(car primary) ,(cdr primary)))
           (core-form
            (if (or before after)
                `(multiple-value-prog1
                     (progn
                       ,@(mapcar (lambda (b) `(cl:call-method ,b)) before)
                       ,primary-form)
                   ,@(mapcar (lambda (a) `(cl:call-method ,a)) (reverse after)))
                primary-form)))
      (%wrap-around-methods around core-form))))

(defun %make-operator-mc-fn (mc-name real-op identity-with-one-arg)
  (lambda (gf methods options)
    (declare (ignore gf))
    (let ((order ':most-specific-first))
      (when options
        (unless (and (null (cdr options))
                     (or (eq (car options) ':most-specific-first)
                         (eq (car options) ':most-specific-last)))
          (cl:method-combination-error "Invalid method combination option"))
        (setq order (car options)))
      (let ((around nil)
            (primary nil))
        (dolist (m methods)
          (let ((qs (%m-qualifiers m)))
            (cond
              ((equal qs '(:around)) (push m around))
              ((and (consp qs) (null (cdr qs)) (eq (car qs) mc-name))
               (push m primary))
              (t (cl:invalid-method-error m "Invalid method qualifier for operator method combination")))))
        (setq around (nreverse around))
        (setq primary (if (eq order ':most-specific-last) primary (nreverse primary)))
        (when (null primary)
          (cl:method-combination-error "No applicable primary methods"))
        (let ((core
               (if (and identity-with-one-arg (null (cdr primary)))
                   `(cl:call-method ,(car primary))
                   `(,real-op ,@(mapcar (lambda (m) `(cl:call-method ,m)) primary)))))
          (%wrap-around-methods around core))))))

(defun %register-builtin-method-combinations ()
  (setf (gethash 'standard *%method-combinations*)
        (lambda (gf methods options)
          (when options
            (cl:method-combination-error "STANDARD method combination takes no options"))
          (%compute-standard-em gf methods)))
  (dolist (spec '((progn progn t)
                  (and and t)
                  (or or t)
                  (list list nil)
                  (append append t)
                  (nconc nconc t)
                  (+ + t)
                  (max max t)
                  (min min t)))
    (setf (gethash (car spec) *%method-combinations*)
          (%make-operator-mc-fn (car spec) (cadr spec) (caddr spec)))))

(defun compute-effective-method (gf mc-spec methods)
  (%clos-ensure-init)
  (let* ((mc-name (if (consp mc-spec) (car mc-spec) mc-spec))
         (mc-opts (if (consp mc-spec) (cdr mc-spec) nil))
         (fn (gethash mc-name *%method-combinations*)))
    (unless fn
      (cl:method-combination-error "Unknown method combination"))
    (funcall fn gf methods mc-opts)))

(defvar *%orig-cem-fn* #'compute-effective-method)

;;; ---- DEFINE-METHOD-COMBINATION (Short-Form & Long-Form, 100% eval-free) ----

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun %mc-pattern-match-p (pattern quals)
    (cond
      ((eq pattern '*) t)
      ((null pattern) (null quals))
      ((symbolp pattern)
       (funcall (fdefinition pattern) quals))
      ((consp pattern)
       (labels ((match-list (pat xs)
                  (cond
                    ((eq pat '*) t)
                    ((null pat) (null xs))
                    ((consp pat)
                     (and (consp xs)
                          (or (eq (car pat) '*) (equal (car pat) (car xs)))
                          (match-list (cdr pat) (cdr xs))))
                    (t (equal pat xs)))))
         (match-list pattern quals)))
      (t (equal pattern quals))))

  (defun %parse-mc-group (grp)
    (unless (and (consp grp) (symbolp (car grp)))
      (%err "define-method-combination: invalid method group" grp))
    (let ((gname (car grp))
          (cur (cdr grp))
          (pats nil)
          (order ':most-specific-first)
          (required nil))
      (tagbody
       lp
         (when (consp cur)
           (if (keywordp (car cur))
               (progn
                 (unless (consp (cdr cur))
                   (%err "define-method-combination: odd keyword option in group" grp))
                 (case (car cur)
                   (:order (setq order (cadr cur)))
                   (:required (setq required (cadr cur)))
                   (:description nil)
                   (otherwise (%err "define-method-combination: unknown group option" (car cur))))
                 (setq cur (cddr cur))
                 (go lp))
               (progn
                 (push (car cur) pats)
                 (setq cur (cdr cur))
                 (go lp)))))
      (list gname (nreverse pats) order required)))

  (defun %mc-classify-methods (methods group-specs)
    ;; Returns parallel list of matched method lists for each group in group-specs.
    (let ((buckets (make-array (length group-specs) :initial-element nil)))
      (dolist (m methods)
        (let ((qs (%m-qualifiers m))
              (matched nil)
              (gi 0))
          (dolist (gs group-specs)
            (let ((pats (cadr gs)))
              (dolist (pat pats)
                (when (%mc-pattern-match-p pat qs)
                  (setf (svref buckets gi) (cons m (svref buckets gi)))
                  (setq matched t)
                  (return))))
            (when matched (return))
            (setq gi (1+ gi)))
          (unless matched
            (cl:invalid-method-error m "Method does not match any method group"))))
      (let ((res nil)
            (n (length group-specs))
            (i 0))
        (tagbody
         lp
           (when (< i n)
             (let* ((gs (nth i group-specs))
                    (ord (caddr gs))
                    (req (cadddr gs))
                    (ms (svref buckets i)))
               (when (eq ord ':most-specific-first)
                 (setq ms (nreverse ms)))
               (when (and req (null ms))
                 (cl:method-combination-error "Required method group is empty"))
               (push ms res)
               (setq i (1+ i))
               (go lp))))
        (nreverse res)))))

  (defun %mc-arg-ll-kw-p (sym)
    (member sym '(&whole &optional &rest &body &key &allow-other-keys &aux) :test #'eq))

  (defun %mc-arg-placeholders (arg-ll)
    (let ((sec ':req)
          (alist nil))
      (labels ((add-var (v)
                 (when (and (symbolp v) (not (assoc v alist :test #'eq)))
                   (push (cons v (gensym "MC-ARG")) alist))))
        (dolist (item arg-ll)
          (cond
            ((%mc-arg-ll-kw-p item)
             (setq sec item))
            ((member sec '(:req &whole &rest &body) :test #'eq)
             (add-var item)
             (when (eq sec '&whole) (setq sec ':req)))
            ((member sec '(&optional &aux) :test #'eq)
             (if (consp item)
                 (progn
                   (add-var (car item))
                   (when (consp (cddr item))
                     (add-var (caddr item))))
                 (add-var item)))
            ((eq sec '&key)
             (if (consp item)
                 (let ((vpart (car item)))
                   (add-var (if (consp vpart) (cadr vpart) vpart))
                   (when (consp (cddr item))
                     (add-var (caddr item))))
                 (add-var item))))))
      (nreverse alist)))

  (defun %eval-mc-args-bindings (arg-ll alist all-args env gf)
    (let ((cur all-args)
          (sec ':req)
          (new-env env)
          (ll arg-ll))
      (labels ((bind-var (v val)
                 (let ((cell (assoc v alist :test #'eq)))
                   (when cell
                     (push (cons (cdr cell) val) new-env)))))
        (when (and (consp ll) (eq (car ll) '&whole) (consp (cdr ll)))
          (bind-var (cadr ll) all-args)
          (setq ll (cddr ll)))
        (dolist (item ll)
          (cond
            ((%mc-arg-ll-kw-p item)
             (setq sec item))
            ((eq sec ':req)
             (let ((val (if (consp cur)
                            (prog1 (car cur) (setq cur (cdr cur)))
                            nil)))
               (bind-var item val)))
            ((eq sec '&optional)
             (let* ((v (if (consp item) (car item) item))
                    (init (if (and (consp item) (consp (cdr item))) (cadr item) nil))
                    (supp (if (and (consp item) (consp (cddr item))) (caddr item) nil)))
               (if (consp cur)
                   (progn
                     (bind-var v (car cur))
                     (when supp (bind-var supp t))
                     (setq cur (cdr cur)))
                   (progn
                     (bind-var v (if init (%eval-em-form init new-env gf all-args) nil))
                     (when supp (bind-var supp nil))))))
            ((member sec '(&rest &body) :test #'eq)
             (bind-var item cur))
            ((eq sec '&key)
             (let* ((spec (if (consp item) (car item) item))
                    (kw (if (consp spec)
                            (car spec)
                            (intern (symbol-name spec) "KEYWORD")))
                    (v (if (consp spec) (cadr spec) spec))
                    (init (if (and (consp item) (consp (cdr item))) (cadr item) nil))
                    (supp (if (and (consp item) (consp (cddr item))) (caddr item) nil))
                    (found nil)
                    (found-val nil)
                    (tail cur))
               (tagbody
                lp-k
                  (when (and (consp tail) (consp (cdr tail)))
                    (if (eq (car tail) kw)
                        (progn
                          (setq found t)
                          (setq found-val (cadr tail)))
                        (progn
                          (setq tail (cddr tail))
                          (go lp-k)))))
               (if found
                   (progn
                     (bind-var v found-val)
                     (when supp (bind-var supp t)))
                   (progn
                     (bind-var v (if init (%eval-em-form init new-env gf all-args) nil))
                     (when supp (bind-var supp nil))))))
            ((eq sec '&aux)
             (let* ((v (if (consp item) (car item) item))
                    (init (if (and (consp item) (consp (cdr item))) (cadr item) nil)))
               (bind-var v (if init (%eval-em-form init new-env gf all-args) nil)))))))
      new-env))

  (defmacro cl:define-method-combination (name &rest args)
  (unless (symbolp name)
    (%err "define-method-combination: name must be a symbol" name))
  (if (or (null args) (keywordp (car args)))
      ;; Short form
      (let ((operator name)
            (id-one nil)
            (cur args))
        (tagbody
         lp
           (when (consp cur)
             (unless (consp (cdr cur))
               (%err "define-method-combination: odd options in short form" args))
             (case (car cur)
               (:operator (setq operator (cadr cur)))
               (:identity-with-one-argument (setq id-one (cadr cur)))
               (:documentation nil)
               (otherwise (%err "define-method-combination: unknown option" (car cur))))
             (setq cur (cddr cur))
             (go lp)))
        `(progn
           (setf (gethash ',name *%method-combinations*)
                 (%make-operator-mc-fn ',name ',operator ',id-one))
           ',name))
      ;; Long form
      (let* ((lambda-list (car args))
             (group-forms (cadr args))
             (rest-body (cddr args))
             (parsed-groups (mapcar #'%parse-mc-group group-forms))
             (gf-var nil)
             (arg-ll nil)
             (has-arg-ll nil)
             (body-forms rest-body))
        ;; Extract optional (:arguments ...) and (:generic-function ...)
        (tagbody
         lp-opt
           (when (and (consp body-forms) (consp (car body-forms)))
             (cond
               ((eq (caar body-forms) ':arguments)
                (setq has-arg-ll t)
                (setq arg-ll (cdar body-forms))
                (setq body-forms (cdr body-forms))
                (go lp-opt))
               ((eq (caar body-forms) ':generic-function)
                (setq gf-var (cadar body-forms))
                (setq body-forms (cdr body-forms))
                (go lp-opt)))))
        (let* ((split (%split-method-body body-forms))
               (decls (cadr split))
               (forms (caddr split))
               (gf-sym (or gf-var (gensym "MC-GF")))
               (methods-sym (gensym "MC-METHODS"))
               (opts-sym (gensym "MC-OPTS"))
               (buckets-sym (gensym "MC-BUCKETS"))
               (arg-alist (when has-arg-ll (%mc-arg-placeholders arg-ll)))
               (arg-bindings
                (when has-arg-ll
                  (mapcar (lambda (p) (list (car p) `',(cdr p))) arg-alist)))
               (group-bindings
                (let ((idx 0) (gb nil))
                  (dolist (pg parsed-groups)
                    (push (list (car pg) `(nth ,idx ,buckets-sym)) gb)
                    (setq idx (1+ idx)))
                  (nreverse gb))))
          `(progn
             (setf (gethash ',name *%method-combinations*)
                   (lambda (,gf-sym ,methods-sym ,opts-sym)
                     ,@(unless gf-var `((declare (ignore ,gf-sym))))
                     (destructuring-bind ,lambda-list ,opts-sym
                       (let* ((,buckets-sym
                               (%mc-classify-methods
                                ,methods-sym
                                (list ,@(mapcar (lambda (pg)
                                                  `(list ',(car pg) ',(cadr pg) ,(caddr pg) ,(cadddr pg)))
                                                parsed-groups))))
                              ,@group-bindings
                              ,@arg-bindings)
                         ,@decls
                         ,(if has-arg-ll
                              `(list '%with-mc-args ',arg-ll ',arg-alist (progn ,@forms))
                              `(progn ,@forms))))))
             ',name)))))

;;; ---- Generic Function Dispatch & Caching ----

(defun %validate-gf-call-keywords (gf applicable args)
  (let* ((req (%gf-req-count gf))
         (opt (%gf-opt-count gf))
         (key-pos (+ req opt))
         (any-key (or (%gf-key-p gf)
                      (let ((found nil))
                        (dolist (m applicable)
                          (when (%m-allow-other-p m) (setq found t))
                          (when (%m-keywords m) (setq found t)))
                        found))))
    (when (and any-key (> (length args) key-pos))
      (let ((tail (nthcdr key-pos args)))
        ;; Check even length
        (let ((cur tail))
          (tagbody
           lp-even
             (when (consp cur)
               (unless (consp (cdr cur))
                 (%prog-err "Odd number of keyword arguments to generic function" (%gf-name gf)))
               (setq cur (cddr cur))
               (go lp-even))))
        ;; If any applicable method has &allow-other-keys, or (&rest without &key), or call has :allow-other-keys truthy -> ok
        (let ((allow-all (or (%gf-allow-other-p gf)
                             (let ((found nil))
                               (dolist (m applicable)
                                 (when (%m-allow-other-p m)
                                   (setq found t)
                                   (return))
                                 (when (and (not (%gf-key-p gf))
                                            (%memq '&rest (%m-lambda-list m))
                                            (not (%memq '&key (%m-lambda-list m))))
                                   (setq found t)
                                   (return)))
                               found))))
          (unless allow-all
            ;; First :allow-other-keys in tail
            (let ((cur tail) (seen-aok nil))
              (tagbody
               lp-aok
                 (when (and (not seen-aok) (consp cur))
                   (when (eq (car cur) ':allow-other-keys)
                     (setq seen-aok t)
                     (when (cadr cur) (setq allow-all t)))
                   (setq cur (cddr cur))
                   (go lp-aok)))))
          (unless allow-all
            (let ((valid (append '(:allow-other-keys) (%gf-key-names gf))))
              (dolist (m applicable)
                (dolist (kw (%m-keywords m))
                  (push kw valid)))
              (let ((cur tail))
                (tagbody
                 lp-chk
                   (when (consp cur)
                     (unless (%memq (car cur) valid)
                       (%prog-err "Invalid keyword argument to generic function" (car cur)))
                     (setq cur (cddr cur))
                     (go lp-chk)))))))))))

(defun %compile-std-chain-1 (gf chain before primary after)
  (labels ((adapt-to-3 (m)
             (let ((entry (and *%method-fast1-table* (gethash m *%method-fast1-table*))))
               (if entry
                   entry
                   (cons t (lambda (a0 nxt)
                             (let ((next-list (when nxt (list (%make-synthetic-method
                                                             (lambda (%g %m %a %nm)
                                                               (declare (ignore %g %m %nm))
                                                               (funcall nxt (car %a))))))))
                               (funcall (%m-function m) gf m (list a0) next-list)))))))
           (build-seq (ms tail-fn)
             (if (null ms)
                 tail-fn
                 (let* ((m (car ms))
                        (info (adapt-to-3 m))
                        (cnm-p (car info))
                        (fn (cdr info)))
                   (if (not cnm-p)
                       fn
                       (let ((nxt (build-seq (cdr ms) tail-fn)))
                         (lambda (a0)
                           (funcall fn a0 nxt))))))))
    (let ((prim-fn (build-seq primary nil)))
      (if (and (null before) (null after))
          (build-seq chain prim-fn)
          (let* ((b-fns (mapcar (lambda (b) (cdr (adapt-to-3 b))) before))
                 (a-fns (mapcar (lambda (a) (cdr (adapt-to-3 a))) (reverse after)))
                 (b-cnm (mapcar (lambda (b) (car (adapt-to-3 b))) before))
                 (a-cnm (mapcar (lambda (a) (car (adapt-to-3 a))) (reverse after)))
                 (core-fn (lambda (a0)
                            (let ((bs b-fns) (bcs b-cnm))
                              (tagbody
                               blp
                                 (when bs
                                   (if (car bcs) (funcall (car bs) a0 nil) (funcall (car bs) a0))
                                   (setq bs (cdr bs) bcs (cdr bcs))
                                   (go blp))))
                            (multiple-value-prog1
                                (funcall prim-fn a0)
                              (let ((as a-fns) (acs a-cnm))
                                (tagbody
                                 alp
                                   (when as
                                     (if (car acs) (funcall (car as) a0 nil) (funcall (car as) a0))
                                     (setq as (cdr as) acs (cdr acs))
                                     (go alp))))))))
            (build-seq chain core-fn))))))

(defun %compile-std-chain-2 (gf around before primary after)
  (labels ((adapt-to-3 (m)
             (let ((entry (and *%method-fast2-table* (gethash m *%method-fast2-table*))))
               (if entry
                   entry
                   (cons t (lambda (a0 a1 nxt)
                             (let ((next-list (when nxt (list (%make-synthetic-method
                                                             (lambda (%g %m %a %nm)
                                                               (declare (ignore %g %m %nm))
                                                               (funcall nxt (car %a) (cadr %a))))))))
                               (funcall (%m-function m) gf m (list a0 a1) next-list)))))))
           (build-seq (ms tail-fn)
             (if (null ms)
                 tail-fn
                 (let* ((m (car ms))
                        (info (adapt-to-3 m))
                        (cnm-p (car info))
                        (fn (cdr info)))
                   (if (not cnm-p)
                       fn
                       (let ((nxt (build-seq (cdr ms) tail-fn)))
                         (lambda (a0 a1)
                           (funcall fn a0 a1 nxt))))))))
    (let ((prim-fn (build-seq primary nil)))
      (let ((core-fn
             (if (and (null before) (null after))
                 prim-fn
                 (let ((b-fns (mapcar (lambda (b) (cdr (adapt-to-3 b))) before))
                       (a-fns (mapcar (lambda (a) (cdr (adapt-to-3 a))) (reverse after)))
                       (b-cnm (mapcar (lambda (b) (car (adapt-to-3 b))) before))
                       (a-cnm (mapcar (lambda (a) (car (adapt-to-3 a))) (reverse after))))
                   (lambda (a0 a1)
                     (let ((bs b-fns) (bcs b-cnm))
                       (tagbody
                        blp
                          (when bs
                            (if (car bcs) (funcall (car bs) a0 a1 nil) (funcall (car bs) a0 a1))
                            (setq bs (cdr bs) bcs (cdr bcs))
                            (go blp))))
                     (multiple-value-prog1
                         (funcall prim-fn a0 a1)
                       (let ((as a-fns) (acs a-cnm))
                         (tagbody
                          alp
                            (when as
                              (if (car acs) (funcall (car as) a0 a1 nil) (funcall (car as) a0 a1))
                              (setq as (cdr as) acs (cdr acs))
                              (go alp))))))))))
        (build-seq around core-fn)))))

(defun %compile-std-chain-N (gf around before primary after)
  (let* ((rev-after (reverse after))
         (core-m
          (if (and (null before) (null after))
              nil
              (%make-synthetic-method
               (lambda (%g %m call-args %nm)
                 (declare (ignore %g %m %nm))
                 (dolist (bm before)
                   (funcall (%m-function bm) gf bm call-args nil))
                 (multiple-value-prog1
                     (funcall (%m-function (car primary)) gf (car primary) call-args (cdr primary))
                   (dolist (am rev-after)
                     (funcall (%m-function am) gf am call-args nil)))))))
         (chain (if core-m
                    (append around (list core-m))
                    (append around primary)))
         (head-m (car chain))
         (tail-ms (cdr chain)))
    (lambda (&rest call-args)
      (%invoke-method-obj gf head-m call-args tail-ms))))

(defun %resolve-effective-runner (gf args)
  (setq *%clos-has-cached-pic* t)
  (let* ((req (%gf-req-count gf))
         (opt (%gf-opt-count gf))
         (rest-or-key (or (%gf-rest-p gf) (%gf-key-p gf)))
         (fixed1-p (and (= req 1) (= opt 0) (not rest-or-key)))
         (fixed2-p (and (= req 2) (= opt 0) (not rest-or-key)))
         (applicable (%compute-applicable-methods-impl gf args)))
    (if (null applicable)
        (cond
          (fixed1-p (lambda (a0) (cl:no-applicable-method gf a0)))
          (fixed2-p (lambda (a0 a1) (cl:no-applicable-method gf a0 a1)))
          (t (lambda (&rest call-args)
               (apply #'cl:no-applicable-method gf call-args))))
        (if (and (equal (%gf-mc gf) '(standard))
                 (not (%gf-key-p gf))
                 (eq (cl:fdefinition 'compute-effective-method) *%orig-cem-fn*)
                 (let ((ok t))
                   (dolist (m applicable ok)
                     (when (or (%m-keywords m) (%m-allow-other-p m))
                       (setq ok nil)
                       (return nil)))))
            (let ((around nil)
                  (before nil)
                  (primary nil)
                  (after nil)
                  (bad-qual nil))
              (dolist (m applicable)
                (let ((qs (%m-qualifiers m)))
                  (cond
                    ((null qs) (push m primary))
                    ((equal qs '(:around)) (push m around))
                    ((equal qs '(:before)) (push m before))
                    ((equal qs '(:after)) (push m after))
                    (t (setq bad-qual m)))))
              (if bad-qual
                  (let ((em-form (compute-effective-method gf (%gf-mc gf) applicable)))
                    (if (null em-form)
                        (cond
                          (fixed1-p (lambda (a0) (cl:no-applicable-method gf a0)))
                          (fixed2-p (lambda (a0 a1) (cl:no-applicable-method gf a0 a1)))
                          (t (lambda (&rest call-args) (apply #'cl:no-applicable-method gf call-args))))
                        (lambda (&rest call-args)
                          (%validate-gf-call-keywords gf applicable call-args)
                          (%eval-em-form em-form nil gf call-args))))
                  (progn
                    (setq around (nreverse around))
                    (setq before (nreverse before))
                    (setq primary (nreverse primary))
                    (setq after (nreverse after))
                    (if (null primary)
                        (cond
                          (fixed1-p (lambda (a0) (cl:no-applicable-method gf a0)))
                          (fixed2-p (lambda (a0 a1) (cl:no-applicable-method gf a0 a1)))
                          (t (lambda (&rest call-args)
                               (apply #'cl:no-applicable-method gf call-args))))
                        (cond
                          (fixed1-p
                           ;; Fast direct :reader slot access if unmodified standard class + single primary method
                           (let ((acc-info (and (null around) (null before) (null after) (null (cdr primary))
                                                (null *%slot-value-using-class-hook*)
                                                *%method-accessor-table*
                                                (gethash (car primary) *%method-accessor-table*))))
                             (if (and acc-info (eq (cdr acc-info) ':reader))
                                 (let* ((sname (car acc-info))
                                        (obj0 (car args))
                                        (cls (and (%rt-instance-p obj0) (cl:class-of obj0)))
                                        (mc (and cls (cl:class-of cls)))
                                        (esd (and cls
                                                  (or (eq mc *%standard-class*)
                                                      (eq mc *%funcallable-standard-class*))
                                                  (%find-esd cls sname))))
                                   (if (and esd (eq (%sd-alloc esd) ':instance) (integerp (%sd-location esd)))
                                       (let ((loc (%sd-location esd)))
                                         (lambda (obj)
                                           (let ((v (%rt-slot-ref-or obj loc *%unbound-sentinel*)))
                                             (if (eq v *%unbound-sentinel*)
                                                 (values (cl:slot-unbound cls obj sname))
                                                 v))))
                                       (%compile-std-chain-1 gf around before primary after)))
                                 (%compile-std-chain-1 gf around before primary after))))
                          (fixed2-p
                           (let ((acc-info (and (null around) (null before) (null after) (null (cdr primary))
                                                (null *%setf-slot-value-using-class-hook*)
                                                *%method-accessor-table*
                                                (gethash (car primary) *%method-accessor-table*))))
                             (if (and acc-info (eq (cdr acc-info) ':writer))
                                 (let* ((sname (car acc-info))
                                        (obj0 (cadr args))
                                        (cls (and (%rt-instance-p obj0) (cl:class-of obj0)))
                                        (mc (and cls (cl:class-of cls)))
                                        (esd (and cls
                                                  (or (eq mc *%standard-class*)
                                                      (eq mc *%funcallable-standard-class*))
                                                  (%find-esd cls sname))))
                                   (if (and esd (eq (%sd-alloc esd) ':instance) (integerp (%sd-location esd)))
                                       (let ((loc (%sd-location esd)))
                                         (lambda (new-val obj)
                                           (%rt-slot-set-at obj loc new-val)))
                                       (%compile-std-chain-2 gf around before primary after)))
                                 (%compile-std-chain-2 gf around before primary after))))
                          (t
                           (%compile-std-chain-N gf around before primary after)))))))
            (let ((em-form (compute-effective-method gf (%gf-mc gf) applicable)))
              (if (null em-form)
                  (cond
                    (fixed1-p (lambda (a0) (cl:no-applicable-method gf a0)))
                    (fixed2-p (lambda (a0 a1) (cl:no-applicable-method gf a0 a1)))
                    (t (lambda (&rest call-args)
                         (apply #'cl:no-applicable-method gf call-args))))
                  (cond
                    (fixed1-p
                     (lambda (a0)
                       (%eval-em-form em-form nil gf (list a0))))
                    (fixed2-p
                     (lambda (a0 a1)
                       (%eval-em-form em-form nil gf (list a0 a1))))
                    (t
                     (lambda (&rest call-args)
                       (%validate-gf-call-keywords gf applicable call-args)
                       (%eval-em-form em-form nil gf call-args))))))))))

(defun %gf-has-eql-specializers-p (gf)
  (let ((found nil))
    (dolist (m (%gf-methods gf))
      (dolist (sp (%m-specializers m))
        (when (%eql-specializer-p sp)
          (setq found t)
          (return)))
      (when found (return)))
    found))

(defun %dispatch-gf (gf args)
  (let ((req (%gf-req-count gf))
        (opt (%gf-opt-count gf))
        (rest-or-key (or (%gf-rest-p gf) (%gf-key-p gf))))
    (when (< (length args) req)
      (error 'program-error))
    (when (and (not rest-or-key) (> (length args) (+ req opt)))
      (error 'program-error))
    (if (or (= req 0) (%gf-has-eql-p gf))
        (apply (%resolve-effective-runner gf args) args)
        (let ((pic (%gf-pic4 gf)))
          (if (and pic (or (not *%clos-native-ok*) (<= (length args) 8)))
              (%rt-pic4-dispatch pic args)
              (apply (%resolve-effective-runner gf args) args))))))

(defun %dispatch-gf-by-name (name args)
  (let ((gf (gethash name *%gf-table*)))
    (unless gf
      (%err "Undefined generic function" name))
    (%dispatch-gf gf args)))

(defun compute-discriminating-function (gf)
  (let ((req (%gf-req-count gf))
        (opt (%gf-opt-count gf))
        (rest-or-key (or (%gf-rest-p gf) (%gf-key-p gf)))
        (pic (%gf-pic4 gf))
        (native-ok *%clos-native-ok*))
    (cond
      ((and (= req 1) (= opt 0) (not rest-or-key))
       (lambda (a0)
         (if (and pic (not (%gf-has-eql-p gf)))
             (if native-ok
                 (cl::%clos-pic4-dispatch pic a0)
                 (%rt-pic4-dispatch pic (list a0)))
             (%dispatch-gf gf (list a0)))))
      ((and (= req 2) (= opt 0) (not rest-or-key))
       (lambda (a0 a1)
         (if (and pic (not (%gf-has-eql-p gf)))
             (if native-ok
                 (cl::%clos-pic4-dispatch pic a0 a1)
                 (%rt-pic4-dispatch pic (list a0 a1)))
             (%dispatch-gf gf (list a0 a1)))))
      (t
       (lambda (&rest args)
         (%dispatch-gf gf args))))))

;;; ---- ADD-METHOD / REMOVE-METHOD / FIND-METHOD / ENSURE-GENERIC-FUNCTION ----

(defun %any-eql-specializer-p (specs)
  (let ((found nil))
    (dolist (sp specs found)
      (when (%eql-specializer-p sp)
        (setq found t)
        (return t)))))

(defun %add-method-core (gf method check-cong-p)
  (let ((gf (%resolve-gf gf)))
    (unless gf (%err "add-method: expected generic-function" gf))
    (unless (%method-p method) (%err "add-method: expected method" method))
    (when (and (%m-gf method) (not (eq (%m-gf method) gf)))
      (%err "add-method: method already belongs to another generic function" method))
    (unless (= (length (%m-specializers method)) (%gf-req-count gf))
      (%err "add-method: method specializer count mismatch" (%gf-name gf)))
    (when (and check-cong-p (%m-lambda-list method))
      (%check-lambda-list-congruence gf (%parse-specialized-lambda-list (%m-lambda-list method))))
    (let ((quals (%m-qualifiers method))
          (specs (%m-specializers method))
          (replaced nil)
          (filtered nil))
      (dolist (existing (%gf-methods gf))
        (if (and (equal (%m-qualifiers existing) quals)
                 (equal (%m-specializers existing) specs))
            (setq replaced t)
            (push existing filtered)))
      (%set-gf-methods gf (cons method (nreverse filtered)))
      (%set-m-gf method gf)
      (if replaced
          (%set-gf-has-eql-p gf (%gf-has-eql-specializers-p gf))
          (when (and (not (%gf-has-eql-p gf)) (%any-eql-specializer-p specs))
            (%set-gf-has-eql-p gf t))))
    (when (%gf-pic4 gf)
      (%rt-invalidate-pic4 (%gf-pic4 gf)))
    gf))

(defun %add-method-impl (gf method) (%add-method-core gf method t))
(defun %add-method-unchecked (gf method) (%add-method-core gf method nil))

(defun cl:add-method (gf method)
  (%clos-ensure-init)
  (%add-method-impl gf method))
(defvar *%orig-add-method-fn* #'cl:add-method)

(defun %remove-method-impl (gf method)
  (let ((gf (%resolve-gf gf)))
    (unless gf (%err "remove-method: expected generic-function" gf))
    (unless (%method-p method) (%err "remove-method: expected method" method))
    (%set-gf-methods gf (remove method (%gf-methods gf) :test #'eq))
    (%set-gf-defgeneric-methods gf (remove method (%gf-defgeneric-methods gf) :test #'eq))
    (when (eq (%m-gf method) gf)
      (%set-m-gf method nil))
    (%set-gf-has-eql-p gf (%gf-has-eql-specializers-p gf))
    (when (%gf-pic4 gf)
      (%rt-invalidate-pic4 (%gf-pic4 gf)))
    gf))

(defun cl:remove-method (gf method)
  (%clos-ensure-init)
  (%remove-method-impl gf method))

(defun %find-method-impl (gf qualifiers specializers &optional (errorp t))
  (let ((gf (%resolve-gf gf)))
    (unless gf (%err "find-method: expected generic-function" gf))
    (unless (= (length specializers) (%gf-req-count gf))
      (%err "find-method: wrong number of specializers" (%gf-name gf)))
    (let ((resolved-specs
           (mapcar (lambda (s)
                     (cond
                       ((symbolp s) (cl:find-class s))
                       ((and (consp s) (eq (car s) 'eql)
                             (consp (cdr s)) (null (cddr s)))
                        (intern-eql-specializer (cadr s)))
                       (t s)))
                   specializers))
          (found nil))
      (dolist (m (%gf-methods gf))
        (when (and (equal (%m-qualifiers m) qualifiers)
                   (equal (%m-specializers m) resolved-specs))
          (setq found m)
          (return)))
      (if found
          found
          (if errorp
              (%err "No method matching qualifiers and specializers" (%gf-name gf))
              nil)))))

(defun cl:find-method (gf qualifiers specializers &optional (errorp t))
  (%clos-ensure-init)
  (%find-method-impl gf qualifiers specializers errorp))

(defun %install-gf-fdef (name gf)
  (cl::%clear-fmakunbound name)
  (let ((already-wrapped
         (and (cl:fboundp name)
              (let ((cur (cl:fdefinition name)))
                (and (not (eq cur gf))
                     (eq (%resolve-gf cur) gf))))))
    (unless already-wrapped
      (if *%clos-native-ok*
          (progn
            (cl::%set-fdef-entry name gf)
            (cl::$set-fdefinition name gf))
          (let ((w (lambda (&rest args) (%dispatch-gf gf args))))
            (%register-gf-fn w name)
            (cl::%set-fdef-entry name w)
            (cl::$set-fdefinition name w))))))

(defun ensure-generic-function-using-class (gf function-name
                                            &key (lambda-list nil ll-p)
                                                 (argument-precedence-order nil apo-p)
                                                 (method-combination '(standard) mc-p)
                                                 (generic-function-class *%standard-generic-function-class*)
                                                 (method-class *%standard-method-class*)
                                                 (declarations nil decls-p)
                                                 (declare nil decl-p)
                                                 (documentation nil doc-p)
                                                 (environment nil))
  (declare (ignore environment))
  (when (and decl-p (not decls-p))
    (setq declarations declare decls-p t))
  (let* ((gf-cls (if (symbolp generic-function-class)
                     (cl:find-class generic-function-class)
                     generic-function-class))
         (m-cls (if (symbolp method-class)
                    (cl:find-class method-class)
                    method-class))
         (target
          (if gf
              gf
              (let* ((w (%cls-wrapper gf-cls))
                     (n-slots (if (eq gf-cls *%standard-generic-function-class*)
                                  17
                                  (length (%rt-wrapper-slot-names w))))
                     (inst (%rt-make-instance w n-slots nil)))
                (%set-gf-name inst function-name)
                (%set-gf-methods inst nil)
                (%set-gf-defgeneric-methods inst nil)
                (%set-gf-mc inst '(standard))
                (%set-gf-method-class inst m-cls)
                (push inst *%all-gfs*)
                inst))))
    (%set-gf-method-class target m-cls)
    (when ll-p
      (let* ((parsed (%parse-gf-lambda-list lambda-list))
             (req-vars (getf parsed ':req-vars))
             (req-n (length req-vars))
             (opt-n (getf parsed ':opt-count))
             (rest-p (getf parsed ':rest-p))
             (key-p (getf parsed ':key-p))
             (key-names (getf parsed ':key-names))
             (aok-p (getf parsed ':allow-other-keys-p))
             (apo-idx (%compute-apo-indices req-vars (when apo-p argument-precedence-order))))
        ;; If existing methods are incompatible with new lambda list, signal error
        (dolist (m (%gf-methods target))
          (unless (= (length (%m-specializers m)) req-n)
            (%err "New lambda list incompatible with existing methods on generic function" function-name)))
        (%set-gf-lambda-list target lambda-list)
        (%set-gf-req-count target req-n)
        (%set-gf-opt-count target opt-n)
        (%set-gf-rest-p target rest-p)
        (%set-gf-key-p target key-p)
        (%set-gf-key-names target key-names)
        (%set-gf-allow-other-p target aok-p)
        (%set-gf-apo target apo-idx)
        (%set-gf-pic4 target
                      (if (> req-n 0)
                          (%rt-make-pic4 req-n (lambda (a) (%resolve-effective-runner target a)))
                          nil))))
    (when (and apo-p (not ll-p))
      (let* ((ll (%gf-lambda-list target))
             (parsed (%parse-gf-lambda-list ll))
             (apo-idx (%compute-apo-indices (getf parsed ':req-vars) argument-precedence-order)))
        (%set-gf-apo target apo-idx)))
    (when mc-p
      (let ((mc-spec (if (consp method-combination) method-combination (list method-combination))))
        (unless (gethash (car mc-spec) *%method-combinations*)
          (cl:method-combination-error "Unknown method combination"))
        (%set-gf-mc target mc-spec)))
    (when decls-p (%set-gf-decls target declarations))
    (when doc-p (%set-gf-doc target documentation))
    (%rt-set-funcallable-fn target (compute-discriminating-function target))
    (when (%gf-pic4 target)
      (%rt-invalidate-pic4 (%gf-pic4 target)))
    (when function-name
      (setf (gethash function-name *%gf-table*) target)
      (%install-gf-fdef function-name target))
    target))

(defvar *%clos-macro-p-hook* nil)

(defun %symbol-is-macro-p (sym)
  (and (symbolp sym)
       (or (and *%clos-macro-p-hook* (funcall *%clos-macro-p-hook* sym))
           (and (cl:fboundp 'cl::%symbol-macro-p)
                (funcall (cl:fdefinition 'cl::%symbol-macro-p) sym)))))

(defun cl:ensure-generic-function (function-name &rest args)
  (%clos-ensure-init)
  (unless (%valid-fn-name-p function-name)
    (%prog-err "ensure-generic-function: invalid function name" function-name))
  (let* ((bound (cl:fboundp function-name))
         (existing (when bound (gethash function-name *%gf-table*))))
    (when (and bound
               (symbolp function-name)
               (or (cl:special-operator-p function-name)
                   (%symbol-is-macro-p function-name)))
      (%prog-err "Function name names a macro or special operator" function-name))
    (when (and bound
               (or (null existing)
                   (let ((cur-fn (cl:fdefinition function-name)))
                     (and (not (eq cur-fn existing))
                          (not (eq (%resolve-gf cur-fn) existing))))))
      (%prog-err "Function name already names a non-generic function" function-name))
    (apply #'ensure-generic-function-using-class existing function-name args)))

;;; ---- DEFGENERIC & DEFMETHOD Macros ----

(defun %build-standard-method (gf-name quals ord-ll specs keywords aok-p doc runner-fn)
  (let* ((gf (gethash gf-name *%gf-table*))
         (m-cls (if gf (%gf-method-class gf) *%standard-method-class*))
         (w (%cls-wrapper m-cls))
         (n-slots (if (eq m-cls *%standard-method-class*)
                      8
                      (length (%rt-wrapper-slot-names w))))
         (m (%rt-make-instance w n-slots nil)))
    (%set-m-gf m nil)
    (%set-m-qualifiers m quals)
    (%set-m-lambda-list m ord-ll)
    (%set-m-specializers m specs)
    (%set-m-function m runner-fn)
    (%set-m-keywords m keywords)
    (%set-m-allow-other-p m aok-p)
    (%set-m-doc m doc)
    m))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun %forms-mention-cnm-p (form)
    (cond
      ((eq form 'cl:call-next-method) t)
      ((eq form 'cl:next-method-p) t)
      ((consp form)
       (or (%forms-mention-cnm-p (car form))
           (%forms-mention-cnm-p (cdr form))))
      (t nil)))

  (defun %forms-safe-0arg-cnm-p (form)
    (cond
      ((eq form 'cl:call-next-method) nil)
      ((eq form 'cl:next-method-p) nil)
      ((consp form)
       (cond
         ((eq (car form) 'quote) t)
         ((and (eq (car form) 'function) (consp (cdr form))
               (or (eq (cadr form) 'cl:call-next-method) (eq (cadr form) 'cl:next-method-p)))
          nil)
         ((eq (car form) 'cl:call-next-method)
          (null (cdr form)))
         ((eq (car form) 'cl:next-method-p) nil)
         (t (and (%forms-safe-0arg-cnm-p (car form))
                 (%forms-safe-0arg-cnm-p (cdr form))))))
      (t t)))

  (defun %bind-req-vars-from-list (req-vars args-var body-forms)
    (cond
      ((null req-vars) body-forms)
      ((null (cdr req-vars))
       `((let ((,(car req-vars) (car ,args-var)))
           ,@body-forms)))
      ((null (cddr req-vars))
       `((let ((,(car req-vars) (car ,args-var))
               (,(cadr req-vars) (cadr ,args-var)))
           ,@body-forms)))
      (t
       (let ((cur (gensym "ARG-CUR"))
             (binds nil))
         (dolist (rv req-vars)
           (push `(,rv (prog1 (car ,cur) (setq ,cur (cdr ,cur)))) binds))
         `((let ((,cur ,args-var))
             (let* ,(nreverse binds)
               ,@body-forms)))))))

  (defun %expand-method-lambda (sll body &optional block-name)
    (let* ((parsed (%parse-specialized-lambda-list sll))
           (split (%split-method-body body))
           (doc (car split))
           (decls (cadr split))
           (forms (caddr split))
           (wrapped-forms (if block-name `((block ,block-name ,@forms)) forms))
           (gf-var (gensym "M-GF"))
           (m-var (gensym "M-SELF"))
           (args-var (gensym "M-ARGS"))
           (nm-var (gensym "M-NEXT"))
           (req-vars (getf parsed ':req-vars))
           (fixed-req-p (and (= (getf parsed ':opt-count) 0)
                             (not (getf parsed ':rest-p))
                             (not (getf parsed ':key-p))
                             (equal (getf parsed ':ordinary-ll) req-vars)))
           (uses-cnm (%forms-mention-cnm-p forms))
           (spec-exprs
            (mapcar (lambda (sp)
                      (cond
                        ((and (consp sp) (eq (car sp) 'eql)
                              (consp (cdr sp)) (null (cddr sp)))
                         `(intern-eql-specializer ,(cadr sp)))
                        ((symbolp sp)
                         `(cl:find-class ',sp))
                        (t (%err "defmethod: invalid specializer" sp))))
                    (getf parsed ':req-specs)))
           (invoke-body
            (if fixed-req-p
                (%bind-req-vars-from-list req-vars args-var (append decls wrapped-forms))
                `((apply (lambda ,(getf parsed ':inner-ll)
                           ,@decls
                           ,@wrapped-forms)
                         ,args-var))))
           (runner-expr
            (if uses-cnm
                `(lambda (,gf-var ,m-var ,args-var ,nm-var)
                   (flet ((cl:next-method-p () (not (null ,nm-var)))
                          (cl:call-next-method (&rest %cnm-args)
                            (%invoke-next-method ,gf-var ,m-var ,args-var %cnm-args ,nm-var)))
                     ,@invoke-body))
                `(lambda (,gf-var ,m-var ,args-var ,nm-var)
                   (declare (ignore ,gf-var ,m-var ,nm-var))
                   ,@invoke-body))))
      (list parsed doc spec-exprs runner-expr)))

  (defun %expand-method-lambda-fast (sll body m-cell-var &optional block-name)
    (let* ((base (%expand-method-lambda sll body block-name))
           (parsed (car base))
           (split (%split-method-body body))
           (decls (cadr split))
           (forms (caddr split))
           (wrapped-forms (if block-name `((block ,block-name ,@forms)) forms))
           (req-vars (getf parsed ':req-vars))
           (req-n (length req-vars))
           (fixed-req-p (and (= (getf parsed ':opt-count) 0)
                             (not (getf parsed ':rest-p))
                             (not (getf parsed ':key-p))
                             (equal (getf parsed ':ordinary-ll) req-vars)))
           (uses-cnm (%forms-mention-cnm-p forms))
           (safe-0arg (or (not uses-cnm) (%forms-safe-0arg-cnm-p forms)))
           (fast-spec
            (cond
              ((not (and fixed-req-p safe-0arg (or (= req-n 1) (= req-n 2))))
               nil)
              ((and (= req-n 1) (not uses-cnm))
               (list 1 nil `(lambda (,(car req-vars)) ,@decls ,@wrapped-forms)))
              ((and (= req-n 1) uses-cnm)
               (let ((oa (gensym "OA")) (nm (gensym "FNM")) (a0 (car req-vars)))
                 (list 1 t
                       `(lambda (,a0 ,nm)
                          (let ((,oa ,a0))
                            (flet ((cl:call-next-method ()
                                     (if ,nm
                                         (funcall ,nm ,oa)
                                         (cl:no-next-method (%m-gf (car ,m-cell-var)) (car ,m-cell-var) ,oa))))
                              ,@decls
                              ,@wrapped-forms))))))
              ((and (= req-n 2) (not uses-cnm))
               (list 2 nil `(lambda (,(car req-vars) ,(cadr req-vars)) ,@decls ,@wrapped-forms)))
              (t
               (let ((oa (gensym "OA")) (ob (gensym "OB")) (nm (gensym "FNM"))
                     (a0 (car req-vars)) (a1 (cadr req-vars)))
                 (list 2 t
                       `(lambda (,a0 ,a1 ,nm)
                          (let ((,oa ,a0) (,ob ,a1))
                            (flet ((cl:call-next-method ()
                                     (if ,nm
                                         (funcall ,nm ,oa ,ob)
                                         (cl:no-next-method (%m-gf (car ,m-cell-var)) (car ,m-cell-var) ,oa ,ob))))
                              ,@decls
                              ,@wrapped-forms)))))))))
      (append base (list fast-spec))))

  (defun %make-gf-static-defun (name)
    (let ((args-sym (gensym "GF-ARGS")))
      (if (symbolp name)
          `(progn
             (declaim (notinline ,name))
             (defun ,name (&rest ,args-sym)
               (%dispatch-gf-by-name ',name ,args-sym))
             (%register-gf-fn (function ,name) ',name))
          `(progn
             (defun ,name (&rest ,args-sym)
               (%dispatch-gf-by-name ',name ,args-sym))
             (%register-gf-fn (function ,name) ',name))))))

(defmacro cl:defgeneric (function-name lambda-list &rest options)
  (unless (%valid-fn-name-p function-name)
    (%prog-err "defgeneric: invalid function name" function-name))
  (%parse-gf-lambda-list lambda-list)
  (let ((apo nil) (has-apo nil)
        (mc nil) (has-mc nil)
        (gf-cls nil) (has-gf-cls nil)
        (m-cls nil) (has-m-cls nil)
        (doc nil) (has-doc nil)
        (decls nil) (has-decls nil)
        (method-clauses nil))
    (dolist (opt options)
      (unless (consp opt) (%prog-err "defgeneric: invalid option" opt))
      (case (car opt)
        (:argument-precedence-order
         (when has-apo (%prog-err "defgeneric: duplicate :argument-precedence-order"))
         (setq has-apo t)
         (setq apo (cdr opt)))
        (:method-combination
         (when has-mc (%prog-err "defgeneric: duplicate :method-combination"))
         (setq has-mc t)
         (setq mc (cdr opt)))
        (:generic-function-class
         (when has-gf-cls (%prog-err "defgeneric: duplicate :generic-function-class"))
         (setq has-gf-cls t)
         (setq gf-cls (cadr opt)))
        (:method-class
         (when has-m-cls (%prog-err "defgeneric: duplicate :method-class"))
         (setq has-m-cls t)
         (setq m-cls (cadr opt)))
        (:documentation
         (when has-doc (%prog-err "defgeneric: duplicate :documentation"))
         (setq has-doc t)
         (setq doc (cadr opt)))
        (declare
         (setq has-decls t)
         (setq decls (append decls (cdr opt))))
        (:declare
         (setq has-decls t)
         (setq decls (append decls (cdr opt))))
        (:method
         (push (cdr opt) method-clauses))
        (otherwise
         (%prog-err "defgeneric: unknown option" (car opt)))))
    (setq method-clauses (nreverse method-clauses))
    (let* ((gf-var (gensym "DG-GF"))
           (blk-name (if (consp function-name) (cadr function-name) function-name))
           (method-forms
           (mapcar (lambda (mc-clause)
                     (let ((quals nil)
                           (cur mc-clause))
                       (tagbody
                        lp
                          (when (and (consp cur) (not (listp (car cur))))
                            (push (car cur) quals)
                            (setq cur (cdr cur))
                            (go lp)))
                       (unless (consp cur) (%prog-err "defgeneric :method missing lambda list" mc-clause))
                       (let* ((sll (car cur))
                              (mbody (cdr cur))
                              (mcell-var (gensym "DG-MC"))
                              (exp (%expand-method-lambda-fast sll mbody mcell-var blk-name))
                              (parsed (car exp))
                              (mdoc (cadr exp))
                              (spec-exprs (caddr exp))
                              (runner-expr (cadddr exp))
                              (fast-spec (nth 4 exp))
                              (mvar (gensym "DG-M")))
                         `(let* ((,mcell-var (cons nil nil))
                                 (,mvar (%build-standard-method
                                         ',function-name ',(nreverse quals)
                                         ',(getf parsed ':ordinary-ll)
                                         (list ,@spec-exprs)
                                         ',(getf parsed ':key-names)
                                         ',(getf parsed ':allow-other-keys-p)
                                         ',mdoc
                                         ,runner-expr)))
                            (rplaca ,mcell-var ,mvar)
                            ,@(when fast-spec
                                `((%register-method-fast ,mvar ,(car fast-spec) ,(cadr fast-spec) ,(caddr fast-spec))))
                            (%check-ll-congruence-fast
          ,gf-var
          ,(length (getf parsed ':req-vars))
          ,(getf parsed ':opt-count)
          ',(getf parsed ':rest-p)
          ',(getf parsed ':key-p)
          ',(getf parsed ':key-names)
          ',(getf parsed ':allow-other-keys-p))
                            (cl:add-method ,gf-var ,mvar)
                            (%set-gf-defgeneric-methods ,gf-var
                                                        (cons ,mvar (%gf-defgeneric-methods ,gf-var)))))))
                   method-clauses)))
      `(let ((,gf-var (progn
                        ;; Remove previous :method-clause methods BEFORE lambda-list update
                        (let ((prev-gf (and (cl:fboundp ',function-name)
                                            (gethash ',function-name *%gf-table*))))
                          (when prev-gf
                            (dolist (old-m (%gf-defgeneric-methods prev-gf))
                              (cl:remove-method prev-gf old-m))
                            (%set-gf-defgeneric-methods prev-gf nil)))
                        (cl:ensure-generic-function
                         ',function-name
                         :lambda-list ',lambda-list
                         ,@(when has-apo `(:argument-precedence-order ',apo))
                         ,@(when has-mc `(:method-combination ',mc))
                         ,@(when has-gf-cls `(:generic-function-class ',gf-cls))
                         ,@(when has-m-cls `(:method-class ',m-cls))
                         ,@(when has-decls `(:declarations ',decls))
                         ,@(when has-doc `(:documentation ,doc))))))
         ,@method-forms
         ,gf-var))))

(defmacro cl:defmethod (function-name &rest args)
  (unless (%valid-fn-name-p function-name)
    (%prog-err "defmethod: invalid function name" function-name))
  (let ((quals nil)
        (cur args))
    (tagbody
     lp
       (when (and (consp cur) (not (listp (car cur))))
         (push (car cur) quals)
         (setq cur (cdr cur))
         (go lp)))
    (unless (consp cur)
      (%prog-err "defmethod: missing specialized lambda list" args))
    (setq quals (nreverse quals))
    (let* ((sll (car cur))
           (body (cdr cur))
           (blk-name (if (consp function-name) (cadr function-name) function-name))
           (mcell-var (gensym "DM-MC"))
           (exp (%expand-method-lambda-fast sll body mcell-var blk-name))
           (parsed (car exp))
           (doc (cadr exp))
           (spec-exprs (caddr exp))
           (runner-expr (cadddr exp))
           (fast-spec (nth 4 exp))
           (gf-var (gensym "DM-GF"))
           (m-var (gensym "DM-M")))
      `(let ((,gf-var (let ((ex (and (cl:fboundp ',function-name)
                                     (gethash ',function-name *%gf-table*))))
                        (if (and ex
                                 (not (and (symbolp ',function-name)
                                           (or (cl:special-operator-p ',function-name)
                                               (%symbol-is-macro-p ',function-name))))
                                 (let ((cur-fn (cl:fdefinition ',function-name)))
                                   (or (eq cur-fn ex)
                                       (eq (%resolve-gf cur-fn) ex))))
                            ex
                            (cl:ensure-generic-function
                             ',function-name
                             :lambda-list ',(getf parsed ':gf-ll))))))
         (%check-ll-congruence-fast
          ,gf-var
          ,(length (getf parsed ':req-vars))
          ,(getf parsed ':opt-count)
          ',(getf parsed ':rest-p)
          ',(getf parsed ':key-p)
          ',(getf parsed ':key-names)
          ',(getf parsed ':allow-other-keys-p))
         (let* ((,mcell-var (cons nil nil))
                (,m-var (%build-standard-method
                         ',function-name ',quals
                         ',(getf parsed ':ordinary-ll)
                         (list ,@spec-exprs)
                         ',(getf parsed ':key-names)
                         ',(getf parsed ':allow-other-keys-p)
                         ',doc
                         ,runner-expr)))
           (rplaca ,mcell-var ,m-var)
           ,@(when fast-spec
               `((%register-method-fast ,m-var ,(car fast-spec) ,(cadr fast-spec) ,(caddr fast-spec))))
           (if (eq (cl:fdefinition 'cl:add-method) *%orig-add-method-fn*)
               (%add-method-unchecked ,gf-var ,m-var)
               (cl:add-method ,gf-var ,m-var))
           ,m-var)))))

(defun cl:call-next-method (&rest args)
  (declare (ignore args))
  (%err "call-next-method called outside of a method"))

(defun cl:next-method-p ()
  (%err "next-method-p called outside of a method"))

;;; ---- Standard Protocol Generic Functions & Dynamic Class Changes ----

(defun %bootstrap-def-protocol-gf (name ll doc)
  (ensure-generic-function-using-class (gethash name *%gf-table*) name :lambda-list ll :documentation doc))

(defun %bootstrap-add-protocol-method (gf-name quals ord-ll spec-classes keywords aok-p runner-fn)
  (let ((gf (gethash gf-name *%gf-table*))
        (m (%build-standard-method gf-name quals ord-ll spec-classes keywords aok-p nil runner-fn)))
    (%add-method-unchecked gf m)
    m))

(defun %gf-slot-initargs-from-methods (gf first-arg-cls)
  ;; Collect keyword names & allow-other-keys-p across applicable methods for MAKE-INSTANCE validation.
  (let ((keys nil)
        (aok nil))
    (dolist (m (%gf-methods gf))
      (let ((sp0 (car (%m-specializers m))))
        (when (and (class-p sp0) (subclassp first-arg-cls sp0))
          (when (%m-allow-other-p m) (setq aok t))
          (dolist (kw (%m-keywords m))
            (unless (%memq kw keys) (push kw keys))))))
    (cons aok keys)))

(defun %m18-check-valid-initargs (class initargs)
  (let ((aok (%find-initarg-value ':allow-other-keys initargs)))
    (when (and aok (cdr aok))
      (return-from %m18-check-valid-initargs t)))
  (when (subclassp class *%metaobject-class*)
    (return-from %m18-check-valid-initargs t))
  (let ((valid-keys (list ':allow-other-keys))
        (allow-any nil))
    (dolist (esd (class-slots class))
      (dolist (ia (%sd-initargs esd))
        (push ia valid-keys)))
    ;; Include keywords accepted by methods on ALLOCATE-INSTANCE / INITIALIZE-INSTANCE / SHARED-INITIALIZE
    (dolist (pair (list (cons (gethash 'cl:allocate-instance *%gf-table*) (cl:class-of class))
                        (cons (gethash 'cl:initialize-instance *%gf-table*) class)
                        (cons (gethash 'cl:shared-initialize *%gf-table*) class)))
      (when (car pair)
        (let ((res (%gf-slot-initargs-from-methods (car pair) (cdr pair))))
          (when (car res) (setq allow-any t))
          (dolist (kw (cdr res)) (push kw valid-keys)))))
    (unless allow-any
      (let ((cur initargs))
        (tagbody
         lp
           (when (consp cur)
             (let ((k (car cur)))
               (unless (%memq k valid-keys)
                 (%prog-err "Invalid initialization argument" k)))
             (setq cur (cddr cur))
             (go lp)))))))

(defun %m18-install-accessor-methods (class dsds)
  (dolist (dsd dsds)
    (let ((sname (%sd-name dsd)))
      (dolist (r (%sd-readers dsd))
        (let* ((gf (or (gethash r *%gf-table*)
                       (cl:ensure-generic-function r :lambda-list '(object))))
               (m (%build-standard-method
                   r nil '(object) (list class) nil nil nil
                   (lambda (%g %m %a %nm)
                     (declare (ignore %g %m %nm))
                     (cl:slot-value (car %a) sname)))))
          (%register-method-accessor m sname ':reader)
          (cl:add-method gf m)))
      (dolist (w (%sd-writers dsd))
        (let* ((gf (or (gethash w *%gf-table*)
                       (cl:ensure-generic-function w :lambda-list '(new-value object))))
               (m (%build-standard-method
                   w nil '(new-value object) (list *%t-class* class) nil nil nil
                   (lambda (%g %m %a %nm)
                     (declare (ignore %g %m %nm))
                     (funcall #'(setf cl:slot-value) (car %a) (cadr %a) sname)))))
          (%register-method-accessor m sname ':writer)
          (cl:add-method gf m))))))

(defun %install-protocol-generic-functions ()
  ;; 1. NO-APPLICABLE-METHOD & NO-NEXT-METHOD
  (%bootstrap-def-protocol-gf 'cl:no-applicable-method '(generic-function &rest function-arguments)
                              "Called when no method is applicable")
  (%bootstrap-add-protocol-method
   'cl:no-applicable-method nil '(generic-function &rest function-arguments) (list *%t-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (%err "No applicable method for generic function" (%gf-name (car %a)))))

  (%bootstrap-def-protocol-gf 'cl:no-next-method '(generic-function method &rest args)
                              "Called when call-next-method has no next method")
  (%bootstrap-add-protocol-method
   'cl:no-next-method nil '(generic-function method &rest args) (list *%t-class* *%t-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (%err "No next method for generic function" (%gf-name (car %a)))))

  ;; 2. ALLOCATE-INSTANCE / INITIALIZE-INSTANCE / SHARED-INITIALIZE / REINITIALIZE-INSTANCE
  (%bootstrap-def-protocol-gf 'cl:allocate-instance '(class &rest initargs)
                              "Allocate an uninitialized instance of CLASS")
  (%bootstrap-add-protocol-method
   'cl:allocate-instance nil '(class &rest initargs) (list *%standard-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (let ((class (car %a)))
       (unless (%cls-finalized-p class) (finalize-inheritance class))
       (let* ((w (%cls-wrapper class))
              (n (length (%rt-wrapper-slot-names w))))
         (%rt-make-instance w n nil)))))
  (%bootstrap-add-protocol-method
   'cl:allocate-instance nil '(class &rest initargs) (list *%funcallable-standard-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (let ((class (car %a)))
       (unless (%cls-finalized-p class) (finalize-inheritance class))
       (let* ((w (%cls-wrapper class))
              (n (length (%rt-wrapper-slot-names w)))
              (default-fn (lambda (&rest args)
                            (declare (ignore args))
                            (%err "Funcallable instance function has not been set" (%cls-name class)))))
         (%rt-make-instance w n default-fn)))))
  (%bootstrap-add-protocol-method
   'cl:allocate-instance nil '(class &rest initargs) (list *%condition-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (let ((class (car %a)))
       (unless (%cls-finalized-p class) (finalize-inheritance class))
       (let* ((w (%cls-wrapper class))
              (n (length (%rt-wrapper-slot-names w))))
         (%rt-make-instance w n nil)))))
  (%bootstrap-add-protocol-method
   'cl:allocate-instance nil '(class &rest initargs) (list *%built-in-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (%err "Cannot allocate-instance of built-in-class" (%cls-name (car %a)))))
  (%bootstrap-add-protocol-method
   'cl:allocate-instance nil '(class &rest initargs) (list *%structure-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (let* ((class (car %a))
            (cname (%cls-name class))
            (desc (cl::%ds-find-desc cname)))
       (unless desc
         (%err "Cannot allocate-instance of structure-class" cname))
       (cl::%make-struct-instance
        cname
        (make-array (cl::%ds-desc-total-slots desc) :initial-element nil)))))

  (%bootstrap-def-protocol-gf 'cl:shared-initialize '(instance slot-names &rest initargs)
                              "Initialize or reinitialize slots of INSTANCE")
  (%bootstrap-add-protocol-method
   'cl:shared-initialize nil '(instance slot-names &rest initargs) (list *%standard-object-class* *%t-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (let ((instance (car %a))
           (slot-names (cadr %a))
           (initargs (cddr %a)))
       (%validate-initargs-plist initargs)
       (let ((cls (cl:class-of instance)))
         (dolist (esd (class-slots cls))
           (let* ((sname (%sd-name esd))
                  (ias (%sd-initargs esd))
                  (matched nil)
                  (cur initargs))
             (tagbody
              lp
                (when (and (null matched) (consp cur))
                  (if (%memq (car cur) ias)
                      (setq matched (cons t (cadr cur)))
                      (progn (setq cur (cddr cur)) (go lp)))))
             (cond
               (matched
                (funcall #'(setf slot-value-using-class) (cdr matched) cls instance esd))
               ((and (or (eq slot-names t) (%memq sname slot-names))
                     (not (slot-boundp-using-class cls instance esd))
                     (%sd-initfn esd))
                (funcall #'(setf slot-value-using-class)
                         (funcall (%sd-initfn esd))
                         cls instance esd))))))
       instance)))

  (%bootstrap-def-protocol-gf 'cl:initialize-instance '(instance &rest initargs)
                              "Initialize newly allocated INSTANCE")
  (%bootstrap-add-protocol-method
   'cl:initialize-instance nil '(instance &rest initargs) (list *%standard-object-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (apply #'cl:shared-initialize (car %a) t (cdr %a))))

  (%bootstrap-def-protocol-gf 'cl:reinitialize-instance '(instance &rest initargs)
                              "Reinitialize existing INSTANCE")
  (%bootstrap-add-protocol-method
   'cl:reinitialize-instance nil '(instance &rest initargs) (list *%standard-object-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (let ((instance (car %a))
           (initargs (cdr %a)))
       (%validate-initargs-plist initargs)
       (let ((cls (cl:class-of instance)))
         (unless (subclassp cls *%metaobject-class*)
           ;; Check valid initargs against slots + reinitialize-instance/shared-initialize methods
           (let ((aok (%find-initarg-value ':allow-other-keys initargs)))
             (unless (and aok (cdr aok))
               (let ((valid (list ':allow-other-keys))
                     (allow-any nil))
                 (dolist (esd (class-slots cls))
                   (dolist (ia (%sd-initargs esd)) (push ia valid)))
                 (dolist (gf-p (list (gethash 'cl:reinitialize-instance *%gf-table*)
                                     (gethash 'cl:shared-initialize *%gf-table*)))
                   (when gf-p
                     (let ((res (%gf-slot-initargs-from-methods gf-p cls)))
                       (when (car res) (setq allow-any t))
                       (dolist (kw (cdr res)) (push kw valid)))))
                 (unless allow-any
                   (let ((cur initargs))
                     (tagbody
                      lp
                        (when (consp cur)
                          (unless (%memq (car cur) valid)
                            (%prog-err "Invalid initialization argument" (car cur)))
                          (setq cur (cddr cur))
                          (go lp))))))))))
       (apply #'cl:shared-initialize instance nil initargs))))

  ;; 3. SLOT-MISSING & SLOT-UNBOUND
  (%bootstrap-def-protocol-gf 'cl:slot-missing '(class object slot-name operation &optional new-value)
                              "Called when slot is missing")
  (%bootstrap-add-protocol-method
   'cl:slot-missing nil '(class object slot-name operation &optional new-value)
   (list *%t-class* *%t-class* *%t-class* *%t-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (let ((class (car %a))
           (object (cadr %a))
           (slot-name (caddr %a))
           (operation (cadddr %a)))
       (%err (concatenate 'string "When attempting to "
                          (symbol-name operation)
                          " the slot "
                          (prin1-to-string slot-name)
                          " of "
                          (prin1-to-string object)
                          ", the slot is missing from the class "
                          (prin1-to-string (%cls-name class)))))))

  (%bootstrap-def-protocol-gf 'cl:slot-unbound '(class instance slot-name)
                              "Called when reading an unbound slot")
  (%bootstrap-add-protocol-method
   'cl:slot-unbound nil '(class instance slot-name)
   (list *%t-class* *%t-class* *%t-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (let ((class (car %a))
           (instance (cadr %a))
           (slot-name (caddr %a)))
       (if (fboundp 'cl::make-condition)
           (error (funcall (fdefinition 'cl::make-condition)
                           'cl:unbound-slot
                           :instance instance
                           :name slot-name))
           (%err (concatenate 'string "The slot "
                              (prin1-to-string slot-name)
                              " is unbound in the object of class "
                              (prin1-to-string (%cls-name class))))))))

  ;; 4. UPDATE-INSTANCE-FOR-REDEFINED-CLASS / UPDATE-INSTANCE-FOR-DIFFERENT-CLASS / CHANGE-CLASS
  (%bootstrap-def-protocol-gf 'cl:update-instance-for-redefined-class
                              '(instance added-slots discarded-slots property-list &rest initargs)
                              "Update instance after class redefinition or make-instances-obsolete")
  (%bootstrap-add-protocol-method
   'cl:update-instance-for-redefined-class nil
   '(instance added-slots discarded-slots property-list &rest initargs)
   (list *%standard-object-class* *%t-class* *%t-class* *%t-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (let ((instance (car %a))
           (added (cadr %a))
           (initargs (cddddr %a)))
       (apply #'cl:shared-initialize instance added initargs))))

  (%bootstrap-def-protocol-gf 'cl:update-instance-for-different-class
                              '(previous current &rest initargs)
                              "Update instance after change-class")
  (%bootstrap-add-protocol-method
   'cl:update-instance-for-different-class nil
   '(previous current &rest initargs)
   (list *%standard-object-class* *%standard-object-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (let* ((previous (car %a))
            (current (cadr %a))
            (initargs (cddr %a))
            (old-cls (cl:class-of previous))
            (new-cls (cl:class-of current))
            (old-names (mapcar #'%sd-name (class-slots old-cls)))
            (added nil))
       (dolist (esd (class-slots new-cls))
         (when (eq (%sd-alloc esd) ':instance)
           (let ((nm (%sd-name esd)))
             (unless (%memq nm old-names)
               (push nm added)))))
       (apply #'cl:shared-initialize current (nreverse added) initargs))))

  (%bootstrap-def-protocol-gf 'cl:change-class '(instance new-class &rest initargs)
                              "Change the class of INSTANCE to NEW-CLASS")
  (%bootstrap-add-protocol-method
   'cl:change-class nil '(instance new-class &rest initargs) (list *%t-class* *%t-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (let* ((instance (car %a))
            (raw-new (cadr %a))
            (initargs (cddr %a))
            (new-cls (if (symbolp raw-new) (cl:find-class raw-new) raw-new)))
       (unless (class-p new-cls)
         (%err "change-class: expected class or class name" raw-new))
       (unless (%rt-instance-p instance)
         (%err "change-class: cannot change class of non-CLOS object" instance))
       (let ((mc (cl:class-of new-cls)))
         (when (or (eq mc *%built-in-class*) (eq mc *%structure-class*))
           (%err "change-class: cannot change class to built-in or structure class" (%cls-name new-cls))))
       (unless (%cls-finalized-p new-cls)
         (finalize-inheritance new-cls))
       (%validate-initargs-plist initargs)
       (unless (subclassp new-cls *%metaobject-class*)
         (let ((aok (%find-initarg-value ':allow-other-keys initargs)))
           (unless (and aok (cdr aok))
             (let ((valid (list ':allow-other-keys))
                   (allow-any nil))
               (dolist (esd (class-slots new-cls))
                 (dolist (ia (%sd-initargs esd)) (push ia valid)))
               (dolist (gf-p (list (gethash 'cl:update-instance-for-different-class *%gf-table*)
                                   (gethash 'cl:shared-initialize *%gf-table*)))
                 (when gf-p
                   (let ((res (%gf-slot-initargs-from-methods gf-p new-cls)))
                     (when (car res) (setq allow-any t))
                     (dolist (kw (cdr res)) (push kw valid)))))
               (unless allow-any
                 (let ((cur initargs))
                   (tagbody
                    lp
                      (when (consp cur)
                        (unless (%memq (car cur) valid)
                          (%prog-err "Invalid initialization argument to change-class" (car cur)))
                        (setq cur (cddr cur))
                        (go lp)))))))))
       (%rt-ensure-current instance)
       (let* ((old-cls (%rt-instance-class instance))
              (old-w (%cls-wrapper old-cls))
              (new-w (%cls-wrapper new-cls))
              (old-n (length (%rt-wrapper-slot-names old-w)))
              (new-n (length (%rt-wrapper-slot-names new-w)))
              ;; Snapshot previous copy for update-instance-for-different-class
              (prev-pairs nil)
              (old-idx 0))
         (dolist (onm (%rt-wrapper-slot-names old-w))
           (declare (ignore onm))
           (let ((v (%rt-slot-ref-or instance old-idx *%unbound-sentinel*)))
             (unless (eq v *%unbound-sentinel*)
               (push (cons old-idx v) prev-pairs)))
           (setq old-idx (1+ old-idx)))
         (let ((prev-copy (%rt-make-instance old-w old-n nil)))
           (dolist (p prev-pairs)
             (%rt-slot-set-at prev-copy (car p) (cdr p)))
           ;; Preserve bound slots whose names exist in both old and new class
           (let ((new-pairs nil)
                 (new-idx 0))
             (dolist (esd (class-slots new-cls))
               (when (eq (%sd-alloc esd) ':instance)
                 (let* ((nm (%sd-name esd))
                        (old-esd (%find-esd old-cls nm)))
                   (when (and old-esd (slot-boundp-using-class old-cls prev-copy old-esd))
                     (push (cons new-idx (slot-value-using-class old-cls prev-copy old-esd)) new-pairs)))
                 (setq new-idx (1+ new-idx))))
             (%rt-reset-slots instance new-w new-n (nreverse new-pairs))
             (apply #'cl:update-instance-for-different-class prev-copy instance initargs)
             instance))))))

  ;; 5. PRINT-OBJECT & DESCRIBE-OBJECT
  (%bootstrap-def-protocol-gf 'cl:print-object '(object stream)
                              "Print a representation of OBJECT to STREAM")
  (%bootstrap-add-protocol-method
   'cl:print-object nil '(object stream) (list *%t-class* *%t-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (let ((obj (car %a))
           (stream (cadr %a)))
       (write-string (funcall *%prev-prin1-to-string-fn* obj) stream)
       obj)))
  (%bootstrap-add-protocol-method
   'cl:print-object nil '(object stream) (list *%standard-object-class* *%t-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (let* ((obj (car %a))
            (stream (cadr %a))
            (cname (cl:class-name (cl:class-of obj))))
       (write-string "#<" stream)
       (write-string (if cname (symbol-name cname) "ANONYMOUS-CLASS") stream)
       (write-string ">" stream)
       obj)))

  (%bootstrap-def-protocol-gf 'cl:describe-object '(object stream)
                              "Describe OBJECT to STREAM")
  (%bootstrap-add-protocol-method
   'cl:describe-object nil '(object stream) (list *%t-class* *%t-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (let ((obj (car %a))
           (stream (cadr %a)))
       (write-string (funcall *%prev-prin1-to-string-fn* obj) stream)
       (write-string " is an instance of " stream)
       (write-string (prin1-to-string (cl:class-name (cl:class-of obj))) stream)
       (terpri stream)
       (values))))
  (%bootstrap-add-protocol-method
   'cl:describe-object nil '(object stream) (list *%standard-object-class* *%t-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (let* ((obj (car %a))
            (stream (cadr %a))
            (cls (cl:class-of obj)))
       (write-string "#<" stream)
       (write-string (symbol-name (or (cl:class-name cls) 'anonymous)) stream)
       (write-string "> is an instance of " stream)
       (write-string (prin1-to-string (cl:class-name cls)) stream)
       (terpri stream)
       (dolist (esd (class-slots cls))
         (let ((snm (%sd-name esd)))
           (write-string "  " stream)
           (write-string (symbol-name snm) stream)
           (write-string " = " stream)
           (if (cl:slot-boundp obj snm)
               (write-string (prin1-to-string (cl:slot-value obj snm)) stream)
               (write-string "<unbound>" stream))
           (terpri stream)))
       (values))))

  ;; 6b. CLASS-NAME / (SETF CLASS-NAME)
  (%bootstrap-def-protocol-gf 'cl:class-name '(class)
                              "Return the name of CLASS")
  (%bootstrap-add-protocol-method
   'cl:class-name nil '(class) (list *%class-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (%cls-name (car %a))))
  (%bootstrap-def-protocol-gf '(setf cl:class-name) '(new-value class)
                              "Set the name of CLASS")
  (%bootstrap-add-protocol-method
   '(setf cl:class-name) nil '(new-value class) (list *%t-class* *%class-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (%set-cls-name (cadr %a) (car %a))))

  ;; 6c. MAKE-INSTANCE
  (%bootstrap-def-protocol-gf 'cl:make-instance '(class &rest initargs)
                              "Create and initialize an instance of CLASS")
  (%bootstrap-add-protocol-method
   'cl:make-instance nil '(class &rest initargs) (list (gethash 'symbol *%class-table*)) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (apply #'cl:make-instance (cl:find-class (car %a)) (cdr %a))))
  (%bootstrap-add-protocol-method
   'cl:make-instance nil '(class &rest initargs) (list *%standard-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (let ((class (car %a))
           (initargs (cdr %a)))
       (%validate-initargs-plist initargs)
       (unless (%cls-finalized-p class)
         (finalize-inheritance class))
       (let ((merged (%merge-default-initargs class initargs)))
         (if *%valid-initargs-hook*
             (funcall *%valid-initargs-hook* class merged)
             (%check-valid-initargs class merged))
         (let ((inst (apply #'cl:allocate-instance class merged)))
           (apply #'cl:initialize-instance inst merged)
           inst)))))
  (%bootstrap-add-protocol-method
   'cl:make-instance nil '(class &rest initargs) (list *%funcallable-standard-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (let ((class (car %a))
           (initargs (cdr %a)))
       (%validate-initargs-plist initargs)
       (unless (%cls-finalized-p class)
         (finalize-inheritance class))
       (let ((merged (%merge-default-initargs class initargs)))
         (if *%valid-initargs-hook*
             (funcall *%valid-initargs-hook* class merged)
             (%check-valid-initargs class merged))
         (let ((inst (apply #'cl:allocate-instance class merged)))
           (apply #'cl:initialize-instance inst merged)
           inst)))))
  (%bootstrap-add-protocol-method
   'cl:make-instance nil '(class &rest initargs) (list *%condition-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (let ((class (car %a))
           (initargs (cdr %a)))
       (%validate-initargs-plist initargs)
       (unless (%cls-finalized-p class)
         (finalize-inheritance class))
       (let ((merged (%merge-default-initargs class initargs)))
         (if *%valid-initargs-hook*
             (funcall *%valid-initargs-hook* class merged)
             (%check-valid-initargs class merged))
         (let ((inst (apply #'cl:allocate-instance class merged)))
           (apply #'cl:initialize-instance inst merged)
           inst)))))
  (%bootstrap-add-protocol-method
   'cl:make-instance nil '(class &rest initargs) (list *%built-in-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (%err "Cannot make-instance of built-in-class" (%cls-name (car %a)))))
  (%bootstrap-add-protocol-method
   'cl:make-instance nil '(class &rest initargs) (list *%structure-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (%err "Cannot make-instance of structure-class" (%cls-name (car %a)))))
  (%bootstrap-add-protocol-method
   'cl:make-instance nil '(class &rest initargs) (list *%t-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (%err "make-instance: expected class or class name" (car %a))))

  ;; 6d. Standard CL MOP generic functions (ADD-METHOD, REMOVE-METHOD, FIND-METHOD,
  ;;     COMPUTE-APPLICABLE-METHODS, METHOD-QUALIFIERS, FUNCTION-KEYWORDS, MAKE-INSTANCES-OBSOLETE)
  (%bootstrap-def-protocol-gf 'cl:add-method '(generic-function method)
                              "Add METHOD to GENERIC-FUNCTION")
  (%bootstrap-add-protocol-method
   'cl:add-method nil '(generic-function method)
   (list *%standard-generic-function-class* *%method-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (%add-method-impl (car %a) (cadr %a))))

  (%bootstrap-def-protocol-gf 'cl:remove-method '(generic-function method)
                              "Remove METHOD from GENERIC-FUNCTION")
  (%bootstrap-add-protocol-method
   'cl:remove-method nil '(generic-function method)
   (list *%standard-generic-function-class* *%method-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (%remove-method-impl (car %a) (cadr %a))))

  (%bootstrap-def-protocol-gf 'cl:find-method '(generic-function method-qualifiers specializers &optional errorp)
                              "Find a method on GENERIC-FUNCTION")
  (%bootstrap-add-protocol-method
   'cl:find-method nil '(generic-function method-qualifiers specializers &optional errorp)
   (list *%standard-generic-function-class* *%t-class* *%t-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (apply #'%find-method-impl %a)))

  (%bootstrap-def-protocol-gf 'cl:compute-applicable-methods '(generic-function arguments)
                              "Compute applicable methods for GENERIC-FUNCTION")
  (%bootstrap-add-protocol-method
   'cl:compute-applicable-methods nil '(generic-function arguments)
   (list *%standard-generic-function-class* *%t-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (%compute-applicable-methods-impl (car %a) (cadr %a))))

  (%bootstrap-def-protocol-gf 'cl:method-qualifiers '(method)
                              "Return the qualifiers of METHOD")
  (%bootstrap-add-protocol-method
   'cl:method-qualifiers nil '(method)
   (list *%standard-method-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (%method-qualifiers-impl (car %a))))

  (%bootstrap-def-protocol-gf 'cl:function-keywords '(method)
                              "Return the keyword arguments of METHOD")
  (%bootstrap-add-protocol-method
   'cl:function-keywords nil '(method)
   (list *%standard-method-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (%function-keywords-impl (car %a))))

  (%bootstrap-def-protocol-gf 'cl:make-instances-obsolete '(class)
                              "Mark instances of CLASS obsolete")
  (%bootstrap-add-protocol-method
   'cl:make-instances-obsolete nil '(class)
   (list *%standard-class*) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (%make-instances-obsolete-impl (car %a))))
  (%bootstrap-add-protocol-method
   'cl:make-instances-obsolete nil '(class)
   (list (gethash 'symbol *%class-table*)) nil nil
   (lambda (%g %m %a %nm)
     (declare (ignore %g %m %nm))
     (%make-instances-obsolete-impl (car %a))))

  ;; Wire protocol hooks now that all protocol GFs & methods exist
  (setq *%make-instance-hook*
        (lambda (class &rest initargs)
          (%dispatch-gf (gethash 'cl:make-instance *%gf-table*) (cons class initargs))))
  (%register-gf-fn (function cl:make-instance) 'cl:make-instance)
  (setq *%allocate-instance-hook*
        (lambda (class &rest initargs)
          (when (symbolp class) (setq class (cl:find-class class)))
          (%dispatch-gf (gethash 'cl:allocate-instance *%gf-table*) (cons class initargs))))
  (setq *%initialize-instance-hook*
        (lambda (instance &rest initargs)
          (%dispatch-gf (gethash 'cl:initialize-instance *%gf-table*) (cons instance initargs))))
  (setq *%shared-initialize-hook*
        (lambda (instance slot-names &rest initargs)
          (%dispatch-gf (gethash 'cl:shared-initialize *%gf-table*) (cons instance (cons slot-names initargs)))))
  (setq *%reinitialize-instance-hook*
        (lambda (instance &rest initargs)
          (%dispatch-gf (gethash 'cl:reinitialize-instance *%gf-table*) (cons instance initargs))))
  (setq *%slot-missing-hook*
        (lambda (class object slot-name operation &optional new-value)
          (%dispatch-gf (gethash 'cl:slot-missing *%gf-table*)
                        (if (eq operation 'setf)
                            (list class object slot-name operation new-value)
                            (list class object slot-name operation)))))
  (setq *%slot-unbound-hook*
        (lambda (class instance slot-name)
          (%dispatch-gf (gethash 'cl:slot-unbound *%gf-table*) (list class instance slot-name))))
  (setq *%gf-dispatch-hook*
        (lambda (fn-name args)
          (let ((gf (gethash fn-name *%gf-table*)))
            (if gf
                (cons t (%dispatch-gf gf args))
                (cons nil nil)))))
  (setq *%redef-migration-hook*
        (lambda (inst added discarded plist)
          (cl:update-instance-for-redefined-class inst added discarded plist)))
  (setq *%valid-initargs-hook* #'%m18-check-valid-initargs)
  (setq *%install-accessor-methods-hook* #'%m18-install-accessor-methods)
  (setq *%clos-gf-ready* t))

;;; ---- Top-level Wrappers for Protocol GFs & MAKE-INSTANCES-OBSOLETE ----

(defun cl:no-applicable-method (gf &rest args)
  (%dispatch-gf (gethash 'cl:no-applicable-method *%gf-table*) (cons gf args)))

(defun cl:no-next-method (gf method &rest args)
  (%dispatch-gf (gethash 'cl:no-next-method *%gf-table*) (cons gf (cons method args))))

(defun cl:change-class (instance new-class &rest initargs)
  (%dispatch-gf (gethash 'cl:change-class *%gf-table*) (cons instance (cons new-class initargs))))

(defun cl:update-instance-for-different-class (previous current &rest initargs)
  (%dispatch-gf (gethash 'cl:update-instance-for-different-class *%gf-table*)
                (cons previous (cons current initargs))))

(defun cl:update-instance-for-redefined-class (instance added-slots discarded-slots property-list &rest initargs)
  (%dispatch-gf (gethash 'cl:update-instance-for-redefined-class *%gf-table*)
                (cons instance (cons added-slots (cons discarded-slots (cons property-list initargs))))))

(defun cl:print-object (object stream)
  (%clos-ensure-init)
  (%dispatch-gf (gethash 'cl:print-object *%gf-table*) (list object stream)))

(defun cl:describe-object (object stream)
  (%clos-ensure-init)
  (%dispatch-gf (gethash 'cl:describe-object *%gf-table*) (list object stream)))

(defun %make-instances-obsolete-impl (class)
  (%clos-ensure-init)
  (let ((cls (if (symbolp class) (cl:find-class class) class)))
    (unless (class-p cls)
      (%err "make-instances-obsolete: expected class or class name" class))
    (unless (%cls-finalized-p cls)
      (finalize-inheritance cls))
    (let* ((old-w (%cls-wrapper cls))
           (esds (%cls-effective-slots cls))
           (inst-names (%instance-slot-names-of esds))
           (new-w (%rt-make-wrapper cls (%cls-name cls) inst-names nil)))
      (%set-cls-wrapper cls new-w)
      (%rt-set-wrapper-update-fn old-w (%make-obsolete-migration-fn old-w cls esds))
      (%rt-mark-obsolete old-w)
      (%invalidate-all-gfs)
      cls)))

(defun cl:make-instances-obsolete (class)
  (%clos-ensure-init)
  (%dispatch-gf (gethash 'cl:make-instances-obsolete *%gf-table*) (list class)))

(defun cl:compute-applicable-methods (gf args)
  (%clos-ensure-init)
  (%dispatch-gf (gethash 'cl:compute-applicable-methods *%gf-table*) (list gf args)))

;;; ---- Print Integration for CLOS Instances (PRINT-OBJECT) ----

(defvar *%prev-prin1-fn* (fdefinition 'cl:prin1))
(defvar *%prev-princ-fn* (fdefinition 'cl:princ))
(defvar *%prev-print-fn* (fdefinition 'cl:print))
(defvar *%prev-prin1-to-string-fn* (fdefinition 'cl:prin1-to-string))
(defvar *%prev-princ-to-string-fn* (fdefinition 'cl:princ-to-string))
(defvar *%prev-write-to-string-fn* (fdefinition 'cl:write-to-string))

(defun cl:prin1 (object &optional stream)
  (if (%rt-instance-p object)
      (progn (cl:print-object object (or stream t)) object)
      (funcall *%prev-prin1-fn* object stream)))

(defun cl:princ (object &optional stream)
  (if (%rt-instance-p object)
      (progn (cl:print-object object (or stream t)) object)
      (funcall *%prev-princ-fn* object stream)))

(defun cl:print (object &optional stream)
  (if (%rt-instance-p object)
      (progn (terpri stream) (cl:print-object object (or stream t)) (write-string " " stream) object)
      (funcall *%prev-print-fn* object stream)))

(defun %clos-print-to-string (object)
  (let ((s (cl:make-string-output-stream)))
    (cl:print-object object s)
    (cl:get-output-stream-string s)))

(defun cl:prin1-to-string (object)
  (if (%rt-instance-p object)
      (%clos-print-to-string object)
      (funcall *%prev-prin1-to-string-fn* object)))

(defun cl:princ-to-string (object)
  (if (%rt-instance-p object)
      (%clos-print-to-string object)
      (funcall *%prev-princ-to-string-fn* object)))

(defun cl:write-to-string (object &rest keys)
  (if (%rt-instance-p object)
      (%clos-print-to-string object)
      (apply *%prev-write-to-string-fn* object keys)))

(defun cl:make-load-form-saving-slots (object &key (slot-names nil slot-names-p) environment)
  (cl:declare (cl:ignore environment))
  (%clos-ensure-init)
  (cl:let* ((cls (cl:class-of object))
            (cname (cl:class-name cls))
            (esds (class-slots cls))
            (names (cl:if slot-names-p
                       slot-names
                       (cl:mapcar #'slot-definition-name esds)))
            (set-forms nil))
    (cl:dolist (sn names)
      (cl:when (cl:slot-boundp object sn)
        (cl:push `(cl:setf (cl:slot-value ',object ',sn) ',(cl:slot-value object sn)) set-forms)))
    (cl:values `(cl:allocate-instance (cl:find-class ',cname))
               (cl:if set-forms `(cl:progn ,@(cl:nreverse set-forms)) nil))))

(defun %clos-init ()
  (unless *%class-table*
    (setq *%class-table* (make-hash-table :test #'eq)))
  (unless *%eql-spec-table*
    (setq *%eql-spec-table* (make-hash-table :test #'eql)))
  (unless *%accessor-dispatch-table*
    (setq *%accessor-dispatch-table* (make-hash-table :test #'equal)))
  (unless *%method-fast1-table*
    (setq *%method-fast1-table* (make-hash-table :test #'eq)))
  (unless *%method-fast2-table*
    (setq *%method-fast2-table* (make-hash-table :test #'eq)))
  (unless *%method-accessor-table*
    (setq *%method-accessor-table* (make-hash-table :test #'eq)))
  (unless *%gf-table*
    (setq *%gf-table* (make-hash-table :test #'equal)))
  (unless *%method-combinations*
    (setq *%method-combinations* (make-hash-table :test #'eq)))
  (unless *%forward-ref-table*
    (setq *%forward-ref-table* (make-hash-table :test #'eq)))
  (unless *%gf-fn-to-name*
    (setq *%gf-fn-to-name* (make-hash-table :test #'eq)))
  (setq *%clos-initialized* t)
  (%bootstrap-clos)
  (%register-builtin-method-combinations)
  (cl:defgeneric cl:make-load-form (object &optional environment)
    (:method ((object cl:standard-object) &optional environment)
      (cl:declare (cl:ignore environment))
      (cl:error "No MAKE-LOAD-FORM method for standard-object ~S" object))
    (:method ((object cl:structure-object) &optional environment)
      (cl:declare (cl:ignore environment))
      (cl:error "No MAKE-LOAD-FORM method for structure-object ~S" object))
    (:method ((object cl:condition) &optional environment)
      (cl:declare (cl:ignore environment))
      (cl:error "No MAKE-LOAD-FORM method for condition ~S" object)))
  (%install-protocol-generic-functions))

(if (cl::%ctrl-compiled-runtime-p)
    (progn
      (setq *%clos-initialized* nil)
      (cl::%register-subsys 2 #'%clos-init))
    (%clos-init))

;;; ---- Register M18 CL Functions in Function Table ----

(unless (cl::%ctrl-compiled-runtime-p)
  (dolist (pair
           (list (cons 'cl:ensure-generic-function #'cl:ensure-generic-function)
                 (cons 'cl:make-load-form-saving-slots #'cl:make-load-form-saving-slots)
                 (cons 'cl:call-next-method #'cl:call-next-method)
                 (cons 'cl:next-method-p #'cl:next-method-p)
                 (cons 'cl:invalid-method-error #'cl:invalid-method-error)
                 (cons 'cl:method-combination-error #'cl:method-combination-error)
                 (cons 'cl:prin1 #'cl:prin1)
                 (cons 'cl:princ #'cl:princ)
                 (cons 'cl:print #'cl:print)
                 (cons 'cl:prin1-to-string #'cl:prin1-to-string)
                 (cons 'cl:princ-to-string #'cl:princ-to-string)
                 (cons 'cl:write-to-string #'cl:write-to-string)))
    (cl::%clear-fmakunbound (car pair))
    (cl::%set-fdef-entry (car pair) (cdr pair))))

(defvar cl::*%clos-print-object-hook* nil)
(defvar cl::*%clos-instance-p-hook* nil)
(setq cl::*%clos-print-object-hook* #'cl:print-object)
(setq cl::*%clos-instance-p-hook* #'%rt-instance-p)

(in-package "COMMON-LISP")
