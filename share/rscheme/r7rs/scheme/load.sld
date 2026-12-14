(define-library (scheme load)
  (export load)
  (import (scheme base)
          (scheme case-lambda))
  (cond-expand
    ((library (rscheme load))
     (import (rscheme load)))
    (else
     (begin
       (define load
         (case-lambda
           ((filename)
            (error "load: requires (rscheme load) runtime support" filename))
           ((filename env)
            (error "load: requires (rscheme load) runtime support" filename env))))))))
