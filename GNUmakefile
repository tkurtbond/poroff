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
# `make compare` (atla) runs poroff and the reference side by side over
# the corpus (tools/compare). `make case TOOL=<tool> NAME=<name>` makes a
# case's expected output with the reference (tools/mkcase). The
# reference is heirloom-doctools built from source: $(REFERENCE) holds its
# commands, $(REFLIB) its data.
#
# `make install` puts the tools in $(BINDIR), under $(PREFIX),
# ~/.local/poroff by default (decision 4: the commands have upstream's
# names, which groff and util-linux use too, so they live apart and are
# chosen by PATH), or $(DESTDIR)$(PREFIX) for a package; `make uninstall`
# removes them. The man pages go in $(MANDIR), $(PREFIX)/share/man,
# by tools/installman. `make clean` removes build/.
#
# The tools find their data (macros, fonts, tables: PLAN.md, decision 7)
# in a directory written into them, by the module RoffConfig that
# tools/mkconfig generates, and roffbib the commands it runs in another:
# $(BUILD)/gen's names the build tree's $(BUILD)/lib/poroff and
# $(BUILD)/bin, for build/bin and the tests; $(BUILD)/install/gen's names
# $(LIBDIR), $(PREFIX)/lib/poroff, and $(BINDIR), and `make install`
# installs tools built with it, in $(BUILD)/install.
#
# The data is kept in data/, laid out as it is installed, but for the
# links upstream's install makes and the macro packages' paths, which
# tools/installdata makes when it copies data/ into $(BUILD)/lib/poroff
# and $(DESTDIR)$(LIBDIR).
#
# The libraries poroff uses (pounicode, pounix, pofonts, poDateTime)
# are found in $(POCLIBDIR), ~/.local/lib/poc by default, where their
# own makefiles install them. It does not follow PREFIX.

