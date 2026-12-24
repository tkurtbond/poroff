# GNUmakefile - poroff: the tools and their tests.
#
# A tool is the program built from src/<tool>.Mod, a module whose name is
# the command's (troff, tbl, ...), all lower case; every other module in
# src/ starts with a capital and a tool's prefix (Troff, Tbl, ..., Roff
# for what they share: PLAN.md, decision 4). poc finds a tool's modules
# from its imports. `make` builds every tool as build/bin/<tool>, under
# -OC only (decision 5: 32-bit INTEGER, 64-bit LONGINT).
#
# `make test` builds each unit test, test/<Name>Test.Mod, runs it and
# compares its output with test/<Name>Test.expected and its standard
# error with test/<Name>Test.errors (empty if there is no such file);
# then it runs each tool's case tests, test/cases/<tool>/ (tools/runcases).
# None of it needs the reference.
#
# `make valgrind` runs each tool's case tests again, each run under
# valgrind's memcheck (tools/vgcases), and fails on any memory error, any
# block lost, or any descriptor left open; VGTOOLS=<tool> limits it to one
# tool. Its logs go in $(BUILD)/valgrind/<tool>/vg.
#
# `make compare` runs poroff and the reference side by side over
# the corpus (tools/compare). `make case TOOL=<tool> NAME=<name>` makes a
# case's expected output with the reference (tools/mkcase). The
# reference is heirloom-doctools built from source: $(REFERENCE) holds its
# commands. There is no default: give it, and
# UPSTREAM below, on the command line or in local.mk, which is read if it
# is there and is not in the repository:
#
#     REFERENCE = <where it was installed>/ucb
#     UPSTREAM = <upstream's source tree>
#
# `make pdfcompare` sets the corpus's dpost runs both ways,
# poroff's dpost through ps2pdf and its dpdf, and compares the PDFs'
# text and pixels (tools/pdfcompare, PLAN.md, Phase 16.4, #9a); runs
# expected to differ are in test/pdfcompare.expected. $(UPSTREAM) is
# upstream's source tree, whose documents the corpus sets.
#
# `make manuals` makes docs/manuals/*.pdf, upstream's manuals set
# by the built tools, which are committed (tools/mkmanuals, PLAN.md,
# Phase 17.14).
#
# `make install` puts the tools in $(BINDIR), under $(PREFIX),
# ~/.local/poroff by default (decision 4), or $(DESTDIR)$(PREFIX) for a
# package, each command's name begun with $(PROGRAM_PREFIX), po by
# default (potroff, potbl, ...), since groff, heirloom-doctools and
# util-linux use upstream's names too; PROGRAM_PREFIX= (empty) installs
# them under upstream's names (PLAN.md, Phases 17.5 and 17.13). The
# build tree's commands always have upstream's names. The rest is laid
# out as the FHS and GNU lay out any prefix (Phase 17.7): the data
# (macros, fonts, tables) in $(DATADIR), $(PREFIX)/share/poroff; the
# programs only poroff's commands run (refer's helpers, vgrind's
# filter, -mpm's pm) in $(LIBEXECDIR), $(PREFIX)/libexec/poroff;
# refer's default index, in the machine's format, in $(INDEXDIR),
# $(PREFIX)/lib/poroff; the man pages in $(MANDIR), $(PREFIX)/share/man,
# by tools/installman; upstream's manuals, as PDF, with a note and their
# licences, in $(DOCDIR), $(PREFIX)/share/doc/poroff.
# The commands, man pages and manuals it installed, in directories others may
# share, are listed in $(DATADIR)/installed-files, which `make
# uninstall` reads to remove them; the three directories of poroff's
# own it removes whole. `make clean` removes build/.
#
# A release (AGENTS.md, "Making a release"): `make set-version NEW=x.y.z`
# writes the version into src/RoffVersion.Mod, the cases that print it
# and NEWS.md; `make dist` writes $(BUILD)/dist/poroff-<version>.tar.gz,
# HEAD's tracked files with COMMIT, and SHA256SUMS, its sum; `make
# distcheck` makes it, then builds, tests, installs and uninstalls it
# unpacked; `make dist-sign` signs SHA256SUMS with gpg (GPG_KEY names a
# key other than the default) as SHA256SUMS.asc.
#
# The tools find those directories, and the commands' directory and
# prefix (for roffbib and vgrind, which run others), written into them
# by the module RoffConfig that tools/mkconfig generates:
# $(BUILD)/gen's names the build tree's $(BUILD)/share/poroff,
# $(BUILD)/libexec/poroff, $(BUILD)/lib/poroff and $(BUILD)/bin, with no
# prefix, for build/bin and the tests; $(BUILD)/install/gen's names the
# installed ones, and `make install` installs tools built with it, in
# $(BUILD)/install.
#
# The data is kept in data/, laid out as it is installed in DATADIR, but
# for refer's database, data/papers, installed in INDEXDIR, and the
# links upstream's install makes and the macro packages' paths, which
# tools/installdata makes when it copies data/ into the build tree and
# $(DESTDIR)$(PREFIX).
#
# dpdf embeds the URW base 35 fonts, looked for in the directories of
# URWFONTDIRS, parted by colons (as OpenType in each, then as Type 1),
# which is written into RoffConfig and which an environment variable of
# that name overrides when dpdf runs (PLAN.md, Phase 16.4, chunk 3,
# #1a).
# Its default lists where Fedora, Debian, FreeBSD, NetBSD and OpenBSD
# install them.
#
# The libraries poroff uses (pounicode, pounix, pofonts, poDateTime,
# polibz) are found in $(POCLIBDIR), ~/.local/lib/poc by default, where their
# own makefiles install them. It does not follow PREFIX.

