;;;; ANSI Common Lisp Chapter 22.1-22.2: Printer & Waters XP Pretty Printer tests (M23).
;;;; Differential suite across rlisp (ClInterp, runevm -O0, runevm -O2,
;;;; runevm-stack), SBCL, and CLISP (-ansi).

(defun check (label expected actual)
  (write-string label)
  (write-string ": ")
  (let ((*print-pretty* nil))
    (prin1 actual))
  (terpri)
  (unless (equal actual expected)
    (error "FAIL: ~A expected ~S, got ~S" label expected actual))
  actual)

(defun check-rlisp (label expected compat-pred actual)
  (write-string label)
  (write-string ": ")
  (let ((*print-pretty* nil))
    (prin1 actual))
  (terpri)
  (if (member :rlisp *features*)
      (unless (equal actual expected)
        (error "FAIL: ~A expected ~S, got ~S" label expected actual))
      (unless (funcall compat-pred actual)
        (error "FAIL: ~A failed compat predicate on ~S" label actual)))
  actual)

(defmacro catch-pnr (expected-obj &body body)
  (if (macro-function 'handler-case)
      `(handler-case (progn ,@body)
         (print-not-readable (c)
           (list :pnr (eq (print-not-readable-object c) ,expected-obj))))
      (let ((blk (gensym "PNR"))
            (hb (intern "$HANDLER-BIND" "COMMON-LISP")))
        `(block ,blk
           (,hb
            (list (cons 'print-not-readable
                        (lambda (c)
                          (return-from ,blk
                            (list :pnr (eq (print-not-readable-object c) ,expected-obj)))))
                  (cons 'error
                        (lambda (c)
                          (return-from ,blk
                            (list :pnr (eq (print-not-readable-object c) ,expected-obj))))))
            (lambda () ,@body))))))

(defun ch22-starts-with-p (str prefix)
  (and (stringp str)
       (>= (length str) (length prefix))
       (string= str prefix :end1 (length prefix))))

(defun ch22-ends-with-p (str suffix)
  (and (stringp str)
       (>= (length str) (length suffix))
       (string= str suffix :start1 (- (length str) (length suffix)))))

(defun ch22-contains-p (haystack needle)
  (and (stringp haystack)
       (not (null (search needle haystack)))))

