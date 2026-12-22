;;;; ANSI Common Lisp Chapters 19 & 20: Pathnames, Logical Pathnames & Files (M21).
;;;; Loaded after hashtables.lisp / loop.lisp.
;;;; Keep this file 100% eval-free (no EVAL, LOAD, COMPILE, MACROEXPAND, READ).

(in-package "COMMON-LISP")

;;; ---- Compiled Runtime Detection & Primitive Wrappers ----

(defun %path-compiled-runtime-p ()
  (compiled-function-p (lambda () nil)))

(defun %path-prim-pathnamep (x) (pathnamep x))
(defun %path-prim-logical-pathname-p (x) (logical-pathname-p x))
(defun %path-prim-pathname (x) (pathname x))
(defun %path-prim-make-pathname-spec (spec) ($make-pathname-spec spec))
(defun %path-prim-pathname-host (p c) (pathname-host p :case c))
(defun %path-prim-pathname-device (p c) (pathname-device p :case c))
(defun %path-prim-pathname-directory (p c) (pathname-directory p :case c))
(defun %path-prim-pathname-name (p c) (pathname-name p :case c))
(defun %path-prim-pathname-type (p c) (pathname-type p :case c))
(defun %path-prim-pathname-version (p) (pathname-version p))
(defun %path-prim-parse-namestring (thing host def start end junk)
  (parse-namestring thing host def :start start :end end :junk-allowed junk))
(defun %path-prim-merge-pathnames (p d dv) (merge-pathnames p d dv))
(defun %path-prim-namestring (p) (namestring p))
(defun %path-prim-file-namestring (p) (file-namestring p))
(defun %path-prim-directory-namestring (p) (directory-namestring p))
(defun %path-prim-host-namestring (p) (host-namestring p))
(defun %path-prim-enough-namestring (p d) (enough-namestring p d))
(defun %path-prim-wild-pathname-p (p f) (wild-pathname-p p f))
(defun %path-prim-pathname-match-p (p w) (pathname-match-p p w))
(defun %path-prim-translate-pathname (s f tw) (translate-pathname s f tw))
(defun %path-prim-logical-pathname (x) (logical-pathname x))
(defun %path-prim-logical-pathname-translations (h) (logical-pathname-translations h))
(defun %path-prim-set-logical-pathname-translations (h tr) ($set-logical-pathname-translations h tr))
(defun %path-prim-translate-logical-pathname (p) (translate-logical-pathname p))
(defun %path-prim-load-logical-pathname-translations (h) (load-logical-pathname-translations h))
(defun %path-prim-probe-file (p) (probe-file p))
(defun %path-prim-truename (p) (truename p))
(defun %path-prim-directory (p) (directory p))
(defun %path-prim-ensure-directories-exist (p v) (ensure-directories-exist p :verbose v))
(defun %path-prim-rename-file (o n) (rename-file o n))
(defun %path-prim-delete-file (p) (delete-file p))
(defun %path-prim-file-author (p) (file-author p))
(defun %path-prim-file-write-date (p) (file-write-date p))
(defun %path-prim-user-homedir-pathname (host) (user-homedir-pathname host))

(defvar *%path-native-ok* nil)

(declaim (notinline
           pathnamep pathname make-pathname
           pathname-host pathname-device pathname-directory
           pathname-name pathname-type pathname-version
           parse-namestring merge-pathnames
           namestring file-namestring directory-namestring
           host-namestring enough-namestring
           wild-pathname-p pathname-match-p translate-pathname
           logical-pathname logical-pathname-translations
           (setf logical-pathname-translations)
           translate-logical-pathname load-logical-pathname-translations
           probe-file truename directory ensure-directories-exist
           rename-file delete-file file-author file-write-date
           user-homedir-pathname))

;;; ---- Condition Helpers ----