POC ?= poc
PREFIX ?= $(HOME)/.local/poroff
POCLIBDIR ?= $(HOME)/.local/lib/poc
BINDIR ?= $(PREFIX)/bin
DATADIR ?= $(PREFIX)/share/poroff
LIBEXECDIR ?= $(PREFIX)/libexec/poroff
INDEXDIR ?= $(PREFIX)/lib/poroff
PROGRAM_PREFIX ?= po
URWFONTDIRS ?= /usr/share/fonts/urw-base35:/usr/share/fonts/opentype/urw-base35:$\
/usr/share/fonts/type1/urw-base35:/usr/local/share/fonts/urw-base35-fonts:$\
/usr/share/X11/fonts/urw-fonts:/usr/pkg/share/fonts/urw-base35-lppl:$\
/usr/pkg/share/fonts/urw:/usr/local/share/fonts/ghostscript
# man-db and FreeBSD's man find it from $(BINDIR) on PATH (Phase 15.1, #1a)
MANDIR ?= $(PREFIX)/share/man
DOCDIR ?= $(PREFIX)/share/doc/poroff
# where the reference is, on this machine only (see `make compare` above)
-include local.mk
# the reference's mkey, inv and hunt, for `make case`
REFTOOLDIR ?= $(REFERENCE)/../ucblib/reftools
# the reference's vfontedpr, for `make case`
REFLIBTOOLDIR ?= $(REFERENCE)/../ucblib
need = $(if $($(1)),,$(error $(1) is not set: see the top of GNUmakefile))
BUILD := build
# A NEW that finds no memory stops the tool with "heap exhausted" (trap
# 11): always, since poc 0.16.0, which removed -trap-heap-exhausted.
# -lto: tchar's accessors are small procedures in their own module, and
# inlining them across modules saved about 20% of troff's inner loop
# (PLAN.md, "What the spikes showed").
# -opt 2 on 32-bit x86, where poc's default is 0: 2.3 times as fast there.
POCFLAGS ?= -OC -lto $(OPTFLAGS)
MACHINE := $(shell uname -m)
ifneq ($(filter i386 i486 i586 i686,$(MACHINE)),)
OPTFLAGS ?= -opt 2
endif