;;; 1. Printer specials defaults & WITH-STANDARD-IO-SYNTAX
(check "wsios-values" '((t 10 :upcase nil t t nil nil nil nil nil nil t nil 10 t nil) "(HELLO \"world\" 42)")
       (multiple-value-list
       (let ((*print-array* nil)
             (*print-base* 16)
             (*print-case* :downcase)
             (*print-circle* t)
             (*print-escape* nil)
             (*print-gensym* nil)
             (*print-length* 3)
             (*print-level* 2)
             (*print-lines* 4)
             (*print-miser-width* 10)
             (*print-pretty* t)
             (*print-radix* t)
             (*print-readably* t)
             (*print-right-margin* 40))
         (with-standard-io-syntax
           (values
            (list *print-array* *print-base* *print-case* *print-circle*
                  *print-escape* *print-gensym* *print-length* *print-level*
                  *print-lines* *print-miser-width* *print-pretty*
                  *print-radix* *print-readably* *print-right-margin*
                  *read-base* *read-eval* *read-suppress*)
            (write-to-string '(hello "world" 42) :readably nil))))))

(check "wsios-restored" '("10" "#o12")
       (let ((*print-base* 8) (*print-radix* t) (*print-readably* nil))
         (list (with-standard-io-syntax (write-to-string 10 :readably nil))
               (write-to-string 10))))

;;; 2. Core printer entry points: WRITE, PRIN1, PRINC, PRINT, PPRINT, *-TO-STRING
(check "to-string-basic" '("(\"hi\" A |b c| #\\a)" "(hi A b c  )" t "#xFF" "(1 2 3)")
       (list (prin1-to-string '("hi" a |b c| #\a))
             (princ-to-string '("hi" a |b c| #\Space))
             (not (null (member (prin1-to-string #\Space)
                                '("#\\Space" "#\\ ") :test #'string=)))
             (write-to-string 255 :base 16 :radix t)
             (write-to-string '(1 2 3) :pretty nil :escape t)))

(check "stream-prin1-princ-print-pprint"
       (list (concatenate 'string "\"a\"b" (string #\Newline) "42 ") '(t 1 t))
       (list
        (with-output-to-string (s)
          (let ((*print-pretty* nil))
            (prin1 "a" s) (princ "b" s) (print 42 s)))
        (let ((r (with-output-to-string (s) (pprint '(1 2) s))))
          (list (char= (char r 0) #\Newline)
                (search "(1 2)" r :test #'char=)
                (not (char= (char r (1- (length r))) #\Space))))))

(check "write-return-value"
       (list t t t t t
             (concatenate 'string "(1 2)(1 2)(1 2)" (string #\Newline) "(1 2) " (string #\Newline) "(1 2)"))
       (let ((x '(1 2)))
         (with-output-to-string (s)
           (declare (ignore s))
           nil)
         (let ((out (make-string-output-stream)))
           (list (eq (write x :stream out :pretty nil) x)
                 (eq (prin1 x out) x)
                 (eq (princ x out) x)
                 (eq (print x out) x)
                 (null (pprint x out))
                 (get-output-stream-string out)))))

;;; 3. *PRINT-BASE* and *PRINT-RADIX*
(check "base-and-radix" '("11111111" "#b11111111" "#o377" "255." "#xFF" "#36rZ" "#x-FF" "0." "#o5/7" "-D/5")
       (list (write-to-string 255 :base 2 :radix nil)
            (write-to-string 255 :base 2 :radix t)
            (write-to-string 255 :base 8 :radix t)
            (write-to-string 255 :base 10 :radix t)
            (write-to-string 255 :base 16 :radix t)
            (write-to-string 35 :base 36 :radix t)
            (write-to-string -255 :base 16 :radix t)
            (write-to-string 0 :base 10 :radix t)
            (write-to-string 5/7 :base 8 :radix t)
            (write-to-string -13/5 :base 16 :radix nil)))

;;; 4. *PRINT-CASE*, symbol escaping, and *PRINT-GENSYM*
(check "print-case-and-escape"
       '("HELLO-WORLD" "hello-world" "Hello-World" "hello-world" "Hello-World"
         "|lowerCase|" "|with space|" "|123|" "|a\\|b\\\\c|" "||" ":my-kw" "my-kw")
       (list (write-to-string 'hello-world :case :upcase)
             (write-to-string 'hello-world :case :downcase)
             (write-to-string 'hello-world :case :capitalize)
             (write-to-string 'hello-world :case :downcase :escape nil)
             (write-to-string 'hello-world :case :capitalize :escape nil)
             (write-to-string '|lowerCase| :case :upcase)
             (write-to-string '|with space|)
             (write-to-string '|123|)
             (write-to-string '|a\|b\\c|)
             (write-to-string '||)
             (write-to-string :my-kw :case :downcase)
             (write-to-string :my-kw :escape nil :case :downcase)))

(check "print-gensym" '(t t t)
       (let* ((g (gensym "MYGEN"))
              (s1 (write-to-string g :gensym t :escape t))
              (s2 (write-to-string g :gensym nil :escape t))
              (s3 (write-to-string g :gensym t :escape nil)))
         (list (ch22-starts-with-p s1 "#:MYGEN")
               (ch22-starts-with-p s2 "MYGEN")
               (ch22-starts-with-p s3 "MYGEN"))))

;;; 5. *PRINT-LEVEL* and *PRINT-LENGTH*
(check "level-and-length"
       '("#" "(1 # 8)" "(1 (2 # 7) 8)" "(1 (2 (3 # 6) 7) 8)" "(...)"
         "(A B C ...)" "(A B ...)" "(A B C D . E)" "#(10 20 30 ...)" "#(#)" "(1 (2 # ...) ...)")
       (let ((nested '(1 (2 (3 (4 5) 6) 7) 8))
             (long '(a b c d e f))
             (dotted '(a b c d . e))
             (vec #(10 20 30 40 50)))
         (list (write-to-string nested :level 0 :pretty nil)
               (write-to-string nested :level 1 :pretty nil)
               (write-to-string nested :level 2 :pretty nil)
               (write-to-string nested :level 3 :pretty nil)
               (write-to-string long :length 0 :pretty nil)
               (write-to-string long :length 3 :pretty nil)
               (write-to-string dotted :length 2 :pretty nil)
               (write-to-string dotted :length 4 :pretty nil)
               (write-to-string vec :length 3 :pretty nil)
               (write-to-string (vector (vector 1 2)) :level 1 :pretty nil)
               (write-to-string nested :level 2 :length 2 :pretty t))))

;;; 6. *PRINT-ARRAY* (vectors, bit-vectors, 0D/2D arrays, nil vs t)
(check "print-array" '("#(1 2 3)" "#*10110" "#0A99" "#2A((1 2 3) (4 5 6))" t t t)
       (let ((v #(1 2 3))
             (bv #*10110)
             (a0 (make-array nil :initial-element 99))
             (a2 (make-array '(2 3) :initial-contents '((1 2 3) (4 5 6)))))
         (list (write-to-string v :array t :pretty nil)
               (write-to-string bv :array t :pretty nil)
               (write-to-string a0 :array t :pretty nil)
               (write-to-string a2 :array t :pretty nil)
               (let ((s (write-to-string v :array nil :pretty nil)))
                 (and (ch22-starts-with-p s "#<") (ch22-ends-with-p s ">")))
               (let ((s (write-to-string bv :array nil :pretty nil)))
                 (and (ch22-starts-with-p s "#<") (ch22-ends-with-p s ">")))
               (let ((s (write-to-string a2 :array nil :pretty nil)))
                 (and (ch22-starts-with-p s "#<") (ch22-ends-with-p s ">"))))))

;;; 7. *PRINT-CIRCLE* (lists, shared sublists, vectors, 2D arrays, structs, pretty)
(check "print-circle-cons" '("#1=(1 2 . #1#)" "(#1=(X Y) #1#)" "#1=(1 2 . #1#)")
       (let ((c1 (list 1 2))
             (shared (list 'x 'y)))
         (setf (cdr (last c1)) c1)
         (list (write-to-string c1 :circle t :pretty nil)
               (write-to-string (list shared shared) :circle t :pretty nil)
               (write-to-string c1 :circle t :pretty t))))

(check "print-circle-vec-and-array" '("#1=#(1 #1# 3)" "#1=#2A((#1# NIL) (NIL OK))")
       (let ((v (vector 1 nil 3))
            (a (make-array '(2 2) :initial-element nil)))
        (setf (aref v 1) v)
        (setf (aref a 0 0) a)
        (setf (aref a 1 1) 'ok)
        (list (write-to-string v :circle t :pretty nil)
              (write-to-string a :circle t :pretty nil))))

;;; 8. DEFSTRUCT printing (#S(...), :PRINT-FUNCTION, :PRINT-OBJECT) & circle
(defstruct ch22-pt x y)
(defstruct (ch22-box (:print-function
                      (lambda (obj stream depth)
                        (declare (ignore depth))
                        (write-string "#<BOX " stream)
                        (prin1 (ch22-box-val obj) stream)
                        (write-char #\> stream))))
  val)
(defstruct (ch22-tag (:print-object
                      (lambda (obj stream)
                        (print-unreadable-object (obj stream :type nil :identity nil)
                          (write-string "TAG=" stream)
                          (princ (ch22-tag-label obj) stream)))))
  label)
(defstruct ch22-node val next)

(check "defstruct-printing"
       '("#S(CH22-PT :X 10 :Y 20)" "#<BOX (1 2)>" "#<TAG=ALPHA>"
         "#1=#S(CH22-NODE :VAL 7 :NEXT #1#)" "#")
       (let ((p (make-ch22-pt :x 10 :y 20))
             (b (make-ch22-box :val '(1 2)))
             (tg (make-ch22-tag :label 'alpha))
             (n (make-ch22-node :val 7 :next nil)))
         (setf (ch22-node-next n) n)
         (list (write-to-string p :pretty nil)
               (write-to-string b :pretty nil)
               (write-to-string tg :pretty nil)
               (write-to-string n :circle t :pretty nil)
               (write-to-string p :level 0 :pretty nil))))

;;; 9. *PRINT-READABLY* and PRINT-UNREADABLE-OBJECT
(check "print-unreadable-object" '(t t t t t t t)
       (let* ((obj (make-ch22-pt :x 1 :y 2))
              (ret nil)
              (s1 (with-output-to-string (s)
                    (setq ret (print-unreadable-object (obj s :type t :identity nil)
                                (write-string "body" s)))))
              (s2 (with-output-to-string (s)
                    (print-unreadable-object (obj s :type nil :identity t)
                      (write-string "id" s))))
              (s3 (with-output-to-string (s)
                    (print-unreadable-object (obj s :type t :identity t)))))
         (list (null ret)
               (ch22-starts-with-p s1 "#<")
               (ch22-ends-with-p s1 ">")
               (ch22-contains-p s1 "CH22-PT")
               (ch22-contains-p s1 "body")
               (and (ch22-starts-with-p s2 "#<") (ch22-ends-with-p s2 ">")
                    (ch22-contains-p s2 "id"))
               (and (ch22-starts-with-p s3 "#<") (ch22-ends-with-p s3 ">")
                    (ch22-contains-p s3 "CH22-PT")))))

(check "print-readably-errors" '((:pnr t) (:pnr t) ("\"abc\"" "#(\"x\" \"y\")"))
       (let ((strm (make-string-output-stream))
             (pt (make-ch22-pt :x 3 :y 4)))
         (list (catch-pnr strm
                 (write-to-string strm :readably t))
               (catch-pnr pt
                 (with-output-to-string (s)
                   (let ((*print-readably* t))
                     (print-unreadable-object (pt s :type t :identity nil)
                       (write-string "nope" s)))))
               ;; *print-readably* overrides escape=nil and array=nil
               (list (write-to-string "abc" :readably t :escape nil)
                     (write-to-string #("x" "y") :readably t :array nil)))))

;;; 10. Waters XP Pretty Printer: PPRINT-LOGICAL-BLOCK, POP, EXIT-IF-LIST-EXHAUSTED
(check "pprint-logical-block-basic" '("[1,2,3]" t "(A B ...)" "(A B . C)" "42" "#")
       (let ((ret nil))
         (list
          (with-output-to-string (s)
            (setq ret (pprint-logical-block (s '(1 2 3) :prefix "[" :suffix "]")
                        (tagbody
                         lp
                           (pprint-exit-if-list-exhausted)
                           (prin1 (pprint-pop) s)
                           (pprint-exit-if-list-exhausted)
                           (write-char #\, s)
                           (go lp)))))
          (null ret)
          ;; Dotted list and *print-length* truncation
          (with-output-to-string (s)
            (let ((*print-length* 2))
              (pprint-logical-block (s '(a b c d) :prefix "(" :suffix ")")
                (tagbody
                 lp
                   (pprint-exit-if-list-exhausted)
                   (prin1 (pprint-pop) s)
                   (pprint-exit-if-list-exhausted)
                   (write-char #\Space s)
                   (go lp)))))
          (with-output-to-string (s)
            (pprint-logical-block (s '(a b . c) :prefix "(" :suffix ")")
              (tagbody
               lp
                 (pprint-exit-if-list-exhausted)
                 (prin1 (pprint-pop) s)
                 (pprint-exit-if-list-exhausted)
                 (write-char #\Space s)
                 (go lp))))
          ;; Non-list passed to pprint-logical-block
          (with-output-to-string (s)
            (pprint-logical-block (s 42 :prefix "(" :suffix ")")
              (write-string "unreachable" s)))
          ;; *print-level* = 0 hides logical block
          (with-output-to-string (s)
            (let ((*print-level* 0))
              (pprint-logical-block (s '(1 2) :prefix "(" :suffix ")")
                (write-string "unreachable" s)))))))

(check-rlisp "pprint-per-line-prefix"
             (concatenate 'string ";; ALPHA" (string #\Newline) ";; BETA" (string #\Newline) ";; GAMMA!")
             (lambda (v) (and (ch22-contains-p v ";; ALPHA") (ch22-contains-p v ";; GAMMA!")))
             (let ((*print-right-margin* 20)
                   (*print-pretty* t))
               (with-output-to-string (s)
                 (pprint-logical-block (s '(alpha beta gamma)
                                          :per-line-prefix ";; "
                                          :suffix "!")
                   (tagbody
                    lp
                      (pprint-exit-if-list-exhausted)
                      (prin1 (pprint-pop) s)
                      (pprint-exit-if-list-exhausted)
                      (write-char #\Space s)
                      (pprint-newline :mandatory s)
                      (go lp))))))

;;; 11. PPRINT-NEWLINE (:linear :fill :miser :mandatory) & *PRINT-MISER-WIDTH*
(check-rlisp "pprint-newlines"
             (list "(AA BB CC DD)"
                   (concatenate 'string "(AA" (string #\Newline) " BB" (string #\Newline) " CC" (string #\Newline) " DD)")
                   (concatenate 'string "(AA BB CC" (string #\Newline) " DD EE)")
                   (list (concatenate 'string "(AA BB" (string #\Newline) " CC)")
                         (concatenate 'string "(AA" (string #\Newline) " BB" (string #\Newline) " CC)")))
             (lambda (v) (and (equal (first v) "(AA BB CC DD)") (= (length v) 4)))
             (let ((*print-pretty* t))
        (list
         ;; Fits on one line (margin 40): no breaks for linear/fill/miser
         (let ((*print-right-margin* 40) (*print-miser-width* 10))
           (with-output-to-string (s)
             (pprint-logical-block (s '(aa bb cc dd) :prefix "(" :suffix ")")
               (tagbody lp
                 (pprint-exit-if-list-exhausted)
                 (prin1 (pprint-pop) s)
                 (pprint-exit-if-list-exhausted)
                 (write-char #\Space s)
                 (pprint-newline :linear s)
                 (go lp)))))
         ;; Exceeds margin (12): :linear breaks every item
         (let ((*print-right-margin* 12) (*print-miser-width* 0))
           (with-output-to-string (s)
             (pprint-logical-block (s '(aa bb cc dd) :prefix "(" :suffix ")")
               (tagbody lp
                 (pprint-exit-if-list-exhausted)
                 (prin1 (pprint-pop) s)
                 (pprint-exit-if-list-exhausted)
                 (write-char #\Space s)
                 (pprint-newline :linear s)
                 (go lp)))))
         ;; Exceeds margin (12): :fill packs items per line
         (let ((*print-right-margin* 12) (*print-miser-width* 0))
           (with-output-to-string (s)
             (pprint-logical-block (s '(aa bb cc dd ee) :prefix "(" :suffix ")")
               (tagbody lp
                 (pprint-exit-if-list-exhausted)
                 (prin1 (pprint-pop) s)
                 (pprint-exit-if-list-exhausted)
                 (write-char #\Space s)
                 (pprint-newline :fill s)
                 (go lp)))))
         ;; :miser triggers only when available width <= *print-miser-width*
         (let ((*print-right-margin* 9))
           (list
            (let ((*print-miser-width* 5))
              (with-output-to-string (s)
                (pprint-logical-block (s '(aa bb cc) :prefix "(" :suffix ")")
                  (prin1 (pprint-pop) s)
                  (write-char #\Space s)
                  (pprint-newline :miser s)
                  (prin1 (pprint-pop) s)
                  (write-char #\Space s)
                  (pprint-newline :linear s)
                  (prin1 (pprint-pop) s))))
            (let ((*print-miser-width* 10))
              (with-output-to-string (s)
                (pprint-logical-block (s '(aa bb cc) :prefix "(" :suffix ")")
                  (prin1 (pprint-pop) s)
                  (write-char #\Space s)
                  (pprint-newline :miser s)
                  (prin1 (pprint-pop) s)
                  (write-char #\Space s)
                  (pprint-newline :linear s)
                  (prin1 (pprint-pop) s)))))))))

;;; 12. PPRINT-INDENT (:block & :current) and *PRINT-LINES*
(check-rlisp "pprint-indent-and-lines"
             (list (concatenate 'string "(HEAD" (string #\Newline) "   A" (string #\Newline) "     B)")
                   (concatenate 'string "(ONE" (string #\Newline) " TWO ..)"))
             (lambda (v) (and (= (length v) 2) (ch22-contains-p (first v) "HEAD") (ch22-contains-p (second v) "TWO")))
             (let ((*print-pretty* t) (*print-right-margin* 20))
               (list
                (with-output-to-string (s)
                  (pprint-logical-block (s '(head a b c) :prefix "(" :suffix ")")
                    (prin1 (pprint-pop) s)
                    (pprint-indent :block 2 s)
                    (write-char #\Space s)
                    (pprint-newline :mandatory s)
                    (prin1 (pprint-pop) s)
                    (pprint-indent :current 1 s)
                    (write-char #\Space s)
                    (pprint-newline :mandatory s)
                    (prin1 (pprint-pop) s)))
                ;; *print-lines* truncation with " .."
                (let ((*print-lines* 2))
                  (with-output-to-string (s)
                    (pprint-logical-block (s '(one two three four) :prefix "(" :suffix ")")
                      (tagbody lp
                        (pprint-exit-if-list-exhausted)
                        (prin1 (pprint-pop) s)
                        (pprint-exit-if-list-exhausted)
                        (write-char #\Space s)
                        (pprint-newline :mandatory s)
                        (go lp))))))))

;;; 13. PPRINT-TAB, PPRINT-FILL, PPRINT-LINEAR, PPRINT-TABULAR
(check-rlisp "pprint-tab-and-helpers"
             (list "[a      b    c]"
                   "(AA BB CC DD EE FF GG HH II)"
                   "AA BB CC DD EE FF GG HH II"
                   "(111 222 333 444 555 666 777)"
                   (concatenate 'string "(A         BB        CCC" (string #\Newline) " DDDD      EEEEE     FFFFFF)"))
             (lambda (v) (equal (subseq v 1 4) '("(AA BB CC DD EE FF GG HH II)" "AA BB CC DD EE FF GG HH II" "(111 222 333 444 555 666 777)")))
             (let ((*print-pretty* t) (*print-right-margin* 30))
               (list
                (with-output-to-string (s)
                  (pprint-logical-block (s nil :prefix "[" :suffix "]")
                    (write-string "a" s)
                    (pprint-tab :line 8 2 s)
                    (write-string "b" s)
                    (pprint-tab :section-relative 2 4 s)
                    (write-string "c" s)))
                (with-output-to-string (s)
                  (pprint-fill s '(aa bb cc dd ee ff gg hh ii) t))
                (with-output-to-string (s)
                  (pprint-fill s '(aa bb cc dd ee ff gg hh ii) nil))
                (with-output-to-string (s)
                  (pprint-linear s '(111 222 333 444 555 666 777) t))
                (with-output-to-string (s)
                  (pprint-tabular s '(a bb ccc dddd eeeee ffffff) t nil 10)))))

;;; 14. COPY-PPRINT-DISPATCH, SET-PPRINT-DISPATCH, PPRINT-DISPATCH
(check-rlisp "pprint-dispatch-table"
             '("<SM:42=>INT:200>" (t) "<INT:42=>INT:200>" "(MY-PAIR 42 200)")
             (lambda (v)
               (and (equal (first v) "<SM:42=>INT:200>")
                    (equal (third v) "<INT:42=>INT:200>")
                    (equal (fourth v) "(MY-PAIR 42 200)")))
             (let* ((tbl (copy-pprint-dispatch nil))
             (*print-pprint-dispatch* tbl)
             (*print-pretty* t))
        (set-pprint-dispatch
         '(cons (eql my-pair))
         (lambda (s obj)
           (pprint-logical-block (s obj :prefix "<" :suffix ">")
             (pprint-pop)
             (write (pprint-pop) :stream s)
             (write-string "=>" s)
             (write (pprint-pop) :stream s)))
         5
         tbl)
        ;; Higher priority overrides lower priority for same/overlapping type
        (set-pprint-dispatch
         'integer
         (lambda (s n) (write-string "INT:" s) (let ((*print-pretty* nil)) (prin1 n s)))
         1
         tbl)
        (set-pprint-dispatch
         '(integer 0 100)
         (lambda (s n) (write-string "SM:" s) (let ((*print-pretty* nil)) (prin1 n s)))
         2
         tbl)
        (let ((r1 (write-to-string '(my-pair 42 200)))
              (d1 (multiple-value-list
                   (let ((fn-found (nth-value 1 (pprint-dispatch '(defun f (x) x) tbl))))
                     fn-found))))
          ;; Remove custom integer dispatchers with nil
          (set-pprint-dispatch '(integer 0 100) nil 0 tbl)
          (let ((r2 (write-to-string '(my-pair 42 200))))
            ;; Fresh copy of standard table does not have custom entries
            (let ((*print-pprint-dispatch* (copy-pprint-dispatch nil)))
              (list r1 d1 r2 (write-to-string '(my-pair 42 200))))))))
