(define-library (scheme time)
  (export current-jiffy current-second jiffies-per-second)
  (import (scheme base))
  (cond-expand
    ((library (rscheme time))
     (import (rscheme time)))
    (else
     (begin
       (define (current-jiffy)
         (error "current-jiffy: requires (rscheme time) runtime primitive"))
       (define (current-second)
         (error "current-second: requires (rscheme time) runtime primitive"))
       (define (jiffies-per-second)
         (error "jiffies-per-second: requires (rscheme time) runtime primitive"))))))
