#!r6rs
(library (rnrs files (6))
  (export
    file-exists? delete-file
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
    &i/o-file-does-not-exist make-i/o-file-does-not-exist-error i/o-file-does-not-exist-error?)

  (import
    (rnrs base (6))
    (rnrs control (6))
    (rnrs conditions (6))
    (rnrs exceptions (6))
    (rnrs io ports (6))
    (rename (only (rscheme core) file-exists? delete-file)
            (file-exists? core:file-exists?)
            (delete-file core:delete-file)))

  (define (file-exists? filename)
    (unless (string? filename)
      (raise
        (condition
          (make-assertion-violation)
          (make-who-condition 'file-exists?)
          (make-message-condition "expected string filename")
          (make-irritants-condition (list filename)))))
    (core:file-exists? filename))

  (define (delete-file filename)
    (unless (string? filename)
      (raise
        (condition
          (make-assertion-violation)
          (make-who-condition 'delete-file)
          (make-message-condition "expected string filename")
          (make-irritants-condition (list filename)))))
    (guard (e (else
               (raise
                 (if (core:file-exists? filename)
                     (condition
                       (make-i/o-file-protection-error filename)
                       (make-who-condition 'delete-file)
                       (make-message-condition
                         (if (message-condition? e)
                             (condition-message e)
                             "cannot delete file")))
                     (condition
                       (make-i/o-file-does-not-exist-error filename)
                       (make-who-condition 'delete-file)
                       (make-message-condition "file does not exist"))))))
      (core:delete-file filename))))
