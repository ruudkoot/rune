(define-library (scheme complex)
  (export
    angle
    imag-part
    magnitude
    make-polar
    make-rectangular
    real-part)
  (import
    (only (scheme base) define lambda if and not real? exact? = error)
    (prefix (only (rscheme core) angle imag-part magnitude make-polar make-rectangular real-part) core:))
  (begin
    (define (real-part z) (core:real-part z))
    (define (imag-part z) (core:imag-part z))
    (define (magnitude z) (core:magnitude z))
    (define (angle z) (core:angle z))
    (define (make-rectangular x y) (core:make-rectangular x y))
    (define (make-polar r theta)
      (if (not (and (real? r) (real? theta)))
          (error "make-polar: expected real numbers" r theta)
          (if (and (exact? theta) (= theta 0))
              r
              (core:make-polar r theta))))))
