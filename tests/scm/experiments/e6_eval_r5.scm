;;; E6d: Minimal R5RS program with eval (links support.layer + eval.layer)
(display (eval '(+ 40 2) (interaction-environment)))
(newline)
