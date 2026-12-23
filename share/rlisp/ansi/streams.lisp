;;;; ANSI Common Lisp Chapter 21: Streams (M22).
;;;; Loaded after pathnames.lisp.
;;;; Keep this file 100% eval-free (no EVAL, LOAD, COMPILE, MACROEXPAND, READ).

(in-package "COMMON-LISP")

;;; ---- Standard Stream Special Variables (CLHS §21.1.2) ----

(defvar *standard-input* ($stream-std-var :standard-input))
(defvar *standard-output* ($stream-std-var :standard-output))
(defvar *error-output* ($stream-std-var :error-output))
(defvar *trace-output* ($stream-std-var :trace-output))
(defvar *terminal-io* ($stream-std-var :terminal-io))
(defvar *debug-io* ($stream-std-var :debug-io))
(defvar *query-io* ($stream-std-var :query-io))

;;; Internal Gray-stream extension hook (populated by M27 outside ANSI pkg).
(defvar *%gray-stream-dispatch* nil)

;;; ---- Primitive captures & notinline declarations ----

(defun %strm-prim-streamp (x) (streamp x))
(defun %strm-prim-input-stream-p (s) (input-stream-p s))
(defun %strm-prim-output-stream-p (s) (output-stream-p s))
(defun %strm-prim-open-stream-p (s) (open-stream-p s))
(defun %strm-prim-interactive-stream-p (s) (interactive-stream-p s))
(defun %strm-prim-element-type (s) (stream-element-type s))
(defun %strm-prim-external-format (s) (stream-external-format s))
(defun %strm-prim-make-str-in (str start end) (make-string-input-stream str start end))
(defun %strm-prim-get-out-str (s) (get-output-stream-string s))
(defun %strm-prim-make-syn (sym) (make-synonym-stream sym))
(defun %strm-prim-syn-sym (s) (synonym-stream-symbol s))
(defun %strm-prim-broad-streams (s) (broadcast-stream-streams s))
(defun %strm-prim-concat-streams (s) (concatenated-stream-streams s))
(defun %strm-prim-make-twoway (in out) (make-two-way-stream in out))
(defun %strm-prim-twoway-in (s) (two-way-stream-input-stream s))
(defun %strm-prim-twoway-out (s) (two-way-stream-output-stream s))
(defun %strm-prim-make-echo (in out) (make-echo-stream in out))
(defun %strm-prim-echo-in (s) (echo-stream-input-stream s))
(defun %strm-prim-echo-out (s) (echo-stream-output-stream s))
(defun %strm-prim-file-length (s) (file-length s))
(defun %strm-prim-file-pos-get (s) (file-position s))
(defun %strm-prim-file-pos-set (s pos) (file-position s pos))
(defun %strm-prim-file-str-len (s obj) (file-string-length s obj))
(defun %strm-prim-err-stream (c) (stream-error-stream c))

(declaim (notinline
           streamp input-stream-p output-stream-p open-stream-p
           interactive-stream-p stream-element-type stream-external-format
           open close
           make-string-input-stream make-string-output-stream
           get-output-stream-string
           make-synonym-stream synonym-stream-symbol
           make-broadcast-stream broadcast-stream-streams
           make-concatenated-stream concatenated-stream-streams
           make-two-way-stream two-way-stream-input-stream
           two-way-stream-output-stream
           make-echo-stream echo-stream-input-stream
           echo-stream-output-stream
           stream-error-stream file-length file-position file-string-length
           read-char read-char-no-hang unread-char peek-char read-line
           listen clear-input
           write-char write-string write-line terpri fresh-line
           finish-output force-output clear-output
           read-byte write-byte read-sequence write-sequence
           print prin1 princ
           y-or-n-p yes-or-no-p))

;;; ---- Stream Predicates & Properties ----

(defun streamp (object)
  (or (%strm-prim-streamp object)
      (and *%gray-stream-dispatch*
           (funcall *%gray-stream-dispatch* :streamp object))))

(defun input-stream-p (stream)
  (if (%strm-prim-streamp stream)
      (%strm-prim-input-stream-p stream)
      (if *%gray-stream-dispatch*
          (funcall *%gray-stream-dispatch* :input-stream-p stream)
          (error 'type-error :datum stream :expected-type 'stream))))

