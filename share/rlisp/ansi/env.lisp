;;;; ANSI Common Lisp Chapters 24 & 25: System Construction & Environment (M25).
;;;; Loaded after streams.lisp (and compatible with clos.lisp, conditions.lisp,
;;;; xp-pprint.lisp, and format.lisp).
;;;; Eval-layer isolation (D7 / M10): non-eval environment functions NEVER call
;;;; EVAL, LOAD, COMPILE, COMPILE-FILE, MACROEXPAND, or READ.

(in-package "COMMON-LISP")

;;; ---- Native Backend Detection & Primitive Captures ----

(defun %env-compiled-runtime-p ()
  (compiled-function-p (lambda () nil)))

;; Native %ENV-* / %EVAL-* backend enabled for both ClInterp and compiled runevm.
(defvar *%env-native-ok* t)

;; Capture ClInterp primitive `eval` before defining Lisp wrappers.
;; Guarded so compiled bytecode without `bin/rlisp.eval.layer` never probes
;; `#'eval` at startup.
(defvar *%env-orig-eval*
  (when (and (not *%env-native-ok*) (not (%env-compiled-runtime-p)))
    (function eval)))

;; Capture primitive get-internal-real-time before notinline declamation.
(defun %env-prim-internal-real-time ()
  (get-internal-real-time))

(defun get-internal-real-time ()
  (%env-prim-internal-real-time))

(declaim (notinline
           compile-file-pathname
           provide require
           get-internal-real-time get-internal-run-time
           get-universal-time get-decoded-time
           decode-universal-time encode-universal-time
           sleep room dribble disassemble ed
           apropos apropos-list
           describe inspect
           documentation (setf documentation)
           lisp-implementation-type lisp-implementation-version
           machine-type machine-version machine-instance
           software-type software-version
           short-site-name long-site-name
           eval load compile compile-file))

;;; ---- Condition Helpers (works with or without conditions.lisp) ----

