;;;; Gray Streams Test Suite (--ext=gray-streams, M27).
;;;; Differential suite across rlisp (clos.lisp + ext/gray-streams.lisp) and SBCL (SB-GRAY).

(in-package "COMMON-LISP-USER")

(defpackage "GRAY-TEST"
  (:use "COMMON-LISP" #+rlisp "RLISP-GRAY" #+sbcl "SB-GRAY"))

(in-package "GRAY-TEST")

(defun assert-true (label val)
  (unless val
    (write-string "FAIL: ")
    (write-line label)
    (error (concatenate 'string "FAIL: " label)))
  (write-string "PASS: ")
  (write-string label)
  (terpri))

(defun assert-equal (label got expected)
  (unless (equal got expected)
    (write-string "FAIL: ")
    (write-string label)
    (write-string " got=")
    (write-string (prin1-to-string got))
    (write-string " expected=")
    (write-line (prin1-to-string expected))
    (error (concatenate 'string "FAIL: " label
                        " got=" (prin1-to-string got)
                        " expected=" (prin1-to-string expected))))
  (write-string "PASS: ")
  (write-string label)
  (terpri))

(defun assert-signals (label thunk)
  (let ((ok nil))
    #+sbcl
    (handler-case (funcall thunk)
      (error () (setq ok t)))
    #+rlisp
    (block err-blk
      (let ((h (lambda (c) (declare (ignore c)) (setq ok t) (return-from err-blk nil))))
        (cl::$handler-bind (list (cons 't h)) thunk)))
    (assert-true label ok)))

;;; ---- 1. Package, Features & Zero ANSI Leakage ----

#+rlisp
(progn
  (assert-true "GRAY-STREAMS nickname matches RLISP-GRAY"
               (eq 'gray-streams:fundamental-stream 'rlisp-gray:fundamental-stream))
  (assert-true "GRAY nickname matches RLISP-GRAY"
               (eq 'gray:stream-read-char 'rlisp-gray:stream-read-char))
  (when (fboundp 'find-package)
    (assert-true "RLISP-GRAY package exists"
                 (funcall (fdefinition 'find-package) "RLISP-GRAY"))
    (assert-true "GRAY-STREAMS nickname exists"
                 (eq (funcall (fdefinition 'find-package) "GRAY-STREAMS")
                     (funcall (fdefinition 'find-package) "RLISP-GRAY")))
    (assert-true "GRAY nickname exists"
                 (eq (funcall (fdefinition 'find-package) "GRAY")
                     (funcall (fdefinition 'find-package) "RLISP-GRAY"))))
  (assert-true ":GRAY-STREAMS in *features*" (member :gray-streams *features*))
  (assert-true ":RLISP-GRAY in *features*" (member :rlisp-gray *features*))
  (when (fboundp 'find-symbol)
    (assert-true "FUNDAMENTAL-STREAM not leaked into COMMON-LISP"
                 (null (funcall (fdefinition 'find-symbol) "FUNDAMENTAL-STREAM" "COMMON-LISP")))
    (assert-true "STREAM-READ-CHAR not leaked into COMMON-LISP"
                 (null (funcall (fdefinition 'find-symbol) "STREAM-READ-CHAR" "COMMON-LISP")))))

;;; ---- 2. Fundamental Class Hierarchy & SUBTYPEP ----

(assert-true "subtypep fundamental-stream -> stream"
             (subtypep 'fundamental-stream 'stream))
(assert-true "subtypep fundamental-character-input-stream -> fundamental-stream"
             (subtypep 'fundamental-character-input-stream 'fundamental-stream))
(assert-true "subtypep fundamental-character-output-stream -> fundamental-output-stream"
             (subtypep 'fundamental-character-output-stream 'fundamental-output-stream))
(assert-true "subtypep fundamental-binary-input-stream -> fundamental-binary-stream"
             (subtypep 'fundamental-binary-input-stream 'fundamental-binary-stream))

;;; ---- 3. Character Output Gray Stream ----

(defclass collector-out-stream (fundamental-character-output-stream)
  ((buf :initform (make-array 16 :element-type 'character :fill-pointer 0 :adjustable t)
        :reader collector-buf)
   (col :initform 0 :accessor collector-col)))

(defmethod stream-write-char ((s collector-out-stream) ch)
  (vector-push-extend ch (collector-buf s))
  (if (char= ch #\Newline)
      (setf (collector-col s) 0)
      (setf (collector-col s) (1+ (collector-col s))))
  ch)

(defmethod stream-line-column ((s collector-out-stream))
  (collector-col s))

(defun collector-string (s)
  (let* ((b (collector-buf s))
         (n (length b))
         (out (make-string n)))
    (dotimes (i n)
      (setf (char out i) (char b i)))
    out))

(let ((s (make-instance 'collector-out-stream)))
  (assert-true "streamp on Gray out" (streamp s))
  (assert-true "typep stream on Gray out" (typep s 'stream))
  (assert-true "typep fundamental-stream on Gray out" (typep s 'fundamental-stream))
  (assert-true "output-stream-p on Gray out" (output-stream-p s))
  (assert-true "not input-stream-p on Gray out" (not (input-stream-p s)))
  (assert-true "open-stream-p initially t" (open-stream-p s))
  (assert-equal "stream-element-type character" (stream-element-type s) 'character)

  ;; Default fresh-line at col 0 does nothing; at col > 0 emits Newline
  (assert-equal "fresh-line at col 0 returns nil" (fresh-line s) nil)
  (assert-equal "write-char returns char" (write-char #\A s) #\A)
  (assert-equal "stream-line-column updated" (stream-line-column s) 1)
  (assert-true "not stream-start-line-p" (not (stream-start-line-p s)))
  (assert-equal "fresh-line at col 1 returns t" (fresh-line s) t)
  (assert-true "stream-start-line-p after fresh-line" (stream-start-line-p s))

  ;; Default stream-write-string with :start/:end and stream-advance-to-column
  (write-string "xxHELLOx" s :start 2 :end 7)
  (assert-equal "col after HELLO" (stream-line-column s) 5)
  (stream-advance-to-column s 8)
  (assert-equal "col after advance-to-column 8" (stream-line-column s) 8)
  (write-line "OK" s)
  (finish-output s)
  (force-output s)
  (clear-output s)

  ;; write-sequence with string & list
  (write-sequence "abCD" s :start 1 :end 3)
  (write-sequence (list #\! #\Newline) s)

  ;; Dynamic *standard-output* binding + prin1/princ
  (let ((*standard-output* s))
    (write-char #\[)
    (princ "hi")
    (write-char #\Space)
    (prin1 42)
    (write-char #\]))

  ;; Optional FORMAT if loaded
  (when (fboundp 'format)
    (funcall (fdefinition 'format) s "|~D" 7))

  (let ((got (collector-string s))
        (exp (concatenate 'string
                          "A" (string #\Newline)
                          "HELLO   OK" (string #\Newline)
                          "bC!" (string #\Newline)
                          "[hi 42]"
                          (if (fboundp 'format) "|7" ""))))
    (unless (string= got exp)
      (write-string "FAIL: collected output matches got=")
      (write-string (prin1-to-string got))
      (write-string " expected=")
      (write-line (prin1-to-string exp)))
    (assert-true "collected output matches" (string= got exp)))

  ;; close & post-close error
  (assert-true "close returns t" (close s))
  (assert-true "open-stream-p nil after close" (not (open-stream-p s))))

(let ((closed-s nil))
  (with-open-stream (s (make-instance 'collector-out-stream))
    (setq closed-s s)
    (write-string "in-block" s)
    (assert-equal "with-open-stream content" (collector-string s) "in-block"))
  (assert-true "with-open-stream closes on exit" (not (open-stream-p closed-s))))

;;; ---- 4. Character Input Gray Stream ----

(defclass string-gray-in (fundamental-character-input-stream)
  ((data :initarg :data :reader sgi-data)
   (pos :initform 0 :accessor sgi-pos)
   (unread-buf :initform nil :accessor sgi-unread)))

(defmethod stream-read-char ((s string-gray-in))
  (if (sgi-unread s)
      (pop (sgi-unread s))
      (let ((p (sgi-pos s))
            (d (sgi-data s)))
        (if (< p (length d))
            (progn (setf (sgi-pos s) (1+ p)) (char d p))
            :eof))))

(defmethod stream-unread-char ((s string-gray-in) ch)
  (push ch (sgi-unread s))
  nil)

(let ((s (make-instance 'string-gray-in
                        :data (concatenate 'string
                                           "  abc" (string #\Newline)
                                           "def" (string #\Newline)
                                           "tail"))))
  (assert-true "streamp on Gray in" (streamp s))
  (assert-true "input-stream-p on Gray in" (input-stream-p s))
  (assert-true "not output-stream-p on Gray in" (not (output-stream-p s)))
  (assert-equal "stream-element-type char" (stream-element-type s) 'character)
  (assert-true "listen is true when data available" (listen s))

  ;; peek-char with t skips spaces
  (assert-equal "peek-char t skips whitespace" (peek-char t s) #\a)
  (assert-equal "read-char after peek" (read-char s) #\a)
  (unread-char #\a s)
  (assert-equal "peek-char nil after unread" (peek-char nil s) #\a)
  (assert-equal "peek-char #\c skips b" (peek-char #\c s) #\c)

  ;; read-line 1 (with newline)
  (multiple-value-bind (l1 m1) (read-line s)
    (assert-equal "read-line 1 text" l1 "c")
    (assert-equal "read-line 1 missing-nl" m1 nil))

  ;; read-sequence into vector with :start/:end
  (let ((dst (make-string 5 :initial-element #\.)))
    (assert-equal "read-sequence count" (read-sequence dst s :start 1 :end 4) 4)
    (assert-equal "read-sequence result" dst ".def."))

  ;; Consume newline and read final line without trailing newline
  (assert-equal "read newline" (read-char s) #\Newline)
  (let ((*standard-input* s))
    (multiple-value-bind (l2 m2) (read-line)
      (assert-equal "read-line tail via *standard-input*" l2 "tail")
      (assert-equal "read-line tail missing-nl" m2 t)))

  ;; EOF behavior
  (assert-true "not listen at EOF" (not (listen s)))
  (assert-equal "read-char at EOF with nil" (read-char s nil :my-eof) :my-eof)
  (assert-equal "read-char-no-hang at EOF" (read-char-no-hang s nil :eof2) :eof2)
  (multiple-value-bind (le me) (read-line s nil :eof-line)
    (assert-equal "read-line at EOF" le :eof-line)
    (assert-equal "read-line at EOF missing-nl" me t))
  (clear-input s)
  (close s)
  (assert-true "closed input stream" (not (open-stream-p s))))

;;; ---- 5. Binary Input & Output Gray Streams ----

(defclass byte-out-stream (fundamental-binary-output-stream)
  ((bytes :initform nil :accessor bos-bytes)))

(defmethod stream-element-type ((s byte-out-stream))
  '(unsigned-byte 8))

(defmethod stream-write-byte ((s byte-out-stream) b)
  (push b (bos-bytes s))
  b)

(defclass byte-in-stream (fundamental-binary-input-stream)
  ((bytes :initarg :bytes :accessor bis-bytes)))

(defmethod stream-element-type ((s byte-in-stream))
  '(unsigned-byte 8))

(defmethod stream-read-byte ((s byte-in-stream))
  (if (bis-bytes s)
      (pop (bis-bytes s))
      :eof))

(let ((bout (make-instance 'byte-out-stream)))
  (assert-equal "binary out element-type" (stream-element-type bout) '(unsigned-byte 8))
  (assert-equal "write-byte returns byte" (write-byte 10 bout) 10)
  (write-sequence #(20 30 40 50) bout :start 1 :end 3)
  (let ((written (nreverse (bos-bytes bout))))
    (assert-equal "binary out bytes" written '(10 30 40))
    (let ((bin (make-instance 'byte-in-stream :bytes written))
          (dst (make-array 4 :initial-element 0)))
      (assert-equal "read-byte 1" (read-byte bin) 10)
      (assert-equal "read-sequence binary" (read-sequence dst bin :start 1 :end 4) 3)
      (assert-equal "read-sequence binary dst" (coerce dst 'list) '(0 30 40 0))
      (assert-equal "read-byte eof" (read-byte bin nil :done) :done))))

;;; ---- 6. Post-Close Error & EOF Error Checks (when conditions active) ----

(let ((s (make-instance 'string-gray-in :data "")))
  (assert-signals "read-char on EOF signals error" (lambda () (read-char s t)))
  (assert-signals "read-line on EOF signals error" (lambda () (read-line s t)))
  (close s)
  #+rlisp
  (assert-signals "read-char after close signals error" (lambda () (read-char s nil :eof))))

(write-line "ALL_GRAY_STREAMS_PASS")
