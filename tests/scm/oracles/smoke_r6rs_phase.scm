#!r6rs
(import (only (rnrs base) define-syntax lambda define +)
        (only (rnrs io simple) display newline)
        (only (rnrs syntax-case) syntax-case syntax datum->syntax syntax->datum))
;; Missing (for (rnrs base) expand): accepted under implicit phasing (chezscheme, guile),
;; rejected under strict explicit phasing (plt-r6rs).
(define-syntax m
  (lambda (stx)
    (syntax-case stx ()
      ((k v)
       (datum->syntax #'k (+ (syntax->datum #'v) 1))))))
(display (m 41))
(newline)
