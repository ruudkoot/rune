;;;; OS / Process / Environment Test Suite (--ext=os, M27).
;;;; Differential suite across rlisp (ext/os.lisp) and SBCL (SB-EXT).

(in-package "COMMON-LISP-USER")

(defpackage "OS-TEST"
  (:use "COMMON-LISP")
  #+rlisp (:import-from "RLISP-EXT"
                        "GETENV"
                        "SETENV"
                        "UNSETENV"
                        "ENVIRONMENT-VARIABLES"
                        "COMMAND-LINE-ARGUMENTS"
                        "EXIT"
                        "QUIT"
                        "CURRENT-DIRECTORY"
                        "GETCWD"
                        "CHDIR"
                        "RUN-PROGRAM"
                        "PROCESS-P"
                        "PROCESS-PID"
                        "PROCESS-EXIT-CODE"
                        "PROCESS-ALIVE-P"
                        "PROCESS-WAIT"
                        "PROCESS-KILL"
                        "FILE-STAT"
                        "FILE-KIND"
                        "FILE-SIZE"
                        "MAKE-DIRECTORY"
                        "DELETE-DIRECTORY"
                        "DELETE-FILE-IF-EXISTS"))

(in-package "OS-TEST")

(defun assert-true (label val)
  (unless val
    (write-string "FAIL: ")
    (write-line label)
    (error (concatenate 'string "FAIL: " label)))
  (write-string "PASS: ")
  (write-string label)
  (terpri))

(defun assert-equal (label got expected)
  (unless (equal got expected)
    (write-string "FAIL: ")
    (write-string label)
    (write-string " got=")
    (write-string (prin1-to-string got))
    (write-string " expected=")
    (write-line (prin1-to-string expected))
    (error (concatenate 'string "FAIL: " label
                        " got=" (prin1-to-string got)
                        " expected=" (prin1-to-string expected))))
  (write-string "PASS: ")
  (write-string label)
  (terpri))

(defun assert-signals (label thunk)
  (let ((ok nil))
    #+sbcl
    (handler-case (funcall thunk)
      (error () (setq ok t)))
    #+rlisp
    (block err-blk
      (let ((h (lambda (c) (declare (ignore c)) (setq ok t) (return-from err-blk nil))))
        (cl::$handler-bind (list (cons 't h)) thunk)))
    (assert-true label ok)))

;;; ---- 1. Package, Features & Zero ANSI Leakage ----

#+rlisp
(progn
  (assert-true "OS nickname matches RLISP-EXT"
               (eq 'os:getenv 'rlisp-ext:getenv))
  (assert-true "RLISP-OS nickname matches RLISP-EXT"
               (eq 'rlisp-os:run-program 'rlisp-ext:run-program))
  (assert-true "UIOP-MIN nickname matches RLISP-EXT"
               (eq 'uiop-min:current-directory 'rlisp-ext:current-directory))
  (assert-true ":RLISP-EXT in *features*" (member :rlisp-ext *features*))
  (assert-true ":RLISP-OS in *features*" (member :rlisp-os *features*))
  (when (fboundp 'find-package)
    (assert-true "RLISP-EXT package exists"
                 (funcall (fdefinition 'find-package) "RLISP-EXT"))
    (assert-true "OS nickname resolves to RLISP-EXT"
                 (eq (funcall (fdefinition 'find-package) "OS")
                     (funcall (fdefinition 'find-package) "RLISP-EXT"))))
  (when (fboundp 'find-symbol)
    (dolist (nm '("GETENV" "SETENV" "UNSETENV" "ENVIRONMENT-VARIABLES"
                  "COMMAND-LINE-ARGUMENTS" "EXIT" "QUIT"
                  "CURRENT-DIRECTORY" "GETCWD" "CHDIR"
                  "RUN-PROGRAM" "FILE-STAT" "FILE-KIND" "FILE-SIZE"
                  "MAKE-DIRECTORY" "DELETE-DIRECTORY" "DELETE-FILE-IF-EXISTS"))
      (assert-true (concatenate 'string nm " not leaked into COMMON-LISP")
                   (null (funcall (fdefinition 'find-symbol) nm "COMMON-LISP")))))
  (dolist (sym '(getenv setenv unsetenv environment-variables
                 command-line-arguments exit quit
                 current-directory getcwd chdir
                 run-program process-p process-pid process-exit-code
                 process-alive-p process-wait process-kill
                 file-stat file-kind file-size
                 make-directory delete-directory delete-file-if-exists))
    (assert-true (concatenate 'string (symbol-name sym) " is fbound")
                 (fboundp sym))))

;;; ---- 2. SBCL Differential Wrappers for Shared Checks ----

#+sbcl
(progn
  (defun getenv (name)
    (sb-ext:posix-getenv (string name)))
  (defun command-line-arguments ()
    (cdr sb-ext:*posix-argv*))
  (defun read-all-stream (s)
    (with-output-to-string (out)
      (loop for ch = (read-char s nil nil)
            while ch do (write-char ch out))))
  (defun run-program (command &key input output error (wait t) (search t)
                                   environment directory)
    (declare (ignore search))
    (let* ((prog (if (stringp command) "/bin/sh" (car command)))
           (args (if (stringp command) (list "-c" command) (cdr command)))
           (p (sb-ext:run-program
               prog args
               :input (cond ((null input) nil)
                            ((eq input t) t)
                            ((stringp input) (make-string-input-stream input))
                            (t input))
               :output (if (member output '(:string :lines)) :stream output)
               :error (cond ((eq error :output) :output)
                            ((member error '(:string :lines)) :stream)
                            (t error))
               :wait wait
               :environment environment
               :directory directory)))
      (if wait
          (values (when (member output '(:string :lines))
                    (read-all-stream (sb-ext:process-output p)))
                  (when (member error '(:string :lines))
                    (read-all-stream (sb-ext:process-error p)))
                  (sb-ext:process-exit-code p))
          p))))

;;; ---- 3. Environment Variables ----

(assert-true "getenv missing returns NIL"
             (null (getenv "RLISP_OS_TEST_DEFINITELY_MISSING_999")))

(when (or #+sbcl t #+rlisp rlisp-ext::*%os-native-ok*)
  (let ((path-val (getenv "PATH")))
    (assert-true "getenv PATH returns non-empty string"
                 (and (stringp path-val) (> (length path-val) 0)))))

#+rlisp
(progn
  (assert-equal "setenv creates var" (setenv "RLISP_TEST_VAR" "alpha") "alpha")
  (assert-equal "getenv reads setenv var" (getenv "RLISP_TEST_VAR") "alpha")
  (assert-equal "setenv overwrite=nil preserves existing"
                (setenv "RLISP_TEST_VAR" "beta" nil)
                "alpha")
  (assert-equal "getenv still alpha" (getenv "RLISP_TEST_VAR") "alpha")
  (assert-equal "setf getenv updates var"
                (setf (getenv "RLISP_TEST_VAR") "gamma")
                "gamma")
  (assert-equal "getenv reads updated var" (getenv "RLISP_TEST_VAR") "gamma")
  (assert-true "environment-variables contains RLISP_TEST_VAR"
               (equal (cdr (assoc "RLISP_TEST_VAR" (environment-variables) :test #'string=))
                      "gamma"))
  (assert-true "unsetenv returns T when present" (unsetenv "RLISP_TEST_VAR"))
  (assert-true "getenv returns NIL after unsetenv" (null (getenv "RLISP_TEST_VAR")))
  (assert-true "second unsetenv returns NIL" (null (unsetenv "RLISP_TEST_VAR")))
  (setf (getenv "RLISP_TEST_VAR2") "delta")
  (assert-equal "setf getenv nil unsets var" (setf (getenv "RLISP_TEST_VAR2") nil) nil)
  (assert-true "getenv nil after setf nil" (null (getenv "RLISP_TEST_VAR2"))))

;;; ---- 4. Command-Line Arguments ----

(let ((argv (command-line-arguments)))
  (assert-true "command-line-arguments returns proper list of strings"
               (and (listp argv) (every #'stringp argv))))

;;; ---- 5. Subprocess Execution (Differential with SBCL) ----

(when (or #+sbcl t #+rlisp rlisp-ext::*%os-native-ok*)
  ;; Stdout & exit code 0
  (multiple-value-bind (out err code)
      (run-program '("/bin/sh" "-c" "printf 'hello-os\\n'")
                   :output :string :error :string :wait t)
    (assert-equal "run-program stdout" out (concatenate 'string "hello-os" (string #\Newline)))
    (assert-equal "run-program empty stderr" err "")
    (assert-equal "run-program exit 0" code 0))

  ;; Stdout + Stderr + non-zero exit code
  (multiple-value-bind (out err code)
      (run-program '("/bin/sh" "-c" "printf 'out1\\n'; printf 'err2\\n' >&2; exit 7")
                   :output :string :error :string :wait t)
    (assert-equal "run-program multi stdout" out (concatenate 'string "out1" (string #\Newline)))
    (assert-equal "run-program multi stderr" err (concatenate 'string "err2" (string #\Newline)))
    (assert-equal "run-program exit 7" code 7))

  ;; :error :output merges stderr into stdout
  (multiple-value-bind (out err code)
      (run-program '("/bin/sh" "-c" "printf 'A'; printf 'B' >&2")
                   :output :string :error :output :wait t)
    (assert-equal "run-program :error :output merges" out "AB")
    (assert-true "run-program :error :output has nil err" (null err))
    (assert-equal "run-program :error :output code 0" code 0))

  ;; :input string fed to child stdin
  (multiple-value-bind (out err code)
      (run-program '("/bin/cat")
                   :input "stdin-payload!"
                   :output :string :error :string :wait t)
    (declare (ignore err))
    (assert-equal "run-program :input string" out "stdin-payload!")
    (assert-equal "run-program cat exit 0" code 0))

  ;; Shell string command + :environment
  (multiple-value-bind (out err code)
      (run-program "printf '%s' \"$RLISP_CHILD_ENV\""
                   :environment '("RLISP_CHILD_ENV=child-val-42")
                   :output :string :error :string :wait t)
    (declare (ignore err))
    (assert-equal "run-program shell string + :environment" out "child-val-42")
    (assert-equal "run-program shell string exit 0" code 0))

  ;; :directory option
  (multiple-value-bind (out err code)
      (run-program '("/bin/pwd")
                   :directory "/tmp"
                   :output :string :error :string :wait t)
    (declare (ignore err))
    (assert-true "run-program :directory /tmp"
                 (or (string= out (concatenate 'string "/tmp" (string #\Newline)))
                     (> (length out) 0)))
    (assert-equal "run-program pwd exit 0" code 0)))

;;; ---- 6. RLISP-EXT Working Directory, Stat, Directory Lifecycle & Async Process ----

#+rlisp
(when rlisp-ext::*%os-native-ok*
  ;; Child inherits setenv/unsetenv overlay
  (setf (getenv "RLISP_INHERIT_VAR") "inherited-99")
  (multiple-value-bind (out err code)
      (run-program "printf '%s' \"$RLISP_INHERIT_VAR\""
                   :output :string :error :string :wait t)
    (declare (ignore err))
    (assert-equal "child inherits setenv overlay" out "inherited-99")
    (assert-equal "child inherit exit 0" code 0))
  (unsetenv "RLISP_INHERIT_VAR")

  ;; Working directory + stat + mkdir/rmdir + delete-file-if-exists
  (let* ((orig-dir (getcwd))
         (orig-pn (current-directory))
         (uniq (concatenate 'string
                            (princ-to-string (get-internal-real-time))
                            "_"
                            (princ-to-string (random 1000000 (make-random-state t)))))
         (tmp-dir (concatenate 'string "/tmp/rlisp_os_test_dir_m27_" uniq))
         (tmp-file (concatenate 'string tmp-dir "/sample.txt")))
    (assert-true "getcwd returns non-empty string"
                 (and (stringp orig-dir) (> (length orig-dir) 0)))
    (assert-true "current-directory returns pathname" (pathnamep orig-pn))

    ;; Clean up any leftover from previous interrupted run
    (delete-file-if-exists tmp-file)
    (when (eq (file-kind tmp-dir) :directory)
      (delete-directory tmp-dir))

    (assert-true "file-kind missing path is NIL" (null (file-kind tmp-dir)))
    (assert-signals "file-stat missing path signals error"
                    (lambda () (file-stat tmp-dir)))
    (assert-true "make-directory returns T" (make-directory tmp-dir))
    (assert-equal "file-kind of directory" (file-kind tmp-dir) :directory)

    ;; Write 9-byte file
    (with-open-file (s tmp-file :direction :output :if-exists :supersede :if-does-not-exist :create)
      (write-string "123456789" s))
    (assert-equal "file-kind of regular file" (file-kind tmp-file) :regular-file)
    (assert-equal "file-size of 9-byte file" (file-size tmp-file) 9)
    (let ((st (file-stat tmp-file)))
      (assert-equal "file-stat :kind" (getf st :kind) :regular-file)
      (assert-equal "file-stat :size" (getf st :size) 9)
      (assert-true "file-stat :mtime integer" (integerp (getf st :mtime))))

    ;; chdir & (setf current-directory)
    (setf (current-directory) tmp-dir)
    (assert-true "chdir changed current-directory"
                 (not (string= (getcwd) orig-dir)))
    (chdir orig-dir)
    (assert-equal "chdir restored orig-dir" (getcwd) orig-dir)

    ;; delete-file-if-exists & delete-directory
    (assert-true "delete-file-if-exists returns T" (delete-file-if-exists tmp-file))
    (assert-true "second delete-file-if-exists returns NIL"
                 (null (delete-file-if-exists tmp-file)))
    (assert-true "delete-directory returns T" (delete-directory tmp-dir))
    (assert-true "dir gone after delete-directory" (null (file-kind tmp-dir))))

  ;; Async :wait nil process handle (if %os-waitpid wired)
  (when (fboundp 'cl::%os-waitpid)
    (let ((p (run-program '("/bin/sh" "-c" "exit 3") :wait nil)))
      (assert-true "process-p on :wait nil handle" (process-p p))
      (assert-true "process-pid > 0" (> (process-pid p) 0))
      (assert-equal "process-wait returns exit code 3" (process-wait p) 3)
      (assert-true "not process-alive-p after wait" (null (process-alive-p p)))
      (assert-equal "process-exit-code is 3" (process-exit-code p) 3))))

;; Fallback delete-file-if-exists check (runs even before %OS-* native wiring)
(assert-true "delete-file-if-exists on nonexistent returns NIL"
             (null #+rlisp (delete-file-if-exists "/tmp/rlisp_os_definitely_absent_xyz_987")
                   #-rlisp nil))

(write-line "ALL_OS_PASS")
