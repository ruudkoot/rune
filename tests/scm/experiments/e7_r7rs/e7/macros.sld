(define-library (e7 macros)
  (import (scheme base) (e7 math))
  (export sum-polys with-scaled)
  (begin
    (define scale-factor 3)
    (define-syntax with-scaled
      (syntax-rules ::: (_)
        ((with-scaled x ::: body)
         (let ((tmp (+ x :::)))
           (* scale-factor (+ tmp body))))))
    (define-syntax sum-polys
      (syntax-rules ()
        ((sum-polys a b c x0 x1)
         (+ (poly-eval a b c x0) (poly-eval a b c x1)))))))
