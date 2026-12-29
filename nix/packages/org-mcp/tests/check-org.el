;; -*- lexical-binding: t; -*-
;; Parse only, no visiting file, file-local variables, Babel, or user init.
(require 'org)
(require 'org-element)
(with-temp-buffer
  (insert-file-contents (expand-file-name "~/notes/todo/todo.org"))
  (let ((org-mode-hook nil) (org-inhibit-startup t))
    (org-mode))
  (let ((counts 0) (ids nil))
    (org-element-map (org-element-parse-buffer) 'headline
      (lambda (h)
        (when (member (org-element-property :todo-keyword h) '("TODO" "WAITING" "DONE"))
          (setq counts (1+ counts))
          (when-let* ((id (org-element-property :ID h)))
            (push id ids)))))
    (princ (format "Emacs sees %s tasks, %s unique IDs, WAITING active %s\n"
                   counts (length (delete-dups ids))
                   (if (member "WAITING" org-not-done-keywords) "yes" "no")))))
