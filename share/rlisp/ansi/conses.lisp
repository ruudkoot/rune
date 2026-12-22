;;;; ANSI Common Lisp Chapter 14: Conses, Lists, Trees, Alists, Plists & Sets (M14).
;;;; Loaded after strings.lisp.

(in-package "COMMON-LISP")

;;; ---- Internal Predicate & Key Helpers ----

(defun %coerce-cl-fn (f)
  (if (symbolp f) (fdefinition f) f))

(defun %satisfies-test (item elem key-fn test-fn test-not-fn)
  (let ((k-elem (if key-fn (funcall key-fn elem) elem)))
    (if test-not-fn
        (not (funcall test-not-fn item k-elem))
        (funcall test-fn item k-elem))))

(defun %resolve-test-args (who test test-p test-not test-not-p key)
  (when (and test-p test-not-p)
    (error (concatenate-strings who ": cannot supply both :test and :test-not")))
  (let ((kf (when key (%coerce-cl-fn key)))
        (tf (if test-p
                (if test (%coerce-cl-fn test) #'eql)
                (if test-not-p nil #'eql)))
        (tnf (when test-not-p
               (if test-not (%coerce-cl-fn test-not) #'eql))))
    (values kf tf tnf)))

;;; ---- Basic Cons & List Operations ----

(defun endp (list) (endp list))

(defun make-list (size &key initial-element)
  (unless (and (integerp size) (>= size 0))
    (error 'type-error :datum size :expected-type '(integer 0 *)))
  (let ((acc nil)
        (i 0))
    (tagbody
     lp
       (when (< i size)
         (setq acc (cons initial-element acc))
         (setq i (1+ i))
         (go lp)))
    acc))

(defun list-length (list)
  (let ((slow list)
        (fast list)
        (len 0))
    (tagbody
     lp
       (cond
         ((null fast) (return-from list-length len))
         ((not (consp fast)) (error 'type-error :datum fast :expected-type 'list))
         ((null (cdr fast)) (return-from list-length (1+ len)))
         ((not (consp (cdr fast))) (error 'type-error :datum (cdr fast) :expected-type 'list))
         ((and (> len 0) (eq slow fast)) (return-from list-length nil))
         (t
          (setq slow (cdr slow))
          (setq fast (cddr fast))
          (setq len (+ len 2))
          (go lp))))))

(defun revappend (list tail)
  (let ((acc tail)
        (cur list))
    (tagbody
     lp
       (when (consp cur)
         (setq acc (cons (car cur) acc))
         (setq cur (cdr cur))
         (go lp)))
    (when cur
      (error 'type-error :datum cur :expected-type 'list))
    acc))

(defun nreconc (list tail)
  (let ((acc tail)
        (cur list))
    (tagbody
     lp
       (when (consp cur)
         (let ((nxt (cdr cur)))
           (rplacd cur acc)
           (setq acc cur)
           (setq cur nxt)
           (go lp))))
    (when cur
      (error 'type-error :datum cur :expected-type 'list))
    acc))

(defun nconc (&rest lists)
  (if (null lists)
      nil
      (let ((head nil)
            (tail nil)
            (cur lists))
        (tagbody
         lp
           (when (consp cur)
             (let ((l (car cur))
                   (rest (cdr cur)))
               (if (null rest)
                   (if tail
                       (rplacd tail l)
                       (setq head l))
                   (when (consp l)
                     (if tail
                         (rplacd tail l)
                         (setq head l))
                     (let ((p l))
                       (tagbody
                        endp
                          (when (consp (cdr p))
                            (setq p (cdr p))
                            (go endp)))
                       (setq tail p)))))
             (setq cur (cdr cur))
             (go lp)))
        head)))

(defun butlast (list &optional (n 1))
  (unless (listp list)
    (error 'type-error :datum list :expected-type 'list))
  (unless (and (integerp n) (>= n 0))
    (error 'type-error :datum n :expected-type '(integer 0 *)))
  (let ((len 0)
        (cur list))
    (tagbody
     cnt
       (when (consp cur)
         (setq len (1+ len))
         (setq cur (cdr cur))
         (go cnt)))
    (let ((keep (- len n))
          (acc nil)
          (p list)
          (i 0))
      (if (<= keep 0)
          nil
          (progn
            (tagbody
             cp
               (when (< i keep)
                 (setq acc (cons (car p) acc))
                 (setq p (cdr p))
                 (setq i (1+ i))
                 (go cp)))
            (nreverse acc))))))

(defun nbutlast (list &optional (n 1))
  (unless (listp list)
    (error 'type-error :datum list :expected-type 'list))
  (unless (and (integerp n) (>= n 0))
    (error 'type-error :datum n :expected-type '(integer 0 *)))
  (let ((len 0)
        (cur list))
    (tagbody
     cnt
       (when (consp cur)
         (setq len (1+ len))
         (setq cur (cdr cur))
         (go cnt)))
    (let ((keep (- len n)))
      (cond
        ((<= keep 0) nil)
        ((= n 0) list)
        (t
         (let ((p list)
               (i 1))
           (tagbody
            walk
              (when (< i keep)
                (setq p (cdr p))
                (setq i (1+ i))
                (go walk)))
           (rplacd p nil)
           list))))))

(defun %check-proper-list (lst)
  (let ((cur lst))
    (tagbody
     lp
       (when (consp cur)
         (setq cur (cdr cur))
         (go lp)))
    (when cur
      (error 'type-error :datum cur :expected-type 'list))
    lst))

(defun ldiff (list object)
  (unless (listp list)
    (error 'type-error :datum list :expected-type 'list))
  (let ((cur list)
        (acc nil))
    (tagbody
     lp
       (cond
         ((eql cur object) (go done))
         ((consp cur)
          (setq acc (cons (car cur) acc))
          (setq cur (cdr cur))
          (go lp))
         (t
          (return-from ldiff (nreconc acc cur))))
     done)
    (nreverse acc)))

(defun tailp (object list)
  (let ((cur list))
    (tagbody
     lp
       (cond
         ((eql cur object) (return-from tailp t))
         ((consp cur)
          (setq cur (cdr cur))
          (go lp))
         (t
          (return-from tailp nil))))))

;;; ---- Trees & Copying ----

(defun copy-tree (tree)
  (if (consp tree)
      (cons (copy-tree (car tree)) (copy-tree (cdr tree)))
      tree))

(defun tree-equal (tree-1 tree-2 &key (test #'eql test-p) (test-not nil test-not-p))
  (multiple-value-bind (_kf tf tnf)
      (%resolve-test-args "tree-equal" test test-p test-not test-not-p nil)
    (declare (ignore _kf))
    (labels ((eq-trees (a b)
               (cond
                 ((and (consp a) (consp b))
                  (and (eq-trees (car a) (car b))
                       (eq-trees (cdr a) (cdr b))))
                 ((or (consp a) (consp b))
                  nil)
                 (tnf
                  (not (funcall tnf a b)))
                 (t
                  (funcall tf a b)))))
      (if (eq-trees tree-1 tree-2) t nil))))

(defun subst (new old tree &key key (test #'eql test-p) (test-not nil test-not-p))
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "subst" test test-p test-not test-not-p key)
    (labels ((walk (node)
               (let ((knode (if kf (funcall kf node) node)))
                 (cond
                   ((if tnf (not (funcall tnf old knode)) (funcall tf old knode))
                    new)
                   ((consp node)
                    (let ((a (walk (car node)))
                          (d (walk (cdr node))))
                      (if (and (eql a (car node)) (eql d (cdr node)))
                          node
                          (cons a d))))
                   (t node)))))
      (walk tree))))

(defun subst-if (new predicate tree &key key)
  (let ((pf (%coerce-cl-fn predicate))
        (kf (when key (%coerce-cl-fn key))))
    (labels ((walk (node)
               (let ((knode (if kf (funcall kf node) node)))
                 (cond
                   ((funcall pf knode) new)
                   ((consp node)
                    (let ((a (walk (car node)))
                          (d (walk (cdr node))))
                      (if (and (eql a (car node)) (eql d (cdr node)))
                          node
                          (cons a d))))
                   (t node)))))
      (walk tree))))

(defun subst-if-not (new predicate tree &key key)
  (let ((pf (%coerce-cl-fn predicate))
        (kf (when key (%coerce-cl-fn key))))
    (labels ((walk (node)
               (let ((knode (if kf (funcall kf node) node)))
                 (cond
                   ((not (funcall pf knode)) new)
                   ((consp node)
                    (let ((a (walk (car node)))
                          (d (walk (cdr node))))
                      (if (and (eql a (car node)) (eql d (cdr node)))
                          node
                          (cons a d))))
                   (t node)))))
      (walk tree))))

(defun nsubst (new old tree &key key (test #'eql test-p) (test-not nil test-not-p))
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "nsubst" test test-p test-not test-not-p key)
    (labels ((walk (node)
               (let ((knode (if kf (funcall kf node) node)))
                 (cond
                   ((if tnf (not (funcall tnf old knode)) (funcall tf old knode))
                    new)
                   ((consp node)
                    (rplaca node (walk (car node)))
                    (rplacd node (walk (cdr node)))
                    node)
                   (t node)))))
      (walk tree))))

(defun nsubst-if (new predicate tree &key key)
  (let ((pf (%coerce-cl-fn predicate))
        (kf (when key (%coerce-cl-fn key))))
    (labels ((walk (node)
               (let ((knode (if kf (funcall kf node) node)))
                 (cond
                   ((funcall pf knode) new)
                   ((consp node)
                    (rplaca node (walk (car node)))
                    (rplacd node (walk (cdr node)))
                    node)
                   (t node)))))
      (walk tree))))

(defun nsubst-if-not (new predicate tree &key key)
  (let ((pf (%coerce-cl-fn predicate))
        (kf (when key (%coerce-cl-fn key))))
    (labels ((walk (node)
               (let ((knode (if kf (funcall kf node) node)))
                 (cond
                   ((not (funcall pf knode)) new)
                   ((consp node)
                    (rplaca node (walk (car node)))
                    (rplacd node (walk (cdr node)))
                    node)
                   (t node)))))
      (walk tree))))

(defun %sublis-lookup (alist knode tf tnf)
  (let ((cur alist)
        (hit nil))
    (tagbody
     lp
       (when (consp cur)
         (let ((entry (car cur)))
           (when entry
             (when (if tnf
                       (not (funcall tnf knode (car entry)))
                       (funcall tf knode (car entry)))
               (setq hit entry)
               (go done))))
         (setq cur (cdr cur))
         (go lp))
     done)
    hit))

(defun sublis (alist tree &key key (test #'eql test-p) (test-not nil test-not-p))
  (%check-proper-list alist)
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "sublis" test test-p test-not test-not-p key)
    (labels ((walk (node)
               (let* ((knode (if kf (funcall kf node) node))
                      (hit (%sublis-lookup alist knode tf tnf)))
                 (cond
                   (hit (cdr hit))
                   ((consp node)
                    (let ((a (walk (car node)))
                          (d (walk (cdr node))))
                      (if (and (eql a (car node)) (eql d (cdr node)))
                          node
                          (cons a d))))
                   (t node)))))
      (walk tree))))

(defun nsublis (alist tree &key key (test #'eql test-p) (test-not nil test-not-p))
  (%check-proper-list alist)
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "nsublis" test test-p test-not test-not-p key)
    (labels ((walk (node)
               (let* ((knode (if kf (funcall kf node) node))
                      (hit (%sublis-lookup alist knode tf tnf)))
                 (cond
                   (hit (cdr hit))
                   ((consp node)
                    (rplaca node (walk (car node)))
                    (rplacd node (walk (cdr node)))
                    node)
                   (t node)))))
      (walk tree))))

;;; ---- Association Lists (ACONS, PAIRLIS, COPY-ALIST, ASSOC*, RASSOC*) ----

(defun acons (key datum alist)
  (cons (cons key datum) alist))

(defun pairlis (keys data &optional alist)
  (labels ((lp (ks ds)
             (cond
               ((and (null ks) (null ds)) alist)
               ((or (null ks) (null ds))
                (error "pairlis: keys and data lists have different lengths"))
               (t (cons (cons (car ks) (car ds)) (lp (cdr ks) (cdr ds)))))))
    (lp keys data)))

(defun copy-alist (alist)
  (%check-proper-list alist)
  (let ((cur alist)
        (acc nil))
    (tagbody
     lp
       (when (consp cur)
         (let ((entry (car cur)))
           (setq acc (cons (if (consp entry) (cons (car entry) (cdr entry)) entry) acc)))
         (setq cur (cdr cur))
         (go lp)))
    (nreverse acc)))

(defun assoc (item alist &key key (test #'eql test-p) (test-not nil test-not-p))
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "assoc" test test-p test-not test-not-p key)
    (unless (listp alist)
      (error 'type-error :datum alist :expected-type 'list))
    (let ((cur alist)
          (found nil))
      (tagbody
       lp
         (when (consp cur)
           (let ((entry (car cur)))
             (when entry
               (unless (consp entry)
                 (error 'type-error :datum entry :expected-type 'list))
               (when (%satisfies-test item (car entry) kf tf tnf)
                 (setq found entry)
                 (go done))))
           (setq cur (cdr cur))
           (go lp))
         (when cur
           (error 'type-error :datum cur :expected-type 'list))
       done)
      found)))

(defun assoc-if (predicate alist &key key)
  (let ((pf (%coerce-cl-fn predicate))
        (kf (when key (%coerce-cl-fn key)))
        (cur alist)
        (found nil))
    (unless (listp alist)
      (error 'type-error :datum alist :expected-type 'list))
    (tagbody
     lp
       (when (consp cur)
         (let ((entry (car cur)))
           (when entry
             (unless (consp entry)
               (error 'type-error :datum entry :expected-type 'list))
             (when (funcall pf (if kf (funcall kf (car entry)) (car entry)))
               (setq found entry)
               (go done))))
         (setq cur (cdr cur))
         (go lp))
       (when cur
         (error 'type-error :datum cur :expected-type 'list))
     done)
    found))

(defun assoc-if-not (predicate alist &key key)
  (let ((pf (%coerce-cl-fn predicate))
        (kf (when key (%coerce-cl-fn key)))
        (cur alist)
        (found nil))
    (unless (listp alist)
      (error 'type-error :datum alist :expected-type 'list))
    (tagbody
     lp
       (when (consp cur)
         (let ((entry (car cur)))
           (when entry
             (unless (consp entry)
               (error 'type-error :datum entry :expected-type 'list))
             (unless (funcall pf (if kf (funcall kf (car entry)) (car entry)))
               (setq found entry)
               (go done))))
         (setq cur (cdr cur))
         (go lp))
       (when cur
         (error 'type-error :datum cur :expected-type 'list))
     done)
    found))

(defun rassoc (item alist &key key (test #'eql test-p) (test-not nil test-not-p))
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "rassoc" test test-p test-not test-not-p key)
    (unless (listp alist)
      (error 'type-error :datum alist :expected-type 'list))
    (let ((cur alist)
          (found nil))
      (tagbody
       lp
         (when (consp cur)
           (let ((entry (car cur)))
             (when entry
               (unless (consp entry)
                 (error 'type-error :datum entry :expected-type 'list))
               (when (%satisfies-test item (cdr entry) kf tf tnf)
                 (setq found entry)
                 (go done))))
           (setq cur (cdr cur))
           (go lp))
         (when cur
           (error 'type-error :datum cur :expected-type 'list))
       done)
      found)))

(defun rassoc-if (predicate alist &key key)
  (let ((pf (%coerce-cl-fn predicate))
        (kf (when key (%coerce-cl-fn key)))
        (cur alist)
        (found nil))
    (unless (listp alist)
      (error 'type-error :datum alist :expected-type 'list))
    (tagbody
     lp
       (when (consp cur)
         (let ((entry (car cur)))
           (when entry
             (unless (consp entry)
               (error 'type-error :datum entry :expected-type 'list))
             (when (funcall pf (if kf (funcall kf (cdr entry)) (cdr entry)))
               (setq found entry)
               (go done))))
         (setq cur (cdr cur))
         (go lp))
       (when cur
         (error 'type-error :datum cur :expected-type 'list))
     done)
    found))

(defun rassoc-if-not (predicate alist &key key)
  (let ((pf (%coerce-cl-fn predicate))
        (kf (when key (%coerce-cl-fn key)))
        (cur alist)
        (found nil))
    (unless (listp alist)
      (error 'type-error :datum alist :expected-type 'list))
    (tagbody
     lp
       (when (consp cur)
         (let ((entry (car cur)))
           (when entry
             (unless (consp entry)
               (error 'type-error :datum entry :expected-type 'list))
             (unless (funcall pf (if kf (funcall kf (cdr entry)) (cdr entry)))
               (setq found entry)
               (go done))))
         (setq cur (cdr cur))
         (go lp))
       (when cur
         (error 'type-error :datum cur :expected-type 'list))
     done)
    found))

;;; ---- Membership & Sets ----

(defun member (item list &key key (test #'eql test-p) (test-not nil test-not-p))
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "member" test test-p test-not test-not-p key)
    (%check-proper-list list)
    (let ((cur list)
          (found nil))
      (tagbody
       lp
         (when (consp cur)
           (if (%satisfies-test item (car cur) kf tf tnf)
               (setq found cur)
               (progn (setq cur (cdr cur)) (go lp)))))
      found)))

(defun member-if (predicate list &key key)
  (%check-proper-list list)
  (let ((pf (%coerce-cl-fn predicate))
        (kf (when key (%coerce-cl-fn key)))
        (cur list)
        (found nil))
    (tagbody
     lp
       (when (consp cur)
         (if (funcall pf (if kf (funcall kf (car cur)) (car cur)))
             (setq found cur)
             (progn (setq cur (cdr cur)) (go lp)))))
    found))

(defun member-if-not (predicate list &key key)
  (%check-proper-list list)
  (let ((pf (%coerce-cl-fn predicate))
        (kf (when key (%coerce-cl-fn key)))
        (cur list)
        (found nil))
    (tagbody
     lp
       (when (consp cur)
         (if (not (funcall pf (if kf (funcall kf (car cur)) (car cur))))
             (setq found cur)
             (progn (setq cur (cdr cur)) (go lp)))))
    found))

(defun adjoin (item list &key key (test #'eql test-p) (test-not nil test-not-p))
  (%check-proper-list list)
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "adjoin" test test-p test-not test-not-p key)
    (let ((item-k (if kf (funcall kf item) item))
          (cur list)
          (found nil))
      (tagbody
       lp
         (when (consp cur)
           (if (%satisfies-test item-k (car cur) kf tf tnf)
               (setq found t)
               (progn (setq cur (cdr cur)) (go lp)))))
      (if found list (cons item list)))))

(defun %in-set-p (item-k list kf tf tnf)
  (let ((cur list)
        (found nil))
    (tagbody
     lp
       (when (consp cur)
         (if (%satisfies-test item-k (car cur) kf tf tnf)
             (setq found t)
             (progn (setq cur (cdr cur)) (go lp)))))
    found))

(defun %in-set-rev-p (list item2-k kf tf tnf)
  ;; Checks whether any element x of list satisfies (test (kf x) item2-k)
  (let ((cur list)
        (found nil))
    (tagbody
     lp
       (when (consp cur)
         (let ((ek (if kf (funcall kf (car cur)) (car cur))))
           (if (if tnf (not (funcall tnf ek item2-k)) (funcall tf ek item2-k))
               (setq found t)
               (progn (setq cur (cdr cur)) (go lp))))))
    found))

(defun union (list-1 list-2 &key key (test #'eql test-p) (test-not nil test-not-p))
  (%check-proper-list list-1)
  (%check-proper-list list-2)
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "union" test test-p test-not test-not-p key)
    (let ((res list-2)
          (cur list-1))
      (tagbody
       lp
         (when (consp cur)
           (let* ((el (car cur))
                  (ek (if kf (funcall kf el) el)))
             (unless (%in-set-p ek list-2 kf tf tnf)
               (setq res (cons el res))))
           (setq cur (cdr cur))
           (go lp)))
      res)))

(defun nunion (list-1 list-2 &key key (test #'eql test-p) (test-not nil test-not-p))
  (%check-proper-list list-1)
  (%check-proper-list list-2)
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "nunion" test test-p test-not test-not-p key)
    (let ((res list-2)
          (cur list-1))
      (tagbody
       lp
         (when (consp cur)
           (let* ((nxt (cdr cur))
                  (el (car cur))
                  (ek (if kf (funcall kf el) el)))
             (unless (%in-set-p ek list-2 kf tf tnf)
               (rplacd cur res)
               (setq res cur))
             (setq cur nxt)
             (go lp))))
      res)))

(defun intersection (list-1 list-2 &key key (test #'eql test-p) (test-not nil test-not-p))
  (%check-proper-list list-1)
  (%check-proper-list list-2)
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "intersection" test test-p test-not test-not-p key)
    (let ((acc nil)
          (cur list-1))
      (tagbody
       lp
         (when (consp cur)
           (let* ((el (car cur))
                  (ek (if kf (funcall kf el) el)))
             (when (%in-set-p ek list-2 kf tf tnf)
               (setq acc (cons el acc))))
           (setq cur (cdr cur))
           (go lp)))
      (nreverse acc))))

(defun nintersection (list-1 list-2 &key key (test #'eql test-p) (test-not nil test-not-p))
  (%check-proper-list list-1)
  (%check-proper-list list-2)
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "nintersection" test test-p test-not test-not-p key)
    (let ((head nil)
          (tail nil)
          (cur list-1))
      (tagbody
       lp
         (when (consp cur)
           (let* ((nxt (cdr cur))
                  (el (car cur))
                  (ek (if kf (funcall kf el) el)))
             (when (%in-set-p ek list-2 kf tf tnf)
               (rplacd cur nil)
               (if tail
                   (progn (rplacd tail cur) (setq tail cur))
                   (progn (setq head cur) (setq tail cur))))
             (setq cur nxt)
             (go lp))))
      head)))

(defun set-difference (list-1 list-2 &key key (test #'eql test-p) (test-not nil test-not-p))
  (%check-proper-list list-1)
  (%check-proper-list list-2)
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "set-difference" test test-p test-not test-not-p key)
    (let ((acc nil)
          (cur list-1))
      (tagbody
       lp
         (when (consp cur)
           (let* ((el (car cur))
                  (ek (if kf (funcall kf el) el)))
             (unless (%in-set-p ek list-2 kf tf tnf)
               (setq acc (cons el acc))))
           (setq cur (cdr cur))
           (go lp)))
      (nreverse acc))))

(defun nset-difference (list-1 list-2 &key key (test #'eql test-p) (test-not nil test-not-p))
  (%check-proper-list list-1)
  (%check-proper-list list-2)
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "nset-difference" test test-p test-not test-not-p key)
    (let ((head nil)
          (tail nil)
          (cur list-1))
      (tagbody
       lp
         (when (consp cur)
           (let* ((nxt (cdr cur))
                  (el (car cur))
                  (ek (if kf (funcall kf el) el)))
             (unless (%in-set-p ek list-2 kf tf tnf)
               (rplacd cur nil)
               (if tail
                   (progn (rplacd tail cur) (setq tail cur))
                   (progn (setq head cur) (setq tail cur))))
             (setq cur nxt)
             (go lp))))
      head)))

(defun set-exclusive-or (list-1 list-2 &key key (test #'eql test-p) (test-not nil test-not-p))
  (%check-proper-list list-1)
  (%check-proper-list list-2)
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "set-exclusive-or" test test-p test-not test-not-p key)
    (let ((acc nil))
      (dolist (el list-1)
        (let ((ek (if kf (funcall kf el) el)))
          (unless (%in-set-p ek list-2 kf tf tnf)
            (setq acc (cons el acc)))))
      (dolist (el list-2)
        (let ((ek (if kf (funcall kf el) el)))
          (unless (%in-set-rev-p list-1 ek kf tf tnf)
            (setq acc (cons el acc)))))
      (nreverse acc))))

(defun nset-exclusive-or (list-1 list-2 &key key (test #'eql test-p) (test-not nil test-not-p))
  (%check-proper-list list-1)
  (%check-proper-list list-2)
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "nset-exclusive-or" test test-p test-not test-not-p key)
    (let ((acc1 nil)
          (head2 nil)
          (tail2 nil))
      (dolist (el list-1)
        (let ((ek (if kf (funcall kf el) el)))
          (unless (%in-set-p ek list-2 kf tf tnf)
            (setq acc1 (cons el acc1)))))
      (let ((cur list-2))
        (tagbody
         lp2
           (when (consp cur)
             (let* ((nxt (cdr cur))
                    (el (car cur))
                    (ek (if kf (funcall kf el) el)))
               (unless (%in-set-rev-p list-1 ek kf tf tnf)
                 (rplacd cur nil)
                 (if tail2
                     (progn (rplacd tail2 cur) (setq tail2 cur))
                     (progn (setq head2 cur) (setq tail2 cur))))
               (setq cur nxt)
               (go lp2)))))
      (nreconc acc1 head2))))

(defun subsetp (list-1 list-2 &key key (test #'eql test-p) (test-not nil test-not-p))
  (%check-proper-list list-1)
  (%check-proper-list list-2)
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "subsetp" test test-p test-not test-not-p key)
    (let ((cur list-1)
          (ok t))
      (tagbody
       lp
         (when (and ok (consp cur))
           (let* ((el (car cur))
                  (ek (if kf (funcall kf el) el)))
             (unless (%in-set-p ek list-2 kf tf tnf)
               (setq ok nil)))
           (setq cur (cdr cur))
           (go lp)))
      ok)))

;;; ---- Property Lists (GET-PROPERTIES) ----

(defun get-properties (plist indicator-list)
  (unless (listp plist)
    (error 'type-error :datum plist :expected-type 'list))
  (let ((ic indicator-list))
    (tagbody
     ilp
       (when (consp ic)
         (setq ic (cdr ic))
         (go ilp)))
    (when ic
      (error 'type-error :datum ic :expected-type 'list)))
  (let ((cur plist))
    (tagbody
     lp
       (when (consp cur)
         (unless (consp (cdr cur))
           (error 'type-error :datum (cdr cur) :expected-type 'cons))
         (let ((ind (car cur))
               (val (cadr cur)))
           (when (member ind indicator-list :test #'eq)
             (return-from get-properties (values ind val cur))))
         (setq cur (cddr cur))
         (go lp)))
    (when cur
      (error 'type-error :datum cur :expected-type 'list))
    (values nil nil nil)))

;;; ---- Mapping Functions (MAPCAR, MAPLIST, MAPC, MAPL, MAPCAN, MAPCON) ----

(defun %any-null-list (ls)
  (let ((cur ls)
        (hit nil))
    (tagbody
     lp
       (when (consp cur)
         (if (null (car cur))
             (setq hit t)
             (progn (setq cur (cdr cur)) (go lp)))))
    hit))

(defun %map-cars (ls)
  (let ((acc nil) (cur ls))
    (tagbody lp (when (consp cur) (setq acc (cons (caar cur) acc)) (setq cur (cdr cur)) (go lp)))
    (nreverse acc)))

(defun %map-cdrs (ls)
  (let ((acc nil) (cur ls))
    (tagbody lp (when (consp cur) (setq acc (cons (cdar cur) acc)) (setq cur (cdr cur)) (go lp)))
    (nreverse acc)))

(defun mapcar (function list &rest more-lists)
  (%check-proper-list list)
  (dolist (ml more-lists) (%check-proper-list ml))
  (let ((f (%coerce-cl-fn function)))
    (if (null more-lists)
        (let ((acc nil) (cur list))
          (tagbody
           lp
             (when (consp cur)
               (setq acc (cons (funcall f (car cur)) acc))
               (setq cur (cdr cur))
               (go lp)))
          (nreverse acc))
        (let ((all (cons list more-lists))
              (acc nil))
          (tagbody
           lp
             (unless (%any-null-list all)
               (setq acc (cons (apply f (%map-cars all)) acc))
               (setq all (%map-cdrs all))
               (go lp)))
          (nreverse acc)))))

(defun maplist (function list &rest more-lists)
  (%check-proper-list list)
  (dolist (ml more-lists) (%check-proper-list ml))
  (let ((f (%coerce-cl-fn function)))
    (if (null more-lists)
        (let ((acc nil) (cur list))
          (tagbody
           lp
             (when (consp cur)
               (setq acc (cons (funcall f cur) acc))
               (setq cur (cdr cur))
               (go lp)))
          (nreverse acc))
        (let ((all (cons list more-lists))
              (acc nil))
          (tagbody
           lp
             (unless (%any-null-list all)
               (setq acc (cons (apply f all) acc))
               (setq all (%map-cdrs all))
               (go lp)))
          (nreverse acc)))))

(defun mapc (function list &rest more-lists)
  (%check-proper-list list)
  (dolist (ml more-lists) (%check-proper-list ml))
  (let ((f (%coerce-cl-fn function)))
    (if (null more-lists)
        (let ((cur list))
          (tagbody
           lp
             (when (consp cur)
               (funcall f (car cur))
               (setq cur (cdr cur))
               (go lp))))
        (let ((all (cons list more-lists)))
          (tagbody
           lp
             (unless (%any-null-list all)
               (apply f (%map-cars all))
               (setq all (%map-cdrs all))
               (go lp)))))
    list))

(defun mapl (function list &rest more-lists)
  (%check-proper-list list)
  (dolist (ml more-lists) (%check-proper-list ml))
  (let ((f (%coerce-cl-fn function)))
    (if (null more-lists)
        (let ((cur list))
          (tagbody
           lp
             (when (consp cur)
               (funcall f cur)
               (setq cur (cdr cur))
               (go lp))))
        (let ((all (cons list more-lists)))
          (tagbody
           lp
             (unless (%any-null-list all)
               (apply f all)
               (setq all (%map-cdrs all))
               (go lp)))))
    list))

(defun mapcan (function list &rest more-lists)
  (apply #'nconc (apply #'mapcar function list more-lists)))

(defun mapcon (function list &rest more-lists)
  (apply #'nconc (apply #'maplist function list more-lists)))

;;; Register Chapter 14 functions in *%fdef-alist*
(unless (cl::%ctrl-compiled-runtime-p)
  (setq *%fdef-alist*
        (list* (cons 'endp #'endp)
               (cons 'make-list #'make-list)
               (cons 'list-length #'list-length)
               (cons 'revappend #'revappend)
               (cons 'nreconc #'nreconc)
               (cons 'nconc #'nconc)
               (cons 'butlast #'butlast)
               (cons 'nbutlast #'nbutlast)
               (cons 'ldiff #'ldiff)
               (cons 'tailp #'tailp)
               (cons 'copy-tree #'copy-tree)
               (cons 'tree-equal #'tree-equal)
               (cons 'subst #'subst)
               (cons 'subst-if #'subst-if)
               (cons 'subst-if-not #'subst-if-not)
               (cons 'nsubst #'nsubst)
               (cons 'nsubst-if #'nsubst-if)
               (cons 'nsubst-if-not #'nsubst-if-not)
               (cons 'sublis #'sublis)
               (cons 'nsublis #'nsublis)
               (cons 'acons #'acons)
               (cons 'pairlis #'pairlis)
               (cons 'copy-alist #'copy-alist)
               (cons 'assoc #'assoc)
               (cons 'assoc-if #'assoc-if)
               (cons 'assoc-if-not #'assoc-if-not)
               (cons 'rassoc #'rassoc)
               (cons 'rassoc-if #'rassoc-if)
               (cons 'rassoc-if-not #'rassoc-if-not)
               (cons 'member #'member)
               (cons 'member-if #'member-if)
               (cons 'member-if-not #'member-if-not)
               (cons 'adjoin #'adjoin)
               (cons 'union #'union)
               (cons 'nunion #'nunion)
               (cons 'intersection #'intersection)
               (cons 'nintersection #'nintersection)
               (cons 'set-difference #'set-difference)
               (cons 'nset-difference #'nset-difference)
               (cons 'set-exclusive-or #'set-exclusive-or)
               (cons 'nset-exclusive-or #'nset-exclusive-or)
               (cons 'subsetp #'subsetp)
               (cons 'get-properties #'get-properties)
               (cons 'mapcar #'mapcar)
               (cons 'maplist #'maplist)
               (cons 'mapc #'mapc)
               (cons 'mapl #'mapl)
               (cons 'mapcan #'mapcan)
               (cons 'mapcon #'mapcon)
               *%fdef-alist*)))

(in-package "COMMON-LISP-USER")