# An installed library on POC_LIBRARY_PATH would be taken in place of the
# one in $(POCLIBDIR).
unexport POC_LIBRARY_PATH

# Every case runs in this locale, the reference's too: troff writes the
# locale's name into its output (x X LC_CTYPE), and C.UTF-8 is on every
# host (checked 2026-11-23).
export LC_ALL := C.UTF-8

# troff's environment (n1.c's main): a user's would change what the
# cases and the corpus give, for poroff and the reference alike. A
# corpus line that needs one sets it itself.
unexport TROFFMACS TYPESETTER TROFFONTS

SRCS := $(wildcard src/*.Mod)
TOOLS := $(patsubst src/%.Mod,%,$(wildcard src/[a-z]*.Mod))
# refer's helpers, installed in $(LIBEXECDIR)/reftools as upstream
# installs them in its REFDIR (PLAN.md, Phase 13.2's #1a), not in
# $(BINDIR)
REFTOOLS := mkey inv hunt
# vgrind's filter, installed in $(LIBEXECDIR) as upstream installs it in
# its LIBDIR (PLAN.md, Phases 16.1 and 17.7)
LIBTOOLS := vfontedpr pm
BINTOOLS := $(filter-out $(REFTOOLS) $(LIBTOOLS),$(TOOLS))
# the man pages, as installed: name.in is installed as name
MANPAGES := $(patsubst man/%.in,man/%,$(wildcard man/man1/* man/man7/*))
MANLINKS := man/man1/checkeq.1 man/man1/neqn.1 man/man1/indxbib.1
# the pages' and links' names as installed, section 1's with the prefix
MANINSTALLED := $(patsubst man/man1/%,man1/$(PROGRAM_PREFIX)%,$(filter \
  man/man1/%,$(MANPAGES) $(MANLINKS))) $(patsubst man/%,%,$(filter \
  man/man7/%,$(MANPAGES)))
MANUALS := $(wildcard docs/manuals/*.pdf) docs/manuals/README \
  LICENSE.d/CALDERA.LICENSE LICENSE.d/LUCENT.LICENSE
MANSRC := $(wildcard man/man1/* man/man7/*)
TESTS := $(patsubst test/%.Mod,%,$(wildcard test/*Test.Mod))
# the modules the tests share (PicDump)
TESTLIBS := $(filter-out %Test.Mod,$(wildcard test/*.Mod))

# the build tree's directories, laid out as installed
B_DATA := $(BUILD)/share/poroff
B_LIBEXEC := $(BUILD)/libexec/poroff
B_INDEX := $(BUILD)/lib/poroff
# the build tree's data, made afresh when data/ changes
DATA := $(shell find data -type f)
DATA_STAMP := $(BUILD)/data.stamp
REFTOOLS_STAMP := $(BUILD)/reftools.stamp

.PHONY: all test valgrind compare pdfcompare manuals case install uninstall clean \
  set-version dist distcheck dist-sign FORCE
.NOTPARALLEL:
.SECONDEXPANSION:

all: $(TOOLS:%=$(BUILD)/bin/%) $(DATA_STAMP) $(REFTOOLS_STAMP) \
  $(LIBTOOLS:%=$(B_LIBEXEC)/%)

$(DATA_STAMP): $(DATA) tools/installdata
	rm -rf $(B_DATA) $(B_INDEX)
	tools/installdata data $(B_DATA) $(B_INDEX) $(CURDIR)/$(B_DATA) \
	  $(CURDIR)/$(B_LIBEXEC)
	touch $@

# refer's helpers in the build tree's reftools, as they are installed,
# and the default database's index, papers/Ind, made from papers/R* by
# them as upstream's runinv makes it (#7a): in the machine's format, so
# made on each host, at make (Phase 17.7's #2a), and installed from here
$(REFTOOLS_STAMP): $(REFTOOLS:%=$(BUILD)/bin/%) $(DATA_STAMP)
	mkdir -p $(B_LIBEXEC)/reftools
	for t in $(REFTOOLS); do \
	  cp $(BUILD)/bin/$$t $(B_LIBEXEC)/reftools/$$t || exit 1; \
	done
	cd $(B_INDEX)/papers && $(CURDIR)/$(BUILD)/bin/mkey R* | \
	  $(CURDIR)/$(BUILD)/bin/inv -h997 -n Xind && \
	  mv Xind.ia Ind.ia && mv Xind.ib Ind.ib && mv Xind.ic Ind.ic
	touch $@

# vfontedpr and pm in the build tree's libexec, as they are installed,
# for vgrind and for -mpm's .pi
$(LIBTOOLS:%=$(B_LIBEXEC)/%): $(B_LIBEXEC)/%: $(BUILD)/bin/%
	mkdir -p $(B_LIBEXEC)
	cp $< $@

# RoffConfig for the build tree and for the installation, each rewritten
# only when what it says changes, so a tool is rebuilt only then
CONFIG := $(BUILD)/gen/RoffConfig.Mod
INSTALL_CONFIG := $(BUILD)/install/gen/RoffConfig.Mod

$(CONFIG): FORCE
	@mkdir -p $(dir $@)
	@tools/mkconfig $(CURDIR)/$(B_DATA) $(CURDIR)/$(B_LIBEXEC) \
	  $(CURDIR)/$(B_INDEX) $(CURDIR)/$(BUILD)/bin '' '$(URWFONTDIRS)' > $@.new
	@if cmp -s $@.new $@; then rm -f $@.new; else mv $@.new $@; fi

$(INSTALL_CONFIG): FORCE
	@mkdir -p $(dir $@)
	@tools/mkconfig '$(DATADIR)' '$(LIBEXECDIR)' '$(INDEXDIR)' '$(BINDIR)' \
	  '$(PROGRAM_PREFIX)' '$(URWFONTDIRS)' > $@.new
	@if cmp -s $@.new $@; then rm -f $@.new; else mv $@.new $@; fi

# what poc -version says, rewritten only when it changes, so that what is
# built depends on the compiler
POC_STAMP := $(BUILD)/poc-version

$(POC_STAMP): FORCE
	@mkdir -p $(BUILD)
	@$(POC) -version > $@.new
	@if cmp -s $@.new $@; then rm -f $@.new; else mv $@.new $@; fi

$(BUILD)/bin/%: src/%.Mod $(SRCS) $(CONFIG) $(POC_STAMP)
	mkdir -p $(BUILD)/obj $(BUILD)/bin
	$(POC) $(POCFLAGS) -library-path $(POCLIBDIR) -import-path src \
	  -import-path $(BUILD)/gen -output-dir $(BUILD)/obj -o $@ $<

$(BUILD)/install/bin/%: src/%.Mod $(SRCS) $(INSTALL_CONFIG) $(POC_STAMP)
	mkdir -p $(BUILD)/install/obj $(BUILD)/install/bin
	$(POC) $(POCFLAGS) -library-path $(POCLIBDIR) -import-path src \
	  -import-path $(BUILD)/install/gen -output-dir $(BUILD)/install/obj \
	  -o $@ $<

test: $(TESTS:%=$(BUILD)/test/%.passed) $(TOOLS:%=$(BUILD)/cases/%.passed) \
  $(BUILD)/man.passed $(BUILD)/modules.passed

# every module in src listed in docs/developer/modules.md, and none
# listed that is gone, and each one's header saying where it comes from
# (tools/checkmodules)
$(BUILD)/modules.passed: docs/developer/modules.md tools/checkmodules src $(SRCS)
	mkdir -p $(BUILD)
	tools/checkmodules docs/developer/modules.md src
	touch $@

# the man pages installed in the build tree and set by its nroff, every
# command in bin with a page (tools/checkman)
$(BUILD)/man.passed: $(MANSRC) tools/installman tools/checkman \
  test/man.expected $(BUILD)/bin/nroff $(DATA_STAMP)
	rm -rf $(BUILD)/man
	tools/installman man $(BUILD)/man $(CURDIR)/$(B_DATA) \
	  $(CURDIR)/$(B_LIBEXEC) $(CURDIR)/$(B_INDEX) '' > /dev/null
	tools/checkman $(BUILD)/bin $(BUILD)/man $(BINTOOLS) > $(BUILD)/man.check
	diff -u test/man.expected $(BUILD)/man.check
	touch $@

$(BUILD)/test/%.passed: test/%.Mod test/%.expected $$(wildcard test/$$*.errors) \
  $(SRCS) $(TESTLIBS) $(CONFIG) $(POC_STAMP) $(DATA_STAMP) $$(shell find test/dev test/afm test/otf test/fontmap test/ditroff test/supply test/urw test/embed test/nterm test/pic test/grap test/refer -type f)
	mkdir -p $(BUILD)/test
	$(POC) $(POCFLAGS) -library-path $(POCLIBDIR) -import-path src \
	  -import-path $(BUILD)/gen -import-path test -output-dir $(BUILD)/test \
	  -o $(BUILD)/test/$* $<
	cd $(BUILD)/test && ./$* > $*.out 2> $*.err
	diff -u test/$*.expected $(BUILD)/test/$*.out
	diff -u $(or $(wildcard test/$*.errors),/dev/null) $(BUILD)/test/$*.err
	touch $@

# RoffArgsTest reads a value longer than RoffArgs' first buffer
$(BUILD)/test/RoffArgsTest.passed: export ROFFARGS_TEST := $(shell printf '%0300d' 7)

# DpostDateTest's zone has minutes in its offset, and daylight saving
# time; its SOURCE_DATE_EPOCH is 1970-01-02, UTC
$(BUILD)/test/DpostDateTest.passed: export TZ := America/St_Johns
$(BUILD)/test/DpostDateTest.passed: export SOURCE_DATE_EPOCH := 86400

$(BUILD)/cases/%.passed: $(BUILD)/bin/% $$(wildcard test/cases/$$*/*) \
  tools/runcases tools/normalize $(DATA_STAMP) $(REFTOOLS_STAMP)
	tools/runcases $(BUILD)/bin $* $(BUILD)/cases/$*
	touch $@

