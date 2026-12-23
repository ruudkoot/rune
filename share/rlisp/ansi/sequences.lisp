;;;; ANSI Common Lisp Chapter 17: Generic Sequences (M15).
;;;; Loaded after arrays.lisp.
;;;; Keep this file 100% eval-free (no EVAL, LOAD, COMPILE, MACROEXPAND, READ).

(in-package "COMMON-LISP")

;;; ---- Extensible Sequences Dispatch Hook (M27 --ext=extensible-sequences) ----

(defvar *%sequence-dispatch-hook* nil)

(declaim (notinline
           elt subseq copy-seq make-sequence concatenate
           map map-into reduce
           count count-if count-if-not
           find find-if find-if-not
           position position-if position-if-not
           search mismatch replace fill
           substitute substitute-if substitute-if-not
           nsubstitute nsubstitute-if nsubstitute-if-not
           remove remove-if remove-if-not
           delete delete-if delete-if-not
           remove-duplicates delete-duplicates
           sort stable-sort merge
           every some notevery notany))

(defun %dispatch-ext-seq (op args)
  (if *%sequence-dispatch-hook*
      (funcall *%sequence-dispatch-hook* op args)
      (cond
        ((eq op 'make-sequence)
         (error 'type-error :datum (car args) :expected-type 'type-specifier))
        ((eq op 'set-elt)
         (error 'type-error :datum (cadr args) :expected-type 'sequence))
        (t
         (error 'type-error :datum (car args) :expected-type 'sequence)))))

(defun %builtin-seq-p (x)
  (or (listp x) (vectorp x)))

(defun %any-nonbuiltin-seq-p (seqs)
  (let ((cur seqs)
        (found nil))
    (tagbody
     lp
       (when (and (not found) (consp cur))
         (unless (%builtin-seq-p (car cur))
           (setq found t))
         (setq cur (cdr cur))
         (go lp)))
    found))

(defun %ext-test-kwargs (from-end test test-p test-not test-not-p start end key)
  (let ((kw (list :from-end from-end :start start :end end :key key)))
    (cond
      (test-not-p (list* :test-not test-not kw))
      (test-p (list* :test test kw))
      (t kw))))

;;; ---- Core Sequence Length, Element Access, Copying, Slicing, Reversal ----

(defun %proper-list-length (lst who)
  (let ((cur lst)
        (n 0))
    (tagbody
     lp
       (when (consp cur)
         (setq n (1+ n))
         (setq cur (cdr cur))
         (go lp)))
    (when cur
      (error 'type-error :datum cur :expected-type 'list))
    n))

(defun length (sequence)
  (if (%compiled-runtime-p)
      (length sequence)
      (cond
        ((null sequence) 0)
        ((consp sequence) (%proper-list-length sequence "length"))
        ((vectorp sequence)
         (if (array-has-fill-pointer-p sequence)
             (fill-pointer sequence)
             (array-total-size sequence)))
        (t (%dispatch-ext-seq 'length (list sequence))))))

(defun elt (sequence index)
  (unless (and (integerp index) (>= index 0))
    (error 'type-error :datum index :expected-type '(integer 0 *)))
  (cond
    ((listp sequence)
     (let ((cur sequence)
           (i 0))
       (tagbody
        lp
          (when (and (< i index) (consp cur))
            (setq cur (cdr cur))
            (setq i (1+ i))
            (go lp)))
       (unless (consp cur)
         (error 'type-error :datum index :expected-type (list 'integer 0 (list i))))
       (car cur)))
    ((vectorp sequence)
     (let ((len (length sequence)))
       (when (>= index len)
         (error 'type-error :datum index :expected-type (list 'integer 0 (list len))))
       (aref sequence index)))
    (t (%dispatch-ext-seq 'elt (list sequence index)))))

(defun (setf elt) (new-value sequence index)
  (unless (and (integerp index) (>= index 0))
    (error 'type-error :datum index :expected-type '(integer 0 *)))
  (cond
    ((listp sequence)
     (let ((cur sequence)
           (i 0))
       (tagbody
        lp
          (when (and (< i index) (consp cur))
            (setq cur (cdr cur))
            (setq i (1+ i))
            (go lp)))
       (unless (consp cur)
         (error 'type-error :datum index :expected-type (list 'integer 0 (list i))))
       (rplaca cur new-value)
       new-value))
    ((vectorp sequence)
     (let ((len (length sequence)))
       (when (>= index len)
         (error 'type-error :datum index :expected-type (list 'integer 0 (list len))))
       (funcall #'(setf aref) new-value sequence index)))
    (t (%dispatch-ext-seq 'set-elt (list new-value sequence index)))))

(defun %seq-bounds (seq start end who)
  (declare (ignore who))
  (let* ((len (length seq))
         (s (if start start 0))
         (e (if end end len)))
    (unless (and (integerp s) (>= s 0) (<= s len))
      (error 'type-error :datum s :expected-type (list 'integer 0 len)))
    (unless (and (integerp e) (>= e s) (<= e len))
      (error 'type-error :datum e :expected-type (list 'integer s len)))
    (values s e len)))

(defun %make-like-vector (vec len)
  (let ((et (array-element-type vec)))
    (make-array len :element-type et)))

(defun %seq->list (seq s e)
  (cond
    ((listp seq)
     (let ((cur (nthcdr s seq))
           (cnt (- e s))
           (acc nil))
       (tagbody
        lp
          (when (> cnt 0)
            (setq acc (cons (car cur) acc))
            (setq cur (cdr cur))
            (setq cnt (1- cnt))
            (go lp)))
       (nreverse acc)))
    ((vectorp seq)
     (let ((i s)
           (acc nil))
       (tagbody
        lp
          (when (< i e)
            (setq acc (cons (aref seq i) acc))
            (setq i (1+ i))
            (go lp)))
       (nreverse acc)))
    (t
     (let ((i s)
           (acc nil))
       (tagbody
        lp
          (when (< i e)
            (setq acc (cons (elt seq i) acc))
            (setq i (1+ i))
            (go lp)))
       (nreverse acc)))))

(defun %list->like-seq (proto items)
  (cond
    ((listp proto) items)
    ((vectorp proto)
     (let* ((n (length items))
            (out (%make-like-vector proto n))
            (cur items)
            (i 0))
       (tagbody
        lp
          (when (< i n)
            (funcall #'(setf aref) (car cur) out i)
            (setq cur (cdr cur))
            (setq i (1+ i))
            (go lp)))
       out))
    (t (%dispatch-ext-seq 'from-list (list proto items)))))

(defun subseq (sequence start &optional end)
  (if (not (%builtin-seq-p sequence))
      (%dispatch-ext-seq 'subseq (list sequence start end))
      (multiple-value-bind (s e _len) (%seq-bounds sequence start end "subseq")
        (declare (ignore _len))
        (cond
          ((listp sequence) (%seq->list sequence s e))
          ((vectorp sequence)
           (let* ((n (- e s))
                  (out (%make-like-vector sequence n))
                  (i 0))
             (tagbody
              lp
                (when (< i n)
                  (funcall #'(setf aref) (aref sequence (+ s i)) out i)
                  (setq i (1+ i))
                  (go lp)))
             out))))))

(defun %set-subseq (sequence new-sequence start &optional end)
  (replace sequence new-sequence :start1 start :end1 end)
  new-sequence)

(defun copy-seq (sequence)
  (if (not (%builtin-seq-p sequence))
      (%dispatch-ext-seq 'copy-seq (list sequence))
      (subseq sequence 0)))

(defun reverse (sequence)
  (if (%compiled-runtime-p)
      (reverse sequence)
      (cond
        ((null sequence) nil)
        ((consp sequence)
         (let ((cur sequence)
               (acc nil))
           (tagbody
            lp
              (when (consp cur)
                (setq acc (cons (car cur) acc))
                (setq cur (cdr cur))
                (go lp)))
           (when cur
             (error 'type-error :datum cur :expected-type 'list))
           acc))
        ((vectorp sequence)
         (let* ((n (length sequence))
                (out (%make-like-vector sequence n))
                (i 0))
           (tagbody
            lp
              (when (< i n)
                (funcall #'(setf aref) (aref sequence (- n 1 i)) out i)
                (setq i (1+ i))
                (go lp)))
           out))
        (t (%dispatch-ext-seq 'reverse (list sequence))))))

(defun nreverse (sequence)
  (if (%compiled-runtime-p)
      (nreverse sequence)
      (cond
        ((null sequence) nil)
        ((consp sequence)
         (let ((prev nil)
               (cur sequence))
           (tagbody
            lp
              (when (consp cur)
                (let ((nxt (cdr cur)))
                  (rplacd cur prev)
                  (setq prev cur)
                  (setq cur nxt)
                  (go lp))))
           (when cur
             (error 'type-error :datum cur :expected-type 'list))
           prev))
        ((vectorp sequence)
         (let ((i 0)
               (j (1- (length sequence))))
           (tagbody
            lp
              (when (< i j)
                (let ((tmp (aref sequence i)))
                  (funcall #'(setf aref) (aref sequence j) sequence i)
                  (funcall #'(setf aref) tmp sequence j))
                (setq i (1+ i))
                (setq j (1- j))
                (go lp)))
           sequence))
        (t (%dispatch-ext-seq 'nreverse (list sequence))))))

;;; ---- Result Sequence Type Parsing, MAKE-SEQUENCE, CONCATENATE, MAP, MAP-INTO ----

(defun %parse-result-seq-type-1 (result-type size)
  ;; Returns (values kind elem-type err-datum err-expected)
  ;; where kind is :list, :vector, :ext, or :error (non-signaling helper).
  (when (and (not (symbolp result-type))
             (not (consp result-type))
             (fboundp 'class-name)
             (typep result-type 'class))
    (setq result-type (class-name result-type)))
  (when (or (symbolp result-type) (and (consp result-type) (symbolp (car result-type))))
    (setq result-type (%expand-deftype result-type nil)))
  (labels ((dim-ok-p (d)
             (not (and (integerp d) (integerp size) (/= d size)))))
    (cond
      ((eq result-type 'null)
       (if (and (integerp size) (/= size 0))
           (values :error nil size '(eql 0))
           (values :list nil nil nil)))
      ((eq result-type 'cons)
       (if (and (integerp size) (= size 0))
           (values :error nil size '(integer 1 *))
           (values :list nil nil nil)))
      ((eq result-type 'list)
       (values :list nil nil nil))
      ((or (eq result-type 'vector) (eq result-type 'simple-vector))
       (values :vector t nil nil))
      ((or (eq result-type 'string) (eq result-type 'simple-string)
           (eq result-type 'base-string) (eq result-type 'simple-base-string))
       (values :vector 'character nil nil))
      ((or (eq result-type 'bit-vector) (eq result-type 'simple-bit-vector))
       (values :vector 'bit nil nil))
      ((consp result-type)
       (let ((hd (car result-type))
             (args (cdr result-type)))
         (cond
           ((eq hd 'or)
            (when (null args)
              (return-from %parse-result-seq-type-1
                (values :error nil result-type 'sequence)))
            (dolist (sub args)
              (unless (subtypep sub 'sequence)
                (return-from %parse-result-seq-type-1
                  (values :error nil result-type 'sequence))))
            (if (null size)
                (values :vector t nil nil)
                (let ((matched-k nil)
                      (matched-et nil)
                      (matched-upg nil)
                      (ambiguous nil))
                  (dolist (sub args)
                    (multiple-value-bind (k et _d _e) (%parse-result-seq-type-1 sub size)
                      (declare (ignore _d _e))
                      (when (or (eq k :list) (eq k :vector))
                        (let ((upg (if (eq k :vector)
                                       (upgraded-array-element-type et)
                                       nil)))
                          (if (null matched-k)
                              (setq matched-k k matched-et et matched-upg upg)
                              (when (or (not (eq k matched-k))
                                        (not (equal upg matched-upg)))
                                (setq ambiguous t)))))))
                  (cond
                    (ambiguous (values :error nil result-type 'sequence))
                    (matched-k (values matched-k matched-et nil nil))
                    (t (values :error nil size '(eql -1)))))))
           ((or (eq hd 'string) (eq hd 'simple-string)
                (eq hd 'base-string) (eq hd 'simple-base-string))
            (if (and (consp args) (not (dim-ok-p (car args))))
                (values :error nil size (list 'eql (car args)))
                (values :vector 'character nil nil)))
           ((or (eq hd 'bit-vector) (eq hd 'simple-bit-vector))
            (if (and (consp args) (not (dim-ok-p (car args))))
                (values :error nil size (list 'eql (car args)))
                (values :vector 'bit nil nil)))
           ((eq hd 'simple-vector)
            (if (and (consp args) (not (dim-ok-p (car args))))
                (values :error nil size (list 'eql (car args)))
                (values :vector t nil nil)))
           ((eq hd 'vector)
            (let ((et (if (and (consp args) (not (eq (car args) '*)))
                          (car args)
                          t)))
              (if (and (consp args) (consp (cdr args)) (not (dim-ok-p (cadr args))))
                  (values :error nil size (list 'eql (cadr args)))
                  (values :vector et nil nil))))
           ((or (eq hd 'array) (eq hd 'simple-array))
            (let ((et (if (and (consp args) (not (eq (car args) '*)))
                          (car args)
                          t))
                  (dims (when (and (consp args) (consp (cdr args))) (cadr args))))
              (cond
                ((eql dims 1) (values :vector et nil nil))
                ((and (consp dims) (null (cdr dims)))
                 (if (dim-ok-p (car dims))
                     (values :vector et nil nil)
                     (values :error nil size (list 'eql (car dims)))))
                (t (values :error nil result-type 'sequence)))))
           ((eq hd 'cons)
            (if (and (integerp size) (= size 0))
                (values :error nil size '(integer 1 *))
                (values :list nil nil nil)))
           (t (values :ext result-type nil nil)))))
      (t (values :ext result-type nil nil)))))

(defun %parse-result-seq-type (result-type size)
  ;; Returns (values kind elem-type) where kind is :list or :vector, or :ext if hook needed.
  (multiple-value-bind (kind et err-datum err-expected)
      (%parse-result-seq-type-1 result-type size)
    (if (eq kind :error)
        (error 'type-error :datum err-datum :expected-type err-expected)
        (values kind et))))

(defun make-sequence (result-type size &key (initial-element nil initial-element-p))
  (unless (and (integerp size) (>= size 0))
    (error 'type-error :datum size :expected-type '(integer 0 *)))
  (multiple-value-bind (kind et) (%parse-result-seq-type result-type size)
    (case kind
      (:list (make-list size :initial-element initial-element))
      (:vector
       (if initial-element-p
           (make-array size :element-type et :initial-element initial-element)
           (make-array size :element-type et)))
      (t (%dispatch-ext-seq 'make-sequence
                            (list result-type size initial-element initial-element-p))))))

(defun %fill-seq-from-list (result-type items)
  (let ((n (length items)))
    (multiple-value-bind (kind et) (%parse-result-seq-type result-type n)
      (case kind
        (:list items)
        (:vector
         (let ((out (make-array n :element-type et))
               (cur items)
               (i 0))
           (tagbody
            lp
              (when (< i n)
                (funcall #'(setf aref) (car cur) out i)
                (setq cur (cdr cur))
                (setq i (1+ i))
                (go lp)))
           out))
        (t (%dispatch-ext-seq 'from-list (list result-type items)))))))

(defun concatenate (result-type &rest sequences)
  (when (and (or (eq result-type 'string) (eq result-type 'simple-string)
                 (eq result-type 'base-string) (eq result-type 'simple-base-string))
             (let ((all-s t))
               (dolist (s sequences all-s)
                 (unless (stringp s) (setq all-s nil) (return nil)))))
    (if (%compiled-runtime-p)
        (return-from concatenate (apply #'concatenate-strings sequences))
        (let ((total 0))
          (dolist (s sequences) (setq total (+ total (length s))))
          (let ((out (make-string total))
                (idx 0))
            (dolist (s sequences (return-from concatenate out))
              (let ((n (length s)) (j 0))
                (tagbody
                 lp
                   (when (< j n)
                     (setf (char out idx) (char s j))
                     (setq idx (1+ idx))
                     (setq j (1+ j))
                     (go lp)))))))))
  (let ((total 0)
        (acc nil))
    (dolist (seq sequences)
      (let ((n (length seq)))
        (setq total (+ total n))
        (cond
          ((listp seq)
           (dolist (x seq)
             (setq acc (cons x acc))))
          ((vectorp seq)
           (let ((i 0))
             (tagbody
              lp
                (when (< i n)
                  (setq acc (cons (aref seq i) acc))
                  (setq i (1+ i))
                  (go lp)))))
          (t
           (let ((i 0))
             (tagbody
              lp
                (when (< i n)
                  (setq acc (cons (elt seq i) acc))
                  (setq i (1+ i))
                  (go lp))))))))
    (let ((items (nreverse acc)))
      (multiple-value-bind (kind et) (%parse-result-seq-type result-type total)
        (case kind
          (:list items)
          (:vector
           (let ((out (make-array total :element-type et))
                 (cur items)
                 (i 0))
             (tagbody
              lp
                (when (< i total)
                  (funcall #'(setf aref) (car cur) out i)
                  (setq cur (cdr cur))
                  (setq i (1+ i))
                  (go lp)))
             out))
          (t (%dispatch-ext-seq 'concatenate (cons result-type sequences))))))))

;;; ---- Cursor Abstraction for O(n) Multi-Sequence Traversal ----

(defun %make-seq-cursor (seq)
  ;; Returns (list kind cur-or-seq idx len)
  (cond
    ((listp seq) (list :list seq 0 (%proper-list-length seq "sequence")))
    ((vectorp seq) (list :vec seq 0 (length seq)))
    (t (list :ext seq 0 (length seq)))))

(defun %cursor-len (c) (cadddr c))

(defun %cursor-next (c)
  (let ((kind (car c)))
    (case kind
      (:list
       (let* ((lst (cadr c))
              (v (car lst)))
         (rplaca (cdr c) (cdr lst))
         v))
      (:vec
       (let ((v (aref (cadr c) (caddr c))))
         (rplaca (cddr c) (1+ (caddr c)))
         v))
      (t
       (let ((v (elt (cadr c) (caddr c))))
         (rplaca (cddr c) (1+ (caddr c)))
         v)))))

(defun map (result-type function first-sequence &rest more-sequences)
  (when (and *%sequence-dispatch-hook*
             (or (%any-nonbuiltin-seq-p (cons first-sequence more-sequences))
                 (and result-type (eq (%parse-result-seq-type result-type nil) :ext))))
    (return-from map
      (funcall *%sequence-dispatch-hook* 'map
               (list* result-type function first-sequence more-sequences))))
  (let* ((fn (%coerce-cl-fn function))
         (seqs (cons first-sequence more-sequences))
         (cursors (mapcar #'%make-seq-cursor seqs))
         (min-len (%cursor-len (car cursors))))
    (dolist (c (cdr cursors))
      (let ((cl (%cursor-len c)))
        (when (< cl min-len)
          (setq min-len cl))))
    (if (null result-type)
        (let ((i 0))
          (tagbody
           lp
             (when (< i min-len)
               (apply fn (mapcar #'%cursor-next cursors))
               (setq i (1+ i))
               (go lp)))
          nil)
        (let ((acc nil)
              (i 0))
          (tagbody
           lp
             (when (< i min-len)
               (setq acc (cons (apply fn (mapcar #'%cursor-next cursors)) acc))
               (setq i (1+ i))
               (go lp)))
          (%fill-seq-from-list result-type (nreverse acc))))))

(defun map-into (result-sequence function &rest sequences)
  (let* ((fn (%coerce-cl-fn function))
         (cursors (mapcar #'%make-seq-cursor sequences))
         (has-fp (and (arrayp result-sequence) (array-has-fill-pointer-p result-sequence)))
         (res-cap (cond
                    (has-fp (array-total-size result-sequence))
                    ((listp result-sequence) (%proper-list-length result-sequence "map-into"))
                    (t (length result-sequence))))
         (n res-cap))
    (dolist (c cursors)
      (let ((cl (%cursor-len c)))
        (when (< cl n)
          (setq n cl))))
    (cond
      ((listp result-sequence)
       (let ((dst result-sequence)
             (i 0))
         (tagbody
          lp
            (when (< i n)
              (rplaca dst (apply fn (mapcar #'%cursor-next cursors)))
              (setq dst (cdr dst))
              (setq i (1+ i))
              (go lp)))))
      ((vectorp result-sequence)
       (let ((i 0))
         (tagbody
          lp
            (when (< i n)
              (funcall #'(setf aref) (apply fn (mapcar #'%cursor-next cursors)) result-sequence i)
              (setq i (1+ i))
              (go lp))))
       (when has-fp
         (funcall #'(setf fill-pointer) n result-sequence)))
      (t
       (%dispatch-ext-seq 'map-into (list* result-sequence function sequences))))
    result-sequence))

;;; ---- REDUCE (CLHS §17.3) ----

(defun reduce (function sequence &key key from-end (start 0) end
                                      (initial-value nil initial-value-p))
  (when (and (not (%builtin-seq-p sequence)) *%sequence-dispatch-hook*)
    (return-from reduce
      (funcall *%sequence-dispatch-hook* 'reduce
               (let ((kw (list :key key :from-end from-end :start start :end end)))
                 (list* function sequence
                        (if initial-value-p
                            (list* :initial-value initial-value kw)
                            kw))))))
  (let ((fn (%coerce-cl-fn function))
        (kf (when key (%coerce-cl-fn key))))
    (multiple-value-bind (s e _len) (%seq-bounds sequence start end "reduce")
      (declare (ignore _len))
      (let ((count (- e s)))
        (cond
          ((= count 0)
           (if initial-value-p initial-value (funcall fn)))
          ((and (= count 1) (not initial-value-p))
           (let ((x (elt sequence s)))
             (if kf (funcall kf x) x)))
          (from-end
           (let ((acc nil)
                 (idx (1- e)))
             (if initial-value-p
                 (setq acc initial-value)
                 (progn
                   (let ((x (elt sequence idx)))
                     (setq acc (if kf (funcall kf x) x)))
                   (setq idx (1- idx))))
             (tagbody
              lp
                (when (>= idx s)
                  (let* ((x (elt sequence idx))
                         (kx (if kf (funcall kf x) x)))
                    (setq acc (funcall fn kx acc)))
                  (setq idx (1- idx))
                  (go lp)))
             acc))
          (t
           ;; Left-to-right fold (O(n) for lists!)
           (let ((items (if (listp sequence)
                            (nthcdr s sequence)
                            nil))
                 (idx s)
                 (acc nil))
             (if initial-value-p
                 (setq acc initial-value)
                 (progn
                   (let ((x (if (listp sequence)
                                (prog1 (car items) (setq items (cdr items)))
                                (elt sequence idx))))
                     (setq acc (if kf (funcall kf x) x)))
                   (setq idx (1+ idx))))
             (tagbody
              lp
                (when (< idx e)
                  (let* ((x (if (listp sequence)
                                (prog1 (car items) (setq items (cdr items)))
                                (elt sequence idx)))
                         (kx (if kf (funcall kf x) x)))
                    (setq acc (funcall fn acc kx)))
                  (setq idx (1+ idx))
                  (go lp)))
             acc)))))))

;;; ---- Vectorized / Indexed Slice Helpers ----

(defun %seq-slice-vec (seq s e)
  ;; Extracts seq[s..e) into a simple general vector for O(1) indexed scanning/from-end ops.
  (let* ((n (- e s))
         (v (make-array n)))
    (cond
      ((listp seq)
       (let ((cur (nthcdr s seq))
             (i 0))
         (tagbody
          lp
            (when (< i n)
              (funcall #'(setf svref) (car cur) v i)
              (setq cur (cdr cur))
              (setq i (1+ i))
              (go lp)))))
      ((vectorp seq)
       (let ((i 0))
         (tagbody
          lp
            (when (< i n)
              (funcall #'(setf svref) (aref seq (+ s i)) v i)
              (setq i (1+ i))
              (go lp)))))
      (t
       (let ((i 0))
         (tagbody
          lp
            (when (< i n)
              (funcall #'(setf svref) (elt seq (+ s i)) v i)
              (setq i (1+ i))
              (go lp))))))
    v))

;;; ---- COUNT, COUNT-IF, COUNT-IF-NOT ----

(defun count (item sequence &key from-end (test #'eql test-p) (test-not nil test-not-p)
                                 (start 0) end key)
  (when (and (not (%builtin-seq-p sequence)) *%sequence-dispatch-hook*)
    (when (and test-p test-not-p)
      (error "count: cannot supply both :test and :test-not"))
    (return-from count
      (funcall *%sequence-dispatch-hook* 'count
               (list* item sequence
                      (%ext-test-kwargs from-end test test-p test-not test-not-p start end key)))))
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "count" test test-p test-not test-not-p key)
    (multiple-value-bind (s e _len) (%seq-bounds sequence start end "count")
      (declare (ignore _len))
      (let ((v (%seq-slice-vec sequence s e))
            (n (- e s))
            (cnt 0))
        (if from-end
            (let ((i (1- n)))
              (tagbody
               lp-r
                 (when (>= i 0)
                   (when (%satisfies-test item (svref v i) kf tf tnf)
                     (setq cnt (1+ cnt)))
                   (setq i (1- i))
                   (go lp-r))))
            (let ((i 0))
              (tagbody
               lp
                 (when (< i n)
                   (when (%satisfies-test item (svref v i) kf tf tnf)
                     (setq cnt (1+ cnt)))
                   (setq i (1+ i))
                   (go lp)))))
        cnt))))

(defun count-if (predicate sequence &key from-end (start 0) end key)
  (when (and (not (%builtin-seq-p sequence)) *%sequence-dispatch-hook*)
    (return-from count-if
      (funcall *%sequence-dispatch-hook* 'count-if
               (list predicate sequence :from-end from-end :start start :end end :key key))))
  (let ((pf (%coerce-cl-fn predicate))
        (kf (when key (%coerce-cl-fn key))))
    (multiple-value-bind (s e _len) (%seq-bounds sequence start end "count-if")
      (declare (ignore _len))
      (let ((v (%seq-slice-vec sequence s e))
            (n (- e s))
            (cnt 0))
        (if from-end
            (let ((i (1- n)))
              (tagbody
               lp-r
                 (when (>= i 0)
                   (let* ((el (svref v i))
                          (kel (if kf (funcall kf el) el)))
                     (when (funcall pf kel)
                       (setq cnt (1+ cnt))))
                   (setq i (1- i))
                   (go lp-r))))
            (let ((i 0))
              (tagbody
               lp
                 (when (< i n)
                   (let* ((el (svref v i))
                          (kel (if kf (funcall kf el) el)))
                     (when (funcall pf kel)
                       (setq cnt (1+ cnt))))
                   (setq i (1+ i))
                   (go lp)))))
        cnt))))

(defun count-if-not (predicate sequence &key from-end (start 0) end key)
  (when (and (not (%builtin-seq-p sequence)) *%sequence-dispatch-hook*)
    (return-from count-if-not
      (funcall *%sequence-dispatch-hook* 'count-if-not
               (list predicate sequence :from-end from-end :start start :end end :key key))))
  (let ((pf (%coerce-cl-fn predicate))
        (kf (when key (%coerce-cl-fn key))))
    (multiple-value-bind (s e _len) (%seq-bounds sequence start end "count-if-not")
      (declare (ignore _len))
      (let ((v (%seq-slice-vec sequence s e))
            (n (- e s))
            (cnt 0))
        (if from-end
            (let ((i (1- n)))
              (tagbody
               lp-r
                 (when (>= i 0)
                   (let* ((el (svref v i))
                          (kel (if kf (funcall kf el) el)))
                     (unless (funcall pf kel)
                       (setq cnt (1+ cnt))))
                   (setq i (1- i))
                   (go lp-r))))
            (let ((i 0))
              (tagbody
               lp
                 (when (< i n)
                   (let* ((el (svref v i))
                          (kel (if kf (funcall kf el) el)))
                     (unless (funcall pf kel)
                       (setq cnt (1+ cnt))))
                   (setq i (1+ i))
                   (go lp)))))
        cnt))))

;;; ---- FIND, FIND-IF, FIND-IF-NOT, POSITION, POSITION-IF, POSITION-IF-NOT ----

(defun %find-pos-core (match-fn sequence s e from-end)
  (let* ((v (%seq-slice-vec sequence s e))
         (n (- e s)))
    (if from-end
        (let ((i (1- n))
              (hit nil)
              (hit-idx nil))
          (tagbody
           lp
             (when (>= i 0)
               (let ((el (svref v i)))
                 (when (funcall match-fn el)
                   (setq hit el)
                   (setq hit-idx (+ s i))
                   (go done)))
               (setq i (1- i))
               (go lp))
           done)
          (values hit hit-idx))
        (let ((i 0)
              (hit nil)
              (hit-idx nil))
          (tagbody
           lp
             (when (< i n)
               (let ((el (svref v i)))
                 (when (funcall match-fn el)
                   (setq hit el)
                   (setq hit-idx (+ s i))
                   (go done)))
               (setq i (1+ i))
               (go lp))
           done)
          (values hit hit-idx)))))

(defun find (item sequence &key from-end (test #'eql test-p) (test-not nil test-not-p)
                                (start 0) end key)
  (when (and (not (%builtin-seq-p sequence)) *%sequence-dispatch-hook*)
    (when (and test-p test-not-p)
      (error "find: cannot supply both :test and :test-not"))
    (return-from find
      (funcall *%sequence-dispatch-hook* 'find
               (list* item sequence
                      (%ext-test-kwargs from-end test test-p test-not test-not-p start end key)))))
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "find" test test-p test-not test-not-p key)
    (multiple-value-bind (s e _len) (%seq-bounds sequence start end "find")
      (declare (ignore _len))
      (nth-value 0 (%find-pos-core (lambda (el) (%satisfies-test item el kf tf tnf))
                                   sequence s e from-end)))))

(defun find-if (predicate sequence &key from-end (start 0) end key)
  (when (and (not (%builtin-seq-p sequence)) *%sequence-dispatch-hook*)
    (return-from find-if
      (funcall *%sequence-dispatch-hook* 'find-if
               (list predicate sequence :from-end from-end :start start :end end :key key))))
  (let ((pf (%coerce-cl-fn predicate))
        (kf (when key (%coerce-cl-fn key))))
    (multiple-value-bind (s e _len) (%seq-bounds sequence start end "find-if")
      (declare (ignore _len))
      (nth-value 0 (%find-pos-core (lambda (el) (funcall pf (if kf (funcall kf el) el)))
                                   sequence s e from-end)))))

(defun find-if-not (predicate sequence &key from-end (start 0) end key)
  (when (and (not (%builtin-seq-p sequence)) *%sequence-dispatch-hook*)
    (return-from find-if-not
      (funcall *%sequence-dispatch-hook* 'find-if-not
               (list predicate sequence :from-end from-end :start start :end end :key key))))
  (let ((pf (%coerce-cl-fn predicate))
        (kf (when key (%coerce-cl-fn key))))
    (multiple-value-bind (s e _len) (%seq-bounds sequence start end "find-if-not")
      (declare (ignore _len))
      (nth-value 0 (%find-pos-core (lambda (el) (not (funcall pf (if kf (funcall kf el) el))))
                                   sequence s e from-end)))))

(defun position (item sequence &key from-end (test #'eql test-p) (test-not nil test-not-p)
                                    (start 0) end key)
  (when (and (not (%builtin-seq-p sequence)) *%sequence-dispatch-hook*)
    (when (and test-p test-not-p)
      (error "position: cannot supply both :test and :test-not"))
    (return-from position
      (funcall *%sequence-dispatch-hook* 'position
               (list* item sequence
                      (%ext-test-kwargs from-end test test-p test-not test-not-p start end key)))))
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "position" test test-p test-not test-not-p key)
    (multiple-value-bind (s e _len) (%seq-bounds sequence start end "position")
      (declare (ignore _len))
      (nth-value 1 (%find-pos-core (lambda (el) (%satisfies-test item el kf tf tnf))
                                   sequence s e from-end)))))

(defun position-if (predicate sequence &key from-end (start 0) end key)
  (when (and (not (%builtin-seq-p sequence)) *%sequence-dispatch-hook*)
    (return-from position-if
      (funcall *%sequence-dispatch-hook* 'position-if
               (list predicate sequence :from-end from-end :start start :end end :key key))))
  (let ((pf (%coerce-cl-fn predicate))
        (kf (when key (%coerce-cl-fn key))))
    (multiple-value-bind (s e _len) (%seq-bounds sequence start end "position-if")
      (declare (ignore _len))
      (nth-value 1 (%find-pos-core (lambda (el) (funcall pf (if kf (funcall kf el) el)))
                                   sequence s e from-end)))))

(defun position-if-not (predicate sequence &key from-end (start 0) end key)
  (when (and (not (%builtin-seq-p sequence)) *%sequence-dispatch-hook*)
    (return-from position-if-not
      (funcall *%sequence-dispatch-hook* 'position-if-not
               (list predicate sequence :from-end from-end :start start :end end :key key))))
  (let ((pf (%coerce-cl-fn predicate))
        (kf (when key (%coerce-cl-fn key))))
    (multiple-value-bind (s e _len) (%seq-bounds sequence start end "position-if-not")
      (declare (ignore _len))
      (nth-value 1 (%find-pos-core (lambda (el) (not (funcall pf (if kf (funcall kf el) el))))
                                   sequence s e from-end)))))

;;; ---- SEARCH & MISMATCH ----

(defun %pair-match-p (e1 e2 kf tf tnf)
  (let ((k1 (if kf (funcall kf e1) e1))
        (k2 (if kf (funcall kf e2) e2)))
    (if tnf
        (not (funcall tnf k1 k2))
        (funcall tf k1 k2))))

(defun search (sequence-1 sequence-2 &key from-end (test #'eql test-p) (test-not nil test-not-p)
                                          key (start1 0) end1 (start2 0) end2)
  (when (and (or (not (%builtin-seq-p sequence-1)) (not (%builtin-seq-p sequence-2)))
             *%sequence-dispatch-hook*)
    (when (and test-p test-not-p)
      (error "search: cannot supply both :test and :test-not"))
    (let ((kw (list :from-end from-end :key key :start1 start1 :end1 end1 :start2 start2 :end2 end2)))
      (return-from search
        (funcall *%sequence-dispatch-hook* 'search
                 (list* sequence-1 sequence-2
                        (cond (test-not-p (list* :test-not test-not kw))
                              (test-p (list* :test test kw))
                              (t kw)))))))
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "search" test test-p test-not test-not-p key)
    (multiple-value-bind (s1 e1 _l1) (%seq-bounds sequence-1 start1 end1 "search")
      (declare (ignore _l1))
      (multiple-value-bind (s2 e2 _l2) (%seq-bounds sequence-2 start2 end2 "search")
        (declare (ignore _l2))
        (let* ((len1 (- e1 s1))
               (len2 (- e2 s2)))
          (cond
            ((= len1 0) (if from-end e2 s2))
            ((> len1 len2) nil)
            (t
             (let ((v1 (%seq-slice-vec sequence-1 s1 e1))
                   (v2 (%seq-slice-vec sequence-2 s2 e2))
                   (max-off (- len2 len1)))
               (labels ((matches-at (off)
                          (let ((j 0) (ok t))
                            (tagbody
                             lp
                               (when (and ok (< j len1))
                                 (unless (%pair-match-p (svref v1 j) (svref v2 (+ off j)) kf tf tnf)
                                   (setq ok nil))
                                 (setq j (1+ j))
                                 (go lp)))
                            ok)))
                 (if from-end
                     (let ((off max-off) (res nil))
                       (tagbody
                        lp
                          (when (>= off 0)
                            (when (matches-at off)
                              (setq res (+ s2 off))
                              (go done))
                            (setq off (1- off))
                            (go lp))
                        done)
                       res)
                     (let ((off 0) (res nil))
                       (tagbody
                        lp
                          (when (<= off max-off)
                            (when (matches-at off)
                              (setq res (+ s2 off))
                              (go done))
                            (setq off (1+ off))
                            (go lp))
                        done)
                       res)))))))))))

(defun mismatch (sequence-1 sequence-2 &key from-end (test #'eql test-p) (test-not nil test-not-p)
                                            key (start1 0) end1 (start2 0) end2)
  (when (and (or (not (%builtin-seq-p sequence-1)) (not (%builtin-seq-p sequence-2)))
             *%sequence-dispatch-hook*)
    (when (and test-p test-not-p)
      (error "mismatch: cannot supply both :test and :test-not"))
    (let ((kw (list :from-end from-end :key key :start1 start1 :end1 end1 :start2 start2 :end2 end2)))
      (return-from mismatch
        (funcall *%sequence-dispatch-hook* 'mismatch
                 (list* sequence-1 sequence-2
                        (cond (test-not-p (list* :test-not test-not kw))
                              (test-p (list* :test test kw))
                              (t kw)))))))
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "mismatch" test test-p test-not test-not-p key)
    (multiple-value-bind (s1 e1 _l1) (%seq-bounds sequence-1 start1 end1 "mismatch")
      (declare (ignore _l1))
      (multiple-value-bind (s2 e2 _l2) (%seq-bounds sequence-2 start2 end2 "mismatch")
        (declare (ignore _l2))
        (let* ((v1 (%seq-slice-vec sequence-1 s1 e1))
               (v2 (%seq-slice-vec sequence-2 s2 e2))
               (len1 (- e1 s1))
               (len2 (- e2 s2))
               (n (min len1 len2)))
          (if from-end
              (let ((k 1) (res nil) (hit nil))
                (tagbody
                 lp
                   (when (<= k n)
                     (unless (%pair-match-p (svref v1 (- len1 k)) (svref v2 (- len2 k)) kf tf tnf)
                       (setq res (1+ (- e1 k)))
                       (setq hit t)
                       (go done))
                     (setq k (1+ k))
                     (go lp))
                 done)
                (if hit
                    res
                    (if (= len1 len2) nil (- e1 n))))
              (let ((i 0) (res nil) (hit nil))
                (tagbody
                 lp
                   (when (< i n)
                     (unless (%pair-match-p (svref v1 i) (svref v2 i) kf tf tnf)
                       (setq res (+ s1 i))
                       (setq hit t)
                       (go done))
                     (setq i (1+ i))
                     (go lp))
                 done)
                (if hit
                    res
                    (if (= len1 len2) nil (+ s1 n))))))))))

;;; ---- REPLACE & FILL ----

(defun replace (sequence-1 sequence-2 &key (start1 0) end1 (start2 0) end2)
  (when (and (or (not (%builtin-seq-p sequence-1)) (not (%builtin-seq-p sequence-2)))
             *%sequence-dispatch-hook*)
    (return-from replace
      (funcall *%sequence-dispatch-hook* 'replace
               (list sequence-1 sequence-2 :start1 start1 :end1 end1 :start2 start2 :end2 end2))))
  (multiple-value-bind (s1 e1 _l1) (%seq-bounds sequence-1 start1 end1 "replace")
    (declare (ignore _l1))
    (multiple-value-bind (s2 e2 _l2) (%seq-bounds sequence-2 start2 end2 "replace")
      (declare (ignore _l2))
      (let* ((cnt (min (- e1 s1) (- e2 s2)))
             ;; Snapshot source slice so overlapping (eq sequence-1 sequence-2) is exact
             (src (%seq-slice-vec sequence-2 s2 (+ s2 cnt))))
        (cond
          ((listp sequence-1)
           (let ((dst (nthcdr s1 sequence-1))
                 (i 0))
             (tagbody
              lp
                (when (< i cnt)
                  (rplaca dst (svref src i))
                  (setq dst (cdr dst))
                  (setq i (1+ i))
                  (go lp)))))
          ((vectorp sequence-1)
           (let ((i 0))
             (tagbody
              lp
                (when (< i cnt)
                  (funcall #'(setf aref) (svref src i) sequence-1 (+ s1 i))
                  (setq i (1+ i))
                  (go lp)))))
          (t
           (let ((i 0))
             (tagbody
              lp
                (when (< i cnt)
                  (funcall #'(setf elt) (svref src i) sequence-1 (+ s1 i))
                  (setq i (1+ i))
                  (go lp))))))
        sequence-1))))

(defun fill (sequence item &key (start 0) end)
  (when (and (not (%builtin-seq-p sequence)) *%sequence-dispatch-hook*)
    (return-from fill
      (funcall *%sequence-dispatch-hook* 'fill
               (list sequence item :start start :end end))))
  (multiple-value-bind (s e _len) (%seq-bounds sequence start end "fill")
    (declare (ignore _len))
    (cond
      ((listp sequence)
       (let ((cur (nthcdr s sequence))
             (cnt (- e s)))
         (tagbody
          lp
            (when (> cnt 0)
              (rplaca cur item)
              (setq cur (cdr cur))
              (setq cnt (1- cnt))
              (go lp)))))
      ((vectorp sequence)
       (let ((i s))
         (tagbody
          lp
            (when (< i e)
              (funcall #'(setf aref) item sequence i)
              (setq i (1+ i))
              (go lp)))))
      (t
       (let ((i s))
         (tagbody
          lp
            (when (< i e)
              (funcall #'(setf elt) item sequence i)
              (setq i (1+ i))
              (go lp))))))
    sequence))

;;; ---- SUBSTITUTE* & NSUBSTITUTE* ----

(defun %sub-core (destructive-p newitem match-fn sequence s e from-end count-opt)
  (let* ((len (length sequence))
         (v (%seq-slice-vec sequence 0 len))
         (lim (if count-opt (max 0 count-opt) nil))
         (done-cnt 0))
    (if from-end
        (let ((i (1- e)))
          (tagbody
           lp
             (when (and (>= i s) (or (null lim) (< done-cnt lim)))
               (when (funcall match-fn (svref v i))
                 (funcall #'(setf svref) newitem v i)
                 (setq done-cnt (1+ done-cnt)))
               (setq i (1- i))
               (go lp))))
        (let ((i s))
          (tagbody
           lp
             (when (and (< i e) (or (null lim) (< done-cnt lim)))
               (when (funcall match-fn (svref v i))
                 (funcall #'(setf svref) newitem v i)
                 (setq done-cnt (1+ done-cnt)))
               (setq i (1+ i))
               (go lp)))))
    (if destructive-p
        (cond
          ((listp sequence)
           (let ((cur sequence) (i 0))
             (tagbody
              lp
                (when (< i len)
                  (rplaca cur (svref v i))
                  (setq cur (cdr cur))
                  (setq i (1+ i))
                  (go lp))))
           sequence)
          (t
           (let ((i 0))
             (tagbody
              lp
                (when (< i len)
                  (funcall #'(setf elt) (svref v i) sequence i)
                  (setq i (1+ i))
                  (go lp))))
           sequence))
        (cond
          ((listp sequence)
           (let ((acc nil) (i (1- len)))
             (tagbody
              lp
                (when (>= i 0)
                  (setq acc (cons (svref v i) acc))
                  (setq i (1- i))
                  (go lp)))
             acc))
          ((vectorp sequence)
           (let ((out (%make-like-vector sequence len))
                 (i 0))
             (tagbody
              lp
                (when (< i len)
                  (funcall #'(setf aref) (svref v i) out i)
                  (setq i (1+ i))
                  (go lp)))
             out))
          (t (%dispatch-ext-seq 'from-vector (list sequence v)))))))

(defun substitute (newitem olditem sequence &key from-end (test #'eql test-p) (test-not nil test-not-p)
                                                 (start 0) end count key)
  (when (and (not (%builtin-seq-p sequence)) *%sequence-dispatch-hook*)
    (when (and test-p test-not-p)
      (error "substitute: cannot supply both :test and :test-not"))
    (return-from substitute
      (funcall *%sequence-dispatch-hook* 'substitute
               (list* newitem olditem sequence :count count
                      (%ext-test-kwargs from-end test test-p test-not test-not-p start end key)))))
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "substitute" test test-p test-not test-not-p key)
    (multiple-value-bind (s e _len) (%seq-bounds sequence start end "substitute")
      (declare (ignore _len))
      (%sub-core nil newitem (lambda (el) (%satisfies-test olditem el kf tf tnf))
                 sequence s e from-end count))))

(defun substitute-if (newitem predicate sequence &key from-end (start 0) end count key)
  (when (and (not (%builtin-seq-p sequence)) *%sequence-dispatch-hook*)
    (return-from substitute-if
      (funcall *%sequence-dispatch-hook* 'substitute-if
               (list newitem predicate sequence :from-end from-end :start start :end end :count count :key key))))
  (let ((pf (%coerce-cl-fn predicate))
        (kf (when key (%coerce-cl-fn key))))
    (multiple-value-bind (s e _len) (%seq-bounds sequence start end "substitute-if")
      (declare (ignore _len))
      (%sub-core nil newitem (lambda (el) (funcall pf (if kf (funcall kf el) el)))
                 sequence s e from-end count))))

(defun substitute-if-not (newitem predicate sequence &key from-end (start 0) end count key)
  (when (and (not (%builtin-seq-p sequence)) *%sequence-dispatch-hook*)
    (return-from substitute-if-not
      (funcall *%sequence-dispatch-hook* 'substitute-if-not
               (list newitem predicate sequence :from-end from-end :start start :end end :count count :key key))))
  (let ((pf (%coerce-cl-fn predicate))
        (kf (when key (%coerce-cl-fn key))))
    (multiple-value-bind (s e _len) (%seq-bounds sequence start end "substitute-if-not")
      (declare (ignore _len))
      (%sub-core nil newitem (lambda (el) (not (funcall pf (if kf (funcall kf el) el))))
                 sequence s e from-end count))))

(defun nsubstitute (newitem olditem sequence &key from-end (test #'eql test-p) (test-not nil test-not-p)
                                                  (start 0) end count key)
  (when (and (not (%builtin-seq-p sequence)) *%sequence-dispatch-hook*)
    (when (and test-p test-not-p)
      (error "nsubstitute: cannot supply both :test and :test-not"))
    (return-from nsubstitute
      (funcall *%sequence-dispatch-hook* 'nsubstitute
               (list* newitem olditem sequence :count count
                      (%ext-test-kwargs from-end test test-p test-not test-not-p start end key)))))
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "nsubstitute" test test-p test-not test-not-p key)
    (multiple-value-bind (s e _len) (%seq-bounds sequence start end "nsubstitute")
      (declare (ignore _len))
      (%sub-core t newitem (lambda (el) (%satisfies-test olditem el kf tf tnf))
                 sequence s e from-end count))))

(defun nsubstitute-if (newitem predicate sequence &key from-end (start 0) end count key)
  (when (and (not (%builtin-seq-p sequence)) *%sequence-dispatch-hook*)
    (return-from nsubstitute-if
      (funcall *%sequence-dispatch-hook* 'nsubstitute-if
               (list newitem predicate sequence :from-end from-end :start start :end end :count count :key key))))
  (let ((pf (%coerce-cl-fn predicate))
        (kf (when key (%coerce-cl-fn key))))
    (multiple-value-bind (s e _len) (%seq-bounds sequence start end "nsubstitute-if")
      (declare (ignore _len))
      (%sub-core t newitem (lambda (el) (funcall pf (if kf (funcall kf el) el)))
                 sequence s e from-end count))))

(defun nsubstitute-if-not (newitem predicate sequence &key from-end (start 0) end count key)
  (when (and (not (%builtin-seq-p sequence)) *%sequence-dispatch-hook*)
    (return-from nsubstitute-if-not
      (funcall *%sequence-dispatch-hook* 'nsubstitute-if-not
               (list newitem predicate sequence :from-end from-end :start start :end end :count count :key key))))
  (let ((pf (%coerce-cl-fn predicate))
        (kf (when key (%coerce-cl-fn key))))
    (multiple-value-bind (s e _len) (%seq-bounds sequence start end "nsubstitute-if-not")
      (declare (ignore _len))
      (%sub-core t newitem (lambda (el) (not (funcall pf (if kf (funcall kf el) el))))
                 sequence s e from-end count))))

;;; ---- REMOVE*, DELETE*, REMOVE-DUPLICATES, DELETE-DUPLICATES ----

(defun %rem-core (match-fn sequence s e from-end count-opt)
  (let* ((len (length sequence))
         (v (%seq-slice-vec sequence 0 len))
         (drop (make-array len :initial-element nil))
         (lim (if count-opt (max 0 count-opt) nil))
         (done-cnt 0))
    (if from-end
        (let ((i (1- e)))
          (tagbody
           lp
             (when (and (>= i s) (or (null lim) (< done-cnt lim)))
               (when (funcall match-fn (svref v i))
                 (funcall #'(setf svref) t drop i)
                 (setq done-cnt (1+ done-cnt)))
               (setq i (1- i))
               (go lp))))
        (let ((i s))
          (tagbody
           lp
             (when (and (< i e) (or (null lim) (< done-cnt lim)))
               (when (funcall match-fn (svref v i))
                 (funcall #'(setf svref) t drop i)
                 (setq done-cnt (1+ done-cnt)))
               (setq i (1+ i))
               (go lp)))))
    (let ((kept nil)
          (i (1- len)))
      (tagbody
       lp
         (when (>= i 0)
           (unless (svref drop i)
             (setq kept (cons (svref v i) kept)))
           (setq i (1- i))
           (go lp)))
      (%list->like-seq sequence kept))))

(defun %del-core (match-fn sequence s e from-end count-opt)
  (let ((res (%rem-core match-fn sequence s e from-end count-opt)))
    (if (and (arrayp sequence) (array-has-fill-pointer-p sequence))
        (let ((n (length res))
              (i 0))
          (tagbody
           lp
             (when (< i n)
               (funcall #'(setf aref) (aref res i) sequence i)
               (setq i (1+ i))
               (go lp)))
          (funcall #'(setf fill-pointer) n sequence)
          sequence)
        res)))

(defun remove (item sequence &key from-end (test #'eql test-p) (test-not nil test-not-p)
                                  (start 0) end count key)
  (when (and (not (%builtin-seq-p sequence)) *%sequence-dispatch-hook*)
    (when (and test-p test-not-p)
      (error "remove: cannot supply both :test and :test-not"))
    (return-from remove
      (funcall *%sequence-dispatch-hook* 'remove
               (list* item sequence :count count
                      (%ext-test-kwargs from-end test test-p test-not test-not-p start end key)))))
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "remove" test test-p test-not test-not-p key)
    (multiple-value-bind (s e _len) (%seq-bounds sequence start end "remove")
      (declare (ignore _len))
      (%rem-core (lambda (el) (%satisfies-test item el kf tf tnf))
                 sequence s e from-end count))))

(defun remove-if (predicate sequence &key from-end (start 0) end count key)
  (when (and (not (%builtin-seq-p sequence)) *%sequence-dispatch-hook*)
    (return-from remove-if
      (funcall *%sequence-dispatch-hook* 'remove-if
               (list predicate sequence :from-end from-end :start start :end end :count count :key key))))
  (let ((pf (%coerce-cl-fn predicate))
        (kf (when key (%coerce-cl-fn key))))
    (multiple-value-bind (s e _len) (%seq-bounds sequence start end "remove-if")
      (declare (ignore _len))
      (%rem-core (lambda (el) (funcall pf (if kf (funcall kf el) el)))
                 sequence s e from-end count))))

(defun remove-if-not (predicate sequence &key from-end (start 0) end count key)
  (when (and (not (%builtin-seq-p sequence)) *%sequence-dispatch-hook*)
    (return-from remove-if-not
      (funcall *%sequence-dispatch-hook* 'remove-if-not
               (list predicate sequence :from-end from-end :start start :end end :count count :key key))))
  (let ((pf (%coerce-cl-fn predicate))
        (kf (when key (%coerce-cl-fn key))))
    (multiple-value-bind (s e _len) (%seq-bounds sequence start end "remove-if-not")
      (declare (ignore _len))
      (%rem-core (lambda (el) (not (funcall pf (if kf (funcall kf el) el))))
                 sequence s e from-end count))))

(defun delete (item sequence &key from-end (test #'eql test-p) (test-not nil test-not-p)
                                  (start 0) end count key)
  (when (and (not (%builtin-seq-p sequence)) *%sequence-dispatch-hook*)
    (when (and test-p test-not-p)
      (error "delete: cannot supply both :test and :test-not"))
    (return-from delete
      (funcall *%sequence-dispatch-hook* 'delete
               (list* item sequence :count count
                      (%ext-test-kwargs from-end test test-p test-not test-not-p start end key)))))
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "delete" test test-p test-not test-not-p key)
    (multiple-value-bind (s e _len) (%seq-bounds sequence start end "delete")
      (declare (ignore _len))
      (%del-core (lambda (el) (%satisfies-test item el kf tf tnf))
                 sequence s e from-end count))))

(defun delete-if (predicate sequence &key from-end (start 0) end count key)
  (when (and (not (%builtin-seq-p sequence)) *%sequence-dispatch-hook*)
    (return-from delete-if
      (funcall *%sequence-dispatch-hook* 'delete-if
               (list predicate sequence :from-end from-end :start start :end end :count count :key key))))
  (let ((pf (%coerce-cl-fn predicate))
        (kf (when key (%coerce-cl-fn key))))
    (multiple-value-bind (s e _len) (%seq-bounds sequence start end "delete-if")
      (declare (ignore _len))
      (%del-core (lambda (el) (funcall pf (if kf (funcall kf el) el)))
                 sequence s e from-end count))))

(defun delete-if-not (predicate sequence &key from-end (start 0) end count key)
  (when (and (not (%builtin-seq-p sequence)) *%sequence-dispatch-hook*)
    (return-from delete-if-not
      (funcall *%sequence-dispatch-hook* 'delete-if-not
               (list predicate sequence :from-end from-end :start start :end end :count count :key key))))
  (let ((pf (%coerce-cl-fn predicate))
        (kf (when key (%coerce-cl-fn key))))
    (multiple-value-bind (s e _len) (%seq-bounds sequence start end "delete-if-not")
      (declare (ignore _len))
      (%del-core (lambda (el) (not (funcall pf (if kf (funcall kf el) el))))
                 sequence s e from-end count))))

(defun remove-duplicates (sequence &key from-end (test #'eql test-p) (test-not nil test-not-p)
                                        (start 0) end key)
  (when (and (not (%builtin-seq-p sequence)) *%sequence-dispatch-hook*)
    (when (and test-p test-not-p)
      (error "remove-duplicates: cannot supply both :test and :test-not"))
    (return-from remove-duplicates
      (funcall *%sequence-dispatch-hook* 'remove-duplicates
               (cons sequence
                     (%ext-test-kwargs from-end test test-p test-not test-not-p start end key)))))
  (multiple-value-bind (kf tf tnf)
      (%resolve-test-args "remove-duplicates" test test-p test-not test-not-p key)
    (multiple-value-bind (s e len) (%seq-bounds sequence start end "remove-duplicates")
      (let* ((v (%seq-slice-vec sequence 0 len))
             (drop (make-array len :initial-element nil))
             (ht-test (and (not tnf)
                           (> (- e s) 32)
                           (cond
                             ((eq tf #'eq) 'eq)
                             ((eq tf #'eql) 'eql)
                             ((eq tf #'equal) 'equal)
                             ((eq tf #'equalp) 'equalp)
                             (t nil)))))
        (cond
          (ht-test
           (let ((ht (make-hash-table :test ht-test :size (- e s)))
                 (miss (cons nil nil))
                 (setf-gethash #'(setf gethash)))
             (if from-end
                 (let ((i s))
                   (tagbody
                    lp-ht-fe
                      (when (< i e)
                        (let ((ki (if kf (funcall kf (svref v i)) (svref v i))))
                          (if (eq (gethash ki ht miss) miss)
                              (funcall setf-gethash t ki ht)
                              (funcall #'(setf svref) t drop i)))
                        (setq i (1+ i))
                        (go lp-ht-fe))))
                 (let ((i (1- e)))
                   (tagbody
                    lp-ht-be
                      (when (>= i s)
                        (let ((ki (if kf (funcall kf (svref v i)) (svref v i))))
                          (if (eq (gethash ki ht miss) miss)
                              (funcall setf-gethash t ki ht)
                              (funcall #'(setf svref) t drop i)))
                        (setq i (1- i))
                        (go lp-ht-be)))))))
          (from-end
            ;; Keep first occurrence in [s, e)
            (let ((i s))
              (tagbody
               lp-i
                 (when (< i e)
                   (unless (svref drop i)
                     (let ((ki (if kf (funcall kf (svref v i)) (svref v i)))
                           (j (1+ i)))
                       (tagbody
                        lp-j
                          (when (< j e)
                            (unless (svref drop j)
                              (let ((kj (if kf (funcall kf (svref v j)) (svref v j))))
                                (when (if tnf (not (funcall tnf ki kj)) (funcall tf ki kj))
                                  (funcall #'(setf svref) t drop j))))
                            (setq j (1+ j))
                            (go lp-j)))))
                   (setq i (1+ i))
                   (go lp-i)))))
          (t
            ;; Keep last occurrence in [s, e): drop i if matching j > i exists in [s, e)
            (let ((i s))
              (tagbody
               lp-i
                 (when (< i e)
                   (let ((ki (if kf (funcall kf (svref v i)) (svref v i)))
                         (j (1+ i))
                         (dup nil))
                     (tagbody
                      lp-j
                        (when (and (not dup) (< j e))
                          (let ((kj (if kf (funcall kf (svref v j)) (svref v j))))
                            (when (if tnf (not (funcall tnf ki kj)) (funcall tf ki kj))
                              (setq dup t)))
                          (setq j (1+ j))
                          (go lp-j)))
                     (when dup
                       (funcall #'(setf svref) t drop i)))
                   (setq i (1+ i))
                   (go lp-i))))))
        (let ((kept nil)
              (i (1- len)))
          (tagbody
           lp
             (when (>= i 0)
               (unless (svref drop i)
                 (setq kept (cons (svref v i) kept)))
               (setq i (1- i))
               (go lp)))
          (%list->like-seq sequence kept))))))

(defun delete-duplicates (sequence &key from-end (test #'eql test-p) (test-not nil test-not-p)
                                        (start 0) end key)
  (when (and (not (%builtin-seq-p sequence)) *%sequence-dispatch-hook*)
    (when (and test-p test-not-p)
      (error "delete-duplicates: cannot supply both :test and :test-not"))
    (return-from delete-duplicates
      (funcall *%sequence-dispatch-hook* 'delete-duplicates
               (cons sequence
                     (%ext-test-kwargs from-end test test-p test-not test-not-p start end key)))))
  (when (and test-p test-not-p)
    (error "delete-duplicates: cannot supply both :test and :test-not"))
  (let ((res (if test-not-p
                 (remove-duplicates sequence :from-end from-end
                                    :test-not test-not
                                    :start start :end end :key key)
                 (remove-duplicates sequence :from-end from-end
                                    :test (if test-p test #'eql)
                                    :start start :end end :key key))))
    (if (and (arrayp sequence) (array-has-fill-pointer-p sequence))
        (let ((n (length res))
              (i 0))
          (tagbody
           lp
             (when (< i n)
               (funcall #'(setf aref) (aref res i) sequence i)
               (setq i (1+ i))
               (go lp)))
          (funcall #'(setf fill-pointer) n sequence)
          sequence)
        res)))

;;; ---- SORT, STABLE-SORT, MERGE (O(n log n) Stable Merge Sort) ----

(defun %merge-sorted-lists (l1 l2 pred kf)
  (let ((head (cons nil nil))
        (tail nil))
    (setq tail head)
    (tagbody
     lp
       (cond
         ((null l1) (rplacd tail l2) (go done))
         ((null l2) (rplacd tail l1) (go done))
         (t
          (let* ((a (car l1))
                 (b (car l2))
                 (ka (if kf (funcall kf a) a))
                 (kb (if kf (funcall kf b) b)))
            ;; Stable: pick from l1 unless kb < ka
            (if (funcall pred kb ka)
                (progn
                  (rplacd tail l2)
                  (setq tail l2)
                  (setq l2 (cdr l2)))
                (progn
                  (rplacd tail l1)
                  (setq tail l1)
                  (setq l1 (cdr l1))))
            (go lp))))
     done)
    (cdr head)))

(defun %stable-sort-list (lst pred kf)
  (labels ((split-merge (xs n)
             (cond
               ((<= n 0) nil)
               ((= n 1) (let ((cell xs)) (rplacd cell nil) cell))
               (t
                (let* ((half (truncate n 2))
                       (mid-prev (nthcdr (1- half) xs))
                       (right (cdr mid-prev)))
                  (rplacd mid-prev nil)
                  (%merge-sorted-lists (split-merge xs half)
                                       (split-merge right (- n half))
                                       pred kf))))))
    (if (null lst)
        nil
        (split-merge lst (%proper-list-length lst "sort")))))

(defun stable-sort (sequence predicate &key key)
  (let ((pred (%coerce-cl-fn predicate))
        (kf (when key (%coerce-cl-fn key))))
    (cond
      ((null sequence) nil)
      ((consp sequence)
       (%stable-sort-list sequence pred kf))
      ((vectorp sequence)
       (let* ((n (length sequence))
              (xs (%seq->list sequence 0 n))
              (sorted (%stable-sort-list xs pred kf))
              (cur sorted)
              (i 0))
         (tagbody
          lp
            (when (< i n)
              (funcall #'(setf aref) (car cur) sequence i)
              (setq cur (cdr cur))
              (setq i (1+ i))
              (go lp)))
         sequence))
      (t (%dispatch-ext-seq 'stable-sort (list sequence predicate key))))))

(defun sort (sequence predicate &key key)
  (if (and (not (%builtin-seq-p sequence)) *%sequence-dispatch-hook*)
      (funcall *%sequence-dispatch-hook* 'sort (list sequence predicate :key key))
      (stable-sort sequence predicate :key key)))

(defun merge (result-type sequence-1 sequence-2 predicate &key key)
  (when (and *%sequence-dispatch-hook*
             (or (not (%builtin-seq-p sequence-1))
                 (not (%builtin-seq-p sequence-2))
                 (eq (%parse-result-seq-type result-type nil) :ext)))
    (return-from merge
      (funcall *%sequence-dispatch-hook* 'merge
               (list result-type sequence-1 sequence-2 predicate :key key))))
  (let* ((pred (%coerce-cl-fn predicate))
         (kf (when key (%coerce-cl-fn key)))
         (l1 (%seq->list sequence-1 0 (length sequence-1)))
         (l2 (%seq->list sequence-2 0 (length sequence-2)))
         (merged (%merge-sorted-lists l1 l2 pred kf)))
    (%fill-seq-from-list result-type merged)))

;;; ---- Quantifiers: EVERY, SOME, NOTEVERY, NOTANY ----

(defun every (predicate first-sequence &rest more-sequences)
  (when (and *%sequence-dispatch-hook*
             (%any-nonbuiltin-seq-p (cons first-sequence more-sequences)))
    (return-from every
      (funcall *%sequence-dispatch-hook* 'every
               (list* predicate first-sequence more-sequences))))
  (let* ((fn (%coerce-cl-fn predicate))
         (cursors (mapcar #'%make-seq-cursor (cons first-sequence more-sequences)))
         (min-len (%cursor-len (car cursors)))
         (i 0)
         (ok t))
    (dolist (c (cdr cursors))
      (let ((cl (%cursor-len c)))
        (when (< cl min-len)
          (setq min-len cl))))
    (tagbody
     lp
       (when (and ok (< i min-len))
         (unless (apply fn (mapcar #'%cursor-next cursors))
           (setq ok nil))
         (setq i (1+ i))
         (go lp)))
    ok))

(defun some (predicate first-sequence &rest more-sequences)
  (when (and *%sequence-dispatch-hook*
             (%any-nonbuiltin-seq-p (cons first-sequence more-sequences)))
    (return-from some
      (funcall *%sequence-dispatch-hook* 'some
               (list* predicate first-sequence more-sequences))))
  (let* ((fn (%coerce-cl-fn predicate))
         (cursors (mapcar #'%make-seq-cursor (cons first-sequence more-sequences)))
         (min-len (%cursor-len (car cursors)))
         (i 0)
         (hit nil))
    (dolist (c (cdr cursors))
      (let ((cl (%cursor-len c)))
        (when (< cl min-len)
          (setq min-len cl))))
    (tagbody
     lp
       (when (and (null hit) (< i min-len))
         (let ((res (apply fn (mapcar #'%cursor-next cursors))))
           (when res
             (setq hit res)))
         (setq i (1+ i))
         (go lp)))
    hit))

(defun notevery (predicate first-sequence &rest more-sequences)
  (if (and *%sequence-dispatch-hook*
           (%any-nonbuiltin-seq-p (cons first-sequence more-sequences)))
      (funcall *%sequence-dispatch-hook* 'notevery
               (list* predicate first-sequence more-sequences))
      (not (apply #'every predicate first-sequence more-sequences))))

(defun notany (predicate first-sequence &rest more-sequences)
  (if (and *%sequence-dispatch-hook*
           (%any-nonbuiltin-seq-p (cons first-sequence more-sequences)))
      (funcall *%sequence-dispatch-hook* 'notany
               (list* predicate first-sequence more-sequences))
      (not (apply #'some predicate first-sequence more-sequences))))

;;; ---- Register Chapter 17 Functions in *%fdef-alist* ----

(unless (cl::%ctrl-compiled-runtime-p)
  (setq *%fdef-alist*
        (list* (cons 'elt #'elt)
               (cons '(setf elt) #'(setf elt))
               (cons 'subseq #'subseq)
               (cons 'copy-seq #'copy-seq)
               (cons 'length #'length)
               (cons 'reverse #'reverse)
               (cons 'nreverse #'nreverse)
               (cons 'make-sequence #'make-sequence)
               (cons 'concatenate #'concatenate)
               (cons 'map #'map)
               (cons 'map-into #'map-into)
               (cons 'reduce #'reduce)
               (cons 'count #'count)
               (cons 'count-if #'count-if)
               (cons 'count-if-not #'count-if-not)
               (cons 'find #'find)
               (cons 'find-if #'find-if)
               (cons 'find-if-not #'find-if-not)
               (cons 'position #'position)
               (cons 'position-if #'position-if)
               (cons 'position-if-not #'position-if-not)
               (cons 'search #'search)
               (cons 'mismatch #'mismatch)
               (cons 'replace #'replace)
               (cons 'substitute #'substitute)
               (cons 'substitute-if #'substitute-if)
               (cons 'substitute-if-not #'substitute-if-not)
               (cons 'nsubstitute #'nsubstitute)
               (cons 'nsubstitute-if #'nsubstitute-if)
               (cons 'nsubstitute-if-not #'nsubstitute-if-not)
               (cons 'remove #'remove)
               (cons 'remove-if #'remove-if)
               (cons 'remove-if-not #'remove-if-not)
               (cons 'delete #'delete)
               (cons 'delete-if #'delete-if)
               (cons 'delete-if-not #'delete-if-not)
               (cons 'remove-duplicates #'remove-duplicates)
               (cons 'delete-duplicates #'delete-duplicates)
               (cons 'sort #'sort)
               (cons 'stable-sort #'stable-sort)
               (cons 'merge #'merge)
               (cons 'fill #'fill)
               (cons 'every #'every)
               (cons 'some #'some)
               (cons 'notevery #'notevery)
               (cons 'notany #'notany)
               *%fdef-alist*)))

(in-package "COMMON-LISP-USER")
