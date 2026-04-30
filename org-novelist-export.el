;;; org-novelist-export.el --- Export functionality for Org Novelist -*- lexical-binding: t; -*-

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

;; This module provides export-related functionality for Org Novelist,
;; separated from the main module for better maintainability and
;; on-demand loading.

;;; Code:

(eval-when-compile (require 'cl-lib))

;; We need to declare functions from the main module
(declare-function orgn--ls "org-novelist-i18n")
(declare-function orgn--fls "org-novelist-i18n")
(declare-function orgn--story-root-folder "org-novelist")
(declare-function orgn--story-name "org-novelist")
(declare-function orgn--get-file-property-value "org-novelist")
(declare-function orgn--set-file-property-value "org-novelist")
(declare-function orgn--get-file-properties "org-novelist")
(declare-function orgn--get-file-subtree "org-novelist")
(declare-function orgn--replace-string-in-string "org-novelist")
(declare-function orgn--system-safe-name "org-novelist")
(declare-function orgn--sanitize-string "org-novelist")
(declare-function orgn--generate-file-from-template "org-novelist")
(declare-function orgn--generate-string-from-template "org-novelist")
(declare-function orgn--string-to-file "org-novelist")
(declare-function orgn--map-story-pool "org-novelist")
(declare-function orgn--character-hash-table "org-novelist")
(declare-function orgn--place-hash-table "org-novelist")
(declare-function orgn--prop-hash-table "org-novelist")
(declare-function orgn--rebuild-indices "org-novelist")
(declare-function orgn--update-references "org-novelist")
(declare-function orgn--next-visible-heading "org-novelist")
(declare-function orgn--fold-show-all "org-novelist")
(declare-function orgn--get-file-subtree "org-novelist")
(declare-function orgn--heading-last-link-absolute-link-text "org-novelist")
(declare-function orgn--replace-true-headline-in-org-heading "org-novelist")
(declare-function orgn--format-time-string "org-novelist")
(declare-function orgn--save-current-file "org-novelist")
(declare-function orgn--delete-line "org-novelist")
(declare-function org-novelist-mode "org-novelist")

;; We need to declare variables from the main module
(defvar orgn--mode-identifier)
(defvar orgn--file-ending)
(defvar orgn--config-filename)
(defvar orgn--data-filename)
(defvar orgn--language-tag-property)
(defvar orgn--matter-type-property)
(defvar orgn--front-matter-value)
(defvar orgn--main-matter-value)
(defvar orgn--back-matter-value)
(defvar orgn--generate-property)
(defvar orgn--add-to-generators-property)
(defvar orgn--glossary-generator-value)
(defvar orgn--index-generator-value)
(defvar orgn--aliases-property)
(defvar orgn--index-entry-property)
(defvar orgn-automatic-referencing-p)
(defvar orgn-author)
(defvar orgn-author-email)
(defvar orgn--autoref-p)

(defconst orgn--export-org-template
  (concat
   "\#\+TITLE\: <<title>>\n"
   "\#\+AUTHOR\: <<author>>\n"
   "\#\+EMAIL\: <<email>>\n"
   "\#\+DATE\: <<date>>\n"
   "<<content>>\n")
  "The template for the exported Org file of the story.")

(defun orgn--make-export-glossary-string (story-folder &optional file-restriction)
  "Create an export glossary without header for STORY-FOLDER.
If a file in passed as FILE-RESTRICTION, restrict glossary string to terms
that appear in that file."
  (setq story-folder (orgn--story-root-folder story-folder))
  (when story-folder
    (catch 'EXPORT-GLOSSARY-STRING-FAULT
      (let* ((story-pool (orgn--map-story-pool story-folder))
             (file-characters (orgn--character-hash-table story-pool))
             (file-places (orgn--place-hash-table story-pool))
             (file-props (orgn--prop-hash-table story-pool))
             (keys (sort (append (hash-table-keys file-characters)
                                 (hash-table-keys file-places)
                                 (hash-table-keys file-props)) 'string<))
             key
             aliases
             alias
             alias-words
             title-words
             title-word
             curr-entry
             curr-desc
             entry-found
             (glossary-str ""))
        (while keys
          (setq key (pop keys))
          (setq curr-entry "")
          (setq entry-found nil)
          (when file-restriction
            (when (file-readable-p file-restriction)
              (with-temp-buffer
                (insert (orgn--get-file-subtree file-restriction (orgn--ls "content-header") t))
                (org-novelist-mode)
                (orgn--fold-show-all)
                (org-export-expand-include-keyword nil (concat story-folder / (orgn--ls "chapters-folder")))  ;; Make sure any include directives are expanded and included in the search
                (goto-char (point-min))
                (when (re-search-forward (regexp-quote (orgn--get-file-property-value "TITLE" key)) nil t)
                  (setq entry-found t))
                (setq aliases (split-string (orgn--get-file-property-value orgn--aliases-property key) (orgn--ls "aliases-separators") t " "))
                (while aliases
                  (setq alias (pop aliases))
                  (when (re-search-forward (regexp-quote alias) nil t)
                    (setq entry-found t))))))
          (when (or (not file-restriction) entry-found)  ;; Add check here for if key name/alias was found in file-restriction
            (if (file-exists-p key)
                (if (file-readable-p key)
                    (when (member orgn--glossary-generator-value (split-string (orgn--get-file-property-value orgn--add-to-generators-property key) (orgn--ls "generate-separators") t " "))
                      ;; Main name.
                      (setq title-words (split-string (orgn--get-file-property-value "TITLE" key) " " t " "))
                      (while title-words
                        (setq title-word (pop title-words))
                        (setq curr-entry (concat curr-entry "/" title-word "/"))
                        (when title-words
                          (setq curr-entry (concat curr-entry " "))))
                      (setq curr-entry (concat curr-entry " \\nbsp\\nbsp\\nbsp\\nbsp\\nbsp "))
                      ;; Aliases.
                      (setq aliases (split-string (orgn--get-file-property-value orgn--aliases-property key) (orgn--ls "aliases-separators") t " "))
                      (when aliases
                        (setq curr-entry (concat curr-entry "(" (orgn--ls "alias") ": ")))
                      (setq alias nil)
                      (while aliases
                        (setq alias (pop aliases))
                        (setq alias-words (split-string alias " " t " "))
                        (while alias-words
                          (setq alias-word (pop alias-words))
                          (setq curr-entry (concat curr-entry "/" alias-word "/"))
                          (when alias-words
                            (setq curr-entry (concat curr-entry " "))))
                        (when aliases
                          (setq curr-entry (concat curr-entry ", "))))
                      (when alias
                        (setq curr-entry (concat curr-entry ") --- ")))
                      ;; If description given, add it. Otherwise, use default for type.
                      (setq curr-desc (orgn--get-file-property-value "DESCRIPTION" key))
                      (if (not (string= "" curr-desc))
                          (setq curr-entry (concat curr-entry curr-desc))
                        (cond ((member key (hash-table-keys file-characters))
                               (setq curr-entry (concat curr-entry (orgn--ls "glossary-default-character-desc"))))
                              ((member key (hash-table-keys file-places))
                               (setq curr-entry (concat curr-entry (orgn--ls "glossary-default-place-desc"))))
                              (t
                               (setq curr-entry (concat curr-entry (orgn--ls "glossary-default-prop-desc")))))))
                  (progn
                    (setq orgn-automatic-referencing-p orgn--autoref-p)
                    (error (orgn--replace-string-in-string (concat "<<" (orgn--ls "filename") ">>") key (orgn--ls "filename-is-not-readable")))
                    (throw 'EXPORT-STORY-FAULT (orgn--replace-string-in-string (concat "<<" (orgn--ls "filename") ">>") key (orgn--ls "filename-is-not-readable")))))
              (progn
                (setq orgn-automatic-referencing-p orgn--autoref-p)
                (error (concat (orgn--ls "file-not-found") ": " key))
                (throw 'EXPORT-STORY-FAULT (concat (orgn--ls "file-not-found") ": " key))))
            (unless (string= curr-entry "")
              (setq glossary-str (concat glossary-str curr-entry "\n\n")))))
        (concat (string-trim glossary-str) "\n")))))

(defun orgn--exports-hash-table (&optional story-folder)
  "Return a hash table of export templates and output files.
This series of key/value pairs will come from the Org Novelist story's
config file.
Function will try to use story that current file is a part of, unless called
with STORY-FOLDER to override that behaviour.
The returned hash table will use template filenames as keys, and output
filenames as values."
  (if (not story-folder)
      (setq story-folder (orgn--story-root-folder))
    (setq story-folder (orgn--story-root-folder story-folder)))
  ;; If org-novelist--story-root-folder didn't throw any errors, we should be good to go.
  (let ((exports-hash (make-hash-table :test 'equal))
        beg
        current-template
        current-outfile)
    (when (file-exists-p (concat story-folder / orgn--config-filename))
      (when (file-readable-p (concat story-folder / orgn--config-filename))
        (with-temp-buffer
          (insert-file-contents (concat story-folder / orgn--config-filename))
          (goto-char (point-min))
          (insert "\n")
          (goto-char (point-min))
          (org-novelist-mode)
          (orgn--fold-show-all)  ;; Belts and braces
          (while (not (orgn--next-visible-heading 1))
            (when (string= (orgn--ls "exports-header") (nth 4 (org-heading-components)))
              (when (org-goto-first-child)
                ;; Add first thing to hash
                (setq current-template (expand-file-name (car (split-string (nth 4 (org-heading-components)) "[\]\[]+" t "file\:")) story-folder))
                (forward-line)
                (beginning-of-line)
                (setq beg (point))
                (forward-line -1)
                (org-end-of-subtree t t)
                ;; Include the end of an inlinetask
                (when (and (featurep 'org-inlinetask)
                           (looking-at-p (concat (org-inlinetask-outline-regexp) "END[ \t]*$")))
                  (end-of-line))
                (forward-line -1)
                (end-of-line)
                (setq current-outfile (expand-file-name (string-trim (buffer-substring beg (point))) story-folder))
                (puthash current-template current-outfile exports-hash)
                ;; Loop through siblings and do the same
                (while (org-goto-sibling)
                  (setq current-template (expand-file-name (car (split-string (nth 4 (org-heading-components)) "[\]\[]+" t "file\:")) story-folder))
                  (forward-line)
                  (beginning-of-line)
                  (setq beg (point))
                  (forward-line -1)
                  (org-end-of-subtree t t)
                  ;; Include the end of an inlinetask
                  (when (and (featurep 'org-inlinetask)
                             (looking-at-p (concat (org-inlinetask-outline-regexp) "END[ \t]*$")))
                    (end-of-line))
                  (forward-line -1)
                  (end-of-line)
                  (setq current-outfile (expand-file-name (string-trim (buffer-substring beg (point))) story-folder))
                  (puthash current-template current-outfile exports-hash))))))))
    exports-hash))

(defun orgn--reorder-matter-in-chapter-index (&optional story-folder)
  "Reorder the matter sections in the chapters index in an Org Novelist story.
Function will try to use story that current file is a part of, unless called
with STORY-FOLDER to override that behaviour."
  (if (not story-folder)
      (setq story-folder (orgn--story-root-folder))
    (setq story-folder (orgn--story-root-folder story-folder)))
  (let ((story-language-tag (orgn--get-file-property-value orgn--language-tag-property (concat (expand-file-name story-folder) / orgn--data-filename)))
        (fm-str "")
        (mm-str "")
        (bm-str "")
        beg)
    (when (string= "" story-language-tag)
      (setq story-language-tag "en-GB"))
    (with-temp-buffer
      (insert-file-contents (concat story-folder / (orgn--fls "indices-folder" story-language-tag) / (orgn--fls "chapters-file" story-language-tag) orgn--file-ending))
      (org-novelist-mode)
      (orgn--fold-show-all)  ;; Belts and braces
      (goto-char (point-min))
      (insert "\n")
      (goto-char (point-min))
      (while (not (orgn--next-visible-heading 1))
        (when (string= (orgn--fls "front-matter-heading" story-language-tag) (nth 4 (org-heading-components)))
          (beginning-of-line)
          (setq beg (point))
          (org-end-of-subtree t t)
          ;; Include the end of an inlinetask
          (when (and (featurep 'org-inlinetask)
                     (looking-at-p (concat (org-inlinetask-outline-regexp) "END[ \t]*$")))
            (end-of-line))
          (setq fm-str (buffer-substring beg (point)))
          (delete-region beg (point))))
      (goto-char (point-min))
      (while (not (orgn--next-visible-heading 1))
        (when (string= (orgn--fls "main-matter-heading" story-language-tag) (nth 4 (org-heading-components)))
          (beginning-of-line)
          (setq beg (point))
          (org-end-of-subtree t t)
          ;; Include the end of an inlinetask
          (when (and (featurep 'org-inlinetask)
                     (looking-at-p (concat (org-inlinetask-outline-regexp) "END[ \t]*$")))
            (end-of-line))
          (setq mm-str (buffer-substring beg (point)))
          (delete-region beg (point))))
      (goto-char (point-min))
      (while (not (orgn--next-visible-heading 1))
        (when (string= (orgn--fls "back-matter-heading" story-language-tag) (nth 4 (org-heading-components)))
          (beginning-of-line)
          (setq beg (point))
          (org-end-of-subtree t t)
          ;; Include the end of an inlinetask
          (when (and (featurep 'org-inlinetask)
                     (looking-at-p (concat (org-inlinetask-outline-regexp) "END[ \t]*$")))
            (end-of-line))
          (setq bm-str (buffer-substring beg (point)))
          (delete-region beg (point))))
      (goto-char (point-max))
      (insert fm-str)
      (insert mm-str)
      (insert bm-str)
      (goto-char (point-min))
      (orgn--delete-line)
      (orgn--string-to-file (buffer-string) (concat story-folder / (orgn--fls "indices-folder" story-language-tag) / (orgn--fls "chapters-file" story-language-tag) orgn--file-ending)))))

(defun orgn--populate-export-org-template (story-name author email date content output-file)
  "Populate the export Org file template with data.
STORY-NAME is the name for the story.
AUTHOR and EMAIL are for the story's writer. DATE is when the export was made.
CONTENT is the story content as a string.
OUTPUT-FILE is where the exported Org file will be saved.
Once template is populated, it will be written to file."
  (let ((export-org-file-substitutions (make-hash-table :test 'equal)))
    (puthash "<<title>>" story-name export-org-file-substitutions)
    (puthash "<<author>>" author export-org-file-substitutions)
    (puthash "<<email>>" email export-org-file-substitutions)
    (puthash "<<date>>" date export-org-file-substitutions)
    (puthash "<<content>>" content export-org-file-substitutions)
    (orgn--generate-file-from-template export-org-file-substitutions orgn--export-org-template output-file)))

(defun orgn-export-story ()
  "Export story to specified formats according to org-novelist-config.org.
After checking the indices are not malformed, this function will first
construct a single Org file, made up from the chapter files of the
story. The order of the chapters will be taken from the chapter index,
with matter sections correctly ordered (not user selected), and the
chapters labelled with their matter type. Chapter file properties will
be moved to property drawers in the output Org file for each chapter
heading.
Once Org file is created, go through any export settings in the story
config file and apply them to the Org file.
Once the single Org file is complete, go through any other export
templates specified in config file and run them to create all specified
export files."
  (interactive)
  (catch 'EXPORT-STORY-FAULT
    (let* ((story-folder (orgn--story-root-folder))
           (indices-folder (orgn--ls "indices-folder"))
           (exports-folder (orgn--ls "exports-folder"))
           (story-name (orgn--story-name story-folder))
           (chapter-index (concat (orgn--ls "chapters-file") orgn--file-ending))
           (fm-file-list '())
           (mm-file-list '())
           (bm-file-list '())
           curr-chap-file
           (curr-header "")
           curr-properties-list
           curr-index-properties-list
           (mutable-properties (list "TITLE" "AUTHOR" "EMAIL" "DATE"))  ;; Properties that should be overridden by config file
           curr-index-property
           (content "")
           (curr-content "")
           (curr-glossary-str "")
           exports-hash
           keys
           key
           (org-export-backends-orig nil)
           (org-export-registered-backends-orig nil)
           (org-export-with-toc-orig nil)
           (org-export-with-date-orig nil)
           (org-export-with-tags-orig nil)
           (org-export-with-email-orig nil)
           (org-export-with-latex-orig nil)
           (org-export-with-tasks-orig nil)
           (org-export-with-title-orig nil)
           (org-export-with-author-orig nil)
           (org-export-with-clocks-orig nil)
           (org-export-with-tables-orig nil)
           (org-export-with-creator-orig nil)
           (org-export-with-drawers-orig nil)
           (org-export-with-entities-orig nil)
           (org-export-with-planning-orig nil)
           (org-export-with-priority-orig nil)
           (org-export-with-emphasize-orig nil)
           (org-export-with-footnotes-orig nil)
           (org-export-with-properties-orig nil)
           (org-export-with-timestamps-orig nil)
           (org-export-with-fixed-width-orig nil)
           (org-export-with-inlinetasks-orig nil)
           (org-export-with-broken-links-orig nil)
           (org-export-with-smart-quotes-orig nil)
           (org-export-with-todo-keywords-orig nil)
           (org-export-with-archived-trees-orig nil)
           (org-export-with-section-numbers-orig nil)
           (org-export-with-special-strings-orig nil)
           (org-export-with-sub-superscripts-orig nil)
           (org-use-sub-superscripts-orig nil)
           (org-export-with-statistics-cookies-orig nil))
      (setq orgn--autoref-p orgn-automatic-referencing-p)
      (setq orgn-automatic-referencing-p nil)
      ;; Temporarily add a hook to reset automatic referencing in case user aborts minibuffer.
      (add-hook 'post-command-hook 'orgn--reset-automatic-referencing)
      ;;  Store original user-set Org export settings.
      (when (boundp 'org-export-backends)
        (setq org-export-backends-orig org-export-backends))
      (when (boundp 'org-export-registered-backends)
        (setq org-export-registered-backends-orig org-export-registered-backends))
      (when (boundp 'org-export-with-toc)
        (setq org-export-with-toc-orig org-export-with-toc))
      (when (boundp 'org-export-with-date)
        (setq org-export-with-date-orig org-export-with-date))
      (when (boundp 'org-export-with-tags)
        (setq org-export-with-tags-orig org-export-with-tags))
      (when (boundp 'org-export-with-email)
        (setq org-export-with-email-orig org-export-with-email))
      (when (boundp 'org-export-with-latex)
        (setq org-export-with-latex-orig org-export-with-latex))
      (when (boundp 'org-export-with-tasks)
        (setq org-export-with-tasks-orig org-export-with-tasks))
      (when (boundp 'org-export-with-title)
        (setq org-export-with-title-orig org-export-with-title))
      (when (boundp 'org-export-with-author)
        (setq org-export-with-author-orig org-export-with-author))
      (when (boundp 'org-export-with-clocks)
        (setq org-export-with-clocks-orig org-export-with-clocks))
      (when (boundp 'org-export-with-tables)
        (setq org-export-with-tables-orig org-export-with-tables))
      (when (boundp 'org-export-with-creator)
        (setq org-export-with-creator-orig org-export-with-creator))
      (when (boundp 'org-export-with-drawers)
        (setq org-export-with-drawers-orig org-export-with-drawers))
      (when (boundp 'org-export-with-entities)
        (setq org-export-with-entities-orig org-export-with-entities))
      (when (boundp 'org-export-with-planning)
        (setq org-export-with-planning-orig org-export-with-planning))
      (when (boundp 'org-export-with-priority)
        (setq org-export-with-priority-orig org-export-with-priority))
      (when (boundp 'org-export-with-emphasize)
        (setq org-export-with-emphasize-orig org-export-with-emphasize))
      (when (boundp 'org-export-with-footnotes)
        (setq org-export-with-footnotes-orig org-export-with-footnotes))
      (when (boundp 'org-export-with-properties)
        (setq org-export-with-properties-orig org-export-with-properties))
      (when (boundp 'org-export-with-timestamps)
        (setq org-export-with-timestamps-orig org-export-with-timestamps))
      (when (boundp 'org-export-with-fixed-width)
        (setq org-export-with-fixed-width-orig org-export-with-fixed-width))
      (when (boundp 'org-export-with-inlinetasks)
        (setq org-export-with-inlinetasks-orig org-export-with-inlinetasks))
      (when (boundp 'org-export-with-broken-links)
        (setq org-export-with-broken-links-orig org-export-with-broken-links))
      (when (boundp 'org-export-with-smart-quotes)
        (setq org-export-with-smart-quotes-orig org-export-with-smart-quotes))
      (when (boundp 'org-export-with-todo-keywords)
        (setq org-export-with-todo-keywords-orig org-export-with-todo-keywords))
      (when (boundp 'org-export-with-archived-trees)
        (setq org-export-with-archived-trees-orig org-export-with-archived-trees))
      (when (boundp 'org-export-with-section-numbers)
        (setq org-export-with-section-numbers-orig org-export-with-section-numbers))
      (when (boundp 'org-export-with-special-strings)
        (setq org-export-with-special-strings-orig org-export-with-special-strings))
      (when (boundp 'org-export-with-sub-superscripts)
        (setq org-export-with-sub-superscripts-orig org-export-with-sub-superscripts))
      (when (boundp 'org-use-sub-superscripts)
        (setq org-use-sub-superscripts-orig org-use-sub-superscripts))
      (when (boundp 'org-export-with-statistics-cookies)
        (setq org-export-with-statistics-cookies-orig org-export-with-statistics-cookies))
      (orgn--rebuild-indices story-folder)  ;; Make sure the chapter index is in good condition (this function actually checks all indices)
      (if (file-exists-p (concat story-folder / indices-folder / chapter-index))
          (if (file-readable-p (concat story-folder / indices-folder / chapter-index))
              (progn
                (find-file (concat story-folder / indices-folder / chapter-index))
                ;; If there is a front matter in chapter index, get files in order and add to front matter list
                (with-temp-buffer
                  (insert-file-contents (concat story-folder / indices-folder / chapter-index))
                  (goto-char (point-min))
                  (insert "\n")
                  (goto-char (point-min))
                  (org-novelist-mode)
                  (orgn--fold-show-all)  ;; Belts and braces
                  (while (not (orgn--next-visible-heading 1))
                    (when (string= (orgn--ls "front-matter-heading") (nth 4 (org-heading-components)))
                      ;; Found front matter, get files in order and add to list.
                      (when (org-goto-first-child)
                        (setq fm-file-list (cons (orgn--heading-last-link-absolute-link-text) fm-file-list))
                        (while (org-goto-sibling)
                          (setq fm-file-list (cons (orgn--heading-last-link-absolute-link-text) fm-file-list))))
                      (goto-char (point-max))))  ;; No need to check any more, so skip to the end go exit loop
                  (setq fm-file-list (reverse fm-file-list)))  ;; Put files back in order
                ;; If there is a main matter in chapter index, get files in order and add to main matter list
                (with-temp-buffer
                  (insert-file-contents (concat story-folder / indices-folder / chapter-index))
                  (goto-char (point-min))
                  (insert "\n")
                  (goto-char (point-min))
                  (org-novelist-mode)
                  (orgn--fold-show-all)  ;; Belts and braces
                  (while (not (orgn--next-visible-heading 1))
                    (when (string= (orgn--ls "main-matter-heading") (nth 4 (org-heading-components)))
                      ;; Found main matter, get files in order and add to list.
                      (when (org-goto-first-child)
                        (setq mm-file-list (cons (orgn--heading-last-link-absolute-link-text) mm-file-list))
                        (while (org-goto-sibling)
                          (setq mm-file-list (cons (orgn--heading-last-link-absolute-link-text) mm-file-list))))
                      (goto-char (point-max))))  ;; No need to check any more, to skip to the end go exit loop
                  (setq mm-file-list (reverse mm-file-list)))
                ;; If there is a back matter in chapter index, get files in order and add to back matter list
                (with-temp-buffer
                  (insert-file-contents (concat story-folder / indices-folder / chapter-index))
                  (goto-char (point-min))
                  (insert "\n")
                  (goto-char (point-min))
                  (org-novelist-mode)
                  (orgn--fold-show-all)  ;; Belts and braces
                  (while (not (orgn--next-visible-heading 1))
                    (when (string= (orgn--ls "back-matter-heading") (nth 4 (org-heading-components)))
                      ;; Found back matter, get files in order and add to list.
                      (when (org-goto-first-child)
                        (setq bm-file-list (cons (orgn--heading-last-link-absolute-link-text) bm-file-list))
                        (while (org-goto-sibling)
                          (setq bm-file-list (cons (orgn--heading-last-link-absolute-link-text) bm-file-list))))
                      (goto-char (point-max))))  ;; No need to check any more, to skip to the end go exit loop
                  (setq bm-file-list (reverse bm-file-list))))
            (progn
              (setq orgn-automatic-referencing-p orgn--autoref-p)
              (error (orgn--replace-string-in-string (concat "<<" (orgn--ls "filename") ">>") chapter-index (orgn--ls "filename-is-not-readable")))
              (throw 'EXPORT-STORY-FAULT (orgn--replace-string-in-string (concat "<<" (orgn--ls "filename") ">>") chapter-index (orgn--ls "filename-is-not-readable")))))
        (progn
          (setq orgn-automatic-referencing-p orgn--autoref-p)
          (error (concat (orgn--ls "file-not-found") ": " chapter-index))
          (throw 'EXPORT-STORY-FAULT (concat (orgn--ls "file-not-found") ": " chapter-index))))
      ;; Correctly ordered file lists have been made.
      ;; Make sure export backends that we need are loaded.
      (progn
        (setq org-export-registered-backends
              (cl-remove-if-not
               (lambda (backend)
                 (let ((name (org-export-backend-name backend)))
                   (or (memq name (quote (ascii html icalendar latex odt md org)))
                       (catch 'parentp
                         (dolist (b (quote (ascii html icalendar latex odt md org)))
                           (and (org-export-derived-backend-p b name)
                                (throw 'parentp t)))))))
               org-export-registered-backends))
        (let ((new-list (mapcar #'org-export-backend-name
                                org-export-registered-backends)))
          (dolist (backend (quote (ascii html icalendar latex odt md org)))
            (cond
             ((not (load (format "ox-%s" backend) t t))
              (message "Problems while trying to load export back-end `%s'"
                       backend))
             ((not (memq backend new-list)) (push backend new-list))))
          (set-default 'org-export-backends (reverse new-list))))
      (setq org-export-with-toc nil)
      (setq org-export-with-date nil)
      (setq org-export-with-tags t)
      (setq org-export-with-email nil)
      (setq org-export-with-latex t)
      (setq org-export-with-tasks t)
      (setq org-export-with-title nil)
      (setq org-export-with-author nil)
      (setq org-export-with-clocks nil)
      (setq org-export-with-tables t)
      (setq org-export-with-creator nil)
      (setq org-export-with-drawers t)
      (setq org-export-with-entities t)
      (setq org-export-with-planning t)
      (setq org-export-with-priority t)
      (setq org-export-with-emphasize t)
      (setq org-export-with-footnotes t)
      (setq org-export-with-properties t)
      (setq org-export-with-timestamps t)
      (setq org-export-with-fixed-width t)
      (setq org-export-with-inlinetasks t)
      (setq org-export-with-broken-links t)
      (setq org-export-with-smart-quotes t)
      (setq org-export-with-todo-keywords t)
      (setq org-export-with-archived-trees nil)
      (setq org-export-with-section-numbers t)
      (setq org-export-with-special-strings t)
      (setq org-export-with-sub-superscripts t)
      (setq org-use-sub-superscripts '{})
      (setq org-export-with-statistics-cookies t)
      ;; Process chapters.
      (while fm-file-list
        (setq curr-chap-file (expand-file-name (pop fm-file-list)))
        (setq curr-properties-list (assoc-delete-all "INDEX" (assoc-delete-all "TITLE" (orgn--get-file-properties curr-chap-file))))
        ;; Generate header for current chapter. TITLE property in file will override the one in the Chapter Index, but otherwise the Chapter Index line will be used, set to level 1.
        (when (file-readable-p (concat story-folder / indices-folder / chapter-index))
          (with-temp-buffer
            (insert-file-contents (concat story-folder / indices-folder / chapter-index))
            (org-novelist-mode)
            (orgn--fold-show-all)  ;; Belts and braces
            (goto-char (point-min))
            (re-search-forward (file-relative-name curr-chap-file) nil t)
            (setq curr-header (orgn--replace-true-headline-in-org-heading (orgn--get-file-property-value "TITLE" curr-chap-file) (org-heading-components) 1))
            (setq curr-index-properties-list (org-entry-properties nil 'standard))))
        (with-temp-buffer
          (org-novelist-mode)
          (orgn--fold-show-all)  ;; Belts and braces
          (if (string=  curr-header "")
              (insert "* " (orgn--get-file-property-value "TITLE" curr-chap-file) "\n")
            (insert curr-header "\n"))
          (setq curr-header "")
          ;; Chapter title setup, add contents.
          (goto-char (buffer-size))
          (insert "\n")
          (insert (orgn--get-file-subtree curr-chap-file (orgn--ls "content-header") t))
          ;; Maybe add glossary?
          (when (member orgn--glossary-generator-value (split-string (orgn--get-file-property-value orgn--generate-property curr-chap-file) (orgn--ls "generate-separators") t " "))
            (setq curr-glossary-str (orgn--make-export-glossary-string story-folder curr-chap-file))
            (unless (string= (string-chop-newline curr-glossary-str) "")
              (insert "* " (orgn--ls "glossary-header") " :no_header_preamble:no_toc_entry:plain_pagestyle:\n")
              (insert curr-glossary-str)
              (setq curr-glossary-str "")))
          ;; Maybe add index?
          (when (member orgn--index-generator-value (split-string (orgn--get-file-property-value orgn--generate-property curr-chap-file) (orgn--ls "generate-separators") t " "))
            (insert "\n#+LATEX: \\printindex"))
          (org-align-tags t)
          (setq curr-content (buffer-string)))
        (with-temp-buffer
          (insert curr-content)
          (org-novelist-mode)
          (orgn--fold-show-all)  ;; Belts and braces
          (goto-char (point-min))
          ;; If the chapter index had any properties, we should probably include them as well. Doing it here will allow file level properties to override the index properties.
          (while curr-index-properties-list
            (setq curr-index-property (pop curr-index-properties-list))
            (when (not (string= (cdr curr-index-property) "???"))
              (org-set-property (car curr-index-property) (cdr curr-index-property))))
          (org-set-property (upcase orgn--matter-type-property) (upcase orgn--front-matter-value))
          (dolist (kv curr-properties-list)
            (org-set-property (car kv) (cdr kv)))
          (setq content (concat content (buffer-substring (point-min) (buffer-size)) "\n"))))
      (while mm-file-list
        (setq curr-chap-file (pop mm-file-list))
        (setq curr-properties-list (assoc-delete-all "INDEX" (assoc-delete-all "TITLE" (orgn--get-file-properties curr-chap-file))))
        ;; Generate header for current chapter. TITLE property in file will override the one in the Chapter Index, but otherwise the Chapter Index line will be used, set to level 1.
        (when (file-readable-p (concat story-folder / indices-folder / chapter-index))
          (with-temp-buffer
            (insert-file-contents (concat story-folder / indices-folder / chapter-index))
            (org-novelist-mode)
            (orgn--fold-show-all)  ;; Belts and braces
            (goto-char (point-min))
            (re-search-forward (file-relative-name curr-chap-file) nil t)
            (setq curr-header (orgn--replace-true-headline-in-org-heading (orgn--get-file-property-value "TITLE" curr-chap-file) (org-heading-components) 1))
            (setq curr-index-properties-list (org-entry-properties nil 'standard))))
        (with-temp-buffer
          (org-novelist-mode)
          (orgn--fold-show-all)  ;; Belts and braces
          (if (string=  curr-header "")
              (insert "* " (orgn--get-file-property-value "TITLE" curr-chap-file) "\n")
            (insert curr-header "\n"))
          (setq curr-header "")
          ;; Chapter title setup, add contents.
          (goto-char (buffer-size))
          (insert "\n")
          (insert (orgn--get-file-subtree curr-chap-file (orgn--ls "content-header") t))
          ;; Maybe add glossary?
          (when (member orgn--glossary-generator-value (split-string (orgn--get-file-property-value orgn--generate-property curr-chap-file) (orgn--ls "generate-separators") t " "))
            (setq curr-glossary-str (orgn--make-export-glossary-string story-folder curr-chap-file))
            (unless (string= (string-chop-newline curr-glossary-str) "")
              (insert "* " (orgn--ls "glossary-header") " :no_header_preamble:no_toc_entry:plain_pagestyle:\n")
              (insert curr-glossary-str)
              (setq curr-glossary-str "")))
          ;; Maybe add index?
          (when (member orgn--index-generator-value (split-string (orgn--get-file-property-value orgn--generate-property curr-chap-file) (orgn--ls "generate-separators") t " "))
            (insert "\n#+LATEX: \\printindex"))
          (org-align-tags t)
          (setq curr-content (buffer-string)))
        (with-temp-buffer
          (insert curr-content)
          (org-novelist-mode)
          (orgn--fold-show-all)  ;; Belts and braces
          (goto-char (point-min))
          ;; If the chapter index had any properties, we should probably include them as well. Doing it here will allow file level properties to override the index properties.
          (while curr-index-properties-list
            (setq curr-index-property (pop curr-index-properties-list))
            (when (not (string= (cdr curr-index-property) "???"))
              (org-set-property (car curr-index-property) (cdr curr-index-property))))
          (org-set-property (upcase orgn--matter-type-property) (upcase orgn--main-matter-value))
          (dolist (kv curr-properties-list)
            (org-set-property (car kv) (cdr kv)))
          (setq content (concat content (buffer-substring (point-min) (buffer-size)) "\n"))))
      (while bm-file-list
        (setq curr-chap-file (expand-file-name (pop bm-file-list)))
        (setq curr-properties-list (assoc-delete-all "INDEX" (assoc-delete-all "TITLE" (orgn--get-file-properties curr-chap-file))))
        ;; Generate header for current chapter. TITLE property in file will override the one in the Chapter Index, but otherwise the Chapter Index line will be used, set to level 1.
        (when (file-readable-p (concat story-folder / indices-folder / chapter-index))
          (with-temp-buffer
            (insert-file-contents (concat story-folder / indices-folder / chapter-index))
            (org-novelist-mode)
            (orgn--fold-show-all)  ;; Belts and braces
            (goto-char (point-min))
            (re-search-forward (file-relative-name curr-chap-file) nil t)
            (setq curr-header (orgn--replace-true-headline-in-org-heading (orgn--get-file-property-value "TITLE" curr-chap-file) (org-heading-components) 1))
            (setq curr-index-properties-list (org-entry-properties nil 'standard))))
        (with-temp-buffer
          (org-novelist-mode)
          (orgn--fold-show-all)  ;; Belts and braces
          (if (string=  curr-header "")
              (insert "* " (orgn--get-file-property-value "TITLE" curr-chap-file) "\n")
            (insert curr-header "\n"))
          (setq curr-header "")
          ;; Chapter title setup, add contents.
          (goto-char (buffer-size))
          (insert "\n")
          (insert (orgn--get-file-subtree curr-chap-file (orgn--ls "content-header") t))
          ;; Maybe add glossary?
          (when (member orgn--glossary-generator-value (split-string (orgn--get-file-property-value orgn--generate-property curr-chap-file) (orgn--ls "generate-separators") t " "))
            (setq curr-glossary-str (orgn--make-export-glossary-string story-folder curr-chap-file))
            (unless (string= (string-chop-newline curr-glossary-str) "")
              (insert "* " (orgn--ls "glossary-header") " :no_header_preamble:no_toc_entry:plain_pagestyle:\n")
              (insert curr-glossary-str)
              (setq curr-glossary-str "")))
          ;; Maybe add index?
          (when (member orgn--index-generator-value (split-string (orgn--get-file-property-value orgn--generate-property curr-chap-file) (orgn--ls "generate-separators") t " "))
            (insert "\n#+LATEX: \\printindex"))
          (org-align-tags t)
          (setq curr-content (buffer-string)))
        (with-temp-buffer
          (insert curr-content)
          (org-novelist-mode)
          (orgn--fold-show-all)  ;; Belts and braces
          (goto-char (point-min))
          ;; If the chapter index had any properties, we should probably include them as well. Doing it here will allow file level properties to override the index properties.
          (while curr-index-properties-list
            (setq curr-index-property (pop curr-index-properties-list))
            (when (not (string= (cdr curr-index-property) "???"))
              (org-set-property (car curr-index-property) (cdr curr-index-property))))
          (org-set-property (upcase orgn--matter-type-property) (upcase orgn--back-matter-value))
          (dolist (kv curr-properties-list)
            (org-set-property (car kv) (cdr kv)))
          (setq content (concat content (buffer-substring (point-min) (buffer-size)) "\n"))))
      ;; Make sure export backends are reset to user-set values.
      (progn
        (setq org-export-registered-backends org-export-registered-backends-orig)
        (let ((new-list (mapcar #'org-export-backend-name
                                org-export-registered-backends)))
          (dolist (backend org-export-backends-orig)
            (cond
             ((not (load (format "ox-%s" backend) t t))
              (message "Problems while trying to load export back-end `%s'"
                       backend))
             ((not (memq backend new-list)) (push backend new-list))))
          (set-default 'org-export-backends (reverse new-list))))
      (setq org-export-with-toc org-export-with-toc-orig)
      (setq org-export-with-date org-export-with-date-orig)
      (setq org-export-with-tags org-export-with-tags-orig)
      (setq org-export-with-email org-export-with-email-orig)
      (setq org-export-with-latex org-export-with-latex-orig)
      (setq org-export-with-tasks org-export-with-tasks-orig)
      (setq org-export-with-title org-export-with-title-orig)
      (setq org-export-with-author org-export-with-author-orig)
      (setq org-export-with-clocks org-export-with-clocks-orig)
      (setq org-export-with-tables org-export-with-tables-orig)
      (setq org-export-with-creator org-export-with-creator-orig)
      (setq org-export-with-drawers org-export-with-drawers-orig)
      (setq org-export-with-entities org-export-with-entities-orig)
      (setq org-export-with-planning org-export-with-planning-orig)
      (setq org-export-with-priority org-export-with-priority-orig)
      (setq org-export-with-emphasize org-export-with-emphasize-orig)
      (setq org-export-with-footnotes org-export-with-footnotes-orig)
      (setq org-export-with-properties org-export-with-properties-orig)
      (setq org-export-with-timestamps org-export-with-timestamps-orig)
      (setq org-export-with-fixed-width org-export-with-fixed-width-orig)
      (setq org-export-with-inlinetasks org-export-with-inlinetasks-orig)
      (setq org-export-with-broken-links org-export-with-broken-links-orig)
      (setq org-export-with-smart-quotes org-export-with-smart-quotes-orig)
      (setq org-export-with-todo-keywords org-export-with-todo-keywords-orig)
      (setq org-export-with-archived-trees org-export-with-archived-trees-orig)
      (setq org-export-with-section-numbers org-export-with-section-numbers-orig)
      (setq org-export-with-special-strings org-export-with-special-strings-orig)
      (setq org-export-with-sub-superscripts org-export-with-sub-superscripts-orig)
      (setq org-use-sub-superscripts org-use-sub-superscripts-orig)
      (setq org-export-with-statistics-cookies org-export-with-statistics-cookies-orig)
      ;; Generate Org export file.
      (orgn--populate-export-org-template
       story-name
       orgn-author
       orgn-author-email
       (orgn--format-time-string "[%Y-%m-%d %a %H:%M]")
       (string-chop-newline content)
       (concat story-folder / exports-folder / (orgn--system-safe-name story-name) orgn--file-ending))
      ;; Expand include directives in exported file.
      (when (file-exists-p (concat story-folder / exports-folder / (orgn--system-safe-name story-name) orgn--file-ending))
        (when (file-writable-p (concat story-folder / exports-folder / (orgn--system-safe-name story-name) orgn--file-ending))
          (find-file (concat story-folder / exports-folder / (orgn--system-safe-name story-name) orgn--file-ending))
          (goto-char (point-min))
          (org-export-expand-include-keyword nil (concat story-folder / (orgn--ls "chapters-folder")))  ;; Make sure any include directives are expanded and included in the exported Org file
          (orgn--save-current-file)))
      ;; Although Org export file is made, the file level properties may need to be overridden by the config file.
      ;; Find all properties in config file, then go through each and add/overwrite what is in Org export file.
      ;; Save the results.
      (when (file-exists-p (concat story-folder / orgn--config-filename))
        (setq curr-properties-list (orgn--get-file-properties (concat story-folder / orgn--config-filename)))
        (dolist (kv curr-properties-list)
          (let ((no-overwrite nil))
            (unless (member (upcase (car kv)) mutable-properties)
              (setq no-overwrite t))
            (orgn--set-file-property-value (car kv)
                                           (cdr kv)
                                           (concat story-folder / exports-folder / (orgn--system-safe-name story-name) orgn--file-ending)
                                           no-overwrite)))
        ;; Make sure new properties have been saved to output file.
        (when (file-exists-p (concat story-folder / exports-folder / (orgn--system-safe-name story-name) orgn--file-ending))
          (when (file-writable-p (concat story-folder / exports-folder / (orgn--system-safe-name story-name) orgn--file-ending))
            (find-file (concat story-folder / exports-folder / (orgn--system-safe-name story-name) orgn--file-ending))
            (orgn--save-current-file)))
        ;; Check if any generators are set and act accordingly.
        ;; Get list of notes names to be included in glossary, then add to end of file.
        ;; This must be run before adding index properties to export file.
        (when (member orgn--glossary-generator-value (split-string (orgn--get-file-property-value orgn--generate-property (concat story-folder / orgn--config-filename)) (orgn--ls "generate-separators") t " "))
          (when (file-exists-p (concat story-folder / exports-folder / (orgn--system-safe-name story-name) orgn--file-ending))
            (when (file-writable-p (concat story-folder / exports-folder / (orgn--system-safe-name story-name) orgn--file-ending))
              (let ((glossary-string ""))
                (find-file (concat story-folder / exports-folder / (orgn--system-safe-name story-name) orgn--file-ending))
                (setq glossary-string (orgn--make-export-glossary-string story-folder))
                (unless (string= "" (string-chop-newline glossary-string))
                  (goto-char (point-max))
                  (insert (concat "* " (orgn--ls "glossary-header") "\n"
                                  ":PROPERTIES:\n"
                                  ":" orgn--matter-type-property ": " orgn--back-matter-value "\n"
                                  ":END:\n"))
                  (insert glossary-string)
                  (orgn--save-current-file))))))  ;; This is currently unchecked for when user enters an invalid filename. As such, it could result in an error that will not allow orgn-automatic-referencing-p to be reset. This is saving the file opened by the various calls to `orgn--set-file-property-value'
        ;; Get list of notes names to be included in index, then add to file properties list here.
        (let* ((story-pool (orgn--map-story-pool story-folder))
               (file-characters (orgn--character-hash-table story-pool))
               (file-places (orgn--place-hash-table story-pool))
               (file-props (orgn--prop-hash-table story-pool))
               (keys (append (hash-table-keys file-characters)
                             (hash-table-keys file-places)
                             (hash-table-keys file-props)))
               key
               aliases
               alias)
          (while keys
            (setq key (pop keys))
            (if (file-exists-p key)
                (if (file-readable-p key)
                    (when (member orgn--index-generator-value (split-string (orgn--get-file-property-value orgn--add-to-generators-property key) (orgn--ls "generate-separators") t " "))
                      ;; Add main name.
                      (orgn--set-file-property-value orgn--index-entry-property
                                                     (orgn--get-file-property-value "TITLE" key)
                                                     (concat story-folder / exports-folder / (orgn--system-safe-name story-name) orgn--file-ending) t)
                      ;; Add aliases.
                      (setq aliases (split-string (orgn--get-file-property-value orgn--aliases-property key) (orgn--ls "aliases-separators") t " "))
                      (while aliases
                        (setq alias (pop aliases))
                        (orgn--set-file-property-value orgn--index-entry-property
                                                       (concat (orgn--get-file-property-value "TITLE" key) "!" alias)
                                                       (concat story-folder / exports-folder / (orgn--system-safe-name story-name) orgn--file-ending) t)))
                  (progn
                    (setq orgn-automatic-referencing-p orgn--autoref-p)
                    (error (orgn--replace-string-in-string (concat "<<" (orgn--ls "filename") ">>") key (orgn--ls "filename-is-not-readable")))
                    (throw 'EXPORT-STORY-FAULT (orgn--replace-string-in-string (concat "<<" (orgn--ls "filename") ">>") key (orgn--ls "filename-is-not-readable")))))
              (progn
                (setq orgn-automatic-referencing-p orgn--autoref-p)
                (error (concat (orgn--ls "file-not-found") ": " key))
                (throw 'EXPORT-STORY-FAULT (concat (orgn--ls "file-not-found") ": " key))))))
        ;; If export file contains any printindex commands, or has an index generator included, then made sure to include the LaTeX header for makeindex.
        (when (member orgn--index-generator-value (split-string (orgn--get-file-property-value orgn--generate-property (concat story-folder / orgn--config-filename)) (orgn--ls "generate-separators") t " "))
          (when (file-exists-p (concat story-folder / exports-folder / (orgn--system-safe-name story-name) orgn--file-ending))
            (when (file-writable-p (concat story-folder / exports-folder / (orgn--system-safe-name story-name) orgn--file-ending))
              (find-file (concat story-folder / exports-folder / (orgn--system-safe-name story-name) orgn--file-ending))
              (goto-char (point-min))
              (when (or (member orgn--index-generator-value (split-string (orgn--get-file-property-value orgn--generate-property (concat story-folder / orgn--config-filename)) (orgn--ls "generate-separators") t " "))
                        (re-search-forward "#\\+latex: \\\\printindex" nil t))
                (orgn--set-file-property-value "LATEX_HEADER" "\\makeindex" (concat story-folder / exports-folder / (orgn--system-safe-name story-name) orgn--file-ending) t)
                (orgn--set-file-property-value "LATEX_HEADER" "\\usepackage{makeindex}" (concat story-folder / exports-folder / (orgn--system-safe-name story-name) orgn--file-ending) t))
              (orgn--save-current-file)))))
      ;; By this point, we should have the Org file correctly exported.
      ;; Run through the export templates in the config file.
      (setq exports-hash (orgn--exports-hash-table story-folder))
      (setq keys (hash-table-keys exports-hash))
      (while keys
        (setq key (pop keys))
        (load-file (expand-file-name (gethash key exports-hash)))
        (declare-function org-novelist--export-template (concat "ext:" (gethash key exports-hash)) (org-input-file output-file))
        (org-novelist--export-template (concat story-folder / exports-folder / (orgn--system-safe-name story-name) orgn--file-ending) key))
      ;; Open exported Org file.
      (find-file (concat story-folder / exports-folder / (orgn--system-safe-name story-name) orgn--file-ending))
      (setq orgn-automatic-referencing-p orgn--autoref-p)
      (when orgn-automatic-referencing-p
        (orgn-update-references story-folder))
      ;; Remove hook to reset automatic referencing since we made it to the end of the function.
      (remove-hook 'post-command-hook 'orgn--reset-automatic-referencing)))))

(provide 'org-novelist-export)

;;; org-novelist-export.el ends here
