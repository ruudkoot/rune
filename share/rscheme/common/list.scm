;;; Shared core list procedures for IEEE 1178-1990, R4RS, R5RS, R6RS, and R7RS.
;;; Pure Scheme implementation using core pair/equality primitives.

(define (caar x) (car (car x)))
(define (cadr x) (car (cdr x)))
(define (cdar x) (cdr (car x)))
(define (cddr x) (cdr (cdr x)))

(define (caaar x) (car (car (car x))))
(define (caadr x) (car (car (cdr x))))
(define (cadar x) (car (cdr (car x))))
(define (caddr x) (car (cdr (cdr x))))
(define (cdaar x) (cdr (car (car x))))
(define (cdadr x) (cdr (car (cdr x))))
(define (cddar x) (cdr (cdr (car x))))
(define (cdddr x) (cdr (cdr (cdr x))))

(define (caaaar x) (car (car (car (car x)))))
(define (caaadr x) (car (car (car (cdr x)))))
(define (caadar x) (car (car (cdr (car x)))))
(define (caaddr x) (car (car (cdr (cdr x)))))
(define (cadaar x) (car (cdr (car (car x)))))
(define (cadadr x) (car (cdr (car (cdr x)))))
(define (caddar x) (car (cdr (cdr (car x)))))
(define (cadddr x) (car (cdr (cdr (cdr x)))))
(define (cdaaar x) (cdr (car (car (car x)))))
(define (cdaadr x) (cdr (car (car (cdr x)))))
(define (cdadar x) (cdr (car (cdr (car x)))))
(define (cdaddr x) (cdr (car (cdr (cdr x)))))
(define (cddaar x) (cdr (cdr (car (car x)))))
(define (cddadr x) (cdr (cdr (car (cdr x)))))
(define (cdddar x) (cdr (cdr (cdr (car x)))))
(define (cddddr x) (cdr (cdr (cdr (cdr x)))))

(define (list-tail lst k)
  (if (not (and (integer? k) (exact? k) (>= k 0)))
      (error "list-tail: expected non-negative exact integer index" k)
      (let loop ((cur lst) (i k))
        (cond
          ((= i 0) cur)
          ((pair? cur) (loop (cdr cur) (- i 1)))
          (else (error "list-tail: index out of range" lst k))))))

(define (list-ref lst k)
  (if (not (and (integer? k) (exact? k) (>= k 0)))
      (error "list-ref: expected non-negative exact integer index" k)
      (let loop ((cur lst) (i k))
        (cond
          ((not (pair? cur)) (error "list-ref: index out of range" lst k))
          ((= i 0) (car cur))
          (else (loop (cdr cur) (- i 1)))))))

(define (memq obj lst)
  (let loop ((cur lst))
    (cond
      ((null? cur) #f)
      ((pair? cur) (if (eq? obj (car cur)) cur (loop (cdr cur))))
      (else (error "memq: expected proper list" lst)))))

(define (memv obj lst)
  (let loop ((cur lst))
    (cond
      ((null? cur) #f)
      ((pair? cur) (if (eqv? obj (car cur)) cur (loop (cdr cur))))
      (else (error "memv: expected proper list" lst)))))

(define (member obj lst)
  (let loop ((cur lst))
    (cond
      ((null? cur) #f)
      ((pair? cur) (if (equal? obj (car cur)) cur (loop (cdr cur))))
      (else (error "member: expected proper list" lst)))))

(define (assq obj alist)
  (let loop ((cur alist))
    (cond
      ((null? cur) #f)
      ((pair? cur)
       (let ((entry (car cur)))
         (if (pair? entry)
             (if (eq? obj (car entry)) entry (loop (cdr cur)))
             (error "assq: expected pair entry in alist" entry))))
      (else (error "assq: expected proper alist" alist)))))

(define (assv obj alist)
  (let loop ((cur alist))
    (cond
      ((null? cur) #f)
      ((pair? cur)
       (let ((entry (car cur)))
         (if (pair? entry)
             (if (eqv? obj (car entry)) entry (loop (cdr cur)))
             (error "assv: expected pair entry in alist" entry))))
      (else (error "assv: expected proper alist" alist)))))

(define (assoc obj alist)
  (let loop ((cur alist))
    (cond
      ((null? cur) #f)
      ((pair? cur)
       (let ((entry (car cur)))
         (if (pair? entry)
             (if (equal? obj (car entry)) entry (loop (cdr cur)))
             (error "assoc: expected pair entry in alist" entry))))
      (else (error "assoc: expected proper alist" alist)))))
