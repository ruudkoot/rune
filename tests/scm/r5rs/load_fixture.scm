;;; Fixture loaded by `tests/scm/r5rs/control_eval_r5rs.scm` via `(load ...)`.
(define r5rs-loaded-base 100)
(define-syntax r5rs-add-base
  (syntax-rules ()
    ((r5rs-add-base x) (let ((t r5rs-loaded-base)) (+ x t)))))
