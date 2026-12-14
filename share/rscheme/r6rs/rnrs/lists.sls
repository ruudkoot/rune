#!r6rs
(library (rnrs lists (6))
  (export
    find for-all exists filter partition
    fold-left fold-right
    remp remove remv remq
    memp member memv memq
    assp assoc assv assq
    cons*)

  (import
    (rnrs base (6))
    (rnrs control (6)))

  (define (%check-proc who p)
    (unless (procedure? p)
      (assertion-violation who "expected procedure" p)))

  (define (%check-list who x)
    (unless (list? x)
      (assertion-violation who "expected proper list" x)))

  (define (%check-equal-lists who lists)
    (for-each (lambda (lst) (%check-list who lst)) lists)
    (when (pair? lists)
      (let ((n (length (car lists))))
        (for-each
          (lambda (lst)
            (unless (= (length lst) n)
              (assertion-violation who "lists must have the same length" lists)))
          (cdr lists)))))

  (define (%cars-and-cdrs lists)
    (let lp ((ls lists) (cars '()) (cdrs '()))
      (if (null? ls)
          (values (reverse cars) (reverse cdrs))
          (let ((p (car ls)))
            (lp (cdr ls) (cons (car p) cars) (cons (cdr p) cdrs))))))

  (define (find proc lst)
    (%check-proc 'find proc)
    (let lp ((xs lst))
      (cond
        ((null? xs) #f)
        ((pair? xs)
         (let ((x (car xs)))
           (if (proc x) x (lp (cdr xs)))))
        (else
         (assertion-violation 'find "expected proper list" lst)))))

  (define for-all
    (case-lambda
      ((proc list1)
       (%check-proc 'for-all proc)
       (%check-list 'for-all list1)
       (if (null? list1)
           #t
           (let lp ((xs list1))
             (if (null? (cdr xs))
                 (proc (car xs))
                 (and (proc (car xs))
                      (lp (cdr xs)))))))
      ((proc list1 list2)
       (%check-proc 'for-all proc)
       (%check-equal-lists 'for-all (list list1 list2))
       (if (null? list1)
           #t
           (let lp ((xs list1) (ys list2))
             (if (null? (cdr xs))
                 (proc (car xs) (car ys))
                 (and (proc (car xs) (car ys))
                      (lp (cdr xs) (cdr ys)))))))
      ((proc list1 . rest)
       (%check-proc 'for-all proc)
       (let ((all (cons list1 rest)))
         (%check-equal-lists 'for-all all)
         (if (null? list1)
             #t
             (let lp ((ls all))
               (if (null? (cdar ls))
                   (let-values (((cars _cdrs) (%cars-and-cdrs ls)))
                     (apply proc cars))
                   (let-values (((cars cdrs) (%cars-and-cdrs ls)))
                     (and (apply proc cars)
                          (lp cdrs))))))))))

  (define exists
    (case-lambda
      ((proc list1)
       (%check-proc 'exists proc)
       (%check-list 'exists list1)
       (if (null? list1)
           #f
           (let lp ((xs list1))
             (if (null? (cdr xs))
                 (proc (car xs))
                 (or (proc (car xs))
                     (lp (cdr xs)))))))
      ((proc list1 list2)
       (%check-proc 'exists proc)
       (%check-equal-lists 'exists (list list1 list2))
       (if (null? list1)
           #f
           (let lp ((xs list1) (ys list2))
             (if (null? (cdr xs))
                 (proc (car xs) (car ys))
                 (or (proc (car xs) (car ys))
                     (lp (cdr xs) (cdr ys)))))))
      ((proc list1 . rest)
       (%check-proc 'exists proc)
       (let ((all (cons list1 rest)))
         (%check-equal-lists 'exists all)
         (if (null? list1)
             #f
             (let lp ((ls all))
               (if (null? (cdar ls))
                   (let-values (((cars _cdrs) (%cars-and-cdrs ls)))
                     (apply proc cars))
                   (let-values (((cars cdrs) (%cars-and-cdrs ls)))
                     (or (apply proc cars)
                         (lp cdrs))))))))))

  (define (filter proc lst)
    (%check-proc 'filter proc)
    (%check-list 'filter lst)
    (let lp ((xs lst) (acc '()))
      (if (null? xs)
          (reverse acc)
          (let ((x (car xs)))
            (lp (cdr xs) (if (proc x) (cons x acc) acc))))))

  (define (partition proc lst)
    (%check-proc 'partition proc)
    (%check-list 'partition lst)
    (let lp ((xs lst) (ts '()) (fs '()))
      (if (null? xs)
          (values (reverse ts) (reverse fs))
          (let ((x (car xs)))
            (if (proc x)
                (lp (cdr xs) (cons x ts) fs)
                (lp (cdr xs) ts (cons x fs)))))))

  (define fold-left
    (case-lambda
      ((combine nil list1)
       (%check-proc 'fold-left combine)
       (%check-list 'fold-left list1)
       (let lp ((acc nil) (xs list1))
         (if (null? xs)
             acc
             (lp (combine acc (car xs)) (cdr xs)))))
      ((combine nil list1 list2)
       (%check-proc 'fold-left combine)
       (%check-equal-lists 'fold-left (list list1 list2))
       (let lp ((acc nil) (xs list1) (ys list2))
         (if (null? xs)
             acc
             (lp (combine acc (car xs) (car ys)) (cdr xs) (cdr ys)))))
      ((combine nil list1 . rest)
       (%check-proc 'fold-left combine)
       (let ((all (cons list1 rest)))
         (%check-equal-lists 'fold-left all)
         (let lp ((acc nil) (ls all))
           (if (null? (car ls))
               acc
               (let-values (((cars cdrs) (%cars-and-cdrs ls)))
                 (lp (apply combine acc cars) cdrs))))))))

  (define fold-right
    (case-lambda
      ((combine nil list1)
       (%check-proc 'fold-right combine)
       (%check-list 'fold-right list1)
       (let lp ((acc nil) (xs (reverse list1)))
         (if (null? xs)
             acc
             (lp (combine (car xs) acc) (cdr xs)))))
      ((combine nil list1 list2)
       (%check-proc 'fold-right combine)
       (%check-equal-lists 'fold-right (list list1 list2))
       (let lp ((acc nil) (xs (reverse list1)) (ys (reverse list2)))
         (if (null? xs)
             acc
             (lp (combine (car xs) (car ys) acc) (cdr xs) (cdr ys)))))
      ((combine nil list1 . rest)
       (%check-proc 'fold-right combine)
       (let ((all (cons list1 rest)))
         (%check-equal-lists 'fold-right all)
         (let lp ((acc nil) (ls (map reverse all)))
           (if (null? (car ls))
               acc
               (let-values (((cars cdrs) (%cars-and-cdrs ls)))
                 (lp (apply combine (append cars (list acc))) cdrs))))))))

  (define (remp proc lst)
    (%check-proc 'remp proc)
    (%check-list 'remp lst)
    (let lp ((xs lst) (acc '()))
      (if (null? xs)
          (reverse acc)
          (let ((x (car xs)))
            (lp (cdr xs) (if (proc x) acc (cons x acc)))))))

  (define (remove obj lst)
    (%check-list 'remove lst)
    (let lp ((xs lst) (acc '()))
      (if (null? xs)
          (reverse acc)
          (let ((x (car xs)))
            (lp (cdr xs) (if (equal? obj x) acc (cons x acc)))))))

  (define (remv obj lst)
    (%check-list 'remv lst)
    (let lp ((xs lst) (acc '()))
      (if (null? xs)
          (reverse acc)
          (let ((x (car xs)))
            (lp (cdr xs) (if (eqv? obj x) acc (cons x acc)))))))

  (define (remq obj lst)
    (%check-list 'remq lst)
    (let lp ((xs lst) (acc '()))
      (if (null? xs)
          (reverse acc)
          (let ((x (car xs)))
            (lp (cdr xs) (if (eq? obj x) acc (cons x acc)))))))

  (define (memp proc lst)
    (%check-proc 'memp proc)
    (let lp ((xs lst))
      (cond
        ((null? xs) #f)
        ((pair? xs)
         (if (proc (car xs)) xs (lp (cdr xs))))
        (else
         (assertion-violation 'memp "expected proper list" lst)))))

  (define (member obj lst)
    (let lp ((xs lst))
      (cond
        ((null? xs) #f)
        ((pair? xs)
         (if (equal? obj (car xs)) xs (lp (cdr xs))))
        (else
         (assertion-violation 'member "expected proper list" lst)))))

  (define (memv obj lst)
    (let lp ((xs lst))
      (cond
        ((null? xs) #f)
        ((pair? xs)
         (if (eqv? obj (car xs)) xs (lp (cdr xs))))
        (else
         (assertion-violation 'memv "expected proper list" lst)))))

  (define (memq obj lst)
    (let lp ((xs lst))
      (cond
        ((null? xs) #f)
        ((pair? xs)
         (if (eq? obj (car xs)) xs (lp (cdr xs))))
        (else
         (assertion-violation 'memq "expected proper list" lst)))))

  (define (assp proc alist)
    (%check-proc 'assp proc)
    (let lp ((xs alist))
      (cond
        ((null? xs) #f)
        ((pair? xs)
         (let ((entry (car xs)))
           (unless (pair? entry)
             (assertion-violation 'assp "expected pair in association list" entry))
           (if (proc (car entry)) entry (lp (cdr xs)))))
        (else
         (assertion-violation 'assp "expected proper list" alist)))))

  (define (assoc obj alist)
    (let lp ((xs alist))
      (cond
        ((null? xs) #f)
        ((pair? xs)
         (let ((entry (car xs)))
           (unless (pair? entry)
             (assertion-violation 'assoc "expected pair in association list" entry))
           (if (equal? obj (car entry)) entry (lp (cdr xs)))))
        (else
         (assertion-violation 'assoc "expected proper list" alist)))))

  (define (assv obj alist)
    (let lp ((xs alist))
      (cond
        ((null? xs) #f)
        ((pair? xs)
         (let ((entry (car xs)))
           (unless (pair? entry)
             (assertion-violation 'assv "expected pair in association list" entry))
           (if (eqv? obj (car entry)) entry (lp (cdr xs)))))
        (else
         (assertion-violation 'assv "expected proper list" alist)))))

  (define (assq obj alist)
    (let lp ((xs alist))
      (cond
        ((null? xs) #f)
        ((pair? xs)
         (let ((entry (car xs)))
           (unless (pair? entry)
             (assertion-violation 'assq "expected pair in association list" entry))
           (if (eq? obj (car entry)) entry (lp (cdr xs)))))
        (else
         (assertion-violation 'assq "expected proper list" alist)))))

  (define cons*
    (case-lambda
      ((x) x)
      ((x . rest)
       (let ((rev (reverse (cons x rest))))
         (let lp ((acc (car rev)) (xs (cdr rev)))
           (if (null? xs)
               acc
               (lp (cons (car xs) acc) (cdr xs))))))))
)