POC ?= poc
PREFIX ?= $(HOME)/.local/poroff
POCLIBDIR ?= $(HOME)/.local/lib/poc
BINDIR ?= $(PREFIX)/bin
LIBDIR ?= $(PREFIX)/lib/poroff
# man-db and FreeBSD's man find it from $(BINDIR) on PATH (Phase 15.1, #1a)
MANDIR ?= $(PREFIX)/share/man
REFERENCE ?= /usr/local/sw/versions/heirloom-doctools/191015-2e9b0c6/ucb
REFLIB ?= /usr/local/sw/versions/heirloom-doctools/191015-2e9b0c6/ucblib/doctools
# the reference's mkey, inv and hunt, for `make case`
REFTOOLDIR ?= /usr/local/sw/versions/heirloom-doctools/191015-2e9b0c6/ucblib/reftools
# the reference's vfontedpr, for `make case`
REFLIBTOOLDIR ?= /usr/local/sw/versions/heirloom-doctools/191015-2e9b0c6/ucblib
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
# refer's helpers, installed in $(LIBDIR)/reftools as upstream installs
# them in its REFDIR (PLAN.md, Phase 13.2's #1a), not in $(BINDIR)
REFTOOLS := mkey inv hunt
# vgrind's filter, installed in $(LIBDIR) as upstream installs it in
# its LIBDIR (PLAN.md, Phase 16.1)
LIBTOOLS := vfontedpr
BINTOOLS := $(filter-out $(REFTOOLS) $(LIBTOOLS),$(TOOLS))
# the man pages, as installed: name.in is installed as name
MANPAGES := $(patsubst man/%.in,man/%,$(wildcard man/man1/* man/man7/*))
MANLINKS := man/man1/checkeq.1 man/man1/neqn.1 man/man1/indxbib.1
MANSRC := $(wildcard man/man1/* man/man7/*)
TESTS := $(patsubst test/%.Mod,%,$(wildcard test/*Test.Mod))
# the modules the tests share (PicDump)
TESTLIBS := $(filter-out %Test.Mod,$(wildcard test/*.Mod))

# the build tree's data directory, made afresh when data/ changes
DATA := $(shell find data -type f)
DATA_STAMP := $(BUILD)/lib/poroff.stamp
REFTOOLS_STAMP := $(BUILD)/lib/reftools.stamp

.PHONY: all test valgrind compare case install uninstall clean FORCE
.NOTPARALLEL:
.SECONDEXPANSION:

all: $(TOOLS:%=$(BUILD)/bin/%) $(DATA_STAMP) $(REFTOOLS_STAMP) \
  $(LIBTOOLS:%=$(BUILD)/lib/poroff/%)

$(DATA_STAMP): $(DATA) tools/installdata
	rm -rf $(BUILD)/lib/poroff
	tools/installdata data $(BUILD)/lib/poroff $(CURDIR)/$(BUILD)/lib/poroff
	touch $@

# refer's helpers in the build tree's reftools, as they are installed,
# and the default database's index, papers/Ind, made from papers/R* by
# them as upstream's runinv makes it (#7a): in the machine's format, so
# made on each host
MKPAPERS = cd $(1)/papers && ../mkey R* | ../inv -h997 -n Xind && \
	  mv Xind.ia Ind.ia && mv Xind.ib Ind.ib && mv Xind.ic Ind.ic

$(REFTOOLS_STAMP): $(REFTOOLS:%=$(BUILD)/bin/%) $(DATA_STAMP)
	for t in $(REFTOOLS); do \
	  cp $(BUILD)/bin/$$t $(BUILD)/lib/poroff/reftools/$$t || exit 1; \
	done
	$(call MKPAPERS,$(BUILD)/lib/poroff/reftools)
	touch $@

# vfontedpr in the build tree's data directory, as it is installed, for
# vgrind
$(LIBTOOLS:%=$(BUILD)/lib/poroff/%): $(BUILD)/lib/poroff/%: $(BUILD)/bin/% $(DATA_STAMP)
	cp $< $@

# RoffConfig for the build tree and for the installation, each rewritten
# only when what it says changes, so a tool is rebuilt only then
CONFIG := $(BUILD)/gen/RoffConfig.Mod
INSTALL_CONFIG := $(BUILD)/install/gen/RoffConfig.Mod

$(CONFIG): FORCE
	@mkdir -p $(dir $@)
	@tools/mkconfig $(CURDIR)/$(BUILD)/lib/poroff $(CURDIR)/$(BUILD)/bin > $@.new
	@if cmp -s $@.new $@; then rm -f $@.new; else mv $@.new $@; fi

$(INSTALL_CONFIG): FORCE
	@mkdir -p $(dir $@)
	@tools/mkconfig $(LIBDIR) $(BINDIR) > $@.new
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
# listed that is gone (tools/checkmodules)
$(BUILD)/modules.passed: docs/developer/modules.md tools/checkmodules src $(SRCS)
	mkdir -p $(BUILD)
	tools/checkmodules docs/developer/modules.md src
	touch $@

# the man pages installed in the build tree and set by its nroff, every
# command in bin with a page (tools/checkman)
$(BUILD)/man.passed: $(MANSRC) tools/installman tools/checkman \
  test/man.expected $(BUILD)/bin/nroff $(DATA_STAMP)
	rm -rf $(BUILD)/man
	tools/installman man $(BUILD)/man $(CURDIR)/$(BUILD)/lib/poroff
	tools/checkman $(BUILD)/bin $(BUILD)/man $(BINTOOLS) > $(BUILD)/man.check
	diff -u test/man.expected $(BUILD)/man.check
	touch $@

$(BUILD)/test/%.passed: test/%.Mod test/%.expected $$(wildcard test/$$*.errors) \
  $(SRCS) $(TESTLIBS) $(CONFIG) $(POC_STAMP) $(DATA_STAMP) $$(shell find test/dev test/afm test/otf test/fontmap test/ditroff test/supply test/nterm test/pic test/grap test/refer -type f)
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
# build/lib/poroff
$(BUILD)/cases/vgrind.passed: $(BUILD)/bin/troff $(BUILD)/bin/dpost \
  $(BUILD)/lib/poroff/vfontedpr

VGTOOLS ?= $(TOOLS)

valgrind: all
	@st=0; for t in $(VGTOOLS); do \
	  tools/vgcases $(BUILD)/bin $$t $(BUILD)/valgrind/$$t || st=1; \
	done; exit $$st

compare: all
	tools/compare $(REFERENCE) $(BUILD)/bin $(BUILD)/compare

# make case TOOL=tbl NAME=spans: test/cases/tbl/spans.out and .err (and
# .status, if not 0) from the reference, for test/cases/tbl/spans.in
case:
	@test -n "$(TOOL)" -a -n "$(NAME)" || \
	  { echo "usage: make case TOOL=<tool> NAME=<name>" >&2; exit 2; }
	tools/mkcase $(if $(filter $(TOOL),$(REFTOOLS)),$(REFTOOLDIR),$(if \
	  $(filter $(TOOL),$(LIBTOOLS)),$(REFLIBTOOLDIR),$(REFERENCE))) \
	  $(TOOL) test/cases/$(TOOL)/$(NAME)

install: $(TOOLS:%=$(BUILD)/install/bin/%)
	install -d $(DESTDIR)$(BINDIR)
	for t in $(BINTOOLS); do \
	  install -m 755 $(BUILD)/install/bin/$$t $(DESTDIR)$(BINDIR)/$$t || exit 1; \
	done
	rm -rf $(DESTDIR)$(LIBDIR)
	tools/installdata data $(DESTDIR)$(LIBDIR) $(LIBDIR)
	for t in $(REFTOOLS); do \
	  install -m 755 $(BUILD)/install/bin/$$t $(DESTDIR)$(LIBDIR)/reftools/$$t || exit 1; \
	done
	$(call MKPAPERS,$(DESTDIR)$(LIBDIR)/reftools)
	for t in $(LIBTOOLS); do \
	  install -m 755 $(BUILD)/install/bin/$$t $(DESTDIR)$(LIBDIR)/$$t || exit 1; \
	done
	tools/installman man $(DESTDIR)$(MANDIR) $(LIBDIR)

# MANDIR may be shared (/usr/local/share/man), so only poroff's pages
# are removed, and only directories left empty
uninstall:
	for t in $(BINTOOLS); do rm -f $(DESTDIR)$(BINDIR)/$$t; done
	rm -rf $(DESTDIR)$(LIBDIR)
	for p in $(patsubst man/%,%,$(MANPAGES) $(MANLINKS)); do \
	  rm -f $(DESTDIR)$(MANDIR)/$$p; \
	done
	-rmdir $(DESTDIR)$(MANDIR)/man1 $(DESTDIR)$(MANDIR)/man7 \
	  $(DESTDIR)$(MANDIR) $(DESTDIR)$(PREFIX)/share
	-rmdir $(DESTDIR)$(BINDIR) $(DESTDIR)$(PREFIX)/lib $(DESTDIR)$(PREFIX)

clean:
	rm -rf $(BUILD)
