.DEFAULT_GOAL := build
.DELETE_ON_ERROR:

PREFIX ?= $(HOME)/.global
prefix := $(DESTDIR)$(PREFIX)

OPEN ?= xdg-open
LATEXMK ?= latexmk
PDF := build/remembering-sumerian.pdf

.PHONY: build open
build: $(PDF)

$(PDF): Makefile remembering-sumerian.tex layout.tex $(wildcard chapters/*.tex) fonts/NotoSansCuneiform-Regular.ttf
	TEXMFCACHE="$${TEXMFCACHE:-build}" $(LATEXMK) -g -lualatex -interaction=nonstopmode -halt-on-error -outdir=build remembering-sumerian.tex

open: build
	@$(OPEN) "$(PDF)"

book := $(PDF)
install_book_dir := $(prefix)/share/a-taste-of-cun
install_book := $(install_book_dir)/$(notdir $(book))
install_data := $(prefix)/lib/a-taste-of-cun
data := $(wildcard src/sumerian-heisig-*.json)

.PHONY: install develop clean uninstall
install develop: build
	$(if $(filter develop,$@),install -d "$(install_book_dir)"; ln -sfnT "$(abspath $(book))",install -DT -m 644 "$(book)") "$(install_book)"
	@set -e; for file in $(data); do \
		$(if $(filter develop,$@),install -d "$(install_data)/$$(dirname "$$file")"; ln -sfnT "$(CURDIR)/$$file",install -DT -m 644 "$$file") "$(install_data)/$$file"; \
	done

clean:
	rm -rf -- build

uninstall:
	rm -f -- "$(install_book)"
	@set -e; for file in $(data); do rm -f -- "$(install_data)/$$file"; done
