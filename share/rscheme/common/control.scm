;;; Shared control procedures for IEEE 1178-1990, R4RS, and R5RS.
;;; Exposes first-class `call-with-current-continuation`, `map`, and `for-each`.

(define (call-with-current-continuation proc)
  (call/cc proc))

(define (map proc lst . rest)
  (if (not (procedure? proc))
      (error "map: expected procedure" proc)
      (if (null? rest)
          (let loop ((cur lst) (acc '()))
            (cond
              ((null? cur) (reverse acc))
              ((pair? cur) (loop (cdr cur) (cons (proc (car cur)) acc)))
              (else (error "map: expected proper list" lst))))
          (let ((all-lists (cons lst rest)))
            (let ((any-null?
                   (lambda (ls)
                     (let check ((xs ls))
                       (cond
                         ((null? xs) #f)
                         ((null? (car xs)) #t)
                         ((pair? (car xs)) (check (cdr xs)))
                         (else (error "map: expected proper list" (car xs)))))))
                  (cars
                   (lambda (ls)
                     (let collect ((xs ls) (acc '()))
                       (if (null? xs)
                           (reverse acc)
                           (collect (cdr xs) (cons (car (car xs)) acc))))))
                  (cdrs
                   (lambda (ls)
                     (let collect ((xs ls) (acc '()))
                       (if (null? xs)
                           (reverse acc)
                           (collect (cdr xs) (cons (cdr (car xs)) acc)))))))
              (let loop ((ls all-lists) (acc '()))
                (if (any-null? ls)
                    (reverse acc)
                    (loop (cdrs ls) (cons (apply proc (cars ls)) acc)))))))))

(define (for-each proc lst . rest)
  (if (not (procedure? proc))
      (error "for-each: expected procedure" proc)
      (if (null? rest)
          (let loop ((cur lst))
            (cond
              ((null? cur) (if #f #f))
              ((pair? cur)
               (proc (car cur))
               (loop (cdr cur)))
              (else (error "for-each: expected proper list" lst))))
          (let ((all-lists (cons lst rest)))
            (let ((any-null?
                   (lambda (ls)
                     (let check ((xs ls))
                       (cond
                         ((null? xs) #f)
                         ((null? (car xs)) #t)
                         ((pair? (car xs)) (check (cdr xs)))
                         (else (error "for-each: expected proper list" (car xs)))))))
                  (cars
                   (lambda (ls)
                     (let collect ((xs ls) (acc '()))
                       (if (null? xs)
                           (reverse acc)
                           (collect (cdr xs) (cons (car (car xs)) acc))))))
                  (cdrs
                   (lambda (ls)
                     (let collect ((xs ls) (acc '()))
                       (if (null? xs)
                           (reverse acc)
                           (collect (cdr xs) (cons (cdr (car xs)) acc)))))))
              (let loop ((ls all-lists))
                (if (any-null? ls)
                    (if #f #f)
                    (begin
                      (apply proc (cars ls))
                      (loop (cdrs ls))))))))))