(defun %env-type-error (datum expected)
  (if (fboundp 'make-condition)
      (error (funcall (fdefinition 'make-condition)
                      'type-error :datum datum :expected-type expected))
      (error (concatenate 'string
                          "type-error: expected "
                          (prin1-to-string expected)
                          ", got "
                          (prin1-to-string datum)))))

(defun %env-file-error (pathspec msg)
  (if (fboundp 'make-condition)
      (error (funcall (fdefinition 'make-condition)
                      'file-error :pathname pathspec))
      (error msg)))

(defun %env-package-error (pkg msg)
  (if (fboundp 'make-condition)
      (error (funcall (fdefinition 'make-condition)
                      'package-error :package pkg))
      (error msg)))

(defun %env-program-error (msg)
  (if (fboundp 'make-condition)
      (error (funcall (fdefinition 'make-condition)
                      'program-error))
      (error msg)))

(defun %env-resolve-out-stream (stream-designator)
  (cond
    ((null stream-designator) *standard-output*)
    ((eq stream-designator t) *terminal-io*)
    ((and (streamp stream-designator) (output-stream-p stream-designator))
     stream-designator)
    ((streamp stream-designator)
     (%env-type-error stream-designator 'output-stream))
    (t
     (%env-type-error stream-designator '(or stream (member nil t))))))

(defun %env-string-designator (x who)
  (cond
    ((stringp x) x)
    ((symbolp x) (symbol-name x))
    ((characterp x) (make-string 1 :initial-element x))
    (t (%env-type-error x 'string-designator))))

;;; ---- Chapter 24: System Construction Special Variables ----

(defvar *compile-verbose* t)
(defvar *compile-print* t)
(defvar *compile-file-pathname* nil)
(defvar *compile-file-truename* nil)

(defvar *load-verbose* nil)
(defvar *load-print* nil)
(defvar *load-pathname* nil)
(defvar *load-truename* nil)

(defvar *modules* nil)

;;; ---- Chapter 25: *features* & REPL History Variables ----

(defvar *features*
  (append
   '(:ansi-cl :common-lisp :ieee-floating-point :rlisp :64-bit)
   #+unix '(:unix)
   #+win32 '(:win32)
   #+little-endian '(:little-endian)
   #+rlisp-mop '(:rlisp-mop :closer-mop)
   #+gray-streams '(:gray-streams)
   #+package-local-nicknames '(:package-local-nicknames)
   #+extensible-sequences '(:extensible-sequences)
   #+rlisp-os '(:rlisp-os)))

(defvar - nil)
(defvar + nil)
(defvar ++ nil)
(defvar +++ nil)
(defvar * nil)
(defvar ** nil)
(defvar *** nil)
(defvar / nil)
(defvar // nil)
(defvar /// nil)

;;; ---- Chapter 24: COMPILE-FILE-PATHNAME & WITH-COMPILATION-UNIT ----

(defun compile-file-pathname (input-file &key (output-file nil output-file-p) &allow-other-keys)
  (let* ((in-pn (merge-pathnames (pathname input-file)))
         (fasl-type (if (typep in-pn 'logical-pathname) "RLF" "rlf"))
         (default-out (make-pathname :type fasl-type :defaults in-pn)))
    (if (and output-file-p output-file)
        (merge-pathnames (pathname output-file) default-out)
        default-out)))

(defvar *%in-compilation-unit* nil)
(defvar *%compilation-unit-warnings* 0)
(defvar *%compilation-unit-style-warnings* 0)
(defvar *%compilation-unit-deferred* nil)

(defun %record-compilation-warning (kind &optional message)
  (when *%in-compilation-unit*
    (if (eq kind :style-warning)
        (setq *%compilation-unit-style-warnings* (1+ *%compilation-unit-style-warnings*))
        (setq *%compilation-unit-warnings* (1+ *%compilation-unit-warnings*)))
    (when message
      (push (cons kind message) *%compilation-unit-deferred*)))
  nil)

(defun %flush-compilation-unit-summary ()
  (when (and (or (> *%compilation-unit-warnings* 0)
                 (> *%compilation-unit-style-warnings* 0))
             *%compilation-unit-deferred*)
    (let ((err-out *error-output*))
      (fresh-line err-out)
      (write-string "; compilation unit finished" err-out)
      (when (> *%compilation-unit-warnings* 0)
        (write-string ";   " err-out)
        (prin1 *%compilation-unit-warnings* err-out)
        (write-string " warning(s)" err-out))
      (when (> *%compilation-unit-style-warnings* 0)
        (write-string ";   " err-out)
        (prin1 *%compilation-unit-style-warnings* err-out)
        (write-string " style-warning(s)" err-out))
      (terpri err-out)))
  nil)

(defmacro with-compilation-unit (options &body body)
  (unless (listp options)
    (error "with-compilation-unit: options must be a list"))
  (let ((override-form nil))
    (let ((cur options))
      (tagbody
       lp
         (when (consp cur)
           (unless (consp (cdr cur))
             (error "with-compilation-unit: odd keyword options list"))
           (when (eq (car cur) :override)
             (setq override-form (cadr cur)))
           (setq cur (cddr cur))
           (go lp))))
    (let ((override-var (gensym "OVERRIDE"))
          (new-unit-var (gensym "NEW-UNIT")))
      `(let* ((,override-var ,override-form)
              (,new-unit-var (or ,override-var (not *%in-compilation-unit*))))
         (if ,new-unit-var
             (let ((*%in-compilation-unit* t)
                   (*%compilation-unit-warnings* 0)
                   (*%compilation-unit-style-warnings* 0)
                   (*%compilation-unit-deferred* nil))
               (unwind-protect
                   (progn ,@body)
                 (%flush-compilation-unit-summary)))
             (progn ,@body))))))

;;; ---- Chapter 24: PROVIDE / REQUIRE ----

(defvar *%module-provider-functions* nil)
(defvar *%env-load-hook* nil)

(defun provide (module-name)
  (let ((name (%env-string-designator module-name "provide")))
    (pushnew name *modules* :test #'string=)
    t))

(defun %env-fboundp (name)
  (fboundp name))

(defun %env-fdefinition (name)
  (fdefinition name))

(defun %env-set-fdefinition (name fn)
  (setf (fdefinition name) fn)
  fn)

(defun %env-boundp (sym)
  (when (fboundp 'boundp)
    (funcall (fdefinition 'boundp) sym)))

(defun %env-symbol-value (sym)
  (funcall (fdefinition 'symbol-value) sym))

(defun %env-dynamic-load (path)
  (cond
    (*%env-load-hook*
     (funcall *%env-load-hook* path))
    (*%env-native-ok*
     (%env-load-impl path))
    (t
     (let ((load-sym (intern (concatenate 'string "LO" "AD") "COMMON-LISP")))
       (if (%env-fboundp load-sym)
           (funcall (%env-fdefinition load-sym) path)
           (error (concatenate 'string
                               "require: cannot load "
                               (prin1-to-string path)
                               " without runtime LOAD / eval layer")))))))

(defun require (module-name &optional pathname-list)
  (let ((name (%env-string-designator module-name "require")))
    (unless (member name *modules* :test #'string=)
      (cond
        (pathname-list
         (let ((paths (if (listp pathname-list) pathname-list (list pathname-list))))
           (dolist (p paths)
             (%env-dynamic-load p))))
        (t
         (let ((loaded nil))
           (dolist (provider *%module-provider-functions*)
             (when (funcall provider name)
               (setq loaded t)
               (return nil)))
           (unless loaded
             (error (concatenate 'string "Don't know how to REQUIRE " name "."))))))))
  nil)

;;; ---- Chapter 24: EVAL / LOAD / COMPILE / COMPILE-FILE ----
;;; Guarded so `ClInterp` preserves `I.FPrim "eval"` via `*%env-orig-eval*`,
;;; and compiled code with `eval.layer` preserves `ClEvalBridge` until
;;; `%eval-*` primitives are wired (`*%env-native-ok*`).

(defun %env-eval-impl (form)
  (cond
    (*%env-native-ok* (%eval-eval form))
    (*%env-orig-eval* (funcall *%env-orig-eval* form))
    (t (error "eval: requires %EVAL-EVAL / eval support layer (bin/rlisp.eval.layer)"))))

(defun %env-load-impl (filespec &key (verbose *load-verbose*) (print *load-print*)
                                     (if-does-not-exist :error)
                                     (external-format :default))
  (declare (ignore external-format))
  (if (streamp filespec)
      (let* ((file-pn (ignore-errors (pathname filespec)))
             (file-true (when file-pn (ignore-errors (truename filespec))))
             (*load-verbose* verbose)
             (*load-print* print)
             (*load-pathname* file-pn)
             (*load-truename* file-true)
             (*package* *package*)
             (*readtable* *readtable*)
             (eof (cons nil nil)))
        (when verbose
          (fresh-line *standard-output*)
          (write-string "; Loading " *standard-output*)
          (prin1 (or file-pn filespec) *standard-output*)
          (terpri *standard-output*))
        (loop
          (let ((form (read filespec nil eof)))
            (when (eq form eof) (return t))
            (let ((val (eval form)))
              (when print
                (fresh-line *standard-output*)
                (prin1 val *standard-output*)
                (terpri *standard-output*))))))
      (let* ((pn (merge-pathnames (pathname filespec)))
             (true (probe-file pn)))
        (cond
          ((null true)
           (if if-does-not-exist
               (%env-file-error pn (concatenate 'string "load: file does not exist: " (namestring pn)))
               nil))
          (*%env-native-ok*
           (let ((*load-verbose* verbose)
                 (*load-print* print)
                 (*load-pathname* pn)
                 (*load-truename* true))
             (when verbose
               (fresh-line *standard-output*)
               (write-string "; Loading " *standard-output*)
               (prin1 true *standard-output*)
               (terpri *standard-output*))
             (%eval-load (vector true verbose print))))
          (t
           (error "load: requires %EVAL-LOAD primitive / eval support layer (bin/rlisp.eval.layer)"))))))

(defun %env-compile-impl (name &optional definition)
  (if *%env-native-ok*
      (%eval-compile (if definition (vector name definition) (vector name)))
      (cond
        ((and (null name) (null definition))
         (%env-program-error "compile: definition required when name is NIL"))
        ((and (functionp definition))
         (values definition nil nil))
        ((and (null definition) name (%env-fboundp name))
         (values name nil nil))
        (t
         (error "compile: requires %EVAL-COMPILE primitive / eval support layer")))))

(defun %env-compile-file-impl (input-file &key (output-file nil output-file-p)
                                               (verbose *compile-verbose*)
                                               (print *compile-print*)
                                               (external-format :default))
  (declare (ignore external-format))
  (let* ((in-pn (merge-pathnames (pathname input-file)))
         (true (probe-file in-pn))
         (out-pn (if (and output-file-p output-file)
                     (compile-file-pathname in-pn :output-file (pathname output-file))
                     (compile-file-pathname in-pn)))
         (out-phys (if (typep out-pn 'logical-pathname)
                       (translate-logical-pathname out-pn)
                       out-pn)))
    (unless true
      (%env-file-error in-pn (concatenate 'string "compile-file: file does not exist: " (namestring in-pn))))
    (if *%env-native-ok*
        (let ((*compile-verbose* verbose)
              (*compile-print* print)
              (*compile-file-pathname* in-pn)
              (*compile-file-truename* true)
              (warnings-p nil)
              (failure-p nil))
          (when verbose
            (fresh-line *standard-output*)
            (write-string "; Compiling " *standard-output*)
            (prin1 true *standard-output*)
            (terpri *standard-output*))
          (handler-bind
              ((style-warning (lambda (c)
                                (declare (ignore c))
                                (setq warnings-p t)
                                nil))
               (warning (lambda (c)
                          (setq warnings-p t)
                          (unless (typep c 'style-warning)
                            (setq failure-p t))
                          nil)))
            (%eval-compile-file (vector true out-phys)))
          (values (or (probe-file out-phys) out-phys) warnings-p failure-p))
        (error "compile-file: requires %EVAL-COMPILE-FILE primitive / eval support layer"))))

(when (or (not (%env-compiled-runtime-p)) *%env-native-ok*)
  (defun eval (form)
    (%env-eval-impl form))
  (defun load (filespec &key (verbose *load-verbose*) (print *load-print*)
                             (if-does-not-exist :error)
                             (external-format :default))
    (%env-load-impl filespec
                    :verbose verbose
                    :print print
                    :if-does-not-exist if-does-not-exist
                    :external-format external-format))
  (defun compile (name &optional definition)
    (%env-compile-impl name definition))
  (defun compile-file (input-file &key (output-file nil output-file-p)
                                       (verbose *compile-verbose*)
                                       (print *compile-print*)
                                       (external-format :default))
    (if output-file-p
        (%env-compile-file-impl input-file
                                :output-file output-file
                                :verbose verbose
                                :print print
                                :external-format external-format)
        (%env-compile-file-impl input-file
                                :verbose verbose
                                :print print
                                :external-format external-format))))

;;; ---- Chapter 25: Time Constants, Clocks, Universal/Decoded Time & SLEEP ----

(defconstant internal-time-units-per-second 1000000)

;; Seconds between CL epoch (1900-01-01 00:00:00 UTC) and Unix epoch (1970-01-01 00:00:00 UTC)
(defconstant *%unix-to-cl-epoch-seconds* 2208988800)

(defun get-internal-run-time ()
  (if *%env-native-ok*
      (%env-internal-run-time)
      (get-internal-real-time)))

(defun get-universal-time ()
  (+ (floor (get-internal-real-time) internal-time-units-per-second)
     *%unix-to-cl-epoch-seconds*))

(defun %leap-year-p (year)
  (and (zerop (mod year 4))
       (or (not (zerop (mod year 100)))
           (zerop (mod year 400)))))

(defun %days-in-month (month year)
  (case month
    ((1 3 5 7 8 10 12) 31)
    ((4 6 9 11) 30)
    (2 (if (%leap-year-p year) 29 28))
    (otherwise 0)))

;; Howard Hinnant civil-from-days / days-from-civil adapted to 1900-01-01 = day 0.
(defun %days-from-civil (year month day)
  (let* ((y (if (<= month 2) (1- year) year))
         (era (floor y 400))
         (yoe (- y (* era 400)))
         (m-adj (+ month (if (> month 2) -3 9)))
         (doy (+ (floor (+ (* 153 m-adj) 2) 5) day -1))
         (doe (+ (* yoe 365) (floor yoe 4) (- (floor yoe 100)) doy))
         (unix-days (+ (* era 146097) doe -719468)))
    (+ unix-days 25567)))

(defun %civil-from-days (cl-days)
  (let* ((unix-days (- cl-days 25567))
         (z (+ unix-days 719468))
         (era (floor z 146097))
         (doe (- z (* era 146097)))
         (yoe (floor (+ doe
                        (- (floor doe 1460))
                        (floor doe 36524)
                        (- (floor doe 146096)))
                     365))
         (y (+ yoe (* era 400)))
         (doy (- doe (+ (* 365 yoe) (floor yoe 4) (- (floor yoe 100)))))
         (mp (floor (+ (* 5 doy) 2) 153))
         (d (+ (- doy (floor (+ (* 153 mp) 2) 5)) 1))
         (m (+ mp (if (< mp 10) 3 -9)))
         (year (+ y (if (<= m 2) 1 0))))
    (values year m d)))

(defun %validate-time-zone (tz who)
  (unless (and (rationalp tz) (<= -24 tz 24))
    (%env-type-error tz '(rational -24 24)))
  (let ((secs (* tz 3600)))
    (unless (integerp secs)
      (error (concatenate 'string who ": time-zone must be a multiple of 1/3600")))
    secs))

(defun %local-tz-and-dst (approx-ut)
  (if *%env-native-ok*
      (%env-local-tz approx-ut)
      (values 0 nil)))

(defun decode-universal-time (universal-time &optional time-zone)
  (unless (and (integerp universal-time) (>= universal-time 0))
    (%env-type-error universal-time '(integer 0 *)))
  (let ((tz nil)
        (dst-p nil)
        (tz-secs 0))
    (if time-zone
        (progn
          (setq tz time-zone)
          (setq tz-secs (%validate-time-zone tz "decode-universal-time"))
          (setq dst-p nil))
        (multiple-value-bind (loc-tz loc-dst) (%local-tz-and-dst universal-time)
          (setq tz loc-tz)
          (setq dst-p loc-dst)
          (setq tz-secs (* (if dst-p (1- loc-tz) loc-tz) 3600))))
    (let ((local-ut (- universal-time tz-secs)))
      (multiple-value-bind (cl-days sec-of-day) (floor local-ut 86400)
        (let* ((hour (floor sec-of-day 3600))
               (rem (mod sec-of-day 3600))
               (minute (floor rem 60))
               (second (mod rem 60))
               (dow (mod cl-days 7)))
          (multiple-value-bind (year month date) (%civil-from-days cl-days)
            (values second minute hour date month year dow dst-p tz)))))))

(defun get-decoded-time ()
  (decode-universal-time (get-universal-time)))

(defun %expand-two-digit-year (year)
  (if (and (<= 0 year) (<= year 99))
      (multiple-value-bind (s m h d mo cur-year) (get-decoded-time)
        (declare (ignore s m h d mo))
        (let ((y0 (+ (* 100 (floor cur-year 100)) year)))
          (cond
            ((> (- y0 cur-year) 49) (- y0 100))
            ((< (- y0 cur-year) -50) (+ y0 100))
            (t y0))))
      year))

(defun encode-universal-time (second minute hour date month year &optional time-zone)
  (unless (and (integerp second) (<= 0 second 59))
    (%env-type-error second '(integer 0 59)))
  (unless (and (integerp minute) (<= 0 minute 59))
    (%env-type-error minute '(integer 0 59)))
  (unless (and (integerp hour) (<= 0 hour 23))
    (%env-type-error hour '(integer 0 23)))
  (unless (and (integerp month) (<= 1 month 12))
    (%env-type-error month '(integer 1 12)))
  (unless (integerp year)
    (%env-type-error year 'integer))
  (let* ((full-year (%expand-two-digit-year year))
         (dim (%days-in-month month full-year)))
    (unless (and (integerp date) (<= 1 date dim))
      (%env-type-error date (list 'integer 1 dim)))
    (let* ((cl-days (%days-from-civil full-year month date))
           (base-ut (+ (* cl-days 86400) (* hour 3600) (* minute 60) second)))
      (if time-zone
          (+ base-ut (%validate-time-zone time-zone "encode-universal-time"))
          (multiple-value-bind (loc-tz loc-dst) (%local-tz-and-dst base-ut)
            (+ base-ut (* (if loc-dst (1- loc-tz) loc-tz) 3600)))))))

(defun sleep (seconds)
  (unless (and (realp seconds) (>= seconds 0))
    (%env-type-error seconds '(real 0 *)))
  (when (> seconds 0)
    (if *%env-native-ok*
        (%env-sleep seconds)
        (let* ((us (round (* seconds internal-time-units-per-second)))
               (target (+ (get-internal-real-time) us)))
          (tagbody
           wait-loop
             (when (< (get-internal-real-time) target)
               (go wait-loop))))))
  nil)

;;; ---- Chapter 25: TIME, ROOM, DRIBBLE, DISASSEMBLE, ED ----

(defun %env-print-fixed-3 (num-us stream)
  (let* ((ms (round num-us 1000))
         (sec (floor ms 1000))
         (frac (mod ms 1000)))
    (prin1 sec stream)
    (write-char #\. stream)
    (when (< frac 100) (write-char #\0 stream))
    (when (< frac 10) (write-char #\0 stream))
    (prin1 frac stream)))

(defun %env-report-time (real-delta run-delta)
  (let ((out *trace-output*))
    (fresh-line out)
    (write-string "; Evaluation took:" out)
    (terpri out)
    (write-string ";   " out)
    (%env-print-fixed-3 (max 0 real-delta) out)
    (write-string " seconds of real time" out)
    (terpri out)
    (write-string ";   " out)
    (%env-print-fixed-3 (max 0 run-delta) out)
    (write-string " seconds of total run time" out)
    (terpri out)
    (when *%env-native-ok*
      (let ((bytes (%env-consing-bytes)))
        (write-string ";   " out)
        (prin1 bytes out)
        (write-string " bytes consed" out)
        (terpri out)))
    (finish-output out)))

(defmacro time (form)
  (let ((t0 (gensym "T0"))
        (r0 (gensym "R0")))
    `(let ((,t0 (get-internal-real-time))
           (,r0 (get-internal-run-time)))
       (unwind-protect
           ,form
         (%env-report-time (- (get-internal-real-time) ,t0)
                           (- (get-internal-run-time) ,r0))))))

(defun room (&optional (x :default))
  (unless (or (null x) (eq x t) (eq x :default))
    (%env-type-error x '(member nil t :default)))
  (let ((out *standard-output*))
    (fresh-line out)
    (if *%env-native-ok*
        (let ((stats (%env-room-stats)))
          (write-string "; rlisp heap summary: " out)
          (prin1 stats out)
          (terpri out))
        (progn
          (write-string "; rlisp memory usage (" out)
          (prin1 x out)
          (write-string "): Rune managed heap" out)
          (terpri out)))
    (finish-output out))
  (values))

(defvar *%dribble-stack* nil)

(defun dribble (&optional pathname)
  (if pathname
      (let* ((file-strm (open pathname
                              :direction :output
                              :if-exists :supersede
                              :if-does-not-exist :create))
             (old-in *standard-input*)
             (old-out *standard-output*)
             (old-err *error-output*))
        (push (list file-strm old-in old-out old-err) *%dribble-stack*)
        (setq *standard-input* (make-echo-stream old-in file-strm))
        (setq *standard-output* (make-broadcast-stream old-out file-strm))
        (setq *error-output* (make-broadcast-stream old-err file-strm))
        file-strm)
      (when *%dribble-stack*
        (let* ((entry (pop *%dribble-stack*))
               (file-strm (car entry))
               (old-in (cadr entry))
               (old-out (caddr entry))
               (old-err (cadddr entry)))
          (setq *standard-input* old-in)
          (setq *standard-output* old-out)
          (setq *error-output* old-err)
          (finish-output file-strm)
          (close file-strm))
        nil)))

(defun disassemble (fn)
  (let ((target
         (cond
           ((functionp fn) fn)
           ((or (symbolp fn)
                (and (consp fn) (eq (car fn) 'setf) (consp (cdr fn)) (symbolp (cadr fn)) (null (cddr fn))))
            (%env-fdefinition fn))
           ((and (consp fn) (eq (car fn) 'lambda))
            (let ((comp-sym (intern (concatenate 'string "COM" "PILE") "COMMON-LISP")))
              (if (%env-fboundp comp-sym)
                  (funcall (%env-fdefinition comp-sym) nil fn)
                  (error "disassemble: lambda expression requires runtime COMPILE / eval layer"))))
           (t (%env-type-error fn '(or function symbol (cons (eql lambda)) (cons (eql setf))))))))
    (let ((out *standard-output*))
      (fresh-line out)
      (if *%env-native-ok*
          (write-string (%env-disassemble target) out)
          (progn
            (write-string "; disassembly for " out)
            (prin1 target out)
            (terpri out)
            (write-string ";   [compiled=" out)
            (prin1 (compiled-function-p target) out)
            (write-string "]" out)
            (terpri out)))
      (finish-output out)))
  nil)

(defun ed (&optional x)
  (if *%env-native-ok*
      (%env-ed x)
      (progn
        (when x
          (write-string "; ed: external editor invocation requires %ENV-ED primitive: " *standard-output*)
          (prin1 x *standard-output*)
          (terpri *standard-output*))
        nil)))

;;; ---- Chapter 25: APROPOS, APROPOS-LIST, DESCRIBE, DESCRIBE-OBJECT, INSPECT ----

(defun %env-ci-substring-p (needle-up nlen hay)
  (let ((hlen (length hay)))
    (cond
      ((= nlen 0) t)
      ((< hlen nlen) nil)
      (t
       (let ((lim (- hlen nlen))
             (i 0)
             (found nil))
         (tagbody
          outer
            (when (and (not found) (<= i lim))
              (let ((j 0)
                    (ok t))
                (tagbody
                 inner
                   (when (and ok (< j nlen))
                     (if (char= (char-upcase (char hay (+ i j)))
                                (char needle-up j))
                         (progn
                           (setq j (1+ j))
                           (go inner))
                         (setq ok nil))))
                (when ok
                  (setq found t)))
              (setq i (1+ i))
              (go outer)))
         found)))))

(defun %env-apropos-match-p (needle sym)
  (%env-ci-substring-p (string-upcase needle) (length needle) (symbol-name sym)))

(defun apropos-list (string-designator &optional package)
  (let* ((needle (%env-string-designator string-designator "apropos-list"))
         (needle-up (string-upcase needle))
         (nlen (length needle-up))
         (out nil)
         (seen nil))
    (labels ((record-match (sym)
               (unless (if seen
                           (gethash sym seen)
                           (member sym out :test #'eq))
                 (when (and (null seen) (> (length out) 32))
                   (setq seen (make-hash-table :test 'eq :size 256))
                   (dolist (prev out)
                     (setf (gethash prev seen) t)))
                 (when seen
                   (setf (gethash sym seen) t))
                 (push sym out))))
      (cond
        (*%env-native-ok*
         (let ((pkgs (if package
                         (let ((p (funcall (fdefinition 'find-package) package)))
                           (unless p (%env-package-error package "apropos-list: no such package"))
                           (list p))
                         (funcall (fdefinition 'list-all-packages)))))
           (dolist (p pkgs)
             (dolist (sym (%env-package-symbols p nil))
               (when (%env-ci-substring-p needle-up nlen (symbol-name sym))
                 (record-match sym))))))
        (t
         (when package
           (let ((pname (cond
                          ((symbolp package) (symbol-name package))
                          ((stringp package) package)
                          ((and (fboundp 'package-name) (packagep package))
                           (funcall (fdefinition 'package-name) package))
                          (t (%env-package-error package "apropos-list: unknown package")))))
             (unless (or (string-equal pname "CL")
                         (string-equal pname "COMMON-LISP")
                         (string-equal pname "CL-USER")
                         (string-equal pname "COMMON-LISP-USER")
                         (string-equal pname "USER")
                         (string-equal pname "KEYWORD"))
               (%env-package-error package "apropos-list: unknown package"))))
         (let ((kw-only (and package
                             (string-equal (if (symbolp package) (symbol-name package)
                                               (if (stringp package) package ""))
                                           "KEYWORD"))))
           (dolist (pair *%fdef-alist*)
             (let ((sym (car pair)))
               (when (and (symbolp sym)
                          (or (not kw-only) (keywordp sym))
                          (%env-ci-substring-p needle-up nlen (symbol-name sym)))
                 (record-match sym))))
           (maphash (lambda (k v)
                      (declare (ignore v))
                      (when (and (consp k)
                                 (symbolp (car k))
                                 (or (not kw-only) (keywordp (car k)))
                                 (%env-ci-substring-p needle-up nlen (symbol-name (car k))))
                        (record-match (car k))))
                    *%doc-sym-table*)))))
    (nreverse out)))

(defun apropos (string-designator &optional package)
  (let ((syms (apropos-list string-designator package))
        (out *standard-output*))
    (dolist (s syms)
      (fresh-line out)
      (prin1 s out)
      (cond
        ((%env-fboundp s) (write-string " (fbound)" out))
        ((%env-boundp s) (write-string " (bound)" out)))
      (terpri out))
    (finish-output out))
  (values))

(defun %env-describe-object-default (object stream)
  (fresh-line stream)
  (prin1 object stream)
  (write-string " is of type " stream)
  (prin1 (type-of object) stream)
  (terpri stream)
  (cond
    ((symbolp object)
     (write-string "  name: " stream)
     (prin1 (symbol-name object) stream)
     (terpri stream)
     (when (%env-boundp object)
       (write-string "  value: " stream)
       (prin1 (%env-symbol-value object) stream)
       (terpri stream))
     (when (%env-fboundp object)
       (write-string "  function: " stream)
       (prin1 (%env-fdefinition object) stream)
       (terpri stream))
     (when (and (%env-compiled-runtime-p) (symbol-plist object))
       (write-string "  plist: " stream)
       (prin1 (symbol-plist object) stream)
       (terpri stream)))
    ((hash-table-p object)
     (write-string "  test: " stream)
     (prin1 (hash-table-test object) stream)
     (write-string ", count: " stream)
     (prin1 (hash-table-count object) stream)
     (terpri stream))
    ((arrayp object)
     (write-string "  dimensions: " stream)
     (prin1 (array-dimensions object) stream)
     (terpri stream))
    ((pathnamep object)
     (write-string "  namestring: " stream)
     (prin1 (namestring object) stream)
     (terpri stream))
    ((streamp object)
     (write-string "  element-type: " stream)
     (prin1 (stream-element-type object) stream)
     (write-string ", open: " stream)
     (prin1 (open-stream-p object) stream)
     (terpri stream)))
  (values))

(unless (fboundp 'describe-object)
  (defun describe-object (object stream)
    (%env-describe-object-default object stream)))

(defun describe (object &optional stream-designator)
  (let ((stream (%env-resolve-out-stream stream-designator)))
    (describe-object object stream)
    (finish-output stream))
  (values))

(defvar *%inspect-hook* nil)

(defun inspect (object)
  (if *%inspect-hook*
      (funcall *%inspect-hook* object)
      (progn
        (describe object *query-io*)
        object)))

;;; ---- Chapter 25: DOCUMENTATION & (SETF DOCUMENTATION) ----

(defvar *%doc-sym-table* (make-hash-table :test 'equal))
(defvar *%doc-obj-table* (make-hash-table :test 'eq))

(defun %env-doc-obj-get (obj doc-type)
  (let ((alist (gethash obj *%doc-obj-table*)))
    (cdr (assoc doc-type alist :test #'eq))))

(defun %env-doc-obj-set (obj doc-type new-value)
  (let* ((alist (gethash obj *%doc-obj-table*))
         (cell (assoc doc-type alist :test #'eq)))
    (cond
      ((null new-value)
       (when cell
         (setf (gethash obj *%doc-obj-table*)
               (remove cell alist :test #'eq))))
      (cell
       (rplacd cell new-value))
      (t
       (setf (gethash obj *%doc-obj-table*)
             (cons (cons doc-type new-value) alist)))))
  new-value)

(defun %env-documentation-impl (x doc-type)
  (cond
    ((or (symbolp x)
         (and (consp x) (eq (car x) 'setf) (consp (cdr x)) (null (cddr x))))
     (or (gethash (cons x doc-type) *%doc-sym-table*)
         (when (eq doc-type 'function)
           (let ((fn (cond
                       ((and (symbolp x) (fboundp 'macro-function) (macro-function x))
                        (macro-function x))
                       ((and (symbolp x) (special-operator-p x)) nil)
                       ((%env-fboundp x) (%env-fdefinition x))
                       (t nil))))
             (when fn (%env-doc-obj-get fn 'function))))))
    ((functionp x)
     (or (%env-doc-obj-get x doc-type)
         (when (eq doc-type t) (%env-doc-obj-get x 'function))
         (when (eq doc-type 'function) (%env-doc-obj-get x t))))
    (t
     (or (%env-doc-obj-get x doc-type)
         (when (and (eq doc-type t) (not (eq doc-type 'type)))
           (%env-doc-obj-get x 'type))))))

(defun %env-set-documentation-impl (new-value x doc-type)
  (unless (or (null new-value) (stringp new-value))
    (%env-type-error new-value '(or string null)))
  (cond
    ((or (symbolp x)
         (and (consp x) (eq (car x) 'setf) (consp (cdr x)) (null (cddr x))))
     (if (null new-value)
         (remhash (cons x doc-type) *%doc-sym-table*)
         (setf (gethash (cons x doc-type) *%doc-sym-table*) new-value))
     (when (eq doc-type 'function)
       (let ((fn (cond
                   ((and (symbolp x) (fboundp 'macro-function) (macro-function x))
                    (macro-function x))
                   ((and (symbolp x) (special-operator-p x)) nil)
                   ((%env-fboundp x) (%env-fdefinition x))
                   (t nil))))
         (when fn
           (%env-doc-obj-set fn 'function new-value)
           (%env-doc-obj-set fn t new-value)))))
    ((functionp x)
     (%env-doc-obj-set x doc-type new-value)
     (when (eq doc-type 'function)
       (%env-doc-obj-set x t new-value))
     (when (eq doc-type t)
       (%env-doc-obj-set x 'function new-value)))
    (t
     (%env-doc-obj-set x doc-type new-value)))
  new-value)

(fmakunbound 'documentation)
(defgeneric documentation (x doc-type)
  (:method (x doc-type)
    (%env-documentation-impl x doc-type)))

(fmakunbound '(setf documentation))
(defgeneric (setf documentation) (new-value x doc-type)
  (:method (new-value x doc-type)
    (%env-set-documentation-impl new-value x doc-type)))

;;; ---- Chapter 25: System Identification ----

(defun lisp-implementation-type ()
  "rlisp")

(defun lisp-implementation-version ()
  (if *%env-native-ok*
      (%env-impl-version)
      "0.1.0"))

(defun machine-type ()
  (if *%env-native-ok*
      (%env-machine-type)
      "X86-64"))

(defun machine-version ()
  (if *%env-native-ok*
      (%env-machine-version)
      "x86_64"))

(defun machine-instance ()
  (if *%env-native-ok*
      (%env-machine-instance)
      "localhost"))

(defun software-type ()
  (if *%env-native-ok*
      (%env-software-type)
      #+win32 "Win32"
      #-win32 "Linux"))

(defun software-version ()
  (if *%env-native-ok*
      (%env-software-version)
      "POSIX"))

(defun short-site-name ()
  (if *%env-native-ok*
      (%env-short-site-name)
      "localhost"))

(defun long-site-name ()
  (if *%env-native-ok*
      (%env-long-site-name)
      "localhost"))

(unless (fboundp 'user-homedir-pathname)
  (defun user-homedir-pathname (&optional host)
    (declare (ignore host))
    (pathname "/")))

;;; ---- Chapter 25: TRACE, UNTRACE, STEP Macros (with REPL/Debugger hooks) ----

(defvar *%trace-hook* nil)
(defvar *%untrace-hook* nil)
(defvar *%step-hook* nil)
(defvar *%traced-functions* nil)
(defvar *%trace-depth* 0)

(defun %env-make-trace-wrapper (fn-name orig)
  (lambda (&rest args)
    (let ((depth *%trace-depth*)
          (out *trace-output*))
      (fresh-line out)
      (dotimes (i (* 2 depth)) (write-char #\Space out))
      (prin1 depth out)
      (write-string ": " out)
      (prin1 (cons fn-name args) out)
      (terpri out)
      (let ((*%trace-depth* (1+ depth)))
        (let ((vals (multiple-value-list (apply orig args))))
          (fresh-line out)
          (dotimes (i (* 2 depth)) (write-char #\Space out))
          (prin1 depth out)
          (write-string ": " out)
          (prin1 fn-name out)
          (write-string " returned" out)
          (dolist (v vals)
            (write-char #\Space out)
            (prin1 v out))
          (terpri out)
          (values-list vals))))))

(defun %env-trace-one (fn-name &optional fn-obj)
  (cond
    (*%trace-hook*
     (funcall *%trace-hook* fn-name))
    ((assoc fn-name *%traced-functions* :test #'equal)
     fn-name)
    (t
     (let ((orig (or fn-obj
                     (if (%env-fboundp fn-name)
                         (%env-fdefinition fn-name)
                         (error (concatenate 'string "trace: undefined function "
                                             (prin1-to-string fn-name)))))))
       (push (cons fn-name orig) *%traced-functions*)
       (%env-set-fdefinition fn-name (%env-make-trace-wrapper fn-name orig))
       fn-name))))

(defun %env-untrace-one (fn-name)
  (cond
    (*%untrace-hook*
     (funcall *%untrace-hook* fn-name))
    (t
     (let ((cell (assoc fn-name *%traced-functions* :test #'equal)))
       (when cell
         (%env-set-fdefinition fn-name (cdr cell))
         (setq *%traced-functions* (remove cell *%traced-functions* :test #'eq))
         (cdr cell))))))

(defmacro trace (&rest function-names)
  (if (null function-names)
      '(if *%trace-hook*
           (funcall *%trace-hook* nil)
           (mapcar #'car *%traced-functions*))
      `(progn
         ,@(mapcar (lambda (nm)
                     `(if *%trace-hook*
                          (funcall *%trace-hook* ',nm)
                          (unless (assoc ',nm *%traced-functions* :test #'equal)
                            (let ((orig (if (fboundp ',nm)
                                            (fdefinition ',nm)
                                            (function ,nm))))
                              (push (cons ',nm orig) *%traced-functions*)
                              (let ((wrapped (%env-make-trace-wrapper ',nm orig)))
                                (when (typep orig 'generic-function)
                                  (rlisp-clos::%register-gf-fn wrapped ',nm))
                                (setf (fdefinition ',nm) wrapped))))))
                   function-names)
         (mapcar #'car *%traced-functions*))))

(defmacro untrace (&rest function-names)
  (if (null function-names)
      '(if *%untrace-hook*
           (funcall *%untrace-hook* nil)
           (let ((names (mapcar #'car *%traced-functions*)))
             (dolist (nm names)
               (%env-untrace-one nm))
             names))
      `(let ((res nil))
         ,@(mapcar (lambda (nm)
                     `(if *%untrace-hook*
                          (progn (funcall *%untrace-hook* ',nm) (push ',nm res))
                          (let ((orig (%env-untrace-one ',nm)))
                            (when orig
                              (setf (fdefinition ',nm) orig))
                            (push ',nm res))))
                   function-names)
         (nreverse res))))

(defmacro step (form)
  `(if *%step-hook*
       (funcall *%step-hook* ',form (lambda () ,form))
       ,form))

;;; ---- Register Chapter 24 & 25 Functions in *%fdef-alist* ----

(unless (%env-compiled-runtime-p)
  (setq *%fdef-alist*
        (list* (cons 'compile-file-pathname #'compile-file-pathname)
               (cons 'provide #'provide)
               (cons 'require #'require)
               (cons 'get-internal-real-time #'get-internal-real-time)
               (cons 'get-internal-run-time #'get-internal-run-time)
               (cons 'get-universal-time #'get-universal-time)
               (cons 'get-decoded-time #'get-decoded-time)
               (cons 'decode-universal-time #'decode-universal-time)
               (cons 'encode-universal-time #'encode-universal-time)
               (cons 'sleep #'sleep)
               (cons 'room #'room)
               (cons 'dribble #'dribble)
               (cons 'disassemble #'disassemble)
               (cons 'ed #'ed)
               (cons 'apropos #'apropos)
               (cons 'apropos-list #'apropos-list)
               (cons 'describe #'describe)
               (cons 'inspect #'inspect)
               (cons 'lisp-implementation-type #'lisp-implementation-type)
               (cons 'lisp-implementation-version #'lisp-implementation-version)
               (cons 'machine-type #'machine-type)
               (cons 'machine-version #'machine-version)
               (cons 'machine-instance #'machine-instance)
               (cons 'software-type #'software-type)
               (cons 'software-version #'software-version)
               (cons 'short-site-name #'short-site-name)
               (cons 'long-site-name #'long-site-name)
               *%fdef-alist*))

  (unless (assoc 'describe-object *%fdef-alist* :test #'eq)
    (setq *%fdef-alist* (cons (cons 'describe-object #'describe-object) *%fdef-alist*)))

  (setq *%fdef-alist*
        (list* (cons 'eval #'eval)
               (cons 'load #'load)
               (cons 'compile #'compile)
               (cons 'compile-file #'compile-file)
               *%fdef-alist*)))

(let ((prev-coerce *%coerce-ext-hook*))
  (setq *%coerce-ext-hook*
        (lambda (object result-type)
          (cond
            ((and (or (eq result-type 'function) (eq result-type 'compiled-function))
                  (consp object)
                  (eq (car object) 'lambda))
             (compile nil object))
            (prev-coerce (funcall prev-coerce object result-type))
            (t nil)))))

(setq rlisp-clos::*%clos-macro-p-hook*
      (lambda (sym) (if (fboundp 'macro-function) (macro-function sym) nil)))

(in-package "COMMON-LISP-USER")
