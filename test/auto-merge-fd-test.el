;;; auto-merge-fd-test.el --- Tests for auto-merge-fd -*- lexical-binding: t; -*-

;; SPDX-License-Identifier: GPL-3.0-or-later

;;; Commentary:

;; ERT tests for `auto-merge-fd'.  Run with `make test'.

;;; Code:

(require 'ert)
(require 'auto-merge-fd)

(defconst auto-merge-fd-test--original "line1\nline2\nline3\nline4\nline5\n"
  "Initial contents of the visited test file.")

(defun auto-merge-fd-test--run (edit-fn disk-text)
  "Visit a temp file, apply EDIT-FN, write DISK-TEXT to disk and check.
Return a plist with the resulting buffer text and state."
  (let ((file (make-temp-file "auto-merge-fd-test" nil ".txt"
                              auto-merge-fd-test--original))
        (auto-merge-fd-mode-was auto-merge-fd-mode))
    (auto-merge-fd-mode 1)
    (unwind-protect
        (with-current-buffer (find-file-noselect file)
          (unwind-protect
              (progn
                (funcall edit-fn)
                ;; Ensure a different modtime on coarse-grained filesystems.
                (sleep-for 1.1)
                (with-temp-file file (insert disk-text))
                (auto-merge-fd-check)
                (list :text (buffer-string)
                      :smerge smerge-mode
                      :modtime-ok (verify-visited-file-modtime)))
            (set-buffer-modified-p nil)
            (kill-buffer)))
      (delete-file file)
      (unless auto-merge-fd-mode-was (auto-merge-fd-mode -1)))))

(ert-deftest auto-merge-fd-test-should-be-able-to-merge-non-overlapping-changes ()
  "Buffer and disk edits in different regions are both kept."
  (let ((result (auto-merge-fd-test--run
                 (lambda () (goto-char (point-min)) (insert "BUF0\n"))
                 "line1\nline2\nline3\nline4\nDISK5\n")))
    (should (equal (plist-get result :text)
                   "BUF0\nline1\nline2\nline3\nline4\nDISK5\n"))
    (should-not (plist-get result :smerge))
    (should (plist-get result :modtime-ok))))

(ert-deftest auto-merge-fd-test-should-be-able-to-merge-with-conflict-markers ()
  "Overlapping edits are merged with markers and `smerge-mode' enabled."
  (let ((result (auto-merge-fd-test--run
                 (lambda ()
                   (goto-char (point-min))
                   (forward-line 1)
                   (delete-region (point) (line-end-position))
                   (insert "BUF2"))
                 "line1\nDISK2\nline3\nline4\nline5\n")))
    (should (string-match-p "<<<<<<< buffer\nBUF2\n=======\nDISK2\n>>>>>>> disk\n"
                            (plist-get result :text)))
    (should (plist-get result :smerge))
    (should (plist-get result :modtime-ok))))

(provide 'auto-merge-fd-test)

;;; auto-merge-fd-test.el ends here