# roffbib runs refer and nroff or troff from build/bin, so its cases
# need them built too
$(BUILD)/cases/roffbib.passed: $(BUILD)/bin/refer $(BUILD)/bin/nroff \
  $(BUILD)/bin/troff

# vgrind runs troff and dpost from build/bin, and vfontedpr from
# build/libexec/poroff
$(BUILD)/cases/vgrind.passed: $(BUILD)/bin/troff $(BUILD)/bin/dpost \
  $(B_LIBEXEC)/vfontedpr

# troff's -mpm case (pm-eq) pipes its output, by .pi, through pm in
# build/libexec/poroff
$(BUILD)/cases/troff.passed: $(B_LIBEXEC)/pm

VGTOOLS ?= $(TOOLS)

valgrind: all
	@st=0; for t in $(VGTOOLS); do \
	  tools/vgcases $(BUILD)/bin $$t $(BUILD)/valgrind/$$t || st=1; \
	done; exit $$st

compare: all
	$(call need,REFERENCE)$(call need,UPSTREAM)
	UPSTREAM=$(UPSTREAM) tools/compare $(REFERENCE) $(BUILD)/bin $(BUILD)/compare

pdfcompare: all
	$(call need,UPSTREAM)
	UPSTREAM=$(UPSTREAM) tools/pdfcompare $(BUILD)/bin $(BUILD)/pdfcompare

