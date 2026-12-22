;;;; Gray Streams Extension (--ext=gray-streams, M27).
;;;; Implements David Gray's (1988) Fundamental Streams protocol in RLISP-GRAY
;;;; without modifying ANSI streams.lisp or leaking symbols into COMMON-LISP.
;;;; 100% eval-free (no EVAL, LOAD, COMPILE, COMPILE-FILE, READ).

(defpackage "RLISP-GRAY"
  (:use "COMMON-LISP")
  (:nicknames "GRAY-STREAMS" "GRAY")
  (:export
   ;; Fundamental Stream Classes
   "FUNDAMENTAL-STREAM"
   "FUNDAMENTAL-INPUT-STREAM"
   "FUNDAMENTAL-OUTPUT-STREAM"
   "FUNDAMENTAL-CHARACTER-STREAM"
   "FUNDAMENTAL-BINARY-STREAM"
   "FUNDAMENTAL-CHARACTER-INPUT-STREAM"
   "FUNDAMENTAL-CHARACTER-OUTPUT-STREAM"
   "FUNDAMENTAL-BINARY-INPUT-STREAM"
   "FUNDAMENTAL-BINARY-OUTPUT-STREAM"
   ;; Character Input Protocol GFs
   "STREAM-READ-CHAR"
   "STREAM-UNREAD-CHAR"
   "STREAM-READ-CHAR-NO-HANG"
   "STREAM-PEEK-CHAR"
   "STREAM-LISTEN"
   "STREAM-READ-LINE"
   "STREAM-CLEAR-INPUT"
   ;; Character Output Protocol GFs
   "STREAM-WRITE-CHAR"
   "STREAM-LINE-COLUMN"
   "STREAM-START-LINE-P"
   "STREAM-WRITE-STRING"
   "STREAM-TERPRI"
   "STREAM-FRESH-LINE"
   "STREAM-FINISH-OUTPUT"
   "STREAM-FORCE-OUTPUT"
   "STREAM-CLEAR-OUTPUT"
   "STREAM-ADVANCE-TO-COLUMN"
   "STREAM-LINE-LENGTH"
   ;; Binary & Sequence Protocol GFs
   "STREAM-READ-BYTE"
   "STREAM-WRITE-BYTE"
   "STREAM-READ-SEQUENCE"
   "STREAM-WRITE-SEQUENCE"
   "STREAM-FILE-POSITION"
   ;; Standard CL Stream GFs (re-exported from COMMON-LISP)
   "STREAM-ELEMENT-TYPE"
   "OPEN-STREAM-P"
   "INPUT-STREAM-P"
   "OUTPUT-STREAM-P"
   "INTERACTIVE-STREAM-P"
   "CLOSE"))

(in-package "RLISP-GRAY")

;;; ---- Register *features* entries for --ext=gray-streams ----

