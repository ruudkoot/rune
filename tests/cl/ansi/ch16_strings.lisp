;;;; ANSI Common Lisp Chapter 16: Strings tests (M14).
;;;; Differential suite across rlisp (ClInterp, runevm -O0/-O2 --jit=off/all,
;;;; runevm-stack), SBCL, and CLISP.

(defun show (label val)
  (write-string label)
  (write-string ": ")
  (prin1 val)
  (terpri))

;;; 1. Predicates, STRING, MAKE-STRING, CHAR, SCHAR, (SETF CHAR), (SETF SCHAR)
(show "string-preds"
      (list (stringp "abc")
            (stringp "")
            (not (stringp 'abc))
            (not (stringp #\a))
            (simple-string-p "hello")
            (not (simple-string-p #(1 2 3)))))

(show "string-coerce"
      (list (string "abc")
            (string 'hello)
            (string #\Z)))

(show "make-string-char"
      (let ((s1 (make-string 4 :initial-element #\x))
            (s2 (make-string 0))
            (s3 (make-string 3 :initial-element #\a)))
        (setf (char s3 1) #\B)
        (setf (schar s3 2) #\C)
        (list s1 s2 (char s1 2) (schar s3 0) (schar s3 1) (schar s3 2) s3)))

;;; 2. Case conversion: STRING-UPCASE, STRING-DOWNCASE, STRING-CAPITALIZE & NSTRING-*
(show "string-case-1"
      (list (string-upcase "Hello, World!")
            (string-upcase "abcdef" :start 1 :end 4)
            (string-downcase "Hello, WORLD!")
            (string-downcase "ABCDEF" :start 2 :end 5)))

(show "string-case-2"
      (list (string-capitalize "hello world")
            (string-capitalize " don't STOP! 1st-place")
            (string-capitalize "foo bar baz" :start 4 :end 7)
            (string-upcase 'hello)))

(show "nstring-case"
      (let ((s1 (make-string 4 :initial-element #\a))
            (s2 (make-string 4 :initial-element #\Z))
            (s3 (make-string 5 :initial-element #\x)))
        (setf (char s1 0) #\b)
        (setf (char s2 3) #\w)
        (setf (char s3 2) #\Space)
        (let ((r1 (nstring-upcase s1 :start 1 :end 3))
              (r2 (nstring-downcase s2 :start 1))
              (r3 (nstring-capitalize s3)))
          (list (eq r1 s1) s1
                (eq r2 s2) s2
                (eq r3 s3) s3))))

;;; 3. Trimming: STRING-TRIM, STRING-LEFT-TRIM, STRING-RIGHT-TRIM
(show "string-trim"
      (list (string-trim '(#\Space #\Tab) "  	hello  ")
            (string-left-trim "ab" "abaXYZba")
            (string-right-trim #(#\0 #\1) "10234010")
            (string-trim " " "   ")
            (string-trim "xyz" 'xyzabczyx)))

;;; 4. Comparisons (case-sensitive & case-insensitive, with :start1/:end1/:start2/:end2)
(show "string-cmp"
      (list (string= "foo" "foo")
            (not (string= "foo" "FOO"))
            (string= "xfooy" "zfoow" :start1 1 :end1 4 :start2 1 :end2 4)
            (string= 'abc "ABC")
            (string/= "abc" "abd")
            (string/= "abc" "abc")
            (string/= "xxab" "yyac" :start1 2 :start2 2)
            (string< "aaa" "aab")
            (string< "ab" "abc")
            (string< "abc" "ab")
            (string> "abd" "abc")
            (string<= "abc" "abc")
            (string<= "abc" "abd")
            (string>= "abd" "abc")
            (string>= "abc" "abc")))

(show "string-ci-cmp"
      (list (string-equal "Foo" "fOO")
            (string-equal "xFOOy" "zfoow" :start1 1 :end1 4 :start2 1 :end2 4)
            (string-not-equal "abc" "aBd")
            (string-not-equal "abc" "ABC")
            (string-lessp "AAA" "aab")
            (string-greaterp "ABD" "abc")
            (string-not-greaterp "abc" "ABC")
            (string-not-lessp "ABC" "abc")))

(show "first-class-string-fns"
      (list (funcall #'string= "hi" "hi")
            (funcall #'string-equal "Hi" "hI")
            (funcall #'string-upcase "abc")
            (funcall #'string-trim " " " ok ")))
