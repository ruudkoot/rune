;;;; E5b: Minimal ANSI Common Lisp program with runtime EVAL
;;;; Links bin/rlisp.support.layer + bin/rlisp.stdlib.layer + bin/rlisp.eval.layer.

(princ (eval '(+ 40 2)))
(terpri)
