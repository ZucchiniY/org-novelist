# Org Novelist Code Wiki

## 项目概述

Org Novelist 是一个基于 Emacs Org mode 的小说写作系统，提供以下核心功能：
- 创建和管理小说项目的文件结构
- 管理角色、地点、道具的笔记文件
- 章节管理和自动引用更新
- 多语言支持（通过语言包）
- 导出功能（支持多种格式）

## 项目架构

```
org-novelist/
├── org-novelist.el                    # 主模块（约 4600 行）
├── language-packs/
│   ├── org-novelist-language-pack-en-us.el  # 美式英语语言包
│   └── org-novelist-language-pack-de-de.el  # 德语语言包
├── README.md                          # 用户文档
└── CODE_WIKI.md                       # 本文档
```

## 模块职责

### 1. 核心模块 (org-novelist.el)

#### 1.1 全局变量与常量 (行 63-99)

| 变量/常量 | 类型 | 说明 |
|-----------|------|------|
| `orgn--autoref-p` | 变量 | 自动引用状态临时存储 |
| `orgn--lang-tag` | 变量 | 原始语言标签存储 |
| `orgn--config-filename` | 常量 | 配置文件名 "org-novelist-config.org" |
| `orgn--data-filename` | 常量 | 数据文件名 "org-novelist-data.org" |
| `orgn--file-ending` | 常量 | 文件扩展名 ".org" |
| `orgn--mode-identifier` | 常量 | 模式标识符 |

#### 1.2 辅助宏与函数 (行 100-310) - 重构与通用系统

**新增的重构辅助工具：**

| 宏/函数 | 说明 |
|---------|------|
| `orgn--with-autoref-suspended` | 宏：临时挂起自动引用管理，确保执行完毕后恢复 |
| `orgn--get-story-language` | 函数：获取故事语言标签，默认返回 "en-GB" |
| `orgn--with-readable-file` | 宏：检查文件存在性和可读性，自动处理错误 |
| `orgn--process-matter-files` | 函数：统一处理 front/main/back matter 文件 |
| `orgn--object-configs` | 常量：对象配置表，定义 character/place/prop 的参数 |
| `orgn--get-object-config` | 函数：获取指定对象类型的配置 |
| `orgn--with-object-config` | 宏：绑定配置并执行代码 |
| `orgn--new-generic-object` | 函数：通用对象创建函数 |
| `orgn--destroy-generic-object` | 函数：通用对象删除函数 |
| `orgn--rename-generic-object` | 函数：通用对象重命名函数 |

#### 1.3 通用对象系统

**设计思想**：通过配置驱动的方式，消除了 character/place/prop 三种对象类型的重复代码。

**配置表结构**：
```elisp
(defconst orgn--object-configs
  '((character . ((:name-key . "character-name-query")
                  (:new-name-key . "new-character-name-query")
                  (:file-key . "character-file-prefix")
                  (:folder-key . "notes-folder")
                  (:index-key . "characters-file")
                  (:no-objects-key . "no-characters-found")))
    (place . (...))
    (prop . (...))))
```

**优势**：
- 消除了 ~250+ 行重复代码
- 易于扩展新对象类型
- 所有对象类型行为一致
- 公共 API 完全不变

#### 1.4 语言本地化系统 (行 311-672)

**核心函数：**

- `orgn--localise-string` (别名 `orgn--ls`): 获取本地化字符串
- `orgn--force-localise-string` (别名 `orgn--fls`): 强制使用指定语言获取字符串
- `orgn--localise-function` (别名 `orgn--lf`): 获取本地化函数

**语言包加载机制：**
1. 检查故事文件夹中的语言标签
2. 尝试加载对应的语言包文件
3. 回退到默认语言 (en-GB)

#### 1.5 字符串处理函数 (行 727-826)

| 函数 | 说明 |
|------|------|
| `orgn--replace-string-in-string` | 替换字符串中的子串 |
| `orgn--remove-chars` | 移除指定字符 |
| `orgn--replace-chars` | 替换指定字符 |
| `orgn--camelise` | 转换为驼峰命名 |
| `orgn--system-safe-name` | 转换为系统安全文件名 |
| `orgn--sanitize-string` | 清理字符串中的特殊字符 |

#### 1.6 文件操作函数 (行 828-1109)

| 函数 | 说明 |
|------|------|
| `orgn--string-to-file` | 将字符串写入文件 |
| `orgn--get-relative-path` | 获取相对路径 |
| `orgn--generate-file-from-template` | 从模板生成文件 |
| `orgn--story-root-folder` | 获取故事根目录 |
| `orgn--story-name` | 获取故事名称 |
| `orgn--set-story-name` | 设置故事名称 |

#### 1.7 CRUD 操作函数 (行 1110-2070)

**章节管理：**
- `orgn--make-chapter-at-index-point`
- `orgn--delete-chapter-from-index`
- `orgn--delete-chapter-files-for`
- `orgn--rename-chapter-in-index`
- `orgn--rename-chapter-files-for`

