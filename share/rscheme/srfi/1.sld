(define-library (srfi 1)
  (export
    ;; Constructors
    cons list xcons cons* make-list list-tabulate list-copy circular-list iota
    ;; Predicates
    pair? null? proper-list? circular-list? dotted-list? not-pair? null-list? list=
    ;; Selectors
    car cdr caar cadr cdar cddr
    caaar caadr cadar caddr cdaar cdadr cddar cdddr
    caaaar caaadr caadar caaddr cadaar cadadr caddar cadddr
    cdaaar cdaadr cdadar cdaddr cddaar cddadr cdddar cddddr
    list-ref first second third fourth fifth sixth seventh eighth ninth tenth
    car+cdr take drop take-right drop-right take! drop-right!
    split-at split-at! last last-pair
    ;; Misc
    length length+ append concatenate reverse
    append! concatenate! reverse! append-reverse append-reverse!
    zip unzip1 unzip2 unzip3 unzip4 unzip5 count
    ;; Fold, unfold & map
    fold fold-right pair-fold pair-fold-right
    reduce reduce-right unfold unfold-right
    map for-each append-map append-map! map! pair-for-each filter-map map-in-order
    ;; Filtering & partitioning
    filter partition remove filter! partition! remove!
    ;; Searching
    find find-tail any every list-index
    take-while drop-while take-while! span break span! break!
    member memq memv
    ;; Deleting
    delete delete-duplicates delete! delete-duplicates!
    ;; Association lists
    assoc assq assv alist-cons alist-copy alist-delete alist-delete!
    ;; Set operations
    lset<= lset= lset-adjoin lset-union lset-intersection lset-difference
    lset-xor lset-diff+intersection
    lset-union! lset-intersection! lset-difference! lset-xor! lset-diff+intersection!
    ;; Primitive side-effects
    set-car! set-cdr!)
  (import
    (scheme base)
    (scheme cxr))
  (include "srfi-1.scm"))
