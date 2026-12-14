#!r6rs
(library (rnrs programs (6))
  (export
    command-line exit)

  (import
    (rnrs base (6))
    (rnrs control (6))
    (rename (only (rscheme core) command-line exit)
            (command-line core:command-line)
            (exit core:exit)))

  (define (command-line)
    (core:command-line))

  (define exit
    (case-lambda
      (() (core:exit))
      ((obj) (core:exit obj)))))