**角色/道具/地点管理：**
- `orgn--make-character-at-index-point`
- `orgn--make-prop-at-index-point`
- `orgn--make-place-at-index-point`
- 对应的 delete 和 rename 函数

**通用对象操作（新增）：**
- `orgn--new-generic-object`: 通用对象创建
- `orgn--destroy-generic-object`: 通用对象删除
- `orgn--rename-generic-object`: 通用对象重命名
- 所有具体的对象函数现在都只是调用这些通用函数

#### 1.8 引用与词汇表管理 (行 1110-2161)

| 函数 | 说明 |
|------|------|
| `orgn--make-glossary-string` | 生成词汇表字符串 |
| `orgn--make-export-glossary-string` | 生成导出词汇表 |
| `orgn--make-file-chapter-references-string` | 生成章节引用 |
| `orgn--update-glossaries` | 更新所有词汇表 |
| `orgn--update-object-references` | 更新对象引用 |

#### 1.9 索引管理 (行 2162-2387)

| 函数 | 说明 |
|------|------|
| `orgn--rebuild-objects-index` | 重建对象索引 |
| `orgn--rebuild-chapters-index` | 重建章节索引 |
| `orgn--rebuild-indices` | 重建所有索引 |

#### 1.10 导出功能 (行 2388-4573)

| 函数 | 说明 |
|------|------|
| `orgn--exports-hash-table` | 获取导出配置哈希表 |
| `orgn--reorder-matter-in-chapter-index` | 重排章节索引中的 Matter 顺序 |
| `orgn-export-story` | 导出故事 |

#### 1.11 用户交互函数 (行 3077-4573)

| 函数 | 说明 |
|------|------|
| `orgn-new-story` | 创建新故事 |
| `orgn-new-chapter` | 创建新章节 |
| `orgn-destroy-chapter` | 删除章节 |
| `orgn-rename-chapter` | 重命名章节 |
| `orgn-new-character` | 创建角色 |
| `orgn-destroy-character` | 删除角色 |
| `orgn-rename-character` | 重命名角色 |
| `orgn-new-prop` | 创建道具 |
| `orgn-destroy-prop` | 删除道具 |
| `orgn-rename-prop` | 重命名道具 |
| `orgn-new-place` | 创建地点 |
| `orgn-destroy-place` | 删除地点 |
| `orgn-rename-place` | 重命名地点 |
| `orgn-update-references` | 更新引用 |
| `orgn-rename-story` | 重命名故事 |
| `orgn-export-story` | 导出故事 |
| `orgn-link-to-story` | 链接到其他故事 |

### 2. 语言包模块

每个语言包定义以下内容：

1. **字符串常量**：所有用户界面文本的翻译
2. **国际化函数**：
   - `orgn--system-safe-name-{LANG}`: 语言特定的文件名转换
   - `orgn--camelise-{LANG}`: 语言特定的驼峰命名转换

## 依赖关系

```
org-novelist.el
    ├── org (Org mode 核心功能)
    ├── ox (Org 导出框架)
    └── language-packs/* (可选语言包)
```

## 项目运行方式

### 安装

1. **简单安装**：
   ```elisp
   (load "~/path/to/org-novelist.el")
   ```

2. **use-package 安装**：
   ```elisp
   (use-package org-novelist
     :ensure nil
     :load-path "~/path/to/"
     :custom
     (org-novelist-author "Author Name")
     (org-novelist-author-email "email@example.com"))
   ```

### 主要命令

| 命令 | 功能 |
|------|------|
| `M-x org-novelist-new-story` | 创建新故事 |
| `M-x org-novelist-new-chapter` | 添加章节 |
| `M-x org-novelist-new-character` | 添加角色 |
| `M-x org-novelist-update-references` | 更新引用 |
| `M-x org-novelist-export-story` | 导出故事 |

## 文件结构

每个故事项目包含以下结构：

```
StoryName/
├── main.org                    # 主入口文件
├── org-novelist-config.org     # 配置文件
├── org-novelist-data.org       # 数据文件
├── Notes/
│   ├── notes.org               # 一般笔记
│   ├── research.org            # 研究笔记
│   ├── character-*.org         # 角色笔记
│   ├── place-*.org             # 地点笔记
│   ├── prop-*.org              # 道具笔记
│   └── chapter-*-notes.org     # 章节笔记
├── Indices/
│   ├── characters.org          # 角色索引
│   ├── places.org              # 地点索引
│   ├── props.org               # 道具索引
│   ├── chapters.org            # 章节索引
│   └── linked-stories.org      # 链接故事索引
├── Chapters/
│   └── chapter-*.org           # 章节文件
└── Exports/
    └── *.org                   # 导出文件
```

## 代码重构记录

### 已修复的问题

#### 1. eval 的过度使用

