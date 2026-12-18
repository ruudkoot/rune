;;;; OS / Process / Environment Extension (--ext=os, M27).
;;;; Implements portable OS, environment, working-directory, filesystem stat,
;;;; and subprocess utilities in RLISP-EXT (nicknames OS, RLISP-OS, UIOP-MIN)
;;;; without leaking any symbols into COMMON-LISP.
;;;; 100% eval-free (no EVAL, LOAD, COMPILE, COMPILE-FILE, READ, MACROEXPAND).

(defpackage "RLISP-EXT"
  (:use "COMMON-LISP")
  (:nicknames "OS" "RLISP-OS" "UIOP-MIN")
  (:export
   ;; Environment variables
   "GETENV"
   "SETENV"
   "UNSETENV"
   "ENVIRONMENT-VARIABLES"
   ;; Command line & process termination
   "COMMAND-LINE-ARGUMENTS"
   "EXIT"
   "QUIT"
   ;; Working directory
   "CURRENT-DIRECTORY"
   "GETCWD"
   "CHDIR"
   ;; Subprocess execution & process handle
   "RUN-PROGRAM"
   "PROCESS-P"
   "PROCESS-PID"
   "PROCESS-EXIT-CODE"
   "PROCESS-ALIVE-P"
   "PROCESS-WAIT"
   "PROCESS-KILL"
   ;; Filesystem / Stat helpers
   "FILE-STAT"
   "FILE-KIND"
   "FILE-SIZE"
   "MAKE-DIRECTORY"
   "DELETE-DIRECTORY"
   "DELETE-FILE-IF-EXISTS"))

(in-package "RLISP-EXT")

;;; ---- Register *features* entries for --ext=os ----