(defvar cl:*features* '(:ansi-cl :common-lisp :ieee-floating-point :rlisp))
(pushnew ':gray-streams cl:*features*)
(pushnew ':rlisp-gray cl:*features*)

;;; ---- Allow STANDARD-CLASS / FUNCALLABLE-STANDARD-CLASS to inherit CL:STREAM ----

(defvar *%gray-initialized* t)
(defvar *%gray-stream-cls* nil)
(defvar *%fundamental-stream-class* nil)

(defun %gray-ensure-init ()
  (unless *%gray-initialized*
    (cl::%ensure-subsys 7)))

(defun %gray-init-classes ()
  (let* ((stream-cls (find-class 'cl:stream))
         (std-cls (find-class 'standard-class))
         (fsc-cls (find-class 'rlisp-clos:funcallable-standard-class))
         (gf-cls (find-class 'generic-function))
         (vs-fn (fdefinition 'rlisp-clos:validate-superclass)))
    (if (rlisp-clos:subclassp (class-of vs-fn) gf-cls)
        (let ((m-cls (rlisp-clos:generic-function-method-class vs-fn))
              (spec-stream (rlisp-clos:intern-eql-specializer stream-cls)))
          (dolist (meta-cls (list std-cls fsc-cls))
            (cl:add-method
             vs-fn
             (make-instance
              m-cls
              :qualifiers nil
              :lambda-list '(class superclass)
              :specializers (list meta-cls spec-stream)
              :function (lambda (%a %nm)
                          (declare (ignore %a %nm))
                          t)))))
        (let ((prev-vs vs-fn))
          (defun rlisp-clos:validate-superclass (class superclass)
            (if (and (eq superclass stream-cls)
                     (let ((mc (class-of class)))
                       (or (eq mc std-cls) (eq mc fsc-cls))))
                t
                (funcall prev-vs class superclass))))))

  (defclass fundamental-stream (standard-object stream)
    ((%open-p :initform t :accessor %gray-open-p))
    (:documentation "Base class for user-defined Gray streams."))

  (defclass fundamental-input-stream (fundamental-stream) ()
    (:documentation "Base class for Gray input streams."))

  (defclass fundamental-output-stream (fundamental-stream) ()
    (:documentation "Base class for Gray output streams."))

  (defclass fundamental-character-stream (fundamental-stream) ()
    (:documentation "Base class for Gray character streams."))

  (defclass fundamental-binary-stream (fundamental-stream) ()
    (:documentation "Base class for Gray binary streams."))

  (defclass fundamental-character-input-stream
      (fundamental-input-stream fundamental-character-stream) ()
    (:documentation "Base class for Gray character input streams."))

  (defclass fundamental-character-output-stream
      (fundamental-output-stream fundamental-character-stream) ()
    (:documentation "Base class for Gray character output streams."))

  (defclass fundamental-binary-input-stream
      (fundamental-input-stream fundamental-binary-stream) ()
    (:documentation "Base class for Gray binary input streams."))

  (defclass fundamental-binary-output-stream
      (fundamental-output-stream fundamental-binary-stream) ()
    (:documentation "Base class for Gray binary output streams."))

  (setq *%gray-stream-cls* (find-class 'cl:stream))
  (setq *%fundamental-stream-class* (find-class 'fundamental-stream)))

;;; ---- SUBTYPEP Integration for FUNDAMENTAL-STREAM < STREAM ----

(let ((prev-sub cl::*%subtypep-ext-hook*))
  (labels ((as-class (spec)
             (cond
               ((rlisp-clos:class-p spec) spec)
               ((symbolp spec) (find-class spec nil))
               (t nil))))
    (setq cl::*%subtypep-ext-hook*
          (lambda (t1 t2 env)
            (let ((handled nil)
                  (result nil))
              (when *%gray-initialized*
                (let ((c1 (as-class t1))
                      (c2 (as-class t2))
                      (stream-cls *%gray-stream-cls*)
                      (fund-cls *%fundamental-stream-class*))
                  (cond
                    ((and c1 c2 fund-cls stream-cls
                          (rlisp-clos:subclassp c1 fund-cls)
                          (or (eq c2 stream-cls)
                              (rlisp-clos:subclassp c2 fund-cls)))
                     (setq result (cons (if (rlisp-clos:subclassp c1 c2) t nil) t)
                           handled t))
                    ((and c1 fund-cls (eq t2 t) (rlisp-clos:subclassp c1 fund-cls))
                     (setq result (cons t t)
                           handled t)))))
              (if handled
                  result
                  (if prev-sub
                      (funcall prev-sub t1 t2 env)
                      nil)))))))

;;; ---- Internal Predicates & Stream Designator Resolution ----

(defun %gray-stream-p (x)
  (and *%gray-initialized*
       (rlisp-clos::%rt-instance-p x)
       (rlisp-clos:subclassp (class-of x) *%fundamental-stream-class*)
       t))

(defun %resolve-input-designator (des)
  (cond
    ((null des) *standard-input*)
    ((eq des t) *terminal-io*)
    (t des)))

(defun %resolve-output-designator (des)
  (cond
    ((null des) *standard-output*)
    ((eq des t) *terminal-io*)
    (t des)))

(defun %ensure-gray-open (stream)
  (unless (open-stream-p stream)
    (error 'stream-error :stream stream)))

(defun %gray-whitespace-p (ch)
  (or (char= ch #\Space)
      (char= ch #\Tab)
      (char= ch #\Newline)
      (char= ch #\Return)
      (char= ch #\Page)))

;;; ---- Capture Pre-Existing CL Stream Definitions ----

(defvar *%prev-open-stream-p* (fdefinition 'cl:open-stream-p))
(defvar *%prev-input-stream-p* (fdefinition 'cl:input-stream-p))
(defvar *%prev-output-stream-p* (fdefinition 'cl:output-stream-p))
(defvar *%prev-interactive-stream-p* (fdefinition 'cl:interactive-stream-p))
(defvar *%prev-stream-element-type* (fdefinition 'cl:stream-element-type))
(defvar *%prev-close* (fdefinition 'cl:close))

(defvar *%prev-read-char* (fdefinition 'cl:read-char))
(defvar *%prev-read-char-no-hang* (fdefinition 'cl:read-char-no-hang))
(defvar *%prev-unread-char* (fdefinition 'cl:unread-char))
(defvar *%prev-peek-char* (fdefinition 'cl:peek-char))
(defvar *%prev-read-line* (fdefinition 'cl:read-line))
(defvar *%prev-listen* (fdefinition 'cl:listen))
(defvar *%prev-clear-input* (fdefinition 'cl:clear-input))
(defvar *%prev-write-char* (fdefinition 'cl:write-char))
(defvar *%prev-write-string* (fdefinition 'cl:write-string))
(defvar *%prev-write-line* (fdefinition 'cl:write-line))
(defvar *%prev-terpri* (fdefinition 'cl:terpri))
(defvar *%prev-fresh-line* (fdefinition 'cl:fresh-line))
(defvar *%prev-finish-output* (fdefinition 'cl:finish-output))
(defvar *%prev-force-output* (fdefinition 'cl:force-output))
(defvar *%prev-clear-output* (fdefinition 'cl:clear-output))
(defvar *%prev-read-byte* (fdefinition 'cl:read-byte))
(defvar *%prev-write-byte* (fdefinition 'cl:write-byte))
(defvar *%prev-read-sequence* (fdefinition 'cl:read-sequence))
(defvar *%prev-write-sequence* (fdefinition 'cl:write-sequence))
(defvar *%prev-prin1* (fdefinition 'cl:prin1))
(defvar *%prev-princ* (fdefinition 'cl:princ))
(defvar *%prev-print* (fdefinition 'cl:print))
(defvar *%prev-file-position* (fdefinition 'cl:file-position))

;;; ---- Standard CL Stream Predicates / Properties Upgraded to GFs ----

(defun %gray-init-gfs ()
  (fmakunbound 'cl:open-stream-p)
  (defgeneric cl:open-stream-p (stream))
(defmethod cl:open-stream-p ((stream fundamental-stream))
  (if (%gray-open-p stream) t nil))
(defmethod cl:open-stream-p ((stream t))
  (funcall *%prev-open-stream-p* stream))

(fmakunbound 'cl:input-stream-p)
(defgeneric cl:input-stream-p (stream))
(defmethod cl:input-stream-p ((stream fundamental-stream))
  nil)
(defmethod cl:input-stream-p ((stream fundamental-input-stream))
  t)
(defmethod cl:input-stream-p ((stream t))
  (funcall *%prev-input-stream-p* stream))

(fmakunbound 'cl:output-stream-p)
(defgeneric cl:output-stream-p (stream))
(defmethod cl:output-stream-p ((stream fundamental-stream))
  nil)
(defmethod cl:output-stream-p ((stream fundamental-output-stream))
  t)
(defmethod cl:output-stream-p ((stream t))
  (funcall *%prev-output-stream-p* stream))

(fmakunbound 'cl:interactive-stream-p)
(defgeneric cl:interactive-stream-p (stream))
(defmethod cl:interactive-stream-p ((stream fundamental-stream))
  nil)
(defmethod cl:interactive-stream-p ((stream t))
  (funcall *%prev-interactive-stream-p* stream))

(fmakunbound 'cl:stream-element-type)
(defgeneric cl:stream-element-type (stream))
(defmethod cl:stream-element-type ((stream fundamental-character-stream))
  'character)
(defmethod cl:stream-element-type ((stream t))
  (funcall *%prev-stream-element-type* stream))

(fmakunbound 'cl:close)
(defgeneric cl:close (stream &key abort))
(defmethod cl:close ((stream fundamental-stream) &key abort)
  (declare (ignore abort))
  (setf (%gray-open-p stream) nil)
  t)
(defmethod cl:close ((stream t) &key abort)
  (funcall *%prev-close* stream :abort abort))

;;; ---- Gray Stream Generic Functions & Default Methods ----

;;; Character Input
(defgeneric stream-read-char (stream))
(defgeneric stream-unread-char (stream character))
(defgeneric stream-read-char-no-hang (stream))
(defgeneric stream-peek-char (stream))
(defgeneric stream-listen (stream))
(defgeneric stream-read-line (stream))
(defgeneric stream-clear-input (stream))

(defmethod stream-read-char-no-hang ((stream fundamental-character-input-stream))
  (stream-read-char stream))

(defmethod stream-peek-char ((stream fundamental-character-input-stream))
  (let ((ch (stream-read-char stream)))
    (unless (eq ch :eof)
      (stream-unread-char stream ch))
    ch))

(defmethod stream-listen ((stream fundamental-character-input-stream))
  (let ((ch (stream-read-char-no-hang stream)))
    (cond
      ((or (null ch) (eq ch :eof)) nil)
      (t (stream-unread-char stream ch) t))))

(defmethod stream-read-line ((stream fundamental-character-input-stream))
  (let ((buf (make-array 32 :element-type 'character :fill-pointer 0 :adjustable t))
        (missing-nl nil))
    (tagbody
     lp
       (let ((ch (stream-read-char stream)))
         (cond
           ((eq ch :eof)
            (setq missing-nl t)
            (go done))
           ((char= ch #\Newline)
            (go done))
           (t
            (vector-push-extend ch buf)
            (go lp))))
     done)
    (let* ((n (length buf))
           (out (make-string n)))
      (dotimes (i n)
        (setf (char out i) (char buf i)))
      (values out missing-nl))))

(defmethod stream-clear-input ((stream fundamental-character-input-stream))
  nil)

;;; Character Output
(defgeneric stream-write-char (stream character))
(defgeneric stream-line-column (stream))
(defgeneric stream-start-line-p (stream))
(defgeneric stream-write-string (stream string &optional start end))
(defgeneric stream-terpri (stream))
(defgeneric stream-fresh-line (stream))
(defgeneric stream-finish-output (stream))
(defgeneric stream-force-output (stream))
(defgeneric stream-clear-output (stream))
(defgeneric stream-advance-to-column (stream column))
(defgeneric stream-line-length (stream))

(defmethod stream-line-column ((stream fundamental-character-output-stream))
  nil)

(defmethod stream-start-line-p ((stream fundamental-character-output-stream))
  (let ((col (stream-line-column stream)))
    (and col (zerop col))))

(defmethod stream-write-string ((stream fundamental-character-output-stream)
                                string &optional (start 0) end)
  (let ((fin (or end (length string)))
        (i start))
    (tagbody
     lp
       (when (< i fin)
         (stream-write-char stream (char string i))
         (setq i (1+ i))
         (go lp)))
    string))

(defmethod stream-terpri ((stream fundamental-character-output-stream))
  (stream-write-char stream #\Newline)
  nil)

(defmethod stream-fresh-line ((stream fundamental-character-output-stream))
  (if (stream-start-line-p stream)
      nil
      (progn
        (stream-terpri stream)
        t)))

(defmethod stream-finish-output ((stream fundamental-output-stream))
  nil)

(defmethod stream-force-output ((stream fundamental-output-stream))
  nil)

(defmethod stream-clear-output ((stream fundamental-output-stream))
  nil)

(defmethod stream-advance-to-column ((stream fundamental-character-output-stream) column)
  (let ((cur (stream-line-column stream)))
    (when cur
      (let ((diff (- column cur)))
        (when (> diff 0)
          (let ((i 0))
            (tagbody
             lp
               (when (< i diff)
                 (stream-write-char stream #\Space)
                 (setq i (1+ i))
                 (go lp))))))
      t)))

(defmethod stream-line-length ((stream fundamental-character-output-stream))
  nil)

;;; Binary & Sequence & Positioning
(defgeneric stream-read-byte (stream))
(defgeneric stream-write-byte (stream integer))
(defgeneric stream-read-sequence (stream sequence &optional start end))
(defgeneric stream-write-sequence (stream sequence &optional start end))
(defgeneric stream-file-position (stream &optional position-spec))

(defmethod stream-read-sequence ((stream fundamental-character-input-stream)
                                 (sequence sequence) &optional (start 0) end)
  (let ((fin (or end (length sequence)))
        (i start))
    (tagbody
     lp
       (when (< i fin)
         (let ((ch (stream-read-char stream)))
           (when (eq ch :eof)
             (go done))
           (setf (elt sequence i) ch)
           (setq i (1+ i))
           (go lp)))
     done)
    i))

(defmethod stream-read-sequence ((stream fundamental-binary-input-stream)
                                 (sequence sequence) &optional (start 0) end)
  (let ((fin (or end (length sequence)))
        (i start))
    (tagbody
     lp
       (when (< i fin)
         (let ((b (stream-read-byte stream)))
           (when (eq b :eof)
             (go done))
           (setf (elt sequence i) b)
           (setq i (1+ i))
           (go lp)))
     done)
    i))

(defmethod stream-write-sequence ((stream fundamental-character-output-stream)
                                  (sequence sequence) &optional (start 0) end)
  (let ((fin (or end (length sequence))))
    (if (stringp sequence)
        (stream-write-string stream sequence start fin)
        (let ((i start))
          (tagbody
           lp
             (when (< i fin)
               (stream-write-char stream (elt sequence i))
               (setq i (1+ i))
               (go lp)))))
    sequence))

(defmethod stream-write-sequence ((stream fundamental-binary-output-stream)
                                  (sequence sequence) &optional (start 0) end)
  (let ((fin (or end (length sequence)))
        (i start))
    (tagbody
     lp
       (when (< i fin)
         (stream-write-byte stream (elt sequence i))
         (setq i (1+ i))
         (go lp)))
    sequence))

(defmethod stream-file-position ((stream fundamental-stream)
                                 &optional (position-spec nil supplied-p))
  (declare (ignore position-spec supplied-p))
  nil))

;;; ---- Gray Dispatch Helpers for CL Stream Functions ----

(defun %gray-read-char (s eof-error-p eof-value)
  (%ensure-gray-open s)
  (let ((ch (stream-read-char s)))
    (if (eq ch :eof)
        (if eof-error-p
            (error 'end-of-file :stream s)
            eof-value)
        ch)))

(defun %gray-read-char-no-hang (s eof-error-p eof-value)
  (%ensure-gray-open s)
  (let ((ch (stream-read-char-no-hang s)))
    (if (eq ch :eof)
        (if eof-error-p
            (error 'end-of-file :stream s)
            eof-value)
        ch)))

(defun %gray-unread-char (character s)
  (%ensure-gray-open s)
  (stream-unread-char s character)
  nil)

(defun %gray-peek-char (peek-type s eof-error-p eof-value)
  (%ensure-gray-open s)
  (cond
    ((null peek-type)
     (let ((ch (stream-peek-char s)))
       (if (eq ch :eof)
           (if eof-error-p
               (error 'end-of-file :stream s)
               eof-value)
           ch)))
    ((eq peek-type t)
     (let ((res nil)
           (done nil))
       (tagbody
        lp
          (let ((ch (stream-read-char s)))
            (cond
              ((eq ch :eof)
               (if eof-error-p
                   (error 'end-of-file :stream s)
                   (setq res eof-value done t)))
              ((%gray-whitespace-p ch)
               (go lp))
              (t
               (stream-unread-char s ch)
               (setq res ch done t)))))
       (if done res nil)))
    ((characterp peek-type)
     (let ((res nil)
           (done nil))
       (tagbody
        lp
          (let ((ch (stream-read-char s)))
            (cond
              ((eq ch :eof)
               (if eof-error-p
                   (error 'end-of-file :stream s)
                   (setq res eof-value done t)))
              ((char= ch peek-type)
               (stream-unread-char s ch)
               (setq res ch done t))
              (t (go lp)))))
       (if done res nil)))
    (t (error 'type-error :datum peek-type :expected-type '(or null (eql t) character)))))

(defun %gray-read-line (s eof-error-p eof-value)
  (%ensure-gray-open s)
  (multiple-value-bind (line missing-nl-p) (stream-read-line s)
    (if (and missing-nl-p (= (length line) 0))
        (if eof-error-p
            (error 'end-of-file :stream s)
            (values eof-value t))
        (values line missing-nl-p))))

(defun %gray-listen (s)
  (%ensure-gray-open s)
  (if (stream-listen s) t nil))

(defun %gray-clear-input (s)
  (%ensure-gray-open s)
  (stream-clear-input s)
  nil)

(defun %gray-write-char (character s)
  (%ensure-gray-open s)
  (stream-write-char s character)
  character)

(defun %gray-write-string (string s start end)
  (%ensure-gray-open s)
  (stream-write-string s string start end)
  string)

(defun %gray-write-line (string s start end)
  (%ensure-gray-open s)
  (stream-write-string s string start end)
  (stream-terpri s)
  string)

(defun %gray-terpri (s)
  (%ensure-gray-open s)
  (stream-terpri s)
  nil)

(defun %gray-fresh-line (s)
  (%ensure-gray-open s)
  (if (stream-fresh-line s) t nil))

(defun %gray-finish-output (s)
  (%ensure-gray-open s)
  (stream-finish-output s)
  nil)

(defun %gray-force-output (s)
  (%ensure-gray-open s)
  (stream-force-output s)
  nil)

(defun %gray-clear-output (s)
  (%ensure-gray-open s)
  (stream-clear-output s)
  nil)

(defun %gray-read-byte (s eof-error-p eof-value)
  (%ensure-gray-open s)
  (let ((b (stream-read-byte s)))
    (if (eq b :eof)
        (if eof-error-p
            (error 'end-of-file :stream s)
            eof-value)
        b)))

(defun %gray-write-byte (byte s)
  (%ensure-gray-open s)
  (stream-write-byte s byte)
  byte)

(defun %gray-read-sequence (sequence s start end)
  (%ensure-gray-open s)
  (stream-read-sequence s sequence start end))

(defun %gray-write-sequence (sequence s start end)
  (%ensure-gray-open s)
  (stream-write-sequence s sequence start end))

;;; ---- Populate cl::*%gray-stream-dispatch* Hook ----

(setq cl::*%gray-stream-dispatch*
      (lambda (op stream &rest args)
        (case op
          (:streamp (%gray-stream-p stream))
          (:input-stream-p
           (if (%gray-stream-p stream)
               (cl:input-stream-p stream)
               (error 'type-error :datum stream :expected-type 'stream)))
          (:output-stream-p
           (if (%gray-stream-p stream)
               (cl:output-stream-p stream)
               (error 'type-error :datum stream :expected-type 'stream)))
          (:open-stream-p
           (if (%gray-stream-p stream)
               (cl:open-stream-p stream)
               (error 'type-error :datum stream :expected-type 'stream)))
          (:interactive-stream-p
           (if (%gray-stream-p stream)
               (cl:interactive-stream-p stream)
               (error 'type-error :datum stream :expected-type 'stream)))
          (:stream-element-type
           (if (%gray-stream-p stream)
               (cl:stream-element-type stream)
               (error 'type-error :datum stream :expected-type 'stream)))
          (:stream-external-format
           (if (%gray-stream-p stream)
               :default
               (error 'type-error :datum stream :expected-type 'stream)))
          (:close
           (if (%gray-stream-p stream)
               (cl:close stream :abort (car args))
               (error 'type-error :datum stream :expected-type 'stream)))
          (:read-char
           (%gray-read-char stream (car args) (cadr args)))
          (:read-char-no-hang
           (%gray-read-char-no-hang stream (car args) (cadr args)))
          (:unread-char
           (%gray-unread-char (car args) stream))
          (:peek-char
           (%gray-peek-char (car args) stream (cadr args) (caddr args)))
          (:read-line
           (%gray-read-line stream (car args) (cadr args)))
          (:listen
           (%gray-listen stream))
          (:clear-input
           (%gray-clear-input stream))
          (:write-char
           (%gray-write-char (car args) stream))
          (:write-string
           (%gray-write-string (car args) stream (cadr args) (caddr args)))
          (:write-line
           (%gray-write-line (car args) stream (cadr args) (caddr args)))
          (:terpri
           (%gray-terpri stream))
          (:fresh-line
           (%gray-fresh-line stream))
          (:finish-output
           (%gray-finish-output stream))
          (:force-output
           (%gray-force-output stream))
          (:clear-output
           (%gray-clear-output stream))
          (:read-byte
           (%gray-read-byte stream (car args) (cadr args)))
          (:write-byte
           (%gray-write-byte (car args) stream))
          (:read-sequence
           (%gray-read-sequence (car args) stream (cadr args) (caddr args)))
          (:write-sequence
           (%gray-write-sequence (car args) stream (cadr args) (caddr args)))
          (:file-position
           (if (%gray-stream-p stream)
               (if args
                   (stream-file-position stream (car args))
                   (stream-file-position stream))
               (error 'type-error :datum stream :expected-type 'stream)))
          (otherwise
           (error "Unknown Gray stream dispatch op")))))

;;; ---- Wrap Chapter 21 Functions for Gray Stream Delegation ----

(declaim (notinline
           cl:read-char cl:read-char-no-hang cl:unread-char cl:peek-char
           cl:read-line cl:listen cl:clear-input
           cl:write-char cl:write-string cl:write-line cl:terpri cl:fresh-line
           cl:finish-output cl:force-output cl:clear-output
           cl:read-byte cl:write-byte cl:read-sequence cl:write-sequence
           cl:prin1 cl:princ cl:print cl:file-position))

(defun cl:read-char (&optional input-stream (eof-error-p t) eof-value recursive-p)
  (let ((s (%resolve-input-designator input-stream)))
    (if (%gray-stream-p s)
        (%gray-read-char s eof-error-p eof-value)
        (funcall *%prev-read-char* input-stream eof-error-p eof-value recursive-p))))

(defun cl:read-char-no-hang (&optional input-stream (eof-error-p t) eof-value recursive-p)
  (let ((s (%resolve-input-designator input-stream)))
    (if (%gray-stream-p s)
        (%gray-read-char-no-hang s eof-error-p eof-value)
        (funcall *%prev-read-char-no-hang* input-stream eof-error-p eof-value recursive-p))))

(defun cl:unread-char (character &optional input-stream)
  (let ((s (%resolve-input-designator input-stream)))
    (if (%gray-stream-p s)
        (%gray-unread-char character s)
        (funcall *%prev-unread-char* character input-stream))))

(defun cl:peek-char (&optional peek-type input-stream (eof-error-p t) eof-value recursive-p)
  (let ((s (%resolve-input-designator input-stream)))
    (if (%gray-stream-p s)
        (%gray-peek-char peek-type s eof-error-p eof-value)
        (funcall *%prev-peek-char* peek-type input-stream eof-error-p eof-value recursive-p))))

(defun cl:read-line (&optional input-stream (eof-error-p t) eof-value recursive-p)
  (let ((s (%resolve-input-designator input-stream)))
    (if (%gray-stream-p s)
        (%gray-read-line s eof-error-p eof-value)
        (funcall *%prev-read-line* input-stream eof-error-p eof-value recursive-p))))

(defun cl:listen (&optional input-stream)
  (let ((s (%resolve-input-designator input-stream)))
    (if (%gray-stream-p s)
        (%gray-listen s)
        (funcall *%prev-listen* input-stream))))

(defun cl:clear-input (&optional input-stream)
  (let ((s (%resolve-input-designator input-stream)))
    (if (%gray-stream-p s)
        (%gray-clear-input s)
        (funcall *%prev-clear-input* input-stream))))

(defun cl:write-char (character &optional output-stream)
  (let ((s (%resolve-output-designator output-stream)))
    (if (%gray-stream-p s)
        (%gray-write-char character s)
        (funcall *%prev-write-char* character output-stream))))

(defun cl:write-string (string &optional output-stream &key (start 0) end)
  (let ((s (%resolve-output-designator output-stream)))
    (if (%gray-stream-p s)
        (%gray-write-string string s start end)
        (funcall *%prev-write-string* string output-stream :start start :end end))))

(defun cl:write-line (string &optional output-stream &key (start 0) end)
  (let ((s (%resolve-output-designator output-stream)))
    (if (%gray-stream-p s)
        (%gray-write-line string s start end)
        (funcall *%prev-write-line* string output-stream :start start :end end))))

(defun cl:terpri (&optional output-stream)
  (let ((s (%resolve-output-designator output-stream)))
    (if (%gray-stream-p s)
        (%gray-terpri s)
        (funcall *%prev-terpri* output-stream))))

(defun cl:fresh-line (&optional output-stream)
  (let ((s (%resolve-output-designator output-stream)))
    (if (%gray-stream-p s)
        (%gray-fresh-line s)
        (funcall *%prev-fresh-line* output-stream))))

(defun cl:finish-output (&optional output-stream)
  (let ((s (%resolve-output-designator output-stream)))
    (if (%gray-stream-p s)
        (%gray-finish-output s)
        (funcall *%prev-finish-output* output-stream))))

(defun cl:force-output (&optional output-stream)
  (let ((s (%resolve-output-designator output-stream)))
    (if (%gray-stream-p s)
        (%gray-force-output s)
        (funcall *%prev-force-output* output-stream))))

(defun cl:clear-output (&optional output-stream)
  (let ((s (%resolve-output-designator output-stream)))
    (if (%gray-stream-p s)
        (%gray-clear-output s)
        (funcall *%prev-clear-output* output-stream))))

(defun cl:read-byte (stream &optional (eof-error-p t) eof-value)
  (if (%gray-stream-p stream)
      (%gray-read-byte stream eof-error-p eof-value)
      (funcall *%prev-read-byte* stream eof-error-p eof-value)))

(defun cl:write-byte (byte stream)
  (if (%gray-stream-p stream)
      (%gray-write-byte byte stream)
      (funcall *%prev-write-byte* byte stream)))

(defun cl:read-sequence (sequence stream &key (start 0) end)
  (if (%gray-stream-p stream)
      (%gray-read-sequence sequence stream start end)
      (funcall *%prev-read-sequence* sequence stream :start start :end end)))

(defun cl:write-sequence (sequence stream &key (start 0) end)
  (if (%gray-stream-p stream)
      (%gray-write-sequence sequence stream start end)
      (funcall *%prev-write-sequence* sequence stream :start start :end end)))

(defun cl:prin1 (object &optional output-stream)
  (let ((s (%resolve-output-designator output-stream)))
    (if (%gray-stream-p s)
        (progn
          (if (rlisp-clos::%rt-instance-p object)
              (print-object object s)
              (cl:write-string (prin1-to-string object) s))
          object)
        (funcall *%prev-prin1* object output-stream))))

(defun cl:princ (object &optional output-stream)
  (let ((s (%resolve-output-designator output-stream)))
    (if (%gray-stream-p s)
        (progn
          (if (rlisp-clos::%rt-instance-p object)
              (let ((*print-escape* nil))
                (print-object object s))
              (cl:write-string (princ-to-string object) s))
          object)
        (funcall *%prev-princ* object output-stream))))

(defun cl:print (object &optional output-stream)
  (let ((s (%resolve-output-designator output-stream)))
    (if (%gray-stream-p s)
        (progn
          (cl:terpri s)
          (cl:prin1 object s)
          (cl:write-char #\Space s)
          object)
        (funcall *%prev-print* object output-stream))))

(defun cl:file-position (stream &optional (position-spec nil supplied-p))
  (if (%gray-stream-p stream)
      (if supplied-p
          (stream-file-position stream position-spec)
          (stream-file-position stream))
      (if supplied-p
          (funcall *%prev-file-position* stream position-spec)
          (funcall *%prev-file-position* stream))))

;;; ---- Register Updated CL Stream Entries in *%fdef-alist* ----

(defun %gray-init ()
  (setq *%gray-initialized* t)
  (%gray-init-classes)
  (%gray-init-gfs))

(if (cl::%ctrl-compiled-runtime-p)
    (progn
      (setq *%gray-initialized* nil)
      (cl::%register-subsys 7 #'%gray-init))
    (%gray-init))

(unless (cl::%ctrl-compiled-runtime-p)
  (dolist (pair
           (list (cons 'cl:open-stream-p #'cl:open-stream-p)
                 (cons 'cl:input-stream-p #'cl:input-stream-p)
                 (cons 'cl:output-stream-p #'cl:output-stream-p)
                 (cons 'cl:interactive-stream-p #'cl:interactive-stream-p)
                 (cons 'cl:stream-element-type #'cl:stream-element-type)
                 (cons 'cl:close #'cl:close)
                 (cons 'cl:read-char #'cl:read-char)
                 (cons 'cl:read-char-no-hang #'cl:read-char-no-hang)
                 (cons 'cl:unread-char #'cl:unread-char)
                 (cons 'cl:peek-char #'cl:peek-char)
                 (cons 'cl:read-line #'cl:read-line)
                 (cons 'cl:listen #'cl:listen)
                 (cons 'cl:clear-input #'cl:clear-input)
                 (cons 'cl:write-char #'cl:write-char)
                 (cons 'cl:write-string #'cl:write-string)
                 (cons 'cl:write-line #'cl:write-line)
                 (cons 'cl:terpri #'cl:terpri)
                 (cons 'cl:fresh-line #'cl:fresh-line)
                 (cons 'cl:finish-output #'cl:finish-output)
                 (cons 'cl:force-output #'cl:force-output)
                 (cons 'cl:clear-output #'cl:clear-output)
                 (cons 'cl:read-byte #'cl:read-byte)
                 (cons 'cl:write-byte #'cl:write-byte)
                 (cons 'cl:read-sequence #'cl:read-sequence)
                 (cons 'cl:write-sequence #'cl:write-sequence)
                 (cons 'cl:prin1 #'cl:prin1)
                 (cons 'cl:princ #'cl:princ)
                 (cons 'cl:print #'cl:print)
                 (cons 'cl:file-position #'cl:file-position)))
    (cl::%clear-fmakunbound (car pair))
    (cl::%set-fdef-entry (car pair) (cdr pair))))

(in-package "COMMON-LISP")
