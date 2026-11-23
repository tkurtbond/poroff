# poroff

A port of [The Heirloom Documentation
Tools](https://n-t-roff.github.io/heirloom/doctools.html) to idiomatic
Oberon-2, built with the Peaseblossom Oberon Compiler (`poc`): troff and
nroff, the PostScript postprocessor dpost, and the preprocessors tbl,
eqn, pic, grap and refer. It reads what the heirloom tools read, uses
their macro packages, fonts and hyphenation patterns, and writes what
they write.

**Status:** soelim, col, checknr and tbl are ported and tested
(Phases 1 to 4); the fonts (Phase 5) are next. The research is in
[docs/developer/heirloom-doctools-port.md](docs/developer/heirloom-doctools-port.md),
and the plan, phase by phase, in [PLAN.md](PLAN.md).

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
for byte with the C original's.

## Building

Not yet. It will need `poc`, GNU make, and the poc libraries
pounicode and pounix installed in `~/.local/lib/poc`. Testing against
the original needs heirloom-doctools built from source (see
AGENTS.md). ghostscript and poppler-utils are used to check
PostScript and PDF output.

## Licence

poroff translates code under several licences (CDDL, BSD, the Lucent
Public License, Caldera's, LGPL). Each translated module keeps the
licence of the code it came from, and new code is under the BSD
3-Clause licence. `LICENSE` will list which modules each covers. See
the research, "Licences", and PLAN.md, decision 1.
