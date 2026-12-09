.DEFAULT_GOAL := open
.DELETE_ON_ERROR:

PREFIX ?= $(HOME)/.global
prefix := $(DESTDIR)$(PREFIX)

OPEN ?= xdg-open
LATEXMK ?= latexmk
PYTHON ?= python3
BOOK_RELEASE_REPO ?= https://github.com/logos-demos/logos-demos.git
BOOK_RELEASE ?= $(or $(firstword $(wildcard $(ROOT)/src/logos-demos/logos-demos/bin/book-release ../../logos-demos/logos-demos/bin/book-release)),src/logos-demos/bin/book-release)
PUBLISH_EBOOK ?= 1
PDF := build/remembering-sumerian.pdf
ROOT_PDF := $(CURDIR)/a-taste-of-cun.pdf
release_dir := build/publish
data := $(wildcard src/sumerian-heisig-*.json)

.PHONY: build pdf open open-pdf publish ebook
build: $(PDF)

$(PDF): Makefile remembering-sumerian.tex layout.tex book.lua $(wildcard chapters/*.tex) $(data) fonts/NotoSansCuneiform-Regular.ttf
	TEXMFCACHE="$${TEXMFCACHE:-build}" $(LATEXMK) -g -lualatex -interaction=nonstopmode -halt-on-error -outdir=build remembering-sumerian.tex

pdf: build
	cp -- "$(PDF)" "$(ROOT_PDF)"
	@$(OPEN) "$(ROOT_PDF)"

open open-pdf: pdf

# Reuse the canonical PDF when available, or build it from a fresh checkout.
$(ROOT_PDF):
	+$(MAKE) build
	cp -- "$(PDF)" "$@"

publish: $(ROOT_PDF) $(BOOK_RELEASE) $(if $(filter 0,$(PUBLISH_EBOOK)),,ebook)
	"$(BOOK_RELEASE)" vectorize "$(ROOT_PDF)" "$(release_dir)/a-taste-of-cun.pdf"

ebook: $(BOOK_RELEASE)
	mkdir -p "$(release_dir)"
	"$(PYTHON)" scripts/ebook-source.py "$(release_dir)/ebook.html"
	"$(BOOK_RELEASE)" ebook "$(release_dir)/ebook.html" "$(release_dir)/a-taste-of-cun.epub" \
		--from=html --css=ebook.css --epub-embed-font=fonts/NotoSansCuneiform-Regular.ttf --split-level=2 --toc-depth=2

src/logos-demos/bin/book-release:
	git clone --depth 1 --branch master -- "$(BOOK_RELEASE_REPO)" src/logos-demos

book := $(PDF)
install_book_dir := $(prefix)/share/a-taste-of-cun
install_book := $(install_book_dir)/$(notdir $(book))
install_data := $(prefix)/lib/a-taste-of-cun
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
