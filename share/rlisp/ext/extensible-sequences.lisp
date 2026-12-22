;;;; User-Extensible Sequences Extension (--ext=extensible-sequences, M27).
;;;; Implements Christophe Rhodes's (2007) Extensible Sequences protocol in
;;;; RLISP-SEQUENCE (nicknames SEQUENCE, EXTENSIBLE-SEQUENCES,
;;;; TRIVIAL-EXTENSIBLE-SEQUENCES, ORG.SHIRAKUMO.TRIVIAL-EXTENSIBLE-SEQUENCES)
;;;; without modifying ANSI sequences.lisp or leaking symbols into COMMON-LISP.
;;;; 100% eval-free (no EVAL, LOAD, COMPILE, COMPILE-FILE, READ).

(defpackage "RLISP-SEQUENCE"
  (:use)
  (:nicknames "SEQUENCE"
              "EXTENSIBLE-SEQUENCES"
              "TRIVIAL-EXTENSIBLE-SEQUENCES"
              "ORG.SHIRAKUMO.TRIVIAL-EXTENSIBLE-SEQUENCES")
  (:export
   ;; Abstract Base Class & Condition
   "EXTENSIBLE-SEQUENCE"
   "PROTOCOL-UNIMPLEMENTED"
   "PROTOCOL-UNIMPLEMENTED-OPERATION"
   ;; Iterator Protocol & Macros
   "MAKE-SEQUENCE-ITERATOR"
   "MAKE-SIMPLE-SEQUENCE-ITERATOR"
   "WITH-SEQUENCE-ITERATOR"
   "WITH-SEQUENCE-ITERATOR-FUNCTIONS"
   "DOSEQUENCE"
   "ITERATOR-STEP"
   "ITERATOR-ENDP"
   "ITERATOR-ELEMENT"
   "ITERATOR-INDEX"
   "ITERATOR-COPY"
   ;; Core Construction / Mutation / Predicate Protocol
   "MAKE-SEQUENCE-LIKE"
   "ADJUST-SEQUENCE"
   "EMPTYP"
   "CANONIZE-TEST"
   "CANONIZE-KEY"
   ;; Sequence Operation Generic Functions
   "LENGTH"
   "ELT"
   "SUBSEQ"
   "COPY-SEQ"
   "FILL"
   "REPLACE"
   "REVERSE"
   "NREVERSE"
   "SORT"
   "STABLE-SORT"
   "MAP"
   "MAP-INTO"
   "CONCATENATE"
   "MERGE"
   "REDUCE"
   "COUNT"
   "COUNT-IF"
   "COUNT-IF-NOT"
   "FIND"
   "FIND-IF"
   "FIND-IF-NOT"
   "POSITION"
   "POSITION-IF"
   "POSITION-IF-NOT"
   "REMOVE"
   "REMOVE-IF"
   "REMOVE-IF-NOT"
   "DELETE"
   "DELETE-IF"
   "DELETE-IF-NOT"
   "REMOVE-DUPLICATES"
   "DELETE-DUPLICATES"
   "SUBSTITUTE"
   "SUBSTITUTE-IF"
   "SUBSTITUTE-IF-NOT"
   "NSUBSTITUTE"
   "NSUBSTITUTE-IF"
   "NSUBSTITUTE-IF-NOT"
   "MISMATCH"
   "SEARCH"))

(defpackage "RLISP-SEQUENCE-IMPL"
  (:use "COMMON-LISP"))

(in-package "RLISP-SEQUENCE-IMPL")

;;; ---- Register *features* entries for --ext=extensible-sequences ----

