# poroff

A port of [The Heirloom Documentation
Tools](https://n-t-roff.github.io/heirloom/doctools.html) to idiomatic
Oberon-2, built with the Peaseblossom Oberon Compiler (`poc`): troff and
nroff, the PostScript postprocessor dpost, and the preprocessors tbl,
eqn, pic, grap and refer. It reads what the heirloom tools read, uses
their macro packages, fonts and hyphenation patterns, and writes what
they write.

**Status:** every tool is ported and tested: troff, nroff, dpost,
tbl, eqn, neqn, checkeq, pic, grap, refer and its companions (mkey,
inv, hunt, indxbib, lookbib, sortbib, addbib, roffbib), soelim, col
and checknr (Phases 1 to 15.1, December 2026). Over the corpus their
output is the reference's byte for byte, apart from the differences
listed in [docs/user/differences.md](docs/user/differences.md). The
research is in
[docs/developer/heirloom-doctools-port.md](docs/developer/heirloom-doctools-port.md),
the plan, phase by phase, in [PLAN.md](PLAN.md), and the modules and
their layers in [docs/developer/modules.md](docs/developer/modules.md).

## Why

- A troff with bounds-checked arrays and a garbage collector, in a
  program that parses untrusted text into dozens of hand-indexed
  buffers.
- One program for nroff and troff, with the output device as an
  abstraction instead of a compile-time switch.
- A typesetter wherever poc builds, with nothing beyond poc's runtime
  and libc: Linux, FreeBSD, NetBSD and OpenBSD, on amd64, i386 and
  arm64. With [podoc](https://github.com/tkurtbond/podoc), markdown to
  PDF without groff.
- Reusable Oberon modules: AFM and OpenType font parsing, pattern
  hyphenation, a ditroff reader, a PostScript writer.

## How the tools fit

    soelim | refer | grap | pic | tbl | eqn | troff | dpost > out.ps
                                            nroff | col     > out.txt

Each stage is ported and tested on its own, its output compared byte
for byte with the C original's. `make install` puts `po` before each
name (`potroff`, `potbl`, `podpost`), so that poroff can sit beside
groff and heirloom-doctools.

## Building, installing and using

- [docs/user/building.md](docs/user/building.md): what poroff needs
  (poc, GNU make, and the poc libraries pounicode, pounix, pofonts and
  poDateTime), `make` and `make test`.
- [docs/user/installing.md](docs/user/installing.md): `make install`,
  `PREFIX`, `PROGRAM_PREFIX`, `MANDIR`, and `make uninstall`.
- [docs/user/using.md](docs/user/using.md): the pipelines, devices,
  fonts, macro packages and environment variables, with examples.
- [docs/manuals](docs/manuals/README): heirloom's own manuals, as
  PDF, set by poroff.
- [docs/user/differences.md](docs/user/differences.md): where poroff
  and heirloom-doctools differ, and why.

## Licence

poroff translates code under several licences (CDDL, the Regents of
the University of California's, the Lucent Public License, BSD
2-Clause, LGPL). Each translated module keeps the licence of the code
it came from, and new code is under the BSD 3-Clause licence.
[LICENSE](LICENSE) lists which modules each covers. See the research,
"Licences", and PLAN.md, decision 1.
