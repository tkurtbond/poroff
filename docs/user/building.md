# Building poroff

How to build poroff and run its tests. Installing it is in
[installing.md](installing.md), and using it in [using.md](using.md).

## What it needs

- **poc**, the Peaseblossom Oberon Compiler, 0.20.0, the version
  poroff is tested with
  ([peaseblossom](https://github.com/tkurtbond/peaseblossom)).
- **GNU make**: `make` on Linux, `gmake` on the BSDs.
- **Five poc libraries**, each installed for the `-OC` size model in
  `~/.local/lib/poc` by its own `make install` (`gmake install` on the
  BSDs):

  | Library | What poroff uses it for |
  |---|---|
  | [pounicode](https://github.com/tkurtbond/pounicode) | UTF-8, and Unicode's character classes and widths |
  | [pounix](https://github.com/tkurtbond/pounix), at commit af60681 or later | files, processes (`.pi`, `.sy`, lookbib's hunt, roffbib, vgrind's pipeline, ta's `!`), the terminal, the processor's time (hunt's `-m`), an open file's time (vfontedpr) |
  | [pofonts](https://github.com/tkurtbond/pofonts), at commit 3904f65 or later | OpenType, TrueType and CFF fonts |
  | [poDateTime](https://github.com/tkurtbond/poDateTime) | the date in dpost's PostScript and dpdf's PDF |
  | [polibz](https://github.com/tkurtbond/polibz) | zlib's deflate, for dpdf's compressed streams |

  pounix must be at commit af60681 (2026-12-16) or later, which adds
  `UnixProcesses.SetInputFile`: an older one fails to compile ta
  (one before 9d4b4f7, vgrind; one before cf242cf, vfontedpr; one
  before 9611439, `hunt`). pofonts must be at commit 3904f65
  (2026-12-18) or later, which adds `OpenTypeAgl.Count` and
  `Entry`: an older one fails to compile troff, nroff and dpdf (one
  before 931ee94, `OpenType.PostScriptName`, dpdf alone). They
  don't depend on one another, so they can be installed in any
  order. poc refuses a library another poc built: after upgrading poc,
  install each library again. If they are somewhere else, give the
  directory as `POCLIBDIR`.

polibz needs zlib's header and library (on Fedora
`zlib-ng-compat-devel`; the BSDs' base systems have them).

The tools need nothing at run time beyond the C and maths libraries,
zlib, and their own data directory. ghostscript (`ps2pdf`) turns dpost's
PostScript into PDF. dpdf runs ghostscript (`gs`) to place EPS and
PostScript pictures, and `rsvg-convert` (librsvg) to place SVG ones;
the tests run both, found on `PATH`. `rsvg-convert` is in Fedora's
`librsvg2-tools`, FreeBSD's `librsvg2-rust`, and NetBSD's and
OpenBSD's `librsvg`. Before 2.50 (OpenBSD i386 has only 2.40)
rsvg-convert makes pictures the wrong size and leaves out their
stylesheets; the SVG cases are skipped there. dpost runs poppler's
`pdftops` (in poppler-utils) to make PDF pictures EPS, and
`rsvg-convert` and then `pdftops` for SVG ones; its tests run small
stand-ins for both, in `test/files`.

poroff builds and passes its tests on:

| System | Machines |
|---|---|
| Linux (Fedora 44; Raspberry Pi OS) | x86-64; arm64 |
| FreeBSD 15.1 | amd64, arm64 |
| NetBSD 11.0 | amd64, i386 |
| OpenBSD 7.9 | amd64, i386 |

## Building

    make

builds the twenty commands in `build/bin`: addbib, checkeq, checknr,
col, dpost, eqn, grap, indxbib, lookbib, neqn, nroff, pic, ptx, refer,
roffbib, soelim, sortbib, tbl, troff and vgrind. It also lays out the
rest as it is installed ([installing.md](installing.md)): the data (the
macro packages, fonts, PostScript prologues, terminal tables,
hyphenation patterns, eqn's character tables and the rest) in
`build/share/poroff`, refer's helpers (mkey, inv and hunt) and
vgrind's filter (vfontedpr) in `build/libexec/poroff`, and refer's
default database, with its index, in `build/lib/poroff`.

The commands in `build/bin` read those, so they can be run from there
without being installed. The installed commands are built apart,
naming the installed directories instead.

Each tool is built with poc's `-OC -lto`, and with `-opt 2` on 32-bit
x86, where poc's default is no optimization. `POCFLAGS` replaces the
flags.

## Testing

    make test

runs every test, and needs nothing but poroff:

- the unit tests, `test/<Name>Test.Mod`, which print `ok   - ` or
  `FAIL - ` for each check;
- the case tests, `test/cases/<tool>/`, each a tool run on an input
  and its output, messages and exit status compared with those
  expected;
- the man pages, installed into `build/` and formatted with the
  built `nroff -mandoc`, its messages compared with
  `test/man.expected`.

`make` exits 0 if all of them pass. The expected outputs are those of
heirloom-doctools, built from source at 2e9b0c6, except where poroff
differs on purpose ([differences.md](differences.md)).

`make clean` removes `build/`.

## Testing against heirloom-doctools

These need heirloom-doctools built from source (AGENTS.md, "Rebuilding
the reference"), its commands in `REFERENCE` and its data in `REFLIB`:

- `make compare` runs poroff and heirloom-doctools over the corpus
  (`test/corpus.txt`: upstream's tests and manuals, the man pages, and
  documents for each macro package), and reports the runs whose
  outputs differ.
- `make case TOOL=<tool> NAME=<name>` makes a case test's expected
  output with heirloom-doctools.

`make valgrind` runs every case test under valgrind's memcheck, and
fails on a memory error, a block lost or a file left open
(`VGTOOLS=<tool>` runs one tool's). It needs valgrind, so Linux.
