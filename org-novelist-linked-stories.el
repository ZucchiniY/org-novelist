;;; org-novelist-linked-stories.el --- Linked stories management for Org Novelist -*- lexical-binding: t; -*-

;; Copyright (C) 2025 Org Novelist

;; This file is part of Org Novelist.

;; Org Novelist is free software: you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; Org Novelist is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with Org Novelist.  If not, see <https://www.gnu.org/licenses/>.

;;; Commentary:

;; This module provides linked stories management for Org Novelist.
;; It allows linking multiple stories together, enabling shared notes
;; and cross-story references.

;;; Code:

;; Declare functions used from org-novelist
(declare-function orgn--story-root-folder "org-novelist")
(declare-function orgn--system-safe-name "org-novelist")
(declare-function orgn--sanitize-string "org-novelist")
(declare-function orgn--get-file-property-value "org-novelist")
(declare-function orgn--set-file-property-value "org-novelist")
(declare-function orgn--story-name "org-novelist")
(declare-function orgn--fold-show-all "org-novelist")
(declare-function orgn--next-visible-heading "org-novelist")
(declare-function orgn--heading-last-link-headline-text "org-novelist")
(declare-function orgn--delete-line "org-novelist")
(declare-function orgn--save-current-file "org-novelist")
(declare-function orgn-update-references "org-novelist")
(declare-function orgn--replace-string-in-string "org-novelist")
(declare-function orgn--get-relative-path "org-novelist")
(declare-function orgn--delete-org-subtrees-from-file "org-novelist")
(declare-function orgn--generate-file-from-template "org-novelist")

;; Declare variables used from org-novelist
(defvar orgn--autoref-p)
(defvar orgn-automatic-referencing-p)
(defvar orgn--language-tag-property)
(defvar orgn--linked-stories-property)
(defvar orgn--linked-stories-separator)
(defvar orgn--data-filename)
(defvar orgn--config-filename)
(defvar orgn--file-ending)
(defvar orgn--mode-identifier)
(defvar orgn--folder-separator)

;; Declare functions used from org-novelist-i18n
(declare-function orgn--ls "org-novelist-i18n")
(declare-function orgn--fls "org-novelist-i18n")

(defvar orgn--linked-stories-template
  "<<mode>>\n\n<<linked-stories-index-for-story-name>>\n\n<<file-instructions>>"
  "Template for linked stories index file.")