(defun %path-file-error (pathspec datum-msg)
  (if (fboundp 'make-condition)
      (error 'file-error :pathname pathspec)
      (error datum-msg)))

(defun %path-parse-error (msg)
  (if (fboundp 'make-condition)
      (error 'parse-error)
      (error msg)))

(defun %path-type-error (datum expected)
  (if (fboundp 'make-condition)
      (error 'type-error :datum datum :expected-type expected)
      (progn datum expected (error "type-error"))))

;;; ---- Pure-Lisp Pathname Engine (ClInterp / Fallback Representation) ----

;;; Representation: #(%cl-pathname host device directory name type version logical-p)
(defconstant *%lisp-path-tag* '%cl-pathname)

(defun %make-lisp-pn (host device directory name type version logical-p)
  (vector *%lisp-path-tag* host device directory name type version (if logical-p t nil)))

(defun %lisp-pn-p (x)
  (and (simple-vector-p x)
       (= (length x) 8)
       (eq (svref x 0) *%lisp-path-tag*)))

(defun %lp-host (p) (svref p 1))
(defun %lp-device (p) (svref p 2))
(defun %lp-dir (p) (svref p 3))
(defun %lp-name (p) (svref p 4))
(defun %lp-type (p) (svref p 5))
(defun %lp-ver (p) (svref p 6))
(defun %lp-logical-p (p) (svref p 7))

;;; Probe at load time whether compiled direct prims are wired (never re-enters or raises).
(defun %probe-native-paths ()
  (when (%path-compiled-runtime-p)
    (setq *%path-native-ok* t)))

;;; ---- Case Conversion Helpers (CLHS §19.2.2.1.2.2) ----

(defun %all-lower-p (s)
  (let ((has-alpha nil)
        (has-upper nil)
        (n (length s))
        (i 0))
    (tagbody
     lp
       (when (< i n)
         (let ((c (char s i)))
           (when (alpha-char-p c) (setq has-alpha t))
           (when (upper-case-p c) (setq has-upper t)))
         (setq i (1+ i))
         (go lp)))
    (and has-alpha (not has-upper))))

(defun %all-upper-p (s)
  (let ((has-alpha nil)
        (has-lower nil)
        (n (length s))
        (i 0))
    (tagbody
     lp
       (when (< i n)
         (let ((c (char s i)))
           (when (alpha-char-p c) (setq has-alpha t))
           (when (lower-case-p c) (setq has-lower t)))
         (setq i (1+ i))
         (go lp)))
    (and has-alpha (not has-lower))))

(defun %swap-common-local (s)
  (cond
    ((%all-upper-p s) (%str-downcase s))
    ((%all-lower-p s) (%str-upcase s))
    (t s)))

(defun %convert-str-case (logical-p case-mode s)
  (cond
    ((not (stringp s)) s)
    (logical-p (%str-upcase s))
    ((eq case-mode :local) s)
    ((eq case-mode :common) (%swap-common-local s))
    (t (%path-type-error case-mode '(member :local :common)))))

(defun %convert-dir-case (logical-p case-mode dir)
  (if (or (null dir) (eq dir :unspecific))
      dir
      (mapcar (lambda (it)
                (if (stringp it) (%convert-str-case logical-p case-mode it) it))
              dir)))

;;; ---- Native String Slice & Concatenation Helpers ----

(defun %str-slice (s start &optional end)
  (let* ((n (length s))
         (e (if end (if (< end n) end n) n))
         (len (if (> e start) (- e start) 0))
         (out (make-string len))
         (i 0))
    (tagbody
     lp
       (when (< i len)
         (setf (char out i) (char s (+ start i)))
         (setq i (1+ i))
         (go lp)))
    out))

(defun %str-cat2 (a b)
  (let* ((na (length a))
         (nb (length b))
         (out (make-string (+ na nb)))
         (i 0))
    (tagbody
     lp1
       (when (< i na)
         (setf (char out i) (char a i))
         (setq i (1+ i))
         (go lp1)))
    (let ((j 0))
      (tagbody
       lp2
         (when (< j nb)
           (setf (char out (+ na j)) (char b j))
           (setq j (1+ j))
           (go lp2))))
    out))

(defun %str-cat3 (a b c)
  (%str-cat2 (%str-cat2 a b) c))

(defun %str-upcase (s)
  (let* ((n (length s))
         (out (make-string n))
         (i 0))
    (tagbody
     lp
       (when (< i n)
         (setf (char out i) (char-upcase (char s i)))
         (setq i (1+ i))
         (go lp)))
    out))

(defun %str-downcase (s)
  (let* ((n (length s))
         (out (make-string n))
         (i 0))
    (tagbody
     lp
       (when (< i n)
         (setf (char out i) (char-downcase (char s i)))
         (setq i (1+ i))
         (go lp)))
    out))

;;; ---- String Splitting & Logical Word Validation ----

(defun %split-char (sep s)
  (let ((n (length s))
        (start 0)
        (i 0)
        (acc nil))
    (if (= n 0)
        (list "")
        (progn
          (tagbody
           lp
             (when (< i n)
               (if (char= (char s i) sep)
                   (progn
                     (setq acc (cons (%str-slice s start i) acc))
                     (setq start (1+ i)))
                   nil)
               (setq i (1+ i))
               (go lp)))
          (nreverse (cons (%str-slice s start n) acc))))))

(defun %find-char (ch s &optional (start 0))
  (let ((n (length s))
        (i start)
        (res nil))
    (tagbody
     lp
       (when (and (null res) (< i n))
         (if (char= (char s i) ch)
             (setq res i)
             (setq i (1+ i)))
         (go lp)))
    res))

(defun %find-colon-before-slash (s)
  (let ((n (length s))
        (i 0)
        (res nil)
        (done nil))
    (tagbody
     lp
       (when (and (not done) (< i n))
         (let ((c (char s i)))
           (cond
             ((char= c #\/) (setq done t))
             ((char= c #\:) (setq res i) (setq done t))
             (t (setq i (1+ i)))))
         (go lp)))
    res))

(defun %logical-word-char-p (c)
  (or (alphanumericp c) (char= c #\-)))

(defun %logical-word-p (s)
  (and (stringp s)
       (> (length s) 0)
       (let ((n (length s)) (i 0) (ok t))
         (tagbody
          lp
            (when (and ok (< i n))
              (unless (%logical-word-char-p (char s i))
                (setq ok nil))
              (setq i (1+ i))
              (go lp)))
         ok)))

(defun %logical-wild-word-p (s)
  (and (stringp s)
       (> (length s) 0)
       (let ((n (length s)) (i 0) (ok t))
         (tagbody
          lp
            (when (and ok (< i n))
              (let ((c (char s i)))
                (unless (or (%logical-word-char-p c) (char= c #\*))
                  (setq ok nil)))
              (setq i (1+ i))
              (go lp)))
         ok)))

;;; ---- Logical Host Registry (Lisp-side for ClInterp) ----

(defvar *%logical-host-alist* nil)

(defun %find-logical-host-rules (host)
  (let ((key (%str-upcase host))
        (cur *%logical-host-alist*)
        (found nil))
    (tagbody
     lp
       (when (and (null found) (consp cur))
         (if (string= (car (car cur)) key)
             (setq found (car cur))
             (setq cur (cdr cur)))
         (go lp)))
    found))

(defun %logical-host-defined-p (host)
  (and (stringp host) (> (length host) 0) (not (null (%find-logical-host-rules host)))))

;;; ---- Pure-Lisp Parsing ----

(defun %parse-comp-str (s)
  (cond
    ((string= s "") nil)
    ((string= s "*") :wild)
    (t s)))

(defun %split-file-ext (base)
  (if (string= base "")
      (values nil nil)
      (let ((n (length base))
            (dot-pos nil)
            (i (1- (length base))))
        (tagbody
         lp
           (when (and (null dot-pos) (> i 0))
             (if (char= (char base i) #\.)
                 (setq dot-pos i)
                 (setq i (1- i)))
             (go lp)))
        (if (or (null dot-pos) (= dot-pos 0))
            (values (%parse-comp-str base) nil)
            (let ((nm (%str-slice base 0 dot-pos))
                  (tp (%str-slice base (1+ dot-pos) n)))
              (values (%parse-comp-str nm)
                      (if (string= tp "") "" (%parse-comp-str tp))))))))

(defun %parse-phys-dir-seg (seg)
  (cond
    ((string= seg "*") :wild)
    ((string= seg "**") :wild-inferiors)
    ((string= seg "..") :up)
    (t seg)))

(defun %parse-physical-namestring-lisp (raw)
  (if (string= raw "")
      (%make-lisp-pn nil nil nil nil nil nil nil)
      (let* ((abs-p (char= (char raw 0) #\/))
             (parts (%split-char #\/ raw))
             (rev (reverse parts))
             (file-part (car rev))
             (raw-segs (reverse (cdr rev)))
             (clean-segs nil))
        (dolist (seg raw-segs)
          (unless (or (string= seg "") (string= seg "."))
            (setq clean-segs (cons (%parse-phys-dir-seg seg) clean-segs))))
        (setq clean-segs (nreverse clean-segs))
        (let ((dir (cond
                     (abs-p (cons :absolute clean-segs))
                     ((null clean-segs) nil)
                     (t (cons :relative clean-segs)))))
          (multiple-value-bind (nm tp) (%split-file-ext file-part)
            (%make-lisp-pn nil nil dir nm tp nil nil))))))

(defun %parse-logical-namestring-lisp (raw expected-host)
  (let* ((cidx (%find-colon-before-slash raw))
         (host-str nil)
         (body nil))
    (if cidx
        (let ((h (%str-slice raw 0 cidx))
              (rest (%str-slice raw (1+ cidx))))
          (unless (%logical-word-p h)
            (%path-parse-error "Invalid logical host"))
          (when expected-host
            (unless (string= (%str-upcase expected-host) (%str-upcase h))
              (%path-parse-error "Logical host mismatch")))
          (setq host-str (%str-upcase h))
          (setq body rest))
        (if expected-host
            (progn
              (unless (%logical-word-p expected-host)
                (%path-parse-error "Invalid logical host"))
              (setq host-str (%str-upcase expected-host))
              (setq body raw))
            (%path-parse-error "Logical pathname missing host")))
    (when (or (%find-char #\/ body) (%find-char #\: body))
      (%path-parse-error "Illegal character in logical pathname"))
    (let* ((lead-semi (and (> (length body) 0) (char= (char body 0) #\;)))
           (trimmed (if lead-semi (%str-slice body 1) body))
           (semi-parts (if (string= trimmed "") (list "") (%split-char #\; trimmed)))
           (rev (reverse semi-parts))
           (file-part (car rev))
           (raw-dirs (reverse (cdr rev)))
           (dir-items nil))
      (dolist (seg raw-dirs)
        (cond
          ((string= seg "") (%path-parse-error "Empty directory segment in logical pathname"))
          ((string= seg "*") (setq dir-items (cons :wild dir-items)))
          ((string= seg "**") (setq dir-items (cons :wild-inferiors dir-items)))
          ((and (%logical-wild-word-p seg) (null (%find-char #\* seg)))
           (setq dir-items (cons (%str-upcase seg) dir-items)))
          (t (%path-parse-error "Invalid logical directory word"))))
      (setq dir-items (nreverse dir-items))
      (let ((dir (cons (if lead-semi :relative :absolute) dir-items))
            (nm nil)
            (tp nil)
            (ver nil))
        (unless (string= file-part "")
          (let ((dots (%split-char #\. file-part)))
            (cond
              ((= (length dots) 1)
               (let ((s (car dots)))
                 (unless (%logical-wild-word-p s)
                   (%path-parse-error "Invalid logical name"))
                 (setq nm (%parse-comp-str (%str-upcase s)))))
              ((= (length dots) 2)
               (let ((s1 (car dots))
                     (s2 (cadr dots)))
                 (when (or (string= s1 "") (string= s2 "")
                           (not (%logical-wild-word-p s1))
                           (not (%logical-wild-word-p s2)))
                   (%path-parse-error "Invalid logical name.type"))
                 (setq nm (%parse-comp-str (%str-upcase s1)))
                 (setq tp (%parse-comp-str (%str-upcase s2)))))
              ((= (length dots) 3)
               (let ((s1 (car dots))
                     (s2 (cadr dots))
                     (s3 (caddr dots)))
                 (when (or (string= s1 "") (string= s2 "")
                           (not (%logical-wild-word-p s1))
                           (not (%logical-wild-word-p s2)))
                   (%path-parse-error "Invalid logical name.type.version"))
                 (setq nm (%parse-comp-str (%str-upcase s1)))
                 (setq tp (%parse-comp-str (%str-upcase s2)))
                 (let ((u3 (%str-upcase s3)))
                   (cond
                     ((string= u3 "") (setq ver nil))
                     ((string= u3 "NEWEST") (setq ver :newest))
                     ((string= u3 "*") (setq ver :wild))
                     (t
                      (let ((iv (ignore-errors (parse-integer u3 :junk-allowed nil))))
                        (if (and iv (> iv 0))
                            (setq ver iv)
                            (%path-parse-error "Invalid logical version"))))))))
              (t (%path-parse-error "Too many '.' in logical pathname")))))
        (%make-lisp-pn host-str :unspecific dir nm tp ver t)))))

(defun %parse-namestring-lisp (raw &optional host defaults)
  (let ((cidx (%find-colon-before-slash raw))
        (has-semi (%find-char #\; raw)))
    (cond
      (host
       (if (or (%logical-host-defined-p host)
               (and defaults (%lp-logical-p defaults) (%logical-word-p host)))
           (%parse-logical-namestring-lisp raw host)
           (if cidx
               (let ((h2 (%str-slice raw 0 cidx)))
                 (if (string= h2 host)
                     (%parse-physical-namestring-lisp (%str-slice raw (1+ cidx)))
                     (%path-parse-error "Host mismatch")))
               (%parse-physical-namestring-lisp raw))))
      (cidx
       (let ((h (%str-slice raw 0 cidx)))
         (if (and (%logical-word-p h) (or (%logical-host-defined-p h) has-semi))
             (%parse-logical-namestring-lisp raw nil)
             (%parse-physical-namestring-lisp raw))))
      ((and defaults (%lp-logical-p defaults))
       (%parse-logical-namestring-lisp raw (%lp-host defaults)))
      (t (%parse-physical-namestring-lisp raw)))))

(defvar *%path-initialized* t)

(defun %path-ensure-init ()
  (unless *%path-initialized*
    (cl::%ensure-subsys 1)))

;;; ---- Default Pathname Defaults ----

(defvar *default-pathname-defaults*
  (%make-lisp-pn nil nil nil nil nil nil nil))

(defun %sync-default-pathname-defaults ()
  (when *%path-native-ok*
    (unless (%path-prim-pathnamep *default-pathname-defaults*)
      (setq *default-pathname-defaults*
            (%path-prim-make-pathname-spec
              (list nil nil nil nil nil nil nil nil nil nil nil nil nil :local))))))

;;; ---- Coercion & Validation Helpers ----

(defun %coerce-pn (x &optional (who "pathname"))
  (%path-ensure-init)
  (if *%path-native-ok*
      (%path-prim-pathname x)
      (cond
        ((%lisp-pn-p x) x)
        ((%path-prim-pathnamep x) (%parse-namestring-lisp (%path-prim-namestring x) nil nil))
        ((stringp x) (%parse-namestring-lisp x nil nil))
        ((streamp x) (%path-file-error x who))
        (t (%path-type-error x '(or pathname string file-stream))))))

;;; ---- Formatting (Lisp Fallback) ----

(defun %comp-str (c)
  (cond
    ((or (null c) (eq c :unspecific)) "")
    ((eq c :wild) "*")
    (t c)))

(defun %dir-item-str (it)
  (cond
    ((stringp it) it)
    ((eq it :wild) "*")
    ((eq it :wild-inferiors) "**")
    ((or (eq it :up) (eq it :back)) "..")
    (t "")))

(defun %join-strings (sep xs)
  (if (null xs)
      ""
      (let ((acc (car xs)))
        (dolist (x (cdr xs))
          (setq acc (%str-cat3 acc sep x)))
        acc)))

(defun %file-namestring-lisp (p)
  (let* ((nm (%comp-str (%lp-name p)))
         (tp-val (%lp-type p))
         (tp-p (and tp-val (not (eq tp-val :unspecific))))
         (tp (%comp-str tp-val))
         (base (if tp-p (%str-cat3 nm "." tp) nm))
         (v (%lp-ver p))
         (vstr (if (%lp-logical-p p)
                   (cond
                     ((or (null v) (eq v :unspecific)) "")
                     ((eq v :newest) ".NEWEST")
                     ((eq v :wild) ".*")
                     ((integerp v) (%str-cat2 "." (write-to-string v)))
                     (t ""))
                   "")))
    (%str-cat2 base vstr)))

(defun %dir-namestring-lisp (p)
  (let ((d (%lp-dir p)))
    (if (%lp-logical-p p)
        (cond
          ((or (null d) (eq d :unspecific)) ";")
          ((eq (car d) :absolute)
           (if (null (cdr d))
               ""
               (%str-cat2 (%join-strings ";" (mapcar #'%dir-item-str (cdr d))) ";")))
          (t
           (if (null (cdr d))
               ";"
               (%str-cat3 ";" (%join-strings ";" (mapcar #'%dir-item-str (cdr d))) ";"))))
        (cond
          ((or (null d) (eq d :unspecific)) "")
          ((eq (car d) :absolute)
           (if (null (cdr d))
               "/"
               (%str-cat3 "/" (%join-strings "/" (mapcar #'%dir-item-str (cdr d))) "/")))
          (t
           (if (null (cdr d))
               ""
               (%str-cat2 (%join-strings "/" (mapcar #'%dir-item-str (cdr d))) "/")))))))

(defun %host-namestring-lisp (p)
  (if (and (%lp-logical-p p) (stringp (%lp-host p)))
      (%lp-host p)
      ""))

(defun %namestring-lisp (p)
  (let ((hp (if (and (%lp-logical-p p) (stringp (%lp-host p)))
                (%str-cat2 (%lp-host p) ":")
                "")))
    (%str-cat3 hp (%dir-namestring-lisp p) (%file-namestring-lisp p))))

;;; ---- Merging (Lisp Fallback) ----

(defun %collapse-back (items)
  (let ((acc nil))
    (dolist (it items)
      (if (and (eq it :back) (consp acc) (stringp (car acc)))
          (setq acc (cdr acc))
          (setq acc (cons it acc))))
    (nreverse acc)))

(defun %merge-dirs-lisp (d def)
  (cond
    ((null d) def)
    ((eq d :unspecific) :unspecific)
    ((eq (car d) :absolute) (cons :absolute (%collapse-back (cdr d))))
    ((eq (car d) :relative)
     (cond
       ((and (consp def) (eq (car def) :absolute))
        (cons :absolute (%collapse-back (append (cdr def) (cdr d)))))
       ((and (consp def) (eq (car def) :relative))
        (cons :relative (%collapse-back (append (cdr def) (cdr d)))))
       (t (cons :relative (%collapse-back (cdr d))))))
    (t d)))

(defun %merge-pathnames-lisp (p def &optional (default-ver :newest))
  (let* ((nh (if (null (%lp-host p)) (%lp-host def) (%lp-host p)))
         (nlog (if (%lp-logical-p p)
                   t
                   (if (null (%lp-host p)) (%lp-logical-p def) nil)))
         (ndev (if (null (%lp-device p)) (%lp-device def) (%lp-device p)))
         (ndir (%merge-dirs-lisp (%lp-dir p) (%lp-dir def)))
         (nnm (if (null (%lp-name p)) (%lp-name def) (%lp-name p)))
         (ntp (if (null (%lp-type p)) (%lp-type def) (%lp-type p)))
         (nver (cond
                 ((not (null (%lp-ver p))) (%lp-ver p))
                 ((not (null (%lp-name p))) default-ver)
                 ((not (null (%lp-ver def))) (%lp-ver def))
                 (t default-ver))))
    (%make-lisp-pn nh ndev ndir nnm ntp nver nlog)))

;;; ---- Wildcards, Matching & Translation (Lisp Fallback) ----

(defun %wild-comp-p (c)
  (or (eq c :wild) (and (stringp c) (%find-char #\* c))))

(defun %wild-dir-p (d)
  (and (consp d)
       (some (lambda (it)
               (or (eq it :wild)
                   (eq it :wild-inferiors)
                   (and (stringp it) (%find-char #\* it))))
             (cdr d))))

(defun %wild-pathname-p-lisp (p field)
  (cond
    ((eq field :host) (eq (%lp-host p) :wild))
    ((eq field :device) (eq (%lp-device p) :wild))
    ((eq field :directory) (%wild-dir-p (%lp-dir p)))
    ((eq field :name) (%wild-comp-p (%lp-name p)))
    ((eq field :type) (%wild-comp-p (%lp-type p)))
    ((eq field :version) (eq (%lp-ver p) :wild))
    ((null field)
     (or (eq (%lp-host p) :wild)
         (eq (%lp-device p) :wild)
         (%wild-dir-p (%lp-dir p))
         (%wild-comp-p (%lp-name p))
         (%wild-comp-p (%lp-type p))
         (eq (%lp-ver p) :wild)))
    (t (%path-type-error field '(member nil :host :device :directory :name :type :version)))))

(defun %starts-with-at-p (s off pat fold-p)
  (let ((plen (length pat)))
    (if (> (+ off plen) (length s))
        nil
        (let ((i 0) (ok t))
          (tagbody
           lp
             (when (and ok (< i plen))
               (let ((c1 (char s (+ off i)))
                     (c2 (char pat i)))
                 (unless (if fold-p (char-equal c1 c2) (char= c1 c2))
                   (setq ok nil)))
               (setq i (1+ i))
               (go lp)))
          ok))))

(defun %match-glob-parts (parts s fold-p)
  (let ((slen (length s)))
    (cond
      ((null parts) (values nil nil))
      ((null (cdr parts))
       (let ((ex (car parts)))
         (if (and (= (length ex) slen) (%starts-with-at-p s 0 ex fold-p))
             (values t nil)
             (values nil nil))))
      (t
       (let* ((p0 (car parts))
              (p0-len (length p0))
              (rev (reverse (cdr parts)))
              (last-pat (car rev))
              (mid-pats (reverse (cdr rev)))
              (last-len (length last-pat))
              (last-start (- slen last-len)))
         (if (or (< last-start p0-len)
                 (not (%starts-with-at-p s 0 p0 fold-p))
                 (not (%starts-with-at-p s last-start last-pat fold-p)))
             (values nil nil)
             (let ((pos p0-len)
                   (caps nil)
                   (ok t))
               (dolist (mp mid-pats)
                 (when ok
                   (let ((found nil)
                         (p pos)
                         (limit (- last-start (length mp))))
                     (tagbody
                      flp
                        (when (and (null found) (<= p limit))
                          (if (%starts-with-at-p s p mp fold-p)
                              (setq found p)
                              (setq p (1+ p)))
                          (go flp)))
                     (if found
                         (progn
                           (setq caps (cons (%str-slice s pos found) caps))
                           (setq pos (+ found (length mp))))
                         (setq ok nil)))))
               (if ok
                   (values t (nreverse (cons (%str-slice s pos last-start) caps)))
                   (values nil nil)))))))))

(defun %comp-pieces (c)
  (cond
    ((eq c :wild) (list "" ""))
    ((stringp c) (%split-char #\* c))
    (t nil)))

(defun %match-comp (src pat fold-p)
  (cond
    ((eq pat :wild)
     (values t (list (cond
                       ((or (null src) (eq src :unspecific)) "")
                       ((eq src :wild) "*")
                       (t src)))))
    ((and (or (null src) (eq src :unspecific))
          (or (null pat) (eq pat :unspecific)))
     (values t nil))
    ((and (stringp src) (stringp pat))
     (%match-glob-parts (%split-char #\* pat) src fold-p))
    (t (values nil nil))))

(defun %match-dir-items (src pat fold-p)
  (cond
    ((and (null src) (null pat)) (values t nil))
    ((and (consp pat) (eq (car pat) :wild-inferiors))
     (let ((pat-rest (cdr pat))
           (consumed nil)
           (rem src)
           (done nil)
           (ok nil)
           (caps nil))
       (tagbody
        lp
          (when (not done)
            (multiple-value-bind (tok tcaps) (%match-dir-items rem pat-rest fold-p)
              (if tok
                  (progn
                    (setq ok t)
                    (setq caps (cons (cons :inf (reverse consumed)) tcaps))
                    (setq done t))
                  (if (consp rem)
                      (progn
                        (setq consumed (cons (car rem) consumed))
                        (setq rem (cdr rem)))
                      (setq done t))))
            (go lp)))
       (values ok caps)))
    ((and (consp src) (consp pat) (stringp (car src)) (eq (car pat) :wild))
     (multiple-value-bind (tok tcaps) (%match-dir-items (cdr src) (cdr pat) fold-p)
       (if tok (values t (cons (cons :lit (car src)) tcaps)) (values nil nil))))
    ((and (consp src) (consp pat) (stringp (car src)) (stringp (car pat)))
     (if (%find-char #\* (car pat))
         (multiple-value-bind (mok mcaps) (%match-glob-parts (%split-char #\* (car pat)) (car src) fold-p)
           (if mok
               (multiple-value-bind (tok tcaps) (%match-dir-items (cdr src) (cdr pat) fold-p)
                 (if tok
                     (values t (append (mapcar (lambda (c) (cons :lit c)) mcaps) tcaps))
                     (values nil nil)))
               (values nil nil)))
         (if (if fold-p (string-equal (car src) (car pat)) (string= (car src) (car pat)))
             (%match-dir-items (cdr src) (cdr pat) fold-p)
             (values nil nil))))
    ((and (consp src) (consp pat) (eq (car src) (car pat)))
     (if (eq (car pat) :wild)
         (multiple-value-bind (tok tcaps) (%match-dir-items (cdr src) (cdr pat) fold-p)
           (if tok (values t (cons (cons :lit "*") tcaps)) (values nil nil)))
         (%match-dir-items (cdr src) (cdr pat) fold-p)))
    (t (values nil nil))))

(defun %pathname-match-captures-lisp (src wild)
  (let* ((fold-p (or (%lp-logical-p src) (%lp-logical-p wild)))
         (hs (%lp-host src))
         (hw (%lp-host wild))
         (host-ok (or (null hw) (eq hw :unspecific) (eq hw :wild)
                      (and (stringp hs) (stringp hw)
                           (if fold-p (string-equal hs hw) (string= hs hw)))))
         (ds (%lp-device src))
         (dw (%lp-device wild))
         (dev-ok (or (null dw) (eq dw :unspecific) (eq dw :wild)
                     (and (stringp ds) (stringp dw)
                          (if fold-p (string-equal ds dw) (string= ds dw)))))
         (vs (%lp-ver src))
         (vw (%lp-ver wild))
         (ver-ok (or (eq vw :wild) (eql vs vw))))
    (if (not (and host-ok dev-ok ver-ok))
        (values nil nil nil nil)
        (let ((d-src (%lp-dir src))
              (d-wild (%lp-dir wild)))
          (multiple-value-bind (d-ok d-caps)
              (cond
                ((or (null d-wild) (eq d-wild :unspecific)) (values t nil))
                ((and (consp d-src) (consp d-wild) (eq (car d-src) (car d-wild)))
                 (%match-dir-items (cdr d-src) (cdr d-wild) fold-p))
                (t (values nil nil)))
            (if (not d-ok)
                (values nil nil nil nil)
                (multiple-value-bind (n-ok n-caps) (%match-comp (%lp-name src) (%lp-name wild) fold-p)
                  (if (not n-ok)
                      (values nil nil nil nil)
                      (multiple-value-bind (t-ok t-caps) (%match-comp (%lp-type src) (%lp-type wild) fold-p)
                        (if t-ok
                            (values t d-caps n-caps t-caps)
                            (values nil nil nil nil)))))))))))

(defun %adapt-trans-str (src-log to-log s)
  (cond
    ((not (stringp s)) s)
    ((eq src-log to-log) s)
    ((and src-log (not to-log)) (%swap-common-local s))
    (t (%str-upcase s))))

(defun %subst-comp (src-log to-log src-comp to-comp caps)
  (cond
    ((or (null to-comp) (eq to-comp :unspecific)) to-comp)
    ((eq to-comp :wild)
     (cond
       ((eq src-comp :wild) :wild)
       ((and (consp caps) (not (string= (car caps) "")))
        (%adapt-trans-str src-log to-log (car caps)))
       ((stringp src-comp) (%adapt-trans-str src-log to-log src-comp))
       (t src-comp)))
    ((and (stringp to-comp) (%find-char #\* to-comp))
     (let ((pieces (%split-char #\* to-comp))
           (acc (car (%split-char #\* to-comp)))
           (cs caps))
       (dolist (p (cdr pieces))
         (when (consp cs)
           (setq acc (%str-cat2 acc (%adapt-trans-str src-log to-log (car cs))))
           (setq cs (cdr cs)))
         (setq acc (%str-cat2 acc p)))
       acc))
    (t (if to-log (%str-upcase to-comp) to-comp))))

(defun %subst-dir-items (src-log to-log to-items caps)
  (let ((acc nil)
        (cs caps))
    (dolist (it to-items)
      (cond
        ((eq it :wild-inferiors)
         (when (consp cs)
           (let ((c (car cs)))
             (setq cs (cdr cs))
             (if (eq (car c) :inf)
                 (dolist (s (cdr c))
                   (setq acc (cons (if (stringp s) (%adapt-trans-str src-log to-log s) s) acc)))
                 (setq acc (cons (%adapt-trans-str src-log to-log (cdr c)) acc))))))
        ((eq it :wild)
         (when (consp cs)
           (let ((c (car cs)))
             (setq cs (cdr cs))
             (if (eq (car c) :inf)
                 (dolist (s (cdr c))
                   (setq acc (cons (if (stringp s) (%adapt-trans-str src-log to-log s) s) acc)))
                 (setq acc (cons (%adapt-trans-str src-log to-log (cdr c)) acc))))))
        ((and (stringp it) (%find-char #\* it))
         (let* ((pieces (%split-char #\* it))
                (built (car pieces)))
           (dolist (p (cdr pieces))
             (when (and (consp cs) (eq (caar cs) :lit))
               (setq built (%str-cat2 built (%adapt-trans-str src-log to-log (cdar cs))))
               (setq cs (cdr cs)))
             (setq built (%str-cat2 built p)))
           (setq acc (cons built acc))))
        ((stringp it) (setq acc (cons (if to-log (%str-upcase it) it) acc)))
        (t (setq acc (cons it acc)))))
    (nreverse acc)))

(defun %translate-pathname-lisp (src from-wild to-wild)
  (multiple-value-bind (ok d-caps n-caps t-caps)
      (%pathname-match-captures-lisp src from-wild)
    (unless ok
      (%path-file-error src "Source pathname does not match FROM-WILDCARD"))
    (let* ((src-log (%lp-logical-p src))
           (to-log (%lp-logical-p to-wild))
           (d-to (%lp-dir to-wild))
           (new-dir (cond
                      ((or (null d-to) (eq d-to :unspecific))
                       (let ((ds (%lp-dir src)))
                         (if (consp ds)
                             (cons (car ds)
                                   (mapcar (lambda (it)
                                             (if (stringp it) (%convert-str-case to-log :local it) it))
                                           (cdr ds)))
                             ds)))
                      (t (cons (car d-to) (%subst-dir-items src-log to-log (cdr d-to) d-caps)))))
           (new-name (%subst-comp src-log to-log (%lp-name src) (%lp-name to-wild) n-caps))
           (new-type (%subst-comp src-log to-log (%lp-type src) (%lp-type to-wild) t-caps))
           (new-ver (if (eq (%lp-ver to-wild) :wild) (%lp-ver src) (%lp-ver to-wild))))
      (%make-lisp-pn (%lp-host to-wild) (%lp-device to-wild) new-dir new-name new-type new-ver to-log))))

;;; ---- Public Chapter 19 API ----

(defun pathnamep (object)
  (%path-ensure-init)
  (if *%path-native-ok*
      (%path-prim-pathnamep object)
      (or (%lisp-pn-p object) (%path-prim-pathnamep object))))

(defun %logical-pathname-p (object)
  (%path-ensure-init)
  (if *%path-native-ok*
      (%path-prim-logical-pathname-p object)
      (cond
        ((%lisp-pn-p object) (%lp-logical-p object))
        ((%path-prim-pathnamep object)
         (%lp-logical-p (%parse-namestring-lisp (%path-prim-namestring object) nil nil)))
        (t nil))))

(defun pathname (pathspec)
  (%coerce-pn pathspec "pathname"))

(defun make-pathname (&key (host nil host-p)
                           (device nil device-p)
                           (directory nil directory-p)
                           (name nil name-p)
                           (type nil type-p)
                           (version nil version-p)
                           defaults
                           (case :local))
  (%path-ensure-init)
  (unless (or (eq case :local) (eq case :common))
    (%path-type-error case '(member :local :common)))
  (if *%path-native-ok*
      (%path-prim-make-pathname-spec
        (list host-p host device-p device directory-p directory
              name-p name type-p type version-p version
              (if defaults (%coerce-pn defaults "make-pathname") nil)
              case))
      (let* ((def-pn (if defaults (%coerce-pn defaults "make-pathname") nil))
             (h-raw (if host-p host (if def-pn (%lp-host def-pn) nil)))
             (log-p (cond
                      ((and host-p (stringp host) (%logical-host-defined-p host)) t)
                      (def-pn (%lp-logical-p def-pn))
                      (t nil)))
             (h (if (stringp h-raw) (%convert-str-case log-p case h-raw) h-raw))
             (dev (if device-p
                      (if (stringp device) (%convert-str-case log-p case device) device)
                      (if def-pn (%lp-device def-pn) nil)))
             (dir-raw (if directory-p
                          (cond
                            ((null directory) nil)
                            ((eq directory :unspecific) :unspecific)
                            ((eq directory :wild) '(:absolute :wild-inferiors))
                            ((stringp directory) (list :absolute directory))
                            ((consp directory) directory)
                            (t (%path-type-error directory '(or list string (member nil :wild :unspecific)))))
                          (if def-pn (%lp-dir def-pn) nil)))
             (dir (%convert-dir-case log-p case dir-raw))
             (nm-raw (if name-p name (if def-pn (%lp-name def-pn) nil)))
             (nm (cond
                   ((and (stringp nm-raw) (string= nm-raw "*")) :wild)
                   ((stringp nm-raw) (%convert-str-case log-p case nm-raw))
                   (t nm-raw)))
             (tp-raw (if type-p type (if def-pn (%lp-type def-pn) nil)))
             (tp (cond
                   ((and (stringp tp-raw) (string= tp-raw "*")) :wild)
                   ((stringp tp-raw) (%convert-str-case log-p case tp-raw))
                   (t tp-raw)))
             (ver (if version-p version (if def-pn (%lp-ver def-pn) nil))))
        (%make-lisp-pn h dev dir nm tp ver log-p))))

(defun pathname-host (pathspec &key (case :local))
  (if *%path-native-ok*
      (%path-prim-pathname-host (%coerce-pn pathspec "pathname-host") case)
      (let ((p (%coerce-pn pathspec "pathname-host")))
        (%convert-str-case (%lp-logical-p p) case (%lp-host p)))))

(defun pathname-device (pathspec &key (case :local))
  (if *%path-native-ok*
      (%path-prim-pathname-device (%coerce-pn pathspec "pathname-device") case)
      (let ((p (%coerce-pn pathspec "pathname-device")))
        (%convert-str-case (%lp-logical-p p) case (%lp-device p)))))

(defun pathname-directory (pathspec &key (case :local))
  (if *%path-native-ok*
      (%path-prim-pathname-directory (%coerce-pn pathspec "pathname-directory") case)
      (let ((p (%coerce-pn pathspec "pathname-directory")))
        (%convert-dir-case (%lp-logical-p p) case (%lp-dir p)))))

(defun pathname-name (pathspec &key (case :local))
  (if *%path-native-ok*
      (%path-prim-pathname-name (%coerce-pn pathspec "pathname-name") case)
      (let ((p (%coerce-pn pathspec "pathname-name")))
        (%convert-str-case (%lp-logical-p p) case (%lp-name p)))))

(defun pathname-type (pathspec &key (case :local))
  (if *%path-native-ok*
      (%path-prim-pathname-type (%coerce-pn pathspec "pathname-type") case)
      (let ((p (%coerce-pn pathspec "pathname-type")))
        (%convert-str-case (%lp-logical-p p) case (%lp-type p)))))

(defun pathname-version (pathspec)
  (if *%path-native-ok*
      (%path-prim-pathname-version (%coerce-pn pathspec "pathname-version"))
      (%lp-ver (%coerce-pn pathspec "pathname-version"))))

(defun parse-namestring (thing &optional host (default-pathname nil default-pathname-p)
                               &key (start 0) end junk-allowed)
  (%path-ensure-init)
  (let ((default-pathname (if default-pathname-p default-pathname *default-pathname-defaults*)))
    (if *%path-native-ok*
        (let ((def-pn (%coerce-pn default-pathname "parse-namestring")))
          (%path-prim-parse-namestring thing host def-pn start end junk-allowed))
        (let ((def-pn (%coerce-pn default-pathname "parse-namestring"))
              (host-str (cond
                          ((null host) nil)
                          ((stringp host) host)
                          ((%lisp-pn-p host) (%lp-host host))
                          ((%path-prim-pathnamep host)
                           (%lp-host (%parse-namestring-lisp (%path-prim-namestring host) nil nil)))
                          (t (%path-type-error host '(or string pathname null))))))
          (cond
            ((or (%lisp-pn-p thing) (%path-prim-pathnamep thing))
             (let ((pn (%coerce-pn thing "parse-namestring")))
               (when (and host-str (not (string-equal host-str (or (%lp-host pn) ""))))
                 (%path-parse-error "Host mismatch"))
               (values pn start)))
            ((stringp thing)
             (let* ((total (length thing))
                    (e (if end (min end total) total))
                    (sub (%str-slice thing start e)))
               (if junk-allowed
                   (handler-case
                       (values (%parse-namestring-lisp sub host-str def-pn) e)
                     (parse-error () (values nil start)))
                   (values (%parse-namestring-lisp sub host-str def-pn) e))))
            (t (%path-type-error thing '(or string pathname file-stream))))))))

(defun merge-pathnames (pathname &optional (default-pathname nil default-pathname-p)
                                           (default-version :newest))
  (%path-ensure-init)
  (let* ((default-pathname (if default-pathname-p default-pathname *default-pathname-defaults*))
         (p (%coerce-pn pathname "merge-pathnames"))
         (d (%coerce-pn default-pathname "merge-pathnames")))
    (if *%path-native-ok*
        (%path-prim-merge-pathnames p d default-version)
        (%merge-pathnames-lisp p d default-version))))

(defun namestring (pathname)
  (let ((p (%coerce-pn pathname "namestring")))
    (if *%path-native-ok*
        (%path-prim-namestring p)
        (%namestring-lisp p))))

(defun file-namestring (pathname)
  (let ((p (%coerce-pn pathname "file-namestring")))
    (if *%path-native-ok*
        (%path-prim-file-namestring p)
        (%file-namestring-lisp p))))

(defun directory-namestring (pathname)
  (let ((p (%coerce-pn pathname "directory-namestring")))
    (if *%path-native-ok*
        (%path-prim-directory-namestring p)
        (%dir-namestring-lisp p))))

(defun host-namestring (pathname)
  (let ((p (%coerce-pn pathname "host-namestring")))
    (if *%path-native-ok*
        (%path-prim-host-namestring p)
        (%host-namestring-lisp p))))

(defun %list-strip-prefix (prefix xs)
  (let ((p prefix)
        (x xs)
        (ok t))
    (tagbody
     lp
       (when (and ok (consp p))
         (if (and (consp x) (equal (car p) (car x)))
             (progn (setq p (cdr p)) (setq x (cdr x)))
             (setq ok nil))
         (go lp)))
    (if ok (values t x) (values nil nil))))

(defun enough-namestring (pathname &optional (defaults nil defaults-p))
  (%path-ensure-init)
  (let* ((defaults (if defaults-p defaults *default-pathname-defaults*))
         (p (%coerce-pn pathname "enough-namestring"))
         (d (%coerce-pn defaults "enough-namestring")))
    (if *%path-native-ok*
        (%path-prim-enough-namestring p d)
        (cond
          ((or (not (eq (%lp-logical-p p) (%lp-logical-p d)))
               (and (%lp-logical-p p) (not (equal (%lp-host p) (%lp-host d)))))
           (%namestring-lisp p))
          ((and (null (%lp-name p)) (null (%lp-type p)) (null (%lp-dir p))) "")
          (t
           (let* ((pd (%lp-dir p))
                  (dd (%lp-dir d))
                  (min-dir (if (and (consp pd) (consp dd)
                                    (eq (car pd) :absolute) (eq (car dd) :absolute))
                               (multiple-value-bind (pref-ok rem) (%list-strip-prefix (cdr dd) (cdr pd))
                                 (if pref-ok
                                     (if (null rem) nil (cons :relative rem))
                                     pd))
                               (if (equal pd dd) nil pd)))
                  (min-nm (if (and (%lp-name d) (equal (%lp-name p) (%lp-name d))) nil (%lp-name p)))
                  (min-tp (if (and (%lp-type d) (equal (%lp-type p) (%lp-type d))) nil (%lp-type p)))
                  (mp (%make-lisp-pn (if (%lp-logical-p p) (%lp-host p) nil)
                                     nil min-dir min-nm min-tp (%lp-ver p) (%lp-logical-p p))))
             (if (and (%lp-logical-p p) (null min-dir))
                 (%file-namestring-lisp mp)
                 (%namestring-lisp mp))))))))

(defun wild-pathname-p (pathname &optional field-key)
  (let ((p (%coerce-pn pathname "wild-pathname-p")))
    (if *%path-native-ok*
        (%path-prim-wild-pathname-p p field-key)
        (%wild-pathname-p-lisp p field-key))))

(defun pathname-match-p (pathname wildcard)
  (let ((p (%coerce-pn pathname "pathname-match-p"))
        (w (%coerce-pn wildcard "pathname-match-p")))
    (if *%path-native-ok*
        (%path-prim-pathname-match-p p w)
        (multiple-value-bind (ok d n tp) (%pathname-match-captures-lisp p w)
          (declare (ignore d n tp))
          ok))))

(defun translate-pathname (source from-wildcard to-wildcard &key)
  (let ((s (%coerce-pn source "translate-pathname"))
        (f (%coerce-pn from-wildcard "translate-pathname"))
        (tw (%coerce-pn to-wildcard "translate-pathname")))
    (if *%path-native-ok*
        (%path-prim-translate-pathname s f tw)
        (%translate-pathname-lisp s f tw))))

(defun logical-pathname (pathspec)
  (if *%path-native-ok*
      (%path-prim-logical-pathname pathspec)
      (cond
        ((%lisp-pn-p pathspec)
         (if (%lp-logical-p pathspec)
             pathspec
             (%path-type-error pathspec 'logical-pathname)))
        ((stringp pathspec) (%parse-logical-namestring-lisp pathspec nil))
        (t (%path-type-error pathspec '(or logical-pathname string file-stream))))))

(defun logical-pathname-translations (host)
  (let ((h (cond
             ((stringp host) host)
             ((%lisp-pn-p host) (or (%lp-host host) (%path-type-error host 'logical-pathname)))
             (t (if *%path-native-ok*
                    (%path-prim-pathname-host host)
                    (%path-type-error host '(or string logical-pathname)))))))
    (if *%path-native-ok*
        (%path-prim-logical-pathname-translations h)
        (let ((entry (%find-logical-host-rules h)))
          (if entry
              (cdr entry)
              (%path-type-error h 'string))))))

(defun (setf logical-pathname-translations) (new-translations host)
  (let ((h (cond
             ((stringp host) host)
             ((%lisp-pn-p host) (or (%lp-host host) (%path-type-error host 'logical-pathname)))
             (t (if *%path-native-ok*
                    (%path-prim-pathname-host host)
                    (%path-type-error host '(or string logical-pathname)))))))
    (if *%path-native-ok*
        (%path-prim-set-logical-pathname-translations h new-translations)
        (let* ((key (%str-upcase h))
               (parsed-rules
                 (mapcar (lambda (row)
                           (unless (and (consp row) (consp (cdr row)) (null (cddr row)))
                             (error "logical-pathname-translations: expected 2-element list"))
                           (let* ((f-raw (car row))
                                  (t-raw (cadr row))
                                  (f-pn (if (%lisp-pn-p f-raw)
                                            f-raw
                                            (%parse-logical-namestring-lisp f-raw key)))
                                  (t-pn (%coerce-pn t-raw "logical-pathname-translations")))
                             (list f-pn t-pn)))
                         new-translations))
               (filtered nil))
          (unless (%logical-word-p key)
            (%path-parse-error "Invalid logical host name"))
          (dolist (item *%logical-host-alist*)
            (unless (string= (car item) key)
              (setq filtered (cons item filtered))))
          (setq *%logical-host-alist* (cons (cons key parsed-rules) (nreverse filtered)))
          new-translations))))

(defun translate-logical-pathname (pathname &key &allow-other-keys)
  (let ((p (%coerce-pn pathname "translate-logical-pathname")))
    (if *%path-native-ok*
        (%path-prim-translate-logical-pathname p)
        (let ((cur p)
              (depth 0))
          (tagbody
           lp
             (when (%lp-logical-p cur)
               (when (> depth 32)
                 (%path-file-error cur "Logical pathname translation cycle"))
               (let* ((rules (logical-pathname-translations (%lp-host cur)))
                      (matched nil))
                 (dolist (rule rules)
                   (when (and (null matched) (pathname-match-p cur (car rule)))
                     (setq matched (%translate-pathname-lisp cur (car rule) (cadr rule)))))
                 (unless matched
                   (%path-file-error cur "No matching logical pathname translation"))
                 (setq cur matched)
                 (setq depth (1+ depth))
                 (go lp))))
          cur))))

(defun load-logical-pathname-translations (host)
  (unless (stringp host)
    (%path-type-error host 'string))
  (if *%path-native-ok*
      (%path-prim-load-logical-pathname-translations host)
      (if (%logical-host-defined-p host)
          nil
          (%path-file-error host "Cannot find logical pathname translations"))))

(defun user-homedir-pathname (&optional host)
  (%path-ensure-init)
  (if *%path-native-ok*
      (%path-prim-user-homedir-pathname host)
      (%coerce-pn (%path-prim-user-homedir-pathname host) "user-homedir-pathname")))

;;; ---- Public Chapter 20 API ----

(defun %phys-namestring-for-interp (p)
  (let ((phys (if (%lp-logical-p p) (translate-logical-pathname p) p)))
    (%namestring-lisp phys)))

(defun %merge-with-defaults-lisp (filespec who)
  (%path-ensure-init)
  (let ((p (%coerce-pn filespec who)))
    (if (wild-pathname-p p)
        (%path-file-error p "Wildcard pathname not allowed")
        (merge-pathnames p *default-pathname-defaults*))))

(defun probe-file (pathspec)
  (%path-ensure-init)
  (let ((p (merge-pathnames (%coerce-pn pathspec "probe-file") *default-pathname-defaults*)))
    (if *%path-native-ok*
        (%path-prim-probe-file p)
        (let ((res (%path-prim-probe-file (%phys-namestring-for-interp p))))
          (if res (%coerce-pn res "probe-file") nil)))))

(defun truename (filespec)
  (let ((p (%merge-with-defaults-lisp filespec "truename")))
    (if *%path-native-ok*
        (%path-prim-truename p)
        (%coerce-pn (%path-prim-truename (%phys-namestring-for-interp p)) "truename"))))

(defun directory (pathspec &key &allow-other-keys)
  (%path-ensure-init)
  (let ((p (merge-pathnames (%coerce-pn pathspec "directory") *default-pathname-defaults*)))
    (if *%path-native-ok*
        (%path-prim-directory p)
        (mapcar (lambda (x) (%coerce-pn x "directory"))
                (%path-prim-directory (%phys-namestring-for-interp p))))))

(defun ensure-directories-exist (pathspec &key verbose)
  (let ((p (%merge-with-defaults-lisp pathspec "ensure-directories-exist")))
    (if *%path-native-ok*
        (multiple-value-bind (_out created)
            (%path-prim-ensure-directories-exist p verbose)
          (declare (ignore _out))
          (values pathspec created))
        (multiple-value-bind (_out created)
            (%path-prim-ensure-directories-exist (%phys-namestring-for-interp p) verbose)
          (declare (ignore _out))
          (values pathspec created)))))

(defun rename-file (filespec new-name)
  (let ((old (%merge-with-defaults-lisp filespec "rename-file"))
        (new (%coerce-pn new-name "rename-file")))
    (when (wild-pathname-p new)
      (%path-file-error new "Wildcard pathname not allowed in rename-file"))
    (if *%path-native-ok*
        (%path-prim-rename-file old new)
        (let* ((old-s (%phys-namestring-for-interp old))
               (new-phys (if (%lp-logical-p new) (translate-logical-pathname new) new))
               (merged-new (merge-pathnames new-phys old))
               (new-s (%namestring-lisp merged-new)))
          (multiple-value-bind (m o-true n-true) (%path-prim-rename-file old-s new-s)
            (values (%coerce-pn m "rename-file")
                    (%coerce-pn o-true "rename-file")
                    (%coerce-pn n-true "rename-file")))))))

(defun delete-file (filespec)
  (let ((p (%merge-with-defaults-lisp filespec "delete-file")))
    (if *%path-native-ok*
        (%path-prim-delete-file p)
        (%path-prim-delete-file (%phys-namestring-for-interp p)))))

(defun file-author (pathspec)
  (let ((p (%merge-with-defaults-lisp pathspec "file-author")))
    (if *%path-native-ok*
        (%path-prim-file-author p)
        (%path-prim-file-author (%phys-namestring-for-interp p)))))

(defun file-write-date (pathspec)
  (let ((p (%merge-with-defaults-lisp pathspec "file-write-date")))
    (if *%path-native-ok*
        (%path-prim-file-write-date p)
        (%path-prim-file-write-date (%phys-namestring-for-interp p)))))

;;; ---- Initialize Native Probe & Register Type Hooks (types.lisp M12 hooks) ----

(defun %path-init ()
  (setq *%path-initialized* t)
  (%probe-native-paths)
  (%sync-default-pathname-defaults))

(if (cl::%ctrl-compiled-runtime-p)
    (progn
      (setq *%path-initialized* nil)
      (cl::%register-subsys 1 #'%path-init))
    (%path-init))

(let ((prev-typep *%typep-ext-hook*)
      (prev-type-of *%type-of-ext-hook*))
  (setq *%typep-ext-hook*
        (lambda (object type-spec env)
          (cond
            ((eq type-spec 'pathname)
             (values (pathnamep object) t))
            ((eq type-spec 'logical-pathname)
             (values (%logical-pathname-p object) t))
            (t
             (if prev-typep
                 (funcall prev-typep object type-spec env)
                 (values nil nil))))))
  (setq *%type-of-ext-hook*
        (lambda (object)
          (cond
            ((%logical-pathname-p object)
             (values 'logical-pathname t))
            ((pathnamep object)
             (values 'pathname t))
            (t
             (if prev-type-of
                 (funcall prev-type-of object)
                 (values nil nil)))))))

;;; ---- Register Chapter 19 & 20 Functions in *%fdef-alist* ----

(unless (cl::%ctrl-compiled-runtime-p)
  (setq *%fdef-alist*
        (list* (cons 'pathnamep #'pathnamep)
               (cons 'pathname #'pathname)
               (cons 'make-pathname #'make-pathname)
               (cons 'pathname-host #'pathname-host)
               (cons 'pathname-device #'pathname-device)
               (cons 'pathname-directory #'pathname-directory)
               (cons 'pathname-name #'pathname-name)
               (cons 'pathname-type #'pathname-type)
               (cons 'pathname-version #'pathname-version)
               (cons 'parse-namestring #'parse-namestring)
               (cons 'merge-pathnames #'merge-pathnames)
               (cons 'namestring #'namestring)
               (cons 'file-namestring #'file-namestring)
               (cons 'directory-namestring #'directory-namestring)
               (cons 'host-namestring #'host-namestring)
               (cons 'enough-namestring #'enough-namestring)
               (cons 'wild-pathname-p #'wild-pathname-p)
               (cons 'pathname-match-p #'pathname-match-p)
               (cons 'translate-pathname #'translate-pathname)
               (cons 'logical-pathname #'logical-pathname)
               (cons 'logical-pathname-translations #'logical-pathname-translations)
               (cons '(setf logical-pathname-translations) #'(setf logical-pathname-translations))
               (cons 'translate-logical-pathname #'translate-logical-pathname)
               (cons 'load-logical-pathname-translations #'load-logical-pathname-translations)
               (cons 'probe-file #'probe-file)
               (cons 'truename #'truename)
               (cons 'directory #'directory)
               (cons 'ensure-directories-exist #'ensure-directories-exist)
               (cons 'rename-file #'rename-file)
               (cons 'delete-file #'delete-file)
               (cons 'file-author #'file-author)
               (cons 'file-write-date #'file-write-date)
               (cons 'user-homedir-pathname #'user-homedir-pathname)
               *%fdef-alist*)))

(in-package "COMMON-LISP-USER")