manuals: all
	tools/mkmanuals $(BUILD)/bin docs/manuals

# make case TOOL=tbl NAME=spans: test/cases/tbl/spans.out and .err (and
# .status, if not 0) from the reference, for test/cases/tbl/spans.in
case:
	@test -n "$(TOOL)" -a -n "$(NAME)" || \
	  { echo "usage: make case TOOL=<tool> NAME=<name>" >&2; exit 2; }
	$(call need,REFERENCE)
	tools/mkcase $(if $(filter $(TOOL),$(REFTOOLS)),$(REFTOOLDIR),$(if \
	  $(filter $(TOOL),$(LIBTOOLS)),$(REFLIBTOOLDIR),$(REFERENCE))) \
	  $(TOOL) test/cases/$(TOOL)/$(NAME)

# The three directories of poroff's own are made afresh, which also takes
# away an older install's lib/poroff (INDEXDIR, as it was LIBDIR's)
# whole. The commands and pages an earlier install listed go first, since
# its list goes with its DATADIR: one made with another PROGRAM_PREFIX
# would leave its commands behind, listed nowhere (Phase 17.13).
# refer's index is the build tree's, made at make (Phase 17.7's
# #2a). The list of what went in shared directories, by the paths `make
# uninstall` sees, with no DESTDIR (Phase 17.5), sorted and undated, so
# a package's build gives the same file every time.
INSTALLED := $(DESTDIR)$(DATADIR)/installed-files