**问题**：原代码中多处使用 `(eval ...)` 返回值，这是不必要的，且可能导致意外行为。

**修复**：
- `orgn--localise-string`: 使用 `symbol-value` 替代 `eval`
- `orgn--force-localise-string`: 使用 `symbol-value` 替代 `eval`
- `orgn--make-export-glossary-string`: 直接返回字符串
- `orgn--make-file-chapter-references-string`: 直接返回字符串
- `orgn--object-hash-table`: 直接返回哈希表
- `orgn--exports-hash-table`: 直接返回哈希表
- `orgn--story-root-folder`: 直接返回 `nil`

#### 2. orgn--story-root-folder 中的 Bug

**问题**：原代码在遍历父目录时使用了错误的变量：
```elisp
(when (string= current-folder (setq current-folder (expand-file-name (concat folder / ".." ))))
```
这里使用 `folder` 而不是 `current-folder`，可能导致无限循环或错误的目录检测。

**修复**：
```elisp
(let ((parent-folder (expand-file-name (concat current-folder / ".."))))
  (when (string= current-folder parent-folder)
    ;; 错误处理)
  (setq current-folder parent-folder))
```

#### 3. 语言标签获取重复

**问题**：多处出现以下重复模式：
```elisp
(setq story-language-tag (orgn--get-file-property-value orgn--language-tag-property ...))
(when (string= "" story-language-tag)
  (setq story-language-tag "en-GB"))
```

**修复**：新增 `orgn--get-story-language` 函数统一处理：
```elisp
(defun orgn--get-story-language (&optional story-folder)
  "Get the language tag for STORY-FOLDER."
  (let ((lang-tag (orgn--get-file-property-value
                   orgn--language-tag-property
                   (concat (expand-file-name (or story-folder (orgn--story-root-folder)))
                           / orgn--data-filename))))
    (if (string= "" lang-tag) "en-GB" lang-tag)))
```

#### 4. 自动引用管理样板重复

**问题**：多个函数中重复以下模式：
```elisp
(setq orgn--autoref-p orgn-automatic-referencing-p)
(setq orgn-automatic-referencing-p nil)
(add-hook 'post-command-hook 'orgn--reset-automatic-referencing)
;; ... 操作 ...
(setq orgn-automatic-referencing-p orgn--autoref-p)
(remove-hook 'post-command-hook 'orgn--reset-automatic-referencing)
```

**修复**：新增 `orgn--with-autoref-suspended` 宏：
```elisp
(defmacro orgn--with-autoref-suspended (&rest body)
  "Execute BODY with automatic referencing temporarily suspended."
  (declare (indent 0) (debug t))
  `(let ((orgn--autoref-p orgn-automatic-referencing-p))
     (setq orgn-automatic-referencing-p nil)
     (add-hook 'post-command-hook 'orgn--reset-automatic-referencing)
     (unwind-protect
         (progn ,@body)
       (setq orgn-automatic-referencing-p orgn--autoref-p)
       (remove-hook 'post-command-hook 'orgn--reset-automatic-referencing))))
```

#### 5. 文件存在性/可读性检查重复

**问题**：多处出现重复的文件检查代码。

**修复**：新增 `orgn--with-readable-file` 宏：
```elisp
(defmacro orgn--with-readable-file (file &rest body)
  "Execute BODY if FILE exists and is readable."
  (declare (indent 1) (debug t))
  `(if (file-exists-p ,file)
       (if (file-readable-p ,file)
           (progn ,@body)
         (error ...))
     (error ...)))
```

#### 6. 导出函数中三段 Matter 处理的重复

**问题**：`orgn-export-story` 中 front-matter、main-matter、back-matter 处理代码几乎完全相同。

**修复**：新增 `orgn--process-matter-files` 函数统一处理三种 matter 类型的文件。

#### 7. 对象操作重复代码优化（最新优化！）

**问题**：character/prop/place 三种对象的 CRUD 操作代码几乎完全一致，导致 ~250+ 行重复代码。

**修复**：

1. **配置驱动的对象系统**
   - 新增 `orgn--object-configs` 配置表
   - 新增 `orgn--with-object-config` 宏

2. **通用操作函数**
   - `orgn--new-generic-object`: 通用对象创建
   - `orgn--destroy-generic-object`: 通用对象删除
   - `orgn--rename-generic-object`: 通用对象重命名

3. **简化的 API 函数**
   ```elisp
   (defun orgn-new-character (character-name)
     (interactive (list (read-string (concat (orgn--ls "character-name-query") " ")))
     (orgn--new-generic-object 'character character-name))
   ```

**成果**：
- 减少了约 250+ 行代码
- 所有对象类型行为一致
- 易于扩展新的对象类型
- 公共 API 保持不变

## 版本信息

- 当前版本：0.0.4
- 要求 Emacs 版本：28.1+
- 要求 Org mode 版本：9.5.5+
