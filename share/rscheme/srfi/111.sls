#!r6rs
(library (srfi 111)
  (export box box? unbox set-box!)
  (import (rnrs base (6))
          (rnrs records syntactic (6)))
  (define-record-type (<box> box box?)
    (fields (mutable value unbox set-box!))))