install: $(TOOLS:%=$(BUILD)/install/bin/%) $(REFTOOLS_STAMP)
	if [ -f $(INSTALLED) ]; then \
	  while IFS= read -r f; do rm -f "$(DESTDIR)$$f"; done < $(INSTALLED); \
	fi
	install -d $(DESTDIR)$(BINDIR)
	for t in $(BINTOOLS); do \
	  install -m 755 $(BUILD)/install/bin/$$t \
	    $(DESTDIR)$(BINDIR)/$(PROGRAM_PREFIX)$$t || exit 1; \
	done
	rm -rf $(DESTDIR)$(DATADIR) $(DESTDIR)$(LIBEXECDIR) $(DESTDIR)$(INDEXDIR)
	tools/installdata data $(DESTDIR)$(DATADIR) $(DESTDIR)$(INDEXDIR) \
	  $(DATADIR) $(LIBEXECDIR)
	install -d $(DESTDIR)$(LIBEXECDIR)/reftools
	for t in $(REFTOOLS); do \
	  install -m 755 $(BUILD)/install/bin/$$t \
	    $(DESTDIR)$(LIBEXECDIR)/reftools/$$t || exit 1; \
	done
	for t in $(LIBTOOLS); do \
	  install -m 755 $(BUILD)/install/bin/$$t $(DESTDIR)$(LIBEXECDIR)/$$t || exit 1; \
	done
	for f in Ind.ia Ind.ib Ind.ic; do \
	  install -m 644 $(B_INDEX)/papers/$$f $(DESTDIR)$(INDEXDIR)/papers/$$f || exit 1; \
	done
	tools/installman man $(DESTDIR)$(MANDIR) $(DATADIR) $(LIBEXECDIR) \
	  $(INDEXDIR) '$(PROGRAM_PREFIX)' > $(INSTALLED).man
	install -d $(DESTDIR)$(DOCDIR)
	for f in $(MANUALS); do \
	  install -m 644 $$f $(DESTDIR)$(DOCDIR) || exit 1; \
	done
	{ for t in $(BINTOOLS); do echo '$(BINDIR)'/'$(PROGRAM_PREFIX)'$$t; done; \
	  for f in $(notdir $(MANUALS)); do echo '$(DOCDIR)'/$$f; done; \
	  sed 's:^:$(MANDIR)/:' $(INSTALLED).man; } | LC_ALL=C sort > $(INSTALLED)
	rm -f $(INSTALLED).man