(defun output-stream-p (stream)
  (if (%strm-prim-streamp stream)
      (%strm-prim-output-stream-p stream)
      (if *%gray-stream-dispatch*
          (funcall *%gray-stream-dispatch* :output-stream-p stream)
          (error 'type-error :datum stream :expected-type 'stream))))

(defun open-stream-p (stream)
  (if (%strm-prim-streamp stream)
      (%strm-prim-open-stream-p stream)
      (if *%gray-stream-dispatch*
          (funcall *%gray-stream-dispatch* :open-stream-p stream)
          (error 'type-error :datum stream :expected-type 'stream))))

(defun interactive-stream-p (stream)
  (if (%strm-prim-streamp stream)
      (%strm-prim-interactive-stream-p stream)
      (if *%gray-stream-dispatch*
          (funcall *%gray-stream-dispatch* :interactive-stream-p stream)
          (error 'type-error :datum stream :expected-type 'stream))))

(defun stream-element-type (stream)
  (if (%strm-prim-streamp stream)
      (%strm-prim-element-type stream)
      (if *%gray-stream-dispatch*
          (funcall *%gray-stream-dispatch* :stream-element-type stream)
          (error 'type-error :datum stream :expected-type 'stream))))

(defun stream-external-format (stream)
  (if (%strm-prim-streamp stream)
      (%strm-prim-external-format stream)
      (if *%gray-stream-dispatch*
          (funcall *%gray-stream-dispatch* :stream-external-format stream)
          (error 'type-error :datum stream :expected-type 'stream))))

(defun stream-error-stream (condition)
  (%strm-prim-err-stream condition))

;;; ---- OPEN and CLOSE ----

