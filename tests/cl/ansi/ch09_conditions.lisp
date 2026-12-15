;;;; ANSI Common Lisp Chapter 9: Conditions and Restarts tests (M20).
;;;; Differential suite across rlisp, SBCL, and CLISP (-ansi).

(defun show (label val)
  (let ((*print-pretty* nil))
    (write-string label)
    (write-string ": ")
    (prin1 val)
    (terpri)
    (finish-output)))

;;; ============================================================================
;;; 1. Full Condition Hierarchy, TYPEP, SUBTYPEP, TYPE-OF & All 12 Readers
;;; ============================================================================

(defvar *ch09-all-cond-types*
  '(condition warning style-warning serious-condition error
    simple-condition simple-warning simple-error
    storage-condition control-error program-error parse-error
    stream-error end-of-file file-error package-error
    cell-error unbound-variable undefined-function unbound-slot
    type-error simple-type-error
    arithmetic-error division-by-zero floating-point-overflow
    floating-point-underflow floating-point-inexact
    floating-point-invalid-operation reader-error print-not-readable))

(show "all-30-subtype-condition"
      (every (lambda (ty)
               (multiple-value-bind (sub cert) (subtypep ty 'condition)
                 (and sub cert)))
             *ch09-all-cond-types*))

(show "all-30-make-and-typep"
      (every (lambda (ty)
               (let ((c (make-condition ty)))
                 (and (typep c ty)
                      (typep c 'condition)
                      (eq (type-of c) ty))))
             *ch09-all-cond-types*))

(show "cond-hierarchy-edges"
      (list
       (subtypep 'warning 'condition)
       (subtypep 'style-warning 'warning)
       (not (subtypep 'warning 'error))
       (subtypep 'serious-condition 'condition)
       (subtypep 'storage-condition 'serious-condition)
       (not (subtypep 'storage-condition 'error))
       (subtypep 'error 'serious-condition)
       (subtypep 'simple-warning 'simple-condition)
       (subtypep 'simple-warning 'warning)
       (subtypep 'simple-error 'simple-condition)
       (subtypep 'simple-error 'error)
       (subtypep 'simple-type-error 'simple-condition)
       (subtypep 'simple-type-error 'type-error)
       (subtypep 'end-of-file 'stream-error)
       (subtypep 'reader-error 'parse-error)
       (subtypep 'reader-error 'stream-error)
       (subtypep 'unbound-variable 'cell-error)
       (subtypep 'undefined-function 'cell-error)
       (subtypep 'unbound-slot 'cell-error)
       (subtypep 'division-by-zero 'arithmetic-error)
       (subtypep 'floating-point-overflow 'arithmetic-error)
       (subtypep 'floating-point-underflow 'arithmetic-error)
       (subtypep 'floating-point-inexact 'arithmetic-error)
       (subtypep 'floating-point-invalid-operation 'arithmetic-error)
       (subtypep 'file-error 'error)
       (subtypep 'package-error 'error)
       (subtypep 'control-error 'error)
       (subtypep 'program-error 'error)
       (subtypep 'print-not-readable 'error)))

;; All 12 standard readers
(let* ((sc (make-condition 'simple-error :format-control "bad ~A" :format-arguments '(99)))
       (sc-def (make-condition 'simple-warning :format-control "plain"))
       (te (make-condition 'type-error :datum "abc" :expected-type 'integer))
       (ste (make-condition 'simple-type-error
                            :datum 1.5 :expected-type 'fixnum
                            :format-control "not fixnum: ~A" :format-arguments '(1.5)))
       (uv (make-condition 'unbound-variable :name :foo-var))
       (uf (make-condition 'undefined-function :name :bar-fn))
       (us (make-condition 'unbound-slot :name :x :instance '(:inst)))
       (ae (make-condition 'division-by-zero :operation '/ :operands '(1 0)))
       (fe (make-condition 'file-error :pathname "/tmp/missing.txt"))
       (pe (make-condition 'package-error :package :fake-pkg))
       (s-in (make-string-input-stream ""))
       (se (make-condition 'end-of-file :stream s-in))
       (pnr (make-condition 'print-not-readable :object '(:a :b))))
  (show "readers-simple"
        (list (simple-condition-format-control sc)
              (simple-condition-format-arguments sc)
              (simple-condition-format-control sc-def)
              (simple-condition-format-arguments sc-def)
              (princ-to-string sc)))
  (show "readers-type-error"
        (list (type-error-datum te)
              (symbol-name (type-error-expected-type te))
              (type-error-datum ste)
              (symbol-name (type-error-expected-type ste))
              (simple-condition-format-control ste)
              (simple-condition-format-arguments ste)))
  (show "readers-cell-error"
        (list (cell-error-name uv)
              (cell-error-name uf)
              (cell-error-name us)
              (unbound-slot-instance us)))
  (show "readers-arith-file-pkg-stream-pnr"
        (list (symbol-name (arithmetic-error-operation ae))
              (arithmetic-error-operands ae)
              (equal (file-error-pathname fe) "/tmp/missing.txt")
              (eq (package-error-package pe) :fake-pkg)
              (eq (stream-error-stream se) s-in)
              (print-not-readable-object pnr))))

;; Runtime-signaled conditions (catching division-by-zero & end-of-file)
(show "runtime-div0"
      (let ((zero 0))
        (handler-case (/ 1 zero)
          (division-by-zero (c)
            (list :div0 (typep c 'arithmetic-error) (typep c 'error))))))

(let ((empty (make-string-input-stream "")))
  (show "runtime-eof"
        (handler-case (read-char empty t)
          (stream-error (c)
            (list :eof (typep c 'end-of-file) (typep c 'error))))))

;;; ============================================================================
;;; 2. DEFINE-CONDITION: :report (string/symbol/lambda), :default-initargs, Inheritance
;;; ============================================================================

(define-condition ch09-base-cond ()
  ((code :initarg :code :initform 0 :reader ch09-cond-code))
  (:documentation "Base custom condition")
  (:report "Fixed string report"))

(defun ch09-sym-reporter (c s)
  (write-string "SymReport:" s)
  (prin1 (ch09-cond-code c) s))

(define-condition ch09-sub-cond (ch09-base-cond error)
  ((detail :initarg :detail :accessor ch09-cond-detail))
  (:default-initargs :code 404 :detail "missing")
  (:report ch09-sym-reporter))

(define-condition ch09-nonerr-sub (ch09-base-cond)
  ()
  (:report ch09-sym-reporter))

(define-condition ch09-lam-cond (ch09-sub-cond)
  ()
  (:report (lambda (c s)
             (write-string "LamReport(" s)
             (prin1 (ch09-cond-code c) s)
             (write-string "," s)
             (write-string (ch09-cond-detail c) s)
             (write-string ")" s))))

(define-condition ch09-inherited-report (ch09-sub-cond)
  ())

(let ((c1 (make-condition 'ch09-base-cond))
      (c2 (make-condition 'ch09-sub-cond))
      (c3 (make-condition 'ch09-lam-cond :code 500 :detail "boom"))
      (c4 (make-condition 'ch09-inherited-report :code 7 :detail "ok")))
  (show "defcond-types"
        (list (typep c1 'condition)
              (not (typep c1 'error))
              (typep c2 'ch09-base-cond)
              (typep c2 'error)
              (typep c2 'serious-condition)
              (subtypep 'ch09-lam-cond 'ch09-base-cond)
              (subtypep 'ch09-lam-cond 'error)
              (not (subtypep 'ch09-base-cond 'error))))
  (show "defcond-reports"
        (list (princ-to-string c1)
              (princ-to-string c2)
              (princ-to-string c3)
              (princ-to-string c4)))
  (setf (ch09-cond-detail c2) "updated")
  (show "defcond-accessor" (ch09-cond-detail c2)))

;;; ============================================================================
;;; 3. HANDLER-BIND: Non-unwinding Stack Preservation, Declining, *BREAK-ON-SIGNALS*
;;; ============================================================================

(let ((trace-log nil))
  (handler-bind
      ((ch09-base-cond
        (lambda (c)
          (push (list :outer (ch09-cond-code c)) trace-log))))
    (handler-bind
        ((ch09-nonerr-sub
          (lambda (c)
            (push (list :inner-1 (ch09-cond-code c)) trace-log)
            ;; Re-signaling from within handler MUST skip sibling handlers in same cluster!
            (signal 'ch09-base-cond :code 999)))
         (ch09-base-cond
          (lambda (c)
            (push (list :inner-sibling (ch09-cond-code c)) trace-log))))
      (let ((ret (signal 'ch09-nonerr-sub :code 12)))
        (push (list :after-signal ret) trace-log))))
  (show "handler-bind-nonunwind-order" (nreverse trace-log)))

;; Compound type specifier in handler-bind
(let ((caught nil))
  (handler-bind
      (((or warning ch09-base-cond)
        (lambda (c)
          (push (symbol-name (type-of c)) caught))))
    (signal 'ch09-base-cond :code 1)
    (signal 'style-warning))
  (show "handler-bind-compound" (nreverse caught)))

;; *break-on-signals* default & non-matching behavior
(let ((bos-default *break-on-signals*)
      (handled nil))
  (let ((*break-on-signals* 'arithmetic-error))
    (handler-bind ((simple-warning (lambda (c)
                                     (declare (ignore c))
                                     (setq handled t))))
      (signal 'simple-warning :format-control "ok")))
  (show "break-on-signals" (list bos-default handled)))

;;; ============================================================================
;;; 4. HANDLER-CASE (incl. :NO-ERROR) & IGNORE-ERRORS
;;; ============================================================================

(show "hc-basic"
      (list
       (multiple-value-list
        (handler-case (values 1 2 3)
          (error (c) (list :err c))))
       (handler-case (error 'ch09-sub-cond :code 42 :detail "x")
         (ch09-lam-cond () :lam)
         (ch09-sub-cond (c) (list :sub (ch09-cond-code c)))
         (error () :err))
       (handler-case (error "plain")
         (simple-error () :no-var))))

;; :no-error runs OUTSIDE error clauses and receives multiple values
(show "hc-no-error-mv"
      (multiple-value-list
       (handler-case (values 10 20)
         (error () :caught)
         (:no-error (a b &optional (c 30))
           (values (+ a b) c)))))

(show "hc-no-error-outside-handlers"
      (handler-case
          (handler-case 1
            (error () :inner-caught)
            (:no-error (x)
              (declare (ignore x))
              (error "from-no-error")))
        (simple-error (c)
          (list :outer-caught (simple-condition-format-control c)))))

;; ignore-errors
(show "ignore-errors"
      (list
       (multiple-value-list (ignore-errors (values :a :b :c)))
       (multiple-value-bind (v cond) (ignore-errors (error "boom"))
         (list v (typep cond 'simple-error)))
       (handler-case
           (ignore-errors
             (signal 'ch09-base-cond :code 7)
             :survived)
         (error () :unexpected))))

;;; ============================================================================
;;; 5. RESTART-CASE, RESTART-BIND, WITH-CONDITION-RESTARTS, :TEST,
;;;    COMPUTE-RESTARTS, FIND-RESTART, INVOKE-RESTART, INVOKE-RESTART-INTERACTIVELY
;;; ============================================================================

;; Unwinding restart-case with arguments
(show "rc-basic"
      (handler-bind ((error (lambda (c)
                              (declare (ignore c))
                              (invoke-restart 'use-num 77))))
        (restart-case (error "need num")
          (use-num (n) :report "Use a number" (* n 2))
          (skip () nil))))

;; Non-unwinding restart-bind
(let ((sum 0))
  (restart-bind
      ((add-to-sum (lambda (k) (setq sum (+ sum k)) sum)
                   :report-function (lambda (s) (write-string "Add k to sum" s))))
    (let ((r (find-restart 'add-to-sum)))
      (show "restart-object-props"
            (list (typep r 'restart)
                  (eq (type-of r) 'restart)
                  (symbol-name (restart-name r))
                  (princ-to-string r))))
    (invoke-restart 'add-to-sum 10)
    (invoke-restart 'add-to-sum 5))
  (show "restart-bind-nonunwind" sum))

;; Implicit WITH-CONDITION-RESTARTS in RESTART-CASE + explicit WITH-CONDITION-RESTARTS
(let ((c1 (make-condition 'ch09-base-cond :code 1))
      (c2 (make-condition 'ch09-base-cond :code 2)))
  ;; Inside handler-bind on c1, verify restart visibility for c1 vs c2 vs nil
  (let ((vis-results nil))
    (handler-bind
        ((ch09-base-cond
          (lambda (cond)
            (when (eql (ch09-cond-code cond) 1)
              (push (list :c1-sees-fix (not (null (find-restart 'fix-c1 cond)))) vis-results)
              (push (list :c2-sees-fix (not (null (find-restart 'fix-c1 c2)))) vis-results)
              (push (list :nil-sees-fix (not (null (find-restart 'fix-c1)))) vis-results)
              (invoke-restart 'fix-c1)))))
      (let ((res
             (restart-case (error c1)
               (fix-c1 () :recovered))))
        (push (list :res res) vis-results)))
    (show "wcr-implicit-rc" (nreverse vis-results))))

;; Explicit with-condition-restarts & :test filtering
(let ((c1 (make-condition 'ch09-base-cond :code 10))
      (c2 (make-condition 'ch09-sub-cond :code 20 :detail "sub")))
  (restart-bind
      ((only-sub (lambda () :ok)
                 :test-function (lambda (c) (typep c 'ch09-sub-cond)))
       (bound-to-c1 (lambda () :c1-ok)))
    (with-condition-restarts c1 (list (find-restart 'bound-to-c1))
      (show "restart-test-and-wcr"
            (list (not (null (find-restart 'only-sub c1)))
                  (not (null (find-restart 'only-sub c2)))
                  (not (null (find-restart 'bound-to-c1 c1)))
                  (not (null (find-restart 'bound-to-c1 c2)))
                  (not (null (find-restart 'bound-to-c1)))
                  (not (null (member 'only-sub (mapcar #'restart-name (compute-restarts c2)))))
                  (not (member 'only-sub (mapcar #'restart-name (compute-restarts c1)))))))))

;; with-simple-restart
(show "with-simple-restart"
      (list
       (multiple-value-list
        (with-simple-restart (skip-it "Skip step ~D" 1)
          (values 1 2)))
       (multiple-value-list
        (handler-bind ((error (lambda (c)
                                (declare (ignore c))
                                (invoke-restart 'skip-it))))
          (with-simple-restart (skip-it "Skip step ~D" 2)
            (error "fail"))))))

;; invoke-restart-interactively
(show "invoke-restart-interactively"
      (handler-bind ((error (lambda (c)
                              (declare (ignore c))
                              (invoke-restart-interactively 'supply-pair))))
        (restart-case (error "need pair")
          (supply-pair (a b)
            :interactive (lambda () (list 6 7))
            (+ a b)))))

;;; ============================================================================
;;; 6. Standard Restarts: ABORT, CONTINUE, MUFFLE-WARNING, STORE-VALUE, USE-VALUE
;;; ============================================================================

(show "std-abort"
      (restart-case (abort)
        (abort () :aborted)))

(show "std-continue"
      (restart-case (continue)
        (continue () :continued)))

(show "std-muffle-warning"
      (list
       (handler-case (muffle-warning)
         (control-error () :muffle-no-restart-ctrl-err))
       (restart-case (muffle-warning)
         (muffle-warning () :muffled))))

(show "std-store-and-use-value"
      (list
       (store-value 10)
       (use-value 20)
       (restart-case (store-value 11)
         (store-value (v) (list :stored v)))
       (restart-case (use-value 22)
         (use-value (v) (list :used v)))))

;;; ============================================================================
;;; 7. CHECK-TYPE, ASSERT, ECASE, CCASE, ETYPECASE, CTYPECASE
;;; ============================================================================

;; check-type: passing + failing with store-value retry loop + single eval of place subforms
(let ((pair (cons :bad 99))
      (eval-count 0)
      (attempts nil))
  (handler-bind
      ((type-error
        (lambda (c)
          (push (type-error-datum c) attempts)
          (if (eq (type-error-datum c) :bad)
              (store-value -5 c)
              (store-value 42 c)))))
    (let ((ret (check-type (car (progn (setq eval-count (1+ eval-count)) pair))
                           (integer 0 100)
                           "a non-negative fixnum <= 100")))
      (show "check-type-loop"
            (list ret pair (nreverse attempts)))))
  (show "check-type-pass" (check-type (car pair) integer)))

;; assert: passing + failing with continue loop
(let ((x 0)
      (tries 0))
  (handler-bind
      ((error (lambda (c)
                (declare (ignore c))
                (setq tries (1+ tries))
                (setq x (+ x 5))
                (continue))))
    (let ((r (assert (>= x 10) nil "x=~A too small" x)))
      (show "assert-loop" (list r x tries))))
  (show "assert-pass" (assert (= x 10))))

;; ecase & etypecase
(show "ecase-etypecase"
      (list
       (ecase 'b (a 1) ((b c) 2))
       (handler-case (ecase :z (a 1) (b 2))
         (type-error (c)
           (list :ecase-err (type-error-datum c)
                 (typep (type-error-datum c) (type-error-expected-type c))
                 (typep 'a (type-error-expected-type c)))))
       (etypecase "hi" (integer :int) (string :str))
       (handler-case (etypecase :kw (integer :int) (string :str))
         (type-error (c)
           (list :etypecase-err (type-error-datum c)
                 (typep (type-error-datum c) (type-error-expected-type c))
                 (typep "x" (type-error-expected-type c)))))))

;; ccase & ctypecase with store-value loops & single eval of place subforms
(let ((box (list :bad))
      (evals 0)
      (seen nil))
  (handler-bind
      ((type-error
        (lambda (c)
          (push (type-error-datum c) seen)
          (if (eq (type-error-datum c) :bad)
              (store-value :still-bad c)
              (store-value :b c)))))
    (let ((res (ccase (car (progn (setq evals (1+ evals)) box))
                 (:a :got-a)
                 ((:b :c) :got-bc))))
      (show "ccase-loop" (list res box (nreverse seen))))))

(let ((box (list :sym))
      (evals 0)
      (seen nil))
  (handler-bind
      ((type-error
        (lambda (c)
          (push (type-error-datum c) seen)
          (if (keywordp (type-error-datum c))
              (store-value #\z c)
              (store-value 123 c)))))
    (let ((res (ctypecase (car (progn (setq evals (1+ evals)) box))
                 (integer :is-int)
                 (string :is-str))))
      (show "ctypecase-loop" (list res box (nreverse seen))))))

;;; ============================================================================
;;; 8. CERROR & WARN
;;; ============================================================================

(let ((cerror-report nil))
  (handler-bind
      ((simple-error
        (lambda (c)
          (let ((r (find-restart 'continue c)))
            (setq cerror-report (list (not (null r))
                                      (princ-to-string r)
                                      (simple-condition-format-control c)))
            (continue c)))))
    (let ((ret (cerror "Keep going ~D" "Bad step ~D" 3)))
      (show "cerror-string" (list ret cerror-report)))))

(let ((c (make-condition 'ch09-sub-cond :code 88 :detail "oops")))
  (handler-bind
      ((ch09-sub-cond
        (lambda (cond)
          (let ((r (find-restart 'continue cond)))
            (show "cerror-cond" (list (eq cond c) (not (null r)) (princ-to-string r)))
            (continue cond)))))
    (cerror "Continue anyway (~A)" c 99)))

(let ((s1 (make-string-output-stream))
      (s2 (make-string-output-stream)))
  (let ((*error-output* s1))
    (warn "Careful ~A" 1))
  (let ((*error-output* s2))
    (handler-bind ((warning #'muffle-warning))
      (warn "Silenced ~A" 2)))
  (show "warn-muffle"
        (list (> (length (get-output-stream-string s1)) 0)
              (= (length (get-output-stream-string s2)) 0)))
  (show "warn-non-warning-type-error"
        (handler-case (warn 'error)
          (type-error () :rejected))))
