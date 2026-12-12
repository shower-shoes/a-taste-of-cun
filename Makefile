.DEFAULT_GOAL := open
.DELETE_ON_ERROR:

PREFIX ?= $(HOME)/.global
prefix := $(DESTDIR)$(PREFIX)

OPEN ?= xdg-open
LATEXMK ?= latexmk
PYTHON ?= python3
BOOK_RELEASE_REPO ?= https://github.com/logos-demos/logos-demos.git
BOOK_RELEASE ?= $(or $(firstword $(wildcard $(ROOT)/src/thedynamiclinker/logos-demos/bin/book-release ../../thedynamiclinker/logos-demos/bin/book-release)),src/logos-demos/bin/book-release)
PUBLISH_EBOOK ?= 1
PDF := build/remembering-sumerian.pdf
ROOT_PDF := $(CURDIR)/a-taste-of-cun.pdf
release_dir := build/publish
kdp_dir := pub/kdp
kdp_interior := a-taste-of-cun-interior-vectorized.pdf
kdp_cover := a-taste-of-cun-cover-vectorized.pdf
KDP_PAPER ?= premium-color
COVER_INTERIOR ?= $(PDF)
COVER_OUTPUT ?= $(release_dir)/$(kdp_cover)
KDP_COVER = "$(PYTHON)" scripts/kdp-cover.py "$(COVER_INTERIOR)" --paper "$(KDP_PAPER)" --book-release "$(BOOK_RELEASE)"
data := $(wildcard src/sumerian-heisig-*.json)

.PHONY: build pdf open open-pdf cover publish publish-kdp ebook
build: $(PDF)

$(PDF): Makefile remembering-sumerian.tex layout.tex book.lua $(wildcard chapters/*.tex) $(data) fonts/NotoSansCuneiform-Regular.ttf
	TEXMFCACHE="$${TEXMFCACHE:-build}" $(LATEXMK) -g -lualatex -interaction=nonstopmode -halt-on-error -outdir=build remembering-sumerian.tex

pdf: build
	cp -- "$(PDF)" "$(ROOT_PDF)"
	@$(OPEN) "$(ROOT_PDF)"

open open-pdf: pdf

# Set COVER_INTERIOR to use an existing PDF, or let Make build the book.
cover publish-kdp: $(if $(filter $(PDF),$(COVER_INTERIOR)),$(PDF)) $(BOOK_RELEASE)

cover:
	$(KDP_COVER) "$(COVER_OUTPUT)"

publish: publish-kdp $(if $(filter 0,$(PUBLISH_EBOOK)),,ebook)

publish-kdp:
	@set -eu; \
	mkdir -p "$(kdp_dir)" "$(release_dir)"; \
	stage=$$(mktemp -d "$(kdp_dir)/.publish.XXXXXX"); \
	trap 'rm -r -- "$$stage"' EXIT; \
	$(KDP_COVER) "$$stage/$(kdp_cover)" --interior-output "$$stage/$(kdp_interior)"; \
	cp -- "$$stage/$(kdp_interior)" "$$stage/a-taste-of-cun.pdf"; \
	( flock 9; \
	  mv -f -- "$$stage/$(kdp_interior)" "$$stage/$(kdp_cover)" "$(kdp_dir)/"; \
	  mv -f -- "$$stage/a-taste-of-cun.pdf" "$(release_dir)/" ) 9>"$(kdp_dir)/.publish.lock"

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