(defun %parse-open-element-type (et)
  (cond
    ((or (eq et 'character) (eq et 'base-char) (eq et 'standard-char)
         (eq et 'extended-char) (eq et :default))
     (values 0 nil t))
    ((eq et 'unsigned-byte) (values 8 nil nil))
    ((eq et 'signed-byte) (values 8 t nil))
    ((eq et 'bit) (values 8 nil nil))
    ((and (consp et) (eq (car et) 'unsigned-byte))
     (let ((bits (cadr et)))
       (unless (and (integerp bits) (> bits 0))
         (error 'type-error :datum et :expected-type 'type-specifier))
       (values bits nil nil)))
    ((and (consp et) (eq (car et) 'signed-byte))
     (let ((bits (cadr et)))
       (unless (and (integerp bits) (> bits 0))
         (error 'type-error :datum et :expected-type 'type-specifier))
       (values bits t nil)))
    ((and (consp et) (eq (car et) 'mod) (integerp (cadr et)) (> (cadr et) 0))
     (let* ((n (1- (cadr et)))
            (bits (max 1 (integer-length n))))
       (values (* 8 (ceiling bits 8)) nil nil)))
    ((and (consp et) (eq (car et) 'integer) (integerp (cadr et)) (integerp (caddr et)))
     (let ((lo (cadr et))
           (hi (caddr et)))
       (if (>= lo 0)
           (let ((bits (max 1 (integer-length (max 1 hi)))))
             (values (* 8 (ceiling bits 8)) nil nil))
           (let ((bits (max 2 (1+ (max (integer-length (1- (- lo)))
                                       (integer-length (max 0 hi)))))))
             (values (* 8 (ceiling bits 8)) t nil)))))
    ((subtypep et 'character) (values 0 nil t))
    ((subtypep et '(unsigned-byte 8)) (values 8 nil nil))
    ((subtypep et '(unsigned-byte 16)) (values 16 nil nil))
    ((subtypep et '(unsigned-byte 32)) (values 32 nil nil))
    ((subtypep et '(unsigned-byte 64)) (values 64 nil nil))
    ((subtypep et '(signed-byte 8)) (values 8 t nil))
    ((subtypep et '(signed-byte 16)) (values 16 t nil))
    ((subtypep et '(signed-byte 32)) (values 32 t nil))
    ((subtypep et '(signed-byte 64)) (values 64 t nil))
    (t (error 'type-error :datum et :expected-type 'type-specifier))))

(defun %check-open-keyword (val valid)
  (unless (member val valid :test #'eq)
    (error 'type-error :datum val :expected-type (cons 'member valid))))

(defun open (filespec &key (direction :input)
                           (element-type 'character)
                           (if-exists :default if-exists-supplied-p)
                           (if-does-not-exist :default if-dne-supplied-p)
                           (external-format :default))
  (%check-open-keyword direction '(:input :output :io :probe))
  (when if-exists-supplied-p
    (%check-open-keyword if-exists '(:error :new-version :rename :rename-and-delete
                                     :overwrite :append :supersede nil)))
  (when if-dne-supplied-p
    (%check-open-keyword if-does-not-exist '(:error :create nil)))
  (let* ((merged (merge-pathnames filespec))
         (phys (if (typep merged 'logical-pathname)
                   (translate-logical-pathname merged)
                   merged)))
    (when (wild-pathname-p phys)
      (error 'file-error :pathname phys))
    (multiple-value-bind (bits signed-p char-p) (%parse-open-element-type element-type)
      (let ((eff-fmt (if (eq external-format :default) :utf-8 external-format)))
        ($stream-open (if (typep merged 'logical-pathname) merged (namestring phys))
                      direction bits signed-p char-p
                      if-exists if-does-not-exist eff-fmt)))))

(defun close (stream &key abort)
  (if (%strm-prim-streamp stream)
      ($stream-close stream (if abort t nil))
      (if *%gray-stream-dispatch*
          (funcall *%gray-stream-dispatch* :close stream abort)
          (error 'type-error :datum stream :expected-type 'stream))))

;;; ---- String & Composite Stream Constructors & Accessors ----

(defun make-string-input-stream (string &optional (start 0) end)
  (%strm-prim-make-str-in string start end))

(defun make-string-output-stream (&key (element-type 'character))
  ($stream-make-string-output element-type))

(defun get-output-stream-string (string-output-stream)
  (%strm-prim-get-out-str string-output-stream))

(defun make-synonym-stream (symbol)
  (%strm-prim-make-syn symbol))

(defun synonym-stream-symbol (synonym-stream)
  (%strm-prim-syn-sym synonym-stream))

(defun make-broadcast-stream (&rest streams)
  ($stream-make-broadcast streams))

(defun broadcast-stream-streams (broadcast-stream)
  (%strm-prim-broad-streams broadcast-stream))

(defun make-concatenated-stream (&rest input-streams)
  ($stream-make-concatenated input-streams))

(defun concatenated-stream-streams (concatenated-stream)
  (%strm-prim-concat-streams concatenated-stream))

(defun make-two-way-stream (input-stream output-stream)
  (%strm-prim-make-twoway input-stream output-stream))

(defun two-way-stream-input-stream (two-way-stream)
  (%strm-prim-twoway-in two-way-stream))

(defun two-way-stream-output-stream (two-way-stream)
  (%strm-prim-twoway-out two-way-stream))

(defun make-echo-stream (input-stream output-stream)
  (%strm-prim-make-echo input-stream output-stream))

(defun echo-stream-input-stream (echo-stream)
  (%strm-prim-echo-in echo-stream))

(defun echo-stream-output-stream (echo-stream)
  (%strm-prim-echo-out echo-stream))

;;; ---- File Positioning & Query Functions ----

(defun %strm-resolve-in (des)
  (cond
    ((null des) *standard-input*)
    ((eq des t) *terminal-io*)
    (t des)))

(defun %strm-resolve-out (des)
  (cond
    ((null des) *standard-output*)
    ((eq des t) *terminal-io*)
    (t des)))

(defun file-length (stream)
  (%strm-prim-file-length stream))

(defun file-position (stream &optional (position-spec nil supplied-p))
  (if (and (not (%strm-prim-streamp stream)) *%gray-stream-dispatch*)
      (if supplied-p
          (funcall *%gray-stream-dispatch* :file-position stream position-spec)
          (funcall *%gray-stream-dispatch* :file-position stream))
      (if supplied-p
          (%strm-prim-file-pos-set stream position-spec)
          (%strm-prim-file-pos-get stream))))

(defun file-string-length (stream object)
  (%strm-prim-file-str-len stream object))

;;; ---- Character I/O ----

(defun read-char (&optional input-stream (eof-error-p t) eof-value recursive-p)
  (let ((s (%strm-resolve-in input-stream)))
    (if (and (not (%strm-prim-streamp s)) *%gray-stream-dispatch*)
        (funcall *%gray-stream-dispatch* :read-char s eof-error-p eof-value)
        ($stream-read-char input-stream eof-error-p eof-value recursive-p))))

(defun read-char-no-hang (&optional input-stream (eof-error-p t) eof-value recursive-p)
  (let ((s (%strm-resolve-in input-stream)))
    (if (and (not (%strm-prim-streamp s)) *%gray-stream-dispatch*)
        (funcall *%gray-stream-dispatch* :read-char-no-hang s eof-error-p eof-value)
        ($stream-read-char-no-hang input-stream eof-error-p eof-value recursive-p))))

(defun unread-char (character &optional input-stream)
  (let ((s (%strm-resolve-in input-stream)))
    (if (and (not (%strm-prim-streamp s)) *%gray-stream-dispatch*)
        (funcall *%gray-stream-dispatch* :unread-char s character)
        ($stream-unread-char character input-stream))))

(defun peek-char (&optional peek-type input-stream (eof-error-p t) eof-value recursive-p)
  (let ((s (%strm-resolve-in input-stream)))
    (if (and (not (%strm-prim-streamp s)) *%gray-stream-dispatch*)
        (funcall *%gray-stream-dispatch* :peek-char s peek-type eof-error-p eof-value)
        ($stream-peek-char peek-type input-stream eof-error-p eof-value recursive-p))))

(defun read-line (&optional input-stream (eof-error-p t) eof-value recursive-p)
  (let ((s (%strm-resolve-in input-stream)))
    (if (and (not (%strm-prim-streamp s)) *%gray-stream-dispatch*)
        (funcall *%gray-stream-dispatch* :read-line s eof-error-p eof-value)
        (let ((pair ($stream-read-line-pair input-stream eof-error-p eof-value recursive-p)))
          (values (car pair) (cdr pair))))))

(defun listen (&optional input-stream)
  (let ((s (%strm-resolve-in input-stream)))
    (if (and (not (%strm-prim-streamp s)) *%gray-stream-dispatch*)
        (funcall *%gray-stream-dispatch* :listen s)
        ($stream-listen input-stream))))

(defun clear-input (&optional input-stream)
  (let ((s (%strm-resolve-in input-stream)))
    (if (and (not (%strm-prim-streamp s)) *%gray-stream-dispatch*)
        (funcall *%gray-stream-dispatch* :clear-input s)
        ($stream-clear-input input-stream))))

(defun write-char (character &optional output-stream)
  (let ((s (%strm-resolve-out output-stream)))
    (if (and (not (%strm-prim-streamp s)) *%gray-stream-dispatch*)
        (funcall *%gray-stream-dispatch* :write-char s character)
        ($stream-write-char character output-stream))))

(defun write-string (string &optional output-stream &key (start 0) end)
  (let ((s (%strm-resolve-out output-stream)))
    (if (and (not (%strm-prim-streamp s)) *%gray-stream-dispatch*)
        (funcall *%gray-stream-dispatch* :write-string s string start end)
        ($stream-write-string string output-stream start end))))

(defun write-line (string &optional output-stream &key (start 0) end)
  (let ((s (%strm-resolve-out output-stream)))
    (if (and (not (%strm-prim-streamp s)) *%gray-stream-dispatch*)
        (funcall *%gray-stream-dispatch* :write-line s string start end)
        ($stream-write-line string output-stream start end))))

(defun terpri (&optional output-stream)
  (let ((s (%strm-resolve-out output-stream)))
    (if (and (not (%strm-prim-streamp s)) *%gray-stream-dispatch*)
        (funcall *%gray-stream-dispatch* :terpri s)
        ($stream-terpri output-stream))))

(defun fresh-line (&optional output-stream)
  (let ((s (%strm-resolve-out output-stream)))
    (if (and (not (%strm-prim-streamp s)) *%gray-stream-dispatch*)
        (funcall *%gray-stream-dispatch* :fresh-line s)
        ($stream-fresh-line output-stream))))

(defun finish-output (&optional output-stream)
  (let ((s (%strm-resolve-out output-stream)))
    (if (and (not (%strm-prim-streamp s)) *%gray-stream-dispatch*)
        (funcall *%gray-stream-dispatch* :finish-output s)
        ($stream-finish-output output-stream))))

(defun force-output (&optional output-stream)
  (let ((s (%strm-resolve-out output-stream)))
    (if (and (not (%strm-prim-streamp s)) *%gray-stream-dispatch*)
        (funcall *%gray-stream-dispatch* :force-output s)
        ($stream-force-output output-stream))))

(defun clear-output (&optional output-stream)
  (let ((s (%strm-resolve-out output-stream)))
    (if (and (not (%strm-prim-streamp s)) *%gray-stream-dispatch*)
        (funcall *%gray-stream-dispatch* :clear-output s)
        ($stream-clear-output output-stream))))

(defun prin1 (object &optional output-stream)
  ($stream-prin1 object output-stream))

(defun princ (object &optional output-stream)
  ($stream-princ object output-stream))

(defun print (object &optional output-stream)
  ($stream-print object output-stream))

;;; ---- Binary & Sequence I/O ----

(defun read-byte (stream &optional (eof-error-p t) eof-value)
  (if (and (not (%strm-prim-streamp stream)) *%gray-stream-dispatch*)
      (funcall *%gray-stream-dispatch* :read-byte stream eof-error-p eof-value)
      ($stream-read-byte stream eof-error-p eof-value)))

(defun write-byte (byte stream)
  (if (and (not (%strm-prim-streamp stream)) *%gray-stream-dispatch*)
      (funcall *%gray-stream-dispatch* :write-byte stream byte)
      ($stream-write-byte byte stream)))

(defun %char-element-type-p (et)
  (or (eq et 'character) (eq et 'base-char) (eq et 'standard-char) (eq et 'extended-char)))

(defun read-sequence (sequence stream &key (start 0) end)
  (if (and (not (%strm-prim-streamp stream)) *%gray-stream-dispatch*)
      (funcall *%gray-stream-dispatch* :read-sequence stream sequence start end)
      (let ((res ($stream-read-sequence sequence stream start end)))
        (if (eq res :fallback)
            (let* ((len (length sequence))
                   (fin (if end end len))
                   (char-p (%char-element-type-p (stream-element-type stream)))
                   (eof-tok (cons nil nil))
                   (i start))
              (unless (and (integerp start) (<= 0 start) (<= start fin) (<= fin len))
                (error "read-sequence: invalid :start/:end bounds"))
              (tagbody
               lp
                (when (< i fin)
                  (let ((elem (if char-p
                                  (read-char stream nil eof-tok)
                                  (read-byte stream nil eof-tok))))
                    (when (eq elem eof-tok)
                      (go done))
                    (setf (elt sequence i) elem)
                    (setq i (1+ i))
                    (go lp)))
               done)
              i)
            res))))

(defun write-sequence (sequence stream &key (start 0) end)
  (unless (and (integerp start) (>= start 0))
    (error 'type-error :datum start :expected-type '(integer 0 *)))
  (when (and (not (null end)) (not (and (integerp end) (>= end 0))))
    (error 'type-error :datum end :expected-type '(or null (integer 0 *))))
  (if (and (not (%strm-prim-streamp stream)) *%gray-stream-dispatch*)
      (funcall *%gray-stream-dispatch* :write-sequence stream sequence start end)
      (let ((res ($stream-write-sequence sequence stream start end)))
        (if (eq res :fallback)
            (let* ((len (length sequence))
                   (fin (if end end len))
                   (char-p (%char-element-type-p (stream-element-type stream)))
                   (i start))
              (unless (and (<= start fin) (<= fin len))
                (error 'type-error :datum (if (> fin len) fin start) :expected-type (list 'integer 0 len)))
              (tagbody
               lp
                (when (< i fin)
                  (let ((elem (elt sequence i)))
                    (if char-p
                        (write-char elem stream)
                        (write-byte elem stream)))
                  (setq i (1+ i))
                  (go lp)))
              sequence)
            res))))

;;; ---- Interactive Queries ----

(defun %query-trim-ws (s)
  (let* ((n (length s))
         (lo 0)
         (hi n))
    (tagbody
     lp-lo
      (when (< lo hi)
        (let ((c (char s lo)))
          (when (or (char= c #\Space) (char= c #\Tab) (char= c #\Return))
            (setq lo (1+ lo))
            (go lp-lo))))
     lp-hi
      (when (> hi lo)
        (let ((c (char s (1- hi))))
          (when (or (char= c #\Space) (char= c #\Tab) (char= c #\Return))
            (setq hi (1- hi))
            (go lp-hi)))))
    (subseq s lo hi)))

(defun %emit-query-prompt (control arguments suffix)
  (fresh-line *query-io*)
  (when control
    (if (fboundp 'format)
        (apply #'format *query-io* control arguments)
        (write-string control *query-io*)))
  (write-string suffix *query-io*)
  (finish-output *query-io*))

(defun y-or-n-p (&optional control &rest arguments)
  (tagbody
   again
    (%emit-query-prompt control arguments " (y or n) ")
    (let ((ans (%query-trim-ws (read-line *query-io*))))
      (cond
        ((or (string-equal ans "y") (string-equal ans "yes"))
         (return-from y-or-n-p t))
        ((or (string-equal ans "n") (string-equal ans "no"))
         (return-from y-or-n-p nil))
        (t
         (write-line "Please type \"y\" for yes or \"n\" for no." *query-io*)
         (go again))))))

(defun yes-or-no-p (&optional control &rest arguments)
  (tagbody
   again
    (%emit-query-prompt control arguments " (yes or no) ")
    (let ((ans (%query-trim-ws (read-line *query-io*))))
      (cond
        ((string-equal ans "yes")
         (return-from yes-or-no-p t))
        ((string-equal ans "no")
         (return-from yes-or-no-p nil))
        (t
         (write-line "Please type \"yes\" or \"no\"." *query-io*)
         (go again))))))

;;; ---- Standard ANSI Stream Macros (CLHS §21.2) ----

(defmacro with-open-stream ((var stream) &body body)
  (let* ((split (%split-decls-and-body body))
         (decls (car split))
         (forms (cdr split))
         (abort-var (gensym "ABORT")))
    `(let ((,var ,stream)
           (,abort-var t))
       ,@decls
       (unwind-protect
            (multiple-value-prog1
                (progn ,@forms)
              (setq ,abort-var nil))
         (when ,var
           (close ,var :abort ,abort-var))))))

(defmacro with-open-file ((stream filespec &rest options) &body body)
  (let* ((split (%split-decls-and-body body))
         (decls (car split))
         (forms (cdr split))
         (abort-var (gensym "ABORT")))
    `(let ((,stream (open ,filespec ,@options))
           (,abort-var t))
       ,@decls
       (unwind-protect
            (multiple-value-prog1
                (progn ,@forms)
              (setq ,abort-var nil))
         (when ,stream
           (close ,stream :abort ,abort-var))))))

(defun %parse-with-input-spec (spec)
  (let ((var (car spec))
        (str (cadr spec))
        (rest (cddr spec))
        (idx nil)
        (has-idx nil)
        (start 0)
        (end nil))
    (tagbody
     lp
      (when (consp rest)
        (let ((k (car rest))
              (v (cadr rest)))
          (cond
            ((eq k :index) (setq idx v has-idx t))
            ((eq k :start) (setq start v))
            ((eq k :end) (setq end v))
            (t (error "with-input-from-string: unknown keyword ~S" k))))
        (setq rest (cddr rest))
        (go lp)))
    (list var str idx has-idx start end)))

(defmacro with-input-from-string (spec &body body)
  (let* ((split (%split-decls-and-body body))
         (decls (car split))
         (forms (cdr split))
         (parsed (%parse-with-input-spec spec))
         (var (nth 0 parsed))
         (string (nth 1 parsed))
         (index (nth 2 parsed))
         (has-index (nth 3 parsed))
         (start (nth 4 parsed))
         (end (nth 5 parsed))
         (str-var (gensym "STR"))
         (st-var (gensym "START"))
         (en-var (gensym "END")))
    `(let* ((,str-var ,string)
            (,st-var ,start)
            (,en-var ,end)
            (,var (make-string-input-stream ,str-var ,st-var ,en-var)))
       ,@decls
       (unwind-protect
            (multiple-value-prog1
                (progn ,@forms)
              ,@(if (and has-index index)
                    `((setf ,index (+ ,st-var (file-position ,var))))
                    nil))
         (close ,var)))))

(defun %parse-with-output-spec (spec)
  (let ((var (car spec))
        (rest (cdr spec))
        (has-str nil)
        (str-form nil)
        (et ''character))
    (when (and (consp rest) (not (keywordp (car rest))))
      (setq has-str t)
      (setq str-form (car rest))
      (setq rest (cdr rest)))
    (tagbody
     lp
      (when (consp rest)
        (let ((k (car rest))
              (v (cadr rest)))
          (cond
            ((eq k :element-type) (setq et v))
            (t (error "with-output-to-string: unknown keyword ~S" k))))
        (setq rest (cddr rest))
        (go lp)))
    (list var has-str str-form et)))

(defmacro with-output-to-string (spec &body body)
  (let* ((split (%split-decls-and-body body))
         (decls (car split))
         (forms (cdr split))
         (parsed (%parse-with-output-spec spec))
         (var (nth 0 parsed))
         (has-str (nth 1 parsed))
         (str-form (nth 2 parsed))
         (et (nth 3 parsed))
         (target-var (gensym "TARGET"))
         (out-var (gensym "OUT"))
         (idx-var (gensym "IDX")))
    (if has-str
        `(let ((,target-var ,str-form)
               (,var (make-string-output-stream :element-type ,et)))
           ,@decls
           (if ,target-var
               (unwind-protect
                    (multiple-value-prog1
                        (progn ,@forms)
                      (let ((,out-var (get-output-stream-string ,var))
                            (,idx-var 0))
                        (tagbody
                         lp
                          (when (< ,idx-var (length ,out-var))
                            (vector-push-extend (char ,out-var ,idx-var) ,target-var)
                            (setq ,idx-var (1+ ,idx-var))
                            (go lp)))))
                 (close ,var))
               (unwind-protect
                    (progn
                      ,@forms
                      (get-output-stream-string ,var))
                 (close ,var))))
        `(let ((,var (make-string-output-stream :element-type ,et)))
           ,@decls
           (unwind-protect
                (progn
                  ,@forms
                  (get-output-stream-string ,var))
             (close ,var))))))

;;; ---- Stream Pathname Designator Wrappers (CLHS §19-21) ----

(let ((orig-pathname #'pathname)
      (orig-truename #'truename)
      (orig-probe-file #'probe-file)
      (orig-namestring #'namestring)
      (orig-merge-pathnames #'merge-pathnames)
      (orig-delete-file #'delete-file)
      (orig-rename-file #'rename-file)
      (orig-file-write-date #'file-write-date)
      (orig-file-author #'file-author))
  (defun %stream-to-pathname (s)
    (let ((ps ($stream-pathname-str s)))
      (if ps
          (funcall orig-pathname ps)
          (error 'type-error :datum s :expected-type '(or pathname string file-stream)))))
  (defun pathname (pathspec)
    (funcall orig-pathname (if (streamp pathspec) (%stream-to-pathname pathspec) pathspec)))
  (defun truename (filespec)
    (funcall orig-truename (if (streamp filespec) (%stream-to-pathname filespec) filespec)))
  (defun probe-file (pathspec)
    (funcall orig-probe-file (if (streamp pathspec) (%stream-to-pathname pathspec) pathspec)))
  (defun namestring (pathname)
    (funcall orig-namestring (if (streamp pathname) (%stream-to-pathname pathname) pathname)))
  (defun merge-pathnames (pathname &optional (default-pathname *default-pathname-defaults*)
                                             (default-version :newest))
    (funcall orig-merge-pathnames
             (if (streamp pathname) (%stream-to-pathname pathname) pathname)
             (if (streamp default-pathname) (%stream-to-pathname default-pathname) default-pathname)
             default-version))
  (defun delete-file (filespec)
    (funcall orig-delete-file (if (streamp filespec) (%stream-to-pathname filespec) filespec)))
  (defun rename-file (filespec new-name)
    (funcall orig-rename-file
             (if (streamp filespec) (%stream-to-pathname filespec) filespec)
             (if (streamp new-name) (%stream-to-pathname new-name) new-name)))
  (defun file-write-date (pathspec)
    (funcall orig-file-write-date (if (streamp pathspec) (%stream-to-pathname pathspec) pathspec)))
  (defun file-author (pathspec)
    (funcall orig-file-author (if (streamp pathspec) (%stream-to-pathname pathspec) pathspec))))

;;; ---- Register Stream Type Hooks (types.lisp M12 hooks) ----

(let ((prev-typep *%typep-ext-hook*)
      (prev-type-of *%type-of-ext-hook*))
  (setq *%typep-ext-hook*
        (lambda (object type-spec env)
          (let ((tag (and (%strm-prim-streamp object) ($stream-class-tag object))))
            (cond
              ((eq type-spec 'stream)
               (values (if (streamp object) t nil) t))
              ((eq type-spec 'file-stream)
               (values (eq tag :file-stream) t))
              ((eq type-spec 'string-stream)
               (values (eq tag :string-stream) t))
              ((eq type-spec 'synonym-stream)
               (values (eq tag :synonym-stream) t))
              ((eq type-spec 'broadcast-stream)
               (values (eq tag :broadcast-stream) t))
              ((eq type-spec 'concatenated-stream)
               (values (eq tag :concatenated-stream) t))
              ((eq type-spec 'two-way-stream)
               (values (eq tag :two-way-stream) t))
              ((eq type-spec 'echo-stream)
               (values (eq tag :echo-stream) t))
              (t
               (if prev-typep
                   (funcall prev-typep object type-spec env)
                   (values nil nil)))))))
  (setq *%type-of-ext-hook*
        (lambda (object)
          (if (%strm-prim-streamp object)
              (let ((tag ($stream-class-tag object)))
                (values
                 (case tag
                   (:file-stream 'file-stream)
                   (:string-stream 'string-stream)
                   (:synonym-stream 'synonym-stream)
                   (:broadcast-stream 'broadcast-stream)
                   (:concatenated-stream 'concatenated-stream)
                   (:two-way-stream 'two-way-stream)
                   (:echo-stream 'echo-stream)
                   (otherwise 'stream))
                 t))
              (if prev-type-of
                  (funcall prev-type-of object)
                  (values nil nil))))))

;;; ---- Register Chapter 21 Functions in *%fdef-alist* ----

(unless (cl::%ctrl-compiled-runtime-p)
  (setq *%fdef-alist*
        (list* (cons 'streamp #'streamp)
               (cons 'input-stream-p #'input-stream-p)
               (cons 'output-stream-p #'output-stream-p)
               (cons 'open-stream-p #'open-stream-p)
               (cons 'interactive-stream-p #'interactive-stream-p)
               (cons 'stream-element-type #'stream-element-type)
               (cons 'stream-external-format #'stream-external-format)
               (cons 'open #'open)
               (cons 'close #'close)
               (cons 'make-string-input-stream #'make-string-input-stream)
               (cons 'make-string-output-stream #'make-string-output-stream)
               (cons 'get-output-stream-string #'get-output-stream-string)
               (cons 'make-synonym-stream #'make-synonym-stream)
               (cons 'synonym-stream-symbol #'synonym-stream-symbol)
               (cons 'make-broadcast-stream #'make-broadcast-stream)
               (cons 'broadcast-stream-streams #'broadcast-stream-streams)
               (cons 'make-concatenated-stream #'make-concatenated-stream)
               (cons 'concatenated-stream-streams #'concatenated-stream-streams)
               (cons 'make-two-way-stream #'make-two-way-stream)
               (cons 'two-way-stream-input-stream #'two-way-stream-input-stream)
               (cons 'two-way-stream-output-stream #'two-way-stream-output-stream)
               (cons 'make-echo-stream #'make-echo-stream)
               (cons 'echo-stream-input-stream #'echo-stream-input-stream)
               (cons 'echo-stream-output-stream #'echo-stream-output-stream)
               (cons 'stream-error-stream #'stream-error-stream)
               (cons 'file-length #'file-length)
               (cons 'file-position #'file-position)
               (cons 'file-string-length #'file-string-length)
               (cons 'read-char #'read-char)
               (cons 'read-char-no-hang #'read-char-no-hang)
               (cons 'unread-char #'unread-char)
               (cons 'peek-char #'peek-char)
               (cons 'read-line #'read-line)
               (cons 'listen #'listen)
               (cons 'clear-input #'clear-input)
               (cons 'write-char #'write-char)
               (cons 'write-string #'write-string)
               (cons 'write-line #'write-line)
               (cons 'terpri #'terpri)
               (cons 'fresh-line #'fresh-line)
               (cons 'finish-output #'finish-output)
               (cons 'force-output #'force-output)
               (cons 'clear-output #'clear-output)
               (cons 'read-byte #'read-byte)
               (cons 'write-byte #'write-byte)
               (cons 'read-sequence #'read-sequence)
               (cons 'write-sequence #'write-sequence)
               (cons 'print #'print)
               (cons 'prin1 #'prin1)
               (cons 'princ #'princ)
               (cons 'y-or-n-p #'y-or-n-p)
               (cons 'yes-or-no-p #'yes-or-no-p)
               (cons 'pathname #'pathname)
               (cons 'truename #'truename)
               (cons 'probe-file #'probe-file)
               (cons 'namestring #'namestring)
               (cons 'merge-pathnames #'merge-pathnames)
               (cons 'delete-file #'delete-file)
               (cons 'rename-file #'rename-file)
               (cons 'file-write-date #'file-write-date)
               (cons 'file-author #'file-author)
               *%fdef-alist*)))

(in-package "COMMON-LISP-USER")
