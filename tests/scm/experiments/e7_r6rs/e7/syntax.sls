#!r6rs
(library (e7 syntax (1))
  (export run-tagged with-acc)
  (import (for (rnrs base (6)) run expand)
          (for (rnrs syntax-case (6)) expand)
          (for (e7 meta (1)) run expand)
          (e7 ops (1)))
  (define-syntax run-tagged
    (lambda (stx)
      (syntax-case stx ()
        ((_ x y)
         #'(let ((tmp 900))
             (+ tmp (make-tagged x y)))))))
  (define-syntax with-acc
    (lambda (stx)
      (syntax-case stx ()
        ((_ k v)
         #'(acc-score (make-acc k v)))))))
