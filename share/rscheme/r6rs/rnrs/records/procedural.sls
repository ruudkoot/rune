#!r6rs
(library (rnrs records procedural (6))
  (export
    make-record-type-descriptor
    make-record-constructor-descriptor
    record-constructor
    record-predicate
    record-accessor
    record-mutator
    record-type-descriptor?)
  (import (rscheme core))

  ;; Canonical internal tags shared across (rnrs records *) and (rnrs conditions).
  ;; Slot 1 holds a fresh closure so (equal? a b) iff (eqv? a b) per R6RS §11.5.
  (define %rtd-tag '__rscheme_r6rs_rtd__)
  (define %rcd-tag '__rscheme_r6rs_rcd__)
  (define %rec-tag '__rscheme_r6rs_record__)
  (define %cond-tag '__rscheme_r6rs_compound_cond__)

  ;; Mutable box holding alist of (uid-symbol . rtd) for nongenerative RTDs.
  (define %nongenerative-cell (vector '()))

  (define (%find-nongenerative uid)
    (let loop ((xs (vector-ref %nongenerative-cell 0)))
      (cond
        ((null? xs) #f)
        ((eq? (car (car xs)) uid) (cdr (car xs)))
        (else (loop (cdr xs))))))

  (define (%register-nongenerative! uid rtd)
    (vector-set! %nongenerative-cell 0
      (cons (cons uid rtd) (vector-ref %nongenerative-cell 0))))

  (define (%rtd? x)
    (and (vector? x)
         (= (vector-length x) 10)
         (eq? (vector-ref x 0) %rtd-tag)))

  (define (%rcd? x)
    (and (vector? x)
         (= (vector-length x) 5)
         (eq? (vector-ref x 0) %rcd-tag)))

  (define (%rec? x)
    (and (vector? x)
         (>= (vector-length x) 3)
         (eq? (vector-ref x 0) %rec-tag)))

  (define (%rtd-name rtd) (vector-ref rtd 2))
  (define (%rtd-parent rtd) (vector-ref rtd 3))
  (define (%rtd-uid rtd) (vector-ref rtd 4))
  (define (%rtd-sealed? rtd) (vector-ref rtd 5))
  (define (%rtd-opaque? rtd) (vector-ref rtd 6))
  (define (%rtd-fields rtd) (vector-ref rtd 7))
  (define (%rtd-own-count rtd) (vector-ref rtd 8))
  (define (%rtd-parent-total rtd) (vector-ref rtd 9))

  (define (%rtd-total-fields rtd)
    (+ (%rtd-parent-total rtd) (%rtd-own-count rtd)))

  (define (%rtd-sub? sub sup)
    (let loop ((cur sub))
      (cond
        ((eq? cur sup) #t)
        ((not cur) #f)
        (else (loop (%rtd-parent cur))))))

  (define (%alloc-rtd name parent uid sealed? opaque? fields-vec)
    (let ((own-cnt (vector-length fields-vec))
          (parent-tot (if parent (%rtd-total-fields parent) 0))
          (eff-opaque (if opaque?
                          #t
                          (if parent (%rtd-opaque? parent) #f))))
      (vector %rtd-tag
              (lambda () #f)
              name
              parent
              uid
              (if sealed? #t #f)
              eff-opaque
              fields-vec
              own-cnt
              parent-tot)))

  (define (%make-simple-inst rtd . vals)
    (let* ((tot (%rtd-total-fields rtd))
           (v (make-vector (+ 3 tot) #f)))
      (vector-set! v 0 %rec-tag)
      (vector-set! v 1 (lambda () #f))
      (vector-set! v 2 rtd)
      (let loop ((i 3) (xs vals))
        (if (null? xs)
            v
            (begin
              (vector-set! v i (car xs))
              (loop (+ i 1) (cdr xs)))))))

  ;; Pre-register base condition RTDs so procedural errors raise real &assertion conditions
  ;; matching (rnrs conditions) RTDs identically (eq?).
  (define %cond-rtd
    (let ((r (%alloc-rtd '&condition #f '__rscheme_cond_&condition__ #f #f (vector))))
      (%register-nongenerative! '__rscheme_cond_&condition__ r)
      r))
  (define %serious-rtd
    (let ((r (%alloc-rtd '&serious %cond-rtd '__rscheme_cond_&serious__ #f #f (vector))))
      (%register-nongenerative! '__rscheme_cond_&serious__ r)
      r))
  (define %violation-rtd
    (let ((r (%alloc-rtd '&violation %serious-rtd '__rscheme_cond_&violation__ #f #f (vector))))
      (%register-nongenerative! '__rscheme_cond_&violation__ r)
      r))
  (define %assertion-rtd
    (let ((r (%alloc-rtd '&assertion %violation-rtd '__rscheme_cond_&assertion__ #f #f (vector))))
      (%register-nongenerative! '__rscheme_cond_&assertion__ r)
      r))
  (define %who-rtd
    (let ((r (%alloc-rtd '&who %cond-rtd '__rscheme_cond_&who__ #f #f
                         (vector (cons #f 'who)))))
      (%register-nongenerative! '__rscheme_cond_&who__ r)
      r))
  (define %message-rtd
    (let ((r (%alloc-rtd '&message %cond-rtd '__rscheme_cond_&message__ #f #f
                         (vector (cons #f 'message)))))
      (%register-nongenerative! '__rscheme_cond_&message__ r)
      r))
  (define %irritants-rtd
    (let ((r (%alloc-rtd '&irritants %cond-rtd '__rscheme_cond_&irritants__ #f #f
                         (vector (cons #f 'irritants)))))
      (%register-nongenerative! '__rscheme_cond_&irritants__ r)
      r))
  (define %non-cont-rtd
    (let ((r (%alloc-rtd '&non-continuable %violation-rtd '__rscheme_cond_&non-continuable__ #f #f (vector))))
      (%register-nongenerative! '__rscheme_cond_&non-continuable__ r)
      r))

  (define (%raise-assertion who msg . irritants)
    (let* ((a (%make-simple-inst %assertion-rtd))
           (m (%make-simple-inst %message-rtd msg))
           (irr (%make-simple-inst %irritants-rtd irritants))
           (simples (if who
                        (list a (%make-simple-inst %who-rtd who) m irr)
                        (list a m irr)))
           (c (vector %cond-tag (lambda () #f) simples)))
      (raise c)))

  (define (%parse-fields who fields)
    (if (not (vector? fields))
        (%raise-assertion who "fields must be a vector" fields)
        (let* ((n (vector-length fields))
               (out (make-vector n #f)))
          (let loop ((i 0))
            (if (= i n)
                out
                (let ((spec (vector-ref fields i)))
                  (cond
                    ((and (pair? spec)
                          (pair? (cdr spec))
                          (null? (cdr (cdr spec)))
                          (symbol? (car (cdr spec)))
                          (or (eq? (car spec) 'mutable)
                              (eq? (car spec) 'immutable)))
                     (vector-set! out i
                       (cons (eq? (car spec) 'mutable) (car (cdr spec)))))
                    (else
                     (%raise-assertion who "invalid field specifier" spec)))
                  (loop (+ i 1))))))))

  (define (%fields-equal? v1 v2)
    (let ((n (vector-length v1)))
      (and (= n (vector-length v2))
           (let loop ((i 0))
             (if (= i n)
                 #t
                 (let ((e1 (vector-ref v1 i))
                       (e2 (vector-ref v2 i)))
                   (and (eq? (car e1) (car e2))
                        (eq? (cdr e1) (cdr e2))
                        (loop (+ i 1)))))))))

  (define (record-type-descriptor? obj)
    (%rtd? obj))

  (define (make-record-type-descriptor name parent uid sealed? opaque? fields)
    (if (not (symbol? name))
        (%raise-assertion 'make-record-type-descriptor "name must be a symbol" name)
        #f)
    (if parent
        (begin
          (if (not (%rtd? parent))
              (%raise-assertion 'make-record-type-descriptor "parent must be #f or an rtd" parent)
              #f)
          (if (%rtd-sealed? parent)
              (%raise-assertion 'make-record-type-descriptor "cannot extend sealed parent record type" parent)
              #f))
        #f)
    (if (and uid (not (symbol? uid)))
        (%raise-assertion 'make-record-type-descriptor "uid must be #f or a symbol" uid)
        #f)
    (let ((parsed (%parse-fields 'make-record-type-descriptor fields))
          (s? (if sealed? #t #f))
          (o? (if opaque? #t (if parent (%rtd-opaque? parent) #f))))
      (if uid
          (let ((existing (%find-nongenerative uid)))
            (if existing
                (if (and (eq? parent (%rtd-parent existing))
                         (eq? s? (%rtd-sealed? existing))
                         (eq? o? (%rtd-opaque? existing))
                         (%fields-equal? parsed (%rtd-fields existing)))
                    existing
                    (%raise-assertion 'make-record-type-descriptor
                      "nongenerative record type uid mismatch" uid))
                (let ((r (%alloc-rtd name parent uid s? o? parsed)))
                  (%register-nongenerative! uid r)
                  r)))
          (%alloc-rtd name parent #f s? o? parsed))))

  (define (%make-default-rcd rtd)
    (let ((parent (%rtd-parent rtd)))
      (vector %rcd-tag
              (lambda () #f)
              rtd
              (if parent (%make-default-rcd parent) #f)
              #f)))

  (define (make-record-constructor-descriptor rtd parent-cd protocol)
    (if (not (%rtd? rtd))
        (%raise-assertion 'make-record-constructor-descriptor "expected record-type descriptor" rtd)
        #f)
    (let ((parent (%rtd-parent rtd)))
      (if parent-cd
          (begin
            (if (not (%rcd? parent-cd))
                (%raise-assertion 'make-record-constructor-descriptor
                  "parent-constructor-descriptor must be #f or an rcd" parent-cd)
                #f)
            (if (not parent)
                (%raise-assertion 'make-record-constructor-descriptor
                  "parent-constructor-descriptor provided for base record type" parent-cd)
                #f)
            (if (not (eq? (vector-ref parent-cd 2) parent))
                (%raise-assertion 'make-record-constructor-descriptor
                  "parent-constructor-descriptor does not match parent rtd" parent-cd)
                #f))
          #f)
      (if (and protocol (not (procedure? protocol)))
          (%raise-assertion 'make-record-constructor-descriptor
            "protocol must be #f or a procedure" protocol)
          #f)
      (if (and (not protocol) parent-cd (vector-ref parent-cd 4))
          (%raise-assertion 'make-record-constructor-descriptor
            "default protocol cannot be used with custom parent constructor protocol"
            parent-cd)
          #f)
      (let ((eff-parent-cd
              (if parent
                  (if parent-cd parent-cd (%make-default-rcd parent))
                  #f)))
        (vector %rcd-tag (lambda () #f) rtd eff-parent-cd protocol))))

  (define (%exact-count? args n)
    (let loop ((xs args) (k n))
      (cond
        ((= k 0) (null? xs))
        ((null? xs) #f)
        (else (loop (cdr xs) (- k 1))))))

  (define (%instantiate-rtd rtd all-vals)
    (let* ((tot (%rtd-total-fields rtd))
           (v (make-vector (+ 3 tot) #f)))
      (vector-set! v 0 %rec-tag)
      (vector-set! v 1 (lambda () #f))
      (vector-set! v 2 rtd)
      (let loop ((i 3) (xs all-vals))
        (if (null? xs)
            v
            (begin
              (vector-set! v i (car xs))
              (loop (+ i 1) (cdr xs)))))))

  (define (%build-chain-constructor rcd leaf-rtd finish)
    (let* ((rtd (vector-ref rcd 2))
           (parent-cd (vector-ref rcd 3))
           (protocol (vector-ref rcd 4))
           (own-cnt (%rtd-own-count rtd)))
      (if (not parent-cd)
          (let ((new
                  (lambda own-args
                    (if (not (%exact-count? own-args own-cnt))
                        (%raise-assertion 'record-constructor
                          "wrong number of record field arguments" own-args)
                        (finish own-args)))))
            (if protocol (protocol new) new))
          (if (not protocol)
              (let ((tot (%rtd-total-fields rtd)))
                (lambda all-args
                  (if (not (%exact-count? all-args tot))
                      (%raise-assertion 'record-constructor
                        "wrong number of record field arguments" all-args)
                      (finish all-args))))
              (let ((n
                      (lambda parent-args
                        (let ((parent-ctor
                                (%build-chain-constructor
                                  parent-cd
                                  leaf-rtd
                                  (lambda (parent-vals)
                                    (lambda own-args
                                      (if (not (%exact-count? own-args own-cnt))
                                          (%raise-assertion 'record-constructor
                                            "wrong number of record field arguments" own-args)
                                          (finish (append parent-vals own-args))))))))
                          (apply parent-ctor parent-args)))))
                (protocol n))))))

  (define (record-constructor rcd)
    (if (not (%rcd? rcd))
        (%raise-assertion 'record-constructor "expected record-constructor descriptor" rcd)
        (let ((leaf-rtd (vector-ref rcd 2)))
          (%build-chain-constructor rcd leaf-rtd
            (lambda (all-vals) (%instantiate-rtd leaf-rtd all-vals))))))

  (define (record-predicate rtd)
    (if (not (%rtd? rtd))
        (%raise-assertion 'record-predicate "expected record-type descriptor" rtd)
        (lambda (obj)
          (and (%rec? obj)
               (%rtd-sub? (vector-ref obj 2) rtd)))))

  (define (%valid-field-index? rtd k)
    (and (integer? k) (exact? k) (>= k 0) (< k (%rtd-own-count rtd))))

  (define (record-accessor rtd k)
    (if (not (%rtd? rtd))
        (%raise-assertion 'record-accessor "expected record-type descriptor" rtd)
        #f)
    (if (not (%valid-field-index? rtd k))
        (%raise-assertion 'record-accessor "field index out of range" rtd k)
        #f)
    (let ((slot (+ 3 (%rtd-parent-total rtd) k)))
      (lambda (obj)
        (if (and (%rec? obj) (%rtd-sub? (vector-ref obj 2) rtd))
            (vector-ref obj slot)
            (%raise-assertion 'record-accessor "record does not match accessor type" obj rtd)))))

  (define (record-mutator rtd k)
    (if (not (%rtd? rtd))
        (%raise-assertion 'record-mutator "expected record-type descriptor" rtd)
        #f)
    (if (not (%valid-field-index? rtd k))
        (%raise-assertion 'record-mutator "field index out of range" rtd k)
        #f)
    (let ((fspec (vector-ref (%rtd-fields rtd) k)))
      (if (not (car fspec))
          (%raise-assertion 'record-mutator "cannot create mutator for immutable field" rtd k)
          (let ((slot (+ 3 (%rtd-parent-total rtd) k)))
            (lambda (obj val)
              (if (and (%rec? obj) (%rtd-sub? (vector-ref obj 2) rtd))
                  (vector-set! obj slot val)
                  (%raise-assertion 'record-mutator "record does not match mutator type" obj rtd)))))))
)
