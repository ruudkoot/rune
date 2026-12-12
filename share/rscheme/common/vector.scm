;;; Shared vector procedures for IEEE 1178-1990, R4RS, and R5RS.
;;; Pure Scheme implementation over core vector primitives.

(define (vector->list vec)
  (if (not (vector? vec))
      (error "vector->list: expected vector" vec)
      (let loop ((i (- (vector-length vec) 1)) (acc '()))
        (if (< i 0)
            acc
            (loop (- i 1) (cons (vector-ref vec i) acc))))))

(define (list->vector lst)
  (let ((len (length lst)))
    (let ((v (make-vector len)))
      (let loop ((i 0) (xs lst))
        (if (null? xs)
            v
            (begin
              (vector-set! v i (car xs))
              (loop (+ i 1) (cdr xs))))))))

(define (vector-fill! vec fill)
  (if (not (vector? vec))
      (error "vector-fill!: expected vector" vec)
      (let ((n (vector-length vec)))
        (let loop ((i 0))
          (if (< i n)
              (begin
                (vector-set! vec i fill)
                (loop (+ i 1)))
              (if #f #f))))))
