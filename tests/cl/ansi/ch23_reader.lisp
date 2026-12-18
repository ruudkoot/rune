;;;; ANSI Common Lisp Chapter 23: Reader & Programmable Readtables.
;;;; Covers *READTABLE*, READTABLEP, COPY-READTABLE, READTABLE-CASE,
;;;; SET-MACRO-CHARACTER, GET-MACRO-CHARACTER, MAKE-DISPATCH-MACRO-CHARACTER,
;;;; SET-DISPATCH-MACRO-CHARACTER, GET-DISPATCH-MACRO-CHARACTER,
;;;; SET-SYNTAX-FROM-CHAR, READ-DELIMITED-LIST, READ-FROM-STRING,
;;;; READ-PRESERVING-WHITESPACE, *READ-DEFAULT-FLOAT-FORMAT*, *READ-BASE*, *READ-EVAL*.

(defun show (label val)
  (write-string label)
  (write-string ": ")
  (prin1 val)
  (terpri))

;;; 1. *READTABLE*, READTABLEP, COPY-READTABLE, READTABLE-CASE
(show "readtable-basics"
      (list (readtablep *readtable*)
            (typep *readtable* 'readtable)
            (not (readtablep 42))
            (eq (readtable-case *readtable*) :upcase)
            (let ((rt (copy-readtable nil)))
              (list (readtablep rt)
                    (not (eq rt *readtable*))
                    (eq (readtable-case rt) :upcase)))))

(let ((rt (copy-readtable nil)))
  (setf (readtable-case rt) :downcase)
  (let ((s-down (let ((*readtable* rt)) (symbol-name (read-from-string "AbC")))))
    (setf (readtable-case rt) :preserve)
    (let ((s-pres (let ((*readtable* rt)) (symbol-name (read-from-string "AbC")))))
      (setf (readtable-case rt) :invert)
      (let ((s-inv1 (let ((*readtable* rt)) (symbol-name (read-from-string "abc"))))
            (s-inv2 (let ((*readtable* rt)) (symbol-name (read-from-string "ABC"))))
            (s-inv3 (let ((*readtable* rt)) (symbol-name (read-from-string "AbC")))))
        (show "readtable-case" (list s-down s-pres s-inv1 s-inv2 s-inv3))))))

;;; 2. READ-FROM-STRING, READ-PRESERVING-WHITESPACE, *READ-BASE*, *READ-DEFAULT-FLOAT-FORMAT*,
;;;    *READ-EVAL*, *READ-SUPPRESS*, WITH-STANDARD-IO-SYNTAX
(multiple-value-bind (v1 p1) (read-from-string "  (1 2 3)  rest" t nil :start 2 :end 9)
  (multiple-value-bind (v2 p2) (read-from-string "foo   bar" t nil :preserve-whitespace t)
    (multiple-value-bind (v3 p3) (read-from-string "" nil :eof-hit)
      (let ((r-pres
             (with-input-from-string (in "hello world")
               (let* ((sym (read-preserving-whitespace in))
                      (next-ch (read-char in)))
                 (list sym (char= next-ch #\Space))))))
        (show "read-from-string-and-pw"
              (list v1 p1 v2 p2 v3 p3 r-pres
                    (let ((*read-base* 16)) (read-from-string "ff"))
                    (let ((*read-default-float-format* 'double-float))
                      (typep (read-from-string "1.5") 'double-float))
                    (let ((*read-suppress* t))
                      (read-from-string "(1 #.(error \"ignored\") foo)"))
                    (let ((*read-base* 8) (*read-suppress* t))
                      (with-standard-io-syntax
                        (list *read-base* *read-suppress* *read-eval*
                              (read-from-string "10"))))
                    (let ((*read-eval* nil))
                      (handler-case (progn (read-from-string "#.(+ 1 2)") :no-err)
                        (reader-error () :reader-error)
                        (error () :error)))))))))

;;; 3. Programmable reader macros: SET-MACRO-CHARACTER, READ-DELIMITED-LIST,
;;;    GET-MACRO-CHARACTER, MAKE/SET/GET-DISPATCH-MACRO-CHARACTER, SET-SYNTAX-FROM-CHAR
(let ((rt (copy-readtable nil)))
  (set-macro-character #\] (get-macro-character #\)) nil rt)
  (set-macro-character #\[
                       (lambda (stream char)
                         (declare (ignore char))
                         (cons 'list (read-delimited-list #\] stream t)))
                       nil
                       rt)
  (make-dispatch-macro-character #\! t rt)
  (set-dispatch-macro-character #\! #\v
                                (lambda (stream subchar arg)
                                  (declare (ignore subchar arg))
                                  (list 'bang-vec (read stream t nil t)))
                                rt)
  (let* ((gmc (multiple-value-list (get-macro-character #\[ rt)))
         (gdmc (get-dispatch-macro-character #\! #\v rt))
         (parsed (let ((*readtable* rt))
                   (list (read-from-string "[1 2 [3 4]]")
                         (read-from-string "!v(10 20)")))))
    (set-syntax-from-char #\[ #\a rt)
    (let ((gmc-after (get-macro-character #\[ rt))
          (tok (let ((*readtable* rt)) (read-from-string "[foo]"))))
      (show "custom-macros"
            (list (not (null (car gmc)))
                  (cadr gmc)
                  (not (null gdmc))
                  parsed
                  (null gmc-after)
                  (symbolp tok))))))

;;; 4. Deep #n=/#n# cycle in READ-FROM-STRING (depth 75, period 3)
(let* ((deep-src (with-output-to-string (s)
                   (write-char #\( s)
                   (dotimes (i 75)
                     (prin1 i s)
                     (write-char #\Space s))
                   (write-string ". #1=(A B C . #1#))" s)))
       (deep (read-from-string deep-src))
       (ok (and (eq (nthcdr 75 deep) (nthcdr 78 deep))
                (eq (nth 75 deep) 'a)
                (eq (nth 76 deep) 'b)
                (eq (nth 77 deep) 'c)
                (eq (nth 78 deep) 'a))))
  (show "deep-cycle-read-from-string" ok)
  (unless ok
    (error "FAIL: deep-cycle-read-from-string failed")))

;;; 5. Self-referential #n= vectors and stacked #1=#2=(#1# . #2#)
(let* ((v (read-from-string "#1=#(0 #1#)"))
       (v-ok (and (vectorp v) (= (length v) 2) (eql (aref v 0) 0) (eq (aref v 1) v)))
       (p (read-from-string "#1=#2=(#1# . #2#)"))
       (p-ok (and (consp p) (eq (car p) p) (eq (cdr p) p))))
  (show "self-ref-vec-and-stacked-labels" (list v-ok p-ok))
  (unless (and v-ok p-ok)
    (error "FAIL: self-ref-vec-and-stacked-labels failed")))

(write-line "ALL_CH23_PASS")
