# AGENTS.md

Notes for agents (and people) working in this repository.

## What this is

poroff is a port of the Heirloom Documentation Tools (troff, nroff,
dpost, tbl, eqn, pic, grap, refer and their companions) to idiomatic
Oberon-2, built with poc, the Peaseblossom Oberon Compiler. The tools
are filters joined by text, and each is ported and tested on its own
against the C original, byte for byte.

Read [docs/developer/heirloom-doctools-port.md](docs/developer/heirloom-doctools-port.md)
(the research) before writing code. It records what the C does that
Oberon-2 can't say directly, and what to do instead. The plan, phase by
phase, is [PLAN.md](PLAN.md), and each phase's state is recorded there.

The research's open questions are listed in PLAN.md's "Decisions",
with the user's answers, dated. Do not settle an open one silently.
Raise it with the user, then record the decision there. Every module
translated from the C keeps that C's licence and its header (decision
1).

## Status

As of 2026-12-18: the research, PLAN.md, this file and README.md
exist, and so do the build and the test harness (Phases 1.1 and 1.2).
The Phase 1.3 spikes are done (PLAN.md, "Design"), and so is Phase 2,
the modules the tools share (`src/Roff*.Mod`). Of Phase 3, soelim, col
and checknr are ported, and their tests pass on all six BSD hosts
(3.4): Phase 3 is done. Phase 4, tbl (`src/tbl.Mod`,
`src/Tbl*.Mod`), is done: it matches the reference on its cases and
corpus on atla, apart from the differences the user agreed to
(PLAN.md, Phase 4.3), and its tests pass on the six BSD hosts.
Of Phase 5, the fonts, 5.1 is done (2026-12-07): `src/RoffDev.Mod`
reads `DESC` and the text font files, matching upstream's `makedev.c`
through `tools/devdump.c` apart from the differences the user agreed
to, and its tests pass on the six BSD hosts. 5.2, AFM, is done
(2026-12-07): `src/RoffAfm.Mod` reads AFM files, troff's way and
dpost's, matching upstream's `afm.c` through `tools/afmdump.c`
(`tools/mkafmdump`) apart from the differences the user agreed to,
and its tests pass on the six BSD hosts. 5.3, OpenType, is done
(2026-12-07): `src/RoffOtf.Mod` reads OpenType, TrueType and CFF
fonts through pofonts' `OpenType`, matching upstream's `otf.c`
through `tools/mkotfdump` on every font on atla apart from the
differences the user agreed to, and its tests pass on the six BSD
hosts. Its test fonts are made by `tools/mkotftests`. 5.4 is done
(2026-12-07): `src/RoffUnimap.Mod`, glyph names and Unicode codes,
and `src/RoffFontMap.Mod`, a device's `FONTMAP`, match upstream's
`unimap.c` and `fontmap.c` through `tools/mapdump.c`
(`tools/mkmapdump`) apart from the difference the user agreed to, and
their tests pass on the six BSD hosts.
Of Phase 6, dpost, 6.1 is done (2026-12-07): `src/RoffDitroff.Mod`
and `src/RoffScan.Mod` read ditroff, matching upstream's `conv` and
`devcntrl` through `tools/ditdump.c` (`tools/mkditdump`) on its tests
and the corpus's ditroff, apart from the differences the user agreed
to, and its tests pass on the six BSD hosts. Of 6.2, chunk 1 is done
(2026-12-07, on atla): `src/dpost.Mod` writes the header, setup,
pages and trailer of ditroff with no text, with its options and
errors, matching the reference on its cases apart from the
differences the user agreed to. Chunk 2 is done (2026-12-07, on
atla): `src/DpostFont.Mod` and dpost's text set the fonts of `DESC`
in encoding 0, with the device map, sizes, motions, `x Height`,
`x Slant`, `Track`, `HorScale` and `%%DocumentFonts`, matching the
reference on its cases apart from the differences decision 11 makes;
`%g` is `src/RoffReals.Mod`'s. Chunk 3 is done (2026-12-07, on atla):
devps's AFM fonts (and OpenType ones, through RoffOtf) with their
encoding vectors, the special fonts, `-e`'s encodings 1 to 5 and
charlib match the reference on their cases, apart from the
differences decision 11 makes (`long-e2`, `long-e3`).
Chunk 4 is done (2026-12-07, on atla): `src/DpostSupply.Mod` supplies
the fonts of `x X SupplyFont` (PostScript, PFB, OpenType's CFF and
TrueType as Type 42), matching the reference on its cases (test fonts
in `test/supply`, from `tools/mksupplytests`) apart from the
differences in `docs/user/differences.md`, among them the user's
choices #1a, #2a, #3b and #4a (PLAN.md).
Chunk 5 is done (2026-12-07): dpost is clean under valgrind on atla
over its cases and the corpus's dpost runs, and its tests pass on the
six BSD hosts. Phase 6.2 is done.
Phase 6.3 is done (2026-12-07): dpost's paper sizes and boxes, PDF
marks, drawing, colors and pictures match the reference on their
cases apart from the differences the user agreed to, dpost is clean
under valgrind on atla over its cases and the corpus's dpost runs,
and its tests pass on the six BSD hosts.
Phase 6.4 is done (2026-12-07), and with it Phase 6: every corpus
document the reference troff sets for devps goes through both dpost
programs in `make compare` (47 of 50 runs the same, the other three
the manuals' agreed G2), and 21 of them are case tests
(`test/cases/dpost/corpus-*`, the ditroff's AFM paths made bare
names), passing on atla and the six BSD hosts.
Phase 7.1 is done (2026-12-07): `src/TroffChars.Mod` (`tchar`),
`src/TroffMsg.Mod` (messages, warning classes), `src/TroffNames.Mod`
(the name table) and `src/TroffRegs.Mod` (number registers, their
formats, the requests' actions and the built-ins' table) match
upstream's code through `tools/tchardump.c`, `tools/namedump.c` and
`tools/regdump.c`, and the reference troff on the documents in
`test/TroffRegsReqTest.Mod` and `test/TroffRegsRrTest.Mod`, apart
from the differences the user agreed to, and their tests pass on the
six BSD hosts.
Phase 7.2 is done (2026-12-07): `src/TroffMacros.Mod` (macros,
strings and diversions as `tchar` arrays, and the requests that make,
change and remove them) and `src/TroffEnv.Mod` (environments, `.ev`,
`.evc`) match the reference troff on the documents in
`test/TroffMacrosTest.Mod`, `test/TroffMacrosEditTest.Mod` and
`test/TroffEnvTest.Mod`, apart from the differences the user agreed
to, and their tests pass on the six BSD hosts.
Phase 7.3 is done (2026-12-08). Its modules are:

- `src/TroffInput.Mod`: the input stack, `getch` and names, and the
  abandon state (`Done`, `Resume`) in place of `longjmp`, with `.ex`,
  `.nx`, `.pso` and the recursion limits.
- `src/TroffCopy.Mod`: copy mode.
- `src/TroffNum.Mod`: expressions and the register requests.
- `src/TroffEscapes.Mod`: `getch`'s other escapes, through hooks for
  the layers above.

They match the reference troff on the documents in
`test/TroffInputTest.Mod`, `TroffCopyTest`, `TroffNumTest`,
`TroffEscapesTest` and `TroffDoneTest`, apart from the differences
the user agreed to. Their tests pass on the six BSD hosts.
Phase 7.4 is done (2026-12-09, poc 0.19.0). Its modules are:

- `src/TroffMain.Mod`: the request table and the main loop, with
  `.cc`, `.c2`, `.nop`, `.xflag`, `.cp`, `.em`, `.ev` and `.evc`.
- `src/TroffCond.Mod`: `.if`, `.ie`, `.el`, and the loops (`.while`,
  `.break`, `.continue`, `.return`, `.chomp`).
- `src/TroffStreams.Mod`: `.tm` and its kin, `.ab`, the streams,
  `.rd`, `.sy` and `.pm`.
- `src/TroffStrings.Mod`: `.rn`, `.rm`, `.als`, `.watch`,
  `.unwatch`, `.watchlength`, `.chop`, `.substring`, `.length`,
  `.index` and `.pc`.

They match the reference troff on the documents in
`test/TroffMainTest.Mod`, `TroffCondTest`, `TroffLoopTest`,
`TroffStreamsTest` and `TroffStringsTest`, apart from the differences
the user agreed to. valgrind is clean on the troff tests, and they
pass on the six BSD hosts.
Phase 7.5, the line builder, is done (2026-12-10, poc 0.19.0). Its
modules are:

- `src/TroffFonts.Mod` and `src/TroffWidth.Mod`: fonts, mounting,
  sizes and widths (t6.c), brought forward from 7.7.
- `src/TroffOut.Mod`: the ditroff output (n2.c, t10.c), and
  `.output`.
- `src/TroffLine.Mod`: lines, words, breaks and no-fill text, and
  `newline` without traps (n7.c), with `.nm`'s numbers.
- `src/TroffFill.Mod`: the requests of filling and adjusting, and
  `.nm`, `.nn` and `.mc` (n5.c).
- `src/TroffTabs.Mod`: tabs, leaders and fields.
- `src/TroffHyph.Mod`: the classic hyphenation (n8.c).

Their tests (`test/TroffWidthTest.Mod`, `TroffOutTest`,
`TroffFillTest`, `TroffTabsTest`, `TroffHyphTest`, `TroffNmTest`)
match the reference troff's ditroff byte for byte, apart from the
differences the user agreed to. valgrind is clean on the troff tests,
and they pass on the six BSD hosts.
Phase 7.6, pages, is done (2026-12-10, poc 0.19.0). Its new module is
`src/TroffPage.Mod`: the page (`.pl`, `.pn`, `.bp`, `.ne`, `.sv`,
`.os`, `.mk`, `.rt`, `.ns`, `.rs`), the traps (`.wh`, `.ch`, `.dwh`,
`.dch`, `.vpt`), the diversions (`.di`, `.da`, `.box`, `.boxa`,
`.dt`), `.tl`, `.unformat` and `.asciify`. TroffLine's `newline`,
`eject` and `findt` gained the traps and diversions, and TroffOut's
`pchar1` writes into diversions. Their tests (`test/TroffPageTest.Mod`,
`TroffTrapTest`, `TroffDivTest`, `TroffTitleTest`) match the
reference troff's ditroff byte for byte, apart from the differences
the user agreed to. valgrind is clean on the troff tests, and they
pass on the six BSD hosts.
Of Phase 7.7, the typesetter device, chunk 1 is done (2026-12-10,
poc 0.19.0): `src/TroffGlyphs.Mod`, characters by name, number and
Unicode code (`\(`, `\[`, `\C`, `\N`, `\U`, UTF-8 text, the special
fonts, `.fallback`, `.hidechar`). `test/TroffGlyphsTest.Mod` matches
the reference troff byte for byte, apart from the differences the
user agreed to (#1b, #2b, #3b among them). valgrind is clean on the
troff tests, and they pass on the five x86 BSD hosts.
Chunk 2 is done (2026-12-10, poc 0.19.0): `src/TroffFontReqs.Mod`,
the font requests (`.tr`, `.trin`, `.trnt`, `.ftr`, `.bd`, `.cs`,
`.fzoom`, `.fspacewidth`, `.spacewidth`), with `.asciify` giving
`.trin`'s characters back, and `.bd S F N` emboldening under every
xflag, as groff does (#1b). `test/TroffFontReqsTest.Mod` matches the
reference troff byte for byte, apart from #1b, it is clean under
valgrind, and the tests pass on the five x86 BSD hosts.
Chunk 3 is done (2026-12-10, poc 0.19.0): `src/TroffLig.Mod`,
ligatures (`.lg`, `.flig`, `.fdeferlig`, the ligatures of the font
mounted), with `.asciify` spelling them out, a ligature split at a
hyphen inside it (TroffLine's `movword`), and `.lg 2` making only
two-character ligatures, as groff does (#1b). `test/TroffLigTest.Mod`
matches the reference troff byte for byte, apart from #1b, it is
clean under valgrind, and the tests pass on the five x86 BSD hosts.
Chunk 4 is done (2026-12-10, poc 0.19.0): `src/TroffDraw.Mod`
(`\l`, `\L`, `\o`, `\b`, `\D`) and `src/TroffDevice.Mod` (`\A`,
`\T`, `\W`, `\P`, `.papersize`, `.mediasize`, `.trimat`, `.bleedat`,
`.cropat`), with TroffOut writing them and `\X` and `\Y`; `\Z` moved
to Phase 8.4 with `.char`. `test/TroffDrawTest.Mod` and
`test/TroffDeviceTest.Mod` match the reference troff byte for byte,
apart from #1b, #2b, #3b and decision 11's fixes, they are clean
under valgrind, and the tests pass on the five x86 BSD hosts.
Chunk 5 is done (2026-12-11, poc 0.19.0): `src/troff.Mod`, troff's
command line (n1.c's `main`: its options, `TYPESETTER`, `TROFFMACS`,
the date's registers, `-o`'s pages, `-s`'s stops, `-a`'s
`outascii`), with the built-ins `.A`, `.T`, `.V`, `.H`, `.F`, `.X`,
`.Y` and `$$`. Its 41 cases in `test/cases/troff` match the
reference troff, apart from #1b (`-V`), #2b, #3b, #4a (no signals
caught yet), #5a and a decision-11 fix; they are clean under
valgrind, and the tests pass on the six BSD hosts. Phase 7.7 is done.
Phase 7.8, the core corpus, is done (2026-12-11, poc 0.19.0): upstream's macro packages in `data/tmac` (six lines
changed, marked "poroff (2026-12-11)"; `pm`'s `.pi` commented out on
2026-12-12, Phase 8.4, chunk 2), the corpus's troff runs over
upstream's tbl tests and man pages and podoc's ms files
(`test/podoc`), every one the same as the reference's but the
manuals' (Phase 8.5), and `make valgrind`, clean over every tool's
cases on atla. The tests pass on the six BSD hosts.
Phase 8.1, hyphenation with patterns, is done (2026-12-11, poc
0.19.0): `src/TroffHnj.Mod` (libhnj, LGPL) matches upstream's
`hyphen.c` through `tools/hnjdump.c` (`tools/mkhnjdump`) on its
seven dictionaries (`data/hyphen`), and TroffHyph's
`.hylang`, `.hypp` and their registers match the reference troff's
ditroff in `test/cases/troff/hylang*`, apart from the differences the
user agreed to (#1b, #2b, #3b, and chunk 2's #1b). `.hylang` needs
`.do xflag 3`. valgrind is clean, and the tests pass on the six BSD
hosts.
Phase 8.2, microtypography, is done (2026-12-11, poc 0.19.0): in
`src/TroffKern.Mod`, kerning, tracking and OpenType features
(`.kern`, `.fkern`, `.kernpair`, `.kernafter`, `.kernbefore`,
`.track`, `.feature`) and hanging punctuation (`.lhang`, `.rhang`,
hung in TroffLine); in TroffLine, `.lsm`, and the word-space marks
and warnings; in
`src/TroffLetter.Mod`, letter spacing and shrinking (`.letadj`,
`.letspc`, `.letshp`, `.letcalc`, `.letstren`, `.letthresh`,
`.wrdspc`), `.wsmark`, `.wswarn` and their registers. Their cases in
`test/cases/troff` match the reference troff's ditroff, apart from the
differences the user agreed to. valgrind is clean, and the tests pass
on the six BSD hosts.
Phase 8.3, paragraph-at-once adjustment, is done (2026-12-12, poc
0.20.0): in `src/TroffPara.Mod`, `.padj`'s settings and registers,
the paragraph set at once (`parcomp`, `parpr`, `pbreak`, the traps
sprung inside it) and `penalty_rf`'s `.wscalc` modes, with the
adjacent penalties and letter adjustment. Its cases in
`test/cases/troff/para-*` match the reference troff's ditroff, apart
from the differences the user agreed to (#1b). `RoffReals.Double`
rounds the letter adjustment's steps to doubles, so the x87 on i386
gives what SSE does. valgrind is clean, and the tests pass on the
six BSD hosts and sadric.
Of Phase 8.4, chunk 1 is done (2026-12-12, poc 0.20.0):
`src/TroffCharTab.Mod` and `src/TroffCharReqs.Mod`, `.char`,
`.fchar`, `.rchar` and `\Z`, with the CHAR extended function's width,
kerning, letter space and output in TroffWidth, TroffLine and
TroffOut, and TroffGlyphs' look-ups of `.char`'s names. Its cases in
`test/cases/troff/char-*` match the reference troff's ditroff, apart
from a decision-11 fix (`char-eol`). valgrind is clean, and the tests
pass on the five x86 BSD hosts.
Chunk 2 is done (2026-12-12, poc 0.20.0): `src/TroffFileReqs.Mod`,
`.cf`, `.psbb` and `.db`, and in TroffOut `.pi` (through pounix,
waited for at exit, #1b) and `.lc_ctype` (a label, warned of if not
UTF-8, #2b); `tmac/pm`'s `.pi` is commented out until mpm (#3b). Its
cases in `test/cases/troff` (`cf*`, `psbb*`, `lc_ctype*`, `pi*`,
files in `test/files`) match the reference's ditroff, apart from the
`.differs` ones. valgrind is clean, and the tests pass on the five
x86 BSD hosts and sadric.
Chunk 3 is done (2026-12-12, poc 0.20.0): the corpus's `man.7`,
`picpack.1`, `addbib.1` and `mdoc.7`, which waited for `.char`, are
the same as the reference's in `make compare` (139 of 144, the other
five the manuals', Phase 8.5), and the tests pass on the six BSD
hosts. Phase 8.4 is done.
Of Phase 8.5, chunk 1 is done (2026-12-12, poc 0.20.0): kerns, zoom
and penalties reckoned in doubles, as the C's are (poc reads `72.0`
as a REAL, so LONGREAL literals take `D0`), with `doc/fonts` now the
same as the reference's in `make compare` (140 of 144, the other four
agreed) and `test/cases/troff/kern-precision`. valgrind is clean, and
the tests pass on the five x86 BSD hosts and sadric.
Chunk 2 is done (2026-12-12): groff's `meintro.me`, `meintro_fr.me`
and `letter.mm`, read from `/usr/share/doc/groff` on atla, are the
corpus's me and mm documents, the same as the reference's (143 of 147
in `make compare`, the other four agreed).
Chunk 3 is done (2026-12-12): case tests `test/cases/troff/tmac-*`
for me and its modules, mm, ms's modules, v, pictures, color, padj,
safe, vgrind, ptx, naa, taa and srefs, the same as the reference's,
and the tests pass on the six BSD hosts. Phase 8.5 is done.
Of Phase 9.1, nroff, chunk 1 is done (2026-12-12, poc 0.20.0): the
abstract device, `src/TroffDev.Mod` (#1a), with troff's typesetter
behind it (`src/TroffTypeset.Mod`), and troff's command in
`src/TroffCmd.Mod` under a thin `src/troff.Mod` (#2b); troff is
unchanged byte for byte, and valgrind is clean.
Chunk 2 is done (2026-12-12, poc 0.20.0): the terminal tables in
`data/nterm`, read by `src/TroffTerm.Mod` (n10.c's
`ptinit`), the same as the C's parse through `tools/termdump.c`
(`tools/mktermdump`) apart from decision 11's fixes
(`test/TroffTermTest`); the tests pass on the five x86 BSD hosts.
Chunk 3 (n6) is done (2026-12-12, poc 0.20.0): the font and
character state both devices share is in `src/TroffFontTab.Mod`
(#1b), and `src/TroffTerminal.Mod`, the terminal device's widths,
fonts, sizes, characters and `.char`'s names (the device's
`CharCode`), matches the reference nroff in `test/TroffTerminalTest`
on atla, apart from the user's choices #1b to #5b.
Chunk 4 (n10) is done (2026-12-12, poc 0.20.0): the terminal's
output in `src/TroffTerminal.Mod` (`ptout`, `move`, `plot`, bold,
underlining, `-h`, `twinit`, `twrest`, `.utf8conv`), with the pieces
of the shared files under NROFF the output needs and draw.c's
corners in `src/TroffPic.Mod`, matches the reference nroff in
`test/TroffNroffOutTest` (29 runs, `tools/mknroffout`), apart from
the user's #2b (a `.do` in a picture runs). troff's ditroff output
moved from TroffOut to `src/TroffDitOut.Mod` (#1a), TroffOut keeping
the output both devices share; troff is unchanged, valgrind is
clean, and the tests pass on the five x86 BSD hosts.
Chunk 5 (2026-12-13, poc 0.20.0): `src/nroff.Mod`, nroff's command
(TroffCmd's `Main(TRUE)`, with `-T`, `-h`, `-e`, `-q`, `-u`), and
the rest of the shared files' `#ifdef NROFF`s; `test/cases/nroff`
(178 cases: every troff case's input, and `term-*`) matches the
reference nroff apart from the agreed differences (#1b, a `.char`
name after `.rchar` written as nothing; #2b, `\[uXXXX]` and
`\[charNNN]` read always, in troff too, as groff reads them), and
the corpus's nroff runs are in `make compare`. valgrind is clean,
and the tests pass on the five x86 BSD hosts and sadric (before #2b,
which is pure Oberon, checked on atla). Phase 9.1 is done: at
4e638ef its tests pass on the six (2026-12-13).
Of Phase 9.2, the nroff corpus (2026-12-13, poc 0.20.0): 98 nroff
runs in `test/corpus.txt` (the man pages through `nroff -mandoc` and
`col -bx`, podoc's ms files, groff's me and mm documents), 92 the
same as the reference's and six differing only by the user's #1c
(every character outside ASCII underlined in italic, as groff does);
`make compare` gives 241 of 252, the other eleven agreed. Three of
the documents are case tests (`test/cases/nroff/corpus-*`), and
valgrind is clean. Phase 9.2 is done, and with it Phase 9: at
41a5cc4 the tests pass on the six (2026-12-13).
Of Phase 10.1, eqn's grammar, chunk 1 is done (2026-12-13, poc
0.20.0): bison's tables for `e.y` in `src/EqnTables.Mod` (made by
`tools/mkeqntables`), driven by `src/RoffLalr.Mod` (#1b), with the
lexer (`src/EqnLex.Mod`), input and output (`src/EqnIo.Mod`), the
simple actions (`src/EqnBox.Mod`, `src/EqnParse.Mod`) and the main
loop (`src/eqn.Mod`); the rest of the layout stops with "not yet
ported". Its 35 cases in `test/cases/eqn` match the reference apart
from decision 11's fixes and the user's #1b, #2a, #3b and #4b (a last
line with no newline read as if it had one). valgrind is clean, and
the tests pass on the five x86 BSD hosts and sadric.
Chunk 2 is done (2026-12-13, poc 0.20.0): the rest of the layout in
`src/EqnLayout.Mod` (`over`, `sqrt`, `sub` and `sup`, integrals,
`from` and `to`, `left` and `right`, piles, matrices, diacriticals,
`fwd`, `up`, `back`, `down`). Its 63 cases match the reference apart
from decision 11's fixes (a matrix with columns of unequal lengths
walked column by column) and the user's #1b and #2b (a delimiter
outside ASCII, or a troff escape, stacked whole); upstream's
`test/eqn` and the manuals' eqn runs are the same as the reference's
in `make compare`. valgrind is clean, and the tests pass on the five x86 BSD hosts and sadric.
Chunk 3 is done (2026-12-13, poc 0.20.0): neqn, one core with eqn
(`src/EqnMain.Mod` under thin `src/eqn.Mod` and `src/neqn.Mod`,
nroff's units chosen at run time, #3a), checkeq (`src/checkeq.Mod`),
in-line delimiters and checkeq's delimiter taken as whole UTF-8
characters (#1b, #2b), and eqnchar's tables in `data/pub`,
`utf-8` made from pounicode's Unicode 18.0.0 by `tools/mkutf8pub`
(#4b). neqn's 72 cases match the reference neqn apart from eqn's
agreed differences, checkeq's 13 apart from #2b; valgrind is clean,
and the tests pass on the five x86 BSD hosts.
Chunk 4 is done (2026-12-13, poc 0.20.0): eqn and neqn over every
document of the corpus that goes through them (144 runs, and
upstream's tbl tests and groff's `ms.ms`), all the same as the
reference's (`make compare`: 395 of 406, the other eleven agreed),
and five of them case tests (`test/cases/eqn/corpus-*`,
`test/cases/neqn/corpus-*`). valgrind is clean, and the tests pass on
the six BSD hosts. Phase 10.1 is done, and with it Phase 10 (Phase
10.2's work was done in 10.1's chunks).
Of Phase 11.1, pic's input, chunk 1 is done (2026-12-13, poc
0.20.0): flex's tables for `picl.l` (`tools/mkpiclex`,
`src/PicLexTables.Mod`) driven by `src/RoffFlex.Mod` (#2b), the
lexer's actions (`src/PicLex.Mod`) and `input.c` (`src/PicInput.Mod`),
with `getdata` (`src/PicMain.Mod`), give the same tokens and messages
as upstream's own lexer and input through `tools/piclexdump.c`
(`tools/mkpiclexdump`, `test/PicLexDumpTest`), with the reference's
memory bugs fixed (`test/PicLexFixTest`) and the user's #1b to #7b
made in both (warnings that let the picture through, a byte above
127 a token of its own, `upper right` with `upper` a macro, `-d`'s
trace); `make test` passes on atla (2026-12-13).
Chunk 2 is done (2026-12-13, poc 0.20.0): the rest of pic, the
parser's actions (`src/PicParse.Mod`, `picy.y`'s tables through
RoffLalr), objects and places (`src/PicObj.Mod`), the generators
(`src/PicGen.Mod`), the output (`src/PicPrint.Mod`), the functions
with glibc's `random()` (`src/PicMath.Mod`) and the command
(`src/pic.Mod`). Its 33 cases in `test/cases/pic` and the corpus's
pic runs match the reference apart from decision 11's fixes and the
user's #1b (a picture with a syntax error given up to its `.PE`, the
input going on), #2c, #3b, #4b, #5b, #6b, #7a and #8b (exit status 1
after an error); valgrind is clean, and `make compare` gives 397 of
408, the other eleven agreed. The tests pass on the five x86 BSD
hosts and sadric.
Phase 11 is done (2026-12-14): Phases 11.2 and 11.3's work was done
in 11.1's chunks, and at the phase's end the tests pass on the six,
rackhir with pounix a4002a6 installed for it. Two nroff cases of
Phase 9.2 that printed the day's date now pin it.
Of Phase 12.1, grap, chunk 1 is done (2026-12-14, poc 0.20.0): flex's
tables for grap's lexer (`src/GrapLexTables.Mod`, `tools/mkgraplex`)
with its actions and input (`src/GrapLex.Mod`, `src/GrapInput.Mod`,
`src/GrapMain.Mod`) give the same tokens and messages as upstream's
through `tools/graplexdump.c` (`test/GrapLexDumpTest`), with the
reference's memory bugs fixed (`test/GrapLexFixTest`). Chunk 2 is
done (2026-12-14, poc 0.20.0): the rest of grap (`src/GrapParse.Mod`,
`GrapAttr`, `GrapPlot`, `GrapTicks`, `GrapPrint`, `GrapMath`,
`GrapFor`, `GrapSym`, `GrapOut`, `src/grap.Mod`), with pic's
`random()` and format conversions moved to `src/RoffRandom.Mod` and
`src/RoffSprintf.Mod`. Its 64 cases in `test/cases/grap` (35 of Ted
Faber's example graphs among them) and the corpus's grap runs match
the reference apart from decision 11's fixes and the user's choices
(PLAN.md: ticks or grid with a list and no side a syntax error, the
frame's size set back at `graph`, ticks that never reach their limit
warned of); valgrind is clean, and the tests pass on the five x86 BSD
hosts and rackhir (standing in for sadric).
Phase 12.2 is done (2026-12-14), and with it Phase 12: grap's 46
cases made by the reference go through pic, troff and dpost in `make
compare` (542 of 554, the other twelve agreed, one of them
`grap faber-20.in | pic` by pic's #3b), and the tests pass on the six.
Of Phase 13.1, refer, chunk 1 is done (2026-12-14, poc 0.20.0): the
search (`src/RefText.Mod`, `RefKeys`, `RefInv`, `RefFgrep`,
`RefHunt`: `mkey`'s keys, the inverted index in the machine's format,
fgrep and hunt's look-up), matching the reference's `mkey`, `inv` and
`hunt` through `test/RefIndexTest` and `test/RefSearchTest`, apart
from the user's choices; the tests pass on the five x86 BSD hosts.
Chunk 2 is done (2026-12-14, poc 0.20.0): refer itself
(`src/refer.Mod`). Its 90 cases in `test/cases/refer` and the
corpus's refer runs (`test/refer/cite.ms` with ten sets of options,
upstream's two tests) match the reference apart from the user's
choices (PLAN.md, the survey's and chunk 2's #1a to #7a: records of
any length, the first of several hits, a new list after `$LIST$`, a
signal with no line before it on its own line, years to 2099, a query
with no words not found, `-p` with no database an error); valgrind is
clean, and `make compare` gives 558 of 571, the other thirteen
agreed, and the tests pass on the five x86 BSD hosts. The default
database, `papers/Ind`, waits for Phase 13.2's `indxbib`.
Of Phase 13.2, refer's companions, chunk 1 is done (2026-12-14, poc
0.20.0): mkey, inv and hunt (`src/mkey.Mod`, `inv`, `hunt`), commands
in `lib/poroff/reftools` (#1a), and indxbib (`src/indxbib.Mod`, #2a),
with `papers/Ind` made from `data/reftools/papers` at `make` and
`make install` (#7a). Their cases (`test/cases/mkey`, `inv`, `hunt`,
`indxbib`, `refer/default*`) match the reference apart from the
user's choices and decision 11's fixes; runcase's `.files` checks the
files a tool writes. valgrind is clean, and the tests pass on the
five x86 BSD hosts.
Chunk 2 is done (2026-12-14, poc 0.20.0): lookbib
(`src/lookbib.Mod`, running reftools' hunt through pounix) and
sortbib (`src/sortbib.Mod`, sorting in-process). Their cases
(`test/cases/lookbib`, `sortbib`) match the reference apart from
decision 11's fixes and the user's choices (#1b to #4b: every
letter's case folded, as GNU sort `-f` does in UTF-8, in sortbib and
refer's `-s`, `src/RefFold.Mod`, or ASCII's alone with `-A`;
every word of a `%` line a key); valgrind is clean,
and the tests pass on the five x86 BSD hosts.
Chunk 3 is done (2026-12-14, poc 0.20.0): addbib (`src/addbib.Mod`)
and roffbib (`src/roffbib.Mod`, running refer and nroff or troff from
the commands' directory, `RoffConfig.BinDir`). Their cases
(`test/cases/addbib`, `roffbib`) match the reference apart from the
user's #4a (the end of input at "Continue?" taken as `q`), #6b and
decision 11's fixes; valgrind is clean, `make compare` gives 563 of
576 (the other thirteen agreed), and the tests pass on the six.
Phase 13.2 is done.
Phase 14.1, the BSD hosts, was done as the phases went (2026-12-15).
Phase 14.2, speed, is done (2026-12-15, poc 0.20.0): `tools/timecorpus`
times the corpus against the reference; on atla the whole corpus takes
1.25 times the reference's time, nroff the most behind (1.9 times its
instructions on doc.tr). On i386 (cymoril, 1.96 times) most of the
rest is poc-rtl built at `-opt 0` there, for IEEE reals on the x87:
Peaseblossom's PLAN.md, "Ongoing implementation enhancements", item
27 (#3b). `src/RoffHeap.Mod` sets the collector's first chunk to 2 MB
for troff and nroff (#2a). The tests pass on the six.
Phase 14.3, memory, is done (2026-12-15, poc 0.20.0): `make
valgrind` is clean over every tool's cases, and `tools/memcorpus`
measures each corpus run's peak memory against the reference's (1.33
times on atla, most of it the collector's heap at twice the live data,
Peaseblossom's PLAN.md item 28, #2b). dpost's output streams are
chains of blocks (#1b): 11.2 MB where it took 16.3 on a document
supplying OpenType fonts. The tests pass on the six.
Phase 15.1, installing, is done (2026-12-15, poc 0.20.0): `make
install` adds upstream's man pages for the thirteen tools (and the
links checkeq.1, neqn.1, indxbib.1), five of section 7, and a new
`col.1` (#1a, #2a, #3a), with refer's and sortbib's `-A` and `-U`
(#4a); a document through refer, grap, pic, tbl, eqn, troff and
dpost, and nroff, from an installed copy outside the repository is
the reference's on atla and right on alerik, and `make uninstall`
leaves nothing. The tests pass on the five x86 BSD hosts.
Phase 15.2, the documentation, is done (2026-12-15): the user
guide in `docs/user/` (`building.md`, `installing.md`, `using.md`,
and `differences.md` with a contents list and a summary of what a user
would notice), and `docs/developer/modules.md`, every module's job,
layer and C origin, checked by `make test`. `LICENSE` lists every
module by licence. A `.lc_ctype` name with no codeset (`-mg`'s
`en_US`) is no longer warned of (#1b).
Phase 15.3, podoc, is done (2026-12-15): under `-mg` a line that
begins with an escape troff takes as it reads (`\f[CR].SH`) is text,
as groff reads it (#3b), and podoc's `--pdf-engine=poroff` (podoc's
Phase 33, ee3146b) sets its ms through poroff's commands to a PDF.
Phase 15 is done: at 37f354b the tests pass on the six (2026-12-15).
Of Phase 16.1, ptx and vgrind, chunk 1 is done (2026-12-16, poc
0.20.0): `src/ptx.Mod`, with `data/eign` and its man page. Its 37
cases in `test/cases/ptx` match the reference apart from the user's
#1b, #2b, #4a, #5b and decision 11's fix (lines of 50 characters or
more); valgrind is clean, and the tests pass on the five x86 BSD
hosts.
Chunk 2 is done (2026-12-16, poc 0.20.0): vgrind's filter,
`src/vfontedpr.Mod` with `src/VgrindDefs.Mod` and
`src/VgrindRegexp.Mod`, installed in `$(LIBDIR)` (`LIBTOOLS`), and
`data/vgrindefs`. Its 63 cases in `test/cases/vfontedpr` match the
reference apart from the user's #1b, #2b, #3b, #4b, #6b, #9b, a bad
option an error, and decision 11's fixes; `.ds =M` of standard input
comes through pounix's new `UnixFiles.FileStatus` (#5a). valgrind is
clean, and the tests pass on the five x86 BSD hosts.
Chunk 3 is done (2026-12-16, poc 0.20.0): `src/vgrind.Mod`, the
script as a program, its pipeline joined with no shell through
pounix's new `UnixProcesses.SetInputFrom` (#1a). Its 36 cases in
`test/cases/vgrind` match the reference apart from the user's #2b,
#3c (the first failure's status; a program that can't be run 127,
the later ones not run), #4a and #5a (a named file's old `index`
entries dropped), and the corpus's vgrind runs are the same as the
reference's (`make compare`: 566 of 579, the other thirteen agreed).
valgrind is clean, and the tests pass on the five x86 BSD hosts.
Phase 16.1 is done.
Of Phase 16.2, chunk 1 is done (2026-12-16, poc 0.20.0):
`src/picpack.Mod`, with its man page. Its 27 cases in
`test/cases/picpack` match the reference apart from the user's #2b,
#3b, #4b and decision 11's fixes (PLAN.md); poroff's dpost sets its
output, which the reference dpost can't read. valgrind is clean, and
the tests pass on the five x86 BSD hosts.
Chunk 2 is done (2026-12-16, poc 0.20.0, on atla): pm, mpm's page
maker (`src/pm.Mod`, `PmSlug`, `PmRange`, `PmPage`), installed in
`$(LIBEXECDIR)` and run by `-mpm`'s `.pi` under troff only, with a
man page of poroff's. Its 32 cases in `test/cases/pm` match the
reference apart from the user's #6b and decision 11's fixes, and the
corpus's seven `-mpm` runs are the same as the reference's
(`tools/reffix` making #3b and #4b; `make compare`: 573 of 586, the
other thirteen agreed). valgrind is clean on pm's and troff's
cases, and the tests pass on the five x86 BSD hosts and sadric.
Chunk 3 is done (2026-12-16, poc 0.20.0, on atla): dhtml
(`src/dhtml.Mod`, its scanner written by hand, #7a), with upstream's
`data/font/devhtml/CHAR` and its man page. Its 16 cases in
`test/cases/dhtml` match the reference apart from the user's #1b,
#2b, #3b (gaps as `height` in px, which `tools/reffix` makes of the
reference's `heigh`), #4b, #5b, #6b and #8b (the size kept after R;
the corpus's 26 dhtml runs compared without the size spans through
`tools/dhtmlsizes`), and those runs are the same as the reference's
(`make compare`: 599 of 612, 23 of them when set, the
other thirteen agreed). valgrind is clean, and `make test` passes on atla.
Phase 16.2 is done.
Of Phase 16.3, chunk 1 is done (2026-12-16, poc 0.20.0, on atla):
otf_info (`src/otf_info.Mod`, upstream's otfdump), printing what
RoffOtf reads through its new `dumper` hook (#5a), with upstream's
man page. Its 24 cases in `test/cases/otf_info` match the reference
apart from the user's #6a and #7b and RoffOtf's agreed differences,
and it gives what upstream's otfdump, built with RoffOtf's agreed
differences (`tools/afmdump.patch`), gives on `test/otf` and 1031
system fonts, apart from #7b and 64-bit widths. valgrind is clean,
and the tests pass on the five x86 BSD hosts.
Chunk 2 is done (2026-12-16, poc 0.21.0): ta (`src/ta.Mod`), troff's
ditroff on a terminal, pictures drawn in dots, waiting between pages
only when its output is a terminal and reading its commands from
`/dev/tty` (`!cmd` through pounix's `SetInputFile`), with a man page
of poroff's. Its 49 cases in `test/cases/ta` match the reference
apart from the user's choices and decision 11's fixes (PLAN.md), and
the corpus's 75 `ta -w` runs are the same as the reference's but one,
by #3b (`make compare`: 673 of 687, the other fourteen agreed).
valgrind is clean, and the tests pass on the five x86 BSD hosts and
sadric. Phase 16.3 is done: at 844dcd7 the tests pass on the six
(2026-12-17), and every upstream tool poroff ports is ported (Phase
16.4, a PDF writer, waits until the user asks).
Of Phase 16.4, dpdf, troff's output as PDF (the user's #1a to #10a
but #4b, PLAN.md), chunk 1 is done (2026-12-17, poc 0.21.0, on
atla): dpost's reading and the state that writes nothing are in
`src/DpostCore.Mod`, behind an abstract `Writer` (halt 109), dpost's
output the same byte for byte. Chunk 2 is done (2026-12-17, on atla):
`src/dpdf.Mod` with `src/DpdfFonts.Mod` and the PDF modules sets text
in the standard fonts, each with a ToUnicode map, its streams
compressed through polibz; `make test` and `make valgrind` pass.
Chunk 3 is done (2026-12-17, on atla): dpdf embeds the URW base 35
fonts (`src/DpdfUrw.Mod`, `src/DpdfEmbed.Mod`), found in
`URWFONTDIRS` (a make variable written into RoffConfig, which the
environment overrides), an `.otf` as the subset used, a `.t1` or
`.pfb` whole, Nimbus Roman standing in for Varitimes, warned of; its
cases use small fonts `tools/mkurwtests` makes in `test/urw`. Its 10
cases pass, valgrind is clean on them, and the tests pass on the five
x86 BSD hosts.
Chunk 4 is done (2026-12-17, on atla): dpdf draws `\D`'s drawing,
`x X SetColor`'s colors (reverse video too), `BeginPath` and
`DrawPath`, a path's PostScript read for what PDF can say, a
baseline's text set straight, and charlib's characters as their
`build_` procedures draw them (the user's #1a #2a #3b #4a #5a); its
25 cases pass, `make test` passes and valgrind is clean on them.
Of chunk 4a, part 1 is done (2026-12-17, on atla): dpdf embeds a
font mounted by its path or supplied by `x X SupplyFont` from its own
file (the user's #1a to #6a), OpenType and TrueType as subsets, a
TrueType or CID-keyed CFF font as a CIDFont, PFA and PFB whole, with
dpost's messages for a damaged supplied file; its cases use small
fonts `tools/mkembedtests` makes in `test/embed`, and dpost's 48
`supply-*` cases run through dpdf too. Its 73 cases pass, `make test`
passes and valgrind is clean on dpdf's and dpost's cases.
Part 2 is done (2026-12-17, on atla), and with it chunk 4a: Type 1
fonts, URW's and supplied, are embedded as the subset of their
CharStrings the document uses, with `seac`'s parts and the Subrs
(chunk 4's #2b), drawing as the whole fonts did. Its 74 cases pass,
`make test` passes and valgrind is clean on them.
Chunk 5 is done (2026-12-17, on atla): dpdf makes `x X PDFMark`,
`Anchor`, `Link` and `ULink` what ps2pdf makes of dpost's pdfmarks,
the document's information, an outline, named destinations in
`/Dests` and link annotations, the views and boxes moved by the
page's transformation, with dpost's mark code moved into DpostCore
(the user's #1a to #8a; dpost's own views under `-m` and the like are
Phase 17.10). On the troff manual its outline, destinations and links
are ps2pdf's, less the links to names never anchored. Its 81 cases
pass, `make test` passes and valgrind is clean on dpdf's and dpost's
cases. Since then `-u` warns of an anchor no link goes to, and a
link to a name anchored only where no page is shown is told apart;
dpdf's 82 cases pass and valgrind is clean on them.
Of chunk 6, pictures, part 1 is done (2026-12-17, on atla): dpdf
places `x X PI`'s PDF pictures (`src/PdfRead.Mod`, the user's #1a)
and its EPS and PostScript ones, made PDF by gs through
`src/RoffPipe.Mod` (#6a), as forms where dpost's `ps_include.ps`
puts them, the reading of `x X PI` shared with dpost
(`src/DpostPicture.Mod`); test pictures from `tools/mkpictests` in
`test/pictures`. Its 106 cases pass, `make test` passes and valgrind
is clean on dpdf's and dpost's cases; the tests pass on the five x86
BSD hosts. Part 2 is done (2026-12-17, on atla): dpdf places JPEG and
PNG pictures as images (`src/DpdfImage.Mod`), a JPEG's data as it is,
turned by its EXIF orientation, a PNG's decoded or, unless `-d`, its
data as it is with PNG's predictors, alpha a soft mask, ICC profiles
embedded (the user's #1a to #4a); test pictures from
`tools/mkpictests`. Its 115 cases pass, `make test` passes and
valgrind is clean on dpdf's cases. Part 3 is done (2026-12-17, on
atla): dpdf places SVG pictures, known by their content or gzipped,
made PDF by `rsvg-convert` (`RSVG_CONVERT` names another), a file's
picture given by its path so its relative references resolve (the
user's #1b #2a #3a #4b #5b). Its 120 cases pass, `make
test` passes and valgrind is clean on dpdf's and dpost's cases, and
the tests pass on the five x86 BSD hosts, cymoril skipping the SVG
cases its rsvg-convert 2.40 is too old for (`name.needs`).
Part 4 is done (2026-12-18, on atla): dpost makes PDF pictures EPS
through poppler's `pdftops` (`PDFTOPS` names another) and SVG ones
through `rsvg-convert` and then `pdftops` (`src/DpostConvert.Mod`),
and warns of and passes over JPEG and PNG ones (the user's #1a #2a
#3a #4a #5b), where heirloom's copies them in as PostScript; its
cases run stand-in converters from `test/files`. Its 189 cases
pass, `make test` passes and valgrind is clean on dpost's and dpdf's
cases, and the tests pass on the five x86 BSD hosts.
Chunk 7 is done (2026-12-18, on atla): `make pdfcompare` sets the
corpus's dpost runs through `dpost | ps2pdf` and dpdf and compares
their text and pixels (`tools/pdfcompare`, `tools/pdfsame`), all 75
passing, the `-mpm` run as expected; dpost and dpdf warn of a
character in no font (#1b); dpdf keeps troff's places under
`x X Track`, dpost upstream's drift (#1a #2a). Phase 16.4 is done: at
35b1544 the tests pass on the six (2026-12-18).
Phase 17.6 is done (2026-12-16, the user's #1b #2c #3a): the data
is in `data/tmac`, `font`, `nterm`, `hyphen` and `pub`, installed
directly under `$(PREFIX)/lib/poroff`, without upstream's `doctools`
level (decision 7, amended); the tests pass on the five x86 BSD
hosts.
Phases 17.5 and 17.7 are done (2026-12-16, poc 0.20.0, the user's
#1b #2a #3a and #2c with a list): `make install` lays out any
`PREFIX` as the FHS does, the data in `$(DATADIR)`
(`share/poroff`), vfontedpr and `reftools` in `$(LIBEXECDIR)`
(`libexec/poroff`), refer's default index in `$(INDEXDIR)`
(`lib/poroff`), with `LIBDIR` gone (decision 7, amended again);
`PROGRAM_PREFIX=po` installs the commands and their section-1 pages
as `potroff` and so on; and `$(DATADIR)/installed-files` lists what
was installed, for `make uninstall`. `make test`, `make compare` and
`make valgrind` pass on atla, a scratch check of four installs and
uninstalls passes there, and the tests pass on the five x86 BSD
hosts.
Phases 17.10 and 17.11 are done (2026-12-18, poc 0.21.0, on atla,
the user's #1a #2a #3a #4b): dpdf draws `-M`'s printer's marks about
the TrimBox; a mark's name may be any beginning of it, in dpost and
dpdf; `-M` with no TrimAt warns; and dpost moves its destinations'
views by the page's matrix (`DpostCore.PageMatrix`, moved from
dpdf), so under `-m`, `-a`, `-x`, `-y` and `-p landscape` they point
where dpdf's do. `tools/runcases` now fails a case with no `.out`
that writes output. `make test` passes and valgrind is clean on
dpdf's and dpost's cases.
Phases 17.1 and 17.12 are done (2026-12-18, poc 0.21.0, on atla, the
user's #1a #2a #3a #4a): troff finds glyphs by the Adobe Glyph
List's names (pofonts' `OpenTypeAgl`, its Phase 4) and by `uniXXXX`
and `uXXXX`, after heirloom's table, in `Un2tr`, `Tr2un` and dpdf's
ToUnicode (`RoffUnimap.More`, `Forms`, `CodeOf`); and troff and nroff
warn once of each character no font has, by default (`warn` starts
at 131073, `TroffMsg.Once`). `make test` passes, valgrind is clean on
troff's, nroff's and dpdf's cases, and `make compare` gives 658 of
687, the other 29 agreed (15 of them these warnings and the
Libertine manuals' double-struck letters).
Phase 17.13 is done (2026-12-22, the user's choice): `PROGRAM_PREFIX`
is `po` by default, so `make install` installs `potroff`, `potbl` and
so on, `PROGRAM_PREFIX=` giving upstream's names (decision 4,
amended), and it first removes what an earlier install listed. The
build tree and the tests keep upstream's names.
Phase 17.14 is done (2026-12-22, the user's #1b #2a #3a): upstream's
four manuals are in `docs/manuals`, unchanged, with PDFs made by `make
manuals` (atla, for its fonts) and committed, which `make install`
puts in `$(DOCDIR)`, `$(PREFIX)/share/doc/poroff`. Run `make manuals`
again when a change to troff or dpdf should show in them.
Phase 17.15 is done (2026-12-22, the user's #1a #2b #3b #4a): dpdf
moves pages as gropdf does (`x X pdf: pagename` and `switchtopage`),
and `-mpdf` (`data/tmac/pdf`, poroff's own) gives groff's `.pdfhref`,
`.pdfinfo` and the like, so podoc's ms has bookmarks, links and its
contents after the title page; `.output` writes UTF-8. Checked on
atla (`make test`, valgrind, the corpus), not yet on the BSDs.
Phase 17.16 is done (2026-12-22, the user's #3a): `-mm`'s table of
contents no longer prints `\f3` and `\fP` around its dots, one line of
`data/tmac/mmt`; podoc's mm writer (its Phase 38) uses it.
Phase 17.17 is done (2026-12-22, the user's #1a #2a #3a): `.ne` before
the first page no longer loses text, `\\` in a `\!` line of a diversion
is an escape, as in groff, and `-mm`'s `.MT` under `-mg`, cover sheet,
labelled `.EQ` in `.DS CB` and tables in footnotes are mended.
The reference is built on atla, and the BSD hosts have the packages
testing needs (below). All twelve decisions are made (PLAN.md).
Decision 12: polout's OpenType modules become pofonts, a font library shared
with polout, BSD 3-Clause, when Phase 5.3 is reached.
Decision 11: memory bugs in the C (reads or writes past a buffer,
through null or wild pointers, or of data left by an earlier line)
are fixed, not kept, without asking first.

## Sibling projects

Most conventions here come from the sibling Oberon projects in
`~/Repos/Oberon`. Read their `AGENTS.md` before redesigning anything
they already settled:

- **podoc**: the closest model, a program rather than a library: its
  case tests, `GNUmakefile`, halt codes from 100, and its PLAN.md's
  form. podoc's ms output is also part of poroff's corpus.
- **pounix**: processes and files (`UnixProcesses`, `UnixFiles`),
  for troff's `.pi`, `.sy`, `.open` and refer's helpers; its notes on
  the BSD hosts and valgrind.
- **Ropes**: strings with no fixed bound. poroff doesn't use it
  (`RoffStrings` serves), though it is installed for `-OC` on every
  host.
- **pounicode**: `Utf8`, `Unicode`, `Utf8Strings`, `Utf8Files`.
- **pofonts**: `OpenType` and its kin, the font library shared with
  polout (decision 12), which RoffOtf reads fonts through.
- **poDateTime**: `Calendar`, `Clocks`, `Instants`, `TimeZones`, for
  dpost's dates (`DpostDate`).
- **polibtls**: the fullest notes on testing on the BSD hosts.

## Reference material

| What | Where |
|---|---|
| Upstream source (the C being ported) | `/usr/local/sw/src/doctools/n-t-roff/heirloom-doctools`, at 2e9b0c6; <https://github.com/n-t-roff/heirloom-doctools> |
| Upstream home page | <https://n-t-roff.github.io/heirloom/doctools.html> |
| The reference build (atla) | `/usr/local/sw/versions/heirloom-doctools/191015-2e9b0c6`: commands in `ucb/`, data in `ucblib/doctools/`, man pages in `share/heirloom-doctools/man`. Not on `PATH` |
| Upstream's manuals | `doc/troff`, `doc/fonts`, `doc/just`, `doc/quickstart` in the source, each with its `.ps` |
| poc | `/usr/bin/poc` (0.21.0, f9db7f9c, on atla, the six BSD hosts and sadric, 2026-12-16, the libraries poroff uses built again with it on each); `~/Repos/Oberon/Peaseblossom/doc/users-guide.md`, `reference-guide.md` |
| Oberon-2 report | `~/Reference/Computer/Languages/Oberon/Oberon2.pdf` |
| groff, to compare by hand | `groff` on `PATH` on atla (1.25.0) |

### Rebuilding the reference

Only if it is lost or upstream changes. Build from a `git archive` of
the clone in a directory under `/usr/local/sw/tmp`, never in the clone,
with `PREFIX` in `mk.config` set to the install directory, `PATH`
limited to `/usr/bin:/bin` (Plan 9's `yacc` at
`/usr/local/plan9/bin/yacc` won't link), `make YACC='bison -y'
CFLAGS='-O2 -std=gnu17'`. The `-std=gnu17` is needed because GCC 15's
C23 makes `true` a keyword and `n5.c` assigns to it. eqn and neqn
then fail to link because bison makes `yyval` local. After the first
`make` generates `eqn/eqn.d/e.c` and `eqn/neqn.d/e.c`, edit each so
`YYSTYPE yyval;` is at file scope rather than inside `yyparse` (upstream's
`eqn/yyval.sed` means to do this but no longer matches bison's output),
then `make` and `make install` again. Remove the build directory after.

## Build

`GNUmakefile`, on podoc's and pounix's model (its header comment
documents it): `make` builds each tool, one per lowercase main module
`src/<tool>.Mod`, into `build/bin` (poc finds the other modules from
the imports); `make test`, `make compare` (atla only), `make case`,
`make clean`, `make install`, `make uninstall`, and `make valgrind`
(atla). The directories are written into the tools by a generated
module, `RoffConfig` (`tools/mkconfig`): the build tree's
(`build/share/poroff`, `build/libexec/poroff`, `build/lib/poroff`,
`build/bin`) in `build/bin` and the tests, the installed ones in what
`make install` installs, built apart in `build/install` (decision 7,
Phase 17.7). `POC` from `PATH`; output under `build/`; `.NOTPARALLEL`;
`POC_LIBRARY_PATH` unexported; the libraries from `POCLIBDIR`
(`~/.local/lib/poc`). Tools are built with `-lto`, and with `-opt 2`
on 32-bit x86, where poc's default is 0 (PLAN.md, Phase 1.3). The size
model is `-OC` only (decision 5), so
pounicode, pounix, pofonts, poDateTime and polibz (zlib, for dpdf,
Phase 16.4) must be installed for OC, as `make install` in
each does (their model is `-OC` too). pofonts must be at 3904f65 or later
(`OpenTypeAgl.Count` and `Entry`, its Phase 4, for troff's glyph
names, Phase 17.1; 931ee94 added `OpenType.PostScriptName`, for
dpdf). pounix must be at af60681 or later
(`UnixProcesses.SetInputFile`, its Phase 18, for ta's `!cmd`;
9d4b4f7 added `SetInputFrom`, for vgrind's pipeline;
cf242cf added `UnixFiles.FileStatus`, for vfontedpr's `=M` of
standard input, and 9611439 `UnixProcesses.Times`, for hunt's `-m`). `make install` puts the commands in
`$(BINDIR)`, `$(PREFIX)/bin`, `PREFIX` defaulting to `~/.local/poroff`
(decision 4), each name begun with `$(PROGRAM_PREFIX)`, `po` by default (Phases
17.5 and 17.13),
the data in `$(DATADIR)`, `$(PREFIX)/share/poroff`, vfontedpr and
refer's helpers (`reftools`) in `$(LIBEXECDIR)`,
`$(PREFIX)/libexec/poroff`, refer's default database and its index
(`papers`, from `data/papers`) in `$(INDEXDIR)`, `$(PREFIX)/lib/poroff`
(Phase 17.7), and the man pages from `man/` in `$(MANDIR)`,
`$(PREFIX)/share/man` (`tools/installman`, which puts the paths into
the `.in` pages); it lists the commands and pages in
`$(DATADIR)/installed-files`, which `make uninstall` reads, removing
them, the three directories and the directories left empty.

## Test

PLAN.md, "Testing", has the details. In short:

- `make test` runs the unit tests (`test/<Name>Test.Mod`, printing
  `ok   - `/`FAIL - `) and the case tests (`test/cases/<tool>/<name>.in`
  with `.args`, `.out`, `.err`, `.status`) through `tools/runcases`.
  A case runs as `tool [args] name.in`, or, if an empty `name.stdin`
  is there, as `tool [args] < name.in`; a `name.env` holds words
  `NAME=value` put in its environment (`TROFFONTS=../../otf/troff`);
  a `name.mtime`, a time as `touch -t` takes it, is made the `.in`'s
  modification time, the tool run under `TZ=UTC0` (vgrind's header).
  dpdf's picture cases run gs, found on `PATH`; their output is the
  same under gs 10.06.0, 10.07.1 and 10.08.0 (2026-12-17), since dpdf
  copies only what gs's page draws. Its SVG cases (`svg-*`) run
  rsvg-convert, found on `PATH`; their expected output is
  rsvg-convert 2.62.3's. A `name.needs`, a line `program version`
  (`rsvg-convert 2.50`), skips a case where the program is missing or
  older (OpenBSD i386's 2.40), and a `name.errsed`, a sed script, is
  applied to its standard error, to leave out another program's own
  wording.
  Expected `.err` and `.status`
  are left out when empty or 0. An empty `name.differs` marks a case
  that shows a difference listed in `docs/user/differences.md`: its
  expected files are poroff's, checked by hand.
  It needs no reference and runs on every host.
- `make case TOOL=tbl NAME=box` makes a case's expected files with the
  reference (`tools/mkcase`), from a `.in` (and `.args`) already there.
- `make test` also installs the man pages into `build/man` and
  formats each with the built `nroff -mandoc` (`tools/checkman`),
  comparing its messages with `test/man.expected`.
- `make test` also checks that `docs/developer/modules.md` lists
  every module in `src` and none that is gone (`tools/checkmodules`):
  a new module needs its row there.
- `make valgrind` runs every tool's cases again, each run under
  memcheck (`tools/vgcases`, `test/poc-gc.supp`), and fails on a memory
  error, a block lost, a descriptor open at exit (`tools/vgfds`) or an
  output that differs; `VGTOOLS=troff` runs one tool's.
- `make compare` runs poroff and the reference over `test/corpus.txt`
  (`tools/compare`), keeping outputs and diffs in `build/compare`.
  A corpus line ending ` ==> <setter>` also counts a run as "same when
  set" if its text differs but the reference's setter (`troff -ms`
  and so on) makes the same of both sides.
- `make pdfcompare` (atla) sets the corpus's dpost runs both ways,
  `dpost | ps2pdf` and `dpdf`, and compares the PDFs' text and pixels
  (`tools/pdfcompare`, `tools/pdfsame`), keeping them in
  `build/pdfcompare`; `UPSTREAM` is upstream's source tree, and the
  runs expected to differ are in `test/pdfcompare.expected`.
- Everything runs under `LC_ALL=C.UTF-8`, by bare command name, and
  `tools/normalize` changes only the font and macro directories'
  paths and dpost's dates, in standard output and standard error.
- `tools/reffix` makes in the reference's standard output and error,
  for `mkcase` and `compare` only, the agreed differences that show in
  nearly every document (for now, tbl's `.nr 31 \n(.f` lines and its
  shares of a spanning entry's width, the two lines of dpost's
  color.ps that poroff fixes, and troff's doubled "Can't load font"),
  so the rest is still compared byte for byte.

A difference from the reference is a bug until the user agrees it is
deliberate, and then it is listed in `docs/user/differences.md` with
its test.

## The machines

**atla** (this machine, Fedora 44, x86-64) is the main development and
test machine: poc, valgrind, the reference build, groff, ghostscript
(`gs`, `ps2pdf`) and poppler-utils (`pdftotext`).

### Testing on the BSD hosts

| Host | System | heirloom-doctools package | Its commands |
|---|---|---|---|
| alerik | FreeBSD 15.1 amd64 | 191015 | `/usr/local/heirloom/bin` |
| rackhir | FreeBSD 15.1 arm64 | 191015 | `/usr/local/heirloom/bin` |
| artos | NetBSD 11.0 amd64 | 160308 | `/usr/pkg/heirloom-doctools/bin` |
| yishana | NetBSD 11.0 i386 | 160308 | `/usr/pkg/heirloom-doctools/bin` |
| jherek | OpenBSD 7.9 amd64 | 191015p1 | `/usr/local/heirloom-doctools/bin` |
| cymoril | OpenBSD 7.9 i386 | 191015p1 | `/usr/local/heirloom-doctools/bin` |

Each has poc, gmake and git. On 2026-11-23 heirloom-doctools, groff,
ghostscript and poppler-utils were installed on each, as binary
packages, as root (`pkg install` on FreeBSD, `pkgin install` on
NetBSD, `pkg_add` on OpenBSD). `tbl | troff | dpost | ps2pdf |
pdftotext` was checked on each. OpenBSD's `grep` takes no `\|` in a
basic expression, so GNU grep 3.11 was installed on jherek and cymoril
on 2026-12-12 (`pkg_add ggrep`, as root), as `ggrep`; use `grep -E`
with `|`, which every host's takes, or `ggrep` there. rackhir is arm64, the only non-x86
host. In other projects it is used only after asking, since it builds
packages. The user named it for poroff's testing on 2026-11-23, but
don't run anything heavy there while it may be building.

Since 2026-12-12 (the user's rule, replacing that of 2026-12-10,
which ran every chunk on the five x86 hosts), the hosts run:
- at the end of each phase, on all six;
- on a chunk that changes floating-point code (RoffReals, dpost's
  arithmetic, eqn's sizes, pic, grap), on the five x86 hosts and
  sadric (arm64, where fused multiply-adds, NaN signs and
  out-of-range conversions can differ);
- on a chunk that changes how poroff talks to the system (files,
  processes, the terminal, the locale), on the five x86 hosts.
Any other chunk is checked on atla alone (`make test`, `make
compare`, `make valgrind`): pure Oberon gives the same everywhere.
rackhir is slow, so it is kept for the end of each phase, for
FreeBSD on arm64, and a chunk's arm64 run is on **sadric**. Say which
hosts a run used: "the five x86 BSD hosts", "the five and sadric",
or "the six".

**sadric** is a Raspberry Pi 400 (arm64, 4 cores, 4 GB) running
Raspberry Pi OS (Debian), reachable only from home, as
`ssh sadricstar`. It is Linux, so `make` is GNU make and no `PATH`
change is needed; it has no heirloom-doctools and no valgrind. Its
poc was 0.19.0 (8db37914) on 2026-12-12, when pounicode (027c296),
ArgParser (7a5b7d8, which Ropes's poc build needs), Ropes (f285362),
pounix (6ac3b87), pofonts (201ca69) and poDateTime (a842772) were
installed there, each from a `git archive` of its HEAD after its own
tests passed there. Run poroff's tests there as on the BSD hosts:

    ssh sadricstar 'd=$(mktemp -d ~/tmp/poroff-t.XXXXXX) || exit 1
      cd $d || exit 1; tar -xf - && make test; echo "gmake-exit: $?"
      cd && rm -rf "$d"' < T/tree.tar > T/sadric.log 2>&1

Log in by `ssh <host>`, or `ssh root@<host>` for root. Put
`/usr/pkg/bin:/usr/local/bin` on `PATH` and use `gmake`. Copy the
working tree there (`tar` less `build/` and `.git`) into a directory
under `~/tmp`, run `gmake test`, judge by make's exit status and count
`FAIL` and `assertion failed` lines, and remove it all when done. Never
work in a checkout on a host. From atla, all six at once:

    tar -cf T/tree.tar --exclude=./build --exclude=./.git .
    for h in alerik rackhir artos yishana jherek cymoril; do
      ssh $h 'd=$(mktemp -d ~/tmp/poroff-t.XXXXXX) || exit 1
        cd $d || exit 1; tar -xf - &&
        PATH=/usr/pkg/bin:/usr/local/bin:$PATH gmake test
        echo "gmake-exit: $?"; cd && rm -rf "$d"' \
        < T/tree.tar > T/$h.log 2>&1 &
    done; wait

with T a session directory under `/usr/local/sw/tmp`. OpenBSD's
`mktemp` needs at least six Xs. Each host needs
pounicode, pounix, pofonts, poDateTime and polibz installed for `-OC`
in `~/.local/lib/poc`; polibz (41f9ec9, from a `git archive`, its
tests passing there) was installed on the five x86 hosts on
2026-12-17, and on rackhir on 2026-12-18 with pofonts (966cb54,
after 931ee94), each from a `git archive`, its tests passing there;
sadric had polibz by 2026-12-18. pofonts
3904f65 (its Phase 4, for Phase 17.1) was installed on the six and
sadric on 2026-12-18, each from a `git archive`, its tests passing
there. librsvg
(rsvg-convert, for dpdf's SVG cases) was installed on the six on
2026-12-17, as root: `librsvg2-rust` on FreeBSD (2.62.3, by the
user), `librsvg` on NetBSD (2.62.3) and OpenBSD (2.62.1 on jherek,
2.40.21, the C one, on cymoril, the only one for i386); sadric has
2.60.0 (by the user, 2026-12-18), with which poroff's tests pass
there, the SVG cases among them (2026-12-18, at 869364d). pofonts was there at its 9bc2a0b on 2026-12-07,
and poDateTime's `Calendar` and `TimeZones` were there for `-OC` on all
six on 2026-12-07 (which version is still to be checked);
pounix was installed on all six on 2026-11-23 (from a `git archive` of
its HEAD, fd77666, after its `gmake test` passed there), and must be
reinstalled there when poroff needs a newer one. pic needs
`UnixErrors.ERANGE`, so pounix a4002a6 was installed, the same way,
on the five x86 hosts and sadric on 2026-12-13, and on rackhir on
2026-12-14. hunt's `-m` needs `UnixProcesses.Times` (pounix's Phase 15), so
that pounix (9611439, from an archive of its working tree after its
tests passed there) was installed on the six and sadric on
2026-12-15. vfontedpr needs `UnixFiles.FileStatus` (pounix's Phase
16, cf242cf), so pounix's working tree with it, the same as cf242cf,
was installed the same way on the five x86 hosts on 2026-12-16, its
tests passing there; rackhir and sadric have it through 9d4b4f7 (below). vgrind needs `UnixProcesses.SetInputFrom` (pounix's Phase 17, 9d4b4f7),
installed the same way on the five x86 hosts on 2026-12-16, its
tests passing there, and on rackhir on 2026-12-16 (from a `git
archive` of 9d4b4f7, its 176 tests passing there), and on sadric on 2026-12-16 the
same way, its tests passing there. ta needs
`UnixProcesses.SetInputFile` (pounix's Phase 18, af60681): on
2026-12-16, after poc 0.21.0 came to the five x86 hosts and sadric,
pounicode, pounix (its working tree, the same as af60681), pofonts
and poDateTime were built again with it there, each from an archive,
its tests passing there first, and on rackhir the same way on
2026-12-16, once its poc was 0.21.0. On 2026-12-09 all six
had poc 0.19.0, which refuses libraries written by an older poc, and
the five were built again there with it (in another session; their
versions not recorded here). Exact comparisons are made on atla
against the reference build: the BSD packages are older (NetBSD's by
three years), so on the BSDs poroff runs only its own committed
expected outputs. The packaged tools are there to look at a difference
by hand. Put their directory first on `PATH`.

## Conventions

- **Claim only what has been verified**, here and in PLAN.md, with the
  date and the version that showed it.
- **Throwaway work goes under `/usr/local/sw/tmp`** in a directory for
  the session, removed when done. `/tmp` is a RAM disk on atla.
- **Port by meaning, not by line.** Each module says, in its first
  comment, which C files and functions it comes from and under which
  licence. Follow the research's mappings (`tchar`, macro storage,
  devices, abandoning, parsers). Where the C is unclear, read it until
  it is clear and write down what it does. Don't guess.
- **Programmer errors halt** with the codes in PLAN.md, "Halt codes"
  (from 100), listed below as they are assigned. Bad input never halts.
  It gets the C tool's diagnostic.
- **Comments explain why.**
- **Record decisions and findings in PLAN.md as they happen**,
  including upstream bugs found, and whether poroff reproduces each.
- **Commit only when asked.** Commit messages are short and say why.

## Halt codes

| Code | Module | Meaning |
|---|---|---|
| 100 | RoffDiag | a message begun (`Begin`, `Start`) while another is open |
| 101 | RoffDiag | `End` with no message open, or `Exit` with one unfinished |
| 102 | RoffArgs | `Get` of an argument that isn't there |
| 103 | RoffInput | a `Read` or `Close` of a closed `Reader` |
| 104 | RoffUnimap | `Add` or `AddUni` of a code outside 0..FFFF |
| 105 | RoffScan | `Unget` with no room left |
| 106 | TroffDev | a `Device` method the device doesn't define |
| 107 | RoffLalr | a `Parser` method the parser doesn't define |
| 108 | RoffFlex | a `Scanner` method the scanner doesn't define (`Read`) |
| 109 | DpostCore | a `Writer` method the writer doesn't define |