# MANDIR may be shared (/usr/local/share/man), and BINDIR too, so only
# the commands and pages installed are removed, as installed-files lists
# them, or, from an install with no list (made before 2026-12-16, under
# upstream's names: PROGRAM_PREFIX= ), as PROGRAM_PREFIX names them;
# then poroff's own directories, and only directories left empty
uninstall:
	if [ -f $(INSTALLED) ]; then \
	  while IFS= read -r f; do rm -f "$(DESTDIR)$$f"; done < $(INSTALLED); \
	else \
	  for t in $(BINTOOLS); do rm -f $(DESTDIR)$(BINDIR)/$(PROGRAM_PREFIX)$$t; done; \
	  for p in $(MANINSTALLED); do rm -f $(DESTDIR)$(MANDIR)/$$p; done; \
	  for f in $(notdir $(MANUALS)); do rm -f $(DESTDIR)$(DOCDIR)/$$f; done; \
	fi
	rm -rf $(DESTDIR)$(DATADIR) $(DESTDIR)$(LIBEXECDIR) $(DESTDIR)$(INDEXDIR)
	-rmdir $(DESTDIR)$(DOCDIR) $(DESTDIR)$(dir $(DOCDIR)) \
	  $(DESTDIR)$(MANDIR)/man1 $(DESTDIR)$(MANDIR)/man7 \
	  $(DESTDIR)$(MANDIR) $(DESTDIR)$(dir $(DATADIR)) \
	  $(DESTDIR)$(dir $(LIBEXECDIR)) $(DESTDIR)$(dir $(INDEXDIR)) \
	  $(DESTDIR)$(BINDIR) $(DESTDIR)$(PREFIX)

clean:
	rm -rf $(BUILD)

# A release (AGENTS.md, "Making a release"), on the model of podoc's. Its
# tarball is made from HEAD, never the working tree, so that it is what
# the tag names, and the same commit gives the same tarball.
VERSION := $(shell sed -n 's/^ *Version\* = "\([^"]*\)";.*/\1/p' src/RoffVersion.Mod)
DIST_NAME := poroff-$(VERSION)
DIST_DIR := $(BUILD)/dist
DIST_TARBALL := $(DIST_DIR)/$(DIST_NAME).tar.gz
DISTCHECK_DIR := $(BUILD)/distcheck
# GNU coreutils' format, which FreeBSD's sha256sum and NetBSD's cksum -a
# sha256 also check
SHA256 ?= sha256sum
DATE ?= $(shell date +%Y-%m-%d)

# make set-version NEW=x.y.z sets the version, and gives NEWS.md's section
# headed "(unreleased)" that version and today's date, or DATE's.
set-version:
	@echo '$(NEW)' | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$$' || { echo "set-version: give NEW=x.y.z" >&2; exit 1; }
	@grep -Eq '^## .*\(unreleased\)$$|^## $(subst .,\.,$(NEW)) \(' NEWS.md || \
	  { echo "set-version: NEWS.md has no (unreleased) section, and none for $(NEW)" >&2; exit 1; }
	sed -i.bak 's/^\( *Version\* = \)"[^"]*";/\1"$(NEW)";/' src/RoffVersion.Mod
	rm -f src/RoffVersion.Mod.bak
	echo 'poroff troff, $(NEW)' > test/cases/troff/version.out
	echo 'poroff nroff, $(NEW)' > test/cases/nroff/version.out
	sed -i.bak 's/^## .*(unreleased)$$/## $(NEW) ($(DATE))/' NEWS.md
	rm -f NEWS.md.bak
	@grep -n 'Version\* = "$(NEW)";' src/RoffVersion.Mod
	@grep -n '^## $(NEW) ' NEWS.md

