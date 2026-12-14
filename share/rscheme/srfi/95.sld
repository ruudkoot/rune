(define-library (srfi 95)
  (import (scheme base))
  (export sorted? merge merge! sort sort!)
  (begin
    (define %srfi-error error)
    (define %quotient quotient))
  (include "srfi-95.scm"))
