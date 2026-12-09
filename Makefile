EMACS ?= emacs
BATCH = $(EMACS) -Q --batch -L .

.PHONY: all compile lint test clean

all: compile lint test

compile:
	$(BATCH) --eval "(setq byte-compile-error-on-warn t)" -f batch-byte-compile auto-merge-fd.el

lint:
	$(BATCH) --eval "(checkdoc-file \"auto-merge-fd.el\")"
	$(BATCH) --eval "(progn (require 'package) \
	  (add-to-list 'package-archives '(\"melpa\" . \"https://melpa.org/packages/\") t) \
	  (package-initialize) \
	  (unless (package-installed-p 'package-lint) \
	    (package-refresh-contents) (package-install 'package-lint)) \
	  (require 'package-lint))" \
	  -f package-lint-batch-and-exit auto-merge-fd.el

test:
	$(BATCH) -L test -l test/auto-merge-fd-test.el -f ert-run-tests-batch-and-exit

clean:
	rm -f *.elc
