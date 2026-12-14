#!r6rs
(library (plt records_helper (1))
  (export make-plt-box plt-box? plt-box-val
          plt-secret make-plt-secret plt-secret? plt-secret-val
          plt-box-rtd)
  (import (rnrs base (6))
          (rnrs records procedural (6))
          (rnrs records syntactic (6)))

  (define-record-type plt-box
    (fields (mutable val))
    (nongenerative plt-larceny-box-uid-1))

  (define-record-type plt-secret
    (fields val)
    (opaque #t)
    (sealed #t))

  (define plt-box-rtd (record-type-descriptor plt-box)))
