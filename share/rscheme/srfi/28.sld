(define-library (srfi 28)
  (import (scheme base)
          (scheme write))
  (export format)
  (begin
    (define %srfi-error error))
  (include "srfi-28.scm"))