(defvar cl:*features* '(:ansi-cl :common-lisp :ieee-floating-point :rlisp))
(pushnew ':rlisp-ext cl:*features*)
(pushnew ':rlisp-os cl:*features*)

;;; ---- Native Backend Guard ----

;; Native %OS-* backend enabled for both ClInterp and compiled runevm.
(defvar *%os-native-ok* t)

;;; ---- Condition & Designator Helpers ----

(defun %os-type-error (datum expected)
  (if (fboundp 'make-condition)
      (error (funcall (fdefinition 'make-condition)
                      'type-error :datum datum :expected-type expected))
      (error (concatenate 'string
                          "type-error: expected "
                          (prin1-to-string expected)
                          ", got "
                          (prin1-to-string datum)))))

(defun %os-file-error (pathspec msg)
  (if (fboundp 'make-condition)
      (error (funcall (fdefinition 'make-condition)
                      'file-error :pathname pathspec))
      (error msg)))

(defun %os-program-error (msg)
  (if (fboundp 'make-condition)
      (error (funcall (fdefinition 'make-condition)
                      'program-error))
      (error msg)))

(defun %os-require-native (who)
  (error (concatenate 'string
                      who
                      ": requires --ext=os native %OS-* primitives")))

(defun %os-string-designator (x who)
  (cond
    ((stringp x) x)
    ((symbolp x) (symbol-name x))
    ((characterp x) (make-string 1 :initial-element x))
    (t (progn who (%os-type-error x 'string-designator)))))

(defun %os-path-namestring (pathspec)
  (cond
    ((stringp pathspec) pathspec)
    ((pathnamep pathspec) (namestring (translate-logical-pathname pathspec)))
    ((streamp pathspec) (namestring (translate-logical-pathname (pathname pathspec))))
    (t (%os-type-error pathspec '(or pathname string file-stream)))))

(defun %os-ensure-trailing-slash (dir-str)
  (let ((n (length dir-str)))
    (if (and (> n 0) (char= (char dir-str (1- n)) #\/))
        dir-str
        (concatenate 'string dir-str "/"))))

(defun %os-split-lines (str)
  (let ((len (length str))
        (lines nil)
        (start 0)
        (i 0))
    (tagbody
     lp
       (when (< i len)
         (when (char= (char str i) #\Newline)
           (let ((end (if (and (> i start) (char= (char str (1- i)) #\Return))
                          (1- i)
                          i)))
             (push (subseq str start end) lines))
           (setq start (1+ i)))
         (setq i (1+ i))
         (go lp)))
    (when (< start len)
      (push (subseq str start len) lines))
    (nreverse lines)))

(defun %os-read-stream-to-string (strm)
  (let ((buf (make-array 64 :element-type 'character :fill-pointer 0 :adjustable t)))
    (tagbody
     lp
       (let ((ch (read-char strm nil :eof)))
         (unless (eq ch :eof)
           (vector-push-extend ch buf)
           (go lp))))
    (let* ((n (length buf))
           (out (make-string n)))
      (dotimes (i n)
        (setf (char out i) (char buf i)))
      out)))

;;; ---- Fallback Environment Store (when %OS-* SML primitives are not yet wired) ----

(defvar *%os-fallback-env* nil)

(defun %os-split-env-entry (entry)
  (let ((pos (position #\= entry)))
    (if pos
        (cons (subseq entry 0 pos) (subseq entry (1+ pos)))
        (cons entry ""))))

;;; ---- Environment Variables ----

(defun getenv (name)
  "Return the string value of environment variable NAME, or NIL if unset."
  (let ((key (%os-string-designator name "getenv")))
    (if *%os-native-ok*
        (cl::%os-getenv key)
        (let ((cell (assoc key *%os-fallback-env* :test #'string=)))
          (if cell (cdr cell) nil)))))

(defun setenv (name value &optional (overwrite t))
  "Set environment variable NAME to VALUE (or unset if VALUE is NIL).
When OVERWRITE is NIL and NAME is already set, leave it unchanged.
Returns the resulting value or NIL."
  (let ((key (%os-string-designator name "setenv")))
    (if (null value)
        (progn
          (unsetenv key)
          nil)
        (let ((val (%os-string-designator value "setenv")))
          (if *%os-native-ok*
              (cl::%os-setenv key val (if overwrite t nil))
              (let ((cell (assoc key *%os-fallback-env* :test #'string=)))
                (cond
                  ((null cell)
                   (push (cons key val) *%os-fallback-env*)
                   val)
                  (overwrite
                   (rplacd cell val)
                   val)
                  (t (cdr cell)))))))))

(defun unsetenv (name)
  "Remove environment variable NAME from the process environment.
Returns T if it was present, NIL otherwise."
  (let ((key (%os-string-designator name "unsetenv")))
    (if *%os-native-ok*
        (cl::%os-unsetenv key)
        (let ((cell (assoc key *%os-fallback-env* :test #'string=)))
          (if cell
              (progn
                (setq *%os-fallback-env* (remove cell *%os-fallback-env* :test #'eq))
                t)
              nil)))))

(defun (setf getenv) (new-value name)
  "Set environment variable NAME to NEW-VALUE, or unset if NEW-VALUE is NIL."
  (if (null new-value)
      (progn (unsetenv name) nil)
      (setenv name new-value t)))

(defun environment-variables ()
  "Return the process environment as an alist of (NAME . VALUE) string pairs."
  (if *%os-native-ok*
      (mapcar #'%os-split-env-entry (cl::%os-environ))
      (mapcar (lambda (p) (cons (car p) (cdr p))) *%os-fallback-env*)))

;;; ---- Command-Line Arguments & Process Exit ----

(defun command-line-arguments ()
  "Return the list of command-line argument strings passed to the program."
  (if *%os-native-ok*
      (cl::%os-argv)
      nil))

(defun exit (&rest args)
  "Terminate the process with exit status CODE (default 0).
Accepts either (exit [code]) or (exit &key (code 0) abort)."
  (let ((code 0)
        (abort-p nil))
    (cond
      ((null args) nil)
      ((or (integerp (car args)) (eq (car args) t) (null (car args)))
       (let ((c (car args)))
         (setq code (cond ((eq c t) 0) ((null c) 1) (t c))))
       (when (cdr args)
         (setq abort-p (if (cadr args) t nil))))
      (t
       (let ((cur args))
         (tagbody
          lp
            (when (consp cur)
              (unless (consp (cdr cur))
                (%os-program-error "exit: odd number of keyword arguments"))
              (let ((k (car cur))
                    (v (cadr cur)))
                (cond
                  ((eq k :code)
                   (setq code (cond ((eq v t) 0) ((null v) 1) ((integerp v) v)
                                    (t (%os-type-error v '(or integer boolean))))))
                  ((eq k :abort)
                   (setq abort-p (if v t nil)))
                  (t (%os-program-error "exit: unknown keyword argument"))))
              (setq cur (cddr cur))
              (go lp))))))
    (if *%os-native-ok*
        (cl::%os-exit code abort-p)
        (%os-require-native "exit"))))

(defun quit (&rest args)
  "Alias for EXIT."
  (apply #'exit args))

;;; ---- Working Directory ----

(defun getcwd ()
  "Return the current working directory as a string."
  (if *%os-native-ok*
      (cl::%os-getcwd)
      (%os-require-native "getcwd")))

(defun chdir (directory)
  "Change the current working directory to DIRECTORY (pathname or string)."
  (let ((dir-str (%os-path-namestring directory)))
    (if *%os-native-ok*
        (cl::%os-chdir dir-str)
        (%os-require-native "chdir"))))

(defun current-directory ()
  "Return the current working directory as a directory PATHNAME."
  (pathname (%os-ensure-trailing-slash (getcwd))))

(defun (setf current-directory) (new-directory)
  "Change the current working directory to NEW-DIRECTORY."
  (chdir new-directory)
  (current-directory))

;;; ---- Filesystem Stat & Directory Helpers ----

(defun file-stat (pathspec &key (follow-symlinks t) (if-does-not-exist :error))
  "Return a property list of POSIX stat metadata for PATHSPEC, or NIL if absent
when :IF-DOES-NOT-EXIST is NIL."
  (let ((path-str (%os-path-namestring pathspec)))
    (if *%os-native-ok*
        (let ((st (cl::%os-stat path-str (if follow-symlinks t nil))))
          (if st
              st
              (if if-does-not-exist
                  (%os-file-error pathspec
                                  (concatenate 'string "file-stat: no such file: " path-str))
                  nil)))
        (%os-require-native "file-stat"))))

(defun file-kind (pathspec &key (follow-symlinks t))
  "Return a keyword describing the kind of PATHSPEC (:REGULAR-FILE, :DIRECTORY,
:SYMBOLIC-LINK, :FIFO, :SOCKET, :CHARACTER-DEVICE, :BLOCK-DEVICE, :OTHER), or NIL
if the file does not exist."
  (let ((st (file-stat pathspec :follow-symlinks follow-symlinks :if-does-not-exist nil)))
    (if st (getf st :kind) nil)))

(defun file-size (pathspec &key (follow-symlinks t))
  "Return the size in bytes of PATHSPEC."
  (let ((st (file-stat pathspec :follow-symlinks follow-symlinks :if-does-not-exist :error)))
    (getf st :size)))

(defun make-directory (pathspec &key (mode #o755) parents)
  "Create directory PATHSPEC with permissions MODE (default #o755).
When PARENTS is true, create missing parent directories like mkdir -p."
  (unless (integerp mode)
    (%os-type-error mode 'integer))
  (let ((path-str (%os-path-namestring pathspec)))
    (when parents
      (ensure-directories-exist (pathname (%os-ensure-trailing-slash path-str))))
    (if *%os-native-ok*
        (if (and parents (eq (file-kind path-str :follow-symlinks t) :directory))
            t
            (cl::%os-mkdir path-str mode))
        (if parents
            t
            (%os-require-native "make-directory")))))

(defun delete-directory (pathspec)
  "Remove the empty directory PATHSPEC."
  (let ((path-str (%os-path-namestring pathspec)))
    (if *%os-native-ok*
        (cl::%os-rmdir path-str)
        (%os-require-native "delete-directory"))))

(defun delete-file-if-exists (pathspec)
  "Delete PATHSPEC if it exists, returning T if deleted or NIL if absent."
  (if *%os-native-ok*
      (if (file-kind pathspec :follow-symlinks nil)
          (progn
            (delete-file pathspec)
            t)
          nil)
      (if (probe-file pathspec)
          (progn
            (delete-file pathspec)
            t)
          nil)))

;;; ---- Subprocess Handle & Execution ----

(defconstant *%process-tag* '%rlisp-os-process)

(defun %make-process-handle (pid alive-p exit-code output-val error-val)
  (vector *%process-tag* pid alive-p exit-code output-val error-val))

(defun process-p (x)
  "Return T if X is an RLISP-EXT process handle, NIL otherwise."
  (and (simple-vector-p x)
       (= (length x) 6)
       (eq (svref x 0) *%process-tag*)))

(defun %need-process (proc who)
  (unless (process-p proc)
    (%os-type-error proc 'process))
  who)

(defun process-pid (process)
  "Return the integer PID of PROCESS."
  (%need-process process "process-pid")
  (svref process 1))

(defun %decode-sig (sig)
  (cond
    ((integerp sig) sig)
    ((eq sig :sigterm) 15)
    ((eq sig :sigkill) 9)
    ((eq sig :sigint) 2)
    ((eq sig :sighup) 1)
    (t (%os-type-error sig '(or integer (member :sigterm :sigkill :sigint :sighup))))))

(defun process-alive-p (process)
  "Return T if PROCESS is still running, NIL if it has exited."
  (%need-process process "process-alive-p")
  (if (not (svref process 2))
      nil
      (if *%os-native-ok*
          (let ((code (cl::%os-waitpid (svref process 1) t)))
            (if code
                (progn
                  (setf (svref process 2) nil)
                  (setf (svref process 3) code)
                  nil)
                t))
          t)))

(defun process-exit-code (process)
  "Return the integer exit code of PROCESS if exited, or NIL if still running."
  (%need-process process "process-exit-code")
  (when (svref process 2)
    (process-alive-p process))
  (svref process 3))

(defun process-wait (process)
  "Wait for PROCESS to terminate and return its integer exit code."
  (%need-process process "process-wait")
  (if (not (svref process 2))
      (svref process 3)
      (if *%os-native-ok*
          (let ((code (cl::%os-waitpid (svref process 1) nil)))
            (setf (svref process 2) nil)
            (setf (svref process 3) code)
            code)
          (%os-require-native "process-wait"))))

(defun process-kill (process &optional (signal :sigterm))
  "Send SIGNAL (default :SIGTERM) to PROCESS."
  (%need-process process "process-kill")
  (let ((sig (%decode-sig signal)))
    (if *%os-native-ok*
        (cl::%os-kill (svref process 1) sig)
        (%os-require-native "process-kill"))))

(defun %os-normalize-command (command)
  (cond
    ((stringp command)
     (values #+win32 "cmd.exe" #-win32 "/bin/sh"
             #+win32 (list "/c" command) #-win32 (list "-c" command)))
    ((and (consp command) (or (stringp (car command)) (symbolp (car command)) (characterp (car command))))
     (values (%os-string-designator (car command) "run-program")
             (mapcar (lambda (a) (%os-string-designator a "run-program"))
                     (cdr command))))
    (t (%os-type-error command '(or string cons)))))

(defun %os-normalize-env (environment)
  (cond
    ((null environment) :inherit)
    ((eq environment :inherit) :inherit)
    ((eq environment :empty) nil)
    ((consp environment)
     (mapcar (lambda (entry)
               (cond
                 ((stringp entry) entry)
                 ((consp entry)
                  (concatenate 'string
                               (%os-string-designator (car entry) "run-program")
                               "="
                               (%os-string-designator (cdr entry) "run-program")))
                 (t (%os-type-error entry '(or string cons)))))
             environment))
    (t (%os-type-error environment '(or list (member :inherit :empty))))))

(defun %os-normalize-input (input)
  (cond
    ((null input) nil)
    ((eq input t) t)
    ((stringp input) input)
    ((pathnamep input) (list :file (%os-path-namestring input)))
    ((and (streamp input) (input-stream-p input)) (%os-read-stream-to-string input))
    (t (%os-type-error input '(or null (eql t) string pathname stream)))))

(defun %os-normalize-out-mode (spec allow-output-p)
  (cond
    ((null spec) (values nil nil))
    ((eq spec t) (values t nil))
    ((eq spec :string) (values :string nil))
    ((eq spec :lines) (values :string :lines))
    ((and allow-output-p (eq spec :output)) (values :output nil))
    ((or (stringp spec) (pathnamep spec))
     (values (list :file (%os-path-namestring spec)) nil))
    ((and (streamp spec) (output-stream-p spec))
     (values :string spec))
    (t (%os-type-error spec '(or null (eql t) (member :string :lines :output) string pathname stream)))))

(defun run-program (command &key input output error (wait t) (search t)
                                 environment directory)
  "Execute external COMMAND (a shell command string or (PROGRAM . ARGS) list).
When WAIT is true (the default), returns (VALUES STDOUT STDERR EXIT-CODE).
When WAIT is NIL, spawns asynchronously and returns a PROCESS handle."
  (unless *%os-native-ok*
    (%os-require-native "run-program"))
  (multiple-value-bind (prog args) (%os-normalize-command command)
    (let ((env-spec (%os-normalize-env environment))
          (dir-spec (if directory (%os-path-namestring directory) nil))
          (in-spec (%os-normalize-input input)))
      (multiple-value-bind (out-prim out-post) (%os-normalize-out-mode output nil)
        (multiple-value-bind (err-prim err-post) (%os-normalize-out-mode error t)
          (let ((raw (cl::%os-run-program prog args env-spec dir-spec
                                          (if search t nil)
                                          in-spec out-prim err-prim
                                          (if wait t nil))))
            (if wait
                (let* ((raw-out (car raw))
                       (raw-err (cadr raw))
                       (code (caddr raw))
                       (final-out
                        (cond
                          ((eq out-post :lines) (if raw-out (%os-split-lines raw-out) nil))
                          ((and (streamp out-post) raw-out)
                           (write-string raw-out out-post)
                           nil)
                          (t raw-out)))
                       (final-err
                        (cond
                          ((eq err-post :lines) (if raw-err (%os-split-lines raw-err) nil))
                          ((and (streamp err-post) raw-err)
                           (write-string raw-err err-post)
                           nil)
                          (t raw-err))))
                  (values final-out final-err code))
                (%make-process-handle (car raw) t nil nil nil))))))))

;;; ---- Register Exported OS Functions in Function Table ----

(progn
  (dolist (pair
           (list (cons 'getenv #'getenv)
                 (cons '(setf getenv) #'(setf getenv))
                 (cons 'setenv #'setenv)
                 (cons 'unsetenv #'unsetenv)
                 (cons 'environment-variables #'environment-variables)
                 (cons 'command-line-arguments #'command-line-arguments)
                 (cons 'exit #'exit)
                 (cons 'quit #'quit)
                 (cons 'getcwd #'getcwd)
                 (cons 'chdir #'chdir)
                 (cons 'current-directory #'current-directory)
                 (cons '(setf current-directory) #'(setf current-directory))
                 (cons 'file-stat #'file-stat)
                 (cons 'file-kind #'file-kind)
                 (cons 'file-size #'file-size)
                 (cons 'make-directory #'make-directory)
                 (cons 'delete-directory #'delete-directory)
                 (cons 'delete-file-if-exists #'delete-file-if-exists)
                 (cons 'process-p #'process-p)
                 (cons 'process-pid #'process-pid)
                 (cons 'process-alive-p #'process-alive-p)
                 (cons 'process-exit-code #'process-exit-code)
                 (cons 'process-wait #'process-wait)
                 (cons 'process-kill #'process-kill)
                 (cons 'run-program #'run-program)))
    (cl::%clear-fmakunbound (car pair))
    (cl::%set-fdef-entry (car pair) (cdr pair))))

(in-package "COMMON-LISP")
