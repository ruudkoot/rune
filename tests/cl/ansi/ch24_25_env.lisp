;;;; ANSI Common Lisp Chapters 24 & 25: System Construction & Environment tests (M25).
;;;; Differential suite across rlisp, SBCL, and CLISP (-ansi).

(defun show (label val)
  (let ((*print-pretty* nil))
    (write-string label)
    (write-string ": ")
    (prin1 val)
    (terpri)
    (finish-output)))

(defmacro expect-error (&body body)
  (if (macro-function 'handler-case)
      `(handler-case (progn ,@body :no-error)
         (error (c) (declare (ignore c)) :error))
      (let ((blk (gensym "EERR"))
            (hb (intern "$HANDLER-BIND" "COMMON-LISP")))
        `(block ,blk
           (,hb
            (list (cons 'error
                        (lambda (c)
                          (declare (ignore c))
                          (return-from ,blk :error))))
            (lambda () ,@body :no-error))))))

;;; 1. Universal Time & Decoded Time (CLHS §25.1.4, §25.2)
(show "ut-epoch-1900"
      (list (encode-universal-time 0 0 0 1 1 1900 0)
            (multiple-value-list (decode-universal-time 0 0))))

(show "ut-leap-years"
      (list
       ;; 1900 is NOT a leap year: Feb 28 -> Mar 1 is 1 day (86400s)
       (- (encode-universal-time 0 0 0 1 3 1900 0)
          (encode-universal-time 0 0 0 28 2 1900 0))
       ;; 2000 IS a leap year: Feb 28 -> Mar 1 is 2 days (172800s), Feb 29 valid
       (- (encode-universal-time 0 0 0 1 3 2000 0)
          (encode-universal-time 0 0 0 28 2 2000 0))
       (encode-universal-time 59 59 23 29 2 2000 0)
       (multiple-value-list (decode-universal-time 3160857599 0))
       ;; 2100 is NOT a leap year: Feb 28 -> Mar 1 is 1 day (86400s)
       (- (encode-universal-time 0 0 0 1 3 2100 0)
          (encode-universal-time 0 0 0 28 2 2100 0))
       ;; 2024 IS a leap year
       (- (encode-universal-time 0 0 0 1 3 2024 0)
          (encode-universal-time 0 0 0 28 2 2024 0))))

(show "ut-pre-post-2000-and-tz"
      (list
       (encode-universal-time 0 0 0 1 1 1970 0)
       (multiple-value-list (decode-universal-time 2208988800 0))
       (encode-universal-time 59 59 23 31 12 1999 0)
       (encode-universal-time 0 0 0 1 1 2000 0)
       (multiple-value-list (decode-universal-time 3155673600 0))
       ;; Time-zones: positive = west of GMT, negative = east, fractional rationals
       (multiple-value-list (decode-universal-time 0 1/2))
       (multiple-value-list (decode-universal-time 3155673600 -11/2))
       (encode-universal-time 0 30 5 1 1 2000 -11/2)
       (encode-universal-time 0 0 12 15 6 2026 5)
       (multiple-value-list
        (decode-universal-time (encode-universal-time 45 30 14 11 12 2026 -2) -2))))

(show "ut-two-digit-year"
      (list (encode-universal-time 0 0 0 1 1 20 0)
            (encode-universal-time 0 0 0 1 1 99 0)))

(show "ut-validation-errors"
      (list (expect-error (encode-universal-time 60 0 0 1 1 2000 0))
            (expect-error (encode-universal-time 0 60 0 1 1 2000 0))
            (expect-error (encode-universal-time 0 0 24 1 1 2000 0))
            (expect-error (encode-universal-time 0 0 0 1 13 2000 0))))

;;; 2. Current Time, Internal Time & SLEEP (CLHS §25.2)
(show "internal-and-universal-clock"
      (let* ((tps internal-time-units-per-second)
             (r1 (get-internal-real-time))
             (c1 (get-internal-run-time))
             (ut (get-universal-time))
             (dec (multiple-value-list (get-decoded-time)))
             (r2 (get-internal-real-time))
             (c2 (get-internal-run-time)))
        (list (= tps 1000000)
              (and (integerp tps) (> tps 0))
              (and (integerp r1) (>= r1 0) (<= r1 r2))
              (and (integerp c1) (>= c1 0) (<= c1 c2))
              (and (integerp ut) (> ut 3900000000))
              (= (length dec) 9)
              (let ((re-ut (encode-universal-time
                            (nth 0 dec) (nth 1 dec) (nth 2 dec)
                            (nth 3 dec) (nth 4 dec) (nth 5 dec))))
                (<= (abs (- re-ut ut)) 5)))))

(show "sleep-behavior"
      (let* ((t0 (get-internal-real-time))
             (ret0 (sleep 0))
             (ret1 (sleep 0.02))
             (t1 (get-internal-real-time)))
        (list ret0
              ret1
              (>= t1 t0)
              (expect-error (sleep -1))
              (expect-error (sleep "1")))))

