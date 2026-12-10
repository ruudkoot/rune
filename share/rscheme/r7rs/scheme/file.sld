(define-library (scheme file)
  (export call-with-input-file
          call-with-output-file
          delete-file
          file-exists?
          open-binary-input-file
          open-binary-output-file
          open-input-file
          open-output-file
          with-input-from-file
          with-output-to-file)
  (import (scheme base))
  (cond-expand
    ((library (rscheme file))
     (import (rscheme file)))
    (else
     (begin
       (define (open-input-file filename)
         (unless (string? filename)
           (error "open-input-file: expected string filename" filename))
         (error "open-input-file: requires (rscheme file) runtime primitive" filename))
       (define (open-output-file filename)
         (unless (string? filename)
           (error "open-output-file: expected string filename" filename))
         (error "open-output-file: requires (rscheme file) runtime primitive" filename))
       (define (open-binary-input-file filename)
         (unless (string? filename)
           (error "open-binary-input-file: expected string filename" filename))
         (error "open-binary-input-file: requires (rscheme file) runtime primitive" filename))
       (define (open-binary-output-file filename)
         (unless (string? filename)
           (error "open-binary-output-file: expected string filename" filename))
         (error "open-binary-output-file: requires (rscheme file) runtime primitive" filename))
       (define (file-exists? filename)
         (unless (string? filename)
           (error "file-exists?: expected string filename" filename))
         (error "file-exists?: requires (rscheme file) runtime primitive" filename))
       (define (delete-file filename)
         (unless (string? filename)
           (error "delete-file: expected string filename" filename))
         (error "delete-file: requires (rscheme file) runtime primitive" filename)))))
  (include "file_impl.scm"))
