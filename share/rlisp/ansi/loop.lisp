;;;; ANSI Common Lisp Chapter 6: The LOOP Facility (M13).
;;;; Loaded after setf.lisp (and types.lisp when present).
;;;; Keep this file 100% eval-free (no EVAL, LOAD, COMPILE, MACROEXPAND, READ).

(in-package "COMMON-LISP")

(eval-when (:compile-toplevel :load-toplevel :execute)

  ;;; ---- Keyword & Symbol Helpers ----

  (defun %loop-kw-p (x name)
    (and (symbolp x) (equal (symbol-name x) name)))

  (defun %loop-kw-in-p (x names)
    (and (symbolp x)
         (let ((nm (symbol-name x))
               (cur names)
               (found nil))
           (tagbody
            lp
              (when (consp cur)
                (if (equal nm (car cur))
                    (setq found t)
                    (progn (setq cur (cdr cur)) (go lp)))))
           found)))

  (defun %loop-bindable-sym-p (x)
    (and (symbolp x)
         (not (null x))
         (not (eq x t))
         (not (keywordp x))))

  (defun %loop-simple-type-p (x)
    (%loop-kw-in-p x '("FIXNUM" "FLOAT" "T" "NIL")))

  (defun %loop-default-init (type-spec)
    (cond
      ((null type-spec) nil)
      ((symbolp type-spec)
       (let ((nm (symbol-name type-spec)))
         (cond
           ((or (equal nm "FIXNUM")
                (equal nm "BIGNUM")
                (equal nm "INTEGER")
                (equal nm "RATIONAL")
                (equal nm "REAL")
                (equal nm "NUMBER")
                (equal nm "BIT")
                (equal nm "SIGNED-BYTE")
                (equal nm "UNSIGNED-BYTE"))
            0)
           ((or (equal nm "DOUBLE-FLOAT")
                (equal nm "LONG-FLOAT"))
            0.0d0)
           ((or (equal nm "FLOAT")
                (equal nm "SHORT-FLOAT")
                (equal nm "SINGLE-FLOAT"))
            0.0)
           ((equal nm "COMPLEX")
            (complex 0 0))
           (t nil))))
      ((consp type-spec)
       (let ((hd (car type-spec)))
         (if (symbolp hd)
             (let ((nm (symbol-name hd)))
               (cond
                 ((or (equal nm "INTEGER")
                      (equal nm "RATIONAL")
                      (equal nm "REAL")
                      (equal nm "SIGNED-BYTE")
                      (equal nm "UNSIGNED-BYTE")
                      (equal nm "MOD"))
                  0)
                 ((or (equal nm "DOUBLE-FLOAT")
                      (equal nm "LONG-FLOAT"))
                  0.0d0)
                 ((or (equal nm "FLOAT")
                      (equal nm "SHORT-FLOAT")
                      (equal nm "SINGLE-FLOAT"))
                  0.0)
                 ((equal nm "COMPLEX")
                  (complex 0 0))
                 (t nil)))
             nil)))
      (t nil)))

  ;;; ---- Destructuring Pattern & Type Tree Helpers ----

  (defun %loop-collect-vars (pat type-spec)
    ;; Returns list of (var . type-spec) pairs in left-to-right order.
    ;; Validates bindability and checks for duplicate leaf variables.
    (let ((acc nil)
          (seen nil))
      (labels ((seen-p (sym)
                 (let ((cur seen) (hit nil))
                   (tagbody
                    lp
                      (when (consp cur)
                        (if (eq (car cur) sym)
                            (setq hit t)
                            (progn (setq cur (cdr cur)) (go lp)))))
                   hit))
               (walk (p ty)
                 (cond
                   ((null p) nil)
                   ((symbolp p)
                    (unless (%loop-bindable-sym-p p)
                      (error "loop: invalid variable name"))
                    (when (seen-p p)
                      (error 'program-error :format-control "loop: duplicate variable in destructuring pattern"))
                    (setq seen (cons p seen))
                    (setq acc (cons (cons p ty) acc)))
                   ((consp p)
                    (if (consp ty)
                        (progn
                          (walk (car p) (car ty))
                          (walk (cdr p) (cdr ty)))
                        (progn
                          (walk (car p) ty)
                          (walk (cdr p) ty))))
                   (t
                    (error "loop: invalid variable pattern")))))
        (walk pat type-spec))
      (nreverse acc)))

  (defun %loop-type-decls (var-type-pairs)
    (let ((decls nil))
      (dolist (vt var-type-pairs)
        (let ((v (car vt))
              (ty (cdr vt)))
          (when (and ty (not (eq ty t)))
            (setq decls (cons `(declare (type ,ty ,v)) decls)))))
      (nreverse decls)))

  (defun %loop-destructure-set (pat val-expr)
    ;; Returns a form that assigns all leaf variables in PAT from VAL-EXPR.
    (cond
      ((null pat) `(progn ,val-expr nil))
      ((symbolp pat) `(setq ,pat ,val-expr))
      (t
       (let ((binds nil)
             (sets nil))
         (labels ((walk (p expr)
                    (cond
                      ((null p) nil)
                      ((symbolp p)
                       (let ((g (gensym "LD")))
                         (setq binds (cons (list g expr) binds))
                         (setq sets (cons g (cons p sets)))))
                      ((consp p)
                       (let ((g (gensym "LC")))
                         (setq binds (cons (list g expr) binds))
                         (when (car p)
                           (walk (car p) `(car ,g)))
                         (when (cdr p)
                           (walk (cdr p) `(cdr ,g)))))
                      (t
                       (error "loop: invalid variable pattern")))))
           (walk pat val-expr))
         (if (null sets)
             `(progn ,val-expr nil)
             `(let* ,(nreverse binds)
                (setq ,@(nreverse sets))))))))

  (defun %loop-destructure-binds (pat val-expr)
    ;; Returns (list let*-bindings (list var1 val1 var2 val2 ...)) for parallel assignment.
    (cond
      ((null pat) (list nil nil))
      ((symbolp pat)
       (let ((g (gensym "LV")))
         (list (list (list g val-expr)) (list pat g))))
      (t
       (let ((binds nil)
             (pairs nil))
         (labels ((walk (p expr)
                    (cond
                      ((null p) nil)
                      ((symbolp p)
                       (let ((g (gensym "LD")))
                         (setq binds (cons (list g expr) binds))
                         (setq pairs (cons g (cons p pairs)))))
                      ((consp p)
                       (let ((g (gensym "LC")))
                         (setq binds (cons (list g expr) binds))
                         (when (car p)
                           (walk (car p) `(car ,g)))
                         (when (cdr p)
                           (walk (cdr p) `(cdr ,g)))))
                      (t
                       (error "loop: invalid variable pattern")))))
           (walk pat val-expr))
         (list (nreverse binds) (nreverse pairs))))))

  ;;; ---- Parser State & Cursor Helpers ----

  (defun %loop-parse-type-spec (cur)
    ;; Returns (cons type-spec rest-cur)
    (cond
      ((and (consp cur) (%loop-kw-p (car cur) "OF-TYPE"))
       (unless (consp (cdr cur))
         (error "loop: missing type specifier after OF-TYPE"))
       (cons (cadr cur) (cddr cur)))
      ((and (consp cur) (%loop-simple-type-p (car cur)))
       (cons (car cur) (cdr cur)))
      (t
       (cons nil cur))))

  (defun %loop-parse-compound-forms (cur who)
    (unless (and (consp cur) (consp (car cur)))
      (error who))
    (let ((forms nil)
          (p cur))
      (tagbody
       lp
         (when (and (consp p) (consp (car p)))
           (setq forms (cons (car p) forms))
           (setq p (cdr p))
           (go lp)))
      (cons (nreverse forms) p)))

  ;;; ---- FOR / AS Driver Parsers ----

  (defvar *%loop-arith-kws*
    '("FROM" "DOWNFROM" "UPFROM" "TO" "UPTO" "DOWNTO" "BELOW" "ABOVE" "BY"))

  (defun %loop-parse-arith-driver (var-spec type-spec cur)
    ;; Parses arithmetic prepositions in any order, preserving source eval order.
    (let ((start-kw nil)
          (start-expr nil)
          (end-kw nil)
          (end-expr nil)
          (by-expr nil)
          (has-by nil)
          (eval-order nil)
          (p cur))
      (tagbody
       lp
         (when (and (consp p) (%loop-kw-in-p (car p) *%loop-arith-kws*))
           (let ((kw (car p)))
             (unless (consp (cdr p))
               (error "loop: missing expression after arithmetic preposition"))
             (let ((expr (cadr p))
                   (kname (symbol-name kw)))
               (cond
                 ((or (equal kname "FROM")
                      (equal kname "UPFROM")
                      (equal kname "DOWNFROM"))
                  (when start-kw
                    (error "loop: duplicate FROM/UPFROM/DOWNFROM in FOR clause"))
                  (setq start-kw kname)
                  (setq start-expr expr)
                  (setq eval-order (cons (cons :start expr) eval-order)))
                 ((or (equal kname "TO")
                      (equal kname "UPTO")
                      (equal kname "DOWNTO")
                      (equal kname "BELOW")
                      (equal kname "ABOVE"))
                  (when end-kw
                    (error "loop: duplicate bound preposition in FOR clause"))
                  (setq end-kw kname)
                  (setq end-expr expr)
                  (setq eval-order (cons (cons :end expr) eval-order)))
                 ((equal kname "BY")
                  (when has-by
                    (error "loop: duplicate BY in FOR clause"))
                  (setq has-by t)
                  (setq by-expr expr)
                  (setq eval-order (cons (cons :by expr) eval-order))))
               (setq p (cddr p))
               (go lp)))))
      ;; Validate direction consistency
      (when (and (equal start-kw "DOWNFROM")
                 (or (equal end-kw "UPTO") (equal end-kw "BELOW")))
        (error "loop: DOWNFROM cannot be combined with UPTO or BELOW"))
      (when (and (equal start-kw "UPFROM")
                 (or (equal end-kw "DOWNTO") (equal end-kw "ABOVE")))
        (error "loop: UPFROM cannot be combined with DOWNTO or ABOVE"))
      (when (and (or (equal end-kw "DOWNTO") (equal end-kw "ABOVE"))
                 (not (or (equal start-kw "FROM") (equal start-kw "DOWNFROM"))))
        (error "loop: DOWNTO/ABOVE requires FROM or DOWNFROM"))
      (let* ((dir (if (or (equal start-kw "DOWNFROM")
                          (equal end-kw "DOWNTO")
                          (equal end-kw "ABOVE"))
                      :down
                      :up))
             (actual-var (if (null var-spec) (gensym "ARITH-IGN") var-spec))
             (vt-pairs (if (null var-spec)
                           (list (cons actual-var nil))
                           (%loop-collect-vars var-spec type-spec))))
        (unless (and (symbolp actual-var) (not (consp var-spec)))
          (error "loop: arithmetic FOR variable must be a symbol"))
        (cons (list :arith
                    actual-var
                    vt-pairs
                    dir
                    (not (null start-kw))
                    start-expr
                    end-kw
                    end-expr
                    has-by
                    by-expr
                    (nreverse eval-order))
              p))))

  (defun %loop-parse-being-driver (var-spec type-spec cur)
    ;; CUR starts after BEING.
    (let ((p cur))
      (when (and (consp p) (or (%loop-kw-p (car p) "THE") (%loop-kw-p (car p) "EACH")))
        (setq p (cdr p)))
      (unless (and (consp p) (symbolp (car p)))
        (error "loop: expected hash or package keyword after BEING"))
      (let ((what (symbol-name (car p))))
        (setq p (cdr p))
        (cond
          ;; Hash table driver
          ((or (equal what "HASH-KEY")
               (equal what "HASH-KEYS")
               (equal what "HASH-VALUE")
               (equal what "HASH-VALUES"))
           (let ((primary (if (or (equal what "HASH-KEY") (equal what "HASH-KEYS"))
                              :key
                              :value)))
             (unless (and (consp p)
                          (or (%loop-kw-p (car p) "IN") (%loop-kw-p (car p) "OF"))
                          (consp (cdr p)))
               (error "loop: expected IN or OF hash-table after HASH-KEY/HASH-VALUE"))
             (let ((ht-expr (cadr p))
                   (other-pat nil)
                   (has-other nil))
               (setq p (cddr p))
               (when (and (consp p) (%loop-kw-p (car p) "USING"))
                 (unless (consp (cdr p))
                   (error "loop: missing USING clause"))
                 (let ((u (cadr p)))
                   (unless (and (consp u) (consp (cdr u)) (null (cddr u)) (symbolp (car u)))
                     (error "loop: malformed USING clause"))
                   (let ((ukw (symbol-name (car u))))
                     (if (eq primary :key)
                         (unless (or (equal ukw "HASH-VALUE") (equal ukw "HASH-VALUES"))
                           (error "loop: USING after HASH-KEY must specify HASH-VALUE"))
                         (unless (or (equal ukw "HASH-KEY") (equal ukw "HASH-KEYS"))
                           (error "loop: USING after HASH-VALUE must specify HASH-KEY")))
                     (setq other-pat (cadr u))
                     (setq has-other t)))
                 (setq p (cddr p)))
               (let ((vt1 (%loop-collect-vars var-spec type-spec))
                     (vt2 (when has-other (%loop-collect-vars other-pat nil))))
                 (cons (list :hash primary var-spec vt1 ht-expr has-other other-pat vt2)
                       p)))))
          ;; Package symbol driver
          ((or (equal what "SYMBOL")
               (equal what "SYMBOLS")
               (equal what "PRESENT-SYMBOL")
               (equal what "PRESENT-SYMBOLS")
               (equal what "EXTERNAL-SYMBOL")
               (equal what "EXTERNAL-SYMBOLS"))
           (let ((sym-types (cond
                              ((or (equal what "SYMBOL") (equal what "SYMBOLS"))
                               '(:internal :external :inherited))
                              ((or (equal what "PRESENT-SYMBOL") (equal what "PRESENT-SYMBOLS"))
                               '(:internal :external))
                              (t
                               '(:external))))
                 (pkg-expr '*package*))
             (when (and (consp p)
                        (or (%loop-kw-p (car p) "IN") (%loop-kw-p (car p) "OF")))
               (unless (consp (cdr p))
                 (error "loop: missing package expression after IN/OF"))
               (setq pkg-expr (cadr p))
               (setq p (cddr p)))
             (let ((vt (%loop-collect-vars var-spec type-spec)))
               (cons (list :package var-spec vt sym-types pkg-expr)
                     p))))
          (t
           (error "loop: unknown keyword after BEING"))))))

  (defun %loop-parse-for-subclause (cur)
    ;; Returns (cons driver rest-cur)
    (unless (consp cur)
      (error "loop: missing variable in FOR/AS clause"))
    (let* ((var-spec (car cur))
           (ty-res (%loop-parse-type-spec (cdr cur)))
           (type-spec (car ty-res))
           (p (cdr ty-res)))
      (unless (consp p)
        (error "loop: incomplete FOR/AS clause"))
      (let ((kw (car p)))
        (cond
          ((%loop-kw-in-p kw *%loop-arith-kws*)
           (%loop-parse-arith-driver var-spec type-spec p))
          ((or (%loop-kw-p kw "IN") (%loop-kw-p kw "ON"))
           (unless (consp (cdr p))
             (error "loop: missing list expression in FOR IN/ON"))
           (let ((kind (if (%loop-kw-p kw "IN") :in :on))
                 (list-expr (cadr p))
                 (has-by nil)
                 (by-expr nil)
                 (vt (%loop-collect-vars var-spec type-spec)))
             (setq p (cddr p))
             (when (and (consp p) (%loop-kw-p (car p) "BY"))
               (unless (consp (cdr p))
                 (error "loop: missing step function after BY"))
               (setq has-by t)
               (setq by-expr (cadr p))
               (setq p (cddr p)))
             (cons (list :list kind var-spec vt list-expr has-by by-expr) p)))
          ((%loop-kw-p kw "ACROSS")
           (unless (consp (cdr p))
             (error "loop: missing vector expression after ACROSS"))
           (let ((vec-expr (cadr p))
                 (vt (%loop-collect-vars var-spec type-spec)))
             (cons (list :across var-spec vt vec-expr) (cddr p))))
          ((%loop-kw-p kw "=")
           (unless (consp (cdr p))
             (error "loop: missing expression after ="))
           (let ((init-expr (cadr p))
                 (has-then nil)
                 (then-expr nil)
                 (vt (%loop-collect-vars var-spec type-spec)))
             (setq p (cddr p))
             (when (and (consp p) (%loop-kw-p (car p) "THEN"))
               (unless (consp (cdr p))
                 (error "loop: missing expression after THEN"))
               (setq has-then t)
               (setq then-expr (cadr p))
               (setq p (cddr p)))
             (cons (list :equals var-spec vt init-expr has-then then-expr) p)))
          ((%loop-kw-p kw "BEING")
           (%loop-parse-being-driver var-spec type-spec (cdr p)))
          (t
           (error "loop: unrecognized FOR/AS subclause keyword"))))))

  (defun %loop-parse-for-clause (cur)
    ;; Parses one or more AND-separated subclauses.
    (let ((drivers nil)
          (p cur))
      (tagbody
       lp
         (let ((res (%loop-parse-for-subclause p)))
           (setq drivers (cons (car res) drivers))
           (setq p (cdr res)))
         (when (and (consp p) (%loop-kw-p (car p) "AND"))
           (setq p (cdr p))
           (go lp)))
      (cons (nreverse drivers) p)))

  ;;; ---- WITH Clause Parser ----

  (defun %loop-parse-with-clause (cur)
    ;; Parses one or more AND-separated bindings: var [type-spec] [= expr]
    (let ((bindings nil)
          (p cur))
      (tagbody
       lp
         (unless (consp p)
           (error "loop: missing variable in WITH clause"))
         (let* ((var-spec (car p))
                (ty-res (%loop-parse-type-spec (cdr p)))
                (type-spec (car ty-res))
                (q (cdr ty-res))
                (has-init nil)
                (init-expr nil))
           (when (and (consp q) (%loop-kw-p (car q) "="))
             (unless (consp (cdr q))
               (error "loop: missing expression after = in WITH"))
             (setq has-init t)
             (setq init-expr (cadr q))
             (setq q (cddr q)))
           (let ((vt (%loop-collect-vars var-spec type-spec)))
             (setq bindings (cons (list var-spec vt type-spec has-init init-expr) bindings)))
           (setq p q))
         (when (and (consp p) (%loop-kw-p (car p) "AND"))
           (setq p (cdr p))
           (go lp)))
      (cons (nreverse bindings) p)))

  ;;; ---- Accumulator Registry ----

  (defun %loop-accum-category (kind)
    (case kind
      ((:collect :append :nconc) :list)
      ((:count :sum) :arith)
      ((:maximize :minimize) :minmax)
      (otherwise :other)))

  (defun %loop-register-accum (accums-ref kind into-var type-spec)
    ;; accums-ref is a cons cell whose car is the alist of accumulators:
    ;; Each entry: (key . (list kind var tail-var seen-var type-spec))
    ;; key = NIL for anonymous default accumulator, or symbol for INTO var.
    (when into-var
      (unless (%loop-bindable-sym-p into-var)
        (error "loop: invalid INTO variable")))
    (let* ((cat (%loop-accum-category kind))
           (existing (let ((cur (car accums-ref)) (hit nil))
                       (tagbody
                        lp
                          (when (consp cur)
                            (if (eq (caar cur) into-var)
                                (setq hit (car cur))
                                (progn (setq cur (cdr cur)) (go lp)))))
                       hit)))
      (if existing
          (let* ((info (cdr existing))
                 (old-kind (car info))
                 (old-cat (%loop-accum-category old-kind)))
            (unless (or (eq old-cat cat)
                        ;; CLHS §6.1.3 allows count+sum or max+min into same var
                        (and (eq old-cat :arith) (eq cat :arith)))
              (error "loop: incompatible accumulation kinds for accumulator"))
            (when (and type-spec (not (nth 4 info)))
              (rplaca (cddddr info) type-spec))
            info)
          (let* ((var (if into-var into-var (gensym "LOOP-ACC")))
                 (tail-var (when (eq cat :list) (gensym "LOOP-TAIL")))
                 (seen-var (when (eq cat :minmax) (gensym "LOOP-SEEN")))
                 (info (list kind var tail-var seen-var type-spec)))
            (rplaca accums-ref (cons (cons into-var info) (car accums-ref)))
            info))))

  ;;; ---- Selectable & Main Clause Parsers ----

  (defun %loop-accum-kw-kind (kw)
    (cond
      ((or (%loop-kw-p kw "COLLECT") (%loop-kw-p kw "COLLECTING")) :collect)
      ((or (%loop-kw-p kw "APPEND") (%loop-kw-p kw "APPENDING")) :append)
      ((or (%loop-kw-p kw "NCONC") (%loop-kw-p kw "NCONCING")) :nconc)
      ((or (%loop-kw-p kw "COUNT") (%loop-kw-p kw "COUNTING")) :count)
      ((or (%loop-kw-p kw "SUM") (%loop-kw-p kw "SUMMING")) :sum)
      ((or (%loop-kw-p kw "MAXIMIZE") (%loop-kw-p kw "MAXIMIZING")) :maximize)
      ((or (%loop-kw-p kw "MINIMIZE") (%loop-kw-p kw "MINIMIZING")) :minimize)
      (t nil)))

  (defun %loop-parse-selectable-clause (cur accums-ref allow-it)
    ;; Returns (cons ast rest-cur)
    (unless (consp cur)
      (error "loop: unexpected end of clause"))
    (let ((kw (car cur)))
      (cond
        ;; Unconditional: DO / DOING
        ((or (%loop-kw-p kw "DO") (%loop-kw-p kw "DOING"))
         (let ((res (%loop-parse-compound-forms (cdr cur) "loop: DO/DOING requires compound form")))
           (cons (list :do (car res)) (cdr res))))
        ;; Unconditional: RETURN
        ((%loop-kw-p kw "RETURN")
         (unless (consp (cdr cur))
           (error "loop: missing expression after RETURN"))
         (let* ((expr (cadr cur))
                (uses-it (and allow-it (%loop-kw-p expr "IT"))))
           (cons (list :return expr uses-it) (cddr cur))))
        ;; Accumulation
        ((%loop-accum-kw-kind kw)
         (let ((kind (%loop-accum-kw-kind kw)))
           (unless (consp (cdr cur))
             (error "loop: missing expression after accumulation keyword"))
           (let* ((expr (cadr cur))
                  (uses-it (and allow-it (%loop-kw-p expr "IT")))
                  (p (cddr cur))
                  (into-var nil)
                  (type-spec nil))
             (when (and (consp p) (%loop-kw-p (car p) "INTO"))
               (unless (consp (cdr p))
                 (error "loop: missing variable after INTO"))
               (setq into-var (cadr p))
               (setq p (cddr p)))
             (when (or (eq kind :count) (eq kind :sum)
                       (eq kind :maximize) (eq kind :minimize))
               (let ((ty-res (%loop-parse-type-spec p)))
                 (setq type-spec (car ty-res))
                 (setq p (cdr ty-res))))
             (let ((info (%loop-register-accum accums-ref kind into-var type-spec)))
               (cons (list :accum kind expr uses-it info) p)))))
        ;; Conditional: IF / WHEN / UNLESS
        ((or (%loop-kw-p kw "IF")
             (%loop-kw-p kw "WHEN")
             (%loop-kw-p kw "UNLESS"))
         (unless (consp (cdr cur))
           (error "loop: missing test expression after IF/WHEN/UNLESS"))
         (let* ((cond-kind (cond
                             ((%loop-kw-p kw "UNLESS") :unless)
                             (t :if)))
                (can-it (not (eq cond-kind :unless)))
                (test-expr (cadr cur))
                (p (cddr cur))
                (then-list nil)
                (else-list nil))
           ;; Parse THEN selectable clause(s) joined by AND (IT only allowed in first clause per CLHS §6.1.6)
           (let ((first-then t))
             (tagbody
              then-lp
                (let ((sub (%loop-parse-selectable-clause p accums-ref (and can-it first-then))))
                  (setq first-then nil)
                  (setq then-list (cons (car sub) then-list))
                  (setq p (cdr sub)))
                (when (and (consp p) (%loop-kw-p (car p) "AND"))
                  (setq p (cdr p))
                  (go then-lp))))
           ;; Optional ELSE selectable clause(s) joined by AND
           (when (and (consp p) (%loop-kw-p (car p) "ELSE"))
             (setq p (cdr p))
             (tagbody
              else-lp
                (let ((sub (%loop-parse-selectable-clause p accums-ref nil)))
                  (setq else-list (cons (car sub) else-list))
                  (setq p (cdr sub)))
                (when (and (consp p) (%loop-kw-p (car p) "AND"))
                  (setq p (cdr p))
                  (go else-lp))))
           ;; Optional END
           (when (and (consp p) (%loop-kw-p (car p) "END"))
             (setq p (cdr p)))
           (cons (list :cond cond-kind test-expr (nreverse then-list) (nreverse else-list))
                 p)))
        (t
         (error "loop: invalid clause keyword")))))

  ;;; ---- Code Generation Helpers ----

  (defun %loop-clause-uses-it-p (clause)
    ;; Returns T if CLAUSE directly uses the enclosing conditional's IT.
    (let ((tag (car clause)))
      (case tag
        ((:return :accum) (caddr clause))
        (:cond
         ;; Nested conditional only inherits enclosing IT in its test-expr if test-expr is IT,
         ;; or in else-clauses if an inner conditional didn't bind IT (else doesn't bind IT anyway).
         ;; In CLHS §6.1.6, IT is only bound for the immediate selectable clause's form.
         (%loop-kw-p (caddr clause) "IT"))
        (otherwise nil))))

  (defun %loop-clauses-use-it-p (clauses)
    (let ((cur clauses) (hit nil))
      (tagbody
       lp
         (when (consp cur)
           (if (%loop-clause-uses-it-p (car cur))
               (setq hit t)
               (progn (setq cur (cdr cur)) (go lp)))))
      hit))

  (defun %loop-emit-accum (kind val-expr info)
    (let ((var (cadr info))
          (tail-var (caddr info))
          (seen-var (cadddr info)))
      (case kind
        (:collect
         (let ((cell (gensym "CELL")))
           `(let ((,cell (cons ,val-expr nil)))
              (if ,tail-var
                  (rplacd ,tail-var ,cell)
                  (setq ,var ,cell))
              (setq ,tail-var ,cell))))
        (:append
         (let ((lst (gensym "ALST"))
               (cp (gensym "ACP")))
           `(let ((,lst ,val-expr))
              (when ,lst
                (unless (consp ,lst)
                  (error "loop append: expected list"))
                (let ((,cp (copy-list ,lst)))
                  (if ,tail-var
                      (rplacd ,tail-var ,cp)
                      (setq ,var ,cp))
                  (setq ,tail-var (last ,cp)))))))
        (:nconc
         (let ((lst (gensym "NLST")))
           `(let ((,lst ,val-expr))
              (when ,lst
                (unless (consp ,lst)
                  (error "loop nconc: expected list"))
                (if ,tail-var
                    (rplacd ,tail-var ,lst)
                    (setq ,var ,lst))
                (setq ,tail-var (last ,lst))))))
        (:count
         `(when ,val-expr
            (setq ,var (1+ ,var))))
        (:sum
         `(setq ,var (+ ,var ,val-expr)))
        (:maximize
         (let ((v (gensym "MAXV")))
           `(let ((,v ,val-expr))
              (if ,seen-var
                  (when (> ,v ,var) (setq ,var ,v))
                  (progn (setq ,seen-var t) (setq ,var ,v))))))
        (:minimize
         (let ((v (gensym "MINV")))
           `(let ((,v ,val-expr))
              (if ,seen-var
                  (when (< ,v ,var) (setq ,var ,v))
                  (progn (setq ,seen-var t) (setq ,var ,v)))))))))

  (defun %loop-emit-main-clause (clause block-name epilogue-tag it-var)
    (let ((tag (car clause)))
      (case tag
        (:do
         `(progn ,@(cadr clause)))
        (:return
         (let ((expr (cadr clause))
               (uses-it (caddr clause)))
           `(return-from ,block-name ,(if uses-it it-var expr))))
        (:while
         `(unless ,(cadr clause) (go ,epilogue-tag)))
        (:until
         `(when ,(cadr clause) (go ,epilogue-tag)))
        (:always
         `(unless ,(cadr clause) (return-from ,block-name nil)))
        (:never
         `(when ,(cadr clause) (return-from ,block-name nil)))
        (:thereis
         (let ((tv (gensym "THEREIS")))
           `(let ((,tv ,(cadr clause)))
              (when ,tv (return-from ,block-name ,tv)))))
        (:accum
         (let* ((kind (cadr clause))
                (expr (caddr clause))
                (uses-it (cadddr clause))
                (info (car (cddddr clause))))
           (%loop-emit-accum kind (if uses-it it-var expr) info)))
        (:cond
         (let* ((ckind (cadr clause))
                (raw-test (caddr clause))
                (test-expr (if (and it-var (%loop-kw-p raw-test "IT")) it-var raw-test))
                (then-cls (cadddr clause))
                (else-cls (car (cddddr clause)))
                (needs-it (and (not (eq ckind :unless))
                               (%loop-clauses-use-it-p then-cls))))
           (if needs-it
               (let ((new-it (gensym "IT")))
                 (let ((then-forms (mapcar (lambda (c)
                                             (%loop-emit-main-clause c block-name epilogue-tag new-it))
                                           then-cls))
                       (else-forms (mapcar (lambda (c)
                                             (%loop-emit-main-clause c block-name epilogue-tag nil))
                                           else-cls)))
                   `(let ((,new-it ,test-expr))
                      (if ,new-it
                          (progn ,@then-forms)
                          ,@(when else-forms `((progn ,@else-forms)))))))
               (let ((then-forms (mapcar (lambda (c)
                                           (%loop-emit-main-clause c block-name epilogue-tag nil))
                                         then-cls))
                     (else-forms (mapcar (lambda (c)
                                           (%loop-emit-main-clause c block-name epilogue-tag nil))
                                         else-cls)))
                 (if (eq ckind :unless)
                     `(if ,test-expr
                          ,(if else-forms `(progn ,@else-forms) nil)
                          (progn ,@then-forms))
                     `(if ,test-expr
                          (progn ,@then-forms)
                          ,@(when else-forms `((progn ,@else-forms))))))))))))

  ;;; ---- Prologue & Driver Code Generation ----

  (defun %loop-driver-setup (drv)
    ;; Returns (list pre-let*-binds var-let-binds decls wrapper-fn first-info step-info)
    ;; where wrapper-fn wraps inner form with with-hash-table-iterator / with-package-iterator.
    (let ((kind (car drv)))
      (case kind
        (:arith
         (let* ((var (cadr drv))
                (vt-pairs (caddr drv))
                (dir (cadddr drv))
                (rest4 (cddddr drv))
                (has-start (car rest4))
                (start-expr (cadr rest4))
                (end-kw (caddr rest4))
                (end-expr (cadddr rest4))
                (rest8 (cddddr rest4))
                (has-by (car rest8))
                (by-expr (cadr rest8))
                (eval-order (caddr rest8))
                (start-tmp (gensym "START"))
                (limit-tmp (when end-kw (gensym "LIMIT")))
                (step-tmp (gensym "STEP"))
                (pre-binds nil)
                (decls (%loop-type-decls vt-pairs)))
           (dolist (item eval-order)
             (case (car item)
               (:start (setq pre-binds (cons (list start-tmp (cdr item)) pre-binds)))
               (:end (setq pre-binds (cons (list limit-tmp (cdr item)) pre-binds)))
               (:by
                (setq pre-binds
                      (cons (list step-tmp
                                  `(let ((s ,(cdr item)))
                                     (unless (> s 0)
                                       (error "loop: BY step must be positive"))
                                     s))
                            pre-binds)))))
           (unless has-start
             (setq pre-binds (cons (list start-tmp
                                         (or (%loop-default-init (cdar vt-pairs)) 0))
                                   pre-binds)))
           (unless has-by
             (setq pre-binds (cons (list step-tmp 1) pre-binds)))
           (setq pre-binds (nreverse pre-binds))
           (let ((limit-op
                   (when end-kw
                     (cond
                       ((eq dir :up)
                        (if (equal end-kw "BELOW") '>= '>))
                       (t
                        (if (equal end-kw "ABOVE") '<= '<)))))
                 (step-rhs (if (eq dir :up)
                               `(+ ,var ,step-tmp)
                               `(- ,var ,step-tmp))))
             (list pre-binds
                   (list (list var start-tmp))
                   decls
                   nil
                   (list :arith var limit-op limit-tmp step-rhs)
                   nil))))
        (:list
         (let* ((lkind (cadr drv))
                (pat (caddr drv))
                (vt-pairs (cadddr drv))
                (rest4 (cddddr drv))
                (list-expr (car rest4))
                (has-by (cadr rest4))
                (by-expr (caddr rest4))
                (cur-var (gensym "LCUR"))
                (by-var (when has-by (gensym "LBY")))
                (elem-g (gensym "EL"))
                (pre-binds (if has-by
                               (list (list cur-var list-expr)
                                     (list by-var by-expr))
                               (list (list cur-var list-expr))))
                (var-binds (cons (list elem-g nil)
                                 (mapcar (lambda (vt)
                                           (list (car vt) (%loop-default-init (cdr vt))))
                                         vt-pairs)))
                (decls (%loop-type-decls vt-pairs))
                (end-test (if (eq lkind :in) `(endp ,cur-var) `(atom ,cur-var)))
                (elem-expr (if (eq lkind :in) `(car ,cur-var) cur-var))
                (adv-form (if has-by
                              `(setq ,cur-var (funcall ,by-var ,cur-var))
                              `(setq ,cur-var (cdr ,cur-var)))))
           (list pre-binds
                 var-binds
                 decls
                 nil
                 (list :list pat end-test elem-expr adv-form elem-g)
                 nil)))
        (:across
         (let* ((pat (cadr drv))
                (vt-pairs (caddr drv))
                (vec-expr (cadddr drv))
                (vec-var (gensym "VEC"))
                (len-var (gensym "VLEN"))
                (idx-var (gensym "VIDX"))
                (elem-g (gensym "EL"))
                (pre-binds (list (list vec-var `(let ((v ,vec-expr))
                                                  (unless (vectorp v)
                                                    (error "loop across: expected vector"))
                                                  v))
                                 (list len-var `(length ,vec-var))
                                 (list idx-var 0)))
                (var-binds (cons (list elem-g nil)
                                 (mapcar (lambda (vt)
                                           (list (car vt) (%loop-default-init (cdr vt))))
                                         vt-pairs)))
                (decls (%loop-type-decls vt-pairs)))
           (list pre-binds
                 var-binds
                 decls
                 nil
                 (list :across pat `(>= ,idx-var ,len-var) `(elt ,vec-var ,idx-var) `(setq ,idx-var (1+ ,idx-var)) elem-g)
                 nil)))
        (:equals
         (let* ((pat (cadr drv))
                (vt-pairs (caddr drv))
                (init-expr (cadddr drv))
                (rest4 (cddddr drv))
                (has-then (car rest4))
                (then-expr (cadr rest4))
                (var-binds (mapcar (lambda (vt)
                                     (list (car vt) (%loop-default-init (cdr vt))))
                                   vt-pairs))
                (decls (%loop-type-decls vt-pairs)))
           (list nil
                 var-binds
                 decls
                 nil
                 (list :equals pat init-expr (if has-then then-expr init-expr))
                 nil)))
        (:hash
         (let* ((primary (cadr drv))
                (pat1 (caddr drv))
                (vt1 (cadddr drv))
                (rest4 (cddddr drv))
                (ht-expr (car rest4))
                (has-other (cadr rest4))
                (pat2 (caddr rest4))
                (vt2 (cadddr rest4))
                (ht-var (gensym "HT"))
                (iter-sym (gensym "HT-IT"))
                (all-vt (append vt1 vt2))
                (var-binds (mapcar (lambda (vt)
                                     (list (car vt) (%loop-default-init (cdr vt))))
                                   all-vt))
                (decls (%loop-type-decls all-vt)))
           (list (list (list ht-var ht-expr))
                 var-binds
                 decls
                 (lambda (inner)
                   `(with-hash-table-iterator (,iter-sym ,ht-var)
                      ,inner))
                 (list :hash iter-sym primary pat1 has-other pat2)
                 nil)))
        (:package
         (let* ((pat (cadr drv))
                (vt-pairs (caddr drv))
                (sym-types (cadddr drv))
                (pkg-expr (car (cddddr drv)))
                (pkg-var (gensym "PKG"))
                (iter-sym (gensym "PKG-IT"))
                (var-binds (mapcar (lambda (vt)
                                     (list (car vt) (%loop-default-init (cdr vt))))
                                   vt-pairs))
                (decls (%loop-type-decls vt-pairs)))
           (list (list (list pkg-var pkg-expr))
                 var-binds
                 decls
                 (lambda (inner)
                   `(with-package-iterator (,iter-sym ,pkg-var ,@sym-types)
                      ,inner))
                 (list :package iter-sym pat)
                 nil))))))

  (defun %loop-emit-group-step (driver-infos first-p epilogue-tag)
    ;; Emits code for one parallel FOR/AS group (first iteration or step iteration).
    ;; Follows the 5-phase parallel update protocol:
    ;;  1. Check exhaustion for iterator/cursor drivers, extract into temps, advance cursors.
    ;;  2. Compute arithmetic next values into temps (on step, not first).
    ;;  3. Compute =/then expressions into temps (seeing old vars).
    ;;  4. Assign all computed temps into loop variables.
    ;;  5. Test arithmetic limits and exit if exceeded.
    (let ((pre-vars nil)
          (pre-checks nil)
          (temp-binds nil)
          (mid-checks nil)
          (set-pairs nil)
          (post-checks nil))
      (dolist (info driver-infos)
        (case (car info)
          (:arith
           (let ((var (cadr info))
                 (limit-op (caddr info))
                 (limit-tmp (cadddr info))
                 (step-rhs (car (cddddr info))))
             (if first-p
                 (when limit-op
                   (setq post-checks (cons `(when (,limit-op ,var ,limit-tmp) (go ,epilogue-tag)) post-checks)))
                 (let ((g (gensym "NA")))
                   (setq temp-binds (cons (list g step-rhs) temp-binds))
                   (when limit-op
                     (setq mid-checks (cons `(when (,limit-op ,g ,limit-tmp) (go ,epilogue-tag)) mid-checks)))
                   (setq set-pairs (cons g (cons var set-pairs)))))))
          ((:list :across)
           (let* ((pat (cadr info))
                  (end-test (caddr info))
                  (elem-expr (cadddr info))
                  (rest4 (cddddr info))
                  (adv-form (car rest4))
                  (elem-g (cadr rest4)))
             (if (and (null (cdr driver-infos))
                      (or (null pat)
                          (symbolp pat)
                          (and (consp pat)
                               (or (null (car pat)) (symbolp (car pat)))
                               (or (null (cdr pat)) (symbolp (cdr pat)))
                               (not (and (car pat) (cdr pat) (eq (car pat) (cdr pat)))))))
                 (cond
                   ((null pat)
                    (setq pre-checks
                          (cons `(progn
                                   (when ,end-test (go ,epilogue-tag))
                                   ,adv-form)
                                pre-checks)))
                   ((symbolp pat)
                    (setq pre-checks
                          (cons `(progn
                                   (when ,end-test (go ,epilogue-tag))
                                   (setq ,pat ,elem-expr)
                                   ,adv-form)
                                pre-checks)))
                   (t
                    (let ((pcar (car pat))
                          (pcdr (cdr pat)))
                      (setq pre-checks
                            (cons `(progn
                                     (when ,end-test (go ,epilogue-tag))
                                     (setq ,elem-g ,elem-expr)
                                     ,adv-form
                                     ,@(when (or pcar pcdr)
                                         `((setq ,@(when pcar (list pcar `(car ,elem-g)))
                                                 ,@(when pcdr (list pcdr `(cdr ,elem-g)))))))
                                  pre-checks)))))
                 (let ((db (%loop-destructure-binds pat elem-g)))
                   (setq pre-checks
                         (cons `(progn
                                  (when ,end-test (go ,epilogue-tag))
                                  (setq ,elem-g ,elem-expr)
                                  ,adv-form)
                               pre-checks))
                   (dolist (b (car db))
                     (setq temp-binds (cons b temp-binds)))
                   (let ((cur (cadr db)))
                     (tagbody
                      plp
                        (when (consp cur)
                          (setq set-pairs (cons (cadr cur) (cons (car cur) set-pairs)))
                          (setq cur (cddr cur))
                          (go plp))))))))
          (:equals
           (let* ((pat (cadr info))
                  (rhs (if first-p (caddr info) (cadddr info)))
                  (db (%loop-destructure-binds pat rhs)))
             (dolist (b (car db))
               (setq temp-binds (cons b temp-binds)))
             (let ((cur (cadr db)))
               (tagbody
                plp
                  (when (consp cur)
                    (setq set-pairs (cons (cadr cur) (cons (car cur) set-pairs)))
                    (setq cur (cddr cur))
                    (go plp))))))
          (:hash
           (let* ((iter-sym (cadr info))
                  (primary (caddr info))
                  (pat1 (cadddr info))
                  (rest4 (cddddr info))
                  (has-other (car rest4))
                  (pat2 (cadr rest4))
                  (more-g (gensym "HM"))
                  (mk-g (gensym "HMK"))
                  (mv-g (gensym "HMV"))
                  (k-g (gensym "HK"))
                  (v-g (gensym "HV"))
                  (p1-expr (if (eq primary :key) k-g v-g))
                  (p2-expr (if (eq primary :key) v-g k-g))
                  (db1 (%loop-destructure-binds pat1 p1-expr))
                  (db2 (when has-other (%loop-destructure-binds pat2 p2-expr))))
             (setq pre-vars (cons (list v-g nil) (cons (list k-g nil) pre-vars)))
             (setq pre-checks
                   (cons `(multiple-value-bind (,more-g ,mk-g ,mv-g) (,iter-sym)
                            (unless ,more-g (go ,epilogue-tag))
                            (setq ,k-g ,mk-g ,v-g ,mv-g))
                         pre-checks))
             (dolist (b (car db1))
               (setq temp-binds (cons b temp-binds)))
             (let ((cur (cadr db1)))
               (tagbody
                plp1
                  (when (consp cur)
                    (setq set-pairs (cons (cadr cur) (cons (car cur) set-pairs)))
                    (setq cur (cddr cur))
                    (go plp1))))
             (when db2
               (dolist (b (car db2))
                 (setq temp-binds (cons b temp-binds)))
               (let ((cur (cadr db2)))
                 (tagbody
                  plp2
                    (when (consp cur)
                      (setq set-pairs (cons (cadr cur) (cons (car cur) set-pairs)))
                      (setq cur (cddr cur))
                      (go plp2)))))))
          (:package
           (let* ((iter-sym (cadr info))
                  (pat (caddr info))
                  (more-g (gensym "PM"))
                  (ms-g (gensym "PMS"))
                  (mst-g (gensym "PMST"))
                  (mp-g (gensym "PMP"))
                  (s-g (gensym "PS"))
                  (db (%loop-destructure-binds pat s-g)))
             (setq pre-vars (cons (list s-g nil) pre-vars))
             (setq pre-checks
                   (cons `(multiple-value-bind (,more-g ,ms-g ,mst-g ,mp-g) (,iter-sym)
                            (declare (ignore ,mst-g ,mp-g))
                            (unless ,more-g (go ,epilogue-tag))
                            (setq ,s-g ,ms-g))
                         pre-checks))
             (dolist (b (car db))
               (setq temp-binds (cons b temp-binds)))
             (let ((cur (cadr db)))
               (tagbody
                plp
                  (when (consp cur)
                    (setq set-pairs (cons (cadr cur) (cons (car cur) set-pairs)))
                    (setq cur (cddr cur))
                    (go plp))))))))
      (let* ((rev-pvars (nreverse pre-vars))
             (rev-pre (nreverse pre-checks))
             (rev-temps (nreverse temp-binds))
             (rev-mids (nreverse mid-checks))
             (rev-sets (nreverse set-pairs))
             (rev-posts (nreverse post-checks))
             (body-forms (append rev-mids
                                 (when rev-sets `((setq ,@rev-sets)))
                                 rev-posts))
             (inner (if rev-temps
                        `((let* ,rev-temps ,@body-forms))
                        body-forms))
             (outer-forms (append rev-pre inner)))
        (cond
          (rev-pvars `(let ,rev-pvars ,@outer-forms))
          ((null outer-forms) nil)
          ((null (cdr outer-forms)) (car outer-forms))
          (t `(progn ,@outer-forms))))))

  (defun %loop-compile-extended (body)
    (let ((cur body)
          (block-name nil)
          (seen-main-p nil)
          (var-clauses nil)
          (initially-forms nil)
          (finally-forms nil)
          (main-clauses nil)
          (accums-cell (list nil))
          (has-always-never nil)
          (has-thereis nil))
      ;; Check optional NAMED at start
      (when (and (consp cur) (%loop-kw-p (car cur) "NAMED"))
        (unless (and (consp (cdr cur)) (symbolp (cadr cur)))
          (error "loop: NAMED must be followed by a symbol"))
        (setq block-name (cadr cur))
        (setq cur (cddr cur)))

      ;; Parse all clauses
      (tagbody
       parse-lp
         (when (null cur) (go parse-done))
         (unless (consp cur)
           (error "loop: improper form"))
         (let ((kw (car cur)))
           (unless (symbolp kw)
             (error "loop: expected loop keyword"))
           (cond
             ((%loop-kw-p kw "NAMED")
              (error "loop: NAMED clause may only appear first"))
             ((%loop-kw-p kw "WITH")
              (when seen-main-p
                (error "loop: WITH must precede main clauses"))
              (let ((res (%loop-parse-with-clause (cdr cur))))
                (setq var-clauses (cons (cons :with (car res)) var-clauses))
                (setq cur (cdr res))))
             ((or (%loop-kw-p kw "FOR") (%loop-kw-p kw "AS"))
              (when seen-main-p
                (error "loop: FOR/AS must precede main clauses"))
              (let ((res (%loop-parse-for-clause (cdr cur))))
                (setq var-clauses (cons (cons :for (car res)) var-clauses))
                (setq cur (cdr res))))
             ((%loop-kw-p kw "REPEAT")
              (unless (consp (cdr cur))
                (error "loop: missing count after REPEAT"))
              (setq var-clauses (cons (cons :repeat (cadr cur)) var-clauses))
              (setq cur (cddr cur)))
             ((%loop-kw-p kw "INITIALLY")
              (let ((res (%loop-parse-compound-forms (cdr cur) "loop: INITIALLY requires compound form")))
                (dolist (f (car res))
                  (setq initially-forms (cons f initially-forms)))
                (setq cur (cdr res))))
             ((%loop-kw-p kw "FINALLY")
              (let ((res (%loop-parse-compound-forms (cdr cur) "loop: FINALLY requires compound form")))
                (dolist (f (car res))
                  (setq finally-forms (cons f finally-forms)))
                (setq cur (cdr res))))
             ((%loop-kw-p kw "WHILE")
              (setq seen-main-p t)
              (unless (consp (cdr cur))
                (error "loop: missing test after WHILE"))
              (setq main-clauses (cons (list :while (cadr cur)) main-clauses))
              (setq cur (cddr cur)))
             ((%loop-kw-p kw "UNTIL")
              (setq seen-main-p t)
              (unless (consp (cdr cur))
                (error "loop: missing test after UNTIL"))
              (setq main-clauses (cons (list :until (cadr cur)) main-clauses))
              (setq cur (cddr cur)))
             ((%loop-kw-p kw "ALWAYS")
              (setq seen-main-p t)
              (setq has-always-never t)
              (unless (consp (cdr cur))
                (error "loop: missing test after ALWAYS"))
              (setq main-clauses (cons (list :always (cadr cur)) main-clauses))
              (setq cur (cddr cur)))
             ((%loop-kw-p kw "NEVER")
              (setq seen-main-p t)
              (setq has-always-never t)
              (unless (consp (cdr cur))
                (error "loop: missing test after NEVER"))
              (setq main-clauses (cons (list :never (cadr cur)) main-clauses))
              (setq cur (cddr cur)))
             ((%loop-kw-p kw "THEREIS")
              (setq seen-main-p t)
              (setq has-thereis t)
              (unless (consp (cdr cur))
                (error "loop: missing expression after THEREIS"))
              (setq main-clauses (cons (list :thereis (cadr cur)) main-clauses))
              (setq cur (cddr cur)))
             (t
              (setq seen-main-p t)
              (let ((res (%loop-parse-selectable-clause cur accums-cell nil)))
                (setq main-clauses (cons (car res) main-clauses))
                (setq cur (cdr res))))))
         (go parse-lp)
       parse-done)

      (setq var-clauses (nreverse var-clauses))
      (setq initially-forms (nreverse initially-forms))
      (setq finally-forms (nreverse finally-forms))
      (setq main-clauses (nreverse main-clauses))

      ;; Check anonymous accumulator vs ALWAYS/NEVER/THEREIS
      (let* ((accums (nreverse (car accums-cell)))
             (anon-acc (let ((c accums) (hit nil))
                         (tagbody
                          lp
                            (when (consp c)
                              (if (null (caar c))
                                  (setq hit (cdar c))
                                  (progn (setq c (cdr c)) (go lp)))))
                         hit)))
        (when (and anon-acc (or has-always-never has-thereis))
          (error 'program-error :format-control "loop: ALWAYS/NEVER/THEREIS cannot be combined with anonymous accumulation"))
        (when (and has-always-never has-thereis)
          (error 'program-error :format-control "loop: ALWAYS/NEVER cannot be combined with THEREIS"))

        (let* ((body-tag (gensym "LOOP-BODY"))
               (epilogue-tag (gensym "LOOP-END"))
               (first-steps nil)
               (next-steps nil)
               (wrappers nil)
               (all-loop-vars nil))
          (labels ((record-loop-var (s)
                     (let ((c all-loop-vars))
                       (tagbody
                        chk
                          (when (consp c)
                            (if (eq (car c) s)
                                (error 'program-error :format-control "loop: duplicate loop variable")
                                (progn (setq c (cdr c)) (go chk))))))
                     (setq all-loop-vars (cons s all-loop-vars))))
          ;; Build prologue wrappers (outermost to innermost)
          ;; Each wrapper is a function taking INNER form and wrapping it in LET/LET*/destructuring/iterator.
          ;; 1. Variable clauses (WITH, FOR, REPEAT) in source order
          (dolist (vc var-clauses)
            (case (car vc)
              (:with
               (let ((w-bindings (cdr vc)))
                 ;; Check duplicate variable names across all loop variables
                 (dolist (wb w-bindings)
                   (dolist (vt (cadr wb))
                     (record-loop-var (car vt))))
                 (let ((let-binds nil)
                       (decls nil)
                       (destr-sets nil))
                   (dolist (wb w-bindings)
                     (let ((pat (car wb))
                           (vt-pairs (cadr wb))
                           (ty (caddr wb))
                           (has-init (cadddr wb))
                           (init-expr (car (cddddr wb))))
                       (setq decls (append decls (%loop-type-decls vt-pairs)))
                       (cond
                         ((and (symbolp pat) (not (null pat)))
                          (setq let-binds
                                (cons (list pat (if has-init
                                                    init-expr
                                                    (%loop-default-init ty)))
                                      let-binds)))
                         ((null pat)
                          (when has-init
                            (let ((g (gensym "WIGN")))
                              (setq let-binds (cons (list g init-expr) let-binds))
                              (setq decls (cons `(declare (ignore ,g)) decls)))))
                         (t
                          ;; Destructuring WITH
                          (dolist (vt vt-pairs)
                            (setq let-binds
                                  (cons (list (car vt) (%loop-default-init (cdr vt)))
                                        let-binds)))
                          (when has-init
                            (let ((g (gensym "WVAL")))
                              (setq let-binds (cons (list g init-expr) let-binds))
                              (setq destr-sets (cons (%loop-destructure-set pat g) destr-sets))))))))
                   (let ((rev-binds (nreverse let-binds))
                         (rev-sets (nreverse destr-sets)))
                     (setq wrappers
                           (cons (lambda (inner)
                                   `(let ,rev-binds
                                      ,@decls
                                      ,@rev-sets
                                      ,inner))
                                 wrappers))))))
              (:repeat
               (let ((cnt-var (gensym "REP"))
                     (cnt-expr (cdr vc)))
                 (setq wrappers
                       (cons (lambda (inner)
                               `(let ((,cnt-var ,cnt-expr))
                                  ,inner))
                             wrappers))
                 (let ((step-code `(if (<= ,cnt-var 0)
                                       (go ,epilogue-tag)
                                       (setq ,cnt-var (1- ,cnt-var)))))
                   (setq first-steps (cons step-code first-steps))
                   (setq next-steps (cons step-code next-steps)))))
              (:for
               (let ((drivers (cdr vc))
                     (pre-binds nil)
                     (var-binds nil)
                     (decls nil)
                     (drv-wrappers nil)
                     (drv-infos nil))
                 (dolist (drv drivers)
                   (let* ((setup (%loop-driver-setup drv))
                          (pb (car setup))
                          (vb (cadr setup))
                          (dc (caddr setup))
                          (wf (cadddr setup))
                          (di (car (cddddr setup))))
                     (dolist (b vb)
                       (record-loop-var (car b)))
                     (setq pre-binds (append pre-binds pb))
                     (setq var-binds (append var-binds vb))
                     (setq decls (append decls dc))
                     (when wf (setq drv-wrappers (cons wf drv-wrappers)))
                     (setq drv-infos (cons di drv-infos))))
                 (setq drv-infos (nreverse drv-infos))
                 (setq wrappers
                       (cons (lambda (inner)
                               (let ((w-inner inner))
                                 (dolist (wf drv-wrappers)
                                   (setq w-inner (funcall wf w-inner)))
                                 (let ((with-vars (if (or var-binds decls)
                                                      `(let ,var-binds
                                                         ,@decls
                                                         ,w-inner)
                                                      w-inner)))
                                   (if pre-binds
                                       `(let* ,pre-binds ,with-vars)
                                       with-vars))))
                             wrappers))
                 (let ((fs (%loop-emit-group-step drv-infos t epilogue-tag))
                       (ns (%loop-emit-group-step drv-infos nil epilogue-tag)))
                   (when fs (setq first-steps (cons fs first-steps)))
                   (when ns (setq next-steps (cons ns next-steps))))))))

          ;; 2. Accumulator bindings
          (when accums
            (let ((acc-binds nil)
                  (acc-decls nil))
              (dolist (entry accums)
                (let* ((acc-key (car entry))
                       (info (cdr entry))
                       (kind (car info))
                       (var (cadr info))
                       (tail-var (caddr info))
                       (seen-var (cadddr info))
                       (ty (car (cddddr info)))
                       (init-val (case (%loop-accum-category kind)
                                   (:list nil)
                                   (:arith (if ty (or (%loop-default-init ty) 0) 0))
                                   (:minmax (if ty (%loop-default-init ty) nil))
                                   (otherwise nil))))
                  (when acc-key
                    (record-loop-var acc-key))
                  (setq acc-binds (cons (list var init-val) acc-binds))
                  (when (and ty (not (eq ty t)))
                    (setq acc-decls (cons `(declare (type ,ty ,var)) acc-decls)))
                  (when tail-var
                    (setq acc-binds (cons (list tail-var nil) acc-binds)))
                  (when seen-var
                    (setq acc-binds (cons (list seen-var nil) acc-binds)))))
              (let ((rev-acc (nreverse acc-binds))
                    (rev-decls (nreverse acc-decls)))
                (setq wrappers
                      (cons (lambda (inner)
                              `(let ,rev-acc
                                 ,@rev-decls
                                 ,inner))
                            wrappers)))))

          ;; Assemble tagbody + block
          (setq first-steps (nreverse first-steps))
          (setq next-steps (nreverse next-steps))
          (let* ((default-ret (cond
                                (anon-acc (cadr anon-acc))
                                (has-always-never t)
                                (t nil)))
                 (body-forms (mapcar (lambda (c)
                                       (%loop-emit-main-clause c block-name epilogue-tag nil))
                                     main-clauses))
                 (core-tagbody
                  `(macrolet ((loop-finish () '(go ,epilogue-tag)))
                     (progn
                       (tagbody
                          ,@initially-forms
                          ,@first-steps
                        ,body-tag
                          ,@body-forms
                          ,@next-steps
                          (go ,body-tag)
                        ,epilogue-tag
                          ,@finally-forms)
                       ,default-ret)))
                 (wrapped core-tagbody))
            (dolist (wf wrappers)
              (setq wrapped (funcall wf wrapped)))
            `(block ,block-name ,wrapped)))))))

) ; end eval-when

(defmacro loop-finish ()
  (error "loop-finish: used outside loop"))

(defmacro loop (&body body)
  (let ((simple-p t)
        (cur body))
    (tagbody
     chk
       (when (consp cur)
         (if (consp (car cur))
             (progn (setq cur (cdr cur)) (go chk))
             (setq simple-p nil))))
    (if simple-p
        (let ((tag (gensym "LOOP")))
          `(block nil
             (tagbody
                ,tag
                ,@body
                (go ,tag))))
        (%loop-compile-extended body))))

(in-package "COMMON-LISP-USER")
