#!r6rs
(library (srfi 8)
  (export receive)
  (import (rnrs base (6)))
  (define-syntax receive
    (syntax-rules ()
      ((receive formals expression body ...)
       (call-with-values (lambda () expression)
                         (lambda formals body ...))))))
