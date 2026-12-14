#!r6rs
(library (e7 meta (1))
  (export make-tagged combine-2)
  (import (for (rnrs base (6)) run expand)
          (for (rnrs syntax-case (6)) expand))
  (define (combine-2 x y) (+ (* x 13) y))
  (define-syntax make-tagged
    (lambda (stx)
      (syntax-case stx ()
        ((k a b)
         (with-syntax ((bonus (datum->syntax #'k 7)))
           #`(let ((tmp bonus))
               (+ tmp (combine-2 a b)))))))))
