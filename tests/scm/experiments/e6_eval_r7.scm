;;; E6b: Minimal R7RS program with eval (links support.layer + eval.layer)
(import (scheme base) (scheme eval) (scheme write))
(display (eval '(+ 40 2) (environment '(scheme base))))
(newline)
