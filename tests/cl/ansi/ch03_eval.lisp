;;;; ANSI Common Lisp Chapter 3: Evaluation and Compilation.
;;;; Exercises all 25 special operators, lambda lists, EVAL-WHEN, macros,
;;;; compiler macros, symbol macros, declarations, and runtime MACROEXPAND.

(defun check (label expected actual)
  (write-string label)
  (write-string ": ")
  (prin1 actual)
  (terpri)
  (unless (equal actual expected)
    (error "FAIL: ~A expected ~S, got ~S" label expected actual))
  actual)

(defun check-pred (label pred actual)
  (write-string label)
  (write-string ": ")
  (prin1 actual)
  (terpri)
  (unless (funcall pred actual)
    (error "FAIL: ~A failed predicate on ~S" label actual))
  actual)

;;; 1. All 25 CLHS §3.1.2.1.2.1 special operators & SPECIAL-OPERATOR-P
(defvar *ch03-dyn* :outer)

(defun ch03-check-special-ops ()
  (let ((ops '(block catch eval-when flet function go if labels let let*
               load-time-value locally macrolet multiple-value-call
               multiple-value-prog1 progn progv quote return-from setq
               symbol-macrolet tagbody the throw unwind-protect)))
    (list (length ops)
          (every #'special-operator-p ops)
          (not (special-operator-p 'when))
          (not (special-operator-p 'car)))))

(defun ch03-run-25-special-ops ()
  (let ((trace-log nil)
        (a 1)
        (b 2))
    (declare (ignorable a b))
    (let* ((c (+ a b))
           (r-quote (quote (hello world)))
           (r-if (if (= c 3) :yes :no))
           (r-progn (progn (setq a 10) (+ a b)))
           (r-block (block blk (return-from blk (+ c 100)) 999))
           (r-tag (let ((sum 0) (i 0))
                    (tagbody
                     top
                       (when (< i 4)
                         (setq sum (+ sum i))
                         (setq i (1+ i))
                         (go top)))
                    sum))
           (r-catch (catch 'tag1
                      (unwind-protect
                           (throw 'tag1 77)
                        (push :cleaned trace-log))))
           (r-mvcall (multiple-value-call #'+ (values 1 2) (values 3 4)))
           (r-mvprog1 (multiple-value-list
                        (multiple-value-prog1 (values 11 22)
                          (push :side trace-log))))
           (r-progv (progv '(*ch03-dyn*) '(:inner)
                      (list *ch03-dyn*)))
           (r-ltv (load-time-value (+ 20 22)))
           (r-the (the fixnum (+ 5 6)))
           (r-locally (locally (declare (optimize (speed 1) (safety 3) (debug 2) (compilation-speed 0)))
                        (+ 3 4))))
      (flet ((f1 (x) (+ x 1)))
        (labels ((fact (n) (if (<= n 1) 1 (* n (fact (1- n))))))
          (macrolet ((m1 (x) `(* ,x 2)))
            (symbol-macrolet ((sm (+ 10 5)))
              (eval-when (:compile-toplevel :load-toplevel :execute)
                (push :ew trace-log))
              (list r-quote r-if r-progn r-block r-tag r-catch
                    r-mvcall r-mvprog1 r-progv r-ltv r-the r-locally
                    (funcall (function f1) 9) (fact 5) (m1 6) sm
                    (nreverse trace-log)))))))))

(check-pred "special-op-preds"
            (lambda (v)
              (and (eql (first v) 25)
                   (eq (second v) t)
                   (eq (fourth v) t)))
            (ch03-check-special-ops))
(check "special-op-exec"
       '((hello world) :yes 12 103 6 77 10 (11 22) (:inner) 42 11 7 10
         120 12 15 (:cleaned :side :ew))
       (ch03-run-25-special-ops))

;;; Many load-time values in one file: each is evaluated once, before the code
;;; that has it runs, and keeps its identity.
(defun ch03-many-ltvs ()
  (macrolet ((many ()
               (cons 'list
                     (loop for i from 1 to 40
                           collect (list 'load-time-value (list 'list i))))))
    (many)))
;; (CLISP interprets this file, and may evaluate each form again at every call of a
;; function that it has not compiled)
#+clisp (compile 'ch03-many-ltvs)
(check "many-load-time-values"
       '(40 820 t)
       (let ((a (ch03-many-ltvs)) (b (ch03-many-ltvs)))
         (list (length a) (reduce #'+ (mapcar #'car a)) (every #'eq a b))))

;;; 2. LAMBDA-LIST-KEYWORDS, LAMBDA-PARAMETERS-LIMIT, & macro/compile constants
(check "lambda-limits" '(t t)
       (list (>= lambda-parameters-limit 50)
             (every (lambda (kw) (not (null (member kw lambda-list-keywords))))
                    '(&optional &rest &key &allow-other-keys &aux))))

;;; 3. Declarations, PROCLAIM, INLINE/NOTINLINE/FTYPE/DYNAMIC-EXTENT/DECLARATION
(declaim (declaration ch03-custom-decl))
(proclaim '(special *ch03-proclaimed-dyn*))
(defvar *ch03-proclaimed-dyn* 55)

(declaim (ftype (function (integer) integer) ch03-typed-fn))
(declaim (inline ch03-typed-fn))
(defun ch03-typed-fn (n)
  (declare (optimize (compilation-speed 1) (debug 1) (safety 2) (space 1) (speed 2))
           (ignorable n))
  (* n 3))

(declaim (notinline ch03-notinline-fn))
(defun ch03-notinline-fn (x)
  (declare (dynamic-extent x))
  (car x))

(check "decls-and-proclaim" '(55 21 99)
       (list *ch03-proclaimed-dyn*
             (ch03-typed-fn 7)
             (ch03-notinline-fn (list 99 100))))

;;; 4. DEFMACRO, MACROEXPAND, MACROEXPAND-1, *MACROEXPAND-HOOK*, CONSTANTP, COMPILER-MACRO
(defmacro ch03-add1 (x) `(+ ,x 1))
(defmacro ch03-wrap (x) `(ch03-add1 ,x))

(define-symbol-macro ch03-symmac (* 6 7))

(defun ch03-cm-fn (x) (+ x 10))
(define-compiler-macro ch03-cm-fn (&whole form x)
  (declare (ignore form))
  `(+ ,x 10))

(eval-when (:execute :load-toplevel :compile-toplevel)
  (defparameter *ch03-ew-check* t))

(defmacro ch03-ct-macroexpand ()
  (let* ((hook-calls 0)
         (hooked
          (let ((*macroexpand-hook* (lambda (fn form env)
                                      (setq hook-calls (1+ hook-calls))
                                      (funcall fn form env))))
            (multiple-value-list (macroexpand-1 '(ch03-wrap 4)))))
         (e-full (multiple-value-list (macroexpand '(ch03-wrap 4))))
         (e-symmac (multiple-value-list (macroexpand 'ch03-symmac))))
    `'(,hooked ,e-full ,e-symmac ,(not (null (macro-function 'ch03-add1))) ,(>= hook-calls 1))))

(destructuring-bind (hooked e-full e-symmac has-mf hook-ran) (ch03-ct-macroexpand)
  (check-pred "macroexpand"
              (lambda (v)
                (and (equal (subseq v 0 6)
                            '(((ch03-add1 4) t) ((+ 4 1) t) ((* 6 7) t) t t t))
                     (equal (subseq v 8) '(15 t t t t 42))))
              (list hooked e-full e-symmac
                    (or (functionp *macroexpand-hook*) (symbolp *macroexpand-hook*))
                    hook-ran
                    (not (null (constantp 42)))
                    (not (null (constantp 'pi)))
                    (null (constantp '(+ 1 2)))
                    (ch03-cm-fn 5)
                    *ch03-ew-check*
                    (or (null (compiler-macro-function 'ch03-cm-fn))
                        (functionp (compiler-macro-function 'ch03-cm-fn)))
                    (progn
                      (setf (documentation 'ch03-cm-fn 'compiler-macro) "cm doc")
                      (string= (documentation 'ch03-cm-fn 'compiler-macro) "cm doc"))
                    has-mf
                    (let ((c (compile nil (lambda (y) (+ y 1)))))
                      (funcall c 41)))))

;;; Deep cycle-entry EQ across READ-FROM-STRING -> EVAL `(QUOTE ,deep)
(let* ((deep-src (with-output-to-string (s)
                   (write-char #\( s)
                   (dotimes (i 75)
                     (prin1 i s)
                     (write-char #\Space s))
                   (write-string ". #1=(A B C . #1#))" s)))
       (deep (read-from-string deep-src))
       (evaled (eval (list 'quote deep))))
  (check "deep-cycle-entry-eq-eval"
         '(t a b c a)
         (list (eq (nthcdr 75 evaled) (nthcdr 78 evaled))
               (nth 75 evaled)
               (nth 76 evaled)
               (nth 77 evaled)
               (nth 78 evaled))))

;;; Deep cycle-entry EQ across valToInterpStep (compiled value -> interpreted closure)
(let* ((deep-src (with-output-to-string (s)
                   (write-char #\( s)
                   (dotimes (i 75)
                     (prin1 i s)
                     (write-char #\Space s))
                   (write-string ". #1=(A B C . #1#))" s)))
       (deep (read-from-string deep-src))
       (fn (eval '(lambda (x)
                    (list (eq (nthcdr 75 x) (nthcdr 78 x))
                          (nth 75 x) (nth 76 x) (nth 77 x) (nth 78 x))))))
  (check "deep-cycle-entry-eq-val-to-interp"
         '(t a b c a)
         (funcall fn deep)))

;;; Car-linked cycle past 512 conses in both valToDatum (eval) and valToInterpStep
(let* ((car-cyc (cons nil nil))
       (tail (progn (rplaca car-cyc car-cyc) (list car-cyc)))
       (long-with-car-cyc (nconc (make-list 580 :initial-element 1) tail))
       (evaled (eval (list 'quote long-with-car-cyc)))
       (last-cell1 (nth 580 evaled))
       (fn (eval '(lambda (lst)
                    (let ((c (nth 580 lst)))
                      (and (consp c) (eq (car c) c))))))
       (res2 (funcall fn long-with-car-cyc)))
  (check "car-cycle-past-512-visited"
         '(t t)
         (list (and (consp last-cell1) (eq (car last-cell1) last-cell1))
               res2)))

(write-line "ALL_CH03_PASS")
