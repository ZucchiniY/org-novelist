;;; org-novelist-i18n.el --- Internationalization via JSON files for Org Novelist -*- lexical-binding: t; -*-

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

;; This module provides a simplified internationalization system for Org Novelist.
;; Translations are stored in JSON files under the i18n/ directory.
;; Each language has its own JSON file named after its language tag (e.g., en-GB.json).
;;
;; This maintains backward compatibility with the old API while providing a better
;; way to manage translations.

;;; Code:

(require 'json)

;; Declare variables used from org-novelist
(defvar orgn-language-tag)

(defvar orgn--i18n-table (make-hash-table :test 'equal)
  "Hash table storing all language strings.
Structure: (lang . (key . value))")

(defvar orgn--i18n-loaded-languages nil
  "List of languages that have been loaded.")

(defvar orgn--i18n-dir nil
  "Directory where language JSON files are stored.
Set automatically when the module is loaded.")

(defun orgn--i18n-init ()
  "Initialize the i18n system by setting up the directory path."
  (setq orgn--i18n-dir
        (expand-file-name "i18n"
                         (file-name-directory
                          (or load-file-name
                              buffer-file-name)))))

(orgn--i18n-init)

(defun orgn--i18n-load-language (lang)
  "Load language LANG from JSON file.
Returns t if successful, nil otherwise."
  (let ((json-file (expand-file-name (format "%s.json" lang) orgn--i18n-dir)))
    (when (file-readable-p json-file)
      (condition-case err
          (let* ((json-object-type 'hash-table)
                 (json-array-type 'list)
                 (json-key-type 'string)
                 (data (json-read-file json-file))
                 (strings (gethash "strings" data)))
            (when strings
              (puthash lang strings orgn--i18n-table)
              (add-to-list 'orgn--i18n-loaded-languages lang t)
              t))
        (error
         (message "Error loading i18n file %s: %s" json-file err)
         nil)))))

(defun orgn--i18n-ensure-loaded (lang)
  "Ensure language LANG is loaded."
  (unless (member lang orgn--i18n-loaded-languages)
    (orgn--i18n-load-language lang)))

(defun orgn--i18n-get (key &optional lang default-language)
  "Get translation for KEY in LANG (defaults to `orgn-language-tag').
Falls back to DEFAULT-LANGUAGE (defaults to \"en-GB\") if translation not
found in requested language. Falls back to KEY itself if no translation found."
  (let* ((default-lang (or default-language "en-GB"))
         (requested-lang (or lang orgn-language-tag default-lang))
         (fallback-lang (if (string= requested-lang default-lang) "en-GB" default-lang)))
    (orgn--i18n-ensure-loaded default-lang)
    (unless (string= requested-lang default-lang)
      (orgn--i18n-ensure-loaded requested-lang))
    (let* ((requested-table (gethash requested-lang orgn--i18n-table))
           (fallback-table (gethash fallback-lang orgn--i18n-table))
           (key-str (cond ((stringp key) key)
                         (t (symbol-name key)))))
      (cond
       ((and requested-table (gethash key-str requested-table))
        (gethash key-str requested-table))
       ((and fallback-table (gethash key-str fallback-table))
        (gethash key-str fallback-table))
       (t key-str)))))

(defalias 'orgn--t 'orgn--i18n-get)

(defun orgn--i18n-concat (&rest keys)
  "Concatenate translations for KEYS."
  (mapconcat #'orgn--i18n-get keys ""))

(defun orgn--i18n-format (key &rest args)
  "Format translation for KEY with ARGS."
  (apply #'format (orgn--i18n-get key) args))

(defun orgn--i18n-set-language (lang)
  "Set current language to LANG and notify user."
  (orgn--i18n-ensure-loaded lang)
  (setq orgn-language-tag lang)
  (message (orgn--i18n-format "language-set-to-language-tag")))

(defun orgn--i18n-list-available-languages ()
  "List all available language files in the i18n directory."
  (let ((files (directory-files orgn--i18n-dir nil "\\.json$")))
    (mapcar (lambda (f) (replace-regexp-in-string "\\.json$" "" f)) files)))

(defun orgn--i18n-reload-all ()
  "Reload all language files."
  (setq orgn--i18n-loaded-languages nil)
  (clrhash orgn--i18n-table)
  (orgn--i18n-load-language "en-GB")
  (when (and orgn-language-tag (not (string= orgn-language-tag "en-GB")))
    (orgn--i18n-load-language orgn-language-tag)))

(defun orgn--i18n-get-all-keys (&optional lang)
  "Get all translation keys for LANG (defaults to \"en-GB\")."
  (let* ((lang (or lang "en-GB"))
         (lang-table (progn
                       (orgn--i18n-ensure-loaded lang)
                       (gethash lang orgn--i18n-table))))
    (when lang-table
      (hash-table-keys lang-table))))

(defun orgn--i18n-validate-language (lang)
  "Validate that LANG has all required keys (compared to \"en-GB\").
Returns list of missing keys, or nil if complete."
  (orgn--i18n-ensure-loaded "en-GB")
  (orgn--i18n-ensure-loaded lang)
  (let ((en-keys (orgn--i18n-get-all-keys "en-GB"))
        (lang-keys (orgn--i18n-get-all-keys lang))
        missing)
    (dolist (key en-keys)
      (unless (member key lang-keys)
        (push key missing)))
    missing))

;; Compatibility wrappers for old API
(defun orgn--localise-string (str-name &rest str-list)
  "Return the local language version of STR-NAME.
More strings can be included with STR-LIST, and the results will be concatenated.
This is a compatibility wrapper around the new i18n system."
  (let ((result (orgn--i18n-get str-name)))
    (if str-list
        (concat result (apply #'orgn--localise-string str-list))
      result)))

(defalias 'orgn--ls 'orgn--localise-string)

(defun orgn--force-localise-string (str-name forced-lang-code &rest str-list)
  "Return the language version of STR-NAME for FORCED-LANG-CODE.
More strings can be included with STR-LIST, and the results will be concatenated.
This is a compatibility wrapper around the new i18n system."
  (let ((result (orgn--i18n-get str-name forced-lang-code)))
    (if str-list
        (concat result (apply #'orgn--force-localise-string forced-lang-code (car str-list) (cdr str-list)))
      result)))

(defalias 'orgn--fls 'orgn--force-localise-string)

(provide 'org-novelist-i18n)

;;; org-novelist-i18n.el ends here
