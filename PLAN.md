# Plan

poroff is a port of the Heirloom Documentation Tools (troff, nroff,
dpost, tbl, eqn, pic, grap, refer and their companions) to idiomatic
Oberon-2, built with poc, the Peaseblossom Oberon Compiler. It reads
what heirloom's tools read, uses their macro packages, fonts and
hyphenation patterns unchanged, and writes what they write.

The research behind this plan, and the reasons for its choices, are in
[docs/developer/heirloom-doctools-port.md](docs/developer/heirloom-doctools-port.md)
(called "the research" below). Its open questions, and the user's
answers, are under "Decisions".

Each phase ends with its tests passing on Fedora, under valgrind where
the phase says so, and with a commit when the user asks for one. A
phase is marked `[done]` in its heading when it is done, with what was
verified written under it.

## Goal and scope

- **In scope** (the research, "Scope"): troff and nroff as one program
  with two devices; dpost; tbl; eqn, neqn and checkeq; pic; grap;
  refer, addbib, lookbib, sortbib, indxbib and roffbib; soelim; col;
  checknr. Also the data they need, taken from upstream unchanged:
  macro packages, device and font files, PostScript prologues,
  terminal tables, hyphenation patterns.
- **The reference** is heirloom-doctools at 2e9b0c6, built on Fedora in
  its own directory, outside the repository (the
  research, "The reference"). Output is compared with it byte for byte,
  stage by stage (decision 2).
- **Later** (Phase 16): ptx, vgrind, picpack, mpm (C++ upstream),
  dhtml, `ta`, otfdump and otf_info, and a direct ditroff-to-PDF writer.
- **Out**: devaps and daps (the APS-5 phototypesetter), `makedev`'s
  binary fonts, EUC and locales other than UTF-8 (decision 3).

## Decisions

The research's open questions. The user settled all six on 2026-11-23,
and the later ones as they were raised, the same day. Do not settle an
open one silently: ask the user, then record the answer here, dated.

1. **Licence** (2026-11-23). Each translated module keeps the licence
   of the C it came from (CDDL, BSD, Lucent Public License, Caldera,
   LGPL), with that licence's header in its first comment. New code
   (the harness, the build, modules with no C original) is BSD
   3-Clause. `LICENSE` lists every licence and which modules it covers,
   with the licence texts in `LICENSE.d/` as upstream has them.
2. **Exactness** (2026-11-23). Output is byte-identical to the
   reference's, after the normalizing in "Testing". Each deliberate
   difference is listed in `docs/user/differences.md` with a test
   showing it, and the user agrees to it first.
3. **UTF-8 only** (2026-11-23). Input and output are UTF-8 whatever
   the locale. EUC and other locales are dropped, and `.lc_ctype`
   accepts only UTF-8 locales (a difference to list under 2).
4. **Names** (2026-11-23). The commands keep upstream's names (troff,
   nroff, dpost, tbl, eqn, neqn, pic, grap, refer, soelim, col, checknr,
   addbib, lookbib, sortbib, indxbib) and are installed in poroff's own
   directory, `$(PREFIX)/bin`, with `PREFIX` defaulting to
   `~/.local/poroff`, never in `~/.local/bin` or `/usr/bin`, where groff
   and util-linux have the same names. Users choose poroff by `PATH`
   order, as with heirloom's packages. refer's helpers (deliv, hunt and
   the rest) keep their names in `$(PREFIX)/lib/poroff` and are run by
   full path. Modules are prefixed by tool (`Troff`, `Tbl`, `Eqn`, `Pic`,
   `Grap`, `Refer`, `Dpost`, `Col`, `Soelim`, `Checknr`), and modules
   shared between tools by `Roff` (`RoffAfm`, `RoffHyphen`, ...),
   renamed only if one is later made a library.
   Amended 2026-12-22 (the user, Phase 17.13): installed, each command's
   name begins with `po` by default (`potroff`), since groff and
   heirloom's troff already contend for the names; `PROGRAM_PREFIX=`
   gives upstream's. The modules, `build/bin` and the tests keep
   upstream's names, and `PREFIX` its default.
5. **Size model** (2026-11-23). `-OC` only: `INTEGER` is 32 bits, as
   C's `int`, and `LONGINT` 64. The libraries used must be installed
   for `-OC`.
6. **Order** (2026-11-23). podoc's needs (troff, tbl, eqn, dpost, the
   ms macros) come before pic, grap and refer, as the phases below are
   ordered.
7. **Data** (2026-11-23, raised in Phase 2). poroff ships upstream's
   data (macro packages, font descriptions, terminal tables,
   hyphenation patterns, PostScript prologues, `grap.defines`,
   refer's data) in `data/`, each file under its upstream licence, and
   installs it in `$(PREFIX)/lib/poroff`, laid out as upstream's
   `LIBDIR` (`doctools/tmac`, `doctools/font`, `doctools/nterm`,
   `doctools/hyphen`, `reftools`). Amended 2026-12-16 (Phase 17.6,
   the user's #1b #2c #3a): the `doctools` level is dropped, so the
   data is in `tmac`, `font`, `nterm`, `hyphen`, `pub` and
   `reftools`, each directly under `lib/poroff`. Amended again
   2026-12-16 (Phase 17.7, the user's #1b #2a #3a): `lib/poroff` is
   split as the FHS splits it, the data in `$(DATADIR)`,
   `$(PREFIX)/share/poroff`, the programs only poroff's commands run
   (`vfontedpr`, `reftools`) in `$(LIBEXECDIR)`,
   `$(PREFIX)/libexec/poroff`, and refer's default index (`papers`)
   in `$(INDEXDIR)`, `$(PREFIX)/lib/poroff`. As upstream's build does, the
   install paths are written into the files that name them (`@MACDIR@`,
   `@LIBDIR@`). The directory compiled in is chosen by the build: the
   build tree's for `make test` and `make compare`, `$(PREFIX)`'s for
   `make install`. `-F`, `-M`, `TROFFMACS` and the rest override it as
   in the C. Not chosen: using an installed heirloom's data (NetBSD's
   is three years older) or copying it from an upstream tree at build
   time (every host would need one). Each file comes with the phase
   that first reads it.
8. **Unicode version** (2026-11-23, raised in Phase 3.2). Which
   characters are printable, and how wide, comes from pounicode
   (Unicode 18.0), while the reference's glibc 2.43 has older tables:
   13,007 code points differ. Accepted as recommended: keep
   pounicode's and list the difference in `docs/user/differences.md`,
   rather than freezing a copy of glibc's tables, which every other
   glibc version would differ from too.
9. **Undefined behaviour in the C** (2026-11-23, raised in Phase 3.2,
   widened in 3.3). Where the C's behaviour is undefined, and on Fedora
   it crashes or reads memory that isn't its own, poroff does what it
   can say plainly, listed in `docs/user/differences.md`:
   - col, writing past `lbuff`: stops with "col: Line too long." and
     status 1;
   - checknr, `-a` or `-c` as the last argument: reads the list as
     empty, where the C reads on into `environ[0]`.
   (checknr's stack below `stk[-1]`, raised here too, is fixed under
   10.)
10. **checknr's bugs** (2026-11-23, raised in Phase 3.3). The user
    asked that three of the C's bugs be fixed rather than kept: the
    unsorted table of known commands searched by halving, reading past
    a line's end into earlier lines, and the stack read below its
    bottom, which made the first unmatched `\s0` silent. Listed in
    `docs/user/differences.md`. Bugs of the same kind in later tools
    are still raised with the user one by one.
11. **Memory bugs are fixed, not kept** (2026-11-23, Phase 4). The
    user: "If a C program reads beyond the end of its buffer, or
    doesn't null terminate a string, or reads old data left in a
    buffer because something wasn't null terminated, that's a BUG!
    Fix it, don't duplicate it!" So reading or writing past a buffer,
    through a null or wild pointer, or into what an earlier line or
    table left behind, is fixed without asking first, and each fix
    whose output shows it is listed in `docs/user/differences.md`
    with a `.differs` case. A behaviour that is only odd (a quirk the
    C reaches by defined means) is still raised one at a time
    (decision 10).
12. **A font library shared with polout** (2026-12-07, before Phase
    5). polout's OpenType modules (`OpenType`, `OpenTypeCff`,
    `OpenTypeAgl`, `OpenTypeSubset`, `OpenTypePS`), new code that
    imports nothing of Lout's (polout's decision 27), become a library
    of their own, pofonts, a sibling project like Ropes and pounix, BSD
    3-Clause (relicensed from polout's GPL 3, which can't be linked
    with heirloom's CDDL), installed for `-OC`. It is the reading
    layer only, which both programs need: the table directory and the
    reads checked against the file's length, `cmap`, `post`, `name`,
    `OS/2`, `hmtx`, `glyf`'s headers, the `kern` table, CFF's INDEXes,
    DICTs, charset and strings, and GSUB and GPOS walked as scripts,
    features, lookups, coverage and class definitions; each failure
    with its own kind, so that poroff can give heirloom's diagnostic
    for it ("no hmtx table"). Each program's rules stay its own:
    polout's (latn else DFLT, kerns summed, the Adobe Glyph List,
    boxes from the charstrings) move into polout, and poroff's port of
    `otf.c` (CDDL, Phase 5.3) applies heirloom's on the library (every
    DFLT and latn script, every pair added, no box for CFF glyphs, the
    whole font embedded, `unimap.c`'s names). The subset and
    PostScript modules may go in the library too, for Phase 17. The
    move is made when Phase 5.3 is reached. The other choices were to
    decide at 5.3, or to share nothing.

## Design

What follows is the design the research recommends. Phase 1.3 tries
it on a skeleton before troff is ported. Record what changes, and why,
here.

- **Layers, not C files.** troff's C files call one another in one
  cycle (the research, "The call graph"). poroff's troff is layered,
  bottom to top: characters (`tchar`), diagnostics, names and
  registers, macro storage, fonts and widths, environments, the input
  stack and escapes, the line builder, the page, the device, the
  requests. Calls that must go up go through procedure variables in one
  hooks module, set by the top module at start-up.
- **`tchar` stays a packed `HUGEINT`** behind one module that alone
  knows the bit layout (the research, "The character type").
- **Each macro, string and diversion has its own array of `tchar`.**
  Environments are records. No raw offsets into a shared buffer
  (the research, "Macro storage and environments").
- **One formatter, two devices**: an abstract `Device` with type-bound
  procedures, a typesetter device writing ditroff, and a terminal
  device writing characters. `troff` and `nroff` are two thin main
  modules over one shared command module, so both programs hold the
  same formatter (the research, "nroff and troff from one source";
  Phase 9.1, #2b, 2026-12-12).
- **No `longjmp`**: an explicit abandon state that every input loop
  checks (the research, "Leaving deep recursion").
- **Requests are a table of procedure variables**, filled by the
  module that owns each request's state.
- **Parsers are hand-written** (recursive descent and precedence
  climbing), derived rule by rule from upstream's `.y` files, except
  eqn's (the user's #1b, 2026-12-13, Phase 10): bison's tables for
  `e.y`, generated by a tool into an Oberon module and committed,
  driven by a table-driven LALR(1) parser written in Oberon, so that
  the conflicts bison settles, its default reductions (which decide
  when a token is read, and so when the lexer's side effects and
  output happen) and its error recovery are the reference's exactly.
  pic's parser is the same (the user's #1b, 2026-12-13, Phase 11):
  bison's tables for `picy.y`, driven by RoffLalr. pic's lexer is
  flex's (#2b): flex 2.6.4's tables for `picl.l`, generated by a tool
  into an Oberon module and committed, driven by a port of flex's
  `yylex` skeleton (`src/RoffFlex.Mod`, to serve grap's lexer too),
  so that flex's read-ahead, backing up, `^` and its own `input()`
  are the reference's exactly. grap's parser is to be asked about
  when it is reached.
- **Data is upstream's, unchanged**, installed under poroff's own data
  directory.
- **Command lines are parsed by hand**, to each C tool's rules.

### What the spikes showed (Phase 1.3, 2026-11-23, poc 0.15.0)

The spikes were throwaway programs and are not kept; what they showed:

- **`tchar` works as designed**, as a `HUGEINT` read and written through
  `SYSTEM.VAL(SYSTEM.SET64, t)`: masks are `SET64` constants
  (`{40..62}` for the size), fields come out by `SYSTEM.LSH(t, -n)`,
  which shifts zeros in, and flags are tested by `IN`, so bit 63 needs no
  special case. A `Tchars` module with tdef.h's accessors (`sbits`,
  `fbits`, `sfbits`, `cbits`, the `set…bits`, `ismot`, `isvmot`,
  `isnmot`, `iszbit`, `isadjmot`, `absmot`, `sabsmot`) gave output
  identical to the C macros over 100,000 pseudo-random words, a quarter
  with bit 63 forced, on Fedora x86-64, NetBSD i386 and
  FreeBSD arm64. Two details of tdef.h the port must keep:
  `cbits` takes 22 bits (so includes `MOT`, bit 21) while `setcbits`
  clears only 21; and bits 28 to 31 carry several flags each
  (`COPYBIT`, `ADJBIT` and `TRANBIT` are all bit 30; `AUTOLIG`,
  `TAILBIT` and `SENTSP` all bit 29), told apart by context.
- **Layering compiles.** Stub layers (abandon state, hooks, input,
  requests, main) where the input layer calls requests only through a
  procedure variable in the hooks module, set by the main module, build
  and run. An import cycle is refused, but poc reports it as "unknown
  imported module: CycA", not as a cycle: that message, for a module
  that exists, means a layer imported upward.
- **Abandoning works.** `.so` → macro → `.ex`, three levels of the input
  loop active through the hook: each loop tests the abandon state after
  every line and returns; nothing after `.ex` ran at any level, and the
  main module then did the exit actions.
- **Speed.** A loop shaped like troff's (getch from another module,
  flag tests, a width lookup by font and code, appending to the line),
  10^8 characters, same checksum as C (`cc -O2`) in every build. On
  Fedora: C 0.43 s; poroff 0.67 s (1.55×) with `Tchars` in its own
  module; 0.70 s calling getch through a hook procedure variable (+4%);
  0.56 s with the accessors in the loop's own module, and 0.57 s with
  `-lto` (1.3×). On NetBSD i386, where poc's default is `-opt 0`: C
  0.72 s, poroff 2.78 s at the default and 1.19 s with `-opt 2` (1.65×).
  So: hooks are cheap enough to use freely; cross-module calls to tiny
  accessors cost about 20%, which `-lto` recovers; and on 32-bit x86 the
  build should pass `-opt 2` (to be checked for correctness there in
  Phase 3.4, since poc chose 0 for that target).
- **poc's limits are not near.** A generated module of 5,254 lines,
  with 520 procedures, a `CASE` of 300 `INTEGER` labels and one of all
  256 `CHAR` labels, compiled in 0.4 s (88 MB) and gave the expected
  results.
- **A C file beside a module is linked with it.** poc takes
  `<Module>.c` in a module's directory as that module's C part, so no
  C file in `src/` may share a module's name.

## Halt codes

poroff is an application, so its codes start at 100, as in the other
Oberon projects: the runtime uses 10..20 and the po* libraries 61..99.
A halt is a bug in poroff, never a reaction to bad input. Bad input
gets a diagnostic, as in the C. The table is kept in AGENTS.md as codes
are assigned.

## Testing

- **Case tests.** Each `test/cases/<tool>/<name>.in` is run through
  poroff's tool in its own directory, as `<tool> [<name>.args] <name>.in`
  with standard input from `/dev/null` (`tools/runcase`). Its
  normalized standard output, standard error and exit status are
  compared with the committed `<name>.out`, `<name>.err` (empty if
  absent) and `<name>.status` (0 if absent). Expected files are made by
  the reference with the same `tools/runcase` (`tools/mkcase`, or
  `make case TOOL=<tool> NAME=<name>`) and committed, so `make test`
  needs no reference and runs on every host. An empty `<name>.stdin`
  makes the case run as `<tool> [args] < <name>.in`, and a
  `<name>.env`'s words (`NAME=value`) are put in its environment, as
  `TROFFONTS=../../otf/troff` for troff to find a test font (Phase
  8.2). A `<name>.mtime` holds a time, as `touch -t` takes it, made
  `<name>.in`'s modification time before the run, the tool run under
  `TZ=UTC0`, for a tool that prints its input's time (vgrind's
  header; Phase 16.1). A `<name>.needs`, a line `program version`,
  skips the case ("skip - ") when the program isn't on `PATH` or its
  `--version` is older, and a `<name>.errsed`, a sed script, is
  applied to the standard error, to leave out another program's own
  wording (dpdf's SVG cases; Phase 16.4, chunk 6, part 3). An empty
  `<name>.differs` marks a case showing a deliberate difference
  (decision 2): its expected files are poroff's, checked by hand, and
  `mkcase` refuses to remake them.
- **Locale and names.** Every test runs with `LC_ALL=C.UTF-8` (troff
  writes the locale into its output, `x X LC_CTYPE`), which exists on
  Fedora and all six BSD hosts (checked 2026-11-23). Both poroff and the
  reference are run by bare name from `PATH`, so a diagnostic's program
  name is the same.
- **Normalizing** (`tools/normalize`), applied to standard output and
  standard error alike: an absolute path's directories before
  `/font/dev<name>` (ditroff's `x font` lines, troff's "Can't load
  font") become `@LIB@`, and dpost's `%%CreationDate:` and pdfmark
  `/CreationDate` dates become `@DATE@`. Nothing else is normalized.
- **Deliberate differences made in the reference's output**
  (`tools/reffix TOOL`): a difference from the reference that the user
  has agreed to (`docs/user/differences.md`) and that shows in nearly
  every document is made in the reference's standard output, by
  `mkcase` and `compare` only, after normalizing, so poroff is still
  compared byte for byte with everything else. One that shows only in
  some inputs gets a `.differs` case instead. The first, 2026-11-23:
  tbl's `.nr 31 \n(.f` before a row that doesn't set its font back.
- **Unit tests** for modules with logic worth testing alone (`tchar`
  accessors, hyphenation, font parsing, number formats):
  `test/<Name>Test.Mod`, printing `ok   - ` and `FAIL - ` lines, as in
  the sibling projects.
- **`make compare`** (on Fedora only, where the reference is) runs poroff
  and the reference side by side over a corpus too large to commit as
  expected files: upstream's `test/` and `doc/` documents, the man
  pages in the upstream tree, and podoc's ms output for the user's
  documents. `test/corpus.txt` has a line `<tool> <dir> <command>` for
  each run, `@SRC@` standing for a fresh copy of upstream's tree made
  for each comparison (refer writes beside its input). The stages
  before the last always run with the reference, so only `<tool>`
  differs; lines for tools poroff hasn't got yet are skipped. A line
  may end ` ==> <setter>`, the stages that set the output (`troff -ms`,
  `nroff -Tlocale`, ...): when the text differs but the setter, run by
  the reference over each side, makes the same, the run is "same when
  set", for agreed differences that change the text but not the page.
- **`make valgrind`** (Fedora; it needs valgrind) runs every tool's case
  tests again, each run under memcheck (`tools/vgcases`), with the
  sibling projects' `poc-gc.supp` (`test/poc-gc.supp`), and fails on a
  memory error, a block lost, a descriptor open at exit
  (`tools/vgfds`) or an output that differs. `VGTOOLS=<tool>` limits
  it to one tool.
- **The BSD hosts** run `gmake test` at the end of each phase from
  Phase 3 on (AGENTS.md, "Testing on the BSD hosts").

## Phase 1: The repository, the harness and the spikes

### Phase 1.1: Repository files and the build [done]

- `README.md`, `AGENTS.md`, `PLAN.md`, the research (done 2026-11-23).
- `LICENSE` and `LICENSE.d/` as decision 1 says; `.gitignore`
  (`build/`).
- `GNUmakefile` on the sibling projects' model: `make` builds every
  tool in `build/`, `make test`, `make clean`, `POC` from `PATH`,
  `.NOTPARALLEL`, `POC_LIBRARY_PATH` unexported. A tool is its lowercase
  main module `src/<tool>.Mod`; poc finds the rest from its imports.
- Check that the libraries used (pounicode, pounix) are installed for
  the chosen size model, and record in AGENTS.md how to install them.

Verified 2026-11-23 on Fedora with poc 0.15.0: pounicode and pounix are
installed for `-OC` in `~/.local/lib/poc/x86_64-redhat-linux-gnu/OC`.
In a scratch copy, a toy tool, a toy shared module and a unit test
built and passed under `-OC` (`SIZE(INTEGER) = 4`); a changed expected
file made `make test` fail; `make install` and `make uninstall` to a
scratch `PREFIX` left nothing behind. With no tools yet, `make`,
`make test` and `make clean` succeed.

### Phase 1.2: The reference and the comparison harness [done]

- `REFERENCE` (heirloom-doctools built from source, its `ucb/`) and `REFLIB`
  (its `ucblib/doctools`) in the makefile.
- `tools/mkcase`: make a case's expected output with the reference
  (through `tools/reffix`).
- `tools/reffix`: the deliberate differences made in the reference's
  output (above).
- `tools/runcases`: run case tests for one tool or all, normalize,
  compare, print `ok`/`FAIL` with a diff, and exit non-zero on failure.
- `tools/compare`: the corpus comparison behind `make compare`.
- Prove the harness on a tool that already exists: run the reference
  against its own expected files.

Verified 2026-11-23 on Fedora: `tools/compare` with the reference on
both sides: 49 of 49 corpus runs the same; with a fake build (a tbl that
appends a line, a col that exits 3) every one of the 25 runs it covered
differed and it exited 1. `tools/mkcase` made two tbl cases (one with
`.args`, one with a diagnostic and `.err`); `tools/runcases` passed both
with the reference and failed both, exiting 1, with the fake.

Findings:

- **Fonts for upstream's manuals.** `doc/troff` needs TeX Gyre Termes
  (in `/usr/share/fonts/tex-gyre` on Fedora, found through `TROFFONTS`).
  `doc/quickstart` and `doc/just` need Linux Libertine's OpenType fonts
  (or Adobe Myriad and Garamond), and `doc/fonts` Garamond Premier Pro
  or Libertine; each `.so`'s a `fonts.tmac` that upstream's makefile
  generates (`.nr LinLibertine 1`), which the corpus line writes. All
  three mount `LinLibertine_M`, which Fedora packages apart, in
  `linux-libertine-mono-fonts`. With both installed on Fedora
  (2026-11-23), compare ran 57 of 57 the same with no font errors, and
  the reference's PostScript for the four manuals made PDFs of 78
  (doc/troff), 1 (quickstart), 15 (just) and 18 (fonts) pages, the last
  three in Libertine.
- **tbl after "tbl quits"** (upstream, fixed): on an error in a table
  tbl prints "tbl quits", then goes on and exits 0. poroff reproduced
  this until 2026-11-23, when the user chose to skip the table cleanly
  and exit 1 (Phase 4.3).
- **CDDL version.** The 209 CDDL headers say "Version 1.0 only", while
  upstream's top-level `LICENSE` is CDDL 1.1; poroff's `LICENSE` follows
  the headers.

### Phase 1.3: Spikes for the risks [done]

Small throwaway programs, each answering one question from the
research's risk table. Record the answers under "Design". Done
2026-11-23: every question answered, in "What the spikes showed".
From them the user decided (2026-11-23) to build with `-lto`, and with
`-opt 2` on 32-bit x86 (the makefile tests `uname -m`). A toy tool
built so passed `gmake test` on all six BSD hosts and on Fedora that day,
`-opt 2` being used on the two i386 ones only.

- **Layering**: stub modules for troff's layers with a hooks module,
  each upward call going through a procedure variable. Does it compile
  without cycles? Is calling through a hook measurably slower?
- **`tchar`**: the accessors on `HUGEINT`, including the sign bit
  (`ZBIT`, bit 63), checked on Fedora, on an i386 host and on an
  arm64 one.
- **Speed**: a loop shaped like `getch` and the line builder (read a
  packed character, test flags, look up a width, append to an array)
  over 10^8 characters, compared with the same loop in C. This sets
  how much the port can afford.
- **Abandoning**: the explicit abandon state through three levels of
  recursion, as `.ex` inside a macro inside `.so` needs.
- **poc's limits**: a module of 5,000 lines and a `CASE` with 300
  labels, the sizes troff's largest modules will reach.

## Phase 2: Shared foundations [done]

Done 2026-11-23 (poc 0.15.0, Fedora): six modules in `src/`, each with a
unit test in `test/`, all passing under `make test`. The halts 100 to
103 (AGENTS.md) were each seen to fire, by throwaway programs.

A survey of the C tools before writing found less to share than this
phase first planned, and the modules are thin because of it:

- **Formats differ per tool.** troff writes "troff: <message>; line
  <n>, file <f>", tbl "<file>: line <n>: <message>" and then "tbl
  quits", and the exit statuses and the handling of an unknown option
  differ too. So the shared module gives only the pieces of a message,
  and each tool's main module keeps its formats, statuses and option
  rules.
- **Files are opened as named.** Every tool opens its input relative
  to the working directory; none searches a path for its input or for
  `.so`. There are no shared search rules.
- **No tool takes `--`.**
- **Warning classes are troff's alone** (`.warn`), so they move to
  Phase 7.3, with troff's input.
- **Decoding is per tool.** troff gathers bytes until `mbrtowc`
  decides and, on an invalid sequence, calls `illseq` and keeps the last
  byte less its top bit (n1.c, 1460-1500); tbl and eqn mostly pass
  bytes through. pounicode's `Utf8.Decode` takes the maximal invalid
  subpart instead, which differs. So `RoffInput` gives bytes, and each
  tool decodes them its own way.

Ropes was suggested by the user (2026-11-23) for strings with no bound
worth fixing, and is installed for `-OC` on Fedora and on all six BSD
hosts (checked 2026-11-23). Phase 2 does not use it: everything Phase 2
holds is passed whole to a call that wants a 0X-terminated `ARRAY OF
CHAR` (an `open`, a message), so a `POINTER TO ARRAY OF CHAR`
(`RoffStrings.String`) serves without a conversion. It stays the choice
where text is built from many pieces, as troff's will be.

### Phase 2.1: Diagnostics [done]

- **`RoffDiag`**: messages to standard error, built in pieces since
  there are no varargs: `Begin` (the tool's name and ": ") or `Start`
  (nothing), then `String`, `Char`, `Int`, `Octal`, `Hex` (as `%o` and
  `%x`, with a width, a negative number as its unsigned 64-bit form)
  and `Ln`, then `End`, which writes the message in one write. The C
  often makes three or four `fprintf`s of one message; the bytes are
  the same. `Exit` flushes standard output, then exits. `status` is the
  tool's to set.
- **`RoffOut`**: standard output, buffered (8192 bytes), as stdio
  buffers it; the runtime's `Out` writes each call through. Write
  errors are ignored, as the C tools ignore them.

### Phase 2.2: Reading files and finding data [done]

- **`RoffInput`**: a file or standard input as a `Reader` of bytes, by
  `Read` (as `getc`) or `ReadLine` (as an `fgets` loop, with no bound,
  0X bytes counted). It counts newlines read. `Open` gives perror's
  message ("<path>: No such file or directory"). A read error ends the
  file, as `getc`'s `EOF` does.
- **`RoffData`**: the data directories, laid out under the directory
  written in at build time as upstream's `mk.config` lays them out
  (decision 7), less its `doctools` level (Phase 17.6): `tmac`,
  `font`, `font/devpost/postscript`, `nterm`, `hyphen`, `reftools`.
  Since Phase 17.7 the data is under `RoffConfig.DataDir`, the
  helpers (`reftools`, `vfontedpr`) under `LibexecDir`, and refer's
  default index under `IndexDir`; `Command` names an installed
  command with Phase 17.5's prefix. `-F`, `-M`, `TROFFMACS` and the rest
  are each tool's to apply.
- **`RoffConfig`** is generated by `tools/mkconfig`: the makefile
  writes one naming the build tree's `build/lib/poroff` (for `build/bin`
  and the tests) and one naming `$(LIBDIR)`, `$(PREFIX)/lib/poroff`,
  with which `make install` builds the tools it installs, in
  `build/install`. Each is rewritten only when it changes. Since Phase
  13.2, chunk 3, it names the commands' directory too (`build/bin`,
  `$(BINDIR)`), for roffbib, which runs refer and nroff from it as
  upstream's script runs them from `@BINDIR@`. Since Phase 17.7 it
  names `DataDir`, `LibexecDir`, `IndexDir`, `BinDir` and
  `ProgramPrefix` (Phase 17.5), the build tree's being
  `build/share/poroff`, `build/libexec/poroff`, `build/lib/poroff`,
  `build/bin` and no prefix. No data is
  shipped yet: each file comes with the phase that first reads it.

### Phase 2.3: Command lines [done]

- **`RoffArgs`**: the arguments and the environment, whole (the
  runtime's `Args` cuts them to the array given): `Get(i)` and
  `Getenv(name)`, NIL when unset. Options are parsed by each tool, to
  its rules.
- **`RoffStrings`**: `String`, with `New`, `Sub`, `Concat`, `Equal`,
  `Length`; and two C library functions with the C's exact results:
  `Atoi`, as `(int)strtol` on a 64-bit system (a long's overflow held
  at its limit, then cut to 32 bits, so "4294967297" gives 1), and
  POSIX `Basename`, which tbl and eqn take their names from. Both were
  checked against glibc on Fedora (2026-11-23), case by case in the test.

### Upstream bugs found in Phase 2

Found while surveying, in the reference (191015-2e9b0c6) on Fedora,
2026-11-23. Whether poroff reproduces each is settled in the phase that
ports the tool.

- **tbl crashes when an input file can't be opened**: `tbl
  no-such-file` prints "no-such-file: line 1: Can't open file" and "tbl
  quits", then dies of a segmentation fault (status 139). (Phase 4.)
- **troff's name reading tests a constant**: n1.c, lines 1686 and
  1716, test `WARN_INPUT` itself, a nonzero flag, where n9.c, line
  1253, tests `warn & WARN_INPUT`; so those warnings are given whether
  `.warn` asks for them or not. poroff gives them only under `.warn`'s
  input class, as the C means and as groff, which is silent by
  default, agrees (the user's choice, Phase 7.7, chunk 4, #3b).
  (Phase 7.)
- **troff passes `%U` to `vfprintf`**: n9.c, line 1259,
  `errprint("ignoring '%U' in input", wc)`; `%U` is no `printf`
  conversion. t6.c, line 2859, has the same: "no glyph available for
  %U". poroff keeps n9.c's and prints the code in t6.c's (Phase 7.7,
  chunk 1, #1b). (Phase 7.)
- **un2tr's last search reuses its counter**: t6.c, line 2840,
  `i = ufmap(c, i, fp)` sets `i`, the font position of the loop at
  line 2837, to 0 when the font hasn't the code, so the search of the
  special fonts goes from `smnt` to 1 and stays at 1. Fixed in poroff
  (Phase 7.7, chunk 1, #2b).
- **`\N` of a negative code**: t6.c, line 840, `setabs` checks only
  the top of `n`, so a negative code is a character before the
  device's, and then a motion. Fixed in poroff, an error (Phase 7.7,
  chunk 1, #3b).
- **`.bd S F N` with F not found**: t6.c, lines 1785-1802, goes on to
  `bd1` with `j` -1 from `findft` and sets `bdtab[-1]`, before the
  table. Fixed in poroff, which sets nothing (decision 11; Phase 7.7,
  chunk 2).
- **`.asciify` reads `trintab` with a whole `\/`**: n3.c, line 2043,
  indexes `trintab` with `c`, which the lines before leave with its
  font and size when it is `SLANT`, far past the table. poroff reads
  only a code in the table (decision 11; Phase 7.7, chunk 2).
- **`.lg 2` lets three-character ligatures through**: t6.c, `getlg`,
  counts from 1 and returns when `++n > lgn`, so with `lgn` 2 a
  chain's second step (`ffi`, `ffl`) is still taken; the manual
  (doc.tr, line 4927) and groff allow only two characters. Fixed in
  poroff (Phase 7.7, chunk 3, #1b).
- **The ligature tables' C bugs**: `getflig` bounds `from[]` and
  `pb[]` by their size in bytes, not entries, and reads `from[i+1]`,
  never set, for the old numeric form; `addlig` reads
  `fitab[f][LIG_FF-32]` and the like where the code is `NOCODE` as an
  unsigned short; `dellig` frees `lgrevtab[f][-1]`, or through a null
  `lgrevtab[f]`; `movword` reads `lgrevtab[fbits(i)]` at a hyphen
  point inside a character when that font has no table, which would
  crash (read in the C, not run).
  Fixed in poroff (decision 11; Phase 7.7, chunk 3).
- **`\l` of a character of no width**: n9.c, line 147, `length / w`
  with `w` 0 (`a\l'1i` at the end of a line, the newline its
  character) dies of SIGFPE. groff draws nothing, silently; poroff
  draws nothing and says "cannot draw a line of a zero-width
  character" (Phase 7.7, chunk 4, #1b).
- **`\D` reads past a short drawing**: t10.c's `ptout0` reads the
  arguments a drawing should have whether they were given or not,
  writing what an earlier line left there (`a\D'c'b` gives `Dc 15`);
  `\D'e'` leaves its two motions unset, and `\o` writes its 0 past
  `o[NOV]`. poroff reads an argument not given as 0, as groff does,
  and fixes the others (decision 11; Phase 7.7, chunk 4).
- **An unended `\A`, `\T` or `\W` name**: t6.c, `getref`, reads on
  past the line, where `getch` gives newlines (`nlflg`) for ever,
  until `realloc` fails and `np[i] = c` (line 2924) crashes. poroff
  ends the name at the newline, as `\X` ends (decision 11; Phase 7.7,
  chunk 4).
- **A `\W` link over a line end is a Link**: t10.c's `ptout` writes
  the link still open at the end of a line with `_ptlink(linkout,
  links, "Link")` whichever began it, so a `\W` link is a Link there,
  named from the `\T` links by its number (another link's name, or
  nothing). poroff writes a ULink of its own (Phase 7.7, chunk 4,
  #2b).
- **`-m` with `TROFFMACS` set**: a missing package gives no "Cannot
  find library" (n1.c, 254-264: the `TROFFMACS` branch has no `else`),
  and troff goes on, says "cannot open file <TROFFMACS><name>" later,
  and exits 2 without setting any text. Without `TROFFMACS` it says "Cannot
  find library -m<name>" and exits 2 at once. Traced in Phase 7.7,
  chunk 5: `tryfile` leaves the failed path in `mfiles`, and
  `nextfile` can't open it. Kept.

## Phase 3: The small filters [done]

The first tools ported. Each sets the conventions (module layout,
messages, tests, BSD runs) on a small program.

### Phase 3.1: soelim [done]

- `soelim` (151 lines of C): `.so` expansion with the same search and
  messages.

Done 2026-11-23 (poc 0.15.0, Fedora): `src/soelim.Mod`, 13 case tests,
identical to the reference. What the C does that its manual doesn't
say (no options, every argument a file; `.so` only at the start of a
line; what ends a name is dropped and the rest of the line read as a
new line, so `.so a .so b` includes both; `.so` with no name kept as
`.so`; a file that can't be opened copied back as `.so <name>`; `.so -`
reading standard input on from where it stopped) is kept, and listed
in the module's first comment.

- **Upstream: a file that includes itself.** soelim has no limit on
  depth. A file that `.so`s itself fails when it runs out of file
  descriptors: under `ulimit -n 20`, poroff and the reference give the
  same messages and output. With the default limit (Fedora's is 1024 or
  more), both overflow the stack first and die of a segmentation fault
  (139). poroff reproduces this rather than adding a limit.

### Phase 3.2: col [done]

- `col` (654 lines): reverse and half-line feeds for nroff output, its
  options, and wide characters.

Done 2026-11-23 (poc 0.15.0, Fedora, glibc 2.43): `src/col.Mod` and
`src/RoffCtype.Mod`, 22 case tests. `tools/runcase` gained `.stdin`
cases (an empty `<name>.stdin` feeds `<name>.in` on standard input),
since col reads nothing else. Besides the cases, col matched the
reference byte for byte on `nroff -man troff.1`, on `tbl | neqn |
nroff` output, on reverse-feed stress inputs, under every option, and
on 3,000 random inputs under seven option sets (with the Unicode
difference below taken out).

What col learns from glibc, found by probing glibc 2.43 under
`C.UTF-8`, the reference's locale:

- **`wcwidth` and `iswprint`** are glibc's rules over the Unicode data,
  written down in `RoffCtype` and checked for every value from 0 to
  10FFFFH: identical except where the Unicode versions differ (below).
  `iswprint(c)` is `c # 0` and `wcwidth(c) >= 0`.
- **`getwchar`** decodes the old, extended UTF-8: 1 to 6 bytes, up to
  7FFFFFFFH, leads C2 to FD; overlong forms and surrogates are
  refused. A refused byte gives `WEOF`, which col takes as the end of
  its input: everything after it is lost, with status 0. `putwchar`
  encodes the same way.
- **`mbtowc` keeps hidden state.** In SO mode col turns a byte b
  below 80H into the character `mbtowc` makes of b + 80H, one byte at a
  time (so "SO _7" gives U+07F7). glibc keeps an unfinished sequence
  between calls: a byte that can neither begin nor continue one is
  refused and the sequence kept, and the second byte is held to a range
  (after E0 at least A0, after F0 at least 90, after F8 at least 88,
  after FC at least 84, after ED at most 9F, so after ED every later
  byte is refused). `col.Mod` models this; the model agreed with glibc
  on more than 8,000 random sequences.
- **Options** are parsed as glibc's `getopt` parses them: options after
  operands are found, "invalid option -- 'c'" comes before the usage,
  and any operand gives the usage and status 2.

Upstream behaviour kept:

- **A last line with no newline is lost.** col emits a line only at a
  newline, and the end of the input emits only what the ring holds.
  Case `nonewline`.
- **Two "Line too long" messages.** A line longer than 4096 columns
  gives "col: Line too long" and status 2 (case `toolong`).

Differences from the reference, agreed by the user (decisions 8 and
9) and listed in `docs/user/differences.md`:

- **Unicode version.** pounicode has Unicode 18.0; glibc 2.43's tables
  are older. 13,007 code points (51 ranges) assigned since are
  printable for poroff's col and not for the reference's, whose col
  drops them. Case `unicode18`.
- **Overflowing the line buffer.** Many characters stacked in one
  column by backspaces or reverse feeds make the C's `wsinsert` write
  past `lbuff`: undefined behaviour, which on Fedora ends in glibc's
  "free(): invalid pointer" and status 134, or in wrong output. poroff
  stops with "col: Line too long." and status 1, the message and
  status the C gives when it catches the same overflow elsewhere
  (`incr`). Over 900 long-line runs, poroff differed from the
  reference only where the reference aborted. Case `overflow`, whose
  input aborts the reference.

### Phase 3.3: checknr [done]

- `checknr` (637 lines): macro and font/size pairing checks, its `-a`,
  `-c`, `-s`, `-f` options.

Done 2026-11-23 (poc 0.15.0, Fedora, glibc 2.43): `src/checknr.Mod`, 26
case tests. As first ported, keeping the C's bugs, checknr matched the
reference byte for byte on about 30 hand probes (the options, several
files, a missing file, a directory, standard input) and on 6,000
random runs (four seeds of 1,500: random lines of requests, escapes
and bytes, under random options), except where the C's behaviour is
undefined (decision 9). Of those runs the reference segfaulted on 269;
on every one poroff matched the reference run under `setarch -R`. With
three of the bugs then fixed (decision 10), 6,000 more random runs of
newline-ended lines, without NULs or the commands the C misses,
differed from the reference only where the reference crashed (89) or
poroff reported an unmatched `\s0` or `\fP` (417).

What the C does, which `checknr.Mod` keeps:

- **Messages go to standard output.** The usage and the "Only 50 known
  pairs allowed" and "Only 500 known commands allowed" limits exit 1,
  as perror on a file does; everything else exits 0.
- **Options are read as the argument strings laid end to end** in
  memory: `-a` and `-c` read their list from the option's fourth
  character on, so a bare `-a` or `-c` takes the next argument as its
  list (case `opt-c-next`), and `-s` turns off `\f` checking too,
  through a short-circuited `++i`. As the last argument, the C reads
  on into `environ[0]`; poroff takes an empty list (decision 9, case
  `opt-c-last`).
- **NULs end a line** for the request checks, as the C's string
  functions see it (case `highbytes`).

Upstream bugs found, which poroff fixes (decision 10, listed in
`docs/user/differences.md`):

- **The table of known commands is not sorted** (".lc_ctype" follows
  ".lhang") but is searched by binary search, the first character
  compared as a signed char and the rest unsigned, as `strcmp`; so some
  commands in the table are reported unknown. poroff sorts it (case
  `unknown`).
- **`getline`'s buffer is reused** without being cleared, and where a
  line ends just after a backslash, `\s` or `\f`, the C skips the 0X
  and reads on into what an earlier, longer line left: `\s` at the end
  of the last line can report an older line's size, and `.de` with no
  name at the end defines what the buffer held. poroff stops at the
  line's end or a NUL, and `.de` with nothing after it is an illegal
  define (cases `stale`, `stale-f`, `define-eof`).
- **The stack is read below its bottom.** An unmatched `\s0` or `\fP`
  first reads `stk[-1]`, whose `opno` is 0 (`SZ`), so a first
  unmatched `\s0` was silent and what opened after it went unreported;
  a second reads `stk[-2]`, which under ASLR is unmapped (status 139).
  poroff reports each (cases `underflow`, `underflow2`).

### Phase 3.4: The first run on the BSD hosts [done]

- `gmake test` on all six hosts. Write down in AGENTS.md how to run
  there, with anything specific to poroff.

Done 2026-11-23 (poc 0.15.0 (39d2137) on every host): `gmake test`
passed on all six BSD hosts, as on
Fedora: the unit tests and the case tests of checknr, col and soelim,
with make's status 0 and no `FAIL` or `assertion failed` line; the two
i386 hosts built with `-opt 2`. Run first with 23 + 22 + 13 cases,
then again with 26 + 24 + 13 once decision 10's fixes and the
`.differs` cases were in.
AGENTS.md, "Testing on the BSD hosts", says how to run there.

- **pounix was missing** on all six: only Fedora had it for `-OC`, so
  the first run failed to build (`UnixFiles`, `UnixErrors`). With the
  user's agreement it was tested and installed on each (its HEAD,
  fd77666), its `gmake test` passing everywhere, on arm64
  for the first time.
- **checknr on arm64** passes the expected outputs made with x86's
  signed `char` (Phase 3.3), as intended: poroff's rule doesn't
  depend on the host.

## Phase 4: tbl [done]

### Phase 4.1: Reading tables

- Options, the format section, data lines, `T{ … T}` text blocks,
  continuation of formats (`.T&`).

Written 2026-11-23: `TblInput` (te.c, t1.c's swapin, input and
messages), `TblTable` (the table and the questions asked of it: t..c,
t5.c, tu.c, ti.c), `TblSpec` (t3.c, t4.c: options and formats),
`TblRead` (t5.c, t6.c: data lines, spans, permute).

### Phase 4.2: Writing troff

- Column widths, spans, rules and boxes, `allbox`, `expand`, numeric
  alignment, the registers and diversions tbl's output uses.

Written 2026-11-23: `TblTroff` (tf.c, tg.c: what tbl writes around a
table and for text blocks), `TblWidth` (tb.c, tc.c, t6.c: checkuse,
choochar, maktab), `TblLine` (tu.c: rules), `TblVert` (tv.c: vertical
lines), `TblPut` (t8.c, t7.c: one row), `TblRun` (t7.c: the table),
and `src/tbl.Mod` (t1.c, t2.c).

### Phase 4.3: The tbl corpus

- Upstream's `test/tbl` cases and `tbl.doc`, as case tests.
- The output checked through the reference troff and dpost too, since
  tbl's output is only correct if troff renders it.

Upstream's `test/tbl` files and the manuals are run by `make compare`
from a copy of its tree (`test/corpus.txt`) rather than copied into
`test/cases`, which holds poroff's own cases. The troff and dpost
stages of the corpus wait for those tools (Phases 6 to 8); since tbl's
output is the reference's byte for byte, what the reference troff
makes of it is the same.

State on 2026-11-23 (poc 0.15.0, Fedora, glibc 2.43), before the
behaviours below were raised: `make test`
passes, with 25 tbl cases (21 made with the reference, under no
option, `-g`, `-Tlocale` and `-Tlp`, standard input, errors, 30
columns, 80 text blocks; 4 `.differs`). `make compare`: 25 of 25 corpus
runs the same (upstream's 4 manuals under `-g` and `-Tlocale`, its 16
`test/tbl` files). By hand, all 23 of upstream's files with a table
(those, `tbl.1`, `mdoc.7`, `expand.nr`) under each of the four option
sets, standard input, several files with options between them: the
same as the reference. Still to do: `-me`, `-ms` and `-mm`, which read
the macro packages (Phase 8.5); the odd behaviours the modules keep
(each module's first comment, "What the C does"), to be raised with
the user one at a time.

`gmake test` passed on the six BSD hosts
on 2026-11-23 (poc 0.15.0), with the 25 tbl cases: make's
status 0, no `FAIL` or `assertion failed` line.
Again after the odd behaviours were settled (aa4bd17), on all six on
2026-11-23 (poc 0.15.0): status 0, no `FAIL` or `assertion failed`
line, tbl 52 of 52 cases (checknr 26, col 24, soelim 13).

Upstream bugs found, which poroff fixes (decision 11; those whose
output shows it are in `docs/user/differences.md`, with their cases):

- **A file that can't be opened** is read as a null stream after its
  message, and tbl crashes (status 139), losing its output. poroff
  exits 1 (case `missing`).
- **A text block in a column of rules**: makeline takes the block's
  number as the address of a string, and tbl crashes. poroff draws the
  rule, and drops the block (case `text-in-rule`; below, "Odd
  behaviours").
- **A font whose name begins with a byte from 128 up** is taken as no
  font by wide, puttext and funnies, which test the first byte, a
  signed char, for > 0: the width is measured in the wrong font and
  the font isn't changed back. poroff treats it as the font it is
  (case `font-high-byte`).
- **An escaped newline on the last line of an unended table**: gets1,
  at the end of the input, leaves the line unterminated after dropping
  the backslash, so the backslash it removed is read back. poroff
  drops it (case `fold-at-eof`).
- **A text block not ended by `T}`**: the rest of the line after it is
  taken from what the line buffer held.
- **The per-line arrays are kept from one table to the next**, and
  loops that run past a table's last line (drawvert's, among others)
  read what an earlier, longer table left. Each table starts them
  empty, and the loops stop at its end.
- **The per-line arrays grow by too little** when a row with no
  entries comes at the end of their room, and are written past their
  end; and such a row's entries are read and written through null
  pointers.
- **An unclosed parenthesis in the options line** is read past the
  line's end; an option value of more than 23 bytes, a font, size,
  spacing or width at its longest, or a column separation of more than
  9 digits, is written past its buffer; a separation before the first
  key letter is written before the start of its array; a shorter font
  name keeps the end of a longer one before it.
- **ifline reads past the end of the entry `\`** (no effect on the
  output).
- **A decimal point or delimiter byte from 128 up never matched**, and
  a byte 0FFX put back read as the end of the input (signed chars).

Odd behaviours raised with the user one at a time (decision 10), and
what was decided:

- **An x column in a table of ten columns or more** (2026-11-23): the
  C's morecols, growing the columns at the tenth, runs initspec on the
  new ones, which sets xcolflg, the count of x columns, to 0. An x
  before the tenth column is forgotten, and with a later x the spare
  width is divided by one and given to each. Fixed: xcolflg is reset
  once for each table, by GetSpec (case `x-past-ten`, a `.differs`;
  differences.md).
- **A vertically spanned number moves by the wrong column's `t`**
  (2026-11-23): putline sets cmidx (whether to move to the span's
  middle) only where it writes a whole entry, so the left part of a
  split number (n or a) moves up by the last column's and back down by
  its own. The number lands in the wrong place and the rest of the row
  is moved; in a boxed `l nt l` table the last entry falls below the
  box. Fixed: cmidx is set from each column's own format (case
  `vspan-number-top`, a `.differs`; differences.md). ip, the row
  before, is kept from column to column as in the C, which is harmless:
  it is the same row for every column.
- **The font saved before every row** (2026-11-23): putline writes
  `.nr 31 \n(.f`, saving the font so an entry in a font of its own can
  set it back (`\f\n(31`), when chfont is set; chfont ors in the font
  names' addresses, never 0, so it is set for every row with an entry.
  Harmless when typeset, but the user chose to fix it: poroff saves the
  font only before a row that writes `\f\n(31` (TblPut's Restores,
  which follows putline's column loop). Since this changes nearly every
  table, the reference's output has the same lines dropped by
  `tools/reffix` before it is compared ("Testing"); the 21 cases made
  with the reference were made again through it, losing 143 lines, all
  `.nr 31 \n(.f`, and a new one, `font-rows`, has rows that keep it.
  `make compare`: 25 of 25 the same. Typeset by the reference troff
  and dpost, poroff's output and the reference's give the same
  PostScript for upstream's `tbl.doc` (with `-ms`) and its
  `quickstart`, `just` and `fonts` manuals (Fedora, poc 0.15.0).
- **A text block in a column of rules leaves `.nr 37 ` unended**
  (2026-11-23): funnies writes `.nr 37 ` and then the indent for the
  column's format letter, searching up the column for one; a column of
  rules has none, so the line is left open, the next request (`.in
  +\n(37u`) runs onto it, and the block is printed over the next
  column. putline has already said "Data ignored on table line" for
  it. Only poroff showed this, since heirloom's tbl crashes first (the
  makeline bug above). GNU tbl 1.25.0 drops the block, with "ignoring
  non-empty data entry using '_' column classifier", as heirloom drops
  any other entry there. The user chose to drop it, with a warning:
  poroff keeps the C's "Data ignored" message, and TblPut's Ignored,
  following putline's column loop, keeps the block out of the row's
  `.ne`, its height and funnies. Typeset by the reference troff and
  dpost, the row is the rule and the next entry (case
  `text-in-rule`). The user also asked that the message name the
  column: poroff's reads "Data ignored on table line 1, column 2", the
  column counted from 1, for any entry ignored in a column of rules
  (case `data-in-rule`, a `.differs`: the reference's standard output,
  poroff's standard error; differences.md). Its line was changed later
  ("Data ignored on table line", below).
- **GRAPICS** (2026-11-23): getcomm's options each have a lower- and an
  upper-case spelling, but the upper case of `graphics` is `GRAPICS`
  (so since upstream's first commit), so `GRAPHICS;` is an "Illegal
  option" and the table is left as text. The option is heirloom's own
  (CHANGES_GR; not in tbl.1 or doc/), and GNU tbl 1.25.0 has neither
  spelling. The user chose to take both, warning of the misspelling:
  `GRAPICS` gives "Misspelled global option GRAPICS taken as GRAPHICS"
  on standard error, not an error, and the table is made. Cases
  `graphics-lower` (made with the reference), `graphics-upper` (a
  `.differs`, the same output as `graphics`), and `grapics` (a
  `.differs`: the reference's standard output, poroff's warning).
- **`left`** (2026-11-23): getcomm takes `left` with no flag behind it,
  so it does nothing; a table is at the left margin anyway, and
  `center, left` and `left, center` are both centred. Upstream added
  it in 462b31d (2016, "tbl: Don't quit on error"), for man pages. It
  has no upper case, so `LEFT;` is an "Illegal option". GNU tbl 1.25.0
  has neither. The user chose to take `LEFT` too, and warn of both:
  "Global option left does nothing" (or `LEFT`, as written). Cases
  `left` (a `.differs`: the reference's standard output, poroff's
  warning) and `left-upper` (`center, LEFT`, a `.differs`: the same
  output as the reference's for `center, left`).
- **`tab` and `decimalpoint` with no character** (2026-11-23): getcomm
  sets an option's variable to 1, then to the first byte between its
  parentheses if there is one, so `tab()`, `tab`, `decimalpoint()` and
  `decimalpoint` set the tab or the decimal point to byte 1, silently:
  the data's tabs separate nothing, or numbers align by their last
  digit. GNU tbl 1.25.0 reports each as an error and keeps the
  default. The user chose to ignore the option, with a warning,
  "Global option tab needs a character in parentheses; ignored" (the
  option as written). `delim()`, no delimiters, is kept, without one.
  Case `tab-empty` (a `.differs`; its output is the reference's for
  the same tables with no options, but for line numbers).
- **delim's second byte not reset** (2026-11-23): getcomm resets the
  options' variables, but delim sets two and only delim1 is in its
  table, so delim2 is kept from the last table with delim. Harmless:
  ineqn, its only reader, compares with it only after delim1 has
  opened an equation, and delim1 is reset. Reset anyway, as
  recommended. Found with it: `delim(x)` sets delim2 to 0, so an
  equation opened at `x` never closes and no point after it splits a
  number; `delim(xyz)` uses `xy`; both silently. GNU tbl 1.25.0 reports
  both as errors. The user chose warnings: one byte is ignored, "Global
  option delim needs two characters; ignored"; more than two use the
  first two, "Global option delim takes two characters; the rest
  ignored" (the option as written). `delim()` is kept, without one.
  Case `delim-chars` (a `.differs`; its output is the reference's for
  `delim()` and `delim($$)` in its place).
- **Length limits in the format** (2026-11-23): a font name without
  parentheses has two bytes at most (`fCWI` is CW, then I for italic,
  as GNU tbl reads it too); within them up to 100, but only two are
  written (`\f(%.2s`), so `f(CWI)` is CW, silently. A size or spacing
  over 20 bytes, or a width over 100, is an error and tbl quits (GNU
  tbl 1.25.0 takes them). A size over 36 is "unreasonable" and tbl
  quits (GNU tbl takes up to 99). The user chose to keep the syntax
  and limits, warn of the dropped font bytes ("font name CWI longer
  than two characters; only CW used"; troff 2e9b0c6 in its default
  mode doesn't read `\f[CWI]`), and take a size over 36 with a warning
  ("point size 40 unreasonable; used"). Found with it: troff's `\sN`
  reads two digits only when the first is 1-3, one after a sign, so
  the C's `\s40`, `\s-40` and `\s+12` (it checked only atoi > 36)
  were sizes 4, -4 and +1 with a digit left in the text; poroff writes
  such a size `\s[N]`, which troff 2e9b0c6 reads whole (checked).
  Case `font-size-long` (a `.differs`).
- **"tbl quits", and goes on** (2026-11-23): heirloom's error() prints
  the message and "tbl quits", but returns; tableput gives up the table
  and tbl goes on from the next line. The table's remaining lines are
  then text (the entries print), the `.nf` it wrote is never undone
  (the rest of the document is unfilled; checked with troff 2e9b0c6),
  and the exit status is 0. GNU tbl 1.25.0 says "giving up on this
  table region", drops the table's lines to `.TE`, and also exits 0.
  The user chose: skip the table's lines to `.TE`, restore fill mode
  and the line number (`.35`, `.lf`, the `.TE` line, restline), say
  "error in table, skipped." in place of "tbl quits", and exit 1 if a
  table was skipped. A `.TE` read as a format line ("no
  specification") is found too: the dot is put back. Messages that
  give up nothing (a read error, "too much backup", "unexpected EOF",
  each followed by the table's own error) drop "tbl quits"; "Can't open
  file" keeps it, as tbl does quit. Typesetting checked: the skipped
  table's text is gone and what follows is filled. Cases `empty`,
  `errors`, `unended` (now `.differs`, status 1).
- **Vertical lines across pages** (2026-11-23): in a table that runs
  over pages (`.TS H`; ms calls T# at each page's foot), deftail's
  set-up of the line registers and T#'s reset of them (t7.c 131, 144)
  and endoff's clearing (tf.c 53) loop over MAXHEAD (the format lines
  there is room for: 10, 20, ...), not the table's lines, so a line
  begun at data line MAXHEAD or later is never reset: on page 2 and
  on it was drawn from where it began on page 1 (90 rows, a `l | l`
  from row 13: no line by rows 54 to 65 of page 2). endoff also
  clears `#` and 'a' plus the line's number, not its register. And T#
  moves every line's start to #T, the table's top on the page, before
  drawing it, even one not yet begun when #T was marked: on page 1 a
  line begun at row 6 was drawn from row 2. ms's `.TH` marks #a to #f
  itself, so the registers can't tell whether a line has begun. GNU
  tbl 1.25.0 is right on both pages: it counts the rows passed and
  moves only the lines begun before the last page break. The user
  chose to fix all three. Each loop runs over the table's lines; a
  line with only rules (and troff requests) above it is done as
  before; any other has a register `&` and its letter (tbl's own `^a`
  ... are for vertical spans), 0 before it begins, 1 once it has (by
  its `.mk`), 2 after a page's T#; T# moves it to #T only at 2, and
  draws it only when not 0. endoff clears each line's own register,
  and `#a` as before when the first line had another (mm tests #a).
  Checked with troff and dpost 2e9b0c6 under `-ms`: both tables right
  on both pages. The 9 corpus runs whose tables have such a line
  (title rows above the lines) now differ from the reference's text,
  but troff and nroff 2e9b0c6 make the same output, byte for byte,
  of poroff's and the reference's (all 7 test/tbl files and doc/troff
  under `-g` and `-Tlocale`). Cases `vline-late`, `vline-past-maxhead`
  (`.differs`); `dbox-expand` and its three option variants are now
  `.differs` too. The user then chose (2026-11-23) to have
  `tools/compare` check this itself: a corpus line may end
  ` ==> <setter>`, and a run whose text differs but whose standard
  error and status are the same is "same when set" when the setter,
  with the reference first on `PATH`, makes the same output and
  diagnostics of both. `make compare`: 25 of 25 the same, 9 of them
  when set; a tbl that changes a word in the text still gives DIFF.
- **Text block names** (2026-11-23): t0.c's texstr, the characters
  that name text blocks' diversions (`x+`) and registers (`x|`, `x-`),
  has `WYXZ` for `WXYZ`, a typo there since upstream's first commit,
  so blocks 50 and 51 are `Y` and `X`. The names only need to be
  distinct, and are; untext removes them by the same string; troff
  sets the same. GNU tbl names them by row and column (`3tbd0,0`).
  The user chose to keep it: poroff's texstr is the same, and its
  output the reference's, byte for byte.
- **Line numbers in messages** (2026-11-23): te.c's gets1 adds 1 to
  iline before reading a line, get1char after a newline, so while a
  format line is read a byte at a time iline is its number, but once
  a line has been read whole it is the next line's. The `.lf` lines,
  `table-at-line-`, "too wide" and "Data ignored" subtract 1; the
  options line's messages ("Illegal option", "Misspelled global
  option") and "Too many text block diversions" don't, so they name
  the line after (an options line 2 is "line 3"), and so did
  poroff's own option warnings. GNU tbl 1.25.0 names the options line.
  The user chose to fix the messages, not the counter: they name
  TblInput.LastLine, iline - 1. Standard output is unchanged. Cases
  `option-misspelled` (new) and the option cases' `.err`
  (`errors`, `grapics`, `left`, `left-upper`, `tab-empty`,
  `delim-chars`); `make test` 40 of 40, `make compare` 25 of 25 (9
  when set) on Fedora.
- **A double vertical line's two strokes** (2026-11-23): tv.c's
  drawvert never clears exb, ext and vm between the two strokes, but
  both strokes set them from the same rows, column and tables
  (midbar, fullbot, allh, instead, which only read), so the second
  gets the same values either way. Not a behaviour; TblVert's note
  now says so. No change to output.
- **`e` carried to later tables** (2026-11-23): t4.c's initspec
  clears evenup for each table but nothing clears evenflg, so every
  table after one with `e` writes t6.c's `.nr 38 0` and then nothing,
  as no column is marked; 38 (TMP) is set by `.nr 38 1n` before it is
  read, so it sets the same. GNU tbl keeps no state between tables.
  The user chose to fix it: GetComm clears evenflg with the other
  per-table flags (not InitSpec, which `.T&` runs too). Case
  `even-reset` (`.differs`): the plain table loses the line, the
  `.T&` table keeps its evening, and troff 2e9b0c6 sets it the same
  as the reference's output. `make test` 41 of 41, `make compare`
  25 of 25 (9 when set) on Fedora.
- **Joined lines in a table** (2026-11-23): te.c's gets1 joins a
  table line ending in an odd number of backslashes to the next, but
  counts them with `s>p`, never the line's first byte, so a line of
  backslashes alone is one short: `\\` is joined (a one-column table
  of `\\` and `x` gives the entry `\x`, which troff reads as the
  `\x` escape, losing both rows), `\` and `\\\` are not. GNU tbl
  1.25.0 joins any line ending in a backslash, odd or even, but not
  `\` alone. linstart itself is right; the C leaves it set after a
  table it gives up, already fixed by poroff's Skip (RestLine). The
  user chose to count every backslash. Case `backslash-lines`
  (`.differs`): every row as troff reads it under nroff 2e9b0c6.
  `make test` 42 of 42, `make compare` 25 of 25 (9 when set) on Fedora.
- **Data ignored on table line** (2026-11-23): t8.c's putline,
  called after the whole table is read, names iline - 1, the `.TE`
  line, and the row's index among the table's lines (rules and
  requests counted), so neither finds the entry: three ignored entries
  on lines 9 to 11 are all "line 12", "table line 4, 5, 6". GNU tbl
  1.25.0 names each entry's line ("9: error: ignoring non-empty data
  entry using '_' column classifier"). The user chose to name the
  entry's own line and drop the row index: TblRead keeps, in
  TblTable's srcline, the line each table line began on (TblInput's
  first, before any joins), and the message reads "line 9: Data
  ignored in column 2". Standard output is unchanged. Cases
  `data-ignored-lines` (new, `.differs`), and the `.err` of
  `data-in-rule` and `text-in-rule` (each now line 3, the entry's,
  not the `.TE`'s); differences.md. `make test` 43 of 43, `make
  compare` 25 of 25 (9 when set) on Fedora.
- **A last line with no newline** (2026-11-23): te.c's gets1 reads
  up to a newline, changing file on the way, so a file's last line
  with no newline runs into the next file's first (a row's entry `b`
  and the next file's `c<tab>d` make `bc`; `tail` and a next file's
  `.TS` make `tail.TS`, troff's text, losing that table), and at the
  end of the last file it is dropped, with no message. GNU tbl 1.25.0
  ends the line with its file and keeps the last one (it doesn't let
  a table go on into the next file: "premature end of file"). The
  user chose to end the line with its file: TblInput's Getc gives a
  newline at the end of a file whose last byte isn't one, so Gets1,
  Get1char and Rest all see it; a table still goes on into the next
  file. A file with no final newline now gives what it would with
  one (checked against the reference for an unended table and a
  format split across files). Cases `eof-row`, `eof-table` (the first
  file named in `.args`, a `.inc`) and `eof-last`, all `.differs`,
  each set by nroff 2e9b0c6 as intended; differences.md. `make test`
  46 of 46, `make compare` 25 of 25 (9 when set) on Fedora.
- **A format whose last line is all rules** (2026-11-23): t5.c's
  gettbl, finding a data line's format line has no entries (nodata),
  gives it a row of its own (the rule) and moves the line to the next
  row, adding 1 to the format line count; at the last format line
  that count goes past it, to a line initspec cleared to `l` with no
  font. So `rI rI` then `_ _.` draws a rule before every data line
  after the first and sets them `l`, roman; with `_ _ |.` (whose
  extra column is `l`, so not nodata) the entries are "Data ignored"
  and the rows lost. Not a memory bug: the line read is in range and
  cleared. GNU tbl 1.25.0 refuses it, "last row of format is all
  lines", naming the line after, and gives up the table; on case
  `format-all-rules`, after refusing the `.T&`'s format, it aborts,
  "free(): invalid pointer" (a GNU bug). The user chose GNU's way: TblSpec's ReadSpec, at the
  format's end, gives "last line of format is all rules" at its last
  line (LastLine) and fails, so the table is given up (Skip). Its
  AllRules counts every column but the one a closing `|` adds
  (rightl), as GNU tbl does; a short line's missing columns are `l`,
  so `l l` then `_.` is still set, by both. Each variant checked
  against gtbl: `_ _`, `= =`, `_ _ |`, `| _ _ |`, `l l |` then `_ _`,
  `l l, _ _`, `_ _ |` alone, a `.T&` all rules: refused; `_ ^`, `_`,
  `l l l` then `_ _`: set. Case `format-all-rules` (`.differs`,
  status 1), since renamed (below). `make test` 47 of 47, `make
  compare` 25 of 25 (9 when set) on Fedora.
- **A format whose last line has `^`** (2026-11-23): nodata counts
  `^` as no entry too, so a last format line of `^ ^` gives the same
  misplaced rows (empty, not rules) and plain-`l` lines, poroff and
  the reference alike; with `_ ^` the reference crashes
  (segmentation fault), and poroff lost entries (`longer`, `b`)
  without a message. GNU tbl 1.25.0 keeps only the first data line
  with `^ ^`, dropping the rest silently, and with `_ ^` gives
  "ignoring non-empty data entry" and garbled rows. The user chose to
  refuse any last line with no entry: TblSpec's NoEntries (was
  AllRules) counts `^` too, and the one message is now "last line of
  format has no entries". `^` alone in two columns, and `^ l` then
  `l ^`, are unchanged. Case `format-no-entries` (was
  `format-all-rules`, two tables added: `^ ^`, `_ ^`; `.differs`,
  status 1). `make test` 47 of 47, `make compare` 25 of 25 (9 when
  set) on Fedora.
- **An unknown `-T` name** (2026-11-23): t1.c knows `X`, `lp` and
  `locale` and ignores any other name silently; the reference
  (191015-2e9b0c6) gives `-Tfoo`, `-Tutf8` and `-Tps` the output of
  no `-T`, status 0. A bare `-T` takes the next argument, even a
  file, as its name. GNU tbl 1.25.0 has no `-T` ("invalid option",
  status 1). The user chose to warn and go on: TblInput's Swapin
  writes 'tbl: unknown -T name "<name>", ignored' and the output is
  unchanged; the bare `-T` is left alone. Case `unknown-T`
  (`.differs`).
- **Option arguments not checked** (2026-11-23): t3.c's getcomm takes
  an argument in parentheses on any option and uses what it can:
  `box(x)` and `center(9)` drop it, `tab(:::)` uses `:`, and
  `linesize(x)` writes `.nr 33 x`, all silently in the reference
  (191015-2e9b0c6). Bytes that aren't letters are skipped (`box2`,
  `box 9 center`), which TblSpec's header had wrong ("box2 ... an
  illegal option"; corrected). GNU tbl 1.25.0 reports each bad
  argument as an error but sets the table, and also skips the
  separators. The user chose errors: TblSpec's BadArg gives "Global
  option <name> takes no argument", "... takes one character" (tab,
  decimalpoint) or "... needs a number" (linesize: sign and digits),
  and the table is given up. Case `option-args` (`.differs`, status
  1); its three accepted tables match the reference byte for byte.
  The user then made the earlier warnings errors too, for one rule
  for every bad argument: `tab()`, `tab`, `decimalpoint()` and
  `decimalpoint` ("... takes one character"), and `delim` with one
  byte or more than two ("... takes two characters"), replacing the
  decisions above for `tab-empty` and `delim-chars`. `delim()` is
  still no delimiters. Both cases regenerated (now status 1);
  `tab-empty` gained a table each for `DECIMALPOINT` and
  `decimalpoint()`, as a line stops at its first error.
- **A table that runs from one file into the next** (2026-11-23):
  tbl reads its files as one stream, so `.TS` in one and `.TE` in a
  later one (or a format, or rows, split between them) make one
  table, and the next file's `.ds f.` and `.lf 1` are written in the
  middle of the table's output, before its rows; the reference
  (191015-2e9b0c6) sets it correctly through its nroff, status 0, no
  message. GNU tbl 1.25.0 ends the table at its file's end ("premature
  end of file") and sets the rest as text. The user chose to keep
  heirloom's behaviour: it is not a bug, and the output is right.
  Case `span-files` (from the reference, no `.differs`).
- **A double rule drawn once on terminals** (2026-11-23): tu.c draws
  `=` and `doublebox` as two `\l` rules a point above and below, which
  nroff can't separate, so through `nroff | col` they overstrike as one
  underline (`=` like `_`, `doublebox` like `box`); `-Tlp` gives `=`
  and `+`, `-Tlocale` `═` and `╔ ╗ ║`. poroff's output is the
  reference's (191015-2e9b0c6) byte for byte, with and without `-T`.
  In passing: with `-Tlp`/`-Tlocale` a double box's left corners are
  overstruck on the rule's first character (`=` BS `+`), the corner
  winning; the same in both. GNU tbl 1.25.0 draws `=` as one rule like
  `_` on `-Tascii`/`-Tutf8`, and `doublebox` as two boxes a line
  apart. The user chose to keep it: it is right for troff, tbl can't
  tell which formatter reads it, and `-Tlp`/`-Tlocale` are the fix.
  To say so in poroff's tbl man page, when it is written.
- **At most 3858 text blocks** (2026-11-23): tg.c gives up a table
  at text block name 4096, "Too many text block diversions", because
  tc.c's point() takes 4096 and up for a pointer, the C keeping a
  block's name number in its entry's string pointer. The reference
  (191015-2e9b0c6) sets 3800 one-line blocks and refuses 3900; GNU tbl
  1.25.0 sets 3900. The user chose to remove the limit: TblTroff's
  MaxName and the message are gone, and TblRead no longer checks for
  GetText's NIL. Checked by hand: 3858 blocks, byte for byte the
  reference's; 4000 blocks (names to 4237), status 0, all 4000 and
  the text after the table set by the reference nroff. No case: its
  expected output would be about 2 MB.
- **Control lines matched by prefix** (2026-11-23): ts.c's cprefix
  takes any line beginning ".", blanks and the name, so in the
  reference (191015-2e9b0c6) `.TEXT` in a table ends it, `.TSX` begins
  one, `.T&foo` reads a format; and t5.c takes `.TC` as `.T&`,
  undocumented. GNU tbl 1.25.0 doesn't take `.TEXT` or `.TSX`, nor
  `.TC`, nor a blank after the "."; it does take `.T&foo`. The user
  chose whole names and no `.TC`: TblRead's IsRequest (was Cprefix)
  needs a blank or the end after the name, and the blanks after "."
  are kept. Case `tbl/control-names` (`.differs`), its output set by
  the reference nroff as expected.
- **A spanning entry widens all but the last column** (2026-11-23):
  t6.c divides what a spanning entry needs beyond its k+1 columns by
  k and adds it to the first k; the last keeps its own width. GNU tbl
  1.25.0 shares it among all of them. The user chose GNU tbl's way:
  TblWidth's Spanned divides by k+1 and widens all k+1 (and the last
  one's numeric part, if it has one). `tools/reffix tbl` makes the
  same change in the reference's output (the divisor, and the last
  column's ".nr" lines), so `box-center` and `stdin` are still made
  with the reference; the four `dbox-expand` `.differs` cases were
  updated by hand (only those lines changed); new case `span-even`,
  from the reference through reffix. `make compare`: 25 of 25, 9 when
  set, as before. Checked by hand under `-Tlp` with the reference
  nroff: each column of a wide heading's span equal.
- **Lower-case hex in two `\U` names** (2026-11-23): tu.c's udbdc
  spells ├ and ┼ `\U'251c'` and `\U'253c'`, the rest upper case.
  heirloom troff's setuc reads the hex with strtol, base 16, so case
  doesn't matter: the reference (191015-2e9b0c6) nroff sets
  `\U'251c'` and `\U'251C'` both as ├, and troff writes the same for
  both. GNU troff 1.25.0 has no `\U` (its `\[u251C]`), and GNU tbl
  doesn't use it. The user chose to keep the C's spelling, so
  `-Tlocale` output stays the reference's byte for byte. **For
  Phase 7 (troff):** `\U` must take hex digits in either case, as
  setuc does.

Rechecked 2026-12-07 on Fedora with poc 0.17.0 (5927bcaa), after `make
clean`: `make test` exits 0, every unit test `ok` and all 115 case
tests passed (soelim 13, col 24, checknr 26, tbl 52), no `FAIL` or
`assertion failed`; `make compare` 25 of 25 the same, 9 of them when
set, as under 0.15.0. The same day, `gmake test` on the six BSD hosts, each
with poc 0.17.0 (5927bcaa): make's status 0 on each, no `FAIL` or `assertion
failed`, all 115 case tests passed on each.

## Phase 5: Fonts

The fonts that troff and dpost share, as library modules usable by
both.

### Phase 5.1: Device descriptions and text font files [done]

- `DESC` and the text font files of `devps`, `devpost` and `devhtml`:
  resolution, sizes, font positions, character tables, ligatures,
  kerning pairs.

Done 2026-12-07 (poc 0.17.0, Fedora and the six BSD hosts).
`RoffDev`, from `makedev.c` (`readdesc`, `readfont`, `getlig` and the
`mfile` readers) and `dev.h`, CDDL. It reads into records, where the C
packs a byte block for troff's `ptinit` and dpost to cast. A font file
whose `name` ends in `.afm` (every one of devps's) is left to the AFM
reader (5.2), as `ptinit` leaves it to `loadafm`.

Tested against the C itself. `tools/devdump.c` (CDDL) includes
upstream's `makedev.c` whole and prints what `readdesc` and `readfont`
build. `RoffDevDumpTest` prints RoffDev's tables in the same form,
naming itself `devdump` in its messages. Values are printed `& 0377`
and names whole, so the two agree wherever #1 and #2 below don't
apply. `tools/mkdevdump SRC` builds devdump from upstream's source (on
Fedora only) and writes `test/RoffDevDumpTest.expected` and `.errors`.
It runs over devpost, devps, devpslow, devpsmed and devhtml as
installed (`build/lib/poroff`), and over small devices in `test/dev`
that try each command, the messages, and broken files.
`RoffDevTest` checks what devdump can't show: the agreed differences,
the memory-bug fixes and the reports.

Memory bugs fixed (decision 11). These are writes past a fixed array:
more than 60 `fonts` in `DESC` (`fname[NFONT]`), more than 100
`sizes`, more than 512 charset names (`chtab[NCH]`) or 2560 bytes of
them, and a font of 255 characters or more (`width`, `kern`, `code`).
A one-byte character name outside ASCII indexed `fitab` below its
start; it is passed over. These are reads past the buffer or of stale
data:
- `skipline` read past the buffer's end when a file ended in a word
  with no newline. It now stops at the end.
- A character line cut short by the end of the file took its missing
  kern and code from an earlier line. They are now 0.
- White space after a font's charset made an empty last word. The C
  took that as a character with no name, with "not in charset" and
  stale values. It now ends the charset.

Also not as the C, and invisible against the reference:
- A directory named as a font can't be read on any host. On Linux
  (Fedora) the C's `read` fails, but on NetBSD it reads the directory's
  bytes, so RoffDev checks for a directory first
  (`RoffInput.IsDirectory`).
- Each `ReadDesc` forgets the fonts read before. The C's static `Font`
  starts empty in each process, and troff reads one `DESC`.

Verified 2026-12-07, poc 0.17.0: `RoffDevDumpTest`'s output and
messages are devdump's, byte for byte (1254 lines and 29 messages),
and `RoffDevTest`'s 19 checks pass on Fedora. `make test` passes on
Fedora and on all six BSD hosts.

The odd behaviours, settled by the user (2026-12-07):

1. **Values over 255** (#1b). The C keeps each width, kern and code in
   a `char`, read back with `& 0377`, so 300 is 44. No shipped font
   has one (the largest is devpost's `S`, `LH` at 210). poroff keeps
   the whole value, as GNU troff does (`groff_font(5)`: an `int`).
2. **Names of 9 bytes** (#2b). `DESC`'s font names, a font's `name`
   and its `internalname` are cut to 9 bytes, so a font named
   `NewCenturyBold` is looked for as `NewCentur`. poroff takes them
   whole, as GNU troff does.
3. **A blank line after three warnings** (#3a). "font %s: %s not in
   charset", "font %s too big" and "illegal ligature %s" end in `\n`,
   and `errprint` adds another. Kept, so standard error is the
   reference's.

4. **A font with no `name`, `internalname` or charset** (#4, option
   2 of 3). The C's `Font` is static and never cleared, so such a font
   keeps the name, internal name or `nwfont` of the font read before
   it. That shows in troff's `x font` line and in the PostScript font
   dpost picks. GNU troff refuses a font with no `name` ("font
   description 'name' directive missing") or no charset, and leaves
   the internal name empty. poroff does the same: "font PATH: name
   missing" or "font PATH: charset missing", the font isn't read, and
   so neither is its `DESC`. A font whose name holds `.afm` needs no
   charset, since `ptinit` (`t10.c`) takes its metrics from the AFM
   file: devps's fonts are only `name R.afm`. No shipped font shows
   the difference. Every devpost font has all three lines, and no
   devhtml font has an `internalname`, so those have none either way.

Items 1, 2 and 4 go in `docs/user/differences.md` with their tests.

### Phase 5.2: AFM [done]

- `afm.c`: Adobe Font Metrics, the format devps uses for every
  standard font.

Begun 2026-12-07. devps's `*.afm` (Adobe's Core 14, with Ritter's
changes) are in `data/doctools/font/devps`, with Adobe's
`MustRead.html`, which their terms say must go with them (LICENSE).

The design. `RoffAfm`, from `afm.c` and `afm.h`, CDDL. The C is
built twice, for troff and for dpost (`-DDPOST`), and differs in two
things, which are here the caller's choice: whether kerning pairs are
read (troff reads them, dpost doesn't), and where a character with no
troff name goes in `fitab` (troff: by `ps2cc`, a table of PostScript
names shared by every font troff loads; dpost: the first free entry).
`afmget` hands an OpenType or TrueType file to `otfget` (5.3), and
`otf.c` calls back into `afm.c`, so RoffAfm has a procedure variable
that RoffOtf sets. `makefont`, which fills troff's and dpost's own
tables, is ported with them. The oracle, `tools/afmdump.c` (CDDL),
includes `afm.c` and is built once as troff and once as dpost.

The odd behaviours, settled by the user (2026-12-07). GNU troff reads
no AFM file: `afmtodit` makes a groff font of one beforehand, so GNU's
behaviour is afmtodit's.

1. **Limits** (#1b). The C caps `nwfont` at 255 (so troff's `\N'n'`
   misses the characters after the 255th), keeps bounding boxes and
   kerning amounts in 16 bits, character numbers and table positions
   in 16 bits unsigned, and can overflow an `int` in `unitconv`.
   poroff keeps every value whole, as in RoffDev (5.1, #1b). No
   shipped font shows it (the largest has 229 characters and the 16
   of `charlib`).
2. **A character line ending in its name** (#2b). With `N name` last
   on a line and no `;` after it, the C overwrites the newline and
   reads the next line as part of the same character, which is lost.
   poroff ends the name at the end of its line, as afmtodit does.
   (At the end of the file the C also read past its buffer: a memory
   bug, fixed under decision 11.)
3. **No `StartCharMetrics`** (#3a, with a warning). The C divides by
   zero at troff's first name lookup in such a font, or at a kerning
   pair before the characters. poroff reads it as a font with only
   `charlib`'s characters, as afmtodit makes an empty font, and warns:
   `Missing "StartCharMetrics" in PATH`, in the form of the C's
   `Missing "FontName" in PATH`.
4. **Decoding paths** (#4b). `afmdecodepath`'s `unhex` gives `A`–`F`
   as 0–5, so a path with a byte outside ASCII, DEL or a control
   character reaches dpost wrong. poroff decodes hex correctly.
   troff's output doesn't change.
5. **`%` in a path** (#5b). `afmencodepath` doesn't encode `%`, so a
   path holding `%41` is decoded as `A`. poroff encodes `%` as `%25`,
   which the reference's dpost decodes correctly.
6. **Ligatures** (#6a). Only fi and fl are recorded, from `L` entries
   on the line of the character with code 102, matching the first
   letter of the successor's name. Kept; recording ff, ffi and ffl as
   afmtodit does is a candidate for the enhancement phases.

Items 1 to 5 go in `docs/user/differences.md` with their tests.

Done 2026-12-07 (poc 0.17.0 on Fedora). `src/RoffAfm.Mod` reads AFM
files as `afmget` does, troff's way or dpost's, and leaves `makefont`
to troff and dpost. `RoffStrings.Strtol` is `strtol` for its numbers,
reading past newlines as the C's does. Tests:

- `RoffAfmDumpTest` prints, as `tools/afmdump.c` and
  `tools/mkafmdump` do, every one of devps's 15 AFM files and the
  fonts in `test/afm` (odd lines, kerning pairs, CR LF, a font called
  `S`, no `FontName`, a missing file), troff's way and dpost's, with
  devps's `DESC` and devpost's, under several specs. It matches the
  reference's `afm.c` byte for byte: 3024 lines, 1089 kerning pairs.
- `RoffAfmTest` checks the differences (#1b to #5b) and what afmdump
  can't show: OpenType and TrueType with and without a reader set,
  files too short for a magic number, counts below zero or past the
  file's size, the base name and spec.

Both pass on Fedora and on the six BSD hosts (2026-12-07).

Memory bugs in the C, fixed (decision 11), each noted in RoffAfm's
first comment: `afmnamelook`'s probe could go below its table;
`thisword` read past a word that ended the text; a name at the end of
the file, a negative `StartCharMetrics` count, or more characters than
the count (from `charlib`) ran past the C's arrays; and the first 4
bytes were compared for a magic number in a shorter file.

Found in the C, and kept: `addchar` reads the device's names to one
past the last, the terminator, which points at the first name. That
looks for `charlib`'s characters there again, which changes nothing
for a device whose first name isn't one of them (devps's is `hy`), so
RoffAfm passes over it, but counts the entry in `fitab` as `nchtab`
does. An `N name;B ...` field (no blank after the `;`) keeps the box,
and `N name; B ...` loses it, as in the C.

### Phase 5.3: OpenType, TrueType and CFF [done]

- `otf.c`: the tables heirloom reads (`cmap`, `hmtx`, `kern`, `GPOS`
  pair kerning, `CFF `, `post`, `name`, `OS/2`), with errors returned
  up each level instead of `longjmp`, read through the font library
  shared with polout (decision 12), made from polout's OpenType
  modules first. heirloom's rules are this module's, not the
  library's. Upstream bug to fix (decision 11): `get_LangSys` adds
  `ReqFeatureIndex` to `FeatureCount`, reading past the feature
  indexes.
- Choices made at the start (2026-12-07), carrying out decision 12:
  1. All five of polout's modules move to pofonts, the subset and
     PostScript modules and the charstring interpreter included
     (ready for Phase 17); what is a rule (which boxes, which
     scripts, which names) is the caller's, not the library's.
  2. They keep their names (`OpenType`, `OpenTypeCff`,
     `OpenTypeAgl`, `OpenTypeSubset`, `OpenTypePS`); polout's rules
     go to a module of polout's own, under a new name.
  3. A failure is reported as a kind with a detail (a table's tag,
     an offset, a format), and RoffOtf turns each into heirloom's
     words; heirloom's own limits ("can only handle CFF major
     version 1") are checked in RoffOtf, not the library.
  4. A read past the end of the file (decision 11) gets heirloom's
     message for the structure being read where one fits ("no index
     offset at position N"), else a new one, "table TAG extends past
     end of file", listed in `docs/user/differences.md`.
  5. `get_LangSys`'s bug is fixed as the specification means:
     `FeatureCount` features are read, and the required feature too,
     if there is one; listed in `docs/user/differences.md`.
  The other choices were: the reading layer only, with or without
  the Adobe Glyph List; new names (`Sfnt`, `SfntLayout`, `Cff`,
  `Agl`); only a `bad` flag, RoffOtf repeating the checks; one new
  message for every read past the end; ignoring the required
  feature.
- Unit tests on the fonts in `/usr/share/fonts` that the reference
  loads, comparing the metrics troff prints (`.fp` then `.tm` of
  widths).
- Choices made on reading `otf.c` (2026-12-07):
  - A1: `make test` reads small fonts committed with the tests, on
    every host; all of `/usr/share/fonts` is compared with the C
    oracle (afmdump built with `otf.c`) on Fedora only, as `make
    compare` is. (The other choice: hashes for a fixed list of system
    fonts, skipped where a host lacks one.)
  - B2: `OS/2`'s sxHeight and sCapHeight are read at 86 and 88, as
    the specification places them, when the table has them; the C
    reads 88 and 90, in a table of at least 92 bytes (Comfortaa-Bold
    gets xheight 781, capheight 0).
  - C2: a CFF real operand's nibbles are read high then low; the C's
    `cffoper` reads each byte's low nibble then 0, so a valid `1E5`
    fails as "invalid floating point operand <E0>".
  - D2: SingleSubst format 1's DeltaGlyphID is added modulo 65536;
    the C reads it unsigned and keeps only a result below the glyph
    count, dropping negative deltas.
  - F2: an empty glyph's box is 0 0 0 0; the C's `get_bb` reads the
    next glyph's, and past the end of the file for an empty last
    glyph at the file's end (valgrind, NotoSerifSinhala[wght].ttf and
    NotoSerifTamil-Italic[wght].ttf).
  - E2: a directory entry that ends at the file's end is read; the
    C's `get_table_directories` tests `o + 16 >= size`, one short. No
    font that loads can show it: the tables of such a file are empty
    or overlap the directory, so it fails later, with another
    message.
  - Memory bugs fixed (decision 11): `get_bb`'s read past the file;
    `get_Ligature`'s null name and its components read when
    CompCount is 0; `head`, `maxp`, `name` and `cmap` read with no
    check of their lengths. The oracle builds on a copy of `afm.c`
    whose `afmnamelook` probe is kept from going below the table
    (fixed in RoffAfm already), which crashed on
    DroidSansFallbackFull.ttf.
  - Left for dpost's phase: `otfcff` and `otft42`, which write
    dpost's embedded fonts.
- Progress, in chunks (2026-12-07, poc 0.17.0, Fedora):
  1. The oracle: `tools/mkotfdump` builds `tools/afmdump.c` with
     `otf.c`, patched (`tools/afmdump.patch`) with the choices above.
  2. RoffAfm's tables that `otf.c` fills: `gid2tr`, the features,
     `unitab` and `unimap`.
  3. `src/RoffOtf.Mod`: the offset table, the directory (a tag named
     twice is the last, as in the C; pofonts' `Table` gives the
     first, so RoffOtf keeps its own), `head`, `OS/2`, `post`, `maxp`
     and `name`, and `ttfname`, with `otf.c`'s messages. A font that
     gets past them fails for now ("CFF is not read yet", "TrueType
     glyphs are not read yet"). RoffAfm gains `namefont` (troff's
     name for the font, which `ttfname` uses) and exports `Conv`.
     Tests: `RoffOtfDumpTest` matches the oracle on the 13 fonts in
     `test/otf` (each stops at one of `otf.c`'s errors), troff's way
     and dpost's; `RoffOtfTest` checks by hand what the oracle can't
     show, on `test/otf/hand`. The fonts are made by
     `tools/mkotftests`. `make test` passes on Fedora.
  4. CFF (`get_CFF` and what it calls: the INDEXes, the Top DICT's
     operands, the String INDEX, the charsets, predefined and in
     formats 0, 1 and 2, and `onechar`), with C2 and the memory fixes
     below. RoffAfm gains `ForTroff` (the C's `#ifndef DPOST`). A
     font that gets past CFF fails for now if it has `GSUB`, `GPOS` or
     `cmap` ("GSUB is not read yet" and so on). Tests:
     `RoffOtfDumpTest` matches the oracle on 38 more fonts in
     `test/otf` (`cff*.otf`: 15 that load, covering each charset,
     fixed pitch, 2048 units, every operand encoding, offsets given
     as reals, G2 and H2, and 23 that stop at each of `get_CFF`'s
     errors), troff's way and dpost's; `RoffOtfTest` checks the
     memory fixes on `test/otf/hand/cff*.otf`. `make test` passes on
     Fedora (2026-12-07, poc 0.17.0).
  5. TrueType's glyphs: `post`'s names (versions 1.0, 2.0, 2.5 and
     3.0, with the Macintosh and WGL names), `get_bb` with F2, and
     `cmap` (formats 4 and 12), with the memory fixes below. `cmap`'s
     second use, filling troff's `unitab` (`get_cmap(0)`), planned for
     chunk 7, is done here too: every TrueType font has a `cmap`, so
     none could be compared with the oracle until it was read. The
     oracle's dump shows `unitab` and `unimap`, so they are compared
     with the C as well. Arrays sized by a font take one spare entry,
     since poc allocates no empty array. Tests: `RoffOtfDumpTest`
     matches the oracle on 27 more fonts in `test/otf` (`ttf*.ttf`:
     each `post` version, both `loca` formats, boxes and their
     absence, fixed pitch, G2, the subtables heirloom chooses, both
     formats, uni and index names, codes past FFFF, and each of the
     errors), troff's way and dpost's; `RoffOtfTest` checks `cmap`'s
     reads past the end of the file on `test/otf/hand/cmap*.ttf`.
     `make test` passes on Fedora (2026-12-07, poc 0.17.0).
  6. `GSUB`, `GPOS` and `kern`, troff's way only (the C's `#ifndef
     DPOST`): the ff, fi, fl, ffi and ffl ligatures of `liga`
     (LigatureSubst format 1); kerning pairs from `GPOS`'s `kern`
     (PairPos formats 1 and 2), and from `kern` (format 0) in a
     TrueType font with no `GPOS` kern lookup; single substitutions
     (formats 1 and 2) of every feature, in the scripts DFLT and latn;
     with D2, `get_LangSys`'s fix (choice 5 above) and the memory
     fixes below. The oracle's patch makes the same fixes. Over all
     475 `.otf` and `.ttf` fonts in `/usr/share/fonts`, troff's way,
     RoffOtf's dump matches the oracle's on 474; madan.ttf differs
     only in its x-height, cap height and box, the agreed overflow of
     `_unitconv`'s int (Phase 5.2, #1). After the index fix below, over
     those and the 557 `.otf`, `.ttf` and `.ttc` fonts in a user's font
     directory (2026-12-07), 1029 of 1032 match; besides madan.ttf,
     CrimsonText-BoldItalic.ttf differs only in one width that
     overflows `_unitconv`'s int, and UnifontExMono.ttf only in
     troff character numbers past 65535, which the C keeps in 16 bits
     (both Phase 5.2, #1). Tests: `RoffOtfDumpTest`
     matches the oracle on 16 more fonts in `test/otf` (`lay*`: each
     ligature by both names, and each way one is refused; each pair
     format, value format and class rule; each substitution format,
     D2, glyph 0 and glyphs past the font's; the required feature,
     scripts read and not, GSUB 1.1 (#3b), a DefaultLangSys offset of
     0 (#2a);
     `kern`'s subtables, its bounds, and when it is read);
     `RoffOtfTest` checks the reads past the end of the file and a
     feature tag with a space on `test/otf/hand/lay*.ttf`. `make test`
     passes on Fedora (2026-12-07, poc 0.17.0).
  7. The BSD hosts: `gmake test` passes on all six (2026-12-07, poc
     0.17.0, pofonts 9bc2a0b), `RoffOtfTest` and `RoffOtfDumpTest`
     among them, and both run clean under valgrind on Fedora. Nothing
     else was left: the comparison of every font on Fedora with the
     oracle (A1) stands in for the `.tm` tests planned above, which
     wait for troff, and `otfcff` and `otft42` are dpost's (Phase 6).
- Choices made at chunk 6 (2026-12-07):
  - #2a: a Script table whose DefaultLangSys offset is 0 (none, in the
    specification) is read as the C reads it: the Script table itself
    is taken as the LangSys, so its LangSysCount is read as
    ReqFeatureIndex. No font on Fedora has one (a scan of the 475). (The
    other choice: read nothing, as fontTools does.) Test:
    `layscript0.ttf`.
  - #1a: a feature tag padded with spaces makes one feature of all
    its single substitution subtables, as HarfBuzz and fontTools
    apply all of a feature's lookups; the C makes one per subtable,
    and troff's `.feature` applies only the first. (The other choice:
    keep the C's.) No font on Fedora or among those has such a tag on
    a type 1 lookup (the full comparison, 2026-12-07). Test:
    `layspace.ttf`.
  - #3b: `GSUB` and `GPOS` of any minor version of 1 are read, as
    HarfBuzz reads them; the C reads only 1.0, and 1.1 adds only its
    FeatureVariations offset after the fields read. On Fedora,
    NotoSansOriya[wght].ttf's `GSUB` is 1.1, and gets its
    substitutions. (The other choice: keep the C's.) The oracle's
    patch makes the same change. Test: `laygsub11.ttf`.
- Memory bugs in `GSUB` and `GPOS`, fixed (decision 11;
  `docs/user/differences.md`): `get_LangSys` reads ReqFeatureIndex
  more indexes than FeatureCount (choice 5); `get_Ligature` reads 15
  components for a CompCount of 0, and a third component's name
  through NULL; `add_substitution_pair` reads `gid2tr` past the
  font's glyphs; `get_LangSys` and `get_lookup` read a feature or
  lookup index past its list (poroff skips it; found 2026-12-07 in
  `NotoSerif-*.ttf`, whose DefaultLangSys offset of 0, as
  #2a reads it, names feature 0 of an empty FeatureList at the end
  of the file); nothing else checks that the tables' offsets lie in
  the file (poroff: "table GSUB extends past end of file"), and
  `get_PairPosFormat2`'s offset can overflow its int (poroff: 64
  bits). The oracle's patch fixes the first four the same way.
- Memory bugs in TrueType, fixed (decision 11;
  `docs/user/differences.md`): `getSID` indexes ExtraStrings below 0
  for a `post` 2.5 offset below glyph 0 (poroff: no name);
  `get_ms_unicode_cmap12` marks glyphs below 0 in `got_gid`, and
  loops forever when a group ends at 7FFFFFFF (poroff maps only the
  font's glyphs); nothing checks that `cmap`'s subtables lie in the
  file (poroff: "table cmap extends past end of file");
  `get_ttf_post_3_0` writes `.notdef` into an array of none for a
  font of no glyphs (poroff: one spare entry). The oracle's patch
  fixes all but the third the same way.
- Choice made at chunk 5 (2026-12-07): #2: a glyph that `post` 3.0
  names from `cmap`, for a code past FFFF, is named as the Adobe Glyph
  List names it, `u` and five or six hexadecimal digits (`u1F600`),
  as fontTools and groff do; the C's `unichar` gives `uni` and the
  digits for every code (`uni1F600`), cut at 9 characters. A code past
  10FFFF, which is no Unicode character, is left out of both of
  `cmap`'s uses, so a glyph mapped only from one is named as unmapped
  (`index0x05`); the C names it, cut so that several glyphs can share
  a name. (The other choice: keep the C's.) The oracle's patch makes
  both: `ttf30c12.ttf`, `ttf30c12clamp.ttf`.
- To check later: things found in TrueType at chunk 5 and kept as the
  C does them, since no document on Fedora could show them (2026-12-07,
  a scan of the 346 `.ttf` fonts in `/usr/share/fonts`). Look at each
  again when what it notes changes.
  1. A `cmap` that maps U+0000 to a glyph other than 0 loses the
     glyph in a `post` 3.0 font: WGL's first name, for U+0000, is
     `.notdef`, which `onechar` refuses for any glyph but 0, and the
     glyph is marked as named, so it gets no `index0x` name either.
     48 of Fedora's 55 `post` 3.0 fonts do this (Lato, most of the
     variable Noto fonts, Carlito, DroidSansFallbackFull); the glyph
     has no width in all but DroidSansFallbackFull's (256, empty),
     and is empty in all but Carlito's. troff can't reach it, by name
     or by code. Checked at chunk 6 (2026-12-07): with no name, the
     glyph has no ligature, kerning pair or substitution, in the C as
     here; on Fedora, RoffOtf matches the oracle on all 48.
  2. Filling `unitab`, `got_mapping` adds the code for both of the
     glyph's troff characters, the second 0 for a glyph that is one:
     `unitab[0]` gets the font's last code, and each code's `unimap`
     list gets a 0 after the character. troff's `tr2un` returns -1
     below 32 before it reads `unitab`, and `ufmap` takes only the
     first of a list, which is 0 only when the glyph isn't in troff's
     font, where 0 means "not found" as no list does. Check again when
     troff's `tr2un` and `ufmap` are ported (Phase 7).
  3. `gid2sid` holds 16 bits (`sid MOD 10000H`). Only `post` 3.0's
     names can pass 65535 (642 and the names it makes), in a font of
     more than 64894 glyphs not named by WGL; Fedora's largest `post`
     3.0 font, DroidSansFallbackFull, has 49382. It changes nothing in
     chunk 5. Checked at chunk 6 (2026-12-07): chunk 6 names glyphs
     through it as the C does, so a glyph past it would take another's
     name, and its ligatures and kerning pairs with it, in both; still
     no font on Fedora comes near.
  4. Several glyphs with one name: `unichar`'s names, cut at 9
     characters, gave every code past FFFFFF the same name. #2 ends
     it for `cmap`'s codes; check again for any other way two glyphs
     could get one name (chunk 6's names come through `gid2sid`, as
     in 3). Checked at chunk 6 (2026-12-07): kerning finds a glyph's
     troff characters by its name (`afmnamelook`, `Afm.Find`), so
     two glyphs of one name kern as the same troff characters, in the
     C as here; chunk 6 adds no other way to share a name.

### Phase 5.4: Glyph names and Unicode [done]

- `unimap.c` and `fontmap.c`: glyph names to code points and back,
  and the font name map.
- Choices made at the start (2026-12-07). groff has neither file (it
  takes Unicode from its own glyph-name rules, and has no font name
  map), so each was the C's way against what looks right:
  1. #1a: the table is compiled into `RoffUnimap`, as heirloom's is,
     made from `unimap.c` by `tools/mkunimap` and checked entry by
     entry by the oracle; not a data file read at run time (#1b).
  2. #2a: a map's words are read in pairs, as the C reads them, so a
     line may hold several pairs and a line of three words is a
     syntax error; not one pair per line (#2b).
  3. #3b: a carriage return is a blank, so a map with CR LF line ends
     reads as one with LF ones; the C keeps the CR in a name (#3a).
     Listed in `docs/user/differences.md`.
  4. #4a: a name mapped twice is fatal, as in the C; not the first
     (#4b) or the last (#4c) kept quietly.
- What was made (2026-12-07):
  - `src/RoffUnimap.Mod` (CDDL, as `unimap.c`): the 845-entry table,
    each code's names (uninit, in the module's body), `Add` and
    `AddUni` (unadd), and `Code`, tr2un's search of the table, first
    entry first, through an index by name. Four names have two codes
    (mu, Delta, Omega, fraction): `Code` gives the first, as tr2un
    does. A name added for a code outside 0..FFFF halts (104): the C
    writes past its arrays, but its one caller adds only codes in
    range.
  - `src/RoffFontMap.Mod` (BSD 2-Clause, as `fontmap.c`): `Read`
    (rdftmap, getword) and `Get` (mapft), in a hash table where the
    C has its AVL tree (`stuff/bst`). A fatal error gives the C's
    message, bst's "bst_add: Key does already exist" before a
    duplicate's, and `Read` gives FALSE: troff and dpost are to exit
    with status 1, as the C does. A directory is "Can't read font map
    file X: Is a directory" on every system. The C's fstat failure
    can't happen: the file is read without its size.
  - `data/doctools/font/devps/FONTMAP` and `devpost/FONTMAP`,
    upstream's; `tools/installdata` links devpslow's and devpsmed's to
    devps's, as upstream's install does.
  - The oracle, `tools/mapdump.c` (CDDL), built by `tools/mkmapdump`
    with upstream's `unimap.c`, `fontmap.c` and `bst.c`: every code's
    names, the table and `Code` for each name and some others, names
    added later; and 16 maps (devps's, devpost's, 13 in
    `test/fontmap`, a directory) with each one's result for 15 names.
    `RoffUnimapDumpTest` and `RoffFontMapDumpTest` match it byte for
    byte on Fedora (2026-12-07); `RoffFontMapTest` checks #3b. All
    three are clean under valgrind on Fedora, and `gmake test` passes
    on the six BSD hosts (2026-12-07).
- Upstream bug found and fixed (decision 11): getword writes a 0 one
  byte past its copy of the file (fontmap.c:142, shown by valgrind on
  Fedora, 2026-12-07) when the file ends in a name with no newline;
  poroff doesn't.
- Not yet: troff's and dpost's use of the two modules comes with them
  (Phases 6 and 7): `Read` before DESC, `Get` when a font is loaded,
  the names tried for a code with no character, `AddUni` for
  `\[uniXXXX]`.

## Phase 6: dpost

dpost reads ditroff, which the reference troff makes, so it can be
ported and tested before poroff's troff exists.

### Phase 6.1: Reading ditroff

- A ditroff reader as a module of its own (later used by other
  postprocessors): commands, `x` device controls, drawing commands,
  with the reference's tolerance for spacing.

The user's choices (2026-12-07), from what dpost.c's `conv` and
`devcntrl` do and what grops (groff 1.25.0) does:

1. **A number that isn't there** (`H` alone, `s-23` with no size):
   dpost's `fscanf` leaves its variable as an earlier command left it,
   and acts on that. grops says "error: missing argument" and stops,
   "fatal error: integer argument expected", status 3. Choice: **c**,
   stop with an error, as grops does. poroff's messages are dpost's
   form, "dpost: integer argument expected (line N)"; the reader gives
   "real argument expected" for `s-23`'s size, "digit expected" for
   `nnc` with one digit, and "character expected" for `nnc` or `c` at
   the end, where dpost calls `put1(EOF)`.
2. **Line numbers in messages**: dpost's `lineno` counts commands that
   end lines, so it misses newlines read inside a number (`H\n10`) or
   as `c`'s character, and counts `Dt`'s line twice. grops counts real
   lines. Choice: **b**, real lines; the line given is the one the
   command begins on. Cases that show the difference are marked
   `.differs` and listed in `docs/user/differences.md`.
3. **`Dl dx dy`'s third argument**: dpost reads `"%d %d %c"`, whose
   blank skips the newline, so it eats the next command's first letter
   when troff writes no third argument (heirloom's troff writes `Dl dx
   dy .`; others write two numbers). Choice: **b**, a third argument
   only on the same line.

The reader, `src/RoffDitroff.Mod` (CDDL, as dpost.c), gives a command
at a time, and bad input as an `Error` command in its place, so dpost
can act on all before it, as the C has, and go on after it with `-I`.
`src/RoffScan.Mod` reads as `getc`, `ungetc`, `fscanf`'s `%d` and
`%f`, `fgets` and `sget` do, and counts lines. Words keep `sget`'s
bound (4095 bytes for `C` and `f`). The oracle is `tools/ditdump.c`,
built by `tools/mkditdump` around `conv` and `sget` taken unchanged
from upstream (but for `wordspace++`), with each action printing
what it is given. `test/RoffDitroffDumpTest` compares with it on
`test/ditroff`'s files where poroff and the C agree;
`test/RoffDitroffTest` checks the choices above by hand.

- Chunk 1 [done], 2026-12-07: `RoffScan`; the text, motion and state
  commands (`nnc`, `c`, `C`, `N`, `s`, `f`, `H`, `h`, `V`, `v`, `p`,
  `w`, `n`, `#`) and unknown bytes. `make test` passes on Fedora (poc
  0.17.0), and valgrind is clean on both new tests.
- Chunk 2 [done], 2026-12-07: the `D` commands, their numbers in
  `v`, and `drawspline`'s reading (draw.c), whose 97-pair batches
  are dpost's drawing, not its reading. Point lists (`Dp`, `DP`,
  `D~`, `Dq`) end at the first pair that doesn't begin with a number,
  across newlines, as `fscanf` reads them; the reference troff writes
  `c`, never `nnc`, after a `D` line, so no digit command is taken for
  a point. Under choice 1, a pair with an x and no y is an Error,
  where dpost drops the x, and so is `D` at the end ("character
  expected"). `DF` and `Df` read the rest of their line whole, where
  `fgets` stops at 4095 bytes and dpost reads the rest as commands.
  The oracle's `drawspline` is a stub that reads as upstream's does.
  `make test` passes on Fedora, and valgrind is clean on both tests.
- Chunk 3 [done], 2026-12-07: the `x` commands, as devcntrl reads
  them: `sub` is the first letter of `x`'s word, which is all dpost
  looks at, so `x foo` is `x font`. `x font`'s rest of the line gives
  `file` and `flag` as its `sscanf("%s %d")` does; `x T`'s name is cut
  to 19 bytes (`devname[20]`). `x X` gives the name (to a blank or a
  `:`, which is dropped) and the text, with each following line that
  begins with `+`, less the `+`; the text is read whole, where `fgets`
  stops at 4095 bytes and dpost reads the rest as commands, as for
  `DF`. Under choice 1, `x res`, `x font`, `x Height` and `x Slant`
  with no number are Errors, where dpost uses whatever was left in
  its variable (for `x font`, an uninitialised local). Where `x X` or
  `x font` ends the input, dpost parses a buffer `fgets` never
  filled; poroff gives "" (decision 11). The oracle is upstream's
  devcntrl, extracted by `tools/mkditdump`, with calls to print `x res`
  and `x X` added and PS's copying out taken away.
  Upstream bug found: dpost can't read an inline picture (picpack's
  `x X InlinePicture file size`). inlinepic drops one byte before
  copying size bytes, which was right when the line was read without
  its newline, but devcntrl now reads the line with `fgets`. So the
  picture loses its first byte and takes the first byte after it, and
  what follows is misread: the reference's `picpack | troff | dpost`
  stops with "font 0 not loaded" (checked 2026-12-07, and through
  ditdump). poroff gives the size bytes after the line, and an Error
  ("error copying in-line picture file") if the input ends first, where
  dpost copies EOF as byte 255. The user agreed to both on 2026-12-07
  (choices 1b, 2b). Choice 3b, the same day: `x`'s word and the names
  after `x T`, `x font n` and `x X` must be on `x`'s line, as grops
  reads them, or there is an Error, "missing argument", left before the
  newline; dpost reads the next line's first word.
  `make test` passes on Fedora, and valgrind is clean on both tests.
- Chunk 4 [done], 2026-12-07: the corpus's ditroff. `mkditdump -o
  DIR` leaves the oracle in DIR, and `RoffDitroffDumpTest` given files
  reads them instead of its own. Over the ditroff the reference makes
  for the corpus's 15 `troff` and `dpost` lines (each document's
  pipeline up to dpost: upstream's four manuals and test/tbl, eqn, pic
  and grap, 2.9 MB in all), poroff and the oracle print the same,
  byte for byte, output and messages (1.2 million lines; every run
  ends with status 0). Between them they hold the text, motion and
  font commands, `Dl`, `Dc`, `De`, `Da`, and `x X` Anchor, HorScale,
  LC_CTYPE, Link, PaperSize, PDFMark, PS, SetBorderStyle, SupplyFont,
  Track and ULink. Neither has `+` lines, the point lists, `Dt` or
  `DF`, which test/ditroff's files test. valgrind is clean over the
  three largest. `make test` passes on the six BSD hosts (8380b19 and
  this chunk's changes, poc there as installed).

Phase 6.1 is done.

### Phase 6.2: Writing PostScript

- Prologues, the DSC comments, pages, fonts and their encodings,
  downloading Type 1 and OpenType fonts as the C does.

dpost (dpost.c, misc.c, request.c; CDDL) acts on RoffDitroff's
commands as `conv` and `devcntrl` call it. It writes the pages to one
stream and the document's global data, resources, supplied and needed
resources and page setup to five others, and at the end writes the
header (the DSC comments, `%%DocumentFonts`, `%%Pages`, the resources,
the prologue `dpost.ps`, the setup and pdfmarks) and then each stream
in its place, so a fatal error leaves standard output empty. Its data
is upstream's, in `data/doctools/font/devpost/postscript` (the
prologues and `ps.requests`) and `devpost/charlib`, with devps's
`postscript` and `charlib` linked to devpost's, as upstream installs
them (decision 7).

The modules, each CDDL as its C is:

- `src/dpost.Mod`: the options, the input files, the commands' actions
  (devcntrl's dispatch, pages, `-o`'s page list), the header and the
  accounting file;
- `src/DpostOut.Mod`: the output streams, and the numbers as `printf`
  writes them (`%d`, `%.3f`); `%g` is `src/RoffReals.Mod`'s (new code,
  BSD 3-Clause), with its own test, `RoffRealsTest`;
- `src/DpostFont.Mod`: the font positions and loading them
  (`loadfont`, `loadspecial`, `loaddefault`, `mapfont`, `getdevmap`,
  `mapdevfont`, `t_fp`, misc.c's `sget`; the AFM fonts' encoding
  vectors in chunk 3);
- the characters and strings (`put1`, `put1s`, `oput`, `t_sf`,
  `%%DocumentFonts`; the encodings of `-e` and `charlib` in chunk 3):
  in `src/dpost.Mod` at chunk 2, since they share the page's state
  (`lastx`, the size, the font); to be moved to `src/DpostText.Mod` in
  chunk 3 if they have grown too big for it;
- `src/DpostSupply.Mod`: `SupplyFont` (PFB, PostScript, OpenType's CFF
  and TrueType as Type 42, through RoffOtf and pofonts);
- `src/DpostRequest.Mod`: `-R` and `ps.requests` (request.c).

Case tests are in `test/cases/dpost`: each `.in` is ditroff (most
from the reference troff, committed), and `make case` makes the
expected PostScript with the reference dpost; `tools/normalize`
already makes both sides' dates the same.

The user's choices (2026-12-07):

1. **Temporary files** (#1a). dpost writes the pages and five other
   streams to six unlinked files in `/var/tmp`, and `%%DocumentFonts`
   to one in `/tmp`, and stops with status 2 if it can't make them;
   grops keeps its pages in a file in `TMPDIR`. poroff keeps them in
   memory. The output is the same.
2. **`%%Creator`** (#2b). The C writes "Heirloom Documentation Tools -
   dpost 8.77 (gritter) 6/19/11" in `%%Creator` and the pdfmark's
   `/Creator`; grops names itself ("groff version 1.25.0"). poroff
   names its own dpost, "poroff dpost (from Heirloom Documentation
   Tools dpost 8.77)", and `tools/normalize` makes both sides'
   `@CREATOR@`.
3. **The date** (#3c). The C writes the time now, local, in
   `%%CreationDate` (`ctime`) and the pdfmark (`D:` and the offset
   from UTC); west of UTC with half hours it writes the offset wrong
   (`-03'-30'` for `TZ=America/St_Johns`, checked 2026-12-07). grops
   gives `SOURCE_DATE_EPOCH`'s time, in UTC, if it is set. poroff
   writes the offset right (`-03'30'`) and, as grops, gives
   `SOURCE_DATE_EPOCH`'s time in UTC if it is set.
   A value that isn't a number stops grops with "fatal error:
   $SOURCE_DATE_EPOCH: no digits found: 'ab'" and status 3; poroff
   gives the same words and stops with dpost's status, 1 (`DpostDate`,
   `-I` going on with the time now).

Upstream bug, fixed under decision 11: `supplypfb`'s "invalid header
type %d in %s" is given its arguments swapped.

- Chunk 1: the data; the options, the streams, the header, the setup,
  pages and `-o`, `-R`, the trailer, errors and the exit status; cases
  with no text.
- Chunk 2: the fonts from `DESC` and their text in the default
  encoding: `x font`, `FONTMAP` and the device map, `f`, `s`, `t_sf`,
  `%%DocumentFonts` and the needed resources, `c`, `C`, `N`, the
  motions, `x Height`, `x Slant`, `Track` and `HorScale`.
- Chunk 3: devps's AFM fonts and their encoding vectors, the special
  fonts, `-e`'s encodings 1 to 5, and charlib.
- Chunk 4: `SupplyFont`: PostScript, PFB, CFF and Type 42, and the
  language level they need.
- Chunk 5: valgrind and the six BSD hosts.

Chunk 1 is done (2026-12-07, poc 0.17.0, on Fedora): `src/dpost.Mod`,
`src/DpostOut.Mod`, `src/DpostRequest.Mod`, `src/DpostDate.Mod` (the
date, through poDateTime) and `src/RoffGetopt.Mod` (glibc's `getopt`,
which permutes, for the options). The data is installed. Its 43 cases
in `test/cases/dpost` (44 with `R-lines`, after the choices below),
ditroff with no text, cover the options,
`-o`, `-R` (with a request file of the case's own), `-M`, `-C`, `-L`,
`-e`, `x X PS` and `PSSetup`, a file from standard input, and the
errors, with and without `-I`; all but five match the reference:
three where the reference crashes (decision 11: `missing-file-I`,
`T-missing-I`, `R-separators`), and two the user's choices below
change (`R-lines`, `badchar-I`). `DpostDateTest`
covers the date. `-A`'s accounting file matched the reference's by
hand, and so did its error.

Findings in chunk 1 (2026-12-07):

- The C's `-o` list holds 255 ranges and writes past them (decision
  11; poroff takes any number; `o-many` has 301, which the reference
  gets right by luck).
- A DESC that can't be read: the C prints "can't open tables for"
  twice, once from readdesc and once, with the line, from dpost;
  poroff does too. With `-I` the C then crashes; poroff stops.
- An unknown character with `-I`: the C goes on to `done`, writing
  `%%Trailer` and `done` in the middle of the pages, goes on, and
  exits 0.
- `-R`'s file: the C reads it with `fgets` in pieces of 100 bytes,
  taking each piece of a longer line for a line, and doesn't look at
  the `@` line that ends a section to see whether it begins the next.
- A prologue that can't be read (`-L`) is found only when the header
  is written, at the end, so its message names the last line and page
  (`L-prologue`); poroff does the same.
- `-o` takes the next word as its argument even when it is the file
  (getopt), so `dpost -o file` reads standard input (`o-next-word`).

The user's choices on them (2026-12-07):

1. **`-R`'s file** (#1b). poroff reads it in whole lines and looks at
   every `@` line (`R-lines`).
2. **An unknown character with `-I`** (#2b). poroff gives the C's
   message as a warning and passes over the character, as grops does,
   with no trailer in the pages (`badchar-I`).
3. **A bad `SOURCE_DATE_EPOCH`** (#3a). Its message keeps the line and
   page every dpost message has, and dpost's status, 1.

Chunk 2 is done (2026-12-07, poc 0.17.0, on Fedora): `src/DpostFont.Mod`
and the text in `src/dpost.Mod`, with devpost's 42 `.name` files (a
font's PostScript name, for `%%DocumentFonts`) added to the data.
Its 17 new cases (61 in all) are ditroff from the reference troff
(`text`, `text-more`: sizes, fractional ones too, `\H`, `\S`,
`HorScale`, `Sync`, `\N`, Unicode characters, tracking, many fonts,
a line long enough to break) and written by hand: `escapes` (`(`,
`)` and bytes outside ASCII, octal), `specials`, `sizes` (0, negative
and huge), `height-slant`, `track-scale`, `fonts-all` (every devpost
font, so `%%DocumentFonts` wraps), `font-bad`, `font-unknown`, and
the device map, `map` and `map-one`, with a small font directory of
their own (`test/cases/dpost/fonts`, by `-F`). All match the
reference but five, where the C crashes or reads data left by an
earlier line (decision 11; `docs/user/differences.md`):
`font-bad-I`, `font-before-init`, `text-before-init`, `font-path`,
`font-path-I`; and `map-one` differs by the user's choice below. The reference troff's output of a test document
matched too under `-p1`, `-x1 -y1 -m2`, `-n2`, `-o1,3` and
`-H/nonexist`. The corpus's dpost runs all use devps, whose fonts are
AFM, so they wait for chunk 3: poroff stops there with "can't open
font table .../devps/R.afm".

Findings in chunk 2 (2026-12-07):

- misc.c's `sget` reads a word and returns 1 only if it is at least
  two bytes long, so `getdevmap` stops at the first word of one
  character: a device map whose first name is `R`, or whose first
  line is a comment `# ...` with a blank after the `#`, maps nothing
  (`map-one`); and a line with one name takes the next line's first
  word as its second. `documentfonts` reads a `.name` file with it
  too.
- `N` with a code of 32 or less goes to charlib, which writes an empty
  string (`()0 t`) when it has no file for it: chunk 3.
- `put1` takes a code of 128 or more for the device's character name
  numbered the code less 128, so `c` with a byte of 128 or more sets
  that named character, not the byte (`escapes`); poroff does the
  same.
- A character set with no font yet, before `x init`, and `x font`
  before `x init` crash the C (decision 11).
- An illegal font under `-I` leaves -1 as the C's font, and the next
  character crashes it (decision 11).

The user's choice on them (2026-12-07):

1. **The device map's words** (#1b). poroff reads the map a line at a
   time: a pair of names of one or two letters to a line, a line
   whose first word begins with `#` a comment, any other line passed
   over; and it takes a `.name` file's name of one letter
   (`map-one`).

Chunk 3 is done (2026-12-07, poc 0.17.0, on Fedora): in `src/dpost.Mod`
(1718 lines, so the text stays there) `printencvector`, `endvec`,
`printencsep`, `fprintenc` and `charlib`; in `src/DpostFont.Mod`,
OpenType, TrueType and CFF fonts named in `x font`, read through
RoffOtf as `otfget` reads them for dpost (RoffAfm's dpost way, with no
kerning, ligatures or substitutions). Its 14 new cases (75 in all):
`afm-text` and `afm-e1` to `afm-e5` (devps's fonts, from the
reference troff, in each encoding); `afm-vectors`, with
`test/afm/big.afm` (800 made-up characters, so four vectors, mounted
plain, as S1 and as S, and once more to share the first);
`afm-lowcode` (AFM characters with codes 1 and 20); `afm-missing` and
`afm-missing-name`; `charlib` and `charlib-codes` (devpost's charlib,
with its `build_` procedures and `.map` files); and `long-e2` and
`long-e3`. All match the reference but `long-e2` and `long-e3`, where
the C crashes (decision 11). By hand, every encoding matched the
reference on devps and devpost text, and so did URW's C059 AFM (with
more than 256 characters, as plain, S1 and S), and `-e 6` and up,
which the C and poroff both take as 0. `make compare`: 27 of 31 runs
the same (16 and 31 now are). Runs 5 to 8, troff `-Tps` with OpenType
fonts, differ only in what chunk 4 and Phase 6.3 add (the fonts'
data, from `SupplyFont`, and the media size, `/pagebbox` and
`setpagedevice`'s `PageSize`) and in glyphs the encoding vectors name
where the reference writes `/.notdef`. Those glyphs come from the
agreed RoffOtf difference G2 (Phase 5.3), which keeps the glyphs past
the end of `hmtx` that heirloom leaves out: poroff reads
LinLibertine_DR as 2244 characters, the reference as 2234, and TeX
Gyre Termes as one or two more. They will be looked at again after chunk 4.

Findings in chunk 3 (2026-12-07):

- Encodings 2, 3 and 5 keep a line's strings in `strings[2000]`, and
  nothing checks its end; only the number of strings is (`MAXSTACK`,
  50). A line of 1100 `(`, each written `\(`, crashes the C under
  `-e 2` and `-e 3` (`long-e2`, `long-e3`); poroff grows the buffer
  (decision 11). Under `-e 5` the C gets it right.
- `charlib` takes `lastc`, if it is 128 or more, for one of the
  device's names, and reads `chtab[]` past its end for an AFM font's
  own character. No case reaches it: an AFM font's characters go
  through its encoding vector, which puts its low codes (`afm-lowcode`)
  above 32. poroff passes over such a character (decision 11).
- A font file with no charset (devps's `R` is `name R.afm` alone) is
  loaded when its AFM file can't be found (`afm-missing`); the C's
  `makefont` then reads its space width from an empty table, which
  valgrind shows. dpost never uses the space width, so the output is
  the same. poroff loads the font with no characters (decision 11).
- `printencvector` reads `nametab[k]` before it checks `k < nchars`,
  but every `k` in `fitab` is less, so it never reads past it.
- Encodings 6 and 7, `MAXENCODING` + 1 and + 2, are reverse video
  (color.c) and a baseline (draw.c), set only by Phase 6.3's commands.
  `-e` takes no more than 5; `-e 6` is taken as 0. poroff has their
  text code already.
- The reference troff crashes (segmentation fault) on `\N'6'` next to
  another character (`a\N'6'b`), and on `\N'16'`, `\N'23'`, 594 to
  602 and 605 (devps): Phase 7.

Chunk 4 is done (2026-12-07, poc 0.17.0, on Fedora):
`src/DpostSupply.Mod` (CDDL; `t_supply`, `t_dosupply`, `supply1`,
`supplypfb`, `supplyotf`, `supplyttf`, and the writing in otf.c's
`otft42` and `build_sfnts`), with RoffOtf's reading of a font's CFF
table and of a TrueType font for Type 42 (`otfcff`, `otft42`). Its
small test fonts are in `test/supply`, made by `tools/mksupplytests`:
Type 1 fonts only in their framing (PFA, and PFB segments, good and
cut short, of every kind of error), a TrueType font whose `glyf` is
longer than 60000 bytes and one whose unitsPerEm is 0. Its 45 new
cases (120 in all), `supply-*`, supply PFA, PFB, OpenType (`-e 0` and
`-e 5`) and TrueType fonts, typed and told by their first byte, and
every error, with and without `-I`; all match the reference but 19:
the `-I` cases, where the C goes on (most often writing without end,
or crashing) and poroff doesn't (#1a below), the C's crashes on
`badtype` and on a font it can't open (decision 11), `supply-nodir`
(#2a), `supply-ttf-upem0` (#3b) and `supply-ttf-glyfcut` (decision
11). By hand, every font under 3 MB in `/usr/share/fonts` (506, PFB,
PFA, OpenType and TrueType) supplied under `-e 0` and `-e 5`: 652 of
the 1012 runs the same, and the other 360 the same but for glyph names
in Type 42 `CharStrings`, which are G2 and chunk 5's #2 of Phase 5.3
(checked on a sample of 60), the date and the program's name.
`make compare`: 27 of 31 runs the same, as before; runs 5 to 8 now
differ only in Phase 6.3's pdfmarks and media size and the encoding
vectors' G2 glyphs: the fonts they supply match.

Findings in chunk 4 (2026-12-07):

- A PFB whose first segment holds only the header line: `supplypfb`
  counts the newline that ends the line one too few, so it reads one
  byte past the segment, its count (a `size_t`) goes below 0, and it
  reads the rest of the file as text, to "short text data"
  (`supply-pfb-headonly`). Real fonts have more in their first
  segment. poroff does the same.
- A PFB's first segment shorter than "%!PS-AdobeFont-" does the same
  (`supply-pfb-shorthead`).
- With `-I`, after an error in a font's data, the C reads on from where
  it was: from an unknown segment, or one cut short, it writes without
  end (the reference wrote 2.9 GB in two minutes before it was
  stopped), or crashes.
- "invalid header type %d in %s" with its arguments swapped crashes
  the C (`supply-pfb-badtype`).
- `supply1` with no type and no `/` opens `FILE.(null)`, glibc's
  `%s` of a null pointer.
- `supplyttf` writes `%%EndResource` and sets LanguageLevel 2 even when
  `otft42` fails.
- The C divides by unitsPerEm for a Type 42 font's `FontBBox`, and a
  font whose unitsPerEm is 0 stops it with a floating point exception.
- The text of a PostScript font (not PFB) is copied after its first
  line, in pieces of 4095 bytes, each written up to its first 0 byte
  (`supply-pfa`, `long.pfa`); poroff does the same.

The choices on them and on one more (the user's, 2026-12-07):

1. **An error in a supplied font, with `-I`** (#1a). poroff supplies
   the font no further, and ends its resource if it has begun it,
   finishing the last line (`supply-*-I`).
2. **No type and no `/`** (#2a). poroff looks for `FILE` in the
   device's directory and tells its type from its first byte
   (`supply-nodir`).
3. **unitsPerEm 0** (#3b). poroff says "unitsPerEm is 0", as it does
   other errors in a TrueType font it supplies, and leaves the font's
   resource empty (`supply-ttf-upem0`).
4. **A font to supply that can't be opened, with `-I`** (#4a). poroff
   lists it in `%%DocumentNeededResources`, which the C (were it not
   to crash) leaves it out of, as it does any font named to be
   supplied (`supply-missing-I`).

Chunk 5 is done (2026-12-07, de8730a, poc 0.17.0). valgrind's memcheck
(with pounix's `poc-gc.supp`, leaks definite and indirect) is clean on
Fedora over all 120 dpost cases, run through `tools/runcases` with a
wrapper (whose outputs differ from the expected ones only in the
program's path in messages), and over the corpus's six dpost runs,
dpost given the reference's ditroff (237708 lines the largest), whose
output is the same as without valgrind but for the date. `gmake test`
passes on the six BSD hosts (no `FAIL`, no failed assertion; dpost
120 of 120 cases on each), poc and the libraries there as installed
(pofonts 9bc2a0b).

Phase 6.2 is done.

### Phase 6.3: Drawing and the rest

- `D` commands, color, `pdfmark`, included PostScript and pictures
  (`ps_include.c`, `pictures.c`).

In chunks (planned 2026-12-07):

- Chunk 1: the paper: `x X PaperSize`, `TrimAt`, `BleedAt` and
  `CropAt` (`t_papersize`, `t_cutat`, `boxcmp`, `pdfbox`), with
  `%%DocumentMedia`, the boxes and the page's size in the setup.
- Chunk 2: the PDF marks: `PDFMark` (the document's information and
  the bookmarks, `orderbookmarks`), `LC_CTYPE` (`mbs2pdf`), `Anchor`,
  `Link`, `ULink` and their colors, borders and border styles.
- Chunk 3: drawing (`draw.c`): the `D` commands, `BeginPath`,
  `DrawPath`, `BeginObject`, `EndObject`, and text along a baseline
  (`NewBaseline`, `DrawText`, `SetText`; encoding 7).
- Chunk 4: color (`color.c`): `SetColor`, and reverse video
  (encoding 6).
- Chunk 5: pictures (`pictures.c`, `ps_include.c`): `PI`,
  `PictureInclusion` and `InlinePicture`.
- Chunk 6: valgrind and the six BSD hosts.

Chunk 1 is done (2026-12-07, poc 0.17.0, on Fedora): dpost's
`TPaperSize`, `TCutAt`, `BoxCmp` and `PdfBox`. Its 11 new cases (131
in all), `paper-*`, match the reference but one (below). They cover
the media set and not, the three boxes with and without a paper size,
a box or the paper changed (the warning, with its page), too few
numbers, signs and junk, ints past 32 bits (strtol's, then cut to an
int) and sums that wrap, and a paper size and box before `x res`.
There the C works out the page's length with the resolution then, 0,
and writes `inf` in the box. The user chose (#1b, 2026-12-07) to work
it out at the end, with the final resolution, as the other numbers
are, so the box comes out right; `paper-before-res` is marked
`.differs`. `make compare`: 27 of 31 runs the same, as before, and the
media size is gone from the differences of runs 5 to 8, which are now
chunk 2's pdfmarks and the encoding vectors' G2 glyphs.

Chunk 2 is done (2026-12-07, poc 0.17.0, on Fedora): dpost's
`TPdfMark`, `Mbs2Pdf`, `OrderBookmarks`, `TAnchor`, `Pref`, `TLink`,
`TULink`, and the colors, borders and border styles. Its 7 new cases
(138 in all) match the reference but for the user's choices (below)
and three more differences, all marked `.differs`. `pdfmark` covers the four document strings: escapes, hex
for any byte past 7F or below 20, a long value broken at 60, bad
UTF-8 and characters past FFFF. It also covers bookmarks open and
closed at several levels, with their counts, levels out of range,
and a level with no direct parent. `pdfmark-edge` covers bookmarks
before `x init`, with no level or no title, on a later page, and an
empty or unknown name. `link` covers anchors (negative and past
32 bits), links and URIs with too few numbers or none, empty numbers,
the border styles and their clearing. `link-numbers` covers the colors
and borders as strtod reads them and the float the C keeps of them:
signs, inf, nan, `nan(...)`, hex, exponents, a number past the
float's range or below it, half the last place. The three `.differs`
cases: `lc-ctype` (decision 3), `pdfmark-end` (decision 11: a name
with no value at the end of the input, where the C reads an earlier
line's tail) and `pdfmark-before-res` (#1b of chunk 1, which reaches
the bookmarks' and anchors' places, worked out with the page's
length, `inf` in the C).

Findings in chunk 2 (2026-12-07):

- glibc's `mbtowc`, as `mbs2pdf` calls it in UTF-8, takes forms of 1
  to 6 bytes, up to 7FFFFFFF, and refuses overlong forms and
  surrogates a byte at a time. Checked with a probe; `Mbtowc` does the
  same.
- `%g` of -0, inf and nan: `RoffReals.G` now writes `-0`, `inf`,
  `-inf`, `nan` and `-nan` as glibc does. Its test makes the NaNs
  from their bits, since the sign of inf - inf differs on arm64.
- The colors and borders are read by strtod, which reads hex floats
  and `nan(...)`; `Strtod` reads them, and its hex mantissa rounds
  once, as strtod's does. The C keeps them as floats, so `Float`
  rounds the double to one, with glibc's limit for inf.
- Upstream: the level messages of `t_pdfmark` have a newline in the
  message, so " (line N)" comes on a line of its own; `pref` writes a
  byte below 10 as `$ 9`, a space in the PostScript name, which ends
  it there; `t_ulink` writes the URI unescaped (its comment says so as
  not to escape it twice), so a `(` or `)` in it unbalances the
  string. The user chose (2026-12-07) to put the messages on one line,
  "level 21, maximum is 20 (line 21)" (#1b), to write such a byte
  `$09` (#2b), and to escape `(`, `)` and `\` in the URI, as grops
  does (#3b); `pdfmark`, `pdfmark-edge` and `link` are marked
  `.differs`.
- `make compare`: 28 of 31 runs the same. Run 6 is now the same.
  Runs 7 and 8 differ only in the encoding vectors' G2 glyphs, and
  run 5 in those and the drawing (chunk 3).

Chunk 3 is done (2026-12-07, poc 0.17.0, on Fedora): dpost's drawing,
from draw.c and conv's `D`: `Draw`, `GetGlobal` (getdraw and
getbaseline), `DrawLine`, `DrawEllip`, `DrawArc`, `DrawSpline`,
`DrawPolygon`, `BeginPath`, `DrawPath`, `ParseBuf`, `NewBaseline`,
`DrawText` and `SetText`. Its 7 new cases (145 in all) match the
reference but one, `.differs`. `draw-lines` covers every drawing
function, lines and ellipses of no length, arcs with a vector of no
length, `Dt`, `DF` and `Df`, and a size change before a drawing.
`draw-splines` covers splines of exactly 97 points, which the C draws
as a spline of 97 and one of none, and of 150 and 194. `draw-paths`
covers `BeginPath` within a path and `DrawPath` with none, every word
of `DrawPath`, unknown ones, quoted text ended by a quote, by a
newline and by nothing, and `BeginObject` and `EndObject`.
`draw-baseline` covers `NewBaseline`, `DrawText` and `SetText`, with
text and with none. `draw-pages` and `draw-pages-o` (with `-o2`)
cover the drawing procedures added to the resources on the first
printed page that draws, continuation lines and encoding 7 on a
page. The `.differs` case is `draw-null` (decision 11: `gray`,
`color` and `line` with no value, where the C writes a null pointer
with `%s`, glibc's `(null)`; poroff writes nothing and, as the user
asked on 2026-12-07, a warning, "missing value for DrawPath gray"). All 7 are clean under valgrind.

Findings in chunk 3 (2026-12-07):

- `Dl` reads a third word with `%c`, `.` in troff's output; a `Dl`
  without it takes the next line's first character, as RoffDitroff
  already does (Phase 6.1).
- `parsebuf` turns the end of a word beginning with a quote back into
  a blank, so the copied text runs to the next quote or newline; a
  quote alone at the end of the text copies a blank. Neither the
  baseline nor the color procedures are needed by `BeginPath`'s
  output, but it adds color.ps to the resources, as the C does.
- `make compare`: 28 of 31 runs the same. Run 5's drawing now
  matches, and runs 5, 7 and 8 differ only in the encoding vectors'
  G2 glyphs.

Chunk 4 is done (2026-12-07, poc 0.17.0, on Fedora): dpost's color,
from color.c: `NewColor`, `SetColor`, and `GetGlobal` for getcolor,
whose `gotcolor` draw.c's `beginpath` shares. Its 5 new cases (150 in
all) match the reference but the user's choice #1c (below), and are
clean under valgrind. `color`
covers a color before the first page, names in upper and lower case,
blanks and colons before them, a color on another (reverse video,
encoding 6, with `drawrvbox` over several words and motions), with
and without `on`, a trailing `on` and `onyellow`, black and an empty
color after another, PostScript (`1 0 0 setrgbcolor`, `0 setgray`),
a name longer than 499 bytes, a continuation line, and a color kept
across pages, with drawing and `SetText` in reverse video.
`color-on`, marked `.differs`, covers #1c: a color on nothing, in
its forms, and pairs with a name color.ps doesn't know.
`color-o` runs it with `-o2,3`, and `color-e2` and `color-e4` with
`-e2` and `-e4`; the reference matched on all of `-e0` to `-e5`.

Findings in chunk 4 (2026-12-07):

- Once a color other than black is asked for, `setcolor` sets every
  color asked for after, black too, at each page's start; before
  that, black sets nothing.
- A color's second name is everything after the first name's blanks
  and an `on `, trailing blanks too; `green on` sets `/green /on`.
- Upstream: color.ps's `_setcolor` turns one name it doesn't know
  into black, but a pair with a name it doesn't know (`green on`,
  `red on nosuch`) stops the document with a `typecheck` in `get`:
  its fallback sets `backcolor` and `textcolor` to colordict's
  procedures for black and white, then looks them up in colordict
  again as if they were names. Checked with Ghostscript 10.06.0
  (2026-12-07): `nosuch` and `red on yellow` print, the three pairs
  stop it. The user chose (2026-12-07) to fix the fallback in
  poroff's color.ps, so that such a pair is white on black, as it
  was meant to be, and to take a name followed by `on` and nothing
  else (`green on`, `cyan on `) as the name alone, with a warning,
  "missing background color in SetColor", much as groff warns of a
  color it doesn't know (#1c). `tools/reffix` makes the same fix in
  the reference's output, which has color.ps in it wherever a color
  or a path is set; `color-on` is marked `.differs`. With the fix,
  Ghostscript prints all of `color-on`.
- `make compare`: 28 of 31 runs the same, the differences as after
  chunk 3. No corpus run's output has a color set in it, or
  color.ps.

Chunk 5 is done (2026-12-07, poc 0.17.0, on Fedora): dpost's pictures,
from pictures.c and ps_include.c: `PictureInclusion` (picture),
`InlinePicture` (inlinepic), `PicOpen` (picopen), `PsInclude`
(ps_include, copy), `Has` (_has), `AddFonts` (addfonts) and `GetLine`
(misc.c's psgetline, which ends a line at a CR, a CR LF or an LF).
`x X PI` and `PictureInclusion` place a picture in its frame, with
its flags, rotation and page; ps_include.ps goes to the resources once.
Its 11 new cases (161 in all), with their pictures in
`test/cases/dpost/pictures`, match the reference but the user's
choices and decision 11 (below), and all are clean under valgrind.
`pic-multi` covers a picture of three pages with its comments,
`%%+` lines, needed fonts and resources, `%%LanguageLevel`, globals,
`%%BeginBinary`, `%%BeginData` and a trailer's `%%BoundingBox`.
`pic-eps` covers an EPSF picture, copied whole, without its preview.
`pic-cr` covers CR line ends. `pic-plain` covers a file with no
comments. `pic-pages` covers pages whose comments have two blanks,
which the C's test matches, with page numbers, the frame's units
(`i` and `,`), empty fields, and flags, `a` with and without a
number. `pic-errors` covers too few fields and a file that can't be
opened. `pic-off` covers `-O`, and `pic-o` covers `-o2`, with the
first picture on a page not printed. `pic-inline` covers inline
pictures, `pic-orphan` covers an `%%EndGlobal` with no
`%%BeginGlobal`, and `pic-odd` covers a picture of one line with no
newline and a `%%LanguageLevel:` with no number. `pic-multi`,
`pic-o`, `pic-inline`, `pic-orphan` and `pic-odd` are marked
`.differs`.

Findings in chunk 5 (2026-12-07):

- Upstream: ps_include finds a picture's pages with
  `has("%%Page: ")` and `has("%%EndPage: ")`, and `_has` wants a blank
  after the word, here after its trailing blank, so they match only
  `%%Page:` followed by two blanks. Real files have one, so every page
  of a picture is included, and `file(n` changes nothing. The user
  chose (2026-12-07) to match one blank, so `file(n` includes page n,
  page 1 by default (#1b). GNU's grops has no page selection: `ps:
  import` includes the whole file.
- Upstream: `gotinclude` is set at the first picture whether or not
  its page is printed, so with `-o` the procedures can be left out of
  the resources, and every later picture printed stops the printer:
  `/undefined in _ps_include_head`, checked with Ghostscript 10.06.0
  on the reference's output with `-o2`. The user chose (2026-12-07)
  to set it only on a page printed, as `GetGlobal` does for the
  drawing and color procedures (#2b). grops always has its procedures
  in the prologue.
- Upstream, fixed under decision 11: an `%%EndGlobal` before any
  `%%BeginGlobal` writes through a null pointer, and the reference
  crashes (status 139); poroff passes over it. A first line beginning
  `%!PS-` with no blank and no newline is read past its end, and a
  `%%LanguageLevel:` with no number sets the language level from an
  int never set: valgrind shows both in the reference on `pic-odd`,
  though the output is the same. A picture's name, with its page, is
  copied into 4096 bytes with `%[^:]`, and a longer one overflows;
  poroff's has no bound.
- Kept from the C, since it changes nothing printed: a picture's
  fonts, needed resources and language level are added to the
  document's even on a page not printed. A `%%BoundingBox:` in the
  trailer overrides the header's. An included page with no `%%EndPage:`
  runs through the next `%%Page:` line, which is copied, as every
  line beginning with `%` is, after a blank. Text after `%%EOF` is copied with the trailer.
- Inline pictures are read as RoffDitroff reads them (Phase 6.1,
  chunk 3, #1b), so `pic-inline` differs from the reference, whose
  first byte is lost.
- `make compare`: 28 of 31 runs the same, as after chunk 4. No
  corpus run has a picture.

Chunk 6 is done (2026-12-07, poc 0.17.0). valgrind's memcheck (with
pounix's `poc-gc.supp`, leaks definite and indirect) is clean on Fedora
over all 161 dpost cases, run through `tools/runcases` with a wrapper
(whose outputs, messages and statuses are the expected ones once the
program's path in messages is `dpost`), and over the corpus's six
dpost runs, dpost given the reference's ditroff, whose output is the
same as without valgrind. `gmake test` passes on the six BSD hosts (no
`FAIL`, no failed assertion; dpost 161 of 161 cases on each), poc and
the libraries there as installed.

Findings in chunk 6 (2026-12-07):

- On the two 32-bit x86 hosts, NetBSD and OpenBSD, `link-numbers`
  failed: `0x1.fffffefffffffffffp127`, which strtod rounds to a double
  exactly halfway between FLT_MAX and 2^128, and so to inf as a float,
  came out FLT_MAX. `Strtod` converted its hex mantissa, up to 61 bits,
  to a double, and the x87 kept the conversion's 64 bits, below the
  halfway point, until it was cut to a float. `Strtod` now rounds the
  mantissa to 53 bits itself, to the nearest, ties to even, so the
  conversion is exact on every machine.
- `make compare`: 28 of 31 runs the same, as after chunk 5.

Phase 6.3 is done.

### Phase 6.4: The dpost corpus

- Every corpus document through the reference troff, then through
  both dpost programs, compared. The case tests keep the ditroff
  input committed beside the expected PostScript.

Done (2026-12-07, poc 0.17.0, on Fedora). `test/corpus.txt` has a
dpost line for every document of the corpus that the reference troff
sets for devps: the four manuals (as before), and now `tbl.doc`, the
fourteen small tbl tests (`mm.roff` with `-mm`, `ND.roff` with `-ms`,
as their tbl lines' setters), eqn, pic, grap and the two refer tests,
25 dpost runs in all. `make compare` gives 47 of 50 runs the same;
the three that differ are the manuals `doc/troff`, `doc/just` and
`doc/fonts`, whose fonts' G2 is the agreed difference of Phase 5.3.
None of the new runs writes to standard error, all exit 0, and
`ND.roff` has no page in the reference's output either.

The 21 new runs are also case tests, `test/cases/dpost/corpus-*`: the
`.in` is the reference's ditroff for the run, from the corpus's
pipeline up to troff, and the `.out` is the reference dpost's, made by
`tools/mkcase`. troff writes each AFM font's file as an absolute path
(`x font 10 S /…/devps/S.afm 1028`), which is Fedora's reference
install, found nowhere else; in the `.in` it is the file's name alone
(`S.afm`), which dpost looks for in its own devps directory, so the
cases run on every host. The manuals are not cases: they need fonts
installed on Fedora only (TeX Gyre, Linux Libertine).

Findings in Phase 6.4 (2026-12-07):

- With the file names bare, four cases (`corpus-tbl`,
  `corpus-tbl-doc`, `corpus-tbl-mm`, `corpus-eqn`) set the Symbol font
  once more than the reference, as font 22. When a page needs DESC's
  special fonts, loadspecial reads `S.afm` with map 0, and reading it
  gives it map 1028, the same path and map as the S that `x font`
  mounted, so dpost's `afmfonts[]` holds two. On the next `x font 10 S
  S.afm 1028` dpost takes the first, read first; DpostFont's list put
  the last read first, and so took the second. With the paths
  absolute the two paths differed (the reference's install and
  poroff's), which hid it. The list is now in the order read, and
  `afm-remount` tests it.
- valgrind's memcheck (as in Phase 6.3) is clean over the 21 corpus
  cases and `afm-remount`. `gmake test` passes on the six BSD hosts
  (no `FAIL`, no failed assertion; dpost 183 of 183 cases on each),
  and on Fedora.

Phase 6.4 is done, and with it Phase 6.

## Phase 7: troff, the core

What every document needs, written to the layering in "Design". At the
end of this phase troff formats ms and man documents identically to
the reference.

### Phase 7.1: Characters, names and registers

- The `tchar` module, the name table, number registers (formats,
  auto-increment, the read-only and built-in registers), strings.

troff can't run until Phase 7.7, so each module of this phase is
tested on its own against the C, as Phases 5 and 6.1 were: a C oracle
(`tools/<x>dump.c`, made and run by `tools/mk<x>dump`) is built from
upstream's own code, taken from its files by `sed` where it can be,
and a unit test runs poroff's module through the same steps and
compares. The modules, each CDDL as its C is:

- `src/TroffChars.Mod`: `tchar` (tdef.h): the special codes, the
  `XFUNC` types, the flags, and the accessors (`sbits`, `fbits`,
  `sfbits`, `cbits`, the `set…bits`, `ismot`, `absmot`, `sabsmot`,
  `iscopy`, `isadjspc`, `istrans`, `istail`, `ischar`, `isxfunc`, …),
  as Phase 1.3's spike had them. `sabsmot`'s `moflo` warns, so the
  test for it is the caller's (Phase 7.3).
- `src/TroffMsg.Mod`: errprint (n1.c), on RoffDiag: "troff: " and the
  message, then what the input layer adds ("; line N, file F", the
  page, the macros being read: hooks, set in Phase 7.3); and the
  warning classes, `warn`, which `.warn` and `-w` set in Phase 7.3.
- `src/TroffNames.Mod`: the name table (n3.c): `PAIR`, the long
  names after `MAXRQ2` in the order made, `_pjw` and `mapget`,
  `makerq`, `macname` and `laststr`, and `lastrq`, the request being
  done, which messages name. Reading a name from the input (`getrq`,
  `getls`, `maybemore`, `mgetach`) is Phase 7.3's.
- `src/TroffRegs.Mod`: number registers (n4.c, ni.c): the table and
  its hashing (`initnumtab`'s fifteen in their order, growing by 20,
  `findr1`, `_findr`, `usedr`, `nunhash`, `regcnt` for `.R`), the
  formats (`fnumb`, `decml`, `roman`, `abc`, `wrc`'s 16 characters,
  `setaf`'s), auto-increment and watching (`prwatchn`), and what the
  requests do once their arguments are read (`setnr`, `setnrf`,
  `clrnr`, `caserr`, `casernn`, `casnr1`'s setting, `caseaf`,
  `casealn`, `casewatchn`). A macro's local registers are a table of
  the same type, which the input layer gives through a hook when a
  macro is being read. The built-in registers (`.s`, `.v`, `.f`, …,
  `.letthreshlwr`, `lss`, …) read the state of later layers, so each
  later module enters its own in a table of procedures here, named as
  `_setn` names them; `_setn`'s order of lookup (a built-in first, an
  alias of a built-in, then the user's) is kept.

Left to later phases: strings, which troff keeps with the macros
(`contab`), are Phase 7.2's; reading the requests' arguments (`getrq`,
`skip`, `inumb`, `_atoi`) and `\n`, `\g`, `\R` are Phase 7.3's and
7.4's, which call what this phase writes.

The chunks: 1, TroffChars and its oracle; 2, TroffMsg and TroffNames;
3, TroffRegs's table and formats; 4, the requests' actions and the
built-ins' table.

Chunk 1 is done (2026-12-07, on Fedora, poc 0.17.0): TroffChars gives
what tdef.h's macros give, in `tools/tchardump.c`
(`tools/mktchardump`), on 300 words printed in full and a checksum
over a million (`test/TroffCharsTest`). A `tchar` is a `HUGEINT`; its
flags are tested and set through `SYSTEM.SET64`.

Chunk 2 is done (2026-12-07, on Fedora, poc 0.17.0): TroffNames gives
what n3.c's `_pjw`, `mapget`, `mapadd`, `macname` and `makerq` give,
cut out of n3.c as they are by `tools/mknamedump` into
`tools/namedump.c`'s build, on fixed names, `makerq(NULL)`'s, and
20,000 pseudo-random ones (`test/TroffNamesTest`). TroffMsg is tested
on its own (`test/TroffMsgTest`): `warn` starts as `WARN_FONT`
(ni.c), and a message is "troff: ", the text, what the `where` hook
adds, a newline, then what the `stack` hook writes.

Found on the way:

- poc: a set constructor whose element is a variable, `{b}`, is a
  32-bit `SET` even where a `SET64` is wanted, so a bit of 32 or more
  is lost without a word. TroffChars makes a bit of `SET64` by
  shifting a `HUGEINT` 1 instead.
- upstream: in n1.c's `getach` and `getxch` (lines 1686 and 1716),
  `else if (WARN_INPUT)` tests the constant, not
  `warn & WARN_INPUT`, so it is always true. Settled in Phase 7.7,
  chunk 4 (#3b): poroff warns only under `.warn`.
- upstream: `makerq` reads `name[1]` of an empty name. No caller gives
  one (they are `setnr`'s and `setnrf`'s literal names and `.als`'s
  `makerq(NULL)`); TroffNames.Make gives 0 for it (decision 11).
- the oracle: `n_strcpy` is `strlcpy` only where configure defines
  `HAVE_STRLCPY` (where the C library has `strlcpy`), and `strcpy`
  otherwise; namedump is built with it. troff's own copies to `laststr` are from
  buffers of its size.

Chunk 3's table and formats match the C (2026-12-07, on Fedora, poc
0.17.0): TroffRegs gives what n4.c's and ni.c's table code (cut out by
`tools/mkregdump` into `tools/regdump.c`'s build) gives, over 20,000
pseudo-random finds, uses, removals and aliases at the top and in two
macros' tables, and the formats over fixed numbers and 100,000
pseudo-random ones (`test/TroffRegsTest`), apart from the two
differences the user chose (#1c, #2b, below), which the oracle makes
in its `pfnumb` around upstream's `fnumb`.

Found on the way:

- upstream: `findr1` resolves an alias in the table it was found in
  (`(*numtp)[p->aln-1]`), so an alias made in a macro's table must
  name a register of that table; `casealn` (chunk 4) can make one name
  a global's slot. The oracle aliases only within a table.
- upstream: `numtab` grows by `realloc`, so a `struct numtab *` held
  across a `findr` that adds a register may dangle (`casealn` holds
  one). The port's registers are records that don't move.
- upstream, for chunk 4: `casernn` copies the old register over the
  new with `*numtp = *kp`, link included, and clears `kp` without
  unhashing it, and `caserr`'s path through `kp` clears without
  unhashing; either can leave a hash chain crossing itself.
- upstream: `fnumb`'s roman numerals stop at the first letter
  `roman`'s strings lack: 40000 is "z", 50000 is "", and from 100000 up
  it reads past "vldw" (decision 11). groff gives the number in decimal
  with an error from 4000. The user chose (2026-12-07) #1c: from 40000
  up (or -40000 down), decimal with groff's error.
- upstream: the most negative number, -2147483648, is printed as
  garbage in every format (`decml`'s and `roman`'s `-i` overflows).
  groff prints -2147483648. The user chose (2026-12-07) #2b: put it
  correctly. Letters were already right (`-fxshrxx`).

Chunk 4 is done (2026-12-07, on Fedora, poc 0.17.0): `setnr`, `setnrf`,
`casnr1`'s setting, `caseaf`, `setaf`, `casewatchn`, `prwatchn`,
auto-increment and `_setn`'s lookup (with the built-ins' table, where
TroffRegs enters `.c`, `.R` and `.warn`) give what the reference troff
gives for a document of `.nr`, `.nrf`, `.af`, `.watchn`, `\n` and
`\g` (`test/TroffRegsReqTest`, whose comment holds the document; its
expected output and messages are the reference's). `caserr`,
`casernn` and `casealn` give what the reference gives for a document
of `.rr`, `.rnn`, `.aln` and `.watchn`, at the top and in a macro with
local registers (`test/TroffRegsRrTest`), and what groff gives, or
what the user chose where groff has no local registers, for what the
reference gets wrong (below). An alias holds the register it names
(`to`), where the C holds its slot. The three tests are clean under
valgrind on Fedora.

Phase 7.1 is done (2026-12-07): its tests pass on Fedora and on the six
BSD hosts.

Found on the way:

- upstream: `caseaf`'s watch message writes the format's zeros into
  `char b[40]`, past it for a format of 256 to 288 digits (`k` is
  taken MOD 256 as `fmt`, but the loop runs `k` times). Fixed: the
  format's zeros are written (decision 11).
- upstream: `_setn`, for an alias of a built-in that gives nothing
  now, takes the name as the user's again, which is the same alias:
  troff loops for ever. Interpolate gives 0 after a second hop.
- upstream: `cpushback` pushes `char`s, signed on most hosts, so a
  byte from 128 up becomes a negative `tchar`; PutString puts the
  byte. For Phase 7.3 to check against what `\n` of a built-in with
  such text does.
- upstream: `casernn` onto a name in the same hash chain (`.nr a 1`,
  `.nr ea 2`, `.rnn ea zz`) crosses the chain, and troff then looks
  for `a` or `ea` for ever. groff renames it (a=1 zz=2 ea=0). The user
  chose (2026-12-07) #1a: rename it as groff does.
- upstream: `casealn` in a macro, making a local register an alias of
  a global one, records the global's slot, which `findr1` reads in the
  macro's table, past its end (valgrind: an invalid read), giving 0.
  The user chose (2026-12-07) #2a: the alias gives the global (7 for
  `g` of 7). An alias now holds its register.
- upstream: `caserr` of a local alias looks for its register by name
  after taking the alias out of its chain, finds the global of the
  same name, and clears it without unhashing it: the global gives 0
  for good. The user chose (2026-12-07) #3a: remove the local alias
  only, leaving the global visible, as the manual says.
- upstream: `caserr` of an alias at the top finds no register by that
  lookup, so never takes a link from what it names, which, removed,
  keeps its slot for ever (`.R` one lower). The user asked
  (2026-12-07) for it to be fixed. The same is done when an alias is
  made anew (`casealn`) or renamed onto (`casernn`), where the C
  keeps the count too.
- upstream: `casernn` frees the renamed register's slot while its
  aliases name it, so they give 0, or whatever register next takes the
  slot. A dangling reference (decision 11): the port's aliases go on
  naming the register, as groff's do.
- upstream: `.rnn k k` removes `k`, leaving it cleared in its hash
  chain, which cuts the chain. groff leaves `k` as it is. The user
  chose (2026-12-07) #4a: leave it as it is, as groff does.
- upstream: `casealn`'s watch message reads the flags of the register
  named even when the alias is of a built-in (a null pointer,
  decision 11). The port leaves out "local " then.
- upstream: a removed register that aliases still name is reported
  by a watch message with an empty name (`macname(-1)`, `laststr`);
  the port does the same.
- Local registers are tested through the `frame` hook, a table of the
  test's own; the input layer gives the macro's in Phase 7.3.

### Phase 7.2: Macro storage and environments

- Macros, strings and diversions as their own `tchar` arrays, with
  `.de`, `.am`, `.ds`, `.as`, `.rn`, `.rm`, `.als`, `.chop`,
  `.substring` specified from the C before they are written, including
  removing or renaming a macro while it is being read.
- Environments as records: `.ev`, the push-down list, copying
  (`.evc`).

As in Phase 7.1, troff can't run yet, so this phase writes the
storage and what each request does once its arguments are read; the
reading (`getrq`, `skip`, copy mode in `copyb` and `copys`, `pushi`,
`popi`, `rbf` as the input stack calls it) is Phase 7.3's, and the
diversions' stack and traps (`d[]`, `dip`, `.dt`) Phase 7.6's. Each
module is tested by a unit test that does what troff does for a
document, its expected `.tm` lines and messages the reference's, as
`test/TroffRegsRrTest` is. The modules, each CDDL as its C is:

- `src/TroffMacros.Mod`, from n3.c: the table `contab` and its hash
  (`MHASH`, `maddhash`, `munhash`, `findmn1`, `_findmn`, `findmn`,
  `findmx`, `clrmn`, `finds`), the bodies, and the requests' actions.
  Requests and macros share the table, as in the C: an entry holds a
  request's procedure, entered by the module that does it (Phase 7.4
  enters `initcontab` and `longrequests` in their order, which
  `.pm`'s order and slot reuse follow), or a body.

What the C does, from n3.c (2e9b0c6), which the port keeps:

- **The table.** Slots, the first free one (name 0) taken, grown by
  256; 128 chains, `MHASH(x) = ((x>>6)^x) & 0177`, new entries at a
  chain's head. A macro being read (`macframe`: the innermost frame
  not a string, diversion or loop) may have a local table, made when
  `.lds` or `.als` first makes a local entry. `_findmn(i, als,
  forcelocal)` looks in the local table first, then the global, only
  the local if `forcelocal`; `findmn1` follows `als` by name in the
  table it found the alias in, when `als` is asked for. `findmx` looks
  in the global table only.
- **A body** is a run of `tchar` ending at a 0, in blocks of `BLK`
  (128) taken as written: a `.de` body is the text, the `..` line
  (written, then cut by a 0 where it starts), and the last newline
  marked `TAILBIT`; a string is its text, after a leading `"`, and 0.
  `.pm` counts a body's blocks. Here a body is its own array of
  `tchar` holding the same positions, 0 included, with how many
  positions were written, so `.pm` counts what the C does.
- **`finds(mn, als, globonly)`** (`.de`, `.ds`, `.di` and the rest):
  refuses a local entry where only global ones may be ("refusing to
  create local macro|diversion x"); to append (`.am`, `.as`, `.da`)
  to a name with a body, clears `TAILBIT` in the old body (not for a
  diversion) and writes on from its 0 (a diversion) or the place after
  it, the 0 then becoming `IMP` when the text is done; otherwise
  takes a free slot (local if asked or if the old entry is local),
  named `-1` while the text is read unless it is a diversion, which is
  named and chained at once. The old entry stays findable while the
  new text is read, so `.ds x a\*x` reads the old `x`.
- **Finishing** (`casede`'s tail, and `.substring`'s,
  `.unformat`'s): the old entry is cleared (`clrmn`), and the new one
  takes the old one's name and link count if the old had links (it
  was the hidden target of aliases, which so stay aliases of the new
  text), the given name otherwise; flags `STRING` or not, never
  `DIVERSION`, `WATCH` kept from the old; then `prwatch`.
- **`clrmn`**: a body being read (`FLAG_USED`, set by `\*` and
  macro calls, cleared when the innermost such frame ends, so not
  counted) is kept for its readers, with the warning "Macro x removed
  while in use" (`WARN_MAC`); otherwise freed. The entry is unhashed
  and emptied.
- **`.rn i j`**: no `i` gives `nosuch`; `j`, local if `i` is, is
  cleared, and `i`'s entry takes the name `j` (a request too).
- **`.rm`**: for each name, an alias lets go of its target, clearing
  it at no links; then the entry loses a link and is cleared at none.
- **`.als i j`**: no `j` gives `nosuch`; a `j` with no links is
  renamed to a hidden name (`makerq(NULL)`), and a new `j` made an
  alias of it with one link; then `i` (local if `j` is) is cleared
  and made an alias of the hidden name, which gains a link, `i`
  taking the old `i`'s `WATCH`, `STRING` and `DIVERSION` flags.
- **`.watch`, `.unwatch`, `.watchlength`, `prwatch`**: the messages
  "x: [local ]macro|string|diversion y redefined[ to "text"]",
  "renamed to", "removed", "creating alias", the text of up to
  `watchlength` bytes as `prwatch` makes it.
- **`.chop`**: the last `tchar` before the 0 becomes 0, in place, so
  a reader of the body sees it. **`.substring s n1 [n2]`**: a new
  body of the `tchar`s from `n1` to `n2` (negatives from the end,
  the two swapped if need be). **`.index`**: the first place of a
  string in a body, by Knuth-Morris-Pratt, or -1. **`.asciify`**,
  **`.unformat`**: a new body with the text's formatting taken out,
  through hooks for what later phases own (`charout`, `lgrevtab`,
  `trintab`). **`.pm`**: names and block counts, or the totals.
- **While a macro is read**: `.de` of it leaves its readers reading
  the old body; `.am` of it is read on to the new text (the 0 has
  become `IMP`); `.chop` cuts what its readers have left; `.rn`
  renames it under them; `.rm` and `.substring` leave them the old
  body. The C reads freed blocks when an inner call of a recursive
  macro has cleared `FLAG_USED` and the macro is then removed; here a
  reader holds its body, so nothing is freed under it (decision 11).

- `src/TroffEnv.Mod`, from n5.c (`findev`, `getev`'s results,
  `caseev`, `caseevc`, `evc`, `evcline`, `relsev`) and tdef.h's
  `struct env`: an environment as a record of tdef.h's fields, the
  three numbered ones and the named ones (heirloom's), the push-down
  list, `evname` for `\n[.ev]`, and "cannot do ev." Its fields are
  set and read by later phases (fonts, the line builder, hyphenation);
  here the switching and the copying are written and tested, the
  line's arrays as arrays and its pointers into them as indexes.

The chunks: 1, TroffMacros's table, bodies, `.de`, `.am`, `.ds`,
`.as`, `.lds`, `.rn`, `.rm`, `.als`, the watching and `.pm`; 2,
`.chop`, `.substring`, `.index`, `.asciify`, `.unformat`, the
diversions' entries, and a reader for the tests of reading while
changing; 3, TroffEnv.

**Chunk 1** (2026-12-07, on Fedora, poc 0.17.0): `src/TroffMacros.Mod`
and `test/TroffMacrosTest.Mod`, whose first part does what troff does
for a document of `.de`, `.am`, `.ds`, `.as`, `.lds`, `.rn`, `.rm`,
`.als`, `.watch`, `.watchlength` and `.pm`, at the top and in a macro
(its listing is in the test), and matches the reference troff's `.tm`
lines and messages byte for byte. Found on the way, with a debug
build of upstream (`-O0 -g`, in a session directory, not the
reference):

- The requests fill `contab`'s slots 0 to 211: `initcontab` has 90,
  `longrequests` 122.
- troff's start does `.ds .T <device>` twice (gdb: `finds`, then a
  `clrmn` of the first entry, both from `mainloop`), so slot 212 is
  free again, `.T` is in 213, and the first macro defined takes 212,
  which `.pm` lists before `.T`. With `-d` the order differs; why is
  still to be found, in Phase 7.3 or 7.4, where the start is ported.
- `.pm`'s space is a body's positions ever written, W, as `W/128 + 1`
  blocks: copyb writes the `..` and then a 0 over its first `.`, copys
  the text and its 0; a string of 127 characters takes 2, a macro of
  W = 126 takes 1 (the reference, on `long`, `long2`, `st`, `st2`).
- casede's messages are given at the line of the `..`.
- `.als` and `.rn` clear an old alias without letting go of what it
  named, so that keeps its text for ever (the reference's `.als p p`
  twice, then `.rm p`, leaves `p`'s hidden entry in `.pm`). Fixed, as
  for `.rr` in 7.1 (the user's choice, 2026-12-07): an alias cleared
  there lets go, `.als` after adding its new link, so `.als a a` keeps
  `a`. The test's second part checks it through `.pm`'s totals.
- Odd behaviours, raised with the user 2026-12-07, who chose #1a,
  #2a, #3a, #4a and #5a the same day, each the recommended one, all
  done and tested in `TroffMacrosTest`'s second part:
  - #1: the `IMP` that `.am` and `.as` leave at the joint is a
    `tchar` that `.substring`, `.index`, `.chop` and `\n[.length]`
    (Phase 7.3) count: the reference, with `.ds s ab`, `.as s cd`,
    gives `.substring s 1 2` "b", `.index` of "bc" -1, and takes three
    `.chop`s to cut "cd" (groff 1.25.0: "bc", 1, two). #1a: no
    joint: the text is written after the 0, as in the C, so that the
    old text read while the new is (`.as s \*s`) ends there, and then
    moved down over it. `.pm` counts one position fewer.
  - #2: `.am`'s and `.as`'s watch message shows the text before the
    append (prwatch runs before the 0 becomes `IMP`). #2a: the whole
    new text.
  - #3: `.rn x x` empties `x` (clears it, then renames the free slot).
    #3a: `x` left as it is.
  - #4: prwatch compares the place in its buffer, not the character,
    with `\(ul`'s and `\-`'s codes, so those show as `?`. #4a: the
    character is compared.
  - #5: `.als`'s watch message has its arguments out of its format's
    order: for `.als i j`, "creating alias %s to %s%s %s" is given
    "local " or "", the kind, i and j, so it comes out "als: creating
    alias  to macroi j" ("local  to stringi j" for a local one). #5a:
    "creating alias i to [local ]macro j".

**Chunk 2** (2026-12-07, on Fedora, poc 0.17.0): TroffMacros's `Chop`,
`Substring`, `Index`, `Unformat` (`.unformat`, and `.asciify` through
the hooks `charOut`, `ligature` and `trin`), `Diversion` (`casedi`'s
start: the entry, watched), and a `Reader` (`Open` sets `FLAG_USED`,
`Read` stops at the 0, `Close` clears the flag, as popi does).
`test/TroffMacrosEditTest.Mod` does what troff does for a document of
`.chop`, `.substring`, `.index`, `.watch`, `.di` and `.da`. It also
covers `.am`, `.chop`, `.substring`, `.rn` and `.rm` of a macro while
that macro is read, the macros read through a `Reader` by a small
interpreter. The test matches the reference's `.tm` lines and messages
byte for byte (its listing is in the test). `.unformat` and
`.asciify` are checked against tchars worked out by hand from
`caseunformat`, since the formatter that makes such diversions comes
later. Found on the way:

- `.substring t 12` of `0123456789` gives `9`: n2 defaults to -1,
  the last, and n1 > n2 swaps them. groff 1.25.0 also gives `9`.
  `.substring t 12 15` gives nothing (groff's gives the whole
  string).
- `.index` with no string gives -1, with an empty one (a lone `"`) 0.
- Reading while changing, as the reference does it: `.am` of the
  macro being read is read on into (its 0 is where the new text goes,
  #1a above); `.chop` cuts what is still to be read, so two `.chop`s
  of the macro reading them cut its last line's newline and the next
  line runs on from the input; `.substring` and `.rm` warn "Macro x
  removed while in use" (`WARN_MAC`) and leave the reader the old
  text; `.rn` renames it under the reader.
- `caseunformat`'s `.asciify` looks up a `SLANT`, with its other
  bits, in `trintab`, reading past its end. This is fixed under
  decision 11: only a bare code is looked up.
- Its `noout` (a hyphenated word's end, dropped) is tested on the
  tchar of the iteration before, as transformed, starting at 0. This
  is kept.
- Odd behaviours, raised with the user 2026-12-07, who chose #1a,
  #2a and #3a the same day, each the recommended one, done and tested
  in `TroffMacrosEditTest`:
  - #1: `.index` makes its Knuth-Morris-Pratt table one place off
    (`np[i]` is the right table's `np[i+1] - 1`), so it misses a match
    whose start recurs in it: `aab` in `aaab` -1, in `aaabaab` 4. The
    jumps are never too long, so it finds nothing false. groff has no
    `.index`. #1a: the right table, the first match.
  - #2: `.da` to a diversion with a text is never watched: casedi's
    `soff` is `newmn`, NULL when appending. #2a: watched at its end,
    "redefined to" the whole text, as `.am` is: `Diversion` sets
    `d.soff`, and `EndDiversion` (for Phase 7.6's end of a diversion)
    writes the 0 and watches it.
  - #3: `.substring t 12 15` past the end gives nothing; groff's gives
    the whole string. #3a: the C's.

**Chunk 3** (2026-12-07, on Fedora, poc 0.17.0): `src/TroffEnv.Mod` and
`test/TroffEnvTest.Mod`, which does what troff does for a document of
`.ev` (numbers, names, numbers from 3, popping, popping an empty
list), `.evc` and `\n[.ev]`, and for four endings of it, three that
stop troff with "cannot do ev.", and matches the reference troff's
`.tm` lines and messages byte for byte apart from the user's choices
below, where it matches groff 1.25.0's (on Fedora); the rest (`.evc`'s own
`.hcode`, the lines kept apart, `setnel`) is checked by hand. Found on the way:

- The environment is a record of `struct env`'s fields, in its order;
  the pointers into the line and word are indexes, `Nil` (-1) for
  NULL. `setnel` (n7.c), which `evc` calls, is ported with it.
- `evcline` is declared in ext.h but called nowhere (2e9b0c6), so it
  isn't ported.
- `getev` is the input's (Phase 7.3): `Ev` and `Evc` take its
  results. Without xflag a name is read as a number, which fails, so
  `.ev foo` pops the list.
- "cannot do ev." stops troff (`done2` or `edone`, 040: status 32 on
  the reference). `Ev` says so by its result, `CannotFlushed` where
  the C flushes the output first (an unnamed negative number).
  Without xflag the list holds 10 (`EVLSZ`); with it, any number.
- `\n[.ev]` is the name an environment is given the first time it is
  switched to, "0" before.
- Two memory bugs in the C, fixed under decision 11 (valgrind, on the
  debug build): `.evc` of an environment whose saved copy shares the
  current one's `.hcode` reads it after `relsev` frees it (n5.c:1324,
  `.ev 1`, `.hcode ab`, `.ev`, `.ev 1`, `.evc 1`); here nothing is
  freed under it. And `evc` keeps the source's `ninlev` with
  `inlevp` NULL, which `\@}` then reads through (n9.c:783); here
  `ninlev` and `ainlev` are 0. `findev` takes a negative number on
  trust (`.evc (-1)` with no entries reads `evp[0]` of NULL); here one
  past the entries isn't there.
- The C is silent where groff 1.25.0 complains: `.ev` with the list
  empty ("environment stack underflow"), `.evc` of an environment
  that isn't there.
- Odd behaviours, raised with the user 2026-12-07, who chose #1a,
  #2a and #3b the same day, done and tested in `TroffEnvTest`:
  - #1: `.evc` of the current environment copies its saved copy,
    which is as it was when last switched from: in environment 0 with
    `.ll 4i`, `.evc 0` gives `.ll` 5i back (ev.tr, line 53). groff
    leaves it as it is. #1a: as groff does, nothing.
  - #2: a number from 3 not yet used and below the count of
    environments added (`Nev`) can't be switched to: `.ev foo` then
    `.ev 3` is "cannot do ev.", and troff stops. A number used again
    when it is not below `Nev` adds a fresh entry that is never used.
    groff switches to 3. #2a: a number from 3 is looked up first, and
    added only if it isn't there.
  - #3: the silences above. #3b: groff's messages, as errors (no
    warning class), in troff's form: "environment stack underflow",
    "cannot copy from nonexistent environment 'x'", x the name or
    the number.

Phase 7.2 is done (2026-12-07, poc 0.17.0): `TroffMacros` and
`TroffEnv` match the reference troff on their tests' documents, and
the C through valgrind where the documents can't reach, apart from
the differences the user agreed to (`docs/user/differences.md`), and
`make test` passes on Fedora and the six BSD hosts.

### Phase 7.3: Input and escapes

- Warnings with classes, as `.warn` sets them (moved from Phase 2.1:
  no other tool has them).
- The input stack (files, macros with arguments, strings, diversions
  read back), `getch` and its escapes, copy mode, the escape
  character, `\n`, `\*`, `\$`, `\w`, `\h`, `\v`, `\f`, `\s`, conditional
  input, and the abandon state for `.ex`, `.nx` and errors.

As in Phases 7.1 and 7.2, troff can't run yet, so each chunk's test
drives the new modules as troff would, through a small main loop of
its own (mainloop's reading of control lines, a few requests), and
compares the `.tm` lines and messages with the reference troff's on
documents listed in the test. The chunks:

1. `src/TroffInput.Mod` (CDDL; n1.c, n3.c, n9.c): the sources of
   input and the input stack. The start's lines (`-r`, `-d`, `.ds
   .T`), the `-m` files, the command line's files and standard input
   (`nextfile`), `.so`'s stack (`sopso`, `popf`, `NSO` 5), `.lf`'s
   setting; `getch0`: pushback, a macro's text, a file's bytes
   decoded as UTF-8 (decision 3) with `illseq` and `ifilt`; the line
   number and file name for messages (TroffMsg's hooks) and
   `stackdump`; the frames (`pushi`, `popi`, `macframe`, the local
   tables' hooks of TroffRegs and TroffMacros); `getch` apart from
   its escapes, which a hook gives (chunk 2); `flushi`; and reading
   names (`getach`, `getxch`, `rgetach`, `getrq2`, `getrq`,
   `maybemore`, `mgetach`, `getls`, `getsn`, `getname`). The
   decoding is checked against glibc's `mbrtowc`, as getch0 calls it,
   through an oracle (`tools/utf8dump.c`).
2. Copy mode: `getch`'s escapes that copy mode keeps (`\n`, `\*`,
   `\$`, `\g`, `\V`, `\\`, `\"`, `\#`, `\newline`, `\{`, `\}`, `\e`,
   `\E`, `\.`, …), the escape character (`.ec`, `.eo`, `.ecs`, `.ecr`,
   `escoff`), `copyb` and `copys` (the text of `.de` and `.ds`),
   `collect` and `seta` (arguments), `.shift`, `setstr`.
3. Expressions (n4.c's `atoi0` family, with the units through hooks),
   `skip`, `\R`, `.nr`'s reading, `.warn` and `-w`.
4. `getch`'s other escapes, given to later layers through hooks
   (`\w`, `\h`, `\v`, `\s`, `\f`, `\x`, `\k`, `\o`, `\b`, `\l`, `\L`,
   `\D`, `\z`, `\X`, `\Y`, `\Z`, `\(`, `\[`, `\C`, `\U`, `\N`, …),
   `FLSS` and `RPT`, and conditional input's braces (moved to 7.4,
   with `caseif`: see chunk 4).
5. The abandon state: `done`, `done1` to `done3` and `edone` as an
   explicit state every input loop checks, in place of `longjmp`;
   `.ex`, `.nx`, `.pso`, and `control`'s limits on recursion.

Found in the C before chunk 1 (n1.c, 2e9b0c6):

- The start's lines (`-r` and `-d` as `.nr`/`.ds` lines, or `.do nr`
  and `.do ds` for a long name, then `.ds .T <device>`) are put in
  `ibuf` and pushed back (`cpushback`), and `ibuf` is then also read
  as the first file's bytes, unless `-m` was given (`nx = mflg` skips
  it). So without `-m` they are done twice: once from the pushback,
  with no line counted, and once as a file, counting from `CD` -1
  ("compensation"); the first file then counts from 0. That is why
  7.2 found `.T` defined twice, and why `-d` changed the order.
- Bytes are decoded with `mbrtowc` a byte at a time: while it says a
  sequence is incomplete, getch0 reads on; when it says the sequence
  is bad (or its code is above 0x1FFFFF), the message names the
  sequence's first byte and the last byte read is kept with its top
  bit cleared (`\303A` gives "A"; `\342\202]` gives "]"; a lone
  `\200` gives 0, dropped). glibc's decoder (Fedora) says incomplete
  for a lead byte and continuation bytes up to the sequence's length,
  and decides surrogates and overlong forms only at the end.

Chunk 1 (2026-12-07, on Fedora, poc 0.17.0): `src/TroffInput.Mod`.
`test/TroffInputUtf8Test.Mod` decodes the bytes of every sequence of
one and two from a set of 34 bytes, of three from it, and of four and
five from smaller sets, as `Getch0` does through `Utf8` and `Filter`,
and prints them as the oracle `tools/utf8dump.c` (`tools/mkutf8dump`,
glibc's `mbrtowc` in C.UTF-8) does, byte for byte (1314 lines, the
longer ones as FNV-1a checksums). `test/TroffInputTest.Mod` reads
`troff -z r.tr a.tr`'s documents, listed in it, through a main loop
of its own with `.tm`, `.so`, `.lf`, `.de`, `.rn`, `.rm`, `.warn`
and `.xflag`, and gives the reference's messages, `.tm` lines and
stack dumps, and its status 2 (`.so` nested past `NSO`), but for the
line the stale `twc` changes (below). Found:

- **getch0 tests a stale `twc`** (upstream bug, fixed, decision 11).
  `twc` is a global, and getch0 tests `twc & ~0x1FFFFF` when
  `mbrtowc` says -2 too, when it has not set `twc`. After one
  sequence above 1FFFFFH (`F8 88 80 80 80`), every later non-ASCII
  sequence is refused at its first byte: `é` gives two messages and
  "C)". Confirmed on the reference; groff reads `é`. poroff tests the
  code only of a sequence that ended; the oracle does the same, and
  TroffInputTest's expected messages for that line are poroff's.
- **The decoding is glibc's everywhere**: `Utf8` is written out, not
  `mbrtowc`, so the BSD hosts read as Fedora does.
- **`.so file junk`** (upstream bug, fixed, #1a, 2026-12-07):
  `sopso` saves the line number and sets it to 0 before `flushi` reads
  the rest of the request's line, so the newline after `junk` is
  counted as the new file's. The `.so`'d file's lines are then one too
  many in messages and `\n(.c`, and the file that did the `.so` one
  too few from then on. Without text after the name, `getname` has
  read the newline already. groff 1.25 counts right, but takes the
  whole rest of the line as the file name ("cannot open 'g1.tr
  junk'"). The user chose #1a: poroff flushes the line first and
  counts as groff does, still ignoring the text. TroffInputTest's
  expected messages after that line are poroff's.
- **getrq2** gives a one-character name when the second character
  ends it (a bug in the first draft, found by the test).
- **Tail calls**: `control` merges a macro's frame with the one it
  was called from only when `tailflg` is set, and `getch` gives a
  line's newline without `TAILBIT` (it returns `k`), so `tailflg` is
  set only by a line ending in `\"`, whose newline is returned whole.
  The frames must also have been read from the same place, which is
  a macro calling itself. The test's macro calling itself at its end
  is not merged, as in the reference (`Z R R R`). A merged frame's
  `FLAG_USED` is the same macro's, so nothing is left marked.
- **getch's ligatures**: `gchtab`'s `LGBIT` is marked by t6.c's
  `addlig`, for `.flig`, `.fdeferlig` and the device's `ligatures`
  (`setlig`), never by n1.c; but getch is where `ff`, `fi` and the rest
  are made, through `getlg`. A first draft left the branch out,
  wrongly; `Getch` now tests `LgBit` and calls the `ligature` hook,
  which the ligature code (with `.lg`'s `lg`) fills in, and goes on as
  the C's `chartest` does, past the field, tab and `\b` tests.

Chunk 2 (2026-12-07, on Fedora, poc 0.17.0): `src/TroffCopy.Mod`, copy
mode's escapes (getch's `\n`, `\*`, `\$`, `\g`, `\V`, `\\`, `\"`, `\#`,
`\newline`, `\{`, `\}`, `\e`, `\E`, `\.` and the rest it gives
whatever the mode), the escape character (`.ec`, `.eo`, `.ecs`,
`.ecr`, `.escoff`, `.escon`), copyb and copys (`.de`, `.am`, `.ds`,
`.as`, `.lds`, `.ig`), `_collect` and `seta` (a macro's and
`\*[...]`'s arguments, `\$` in all its forms, `\n(.$`), `.shift` and
setstr. `TroffInput.escape` and `TroffInput.collect` are its.
`test/TroffCopyTest.Mod` reads `troff -z c1.tr c2.tr c3.tr c4.tr`'s
documents, listed in it, through a main loop of its own with simple
`.nr`, `.af`, `.warn`, `.xflag` and a `.tm` that is tmtmcwr's, and
gives the reference's `.tm` lines, messages and stack dumps, but for
the stale `.lds` (below). A text line is dropped, but the test gives
`realpage` the page it would begin, which the reference's messages
show after `\*[t a` (no `]`) sends the string out as text. Found:

- **`.lds` with no name leaves `dl` set** (upstream bug, fixed,
  decision 11). `casede` sets the static `dl` only when a name
  follows, and `finds` clears it; `.lds` with none returns with `dl`
  still 1, and the next request that makes a name (`.de`, `.am`,
  `.ds`, `.as`, `.als`) in a macro then asks for a local one, which
  `finds` refuses for a macro
  ("refusing to create local macro y"), and the definition's lines
  are read as requests. poroff passes `dl` to `de` as a parameter, so
  the next `.de` makes its macro. TroffCopyTest's expected messages
  are poroff's.
- **`.escoff`'s message has a newline before "; line ..."**: the C's
  format ends in `\n`, and errprint adds the place after it. The user
  chose #6a (2026-12-07): poroff's is on one line.
- **A tab or leader character given to `.escoff`** goes through
  getch's `setfield`, whose motions the C then refuses one by one by
  their low bits; that is `setfield`'s, a later chunk's, and not
  tested here.
- **`\V(xy`** looks up the name "(x" (`np[0] = delim`), leaving `y`
  as text; groff looks up "xy". The user chose #2a (2026-12-07):
  poroff looks up "xy".
- **`\*[s a ]`**: a space before `]` gives an empty last argument
  (2 arguments; groff 1), and `\*[s ]` one. The user chose #3a
  (2026-12-07): an argument that `]` begins is none, as in groff
  (`\*[s ""]` is still one).
- **`.shift n`** with n above the number of arguments does nothing;
  groff shifts them all out. The user chose #4a (2026-12-07): poroff
  leaves none.
- **`\n x`, `\$[1x]`, `\$[]`, `\$(1`+newline**: no check that the
  name or the digits are there, so `\n x` gives 0 and loses the `x`,
  `\$[1x]` is argument 82 (`10 + 'x' - '0'`), `\$[]` is `\$0`, and
  `\$(1` takes the newline as its second digit. groff gives errors.
  The user chose #5a (2026-12-07): under `-x`, poroff gives groff's
  errors ("a space character is not allowed in an escape sequence
  argument", the same for a newline, "invalid positional argument
  number in copy mode 'x'", "empty escape sequence argument") and
  interpolates nothing; a space is dropped and a newline read next,
  as in groff. `\n` is checked only for the character after it
  (`\n(a ` and `\n[ ]` are as in the C). `\$[`'s sum still wraps as
  the C's `int` does. Without `-x` (`xflag` 0), `\$` is the C's.
  groff 1.25 agrees with poroff on every case in TroffCopyTest, checked
  by hand.
- **`\#`** takes its newline, so the next line joins the one it ends
  (`.tm hash \# gone` then `.tm concealed\` gives "hash .tm
  concealednewline").
- **`.tm` and TAILBIT**: a macro's last line ending in `\"` ends with
  a newline marked TAILBIT, which `.tm` compares whole, as in the C
  (`c == '\n'`); the comment's branch gives the newline without the
  bit, so `.tm` ends there, as in the reference.
- **chget** leaves `charf` set, and `casede`'s `lgf++` is never
  undone, as in the C; the main loop resets both.

Chunk 3 (2026-12-08, on Fedora, poc 0.17.0): `src/TroffNum.Mod`,
n4.c's expressions (`_atoi0`, `atoi1`, `ckph`, `_atoi`, `quant`,
`_inumb` and the `inumb`/`hnumb`/`vnumb` family, `atop`), `\R`
(`setr`), `.nr`, `.nrf`, `.lnr`, `.lnrf` (`casnr1`), `.rr`, `.rnn`,
`.af`, `.aln`, `.watchn`, `.unwatchn` and `.warn`. The units
(`em`, and `\n(nl` and `\n(.k` for `|`) come through hooks, which the
device and the line builder fill in later; an expression's value is
an `Acc` (n, a HUGEINT, and f, a LONGREAL, the C's `struct acc`).
`TroffInput.hatoi` and `TroffCopy.number` are its. `test/TroffNumTest.Mod`
reads `troff -z n2.tr n3.tr n1.tr`'s documents, listed in it, through
a main loop of its own (`\R` through `TroffInput.other`), and gives the
reference's 166 `.tm` lines and messages, but for the two differences
the user agreed to in 7.1 (the most negative number in decimal and
roman, and a renamed register's aliases), whose lines are poroff's.
The test sets `.v` (`lss`) to 12000, as `-Tps` would. valgrind is
clean on it. Found:

- **`-w` doesn't exist**: the C's troff has no such option; warnings
  are set only by `.warn`, and the plan's `-w` was wrong.
- **`.if f`**: `atof0` reads an integer expression (`_atoi0` with
  `flt` 0, as the C's `atof0` does through `atoi0`'s cast), so a
  floating expression in a condition is truncated; for 7.4.
- **`noschr` is a counter**, not a flag, as `n4.c`'s `noschr++` and
  `--` need (chunk 2's modules changed with it).
- **`MIN / -1`** (`.nr a (0-9223372036854775807-1)/(0-1)`): the
  reference dies of SIGFPE (status 136); groff 1.25 warns "integer
  value saturated" and gives 922337204. poroff wraps, as the
  quotient of two's complement does, and so reports "arithmetic
  overflow" (with `xflag` set the register is left as it was; at 0 it
  gets the low 32 bits, 0). The user chose #1a (2026-12-08): keep
  that. TroffNumTest's last two lines are poroff's (the reference
  dies there, everything before it the same).
- **`1e999999999999`**: the C's exponent loop multiplies by 10 about
  10^12 times; poroff stops once the value is infinite, with the same
  result.
- **Out-of-range conversions** (double to `long long` or `int`) give
  the most negative value, as x86's `cvttsd2si` does; poroff computes
  it itself rather than leaving it to the machine, so arm64
  should give Fedora's output too; to be checked with the hosts' run.
- **`xflag`'s levels**: it is 1 unless an option sets it (`nii.c`);
  `-x` alone makes it 2, `-xN` N, and `-X` 0. `.xflag N` sets it to
  `N & 3`. Below 2, request names are two characters (`maybemore`), so
  `.xflag N` reads as the request `xf`: at 1, `.do xflag N` reaches it
  (`.do` raises `xflag` to 3 for its one request; the main loop sets it
  back from `_xflag` before the next); at 0 there is no `.do`, so
  nothing in the input can change it. From 2 up, `.xflag N` works as
  it is. The test starts at 1 and so uses `.do xflag`.
- **`moflo`** (n4.c), "value too large for motion", is chunk 4's,
  with the escapes that call it.
- `TroffInput.InMacro` (`macframe() != stk`) is new, for `.nr`'s
  local registers in a macro.

Chunk 4 (2026-12-08, on Fedora, poc 0.17.0): `src/TroffEscapes.Mod`
(CDDL; n1.c, n4.c, n9.c, troff.d/t6.c), the last two of getch's
switches, as `TroffCopy.other`: `\h`, `\v` (`mot`, `hmot`, `vmot`),
`\u`, `\d`, `\r` (`sethl`), `\|`, `\^`, `\x` (`xlss`), `\k`, `\z`
(`setz`), `\p`, `\X` (`setxon`), `\Y` (`setyon`, `storerq`,
`fetchrq`), `\B` (`setB`), `\I` and groff's `\A` (`setgA`), `\j` and
`\J` (the penalties), `\@{` and `\@}` (`pushinlev`, `popinlev`), `\U`
(`setuc`, with glibc's `strtol`), `\R`, `\;`, groff's `\/`, `\,`,
`\F`, `\m` and `\M`, the undefined escapes (`dfl`), `issame`,
`makem` with `sabsmot`'s `moflo` under `-x`, and `mkxfunc`. The
escapes that need fonts, sizes or the line builder go to hooks, NIL
until the layers above fill them (an escape whose hook is NIL is
undefined): `setch` (`\(`, `\[`, `\C`), `setabs` (`\N`), `setps`,
`setfont`, `setwd`, `setht`, `setslant`, `width` (`\0`), `setline`,
`setvline`, `setdraw`, `setbra`, `setov`, `setanchor`, `setlink`,
`setulink`, `setZ`, `special` (`\U`'s `\(aq` and `\(ga`) and
`mchbits`. `test/TroffEscapesTest.Mod` reads `troff -z e1.tr e0.tr`'s
documents, listed in it, with a `\w` of its own (the C's `setwd`, a
character 0 wide), so the widths it puts are of motions alone, and
`\n(st`, `\n(sb` and `\k`'s registers with them; it gives the
reference's 70 lines of `.tm` and messages, among them `moflo`'s,
the missing delimiters, `\@x`'s two messages, `\F[[]` unimplemented
under `.g`, and every extension undefined at `xflag` 0. Then ten
checks, poroff's, of what `\j`, `\J`, `\@`, `\X`, `\Y`, `\U`, `\z`
and `makem` give. valgrind is clean on it, and `make test` passes.
Found:

- **Conditional braces move to 7.4**: `\{` and `\}` are copy mode's
  (chunk 2) as characters; what skips a false branch (`eatblk`) and
  counts the braces is `caseif`'s (n5.c), so it is ported with `.if`.
- **`.warn` at `xflag` 1** is read as the request `wa`, as any long
  name is below 2, so the test sets its warnings with `.do warn`.
- **A motion past `MAXMOT`** under `-x` is "value too large for
  motion" (with `.warn range`) and `MAXMOT` (8388607 units); at
  `xflag` 0, `sabsmot` keeps its bits as they come, so `\h'100000i'`
  is a motion of the overflowed number's low bits. `\w`'s number is
  pushed back with its sign, so `.nr a \w'\h'100000i''`, the
  overflowed number being negative, decrements a, in the C as here.
- **A delimiter missing at the newline** (`\w'\v'1v`): `\v` and then
  `\w` say so, and `\w`'s number, pushed back after the newline, is
  read as the next line's start, a text line: in the reference, the
  messages after it name page 1.
- `\@x` says "undefined inline environment function \@x", pushes the
  x back and goes on as the undefined escape `\x`: two messages, as
  in the C.
- nroff's `\/`, `\,`, `\|`, `\^` and its motions (n6.c) are Phase 9's.

Chunk 5 (2026-12-08, on Fedora, poc 0.17.0): the abandon state, in
`src/TroffInput.Mod` (CDDL; n1.c, n2.c). n2.c's `done`, `done1`,
`done2`, `done3` and `edone` are `EndInput`, `EndLastPage`,
`EndOutput`, `Exit` and `AbortInput` (renamed for what they do, at
the user's asking, 2026-12-08), and they set `abandoned` where the C
longjmps to mainloop. A main loop that finds it set calls `Resume`, which is
mainloop's setjmp: it clears `abandoned` and returns TRUE, or returns
FALSE once `Exit` has set `exiting`, and troff then exits with
`error`. What `done` asks of the layers above goes through hooks,
NIL until those layers fill them:

- `doneBegin`: the tbreak when a page has text but no lines.
- `doneWords`: `dip`, `wbt`, `getword` and `pendnf`.
- `doneBreak`: the last tbreak.
- `eject`.
- `nextPage` (`done1`'s eject, when NL isn't 0).
- `trailer` (`nofeed` or not).
- `stop` (`ptstop`).

`donef` is an INTEGER, with -1 while `.em`'s macro is read. Also
ported: `.ex` (`CaseEx`, `EndInput(0)`); `.nx` (`CaseNx`); `.pso`
(`CasePso`), its process waited for in `PopF`; `.recursionlimit`
(`TroffNum.CaseRecursionLimit`, next to `noscale`); and `control`'s
two limits, 512 frames and no limit on tail calls, with "Exceeded
maximum stack size|recursion depth" and the stack dump.
`RoffInput.OpenFd` reads the pipe.

`test/TroffDoneTest.Mod` runs ten scenarios, each as a child of
itself, since troff exits. The scenarios, all listed in the test:

- `.ex` in a macro read from a `.so` file.
- `.nx` with a file and with none.
- `.pso`: a command's output with an error in it, a command that
  exits 3, and `.pso` with no argument.
- The two limits, and the default one.
- `.pso` nested past NSO.
- `.em` with `.ex`, and `.em`'s macro doing `.ex` with files still
  to read.
- `.nx` of a missing file.

Its `.tm` lines, messages and exit statuses are the reference's, and
valgrind (following the children) is clean on it and on the tests
changed for `Resume`. `make test` passes. Found:

- **`.pso` and `.recursionlimit` at `xflag` 1** are read as `.ps`
  and `.re`, as any long name is below 2. The test reaches them
  through `.do`.
- **`$0` in a `.pso` command**: the C runs `execl(SHELL, "sh", "-c",
  ...)`, so `$0` is `sh`; groff's popen gives `sh` too. pounix's
  UnixProcesses passes the program as argv[0], so poroff's is
  `/bin/sh`. The user chose #1b (2026-12-08): poroff runs `sh`,
  found on `PATH`, so `$0` is `sh` as in the C, though the `sh`
  that runs is the first on `PATH` rather than always `/bin/sh`. The
  test's `b4.tr` puts `$0` with `.tm`.
- **`.pso` when the shell can't be started**: the C forks and the
  child's failed `execl` exits 0177, which troff reads as empty
  output. poroff's `Start` reports the failure itself, and poroff
  says "can't fork" and calls `done(2)`, the C's message when the
  fork fails.
- **`.pso` with no argument** calls `done(2)` after "missing
  argument", as in the C: troff ends there with status 2.
- **The C's `popf` loops on `waitpid`** until it returns the pid,
  which would hang forever if `waitpid` failed. `Wait` already
  retries when a signal interrupts it, so `PopF` waits once and lets
  any failure go. The pipe has been read to its end by then, so the
  child isn't left blocked writing to it.
- **noschr**: the C's longjmp leaves `noschr` as the request set it.
  poroff's request returns through the main loop, which resets it.
  This shows only in the main loop.
- **`.pso` nested** (`cat` of the file doing it) runs six deep
  (`ifi` 0 to 5) before "can't .pso".

### Phase 7.4: Requests and control flow

- The request table and the main loop, `.if`, `.ie`, `.el`, `.while`,
  `.break`, `.continue`, `.return`, conditional input's braces (from
  7.3, chunk 4), `.tm`, `.ab` and their kin. `.so`, `.nx`, `.ex`,
  `.pso` and `.ig` were done in Phase 7.3.

troff still can't set text (7.5) or pages (7.6), so the tests run
troff's own main loop with text lines given to a hook, and compare
the `.tm` lines, the streams `.write` writes and the messages with
the reference troff's, `troff -z`, on documents listed in each test.
From chunk 4 on, the tests use the real `.tm`, not one of their own.
The chunks:

1. The request table and the main loop: a new module,
   `src/TroffMain.Mod` (CDDL; n1.c's `mainloop`, ni.c's
   `initcontab`, n3.c's `longrequests`). Every request's name is
   entered at the start in the C's order (initcontab's 90, among
   them `PAIR(XFUNC, 0)`, then longrequests' 122, nroff's `utf8conv`
   left out: 212, counted by gdb on 2026-12-09), and those of later
   phases do nothing until their modules set their procedures, so
   that `.if d`, `.rn` and `.als` see the same names as the C (the user chose #1a,
   2026-12-08, over entering names only as their requests are ported).
   `mainloop`: `Resume` in place of the setjmp, with `_xflag` put
   back; the flags reset each pass; the control characters (`.cc`,
   `.c2`, `nb`); `.do` (xflag 3 for one request); `noschr`; `XPAR`;
   the eject check ("job looping") through a hook for 7.6; text
   lines through a hook for 7.5. With them `.cc`, `.c2`, `.nop`,
   `.xflag`, `.em`, and the readings of `.ev` and `.evc` (`getev`
   into TroffEnv's `Ev` and `Evc`).
2. Conditionals (n5.c): `caseif` for `.if`, `.ie` and `.el`, with
   `.ie`'s state for `.el`; conditional braces and `eatblk`; the conditions:
   numbers, `!`, `f` (floating-point comparison), `e` and `o`, `n`
   and `t`, `c` and `F` through hooks for fonts (7.7), `d` and `r`
   (with the warnings they turn off), `v`, and `cmpstr`'s string
   comparison.
3. Loops (n5.c): `.while` (`caseif(3)`, with the frames' `loopf` and
   `LOOP_EVAL`), `.break`, `.continue`, `.return`, and `.chomp`.
4. Messages and streams (n5.c, n1.c): `tmtmcwr` for `.tm`,
   `.tmc`, `.ab`, `.errprint`, `.write`, `.writec` and `.writem`;
   `.open`, `.opena` and `.close`; `.rd` (`rdtty`); `.sy`; `.pm`.
5. The string and macro requests' reading of their arguments (n3.c),
   onto TroffMacros' actions: `.rm`, `.rn`, `.als`, `.chop`,
   `.substring`, `.length`, `.index`, `.watch`, `.unwatch`,
   `.watchlength`, `.pc`. Then valgrind over the tests, the six BSD
   hosts, and AGENTS.md.

Left for later: `.di`, `.da`, `.box`, `.boxa`, `.unformat`,
`.asciify` and `.tl` (7.6, with diversions); `.nm`, `.nn`, `.it`,
`.itc`, `.fl` and `.output` (7.5 and 7.6, as the line builder and
the output need); `.tr`, `.char`, `.cf`, `.pi` and the font requests
(7.7).

**Chunk 1** (2026-12-09, on Fedora, poc 0.19.0): `src/TroffMain.Mod`
and `test/TroffMainTest.Mod`, which runs `TroffMain.Run` over six
documents with a text hook, and matches the reference troff's `.tm`
lines, messages and statuses (`troff -z`, C.UTF-8) byte for byte,
apart from "environment stack underflow" (#3b of Phase 7.2, chunk 3).
Its text and transparent lines are checked by hand against the
reference's `troff -a`, and its "job looping" against the C, as the
reference can't easily be made to say it (a macro that ends in `.bp`
under a trap overflows the stack first). Found on the way:

- poc 0.19.0 was installed on Fedora on 2026-12-08, and it refuses
  libraries written by 0.17.0. pounicode, Ropes (`make -f
  pocGNUmakefile install`; its plain `install` is voc's), pounix,
  poDateTime and pofonts were installed again on 2026-12-09 from
  their HEADs (7cd6f96, 7af2400, fd77666, 5ae9a47, b720481), and
  `make test` passes. The BSD hosts had poc 0.19.0 by 2026-12-09,
  and the libraries poroff needs were built again there with it that
  day (in another session) before their run at the end of the phase.
- `.cp` is ported here too, since it sets `_xflag` as `.xflag` does.
  It sets `.y` to 18 as well as `.g`, `.C` and `.x`. Under groff's
  ways (`gflag`), `_setn` gives `.x` and `.y` as the user's registers
  (`goto s0`), so that `.cp`'s values are what they give; otherwise
  they are the line's room (`nel - adspc`) and indent (`un`). These
  two, and `\n[.ev]`, are entered as built-ins by TroffMain.
- caseev's 040 is octal: status 32.
- Under xflag 1, troff's default, names longer than two characters
  need `.do`: `.evc 1` is `.ev` with the name `c`.
- `.ev` with an unnamed negative number flushes the output before
  "cannot do ev."; here the flush comes after the message. The two
  go to different streams, so it doesn't show.
- The XFUNC `CC` character the main loop takes as a control character
  is the one `.while` writes before its body (n5.c, casewhile): it is
  tested with `.while`, in chunk 3.
- Odd behaviour, raised with the user 2026-12-09:
  - #1: `.nop` with nothing after it pushes back its newline, so the
    main loop reads a blank text line: `a`, `.do nop`, `b` sets a
    blank line between `a` and `b`. groff 1.25.0's `.nop` with
    nothing after it does nothing (`a b`). The user chose #1b, as
    groff, the same day: the newline isn't pushed back, so the line
    just ends. `.while` and `.chomp`, which share caseif(3)'s reading,
    are unchanged. Done, and tested in `TroffMainTest`.

**Chunk 2** (2026-12-09, on Fedora, poc 0.19.0): `src/TroffCond.Mod`
(CDDL; n5.c's `caseif`, `caseie`, `caseel`, `eatblk` and `cmpstr`,
with `caseif(3)`'s reading on, `ReadRest`, moved there from
TroffMain), and n9.c's `eat` in TroffEscapes. `test/TroffCondTest.Mod`
runs `TroffMain.Run` over three documents and matches the reference
troff's `.tm` lines, messages and statuses (`troff -z`, C.UTF-8) byte
for byte, apart from the user's choices #1b, #2b and #3b below, whose
messages are checked by hand; its text lines are checked by hand
against `troff -a`.
valgrind is clean on it (children traced). Found on the way:

- There is no ie stack: the C keeps one `static int el`, set by `.ie`
  and cleared by `.el`, so an `.el` goes with whichever `.ie` ran
  last, and a second `.el` is false. The plan's "ie stack" was
  wrong for the C. groff 1.25.0 does keep a stack, and poroff now
  does too (#3b).
- A false branch is eaten raw in copy mode (`getch0`), counting
  escapes: `\{` and `\}` (one escape) open and close blocks, and an
  escaped newline joins the next line to the branch. `falsef` keeps
  `\n+` and `\n-` from stepping. A `\{` the input never closes eats
  to the input's end; with the abandon state, `EatBlock` stops there.
- When a string comparison's second string misses its delimiter,
  `eat` reads to the end of the line, newline included, and the false
  branch's `eatblk` then eats the next line too; so does a first
  string that runs to the line's end. groff 1.25.0 does the same.
  Under xflag 1 the missing delimiter isn't warned of.
- `c`, `d`, `r` and `F` are conditions only under xflag; at 0 they
  are string delimiters. `c` of a special character needs the
  characters' table (7.7), and `F` goes through a hook,
  `TroffCond.fontExists`, which 7.7 fills in; the reference's
  "Can't load font" for an unknown font is 7.7's, as `setfp` says it.
- `.if !f 0.5` (a space after `f`) is not a number, so it is the
  condition `' '`, false, negated: the rest of the line is read as
  text.
- `cmpstr`'s "too-long string compare." can't be reached: its loop
  stops a character short. A string of more than 1279 characters
  loses its 1280th, is warned of as missing its delimiter (under
  xflag), and compares unequal.
- Odd behaviours, raised with the user 2026-12-09, and decided that day:
  #1b, #2b and #3b, done 2026-12-09 on Fedora with poc 0.19.0 (TroffNum's
  `Atof0`, TroffCond, `TroffCondTest`; docs/user/differences.md):
  - #1: `.if f` is always false (and `.if !f` always true), whatever
    its expression, because `atof0` reads an integer expression and
    returns its floating value, which is never set (Phase 7.3, chunk
    3). The manual (doc/troff) says `.if fF` accepts the rest of the
    line if the floating-point expression F > 0. groff has no `f`
    condition. #1a keep the C; #1b compare F as a floating-point
    expression, as the manual says.
  - #2: a string of more than 1279 characters in a comparison
    compares unequal (above). groff has no limit. #2a keep the C;
    #2b no limit.
  - #3 (raised 2026-12-09): `.el` takes the last `.ie`'s result, where
    groff 1.25.0 keeps a stack of them, each `.ie` pushing and each
    `.el` popping. They agree when the `.el`s come in the order of a
    stack, but not otherwise: after `.ie 0 A`, `.ie 1 B`, `.el C`,
    `.el D`, the reference sets only B and groff sets B and D. A
    macro with its own `.ie`/`.el` called between an outer `.ie 0`
    and its `.el` loses the outer `.el` in the reference, but not in
    groff. Neither warns, even under `groff -ww`. #3a keep the C;
    #3b a stack, as groff. (Phase 7.8, chunk 2, #2: the stack kept,
    as the manual and heirloom before 2015 have it, the macro
    packages' unfinished chains ended, and an `.el` with none left
    warned of under `el`.)

**Chunk 3** (2026-12-09, on Fedora, poc 0.19.0): in `src/TroffCond.Mod`,
n5.c's `casewhile`, `casebreak`, `casecontinue`, `casereturn` and
`casechomp`; in TroffInput, `popi`'s pushing again of a loop frame
marked `LOOP_NEXT`; in TroffMacros, `NewText` for the loop's text.
`test/TroffLoopTest.Mod` runs `TroffMain.Run` over two documents and
matches the reference troff's `.tm` lines, messages and statuses
(`troff -z`, C.UTF-8) byte for byte; its text lines are checked
against the C's calls of `text()` in a debug build of the reference
(`-O0 -g`, from 2e9b0c6). valgrind is clean on it (children traced).
Found on the way:

- Under xflag 1, troff's default, `.while` is `.wh`, the trap request:
  `maybemore` reads a name past two characters only at xflag 2 and
  above, so a document must set xflag 2 or 3 (as `.do xflag 3`) for
  its loops; the test has both. The reference's packages on FreeBSD amd64
  and NetBSD amd64 do the same.
- `.while` copies its condition and body in copy mode into a text,
  `CC` as an XFUNC character, XFUNC, a space, then the line and the
  lines of the blocks begun in it, and pushes it as a `LOOP` frame.
  The main loop takes the XFUNC `CC` as a control character and XFUNC
  as the request `PAIR(XFUNC, 0)`, which is `caseif(0)`. That frame's
  `LOOP_EVAL` makes a true condition mark it `LOOP_NEXT`, which
  `popi` pushes again at the text's end, and a false one `LOOP_FREE`.
- `.break n` and `.continue n` count loops out from the innermost,
  as the manual says ("Break out of n nested while loops"):
  `.continue 2` in an inner loop goes on with the outer one. groff
  1.25.0 ignores the count. With more levels than there are loops,
  the reference breaks out of them all, warning under `range`; with
  none, it says "break outside loop" under `range` and does nothing.
- `.return` ends the loops about it, then the frame below them: in a
  macro the macro, at the top level nothing.
- A line of `\}` alone in a loop's block is a text line, its `RIGHT`
  dropped by the line builder, each time round the loop. The C's first
  `text()` only begins page 1 and is called again for the same line.
- `.chomp` is `caseif(3)`'s reading of the rest of the line, with the
  `chomp` flag set: its effect on the line it ends is 7.5's
  (`TroffCond.chomp`).
- A bare `.while` writes a text of its newline alone; `caseif` then
  says "missing argument" (under `missing`) with the request's name
  as `macname(PAIR(XFUNC, 0))`, a control-K byte, and `cmpstr`, with
  the newline as its delimiter, reads past the text's end, is false,
  and `eatblk` eats the next line of the input. A bare `.if` finds its
  line ended and is true with nothing to do.
- Odd behaviour, raised with the user 2026-12-09:
  - #1: a bare `.while` eats the next line, silently unless `.warn`,
    and its message names the request as a control-K byte. groff
    1.25.0 warns "while loop request expects arguments" (`missing`)
    and goes on with the next line. #1a keep the C; #1b as groff:
    "while: missing argument" under `missing`, and the next line read.
    The user chose #1b the same day; done 2026-12-09 on Fedora with poc
    0.19.0 (`CaseWhile` skips to the condition in copy mode and
    returns at a bare line; `TroffLoopTest`; docs/user/differences.md).

**Chunk 4** (2026-12-09, on Fedora, poc 0.19.0): a new module,
`src/TroffStreams.Mod` (CDDL; n5.c's `tmtmcwr`, `casetm`, `casetmc`,
`caseerrprint`, `caseab`, `open1`, `getstream`, `write1`,
`caseclose` and `caserd`, n1.c's `casesy`), entered in TroffMain for
`.tm`, `.tmc`, `.errprint`, `.ab`, `.open`, `.opena`, `.write`,
`.writec`, `.writem`, `.close`, `.rd`, `.sy` and `.pm`
(`TroffMacros.Pm`); TroffMain's `flusho` hook moved there, with a
`dropOutput` hook for `.ab`. In TroffInput, `.rd`'s frame
(`PushTty`, the C's `pushi(-1, ...)`) and `rdtty`, and `rbf`'s
reading of it; in TroffMacros, a `Reader` of standard input
(`OpenTty`, `IsTty`) and `PutUtf8`, exported for `.tm`.
`test/TroffStreamsTest.Mod` runs `TroffMain.Run` over nine documents,
with standard input for `.rd`, and matches the reference troff's
messages, statuses, the files the streams write and what `.sy`'s
commands write (`troff -z`, C.UTF-8) byte for byte, apart from the
user's choices below; its text lines
are checked against the C's calls of `text()` in the debug build.
valgrind is clean on it (children traced). Found on the way:

- `.tm` and its kin write at most `NTM - 5 - MB_CUR_MAX` bytes (4085
  in glibc's UTF-8, where `MB_CUR_MAX` is 6) and `.sy` runs at most
  `NTM - 2` (4094); the main loop's `flushi` drops the rest of the
  line, so there is no text line (gdb, 2026-12-09). groff 1.25.0
  writes all of a long `.tm` line.
- `.tm` writes a character read in copy mode as UTF-8 with `wctomb`,
  which in glibc encodes up to 7FFFFFFF (5 and 6 bytes past 1FFFFF)
  and refuses only surrogates; TroffMacros' encoder for `.pm` and
  `.watch` stopped at 10FFFF and now does the same (`PutUtf8`).
  Under xflag 0 a character is its low byte; otherwise one that isn't
  plain is written as the escape that makes it (`\&`, `\{`, `\e`,
  `\-`, ...), and a motion not at all.
- `.writem` writes a macro's text as it is stored, line by line; a
  name that isn't there gets "no such request" under `mac`.
- `getstream` finds the first of two streams of the same name, and
  `.close` removes that one. A stream whose file can't be opened
  stays, with descriptor -1, after "can't open file", and `done(2)`
  ends troff: the C's writes to it fail with `EBADF`, poroff's are
  skipped. `.close` closes its file, which the C leaves open (fixed,
  invisible).
- `.rd` prompts (its argument and a colon, or a bell) only when
  standard input is a terminal (`iflg`, the first of 0, 1, 2 that
  `ttyname` knows, is 0); troff's `-q` is ignored. It reads standard
  input as a macro's text up to two newlines in a row, or its end.
  `rbf`, seeing `rdtty`'s 0 after it has popped `.rd`'s frame, pops
  again: in a macro, the rest of the macro is lost.
- `rdtty` decodes with `mbtowc` on the bytes read so far, so a byte
  that can't begin UTF-8 is gathered with the next ones up to
  `MB_CUR_MAX`, then "illegal byte sequence" names the first, and the
  last is given less its top bit: `\377abcdefgh` reads as `efgh`,
  where the same line in a file reads as `abcdefgh`.
- `.sy`, like `.pso`, takes each character's low byte (`char`), so
  `é` reaches the shell as the byte E9.
- `.ab` exits with status 0, after the output not yet written is
  dropped; a bare `.ab` writes "User Abort" as a message, and then an
  empty line.
- The test's one text line the C doesn't make is the newline after an
  `.open` whose file can't be opened: the C's `done` ends troff in
  `tbreak`, the line builder's (7.5), which the test doesn't have.
- Odd behaviour, raised with the user 2026-12-09, who chose #1b,
  #2a, #3b, #4b and #5b, done that day (docs/user/differences.md but
  #2):
  - #1: `.ab` exits with status 0, and a bare `.ab` says "troff: User
    Abort; line n, file f" and writes an empty line. groff 1.25.0's
    troff exits with 1 and a bare `.ab` writes nothing. #1b: as groff.
  - #2: a bare `.errprint` writes "troff: ; line n, file f". groff
    writes nothing. #2a: the C's kept.
  - #3: `.rd` in a macro loses the rest of the macro. groff goes on
    with it. #3b: it goes on; `rdtty` pops `.rd`'s frame, dropping
    the `ch` it saved as the C does, and `getch0` doesn't pop again.
  - #4: `.rd` loses a byte that isn't UTF-8 and the four after it.
    groff passes the byte through. #4b: `.rd`'s input is decoded as a
    file's, with the same messages (`A\377abcdefgh` reads as
    `Aabcdefgh`, `C\303x` as `Cx`, as the reference reads them from a
    file).
  - #5: `.sy` and `.pso` (Phase 7.3) pass a non-ASCII character to the
    shell as its low byte. groff passes UTF-8. #5b: UTF-8, for both
    (`TroffMacros.PutUtf8`).

**Chunk 5** (2026-12-09, on Fedora, poc 0.19.0): a new module,
`src/TroffStrings.Mod` (CDDL; n3.c's `casern`, `caserm`, `caseals`,
`casewatch`, `caseunwatch`, `casewatchlength`, `casechop`,
`casesubstring`, `caselength`, `caseindex` and `casepc`), reading the
requests' arguments onto TroffMacros' actions (Phase 7.2), entered in
TroffMain for `.rn`, `.rm`, `.als`, `.watch`, `.unwatch`,
`.watchlength`, `.chop`, `.substring`, `.length`, `.index` and `.pc`.
`.pc`'s character, `pagech`, is kept there for `.tl` (7.6).
`test/TroffStringsTest.Mod` runs `TroffMain.Run` over four documents
and matches the reference troff's messages and statuses (`troff -z`,
C.UTF-8) byte for byte, apart from Phase 7.2's #1a (`.index` finds
`aab` in `aaab` at 1 and `abc` in `ababc` at 2, where the C gives
-1) and the user's choice below; its text lines match `troff -a`'s.
valgrind is clean on it (children traced). Found on the way:

- `.chop` and `.substring` flush a diversion's buffer first (`wbfl`);
  TroffMacros writes a text with no buffer, so there is nothing to
  flush.
- `.length` counts, in copy mode, the characters to the end of the
  line, a leading `"` dropped; an escaped newline continues it, so
  the next line is counted too. `.index` with no string gives -1, and
  with an empty one (a bare `"`) 0.
- A string called as a macro has no newline at its end, so the line
  after the call is read on as part of the same line (seen while
  writing the test; as in groff).
- Odd behaviour, raised with the user 2026-12-09, who chose #1b, done
  that day (docs/user/differences.md):
  - #1: `.als B2 B1`, where `B1` is an alias already, makes `B2` an
    alias of the name `B1` (`caseals`'s `_t = j`), so `.rm B1` leaves
    `B2` naming nothing, and the shared text is never freed. groff
    1.25.0 makes `B2` an alias of the text, which outlives `B1`. #1a
    keep the C; #1b as groff: `TroffMacros.Alias` takes the name of
    the entry `B1` names (`t := p.rq`).

Phase 7.4 is done (2026-12-09, poc 0.19.0): `TroffMain`,
`TroffCond` (with the loops), `TroffStreams` and `TroffStrings` match the
reference troff on their tests' documents, apart from the differences
the user agreed to (`docs/user/differences.md`); valgrind is clean
on all twenty troff tests on Fedora (children traced), and `make test`
passes on Fedora and the six BSD hosts.

### Phase 7.5: Filling and adjusting

- `n7.c`'s line builder: fill and no-fill, adjust modes, breaks,
  spaces, tabs, leaders and fields, centring, underlining, `.ti`,
  `.in`, `.ll`, and the classic (suffix-table) hyphenation.

The line builder measures every character with t6.c's `width`, puts
its lines out through n2.c's `pchar` to t10.c's ditroff writer, and
ends each line with n7.c's `newline`: the widths and the output were
7.7's, and `newline` 7.6's. So 7.5 brings forward what of them the
line builder needs, and its cases are compared with the reference's
ditroff (`troff` without `-z`), as 7.8's documents will be (the user
chose #1a, 2026-12-09, over a trace with made-up widths checked by
hand, or doing 7.7 first). The chunks:

1. Widths and fonts (t6.c): `width`, `getcw`, `xbits`, the width
   cache, `setfont` (`.ft`, `\f`), `setps` (`.ps`, `\s`), `.fp` and
   the mounting of devps's fonts from `DESC` and their AFM files
   through RoffDev and RoffAfm; TroffEscapes' hooks for `\w`, `\0`,
   `\s` and `\f` filled in. Checked with `troff -z` alone, through
   `\w'...'` and its registers, `\n(.f`, `\n(.s` and the `.tm` lines.
2. Output: n2.c's `pchar` and `pchar1`, t10.c's `ptinit`, `ptout`,
   `ptout0` and the trailer (ditroff), `newline` with no traps, and
   no-fill text (`nofill`) with `.br`, `.sp`, `.nf`, `.fi` and `.ls`.
   From here on the cases are compared with the reference's
   ditroff.
3. Filling and adjusting (n7.c, n5.c): `text`, `getword`, `movword`,
   `storeword`, `tbreak`, `setnel`, `horiz`; `.ad`, `.na`, `.ce`,
   `.rj`, `.ti`, `.in`, `.ll`, `.lt`, `.brp`, `.brnl`, `.brpnl`,
   `.spreadwarn`, `.cu`, `.ul`, `.it` and `.itc`, and the character
   classes (`.sentchar`, `.transchar`, `.breakchar`, `.nhychar`,
   `.connectchar`).
4. Tabs, leaders and fields: `.ta`, `.tc`, `.lc`, `.fc`.
5. The classic hyphenation (n8.c): `hyphen`, `suffix`, `digram`,
   `exword`; `.hy`, `.nh`, `.hw`, `.hlm`, `.hcode`, `.shc`,
   `.hylen`, `.hc`, `.lpfx`. `.hylang` and `.hypp` stay in 8.1.
6. `.nm`, `.nn`, `.mc`, `.fl` and `.output`. Then valgrind over the
   tests, the six BSD hosts, and AGENTS.md.

Chunk 1 is done (2026-12-09, on Fedora, poc 0.19.0). `src/TroffFonts.Mod`
has the font positions and their tables, the mounting of devps's
`DESC` fonts (RoffDev, RoffAfm), `findft`, `setfp`, `.fp` and `.fps`.
`src/TroffWidth.Mod` has `width`, `getcw`, `xbits`, the width cache,
`getkw` and `kernadjust` with the AFM fonts' pairs, `.ps`, `\s`, `.ft`,
`\f`, `\H`, `\S` and `\w`, with the registers of sizes and fonts.
`TroffWidth.Init` sets ptinit's sizes and spaces in the environment and
takes the font directory, as `-F` will need. It also replaces
TroffNum's `em` with the one for sizes in units.
`test/TroffWidthTest.Mod` matches the reference troff's `-z` messages
(and its `-a` text lines) on two documents, one under xflag 3 and one
under the default xflag 1, apart from the three choices below. They
cover `\w` and its registers, kerned pairs, the sizes in all their
forms, the fonts by name, by position and `P`, a font that isn't
there, `.if F`, and an unterminated `\w`. valgrind is clean on the
test, and `make test` passes on Fedora.
The user chose (2026-12-09), each listed in `docs/user/differences.md`:

- **#1a:** an unterminated `\w'abc`. The C ends it at the newline and
  pushes the width back after that newline. So `.nr a \w'abc` finds
  its line ended, leaves `a` unchanged, and the width becomes text
  with the next line joined on. groff sets `a` but loses the next
  line. poroff puts the newline back after the width, so `a` gets the
  width and the next line is read as itself.
- **#2b:** `.if F`. The C's `findft` mounts the font to test it, at
  the next free position. That puts up `\n[.fp]`, puts an `x font`
  line in the output, and writes "Can't load font" for a font not
  there, each time. As in groff, `TroffFonts.Known` only answers: it
  is true if the font is mounted or its font file can be read.
- **#3b:** `.ft XX` and `\fX` of a font that isn't there. The C's
  `setfont`, after `findft` fails, tries `setfp(0, ...)` on the same
  file, which fails again and writes "Can't load font" a second time.
  poroff leaves that try out, so the message is written once.

Left for later:

- `.char`'s characters in `width` (`charout`) go to 7.7 with `.char`.
- `\(`, `\[` and `\N` (`setch`, `setabs`) go to 7.7.
- `.kernpair`, `.kernafter` and `.kernbefore` in `getkw` go to 8.2.

Chunk 2 is done (2026-12-09, on Fedora, poc 0.19.0). `src/TroffOut.Mod`
has t10.c's ditroff writer: `ptinit`'s header (`x T`, `x res`,
`x init`), `newpage` with its `p`, `x font`, `s`, `f` and
`x X LC_CTYPE` lines, `ptout`, `ptout0`, `ptps`, `ptfont`, `ptlead`,
`pttrailer` and `ptstop`, with n2.c's `pchar`, `pchar1`, `flusho` and
`outtp` (`\!`'s text). `src/TroffLine.Mod` has n7.c's `newline`
without its traps, `eject`, `tbreak` (with its adjusting loop, though
only no-fill lines reach it yet), `nofill`, `text` as far as no-fill
text, `storeline`, `horiz`, `chkpn` and `findt`; n5.c's `.br`, `.sp`
(negative and `|` distances too), `.nf`, `.fi`, `.ls` and `.fl` (which
was to be chunk 6's); n4.c's registers `.v .p .t .o .l .i .n .a .h .d
.u .L .P .vpt .pn .int .ns`; and n2.c's `done` and `done1` through
TroffInput's hooks. `nl` starts at -1, as `init0` and `init2` set it,
so the first text line begins page 1. As in the C, `print` (`.P`) is
a count: the first page's `print++` makes it 2.
`test/TroffOutTest.Mod` matches the reference troff's ditroff
(`troff -F` with the build tree's fonts) byte for byte, with its
messages and statuses, on six documents: no-fill text with `.sp`,
`.ls` (and its bounds), `.br`, `.fl`, `\!`, `\x`, `\c`, kerned pairs,
font and size changes and the registers; a page run past its foot,
where with no traps the page ends only when a line's baseline is past
it; `.nf` after `.fi`; `\!` with a UTF-8 byte, `\%`, `\&` and `\e`;
and a document with no text, which writes only the header and the
trailer. valgrind is clean on it, and `make test` passes on Fedora.

Left for later, past those named in the two modules' first comments:

- A character above 7FH in a text line: `getch`'s `setuc0`, through
  `un2tr`, `ufmap` and the unimap, goes to 7.7 with `\(` and `\[`.
  Until then such a character's code is taken for a special
  character's index (U+00E9 comes out as `\(ap`).
- `-o`'s page list (`pnlist`, `chkpn`) and `-a`'s `outascii` go to
  7.7 with troff's command line (the user's choice, 2026-12-09). Only
  `-o`'s default, every page, is tested.

The user chose (2026-12-09):

- **#1a:** `\!`'s text keeps the C's bytes. `outtp` writes a character
  that copy mode made from an escape as its internal code, so
  `\!a\%b\&c` writes `a`, 024, `b`, 022, `c`; groff 1.25.0 writes
  `a\%b\&c`. poroff writes what the C does, and the test expects it.
  To be explored further later: which other escapes leak so, and
  whether dpost or anything after it is ever troubled by them.

Chunk 3 is done (2026-12-09, on Fedora, poc 0.19.0). `src/TroffLine.Mod` now
has n7.c's filling: `text`, `getword`, `movword`, `storeword`, the
sentence ends, the classes (`maybreak`, `nhychar`), `getlsp`,
`storelsp` and `storelsh`, the spaces that begin a line (`lss`, `lsn`),
`\p`, `\c` across a filled line, `.it`'s count, `.spreadwarn`'s
message, and `tbreak` with the adjusting of filled lines.
`src/TroffFill.Mod` has n5.c's `.ad` (with `.ad p`'s `pa`, which `.j`
shows), `.na`, `.ce`, `.rj`, `.ti`, `.in`, `.ll`, `.lt` (with
`chkin`'s range warnings), `.brp`, `.brnl`, `.brpnl`, `.spreadwarn`,
`.ul`, `.cu`, `.uf`, `.it`, `.itc` and the five class requests, with
n4.c's registers for them. `.ss` and `.minss` (t6.c's `casess`), which
no chunk named but filling needs, went into `src/TroffWidth.Mod`.
`totout` starts at 1, as ni.c sets it: it decides which spaces get
the units an adjusted line has left over.
`test/TroffFillTest.Mod` matches the reference troff's ditroff byte for
byte, with its messages and statuses, on twelve documents, apart from
`.ab`'s status (Phase 7.4, chunk 4, #1b) and the user's choices below,
whose expected output is poroff's, checked by hand. Its documents begin with
`.nh` (hyphenation is chunk 5's), and their words avoid `fi`, `fl` and
`ff`, whose ligatures are 7.7's. valgrind is clean on each of its
scenarios, and `make test` passes on Fedora.

Left for later, past those named in the modules' first comments:

- `.ad p`'s paragraphs (`padj`, `parword`, `.dpenal`) go to 8.3: `.ad
  p` sets `pa` and `.j`, but the text is set as if it did not.
- `.letadj`'s `letshrink` and `letgrow`, and `.lsm`, `.wsmark` and
  `.wswarn`, go to 8.2.
- `\(` and `\[` in the classes' arguments go to 7.7.

The user chose (2026-12-09), each listed in `docs/user/differences.md`:

- **#1b:** a negative `.ss` or `.minss`. The C keeps only the size's
  low seven bits (`& 0177`), so `.ss -5` made spaces of 123/36 em.
  As in groff 1.25.0, poroff ignores a negative size, the word
  space's and the sentence space's each on its own, with a warning
  under `-w range`. (A size above 127 is still taken modulo 128, as
  the C does; groff takes it whole.)
- **#2b:** `.brnl x` or `.brpnl x`, a bad number. The C's `_brnl`
  takes `brpnl`'s value for either request (`p ? brpnl : brpnl`), so
  `.brpnl 3` then `.brnl x` made `.brnl` 3. poroff keeps each
  request's own value. groff has neither request.

Chunk 4 is done (2026-12-09, on Fedora, poc 0.19.0). `src/TroffTabs.Mod`
has n9.c's `setfield` (tabs, leaders and fields, through TroffInput's
`setfield` hook) and n5.c's `.ta`, `.tc`, `.lc` and `.fc`, with n4.c's
`.tabs` and `.S` registers. `TroffEscapes.SAbsMot` is now exported for
it. `test/TroffTabsTest.Mod` matches the reference troff's ditroff
byte for byte, with its messages and statuses, on five documents,
apart from the user's choices below and the fix below them, whose
expected output is poroff's, checked by hand. Its documents cover
`.ta`'s forms, `.tabs`, `.S`, leaders, `.lc`, `.tc`, fields (9, 10
and 11 pads, an unended one, one of no width), right and centred
tabs' text of 500 and 600 characters, text past the last
stop, tabs in a macro, in another environment and in no-fill text,
and a tab stop past 23 bits under `-x`, where the motion is capped as
in the C. valgrind is clean on each of its scenarios, and `make test`
passes on Fedora.

Findings (2026-12-09):

- `\t` and `\a` are given raw by `getch` (n1.c), not as the tab and
  leader characters, so they set nothing in the reference, as in
  groff 1.25.0 (which calls them non-interpreted). The tests use real
  tab and leader characters.
- `.ta 1i T`, a `T` with nothing after it, reads an uninitialised
  entry of the C's repeat list (valgrind on the reference shows it).
  Under decision 11 poroff ends the table at the `T`, repeating
  nothing, as groff does; `.tabs` then shows `72000u`.
- A field wider than its stop moves back by a negative motion, which
  the C writes as an absolute `H` before the line's start, and its
  spaces may break it over lines. The reference does this with fields
  under its limit too; poroff does the same.

Left for later:

- `\(` and `\[` in `.tc`'s and `.lc`'s arguments go to 7.7.

The user chose (2026-12-09), each listed in `docs/user/differences.md`:

- **#1b:** a relative stop after a right or centred one (`.ta 1i 2iR
  +1i`). The C adds the previous entry with its `R` or `C` bit, so the
  stop came out as 0 and ended the table. poroff, as groff 1.25.0,
  adds only the previous stop's distance, so the stop is 3i.
- **#2b:** a field's size. The C reads at most nine pads and 512
  tchars of a field, sets the rest as text and may write "zero field
  width."; poroff, as groff 1.25.0, has no bound on either.
- **#3b:** a right or centred tab's text. The C aligns at most 509
  tchars of it and sets the rest after them as ordinary text; poroff,
  as groff 1.25.0, aligns the whole text up to the next tab, leader
  or newline. Under the limit the two agree, as the test's 500-tchar
  entry shows.

Chunk 5 is done (2026-12-09, on Fedora, poc 0.19.0). `src/TroffHyph.Mod`
has n8.c's classic hyphenation: `hyphen` (without its dictionary's
branch), `punct`, `alph`, `maplow`, `vowel`, `chkvow`, `exword`,
`suffix`, `digram` and `dilook`, with hytab.c's digram tables and
suftab.c's suffixes; n8.c's `.hw` and `.ht`; n5.c's `.hy`, `.nh`,
`.hlm`, `.hcode`, `.shc`, `.hylen`, `.hc` and `.lpfx`; and n4.c's
registers `.hy`, `.hlm`, `.hlc`, `.shc`, `.hylen` and `.lpfx`.
TroffLine's `movword` calls `hyphen` as the C does, and `getword` takes
TroffHyph's `alph`. `test/TroffHyphTest.Mod` matches the reference
troff's ditroff byte for byte, with its messages and statuses, on
seven documents, and an eighth, whose expected output is poroff's,
checked by hand, holds the three fixes below that show. They cover
`.hy`'s modes, `.nh`, `.ht`, `.hlm` and `.hlc`, `.hw` (its forms, an
empty word, words with plural s), `.shc`, `.hylen`, `.hc` and `\%`,
`.lpfx`, `.hcode` (letters, a digit given a letter's code, and words
with motions in them), the registers under xflag 1 and 3, and 80 lines
of words taken at random from a dictionary (and, while it was written,
3000 such words at four line lengths, which matched too). valgrind is
clean on each of its scenarios, and `make test` passes on Fedora.

Findings (2026-12-09):

- `TroffEnv`'s `OHC`, `\%`'s code, was 24, where tdef.h's `024` is
  octal: 20. So `\%` was not taken for the hyphenation character
  until now. Fixed; no earlier test changed with it. TroffFillTest and
  TroffTabsTest now call `TroffHyph.Init`, which their `.nh` needs.
- `.hcode 0a`, then a word with `0` in it to hyphenate, crashes the
  reference: `suffix` folds the `0` as if it were upper case and reads
  `suftab[-17]` (n8.c:377, found with a `-O2 -g` build; at `-O0` it
  doesn't crash). `.lpfx "x` leaves the prefix's first entry unset, so
  the reference sets whatever was there (garbage motions, and crashes
  in longer documents). `.hcode a\(:a` makes `dilook` read outside its
  tables, so the reference broke "ac-commodating" by what it found
  there. All three are decision 11's, fixed (below).
- `.hw -`, an empty word, ends the exception list, in the reference
  and in poroff; groff 1.25.0 aborts on it (assertion `i > 0' in
  `read_hyphenation_exception_word`).
- `maplow` takes `tr2un` twice of an `.hcode`'s code from 128
  (n8.c:424-425), `alph` once: the second reads the Unicode code the
  first gave as a troff code, so different characters can get the same
  code. After `.hcode x\(:a y\(:o z\(:u` and `.hw pre-xlude`, at
  `.ll 0.3i`, the reference breaks "prexlude" and "prezlude" alike
  (`pre-`), both x and z coming to -1, but not "preylude". It was kept
  at first, as invisible; the user had it fixed (2026-12-09): poroff
  takes `tr2un` once, as `alph` does (docs/user/differences.md). The
  earlier check that a single one set h.tr the same proved nothing:
  poroff doesn't read `\(` until 7.7 (`setch`), so h.tr's
  `.hcode a\(:a` gives a the code of `(`. Correction (Phase 7.7,
  chunk 1, 2026-12-10): devps has no `\(:a`, `\(:o` or `\(:u`, so
  that example gave x, y and z the code of a space alike, and showed
  nothing of `maplow`. With `.hcode x\[adieresis] y\[odieresis]
  z\[udieresis]` and `.hw prex-lude`, the reference breaks none of
  the three words, "prexlude" among them; poroff breaks "prexlude"
  alone (TroffGlyphsTest, `hw.tr`).

Fixed under decision 11, besides the three above (TroffHyph's first
comment has them all): `digram` and `suffix` cap `hyptr` at NHYP as
`exword` and `getword` do; `dilook` gives 0 for a code outside a to z
(A to Z taken as lower case), and its one-row `bxh` table is read as
that row; `.hw` alone leaves an ended, empty list; `tr2un` is bounded.
casehw's "exception word list full.", written when realloc fails, is
left out.

Left for later:

- `.hy 2` (no hyphen on a page's last line) asks `findt` how far the
  next trap or the page's foot is, which needs `.pl` and the traps:
  7.6. With `.pl 1.5i` the reference leaves the page's last line
  unhyphenated, where poroff, its page still 11i, hyphenates it.
- A word with characters above 7FH (`.hcode` of them, UTF-8 words)
  needs `getch`'s `setuc0`: 7.7.
- The ligatures in words (`fi`, `ff`, `fl`; `alph`'s and `exword`'s
  ligature branches through TroffInput's `ligature` hook): 7.7.
- `maplow`'s single `tr2un` (above) can't be tested until `\(` is read
  (`setch`): in 7.7, add the `.hcode x\(:a y\(:o z\(:u`, `.hw
  pre-xlude` case to TroffHyphTest's h.tr, where poroff should break
  only "prexlude", and check h.tr's `.hcode a\(:a` again with a real ä.
  Done in Phase 7.7, chunk 1 (2026-12-10), with characters devps has,
  in TroffGlyphsTest (`hw.tr`, `hw2.tr`); words above 7FH are its
  `u2.tr`.

Chunk 6 is done (2026-12-10, on Fedora, poc 0.19.0). `src/TroffFill.Mod`
has n5.c's `.nm` (with `getnm`), `.nn` and `.mc`; `src/TroffLine.Mod`
has n7.c's `donum`, which `tbreak` calls when `lnmod` is set (the
margin character was already in `tbreak`, from chunk 3);
`src/TroffOut.Mod` has n2.c's `.output`. `.fl` came with chunk 2.
`test/TroffNmTest.Mod` matches the reference troff's ditroff byte for
byte, with its messages and statuses, on three documents: `.nm` with
absolute, relative and negative numbers, its step, separation and
indent, an argument not a number, and alone; `.nn` with a count and
with none; numbers in no-fill text, at another size, past three digits
and in another environment; `.mc` with and without a distance, a
negative one and one not a number, removed alone and while a line is
being filled (the line still gets it), in no-fill text, with an
indent and with `.ce`; and `.output` with text, a leading quote, copy
mode's `\n` and `\f`, and nothing. No difference from the reference
was found, and nothing was left out.

valgrind is clean on all 26 troff tests on Fedora (children traced,
2026-12-10), and `make test` passes on Fedora and the six BSD hosts
(2026-12-10), the first run there of chunks 2 to 6.

Phase 7.5 is done (2026-12-10, poc 0.19.0).

### Phase 7.6: Pages

- Traps, diversions and their traps, `.bp`, `.ne`, `.sv`, `.os`,
  `.pl`, `.po`, `.tl`, the page number, end of input. `newline`'s
  traps and `eject` are added to 7.5's `newline`.

7.5 left `newline`, `eject`, `findt` and the done hooks in
`src/TroffLine.Mod` with no traps and no diversions, and `pchar1`
in `src/TroffOut.Mod` with only the page. The chunks, each checked
byte for byte against the reference's ditroff:

1. The page (n5.c, t6.c): `.pl`, `.po`, `.vs`, `.pn`, `.bp`, `.ne`,
   `.sv`, `.os`, `.mk`, `.rt`, `.ns`, `.rs`, with the `.v`, `.p`,
   `.o`, `.t` and `.ns` registers.
2. Page traps (n5.c, n7.c): `.wh`, `.ch`, `.vpt`, `findn`, `findn1`
   and `findt`'s traps, `newline`'s `nlt` calling the trap macros,
   "Trap botch", and 7.5's deferred `.hy 2` at the page's end.
3. Diversions (n3.c, n2.c, n7.c): `.di`, `.da`, `.box`, `.boxa`,
   `pchar1` into a diversion, `newline`'s diversion branch, `.dt`,
   `.dwh`, `.dch`, `.z`, `dn`, `dl`, `\!` and `.wbt`'s word, and the
   loops' diversion buffer.
4. `.tl` (with `.pc`'s page character), `.unformat`, `.asciify`,
   `.blm`, and the end of input with traps and diversions (`done`'s
   kin, `.em`). Then valgrind over the tests, the six BSD hosts, and
   AGENTS.md.

Chunk 1 is done (2026-12-10, on Fedora, poc 0.19.0). `src/TroffPage.Mod`
has `.pl`, `.pn`, `.bp`, `.ne`, `.sv`, `.os`, `.mk`, `.rt`, `.rs`
and `.ns`; `.po` is TroffOut's (it moves `esc`), `.vs` TroffWidth's.
TroffOut's `Div` has `.mk`'s place and the trap lists, made by
`NewDiv`. `test/TroffPageTest.Mod` matches the reference's ditroff
and messages byte for byte.

Chunk 2 is done (2026-12-10, on Fedora, poc 0.19.0). TroffLine's
`findt` counts the traps (and a diversion's `.dt` one, for chunk 3),
`findn` and `findn1` find them, and `newline` springs them through
`TroffInput.Control`, with "Trap botch." ending the output as the
C's `done2(-5)` does; `eject` does nothing in a diversion. TroffPage
has `.wh`, `.ch`, `.dwh`, `.dch` (the page's traps until chunk 3) and
`.vpt`. `test/TroffTrapTest.Mod` matches the reference byte for byte,
and with it 7.5's deferred `.hy 2`, which leaves the line before a
trap unhyphenated. `.olt`'s macros, which `newline` also calls, are
7.7's, with `OLT`.

Chunk 3 is done (2026-12-10, on Fedora, poc 0.19.0). TroffPage has
`.di`, `.da`, `.box`, `.boxa` and `.dt`, and the `.z` and `.dilev`
registers. The diversions being made are a stack of TroffOut's `Div`s,
each with the one it is made in (`prev`, the C's `d[dilev-1]`), its
name, its `FLSS` count and `.box`'s environment to go back to; each
writes to its own macro's `Def`, so the C's `offset`, and the loops'
saving of it, have no counterpart. `pchar1` writes into the
diversion, marking with `DIBIT` what isn't a motion or transparent;
`newline`'s diversion branch keeps `dnl` and springs `.dt`'s trap;
`.dwh` and `.dch` set the diversion's traps. `test/TroffDivTest.Mod`
matches the reference's ditroff and messages byte for byte, under
`.do xflag 3` where it uses the extensions: under the default
`xflag 1`, names longer than two letters (`.box`, `.dwh`, `.warn`) and
`\n[...]` are not there (checked with a debug build of the
reference). Found on the way: `.tr` is not yet ported (7.7), so a
test that uses it shows a difference that is no bug; TroffDivTest
leaves it out. The C's `wbt(0)` in `done` (a diversion still being
made at the end of input) is chunk 4's.

Chunk 4 is done (2026-12-10, on Fedora, poc 0.19.0). TroffPage has `.tl`,
with `.pc`'s character as the page number in `%`'s format, and `.unformat`
and `.asciify`, which rewrite a diversion through TroffMacros' new `Rewrite`
(the C's `caseunformat`'s loop is the filter it is given). TroffLine has
`.blm`. `sfmask` is now the C's: an `XFUNC`, a slant or a character
with no size and font takes the environment's. The C's `wbt(0)` in
`done` has nothing to do here: a diversion's text is always followed
by zeros. `test/TroffTitleTest.Mod` matches the reference's ditroff
and messages byte for byte. It covers `.tl` at page traps, in a
diversion, with `\w`, more than three parts and a motion as its
delimiter; `.unformat` and `.asciify`, including a hyphenated word;
`.blm` both in fill mode and in no-fill mode; and the end of input
with `.em`, `.ex`, traps and a diversion left open. Found on the way:
the reference's `.em` macro, if it reads a diversion still being
made, reads what it appends to and loops forever, so the test closes
the diversion first.

A last input line with no newline (#1b, the user's choice,
2026-12-10). The C's `getch0` reaches the end of the input inside
`getword`, and `done` sets the line with the words before the last
one. So `One line`, unterminated, sets "One", loses "line", and
starts an empty second page. A last request is lost too (`.tm hi`
prints nothing). groff sets "One line" on one page and runs the
request. Chosen: #1b, groff's way, rather than #1a, the reference's.
TroffInput's `NextFile`, at the end of all the input after a last
byte that isn't a newline, gives a newline first (`inputEnded`). A
`.so` file with no final newline still joins onto the next line, as
it does in both. TroffTitleTest's `en4`, `en6`, `en7` and `en8` have
no final newline; their expected output is the reference's for the
same files with one, which poroff's output matched byte for byte
before that output was made the expected one. Listed in
`docs/user/differences.md`.

valgrind is clean on all 31 troff tests on Fedora (children traced,
2026-12-10), and `make test` passes on Fedora and the six BSD hosts
(2026-12-10), the first run there of Phase 7.6.

Phase 7.6 is done (2026-12-10, poc 0.19.0).

### Phase 7.7: The typesetter device

- `t6.c` and `t10.c` on the font modules of Phase 5: widths, sizes,
  fonts and mounting, ligatures, `\N`, `\(xx`, `\[name]`, special
  fonts, and ditroff output, past what 7.5 brought forward (its
  chunks 1 and 2).
- troff's command line (n1.c's `main` and its options, `src/troff.Mod`),
  with `-o`'s page list and `-a`'s `outascii` (the user's choice,
  2026-12-09), so that 7.8's corpus can run.
- The ligatures fill in TroffInput's `ligature` hook (`getlg`, with
  `lg`) and mark `gchtab` through `TroffInput.Mark(k, LgBit, ...)` as
  `addlig` does (Phase 7.3, chunk 1).

The chunks (2026-12-10), each checked byte for byte against the
reference's ditroff. `.char` and its kin, `.pi`, `.lc_ctype` and
`.psbb` stay 8.4's; kerning and `.track` stay 8.2's:

1. Characters by name and number (t6.c, t10.c, n1.c): `\(`, `\[`,
   `\C`, `\N` (`setch`, `setabs`, `findch`, `specnames`), characters
   above 7FH (`setuc0`, `un2tr`, `tr2un`, `ufmap`), the special fonts'
   search (`findft`, `onfont`), `.fallback` and `.hidechar`; and what
   7.5 left for `\(`: the classes' and `.tc`'s and `.lc`'s arguments,
   and TroffHyphTest's `.hcode` cases.
2. Font requests (t6.c, n5.c): `.tr`, `.trin`, `.trnt`, `.ftr`,
   `.bd`, `.cs`, `.fzoom`, `.fspacewidth`, `.spacewidth`.
3. Ligatures (t6.c, n7.c, n8.c): `.lg`, `.flig`, `.fdeferlig`,
   `getlg` through TroffInput's hook, `addlig`, `dellig`, `setlig`,
   and the ligatures in `.unformat` and `.asciify` (`lgrevtab`) and in
   hyphenation.
4. Drawing and the device's commands (n9.c, t6.c, t10.c): `\l`, `\L`,
   `\D`, `\b`, `\o`; `\X`, `\Y`, `\P`'s `OLT`, `\A`, `\T`, `\W`;
   `.papersize`, `.mediasize`, `.cropat`, `.trimat`, `.bleedat`.
5. troff's command line (n1.c's `main`, `src/troff.Mod`), `-o`'s page
   list and `-a`'s `outascii`, with case tests in `test/cases/troff`.

#### Phase 7.7, chunk 1: characters by name and number

`src/TroffGlyphs.Mod` (t6.c's `setch`, `setabs`, `postchar1`,
`postchar`, `ufmap`, `un2tr`, `setuc0`, `casefallback`,
`casehidechar`; n1.c's name search for `\U`) fills TroffEscapes's
`setch`, `setabs` and `special` hooks and TroffInput's `setuc0`, and
registers `.fallback` and `.hidechar`. `.char` and its kin stay 8.4's.
The font tests (TroffWidthTest to TroffTitleTest) now set it up in
their children.

Found and fixed in poroff:

- `MINUS`, and the codes of `\'`, `` \` `` and `\_` (TroffMacros's
  `minus`, `acute`, `grave`, `under`), were never set from the device:
  the tests set stand-ins (400 to 403). TroffFonts's `SpecNames` now
  sets them, as `c_minus` and its kin are; the tests that load no
  fonts keep the stand-ins. `\U'2D'` showed it.
- TroffOut's `pnc` put out an empty name for the extra one after the
  device's (`nchtab - 1`), which the C's `chtab` points at the start of
  `chname`, the device's first name: `\N'-1'` was `Chy` in both then
  (it is an error in poroff now, #3b below).

Differences, under decision 11 (docs/user/differences.md):

- `\N'0'` to `\N'31'` on an AFM font: the C reads `fitab[f][-32]`
  to `fitab[f][-1]` (t6.c:256, t10.c:735), and the reference crashed.
  poroff takes such a character for one not on the font
  (TroffGlyphsTest's `n0.tr`, expected output poroff's).
- `.hcode` of letters to special characters, then `.hw`: the user's
  fix of 7.5, chunk 5, now tested (above, and TroffGlyphsTest's
  `hw.tr` and `hw2.tr`). TroffHyphTest's `h.tr`, with a real ä now,
  sets what the reference sets alone on that paragraph, which is
  clean under valgrind (its digram tables are static, so a read past
  them is not seen).

Three of the C's behaviours, raised with the user, who chose to fix
each toward groff (2026-12-10, "do #1b #2b #3b"; in
docs/user/differences.md):

- #1b: un2tr prints "no glyph available for %U" with `%U` as it is,
  the same `errprint` bug as n9.c's "ignoring '%U'" (Upstream bugs).
  poroff prints the code, "no glyph available for U+263A". groff
  says "special character 'u263A' not defined".
- #2b: un2tr's last search of the special fonts reuses `i`, the font,
  for `ufmap`'s result, so it searches smnt, then 1 over and over.
  poroff searches every position, as groff searches every special
  font. Only a code that a font's Unicode table has and no glyph name
  gives (an OpenType font's) gets that far, so no devps test reaches
  it; it is not tested.
- #3b: `\N` of a negative code: `setabs` checks only the top, so
  `\N'-1'` is the device's extra name, `\N'-2'` its last, and lower
  ones are other characters and then motions (after `\N'-300'` the
  reference puts out `V-8376607`). poroff says "negative character
  code in \N: -1" and sets nothing, as groff ("expected nonnegative
  indexed character value; got -1") does.

Tested in `test/TroffGlyphsTest.Mod`: `\(xx`, `\[name]` (the
device's names and the AFM fonts' PostScript names), `\C`, `\N`, `\U`,
UTF-8 text in R, I, CW and S, un2tr's spaces and hyphens, the special
fonts and fallbacks, `.fallback`, `.hidechar`, `.nr .g 1`'s names,
the warnings, `\(` in `.tc` and `.lc`, `c` of special characters in
`.if`, and hyphenation of words above 7FH. It matches the reference
troff's ditroff and messages byte for byte (2026-12-10, poc 0.19.0),
apart from `n0.tr`, `hw.tr`, `hw2.tr`, `n2.tr`, `neg.tr` and the
"no glyph" messages, which are poroff's, checked by hand. valgrind is clean
on all 32 troff tests on Fedora (children traced, 2026-12-10). `make test`
passes on Fedora and on the five x86 BSD hosts (2026-12-10, poc 0.19.0);
FreeBSD arm64 waits for the end of Phase 7.7 (AGENTS.md, "Testing on the BSD
hosts").

#### Phase 7.7, chunk 2: font requests

`src/TroffFontReqs.Mod` (n5.c's `casetr`, `casetrin`, `casetrnt`;
t6.c's `caseftr`, `casebd`, `casecs`, `casefzoom`,
`casefspacewidth`, `casespacewidth`; afm.c's `unitconv`) registers
the nine requests. The tables they fill were TroffFonts's already, and
TroffWidth and TroffOut read them; TroffFonts gains `trintab`, and
TroffPage's `.asciify` now gives back `.trin`'s characters through it.
TroffWidth's `FindPs` and TroffOut's `Ptps` are exported for `.cs` and
`.fzoom`.

Found and fixed in poroff: TroffFonts set `trtab` of `UNPAD` and
`STRETCH` to a space but not `trnttab`, as `init1` does.

Under decision 11 (Upstream bugs): `.bd S F N` with F not found sets
nothing, where the C writes `bdtab[-1]`; `.asciify` reads `trintab`
only with a code in the table.

What the tests can't show on devps:

- `.spacewidth`: an AFM font's own space width is `fontab[f][0]`
  (afm.c:1013), so both of `getcw`'s branches give the same width.
  The test shows only that it is read.

Traced on 2026-12-10 against the reference: `.bd S1 F N` does
embolden under `.xflag 0`. The character must come from a special
font while F is current, as `\(dg` does on S, which lacks it, and it
is struck twice on F. `getcw` reads `sbold` and `bdtab` when the line
is output, so a later `.bd S1 G N` on the same filled line changes
what is emboldened. Under xflag 0, `.do` is not a request and long
names are cut to two letters (`.xflag` is read as `.xf`), so a
document cannot leave xflag 0. poroff does the same under xflag 0
(the test's `bdx` scenario, which matches the reference).

The user's choice (2026-12-10), #1b: `.bd S F N` emboldens a
special font's character while F is the font it was asked for in,
under every xflag, as groff does. The C's `getcw` sets `xfont` to the
special font when xflag isn't 0, before it tests `xfont == sbold`
(t6.c, lines 292-308), so that test held only when F was the special
font itself. poroff's `Getcw` tests the asked-for font (`ofont`) for
the special fonts, and the fallback font, as the C does, for
`.fallback`'s. Listed in `docs/user/differences.md`; `bd.tr`'s
expected output is poroff's, checked by hand (`Cdg h3Cdg` on f9).

Tested in `test/TroffFontReqsTest.Mod`: `.tr` (pairs, an odd one,
names, a newline, a motion), `.trin` with `.asciify`, `.trnt` with
`\!`, `.ftr`, `.bd`, `.cs`, `.fzoom`, `.fspacewidth` (with a negative
width's warning) and `.spacewidth`. It matches the reference troff's
ditroff and messages byte for byte, apart from #1b in `bd.tr`
(2026-12-10, poc 0.19.0), and is clean under valgrind on Fedora.
`make test` passes on Fedora and on the five x86 BSD hosts
(2026-12-10, poc 0.19.0).

#### Phase 7.7, chunk 3: ligatures

`src/TroffLig.Mod` (t6.c's `getlg`, `strlg`, `caselg`, `addlig`,
`dellig`, `setlig`, `getflig`, `caseflig`, `casefdeferlig`) keeps
`lgtab`, the chains by font position, and `lgrevtab`, each
ligature's letters, and fills three hooks: TroffInput's `ligature`
(`getlg`, which `getch` calls for a character marked `LgBit`),
TroffMacros' `ligature` (the letters, for `.asciify` and hyphenation)
and a new one, TroffFonts' `setlig`, which `MountDevFont` and
`LoadAfm` call, as `setfp` and `loadafm` call `setlig`, so the
ligatures follow the font mounted (`.fp 5 R` brings R's; a failed
mount, by the C's reading, doesn't call it). TroffPage's `.asciify` now spells a
ligature out (n3.c, 2033-2038), and TroffLine's `movword` splits a
ligature at a hyphen point inside it (n7.c, 1137-1160, 1174-1204):
the letters before the point end the line before the hyphen (`lgs`),
the rest begin the next (`lge`), and the fit tests count `lgs`'s
width. A hyphen point falls inside a ligature only through `.hw` until
`.hylang` (8.1), whose `hyext` also makes `alph` take a ligature as a
letter. The reference hyphenates such a word at the default xflag but
not under `.do xflag 3`, and poroff matches it in both.

The user's choice (2026-12-10), #1b: `.lg 2` sets two-character
ligatures only, as the manual says and groff does (groff -Tdvi gives
`ff` then `i` for "office"); the C's `getlg` lets a third character
through (Upstream bugs). Listed in `docs/user/differences.md`;
`chain.tr`'s expected output is poroff's, checked by hand. It shows
only with a font that has `ffi` or `ffl` (OpenType, or `.flig`):
devps's AFM fonts have only `fi` and `fl`.

Under decision 11: the bugs in Upstream bugs, "The ligature tables'
C bugs".

Not here: `outascii`'s ligatures (n2.c, 313, `-a`) are chunk 5's;
hyphenhnj's (n8.c, 611) 8.1's; the paragraphs' (n7.c, 3327) 8.3's.
The tests other than TroffLigTest and TroffFontReqsTest set their
text without TroffLig, so with no ligatures; their documents have
none to make.

Tested in `test/TroffLigTest.Mod`: `.lg`, ligatures following
`.fp`, `.flig` (chains, a step missing, deleting and a cut chain,
the warnings, the old numeric form, `-12`, `+`), `.fdeferlig`,
`.asciify`, and the split at a hyphen under `.ad b`, `.ad l`,
`.minss`, in italic and in a diversion. It matches the reference
troff's ditroff and messages byte for byte, apart from #1b in
`chain.tr` (2026-12-10, poc 0.19.0), and is clean under valgrind on
Fedora, as are TroffFontReqsTest, TroffHyphTest, TroffFillTest,
TroffPageTest and TroffDivTest. `make test` passes on Fedora and on
the five x86 BSD hosts (2026-12-10, poc 0.19.0).

#### Phase 7.7, chunk 4: drawing and the device's commands

`src/TroffDraw.Mod` (n9.c's `connectchar`, `setline`, `setov`,
`setbra`, `setvline`, `setdraw`) fills TroffEscapes's hooks for
`\l`, `\L`, `\o`, `\b` and `\D`, pushing back the characters and
motions that draw them; TroffOut's `ptout0` writes `\D`'s `DRAWFCN`
as a D command and `\X`'s text through `outascii`.
`src/TroffDevice.Mod` (t6.c's `getref`, `setanchor`, `_setlink`,
`setlink`, `setulink`, `setpapersize`, `casepapersize`,
`casemediasize`, `cutat`, `casetrimat`, `casebleedat`,
`casecropat`; n5.c's `setolt`) fills the hooks for `\A`, `\T`, `\W`
and `\P` and registers `.papersize`, `.mediasize`, `.trimat`,
`.bleedat` and `.cropat`. TroffOut gained t10.c's `ptanchor`,
`_ptlink`, `ptyon` (`\Y`), `ptpapersize` and `ptcut`, the lists and
boxes they write from, and `pchar1`'s `OLT`; TroffLine's `newline`
calls `\P`'s macros, the last first, once a line is on the page (not
in a diversion); TroffMacros' `OpenText` reads `\Y`'s macro without
marking it used. `\Z` moved to Phase 8.4 with `.char` (the user,
2026-12-10).

Long names: the documents begin `.do xflag 3`, without which the
reference reads `.papersize` as `.pa` (and `.xflag 3` as `.xf`); a
debug build of the reference (`-O0 -g`, from a `git archive`) showed
it, with `control()`'s names.

The user's choices (2026-12-10): #1b, `\l` of a character of no
width draws nothing and says so, where the C dies (groff is silent);
#2b, a `\W` link over a line end is a ULink of its own, where the C
writes a Link named from the `\T` links; #3b, "motion terminates
name" and "illegal character terminates name" only under `.warn`'s
input class, as poroff has given them since 7.3, where the C always
gives them (Upstream bugs). Listed in `docs/user/differences.md`;
the expected files they change are poroff's, checked by hand.

Under decision 11: `\D`'s arguments read past, the ellipse's motions
unset, `\o`'s `o[NOV]`, and an unended `getref` name (Upstream bugs).

Found and fixed in poroff: TroffWidth's `GetKw` looked at
`F.pos[fbits]` before it checked for an `XFUNC`, whose font bits are
its function, so a link marker next to a letter (a ULink's, 22)
halted with "index out of range"; it now checks first, as the C's
`||` does. A `\T` or `\W` in a link's name ends the link, as in the
C, which sets `linkin` before `getref`; doing it after made each one
begin another, without end.

Tested in `test/TroffDrawTest.Mod` (`\l`, `\L`, `\o`, `\b`, `\D`,
`\X`) and `test/TroffDeviceTest.Mod` (anchors, links over lines and
nested, `\P`, `\Y`, the paper sizes and boxes). They match the
reference troff's ditroff and messages byte for byte apart from
decision 11's `drawbad.tr`, `anchorbad.tr`, `linkbad.tr` and
`anchorlink.tr`, #1b's `lzero.tr`, #2b's `anchor.tr`, `ulink.tr` and
`ulink2.tr`, and #3b's `anchor.tr` messages (2026-12-10, poc 0.19.0).
valgrind is clean on all the troff tests, and `make test` passes on
Fedora and the five x86 BSD hosts (2026-12-10). Phase 7.7, chunk 4 is
done.

#### Phase 7.7, chunk 5: troff's command line

`src/troff.Mod` (n1.c's `main`, `init2`, `cvtime`, `getpn`, `ctoi`;
t10.c's `dostop`): the options as the C reads them (`-F`, `-`,
`-i`, `-q`, `-n`, `-u`, `-s`, `-t`, `-r`, `-d`, `-m`, `-c`, `-o`,
`-T`, `-x`, `-X`, `-z`, `-a`, `-f`, `-#`, `-V`), `TYPESETTER` and
`TROFFMACS`, the start's registers (`.g`, `$$`, and the date's `dy`,
`dw`, `yr`, `mo`, `hours`, `minutes`, `seconds`, `year`, from
poDateTime), then the modules' `Init`s and TroffMain's loop.
TroffOut's `pchar1` calls `outascii` under `-a`; TroffLine takes
`-o`'s list (`getpn`) and `-s`'s stops (`dpn`, `dostop`).

Found in the C (2026-12-11):

- `npnflg` starts at 1 (ni.c), so the first page takes `npn`, which
  `-n` sets; poroff's TroffLine started it FALSE, which gave the same
  pages without `-n` but would have made `-n` do nothing. Now 1.
- `-z` falls through into `-a`'s case (`ascii`, `nofeed`): kept.
- `-F` with nothing attached takes the next argument as the font
  directory, whatever it is: kept.
- `-o` with too many numbers exits with `done3(-3)`, status 253: kept.
- With `TROFFMACS` set, `tryfile` leaves the path it tried in
  `mfiles[nmfi]` even when it fails, and `mflg` counts it, so
  `nextfile` tries to open it, says "cannot open file
  <TROFFMACS><name>", and exits 2 before any text is set (traced
  2026-12-11; Upstream bugs, Phase 2): kept, a consequence of the
  search, not a fault.

The user's choices (2026-12-11):

- #1b: `-V` prints `poroff troff, 0.0.0 (prerelease)`, where the
  reference prints `Heirloom doctools troff, release 191015`.
- #2b: "Cannot find library -m<name>" without the blank line after it
  (the C's message ends in its own `\n`, and `errprint` adds one);
  the wording and status 2 stay.
- #3b: `-r` or `-d` with a one-character name and nothing after it
  (`-ra`) is read as groff reads it, an empty value, where the C says
  "wrong options" and ignores it.
- #4a: no signals are caught, so SIGHUP, SIGINT, SIGPIPE or SIGTERM
  kill troff (status 128+n), where the C exits quietly with status 1.
  pounix can't catch signals yet (its `000-todo.org`).
- #5a: `-a` doesn't `chmod` the terminal (n1.c's `mesg`, which also
  reads an uninitialised `stat` buffer when there is no terminal).

Also in this chunk:

- n4.c's built-ins that need the command line: `.A` (`-a`), `.T`
  (`-T` given), `.V` and `.H` (the device's units) in TroffDevice,
  `.F` (the file being read) in TroffInput, `.X` (`-x`'s value, when
  not 0) and `.Y` (troff's revision, 8.77, under an xflag) in
  TroffMain. `$$` is poc's `Platform.PID`.
- `-u<n>` emboldens font position 3 by n (0 to 50; `initbdtab[3]`),
  as `.bd 3 n` would, until a font is mounted there: TroffFonts'
  `initbd`.
- Decision 11: with `TROFFMACS` set, a `-m` not found under it leaves
  a slot of `mfiles` unset that `nextfile` reads later (`-mfoo -mbar
  -mm.tmac`, only `m.tmac` there: "cannot open file" of stray bytes,
  status 2). poroff's slots start empty, and an empty one reads no
  file (docs/user/differences.md). The finding above, when the last
  `-m` is the one not found, is unchanged and still the same in both.

Results (2026-12-11, poc 0.19.0, Fedora): the reference and poroff run
the same, output, messages and status, over every option above, alone
and together (`-o`'s lists up to 18 numbers, `-s` with `-f` and `-o`,
`-r` and `-d` long and short, `-m` with and without `TROFFMACS`, `-`
and `-i` from standard input, the registers in every `-x`), apart
from #1b, #2b, #3b and the `mfiles` fix. 41 cases in
`test/cases/troff` (three `.differs`: `version`, `m-nosuch`,
`r-one`). `make test` passes, and valgrind is clean over the 41 cases
and the `mfiles` run, and the tests pass on the six BSD hosts
(2026-12-11). Phase 7.7, chunk 5 is done, and with it Phase 7.7.

### Phase 7.8: The core corpus

- `-ms` and `-man` documents and tbl output (Phase 4), compared with
  the reference (quickstart moved to Phase 8.5, below). podoc's
  ms output goes through `make compare` from here on.
- `make valgrind` on the troff cases.

#### Survey (2026-12-11, Fedora, poc 0.19.0)

Before the chunks, troff was run over the documents at hand, with
`TROFFMACS` pointed at the reference's `tmac` for both sides, and
the ditroff compared byte for byte:

- Upstream's `test/tbl` documents (the twelve `.roff`, `tbl.roff`,
  `ND.roff -ms`, `tbl.doc -ms`, `mm.roff -mm`): all the same.
- Upstream's 24 man pages (`*.[1-8]` and `*.[1-8].in`), `-man`:
  `man.7` differs where it uses characters made by `.char` in
  `tmac.gchar` (`\(la` and its kin), which waits for `.char` (Phase
  8.4). (The survey's first count, 40 pages, was wrong, and the ten
  mdoc pages were read with `-man`, not `-mandoc`: chunk 2 sets them
  as they should be.)
- 47 podoc ms files (its 46 `test/cases/*.ms` and
  `data/templates/default.ms`), through `tbl | eqn | troff -ms`: the
  ditroff is the same in all 47. Standard error differs only by the
  agreed single "Can't load font" (Phase 7.5, chunk 1, #3b), from
  podoc's `\f[CR]`: the reference writes each such line twice.
- `doc/quickstart`, and the `just`, `fonts` and `troff` manuals,
  differ: they use `.char`, `.hylang`, `.kernafter`, `.kernbefore`,
  `.rhang`, `.track`, `.lc_ctype` and other Phase 8 requests.
- Requests still unported: `.pi`, `.cf`, `.db`, `.char`, `.fchar`,
  `.rchar`, `.lc_ctype`, `.psbb`, and Phase 8.1 to 8.3's. The `s`,
  `m` and `e` packages use none of them; `an` uses only `.char`.

Found by the survey and fixed: a backspace in the text (n1.c's
`getch`, `k == '\b'`) is a motion back by a space's width in the
current font and size. TroffInput's `Getch` had the hook, but nothing
set it; TroffWidth's `Backspace` now does (`eqnchar.7`'s `O\b+`).
Case `backspace`.

Also: `GNUmakefile` unexports `TROFFMACS`, `TYPESETTER` and
`TROFFONTS`, so a user's environment can't change the tests' results
(`m-nosuch` failed with `TROFFMACS` set).

#### Choices (the user, 2026-12-11)

- #1a: `doc/quickstart` moves to Phase 8.5, with the manuals, and
  `man.7` waits for `.char` (Phase 8.4); `.char` isn't brought
  forward.
- #2b: podoc's ms files are copied into poroff, with a note saying
  where they come from, rather than read from a podoc checkout.
- #3a: the reference's doubled "Can't load font" message is halved by
  `tools/reffix`, in standard error, as a mechanical difference.

#### Chunks

1. The macro packages: upstream's `tmac.d`, the 47 files its
   `Makefile.mk` installs, in `data/doctools/tmac`, the ten `.in`
   files given their paths by `tools/installdata` (now given LIBDIR,
   where the tools will find the data), and `tools/normalize` mapping
   the macro directory as it maps the font directory.
2. The corpus: troff `-ms`, `-man` and `-mm` runs in
   `test/corpus.txt`, over upstream's tbl tests and man pages and
   podoc's ms files, with `tools/reffix` halving the "Can't load
   font" lines.
3. `make valgrind` on the troff cases (in the end every tool's).

#### Chunk 1 (2026-12-11, Fedora, poc 0.19.0)

The 47 files `make` puts in `build/lib/poroff/doctools/tmac` are the
reference's installed ones but for the paths (`diff -r`, the paths
made the same), and `make install` writes `$(LIBDIR)`'s paths into
them. With no `TROFFMACS`, each troff reading its own packages,
`tbl ND.roff | troff -ms`, `tbl tbl.doc | troff -ms`,
`tbl mm.roff | troff -mm`, and `tbl.1` and `mdoc.7` with `-man`
give the same ditroff and messages. `pm.in`'s `.pi @LIBDIR@/pm`
names upstream's `pm` program, which poroff doesn't have yet (mpm,
Phase 16); `.pi` itself is unported. The licences are in LICENSE,
"Data".

#### Chunk 2 (2026-12-11, Fedora, poc 0.19.0)

`test/corpus.txt` gained troff runs over upstream's `test/tbl`
documents (`-ms`, `-mm`), its man pages through `tbl | eqn | troff
-mandoc`, and podoc's 47 ms files in `test/podoc` (#2b, with a
README saying where they come from), and `tools/compare` and
`tools/mkcase` halve the reference's doubled "Can't load font"
through `tools/reffix -e` (#3a).

Found: every mdoc page differed. `.It` read its arguments twice and
said ".BL -tag: Argument expected after .It". The cause is #3b of
Phase 7.4, chunk 2, poroff's stack of `.ie`s: `doc.in`'s `aT` ends a
chain with `.el .ie` and no last `.el`, which leaves an entry on the
stack, and `.It`'s outer `.el` takes it after an `.ie`/`.el` pair
inside its branch. The single flag forgives this, since a finished
pair clears it.

The manual (`doc/troff`) describes a stack ("a subsequent and
matching el ... ie-el pairs may be nested"), as Unix troff and groff
have one. Heirloom had one too, `iflist` and `ifx`, warning
".el without matching .ie" under the class `el`, until upstream's
7987d6a (2015-06-10, ".ie/.el simplified and bug fixed") put the
single `static int el` in its place, just after two changes to mdoc.

- #2 (raised 2026-12-11, chosen by the user that day): #1 the C's
  single flag; #2 keep the stack, as the manual says, and end the
  macro packages' unfinished chains; #3 keep the stack and leave the
  mdoc pages out of the corpus. Done 2026-12-11:
  - The five `.ie`s with no `.el` in the packages, found by a
    script over the 47 files (its other hits read by hand: lines
    continued by `\`, and macros that define macros), became `.if`s,
    each with a comment: `doc.in`'s `aT` and `Ft`, `doc-common`'s
    `Dt`, and `mmn`'s and `mmt`'s `RD`. An `.ie` with no `.el` means
    what `.if` does, under either rule.
  - An `.el` with the stack empty is warned of under the class `el`
    (16), as heirloom did before 7987d6a; `el` is off by default.
  - Cases `mdoc-tag` (the reference's) and `el-warn` (poroff's,
    checked by hand: `.differs`).
- `pm.in`'s `EQ` has an `.el` after an `.if` (`.if "\\$3"" .ds EE
  ...`, `.el .ds EE \\h'\\$3'`): with the single flag, the `.el` takes
  whatever `.ie` ran last, and with the stack, whatever is left on
  it, so `.EQ I` sets `EE` wrongly or not at all. An upstream bug,
  fixed (the user, 2026-12-11): the `.if` is an `.ie`, marked with a
  comment. Case `pm-eq` (poroff's, checked by hand: the reference
  gives `EE` empty, then `\h''`, where poroff gives `\h'3m'` and
  `\h'|10n'`). `-mpm`'s "Can't load font" for a font named by a
  no-break space (`IZ`) is the reference's too.

With them, 7 of the 10 mdoc pages are the same. `picpack.1`,
`addbib.1` and `mdoc.7` differ only where they use `\(la`, `\(ra`
and `\(oq`, which `g.in` makes with `.char`, and in the spacing of
those lines; they leave the corpus until Phase 8.4, as `man.7` does.
`make compare` (2026-12-11): every troff run the same but the
manuals (Phase 8.5), and the three dpost runs of the manuals, as
before. `make test` passes on Fedora and on the five x86 BSD hosts
(2026-12-11, 44 troff cases; 45 with `pm-eq`).

#### Chunk 3 (2026-12-11, Fedora, poc 0.19.0, valgrind 3.27.1)

`make valgrind`, over every tool's cases, not only troff's:

- `tools/vgcases BINDIR TOOL OUTDIR` runs `tools/runcases` with a
  wrapper for the tool that runs valgrind over it by its bare name, so
  the messages and the expected files are unchanged, and checks each
  run's log. Options: `--leak-check=full`, definite and indirect leaks
  counted as errors (poc's collector frees the Oberon heap, so a lost
  block would be the C parts'), `--track-fds=yes`.
- `test/poc-gc.supp` is pounix's (from polibfyaml): the collector's
  reads of stack words never set, and two descriptor uses of
  sssd and pounix. `tools/vgfds` is pounix's `test/vg-fds.sh`: no
  descriptor open at exit but those inherited and the runtime's.
- The first run found no memory error and no lost block, but 80 runs
  (tbl's every file, dpost's error exits, troff's `-o` ending early)
  ended with the input named on the command line still open. The C
  leaves that to the system too, and nothing is lost, but it would
  hide a descriptor leaked on the way (`.so`, `.nx`, the streams). So
  `RoffInput` keeps a list of the Readers open, and `RoffDiag.Exit`
  closes them through a hook (`closeInputs`, RoffInput's `CloseAll`):
  no tool ends with its input open, whatever path it ends by.

Results (2026-12-11): `make valgrind` passes, 343 runs (checknr 26, col
24, dpost 183, soelim 13, tbl 52, troff 45), every output the
expected one and every log clean. `make compare` with every tool
under valgrind (a wrapper directory as its BINDIR, by hand): 133 of
140 runs the same, as without it, and all 140 logs clean, 90 of them
troff's, the manuals' included. `make test` passes on Fedora and on
the six BSD hosts (2026-12-11, FreeBSD arm64 included, at the phase's end).
Phase 7.8 is done.

## Phase 8: troff, heirloom's extensions

### Phase 8.1: Hyphenation with patterns

- libhnj's Liang hyphenation with upstream's pattern files, `.hylang`,
  `.hypp` and the penalties.

#### Survey (2026-12-11, Fedora, poc 0.19.0)

- libhnj (`troff/libhnj/hyphen.c`, LGPL or MPL 1.0) loads a
  dictionary into a finite-state machine: a trie of the patterns'
  letters, built through a hash table, each state falling back to the
  state of its longest proper suffix. `hnj_hyphen_hyphenate` runs
  ".word." through it and gives a level for each byte; an odd one is
  a break after that byte, never after the first byte nor in the last
  two. It works on bytes, so on UTF-8.
- The dictionaries: upstream's seven `hyphen.d/*.dic` (de_DE,
  de_DE@traditional, en_US, fr_FR, it_IT, la_VA, nl_NL), the same as
  the reference's `ucblib/doctools/hyphen`. Each begins with the
  character set's line ("UTF-8", ignored); after it, a line is a
  pattern or a `%` comment. Their longest lines are 74 to 76 bytes;
  none has a second word on a line, blanks at a line's start, a `%`
  after its start, a CR, an empty line, or a digit before a leading
  `.`. Their licences are in LICENSE, "Data".
- troff (n8.c): `.hylang name` loads `HYPDIR/hyph_<name>.dic`, or
  `name` itself if it has a `/`; with no name, it goes back to the
  classic hyphenation. It sets `hyext`, which makes `alph` take digits
  and ligatures and `.nhychar` empty by default (all ported, under
  `hyext`). A name that can't be loaded gives "Can't load <path>" and
  leaves `.hylang` empty. `hyphen`'s dictionary branch splits the word
  at `-` and em dashes, and `hyphenhnj` (with `addc`) hands each part
  to libhnj as UTF-8, its ligatures spelled out, and maps the breaks
  back to characters. `.hypp N M L [P]` (n5.c) sets the penalties,
  which the registers `.hypp` to `.hypp4` give (n4.c); only the
  paragraph-at-once adjusting reads them (n7.c, Phase 8.3).
- The reference on a small document: with `.hylang en_US`, "Inter-
  nationalization" and "repre-sentational" where the classic gives
  "counterrevo-lutionary"; `.hypp 1 2.5 3` gives the registers `1 2.5
  3 0`.
- Memory bugs in the C, fixed (decision 11):
  - `.evc` copies `.hylang`'s string pointer, and a later `.hylang` in
    either environment frees it: valgrind shows the reference reading
    freed memory (`.hylang en_US`, `.ev 1`, `.evc 0`, `.hylang en_US`,
    `.ev`, `\n[.hylang]`).
  - `hyphenhnj`'s buffers are 12 times the word's length less one,
    plus one: one byte for a one-letter word, which `.hy 16` or 32 may
    hyphenate; and for an empty part between two hyphens ("a--b"),
    which `.hy 16` or 32 hands it too, a negative size, so malloc
    gives NULL and `*cp = '\0'` writes through it: the reference
    segfaults once such a word must be broken (chunk 2).
  - `hnj_hyphen_load` writes `pattern[80]` for a 79-byte line.
  - A digit before a leading `.` (`1.ab`) writes `hyphens[-1]`.

#### Choices (the user, 2026-12-11)

- #1b: a dictionary's lines are read whole, not in 80 bytes (the
  first line's, in 20), which split a longer line into wrong
  patterns. As no upstream dictionary has such a line, nothing they
  give changes.
- #2b: every pattern on a line is read, not the first alone, as TeX
  and groff read them. A word beginning with `%` ends the line, as a
  comment (where the C would have read it, after blanks at the line's
  start, its pattern was empty, which does nothing). No upstream
  dictionary has two words on a line.
- #3b: a word with a character above U+FFFF is hyphenated in its parts
  on either side of it, as groff treats such a character as a
  non-letter; the C gives the whole word no breaks.

#### Chunks

1. libhnj: `src/TroffHnj.Mod` (LGPL), the dictionaries in
   `data/doctools/hyphen`, and an oracle, `tools/hnjdump.c` built on
   upstream's `hyphen.c` patched with #1b, #2b and decision 11's fix
   (`tools/hnjdump.patch`, `tools/mkhnjdump`), against which
   `test/TroffHnjDumpTest.Mod` checks the module.
2. troff: `.hylang`, `hyphenhnj` and the dictionary branch of
   `TroffHyph.Hyphen` (with #3b), `.hypp`, and the registers, checked
   against the reference's ditroff; the five x86 BSD hosts, then
   FreeBSD arm64 at the phase's end (`.hypp`'s registers are floating
   point).

#### Chunk 1 (2026-12-11, Fedora, poc 0.19.0)

`src/TroffHnj.Mod` ports `hnj_hyphen_load` and `hnj_hyphen_hyphenate`
by meaning: the states in an array, each with its transitions, match
and fallback, and the hash table only while loading. `Load` gives NIL
for a file that can't be opened; a read error ends the dictionary, as
the C's `fgets` does (a directory, where it opens, was an empty
dictionary on Linux, as the C's; chunk 2's #1b refuses it). The dictionaries are upstream's,
unchanged, in `data/doctools/hyphen`.

The oracle, `tools/hnjdump.c`, includes upstream's `hyphen.c`, copied
and patched by `tools/mkhnjdump` with `tools/hnjdump.patch` (#1b,
#2b, decision 11's `hyphens[-1]`), and prints each word's levels.
`test/TroffHnjDumpTest.Mod` prints the module's the same way, over
upstream's seven dictionaries, each with a word list in `test/hnj`
(`tools/mkhnjwords`: 1500 words of `/usr/share/dict/words` for en_US;
for the others, which have no word list on Fedora, 600 words each made
of two or three of the dictionary's own patterns' letters), and
`test/hnj`'s own dictionaries with `edge.words`: `edge.dic`, the
reading's corners, `empty.dic`, `cset.dic` and one not there. It
matches the oracle byte for byte, and is clean under valgrind.

By hand, the oracle and the module (through a driver like the test)
gave the same levels for each of 484,959 words (`/usr/share/dict/words`
and the test's lists) with each of 30 dictionaries: upstream's seven
and the 23 in Fedora's `/usr/share/hyphen` (libhyphen's, 46 of whose
lines have two words, read under #2b).

#### Chunk 2 (2026-12-11, Fedora, poc 0.19.0, valgrind 3.27.1)

`src/TroffHyph.Mod` gains `.hylang` (`casehylang`), `.hypp`
(`casehypp`), the registers `.hylang` and `.hypp` to `.hypp4` (the
penalties over `PENALSCALE`, as reals), and `hyphen`'s dictionary
branch with `hyphenhnj` and `addc`, through TroffHnj. A word with a
character above U+FFFF is split there and its parts hyphenated alone
(#3b); the buffers are sized from the bytes a part needs, and an empty
part is skipped (decision 11).

`.hylang` is an extension request: without `.do xflag 3` (or `-x3`)
both troffs ignore it silently, and the classic hyphenation applies
(`hylang-noxflag`).

Its cases, `test/cases/troff/hylang*`, match the reference's ditroff
and messages, apart from #3b (`hylang-sup`), #1b (`hylang-dir`) and
the crash below (`hylang-empty`), whose expected files are poroff's, checked by hand:
the registers, a name not found, a path with `/`, going back to the
classic; `.evc`; ligatures (fi, ffi, ffl under `.hy 1` and 14, `.lg
0`, italic); de_DE with umlauts and ß under `.hy 4` and 8, fr_FR,
nl_NL with `.hcode`; hyphens, em dashes, digits, punctuation, `.hw`,
`.hc` and `\%`; and a character the font hasn't. `tools/normalize`
makes the hyphenation directory `@LIB@/hyphen`. Clean under valgrind
(`make valgrind VGTOOLS=troff`, and TroffHnjDumpTest). The tests
pass on the five x86 BSD hosts (2026-12-11, with #1b), and on FreeBSD arm64
(2026-12-11): the six. Phase 8.1 is done.

Chosen (the user, 2026-12-11):

- #1b: `.hylang` of a directory is refused as a file not found is
  ("Can't load", `.hylang` empty, the classic hyphenation kept), as
  groff refuses it; the C took it for an empty dictionary on Linux,
  so no word broke, and read its bytes on NetBSD (`hylang-dir`).

Found in the reference, not reproduced:

- The empty part above: `.do xflag 3`, `.hylang en_US`, `.hy 48`,
  `.ll 0.01i`, then `x a--b` segfaults; `x a-b` doesn't.
- Loading `Quivira.otf` (Quivira 4.1) segfaults, with no
  hyphenation at all. Upstream's otf.c alone (`tools/afmdump.c`)
  crashes on it too, and the oracle patched with Phase 5.3's agreed
  fixes doesn't: it is one of the memory bugs RoffOtf already fixes.
  poroff loads it and sets text in it.

### Phase 8.2: Microtypography

- Kerning (`.kern`, AFM and OpenType pairs), letter spacing and
  tracking, hanging punctuation, character protrusion, the adjustment
  limits.

#### Survey (2026-12-11, Fedora, poc 0.19.0)

- Already ported by 7.5 and 7.7: the AFM and OpenType pairs in
  `getkw` (TroffWidth's `GetKw`, `KernAdjust`, with `kern` set from
  the xflag as `ptinit` does), `kernadjust`'s calls throughout the
  line builder, `.track`'s table in `getcw` (`lasttrack`), the output
  of `x X Track` and `x X HorScale`, `storelsp`, `storelsh` and
  tbreak's letter spacing and shrinking from `lspcur` and `lshcur`,
  and the environment's fields for all of this phase's settings.
- Not yet (t6.c unless named): `.kern`, `.fkern`, `.kernpair` (its
  hash table, `kadd`, `klook`, `findchar`, and `kzap` when a font is
  mounted again), `.kernafter` and `.kernbefore` (`kernsingle`, and
  their part in `getkw`), `.track`, `.feature` (an OpenType font's
  GSUB single substitutions into `.ftr`'s table); `.lhang` and
  `.rhang` (`kernsingle` again; n7.c's `setlhang`, and `setrhang`'s
  hang); `.letadj`, `.letspc`, `.letshp`, `.letcalc`, `.letstren`,
  `.letthresh` and `.wrdspc`, which drive n7.c's `letshrink` and
  `letgrow` (two ways, `_gr` and, under `.letcalc` 1 to 4, `_rf`),
  with `lspcomp` and `let_spclen`; `.lsm` (n5.c; a line's leading
  spaces call a macro in place of breaking); `.wsmark` and `.wswarn`
  (n7.c's word-space ratio, put in the margin character or warned
  of); and the registers `.lshmin`, `.lshmax`, `.lspmin`, `.lspmax`,
  `.letss`, `.wsmark`, `.wswarn`, `.wswarnlwr` and `.wswarnupr` (n4.c).
- Left to 8.3, as only the paragraph-at-once code reads them: `.letpen`,
  `.rhanglevel`, `.wscalc`, `.wsmin`, `.linepenalty`, `.looseness`,
  `.adjpenalty`, `.overrunpenalty`, `.lastlinestretch`, `.elppen`,
  `.exhyp`, `.pshape`, and `.padj` itself.
- Memory bugs in the C, to fix (decision 11): `getfeature` leaves its
  name's last byte but one unset when the name fills the buffer, and
  then compares it; `kernsingle` allocates its table by the size of a
  pointer, not of an int (the wrong size, which over-allocates on
  64-bit hosts only by luck; poroff's `SetSingle` sizes it by its
  elements).

#### Chunks

1. Kerning and tracking: `.kern`, `.fkern`, `.kernpair`, `.kernafter`,
   `.kernbefore` (TroffWidth's `GetKw`), `.track` and `.feature`.
2. Hanging punctuation: `.lhang`, `.rhang` (TroffLine's `Setlhang`,
   `Setrhang`).
3. Letter spacing and shrinking: `.letadj`, `.letspc`, `.letshp`,
   `.letcalc`, `.letstren`, `.letthresh`, `.wrdspc`, `letshrink`,
   `letgrow`, and their registers.
4. `.lsm`, `.wsmark` and `.wswarn`, and their registers; valgrind,
   the BSD hosts (FreeBSD arm64 among them, as chunk 3 is floating point).

#### Chunk 1 (2026-12-11, Fedora, poc 0.19.0)

`src/TroffKern.Mod`: `.kern`, `.fkern`, `.kernpair`, `.kernafter`,
`.kernbefore`, `.track` and `.feature` (t6.c). TroffFonts holds
`.kernpair`'s pairs (`kadd`, `klook`, and `kzap` when a position is
mounted again) and each position's `kernafter`, `kernbefore`, `lhang`
and `rhang` tables; TroffWidth gained `findchar` (a character's font
among the fallbacks and specials, for `klook`) and `getkw`'s use of
the pairs and the tables. The cases `kern`, `kernpair`, `kernwarn`,
`track`, `feature` and `supplyttf` match the reference's ditroff byte
for byte, apart from #1b; valgrind is clean over troff's 61 cases, and the
tests pass on the five x86 BSD hosts.
`feature` and `supplyttf` read `test/otf/troff/feat.ttf`
(`tools/mkotftests`: GSUB `smcp`, `c2sc` and `case`, GPOS pairs),
found through `TROFFONTS`, which a case's new `<name>.env` sets
(`tools/runcase`).

Findings:

- A pair given by `.kernpair` replaces the AFM font's kerning for
  it, and `.fkern` doesn't limit it. `.kernafter` and `.kernbefore`
  add to either, and stay over a font mounted again (as in the C),
  where `.kernpair`'s pairs and `.lhang`'s and `.rhang`'s tables go.
- A character after a missing glyph (`\[u00E9]` not on the font)
  ends `.kernpair`'s list, and the rest of the line is then read as
  the next arguments, as in the C; poroff follows it.
- `_unitconv` truncates its division: TroffFontReqs' `Unitconv`
  rounded, and now truncates as the C does (no case changed, as it
  is the identity on devps).
- An OpenType font with no PostScript name was named after its file
  (`feat.TTF`), not troff's name (`GS.TTF`), in `x X SupplyFont`
  since Phase 7.7: TroffFonts' `LoadAfm` now gives RoffAfm the name
  (`namefont`). Test: `supplyttf`.
- Upstream bug, fixed: `casekernpair` (and `kernsingle`) set the
  global `unitsPerEm`, which belongs to the font being read, to 1000
  to convert their own numbers. Each font read sets it again, so
  nothing shows today, but it changes state that isn't theirs.
  poroff's `Unitconv` takes its 1000 as a constant and changes
  nothing shared.
- Decision 11: `getfeature`'s unset byte (above) fixed; `n1.c`'s `%C`
  reads `chtab[-1]` for code 0177, which poroff writes as itself.

Odd behaviours (the user's choices, 2026-12-11):

1. The glyph in "glyph %C not in font %s" (`.kernpair`,
   `.kernafter`, `.kernbefore`) is written by the C library's
   `vfprintf`, whose `%C` is a wide character: `\(ru` comes out as
   U+0092, its internal code. (a) Keep it; **(b) name it as troff's
   own `%C` does (`\(ru`, `U+XXXX`)**. Chosen: #1b.
2. An OpenType font with no PostScript name is named from its
   request code's two bytes: junk for a name of three letters or more
   (`~.TTF`). (a) Keep the two bytes; **(b) troff's whole name**.
   Chosen: #2b.

#### Chunk 2 (2026-12-11, Fedora, poc 0.19.0)

`.lhang` and `.rhang` (t6.c's `caselhang`, `caserhang`, through
TroffKern's `kernsingle`), and n7.c's `setlhang` and `setrhang`'s
hang in TroffLine, with TroffWidth's `Hang` scaling a table's value
to the current size. The cases `hang` (filled text at two sizes and
in italic, `.ad r`, `.ad c`, `.ad l`, `.na`, no-fill, `.ce`, `.rj`, a
negative hang, a remount clearing the tables) and `hang2` (missing
arguments, a font that can't be loaded, a hanging character from
another font, `.ti`, `.lpfx`, an overlong line, `.tl`) match the
reference's ditroff byte for byte; valgrind is clean over troff's 63
cases, and the tests pass on the five x86 BSD hosts. Without its
`.lhang` and `.rhang` lines, `hang`'s output differs in 116 lines, so
the cases reach the hang code.

Findings:

- As the manual says, a left hang is taken before the line's words
  are fitted, a right hang after, added to the line's slack: a large
  one opens holes, a negative one overprints. The left hang is not
  taken under `.ad c` and `.ad r` (n7.c's `leftend` from `movword`),
  nor in no-fill text under `.ce` and `.rj` (from `nofill`); the
  right hang is taken under every mode but `.ad c`. poroff follows
  the C.
- Upstream bug, fixed: n9.c's code that grows the tables when a
  character is defined past `NCHARS` guards `rhangtab[i]` with
  `lhangtab != NULL`, the other table's test. t10.c happens to
  allocate both together, so it shows nowhere today, but it is wrong.
  poroff tests each table on its own: TroffFonts' `SetSingle` grows
  the table it writes, and `Single` gives 0 past a table's end.

#### Chunk 3 (2026-12-11, Fedora, poc 0.19.0)

`src/TroffLetter.Mod`: `.letadj`, `.letspc`, `.letshp`, `.letcalc`,
`.letstren`, `.letthresh` and `.wrdspc` (t6.c), and the registers
`.lshmin`, `.lshmax`, `.lspmin`, `.lspmax`, `.letcalc`, `.letstren`,
`.letthreshlwr`, `.letthreshupr`, `.wsupr` and `.wslwr` (n4.c). In
TroffLine, n7.c's `letshrink` and `letgrow`, both ways (`_gr`, and
`_rf` under `.letcalc` 1 to 4), with `lspcomp` and `let_spclen`,
called from `text`'s adjusting as in the C. The cases `letter` (the
requests' arguments, missing, out of range, not numbers, with scale
indicators, and the registers), `letcalc0` to `letcalc4` (each way
over filled text at two line lengths and two sizes, with `.letstren`
0 and 50, `.letthresh`, `.wrdspc`, `.minss`, `.ss`, `.letshp`,
`.letspc`, `\p`, `.ad l`, a word longer than the line, and `\n(.n`
after each) and `letnan` match the reference's ditroff byte for byte.
valgrind is clean on troff's 70 cases on Fedora, and the tests pass on
the six BSD hosts (FreeBSD arm64 among them, as the chunk is floating
point), all on 2026-12-11 with poc 0.19.0.

Findings:

- TroffOut set `x X HorScale` from a shape's `LETSH` as `1 + k /
  LAFACT` with Oberon's `/` on two integers, a REAL, where the C's is
  a double rounded to its float `horscale`: a glyph's width could then
  be a unit off (seen in `letcalc4`, `HorScale 1.0636`). It is now
  the C's: since 7.5, but reached only now.
- `.wrdspc` sets its two limits only together, and only if the first
  is 0 to 99 and the second 101 to 500 percent. The C divides them as
  floats and compares them with doubles, so 99 (0.99 as a float, a
  little more) and 101 (a little less) are refused: the limits it is
  written to allow. The manual doesn't document `.wrdspc`, and GNU
  troff has none. The user chose (2026-12-11) #1b, an upstream bug
  fixed: poroff compares the percents themselves and accepts 99 and
  101 (`letter`, `docs/user/differences.md`), over #1a, keeping the
  C. Keeping it was also fragile: on the i386 hosts poc
  0.19.0's `SHORT` of a LONGREAL to a REAL compared at once did not
  round to single precision (x87), so the C's refusal, copied there,
  came out an acceptance; worth raising with poc.
- Upstream bug, fixed: `letgrow_rf` subtracts the shapes' growth
  from `ne`, where `letshrink_rf` and `letgrow_gr` add it, against
  `nel`. `ne` is read after that only by tbreak's `lastl`, and only
  when more than the line's width, which it can't be either way, so
  it shows nowhere today, but it is wrong. poroff adds it.
- Upstream bug, fixed: under `.letcalc 4`, `letshrink_rf` and
  `letgrow_rf` divide by `lspnc`, the letters spaced, unguarded; the
  shapes' room (`lshhigh`) with no letter spaced would crash. Every
  character that gives the shapes room counts in `lspnc` today, so
  only `.char`'s characters (Phase 8.4) could reach it. poroff takes
  the term as 0.
- Decision 11 (undefined behaviour, made defined): with no room in
  either way (`.letadj 100 100 18 100 100`) under `.letcalc 4`, the
  share is 0/0, a NaN, which the C converts to an int: x86 gives
  `INT_MIN` and arm64 0, and both are then clamped to 0. poroff's
  `Trunc` gives 0 for a NaN, and the nearest int for a value out of
  range, and its products of ints are made in 64 bits (`MulDiv`).
  Test: `letnan`, which reaches it (checked with a trace).

#### Chunk 4 (2026-12-11, Fedora, poc 0.19.0)

In `src/TroffLetter.Mod`, `.wsmark` and `.wswarn` (t6.c) and the
registers `.wsmark`, `.wswarn`, `.wswarnlwr` and `.wswarnupr` (n4.c);
in TroffLine, `.lsm` (n5.c), its call in `text` in place of the break
a line begun with spaces makes (with `lss` and `lsn` set), and
`text`'s word-space ratio (`WordSpaces`, its bins `Bin`), called
after `.spreadwarn`'s message as in the C, and not for a line that
can't be broken. `RoffReals.F` is printf's `%f` for `.wswarn`'s
message, rounded half-even from the exact value as glibc does
(`test/RoffRealsTest.Mod`, its values from a C program on Fedora). The
cases `wsmark` (the request alone, 0, 1, refused 2 and words, at two
line lengths), `wswarn` (its limits, alone, out of range, not
numbers, `.ad c`, `.na`, the messages), `wspage` (pages 1 to 3 after
`.pn 5`: the message gives the page's count, not `\n%`, and
`.minss`), `wsbreak` (a line of one word: 0 / 0, bin `f`, never
warned of; and none for "can't break line") and `lsm` (two, four
and one leading spaces, filled and not, `.lsm` alone and of a macro
not defined, the registers in the macro) match the reference's
ditroff byte for byte; `wsmc` is #1b's. valgrind is clean on troff's
76 cases on Fedora, and the tests pass on the six BSD hosts (FreeBSD arm64
among them, as `RoffReals` changed and the phase ends), all on
2026-12-11 with poc 0.19.0. Phase 8.2 is done.

Findings:

- `.wsmark` and `.wswarn` put their bin's character in `ic`, `.mc`'s
  margin character, which tbreak clears after the line only while
  `.mc` is off. Under `.mc`, then, the mark replaced `.mc`'s
  character for good, and stood in the margin of later lines it
  doesn't describe: lines not adjusted, not warned of under
  `.wswarn 1`, or after `.wsmark 0`. GNU troff has neither request.
  The user chose (2026-12-11) #1b, an upstream bug fixed: the mark is
  kept apart (TroffLine's `wsbin`) and put in the margin of its own
  line only, in place of `.mc`'s character (`wsmc`,
  `docs/user/differences.md`), over #1a, keeping the C.
- Upstream bug, fixed: `.wswarn`'s upper limit is taken if `n >=
  wswarnlwr`, a percent compared with the lower limit as a ratio.
  poroff compares the two as ratios. As the upper limit must also be
  at least 100 and the lower is at most 1, both give the same, so it
  shows nowhere.
- `.wswarn`'s message gives `realpage`, the pages begun, not the
  page's number.

### Phase 8.3: Paragraph-at-once adjustment

- The paragraph-at-once formatter (`.padj`) and its penalties.

#### Survey (2026-12-11, Fedora, poc 0.19.0)

- Already ported: the environment's fields for all of it (the `pg`
  arrays, `pshapes`, `pgchars`, `pa` and every setting), `\j`, `\J`
  and `.dpenal` (TroffEscapes' `readpenalty`, `setdpenal`), `.hypp`
  and its registers (8.1), `.ad p` setting `pa` under `-x`
  (TroffFill), `.j` counting `pa`, and the letter-spacing helpers
  `getlsp`, `storelsp`, `lspcomp` (8.2).
- Not yet (n7.c unless named): the word penalties (`getword`'s
  `PENALTY` before a `STRETCH` space under `.padj`, `storeword`'s
  `wdpenal` from `PENALTY`, `DPENAL` and `dpenal`); `parword`, which
  stores each word, split at its hyphens and break points, into the
  paragraph (`para`, the `pg` arrays, `growpgsize`, `parlgzero`,
  `makepgpenal`); `parcomp`, a Knuth–Plass dynamic programme over the
  paragraph's break points (costs, `prevbreak`, hyphens in a row,
  `.pshape`'s shapes, adjacent lines' penalties, `.looseness` with
  its 250 nodes, `.elppen` and `.elpchar`, `.overrunpenalty`,
  `.linepenalty`), its costs from `penalty` (`.wscalc 0`) or
  `penalty_rf` (modes 1 to 12, `.wsmin`, `.letpen`, `.exhyp`,
  `.rhanglevel`, the letter adjustment through `addletadj`,
  `subletadj`, `subletspc`, `addletshpraw`); `parpr`, which puts out
  the lines `parcomp` chose, computing again when `.in`, `.ll` or the
  shape changes; `pbreak`, which breaks each line and, when a trap
  springs, runs a main loop nested inside it; `parfmt`, around it all;
  the calls from `tbreak`, `movword`, `casein`, `caseti`, `casell`,
  `.k` (n4.c) and `done` (n2.c); the requests `.padj`, `.pshape`,
  `.wscalc`, `.wsmin`, `.lastlinestretch`, `.overrunpenalty`,
  `.linepenalty`, `.looseness`, `.elppen`, `.elpchar`, `.adjpenalty`,
  `.adjlapenalty` (and its alias `.adjletpen`), `.letpen`, `.exhyp`,
  `.rhanglevel` (t6.c, n5.c), and their registers (n4.c).
- `padj` is troff's, not the environment's, unlike `pa`.
- The nested main loop. `parfmt` pushes a frame marked
  `FLAG_PARAGRAPH` with a `jmp_buf`; when `pbreak`'s `tbreak` springs
  a trap, it runs `mainloop` again (which sets `sjbuf` afresh, so
  `done`'s longjmps land in it, `pbreak` putting the old one back
  after), and `popi`, popping a frame so that a paragraph's frame is on
  top again, longjmps back to `pbreak` from wherever the trap's macro
  ended. poroff has no longjmp: `TroffMain.Run` gets a frame to return
  at, and `Popi` sets `abandoned` with the paragraph's frame as where
  to land, so that the reads unwind as they do for `done`, and the
  nested `Run`, seeing it, returns instead of going on.
- Upstream bugs seen, to fix as wrong logic: `addletadj`, `subletadj`
  and `subletspc` add `getlsp(c) * lspmin` to `llspmax`, not `lspmax`
  (fixed, chunk 4, #1b);
  `growpgsize`'s test for a failed realloc names `pgwdin` three times
  and never `pgspacp` (out of memory halts here anyway).
- Floating point throughout (`penalty_rf`, the costs as `double`), so
  FreeBSD arm64 is in every chunk from 2 on.

#### Chunks

1. The settings: `.padj`, `.pshape`, `.wscalc`, `.wsmin`,
   `.lastlinestretch`, `.overrunpenalty`, `.linepenalty`,
   `.looseness`, `.elppen`, `.elpchar`, `.adjpenalty`,
   `.adjletpen`, `.letpen`, `.exhyp`, `.rhanglevel`, and their
   registers, checked through the registers.
2. The paragraph, without traps: `getword`'s and `storeword`'s
   penalties, `parword`, `parcomp` with the classic `penalty`
   (`.wscalc 0`), `parpr`, `pbreak`, `parfmt`, and the calls from
   `tbreak`, `movword`, `.in`, `.ti`, `.ll`, `.k` and `done`.
3. Traps inside a paragraph (the nested main loop), and `.pshape`'s
   shapes.
4. `penalty_rf` and the `.wscalc` modes, adjacent lines' penalties,
   `.looseness`, `.elppen`, the overrun, the letter adjustment (of
   these, `.looseness`, `.elppen` and the overrun were done in chunk
   2, with `parcomp`);
   valgrind and the six BSD hosts.

#### Chunk 1 (2026-12-11, Fedora, poc 0.19.0)

The settings and their registers are in TroffFill (`.padj`,
`.pshape`, `.elpchar`, with TroffEnv's `GrowPg`, `growpgsize`) and
TroffLetter (the rest). `test/cases/troff/parsettings` gives each
request its arguments, none, bad ones and ones out of range, and
reads every register back, the same as the reference's messages.
Found on the way:

- The request is `.adjletpen` (n3.c); `adjlapenalty` is only the
  register's name and the C function's.
- `.wscalc` clamps to 0..99, and sets its defaults only for 0, 10,
  11 and 12: `.wscalc 120` is 99, which keeps the settings before.
- `caseoverrunpenalty` reads its third argument with `hnumb(&m)`, `m`
  never set, so `+1` or `-2.5` are relative to a number left on the
  stack (4273994 on Fedora). Fixed under decision 11: poroff reads it
  relative to `.overrunmin`. `test/cases/troff/overrunrel` (marked
  `.differs`), `docs/user/differences.md`.

`make test` passes on Fedora and on the five x86 BSD hosts
(2026-12-11).

#### Chunk 2 (2026-12-11, Fedora, poc 0.19.0)

The paragraph is `src/TroffPara.Mod` (`parword`, `parcomp` with the
classic `penalty`, `parpr`, `pbreak`, `parfmt`, `makepgpenal`,
`parlgzero`, and `done`'s `donep` through TroffInput's `doneBegin`),
reached through two hooks in TroffLine: `movword` hands a word to
`parword` and `tbreak` calls `parfmt`. TroffLine's `getword` and
`storeword` keep the word penalties (`\j`, `\J`, `.dpenal`, and
`.padj`'s `\~` as a space with an infinite penalty). TroffFill has
`.in`'s and `.ti`'s early break, `.in`'s and `.ll`'s marks on the next
word (`PG_NEWIN`, `PG_NEWLL`, now TroffEnv's `PgNewIn`, `PgNewLl`),
`.brp` setting the paragraph, and `.k`'s fake value for -mm. Since
`parcomp` is one piece, what chunk 4 listed of it came here too:
`.pshape`'s shapes (`parpr`), `.looseness` and its 250 nodes,
`.elppen` with `.elpchar`, `.overrunpenalty` and `.linepenalty`.
Left for chunk 4: `penalty_rf` (`.wscalc` 1 to 12) and the letter
adjustment's arrays.

The cases `test/cases/troff/para*` (21) set paragraphs filled and
adjusted under `.ad p` and `.padj`, with `.in`, `.ll`, `.ti`,
`.pshape`, hyphens (made and in the text, `.exhyp`, `.hypp`),
ligatures, `\j`, `\J`, `.brp`, `\p`, `.k`, the other adjustments,
fonts and sizes, `.ev`, `.mc`, `.nm`, `.lhang`, `.rhang`, `.letadj`,
a diversion, the costs, and the end of input with the paragraph not
broken. They match the reference's ditroff byte for byte, but
`para-kzero` (below), and differ from `.ad b`'s. Traps in a paragraph
were chunk 3's. valgrind is clean on troff's cases. Found on the
way:

- `.k` under `.ad p` or `.padj` is `pgne % (ll - in)`, which divides
  by 0 when `.ll` is `.in`: the reference dies of a floating-point
  exception (status 136). Fixed under decision 11: poroff gives
  `pgne`. `test/cases/troff/para-kzero` (marked `.differs`),
  `docs/user/differences.md`.
- `parword` takes the ligature to split at a hyphen point from
  `lgrevtab[f][c]` without checking that font `f` has a `lgrevtab`;
  TroffLig's `Rev` gives NIL for it (decision 11). Not reached by a
  test.
- `parcomp`'s costs are `long double`s, poroff's are LONGREALs, so two
  ways of breaking whose costs differ only past a double's precision
  may be chosen the other way. None was seen.
- In `penalty`, a line not adjusted whose `nel / 10` is 0 divides by
  0, as a float: infinity (then `MAXPENALTY`) or, for a line that
  fits exactly, NaN, which no comparison chooses. poc's reals are
  IEEE's and silent too, so poroff does the same division.
- `parword` kerns a word's first character against `wordp[0]`, the
  space before it, as the reference does; kept.

`make test` passes on Fedora and on the six BSD hosts (2026-12-11).

#### Chunk 3 (2026-12-11, Fedora, poc 0.19.0)

A trap sprung by a line of a paragraph set at once is read when the
line is output, before the next, as pbreak's nested `mainloop` reads
it. `parfmt` pushes a frame for the paragraph that reads nothing
(TroffInput's `PushParagraph`, the C's `pushi(-2, 0,
FLAG_PARAGRAPH)`); `pbreak`, if `trap` is set, runs TroffMain's
`RunIn` on it; and `Popi`, coming down to a frame with
`FlagParagraph`, sets `abandoned` with that frame as `landing` (the
C's `longjmp(*frame->jmp)`, losing the `ch` the popped frame saved).
The reads unwind as they do for `done`, and `RunIn`, seeing its own
frame, returns to `pbreak`; `parfmt` then pops down to the frame it
began on. Abandoned for another frame, or to exit, the main loop
returns abandoned still, and `parpr` and `parfmt` return at once, as
the C's longjmp passes them. `done` inside the trap's macro lands in
the nested loop, as the C's `sjbuf` (saved and set again by the nested
`mainloop`) does, and that loop reads the rest of the input. `Popi`
does nothing while abandoned (the C would have jumped already), and
`.break`, `.continue` and `.return` stop popping then.
`done`'s paragraph (`donep`) on its last line sets `donef` to -1, so
that the last page's traps run as `.em`'s do.

The cases `test/cases/troff/para-trap*` (10) set paragraphs across
header and footer traps (`.tl`, `.ev`, `'bp`), with the input ending
inside one, `.em`, text set by the trap's macro in the same
environment and a paragraph of its own in another, `.dt` in a
diversion, an undefined trap macro, `.ex` and `.return` in a trap,
and `.pshape` across a page. They match the reference's ditroff and
messages byte for byte; nine of them differed before (the `.dt` case
was changed to read `.d`, which shows when the trap runs). valgrind
is clean on troff's cases. `make test` passes on Fedora, the six BSD
hosts and Debian arm64 (2026-12-12).

#### Chunk 4 (2026-12-12, Fedora, poc 0.19.0, valgrind 3.27.1)

TroffPara has `penalty_rf` (`PenaltyRf`) with all its modes:
`.wscalc` 1, the cube of the spread plus the penalties; 2 to 9 and
20 to 99, the spread to the power the mode gives (`curvepwr`); 10,
TeX82's badness; 11, Knuth and Plass's paper's; 12, TeX's adapted;
the others, the square. With them `.wsmin`, `.exhyp`, `.rhanglevel`
(the hanging punctuation counted in the line's room), a short last
line costing only its hyphen under `.lastlinestretch`, and the letter
adjustment: each word's room to close its letters up and space them
out (`addletadj`, `subletadj`, `subletspc`, `addletshpraw`, a
ligature's and a hyphen's share), `.letcalc` 1 to 4, `.letstren`,
`.letpen` and `.letthresh`. Under `.wscalc` 1 or more, `parcomp` adds
the adjacent lines' penalties (`.adjpenalty`, by the classes of the
lines' spreads, and `.adjletpen`, by the difference of their letter
spacing).

- #1b (the user's choice, 2026-12-12): `addletadj`, `subletadj` and
  `subletspc` count `lspmax` in the room for spacing letters out,
  not the C's `lspmin`; listed in `docs/user/differences.md`. With
  the C's `lspmin` put back for the check, the six letter cases below
  matched the reference byte for byte.
- Decision 11: the class of a line's spread (`adjclass`) converts a
  double to `int` that can be out of range or NaN (INT_MIN on x86, so
  class -10, but 10 on arm64); poroff limits it to ±10 first, and a
  NaN is class 0. `parcomp`'s arrays of the spreads before
  (`rjays`, `lrjays`) are `malloc`ed and read before they are set;
  poroff sets them to 0. Neither shows in a case
  (`para-adjpenalty-one` reaches the conversion).
- i386 (found on the hosts): `para-letpen-calc2` to `4`
  differed, `Track 100` for 99. `Shares` truncates
  `ladunits * (lsp / u)`, 8757 * (2800 / 8757) on one line, which is
  2799.99... in doubles (x86-64, arm64, the reference) and 2800
  in the x87's registers, where poc keeps reals at `-opt 1` and up.
  `RoffReals.Double` now stores a value as a double and reads it back,
  through `SYSTEM.PUT` and `GET`, which poc makes volatile, as
  polout's `LoutLibc.Double` does in C; TroffLine rounds each step of
  the letter adjustment's truncated results through it (`Shares`, and
  `lspcur` and `lshcur` in `letshrink_gr`, `letgrow_gr`,
  `letshrink_rf` and `letgrow_rf`). Going through the bits with
  `SYSTEM.VAL` did not do it, as LLVM drops the round trip. `-opt 0`
  passed on OpenBSD i386 too, but polout found it not enough on NetBSD,
  and SSE2 is not an option, as a Pentium II is among poroff's
  targets (the user, 2026-12-12).
- Correction of a finding first reported to the user in this chunk,
  that `minspc` is never set, so word spaces never shrink: it was wrong.
  `width()` in `troff.d/t6.c` sets it under `.minss`, and TroffWidth
  ports it; `para-minss` shows the word spaces shrinking
  in `parcomp`, the same as the reference.

The cases `test/cases/troff/para-wscalc*` (modes 1 to 12 and curves,
`.hypp`, `.wsmin`, `.exhyp`, `.padj` with `.ad l`),
`para-adjpenalty*`, `para-rhanglevel` and `para-minss` match the
reference's ditroff byte for byte, each checked to reach its path by
running it without its request; `para-letpen-calc1` to `4`,
`para-adjletpen` and `para-letshrink` are `.differs` (#1b).

On 2026-12-12 poc 0.20.0 was installed on Fedora, the six BSD hosts
and Debian arm64 (e7fd1f17 on Fedora and the six), and pounicode, ArgParser,
Ropes, pounix, pofonts and poDateTime were built again with it (on
the hosts and Debian arm64 from a `git archive` of each one's HEAD, after
its own tests passed there).
With it, the tests pass on Fedora, valgrind is clean on troff's 126
cases, and the tests pass on the six BSD hosts and Debian arm64. Phase 8.3
is done.

### Phase 8.4: The other requests

- The long-named requests in `n3.c`'s table that the core left out,
  `.char` and friends (with `\Z`, which is built on `.char`'s
  `prepchar` and `charout`, and the `CHAR` output; moved from 7.7,
  chunk 4, by the user, 2026-12-10), colour, `.pi`, `.sy`, `.open`, `.write`,
  `.close` (through pounix), `.lc_ctype` as decision 3 says.
- `man.7` (`-man`), whose `tmac.gchar` characters wait for `.char`
  (Phase 7.8, #1a), joins the corpus, and so do `picpack.1`,
  `addbib.1` and `mdoc.7` (`-mandoc`), whose `\(la`, `\(ra` and
  `\(oq` `g.in` makes with `.char` (Phase 7.8, chunk 2).

#### Survey (2026-12-12, Fedora, poc 0.20.0)

- Every request in `ni.c`'s `initcontab` and `n3.c`'s `longrequests`
  is entered, and all but eight have their actions. Still doing
  nothing (TroffMain's `Unported`): `.char`, `.fchar`, `.rchar`,
  `.cf`, `.pi`, `.psbb`, `.lc_ctype` and `.db`. `.sy`, `.open`,
  `.opena`, `.write`, `.writec`, `.writem` and `.close` were done in
  7.4 (TroffStreams). Colour has no request here: `\m` and `\M`
  under `.cp` are "unimplemented" warnings, and TroffEscapes has them.
- `.char`'s hooks are in place: TroffInput's `charDefined` and
  `setchar` (getch's chartest), TroffMacros's `charOut` (the loops
  that follow a CHAR to the character it stands for), TroffEscapes'
  `setZ`. Not yet: `chartab`, `fchartab` and `charout`; `casechar`,
  `casefchar`, `caserchar`, `prepchar`, `restchar`, `setchar`,
  `setZ`, `sfmask` (n1.c); a CHAR's width (t6.c's `width`), its output
  (t10.c's `ptchar1` and the CHAR case of `ptout`, n2.c's `pchar1`
  under a diversion), `_ps2cc`'s names (t6.c, for `.char \(xx` and
  `\[name]`, and TroffGlyphs' branches that look in `chartab`), and
  the CHAR loops of n3.c, n5.c, n7.c and n8.c.
- Chunks: (1) `.char`, `.fchar`, `.rchar`, `\Z` and the CHAR
  extended function everywhere it goes; (2) `.cf`, `.pi`, `.psbb`,
  `.lc_ctype` and `.db`; (3) the corpus's `man.7`, `picpack.1`,
  `addbib.1` and `mdoc.7`.

#### Chunk 1: `.char`, `.fchar`, `.rchar` and `\Z` (2026-12-12, Fedora, poc 0.20.0)

- `src/TroffCharTab.Mod`: `chartab`, `fchartab` and `charout`, and
  the CHAR extended function followed to the character it stands for
  (`Ch1`, `Ch`). `src/TroffCharReqs.Mod`: `casechar`, `casefchar`,
  `caserchar`, `prepchar`, `restchar`, `setchar` and `setZ` (n1.c),
  through TroffInput's and TroffEscapes' hooks. The C's `newd` on the
  stack is a diversion on the heap; `fmtchar` is TroffCopy's alone
  (TroffWidth's copy went).
- A CHAR's width and `.bd`/`.cs` (t6.c's `width`), `getkw`'s kerning
  through it, `sfmask`, `getlsp`, `lspcomp` and `tbreak`'s letter
  space (n7.c), its output (t10.c's `ptchar`, `ptchar1` and `ptout`'s
  CHAR; n2.c's `pchar1` under `-a`). `_ps2cc(name, 0)`'s look-up is
  RoffAfm's `FindCode` (TroffFonts' `PsCode`), for TroffGlyphs'
  `setch` and `un2tr` branches that look in `chartab`; `postchar`
  skips an `.fchar` on a fallback or special font.
- The reference ignores `.char` without `.do xflag 3`, and so does
  poroff (`char-noxflag`).
- Upstream bug, fixed (decision 11): `.char \[name` with no `]` reads
  on past the line's end, where `getch` gives newlines forever, and
  hangs (its `int` count overflows, which C leaves undefined). poroff
  stops at the line's end as `\[name` in text does
  (`docs/user/differences.md`, `char-eol`).
- Tests: `test/cases/troff/char-basic`, `char-ascii` (`-a`),
  `char-misc` (the errors, recursion, sizes and fonts in the text,
  kerning, `.padj`, tabs, `.tl`, `.fchar` with the glyph on a font,
  motions, `.letadj`), `char-unicode` (UTF-8 input reaching a `.char`
  through `un2tr`, `\C` and `\[name]` through `setch`; `\[u2302]`
  gives nothing there, `.g` being off),
  `char-errors`, `char-noxflag`, `char-eol`. All but `char-eol` match
  the reference's ditroff byte for byte. valgrind is clean on the
  troff tests, and they pass on the five x86 BSD hosts.

#### Chunk 2: `.cf`, `.pi`, `.psbb`, `.lc_ctype` and `.db` (2026-12-12, Fedora, poc 0.20.0)

- `src/TroffFileReqs.Mod`: `casecf` (n1.c), and `.psbb` (n9.c's
  `casepsbb`, `getpsbb`, `psgetline`, `psskip`, `getcom`), with its
  four registers `llx`, `lly`, `urx`, `ury`; `psskip` reads past the
  bytes it skips where the C seeks. `.db` does nothing: the reference
  is built without `DEBUG`, and its `casedb` is empty then. `.cf`'s
  copying (TroffOut's `CopyFile`) writes the position, size and font
  first, as the C's does (under `-a` no `V`), then the file's bytes.
- TroffOut: `.pi` (n2.c's `casepi`), through a pounix Process whose
  standard input RoffOut now writes to (`SetOutput`), and `.lc_ctype`
  (n9.c's `caselc_ctype`) with `\n[.lc_ctype]` (n4.c), starting from
  the environment's locale. dpost's `Strtod` moved to RoffReals, for
  `.psbb`'s numbers.
- `.psbb`'s "missing arguments" message ends in a newline, and
  `errprint` adds the place after it, so the place is a line of its
  own (`; line 2, file X`). The message is reached only by a line
  that ends the file with no newline: with one, `strtod` reads the
  newline as no number and leaves 0. poroff does the same
  (`psbb-missing`). `.psbb` also raises `lgf` and never lowers it;
  harmless, the main loop sets it again for each line.
- Odd in the C, kept: `.pi` runs its program with `execl`, not
  `execlp`, so a bare name isn't looked for on `PATH` but run from the
  current directory (`.pi cat` is "Cannot exec cat"). poroff gives
  pounix `./name` for a name with no `/`, which pounix would
  otherwise look for on `PATH`. `.pi` once anything is written, or
  with an empty name, is "Pipe not created."; `.pi` with no argument
  is silent.
- The user's choices (2026-12-12):
  - #1b: the C forks `.pi`'s program and never waits for it, so its
    output may come after troff has ended; poroff waits for it at
    exit, as groff does (RoffDiag's `closeOutput`). If the program
    can't be run the C's child says so and troff writes into a pipe
    no one reads; poroff says so itself and throws the output away.
    Cases `pi`, `pi-late`, `pi-quoted`, `pi-noexec` (`.differs`: the
    reference's output races its child).
  - #2b: poroff reads UTF-8 under every locale (decision 3), so
    `.lc_ctype`'s name is a label, written in `x X LC_CTYPE` and given
    by `\n[.lc_ctype]`, with a warning if it isn't a UTF-8 locale.
    The reference, after `.lc_ctype C`, reads its input as bytes, and
    leaves the register as it was for a locale not installed, which
    poroff can't tell. Cases `lc_ctype` (the same as the reference's),
    `lc_ctype-label` (`.differs`).
  - #3b: `pm.in`'s `.pi @LIBDIR@/pm` names Plan 9's `pm` program,
    which the reference installs in `ucblib` and poroff has not yet
    (mpm, Phase 16.2); with `.pi` working, `-mpm` lost its output. The
    line is commented out ("poroff (2026-12-12)") until mpm is ported.
- `tools/vgcases`: `.pi`'s child, forked by troff, has a valgrind log
  of its own. One that ends at its exec isn't counted; one whose exec
  failed fails only on a memory error, not on the parent's blocks and
  descriptors it exits with.
- Tests: `test/cases/troff/cf`, `cf-ascii`, `cf-errors`, `psbb`
  (`(atend)` and the trailer, `BeginDocument`, `BeginData`,
  `BeginBinary`, `HiResBoundingBox`, CR line ends, a file that isn't
  PostScript, no bounding box, no name), `psbb-missing`, `lc_ctype`,
  `lc_ctype-label`, `pi`, `pi-late`, `pi-quoted`, `pi-noexec`, their
  files in `test/files`. All but the `.differs` ones match the
  reference byte for byte. valgrind is clean on the troff and dpost
  tests, `make compare` is 135 of 140 (the five the manuals', Phase
  8.5), and the tests pass on the five x86 BSD hosts and Debian arm64 (for
  the move of `Strtod`).

#### Chunk 3: the corpus's `man.7`, `picpack.1`, `addbib.1` and `mdoc.7` (2026-12-12, Fedora, poc 0.20.0)

- The four pages join `test/corpus.txt`'s man pages, through
  `tbl | eqn | troff -mandoc` as the others are: `man.7` with
  `tmac.gchar`'s characters, and `picpack.1`, `addbib.1` and `mdoc.7`
  with the `\(la`, `\(ra` and `\(oq` that `g.in` makes with `.char`.
  All four are the same as the reference's, ditroff and standard
  error, byte for byte (`mdoc.7`'s 75 bytes of messages are the
  reference's too). No code changed: chunk 1's `.char` was what they
  waited for.
- `make compare`: 139 of 144 runs the same, the five that differ the
  manuals' (Phase 8.5). valgrind is clean on poroff's troff over the
  four pages' `tbl | eqn` output.

Phase 8.4 is done (2026-12-12): the tests pass on the six BSD hosts
(FreeBSD arm64 for the phase's end).

### Phase 8.5: The macro packages and manuals

- me, mm, mdoc, and upstream's `doc/` documents (quickstart, fonts,
  just, troff), the largest real documents in the corpus. quickstart
  moved here from Phase 7.8 (its #1a): it uses `.char`, `.hylang`,
  the kerning requests, `.rhang`, `.track` and `.lc_ctype`.

#### Survey (2026-12-12, Fedora, poc 0.20.0)

- `make compare` after Phase 8.4: 139 of 144. Of the five that
  differ, four are agreed: run 5 (`doc/troff`'s Link/ULink, Phase
  7.7) and runs 6, 10 and 12 (dpost's encoding vectors, Phase 5.3's
  G2; every line that differs is a `/glyph` line of a vector). The
  fifth, run 11 (`doc/fonts` through troff), differed by one unit in
  some kerns and in widths built from them: chunk 1.
- quickstart (runs 23 and 24) is the same as the reference's.
- The corpus has no me or mm document, and upstream has none to give.
  groff's own documents on Fedora (`/usr/share/doc/groff`) were tried
  through `tbl | pic | eqn | troff -mX`, reference against poroff,
  after chunk 1. Ditroff and standard error are the same, byte for
  byte, for `meintro.me`, `meintro_fr.me`, `meref.me`,
  `examples/grnexmpl.me` (`-me`), `examples/mm/letter.mm` (`-mm`) and
  `pic.ms` (`-ms`). But the reference sets only three of them well,
  looked at through its dpost, `ps2pdf` and `pdftotext` and as page
  images: `meintro.me`, `meintro_fr.me` and `letter.mm` (chunk 2).
  `meref.me` prints its macros' code (`\h'|\n(DIu'\c`), groff's
  ways; `pic.ms` is cut short at its page 9, where upstream's pic
  stops on groff's `xslanted` (and later `color`), and its `\/`,
  groff's italic correction, prints as `/`; `grnexmpl.me` needs
  `grn`, which upstream hasn't, so its picture's commands are set as
  text. None of them makes a message from troff.
- `ms.ms` sends both troffs into a loop with no end, at 100% CPU and
  no more output, from its input's line 13590 (after `tbl | pic |
  eqn`) on: the `.FS` of a footnote near a page's foot, with
  upstream's `s` macros (the trace shows the traps `O1 PT NP BT FO`
  sprung again and again earlier in the document). Cut one line
  shorter, both finish. poroff reproduces the reference here: it is
  the macros' loop, not a memory bug. Up to where each was stopped,
  the messages are the same, and the reference's ditroff is a prefix
  of poroff's (the C's stdio buffer, 384 bytes, lost when it was
  killed).

#### Chunk 1: kerns and penalties reckoned in doubles (2026-12-12, Fedora, poc 0.20.0)

- poc gives a real literal written without an exponent, `72.0` or
  `0.01`, the type REAL, single precision, even in a LONGREAL
  expression, and an INTEGER times a REAL is reckoned in single
  precision too (checked with a test program: `x := 1.6` for a
  LONGREAL x is not `1.6D0`). The C's literals are doubles. So
  `U2pts`, `u * 72.0 / inch`, gave 8.9 points as 8.8999996, and a
  kern of -10 at 8.9 points truncated to -88, not the C's -89
  (`getkw`, t6.c: `k = (k * u2pts(s) + Unitwidth/2) / Unitwidth`).
  The zoom (`.fzoom`, a float in the C, `zoomtab`) multiplied an
  INTEGER as REAL, where the C's `k *= z` is a double's product.
- Fixed: `TroffWidth.U2pts` uses `72.0D0`, and `Fvert2pts` and
  `GetKw` multiply by `LONG(zoom)`. The same holds for the other
  literals the C writes as doubles: the environment's defaults
  (`letpenlwr`, `letpenupr`, `wsupr`, `wswarnlwr`, doubles in ni.c),
  TroffLine's and TroffPara's 0.01, 0.10 and 0.001, and TroffLetter's
  comparison of a float with 0.1. A script that lists every real
  literal without `D` in `src` finds only exact ones left (0.5, 0.25,
  1.0, 1.5, 100.0, powers of two) and dpost's `Slop`, 0.2, a float in
  the C as well.
- Not a difference: poroff now reckons as the C does.
  `test/cases/troff/kern-precision` (kerns at 8.9, 7.3 and 11.7
  points, under `.fzoom` .9 and .7), made with the reference, failed
  before the fix and passes after.
- `make compare`: 140 of 144, run 11 now the same; the four that
  differ are the agreed ones above. `make test` passes (troff 145 of
  145), and valgrind is clean on troff's cases (146 runs). The tests
  pass on the five x86 BSD hosts and Debian arm64.

#### Chunk 2: groff's me and mm documents in the corpus (2026-12-12, Fedora, poc 0.20.0)

- `test/corpus.txt` runs `tbl | troff -me` over groff's `meintro.me`
  and `meintro_fr.me`, and `tbl | troff -mm` over its
  `examples/mm/letter.mm`, the three the survey found the reference
  sets well. They are read where groff-doc installs them on Fedora
  (1.23.0, Fedora 44), as the manuals' fonts are, not copied into
  poroff: `letter.mm` has no notice of its own and so is under
  groff's GPL, which poroff's LICENSE doesn't list.
- All three are the same as the reference's, ditroff and standard
  error, byte for byte, with no code changed. `make compare`: 143 of
  147, the four that differ the agreed ones (chunk 1). valgrind is
  clean on poroff's troff over the three.

#### Chunk 3: the other macro packages, as case tests (2026-12-12, Fedora, poc 0.20.0)

- Upstream has no document for most of its packages, so each has a
  case, `test/cases/troff/tmac-<package>`, a short document of its
  own that calls the package's macros, made with the reference:
  - `tmac-me`: the title page (`.th`, `.tp`), chapters (`.++`,
    `.+c`), sections, the paragraphs and lists, quotations, blocks,
    floating keeps, footnotes, the index, `.ul`, `.bx`, two columns
    and `.ba`.
  - `tmac-me-modules`: the modules `e.in` reads as their macros are
    first called (`local.me`, `chars.me`, `acm.me`, `float.me`,
    `eqn.me`, `tbl.me`, `footnote.me`, `deltext.me`, `index.me`,
    `refer.me`); its one message, that `.ac` will not work in troff,
    is the macros'.
  - `tmac-mm`: `mmt` under troff, with a memorandum's title,
    author and abstract, headings, the lists (`.AL`, `.BL`, `.DL`,
    `.VL`, nested), displays, footnotes, `.SG`, `.NS` and `.TC`.
  - `tmac-ms-modules`: `ms.ths`, `ms.cov`, `ms.acc` (`.AM`'s
    accents), `ms.toc` (`.XS`, `.XA`, `.PX`), `ms.tbl`, `ms.eqn`
    and `ms.ref`.
  - `tmac-v` (viewgraphs), `tmac-pictures` (`.PI`, `.BP`, `.EP`),
    `tmac-color` (`.CL`'s names, "on", rgb, hsb and cmyk),
    `tmac-padj`, `tmac-safe`, `tmac-vgrind` (over the reference's
    `vfontedpr` for a small C file), `tmac-ptx` (over the
    reference's `ptx -t`), `tmac-naa` and `tmac-taa` (the sixth
    edition's manual macros) and `tmac-srefs`.
- All 14 are the same as the reference's, ditroff and standard
  error, byte for byte, with no code changed. `mmn` (mm under nroff)
  waits for Phase 9, and `pm` for mpm (Phase 8.4, chunk 2, #3b).
- `make test` passes (troff 159 of 159), and valgrind is clean on
  troff's cases (160 runs).

Phase 8.5 is done (2026-12-12): the tests pass on the six BSD hosts
(FreeBSD arm64 for the phase's end).

## Phase 9: nroff

### Phase 9.1: The terminal device

- The terminal tables (`nroff.d/terms.d`), character-cell output,
  overstriking, `n6.c` and `n10.c`, and each `#ifdef NROFF` of the C as
  a property or procedure of the device.

#### Survey (2026-12-12, Fedora, poc 0.20.0)

- **What nroff is in the C.** The n-files compile a second time with
  `-DNROFF`, with `nroff.d`'s `n6.c` (707 lines: widths, fonts,
  sizes, motions, the requests that are no-ops on a terminal) and
  `n10.c` (889: the terminal table, the output) in place of
  `troff.d`'s `t6.c` and `t10.c`, and `draw.c` (186: box corners
  for `-Tlp` and `-Tlocale`). `pt.h` makes 45 of troff's requests
  `casedummy` (the kerning, tracking, letter-spacing, penalty and
  paper requests), and `kernadjust`, `u2pts`, the ascender, the
  descender and the zoom constants. `EUC` is defined in upstream's
  build, `ZWDELIMS` is not, so the `ZWDELIMS` code is dead.
- **poroff has almost none of it.** `TroffNum.nroff` (an en is an em)
  is the only switch. The design (above, "One formatter, two devices")
  said an abstract `Device` with type-bound procedures, and `troff`
  and `nroff` the same program; but troff's device code was ported
  into the layers as direct calls (46 calls of `TroffWidth.Width` in
  the shared modules, and the requests registered by each module's
  `Init`), so the device must be brought in now: chunk 1.
- **The terminal tables** (`terms.d`, CDDL): a name line, 25 fixed
  fields (nine integers in 1/240 inch, sixteen strings with C escapes,
  octal and `\x`), `charset`, then lines of a name, a width in ems
  and the bytes to send (`%` before a byte that takes no column;
  bytes with bit 7 set drive plot mode); `#` comments. The installed
  `tab.*` are `a.*` and `b.*` put together by `terms.d/Makefile.mk`,
  and `tab.utf8` is used for `-Tlocale` under a UTF-8 locale, `tab.lp`
  under any other. Default device: `37`.
- **The `#ifdef NROFF`s of the shared files** (n1 to n9, ni, nii,
  tdef.h, ext.h; 117 blocks, 10 of them `ZWDELIMS`), by what they do:
  - the device's constants (tdef.h): `INCH` 240, `HOR` the table's
    `Adj`, `VERT` its `Vert`, `EM` its `Em`, spaces of `INCH/10`, no
    page offset, ligatures off, tabs every 8 ems, `pl` 11 inches;
  - troff-only code left out (most blocks: ligatures in hyphenation
    and `movword`, letter spacing and hanging, `penalty_rf`,
    `.char`'s `fchartab`, `.cf`, `.psbb`, `.lc_ctype`, `outascii`,
    the `-a` and `-f` options): a test of the device, or the device's
    no-op;
  - nroff's own: `-q` (the terminal's echo, `.rd`), `-h` (tabs in the
    output), `-e`, `-z`; `.if n`; `\/`, `\,`, `\|` and `\^` as no
    motion; `.tl` and `tbreak` moving to `po` themselves; `tbreak`'s
    `resol` from `Adj`; `\n(.s`-like registers times `INCH/72`;
    `.uf`'s default; `gettch`, underlining only letters and digits
    (and the `__`-named characters); the vertical motions of `\b` and
    `\L` in half-lines; `\D'l'` drawn as `\l` or `\L`; `lvmot` and
    `draw.c`'s corners, with `npic` at `.PS` and `.do`; `.utf8conv`;
    `parcomp`'s simpler nroff version and `parpr`'s `pbreak`; `twinit`
    at the first output and `twrest` at the end.
- **What is there to use.** `RoffCtype.Width` is glibc's `wcwidth`
  (Phase 3.2), for `-Tlocale`'s wide characters, and pounix's
  `UnixTerminals` has `tcgetattr` and `tcsetattr` for `-q`.
- **The corpus** has nroff runs over upstream's four manuals
  (`tbl -Tlocale doc.tr | nroff -Tlocale`, with and without `col
  -x`); man pages and `-ms` are Phase 9.2.

#### Decisions (2026-12-12)

- **#1a: the device as the design says.** An abstract `Device`
  record with type-bound procedures, in a new low module that the
  shared code imports; a typesetter device over what troff has now,
  and a terminal device later. The shared code calls through the
  device, or tests its properties, where the C has `#ifdef NROFF`.
- **#2b: two main modules.** `src/troff.Mod` and `src/nroff.Mod`,
  each a few lines, over one shared command module (n1.c's `main`),
  so the `GNUmakefile`'s one tool per main module holds, and
  `test/cases/nroff` runs a tool of its own name. Both programs hold
  the same formatter.

#### Chunks (proposed)

1. The device: the abstract `Device`, the typesetter device over the
   modules troff has, and every call that differs between the two
   made through it. troff's tests and corpus unchanged, byte for byte.
2. The terminal tables: a reader of `tab.*` (n10's `ptinit`, `getstr`,
   `getint`, `specnames`), the tables installed in `data`, checked
   against the C's parse through a dump tool, as the fonts were.
3. n6: widths, fonts (R, I, B, BI, S, `.fp`, `.bd`), sizes, motions,
   `\s`, `\H`, `\S`, `\w`, `.vs`, the dummy requests, characters by
   name and code.
4. n10: the output (`ptout`, `move`, `plot`), overstriking for bold,
   underlining, `-h`, `twinit` and `twrest`, `.utf8conv`.
5. The rest of the `#ifdef`s, `draw.c`, and the `nroff` command
   (`-T`, `-q`, `-h`, `-e`, `-z`), with case tests in
   `test/cases/nroff` and the corpus's nroff runs.

#### Chunk 1: the device (2026-12-12, Fedora, poc 0.20.0)

- `src/TroffDev.Mod` (BSD): the abstract `Device`, its `terminal`
  flag and the global `dev`; its methods are the procedures that
  n6.c and t6.c, or n10.c and t10.c, both define and the shared code
  calls: `Width`, `KernAdjust`, `Mchbits`, `FindFt`, `Tr2un`,
  `Ptout`, `Ptlead`, `NewPage`, `Pttrailer`, `Dostop`. A method a
  device doesn't define halts (106).
- `src/TroffTypeset.Mod` (BSD): the typesetter, whose methods call
  TroffWidth, TroffFonts and TroffOut (whose `Ptout` is now
  exported).
- The shared modules (TroffLine, TroffPara, TroffTabs, TroffPage,
  TroffFill, TroffHyph, TroffDraw, TroffCharReqs, and TroffOut's
  `pchar1`) call those through `TroffDev.dev`, 93 calls. The
  typesetter's own modules (TroffWidth, TroffFonts, TroffLig,
  TroffGlyphs, TroffFontReqs, TroffKern, TroffLetter, TroffDevice)
  still call each other directly. The requests and escapes of each
  device are registered by its modules' `Init`s, as before.
- The command is `src/TroffCmd.Mod` (`git mv` of `troff.Mod`), whose
  `Main` sets up the typesetter (`TroffTypeset.Init`) before
  TroffWidth; `src/troff.Mod` only calls it (#2b). The unit tests
  that set up TroffWidth set up the typesetter first.
- TroffOut still holds both n2.c's code (`pchar`, `pchar1`,
  `flusho`, the diversions) and t10.c's (the ditroff); it is split
  when n10 needs n2's part alone (chunk 4).
- Checked: `make test` passes (troff 159 of 159 cases), `make
  compare` gives 143 of 147 the same, the other four agreed, as
  before, and `make valgrind` is clean (troff 160 of 160 runs). The
  five x86 BSD hosts pass too, though the rule asks only for Fedora.

#### Chunk 2: the terminal tables (2026-12-12, Fedora, poc 0.20.0)

- `data/doctools/nterm`: the reference's 18 installed `tab.*`
  (CDDL, in LICENSE). `tools/installdata` makes the three links
  `terms.d/Makefile.mk` makes: `tab.300S`, `tab.300S-12` and
  `tab.4000A`.
- `src/TroffTerm.Mod` (CDDL, n10.c's header): `ptinit`'s parse,
  `getstr`, `getint`, `skipstr`, and `findch` and `addch` over a
  hash table in place of `bst`. `Read(prefix, name, utf8Locale, t)`
  gives 0 and the table, or the C's message and the status nroff
  exits with: 255 for "cannot open", 1 for "Unexpected end of",
  "device table apparently curdled" and "too many names in charset".
  `Add` and `Find` are exported, since nroff's `.char` (n1.c's
  `casechar`) adds a name the table doesn't have (`findch`, then
  `addch`). The table keeps each
  entry's name, which the C does not, for the dump.
- **The oracle**, `tools/termdump.c` (CDDL), is ptinit's read code
  copied, not linked (it is `static` in n10.c and calls `exit`),
  with a dump of every field, entry and some look-ups.
  `tools/mktermdump` builds it with AddressSanitizer and runs it over
  the 18 tables (and the three links, and `locale` both ways) and
  `test/nterm`'s 13 cases, writing
  `test/TroffTermDumpTest.expected` and `.errors`, failing on any
  ASan report. `test/TroffTermDumpTest` gives the same, byte for byte.
- **Quirks of the C kept**, since they're inside the buffer:
  - a name ends only at a blank or tab, so it can hold a newline;
  - `nl`, which says a `#` starts a comment line rather than a
    trailing comment, is set only by the newlines between entries,
    not the one `p++` steps over after an entry's code: after an
    entry, `#x` on the next line is a comment, after a blank line a
    name;
  - `#` and a tab is a name, and `# ` a comment only as a name of one
    byte;
  - the "too many names" test comes before the comment test, so a
    comment after 768 entries is too many (`tab.overcmt`);
  - a NUL inside a code is copied and the parse goes on past it, the
    code ending at the NUL (`tab.nulcode`); a NUL at an entry's start
    ends the set; one before `charset` is "Unexpected end";
  - a width is the byte less `'0'` in a `char`, signed on x86; poroff
    takes it as signed everywhere (`tab.wide`), as on Fedora. On arm64
    the C's `char` is unsigned, and a byte above 0x7F gives a large
    width there; no table has one.
  - a duplicate name prints "bst_add: Key does already exist", keeps
    the first entry's number, and still counts (`tab.ok`).
- **Decision 11's fixes** (`test/TroffTermTest`, worked out by hand):
  the C reads past the buffer when the file ends inside the last
  entry (after its code, after a backslash, or after its name, where
  the width is the NUL's), and when the header ends before its 25
  fields: `x\ncharset\n` gave an empty table, status 0, on Fedora from
  what lay past the buffer; poroff calls it curdled, status 1. A
  directory reads as empty, "Unexpected end of", as the reference
  does on Linux, and as poroff does on the BSD hosts.
- Checked: `make test` passes, and `make compare` gives 143 of 147,
  the other four agreed, as before. No tool reads the tables yet, so
  `make valgrind` doesn't reach TroffTerm; its two tests, run under
  memcheck by hand, are clean. The five x86 BSD hosts pass, since a
  directory read differs by system.

#### Chunk 3: n6 (2026-12-12, Fedora, poc 0.20.0, done)

- **Where the shared font state lives: #1b** (the user's choice,
  2026-12-12). The state both devices set and the shared code reads
  moves into a new module both devices fill, rather than the terminal
  filling TroffFonts' fields (#1a), so the shared code needs neither
  device's modules for it.
- **Step 1: `src/TroffFontTab.Mod`** (CDDL, from ni.c, ext.h and
  n9.c's `morechars`, so CDDL rather than the BSD first proposed):
  each position's label (`fontlab`) and `.bd` (`bdtab`), out of
  TroffFonts' `Pos`; `nfonts`, `smnt`, `sbold`, `NCHARS`, `trtab`,
  `trnttab`, `trintab`, `nchtab`, `widthp` (out of TroffWidth) and
  specnames' characters (`c_hyphen` and the rest). `morechars` grows
  the shared tables and calls the device's `grow` for its own
  (troff's `fitab` and `ftrtab`, TroffFonts' `GrowChars`). init1's
  `.tr` of the unpaddable and stretchable spaces is in its `Init`.
  The shared modules and troff's own now read these there.
- Checked: troff unchanged, `make test` passes (troff 159 of 159
  cases), `make compare` gives 143 of 147, the other four agreed, as
  before, and `make valgrind` is clean (160 of 160 troff runs).
- **Step 2: `src/TroffTerminal.Mod`** (CDDL, n6.c's and n10.c's
  headers): the terminal device (`Terminal`, a `TroffDev.Device`;
  its output methods wait for chunk 4 and halt, 106) and n6.c under
  NROFF: `width` (a cell for each of the table's characters; past
  its names, under `multi_locale`, the code's `wcwidth`), `mchbits`,
  `setuc0`, `setch` (`\(`, `\[`, `\C`, with gemu's `uXXXX` and
  `charNNN`), `setabs`, `specnames`, `tr2un`, `findft`, `setfont`,
  `.ft`, `.fp`, `.fps`, `.bd`, `.vs`, `\s` (read, nothing set),
  `\H` and `\S` (read), `\w` (`setwd`), `\X`'s link escapes, and the
  requests n6.c takes and ignores (`.ps`, `.ss`, `.lg`, `.cs`, `.kern`
  and the rest). `Init(prefix, name, utf8Locale, multiLocale, eqflg)`
  reads the table and does ptinit's tail: R, I, B, BI and S at
  positions 1 to 5, `.bd 3 3` and `.bd 4 3`, the spaces, tabs,
  line length and spacing, and the hooks. The device-dependent parts
  of TroffEscapes (`\u`, `\d`, `\r` by the half-line; `\/`, `\,`,
  `\|`, `\^` as nothing) look at `TroffNum.nroff`. TroffFontTab gained
  `cIsalnum` (`__`, for `.ul` in chunk 4). The page length and
  offset are left to chunk 5, which sets the order of the `Init`s.
- **Decision 11's fixes:** `width` reads `t.width` past its end for a
  code past the table's names (NROFFCHARS); here that is 0 wide.
  `setuc0` grows the tables only to `k`, so `k` itself is past them
  when it is NCHARS; here they hold it. `.bd S` with no font after
  sets `bdtab[-1]`; here it sets nothing.
- **Test:** `test/TroffTerminalTest` reads one document on `-T37`,
  `-Tlocale` (utf8) and `-Tlp`, with the widths of letters, names,
  codes, motions and changes inside `\w`, the font requests and
  escapes, `.vs`, `.ps`, `.ss`, the registers, and the missing glyph
  warnings; its `.tm` lines and messages are the reference nroff's
  (`nroff -z`, 191015-2e9b0c6, Fedora, 2026-12-12), byte for byte. It
  enters `.v`, `.H` and `.V` itself, as TroffLine and TroffDevice
  will in chunk 5.
- Checked: `make test` passes (troff 159 of 159 cases, troff
  unchanged), `make compare` gives 143 of 147, the other four agreed,
  as before, and `make valgrind` is clean (160 of 160 troff runs). No
  tool reads the terminal yet, so `make valgrind` doesn't reach it;
  `TroffTerminalTest`, run under memcheck by hand, is clean.
- **The user's choices (2026-12-12)**, as groff does, each in
  `docs/user/differences.md` and `TroffTerminalTest`'s `b.tr`:
  - #1b: `\[]`, which the C reads as `\(` is, taking the two
    characters after it as the name, is a missing glyph `\[]` and
    reads nothing (#1a was the C's).
  - #2b: `\[name` with no `]`, which the C takes without a word when
    the name ends at a blank or the line's end after one or two
    characters, warns that `]` is missing (under `+delim`), and is
    still set (#2a was the C's).
  - #3b: `\w` starts `sb` at 0, as troff's and groff's do; the C's
    nroff leaves the last `\w`'s when this one goes no lower (#3a).
  - #4b: UTF-8 text, `\[uXXXX]`, `\[charNNN]`, `\C'x'` and `\[x]`
    have the font now; the C ors chbits into an int, which drops the
    font (above bit 32), so `\fBé\fP` wasn't bold (#4a). It shows
    only in the output, so its test comes with chunk 4. `\N` is left
    with no font, as troff's is.
- **Step 3: `.char`'s names.** n1.c's `casechar` takes `\[name]`'s
  code from `ps2cc` in troff and from `findch`, else `addch`, in
  nroff: the device's `CharCode` now gives it (TroffTypeset the
  former, TroffTerminal the latter), so TroffCharReqs no longer adds
  troff's special start itself. Under nroff, `.char \[em]` redefines
  the table's own `em`, where troff's `ps2cc` makes a code apart from
  the font's `em`. Found on the way: at the default xflag 1 both
  programs read `.char` as `.ch` (`maybemore` reads no long names
  below 2), so `.char` needs `.do` or xflag 2. In a request's `\w`,
  nroff's `setwd` doesn't clear `noschr` as troff's does, so no
  `.char` text is set there, and each width is the character's own.
  `TroffTerminalTest`'s `c.tr` (37 and locale) matches the reference
  nroff's messages byte for byte (Fedora, 2026-12-12, poc 0.20.0). The
  rest of `.char` under nroff (`.fchar` doing nothing, no `onfont`,
  the text set in the output) is chunk 5's.
- **The user's choice #5b (2026-12-12, raised as #1b in its own
  round):** `\N` with a negative code, which the C takes as the
  table's names from the end and other characters (`x\N'-5'` set `#`
  on -T37), is an error, "negative character code in \N: n", and sets
  nothing, as troff's is (Phase 7.7, chunk 1, #3b) and as groff's is
  (#5a was the C's). In `docs/user/differences.md` and `b.tr`.
- **For chunk 4:** `multi_locale` is set in the C locale on glibc,
  where `é` under -Tlocale comes out as the bytes stripped to 7 bits
  (`C)`).
- Checked (2026-12-12, Fedora, poc 0.20.0): `make test` passes (457 ok,
  troff 159 of 159 cases), `make compare` gives 143 of 147, the other
  four agreed, as before, `make valgrind VGTOOLS=troff` is clean (160
  of 160), and `TroffTerminalTest` is clean under memcheck. Nothing
  here touches floating point or the system, so Fedora alone. Chunk 3
  is done.

#### Chunk 4: n10, the output (2026-12-12, Fedora, poc 0.20.0)

- **`src/TroffTerminal.Mod`'s output** (n10.c): `ptout` gathering a
  line into `oline`, `ptout1` putting it out with its motions
  (`move`, by the table's half-lines, `Hor` steps and spaces, or tabs
  under `-h`, `hflg`), `plot` (the table's plot-mode strings), bold
  by overstriking `bdtab`'s count of times where the table has no
  `bdon`, underlining by `_` and backspace where it has no `iton`,
  `-Tlocale`'s wide characters by `wcwidth` (`csi_width`), `dostop`
  reading a byte from fd 2, `twinit` at the first write (TroffOut's
  hook `firstWrite`, called by `flusho`) and `twrest` at the end
  (`twdone`), and `.utf8conv` (a list in place of the C's `bst`; it
  gives the same). Once `.pi` has started its program, `flusho`
  counts the output as begun (`toolate`), so `twinit` is never
  written, as in the C.
- **TroffOut**, for the terminal: `pchar` doesn't translate by
  `.ftr` and sets nothing of `-x`'s; `pchar1` sets `.char`'s text, as
  `outascii` does; `.po` puts no motion out (`tbreak` moves to `po`
  itself); `\X` doesn't reach the output.
- **The pieces of the shared files under NROFF that the output
  needs**, brought forward from chunk 5, since the output can't be
  checked without them:
  - n7.c's `GETCH`, `gettch`: TroffLine reads text through the hook
    `getText`, which the terminal sets: under `.ul` and `.cu` only
    letters, digits and the `__` names are underlined, and under
    `.cu` a character `.tr`'d to a space becomes `_`. `.uf R` on a
    terminal underlines in font 2, the default, as n5.c's does
    (TroffFill).
  - n7.c's `lvmot`: `storeline` adds up a line's vertical motions,
    and `newline` puts them out first.
  - `tbreak`'s `resol` from the table's `Adj`, and the no-ops of
    letter spacing and hanging punctuation.
  - n9.c: `\b`'s and `\L`'s steps in half-lines; `\D'l'` drawn as `\l`
    or `\L` (`-` and `|` on `-Tlp`, `\U'2500'` and `\U'2502'` on
    UTF-8), the other `\D`s nothing.
  - n5.c: `.if n` is true and `.if t` false.
  - **`src/TroffPic.Mod`** (BSD 2-Clause, Carsten Kunze's, from
    draw.c): between `.PS` and the `.do` that `pic -n` writes at a
    picture's end, on `-Tlp` and `-Tlocale`, the lines' characters
    are kept by place, and at the end each place's neighbours give
    the corner, tee or cross set over it (`.sp -1` and `\h`, `\v`
    pushed back). The C's binary tree is a sorted array here. Its
    hooks are in TroffMain (`picRequest`, `picNextLine`) and
    TroffLine (`storeline`, `eject`). The C's `.do` inside such a
    picture only ends it, read as a request named `do`, which there is
    none of; poroff's ends it and is `-x`'s `.do` as well, as groff's
    is (#2b below).
- **Decision 11's fixes:** `ptout1` reads `t.width` past its end for
  a code past the table's names; here that is 0 wide. `plot` and
  `ptout1` read on past a table string's NUL after a `%` or ESC at
  its end; here they stop. `.utf8conv` to a name `.char` added copies
  a string past `codetab`'s end; here it is empty. `bdtab` is read
  only within it. `\D'l'` with no numbers reads its unset `dx` and
  `dy`; here they are 0.
- **The user's choices (2026-12-12):**
  - #1a: TroffOut wrote troff's ditroff header in `Init`, so nroff
    would have to switch it off. Its t10.c part (the ditroff output:
    `ptinit`'s header, `ptout`, `newpage`, `dostop` and their kin,
    the anchors, links and boxes, and `casecf`'s copying) is now
    **`src/TroffDitOut.Mod`**, under TroffTypeset, and TroffOut
    keeps n2.c's output, which both devices share. What the C does
    under `#ifndef NROFF` in the shared code (`ptlocale` in
    `.lc_ctype`, `.po`'s motion) goes through TroffOut's hooks
    `ptlocale` and `poMoved`, which TroffDitOut sets, and each
    device's init sets `po = PO`, as the C's two `ptinit`s do (1 inch,
    or 0). troff's output is unchanged.
  - #2b: a `.do` in a picture ends it and runs, as above
    (`docs/user/differences.md`).
- **Test:** `test/TroffNroffOutTest` runs seven documents in
  `test/nroff` (text, fonts, underlining, motions, `.utf8conv`,
  `.tl`, `.mc`, `\D`, `\b`, leaders, hyphenation, a diversion,
  adjusting, `.if n`, and `pic -n`'s pictures) on `-T37`, `-Tlp`,
  `-Tlocale`, `-T2631`, `-Ttn300` and `-TX`, and with `-h`, 28 runs,
  each the same as the reference nroff's output (191015-2e9b0c6,
  Fedora, 2026-12-12), byte for byte, and `pic3.tr`, a `.do` in a
  picture, on `-Tlp`, the reference's changed for #2b;
  `tools/mknroffout` makes its expected output.
- Checked (2026-12-12, Fedora, poc 0.20.0), after #1a and #2b: troff
  unchanged, `make test` passes (troff 159 of 159 cases,
  `TroffNroffOutTest`'s 29 runs), `make compare` gives 143 of 147,
  the other four agreed, as before, and `make valgrind` is clean
  (troff 160 of 160 runs). `TroffNroffOutTest`, run under memcheck by
  hand with its children, was clean before #1a. The five x86 BSD
  hosts passed before #1a and #2b, since the terminal reads fd 2
  (`dostop`); #1a and #2b are pure Oberon, so they were checked on
  Fedora alone. Chunk 4 is done.

#### Chunk 5: the rest of the `#ifdef`s, and the command (2026-12-13, Fedora, poc 0.20.0)

- **The command:** `src/nroff.Mod` is `TroffCmd.Main(TRUE)`, as
  `src/troff.Mod` is `Main(FALSE)`. Under nroff, TroffCmd sets up the
  terminal (TroffTerminal's `Init`, then `InitOutput`, TroffPic) in
  place of the typesetter, and takes nroff's options as n1.c does:
  `-T` (a table in `nterm`, `37` by default), `-h`, `-e`, `-q`, `-u`
  (font 3's emboldening, 3 unless given; troff's `-u` sets 0), and
  the options both share. `-q` (n5.c's `save_tty`, `echo_off`,
  `echo_on`, `restore_tty`): `.rd` rings the bell alone, writes the
  output out first, and turns the terminal's echo off until its
  input ends, through pounix's `UnixTerminals`; TroffInput's `quiet`
  and hook `echo`.
- **The `#ifdef NROFF`s of the shared files**, each checked against
  the reference nroff (n1 to n5, n7 to n9, nii, ni):
  - tdef.h makes the letter-spacing, penalty and word-space fields of
    an environment the constant 0 under NROFF: TroffEnv's `NoLetters`
    sets them to 0 on the terminal, and TroffLetter and TroffPara are
    started, so their registers read 0 (and `.lspmin` and its kin
    100) as the C's do.
  - n7.c: `movword` sets no hyphen `xbits`, splits no ligature, and
    skips `m1a`'s tests; `getlsh` is 0. TroffPara: the C's nroff
    `parcomp` (`ParcompN`), no ligature split in `parword`, and
    `parpr`'s last `pbreak` without `lastlinestretch`.
  - n3.c's `casetl`: the title starts at `.po`, and under `.g`
    (gemu) its middle part is centred as the C's nroff centres it.
  - n4.c's `.ps` and `.psr` in units, and the `n` unit an em, were
    already the terminal's (chunk 3); `.A` is 1 (TroffDevice); `.cf`,
    `.psbb`, `.fchar`, `.lg` and `.flig` are pt.h's dummies, set
    last, since TroffFill and TroffCharReqs register theirs after the
    terminal (`SetDummies`); a `.char` replaces a `.fchar` character
    always, as the C's nroff has no `onfont`.
  - The rest (n2.c, n5.c's `.po` and `.uf`, n8.c's ligatures, which
    can't form, n9.c's `\b`, `\L` and `\D`) were done in chunk 4 or
    can't be reached; checked the same as the reference's by hand.
- **The user's choice (2026-12-13):** #1b: a name `.char` added,
  after `.rchar`, is written as nothing, as heirloom's troff and groff
  write it; heirloom's nroff writes the code 0, a NUL byte
  (`docs/user/differences.md`).
- **The user's choice (2026-12-13):** #2b: `\[uXXXX]` and
  `\[charNNN]` print the character, in troff and nroff, as groff's
  do. heirloom reads them only under groff's emulation (`.nr .g 1`
  under `xflag`, gemu), `\[uXXXX]` with four hex digits and, in
  troff, `\[charNNN]` only to 127; any other way they are names no
  font or table has, set as nothing (troff moves by a width but draws
  nothing). poroff reads them always (TroffGlyphs' and
  TroffTerminal's `SetCh`): `\[uXXXX]` with four to six hex digits,
  up to 10FFFF, as `\U` is, and with five or six a glyph of that name
  first, as the C finds one (sup.ttf's `u1D400`); `\[charNNN]` to 127
  as the C's, and 128 to 255 the Latin-1 character. Lowercase hex is
  still taken, as heirloom takes it (groff takes only uppercase).
  Tests: `test/cases/{troff,nroff}/uname-char`; the cases whose
  inputs use them now `.differs` (troff's `char-unicode` and
  `kernpair`, nroff's those two, `hylang-nochar`, `hylang-sup` and
  `term-font-utf8`), checked by hand; `test/TroffGlyphsTest`,
  `TroffTerminalTest` and `TroffNroffOutTest` changed where the
  names are read, the last now giving what the reference nroff does
  under `.nr .g 1`.
- **Tests:** `test/cases/nroff`, 178 cases. 160 are a copy of every
  input of `test/cases/troff`, run on `-T37` (`uname-char` on
  `-Tlocale`): 142 the same as the reference nroff's (191015-2e9b0c6)
  byte for byte, the other 18 marked `.differs` (troff's ten agreed
  ones; `hang2`, where the reference nroff crashes on `.lpfx "\-`;
  `char-basic` and `char-misc`, #1b; and `char-unicode`,
  `hylang-nochar`, `hylang-sup`, `kernpair` and `uname-char`, #2b).
  18 are nroff's own (`term-*`: `-T37`, `-Tlp`, `-Tlocale`, drawing,
  underlining and bold, `-u`, `.tl` under gemu, `.utf8conv`, the
  options, the registers, `-Tnone`, `.spreadwarn`), one of them
  `.differs` (`term-font-utf8`, chunk 3's #4b, and #2b).
  `tools/normalize` makes the terminal tables' directory
  `@LIB@/nterm`. A run of the troff cases' inputs on `-T37`, `-Tlp`
  and `-Tlocale` gave the same 146 of 159 on each, the other 13 the
  ones above (before #2b).
- **Found by `make compare`**, now with the corpus's nroff runs
  (`doc/troff`, `doc/fonts`, `doc/just` and `doc/quickstart`, `tbl
  -Tlocale | nroff -Tlocale`, and refer's `ab`):
  - `.spreadwarn`'s message divided the spread by troff's em, not the
    terminal's `t.Em` (n7.c's `EM` under NROFF): "2.28571m" for
    "1m". Fixed in TroffLine, with `term-spreadwarn`.
  - `doc/troff` differs in its table of input names, which sets
    `.ta .25iC .5i +.55i 3.25iC +.25i +.55i`: Phase 7.5, chunk 4's
    agreed #1b (a relative stop after a C or R one), poroff's stops
    where groff 1.25.0 puts them. Listed in
    `docs/user/differences.md`.
- **Cases that hung on the day:** `tmac-v` and `tmac-ms-modules`
  (Phase 8.5, chunk 3) printed the date their macros take from the
  clock when they load (v's `)Y`, ms's `DY`), so they failed on
  2026-12-13. Their inputs, troff's and nroff's, now pin it (`.ds )Y
  12/12/2026`, `.ND "December 12, 2026"`), and every tool's cases
  pass with `TZ=Etc/GMT-14`, a day ahead; no other case reads the
  clock.
- **Checked (2026-12-13, Fedora, poc 0.20.0), with #2b:** `make test`
  passes (troff 160 of 160, nroff 178 of 178, the rest unchanged);
  `make valgrind VGTOOLS='troff nroff'` is clean (161 and 179 runs); `make
  compare` gives 149 of 154 the same, the other five agreed (troff's
  and dpost's four of Phase 8.5, and nroff's `doc/troff`, above).
- **The x87 on i386:** the first run on the five x86 BSD hosts
  failed 16 `para-*` cases of nroff's on the i386 hosts. In
  nroff's cells a paragraph's costs tie often, and `ParcompN` and
  `Penalty` kept the x87's 64-bit mantissas in its registers where
  the C, its doubles SSE's, rounds each step to 53 bits. Each step is
  now rounded through `RoffReals.Double` (TroffPara's `D`), and the
  five pass.
- **Hosts (2026-12-13):** the five x86 BSD hosts and Debian arm64 pass
  (before #2b, which, pure Oberon, was checked on Fedora alone).
- **Phase 9.1 done (2026-12-13):** at its end, commit 4e638ef (a
  `git archive`) passes `gmake test` on all six BSD hosts (nroff 178
  of 178 cases, troff 160 of 160, no FAIL, no failed assertion).

### Phase 9.2: The nroff corpus

- Man pages and `-ms` documents through `nroff`, then `col`, compared
  with the reference.

#### The corpus (2026-12-13, Fedora, poc 0.20.0)

- **Runs:** `test/corpus.txt` gained 98 nroff runs, after the refer
  section: each of the 24 man pages the corpus sets with `troff
  -mandoc`, through `tbl -Tlocale | neqn | nroff -Tlocale -mandoc`,
  and that again through `col -bx`, as man shows a page; podoc's ms
  files through `tbl -Tlocale | neqn | nroff -Tlocale -ms`; and
  groff's `meintro.me`, `meintro_fr.me` (`-me`) and `letter.mm`
  (`-mm`), read where groff-doc puts them, as Phase 8.5's are.
- **Survey:** 96 of the 98 were the same as the reference's at once.
  The other two, podoc's `emoji-widths.ms` and `unicode-case.ms`,
  underlined in italic a Greek word and an emoji the reference sets
  plain, but not é or İ: chunk 3's #4b showing what the C hides.
  - n7.c's `gettch` sets in font 1 the characters of the underline
    font (italic, `.ul`) that aren't to be underlined: in ASCII all
    but letters and digits, past it any code below `c_isalnum`, the
    table's `__` or NROFFCHARS (1024) if it has none, and no table
    has one. A character outside the table is stored at its code plus
    the table's size (628 on `-Tlocale`), so the cut falls at U+018C
    there: é is set in font 1, Ο stays italic. Its comment says why
    the test is so rough: "in the old nroff, that was the 200 bit on
    the width!", a bit of each table's widths marking what to
    underline, lost since. heirloom never shows the cut, since it
    drops those characters' font (#4b), and underlines none of them.
  - **The user's choice (2026-12-13): #1c** (of #1a, keep the cut;
    #1b, underline the letters and digits among them; #1c, underline
    them all, as groff does): TroffTerminal's `GetText` underlines
    every character outside the table, but for ASCII's codes, which
    keep ASCII's rule. Those come too: the man pages' `'` in "User's"
    reaches nroff as code 39 outside the table, which the first try
    of #1c underlined in six man pages where the reference doesn't.
  - With #1c, six runs differ from the reference only by the
    underlines of characters outside ASCII in italic (checked by
    taking each `_\b` before one away): podoc's `edges.ms`,
    `emoji-widths.ms`, `ms-features.ms`, `ms-pdf.ms`,
    `unicode-case.ms`, and `meintro_fr.me`. They are agreed
    differences in `make compare`, listed in
    `docs/user/differences.md`.
- **Cases:** `test/cases/nroff/term-ul-utf8` (#1c, `.differs`), and
  `term-font-utf8` changed for it; three corpus documents are case
  tests, their input the reference's tbl and neqn output, so that the
  BSD hosts set them: `corpus-tbl-man` (tbl.1), `corpus-grid-tables`
  and `corpus-lists` (podoc's). The last two's date was pinned on
  2026-12-14 (Phase 11's hosts, below).
- **Checked (2026-12-13, Fedora, poc 0.20.0):** `make test` passes
  (nroff 182 of 182, troff 160 of 160); `make compare` gives 241 of
  252 the same, the other eleven agreed (the five of Phase 9.1 and
  #1c's six); `make valgrind VGTOOLS=nroff` is clean (183 runs).
- **Phase 9.2 done (2026-12-13):** at 41a5cc4 (a `git archive`),
  `gmake test` passes on all six BSD hosts (640 tests each: nroff 182
  of 182 cases, troff 160 of 160; no FAIL, no failed assertion).
  With it Phase 9, nroff, is done.

## Phase 10: eqn and neqn

### Phase 10.1: The grammar

- The lexer (`define`, `delim`, `include`), and the grammar from
  `e.y` with each precedence declaration as a test.

#### Survey (2026-12-13, Fedora, bison 3.8.2)

- **What eqn is in the C.** `eqn/` (`e.y` CDDL, the rest the
  Regents', as Phase 15.2 found): `e.y` (215 lines), `e.h`,
  `lex.c`, `io.c`, `lookup.c`, `glob.c`, and one file for each
  construction (`eqnbox`, `size`, `font`, `text`, `over`, `sqrt`,
  `shift`, `integral`, `mark`, `move`, `funny`, `fromto`, `paren`,
  `pile`, `matrix`, `diacrit`); 3146 lines with `checkeq.d` and
  `eqnchar.d`. neqn is the same files with `-DNEQN`: heights are
  `int`s in half-lines (`VERT(n)` is `20*n`), italic and bold are
  font 1, `ndefine` and `tdefine` swap, some reserved words differ,
  and most of the layout's arithmetic is simpler.
- **The grammar's conflicts.** bison 3.8.2 on `e.y` makes 154
  states, with 85 shift/reduce and 71 reduce/reduce conflicts that
  precedence doesn't settle (states 35, 36, 49, 66, 92, 100: shift
  wins; 147 and 148: the earlier rule wins, e.g. `tbox: to box`
  over `box: box to box`). The reference on Fedora is built with
  `bison -y`, so its tables are these.
- **Values pass through a global.** Most actions return their
  value by setting `yyval.token` from inside the C function they
  call (`text`, `eqnbox`, `size`, `font`, `setfont`, ...), after
  bison has set `$$ = $1`; the lexer's `delim`, `gsize` and `gfont`
  set it too, but bison sets it again before any action reads it.
  The driver must keep that order: `$$ = $1`, then the action.
- **The lexer's strings are one buffer.** `CONTIG` and `QTEXT` point
  into `lex.c`'s `token[]`, overwritten by the next token; every
  rule that reads one (`text`, `size`, `font`, `fwd`, `up`, `back`,
  `down`, `left`, `right`, `pbox`) is reduced by default, before
  the next token is read, so a copy of the string reads the same.
- **Error recovery.** `yyerror` does nothing; bison pops to state 0,
  shifts `error`, and `stuff: error` prints "syntax error" (to
  standard output and standard error, with the file and lines);
  each token after it is discarded with the same message again,
  through end of input. An equation reduced to `stuff: eqn` before
  the error is still put out, and `eqnreg` is left as it was:
  `x } y z w` prints its `x` and five errors (checked on Fedora).
- **C memory bugs (decision 11).** `getline` writes through NULL
  when `realloc` fails; a backslash in `getstr` and in a quoted
  string writes one past the length check; `pbstr` checks only the
  pushback's start; `trans` reads past a token's end after a
  trailing `\` or `\(`; `cs[]` has no bound inside `\[...]`.
  poroff fixes each without asking.

#### Chunks (proposed)

1. The table generator (`tools/mkeqntables`, bison's tables into
   `src/EqnTables.Mod`), the LALR driver (`src/RoffLalr.Mod`,
   bison's `yyparse` with its default reductions, stack limit and
   error recovery), the lexer and its tables (`lex.c`,
   `lookup.c`), the main loop and output (`io.c`: options,
   `.EQ`/`.EN`, in-line equations, `putout`, `error`), and the
   simple actions (`text`, `eqnbox`, `size`, `font`, `fat`,
   `mark`, `lineup`, `funny`), with case tests made by the
   reference, the debugging trace among them (any option letter
   eqn doesn't know; `-d` is the delimiters).
2. The rest of the layout: `over`, `sqrt`, `sub` and `sup`
   (`shift`), `integral`, `from` and `to`, `left` and `right`,
   piles, matrices, diacritics, `up`, `down`, `fwd`, `back`.
3. neqn and checkeq, and the `eqnchar` data.
4. The corpus: upstream's `test/eqn`, the manuals' equations, and
   ms's `.EQ`/`.EN`.

#### Chunk 1 (2026-12-13, Fedora, poc 0.20.0)

- **Modules.** `tools/mkeqntables` runs `bison -y` on `e.y` and
  writes its tables into `src/EqnTables.Mod` (154 states, `YYFINAL`
  63, 60 tokens, `CONTIG` = 258 to `DYAD` = 312, `TO` named `UPTO`).
  `src/RoffLalr.Mod` (BSD) is bison's `yyparse` in Oberon: a
  `Parser` whose `Lex`, `Shift`, `Reduce` and `Error` an extension
  defines (halt 107 if not), with default reductions, error recovery
  and a stack of `MaxDepth` (10000). `Reduce` gets the rule (0 to
  94, as EqnTables' comment numbers them), with `$$` already `$1`
  (the stale slot when the rule is empty), as bison sets it.
  `src/EqnIo.Mod` (`io.c`'s files, `error`, `%g`, `atof`),
  `src/EqnLex.Mod` (`lex.c`, `lookup.c`), `src/EqnBox.Mod`
  (`text.c`, `eqnbox.c`, `size.c`, `font.c`, `mark.c`, `funny.c`,
  `putout`), `src/EqnParse.Mod` (the actions) and `src/eqn.Mod`
  (`main`, `getline`, in-line equations, `.EQ`/`.EN`). C's floats
  are REALs rounded at each step by `RoffReals.Single`. The
  constructions chunk 2 ports stop with the fatal "not yet ported:
  ..." (`EqnBox.NotYet`).
- **Tests.** 30 cases in `test/cases/eqn`, all made by the reference
  but three: text, fonts, sizes, `mark` and `lineup`, `define`,
  in-line equations, `include`, quotes, a token too long, 101 `=`,
  the registers, syntax errors, `.EQ` and `.EN` lines, input with no
  equation, the debugging traces (`-x`, `-q`), `-s`, `-p`, `-f`,
  `-e`, `-r`, `-d`, standard input, `-` and a missing file. By hand,
  a wider input under each option, and sixteen edge files, match the
  reference byte for byte, traces too. `make test` passes, `make
  valgrind` is clean on every tool's cases (eqn's 30 among them),
  and `make compare` gives 243 of 255: the eleven agreed before,
  and upstream's `test/eqn`, which stops at its first `move`
  (chunk 2). The eqn runs over `doc/just` and `doc/fonts` are the
  same as the reference's.
- **Decision 11's fixes** (`docs/user/differences.md`, "eqn"):
  `-d` with no delimiters (`dempty`), "(null)" for the file at end
  of input (`nullfile`), and a word ending in `\` or inside `\[`
  (`bracket-eol`, where the reference dies of a segmentation fault);
  `getline`'s buffer and `cs[]` grow as needed; an `.EN` line at end
  of input is copied and ended, where the reference loops for ever
  writing 0xFF (#2a below).
- **Upstream behaviours at end of input** (Fedora; GNU eqn 1.25.0
  handles every one):
  1. `.EN` as the last line, with no newline: the reference reads
     the end of input (0xFF) into the token, and gives the fatal
     "token EN\377... too long" (and with `-x` a segmentation
     fault). GNU ends the equation there.
  2. `.EN foo` as the last line, with no newline: the reference
     loops for ever writing 0xFF. GNU copies `.EN foo`.
  3. In-line text on the last line, with no newline: the reference
     writes the 0xFF (`.as 11 " tail\377`). GNU writes the text.
  4. Any other last line with no newline is dropped by the
     reference. GNU copies it.
  The user chose #1b, #2a, #3b and #4b (2026-12-13): a last line
  with no newline is read as if it had one, so poroff writes what
  the reference writes for the input with the newline (checked on
  Fedora for the four cases); a `\` as the last byte ends its word
  too. Cases `eof-en`, `eof-enrest`, `eof-inline`, `eof-line` and
  `eof-backslash` (`.differs`; `delimopt` and `delimonly`, made by
  the reference, became `.differs` too: an in-line equation left
  open at the end of input wrote `.as 11 "\377`), and `docs/user/differences.md`,
  "eqn".
- **Hosts.** The tests pass on the five x86 BSD hosts and Debian arm64
  (2026-12-13, eqn 35 of 35 on each). Chunk 1 is done.

#### Chunk 2 (2026-12-13, Fedora, poc 0.20.0)

- **Module.** `src/EqnLayout.Mod` (the Regents', Phase 15.2):
  `over.c`, `sqrt.c`, `shift.c` (`bshiftb`, `shift`, `shift2`),
  `integral.c`,
  `fromto.c`, `paren.c` (with `brack`), `pile.c`, `matrix.c`
  (`column`, `matrix`), `diacrit.c` and `move.c`, each float
  operation rounded by `RoffReals.Single`; `shift2`'s `effps` and
  `effps2` are ints, as the C's are. EqnParse's actions call it, and
  `EqnBox.NotYet` is gone. Rules 16 to 19 (a column's start) push
  their slot on `lp` (`EqnIo.PushLp`), where a bare `ct++` could run
  past it.
- **Tests.** 28 cases more in `test/cases/eqn`, made by the
  reference: each construction (`over`, `sqrt`, `subsup`,
  `integral`, `fromto`, `paren`, `pile`, `matrix`, `diacrit`,
  `move`), with `-x` and without, and a wide input under `-s14
  -p5`, `-x -s5 -p1` and odd sizes and moves (`layout-*`). By hand,
  wide inputs under six sets of options match the reference byte
  for byte, traces too. `make test` passes, `make valgrind
  VGTOOLS=eqn` is clean on its runs, and `make compare` gives 244
  of 255, the eleven agreed before: upstream's `test/eqn` and the
  eqn runs over `doc/just` and `doc/fonts` are the same as the
  reference's.
- **Decision 11's fixes** (`docs/user/differences.md`, "eqn"):
  - A matrix whose columns have different numbers of rows: the
    reference steps by the first column's count and reads stale
    `lp` slots past the others, setting leftovers as a column (some
    160 lines for `matrix { lcol { 1 above 2 above 3 } ccol { x }
    rcol { y } }`); poroff walks each column by its own count
    (`matrix-unequal`, `matrix-unequal-debug`, `.differs`). GNU eqn
    sets such a matrix without complaint.
  - `paren` writes a delimiter outside ASCII with `%s` of the int
    holding it: its byte, three 0xFF and the stack after them.
  - Chunk 1's fix of a word cut short inside `\[...]` shows in
    the manuals through groff's tbl: the reference's stray read
    makes `\*[3tra` end in italic and adds `\|`; poroff's doesn't
    (added to that entry).
- **Upstream behaviour: `left` and `right`'s delimiter** is the
  first byte of the word (`e.y`: `((char *)$2)[0]`), stacked with
  `\b` when there is no bracket for it. GNU eqn rejects any
  delimiter it doesn't know ("there is no 'é' delimiter") and sets
  none.
  1. Outside ASCII (`left é`): the reference writes garbage (above).
  2. An escape (`left \(*a`): the reference stacks the backslash.
  The user chose #1b and #2b (2026-12-13): poroff stacks the whole
  UTF-8 character and the whole escape (`\(xx`, `\[...]`,
  `\C'...'` and the like, or `\` and one character), and the
  `-x` trace names it; the left word is copied, since the lexer's
  buffer holds the right one by then. Cases `delim-whole` and
  `delim-whole-debug` (`.differs`); poroff's troff sets them as
  the characters meant.
- **Hosts.** The tests pass on the five x86 BSD hosts and Debian arm64
  (2026-12-13, eqn 63 of 63 on each), and `make valgrind
  VGTOOLS=eqn` is clean on its 63 runs. Chunk 2 is done.

#### Chunk 3 (2026-12-13, Fedora, poc 0.20.0)

- **neqn (the user's #3a).** One core for both programs: eqn's
  modules, with `src/eqn.Mod` and `src/neqn.Mod` thin mains over
  `src/EqnMain.Mod` (`Main(neqn)`), and the C's `#ifdef NEQN`
  parts chosen at run time by `EqnIo.SetNeqn`. Heights and bases
  stay REALs, holding the C's ints in neqn (VERT(n) is 20n units,
  `EFFPS` at least 6); `EqnIo.Height` and `EqnIo.Dist` print them
  as `%d` and `%du` there, `%g` and `%gp` in eqn. neqn's own
  arithmetic is in EqnLayout's `NOver`, `NSqrt`, `NBshiftb`,
  `NShift2` and `NDiacrit`, with C's truncating division
  (`Quot`), and in branches of `integral`, `setintegral`,
  `fromto`, `paren`, `pile` and `move`; EqnBox's `text`, `funny`,
  `setfont`'s trace and `putout`; EqnLex's table (`tdefine`
  skipped, `ndefine` a `define`, and six reserved words of its own:
  `<<`, `>>`, `approx`, `cdot`, `...`, `,...,`). Italic and bold
  are font 1 in neqn (`EqnIo.ital`, `EqnIo.bld`). As in the C,
  neqn's `bshiftb` doesn't restore the size or set the right font.
- **checkeq.** `src/checkeq.Mod` (Berkeley licence), checkeq.c.
- **In-line delimiters outside ASCII.** eqn's in-line delimiters
  (`delim`, `-d`) are a byte each in the C, signed chars that a
  byte outside ASCII never equals, so `delim éü` sets nothing; GNU
  eqn takes whole characters. The user chose #1b (2026-12-13):
  whole UTF-8 characters, in eqn and neqn (`inline-utf8`,
  `inline-utf8-one`, `opt-d-utf8`, `.differs`). checkeq counts its
  delimiter byte by byte, writing the first byte alone; the user
  chose #2b: whole UTF-8 characters (`checkeq/utf8`, `.differs`).
- **eqnchar's tables (the user's #4b).** `data/doctools/pub`:
  `ascii`, `eqnchar`, `greek` and `iso` copied from upstream's
  `eqn/eqnchar.d`, and `utf-8` made by `tools/mkutf8pub`
  (`tools/Utf8Pub.Mod`, genutf8.c's table from pounicode's Unicode
  18.0.0 rather than glibc's). glibc's `iswprint` and `wcwidth` are
  made from the general category and East Asian width by the rules
  of glibc's `utf8_gen.py`: printable is assigned and not Cc, Cs,
  Zl or Zp; width 0 for Mn, Me, Cf (but the soft hyphen, the
  prepended concatenation marks and U+FFF9 to U+FFFB), Hangul's
  medial and final jamo and its two fillers; width 2 for W and F and
  U+3248 to U+324F. Checked against glibc 2.43 on Fedora code point by
  code point (2026-12-13): they agree on every character glibc's
  tables have, and the table differs from the reference's (which is
  genutf8's with glibc 2.43, byte for byte) only on the 29
  characters assigned since (`docs/user/differences.md`). The
  tables go in `doctools/pub` under the library directory, not
  upstream's `$(PREFIX)/pub`, with the rest of poroff's data.
- **Tests.** `test/cases/checkeq`, 13 cases made by the reference
  but `utf8`; `eqn/eqnchar` and `neqn/eqnchar`, eqn reading
  `pub/eqnchar` and every name it defines, made by the reference; `test/cases/neqn`, eqn's 66 inputs (the 17 marked
  `.differs` in eqn differ from the reference's neqn just as
  eqn's from its eqn, checked by hand, and are poroff's) and
  `words`, `words-debug`, `define-kinds`, `layout` and
  `layout-debug` (neqn's reserved words, the three kinds of
  define, every construction with and without `-x`), made by the
  reference. `make test` passes, `make valgrind VGTOOLS="eqn neqn
  checkeq"` is clean, and `make compare` gives 245 of 256, the
  eleven agreed: upstream's `test/eqn` through neqn, newly
  compared, is the same as the reference's, and so are podoc's ms
  files through neqn and nroff.
- **Hosts.** The tests pass on the five x86 BSD hosts (2026-12-13:
  eqn 67 of 67, neqn 72 of 72, checkeq 13 of 13 on each), and `make
  valgrind VGTOOLS="eqn neqn checkeq"` is clean on its 152 runs.
  Chunk 3 is done.

#### Chunk 4 (2026-12-13, Fedora, poc 0.20.0)

- **The corpus.** `make compare` runs only each line's last stage
  with poroff, so until now eqn itself was compared on four runs
  (doc/just, doc/fonts, and test/eqn through eqn and neqn); the
  troff and nroff lines ran the reference's eqn and neqn before
  them. `test/corpus.txt` now has an eqn line for every troff line
  that goes through eqn, and a neqn line for every nroff line that
  goes through neqn (144: the man pages, podoc's ms files, test/pic
  and test/grap after grap and pic), with upstream's tbl tests as
  `test/tbl/makefile` sets them (`soelim tbl.roff | tbl -g | eqn`,
  `tbl -g tbl.doc | eqn`, and through neqn) and groff's `ms.ms`
  (its one equation, `.EQ C (\*[SN-NO-DOT]a)`), whose eqn output
  alone is compared, since the reference doesn't set it. Eleven of
  them have equations (test/eqn, the tbl tests, `ms.ms`, test/grap,
  `eqn.1`, `eqnchar.7`); the rest check that the text between
  equations passes through untouched. Every one is the same as the
  reference's: `make compare` gives 395 of 406, the eleven others
  the agreed ones. No odd behaviour turned up.
- **Cases.** As for nroff (Phase 9.2), corpus documents with
  equations are case tests, their input the reference's tbl (and
  grap and pic) output, so that the BSD hosts run them:
  `eqn/corpus-tbl` (test/tbl's `tbl.roff`), `eqn/corpus-grap`
  (test/grap), `eqn/corpus-eqnchar` (`eqnchar.7`), and
  `neqn/corpus-tbl` and `neqn/corpus-eqnchar`, made by the
  reference. `make test` passes (eqn 70 of 70, neqn 74 of 74), and
  `make valgrind VGTOOLS="eqn neqn"` is clean.
- **Hosts (2026-12-13).** At the end of Phase 10, `gmake test`
  passes on all six BSD hosts (797 tests each: eqn 70 of 70, neqn
  74 of 74, checkeq 13 of 13; no FAIL, no failed assertion).
  Chunk 4 is done, and with it Phase 10.1, Phase 10.2 (below) and
  Phase 10, eqn and neqn.

### Phase 10.2: Layout and output

- Boxes, sizes, `over`, `sqrt`, `sub` and `sup`, piles, matrices,
  `mark` and `lineup`, the output for troff, then neqn and checkeq.
- Upstream's `test/eqn` and the ms `.EQ`/`.EN` corpus.
- **Done in Phase 10.1 (2026-12-13).** Phase 10.1's chunks took
  this phase's work: the layout in chunk 2, neqn and checkeq in
  chunk 3, the corpus in chunk 4. Nothing is left for it.

## Phase 11: pic

### Decisions (2026-12-13)

- **#1b**: bison's tables for `picy.y` (bison 3.8.2, as the reference
  is built: 385 states, 208 shift/reduce conflicts settled by
  shifting), made by a tool into `src/PicTables.Mod`, driven by
  `src/RoffLalr.Mod`, as eqn's are.
- **#2b**: flex's tables for `picl.l` (flex 2.6.4, which made the
  reference's lexer, `lex -t` and `flex -t` giving the same), made by
  a tool, driven by `src/RoffFlex.Mod`, a port of flex's `yylex`
  skeleton that grap's lexer can share.
- **#3a**: `rand()` is `(float)random()/RAND_MAX`, never seeded, so
  the reference gives glibc's `random()` from seed 1 (TYPE_3, the
  additive generator of degree 31). poroff computes that sequence
  itself, the same on every host (the BSDs' `random()` differs from
  glibc's).

Phase 11.1, chunk 1's choices (2026-12-13):

- **#1b**: the `pid` that `main` defines (`/4242/`, the process id)
  is not left in the ring of characters an error's context prints.
- **#2b**: a byte above 127 outside a string is a token of its own,
  unsigned, so the grammar gives a syntax error, as gpic does; in the
  C (`char` signed) it is a negative token, which ends the picture as
  end of file would.
- **#3b**: a character `define` or `thru` can't take as a name or
  delimiter is an error ("define needs a name", "thru needs a
  macro's name or a delimiter"), where the C's flex echoes it to the
  output.
- **#4b**: a macro's body is read before what flex has read ahead of
  the macro's name, so `upper right` (with `upper` a macro) works; in
  the C flex's read-ahead (` right`'s first characters) comes before
  the body.
- **#5b**: an error adds `perror`'s line only after a file that
  wouldn't open, not whenever `errno` happens to be set (by a number
  out of range, say).
- **#6a**: `-d`'s trace is ported (the version, the inputs pushed and
  popped, each character read at `-d2`, a macro's arguments, what is
  defined and pushed back).
- **#7b**: the C's `WARNING` is an error that keeps the picture from
  being printed; poroff's warnings ("pic: warning: ... near
  file:line", with no context) don't, and don't make the status 1.
  They are: string too long, missing quote, `.PS` inside `.PS`/`.PE`,
  `-S` inhibiting `sh`, a name used as a variable and a definition,
  and, with the parser, a weird dimension, an invalid radius, domain
  and range errors and division by zero. The rest stay errors.

Phase 11.1, chunk 2's choices (2026-12-13):

- **#1b**: after an error the picture is given up as gpic gives it
  up: what was read ahead is dropped (the inputs pushed, the lexer's
  state, the `for` loops), the file's lines are skipped up to the
  `.PE`, none written, and the `.lf` after names the next line. The
  C read the rest of the error's line even when it was the `.PE`
  (losing the line after the picture), wrote the rest of the picture
  as text, and left its line numbers short.
- **#2c**: a block's `.start` and `.end` are its centre, as gpic
  gives them; the C read them as objects numbered by the centre's x
  and y, and died where there was none.
- **#3b**: a dashed line no longer than two dashes, drawn solid,
  closes the `.el \{\` the C left open.
- **#4b**: circgen's "has invalid radius" warning loses the newline
  that put " near file:line" on a line of its own.
- **#5b**: the `.lf` after `.PS <file` names the next line, as
  gpic's does, not the `.PS <` line.
- **#6b**: a `sprintf` conversion other than `%e`, `%f`, `%g` (and
  capitals) or `%%` is copied as written, and the first in each
  `sprintf` is warned of: "invalid sprintf conversion specifier
  'd'", gpic's words.
- **#7a**: an arc of radius 0 whose ends are the same, which the
  reference loops on, is a decision-11 fix, drawn as gpic draws it.
- **#8b**: the exit status is 1 if any picture had an error, as
  gpic's is; the C's was their count, 0 after 256 of them.

Raised in Phase 12's survey (2026-12-14), as grap's #7b, and made in
pic before grap:

- **#7b**: a `for` loop goes the way its first step goes, and goes
  round until the variable is past the limit that way by more than
  0.001 of that step. The C went round while the variable was at most
  1.001 times the limit ("BUG: this should depend on op and
  direction"), so `3 to 1 by -1` and `16 to 1 by /2` never ran,
  `-5 to -1` stopped at -2, `0 to 10 by 0.003` ran on to 10.008, and
  `5 to 5 by -1` counted down for ever. `src/PicFor.Mod`,
  `test/cases/pic/fordirection` (the expected files poroff's, checked
  by hand, and the same as gpic's but for `by /2`, which gpic
  lacks; the reference's run of it never ends), and
  `docs/user/differences.md`; `loops` lost its line counting down,
  which the reference never ran, and was made again with the
  reference. `make test` passes on Fedora (2026-12-14, poc 0.20.0).

### Phase 11.1: Input

- The lexer from `picl.l`: `define`, macros with arguments, `copy`,
  `for` and `if`, `sh`.

#### Survey (2026-12-13, Fedora, flex 2.6.4, bison 3.8.2)

- **What pic is in the C.** `pic/` (Lucent Public License 1.02):
  `picy.y` (345 lines), `picl.l` (300), `pic.h`, `main.c` (the
  command, the defaults, `getdata`), `input.c` (the input stack,
  macros, `copy`, `thru`, `sh`, errors), `misc.c`, `symtab.c`,
  `for.c`, the generators (`arcgen`, `blockgen`, `boxgen`,
  `circgen`, `linegen`, `movegen`, `textgen`), `print.c` and
  `pltroff.c` (the output); 4402 lines.
- **Two lexers' worth of input.** pic's own input (`xxinput`, in
  `input.c`) is a stack of sources (files, macro bodies with `$1`
  to `$9`, pushed-back characters, `thru` bodies, strings), with a
  ring of the last 200 characters for error messages. flex reads it
  one character a call (`YY_INPUT`), and keeps what it has read
  ahead of a match in its own buffer. So:
  - characters read ahead by flex are read before anything pic
    pushes back afterwards (`pbstr` of a macro's body, `unput`);
  - `input()` in `picl.l`'s actions is flex's (it reads flex's
    buffer first), but in `input.c` it is pic's `xxinput` (the
    sources directly), and `xxunput` is always pic's;
  - flex's buffer outlives a picture: what it read past `.PE` (its
    newline) is read first by the next picture's `yylex`, after
    `getdata` has read the lines between them straight from the
    file.
  Checked on the reference: after `define upper X print "MACRO" X`,
  `upper` alone prints MACRO, but `upper right` is a syntax error
  whose context is `upper right print "MACRO" print`. (gpic doesn't
  let `upper` be defined, it being a keyword.)
- **flex's tables.** The default compressed tables: `yy_accept`
  (610), `yy_ec` (256), `yy_meta` (55), `yy_base` and `yy_def`
  (623), `yy_nxt` and `yy_chk` (955); start conditions `A`, `str`,
  `def`, `xsc`, `br`, `thru`, `sh`; `^` rules (so `yy_at_bol`); no
  `REJECT`, no `yymore`, `noyywrap`, `nounput`. A NUL in the input
  ends it, as end of file does (`YY_INPUT`).
- **Floating point.** Objects' coordinates are `float` (`o_x`,
  `o_y`, `o_val`), arithmetic is `double`, and the output is
  `printf`'s `%g` and `%.3f`; `sin`, `cos`, `atan2`, `sqrt`, `exp`,
  `log` come from libm (poc's `MathL` calls libm). So pic counts as
  floating-point code for the hosts: the five x86 hosts and Debian arm64.

#### Chunks (proposed)

1. `src/RoffFlex.Mod` (flex's `yylex` skeleton: the buffer refilled a
   character at a time, backing up, `yy_at_bol`, start conditions,
   flex's `input()`, end of file and restart), the table tool
   (`tools/mkpiclex`, flex's tables into `src/PicLexTables.Mod`), the
   lexer's actions and pic's input stack (`input.c`), checked token
   by token against a dump tool built from the reference's
   `picl.l` and `input.c` (`tools/piclexdump.c`).
2. The grammar's tables (`tools/mkpictables`, `src/PicTables.Mod`),
   `picy.y`'s actions, `main.c`'s command and `getdata`, symbols,
   the simple objects and `pltroff.c`'s output: the first pictures
   compared with the reference.
3. Arcs, splines, blocks and positions, `for`, `if`, `sh`, `copy`,
   `thru`, `rand()` (#3a).
4. The corpus: upstream's `test/pic`, grap's output, the manuals'
   pictures, `pic.1`'s examples; the hosts.

#### Chunk 1: the lexer and the input (done 2026-12-13, Fedora, poc 0.20.0)

- **What it is.** `src/RoffFlex.Mod`, flex's `yylex` skeleton (#2b;
  halt 108 for a `Scanner` with no `Read`); `tools/mkpiclex`, flex's
  tables for `picl.l` into `src/PicLexTables.Mod`; `src/PicLex.Mod`,
  the rules' actions; `src/PicInput.Mod`, `input.c` (the stack of
  sources, `define`, `copy`, `thru`, `sh`, the messages and their
  context); `src/PicSym.Mod` and `src/PicFor.Mod`, what the lexer
  needs of symbols and `for`; `src/PicMain.Mod`, `getdata`. The
  grammar's tables (`tools/mkpictables`, `src/PicTables.Mod`) are
  made already, for the tokens' numbers.
- **The oracle.** `tools/mkpiclexdump` builds upstream's pic with
  `yyparse` replaced by `tools/piclexdump.c`, which prints each token
  and its value (a number as `%g` and its 64 bits in hex), under
  ASan, and runs it over `test/pic/lex`'s 17 documents into
  `test/PicLexDumpTest.expected` and `.errors`. `test/PicLexDumpTest`
  runs poroff's lexer the same way (`test/PicDump.Mod`, shared with
  `PicLexFixTest`, `GNUmakefile`'s `TESTLIBS`): the same, byte for
  byte, on standard output and error.
- **The reference's memory bugs** (decision 11, in
  `docs/user/differences.md`, "pic"): `eprint` reads `ebuf[-1]`, and
  prints a stale buffer when `fgets` reads nothing (or through a null
  `FILE` after a `.PS <` that failed: a crash); the oracle's `input.c`
  is patched with both fixes, by `mkpiclexdump`, so ASan reports no
  other error over the documents. Those the oracle can't run, because
  the C crashes or overflows, are `test/PicLexFixTest`'s (`test/pic/fix`,
  expected files poroff's, checked by hand): `Endfor` with no `for`
  (a crash), 600 escapes in a string (overflows `cbuf`), a macro
  calling itself (the stack overflowed, the message repeated until a
  crash), `.PS <` with no name (a stale or wild name) and `.lf` first
  with no number (stack garbage). A file copied `thru` that ends
  inside a line (a crash) is fixed too, and tested in chunk 2, with
  the parser's actions.
- **Found.** A byte above 127 is a negative token in the C (`char`
  is signed on x86), so it ends the picture as end of file would;
  the dump printed `PEstring` for it, NULL before any `.PE`, and both
  dumps now print it only when it is set. The user chose to make it
  an unsigned token (#2b, above).
- **The user's choices** (#1b to #7b, above) are made in the oracle
  too: `mkpiclexdump` patches `input.c`, `main.c`, `misc.c`,
  `symtab.c` and `picl.l` to match (each patch checked to apply),
  and leaves out `getdata`'s drawing trace (`deltx = ...`), which
  comes with chunk 2. `test/pic/lex` gained `expand.pic` (#4b),
  `lexerr.pic` (#2b, #3b, #7b) and `debug.pic` (`-d1`, `-d2`, #6a).
  `-d`'s trace of a file pushed prints its name, where the C passes
  the `FILE` pointer to `%s` (decision 11).
- `make test` passes on Fedora (2026-12-13).

#### Chunk 2: the rest of pic (2026-12-13, poc 0.20.0): done

Proposed chunks 2 and 3 were done as one: the parser's actions need
the objects, and the output needs both before any picture can be
compared.

- **What it is.** `src/PicParse.Mod` (`picy.y`'s actions, driven by
  `src/PicTables.Mod` through RoffLalr), `src/PicObj.Mod` (objects,
  places, corners, blocks, `sprintf`, `misc.c`), `src/PicGen.Mod`
  (the generators: boxes, circles and ellipses, arcs, lines, arrows,
  splines, moves, text, blocks), `src/PicPrint.Mod` (`print.c` and
  `pltroff.c`), `src/PicMath.Mod` (the functions, with glibc's
  `errno` and `random()`, #3a), `src/PicSym.Mod` and `src/PicFor.Mod`
  completed, `src/PicMain.Mod` (`main`, its options and `getdata`'s
  drawing), and the command, `src/pic.Mod`.
- **Compared.** The corpus's two pic runs (upstream's `test/pic` and
  grap's output in `test/grap`) are the same as the reference's
  (`make compare`: 397 of 408, the other eleven agreed), and so are
  upstream's `pic.1` and groff's `webpage.ms`, `mixed_pickles.roff`
  and `slide-demo.mom` (only argv[0] differs in their errors). On
  groff's `pic.ms` the reference dies at about line 1282 (a picture
  given up inside a `[` leaves its names behind); poroff's output is
  the same up to there, and poroff's goes through the whole of it
  (gpic's extensions are errors, the picture given up, #1b). With
  `-d` the only differences are the process id and whatpos's object
  number, which the C prints as an address.
- **Cases.** 33 in `test/cases/pic`, 16 made with the reference; the
  17 `.differs` are the warnings (chunk 1's #7b), the context (chunk
  1's #1b), the memory bugs below, and this chunk's choices (above,
  "Phase 11.1, chunk 2's choices"): `giveup`, `giveupatpe`, `syntax`,
  `aborted` (#1b, #8b), `blockends` (#2c), `dashshort` (#3b),
  `warnings` (#4b), `psfile` (#5b), `sprintfconv` (#6b), `arczero`
  (#7a). `tools/mkpiclexdump`'s oracle makes #1b and #5b too.
- **The reference's bugs fixed** (decision 11, in
  `docs/user/differences.md`, "pic"): a place that is no place (an
  undefined name, `last circle` with none, `A: copy ...`) read
  through a null pointer, now the place 0,0; a block's names left by a
  picture given up inside it, read after reset freed them, now
  forgotten; `sprintf`'s missing arguments, which read what an
  earlier `sprintf` left, now 0, and more than 100 dropped; a line of
  more than 500 pieces; a block nested 20 deep; a text's `ljust` with no
  string before it; a missing `.PE` string; a `.PS <` file that won't open read
  through a null pointer; a file copied `thru` that ends inside a line
  (chunk 1's last fix, tested here, `thrunoeol`); an arc of radius 0
  whose ends are the same, which the reference loops on forever
  (poroff draws it, as gpic does); a double out of an int's range,
  and a remainder by -1, as x86-64 gives them.
- **Found.** `PicMath.Random` cut the 32-bit result to 16 bits (a
  `SHORT` too many under `-OC`), and `PicInput.Start` took the process
  id through a `SHORT`, which made it negative; both fixed before any
  comparison. `-d`'s "deltx = ..." line is in `tools/mkpiclexdump`'s
  oracle again (chunk 1 left it out), and `test/PicDump.Mod` sets
  `main`'s defaults, which it reads.
- **Found on the hosts.** pic imports `UnixErrors.ERANGE`, which
  pounix gained at a4002a6, so pounix a4002a6 was installed on the
  five x86 hosts and Debian arm64 (2026-12-13). On i386
  `places` and `scale` drew a box's side from its other end: the
  x87 kept `YConv`'s result at 80 bits, so `Cont`'s `dv` against the
  stored `vpos` was not 0. `PicPrint`'s conversions now round to
  double (`RoffReals.Double`), as the C's double variables do.
- After the choices (2026-12-13, Fedora): `make test` passes, `make
  valgrind VGTOOLS=pic` is clean on the 33 cases, and `make compare`
  gives 397 of 408, the other eleven agreed. The tests pass on the
  five x86 BSD hosts and Debian arm64 (2026-12-13; the amd64 ones
  and Debian arm64 before the rounding, which changes nothing there).
- **Hosts (2026-12-14).** At the end of Phase 11, pounix a4002a6
  was installed on FreeBSD arm64 (from a `git archive`, after its own
  `gmake test` passed there), and `gmake test` passes on all six BSD
  hosts (830 tests each; no FAIL, no failed assertion). The first
  run found two nroff cases of Phase 9.2, `corpus-lists` and
  `corpus-grid-tables`, that printed the day's date in ms's footer
  and so passed only on 2026-12-13; their input now sets `DY` and
  `CF` to that date (`.ND` would not do: with a date it removes
  `CF`, and `IZ` copied `DY` into `CF` when ms was loaded). The
  reference nroff gives their expected output from the changed
  input. Chunk 2 is done, and with it Phase 11.1, Phases 11.2 and
  11.3 (below) and Phase 11, pic.

### Phase 11.2: The grammar and objects

- `picy.y` and the object generators (box, circle, ellipse, arc, line,
  arrow, spline, move, text, blocks), positions and corners.
- **Done in Phase 11.1 (2026-12-13).** Phase 11.1's chunk 2 took
  this phase's work. Nothing is left for it.

### Phase 11.3: Output

- `pltroff.c`: drawing commands for troff, and upstream's `test/pic`.
- **Done in Phase 11.1 (2026-12-13).** Phase 11.1's chunk 2 took
  this phase's work, the corpus's pic runs among it. Nothing is left
  for it.

## Phase 12: grap

### Decisions (2026-12-14)

The survey's choices (Phase 12.1, "Survey"), answered on 2026-12-14:

- **#1b**: the C's `WARNING`s are real warnings ("grap: warning:
  ... near file:line", no context), which let the graph through and
  leave the status 0, as pic's #7b.
- **#2b**: after a syntax error the graph is given up through its
  `.G2`, none of it written, the `.lf` after naming the next line,
  as pic's #1b.
- **#3b**: the exit status is 1 if any graph had an error, as pic's
  #8b.
- **#4b**: a conversion in `sprintf`, `plot`'s format or a tick's
  format other than `%e`, `%f`, `%g` (and capitals) or `%%` is
  copied as written, the first in each format warned of, as pic's
  #6b.
- **#5a**: `-d`'s trace is ported, its crash fixed and the graph
  written to standard output, not `grap.temp`, as pic's #6a.
- **#6a**: grap's output is flushed before `sh` runs its command, as
  poroff's pic does.
- **#8b**: case tests for each statement, `grap.1`'s commented-out
  example graph, and the examples of Ted Faber's grap (BSD licence)
  that use none of its extensions.
- **#7b**: a `for` loop goes the way its first step goes, and stops
  once the variable is past the limit by more than 0.001 of that
  step, as pic's #7b (Phase 11's decisions), made in pic first. The
  C's test, the same as pic's, never ran a loop counting down and
  lost a negative limit's last pass.

### Phase 12.1: The grammar

- `grapl.l` and `grap.y`: frames, coordinates, ticks, labels, `plot`,
  `draw`, `iterate`, macros, `copy` with data files.

#### Survey (2026-12-14, Fedora, flex 2.6.4, bison 3.8.2)

- **What grap is in the C.** `grap/` (Lucent Public License 1.02):
  `grap.y` (410 lines), `grapl.l` (240), `grap.h`, `main.c` (the
  command, the built-in variables, `getdata`), `input.c` (the input
  stack, `define`, `copy`, `thru`, `sh`, errors: nearly pic's),
  `misc.c`, `for.c`, `coord.c`, `frame.c`, `label.c`, `plot.c`,
  `ticks.c` and `print.c` (the output); 3327 lines, and
  `grap.defines` (26 lines: `bullet`, `plus`, `box`, `star`, `dot`,
  `times`, `htick`, `vtick`, `square`, `delta`), installed in
  `ucblib`, not `ucblib/doctools`.
- **What it does.** `getdata` copies text up to `.G1 [width]`, which
  becomes `.PS width`, `scale = 1` and a `.lf`; the graph's
  statements are parsed and its pic is written to a temporary file
  (`/var/tmp/grapXXXXXX`, made at start even with no graphs); at
  `.G2`, `print` writes the coordinate systems' `define`s to the
  output and copies the temporary file after them. Each run begins
  with `define pid /<pid>/` and `copy "<LIBDIR>/grap.defines"`
  pushed (not with `-l`). Options: `-d` (trace), `-l` (no
  `grap.defines`), `-S` (no `sh`), `-U` (ignored).
- **flex's tables.** The default compressed tables: `yy_accept`
  (301), `yy_ec` (256), `yy_meta` (49), `yy_base` and `yy_def`
  (312), `yy_nxt` and `yy_chk` (537); 98 rule cases; start
  conditions `A`, `str`, `def`, `thru`, `sh`; `^` rules (`^Endfor\n`,
  `^"."`, so `yy_at_bol`); no `REJECT` or `yymore`, `nounput`.
  `YY_INPUT` is `xxinput`, and a NUL ends the input as end of file
  does. RoffFlex, made for pic, runs it as it is.
- **bison's tables.** `bison -y grap.y`: 416 states, 47 shift/reduce
  conflicts settled by shifting. RoffLalr runs them as it runs eqn's
  and pic's.
- **Floating point.** Everything is `double` (one `float`, a
  constant 1.0, in `ticks.c`); the output is `%g` and `%.2f`; `log`,
  `exp`, `sqrt` and `pow` come from libm, with `errno` checked
  (`errcheck`: "log argument out of domain", "result out of range",
  so pounix's `UnixErrors.ERANGE` again); `%` and `int()` go through
  `(long)`. `rand()` is `(double)random()/RAND_MAX`, never seeded:
  PicMath's glibc `random()` from seed 1. grap counts as
  floating-point code for the hosts: the five x86 hosts and Debian arm64.
- **The reference's memory bugs** (decision 11): `getarg` and
  `do_thru` copy an argument into `argval[1000]` unchecked; `copy`
  pushes `infile[10]` unchecked; `sprntf` with six or more
  arguments formats an uninitialized buffer; `-d` crashes at once
  (`pushsrc`'s trace prints the file name string as an `Infile`),
  and would `fclose(stdout)` in `print`, since `-d` writes the graph
  to `grap.temp` and then to standard output; a fatal error leaves
  its temporary file behind. poroff keeps the graph in memory, so
  it makes no temporary file.
- **Behaviours to settle** (checked on the reference, the choices
  below):
  - `WARNING` calls `yyerror`, so every warning ("division by 0",
    "mod division by 0", errcheck's two, "newline in string",
    "string too long", "too many numbers", "%s used as variable and
    definition", "graph name %s must be capitalized", "no name on
    graph statement", "-S inhibited execution of shell command",
    "too many expressions in sprintf") gives the graph up, as pic's
    did before its #7b: `a = 1/0` gives "division by 0 near
    in.g:5", the graph is dropped, and `fgets` eats the rest of the
    line after the error (the next line, here).
  - After a syntax error ("syntax error near file:line", " context
    is", ">>> <<<"), `eprint` reads the rest of the line with
    `fgets` and pushes back `\n.G2\n`, so the rest of the graph is
    written out as text, as pic's was before its #1b. The status
    stays 0 (pic's #8b).
  - A fatal error (`copy "nosuch"`: "can't open file nosuch???: No
    such file or directory\n near in.g:3", `perror`'s form) exits 1
    with `.PS` written and no `.PE`.
  - `sprintf`, `plot`'s format and a tick's format (`ticks ... "%d"`)
    hand doubles to the user's conversion: `%d` prints garbage.
  - `sh`'s output comes before grap's own (unflushed) output when
    standard output is a pipe or a file; pic's port flushes first.
  - `for` with a negative step never runs (`nextfor` compares
    `> SLOP * to`, the C's "BUG: this should depend on op and
    direction"), as in pic, whose port keeps it.
- **The corpus is thin.** `test/corpus.txt` has upstream's
  `test/grap/grap.roff` (two graphs, `copy` of `data/ttrev.data`
  and `data/rawgrades`) and `test/pic/pic.roff` (whose only graph is
  commented out), each through `grap`, `pic`, `troff` and `dpost`.
  `grap.1`'s example graph is commented out (it is plan9's
  `grap.1`'s). plan9port's grap (`/usr/local/plan9/bin/grap`, the
  same program, older) is on Fedora; no BSD host has a grap, and
  nothing under `/usr/share/doc` has a `.G1`.

#### Chunks (proposed)

1. `tools/mkgraplex` (flex's tables into `src/GrapLexTables.Mod`),
   `tools/mkgraptables` (bison's into `src/GrapTables.Mod`), the
   lexer's actions (`src/GrapLex.Mod`) and the input
   (`src/GrapInput.Mod`, `input.c`, sharing what it can with
   PicInput), with `getdata`; checked token by token against
   upstream's lexer and input through a dump oracle
   (`tools/graplexdump.c`, `tools/mkgraplexdump`), as pic's were.
2. The rest: the grammar's actions, coordinates, frames, labels,
   ticks and grids, `plot`, `draw`, `next`, `for`, `if`, `sh`, the
   functions, and `print`, the graph kept in memory; `grap.defines`
   in `data`; `src/grap.Mod`. Case tests in `test/cases/grap`, the
   corpus's grap runs in `make compare`, valgrind, and the hosts
   (the five x86 and Debian arm64, then the six at the phase's end).

#### Chunk 1: the lexer and the input (2026-12-14, Fedora, poc 0.20.0)

In progress: the code and its tests are written and pass on Fedora;
the user made its four choices on 2026-12-14 (below).

- The choices (2026-12-14):
  - #1b: an error's context prints the last word read between `>>>`
    and `<<<`, as pic's does (the C's loop for it began where the
    line's loop stopped, so printed none).
  - #2b: a `sh` command is given to `sh -c` as written, as pic's is.
    The C writes each single quote `'\''` "to protect interior
    quotes": plan9's grap, which heirloom's comes from, wrapped the
    command in `rc -c '...'`; heirloom's dropped the wrapper and kept
    the quoting, which broke a command with a quote in it (and its
    message, sh's own, differed from system to system).
  - #3b: the context prints every byte, as pic's does (the C printed
    only those `isprint` passed).
  - #4b: `perror`'s line follows only "can't open file", as pic's #5b
    (the C printed it whenever `errno` was set: by `grap.defines` not
    opening, or by a function out of range). Its test comes with
    chunk 2, since `copy` opens its file from the parser.

- `tools/mkgraplex` makes flex's tables for `grapl.l`
  (`src/GrapLexTables.Mod`), run by RoffFlex as pic's are;
  `tools/mkgraptables` makes bison's for `grap.y`
  (`src/GrapTables.Mod`). `src/GrapLex.Mod` is the rules' actions,
  `src/GrapInput.Mod` is `input.c` (the sources, pushback, `define`,
  arguments, `thru`, `sh`, the messages), `src/GrapFor.Mod` is
  `for.c`, `src/GrapSym.Mod` the symbol table, `src/GrapOut.Mod` the
  graph's output kept in memory (no temporary file), and
  `src/GrapMain.Mod` is `main.c`'s command and `getdata`, with
  `grap.defines` in `data` (installed with the rest, read through
  `RoffData.grapDefs`).
- `tools/graplexdump.c` and `tools/mkgraplexdump` are the oracle:
  upstream's grap with `yyparse` replaced by a loop printing each
  token and its value, built with ASan, its sources patched with
  decision 11's fixes, the choices #1b, #2b, #3b and #6a, and this
  chunk's #1b, #3b and #4b, and with pic's lexer choices #2b, #3b and
  #4b, as grap's port makes them.
  `test/GrapDump.Mod` prints the same through GrapLex, and
  `test/GrapLexDumpTest` runs the 21 scenarios of
  `test/grap/lex/scenarios` (19 documents, with `-S`, `-d`, `-l`,
  `-U` and an unknown option) against the oracle's output: it matches
  byte for byte, standard output and standard error. `GrapLexFixTest`
  (`test/grap/fix`) has the five documents the C crashes on or bounds
  (`Endfor` with no loop, pushback and argument stack overflow, 105
  arguments, a 1200-byte `sh` command), its expected output poroff's,
  checked by hand against the reference up to its failure.
- `make test` passes on Fedora (831 ok), and both dump tests, children
  included, are clean under valgrind 3.27.1. The hosts wait for chunk
  2, which brings grap's floating point.
- Found on the way: `dot(ted)` and `dash(ed)` in `grapl.l` lack a
  `?`, so only `dotted` and `dashed` are keywords, and `dot` is
  `grap.defines`' macro; kept, as the C has it. A definition's
  delimiter other than `{` is closed by the same character, so
  `define m (a)` runs to the next `(`; kept.
- The differences are in `docs/user/differences.md`, "grap".

#### Chunk 2: the rest of grap (2026-12-14, Fedora, poc 0.20.0)

Done (2026-12-14): the code and its cases pass on Fedora, and the tests
pass on the five x86 BSD hosts (before the grid's #1b, which is pure
Oberon, checked on Fedora) and FreeBSD arm64 (after it), standing in for
Debian arm64, which was out of reach.

- The choices (2026-12-14):
  - #1b: the lines `do_first` pushes (`copy` of `grap.defines`, the
    file, `define pid`) are kept out of the error ring until a
    character of the input file is read, so an error's context no
    longer depends on the install path's length or the pid's digits
    (the C's context was cut where the ring wrapped). The oracle
    (`tools/mkgraplexdump`) is patched the same way, and
    `GrapLexDumpTest`'s `ctx` shows it.
  - The user asked how groff handles four of grap's oddities; groff
    has no grap of its own, so Ted Faber's grap's source (the grap
    used with groff) was read. Setting the variable `ticklen` does
    nothing in either, so it is kept. For the others:
  - #2b: `ticks at ...` with no side named before the list is a
    syntax error, as in Faber's grammar (the C wrote only the
    `Ticks_gg:` header, and `ticks at 1, 2 left` turned the left
    side's own ticks off). Test `ticksnoside`.
  - #3b: the frame's size is set back at a `graph` statement that
    follows a graph written, as Faber's grap starts a new frame there
    (the C set it back only at `.G1`). Test `frameht`.
  - #4b: a `ticks` or `grid` iterator that never reaches its limit
    (starting past it, which the C passed over in silence, or with a
    step that doesn't bring it nearer, where the C stopped at 200
    ticks) warns and draws nothing. Test `tickreach`.
  - #1b (asked after #2b): `grid`'s list with no side named before
    it is a syntax error too (the C wrote an empty `Grid_gg:`
    header); `grid` with no side and no list still writes nothing.
    Test `gridnoside`.

- The modules: `src/GrapParse.Mod` (the grammar's actions, `grap.y`'s
  tables through RoffLalr), `src/GrapAttr.Mod` (`misc.c`'s
  attributes, `sprntf`, `label.c`, `coord.c`), `src/GrapPlot.Mod`
  (`plot.c`, `frame.c`), `src/GrapTicks.Mod` (`ticks.c`),
  `src/GrapPrint.Mod` (`print.c`, the graph written from memory),
  `src/GrapMath.Mod` (the functions, `errcheck`, the `long`
  conversions), and `src/grap.Mod`, the command. pic's `random()` and
  its format conversions moved out of PicMath into
  `src/RoffRandom.Mod` and `src/RoffSprintf.Mod`, which both use; pic's
  cases are unchanged.
- `tools/normalize` makes the `.lf` naming `grap.defines`
  `@LIB@/grap.defines`.
- 64 cases in `test/cases/grap`: one or more for each statement,
  `grap.1`'s commented-out example (`manpage`), and 35 of Ted Faber's
  example graphs (`faber-*`, with their data files, his licence in
  `FABER-COPYRIGHT`, the source in `README`), all made by the
  reference; and 15 `.differs` cases (`divzero`, `lowername`,
  `syntax`, `nocopy`, `format`, `loops`, `sh`, `shsafe`, `shunsafe`,
  `manynums`, `longname`, `ticksnoside`, `gridnoside`, `frameht`,
  `tickreach`),
  poroff's output, checked by hand against
  the reference's. The other 19 of Faber's graphs use his extensions:
  they are syntax errors to the reference too, and differ only by
  #1b, #2b and #3b (five checked).
- `make compare`: the corpus's two grap runs are the same as the
  reference's. valgrind is clean on the 64 cases' runs (3.27.1).
- Kept as the C has it (checked on the reference, the same in
  poroff): the variable `ticklen` does nothing, since `endstat`
  resets it to 0.1.
- The reference's memory bugs fixed (decision 11): numbers past the
  200th on a line, `sprintf` with six or more expressions, a graph's
  name of 50 bytes or more, and `-d`'s `fclose(stdout)` (with #5a);
  `%` and `int()` give x86-64's `long` for a double outside its range,
  and a remainder by -1 is 0. The differences are in
  `docs/user/differences.md`, "grap".

### Phase 12.2: Output

- pic output, checked through poroff's pic and the reference's;
  upstream's `test/grap`.
- **Done (2026-12-14, poc 0.20.0).** Upstream's `test/grap` and
  `test/pic` went through grap, pic, eqn, troff and dpost in the
  corpus from Phase 12.1, chunk 2. This phase adds the 46 grap cases
  the reference made (all but the `.differs` ones and `nofile`) to
  `test/corpus.txt`, each through `| pic`, `| pic | troff` and
  `| pic | troff | dpost`: 138 runs, every stage before the last the
  reference's. All are the same as the reference's but one,
  `grap faber-20.in | pic`, whose dashed lines between close points
  close their `.el` (pic's agreed #3b, 2026-12-13); its troff and
  dpost runs are the same. `make compare` gives 542 of 554, the other
  twelve agreed. PicPrint's first comment listed the unclosed `.el`
  as kept; it now lists it as the user's change.
  At the phase's end the tests pass on the six BSD hosts (2026-12-14,
  FreeBSD arm64 standing in for Debian arm64). **Phase 12 is done.**

## Phase 13: refer

### Phase 13.1: refer

- Citations, the reference database, `-e`, `-s`, `-l` and the other
  options, through upstream's `test/refer` cases.

#### Survey (2026-12-14, Fedora)

- **What refer is in the C.** `refer/` (AT&T, the Regents' BSD
  licence and Sun's notices, through OpenSolaris; decision 1 keeps
  them): 38 files, 5781 lines. refer itself is `refer0`–`refer8.c`
  and `refer..c` (citations, signals, the references' strings,
  `-e`'s collected list, sorting); `glue1`–`glue5.c` are hunt's
  search called in-process (`huntmain`, `corout`, `callhunt`),
  with `glue5.c` an Aho–Corasick fgrep run in-process too;
  `hunt2`–`hunt9.c` the index's search (`getq`, `doquery`,
  `baddrop`, `findline`, `makefgrep`); `deliv2.c` (`hash`, `err`);
  `mkey3.c` (`common`). The companions (Phase 13.2): `mkey1`–`3.c`,
  `inv1`–`6.c`, `hunt1.c`, `lookbib.c`, `sortbib.c`, `addbib.c`, and
  the scripts `indxbib.sh`, `roffbib.sh`, `papers/runinv.sh`.
  No floating point but `tick.c`'s timing, used only in tracing:
  refer is not floating-point code for the hosts, but it talks to
  the system (files, `system`, `/tmp`), so its chunks run on the
  five x86 hosts.
- **What it does.** Text is copied; a `.[` ... `.]` is a citation:
  its words are lowercased, those under three letters and digits (or
  in `REFDIR/eign`, which upstream never installs, so none) blanked,
  numbers kept only as four digits beginning `19`. Each database in
  turn (`-p file`, up to 20, then `REFER`, then `REFDIR/papers/Ind`
  unless `-n`) is searched until one gives a hit. No hit gives "No
  such paper: ..." on standard error and nothing in the text; more
  than one gives "Too many hits: ..." with each hit's `%T`, and the
  first is used. The citation's signal (`\*([.1\*(.]`) is joined to
  the line before; the reference becomes `.]-`, `.ds [X`, `.as [A`
  for each further author, `.nr [P`, `.nr [T`, `.nr [A`, `.nr [O`,
  and `.][ N type`. `-e` holds the references to a `$LIST$`
  citation (or the end) between `.]<` and `.]>`; `-s[keys]` sorts
  them (through `sort -f` run by `system`) and condenses adjacent
  signals to ranges; `-l`, `-k`, `-a`, `-b`, `-c`, `-f`, `-B`, `-S`,
  `-P` change signals, names and fields. Every option runs on the
  reference (checked on a three-citation document: each gives its
  own output, status 0).
- **Two kinds of database.** An inverted index (`db.ia`, `.ib`,
  `.ic`, made by `indxbib`) is searched by hash, its hits checked
  against the text (`baddrop`, through the in-process fgrep). A
  plain file is searched through `db.ig`, a key list (`file:offset,
  length\tkeys`) made by running `REFDIR/mkey 'db' > 'db.ig'`
  through `system` when there is none or the database is newer: the
  `.ig` is written beside the database (upstream's tests `rm *.ig`
  after), and a directory refer can't write gives "sh: ...: Permission
  denied" and "Error: Can't read fgrep index db.ig", status 1.
- **The index's format is the machine's.** `.ia` is an `int` count
  of hash slots, an `int` flag (always 1, long), the slots'
  `long` offsets into `.ib` and their `int` counts; `.ib` is lists
  of `long` record numbers, each ended by -1 (read by `getw` when
  short, `getl` when long); `.ic` the key list's lines. `long` is 8
  bytes on the 64-bit hosts and 4 on the i386 ones, in the
  machine's byte order (all little-endian here): Fedora's
  `papers/Ind.ia` is 11972 bytes, 8 + 997 × 8 + 997 × 4. `hash`
  reads plain `char`s, signed on x86 and unsigned on arm64, but keys
  are only ASCII letters and digits (`isalpha` under `C.UTF-8`), so
  the hash is the same on every host.
- **Temporary files.** refer uses `/tmp/rj<pid>a` (`-e`'s list),
  `b` (sorting), `c` (a hidden group of adjacent citations) and
  `g` (fgrep's output, standard input and output redirected to it);
  `inv` uses `junk<pid>i`, `j`, `k` in the current directory, with
  `sort` and `mv` through `system`. poroff keeps all of it in
  memory, so it makes none.
- **The reference's memory bugs** (decision 11): `append` reads
  before an empty buffer; `putref` reads `tvec[i+1][1]` past the
  last field; `mycpy` and `grepcall`'s `strcat` into `out` are
  unbounded; `recopy1`'s `newr[250]` is unchecked, and `condense`'s
  `char wt[4]` cuts signals of 1000 and more to three digits;
  `input` reads with `fgets(s, 1000, in)` whatever its buffer;
  `huntmain`'s `oldname[30]`; `-p`'s count is checked one late;
  `inv -p` closes its pipe twice (`fclose`, then `pclose`); the
  shell commands quote file names with `'%s'`, so a name with a
  quote breaks them.
- **Behaviours to settle** (checked on the reference, the choices
  below):
  - **A second citation looked up in an inverted index kills
    refer.** `getq`, written for the hunt command, sets a static
    `eof` after its first query from a string and never clears it,
    so the second lookup has no words; `baddrop` then calls fgrep
    with none, which writes "bad fgrep call" and exits 2 from
    inside refer, output lost. It happens with `-p Ind`, `REFER`
    and the default `papers/Ind` alike (a document citing
    `kernighan cherry` and then `ritchie thompson bstj 1978`); a
    plain database (the `.ig` path) is not affected. FreeBSD amd64's
    package (191015) gives the same; NetBSD amd64's (160308) stops sooner,
    with "Error: abuff not big enough 54", since its default
    index's path is longer than `callhunt`'s 100 characters.
  - **Adjacent citations leak a BEL.** Signals of citations with
    nothing between them are joined with `AFLAG` (007) for `-s` to
    sort and condense; without `-s` (plain or `-e`) the 007 is
    written: `x\*([.1^G2^G3\*(.]`. troff takes 007 as its leader
    character. With `-l` they are joined with `,\|`, and `-s`
    condenses them (`1-3`, `2,\|5,\|9`).
  - **A group of adjacent citations ended by a miss, or by
    `$LIST$`, is lost.** Each citation followed by another `.[`
    hides the output after it in `/tmp/rj<pid>c` until the group's
    last one writes the signal. If that last one has no hit (or is
    `$LIST$`), the group's signal and its references are never
    written, and the file is left in `/tmp`.
  - Paths: `callhunt` refuses a database path longer than 100
    characters ("Error: abuff not big enough"), the limit NetBSD amd64
    shows.
  - `sortbib` runs `sort +4f +0n +1n ...`, the old key syntax GNU
    sort no longer takes: on Fedora it writes "sort: cannot read:
    +4f: No such file or directory" and the records unsorted,
    status 0 (Phase 13.2).
- **Upstream's tests.** `test/refer/32` (`printf '.[\nopenbsd\n.]\n'
  | refer -p bib`) fails at 2e9b0c6: commit 5b30ae9 (2021,
  "Synchronise editor modelines") put a `.\" -*- nroff -*-` line at
  the top of `bib` and changed `out` by hand, wrongly; the
  reference makes the comment a field, `.ds [\" -*- nroff -*- vim:
  ft=nroff`, after `.]-`. poroff's case takes the reference's
  output. `test/refer/ab` (`refer -p ab.bib ab.ms | nroff -Tlocale
  -ms`) gives upstream's `out`.
- **The corpus.** Upstream's two tests, and documents citing
  `papers/Rv7man` and `Rbstjissue` (the installed `papers/Ind` and
  indexes made by the reference's `indxbib`) with each option; the
  manuals' refer pages already go through tbl and eqn. `tmac/bib`,
  for `roffbib`, is still `data/doctools/tmac/bib.in`, its
  `@MACDIR@` not filled in (Phase 13.2). (Phase 13.2, chunk 3: it was
  already filled in and installed by Phase 7.8's `installdata`.)

- **The user's choices (2026-12-14):** #1b, each citation's query
  read afresh, so every lookup in an index works; #2b, adjacent
  citations' signals joined with `,\|` without `-s` (as `-l` and
  `-s` join them); #3b, a group of adjacent citations ended by a miss
  or by `$LIST$` written as if the miss or `$LIST$` were not in it;
  #4b, database paths of any length; #5a, the inverted index read and
  written in the machine's format, as the C's, so the two tools'
  indexes serve each other on the same host; #6b, sorting, keys and
  the index made in-process, sorting as `sort -f` does (so
  `sortbib` sorts on Fedora, where the reference doesn't: a listed
  difference); #7b, a plain database's key list made in memory each
  run, no `.ig` written.

#### Chunks (proposed)

1. The search: reading the databases and key lists (`mkey`'s keys,
   made in memory for a plain database), the inverted index in the
   machine's format (`.ia`, `.ib`, `.ic`), `doquery`, `baddrop`
   (fgrep's matching), `findline`, "Warning: index predates file";
   checked against upstream's `hunt` command on `papers` and test
   databases.
2. refer: citations, signals, references, `-e`, `-s`, `-l` and the
   other options, `REFER`, the messages; `src/refer.Mod`. Case tests
   in `test/cases/refer`, upstream's tests and the corpus's refer runs
   in `make compare`, valgrind, and the five x86 hosts (then the six
   at Phase 13's end).

#### Chunk 1: the search (2026-12-14, Fedora, poc 0.20.0)

- **The modules.** `src/RefText.Mod` (byte buffers, the machine's
  `int` and `long`, files read whole), `src/RefKeys.Mod` (`mkey`'s
  keys: `mkey1`–`3.c`), `src/RefInv.Mod` (the inverted index,
  `inv1`–`6.c`: `.ia`, `.ib`, `.ic` made in memory, sorted
  in-process, #6b), `src/RefFgrep.Mod` (`glue5.c`'s Aho–Corasick
  fgrep, run on a buffer, no files) and `src/RefHunt.Mod` (`glue1`–
  `4.c` and `hunt2`–`9.c`: `huntmain`'s look-up, `getq`, `doquery`,
  `baddrop`, `findline`, `makefgrep`, `grepcall`, the index cache,
  "Warning: index predates file"). A plain database's keys are made
  in memory each look-up, the index date then (#7b); `Reset` puts
  every static back, so each citation's query is read afresh (#1b).
- **The tests.** `test/RefIndexTest` runs `mkey`'s and `inv`'s
  options (`test/refer/keys`) over upstream's `papers/Rv7man` and
  `Rbstjissue` (`test/refer`), and matches the reference's keys,
  counts, `.ic` and `inv -d`'s `.id` (`tools/mkrefindex`, 869
  lines). `test/RefSearchTest` builds the index with `nhash` 997 as
  `runinv.sh` does and runs 25 searches (`test/refer/searches`: `-F`,
  `-T`, `-C`, `-a`, `-g`, a plain database) against the reference's
  `hunt` (`tools/mkrefsearch`, 1070 lines). Both pass and are clean
  under valgrind on Fedora, `make test` passes on the five x86 BSD
  hosts (2026-12-14, before the choices below), and the index's `.ia`/`.ib` were checked
  against the reference's by hand (nhash 256 and 997, a database in a
  subdirectory, an absolute path, a stale file with `-g`).
- **Findings in the reference's `hunt`** (the command only; refer
  doesn't reach them, kept for Phase 13.2): its 100-byte `tgbuff`
  overflows when a plain database gives more than four hits (a memory
  bug, decision 11: the test keeps to four); after grepping a stale
  file without `-g` its `result` writes into `tgbuff`, not standard
  output; `doquery`'s `-C` level compares with `prevdrop`, not
  `prevcoord`; a hit's line is written with a `/` before it when
  `usedir` is empty, and a blank line after each.
- **The user's choices (2026-12-14), chunk 1**, made in RefFgrep and
  RefHunt and tested in `test/refer/differs` (poroff's output, checked
  by hand, `test/refer/differs.out`, which `tools/mkrefsearch` puts
  after hunt's):
  - #1b: a query's words made distinct. The reference's index search
    finds nothing for `kernighan kernighan cherry` or `lesk lesk`,
    since it asks fgrep for three (or two) words and fgrep counts the
    repeated one once; poroff finds what `kernighan cherry` and `lesk`
    find. (A word that is only the start of a key, `kern`, is no key,
    so an index finds nothing for it, in both.)
  - #2b: fgrep's check matching exactly, by plain search: the C's
    machine reads the byte that ended a word again from the node it
    reached and makes incomplete fail links, so in a plain database
    `les lesk` and `lyc lycklama` find nothing where `lesk les` finds
    three records; poroff finds them.
  - #3b: no fixed buffers (the C aborts on a query over 250 bytes or
    a record of 1000 bytes or more, and cuts `.ic` lines at 99 bytes):
    already so under the survey's #4b.
  - #5b: the database kept from search to search known by its whole
    name; the C compares `oldname`, the name without its directory cut
    to 29 bytes (`glue1.c`), so `-p refer/Ind -p other/Ind` searches
    `refer/Ind`'s index twice.
  - #6b: a stale file (newer than the index) judged by the index's own
    date at every search. `makefgrep` sets `indexdate` to the `.ig`'s
    time, or now, after making a stale file's keys, and refer sets
    `keepold`, so later citations searched in the kept index take the
    stale file's old places as good: with the C's reset put back, a
    second search for `kernighan cherry` gave `/Rv7man:167,279` in a
    file with three lines put before it (checked by hand, 2026-12-14;
    pounix can't set a file's time, so there's no unit test).
  - #7b: a query word beginning with `-` a word; `grepcall` gives the
    words to fgrep, which takes the leading ones beginning with `-` as
    its options (`-v lesk` and `lesk -v` find one record on the
    reference); poroff never parses them, and finds none, no key
    holding a `-`.
  - #4, a blank `.ic` line: the user chose #4a, to read standard
    input as the C does, then, shown what that does, #8c instead, no
    record (2026-12-14). On the reference, a blank line read the
    document on standard input as the record (from its start if a
    file, the bytes after the citation if a pipe), an empty reference
    if it holds the query's words; the next record's `findline` then
    `freopen`s that same `FILE` on its file, so refer read `Rv7man`
    as the rest of the document, losing it (status 0), and once
    aborted on `refer2.c:151`'s `nf < NFLD` (checked with a
    hand-edited `.ic`). A name empty before `:offset,length` opens
    `""` and gives no record. poroff gives no record for both.
- `make test` passes on Fedora with these, and RefSearchTest is clean
  under valgrind (2026-12-14).

#### Chunk 2: refer (2026-12-14, Fedora, poc 0.20.0)

- **The module.** `src/refer.Mod` (`refer0`–`8.c`, `refer..c`,
  `glue1.c`'s `huntmain` through RefHunt's new `Deliver`, and
  `deliv2.c`): citations, signals and their joining (#2b of the
  survey), the references' strings, `-e`'s list and `$LIST$`, `-s`'s
  sorting (in-process, as `sort -f`) and condensing, `-l`, `-k`,
  `-a`, `-b`, `-c`, `-f`, `-B`, `-S`, `-P`, `-n`, `-p`, `REFER` and
  the messages, with no temporary files: the C's `/tmp/rj<pid>`
  files are buffers. A group of adjacent citations ended by a miss
  or `$LIST$` is written as if those weren't in it (the survey's
  #3b).
- **Found in the reference while testing:**
  - `-B -s` on an empty record gives `.\"(null)` and a NUL byte, so
    `sort` and what reads the list after stop there (decision 11:
    poroff gives the record an empty label and keeps the list;
    `bib-empty-s`).
  - A `-e` citation after `$LIST$` segfaults (#3a below).
  - A citation after `$LIST$` repeating one listed before got, in
    poroff's first draft, the old number and no reference; the
    duplicate check now looks only at the list being made.
- **The user's choices (2026-12-14), chunk 2**, all tested in
  `.differs` cases (poroff's output, checked by hand):
  - #1a: a plain database's record delivered whole. The C cuts it at
    512 bytes (`refer2.c` delivers it through `corout` with `QLEN`): Brooks's *Mythical Man-Month* in
    `Rv7man` loses its last three quotations (`long-record`).
  - #2a: with several hits in a plain database, after "Too many
    hits", the first hit is delivered, as the index search delivers
    it; the C delivers the database file's first 512 bytes, the wrong
    paper (`aho johnson lr parsing` gave Deutsch's online editor), and
    the list's numbers and duplicates go wrong after
    (`many-hits`, `many-hits-e`).
  - #3a: with `-e`, a citation after `$LIST$` starts a new list,
    numbered on from the last, written at the next `$LIST$` or the
    end; one repeating a reference listed before is listed again
    (`after-list`, `after-list-s`).
  - #4a: a citation with no text line before it (at the top of the
    file, or after a `$LIST$`) has its signal on a line of its own,
    `\*([.1\*(.]`; the C drops it. Upstream's `test/refer/32` shows
    the C's way, so its case is poroff's output now (`first-line`,
    `first-line-nonl`, `upstream-32`).
  - #5a: query words that are years kept from 1000 to 2099, the
    years `mkey` keys; the C keeps only `19xx`, so `kernighan 2005`
    found Kernighan's 1975 paper (`years`).
  - #6a: a query whose words are all blanked (`x`) gives "No such
    paper" and goes on; the C calls fgrep with none, "bad fgrep
    call", exit 2, output lost. A query of blanks only is a citation
    with no query, written as a reference of its fields alone, as the
    C writes an empty one (`no-words`).
  - #7a: `-p` as the last argument gives "Error: -p needs a
    database", status 1; the C reads past `argv` (`no-db`).
- **The tests.** 90 cases in `test/cases/refer`: every option and
  most pairs on `test.bib` and `Rv7man`, duplicates, brackets,
  fields, `-B` with `-b`, `-a`, `-c`, `-e`, `-s`, `-l`, standard
  input, `REFER`, a missing file, upstream's two tests; 74 made by
  the reference (`make case`), 16 `.differs`. `tools/reffix` makes
  the reference's 007 between adjacent signals `,\|` (#2b).
  `test/refer/cite.ms`, a document citing `Rv7man` and `Rbstjissue`
  through `-p` with adjacent citations, repeats, a field-only citation
  and `$LIST$`, goes through refer with ten sets of options, and then
  `troff -ms` and `nroff -ms`, in `make compare`, with three
  single-citation runs on an index the reference's `indxbib` makes
  (#1b keeps the reference from a second). The default `papers/Ind`
  waits for Phase 13.2's `indxbib`, so the tests use `-n` or `-p`.
  valgrind is clean on the 90 (`make valgrind VGTOOLS=refer`).
  `make test` passes on Fedora, and `make compare` gives 558 of 571
  the same, the other thirteen agreed (the twelve before, and
  upstream's `test/refer/32` by #4a). The tests pass on the five x86
  BSD hosts (2026-12-14).

### Phase 13.2: The index and the companions

- `indxbib` and the inverted index files (readable by the C tools, and
  the reverse), `hunt`, `lookbib`, `sortbib`, `addbib`, `roffbib`.

#### Survey (2026-12-14, Fedora)

- **What upstream installs.** In `BINDIR`: `refer`, `addbib`,
  `lookbib`, `sortbib` (C) and `indxbib`, `roffbib` (sh scripts,
  `@REFDIR@` and `@BINDIR@` filled in). In `REFDIR`
  (`ucblib/reftools`): `mkey`, `inv`, `hunt`, and `papers/` with
  `Rv7man`, `Rbstjissue`, `runinv` and `Ind.ia`, `.ib`, `.ic`, made at
  build time by `runinv` (`mkey R* | inv -v -h997 -n Xind`, then `mv`).
  The index is in the machine's format (Phase 13.1's #5a), so it must
  be made on each host. poroff's refer looks for
  `lib/poroff/reftools/papers/Ind` (RoffData's `refDir`).
- **indxbib** (`indxbib.sh`): `mkey "$@" | inv "_$1"`, then the three
  files moved to `$1.ia` and so on; the first argument is a database
  too. With no arguments, its usage on standard output, status 0. A
  file it can't read: mkey says "Error: No file X" and stops, so the
  index holds the files before it (none, if it is the first: an empty
  index is written), status 0. inv appends to an existing `_$1`
  index, so in effect each run makes a new one.
- **mkey, inv, hunt as commands.** Chunk 1's RefKeys, RefInv and
  RefHunt are their work; their mains are thin. Not yet ported: inv's
  append (`recopy`, `inv5.c`: an existing index's lists read back,
  "Changing hash value to old N" if `-h` differs, merged; on the
  reference the result is the same files as indexing everything at
  once, `-v`'s count one fewer), `-p` (sort through a pipe), `-i file`
  and `-iu` (input from a file, removed after). hunt reads queries,
  one a line, until end of input, writing each hit's record and a
  blank line. Its `-i`, `-s`, `-o` and `-t` were for refer calling it
  in-process: from the command line `-s`, `-o` and `-t` take an
  argument string as the buffer to write into (and `-s`/`-o` compare
  the next argument's address with 16000 to take a length).
- **lookbib** (`lookbib.c`): one database (`db.ia`, else `db`, else
  `perror` and "Neither index file ... nor reference file ... found",
  status 1); on a terminal asks "Instructions? "; prompts `> ` on
  standard error, ignores lines of under three bytes with the
  newline, lowercases each query and pipes it to `REFDIR/hunt db`
  (`popen`, once a query); "EOT" at the end, status 0. A plain
  database gets its `.ig` written (poroff: none, #7b of 13.1).
- **sortbib** (`sortbib.c`): records parted by blank lines or by
  `.[`; keys from `-sKEYS` (default `AD`, `A+` every author): `%A` as
  surname then given names (a `Jr.,` kept with the surname), `%Q`
  unreversed for `A`, `%D` year then month, `%T` and `%J` without a
  leading article (The, A, An, Le, La, Der, Die, Das, El, Den); a line
  `i offset length : keys` per record in `/tmp/SbibXXXXXX`, sorted by
  `sort +4f +0n +1n`, the records then read back by offset. GNU sort
  refuses `+4f` ("sort: cannot read: +4f"), so on Fedora the reference
  gives the records unsorted, status 0; with `_POSIX2_VERSION=199209`
  in its environment GNU sort takes the old keys, and the reference
  sorts as meant (checked 2026-12-14), which `make case` and the
  corpus can use. Usage on standard output, status 1; more than 16
  databases, or a record over 8 × BUFSIZ bytes, an error (#4b of
  13.1: no limits). Memory bugs: `parse` reads `wd[n-2]` of a `%A`
  line with no words, and copies words unbounded into `BUF/4` bytes.
- **addbib** (`addbib.c`): prompts on standard output for each field
  of a skeleton (or `-p promptfile`'s `prompt<TAB>%key` lines, up to
  50), appending `%key value` lines to the database; `-` goes back a
  field, a trailing `\` continues a field over lines; without `-a`
  an abstract, as `%X`, to end of input; then "Continue?": `q` or `n`
  ends, `e...` or `v...` runs that word as an editor on the database
  (`vi` with `+$`), anything else another record. Bugs:
  - at end of input, "Continue?" reads nothing and keeps the last
    line read, so unless that began with `q` or `n` addbib loops for
    ever, appending newlines to the database (2.4 MB in two seconds
    on Fedora, with and without `-a`);
  - `bibedit` closes the database and reopens it into its own
    variable, so later records are written through the closed `FILE`
    (decision 11);
  - an editor that can't be run leaves the child running as a second
    addbib on the same input;
  - the promptfile's prompt (20 bytes) and key (5) are copied
    unbounded, the 51st entry written before the count is checked,
    and a line of one byte read at `line[-1]` (decision 11).
- **roffbib** (`roffbib.sh`): `-[onsrT]*`, `-q`, `-e`, `-h` passed to
  the formatter, `-x` (`-B"X.ig ]-"`, abstracts dropped), `-m mac`,
  `-Q` (troff, not nroff), `-H header`; then `(echo .ds TL $headr;
  refer -a1 -B"$abstr" files) | nroff flags -mbib`. An unknown flag's
  message goes to standard output, ahead of the bibliography.
  `tmac/bib` is installed (Phase 7.8's `installdata`).
- **groff, for the visible choices**: its indxbib, given a file it
  can't open, says "indxbib: error: cannot open 'nosuch': No such
  file or directory", writes no index and exits 1; with no arguments,
  usage on standard error, status 2. Its lookbib with no database
  exits 2, with one it can't open 3. groff has no addbib, sortbib or
  roffbib.

The user's choices (2026-12-14):

- **#1a**: mkey, inv and hunt are commands, installed in
  `lib/poroff/reftools` as upstream's are, inv with its append (the
  default), `-p`, `-i` and `-iu`.
- **#2a**: indxbib and roffbib are Oberon commands, indxbib running
  mkey's and inv's work in-process, roffbib running refer and the
  formatter through pounix.
- **#3b**: indxbib given a file it can't read says so, writes no
  index and exits 1, as groff's does. Its usage stays the C's
  (standard output, status 0).
- **#4a**: addbib takes end of input, wherever it comes, as `q`: the
  record so far is finished and addbib stops. Its other memory bugs
  are fixed (decision 11).
- **#5b**: hunt keeps `-s`, `-o` and `-t`, writing what they gave
  refer to standard output instead of into an argument.
- **#6b**: roffbib's "unknown flag" goes to standard error.
- **#7a**: `data/reftools/papers` holds Rv7man and Rbstjissue, and
  `papers/Ind` is made from them by poroff's mkey and inv at `make`
  and `make install` (runinv's work).

Chunks:

1. mkey, inv (with its append, `-p`, `-i`, `-iu`), hunt and indxbib as
   commands; `papers/Ind` made at build time from
   `data/reftools/papers`, so refer's default database works; refer's
   cases that need it.
2. lookbib and sortbib.
3. addbib and roffbib; the corpus's and cases' runs of the
   companions; `make valgrind`; the six BSD hosts at the phase's end.

#### Chunk 1: mkey, inv, hunt, indxbib (2026-12-14, Fedora, poc 0.20.0)

- **The commands.** `src/mkey.Mod`, `src/inv.Mod` and `src/hunt.Mod`
  are thin mains over RefKeys, RefInv and RefHunt; mkey's options are
  `RefKeys.Args`, which indxbib shares. inv gained its append (an old
  index's lists read back and merged, "Changing hash value to old N"),
  `-p` (taken, nothing to do: the sort is in the process), `-i` and
  `-iu`. `src/indxbib.Mod` runs mkey's and inv's work in-process and
  writes the index through temporaries renamed into place.
- **The build.** `REFTOOLS` (mkey, inv, hunt) are built as the other
  tools but installed in `lib/poroff/reftools`, not `bin`; at `make`
  they are copied into `build/lib/poroff/reftools` and `papers/Ind`
  is made there from `data/reftools/papers` (`MKPAPERS`, runinv's
  work), byte for byte the reference's `papers/Ind` on Fedora. `make
  install` does the same under `$(LIBDIR)`, and `installdata` fills
  `runinv`'s `@REFDIR@`. `make case` takes the reference's mkey, inv
  and hunt from `REFTOOLDIR`.
- **runcase's `.files`.** A case's `.files` names files the tool
  writes in its directory: each is removed before the run, and its
  cksum (or "none") is put after standard output; `name=src` starts
  the file as a copy of `src` (inv's old index).
- **The tests.** `test/cases/mkey` (7), `inv` (9, two `.differs`:
  `-h0`, `-i` with no file), `hunt` (11, two `.differs`: a plain
  database in another directory, `-s`/`-t` #5b), `indxbib` (4, two
  `.differs`: #3b, options before the name), and refer's default
  database (`refer/default*`, five, three `.differs` by the survey's
  #1b of Phase 13.1, the second citation the C can't look up). The
  hunt cases name `build/lib/poroff/reftools/papers/Ind`. indxbib's
  index is the same as the reference's `mkey ARGS | inv _x` for every
  option tried.
- **Results** (2026-12-14, poc 0.20.0): `make test` on Fedora passes
  (1021 ok); `make valgrind VGTOOLS="mkey inv hunt indxbib refer"` is
  clean; `make compare` gives 558 of 571, the other thirteen the
  agreed ones of cc7a750; the tests pass on the five x86 BSD hosts.
- **The user's choices** (2026-12-14), raised after the chunk:
  - #1a: indxbib's database name is the first argument after the
    options; the C's script takes `$1`, an option or not.
  - #2a: indxbib makes a fresh index even if `_db.ia`, `.ib` or `.ic`
    are left from a failed run; the C's inv adds to them.
  - #3a: hunt given a plain database by a path with a directory finds
    its records; the C applies the directory twice and finds nothing
    (`hunt/plain`).
  - #4a: hunt's `-m` gives seconds, the processor's time all the
    user's and sys 0, for now. **To do later:** split the user's and
    the system's time, once pounix (or poroff) has `times()` or
    `getrusage()`. Done (2026-12-15, the user's #1a of that day):
    pounix's `UnixProcesses.Times` (`getrusage`, its Phase 15) gives
    hunt the two apart; on a 12.6 MB plain database one query's
    `-m` gave user 0.42, sys 0.08, as `/usr/bin/time` did.

#### Chunk 2: lookbib and sortbib (2026-12-14, Fedora, poc 0.20.0)

- **lookbib** (`src/lookbib.Mod`): as the C's, but it runs
  `lib/poroff/reftools/hunt` with the database as its one argument
  (pounix, no shell), so a name with a blank is taken as it is, and a
  line is read whole. Checked against the reference on an index
  (`papers/Ind`) and a plain database, lines of three bytes or fewer,
  lines holding a 0X, a missing database, the usage, and on a
  terminal (`script`) the instructions: all the same.
- **sortbib** (`src/sortbib.Mod`): the records and keys as the C's,
  sorted in-process as `sort +4f +0n +1n` (Phase 13.1's #6b, the
  case folded as below, #2b), with no temporary file and no
  limits (#4b of 13.1). The reference sorts only with
  `_POSIX2_VERSION=199209` in its environment, so the cases have it
  in `.env`. Fixed (decision 11): the key string read past its end
  into the next argument (`-sA Rv7man` sorts by `%R` and `%v` too),
  `-s` with no letters (a crash; poroff takes `AD`), an empty file
  (`line` read uninitialized: "sortbib: Success", status 1; poroff
  gives nothing, status 0), and a `%A` line with no words (`wd[-1]`).
- **The tests.** `test/cases/sortbib` (28, six `.differs`:
  `in-keys`, `s-alone`, `empty`, `percent` (#1b), `words` (#3b) and
  `usage` (the options #1a))
  and `test/cases/lookbib` (5, its plain
  database `small.bib` in the case's directory, as hunt's #3a
  requires of the reference).
- **Results** (2026-12-14, poc 0.20.0): `make test` on Fedora passes
  (1051 ok); `make valgrind VGTOOLS="sortbib lookbib"` is clean; the
  tests pass on the five x86 BSD hosts (1051 ok each). After the
  user's choices below: `make test` on Fedora 1054 ok, `make valgrind
  VGTOOLS="sortbib lookbib refer"` clean (26, 5 and 97 runs), and
  the tests pass on the five x86 BSD hosts (1054 ok each). With the
  options `-A` and `-U` (pure Oberon, so Fedora alone): `make test`
  1057 ok, `make valgrind VGTOOLS="sortbib refer"` clean (28 and 98
  runs).
- **The user's choices** (2026-12-14), raised after the chunk:
  - #1b: a `%` line with no field letter (`% text`) is part of no
    key; the C matches it against the key string's terminator, so
    under `AD` it is a third key (`sortbib/percent`).
  - #2b: case folded for every letter, as GNU sort `-f` (Fedora's)
    does in C.UTF-8: Unicode's simple upper case, compared by code
    point, invalid bytes as they are (`src/RefFold.Mod`), in sortbib
    and refer's `-s` alike; the same as the reference on Fedora
    (`sortbib/fold`, `utf-fold`, `refer/bib-fold-s`, `bib-fold-sT`).
    "Maybe" options to force ASCII or UTF-8, raised with the user,
    who chose (2026-12-14) #1a, `-A` (ASCII letters only) and `-U`
    (every letter) in both sortbib and refer, the last given winning,
    and #2a, every letter folded by default, the locale not looked at.
    sortbib takes them, as its `-s`, only before at least one
    database, in any order; its usage lists them (`sortbib/usage` now
    `.differs`). Tests: `sortbib/fold-A` and `refer/bib-fold-sA`, made
    by the reference without `-A` under `LC_ALL=C`, and
    `sortbib/fold-U` (`-A -U`, `fold`'s expected files).
  - #3b: every word of a `%` line counts, not the first eight
    (`sortbib/words`).
  - #4b: lookbib with no hunt to run says so and goes on to the next
    query, as the C's does.

#### Chunk 3: addbib and roffbib (2026-12-14, Fedora, poc 0.20.0)

- **addbib** (`src/addbib.Mod`): as the C's, prompts, `-p`'s
  promptfile, `-a`, `-` going back, `\` continuing a field, the
  abstract, "Continue?" and the editor. The end of input (#4a): at a
  field it ends the record's fields, and in the abstract the abstract,
  as the C's `clearerr` does (on a terminal, a ctrl-D there ends the
  record, as the C's); at "Continue?" it is `q`, where the C keeps the
  last line read and, unless that began with `q`, `n`, `e` or `v`,
  loops for ever. Read from a file, then, the end of input anywhere
  finishes the record and stops addbib, as #4a has it. `RoffInput`
  gained `ClearEof`, the C's `clearerr`, for the terminal.
  Fixed (decision 11): the end of input inside a continued field
  (the C loops on its stale line), the database written through a
  closed `FILE` after the editor (poroff reopens it), an editor that
  can't be run (the C's child goes on as a second addbib; poroff says
  "addbib: name: message" and asks "Continue?" again), the
  promptfile's prompts and keys copied unbounded and its 51st entry
  stored before the count is checked, a one-byte line read at
  `line[-1]`. SIGINT and SIGQUIT are ignored while the editor runs,
  as in the C, through pounix's new `UnixProcesses.IgnoreInterrupts`
  and `RestoreInterrupts` (pounix's Phase 14), the child getting them
  back as they were: the user's #1b (2026-12-14), raised when pounix
  had no way to ignore a signal.
- **roffbib** (`src/roffbib.Mod`): the script's options, then
  `.ds TL` and the header's words, as echo writes them, and refer
  `-a1 -B` of the databases, given to nroff (or troff with `-Q`) with
  the flags and the macros, run through pounix with no shell (#2a),
  refer's output copied into the formatter's input. refer, nroff and
  troff are run from the commands' directory, which `RoffConfig`
  now names too (`BinDir`, written by `tools/mkconfig LIBDIR BINDIR`:
  `build/bin` in the build tree, `$(BINDIR)` installed), as the
  script's `@BINDIR@`. An unknown flag is said on standard error
  (#6b). A formatter that can't be run is "roffbib: path: message",
  status 127, as the shell's.
- **The tests.** `test/cases/addbib` (23, run with `.stdin`, the
  database in `.files`; four `.differs`, where the C loops for ever
  or runs a second addbib: `abstract`, `eof-continue`,
  `eof-continued`, `editor-missing`; `editor` runs the scripts
  `ed/show` and `vi/show` as editors) and `test/cases/roffbib` (9,
  one `.differs`, `unknown` (#6b)); `abstract-q` compares an abstract
  with the reference, the C's stale last line beginning with `q`.
- **Results** (2026-12-14, poc 0.20.0): `make test` on Fedora 1089 ok;
  `make valgrind VGTOOLS="addbib roffbib"` clean (24 and 9 runs);
  `make compare` 563 of 576, the five new runs (sortbib and roffbib
  over `refer/papers`) the same and the other thirteen agreed. On the
  six BSD hosts roffbib's `troff` case first failed (status 127):
  roffbib's cases ran before troff was built, as each tool's cases
  needed only its own program; the `GNUmakefile` now makes them need
  refer, nroff and troff too, and with that the tests pass on the six
  (1089 ok each). Phase 13.2 is done.

## Phase 14: Portability and speed

### Phase 14.1: The BSD hosts

- `gmake test` passing on all six hosts, and any portability findings
  recorded here.

Done as the phases went (2026-12-15): every phase from 3 on ended
with the six passing, most recently Phase 13.2 on 2026-12-14 (1089
ok on each), and the findings are in each phase's notes (OpenBSD's
`grep`, the x87's doubles, pounix's versions on the hosts).

### Phase 14.2: Speed

- The corpus timed against the reference on Fedora and on an i386 host.
  Profile `getch`, the line builder and dpost's output, and fix what
  is out of line with Phase 1.3's measurements.

#### How it was measured (2026-12-15, poc 0.20.0, Fedora)

- `tools/timecorpus REFDIR BINDIR OUTDIR [CORPUS [REPEAT [LOOP]]]`
  runs each corpus line's stages before the last once, with the
  reference, into a file, then times the last stage, the tool, on each
  side from that file: the least user+system time of REPEAT samples
  (3) of LOOP runs (10). It prints each run's two times and their
  ratio, and the totals.
- Fedora's CPU is hybrid (P- and E-cores), so times move by 10 to 20%
  from run to run, the reference's as much as poroff's. A single
  document was judged by its user-mode instructions instead, on one
  core: `taskset -c 2 perf stat -e instructions:u` (the P- and
  E-core counts summed), which give the same count to within 0.1% each
  run, and profiled by `perf record -e instructions:u`. A profile's
  collector time was put on its callers through `--call-graph=lbr`
  (frame-pointer stacks don't work in poc's code).
- poc's collector, `GarbageCollectedHeap`, has `SetChunkSize`. A first
  chunk of 16 MB saved 9% of nroff's instructions on doc.tr: the cost
  is in allocating, not in collecting, so it was not taken up.

#### What was out of line, and the fixes

Before Phase 14.2 the corpus took 4208 ms against the reference's
2158 (1.95×); troff was 1.86×, dpost 2.68×, pic 14.6× and col 1.69×.
Each fix leaves the output the same (`make test`, `make compare`):

- **Reading whole files.** The font readers (TroffFonts, DpostFont,
  RoffFontMap, TroffTerm, DpostSupply) took a file a byte at a time
  through `RoffInput.Read`, the most of troff's start-up. They now
  take it by `RoffInput.ReadAll`, a block at a time into one buffer
  made the file's size (by `stat`) at the start.
- **AFM names.** RoffAfm searched a font's names, the device's and
  charlib's one by one, as the C does, for every character of every
  font loaded. It now keeps a hash index of each (PJW's hash, chains
  in ascending order, so the first name of a spelling is the one
  found, as in the C), each name's hash reckoned once; and `AddKern`
  reads a pair's names into one buffer kept from pair to pair, where
  a String for each was much of the collector's work.
- **Strings.** `RoffStrings.Equal` stops at the first difference, as
  `strcmp` does, and `Sub` measures its string only as far as the
  part wanted.
- **pic's numbers.** `RoffReals.Exact`, the exact decimal expansion
  behind `%g`, multiplied a digit at a time by 5 or 2 at a step,
  nearly all of pic's time on grap's graphs. It now works in limbs of
  nine digits, by up to 5^13 or 2^30 a step.
- **dpost's output.** DpostOut's stream grew by copying a byte at a
  time (it now doubles and moves the buffer whole, `Reserve`); a
  string went out a `Char` at a time (now moved whole), and a supplied
  font's bytes in hex a byte at a time (DpostSupply's CFF fonts now a
  line at a time, Type 42 through `DpostOut.Hex`); RoffOtf's byte
  copies are `SYSTEM.MOVE`s. dpost on a document supplying OpenType
  fonts (the manuals' `just.dit`) fell from 377 to 245 million
  instructions, the reference's 222.
- **col.** `RoffCtype.Width` searched Unicode's East Asian width and
  category tables for every character, 60% of col's time. ASCII now
  takes what the tables give it (1 for a printing character, -1 for a
  control) without them: col on the nroff output of doc.tr fell from
  1023 to 302 million instructions, the reference's 386.
- **Local macros.** TroffMacros made each macro's table of local
  macros with 256 entries, as contab grows, where most hold one or
  two: on doc.tr, 375 tables of 256 records. A local table now starts
  at 4 and doubles (contab still grows by 256, as the C's).
- **Word penalties.** TroffLine's `getword` cleared all 540 entries of
  `wdpenal` for every word, as the C does with `memset`, but by a loop:
  22% of nroff's instructions on doc.tr. It now clears only the part
  `storeword` wrote (TroffEnv's `wdpenalHi`). nroff on doc.tr fell
  from 1198 to 951 million instructions, troff from 3463 to 3216
  (Fedora, 2026-12-15). This was first tried and wrongly judged to make
  no difference, the count before it having been taken with it in;
  a profile found it again.

#### Where it stands (2026-12-15, poc 0.20.0)

On Fedora, the whole corpus (576 runs): reference 2134 ms, poroff 2678
ms, 1.25×, within Phase 1.3's 1.3×. By tool (ms, reference then
poroff): troff 1225 and 1439 (1.17), nroff 411 and 704 (1.71), dpost
315 and 344 (1.09), col 54 and 56 (1.04), refer 52 and 32 (0.62),
tbl 27 and 33 (1.22); the others take under 30 ms each. By
instructions on one document each: troff on doc.tr 3216 million
against 2720 (1.18), eqn 56.5 against 34.4, dpost 245 against 222,
col 302 against 386.

nroff is the one still out of line, 951 million instructions on
doc.tr against the reference's 473 (2.0×). Its profile is flat:
`getch` 9%, the paragraph's penalties 7% (a division each, as the C
makes), the terminal's widths 5%, the collector about 17% in all,
spread over many callers (macros, frames, copy mode, hyphenation),
none more than 2%. No one fix is left; what remains is the cost of
the collector and of the abstract device's calls.

On OpenBSD 7.9 i386 (a virtual machine, poroff built with `-opt
2`, the reference its package 191015p1), the corpus less its runs of
`/usr/share/doc/groff` (556 runs): reference 2718 ms, poroff 5316 ms,
1.96×, where Phase 1.3's spike gave 1.65×. By tool (ms, reference
then poroff): troff 1244 and 2769 (2.23), nroff 643 and 1344 (2.09),
dpost 381 and 668 (1.75), pic 77 and 126 (1.64), eqn 67 and 110
(1.64), neqn 77 and 99 (1.29), col 90 and 62 (0.69), refer 60 and 37
(0.62). OpenBSD's times are counted in clock ticks, so a run under
about 10 ms is coarse even over ten loops. The C's `tchar` is
`int64_t` too, so the 64-bit `Tchar` costs both sides alike; there is
no profiler for poc's code on i386 to say where the rest goes.

timecorpus needed two changes to run on OpenBSD: its copy of
upstream's tree no longer uses tar's `--exclude`, which OpenBSD's tar
lacks, and the `|` in the patterns that split a command into its
stages is quoted, since OpenBSD's sh, in a `case` arm, left the last
stage empty with a bare one, and every piped run timed nothing.

With every change above, the tests pass (`make test`, 1089 ok, 0
FAIL) on the five x86 BSD hosts and Debian arm64 (2026-12-15).

The user chose to look at the libraries on i386 and at the
collector's first chunk ("#1c #2b", 2026-12-15):

- **#1c, the libraries on i386.** poc's default on 32-bit x86 is
  `-opt 0`, and nothing passes `-opt` to poc-rtl (Peaseblossom's
  GNUmakefile), pounicode or pounix, so on the i386 hosts they
  are unoptimized, whatever poroff's own `-opt 2`. On OpenBSD i386, in a
  scratch copy of `~/.local/lib/poc` (the installs untouched), poc-rtl
  (e7fd1f17), pounicode and pounix built again with `-opt 2` made
  poroff, otherwise the same, take 502 ms where it took 771 on six of
  the corpus's runs (0.65): nroff on doc.tr 172 to 112 ms, troff on
  mdoc.7 511 to 317, dpost 38 to 27, troff on tbl.doc 46 to 40.
  That is most of the gap from Phase 1.3's 1.65×.
- **#2b, the collector's first chunk.** `GarbageCollectedHeap`'s
  chunks are 256 KB; a larger minimum, set by `SetChunkSize` at the
  start, means fewer collections. On Fedora, doc.tr (millions of
  instructions, then the most memory): nroff 951 and 7.3 MB at
  256 KB, 925 and 7.5 MB at 1 MB, 907 and 7.6 MB at 2 MB, 913 and
  7.7 MB at 4 MB, 876 and 11.7 MB at 8 MB; troff 3216 and 9.2 MB,
  3185 and 10.5 MB, 3175 and 9.8 MB, 3145 and 11.4 MB, 3138 and
  11.6 MB. Wall time on Fedora does not change measurably (0.06 s and
  0.20 s).

The user chose #1a and #2a (2026-12-15). #2a is `src/RoffHeap.Mod`,
a first chunk of 2 MB, imported first by troff and nroff: nroff on
doc.tr 907 million instructions, troff 3175. Before #1a was made,
Peaseblossom's GNUmakefile was found to say why 32-bit x86 defaults
to `-opt 0`: optimized, x87 arithmetic changes exact real results
(its `llvm-out-extra` and `llvm-math-extra` are left out of
`check-opt2` there), and poc-rtl holds `Math`, `MathL`, `Reals` and
`RealDigits`.
The user confirmed it: at `-opt 2` LLVM keeps intermediate values in
the x87's 80-bit registers, so results are not IEEE doubles'. So #1a
was not made. A second run on OpenBSD i386 (scratch copies again, the tree
with the word-penalty fix and RoffHeap) split the gain, poroff against
itself on the same six runs: poc-rtl alone at `-opt 2`, 687 ms to 466
(0.68; nroff on doc.tr 137 to 92, troff on mdoc.7 467 to 309, dpost
38 to 25); pounicode and pounix alone, 686 to 693 (1.01, nothing); all
three, 693 to 473 (0.68). All of it is the runtime's. With all three
optimized, poroff's `make test` passes there (1089 ok, 0 FAIL): poroff
formats its reals itself (RoffReals), not through the runtime's.
The user chose to leave the runtime as it is and propose the change
to Peaseblossom (#3b, 2026-12-15): its PLAN.md's "Ongoing
implementation enhancements", item 27, poc-rtl at `-opt 2` on 32-bit
x86 but for the modules that compute with reals.

Phase 14.2 is done (2026-12-15, poc 0.20.0): with the word-penalty fix
and RoffHeap, `make test` (1089 ok), `make compare` (563 of 576, the
other thirteen agreed) and `make valgrind` for troff and nroff (clean
on 161 and 183 runs) pass on Fedora, and `make test` (1089 ok, 0 FAIL)
on the six.

### Phase 14.3: Memory

- `make valgrind` over every case test; the collector's heap on the
  largest documents.

#### Findings (2026-12-15, poc 0.20.0, Fedora)

- `make valgrind` over every tool's cases is clean: no memory error,
  no block lost, no descriptor left open, every output as expected
  (addbib 24 runs, checkeq 13, checknr 26, col 24, dpost 183, eqn 70,
  grap 64, hunt 11, indxbib 4, inv 9, lookbib 5, mkey 7, neqn 74,
  nroff 183, pic 34, refer 98, roffbib 9, soelim 13, sortbib 28,
  tbl 52, troff 161).
- Peak memory, as GNU `time`'s `%M` (maximum resident set, KB), for the
  last stage of each of the corpus's 576 runs, on each side. The stages
  before it were run once, by the reference, into a file. The
  measurement was made with a throwaway script modelled on
  `tools/timecorpus`, which became `tools/memcorpus` (below). In all,
  poroff takes 1.44 times the reference's memory:

  | Tool | Runs | Ratio of the sums | Largest, reference | Largest, poroff |
  |---|---|---|---|---|
  | troff | 146 | 1.48 | 13904 | 19440 |
  | nroff | 82 | 1.52 | 9560 | 7852 |
  | dpost | 73 | 2.04 | 4424 | 16328 |
  | eqn | 79 | 1.19 | 1916 | 2272 |
  | neqn | 75 | 1.19 | 1916 | 2272 |
  | pic | 50 | 1.17 | 2576 | 3016 |
  | tbl | 21 | 1.11 | 1928 | 2488 |
  | col | 28 | 1.11 | 1980 | 2448 |
  | refer | 15 | 1.06 | 3516 | 2980 |
  | roffbib | 3 | 1.42 | 4012 | 5680 |
  | grap | 2 | 1.10 | 2232 | 2836 |
  | sortbib | 2 | 0.61 | 3476 | 2164 |

- Most of the excess comes from the collector, not from leaks. After a
  collection, the collector grows its heap to twice the live data
  (`GrowAfterCollection`).
  - troff on `doc/troff` set in TeX Gyre: 6.8 MB of live data in a
    16.7 MB heap, 19.4 MB resident, against the reference's 10.7 MB.
    The live data is mostly the fonts' metrics and names, 57,000
    blocks of at most 64 bytes.
- dpost is the exception: its output is kept in memory (Phase 6.2,
  choice 1), where the C writes it to temporary files.
  - `doc/just` set in Linux Libertine, with its four OpenType fonts
    supplied: the output is 2.9 MB, held in a 4 MB buffer that
    doubles as it grows. Live data is 6.8 MB, the heap 16.0 MB, and
    16.3 MB resident, against the reference's 4.2 MB.
  - The same document without its `SupplyFont` lines: live data is
    2.6 MB and 7.6 MB resident, against the reference's 3.6 MB.

#### Choices (the user, 2026-12-15)

- #1b: dpost's output streams kept in memory, as a chain of blocks,
  never copied (`src/DpostOut.Mod`), not in temporary files as the C
  does (#1c) and not left as they were (#1a). The blocks double from
  4 KB up to 64 KB.
- #2b: the collector's twice-the-live-data heap accepted, and a
  setting for its growth factor proposed to Peaseblossom: its PLAN.md,
  "Ongoing implementation enhancements", item 28.
- #3a: the measuring script kept as `tools/memcorpus REFDIR BINDIR
  OUTDIR [CORPUS]`, beside timecorpus. It runs the last stage under
  `env`, not a shell, since a shell's own resident set (about 3.5 MB)
  would be a floor under the small tools' figures. It reads GNU
  `time`'s `%M`, or the BSDs' `time -l`.

#### Results (2026-12-15, poc 0.20.0, Fedora)

- dpost on `doc/just` with its fonts supplied: 16.3 MB resident before
  the change and 11.2 MB after, against the reference's 4.2 MB. The
  output is the same apart from its dates, and it takes 232 million
  instructions where it took 245.
- `tools/memcorpus` over the corpus after the change: dpost 1.79 times
  the reference (its largest run 11180 KB against 4372), troff 1.38,
  nroff 1.43, the other tools 0.66 to 1.30; 1.33 in all.
- The reference's figures move by about 10% from one run of the corpus
  to the next. poroff's sums stay within 1% for troff, nroff, eqn,
  neqn and pic, and within 4% for col, tbl, refer and roffbib, but move
  by 7% for grap and sortbib, which have two runs each. The
  reference's sums were 1,580,824 KB in the first run and 1,701,716 in
  the second. So compare poroff's figures across runs, not the ratios,
  which take in that movement. poroff's dpost sum went from 338,936 KB
  to 327,780 KB.
- `make test` (1089 ok, 0 FAIL) and `make valgrind` for dpost (clean on
  183 runs) pass on Fedora.

#### The collector's growth factor (2026-12-15, poc 0.20.0 at 2bc0caf8, Fedora)

Peaseblossom's item 28 (#2b above) added
`GarbageCollectedHeap.SetGrowthFactor(percent)`: after a collection the
block area grows to that per cent of the live data, 200 by default. It
was measured in a scratch copy, the factor read from the environment by
`RoffHeap` (troff, nroff) and by a module added to dpost for the
measurement.

- `tools/memcorpus`, poroff's sums of each tool's peaks:

  | Factor | troff (146 runs) | nroff (82) | dpost (73) | Corpus ratio |
  |---|---|---|---|---|
  | 200 | 922,472 KB | 416,784 | 327,612 | 1.33 |
  | 150 | 913,204 (-1.0%) | 418,412 (0) | 323,004 (-1.4%) | 1.32 |
  | 125 | 888,520 (-3.7%) | 417,316 (0) | 314,264 (-4.1%) | 1.30 |

  Most runs never grow the heap past its first 2 MB chunk, so the factor
  does not reach them. troff's largest run: 19,624 KB, 18,792 and 17,772.
- Single documents, peak resident and user-mode instructions
  (`taskset -c 2 perf stat -e instructions:u`):
  - troff on `doc/troff`: 19,952 KB at 200, 15,980 at 150 (-20%) for
    2.3% more instructions, 16,244 at 125 for 3.4% more.
  - nroff on `doc/troff`: unchanged (7.8 MB; its heap never grows).
  - dpost on `doc/troff`: 9,964 KB, 8,420 (+11% instructions), 7,852
    (+24%).
  - dpost on `doc/just` with its fonts supplied: 11,248 KB, 12,260
    (+6.7%; more, not less), 10,544 (+26%).

Choices (the user, 2026-12-15): #1a, troff and nroff keep the default,
since the corpus's sums barely move; #2a, dpost keeps it too, since the
extra collections cost 11 to 26% of its instructions for 1 to 2 MB; #3a,
the figures recorded here and in Peaseblossom's item 28. poroff's excess
over the reference is mostly not the heap's growth: most runs stay
within the collector's first chunk, and dpost holds its output in
memory.

Phase 14.3 is done (2026-12-15, poc 0.20.0): at 065ad19 `make test`
(1089 ok, 0 FAIL) passes on the six.

## Phase 15: Installing and documenting

### Phase 15.1: Installing

- `make install` and `uninstall` under `PREFIX` (default
  `~/.local/poroff`, decision 4): the commands in `bin` under
  upstream's names, refer's helpers in `lib/poroff`, the data
  directory with upstream's macro packages, fonts, prologues, terminal
  tables and patterns, and the man pages.
  Checked by formatting a document from an installed copy outside the
  repository, on Fedora and a BSD host.

#### Choices (the user, 2026-12-15)

- #1a: the man pages go in `$(MANDIR)`, `$(PREFIX)/share/man`, which
  man-db and FreeBSD's `man` find from `$(PREFIX)/bin` on `PATH`
  (NetBSD's and OpenBSD's need `MANPATH`).
- #2a: the section 1 pages of the thirteen tools ported, and the links
  upstream makes (checkeq.1 and neqn.1 to eqn.1, indxbib.1 to
  lookbib.1), and five of section 7: eqnchar, man, mcolor, mdoc,
  mpictures. Those of dhtml, otf_info, picpack, ptx and vgrind wait
  for Phase 16 (ptx's, vgrind's, picpack's and dhtml's came with Phase
  16.1 and 16.2).
- #3a: upstream has no page for col, so poroff writes a short one,
  `man/man1/col.1`, under the BSD 3-Clause licence, from col.c.
- #4a: refer's and sortbib's `-A` and `-U` (Phase 13.2, chunk 2) are
  added to their pages, each change marked "poroff (2026-12-15)";
  every other difference stays in `docs/user/differences.md`.

#### Results (2026-12-15, poc 0.20.0)

- `tools/installman` copies `man/`'s pages, putting the paths into
  the `.in` ones as upstream's `make install` does, with three
  substitutions, since poroff's data directory is laid out as
  upstream's `LIBDIR` (decision 7): `/usr/ucblib/` to `LIBDIR/`,
  `/usr/pub/` to `LIBDIR/doctools/pub/`, `/usr/lib/lp/postscript/` to
  `LIBDIR/doctools/font/devpost/postscript/`. Upstream's sed misses
  nroff.1's font directory (in a comment); poroff's puts it in.
- `make test` installs them into `build/man` and formats each with
  the built `nroff -mandoc` (`tools/checkman`), its messages compared
  with `test/man.expected`: only mdoc.7 warns, twice (`.Bk`, `.Rv`),
  as the reference nroff does on upstream's mdoc.7.
- On Fedora, `make install` into a scratch prefix:
  no installed file names the repository. A document using refer's
  default database, grap, pic, tbl, eqn and `-ms`, set with only the
  installed `bin` on `PATH`, gives the reference's ditroff apart from
  the font directory's path, a PDF with the right text through dpost,
  `ps2pdf` and `pdftotext`, and nroff output the reference's byte for
  byte. `man -w` finds the pages and links. `make uninstall` keeps a
  page it didn't install, and its directories; without it, removes
  the whole prefix.
- On FreeBSD 15.1 amd64, the same document from an installed
  copy: troff and dpost exit 0, the PDF's and nroff's text is right,
  `man -w` finds the pages from `PATH`, and `make uninstall` removes
  the prefix.

- `make test` (1089 ok, 0 FAIL, the man pages' check passing) passes
  on Fedora and the five x86 BSD hosts.

Phase 15.1 is done (2026-12-15).

### Phase 15.2: The documentation

- `docs/user/`: how to build, install and use poroff, and
  `differences.md`.
- The developer documentation of the module layering, kept in step
  with the source.

#### Choices (the user, 2026-12-15)

- #1b: the user guide in separate files: `docs/user/building.md`,
  `installing.md` and `using.md`.
- #2a: `differences.md` keeps every entry, and gains a contents list
  and an opening section on the differences a user would notice.
- #3a: `docs/developer/modules.md`, each module's layer, job and C
  origin, with troff's layers drawn; `make test` fails if a
  `src/*.Mod` is missing from it or it names one that is gone.
- #4a: README.md's status, building and licence brought up to date,
  pointing at `docs/user/`.
- #5b: the guide's examples run once by hand from an installed copy,
  recorded here; kept few.

#### Results

- The user guide (#1b): `docs/user/building.md` (what poroff needs,
  `make`, `make test`, testing against the reference),
  `docs/user/installing.md` (`make install`, `PREFIX`, `MANDIR`, the
  man pages, `make uninstall`) and `docs/user/using.md` (the tools and
  their pipelines, macro packages, devices, the environment, examples,
  and what an error status means).
- `docs/user/differences.md` (#2a): every entry kept, with a contents
  list and an opening section, "The differences you are likely to
  notice", linking to the entries an ordinary document shows. Its 43
  links were checked against GitHub's anchors for its headings.
- `docs/developer/modules.md` (#3a): the 138 modules in `src`, each
  with its job and the C it comes from, in tables by tool, the shared
  Roff modules' layers and troff's eleven bands drawn. A script
  checked that no troff module imports one in a higher band
  (2026-12-15); the calls upward go through hooks. `make test` runs
  `tools/checkmodules`, which fails if a `src/*.Mod` is missing from
  the tables, or they name one that is gone, or one twice (checked by
  hand with a module removed and a false one added).
- README.md (#4a): the status, a section pointing at the four user
  documents, and the licence text; `LICENSE`'s list of modules by
  licence now covers all 138.
- Found while listing the licences: `EqnBox`, `EqnIo`, `EqnLayout`,
  `EqnLex` and `EqnMain` said in their first comment that they were
  CDDL, but the C they come from (eqn's `io.c`, `lex.c`, `text.c` and
  the rest, and `e.h`) carries the Regents' notice, which their copied
  headers already held: only `e.y` is CDDL (EqnParse, EqnTables).
  Their comments now name the Regents' licence (decision 1); no code
  changed.
- AGENTS.md and the makefile's header no longer say poroff needs
  Ropes: it imports only pounicode, pounix, pofonts and poDateTime.
- The guide's examples (#5b) were run on Fedora (2026-12-15, poc 0.20.0)
  from a copy installed by `make install` in a scratch prefix,
  with only its `bin` on `PATH`: `indxbib` and the paper through
  `refer -p`, tbl, eqn, `troff -ms` and dpost, to PDF by `ps2pdf`
  (its text right by `pdftotext`); the same through neqn,
  `nroff -ms -Tlp` and `col -b`; a man page through
  `nroff -mandoc -Tutf8`; a document in TeX Gyre's OpenType fonts
  through `TROFFONTS`; and `SOURCE_DATE_EPOCH` fixing dpost's date.
- Found while running them: `troff -mg` warned "lc_ctype: en_US is
  not a UTF-8 locale; input is still read as UTF-8" on every run,
  from `tmac/g`'s `.lc_ctype en_US` and Phase 8.4, chunk 2's #2b; the
  reference is silent. The user's choice (2026-12-15), #1b: a name
  with no codeset (`en_US`, `C`) isn't warned of, only one naming a
  codeset other than UTF-8 (TroffOut's `OtherCodeset`), rather than
  #1a (keep the warning), #1c (`tmac/g` changed to `en_US.UTF-8`) or
  #1d (no warning). `lc_ctype-label`, in `test/cases/troff` and
  `nroff`, now sets `en_US` too, unwarned.
- `make test` (1089 ok, 0 FAIL, the man pages' and modules' checks
  passing) passes on Fedora (2026-12-15, poc 0.20.0). The BSD hosts
  run `tools/checkmodules` at Phase 15's end, on all six.

Phase 15.2 is done (2026-12-15).

### Phase 15.3: podoc

- podoc's `-t ms` output through poroff to PDF, with podoc's makefile
  variables naming poroff's commands.

#### Findings (2026-12-15, poc 0.20.0, Fedora)

podoc's guide (`docs/user/podoc.md`, `differences.md`, through
`podoc -t ms -s`, podoc 0.3.2 at 82f54e0) was set through poroff's
tbl, eqn, troff and dpost and the reference's:

- podoc's ms is groff's: `\f[CR]` and macro names longer than two
  characters (`.de HLINE`) need groff's ways, `-mg`. With plain
  `-ms` the macro swallows the document (six lines of ditroff, the
  same in the reference).
- With `-mg -ms` poroff's ditroff is the reference's, but the page is
  blank: the standalone template's `.nr PS 10p`, `.nr VS 12p`,
  `.nr FPS (\n[PS] - 2000)` and `.nr PSINCR 1p` are groff's units
  (scaled points), and heirloom's ms sets a negative size from them.
  With `.nr PS 10`, `.nr VS 12`, `.nr FPS \n[PS]-2` and
  `.nr PSINCR 1` the guide is 17 good pages, the reference's the
  same.
- Eight lines begin `\f[CR].SH` (code that begins with a period):
  groff sets them as text, heirloom runs `.SH`, losing the text.
  pandoc 3.14 writes the same lines; they are right for groff, whose
  line is text after any escape `getch` takes.
- groff's tbl must not come first on `PATH`: its output loops the
  reference's troff and exhausts poroff's heap.

#### Choices (the user, 2026-12-15)

- #1a: podoc gains `--pdf-engine=poroff`, running `tbl | eqn | troff
  -mg -ms | dpost | ps2pdf`, each command named by a variable
  (`TBL`, `EQN`, `TROFF`, `DPOST`, `PS2PDF`): the plan's "makefile
  variables". It changes podoc, at a time the user says.
- #2a: podoc writes heirloom's units in its template when the engine
  is poroff; groff's runs are unchanged.
- #3b: under `-mg` (groff's ways, `.cp 0`) poroff's troff reads a
  line that begins with an escape `getch` takes (`\f`, `\s`, `\k`,
  `\R`, `\H`, `\S`, `\z`, `\p` ...) as text, though a control
  character follows, as groff does. Escapes replaced by text (`\*`,
  `\n`, `\E`) are read through, as both do.

#### Results

- #3b: TroffEscapes' `Other` marks an escape taken at the line's
  beginning (`TroffInput.escAtBol`), and TroffMain's loop reads the
  line as text if groff's ways are on. Cases
  `test/cases/troff/escbol-groff`, `test/cases/nroff/escbol-groff`
  and `escbol-mg` (`.differs`, poroff's output, checked against
  groff 1.25.0 line by line), and `escbol` in both, the reference's
  (no `-mg`, unchanged). `docs/user/differences.md` lists it.
- #1a and #2a, in podoc (its Phase 33, decisions 125 to 128, ee3146b
  on its `devel`, 2026-12-15): `--pdf-engine=poroff` runs `tbl`,
  `pic` (when the ms has `.PS`), `eqn`, `troff -mg -ms` (with
  `-mpictures` for images), `dpost` and `ps2pdf`, each named by
  `TBL`, `PIC`, `EQN`, `TROFF`, `DPOST` and `PS2PDF` with any
  options, and checked for first. Its template, `default.poroff.ms`,
  has heirloom's units and no `.pdfhref`, `.fam` or colours; links
  are their text, strikeout grey through `SetColor`, `CBI` mounted
  from devps's `CX`, images EPS set by `.BP` (the user's #1a, #2a,
  #3a, #4a in podoc).
- The paper size is `.mediasize`: `.papersize` sets troff's page and
  dpost's `/pagebbox` but not the PostScript's media, so `ps2pdf`
  kept letter; dpost's `-p` is the orientation. A size ending in `l`
  is landscape, the template setting the page again with width and
  height swapped (`-pl` turns the PostScript but troff still lays the
  page out upright).
- A podoc bug found on the way: text after display math's `.RE` was
  left on the `.RE` line and lost, as in pandoc 3.14's fallback;
  fixed in podoc (#2a there).
- podoc's `make test` with poroff's `build/bin` (`POROFF`) passes on
  Fedora under `-O2` and `-OC`, with a real check that every case's
  ms goes through poroff to a PDF holding its words; a document with
  a table, an image, sub- and superscripts, strikeout, a pic diagram
  and an `eq` equation, set on A4, looked right.
- `make test` (1094 ok, 0 FAIL, the man pages' and modules' checks
  passing) passes on the six BSD hosts at 37f354b (2026-12-15).

Phase 15.3 is done (2026-12-15), and with it Phase 15.

## Phase 16: Later tools

Each only when the user asks for it.

### Phase 16.1: ptx and vgrind (Done, 2026-12-16)

- All six (2026-12-16): at 259f7da, which holds Phases 16.1 and
  17.6, `gmake test` passes on the six BSD hosts, FreeBSD arm64 among them
  (pounix 9d4b4f7 installed there). Debian arm64, out of reach
  that day, is still to have pounix 9d4b4f7 and the run.
- A bug in the cases (found 2026-12-16, at Phase 17.4's all-six
  run, fixed that day): vgrind's header shows its file's modification
  time, and 19 of its cases' expected outputs held the `.in` files'
  times in the working tree they were made in, so from a `git archive`
  or a fresh clone 18 of them failed (the earlier runs copied the
  working tree with `tar`, which keeps the times). `tools/runcase` now
  reads a case's `<name>.mtime` (every vgrind case's is
  `202601010000`), touches the `.in` to it and runs under `TZ=UTC0`;
  the reference made the expected outputs again (`index-old`, which
  `.differs`, poroff), only the date changing. `make test` passes on
  Fedora in a copy with every `.in` touched to the present, under
  `TZ=Asia/Tokyo`, `make valgrind` (vgrind) is clean, and the tests
  pass from a `git archive` on the five x86 BSD hosts.

Upstream: `ptx/ptx.c` (Caldera's licence, from 7th Edition) and
`ptx/eign`; `vgrind/vgrind.sh` (Sun's and UCB's), `vfontedpr.c`,
`regexp.c` and `vgrindefs.c` (UCB, through OpenSolaris), and
`vgrindefs.src`. The survey (2026-12-16, the reference on Fedora):

- **ptx** reads the ignore (`-i`, default `eign`) or only (`-o`)
  file into a hash table of 2048 slots, writes each line's
  permutations to a file in `/tmp`, runs `sort -dt^? +0 -1 +1` (with
  `-f` folding) over it, and writes `.xx` lines from the sorted file.
  Its `getline` drops a tab (`c = ' '; break;` never stores it:
  `fox<TAB>jumps` gives `foxjumps`) and a last line with no newline.
  An option that takes an argument, given last, reads `argv[argc]`:
  `ptx -w` dies of a segmentation fault, `ptx -i` says "Cannot open
  file (null)".
- **Memory bugs** (decision 11): the line buffer is `mlen` bytes but
  indexed as `wchar_t`, and `getsort` writes the sorted lines, longer
  by their doubled quotes, into it; a full hash table loops forever;
  vgrindefs' "Vgrind entry too long" overruns a fixed buffer.
- **vgrind** is a shell script: vfontedpr, then `troff -i` with
  `tmac/vgrind`, then dpost, then `lp` or `lpr` when standard output
  is a terminal and there is a default printer. With `./index`
  present, troff's standard error is the index, and the old entries
  of the files formatted are first removed with sed; but `for i in
  "$files"` runs once with every name joined, so only one file's are.
  `-h`'s header goes through `eval` in single quotes, so a `'` in it
  breaks the command.
- **vfontedpr** exits 0 after "no entry for language" and "cannot
  find vgrindefs file". Its `.ds =M` is the file's time, local.

The user's choices (2026-12-16):

- **#1b**: a tab in ptx's input is a space, as its comment meant.
- **#2b**: a last line with no newline is read as if it had one.
- **#3b**: ptx sorts in-process, with no temporary file: `-d` keeps
  blanks and Unicode letters and digits, `-f` folds case as RefFold
  does (sortbib's #1b).
- **#4a**: an option missing its argument says "Missing argument:
  -w" (ptx's message style) and exits 1.
- **#5b**: no limit on the ignore or only file's words.
- **#6a**: vgrind is an Oberon command running vfontedpr, troff,
  dpost and `lp` or `lpr` through pounix, as roffbib does; vfontedpr
  is a helper in `lib/poroff`, as upstream's is.
- **#7b**: the index loses every named file's old entries, and is
  sorted in-process (`-dfu` on its first two fields) as in #3b.
- **#8a**: `-h`'s header is passed as it is.
- **#9b**: vfontedpr exits 1 after "no entry for language" and
  "cannot find vgrindefs file".

Chunks:

1. ptx, with `eign` installed in `lib/poroff`, its man page and its
   cases.
2. vfontedpr (with regexp and vgrindefs), its cases against the
   reference's vfontedpr, `vgrindefs` installed.
3. vgrind, with the index and printing; its man page; the corpus's
   runs; the six BSD hosts at the phase's end.

#### Phase 16.1, chunk 1: ptx (Done, 2026-12-16, poc 0.20.0)

`src/ptx.Mod`, with `data/eign` installed in `lib/poroff`
(`RoffData.eign`) and `man/man1/ptx.1.in` (its `LC_COLLATE` and
`/usr/5bin/sort` entries changed for #3b). Its 37 cases in
`test/cases/ptx` match the reference on Fedora, apart from nine
`.differs` cases for #1b, #2b, #4a, #5b and decision 11, listed in
`docs/user/differences.md`. Found while porting:

- heirloom's line buffer grows by 200 bytes where it holds `wchar_t`,
  so a line of 50 characters or more overruns it (an abort or a
  segfault). Fixed (decision 11); `ptx/longline` is the same as
  heirloom's built with the buffer large enough (`-DEUC`, as the
  reference is built; without it decoding and `isspace` differ).
  Over 162 runs (the corpus's man pages, `meintro_fr.me`, UTF-8 text,
  18 option sets) poroff is the same as that fixed build, apart from
  #2b and `-w -5`, where the fixed build still crashes and the
  reference doesn't.
- At tiny widths (`-w 3`, `-w -5`) the C reads the place before the
  sorted line; poroff takes it as no character, which gives the
  reference's output (`ptx/wtiny`, `ptx/wneg`).
- Under #4a an option with no argument is an error. heirloom crashes
  on `-w` and `-g`, opens a null name for `-i` and `-o`, and passes
  over `-b` harmlessly (`argv[argc]` is NULL), so a trailing `-b` is
  now an error where heirloom isn't. The user kept it so (chunk 1's
  #1a, 2026-12-16).
- #2b extends to the ignore and only files: a last word with no
  newline is kept (`ptx/ignore-nonewline`); heirloom drops it. The
  user kept it so (chunk 1's #2a, 2026-12-16).

valgrind is clean over ptx's cases, `make compare` is unchanged (563
of 576, the other thirteen agreed), and the tests pass on Fedora and
the five x86 BSD hosts.

#### Phase 16.1, chunk 2: vfontedpr (Done)

The survey of `vfontedpr.c`, `regexp.c` and `vgrindefs.c`
(2026-12-16, the reference on Fedora):

- `putcp` takes a byte above 127, a negative `char` on x86, for a
  control character: `^` and the byte with 0x40 set, so `café` is
  written `caf^\xC3^\xE9`; on arm64, where `char` is unsigned, it
  passes through.
- A last line with no newline has the next directive joined to it
  (`}'vE`).
- vgrindefs' entry is cut at 1024 bytes ("Vgrind entry too long",
  the rest of the line read as another entry), a `tc=` name at 15,
  `id` at 255; its last entry with no newline is never read.
- `.ds =M` is the file's time by `fstat`; pounix stats only paths.
- `-d` with no file: "cannot find vgrindefs file (null)". An unknown
  option is passed over. `-s` takes any character for a digit
  (`c - '0'`). `-x` formats an index: the first run of blanks of a
  line is troff's leader, ^A, and a tab.
- Memory bugs (decision 11): a second standard input (`- -`, `-f -f`)
  is read from a closed stream (a segmentation fault); `tnchktc`
  reads before its entry, and past a `tc=` name with no colon;
  `convexp` keeps offsets in a `char`, so a long expression's are
  wild; a leading `|` writes through a null pointer, a trailing `\`
  reads past the expression; `$` at the end of a line with no
  newline goes on into the data of an earlier, longer line; `\p`'s
  name and `tdecode`'s area are fixed buffers; `tdecode` reads before
  its area at a value's first `:`.

The user's choices (2026-12-16):

- **#1b**: a byte above 127 is passed through, as on arm64.
- **#2b**: a last line with no newline is read as if it had one.
- **#3b**: no limits in vgrindefs.
- **#4b**: its last entry with no newline is read.
- **#5a**: `=M` of standard input through a new
  `UnixFiles.FileStatus(fd)` in pounix.
- **#6b**: `-d` with no file says "missing argument to option -d"
  and exits 1.
- An unknown option says "bad option -z" and exits 1.

`--` is an unknown option too, so "bad option --", status 1, where the
C passes over it: vgrind never passes it (vgrind.sh builds
vfontedpr's arguments from its own options).

What was done (2026-12-16, poc 0.20.0):

- `src/vfontedpr.Mod` (`vfontedpr.c`), `src/VgrindDefs.Mod`
  (`vgrindefs.c`) and `src/VgrindRegexp.Mod` (`regexp.c`), under
  Berkeley's licence; `data/vgrindefs`, upstream's `vgrindefs.src`
  (CDDL). vfontedpr is installed in `$(LIBDIR)` as upstream installs
  it in its LIBDIR (the GNUmakefile's `LIBTOOLS`), and copied to the
  build tree's `build/lib/poroff` for vgrind; `make case` runs the
  reference's from its `ucblib` (`REFLIBTOOLDIR`).
- `RoffInput.FileStatus`, through pounix's new
  `UnixFiles.FileStatus(fd)` (pounix's Phase 16, #5a), for `=M` of
  standard input; `tools/normalize` makes `.ds =M` a fixed token, the
  time a checkout gives a case's file.
- Compared with the reference on Fedora (`LC_ALL=C.UTF-8`): 15
  languages over 14 samples, plain and `-x` (420 runs), and every
  upstream source file as C, C++, sh and Pascal (1044 runs), the same
  but for #1b in `tbl/t8.c` and `tbl/tu.c`; tab widths after every
  kind of UTF-8 and invalid byte; a vgrindefs of its own exercising
  `tc=`, `@`, empty fields, `\:`, `oc`, `id`, `pl`, `px`, `tl` and
  every operator of the expressions; and the options, alone and
  together.
- 63 cases in `test/cases/vfontedpr`, 19 of them `.differs` (#1b,
  #2b, #3b, #4b, #6b, the bad option, #9b's statuses, and decision
  11's fixes: a second standard input, an expression's string or
  alternative of more than 127 bytes, a leading `|`, `$` at a last
  line with no newline), listed in `docs/user/differences.md`.
  `make test` passes, valgrind is clean on the 63, and `make compare`
  gives 563 of 576 as before (the other thirteen agreed). The tests
  pass on the five x86 BSD hosts, each with pounix's Phase 16
  installed.

#### Phase 16.1, chunk 3: vgrind (Done)

The survey of `vgrind.sh` and `vgrind.1.in` (2026-12-16, the
reference on Fedora):

- The pipeline is `vfontedpr args | troff -i -t troffopts macros - |
  dpost dpostopts | lp lpopts`; with `-t`, troff's ditroff is the
  output (no dpost, no lp); with `-f`, `vfontedpr args | cat macros
  -`, the macros then the filtered text. `TROFF`, `VFONTEDPR`,
  `TMAC_VGRIND` and `LP` override the commands (`LP`'s base name must
  be `lp` or `lpr`: "unknown print program", status 1).
- Options (getopts `2d:fh:l:no:P:s:tT:wWx`): `-2` gives vfontedpr
  `-2` and dpost `-p l`; `-d` (tested readable first: "-d nofile:
  file not readable"), `-h`, `-l`, `-n`, `-s` and `-x` go to
  vfontedpr, `-w` as its `-t`; `-o` and `-T` go to troff; `-P`
  names the printer; `-W` does nothing. "bad option -z" and "missing
  argument to option -d", status 1. `-f` is incompatible with `-2`,
  `-P` and `-t`, and `-t` with `-2` and `-P`, said in that order.
- Printing: with `-P`, `lp -dprinter` (or `lpr -Pprinter`); else, if
  standard output is a terminal and `lpstat -d` names a default
  printer, that one; else the PostScript is the output. `lpstat -d`
  is run whenever vgrind may print (not `-t`, `-f`), even when
  standard output isn't a terminal, and its standard error isn't
  redirected.
- The index: with `./index` present, troff gets `-rx1` (the macros
  `.tm` each function's name, file and page) and its standard error is
  appended to what is kept of the old index, which is then sorted
  `-dfu +0 -2` into `index`. The old entries of the files formatted
  are meant to be removed first, but the sed lines are `/ 'a.c'
  'b.c' /d`, the names quoted and joined (`for i in "$files"`), so
  none is ever removed, and `sort -u` keeps the first of equal keys,
  the old entry: a function that moved keeps its old page.
- Everything goes through `eval`: a `'` in `-h`'s header or a file's
  name breaks the command (#8a passes them as they are). `-d ''`
  passes the `[ -r ]` test and its empty name vanishes, so vfontedpr
  takes the next argument for its file.
- The status is the pipeline's last command's (dpost's, lp's, or
  troff's with `-t`); with `./index`, `rm`'s, 0; with `-f`, `cat`'s,
  so 0 when vfontedpr fails ("no entry for language").
- The man page's macro path `/usr/ucblib/tmac/` is upstream's
  MACDIR; `-d`'s default is written `/usr/lib/vgrindefs`, where the
  file is LIBDIR's.

The user's choices (2026-12-16):

- **#1a**: the programs are joined as a shell joins them, each
  reading the one before's output directly, through pounix's new
  `UnixProcesses.SetInputFrom` (pounix's Phase 17).
- **#2b**: `lpstat -d` is run only when standard output is a
  terminal and `-P` isn't given, its standard error thrown away; if
  it can't be run, there is no default printer.
- **#3c**: the status is that of the first program that fails, or 0,
  in every mode (with `-f`, vfontedpr's).
- **#4a**: `-d ''` is "-d : file not readable", status 1.
- **#5a**: an old index entry is one of a named file's when its second
  field is that name, compared as it is.
- A program that can't be run says "vgrind: path: message", status
  127, as roffbib does; under `-f`, macros that can't be read are
  said so, status 1, and the text follows, as `cat` gives it.
- The man page: installman gives `/usr/ucblib/tmac/` as MACDIR, and
  `-d`'s default names LIBDIR's `vgrindefs`.

What was done (2026-12-16, poc 0.20.0, pounix 9d4b4f7, its Phase 17):
`src/vgrind.Mod`, the script as a program, with `man/man1/vgrind.1.in`
(installman's MACDIR mapping added). Its 36 cases in
`test/cases/vgrind` (a fake `lp` and `lpr` for printing, `.files` for
the index) match the reference apart from the five `.differs` ones
(#3c's `lang-unknown`, `no-vfontedpr` and `no-troff`, `f-no-macros`,
#5a's `index-old`), and the corpus's three vgrind runs over
upstream's own sources are the same as the reference's (`make
compare`: 566 of 579, the other thirteen agreed). valgrind is clean.
One thing the user hadn't been shown: when a program can't be run,
heirloom's still runs those after it (troff's empty ditroff, 50
bytes), and poroff's runs none. pounix's Phase 17 was installed on
the five x86 BSD hosts from an archive of its working tree after its
tests passed there, and poroff's tests pass there.

### Phase 16.2: picpack, mpm and dhtml (Done, 2026-12-16)

#### Phase 16.2, chunk 1: picpack (Done, 2026-12-16, poc 0.20.0)

The survey of `picpack/picpack.c` (2026-12-16, the reference on
Fedora):

- Each input file is read twice: first for its picture requests, each
  picture put out once across all the files, as `\!x X InlinePicture
  name size` and its lines each begun `\!`, backslashes doubled, a
  newline added to a last line with none; then the file is copied.
  Standard input is copied to a temporary file in `/var/tmp` first.
- A request is a line beginning with a key (`.BP`, `.PI`, or `-k`'s
  list, at most ten); the name is the second word, cut by strtok at
  `(`, but strtok skips the `(`s a word begins with and the C keeps
  its cut and not its start, so `(p.ps` stays whole. A line beginning
  with two keys is read once for each.
- A picture that can't be opened is warned of unless `-q`; a
  directory's fstat size is put out with no bytes. An input that
  can't be opened ends picpack, status 1, unless `-I`, when the C
  reads through a null `FILE` and crashes. A name over 99 bytes
  overruns a buffer.
- The reference dpost can't read picpack's output (the byte it drops
  after `InlinePicture`, Phase 6.1, chunk 3); poroff's dpost sets it.
- picpack.1 says the default keys are `.Bp .PI`, and has "RunNmning".

The user's choices (2026-12-16):

- **#1a**: the C's name-cutting rule kept exactly.
- **#2b**: a line that begins with two keys is read once, by the
  first.
- **#3b**: a directory named as a picture is "can't read picture
  file", unless `-q`.
- **#4b**: any number of keys, with or without `-I`, with no message.

What was done (2026-12-16, poc 0.20.0): `src/picpack.Mod`, each
input held in memory in place of the temporary file, with
`man/man1/picpack.1` (its two typos corrected, marked). Its 27 cases
in `test/cases/picpack` match the reference apart from the five
`.differs` ones (`twokeys`, `dir`, `manykeys`, and decision 11's
`longname` and `nofile-i`). `picpack | troff -ms -mpictures | dpost`
sets the pictures where they are asked for. valgrind is clean, and
the tests pass on the five x86 BSD hosts (2026-12-16).

#### Phase 16.2, chunk 2: mpm (Done, 2026-12-16)

mpm (`mpm/*.cc`, the Lucent Public License 1.02) is `pm`, the page
maker `-mpm` runs its output through (`.pi`). The survey (2026-12-16,
the reference on Fedora):

- pm reads troff's ditroff, cuts it into slugs (a line's text, a
  space, a page break, the `x X` commands `-mpm`'s macros put out),
  groups them into ranges (floats, footnotes, two-column parts, keeps)
  and fills each page to the goal the parameters set, adjusting the
  space between lines; a page less than `-m`'s fraction full is not
  adjusted. It writes `#` lines as it goes (counts, the page's size,
  warnings, `-d`'s trace) that troff's setters ignore.
- On poroff troff's `-mpm` output the reference pm gives the reference
  pipeline's output, but for its `# N characters` line, which counts
  the paths of the fonts' directories.
- With nroff the reference pm crashes (SIGSEGV) on nroff's output and
  nroff exits 1 with nothing.
- `.fp 1 R` followed by tabs and `\"` (in `IZ`) is "Can't load font
  .../devps/M- " and "IZ " in both troffs: the tabs are taken as a
  third argument. groff says nothing.
- pm takes `-d`, `-m`, `-c` and `-w` and ignores any other option;
  several files go on from one to the next (page numbers, counts, and
  the prefix again for each). It grows its buffers with messages
  ("grew input buffer to %d characters", "now slug array can hold %d
  slugs").
- The C's own bugs: a ditroff that ends without a newline in the
  prefix, or in `c`, `C`, `N`, `D` or `#`, loops forever; a long `x`
  line is cut at 4096 bytes; a `D~` with many points overruns 50
  bytes; the unknown character's message reads before its buffer;
  movefloats holds at most 1000 ranges; justify's
  `height()*excess` can overflow 32 bits.

The user's choices (2026-12-16):

- **#1a**: pm installed in `$(LIBEXECDIR)`, as vfontedpr is, and
  `-mpm`'s `.pi` put back, naming it there.
- **#2b**: `.if t .pi ...`, so `nroff -mpm` gives nroff's output
  unpaged, where the reference gives nothing.
- **#3b**: the tabs on `IZ`'s `.fp 1 R` line made spaces (marked
  "poroff (2026-12-16)"), so there is no font message.
- **#4b**: the two messages of a buffer grown dropped; every other `#`
  line kept.
- **#5a**: several input files keep the C's carried-over state.
- **#6b**: an unknown option an error, as vfontedpr's are; `-` alone
  is standard input.
- **#7b**: justify's `height()*excess` in 64 bits; the rest of its
  arithmetic as the C's (a float divided by `hsp` in single
  precision, then `+0.5` in double, truncated).
- **#8a**: pm's cases are ditroff `.in` files. The reference's
  `# N characters` is made poroff's by `tools/normalize`, not
  `tools/reffix` as first written here: the count is of pm's input,
  which differs by the length of the fonts' paths in either
  direction, so both sides' count becomes `@N@`.
- pm has a man page of its own (none upstream), `man/man1/pm.1.in`.

Done (2026-12-16, poc 0.20.0, on Fedora):

- `src/PmSlug.Mod` (slug.cc, misc.cc: reading the ditroff into
  slugs), `src/PmRange.Mod` (range.cc, queue.cc's queues: ranges and
  streams), `src/PmPage.Mod` (page.cc, queue.cc's mergestream: the
  page maker) and `src/pm.Mod` (page.cc's main), installed in
  `$(LIBEXECDIR)` (`LIBTOOLS`), with `data/tmac/pm.in`'s `.if t .pi
  @LIBDIR@/pm` and `IZ`'s spaces (#1a, #2b, #3b), and
  `man/man1/pm.1.in` (its path mapped by `tools/installman`), under
  the Lucent licence since its list of macros is mpm/README's.
- The reference's bugs found and fixed (decision 11), each in its
  module's header: the end of a file without a newline in the first
  `x` lines, in a `C`, `N`, `D` or `#` line, or after a motion's
  digits, loops for ever, adding bytes of 255 (checked: the reference
  hangs on `pm/nonl-prefix`, and on `nonl-d`, `nonl-hash` and
  `nonl-cc` dies of SIGSEGV as its buffer grows); an `x` line of
  4096 bytes or more is read in pieces, the rest as ditroff
  (`pm/longx`); a byte that begins no UTF-8 character after `c` sends
  mblen past its buffer (`pm/utf8-bad`); a `D` line read past its
  end; a TM slug's text searched past its buffer; the unknown
  character's message reading before its buffer; movefloats' 1000
  ranges; the end of the input inside a `US`, `BF`, `UF`, `PT` or
  `BT` (a null pointer); an empty two-column chunk (a null pointer);
  and fixslugs' warning giving four values to three `%d`s.
- `tools/normalize`: pm's installed path in its messages is `@LIB@`,
  and `# N characters` `# @N@ characters` (#8a). `tools/reffix`: the
  reference troff's "Can't load font .../devps/<c>; line N, file
  .../tmac/pm" and its `IZ ` line are dropped (#3b), and pm's two
  growth messages with the blank line before each (#4b).
- 32 cases in `test/cases/pm` (23 made by the reference with `make
  case`, nine `.differs`: #6b's `badopt`, `badopt-after`,
  `stdin-dash2`, and decision 11's six above); `test/cases/troff/pm-eq`
  is paged now (still `.differs`, by its `EE` strings); seven `-mpm`
  runs in `test/corpus.txt` (tbl's `tbl.doc` and four podoc ms files
  through troff, two through dpost), all the same as the reference's.
- Verified on Fedora: `make test` passes; `make valgrind VGTOOLS=pm`
  is clean on 32 of 32; `make compare` gives 573 of 586, the other
  thirteen agreed, as before.
- The hosts (2026-12-16): the first run failed troff's `pm-eq` on all
  six, since `make test` didn't build `build/libexec/poroff/pm` before
  troff's cases (Fedora had it from earlier builds); the GNUmakefile now
  makes troff's cases depend on it, as vgrind's do on vfontedpr. With
  that, `make test` passes from a clean tree on Fedora, and on the five
  x86 BSD hosts and Debian arm64 (pounix 9d4b4f7 installed there first, its
  tests passing).

#### Phase 16.2, chunk 3: dhtml (Done, 2026-12-16)

dhtml (`troff/troff.d/dhtml`: main.c, dhtml.l, tr_out.c, char.c,
lib.c, bst.c; Carsten Kunze's BSD 2-Clause licence) sets `troff
-Thtml`'s ditroff as HTML5. The survey (2026-12-16, the reference on
Fedora):

- poroff's troff already gives the reference's `-Thtml` ditroff;
  upstream's `devhtml/CHAR`, the character names' HTML, was missing
  from `data/font/devhtml`.
- `\X'ULink URL'` makes no link: the catch-all rule matches the whole
  line, more than `ULink`'s, so the URL is lost and only the `</a>`
  written. `Link` and `Anchor` work.
- The `-t` title, link targets and anchor names are written without
  escaping; text is escaped through `CHAR`.
- A gap is `<p style="heigh: Npx"></p>`, "heigh" a typo and N in
  troff's units (2160 an inch), so browsers ignore the style.
- The font and size spans are never closed at the end, and a held
  `` ` `` or `'` is lost there.
- `</title>` and `</head>` are on one line (a `printf` lacking its
  newline).
- The wrong-device message runs its sentences together
  (`"ps".Please`).
- Going back to R or S closes the size span and opens no other: the
  rest is set at 1em until the size changes again (#8).

The user's choices (2026-12-16):

- **#1b**: `\X'ULink URL'` makes `<a href="URL">`.
- **#2b**: `&`, `<`, `>` and `"` escaped in the title, link targets
  and anchor names.
- **#3b**: `height`, in px at 96 an inch from `x res` (2160 if none),
  rounded; the large gaps at page ends accepted.
- **#4b**: at the end, a held quote put out and the size and font
  spans closed before `</body>`.
- **#5b**: a newline between `</title>` and `</head>` (answered
  after the rest, the same day).
- **#6b**: a space after the full stop in the wrong-device message.
- **#7a**: a hand-written scanner with flex's longest match and its
  copying of unmatched bytes, not flex's tables.
- **#8b**: after a change back to R or S, the size's span opened again
  (raised after the first version was done).

Done (2026-12-16, poc 0.20.0, on Fedora):

- `src/dhtml.Mod`, its header saying what of the C it keeps and where
  it differs; `data/font/devhtml/CHAR`, upstream's; and
  `man/man1/dhtml.1.in`, upstream's page with its `$FNTDIR` mapped by
  `tools/installman`, a paragraph on `Anchor`, `Link` and `ULink`, and
  its BUGS without the links (marked "poroff (2026-12-16)").
- `tools/reffix`: the reference's `heigh: Npx` becomes poroff's
  `height:` with N at 96 an inch, from 2160, which every `troff
  -Thtml` gives (#3b), and its `</title>  </head>` two lines
  (#5b). `tools/dhtmlsizes` takes the size spans out of dhtml's HTML,
  a setter (` ==> `) for the corpus's dhtml runs, since #8b's spans
  can't be made from the reference's output: with them gone, the runs
  are compared on all else (a font changed in poroff's output is
  still caught, checked by hand).
- 16 cases in `test/cases/dhtml` (nine made by the reference with
  `make case`, seven `.differs`: `links`, `title` (#1b, #2b), `spans`,
  `quote-end` (#4b), `device` (#6b), `sizes` (#8b) and `res`, with `x
  res 72`); 26 dhtml runs in `test/corpus.txt` (the 24 man pages
  through `troff -Thtml -mandoc`, and two podoc ms files, one with
  `-t`), 12 the same as the reference's and 14 the same when set.
- Verified on Fedora: `make test` passes; `make valgrind VGTOOLS=dhtml`
  is clean on 16 of 16; `make compare` gives 599 of 612 (23 of them when set), the other
  thirteen agreed, as before.

### Phase 16.3: ta, otfdump and otf_info (Done, 2026-12-17)

ta (`troff/ta`, ta.c with draw.c; CDDL) previews ditroff on a
terminal, and otfdump (`troff/troff.d/otfdump.c`; CDDL), installed by
upstream as `otf_info`, prints what troff reads from an OpenType or
TrueType font. The user's choices (2026-12-16):

- **#1b**: ta reads its commands between pages from `/dev/tty`, as
  `more` does, not from its standard error; `!cmd` runs through
  `/bin/sh` (pounix).
- **#2b**: an unknown ta option is an error, with a usage message and
  exit status 2.
- **#3b**: ta's "unknown input character" message ends with one
  newline, and ta exits with 1 after it.
- **#4a**: a man page for ta, poroff's own (upstream has none).
- **#5a**: RoffOtf gets a hook, `dumper`, that otf_info sets, as
  otfdump.c builds otf.c into itself with `DUMP` defined; troff and
  dpost stay the same byte for byte.
- **#6a**: a bad option's message names the command by its bare name,
  through RoffGetopt, as poroff's other tools do (the reference gives
  argv[0]'s path).
- **#7b**: "cannot open" and "cannot read" give the system's reason.

ta's further choices (2026-12-16, after its survey):

- **#1b** (of these): ta waits between pages only when its standard
  output is a terminal, as `more` does; otherwise every page goes out,
  as with `-w`. With no `/dev/tty` to read it stops, as the reference
  does when it can't read its standard error.
- **#2b**: `!cmd`'s input is the terminal through pounix's new
  `UnixProcesses.SetInputFile` (pounix's Phase 18), the shell run as
  `sh` (the C's `-sh` makes some shells a login shell).
- **#3a**: an `n`, `#` or `x` line at the end of the input, which the
  reference loops on forever, ends there.
- **#4b**: a `C` at the end of the input prints nothing (the C's
  static `previ`, 0 at first, matched the empty name and printed `-`).
- **#5b**: "unknown drawing function" ends with one newline.
- **#6b**: `-o` and the `o` command take any number of ranges (the C
  ignored those past ten, and wrote past its array at ten).
- **#7b**: "can't open FILE" gives the system's reason.
- **#8b**: `-` is standard input wherever it is, the first argument
  too (the C took a first `-` as an option and ignored it).
- **#9b**: `t` and `D` lines of any length (the C read 4095 bytes at a
  time and took the rest of a longer line as commands).

Decision 11's fixes for ta, made without asking: the five-deep state
stack's push past its end, `pgnum` and `pgadr` (40 pages) written
past their ends, and the digit and `H` cases' reads past the end of
the input.

#### Phase 16.3, chunk 1: otf_info (Done, 2026-12-16, poc 0.20.0)

- `src/otf_info.Mod`, from otfdump.c 1.15, its options `-c`, `-k`,
  `-n` and `-s` (all four by default), each line begun with the file's
  name when there are several fonts; `RoffOtf.Dumper`, whose methods
  RoffOtf calls where otf.c has `#ifdef DUMP` (the PostScript name,
  each character's width, each kerning pair before troff drops those
  that convert to 0, each single substitution); `RoffDev.Plain`,
  otfdump.c's `devinit` (unitwidth 1, `res` 72000); RoffGetopt's
  message named by `RoffDiag.name` when set (#6a).
- `man/man1/otf_info.1`, upstream's otfdump.1 with a paragraph on its
  units, its lines with several fonts and its exit status (marked
  "poroff (2026-12-16)").
- `tools/mkotftests` makes `test/otf/laysubst.ttf`, single
  substitutions of formats 1 and 2 under two features, which the C
  reads as poroff does; `test/RoffOtfDumpTest.expected` made again by
  `tools/mkotfdump` with it.
- 24 cases in `test/cases/otf_info`, 20 made by the reference with
  `make case` and four `.differs`: `nonexist`, `directory` (#7b),
  `nullsubst` (decision 11's and the required feature's fixes, Phase
  5.3) and `ttfhmtx` (G2).
- The oracle: otfdump.c built against `tools/afmdump.patch`'s otf.c
  and afm.c (copied beside them, since its quoted `#include` finds
  its own directory's otf.c first), so the agreed RoffOtf differences
  are made in the C too. On Fedora poroff's otf_info gives the same as
  that build on all 97 fonts of `test/otf` (but the two directories,
  #7b) and on 1031 fonts under `/usr/share/fonts` and a user's
  fonts, but one: Crimson Text Bold Italic's `cedilla` of 30098 font
  units, which the C's int overflows to -28155 (Phase 5.2's #1, 64
  bits). Against the unpatched reference 25 of the 97 differ, each by
  an agreed RoffOtf difference or #7b; it crashes on three.
- `tools/checkmodules` takes an underscore in a module's name.
- Verified on Fedora: `make test` passes (troff's and dpost's cases
  unchanged); `make valgrind VGTOOLS=otf_info` is clean on 24 of 24;
  `make compare` gives 599 of 612 (23 of them when set), the other
  thirteen agreed, as before. The tests pass on the five x86 BSD
  hosts.

#### Phase 16.3, chunk 2: ta (Done, 2026-12-16, poc 0.21.0)

ta's last choices (2026-12-16, raised while it was written):

- **#1b**: the `n` and `w` lines write only on pages that are shown
  (the C's `-o` stops them as it stops the text).
- **#2b**: each page is checked against the `-o` list when ta isn't
  waiting, so `-o` shows only the pages listed, with no blank lines
  for the others (the C's list is checked only after a page it waits
  on, so with `-w` every page went out).
- **#3b**: a wiggle (`D~`) takes all its points (the C's `x[50]`).
- **#4b**: going back (`-N`, `p`) is within the file being read; the
  page table starts again with each file, as the C's `np` does not.
- **#5b**: an interrupt ends ta in the usual way, after `!cmd` too
  (the C's `done()` after a shell command is gone).

- `src/ta.Mod`, from ta.c and draw.c (CDDL): the input of any line's
  length, the state stack, `-o`, `-d` and `-w`, the commands between
  pages read from `/dev/tty` when standard output is a terminal, and
  draw.c's lines, circles, ellipses, arcs and wiggles as dots, its
  floats rounded as the C's are (`RoffReals.Single`).
- Decision 11's fixes besides those above: `-o`'s and `o`'s list
  (the C's `olist[20]`) and the page table grow as needed; a
  wiggle of an odd count of numbers takes 0 for the last (the C
  read past them); `sscanf`'s missing values are 0; a `t` line with
  no newline, or ending in `\` or a short `\(`, stops at its end;
  nothing is read past the end of the input after a digit, `c`, `t`
  or `D`; `p` past the table says "you can't".
- `man/man1/ta.1`, poroff's own (BSD 3-Clause).
- 49 cases in `test/cases/ta`, 23 made by the reference with `make
  case` (two of them the corpus's pic and tbl ditroff, with the font
  paths made bare names), 26 `.differs`.
- The corpus: a `ta -w` run for each of its 75 dpost runs, 74 the
  same as the reference's, the other `tbl.doc` under `-mpm`, whose
  "unknown input character" is the agreed #3b.
- Verified on Fedora (poc 0.21.0, the libraries rebuilt with it):
  `make test` passes; `make compare` gives 673 of 687 (23 of them
  when set), the other fourteen agreed; `make valgrind` is clean
  over every tool's cases (ta's 49 of 49).
  The tests pass on the five x86 BSD hosts and Debian arm64, which now
  have poc 0.21.0, with pounicode, pounix (its Phase 18's working
  tree), pofonts and poDateTime rebuilt with it there, their own tests
  passing.

At 844dcd7 the tests pass on the six (2026-12-17, poc 0.21.0, FreeBSD arm64
with pounicode, pounix af60681, pofonts and poDateTime built again with
it there, their own tests passing first): with Phases 16.1 to 16.3
done, every upstream tool poroff ports is ported. Phase 16.4 waits
until the user asks for it.

### Phase 16.4: A ditroff-to-PDF writer (Done, 2026-12-18)

- On Phase 6.1's ditroff reader and Phase 5's fonts, retiring
  `ps2pdf` from the pipeline.
- Begun at the user's request (2026-12-17). Survey (2026-12-17):
  - dpost's reading is apart from its writing in part already:
    RoffDitroff and RoffScan read ditroff, DpostFont loads the fonts
    (AFM, OpenType through RoffOtf), and DpostSupply reads the fonts
    of `x X SupplyFont` (PFA, PFB, CFF, TrueType). The rest of what
    a PDF writer needs to understand is in `src/dpost.Mod`: the
    encodings and sub-fonts, `\D`'s shapes (draw.c), colors, paper
    and boxes, the PDF marks and links, pictures.
  - devps's fonts are all PDF's standard fourteen (Times, Helvetica,
    Courier, Symbol, ZapfDingbats), so a document in them needs no
    font embedded. A font mounted by its path (OpenType, TrueType)
    or supplied must be embedded; pofonts' `OpenTypeSubset` and
    `OpenTypePS` make subsets of it (Phase 17.2's work, for PDF).
  - What PDF can't say: `x X PS`, `PSSetup`, the PostScript in
    `BeginPath`'s and `DrawPath`'s text, and EPS pictures
    (`x X PI`, `InlinePicture`).
  - polout writes PDF, but its writer comes from Lout's z48.c (GPL
    3); its own additions (images, the PostScript interpreter, the
    painting device, gs for EPS) are GPL 3 too, as polout's new code.
    polibz (`Zlib`, the system's zlib) compresses its streams.
- The user's choices (2026-12-17, "#1a #2a #3a #4b #5a #6a #7a #8a
  #9a #10a"):
  - #1a: the tool is `dpdf`, beside `dpost` and `dhtml`.
  - #2a: dpost's reading and its state that isn't PostScript move to
    shared modules, PostScript and PDF two writers behind them, as
    troff and nroff share TroffDev; dpost's output stays the same,
    byte for byte.
  - #3a: the PDF writer is new code in poroff, BSD 3-Clause, polout
    read only as a guide; what comes from dpost stays CDDL.
  - #4b: the standard fonts are embedded, from the URW base35 fonts
    (as ps2pdf does), found through a setting or a variable (to
    settle when chunk 3 reaches it, with where each host keeps them).
  - #5a: OpenType and TrueType fonts embedded as subsets
    (`OpenTypeSubset`), a supplied Type 1 font whole (amended by
    chunk 4's #2b: Type 1 fonts too as subsets, chunk 4a, part 2).
  - #6a: an EPS picture made a PDF form by gs, as polout's
    LoutPDFForm does; `x X PS` and `PSSetup` warned of and left out;
    `DrawPath`'s usual operators understood.
  - #7a: `x X PI` takes JPEG and PNG too, known by their first bytes.
  - #8a: streams compressed with Flate through polibz, a new library
    for poroff, to be installed on the six and Debian arm64.
  - #9a: case tests byte for byte (with an option leaving streams
    uncompressed), and `make compare` on Fedora setting the corpus's
    dpost documents both ways, `dpost | ps2pdf` against `dpdf`, by
    `pdftotext` and by gs's pixels.
  - #10a: when dpdf is done, podoc's `--pdf-engine=poroff` (on its
    devel branch) uses it in place of `dpost | ps2pdf`.
    Done (2026-12-18) in podoc's f36559a, on its devel branch (its
    Phase 35, decisions 132 and 133): dpdf by default, `DPDF` naming
    it, `-V poroff-pdf=ps2pdf` keeping `dpost | ps2pdf`, and PDF, PNG,
    JPEG, SVG, EPS and PS images given to `.BP` as they are.
- Chunks: 1, the shared core, dpost unchanged; 2, text in the
  standard fonts; 3, embedded fonts; 4, drawing, colors and paper;
  5, marks and links; 6, pictures; 7, the corpus and the hosts.

#### Phase 16.4, chunk 7: the corpus and the hosts (Done, 2026-12-18)

A survey (2026-12-18, on Fedora, gs 10.06.0, poppler 26.01.0): each of
the corpus's 75 dpost runs, its ditroff from poroff's own tools, set
by `dpost | ps2pdf` and by `dpdf` (dpost's `-e4` warned of and passed
over), and the two PDFs compared:

- Drawn by `pdftoppm -r 50 -gray`, every page of every run agrees
  within 25% grey, but for 1.1% of one page of the troff manual
  (`doc/troff`, its page 25) and 0.04% of one of `test/tbl`'s.
- By `pdftotext -raw`, the characters (order and spaces aside) are
  the same once ps2pdf's ligatures (U+FB00 to U+FB04) are spelled out
  and its U+2206 taken as U+0394, but in four runs, where dpdf gives
  Symbol's glyphs their Unicode codes and ps2pdf private ones
  (`registerserif` U+00AE for U+F6DA, `copyrightserif` U+00A9 for
  U+F6D9, `trademarkserif` U+2122 for U+F6DB, `radicalex` U+203E for
  U+F8E5) or another (`Omega` U+03A9 for U+2126), and doc/just's two
  pilcrows, which neither gave a code. The 1.1% of the troff manual's
  page 25 is not dpdf's: its lines with `x X Track` are where they
  differ, dpost's `ashow` adding the tracking in PostScript's
  arithmetic, so its glyphs drift up to 0.07 points from troff's
  places, where dpdf puts them, and at 50 dots an inch that moves a
  glyph across a pixel's edge; drawn at 600 dots an inch the page is
  the same.
- The one run with no PDF from dpdf, `tbl tbl.doc | troff -mpm`,
  stops both, and the reference dpost, with "unknown input character
  51 )".
- `pdftotext -layout` differs in most runs, its columns placed by
  positions a fraction of a point apart; it is no measure.

Fixed (2026-12-18): a glyph of an embedded single-byte font whose
name no table knows (Linux Libertine's `pilcrow`) had no ToUnicode
entry; its text now comes from the font's cmap, as a CIDFont's did
(`DpdfFonts.CodeText`). `tools/mkembedtests` gives `tiny.otf` a
`pilcrow` glyph at U+00B6, and `test/cases/dpdf/tounicode-cmap`
sets it; turning the fallback off fails that case. The three cases
embedding `tiny.otf` change only in its subset's tag, length and the
offsets after it.

A character in no font (the user's choice, 2026-12-18, "#1b"):
heirloom's dpost leaves a character out without a word when neither
the font set nor a special font has it (`put1s` finds no name, or
`put1` no font), and poroff's dpost and dpdf did the same. The
choices were #1a, keep the silence; #1b, warn once for each name in
each font, "character NAME is in no font: left out", exit status 0;
#1c, warn every time. The user then had the font set's name added:
"character NAME is in no font (font F): left out". Done (2026-12-18,
on Fedora): `DpostCore.NoFont` and `NoFontCode` warn, keyed by the font's
name and the character's; both programs' `Put1` says whether it set the
character. Tests: `test/cases/dpost/char-missing` (`.differs`) and
`test/cases/dpdf/char-missing`; the warnings now in eight of dpost's
cases (`afm-e1` to `afm-e5`, `afm-text`, `afm-vectors`, `specials`,
each `.differs`) and dpdf's `charlib-ps`. The output is the
reference's in each, and listed in `docs/user/differences.md`. In
`make compare` (673 of 687, as before), the troff manual in TeX Gyre
(run 6, already agreed) now warns of `ps`, `-+` and `pp`, in no font
there, which the reference's dpost drops silently too. `make test`
passes and `make valgrind VGTOOLS="dpost dpdf"` is clean.

Fixed (2026-12-18), a fault of the cmap fallback above, found by the
first run of `tools/pdfcompare`: URW's StandardSymbolsPS maps its
glyphs in its (3,1) "Unicode" cmap by their codes in the Symbol
encoding, so Symbol's glyphs with no Unicode name took those codes as
their text (`parenleftex`, `\(br`, copied as U+00E7, "ç", in many of
the corpus's runs). The fallback now asks the cmap only of a font with
the standard encoding, not Symbol or ZapfDingbats. `tools/mkurwtests`
gives the test StandardSymbolsPS.otf such a cmap, and
`test/cases/dpdf/corpus-tbl-mid-sq` fails without the fix.

The comparison, the user's #9a, as a tool (2026-12-18, on Fedora, gs
10.06.0, poppler 26.01.0): `make pdfcompare` (`tools/pdfcompare`,
`UPSTREAM` upstream's source tree) sets the corpus's dpost runs with
poroff's tools, through `dpost | ps2pdf -sPAPERSIZE=letter` (ps2pdf's
paper is otherwise the locale's, where dpost's is letter) and `dpdf`,
and `tools/pdfsame` compares the two PDFs: their characters, order and
spaces aside, ps2pdf's ligatures and private codes taken as dpdf's
codes and a control character (C0 or C1, ps2pdf's code for a glyph it
has none for) as any; and their pages drawn in grey at 50 dots an
inch, a pixel differing when its greys are more than a quarter apart
and neither is matched so by a pixel next to the other. A run is the
same when its pages are as many, no character differs and no page has
more than 20 pixels in ten thousand differing; the runs expected to
differ are in `test/pdfcompare.expected` (only the `-mpm` run). All
75 runs pass: 74 the same (the most pixels any page differs by is 5
in ten thousand, the troff manual's page 13), and the `-mpm` run as
expected. Comparing two different tables of `test/tbl` gives 134
characters and 31 pixels in ten thousand, so the measure bites.
`make test` passes and `make valgrind VGTOOLS=dpdf` is clean (122
cases, 123 runs).

Tracking (the user's choices, 2026-12-18, "#1a #2a"): dpost shows a
string with `ashow`, adding `x X Track` to each glyph's PostScript
width, so its glyphs drift from troff's places (up to 0.07 points on
the troff manual's page 25) until its next absolute move; the
reference's dpost does the same. #1a: dpdf keeps placing every glyph
where troff put it, passing over `x X Track` (#1b would have copied
dpost's strings and drift with `Tc`). #2a: dpost keeps upstream's
drift, an upstream quirk, not a memory bug (#2b would have fixed it,
a difference from the reference).

The hosts (2026-12-18, poc 0.21.0): at 35b1544 the tests pass on the
six, FreeBSD arm64 with polibz 41f9ec9 and pofonts 966cb54 installed for it
that day (each from a `git archive`, its tests passing there first);
OpenBSD i386 skips dpdf's four SVG cases, its rsvg-convert 2.40.21 older
than they need. Chunk 7 is done, and with it Phase 16.4; #10a,
podoc's `--pdf-engine=poroff` through dpdf, is podoc's work.

#### Phase 16.4, chunk 6: pictures (Done, 2026-12-18)

Besides the overall #6a and #7a (EPS through gs as a PDF form, `x X
PS` and `PSSetup` warned of, JPEG and PNG), the user's choices
(2026-12-17, "#1a #2a #3b"), each format known by its first bytes
(`%PDF-`; `<svg`, or `<?xml` with an `<svg` element):

- #1a: a PDF picture is placed as a form made of one of its pages,
  chosen by the field of `x X PI` that chooses a PostScript picture's
  page. Full PDF is read: a cross-reference table or stream, object
  streams (PDF 1.5) and their Flate data through polibz, since
  pdfTeX's, cairo's and Office's PDFs use them (rsvg-convert's
  output on Fedora does). EPS through gs takes the same reader.
- #2a: an SVG picture is made a PDF by `rsvg-convert -f pdf`, found
  on `PATH`, and placed as a PDF picture; without rsvg-convert it is
  warned of and left out, as EPS is without gs.
- #3b: dpost takes PDF and SVG pictures too, each made EPS by an
  outside program (to settle when the chunk reaches it: gs's
  `eps2write` or poppler's `pdftops -eps` for PDF, `rsvg-convert -f
  eps` for SVG), warned of and left out without one. A difference
  from the reference, to be listed in `docs/user/differences.md`
  with its test.

The chunk has four parts: (1) the shared reading of `x X PI`, a PDF
reader, and PDF, EPS and PostScript pictures placed as forms; (2)
JPEG and PNG; (3) SVG; (4) dpost's PDF and SVG (#3b).

##### Phase 16.4, chunk 6, part 1: PDF, EPS and PostScript (Done)

Done (2026-12-17, poc 0.21.0, on Fedora):

- `src/DpostPicture.Mod` (CDDL, from dpost's `picture`): the parsing
  of `x X PI` and `x X InlinePicture` that dpost and dpdf share, so
  their messages are the same; dpost's output is unchanged (its 183
  cases).
- `src/PdfRead.Mod`: a PDF reader, cross-reference tables and
  streams (with PNG predictors), `/Prev` updates, object streams,
  Flate through polibz, and, when the cross-reference is damaged, the
  file scanned for its objects, as gs and poppler do. An encrypted PDF
  is warned of and left out. A page becomes a form: its resources and
  contents copied with every object they reach, its box the CropBox
  within the MediaBox, turned by `/Rotate`.
- `src/RoffPipe.Mod`: a program run with its input and output on
  pipes, read and written without blocking.
- `src/DpdfPicture.Mod`: a picture known by its first bytes; EPS and
  PostScript made PDF by `gs -sDEVICE=pdfwrite` (found on `PATH`),
  given on its standard input the page dpost would copy in, the
  page's size the bounding box's, as `-dEPSCrop` makes it, an error
  in the picture caught so gs reads all of it and then fails; then
  read as a PDF. The same bytes and page are one form, whatever the
  file's name.
- dpdf places the form as dpost's `ps_include.ps` places the
  picture: the box's corners through the inverse of the page's
  matrix, the frame filled at the larger or both scales, `l`, `r`,
  `t`, `b`, `a`, `o`, `w`, `s` and the angle, and the outline drawn
  in the page's space. `-O` leaves pictures out. A picture on a page
  `-o` leaves out is still parsed, for its messages, as dpost does,
  but not made.
- Messages: a picture that can't be made is warned of, "picture
  <name> <why>: passed over" (gs not found, ended by a signal, failing
  with its first line of error, its PDF unreadable), and left out,
  where dpost copies a bad PostScript file in for the printer to fail
  on. dpost's own test pictures `multi.ps`, `pages2.ps` and
  `plain.ps` are not valid PostScript, so gs fails on them.
- Checked by hand: the EPS placements (flags `l`, `rtw`, `a45o`,
  `s`, `a`, `a30bl`, a second page with `o`) are the same, pixel for
  pixel at 72 dpi, as `dpost | ps2pdf`'s with the same fonts; a PDF
  of the same drawing places the same as its EPS; Rotate, CropBox,
  an incremental update, transparency and object streams look right;
  `qpdf --check` passes on every output; the output is the same run
  to run, gs's subset names included.
- Tests: `tools/mkpictests` writes `test/pictures` (PDFs with a
  table, with an object and cross-reference stream, updated,
  encrypted and damaged; EPS and PostScript good and bad). dpdf's
  `pic-pdf-*` (place, flags, rotate, xstm, update, damaged, errors,
  reuse, `-O`), `pic-eps-place`, `pic-eps-inline`, `pic-ps-pages`,
  `pic-ps-errors`, and dpost's eleven `pic-*` cases run through dpdf
  (`dpost-pic-*`). The cases whose pictures go through gs give the
  same bytes under gs 10.06.0 (Fedora), 10.07.1 (OpenBSD) and 10.08.0
  (FreeBSD, NetBSD), since dpdf copies only what gs's page draws, not
  its Producer or dates; a marker that skipped them under another gs
  was tried and dropped (2026-12-17).
- `make test` passes, and `make valgrind` is clean on dpdf's 106
  cases and dpost's 183 (Fedora, 2026-12-17). gs runs, so the five x86
  BSD hosts: there `make test` passes, and dpdf's 106 cases,
  the gs ones among them (2026-12-17).

##### Phase 16.4, chunk 6, part 2: JPEG and PNG (Done)

Done (2026-12-17, poc 0.21.0, on Fedora): `src/DpdfImage.Mod`. A JPEG's
data is put in as it is (`/DCTDecode`); a PNG's IDAT data is put in as
it is, with PNG's predictors (`/Predictor 15`), when it is grey, RGB
or paletted with no `tRNS` and isn't interlaced, else it is decoded
(Adam7 too), its alpha made an `/SMask` (a palette's alphas an 8-bit
one) and a grey or RGB `tRNS` a `/Mask`. Under `-d` a PNG is always
decoded, its samples written uncompressed (#9a). Each image is drawn
by a form, so part 1's placing serves. Arithmetic-coded, lossless,
hierarchical and 12-bit JPEGs and damaged PNGs (a critical chunk's CRC
wrong, data cut short, a filter above 4, an unknown critical chunk)
are warned of and passed over; a page but 1 has "no page". Adobe's
CMYK JPEGs take the inverted `/Decode`, and an Adobe RGB JPEG with
transform 0 `/ColorTransform 0`. A picture larger than 1 GiB decoded
is warned of as too large. The test pictures are made by
`tools/mkpictests` (Python with Pillow; the sRGB profile's date
pinned, so they are the same every run), and nine cases
(`test/cases/dpdf/img-*`) place them.

Checked on Fedora: every image's samples, as pdfimages gives them back,
are Pillow's decoding of the picture (the 16-bit ones compared raw),
alpha and keys included; pdftoppm draws the EXIF orientations 3 and 6
as Pillow's `exif_transpose` turns them, and the CMYK JPEG not
inverted; qpdf finds no errors. The direct path (no `-d`) isn't in a
case, since zlib and zlib-ng compress differently, so it was checked
by hand: for the four PNG cases, pdfimages gives the same images as
under `-d`, with `/Predictor 15` used for seven of them. Mutations of
the EXIF 6 matrix and of Paeth's tie-break (`paeth.png`, nine ties
where pb = pc < pa) are caught by the cases. dpdf's 115 cases pass,
`make test` passes and valgrind is clean on dpdf's cases (115 runs).

The user's choices (2026-12-17, "#1a #2a #3a #4a"):

- #1a: a JPEG's EXIF orientation is applied, as viewers and img2pdf
  apply it (pdfTeX doesn't).
- #2a: an ICC profile (PNG's `iCCP`, JPEG's `APP2`) is embedded as an
  `/ICCBased` colour space.
- #3a: PNG's `gAMA`, `cHRM` and `sRGB` are ignored, the samples taken
  as device colour, as pdfTeX and img2pdf take them.
- #4a: the picture's shape comes from its density (JFIF's, `pHYs`),
  so pixels that aren't square come out as the image means them.

##### Phase 16.4, chunk 6, part 3: SVG (Done)

Done (2026-12-17, poc 0.21.0, on Fedora): DpdfPicture makes an SVG
picture PDF through `rsvg-convert -f pdf` (RoffPipe) and places it as
part 1 places a PDF; rsvg-convert takes CSS's 96 px to the inch, so a
`width="3in"` picture is 216 points. The user's choices (2026-12-17,
"#1b #2a #3a #4b #5b"):

- #1b: SVG is known by its content: XML whose first element is
  `<svg` within the first 4 KB, after a byte-order mark, `<?…?>`,
  comments and a DOCTYPE (with an internal subset); a gzipped file
  (`.svgz`) is taken as SVG too, rsvg-convert reading it.
- #2a: a picture read from a file is given to rsvg-convert by its
  path (`-- name`), so its relative references (images, an
  `<?xml-stylesheet?>`) resolve; an in-line picture goes on standard
  input, where rsvg-convert leaves them out. DpostPicture's `Spec`
  gained `file`; dpost's output is unchanged (its 183 cases). A file's
  picture is one form by its name as well as its bytes, an in-line
  one by its bytes.
- #3a: a picture rsvg-convert can't make is warned of and passed
  over, as gs's failures are: "makes rsvg-convert fail: <its first
  line>", "can't be made PDF: rsvg-convert can't be run" (status
  127), or, when the program can't be started, "can't be made PDF:
  start <program>: <errno's text>", the wording part 1 gives gs; a
  page but 1 has "no page 2 (it has 1)".
- #4b: `RSVG_CONVERT` names the program, given rsvg-convert's
  arguments; unset or empty, `rsvg-convert`.
- #5b: librsvg is installed on the hosts and the cases run the real
  program; their expected bytes are Fedora's (rsvg-convert 2.62.3).

Tests: `tools/mkpictests` writes `shapes.svg` (3 by 2 inches, a
viewBox, a half-transparent circle), `shapes.svgz`, `viewbox.svg` (a
viewBox alone), `prolog.svg` (a BOM, a declaration, a comment holding
`<svg>`, a DOCTYPE with an entity), `styled.svg` with `svg.css`, and
`bad.svg` (XML cut short). The cases `svg-place` (scales, flags, an
angle, the same file reused), `svg-styled` (the file's stylesheet
found, the in-line copy's not), `svg-errors`, `svg-bad` and
`svg-noprog` place them. Checked by hand: pdftoppm draws them where
and as the flags say, the styled picture green from its file and
black in-line; `qpdf --check` passes. dpdf's 120 cases and dpost's
183 pass on Fedora.

On the hosts (2026-12-17): rsvg-convert 2.62.1 (OpenBSD amd64) gives Fedora's
bytes, but OpenBSD i386's 2.40.21, the old C librsvg and its
only one, takes an inch as 90 px and writes the pixels as points (a
3-inch picture 270 points), ignores `<?xml-stylesheet?>` and words its
errors otherwise. The user's choices (2026-12-17, "#1a #2a #3b"):

- #1a: a case's `<name>.needs` (`rsvg-convert 2.50`) skips it, with a
  "skip - " line, where the program is missing or older; runcases
  counts the skipped apart. `svg-noprog` needs none.
- #2a: dpdf doesn't check the version; the man page and
  `docs/user/building.md` say rsvg-convert before 2.50 sizes pictures
  wrongly and ignores stylesheets.
- #3b: `svg-bad`'s `<name>.errsed` puts `...` for rsvg-convert's own
  message, so the case checks dpdf's part alone.

`make test` passes on Fedora and valgrind is clean on dpdf's 121 runs
and dpost's 183. Since the change touches running a program, the
five x86 BSD hosts: `make test` passes on all five, dpdf's 120 cases
on four and 116 on OpenBSD i386, its four SVG cases skipped there
(2026-12-17).

##### Phase 16.4, chunk 6, part 4: dpost's PDF and SVG pictures (Done)

Done (2026-12-18, poc 0.21.0, on Fedora):
heirloom's dpost copies any picture into its output as PostScript, so
a PDF or SVG picture breaks the page; poroff's dpost now makes them
EPS through outside programs, in `src/DpostConvert.Mod`, and places
the EPS as any other. The user's choices (2026-12-18, "#1a #2a #3a
#4a #5b"):

- #1a: a PDF picture's page is made EPS by poppler's `pdftops -eps -f
  N -l N - -`, the PDF on its standard input. (gs's eps2write makes
  166 KB and dates it; `rsvg-convert -f eps` dates its output even
  under `SOURCE_DATE_EPOCH`; pdftops makes 14 KB for `plain.pdf`, with
  no date.)
- #2a: an SVG picture is made PDF by `rsvg-convert -f pdf`, given its
  path if it came from a file and on standard input if in-line (part
  3's #2a), and that PDF made EPS as a PDF picture's is.
- #3a: the cases run stand-ins, `test/files/stand-pdftops` (a fixed
  EPS saying how it was called and the first line it read),
  `stand-rsvg` and `stand-fail`, named by the environment, so their
  bytes don't change with poppler's version; the real programs are
  checked by hand against dpdf.
- #4a: `PDFTOPS` names the PDF converter, as `RSVG_CONVERT` names the
  SVG one, in dpost; unset or empty, `pdftops` and `rsvg-convert`.
- #5b: a JPEG or PNG picture is warned of ("is JPEG, which dpost
  can't place") and passed over.

And, as dpdf does: a page the PDF hasn't ("has no page 3 (it has
2)", the pages counted by PdfRead), a PDF PdfRead can't read (an
encrypted one), and a converter that fails ("makes PROG fail: <its
first line>"), can't be run (status 127) or can't be started ("can't
be made EPS: start PROG: <errno's text>") are warned of, and the
picture passed over. Each picture's page is made EPS once, by its
page and bytes (and an SVG file's name). On a page `-o` doesn't print
no picture is looked at. `Kind` moved from DpdfPicture into
DpostPicture, and the messages' code (`Failed`, `NoPage`, `Program`,
`Flatten`, `Same`) into DpostConvert, which dpdf uses; dpdf's output
is unchanged. dpost now links PdfRead, and so polibz.

Tests: dpost's `pic-pdf` (pages 1 and 2, one reused), `pic-svg` (a
file twice and an in-line picture), `pic-convert-errors`,
`pic-convert-fail`, `pic-convert-noprog` and `pic-convert-off`
(`-o2`), each `.differs`. A wrapper counting the stand-in's runs shows
three pictures made with two runs, in both `pic-pdf` and `pic-svg`.
Checked by hand with the real pdftops (poppler 26.01.0) and
rsvg-convert 2.62.3: dpdf's `pic-pdf-place`, `pic-pdf-rotate`,
`pic-pdf-flags`, `pic-pdf-reuse`, `svg-place` and `svg-styled` through
`dpost | ps2pdf` and through dpdf, drawn by pdftoppm at 50 dpi, differ
in under 0.1% of their pixels (the labels' fonts, dpdf's cases using
small test fonts) but `svg-place`'s 0.4%, where at 300 dpi a border
cut by the picture's box is a pixel wider in dpdf's; the messages are
dpdf's, word for word.

`make test` passes on Fedora, and `make valgrind VGTOOLS="dpost dpdf"`
is clean on dpost's 191 runs and dpdf's 121 (2026-12-18). Dropping
the check for a page printed fails `pic-convert-off`, as it should.
Since the change runs programs, the five x86 BSD hosts: `make test`
passes on all five, dpost's 189 cases on each, dpdf's 120 on four and
116 on OpenBSD i386, its four SVG cases skipped (2026-12-18).

#### Phase 16.4, chunk 5: PDF marks and links

Done (2026-12-17, poc 0.21.0, on Fedora): `x X PDFMark`, `Anchor`,
`Link`, `ULink` and the links' colors and borders, made what ps2pdf
makes of dpost's pdfmarks. The user's choices (2026-12-17, "#1a #2a
#3a. Add a todo to fix the problem with dpost. #4a #5a #6a #7a #8a"):

- #1a: `Mbtowc`, `Mbs2Pdf`, `OrderBookmarks` and `Pref` (with the
  document's information, the bookmarks, `PdfMark`, `AnchorPlace` and
  `Neg`) moved from dpost into DpostCore, so dpdf gets dpost's
  strings, names and messages; dpost's output is unchanged, byte for
  byte (its 183 cases).
- #2a: named destinations in the catalog's `/Dests` (`/Anchor$…`,
  `/Bookmark$n`); a name made twice is the later one.
- #3a: a destination's view (`/XYZ`, at -4 points and the place) and a
  link's `/Rect` are the page's transformation of troff's place, so
  they are right under `-m`, `-x`, `-y` and `-p landscape`; under the
  default options they are dpost's numbers. dpost's own views ignore
  those options: Phase 17.10.
- #4a: a link to a name never anchored is warned of, at the link's
  line, and left out; a destination or link made where no page is
  shown (before the first page, on a page `-o` leaves out) is left
  out, and a bookmark to such a destination has no `/Dest`.
- #5a: a link's color and border written as PDF numbers (NaN 0, a
  color clamped to 0..1, a border number not finite 0); `/BS`'s text
  copied as written.
- #6a: `/PageMode /UseOutlines` when there are bookmarks, and
  `/ViewerPreferences << /DisplayDocTitle true >>` when there is a
  Title, with NumCopies.
- #7a: `-M`'s printer's marks are still warned of, for a later chunk.
- #8a: the tests below.

How it is done: a bookmark is placed where dpost's `lasty` places it,
at the last character, number or move (`placed`), cleared where dpost
clears it (a page's start, drawing but polygons, text on a baseline,
`SetText`, a color that changes the encoding), else just above the
page. Destinations are kept by name in a hash table and written at
the end, with the outline (each item's `/Count` its visible
descendants, negative when closed, as PDF counts them, where pdfmark's
`/Count` counts only the children) and each page's `/Annots`. Bookmark
gained `parent`, set by `OrderBookmarks`.

- Tests: dpost's `pdfmark`, `pdfmark-edge`, `pdfmark-end`,
  `pdfmark-before-res`, `link` and `link-numbers` run through dpdf
  (`link-numbers` with its anchor `a` made, so the colors are written),
  and a new `outline`: nested, closed and level-skipping bookmarks, a
  forward link, a link to a missing anchor, a ULink, a bookmark after
  drawing, an anchor made twice. Their views match dpost's numbers;
  `qpdf --check` finds no errors in any.
- The troff manual (`doc/troff`, through poroff's tbl and troff):
  dpdf's PDF against `dpost | ps2pdf` has the same 128 outline items
  with the same pages, the same 569 named destinations with the same
  pages and views, and the same link boxes, less the 13 links to
  names the manual never anchors (which ps2pdf keeps, pointing
  nowhere).
- `make test` passes, and `make valgrind VGTOOLS=dpdf` is clean on its
  81 cases, and `VGTOOLS=dpost` on dpost's (Fedora, 2026-12-17). Pure
  Oberon, so Fedora alone.
- Added after 877b2c4, at the user's request (2026-12-17): a link to a
  name anchored only where no page is shown is warned of as that
  ("anchored only where no page is shown: left out"), not as never
  anchored; and `-u` warns of each anchor on a page shown that no link
  goes to, at the line of the anchor shown, a link made where no page
  is shown counting as one (bookmarks are not anchors). New case
  `anchors-unlinked` (`-u -o1`). `make test` passes, and `make valgrind
  VGTOOLS=dpdf` is clean on its 82 cases (Fedora, 2026-12-17).

#### Phase 16.4, chunk 4: drawing, colors and charlib

Done (2026-12-17, poc 0.21.0, on Fedora): `make test` passes, and `make
valgrind VGTOOLS=dpdf` is clean on its 25 cases. The paper's boxes and `-p` were written in chunk 2, so this
chunk is `\D`'s drawing, the colors, `BeginPath` and `DrawPath`, the
baselines, and devpost's charlib characters (chunk 2's #5a). PDF
can't run PostScript, so where dpost copies PostScript (user
procedures, raw colors, a path's quoted text, charlib's `build_`
procedures) dpdf must understand it or leave it out.

The user's choices (2026-12-17, "#1a #2a #3b #4a #5a"):
- #1a: `NewBaseline`'s procedures are PostScript; a `DrawText` or
  `SetText` string is warned of once and set straight from the
  current point as ordinary text, so its words aren't lost.
- #2a: a raw PostScript color is read when it is numbers followed by
  `rgb`, `hsb`, `cmyk`, `setrgbcolor`, `sethsbcolor`, `setcmykcolor`
  or `setgray`; anything else is warned of and black. The named
  colors and `fg on bg` (a box of the background color behind the
  text, its height from the font's FontBBox) are drawn as dpost
  draws them.
- #3b: `DrawPath`'s words become PDF operators, and the PostScript
  of its quoted text and of `BeginObject`/`EndObject` is read for
  `moveto`, `lineto`, `curveto`, `closepath` and `setlinewidth`
  (their relative forms too), anything else warned of once and left
  out.
- #4a: each charlib character the fonts use is written in Oberon,
  drawing what its `build_` procedure draws: 12, 14 and 34 as text at
  half size around the fraction slash; ff, Fi and Fl as tightened
  text; ~= as two glyphs; bx, sq (filled when the font is bold), ci
  and ob as paths; Sl, lh, rh and LH's `.map` as polylines read from
  their files at run time; L1's bitmap as an image mask. A charlib
  file with no writer of its own is warned of.
- #5a: the chunk is done in two parts, drawing, colors and paths
  first, then charlib; the fonts mounted by path and `x X
  SupplyFont` (the choices' #5a, which chunk 3 didn't reach) then get
  a chunk of their own before marks and links, with Type 1 fonts
  embedded as subsets (part 2's #2b).

Part 1, drawing, colors and paths (2026-12-17, poc 0.21.0, on Fedora):
- `src/dpdf.Mod` draws `\D`'s lines, circles, ellipses, arcs (as
  Bézier curves of at most a quarter turn each), splines and polygons,
  with dpost.ps's line width (`-w`, 0.3 points at 10 points, at the
  size the drawing is made in) and its round caps (`1 J` in every
  page's first stream); the colors of `x X SetColor`, named, raw (#2a)
  and reverse video, the box behind the text measured from the font's
  FontBBox (`DpdfFonts.Box`, `DpdfEmbed.FontBox`; 900 and -250 for a
  font not embedded); and `BeginPath`, `DrawPath`, `BeginObject` and
  `EndObject`, parsebuf's gsave levels written as `q` and `Q`.
- #3b is taken a little further than the choice says: besides the path
  operators, a path's PostScript is read for `newpath`, `stroke`,
  `fill`, `eofill` and the colors' operators of #2a, since an object's
  text commonly paints what it builds, and a path left unpainted would
  lose it. Anything else is warned of once and passed over.
- PDF's space here is dpost.ps's (y up from the page's top left), so
  a path's PostScript numbers are taken as they are, ditroff's vpos
  drawn at -vpos.
- A `DrawText` string is set from the current point with dpost's
  widths, a space advancing by the font's space width (#1a).
- Checked by eye and by gs's pixels against `dpost | gs` at 100 and 200
  dpi on two documents of drawing, colors (named, raw, reverse video)
  and paths (now `test/cases/dpdf/draw-doc` and `draw-objects`): the
  same at 100 dpi; at 200 an ellipse's edge differs by less than a
  pixel, the curves being dpdf's Béziers and not gs's arcs.
- Cases: dpost's `draw-*` and `color*` inputs (but `-e`'s, which mean
  nothing in PDF) and those two, 12 in all, each passing `qpdf
  --check` and gs; every dpdf case's output changed by the `1 J` alone.

Part 2, charlib (2026-12-17, poc 0.21.0, on Fedora):
- `src/dpdf.Mod` draws a character of code below 32 (devpost's) or
  with no name in its AFM font (devps's, from `RoffAfm.AddCharlib`)
  as its `build_` procedure does, named as dpost names it (`lastc`,
  set in `Put1`), and only if its file is in the device's `charlib`,
  as dpost draws nothing without one: 12, 14 and 34 in Times-Roman
  with its widths; ff, Fi and Fl as `ashow` sets them, each letter
  0.05 of the size to the left; ~=; bx; sq, filled if the font's name
  says Bold, Heavy or Ultra (the standard fonts' Weight); ci and ob;
  Sl, lh and rh from their files, and LH and L1 from their `.map`s
  when the code is 2, L1's bitmap as an inline image mask. Lb, lc,
  lf, rc and rf are warned of once and left out (#4a).
- Code 32 in a devpost font (S's `---`) is a space, as dpost's `oput`
  has it, not charlib.
- As in dpost, the text before a charlib character is ended there, so
  in reverse video the character gets no box behind it.
- ff, Fi and Fl advance by the font's own widths, as PostScript's
  `ashow` does, not troff's (devpost's `R` gives f 330 and i 280
  thousandths, Times-Roman's AFM 333 and 278; at 24 points a letter
  of `ffi` landed up to 0.07 points from dpost's). The user's choices
  (2026-12-17, "#1b #2b"):
  - #1b: for a devpost font, the widths are the devps AFM's of the
    same name, read with devps's `DESC` (whose units are the AFM's)
    and used only if its FontName is the font set (`PsAfm`); exact
    whether or not the font is embedded, since the URW fonts' widths
    are the same (NimbusRoman-Regular's f 333, i and l 278). A devps
    font's are its AFM's already.
  - #2b: Type 1 fonts can be embedded as subsets (a tag such as
    `ABCDEF+`, the CharStrings used, `.notdef` and `seac`'s parts
    kept, the Subrs whole, encrypted again), about 100 KB less a font:
    done in the chunk on fonts mounted by path and `x X SupplyFont`,
    for the URW Type 1 files (NetBSD, OpenBSD) and supplied Type 1
    fonts alike. This narrows the choices' #5a and chunk 3's #3b.
- Found in dpost (not reproduced, since dpdf keeps no PostScript font
  state): `build_12` ends with `font f`, which sets the font again
  without the `x Slant` or `x Height` dpost had set, while dpost
  thinks they are still set.
- Checked by gs's pixels against `dpost | gs` at 100 and 200 dpi, for
  devpost and devps, at 24 and 12 points, in R, B, I and S: the same
  but for colons in the text (270 and 334 pixels from `dpost | ps2pdf`
  at 100 and 200 dpi before #1b, 98 and 85 after), and line edges where gs strokes
  PostScript and PDF differently (`dpost | ps2pdf` through gs gives
  dpdf's pixels there; both write a width of 7.2 units). Reverse video
  with a charlib character is the same; Lb is warned of.
- Cases: `charlib-post`, `charlib-ps`, `charlib-rv`.
- The chunk passes on Fedora alone (no floating point beyond dpdf's own,
  nothing new of the system's): `make test` passes, and `make valgrind
  VGTOOLS=dpdf` is clean on its 25 cases.

#### Phase 16.4, chunk 4a: fonts mounted by path and supplied

Done (2026-12-17, on Fedora, poc 0.21.0): parts 1 and 2 below. Chunk 4's #5a
gave these fonts a chunk of their own, before marks and links. troff writes a
font mounted by its path as `x font N name path`, the name its PostScript
name (RoffOtf's), and `x X SupplyFont name path` only when `.fp` has its
fourth argument. RoffOtf keeps each character's glyph id (`gid`);
`OpenTypeSubset` keeps glyph ids, a TrueType subset with no cmap, a CID-keyed
CFF's CIDs its ids. The user's choices (2026-12-17, "#1a #2a #3a #4a #5a #6a"):
- #1a: a TrueType font is a Type 0 font, Identity-H, its descendant a
  CIDFontType2 (CIDToGIDMap Identity), its text two-byte glyph ids,
  with `W` and a ToUnicode map; a CID-keyed CFF font the same, its
  descendant a CIDFontType0.
- #2a: a font mounted by its path is embedded from that path whether
  or not it is supplied.
- #3a: a font `SupplyFont` names is embedded from its file in place
  of the URW font of that name, as dpost sends it in place of the
  printer's.
- #4a: a supplied file missing or damaged gives dpost's messages and
  exit status, `-I` too.
- #5a: a name-keyed CFF font stays a simple Type1C font, its subset's
  glyphs named in `Differences`, as in chunk 3.
- #6a: two parts: first the OpenType, TrueType, PFA and PFB fonts
  mounted by path and supplied, Type 1 whole; then Type 1 subsets
  (chunk 4's #2b), the URW `.t1` and `.pfb` and the supplied PFA and
  PFB alike.

##### Phase 16.4, chunk 4a, part 1: OpenType, TrueType, PFA and PFB

Done (2026-12-17, on Fedora, poc 0.21.0). DpostSupply checks a supplied
file as before (dpost's messages, exit status and `-I` unchanged) and
now tells its caller the file's path and type (`Supplied`); dpdf
gives DpdfEmbed each supplied font and each font mounted by path, and
DpdfEmbed takes a font's own file before URW's. DpdfFonts writes a
CIDFont (`WriteWide`, two-byte codes, `W`) for a TrueType or CID-keyed
CFF font.

- `tools/mkembedtests` (new, BSD) makes `test/embed`: whole fonts that
  ghostscript and readers draw, every glyph a rectangle of R.afm's
  width and box: `tiny.ttf` (TrueType), `tiny.otf` (name-keyed CFF),
  `tinycid.otf` (CID-keyed CFF, ROS Adobe-Identity-0, CID = gid + 100,
  so a subset's renumbering shows), `tiny.pfa`, `tiny.pfb`. It imports
  `tools/mkotftests` and `tools/mkurwtests`, whose `main()` is now
  called only when run as a program.
- Cases: `supply-*` (48), dpost's own `supply-*` cases run through
  dpdf, with dpost's messages and exit status in every one; and
  `embed-mount`, `embed-mount-supply`, `embed-supply`, the fonts of
  `test/embed` mounted by path and supplied (pdffonts: CID TrueType
  and CID Type 0C under Identity-H, Type 1C, Type 1; pdftotext gives
  the text set; ghostscript and poppler draw the same).
- A finding, fixed: RoffUnimap's table begins above ASCII, so chunk
  2's ToUnicode maps had no entries for ASCII glyph names (`a`,
  `period`); readers coped through the encoding, but a CIDFont has
  none. DpdfFonts now maps a StandardEncoding name in 20..7E to its
  code (`quotesingle` and `grave` to 27 and 60, `quoteright` and
  `quoteleft` to RoffUnimap's U+2019 and U+2018), and a glyph whose name
  gives no code (`cidNNNNN`) to the lowest code the font's cmap gives
  it (`DpdfEmbed.ReadUni`, formats 12 and 4). The 21 earlier cases'
  outputs changed in their ToUnicode maps alone (checked by a diff
  filtered to those lines, lengths and offsets).
- The user's #1a (2026-12-17): a font's own file that
  passes dpost's checks but that dpdf can't embed (a Type 42 PFA, a
  PFA with no FontName or not framed as Type 1, an OpenType font with
  no maxp or a bad hmtx) is warned of, and URW's font of the same
  name embedded in its place, if there is one; else it is named and
  not embedded. A Type 1 font is now framed when it is read, not when
  written, so that this is known before its widths are used.
- A finding, not reproduced: dpost's (and the reference's, the same
  pixels) supplied name-keyed and CID-keyed CFF fonts draw wrongly in
  ghostscript (`tiny.otf`'s line garbled, `tinycid.otf`'s missing);
  supplied TrueType draws right. dpdf's draw right, so `dpost | ps2pdf`
  is no pixel reference for supplied CFF fonts. A font mounted by path
  and not supplied is not sent by dpost at all (ghostscript stands
  Courier in for it); dpdf embeds it (#2a).
- With the system's fonts (Source Code Pro's OTF, DejaVu Sans's TTF,
  mounted by path and supplied, with accents, ligatures and dashes),
  dpdf's page draws as `dpost | ps2pdf`'s does in poppler.
- `make test` passes, and `make valgrind` is clean on dpdf's 73 cases
  and dpost's 183 (Fedora, 2026-12-17). Pure Oberon, so Fedora alone.
- The user's #2a (2026-12-17): DpdfEmbed reads an OpenType font's
  PostScript name through pofonts' `OpenType.PostScriptName` (its
  Phase 2, 931ee94), which checks name ID 6 against the
  specification's rules (Macintosh Roman or UTF-16BE, 1 to 63
  printable characters), so poroff and polout read it alike; pofonts
  must be at 931ee94 or later. Built again from clean against it,
  `make test` passes and valgrind is clean on dpdf's 73 cases and
  dpost's 183, no case's output changed (Fedora, 2026-12-17).

##### Phase 16.4, chunk 4a, part 2: Type 1 subsets

Done (2026-12-17, on Fedora, poc 0.21.0). Chunk 4's #2b: DpdfEmbed's
`Type1Subset` decrypts a Type 1 font's private part, keeps its
CharStrings' `.notdef`, the glyphs the document shows and, until none
is added, the base and accent of each kept glyph built by `seac`
(their StandardEncoding codes named through PdfEnc), keeps the Subrs
and the rest whole, and encrypts it again with its first four bytes;
`/FontName` in the clear part, and the PDF font, get a subset tag
made from the font's name and the glyphs kept. It reads `/lenIV`, and
an entry's `RD` and `ND` by position, not by name (`-|`, `|-`). A
private part not laid out as Type 1 Font Format's chapter 2 lays it
out is embedded whole, as before. This is the URW `.t1` and `.pfb`
and the supplied PFA and PFB alike.

- A finding, fixed while writing it: a glyph's name can't be copied
  with `RoffStrings.Sub`, which stops at a 0X, and the decrypted part
  holds many; every name came out empty, nothing was kept, and
  ghostscript called the font invalid.
- `tools/mkurwtests`' `type1` takes Subrs, glyphs drawn otherwise than
  as rectangles, and `lenIV` (its own fonts unchanged, byte for byte);
  `tools/mkembedtests` gives `tiny.pfa` and `tiny.pfb` `acute`,
  `Aacute` and `eacute` built by `seac`, and `bullet` drawn by Subr 4
  (Subrs 0 to 3 returning at once), `tiny.pfb` with `lenIV` 2.
- New case `embed-seac`: Aacute, eacute and bullet in both; in the
  italic line (`tiny.pfb`) A and e are shown only through `seac`. The
  subsets keep `acute`, A, e and all five Subrs; with `seac`'s parts
  not kept (a mutation, seen to take in the source) the page draws
  differently. The page draws the same in ghostscript and poppler as
  the whole fonts embedded by f2855c5's dpdf (7031 bytes against
  14662).
- Six earlier cases' outputs changed in their Type 1 fonts alone
  (`embed-supply`, `fonts-all`, `text`, `text-more`, `urw-forms`,
  `urw-noglyph`), each drawing the same as before in ghostscript at
  100 dpi, 25 to 45% smaller.
- With Fedora's real URW `.t1` fonts (a directory of only the `.t1`
  and `.afm` files), `fonts-all` gives 38 Type 1 subsets: 111 KB where
  the whole fonts gave 5.0 MB, drawing the same in ghostscript and
  poppler; `qpdf --check` finds no errors.
- `make test` passes, and `make valgrind VGTOOLS=dpdf` is clean on its
  74 cases (Fedora, 2026-12-17). Pure Oberon, so Fedora alone.

#### Phase 16.4, chunk 3: embedded fonts

Done (2026-12-17, 11e43bb). Where the URW base35 fonts are (2026-12-17, by looking on each
host):

| System | Package | Directory | Files |
|---|---|---|---|
| Fedora 44 | urw-base35-fonts (2020) | `/usr/share/fonts/urw-base35` | `NimbusRoman-Regular.t1`, `.afm`, `.otf` |
| Fedora 44 | urw-base35-fonts-legacy (2003) | `/usr/share/X11/fonts/urw-fonts` | `n021003l.pfb`, `.afm` |
| Debian (Raspberry Pi OS) | fonts-urw-base35 (2020) | `/usr/share/fonts/type1/urw-base35`, `/usr/share/fonts/opentype/urw-base35` | `.t1`, `.afm`; `.otf` |
| FreeBSD 15.1 | urw-base35-fonts (2020) | `/usr/local/share/fonts/urw-base35-fonts` | `.t1`, `.afm`, `.otf`, `.ttf` |
| NetBSD 11.0 | urw-fonts 2.0 (2003); urw-base35-type1 (2003, not installed) | `/usr/pkg/share/fonts/urw`; `/usr/pkg/share/fonts/urw-base35-lppl` | `n021003l.pfb`, `.afm` |
| OpenBSD 7.9 | ghostscript-fonts 8.11 (2003) | `/usr/local/share/fonts/ghostscript` | `n021003l.pfb`, `.afm` |

NetBSD and OpenBSD have only the 2003 fonts, named short
(`n021003l`, FontName `NimbusRomNo9L-Regu`); the 2020 ones are named
`NimbusRoman-Regular`. The 2020 `.t1` files are PFA, the 2003 ones
PFB.

The user's choices (2026-12-17, "#1a #2a #3b #4a"):
- #1a: a make variable `URWFONTDIRS`, a list of directories separated
  by colons, written into `RoffConfig`, by default every directory
  above, the first with the font winning; an environment variable of
  the same name overrides it when dpdf runs.
- #2a: dpdf reads both namings, through a table of the 35 fonts (the
  PostScript name, the 2020 file, the 2003 file), the 2020 fonts
  preferred where both are there.
- #3b: a font's `.otf` embedded as a subset where there is one
  (Fedora, Debian, FreeBSD), its Type 1 file whole where there isn't
  (NetBSD, OpenBSD); this narrows #5a's "Type 1 whole" for the
  standard fonts.
- #4a: dpdf's case tests set `URWFONTDIRS` to a directory of small
  test fonts made by a tool, as `tools/mksupplytests` makes dpost's,
  so their output is the same on every host; the system's fonts are
  checked only by `make compare`.

Progress (2026-12-17, poc 0.21.0, on Fedora):
- `src/DpdfUrw.Mod` reads `URWFONTDIRS` (the environment's, else
  `RoffConfig.UrwFontDirs`, written by `tools/mkconfig` from the make
  variable) and finds a standard font's URW file: its 2020 `.otf` in
  every directory first, then its `.t1`, then its 2003 `.pfb`, a Type 1
  file only with its `.afm` beside it.
- `src/DpdfEmbed.Mod` embeds it: an OpenType font's CFF as the subset
  the document uses, through pofonts' `OpenTypeSubset` (`FontFile3`,
  `/Type1C`, a tagged name), a Type 1 font whole (`FontFile` with
  `Length1` to `Length3`, named by its AFM's FontName), with a
  descriptor, and gives the glyphs' boxes. Fedora's `.t1` is not hex
  PFA: its encrypted part is binary, so DpdfEmbed takes either, by
  whether the first four bytes after `eexec` are hex digits, and
  counts the trailer's 512 zeros.
- DpdfFonts measures the special fonts' adjustments
  (`Sdefs`, `S1defs`, the devps Symbol's underscore) on the embedded
  glyph's box, as dpost.ps measures the font the interpreter has,
  Adobe's AFM values standing in for a font not embedded.
- With Fedora's fonts, dpdf's PDF of `afm-remount`,
  `corpus-tbl-mid-sq` and `fonts-all`'s first page are the same, in gs
  pixels at 100 dpi, as `dpost | gs`; `text-more` differs only by #3c's
  comma and `fonts-all` only by Varitimes, below. The same with
  `URWFONTDIRS` naming only the `.t1` files, and with only the 2003
  `.pfb` files, whose glyphs differ a little from 2020's.
- `tools/mkurwtests` makes `test/urw`: the 35 fonts as rectangles of
  devps's AFM boxes (or of a width of 600 where devps has no AFM),
  as `.otf` in `otf/`, Courier's four as 2020 `.t1` in `t1/` (one with
  its encrypted part as hex), Helvetica's four as 2003 `.pfb` in `pfb/`,
  a Times-Roman `.t1` before its `.otf` (the `.otf` taken), and a
  `.t1` with no `.afm` (passed over). Symbol's underscore reaches
  lower than its AFM's, so the cases show the moves come from the
  embedded box: making `Box` fail makes four cases fail.
- Every dpdf case sets `URWFONTDIRS` to them, with an empty entry; new
  cases `urw-forms` (each kind of file), `urw-missing` (no font found)
  and `urw-noglyph` (a glyph the embedded font hasn't). Every expected
  PDF passes `qpdf --check` and goes through gs with no message.
- `make test` and `make valgrind VGTOOLS=dpdf` pass on Fedora, and
  valgrind is clean on `text`, `text-more` and `fonts-all` with
  Fedora's fonts. polibz (41f9ec9, from a `git archive`, its tests
  passing there) was installed on the five x86 BSD hosts, and then
  poroff's tests passed there (dpdf's 10 of 10).

The choices this raised, the user's answer "#1a but add a warning.
#2a #3a" (2026-12-17):
1. Varitimes (devpost's VR, VI, VB, VX) has no URW font. #1a, with a
   warning: NimbusRoman's four, Varitimes being a Times, are embedded
   for Varitimes's four under the widths troff set them by, each warned
   of once ("font Varitimes#Roman has no URW font: NimbusRoman-Regular
   embedded in its place"), so the PDF looks the same in every reader
   (`fonts-all`).
2. A standard font not found: #2a, warned of once for each font, as
   now (`urw-missing`).
3. A glyph an embedded font hasn't: #3a, warned of once, naming the
   PostScript font and the URW font in parentheses ("font Courier
   (NimbusMonoPS-Regular) has no glyph dagger", `urw-noglyph`).

With them, dpdf's 10 cases pass, `fonts-all`'s PDF passing `qpdf
--check` and gs, and valgrind is clean on `fonts-all` with Fedora's
fonts (2026-12-17, on Fedora).

#### Phase 16.4, chunk 2: text in the standard fonts

The user's choices (2026-12-17, "#1b #2a #3a #4a #5a"):
- #1b: dpdf takes every option dpost takes, those that mean nothing in
  PDF (`-e`, `-L`, `-C`, `-P`, `-R`, `-n`, `-H`, `-A`, `-J`, `-S`,
  `-D`, `-t`) warned of and passed over, so a dpost command line works
  with the name changed.
- #2a: `-d` leaves the streams uncompressed, as gropdf's `-d` does.
- #3a: every glyph is where troff put it, through `TJ`'s adjustments,
  with no slop.
- #4a: every font has a ToUnicode map, so copying and searching give
  the text, ligatures and the special fonts' characters included.
- #5a: devpost's charlib characters are drawn in PDF in chunk 4, the
  logos' bitmaps as image masks.

Findings so far (2026-12-17, on Fedora): dpdf against `dpost | ps2pdf
-sPAPERSIZE=letter` over dpost's 150 cases with no `.status`, rendered
by gs at 100 dpi with no antialiasing, a pixel counted only with none
within one pixel in the other:
- devpost's fonts are named by dpost.ps's `/KEY /Name def` table
  (`/Hb /Helvetica-Narrow-Bold def`), which turns the internal name
  dpost writes into PostScript's; the `.name` files serve only
  `%%DocumentFonts`, and S and S1, which the table names as
  themselves, since the prologue builds them.
- `hyphen`'s ToUnicode is U+002D, the Adobe Glyph List's, not troff's
  table's U+2011, so a reader finds and copies "-".
- The Varitimes fonts (VR, VI, VB, VX) are on no system: both sides
  substitute, differently. Chunk 3 must choose what to embed for them.
- dpost.ps's `_Sdefsadj` measures the Symbol font the interpreter has
  and moves its underscore so its bottom is 252 thousandths of an em
  down: 0 for URW's (gs), -127 for Adobe's, which dpdf uses for now
  (`\(ul` in S, tbl's rules). Chunk 3, embedding URW's, measures the
  glyph embedded, as dpost.ps does.
- `N300` in a devpost font: dpost writes `\454`, which PostScript keeps
  the low eight bits of, a comma; dpdf finds no glyph coded 300, draws
  nothing and warns "font R has no character of code 300: passed
  over" (#3c, below).
- A glyph dpost places within its slop is placed by PostScript's widths
  (`text`: an `h` set close up after S1's backslash); dpdf's is where
  troff put it (#3a).

The choices these raised, the user's answer "#1a #2a #3c"
(2026-12-17):
1. A document with no pages: ps2pdf gives one blank page. #1a: dpdf
   gives one blank page of the paper's size too, since a PDF must have
   a page (`init-only`, `o-next-word`).
2. `.papersize` without `.mediasize` (PaperSize's third word 0): dpost
   writes no `setpagedevice`, so ps2pdf's page is its default. #2a:
   dpdf's page is the paper the PaperSize gives, with or without the
   media flag (`pdfmark-before-res`, `pdfmark-edge`).
3. An `N` code no glyph of the font has (`N300` in a devpost font).
   #3c: dpdf draws nothing and warns of it, each time.

Done (2026-12-17, poc 0.21.0, on Fedora, 91aab30): dpdf's 7 cases in
`test/cases/dpdf` (`-d`, `SOURCE_DATE_EPOCH=0`, each PDF passing
`qpdf --check`) pass, `make test` passes, and `make valgrind` is
clean over every tool's cases, dpdf's 7 runs among them.

#### Phase 16.4, chunk 1: the shared core

Done (2026-12-17, poc 0.21.0, on Fedora). `src/DpostCore.Mod` (CDDL,
from dpost.c and misc.c) holds what dpost does that writes nothing:
`conv`, `devcntrl` and `arguments`, the state they keep (the device,
resolution, font, size, position, the paper's boxes, the links'
looks), and the helpers that only read or reckon (`Atof`, `PageLength`,
`LinkBox`, `OutList` and so on). It calls an abstract `Writer` for
everything written; a method the writer doesn't define halts 109.
`src/dpost.Mod` is now the PostScript writer behind it, each method
calling the procedure that wrote the same before. Procedures that
both reckon and write (PDF marks, bookmarks, colors, pictures) stay
in dpost for now, and move to the core as dpdf needs them. dpost's
output is the same, byte for byte: `make test` passes (dpost's cases
unchanged), `make compare` gives 673 of 687 as before (the other
fourteen agreed, dpost's three the manuals' G2), and `make valgrind`
is clean over every tool's cases.

## Phase 17: Enhancements

After the port, beyond what heirloom does, each a difference to list
in `docs/user/differences.md` and to settle with the user first.
Recorded as they come up.

### Phase 17.1: Glyph names

- Character names that heirloom's table (`unimap.c`) lacks: the user
  has wanted names it doesn't have. Perhaps the Adobe Glyph List,
  which the font library has (decision 12).
- Done (2026-12-18, on Fedora, poc 0.21.0). The user's choices
  (2026-12-18, "#1a #2a #3a #4a"):
  - #1a: the Adobe Glyph List is asked after heirloom's table, so
    nothing the table answers changes (`hyphen` stays U+2011 in
    troff, `Delta` U+0394). pofonts' `OpenTypeAgl` exports its
    entries (`Count`, `Entry`, FALSE for a sequence: pofonts' Phase
    4), and `RoffUnimap` builds the list's index and, for each code,
    the list's names the table lacks (`More`). Its names for ASCII
    (troff's own), for the private use area (Asmall, codes no
    reader copies as text) and for sequences are left out.
  - #2a: the names the list gives any code, `uniXXXX` and `uXXXX` to
    `uXXXXXX` (`Forms`), are tried after a code's other names, and
    a name of that form is read as its code (`CodeOf`: the table,
    the list, then the form; upper-case hex only, no surrogates).
    `\[uniXXXX]` is still read as a glyph's name, as before: it is
    `\[uXXXX]` that names a code.
  - #3a: all of troff's uses: TroffGlyphs' `Un2tr` (UTF-8 input,
    `\[uXXXX]`) tries the table's names, then
    `More`, then `Forms`; TroffFonts' `Tr2un` (hyphenation, kerning,
    outmb) and dpdf's ToUnicode (`DpdfFonts.Component`) use
    `CodeOf`. So a font's `adotbelow` is set for `ạ` and copied back
    as U+1EA1, and a word with it hyphenates as one with letters.
  - #4a: Phase 17.12.
- `RoffUnimap.Code` and `Names` are still the C's table, so
  `RoffUnimapDumpTest` is unchanged; `test/RoffUnimapAglTest` tests
  `More`, `Forms` and `CodeOf`. Test font `test/afm/agl.afm`
  (AglTest-Roman: `adotbelow`, `Adotbelow`, `uni1E9E`, `u1F600`,
  `wcircumflex`). Cases: troff's `glyph-names` and `glyph-hyphen`,
  dpdf's `tounicode-agl`; `docs/user/differences.md`, "Glyph names
  from the Adobe Glyph List". The mutation check bites: `Un2tr`
  without `More` fails `glyph-names`.
- `make test` passes, valgrind is clean on troff's, nroff's and
  dpdf's cases, and `make compare` gives 658 of 687 (2026-12-18, on
  Fedora): the fourteen agreed before, and fifteen from this work and
  17.12's. Two differ in output, by #3a: the Libertine manuals
  (`doc/fonts` and `doc/just` through dpost), where troff now sets
  U+1D544 to U+1D550, the double-struck letters heirloom's table
  doesn't name (`u1D544` and so on in the font), and dpost's
  encoding vector shows them. Thirteen differ only in messages,
  17.12's warnings (emoji, CJK, Hangul, Arabic, U+2610, U+2612,
  U+21A9, `\(ti`, `\(ha`, `\(bs`). polout's tests pass with pofonts'
  Phase 4 (257 of 257 cases).

### Phase 17.2: Subsetting embedded fonts

- dpost embeds the whole of an OpenType or TrueType font; a subset of
  the glyphs used, as polout makes them (`OpenTypeSubset`,
  `OpenTypePS`, through the font library).

### Phase 17.3: Font collections

- heirloom refuses a font collection (`.ttc`, `.otc`; "unknown font
  type"), as pofonts does (2026-12-07). Reading one is a small change
  in pofonts: a collection's header lists the offsets of its fonts'
  table directories, whose table offsets already count from the
  file's start, so `Open` needs only a directory offset (now fixed
  at 12) and a face number, and a procedure to list the faces.
  Shared tables need nothing; version 2's signature fields are
  ignored. Writing needs nothing more: dpost builds Type 42's
  `sfnts` from the tables, and sends a CFF font's `CFF ` table
  alone. To settle with the user: how a face is named, a file
  suffix (`Foo.ttc:2`, as fontconfig and LuaTeX do) or the face's
  PostScript name; and polout's way to say it in `@FontDef`
  (pofonts' and polout's plans to note it when it is taken up).


### Phase 17.4: `-Tansi`, the terminal's own bold and italic (Done, 2026-12-16)

- Done (recorded 2026-12-13; its three chunks done 2026-12-16).
  A terminal table `tab.ansi`, UTF-8 as
  `tab.utf8` is (so `-Tansi` reads text as `-Tlocale` does), whose
  `bdon`, `bdoff`, `iton` and `itoff` are ANSI SGR codes
  (`\033[1m`, `\033[22m`, `\033[3m`, `\033[23m`) and `twrest`
  `\033[0m`, so a terminal shows real bold and italic in place of
  overstriking and `_\b`, as groff's grotty does. heirloom ships no
  such table: of the 18 in `data/doctools/nterm` only `tab.X` sets
  `bdon` and its kin.
- The mechanism is already there, from the C (TroffTerminal's
  `Ptout1` writes the table's strings when they are set). Tried on
  Fedora (2026-12-13, poc 0.20.0) with a copy of `tab.utf8` carrying
  those codes, through `nroff -F<dir>/tab. -Tutf8`: poroff's output
  was the same as the reference nroff's byte for byte, and showed
  bold and italic on the terminal.
- The user's choices (2026-12-13):
  - Punctuation is italic too: under `-Tansi`, gettch's rule
    (TroffTerminal `GetText`: in the underline font only letters and
    digits stay there, other ASCII goes to font 1, Phase 9.2's #1c)
    is not applied, so the `!` of "This is italic!" is italic.
  - Each line turns its bold and italic (and colour) off at its end,
    and the next line turns back on what is still in force at its
    start, so every line stands alone: a pager starting on a later
    line, `grep`, or `head` shows it right.
  - Colour is mapped to SGR codes too, as groff's grotty does. In
    heirloom colour is `\X'SetColor:val'` (the `color` macros' `.CL`),
    which dpost reads and nroff now ignores; `\m` is not there (under
    `-g` it only warns "unimplemented", n1.c). Which names and forms
    `val` takes, and whether groff's `\m` comes too, are to settle.
- `col` (the user's #1a, 2026-12-13): heirloom's `col`, and
  util-linux's, drop an ESC and the one character after it unless it
  is `7`, `8` or `9`, so `\033[1m` comes out as `1m`; `-p` passes the
  two through but counts the rest (`1m`) as columns, so a tab after
  it lands wrong (checked on Fedora, 2026-12-13: poroff's `col` and the
  reference's give the same). poroff's `col` will read a whole
  control sequence (ESC `[`, its parameters, its final character) as
  one: without `-p` it drops it, so `col -b` gives clean text; with
  `-p` it passes it on taking no columns, so tables stay aligned.
  A difference from heirloom, for `docs/user/differences.md` with
  its tests. (groff's answer, turning the codes off before `col`,
  would leave `-Tansi` unusable for tables with boxes, which need
  `col`.)
- Chunk 1 (2026-12-16, poc 0.20.0, on Fedora): `data/nterm/tab.ansi`
  (`tab.utf8` with the name `ansi` and the five codes), read by
  TroffTerm as UTF-8 under a UTF-8 locale with a flag `ansi`;
  TroffTerminal's `EndLine` turns italic and bold off at each line's
  end under it (the next line's first character turning them on
  again, as `Ptout1` already does on a change of font), and `GetText`
  leaves punctuation in the underline font (`.cu`'s spaces still go
  to font 1, as underscores). poroff's `col` reads a control sequence
  whole (`ReadSeq`): dropped without `-p`; with `-p` kept once in a
  table and stored in the half-line as ESC and a negative mark,
  put in before what is at its column (`InsertSeq`), not through
  `Outc`'s overstriking, which over text written earlier (after a
  reverse feed) loses the ESC and cuts the line off after it, as the
  reference does to its ESC pairs; a sequence broken off by another
  byte is dropped and the byte read as usual. Cases
  `test/cases/nroff/ansi-fonts` and `test/cases/col/csi`, `csi-b`,
  `csi-p`, `csi-x` (`.differs`, checked by hand); the differences in
  `docs/user/differences.md`, the nroff and col man pages, and
  LICENSE's note on `tab.ansi`. `make test` and `make valgrind` (col,
  nroff) pass, and `make compare` is unchanged (566 of 579, the
  other thirteen agreed). Colour waits for chunk 2.
- The user's choices for the rest (2026-12-16, #1b #2b #3a #4a):
  - #1b: under `-Tansi`, `.cu` is the terminal's underline
    (`\033[4m` to `\033[24m`) over its words and the spaces between
    them alike, with no `_` written; `.ul` and italic stay italic.
  - #2b: colour, from `\X'SetColor:val'` (the `color` macros' `.CL`),
    as SGR codes: the eight names of dpost's `color.ps` (`red`,
    `green`, `blue`, `cyan`, `magenta`, `yellow`, `white`, `black`),
    in any case, as 30 to 37, and `fg on bg` with the background as
    40 to 47; `r g b rgb`, `h s b hsb` and `c m y k cmyk` as 24-bit
    colour (`38;2;r;g;b`, `48;2;r;g;b`). Any other `val` (arbitrary
    PostScript) is ignored.
  - #3a: groff's `\m` and `\M` are not added now; they are Phase
    17.8, for later.
  - #4a: `black` is the terminal's default colour (39, and 49 for a
    background), since `.CL` with no arguments sets `black` back, and
    a terminal's text may be light on dark.
- Chunk 2, `.cu` (2026-12-16, poc 0.20.0, on Fedora, #1b): under
  `-Tansi`, TroffTerminal's `GetText` puts each run of `.cu`'s text
  (characters in the underline font while `.cu` is in force) between
  two new zero-width extended functions, `CuOn` and `CuOff`
  (TroffChars), the `CuOff` before the line's newline (pushed back,
  with `nlflg` cleared), so the space the newline becomes is not
  underlined; TroffLine's look for a sentence's end passes over a
  `CuOff`. `Ptout1` keeps what the terminal has been told (italic,
  bold, underline) and, between the two, underlines (SGR 4 and 24),
  writes the underline font upright and `.cu`'s spaces (`_` in font
  1, as the C makes them) as spaces; `EndLine` turns the underline
  off too. As in the C, `.cu 0` sets back only the font, `.cu`'s flag
  staying until a `.ul` or `.cu` count runs out, so `\fI` after
  `.cu 0` is still `.cu`'s; the lines are laid out as the reference
  nroff `-Tlocale` lays them out. Case `test/cases/nroff/ansi-cu`
  (`.differs`), and `ansi-fonts` made again (a change between B and
  BI now writes only italic's code). `make test` and `make valgrind`
  (nroff) pass, and `make compare` is unchanged (566 of 579).
- Chunk 3, color (2026-12-16, poc 0.20.0, on Fedora, #2b #4a): under
  `-Tansi`, TroffOut's `Pchar` gathers the text of a `\X` (between
  its `XOn` and `XOff`) and hands it to a hook, `xcopy`, which
  TroffTerminal sets to `XCopy`: a `SetColor` value read as dpost's
  `NewColor` and `color.ps` read it (lower case, a name and a
  background, `rgb`, `hsb`, `cmyk`), the rest passed over, becomes a
  zero-width extended function, `Color` (TroffChars), whose size bits
  index a table of SGR parameters, each kept once. `Ptout1` writes a
  color's code before the first character in it, and `EndLine` sets
  the default (39, 49) back at a line's end. The numbers are reckoned
  in millionths, as integers, so no machine's floating point enters.
  Case `test/cases/nroff/ansi-color` (`.differs`). `make test`,
  `make valgrind` (nroff) and `make compare` (566 of 579, unchanged)
  pass on Fedora, and the tests of chunks 1 to 3 together pass on the
  five x86 BSD hosts (2026-12-16).

### Phase 17.5: `PROGRAM_PREFIX`, the commands installed under a prefix (Done, 2026-12-16)

- Done with Phase 17.7 (2026-12-16, the user's #2c with #2b's list):
  the option is `PROGRAM_PREFIX`; Phase 17.7 has the details and
  what was verified. The rest of this section is as it was recorded.

- Open (recorded 2026-12-15). `make install PROGPREFIX=po` installs
  the commands as `potroff`, `potbl`, `podpost` and so on, so poroff
  can be on `PATH` beside heirloom's (or groff's) commands with no
  doubt which runs, as distributions install groff's as `gtroff`.
  `PROGPREFIX` is empty by default, which installs as now. To be
  done with Phase 17.7 (the user's #3a, 2026-12-16).
- What it touches (read on 2026-12-15, at fd86c85):
  - `make install` and `make uninstall`: the names in `$(BINDIR)`.
    refer's helpers in `$(LIBDIR)/reftools` (hunt, inv, mkey) and the
    data in `$(LIBDIR)` keep their names: they are found through
    `RoffConfig`, not `PATH`.
  - roffbib runs `refer` and `nroff` or `troff` by name in
    `RoffConfig.BinDir` (`src/roffbib.Mod`), so `tools/mkconfig`
    writes the prefix into `RoffConfig` too, for roffbib to run
    `porefer` and the rest. Nothing else runs a tool by name: the
    macro packages' `.so`s read files, and a document's `.sy` or
    `.pi` is its author's.
  - `tools/installman`: the pages and their links (`checkeq.1`,
    `neqn.1`, `indxbib.1`) take the prefix; the section-7 pages,
    which describe macros, do not. The pages' own text still says
    `troff` and so on, as groff's prefixed packages leave theirs.
  - Messages begin with `argv[0]`, as the C's do (`RoffDiag.SetName`
    in each tool), so an installed `potroff` writes `potroff: ...`,
    as it should. The tests run the build tree's commands, which keep
    the bare names, so they don't change.
- To settle with the user: whether the option is named `PROGPREFIX`
  (GNU's configure calls it `--program-prefix`); whether `make
  install` records the prefix so `make uninstall` needs it given
  again or not; whether the test of an installed copy (Phase 15.1)
  is run again with a prefix.
- podoc (to note in podoc's plan when this is taken up): its
  `--pdf-engine=poroff` runs `tbl`, `pic`, `eqn`, `troff` and
  `dpost` by bare name from `PATH`, each overridden by `TBL`, `PIC`,
  `EQN`, `TROFF`, `DPOST` (`PdPdf.Poroff`). Prefixed commands work
  through those variables now, but without them podoc either finds
  no poroff or, worse, runs heirloom's tools with no warning, whose
  troff lacks Phase 15.3's `-mg` fix (#3b). podoc would want one
  setting for the prefix (a `--poroff-prefix` or `POROFF_PREFIX`),
  the variables still winning, perhaps `po`-names tried before the
  bare ones; and `tools/runporoff`'s check of the real commands,
  which puts `$(POROFF)` on `PATH` and expects bare names, would set
  the prefix for a prefixed install.

### Phase 17.6: The data out of `doctools` (Done, 2026-12-16)

- Raised by the user on 2026-12-16, after vgrind (Phase 16.1, chunk
  3): `.../poroff/tmac` reads better than `.../poroff/doctools/tmac`.
  Upstream puts its macros, fonts, terminal tables, hyphenation
  patterns under `$(LIBDIR)/doctools` (`mk.config`'s `MACDIR`,
  `FNTDIR`, `TABDIR`, `HYPDIR`; `PSTDIR` under `FNTDIR`) because its
  `LIBDIR`, `ucblib`, is shared with other programs; poroff's
  `lib/poroff` is its own. The user's choices:
  - #1b: all five move up (`tmac`, `font`, `nterm`, `hyphen`, and
    `pub`, eqnchar's tables, which upstream puts in `$(PREFIX)/pub`),
    and `doctools` goes away.
  - #2c: recorded here as Phase 17.6, and done at once.
  - #3a: an older install's `doctools` paths are removed by `make
    uninstall`. Both `make install` and `make uninstall` already
    remove the whole of `$(DESTDIR)$(LIBDIR)`, which is poroff's
    alone, so this needed no new code: an install into a prefix with
    a `lib/poroff/doctools/tmac/old` planted in it left no
    `doctools`, and the uninstall left nothing (2026-12-16).
- Done: `data/doctools/*` moved to `data/` (`git mv`); `RoffData`'s
  directories; `tools/installdata`; `tools/installman`, which maps
  the pages' `/usr/ucblib/doctools/` to `LIBDIR/` before
  `/usr/ucblib/` (the pages keep upstream's text); `tools/normalize`,
  which maps `.../poroff/tmac`, `hyphen` and `nterm` to `@LIB@` beside
  the reference's `.../doctools/...`; the oracles' scripts
  (`tools/mk*dump`, `tools/mkutf8pub`); the tests' font and table
  directories and their expected outputs; `hylang-sup`'s relative
  path to `test/hnj/sup.ttf`, one level shorter; the cases naming
  `data/pub` and `data/tmac`; LICENSE, AGENTS.md and the user's
  guide (`installing.md` now says how the layout differs from
  upstream's). The entries of earlier phases keep the paths they
  were written with.
- Verified on Fedora (2026-12-16, poc 0.20.0): `make test` passes;
  `make valgrind` is clean; `make compare` gives 566 of 579, the
  other thirteen agreed, as before the move;
  the man pages installed name only `lib/poroff/...` paths; an
  installed copy sets a document through tbl, eqn, troff and dpost,
  and nroff, and runs vgrind. The tests pass on the five x86 BSD
  hosts (2026-12-16).

- All six (2026-12-16): at 259f7da, which holds Phases 16.1 and
  17.6, `gmake test` passes on the six BSD hosts, FreeBSD arm64 among them
  (pounix 9d4b4f7 installed there). Debian arm64, out of reach
  that day, is still to have pounix 9d4b4f7 and the run.

### Phase 17.7: The standard layout, the data apart from the programs (Done, 2026-12-16)

- Open (recorded 2026-12-16, at the user's request, after Phase 17.6).
  A distribution's package (Fedora's, say) builds with `PREFIX=/usr`,
  so the default `~/.local/poroff` (decision 4) is no obstacle, and
  `BINDIR`, `LIBDIR` and `MANDIR` can already be set apart. Two things
  are:
  - The commands' names. `/usr/bin/troff` and the rest would clash
    with groff's (and `col` with util-linux's), and a distribution
    allows no two packages the same file. Phase 17.5's `PROGPREFIX`
    is the usual answer (`potroff`, as groff is sometimes installed
    as `gtroff`); a distribution's `alternatives` is the other.
  - What `LIBDIR` holds. `lib/poroff` mixes what the FHS keeps apart:
    data that is the same on every machine (`tmac`, `font`, `nterm`,
    `hyphen`, `pub`, `eign`, `grap.defines`, `vgrindefs`), for
    `/usr/share/poroff`; programs run only by poroff's commands
    (`vfontedpr`, and `reftools`' `mkey`, `inv`, `hunt`), for
    `/usr/libexec/poroff`; and refer's default index
    (`reftools/papers/Ind.*`), written in the machine's format, so
    the machine's own, for `/usr/lib/poroff` (or made at install).
- The user's choice (2026-12-16): the split is the default layout,
  not a packager's option, so every `make install` (and Phase 15.1's
  test of an installed copy) checks the layout a package uses, as
  GNU's conventions lay out any prefix. By default:
  - commands: `$(PREFIX)/bin`, `~/.local/poroff/bin` (decision 4's
    reason for poroff's own prefix, groff's names, still holds);
  - data: `$(PREFIX)/share/poroff`;
  - programs run only by poroff's commands: `$(PREFIX)/libexec/poroff`;
  - refer's default index: `$(PREFIX)/lib/poroff`;
  - man pages: `$(PREFIX)/share/man`, as now.
  An older install's `lib/poroff` is taken away as Phase 17.6's
  `doctools` was, by `make install` and `make uninstall` removing the
  directories first, now three of them rather than one.
- What it would take: `LIBDIR` split into a data directory, a
  directory of programs and one for the index (`DATADIR`,
  `LIBEXECDIR` and `INDEXDIR`, defaulting as above), all written into
  `RoffConfig` by `tools/mkconfig`, with
  `RoffData` and the tools that run the helpers (refer, lookbib,
  vgrind) reading the right one, and `tools/installdata`,
  `tools/installman` and `make install` and `make uninstall` putting
  each part in its place.
- The user's choices on the rest (2026-12-16, #1b #2a #3a):
  - #1b: the variables are `DATADIR` (`$(PREFIX)/share/poroff`),
    `LIBEXECDIR` (`$(PREFIX)/libexec/poroff`) and `INDEXDIR`
    (`$(PREFIX)/lib/poroff`), and `LIBDIR` goes away, so an old
    `LIBDIR=` is ignored rather than given a new meaning.
  - #2a: refer's default index is made at `make`, as now, and
    installed in `INDEXDIR`.
  - #3a: Phase 17.5's `PROGPREFIX` is done with this, as one piece of
    work on installing; 17.5's own questions (the name, whether `make
    uninstall` needs the prefix given again) are still to settle.
- The user's choice on 17.5 (2026-12-16, #2c with #2b's list): the
  option is `PROGRAM_PREFIX`, after GNU's `--program-prefix`, and
  `make install` writes the installed commands and man pages, by
  their paths without `DESTDIR`, sorted, with no dates (so a package
  builds the same every time), to `$(DATADIR)/installed-files`,
  which `make uninstall` reads, falling back to `PROGRAM_PREFIX` as
  given when there is none (an install made before the list). A
  package's tools (rpm, dpkg, the BSDs' pkg, pkgsrc and ports)
  never run `make uninstall`: they install into `DESTDIR`, record
  what lands there, and remove it themselves, so to them the list is
  one more file, kept or removed in the package's recipe.
- The layout in detail (2026-12-16, my defaults, for the user to
  object to):
  - `DATADIR`: what upstream's `LIBDIR` holds that is the same on
    every machine: `tmac`, `font`, `nterm`, `hyphen`, `pub`, `eign`,
    `grap.defines`, `vgrindefs`, and `installed-files`.
  - `LIBEXECDIR`: `vfontedpr`, and refer's helpers in `reftools`
    (`mkey`, `inv`, `hunt`), as upstream's `REFDIR` holds them;
    `reftools/eign`, mkey's default common words, stays a file that
    is never installed, as upstream's is, rather than becoming ptx's
    `DATADIR/eign`. `tmac/pm`'s `@LIBDIR@/pm`, a program, is
    `LIBEXECDIR/pm`.
  - `INDEXDIR`: refer's default database, `papers` (`Rbstjissue`,
    `Rv7man`, `runinv`, `Ind.*`), refer's default `INDEXDIR/papers/Ind`.
  - The build tree is laid out the same way: `build/share/poroff`,
    `build/libexec/poroff`, `build/lib/poroff`.
  - The man pages' upstream paths are mapped piece by piece
    (`tools/installman`): `/usr/ucblib/reftools/papers` to
    `INDEXDIR/papers`, `/usr/ucblib/reftools` to
    `LIBEXECDIR/reftools`, `/usr/ucblib/vfontedpr` to
    `LIBEXECDIR/vfontedpr`, and the rest of `/usr/ucblib/` (with its
    `doctools/` and `tmac/`), `/usr/pub/` and
    `/usr/lib/lp/postscript/` to `DATADIR`'s.
  - With `PROGRAM_PREFIX`, the commands' section-1 pages and their
    links take the prefix too; section 7's don't. roffbib and vgrind
    run the commands by their installed names (`RoffConfig`).
- Done (2026-12-16, poc 0.20.0), with Phase 17.5: `tools/mkconfig`
  writes `DataDir`, `LibexecDir`, `IndexDir`, `BinDir` and
  `ProgramPrefix` into `RoffConfig`; `RoffData` derives the rest, and
  its `Command` gives an installed command's path, for roffbib and
  vgrind; `data/reftools/papers` is `data/papers`; `tools/installdata`
  and `tools/installman` take the three directories and the prefix;
  `make install` writes `$(DATADIR)/installed-files` and `make
  uninstall` reads it. Verified on Fedora: `make test`, `make compare`
  (566 of 579, the other thirteen agreed) and `make valgrind` (clean);
  and a scratch check of four installs, each uninstalled leaving
  nothing: the default layout over an old `lib/poroff` (its
  `doctools` and `reftools` removed), with tbl, eqn, troff and dpost,
  nroff, refer on the default index, lookbib, vgrind, roffbib and ptx
  run from it; `PROGRAM_PREFIX=po` with only `/usr/bin:/bin` on
  `PATH` (roffbib and vgrind running the prefixed commands), removed
  by the list with no prefix given; a package's install
  (`DESTDIR`, `PREFIX=/usr`, `PROGRAM_PREFIX=po`), its list sorted and
  free of `DESTDIR`, no file naming `DESTDIR`, the commands naming
  `/usr/share/poroff` and `/usr/libexec/poroff`; and an install with
  its list removed, uninstalled by `PROGRAM_PREFIX`. `make test`
  passes on the five x86 BSD hosts.

### Phase 17.8: groff's `\m` and `\M`

- Open (recorded 2026-12-16, the user's #3a in Phase 17.4). groff's
  escapes for the drawing and filling colours (`\m[name]`,
  `\M[name]`, with `.defcolor`), which heirloom lacks: under `-g` n1.c
  only warns "unimplemented". To be brought in for troff (dpost's
  `SetColor`) and nroff `-Tansi` (Phase 17.4's SGR codes) alike, so
  groff's documents that use them come out coloured.
- Left for now (2026-12-18, the user's #3c). heirloom has no
  counterpart: colour is only `x X SetColor` (`-mcolor`'s `.CL`), the
  same colour for text, rules and filled shapes, with eight fixed
  names in `color.ps` and no `.defcolor`.

### Phase 17.9: vgrind for Ada, Common Lisp, Oberon-2 and Scheme (Done, 2026-12-16)

The user asked for these four on 2026-12-16. Each is a new entry at
the end of `data/vgrindefs`, after upstream's. A comment there marks
them as poroff's. No code changed.

- **Oberon-2** (`-lo2`, also `oberon2`, `oberon`). A procedure's
  name is taken from its `PROCEDURE` line, with or without a receiver
  or an export mark. `PROCEDURE^` and procedure types are not taken.
  The blocks counted are `PROCEDURE`, `MODULE`, `RECORD`, `IF`,
  `WHILE`, `FOR`, `CASE`, `LOOP` and `WITH`, each ended by a bare
  `\dEND`. With trailing context, `be` would eat the blank between
  the two words of `END END`, and lose the second. Like Modula-2's
  entry, it takes a word that begins with END after a blank (PicTables'
  `ENDTOK`) as an END. Comments do not nest.
- **Ada** (`-lada`, also `adb`, `ads`). A body is a `procedure` or
  `function` line that ends in `is`, optionally after `overriding`.
  The blocks counted are `begin`, `if`, `loop`, `case`, `record`,
  `select`, `do` at a line's end, and `package`, `protected` and
  `task` heads that end in `is`. Each is ended by `end` with its
  optional word. The entry is case-insensitive (`oc`). Its limit:
  a record type or package declared inside a subprogram ends that
  subprogram's index entry early, because `is record` opens a block
  before the subprogram's `begin` does. Upstream's Pascal entry has
  the same limit.
- **Common Lisp** (`-llisp`, also `common-lisp`, `cl`, `lsp`;
  `-lisp` is upstream's ISP). `defun`, `defmacro`, `defgeneric` and
  `defmethod` at the start of a line are taken, at top level (`tl`).
  `#|…|#` is a second kind of comment, and `#\(` and `#\)` are
  characters.
- **Scheme** (`-lscheme`, also `scm`, `ss`, `sld`, R7RS). A
  `(define (`, `define-syntax` or `define-record-type` at the start
  of a line is taken, at top level. `[` and `]` are parentheses.

Findings about vfontedpr's patterns (the C and VgrindRegexp agree on
each, checked by hand):

- `|` joins single parts, not sequences: `x\d|\d\(` is `x(\d|\d)\(`.
  An alternative of several parts needs its own group.
- `\p` at a pattern's very end, or directly before `\a`, never
  matches.
- An optional group, `(…)?`, doesn't backtrack into an `\a` inside it.
  Write it as two alternatives instead.
- A group that jumps over more than 127 cells sends upstream's
  vfontedpr into an endless loop, since the C keeps the offset in a
  signed `char`. poroff fixes this (decision 11, VgrindRegexp's
  header). The new entries keep their groups short, so the reference
  runs them too.

Checks on Fedora:

- Each language has a case in `test/cases/vfontedpr`: `lang-oberon2`,
  `lang-ada`, `lang-lisp` and `lang-scheme`. The reference vfontedpr
  made the expected outputs through `-d` with our file, so they are
  the reference's.
- The Oberon-2 entry was run over all 143 modules in `src`. A script
  checked that each margin name matched the procedure open at that
  point. It found no mismatches. A mutation check, with the entry's
  first `be`, made the script report errors, so the check bites.
- All four samples were typeset through `vgrind -t | dpost` and
  looked at.
- `vgrind.1` lists the four under `-l` and gives each one's
  conventions in NOTES.

### Phase 17.10: dpost's destinations under `-m`, `-x`, `-y` and `-p landscape`

- Done (2026-12-18; recorded 2026-12-17, the user's #3a in Phase 16.4,
  chunk 5).
  dpost writes a bookmark's or anchor's `/View [/XYZ -4 y 0]` with y
  as `PageLength − vpos` in points, which pdfmark takes as it is,
  while ps2pdf moves a link's `/Rect` by the page's matrix. Under
  `-m`, `-x`, `-y` or `-p landscape` the view then points to the
  wrong place (upstream's dpost.c, `t_pdfmark` and `t_anchor`). dpdf
  moves the view by the page's matrix; dpost should too, its view
  then given in the page's units (or `PageLength` worked out from
  the matrix), a difference from the reference to list in
  `docs/user/differences.md` with a case.
- The user's #3a (2026-12-18): dpost works the view out itself, by
  the page's matrix dpdf used, now `DpostCore.PageMatrix` (with
  `Matrix`, `Concat`, `PageBox`, `Apply` and the options `-m`, `-a`,
  `-x`, `-y` and `-p landscape` as `mag`, `aspect`, `xoff`, `yoff` and
  `landscape`), where #3b would have had PostScript work it out
  (`transform` and `defaultmatrix itransform`), changing every view's
  text. Under the default options dpost writes the C's numbers, so its
  other cases are unchanged. Under `-m .5`, `-x 1 -y 1`,
  `-p landscape` and `-a 2 -m .7 -y -1`, `dpost | ps2pdf` gives the
  same `/XYZ` view and link `/Rect` as dpdf (2026-12-18, on Fedora).
  dpost's `-n` (forms per page) moves the page too, and is left out
  of the views, as dpdf has no `-n`. Cases: `test/cases/dpost/view-*`;
  `docs/user/differences.md`, "Destinations under ...".

### Phase 17.11: dpdf's printer's marks, `-M`

- Done (2026-12-18, the user's #1a after Phase 16.4).
  dpost's `-M` (upstream's `setmarks`, now `DpostCore.SetMarks`, shared)
  draws `cutmarks.ps`'s cut marks, registration marks, star targets
  and colour bars about the TrimBox `.trimat` sets, on every page,
  the last `x X TrimAt` counting for all, as it does for the
  TrimBox itself. dpdf draws the same in a content stream every page
  shares after its own: the prefix saves the page's first state
  (`q`), the marks' stream begins with `Q` and draws in points, in
  the registration colour (`setseparationgray 0`, a Separation of
  `/All` over DeviceCMYK, as ps2pdf makes it), the colour bars in
  DeviceCMYK. Nothing is drawn without a TrimBox or with no page set.
  At 200 dpi the marks are the same as `dpost -M all | ps2pdf`'s
  but for two pixels' anti-aliasing (2026-12-18, on Fedora). Cases:
  `test/cases/dpdf/marks-*`.
- The user's choices (2026-12-18, "#1a #2a #3a #4b"; #3a is Phase
  17.10's):
  - #1a: dpdf draws the marks about the TrimBox where it is on the
    paper whatever `-m`, `-x`, `-y` and `-p landscape` do, where
    dpost's, drawn in the page's space, move with the page and no
    longer frame the TrimBox (seen under `-m .8`). Case: `marks-mag`.
  - #2a: a mark's name may be any beginning of it, in dpost and dpdf
    (`DpostCore.SetMarks`); one two names share (`c`) is "ambiguous
    mark", and one longer than the name ("cutmarksxyz") "unknown
    mark". The C's `prefix` took a word that begins with the whole
    name and refused a shorter one, though its man page offers
    `-Mcut:reg` (seen with the reference on Fedora). Cases: dpost's
    `M-abbrev` (the same as the reference's with the names whole, but
    `%%Creator`), `M-ambiguous`, `M-bad` (now `-M cutx`, the
    reference's message).
  - #4b: `-M` with no `x X TrimAt` warns at the end, "-M given but no
    TrimAt, so no marks are drawn" (`DpostCore.MarksUnplaced`), in
    dpost and dpdf; the C says nothing. Cases: dpost's `M-all`,
    `M-bad-I`, `M-two`, dpdf's `marks-notrim`.
- `tools/runcases` passed a case with no `.out`, `diff` writing only
  to its standard error; a missing `.out` is now an empty one, as a
  missing `.err` is, so `marks-mag`, its `.out` not yet made, failed
  (otf_info's `directory` and `nonexist`, with no output, still pass).
- With 17.10: `make test` passes (2026-12-18, on Fedora, poc 0.21.0:
  1527 `ok`, every case), and `make valgrind VGTOOLS="dpdf dpost"` is
  clean on dpdf's 128 runs and dpost's 196. Pure Oberon, so Fedora
  alone, though the views are arithmetic (left for the phase's end).
- On the i386 hosts (2026-12-18) `marks-all`,
  `marks-cut-reg` and `marks-mag` failed: each register mark's circle
  began with a `LineTo` to its own start, as `Arc`'s test of the
  current point, `Round(x, 2) # Round(cpx, 2)`, compared a quotient
  left in the x87's register with one stored as a double. dpdf's
  `Round` now returns its result through `RoffReals.Double`, so the
  marks are the same there as on Fedora; the tests pass on the five
  x86 BSD hosts (the amd64 ones before the fix, which
  changes nothing on SSE; the i386 ones after it) and on Fedora.

### Phase 17.12: A character no font has, warned of once

- Done (2026-12-18, the user's #4a in Phase 17.1; recorded here, as
  this plan has phases, not a list of bugs). heirloom's troff and
  nroff warn of a character no font has ("missing glyph \[name]",
  "no glyph available for U+XXXX") only under `.warn` with the char
  class (1), which is off by default (`warn` starts at the font
  class, 131072), so `\[nosuchglyph]`, or `ạ` with no font that has
  it, vanishes silently, where dpost and dpdf warn of a character in
  no font (Phase 16.4, chunk 7's #1b) and groff warns by default.
  poroff's `warn` starts at 131073 (`\n[.warn]`), and each name or
  code is warned of once a run (`TroffMsg.Once`), as groff does,
  however often it comes. `.warn -char` (under `.do xflag 3`) turns
  it off. The char class also holds `.kernpair`'s and the hanging
  punctuation's "glyph X not in font F", which now show by default
  too (`hang2`, `kern`: the reference's own messages with the class
  on).
- The new messages are the C's own, with its macro trace (a
  `\*(Tm` string's name on the next line). nroff's man-page check
  (`test/man.expected`) gains five, real missing glyphs in upstream's
  pages: `\(bs` in `eqn.1`, `neqn.1` and `checkeq.1`, `\(tm` in
  `man.7`, `\[ti` in `mdoc.7`. These were then fixed (2026-12-18):
  `eqn.1` shows `(\(bs)` and `man.7` `(\*(Tm)` only where a font
  has the glyph (`.if c`, which the reference reads too), and
  `mdoc.7` writes `\e~` for `\e\[ti]`, which nroff's default
  device, 37, lacks; each change is marked "poroff (2026-12-18)". The C's "missing glyph \[yy" with no
  `]` for a two-character `\[yy]` under nroff is kept.
- Cases: troff's and nroff's `glyph-warn`; `TroffGlyphsTest`,
  `TroffHyphTest` and `TroffNroffOutTest`'s messages, and the
  `.warn` register in `TroffRegsReqTest` and `TroffRegsRrTest`; the
  troff and nroff cases whose messages gained a warning are now
  `.differs` (`char-*`, `uname-char`, `hang2`, `hylang-nochar`,
  `kern`); `docs/user/differences.md`, "A character no font has".
  The mutation check bites: `Once` always TRUE fails `glyph-warn`.
- `make test` passes, valgrind is clean on troff's, nroff's and
  dpdf's cases, and `make compare`'s thirteen new differences in
  messages are these warnings (2026-12-18, on Fedora; Phase 17.1).

### Phase 17.13: `po` by default (Done, 2026-12-22)

- The user's choice (2026-12-22): groff and heirloom's troff already
  contend for the commands' names, and a third contender would be a
  bad idea, so `PROGRAM_PREFIX` (Phase 17.5) is `po` by default.
  `make install PROGRAM_PREFIX=` installs under upstream's names, as
  the default did before (decision 4, amended).
- `make install` first removes the commands and pages the earlier
  install's `installed-files` lists. It removed `DATADIR`, and the
  list with it, without reading it, so an install over one made with
  another prefix left the old commands in `$(BINDIR)`, where `make
  uninstall` could no longer find them; the new default would have
  done that to every install with bare names.
- An install with no list was made before 2026-12-16, under upstream's
  names, so uninstalling it now takes `PROGRAM_PREFIX=`.
- `docs/user/using.md`'s examples give the `po` names.
- podoc's `--pdf-engine=poroff` runs the bare names from `PATH` unless
  `TBL`, `PIC`, `EQN`, `TROFF`, `DPDF` or `DPOST` names another
  (Phase 17.5's note), so with a default install it needs them set, or
  a change in podoc; and its `tools/runporoff` skips its check of the
  real commands, with only a "skip" line, when `$(POROFF)/troff` isn't
  there. Taken up in podoc's Phase 36 (its decision 134, 2026-12-22):
  it looks for the `po` names first, then the bare ones, and its check
  takes either.
- Verified on Fedora (2026-12-22), in a scratch directory: an install
  with `PROGRAM_PREFIX=`, then a default one over it, leaves only the
  `po` commands and pages, and another program's file in `bin`; a
  document through `potbl`, `poeqn`, `potroff` and `podpdf`, and
  `poroffbib` and `povgrind`, run with only `/usr/bin:/bin` on `PATH`;
  a `DESTDIR` install lists the `po` names; and `make uninstall`
  leaves nothing of poroff's. The unit tests, every case suite and the
  man-page and module checks pass. Not run on the BSD hosts.

### Phase 17.14: heirloom's manuals, installed (Done, 2026-12-22)

- Recorded 2026-12-22, raised by the user. `make install`
  installs man pages but none of upstream's four manuals, which
  `docs/user/using.md` only links to: `doc/troff` (Nroff/Troff User's
  Manual), `doc/fonts` (font handling), `doc/just` (justification) and
  `doc/quickstart`. To install them as PDFs made by poroff's own dpdf,
  in `$(DOCDIR)`, `$(PREFIX)/share/doc/poroff`, listed in
  `installed-files`.
- The licences, read on 2026-12-22 (upstream at 2e9b0c6):
  - `doc/troff/doc.tr`: may be shipped. Its header gives two licences,
    for what it derives from: Caldera International's (Unix 7th
    Edition's manual) and the Lucent Public License 1.02 (Plan 9's),
    then "Changes by Gunnar Ritter", with no terms for them. Caldera's
    wants its notice kept in the source, and reproduced in the
    documentation that goes with a binary form, which a PDF is; so the
    notice must be installed beside the PDF. Both licences are in
    `LICENSE.d` already.
  - `doc/fonts`, `doc/just` and `doc/quickstart`: no licence stated.
    None has a copyright or licence line in its source or README; each
    names Gunnar Ritter as author. Upstream's top-level `LICENSE` is
    the CDDL 1.1, but nothing in its README or package files says it
    covers files with no header. `LICENSE` here already lists some
    shipped macro files the same way ("upstream states no licence").
  - The fonts a PDF would embed: TeX Gyre (`doc/troff`; LPPL 1.3c,
    by Fedora's tag) and Linux Libertine (the other three; the OFL
    1.1, which says it doesn't apply to documents made with the font,
    or the GPL with the font exception). dpdf also embeds URW fonts
    for the standard ones (`CW`), as in every PDF it makes. The other
    three's first choice, Adobe's fonts, is not to be used.
- The user's choices (2026-12-22, #1b #2a #3a): all four, `LICENSE`
  saying that upstream states no licence for three of them; the PDFs
  made on Fedora by `make manuals` and committed; the text left as
  upstream has it, with a note installed beside the PDFs.
- Done (2026-12-22, on Fedora): the sources, upstream's unchanged, and
  the PDFs are in `docs/manuals`, 1.1 MB of PDF; `make manuals`
  (`tools/mkmanuals`) makes them with the built tools, the date that of
  upstream's last change to them, the same bytes each time, and stops
  if a font is missing. `make install` puts them in `$(DOCDIR)` with
  `README`, `CALDERA.LICENSE` and `LUCENT.LICENSE`. dpdf leaves out 11
  links in `troff.pdf` to names never anchored, and passes over the
  pdfmarks for viewer preferences and page labels.
- Verified with `DESTDIR`: the files listed in `installed-files` are
  all there; an install with another `DOCDIR` removes the first one's
  files (its empty directory stays); `make uninstall` leaves nothing,
  with the list and without. Not run on the BSD hosts.

### Phase 17.15: Bookmarks, links and moved pages for ms, `-mpdf` (Done, 2026-12-22)

- Raised by the user (2026-12-22): podoc's ms through groff has PDF
  bookmarks and a table of contents that can be moved to the front;
  through poroff it had neither, `--toc` giving nothing.
- groff 1.25.0's ms moves its contents after the cover page with
  `.pdfswitchtopage`, only with `-rPDFFEAT=1` and `.RP`; gropdf splices
  the pages that follow into its list of pages.
- The user's choices (2026-12-22, #1a #2b #3b #4a): dpdf obeys
  gropdf's page commands (#1a); a macro package of poroff's with
  groff's names (#2b), not heirloom's commands written by podoc; podoc
  gives the title its own page with `--toc`, the contents after it
  (#3b); podoc's groff engine is left as it is (#4a).
- dpdf: `x X pdf: pagename` and `switchtopage` (`DpostCore.Writer`'s
  `Gropdf`, passed over by dpost, whose pages are written as they
  come). The pages' order is kept apart from their numbers, so
  destinations and links are as they were; bookmarks are sorted by
  their pages' places, as gropdf keeps them. gropdf's `pagenumbering`
  (page labels) is not done.
- `data/tmac/pdf`: `\A` is groff's test of a name under `-mg`, so
  places are named by `.output x X Anchor`, which also lets a title
  hold any character. A bookmark goes at the last height moved to,
  which would be the heading's baseline, so the macro moves up a line
  and back. In a diversion they wait until it is set. Its text goes
  through a string, not as arguments again, which lost its quotes; a
  backslash in it is 4 in `.pdfinfo` and 8 in `.pdfhref O`.
- `.output` writes a character outside ASCII in UTF-8 (`OutputChar`),
  where the C writes its low byte, so a title keeps its accents and
  quotes. `\!`'s text keeps the C's bytes, by the user's choice (Phase
  7.5, chunk 2, #1a).
- A link inside another's text can't be: `\T` and `\W` turn one link on
  and off, and a `\c` in the text drops the end, after which every link
  is wrong. podoc writes a link in a heading as its text in the
  contents (its decision 135).
- A bookmark's character beyond the BMP (an emoji) is left out with
  heirloom's message, as before.
- Tests: dpdf's `pages-move`, `pages-move-o` and `pages-bad`, troff's
  and nroff's `tmac-pdf`; podoc's `tools/runporoff`.
- Checked on Fedora, 2026-12-22: `make test` passes; valgrind is clean on
  troff's, nroff's, dpost's and dpdf's cases; `make compare`'s runs give
  658 of 687, the other 29 the agreed ones; `make pdfcompare`'s 75 are as
  they were. Not yet run on the BSDs.

### Phase 17.16: The dots of `-mm`'s table of contents (Done, 2026-12-22)

- Found while finding out what podoc needs to write mm (podoc's
  `docs/research/mm-writer.md`): each entry `-mm`'s `.TC` sets has a
  visible `\f3` before its dots and `\fP` after them, in the reference
  as in poroff, with or without `-mg`. One line of `mmt` has a backslash
  too many; `mmn`, nroff's, has no font change there.
- The user's choice (2026-12-22, #3a): fixed in `data/tmac/mmt`, marked,
  and listed in `docs/user/differences.md`.
- The dots stay in the text's font, the leader not following the
  change; heirloom's troff, given the mended file, gives the same.
- Test: troff's `tmac-mm`, now `.differs`; its output is what heirloom's
  troff makes with the mended file.
- Checked on Fedora, 2026-12-22: `make test` passes, `make compare`'s runs
  give 658 of 687, as before, and valgrind is clean on the case. Not
  run on the BSDs, where nothing but the macro file differs.

### Phase 17.17: Faults of heirloom's that lose or garble text under `-mm` (Done, 2026-12-22)

- Found while writing podoc's mm writer and answering the user's
  question whether `-mm` had errors. All are heirloom's own, the same
  in the reference. The user's choices (2026-12-22): #1a #2a #3a, all
  fixed.
- **#1a, `.ne` before the first page** (troff's, not mm's: `-ms` too).
  `casene` measures to the trap at the top of page 1 and moves there as
  to a page's foot, so `nl` leaves -1 with no page begun, and the text
  up to the next page is lost. `TroffPage.CaseNe` begins the page
  instead, when the C would have moved.
- **#3a, `\\` in a `\!` line of a diversion.** Upstream's 3f47f6f
  (2015, "Preserve \\ through diversions (like groff...)") gives a
  printed backslash in every line, `\!`'s too; groff doesn't there.
  `TroffCopy.transf` marks a `\!` line being read. It was the cause of
  the garbled label of an `.EQ` in `.DS CB`, and mends the cover sheet,
  the space between references, and `-me`'s floating keeps, which lost
  their first line.
- **#3a, `.MT` under `-mg`.** `.)X` made requests as a diversion's text,
  turning commas to spaces with `.tr`. That works only under `-x0`:
  with `-x`, `.tr` leaves diverted text alone, and under groff's ways a
  diverted period begins no request. `.}7` splits the cases instead.
- **#2a, a table's row lost in a footnote.** `.ne` in a diversion does
  nothing, so tbl's are gone when the note is output. The page's trap
  then springs inside a row; the text left went to `>x`, and mm takes
  `>x` for empty if it is one line high. From `.FS` to `.FE`, `.ne` is
  now `.}q`, which writes itself into the diversion until the text is
  output.
- Names new in `mmt` and `mmn`: `}7 }8 }9 }U }s }h }l }n }N }q`, none
  used upstream.
- Tests: troff's `ne-first`, `transparent-escape`, `tmac-mm-memo`,
  `tmac-mm-memo-mg`, `tmac-mm-eq`, `tmac-mm-notetable`,
  `tmac-me-float`; nroff's `tmac-mm-memo`, `tmac-mm-memo-mg`,
  `tmac-mm-notetable`; and `tmac-me` and `tmac-me-modules` in both, now
  `.differs`. All their outputs are poroff's, checked by hand.
- `make compare`'s runs, 2026-12-22: 654 of 687, where it was 658. The
  four more that differ are groff's `meintro.me` and `meintro_fr.me`,
  in troff and nroff: a rule each floating keep began with is back.
- Checked on Fedora, 2026-12-22: `make test` passes (1547), valgrind is
  clean on the changed cases, a table in a footnote kept every row whole
  at 17 places on the page with blocks of 1 to 4 lines, and podoc's mm
  and poroff checks pass with this build. Not yet run on the BSDs.

### Phase 17.18: The length of `legal` paper (Done, 2026-12-22)

- Upstream's `t6.c` has `legal` as 612 by 992 points, 13.8 inches long.
  US legal paper is 14, 1008 points; 992 looks like a slip. The user's
  choice (2026-12-22, #2a): 1008, in `TroffDevice`.
- Tests: troff's `papersize-legal`, `.differs`, and `TroffDeviceTest`'s
  `paper.tr`.
- `make compare`, 2026-12-22, with this and 17.19: 655 of 687.

### Phase 17.19: Nothing tracked names a person's machine (Done, 2026-12-22)

- Before the first release, the user's choice (2026-12-22, #1a): no
  tracked file, this plan and AGENTS.md included, has a local path or a
  host's name. The machines are called by their systems: Fedora (the
  development machine), FreeBSD, NetBSD and OpenBSD with their
  processors, and Debian arm64. Commits before this one still have the
  names.
- `REFERENCE` and `UPSTREAM` have no defaults. The makefile reads
  `local.mk`, untracked, if it is there, and `make compare`, `make case`
  and `make pdfcompare` stop with a message without them. `REFLIB`,
  which nothing used, is gone. `tools/compare`, `timecorpus` and
  `memcorpus` need `UPSTREAM` in the environment.
- The `tools/mk*` scripts make their temporary directories in `TMPDIR`,
  or `/tmp`.
- AGENTS.md's notes on the hosts are general now. What was particular,
  paths, host names, and which library was installed where and when, is
  in `AGENTS.local.md`, untracked.

### Phase 17.20: Ready for the first release, 0.1.0 (Done, 2026-12-23)

- `NEWS.md`, a section for each release, and `src/RoffVersion.Mod`, the
  version, which `-V` prints (`poroff troff, 0.1.0`).
- `make set-version`, `dist`, `distcheck` and `dist-sign`, on podoc's
  model (AGENTS.md, "Making a release").
- The guide names the libraries' released versions, not commits: all five
  have releases.
- poc's fix for slow compiles of array copies (Peaseblossom's
  enhancement 30) came in poc 0.22.0, the version named and tested with.
- poDateTime 1.0.0's `make install` puts the library where poroff's
  makefile doesn't look. The guide names 1.0.1, which puts it there.
- With poc 0.22.0, 2026-12-23, on Fedora: `make compare` 655 of 687, as
  before; `make pdfcompare` 74 of 75, the other as expected; `make
  valgrind` clean over all 30 tools; and a trial `make distcheck` passes.
- `make test` passes on the six BSD hosts too, 2026-12-23; OpenBSD i386
  skips four cases, its rsvg-convert being too old.
- Released 2026-12-23, tag `v0.1.0`.

### Phase 17.21: Headers that say the modules are translations (Done, 2026-12-24)

- The user's #1a #2a #3a. Every module in `src/` that comes from
  upstream has a notice after upstream's own and before its
  description: that it was translated from C to Oberon-2 for poroff,
  from the Heirloom Documentation Tools at 2e9b0c6, with the user's
  copyright line. Before, 30 `Troff*` modules named only the C file
  ("From n7.c"), and no header named Oberon-2 or who changed the code,
  which the CDDL (3.3) asks for.
- The wording fits the origin: `indxbib`, `roffbib` and `vgrind` come
  from shell scripts, `pm` and `Pm*` from C++, and the bison and flex
  tables are generated (their `tools/mk*` scripts write the notice
  too). `GrapOut` was written in place of C. `TroffHnj`'s has the
  month, as the LGPL (2(b)) asks for a date.
- The other modules say "New code, with no C original"; `RoffFlex`,
  `RoffLalr`, `RoffRandom`, `RoffSprintf` and `RoffVersion` now say it
  in those words.
- `tools/checkmodules`, in `make test`, fails on a module with neither
  notice, or both.
- Only comments changed in the modules; `make test` passes on Fedora
  (2026-12-24).