dist:
	@git diff --quiet HEAD -- || { echo "dist: the tracked files differ from HEAD; commit first" >&2; exit 1; }
	@[ -n '$(VERSION)' ] || { echo "dist: no Version in src/RoffVersion.Mod" >&2; exit 1; }
	@git show HEAD:NEWS.md 2>/dev/null | grep -Eq '^## $(subst .,\.,$(VERSION)) \([0-9]{4}-[0-9]{2}-[0-9]{2}\)' || \
	  { echo "dist: HEAD's NEWS.md has no section \"## $(VERSION) (yyyy-mm-dd)\"" >&2; exit 1; }
	@if t=$$(git rev-parse -q --verify 'refs/tags/v$(VERSION)^{commit}'); then \
	  [ "$$t" = "$$(git rev-parse HEAD)" ] || { echo "dist: v$(VERSION) is tagged on another commit" >&2; exit 1; }; \
	fi
	rm -rf $(DIST_DIR)
	mkdir -p $(DIST_DIR)
	@# git's modes and the commit's time (git 2.40's virtual files)
	git -c tar.umask=022 archive --prefix=$(DIST_NAME)/ \
	  --add-virtual-file=$(DIST_NAME)/COMMIT:"$$(git rev-parse HEAD)" HEAD \
	  | gzip -9n > $(DIST_TARBALL)
	cd $(DIST_DIR) && $(SHA256) $(DIST_NAME).tar.gz > SHA256SUMS
	@cat $(DIST_DIR)/SHA256SUMS

# Unpacked in $(DISTCHECK_DIR), the tarball must build and pass make
# test, install into a staging directory where potroff -V says the
# version, and uninstall from it leaving no file. The directories are
# given, so that none set in the environment or local.mk is written to.
STAGED = PREFIX=/usr/local PROGRAM_PREFIX=po \
  DESTDIR=$(CURDIR)/$(DISTCHECK_DIR)/stage
distcheck: dist
	rm -rf $(DISTCHECK_DIR)
	mkdir -p $(DISTCHECK_DIR)/stage
	gzip -dc $(DIST_TARBALL) | tar -xf - -C $(DISTCHECK_DIR)
	cd $(DISTCHECK_DIR)/$(DIST_NAME) && $(MAKE) --no-print-directory test
	cd $(DISTCHECK_DIR)/$(DIST_NAME) && \
	  $(MAKE) --no-print-directory install $(STAGED) >/dev/null
	$(DISTCHECK_DIR)/stage/usr/local/bin/potroff -V | grep -Fx 'poroff troff, $(VERSION)'
	cd $(DISTCHECK_DIR)/$(DIST_NAME) && \
	  $(MAKE) --no-print-directory uninstall $(STAGED) >/dev/null
	@[ ! -d $(DISTCHECK_DIR)/stage ] || [ -z "$$(find $(DISTCHECK_DIR)/stage ! -type d)" ] || \
	  { echo "distcheck: uninstall left:" >&2; find $(DISTCHECK_DIR)/stage ! -type d >&2; exit 1; }
	rm -rf $(DISTCHECK_DIR)
	@echo "distcheck: $(DIST_NAME).tar.gz builds, passes its tests, installs and uninstalls"

dist-sign:
	@[ -f $(DIST_DIR)/SHA256SUMS ] || { echo "dist-sign: no $(DIST_DIR)/SHA256SUMS; make dist first" >&2; exit 1; }
	cd $(DIST_DIR) && $(SHA256) -c SHA256SUMS
	rm -f $(DIST_DIR)/SHA256SUMS.asc
	gpg --armor --detach-sign $(if $(GPG_KEY),--local-user $(GPG_KEY)) \
	  --output $(DIST_DIR)/SHA256SUMS.asc $(DIST_DIR)/SHA256SUMS
	gpg --verify $(DIST_DIR)/SHA256SUMS.asc $(DIST_DIR)/SHA256SUMS
