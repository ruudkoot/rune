;;;; ANSI Common Lisp Chapter 14: Conses, Lists, Trees, Alists, Plists & Sets (M14).
;;;; Differential suite across rlisp (ClInterp, runevm -O0/-O2 --jit=off/all,
;;;; runevm-stack), SBCL, and CLISP.

(defun show (label val)
  (write-string label)
  (write-string ": ")
  (prin1 val)
  (terpri))

;;; 1. Basic list ops, MAKE-LIST, LIST-LENGTH (circular!), BUTLAST, LDIFF, TAILP, REVAPPEND
(show "make-list"
      (list (make-list 0)
            (make-list 3)
            (make-list 4 :initial-element 'x)))

(show "list-length"
      (let ((c (list 1 2 3)))
        (rplacd (last c) c)
        (list (list-length nil)
              (list-length '(a b c d))
              (list-length c))))

(show "butlast"
      (let ((xs (list 1 2 3 4)))
        (list (butlast '(1 2 3 4))
              (butlast '(1 2 3 4) 0)
              (butlast '(1 2 3 4) 2)
              (butlast '(1 2 3 4) 10)
              (butlast '(1 2 . 3))
              (butlast '(1 2 . 3) 2)
              (nbutlast (copy-list xs) 2)
              (nbutlast (copy-list xs) 5))))

(show "ldiff-tailp"
      (let* ((tail (list 'c 'd))
             (lst (list* 'a 'b tail))
             (dot '(1 2 . 3)))
        (list (tailp tail lst)
              (tailp nil lst)
              (tailp 'missing lst)
              (tailp 3 dot)
              (ldiff lst tail)
              (ldiff lst 'missing)
              (ldiff dot 3))))

(show "revappend-nreconc"
      (list (revappend '(1 2 3) '(4 5))
            (revappend nil '(a b))
            (nreconc (list 1 2 3) (list 4 5))))

(show "endp"
      (list (endp nil) (endp '(1))))

;;; 2. Trees: COPY-TREE, TREE-EQUAL, SUBST*, NSUBST*, SUBLIS, NSUBLIS
(show "copy-tree-eq"
      (let* ((orig '((1 2) (3 . 4)))
             (cp (copy-tree orig)))
        (list (tree-equal orig cp)
              (not (eq orig cp))
              (not (eq (car orig) (car cp)))
              (tree-equal '("a" ("b")) '("A" ("B")) :test #'string-equal)
              (tree-equal '(1 2) '(1 3)))))

(show "subst-ops-1"
      (list (subst 'x 2 '(1 (2 3) 2))
            (subst-if 0 (lambda (x) (and (integerp x) (evenp x))) '(1 (2 3) 4))
            (subst-if-not 0 (lambda (x) (or (not (integerp x)) (oddp x))) '(1 (2 3) 4))
            (subst 'x 2 '((1 . 2) (3 . 4)) :key (lambda (n) (if (numberp n) (* n 2) n)))))

(show "subst-ops-2"
      (list (nsubst 'z 'b (copy-tree '(a (b c) b)))
            (nsubst-if 9 (lambda (x) (and (numberp x) (minusp x))) (copy-tree '(1 (-2 3) -4)))
            (nsubst-if-not 9 (lambda (x) (or (not (numberp x)) (plusp x))) (copy-tree '(1 (-2 3) -4)))))

(show "sublis-ops"
      (list (sublis '((a . 1) (b . 2)) '(a (b c) (d . a)))
            (sublis '(("x" . :found)) '("a" ("X" "b"))
                    :test (lambda (a b) (and (stringp a) (stringp b) (string-equal a b))))
            (nsublis '((x . 10) (y . 20)) (copy-tree '(x (y z) x)))))

;;; 3. Alists: ACONS, PAIRLIS, COPY-ALIST, ASSOC*, RASSOC*
(show "alist-ops-1"
      (let ((al (acons 'a 1 (pairlis '(b c) '(2 3)))))
        (list (assoc 'a al)
              (assoc 'c al)
              (assoc 'z al)
              (assoc 'b (cons nil al))
              (assoc "B" '(("a" . 1) ("b" . 2)) :test #'string-equal))))

(show "alist-ops-2"
      (let ((al (acons 'a 1 (pairlis '(b c) '(2 3)))))
        (list (assoc-if #'evenp '((1 . a) (2 . b) (4 . c)))
              (assoc-if-not #'oddp '((1 . a) (2 . b)))
              (rassoc 2 al)
              (rassoc-if #'evenp '((a . 1) (b . 2)))
              (rassoc-if-not #'oddp '((a . 1) (b . 2)))
              (let ((cp (copy-alist al)))
                (rplacd (assoc 'a cp) 99)
                (list (cdr (assoc 'a cp)) (cdr (assoc 'a al)))))))

;;; 4. Membership & Sets
(show "member-ops"
      (list (member 2 '(1 2 3 4))
            (member 9 '(1 2 3))
            (member "b" '("A" "B" "C") :test #'string-equal)
            (member 2 '((1 a) (2 b) (3 c)) :key #'car)
            (member-if #'evenp '(1 3 4 5))
            (member-if-not #'oddp '(1 3 4 5))))

(show "push-adjoin"
      (let ((s '(2 3)))
        (push 1 s)
        (pushnew 2 s)
        (pushnew 0 s)
        (list s
              (adjoin 2 '(1 2 3))
              (adjoin 4 '(1 2 3))
              (adjoin "A" '("a" "b") :test #'string-equal))))

(defun sort-ints (xs)
  ;; Simple insertion sort for deterministic set comparison across implementations
  (labels ((ins (x sorted)
             (if (or (null sorted) (< x (car sorted)))
                 (cons x sorted)
                 (cons (car sorted) (ins x (cdr sorted))))))
    (let ((acc nil))
      (dolist (x xs acc)
        (setq acc (ins x acc))))))

(show "set-ops-1"
      (list (sort-ints (union '(1 2 3) '(2 3 4)))
            (sort-ints (nunion (list 1 2 3) (list 2 3 4)))
            (sort-ints (intersection '(1 2 3 4) '(2 4 5)))
            (sort-ints (nintersection (list 1 2 3 4) (list 2 4 5)))))

(show "set-ops-2"
      (list (sort-ints (set-difference '(1 2 3 4) '(2 4)))
            (sort-ints (nset-difference (list 1 2 3 4) (list 2 4)))
            (sort-ints (set-exclusive-or '(1 2 3) '(2 3 4)))
            (sort-ints (nset-exclusive-or (list 1 2 3) (list 2 3 4)))
            (subsetp '(1 2) '(3 2 1 4))
            (subsetp '(1 5) '(3 2 1 4))
            (subsetp '((1 . a)) '((1 . b) (2 . c)) :key #'car)))

;;; 5. Property lists: GETF, GET-PROPERTIES, REMF
(show "plist-ops"
      (let ((pl (list :a 1 :b 2 :c 3)))
        (multiple-value-bind (ind val tail) (get-properties pl '(:z :b :c))
          (let ((tail-copy (copy-list tail))
                (g1 (getf pl :a))
                (g2 (getf pl :missing 'none)))
            (remf pl :b)
            (list ind val tail-copy g1 g2 pl)))))

;;; 6. Mapping: MAPCAR, MAPLIST, MAPC, MAPL, MAPCAN, MAPCON
(show "map-ops-1"
      (let ((c-log nil)
            (l-log nil))
        (mapc (lambda (a b) (setq c-log (cons (+ a b) c-log))) '(1 2 3) '(10 20))
        (mapl (lambda (xs) (setq l-log (cons (car xs) l-log))) '(x y z))
        (list (mapcar #'+ '(1 2 3) '(10 20 30 40))
              (mapcar '1+ '(1 2 3))
              (maplist #'list '(1 2 3) '(a b)))))

(show "map-ops-2"
      (let ((c-log nil)
            (l-log nil))
        (mapc (lambda (a b) (setq c-log (cons (+ a b) c-log))) '(1 2 3) '(10 20))
        (mapl (lambda (xs) (setq l-log (cons (car xs) l-log))) '(x y z))
        (list (nreverse c-log)
              (nreverse l-log)
              (mapcan (lambda (x) (if (evenp x) (list x (* x 10)) nil)) '(1 2 3 4))
              (mapcon (lambda (xs) (list (length xs))) '(a b c)))))
