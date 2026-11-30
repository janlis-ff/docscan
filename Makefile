PREFIX ?= /usr/local
DESTDIR ?=
BINDIR  = $(DESTDIR)$(PREFIX)/bin
MANDIR  = $(DESTDIR)$(PREFIX)/share/man/man1
BASHDIR = $(DESTDIR)$(PREFIX)/share/bash-completion/completions
ZSHDIR  = $(DESTDIR)$(PREFIX)/share/zsh/site-functions

SHELL_FILES = docscan install.sh tests/e2e.sh tests/distro-matrix.sh completions/docscan.bash

.PHONY: all install uninstall test unit e2e lint matrix screenshots demo

all:
	@echo "Targets: install uninstall test lint matrix screenshots demo"

install:
	install -d $(BINDIR) $(MANDIR) $(BASHDIR) $(ZSHDIR)
	install -m 755 docscan $(BINDIR)/docscan
	install -m 644 man/docscan.1 $(MANDIR)/docscan.1
	install -m 644 completions/docscan.bash $(BASHDIR)/docscan
	install -m 644 completions/_docscan $(ZSHDIR)/_docscan

uninstall:
	rm -f $(BINDIR)/docscan $(MANDIR)/docscan.1 $(BASHDIR)/docscan $(ZSHDIR)/_docscan

test: unit e2e

unit:
	bats tests/docscan.bats

e2e:
	tests/e2e.sh

lint:
	shellcheck -x $(SHELL_FILES)

matrix:
	tests/distro-matrix.sh

screenshots:
	SVG_DIR=docs tests/e2e.sh

demo:
	./docscan --demo
