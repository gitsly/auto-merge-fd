;;; auto-merge-fd.el --- Merge external file changes into modified buffers -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Martin Collberg

;; Author: Martin Collberg
;; Maintainer: Martin Collberg
;; URL: https://github.com/GitSly/auto-merge-fd
;; Version: 0.1.0
;; Package-Requires: ((emacs "28.1"))
;; Keywords: files, convenience
;; SPDX-License-Identifier: GPL-3.0-or-later

;; This file is not part of GNU Emacs.

;; This program is free software; you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <https://www.gnu.org/licenses/>.

;;; Commentary:

;; Auto merge on file detection (fd).
;;
;; `auto-revert-mode' skips buffers with unsaved changes.  The global
;; minor mode `auto-merge-fd-mode' instead three-way merges external
;; changes into such buffers using `git merge-file'.  The merge base is
;; the file contents as last visited, saved or reverted.
;;
;; A clean merge is applied silently (point is preserved) and reported in
;; the echo area.  On conflict the merge is still applied with conflict
;; markers and `smerge-mode' is enabled to resolve them.
;;
;; Usage:
;;
;;   (global-auto-revert-mode 1) ; reverts unmodified buffers
;;   (auto-merge-fd-mode 1)      ; merges into modified buffers
;;
;; Requires `git' on `exec-path' (see `auto-merge-fd-git-program').

;;; Code:

(require 'seq)
(require 'smerge-mode)

(defgroup auto-merge-fd nil
  "Merge external file changes into modified buffers."
  :group 'files
  :prefix "auto-merge-fd-")

(defcustom auto-merge-fd-interval 2
  "Idle seconds before checking modified buffers for external changes.
Changes take effect when `auto-merge-fd-mode' is re-enabled."
  :type 'number)

(defcustom auto-merge-fd-git-program "git"
  "Git executable used to run `git merge-file'."
  :type 'string)

(defvar-local auto-merge-fd--base nil
  "File contents as last visited, saved or reverted.")

(defvar auto-merge-fd--timer nil
  "Idle timer running `auto-merge-fd-check'.")

(defconst auto-merge-fd--base-hooks
  '(find-file-hook after-save-hook after-revert-hook)
  "Hooks after which the buffer text equals the file contents.")

(defun auto-merge-fd--buffer-text ()
  "Return the whole current buffer as a string without properties."
  (save-restriction
    (widen)
    (buffer-substring-no-properties (point-min) (point-max))))

(defun auto-merge-fd--capture-base ()
  "Remember the current buffer text as the merge base."
  (when buffer-file-name
    (setq auto-merge-fd--base (auto-merge-fd--buffer-text))))

(defun auto-merge-fd--read-file (file)
  "Return the decoded contents of FILE."
  (with-temp-buffer
    (insert-file-contents file)
    (buffer-string)))

(defun auto-merge-fd--write-temp (text)
  "Write TEXT to a new temp file and return its name."
  (let ((file (make-temp-file "auto-merge-fd-"))
        (coding-system-for-write 'utf-8-unix))
    (write-region text nil file nil 'silent)
    file))

(defun auto-merge-fd--merge (mine base theirs)
  "Merge MINE and THEIRS against BASE.
Return (EXIT . TEXT) where EXIT is the `git merge-file' exit code."
  (let ((files (mapcar #'auto-merge-fd--write-temp (list mine base theirs))))
    (unwind-protect
        (with-temp-buffer
          (let* ((coding-system-for-read 'utf-8-unix)
                 (exit (apply #'call-process auto-merge-fd-git-program
                              nil '(t nil) nil
                              "merge-file" "-p" "-L" "buffer" "-L" "base" "-L" "disk"
                              files)))
            (cons exit (buffer-string))))
      (mapc #'delete-file files))))

(declare-function replace-region-contents "subr-x")

(defun auto-merge-fd--apply (text)
  "Replace the current buffer contents with TEXT, preserving point."
  (save-restriction
    (widen)
    (if (>= emacs-major-version 31)
        (replace-region-contents (point-min) (point-max) text)
      (let ((source (generate-new-buffer " *auto-merge-fd*" t)))
        (unwind-protect
            (progn
              (with-current-buffer source (insert text))
              ;; Obsolete since Emacs 31, which takes the branch above.
              (with-no-warnings (replace-buffer-contents source)))
          (kill-buffer source))))))

(defun auto-merge-fd--needs-merge-p (buffer)
  "Non-nil if BUFFER is modified and its file has changed on disk."
  (with-current-buffer buffer
    (and buffer-file-name
         auto-merge-fd--base
         (buffer-modified-p)
         (not (file-remote-p buffer-file-name))
         (file-readable-p buffer-file-name)
         (not (verify-visited-file-modtime buffer)))))

(defun auto-merge-fd--merge-buffer ()
  "Merge what changed on disk into the current buffer."
  (let* ((name (buffer-name))
         (theirs (auto-merge-fd--read-file buffer-file-name))
         (result (condition-case err
                     (auto-merge-fd--merge (auto-merge-fd--buffer-text)
                                           auto-merge-fd--base
                                           theirs)
                   (error (cons err nil))))
         (exit (car result))
         (merged (cdr result)))
    (if (not (and (integerp exit) (<= 0 exit 127)))
        (progn
          ;; Fall back to the regular supersession prompts for this buffer.
          (setq auto-merge-fd--base nil)
          (message "auto-merge-fd: merge failed for %s (%S)" name exit))
      (auto-merge-fd--apply merged)
      (set-visited-file-modtime)
      (setq auto-merge-fd--base theirs)
      (when (string= merged theirs)
        (set-buffer-modified-p nil))
      (if (zerop exit)
          (message "auto-merge-fd: merged external changes into %s" name)
        (smerge-mode 1)
        (message "auto-merge-fd: merged external changes into %s with %d conflict(s)"
                 name exit)))))

;;;###autoload
(defun auto-merge-fd-check ()
  "Merge what changed on disk into all modified file buffers."
  (interactive)
  (mapc (lambda (buffer)
          (with-current-buffer buffer
            (auto-merge-fd--merge-buffer)))
        (seq-filter #'auto-merge-fd--needs-merge-p (buffer-list))))

(defun auto-merge-fd--before-save ()
  "Merge what changed on disk before saving."
  (when (auto-merge-fd--needs-merge-p (current-buffer))
    (auto-merge-fd--merge-buffer)))

;;;###autoload
(define-minor-mode auto-merge-fd-mode
  "Three-way merge external file changes into modified buffers."
  :global t
  :group 'auto-merge-fd
  (when auto-merge-fd--timer
    (cancel-timer auto-merge-fd--timer)
    (setq auto-merge-fd--timer nil))
  (if auto-merge-fd-mode
      (progn
        (mapc (lambda (hook) (add-hook hook #'auto-merge-fd--capture-base))
              auto-merge-fd--base-hooks)
        (add-hook 'before-save-hook #'auto-merge-fd--before-save)
        (mapc (lambda (buffer)
                (with-current-buffer buffer
                  (unless (buffer-modified-p)
                    (auto-merge-fd--capture-base))))
              (buffer-list))
        (setq auto-merge-fd--timer
              (run-with-idle-timer auto-merge-fd-interval t
                                   #'auto-merge-fd-check)))
    (mapc (lambda (hook) (remove-hook hook #'auto-merge-fd--capture-base))
          auto-merge-fd--base-hooks)
    (remove-hook 'before-save-hook #'auto-merge-fd--before-save)))

(provide 'auto-merge-fd)

;;; auto-merge-fd.el ends here
