#!r6rs
(library (rnrs mutable-strings (6))
  (export
    string-set! string-fill!)

  (import
    (rename (only (rscheme core) string-set!)
      (string-set! core:string-set!))
    (rnrs base (6))
    (rnrs control (6)))

  (define (string-set! s k ch)
    (unless (string? s)
      (assertion-violation 'string-set! "expected string" s))
    (unless (and (integer? k) (exact? k) (>= k 0) (< k (string-length s)))
      (assertion-violation 'string-set! "index out of range" k s))
    (unless (char? ch)
      (assertion-violation 'string-set! "expected character" ch))
    (core:string-set! s k ch))

  (define (string-fill! s ch)
    (unless (string? s)
      (assertion-violation 'string-fill! "expected string" s))
    (unless (char? ch)
      (assertion-violation 'string-fill! "expected character" ch))
    (let ((n (string-length s)))
      (let lp ((i 0))
        (when (< i n)
          (core:string-set! s i ch)
          (lp (+ i 1))))))
)
