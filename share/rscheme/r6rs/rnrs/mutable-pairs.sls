#!r6rs
(library (rnrs mutable-pairs (6))
  (export
    set-car! set-cdr!)

  (import
    (rename (only (rscheme core) set-car! set-cdr!)
      (set-car! core:set-car!)
      (set-cdr! core:set-cdr!))
    (rnrs base (6))
    (rnrs control (6)))

  (define (set-car! p obj)
    (unless (pair? p)
      (assertion-violation 'set-car! "expected pair" p))
    (core:set-car! p obj))

  (define (set-cdr! p obj)
    (unless (pair? p)
      (assertion-violation 'set-cdr! "expected pair" p))
    (core:set-cdr! p obj))
)
