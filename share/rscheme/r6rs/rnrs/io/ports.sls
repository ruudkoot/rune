#!r6rs
(library (rnrs io ports (6))
  (export
    ;; Conditions (§8.1)
    &i/o make-i/o-error i/o-error?
    &i/o-read make-i/o-read-error i/o-read-error?
    &i/o-write make-i/o-write-error i/o-write-error?
    &i/o-invalid-position make-i/o-invalid-position-error i/o-invalid-position-error?
    i/o-invalid-position-error-position
    &i/o-filename make-i/o-filename-error i/o-filename-error?
    i/o-filename-error-filename
    &i/o-file-protection make-i/o-file-protection-error i/o-file-protection-error?
    &i/o-file-is-read-only make-i/o-file-is-read-only-error i/o-file-is-read-only-error?
    &i/o-file-already-exists make-i/o-file-already-exists-error i/o-file-already-exists-error?
    &i/o-file-does-not-exist make-i/o-file-does-not-exist-error i/o-file-does-not-exist-error?
    &i/o-port make-i/o-port-error i/o-port-error?
    i/o-port-error-port
    &i/o-decoding make-i/o-decoding-error i/o-decoding-error?
    &i/o-encoding make-i/o-encoding-error i/o-encoding-error?
    i/o-encoding-error-char

    ;; File options & buffer modes
    file-options buffer-mode buffer-mode?

    ;; Codecs & transcoders
    latin-1-codec utf-8-codec utf-16-codec
    eol-style native-eol-style
    error-handling-mode
    make-transcoder transcoder-codec transcoder-eol-style transcoder-error-handling-mode
    native-transcoder
    bytevector->string string->bytevector

    ;; EOF
    eof-object eof-object?

    ;; Port predicates & operations
    port? port-transcoder textual-port? binary-port? transcoded-port
    port-has-port-position? port-position
    port-has-set-port-position!? set-port-position!
    close-port call-with-port
    input-port? port-eof?
    open-file-input-port open-bytevector-input-port open-string-input-port
    standard-input-port current-input-port
    make-custom-binary-input-port make-custom-textual-input-port
    get-u8 lookahead-u8 get-bytevector-n get-bytevector-n! get-bytevector-some get-bytevector-all
    get-char lookahead-char get-string-n get-string-n! get-string-all get-line get-datum
    output-port? flush-output-port output-port-buffer-mode
    open-file-output-port open-bytevector-output-port open-string-output-port
    standard-output-port standard-error-port current-output-port current-error-port
    make-custom-binary-output-port make-custom-textual-output-port
    put-u8 put-bytevector put-char put-string put-datum
    open-file-input/output-port
    make-custom-binary-input/output-port make-custom-textual-input/output-port)

  (import
    (for (only (rnrs base (6))
               quote lambda if cond else let let* null? car cdr eq? not and or list map ... _)
         expand)
    (for (rnrs syntax-case (6)) expand)
    (rnrs base (6))
    (rnrs control (6))
    (rnrs conditions (6))
    (rnrs exceptions (6))
    (rnrs bytevectors (6))
    (rnrs records procedural (6))
    (rnrs unicode (6))
    (rename (only (rscheme core)
                  string-set! eof-object? file-exists? delete-file
                  open-binary-input-file open-binary-output-file
                  close-input-port close-output-port
                  current-input-port current-output-port current-error-port
                  read-char write-char flush-output-port
                  read-u8 write-u8)
            (string-set! core:string-set!)
            (eof-object? core:eof-object?)
            (file-exists? core:file-exists?)
            (delete-file core:delete-file)
            (open-binary-input-file core:open-binary-input-file)
            (open-binary-output-file core:open-binary-output-file)
            (close-input-port core:close-input-port)
            (close-output-port core:close-output-port)
            (current-input-port core:current-input-port)
            (current-output-port core:current-output-port)
            (current-error-port core:current-error-port)
            (read-char core:read-char)
            (write-char core:write-char)
            (flush-output-port core:flush-output-port)
            (read-u8 core:read-u8)
            (write-u8 core:write-u8)))

  ;; ------------------------------------------------------------------------
  ;; Local list helpers (no dependency on unimplemented M22 (rnrs lists))
  ;; ------------------------------------------------------------------------
  (define (%memq x lst)
    (let lp ((p lst))
      (cond
        ((null? p) #f)
        ((eq? x (car p)) p)
        (else (lp (cdr p))))))

  (define (%assq x alist)
    (let lp ((p alist))
      (cond
        ((null? p) #f)
        ((eq? x (car (car p))) (car p))
        (else (lp (cdr p))))))

  ;; ------------------------------------------------------------------------
  ;; §8.1 I/O Condition Types
  ;; ------------------------------------------------------------------------
  (define-condition-type &i/o &error
    make-i/o-error i/o-error?)

  (define-condition-type &i/o-read &i/o
    make-i/o-read-error i/o-read-error?)

  (define-condition-type &i/o-write &i/o
    make-i/o-write-error i/o-write-error?)

  (define-condition-type &i/o-invalid-position &i/o
    make-i/o-invalid-position-error i/o-invalid-position-error?
    (position i/o-invalid-position-error-position))

  (define-condition-type &i/o-filename &i/o
    make-i/o-filename-error i/o-filename-error?
    (filename i/o-filename-error-filename))

  (define-condition-type &i/o-file-protection &i/o-filename
    make-i/o-file-protection-error i/o-file-protection-error?)

  (define-condition-type &i/o-file-is-read-only &i/o-file-protection
    make-i/o-file-is-read-only-error i/o-file-is-read-only-error?)

  (define-condition-type &i/o-file-already-exists &i/o-filename
    make-i/o-file-already-exists-error i/o-file-already-exists-error?)

  (define-condition-type &i/o-file-does-not-exist &i/o-filename
    make-i/o-file-does-not-exist-error i/o-file-does-not-exist-error?)

  (define-condition-type &i/o-port &i/o
    make-i/o-port-error i/o-port-error?
    (port i/o-port-error-port))

  (define-condition-type &i/o-decoding &i/o-port
    make-i/o-decoding-error i/o-decoding-error?)

  (define-condition-type &i/o-encoding &i/o-port
    make-i/o-encoding-error i/o-encoding-error?
    (char i/o-encoding-error-char))

  ;; ------------------------------------------------------------------------
  ;; Condition raising helpers
  ;; ------------------------------------------------------------------------
  (define (%raise-assert who msg . irritants)
    (raise
      (condition
        (make-assertion-violation)
        (make-who-condition who)
        (make-message-condition msg)
        (make-irritants-condition irritants))))

  (define (%raise-io-read who msg port . irritants)
    (raise
      (if port
          (condition
            (make-i/o-read-error)
            (make-i/o-port-error port)
            (make-who-condition who)
            (make-message-condition msg)
            (make-irritants-condition irritants))
          (condition
            (make-i/o-read-error)
            (make-who-condition who)
            (make-message-condition msg)
            (make-irritants-condition irritants)))))

  (define (%raise-io-write who msg port . irritants)
    (raise
      (if port
          (condition
            (make-i/o-write-error)
            (make-i/o-port-error port)
            (make-who-condition who)
            (make-message-condition msg)
            (make-irritants-condition irritants))
          (condition
            (make-i/o-write-error)
            (make-who-condition who)
            (make-message-condition msg)
            (make-irritants-condition irritants)))))

  (define (%raise-io-invalid-pos who msg port pos)
    (raise
      (if port
          (condition
            (make-i/o-invalid-position-error pos)
            (make-i/o-port-error port)
            (make-who-condition who)
            (make-message-condition msg)
            (make-irritants-condition (list pos)))
          (condition
            (make-i/o-invalid-position-error pos)
            (make-who-condition who)
            (make-message-condition msg)
            (make-irritants-condition (list pos))))))

  (define (%raise-io-decoding who msg port)
    (raise
      (condition
        (make-i/o-decoding-error port)
        (make-who-condition who)
        (make-message-condition msg))))

  (define (%raise-io-encoding who msg port ch)
    (raise
      (condition
        (make-i/o-encoding-error port ch)
        (make-who-condition who)
        (make-message-condition msg)
        (make-irritants-condition (list ch)))))

  (define (%raise-lexical who msg port . irritants)
    (raise
      (condition
        (make-lexical-violation)
        (make-i/o-read-error)
        (make-i/o-port-error port)
        (make-who-condition who)
        (make-message-condition msg)
        (make-irritants-condition irritants))))

  ;; ------------------------------------------------------------------------
  ;; EOF object
  ;; ------------------------------------------------------------------------
  (define %eof-rtd (make-record-type-descriptor 'eof-object #f #f #t #t '#()))
  (define %eof-rcd (make-record-constructor-descriptor %eof-rtd #f #f))
  (define %eof-val ((record-constructor %eof-rcd)))

  (define (eof-object) %eof-val)

  (define (eof-object? x)
    (or (eq? x %eof-val)
        (core:eof-object? x)))

  ;; ------------------------------------------------------------------------
  ;; File options, Buffer modes, EOL styles, Error handling modes, Codecs
  ;; ------------------------------------------------------------------------
  (define %file-opts-rtd
    (make-record-type-descriptor 'file-options #f #f #t #t '#((immutable options))))
  (define %file-opts-rcd (make-record-constructor-descriptor %file-opts-rtd #f #f))
  (define %make-file-options (record-constructor %file-opts-rcd))
  (define %file-options? (record-predicate %file-opts-rtd))
  (define %file-options-list (record-accessor %file-opts-rtd 0))

  (define (make-file-options-obj opts)
    (%make-file-options opts))

  ;; Fix file-options quote of list properly:
  (define-syntax file-options
    (lambda (stx)
      (syntax-case stx ()
        ((_ opt ...)
         (let ((syms (syntax->datum #'(opt ...))))
           (let lp ((p syms))
             (if (null? p)
                 #'(make-file-options-obj '(opt ...))
                 (if (let ((s (car p)))
                       (or (eq? s 'no-create)
                           (eq? s 'no-fail)
                           (eq? s 'no-truncate)))
                     (lp (cdr p))
                     (syntax-violation 'file-options "invalid file option" stx)))))))))

  (define-syntax buffer-mode
    (lambda (stx)
      (syntax-case stx ()
        ((_ m)
         (let ((sym (syntax->datum #'m)))
           (if (or (eq? sym 'none)
                   (eq? sym 'line)
                   (eq? sym 'block))
               #''m
               (syntax-violation 'buffer-mode "invalid buffer mode" stx #'m)))))))

  (define (buffer-mode? x)
    (and (%memq x '(none line block)) #t))

  (define-syntax eol-style
    (lambda (stx)
      (syntax-case stx ()
        ((_ s)
         (let ((sym (syntax->datum #'s)))
           (if (or (eq? sym 'none)
                   (eq? sym 'lf)
                   (eq? sym 'cr)
                   (eq? sym 'crlf)
                   (eq? sym 'nel)
                   (eq? sym 'crnel)
                   (eq? sym 'ls))
               #''s
               (syntax-violation 'eol-style "invalid eol style" stx #'s)))))))

  (define (native-eol-style) 'lf)

  (define-syntax error-handling-mode
    (lambda (stx)
      (syntax-case stx ()
        ((_ m)
         (let ((sym (syntax->datum #'m)))
           (if (or (eq? sym 'ignore)
                   (eq? sym 'raise)
                   (eq? sym 'replace))
               #''m
               (syntax-violation 'error-handling-mode "invalid error-handling mode" stx #'m)))))))

  ;; Codecs
  (define %codec-rtd
    (make-record-type-descriptor 'codec #f #f #t #t '#((immutable name))))
  (define %codec-rcd (make-record-constructor-descriptor %codec-rtd #f #f))
  (define %make-codec (record-constructor %codec-rcd))
  (define %codec? (record-predicate %codec-rtd))
  (define %codec-name (record-accessor %codec-rtd 0))

  (define %latin-1-codec (%make-codec 'latin-1))
  (define %utf-8-codec (%make-codec 'utf-8))
  (define %utf-16-codec (%make-codec 'utf-16))

  (define (latin-1-codec) %latin-1-codec)
  (define (utf-8-codec) %utf-8-codec)
  (define (utf-16-codec) %utf-16-codec)

  ;; Transcoders
  (define %transcoder-rtd
    (make-record-type-descriptor
      'transcoder #f #f #t #t
      '#((immutable codec) (immutable eol) (immutable mode))))
  (define %transcoder-rcd (make-record-constructor-descriptor %transcoder-rtd #f #f))
  (define %make-transcoder-raw (record-constructor %transcoder-rcd))
  (define %transcoder? (record-predicate %transcoder-rtd))
  (define %transcoder-codec (record-accessor %transcoder-rtd 0))
  (define %transcoder-eol (record-accessor %transcoder-rtd 1))
  (define %transcoder-mode (record-accessor %transcoder-rtd 2))

  (define make-transcoder
    (case-lambda
      ((codec)
       (make-transcoder codec (native-eol-style) 'replace))
      ((codec eol)
       (make-transcoder codec eol 'replace))
      ((codec eol mode)
       (unless (%codec? codec)
         (%raise-assert 'make-transcoder "expected codec" codec))
       (unless (%memq eol '(none lf cr crlf nel crnel ls))
         (%raise-assert 'make-transcoder "invalid eol style" eol))
       (unless (%memq mode '(ignore raise replace))
         (%raise-assert 'make-transcoder "invalid error-handling mode" mode))
       (%make-transcoder-raw codec eol mode))))

  (define (transcoder-codec t)
    (unless (%transcoder? t)
      (%raise-assert 'transcoder-codec "expected transcoder" t))
    (%transcoder-codec t))

  (define (transcoder-eol-style t)
    (unless (%transcoder? t)
      (%raise-assert 'transcoder-eol-style "expected transcoder" t))
    (%transcoder-eol t))

  (define (transcoder-error-handling-mode t)
    (unless (%transcoder? t)
      (%raise-assert 'transcoder-error-handling-mode "expected transcoder" t))
    (%transcoder-mode t))

  (define %native-transcoder (%make-transcoder-raw %utf-8-codec 'lf 'replace))
  (define (native-transcoder) %native-transcoder)

  ;; ------------------------------------------------------------------------
  ;; Growable char / byte buffers
  ;; ------------------------------------------------------------------------
  (define (%list-chars->string chars)
    (let* ((len (length chars))
           (s (make-string len)))
      (let lp ((p chars) (i 0))
        (if (null? p)
            s
            (begin
              (core:string-set! s i (car p))
              (lp (cdr p) (+ i 1)))))))

  (define (%rev-list-chars->string rchars)
    (let* ((len (length rchars))
           (s (make-string len)))
      (let lp ((p rchars) (i (- len 1)))
        (if (null? p)
            s
            (begin
              (core:string-set! s i (car p))
              (lp (cdr p) (- i 1)))))))

  (define (%rev-list-bytes->bytevector rbytes)
    (let* ((len (length rbytes))
           (bv (make-bytevector len 0)))
      (let lp ((p rbytes) (i (- len 1)))
        (if (null? p)
            bv
            (begin
              (bytevector-u8-set! bv i (car p))
              (lp (cdr p) (- i 1)))))))

  ;; ------------------------------------------------------------------------
  ;; bytevector->string & string->bytevector
  ;; ------------------------------------------------------------------------
  (define (%normalize-eol-rev-chars rchars)
    ;; rchars is reversed raw chars; produce reversed normalized chars.
    ;; First reverse into forward list, then normalize CRLF / CRNEL / CR / NEL / LS -> #\linefeed.
    (let lp ((p (reverse rchars)) (acc '()))
      (if (null? p)
          acc
          (let* ((c (car p))
                 (cp (char->integer c))
                 (rest (cdr p)))
            (cond
              ((= cp 13)
               (if (and (pair? rest)
                        (let ((n (char->integer (car rest))))
                          (or (= n 10) (= n 133))))
                   (lp (cdr rest) (cons #\linefeed acc))
                   (lp rest (cons #\linefeed acc))))
              ((or (= cp 133) (= cp 8232))
               (lp rest (cons #\linefeed acc)))
              (else
               (lp rest (cons c acc))))))))

  (define (%decode-latin1-bv bv)
    (let* ((len (bytevector-length bv))
           (s (make-string len)))
      (do ((i 0 (+ i 1)))
          ((= i len) s)
        (core:string-set! s i (integer->char (bytevector-u8-ref bv i))))))

  (define (%decode-utf8-bv bv mode who port)
    (let ((len (bytevector-length bv)))
      (define (on-err rchars next-i)
        (case mode
          ((ignore) (lp next-i rchars))
          ((replace) (lp next-i (cons (integer->char #xFFFD) rchars)))
          ((raise) (%raise-io-decoding who "invalid UTF-8 byte sequence" port))))
      (define (lp i rchars)
        (if (>= i len)
            rchars
            (let ((b0 (bytevector-u8-ref bv i)))
              (cond
                ((< b0 #x80)
                 (lp (+ i 1) (cons (integer->char b0) rchars)))
                ((and (>= b0 #xC2) (<= b0 #xDF))
                 (if (< (+ i 1) len)
                     (let ((b1 (bytevector-u8-ref bv (+ i 1))))
                       (if (and (>= b1 #x80) (<= b1 #xBF))
                           (let ((cp (+ (* (- b0 #xC0) 64) (- b1 #x80))))
                             (lp (+ i 2) (cons (integer->char cp) rchars)))
                           (on-err rchars (+ i 1))))
                     (on-err rchars (+ i 1))))
                ((and (>= b0 #xE0) (<= b0 #xEF))
                 (if (< (+ i 1) len)
                     (let ((b1 (bytevector-u8-ref bv (+ i 1))))
                       (if (and (>= b1 #x80) (<= b1 #xBF)
                                (not (and (= b0 #xE0) (< b1 #xA0)))
                                (not (and (= b0 #xED) (>= b1 #xA0))))
                           (if (< (+ i 2) len)
                               (let ((b2 (bytevector-u8-ref bv (+ i 2))))
                                 (if (and (>= b2 #x80) (<= b2 #xBF))
                                     (let ((cp (+ (* (- b0 #xE0) 4096)
                                                  (* (- b1 #x80) 64)
                                                  (- b2 #x80))))
                                       (lp (+ i 3) (cons (integer->char cp) rchars)))
                                     (on-err rchars (+ i 2))))
                               (on-err rchars (+ i 2)))
                           (on-err rchars (+ i 1))))
                     (on-err rchars (+ i 1))))
                ((and (>= b0 #xF0) (<= b0 #xF4))
                 (if (< (+ i 1) len)
                     (let ((b1 (bytevector-u8-ref bv (+ i 1))))
                       (if (and (>= b1 #x80) (<= b1 #xBF)
                                (not (and (= b0 #xF0) (< b1 #x90)))
                                (not (and (= b0 #xF4) (> b1 #x8F))))
                           (if (< (+ i 2) len)
                               (let ((b2 (bytevector-u8-ref bv (+ i 2))))
                                 (if (and (>= b2 #x80) (<= b2 #xBF))
                                     (if (< (+ i 3) len)
                                         (let ((b3 (bytevector-u8-ref bv (+ i 3))))
                                           (if (and (>= b3 #x80) (<= b3 #xBF))
                                               (let ((cp (+ (* (- b0 #xF0) 262144)
                                                            (* (- b1 #x80) 4096)
                                                            (* (- b2 #x80) 64)
                                                            (- b3 #x80))))
                                                 (lp (+ i 4) (cons (integer->char cp) rchars)))
                                               (on-err rchars (+ i 3))))
                                         (on-err rchars (+ i 3)))
                                     (on-err rchars (+ i 2))))
                               (on-err rchars (+ i 2)))
                           (on-err rchars (+ i 1))))
                     (on-err rchars (+ i 1))))
                (else
                 (on-err rchars (+ i 1)))))))
      (lp 0 '())))

  (define (%decode-utf16-bv bv mode who port)
    (let ((len (bytevector-length bv)))
      (let* ((has-be (and (>= len 2)
                          (= (bytevector-u8-ref bv 0) #xFE)
                          (= (bytevector-u8-ref bv 1) #xFF)))
             (has-le (and (not has-be)
                          (>= len 2)
                          (= (bytevector-u8-ref bv 0) #xFF)
                          (= (bytevector-u8-ref bv 1) #xFE)))
             (be? (not has-le))
             (start (if (or has-be has-le) 2 0)))
        (define (read-u16 i)
          (let ((b0 (bytevector-u8-ref bv i))
                (b1 (bytevector-u8-ref bv (+ i 1))))
            (if be? (+ (* b0 256) b1) (+ b0 (* b1 256)))))
        (define (on-err rchars next-i)
          (case mode
            ((ignore) (lp next-i rchars))
            ((replace) (lp next-i (cons (integer->char #xFFFD) rchars)))
            ((raise) (%raise-io-decoding who "invalid UTF-16 byte sequence" port))))
        (define (lp i rchars)
          (cond
            ((>= i len) rchars)
            ((>= (+ i 1) len)
             ;; odd trailing byte
             (on-err rchars (+ i 1)))
            (else
             (let ((u (read-u16 i)))
               (cond
                 ((and (>= u #xD800) (<= u #xDBFF))
                  (if (< (+ i 3) len)
                      (let ((u2 (read-u16 (+ i 2))))
                        (if (and (>= u2 #xDC00) (<= u2 #xDFFF))
                            (let ((cp (+ #x10000
                                         (* (- u #xD800) 1024)
                                         (- u2 #xDC00))))
                              (lp (+ i 4) (cons (integer->char cp) rchars)))
                            (on-err rchars (+ i 2))))
                      (on-err rchars (+ i 2))))
                 ((and (>= u #xDC00) (<= u #xDFFF))
                  (on-err rchars (+ i 2)))
                 (else
                  (lp (+ i 2) (cons (integer->char u) rchars))))))))
        (lp start '()))))

  (define (bytevector->string bv transcoder)
    (unless (bytevector? bv)
      (%raise-assert 'bytevector->string "expected bytevector" bv))
    (unless (%transcoder? transcoder)
      (%raise-assert 'bytevector->string "expected transcoder" transcoder))
    (let ((cname (%codec-name (%transcoder-codec transcoder)))
          (eol (%transcoder-eol transcoder))
          (mode (%transcoder-mode transcoder)))
      (cond
        ((and (eq? cname 'latin-1) (eq? eol 'none))
         (%decode-latin1-bv bv))
        ((eq? cname 'latin-1)
         (let* ((len (bytevector-length bv))
                (raw (let lp ((i (- len 1)) (acc '()))
                       (if (< i 0) acc (lp (- i 1) (cons (integer->char (bytevector-u8-ref bv i)) acc))))))
           (%rev-list-chars->string (%normalize-eol-rev-chars (reverse raw)))))
        ((eq? cname 'utf-8)
         (let ((rchars (%decode-utf8-bv bv mode 'bytevector->string #f)))
           (%rev-list-chars->string
             (if (eq? eol 'none) rchars (%normalize-eol-rev-chars rchars)))))
        ((eq? cname 'utf-16)
         (let ((rchars (%decode-utf16-bv bv mode 'bytevector->string #f)))
           (%rev-list-chars->string
             (if (eq? eol 'none) rchars (%normalize-eol-rev-chars rchars)))))
        (else (%raise-assert 'bytevector->string "unknown codec" cname)))))

  (define (%encode-char-units! ch eol cname mode who port push-byte!)
    ;; Expand EOL for #\newline when eol is not 'none/'lf, then encode with codec.
    ;; If latin-1 fails on any expanded unit, report original ch per R6RS.
    (define (emit-cp cp orig-ch)
      (case cname
        ((latin-1)
         (if (<= cp 255)
             (push-byte! cp)
             (case mode
               ((ignore) (if #f #f))
               ((replace) (push-byte! 63)) ; #\?
               ((raise) (%raise-io-encoding who "character cannot be encoded in Latin-1" port orig-ch)))))
        ((utf-8)
         (cond
           ((< cp #x80)
            (push-byte! cp))
           ((< cp #x800)
            (push-byte! (+ #xC0 (div cp 64)))
            (push-byte! (+ #x80 (mod cp 64))))
           ((< cp #x10000)
            (push-byte! (+ #xE0 (div cp 4096)))
            (push-byte! (+ #x80 (mod (div cp 64) 64)))
            (push-byte! (+ #x80 (mod cp 64))))
           (else
            (push-byte! (+ #xF0 (div cp 262144)))
            (push-byte! (+ #x80 (mod (div cp 4096) 64)))
            (push-byte! (+ #x80 (mod (div cp 64) 64)))
            (push-byte! (+ #x80 (mod cp 64))))))
        ((utf-16)
         (if (< cp #x10000)
             (begin
               (push-byte! (div cp 256))
               (push-byte! (mod cp 256)))
             (let* ((u (- cp #x10000))
                    (hi (+ #xD800 (div u 1024)))
                    (lo (+ #xDC00 (mod u 1024))))
               (push-byte! (div hi 256))
               (push-byte! (mod hi 256))
               (push-byte! (div lo 256))
               (push-byte! (mod lo 256)))))))
    (if (and (char=? ch #\newline)
             (not (or (eq? eol 'none) (eq? eol 'lf))))
        (case eol
          ((cr) (emit-cp 13 ch))
          ((crlf) (emit-cp 13 ch) (emit-cp 10 ch))
          ((nel) (emit-cp 133 ch))
          ((crnel) (emit-cp 13 ch) (emit-cp 133 ch))
          ((ls) (emit-cp 8232 ch)))
        (emit-cp (char->integer ch) ch)))

  (define (string->bytevector str transcoder)
    (unless (string? str)
      (%raise-assert 'string->bytevector "expected string" str))
    (unless (%transcoder? transcoder)
      (%raise-assert 'string->bytevector "expected transcoder" transcoder))
    (let ((len (string-length str)))
      (if (= len 0)
          (make-bytevector 0)
          (let ((cname (%codec-name (%transcoder-codec transcoder)))
                (eol (%transcoder-eol transcoder))
                (mode (%transcoder-mode transcoder))
                (rbytes '()))
            (define (push-byte! b)
              (set! rbytes (cons b rbytes)))
            (when (eq? cname 'utf-16)
              (push-byte! #xFE)
              (push-byte! #xFF))
            (do ((i 0 (+ i 1)))
                ((= i len) (%rev-list-bytes->bytevector rbytes))
              (%encode-char-units! (string-ref str i) eol cname mode
                                   'string->bytevector #f push-byte!))))))

  ;; ------------------------------------------------------------------------
  ;; Opaque Port Record Type & Representation
  ;; ------------------------------------------------------------------------
  ;; Fields:
  ;;  0: id (string)
  ;;  1: binary? (boolean)
  ;;  2: input? (boolean)
  ;;  3: output? (boolean)
  ;;  4: transcoder (#f or transcoder)
  ;;  5: bufmode (symbol: none/line/block)
  ;;  6: closed? (mutable boolean)
  ;;  7: peek (mutable: #f, exact byte int, or char)
  ;;  8: read! (proc: (buf start count) -> int or eof; or #f)
  ;;  9: write! (proc: (buf start count) -> int; or #f)
  ;; 10: get-pos (proc: () -> pos; or #f)
  ;; 11: set-pos! (proc: (pos) -> void; or #f)
  ;; 12: flush (proc: () -> void; or #f)
  ;; 13: close (proc: () -> void; or #f)
  ;; 14: fold-case? (mutable boolean, for get-datum #!fold-case directive)
  ;; 15: fast-read1 (proc: () -> int/char/eof; optional fast single-unit reader)
  ;; 16: fast-write1 (proc: (int/char) -> void; optional fast single-unit writer)
  (define %port-rtd
    (make-record-type-descriptor
      'port #f #f #t #t
      '#((immutable id)
         (immutable binary?)
         (immutable input?)
         (immutable output?)
         (immutable transcoder)
         (immutable bufmode)
         (mutable closed?)
         (mutable peek)
         (immutable read!)
         (immutable write!)
         (immutable get-pos)
         (immutable set-pos!)
         (immutable flush)
         (immutable close)
         (mutable fold-case?)
         (immutable fast-read1)
         (immutable fast-write1))))

  (define %port-rcd (make-record-constructor-descriptor %port-rtd #f #f))
  (define %make-port-raw (record-constructor %port-rcd))
  (define %port? (record-predicate %port-rtd))
  (define %port-id (record-accessor %port-rtd 0))
  (define %port-binary? (record-accessor %port-rtd 1))
  (define %port-input? (record-accessor %port-rtd 2))
  (define %port-output? (record-accessor %port-rtd 3))
  (define %port-transcoder (record-accessor %port-rtd 4))
  (define %port-bufmode (record-accessor %port-rtd 5))
  (define %port-closed? (record-accessor %port-rtd 6))
  (define %port-set-closed! (record-mutator %port-rtd 6))
  (define %port-peek (record-accessor %port-rtd 7))
  (define %port-set-peek! (record-mutator %port-rtd 7))
  (define %port-read! (record-accessor %port-rtd 8))
  (define %port-write! (record-accessor %port-rtd 9))
  (define %port-get-pos (record-accessor %port-rtd 10))
  (define %port-set-pos! (record-accessor %port-rtd 11))
  (define %port-flush (record-accessor %port-rtd 12))
  (define %port-close (record-accessor %port-rtd 13))
  (define %port-fold-case? (record-accessor %port-rtd 14))
  (define %port-set-fold-case! (record-mutator %port-rtd 14))
  (define %port-fast-read1 (record-accessor %port-rtd 15))
  (define %port-fast-write1 (record-accessor %port-rtd 16))

  (define (%make-port id binary? input? output? transcoder bufmode
                      read! write! get-pos set-pos! flush close
                      fast-read1 fast-write1)
    (%make-port-raw id binary? input? output? transcoder bufmode
                    #f #f read! write! get-pos set-pos! flush close
                    #f fast-read1 fast-write1))

  ;; Predicates & inspection
  (define (port? x) (%port? x))

  (define (binary-port? x) (and (%port? x) (%port-binary? x)))
  (define (textual-port? x) (and (%port? x) (not (%port-binary? x))))
  (define (input-port? x) (and (%port? x) (%port-input? x)))
  (define (output-port? x) (and (%port? x) (%port-output? x)))

  (define (port-transcoder p)
    (unless (%port? p)
      (%raise-assert 'port-transcoder "expected port" p))
    (%port-transcoder p))

  (define (%check-port who p)
    (unless (%port? p)
      (%raise-assert who "expected port" p)))

  (define (%check-open-input who p)
    (unless (and (%port? p) (%port-input? p))
      (%raise-assert who "expected input port" p))
    (when (%port-closed? p)
      (%raise-assert who "port is closed" p)))

  (define (%check-open-binary-input who p)
    (%check-open-input who p)
    (unless (%port-binary? p)
      (%raise-assert who "expected binary input port" p)))

  (define (%check-open-textual-input who p)
    (%check-open-input who p)
    (when (%port-binary? p)
      (%raise-assert who "expected textual input port" p)))

  (define (%check-open-output who p)
    (unless (and (%port? p) (%port-output? p))
      (%raise-assert who "expected output port" p))
    (when (%port-closed? p)
      (%raise-assert who "port is closed" p)))

  (define (%check-open-binary-output who p)
    (%check-open-output who p)
    (unless (%port-binary? p)
      (%raise-assert who "expected binary output port" p)))

  (define (%check-open-textual-output who p)
    (%check-open-output who p)
    (when (%port-binary? p)
      (%raise-assert who "expected textual output port" p)))

  (define (port-has-port-position? p)
    (%check-port 'port-has-port-position? p)
    (and (%port-get-pos p) #t))

  (define (port-position p)
    (%check-port 'port-position p)
    (when (%port-closed? p)
      (%raise-assert 'port-position "port is closed" p))
    (let ((gp (%port-get-pos p)))
      (unless gp
        (%raise-assert 'port-position "port does not support port-position" p))
      (let ((pos (gp)))
        (if (and (%port-peek p) (integer? pos) (exact? pos) (> pos 0))
            (- pos 1)
            pos))))

  (define (port-has-set-port-position!? p)
    (%check-port 'port-has-set-port-position!? p)
    (and (%port-set-pos! p) #t))

  (define (set-port-position! p pos)
    (%check-port 'set-port-position! p)
    (when (%port-closed? p)
      (%raise-assert 'set-port-position! "port is closed" p))
    (let ((sp (%port-set-pos! p)))
      (unless sp
        (%raise-assert 'set-port-position! "port does not support set-port-position!" p))
      (%port-set-peek! p #f)
      (sp pos)))

  (define (close-port p)
    (%check-port 'close-port p)
    (unless (%port-closed? p)
      (%port-set-closed! p #t)
      (%port-set-peek! p #f)
      (let ((cl (%port-close p)))
        (when cl (cl)))))

  (define (call-with-port p proc)
    (%check-port 'call-with-port p)
    (unless (procedure? proc)
      (%raise-assert 'call-with-port "expected procedure" proc))
    (call-with-values
      (lambda () (proc p))
      (lambda vals
        (close-port p)
        (apply values vals))))

  (define (flush-output-port p)
    (%check-open-output 'flush-output-port p)
    (let ((fl (%port-flush p)))
      (when fl (fl))))

  (define (output-port-buffer-mode p)
    (unless (and (%port? p) (%port-output? p))
      (%raise-assert 'output-port-buffer-mode "expected output port" p))
    (%port-bufmode p))

  ;; ------------------------------------------------------------------------
  ;; Binary & Textual Low-level Read / Write Drivers
  ;; ------------------------------------------------------------------------
  (define (%read-u8-raw p)
    (let ((pk (%port-peek p)))
      (if pk
          (begin (%port-set-peek! p #f) pk)
          (let ((fr (%port-fast-read1 p)))
            (if fr
                (fr)
                (let* ((buf (make-bytevector 1 0))
                       (n ((%port-read! p) buf 0 1)))
                  (if (or (eof-object? n) (= n 0))
                      %eof-val
                      (bytevector-u8-ref buf 0))))))))

  (define (get-u8 p)
    (%check-open-binary-input 'get-u8 p)
    (%read-u8-raw p))

  (define (lookahead-u8 p)
    (%check-open-binary-input 'lookahead-u8 p)
    (let ((pk (%port-peek p)))
      (if pk
          pk
          (let ((b (%read-u8-raw p)))
            (unless (eof-object? b)
              (%port-set-peek! p b))
            b))))

  (define (port-eof? p)
    (%check-open-input 'port-eof? p)
    (if (%port-binary? p)
        (eof-object? (lookahead-u8 p))
        (eof-object? (lookahead-char p))))

  (define (get-bytevector-n! p bv start count)
    (%check-open-binary-input 'get-bytevector-n! p)
    (unless (bytevector? bv)
      (%raise-assert 'get-bytevector-n! "expected bytevector" bv))
    (unless (and (integer? start) (exact? start) (>= start 0)
                 (integer? count) (exact? count) (>= count 0)
                 (<= (+ start count) (bytevector-length bv)))
      (%raise-assert 'get-bytevector-n! "invalid range" bv start count))
    (if (= count 0)
        0
        (let ((total 0))
          (let ((pk (%port-peek p)))
            (when pk
              (%port-set-peek! p #f)
              (bytevector-u8-set! bv start pk)
              (set! total 1)))
          (let ((rd (%port-read! p)))
            (if rd
                (let lp ((got total))
                  (if (= got count)
                      got
                      (let ((n (rd bv (+ start got) (- count got))))
                        (cond
                          ((or (eof-object? n) (= n 0))
                           (if (= got 0) %eof-val got))
                          (else
                           (lp (+ got n)))))))
                (let lp ((got total))
                  (if (= got count)
                      got
                      (let ((b (%read-u8-raw p)))
                        (if (eof-object? b)
                            (if (= got 0) %eof-val got)
                            (begin
                              (bytevector-u8-set! bv (+ start got) b)
                              (lp (+ got 1))))))))))))

  (define (get-bytevector-n p count)
    (%check-open-binary-input 'get-bytevector-n p)
    (unless (and (integer? count) (exact? count) (>= count 0))
      (%raise-assert 'get-bytevector-n "expected exact non-negative integer" count))
    (if (= count 0)
        (make-bytevector 0)
        (let* ((buf (make-bytevector count 0))
               (n (get-bytevector-n! p buf 0 count)))
          (cond
            ((eof-object? n) %eof-val)
            ((= n count) buf)
            (else
             (let ((out (make-bytevector n 0)))
               (bytevector-copy! buf 0 out 0 n)
               out))))))

  (define (get-bytevector-some p)
    (%check-open-binary-input 'get-bytevector-some p)
    (let ((pk (%port-peek p)))
      (if pk
          (begin
            (%port-set-peek! p #f)
            (let ((bv (make-bytevector 1 0)))
              (bytevector-u8-set! bv 0 pk)
              bv))
          (let ((rd (%port-read! p)))
            (if rd
                (let* ((buf (make-bytevector 4096 0))
                       (n (rd buf 0 4096)))
                  (cond
                    ((or (eof-object? n) (= n 0)) %eof-val)
                    ((= n 4096) buf)
                    (else
                     (let ((out (make-bytevector n 0)))
                       (bytevector-copy! buf 0 out 0 n)
                       out))))
                (let ((b (%read-u8-raw p)))
                  (if (eof-object? b)
                      %eof-val
                      (let ((bv (make-bytevector 1 0)))
                        (bytevector-u8-set! bv 0 b)
                        bv))))))))

  (define (get-bytevector-all p)
    (%check-open-binary-input 'get-bytevector-all p)
    (let lp ((chunks '()) (total 0))
      (let ((chunk (get-bytevector-some p)))
        (if (eof-object? chunk)
            (if (= total 0)
                %eof-val
                (let ((out (make-bytevector total 0)))
                  (let copy-lp ((p (reverse chunks)) (pos 0))
                    (if (null? p)
                        out
                        (let* ((c (car p))
                               (clen (bytevector-length c)))
                          (bytevector-copy! c 0 out pos clen)
                          (copy-lp (cdr p) (+ pos clen)))))))
            (lp (cons chunk chunks) (+ total (bytevector-length chunk)))))))

  (define (%write-bv-slice! who p bv start count)
    (when (> count 0)
      (let ((wr (%port-write! p))
            (fw (%port-fast-write1 p)))
        (cond
          (wr
           (let lp ((off start) (rem count))
             (when (> rem 0)
               (let ((n (wr bv off rem)))
                 (unless (and (integer? n) (exact? n) (>= n 0) (<= n rem))
                   (%raise-io-write who "custom write! returned invalid byte count" p n))
                 (when (= n 0)
                   (%raise-io-write who "custom write! made no progress" p))
                 (lp (+ off n) (- rem n))))))
          (fw
           (do ((i 0 (+ i 1)))
               ((= i count))
             (fw (bytevector-u8-ref bv (+ start i)))))
          (else
           (%raise-io-write who "output port cannot write bytes" p))))))

  (define (put-u8 p octet)
    (%check-open-binary-output 'put-u8 p)
    (unless (and (integer? octet) (exact? octet) (>= octet 0) (<= octet 255))
      (%raise-assert 'put-u8 "expected octet (0..255)" octet))
    (let ((fw (%port-fast-write1 p)))
      (if fw
          (fw octet)
          (let ((bv (make-bytevector 1 octet)))
            (%write-bv-slice! 'put-u8 p bv 0 1)))))

  (define put-bytevector
    (case-lambda
      ((p bv)
       (%check-open-binary-output 'put-bytevector p)
       (unless (bytevector? bv)
         (%raise-assert 'put-bytevector "expected bytevector" bv))
       (%write-bv-slice! 'put-bytevector p bv 0 (bytevector-length bv)))
      ((p bv start)
       (%check-open-binary-output 'put-bytevector p)
       (unless (bytevector? bv)
         (%raise-assert 'put-bytevector "expected bytevector" bv))
       (let ((len (bytevector-length bv)))
         (unless (and (integer? start) (exact? start) (>= start 0) (<= start len))
           (%raise-assert 'put-bytevector "invalid start index" bv start))
         (%write-bv-slice! 'put-bytevector p bv start (- len start))))
      ((p bv start count)
       (%check-open-binary-output 'put-bytevector p)
       (unless (bytevector? bv)
         (%raise-assert 'put-bytevector "expected bytevector" bv))
       (let ((len (bytevector-length bv)))
         (unless (and (integer? start) (exact? start) (>= start 0)
                      (integer? count) (exact? count) (>= count 0)
                      (<= (+ start count) len))
           (%raise-assert 'put-bytevector "invalid range" bv start count))
         (%write-bv-slice! 'put-bytevector p bv start count)))))

  ;; Textual I/O
  (define (%read-char-raw p)
    (let ((pk (%port-peek p)))
      (if pk
          (begin (%port-set-peek! p #f) pk)
          (let ((fr (%port-fast-read1 p)))
            (if fr
                (fr)
                (let* ((buf (make-string 1))
                       (n ((%port-read! p) buf 0 1)))
                  (if (or (eof-object? n) (= n 0))
                      %eof-val
                      (string-ref buf 0))))))))

  (define (get-char p)
    (%check-open-textual-input 'get-char p)
    (%read-char-raw p))

  (define (lookahead-char p)
    (%check-open-textual-input 'lookahead-char p)
    (let ((pk (%port-peek p)))
      (if pk
          pk
          (let ((c (%read-char-raw p)))
            (unless (eof-object? c)
              (%port-set-peek! p c))
            c))))

  (define (get-string-n! p str start count)
    (%check-open-textual-input 'get-string-n! p)
    (unless (string? str)
      (%raise-assert 'get-string-n! "expected string" str))
    (unless (and (integer? start) (exact? start) (>= start 0)
                 (integer? count) (exact? count) (>= count 0)
                 (<= (+ start count) (string-length str)))
      (%raise-assert 'get-string-n! "invalid range" str start count))
    (if (= count 0)
        0
        (let ((total 0))
          (let ((pk (%port-peek p)))
            (when pk
              (%port-set-peek! p #f)
              (core:string-set! str start pk)
              (set! total 1)))
          (let ((rd (%port-read! p)))
            (if rd
                (let lp ((got total))
                  (if (= got count)
                      got
                      (let ((n (rd str (+ start got) (- count got))))
                        (cond
                          ((or (eof-object? n) (= n 0))
                           (if (= got 0) %eof-val got))
                          (else
                           (lp (+ got n)))))))
                (let lp ((got total))
                  (if (= got count)
                      got
                      (let ((c (%read-char-raw p)))
                        (if (eof-object? c)
                            (if (= got 0) %eof-val got)
                            (begin
                              (core:string-set! str (+ start got) c)
                              (lp (+ got 1))))))))))))

  (define (get-string-n p count)
    (%check-open-textual-input 'get-string-n p)
    (unless (and (integer? count) (exact? count) (>= count 0))
      (%raise-assert 'get-string-n "expected exact non-negative integer" count))
    (if (= count 0)
        ""
        (let* ((buf (make-string count))
               (n (get-string-n! p buf 0 count)))
          (cond
            ((eof-object? n) %eof-val)
            ((= n count) buf)
            (else (substring buf 0 n))))))

  (define (get-string-all p)
    (%check-open-textual-input 'get-string-all p)
    (let ((init-pk (%port-peek p)))
      (let ((head-chunk (if init-pk
                            (begin (%port-set-peek! p #f) (list (string init-pk)))
                            '()))
            (head-len (if init-pk 1 0))
            (rd (%port-read! p)))
        (if rd
            (let lp ((chunks head-chunk) (total head-len))
              (let* ((buf (make-string 4096))
                     (n (rd buf 0 4096)))
                (if (or (eof-object? n) (= n 0))
                    (if (= total 0)
                        %eof-val
                        (let ((out (make-string total)))
                          (let copy-lp ((q (reverse chunks)) (pos 0))
                            (if (null? q)
                                out
                                (let* ((s (car q))
                                       (slen (string-length s)))
                                  (do ((i 0 (+ i 1)))
                                      ((= i slen))
                                    (core:string-set! out (+ pos i) (string-ref s i)))
                                  (copy-lp (cdr q) (+ pos slen)))))))
                    (lp (cons (if (= n 4096) buf (substring buf 0 n)) chunks) (+ total n)))))
            (let lp ((rchars (if init-pk (list init-pk) '())))
              (let ((c (%read-char-raw p)))
                (if (eof-object? c)
                    (if (null? rchars)
                        %eof-val
                        (%rev-list-chars->string rchars))
                    (lp (cons c rchars)))))))))

  (define (get-line p)
    (%check-open-textual-input 'get-line p)
    (let ((first (%read-char-raw p)))
      (if (eof-object? first)
          %eof-val
          (if (char=? first #\newline)
              ""
              (let lp ((rchars (list first)))
                (let ((c (%read-char-raw p)))
                  (cond
                    ((eof-object? c) (%rev-list-chars->string rchars))
                    ((char=? c #\newline) (%rev-list-chars->string rchars))
                    (else (lp (cons c rchars))))))))))

  (define (%write-str-slice! who p str start count)
    (when (> count 0)
      (let ((wr (%port-write! p))
            (fw (%port-fast-write1 p)))
        (cond
          (wr
           (let lp ((off start) (rem count))
             (when (> rem 0)
               (let ((n (wr str off rem)))
                 (unless (and (integer? n) (exact? n) (>= n 0) (<= n rem))
                   (%raise-io-write who "custom write! returned invalid char count" p n))
                 (when (= n 0)
                   (%raise-io-write who "custom write! made no progress" p))
                 (lp (+ off n) (- rem n))))))
          (fw
           (do ((i 0 (+ i 1)))
               ((= i count))
             (fw (string-ref str (+ start i)))))
          (else
           (%raise-io-write who "output port cannot write characters" p))))))

  (define (put-char p ch)
    (%check-open-textual-output 'put-char p)
    (unless (char? ch)
      (%raise-assert 'put-char "expected character" ch))
    (let ((fw (%port-fast-write1 p)))
      (if fw
          (fw ch)
          (%write-str-slice! 'put-char p (string ch) 0 1))))

  (define put-string
    (case-lambda
      ((p str)
       (%check-open-textual-output 'put-string p)
       (unless (string? str)
         (%raise-assert 'put-string "expected string" str))
       (%write-str-slice! 'put-string p str 0 (string-length str)))
      ((p str start)
       (%check-open-textual-output 'put-string p)
       (unless (string? str)
         (%raise-assert 'put-string "expected string" str))
       (let ((len (string-length str)))
         (unless (and (integer? start) (exact? start) (>= start 0) (<= start len))
           (%raise-assert 'put-string "invalid start index" str start))
         (%write-str-slice! 'put-string p str start (- len start))))
      ((p str start count)
       (%check-open-textual-output 'put-string p)
       (unless (string? str)
         (%raise-assert 'put-string "expected string" str))
       (let ((len (string-length str)))
         (unless (and (integer? start) (exact? start) (>= start 0)
                      (integer? count) (exact? count) (>= count 0)
                      (<= (+ start count) len))
           (%raise-assert 'put-string "invalid range" str start count))
         (%write-str-slice! 'put-string p str start count)))))

  ;; ------------------------------------------------------------------------
  ;; transcoded-port (wraps any open binary port)
  ;; ------------------------------------------------------------------------
  (define (%make-transcoded-port-internal bp transcoder)
    (let* ((in? (%port-input? bp))
           (out? (%port-output? bp))
           (cname (%codec-name (%transcoder-codec transcoder)))
           (eol (%transcoder-eol transcoder))
           (mode (%transcoder-mode transcoder))
           (bufmode (%port-bufmode bp))
           ;; Snapshot underlying ops before marking bp closed
           (raw-rd1 (%port-fast-read1 bp))
           (raw-rd (%port-read! bp))
           (raw-wr1 (%port-fast-write1 bp))
           (raw-wr (%port-write! bp))
           (raw-fl (%port-flush bp))
           (raw-cl (%port-close bp))
           (raw-pk (%port-peek bp))
           ;; Decoder state
           (raw-byte-buf raw-pk)
           (utf16-bom-checked? #f)
           (utf16-be? #t)
           (utf16-u16-buf #f)
           (utf16-at-eof? #f)
           (eol-pending-char #f)
           ;; Encoder state
           (utf16-bom-written? #f)
           (tp #f))
      (define (next-raw-byte)
        (if raw-byte-buf
            (let ((b raw-byte-buf))
              (set! raw-byte-buf #f)
              b)
            (if raw-rd1
                (raw-rd1)
                (let* ((buf (make-bytevector 1 0))
                       (n (raw-rd buf 0 1)))
                  (if (or (eof-object? n) (= n 0))
                      %eof-val
                      (bytevector-u8-ref buf 0))))))

      (define (pushback-raw-byte b)
        (unless (eof-object? b)
          (set! raw-byte-buf b)))

      (define (write-raw-byte b)
        (if raw-wr1
            (raw-wr1 b)
            (let ((buf (make-bytevector 1 b)))
              (let lp ((rem 1))
                (when (> rem 0)
                  (let ((n (raw-wr buf 0 1)))
                    (unless (and (integer? n) (exact? n) (> n 0))
                      (%raise-io-write 'put-char "underlying binary port write failed" tp))
                    (lp (- rem n))))))))

      (define (read-raw-char-latin1)
        (let ((b (next-raw-byte)))
          (if (eof-object? b) %eof-val (integer->char b))))

      (define (decode-err-result retry-fn)
        (case mode
          ((ignore) (retry-fn))
          ((replace) (integer->char #xFFFD))
          ((raise) (%raise-io-decoding 'get-char "decoding error on transcoded port" tp))))

      (define (read-raw-char-utf8)
        (let ((b0 (next-raw-byte)))
          (cond
            ((eof-object? b0) %eof-val)
            ((< b0 #x80) (integer->char b0))
            ((and (>= b0 #xC2) (<= b0 #xDF))
             (let ((b1 (next-raw-byte)))
               (if (and (integer? b1) (>= b1 #x80) (<= b1 #xBF))
                   (integer->char (+ (* (- b0 #xC0) 64) (- b1 #x80)))
                   (begin
                     (pushback-raw-byte b1)
                     (decode-err-result read-raw-char-utf8)))))
            ((and (>= b0 #xE0) (<= b0 #xEF))
             (let ((b1 (next-raw-byte)))
               (if (and (integer? b1) (>= b1 #x80) (<= b1 #xBF)
                        (not (and (= b0 #xE0) (< b1 #xA0)))
                        (not (and (= b0 #xED) (>= b1 #xA0))))
                   (let ((b2 (next-raw-byte)))
                     (if (and (integer? b2) (>= b2 #x80) (<= b2 #xBF))
                         (integer->char (+ (* (- b0 #xE0) 4096)
                                           (* (- b1 #x80) 64)
                                           (- b2 #x80)))
                         (begin
                           (pushback-raw-byte b2)
                           (decode-err-result read-raw-char-utf8))))
                   (begin
                     (pushback-raw-byte b1)
                     (decode-err-result read-raw-char-utf8)))))
            ((and (>= b0 #xF0) (<= b0 #xF4))
             (let ((b1 (next-raw-byte)))
               (if (and (integer? b1) (>= b1 #x80) (<= b1 #xBF)
                        (not (and (= b0 #xF0) (< b1 #x90)))
                        (not (and (= b0 #xF4) (> b1 #x8F))))
                   (let ((b2 (next-raw-byte)))
                     (if (and (integer? b2) (>= b2 #x80) (<= b2 #xBF))
                         (let ((b3 (next-raw-byte)))
                           (if (and (integer? b3) (>= b3 #x80) (<= b3 #xBF))
                               (integer->char (+ (* (- b0 #xF0) 262144)
                                                 (* (- b1 #x80) 4096)
                                                 (* (- b2 #x80) 64)
                                                 (- b3 #x80)))
                               (begin
                                 (pushback-raw-byte b3)
                                 (decode-err-result read-raw-char-utf8))))
                         (begin
                           (pushback-raw-byte b2)
                           (decode-err-result read-raw-char-utf8))))
                   (begin
                     (pushback-raw-byte b1)
                     (decode-err-result read-raw-char-utf8)))))
            (else
             (decode-err-result read-raw-char-utf8)))))

      (define (next-u16-or-tag)
        ;; returns: 'eof | 'odd | exact integer u16
        (cond
          (utf16-u16-buf
           (let ((u utf16-u16-buf))
             (set! utf16-u16-buf #f)
             u))
          (utf16-at-eof? 'eof)
          ((not utf16-bom-checked?)
           (set! utf16-bom-checked? #t)
           (let ((b0 (next-raw-byte)))
             (if (eof-object? b0)
                 (begin (set! utf16-at-eof? #t) 'eof)
                 (let ((b1 (next-raw-byte)))
                   (if (eof-object? b1)
                       (begin (set! utf16-at-eof? #t) 'odd)
                       (cond
                         ((and (= b0 #xFE) (= b1 #xFF))
                          (set! utf16-be? #t)
                          (next-u16-or-tag))
                         ((and (= b0 #xFF) (= b1 #xFE))
                          (set! utf16-be? #f)
                          (next-u16-or-tag))
                         (else
                          (set! utf16-be? #t)
                          (+ (* b0 256) b1))))))))
          (else
           (let ((b0 (next-raw-byte)))
             (if (eof-object? b0)
                 (begin (set! utf16-at-eof? #t) 'eof)
                 (let ((b1 (next-raw-byte)))
                   (if (eof-object? b1)
                       (begin (set! utf16-at-eof? #t) 'odd)
                       (if utf16-be?
                           (+ (* b0 256) b1)
                           (+ b0 (* b1 256))))))))))

      (define (read-raw-char-utf16)
        (let ((u (next-u16-or-tag)))
          (cond
            ((eq? u 'eof) %eof-val)
            ((eq? u 'odd)
             (decode-err-result read-raw-char-utf16))
            ((and (>= u #xD800) (<= u #xDBFF))
             (let ((u2 (next-u16-or-tag)))
               (cond
                 ((and (integer? u2) (>= u2 #xDC00) (<= u2 #xDFFF))
                  (integer->char (+ #x10000
                                    (* (- u #xD800) 1024)
                                    (- u2 #xDC00))))
                 (else
                  (when (integer? u2)
                    (set! utf16-u16-buf u2))
                  (decode-err-result read-raw-char-utf16)))))
            ((and (>= u #xDC00) (<= u #xDFFF))
             (decode-err-result read-raw-char-utf16))
            (else
             (integer->char u)))))

      (define read-raw-char
        (case cname
          ((latin-1) read-raw-char-latin1)
          ((utf-8) read-raw-char-utf8)
          ((utf-16) read-raw-char-utf16)))

      (define (read-char-transcoded)
        (let ((c (if eol-pending-char
                     (let ((p eol-pending-char))
                       (set! eol-pending-char #f)
                       p)
                     (read-raw-char))))
          (cond
            ((eof-object? c) %eof-val)
            ((eq? eol 'none) c)
            (else
             (let ((cp (char->integer c)))
               (cond
                 ((= cp 13)
                  (let ((c2 (read-raw-char)))
                    (unless (or (eof-object? c2)
                                (let ((cp2 (char->integer c2)))
                                  (or (= cp2 10) (= cp2 133))))
                      (set! eol-pending-char c2))
                    #\newline))
                 ((or (= cp 133) (= cp 8232))
                  #\newline)
                 (else c)))))))

      (define (write-char-transcoded ch)
        (when (and (eq? cname 'utf-16) (not utf16-bom-written?))
          (set! utf16-bom-written? #t)
          (write-raw-byte #xFE)
          (write-raw-byte #xFF))
        (%encode-char-units! ch eol cname mode 'put-char tp write-raw-byte))

      ;; Close binary port without invoking its underlying close-proc
      (%port-set-closed! bp #t)
      (%port-set-peek! bp #f)
      (set! tp
        (%make-port
          (%port-id bp)
          #f
          in?
          out?
          transcoder
          bufmode
          #f
          #f
          #f
          #f
          raw-fl
          raw-cl
          (if in? read-char-transcoded #f)
          (if out? write-char-transcoded #f)))
      tp))

  (define (transcoded-port bp transcoder)
    (unless (binary-port? bp)
      (%raise-assert 'transcoded-port "expected binary port" bp))
    (when (%port-closed? bp)
      (%raise-assert 'transcoded-port "binary port is already closed" bp))
    (unless (%transcoder? transcoder)
      (%raise-assert 'transcoded-port "expected transcoder" transcoder))
    (%make-transcoded-port-internal bp transcoder))

  ;; ------------------------------------------------------------------------
  ;; In-memory Ports: Bytevector & String
  ;; ------------------------------------------------------------------------
  (define (open-bytevector-input-port . args)
    (cond
      ((null? args)
       (%raise-assert 'open-bytevector-input-port "wrong argument count"))
      ((null? (cdr args))
       (let ((bv (car args)))
         (unless (bytevector? bv)
           (%raise-assert 'open-bytevector-input-port "expected bytevector" bv))
         (let* ((len (bytevector-length bv))
                (pos 0))
           (%make-port
             "bytevector-input" #t #t #f #f 'block
             (lambda (dst start count)
               (let ((avail (- len pos)))
                 (if (<= avail 0)
                     0
                     (let ((n (if (< avail count) avail count)))
                       (bytevector-copy! bv pos dst start n)
                       (set! pos (+ pos n))
                       n))))
             #f
             (lambda () pos)
             (lambda (newpos)
               (unless (and (integer? newpos) (exact? newpos) (>= newpos 0) (<= newpos len))
                 (%raise-io-invalid-pos 'set-port-position! "bytevector input position out of range" #f newpos))
               (set! pos newpos))
             #f
             #f
             (lambda ()
               (if (>= pos len)
                   %eof-val
                   (let ((b (bytevector-u8-ref bv pos)))
                     (set! pos (+ pos 1))
                     b)))
             #f))))
      ((null? (cddr args))
       (let ((bv (car args))
             (tc (cadr args)))
         (unless (bytevector? bv)
           (%raise-assert 'open-bytevector-input-port "expected bytevector" bv))
         (let ((bp (open-bytevector-input-port bv)))
           (if tc
               (transcoded-port bp tc)
               bp))))
      (else
       (%raise-assert 'open-bytevector-input-port "too many arguments" args))))

  (define (open-bytevector-output-port . args)
    (let ((tc (cond
                ((null? args) #f)
                ((null? (cdr args))
                 (let ((t (car args)))
                   (when t
                     (unless (%transcoder? t)
                       (%raise-assert 'open-bytevector-output-port "expected transcoder or #f" t)))
                   t))
                (else
                 (%raise-assert 'open-bytevector-output-port "too many arguments" args)))))
      (let* ((cap 64)
             (buf (make-bytevector cap 0))
             (pos 0)
             (limit 0))
        (define (ensure-cap! needed)
          (when (> needed cap)
            (let lp ((nc (* cap 2)))
              (if (< nc needed)
                  (lp (* nc 2))
                  (let ((nb (make-bytevector nc 0)))
                    (bytevector-copy! buf 0 nb 0 limit)
                    (set! buf nb)
                    (set! cap nc))))))
        (define (write-b b)
          (ensure-cap! (+ pos 1))
          (bytevector-u8-set! buf pos b)
          (set! pos (+ pos 1))
          (when (> pos limit) (set! limit pos)))
        (define (write-slice src start count)
          (when (> count 0)
            (ensure-cap! (+ pos count))
            (bytevector-copy! src start buf pos count)
            (set! pos (+ pos count))
            (when (> pos limit) (set! limit pos)))
          count)
        (define (extract!)
          (let ((out (make-bytevector limit 0)))
            (bytevector-copy! buf 0 out 0 limit)
            (set! pos 0)
            (set! limit 0)
            out))
        (let ((bp (%make-port
                    "bytevector-output" #t #f #t #f 'block
                    #f
                    write-slice
                    (lambda () pos)
                    (lambda (newpos)
                      (unless (and (integer? newpos) (exact? newpos) (>= newpos 0))
                        (%raise-io-invalid-pos 'set-port-position! "bytevector output position must be non-negative" #f newpos))
                      (when (> newpos limit)
                        (ensure-cap! newpos)
                        (do ((i limit (+ i 1)))
                            ((= i newpos))
                          (bytevector-u8-set! buf i 0))
                        (set! limit newpos))
                      (set! pos newpos))
                    (lambda () (if #f #f))
                    #f
                    #f
                    write-b)))
          (if tc
              (values (transcoded-port bp tc) extract!)
              (values bp extract!))))))

  (define (open-string-input-port str)
    (unless (string? str)
      (%raise-assert 'open-string-input-port "expected string" str))
    (let* ((len (string-length str))
           (pos 0))
      (%make-port
        "string-input" #f #t #f #f 'none
        (lambda (dst start count)
          (let ((avail (- len pos)))
            (if (<= avail 0)
                0
                (let ((n (if (< avail count) avail count)))
                  (do ((i 0 (+ i 1)))
                      ((= i n))
                    (core:string-set! dst (+ start i) (string-ref str (+ pos i))))
                  (set! pos (+ pos n))
                  n))))
        #f
        (lambda () pos)
        (lambda (newpos)
          (unless (and (integer? newpos) (exact? newpos) (>= newpos 0) (<= newpos len))
            (%raise-io-invalid-pos 'set-port-position! "string input position out of range" #f newpos))
          (set! pos newpos))
        #f
        #f
        (lambda ()
          (if (>= pos len)
              %eof-val
              (let ((c (string-ref str pos)))
                (set! pos (+ pos 1))
                c)))
        #f)))

  (define (open-string-output-port)
    (let* ((cap 64)
           (buf (make-string cap #\nul))
           (pos 0)
           (limit 0))
      (define (ensure-cap! needed)
        (when (> needed cap)
          (let lp ((nc (* cap 2)))
            (if (< nc needed)
                (lp (* nc 2))
                (let ((nb (make-string nc #\nul)))
                  (do ((i 0 (+ i 1)))
                      ((= i limit))
                    (core:string-set! nb i (string-ref buf i)))
                  (set! buf nb)
                  (set! cap nc))))))
      (define (write-c ch)
        (ensure-cap! (+ pos 1))
        (core:string-set! buf pos ch)
        (set! pos (+ pos 1))
        (when (> pos limit) (set! limit pos)))
      (define (write-slice src start count)
        (when (> count 0)
          (ensure-cap! (+ pos count))
          (do ((i 0 (+ i 1)))
              ((= i count))
            (core:string-set! buf (+ pos i) (string-ref src (+ start i))))
          (set! pos (+ pos count))
          (when (> pos limit) (set! limit pos)))
        count)
      (define (extract!)
        (let ((out (substring buf 0 limit)))
          (set! pos 0)
          (set! limit 0)
          out))
      (values
        (%make-port
          "string-output" #f #f #t #f 'none
          #f
          write-slice
          (lambda () pos)
          (lambda (newpos)
            (unless (and (integer? newpos) (exact? newpos) (>= newpos 0))
              (%raise-io-invalid-pos 'set-port-position! "string output position must be non-negative" #f newpos))
            (when (> newpos limit)
              (ensure-cap! newpos)
              (do ((i limit (+ i 1)))
                  ((= i newpos))
                (core:string-set! buf i #\space))
              (set! limit newpos))
            (set! pos newpos))
          (lambda () (if #f #f))
          #f
          #f
          write-c)
        extract!)))

  ;; ------------------------------------------------------------------------
  ;; Custom Ports (Binary & Textual: input, output, input/output)
  ;; ------------------------------------------------------------------------
  (define (%check-custom-args who id proc1 proc2 get-pos set-pos! close io?)
    (unless (string? id)
      (%raise-assert who "expected string id" id))
    (when proc1
      (unless (procedure? proc1)
        (%raise-assert who "expected procedure" proc1)))
    (when io?
      (unless (procedure? proc2)
        (%raise-assert who "expected procedure" proc2)))
    (when get-pos
      (unless (procedure? get-pos)
        (%raise-assert who "expected #f or procedure for get-position" get-pos)))
    (when set-pos!
      (unless (procedure? set-pos!)
        (%raise-assert who "expected #f or procedure for set-position!" set-pos!)))
    (when close
      (unless (procedure? close)
        (%raise-assert who "expected #f or procedure for close" close))))

  (define (make-custom-binary-input-port id read! get-position set-position! close)
    (%check-custom-args 'make-custom-binary-input-port id read! #f get-position set-position! close #f)
    (unless (procedure? read!)
      (%raise-assert 'make-custom-binary-input-port "expected read! procedure" read!))
    (%make-port id #t #t #f #f 'block
                read! #f get-position set-position! #f close #f #f))

  (define (make-custom-binary-output-port id write! get-position set-position! close)
    (%check-custom-args 'make-custom-binary-output-port id write! #f get-position set-position! close #f)
    (unless (procedure? write!)
      (%raise-assert 'make-custom-binary-output-port "expected write! procedure" write!))
    (%make-port id #t #f #t #f 'block
                #f write! get-position set-position! (lambda () (if #f #f)) close #f #f))

  (define (make-custom-binary-input/output-port id read! write! get-position set-position! close)
    (%check-custom-args 'make-custom-binary-input/output-port id read! write! get-position set-position! close #t)
    (unless (procedure? read!)
      (%raise-assert 'make-custom-binary-input/output-port "expected read! procedure" read!))
    (%make-port id #t #t #t #f 'block
                read! write! get-position set-position! (lambda () (if #f #f)) close #f #f))

  (define (make-custom-textual-input-port id read! get-position set-position! close)
    (%check-custom-args 'make-custom-textual-input-port id read! #f get-position set-position! close #f)
    (unless (procedure? read!)
      (%raise-assert 'make-custom-textual-input-port "expected read! procedure" read!))
    (%make-port id #f #t #f #f 'block
                read! #f get-position set-position! #f close #f #f))

  (define (make-custom-textual-output-port id write! get-position set-position! close)
    (%check-custom-args 'make-custom-textual-output-port id write! #f get-position set-position! close #f)
    (unless (procedure? write!)
      (%raise-assert 'make-custom-textual-output-port "expected write! procedure" write!))
    (%make-port id #f #f #t #f 'block
                #f write! get-position set-position! (lambda () (if #f #f)) close #f #f))

  (define (make-custom-textual-input/output-port id read! write! get-position set-position! close)
    (%check-custom-args 'make-custom-textual-input/output-port id read! write! get-position set-position! close #t)
    (unless (procedure? read!)
      (%raise-assert 'make-custom-textual-input/output-port "expected read! procedure" read!))
    (%make-port id #f #t #t #f 'block
                read! write! get-position set-position! (lambda () (if #f #f)) close #f #f))

  ;; ------------------------------------------------------------------------
  ;; Standard Ports & Current Ports (backed by (rscheme core) stdio ports)
  ;; ------------------------------------------------------------------------
  (define (%char->utf8-bytes ch)
    (let ((cp (char->integer ch)))
      (cond
        ((< cp #x80) (list cp))
        ((< cp #x800)
         (list (+ #xC0 (div cp 64))
               (+ #x80 (mod cp 64))))
        ((< cp #x10000)
         (list (+ #xE0 (div cp 4096))
               (+ #x80 (mod (div cp 64) 64))
               (+ #x80 (mod cp 64))))
        (else
         (list (+ #xF0 (div cp 262144))
               (+ #x80 (mod (div cp 4096) 64))
               (+ #x80 (mod (div cp 64) 64))
               (+ #x80 (mod cp 64)))))))

  (define (standard-input-port)
    (let ((core-in (core:current-input-port))
          (pending '()))
      (define (next-b)
        (if (pair? pending)
            (let ((b (car pending)))
              (set! pending (cdr pending))
              b)
            (let ((ch (core:read-char core-in)))
              (if (core:eof-object? ch)
                  %eof-val
                  (let ((bs (%char->utf8-bytes ch)))
                    (set! pending (cdr bs))
                    (car bs))))))
      (%make-port
        "standard-input" #t #t #f #f 'line
        (lambda (bv start count)
          (let lp ((i 0))
            (if (= i count)
                i
                (let ((b (next-b)))
                  (if (eof-object? b)
                      i
                      (begin
                        (bytevector-u8-set! bv (+ start i) b)
                        (lp (+ i 1))))))))
        #f
        #f #f #f #f
        next-b
        #f)))

  (define (%make-std-output-port name core-out)
    (let ((acc 0)
          (need 0))
      (define (push-b b)
        (cond
          ((= need 0)
           (cond
             ((< b #x80)
              (core:write-char (integer->char b) core-out))
             ((and (>= b #xC2) (<= b #xDF))
              (set! acc (- b #xC0))
              (set! need 1))
             ((and (>= b #xE0) (<= b #xEF))
              (set! acc (- b #xE0))
              (set! need 2))
             ((and (>= b #xF0) (<= b #xF4))
              (set! acc (- b #xF0))
              (set! need 3))
             (else
              (core:write-char (integer->char #xFFFD) core-out))))
          ((and (>= b #x80) (<= b #xBF))
           (set! acc (+ (* acc 64) (- b #x80)))
           (set! need (- need 1))
           (when (= need 0)
             (core:write-char
               (integer->char (if (and (<= 0 acc #x10FFFF)
                                       (not (and (<= #xD800 acc) (<= acc #xDFFF))))
                                  acc
                                  #xFFFD))
               core-out)))
          (else
           (core:write-char (integer->char #xFFFD) core-out)
           (set! need 0)
           (set! acc 0)
           (push-b b))))
      (%make-port
        name #t #f #t #f 'line
        #f
        (lambda (bv start count)
          (do ((i 0 (+ i 1)))
              ((= i count) count)
            (push-b (bytevector-u8-ref bv (+ start i)))))
        #f #f
        (lambda () (core:flush-output-port core-out))
        (lambda () (core:flush-output-port core-out))
        #f
        push-b)))

  (define (standard-output-port)
    (%make-std-output-port "standard-output" (core:current-output-port)))

  (define (standard-error-port)
    (%make-std-output-port "standard-error" (core:current-error-port)))

  (define %default-current-input-port
    (transcoded-port (standard-input-port) (native-transcoder)))

  (define %default-current-output-port
    (transcoded-port (standard-output-port) (native-transcoder)))

  (define %default-current-error-port
    (transcoded-port (standard-error-port) (native-transcoder)))

  (define (current-input-port) %default-current-input-port)
  (define (current-output-port) %default-current-output-port)
  (define (current-error-port) %default-current-error-port)

  ;; ------------------------------------------------------------------------
  ;; File Ports (backed by (rscheme core) OS binary file ports)
  ;; ------------------------------------------------------------------------
  (define (%validate-file-open-args who args default-opts)
    (when (null? args)
      (%raise-assert who "missing filename argument"))
    (let ((filename (car args))
          (rest (cdr args)))
      (unless (string? filename)
        (%raise-assert who "expected string filename" filename))
      (let* ((opts (if (null? rest) default-opts (car rest)))
             (rest2 (if (null? rest) '() (cdr rest)))
             (bmode (if (null? rest2) 'block (car rest2)))
             (rest3 (if (null? rest2) '() (cdr rest2)))
             (tc (if (null? rest3) #f (car rest3))))
        (when (and (pair? rest3) (pair? (cdr rest3)))
          (%raise-assert who "too many arguments" args))
        (unless (%file-options? opts)
          (%raise-assert who "expected file-options object" opts))
        (unless (buffer-mode? bmode)
          (%raise-assert who "expected buffer-mode" bmode))
        (when tc
          (unless (%transcoder? tc)
            (%raise-assert who "expected transcoder or #f" tc)))
        (values filename opts bmode tc))))

  (define (open-file-input-port . args)
    (call-with-values
      (lambda () (%validate-file-open-args 'open-file-input-port args (%make-file-options '())))
      (lambda (filename opts bmode tc)
        (unless (core:file-exists? filename)
          (raise
            (condition
              (make-i/o-file-does-not-exist-error filename)
              (make-who-condition 'open-file-input-port)
              (make-message-condition "file does not exist"))))
        (let ((core-p
                (guard (e (else
                           (raise
                             (condition
                               (make-i/o-file-protection-error filename)
                               (make-who-condition 'open-file-input-port)
                               (make-message-condition
                                 (if (message-condition? e)
                                     (condition-message e)
                                     "cannot open input file"))))))
                  (core:open-binary-input-file filename))))
          (let ((bp (%make-port
                      filename #t #t #f #f bmode
                      (lambda (bv start count)
                        (guard (e (else (%raise-io-read 'get-bytevector-n!
                                                        (if (message-condition? e)
                                                            (condition-message e)
                                                            "file read error")
                                                        #f)))
                          (let lp ((i 0))
                            (if (= i count)
                                i
                                (let ((b (core:read-u8 core-p)))
                                  (if (core:eof-object? b)
                                      i
                                      (begin
                                        (bytevector-u8-set! bv (+ start i) b)
                                        (lp (+ i 1)))))))))
                      #f
                      #f #f
                      #f
                      (lambda () (core:close-input-port core-p))
                      (lambda ()
                        (guard (e (else (%raise-io-read 'get-u8
                                                        (if (message-condition? e)
                                                            (condition-message e)
                                                            "file read error")
                                                        #f)))
                          (let ((b (core:read-u8 core-p)))
                            (if (core:eof-object? b) %eof-val b))))
                      #f)))
            (if tc
                (transcoded-port bp tc)
                bp))))))

  (define (open-file-output-port . args)
    (call-with-values
      (lambda () (%validate-file-open-args 'open-file-output-port args (%make-file-options '())))
      (lambda (filename opts bmode tc)
        (let* ((opt-list (%file-options-list opts))
               (no-create? (%memq 'no-create opt-list))
               (no-fail? (%memq 'no-fail opt-list))
               (exists? (core:file-exists? filename)))
          (when (and no-create? (not exists?))
            (raise
              (condition
                (make-i/o-file-does-not-exist-error filename)
                (make-who-condition 'open-file-output-port)
                (make-message-condition "file does not exist and no-create option specified"))))
          (when (and (not no-fail?) exists?)
            (raise
              (condition
                (make-i/o-file-already-exists-error filename)
                (make-who-condition 'open-file-output-port)
                (make-message-condition "file already exists"))))
          (when (and no-fail? exists? (not (%memq 'no-truncate opt-list)))
            (guard (e (else (if #f #f)))
              (core:delete-file filename)))
          (let ((core-p
                  (guard (e (else
                             (raise
                               (condition
                                 (make-i/o-file-protection-error filename)
                                 (make-who-condition 'open-file-output-port)
                                 (make-message-condition
                                   (if (message-condition? e)
                                       (condition-message e)
                                       "cannot open output file"))))))
                    (core:open-binary-output-file filename))))
            (let ((bp (%make-port
                        filename #t #f #t #f bmode
                        #f
                        (lambda (bv start count)
                          (guard (e (else (%raise-io-write 'put-bytevector
                                                           (if (message-condition? e)
                                                               (condition-message e)
                                                               "file write error")
                                                           #f e)))
                            (do ((i 0 (+ i 1)))
                                ((= i count) count)
                              (core:write-u8 (bytevector-u8-ref bv (+ start i)) core-p))))
                        #f #f
                        (lambda () (core:flush-output-port core-p))
                        (lambda ()
                          (core:flush-output-port core-p)
                          (core:close-output-port core-p))
                        #f
                        (lambda (b)
                          (guard (e (else (%raise-io-write 'put-u8
                                                           (if (message-condition? e)
                                                               (condition-message e)
                                                               "file write error")
                                                           #f e)))
                            (core:write-u8 b core-p))))))
              (if tc
                  (transcoded-port bp tc)
                  bp)))))))

  (define (open-file-input/output-port . args)
    (call-with-values
      (lambda () (%validate-file-open-args 'open-file-input/output-port args (%make-file-options '())))
      (lambda (filename opts bmode tc)
        (let* ((opt-list (%file-options-list opts))
               (no-create? (%memq 'no-create opt-list))
               (no-fail? (%memq 'no-fail opt-list))
               (exists? (core:file-exists? filename)))
          (when (and no-create? (not exists?))
            (raise
              (condition
                (make-i/o-file-does-not-exist-error filename)
                (make-who-condition 'open-file-input/output-port)
                (make-message-condition "file does not exist and no-create option specified"))))
          (when (and (not no-fail?) exists?)
            (raise
              (condition
                (make-i/o-file-already-exists-error filename)
                (make-who-condition 'open-file-input/output-port)
                (make-message-condition "file already exists"))))
          (raise
            (condition
              (make-implementation-restriction-violation)
              (make-i/o-filename-error filename)
              (make-who-condition 'open-file-input/output-port)
              (make-message-condition
                "open-file-input/output-port requires missing (rscheme core) bidirectional file primitive")))))))

  ;; ------------------------------------------------------------------------
  ;; R6RS Reader: get-datum (§4 & §8.2.9)
  ;; ------------------------------------------------------------------------
  (define (%delimiter? ch)
    (or (eof-object? ch)
        (char-whitespace? ch)
        (char=? ch #\()
        (char=? ch #\))
        (char=? ch #\[)
        (char=? ch #\])
        (char=? ch #\")
        (char=? ch #\;)))

  (define (%hex-digit-val ch)
    (let ((cp (char->integer ch)))
      (cond
        ((and (>= cp 48) (<= cp 57)) (- cp 48))
        ((and (>= cp 65) (<= cp 70)) (+ 10 (- cp 65)))
        ((and (>= cp 97) (<= cp 102)) (+ 10 (- cp 97)))
        (else #f))))

  (define (%intraline-ws? ch)
    (and (char? ch)
         (or (char=? ch #\tab)
             (eq? (char-general-category ch) 'Zs))))

  (define (%line-ending? ch)
    (and (char? ch)
         (let ((cp (char->integer ch)))
           (or (= cp 10) (= cp 13) (= cp #x85) (= cp #x2028)))))

  (define (%valid-unicode-scalar? cp)
    (and (<= 0 cp #x10FFFF)
         (not (and (<= #xD800 cp) (<= cp #xDFFF)))))

  (define (%peculiar-ident? s)
    (or (string=? s "+")
        (string=? s "-")
        (string=? s "...")
        (and (>= (string-length s) 2)
             (char=? (string-ref s 0) #\-)
             (char=? (string-ref s 1) #\>))))

  (define (%get-datum-loop p)
    (define (read-ch) (%read-char-raw p))
    (define (peek-ch) (lookahead-char p))

    (define (lex-err msg . irritants)
      (apply %raise-lexical 'get-datum msg p irritants))

    (define (skip-line-comment!)
      (let ((c (read-ch)))
        (unless (or (eof-object? c) (char=? c #\newline) (char=? c #\return))
          (skip-line-comment!))))

    (define (skip-block-comment! depth)
      (let ((c (read-ch)))
        (cond
          ((eof-object? c) (lex-err "unterminated #| block comment"))
          ((char=? c #\#)
           (if (eqv? (peek-ch) #\|)
               (begin (read-ch) (skip-block-comment! (+ depth 1)))
               (skip-block-comment! depth)))
          ((char=? c #\|)
           (if (eqv? (peek-ch) #\#)
               (begin
                 (read-ch)
                 (when (> depth 1)
                   (skip-block-comment! (- depth 1))))
               (skip-block-comment! depth)))
          (else (skip-block-comment! depth)))))

    (define (skip-atmosphere!)
      (let ((c (peek-ch)))
        (cond
          ((eof-object? c) #f)
          ((char-whitespace? c)
           (read-ch)
           (skip-atmosphere!))
          ((char=? c #\;)
           (read-ch)
           (skip-line-comment!)
           (skip-atmosphere!))
          (else #t))))

    (define (read-hex-escape term-char)
      ;; Read 1+ hex digits until term-char (or if term-char is #f, read until delimiter)
      (let lp ((val 0) (count 0))
        (let ((c (peek-ch)))
          (if term-char
              (cond
                ((eof-object? c) (lex-err "unterminated \\x hex escape"))
                ((char=? c term-char)
                 (read-ch)
                 (unless (> count 0)
                   (lex-err "empty \\x hex escape"))
                 (unless (%valid-unicode-scalar? val)
                   (lex-err "invalid Unicode scalar value in \\x escape" val))
                 (integer->char val))
                (else
                 (let ((d (%hex-digit-val c)))
                   (unless d
                     (lex-err "invalid hex digit in \\x escape" c))
                   (read-ch)
                   (lp (+ (* val 16) d) (+ count 1)))))
              ;; #\xHEX style (terminated by delimiter)
              (cond
                ((%delimiter? c)
                 (unless (> count 0)
                   (lex-err "empty #\\x escape"))
                 (unless (%valid-unicode-scalar? val)
                   (lex-err "invalid Unicode scalar value in #\\x escape" val))
                 (integer->char val))
                (else
                 (let ((d (%hex-digit-val c)))
                   (unless d
                     (lex-err "invalid hex digit in #\\x escape" c))
                   (read-ch)
                   (lp (+ (* val 16) d) (+ count 1)))))))))

    (define (read-string)
      (let lp ((rchars '()))
        (let ((c (read-ch)))
          (cond
            ((eof-object? c) (lex-err "unterminated string literal"))
            ((char=? c #\") (%rev-list-chars->string rchars))
            ((char=? c #\\)
             (let ((e (read-ch)))
               (cond
                 ((eof-object? e) (lex-err "unterminated escape in string"))
                 ((char=? e #\") (lp (cons #\" rchars)))
                 ((char=? e #\\) (lp (cons #\\ rchars)))
                 ((char=? e #\a) (lp (cons #\alarm rchars)))
                 ((char=? e #\b) (lp (cons #\backspace rchars)))
                 ((char=? e #\t) (lp (cons #\tab rchars)))
                 ((char=? e #\n) (lp (cons #\linefeed rchars)))
                 ((char=? e #\v) (lp (cons #\vtab rchars)))
                 ((char=? e #\f) (lp (cons #\page rchars)))
                 ((char=? e #\r) (lp (cons #\return rchars)))
                 ((char=? e #\x) (lp (cons (read-hex-escape #\;) rchars)))
                 ((or (%intraline-ws? e) (%line-ending? e))
                  ;; Line continuation escape: \<intraline-ws>* <line-ending> <intraline-ws>*
                  (let skip-ws1 ((cur e))
                    (cond
                      ((%intraline-ws? cur) (skip-ws1 (read-ch)))
                      ((%line-ending? cur)
                       (when (and (char=? cur #\return) (eqv? (peek-ch) #\linefeed))
                         (read-ch))
                       (let skip-ws2 ()
                         (when (%intraline-ws? (peek-ch))
                           (read-ch)
                           (skip-ws2)))
                       (lp rchars))
                      (else (lex-err "invalid string line continuation escape" cur)))))
                 (else (lex-err "invalid escape sequence in string" e)))))
            (else (lp (cons c rchars)))))))

    (define (read-bare-token-chars)
      (let lp ((rchars '()))
        (let ((c (peek-ch)))
          (if (%delimiter? c)
              (%rev-list-chars->string rchars)
              (begin
                (read-ch)
                (lp (cons c rchars)))))))

    (define (read-char-literal)
      (let ((c (read-ch)))
        (when (eof-object? c)
          (lex-err "unexpected EOF after #\\"))
        (let ((next (peek-ch)))
          (if (%delimiter? next)
              c
              ;; Multi-char: #\x<hex> or named character
              (let ((rest (read-bare-token-chars)))
                (let ((full (string-append (string c) rest)))
                  (cond
                    ((and (> (string-length full) 1) (char=? (string-ref full 0) #\x))
                     (let ((hex-str (substring full 1 (string-length full))))
                       (let ((val (let hlp ((i 0) (acc 0))
                                    (if (= i (string-length hex-str))
                                        acc
                                        (let ((d (%hex-digit-val (string-ref hex-str i))))
                                          (if d (hlp (+ i 1) (+ (* acc 16) d)) #f))))))
                         (if (and val (%valid-unicode-scalar? val))
                             (integer->char val)
                             (lex-err "invalid character hex literal" full)))))
                    ((string=? full "nul") #\nul)
                    ((string=? full "alarm") #\alarm)
                    ((string=? full "backspace") #\backspace)
                    ((string=? full "tab") #\tab)
                    ((string=? full "linefeed") #\linefeed)
                    ((string=? full "newline") #\newline)
                    ((string=? full "vtab") #\vtab)
                    ((string=? full "page") #\page)
                    ((string=? full "return") #\return)
                    ((string=? full "esc") #\esc)
                    ((string=? full "space") #\space)
                    ((string=? full "delete") #\delete)
                    (else (lex-err "unknown named character" full)))))))))

    (define (read-list close-ch)
      (let lp ((acc '()))
        (skip-atmosphere!)
        (let ((c (peek-ch)))
          (cond
            ((eof-object? c) (lex-err "unterminated list"))
            ((char=? c close-ch)
             (read-ch)
             (reverse acc))
            ((or (char=? c #\)) (char=? c #\]))
             (lex-err "mismatched closing delimiter" c close-ch))
            ((char=? c #\.)
             (read-ch)
             (if (%delimiter? (peek-ch))
                 (begin
                   (when (null? acc)
                     (lex-err "unexpected '.' at start of list"))
                   (let ((tail (read-datum-required)))
                     (skip-atmosphere!)
                     (let ((endc (read-ch)))
                       (unless (eqv? endc close-ch)
                         (lex-err "expected closing delimiter after dotted tail" close-ch endc))
                       (let rev-append ((p acc) (res tail))
                         (if (null? p)
                             res
                             (rev-append (cdr p) (cons (car p) res)))))))
                 ;; Token starting with . (e.g. .5 or ...)
                 (let* ((rest (read-bare-token-chars))
                        (tok (string-append "." rest))
                        (item (parse-atom tok #f)))
                   (lp (cons item acc)))))
            (else
             ;; Wait: could #; comment or #! directive appear inside a list!
             (let ((d (read-datum-or-eof #f)))
               (if (eof-object? d)
                   (lex-err "unterminated list")
                   (lp (cons d acc)))))))))

    (define (parse-atom tok escaped-ident?)
      (let ((fold? (%port-fold-case? p)))
        (cond
          (escaped-ident?
           (string->symbol (if fold? (string-foldcase tok) tok)))
          ((string->number tok) => (lambda (n) n))
          (else
           ;; Check if starts with digit or sign without being peculiar identifier
           (let ((c0 (string-ref tok 0)))
             (when (or (and (char>=? c0 #\0) (char<=? c0 #\9))
                       (char=? c0 #\.))
               (unless (string=? tok "...")
                 (lex-err "invalid numeric literal" tok)))
             (when (and (or (char=? c0 #\+) (char=? c0 #\-))
                        (> (string-length tok) 1)
                        (not (%peculiar-ident? tok)))
               (lex-err "invalid token" tok))
             (string->symbol (if fold? (string-foldcase tok) tok)))))))

    (define (read-ident-or-num first-ch)
      ;; Read raw token, decoding \x<hex>; escapes if any
      (let lp ((rchars '()) (saw-esc? #f) (cur first-ch))
        (cond
          ((not cur)
           (parse-atom (%rev-list-chars->string rchars) saw-esc?))
          ((char=? cur #\\)
           (let ((nx (read-ch)))
             (unless (eqv? nx #\x)
               (lex-err "invalid escape in identifier" nx))
             (let ((ch (read-hex-escape #\;)))
               (let ((pk (peek-ch)))
                 (lp (cons ch rchars) #t
                     (if (%delimiter? pk) #f (read-ch)))))))
          (else
           (let ((pk (peek-ch)))
             (lp (cons cur rchars) saw-esc?
                 (if (%delimiter? pk) #f (read-ch))))))))

    (define (read-hash)
      (let ((c (read-ch)))
        (when (eof-object? c)
          (lex-err "unexpected EOF after #"))
        (cond
          ((or (char=? c #\t) (char=? c #\T))
           (unless (%delimiter? (peek-ch))
             (lex-err "invalid boolean literal #t..." (read-bare-token-chars)))
           #t)
          ((or (char=? c #\f) (char=? c #\F))
           (unless (%delimiter? (peek-ch))
             (lex-err "invalid boolean literal #f..." (read-bare-token-chars)))
           #f)
          ((char=? c #\\)
           (read-char-literal))
          ((char=? c #\()
           (list->vector (read-list #\))))
          ((char=? c #\|)
           (skip-block-comment! 1)
           (read-datum-or-eof #t))
          ((char=? c #\;)
           (read-datum-required)
           (read-datum-or-eof #t))
          ((char=? c #\')
           (list 'syntax (read-datum-required)))
          ((char=? c #\`)
           (list 'quasisyntax (read-datum-required)))
          ((char=? c #\,)
           (if (eqv? (peek-ch) #\@)
               (begin (read-ch) (list 'unsyntax-splicing (read-datum-required)))
               (list 'unsyntax (read-datum-required))))
          ((char=? c #\!)
           (let ((dir (read-bare-token-chars)))
             (cond
               ((string=? dir "r6rs") (read-datum-or-eof #t))
               ((string=? dir "fold-case")
                (%port-set-fold-case! p #t)
                (read-datum-or-eof #t))
               ((string=? dir "no-fold-case")
                (%port-set-fold-case! p #f)
                (read-datum-or-eof #t))
               (else (lex-err "unknown #! directive" dir)))))
          ((or (char=? c #\b) (char=? c #\B)
               (char=? c #\o) (char=? c #\O)
               (char=? c #\d) (char=? c #\D)
               (char=? c #\x) (char=? c #\X)
               (char=? c #\e) (char=? c #\E)
               (char=? c #\i) (char=? c #\I))
           (let* ((rest (read-bare-token-chars))
                  (tok (string-append "#" (string c) rest))
                  (num (string->number tok)))
             (if num
                 num
                 (lex-err "invalid numeric literal" tok))))
          ((char=? c #\v)
           (let ((c2 (read-ch))
                 (c3 (read-ch))
                 (c4 (read-ch)))
             (unless (and (eqv? c2 #\u) (eqv? c3 #\8) (eqv? c4 #\())
               (lex-err "invalid #v... syntax"))
             (let ((elems (read-list #\))))
               (let* ((len (length elems))
                      (bv (make-bytevector len 0)))
                 (let lp ((p elems) (i 0))
                   (if (null? p)
                       bv
                       (let ((b (car p)))
                         (unless (and (integer? b) (exact? b) (>= b 0) (<= b 255))
                           (lex-err "invalid byte value in #vu8(...)" b))
                         (bytevector-u8-set! bv i b)
                         (lp (cdr p) (+ i 1)))))))))
          (else
           (lex-err "invalid # dispatch character" c)))))

    (define (read-datum-required)
      (let ((d (read-datum-or-eof #f)))
        (when (eof-object? d)
          (lex-err "unexpected EOF"))
        d))

    (define (read-datum-or-eof top?)
      (skip-atmosphere!)
      (let ((c (read-ch)))
        (cond
          ((eof-object? c) %eof-val)
          ((char=? c #\() (read-list #\)))
          ((char=? c #\[) (read-list #\]))
          ((or (char=? c #\)) (char=? c #\]))
           (lex-err "unexpected closing delimiter" c))
          ((char=? c #\.)
           (if (%delimiter? (peek-ch))
               (lex-err "unexpected '.'")
               (let ((rest (read-bare-token-chars)))
                 (parse-atom (string-append "." rest) #f))))
          ((char=? c #\") (read-string))
          ((char=? c #\') (list 'quote (read-datum-required)))
          ((char=? c #\`) (list 'quasiquote (read-datum-required)))
          ((char=? c #\,)
           (if (eqv? (peek-ch) #\@)
               (begin (read-ch) (list 'unquote-splicing (read-datum-required)))
               (list 'unquote (read-datum-required))))
          ((char=? c #\#) (read-hash))
          (else (read-ident-or-num c)))))

    (read-datum-or-eof #t))

  (define (get-datum p)
    (%check-open-textual-input 'get-datum p)
    (%get-datum-loop p))

  ;; ------------------------------------------------------------------------
  ;; R6RS Writer: put-datum (§8.2.12)
  ;; ------------------------------------------------------------------------
  (define (%hex-string-upper n)
    (let ((digits "0123456789ABCDEF"))
      (if (= n 0)
          "0"
          (let lp ((v n) (acc '()))
            (if (= v 0)
                (%list-chars->string acc)
                (lp (div v 16)
                    (cons (string-ref digits (mod v 16)) acc)))))))

  (define (%write-datum-to-port p obj)
    (define (ws str) (put-string p str))
    (define (wc ch) (put-char p ch))

    ;; Cycle detection (tracks active ancestor chain to guarantee termination)
    (define (in-ancestors? x anc)
      (let lp ((a anc))
        (cond
          ((null? a) #f)
          ((eq? x (car a)) #t)
          (else (lp (cdr a))))))

    (define (write-char-datum ch)
      (ws "#\\")
      (let ((cp (char->integer ch)))
        (cond
          ((= cp 0) (ws "nul"))
          ((= cp 7) (ws "alarm"))
          ((= cp 8) (ws "backspace"))
          ((= cp 9) (ws "tab"))
          ((= cp 10) (ws "newline"))
          ((= cp 11) (ws "vtab"))
          ((= cp 12) (ws "page"))
          ((= cp 13) (ws "return"))
          ((= cp 27) (ws "esc"))
          ((= cp 32) (ws "space"))
          ((= cp 127) (ws "delete"))
          ((or (< cp 32)
               (memv-cat? ch '(Cc Cf Cs Co Cn Zl Zp)))
           (wc #\x)
           (ws (%hex-string-upper cp)))
          (else (wc ch)))))

    (define (memv-cat? ch cats)
      (%memq (char-general-category ch) cats))

    (define (write-string-datum str)
      (wc #\")
      (let ((len (string-length str)))
        (do ((i 0 (+ i 1)))
            ((= i len))
          (let* ((ch (string-ref str i))
                 (cp (char->integer ch)))
            (cond
              ((char=? ch #\") (ws "\\\""))
              ((char=? ch #\\) (ws "\\\\"))
              ((= cp 7) (ws "\\a"))
              ((= cp 8) (ws "\\b"))
              ((= cp 9) (ws "\\t"))
              ((= cp 10) (ws "\\n"))
              ((= cp 11) (ws "\\v"))
              ((= cp 12) (ws "\\f"))
              ((= cp 13) (ws "\\r"))
              ((or (< cp 32) (= cp 127))
               (ws "\\x")
               (ws (%hex-string-upper cp))
               (wc #\;))
              (else (wc ch))))))
      (wc #\"))

    (define (write-symbol-datum sym)
      (let* ((s (symbol->string sym))
             (len (string-length s)))
        (if (= len 0)
            (ws "")
            (do ((i 0 (+ i 1)))
                ((= i len))
              (let ((ch (string-ref s i)))
                (if (or (%delimiter? ch) (char=? ch #\#) (char=? ch #\\)
                        (char=? ch #\') (char=? ch #\`) (char=? ch #\,))
                    (begin
                      (ws "\\x")
                      (ws (%hex-string-upper (char->integer ch)))
                      (wc #\;))
                    (wc ch)))))))

    (define (write-obj x anc)
      (cond
        ((null? x) (ws "()"))
        ((boolean? x) (ws (if x "#t" "#f")))
        ((number? x) (ws (number->string x)))
        ((char? x) (write-char-datum x))
        ((string? x) (write-string-datum x))
        ((symbol? x) (write-symbol-datum x))
        ((eof-object? x) (ws "#<eof>"))
        ((bytevector? x)
         (ws "#vu8(")
         (let ((len (bytevector-length x)))
           (do ((i 0 (+ i 1)))
               ((= i len))
             (when (> i 0) (wc #\space))
             (ws (number->string (bytevector-u8-ref x i)))))
         (wc #\)))
        ((pair? x)
         (if (in-ancestors? x anc)
             (ws "#<cycle>")
             (let ((anc2 (cons x anc)))
               (wc #\()
               (write-obj (car x) anc2)
               (let lp ((tl (cdr x)))
                 (cond
                   ((null? tl) (wc #\)))
                   ((pair? tl)
                    (if (in-ancestors? tl anc2)
                        (begin (ws " . #<cycle>)"))
                        (begin
                          (wc #\space)
                          (write-obj (car tl) (cons tl anc2))
                          (lp (cdr tl)))))
                   (else
                    (ws " . ")
                    (write-obj tl anc2)
                    (wc #\))))))))
        ((vector? x)
         (if (in-ancestors? x anc)
             (ws "#<cycle>")
             (let ((anc2 (cons x anc))
                   (len (vector-length x)))
               (ws "#(")
               (do ((i 0 (+ i 1)))
                   ((= i len))
                 (when (> i 0) (wc #\space))
                 (write-obj (vector-ref x i) anc2))
               (wc #\)))))
        ((port? x) (ws "#<port>"))
        ((procedure? x) (ws "#<procedure>"))
        (else (ws "#<object>"))))

    (write-obj obj '()))

  (define (put-datum p obj)
    (%check-open-textual-output 'put-datum p)
    (%write-datum-to-port p obj)))
