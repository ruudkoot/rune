;;;; ANSI Common Lisp Chapter 22.3: Full ANSI FORMAT & FORMATTER (M24).
;;;; Loaded after xp-pprint.lisp.
;;;; Keep this file 100% eval-free (no EVAL, LOAD, COMPILE, MACROEXPAND, READ).

(in-package "COMMON-LISP")

;;; ---- Error Hook & Declarations ----

(eval-when (:compile-toplevel :load-toplevel :execute)

(defvar *format-error* nil)

(declaim (notinline format))

(defun %fmt-str-cat (&rest parts)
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

(defun %fmt-error (msg)
  (if *format-error*
      (funcall *format-error* msg)
      (error msg)))

;;; ---- Character & String Helpers ----

(defun %fmt-whitespace-p (ch)
  (or (char= ch #\Space)
      (char= ch #\Tab)
      (char= ch #\Return)
      (char= ch #\Page)))

(defun %fmt-repeat-char (ch n stream)
  (let ((i 0))
    (tagbody
     lp
       (when (< i n)
         (write-char ch stream)
         (setq i (1+ i))
         (go lp)))))

(defun %fmt-repeat-str (ch n)
  (if (<= n 0) "" (make-string n :initial-element ch)))

(defun %fmt-alnum-p (ch)
  (or (digit-char-p ch 10) (both-case-p ch)))

(defun %fmt-apply-case (str mode)
  (let ((n (length str)))
    (cond
      ((eq mode :down) (string-downcase str))
      ((eq mode :up) (string-upcase str))
      ((eq mode :cap-all) (string-capitalize str))
      ((eq mode :cap-first)
       (let ((out (make-string n))
             (seen-word nil)
             (i 0))
         (tagbody
          lp
            (when (< i n)
              (let ((ch (char str i)))
                (if (%fmt-alnum-p ch)
                    (if seen-word
                        (setf (char out i) (char-downcase ch))
                        (progn
                          (setf (char out i) (char-upcase ch))
                          (setq seen-word t)))
                    (setf (char out i) (char-downcase ch))))
              (setq i (1+ i))
              (go lp)))
         out))
      (t str))))

;;; ---- Control String Parser ----

(defun %fmt-parse-int (str start end)
  ;; Parses optional sign + digits in str[start..end). Returns (values int next-pos) or (values nil start).
  (let ((i start)
        (sign 1)
        (has-sign nil))
    (when (< i end)
      (let ((c (char str i)))
        (cond
          ((char= c #\+) (setq sign 1 has-sign t i (1+ i)))
          ((char= c #\-) (setq sign -1 has-sign t i (1+ i))))))
    (let ((dstart i)
          (acc 0))
      (tagbody
       lp
         (when (< i end)
           (let ((d (digit-char-p (char str i) 10)))
             (when d
               (setq acc (+ (* acc 10) d))
               (setq i (1+ i))
               (go lp)))))
      (if (> i dstart)
          (values (* sign acc) i)
          (if has-sign
              (%fmt-error "FORMAT: sign with no digits in parameter")
              (values nil start))))))

(defun %fmt-parse-params (str start end)
  ;; Parses prefix parameters after '~'. Returns (values params-list colon-p at-p next-pos).
  (let ((i start)
        (params nil)
        (expect-more nil)
        (done nil))
    (tagbody
     lp
       (when (and (not done) (< i end))
         (let ((c (char str i)))
           (cond
             ((or (digit-char-p c 10) (char= c #\+) (char= c #\-))
              (multiple-value-bind (val nxt) (%fmt-parse-int str i end)
                (push val params)
                (setq i nxt expect-more nil)
                (if (and (< i end) (char= (char str i) #\,))
                    (setq i (1+ i) expect-more t)
                    (setq done t))))
             ((char= c #\')
              (setq i (1+ i))
              (when (>= i end)
                (%fmt-error "FORMAT: unterminated character parameter"))
              (push (char str i) params)
              (setq i (1+ i) expect-more nil)
              (if (and (< i end) (char= (char str i) #\,))
                  (setq i (1+ i) expect-more t)
                  (setq done t)))
             ((or (char= c #\v) (char= c #\V))
              (push :v params)
              (setq i (1+ i) expect-more nil)
              (if (and (< i end) (char= (char str i) #\,))
                  (setq i (1+ i) expect-more t)
                  (setq done t)))
             ((char= c #\#)
              (push :sharp params)
              (setq i (1+ i) expect-more nil)
              (if (and (< i end) (char= (char str i) #\,))
                  (setq i (1+ i) expect-more t)
                  (setq done t)))
             ((char= c #\,)
              (push nil params)
              (setq i (1+ i) expect-more t))
             (t
              (when expect-more
                (push nil params))
              (setq done t))))
         (go lp)))
    (when (and done nil) nil)
    (when (and (not done) expect-more)
      (push nil params))
    (let ((colon-p nil)
          (at-p nil)
          (mod-done nil))
      (tagbody
       mlp
         (when (and (not mod-done) (< i end))
           (let ((c (char str i)))
             (cond
               ((char= c #\:)
                (when colon-p (%fmt-error "FORMAT: duplicate ':' modifier"))
                (setq colon-p t i (1+ i)))
               ((char= c #\@)
                (when at-p (%fmt-error "FORMAT: duplicate '@' modifier"))
                (setq at-p t i (1+ i)))
               (t (setq mod-done t))))
           (go mlp)))
      (when (>= i end)
        (%fmt-error "FORMAT: incomplete directive at end of control string"))
      (values (nreverse params) colon-p at-p i))))

(defun %fmt-parse-user-fn (str start end)
  ;; Parses pkg:sym or pkg::sym or sym up to '/'. Returns (values pkg-or-nil sym-name next-pos).
  (let ((i start)
        (slash nil))
    (tagbody
     scan
       (when (< i end)
         (if (char= (char str i) #\/)
             (setq slash i)
             (progn (setq i (1+ i)) (go scan)))))
    (unless slash
      (%fmt-error "FORMAT: unterminated ~/.../ directive"))
    (when (= slash start)
      (%fmt-error "FORMAT: empty ~/.../ function name"))
    (let ((raw (subseq str start slash))
          (colon1 nil)
          (colon2 nil)
          (j 0)
          (rlen (- slash start)))
      (tagbody
       cscan
         (when (< j rlen)
           (when (char= (char raw j) #\:)
             (cond
               ((null colon1) (setq colon1 j))
               ((and (null colon2) (= j (1+ colon1))) (setq colon2 j))
               (t (%fmt-error "FORMAT: invalid ':' syntax in ~/.../ directive"))))
           (setq j (1+ j))
           (go cscan)))
      (if colon1
          (let* ((pkg-part (string-upcase (subseq raw 0 colon1)))
                 (sym-start (if colon2 (1+ colon2) (1+ colon1)))
                 (sym-part (string-upcase (subseq raw sym-start rlen))))
            (when (= (length sym-part) 0)
              (%fmt-error "FORMAT: missing symbol name in ~/.../ directive"))
            (values (if (= (length pkg-part) 0) "KEYWORD" pkg-part)
                    sym-part
                    (1+ slash)))
          (values nil (string-upcase raw) (1+ slash))))))

(defun %fmt-lit-only-string (ops who)
  (let ((parts nil))
    (dolist (op ops)
      (unless (eq (car op) :lit)
        (%fmt-error who))
      (push (cadr op) parts))
    (apply #'%fmt-str-cat (nreverse parts))))

(defun %fmt-check-no-mods (ch colon-p at-p)
  (when (or colon-p at-p)
    (%fmt-error (%fmt-str-cat "FORMAT: ':' or '@' modifier not allowed on ~" (string ch)))))

(defun %fmt-parse-seq (str start end stop-mode)
  ;; Returns (values ops next-pos term-tag term-params term-colon term-at extra-clauses)
  ;; For :bracket or :angle, extra-clauses is list of (ops sep-params sep-colon sep-at).
  (let ((i start)
        (ops nil)
        (lit-buf (make-array 32 :element-type 'character :fill-pointer 0 :adjustable t))
        (clauses nil)
        (cur-sep-params nil)
        (cur-sep-colon nil)
        (cur-sep-at nil)
        (term-tag nil)
        (term-params nil)
        (term-colon nil)
        (term-at nil))
    (labels ((flush-lit ()
               (when (> (length lit-buf) 0)
                 (let ((s (make-string (length lit-buf))))
                   (dotimes (k (length lit-buf))
                     (setf (char s k) (char lit-buf k)))
                   (push (list :lit s) ops)
                   (setf (fill-pointer lit-buf) 0))))
             (finish-clause (sep-p sep-c sep-a)
               (flush-lit)
               (push (list (nreverse ops) cur-sep-params cur-sep-colon cur-sep-at) clauses)
               (setq ops nil
                     cur-sep-params sep-p
                     cur-sep-colon sep-c
                     cur-sep-at sep-a)))
      (tagbody
       lp
         (when (and (null term-tag) (< i end))
           (let ((ch (char str i)))
             (if (not (char= ch #\~))
                 (progn
                   (vector-push-extend ch lit-buf)
                   (setq i (1+ i))
                   (go lp))
                 (progn
                   (multiple-value-bind (params colon-p at-p dpos)
                       (%fmt-parse-params str (1+ i) end)
                     (let* ((dch (char str dpos))
                            (uch (char-upcase dch)))
                       (setq i (1+ dpos))
                       (cond
                         ;; Ignored newline
                         ((char= dch #\Newline)
                          (when (and colon-p at-p)
                            (%fmt-error "FORMAT: ~:@<newline> is not allowed"))
                          (when at-p
                            (vector-push-extend #\Newline lit-buf))
                          (unless colon-p
                            (tagbody
                             ws
                               (when (and (< i end) (%fmt-whitespace-p (char str i)))
                                 (setq i (1+ i))
                                 (go ws)))))
                         ;; Delimiters / separators
                         ((char= dch #\;)
                          (unless (or (eq stop-mode :bracket) (eq stop-mode :angle))
                            (%fmt-error "FORMAT: ~; outside ~[...~] or ~<...~>"))
                          (finish-clause params colon-p at-p))
                         ((char= dch #\))
                          (unless (eq stop-mode :paren)
                            (%fmt-error "FORMAT: unmatched ~)"))
                          (flush-lit)
                          (setq term-tag :paren term-params params term-colon colon-p term-at at-p))
                         ((char= dch #\])
                          (unless (eq stop-mode :bracket)
                            (%fmt-error "FORMAT: unmatched ~]"))
                          (finish-clause nil nil nil)
                          (setq term-tag :bracket term-params params term-colon colon-p term-at at-p))
                         ((char= dch #\})
                          (unless (eq stop-mode :brace)
                            (%fmt-error "FORMAT: unmatched ~}"))
                          (flush-lit)
                          (setq term-tag :brace term-params params term-colon colon-p term-at at-p))
                         ((char= dch #\>)
                          (unless (eq stop-mode :angle)
                            (%fmt-error "FORMAT: unmatched ~>"))
                          (finish-clause nil nil nil)
                          (setq term-tag :angle term-params params term-colon colon-p term-at at-p))
                         ;; Compound directives
                         ((char= dch #\()
                          (flush-lit)
                          (multiple-value-bind (bops npos _tt _tp _tc _ta _cl)
                              (%fmt-parse-seq str i end :paren)
                            (declare (ignore _tt _tp _tc _ta _cl))
                            (setq i npos)
                            (push (list :case params colon-p at-p bops) ops)))
                         ((char= dch #\[)
                          (flush-lit)
                          (when (and colon-p at-p)
                            (%fmt-error "FORMAT: ~:@[ is not allowed"))
                          (multiple-value-bind (_bops npos _tt _tp _tc _ta cl-list)
                              (%fmt-parse-seq str i end :bracket)
                            (declare (ignore _bops _tt _tp _tc _ta))
                            (setq i npos)
                            (let ((kind (cond (colon-p :bool) (at-p :maybe) (t :index)))
                                  (c-ops nil)
                                  (def-idx nil)
                                  (idx 0))
                              (dolist (c cl-list)
                                (let ((body (nth 0 c))
                                      (sc (nth 2 c)))
                                  (when sc
                                    (if def-idx
                                        (%fmt-error "FORMAT: multiple ~:; clauses in ~[...~]")
                                        (setq def-idx idx)))
                                  (push body c-ops)
                                  (setq idx (1+ idx))))
                              (setq c-ops (nreverse c-ops))
                              (when (and (eq kind :bool) (/= (length c-ops) 2))
                                (%fmt-error "FORMAT: ~:[ requires exactly 2 clauses"))
                              (when (and (eq kind :maybe) (/= (length c-ops) 1))
                                (%fmt-error "FORMAT: ~@[ requires exactly 1 clause"))
                              (push (list :cond kind params colon-p at-p c-ops def-idx) ops))))
                         ((char= dch #\{)
                          (flush-lit)
                          (multiple-value-bind (bops npos _tt _tp tc _ta _cl)
                              (%fmt-parse-seq str i end :brace)
                            (declare (ignore _tt _tp _ta _cl))
                            (setq i npos)
                            (push (list :iter params colon-p at-p tc bops) ops)))
                         ((char= dch #\<)
                          (flush-lit)
                          (multiple-value-bind (_bops npos _tt _tp tc _ta seg-list)
                              (%fmt-parse-seq str i end :angle)
                            (declare (ignore _bops _tt _tp _ta))
                            (setq i npos)
                            (if tc
                                ;; Logical block ~<...~:>
                                (let ((n-segs (length seg-list)))
                                  (when (> n-segs 3)
                                    (%fmt-error "FORMAT: ~<...~:> accepts at most 3 segments"))
                                  (cond
                                    ((= n-segs 1)
                                     (let ((body (nth 0 (nth 0 seg-list))))
                                       (push (list :logical params colon-p at-p
                                                   (if colon-p "(" "")
                                                   nil
                                                   (if colon-p ")" "")
                                                   body)
                                             ops)))
                                    ((= n-segs 2)
                                     (let* ((s0 (nth 0 seg-list))
                                            (s1 (nth 1 seg-list))
                                            (pfx (%fmt-lit-only-string
                                                  (nth 0 s0)
                                                  "FORMAT: directives not allowed in ~<...~:> prefix"))
                                            (plp (nth 3 s1))
                                            (body (nth 0 s1)))
                                       (when (nth 2 s1)
                                         (%fmt-error "FORMAT: ~:; not allowed in ~<...~:>"))
                                       (push (list :logical params colon-p at-p
                                                   pfx plp (if colon-p ")" "") body)
                                             ops)))
                                    (t
                                     (let* ((s0 (nth 0 seg-list))
                                            (s1 (nth 1 seg-list))
                                            (s2 (nth 2 seg-list))
                                            (pfx (%fmt-lit-only-string
                                                  (nth 0 s0)
                                                  "FORMAT: directives not allowed in ~<...~:> prefix"))
                                            (plp (nth 3 s1))
                                            (body (nth 0 s1))
                                            (sfx (%fmt-lit-only-string
                                                  (nth 0 s2)
                                                  "FORMAT: directives not allowed in ~<...~:> suffix")))
                                       (when (or (nth 2 s1) (nth 2 s2) (nth 3 s2))
                                         (%fmt-error "FORMAT: invalid separator modifier in ~<...~:>"))
                                       (push (list :logical params colon-p at-p pfx plp sfx body) ops)))))
                                ;; Justification ~<...~>
                                (let* ((s0 (nth 0 seg-list))
                                       (s1 (nth 1 seg-list))
                                       (has-spare (and s1 (nth 2 s1)))
                                       (spare-params (and has-spare (nth 1 s1)))
                                       (segs nil)
                                       (k 0))
                                  (dolist (seg seg-list)
                                    (when (and (> k 1) (nth 2 seg))
                                      (%fmt-error "FORMAT: ~:; only allowed as first separator in ~<...~>"))
                                    (when (nth 3 seg)
                                      (%fmt-error "FORMAT: ~@; not allowed in ~<...~>"))
                                    (push (nth 0 seg) segs)
                                    (setq k (1+ k)))
                                  (push (list :just params colon-p at-p
                                              (nreverse segs) has-spare spare-params)
                                        ops)))))
                         ;; User function ~/pkg:fn/
                         ((char= dch #\/)
                          (flush-lit)
                          (multiple-value-bind (pkg sym npos)
                              (%fmt-parse-user-fn str i end)
                            (setq i npos)
                            (push (list :user-fn pkg sym params colon-p at-p) ops)))
                         ;; Standard single-character directives
                         ((member uch '(#\C #\A #\S #\W #\D #\B #\O #\X #\R
                                        #\F #\E #\G #\$ #\% #\& #\| #\~ #\_
                                        #\T #\I #\* #\? #\P #\^)
                                  :test #'char=)
                          (flush-lit)
                          (when (member uch '(#\% #\& #\| #\~) :test #'char=)
                            (%fmt-check-no-mods uch colon-p at-p))
                          (when (and (char= uch #\*) colon-p at-p)
                            (%fmt-error "FORMAT: ~:@* is not allowed"))
                          (when (and (char= uch #\I) at-p)
                            (%fmt-error "FORMAT: ~@I is not allowed"))
                          (when (and (member uch '(#\F #\E #\G) :test #'char=) colon-p)
                            (%fmt-error (%fmt-str-cat "FORMAT: ':' not allowed on ~" (string uch))))
                          (when (and (char= uch #\^) colon-p at-p)
                            (%fmt-error "FORMAT: ~:@^ is not allowed"))
                          (push (list :dir uch params colon-p at-p) ops))
                         (t
                          (%fmt-error (%fmt-str-cat "FORMAT: unknown directive ~" (string dch))))))))))
           (go lp)))
      (when (and stop-mode (null term-tag))
        (%fmt-error "FORMAT: unterminated compound directive"))
      (flush-lit)
      (values (nreverse ops) i term-tag term-params term-colon term-at (nreverse clauses)))))

(defun %fmt-parse (ctrl)
  (unless (stringp ctrl)
    (%fmt-error "FORMAT: control-string must be a string"))
  (multiple-value-bind (ops _pos _tt _tp _tc _ta _cl)
      (%fmt-parse-seq ctrl 0 (length ctrl) nil)
    (declare (ignore _pos _tt _tp _tc _ta _cl))
    ops))

) ; end eval-when (parser helpers)

;;; ---- Argument Cursor Abstraction ----

(defun %fmt-make-vec-cursor (args)
  ;; Verify proper list and build #( :vec vec idx len )
  (let ((n 0)
        (cur args))
    (tagbody
     cnt
       (when (consp cur)
         (setq n (1+ n))
         (setq cur (cdr cur))
         (go cnt)))
    (when cur
      (%fmt-error "FORMAT: argument list must be a proper list"))
    (let ((v (make-array n))
          (i 0)
          (c args))
      (tagbody
       fill
         (when (< i n)
           (setf (svref v i) (car c))
           (setq c (cdr c))
           (setq i (1+ i))
           (go fill)))
      (vector :vec v 0 n))))

(defun %fmt-make-xp-cursor (xp-state xp-stream)
  ;; #( :xp xp-state xp-stream history-vec cur-idx )
  (vector :xp xp-state xp-stream (make-array 8 :fill-pointer 0 :adjustable t) 0))

(defun %fmt-cur-has-more-p (cur)
  (if (eq (svref cur 0) :vec)
      (< (svref cur 2) (svref cur 3))
      (or (< (svref cur 4) (length (svref cur 3)))
          (not (%xp-list-exhausted-p (svref cur 1))))))

(defun %fmt-cur-rem-count (cur)
  (if (eq (svref cur 0) :vec)
      (- (svref cur 3) (svref cur 2))
      (let* ((hist (svref cur 3))
             (idx (svref cur 4))
             (buffered (- (length hist) idx))
             (rem-raw (svref (svref cur 1) 0))
             (tail-len 0))
        (tagbody
         lp
           (cond
             ((consp rem-raw)
              (setq tail-len (1+ tail-len))
              (setq rem-raw (cdr rem-raw))
              (go lp))
             ((not (null rem-raw))
              (setq tail-len (1+ tail-len)))))
        (+ buffered tail-len))))

(defun %fmt-cur-next (cur)
  (if (eq (svref cur 0) :vec)
      (let ((idx (svref cur 2))
            (n (svref cur 3)))
        (when (>= idx n)
          (%fmt-error "FORMAT: insufficient arguments"))
        (setf (svref cur 2) (1+ idx))
        (svref (svref cur 1) idx))
      (let ((hist (svref cur 3))
            (idx (svref cur 4)))
        (if (< idx (length hist))
            (progn
              (setf (svref cur 4) (1+ idx))
              (aref hist idx))
            (let ((xps (svref cur 1))
                  (xp (svref cur 2)))
              (when (%xp-list-exhausted-p xps)
                (%fmt-error "FORMAT: insufficient arguments"))
              (multiple-value-bind (item done-p) (%xp-pop-step xps xp)
                (if done-p
                    (values nil t)
                    (progn
                      (vector-push-extend item hist)
                      (setf (svref cur 4) (1+ idx))
                      (values item nil)))))))))

(defun %fmt-cur-peek (cur)
  (if (eq (svref cur 0) :vec)
      (let ((idx (svref cur 2))
            (n (svref cur 3)))
        (when (>= idx n)
          (%fmt-error "FORMAT: insufficient arguments"))
        (svref (svref cur 1) idx))
      (let ((hist (svref cur 3))
            (idx (svref cur 4)))
        (if (< idx (length hist))
            (aref hist idx)
            (let ((xps (svref cur 1))
                  (xp (svref cur 2)))
              (when (%xp-list-exhausted-p xps)
                (%fmt-error "FORMAT: insufficient arguments"))
              (multiple-value-bind (item done-p) (%xp-pop-step xps xp)
                (if done-p
                    (values nil t)
                    (progn
                      (vector-push-extend item hist)
                      (values item nil)))))))))

(defun %fmt-cur-goto (cur new-pos)
  (if (eq (svref cur 0) :vec)
      (let ((n (svref cur 3)))
        (when (or (< new-pos 0) (> new-pos n))
          (%fmt-error "FORMAT: ~* argument index out of range"))
        (setf (svref cur 2) new-pos))
      (progn
        (when (< new-pos 0)
          (%fmt-error "FORMAT: ~* argument index out of range"))
        (let ((hist (svref cur 3)))
          (tagbody
           adv
             (when (> new-pos (length hist))
               (let ((xps (svref cur 1))
                     (xp (svref cur 2)))
                 (when (%xp-list-exhausted-p xps)
                   (%fmt-error "FORMAT: ~* argument index out of range"))
                 (multiple-value-bind (item done-p) (%xp-pop-step xps xp)
                   (when done-p
                     (return-from %fmt-cur-goto :xp-done))
                   (vector-push-extend item hist)))
               (go adv)))
          (setf (svref cur 4) new-pos)
          nil))))

(defun %fmt-cur-pos (cur)
  (if (eq (svref cur 0) :vec)
      (svref cur 2)
      (svref cur 4)))

(defun %fmt-cur-tail-list (cur)
  (if (eq (svref cur 0) :vec)
      (let ((v (svref cur 1))
            (idx (svref cur 2))
            (n (svref cur 3))
            (acc nil))
        (let ((j (1- n)))
          (tagbody
           lp
             (when (>= j idx)
               (setq acc (cons (svref v j) acc))
               (setq j (1- j))
               (go lp))))
        acc)
      (let* ((hist (svref cur 3))
             (idx (svref cur 4))
             (hlen (length hist))
             (rem-tail (svref (svref cur 1) 0))
             (acc rem-tail)
             (j (1- hlen)))
        (tagbody
         lp
           (when (>= j idx)
             (setq acc (cons (aref hist j) acc))
             (setq j (1- j))
             (go lp)))
        acc)))

;;; ---- Parameter Resolution & Validation ----

(defun %fmt-eval-params (param-specs cur)
  ;; Evaluates :v and :sharp specs left-to-right. Returns (values resolved-list xp-done-p).
  (let ((out nil)
        (xp-done nil))
    (dolist (p param-specs)
      (cond
        ((eq p :v)
         (multiple-value-bind (val xd) (%fmt-cur-next cur)
           (when xd (setq xp-done t))
           (push val out)))
        ((eq p :sharp)
         (push (%fmt-cur-rem-count cur) out))
        (t
         (push p out))))
    (values (nreverse out) xp-done)))

(defun %fmt-param-int (p default who)
  (if (null p)
      default
      (if (integerp p)
          p
          (%fmt-error (%fmt-str-cat "FORMAT: expected integer parameter in " who)))))

(defun %fmt-param-nonneg-int (p default who)
  (let ((n (%fmt-param-int p default who)))
    (when (< n 0)
      (%fmt-error (%fmt-str-cat "FORMAT: expected non-negative integer parameter in " who)))
    n))

(defun %fmt-param-char (p default who)
  (if (null p)
      default
      (if (characterp p)
          p
          (%fmt-error (%fmt-str-cat "FORMAT: expected character parameter in " who)))))

;;; ---- English Cardinal, Ordinal & Roman Numerals (~R) ----

(defvar *%fmt-ones*
  #("" "one" "two" "three" "four" "five" "six" "seven" "eight" "nine"
    "ten" "eleven" "twelve" "thirteen" "fourteen" "fifteen" "sixteen"
    "seventeen" "eighteen" "nineteen"))

(defvar *%fmt-ones-ord*
  #("" "first" "second" "third" "fourth" "fifth" "sixth" "seventh" "eighth" "ninth"
    "tenth" "eleventh" "twelfth" "thirteenth" "fourteenth" "fifteenth" "sixteenth"
    "seventeenth" "eighteenth" "nineteenth"))

(defvar *%fmt-tens*
  #("" "" "twenty" "thirty" "forty" "fifty" "sixty" "seventy" "eighty" "ninety"))

(defvar *%fmt-tens-ord*
  #("" "" "twentieth" "thirtieth" "fortieth" "fiftieth" "sixtieth" "seventieth" "eightieth" "ninetieth"))

(defvar *%fmt-scales*
  #("" "thousand" "million" "billion" "trillion" "quadrillion" "quintillion"
    "sextillion" "septillion" "octillion" "nonillion" "decillion"
    "undecillion" "duodecillion" "tredecillion" "quattuordecillion"
    "quindecillion" "sexdecillion" "septendecillion" "octodecillion"
    "novemdecillion" "vigintillion"))

(defun %fmt-under-100 (n ordinal-p)
  (if (< n 20)
      (svref (if ordinal-p *%fmt-ones-ord* *%fmt-ones*) n)
      (multiple-value-bind (t-dig u-dig) (truncate n 10)
        (if (= u-dig 0)
            (svref (if ordinal-p *%fmt-tens-ord* *%fmt-tens*) t-dig)
            (%fmt-str-cat (svref *%fmt-tens* t-dig)
                          "-"
                          (svref (if ordinal-p *%fmt-ones-ord* *%fmt-ones*) u-dig))))))

(defun %fmt-under-1000 (n ordinal-p)
  (multiple-value-bind (h rem) (truncate n 100)
    (cond
      ((= h 0) (%fmt-under-100 rem ordinal-p))
      ((= rem 0)
       (%fmt-str-cat (svref *%fmt-ones* h)
                     (if ordinal-p " hundredth" " hundred")))
      (t
       (%fmt-str-cat (svref *%fmt-ones* h)
                     " hundred "
                     (%fmt-under-100 rem ordinal-p))))))

(defun %fmt-english-int (n ordinal-p)
  (cond
    ((= n 0) (if ordinal-p "zeroth" "zero"))
    ((< n 0) (%fmt-str-cat "negative " (%fmt-english-int (- n) ordinal-p)))
    (t
     (let ((groups nil)
           (cur n))
       (tagbody
        split
          (when (> cur 0)
            (multiple-value-bind (q r) (truncate cur 1000)
              (push r groups)
              (setq cur q))
            (go split)))
       ;; groups is high-to-low; compute scale indices
       (let* ((num-groups (length groups))
              (scale-limit (length *%fmt-scales*)))
         (when (> num-groups scale-limit)
           (%fmt-error "FORMAT: integer too large for English ~R"))
         ;; Find lowest non-zero group position (0 = units, 1 = thousands, ...)
         (let ((rev-groups (reverse groups))
               (lowest-nz nil)
               (pos 0))
           (dolist (g rev-groups)
             (when (and (null lowest-nz) (> g 0))
               (setq lowest-nz pos))
             (setq pos (1+ pos)))
           (let ((parts nil)
                 (g-idx (1- num-groups)))
             (dolist (g groups)
               (when (> g 0)
                 (let* ((is-last (and ordinal-p (= g-idx lowest-nz)))
                        (has-scale (> g-idx 0))
                        (words (%fmt-under-1000 g (and is-last (not has-scale)))))
                   (when parts (push " " parts))
                   (push words parts)
                   (when has-scale
                     (push " " parts)
                     (push (svref *%fmt-scales* g-idx) parts)
                     (when is-last
                       (push "th" parts)))))
               (setq g-idx (1- g-idx)))
             (apply #'%fmt-str-cat (nreverse parts)))))))))

(defun %fmt-roman (n old-p)
  (unless (and (integerp n)
               (>= n 1)
               (<= n (if old-p 4999 3999)))
    (%fmt-error "FORMAT: integer out of range for ~@R Roman numeral"))
  (let ((table (if old-p
                   '((1000 . "M") (500 . "D") (100 . "C") (50 . "L")
                     (10 . "X") (5 . "V") (1 . "I"))
                   '((1000 . "M") (900 . "CM") (500 . "D") (400 . "CD")
                     (100 . "C") (90 . "XC") (50 . "L") (40 . "XL")
                     (10 . "X") (9 . "IX") (5 . "V") (4 . "IV") (1 . "I"))))
        (rem n)
        (parts nil))
    (dolist (entry table)
      (let ((val (car entry))
            (sym (cdr entry)))
        (tagbody
         lp
           (when (>= rem val)
             (push sym parts)
             (setq rem (- rem val))
             (go lp)))))
    (apply #'%fmt-str-cat (nreverse parts))))

;;; ---- Radix Formatting (~D, ~B, ~O, ~X, ~nR) ----

(defun %fmt-add-commas (digits commachar interval)
  (let ((n (length digits)))
    (if (<= n interval)
        digits
        (let ((chars nil)
              (cnt 0)
              (i (1- n)))
          (tagbody
           lp
             (when (>= i 0)
               (when (and (> cnt 0) (= (rem cnt interval) 0))
                 (push commachar chars))
               (push (char digits i) chars)
               (setq cnt (1+ cnt))
               (setq i (1- i))
               (go lp)))
          (let* ((len (length chars))
                 (out (make-string len))
                 (k 0))
            (dolist (c chars out)
              (setf (char out k) c)
              (setq k (1+ k))))))))

(defun %fmt-radix (arg radix params colon-p at-p stream)
  (let ((mincol (%fmt-param-nonneg-int (nth 0 params) 0 "~R/~D"))
        (padchar (%fmt-param-char (nth 1 params) #\Space "~R/~D"))
        (commachar (%fmt-param-char (nth 2 params) #\, "~R/~D"))
        (comma-interval (%fmt-param-int (nth 3 params) 3 "~R/~D")))
    (when (<= comma-interval 0)
      (%fmt-error "FORMAT: comma-interval must be positive"))
    (if (not (integerp arg))
        (let ((s (let ((*print-escape* nil)
                       (*print-readably* nil)
                       (*print-radix* nil)
                       (*print-base* 10))
                   (princ-to-string arg))))
          (write-string s stream))
        (let* ((neg (< arg 0))
               (mag (if neg (- arg) arg))
               (raw-digits (%xp-int-to-str mag radix))
               (digits (if colon-p
                           (%fmt-add-commas raw-digits commachar comma-interval)
                           raw-digits))
               (sign-str (cond (neg "-") (at-p "+") (t "")))
               (body (%fmt-str-cat sign-str digits))
               (pad (max 0 (- mincol (length body)))))
          (%fmt-repeat-char padchar pad stream)
          (write-string body stream)))))

;;; ---- Exact Floating-Point Formatting (~F, ~E, ~G, ~$) ----

(defun %fmt-neg-float-p (x)
  (or (< x 0) (eql x -0.0f0) (eql x -0.0d0)))

(defun %fmt-to-float (arg)
  (cond
    ((floatp arg) arg)
    ((rationalp arg) (float arg 0.0f0))
    (t nil)))

(defun %fmt-nonfinite-str (f)
  (cond
    ((/= f f) "#<NAN>")
    ((and (/= f 0) (= f (* 2 f)))
     (if (< f 0) "#<-INF>" "#<+INF>"))
    (t nil)))

(defun %fmt-round-num-den (num den scale10)
  ;; Rounds (num / den) * 10^scale10 to nearest integer (round-half-to-even).
  (let* ((snum (if (>= scale10 0) (* num (expt 10 scale10)) num))
         (sden (if (< scale10 0) (* den (expt 10 (- scale10))) den)))
    (multiple-value-bind (q rem) (truncate snum sden)
      (let ((twice (* 2 rem)))
        (if (or (> twice sden) (and (= twice sden) (oddp q)))
            (1+ q)
            q)))))

(defun %fmt-float-num-den (f)
  ;; Returns (values num den) for |f| > 0.
  (multiple-value-bind (m e _s) (integer-decode-float (abs f))
    (declare (ignore _s))
    (if (>= e 0)
        (values (ash m e) 1)
        (values m (ash 1 (- e))))))

(defun %fmt-float-exp10 (f)
  ;; Returns exact exp10 for positive finite float f such that 10^(exp10-1) <= f < 10^exp10.
  (multiple-value-bind (m e _s) (integer-decode-float (abs f))
    (declare (ignore _s))
    (let ((num (if (>= e 0) (ash m e) m))
          (den (if (< e 0) (ash 1 (- e)) 1))
          (k (truncate (* (+ e (integer-length m) -1) 0.3010299956639812d0))))
      (let ((snum num)
            (sden den))
        (cond
          ((> k 0) (setq sden (* den (expt 10 k))))
          ((< k 0) (setq snum (* num (expt 10 (- k))))))
        (tagbody
         down
           (when (< (* 10 snum) sden)
             (setq k (1- k))
             (setq snum (* snum 10))
             (go down))
         up
           (when (>= snum sden)
             (setq k (1+ k))
             (setq sden (* sden 10))
             (go up)))
        k))))

(defun %fmt-pad-left (body w padchar overflowchar)
  (let ((len (length body)))
    (cond
      ((null w) body)
      ((> len w)
       (if overflowchar
           (%fmt-repeat-str overflowchar w)
           body))
      (t
       (%fmt-str-cat (%fmt-repeat-str padchar (- w len)) body)))))

(defun %fmt-fixed-build (f w d k overflowchar padchar at-p)
  ;; Core formatter for ~F; f is a finite float.
  (let* ((neg (%fmt-neg-float-p f))
         (sign-str (cond (neg "-") (at-p "+") (t "")))
         (sign-len (length sign-str)))
    (if (= f 0)
        (let* ((eff-d (cond
                        ((not (null d)) d)
                        ((null w) 1)
                        (t
                         ;; Leave room for sign, optional 0, and "."
                         (max 0 (- w sign-len 2)))))
               (frac (%fmt-repeat-str #\0 eff-d))
               (with-zero (%fmt-str-cat sign-str "0." frac))
               (no-zero (if (> eff-d 0) (%fmt-str-cat sign-str "." frac) with-zero))
               (chosen (if (and w (> (length with-zero) w) (<= (length no-zero) w))
                           no-zero
                           with-zero)))
          (%fmt-pad-left chosen w padchar overflowchar))
        (multiple-value-bind (num den) (%fmt-float-num-den f)
          (labels ((format-with-d (dd)
                     (let* ((q (%fmt-round-num-den num den (+ k dd)))
                            (qstr (%xp-int-to-str q 10))
                            (qlen (length qstr))
                            (int-part (if (<= qlen dd) "" (subseq qstr 0 (- qlen dd))))
                            (frac-part (if (= dd 0)
                                           ""
                                           (if (< qlen dd)
                                               (%fmt-str-cat (%fmt-repeat-str #\0 (- dd qlen)) qstr)
                                               (subseq qstr (- qlen dd)))))
                            (with-z (%fmt-str-cat sign-str (if (= (length int-part) 0) "0" int-part) "." frac-part))
                            (no-z (if (and (= (length int-part) 0) (> dd 0))
                                      (%fmt-str-cat sign-str "." frac-part)
                                      with-z)))
                       (if (and w (> (length with-z) w) (<= (length no-z) w))
                           no-z
                           with-z))))
            (if (not (null d))
                (%fmt-pad-left (format-with-d d) w padchar overflowchar)
                ;; Free format (d is nil)
                (multiple-value-bind (digits exp10) (%xp-burger-dybvig f)
                  (let* ((dstr (%xp-digits-to-str digits))
                         (dlen (length dstr))
                         (eff-exp (+ exp10 k))
                         (int-part (cond
                                     ((<= eff-exp 0) "")
                                     ((<= eff-exp dlen) (subseq dstr 0 eff-exp))
                                     (t (%fmt-str-cat dstr (%fmt-repeat-str #\0 (- eff-exp dlen))))))
                         (frac-part (cond
                                      ((<= eff-exp 0) (%fmt-str-cat (%fmt-repeat-str #\0 (- eff-exp)) dstr))
                                      ((< eff-exp dlen) (subseq dstr eff-exp))
                                      (t "0")))
                         (full (%fmt-str-cat sign-str
                                             (if (= (length int-part) 0) "0" int-part)
                                             "."
                                             frac-part)))
                    (if (or (null w) (<= (length full) w))
                        (%fmt-pad-left full w padchar overflowchar)
                        ;; Shrink d to fit in w if possible
                        (let* ((int-len (length int-part))
                               (avail (- w sign-len int-len 1)))
                          (if (<= avail 0)
                              (%fmt-pad-left (format-with-d 0) w padchar overflowchar)
                              (let ((cand (format-with-d avail)))
                                (if (and (= int-len 0) (> (length cand) w) (> avail 1))
                                    (%fmt-pad-left (format-with-d (1- avail)) w padchar overflowchar)
                                    (%fmt-pad-left cand w padchar overflowchar))))))))))))))

(defun %fmt-fixed (arg params at-p stream)
  (let ((w (if (nth 0 params) (%fmt-param-nonneg-int (nth 0 params) 0 "~F") nil))
        (d (if (nth 1 params) (%fmt-param-nonneg-int (nth 1 params) 0 "~F") nil))
        (k (%fmt-param-int (nth 2 params) 0 "~F"))
        (ovf (if (nth 3 params) (%fmt-param-char (nth 3 params) #\* "~F") nil))
        (pad (%fmt-param-char (nth 4 params) #\Space "~F"))
        (f (%fmt-to-float arg)))
    (if (null f)
        (let ((s (let ((*print-escape* nil) (*print-readably* nil) (*print-base* 10) (*print-radix* nil))
                   (princ-to-string arg))))
          (write-string (%fmt-pad-left s w pad nil) stream))
        (let ((nf (%fmt-nonfinite-str f)))
          (if nf
              (write-string (%fmt-pad-left nf w pad ovf) stream)
              (write-string (%fmt-fixed-build f w d k ovf pad at-p) stream))))))

(defun %fmt-default-exp-char (f)
  (let* ((single-p (single-float-p f))
         (default-is-single (or (eq *read-default-float-format* 'single-float)
                                (eq *read-default-float-format* 'short-float))))
    (cond
      ((eq single-p default-is-single) #\e)
      (single-p #\f)
      (t #\d))))

(defun %fmt-exp-build (f w d e k overflowchar padchar expchar at-p)
  (let* ((neg (%fmt-neg-float-p f))
         (sign-str (cond (neg "-") (at-p "+") (t "")))
         (ech (or expchar (%fmt-default-exp-char f))))
    (labels ((format-exp-str (e-val)
               (let* ((esgn (if (< e-val 0) "-" "+"))
                      (edig (%xp-int-to-str (abs e-val) 10))
                      (epadded (if (and e (> e (length edig)))
                                   (%fmt-str-cat (%fmt-repeat-str #\0 (- e (length edig))) edig)
                                   edig)))
                 (values (%fmt-str-cat (string ech) esgn epadded) (length epadded))))
             (build-with-d (dd)
               (cond
                 ((= k 0)
                  (when (< dd 1) (%fmt-error "FORMAT: scale factor 0 requires d >= 1 in ~E"))
                  dd)
                 ((> k 0)
                  (when (>= k (+ dd 2))
                    (%fmt-error "FORMAT: scale factor k too large for d in ~E"))
                  (1+ dd))
                 (t
                  (when (<= (+ dd k) 0)
                    (%fmt-error "FORMAT: negative scale factor k too small for d in ~E"))
                  (+ dd k))))
             (render-digits (dstr exp10)
               (let* ((e-val (if (= f 0) (if (= k 1) 0 (- 1 k)) (- exp10 k)))
                      (mant-with-z
                       (cond
                         ((= k 0) (%fmt-str-cat "0." dstr))
                         ((> k 0)
                          (let ((padded (if (< (length dstr) k)
                                            (%fmt-str-cat dstr (%fmt-repeat-str #\0 (- k (length dstr))))
                                            dstr)))
                            (%fmt-str-cat (subseq padded 0 k) "." (subseq padded k))))
                         (t
                          (%fmt-str-cat "0." (%fmt-repeat-str #\0 (- k)) dstr))))
                      (mant-no-z
                       (if (<= k 0)
                           (subseq mant-with-z 1)
                           mant-with-z)))
                 (multiple-value-bind (exp-str exp-digits-len) (format-exp-str e-val)
                   (let* ((full-z (%fmt-str-cat sign-str mant-with-z exp-str))
                          (full-nz (%fmt-str-cat sign-str mant-no-z exp-str))
                          (chosen (if (and w (> (length full-z) w) (<= (length full-nz) w))
                                      full-nz
                                      full-z)))
                     (if (and w overflowchar e (> exp-digits-len e))
                         (%fmt-repeat-str overflowchar w)
                         (%fmt-pad-left chosen w padchar overflowchar)))))))
      (if (= f 0)
          (let* ((eff-d (or d 1))
                 (sig (if (not (null d))
                          (build-with-d eff-d)
                          (if (> k 0) (1+ eff-d) eff-d)))
                 (dstr (%fmt-repeat-str #\0 sig)))
            (render-digits dstr 1))
          (multiple-value-bind (num den) (%fmt-float-num-den f)
            (let ((exp10 (%fmt-float-exp10 f)))
              (if (not (null d))
                  (let* ((sig (build-with-d d))
                         (q (%fmt-round-num-den num den (- sig exp10)))
                         (limit (expt 10 sig))
                         (eff-exp10 exp10)
                         (eff-q q))
                    (when (>= q limit)
                      (setq eff-q (truncate limit 10))
                      (setq eff-exp10 (1+ exp10)))
                    (let* ((qstr (%xp-int-to-str eff-q 10))
                           (dstr (if (< (length qstr) sig)
                                     (%fmt-str-cat (%fmt-repeat-str #\0 (- sig (length qstr))) qstr)
                                     qstr)))
                      (render-digits dstr eff-exp10)))
                  ;; Free format (d is nil)
                  (multiple-value-bind (digits b-exp) (%xp-burger-dybvig f)
                    (let* ((raw-dstr (%xp-digits-to-str digits))
                           (dstr (cond
                                   ((> k 0)
                                    (if (<= (length raw-dstr) k)
                                        (%fmt-str-cat raw-dstr (%fmt-repeat-str #\0 (- (1+ k) (length raw-dstr))))
                                        raw-dstr))
                                   (t raw-dstr)))
                           (free-res (render-digits dstr b-exp)))
                      (if (or (null w) (<= (length free-res) w))
                          free-res
                          ;; Compute max d that fits in w
                          (let* ((e-val (- b-exp k)))
                            (multiple-value-bind (exp-str _elen) (format-exp-str e-val)
                              (declare (ignore _elen))
                              (let* ((fixed-overhead (+ (length sign-str)
                                                        (if (> k 0) k 0)
                                                        1
                                                        (length exp-str)))
                                     (avail (- w fixed-overhead))
                                     (dd (max 0 (if (> k 0) (+ avail k -1) avail))))
                                (if (or (and (= k 0) (< dd 1))
                                        (and (< k 0) (<= (+ dd k) 0)))
                                    free-res
                                    (%fmt-exp-build f w dd e k overflowchar padchar expchar at-p)))))))))))))))

(defun %fmt-exp (arg params at-p stream)
  (let ((w (if (nth 0 params) (%fmt-param-nonneg-int (nth 0 params) 0 "~E") nil))
        (d (if (nth 1 params) (%fmt-param-nonneg-int (nth 1 params) 0 "~E") nil))
        (e (if (nth 2 params) (%fmt-param-nonneg-int (nth 2 params) 0 "~E") nil))
        (k (%fmt-param-int (nth 3 params) 1 "~E"))
        (ovf (if (nth 4 params) (%fmt-param-char (nth 4 params) #\* "~E") nil))
        (pad (%fmt-param-char (nth 5 params) #\Space "~E"))
        (ech (if (nth 6 params) (%fmt-param-char (nth 6 params) #\e "~E") nil))
        (f (%fmt-to-float arg)))
    (if (null f)
        (let ((s (let ((*print-escape* nil) (*print-readably* nil) (*print-base* 10) (*print-radix* nil))
                   (princ-to-string arg))))
          (write-string (%fmt-pad-left s w pad nil) stream))
        (let ((nf (%fmt-nonfinite-str f)))
          (if nf
              (write-string (%fmt-pad-left nf w pad ovf) stream)
              (write-string (%fmt-exp-build f w d e k ovf pad ech at-p) stream))))))

(defun %fmt-general (arg params at-p stream)
  (let ((w (if (nth 0 params) (%fmt-param-nonneg-int (nth 0 params) 0 "~G") nil))
        (d (if (nth 1 params) (%fmt-param-nonneg-int (nth 1 params) 0 "~G") nil))
        (e (if (nth 2 params) (%fmt-param-nonneg-int (nth 2 params) 0 "~G") nil))
        (k (%fmt-param-int (nth 3 params) 1 "~G"))
        (ovf (if (nth 4 params) (%fmt-param-char (nth 4 params) #\* "~G") nil))
        (pad (%fmt-param-char (nth 5 params) #\Space "~G"))
        (ech (if (nth 6 params) (%fmt-param-char (nth 6 params) #\e "~G") nil))
        (f (%fmt-to-float arg)))
    (if (null f)
        (let ((s (let ((*print-escape* nil) (*print-readably* nil) (*print-base* 10) (*print-radix* nil))
                   (princ-to-string arg))))
          (write-string (%fmt-pad-left s w pad nil) stream))
        (let ((nf (%fmt-nonfinite-str f)))
          (if nf
              (write-string (%fmt-pad-left nf w pad ovf) stream)
              (let* ((n (if (= f 0) 0 (%fmt-float-exp10 f)))
                     (ee (if e (+ e 2) 4))
                     (ww (if w (- w ee) nil))
                     (eff-d (if d
                                d
                                (let ((q (if (= f 0)
                                             1
                                             (length (nth-value 0 (%xp-burger-dybvig f))))))
                                  (max q (min n 7)))))
                     (dd (- eff-d n)))
                (if (and (>= dd 0) (<= dd eff-d))
                    (let* ((fixed (if (and ww (< ww 0))
                                      (if ovf (%fmt-repeat-str ovf w) "")
                                      (%fmt-fixed-build f ww dd 0 ovf pad at-p)))
                           (out (%fmt-str-cat fixed (%fmt-repeat-str #\Space ee))))
                      (write-string (if (and w ovf (> (length out) w))
                                        (%fmt-repeat-str ovf w)
                                        out)
                                    stream))
                    (write-string (%fmt-exp-build f w eff-d e k ovf pad ech at-p) stream))))))))

(defun %fmt-monetary (arg params colon-p at-p stream)
  (let ((d (%fmt-param-nonneg-int (nth 0 params) 2 "~$"))
        (n (%fmt-param-nonneg-int (nth 1 params) 1 "~$"))
        (w (%fmt-param-nonneg-int (nth 2 params) 0 "~$"))
        (pad (%fmt-param-char (nth 3 params) #\Space "~$"))
        (f (%fmt-to-float arg)))
    (if (null f)
        (let ((s (let ((*print-escape* nil) (*print-readably* nil) (*print-base* 10) (*print-radix* nil))
                   (princ-to-string arg))))
          (write-string (%fmt-pad-left s (if (> w 0) w nil) pad nil) stream))
        (let ((nf (%fmt-nonfinite-str f)))
          (if nf
              (write-string (%fmt-pad-left nf (if (> w 0) w nil) pad nil) stream)
              (let* ((neg (%fmt-neg-float-p f))
                     (sign-str (cond (neg "-") (at-p "+") (t "")))
                     (q (if (= f 0)
                            0
                            (multiple-value-bind (num den) (%fmt-float-num-den f)
                              (%fmt-round-num-den num den d))))
                     (qstr (%xp-int-to-str q 10))
                     (qlen (length qstr))
                     (raw-int (if (<= qlen d) "" (subseq qstr 0 (- qlen d))))
                     (frac (if (= d 0)
                               ""
                               (if (< qlen d)
                                   (%fmt-str-cat (%fmt-repeat-str #\0 (- d qlen)) qstr)
                                   (subseq qstr (- qlen d)))))
                     (int-part (if (< (length raw-int) n)
                                   (%fmt-str-cat (%fmt-repeat-str #\0 (- n (length raw-int))) raw-int)
                                   raw-int))
                     (num-body (%fmt-str-cat int-part "." frac))
                     (total-len (+ (length sign-str) (length num-body)))
                     (pad-n (max 0 (- w total-len)))
                     (pad-str (%fmt-repeat-str pad pad-n)))
                (if colon-p
                    (progn
                      (write-string sign-str stream)
                      (write-string pad-str stream)
                      (write-string num-body stream))
                    (progn
                      (write-string pad-str stream)
                      (write-string sign-str stream)
                      (write-string num-body stream)))))))))

;;; ---- Aesthetic, S-expression & Pretty (~A, ~S, ~W) ----

(defun %fmt-padded-obj (arg escape-p params colon-p at-p stream)
  (let ((mincol (%fmt-param-nonneg-int (nth 0 params) 0 "~A/~S"))
        (colinc (%fmt-param-int (nth 1 params) 1 "~A/~S"))
        (minpad (%fmt-param-nonneg-int (nth 2 params) 0 "~A/~S"))
        (padchar (%fmt-param-char (nth 3 params) #\Space "~A/~S")))
    (when (<= colinc 0)
      (%fmt-error "FORMAT: colinc must be positive"))
    (if (and (= mincol 0) (= minpad 0))
        (cond
          ((and colon-p (null arg))
           (write-string "()" stream))
          (escape-p
           (prin1 arg stream))
          (t
           (princ arg stream)))
        (let* ((str (if (and colon-p (null arg))
                        "()"
                        (if escape-p
                            (prin1-to-string arg)
                            (princ-to-string arg))))
               (len (length str))
               (pad minpad))
          (tagbody
           lp
             (when (< (+ len pad) mincol)
               (setq pad (+ pad colinc))
               (go lp)))
          (if at-p
              (progn
                (%fmt-repeat-char padchar pad stream)
                (write-string str stream))
              (progn
                (write-string str stream)
                (%fmt-repeat-char padchar pad stream)))))))

(defun %fmt-write-w (arg params colon-p at-p stream)
  (when params
    (%fmt-error "FORMAT: ~W takes no prefix parameters"))
  (let ((*print-pretty* (if colon-p t *print-pretty*))
        (*print-level* (if at-p nil *print-level*))
        (*print-length* (if at-p nil *print-length*)))
    (write arg :stream stream)))

;;; ---- Character Directive (~C) ----

(defun %fmt-char (arg params colon-p at-p stream)
  (when params
    (%fmt-error "FORMAT: ~C takes no prefix parameters"))
  (unless (characterp arg)
    (%fmt-error "FORMAT: ~C expected a character argument"))
  (cond
    (colon-p
     (let ((nm (if (char= arg #\Space) "Space" (char-name arg))))
       (if nm
           (write-string nm stream)
           (write-char arg stream))))
    (at-p
     (prin1 arg stream))
    (t
     (write-char arg stream))))

;;; ---- Tabulation (~T) ----

(defun %fmt-tab (params colon-p at-p stream)
  (let ((colnum (%fmt-param-nonneg-int (nth 0 params) 1 "~T"))
        (colinc (%fmt-param-nonneg-int (nth 1 params) 1 "~T"))
        (kind (cond
                ((and colon-p at-p) :section-relative)
                (colon-p :section)
                (at-p :line-relative)
                (t :line))))
    (cond
      ((%xp-stream-p stream)
       (pprint-tab kind colnum colinc stream))
      (t
       (let* ((cur-col (%xp-get-stream-col stream))
              (adv (%xp-tab-advance kind colnum colinc cur-col 0)))
         (%fmt-repeat-char #\Space adv stream))))))

;;; ---- User Function Resolution (~/pkg:fn/) ----

(defun %fmt-normalize-pkg-name (pkg-name)
  (cond
    ((or (null pkg-name)
         (string= pkg-name "CL-USER")
         (string= pkg-name "USER")
         (string= pkg-name "COMMON-LISP-USER"))
     "COMMON-LISP-USER")
    ((or (string= pkg-name "CL") (string= pkg-name "COMMON-LISP"))
     "COMMON-LISP")
    ((or (string= pkg-name "KW") (string= pkg-name "KEYWORD"))
     "KEYWORD")
    (t pkg-name)))

(defun %fmt-resolve-user-fn (pkg-name sym-name)
  (if (and (fboundp 'find-package) (fboundp 'find-symbol))
      (let* ((eff-pkg (or pkg-name "COMMON-LISP-USER"))
             (pkg (funcall (fdefinition 'find-package) eff-pkg)))
        (unless pkg
          (%fmt-error (%fmt-str-cat "FORMAT: package not found for ~/: " eff-pkg)))
        (multiple-value-bind (sym status) (funcall (fdefinition 'find-symbol) sym-name pkg)
          (unless status
            (%fmt-error (%fmt-str-cat "FORMAT: symbol not found for ~/: " sym-name)))
          (unless (fboundp sym)
            (%fmt-error (%fmt-str-cat "FORMAT: undefined function for ~/: " sym-name)))
          (fdefinition sym)))
      (let* ((norm-pkg (%fmt-normalize-pkg-name pkg-name))
             (cur *%fdef-alist*)
             (hit nil))
        (tagbody
         lp
           (when (and (null hit) (consp cur))
             (let* ((entry (car cur))
                    (k (car entry)))
               (when (and (symbolp k) (string= (symbol-name k) sym-name))
                 (when (eq k (intern sym-name norm-pkg))
                   (setq hit (cdr entry)))))
             (setq cur (cdr cur))
             (go lp)))
        (unless hit
          (%fmt-error (%fmt-str-cat "FORMAT: undefined function for ~/: " sym-name)))
        hit)))

;;; ---- Justification (~<...~>) ----

(defun %fmt-justify-pad (segs mincol colinc minpad padchar colon-p at-p)
  (let* ((n-segs (length segs))
         (total-chars 0))
    (dolist (s segs)
      (setq total-chars (+ total-chars (length s))))
    (let* ((lead-gap (or colon-p (and (= n-segs 1) (not at-p))))
           (trail-gap at-p)
           (inner-gaps (max 0 (1- n-segs)))
           (n-gaps (+ (if lead-gap 1 0) inner-gaps (if trail-gap 1 0)))
           (n-gaps-eff (max 1 n-gaps))
           (total-pad (* n-gaps-eff minpad)))
      (tagbody
       lp
         (when (< (+ total-chars total-pad) mincol)
           (setq total-pad (+ total-pad colinc))
           (go lp)))
      (multiple-value-bind (base-pad rem) (truncate total-pad n-gaps-eff)
        (let ((parts nil)
              (rem-left rem)
              (idx 0))
          (labels ((emit-gap ()
                     (let ((w (+ base-pad (if (> rem-left 0) 1 0))))
                       (when (> rem-left 0)
                         (setq rem-left (1- rem-left)))
                       (when (> w 0)
                         (push (%fmt-repeat-str padchar w) parts)))))
            (when lead-gap
              (emit-gap))
            (dolist (s segs)
              (when (> idx 0)
                (emit-gap))
              (push s parts)
              (setq idx (1+ idx)))
            (when trail-gap
              (emit-gap)))
          (apply #'%fmt-str-cat (nreverse parts)))))))

;;; ---- Core Directive Executor ----

(defun %fmt-check-upward (params cur)
  (let ((n (length params)))
    (cond
      ((= n 0) (not (%fmt-cur-has-more-p cur)))
      ((= n 1) (= (%fmt-param-int (nth 0 params) 0 "~^") 0))
      ((= n 2) (= (%fmt-param-int (nth 0 params) 0 "~^")
                  (%fmt-param-int (nth 1 params) 0 "~^")))
      (t (<= (%fmt-param-int (nth 0 params) 0 "~^")
             (%fmt-param-int (nth 1 params) 0 "~^")
             (%fmt-param-int (nth 2 params) 0 "~^"))))))

(defun %fmt-exec-r (arg params colon-p at-p stream)
  (if (null (nth 0 params))
      (progn
        (unless (integerp arg)
          (%fmt-error "FORMAT: ~R expected integer"))
        (cond
          ((and (not colon-p) (not at-p))
           (write-string (%fmt-english-int arg nil) stream))
          ((and colon-p (not at-p))
           (write-string (%fmt-english-int arg t) stream))
          ((and (not colon-p) at-p)
           (write-string (%fmt-roman arg nil) stream))
          (t
           (write-string (%fmt-roman arg t) stream))))
      (let ((radix (%fmt-param-int (nth 0 params) 10 "~nR")))
        (when (or (< radix 2) (> radix 36))
          (%fmt-error "FORMAT: ~nR radix must be between 2 and 36"))
        (%fmt-radix arg radix (cdr params) colon-p at-p stream))))

(defun %fmt-run-ops (ops cur stream outer-cur)
  ;; Executes OPS with cursor CUR onto STREAM. Returns nil, :up, :up-colon, or :xp-done.
  (dolist (op ops nil)
    (let ((tag (car op)))
      (cond
        ((eq tag :lit)
         (write-string (cadr op) stream))
        ((eq tag :dir)
         (let ((uch (nth 1 op))
               (p-specs (nth 2 op))
               (colon-p (nth 3 op))
               (at-p (nth 4 op)))
           (multiple-value-bind (params xd) (%fmt-eval-params p-specs cur)
             (when xd (return-from %fmt-run-ops :xp-done))
             (cond
               ((char= uch #\^)
                (let ((up-p (if (and colon-p outer-cur)
                                (%fmt-check-upward params outer-cur)
                                (%fmt-check-upward params cur))))
                  (when up-p
                    (return-from %fmt-run-ops (if colon-p :up-colon :up)))))
               ((char= uch #\%)
                (let ((n (%fmt-param-nonneg-int (nth 0 params) 1 "~%")))
                  (dotimes (_k n) (declare (ignore _k)) (terpri stream))))
               ((char= uch #\&)
                (let ((n (%fmt-param-nonneg-int (nth 0 params) 1 "~&")))
                  (when (> n 0)
                    (fresh-line stream)
                    (dotimes (_k (1- n)) (declare (ignore _k)) (terpri stream)))))
               ((char= uch #\|)
                (let ((n (%fmt-param-nonneg-int (nth 0 params) 1 "~|")))
                  (%fmt-repeat-char #\Page n stream)))
               ((char= uch #\~)
                (let ((n (%fmt-param-nonneg-int (nth 0 params) 1 "~~")))
                  (%fmt-repeat-char #\~ n stream)))
               ((char= uch #\_)
                (let ((kind (cond ((and colon-p at-p) :mandatory)
                                  (colon-p :fill)
                                  (at-p :miser)
                                  (t :linear))))
                  (pprint-newline kind stream)))
               ((char= uch #\I)
                (let ((n (%fmt-param-int (nth 0 params) 0 "~I")))
                  (pprint-indent (if colon-p :current :block) n stream)))
               ((char= uch #\T)
                (%fmt-tab params colon-p at-p stream))
               ((char= uch #\*)
                (let* ((def (if at-p 0 1))
                       (n (%fmt-param-nonneg-int (nth 0 params) def "~*"))
                       (cur-pos (%fmt-cur-pos cur))
                       (target (cond (at-p n)
                                     (colon-p (- cur-pos n))
                                     (t (+ cur-pos n))))
                       (res (%fmt-cur-goto cur target)))
                  (when (eq res :xp-done)
                    (return-from %fmt-run-ops :xp-done))))
               ((char= uch #\C)
                (multiple-value-bind (arg x2) (%fmt-cur-next cur)
                  (when x2 (return-from %fmt-run-ops :xp-done))
                  (%fmt-char arg params colon-p at-p stream)))
               ((char= uch #\A)
                (multiple-value-bind (arg x2) (%fmt-cur-next cur)
                  (when x2 (return-from %fmt-run-ops :xp-done))
                  (%fmt-padded-obj arg nil params colon-p at-p stream)))
               ((char= uch #\S)
                (multiple-value-bind (arg x2) (%fmt-cur-next cur)
                  (when x2 (return-from %fmt-run-ops :xp-done))
                  (%fmt-padded-obj arg t params colon-p at-p stream)))
               ((char= uch #\W)
                (multiple-value-bind (arg x2) (%fmt-cur-next cur)
                  (when x2 (return-from %fmt-run-ops :xp-done))
                  (%fmt-write-w arg params colon-p at-p stream)))
               ((char= uch #\D)
                (multiple-value-bind (arg x2) (%fmt-cur-next cur)
                  (when x2 (return-from %fmt-run-ops :xp-done))
                  (%fmt-radix arg 10 params colon-p at-p stream)))
               ((char= uch #\B)
                (multiple-value-bind (arg x2) (%fmt-cur-next cur)
                  (when x2 (return-from %fmt-run-ops :xp-done))
                  (%fmt-radix arg 2 params colon-p at-p stream)))
               ((char= uch #\O)
                (multiple-value-bind (arg x2) (%fmt-cur-next cur)
                  (when x2 (return-from %fmt-run-ops :xp-done))
                  (%fmt-radix arg 8 params colon-p at-p stream)))
               ((char= uch #\X)
                (multiple-value-bind (arg x2) (%fmt-cur-next cur)
                  (when x2 (return-from %fmt-run-ops :xp-done))
                  (%fmt-radix arg 16 params colon-p at-p stream)))
               ((char= uch #\R)
                (multiple-value-bind (arg x2) (%fmt-cur-next cur)
                  (when x2 (return-from %fmt-run-ops :xp-done))
                  (%fmt-exec-r arg params colon-p at-p stream)))
               ((char= uch #\F)
                (multiple-value-bind (arg x2) (%fmt-cur-next cur)
                  (when x2 (return-from %fmt-run-ops :xp-done))
                  (%fmt-fixed arg params at-p stream)))
               ((char= uch #\E)
                (multiple-value-bind (arg x2) (%fmt-cur-next cur)
                  (when x2 (return-from %fmt-run-ops :xp-done))
                  (%fmt-exp arg params at-p stream)))
               ((char= uch #\G)
                (multiple-value-bind (arg x2) (%fmt-cur-next cur)
                  (when x2 (return-from %fmt-run-ops :xp-done))
                  (%fmt-general arg params at-p stream)))
               ((char= uch #\$)
                (multiple-value-bind (arg x2) (%fmt-cur-next cur)
                  (when x2 (return-from %fmt-run-ops :xp-done))
                  (%fmt-monetary arg params colon-p at-p stream)))
               ((char= uch #\P)
                (when colon-p
                  (let ((res (%fmt-cur-goto cur (1- (%fmt-cur-pos cur)))))
                    (when (eq res :xp-done) (return-from %fmt-run-ops :xp-done))))
                (multiple-value-bind (arg x2) (%fmt-cur-next cur)
                  (when x2 (return-from %fmt-run-ops :xp-done))
                  (if at-p
                      (write-string (if (eql arg 1) "y" "ies") stream)
                      (unless (eql arg 1)
                        (write-char #\s stream)))))
               ((char= uch #\?)
                (multiple-value-bind (sub-ctrl x2) (%fmt-cur-next cur)
                  (when x2 (return-from %fmt-run-ops :xp-done))
                  (if at-p
                      (let ((tail (%fmt-cur-tail-list cur)))
                        (cond
                          ((functionp sub-ctrl)
                           (let* ((rem (apply sub-ctrl stream tail))
                                  (consumed (- (length tail) (length rem))))
                             (when (> consumed 0)
                               (%fmt-cur-goto cur (+ (%fmt-cur-pos cur) consumed)))))
                          ((stringp sub-ctrl)
                           (let* ((sub-cur (%fmt-make-vec-cursor tail))
                                  (sub-ops (%fmt-parse sub-ctrl)))
                             (%fmt-run-ops sub-ops sub-cur stream nil)
                             (let ((consumed (%fmt-cur-pos sub-cur)))
                               (when (> consumed 0)
                                 (%fmt-cur-goto cur (+ (%fmt-cur-pos cur) consumed))))))
                          (t (%fmt-error "FORMAT: ~@? expected string or function"))))
                      (multiple-value-bind (sub-args x3) (%fmt-cur-next cur)
                        (when x3 (return-from %fmt-run-ops :xp-done))
                        (cond
                          ((functionp sub-ctrl)
                           (apply sub-ctrl stream sub-args))
                          ((stringp sub-ctrl)
                           (%fmt-run-ops (%fmt-parse sub-ctrl)
                                         (%fmt-make-vec-cursor sub-args)
                                         stream nil))
                          (t (%fmt-error "FORMAT: ~? expected string or function")))))))))))
        ((eq tag :user-fn)
         (let ((pkg (nth 1 op))
               (sym (nth 2 op))
               (p-specs (nth 3 op))
               (colon-p (nth 4 op))
               (at-p (nth 5 op)))
           (multiple-value-bind (params xd) (%fmt-eval-params p-specs cur)
             (when xd (return-from %fmt-run-ops :xp-done))
             (multiple-value-bind (arg x2) (%fmt-cur-next cur)
               (when x2 (return-from %fmt-run-ops :xp-done))
               (let ((fn (%fmt-resolve-user-fn pkg sym)))
                 (apply fn stream arg colon-p at-p params))))))
        ((eq tag :case)
         (let ((p-specs (nth 1 op))
               (colon-p (nth 2 op))
               (at-p (nth 3 op))
               (body-ops (nth 4 op)))
           (multiple-value-bind (params xd) (%fmt-eval-params p-specs cur)
             (declare (ignore params))
             (when xd (return-from %fmt-run-ops :xp-done))
             (let ((mode (cond ((and colon-p at-p) :up)
                               (colon-p :cap-all)
                               (at-p :cap-first)
                               (t :down)))
                   (status nil)
                   (buf (make-string-output-stream)))
               (setq status (%fmt-run-ops body-ops cur buf outer-cur))
               (write-string (%fmt-apply-case (get-output-stream-string buf) mode) stream)
               (when status
                 (return-from %fmt-run-ops status))))))
        ((eq tag :cond)
         (let ((kind (nth 1 op))
               (p-specs (nth 2 op))
               (clauses (nth 5 op))
               (def-idx (nth 6 op)))
           (multiple-value-bind (params xd) (%fmt-eval-params p-specs cur)
             (when xd (return-from %fmt-run-ops :xp-done))
             (let ((chosen nil))
               (cond
                 ((eq kind :index)
                  (let* ((idx (if (nth 0 params)
                                  (%fmt-param-int (nth 0 params) 0 "~[")
                                  (multiple-value-bind (a x2) (%fmt-cur-next cur)
                                    (when x2 (return-from %fmt-run-ops :xp-done))
                                    (unless (integerp a)
                                      (%fmt-error "FORMAT: ~[ expected integer selector"))
                                    a)))
                         (nc (length clauses)))
                    (setq chosen (if (and (>= idx 0) (< idx nc))
                                     (nth idx clauses)
                                     (if def-idx (nth def-idx clauses) nil)))))
                 ((eq kind :bool)
                  (multiple-value-bind (a x2) (%fmt-cur-next cur)
                    (when x2 (return-from %fmt-run-ops :xp-done))
                    (setq chosen (if a (nth 1 clauses) (nth 0 clauses)))))
                 ((eq kind :maybe)
                  (multiple-value-bind (a x2) (%fmt-cur-peek cur)
                    (when x2 (return-from %fmt-run-ops :xp-done))
                    (if a
                        (setq chosen (nth 0 clauses))
                        (progn
                          (%fmt-cur-next cur)
                          (setq chosen nil))))))
               (when chosen
                 (let ((st (%fmt-run-ops chosen cur stream outer-cur)))
                   (when st (return-from %fmt-run-ops st))))))))
        ((eq tag :iter)
         (let ((p-specs (nth 1 op))
               (colon-p (nth 2 op))
               (at-p (nth 3 op))
               (at-least-once (nth 4 op))
               (body-ops0 (nth 5 op)))
           (multiple-value-bind (params xd) (%fmt-eval-params p-specs cur)
             (when xd (return-from %fmt-run-ops :xp-done))
             (let* ((max-iters (if (nth 0 params)
                                   (%fmt-param-nonneg-int (nth 0 params) 0 "~{")
                                   nil))
                    (body-ops
                     (if body-ops0
                         body-ops0
                         (multiple-value-bind (sub-ctrl x2) (%fmt-cur-next cur)
                           (when x2 (return-from %fmt-run-ops :xp-done))
                           (unless (stringp sub-ctrl)
                             (%fmt-error "FORMAT: ~{~} expected control string argument"))
                           (%fmt-parse sub-ctrl))))
                    (iter-cur
                     (if at-p
                         cur
                         (multiple-value-bind (lst x3) (%fmt-cur-next cur)
                           (when x3 (return-from %fmt-run-ops :xp-done))
                           (%fmt-make-vec-cursor lst))))
                    (count 0)
                    (first-p t)
                    (stop nil))
               (tagbody
                iloop
                  (when (and (not stop)
                             (or (null max-iters) (< count max-iters))
                             (or (%fmt-cur-has-more-p iter-cur)
                                 (and first-p at-least-once)))
                    (setq first-p nil)
                    (setq count (1+ count))
                    (if colon-p
                        ;; ~:{ or ~:@{ : each iteration consumes one sublist
                        (let ((sub-list
                               (if (%fmt-cur-has-more-p iter-cur)
                                   (multiple-value-bind (sl x4) (%fmt-cur-next iter-cur)
                                     (when x4 (return-from %fmt-run-ops :xp-done))
                                     sl)
                                   nil)))
                          (let ((sub-cur (%fmt-make-vec-cursor sub-list)))
                            (let ((st (%fmt-run-ops body-ops sub-cur stream iter-cur)))
                              (cond
                                ((eq st :xp-done) (return-from %fmt-run-ops :xp-done))
                                ((eq st :up-colon) (setq stop t))))))
                        ;; ~{ or ~@{
                        (let ((st (%fmt-run-ops body-ops iter-cur stream nil)))
                          (cond
                            ((eq st :xp-done) (return-from %fmt-run-ops :xp-done))
                            ((or (eq st :up) (eq st :up-colon)) (setq stop t)))))
                    (go iloop)))))))
        ((eq tag :just)
         (let ((p-specs (nth 1 op))
               (colon-p (nth 2 op))
               (at-p (nth 3 op))
               (segs (nth 4 op))
               (has-spare (nth 5 op))
               (spare-pspecs (nth 6 op)))
           (multiple-value-bind (params xd) (%fmt-eval-params p-specs cur)
             (when xd (return-from %fmt-run-ops :xp-done))
             (let ((mincol (%fmt-param-nonneg-int (nth 0 params) 0 "~<"))
                   (colinc (%fmt-param-int (nth 1 params) 1 "~<"))
                   (minpad (%fmt-param-nonneg-int (nth 2 params) 0 "~<"))
                   (padchar (%fmt-param-char (nth 3 params) #\Space "~<")))
               (when (<= colinc 0)
                 (%fmt-error "FORMAT: colinc must be positive in ~<...~>"))
               (let ((spare 0)
                     (linelen (%xp-effective-right-margin))
                     (overflow-str nil)
                     (body-segs segs))
                 (when has-spare
                   (multiple-value-bind (sp-params xsp) (%fmt-eval-params spare-pspecs cur)
                     (when xsp (return-from %fmt-run-ops :xp-done))
                     (setq spare (%fmt-param-nonneg-int (nth 0 sp-params) 0 "~:;"))
                     (when (nth 1 sp-params)
                       (setq linelen (%fmt-param-nonneg-int (nth 1 sp-params) 72 "~:;")))
                     (let ((ov-buf (make-string-output-stream)))
                       (let ((ov-st (%fmt-run-ops (car segs) cur ov-buf outer-cur)))
                         (cond
                           ((eq ov-st :xp-done) (return-from %fmt-run-ops :xp-done))
                           ((eq ov-st :up-colon) (return-from %fmt-run-ops :up-colon))
                           ((eq ov-st :up)
                            (setq body-segs nil))
                           (t
                            (setq overflow-str (get-output-stream-string ov-buf))
                            (setq body-segs (cdr segs))))))))
                 (let ((rendered nil)
                       (up-colon-hit nil)
                       (aborted nil))
                   (dolist (s-ops body-segs)
                     (unless aborted
                       (let ((s-buf (make-string-output-stream)))
                         (let ((st (%fmt-run-ops s-ops cur s-buf outer-cur)))
                           (cond
                             ((eq st :xp-done) (return-from %fmt-run-ops :xp-done))
                             ((eq st :up-colon) (setq up-colon-hit t aborted t))
                             ((eq st :up) (setq aborted t))
                             (t (push (get-output-stream-string s-buf) rendered)))))))
                   (setq rendered (nreverse rendered))
                   (when rendered
                     (let ((jstr (%fmt-justify-pad rendered mincol colinc minpad padchar colon-p at-p)))
                       (when (and has-spare overflow-str)
                         (let ((cur-col (%xp-get-stream-col stream)))
                           (when (> (+ cur-col (length jstr) spare) linelen)
                             (write-string overflow-str stream))))
                       (write-string jstr stream)))
                   (when up-colon-hit
                     (return-from %fmt-run-ops :up-colon))))))))
        ((eq tag :logical)
         (let ((p-specs (nth 1 op))
               (at-p (nth 3 op))
               (pfx (nth 4 op))
               (plp (nth 5 op))
               (sfx (nth 6 op))
               (body-ops (nth 7 op)))
           (multiple-value-bind (params xd) (%fmt-eval-params p-specs cur)
             (declare (ignore params))
             (when xd (return-from %fmt-run-ops :xp-done))
             (let* ((lst (if at-p
                             (%fmt-cur-tail-list cur)
                             (multiple-value-bind (a x2) (%fmt-cur-next cur)
                               (when x2 (return-from %fmt-run-ops :xp-done))
                               a)))
                    (final-tail lst)
                    (body-ran nil))
               (%xp-run-logical-block
                stream
                lst
                (if plp nil pfx)
                (if plp pfx nil)
                sfx
                (lambda (xp xps)
                  (setq body-ran t)
                  (let ((xp-cur (%fmt-make-xp-cursor xps xp)))
                    (%fmt-run-ops body-ops xp-cur xp nil)
                    (setq final-tail (%fmt-cur-tail-list xp-cur)))))
               (when (and body-ran at-p (listp lst))
                 (let ((consumed (- (length lst) (length final-tail))))
                   (when (> consumed 0)
                     (%fmt-cur-goto cur (+ (%fmt-cur-pos cur) consumed)))))))))
        (t nil))))
  nil)

;;; ---- Top-Level FORMAT & FORMATTER ----

(defun %fmt-run-parsed (ops stream args)
  (let ((cur (%fmt-make-vec-cursor args)))
    (%fmt-run-ops ops cur stream nil)
    (%fmt-cur-tail-list cur)))

(defun %fmt-run-formatter (ops stream args)
  (let ((s (%xp-resolve-dest stream)))
    (%fmt-run-parsed ops s args)))

(defmacro formatter (control-string)
  (unless (stringp control-string)
    (%fmt-error "FORMATTER: control-string must be a literal string"))
  (let ((parsed (%fmt-parse control-string))
        (s-var (gensym "STREAM"))
        (args-var (gensym "ARGS")))
    `(lambda (,s-var &rest ,args-var)
       (%fmt-run-formatter ',parsed ,s-var ,args-var))))

(defun %fmt-apply-dest (destination fn)
  (cond
    ((null destination)
     (let ((s (make-string-output-stream)))
       (funcall fn s)
       (get-output-stream-string s)))
    ((eq destination t)
     (funcall fn *standard-output*)
     nil)
    ((stringp destination)
     (unless (array-has-fill-pointer-p destination)
       (%fmt-error "FORMAT: string destination must have a fill-pointer"))
     (let ((s (make-string-output-stream)))
       (funcall fn s)
       (let ((out (get-output-stream-string s))
             (n 0))
         (let ((len (length out)))
           (tagbody
            lp
              (when (< n len)
                (vector-push-extend (char out n) destination)
                (setq n (1+ n))
                (go lp))))))
     nil)
    ((streamp destination)
     (funcall fn destination)
     nil)
    (t
     (%fmt-error "FORMAT: invalid destination"))))

(defun format (destination control-string &rest format-arguments)
  (cond
    ((functionp control-string)
     (%fmt-apply-dest destination
                      (lambda (s)
                        (apply control-string s format-arguments))))
    ((stringp control-string)
     (let ((parsed (%fmt-parse control-string)))
       (%fmt-apply-dest destination
                        (lambda (s)
                          (%fmt-run-parsed parsed s format-arguments)))))
    (t
     (%fmt-error "FORMAT: control-string must be a string or function"))))

;;; Register FORMAT in *%fdef-alist*
(setq *%fdef-alist*
      (cons (cons 'format #'format)
            *%fdef-alist*))

(in-package "COMMON-LISP-USER")
