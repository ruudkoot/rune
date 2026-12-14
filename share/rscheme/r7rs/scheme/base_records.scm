;;; Record types and parameter objects for R7RS (scheme base).

(define (%make-rtd name field-names)
  (let loop ((fs field-names) (seen '()))
    (if (null? fs)
        (%opaque-make 'rtd name (lambda () #f) (list->vector field-names))
        (let ((f (car fs)))
          (if (memq f seen)
              (error "define-record-type: duplicate field name" name f)
              (loop (cdr fs) (cons f seen)))))))

(define (%rtd-field-index rtd fname)
  (let* ((fvec (core:vector-ref rtd 4))
         (n (core:vector-length fvec)))
    (let loop ((i 0))
      (cond
        ((= i n) #f)
        ((eq? (core:vector-ref fvec i) fname) i)
        (else (loop (+ i 1)))))))

(define (%make-record-constructor rtd ctor-fields)
  (let* ((fvec (core:vector-ref rtd 4))
         (num-fields (core:vector-length fvec))
         (ctor-indices
          (let loop ((fs ctor-fields) (seen '()) (acc '()))
            (if (null? fs)
                (reverse acc)
                (let ((f (car fs)))
                  (if (memq f seen)
                      (error "define-record-type: duplicate constructor field" f)
                      (let ((idx (%rtd-field-index rtd f)))
                        (if idx
                            (loop (cdr fs) (cons f seen) (cons (+ 3 idx) acc))
                            (error "define-record-type: unknown constructor field" f))))))))
         (expected (length ctor-indices))
         (idx-vec (list->vector ctor-indices)))
    (lambda args
      (if (not (= (length args) expected))
          (error "record constructor: wrong number of arguments" expected (length args))
          (let ((rec (core:make-vector (+ 3 num-fields) (if #f #f))))
            (core:vector-set! rec 0 %opaque-tag)
            (core:vector-set! rec 1 'record)
            (core:vector-set! rec 2 rtd)
            (let loop ((i 0) (xs args))
              (if (null? xs)
                  rec
                  (begin
                    (core:vector-set! rec (core:vector-ref idx-vec i) (car xs))
                    (loop (+ i 1) (cdr xs))))))))))

(define (%make-record-predicate rtd)
  (lambda (obj)
    (and (%opaque-is? obj 'record)
         (eq? (core:vector-ref obj 2) rtd))))

(define (%make-record-accessor rtd fname)
  (let ((idx (%rtd-field-index rtd fname)))
    (if (not idx)
        (error "define-record-type: unknown field in accessor" fname)
        (let ((slot (+ 3 idx)))
          (lambda (obj)
            (if (and (%opaque-is? obj 'record)
                     (eq? (core:vector-ref obj 2) rtd))
                (core:vector-ref obj slot)
                (error "record accessor: wrong record type" fname obj)))))))

(define (%make-record-mutator rtd fname)
  (let ((idx (%rtd-field-index rtd fname)))
    (if (not idx)
        (error "define-record-type: unknown field in mutator" fname)
        (let ((slot (+ 3 idx)))
          (lambda (obj val)
            (if (and (%opaque-is? obj 'record)
                     (eq? (core:vector-ref obj 2) rtd))
                (core:vector-set! obj slot val)
                (error "record mutator: wrong record type" fname obj)))))))

(define-syntax define-record-type
  (syntax-rules ()
    ((_ #f rtd (fname acc))
     (define acc (%make-record-accessor rtd 'fname)))
    ((_ #f rtd (fname acc mut))
     (begin
       (define acc (%make-record-accessor rtd 'fname))
       (define mut (%make-record-mutator rtd 'fname))))
    ((_ #f rtd (fname acc) rest1 rest2 ...)
     (begin
       (define acc (%make-record-accessor rtd 'fname))
       (define-record-type #f rtd rest1 rest2 ...)))
    ((_ #f rtd (fname acc mut) rest1 rest2 ...)
     (begin
       (define acc (%make-record-accessor rtd 'fname))
       (define mut (%make-record-mutator rtd 'fname))
       (define-record-type #f rtd rest1 rest2 ...)))
    ((_ #t (fname other ...) ...)
     '(fname ...))
    ((_ type-name (ctor ctor-field ...) pred)
     (begin
       (define type-name (%make-rtd 'type-name '()))
       (define ctor (%make-record-constructor type-name '(ctor-field ...)))
       (define pred (%make-record-predicate type-name))))
    ((_ type-name (ctor ctor-field ...) pred field1 field2 ...)
     (begin
       (define type-name (%make-rtd 'type-name (define-record-type #t field1 field2 ...)))
       (define ctor (%make-record-constructor type-name '(ctor-field ...)))
       (define pred (%make-record-predicate type-name))
       (define-record-type #f type-name field1 field2 ...)))))

;;; ---- Parameters ----

(define %param-token (list 'rscheme-param-token))

(define (make-parameter init . rest)
  (let* ((has-conv? (pair? rest))
         (conv (if has-conv?
                   (let ((c (car rest)))
                     (if (not (null? (cdr rest)))
                         (error "make-parameter: expected 1 or 2 arguments")
                         (if (procedure? c)
                             c
                             (error "make-parameter: converter must be a procedure" c))))
                   #f))
         (box (core:vector (if has-conv? (conv init) init))))
    (case-lambda
      (() (core:vector-ref box 0))
      ((tok cmd val)
       (if (eq? tok %param-token)
           (cond
             ((eq? cmd 'swap!)
              (let ((old (core:vector-ref box 0)))
                (core:vector-set! box 0 val)
                old))
             ((eq? cmd 'convert)
              (if has-conv? (conv val) val))
             (else (error "parameter: internal error" cmd)))
           (error "parameter: wrong number of arguments" 3)))
      (args (error "parameter: wrong number of arguments" (length args))))))

(define (%parameterize-call params vals thunk)
  (let* ((n (length params))
         (pvec (list->vector params))
         (cvec (make-vector n))
         (svec (make-vector n)))
    (let convert ((i 0) (ps params) (vs vals))
      (if (null? ps)
          (dynamic-wind
            (lambda ()
              (let loop ((j 0))
                (if (= j n)
                    (if #f #f)
                    (begin
                      (core:vector-set! svec j ((vector-ref pvec j) %param-token 'swap! (vector-ref cvec j)))
                      (loop (+ j 1))))))
            thunk
            (lambda ()
              (let loop ((j (- n 1)))
                (if (< j 0)
                    (if #f #f)
                    (begin
                      ((vector-ref pvec j) %param-token 'swap! (core:vector-ref svec j))
                      (loop (- j 1)))))))
          (let ((p (car ps)))
            (if (not (procedure? p))
                (error "parameterize: expected parameter" p)
                (begin
                  (vector-set! cvec i (p %param-token 'convert (car vs)))
                  (convert (+ i 1) (cdr ps) (cdr vs)))))))))

(define-syntax parameterize
  (syntax-rules ()
    ((_ () body1 body2 ...)
     (let () body1 body2 ...))
    ((_ ((p e) ...) body1 body2 ...)
     (%parameterize-call (list p ...) (list e ...) (lambda () body1 body2 ...)))))
