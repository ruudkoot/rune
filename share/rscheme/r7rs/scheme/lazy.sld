(define-library (scheme lazy)
  (export
    delay
    delay-force
    force
    make-promise
    promise?)
  (import
    (scheme base)
    (scheme case-lambda))
  (include "lazy_impl.scm"))