;;; 3. *FEATURES* (CLHS §25.2, R6)
(show "features-strict-ansi"
      (list (listp *features*)
            (not (null (member :ansi-cl *features*)))
            (not (null (member :common-lisp *features*)))
            (null (member :rlisp-mop *features*))
            (null (member :rlisp-os *features*))
            (null (member :gray-streams *features*))
            (null (member :extensible-sequences *features*))
            (if (member :rlisp *features*)
                (null (member :package-local-nicknames *features*))
                t)))

;;; 4. System Construction Variables, PROVIDE / REQUIRE, COMPILE-FILE-PATHNAME (CLHS §24.2)
(show "ch24-specials-and-provide-require"
      (let ((*modules* nil))
        (provide :ch24-mod-alpha)
        (provide "CH24-MOD-ALPHA")
        (let ((r1 (multiple-value-list (require :ch24-mod-alpha)))
              (r2 (multiple-value-list (require "CH24-MOD-ALPHA")))
              (r3 (expect-error (require :ch24-missing-mod-xyz))))
          (list (= (length *modules*) 1)
                (equal (car *modules*) "CH24-MOD-ALPHA")
                r1
                r2
                r3
                (null *compile-file-pathname*)
                (null *compile-file-truename*)
                (or (null *load-pathname*) (pathnamep *load-pathname*))
                (or (null *load-truename*) (pathnamep *load-truename*))
                (or (eq *compile-verbose* t) (eq *compile-verbose* nil))
                (or (eq *compile-print* t) (eq *compile-print* nil))
                (or (eq *load-verbose* t) (eq *load-verbose* nil))
                (or (eq *load-print* t) (eq *load-print* nil))))))

