;;;; ANSI Common Lisp Chapter 15: Arrays & Bit-Vectors (M15).
;;;; Loaded after conses.lisp.
;;;; Keep this file 100% eval-free (no EVAL, LOAD, COMPILE, MACROEXPAND, READ).

(in-package "COMMON-LISP")

;;; ---- Standard Array Limit Constants (CLHS §15.2, R10) ----

(defconstant array-rank-limit 64)
(defconstant array-dimension-limit most-positive-fixnum)
(defconstant array-total-size-limit most-positive-fixnum)

;;; ---- Runtime Mode Detection & Captured Primitives ----

(defun %compiled-runtime-p ()
  (compiled-function-p (lambda () nil)))

(defvar *%prim-setf-svref-fn* #'(setf svref))
(defvar *%prim-aref-fn* (if (%compiled-runtime-p) #'aref nil))
(defvar *%prim-setf-gethash-fn* #'(setf gethash))

(defun %prim-arrayp (x) (arrayp x))
(defun %prim-vectorp (x) (vectorp x))
(defun %prim-bit-vector-p (x) (bit-vector-p x))
(defun %prim-stringp (x) (stringp x))
(defun %prim-char (s i) (char s i))
(defun %prim-svref (v i) (svref v i))
(defun %prim-length (x) (length x))
(defun %prim-aref-1 (arr i) (aref arr i))
(defun %prim-array-dimensions (arr) (array-dimensions arr))
(defun %prim-array-rank (arr) (array-rank arr))
(defun %prim-array-total-size (arr) (array-total-size arr))

(defun %prim-make-array-1d (size elem-type has-ie init-elem)
  (if has-ie
      (make-array size :element-type elem-type :initial-element init-elem)
      (make-array size :element-type elem-type)))

(defun %prim-make-array-1d-ext (size elem-type has-ie init-elem adj-p has-fp fp-val)
  (if has-ie
      (make-array size :element-type elem-type :initial-element init-elem
                       :adjustable adj-p :fill-pointer (if has-fp fp-val nil))
      (make-array size :element-type elem-type
                       :adjustable adj-p :fill-pointer (if has-fp fp-val nil))))

(defun %prim-make-array-disp (size elem-type adj-p has-fp fp-val disp-to disp-off)
  (make-array size :element-type elem-type
                   :adjustable adj-p :fill-pointer (if has-fp fp-val nil)
                   :displaced-to disp-to :displaced-index-offset disp-off))

(defun %resolve-disp-backing (disp)
  (let ((dm (%array-meta disp)))
    (if (and dm (null (%meta-disp-to dm)))
        (%meta-backing dm)
        disp)))

(defun %prim-set-fill-pointer (arr fp) (set-fill-pointer arr fp))
(defun %prim-vector-push (val vec) (vector-push val vec))
(defun %prim-vector-push-extend (val vec ext)
  (if ext
      (vector-push-extend val vec ext)
      (vector-push-extend val vec)))
(defun %prim-vector-pop (vec) (vector-pop vec))
(defvar *%prim-adjust-array-fn*
  (if (and (%compiled-runtime-p) (fboundp '%adjust-array))
      #'%adjust-array
      nil))

(defun %prim-ht-get (key ht) (gethash key ht))

(defvar *%array-meta* nil)

;;; ---- Element Type Normalization & Upgrading ----

(defun %normalize-array-elem-type (typespec)
  (cond
    ((or (null typespec) (eq typespec 'extended-char)) nil)
    ((or (eq typespec t) (eq typespec '*)) t)
    ((eq typespec 'bit) 'bit)
    ((or (eq typespec 'character)
         (eq typespec 'base-char)
         (eq typespec 'standard-char))
     'character)
    ((or (eq typespec 'double-float) (eq typespec 'long-float))
     'double-float)
    ((consp typespec)
     (let ((hd (car typespec))
           (args (cdr typespec)))
       (cond
         ((and (eq hd 'unsigned-byte) (consp args) (null (cdr args)))
          (let ((n (car args)))
            (cond ((eql n 1) 'bit)
                  ((eql n 8) '(unsigned-byte 8))
                  (t t))))
         ((and (eq hd 'integer) (consp args) (consp (cdr args)) (null (cddr args)))
          (let ((lo (car args))
                (hi (cadr args)))
            (cond ((and (eql lo 0) (eql hi 1)) 'bit)
                  ((and (integerp lo) (integerp hi) (>= lo 0) (<= hi 255)) '(unsigned-byte 8))
                  (t t))))
         ((and (eq hd 'mod) (consp args) (null (cdr args)))
          (let ((m (car args)))
            (cond ((and (integerp m) (> m 0) (<= m 2)) 'bit)
                  ((and (integerp m) (> m 2) (<= m 256)) '(unsigned-byte 8))
                  (t t))))
         (t t))))
    (t t)))

(defun upgraded-array-element-type (typespec &optional environment)
  (if (%compiled-runtime-p)
      (upgraded-array-element-type typespec environment)
      (%normalize-array-elem-type typespec)))

(defun %default-elem-for-type (elem-type)
  (cond
    ((eq elem-type 'bit) 0)
    ((eq elem-type 'character) #\Space)
    ((eq elem-type 'double-float) 0.0d0)
    ((equal elem-type '(unsigned-byte 8)) 0)
    (t nil)))

(defun %validate-elem-for-type (val elem-type)
  (cond
    ((eq elem-type 'bit)
     (unless (or (eql val 0) (eql val 1))
       (error "array element must be a BIT (0 or 1)")))
    ((eq elem-type 'character)
     (unless (characterp val)
       (error "array element must be a CHARACTER")))
    ((eq elem-type 'double-float)
     (unless (realp val)
       (error "array element must be a real number for DOUBLE-FLOAT array")))
    ((equal elem-type '(unsigned-byte 8))
     (unless (and (integerp val) (>= val 0) (<= val 255))
       (error "array element must be (UNSIGNED-BYTE 8)"))))
  (if (eq elem-type 'double-float)
      (+ val 0.0d0)
      val))

;;; ---- Internal Representation & Metadata Helpers ----
;;;
;;; In compiled mode (ClToMid):
;;;   - Non-simple/multi-dim/specialized arrays are native ClArray objects
;;;     (backed by a 1D ClArray of total-size) with metadata in *%array-meta*:
;;;     #(backing-arr dims elem-type adjustable-p fp-box displaced-to displaced-offset)
;;;   - Simple 1D T/character/bit vectors without metadata are native ClArrays directly.
;;;
;;; In interpreted mode (ClInterp):
;;;   - Simple 1D T vectors are native VVecs.
;;;   - Complex/multi-dim/bit/adjustable/displaced/fill-pointer arrays are tagged
;;;     vectors: #(%cl-array data-vec dims elem-type adjustable-p fp-box displaced-to displaced-offset).

(defun %tagged-cl-array-p (x)
  (and (not (%compiled-runtime-p))
       ($cl-interp-tagged-array-p x)))

(defun %array-meta (arr)
  (if (%compiled-runtime-p)
      nil
      (when (%tagged-cl-array-p arr)
        arr)))

(defun %set-array-meta (arr meta)
  (declare (ignore arr))
  meta)

;; Meta layout:
;;   Compiled mode: #(backing dims elem-type adj fp-box disp-to disp-off) -> indices 0..6
;;   Interp mode:   #(%cl-array backing dims elem-type adj fp-box disp-to disp-off) -> indices 1..7
(defun %meta-backing (m) (%prim-svref m (if (%compiled-runtime-p) 0 1)))
(defun %meta-dims (m) (%prim-svref m (if (%compiled-runtime-p) 1 2)))
(defun %meta-elem-type (m) (%prim-svref m (if (%compiled-runtime-p) 2 3)))
(defun %meta-adj (m) (%prim-svref m (if (%compiled-runtime-p) 3 4)))
(defun %meta-fp-box (m) (%prim-svref m (if (%compiled-runtime-p) 4 5)))
(defun %meta-disp-to (m) (%prim-svref m (if (%compiled-runtime-p) 5 6)))
(defun %meta-disp-off (m) (%prim-svref m (if (%compiled-runtime-p) 6 7)))

(defun %set-meta-backing (m v) (funcall *%prim-setf-svref-fn* v m (if (%compiled-runtime-p) 0 1)))
(defun %set-meta-dims (m v) (funcall *%prim-setf-svref-fn* v m (if (%compiled-runtime-p) 1 2)))
(defun %set-meta-fp-box (m v) (funcall *%prim-setf-svref-fn* v m (if (%compiled-runtime-p) 4 5)))
(defun %set-meta-disp-to (m v) (funcall *%prim-setf-svref-fn* v m (if (%compiled-runtime-p) 5 6)))
(defun %set-meta-disp-off (m v) (funcall *%prim-setf-svref-fn* v m (if (%compiled-runtime-p) 6 7)))

(defun %require-array (who x)
  (declare (ignore who))
  (unless (arrayp x)
    (error 'type-error :datum x :expected-type 'array)))

;;; ---- Predicates ----

(defun arrayp (object)
  (if (%compiled-runtime-p)
      (arrayp object)
      (or (%prim-arrayp object) (%tagged-cl-array-p object))))

(defun vectorp (object)
  (if (%compiled-runtime-p)
      (vectorp object)
      (cond
        ((%tagged-cl-array-p object) (= (length (%meta-dims object)) 1))
        (t (%prim-vectorp object)))))

(defun bit-vector-p (object)
  (if (%compiled-runtime-p)
      (bit-vector-p object)
      (cond
        ((%tagged-cl-array-p object)
         (and (= (length (%meta-dims object)) 1)
              (eq (%meta-elem-type object) 'bit)))
        (t (%prim-bit-vector-p object)))))

(defun simple-vector-p (object)
  (if (%compiled-runtime-p)
      (simple-vector-p object)
      (and (vectorp object)
           (equal (array-element-type object) t)
           (not (adjustable-array-p object))
           (not (array-has-fill-pointer-p object))
           (null (nth-value 0 (array-displacement object))))))

(defun simple-bit-vector-p (object)
  (if (%compiled-runtime-p)
      (simple-bit-vector-p object)
      (and (bit-vector-p object)
           (not (adjustable-array-p object))
           (not (array-has-fill-pointer-p object))
           (null (nth-value 0 (array-displacement object))))))

(defun stringp (object)
  (if (%compiled-runtime-p)
      (stringp object)
      (or (%prim-stringp object)
          (and (%tagged-cl-array-p object)
               (= (length (%meta-dims object)) 1)
               (or (eq (%meta-elem-type object) 'character)
                   (null (%meta-elem-type object)))))))

(defun simple-string-p (object)
  (if (%compiled-runtime-p)
      (simple-string-p object)
      (and (stringp object)
           (not (array-has-fill-pointer-p object))
           (not (adjustable-array-p object))
           (null (nth-value 0 (array-displacement object))))))

;;; ---- Dimension & Metadata Queries ----

(defun array-rank (array)
  (if (%compiled-runtime-p)
      (array-rank array)
      (progn
        (%require-array "array-rank" array)
        (let ((m (%array-meta array)))
          (if m (length (%meta-dims m)) 1)))))

(defun array-dimensions (array)
  (if (%compiled-runtime-p)
      (array-dimensions array)
      (progn
        (%require-array "array-dimensions" array)
        (let ((m (%array-meta array)))
          (if m (copy-list (%meta-dims m)) (list (length array)))))))

(defun array-dimension (array axis-number)
  (if (%compiled-runtime-p)
      (array-dimension array axis-number)
      (progn
        (%require-array "array-dimension" array)
        (unless (and (integerp axis-number) (>= axis-number 0))
          (error 'type-error :datum axis-number :expected-type '(integer 0 *)))
        (let ((dims (array-dimensions array)))
          (when (>= axis-number (length dims))
            (error "array-dimension: axis out of bounds"))
          (nth axis-number dims)))))

(defun array-total-size (array)
  (if (%compiled-runtime-p)
      (array-total-size array)
      (progn
        (%require-array "array-total-size" array)
        (let ((m (%array-meta array)))
          (if m
              (let ((prod 1))
                (dolist (d (%meta-dims m) prod)
                  (setq prod (* prod d))))
              (length array))))))

(defun array-element-type (array)
  (if (%compiled-runtime-p)
      (array-element-type array)
      (progn
        (%require-array "array-element-type" array)
        (let ((m (%array-meta array)))
          (if m
              (%meta-elem-type m)
              (cond
                ((%prim-stringp array) 'character)
                ((%prim-bit-vector-p array) 'bit)
                (t t)))))))

(defun adjustable-array-p (array)
  (if (%compiled-runtime-p)
      (adjustable-array-p array)
      (progn
        (%require-array "adjustable-array-p" array)
        (let ((m (%array-meta array)))
          (if m (%meta-adj m) nil)))))

(defun array-has-fill-pointer-p (array)
  (if (%compiled-runtime-p)
      (array-has-fill-pointer-p array)
      (progn
        (%require-array "array-has-fill-pointer-p" array)
        (let ((m (%array-meta array)))
          (if m (not (null (%meta-fp-box m))) nil)))))

(defun array-displacement (array)
  (if (%compiled-runtime-p)
      (array-displacement array)
      (progn
        (%require-array "array-displacement" array)
        (let ((m (%array-meta array)))
          (if m
              (values (%meta-disp-to m) (%meta-disp-off m))
              (values nil 0))))))

(defun array-in-bounds-p (array &rest subscripts)
  (%require-array "array-in-bounds-p" array)
  (let ((dims (array-dimensions array)))
    (unless (= (length subscripts) (length dims))
      (error "array-in-bounds-p: wrong number of subscripts"))
    (let ((ok t)
          (ds dims)
          (ss subscripts))
      (tagbody
       lp
         (when (consp ds)
           (let ((d (car ds))
                 (s (car ss)))
             (unless (integerp s)
               (error 'type-error :datum s :expected-type 'integer))
             (unless (and (>= s 0) (< s d))
               (setq ok nil)))
           (setq ds (cdr ds))
           (setq ss (cdr ss))
           (go lp)))
      ok)))

(defun array-row-major-index (array &rest subscripts)
  (%require-array "array-row-major-index" array)
  (let ((dims (array-dimensions array)))
    (unless (= (length subscripts) (length dims))
      (error "array-row-major-index: wrong number of subscripts"))
    (let ((acc 0)
          (ds dims)
          (ss subscripts))
      (tagbody
       lp
         (when (consp ds)
           (let ((d (car ds))
                 (s (car ss)))
             (unless (integerp s)
               (error 'type-error :datum s :expected-type 'integer))
             (unless (and (>= s 0) (< s d))
               (error "array-row-major-index: subscript out of bounds"))
             (setq acc (+ (* acc d) s)))
           (setq ds (cdr ds))
           (setq ss (cdr ss))
           (go lp)))
      acc)))

;;; ---- Low-level Row-Major Element Access & Mutation ----

(defun %vvec-0-to-16 (xs)
  (let ((n (length xs)))
    (cond
      ((= n 0) (vector))
      ((= n 1) (vector (nth 0 xs)))
      ((= n 2) (vector (nth 0 xs) (nth 1 xs)))
      ((= n 3) (vector (nth 0 xs) (nth 1 xs) (nth 2 xs)))
      ((= n 4) (vector (nth 0 xs) (nth 1 xs) (nth 2 xs) (nth 3 xs)))
      ((= n 5) (vector (nth 0 xs) (nth 1 xs) (nth 2 xs) (nth 3 xs) (nth 4 xs)))
      ((= n 6) (vector (nth 0 xs) (nth 1 xs) (nth 2 xs) (nth 3 xs) (nth 4 xs) (nth 5 xs)))
      ((= n 7) (vector (nth 0 xs) (nth 1 xs) (nth 2 xs) (nth 3 xs) (nth 4 xs) (nth 5 xs)
                       (nth 6 xs)))
      ((= n 8) (vector (nth 0 xs) (nth 1 xs) (nth 2 xs) (nth 3 xs) (nth 4 xs) (nth 5 xs)
                       (nth 6 xs) (nth 7 xs)))
      ((= n 9) (vector (nth 0 xs) (nth 1 xs) (nth 2 xs) (nth 3 xs) (nth 4 xs) (nth 5 xs)
                       (nth 6 xs) (nth 7 xs) (nth 8 xs)))
      ((= n 10) (vector (nth 0 xs) (nth 1 xs) (nth 2 xs) (nth 3 xs) (nth 4 xs) (nth 5 xs)
                        (nth 6 xs) (nth 7 xs) (nth 8 xs) (nth 9 xs)))
      ((= n 11) (vector (nth 0 xs) (nth 1 xs) (nth 2 xs) (nth 3 xs) (nth 4 xs) (nth 5 xs)
                        (nth 6 xs) (nth 7 xs) (nth 8 xs) (nth 9 xs) (nth 10 xs)))
      ((= n 12) (vector (nth 0 xs) (nth 1 xs) (nth 2 xs) (nth 3 xs) (nth 4 xs) (nth 5 xs)
                        (nth 6 xs) (nth 7 xs) (nth 8 xs) (nth 9 xs) (nth 10 xs) (nth 11 xs)))
      ((= n 13) (vector (nth 0 xs) (nth 1 xs) (nth 2 xs) (nth 3 xs) (nth 4 xs) (nth 5 xs)
                        (nth 6 xs) (nth 7 xs) (nth 8 xs) (nth 9 xs) (nth 10 xs) (nth 11 xs)
                        (nth 12 xs)))
      ((= n 14) (vector (nth 0 xs) (nth 1 xs) (nth 2 xs) (nth 3 xs) (nth 4 xs) (nth 5 xs)
                        (nth 6 xs) (nth 7 xs) (nth 8 xs) (nth 9 xs) (nth 10 xs) (nth 11 xs)
                        (nth 12 xs) (nth 13 xs)))
      ((= n 15) (vector (nth 0 xs) (nth 1 xs) (nth 2 xs) (nth 3 xs) (nth 4 xs) (nth 5 xs)
                        (nth 6 xs) (nth 7 xs) (nth 8 xs) (nth 9 xs) (nth 10 xs) (nth 11 xs)
                        (nth 12 xs) (nth 13 xs) (nth 14 xs)))
      ((= n 16) (vector (nth 0 xs) (nth 1 xs) (nth 2 xs) (nth 3 xs) (nth 4 xs) (nth 5 xs)
                        (nth 6 xs) (nth 7 xs) (nth 8 xs) (nth 9 xs) (nth 10 xs) (nth 11 xs)
                        (nth 12 xs) (nth 13 xs) (nth 14 xs) (nth 15 xs)))
      (t (error "%vvec-0-to-16: length > 16")))))

(defun %chunk-tree-p (x)
  (and (%prim-vectorp x)
       (not (%prim-stringp x))
       (not (%prim-bit-vector-p x))
       (= (%prim-length x) 3)
       (eq (%prim-svref x 0) '%cl-chunked)))

(defun %make-chunk-tree (total def)
  (let ((leaves nil)
        (rem total))
    (tagbody
     lp
       (when (> rem 0)
         (let ((k (if (> rem 16) 16 rem))
               (xs nil)
               (i 0))
           (tagbody
            fill
              (when (< i k)
                (setq xs (cons def xs))
                (setq i (1+ i))
                (go fill)))
           (setq leaves (cons (%vvec-0-to-16 xs) leaves))
           (setq rem (- rem k)))
         (go lp)))
    (let ((nodes (nreverse leaves))
          (lvl 0))
      (tagbody
       up
         (when (> (length nodes) 1)
           (let ((parents nil)
                 (cur nodes))
             (tagbody
              grp
                (when (consp cur)
                  (let ((grp-xs nil)
                        (i 0))
                    (tagbody
                     take
                       (when (and (< i 16) (consp cur))
                         (setq grp-xs (cons (car cur) grp-xs))
                         (setq cur (cdr cur))
                         (setq i (1+ i))
                         (go take)))
                    (setq parents (cons (%vvec-0-to-16 (nreverse grp-xs)) parents)))
                  (go grp)))
             (setq nodes (nreverse parents))
             (setq lvl (1+ lvl)))
           (go up)))
      (vector '%cl-chunked lvl (car nodes)))))

(defun %chunk-read (tree idx)
  (let ((lvl (%prim-svref tree 1))
        (node (%prim-svref tree 2))
        (rem idx))
    (tagbody
     lp
       (when (> lvl 0)
         (let ((step 1) (k 0))
           (tagbody
            s
              (when (< k lvl)
                (setq step (* step 16))
                (setq k (1+ k))
                (go s)))
           (let ((q (truncate rem step)))
             (setq node (%prim-svref node q))
             (setq rem (- rem (* q step)))
             (setq lvl (1- lvl))))
         (go lp)))
    (%prim-svref node rem)))

(defun %chunk-write (tree idx val)
  (let ((lvl (%prim-svref tree 1))
        (node (%prim-svref tree 2))
        (rem idx))
    (tagbody
     lp
       (when (> lvl 0)
         (let ((step 1) (k 0))
           (tagbody
            s
              (when (< k lvl)
                (setq step (* step 16))
                (setq k (1+ k))
                (go s)))
           (let ((q (truncate rem step)))
             (setq node (%prim-svref node q))
             (setq rem (- rem (* q step)))
             (setq lvl (1- lvl))))
         (go lp)))
    (funcall *%prim-setf-svref-fn* val node rem)))

(defun %read-native-bitvec-at (bv idx)
  ;; Works in both ClToMid and ClInterp (for #*... VBitVec literals)
  (if (%compiled-runtime-p)
      (%prim-aref-1 bv idx)
      (let ((s (write-to-string bv)))
        (if (char= (%prim-char s (+ 2 idx)) #\1) 1 0))))

(defun %raw-read-1d (backing idx)
  (cond
    ((%compiled-runtime-p) (%prim-aref-1 backing idx))
    ((%prim-stringp backing) (%prim-char backing idx))
    ((%prim-bit-vector-p backing) (%read-native-bitvec-at backing idx))
    ((%chunk-tree-p backing) (%chunk-read backing idx))
    (t (%prim-svref backing idx))))

(defun %raw-write-1d (backing idx val)
  (cond
    ((%compiled-runtime-p) (funcall *%prim-setf-svref-fn* val backing idx))
    ((%prim-stringp backing) (funcall *%prim-setf-svref-fn* val backing idx))
    ((%chunk-tree-p backing) (%chunk-write backing idx val))
    (t (funcall *%prim-setf-svref-fn* val backing idx))))

(defun %prim-row-major-read (arr index)
  (let ((rk (%prim-array-rank arr)))
    (cond
      ((= rk 1) (%prim-aref-1 arr index))
      ((= rk 0) (funcall *%prim-aref-fn* arr))
      (t
       (let ((dims (%prim-array-dimensions arr))
             (rem index)
             (subs nil))
         (dolist (d (nreverse dims))
           (multiple-value-bind (q r) (truncate rem d)
             (push r subs)
             (setq rem q)))
         (apply *%prim-aref-fn* arr subs))))))

(defun row-major-aref (array index)
  (if (%compiled-runtime-p)
      (row-major-aref array index)
      (progn
        (%require-array "row-major-aref" array)
        (let ((total (array-total-size array)))
          (unless (and (integerp index) (>= index 0) (< index total))
            (error "row-major-aref: index out of bounds"))
          (let ((m (%array-meta array)))
            (if m
                (let ((disp (%meta-disp-to m)))
                  (if disp
                      (funcall #'row-major-aref disp (+ (%meta-disp-off m) index))
                      (%raw-read-1d (%meta-backing m) index)))
                (%raw-read-1d array index)))))))

(defun (setf row-major-aref) (new-element array index)
  (if (%compiled-runtime-p)
      (%set-row-major-aref array index new-element)
      (progn
        (%require-array "(setf row-major-aref)" array)
        (let ((total (array-total-size array)))
          (unless (and (integerp index) (>= index 0) (< index total))
            (error "(setf row-major-aref): index out of bounds"))
          (let* ((etype (array-element-type array))
                 (val (%validate-elem-for-type new-element etype))
                 (m (%array-meta array)))
            (if m
                (let ((disp (%meta-disp-to m)))
                  (if disp
                      (funcall #'(setf row-major-aref) val disp (+ (%meta-disp-off m) index))
                      (%raw-write-1d (%meta-backing m) index val)))
                (%raw-write-1d array index val))
            val)))))

(defun aref (array &rest subscripts)
  (%require-array "aref" array)
  (row-major-aref array (apply #'array-row-major-index array subscripts)))

(defun (setf aref) (new-element array &rest subscripts)
  (%require-array "(setf aref)" array)
  (funcall #'(setf row-major-aref)
           new-element
           array
           (apply #'array-row-major-index array subscripts)))

(defun svref (simple-vector index)
  (if (%compiled-runtime-p)
      (svref simple-vector index)
      (progn
        (unless (simple-vector-p simple-vector)
          (error 'type-error :datum simple-vector :expected-type 'simple-vector))
        (unless (and (integerp index) (>= index 0) (< index (array-total-size simple-vector)))
          (error "svref: index out of bounds"))
        (row-major-aref simple-vector index))))

(defun (setf svref) (new-element simple-vector index)
  (if (%compiled-runtime-p)
      (%set-svref simple-vector index new-element)
      (progn
        (unless (simple-vector-p simple-vector)
          (error 'type-error :datum simple-vector :expected-type 'simple-vector))
        (unless (and (integerp index) (>= index 0) (< index (array-total-size simple-vector)))
          (error "(setf svref): index out of bounds"))
        (funcall #'(setf row-major-aref) new-element simple-vector index))))

(defun bit (bit-array &rest subscripts)
  (unless (and (arrayp bit-array) (eq (array-element-type bit-array) 'bit))
    (error 'type-error :datum bit-array :expected-type '(array bit)))
  (apply #'aref bit-array subscripts))

(defun (setf bit) (new-bit bit-array &rest subscripts)
  (unless (and (arrayp bit-array) (eq (array-element-type bit-array) 'bit))
    (error 'type-error :datum bit-array :expected-type '(array bit)))
  (apply #'(setf aref) new-bit bit-array subscripts))

(defun sbit (simple-bit-array &rest subscripts)
  (unless (and (arrayp simple-bit-array)
               (eq (array-element-type simple-bit-array) 'bit)
               (not (adjustable-array-p simple-bit-array))
               (not (array-has-fill-pointer-p simple-bit-array))
               (null (nth-value 0 (array-displacement simple-bit-array))))
    (error 'type-error :datum simple-bit-array :expected-type '(simple-array bit)))
  (apply #'aref simple-bit-array subscripts))

(defun (setf sbit) (new-bit simple-bit-array &rest subscripts)
  (unless (and (arrayp simple-bit-array)
               (eq (array-element-type simple-bit-array) 'bit)
               (not (adjustable-array-p simple-bit-array))
               (not (array-has-fill-pointer-p simple-bit-array))
               (null (nth-value 0 (array-displacement simple-bit-array))))
    (error 'type-error :datum simple-bit-array :expected-type '(simple-array bit)))
  (apply #'(setf aref) new-bit simple-bit-array subscripts))

(defun char (string index)
  (if (%compiled-runtime-p)
      (char string index)
      (progn
        (unless (stringp string)
          (error 'type-error :datum string :expected-type 'string))
        (unless (and (integerp index) (>= index 0) (< index (array-total-size string)))
          (error "char: index out of bounds"))
        (row-major-aref string index))))

(defun (setf char) (new-char string index)
  (if (%compiled-runtime-p)
      (%set-char string index new-char)
      (progn
        (unless (stringp string)
          (error 'type-error :datum string :expected-type 'string))
        (unless (characterp new-char)
          (error 'type-error :datum new-char :expected-type 'character))
        (unless (and (integerp index) (>= index 0) (< index (array-total-size string)))
          (error "(setf char): index out of bounds"))
        (funcall #'(setf row-major-aref) new-char string index))))

(defun schar (simple-string index)
  (if (%compiled-runtime-p)
      (schar simple-string index)
      (progn
        (unless (simple-string-p simple-string)
          (error 'type-error :datum simple-string :expected-type 'simple-string))
        (unless (and (integerp index) (>= index 0) (< index (array-total-size simple-string)))
          (error "schar: index out of bounds"))
        (row-major-aref simple-string index))))

(defun (setf schar) (new-char simple-string index)
  (if (%compiled-runtime-p)
      (progn
        (unless (simple-string-p simple-string)
          (error 'type-error :datum simple-string :expected-type 'simple-string))
        (%set-char simple-string index new-char))
      (progn
        (unless (simple-string-p simple-string)
          (error 'type-error :datum simple-string :expected-type 'simple-string))
        (unless (characterp new-char)
          (error 'type-error :datum new-char :expected-type 'character))
        (unless (and (integerp index) (>= index 0) (< index (array-total-size simple-string)))
          (error "(setf schar): index out of bounds"))
        (funcall #'(setf row-major-aref) new-char simple-string index))))

;;; ---- MAKE-ARRAY & Initial Contents ----

(defun %arr-parse-dims (dimensions)
  (cond
    ((integerp dimensions)
     (when (or (< dimensions 0) (>= dimensions array-dimension-limit))
       (error "make-array: invalid dimension"))
     (list dimensions))
    ((null dimensions) nil)
    ((consp dimensions)
     (let ((cur dimensions)
           (acc nil)
           (rank 0))
       (tagbody
        lp
          (when (consp cur)
            (let ((d (car cur)))
              (unless (and (integerp d) (>= d 0) (< d array-dimension-limit))
                (error "make-array: invalid dimension"))
              (setq acc (cons d acc))
              (setq rank (1+ rank))
              (setq cur (cdr cur))
              (go lp))))
       (when cur
         (error "make-array: dimensions must be a proper list"))
       (when (>= rank array-rank-limit)
         (error "make-array: rank exceeds array-rank-limit"))
       (nreverse acc)))
    (t (error "make-array: invalid dimensions"))))

(defun %dims-total-size (dims)
  (let ((prod 1))
    (dolist (d dims prod)
      (setq prod (* prod d)))))

(defun %seq-items-for-init (seq)
  (cond
    ((listp seq)
     (let ((cur seq) (acc nil))
       (tagbody
        lp
          (when (consp cur)
            (setq acc (cons (car cur) acc))
            (setq cur (cdr cur))
            (go lp)))
       (when cur
         (error "make-array: :initial-contents list must be proper"))
       (nreverse acc)))
    ((vectorp seq)
     (let ((n (if (array-has-fill-pointer-p seq)
                  (fill-pointer seq)
                  (array-total-size seq)))
           (acc nil)
           (i 0))
       (tagbody
        lp
          (when (< i n)
            (setq acc (cons (aref seq i) acc))
            (setq i (1+ i))
            (go lp)))
       (nreverse acc)))
    (t (error "make-array: :initial-contents elements must be sequences"))))

(defun %fill-initial-contents (arr dims contents)
  (let ((idx 0))
    (labels ((walk (ds node)
               (if (null ds)
                   (progn
                     (funcall #'(setf row-major-aref) node arr idx)
                     (setq idx (1+ idx)))
                   (let ((d (car ds))
                         (items (%seq-items-for-init node)))
                     (unless (= (length items) d)
                       (error "make-array: :initial-contents length mismatch"))
                     (dolist (sub items)
                       (walk (cdr ds) sub))))))
      (walk dims contents))))

(defun %make-simple-vector-from-list (xs)
  (if (%compiled-runtime-p)
      (let* ((n (length xs))
             (vec (%prim-make-array-1d n t nil nil))
             (cur xs)
             (i 0))
        (tagbody
         lp
           (when (consp cur)
             (funcall *%prim-setf-svref-fn* (car cur) vec i)
             (setq cur (cdr cur))
             (setq i (1+ i))
             (go lp)))
        vec)
      (if (<= (length xs) 16)
          (%vvec-0-to-16 xs)
          (make-array (length xs) :initial-contents xs))))

(defun %alloc-backing (total elem-type has-ie init-elem)
  (let ((valid-ie (if has-ie (%validate-elem-for-type init-elem elem-type) nil)))
    (if (%compiled-runtime-p)
        (%prim-make-array-1d total elem-type has-ie valid-ie)
        ;; In ClInterp: use direct VVec up to 16 elements, or chunked VVec tree above 16
        (let ((def (if has-ie valid-ie (%default-elem-for-type elem-type))))
          (if (<= total 16)
              (let ((xs nil)
                    (i 0))
                (tagbody
                 lp
                   (when (< i total)
                     (setq xs (cons def xs))
                     (setq i (1+ i))
                     (go lp)))
                (%vvec-0-to-16 xs))
              (%make-chunk-tree total def))))))

(defun make-array (dimensions &key (element-type t)
                                   (initial-element nil initial-element-p)
                                   (initial-contents nil initial-contents-p)
                                   adjustable
                                   fill-pointer
                                   displaced-to
                                   (displaced-index-offset 0))
  (when (and initial-element-p initial-contents-p)
    (error "make-array: cannot supply both :initial-element and :initial-contents"))
  (when (and displaced-to (or initial-element-p initial-contents-p))
    (error "make-array: cannot supply :initial-element or :initial-contents with :displaced-to"))
  (if (%compiled-runtime-p)
      (cond
        (displaced-to
         (make-array dimensions
                     :element-type element-type
                     :adjustable adjustable
                     :fill-pointer fill-pointer
                     :displaced-to displaced-to
                     :displaced-index-offset displaced-index-offset))
        (initial-element-p
         (make-array dimensions
                     :element-type element-type
                     :initial-element initial-element
                     :adjustable adjustable
                     :fill-pointer fill-pointer))
        (initial-contents-p
         (make-array dimensions
                     :element-type element-type
                     :initial-contents initial-contents
                     :adjustable adjustable
                     :fill-pointer fill-pointer))
        (t
         (make-array dimensions
                     :element-type element-type
                     :adjustable adjustable
                     :fill-pointer fill-pointer)))
      ;; Interpreted ClInterp fallback
      (let* ((dims (%arr-parse-dims dimensions))
             (rank (length dims))
             (total (%dims-total-size dims))
             (etype (%normalize-array-elem-type element-type))
             (adj-p (not (null adjustable)))
             (fp-val nil)
             (has-fp nil))
        (when fill-pointer
          (unless (= rank 1)
            (error "make-array: only 1-dimensional arrays can have a fill-pointer"))
          (setq has-fp t)
          (setq fp-val (if (eq fill-pointer t) total fill-pointer))
          (unless (and (integerp fp-val) (>= fp-val 0) (<= fp-val total))
            (error "make-array: :fill-pointer out of bounds")))
        (when displaced-to
          (%require-array "make-array :displaced-to" displaced-to)
          (unless (equal (array-element-type displaced-to) etype)
            (error "make-array: :displaced-to array element-type mismatch"))
          (unless (and (integerp displaced-index-offset)
                       (>= displaced-index-offset 0)
                       (<= (+ displaced-index-offset total) (array-total-size displaced-to)))
            (error "make-array: :displaced-index-offset out of bounds")))
        (let ((simple-1d-char (and (= rank 1)
                                   (eq etype 'character)
                                   (not adj-p)
                                   (not has-fp)
                                   (null displaced-to)))
              (simple-1d-t (and (= rank 1)
                                (eq etype t)
                                (<= total 16)
                                (not adj-p)
                                (not has-fp)
                                (null displaced-to))))
          (cond
            (simple-1d-char
             (let ((str (if initial-element-p
                            (make-string total :initial-element (%validate-elem-for-type initial-element 'character))
                            (make-string total :initial-element #\Space))))
               (when initial-contents-p
                 (%fill-initial-contents str dims initial-contents))
               str))
            (simple-1d-t
             (let ((vec (%alloc-backing total t initial-element-p initial-element)))
               (when initial-contents-p
                 (%fill-initial-contents vec dims initial-contents))
               vec))
            (t
             (let* ((backing (if displaced-to
                                 nil
                                 (%alloc-backing total etype initial-element-p initial-element)))
                    (arr (vector '%cl-array backing dims etype adj-p
                                 (if has-fp (cons fp-val nil) nil)
                                 displaced-to (if displaced-to displaced-index-offset 0))))
               (when initial-contents-p
                 (%fill-initial-contents arr dims initial-contents))
               arr)))))))

(defun vector (&rest objects)
  (%make-simple-vector-from-list objects))

;;; ---- Fill-Pointer Operations ----

(defun fill-pointer (vector)
  (if (%compiled-runtime-p)
      (fill-pointer vector)
      (progn
        (%require-array "fill-pointer" vector)
        (let ((m (%array-meta vector)))
          (if (and m (%meta-fp-box m))
              (car (%meta-fp-box m))
              (error 'type-error :datum vector :expected-type '(and vector (satisfies array-has-fill-pointer-p))))))))

(defun (setf fill-pointer) (new-fp vector)
  (if (%compiled-runtime-p)
      (%set-fill-pointer vector new-fp)
      (progn
        (%require-array "(setf fill-pointer)" vector)
        (let ((m (%array-meta vector)))
          (unless (and m (%meta-fp-box m))
            (error 'type-error :datum vector :expected-type '(and vector (satisfies array-has-fill-pointer-p))))
          (let ((total (array-total-size vector)))
            (unless (and (integerp new-fp) (>= new-fp 0) (<= new-fp total))
              (error "(setf fill-pointer): fill-pointer out of bounds"))
            (rplaca (%meta-fp-box m) new-fp)
            new-fp)))))

(defun vector-push (new-element vector)
  (if (%compiled-runtime-p)
      (vector-push new-element vector)
      (progn
        (%require-array "vector-push" vector)
        (let ((m (%array-meta vector)))
          (unless (and m (%meta-fp-box m))
            (error 'type-error :datum vector :expected-type '(and vector (satisfies array-has-fill-pointer-p))))
          (let* ((fp-box (%meta-fp-box m))
                 (fp (car fp-box))
                 (total (array-total-size vector)))
            (if (>= fp total)
                nil
                (progn
                  (funcall #'(setf row-major-aref) new-element vector fp)
                  (rplaca fp-box (1+ fp))
                  fp)))))))

(defun vector-push-extend (new-element vector &optional (extension nil extension-p))
  (if (%compiled-runtime-p)
      (if extension-p
          (vector-push-extend new-element vector extension)
          (vector-push-extend new-element vector))
      (progn
        (%require-array "vector-push-extend" vector)
        (let ((m (%array-meta vector)))
          (unless (and m (%meta-fp-box m))
            (error 'type-error :datum vector :expected-type '(and vector (satisfies array-has-fill-pointer-p))))
          (let* ((fp-box (%meta-fp-box m))
                 (fp (car fp-box))
                 (total (array-total-size vector)))
            (when (>= fp total)
              (unless (%meta-adj m)
                (error "vector-push-extend: vector is not adjustable"))
              (let* ((ext (if extension-p
                              (progn
                                (unless (and (integerp extension) (> extension 0))
                                  (error "vector-push-extend: extension must be positive integer"))
                                extension)
                              (max 16 total)))
                     (new-size (+ total ext)))
                (adjust-array vector new-size)))
            (funcall #'(setf row-major-aref) new-element vector fp)
            (rplaca (%meta-fp-box (%array-meta vector)) (1+ fp))
            fp)))))

(defun vector-pop (vector)
  (if (%compiled-runtime-p)
      (vector-pop vector)
      (progn
        (%require-array "vector-pop" vector)
        (let ((m (%array-meta vector)))
          (unless (and m (%meta-fp-box m))
            (error 'type-error :datum vector :expected-type '(and vector (satisfies array-has-fill-pointer-p))))
          (let* ((fp-box (%meta-fp-box m))
                 (fp (car fp-box)))
            (when (<= fp 0)
              (error "vector-pop: fill-pointer is 0"))
            (let ((fp1 (1- fp)))
              (rplaca fp-box fp1)
              (row-major-aref vector fp1)))))))

;;; ---- ADJUST-ARRAY (CLHS §15.2) ----

(defun %copy-sub-overlapping (src-arr old-dims dst-backing new-dims)
  (labels ((new-rm-idx (subs ds acc)
             (if (null ds)
                 acc
                 (new-rm-idx (cdr subs) (cdr ds) (+ (* acc (car ds)) (car subs)))))
           (walk (ods nds acc)
             (if (null ods)
                 (let* ((subs (reverse acc))
                        (val (apply #'aref src-arr subs))
                        (didx (new-rm-idx subs new-dims 0)))
                   (%raw-write-1d dst-backing didx val))
                 (let ((lim (min (car ods) (car nds)))
                       (i 0))
                   (tagbody
                    lp
                      (when (< i lim)
                        (walk (cdr ods) (cdr nds) (cons i acc))
                        (setq i (1+ i))
                        (go lp)))))))
    (walk old-dims new-dims nil)))

(defun adjust-array (array new-dimensions &key (element-type nil element-type-p)
                                               (initial-element nil initial-element-p)
                                               (initial-contents nil initial-contents-p)
                                               (fill-pointer nil fill-pointer-p)
                                               (displaced-to nil displaced-to-p)
                                               (displaced-index-offset 0))
  (%require-array "adjust-array" array)
  (when (and initial-element-p initial-contents-p)
    (error "adjust-array: cannot supply both :initial-element and :initial-contents"))
  (when (and displaced-to displaced-to-p (or initial-element-p initial-contents-p))
    (error "adjust-array: cannot supply :initial-element or :initial-contents with :displaced-to"))
  (when element-type-p
    (unless (equal (upgraded-array-element-type element-type) (array-element-type array))
      (error "adjust-array: :element-type mismatch")))
  (if (%compiled-runtime-p)
      (%adjust-array array new-dimensions
                     initial-element-p initial-element
                     initial-contents-p initial-contents
                     fill-pointer-p fill-pointer
                     (if displaced-to-p displaced-to nil)
                     displaced-index-offset)
      (let* ((old-dims (array-dimensions array))
             (dims (%arr-parse-dims new-dimensions))
             (new-total (%dims-total-size dims))
             (old-etype (array-element-type array)))
        (unless (= (length dims) (length old-dims))
          (error "adjust-array: new-dimensions rank mismatch"))
        (let* ((m (%array-meta array))
               (has-fp (and m (not (null (%meta-fp-box m)))))
               (old-fp (if has-fp (car (%meta-fp-box m)) nil))
               (new-fp-box
                 (if fill-pointer-p
                     (cond
                       ((null fill-pointer)
                        (if has-fp
                            (progn
                              (when (> old-fp new-total)
                                (error "adjust-array: new size smaller than existing fill-pointer"))
                              (cons old-fp nil))
                            nil))
                       ((eq fill-pointer t)
                        (unless has-fp
                          (error "adjust-array: array does not have a fill-pointer"))
                        (cons new-total nil))
                       (t
                        (unless has-fp
                          (error "adjust-array: array does not have a fill-pointer"))
                        (unless (and (integerp fill-pointer) (>= fill-pointer 0) (<= fill-pointer new-total))
                          (error "adjust-array: :fill-pointer out of bounds"))
                        (cons fill-pointer nil)))
                     (if has-fp
                         (progn
                           (when (> old-fp new-total)
                             (error "adjust-array: new size smaller than existing fill-pointer"))
                           (cons old-fp nil))
                         nil))))
          (when displaced-to
            (%require-array "adjust-array :displaced-to" displaced-to)
            (unless (equal (array-element-type displaced-to) old-etype)
              (error "adjust-array: :displaced-to element-type mismatch"))
            (unless (and (integerp displaced-index-offset)
                         (>= displaced-index-offset 0)
                         (<= (+ displaced-index-offset new-total) (array-total-size displaced-to)))
              (error "adjust-array: :displaced-index-offset out of bounds")))
          (if (adjustable-array-p array)
              (if displaced-to
                  (progn
                    (%set-meta-dims m dims)
                    (%set-meta-fp-box m new-fp-box)
                    (%set-meta-disp-to m displaced-to)
                    (%set-meta-disp-off m displaced-index-offset)
                    array)
                  (let ((new-backing (%alloc-backing new-total old-etype initial-element-p initial-element)))
                    (if initial-contents-p
                        (progn
                          (%set-meta-dims m dims)
                          (%set-meta-backing m new-backing)
                          (%set-meta-fp-box m new-fp-box)
                          (%set-meta-disp-to m nil)
                          (%set-meta-disp-off m 0)
                          (%fill-initial-contents array dims initial-contents))
                        (progn
                          (%copy-sub-overlapping array old-dims new-backing dims)
                          (%set-meta-dims m dims)
                          (%set-meta-backing m new-backing)
                          (%set-meta-fp-box m new-fp-box)
                          (%set-meta-disp-to m nil)
                          (%set-meta-disp-off m 0)))
                    array))
              ;; Non-adjustable: return a fresh non-adjustable array
              (let ((fresh (make-array dims
                                       :element-type old-etype
                                       :adjustable nil
                                       :fill-pointer (if new-fp-box (car new-fp-box) nil))))
                (cond
                  (displaced-to
                   (make-array dims
                               :element-type old-etype
                               :adjustable nil
                               :fill-pointer (if new-fp-box (car new-fp-box) nil)
                               :displaced-to displaced-to
                               :displaced-index-offset displaced-index-offset))
                  (initial-contents-p
                   (%fill-initial-contents fresh dims initial-contents)
                   fresh)
                  (t
                   (when initial-element-p
                     (let ((ie (%validate-elem-for-type initial-element old-etype))
                           (i 0))
                       (tagbody
                        lp
                          (when (< i new-total)
                            (funcall #'(setf row-major-aref) ie fresh i)
                            (setq i (1+ i))
                            (go lp)))))
                   (labels ((walk (ods nds acc)
                              (if (null ods)
                                  (let ((subs (reverse acc)))
                                    (apply #'(setf aref) (apply #'aref array subs) fresh subs))
                                  (let ((lim (min (car ods) (car nds)))
                                        (i 0))
                                    (tagbody
                                     lp
                                       (when (< i lim)
                                         (walk (cdr ods) (cdr nds) (cons i acc))
                                         (setq i (1+ i))
                                         (go lp)))))))
                     (walk old-dims dims nil))
                   fresh))))))))

;;; ---- All 16 Bit-Array Boolean Operations (CLHS §15.2) ----

(defun %resolve-bit-target (bit-array1 opt-arg)
  (cond
    ((null opt-arg)
     (make-array (array-dimensions bit-array1) :element-type 'bit))
    ((eq opt-arg t)
     bit-array1)
    (t
     (unless (and (arrayp opt-arg) (eq (array-element-type opt-arg) 'bit))
       (error 'type-error :datum opt-arg :expected-type '(array bit)))
     (unless (equal (array-dimensions opt-arg) (array-dimensions bit-array1))
       (error "bit op: target dimensions do not match input dimensions"))
     opt-arg)))

(defun %bit-binop (bit-array1 bit-array2 opt-arg fn)
  (unless (and (arrayp bit-array1) (eq (array-element-type bit-array1) 'bit))
    (error 'type-error :datum bit-array1 :expected-type '(array bit)))
  (unless (and (arrayp bit-array2) (eq (array-element-type bit-array2) 'bit))
    (error 'type-error :datum bit-array2 :expected-type '(array bit)))
  (unless (equal (array-dimensions bit-array1) (array-dimensions bit-array2))
    (error "bit op: array dimensions do not match"))
  (let ((dst (%resolve-bit-target bit-array1 opt-arg))
        (n (array-total-size bit-array1))
        (i 0))
    (tagbody
     lp
       (when (< i n)
         (funcall #'(setf row-major-aref)
                  (funcall fn (row-major-aref bit-array1 i) (row-major-aref bit-array2 i))
                  dst
                  i)
         (setq i (1+ i))
         (go lp)))
    dst))

(defun bit-and (bit-array1 bit-array2 &optional opt-arg)
  (if (%compiled-runtime-p)
      (%bit-op 6 bit-array1 bit-array2 opt-arg)
      (%bit-binop bit-array1 bit-array2 opt-arg (lambda (a b) (if (and (= a 1) (= b 1)) 1 0)))))

(defun bit-ior (bit-array1 bit-array2 &optional opt-arg)
  (if (%compiled-runtime-p)
      (%bit-op 7 bit-array1 bit-array2 opt-arg)
      (%bit-binop bit-array1 bit-array2 opt-arg (lambda (a b) (if (or (= a 1) (= b 1)) 1 0)))))

(defun bit-xor (bit-array1 bit-array2 &optional opt-arg)
  (if (%compiled-runtime-p)
      (%bit-op 8 bit-array1 bit-array2 opt-arg)
      (%bit-binop bit-array1 bit-array2 opt-arg (lambda (a b) (if (/= a b) 1 0)))))

(defun bit-eqv (bit-array1 bit-array2 &optional opt-arg)
  (if (%compiled-runtime-p)
      (%bit-op 9 bit-array1 bit-array2 opt-arg)
      (%bit-binop bit-array1 bit-array2 opt-arg (lambda (a b) (if (= a b) 1 0)))))

(defun bit-nand (bit-array1 bit-array2 &optional opt-arg)
  (if (%compiled-runtime-p)
      (%bit-op 10 bit-array1 bit-array2 opt-arg)
      (%bit-binop bit-array1 bit-array2 opt-arg (lambda (a b) (if (and (= a 1) (= b 1)) 0 1)))))

(defun bit-nor (bit-array1 bit-array2 &optional opt-arg)
  (if (%compiled-runtime-p)
      (%bit-op 11 bit-array1 bit-array2 opt-arg)
      (%bit-binop bit-array1 bit-array2 opt-arg (lambda (a b) (if (or (= a 1) (= b 1)) 0 1)))))

(defun bit-andc1 (bit-array1 bit-array2 &optional opt-arg)
  (if (%compiled-runtime-p)
      (%bit-op 12 bit-array1 bit-array2 opt-arg)
      (%bit-binop bit-array1 bit-array2 opt-arg (lambda (a b) (if (and (= a 0) (= b 1)) 1 0)))))

(defun bit-andc2 (bit-array1 bit-array2 &optional opt-arg)
  (if (%compiled-runtime-p)
      (%bit-op 13 bit-array1 bit-array2 opt-arg)
      (%bit-binop bit-array1 bit-array2 opt-arg (lambda (a b) (if (and (= a 1) (= b 0)) 1 0)))))

(defun bit-orc1 (bit-array1 bit-array2 &optional opt-arg)
  (if (%compiled-runtime-p)
      (%bit-op 14 bit-array1 bit-array2 opt-arg)
      (%bit-binop bit-array1 bit-array2 opt-arg (lambda (a b) (if (or (= a 0) (= b 1)) 1 0)))))

(defun bit-orc2 (bit-array1 bit-array2 &optional opt-arg)
  (if (%compiled-runtime-p)
      (%bit-op 15 bit-array1 bit-array2 opt-arg)
      (%bit-binop bit-array1 bit-array2 opt-arg (lambda (a b) (if (or (= a 1) (= b 0)) 1 0)))))

(defun bit-not (bit-array &optional opt-arg)
  (if (%compiled-runtime-p)
      (%bit-not bit-array opt-arg)
      (progn
        (unless (and (arrayp bit-array) (eq (array-element-type bit-array) 'bit))
          (error 'type-error :datum bit-array :expected-type '(array bit)))
        (let ((dst (%resolve-bit-target bit-array opt-arg))
              (n (array-total-size bit-array))
              (i 0))
          (tagbody
           lp
             (when (< i n)
               (funcall #'(setf row-major-aref)
                        (if (= (row-major-aref bit-array i) 0) 1 0)
                        dst
                        i)
               (setq i (1+ i))
               (go lp)))
          dst))))

(setq *%array-info-hook*
      (lambda (arr)
        (when (arrayp arr)
          (list (and (not (adjustable-array-p arr))
                     (not (array-has-fill-pointer-p arr))
                     (null (nth-value 0 (array-displacement arr))))
                (array-element-type arr)
                (array-dimensions arr)))))

;;; ---- Register Chapter 15 Functions in *%fdef-alist* ----

(unless (cl::%ctrl-compiled-runtime-p)
  (setq *%fdef-alist*
        (list* (cons 'upgraded-array-element-type #'upgraded-array-element-type)
               (cons 'make-array #'make-array)
               (cons 'adjust-array #'adjust-array)
               (cons 'adjustable-array-p #'adjustable-array-p)
               (cons 'array-displacement #'array-displacement)
               (cons 'array-dimensions #'array-dimensions)
               (cons 'array-dimension #'array-dimension)
               (cons 'array-rank #'array-rank)
               (cons 'array-total-size #'array-total-size)
               (cons 'array-element-type #'array-element-type)
               (cons 'array-in-bounds-p #'array-in-bounds-p)
               (cons 'array-row-major-index #'array-row-major-index)
               (cons 'aref #'aref)
               (cons '(setf aref) #'(setf aref))
               (cons 'svref #'svref)
               (cons '(setf svref) #'(setf svref))
               (cons 'row-major-aref #'row-major-aref)
               (cons '(setf row-major-aref) #'(setf row-major-aref))
               (cons 'fill-pointer #'fill-pointer)
               (cons '(setf fill-pointer) #'(setf fill-pointer))
               (cons 'array-has-fill-pointer-p #'array-has-fill-pointer-p)
               (cons 'vector #'vector)
               (cons 'vector-pop #'vector-pop)
               (cons 'vector-push #'vector-push)
               (cons 'vector-push-extend #'vector-push-extend)
               (cons 'simple-vector-p #'simple-vector-p)
               (cons 'vectorp #'vectorp)
               (cons 'arrayp #'arrayp)
               (cons 'bit-vector-p #'bit-vector-p)
               (cons 'simple-bit-vector-p #'simple-bit-vector-p)
               (cons 'stringp #'stringp)
               (cons 'simple-string-p #'simple-string-p)
               (cons 'bit #'bit)
               (cons '(setf bit) #'(setf bit))
               (cons 'sbit #'sbit)
               (cons '(setf sbit) #'(setf sbit))
               (cons 'char #'char)
               (cons '(setf char) #'(setf char))
               (cons 'schar #'schar)
               (cons '(setf schar) #'(setf schar))
               (cons 'bit-and #'bit-and)
               (cons 'bit-ior #'bit-ior)
               (cons 'bit-xor #'bit-xor)
               (cons 'bit-eqv #'bit-eqv)
               (cons 'bit-nand #'bit-nand)
               (cons 'bit-nor #'bit-nor)
               (cons 'bit-andc1 #'bit-andc1)
               (cons 'bit-andc2 #'bit-andc2)
               (cons 'bit-orc1 #'bit-orc1)
               (cons 'bit-orc2 #'bit-orc2)
               (cons 'bit-not #'bit-not)
               *%fdef-alist*)))

(in-package "COMMON-LISP-USER")
