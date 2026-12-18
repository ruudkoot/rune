;;;; ANSI Common Lisp Chapters 1 & 2: Scope, Conformance, Syntax Traits & Reader Macros.
;;;; Differential suite across rlisp (ClInterp, runevm -O0/-O2, runevm-stack), SBCL, and CLISP (-ansi).

(defun show (label val)
  (write-string label)
  (write-string ": ")
  (prin1 val)
  (terpri))

;;; 1. Chapter 1 conformance baseline: CL / CL-USER / KEYWORD packages & standard types
(show "ch01-packages"
      (list (string= (package-name (find-package "COMMON-LISP")) "COMMON-LISP")
            (not (null (member "CL" (package-nicknames (find-package "COMMON-LISP")) :test #'string=)))
            (string= (package-name (find-package "COMMON-LISP-USER")) "COMMON-LISP-USER")
            (string= (package-name (find-package "KEYWORD")) "KEYWORD")
            (eq 't t)
            (eq 'nil nil)
            (null '())
            (keywordp :test-kw)))

;;; 2. Chapter 2 character syntax types: constituent, whitespace, multiple escape, single escape, comments
(show "ch02-tokens"
      (list (symbol-name 'abc123)
            (symbol-name '|Mixed Case With Spaces|)
            (symbol-name '\a\b\c)
            (symbol-name 'foo\|bar)
            (string= "hello \"world\"\\!" (concatenate 'string "hello " "\"" "world" "\"" "\\!"))))

;;; 3. Standard macro characters: ' ` , ,@ ; ( ) "
(let ((x 10)
      (xs '(20 30)))
  (show "ch02-macros"
        (list (equal '(quote a) ''a)
              (equal `(1 ,x ,@xs 40) '(1 10 20 30 40))
              (equal '(a . b) (cons 'a 'b))
              (equal '(a b . c) (list* 'a 'b 'c)))))

;;; 4. Standard sharp dispatchers: #' #( #* #: #. #B #O #X #R #C #A #S #P #= ## #+ #- #| |# #\
(defstruct ch02-pt x y)

(show "ch02-sharp"
      (list (= (funcall #'1+ 41) 42)
            (equalp #(1 2 3) (vector 1 2 3))
            (equal #*1011 #*1011)
            (and (symbolp '#:unint) (null (symbol-package '#:unint)))
            (= #.(+ 20 22) 42)
            (= #b101010 42)
            (= #o52 42)
            (= #x2A 42)
            (= #36r16 42)
            (= #C(3 4) (complex 3 4))
            (equalp #2A((1 2) (3 4)) (make-array '(2 2) :initial-contents '((1 2) (3 4))))
            (let ((s #S(ch02-pt :x 7 :y 9)))
              (and (ch02-pt-p s) (= (ch02-pt-x s) 7) (= (ch02-pt-y s) 9)))
            (pathnamep #P"/tmp/ch02-test.lisp")
            (let ((cyc '#1=(1 2 . #1#)))
              (and (= (car cyc) 1) (= (cadr cyc) 2) (eq (cddr cyc) cyc)))
            #+common-lisp t
            #-nonexistent-feature-xyz t
            #| nested #| block |# comment |#
            (char= #\Space #\ )
            (char= #\Newline #\Linefeed)
            (= 1 1)))

(write-line "ALL_CH01_02_PASS")
