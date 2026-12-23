;;;; ANSI Common Lisp Chapter 9: Conditions and Restarts (M20).
;;;; Loaded after clos.lisp.
;;;; 100% eval-free (no EVAL, LOAD, COMPILE, COMPILE-FILE).

(in-package "COMMON-LISP")

;;; ---- Primitive captures BEFORE any notinline declamations ----

(defun %cond-prim-handler-bind (pairs thunk)
  ($handler-bind pairs thunk))

(defun %cond-prim-error (datum)
  (cl::$error datum))

(defun %cond-prim-warn (datum)
  (cl::$warn datum))

(defun %cond-prim-break ()
  (break))

(defvar *%cond-orig-stream-error-stream* (fdefinition 'stream-error-stream))
(defvar *%cond-orig-typep* (fdefinition 'typep))
(defvar *%cond-orig-subtypep* (fdefinition 'subtypep))
(defvar *%cond-orig-type-of* (fdefinition 'type-of))
(defvar *%cond-orig-class-of* (fdefinition 'class-of))
(defvar *%cond-orig-prin1* (fdefinition 'prin1))
(defvar *%cond-orig-princ* (fdefinition 'princ))
(defvar *%cond-orig-print* (fdefinition 'print))
(defvar *%cond-orig-prin1-to-string* (fdefinition 'prin1-to-string))
(defvar *%cond-orig-princ-to-string* (fdefinition 'princ-to-string))
(defvar *%cond-orig-write-to-string* (fdefinition 'write-to-string))

(declaim (notinline
           error warn break signal cerror invoke-debugger make-condition
           compute-restarts find-restart invoke-restart invoke-restart-interactively
           restart-name abort continue muffle-warning store-value use-value
           stream-error-stream unbound-slot-instance
           simple-condition-format-control simple-condition-format-arguments
           type-error-datum type-error-expected-type
           cell-error-name arithmetic-error-operation arithmetic-error-operands
           file-error-pathname package-error-package print-not-readable-object
           typep subtypep type-of class-of
           prin1 princ print prin1-to-string princ-to-string write-to-string))

;;; ---- Chapter 9 Special Variables & Runtime Hooks ----

(defvar *%cond-initialized* t)

(defun %cond-ensure-init ()
  (unless *%cond-initialized*
    (cl::%ensure-subsys 3)))

(defvar *break-on-signals* nil)
(defvar *debugger-hook* nil)
(defvar *print-escape* t)

(defvar *%handler-clusters* nil)
(defvar *%restart-clusters* nil)
(defvar *%condition-restart-assocs* nil)
(defvar *%in-debugger-invocation* nil)

;; Optional G4 SML-runtime & M30 interactive-debugger bridge hooks
(defvar *%cond-struct-type-hook* nil)
(defvar *%cond-struct-slot-hook* nil)
(defvar *%restart-p-hook* nil)
(defvar *%restart-name-hook* nil)
(defvar *%invoke-debugger-hook* nil)

;;; ---- Lightweight Format Helper (works before & after M24 FORMAT) ----

(defun %cond-format-to-stream (stream control arguments)
  (cond
    ((functionp control)
     (apply control stream arguments))
    ((stringp control)
     (if (fboundp 'format)
         (apply (fdefinition 'format) stream control arguments)
         (let ((len (length control))
               (i 0)
               (args arguments))
           (tagbody
            lp
              (when (< i len)
                (let ((ch (char control i)))
                  (if (char= ch #\~)
                      (let ((j (1+ i)))
                        ;; Skip optional numeric/comma/colon/@ prefix parameters
                        (tagbody
                         skip
                           (when (< j len)
                             (let ((c2 (char control j)))
                               (when (or (digit-char-p c2)
                                         (char= c2 #\,)
                                         (char= c2 #\:)
                                         (char= c2 #\@)
                                         (char= c2 #\+)
                                         (char= c2 #\-))
                                 (setq j (1+ j))
                                 (go skip)))))
                        (if (< j len)
                            (let ((dir (char-upcase (char control j))))
                              (case dir
                                (#\A
                                 (princ (if args (car args) nil) stream)
                                 (when args (setq args (cdr args))))
                                ((#\S #\W)
                                 (prin1 (if args (car args) nil) stream)
                                 (when args (setq args (cdr args))))
                                ((#\D #\B #\O #\X)
                                 (princ (if args (car args) nil) stream)
                                 (when args (setq args (cdr args))))
                                (#\% (terpri stream))
                                (#\& (fresh-line stream))
                                (#\~ (write-char #\~ stream))
                                (otherwise
                                 (write-char #\~ stream)
                                 (write-char (char control j) stream)))
                              (setq i (1+ j)))
                            (progn
                              (write-char ch stream)
                              (setq i (1+ i)))))
                      (progn
                        (write-char ch stream)
                        (setq i (1+ i)))))
                (go lp))))))
    (t
     (princ control stream))))

(defun %cond-format-to-string (control arguments)
  (let ((s (make-string-output-stream)))
    (%cond-format-to-stream s control arguments)
    (get-output-stream-string s)))

;;; ---- Built-in Condition Registry & Runtime Struct / VCondition Introspection ----

(defvar *%builtin-condition-names*
  '(condition
    warning style-warning
    serious-condition storage-condition error
    simple-condition simple-warning simple-error
    control-error program-error parse-error
    stream-error end-of-file reader-error
    file-error package-error print-not-readable
    cell-error unbound-variable undefined-function unbound-slot
    type-error simple-type-error
    arithmetic-error division-by-zero
    floating-point-overflow floating-point-underflow
    floating-point-inexact floating-point-invalid-operation))

(defun %find-builtin-cond-sym (nm)
  (dolist (s *%builtin-condition-names* nil)
    (when (string= (symbol-name s) nm)
      (return s))))

(defun %vcond-info (x)
  ;; Extracts (COND-TYPE-SYM . MESSAGE-STR) for ClInterp opaque VCondition values, or NIL.
  (when (and (not (rlisp-clos::%rt-instance-p x))
             (not (and (fboundp '%struct-instance-p)
                       (funcall (fdefinition '%struct-instance-p) x)))
             (not (null x))
             (not (symbolp x))
             (not (consp x))
             (not (numberp x))
             (not (characterp x))
             (not (arrayp x))
             (not (functionp x))
             (not (hash-table-p x))
             (not (pathnamep x))
             (not (streamp x))
             (not (random-state-p x)))
    (let* ((s (funcall *%cond-orig-prin1-to-string* x))
           (prefix-cl "#<COMMON-LISP:")
           (prefix-st "#<STRUCT ")
           (plen (cond
                   ((and (stringp s)
                         (>= (length s) (+ (length prefix-cl) 2))
                         (string= s prefix-cl :end1 (length prefix-cl)))
                    (length prefix-cl))
                   ((and (stringp s)
                         (>= (length s) (+ (length prefix-st) 2))
                         (string= s prefix-st :end1 (length prefix-st)))
                    (length prefix-st))
                   (t nil))))
      (when plen
        (let* ((slen (length s))
               (end-pos nil)
               (sp-pos nil)
               (i plen))
          (tagbody
           find-delim
             (when (< i slen)
               (let ((ch (char s i)))
                 (cond
                   ((char= ch #\Space)
                    (setq sp-pos i)
                    (setq end-pos i))
                   ((char= ch #\>)
                    (setq end-pos i))
                   (t
                    (setq i (1+ i))
                    (go find-delim))))))
          (when end-pos
            (let* ((nm (subseq s plen end-pos))
                   (sym (%find-builtin-cond-sym nm))
                   (msg (if (and sp-pos
                                 (> slen (+ sp-pos 3))
                                 (char= (char s (1+ sp-pos)) #\")
                                 (char= (char s (- slen 2)) #\"))
                            (subseq s (+ sp-pos 2) (- slen 2))
                            "")))
              (when sym
                (cons sym msg)))))))))

(defun %cond-runtime-type (x)
  (cond
    (*%cond-struct-type-hook*
     (or (funcall *%cond-struct-type-hook* x)
         (car (%vcond-info x))))
    (t
     (car (%vcond-info x)))))

(defun %clos-condition-p (x)
  (and (rlisp-clos::%rt-instance-p x)
       (let ((c-cls (find-class 'condition nil)))
         (and c-cls (rlisp-clos:subclassp (rlisp-clos::%rt-instance-class x) c-cls)))))

(defun %condition-p (x)
  (or (%clos-condition-p x)
      (not (null (%cond-runtime-type x)))))

;;; ---- Bootstrap Condition Class Hierarchy ----

;; Remove clos.lisp's built-in-class placeholders for condition classes so
;; condition can be established as a real instantiable standard-class hierarchy.
(defun %cond-find-initarg-value (key plist)
  (let ((cur plist)
        (found nil))
    (tagbody
     lp
       (when (consp cur)
         (unless (consp (cdr cur))
           (error 'program-error))
         (if (eq (car cur) key)
             (setq found (cons t (cadr cur)))
             (progn (setq cur (cddr cur)) (go lp)))))
    found))

(defun %cond-init-part1 ()
  (dolist (sym '(condition serious-condition error simple-error type-error
                 cell-error unbound-slot program-error control-error))
    (let ((c (find-class sym nil)))
      (when c
        (rlisp-clos::%unlink-from-superclasses c)
        (setf (find-class sym) nil))))

  (let ((cond-cls
         (rlisp-clos::%bootstrap-make-raw-class
          rlisp-clos::*%condition-class*
          'condition
          (list rlisp-clos::*%t-class*)
          :doc "Root class for all ANSI Common Lisp conditions.")))
    (rlisp-clos:finalize-inheritance cond-cls))

  (defmethod make-load-form ((object condition) &optional environment)
    (declare (ignore environment))
    (error "No MAKE-LOAD-FORM method for condition ~S" object))

  (defmethod shared-initialize ((instance condition) slot-names &rest initargs)
    (let ((cls (class-of instance)))
      (dolist (esd (rlisp-clos:class-slots cls))
        (let* ((sname (rlisp-clos:slot-definition-name esd))
               (ias (rlisp-clos:slot-definition-initargs esd))
               (matched nil)
               (cur initargs))
          (tagbody
           lp
             (when (and (null matched) (consp cur))
               (unless (consp (cdr cur))
                 (error 'program-error))
               (if (member (car cur) ias :test #'eq)
                   (setq matched (cons t (cadr cur)))
                   (progn (setq cur (cddr cur)) (go lp)))))
          (cond
            (matched
             (funcall #'(setf rlisp-clos:slot-value-using-class) (cdr matched) cls instance esd))
            ((and (or (eq slot-names t) (member sname slot-names :test #'eq))
                  (not (rlisp-clos:slot-boundp-using-class cls instance esd))
                  (rlisp-clos:slot-definition-initfunction esd))
             (funcall #'(setf rlisp-clos:slot-value-using-class)
                      (funcall (rlisp-clos:slot-definition-initfunction esd))
                      cls instance esd))))))
    instance)

  (defmethod initialize-instance ((instance condition) &rest initargs)
    (apply #'shared-initialize instance t initargs))

  (defmethod reinitialize-instance ((instance condition) &rest initargs)
    (apply #'shared-initialize instance nil initargs))

  (defmethod print-object ((object condition) stream)
    (let ((cname (class-name (class-of object))))
      (if *print-escape*
          (progn
            (write-string "#<" stream)
            (write-string (if cname (symbol-name cname) "CONDITION") stream)
            (write-string ">" stream))
          (progn
            (write-string "Condition " stream)
            (write-string (if cname (symbol-name cname) "CONDITION") stream)
            (write-string " was signaled." stream)))
      object))

  (defmethod describe-object ((object condition) stream)
    (let ((cls (class-of object)))
      (write-string "#<" stream)
      (write-string (symbol-name (or (class-name cls) 'condition)) stream)
      (write-string "> is a condition of type " stream)
      (prin1 (class-name cls) stream)
      (terpri stream)
      (dolist (esd (rlisp-clos:class-slots cls))
        (let ((snm (rlisp-clos:slot-definition-name esd)))
          (write-string "  " stream)
          (write-string (symbol-name snm) stream)
          (write-string " = " stream)
          (if (slot-boundp object snm)
              (prin1 (slot-value object snm) stream)
              (write-string "<unbound>" stream))
          (terpri stream)))
      (values))))

;;; ---- DEFINE-CONDITION Macro (CLHS §9.2) ----

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun %parse-cond-slot-spec (spec)
    (cond
      ((symbolp spec)
       (when (or (null spec) (eq spec t) (keywordp spec))
         (error "define-condition: invalid slot name"))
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
           (error "define-condition: invalid slot name"))
         (let ((cur opts))
           (tagbody
            lp
              (when (consp cur)
                (unless (consp (cdr cur))
                  (error "define-condition: odd slot option list"))
                (let ((k (car cur))
                      (v (cadr cur)))
                  (case k
                    (:reader
                     (unless (symbolp v) (error "define-condition: :reader must be symbol"))
                     (push v readers))
                    (:writer
                     (unless (or (symbolp v)
                                 (and (consp v) (eq (car v) 'setf) (consp (cdr v))
                                      (symbolp (cadr v)) (null (cddr v))))
                       (error "define-condition: invalid :writer name"))
                     (push v writers))
                    (:accessor
                     (unless (symbolp v) (error "define-condition: :accessor must be symbol"))
                     (push v readers)
                     (push (list 'setf v) writers))
                    (:initarg
                     (unless (symbolp v) (error "define-condition: :initarg must be symbol"))
                     (push v initargs))
                    (:initform
                     (when has-initform (error "define-condition: duplicate :initform"))
                     (setq has-initform t)
                     (setq initform v))
                    (:allocation
                     (when has-alloc (error "define-condition: duplicate :allocation"))
                     (unless (or (eq v ':instance) (eq v ':class))
                       (error "define-condition: invalid :allocation"))
                     (setq has-alloc t)
                     (setq alloc v))
                    (:type
                     (when has-type (error "define-condition: duplicate :type"))
                     (setq has-type t)
                     (setq ty v))
                    (:documentation
                     (when has-doc (error "define-condition: duplicate :documentation"))
                     (unless (stringp v) (error "define-condition: :documentation must be string"))
                     (setq has-doc t)
                     (setq doc v))
                    (otherwise (error "define-condition: unknown slot option"))))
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
      (t (error "define-condition: invalid slot specifier"))))

  (defun %parse-cond-options (options)
    (let ((has-doc nil) (doc nil)
          (has-dinit nil) (dinit nil)
          (has-report nil) (report nil))
      (dolist (opt options)
        (unless (consp opt)
          (error "define-condition: invalid option"))
        (case (car opt)
          (:documentation
           (when has-doc (error "define-condition: duplicate :documentation option"))
           (unless (and (consp (cdr opt)) (null (cddr opt)) (stringp (cadr opt)))
             (error "define-condition: invalid :documentation option"))
           (setq has-doc t)
           (setq doc (cadr opt)))
          (:default-initargs
           (when has-dinit (error "define-condition: duplicate :default-initargs option"))
           (setq has-dinit t)
           (let ((cur (cdr opt))
                 (pairs nil))
             (tagbody
              lp
                (when (consp cur)
                  (unless (and (consp (cdr cur)) (symbolp (car cur)))
                    (error "define-condition: malformed :default-initargs"))
                  (push (list (car cur) (cadr cur)) pairs)
                  (setq cur (cddr cur))
                  (go lp)))
             (setq dinit (nreverse pairs))))
          (:report
           (when has-report (error "define-condition: duplicate :report option"))
           (unless (and (consp (cdr opt)) (null (cddr opt)))
             (error "define-condition: invalid :report option"))
           (setq has-report t)
           (setq report (cadr opt)))
          (otherwise
           (error "define-condition: unknown option"))))
      (list has-doc doc has-dinit dinit has-report report))))

(defun %validate-condition-supers (name supers)
  (let ((cond-cls (find-class 'condition)))
    (dolist (s supers)
      (let ((c (if (symbolp s) (find-class s) s)))
        (unless (and (rlisp-clos:class-p c) (rlisp-clos:subclassp c cond-cls))
          (error "define-condition: ~S parent ~S is not a condition type" name s))))))

(defmacro define-condition (name parent-types slot-specs &rest options)
  (unless (and (symbolp name) (not (null name)) (not (eq name t)))
    (error "define-condition: condition name must be a non-boolean symbol"))
  (let* ((supers (or parent-types '(condition)))
         (parsed-slots (mapcar #'%parse-cond-slot-spec slot-specs))
         (parsed-opts (%parse-cond-options options))
         (has-doc (car parsed-opts))
         (doc (cadr parsed-opts))
         (has-dinit (caddr parsed-opts))
         (dinit (cadddr parsed-opts))
         (has-report (car (cddddr parsed-opts)))
         (report (cadr (cddddr parsed-opts)))
         (all-readers nil)
         (all-writers nil))
    (dolist (ps parsed-slots)
      (dolist (r (getf ps ':readers))
        (unless (member r all-readers :test #'eq) (push r all-readers)))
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
           (unless rlisp-clos::*%clos-gf-ready*
             (mapcar (lambda (r)
                       `(progn
                          (declaim (notinline ,r))
                          (defun ,r (object)
                            (rlisp-clos::%dispatch-reader ',r object))
                          (cl::%set-fdef-entry ',r (function ,r))))
                     all-readers)))
          (writer-defs
           (unless rlisp-clos::*%clos-gf-ready*
             (mapcar (lambda (w)
                       (if (symbolp w)
                           `(progn
                              (declaim (notinline ,w))
                              (defun ,w (new-value object)
                                (rlisp-clos::%dispatch-writer ',w new-value object))
                              (cl::%set-fdef-entry ',w (function ,w)))
                           `(progn
                              (defun ,w (new-value object)
                                (rlisp-clos::%dispatch-writer ',w new-value object))
                              (cl::%set-fdef-entry ',w (function ,w)))))
                     all-writers)))
          (report-method
           (when has-report
             (let ((c-var (gensym "COND"))
                   (s-var (gensym "STRM")))
               `(defmethod print-object ((,c-var ,name) ,s-var)
                  (if *print-escape*
                      (call-next-method)
                      (progn
                        ,(cond
                           ((stringp report)
                            `(write-string ,report ,s-var))
                           ((symbolp report)
                            `(,report ,c-var ,s-var))
                           ((and (consp report) (eq (car report) 'lambda))
                            `(funcall ,report ,c-var ,s-var))
                           (t
                            (error "define-condition: :report must be string, symbol, or lambda")))
                        ,c-var)))))))
      `(progn
         (%validate-condition-supers ',name ',supers)
         ,@reader-defs
         ,@writer-defs
         (rlisp-clos:ensure-class ',name
           :metaclass 'rlisp-clos::condition-class
           :direct-superclasses ',supers
           :direct-slots (list ,@slot-forms)
           ,@(when has-doc `(:documentation ,doc))
           ,@(when has-dinit
               `(:direct-default-initargs
                 (list ,@(mapcar (lambda (pair)
                                   `(list ',(car pair) ',(cadr pair) (lambda () ,(cadr pair))))
                                 dinit)))))
         ,@(when report-method (list report-method))
         ',name))))

;;; ---- All Standard ANSI Chapter 9 Condition Types ----

(defun %read-runtime-stream-error-stream (c)
  (let ((rty (%cond-runtime-type c)))
    (unless (and rty (subtypep rty 'stream-error))
      (error 'type-error :datum c :expected-type 'stream-error))
    (cond
      (*%cond-struct-slot-hook*
       (funcall *%cond-struct-slot-hook* c 'stream))
      (t (funcall *%cond-orig-stream-error-stream* c)))))

(defun %cond-init-part2 ()
  (define-condition warning (condition) ()
    (:documentation "Base condition class for warnings."))

(define-condition style-warning (warning) ()
  (:documentation "Condition class for style warnings."))

(define-condition serious-condition (condition) ()
  (:documentation "Base condition class for serious conditions."))

(define-condition storage-condition (serious-condition) ()
  (:documentation "Condition class for storage exhaustion conditions."))

(define-condition error (serious-condition) ()
  (:documentation "Base condition class for errors."))

(define-condition simple-condition (condition)
  ((format-control :initarg :format-control :initform nil)
   (format-arguments :initarg :format-arguments :initform nil))
  (:report (lambda (c s)
             (let ((ctrl (simple-condition-format-control c)))
               (if ctrl
                   (%cond-format-to-stream s ctrl (simple-condition-format-arguments c))
                   (progn
                     (write-string "Simple condition " s)
                     (write-string (symbol-name (class-name (class-of c))) s))))))
  (:documentation "Condition carrying a format control and arguments."))

(define-condition simple-warning (simple-condition warning) ()
  (:documentation "Warning carrying a format control and arguments."))

(define-condition simple-error (simple-condition error) ()
  (:documentation "Error carrying a format control and arguments."))

(define-condition control-error (error) ()
  (:documentation "Error in dynamic control transfer."))

(define-condition program-error (error) ()
  (:documentation "Error in program syntax or argument structure."))

(define-condition parse-error (error) ()
  (:documentation "Error while parsing."))

(define-condition stream-error (error)
  ((stream :initarg :stream :initform nil))
  (:report (lambda (c s)
             (write-string "Stream error on " s)
             (prin1 (stream-error-stream c) s)))
  (:documentation "Error associated with a stream."))

(define-condition end-of-file (stream-error) ()
  (:report (lambda (c s)
             (write-string "End of file on " s)
             (prin1 (stream-error-stream c) s)))
  (:documentation "End of file encountered on an input stream."))

(define-condition reader-error (parse-error stream-error) ()
  (:report (lambda (c s)
             (write-string "Reader error on " s)
             (prin1 (stream-error-stream c) s)))
  (:documentation "Error encountered during Lisp reading."))

(define-condition file-error (error)
  ((pathname :initarg :pathname :initform nil))
  (:report (lambda (c s)
             (write-string "File error on " s)
             (prin1 (file-error-pathname c) s)))
  (:documentation "Error associated with a file or pathname."))

(define-condition package-error (error)
  ((package :initarg :package :initform nil))
  (:report (lambda (c s)
             (write-string "Package error on " s)
             (prin1 (package-error-package c) s)))
  (:documentation "Error associated with a package operation."))

(define-condition print-not-readable (error)
  ((object :initarg :object :initform nil))
  (:report (lambda (c s)
             (write-string "Object cannot be printed readably: " s)
             (let ((*print-readably* nil))
               (prin1 (print-not-readable-object c) s))))
  (:documentation "Error signaled when an object cannot be printed readably."))

(define-condition cell-error (error)
  ((name :initarg :name :initform nil))
  (:report (lambda (c s)
             (write-string "Cell error on " s)
             (prin1 (cell-error-name c) s)))
  (:documentation "Error accessing an unbound or undefined named cell."))

(define-condition unbound-variable (cell-error) ()
  (:report (lambda (c s)
             (write-string "The variable " s)
             (prin1 (cell-error-name c) s)
             (write-string " is unbound." s)))
  (:documentation "Error referencing an unbound variable."))

(define-condition undefined-function (cell-error) ()
  (:report (lambda (c s)
             (write-string "The function " s)
             (prin1 (cell-error-name c) s)
             (write-string " is undefined." s)))
  (:documentation "Error calling an undefined function."))

(define-condition unbound-slot (cell-error)
  ((instance :initarg :instance :initform nil))
  (:report (lambda (c s)
             (write-string "The slot " s)
             (prin1 (cell-error-name c) s)
             (write-string " is unbound in " s)
             (prin1 (unbound-slot-instance c) s)))
  (:documentation "Error reading an unbound CLOS slot."))

(define-condition type-error (error)
  ((datum :initarg :datum :initform nil)
   (expected-type :initarg :expected-type :initform nil))
  (:report (lambda (c s)
             (write-string "The value " s)
             (prin1 (type-error-datum c) s)
             (write-string " is not of type " s)
             (prin1 (type-error-expected-type c) s)))
  (:documentation "Error when a datum is not of the expected type."))

(define-condition simple-type-error (simple-condition type-error) ()
  (:report (lambda (c s)
             (let ((ctrl (simple-condition-format-control c)))
               (if ctrl
                   (%cond-format-to-stream s ctrl (simple-condition-format-arguments c))
                   (progn
                     (write-string "The value " s)
                     (prin1 (type-error-datum c) s)
                     (write-string " is not of type " s)
                     (prin1 (type-error-expected-type c) s))))))
  (:documentation "Type error carrying optional simple-condition format control."))

(define-condition arithmetic-error (error)
  ((operation :initarg :operation :initform nil)
   (operands :initarg :operands :initform nil))
  (:report (lambda (c s)
             (write-string "Arithmetic error in " s)
             (prin1 (arithmetic-error-operation c) s)))
  (:documentation "Base condition class for arithmetic errors."))

(define-condition division-by-zero (arithmetic-error) ()
  (:report (lambda (c s)
             (write-string "Division by zero in " s)
             (prin1 (arithmetic-error-operation c) s)))
  (:documentation "Arithmetic error for division by zero."))

(define-condition floating-point-overflow (arithmetic-error) ()
  (:documentation "Arithmetic error for floating-point overflow."))

(define-condition floating-point-underflow (arithmetic-error) ()
  (:documentation "Arithmetic error for floating-point underflow."))

(define-condition floating-point-inexact (arithmetic-error) ()
  (:documentation "Arithmetic error for inexact floating-point result."))

(define-condition floating-point-invalid-operation (arithmetic-error) ()
  (:documentation "Arithmetic error for invalid floating-point operation."))

;;; ---- Standard Condition Readers (CLOS + Runtime Struct + VCondition) ----

(defun %cond-read-runtime-slot (c expected-type slot-sym)
  (let ((rty (%cond-runtime-type c)))
    (unless (and rty (subtypep rty expected-type))
      (error 'type-error :datum c :expected-type expected-type))
    (cond
      (*%cond-struct-slot-hook*
       (funcall *%cond-struct-slot-hook* c slot-sym))
      ((eq slot-sym 'format-control)
       (cdr (%vcond-info c)))
      ((eq slot-sym 'format-arguments)
       nil)
      (t nil))))

(defgeneric simple-condition-format-control (condition))
(defmethod simple-condition-format-control ((c simple-condition))
  (if (rlisp-clos::%rt-instance-p c)
      (slot-value c 'format-control)
      (%cond-read-runtime-slot c 'simple-condition 'format-control)))
(defmethod simple-condition-format-control ((c t))
  (%cond-read-runtime-slot c 'simple-condition 'format-control))

(defgeneric simple-condition-format-arguments (condition))
(defmethod simple-condition-format-arguments ((c simple-condition))
  (if (rlisp-clos::%rt-instance-p c)
      (slot-value c 'format-arguments)
      (%cond-read-runtime-slot c 'simple-condition 'format-arguments)))
(defmethod simple-condition-format-arguments ((c t))
  (%cond-read-runtime-slot c 'simple-condition 'format-arguments))

(defgeneric type-error-datum (condition))
(defmethod type-error-datum ((c type-error))
  (if (rlisp-clos::%rt-instance-p c)
      (slot-value c 'datum)
      (%cond-read-runtime-slot c 'type-error 'datum)))
(defmethod type-error-datum ((c t))
  (%cond-read-runtime-slot c 'type-error 'datum))

(defgeneric type-error-expected-type (condition))
(defmethod type-error-expected-type ((c type-error))
  (if (rlisp-clos::%rt-instance-p c)
      (slot-value c 'expected-type)
      (%cond-read-runtime-slot c 'type-error 'expected-type)))
(defmethod type-error-expected-type ((c t))
  (%cond-read-runtime-slot c 'type-error 'expected-type))

(defgeneric cell-error-name (condition))
(defmethod cell-error-name ((c cell-error))
  (if (rlisp-clos::%rt-instance-p c)
      (slot-value c 'name)
      (%cond-read-runtime-slot c 'cell-error 'name)))
(defmethod cell-error-name ((c t))
  (%cond-read-runtime-slot c 'cell-error 'name))

(fmakunbound 'unbound-slot-instance)
(defgeneric unbound-slot-instance (condition))
(defmethod unbound-slot-instance ((c unbound-slot))
  (if (rlisp-clos::%rt-instance-p c)
      (slot-value c 'instance)
      (%cond-read-runtime-slot c 'unbound-slot 'instance)))
(defmethod unbound-slot-instance ((c t))
  (%cond-read-runtime-slot c 'unbound-slot 'instance))

(defgeneric arithmetic-error-operation (condition))
(defmethod arithmetic-error-operation ((c arithmetic-error))
  (if (rlisp-clos::%rt-instance-p c)
      (slot-value c 'operation)
      (%cond-read-runtime-slot c 'arithmetic-error 'operation)))
(defmethod arithmetic-error-operation ((c t))
  (%cond-read-runtime-slot c 'arithmetic-error 'operation))

(defgeneric arithmetic-error-operands (condition))
(defmethod arithmetic-error-operands ((c arithmetic-error))
  (if (rlisp-clos::%rt-instance-p c)
      (slot-value c 'operands)
      (%cond-read-runtime-slot c 'arithmetic-error 'operands)))
(defmethod arithmetic-error-operands ((c t))
  (%cond-read-runtime-slot c 'arithmetic-error 'operands))

(defgeneric file-error-pathname (condition))
(defmethod file-error-pathname ((c file-error))
  (if (rlisp-clos::%rt-instance-p c)
      (slot-value c 'pathname)
      (%cond-read-runtime-slot c 'file-error 'pathname)))
(defmethod file-error-pathname ((c t))
  (%cond-read-runtime-slot c 'file-error 'pathname))

(defgeneric package-error-package (condition))
(defmethod package-error-package ((c package-error))
  (if (rlisp-clos::%rt-instance-p c)
      (slot-value c 'package)
      (%cond-read-runtime-slot c 'package-error 'package)))
(defmethod package-error-package ((c t))
  (%cond-read-runtime-slot c 'package-error 'package))

(fmakunbound 'stream-error-stream)
(defgeneric stream-error-stream (condition))
(defmethod stream-error-stream ((c stream-error))
  (if (rlisp-clos::%rt-instance-p c)
      (slot-value c 'stream)
      (%read-runtime-stream-error-stream c)))
(defmethod stream-error-stream ((c t))
  (%read-runtime-stream-error-stream c))

(unless (gethash 'print-not-readable-object rlisp-clos::*%gf-table*)
  (when (fboundp 'print-not-readable-object)
    (fmakunbound 'print-not-readable-object)))
(defgeneric print-not-readable-object (condition))
(defmethod print-not-readable-object ((c print-not-readable))
  (if (rlisp-clos::%rt-instance-p c)
      (slot-value c 'object)
      (%cond-read-runtime-slot c 'print-not-readable 'object)))
(defmethod print-not-readable-object ((c t))
  (%cond-read-runtime-slot c 'print-not-readable 'object)))

;;; ---- TYPEP / SUBTYPEP / TYPE-OF / CLASS-OF / PRINT Integration ----

(defvar *%prev-cond-class-hierarchy-hook* cl::*%class-hierarchy-hook*)
(defvar *%prev-cond-typep-ext-hook* cl::*%typep-ext-hook*)
(defvar *%prev-cond-type-of-ext-hook* cl::*%type-of-ext-hook*)

(defun %cond-class-hierarchy-hook (sym)
  (when (eq sym 'condition)
    (%cond-ensure-init)
    (return-from %cond-class-hierarchy-hook (cons ':condition nil)))
  (when (and (not *%cond-initialized*) (cl::%type-assoc-eq sym cl::*%cond-supers*))
    (%cond-ensure-init))
  (when *%cond-initialized*
    (let ((cls (find-class sym nil))
          (cond-cls (find-class 'condition nil)))
      (when (and cls cond-cls (rlisp-clos:subclassp cls cond-cls))
        (let ((supers (mapcar #'class-name (rlisp-clos:class-direct-superclasses cls))))
          (return-from %cond-class-hierarchy-hook
            (cons ':condition (or supers (list 'condition))))))))
  (when *%prev-cond-class-hierarchy-hook*
    (funcall *%prev-cond-class-hierarchy-hook* sym)))

(defun %cond-typep-ext-hook (object type-spec env)
  (let ((rty (%cond-runtime-type object)))
    (when rty
      (%cond-ensure-init)
      (let ((rcls (find-class rty nil)))
        (when rcls
          (cond
            ((rlisp-clos:class-p type-spec)
             (return-from %cond-typep-ext-hook
               (if (rlisp-clos:subclassp rcls type-spec) t nil)))
            ((symbolp type-spec)
             (let ((tcls (find-class type-spec nil)))
               (when tcls
                 (return-from %cond-typep-ext-hook
                   (if (rlisp-clos:subclassp rcls tcls) t nil)))))))))
    (when (and *%restart-p-hook* (funcall *%restart-p-hook* object))
      (%cond-ensure-init)
      (cond
        ((eq type-spec 'restart) (return-from %cond-typep-ext-hook t))
        ((eq type-spec (find-class 'restart nil)) (return-from %cond-typep-ext-hook t))
        ((eq type-spec t) (return-from %cond-typep-ext-hook t)))))
  (when *%prev-cond-typep-ext-hook*
    (funcall *%prev-cond-typep-ext-hook* object type-spec env)))

(defun %cond-type-of-ext-hook (object)
  (let ((rty (%cond-runtime-type object)))
    (when rty
      (return-from %cond-type-of-ext-hook rty)))
  (when (and *%restart-p-hook* (funcall *%restart-p-hook* object))
    (return-from %cond-type-of-ext-hook 'restart))
  (when *%prev-cond-type-of-ext-hook*
    (funcall *%prev-cond-type-of-ext-hook* object)))

(setq cl::*%class-hierarchy-hook* #'%cond-class-hierarchy-hook)
(setq cl::*%typep-ext-hook* #'%cond-typep-ext-hook)
(setq cl::*%type-of-ext-hook* #'%cond-type-of-ext-hook)

(defun class-of (object)
  (let ((rty (%cond-runtime-type object)))
    (cond
      (rty
       (%cond-ensure-init)
       (or (find-class rty nil) (find-class 'condition)))
      ((and *%restart-p-hook* (funcall *%restart-p-hook* object))
       (%cond-ensure-init)
       (find-class 'restart))
      (t (funcall *%cond-orig-class-of* object)))))

(defun typep (object type-specifier &optional environment)
  (funcall *%cond-orig-typep* object type-specifier environment))

(defun subtypep (type-1 type-2 &optional environment)
  (funcall *%cond-orig-subtypep* type-1 type-2 environment))

(defun type-of (object)
  (funcall *%cond-orig-type-of* object))

;; Ensure *print-escape* is respected for CLOS conditions and restarts.
(defun prin1 (object &optional stream)
  (if (rlisp-clos::%rt-instance-p object)
      (let ((*print-escape* t))
        (print-object object (or stream t))
        object)
      (funcall *%cond-orig-prin1* object stream)))

(defun princ (object &optional stream)
  (if (rlisp-clos::%rt-instance-p object)
      (let ((*print-escape* nil))
        (print-object object (or stream t))
        object)
      (funcall *%cond-orig-princ* object stream)))

(defun print (object &optional stream)
  (if (rlisp-clos::%rt-instance-p object)
      (let ((*print-escape* t))
        (terpri stream)
        (print-object object (or stream t))
        (write-string " " stream)
        object)
      (funcall *%cond-orig-print* object stream)))

(defun prin1-to-string (object)
  (if (rlisp-clos::%rt-instance-p object)
      (let ((*print-escape* t)
            (s (make-string-output-stream)))
        (print-object object s)
        (get-output-stream-string s))
      (funcall *%cond-orig-prin1-to-string* object)))

(defun princ-to-string (object)
  (if (rlisp-clos::%rt-instance-p object)
      (let ((*print-escape* nil)
            (s (make-string-output-stream)))
        (print-object object s)
        (get-output-stream-string s))
      (funcall *%cond-orig-princ-to-string* object)))

(defun write-to-string (object &rest keys)
  (if (rlisp-clos::%rt-instance-p object)
      (let* ((esc-cell (%cond-find-initarg-value ':escape keys))
             (*print-escape* (if esc-cell (cdr esc-cell) *print-escape*))
             (s (make-string-output-stream)))
        (print-object object s)
        (get-output-stream-string s))
      (apply *%cond-orig-write-to-string* object keys)))

;;; ---- G4 SML Bridge Hooks ----

(defun %cond-subtype-hook (cond-val type-spec)
  (%cond-ensure-init)
  (if (typep cond-val type-spec) t nil))

(defun %make-condition-hook (type args)
  (%cond-ensure-init)
  (apply #'make-condition type args))

;;; ---- RESTART Representation & Chapter 9 Restart API ----

(defun %make-restart-obj (name fn interactive-fn report-fn test-fn)
  (%cond-ensure-init)
  (let* ((r-cls (find-class 'restart))
         (w (rlisp-clos::%cls-wrapper r-cls))
         (inst (rlisp-clos::%rt-make-instance w 5 nil)))
    (rlisp-clos::%rt-slot-set-at inst 0 name)
    (rlisp-clos::%rt-slot-set-at inst 1 fn)
    (rlisp-clos::%rt-slot-set-at inst 2 interactive-fn)
    (rlisp-clos::%rt-slot-set-at inst 3 report-fn)
    (rlisp-clos::%rt-slot-set-at inst 4 test-fn)
    inst))

(defun %lisp-restart-p (x)
  (and (rlisp-clos::%rt-instance-p x)
       (eq (rlisp-clos::%rt-instance-class x) (find-class 'restart))))

(defun %restart-p (x)
  (or (%lisp-restart-p x)
      (and *%restart-p-hook* (funcall *%restart-p-hook* x))))

(defun %restart-fn (r) (rlisp-clos::%rt-slot-ref-or r 1 nil))
(defun %restart-interactive-fn (r) (rlisp-clos::%rt-slot-ref-or r 2 nil))
(defun %restart-report-fn (r) (rlisp-clos::%rt-slot-ref-or r 3 nil))
(defun %restart-test-fn (r) (rlisp-clos::%rt-slot-ref-or r 4 nil))

(defun restart-name (restart)
  (cond
    ((%lisp-restart-p restart)
     (rlisp-clos::%rt-slot-ref-or restart 0 nil))
    ((and *%restart-name-hook* *%restart-p-hook* (funcall *%restart-p-hook* restart))
     (funcall *%restart-name-hook* restart))
    (t
     (error 'type-error :datum restart :expected-type 'restart))))

(defun %cond-init-restart-po ()
  (defmethod print-object ((r restart) stream)
    (if *print-escape*
        (progn
          (write-string "#<RESTART " stream)
          (write-string (let ((nm (restart-name r)))
                          (if nm (symbol-name nm) "NIL"))
                        stream)
          (write-string ">" stream))
        (let ((rep (%restart-report-fn r)))
          (if rep
              (funcall rep stream)
              (let ((nm (restart-name r)))
                (write-string (if nm (symbol-name nm) "Anonymous restart") stream)))))
    r))

(defun %restart-associated-conditions (r)
  (let ((acc nil))
    (dolist (pair *%condition-restart-assocs*)
      (when (eq (car pair) r)
        (push (cdr pair) acc)))
    acc))

(defun %restart-visible-p (r condition)
  (let* ((assocs (%restart-associated-conditions r))
         (cond-ok (or (null condition)
                      (null assocs)
                      (member condition assocs :test #'eq)))
         (tf (%restart-test-fn r))
         (test-ok (if tf (if (funcall tf condition) t nil) t)))
    (and cond-ok test-ok)))

(defun compute-restarts (&optional condition)
  (%cond-ensure-init)
  (let ((acc nil))
    (dolist (cluster *%restart-clusters*)
      (dolist (r cluster)
        (when (%restart-visible-p r condition)
          (push r acc))))
    (nreverse acc)))

(defun find-restart (identifier &optional condition)
  (%cond-ensure-init)
  (cond
    ((%restart-p identifier)
     (let ((vis (compute-restarts condition))
           (found nil))
       (dolist (r vis)
         (when (eq r identifier)
           (setq found r)
           (return)))
       found))
    ((and (symbolp identifier) (not (null identifier)))
     (let ((vis (compute-restarts condition))
           (found nil))
       (dolist (r vis)
         (when (eq (restart-name r) identifier)
           (setq found r)
           (return)))
       found))
    (t
     (error 'type-error
            :datum identifier
            :expected-type '(or (and symbol (not null)) restart)))))

(defun invoke-restart (restart &rest arguments)
  (%cond-ensure-init)
  (let ((r (find-restart restart)))
    (unless r
      (error 'control-error))
    (apply (%restart-fn r) arguments)))

(defun invoke-restart-interactively (restart)
  (%cond-ensure-init)
  (let ((r (find-restart restart)))
    (unless r
      (error 'control-error))
    (let* ((ifn (%restart-interactive-fn r))
           (args (if ifn (funcall ifn) nil)))
      (unless (listp args)
        (error 'type-error :datum args :expected-type 'list))
      (apply #'invoke-restart r args))))

(defun abort (&optional condition)
  (let ((r (find-restart 'abort condition)))
    (when r
      (invoke-restart r)))
  (error 'control-error))

(defun continue (&optional condition)
  (let ((r (find-restart 'continue condition)))
    (when r
      (invoke-restart r))))

(defun muffle-warning (&optional condition)
  (let ((r (find-restart 'muffle-warning condition)))
    (when r
      (invoke-restart r)))
  (error 'control-error))

(defun store-value (value &optional condition)
  (let ((r (find-restart 'store-value condition)))
    (when r
      (invoke-restart r value))))

(defun use-value (value &optional condition)
  (let ((r (find-restart 'use-value condition)))
    (when r
      (invoke-restart r value))))

(defmacro with-condition-restarts (condition-form restarts-form &body body)
  (let ((c-sym (gensym "WCR-COND"))
        (rs-sym (gensym "WCR-RESTARTS"))
        (new-assocs (gensym "WCR-ASSOCS")))
    `(let* ((,c-sym ,condition-form)
            (,rs-sym ,restarts-form)
            (,new-assocs *%condition-restart-assocs*))
       (dolist (r ,rs-sym)
         (setq ,new-assocs (cons (cons r ,c-sym) ,new-assocs)))
       (let ((*%condition-restart-assocs* ,new-assocs))
         ,@body))))

(defmacro restart-bind (bindings &body body)
  (let ((spec-forms
         (mapcar (lambda (b)
                   (unless (and (consp b) (consp (cdr b)))
                     (error "restart-bind: invalid binding"))
                   (let ((nm (car b))
                         (fn-form (cadr b))
                         (opts (cddr b))
                         (inter nil)
                         (rep nil)
                         (tst nil))
                     (unless (symbolp nm)
                       (error "restart-bind: restart name must be symbol"))
                     (let ((cur opts))
                       (tagbody
                        lp
                          (when (consp cur)
                            (unless (consp (cdr cur))
                              (error "restart-bind: odd keyword options"))
                            (case (car cur)
                              (:interactive-function (setq inter (cadr cur)))
                              (:report-function (setq rep (cadr cur)))
                              (:test-function (setq tst (cadr cur)))
                              (otherwise (error "restart-bind: unknown option")))
                            (setq cur (cddr cur))
                            (go lp))))
                     `(%make-restart-obj ',nm ,fn-form ,inter ,rep ,tst)))
                 bindings)))
    `(let ((*%restart-clusters* (cons (list ,@spec-forms) *%restart-clusters*)))
       ,@body)))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun %parse-restart-case-clause (cl)
    (unless (and (consp cl) (consp (cdr cl)) (symbolp (car cl)) (listp (cadr cl)))
      (error "restart-case: malformed clause"))
    (let ((nm (car cl))
          (ll (cadr cl))
          (cur (cddr cl))
          (has-rep nil) (rep nil)
          (has-int nil) (inter nil)
          (has-tst nil) (tst nil))
      (tagbody
       lp
         (when (and (consp cur)
                    (keywordp (car cur))
                    (member (car cur) '(:report :interactive :test) :test #'eq))
           (unless (consp (cdr cur))
             (error "restart-case: missing value for keyword option"))
           (case (car cur)
             (:report (setq has-rep t) (setq rep (cadr cur)))
             (:interactive (setq has-int t) (setq inter (cadr cur)))
             (:test (setq has-tst t) (setq tst (cadr cur))))
           (setq cur (cddr cur))
           (go lp)))
      (list nm ll cur has-rep rep has-int inter has-tst tst)))

  (defun %rc-fn-expr (spec)
    (cond
      ((symbolp spec) `(function ,spec))
      ((and (consp spec) (eq (car spec) 'lambda)) spec)
      (t (error "restart-case: expected symbol or lambda expression"))))

  (defun %rc-report-expr (spec)
    (cond
      ((stringp spec)
       (let ((s (gensym "RC-S")))
         `(lambda (,s) (write-string ,spec ,s))))
      ((symbolp spec) `(function ,spec))
      ((and (consp spec) (eq (car spec) 'lambda)) spec)
      (t (error "restart-case: :report must be string, symbol, or lambda"))))

  (defun %rc-expand-restartable-form (form env)
    (let ((cur form)
          (steps 0))
      (tagbody
       lp
         (when (and (< steps 100)
                    (or (and (consp cur)
                             (not (member (car cur) '(signal error cerror warn) :test #'eq)))
                        (and (symbolp cur) (not (null cur)))))
           (multiple-value-bind (exp did) (macroexpand-1 cur env)
             (when did
               (setq cur exp)
               (setq steps (1+ steps))
               (go lp)))))
      (if (and (consp cur) (member (car cur) '(signal error cerror warn) :test #'eq))
          (let ((op (car cur))
                (args (cdr cur)))
            (case op
              (signal
               (let ((c-sym (gensym "RC-COND")))
                 `(let ((,c-sym (%coerce-to-condition 'simple-condition ,(car args) (list ,@(cdr args)) 'signal)))
                    (with-condition-restarts ,c-sym (car *%restart-clusters*)
                      (signal ,c-sym)))))
              (error
               (let ((c-sym (gensym "RC-COND")))
                 `(let ((,c-sym (%coerce-to-condition 'simple-error ,(car args) (list ,@(cdr args)) 'error)))
                    (with-condition-restarts ,c-sym (car *%restart-clusters*)
                      (error ,c-sym)))))
              (warn
               (let ((c-sym (gensym "RC-COND")))
                 `(let ((,c-sym (%coerce-to-condition 'simple-warning ,(car args) (list ,@(cdr args)) 'warn)))
                    (with-condition-restarts ,c-sym (car *%restart-clusters*)
                      (warn ,c-sym)))))
              (cerror
               (let ((cc-sym (gensym "RC-CCTRL"))
                     (ca-sym (gensym "RC-CARGS"))
                     (c-sym (gensym "RC-COND")))
                 `(let* ((,cc-sym ,(car args))
                         (,ca-sym (list ,@(cddr args)))
                         (,c-sym (%coerce-to-cerror-condition ,(cadr args) ,ca-sym)))
                    (with-condition-restarts ,c-sym (car *%restart-clusters*)
                      (%cerror-with-condition ,cc-sym ,c-sym ,ca-sym)))))))
          form))))

(defmacro restart-case (restartable-form &rest clauses &environment env)
  (if (null clauses)
      restartable-form
      (let* ((ret-blk (gensym "RC-RET"))
             (args-var (gensym "RC-ARGS"))
             (parsed (mapcar #'%parse-restart-case-clause clauses))
             (tagged (mapcar (lambda (p) (cons (gensym "RC-TAG") p)) parsed))
             (bindings
              (mapcar (lambda (entry)
                        (let* ((tag (car entry))
                               (p (cdr entry))
                               (nm (car p))
                               (has-rep (cadddr p))
                               (rep (car (cddddr p)))
                               (has-int (cadr (cddddr p)))
                               (inter (caddr (cddddr p)))
                               (has-tst (cadddr (cddddr p)))
                               (tst (car (cddddr (cddddr p))))
                               (a (gensym "A")))
                          `(,nm (lambda (&rest ,a) (setq ,args-var ,a) (go ,tag))
                                ,@(when has-rep `(:report-function ,(%rc-report-expr rep)))
                                ,@(when has-int `(:interactive-function ,(%rc-fn-expr inter)))
                                ,@(when has-tst `(:test-function ,(%rc-fn-expr tst))))))
                      tagged))
             (segs nil)
             (wrapped-form (%rc-expand-restartable-form restartable-form env)))
        (dolist (entry tagged)
          (let* ((tag (car entry))
                 (p (cdr entry))
                 (ll (cadr p))
                 (body (caddr p)))
            (push tag segs)
            (push `(return-from ,ret-blk
                     (apply (lambda ,ll ,@body) ,args-var))
                  segs)))
        `(block ,ret-blk
           (let ((,args-var nil))
             (tagbody
                (restart-bind ,bindings
                  (return-from ,ret-blk ,wrapped-form))
                ,@(nreverse segs)))))))

(defmacro with-simple-restart ((name format-control &rest format-arguments) &body forms)
  (let ((ctrl-sym (gensym "WSR-CTRL"))
        (args-sym (gensym "WSR-ARGS"))
        (blk-sym (gensym "WSR-BLK"))
        (s-sym (gensym "WSR-S")))
    `(let ((,ctrl-sym ,format-control)
           (,args-sym (list ,@format-arguments)))
       (block ,blk-sym
         (restart-bind
             ((,name (lambda () (return-from ,blk-sym (values nil t)))
                :report-function (lambda (,s-sym)
                                   (%cond-format-to-stream ,s-sym ,ctrl-sym ,args-sym))))
           ,@forms)))))

;;; ---- MAKE-CONDITION, SIGNAL, ERROR, CERROR, WARN, BREAK, INVOKE-DEBUGGER ----

(defun make-condition (type &rest slot-initializations)
  (%cond-ensure-init)
  (let* ((cls (cond
                ((rlisp-clos:class-p type) type)
                ((symbolp type) (find-class type nil))
                (t nil)))
         (cond-cls (find-class 'condition)))
    (unless (and cls (rlisp-clos:subclassp cls cond-cls))
      (error 'type-error :datum type :expected-type 'condition))
    (apply #'make-instance cls slot-initializations)))

(defun %coerce-to-condition (default-type datum arguments who)
  (declare (ignore who))
  (cond
    ((%condition-p datum)
     (when arguments
       (error 'type-error :datum arguments :expected-type 'null))
     datum)
    ((symbolp datum)
     (apply #'make-condition datum arguments))
    ((or (stringp datum) (functionp datum))
     (make-condition default-type
                     :format-control datum
                     :format-arguments arguments))
    (t
     (error 'type-error
            :datum datum
            :expected-type '(or condition symbol string function)))))

(defun %coerce-to-cerror-condition (datum arguments)
  (cond
    ((%condition-p datum) datum)
    ((symbolp datum) (apply #'make-condition datum arguments))
    ((or (stringp datum) (functionp datum))
     (make-condition 'simple-error
                     :format-control datum
                     :format-arguments arguments))
    (t
     (error 'type-error
            :datum datum
            :expected-type '(or condition symbol string function)))))

(defun invoke-debugger (condition)
  (%cond-ensure-init)
  (unless (%condition-p condition)
    (error 'type-error :datum condition :expected-type 'condition))
  (when *debugger-hook*
    (let ((hook *debugger-hook*))
      (let ((*debugger-hook* nil))
        (funcall hook condition hook))))
  (when *%invoke-debugger-hook*
    (funcall *%invoke-debugger-hook* condition (compute-restarts condition)))
  (let ((*%in-debugger-invocation* t))
    (%cond-prim-error condition)))

(defun break (&optional (format-control "Break") &rest format-arguments)
  (%cond-ensure-init)
  (with-simple-restart (continue "Return from BREAK.")
    (let ((*debugger-hook* nil))
      (invoke-debugger
       (make-condition 'simple-condition
                       :format-control format-control
                       :format-arguments format-arguments))))
  nil)

(defun signal (datum &rest arguments)
  (%cond-ensure-init)
  (let ((cond (%coerce-to-condition 'simple-condition datum arguments 'signal)))
    (when (and *break-on-signals* (typep cond *break-on-signals*))
      (let ((*break-on-signals* nil))
        (break "~A~%BREAK was entered because of *BREAK-ON-SIGNALS*." cond)))
    (labels ((walk (clusters)
               (when (consp clusters)
                 (let ((cluster (car clusters))
                       (outer (cdr clusters)))
                   (dolist (entry cluster)
                     (when (typep cond (car entry))
                       (let ((*%handler-clusters* outer))
                         (funcall (cdr entry) cond))))
                   (walk outer)))))
      (walk *%handler-clusters*))
    nil))

(defun error (datum &rest arguments)
  (%cond-ensure-init)
  (let ((cond (%coerce-to-condition 'simple-error datum arguments 'error)))
    (signal cond)
    (invoke-debugger cond)))

(defun %cerror-with-condition (continue-format-control cond arguments)
  (restart-case (error cond)
    (continue ()
      :report (lambda (s)
                (%cond-format-to-stream s continue-format-control arguments))
      nil)))

(defun cerror (continue-format-control datum &rest arguments)
  (%cond-ensure-init)
  (let ((cond (%coerce-to-cerror-condition datum arguments)))
    (with-condition-restarts cond nil
      (%cerror-with-condition continue-format-control cond arguments))))

(defun warn (datum &rest arguments)
  (%cond-ensure-init)
  (let ((cond (%coerce-to-condition 'simple-warning datum arguments 'warn)))
    (unless (typep cond 'warning)
      (error 'type-error :datum cond :expected-type 'warning))
    (block muffle-blk
      (restart-case (signal cond)
        (muffle-warning ()
          :report "Ignore warning."
          (return-from muffle-blk nil)))
      (fresh-line *error-output*)
      (write-string "WARNING: " *error-output*)
      (princ cond *error-output*)
      (terpri *error-output*)
      nil)))

;;; ---- HANDLER-BIND, HANDLER-CASE, IGNORE-ERRORS ----

(defmacro handler-bind (bindings &body forms)
  (if (null bindings)
      `(progn ,@forms)
      (let ((outer-sym (gensym "HB-OUTER"))
            (cluster-sym (gensym "HB-CLUSTER"))
            (cond-sym (gensym "HB-COND"))
            (pair-forms
             (mapcar (lambda (b)
                       (unless (and (consp b) (consp (cdr b)) (null (cddr b)))
                         (error "handler-bind: binding must be (type handler-form)"))
                       `(cons ',(car b) ,(cadr b)))
                     bindings)))
        `(let* ((,outer-sym *%handler-clusters*)
                (,cluster-sym (list ,@pair-forms))
                (*%handler-clusters* (cons ,cluster-sym ,outer-sym)))
           (%cond-prim-handler-bind
            (list
             (cons 't
                   (lambda (,cond-sym)
                     (unless *%in-debugger-invocation*
                       (dolist (entry ,cluster-sym)
                         (when (typep ,cond-sym (car entry))
                           (let ((*%handler-clusters* ,outer-sym))
                             (funcall (cdr entry) ,cond-sym))))))))
            (lambda () ,@forms))))))

(defmacro handler-case (form &rest clauses)
  (if (null clauses)
      form
      (let* ((rev (reverse clauses))
             (last-cl (car rev))
             (has-no-error (and (consp last-cl) (eq (car last-cl) ':no-error)))
             (err-clauses (if has-no-error (nreverse (cdr rev)) clauses))
             (no-err-clause (when has-no-error last-cl)))
        (dolist (ec err-clauses)
          (when (and (consp ec) (eq (car ec) ':no-error))
            (error "handler-case: :no-error clause must be last"))
          (unless (and (consp ec) (consp (cdr ec)) (listp (cadr ec)))
            (error "handler-case: malformed clause")))
        (if (null err-clauses)
            (if no-err-clause
                `(multiple-value-call (lambda ,(cadr no-err-clause) ,@(cddr no-err-clause)) ,form)
                form)
            (let* ((ret-blk (gensym "HC-RET"))
                   (try-blk (gensym "HC-TRY"))
                   (cond-var (gensym "HC-COND"))
                   (tagged (mapcar (lambda (ec) (cons (gensym "HC-TAG") ec)) err-clauses))
                   (hb-bindings
                    (mapcar (lambda (entry)
                              (let* ((tag (car entry))
                                     (ec (cdr entry))
                                     (ty (car ec))
                                     (c (gensym "C")))
                                `(,ty (lambda (,c) (setq ,cond-var ,c) (go ,tag)))))
                            tagged))
                   (segs nil))
              (dolist (entry tagged)
                (let* ((tag (car entry))
                       (ec (cdr entry))
                       (vars (cadr ec))
                       (body (cddr ec)))
                  (push tag segs)
                  (if (null vars)
                      (push `(return-from ,ret-blk (locally ,@body)) segs)
                      (push `(return-from ,ret-blk (let ((,(car vars) ,cond-var)) ,@body)) segs))))
              (if no-err-clause
                  `(block ,ret-blk
                     (let ((,cond-var nil))
                       (tagbody
                          (return-from ,ret-blk
                            (multiple-value-call
                              (lambda ,(cadr no-err-clause) ,@(cddr no-err-clause))
                              (block ,try-blk
                                (handler-bind ,hb-bindings
                                  (return-from ,try-blk ,form)))))
                          ,@(nreverse segs))))
                  `(block ,ret-blk
                     (let ((,cond-var nil))
                       (tagbody
                          (handler-bind ,hb-bindings
                            (return-from ,ret-blk ,form))
                          ,@(nreverse segs))))))))))

(defmacro ignore-errors (&body forms)
  (let ((c-sym (gensym "IE-COND")))
    `(handler-case (progn ,@forms)
       (error (,c-sym) (values nil ,c-sym)))))

;;; ---- CHECK-TYPE, ASSERT, ECASE, CCASE, ETYPECASE, CTYPECASE ----

(defmacro check-type (place typespec &optional string &environment env)
  (multiple-value-bind (temps subforms store-vars writer reader)
      (get-setf-expansion place env)
    (unless (= (length store-vars) 1)
      (error "check-type: place must have a single store variable"))
    (let ((val-sym (gensym "CT-VAL"))
          (loop-tag (gensym "CT-LP"))
          (new-sym (gensym "CT-NEW"))
          (s-sym (gensym "CT-S"))
          (store-var (car store-vars)))
      `(let* ,(mapcar #'list temps subforms)
         (tagbody
          ,loop-tag
            (let ((,val-sym ,reader))
              (unless (typep ,val-sym ',typespec)
                (restart-case
                    (error 'simple-type-error
                           :datum ,val-sym
                           :expected-type ',typespec
                           :format-control ,(if string
                                                `(concatenate 'string
                                                              "The value of ~S is ~S, which is not "
                                                              ,string
                                                              ".")
                                                "The value of ~S is ~S, which is not of type ~S.")
                           :format-arguments ,(if string
                                                  `(list ',place ,val-sym)
                                                  `(list ',place ,val-sym ',typespec)))
                  (store-value (,new-sym)
                    :report (lambda (,s-sym)
                              (write-string "Supply a new value for " ,s-sym)
                              (prin1 ',place ,s-sym)
                              (write-string "." ,s-sym))
                    :interactive (lambda ()
                                   (fresh-line *query-io*)
                                   (write-string "Enter a new value for " *query-io*)
                                   (prin1 ',place *query-io*)
                                   (write-string ": " *query-io*)
                                   (if (fboundp 'read)
                                       (list (funcall (fdefinition 'read) *query-io*))
                                       nil))
                    (let ((,store-var ,new-sym))
                      ,writer)))
                (go ,loop-tag))))
         nil))))

(defmacro assert (test-form &optional places datum-form &rest argument-forms &environment env)
  (declare (ignore env))
  (let ((loop-tag (gensym "AS-LP"))
        (s-sym (gensym "AS-S"))
        (vals-sym (gensym "AS-VALS")))
    `(tagbody
      ,loop-tag
        (unless ,test-form
          (restart-case
              ,(if datum-form
                   `(error ,datum-form ,@argument-forms)
                   `(error "The assertion ~S failed." ',test-form))
            (continue (&rest ,vals-sym)
              :report (lambda (,s-sym)
                        (write-string "Retry assertion" ,s-sym)
                        ,@(when places
                            `((write-string " with new value(s) for " ,s-sym)
                              (prin1 ',places ,s-sym)))
                        (write-string "." ,s-sym))
              ,@(when places
                  `((when ,vals-sym
                      (let ((cur ,vals-sym))
                        ,@(mapcar (lambda (p)
                                    `(when (consp cur)
                                       (setf ,p (car cur))
                                       (setq cur (cdr cur))))
                                  places)))))))
          (go ,loop-tag)))))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun %collect-case-keys (clauses)
    (labels ((rev-acc (xs acc)
               (if (null xs) acc (rev-acc (cdr xs) (cons (car xs) acc)))))
      (let ((keys nil))
        (dolist (cl clauses)
          (let ((ks (car cl)))
            (cond
              ((consp ks)
               (dolist (x ks) (push x keys)))
              ((not (null ks))
               (push ks keys)))))
        (rev-acc keys nil))))

  (defun %expand-ecase-tests (k-sym clauses fail-form)
    (labels ((map-keys (ks)
               (if (null ks)
                   nil
                   (cons `(eql ,k-sym ',(car ks)) (map-keys (cdr ks)))))
             (build (cs)
               (if (null cs)
                   fail-form
                   (let* ((cl (car cs))
                          (ks (car cl))
                          (body (cdr cl)))
                     (cond
                       ((consp ks)
                        `(if (or ,@(map-keys ks))
                             (progn ,@body)
                             ,(build (cdr cs))))
                       ((null ks)
                        (build (cdr cs)))
                       (t
                        `(if (eql ,k-sym ',ks)
                             (progn ,@body)
                             ,(build (cdr cs)))))))))
      (build clauses)))

  (defun %expand-etypecase-tests (k-sym clauses fail-form)
    (labels ((build (cs)
               (if (null cs)
                   fail-form
                   (let* ((cl (car cs))
                          (ty (car cl))
                          (body (cdr cl)))
                     `(if (typep ,k-sym ',ty)
                          (progn ,@body)
                          ,(build (cdr cs)))))))
      (build clauses))))

(defmacro ecase (keyform &rest clauses)
  (let ((k (gensym "EC-KEY"))
        (all-keys (%collect-case-keys clauses)))
    `(let ((,k ,keyform))
       ,(%expand-ecase-tests
         k clauses
         `(error 'type-error :datum ,k :expected-type '(member ,@all-keys))))))

(defmacro ccase (keyplace &rest clauses &environment env)
  (multiple-value-bind (temps subforms store-vars writer reader)
      (get-setf-expansion keyplace env)
    (unless (= (length store-vars) 1)
      (error "ccase: place must have a single store variable"))
    (let ((k (gensym "CC-KEY"))
          (ret-blk (gensym "CC-RET"))
          (loop-tag (gensym "CC-LP"))
          (new-sym (gensym "CC-NEW"))
          (s-sym (gensym "CC-S"))
          (store-var (car store-vars))
          (all-keys (%collect-case-keys clauses)))
      `(block ,ret-blk
         (let* ,(mapcar #'list temps subforms)
           (tagbody
            ,loop-tag
              (let ((,k ,reader))
                (return-from ,ret-blk
                  ,(%expand-ecase-tests
                    k clauses
                    `(progn
                       (restart-case
                           (error 'type-error
                                  :datum ,k
                                  :expected-type '(member ,@all-keys))
                         (store-value (,new-sym)
                           :report (lambda (,s-sym)
                                     (write-string "Supply a new value for " ,s-sym)
                                     (prin1 ',keyplace ,s-sym)
                                     (write-string "." ,s-sym))
                           :interactive (lambda ()
                                          (fresh-line *query-io*)
                                          (write-string "Enter a new value for " *query-io*)
                                          (prin1 ',keyplace *query-io*)
                                          (write-string ": " *query-io*)
                                          (if (fboundp 'read)
                                              (list (funcall (fdefinition 'read) *query-io*))
                                              nil))
                           (let ((,store-var ,new-sym))
                             ,writer)))
                       (go ,loop-tag)))))))))))

(defmacro etypecase (keyform &rest clauses)
  (let ((k (gensym "ET-KEY"))
        (all-types (mapcar #'car clauses)))
    `(let ((,k ,keyform))
       ,(%expand-etypecase-tests
         k clauses
         `(error 'type-error :datum ,k :expected-type '(or ,@all-types))))))

(defmacro ctypecase (keyplace &rest clauses &environment env)
  (multiple-value-bind (temps subforms store-vars writer reader)
      (get-setf-expansion keyplace env)
    (unless (= (length store-vars) 1)
      (error "ctypecase: place must have a single store variable"))
    (let ((k (gensym "CT-KEY"))
          (ret-blk (gensym "CT-RET"))
          (loop-tag (gensym "CT-LP"))
          (new-sym (gensym "CT-NEW"))
          (s-sym (gensym "CT-S"))
          (store-var (car store-vars))
          (all-types (mapcar #'car clauses)))
      `(block ,ret-blk
         (let* ,(mapcar #'list temps subforms)
           (tagbody
            ,loop-tag
              (let ((,k ,reader))
                (return-from ,ret-blk
                  ,(%expand-etypecase-tests
                    k clauses
                    `(progn
                       (restart-case
                           (error 'type-error
                                  :datum ,k
                                  :expected-type '(or ,@all-types))
                         (store-value (,new-sym)
                           :report (lambda (,s-sym)
                                     (write-string "Supply a new value for " ,s-sym)
                                     (prin1 ',keyplace ,s-sym)
                                     (write-string "." ,s-sym))
                           :interactive (lambda ()
                                          (fresh-line *query-io*)
                                          (write-string "Enter a new value for " *query-io*)
                                          (prin1 ',keyplace *query-io*)
                                          (write-string ": " *query-io*)
                                          (if (fboundp 'read)
                                              (list (funcall (fdefinition 'read) *query-io*))
                                              nil))
                           (let ((,store-var ,new-sym))
                             ,writer)))
                       (go ,loop-tag)))))))))))

;;; ---- Register Chapter 9 Functions in Function Table ----

(defun %cond-init ()
  (rlisp-clos::%clos-ensure-init)
  (setq *%cond-initialized* t)
  (%cond-init-part1)
  (%cond-init-part2)
  (cl::$set-cond-hooks #'cl::%cond-subtype-hook #'cl::%make-condition-hook)
  (%cond-init-restart-po))

(if (cl::%ctrl-compiled-runtime-p)
    (progn
      (setq *%cond-initialized* nil)
      (cl::%register-subsys 3 #'%cond-init))
    (%cond-init))

(unless (cl::%ctrl-compiled-runtime-p)
  (dolist (pair
           (list (cons 'make-condition #'make-condition)
                 (cons 'signal #'signal)
                 (cons 'error #'error)
                 (cons 'cerror #'cerror)
                 (cons 'warn #'warn)
                 (cons 'break #'break)
                 (cons 'invoke-debugger #'invoke-debugger)
                 (cons 'compute-restarts #'compute-restarts)
                 (cons 'find-restart #'find-restart)
                 (cons 'invoke-restart #'invoke-restart)
                 (cons 'invoke-restart-interactively #'invoke-restart-interactively)
                 (cons 'restart-name #'restart-name)
                 (cons 'abort #'abort)
                 (cons 'continue #'continue)
                 (cons 'muffle-warning #'muffle-warning)
                 (cons 'store-value #'store-value)
                 (cons 'use-value #'use-value)
                 (cons 'simple-condition-format-control #'simple-condition-format-control)
                 (cons 'simple-condition-format-arguments #'simple-condition-format-arguments)
                 (cons 'type-error-datum #'type-error-datum)
                 (cons 'type-error-expected-type #'type-error-expected-type)
                 (cons 'cell-error-name #'cell-error-name)
                 (cons 'unbound-slot-instance #'unbound-slot-instance)
                 (cons 'arithmetic-error-operation #'arithmetic-error-operation)
                 (cons 'arithmetic-error-operands #'arithmetic-error-operands)
                 (cons 'file-error-pathname #'file-error-pathname)
                 (cons 'package-error-package #'package-error-package)
                 (cons 'stream-error-stream #'stream-error-stream)
                 (cons 'print-not-readable-object #'print-not-readable-object)
                 (cons 'typep #'typep)
                 (cons 'subtypep #'subtypep)
                 (cons 'type-of #'type-of)
                 (cons 'class-of #'class-of)
                 (cons 'prin1 #'prin1)
                 (cons 'princ #'princ)
                 (cons 'print #'print)
                 (cons 'prin1-to-string #'prin1-to-string)
                 (cons 'princ-to-string #'princ-to-string)
                 (cons 'write-to-string #'write-to-string)))
    (cl::%clear-fmakunbound (car pair))
    (cl::%set-fdef-entry (car pair) (cdr pair))))

(in-package "COMMON-LISP-USER")
