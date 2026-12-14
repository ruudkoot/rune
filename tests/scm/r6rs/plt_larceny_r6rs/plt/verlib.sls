#!r6rs
(library (plt verlib (1 2 3))
  (export ver-tag ver-add ver-mul (rename (ver-priv ver-pub)))
  (import (rnrs base (6)))
  (define ver-tag '(1 2 3))
  (define (ver-add x y) (+ x y))
  (define (ver-mul x y) (* x y))
  (define ver-priv 'from-verlib-1.2.3))
