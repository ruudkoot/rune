;;;; ANSI Common Lisp Chapter 18: Hash Tables (M15).
;;;; Loaded after arrays.lisp (and sequences.lisp).
;;;; Keep this file 100% eval-free (no EVAL, LOAD, COMPILE, MACROEXPAND, READ).

(in-package "COMMON-LISP")

;;; ---- Runtime Mode Detection & Captured Primitives ----

(defun %ht-compiled-runtime-p ()
  (compiled-function-p (lambda () nil)))

(defvar *%ht-prim-setf-gethash-fn* #'(setf gethash))
(defvar *%ht-prim-setf-svref-fn* #'(setf svref))

(defun %ht-prim-svref (v i) (svref v i))
(defun %ht-prim-hash-table-p (x) (hash-table-p x))
(defun %ht-prim-gethash (key ht &optional default) (gethash key ht default))
(defun %ht-prim-remhash (key ht) (remhash key ht))
(defun %ht-prim-clrhash (ht) (clrhash ht))
(defun %ht-prim-hash-table-count (ht) (hash-table-count ht))
(defun %ht-prim-sxhash (x) (sxhash x))

(defun %ht-prim-make-native-ht (test-sym)
  (cond
    ((eq test-sym 'eq) (make-hash-table :test 'eq))
    ((eq test-sym 'eql) (make-hash-table :test 'eql))
    ((eq test-sym 'equal) (make-hash-table :test 'equal))
    ((eq test-sym 'equalp) (make-hash-table :test 'equalp))
    (t (error "make-hash-table: invalid :test"))))

(defvar *%ht-meta*
  (if (%ht-compiled-runtime-p)
      (%ht-prim-make-native-ht 'eq)
      nil))

(declaim (notinline
           make-hash-table hash-table-p
           hash-table-test hash-table-size
           hash-table-rehash-size hash-table-rehash-threshold
           hash-table-count gethash remhash maphash clrhash sxhash))

;;; ---- Parameter Validation & Normalization ----

(defun %normalize-ht-test (test)
  (cond
    ((or (eq test 'eq) (eq test #'eq)) 'eq)
    ((or (eq test 'eql) (eq test #'eql)) 'eql)
    ((or (eq test 'equal) (eq test #'equal)) 'equal)
    ((or (eq test 'equalp) (eq test #'equalp)) 'equalp)
    (t (error "make-hash-table: unsupported :test (expected EQ, EQL, EQUAL, or EQUALP)"))))

(defun %ht-test-fn (test-sym)
  (cond
    ((eq test-sym 'eq) #'eq)
    ((eq test-sym 'eql) #'eql)
    ((eq test-sym 'equal) #'equal)
    ((eq test-sym 'equalp) #'equalp)
    (t (error "hash-table: invalid test symbol"))))

(defun %validate-ht-size (size)
  (unless (and (integerp size) (>= size 0))
    (error "make-hash-table: :size must be a non-negative integer"))
  size)

(defun %validate-ht-rehash-size (rehash-size)
  (cond
    ((integerp rehash-size)
     (unless (>= rehash-size 1)
       (error "make-hash-table: integer :rehash-size must be >= 1"))
     rehash-size)
    ((realp rehash-size)
     (let ((f (+ rehash-size 0.0d0)))
       (unless (> f 1.0d0)
         (error "make-hash-table: float :rehash-size must be > 1.0"))
       f))
    (t (error "make-hash-table: :rehash-size must be an integer >= 1 or float > 1.0"))))

(defun %validate-ht-rehash-threshold (rehash-threshold)
  (unless (realp rehash-threshold)
    (error "make-hash-table: :rehash-threshold must be a real in (0, 1]"))
  (let ((f (+ rehash-threshold 0.0d0)))
    (unless (and (> f 0.0d0) (<= f 1.0d0))
      (error "make-hash-table: :rehash-threshold must be in (0, 1]"))
    f))

(defun %compute-next-cap (cap rehash-size)
  (if (integerp rehash-size)
      (+ cap rehash-size)
      (max (+ cap 8)
           (ceiling (* (+ cap 0.0d0) rehash-size)))))

;;; ---- Portable SXHASH & EQUALP-HASH ----

(defconstant *%sxhash-mask* #x3FFFFFFF)

(defun %mix-hash (h x)
  (logand (+ (* h 131) (logand x *%sxhash-mask*)) *%sxhash-mask*))

(defun %sxhash-rec (obj depth)
  (if (> depth 16)
      19
      (cond
        ((null obj) 0)
        ((eq obj t) 1)
        ((integerp obj)
         (logand (if (< obj 0) (- obj) obj) *%sxhash-mask*))
        ((numberp obj)
         (let ((acc 37)
               (s (write-to-string obj))
               (i 0)
               (n (length (write-to-string obj))))
           (tagbody
            lp
              (when (< i n)
                (setq acc (%mix-hash acc (char-code (char s i))))
                (setq i (1+ i))
                (go lp)))
           acc))
        ((characterp obj)
         (logand (+ 1009 (char-code obj)) *%sxhash-mask*))
        ((symbolp obj)
         (let ((name (symbol-name obj)))
           (if name (%sxhash-rec name (1+ depth)) 7)))
        ((stringp obj)
         (let ((n (length obj))
               (acc 5381)
               (i 0))
           (tagbody
            lp
              (when (< i n)
                (setq acc (%mix-hash acc (char-code (aref obj i))))
                (setq i (1+ i))
                (go lp)))
           acc))
        ((bit-vector-p obj)
         (let ((n (length obj))
               (acc 7919)
               (i 0))
           (tagbody
            lp
              (when (< i n)
                (setq acc (%mix-hash acc (aref obj i)))
                (setq i (1+ i))
                (go lp)))
           acc))
        ((consp obj)
         (let ((h (%sxhash-rec (car obj) (1+ depth))))
           (%mix-hash h (%sxhash-rec (cdr obj) (1+ depth)))))
        ((arrayp obj) 4219)
        ((hash-table-p obj) 5303)
        (t 6131))))

(defun sxhash (object)
  (if (%ht-compiled-runtime-p)
      (logand (%ht-prim-sxhash object) *%sxhash-mask*)
      (%sxhash-rec object 0)))

(defun %equalp-real-hash (r)
  (let ((ar (if (< r 0) (- r) r)))
    (if (<= ar 1000000000)
        (logand (round (* (+ ar 0.0d0) 256.0d0)) *%sxhash-mask*)
        (logand (truncate ar) *%sxhash-mask*))))

(defun %equalp-hash (obj depth)
  (if (> depth 12)
      29
      (cond
        ((null obj) 0)
        ((eq obj t) 1)
        ((realp obj)
         (%equalp-real-hash obj))
        ((numberp obj)
         (let ((im (imagpart obj)))
           (if (= im 0)
               (%equalp-real-hash (realpart obj))
               (%mix-hash (%equalp-real-hash (realpart obj))
                          (%equalp-real-hash im)))))
        ((characterp obj)
         (logand (+ 1009 (char-code (char-upcase obj))) *%sxhash-mask*))
        ((symbolp obj)
         (sxhash obj))
        ((consp obj)
         (%mix-hash (%equalp-hash (car obj) (1+ depth))
                    (%equalp-hash (cdr obj) (1+ depth))))
        ((arrayp obj)
         (let ((rank (array-rank obj))
               (total (if (= (array-rank obj) 1)
                          (length obj)
                          (array-total-size obj))))
           (let ((acc (%mix-hash 8111 rank))
                 (lim (if (< total 16) total 16))
                 (i 0))
             (setq acc (%mix-hash acc total))
             (tagbody
              lp
                (when (< i lim)
                  (setq acc (%mix-hash acc (%equalp-hash (row-major-aref obj i) (1+ depth))))
                  (setq i (1+ i))
                  (go lp)))
             acc)))
        ((hash-table-p obj)
         (%mix-hash (sxhash (hash-table-test obj)) (hash-table-count obj)))
        (t (sxhash obj)))))

(defun %interp-ht-hash (key test-sym)
  (cond
    ((eq test-sym 'equalp) (%equalp-hash key 0))
    ((eq test-sym 'equal) (%sxhash-rec key 0))
    ((eq test-sym 'eql)
     (cond
       ((or (numberp key) (characterp key) (symbolp key))
        (%sxhash-rec key 0))
       ((consp key) 17)
       ((arrayp key) 23)
       (t 31)))
    (t ;; 'eq
     (cond
       ((symbolp key) (%sxhash-rec key 0))
       ((integerp key) (logand (if (< key 0) (- key) key) *%sxhash-mask*))
       ((characterp key) (%sxhash-rec key 0))
       ((consp key) 17)
       ((arrayp key) 23)
       (t 31)))))

;;; ---- Internal Representation & Metadata Helpers ----
;;;
;;; Compiled mode (ClToMid):
;;;   Real VHashTab (ClHashtab) with GC-safe objId hashing in C/SML.
;;;   *%ht-meta* maps ht -> #(test-sym cap-box rehash-size rehash-threshold keys-box).
;;;
;;; Interpreted mode (ClInterp):
;;;   Tagged VVec #(%cl-hash-table test-sym cap-box rehash-size rehash-threshold count-box buckets-box)
;;;   where buckets-box holds a 1D array created by MAKE-ARRAY (handles any size).

(defun %tagged-ht-p (x)
  (and (not (%ht-compiled-runtime-p))
       (vectorp x)
       (not (stringp x))
       (not (bit-vector-p x))
       (= (length x) 7)
       (eq (%ht-prim-svref x 0) '%cl-hash-table)))

(defun %ht-meta (ht)
  (when (%ht-compiled-runtime-p)
    (multiple-value-bind (m found) (%ht-prim-gethash ht *%ht-meta* nil)
      (if found m nil))))

(defun %require-ht (who x)
  (unless (hash-table-p x)
    (error (concatenate-strings who ": expected hash-table"))))

;;; ---- Predicates & Accessors ----

(defun hash-table-p (object)
  (if (%ht-compiled-runtime-p)
      (%ht-prim-hash-table-p object)
      (or (%ht-prim-hash-table-p object) (%tagged-ht-p object))))

(defun make-hash-table (&key (test 'eql)
                             (size 16)
                             (rehash-size 1.5)
                             (rehash-threshold 0.75))
  (let* ((test-sym (%normalize-ht-test test))
         (sz (%validate-ht-size size))
         (cap (max 1 sz))
         (rs (%validate-ht-rehash-size rehash-size))
         (rt (%validate-ht-rehash-threshold rehash-threshold)))
    (if (%ht-compiled-runtime-p)
        (let ((ht (%ht-prim-make-native-ht test-sym))
              (meta (vector test-sym (cons cap nil) rs rt (cons nil nil))))
          (funcall *%ht-prim-setf-gethash-fn* meta ht *%ht-meta*)
          ht)
        (vector '%cl-hash-table
                test-sym
                (cons cap nil)
                rs
                rt
                (cons 0 nil)
                (cons (make-array cap :initial-element nil) nil)))))

(defun hash-table-test (hash-table)
  (%require-ht "hash-table-test" hash-table)
  (if (%ht-compiled-runtime-p)
      (let ((m (%ht-meta hash-table)))
        (if m (%ht-prim-svref m 0) 'eql))
      (%ht-prim-svref hash-table 1)))

(defun hash-table-size (hash-table)
  (%require-ht "hash-table-size" hash-table)
  (if (%ht-compiled-runtime-p)
      (let ((m (%ht-meta hash-table)))
        (if m (car (%ht-prim-svref m 1)) 16))
      (car (%ht-prim-svref hash-table 2))))

(defun hash-table-rehash-size (hash-table)
  (%require-ht "hash-table-rehash-size" hash-table)
  (if (%ht-compiled-runtime-p)
      (let ((m (%ht-meta hash-table)))
        (if m (%ht-prim-svref m 2) 1.5d0))
      (%ht-prim-svref hash-table 3)))

(defun hash-table-rehash-threshold (hash-table)
  (%require-ht "hash-table-rehash-threshold" hash-table)
  (if (%ht-compiled-runtime-p)
      (let ((m (%ht-meta hash-table)))
        (if m (%ht-prim-svref m 3) 0.75d0))
      (%ht-prim-svref hash-table 4)))

(defun hash-table-count (hash-table)
  (%require-ht "hash-table-count" hash-table)
  (if (%ht-compiled-runtime-p)
      (%ht-prim-hash-table-count hash-table)
      (car (%ht-prim-svref hash-table 5))))

;;; ---- Lookup, Insert, Remove, Clear ----

(defun %interp-rehash-if-needed (ht)
  (let* ((cap-box (%ht-prim-svref ht 2))
         (cap (car cap-box))
         (count (car (%ht-prim-svref ht 5)))
         (rt (%ht-prim-svref ht 4)))
    (when (> (+ count 0.0d0) (* (+ cap 0.0d0) rt))
      (let* ((test-sym (%ht-prim-svref ht 1))
             (rs (%ht-prim-svref ht 3))
             (new-cap (%compute-next-cap cap rs))
             (old-buckets (car (%ht-prim-svref ht 6)))
             (new-buckets (make-array new-cap :initial-element nil))
             (i 0))
        (tagbody
         lp
           (when (< i cap)
             (let ((cur (aref old-buckets i)))
               (tagbody
                blp
                  (when (consp cur)
                    (let* ((pair (car cur))
                           (k (car pair))
                           (idx (mod (%interp-ht-hash k test-sym) new-cap)))
                      (setf (aref new-buckets idx) (cons pair (aref new-buckets idx))))
                    (setq cur (cdr cur))
                    (go blp))))
             (setq i (1+ i))
             (go lp)))
        (rplaca cap-box new-cap)
        (rplaca (%ht-prim-svref ht 6) new-buckets)))))

(defun gethash (key hash-table &optional default)
  (%require-ht "gethash" hash-table)
  (if (%ht-compiled-runtime-p)
      (%ht-prim-gethash key hash-table default)
      (let* ((test-sym (%ht-prim-svref hash-table 1))
             (test-fn (%ht-test-fn test-sym))
             (cap (car (%ht-prim-svref hash-table 2)))
             (buckets (car (%ht-prim-svref hash-table 6)))
             (idx (mod (%interp-ht-hash key test-sym) cap))
             (cur (aref buckets idx))
             (found nil)
             (val default))
        (tagbody
         lp
           (when (consp cur)
             (let ((pair (car cur)))
               (if (funcall test-fn (car pair) key)
                   (progn
                     (setq val (cdr pair))
                     (setq found t))
                   (progn
                     (setq cur (cdr cur))
                     (go lp))))))
        (values val found))))

(defun (setf gethash) (new-value key hash-table &optional default)
  (declare (ignore default))
  (%require-ht "(setf gethash)" hash-table)
  (if (%ht-compiled-runtime-p)
      (let ((m (%ht-meta hash-table)))
        (multiple-value-bind (old-val found) (%ht-prim-gethash key hash-table nil)
          (declare (ignore old-val))
          (funcall *%ht-prim-setf-gethash-fn* new-value key hash-table)
          (when (and m (not found))
            (let* ((keys-box (%ht-prim-svref m 4))
                   (cap-box (%ht-prim-svref m 1))
                   (cap (car cap-box))
                   (cnt (%ht-prim-hash-table-count hash-table))
                   (rt (%ht-prim-svref m 3)))
              (rplaca keys-box (cons key (car keys-box)))
              (when (> (+ cnt 0.0d0) (* (+ cap 0.0d0) rt))
                (rplaca cap-box (%compute-next-cap cap (%ht-prim-svref m 2)))))))
        new-value)
      (let* ((test-sym (%ht-prim-svref hash-table 1))
             (test-fn (%ht-test-fn test-sym))
             (cap (car (%ht-prim-svref hash-table 2)))
             (buckets (car (%ht-prim-svref hash-table 6)))
             (idx (mod (%interp-ht-hash key test-sym) cap))
             (cur (aref buckets idx))
             (updated nil))
        (tagbody
         lp
           (when (consp cur)
             (let ((pair (car cur)))
               (if (funcall test-fn (car pair) key)
                   (progn
                     (rplacd pair new-value)
                     (setq updated t))
                   (progn
                     (setq cur (cdr cur))
                     (go lp))))))
        (unless updated
          (setf (aref buckets idx) (cons (cons key new-value) (aref buckets idx)))
          (let ((cbox (%ht-prim-svref hash-table 5)))
            (rplaca cbox (1+ (car cbox))))
          (%interp-rehash-if-needed hash-table))
        new-value)))

(defun %remove-first-key (key xs test-fn)
  (cond
    ((null xs) nil)
    ((funcall test-fn (car xs) key) (cdr xs))
    (t (let ((prev xs)
             (cur (cdr xs)))
         (tagbody
          lp
            (when (consp cur)
              (if (funcall test-fn (car cur) key)
                  (rplacd prev (cdr cur))
                  (progn
                    (setq prev cur)
                    (setq cur (cdr cur))
                    (go lp)))))
         xs))))

(defun remhash (key hash-table)
  (%require-ht "remhash" hash-table)
  (if (%ht-compiled-runtime-p)
      (let ((removed (%ht-prim-remhash key hash-table)))
        (when removed
          (let ((m (%ht-meta hash-table)))
            (when m
              (let ((keys-box (%ht-prim-svref m 4))
                    (test-fn (%ht-test-fn (%ht-prim-svref m 0))))
                (rplaca keys-box (%remove-first-key key (car keys-box) test-fn))))))
        removed)
      (let* ((test-sym (%ht-prim-svref hash-table 1))
             (test-fn (%ht-test-fn test-sym))
             (cap (car (%ht-prim-svref hash-table 2)))
             (buckets (car (%ht-prim-svref hash-table 6)))
             (idx (mod (%interp-ht-hash key test-sym) cap))
             (lst (aref buckets idx))
             (removed nil))
        (when (consp lst)
          (if (funcall test-fn (caar lst) key)
              (progn
                (setf (aref buckets idx) (cdr lst))
                (setq removed t))
              (let ((prev lst)
                    (cur (cdr lst)))
                (tagbody
                 lp
                   (when (consp cur)
                     (if (funcall test-fn (caar cur) key)
                         (progn
                           (rplacd prev (cdr cur))
                           (setq removed t))
                         (progn
                           (setq prev cur)
                           (setq cur (cdr cur))
                           (go lp))))))))
        (when removed
          (let ((cbox (%ht-prim-svref hash-table 5)))
            (rplaca cbox (1- (car cbox)))))
        removed)))

(defun clrhash (hash-table)
  (%require-ht "clrhash" hash-table)
  (if (%ht-compiled-runtime-p)
      (progn
        (%ht-prim-clrhash hash-table)
        (let ((m (%ht-meta hash-table)))
          (when m
            (rplaca (%ht-prim-svref m 4) nil)))
        hash-table)
      (let* ((cap (car (%ht-prim-svref hash-table 2)))
             (buckets (car (%ht-prim-svref hash-table 6)))
             (i 0))
        (tagbody
         lp
           (when (< i cap)
             (setf (aref buckets i) nil)
             (setq i (1+ i))
             (go lp)))
        (rplaca (%ht-prim-svref hash-table 5) 0)
        hash-table)))

;;; ---- Snapshot & Iteration (MAPHASH, WITH-HASH-TABLE-ITERATOR) ----

(defun %hash-table-snapshot-keys (hash-table)
  (%require-ht "hash-table iteration" hash-table)
  (if (%ht-compiled-runtime-p)
      (let ((m (%ht-meta hash-table)))
        (if m
            (copy-list (car (%ht-prim-svref m 4)))
            nil))
      (let* ((cap (car (%ht-prim-svref hash-table 2)))
             (buckets (car (%ht-prim-svref hash-table 6)))
             (acc nil)
             (i 0))
        (tagbody
         lp
           (when (< i cap)
             (let ((cur (aref buckets i)))
               (tagbody
                blp
                  (when (consp cur)
                    (setq acc (cons (caar cur) acc))
                    (setq cur (cdr cur))
                    (go blp))))
             (setq i (1+ i))
             (go lp)))
        (nreverse acc))))

(defun maphash (function hash-table)
  (%require-ht "maphash" hash-table)
  (let ((keys (%hash-table-snapshot-keys hash-table)))
    (dolist (k keys nil)
      (multiple-value-bind (val found) (gethash k hash-table)
        (when found
          (funcall function k val))))))

(defvar *%ht-iter-alist* nil)

(defun %hash-table-iter-by-tag (tag)
  (let ((cur *%ht-iter-alist*)
        (entry nil))
    (tagbody
     find-lp
       (when (consp cur)
         (let ((item (car cur)))
           (if (string= (car item) tag)
               (setq entry (cdr item))
               (progn
                 (setq cur (cdr cur))
                 (go find-lp))))))
    (if (null entry)
        (values nil nil nil)
        (let ((keys (car entry))
              (ht (cdr entry))
              (found nil)
              (rk nil)
              (rv nil))
          (tagbody
           lp
             (when (and (not found) (consp keys))
               (let ((k (car keys)))
                 (setq keys (cdr keys))
                 (multiple-value-bind (v ok) (gethash k ht)
                   (when ok
                     (setq found t)
                     (setq rk k)
                     (setq rv v))))
               (go lp)))
          (rplaca entry keys)
          (values found rk rv)))))

(defmacro with-hash-table-iterator ((name hash-table) &body body)
  (unless (and (symbolp name) name)
    (error "with-hash-table-iterator: name must be a non-nil symbol"))
  (let* ((ht-var (gensym "HT"))
         (tag (symbol-name (gensym "HT")))
         (step-form (list '%hash-table-iter-by-tag tag)))
    `(let* ((,ht-var ,hash-table)
            (*%ht-iter-alist*
              (cons (cons ,tag (cons (%hash-table-snapshot-keys ,ht-var) ,ht-var))
                    *%ht-iter-alist*)))
       (macrolet ((,name () ',step-form))
         ,@body))))

;;; ---- Register Chapter 18 Functions in *%fdef-alist* ----

(setq *%fdef-alist*
      (list* (cons 'make-hash-table #'make-hash-table)
             (cons 'hash-table-p #'hash-table-p)
             (cons 'hash-table-test #'hash-table-test)
             (cons 'hash-table-size #'hash-table-size)
             (cons 'hash-table-rehash-size #'hash-table-rehash-size)
             (cons 'hash-table-rehash-threshold #'hash-table-rehash-threshold)
             (cons 'hash-table-count #'hash-table-count)
             (cons 'gethash #'gethash)
             (cons '(setf gethash) #'(setf gethash))
             (cons 'remhash #'remhash)
             (cons 'maphash #'maphash)
             (cons 'clrhash #'clrhash)
             (cons 'sxhash #'sxhash)
             *%fdef-alist*))

(in-package "COMMON-LISP-USER")
