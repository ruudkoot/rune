#!r6rs
(library (rnrs records inspection (6))
  (export
    record?
    record-rtd
    record-type-name
    record-type-parent
    record-type-uid
    record-type-generative?
    record-type-sealed?
    record-type-opaque?
    record-type-field-names
    record-field-mutable?)
  (import (rscheme core) (rnrs records procedural))

  (define %rec-tag '__rscheme_r6rs_record__)
  (define %cond-tag '__rscheme_r6rs_compound_cond__)

  ;; Obtain canonical &assertion / &who / &message / &irritants RTDs via nongenerative registry.
  (define %cond-rtd (make-record-type-descriptor '&condition #f '__rscheme_cond_&condition__ #f #f (vector)))
  (define %serious-rtd (make-record-type-descriptor '&serious %cond-rtd '__rscheme_cond_&serious__ #f #f (vector)))
  (define %violation-rtd (make-record-type-descriptor '&violation %serious-rtd '__rscheme_cond_&violation__ #f #f (vector)))
  (define %assertion-rtd (make-record-type-descriptor '&assertion %violation-rtd '__rscheme_cond_&assertion__ #f #f (vector)))
  (define %who-rtd (make-record-type-descriptor '&who %cond-rtd '__rscheme_cond_&who__ #f #f (vector '(immutable who))))
  (define %message-rtd (make-record-type-descriptor '&message %cond-rtd '__rscheme_cond_&message__ #f #f (vector '(immutable message))))
  (define %irritants-rtd (make-record-type-descriptor '&irritants %cond-rtd '__rscheme_cond_&irritants__ #f #f (vector '(immutable irritants))))
  (define %non-cont-rtd (make-record-type-descriptor '&non-continuable %violation-rtd '__rscheme_cond_&non-continuable__ #f #f (vector)))

  (define %mk-assertion (record-constructor (make-record-constructor-descriptor %assertion-rtd #f #f)))
  (define %mk-who (record-constructor (make-record-constructor-descriptor %who-rtd #f #f)))
  (define %mk-message (record-constructor (make-record-constructor-descriptor %message-rtd #f #f)))
  (define %mk-irritants (record-constructor (make-record-constructor-descriptor %irritants-rtd #f #f)))
  (define %mk-non-cont (record-constructor (make-record-constructor-descriptor %non-cont-rtd #f #f)))

  (define (%raise-assertion who msg . irritants)
    (let ((simples
            (if who
                (list (%mk-assertion) (%mk-who who) (%mk-message msg) (%mk-irritants irritants))
                (list (%mk-assertion) (%mk-message msg) (%mk-irritants irritants)))))
      (raise (vector %cond-tag (lambda () #f) simples))))

  (define (%check-rtd who obj)
    (if (not (record-type-descriptor? obj))
        (%raise-assertion who "expected record-type descriptor" obj)
        obj))

  (define (record? obj)
    (and (vector? obj)
         (>= (vector-length obj) 3)
         (eq? (vector-ref obj 0) %rec-tag)
         (let ((rtd (vector-ref obj 2)))
           (and (record-type-descriptor? rtd)
                (not (vector-ref rtd 6))))))

  (define (record-rtd obj)
    (if (record? obj)
        (vector-ref obj 2)
        (%raise-assertion 'record-rtd "expected non-opaque record" obj)))

  (define (record-type-name rtd)
    (%check-rtd 'record-type-name rtd)
    (vector-ref rtd 2))

  (define (record-type-parent rtd)
    (%check-rtd 'record-type-parent rtd)
    (vector-ref rtd 3))

  (define (record-type-uid rtd)
    (%check-rtd 'record-type-uid rtd)
    (vector-ref rtd 4))

  (define (record-type-generative? rtd)
    (%check-rtd 'record-type-generative? rtd)
    (not (vector-ref rtd 4)))

  (define (record-type-sealed? rtd)
    (%check-rtd 'record-type-sealed? rtd)
    (vector-ref rtd 5))

  (define (record-type-opaque? rtd)
    (%check-rtd 'record-type-opaque? rtd)
    (vector-ref rtd 6))

  (define (record-type-field-names rtd)
    (%check-rtd 'record-type-field-names rtd)
    (let* ((fvec (vector-ref rtd 7))
           (n (vector-length fvec))
           (out (make-vector n #f)))
      (let loop ((i 0))
        (if (= i n)
            out
            (begin
              (vector-set! out i (cdr (vector-ref fvec i)))
              (loop (+ i 1)))))))

  (define (record-field-mutable? rtd k)
    (%check-rtd 'record-field-mutable? rtd)
    (let ((fvec (vector-ref rtd 7)))
      (if (and (integer? k) (exact? k) (>= k 0) (< k (vector-length fvec)))
          (car (vector-ref fvec k))
          (%raise-assertion 'record-field-mutable? "field index out of range" rtd k))))
)
