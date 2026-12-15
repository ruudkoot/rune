;;;; ANSI Common Lisp Chapter 5: Generalized Reference (SETF) tests (M11).
;;;; Must produce identical output across ClInterp, runevm (-O0/-O2, --jit=off/all),
;;;; runevm-stack, SBCL, and CLISP.

(defun show (label val)
  (write-string label)
  (write-string ": ")
  (prin1 val)
  (terpri))

;;; 1. Standard places: CAR/CDR, FIRST..TENTH, REST, CXR, NTH, NTHCDR, ELT, SVREF, SUBSEQ
(let ((xs (list 1 2 3 4 5 6 7 8 9 10)))
  (setf (car xs) 11
        (second xs) 22
        (fifth xs) 55
        (tenth xs) 100
        (nth 2 xs) 33)
  (show "setf-list-pos" xs))

(let ((tree (list (list (list 1 2) 3) (list 4 5))))
  (setf (caaar tree) 'a
        (cadar tree) 'b
        (cdadr tree) '(z))
  (show "setf-cxr" tree))

(let ((xs (list 1 2 3 4)))
  (setf (cadddr xs) 44)
  (setf (rest (cdr xs)) '(33 44))
  (show "setf-rest-cxr" xs))

(let ((lst (list 'a 'b 'c))
      (vec (vector 10 20 30)))
  (setf (elt lst 1) 'bb)
  (setf (svref vec 1) 200)
  (setf (elt vec 2) 300)
  (show "setf-elt" (list lst (svref vec 0) (svref vec 1) (svref vec 2))))

(let ((lst (list 1 2 3 4 5))
      (vec (vector 10 20 30 40 50)))
  (setf (subseq lst 1 4) '(20 30 40))
  (setf (subseq vec 1 4) (vector 200 300 400))
  (show "setf-subseq" (list lst (svref vec 0) (svref vec 1) (svref vec 2) (svref vec 3) (svref vec 4))))

;;; 2. SYMBOL-VALUE, FDEFINITION, SYMBOL-FUNCTION, and (defun (setf foo) ...) fallback
(defvar *m11-setf-sv* 10)
(setf (symbol-value '*m11-setf-sv*) 42)
(show "setf-symval" *m11-setf-sv*)

(defun m11-gfn (x) (+ x 1))
(setf (fdefinition 'm11-gfn) (lambda (x) (+ x 10)))
(show "setf-fdef" (m11-gfn 5))
(setf (symbol-function 'm11-gfn) (lambda (x) (* x 3)))
(show "setf-symfn" (m11-gfn 5))

(defun m11-fallback-cell (box) (car box))
(defun (setf m11-fallback-cell) (new-val box)
  (rplaca box new-val)
  new-val)
(let ((cnt 0)
      (box (list 1)))
  (let ((ret (setf (m11-fallback-cell (progn (setq cnt (1+ cnt)) box)) 88)))
    (show "setf-fallback" (list ret (car box) cnt))))

;;; 3. DEFSETF short form and long form (with multiple store vars & &optional/&key/&environment)
(defun m11-get-box (b) (car b))
(defun m11-set-box (b v) (rplaca b v) v)
(defsetf m11-get-box m11-set-box)

(let ((cnt 0)
      (b (list 0)))
  (let ((r (setf (m11-get-box (progn (setq cnt (1+ cnt)) b)) 77)))
    (show "defsetf-short" (list r (car b) cnt))))

(defun m11-pair-vals (p &optional (scale 1))
  (values (* scale (car p)) (* scale (cdr p))))
(defsetf m11-pair-vals (p &optional (scale 1 scale-p) &environment env) (v1 v2)
  (declare (ignore env))
  `(progn
     (rplaca ,p (+ ,v1 (if ,scale-p ,scale 0)))
     (rplacd ,p ,v2)
     (values ,v1 ,v2)))

(defun m11-pair-kw (p &key (offset 0))
  (values (+ (car p) offset) (+ (cdr p) offset)))
(defsetf m11-pair-kw (p &key (offset 0) &environment env) (v1 v2)
  (declare (ignore env))
  `(progn
     (rplaca ,p (+ ,v1 ,offset))
     (rplacd ,p (+ ,v2 ,offset))
     (values ,v1 ,v2)))

(let ((cnt 0)
      (p (cons 0 0))
      (q (cons 0 0)))
  (let ((mvs1 (multiple-value-list
               (setf (m11-pair-vals (progn (setq cnt (1+ cnt)) p) 10)
                     (values 5 6))))
        (mvs2 (multiple-value-list
               (setf (m11-pair-kw (progn (setq cnt (1+ cnt)) q) :offset 3)
                     (values 7 8)))))
    (show "defsetf-long" (list mvs1 (car p) (cdr p) mvs2 (car q) (cdr q) cnt))))

;;; 4. DEFINE-SETF-EXPANDER (&whole, &environment, multiple store vars)
(defun m11-two-cells (a b) (values (car a) (car b)))
(define-setf-expander m11-two-cells (a b &environment env)
  (declare (ignore env))
  (let ((ga (gensym "A"))
        (gb (gensym "B"))
        (s1 (gensym "S1"))
        (s2 (gensym "S2")))
    (values (list ga gb)
            (list a b)
            (list s1 s2)
            `(progn (rplaca ,ga ,s1) (rplaca ,gb ,s2) (values ,s1 ,s2))
            `(m11-two-cells ,ga ,gb))))

(let ((log nil)
      (c1 (list 1))
      (c2 (list 2)))
  (let ((mvs (multiple-value-list
              (setf (m11-two-cells (progn (setq log (cons 'a log)) c1)
                                   (progn (setq log (cons 'b log)) c2))
                    (values 100 200)))))
    (show "def-setf-exp" (list mvs (car c1) (car c2) (nreverse log)))))

;;; 5. DEFINE-MODIFY-MACRO (with &optional and &rest)
(define-modify-macro m11-addf (&optional (delta 1)) +)
(define-modify-macro m11-appendf (&rest lists) append)

(let ((cnt 0)
      (xs (list 10 '(1 2))))
  (m11-addf (car (progn (setq cnt (1+ cnt)) xs)))
  (m11-addf (car xs) 5)
  (m11-appendf (cadr xs) '(3 4) '(5))
  (show "modify-macro" (list xs cnt)))

;;; 6. INCF, DECF, PUSH, PUSHNEW, POP, GETF, REMF (single-eval of place subforms!)
(let ((cnt 0)
      (box (list 10)))
  (incf (car (progn (setq cnt (1+ cnt)) box)) 5)
  (decf (car (progn (setq cnt (1+ cnt)) box)) 3)
  (show "incf-decf" (list (car box) cnt)))

(let ((cnt 0)
      (st (list '(2 3))))
  (let ((r1 (push 1 (car (progn (setq cnt (1+ cnt)) st))))
        (r2 (pushnew 2 (car (progn (setq cnt (1+ cnt)) st))))
        (r3 (pushnew 0 (car (progn (setq cnt (1+ cnt)) st))))
        (p1 (pop (car (progn (setq cnt (1+ cnt)) st)))))
    (show "push-pop" (list r1 r2 r3 p1 (car st) cnt))))

(let ((cnt 0)
      (pl (list (list :a 1 :b 2 :c 3))))
  (show "getf-1" (list (getf (car pl) :b) (getf (car pl) :z 'none)))
  (setf (getf (car (progn (setq cnt (1+ cnt)) pl)) :b) 22)
  (setf (getf (car (progn (setq cnt (1+ cnt)) pl)) :d) 44)
  (let ((rm1 (remf (car (progn (setq cnt (1+ cnt)) pl)) :a))
        (rm2 (remf (car (progn (setq cnt (1+ cnt)) pl)) :missing)))
    (show "getf-remf" (list rm1 rm2 (getf (car pl) :a) (getf (car pl) :b) (getf (car pl) :d) cnt))))

;;; 7. PSETF, SHIFTF, ROTATEF (exact left-to-right evaluation order!)
(let ((log nil)
      (v (vector 10 20 30)))
  (let ((ret (psetf (svref v (progn (setq log (cons 'p0 log)) 0))
                    (progn (setq log (cons 'v0 log)) (+ (svref v 1) (svref v 2)))
                    (svref v (progn (setq log (cons 'p1 log)) 1))
                    (progn (setq log (cons 'v1 log)) (svref v 0)))))
    (show "psetf" (list ret (svref v 0) (svref v 1) (svref v 2) (nreverse log)))))

(let ((log nil)
      (v (vector 1 2 3)))
  (let ((old (shiftf (svref v (progn (setq log (cons 's0 log)) 0))
                     (svref v (progn (setq log (cons 's1 log)) 1))
                     (svref v (progn (setq log (cons 's2 log)) 2))
                     (progn (setq log (cons 'new log)) 99))))
    (show "shiftf" (list old (svref v 0) (svref v 1) (svref v 2) (nreverse log)))))

(let ((log nil)
      (v (vector 'a 'b 'c)))
  (let ((ret (rotatef (svref v (progn (setq log (cons 'r0 log)) 0))
                      (svref v (progn (setq log (cons 'r1 log)) 1))
                      (svref v (progn (setq log (cons 'r2 log)) 2)))))
    (show "rotatef-3" (list ret (svref v 0) (svref v 1) (svref v 2) (nreverse log)))))

(let ((a 1) (b 2) (c 3) (d 4))
  (let ((old (multiple-value-list (shiftf (values a b) (values c d) (values 10 20)))))
    (show "shiftf-mv" (list old a b c d)))
  (show "rotatef-0-1" (list (rotatef) (let ((k 0)) (rotatef (svref (vector (progn (setq k (1+ k)) 1)) 0)) k)))
  (show "psetf-0" (psetf)))

;;; 8. (setf (values ...)), (setf (the ...)), SYMBOL-MACROLET as place, GET-SETF-EXPANSION
(let ((x 0) (y 0) (p (list 1 2)))
  (let ((mvs (multiple-value-list (setf (values x (car p) y) (values 10 20 30 40)))))
    (show "setf-values" (list mvs x p y)))
  (setf (the integer (cdr p)) 99)
  (show "setf-the" p))

(let ((p (list 10 20)))
  (symbol-macrolet ((hd (car p)))
    (setf hd 50)
    (incf hd 5)
    (show "symmac-place" p)))

(multiple-value-bind (temps subforms store-vars writer reader)
    (get-setf-expansion '(car x))
  (show "gse-shape" (list (length temps) (equal subforms '(x)) (length store-vars)
                          (consp writer) (consp reader))))