(defvar cl:*features* '(:ansi-cl :common-lisp :ieee-floating-point :rlisp))
(pushnew ':extensible-sequences cl:*features*)
(pushnew ':rlisp-sequence cl:*features*)

;;; ---- Allow STANDARD-CLASS / FUNCALLABLE-STANDARD-CLASS to inherit CL:SEQUENCE ----

(defvar *%ext-seq-initialized* t)
(defvar *%cond-type-error-is-standard* nil)

(defun %ext-seq-ensure-init ()
  (unless *%ext-seq-initialized*
    (cl::%ensure-subsys 8)))

(defun %ext-seq-init-classes ()
  (let* ((seq-cls (find-class 'cl:sequence))
         (std-cls (find-class 'standard-class))
         (fsc-cls (find-class 'rlisp-clos:funcallable-standard-class))
         (gf-cls (find-class 'generic-function))
         (vs-fn (fdefinition 'rlisp-clos:validate-superclass)))
    (if (rlisp-clos:subclassp (class-of vs-fn) gf-cls)
        (let ((m-cls (rlisp-clos:generic-function-method-class vs-fn))
              (spec-seq (rlisp-clos:intern-eql-specializer seq-cls)))
          (dolist (meta-cls (list std-cls fsc-cls))
            (cl:add-method
             vs-fn
             (make-instance
              m-cls
              :qualifiers nil
              :lambda-list '(class superclass)
              :specializers (list meta-cls spec-seq)
              :function (lambda (%a %nm)
                          (declare (ignore %a %nm))
                          t)))))
        (let ((prev-vs vs-fn))
          (defun rlisp-clos:validate-superclass (class superclass)
            (if (and (eq superclass seq-cls)
                     (let ((mc (class-of class)))
                       (or (eq mc std-cls) (eq mc fsc-cls))))
                t
                (funcall prev-vs class superclass))))))

  (defclass rlisp-sequence:extensible-sequence (standard-object cl:sequence) ()
    (:documentation "Abstract base class for user-defined extensible sequences."))

  (setq *%cond-type-error-is-standard*
        (not (eq (class-of (find-class 'cl:type-error))
                 (find-class 'built-in-class))))

  (if *%cond-type-error-is-standard*
      (progn
        (rlisp-clos:ensure-class
         'rlisp-sequence:protocol-unimplemented
         :metaclass (class-of (find-class 'cl:type-error))
         :direct-superclasses '(cl:type-error)
         :direct-slots
         (list (list ':name 'operation
                     ':initargs '(:operation)
                     ':initform nil
                     ':initfunction (lambda () nil)
                     ':readers '(rlisp-sequence:protocol-unimplemented-operation)
                     ':allocation ':instance)))
        (let ((r-sym 'rlisp-sequence:protocol-unimplemented-operation))
          (defun rlisp-sequence:protocol-unimplemented-operation (object)
            (rlisp-clos::%dispatch-reader r-sym object))
          (cl::%set-fdef-entry r-sym (function rlisp-sequence:protocol-unimplemented-operation))))
      (let* ((te-cls (find-class 'cl:type-error))
             (std-cls (find-class 'standard-class))
             (gf-cls (find-class 'generic-function))
             (vs-fn (fdefinition 'rlisp-clos:validate-superclass)))
        (if (rlisp-clos:subclassp (class-of vs-fn) gf-cls)
            (cl:add-method
             vs-fn
             (make-instance
              (rlisp-clos:generic-function-method-class vs-fn)
              :qualifiers nil
              :lambda-list '(class superclass)
              :specializers (list std-cls (rlisp-clos:intern-eql-specializer te-cls))
              :function (lambda (%a %nm) (declare (ignore %a %nm)) t)))
            (let ((prev-vs vs-fn))
              (defun rlisp-clos:validate-superclass (class superclass)
                (if (and (eq superclass te-cls) (eq (class-of class) std-cls))
                    t
                    (funcall prev-vs class superclass)))))
        (defclass rlisp-sequence:protocol-unimplemented (standard-object cl:type-error)
          ((operation :initarg :operation :initform nil
                      :reader rlisp-sequence:protocol-unimplemented-operation)
           (datum :initarg :datum :initform nil)
           (expected-type :initarg :expected-type :initform 'cl:sequence))))))

(defun rlisp-sequence:protocol-unimplemented (operation sequence)
  (if *%cond-type-error-is-standard*
      (let ((c (make-instance 'rlisp-sequence:protocol-unimplemented
                              :operation operation
                              :datum sequence
                              :expected-type '(or list vector))))
        (error c))
      ;; Bare ClInterp error primop runs valueToString on CLOS instances (cycling
      ;; through wrapper<->class links), so pass the condition type symbol when
      ;; conditions.lisp is not loaded.
      (error 'rlisp-sequence:protocol-unimplemented
             :operation operation
             :datum sequence
             :expected-type '(or list vector))))

;;; ---- Capture Pre-Existing CL Sequence Definitions ----

(defvar *%prev-length* (fdefinition 'cl:length))
(defvar *%prev-elt* (fdefinition 'cl:elt))
(defvar *%prev-set-elt* (fdefinition '(setf cl:elt)))
(defvar *%prev-subseq* (fdefinition 'cl:subseq))
(defvar *%prev-copy-seq* (fdefinition 'cl:copy-seq))
(defvar *%prev-reverse* (fdefinition 'cl:reverse))
(defvar *%prev-nreverse* (fdefinition 'cl:nreverse))
(defvar *%prev-make-sequence* (fdefinition 'cl:make-sequence))
(defvar *%prev-concatenate* (fdefinition 'cl:concatenate))
(defvar *%prev-map* (fdefinition 'cl:map))
(defvar *%prev-map-into* (fdefinition 'cl:map-into))
(defvar *%prev-reduce* (fdefinition 'cl:reduce))
(defvar *%prev-count* (fdefinition 'cl:count))
(defvar *%prev-count-if* (fdefinition 'cl:count-if))
(defvar *%prev-count-if-not* (fdefinition 'cl:count-if-not))
(defvar *%prev-find* (fdefinition 'cl:find))
(defvar *%prev-find-if* (fdefinition 'cl:find-if))
(defvar *%prev-find-if-not* (fdefinition 'cl:find-if-not))
(defvar *%prev-position* (fdefinition 'cl:position))
(defvar *%prev-position-if* (fdefinition 'cl:position-if))
(defvar *%prev-position-if-not* (fdefinition 'cl:position-if-not))
(defvar *%prev-search* (fdefinition 'cl:search))
(defvar *%prev-mismatch* (fdefinition 'cl:mismatch))
(defvar *%prev-replace* (fdefinition 'cl:replace))
(defvar *%prev-fill* (fdefinition 'cl:fill))
(defvar *%prev-substitute* (fdefinition 'cl:substitute))
(defvar *%prev-substitute-if* (fdefinition 'cl:substitute-if))
(defvar *%prev-substitute-if-not* (fdefinition 'cl:substitute-if-not))
(defvar *%prev-nsubstitute* (fdefinition 'cl:nsubstitute))
(defvar *%prev-nsubstitute-if* (fdefinition 'cl:nsubstitute-if))
(defvar *%prev-nsubstitute-if-not* (fdefinition 'cl:nsubstitute-if-not))
(defvar *%prev-remove* (fdefinition 'cl:remove))
(defvar *%prev-remove-if* (fdefinition 'cl:remove-if))
(defvar *%prev-remove-if-not* (fdefinition 'cl:remove-if-not))
(defvar *%prev-delete* (fdefinition 'cl:delete))
(defvar *%prev-delete-if* (fdefinition 'cl:delete-if))
(defvar *%prev-delete-if-not* (fdefinition 'cl:delete-if-not))
(defvar *%prev-remove-duplicates* (fdefinition 'cl:remove-duplicates))
(defvar *%prev-delete-duplicates* (fdefinition 'cl:delete-duplicates))
(defvar *%prev-sort* (fdefinition 'cl:sort))
(defvar *%prev-stable-sort* (fdefinition 'cl:stable-sort))
(defvar *%prev-merge* (fdefinition 'cl:merge))
(defvar *%prev-every* (fdefinition 'cl:every))
(defvar *%prev-some* (fdefinition 'cl:some))
(defvar *%prev-notevery* (fdefinition 'cl:notevery))
(defvar *%prev-notany* (fdefinition 'cl:notany))
(defvar *%prev-coerce* (fdefinition 'cl:coerce))

;;; ---- Internal Utilities & Prototype Cache ----

(defvar *%seq-class* (if (cl::%ctrl-compiled-runtime-p) nil (find-class 'cl:sequence)))
(defvar *%builtin-class* (if (cl::%ctrl-compiled-runtime-p) nil (find-class 'built-in-class)))
(defvar *%structure-class* (if (cl::%ctrl-compiled-runtime-p) nil (find-class 'structure-class)))
(defvar *%seq-prototypes* (if (cl::%ctrl-compiled-runtime-p) nil (make-hash-table :test #'eq)))

(defun %clos-instance-p (x)
  (if rlisp-clos::*%clos-native-ok*
      (cl::%clos-instance-p x)
      (and (cl::%prim-vectorp x)
           (not (cl::%prim-stringp x))
           (not (cl::%prim-bit-vector-p x))
           (= (cl::%prim-length x) 5)
           (eq (cl::%prim-svref x 0) 'rlisp-clos::%__rlisp-clos-instance__))))

;; In interpreted mode, clos.lisp's %rt-instance-p and %synth-method-p call
;; (length x) on raw vectors (including CLOS instances); replacing them
;; avoids re-entering wrapped cl:length on arbitrary CLOS instances.
(defun rlisp-clos::%rt-instance-p (x)
  (%clos-instance-p x))
(cl::%clear-fmakunbound 'rlisp-clos::%rt-instance-p)
(cl::%set-fdef-entry 'rlisp-clos::%rt-instance-p #'rlisp-clos::%rt-instance-p)

(defun rlisp-clos::%synth-method-p (x)
  (and (cl::%prim-vectorp x)
       (not (cl::%prim-stringp x))
       (not (cl::%prim-bit-vector-p x))
       (= (cl::%prim-length x) 2)
       (eq (cl::%prim-svref x 0) 'rlisp-clos::%__rlisp-synth-method__)))
(cl::%clear-fmakunbound 'rlisp-clos::%synth-method-p)
(cl::%set-fdef-entry 'rlisp-clos::%synth-method-p #'rlisp-clos::%synth-method-p)

(defun %builtin-seq-p (x)
  (and (not (%clos-instance-p x))
       (or (listp x) (vectorp x))))

(defun %ext-seq-p (x)
  (and *%ext-seq-initialized*
       (not (%builtin-seq-p x))
       (%clos-instance-p x)
       (rlisp-clos:subclassp (class-of x) *%seq-class*)
       t))

(defun %any-ext-seq-p (seqs)
  (let ((found nil))
    (dolist (s seqs)
      (when (%ext-seq-p s)
        (setq found t)
        (return)))
    found))

(defun %coerce-fn (f)
  (cond
    ((functionp f) f)
    ((symbolp f) (fdefinition f))
    (t (error 'type-error :datum f :expected-type '(or function symbol)))))

(defun %proper-list-len (lst who)
  (let ((cur lst)
        (n 0))
    (tagbody
     lp
       (when (consp cur)
         (setq n (1+ n))
         (setq cur (cdr cur))
         (go lp)))
    (when cur
      (error (concatenate 'string who ": improper list")))
    n))

(defun %ext-seq-class-of-type (type-spec)
  (when *%ext-seq-initialized*
    (let* ((exp (if (and (fboundp 'cl::%expand-deftype)
                         (or (symbolp type-spec) (consp type-spec)))
                    (cl::%expand-deftype type-spec)
                    type-spec))
           (cls (cond
                  ((rlisp-clos:class-p exp) exp)
                  ((and (symbolp exp)
                        (not (member exp '(null cons list vector simple-vector
                                           string simple-string base-string simple-base-string
                                           bit-vector simple-bit-vector array simple-array
                                           cl:sequence)
                                     :test #'eq)))
                   (find-class exp nil))
                  (t nil))))
      (when (and cls
                 (not (eq (class-of cls) *%builtin-class*))
                 (not (eq (class-of cls) *%structure-class*))
                 (rlisp-clos:subclassp cls *%seq-class*))
        cls))))

(defun %seq-class-prototype (cls)
  (or (gethash cls *%seq-prototypes*)
      (let* ((mop-pkg (when (fboundp 'find-package)
                        (funcall (fdefinition 'find-package) "RLISP-MOP")))
             (cp-sym (when (and mop-pkg (fboundp 'find-symbol))
                       (funcall (fdefinition 'find-symbol) "CLASS-PROTOTYPE" mop-pkg)))
             (proto (if (and cp-sym (fboundp cp-sym))
                        (funcall (fdefinition cp-sym) cls)
                        (allocate-instance cls))))
        (setf (gethash cls *%seq-prototypes*) proto)
        proto)))

(defun %resolve-result-prototype (result-type)
  (let ((ext-cls (%ext-seq-class-of-type result-type)))
    (if ext-cls
        (values (%seq-class-prototype ext-cls) t)
        (let ((exp (if (and (fboundp 'cl::%expand-deftype)
                            (or (symbolp result-type) (consp result-type)))
                       (cl::%expand-deftype result-type)
                       result-type)))
          (cond
            ((or (eq exp 'list) (eq exp 'null) (eq exp 'cons)
                 (and (consp exp) (eq (car exp) 'cons)))
             (values nil nil))
            ((or (eq exp 'string) (eq exp 'simple-string)
                 (eq exp 'base-string) (eq exp 'simple-base-string)
                 (and (consp exp)
                      (member (car exp) '(string simple-string base-string simple-base-string)
                              :test #'eq)))
             (values "" nil))
            ((or (eq exp 'bit-vector) (eq exp 'simple-bit-vector)
                 (and (consp exp)
                      (member (car exp) '(bit-vector simple-bit-vector) :test #'eq)))
             (values #* nil))
            ((or (eq exp 'vector) (eq exp 'simple-vector))
             (values #() nil))
            ((and (consp exp) (member (car exp) '(vector simple-vector array simple-array) :test #'eq))
             (let ((et (if (and (consp (cdr exp)) (not (eq (cadr exp) '*)))
                           (cadr exp)
                           t)))
               (values (make-array 0 :element-type et) nil)))
            (t
             (values nil nil)))))))

;;; ---- SUBTYPEP Integration for User Subclasses of CL:SEQUENCE ----

(let ((prev-sub cl::*%subtypep-ext-hook*))
  (labels ((as-class (spec)
             (cond
               ((rlisp-clos:class-p spec) spec)
               ((symbolp spec) (find-class spec nil))
               (t nil)))
           (ext-seq-cls-p (c)
             (and c
                  (not (eq (class-of c) *%builtin-class*))
                  (not (eq (class-of c) *%structure-class*))
                  (rlisp-clos:subclassp c *%seq-class*))))
    (setq cl::*%subtypep-ext-hook*
          (lambda (t1 t2 env)
            (let ((c1 (as-class t1))
                  (c2 (as-class t2)))
              (cond
                ((and (ext-seq-cls-p c1)
                      (or (eq t2 t)
                          (eq c2 *%seq-class*)
                          (ext-seq-cls-p c2)))
                 (cons (if (or (eq t2 t) (rlisp-clos:subclassp c1 c2)) t nil) t))
                ((and (eq t1 nil) (ext-seq-cls-p c2))
                 (cons t t))
                (prev-sub
                 (funcall prev-sub t1 t2 env))
                (t nil)))))))

;;; ---- Test & Key Canonicalization ----

(defun rlisp-sequence:canonize-test (test test-not)
  (cond
    ((and test test-not)
     (error "Cannot supply both :test and :test-not"))
    (test-not
     (let ((fn (%coerce-fn test-not)))
       (lambda (a b) (not (funcall fn a b)))))
    (test
     (%coerce-fn test))
    (t #'eql)))

(defun rlisp-sequence:canonize-key (key)
  (if key (%coerce-fn key) #'identity))

(defun %resolve-test-key (test test-p test-not test-not-p key)
  (when (and test-p test-not-p)
    (error "Cannot supply both :test and :test-not"))
  (let ((kf (when key (%coerce-fn key)))
        (tf (if test-p (if test (%coerce-fn test) #'eql) #'eql))
        (tnf (when (and test-not-p test-not) (%coerce-fn test-not))))
    (values kf tf tnf)))

(defun %match-item (item elem kf tf tnf)
  (let ((k (if kf (funcall kf elem) elem)))
    (if tnf
        (not (funcall tnf item k))
        (funcall tf item k))))

(defun %match-pair (e1 e2 kf tf tnf)
  (let ((k1 (if kf (funcall kf e1) e1))
        (k2 (if kf (funcall kf e2) e2)))
    (if tnf
        (not (funcall tnf k1 k2))
        (funcall tf k1 k2))))

;;; ---- Iterator Macros: WITH-SEQUENCE-ITERATOR, WITH-SEQUENCE-ITERATOR-FUNCTIONS, DOSEQUENCE ----

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun %split-decls-body (forms)
    (let ((decls nil)
          (cur forms))
      (tagbody
       lp
         (when (and (consp cur)
                    (consp (car cur))
                    (eq (caar cur) 'declare))
           (push (car cur) decls)
           (setq cur (cdr cur))
           (go lp)))
      (values (nreverse decls) cur))))

(defmacro rlisp-sequence:with-sequence-iterator (vars seq-spec &body body)
  (let* ((seq-form (car seq-spec))
         (opts (cdr seq-spec))
         (v-state (or (nth 0 vars) (gensym "IT-STATE")))
         (v-limit (or (nth 1 vars) (gensym "IT-LIMIT")))
         (v-fe (or (nth 2 vars) (gensym "IT-FE")))
         (v-step (or (nth 3 vars) (gensym "IT-STEP")))
         (v-endp (or (nth 4 vars) (gensym "IT-ENDP")))
         (v-elt (or (nth 5 vars) (gensym "IT-ELT")))
         (v-setelt (or (nth 6 vars) (gensym "IT-SETELT")))
         (v-index (or (nth 7 vars) (gensym "IT-INDEX")))
         (v-copy (or (nth 8 vars) (gensym "IT-COPY")))
         (unused (let ((u nil))
                   (unless (nth 0 vars) (push v-state u))
                   (unless (nth 1 vars) (push v-limit u))
                   (unless (nth 2 vars) (push v-fe u))
                   (unless (nth 3 vars) (push v-step u))
                   (unless (nth 4 vars) (push v-endp u))
                   (unless (nth 5 vars) (push v-elt u))
                   (unless (nth 6 vars) (push v-setelt u))
                   (unless (nth 7 vars) (push v-index u))
                   (unless (nth 8 vars) (push v-copy u))
                   (nreverse u))))
    `(multiple-value-bind
           (,v-state ,v-limit ,v-fe ,v-step ,v-endp ,v-elt ,v-setelt ,v-index ,v-copy)
         (rlisp-sequence:make-sequence-iterator ,seq-form ,@opts)
       ,@(when unused `((declare (ignore ,@unused))))
       ,@body)))

(defmacro rlisp-sequence:with-sequence-iterator-functions (fn-names seq-spec &body body)
  (let ((seq-form (car seq-spec))
        (opts (cdr seq-spec))
        (seq-v (gensym "SEQ"))
        (st-v (gensym "STATE"))
        (lim-v (gensym "LIMIT"))
        (fe-v (gensym "FE"))
        (step-v (gensym "STEP"))
        (endp-v (gensym "ENDP"))
        (elt-v (gensym "ELT"))
        (setelt-v (gensym "SETELT"))
        (idx-v (gensym "INDEX"))
        (copy-v (gensym "COPY"))
        (fn-step (or (nth 0 fn-names) (gensym "F-STEP")))
        (fn-endp (or (nth 1 fn-names) (gensym "F-ENDP")))
        (fn-elt (or (nth 2 fn-names) (gensym "F-ELT")))
        (fn-setelt (or (nth 3 fn-names) (gensym "F-SETELT")))
        (fn-index (or (nth 4 fn-names) (gensym "F-INDEX")))
        (fn-copy (or (nth 5 fn-names) (gensym "F-COPY")))
        (val-v (gensym "NEW-VAL")))
    `(let ((,seq-v ,seq-form))
       (rlisp-sequence:with-sequence-iterator
           (,st-v ,lim-v ,fe-v ,step-v ,endp-v ,elt-v ,setelt-v ,idx-v ,copy-v)
           (,seq-v ,@opts)
         (flet ((,fn-step () (setq ,st-v (funcall ,step-v ,seq-v ,st-v ,fe-v)))
                (,fn-endp () (funcall ,endp-v ,seq-v ,st-v ,lim-v ,fe-v))
                (,fn-elt () (funcall ,elt-v ,seq-v ,st-v))
                (,fn-setelt (,val-v) (funcall ,setelt-v ,val-v ,seq-v ,st-v))
                (,fn-index () (funcall ,idx-v ,seq-v ,st-v))
                (,fn-copy () (funcall ,copy-v ,seq-v ,st-v)))
           ,@body)))))

(defmacro rlisp-sequence:dosequence (spec &body body)
  (let ((var (car spec))
        (seq-form (cadr spec))
        (result-form (caddr spec))
        (seq-v (gensym "DOSEQ"))
        (len-v (gensym "LEN"))
        (idx-v (gensym "I"))
        (st-v (gensym "STATE"))
        (lim-v (gensym "LIM"))
        (fe-v (gensym "FE"))
        (step-v (gensym "STEP"))
        (endp-v (gensym "ENDP"))
        (elt-v (gensym "ELT"))
        (setelt-v (gensym "SETELT"))
        (ix-v (gensym "IX"))
        (cp-v (gensym "CP"))
        (lp-lbl (gensym "LP")))
    (multiple-value-bind (decls forms) (%split-decls-body body)
      `(let ((,seq-v ,seq-form))
         (block nil
           (cond
             ((listp ,seq-v)
              (dolist (,var ,seq-v ,result-form)
                ,@decls
                ,@forms))
             ((and (vectorp ,seq-v) (not (rlisp-sequence-impl::%clos-instance-p ,seq-v)))
              (let ((,len-v (cl:length ,seq-v))
                    (,idx-v 0)
                    (,var nil))
                ,@decls
                (tagbody
                 ,lp-lbl
                   (when (< ,idx-v ,len-v)
                     (setq ,var (aref ,seq-v ,idx-v))
                     (tagbody ,@forms)
                     (setq ,idx-v (1+ ,idx-v))
                     (go ,lp-lbl)))
                (setq ,var nil)
                ,result-form))
             (t
              (rlisp-sequence:with-sequence-iterator
                  (,st-v ,lim-v ,fe-v ,step-v ,endp-v ,elt-v ,setelt-v ,ix-v ,cp-v)
                  (,seq-v)
                (declare (ignore ,setelt-v ,ix-v ,cp-v))
                (let ((,var nil))
                  ,@decls
                  (tagbody
                   ,lp-lbl
                     (unless (funcall ,endp-v ,seq-v ,st-v ,lim-v ,fe-v)
                       (setq ,var (funcall ,elt-v ,seq-v ,st-v))
                       (tagbody ,@forms)
                       (setq ,st-v (funcall ,step-v ,seq-v ,st-v ,fe-v))
                       (go ,lp-lbl)))
                  (setq ,var nil)
                  ,result-form)))))))))

;;; ---- Core GFs: LENGTH, ELT, (SETF ELT), MAKE-SEQUENCE-LIKE, ADJUST-SEQUENCE, EMPTYP ----

(defun %ext-seq-init-gfs-1 ()
  (defgeneric rlisp-sequence:length (sequence))
(defmethod rlisp-sequence:length ((s list))
  (funcall *%prev-length* s))
(defmethod rlisp-sequence:length ((s vector))
  (funcall *%prev-length* s))
(defmethod rlisp-sequence:length ((s cl:sequence))
  (rlisp-sequence:protocol-unimplemented 'rlisp-sequence:length s))

(defgeneric rlisp-sequence:elt (sequence index))
(defmethod rlisp-sequence:elt ((s list) index)
  (funcall *%prev-elt* s index))
(defmethod rlisp-sequence:elt ((s vector) index)
  (funcall *%prev-elt* s index))
(defmethod rlisp-sequence:elt ((s cl:sequence) index)
  (declare (ignore index))
  (rlisp-sequence:protocol-unimplemented 'rlisp-sequence:elt s))

(defgeneric (setf rlisp-sequence:elt) (new-value sequence index))
(defmethod (setf rlisp-sequence:elt) (new-value (s list) index)
  (funcall *%prev-set-elt* new-value s index))
(defmethod (setf rlisp-sequence:elt) (new-value (s vector) index)
  (funcall *%prev-set-elt* new-value s index))
(defmethod (setf rlisp-sequence:elt) (new-value (s cl:sequence) index)
  (declare (ignore new-value index))
  (rlisp-sequence:protocol-unimplemented '(setf rlisp-sequence:elt) s))

(defgeneric rlisp-sequence:make-sequence-like (sequence length &key initial-element initial-contents))

(defmethod rlisp-sequence:make-sequence-like
    ((s list) len &key (initial-element nil iep) (initial-contents nil icp))
  (declare (ignore s))
  (when (and iep icp)
    (error "make-sequence-like: cannot supply both :initial-element and :initial-contents"))
  (if icp
      (let ((acc nil)
            (cnt 0))
        (rlisp-sequence:dosequence (x initial-contents)
          (push x acc)
          (setq cnt (1+ cnt)))
        (unless (= cnt len)
          (error "make-sequence-like: :initial-contents length mismatch"))
        (nreverse acc))
      (make-list len :initial-element initial-element))))

(defun %alloc-vector-like (et len iep initial-element)
  (if (eq et 'character)
      (if iep
          (make-string len :initial-element initial-element)
          (make-string len))
      (if iep
          (make-array len :element-type et :initial-element initial-element)
          (make-array len :element-type et))))

(defun %ext-seq-init-gfs-2 ()
  (defmethod rlisp-sequence:make-sequence-like
      ((s vector) len &key (initial-element nil iep) (initial-contents nil icp))
  (when (and iep icp)
    (error "make-sequence-like: cannot supply both :initial-element and :initial-contents"))
  (let ((et (array-element-type s)))
    (cond
      (icp
       (let ((out (%alloc-vector-like et len nil nil))
             (i 0))
         (rlisp-sequence:dosequence (x initial-contents)
           (when (< i len)
             (setf (aref out i) x))
           (setq i (1+ i)))
         (unless (= i len)
           (error "make-sequence-like: :initial-contents length mismatch"))
         out))
      (t
       (%alloc-vector-like et len iep initial-element)))))

(defmethod rlisp-sequence:make-sequence-like
    ((s cl:sequence) len &key initial-element initial-contents)
  (declare (ignore len initial-element initial-contents))
  (rlisp-sequence:protocol-unimplemented 'rlisp-sequence:make-sequence-like s))

(defgeneric rlisp-sequence:adjust-sequence (sequence length &key initial-element initial-contents))

(defmethod rlisp-sequence:adjust-sequence
    ((s list) len &key (initial-element nil iep) (initial-contents nil icp))
  (when (and iep icp)
    (error "adjust-sequence: cannot supply both :initial-element and :initial-contents"))
  (cond
    (icp
     (let ((acc nil) (cnt 0))
       (rlisp-sequence:dosequence (x initial-contents)
         (push x acc)
         (setq cnt (1+ cnt)))
       (unless (= cnt len)
         (error "adjust-sequence: :initial-contents length mismatch"))
       (nreverse acc)))
    ((= len 0) nil)
    (t
     (let ((cur s)
           (acc nil)
           (i 0))
       (tagbody
        lp
          (when (< i len)
            (if (consp cur)
                (progn
                  (push (car cur) acc)
                  (setq cur (cdr cur)))
                (push initial-element acc))
            (setq i (1+ i))
            (go lp)))
       (nreverse acc)))))

(defmethod rlisp-sequence:adjust-sequence
    ((s vector) len &key (initial-element nil iep) (initial-contents nil icp))
  (when (and iep icp)
    (error "adjust-sequence: cannot supply both :initial-element and :initial-contents"))
  (let ((et (array-element-type s)))
    (cond
      (icp
       (let ((out (%alloc-vector-like et len nil nil))
             (i 0))
         (rlisp-sequence:dosequence (x initial-contents)
           (when (< i len)
             (setf (aref out i) x))
           (setq i (1+ i)))
         (unless (= i len)
           (error "adjust-sequence: :initial-contents length mismatch"))
         out))
      (t
       (let* ((old-len (funcall *%prev-length* s))
              (copy-n (min len old-len))
              (out (%alloc-vector-like et len iep initial-element))
              (i 0))
         (tagbody
          lp
            (when (< i copy-n)
              (setf (aref out i) (aref s i))
              (setq i (1+ i))
              (go lp)))
         out)))))

(defmethod rlisp-sequence:adjust-sequence
    ((s cl:sequence) len &key initial-element initial-contents)
  (declare (ignore len initial-element initial-contents))
  (rlisp-sequence:protocol-unimplemented 'rlisp-sequence:adjust-sequence s))

(defgeneric rlisp-sequence:emptyp (sequence))
(defmethod rlisp-sequence:emptyp ((s list))
  (null s))
(defmethod rlisp-sequence:emptyp ((s vector))
  (zerop (funcall *%prev-length* s)))
(defmethod rlisp-sequence:emptyp ((s cl:sequence))
  (rlisp-sequence:with-sequence-iterator (state limit from-end step endp elt setelt index copy) (s)
    (declare (ignore step elt setelt index copy))
    (funcall endp s state limit from-end)))

;;; ---- Iterator Protocol GFs & Default Methods ----

(defgeneric rlisp-sequence:iterator-step (sequence iterator from-end))
(defgeneric rlisp-sequence:iterator-endp (sequence iterator limit from-end))
(defgeneric rlisp-sequence:iterator-element (sequence iterator))
(defgeneric (setf rlisp-sequence:iterator-element) (new-value sequence iterator))
(defgeneric rlisp-sequence:iterator-index (sequence iterator))
(defgeneric rlisp-sequence:iterator-copy (sequence iterator))

(defmethod rlisp-sequence:iterator-step ((s cl:sequence) iterator from-end)
  (declare (ignore s))
  (if from-end (1- iterator) (1+ iterator)))

(defmethod rlisp-sequence:iterator-endp ((s cl:sequence) iterator limit from-end)
  (declare (ignore s))
  (if from-end (<= iterator limit) (>= iterator limit)))

(defmethod rlisp-sequence:iterator-element ((s cl:sequence) iterator)
  (rlisp-sequence:elt s iterator))

(defmethod (setf rlisp-sequence:iterator-element) (new-value (s cl:sequence) iterator)
  (funcall #'(setf rlisp-sequence:elt) new-value s iterator))

(defmethod rlisp-sequence:iterator-index ((s cl:sequence) iterator)
  (declare (ignore s))
  iterator)

(defmethod rlisp-sequence:iterator-copy ((s cl:sequence) iterator)
  (declare (ignore s))
  iterator)

(defgeneric rlisp-sequence:make-simple-sequence-iterator
    (sequence &key from-end start end))

(defmethod rlisp-sequence:make-simple-sequence-iterator
    ((s cl:sequence) &key from-end (start 0) end)
  (let* ((len (rlisp-sequence:length s))
         (st (or start 0))
         (en (or end len)))
    (unless (and (integerp st) (>= st 0) (integerp en) (<= en len) (<= st en))
      (error "make-simple-sequence-iterator: invalid :start/:end bounds"))
    (values (if from-end (1- en) st)
            (if from-end (1- st) en)
            (if from-end t nil)
            #'rlisp-sequence:iterator-step
            #'rlisp-sequence:iterator-endp
            #'rlisp-sequence:iterator-element
            #'(setf rlisp-sequence:iterator-element)
            #'rlisp-sequence:iterator-index
            #'rlisp-sequence:iterator-copy)))

(defgeneric rlisp-sequence:make-sequence-iterator
    (sequence &key from-end start end))

(defmethod rlisp-sequence:make-sequence-iterator
    ((s list) &key from-end (start 0) end)
  (let* ((len (%proper-list-len s "make-sequence-iterator"))
         (st (or start 0))
         (en (or end len)))
    (unless (and (integerp st) (>= st 0) (integerp en) (<= en len) (<= st en))
      (error "make-sequence-iterator: invalid :start/:end bounds"))
    (if from-end
        (let ((cells nil)
              (cur (nthcdr st s))
              (i st))
          (tagbody
           lp
             (when (< i en)
               (push (cons i cur) cells)
               (setq cur (cdr cur))
               (setq i (1+ i))
               (go lp)))
          (values cells
                  nil
                  t
                  (lambda (seq it fe) (declare (ignore seq fe)) (cdr it))
                  (lambda (seq it lim fe) (declare (ignore seq lim fe)) (null it))
                  (lambda (seq it) (declare (ignore seq)) (car (cdar it)))
                  (lambda (val seq it) (declare (ignore seq)) (rplaca (cdar it) val) val)
                  (lambda (seq it) (declare (ignore seq)) (caar it))
                  (lambda (seq it) (declare (ignore seq)) it)))
        (values (cons st (nthcdr st s))
                en
                nil
                (lambda (seq it fe) (declare (ignore seq fe)) (cons (1+ (car it)) (cddr it)))
                (lambda (seq it lim fe) (declare (ignore seq fe)) (>= (car it) lim))
                (lambda (seq it) (declare (ignore seq)) (cadr it))
                (lambda (val seq it) (declare (ignore seq)) (rplaca (cdr it) val) val)
                (lambda (seq it) (declare (ignore seq)) (car it))
                (lambda (seq it) (declare (ignore seq)) it)))))

(defmethod rlisp-sequence:make-sequence-iterator
    ((s vector) &key from-end (start 0) end)
  (let* ((len (funcall *%prev-length* s))
         (st (or start 0))
         (en (or end len)))
    (unless (and (integerp st) (>= st 0) (integerp en) (<= en len) (<= st en))
      (error "make-sequence-iterator: invalid :start/:end bounds"))
    (values (if from-end (1- en) st)
            (if from-end (1- st) en)
            (if from-end t nil)
            (lambda (seq it fe) (declare (ignore seq)) (if fe (1- it) (1+ it)))
            (lambda (seq it lim fe) (declare (ignore seq)) (if fe (<= it lim) (>= it lim)))
            (lambda (seq it) (aref seq it))
            (lambda (val seq it) (setf (aref seq it) val))
            (lambda (seq it) (declare (ignore seq)) it)
            (lambda (seq it) (declare (ignore seq)) it))))

(defmethod rlisp-sequence:make-sequence-iterator
    ((s cl:sequence) &key from-end (start 0) end)
  (rlisp-sequence:make-simple-sequence-iterator s :from-end from-end :start start :end end)))

;;; ---- Iterator Snapshot & Cursor Helpers ----

(defun %collect-seq-elements (seq &key (start 0) end from-end)
  (let ((acc nil))
    (rlisp-sequence:with-sequence-iterator
        (st lim fe step endp elt setelt idx cp)
        (seq :start start :end end :from-end from-end)
      (declare (ignore setelt idx cp))
      (tagbody
       lp
         (unless (funcall endp seq st lim fe)
           (push (funcall elt seq st) acc)
           (setq st (funcall step seq st fe))
           (go lp))))
    (nreverse acc)))

(defun %collect-seq-vector (seq)
  (let* ((items (%collect-seq-elements seq))
         (n (funcall *%prev-length* items))
         (v (make-array n))
         (cur items)
         (i 0))
    (tagbody
     lp
       (when (< i n)
         (setf (svref v i) (car cur))
         (setq cur (cdr cur))
         (setq i (1+ i))
         (go lp)))
    v))

(defun %merge-sorted-lists (l1 l2 pred kf)
  (let ((head (cons nil nil))
        (tail nil))
    (setq tail head)
    (tagbody
     lp
       (cond
         ((null l1) (rplacd tail l2) (go done))
         ((null l2) (rplacd tail l1) (go done))
         (t
          (let* ((a (car l1))
                 (b (car l2))
                 (ka (if kf (funcall kf a) a))
                 (kb (if kf (funcall kf b) b)))
            (if (funcall pred kb ka)
                (progn
                  (rplacd tail l2)
                  (setq tail l2)
                  (setq l2 (cdr l2)))
                (progn
                  (rplacd tail l1)
                  (setq tail l1)
                  (setq l1 (cdr l1))))
            (go lp))))
     done)
    (cdr head)))

(defun %stable-sort-list (lst pred kf)
  (labels ((split-merge (xs n)
             (cond
               ((<= n 0) nil)
               ((= n 1) (let ((cell xs)) (rplacd cell nil) cell))
               (t
                (let* ((half (truncate n 2))
                       (mid-prev (nthcdr (1- half) xs))
                       (right (cdr mid-prev)))
                  (rplacd mid-prev nil)
                  (%merge-sorted-lists (split-merge xs half)
                                       (split-merge right (- n half))
                                       pred kf))))))
    (if (null lst)
        nil
        (split-merge lst (%proper-list-len lst "sort")))))

;;; ---- Sequence Operation Generic Functions & Default Methods ----

;;; SUBSEQ & COPY-SEQ
(defun %ext-seq-init-gfs-3 ()
  (defgeneric rlisp-sequence:subseq (sequence start &optional end))
(defmethod rlisp-sequence:subseq ((s list) start &optional end)
  (funcall *%prev-subseq* s start end))
(defmethod rlisp-sequence:subseq ((s vector) start &optional end)
  (funcall *%prev-subseq* s start end))
(defmethod rlisp-sequence:subseq ((s cl:sequence) start &optional end)
  (let ((items (%collect-seq-elements s :start start :end end)))
    (rlisp-sequence:make-sequence-like s (funcall *%prev-length* items) :initial-contents items)))

(defgeneric rlisp-sequence:copy-seq (sequence))
(defmethod rlisp-sequence:copy-seq ((s list))
  (funcall *%prev-copy-seq* s))
(defmethod rlisp-sequence:copy-seq ((s vector))
  (funcall *%prev-copy-seq* s))
(defmethod rlisp-sequence:copy-seq ((s cl:sequence))
  (rlisp-sequence:subseq s 0))

;;; FILL & REPLACE
(defgeneric rlisp-sequence:fill (sequence item &key start end))
(defmethod rlisp-sequence:fill ((s list) item &key (start 0) end)
  (funcall *%prev-fill* s item :start start :end end))
(defmethod rlisp-sequence:fill ((s vector) item &key (start 0) end)
  (funcall *%prev-fill* s item :start start :end end))
(defmethod rlisp-sequence:fill ((s cl:sequence) item &key (start 0) end)
  (rlisp-sequence:with-sequence-iterator
      (st lim fe step endp elt setelt idx cp)
      (s :start start :end end)
    (declare (ignore elt idx cp))
    (tagbody
     lp
       (unless (funcall endp s st lim fe)
         (funcall setelt item s st)
         (setq st (funcall step s st fe))
         (go lp))))
  s)

(defgeneric rlisp-sequence:replace (sequence-1 sequence-2 &key start1 end1 start2 end2))
(defmethod rlisp-sequence:replace ((s1 list) (s2 list) &key (start1 0) end1 (start2 0) end2)
  (funcall *%prev-replace* s1 s2 :start1 start1 :end1 end1 :start2 start2 :end2 end2))
(defmethod rlisp-sequence:replace ((s1 vector) (s2 vector) &key (start1 0) end1 (start2 0) end2)
  (funcall *%prev-replace* s1 s2 :start1 start1 :end1 end1 :start2 start2 :end2 end2))
(defmethod rlisp-sequence:replace ((s1 cl:sequence) (s2 cl:sequence)
                                   &key (start1 0) end1 (start2 0) end2)
  (let* ((src-items (%collect-seq-elements s2 :start start2 :end end2))
         (cur src-items))
    (rlisp-sequence:with-sequence-iterator
        (st1 lim1 fe1 step1 endp1 elt1 setelt1 idx1 cp1)
        (s1 :start start1 :end end1)
      (declare (ignore elt1 idx1 cp1))
      (tagbody
       lp
         (when (and (consp cur) (not (funcall endp1 s1 st1 lim1 fe1)))
           (funcall setelt1 (car cur) s1 st1)
           (setq cur (cdr cur))
           (setq st1 (funcall step1 s1 st1 fe1))
           (go lp)))))
  s1)

;;; REVERSE & NREVERSE
(defgeneric rlisp-sequence:reverse (sequence))
(defmethod rlisp-sequence:reverse ((s list))
  (funcall *%prev-reverse* s))
(defmethod rlisp-sequence:reverse ((s vector))
  (funcall *%prev-reverse* s))
(defmethod rlisp-sequence:reverse ((s cl:sequence))
  (let ((items (%collect-seq-elements s :from-end t)))
    (rlisp-sequence:make-sequence-like s (funcall *%prev-length* items) :initial-contents items)))

(defgeneric rlisp-sequence:nreverse (sequence))
(defmethod rlisp-sequence:nreverse ((s list))
  (funcall *%prev-nreverse* s))
(defmethod rlisp-sequence:nreverse ((s vector))
  (funcall *%prev-nreverse* s))
(defmethod rlisp-sequence:nreverse ((s cl:sequence))
  (rlisp-sequence:with-sequence-iterator
      (st-f lim-f fe-f step-f endp-f elt-f setelt-f idx-f cp-f)
      (s :from-end nil)
    (declare (ignore cp-f))
    (rlisp-sequence:with-sequence-iterator
        (st-b lim-b fe-b step-b endp-b elt-b setelt-b idx-b cp-b)
        (s :from-end t)
      (declare (ignore cp-b))
      (tagbody
       lp
         (when (and (not (funcall endp-f s st-f lim-f fe-f))
                    (not (funcall endp-b s st-b lim-b fe-b))
                    (< (funcall idx-f s st-f) (funcall idx-b s st-b)))
           (let ((tmp (funcall elt-f s st-f)))
             (funcall setelt-f (funcall elt-b s st-b) s st-f)
             (funcall setelt-b tmp s st-b))
           (setq st-f (funcall step-f s st-f fe-f))
           (setq st-b (funcall step-b s st-b fe-b))
           (go lp)))))
  s)

;;; REDUCE
(defgeneric rlisp-sequence:reduce (function sequence &key key from-end start end initial-value))
(defmethod rlisp-sequence:reduce
    (function (s list) &key key from-end (start 0) end (initial-value nil ivp))
  (if ivp
      (funcall *%prev-reduce* function s :key key :from-end from-end
               :start start :end end :initial-value initial-value)
      (funcall *%prev-reduce* function s :key key :from-end from-end
               :start start :end end)))
(defmethod rlisp-sequence:reduce
    (function (s vector) &key key from-end (start 0) end (initial-value nil ivp))
  (if ivp
      (funcall *%prev-reduce* function s :key key :from-end from-end
               :start start :end end :initial-value initial-value)
      (funcall *%prev-reduce* function s :key key :from-end from-end
               :start start :end end)))
(defmethod rlisp-sequence:reduce
    (function (s cl:sequence) &key key from-end (start 0) end (initial-value nil ivp))
  (let ((fn (%coerce-fn function))
        (kf (when key (%coerce-fn key))))
    (rlisp-sequence:with-sequence-iterator
        (st lim fe step endp elt setelt idx cp)
        (s :from-end from-end :start start :end end)
      (declare (ignore setelt idx cp))
      (cond
        ((funcall endp s st lim fe)
         (if ivp initial-value (funcall fn)))
        (t
         (let ((acc nil))
           (if ivp
               (setq acc initial-value)
               (let ((x (funcall elt s st)))
                 (setq acc (if kf (funcall kf x) x))
                 (setq st (funcall step s st fe))))
           (tagbody
            lp
              (unless (funcall endp s st lim fe)
                (let* ((x (funcall elt s st))
                       (kx (if kf (funcall kf x) x)))
                  (setq acc (if from-end
                                (funcall fn kx acc)
                                (funcall fn acc kx))))
                (setq st (funcall step s st fe))
                (go lp)))
           acc))))))

;;; COUNT, COUNT-IF, COUNT-IF-NOT
(defgeneric rlisp-sequence:count (item sequence &key from-end test test-not start end key))
(defmethod rlisp-sequence:count
    (item (s list) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end key)
  (if test-not-p
      (funcall *%prev-count* item s :from-end from-end :test-not test-not :start start :end end :key key)
      (funcall *%prev-count* item s :from-end from-end :test (if test-p test #'eql) :start start :end end :key key)))
(defmethod rlisp-sequence:count
    (item (s vector) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end key)
  (if test-not-p
      (funcall *%prev-count* item s :from-end from-end :test-not test-not :start start :end end :key key)
      (funcall *%prev-count* item s :from-end from-end :test (if test-p test #'eql) :start start :end end :key key)))
(defmethod rlisp-sequence:count
    (item (s cl:sequence) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end key)
  (multiple-value-bind (kf tf tnf) (%resolve-test-key test test-p test-not test-not-p key)
    (let ((cnt 0))
      (rlisp-sequence:with-sequence-iterator
          (st lim fe step endp elt setelt idx cp)
          (s :from-end from-end :start start :end end)
        (declare (ignore setelt idx cp))
        (tagbody
         lp
           (unless (funcall endp s st lim fe)
             (when (%match-item item (funcall elt s st) kf tf tnf)
               (setq cnt (1+ cnt)))
             (setq st (funcall step s st fe))
             (go lp))))
      cnt)))

(defgeneric rlisp-sequence:count-if (predicate sequence &key from-end start end key))
(defmethod rlisp-sequence:count-if (predicate (s list) &key from-end (start 0) end key)
  (funcall *%prev-count-if* predicate s :from-end from-end :start start :end end :key key))
(defmethod rlisp-sequence:count-if (predicate (s vector) &key from-end (start 0) end key)
  (funcall *%prev-count-if* predicate s :from-end from-end :start start :end end :key key))
(defmethod rlisp-sequence:count-if (predicate (s cl:sequence) &key from-end (start 0) end key)
  (let ((pf (%coerce-fn predicate))
        (kf (when key (%coerce-fn key)))
        (cnt 0))
    (rlisp-sequence:with-sequence-iterator
        (st lim fe step endp elt setelt idx cp)
        (s :from-end from-end :start start :end end)
      (declare (ignore setelt idx cp))
      (tagbody
       lp
         (unless (funcall endp s st lim fe)
           (let ((el (funcall elt s st)))
             (when (funcall pf (if kf (funcall kf el) el))
               (setq cnt (1+ cnt))))
           (setq st (funcall step s st fe))
           (go lp))))
    cnt))

(defgeneric rlisp-sequence:count-if-not (predicate sequence &key from-end start end key))
(defmethod rlisp-sequence:count-if-not (predicate (s list) &key from-end (start 0) end key)
  (funcall *%prev-count-if-not* predicate s :from-end from-end :start start :end end :key key))
(defmethod rlisp-sequence:count-if-not (predicate (s vector) &key from-end (start 0) end key)
  (funcall *%prev-count-if-not* predicate s :from-end from-end :start start :end end :key key))
(defmethod rlisp-sequence:count-if-not (predicate (s cl:sequence) &key from-end (start 0) end key)
  (let ((pf (%coerce-fn predicate))
        (kf (when key (%coerce-fn key)))
        (cnt 0))
    (rlisp-sequence:with-sequence-iterator
        (st lim fe step endp elt setelt idx cp)
        (s :from-end from-end :start start :end end)
      (declare (ignore setelt idx cp))
      (tagbody
       lp
         (unless (funcall endp s st lim fe)
           (let ((el (funcall elt s st)))
             (unless (funcall pf (if kf (funcall kf el) el))
               (setq cnt (1+ cnt))))
           (setq st (funcall step s st fe))
           (go lp))))
    cnt)))

;;; FIND, FIND-IF, FIND-IF-NOT, POSITION, POSITION-IF, POSITION-IF-NOT
(defun %iter-find-pos (match-fn seq from-end start end)
  (let ((hit nil)
        (hit-idx nil))
    (rlisp-sequence:with-sequence-iterator
        (st lim fe step endp elt setelt idx cp)
        (seq :from-end from-end :start start :end end)
      (declare (ignore setelt cp))
      (tagbody
       lp
         (unless (funcall endp seq st lim fe)
           (let ((el (funcall elt seq st)))
             (when (funcall match-fn el)
               (setq hit el)
               (setq hit-idx (funcall idx seq st))
               (go done)))
           (setq st (funcall step seq st fe))
           (go lp))
       done))
    (values hit hit-idx)))

(defun %ext-seq-init-gfs-4 ()
  (defgeneric rlisp-sequence:find (item sequence &key from-end test test-not start end key))
(defmethod rlisp-sequence:find
    (item (s list) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end key)
  (if test-not-p
      (funcall *%prev-find* item s :from-end from-end :test-not test-not :start start :end end :key key)
      (funcall *%prev-find* item s :from-end from-end :test (if test-p test #'eql) :start start :end end :key key)))
(defmethod rlisp-sequence:find
    (item (s vector) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end key)
  (if test-not-p
      (funcall *%prev-find* item s :from-end from-end :test-not test-not :start start :end end :key key)
      (funcall *%prev-find* item s :from-end from-end :test (if test-p test #'eql) :start start :end end :key key)))
(defmethod rlisp-sequence:find
    (item (s cl:sequence) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end key)
  (multiple-value-bind (kf tf tnf) (%resolve-test-key test test-p test-not test-not-p key)
    (nth-value 0 (%iter-find-pos (lambda (el) (%match-item item el kf tf tnf))
                                 s from-end start end))))

(defgeneric rlisp-sequence:find-if (predicate sequence &key from-end start end key))
(defmethod rlisp-sequence:find-if (predicate (s list) &key from-end (start 0) end key)
  (funcall *%prev-find-if* predicate s :from-end from-end :start start :end end :key key))
(defmethod rlisp-sequence:find-if (predicate (s vector) &key from-end (start 0) end key)
  (funcall *%prev-find-if* predicate s :from-end from-end :start start :end end :key key))
(defmethod rlisp-sequence:find-if (predicate (s cl:sequence) &key from-end (start 0) end key)
  (let ((pf (%coerce-fn predicate))
        (kf (when key (%coerce-fn key))))
    (nth-value 0 (%iter-find-pos (lambda (el) (funcall pf (if kf (funcall kf el) el)))
                                 s from-end start end))))

(defgeneric rlisp-sequence:find-if-not (predicate sequence &key from-end start end key))
(defmethod rlisp-sequence:find-if-not (predicate (s list) &key from-end (start 0) end key)
  (funcall *%prev-find-if-not* predicate s :from-end from-end :start start :end end :key key))
(defmethod rlisp-sequence:find-if-not (predicate (s vector) &key from-end (start 0) end key)
  (funcall *%prev-find-if-not* predicate s :from-end from-end :start start :end end :key key))
(defmethod rlisp-sequence:find-if-not (predicate (s cl:sequence) &key from-end (start 0) end key)
  (let ((pf (%coerce-fn predicate))
        (kf (when key (%coerce-fn key))))
    (nth-value 0 (%iter-find-pos (lambda (el) (not (funcall pf (if kf (funcall kf el) el))))
                                 s from-end start end))))

(defgeneric rlisp-sequence:position (item sequence &key from-end test test-not start end key))
(defmethod rlisp-sequence:position
    (item (s list) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end key)
  (if test-not-p
      (funcall *%prev-position* item s :from-end from-end :test-not test-not :start start :end end :key key)
      (funcall *%prev-position* item s :from-end from-end :test (if test-p test #'eql) :start start :end end :key key)))
(defmethod rlisp-sequence:position
    (item (s vector) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end key)
  (if test-not-p
      (funcall *%prev-position* item s :from-end from-end :test-not test-not :start start :end end :key key)
      (funcall *%prev-position* item s :from-end from-end :test (if test-p test #'eql) :start start :end end :key key)))
(defmethod rlisp-sequence:position
    (item (s cl:sequence) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end key)
  (multiple-value-bind (kf tf tnf) (%resolve-test-key test test-p test-not test-not-p key)
    (nth-value 1 (%iter-find-pos (lambda (el) (%match-item item el kf tf tnf))
                                 s from-end start end))))

(defgeneric rlisp-sequence:position-if (predicate sequence &key from-end start end key))
(defmethod rlisp-sequence:position-if (predicate (s list) &key from-end (start 0) end key)
  (funcall *%prev-position-if* predicate s :from-end from-end :start start :end end :key key))
(defmethod rlisp-sequence:position-if (predicate (s vector) &key from-end (start 0) end key)
  (funcall *%prev-position-if* predicate s :from-end from-end :start start :end end :key key))
(defmethod rlisp-sequence:position-if (predicate (s cl:sequence) &key from-end (start 0) end key)
  (let ((pf (%coerce-fn predicate))
        (kf (when key (%coerce-fn key))))
    (nth-value 1 (%iter-find-pos (lambda (el) (funcall pf (if kf (funcall kf el) el)))
                                 s from-end start end))))

(defgeneric rlisp-sequence:position-if-not (predicate sequence &key from-end start end key))
(defmethod rlisp-sequence:position-if-not (predicate (s list) &key from-end (start 0) end key)
  (funcall *%prev-position-if-not* predicate s :from-end from-end :start start :end end :key key))
(defmethod rlisp-sequence:position-if-not (predicate (s vector) &key from-end (start 0) end key)
  (funcall *%prev-position-if-not* predicate s :from-end from-end :start start :end end :key key))
(defmethod rlisp-sequence:position-if-not (predicate (s cl:sequence) &key from-end (start 0) end key)
  (let ((pf (%coerce-fn predicate))
        (kf (when key (%coerce-fn key))))
    (nth-value 1 (%iter-find-pos (lambda (el) (not (funcall pf (if kf (funcall kf el) el))))
                                 s from-end start end)))))

;;; REMOVE*, DELETE*, REMOVE-DUPLICATES, DELETE-DUPLICATES
(defun %iter-remove-core (match-fn seq start end from-end count-opt destructive-p)
  (let* ((v (%collect-seq-vector seq))
         (len (funcall *%prev-length* v))
         (s (or start 0))
         (e (or end len))
         (drop (make-array len :initial-element nil))
         (lim (if count-opt (max 0 count-opt) nil))
         (done-cnt 0))
    (unless (and (integerp s) (>= s 0) (integerp e) (<= e len) (<= s e))
      (error "remove/delete: invalid :start/:end bounds"))
    (if from-end
        (let ((i (1- e)))
          (tagbody
           lp
             (when (and (>= i s) (or (null lim) (< done-cnt lim)))
               (when (funcall match-fn (svref v i))
                 (setf (svref drop i) t)
                 (setq done-cnt (1+ done-cnt)))
               (setq i (1- i))
               (go lp))))
        (let ((i s))
          (tagbody
           lp
             (when (and (< i e) (or (null lim) (< done-cnt lim)))
               (when (funcall match-fn (svref v i))
                 (setf (svref drop i) t)
                 (setq done-cnt (1+ done-cnt)))
               (setq i (1+ i))
               (go lp)))))
    (let ((kept nil)
          (i (1- len)))
      (tagbody
       lp
         (when (>= i 0)
           (unless (svref drop i)
             (push (svref v i) kept))
           (setq i (1- i))
           (go lp)))
      (if destructive-p
          (rlisp-sequence:adjust-sequence seq (funcall *%prev-length* kept) :initial-contents kept)
          (rlisp-sequence:make-sequence-like seq (funcall *%prev-length* kept) :initial-contents kept)))))

(defun %ext-seq-init-gfs-5 ()
  (defgeneric rlisp-sequence:remove (item sequence &key from-end test test-not start end count key))
(defmethod rlisp-sequence:remove
    (item (s list) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end count key)
  (if test-not-p
      (funcall *%prev-remove* item s :from-end from-end :test-not test-not :start start :end end :count count :key key)
      (funcall *%prev-remove* item s :from-end from-end :test (if test-p test #'eql) :start start :end end :count count :key key)))
(defmethod rlisp-sequence:remove
    (item (s vector) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end count key)
  (if test-not-p
      (funcall *%prev-remove* item s :from-end from-end :test-not test-not :start start :end end :count count :key key)
      (funcall *%prev-remove* item s :from-end from-end :test (if test-p test #'eql) :start start :end end :count count :key key)))
(defmethod rlisp-sequence:remove
    (item (s cl:sequence) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end count key)
  (multiple-value-bind (kf tf tnf) (%resolve-test-key test test-p test-not test-not-p key)
    (%iter-remove-core (lambda (el) (%match-item item el kf tf tnf)) s start end from-end count nil)))

(defgeneric rlisp-sequence:remove-if (predicate sequence &key from-end start end count key))
(defmethod rlisp-sequence:remove-if (predicate (s list) &key from-end (start 0) end count key)
  (funcall *%prev-remove-if* predicate s :from-end from-end :start start :end end :count count :key key))
(defmethod rlisp-sequence:remove-if (predicate (s vector) &key from-end (start 0) end count key)
  (funcall *%prev-remove-if* predicate s :from-end from-end :start start :end end :count count :key key))
(defmethod rlisp-sequence:remove-if (predicate (s cl:sequence) &key from-end (start 0) end count key)
  (let ((pf (%coerce-fn predicate))
        (kf (when key (%coerce-fn key))))
    (%iter-remove-core (lambda (el) (funcall pf (if kf (funcall kf el) el)))
                       s start end from-end count nil)))

(defgeneric rlisp-sequence:remove-if-not (predicate sequence &key from-end start end count key))
(defmethod rlisp-sequence:remove-if-not (predicate (s list) &key from-end (start 0) end count key)
  (funcall *%prev-remove-if-not* predicate s :from-end from-end :start start :end end :count count :key key))
(defmethod rlisp-sequence:remove-if-not (predicate (s vector) &key from-end (start 0) end count key)
  (funcall *%prev-remove-if-not* predicate s :from-end from-end :start start :end end :count count :key key))
(defmethod rlisp-sequence:remove-if-not (predicate (s cl:sequence) &key from-end (start 0) end count key)
  (let ((pf (%coerce-fn predicate))
        (kf (when key (%coerce-fn key))))
    (%iter-remove-core (lambda (el) (not (funcall pf (if kf (funcall kf el) el))))
                       s start end from-end count nil)))

(defgeneric rlisp-sequence:delete (item sequence &key from-end test test-not start end count key))
(defmethod rlisp-sequence:delete
    (item (s list) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end count key)
  (if test-not-p
      (funcall *%prev-delete* item s :from-end from-end :test-not test-not :start start :end end :count count :key key)
      (funcall *%prev-delete* item s :from-end from-end :test (if test-p test #'eql) :start start :end end :count count :key key)))
(defmethod rlisp-sequence:delete
    (item (s vector) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end count key)
  (if test-not-p
      (funcall *%prev-delete* item s :from-end from-end :test-not test-not :start start :end end :count count :key key)
      (funcall *%prev-delete* item s :from-end from-end :test (if test-p test #'eql) :start start :end end :count count :key key)))
(defmethod rlisp-sequence:delete
    (item (s cl:sequence) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end count key)
  (multiple-value-bind (kf tf tnf) (%resolve-test-key test test-p test-not test-not-p key)
    (%iter-remove-core (lambda (el) (%match-item item el kf tf tnf)) s start end from-end count t)))

(defgeneric rlisp-sequence:delete-if (predicate sequence &key from-end start end count key))
(defmethod rlisp-sequence:delete-if (predicate (s list) &key from-end (start 0) end count key)
  (funcall *%prev-delete-if* predicate s :from-end from-end :start start :end end :count count :key key))
(defmethod rlisp-sequence:delete-if (predicate (s vector) &key from-end (start 0) end count key)
  (funcall *%prev-delete-if* predicate s :from-end from-end :start start :end end :count count :key key))
(defmethod rlisp-sequence:delete-if (predicate (s cl:sequence) &key from-end (start 0) end count key)
  (let ((pf (%coerce-fn predicate))
        (kf (when key (%coerce-fn key))))
    (%iter-remove-core (lambda (el) (funcall pf (if kf (funcall kf el) el)))
                       s start end from-end count t)))

(defgeneric rlisp-sequence:delete-if-not (predicate sequence &key from-end start end count key))
(defmethod rlisp-sequence:delete-if-not (predicate (s list) &key from-end (start 0) end count key)
  (funcall *%prev-delete-if-not* predicate s :from-end from-end :start start :end end :count count :key key))
(defmethod rlisp-sequence:delete-if-not (predicate (s vector) &key from-end (start 0) end count key)
  (funcall *%prev-delete-if-not* predicate s :from-end from-end :start start :end end :count count :key key))
(defmethod rlisp-sequence:delete-if-not (predicate (s cl:sequence) &key from-end (start 0) end count key)
  (let ((pf (%coerce-fn predicate))
        (kf (when key (%coerce-fn key))))
    (%iter-remove-core (lambda (el) (not (funcall pf (if kf (funcall kf el) el))))
                       s start end from-end count t))))

(defun %iter-remove-duplicates-core (seq from-end test test-p test-not test-not-p start end key destructive-p)
  (multiple-value-bind (kf tf tnf) (%resolve-test-key test test-p test-not test-not-p key)
    (let* ((v (%collect-seq-vector seq))
           (len (funcall *%prev-length* v))
           (s (or start 0))
           (e (or end len))
           (drop (make-array len :initial-element nil)))
      (unless (and (integerp s) (>= s 0) (integerp e) (<= e len) (<= s e))
        (error "remove-duplicates: invalid :start/:end bounds"))
      (if from-end
          (let ((i s))
            (tagbody
             lp-i
               (when (< i e)
                 (unless (svref drop i)
                   (let ((ki (if kf (funcall kf (svref v i)) (svref v i)))
                         (j (1+ i)))
                     (tagbody
                      lp-j
                        (when (< j e)
                          (unless (svref drop j)
                            (let ((kj (if kf (funcall kf (svref v j)) (svref v j))))
                              (when (if tnf (not (funcall tnf ki kj)) (funcall tf ki kj))
                                (setf (svref drop j) t))))
                          (setq j (1+ j))
                          (go lp-j)))))
                 (setq i (1+ i))
                 (go lp-i))))
          (let ((i s))
            (tagbody
             lp-i
               (when (< i e)
                 (let ((ki (if kf (funcall kf (svref v i)) (svref v i)))
                       (j (1+ i))
                       (dup nil))
                   (tagbody
                    lp-j
                      (when (and (not dup) (< j e))
                        (let ((kj (if kf (funcall kf (svref v j)) (svref v j))))
                          (when (if tnf (not (funcall tnf ki kj)) (funcall tf ki kj))
                            (setq dup t)))
                        (setq j (1+ j))
                        (go lp-j)))
                   (when dup (setf (svref drop i) t)))
                 (setq i (1+ i))
                 (go lp-i)))))
      (let ((kept nil)
            (i (1- len)))
        (tagbody
         lp
           (when (>= i 0)
             (unless (svref drop i)
               (push (svref v i) kept))
             (setq i (1- i))
             (go lp)))
        (if destructive-p
            (rlisp-sequence:adjust-sequence seq (funcall *%prev-length* kept) :initial-contents kept)
            (rlisp-sequence:make-sequence-like seq (funcall *%prev-length* kept) :initial-contents kept))))))

(defun %ext-seq-init-gfs-6 ()
  (defgeneric rlisp-sequence:remove-duplicates (sequence &key from-end test test-not start end key))
(defmethod rlisp-sequence:remove-duplicates
    ((s list) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end key)
  (if test-not-p
      (funcall *%prev-remove-duplicates* s :from-end from-end :test-not test-not :start start :end end :key key)
      (funcall *%prev-remove-duplicates* s :from-end from-end :test (if test-p test #'eql) :start start :end end :key key)))
(defmethod rlisp-sequence:remove-duplicates
    ((s vector) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end key)
  (if test-not-p
      (funcall *%prev-remove-duplicates* s :from-end from-end :test-not test-not :start start :end end :key key)
      (funcall *%prev-remove-duplicates* s :from-end from-end :test (if test-p test #'eql) :start start :end end :key key)))
(defmethod rlisp-sequence:remove-duplicates
    ((s cl:sequence) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end key)
  (%iter-remove-duplicates-core s from-end test test-p test-not test-not-p start end key nil))

(defgeneric rlisp-sequence:delete-duplicates (sequence &key from-end test test-not start end key))
(defmethod rlisp-sequence:delete-duplicates
    ((s list) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end key)
  (if test-not-p
      (funcall *%prev-delete-duplicates* s :from-end from-end :test-not test-not :start start :end end :key key)
      (funcall *%prev-delete-duplicates* s :from-end from-end :test (if test-p test #'eql) :start start :end end :key key)))
(defmethod rlisp-sequence:delete-duplicates
    ((s vector) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end key)
  (if test-not-p
      (funcall *%prev-delete-duplicates* s :from-end from-end :test-not test-not :start start :end end :key key)
      (funcall *%prev-delete-duplicates* s :from-end from-end :test (if test-p test #'eql) :start start :end end :key key)))
(defmethod rlisp-sequence:delete-duplicates
    ((s cl:sequence) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end key)
  (%iter-remove-duplicates-core s from-end test test-p test-not test-not-p start end key t)))

;;; SUBSTITUTE* & NSUBSTITUTE*
(defun %iter-sub-core (destructive-p newitem match-fn seq start end from-end count-opt)
  (let* ((v (%collect-seq-vector seq))
         (len (funcall *%prev-length* v))
         (s (or start 0))
         (e (or end len))
         (lim (if count-opt (max 0 count-opt) nil))
         (done-cnt 0))
    (unless (and (integerp s) (>= s 0) (integerp e) (<= e len) (<= s e))
      (error "substitute/nsubstitute: invalid :start/:end bounds"))
    (if from-end
        (let ((i (1- e)))
          (tagbody
           lp
             (when (and (>= i s) (or (null lim) (< done-cnt lim)))
               (when (funcall match-fn (svref v i))
                 (setf (svref v i) newitem)
                 (setq done-cnt (1+ done-cnt)))
               (setq i (1- i))
               (go lp))))
        (let ((i s))
          (tagbody
           lp
             (when (and (< i e) (or (null lim) (< done-cnt lim)))
               (when (funcall match-fn (svref v i))
                 (setf (svref v i) newitem)
                 (setq done-cnt (1+ done-cnt)))
               (setq i (1+ i))
               (go lp)))))
    (if destructive-p
        (progn
          (rlisp-sequence:with-sequence-iterator
              (st lim-it fe step endp elt setelt idx cp)
              (seq)
            (declare (ignore elt idx cp))
            (let ((i 0))
              (tagbody
               lp
                 (when (and (< i len) (not (funcall endp seq st lim-it fe)))
                   (funcall setelt (svref v i) seq st)
                   (setq st (funcall step seq st fe))
                   (setq i (1+ i))
                   (go lp)))))
          seq)
        (let ((items nil)
              (i (1- len)))
          (tagbody
           lp
             (when (>= i 0)
               (push (svref v i) items)
               (setq i (1- i))
               (go lp)))
          (rlisp-sequence:make-sequence-like seq len :initial-contents items)))))

(defun %ext-seq-init-gfs-7 ()
  (defgeneric rlisp-sequence:substitute
    (newitem olditem sequence &key from-end test test-not start end count key))
(defmethod rlisp-sequence:substitute
    (newitem olditem (s list) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end count key)
  (if test-not-p
      (funcall *%prev-substitute* newitem olditem s :from-end from-end :test-not test-not :start start :end end :count count :key key)
      (funcall *%prev-substitute* newitem olditem s :from-end from-end :test (if test-p test #'eql) :start start :end end :count count :key key)))
(defmethod rlisp-sequence:substitute
    (newitem olditem (s vector) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end count key)
  (if test-not-p
      (funcall *%prev-substitute* newitem olditem s :from-end from-end :test-not test-not :start start :end end :count count :key key)
      (funcall *%prev-substitute* newitem olditem s :from-end from-end :test (if test-p test #'eql) :start start :end end :count count :key key)))
(defmethod rlisp-sequence:substitute
    (newitem olditem (s cl:sequence) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end count key)
  (multiple-value-bind (kf tf tnf) (%resolve-test-key test test-p test-not test-not-p key)
    (%iter-sub-core nil newitem (lambda (el) (%match-item olditem el kf tf tnf))
                    s start end from-end count)))

(defgeneric rlisp-sequence:substitute-if (newitem predicate sequence &key from-end start end count key))
(defmethod rlisp-sequence:substitute-if (newitem predicate (s list) &key from-end (start 0) end count key)
  (funcall *%prev-substitute-if* newitem predicate s :from-end from-end :start start :end end :count count :key key))
(defmethod rlisp-sequence:substitute-if (newitem predicate (s vector) &key from-end (start 0) end count key)
  (funcall *%prev-substitute-if* newitem predicate s :from-end from-end :start start :end end :count count :key key))
(defmethod rlisp-sequence:substitute-if (newitem predicate (s cl:sequence) &key from-end (start 0) end count key)
  (let ((pf (%coerce-fn predicate))
        (kf (when key (%coerce-fn key))))
    (%iter-sub-core nil newitem (lambda (el) (funcall pf (if kf (funcall kf el) el)))
                    s start end from-end count)))

(defgeneric rlisp-sequence:substitute-if-not (newitem predicate sequence &key from-end start end count key))
(defmethod rlisp-sequence:substitute-if-not (newitem predicate (s list) &key from-end (start 0) end count key)
  (funcall *%prev-substitute-if-not* newitem predicate s :from-end from-end :start start :end end :count count :key key))
(defmethod rlisp-sequence:substitute-if-not (newitem predicate (s vector) &key from-end (start 0) end count key)
  (funcall *%prev-substitute-if-not* newitem predicate s :from-end from-end :start start :end end :count count :key key))
(defmethod rlisp-sequence:substitute-if-not (newitem predicate (s cl:sequence) &key from-end (start 0) end count key)
  (let ((pf (%coerce-fn predicate))
        (kf (when key (%coerce-fn key))))
    (%iter-sub-core nil newitem (lambda (el) (not (funcall pf (if kf (funcall kf el) el))))
                    s start end from-end count)))

(defgeneric rlisp-sequence:nsubstitute
    (newitem olditem sequence &key from-end test test-not start end count key))
(defmethod rlisp-sequence:nsubstitute
    (newitem olditem (s list) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end count key)
  (if test-not-p
      (funcall *%prev-nsubstitute* newitem olditem s :from-end from-end :test-not test-not :start start :end end :count count :key key)
      (funcall *%prev-nsubstitute* newitem olditem s :from-end from-end :test (if test-p test #'eql) :start start :end end :count count :key key)))
(defmethod rlisp-sequence:nsubstitute
    (newitem olditem (s vector) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end count key)
  (if test-not-p
      (funcall *%prev-nsubstitute* newitem olditem s :from-end from-end :test-not test-not :start start :end end :count count :key key)
      (funcall *%prev-nsubstitute* newitem olditem s :from-end from-end :test (if test-p test #'eql) :start start :end end :count count :key key)))
(defmethod rlisp-sequence:nsubstitute
    (newitem olditem (s cl:sequence) &key from-end (test #'eql test-p) (test-not nil test-not-p) (start 0) end count key)
  (multiple-value-bind (kf tf tnf) (%resolve-test-key test test-p test-not test-not-p key)
    (%iter-sub-core t newitem (lambda (el) (%match-item olditem el kf tf tnf))
                    s start end from-end count)))

(defgeneric rlisp-sequence:nsubstitute-if (newitem predicate sequence &key from-end start end count key))
(defmethod rlisp-sequence:nsubstitute-if (newitem predicate (s list) &key from-end (start 0) end count key)
  (funcall *%prev-nsubstitute-if* newitem predicate s :from-end from-end :start start :end end :count count :key key))
(defmethod rlisp-sequence:nsubstitute-if (newitem predicate (s vector) &key from-end (start 0) end count key)
  (funcall *%prev-nsubstitute-if* newitem predicate s :from-end from-end :start start :end end :count count :key key))
(defmethod rlisp-sequence:nsubstitute-if (newitem predicate (s cl:sequence) &key from-end (start 0) end count key)
  (let ((pf (%coerce-fn predicate))
        (kf (when key (%coerce-fn key))))
    (%iter-sub-core t newitem (lambda (el) (funcall pf (if kf (funcall kf el) el)))
                    s start end from-end count)))

(defgeneric rlisp-sequence:nsubstitute-if-not (newitem predicate sequence &key from-end start end count key))
(defmethod rlisp-sequence:nsubstitute-if-not (newitem predicate (s list) &key from-end (start 0) end count key)
  (funcall *%prev-nsubstitute-if-not* newitem predicate s :from-end from-end :start start :end end :count count :key key))
(defmethod rlisp-sequence:nsubstitute-if-not (newitem predicate (s vector) &key from-end (start 0) end count key)
  (funcall *%prev-nsubstitute-if-not* newitem predicate s :from-end from-end :start start :end end :count count :key key))
(defmethod rlisp-sequence:nsubstitute-if-not (newitem predicate (s cl:sequence) &key from-end (start 0) end count key)
  (let ((pf (%coerce-fn predicate))
        (kf (when key (%coerce-fn key))))
    (%iter-sub-core t newitem (lambda (el) (not (funcall pf (if kf (funcall kf el) el))))
                    s start end from-end count)))

;;; SORT & STABLE-SORT
(defgeneric rlisp-sequence:stable-sort (sequence predicate &key key))
(defmethod rlisp-sequence:stable-sort ((s list) predicate &key key)
  (funcall *%prev-stable-sort* s predicate :key key))
(defmethod rlisp-sequence:stable-sort ((s vector) predicate &key key)
  (funcall *%prev-stable-sort* s predicate :key key))
(defmethod rlisp-sequence:stable-sort ((s cl:sequence) predicate &key key)
  (let* ((pred (%coerce-fn predicate))
         (kf (when key (%coerce-fn key)))
         (items (%collect-seq-elements s))
         (sorted (%stable-sort-list items pred kf))
         (cur sorted))
    (rlisp-sequence:with-sequence-iterator
        (st lim fe step endp elt setelt idx cp)
        (s)
      (declare (ignore elt idx cp))
      (tagbody
       lp
         (when (and (consp cur) (not (funcall endp s st lim fe)))
           (funcall setelt (car cur) s st)
           (setq cur (cdr cur))
           (setq st (funcall step s st fe))
           (go lp))))
    s))

(defgeneric rlisp-sequence:sort (sequence predicate &key key))
(defmethod rlisp-sequence:sort ((s list) predicate &key key)
  (funcall *%prev-sort* s predicate :key key))
(defmethod rlisp-sequence:sort ((s vector) predicate &key key)
  (funcall *%prev-sort* s predicate :key key))
(defmethod rlisp-sequence:sort ((s cl:sequence) predicate &key key)
  (rlisp-sequence:stable-sort s predicate :key key))

;;; SEARCH & MISMATCH
(defgeneric rlisp-sequence:search
    (sequence-1 sequence-2 &key from-end test test-not key start1 end1 start2 end2))
(defmethod rlisp-sequence:search
    ((s1 list) (s2 list) &key from-end (test #'eql test-p) (test-not nil test-not-p)
                              key (start1 0) end1 (start2 0) end2)
  (if test-not-p
      (funcall *%prev-search* s1 s2 :from-end from-end :test-not test-not :key key
               :start1 start1 :end1 end1 :start2 start2 :end2 end2)
      (funcall *%prev-search* s1 s2 :from-end from-end :test (if test-p test #'eql) :key key
               :start1 start1 :end1 end1 :start2 start2 :end2 end2)))
(defmethod rlisp-sequence:search
    ((s1 vector) (s2 vector) &key from-end (test #'eql test-p) (test-not nil test-not-p)
                                  key (start1 0) end1 (start2 0) end2)
  (if test-not-p
      (funcall *%prev-search* s1 s2 :from-end from-end :test-not test-not :key key
               :start1 start1 :end1 end1 :start2 start2 :end2 end2)
      (funcall *%prev-search* s1 s2 :from-end from-end :test (if test-p test #'eql) :key key
               :start1 start1 :end1 end1 :start2 start2 :end2 end2)))
(defmethod rlisp-sequence:search
    ((s1 cl:sequence) (s2 cl:sequence) &key from-end (test #'eql test-p) (test-not nil test-not-p)
                                            key (start1 0) end1 (start2 0) end2)
  (multiple-value-bind (kf tf tnf) (%resolve-test-key test test-p test-not test-not-p key)
    (let* ((items1 (%collect-seq-elements s1 :start start1 :end end1))
           (items2 (%collect-seq-elements s2 :start start2 :end end2))
           (v1 (let* ((n (funcall *%prev-length* items1))
                      (a (make-array n))
                      (cur items1) (i 0))
                 (tagbody lp (when (< i n) (setf (svref a i) (car cur)) (setq cur (cdr cur)) (setq i (1+ i)) (go lp)))
                 a))
           (v2 (let* ((n (funcall *%prev-length* items2))
                      (a (make-array n))
                      (cur items2) (i 0))
                 (tagbody lp (when (< i n) (setf (svref a i) (car cur)) (setq cur (cdr cur)) (setq i (1+ i)) (go lp)))
                 a))
           (len1 (funcall *%prev-length* v1))
           (len2 (funcall *%prev-length* v2))
           (s2-base (or start2 0))
           (e2-val (+ s2-base len2)))
      (cond
        ((= len1 0) (if from-end e2-val s2-base))
        ((> len1 len2) nil)
        (t
         (let ((max-off (- len2 len1)))
           (labels ((matches-at (off)
                      (let ((j 0) (ok t))
                        (tagbody
                         lp
                           (when (and ok (< j len1))
                             (unless (%match-pair (svref v1 j) (svref v2 (+ off j)) kf tf tnf)
                               (setq ok nil))
                             (setq j (1+ j))
                             (go lp)))
                        ok)))
             (if from-end
                 (let ((off max-off) (res nil))
                   (tagbody
                    lp
                      (when (>= off 0)
                        (when (matches-at off)
                          (setq res (+ s2-base off))
                          (go done))
                        (setq off (1- off))
                        (go lp))
                    done)
                   res)
                 (let ((off 0) (res nil))
                   (tagbody
                    lp
                      (when (<= off max-off)
                        (when (matches-at off)
                          (setq res (+ s2-base off))
                          (go done))
                        (setq off (1+ off))
                        (go lp))
                    done)
                   res)))))))))

(defgeneric rlisp-sequence:mismatch
    (sequence-1 sequence-2 &key from-end test test-not key start1 end1 start2 end2))
(defmethod rlisp-sequence:mismatch
    ((s1 list) (s2 list) &key from-end (test #'eql test-p) (test-not nil test-not-p)
                              key (start1 0) end1 (start2 0) end2)
  (if test-not-p
      (funcall *%prev-mismatch* s1 s2 :from-end from-end :test-not test-not :key key
               :start1 start1 :end1 end1 :start2 start2 :end2 end2)
      (funcall *%prev-mismatch* s1 s2 :from-end from-end :test (if test-p test #'eql) :key key
               :start1 start1 :end1 end1 :start2 start2 :end2 end2)))
(defmethod rlisp-sequence:mismatch
    ((s1 vector) (s2 vector) &key from-end (test #'eql test-p) (test-not nil test-not-p)
                                  key (start1 0) end1 (start2 0) end2)
  (if test-not-p
      (funcall *%prev-mismatch* s1 s2 :from-end from-end :test-not test-not :key key
               :start1 start1 :end1 end1 :start2 start2 :end2 end2)
      (funcall *%prev-mismatch* s1 s2 :from-end from-end :test (if test-p test #'eql) :key key
               :start1 start1 :end1 end1 :start2 start2 :end2 end2)))
(defmethod rlisp-sequence:mismatch
    ((s1 cl:sequence) (s2 cl:sequence) &key from-end (test #'eql test-p) (test-not nil test-not-p)
                                            key (start1 0) end1 (start2 0) end2)
  (multiple-value-bind (kf tf tnf) (%resolve-test-key test test-p test-not test-not-p key)
    (let* ((items1 (%collect-seq-elements s1 :start start1 :end end1))
           (items2 (%collect-seq-elements s2 :start start2 :end end2))
           (v1 (let* ((n (funcall *%prev-length* items1))
                      (a (make-array n))
                      (cur items1) (i 0))
                 (tagbody lp (when (< i n) (setf (svref a i) (car cur)) (setq cur (cdr cur)) (setq i (1+ i)) (go lp)))
                 a))
           (v2 (let* ((n (funcall *%prev-length* items2))
                      (a (make-array n))
                      (cur items2) (i 0))
                 (tagbody lp (when (< i n) (setf (svref a i) (car cur)) (setq cur (cdr cur)) (setq i (1+ i)) (go lp)))
                 a))
           (len1 (funcall *%prev-length* v1))
           (len2 (funcall *%prev-length* v2))
           (s1-base (or start1 0))
           (e1-val (+ s1-base len1))
           (n (min len1 len2)))
      (if from-end
          (let ((k 1) (res nil) (hit nil))
            (tagbody
             lp
               (when (<= k n)
                 (unless (%match-pair (svref v1 (- len1 k)) (svref v2 (- len2 k)) kf tf tnf)
                   (setq res (1+ (- e1-val k)))
                   (setq hit t)
                   (go done))
                 (setq k (1+ k))
                 (go lp))
             done)
            (if hit res (if (= len1 len2) nil (- e1-val n))))
          (let ((i 0) (res nil) (hit nil))
            (tagbody
             lp
               (when (< i n)
                 (unless (%match-pair (svref v1 i) (svref v2 i) kf tf tnf)
                   (setq res (+ s1-base i))
                   (setq hit t)
                   (go done))
                 (setq i (1+ i))
                 (go lp))
             done)
            (if hit res (if (= len1 len2) nil (+ s1-base n)))))))))

;;; MAP, MAP-INTO, CONCATENATE, MERGE
(defun %iter-map-collect (fn sequences)
  ;; Iterates all sequences via make-sequence-iterator in lockstep, collecting results.
  (let ((iters nil))
    (dolist (seq sequences)
      (multiple-value-bind (st lim fe step endp elt setelt idx cp)
          (rlisp-sequence:make-sequence-iterator seq)
        (declare (ignore setelt idx cp))
        (push (vector seq st lim fe step endp elt) iters)))
    (setq iters (nreverse iters))
    (let ((acc nil))
      (tagbody
       lp
         (let ((any-end nil))
           (dolist (it iters)
             (when (funcall (svref it 5) (svref it 0) (svref it 1) (svref it 2) (svref it 3))
               (setq any-end t)
               (return)))
           (unless any-end
             (let ((args nil))
               (dolist (it iters)
                 (push (funcall (svref it 6) (svref it 0) (svref it 1)) args)
                 (setf (svref it 1)
                       (funcall (svref it 4) (svref it 0) (svref it 1) (svref it 3))))
               (push (apply fn (nreverse args)) acc))
             (go lp))))
      (nreverse acc))))

(defun %ext-seq-init-gfs-8 ()
  (defgeneric rlisp-sequence:map (result-prototype function first-sequence &rest more-sequences))
(defmethod rlisp-sequence:map ((proto cl:sequence) function first-sequence &rest more-sequences)
  (let* ((fn (%coerce-fn function))
         (mapped (%iter-map-collect fn (cons first-sequence more-sequences))))
    (rlisp-sequence:make-sequence-like proto (funcall *%prev-length* mapped) :initial-contents mapped)))

(defgeneric rlisp-sequence:map-into (result-sequence function &rest sequences))
(defmethod rlisp-sequence:map-into ((dst list) function &rest sequences)
  (if (%any-ext-seq-p sequences)
      (let* ((fn (%coerce-fn function))
             (mapped (%iter-map-collect fn sequences))
             (cur dst)
             (m mapped))
        (tagbody
         lp
           (when (and (consp cur) (consp m))
             (rplaca cur (car m))
             (setq cur (cdr cur))
             (setq m (cdr m))
             (go lp)))
        dst)
      (apply *%prev-map-into* dst function sequences)))
(defmethod rlisp-sequence:map-into ((dst vector) function &rest sequences)
  (if (%any-ext-seq-p sequences)
      (let* ((fn (%coerce-fn function))
             (mapped (%iter-map-collect fn sequences))
             (has-fp (array-has-fill-pointer-p dst))
             (cap (if has-fp (array-total-size dst) (funcall *%prev-length* dst)))
             (m mapped)
             (i 0))
        (tagbody
         lp
           (when (and (< i cap) (consp m))
             (setf (aref dst i) (car m))
             (setq m (cdr m))
             (setq i (1+ i))
             (go lp)))
        (when has-fp
          (setf (fill-pointer dst) i))
        dst)
      (apply *%prev-map-into* dst function sequences)))
(defmethod rlisp-sequence:map-into ((dst cl:sequence) function &rest sequences)
  (let* ((fn (%coerce-fn function))
         (mapped (%iter-map-collect fn sequences))
         (m mapped))
    (rlisp-sequence:with-sequence-iterator
        (st lim fe step endp elt setelt idx cp)
        (dst)
      (declare (ignore elt idx cp))
      (tagbody
       lp
         (when (and (consp m) (not (funcall endp dst st lim fe)))
           (funcall setelt (car m) dst st)
           (setq m (cdr m))
           (setq st (funcall step dst st fe))
           (go lp))))
    dst))

(defgeneric rlisp-sequence:concatenate (result-prototype &rest sequences))
(defmethod rlisp-sequence:concatenate ((proto cl:sequence) &rest sequences)
  (let ((acc nil))
    (dolist (seq sequences)
      (rlisp-sequence:dosequence (x seq)
        (push x acc)))
    (let ((items (nreverse acc)))
      (rlisp-sequence:make-sequence-like proto (funcall *%prev-length* items) :initial-contents items))))

(defgeneric rlisp-sequence:merge (result-prototype sequence-1 sequence-2 predicate &key key))
(defmethod rlisp-sequence:merge ((proto cl:sequence) sequence-1 sequence-2 predicate &key key)
  (let* ((pred (%coerce-fn predicate))
         (kf (when key (%coerce-fn key)))
         (l1 (%collect-seq-elements sequence-1))
         (l2 (%collect-seq-elements sequence-2))
         (merged (%merge-sorted-lists l1 l2 pred kf)))
    (rlisp-sequence:make-sequence-like proto (funcall *%prev-length* merged) :initial-contents merged))))

;;; ---- Populate cl::*%sequence-dispatch-hook* ----

(setq cl::*%sequence-dispatch-hook*
      (lambda (op args)
        (case op
          (length (rlisp-sequence:length (car args)))
          (elt (rlisp-sequence:elt (car args) (cadr args)))
          (set-elt (funcall #'(setf rlisp-sequence:elt) (car args) (cadr args) (caddr args)))
          (from-list
           (let ((target (car args))
                 (items (cadr args)))
             (if (%ext-seq-p target)
                 (rlisp-sequence:make-sequence-like target (funcall *%prev-length* items)
                                                    :initial-contents items)
                 (let ((ext-cls (%ext-seq-class-of-type target)))
                   (if ext-cls
                       (rlisp-sequence:make-sequence-like
                        (%seq-class-prototype ext-cls)
                        (funcall *%prev-length* items)
                        :initial-contents items)
                       (error "from-list: expected extensible sequence type"))))))
          (from-vector
           (let* ((target (car args))
                  (v (cadr args))
                  (n (funcall *%prev-length* v))
                  (items nil)
                  (i (1- n)))
             (tagbody lp (when (>= i 0) (push (svref v i) items) (setq i (1- i)) (go lp)))
             (rlisp-sequence:make-sequence-like target n :initial-contents items)))
          (subseq (rlisp-sequence:subseq (car args) (cadr args) (caddr args)))
          (copy-seq (rlisp-sequence:copy-seq (car args)))
          (reverse (rlisp-sequence:reverse (car args)))
          (nreverse (rlisp-sequence:nreverse (car args)))
          (make-sequence
           (let* ((rtype (nth 0 args))
                  (sz (nth 1 args))
                  (init-el (nth 2 args))
                  (init-el-p (nth 3 args))
                  (ext-cls (%ext-seq-class-of-type rtype)))
             (unless ext-cls
               (error "make-sequence: invalid sequence result-type"))
             (let ((proto (%seq-class-prototype ext-cls)))
               (if init-el-p
                   (rlisp-sequence:make-sequence-like proto sz :initial-element init-el)
                   (rlisp-sequence:make-sequence-like proto sz)))))
          (concatenate
           (let* ((rtype (car args))
                  (seqs (cdr args))
                  (ext-cls (%ext-seq-class-of-type rtype)))
             (unless ext-cls
               (error "concatenate: invalid sequence result-type"))
             (apply #'rlisp-sequence:concatenate (%seq-class-prototype ext-cls) seqs)))
          (map-into
           (apply #'rlisp-sequence:map-into args))
          (stable-sort
           (rlisp-sequence:stable-sort (car args) (cadr args) :key (caddr args)))
          (count (apply #'cl:count args))
          (count-if (apply #'cl:count-if args))
          (count-if-not (apply #'cl:count-if-not args))
          (find (apply #'cl:find args))
          (find-if (apply #'cl:find-if args))
          (find-if-not (apply #'cl:find-if-not args))
          (position (apply #'cl:position args))
          (position-if (apply #'cl:position-if args))
          (position-if-not (apply #'cl:position-if-not args))
          (reduce (apply #'cl:reduce args))
          (search (apply #'cl:search args))
          (mismatch (apply #'cl:mismatch args))
          (replace (apply #'cl:replace args))
          (fill (apply #'cl:fill args))
          (substitute (apply #'cl:substitute args))
          (substitute-if (apply #'cl:substitute-if args))
          (substitute-if-not (apply #'cl:substitute-if-not args))
          (nsubstitute (apply #'cl:nsubstitute args))
          (nsubstitute-if (apply #'cl:nsubstitute-if args))
          (nsubstitute-if-not (apply #'cl:nsubstitute-if-not args))
          (remove (apply #'cl:remove args))
          (remove-if (apply #'cl:remove-if args))
          (remove-if-not (apply #'cl:remove-if-not args))
          (delete (apply #'cl:delete args))
          (delete-if (apply #'cl:delete-if args))
          (delete-if-not (apply #'cl:delete-if-not args))
          (remove-duplicates (apply #'cl:remove-duplicates args))
          (delete-duplicates (apply #'cl:delete-duplicates args))
          (sort (apply #'cl:sort args))
          (merge (apply #'cl:merge args))
          (map (apply #'cl:map args))
          (every (apply #'cl:every args))
          (some (apply #'cl:some args))
          (notevery (apply #'cl:notevery args))
          (notany (apply #'cl:notany args))
          (otherwise
           (error (concatenate 'string (symbol-name op) ": unsupported extensible sequence op"))))))

;;; ---- Wrap CL Sequence Functions to Dispatch Extensible Sequences ----

(declaim (notinline
           cl:length cl:elt cl:subseq cl:copy-seq cl:reverse cl:nreverse
           cl:make-sequence cl:concatenate cl:map cl:map-into cl:reduce
           cl:count cl:count-if cl:count-if-not
           cl:find cl:find-if cl:find-if-not
           cl:position cl:position-if cl:position-if-not
           cl:search cl:mismatch cl:replace cl:fill
           cl:substitute cl:substitute-if cl:substitute-if-not
           cl:nsubstitute cl:nsubstitute-if cl:nsubstitute-if-not
           cl:remove cl:remove-if cl:remove-if-not
           cl:delete cl:delete-if cl:delete-if-not
           cl:remove-duplicates cl:delete-duplicates
           cl:sort cl:stable-sort cl:merge
           cl:every cl:some cl:notevery cl:notany cl:coerce))

(defun cl:length (sequence)
  (if (%builtin-seq-p sequence)
      (funcall *%prev-length* sequence)
      (rlisp-sequence:length sequence)))

(defun cl:elt (sequence index)
  (if (%builtin-seq-p sequence)
      (funcall *%prev-elt* sequence index)
      (rlisp-sequence:elt sequence index)))

(defun (setf cl:elt) (new-value sequence index)
  (if (%builtin-seq-p sequence)
      (funcall *%prev-set-elt* new-value sequence index)
      (funcall #'(setf rlisp-sequence:elt) new-value sequence index)))

(defun cl:subseq (sequence start &optional end)
  (if (%builtin-seq-p sequence)
      (funcall *%prev-subseq* sequence start end)
      (rlisp-sequence:subseq sequence start end)))

(defun cl:copy-seq (sequence)
  (if (%builtin-seq-p sequence)
      (funcall *%prev-copy-seq* sequence)
      (rlisp-sequence:copy-seq sequence)))

(defun cl:reverse (sequence)
  (if (%builtin-seq-p sequence)
      (funcall *%prev-reverse* sequence)
      (rlisp-sequence:reverse sequence)))

(defun cl:nreverse (sequence)
  (if (%builtin-seq-p sequence)
      (funcall *%prev-nreverse* sequence)
      (rlisp-sequence:nreverse sequence)))

(defun cl:make-sequence (result-type size &key (initial-element nil initial-element-p))
  (let ((ext-cls (%ext-seq-class-of-type result-type)))
    (if ext-cls
        (let ((proto (%seq-class-prototype ext-cls)))
          (unless (and (integerp size) (>= size 0))
            (error "make-sequence: size must be a non-negative integer"))
          (if initial-element-p
              (rlisp-sequence:make-sequence-like proto size :initial-element initial-element)
              (rlisp-sequence:make-sequence-like proto size)))
        (if initial-element-p
            (funcall *%prev-make-sequence* result-type size :initial-element initial-element)
            (funcall *%prev-make-sequence* result-type size)))))

(defun cl:concatenate (result-type &rest sequences)
  (let ((ext-cls (%ext-seq-class-of-type result-type)))
    (if (or ext-cls (%any-ext-seq-p sequences))
        (multiple-value-bind (proto is-ext) (%resolve-result-prototype result-type)
          (declare (ignore is-ext))
          (apply #'rlisp-sequence:concatenate proto sequences))
        (apply *%prev-concatenate* result-type sequences))))

(defun cl:map (result-type function first-sequence &rest more-sequences)
  (let ((all-seqs (cons first-sequence more-sequences))
        (ext-cls (when result-type (%ext-seq-class-of-type result-type))))
    (if (or ext-cls (%any-ext-seq-p all-seqs))
        (if (null result-type)
            (progn
              (%iter-map-collect (%coerce-fn function) all-seqs)
              nil)
            (multiple-value-bind (proto is-ext) (%resolve-result-prototype result-type)
              (declare (ignore is-ext))
              (apply #'rlisp-sequence:map proto function first-sequence more-sequences)))
        (apply *%prev-map* result-type function first-sequence more-sequences))))

(defun cl:map-into (result-sequence function &rest sequences)
  (if (or (%ext-seq-p result-sequence) (%any-ext-seq-p sequences))
      (apply #'rlisp-sequence:map-into result-sequence function sequences)
      (apply *%prev-map-into* result-sequence function sequences)))

(defun cl:reduce (function sequence &key key from-end (start 0) end
                                         (initial-value nil initial-value-p))
  (if (%builtin-seq-p sequence)
      (if initial-value-p
          (funcall *%prev-reduce* function sequence :key key :from-end from-end
                   :start start :end end :initial-value initial-value)
          (funcall *%prev-reduce* function sequence :key key :from-end from-end
                   :start start :end end))
      (if initial-value-p
          (rlisp-sequence:reduce function sequence :key key :from-end from-end
                                 :start start :end end :initial-value initial-value)
          (rlisp-sequence:reduce function sequence :key key :from-end from-end
                                 :start start :end end))))

(defun cl:count (item sequence &key from-end (test #'eql test-p) (test-not nil test-not-p)
                                    (start 0) end key)
  (if (%builtin-seq-p sequence)
      (if test-not-p
          (funcall *%prev-count* item sequence :from-end from-end :test-not test-not :start start :end end :key key)
          (funcall *%prev-count* item sequence :from-end from-end :test (if test-p test #'eql) :start start :end end :key key))
      (if test-not-p
          (rlisp-sequence:count item sequence :from-end from-end :test-not test-not :start start :end end :key key)
          (rlisp-sequence:count item sequence :from-end from-end :test (if test-p test #'eql) :start start :end end :key key))))

(defun cl:count-if (predicate sequence &key from-end (start 0) end key)
  (if (%builtin-seq-p sequence)
      (funcall *%prev-count-if* predicate sequence :from-end from-end :start start :end end :key key)
      (rlisp-sequence:count-if predicate sequence :from-end from-end :start start :end end :key key)))

(defun cl:count-if-not (predicate sequence &key from-end (start 0) end key)
  (if (%builtin-seq-p sequence)
      (funcall *%prev-count-if-not* predicate sequence :from-end from-end :start start :end end :key key)
      (rlisp-sequence:count-if-not predicate sequence :from-end from-end :start start :end end :key key)))

(defun cl:find (item sequence &key from-end (test #'eql test-p) (test-not nil test-not-p)
                                   (start 0) end key)
  (if (%builtin-seq-p sequence)
      (if test-not-p
          (funcall *%prev-find* item sequence :from-end from-end :test-not test-not :start start :end end :key key)
          (funcall *%prev-find* item sequence :from-end from-end :test (if test-p test #'eql) :start start :end end :key key))
      (if test-not-p
          (rlisp-sequence:find item sequence :from-end from-end :test-not test-not :start start :end end :key key)
          (rlisp-sequence:find item sequence :from-end from-end :test (if test-p test #'eql) :start start :end end :key key))))

(defun cl:find-if (predicate sequence &key from-end (start 0) end key)
  (if (%builtin-seq-p sequence)
      (funcall *%prev-find-if* predicate sequence :from-end from-end :start start :end end :key key)
      (rlisp-sequence:find-if predicate sequence :from-end from-end :start start :end end :key key)))

(defun cl:find-if-not (predicate sequence &key from-end (start 0) end key)
  (if (%builtin-seq-p sequence)
      (funcall *%prev-find-if-not* predicate sequence :from-end from-end :start start :end end :key key)
      (rlisp-sequence:find-if-not predicate sequence :from-end from-end :start start :end end :key key)))

(defun cl:position (item sequence &key from-end (test #'eql test-p) (test-not nil test-not-p)
                                       (start 0) end key)
  (if (%builtin-seq-p sequence)
      (if test-not-p
          (funcall *%prev-position* item sequence :from-end from-end :test-not test-not :start start :end end :key key)
          (funcall *%prev-position* item sequence :from-end from-end :test (if test-p test #'eql) :start start :end end :key key))
      (if test-not-p
          (rlisp-sequence:position item sequence :from-end from-end :test-not test-not :start start :end end :key key)
          (rlisp-sequence:position item sequence :from-end from-end :test (if test-p test #'eql) :start start :end end :key key))))

(defun cl:position-if (predicate sequence &key from-end (start 0) end key)
  (if (%builtin-seq-p sequence)
      (funcall *%prev-position-if* predicate sequence :from-end from-end :start start :end end :key key)
      (rlisp-sequence:position-if predicate sequence :from-end from-end :start start :end end :key key)))

(defun cl:position-if-not (predicate sequence &key from-end (start 0) end key)
  (if (%builtin-seq-p sequence)
      (funcall *%prev-position-if-not* predicate sequence :from-end from-end :start start :end end :key key)
      (rlisp-sequence:position-if-not predicate sequence :from-end from-end :start start :end end :key key)))

(defun cl:search (sequence-1 sequence-2 &key from-end (test #'eql test-p) (test-not nil test-not-p)
                                             key (start1 0) end1 (start2 0) end2)
  (if (and (%builtin-seq-p sequence-1) (%builtin-seq-p sequence-2))
      (if test-not-p
          (funcall *%prev-search* sequence-1 sequence-2 :from-end from-end :test-not test-not :key key
                   :start1 start1 :end1 end1 :start2 start2 :end2 end2)
          (funcall *%prev-search* sequence-1 sequence-2 :from-end from-end :test (if test-p test #'eql) :key key
                   :start1 start1 :end1 end1 :start2 start2 :end2 end2))
      (if test-not-p
          (rlisp-sequence:search sequence-1 sequence-2 :from-end from-end :test-not test-not :key key
                                 :start1 start1 :end1 end1 :start2 start2 :end2 end2)
          (rlisp-sequence:search sequence-1 sequence-2 :from-end from-end :test (if test-p test #'eql) :key key
                                 :start1 start1 :end1 end1 :start2 start2 :end2 end2))))

(defun cl:mismatch (sequence-1 sequence-2 &key from-end (test #'eql test-p) (test-not nil test-not-p)
                                               key (start1 0) end1 (start2 0) end2)
  (if (and (%builtin-seq-p sequence-1) (%builtin-seq-p sequence-2))
      (if test-not-p
          (funcall *%prev-mismatch* sequence-1 sequence-2 :from-end from-end :test-not test-not :key key
                   :start1 start1 :end1 end1 :start2 start2 :end2 end2)
          (funcall *%prev-mismatch* sequence-1 sequence-2 :from-end from-end :test (if test-p test #'eql) :key key
                   :start1 start1 :end1 end1 :start2 start2 :end2 end2))
      (if test-not-p
          (rlisp-sequence:mismatch sequence-1 sequence-2 :from-end from-end :test-not test-not :key key
                                   :start1 start1 :end1 end1 :start2 start2 :end2 end2)
          (rlisp-sequence:mismatch sequence-1 sequence-2 :from-end from-end :test (if test-p test #'eql) :key key
                                   :start1 start1 :end1 end1 :start2 start2 :end2 end2))))

(defun cl:replace (sequence-1 sequence-2 &key (start1 0) end1 (start2 0) end2)
  (if (and (%builtin-seq-p sequence-1) (%builtin-seq-p sequence-2))
      (funcall *%prev-replace* sequence-1 sequence-2 :start1 start1 :end1 end1 :start2 start2 :end2 end2)
      (rlisp-sequence:replace sequence-1 sequence-2 :start1 start1 :end1 end1 :start2 start2 :end2 end2)))

(defun cl:fill (sequence item &key (start 0) end)
  (if (%builtin-seq-p sequence)
      (funcall *%prev-fill* sequence item :start start :end end)
      (rlisp-sequence:fill sequence item :start start :end end)))

(defun cl:substitute (newitem olditem sequence &key from-end (test #'eql test-p) (test-not nil test-not-p)
                                                    (start 0) end count key)
  (if (%builtin-seq-p sequence)
      (if test-not-p
          (funcall *%prev-substitute* newitem olditem sequence :from-end from-end :test-not test-not
                   :start start :end end :count count :key key)
          (funcall *%prev-substitute* newitem olditem sequence :from-end from-end :test (if test-p test #'eql)
                   :start start :end end :count count :key key))
      (if test-not-p
          (rlisp-sequence:substitute newitem olditem sequence :from-end from-end :test-not test-not
                                     :start start :end end :count count :key key)
          (rlisp-sequence:substitute newitem olditem sequence :from-end from-end :test (if test-p test #'eql)
                                     :start start :end end :count count :key key))))

(defun cl:substitute-if (newitem predicate sequence &key from-end (start 0) end count key)
  (if (%builtin-seq-p sequence)
      (funcall *%prev-substitute-if* newitem predicate sequence :from-end from-end
               :start start :end end :count count :key key)
      (rlisp-sequence:substitute-if newitem predicate sequence :from-end from-end
                                    :start start :end end :count count :key key)))

(defun cl:substitute-if-not (newitem predicate sequence &key from-end (start 0) end count key)
  (if (%builtin-seq-p sequence)
      (funcall *%prev-substitute-if-not* newitem predicate sequence :from-end from-end
               :start start :end end :count count :key key)
      (rlisp-sequence:substitute-if-not newitem predicate sequence :from-end from-end
                                        :start start :end end :count count :key key)))

(defun cl:nsubstitute (newitem olditem sequence &key from-end (test #'eql test-p) (test-not nil test-not-p)
                                                     (start 0) end count key)
  (if (%builtin-seq-p sequence)
      (if test-not-p
          (funcall *%prev-nsubstitute* newitem olditem sequence :from-end from-end :test-not test-not
                   :start start :end end :count count :key key)
          (funcall *%prev-nsubstitute* newitem olditem sequence :from-end from-end :test (if test-p test #'eql)
                   :start start :end end :count count :key key))
      (if test-not-p
          (rlisp-sequence:nsubstitute newitem olditem sequence :from-end from-end :test-not test-not
                                      :start start :end end :count count :key key)
          (rlisp-sequence:nsubstitute newitem olditem sequence :from-end from-end :test (if test-p test #'eql)
                                      :start start :end end :count count :key key))))

(defun cl:nsubstitute-if (newitem predicate sequence &key from-end (start 0) end count key)
  (if (%builtin-seq-p sequence)
      (funcall *%prev-nsubstitute-if* newitem predicate sequence :from-end from-end
               :start start :end end :count count :key key)
      (rlisp-sequence:nsubstitute-if newitem predicate sequence :from-end from-end
                                     :start start :end end :count count :key key)))

(defun cl:nsubstitute-if-not (newitem predicate sequence &key from-end (start 0) end count key)
  (if (%builtin-seq-p sequence)
      (funcall *%prev-nsubstitute-if-not* newitem predicate sequence :from-end from-end
               :start start :end end :count count :key key)
      (rlisp-sequence:nsubstitute-if-not newitem predicate sequence :from-end from-end
                                         :start start :end end :count count :key key)))

(defun cl:remove (item sequence &key from-end (test #'eql test-p) (test-not nil test-not-p)
                                     (start 0) end count key)
  (if (%builtin-seq-p sequence)
      (if test-not-p
          (funcall *%prev-remove* item sequence :from-end from-end :test-not test-not
                   :start start :end end :count count :key key)
          (funcall *%prev-remove* item sequence :from-end from-end :test (if test-p test #'eql)
                   :start start :end end :count count :key key))
      (if test-not-p
          (rlisp-sequence:remove item sequence :from-end from-end :test-not test-not
                                 :start start :end end :count count :key key)
          (rlisp-sequence:remove item sequence :from-end from-end :test (if test-p test #'eql)
                                 :start start :end end :count count :key key))))

(defun cl:remove-if (predicate sequence &key from-end (start 0) end count key)
  (if (%builtin-seq-p sequence)
      (funcall *%prev-remove-if* predicate sequence :from-end from-end :start start :end end :count count :key key)
      (rlisp-sequence:remove-if predicate sequence :from-end from-end :start start :end end :count count :key key)))

(defun cl:remove-if-not (predicate sequence &key from-end (start 0) end count key)
  (if (%builtin-seq-p sequence)
      (funcall *%prev-remove-if-not* predicate sequence :from-end from-end :start start :end end :count count :key key)
      (rlisp-sequence:remove-if-not predicate sequence :from-end from-end :start start :end end :count count :key key)))

(defun cl:delete (item sequence &key from-end (test #'eql test-p) (test-not nil test-not-p)
                                     (start 0) end count key)
  (if (%builtin-seq-p sequence)
      (if test-not-p
          (funcall *%prev-delete* item sequence :from-end from-end :test-not test-not
                   :start start :end end :count count :key key)
          (funcall *%prev-delete* item sequence :from-end from-end :test (if test-p test #'eql)
                   :start start :end end :count count :key key))
      (if test-not-p
          (rlisp-sequence:delete item sequence :from-end from-end :test-not test-not
                                 :start start :end end :count count :key key)
          (rlisp-sequence:delete item sequence :from-end from-end :test (if test-p test #'eql)
                                 :start start :end end :count count :key key))))

(defun cl:delete-if (predicate sequence &key from-end (start 0) end count key)
  (if (%builtin-seq-p sequence)
      (funcall *%prev-delete-if* predicate sequence :from-end from-end :start start :end end :count count :key key)
      (rlisp-sequence:delete-if predicate sequence :from-end from-end :start start :end end :count count :key key)))

(defun cl:delete-if-not (predicate sequence &key from-end (start 0) end count key)
  (if (%builtin-seq-p sequence)
      (funcall *%prev-delete-if-not* predicate sequence :from-end from-end :start start :end end :count count :key key)
      (rlisp-sequence:delete-if-not predicate sequence :from-end from-end :start start :end end :count count :key key)))

(defun cl:remove-duplicates (sequence &key from-end (test #'eql test-p) (test-not nil test-not-p)
                                           (start 0) end key)
  (if (%builtin-seq-p sequence)
      (if test-not-p
          (funcall *%prev-remove-duplicates* sequence :from-end from-end :test-not test-not
                   :start start :end end :key key)
          (funcall *%prev-remove-duplicates* sequence :from-end from-end :test (if test-p test #'eql)
                   :start start :end end :key key))
      (if test-not-p
          (rlisp-sequence:remove-duplicates sequence :from-end from-end :test-not test-not
                                            :start start :end end :key key)
          (rlisp-sequence:remove-duplicates sequence :from-end from-end :test (if test-p test #'eql)
                                            :start start :end end :key key))))

(defun cl:delete-duplicates (sequence &key from-end (test #'eql test-p) (test-not nil test-not-p)
                                           (start 0) end key)
  (if (%builtin-seq-p sequence)
      (if test-not-p
          (funcall *%prev-delete-duplicates* sequence :from-end from-end :test-not test-not
                   :start start :end end :key key)
          (funcall *%prev-delete-duplicates* sequence :from-end from-end :test (if test-p test #'eql)
                   :start start :end end :key key))
      (if test-not-p
          (rlisp-sequence:delete-duplicates sequence :from-end from-end :test-not test-not
                                            :start start :end end :key key)
          (rlisp-sequence:delete-duplicates sequence :from-end from-end :test (if test-p test #'eql)
                                            :start start :end end :key key))))

(defun cl:sort (sequence predicate &key key)
  (if (%builtin-seq-p sequence)
      (funcall *%prev-sort* sequence predicate :key key)
      (rlisp-sequence:sort sequence predicate :key key)))

(defun cl:stable-sort (sequence predicate &key key)
  (if (%builtin-seq-p sequence)
      (funcall *%prev-stable-sort* sequence predicate :key key)
      (rlisp-sequence:stable-sort sequence predicate :key key)))

(defun cl:merge (result-type sequence-1 sequence-2 predicate &key key)
  (let ((ext-cls (%ext-seq-class-of-type result-type)))
    (if (or ext-cls (%ext-seq-p sequence-1) (%ext-seq-p sequence-2))
        (multiple-value-bind (proto is-ext) (%resolve-result-prototype result-type)
          (declare (ignore is-ext))
          (rlisp-sequence:merge proto sequence-1 sequence-2 predicate :key key))
        (funcall *%prev-merge* result-type sequence-1 sequence-2 predicate :key key))))

(defun %iter-every (pred sequences)
  (let ((iters nil)
        (fn (%coerce-fn pred))
        (ok t))
    (dolist (seq sequences)
      (multiple-value-bind (st lim fe step endp elt setelt idx cp)
          (rlisp-sequence:make-sequence-iterator seq)
        (declare (ignore setelt idx cp))
        (push (vector seq st lim fe step endp elt) iters)))
    (setq iters (nreverse iters))
    (tagbody
     lp
       (when ok
         (let ((any-end nil))
           (dolist (it iters)
             (when (funcall (svref it 5) (svref it 0) (svref it 1) (svref it 2) (svref it 3))
               (setq any-end t)
               (return)))
           (unless any-end
             (let ((args nil))
               (dolist (it iters)
                 (push (funcall (svref it 6) (svref it 0) (svref it 1)) args)
                 (setf (svref it 1)
                       (funcall (svref it 4) (svref it 0) (svref it 1) (svref it 3))))
               (if (apply fn (nreverse args))
                   (go lp)
                   (setq ok nil)))))))
    ok))

(defun %iter-some (pred sequences)
  (let ((iters nil)
        (fn (%coerce-fn pred))
        (hit nil))
    (dolist (seq sequences)
      (multiple-value-bind (st lim fe step endp elt setelt idx cp)
          (rlisp-sequence:make-sequence-iterator seq)
        (declare (ignore setelt idx cp))
        (push (vector seq st lim fe step endp elt) iters)))
    (setq iters (nreverse iters))
    (tagbody
     lp
       (when (null hit)
         (let ((any-end nil))
           (dolist (it iters)
             (when (funcall (svref it 5) (svref it 0) (svref it 1) (svref it 2) (svref it 3))
               (setq any-end t)
               (return)))
           (unless any-end
             (let ((args nil))
               (dolist (it iters)
                 (push (funcall (svref it 6) (svref it 0) (svref it 1)) args)
                 (setf (svref it 1)
                       (funcall (svref it 4) (svref it 0) (svref it 1) (svref it 3))))
               (let ((res (apply fn (nreverse args))))
                 (if res
                     (setq hit res)
                     (go lp))))))))
    hit))

(defun cl:every (predicate first-sequence &rest more-sequences)
  (let ((seqs (cons first-sequence more-sequences)))
    (if (%any-ext-seq-p seqs)
        (%iter-every predicate seqs)
        (apply *%prev-every* predicate first-sequence more-sequences))))

(defun cl:some (predicate first-sequence &rest more-sequences)
  (let ((seqs (cons first-sequence more-sequences)))
    (if (%any-ext-seq-p seqs)
        (%iter-some predicate seqs)
        (apply *%prev-some* predicate first-sequence more-sequences))))

(defun cl:notevery (predicate first-sequence &rest more-sequences)
  (not (apply #'cl:every predicate first-sequence more-sequences)))

(defun cl:notany (predicate first-sequence &rest more-sequences)
  (not (apply #'cl:some predicate first-sequence more-sequences)))

(defun cl:coerce (object result-type)
  (let ((ext-cls (%ext-seq-class-of-type result-type)))
    (cond
      (ext-cls
       (if (typep object ext-cls)
           object
           (let ((items (%collect-seq-elements object)))
             (rlisp-sequence:make-sequence-like (%seq-class-prototype ext-cls)
                                                (funcall *%prev-length* items)
                                                :initial-contents items))))
      ((%ext-seq-p object)
       (let ((items (%collect-seq-elements object)))
         (cond
           ((eq result-type 'list) items)
           ((eq result-type 'null)
            (if (null items) nil (error 'type-error :datum object :expected-type 'null)))
           ((eq result-type 'cons)
            (if (consp items) items (error 'type-error :datum object :expected-type 'cons)))
           (t (funcall *%prev-coerce* items result-type)))))
      (t
       (funcall *%prev-coerce* object result-type)))))

;;; ---- Register Updated CL Sequence Entries in *%fdef-alist* ----

(defun %ext-seq-init ()
  (unless *%seq-prototypes*
    (setq *%seq-prototypes* (make-hash-table :test #'eq)))
  (setq *%seq-class* (find-class 'cl:sequence))
  (setq *%builtin-class* (find-class 'built-in-class))
  (setq *%structure-class* (find-class 'structure-class))
  (setq *%ext-seq-initialized* t)
  (%ext-seq-init-classes)
  (%ext-seq-init-gfs-1)
  (%ext-seq-init-gfs-2)
  (%ext-seq-init-gfs-3)
  (%ext-seq-init-gfs-4)
  (%ext-seq-init-gfs-5)
  (%ext-seq-init-gfs-6)
  (%ext-seq-init-gfs-7)
  (%ext-seq-init-gfs-8))

(if (cl::%ctrl-compiled-runtime-p)
    (progn
      (setq *%ext-seq-initialized* nil)
      (cl::%register-subsys 8 #'%ext-seq-init))
    (%ext-seq-init))

(unless (cl::%ctrl-compiled-runtime-p)
  (dolist (pair
           (list (cons 'cl:length #'cl:length)
                 (cons 'cl:elt #'cl:elt)
                 (cons '(setf cl:elt) #'(setf cl:elt))
                 (cons 'cl:subseq #'cl:subseq)
                 (cons 'cl:copy-seq #'cl:copy-seq)
                 (cons 'cl:reverse #'cl:reverse)
                 (cons 'cl:nreverse #'cl:nreverse)
                 (cons 'cl:make-sequence #'cl:make-sequence)
                 (cons 'cl:concatenate #'cl:concatenate)
                 (cons 'cl:map #'cl:map)
                 (cons 'cl:map-into #'cl:map-into)
                 (cons 'cl:reduce #'cl:reduce)
                 (cons 'cl:count #'cl:count)
                 (cons 'cl:count-if #'cl:count-if)
                 (cons 'cl:count-if-not #'cl:count-if-not)
                 (cons 'cl:find #'cl:find)
                 (cons 'cl:find-if #'cl:find-if)
                 (cons 'cl:find-if-not #'cl:find-if-not)
                 (cons 'cl:position #'cl:position)
                 (cons 'cl:position-if #'cl:position-if)
                 (cons 'cl:position-if-not #'cl:position-if-not)
                 (cons 'cl:search #'cl:search)
                 (cons 'cl:mismatch #'cl:mismatch)
                 (cons 'cl:replace #'cl:replace)
                 (cons 'cl:fill #'cl:fill)
                 (cons 'cl:substitute #'cl:substitute)
                 (cons 'cl:substitute-if #'cl:substitute-if)
                 (cons 'cl:substitute-if-not #'cl:substitute-if-not)
                 (cons 'cl:nsubstitute #'cl:nsubstitute)
                 (cons 'cl:nsubstitute-if #'cl:nsubstitute-if)
                 (cons 'cl:nsubstitute-if-not #'cl:nsubstitute-if-not)
                 (cons 'cl:remove #'cl:remove)
                 (cons 'cl:remove-if #'cl:remove-if)
                 (cons 'cl:remove-if-not #'cl:remove-if-not)
                 (cons 'cl:delete #'cl:delete)
                 (cons 'cl:delete-if #'cl:delete-if)
                 (cons 'cl:delete-if-not #'cl:delete-if-not)
                 (cons 'cl:remove-duplicates #'cl:remove-duplicates)
                 (cons 'cl:delete-duplicates #'cl:delete-duplicates)
                 (cons 'cl:sort #'cl:sort)
                 (cons 'cl:stable-sort #'cl:stable-sort)
                 (cons 'cl:merge #'cl:merge)
                 (cons 'cl:every #'cl:every)
                 (cons 'cl:some #'cl:some)
                 (cons 'cl:notevery #'cl:notevery)
                 (cons 'cl:notany #'cl:notany)
                 (cons 'cl:coerce #'cl:coerce)))
    (cl::%clear-fmakunbound (car pair))
    (cl::%set-fdef-entry (car pair) (cdr pair))))

(in-package "COMMON-LISP")
