# auto-merge-fd

Auto merge on file detection (fd) for Emacs.

`global-auto-revert-mode` reloads buffers whose files change on disk, but only
when the buffer has no unsaved changes. `auto-merge-fd-mode` handles the other
case: it three-way merges the external change into your modified buffer.

- **Base**: the file contents as last visited, saved or reverted
- **Mine**: the current buffer
- **Theirs**: the file on disk

The merge is done with `git merge-file`.

- **Clean merge**: applied silently (point is preserved) and reported in the
  echo area.
- **Conflict**: applied with conflict markers (`<<<<<<< buffer` /
  `>>>>>>> disk`), `smerge-mode` is enabled and the conflict count is reported.

Checks run after `auto-merge-fd-interval` idle seconds (default 2) and right
before saving.

## Requirements

- Emacs 28.1 or later
- `git` on `exec-path` (customize `auto-merge-fd-git-program` otherwise)

## Installation

### MELPA recipe

```elisp
(auto-merge-fd :fetcher github :repo "GitSly/auto-merge-fd")
```

### package-vc (Emacs 29+)

```elisp
(package-vc-install "https://github.com/GitSly/auto-merge-fd")
```

### Local checkout

```elisp
(use-package auto-merge-fd
  :ensure nil
  :load-path "path/to/auto-merge-fd")
```

## Configuration

```elisp
(global-auto-revert-mode 1) ; reverts unmodified buffers
(auto-merge-fd-mode 1)      ; merges into modified buffers
```

| Option                        | Default | Description                          |
|-------------------------------|---------|--------------------------------------|
| `auto-merge-fd-interval`      | `2`     | Idle seconds between checks          |
| `auto-merge-fd-git-program`   | `"git"` | Git executable for `git merge-file`  |

`M-x auto-merge-fd-check` runs a check immediately.

## Development

```sh
make compile   # byte-compile, warnings are errors
make lint      # checkdoc + package-lint
make test      # ERT tests
```

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).