(defun orgn--populate-linked-stories-template (story-name story-folder)
  "Populate the linked stories index file template with data.
STORY-NAME is the name for the story, and STORY-FOLDER is its save location.
Once template is populated, it will be written to file."
  (let ((story-language-tag (orgn--get-file-property-value orgn--language-tag-property (concat (expand-file-name story-folder) orgn--folder-separator orgn--data-filename)))
        (linked-stories-file-substitutions (make-hash-table :test 'equal)))
    (when (string= "" story-language-tag)
      (setq story-language-tag "en-GB"))
    (puthash "<<mode>>" orgn--mode-identifier linked-stories-file-substitutions)
    (puthash "<<linked-stories-index-for-story-name>>"
             (orgn--replace-string-in-string (concat "<<" (orgn--fls "story-name" story-language-tag) ">>")
                                             (concat "[[file:.." orgn--folder-separator (orgn--fls "main-file" story-language-tag orgn--file-ending) "][" story-name "]]")
                                             (orgn--fls "linked-stories-index-for-story-name" story-language-tag))
             linked-stories-file-substitutions)
    (puthash "<<file-instructions>>" (orgn--fls "linked-stories-file-instructions" story-language-tag) linked-stories-file-substitutions)
    (orgn--generate-file-from-template linked-stories-file-substitutions orgn--linked-stories-template (concat story-folder orgn--folder-separator (orgn--fls "indices-folder" story-language-tag orgn--folder-separator "linked-stories-file") orgn--file-ending))))

(defun orgn--delete-linked-story-from-index (linked-story-folder &optional story-folder)
  "Remove LINKED-STORY-FOLDER and its subtree from the linked story index file.
If STORY-FOLDER is not provided, try to determine story files based on currently
open buffer."
  (let ((story-language-tag (orgn--get-file-property-value orgn--language-tag-property (concat (expand-file-name story-folder) orgn--folder-separator orgn--data-filename)))
        (linked-story-language-tag (orgn--get-file-property-value orgn--language-tag-property (concat (expand-file-name linked-story-folder) orgn--folder-separator orgn--data-filename))))
    (when (string= "" story-language-tag)
      (setq story-language-tag "en-GB"))
    (when (string= "" linked-story-language-tag)
      (setq linked-story-language-tag "en-GB"))
    (orgn--delete-org-subtrees-from-file
     (concat "[[file:" ".." orgn--folder-separator linked-story-folder (orgn--fls "main-file" linked-story-language-tag)
             orgn--file-ending "][" (orgn--story-name (expand-file-name linked-story-folder story-folder)) "]]")
     (concat story-folder orgn--folder-separator (orgn--fls "indices-folder" story-language-tag orgn--folder-separator "linked-stories-file" orgn--file-ending)))))

(defun orgn-link-to-story (linked-story-folder)
  "Add a LINKED-STORY-FOLDER to the linked story index, and associated config.
The linked story should also link back to the original story in the same way."
  (interactive (list (expand-file-name (read-directory-name (concat (orgn--ls "story-folder-to-link-to-query") " ") (file-name-directory (directory-file-name (file-name-as-directory (orgn--story-root-folder)))) nil t nil))))
  (catch 'LINK-TO-STORY-FAULT
    (let* ((story-folder (file-name-as-directory (orgn--story-root-folder)))
           (linked-story-folder (orgn--story-root-folder (expand-file-name linked-story-folder story-folder)))
           (story-folder-rel (file-name-directory (orgn--get-relative-path (concat story-folder orgn--config-filename) linked-story-folder)))
           (linked-story-folder-rel (file-name-directory (orgn--get-relative-path (concat linked-story-folder orgn--config-filename) story-folder)))
           prop-val
           prop-val-list
           linked-prop-val
           linked-prop-val-list
           linked-story-language-tag
           original-story-language-tag
           insert-point
           menu-entry-found-p)
      (setq orgn--autoref-p orgn-automatic-referencing-p)
      (setq orgn-automatic-referencing-p nil)
      ;; Temporarily add a hook to reset automatic referencing in case user aborts minibuffer.
      (add-hook 'post-command-hook 'orgn--reset-automatic-referencing)
      (if (string= story-folder linked-story-folder)
          (message (orgn--ls "chosen-story-same-as-current-story"))
        (progn
          (setq linked-story-language-tag (orgn--get-file-property-value orgn--language-tag-property (concat (expand-file-name linked-story-folder-rel story-folder) orgn--folder-separator orgn--data-filename)))
          (when (string= "" linked-story-language-tag)
            (setq linked-story-language-tag "en-GB"))
          (setq original-story-language-tag (orgn--get-file-property-value orgn--language-tag-property (concat story-folder orgn--data-filename)))
          (when (string= "" original-story-language-tag)
            (setq original-story-language-tag "en-GB"))
          ;; Add linked story to current story's config file.
          (setq prop-val (orgn--get-file-property-value orgn--linked-stories-property (concat story-folder orgn--config-filename)))
          (if (string= "" prop-val)
              (setq prop-val linked-story-folder-rel)
            (progn
              (setq prop-val-list (append
                                   (split-string prop-val (regexp-quote orgn--linked-stories-separator) t " ")
                                   (list linked-story-folder-rel)))
              (setq prop-val-list (delete-dups prop-val-list))
              (setq prop-val (string-join prop-val-list orgn--linked-stories-separator))))
          (orgn--set-file-property-value orgn--linked-stories-property prop-val (concat story-folder orgn--config-filename))
          (orgn--save-current-file)
          ;; Add current story to linked story's config file.
          (setq linked-prop-val (orgn--get-file-property-value orgn--linked-stories-property (concat linked-story-folder orgn--config-filename)))
          (if (string= "" linked-prop-val)
              (setq linked-prop-val story-folder-rel)
            (progn
              (setq linked-prop-val-list (append
                                          (split-string linked-prop-val (regexp-quote orgn--linked-stories-separator) t " ")
                                          (list story-folder-rel)))
              (setq linked-prop-val-list (delete-dups linked-prop-val-list))
              (setq linked-prop-val (string-join linked-prop-val-list orgn--linked-stories-separator))))
          (orgn--set-file-property-value orgn--linked-stories-property linked-prop-val (concat linked-story-folder orgn--config-filename))
          (orgn--save-current-file)
          ;; Create linked story files if they don't exist.
          (unless (file-exists-p (concat story-folder (orgn--fls "indices-folder" original-story-language-tag orgn--folder-separator "linked-stories-file" orgn--file-ending)))
            (orgn--populate-linked-stories-template (orgn--story-name (directory-file-name story-folder)) (directory-file-name story-folder))
            ;; Link to linked stories index from main.org
            (find-file (concat story-folder (orgn--fls "main-file" original-story-language-tag) orgn--file-ending))
            (goto-char (point-min))
            (insert "\n")
            (goto-char (point-min))
            (org-novelist-mode)
            (orgn--fold-show-all)
            (when (not (orgn--next-visible-heading 1))
              (if (and (string= (nth 4 (org-heading-components)) (orgn--story-name (directory-file-name story-folder)))
                       (= 1 (org-current-level)))
                  (if (org-goto-first-child)
                      ;; Existing entries found.
                      (progn
                        ;; Add linked stories entry if not already there.
                        (goto-char (point-min))
                        (while (and (not menu-entry-found-p)
                                    (re-search-forward (regexp-quote (format "[[file:%s][%s]]" (orgn--fls "indices-folder" original-story-language-tag orgn--folder-separator "linked-stories-file" orgn--file-ending) (orgn--fls "linked-stories-title" original-story-language-tag))) nil t))
                          (when (and (org-at-heading-p) (= 2 (org-current-level)))
                            (setq menu-entry-found-p t)))
                        (unless menu-entry-found-p
                          (goto-char (point-min))
                          (orgn--next-visible-heading 1)
                          (org-end-of-subtree)
                          (org-insert-heading-respect-content)
                          (setq insert-point (point))
                          (goto-char (point-min))
                          (orgn--delete-line)
                          (goto-char (- insert-point 1))))
                    ;; First entry.
                    (progn
                      (org-end-of-subtree)
                      (org-insert-heading-respect-content)
                      (org-demote)
                      (setq insert-point (point))
                      (goto-char (point-min))
                      (orgn--delete-line)
                      (goto-char (- insert-point 1))))
                ;; File Malformed
                (progn
                  (goto-char (point-min))
                  (orgn--delete-line)
                  (setq orgn-automatic-referencing-p orgn--autoref-p)
                  (throw 'LINK-TO-STORY-FAULT (concat (orgn--fls "file-malformed" original-story-language-tag) ": " (concat story-folder (orgn--fls "main-file" original-story-language-tag) orgn--file-ending))))))
          ;; By here, point should be at the correct location to create the new place.
          (unless menu-entry-found-p
            (save-excursion
              (insert (format "[[file:%s][%s]]" (orgn--fls "indices-folder" original-story-language-tag orgn--folder-separator "linked-stories-file" orgn--file-ending) (orgn--fls "linked-stories-title" original-story-language-tag))))
            (save-buffer))
          (setq menu-entry-found-p nil)
          ;; Create linked story files if they don't exist.
          (unless (file-exists-p (concat linked-story-folder (orgn--fls "indices-folder" linked-story-language-tag orgn--folder-separator "linked-stories-file" orgn--file-ending)))
            (orgn--populate-linked-stories-template (orgn--story-name (directory-file-name linked-story-folder)) (directory-file-name linked-story-folder))
            ;; Link to linked stories index from main.org
            (find-file (concat linked-story-folder (orgn--fls "main-file" linked-story-language-tag) orgn--file-ending))
            (goto-char (point-min))
            (insert "\n")
            (goto-char (point-min))
            (org-novelist-mode)
            (orgn--fold-show-all)
            (when (not (orgn--next-visible-heading 1))
              (if (and (string= (nth 4 (org-heading-components)) (orgn--story-name (directory-file-name linked-story-folder)))
                       (= 1 (org-current-level)))
                  (if (org-goto-first-child)
                      ;; Existing entries found.
                      (progn
                        ;; Add linked stories entry if not already there.
                        (goto-char (point-min))
                        (while (and (not menu-entry-found-p)
                                    (re-search-forward (regexp-quote (format "[[file:%s][%s]]" (orgn--fls "indices-folder" linked-story-language-tag orgn--folder-separator "linked-stories-file" orgn--file-ending) (orgn--fls "linked-stories-title" linked-story-language-tag))) nil t))
                          (when (and (org-at-heading-p) (= 2 (org-current-level)))
                            (setq menu-entry-found-p t)))
                        (unless menu-entry-found-p
                          (goto-char (point-min))
                          (orgn--next-visible-heading 1)
                          (org-end-of-subtree)
                          (org-insert-heading-respect-content)
                          (setq insert-point (point))
                          (goto-char (point-min))
                          (orgn--delete-line)
                          (goto-char (- insert-point 1))))
                    ;; First entry.
                    (progn
                      (org-end-of-subtree)
                      (org-insert-heading-respect-content)
                      (org-demote)
                      (setq insert-point (point))
                      (goto-char (point-min))
                      (orgn--delete-line)
                      (goto-char (- insert-point 1))))
                ;; File Malformed
                (progn
                  (goto-char (point-min))
                  (orgn--delete-line)
                  (setq orgn-automatic-referencing-p orgn--autoref-p)
                  (throw 'LINK-TO-STORY-FAULT (concat (orgn--fls "file-malformed" original-story-language-tag) ": " (concat linked-story-folder (orgn--fls "main-file" linked-story-language-tag) orgn--file-ending))))))
            ;; By here, point should be at the correct location to create the new place.
            (unless menu-entry-found-p
              (save-excursion
                (insert (format "[[file:%s][%s]]" (orgn--fls "indices-folder" linked-story-language-tag orgn--folder-separator "linked-stories-file" orgn--file-ending) (orgn--fls "linked-stories-title" linked-story-language-tag))))
              (save-buffer))
            (setq menu-entry-found-p nil))
          ;; Insert link to current story in the linked story index for the linked story.
          (when (file-exists-p (concat linked-story-folder (orgn--fls "indices-folder" linked-story-language-tag orgn--folder-separator "linked-stories-file" orgn--file-ending)))
            (when (file-writable-p (concat linked-story-folder (orgn--fls "indices-folder" linked-story-language-tag orgn--folder-separator "linked-stories-file" orgn--file-ending)))
              ;; Link to linked stories index from main.org
              (find-file (concat linked-story-folder (orgn--fls "indices-folder" linked-story-language-tag orgn--folder-separator "linked-stories-file" orgn--file-ending)))
              (goto-char (point-min))
              (insert "\n")
              (goto-char (point-min))
              (org-novelist-mode)
              (orgn--fold-show-all)
              (when (not (orgn--next-visible-heading 1))
                (if (and (string= (orgn--heading-last-link-headline-text) (orgn--story-name (directory-file-name linked-story-folder)))
                         (= 1 (org-current-level)))
                    (if (org-goto-first-child)
                        ;; Existing entries found.
                        (progn
                          ;; Add linked stories entry if not already there.
                          (goto-char (point-min))
                          (while (and (not menu-entry-found-p)
                                      (re-search-forward (regexp-quote (format "[[file:%s][%s]]" (concat ".." orgn--folder-separator story-folder-rel (orgn--fls "main-file" original-story-language-tag) orgn--file-ending) (orgn--story-name (directory-file-name story-folder)))) nil t))
                            (when (and (org-at-heading-p) (= 2 (org-current-level)))
                              (setq menu-entry-found-p t)))
                          (unless menu-entry-found-p
                            (goto-char (point-min))
                            (orgn--next-visible-heading 1)
                            (org-end-of-subtree)
                            (org-insert-heading-respect-content)
                            (setq insert-point (point))
                            (goto-char (point-min))
                            (orgn--delete-line)
                            (goto-char (- insert-point 1))))
                      ;; First entry.
                      (progn
                        (org-end-of-subtree)
                        (org-insert-heading-respect-content)
                        (org-demote)
                        (setq insert-point (point))
                        (goto-char (point-min))
                        (orgn--delete-line)
                        (goto-char (- insert-point 1))))
                  ;; File Malformed
                  (progn
                    (goto-char (point-min))
                    (orgn--delete-line)
                    (setq orgn-automatic-referencing-p orgn--autoref-p)
                    (throw 'LINK-TO-STORY-FAULT (concat (orgn--fls "file-malformed" original-story-language-tag) ": " (concat linked-story-folder (orgn--fls "main-file" linked-story-language-tag) orgn--file-ending))))))
              ;; By here, point should be at the correct location to create the new place.
              (unless menu-entry-found-p
                (save-excursion
                  (insert (format "[[file:%s][%s]]" (concat ".." orgn--folder-separator story-folder-rel (orgn--fls "main-file" original-story-language-tag) orgn--file-ending) (orgn--story-name (directory-file-name story-folder)))))
                (save-buffer))
              (setq menu-entry-found-p nil))
          ;; Insert link to linked story in the current story index.
          (when (file-exists-p (concat story-folder (orgn--fls "indices-folder" original-story-language-tag orgn--folder-separator "linked-stories-file" orgn--file-ending)))
            (when (file-writable-p (concat story-folder (orgn--fls "indices-folder" original-story-language-tag orgn--folder-separator "linked-stories-file" orgn--file-ending)))
              ;; Link to linked stories index from main.org
              (find-file (concat story-folder (orgn--fls "indices-folder" original-story-language-tag orgn--folder-separator "linked-stories-file" orgn--file-ending)))
              (goto-char (point-min))
              (insert "\n")
              (goto-char (point-min))
              (org-novelist-mode)
              (orgn--fold-show-all)
              (when (not (orgn--next-visible-heading 1))
                (if (and (string= (orgn--heading-last-link-headline-text) (orgn--story-name (directory-file-name story-folder)))
                         (= 1 (org-current-level)))
                    (if (org-goto-first-child)
                        ;; Existing entries found.
                        (progn
                          ;; Add linked stories entry if not already there.
                          (goto-char (point-min))
                          (while (and (not menu-entry-found-p)
                                      (re-search-forward (regexp-quote (format "[[file:%s][%s]]" (concat ".." orgn--folder-separator linked-story-folder-rel (orgn--fls "main-file" linked-story-language-tag) orgn--file-ending) (orgn--story-name (directory-file-name linked-story-folder)))) nil t))
                            (when (and (org-at-heading-p) (= 2 (org-current-level)))
                              (setq menu-entry-found-p t)))
                          (unless menu-entry-found-p
                            (goto-char (point-min))
                            (orgn--next-visible-heading 1)
                            (org-end-of-subtree)
                            (org-insert-heading-respect-content)
                            (setq insert-point (point))
                            (goto-char (point-min))
                            (orgn--delete-line)
                            (goto-char (- insert-point 1))))
                      ;; First entry.
                      (progn
                        (org-end-of-subtree)
                        (org-insert-heading-respect-content)
                        (org-demote)
                        (setq insert-point (point))
                        (goto-char (point-min))
                        (orgn--delete-line)
                        (goto-char (- insert-point 1))))
                  ;; File Malformed
                  (progn
                    (goto-char (point-min))
                    (orgn--delete-line)
                    (setq orgn-automatic-referencing-p orgn--autoref-p)
                    (throw 'LINK-TO-STORY-FAULT (concat (orgn--fls "file-malformed" original-story-language-tag) ": " (concat story-folder (orgn--fls "main-file" original-story-language-tag) orgn--file-ending))))))
              ;; By here, point should be at the correct location to create the new place.
              (unless menu-entry-found-p
                (save-excursion
                  (insert (format "[[file:%s][%s]]" (concat ".." orgn--folder-separator linked-story-folder-rel (orgn--fls "main-file" linked-story-language-tag) orgn--file-ending) (orgn--story-name (directory-file-name linked-story-folder)))))
                (save-buffer))
              (setq menu-entry-found-p nil)))))
      (setq orgn-automatic-referencing-p orgn--autoref-p)
      (when orgn-automatic-referencing-p
        (orgn-update-references story-folder))
      ;; Remove hook to reset automatic referencing since we made it to the end of the function.
      (remove-hook 'post-command-hook 'orgn--reset-automatic-referencing))))

(defun orgn-unlink-from-story ()
  "Remove a linked story from the linked story index, and associated config."
  (interactive)
  (let* ((story-folder (file-name-as-directory (orgn--story-root-folder)))
         (linked-stories-val (orgn--get-file-property-value orgn--linked-stories-property (concat story-folder orgn--config-filename)))
         linked-stories-folder-list
         linked-stories-names
         chosen-story
         curr-story-folder
         chosen-story-folder
         linked-story-language-tag
         story-language-tag)
    (setq orgn--autoref-p orgn-automatic-referencing-p)
    (setq orgn-automatic-referencing-p nil)
    ;; Temporarily add a hook to reset automatic referencing in case user aborts minibuffer.
    (add-hook 'post-command-hook 'orgn--reset-automatic-referencing)
    (if (string= "" linked-stories-val)
        (message (orgn--ls "no-linked-stories"))
      (progn
        ;; Get story to unlink.
        (setq linked-stories-folder-list (split-string linked-stories-val (regexp-quote orgn--linked-stories-separator) t " "))
        (setq linked-stories-folder-list (delete-dups linked-stories-folder-list))
        (while linked-stories-folder-list
          (setq linked-stories-names (append linked-stories-names (list (orgn--story-name (expand-file-name (pop linked-stories-folder-list) story-folder))))))
        (while (not chosen-story)
          (setq chosen-story (completing-read (concat (orgn--ls "unlink-from-which-story-query") " ")
                                              linked-stories-names)))
        ;; Remove linked story from current story's config file.
        (setq linked-stories-folder-list (split-string linked-stories-val (regexp-quote orgn--linked-stories-separator) t " "))
        (setq linked-stories-folder-list (delete-dups linked-stories-folder-list))
        (while linked-stories-folder-list
          (setq curr-story-folder (pop linked-stories-folder-list))
          (when (string= chosen-story (orgn--story-name (expand-file-name curr-story-folder story-folder)))
            (setq chosen-story-folder curr-story-folder)))
        (setq linked-stories-folder-list (split-string linked-stories-val (regexp-quote orgn--linked-stories-separator) t " "))
        (setq linked-stories-folder-list (delete-dups linked-stories-folder-list))
        (setq linked-stories-folder-list (remove chosen-story-folder linked-stories-folder-list))
        (orgn--set-file-property-value orgn--linked-stories-property (string-join linked-stories-folder-list orgn--linked-stories-separator) (concat story-folder orgn--config-filename))
        (orgn--save-current-file)
        ;; Remove current story from linked story's config file.
        (setq linked-stories-val (orgn--get-file-property-value orgn--linked-stories-property (concat (expand-file-name chosen-story-folder story-folder) orgn--config-filename)))
        (setq linked-stories-folder-list (split-string linked-stories-val (regexp-quote orgn--linked-stories-separator) t " "))
        (setq linked-stories-folder-list (delete-dups linked-stories-folder-list))
        (setq linked-stories-folder-list (remove (file-name-directory (orgn--get-relative-path (concat story-folder orgn--config-filename) (expand-file-name chosen-story-folder story-folder))) linked-stories-folder-list))
        (orgn--set-file-property-value orgn--linked-stories-property (string-join linked-stories-folder-list orgn--linked-stories-separator) (concat (expand-file-name chosen-story-folder story-folder) orgn--config-filename))
        (orgn--save-current-file)
        ;; Remvove entries from linked stories indices.
        (setq linked-story-language-tag (orgn--get-file-property-value orgn--language-tag-property (concat (expand-file-name chosen-story-folder story-folder) orgn--folder-separator orgn--data-filename)))
        (when (string= "" linked-story-language-tag)
          (setq linked-story-language-tag "en-GB"))
        (setq story-language-tag (orgn--get-file-property-value orgn--language-tag-property (concat (expand-file-name story-folder) orgn--folder-separator orgn--data-filename)))
        (when (string= "" story-language-tag)
          (setq story-language-tag "en-GB"))
        (when (file-exists-p (concat (expand-file-name chosen-story-folder story-folder) (orgn--fls "indices-folder" linked-story-language-tag orgn--folder-separator "linked-stories-file" orgn--file-ending)))
          (when (file-writable-p (concat (expand-file-name chosen-story-folder story-folder) (orgn--fls "indices-folder" linked-story-language-tag orgn--folder-separator "linked-stories-file" orgn--file-ending)))
            (orgn--delete-linked-story-from-index
             (file-name-directory (orgn--get-relative-path (concat story-folder orgn--config-filename) (orgn--story-root-folder (expand-file-name chosen-story-folder story-folder))))
             (directory-file-name (expand-file-name chosen-story-folder story-folder)))))
        (when (file-exists-p (concat story-folder (orgn--fls "indices-folder" story-language-tag orgn--folder-separator "linked-stories-file" orgn--file-ending)))
          (when (file-writable-p (concat story-folder (orgn--fls "indices-folder" story-language-tag orgn--folder-separator "linked-stories-file" orgn--file-ending)))
            (orgn--delete-linked-story-from-index chosen-story-folder (directory-file-name story-folder))
            (find-file (concat story-folder (orgn--fls "indices-folder" story-language-tag orgn--folder-separator "linked-stories-file" orgn--file-ending)))))))
    (setq orgn-automatic-referencing-p orgn--autoref-p)
    (when orgn-automatic-referencing-p
      (orgn-update-references story-folder))
    ;; Remove hook to reset automatic referencing since we made it to the end of the function.
    (remove-hook 'post-command-hook 'orgn--reset-automatic-referencing)))

(provide 'org-novelist-linked-stories)

;;; org-novelist-linked-stories.el ends here
