#!r6rs
(library (rnrs records syntactic (6))
  (export
    define-record-type
    fields
    mutable
    immutable
    parent
    protocol
    sealed
    opaque
    nongenerative
    parent-rtd
    record-type-descriptor
    record-constructor-descriptor)
  (import
    (rscheme core)
    (for (except (rscheme core) assert) expand)
    (rnrs records procedural))

  (define-syntax fields
    (lambda (stx)
      (syntax-violation 'fields "misplaced aux keyword" stx)))
  (define-syntax mutable
    (lambda (stx)
      (syntax-violation 'mutable "misplaced aux keyword" stx)))
  (define-syntax immutable
    (lambda (stx)
      (syntax-violation 'immutable "misplaced aux keyword" stx)))
  (define-syntax parent
    (lambda (stx)
      (syntax-violation 'parent "misplaced aux keyword" stx)))
  (define-syntax protocol
    (lambda (stx)
      (syntax-violation 'protocol "misplaced aux keyword" stx)))
  (define-syntax sealed
    (lambda (stx)
      (syntax-violation 'sealed "misplaced aux keyword" stx)))
  (define-syntax opaque
    (lambda (stx)
      (syntax-violation 'opaque "misplaced aux keyword" stx)))
  (define-syntax nongenerative
    (lambda (stx)
      (syntax-violation 'nongenerative "misplaced aux keyword" stx)))
  (define-syntax parent-rtd
    (lambda (stx)
      (syntax-violation 'parent-rtd "misplaced aux keyword" stx)))

  (define-syntax record-type-descriptor
    (lambda (stx)
      (syntax-case stx ()
        ((_ name)
         (identifier? #'name)
         #'(name %rscheme-rtd))
        (_
         (syntax-violation 'record-type-descriptor "expected record-type name identifier" stx)))))

  (define-syntax record-constructor-descriptor
    (lambda (stx)
      (syntax-case stx ()
        ((_ name)
         (identifier? #'name)
         #'(name %rscheme-rcd))
        (_
         (syntax-violation 'record-constructor-descriptor "expected record-type name identifier" stx)))))

  (define-syntax define-record-type
    (lambda (stx)
      (letrec
        ((mk-id
           (lambda (ctx . parts)
             (let loop ((ps parts) (acc ""))
               (if (null? ps)
                   (datum->syntax ctx (string->symbol acc))
                   (let ((p (car ps)))
                     (loop (cdr ps)
                           (string-append acc (if (string? p) p (symbol->string (syntax->datum p))))))))))
         (stx->list
           (lambda (s)
             (syntax-case s ()
               (() '())
               ((a . d) (cons #'a (stx->list #'d)))
               (_ #f))))
         (mem-sym?
           (lambda (sym syms)
             (let loop ((xs syms))
               (cond
                 ((null? xs) #f)
                 ((eq? (car xs) sym) #t)
                 (else (loop (cdr xs)))))))
         (parse-field
           (lambda (rec-id spec)
             (syntax-case spec (immutable mutable)
               (fname
                (identifier? #'fname)
                (list 'immutable #'fname (mk-id #'fname rec-id "-" #'fname) #f))
               ((kw fname)
                (and (identifier? #'kw) (identifier? #'fname) (free-identifier=? #'kw #'immutable))
                (list 'immutable #'fname (mk-id #'fname rec-id "-" #'fname) #f))
               ((kw fname acc)
                (and (identifier? #'kw) (identifier? #'fname) (identifier? #'acc)
                     (free-identifier=? #'kw #'immutable))
                (list 'immutable #'fname #'acc #f))
               ((kw fname)
                (and (identifier? #'kw) (identifier? #'fname) (free-identifier=? #'kw #'mutable))
                (list 'mutable #'fname
                      (mk-id #'fname rec-id "-" #'fname)
                      (mk-id #'fname rec-id "-" #'fname "-set!")))
               ((kw fname acc mut)
                (and (identifier? #'kw) (identifier? #'fname) (identifier? #'acc) (identifier? #'mut)
                     (free-identifier=? #'kw #'mutable))
                (list 'mutable #'fname #'acc #'mut))
               (_
                (syntax-violation 'define-record-type "invalid field specifier" stx spec))))))
        (syntax-case stx ()
          ((_ name-spec clause ...)
           (let* ((name-info
                    (syntax-case #'name-spec ()
                      (rname
                       (identifier? #'rname)
                       (list #'rname
                             (mk-id #'rname "make-" #'rname)
                             (mk-id #'rname #'rname "?")))
                      ((rname ctor pred)
                       (and (identifier? #'rname) (identifier? #'ctor) (identifier? #'pred))
                       (list #'rname #'ctor #'pred))
                      (_
                       (syntax-violation 'define-record-type "invalid record name spec" stx #'name-spec))))
                  (rec-id (car name-info))
                  (ctor-id (car (cdr name-info)))
                  (pred-id (car (cdr (cdr name-info))))
                  (clauses (stx->list #'(clause ...))))
             (let loop ((cs clauses)
                        (fields-spec #f)
                        (parent-id #f)
                        (prtd-pair #f)
                        (proto-expr #f)
                        (sealed-val #f)
                        (sealed-seen #f)
                        (opaque-val #f)
                        (opaque-seen #f)
                        (uid-val #f)
                        (nongenerative-seen #f))
               (if (null? cs)
                   (let* ((parsed-fields
                            (if fields-spec
                                (let flp ((fs fields-spec) (seen '()) (acc '()))
                                  (if (null? fs)
                                      (reverse acc)
                                      (let* ((pf (parse-field rec-id (car fs)))
                                             (fsym (syntax->datum (car (cdr pf)))))
                                        (if (mem-sym? fsym seen)
                                            (syntax-violation 'define-record-type
                                              "duplicate field name" stx (car (cdr pf)))
                                            (flp (cdr fs) (cons fsym seen) (cons pf acc))))))
                                '()))
                          (tmps (generate-temporaries '(rtd rcd)))
                          (rtd-tmp (car tmps))
                          (rcd-tmp (car (cdr tmps)))
                          (field-vec-entries
                            (let evlp ((pfs parsed-fields) (acc '()))
                              (if (null? pfs)
                                  (reverse acc)
                                  (let ((pf (car pfs)))
                                    (evlp (cdr pfs)
                                          (cons (with-syntax ((mut (datum->syntax rec-id (car pf)))
                                                              (fn (datum->syntax rec-id (syntax->datum (car (cdr pf))))))
                                                  #'(quote (mut fn)))
                                                acc))))))
                          (parent-rtd-expr
                            (cond
                              (parent-id (with-syntax ((p parent-id)) #'(p %rscheme-rtd)))
                              (prtd-pair (car prtd-pair))
                              (else #'#f)))
                          (parent-rcd-expr
                            (cond
                              (parent-id (with-syntax ((p parent-id)) #'(p %rscheme-rcd)))
                              (prtd-pair (cdr prtd-pair))
                              (else #'#f)))
                          (uid-expr
                            (if uid-val
                                (with-syntax ((u (datum->syntax rec-id uid-val)))
                                  #'(quote u))
                                #'#f))
                          (sealed-expr (datum->syntax rec-id (if sealed-seen sealed-val #f)))
                          (opaque-expr (datum->syntax rec-id (if opaque-seen opaque-val #f)))
                          (proto-stx (if proto-expr proto-expr #'#f))
                          (acc-mut-defs
                            (let amlp ((pfs parsed-fields) (idx 0) (defs '()))
                              (if (null? pfs)
                                  (reverse defs)
                                  (let* ((pf (car pfs))
                                         (kind (car pf))
                                         (acc-id (car (cdr (cdr pf))))
                                         (mut-id (car (cdr (cdr (cdr pf)))))
                                         (idx-stx (datum->syntax rec-id idx))
                                         (acc-def
                                           (with-syntax ((a acc-id) (r rtd-tmp) (k idx-stx))
                                             #'(define a (record-accessor r k))))
                                         (defs1 (cons acc-def defs))
                                         (defs2
                                           (if (eq? kind 'mutable)
                                               (with-syntax ((m mut-id) (r rtd-tmp) (k idx-stx))
                                                 (cons #'(define m (record-mutator r k)) defs1))
                                               defs1)))
                                    (amlp (cdr pfs) (+ idx 1) defs2))))))
                     (with-syntax ((rname rec-id)
                                   (ctor ctor-id)
                                   (pred pred-id)
                                   (rtd-id rtd-tmp)
                                   (rcd-id rcd-tmp)
                                   (rec-sym (datum->syntax rec-id (syntax->datum rec-id)))
                                   (prtd-e parent-rtd-expr)
                                   (prcd-e parent-rcd-expr)
                                   (uid-e uid-expr)
                                   (sealed-e sealed-expr)
                                   (opaque-e opaque-expr)
                                   (proto-e proto-stx)
                                   ((fspec ...) field-vec-entries)
                                   ((amdef ...) acc-mut-defs))
                       #'(begin
                           (define rtd-id
                             (make-record-type-descriptor
                               (quote rec-sym)
                               prtd-e
                               uid-e
                               sealed-e
                               opaque-e
                               (vector fspec ...)))
                           (define rcd-id
                             (make-record-constructor-descriptor
                               rtd-id
                               prcd-e
                               proto-e))
                           (define ctor (record-constructor rcd-id))
                           (define pred (record-predicate rtd-id))
                           amdef ...
                           (define-syntax rname
                             (lambda (use-stx)
                               (syntax-case use-stx ()
                                 ((_ flag)
                                  (eq? (syntax->datum (syntax flag)) '%rscheme-rtd)
                                  (syntax rtd-id))
                                 ((_ flag)
                                  (eq? (syntax->datum (syntax flag)) '%rscheme-rcd)
                                  (syntax rcd-id))
                                 (_
                                  (syntax-violation (quote rec-sym)
                                    "record-type name cannot be used as an expression"
                                    use-stx))))))))
                   (let ((cl (car cs)))
                     (syntax-case cl ()
                       ((kw . body)
                        (identifier? #'kw)
                        (cond
                          ((free-identifier=? #'kw #'fields)
                           (if fields-spec
                               (syntax-violation 'define-record-type "duplicate fields clause" stx cl)
                               (let ((fs (stx->list #'body)))
                                 (if fs
                                     (loop (cdr cs) fs parent-id prtd-pair proto-expr
                                           sealed-val sealed-seen opaque-val opaque-seen
                                           uid-val nongenerative-seen)
                                     (syntax-violation 'define-record-type "malformed fields clause" stx cl)))))
                          ((free-identifier=? #'kw #'parent)
                           (if (or parent-id prtd-pair)
                               (syntax-violation 'define-record-type "duplicate parent/parent-rtd clause" stx cl)
                               (syntax-case #'body ()
                                 ((p)
                                  (identifier? #'p)
                                  (loop (cdr cs) fields-spec #'p prtd-pair proto-expr
                                        sealed-val sealed-seen opaque-val opaque-seen
                                        uid-val nongenerative-seen))
                                 (_ (syntax-violation 'define-record-type "invalid parent clause" stx cl)))))
                          ((free-identifier=? #'kw #'parent-rtd)
                           (if (or parent-id prtd-pair)
                               (syntax-violation 'define-record-type "duplicate parent/parent-rtd clause" stx cl)
                               (syntax-case #'body ()
                                 ((r c)
                                  (loop (cdr cs) fields-spec parent-id (cons #'r #'c) proto-expr
                                        sealed-val sealed-seen opaque-val opaque-seen
                                        uid-val nongenerative-seen))
                                 (_ (syntax-violation 'define-record-type "invalid parent-rtd clause" stx cl)))))
                          ((free-identifier=? #'kw #'protocol)
                           (if proto-expr
                               (syntax-violation 'define-record-type "duplicate protocol clause" stx cl)
                               (syntax-case #'body ()
                                 ((e)
                                  (loop (cdr cs) fields-spec parent-id prtd-pair #'e
                                        sealed-val sealed-seen opaque-val opaque-seen
                                        uid-val nongenerative-seen))
                                 (_ (syntax-violation 'define-record-type "invalid protocol clause" stx cl)))))
                          ((free-identifier=? #'kw #'sealed)
                           (if sealed-seen
                               (syntax-violation 'define-record-type "duplicate sealed clause" stx cl)
                               (syntax-case #'body ()
                                 ((b)
                                  (boolean? (syntax->datum #'b))
                                  (loop (cdr cs) fields-spec parent-id prtd-pair proto-expr
                                        (syntax->datum #'b) #t opaque-val opaque-seen
                                        uid-val nongenerative-seen))
                                 (_ (syntax-violation 'define-record-type "sealed expects boolean" stx cl)))))
                          ((free-identifier=? #'kw #'opaque)
                           (if opaque-seen
                               (syntax-violation 'define-record-type "duplicate opaque clause" stx cl)
                               (syntax-case #'body ()
                                 ((b)
                                  (boolean? (syntax->datum #'b))
                                  (loop (cdr cs) fields-spec parent-id prtd-pair proto-expr
                                        sealed-val sealed-seen (syntax->datum #'b) #t
                                        uid-val nongenerative-seen))
                                 (_ (syntax-violation 'define-record-type "opaque expects boolean" stx cl)))))
                          ((free-identifier=? #'kw #'nongenerative)
                           (if nongenerative-seen
                               (syntax-violation 'define-record-type "duplicate nongenerative clause" stx cl)
                               (syntax-case #'body ()
                                 (()
                                  (let ((gen-u (string->symbol
                                                 (string-append "__rscheme_nongenerative_"
                                                   (symbol->string (syntax->datum rec-id))
                                                   "_"
                                                   (symbol->string
                                                     (syntax->datum (car (generate-temporaries '(u)))))))))
                                    (loop (cdr cs) fields-spec parent-id prtd-pair proto-expr
                                          sealed-val sealed-seen opaque-val opaque-seen
                                          gen-u #t)))
                                 ((u)
                                  (identifier? #'u)
                                  (loop (cdr cs) fields-spec parent-id prtd-pair proto-expr
                                        sealed-val sealed-seen opaque-val opaque-seen
                                        (syntax->datum #'u) #t))
                                 (_ (syntax-violation 'define-record-type "invalid nongenerative clause" stx cl)))))
                          (else
                           (syntax-violation 'define-record-type "unknown record clause" stx cl))))
                       (_
                        (syntax-violation 'define-record-type "malformed record clause" stx cl))))))))))))
)
