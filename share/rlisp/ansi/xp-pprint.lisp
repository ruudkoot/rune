;;;; ANSI Common Lisp Chapter 22.1-22.2: Printer & Waters XP Pretty Printer (M23).
;;;; Loaded after streams.lisp (and compatible with clos.lisp / conditions.lisp).
;;;; Keep this file 100% pure (no runtime evaluator or reader calls).

(in-package "COMMON-LISP")

;;; ---- Runtime Mode Detection & Primitive Captures ----

(defun %xp-compiled-runtime-p ()
  (compiled-function-p (lambda () nil)))

(defvar *%xp-prev-prin1-to-string* (fdefinition 'prin1-to-string))
(defvar *%xp-prev-write-to-string* (fdefinition 'write-to-string))
(defun %xp-prim-prin1-to-string (x) (funcall *%xp-prev-prin1-to-string* x))
(defun %xp-prim-write-to-string (x) (funcall *%xp-prev-write-to-string* x))
(defun %xp-prim-symbol-package (s)
  (if (%xp-compiled-runtime-p)
      (symbol-package s)
      nil))
(defun %xp-prim-sxhash (x)
  (if (%xp-compiled-runtime-p)
      (sxhash x)
      0))

(defvar *%xp-prev-streamp* (fdefinition 'streamp))
(defvar *%xp-prev-output-stream-p* (fdefinition 'output-stream-p))
(defvar *%xp-prev-open-stream-p* (fdefinition 'open-stream-p))
(defvar *%xp-prev-stream-element-type* (fdefinition 'stream-element-type))
(defvar *%xp-prev-get-output-stream-string* (fdefinition 'get-output-stream-string))
(defvar *%xp-prev-write-char* (fdefinition 'write-char))
(defvar *%xp-prev-write-string* (fdefinition 'write-string))
(defvar *%xp-prev-write-line* (fdefinition 'write-line))
(defvar *%xp-prev-terpri* (fdefinition 'terpri))
(defvar *%xp-prev-fresh-line* (fdefinition 'fresh-line))
(defvar *%xp-prev-finish-output* (fdefinition 'finish-output))
(defvar *%xp-prev-force-output* (fdefinition 'force-output))
(defvar *%xp-prev-clear-output* (fdefinition 'clear-output))
(defvar *%xp-prev-print-not-readable-object*
  (if (cl::%ctrl-compiled-runtime-p)
      nil
      (when (fboundp 'print-not-readable-object)
        (fdefinition 'print-not-readable-object))))

(declaim (notinline
           streamp output-stream-p open-stream-p stream-element-type
           get-output-stream-string
           write-char write-string write-line terpri fresh-line
           finish-output force-output clear-output
           write prin1 princ print pprint
           write-to-string prin1-to-string princ-to-string
           pprint-newline pprint-indent pprint-tab
           pprint-fill pprint-linear pprint-tabular
           copy-pprint-dispatch pprint-dispatch set-pprint-dispatch
           print-not-readable-object))

;;; ---- Integration Hooks (CLOS / Conditions / Format) ----

(defvar *%clos-print-object-hook* nil)
(defvar *%clos-instance-p-hook* nil)
(defvar *%print-not-readable-hook* nil)
(defvar *%print-not-readable-obj-hook* nil)
(defvar *%last-pnr-object* nil)

;;; ---- Chapter 22 Printer Control Variables (CLHS §22.4) ----

(defvar *print-array* t)
(defvar *print-base* 10)
(defvar *print-case* :upcase)
(defvar *print-circle* nil)
(defvar *print-escape* t)
(defvar *print-gensym* t)
(defvar *print-length* nil)
(defvar *print-level* nil)
(defvar *print-lines* nil)
(defvar *print-miser-width* nil)
(defvar *%xp-initialized* t)

(defun %xp-ensure-init ()
  (unless *%xp-initialized*
    (cl::%ensure-subsys 4)))

(defvar *print-pprint-dispatch* nil)
(defvar *print-pretty* t)
(defvar *print-radix* nil)
(defvar *print-readably* nil)
(defvar *print-right-margin* nil)

;;; Reader specials referenced by WITH-STANDARD-IO-SYNTAX
(defvar *read-base* 10)
(defvar *read-default-float-format* 'single-float)
(defvar *read-eval* t)
(defvar *read-suppress* nil)

;;; Internal dynamic printer state
(defvar *%xp-depth* 0)
(defvar *%circle-active* nil)
(defvar *%circle-scanning* nil)
(defvar *%circle-scan-seen* nil)
(defvar *%circle-table* nil)
(defvar *%circle-counter* 0)
(defvar *%circle-just-started* nil)

;;; ---- Type / Condition Helpers ----

(defun %xp-type-error (datum expected)
  (if (fboundp 'make-condition)
      (error (funcall (fdefinition 'make-condition)
                      'type-error :datum datum :expected-type expected))
      (progn datum expected (error "type-error"))))

(defun %signal-print-not-readable (object)
  (setq *%last-pnr-object* object)
  (cond
    (*%print-not-readable-hook*
     (funcall *%print-not-readable-hook* object))
    ((fboundp 'make-condition)
     (error (funcall (fdefinition 'make-condition)
                     'print-not-readable :object object)))
    (t
     (error 'print-not-readable))))

(defun print-not-readable-object (condition)
  (cond
    (*%print-not-readable-obj-hook*
     (funcall *%print-not-readable-obj-hook* condition))
    (*%xp-prev-print-not-readable-object*
     (funcall *%xp-prev-print-not-readable-object* condition))
    ((and (cl::%ctrl-compiled-runtime-p) (not cl::*%cond-initialized*))
     (cl::%cond-ensure-init)
     (print-not-readable-object condition))
    (t *%last-pnr-object*)))

;;; ---- Stream Column Tracking (for non-XP underlying streams) ----

(defvar *%xp-stream-cols* nil)

(defun %xp-get-stream-col (stream)
  (or (cl::$stream-col stream)
      (if *%xp-stream-cols*
          (or (gethash stream *%xp-stream-cols*) 0)
          0)))

(defun %xp-set-stream-col (stream col)
  (unless *%xp-stream-cols*
    (setq *%xp-stream-cols* (make-hash-table :test 'eq)))
  (setf (gethash stream *%xp-stream-cols*) col)
  col)

(defun %xp-update-col-char (stream ch)
  (if (char= ch #\Newline)
      (%xp-set-stream-col stream 0)
      (%xp-set-stream-col stream (1+ (%xp-get-stream-col stream)))))

(defun %xp-update-col-string (stream str start end)
  (let ((col (%xp-get-stream-col stream))
        (i start))
    (tagbody
     lp
       (when (< i end)
         (if (char= (char str i) #\Newline)
             (setq col 0)
             (setq col (1+ col)))
         (setq i (1+ i))
         (go lp)))
    (%xp-set-stream-col stream col)))

;;; ---- XP Stream & Circle-Scan Stream Structures ----

(defstruct (%xp-scan-stream (:conc-name %scan-) (:predicate %xp-scan-stream-p))
  (dummy t))

(defstruct (%xp-stream (:conc-name %xp-) (:predicate %xp-stream-p))
  base-stream
  char-buf
  ops
  block-stack
  (closed-p nil)
  (line-aborted-p nil))

;;; Queue op constructors (tagged simple vectors for fast dispatch)
;;; :start-block -> #(:start-block pos per-line-prefix suffix)
;;; :end-block   -> #(:end-block pos start-idx)
;;; :newline     -> #(:newline pos kind block-idx)
;;; :indent      -> #(:indent pos kind n block-idx)
;;; :tab         -> #(:tab pos kind colnum colinc block-idx)
;;; :fresh-line  -> #(:fresh-line pos block-idx)

(defun %xp-make-char-buf ()
  (make-array 128 :element-type 'character :fill-pointer 0 :adjustable t))

(defun %xp-make-ops-buf ()
  (make-array 32 :fill-pointer 0 :adjustable t))

(defun %xp-push-char (xp ch)
  (vector-push-extend ch (%xp-char-buf xp))
  ch)

(defun %xp-fast-str-backing (str)
  (when (and (%compiled-runtime-p) (stringp str))
    str))

(defun %xp-push-string (xp str start end)
  (let* ((buf (%xp-char-buf xp))
         (cnt (- end start)))
    (when (> cnt 0)
      (let* ((fp (fill-pointer buf))
             (need (+ fp cnt))
             (cap (array-total-size buf)))
        (when (> need cap)
          (adjust-array buf (max (* cap 2) need)))
        (if (%compiled-runtime-p)
            (let ((i start)
                  (j fp))
              (tagbody
               lp
                 (when (< i end)
                   (%set-char buf j (char str i))
                   (setq i (1+ i))
                   (setq j (1+ j))
                   (go lp)))
              (setf (fill-pointer buf) need))
            (let ((i start))
              (tagbody
               lp
                 (when (< i end)
                   (vector-push-extend (char str i) buf)
                   (setq i (1+ i))
                   (go lp)))))))
    str))

(defun %xp-push-op (xp op)
  (let ((ops (%xp-ops xp)))
    (vector-push-extend op ops)))

(defun %xp-current-block-idx (xp)
  (let ((stk (%xp-block-stack xp)))
    (if stk (car stk) -1)))

;;; ---- Stream Resolution & Wrapped Stream API ----

(defun %xp-resolve-dest (stream-designator)
  (cond
    ((null stream-designator) *standard-output*)
    ((eq stream-designator t) *terminal-io*)
    ((%xp-stream-p stream-designator) stream-designator)
    ((%xp-scan-stream-p stream-designator) stream-designator)
    ((funcall *%xp-prev-streamp* stream-designator) stream-designator)
    (t (%xp-type-error stream-designator 'stream))))

(defun %xp-base-stream-of (stream-designator)
  (let ((s (%xp-resolve-dest stream-designator)))
    (if (%xp-stream-p s) (%xp-base-stream s) s)))

(defun streamp (object)
  (or (%xp-stream-p object)
      (%xp-scan-stream-p object)
      (funcall *%xp-prev-streamp* object)))

(defun output-stream-p (stream)
  (cond
    ((%xp-stream-p stream) t)
    ((%xp-scan-stream-p stream) t)
    (t (funcall *%xp-prev-output-stream-p* stream))))

(defun open-stream-p (stream)
  (cond
    ((%xp-stream-p stream) (not (%xp-closed-p stream)))
    ((%xp-scan-stream-p stream) t)
    (t (funcall *%xp-prev-open-stream-p* stream))))

(defun stream-element-type (stream)
  (cond
    ((%xp-stream-p stream) 'character)
    ((%xp-scan-stream-p stream) 'character)
    (t (funcall *%xp-prev-stream-element-type* stream))))

(defun get-output-stream-string (string-output-stream)
  (%xp-set-stream-col string-output-stream 0)
  (funcall *%xp-prev-get-output-stream-string* string-output-stream))

(defun %xp-emit-raw-char (ch stream)
  (let ((s (%xp-resolve-dest stream)))
    (cond
      ((%xp-scan-stream-p s) ch)
      ((%xp-stream-p s)
       (%xp-push-char s ch)
       ch)
      ((cl::$stream-col s)
       (cl::$stream-write-char ch s))
      (t
       (funcall *%xp-prev-write-char* ch s)
       (%xp-update-col-char s ch)
       ch))))

(defun %xp-emit-raw-string (str stream &optional (start 0) end)
  (let* ((s (%xp-resolve-dest stream))
         (len (length str))
         (fin (if end end len)))
    (cond
      ((%xp-scan-stream-p s) str)
      ((%xp-stream-p s)
       (%xp-push-string s str start fin)
       str)
      ((cl::$stream-col s)
       (cl::$stream-write-string str s start end)
       str)
      (t
       (if (and (%compiled-runtime-p) (null (nth-value 0 (array-displacement str))))
           (funcall *%xp-prev-write-string* str s :start start :end fin)
           (let ((i start))
             (tagbody
              lp
                (when (< i fin)
                  (funcall *%xp-prev-write-char* (char str i) s)
                  (setq i (1+ i))
                  (go lp)))))
       (%xp-update-col-string s str start fin)
       str))))

(defun write-char (character &optional output-stream)
  (let ((s (%xp-resolve-dest output-stream)))
    (cond
      ((%xp-scan-stream-p s) character)
      ((%xp-stream-p s)
       (if (char= character #\Newline)
           (%xp-push-op s (vector :newline (length (%xp-char-buf s))
                                  :unconditional (%xp-current-block-idx s)))
           (%xp-push-char s character))
       character)
      ((cl::$stream-col s)
       (cl::$stream-write-char character s))
      (t
       (funcall *%xp-prev-write-char* character s)
       (%xp-update-col-char s character)
       character))))

(defun write-string (string &optional output-stream &key (start 0) end)
  (let* ((s (%xp-resolve-dest output-stream))
         (len (length string))
         (fin (if end end len)))
    (cond
      ((%xp-scan-stream-p s) string)
      ((%xp-stream-p s)
       (let ((i start))
         (tagbody
          lp
            (when (< i fin)
              (let ((ch (char string i)))
                (if (char= ch #\Newline)
                    (%xp-push-op s (vector :newline (length (%xp-char-buf s))
                                           :unconditional (%xp-current-block-idx s)))
                    (%xp-push-char s ch)))
              (setq i (1+ i))
              (go lp))))
       string)
      ((cl::$stream-col s)
       (cl::$stream-write-string string s start end)
       string)
      (t
       (funcall *%xp-prev-write-string* string s :start start :end fin)
       (%xp-update-col-string s string start fin)
       string))))

(defun write-line (string &optional output-stream &key (start 0) end)
  (let ((s (%xp-resolve-dest output-stream)))
    (write-string string s :start start :end end)
    (terpri s)
    string))

(defun terpri (&optional output-stream)
  (let ((s (%xp-resolve-dest output-stream)))
    (cond
      ((%xp-scan-stream-p s) nil)
      ((%xp-stream-p s)
       (%xp-push-op s (vector :newline (length (%xp-char-buf s))
                              :unconditional (%xp-current-block-idx s)))
       nil)
      ((cl::$stream-col s)
       (cl::$stream-terpri s))
      (t
       (funcall *%xp-prev-terpri* s)
       (%xp-set-stream-col s 0)
       nil))))

(defun fresh-line (&optional output-stream)
  (let ((s (%xp-resolve-dest output-stream)))
    (cond
      ((%xp-scan-stream-p s) nil)
      ((%xp-stream-p s)
       (%xp-push-op s (vector :fresh-line (length (%xp-char-buf s))
                              (%xp-current-block-idx s)))
       t)
      ((cl::$stream-col s)
       (cl::$stream-fresh-line s))
      (t
       (let ((did (funcall *%xp-prev-fresh-line* s)))
         (when did (%xp-set-stream-col s 0))
         did)))))

(defun finish-output (&optional output-stream)
  (let ((s (%xp-resolve-dest output-stream)))
    (cond
      ((%xp-scan-stream-p s) nil)
      ((%xp-stream-p s) (funcall *%xp-prev-finish-output* (%xp-base-stream s)))
      (t (funcall *%xp-prev-finish-output* s)))))

(defun force-output (&optional output-stream)
  (let ((s (%xp-resolve-dest output-stream)))
    (cond
      ((%xp-scan-stream-p s) nil)
      ((%xp-stream-p s) (funcall *%xp-prev-force-output* (%xp-base-stream s)))
      (t (funcall *%xp-prev-force-output* s)))))

(defun clear-output (&optional output-stream)
  (let ((s (%xp-resolve-dest output-stream)))
    (cond
      ((%xp-scan-stream-p s) nil)
      ((%xp-stream-p s) (funcall *%xp-prev-clear-output* (%xp-base-stream s)))
      (t (funcall *%xp-prev-clear-output* s)))))

;;; ---- XP Pretty Printer Layout & Flushing Engine ----

(defun %xp-effective-right-margin ()
  (let ((rm *print-right-margin*))
    (if (and (integerp rm) (> rm 0))
        rm
        (if (and (integerp rm) (<= rm 0))
            1
            80))))

(defun %xp-tab-advance (kind colnum colinc cur-col section-col)
  (let* ((origin (if (or (eq kind :section) (eq kind :section-relative))
                     section-col
                     0))
         (rel (- cur-col origin)))
    (cond
      ((or (eq kind :line) (eq kind :section))
       (if (< rel colnum)
           (- colnum rel)
           (if (<= colinc 0)
               0
               (let ((k (1+ (floor (- rel colnum) colinc))))
                 (- (+ colnum (* k colinc)) rel)))))
      (t
       (let* ((after-rel (+ rel colnum))
              (rem (if (> colinc 0) (mod after-rel colinc) 0))
              (extra (if (and (> colinc 0) (> rem 0)) (- colinc rem) 0)))
         (+ colnum extra))))))

(defun %xp-find-matching-end (ops start-idx)
  (let ((n (length ops))
        (depth 0)
        (i start-idx)
        (res nil))
    (tagbody
     lp
       (when (and (null res) (< i n))
         (let ((tag (svref (aref ops i) 0)))
           (cond
             ((eq tag :start-block) (setq depth (1+ depth)))
             ((eq tag :end-block)
              (setq depth (1- depth))
              (when (= depth 0)
                (setq res i)))))
         (setq i (1+ i))
         (go lp)))
    (or res (1- n))))

(defun %xp-scan-text-width (cbuf from to start-col &optional limit-col)
  ;; Returns (values new-col has-raw-nl-p)
  (let* ((col start-col)
         (has-nl nil)
         (i from)
         (bk (%xp-fast-str-backing cbuf)))
    (tagbody
     lp
       (when (and (not has-nl)
                  (< i to)
                  (or (null limit-col) (<= col limit-col)))
         (let ((ch (if bk (%prim-char bk i) (char cbuf i))))
           (if (char= ch #\Newline)
               (setq has-nl t)
               (setq col (1+ col))))
         (setq i (1+ i))
         (go lp)))
    (values col has-nl)))

(defun %xp-section-fits-p (cbuf ops from-op-idx end-op-idx cur-col right-margin
                           block-section-cols check-end-block-p)
  ;; Scans from from-op-idx (starting right after its pos) up to end-op-idx
  ;; (and if check-end-block-p, continues past end-op-idx until next :newline or end of ops).
  ;; Returns T iff no mandatory/unconditional/raw newline is encountered and final col <= right-margin.
  (let* ((n-ops (length ops))
         (c-len (length cbuf))
         (pos (svref (aref ops from-op-idx) 1))
         (col cur-col)
         (past-end nil)
         (fits t)
         (done nil)
         (i (1+ from-op-idx))
         (local-sec-cols (list (cons from-op-idx cur-col))))
    (tagbody
     lp
       (when (and fits (not done) (< i n-ops))
         (let* ((op (aref ops i))
                (tag (svref op 0))
                (op-pos (svref op 1)))
           (when (> op-pos pos)
             (multiple-value-bind (nc has-nl) (%xp-scan-text-width cbuf pos op-pos col right-margin)
               (setq col nc)
               (when (or has-nl (> col right-margin))
                 (setq fits nil)))
             (setq pos op-pos))
           (when fits
             (cond
               ((and (not check-end-block-p) (= i end-op-idx))
                (setq done t))
               ((or (eq tag :newline) (eq tag :fresh-line))
                (if past-end
                    (setq done t)
                    (if (eq tag :newline)
                        (let ((nkind (svref op 2)))
                          (when (or (eq nkind :mandatory) (eq nkind :unconditional))
                            (setq fits nil)))
                        ;; :fresh-line breaks only if col > 0
                        (when (> col 0)
                          (setq fits nil)))))
               ((eq tag :start-block)
                (setq local-sec-cols (cons (cons i col) local-sec-cols)))
               ((eq tag :end-block)
                (when (= i end-op-idx)
                  (if check-end-block-p
                      (setq past-end t)
                      (setq done t))))
               ((eq tag :tab)
                (let* ((bidx (svref op 5))
                       (sc-cell (or (assoc bidx local-sec-cols :test #'eql)
                                    (assoc bidx block-section-cols :test #'eql)))
                       (sc (if sc-cell (cdr sc-cell) 0))
                       (adv (%xp-tab-advance (svref op 2) (svref op 3) (svref op 4) col sc)))
                  (setq col (+ col adv))
                  (when (> col right-margin)
                    (setq fits nil))))))
           (setq i (1+ i))
           (go lp))))
    (when (and (not done) (< pos c-len))
      (when fits
        (multiple-value-bind (nc has-nl) (%xp-scan-text-width cbuf pos c-len col right-margin)
          (setq col nc)
          (when (or has-nl (> col right-margin))
            (setq fits nil)))))
    fits))

(defun %xp-find-next-newline-at-or-outer (ops from-idx target-block-idx)
  (let ((n (length ops))
        (depth 0)
        (i (1+ from-idx))
        (res nil))
    (declare (ignore target-block-idx))
    (tagbody
     lp
       (when (and (null res) (< i n))
         (let* ((op (aref ops i))
                (tag (svref op 0)))
           (cond
             ((eq tag :start-block) (setq depth (1+ depth)))
             ((eq tag :end-block)
              (if (> depth 0)
                  (setq depth (1- depth))
                  (setq res i)))
             ((or (eq tag :newline) (eq tag :fresh-line))
              (when (= depth 0)
                (setq res i)))))
         (setq i (1+ i))
         (go lp)))
    (or res (1- n))))

(defun %xp-flush (xp)
  (let* ((base (%xp-base-stream xp))
         (cbuf (%xp-char-buf xp))
         (ops (%xp-ops xp))
         (c-len (length cbuf))
         (n-ops (length ops))
         (right-margin (%xp-effective-right-margin))
         (miser-width *print-miser-width*)
         (max-lines (if *print-readably* nil *print-lines*))
         (line-num 1)
         (cur-col (%xp-get-stream-col base))
         (cur-line (%xp-make-char-buf))
         (protected-len 0)
         (line-empty-p (= cur-col 0))
         ;; Stack of active block records:
         ;; #(block-idx section-col indent-col broken-p miser-p per-line-prefix suffix sec-start-line)
         (blk-stk nil)
         (blk-sec-alist nil)
         (aborted nil)
         (pos 0)
         (i 0))
    (labels ((emit-ch-out (ch)
               (vector-push-extend ch cur-line)
               (if (char= ch #\Newline)
                   (progn
                     (setq cur-col 0)
                     (setq protected-len 0))
                   (setq cur-col (1+ cur-col))))
             (emit-str-out (str)
               (let ((len (length str))
                     (k 0))
                 (tagbody
                  lp
                    (when (< k len)
                      (emit-ch-out (char str k))
                      (setq k (1+ k))
                      (go lp)))))
             (flush-line-text ()
               (let ((len (length cur-line)))
                 (when (> len 0)
                   (let ((s (make-string len)))
                     (if (%compiled-runtime-p)
                         (let ((k 0))
                           (tagbody
                            lp
                              (when (< k len)
                                (%set-char s k (char cur-line k))
                                (setq k (1+ k))
                                (go lp))))
                         (dotimes (k len)
                           (setf (char s k) (char cur-line k))))
                     (funcall *%xp-prev-write-string* s base)
                     (setf (fill-pointer cur-line) 0)))))
             (emit-raw-slice (from to)
               (let ((bk (%xp-fast-str-backing cbuf))
                     (k from))
                 (if bk
                     (let ((run-start from))
                       (tagbody
                        lp
                          (when (< k to)
                            (when (char= (char bk k) #\Newline)
                              (when (> k run-start)
                                (let* ((cnt (- k run-start))
                                       (fp (fill-pointer cur-line))
                                       (need (+ fp cnt))
                                       (cap (array-total-size cur-line)))
                                  (when (> need cap)
                                    (adjust-array cur-line (max (* cap 2) need)))
                                  (let ((si run-start)
                                        (di fp))
                                    (tagbody
                                     cp
                                       (when (< si k)
                                         (%set-char cur-line di (char bk si))
                                         (setq si (1+ si))
                                         (setq di (1+ di))
                                         (go cp)))
                                    (setf (fill-pointer cur-line) need))
                                  (setq cur-col (+ cur-col cnt))
                                  (setq line-empty-p nil)))
                              (flush-line-text)
                              (funcall *%xp-prev-terpri* base)
                              (%xp-set-stream-col base 0)
                              (setq cur-col 0)
                              (setq protected-len 0)
                              (setq line-empty-p t)
                              (setq line-num (1+ line-num))
                              (setq run-start (1+ k)))
                            (setq k (1+ k))
                            (go lp)))
                       (when (> k run-start)
                         (let* ((cnt (- k run-start))
                                (fp (fill-pointer cur-line))
                                (need (+ fp cnt))
                                (cap (array-total-size cur-line)))
                           (when (> need cap)
                             (adjust-array cur-line (max (* cap 2) need)))
                           (let ((si run-start)
                                 (di fp))
                             (tagbody
                              cp
                                (when (< si k)
                                  (%set-char cur-line di (char bk si))
                                  (setq si (1+ si))
                                  (setq di (1+ di))
                                  (go cp)))
                             (setf (fill-pointer cur-line) need))
                           (setq cur-col (+ cur-col cnt))
                           (setq line-empty-p nil))))
                     (tagbody
                      lp
                        (when (< k to)
                          (let ((ch (char cbuf k)))
                            (if (char= ch #\Newline)
                                (progn
                                  (flush-line-text)
                                  (funcall *%xp-prev-terpri* base)
                                  (%xp-set-stream-col base 0)
                                  (setq cur-col 0)
                                  (setq protected-len 0)
                                  (setq line-empty-p t)
                                  (setq line-num (1+ line-num)))
                                (progn
                                  (emit-ch-out ch)
                                  (setq line-empty-p nil))))
                          (setq k (1+ k))
                          (go lp))))))
             (find-blk (bidx)
               (let ((cur blk-stk)
                     (hit nil))
                 (tagbody
                  lp
                    (when (and (null hit) (consp cur))
                      (if (= (svref (car cur) 0) bidx)
                          (setq hit (car cur))
                          (setq cur (cdr cur)))
                      (go lp)))
                 hit))
             (strip-trailing-spaces ()
               (let* ((old-len (length cur-line))
                      (len old-len))
                 (tagbody
                  lp
                    (when (and (> len protected-len)
                               (char= (char cur-line (1- len)) #\Space))
                      (setq len (1- len))
                      (go lp)))
                 (setf (fill-pointer cur-line) len)
                 (setq cur-col (- cur-col (- old-len len)))))
             (break-line (strip-p indent-p)
               (when strip-p
                 (strip-trailing-spaces))
               (if (and (integerp max-lines) (>= line-num (max 1 max-lines)))
                   (progn
                     (flush-line-text)
                     (funcall *%xp-prev-write-string* " .." base)
                     (dolist (b blk-stk)
                       (let ((sfx (svref b 6)))
                         (when (and (stringp sfx) (> (length sfx) 0))
                           (funcall *%xp-prev-write-string* sfx base))))
                     (%xp-set-stream-col base (+ cur-col 3))
                     (setq aborted t))
                   (progn
                     (flush-line-text)
                     (funcall *%xp-prev-terpri* base)
                     (setq line-num (1+ line-num))
                     (setq cur-col 0)
                     (setq protected-len 0)
                     ;; Emit active per-line-prefixes outermost -> innermost
                     (dolist (b (reverse blk-stk))
                       (let ((plp (svref b 5)))
                         (when (and (stringp plp) (> (length plp) 0))
                           (emit-str-out plp))))
                     (setq protected-len (length cur-line))
                     (when indent-p
                       (let* ((pfx-col cur-col)
                              (target (if blk-stk
                                          (if (svref (car blk-stk) 4)
                                              (svref (car blk-stk) 1)
                                              (svref (car blk-stk) 2))
                                          0))
                              (spaces (max 0 (- target pfx-col))))
                         (dotimes (sp spaces)
                           (declare (ignore sp))
                           (emit-ch-out #\Space))))
                     (setq line-empty-p t)
                     (%xp-set-stream-col base cur-col)))))
      (tagbody
       op-lp
         (when (and (not aborted) (< i n-ops))
           (let* ((op (aref ops i))
                  (tag (svref op 0))
                  (op-pos (svref op 1)))
             (when (> op-pos pos)
               (emit-raw-slice pos op-pos)
               (setq pos op-pos))
             (cond
               ((eq tag :start-block)
                (let* ((plp (svref op 2))
                       (sfx (svref op 3))
                       (end-idx (%xp-find-matching-end ops i))
                       (sec-col cur-col)
                       (miser-p (and (integerp miser-width)
                                     (<= (- right-margin sec-col) miser-width)))
                       (fits (%xp-section-fits-p cbuf ops i end-idx sec-col
                                                 right-margin blk-sec-alist t))
                       (rec (vector i sec-col sec-col (not fits) miser-p plp sfx line-num)))
                  (setq blk-stk (cons rec blk-stk))
                  (setq blk-sec-alist (cons (cons i sec-col) blk-sec-alist))))
               ((eq tag :end-block)
                (when (consp blk-stk)
                  (setq blk-stk (cdr blk-stk))))
               ((eq tag :indent)
                (let ((blk (find-blk (svref op 4))))
                  (when (and blk (not (svref blk 4)))
                    (let* ((kind (svref op 2))
                           (n (truncate (svref op 3)))
                           (base-col (if (eq kind :block) (svref blk 1) cur-col)))
                      (setf (svref blk 2) (max 0 (+ base-col n)))))))
               ((eq tag :tab)
                (let* ((blk (find-blk (svref op 5)))
                       (sc (if blk (svref blk 1) 0))
                       (adv (%xp-tab-advance (svref op 2) (svref op 3) (svref op 4) cur-col sc)))
                  (when (> adv 0)
                    (setq line-empty-p nil))
                  (dotimes (sp adv)
                    (declare (ignore sp))
                    (emit-ch-out #\Space))))
               ((eq tag :fresh-line)
                (let ((blk (find-blk (svref op 2))))
                  (when (and (not line-empty-p) (> cur-col protected-len))
                    (break-line nil nil))
                  (when blk
                    (setf (svref blk 7) line-num))))
               ((eq tag :newline)
                (let* ((nkind (svref op 2))
                       (blk (find-blk (svref op 3)))
                       (should-break
                        (cond
                          ((or (eq nkind :mandatory) (eq nkind :unconditional)) t)
                          ((null blk) nil)
                          ((not (svref blk 3)) nil)
                          ((eq nkind :linear) t)
                          ((eq nkind :miser) (svref blk 4))
                          ((eq nkind :fill)
                           (if (or (svref blk 4) (/= line-num (svref blk 7)))
                               t
                               (let* ((next-end (%xp-find-next-newline-at-or-outer ops i (svref op 3)))
                                      (end-is-blk (eq (svref (aref ops next-end) 0) :end-block)))
                                 (not (%xp-section-fits-p cbuf ops i next-end cur-col
                                                          right-margin blk-sec-alist end-is-blk)))))
                          (t nil))))
                  (when should-break
                    (let ((is-uncond (eq nkind :unconditional)))
                      (break-line (not is-uncond) (not is-uncond))))
                  (when (and blk (not (eq nkind :unconditional)))
                    (setf (svref blk 7) line-num))))))
           (setq i (1+ i))
           (go op-lp)))
      (when (and (not aborted) (< pos c-len))
        (emit-raw-slice pos c-len))
      (unless aborted
        (flush-line-text)
        (%xp-set-stream-col base cur-col)))))

;;; ---- Logical Block Runtime Driver & Macros ----

(defun %xp-circle-lookup (obj)
  ;; Returns NIL if not in *%circle-table*, 0 if unassigned, or positive integer N.
  (when (and *%circle-active* *%circle-table*)
    (gethash obj *%circle-table*)))

(defun %xp-circle-trackable-p (obj)
  (and (not (null obj))
       (not (eq obj t))
       (not (numberp obj))
       (not (characterp obj))
       (if (symbolp obj)
           (if (%xp-compiled-runtime-p)
               (null (%xp-prim-symbol-package obj))
               (let ((raw (%xp-prim-prin1-to-string obj)))
                 (and (>= (length raw) 2)
                      (char= (char raw 0) #\#)
                      (char= (char raw 1) #\:))))
           t)))

(defun %xp-emit-circle-prefix-if-needed (obj stream)
  ;; Returns (values handled-p)
  ;; If already assigned N > 0: emits #N# and returns T.
  ;; If unassigned 0: assigns N, emits #N=, and returns NIL (caller must print obj).
  (let ((entry (%xp-circle-lookup obj)))
    (cond
      ((null entry) nil)
      ((> entry 0)
       (%xp-emit-raw-char #\# stream)
       (%xp-emit-raw-string (%xp-int-to-str entry 10) stream)
       (%xp-emit-raw-char #\# stream)
       t)
      (t
       (setq *%circle-counter* (1+ *%circle-counter*))
       (let ((n *%circle-counter*))
         (setf (gethash obj *%circle-table*) n)
         (%xp-emit-raw-char #\# stream)
         (%xp-emit-raw-string (%xp-int-to-str n 10) stream)
         (%xp-emit-raw-char #\= stream)
         nil)))))

(defun %xp-make-list-state (lst)
  ;; #(remaining-list count)
  (vector lst 0))

(defun %xp-list-exhausted-p (state)
  (null (svref state 0)))

(defun %xp-pop-step (state stream)
  ;; Returns (values item done-p)
  (let ((rem (svref state 0))
        (cnt (svref state 1)))
    (cond
      ((and (not (null rem)) (not (consp rem)))
       (%xp-emit-raw-string ". " stream)
       (%xp-write-object rem stream *%xp-depth*)
       (values nil t))
      ((and (not *print-readably*) *print-length* (>= cnt *print-length*))
       (%xp-emit-raw-string "..." stream)
       (values nil t))
      ((null rem)
       (setf (svref state 1) (1+ cnt))
       (values nil nil))
      ((and (> cnt 0) (%xp-circle-lookup rem))
       (%xp-emit-raw-string ". " stream)
       (%xp-write-object rem stream *%xp-depth*)
       (values nil t))
      (t
       (setf (svref state 0) (cdr rem))
       (setf (svref state 1) (1+ cnt))
       (values (car rem) nil)))))

(defun %xp-run-logical-block (dest list prefix per-line-prefix suffix body-fn)
  (let ((s (%xp-resolve-dest dest)))
    (when (and prefix per-line-prefix)
      (error "pprint-logical-block: cannot specify both :prefix and :per-line-prefix"))
    (when (and prefix (not (stringp prefix)))
      (%xp-type-error prefix 'string))
    (when (and per-line-prefix (not (stringp per-line-prefix)))
      (%xp-type-error per-line-prefix 'string))
    (unless (stringp suffix)
      (%xp-type-error suffix 'string))
    (when (and *print-circle* (not *%circle-active*) (not *%circle-scanning*) (consp list))
      (let* ((tbl (%xp-build-circle-table list))
             (*%circle-active* t)
             (*%circle-table* tbl)
             (*%circle-counter* 0))
        (return-from %xp-run-logical-block
          (%xp-run-logical-block s list prefix per-line-prefix suffix body-fn))))
    (if (not (listp list))
        (progn
          (%xp-write-object list s *%xp-depth*)
          nil)
        (let ((circle-done (and (consp list)
                                (not (eq list *%circle-just-started*))
                                (%xp-emit-circle-prefix-if-needed list s))))
          (when circle-done
            (return-from %xp-run-logical-block nil))
          (if (and (not *print-readably*) *print-level* (>= *%xp-depth* *print-level*))
              (progn
                (%xp-emit-raw-char #\# s)
                nil)
              (let* ((eff-pfx (or prefix per-line-prefix ""))
                     (want-xp (or (%xp-stream-p s) *print-pretty*))
                     (is-outer (and want-xp (not (%xp-stream-p s))))
                     (xp (cond
                           ((%xp-scan-stream-p s) s)
                           ((%xp-stream-p s) s)
                           (*print-pretty*
                            (make-%xp-stream :base-stream s
                                             :char-buf (%xp-make-char-buf)
                                             :ops (%xp-make-ops-buf)
                                             :block-stack nil))
                           (t s)))
                     (state (%xp-make-list-state list))
                     (*%xp-depth* (1+ *%xp-depth*))
                     (*%circle-just-started* nil)
                     (blk-idx -1))
                (when (> (length eff-pfx) 0)
                  (%xp-emit-raw-string eff-pfx xp))
                (when (%xp-stream-p xp)
                  (setq blk-idx (length (%xp-ops xp)))
                  (%xp-push-op xp (vector :start-block (length (%xp-char-buf xp))
                                           per-line-prefix suffix))
                  (setf (%xp-block-stack xp) (cons blk-idx (%xp-block-stack xp))))
                (unwind-protect
                     (funcall body-fn xp state)
                  (when (> (length suffix) 0)
                    (%xp-emit-raw-string suffix xp))
                  (when (%xp-stream-p xp)
                    (%xp-push-op xp (vector :end-block (length (%xp-char-buf xp)) blk-idx))
                    (when (consp (%xp-block-stack xp))
                      (setf (%xp-block-stack xp) (cdr (%xp-block-stack xp))))
                    (when is-outer
                      (%xp-flush xp)
                      (setf (%xp-closed-p xp) t))))
                nil))))))

(defmacro pprint-exit-if-list-exhausted ()
  (error "pprint-exit-if-list-exhausted used outside pprint-logical-block"))

(defmacro pprint-pop ()
  (error "pprint-pop used outside pprint-logical-block"))

(defmacro pprint-logical-block ((stream-symbol list &key (prefix nil prefix-p)
                                                        (per-line-prefix nil per-line-p)
                                                        (suffix ""))
                                &body body)
  (unless (symbolp stream-symbol)
    (error "pprint-logical-block: stream-symbol must be a symbol"))
  (when (and prefix-p per-line-p)
    (error "pprint-logical-block: cannot specify both :prefix and :per-line-prefix"))
  (let* ((dest-var (gensym "DEST"))
         (list-var (gensym "LIST"))
         (pfx-var (gensym "PFX"))
         (plp-var (gensym "PLP"))
         (sfx-var (gensym "SFX"))
         (xp-var (gensym "XP"))
         (state-var (gensym "STATE"))
         (exit-blk (gensym "PPRINT-BLK"))
         (stream-expr (cond
                        ((null stream-symbol) '*standard-output*)
                        ((eq stream-symbol t) '*terminal-io*)
                        (t stream-symbol)))
         (bind-p (and (not (null stream-symbol)) (not (eq stream-symbol t)))))
    `(let ((,dest-var ,stream-expr)
           (,list-var ,list)
           (,pfx-var ,prefix)
           (,plp-var ,per-line-prefix)
           (,sfx-var ,suffix))
       ,@(when prefix-p
           `((unless (stringp ,pfx-var) (%xp-type-error ,pfx-var 'string))))
       ,@(when per-line-p
           `((unless (stringp ,plp-var) (%xp-type-error ,plp-var 'string))))
       (%xp-run-logical-block
        ,dest-var ,list-var ,pfx-var ,plp-var ,sfx-var
        (lambda (,xp-var ,state-var)
          (block ,exit-blk
            (macrolet ((pprint-exit-if-list-exhausted ()
                         `(when (%xp-list-exhausted-p ,',state-var)
                            (return-from ,',exit-blk nil)))
                       (pprint-pop ()
                         (let ((item-v (gensym "ITEM"))
                               (done-v (gensym "DONE")))
                           `(multiple-value-bind (,item-v ,done-v)
                                (%xp-pop-step ,',state-var ,',xp-var)
                              (if ,done-v
                                  (return-from ,',exit-blk nil)
                                  ,item-v)))))
              ,(if bind-p
                   `(let ((,stream-symbol ,xp-var))
                      ,@body)
                   `(progn
                      (declare (ignore ,xp-var))
                      ,@body)))))))))

;;; ---- PPRINT-NEWLINE, PPRINT-INDENT, PPRINT-TAB ----

(defun pprint-newline (kind &optional stream)
  (unless (member kind '(:linear :fill :miser :mandatory) :test #'eq)
    (%xp-type-error kind '(member :linear :fill :miser :mandatory)))
  (let ((s (%xp-resolve-dest stream)))
    (when (and (%xp-stream-p s) *print-pretty*)
      (%xp-push-op s (vector :newline (length (%xp-char-buf s))
                             kind (%xp-current-block-idx s)))))
  nil)

(defun pprint-indent (relative-to n &optional stream)
  (unless (member relative-to '(:block :current) :test #'eq)
    (%xp-type-error relative-to '(member :block :current)))
  (unless (realp n)
    (%xp-type-error n 'real))
  (let ((s (%xp-resolve-dest stream)))
    (when (and (%xp-stream-p s) *print-pretty*)
      (%xp-push-op s (vector :indent (length (%xp-char-buf s))
                             relative-to n (%xp-current-block-idx s)))))
  nil)

(defun pprint-tab (kind colnum colinc &optional stream)
  (unless (member kind '(:line :section :line-relative :section-relative) :test #'eq)
    (%xp-type-error kind '(member :line :section :line-relative :section-relative)))
  (unless (and (integerp colnum) (>= colnum 0))
    (%xp-type-error colnum '(integer 0)))
  (unless (and (integerp colinc) (>= colinc 0))
    (%xp-type-error colinc '(integer 0)))
  (let ((s (%xp-resolve-dest stream)))
    (when (and (%xp-stream-p s) *print-pretty*)
      (%xp-push-op s (vector :tab (length (%xp-char-buf s))
                             kind colnum colinc (%xp-current-block-idx s)))))
  nil)

;;; ---- PPRINT-FILL, PPRINT-LINEAR, PPRINT-TABULAR ----

(defun pprint-fill (stream object &optional (colon-p t) at-sign-p)
  (declare (ignore at-sign-p))
  (let ((s (%xp-resolve-dest stream)))
    (if (not (listp object))
        (%xp-write-object object s *%xp-depth*)
        (pprint-logical-block (s object :prefix (if colon-p "(" "")
                                        :suffix (if colon-p ")" ""))
          (pprint-exit-if-list-exhausted)
          (tagbody
           lp
             (%xp-write-object (pprint-pop) s *%xp-depth*)
             (pprint-exit-if-list-exhausted)
             (%xp-emit-raw-char #\Space s)
             (pprint-newline :fill s)
             (go lp)))))
  nil)

(defun pprint-linear (stream object &optional (colon-p t) at-sign-p)
  (declare (ignore at-sign-p))
  (let ((s (%xp-resolve-dest stream)))
    (if (not (listp object))
        (%xp-write-object object s *%xp-depth*)
        (pprint-logical-block (s object :prefix (if colon-p "(" "")
                                        :suffix (if colon-p ")" ""))
          (pprint-exit-if-list-exhausted)
          (tagbody
           lp
             (%xp-write-object (pprint-pop) s *%xp-depth*)
             (pprint-exit-if-list-exhausted)
             (%xp-emit-raw-char #\Space s)
             (pprint-newline :linear s)
             (go lp)))))
  nil)

(defun pprint-tabular (stream object &optional (colon-p t) at-sign-p (tabsize 16))
  (declare (ignore at-sign-p))
  (let ((s (%xp-resolve-dest stream))
        (ts (or tabsize 16)))
    (if (not (listp object))
        (%xp-write-object object s *%xp-depth*)
        (pprint-logical-block (s object :prefix (if colon-p "(" "")
                                        :suffix (if colon-p ")" ""))
          (pprint-exit-if-list-exhausted)
          (tagbody
           lp
             (%xp-write-object (pprint-pop) s *%xp-depth*)
             (pprint-exit-if-list-exhausted)
             (%xp-emit-raw-char #\Space s)
             (pprint-newline :fill s)
             (pprint-tab :section-relative 0 ts s)
             (go lp)))))
  nil)

;;; ---- Numeric Formatting (Integers, Ratios, Exact IEEE Floats, Complex) ----

(defconstant *%xp-digits* "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ")

(defun %xp-int-to-str (n base)
  (if (= n 0)
      "0"
      (let ((neg (< n 0))
            (cur (if (< n 0) (- n) n))
            (chars nil))
        (tagbody
         lp
           (when (> cur 0)
             (multiple-value-bind (q r) (truncate cur base)
               (push (char *%xp-digits* r) chars)
               (setq cur q))
             (go lp)))
        (when neg (push #\- chars))
        (let* ((len (length chars))
               (out (make-string len))
               (i 0))
          (dolist (c chars out)
            (setf (char out i) c)
            (setq i (1+ i)))))))

(defun %xp-str-cat (&rest parts)
  (let ((total 0))
    (dolist (p parts)
      (setq total (+ total (length p))))
    (let ((out (make-string total))
          (idx 0))
      (dolist (p parts out)
        (let ((n (length p))
              (j 0))
          (tagbody
           lp
             (when (< j n)
               (setf (char out idx) (char p j))
               (setq idx (1+ idx))
               (setq j (1+ j))
               (go lp))))))))

(defun %xp-radix-prefix (base)
  (cond
    ((= base 2) "#b")
    ((= base 8) "#o")
    ((= base 16) "#x")
    (t (%xp-str-cat "#" (%xp-int-to-str base 10) "r"))))

(defun %xp-validate-base ()
  (unless (and (integerp *print-base*) (>= *print-base* 2) (<= *print-base* 36))
    (%xp-type-error *print-base* '(integer 2 36)))
  *print-base*)

(defun %xp-write-integer (n stream)
  (let ((base (%xp-validate-base)))
    (when *print-radix*
      (if (= base 10)
          (progn
            (%xp-emit-raw-string (%xp-int-to-str n 10) stream)
            (%xp-emit-raw-char #\. stream)
            (return-from %xp-write-integer n))
          (%xp-emit-raw-string (%xp-radix-prefix base) stream)))
    (%xp-emit-raw-string (%xp-int-to-str n base) stream)
    n))

(defun %xp-write-ratio (q stream)
  (let ((base (%xp-validate-base)))
    (when *print-radix*
      (%xp-emit-raw-string (%xp-radix-prefix base) stream))
    (%xp-emit-raw-string (%xp-int-to-str (numerator q) base) stream)
    (%xp-emit-raw-char #\/ stream)
    (%xp-emit-raw-string (%xp-int-to-str (denominator q) base) stream)
    q))

(defun %xp-zeros-str (n)
  (if (<= n 0) "" (make-string n :initial-element #\0)))

(defun %xp-digits-to-str (ds)
  (let* ((n (length ds))
         (s (make-string n))
         (i 0))
    (dolist (d ds s)
      (setf (char s i) (char *%xp-digits* d))
      (setq i (1+ i)))))

(defun %xp-burger-dybvig (f)
  ;; Exact shortest round-trip decimal digits for positive finite float f.
  ;; Returns (values digit-list exp10).
  (let* ((single-p (single-float-p f))
         (p (if single-p 24 53))
         (min-exp (if single-p -149 -1074))
         (b-min (ash 1 (1- p))))
    (multiple-value-bind (m e _sgn) (integer-decode-float (abs f))
      (declare (ignore _sgn))
      (let* ((low-ok (evenp m))
             (high-ok low-ok)
             (r 0)
             (s 1)
             (m+ 1)
             (m- 1))
        (if (>= e 0)
            (let ((be (ash 1 e)))
              (if (/= m b-min)
                  (setq r (* m be 2) s 2 m+ be m- be)
                  (setq r (* m be 4) s 4 m+ (* be 2) m- be)))
            (if (or (= e min-exp) (/= m b-min))
                (setq r (* m 2) s (ash 1 (1+ (- e))) m+ 1 m- 1)
                (setq r (* m 4) s (ash 1 (+ 2 (- e))) m+ 2 m- 1)))
        (let ((k (truncate (* (+ e (integer-length m) -1) 0.3010299956639812d0))))
          (cond
            ((> k 0) (setq s (* s (expt 10 k))))
            ((< k 0)
             (let ((sc (expt 10 (- k))))
               (setq r (* r sc) m+ (* m+ sc) m- (* m- sc)))))
          (tagbody
           lp-down
             (when (if high-ok
                       (< (* 10 (+ r m+)) s)
                       (<= (* 10 (+ r m+)) s))
               (setq k (1- k) r (* r 10) m+ (* m+ 10) m- (* m- 10))
               (go lp-down))
           lp-up
             (when (if high-ok (>= (+ r m+) s) (> (+ r m+) s))
               (setq k (1+ k) s (* s 10))
               (go lp-up)))
          (let ((digits nil))
            (tagbody
             gen
               (setq r (* r 10) m+ (* m+ 10) m- (* m- 10))
               (multiple-value-bind (d rem-r) (truncate r s)
                 (setq r rem-r)
                 (let ((tc1 (if low-ok (<= r m-) (< r m-)))
                       (tc2 (if high-ok (>= (+ r m+) s) (> (+ r m+) s))))
                   (cond
                     ((and (not tc1) (not tc2))
                      (push d digits)
                      (go gen))
                     ((and tc1 (not tc2))
                      (push d digits))
                     ((and (not tc1) tc2)
                      (push (1+ d) digits))
                     (t
                      (push (if (< (* r 2) s) d (1+ d)) digits))))))
            (values (nreverse digits) k)))))))

(defun %xp-shortest-float-digits (f)
  (if (%xp-compiled-runtime-p)
      (let ((pair (cl::%float-shortest-digits f)))
        (values (car pair) (cdr pair)))
      (multiple-value-bind (digits exp) (%xp-burger-dybvig f)
        (values (%xp-digits-to-str digits) exp))))

(defun %xp-format-float (f)
  ;; NaN check: (/= f f); Inf check: (and (/= f 0) (= f (* 2 f)))
  (cond
    ((/= f f)
     (when *print-readably* (%signal-print-not-readable f))
     "#<NAN>")
    ((and (/= f 0) (= f (* 2 f)))
     (when *print-readably* (%signal-print-not-readable f))
     (if (< f 0) "#<-INF>" "#<+INF>"))
    (t
     (let* ((single-p (single-float-p f))
            (default-is-single (or (eq *read-default-float-format* 'single-float)
                                   (eq *read-default-float-format* 'short-float)))
            (same-as-default (eq single-p default-is-single))
            (neg-p (or (< f 0) (eql f -0.0f0) (eql f -0.0d0)))
            (sgn-str (if neg-p "-" ""))
            (marker (cond (same-as-default "e") (single-p "f") (t "d"))))
       (if (= f 0)
           (if same-as-default
               (%xp-str-cat sgn-str "0.0")
               (%xp-str-cat sgn-str "0.0" marker "0"))
           (multiple-value-bind (dstr exp) (%xp-shortest-float-digits f)
             (let* ((len (length dstr))
                    (body
                     (cond
                       ((and (>= exp 1) (<= exp 7))
                        (if (<= len exp)
                            (%xp-str-cat sgn-str dstr (%xp-zeros-str (- exp len)) ".0")
                            (%xp-str-cat sgn-str (subseq dstr 0 exp) "." (subseq dstr exp))))
                       ((and (>= exp -2) (<= exp 0))
                        (%xp-str-cat sgn-str "0." (%xp-zeros-str (- exp)) dstr))
                       (t
                        (let ((e (1- exp))
                              (frac (if (> len 1) (subseq dstr 1) "0")))
                          (%xp-str-cat sgn-str (subseq dstr 0 1) "." frac
                                       marker (%xp-int-to-str e 10)))))))
               (if (or same-as-default (and (or (< exp -2) (> exp 7))))
                   body
                   (%xp-str-cat body marker "0")))))))))

(defun %xp-write-float (f stream)
  (%xp-emit-raw-string (%xp-format-float f) stream)
  f)

(defun %xp-write-complex (z stream)
  (%xp-emit-raw-string "#C(" stream)
  (%xp-write-object (realpart z) stream *%xp-depth*)
  (%xp-emit-raw-char #\Space stream)
  (%xp-write-object (imagpart z) stream *%xp-depth*)
  (%xp-emit-raw-char #\) stream)
  z)

;;; ---- Characters & Strings ----

(defun %xp-char-needs-hex-p (cp)
  (or (< cp 32) (= cp 127)))

(defun %xp-write-char-obj (ch stream)
  (if (or *print-escape* *print-readably*)
      (progn
        (%xp-emit-raw-string "#\\" stream)
        (if (graphic-char-p ch)
            (%xp-emit-raw-char ch stream)
            (let ((nm (char-name ch)))
              (if nm
                  (%xp-emit-raw-string nm stream)
                  (%xp-emit-raw-char ch stream)))))
      (%xp-emit-raw-char ch stream))
  ch)

(defun %xp-write-string-obj (str stream)
  (let ((n (length str)))
    (if (or *print-escape* *print-readably*)
        (progn
          (%xp-emit-raw-char #\" stream)
          (let ((sb (%xp-fast-str-backing str))
                (run-start 0)
                (i 0))
            (tagbody
             lp
               (when (< i n)
                 (let ((ch (if sb (%prim-char sb i) (char str i))))
                   (when (or (char= ch #\") (char= ch #\\))
                     (when (> i run-start)
                       (%xp-emit-raw-string str stream run-start i))
                     (%xp-emit-raw-char #\\ stream)
                     (%xp-emit-raw-char ch stream)
                     (setq run-start (1+ i))))
                 (setq i (1+ i))
                 (go lp)))
            (when (> n run-start)
              (%xp-emit-raw-string str stream run-start n)))
          (%xp-emit-raw-char #\" stream))
        (%xp-emit-raw-string str stream)))
  str)

;;; ---- Symbols (*print-case*, escaping, package prefixes, *print-gensym*) ----

(defun %xp-alnum-char-p (ch)
  (or (digit-char-p ch 10) (both-case-p ch)))

(defun %xp-apply-print-case (name print-case rt-case)
  (unless (or (eq print-case :upcase) (eq print-case :downcase) (eq print-case :capitalize))
    (%xp-type-error print-case '(member :upcase :downcase :capitalize)))
  (let* ((n (length name))
         (out (make-string n))
         (in-word nil)
         (i 0))
    (tagbody
     lp
       (when (< i n)
         (let* ((ch (char name i))
                (al (%xp-alnum-char-p ch))
                (elig (if (eq rt-case :upcase)
                          (upper-case-p ch)
                          (if (eq rt-case :downcase)
                              (lower-case-p ch)
                              nil))))
           (setf (char out i)
                 (if (not elig)
                     ch
                     (cond
                       ((eq print-case :upcase) (char-upcase ch))
                       ((eq print-case :downcase) (char-downcase ch))
                       (t (if in-word (char-downcase ch) (char-upcase ch))))))
           (setq in-word al))
         (setq i (1+ i))
         (go lp)))
    out))

(defun %xp-potential-number-p (name base)
  (let ((n (length name)))
    (when (= n 0) (return-from %xp-potential-number-p nil))
    (let ((all-dots t)
          (i 0))
      (tagbody
       dot-lp
         (when (< i n)
           (unless (char= (char name i) #\.)
             (setq all-dots nil))
           (setq i (1+ i))
           (go dot-lp)))
      (when all-dots (return-from %xp-potential-number-p t))
      (let* ((start (if (or (char= (char name 0) #\+)
                            (char= (char name 0) #\-))
                        1
                        0))
             (ch-last (char name (1- n))))
        (when (or (= start n)
                  (char= ch-last #\+)
                  (char= ch-last #\-))
          (return-from %xp-potential-number-p nil))
        (let ((ok-int t)
              (has-digit nil)
              (ok-flt (or (not (null (digit-char-p (char name start) 10)))
                          (char= (char name start) #\.)))
              (has-dec-digit nil)
              (j start))
          (tagbody
           chk-lp
             (when (< j n)
               (let ((ch (char name j)))
                 (if (digit-char-p ch base)
                     (setq has-digit t)
                     (unless (or (char= ch #\/) (char= ch #\.))
                       (setq ok-int nil)))
                 (if (digit-char-p ch 10)
                     (setq has-dec-digit t)
                     (unless (member ch '(#\. #\+ #\- #\e #\E #\s #\S #\f #\F #\d #\D #\l #\L)
                                     :test #'char=)
                       (setq ok-flt nil))))
               (setq j (1+ j))
               (go chk-lp)))
          (or (and ok-int has-digit)
              (and ok-flt has-dec-digit)))))))

(defun %xp-needs-bar-escape-p (name rt-case base)
  (let ((n (length name)))
    (when (= n 0) (return-from %xp-needs-bar-escape-p t))
    (when (%xp-potential-number-p name base)
      (return-from %xp-needs-bar-escape-p t))
    (let ((has-u nil)
          (has-l nil)
          (bad nil)
          (i 0))
      (tagbody
       lp
         (when (and (not bad) (< i n))
           (let* ((ch (char name i))
                  (cp (char-code ch)))
             (when (upper-case-p ch) (setq has-u t))
             (when (lower-case-p ch) (setq has-l t))
             (when (or (<= cp 32) (= cp 127)
                       (member ch '(#\" #\' #\( #\) #\, #\: #\; #\\ #\` #\|) :test #'char=)
                       (and (= i 0) (char= ch #\#))
                       (and (eq rt-case :upcase) (lower-case-p ch))
                       (and (eq rt-case :downcase) (upper-case-p ch)))
               (setq bad t)))
           (setq i (1+ i))
           (go lp)))
      (or bad (and (eq rt-case :invert) has-u has-l)))))

(defun %xp-format-symbol-name (name escape-p)
  (let* ((rt-case (if *print-readably*
                      :upcase
                      (if (and (fboundp 'readtable-case)
                               (fboundp 'boundp)
                               (funcall (fdefinition 'boundp) '*readtable*))
                          (funcall (fdefinition 'readtable-case) (symbol-value '*readtable*))
                          :upcase)))
         (base (%xp-validate-base))
         (pc *print-case*))
    (cond
      ((and escape-p (%xp-needs-bar-escape-p name rt-case base))
       (let ((out (%xp-make-char-buf))
             (n (length name))
             (i 0))
         (vector-push-extend #\| out)
         (tagbody
          lp
            (when (< i n)
              (let ((ch (char name i)))
                (when (or (char= ch #\|) (char= ch #\\))
                  (vector-push-extend #\\ out))
                (vector-push-extend ch out))
              (setq i (1+ i))
              (go lp)))
         (vector-push-extend #\| out)
         (let ((res (make-string (length out))))
           (dotimes (k (length out) res)
             (setf (char res k) (char out k))))))
      ((eq rt-case :preserve) name)
      ((eq rt-case :invert)
       (let ((n (length name))
             (has-u nil)
             (has-l nil)
             (i 0))
         (tagbody
          lp
            (when (< i n)
              (let ((ch (char name i)))
                (when (upper-case-p ch) (setq has-u t))
                (when (lower-case-p ch) (setq has-l t)))
              (setq i (1+ i))
              (go lp)))
         (cond
           ((and has-u (not has-l)) (string-downcase name))
           ((and has-l (not has-u)) (string-upcase name))
           (t name))))
      (t (%xp-apply-print-case name pc rt-case)))))

(defun %xp-extract-pkg-name-from-str (raw)
  ;; Extract name from "#<PACKAGE \"FOO\">"
  (let ((n (length raw))
        (q1 nil)
        (q2 nil)
        (i 0))
    (tagbody
     lp
       (when (< i n)
         (when (char= (char raw i) #\")
           (if (null q1) (setq q1 i) (setq q2 i)))
         (setq i (1+ i))
         (go lp)))
    (if (and q1 q2 (> q2 q1))
        (subseq raw (1+ q1) q2)
        nil)))

(defun %xp-symbol-pkg-info (sym)
  ;; Returns (values pkg-name pkg-obj-or-nil uninterned-p)
  (cond
    ((null sym) (values "COMMON-LISP" (%xp-prim-symbol-package nil) nil))
    ((eq sym t) (values "COMMON-LISP" (%xp-prim-symbol-package t) nil))
    ((keywordp sym) (values "KEYWORD" (%xp-prim-symbol-package sym) nil))
    ((%xp-compiled-runtime-p)
     (let ((p (%xp-prim-symbol-package sym)))
       (if (null p)
           (values nil nil t)
           (let ((pname (if (fboundp 'package-name)
                            (funcall (fdefinition 'package-name) p)
                            (%xp-extract-pkg-name-from-str (%xp-prim-prin1-to-string p)))))
             (values (or pname "COMMON-LISP-USER") p nil)))))
    (t
     (let* ((raw (%xp-prim-prin1-to-string sym))
            (sname (symbol-name sym))
            (rlen (length raw))
            (slen (length sname)))
       (cond
         ((and (>= rlen 2) (char= (char raw 0) #\#) (char= (char raw 1) #\:))
          (values nil nil t))
         ((and (>= rlen (+ slen 2))
               (char= (char raw (- rlen slen 2)) #\:)
               (char= (char raw (- rlen slen 1)) #\:))
          (values (subseq raw 0 (- rlen slen 2)) nil nil))
         (t (values "COMMON-LISP-USER" nil nil)))))))

(defun %xp-write-symbol (sym stream)
  (let* ((escape-p (or *print-escape* *print-readably*))
         (sname (symbol-name sym))
         (fmt-name (%xp-format-symbol-name sname escape-p)))
    (multiple-value-bind (pkg-name pkg-obj uninterned-p) (%xp-symbol-pkg-info sym)
      (cond
        ((not escape-p)
         (%xp-emit-raw-string fmt-name stream))
        (uninterned-p
         (when (or *print-gensym* *print-readably*)
           (%xp-emit-raw-string "#:" stream))
         (%xp-emit-raw-string fmt-name stream))
        ((string= pkg-name "KEYWORD")
         (%xp-emit-raw-char #\: stream)
         (%xp-emit-raw-string fmt-name stream))
        (t
         (let ((accessible
                (if (fboundp 'find-symbol)
                    (multiple-value-bind (found status)
                        (funcall (fdefinition 'find-symbol) sname)
                      (and status (eq found sym)))
                    (or (string= pkg-name "COMMON-LISP")
                        (string= pkg-name "COMMON-LISP-USER")
                        (string= pkg-name "CL-USER")))))
           (if accessible
               (%xp-emit-raw-string fmt-name stream)
               (let ((sep (if (and pkg-obj (fboundp 'find-symbol))
                              (multiple-value-bind (_f st)
                                  (funcall (fdefinition 'find-symbol) sname pkg-obj)
                                (declare (ignore _f))
                                (if (eq st :external) ":" "::"))
                              "::")))
                 (%xp-emit-raw-string (%xp-format-symbol-name pkg-name t) stream)
                 (%xp-emit-raw-string sep stream)
                 (%xp-emit-raw-string fmt-name stream)))))))
    sym))

;;; ---- Compound Types & Predicates ----

(defun %xp-clos-instance-p (obj)
  (cond
    (*%clos-instance-p-hook*
     (funcall *%clos-instance-p-hook* obj))
    ((and (not (%struct-instance-p obj))
          (simple-vector-p obj)
          (= (length obj) 5)
          (symbolp (svref obj 0))
          (string= (symbol-name (svref obj 0)) "%__RLISP-CLOS-INSTANCE__"))
     t)
    ((and (%xp-compiled-runtime-p)
          (fboundp 'print-object)
          (not (or (null obj) (consp obj) (symbolp obj) (numberp obj)
                   (characterp obj) (arrayp obj) (hash-table-p obj)
                   (functionp obj) (streamp obj) (pathnamep obj)
                   (random-state-p obj) (packagep obj) (%struct-instance-p obj))))
     t)
    (t nil)))

(defun %xp-real-array-p (obj)
  (and (arrayp obj)
       (not (pathnamep obj))
       (not (hash-table-p obj))
       (not (random-state-p obj))
       (not (%struct-instance-p obj))
       (not (%xp-clos-instance-p obj))))

(defun %xp-real-vector-p (obj)
  (and (arrayp obj)
       (not (stringp obj))
       (not (bit-vector-p obj))
       (= (array-rank obj) 1)
       (not (pathnamep obj))
       (not (hash-table-p obj))
       (not (random-state-p obj))
       (not (%struct-instance-p obj))
       (not (%xp-clos-instance-p obj))))

(defun %xp-write-bit-vector (bv stream)
  (if (or *print-array* *print-readably*)
      (let ((n (length bv))
            (i 0))
        (%xp-emit-raw-string "#*" stream)
        (tagbody
         lp
           (when (< i n)
             (%xp-emit-raw-char (if (= (bit bv i) 1) #\1 #\0) stream)
             (setq i (1+ i))
             (go lp))))
      (progn
        (%xp-emit-raw-string "#<BIT-VECTOR " stream)
        (%xp-emit-raw-string (%xp-int-to-str (length bv) 10) stream)
        (%xp-emit-raw-char #\> stream)))
  bv)

(defun %xp-dims-readable-p (dims)
  (let ((seen-zero nil)
        (ok t)
        (cur dims))
    (tagbody
     lp
       (when (and ok (consp cur))
         (if (= (car cur) 0)
             (setq seen-zero t)
             (when seen-zero
               (setq ok nil)))
         (setq cur (cdr cur))
         (go lp)))
    ok))

(defun %xp-write-vector (vec stream depth)
  (when (and *print-readably* (not (eq (array-element-type vec) t)))
    (%signal-print-not-readable vec))
  (if (not (or *print-array* *print-readably*))
      (progn
        (%xp-emit-raw-string "#<VECTOR " stream)
        (%xp-emit-raw-string (%xp-int-to-str (length vec) 10) stream)
        (%xp-emit-raw-char #\> stream))
      (if (and (not *print-readably*) *print-level* (>= depth *print-level*))
          (%xp-emit-raw-char #\# stream)
          (let* ((n (length vec))
                 (max-len (if (and (not *print-readably*) *print-length*)
                              *print-length*
                              n))
                 (limit (min n max-len)))
            (%xp-emit-raw-string "#(" stream)
            (let ((i 0))
              (tagbody
               lp
                 (when (< i limit)
                   (when (> i 0) (%xp-emit-raw-char #\Space stream))
                   (%xp-write-object (aref vec i) stream (1+ depth))
                   (setq i (1+ i))
                   (go lp))))
            (when (> n limit)
              (when (> limit 0) (%xp-emit-raw-char #\Space stream))
              (%xp-emit-raw-string "..." stream))
            (%xp-emit-raw-char #\) stream))))
  vec)

(defun %xp-write-multi-array (arr stream depth)
  (when *print-readably*
    (unless (and (eq (array-element-type arr) t)
                 (%xp-dims-readable-p (array-dimensions arr)))
      (%signal-print-not-readable arr)))
  (if (not (or *print-array* *print-readably*))
      (let ((dims (array-dimensions arr)))
        (%xp-emit-raw-string "#<ARRAY " stream)
        (if (null dims)
            (%xp-emit-raw-char #\0 stream)
            (let ((first-p t))
              (dolist (d dims)
                (if first-p (setq first-p nil) (%xp-emit-raw-char #\x stream))
                (%xp-emit-raw-string (%xp-int-to-str d 10) stream))))
        (%xp-emit-raw-char #\> stream))
      (if (and (not *print-readably*) *print-level* (>= depth *print-level*))
          (%xp-emit-raw-char #\# stream)
          (let ((rank (array-rank arr))
                (dims (array-dimensions arr))
                (max-len (if (not *print-readably*) *print-length* nil))
                (max-lvl (if (not *print-readably*) *print-level* nil)))
            (%xp-emit-raw-char #\# stream)
            (%xp-emit-raw-string (%xp-int-to-str rank 10) stream)
            (%xp-emit-raw-char #\A stream)
            (labels ((prod-dims (ds)
                       (let ((acc 1))
                         (dolist (x ds acc) (setq acc (* acc x)))))
                     (emit-nested (cur-depth ds off)
                       (if (null ds)
                           (progn
                             (%xp-write-object (row-major-aref arr off) stream cur-depth)
                             (1+ off))
                           (let ((d (car ds))
                                 (rest-ds (cdr ds)))
                             (if (and max-lvl (>= cur-depth max-lvl))
                                 (progn
                                   (%xp-emit-raw-char #\# stream)
                                   (+ off (* d (prod-dims rest-ds))))
                                 (let ((limit (if max-len (min d max-len) d))
                                       (cur-off off)
                                       (i 0))
                                   (%xp-emit-raw-char #\( stream)
                                   (tagbody
                                    lp
                                      (when (< i limit)
                                        (when (> i 0) (%xp-emit-raw-char #\Space stream))
                                        (setq cur-off (emit-nested (1+ cur-depth) rest-ds cur-off))
                                        (setq i (1+ i))
                                        (go lp)))
                                   (when (> d limit)
                                     (when (> limit 0) (%xp-emit-raw-char #\Space stream))
                                     (%xp-emit-raw-string "..." stream)
                                     (setq cur-off (+ cur-off (* (- d limit) (prod-dims rest-ds)))))
                                   (%xp-emit-raw-char #\) stream)
                                   cur-off))))))
              (emit-nested depth dims 0)))))
  arr)

(defun %xp-write-cons (cell stream depth)
  (if (and (not *print-readably*) *print-level* (>= depth *print-level*))
      (%xp-emit-raw-char #\# stream)
      (let ((max-len (if (not *print-readably*) *print-length* nil)))
        (%xp-emit-raw-char #\( stream)
        (if (and max-len (<= max-len 0))
            (%xp-emit-raw-string "..." stream)
            (progn
              (%xp-write-object (car cell) stream (1+ depth))
              (let ((cur (cdr cell))
                    (idx 1))
                (tagbody
                 lp
                   (cond
                     ((null cur) nil)
                     ((and (consp cur) (not (%xp-circle-lookup cur)))
                      (if (and max-len (>= idx max-len))
                          (%xp-emit-raw-string " ..." stream)
                          (progn
                            (%xp-emit-raw-char #\Space stream)
                            (%xp-write-object (car cur) stream (1+ depth))
                            (setq cur (cdr cur))
                            (setq idx (1+ idx))
                            (go lp))))
                     (t
                      (%xp-emit-raw-string " . " stream)
                      (%xp-write-object cur stream (1+ depth))))))))
        (%xp-emit-raw-char #\) stream)))
  cell)

(defun %xp-write-struct (obj stream depth)
  (let ((desc (%ds-find-desc (%struct-type obj))))
    (cond
      ((and desc (%ds-desc-print-function desc))
       (funcall (%ds-desc-print-function desc) obj stream depth))
      ((and desc (%ds-desc-print-object desc))
       (funcall (%ds-desc-print-object desc) obj stream))
      ((and (not *print-readably*) *print-level* (>= depth *print-level*))
       (%xp-emit-raw-char #\# stream))
      (desc
       (let ((slots-vec (%struct-slots obj))
             (sds (%ds-desc-slots desc))
             (max-len (if (not *print-readably*) *print-length* nil))
             (idx 0))
         (%xp-emit-raw-string "#S(" stream)
         (let ((*print-escape* t))
           (%xp-write-symbol (%struct-type obj) stream))
         (tagbody
          lp
            (when (consp sds)
              (if (and max-len (>= idx max-len))
                  (%xp-emit-raw-string " ..." stream)
                  (let ((sd (car sds)))
                    (%xp-emit-raw-string " :" stream)
                    (%xp-emit-raw-string
                     (%xp-format-symbol-name (symbol-name (%ds-slot-name sd)) t)
                     stream)
                    (%xp-emit-raw-char #\Space stream)
                    (%xp-write-object (svref slots-vec (%ds-slot-index sd))
                                      stream (1+ depth))
                    (setq idx (1+ idx))
                    (setq sds (cdr sds))
                    (go lp)))))
         (%xp-emit-raw-char #\) stream)))
      (t
       (when *print-readably* (%signal-print-not-readable obj))
       (%xp-emit-raw-string "#<STRUCT " stream)
       (%xp-emit-raw-string (symbol-name (%struct-type obj)) stream)
       (%xp-emit-raw-char #\> stream))))
  obj)

(defun %xp-write-clos (obj stream)
  (cond
    (*%clos-print-object-hook*
     (funcall *%clos-print-object-hook* obj stream))
    ((fboundp 'print-object)
     (funcall (fdefinition 'print-object) obj stream))
    (t
     (when *print-readably* (%signal-print-not-readable obj))
     (%xp-emit-raw-string "#<STANDARD-OBJECT>" stream)))
  obj)

(defun %xp-write-pathname (pn stream)
  (let ((ns (namestring pn)))
    (when *print-readably*
      (let ((rt-pn (ignore-errors (parse-namestring ns))))
        (unless (and (pathnamep rt-pn) (equal pn rt-pn))
          (%signal-print-not-readable pn))))
    (if (or *print-escape* *print-readably*)
        (progn
          (%xp-emit-raw-string "#P" stream)
          (let ((*print-escape* t))
            (%xp-write-string-obj ns stream)))
        (%xp-emit-raw-string ns stream)))
  pn)

(defun %xp-write-unreadable-default (obj stream)
  (when (random-state-p obj)
    (if (and (%xp-compiled-runtime-p) (fboundp '%random-state-to-string))
        (progn
          (%xp-emit-raw-string "#S(" stream)
          (let ((*print-escape* t))
            (%xp-write-symbol 'random-state stream))
          (%xp-emit-raw-string " :" stream)
          (%xp-emit-raw-string (%xp-format-symbol-name "STATE" t) stream)
          (%xp-emit-raw-char #\Space stream)
          (let ((*print-escape* t))
            (%xp-write-string-obj (funcall (fdefinition '%random-state-to-string) obj) stream))
          (%xp-emit-raw-char #\) stream)
          (return-from %xp-write-unreadable-default obj))
        (progn
          (when *print-readably* (%signal-print-not-readable obj))
          (%xp-emit-raw-string "#<RANDOM-STATE>" stream)
          (return-from %xp-write-unreadable-default obj))))
  (when *print-readably*
    (%signal-print-not-readable obj))
  (cond
    ((hash-table-p obj)
     (%xp-emit-raw-string "#<HASH-TABLE :" stream)
     (%xp-emit-raw-string (symbol-name (hash-table-test obj)) stream)
     (%xp-emit-raw-string " (" stream)
     (%xp-emit-raw-string (%xp-int-to-str (hash-table-count obj) 10) stream)
     (%xp-emit-raw-string ")>" stream))
    ((random-state-p obj)
     (%xp-emit-raw-string "#<RANDOM-STATE>" stream))
    ((%xp-compiled-runtime-p)
     (%xp-emit-raw-string (%xp-prim-prin1-to-string obj) stream))
    ((functionp obj)
     (%xp-emit-raw-string (%xp-prim-prin1-to-string obj) stream))
    ((streamp obj)
     (%xp-emit-raw-string "#<STREAM>" stream))
    (t
     (%xp-emit-raw-string "#<UNREADABLE>" stream)))
  obj)

;;; ---- PRINT-UNREADABLE-OBJECT Macro (CLHS §22.4.10) ----

(defun %xp-obj-identity-str (obj)
  (cond
    ((%xp-compiled-runtime-p)
     (%xp-int-to-str (logand (%xp-prim-sxhash obj) #xFFFFFFFF) 16))
    ((or (consp obj) (arrayp obj) (%struct-instance-p obj) (%xp-clos-instance-p obj))
     "1000")
    (t
     (let* ((raw (%xp-prim-prin1-to-string obj))
            (n (length raw))
            (h 5381)
            (i 0))
       (tagbody
        lp
          (when (< i n)
            (setq h (logand (+ (* h 33) (char-code (char raw i))) #xFFFFFFFF))
            (setq i (1+ i))
            (go lp)))
       (%xp-int-to-str h 16)))))

(defun %xp-print-unreadable-object-fn (object stream type identity body-fn)
  (let ((s (%xp-resolve-dest stream)))
    (when *print-readably*
      (%signal-print-not-readable object))
    (write-string "#<" s)
    (when type
      (let ((*print-escape* nil)
            (*print-readably* nil))
        (write (type-of object) :stream s))
      (write-char #\Space s))
    (when body-fn
      (funcall body-fn s))
    (when identity
      (when (or body-fn (not type))
        (write-char #\Space s))
      (write-char #\{ s)
      (write-string (%xp-obj-identity-str object) s)
      (write-char #\} s))
    (write-char #\> s)
    nil))

(defmacro print-unreadable-object ((object stream &key type identity) &body body)
  (let ((obj-v (gensym "OBJ"))
        (strm-v (gensym "STRM")))
    `(let ((,obj-v ,object)
           (,strm-v ,stream))
       (%xp-print-unreadable-object-fn
        ,obj-v ,strm-v ,type ,identity
        ,(if body
             `(lambda (,strm-v)
                (declare (ignorable ,strm-v))
                ,@body)
             nil)))))

;;; ---- Two-pass *print-circle* Scanner ----

(defun %xp-circle-scan (obj depth)
  (when (and (not *print-readably*) *print-level* (> depth *print-level*))
    (return-from %xp-circle-scan nil))
  (when (%xp-circle-trackable-p obj)
    (let ((prev (gethash obj *%circle-scan-seen*)))
      (when prev
        (setf (gethash obj *%circle-scan-seen*) 2)
        (return-from %xp-circle-scan nil))
      (setf (gethash obj *%circle-scan-seen*) 1)))
  (cond
    ((consp obj)
     (unless (and (not *print-readably*) *print-level* (>= depth *print-level*))
       (let ((max-len (if (not *print-readably*) *print-length* nil)))
         (unless (and max-len (<= max-len 0))
           (%xp-circle-scan (car obj) (1+ depth))
           (let ((cur (cdr obj))
                 (idx 1))
             (tagbody
              lp
                (cond
                  ((null cur) nil)
                  ((consp cur)
                   (if (and max-len (>= idx max-len))
                       nil
                       (let ((seen (gethash cur *%circle-scan-seen*)))
                         (if seen
                             (setf (gethash cur *%circle-scan-seen*) 2)
                             (progn
                               (setf (gethash cur *%circle-scan-seen*) 1)
                               (%xp-circle-scan (car cur) (1+ depth))
                               (setq cur (cdr cur))
                               (setq idx (1+ idx))
                               (go lp))))))
                  (t
                   (%xp-circle-scan cur (1+ depth))))))))))
    ((%struct-instance-p obj)
     (let ((desc (%ds-find-desc (%struct-type obj))))
       (cond
         ((and desc (or (%ds-desc-print-function desc) (%ds-desc-print-object desc)))
          (let ((scan-s (make-%xp-scan-stream))
                (*%circle-scanning* t))
            (if (%ds-desc-print-function desc)
                (funcall (%ds-desc-print-function desc) obj scan-s depth)
                (funcall (%ds-desc-print-object desc) obj scan-s))))
         (desc
          (unless (and (not *print-readably*) *print-level* (>= depth *print-level*))
            (let ((slots (%struct-slots obj))
                  (n (length (%struct-slots obj)))
                  (i 0))
              (tagbody
               lp
                 (when (< i n)
                   (%xp-circle-scan (svref slots i) (1+ depth))
                   (setq i (1+ i))
                   (go lp)))))))))
    ((%xp-clos-instance-p obj)
     (let ((scan-s (make-%xp-scan-stream))
           (*%circle-scanning* t))
       (cond
         (*%clos-print-object-hook* (funcall *%clos-print-object-hook* obj scan-s))
         ((fboundp 'print-object) (funcall (fdefinition 'print-object) obj scan-s))
         (t nil))))
    ((or (pathnamep obj) (hash-table-p obj) (random-state-p obj)
         (stringp obj) (bit-vector-p obj))
     nil)
    ((%xp-real-vector-p obj)
     (when (or *print-array* *print-readably*)
       (unless (and (not *print-readably*) *print-level* (>= depth *print-level*))
         (let* ((n (length obj))
                (limit (if (and (not *print-readably*) *print-length*)
                           (min n *print-length*)
                           n))
                (i 0))
           (tagbody
            lp
              (when (< i limit)
                (%xp-circle-scan (aref obj i) (1+ depth))
                (setq i (1+ i))
                (go lp)))))))
    ((%xp-real-array-p obj)
     (when (or *print-array* *print-readably*)
       (unless (and (not *print-readably*) *print-level* (>= depth *print-level*))
         (let ((tot (array-total-size obj))
               (i 0))
           (tagbody
            lp
              (when (< i tot)
                (%xp-circle-scan (row-major-aref obj i) (1+ depth))
                (setq i (1+ i))
                (go lp)))))))
    (t nil)))

(defun %xp-build-circle-table (root)
  (let ((seen (make-hash-table :test 'eq))
        (tbl (make-hash-table :test 'eq))
        (any nil))
    (let ((*%circle-scan-seen* seen))
      (%xp-circle-scan root 0))
    (maphash (lambda (k v)
               (when (> v 1)
                 (setf (gethash k tbl) 0)
                 (setq any t)))
             seen)
    (if any tbl nil)))

;;; ---- PPRINT-DISPATCH Tables & Standard Pretty Dispatchers ----

(defstruct (%pprint-dispatch-table (:conc-name %ppd-) (:predicate %pprint-dispatch-table-p))
  (entries nil)
  (cons-eql-ht nil)
  (other-entries nil)
  (has-custom-other nil))

(defvar *%xp-std-vector-type* '(and vector (not string) (not bit-vector)))

(defvar *%standard-pprint-dispatch*
  (if (cl::%ctrl-compiled-runtime-p)
      nil
      (make-%pprint-dispatch-table :entries nil)))

(defun %xp-resolve-dispatch-table (table)
  (unless *%xp-initialized* (%xp-ensure-init))
  (cond
    ((null table) *%standard-pprint-dispatch*)
    ((%pprint-dispatch-table-p table) table)
    (t (%xp-type-error table '(or null %pprint-dispatch-table)))))

(defun copy-pprint-dispatch (&optional (table nil table-p))
  (unless *%xp-initialized* (%xp-ensure-init))
  (let ((src (%xp-resolve-dispatch-table (if table-p table *print-pprint-dispatch*))))
    (make-%pprint-dispatch-table
     :entries (%ppd-entries src)
     :cons-eql-ht (%ppd-cons-eql-ht src)
     :other-entries (%ppd-other-entries src)
     :has-custom-other (%ppd-has-custom-other src))))

(defun %xp-cons-eql-type-p (type-spec)
  (and (consp type-spec)
       (eq (car type-spec) 'cons)
       (consp (cdr type-spec))
       (null (cddr type-spec))
       (consp (cadr type-spec))
       (eq (caadr type-spec) 'eql)
       (consp (cdadr type-spec))
       (null (cddadr type-spec))))

(defun %xp-rebuild-ppd-index (table)
  (let ((ht (make-hash-table :test #'eql))
        (others nil)
        (custom nil))
    (dolist (e (%ppd-entries table))
      (let ((ts (car e)))
        (if (%xp-cons-eql-type-p ts)
            (setf (gethash (cadadr ts) ht) e)
            (progn
              (unless (or (eq ts 'cons) (equal ts *%xp-std-vector-type*))
                (setq custom t))
              (push e others)))))
    (setf (%ppd-cons-eql-ht table) ht)
    (setf (%ppd-other-entries table) (nreverse others))
    (setf (%ppd-has-custom-other table) custom)))

(defun set-pprint-dispatch (type-specifier function &optional (priority 0)
                                                              (table nil table-p))
  (%xp-ensure-init)
  (let ((table (if table-p table *print-pprint-dispatch*)))
    (unless (realp priority)
      (%xp-type-error priority 'real))
    (unless (%pprint-dispatch-table-p table)
      (%xp-type-error table '%pprint-dispatch-table))
    (when (and function (not (functionp function)) (not (symbolp function)))
      (%xp-type-error function '(or null function symbol)))
    (let ((entries (remove-if (lambda (e) (equal (car e) type-specifier))
                              (%ppd-entries table))))
      (when function
        (let ((fn (if (symbolp function) (fdefinition function) function)))
          (setq entries (cons (list type-specifier fn priority) entries))))
      (setf (%ppd-entries table) entries)
      (%xp-rebuild-ppd-index table)))
  nil)

(defun %xp-dispatch-typep (object type-spec)
  ;; Fast-path common dispatch patterns and avoid vector/array false positives in ClInterp.
  (cond
    ((eq type-spec 'cons) (consp object))
    ((eq type-spec *%xp-std-vector-type*) (%xp-real-vector-p object))
    ((eq type-spec 't) t)
    ((eq type-spec 'null) (null object))
    ((eq type-spec 'symbol) (symbolp object))
    ((eq type-spec 'integer) (integerp object))
    ((eq type-spec 'number) (numberp object))
    ((eq type-spec 'character) (characterp object))
    ((eq type-spec 'string) (stringp object))
    ((eq type-spec 'bit-vector) (bit-vector-p object))
    ((and (consp type-spec)
          (eq (car type-spec) 'and)
          (equal type-spec *%xp-std-vector-type*))
     (%xp-real-vector-p object))
    ((%xp-cons-eql-type-p type-spec)
     (and (consp object) (eql (car object) (cadadr type-spec))))
    ((or (pathnamep object) (hash-table-p object) (random-state-p object)
         (%struct-instance-p object) (%xp-clos-instance-p object))
     (cond
       ((or (eq type-spec 'vector) (eq type-spec 'array)
            (eq type-spec 'simple-vector) (eq type-spec 'simple-array))
        nil)
       ((and (consp type-spec)
             (member (car type-spec) '(array simple-array vector simple-vector) :test #'eq))
        nil)
       ((and (consp type-spec) (eq (car type-spec) 'and))
        (let ((ok t))
          (dolist (sub (cdr type-spec) ok)
            (unless (%xp-dispatch-typep object sub)
              (setq ok nil)
              (return nil)))))
       (t (typep object type-spec))))
    (t (typep object type-spec))))

(defun %xp-more-specific-type-p (t1 t2)
  ;; True iff t1 is strictly a subtype of t2.
  (cond
    ((and (eq t2 'cons) (consp t1) (eq (car t1) 'cons)) t)
    ((and (eq t1 'cons) (consp t2) (eq (car t2) 'cons)) nil)
    (t
     (multiple-value-bind (sub12 cert12) (subtypep t1 t2)
       (and sub12 cert12
            (multiple-value-bind (sub21 cert21) (subtypep t2 t1)
              (or (not sub21) (not cert21))))))))

(defun %xp-default-nonpretty-printer (stream object)
  (let ((*print-pretty* nil))
    (%xp-write-object object stream *%xp-depth*)))

(defun %xp-lookup-pprint-dispatch (object table)
  (let ((tbl (%xp-resolve-dispatch-table table))
        (best-type nil)
        (best-fn nil)
        (best-prio nil))
    (when (consp object)
      (let ((ht (%ppd-cons-eql-ht tbl)))
        (when ht
          (let ((e (gethash (car object) ht)))
            (when e
              (setq best-type (car e) best-fn (cadr e) best-prio (caddr e)))))))
    (dolist (entry (%ppd-other-entries tbl))
      (let ((ts (car entry))
            (fn (cadr entry))
            (pr (caddr entry)))
        (when (%xp-dispatch-typep object ts)
          (cond
            ((null best-fn)
             (setq best-type ts best-fn fn best-prio pr))
            ((> pr best-prio)
             (setq best-type ts best-fn fn best-prio pr))
            ((= pr best-prio)
             (when (%xp-more-specific-type-p ts best-type)
               (setq best-type ts best-fn fn best-prio pr)))))))
    (if best-fn
        (values best-fn t)
        (values #'%xp-default-nonpretty-printer nil))))

(defun pprint-dispatch (object &optional (table nil table-p))
  (%xp-ensure-init)
  (%xp-lookup-pprint-dispatch object (if table-p table *print-pprint-dispatch*)))

;;; ---- Standard Pretty-Printer Dispatch Functions ----

(defun %xp-std-pprint-cons (stream list)
  (pprint-fill stream list t))

(defun %xp-std-pprint-quote (stream list)
  (if (and (consp (cdr list)) (null (cddr list)))
      (progn
        (write-char #\' stream)
        (write (cadr list) :stream stream))
      (pprint-fill stream list t)))

(defun %xp-std-pprint-function (stream list)
  (if (and (consp (cdr list)) (null (cddr list)))
      (progn
        (write-string "#'" stream)
        (write (cadr list) :stream stream))
      (pprint-fill stream list t)))

(defun %xp-std-pprint-vector (stream vec)
  (if (not (or *print-array* *print-readably*))
      (progn
        (write-string "#<VECTOR " stream)
        (write-string (%xp-int-to-str (length vec) 10) stream)
        (write-char #\> stream))
      (let ((n (length vec)))
        (pprint-logical-block (stream nil :prefix "#(" :suffix ")")
          (let ((max-len (if (and (not *print-readably*) *print-length*)
                             *print-length*
                             n))
                (i 0))
            (let ((limit (min n max-len)))
              (tagbody
               lp
                 (when (< i limit)
                   (when (> i 0)
                     (write-char #\Space stream)
                     (pprint-newline :fill stream))
                   (write (aref vec i) :stream stream)
                   (setq i (1+ i))
                   (go lp)))
              (when (> n limit)
                (when (> limit 0)
                  (write-char #\Space stream)
                  (pprint-newline :fill stream))
                (write-string "..." stream))))))))

(defun %xp-std-pprint-body-form (stream list n-header-args)
  (pprint-logical-block (stream list :prefix "(" :suffix ")")
    (pprint-exit-if-list-exhausted)
    (write (pprint-pop) :stream stream)
    (pprint-indent :block 1 stream)
    (let ((i 0))
      (tagbody
       hdr
         (when (< i n-header-args)
           (pprint-exit-if-list-exhausted)
           (write-char #\Space stream)
           (pprint-newline :miser stream)
           (write (pprint-pop) :stream stream)
           (setq i (1+ i))
           (go hdr))))
    (tagbody
     body-lp
       (pprint-exit-if-list-exhausted)
       (write-char #\Space stream)
       (pprint-newline :linear stream)
       (write (pprint-pop) :stream stream)
       (go body-lp))))

(defun %xp-std-pprint-let (stream list)
  (pprint-logical-block (stream list :prefix "(" :suffix ")")
    (pprint-exit-if-list-exhausted)
    (write (pprint-pop) :stream stream)
    (pprint-indent :block 1 stream)
    (pprint-exit-if-list-exhausted)
    (write-char #\Space stream)
    (pprint-newline :miser stream)
    (let ((bindings (pprint-pop)))
      (if (listp bindings)
          (pprint-logical-block (stream bindings :prefix "(" :suffix ")")
            (pprint-exit-if-list-exhausted)
            (tagbody
             blp
               (write (pprint-pop) :stream stream)
               (pprint-exit-if-list-exhausted)
               (write-char #\Space stream)
               (pprint-newline :linear stream)
               (go blp)))
          (write bindings :stream stream)))
    (tagbody
     body-lp
       (pprint-exit-if-list-exhausted)
       (write-char #\Space stream)
       (pprint-newline :linear stream)
       (write (pprint-pop) :stream stream)
       (go body-lp))))

(defun %xp-std-pprint-cond (stream list)
  (pprint-logical-block (stream list :prefix "(" :suffix ")")
    (pprint-exit-if-list-exhausted)
    (write (pprint-pop) :stream stream)
    (pprint-indent :block 1 stream)
    (tagbody
     lp
       (pprint-exit-if-list-exhausted)
       (write-char #\Space stream)
       (pprint-newline :linear stream)
       (let ((clause (pprint-pop)))
         (if (listp clause)
             (pprint-logical-block (stream clause :prefix "(" :suffix ")")
               (pprint-exit-if-list-exhausted)
               (write (pprint-pop) :stream stream)
               (pprint-indent :block 1 stream)
               (tagbody
                clp
                  (pprint-exit-if-list-exhausted)
                  (write-char #\Space stream)
                  (pprint-newline :linear stream)
                  (write (pprint-pop) :stream stream)
                  (go clp)))
             (write clause :stream stream)))
       (go lp))))

(defun %xp-std-pprint-if (stream list)
  (pprint-logical-block (stream list :prefix "(" :suffix ")")
    (pprint-exit-if-list-exhausted)
    (write (pprint-pop) :stream stream)
    (pprint-indent :current 1 stream)
    (pprint-exit-if-list-exhausted)
    (write-char #\Space stream)
    (write (pprint-pop) :stream stream)
    (tagbody
     lp
       (pprint-exit-if-list-exhausted)
       (write-char #\Space stream)
       (pprint-newline :linear stream)
       (write (pprint-pop) :stream stream)
       (go lp))))

(defun %xp-std-pprint-progn (stream list)
  (pprint-logical-block (stream list :prefix "(" :suffix ")")
    (pprint-exit-if-list-exhausted)
    (write (pprint-pop) :stream stream)
    (pprint-indent :block 1 stream)
    (tagbody
     lp
       (pprint-exit-if-list-exhausted)
       (write-char #\Space stream)
       (pprint-newline :linear stream)
       (write (pprint-pop) :stream stream)
       (go lp))))

(defun %xp-std-pprint-setq (stream list)
  (pprint-logical-block (stream list :prefix "(" :suffix ")")
    (pprint-exit-if-list-exhausted)
    (write (pprint-pop) :stream stream)
    (pprint-indent :current 1 stream)
    (tagbody
     lp
       (pprint-exit-if-list-exhausted)
       (write-char #\Space stream)
       (pprint-newline :fill stream)
       (write (pprint-pop) :stream stream)
       (pprint-exit-if-list-exhausted)
       (write-char #\Space stream)
       (pprint-newline :linear stream)
       (write (pprint-pop) :stream stream)
       (go lp))))

(defun %xp-init-standard-dispatch ()
  (let ((tbl *%standard-pprint-dispatch*)
        (entries nil))
    (flet ((add-entry (ts fn)
             (push (list ts fn 0) entries)))
      (add-entry 'cons #'%xp-std-pprint-cons)
      (add-entry *%xp-std-vector-type* #'%xp-std-pprint-vector)
      (add-entry '(cons (eql quote)) #'%xp-std-pprint-quote)
      (add-entry '(cons (eql function)) #'%xp-std-pprint-function)
      (dolist (sym '(defun defmacro defmethod defgeneric defclass defstruct deftype))
        (add-entry `(cons (eql ,sym))
                   (lambda (s l) (%xp-std-pprint-body-form s l 2))))
      (dolist (sym '(lambda when unless block catch defvar defparameter defconstant
                     case ecase ccase typecase etypecase ctypecase
                     dolist dotimes unwind-protect locally the eval-when))
        (add-entry `(cons (eql ,sym))
                   (lambda (s l) (%xp-std-pprint-body-form s l 1))))
      (dolist (sym '(multiple-value-bind destructuring-bind))
        (add-entry `(cons (eql ,sym))
                   (lambda (s l) (%xp-std-pprint-body-form s l 2))))
      (dolist (sym '(let let* flet labels macrolet symbol-macrolet))
        (add-entry `(cons (eql ,sym)) #'%xp-std-pprint-let))
      (add-entry '(cons (eql cond)) #'%xp-std-pprint-cond)
      (add-entry '(cons (eql if)) #'%xp-std-pprint-if)
      (dolist (sym '(progn and or))
        (add-entry `(cons (eql ,sym)) #'%xp-std-pprint-progn))
      (dolist (sym '(setq setf psetq psetf))
        (add-entry `(cons (eql ,sym)) #'%xp-std-pprint-setq)))
    (setf (%ppd-entries tbl) entries)
    (%xp-rebuild-ppd-index tbl)))

(defun %xp-init ()
  (unless *%standard-pprint-dispatch*
    (setq *%standard-pprint-dispatch* (make-%pprint-dispatch-table :entries nil)))
  (setq *%xp-initialized* t)
  (%xp-init-standard-dispatch)
  (setq *print-pprint-dispatch* (copy-pprint-dispatch nil)))

(if (cl::%ctrl-compiled-runtime-p)
    (progn
      (setq *%xp-initialized* nil)
      (cl::%register-subsys 4 #'%xp-init))
    (%xp-init))

;;; ---- Unified Core Printer Dispatch (%xp-write-object) ----

(defun %xp-write-default (object stream depth)
  (cond
    ((null object) (%xp-write-symbol nil stream))
    ((eq object t) (%xp-write-symbol t stream))
    ((symbolp object) (%xp-write-symbol object stream))
    ((integerp object) (%xp-write-integer object stream))
    ((ratiop object) (%xp-write-ratio object stream))
    ((floatp object) (%xp-write-float object stream))
    ((complexp object) (%xp-write-complex object stream))
    ((characterp object) (%xp-write-char-obj object stream))
    ((stringp object) (%xp-write-string-obj object stream))
    ((%struct-instance-p object) (%xp-write-struct object stream depth))
    ((%xp-clos-instance-p object) (%xp-write-clos object stream))
    ((pathnamep object) (%xp-write-pathname object stream))
    ((bit-vector-p object) (%xp-write-bit-vector object stream))
    ((%xp-real-vector-p object) (%xp-write-vector object stream depth))
    ((%xp-real-array-p object) (%xp-write-multi-array object stream depth))
    ((consp object) (%xp-write-cons object stream depth))
    (t (%xp-write-unreadable-default object stream)))
  object)

(defun %xp-write-object (object stream depth)
  (when (%xp-scan-stream-p stream)
    (%xp-circle-scan object depth)
    (return-from %xp-write-object object))
  (when (and *print-pretty* (not *%xp-initialized*))
    (%xp-ensure-init))
  (if (and (not *print-circle*) (not *%circle-active*))
      (if *print-pretty*
          (let ((tbl (%xp-resolve-dispatch-table *print-pprint-dispatch*)))
            (if (and (not (%ppd-has-custom-other tbl))
                     (not (consp object))
                     (or (not (vectorp object)) (stringp object) (bit-vector-p object)))
                (unless (cl::$fast-write-object object stream 0)
                  (%xp-write-default object stream depth))
                (multiple-value-bind (fn found-p)
                    (%xp-lookup-pprint-dispatch object tbl)
                  (if found-p
                      (let ((*%xp-depth* depth))
                        (funcall fn stream object))
                      (%xp-write-default object stream depth)))))
          (unless (and (= depth 0)
                       (cl::$fast-write-object object stream 0))
            (%xp-write-default object stream depth)))
      (let ((*%xp-depth* depth))
        (unless (%xp-emit-circle-prefix-if-needed object stream)
          (let ((*%circle-just-started* object))
            (if *print-pretty*
                (let ((tbl (or *print-pprint-dispatch* *%standard-pprint-dispatch*)))
                  (multiple-value-bind (fn found-p)
                      (%xp-lookup-pprint-dispatch object tbl)
                    (if found-p
                        (funcall fn stream object)
                        (%xp-write-default object stream depth))))
                (%xp-write-default object stream depth))))))
  object)

(defun %xp-write-top (object stream)
  (let ((s (%xp-resolve-dest stream)))
    (cond
      ((%xp-scan-stream-p s)
       (%xp-circle-scan object *%xp-depth*)
       object)
      ((and *print-circle* (not *%circle-active*))
       (let ((*%circle-active* t)
             (*%circle-table* (%xp-build-circle-table object))
             (*%circle-counter* 0))
         (%xp-write-object object s 0)))
      ((and (not *print-pretty*) (not *%circle-active*) (= *%xp-depth* 0)
            (cl::$fast-write-object object s 0))
       object)
      (t
       (%xp-write-object object s *%xp-depth*)))))

;;; ---- Public Chapter 22.1-22.2 Printer Functions ----

(defun write (object &key
                     (array *print-array*)
                     (base *print-base*)
                     (case *print-case*)
                     (circle *print-circle*)
                     (escape *print-escape*)
                     (gensym *print-gensym*)
                     (length *print-length*)
                     (level *print-level*)
                     (lines *print-lines*)
                     (miser-width *print-miser-width*)
                     (pprint-dispatch *print-pprint-dispatch*)
                     (pretty *print-pretty*)
                     (radix *print-radix*)
                     (readably *print-readably*)
                     (right-margin *print-right-margin*)
                     (stream *standard-output*))
  (let ((*print-array* array)
        (*print-base* base)
        (*print-case* case)
        (*print-circle* circle)
        (*print-escape* escape)
        (*print-gensym* gensym)
        (*print-length* length)
        (*print-level* level)
        (*print-lines* lines)
        (*print-miser-width* miser-width)
        (*print-pprint-dispatch* pprint-dispatch)
        (*print-pretty* pretty)
        (*print-radix* radix)
        (*print-readably* readably)
        (*print-right-margin* right-margin))
    (%xp-write-top object stream))
  object)

(defun prin1 (object &optional output-stream)
  (if (and (not *print-pretty*) (not *print-circle*) (not *%circle-active*)
           (= *%xp-depth* 0)
           (cl::$fast-write-object object output-stream t))
      object
      (progn
        (let ((*print-escape* t))
          (%xp-write-top object output-stream))
        object)))

(defun princ (object &optional output-stream)
  (if (and (not *print-pretty*) (not *print-circle*) (not *%circle-active*)
           (= *%xp-depth* 0)
           (cl::$fast-write-object object output-stream nil))
      object
      (progn
        (let ((*print-escape* nil)
              (*print-readably* nil))
          (%xp-write-top object output-stream))
        object)))

(defun print (object &optional output-stream)
  (let ((s (%xp-resolve-dest output-stream)))
    (terpri s)
    (if (and (not *print-pretty*) (not *print-circle*) (not *%circle-active*)
             (= *%xp-depth* 0)
             (cl::$fast-write-object object s t))
        nil
        (prin1 object s))
    (write-char #\Space s)
    object))

(defun pprint (object &optional output-stream)
  (%xp-ensure-init)
  (let ((s (%xp-resolve-dest output-stream)))
    (terpri s)
    (let ((*print-escape* t)
          (*print-pretty* t))
      (%xp-write-top object s)))
  (values))

(defun write-to-string (object &key
                               (array *print-array*)
                               (base *print-base*)
                               (case *print-case*)
                               (circle *print-circle*)
                               (escape *print-escape*)
                               (gensym *print-gensym*)
                               (length *print-length*)
                               (level *print-level*)
                               (lines *print-lines*)
                               (miser-width *print-miser-width*)
                               (pprint-dispatch *print-pprint-dispatch*)
                               (pretty *print-pretty*)
                               (radix *print-radix*)
                               (readably *print-readably*)
                               (right-margin *print-right-margin*))
  (with-output-to-string (s)
    (write object
           :array array :base base :case case :circle circle
           :escape escape :gensym gensym :length length :level level
           :lines lines :miser-width miser-width
           :pprint-dispatch pprint-dispatch :pretty pretty
           :radix radix :readably readably :right-margin right-margin
           :stream s)))

(defun prin1-to-string (object)
  (if (and (not *print-pretty*) (not *print-circle*) (not *%circle-active*))
      (or (cl::$fast-write-to-string object t)
          (with-output-to-string (s)
            (prin1 object s)))
      (with-output-to-string (s)
        (prin1 object s))))

(defun princ-to-string (object)
  (if (and (not *print-pretty*) (not *print-circle*) (not *%circle-active*))
      (or (cl::$fast-write-to-string object nil)
          (with-output-to-string (s)
            (princ object s)))
      (with-output-to-string (s)
        (princ object s))))

;;; ---- WITH-STANDARD-IO-SYNTAX (CLHS §22.4.29) ----

(defun %xp-call-with-standard-io-syntax (thunk)
  (let ((*print-array* t)
        (*print-base* 10)
        (*print-case* :upcase)
        (*print-circle* nil)
        (*print-escape* t)
        (*print-gensym* t)
        (*print-length* nil)
        (*print-level* nil)
        (*print-lines* nil)
        (*print-miser-width* nil)
        (*print-pprint-dispatch* (copy-pprint-dispatch nil))
        (*print-pretty* nil)
        (*print-radix* nil)
        (*print-readably* t)
        (*print-right-margin* nil)
        (*read-base* 10)
        (*read-default-float-format* 'single-float)
        (*read-eval* t)
        (*read-suppress* nil))
    (if (fboundp 'find-package)
        (let ((cl-user (funcall (fdefinition 'find-package) "COMMON-LISP-USER")))
          (progv '(*package*) (list cl-user)
            (funcall thunk)))
        (funcall thunk))))

(defmacro with-standard-io-syntax (&body body)
  `(%xp-call-with-standard-io-syntax (lambda () ,@body)))

;;; ---- Fallback PRINT-OBJECT & Type Hooks ----

(unless (fboundp 'print-object)
  (setf (fdefinition 'print-object)
        (lambda (object stream)
          (%xp-write-default object (%xp-resolve-dest stream) *%xp-depth*))))

(let ((prev-typep *%typep-ext-hook*))
  (setq *%typep-ext-hook*
        (lambda (object type-spec env)
          (cond
            ((eq type-spec 'stream)
             (if (%xp-stream-p object)
                 (values t t)
                 (if prev-typep
                     (funcall prev-typep object type-spec env)
                     (values nil nil))))
            (t
             (if prev-typep
                 (funcall prev-typep object type-spec env)
                 (values nil nil)))))))

;;; ---- Register Chapter 22 Functions in *%fdef-alist* ----

(unless (cl::%ctrl-compiled-runtime-p)
  (setq *%fdef-alist*
        (list* (cons 'streamp #'streamp)
               (cons 'output-stream-p #'output-stream-p)
               (cons 'open-stream-p #'open-stream-p)
               (cons 'stream-element-type #'stream-element-type)
               (cons 'get-output-stream-string #'get-output-stream-string)
               (cons 'write-char #'write-char)
               (cons 'write-string #'write-string)
               (cons 'write-line #'write-line)
               (cons 'terpri #'terpri)
               (cons 'fresh-line #'fresh-line)
               (cons 'finish-output #'finish-output)
               (cons 'force-output #'force-output)
               (cons 'clear-output #'clear-output)
               (cons 'write #'write)
               (cons 'prin1 #'prin1)
               (cons 'princ #'princ)
               (cons 'print #'print)
               (cons 'pprint #'pprint)
               (cons 'write-to-string #'write-to-string)
               (cons 'prin1-to-string #'prin1-to-string)
               (cons 'princ-to-string #'princ-to-string)
               (cons 'print-not-readable-object #'print-not-readable-object)
               (cons 'pprint-newline #'pprint-newline)
               (cons 'pprint-indent #'pprint-indent)
               (cons 'pprint-tab #'pprint-tab)
               (cons 'pprint-fill #'pprint-fill)
               (cons 'pprint-linear #'pprint-linear)
               (cons 'pprint-tabular #'pprint-tabular)
               (cons 'copy-pprint-dispatch #'copy-pprint-dispatch)
               (cons 'pprint-dispatch #'pprint-dispatch)
               (cons 'set-pprint-dispatch #'set-pprint-dispatch)
               *%fdef-alist*)))

(in-package "COMMON-LISP-USER")
