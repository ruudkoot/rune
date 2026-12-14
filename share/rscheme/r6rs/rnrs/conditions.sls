#!r6rs
(library (rnrs conditions (6))
  (export
    &condition
    condition?
    condition
    simple-conditions
    condition-predicate
    condition-accessor
    define-condition-type
    &message make-message-condition message-condition? condition-message
    &warning make-warning warning?
    &serious make-serious-condition serious-condition?
    &error make-error error?
    &violation make-violation violation?
    &assertion make-assertion-violation assertion-violation?
    &irritants make-irritants-condition irritants-condition? condition-irritants
    &who make-who-condition who-condition? condition-who
    &non-continuable make-non-continuable-violation non-continuable-violation?
    &implementation-restriction make-implementation-restriction-violation implementation-restriction-violation?
    &lexical make-lexical-violation lexical-violation?
    &syntax make-syntax-violation syntax-violation? syntax-violation-form syntax-violation-subform
    &undefined make-undefined-violation undefined-violation?)
  (import
    (rscheme core)
    (for (except (rscheme core) assert) expand)
    (rnrs records procedural))

  (define %cond-tag '__rscheme_r6rs_compound_cond__)

  (define (%compound-cond? x)
    (and (vector? x)
         (= (vector-length x) 3)
         (eq? (vector-ref x 0) %cond-tag)))

  (define &condition-rtd
    (make-record-type-descriptor '&condition #f '__rscheme_cond_&condition__ #f #f (vector)))
  (define &condition-rcd
    (make-record-constructor-descriptor &condition-rtd #f #f))

  (define %simple-condition? (record-predicate &condition-rtd))

  (define (condition? obj)
    (or (%compound-cond? obj) (%simple-condition? obj)))

  (define (%rtd-sub? sub sup)
    (let loop ((cur sub))
      (cond
        ((eq? cur sup) #t)
        ((not cur) #f)
        (else (loop (vector-ref cur 3))))))

  (define (%check-cond-rtd who rtd)
    (if (and (record-type-descriptor? rtd) (%rtd-sub? rtd &condition-rtd))
        rtd
        (%raise-assertion who "expected condition record-type descriptor" rtd)))

  (define (simple-conditions c)
    (cond
      ((%compound-cond? c)
       (let loop ((xs (vector-ref c 2)) (acc '()))
         (if (null? xs) (reverse acc) (loop (cdr xs) (cons (car xs) acc)))))
      ((%simple-condition? c) (list c))
      (else (%raise-assertion 'simple-conditions "expected condition" c))))

  (define (condition . cs)
    (let ((all
            (let loop ((xs cs) (acc '()))
              (if (null? xs)
                  (reverse acc)
                  (let ((c (car xs)))
                    (cond
                      ((%compound-cond? c)
                       (let iloop ((ys (vector-ref c 2)) (a acc))
                         (if (null? ys)
                             (loop (cdr xs) a)
                             (iloop (cdr ys) (cons (car ys) a)))))
                      ((%simple-condition? c)
                       (loop (cdr xs) (cons c acc)))
                      (else
                       (%raise-assertion 'condition "expected condition" c))))))))
      (if (and (pair? all) (null? (cdr all)))
          (car all)
          (vector %cond-tag (lambda () #f) all))))

  (define (condition-predicate rtd)
    (%check-cond-rtd 'condition-predicate rtd)
    (let ((pred (record-predicate rtd)))
      (lambda (obj)
        (cond
          ((%simple-condition? obj) (pred obj))
          ((%compound-cond? obj)
           (let loop ((xs (vector-ref obj 2)))
             (and (pair? xs)
                  (or (pred (car xs)) (loop (cdr xs))))))
          (else #f)))))

  (define (condition-accessor rtd proc)
    (%check-cond-rtd 'condition-accessor rtd)
    (if (not (procedure? proc))
        (%raise-assertion 'condition-accessor "expected procedure" proc)
        #f)
    (let ((pred (record-predicate rtd)))
      (lambda (c)
        (cond
          ((%simple-condition? c)
           (if (pred c)
               (proc c)
               (%raise-assertion 'condition-accessor "condition does not match type" c rtd)))
          ((%compound-cond? c)
           (let loop ((xs (vector-ref c 2)))
             (cond
               ((null? xs)
                (%raise-assertion 'condition-accessor "condition does not contain matching component" c rtd))
               ((pred (car xs)) (proc (car xs)))
               (else (loop (cdr xs))))))
          (else
           (%raise-assertion 'condition-accessor "expected condition" c))))))

  (define-syntax &condition
    (make-variable-transformer
      (lambda (stx)
        (syntax-case stx ()
          ((_ flag) (eq? (syntax->datum (syntax flag)) '%rscheme-rtd) #'&condition-rtd)
          ((_ flag) (eq? (syntax->datum (syntax flag)) '%rscheme-rcd) #'&condition-rcd)
          (id (identifier? #'id) #'&condition-rtd)
          (_ (syntax-violation '&condition "invalid use of &condition" stx))))))

  (define-syntax define-condition-type
    (lambda (stx)
      (letrec
        ((stx->list
           (lambda (s)
             (syntax-case s ()
               (() '())
               ((a . d) (cons #'a (stx->list #'d)))
               (_ #f)))))
        (syntax-case stx ()
          ((_ ct super ctor pred (fname acc) ...)
           (let* ((fnames (stx->list #'(fname ...)))
                  (accs (stx->list #'(acc ...))))
             (if (not (and (identifier? #'ct) (identifier? #'ctor) (identifier? #'pred)
                           fnames accs))
                 (syntax-violation 'define-condition-type "invalid syntax" stx)
                 (let* ((tmps (generate-temporaries '(ct-rtd ct-rcd)))
                        (rtd-tmp (car tmps))
                        (rcd-tmp (car (cdr tmps)))
                        (fvec-items
                          (let loop ((fs fnames) (acc '()))
                            (if (null? fs)
                                (reverse acc)
                                (let ((f (car fs)))
                                  (if (not (identifier? f))
                                      (syntax-violation 'define-condition-type "expected field identifier" stx f)
                                      (loop (cdr fs)
                                            (cons (with-syntax ((fn (datum->syntax #'ct (syntax->datum f))))
                                                    #'(quote (immutable fn)))
                                                  acc)))))))
                        (acc-defs
                          (let loop ((as accs) (idx 0) (defs '()))
                            (if (null? as)
                                (reverse defs)
                                (let ((a (car as)))
                                  (if (not (identifier? a))
                                      (syntax-violation 'define-condition-type "expected accessor identifier" stx a)
                                      (loop (cdr as) (+ idx 1)
                                            (cons (with-syntax ((acc-id a)
                                                                (r rtd-tmp)
                                                                (k (datum->syntax #'ct idx)))
                                                    #'(define acc-id
                                                        (condition-accessor r (record-accessor r k))))
                                                  defs))))))))
                   (with-syntax ((ct-name #'ct)
                                 (ct-sym (datum->syntax #'ct (syntax->datum #'ct)))
                                 (sup #'super)
                                 (ctor-id #'ctor)
                                 (pred-id #'pred)
                                 (rtd-id rtd-tmp)
                                 (rcd-id rcd-tmp)
                                 ((fspec ...) fvec-items)
                                 ((adef ...) acc-defs))
                     #'(begin
                         (define rtd-id
                           (make-record-type-descriptor
                             (quote ct-sym)
                             sup
                             #f
                             #f
                             #f
                             (vector fspec ...)))
                         (define rcd-id
                           (make-record-constructor-descriptor rtd-id #f #f))
                         (define ctor-id (record-constructor rcd-id))
                         (define pred-id (condition-predicate rtd-id))
                         adef ...
                         (define-syntax ct-name
                           (make-variable-transformer
                             (lambda (use-stx)
                               (syntax-case use-stx ()
                                 ((_ flag)
                                  (eq? (syntax->datum (syntax flag)) '%rscheme-rtd)
                                  (syntax rtd-id))
                                 ((_ flag)
                                  (eq? (syntax->datum (syntax flag)) '%rscheme-rcd)
                                  (syntax rcd-id))
                                 (id
                                  (identifier? (syntax id))
                                  (syntax rtd-id))
                                 (_
                                  (syntax-violation (quote ct-sym)
                                    "invalid use of condition type" use-stx))))))))))))))))

  (define-syntax %define-std-condition-type
    (lambda (stx)
      (syntax-case stx ()
        ((_ ct sup uid ctor pred (fname acc) ...)
         (let* ((tmps (generate-temporaries '(ct-rtd ct-rcd)))
                (rtd-tmp (car tmps))
                (rcd-tmp (car (cdr tmps)))
                (stx->list
                  (lambda (s)
                    (let lp ((cur s))
                      (syntax-case cur ()
                        (() '())
                        ((a . d) (cons #'a (lp #'d)))))))
                (fnames (stx->list #'(fname ...)))
                (accs (stx->list #'(acc ...)))
                (fvec-items
                  (let lp ((fs fnames) (acc '()))
                    (if (null? fs)
                        (reverse acc)
                        (lp (cdr fs)
                            (cons (with-syntax ((fn (datum->syntax #'ct (syntax->datum (car fs)))))
                                    #'(quote (immutable fn)))
                                  acc)))))
                (acc-defs
                  (let lp ((as accs) (idx 0) (defs '()))
                    (if (null? as)
                        (reverse defs)
                        (lp (cdr as) (+ idx 1)
                            (cons (with-syntax ((acc-id (car as))
                                                (r rtd-tmp)
                                                (k (datum->syntax #'ct idx)))
                                    #'(define acc-id
                                        (condition-accessor r (record-accessor r k))))
                                  defs))))))
           (with-syntax ((rtd-id rtd-tmp)
                         (rcd-id rcd-tmp)
                         (ct-sym (datum->syntax #'ct (syntax->datum #'ct)))
                         ((fspec ...) fvec-items)
                         ((adef ...) acc-defs))
             #'(begin
                 (define rtd-id
                   (make-record-type-descriptor
                     (quote ct-sym)
                     sup
                     (quote uid)
                     #f
                     #f
                     (vector fspec ...)))
                 (define rcd-id
                   (make-record-constructor-descriptor rtd-id #f #f))
                 (define ctor (record-constructor rcd-id))
                 (define pred (condition-predicate rtd-id))
                 adef ...
                 (define-syntax ct
                   (make-variable-transformer
                     (lambda (use-stx)
                       (syntax-case use-stx ()
                         ((_ flag)
                          (eq? (syntax->datum (syntax flag)) '%rscheme-rtd)
                          (syntax rtd-id))
                         ((_ flag)
                          (eq? (syntax->datum (syntax flag)) '%rscheme-rcd)
                          (syntax rcd-id))
                         (id
                          (identifier? (syntax id))
                          (syntax rtd-id))
                         (_
                          (syntax-violation (quote ct-sym)
                            "invalid use of condition type" use-stx)))))))))))))

  (%define-std-condition-type &message &condition __rscheme_cond_&message__
    make-message-condition message-condition? (message condition-message))
  (%define-std-condition-type &warning &condition __rscheme_cond_&warning__
    make-warning warning?)
  (%define-std-condition-type &serious &condition __rscheme_cond_&serious__
    make-serious-condition serious-condition?)
  (%define-std-condition-type &error &serious __rscheme_cond_&error__
    make-error error?)
  (%define-std-condition-type &violation &serious __rscheme_cond_&violation__
    make-violation violation?)
  (%define-std-condition-type &assertion &violation __rscheme_cond_&assertion__
    make-assertion-violation assertion-violation?)
  (%define-std-condition-type &irritants &condition __rscheme_cond_&irritants__
    make-irritants-condition irritants-condition? (irritants condition-irritants))
  (%define-std-condition-type &who &condition __rscheme_cond_&who__
    make-who-condition who-condition? (who condition-who))
  (%define-std-condition-type &non-continuable &violation __rscheme_cond_&non-continuable__
    make-non-continuable-violation non-continuable-violation?)
  (%define-std-condition-type &implementation-restriction &violation __rscheme_cond_&implementation-restriction__
    make-implementation-restriction-violation implementation-restriction-violation?)
  (%define-std-condition-type &lexical &violation __rscheme_cond_&lexical__
    make-lexical-violation lexical-violation?)
  (%define-std-condition-type &syntax &violation __rscheme_cond_&syntax__
    make-syntax-violation syntax-violation?
    (form syntax-violation-form)
    (subform syntax-violation-subform))
  (%define-std-condition-type &undefined &violation __rscheme_cond_&undefined__
    make-undefined-violation undefined-violation?)

  (define (%raise-non-continuable!)
    (raise-continuable
      (condition (make-non-continuable-violation)
                 (make-who-condition 'raise)
                 (make-message-condition "handler returned from non-continuable exception")))
    (%raise-non-continuable!))

  (define (%raise-assertion who msg . irritants)
    (let ((c (if who
                 (condition (make-assertion-violation)
                            (make-who-condition who)
                            (make-message-condition msg)
                            (make-irritants-condition irritants))
                 (condition (make-assertion-violation)
                            (make-message-condition msg)
                            (make-irritants-condition irritants)))))
      (raise-continuable c)
      (%raise-non-continuable!)))
)
