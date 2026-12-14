#!r6rs
(library (plt macros (1 0))
  (export phase-add-macro define-const-macro)
  (import
    (for (rnrs base (6)) run expand (meta 2))
    (for (rnrs syntax-case (6)) expand (meta 2))
    (for (plt verlib (1 2)) expand))

  ;; Transformer using ver-add imported strictly at phase 1 (expand)
  (define-syntax phase-add-macro
    (lambda (stx)
      (syntax-case stx ()
        ((_ a b)
         (let ((va (syntax->datum #'a))
               (vb (syntax->datum #'b)))
           (with-syntax ((sum (datum->syntax #'_ (ver-add va vb))))
             #'(quote sum)))))))

  ;; Macro-generating macro exercising (meta 2)
  (define-syntax define-const-macro
    (lambda (stx)
      (syntax-case stx ()
        ((_ mname val)
         #'(define-syntax mname
             (lambda (use-stx)
               (syntax-case use-stx ()
                 ((_) #'val)))))))))