(show "compile-file-pathname"
      (let* ((p1 (compile-file-pathname "foo.lisp"))
             (p2 (compile-file-pathname "dir/foo.lisp" :output-file "bar"))
             (p3 (compile-file-pathname "dir/foo.lisp" :output-file "bar.out"))
             (p4 (compile-file-pathname #P"sub/mod.lisp")))
        (list (pathnamep p1)
              (equal (pathname-name p1) "foo")
              (not (null (pathname-type p1)))
              (not (equal (pathname-type p1) "lisp"))
              (equal (pathname-name p2) "bar")
              (equal (pathname-type p2) (pathname-type p1))
              (equal (pathname-name p3) "bar")
              (equal (pathname-type p3) "out")
              (equal (pathname-name p4) "mod")
              (equal (pathname-type p4) (pathname-type p1)))))

;;; 5. WITH-COMPILATION-UNIT (CLHS §24.2)
(show "with-compilation-unit"
      (let ((mv1 (multiple-value-list
                  (with-compilation-unit ()
                    (with-compilation-unit (:override nil)
                      (with-compilation-unit (:override t)
                        (values 10 20 30))))))
            (mv2 (multiple-value-list
                  (catch 'wcu-tag
                    (with-compilation-unit ()
                      (throw 'wcu-tag (values :escaped 99)))))))
        (list mv1 mv2)))

;;; 6. TIME preserving multiple values & writing to *TRACE-OUTPUT* (CLHS §25.2)
(show "time-macro"
      (let* ((trace-str nil)
             (vals
              (let ((*trace-output* (make-string-output-stream)))
                (prog1
                    (multiple-value-list
                     (time (values :a 42 :ok)))
                  (setq trace-str (get-output-stream-string *trace-output*))))))
        (list vals
              (> (length trace-str) 0))))

;;; 7. APROPOS-LIST & APROPOS (CLHS §25.2)
(show "apropos"
      (let* ((l1 (apropos-list "ENCODE-UNIVERSAL-TIME"))
             (l2 (apropos-list "encode-universal-time"))
             (l3 (apropos-list "CAR" :cl))
             (l4 (apropos-list "ZZZZ-NONEXISTENT-XYZ-999"))
             (ap-vals nil)
             (ap-out
              (with-output-to-string (*standard-output*)
                (setq ap-vals (multiple-value-list (apropos "ENCODE-UNIVERSAL-TIME"))))))
        (list (not (null (member 'encode-universal-time l1)))
              (not (null (member 'encode-universal-time l2)))
              (not (null (member 'car l3)))
              (not (null (member 'mapcar l3)))
              (every (lambda (x) (symbolp x)) l3)
              (null l4)
              ap-vals
              (not (null (search "ENCODE-UNIVERSAL-TIME" ap-out :test #'char-equal))))))

;;; 8. DESCRIBE & DESCRIBE-OBJECT (CLHS §25.2)
(show "describe"
      (let* ((d-vals nil)
             (d-out1
              (with-output-to-string (s)
                (setq d-vals (multiple-value-list (describe 42 s)))))
             (d-out2
              (with-output-to-string (s)
                (describe 'ch25-doc-fn s)))
             (d-out3
              (with-output-to-string (*standard-output*)
                (describe "hello")))
             (ht (make-hash-table)))
        (setf (gethash :k ht) 123)
        (let ((d-out4 (with-output-to-string (s) (describe ht s))))
          (list d-vals
                (> (length d-out1) 0)
                (> (length d-out2) 0)
                (> (length d-out3) 0)
                (> (length d-out4) 0)))))

;;; 9. DOCUMENTATION & (SETF DOCUMENTATION) (CLHS §25.2)
(defun ch25-doc-fn (x) x)
(setf (fdefinition 'ch25-doc-fn) #'ch25-doc-fn)
(defun (setf ch25-doc-fn) (v x) (declare (ignore x)) v)
(defvar *ch25-doc-var* 1)

(show "documentation"
      (progn
        (setf (documentation 'ch25-doc-fn 'function) "doc-fn-str")
        (setf (documentation '(setf ch25-doc-fn) 'function) "doc-setf-fn-str")
        (setf (documentation '*ch25-doc-var* 'variable) "doc-var-str")
        (setf (documentation 'ch25-doc-type 'type) "doc-type-str")
        (let ((r1 (documentation 'ch25-doc-fn 'function))
              (r2 (documentation (fdefinition 'ch25-doc-fn) 'function))
              (r3 (documentation (fdefinition 'ch25-doc-fn) t))
              (r4 (documentation '(setf ch25-doc-fn) 'function))
              (r5 (documentation '*ch25-doc-var* 'variable))
              (r6 (documentation 'ch25-doc-type 'type)))
          (setf (documentation #'ch25-doc-fn 'function) "doc-fn-obj-str")
          (let ((r7 (documentation #'ch25-doc-fn 'function))
                (r8 (documentation #'ch25-doc-fn t)))
            (setf (documentation #'ch25-doc-fn 'function) nil)
            (setf (documentation 'ch25-doc-fn 'function) nil)
            (setf (documentation '*ch25-doc-var* 'variable) nil)
            (list r1 r2 r3 r4 r5 r6 r7 r8
                  (documentation 'ch25-doc-fn 'function)
                  (documentation #'ch25-doc-fn 'function)
                  (documentation '*ch25-doc-var* 'variable))))))

;;; 10. ROOM, DISASSEMBLE, DRIBBLE, STEP, TRACE / UNTRACE (CLHS §25.2)
(show "room-and-disassemble"
      (let* ((r-vals nil)
             (r-out (with-output-to-string (*standard-output*)
                      (setq r-vals (multiple-value-list (room nil)))))
             (d-vals nil)
             (d-out (with-output-to-string (*standard-output*)
                      (setq d-vals (multiple-value-list (disassemble #'ch25-doc-fn))))))
        (list (listp r-vals)
              (> (length r-out) 0)
              d-vals
              (> (length d-out) 0))))

(show "dribble-roundtrip"
      (let ((path "/tmp/rlisp_ch24_25_dribble_test.txt")
            (sink (make-string-output-stream)))
        (when (probe-file path) (delete-file path))
        (let ((*standard-output* sink))
          (dribble path)
          (write-string "dribble-marker-line")
          (terpri)
          (dribble))
        (let ((exists (not (null (probe-file path)))))
          (when exists
            (delete-file path))
          (list exists
                (not (null (search "dribble-marker-line" (get-output-stream-string sink))))))))

(defun ch25-trace-target (x y)
  (values (+ x y) (* x y)))

(show "step-and-trace"
      (let* ((step-mv
              (let ((*debug-io* (make-two-way-stream (make-string-input-stream ":q\n")
                                                     (make-string-output-stream)))
                    (*trace-output* (make-string-output-stream)))
                (multiple-value-list (step (values 10 20)))))
             (tr-out "")
             (tr-mv nil)
             (untr-mv nil))
        (setq tr-out
              (with-output-to-string (s)
                (let ((*trace-output* s)
                      (*standard-output* s))
                  (trace ch25-trace-target)
                  (setq tr-mv (multiple-value-list (ch25-trace-target 3 4)))
                  (untrace ch25-trace-target))))
        (let ((after-out
               (with-output-to-string (s)
                 (let ((*trace-output* s)
                       (*standard-output* s))
                   (setq untr-mv (multiple-value-list (ch25-trace-target 5 6)))))))
          (list step-mv
                tr-mv
                (> (length tr-out) 0)
                untr-mv
                (= (length after-out) 0)))))

;;; 11. Environment Identification (CLHS §25.2)
(show "sys-identification"
      (list (and (stringp (lisp-implementation-type)) (> (length (lisp-implementation-type)) 0))
            (and (stringp (lisp-implementation-version)) (> (length (lisp-implementation-version)) 0))
            (or (null (machine-type)) (stringp (machine-type)))
            (or (null (machine-version)) (stringp (machine-version)))
            (or (null (machine-instance)) (stringp (machine-instance)))
            (or (null (software-type)) (stringp (software-type)))
            (or (null (software-version)) (stringp (software-version)))
            (or (null (short-site-name)) (stringp (short-site-name)))
            (or (null (long-site-name)) (stringp (long-site-name)))
            (pathnamep (user-homedir-pathname))))

;;; 12. EVAL sanity check
(show "eval-sanity"
      (eval '(+ 20 22)))
