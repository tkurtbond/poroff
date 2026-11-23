# Porting the Heirloom Documentation Tools to Oberon-2

The scope, potential and risks of poroff, a port of the Heirloom
Documentation Tools to idiomatic Oberon-2, built with poc, the
Peaseblossom Oberon Compiler. Written 2026-11-23. It is the basis of
[PLAN.md](../../PLAN.md). The decisions it leaves open are listed at the
end ("Open questions").

Most of what follows was checked against the source, not taken from
the documentation. The source is the local clone,
`/usr/local/sw/src/doctools/n-t-roff/heirloom-doctools`, at 2e9b0c6
("otf.c: incorporate @reffort 's changes to enable use of OpenType
kerning tables", 2024-08-11), and was measured with `wc`, `grep` and
`ctags`. Facts about poc come from
`~/Repos/Oberon/Peaseblossom/doc/users-guide.md` and
`reference-guide.md` (poc 0.15.0, `peaseblossom-0.15.0-1.fc44`, on
atla).

## Summary

- **What it is.** The Heirloom Documentation Tools are Gunnar Ritter's
  2005–2007 modernization of OpenSolaris's ditroff, continued since 2016
  by Carsten Kunze (n-t-roff on GitHub). They comprise troff and nroff, the
  PostScript postprocessor dpost, the preprocessors tbl, eqn, neqn, pic,
  grap and refer, and a dozen smaller tools. About 75,000 lines of C,
  2,800 of C++ (mpm), 1,600 of yacc and lex, and macro packages, font descriptions and
  hyphenation patterns. Heirloom troff adds to ditroff: Unicode and UTF-8
  input, PostScript Type 1, OpenType and TrueType fonts loaded directly,
  kerning, letter spacing, hanging punctuation, paragraph-at-once
  adjustment, long names and many groff extensions.
- **What is hard.** One program, troff, is 60% of the code and
  is one tangle. Its eleven main files (about 700 functions) all call one
  another, and Oberon-2 forbids cyclic imports. Its character type is a
  64-bit integer with bit fields. Environments are stored as raw bytes
  inside the macro buffer. It leaves deep recursion with `longjmp`,
  and it compiles twice, as nroff and as troff, through 100 `#ifdef NROFF`s.
  Each has an Oberon answer (below), but the port can't be a
  line-by-line translation of troff. It has to be restructured.
- **What makes it feasible.** The tools are filters joined by text: the
  preprocessors write troff input, troff writes device-independent
  troff output ("ditroff", plain text), and dpost turns that into
  PostScript. Each stage can be ported and tested alone against the C
  original. The test is exact comparison of each stage's text output.
  The reference build is on atla, and the BSD hosts have packages. A
  port can go one stage at a time and be correct at every step.
- **What it is worth.** A typesetter with bounds-checked arrays and a
  garbage collector, with no unchecked buffers (troff has a long history
  indexed by hand). It builds wherever poc does, on Linux and the BSDs on
  amd64, i386 and arm64. podoc's ms writer would no longer need groff
  to make PDFs. And it gives reusable Oberon modules: AFM and
  OpenType font parsing, Liang hyphenation, and PostScript output.
- **Recommendation.** Do it, in this order: the test harness and
  conventions; the small filters (soelim, col, checknr); tbl; the font
  modules; dpost; troff, its core first and then its typographic
  extensions; nroff as a second device inside the same program; eqn;
  pic; grap; refer; then the rest. Leave out the obsolete devices
  (devaps, daps). Settle the licence question before any translated code
  is committed (see "Licences").

## The Heirloom Documentation Tools

### Components

Lines of C, yacc and lex at 2e9b0c6, by directory (`find -name '*.[chyl]'
| xargs cat | wc -l`; mpm, the one C++ program, counted with its `.cc`
files):

| Component | Lines | What it does | From | Licence |
|---|---:|---|---|---|
| troff (`troff/`, incl. `troff.d`, `nroff.d`, `libhnj`, `dpost.d`) | 48,547 | the formatter, both nroff and troff, and dpost | OpenSolaris ditroff | CDDL 1.0 (libhnj: LGPL) |
| … of which dpost (`troff.d/dpost.d`) | ~7,000 | ditroff to PostScript | OpenSolaris | CDDL |
| … of which `otf.c` | 3,649 | OpenType/TrueType/CFF font loading | Ritter | CDDL |
| refer (refer, addbib, lookbib, sortbib, indxbib, roffbib) | 5,829 | bibliographies | 4.4BSD | BSD (Regents) |
| pic | 4,402 | pictures | Plan 9 v4 | Lucent Public License 1.02 |
| tbl | 3,911 | tables | 4.4BSD | BSD (Regents) |
| eqn, neqn, checkeq | 3,363 | equations | 4.4BSD | BSD (Regents) |
| grap | 3,327 | graphs (a pic preprocessor) | Plan 9 | Lucent Public License 1.02 |
| vgrind | 1,887 | program listings | 4.4BSD | BSD (Regents) |
| ptx | 705 | permuted index | Ritter, after Unix | Caldera (BSD-like) |
| col | 654 | reverse line feeds for nroff | OpenSolaris | CDDL |
| checknr | 637 | checks macro use | 4.4BSD | BSD (Regents) |
| mpm | 2,818 (C++) | page makeup (a ditroff postprocessor) | Plan 9 | Lucent Public License 1.02 |
| picpack | 609 | packs pictures into ditroff output | OpenSolaris | CDDL |
| soelim | 151 | expands `.so` | 4.4BSD | BSD (Regents) |
| `stuff/`, `include/` | 487 | shared helpers | — | — |

Inside troff (`wc -l`), the largest files are `dpost.c` (4,813), `otf.c`
(3,649), `t6.c` (3,599, troff's fonts and widths), `n7.c` (3,592, line
filling and breaking), `n5.c` (2,558), `n1.c` (2,515), `n3.c` (2,377),
`n4.c` (2,053), `afm.c` (1,202), `t10.c` (1,140) and `tdef.h` (1,057).
yacc and lex: `eqn/e.y` 215, `pic/picy.y` 345, `pic/picl.l` 300,
`grap/grap.y` 410, `grap/grapl.l` 240, `troff.d/dhtml/dhtml.l` 89.

Besides code, the tools need data that a port uses as it is: the macro
packages (`troff.d/tmac.d`: ms, me, mm, man, mdoc, and more), the
device descriptions and font files (`troff.d/font`: devps, devpost, devhtml
and others; devps uses AFM metrics), the PostScript prologues
(`troff.d/postscript/*.ps`), the nroff terminal tables
(`nroff.d/terms.d`), and the hyphenation patterns
(`libhnj/hyphen.d`, ten dictionaries, LPPL and LGPL).

### How the pieces fit

    soelim | refer | grap | pic | tbl | eqn | troff -Tps | dpost > out.ps
                                            nroff         | col  > out.txt

Each arrow is a text stream. troff writes ditroff, a line-oriented
device-independent language (`x T ps`, `x res 72000 1 1`, `x font 1 R
.../R.afm`, `p1`, `s12`, `f1`, `H720`, `V1000`, `cH`, `w`, `n12 0`, `D`
drawing commands). dpost reads it and writes PostScript. There is no
direct PDF writer. dpost passes `pdfmark` operators through, and PDF is
made by `ps2pdf`. This separation is what makes a staged, tested port
possible.

### State upstream

Upstream is quiet. The last commit is from 2024-08-11, four commits
since 2023, and the latest release is 191015 (2019). FreeBSD and
OpenBSD package 191015 and NetBSD packages 160308. poroff would be
porting a stable target that won't move under it. That also means
upstream won't fix bugs the port turns up, so poroff should record them in
PLAN.md and decide case by case whether to reproduce or fix them.

## The target: Oberon-2 with poc

What poc gives that the port relies on (reference guide, sections 1–3):

- **Integers of exact widths under either size model**: `HUGEINT`
  (64 bits), `SYSTEM.INT8..INT64`, unsigned `SYSTEM.CARD8..CARD64`,
  `SYSTEM.LSH`/`ROT` at the operand's width, `SET64`. troff's 64-bit
  `tchar` fits in a `HUGEINT`, and `int` in `INTEGER` under `-OC`.
- **Dynamic open arrays** (`NEW(p, n)`), records with type-bound
  procedures, procedure variables, garbage collection.
- **Runtime modules**: `Files` (riders over bytes), `Strings`, `Math`,
  `MathL`, `Platform` (environment, `System`), `Args`, `Out`/`Err`,
  `Coroutines`.
- **Your libraries**, installed in `~/.local/lib/poc`: pounicode
  (`Utf8`, `Unicode`, `Utf8Strings`, `Utf8Files`), pounix
  (`UnixProcesses`, `UnixFiles`), ArgParser and Ropes.
- **Calling C** (users guide, section 9), for what has no Oberon
  equivalent. poroff should need almost none, since none of the
  tools links a library beyond libc.

What it lacks, and where each lack bites:

| Lack | Where it bites |
|---|---|
| Cyclic imports | troff's n1–n9, t6 and t10 all call one another (below) |
| A preprocessor | 100 `#ifdef NROFF`, 19 `#ifdef EUC`, 9 `DEBUG` in troff |
| Non-local exits (`setjmp`/`longjmp`) | troff's error recovery (`n1.c`, `n2.c`), `.return` from nested macros (`n3.c`), `otf.c`'s parse errors |
| Unions and casts between record and array | environments stored inside `corebuf` |
| Variadic procedures | `errprint` and friends: about 50 `printf`-style calls in troff alone |
| String concatenation | everywhere messages are built (sibling projects use an `Append`) |
| A parser generator | eqn, pic, grap (yacc), pic, grap, dhtml (lex) |

## Mapping the C to Oberon-2

### The character type, `tchar`

`tdef.h:390`: `typedef int64_t tchar`. A troff character is a 64-bit
word: 22 bits of character code (`cbits`), 8 bits of font (`fbits`),
24 bits of size (`sbits`), a motion flag `MOT` at bit 21, a zero-width
flag `ZBIT` at bit 63, and flags for copy mode, adjustable space and
transparency, all read and set by macros. Everything in troff (input,
macro bodies, diversions, the line being filled) is a stream of these.

**Recommendation:** keep the packed representation as a `HUGEINT`
behind a small module (`Tchars`: `Code`, `Font`, `Size`, `IsMotion`,
`SetCode`, ...), as the macros are now. A record per character would be
more idiomatic, but it would multiply memory several times over. It
would also make storing characters in macro bodies a copy rather than a
word, and the bit layout is observable: `\N`, motions and the `.tm`
of a diverted character depend on it. The module makes the packing a
detail one file owns, which is the idiomatic part. Note that bit 63
makes the value negative as a `HUGEINT`. Tests must cover the flag
accessors at the sign bit, and comparisons must go through the
accessors.

### Macro storage and environments, `corebuf` and `filep`

Macros, strings and diversions live in one growing array of `tchar`,
`corebuf`, addressed by `filep` (an `int` offset), in blocks of `BLK` =
128 linked through `blist[]` (`n3.c` `alloc`, `ffree`, `wbf`, `rbf`).
The three environments (207 lines of `struct env` in `tdef.h`) are
stored in the same array: `n5.c:1196` is `return &((struct env
*)corebuf)[*number]`. Environment switching is a struct copy (`env =
*np`). Diversions keep their own saved environment (`n3.c:1406`).

**Recommendation:** give each macro, string and diversion its own
growable `POINTER TO ARRAY OF HUGEINT`, and make an environment a
heap record (`Environment`) with record assignment for the switch. The
reading side's state (the input stack: `ip`, `frame`) becomes a record
pointing at a macro and an index. This is the largest semantic change
in troff, because `filep` arithmetic is everywhere `n3.c` and `n5.c`
touch macros (`.am`, `.rn`, `.rm` of a macro being read, `.als`
aliases sharing a body, `.chop`, `.substring`). It has to be specified
from the C, request by request, before it is written. An alias must keep
sharing its body, and removing a macro while it is being read must
stay safe. The garbage collector makes the second easy where the C
counts references.

### The call graph: troff is one strongly connected tangle

`ctags` over troff's C files gives 700 functions. Counting a call
from one file to a function defined in another:

    n1  -> n2 n3 n4 n5 n7 n9 t10 t6
    n2  -> n1 n3 n5 n7 n9 t10 t6
    n3  -> n1 n2 n4 n5 n7 n9 t6
    n4  -> n1 n2 n3 n7 n9 t6
    n5  -> n1 n2 n3 n4 n7 n9 t6
    n7  -> n1 n2 n3 n4 n5 n8 n9 t10 t6
    n8  -> n1 n3 n4 t6
    n9  -> n1 n2 n3 n4 t10 t6
    t6  -> afm fontmap n1 n2 n3 n4 n5 n7 n9 t10 unimap
    t10 -> afm fontmap n1 n2 n3 n5 n9 t6 unimap
    afm -> n1 otf t6;  otf -> afm n1;  fontmap -> n7

Every n-file reaches every other, through `getch` (reading input,
which expands escapes, which can call anything), `width` and `setfont`
(fonts), and the requests. The file split is historical, not a
layering. Two global tables tie it together: `ext.h` declares 519
`extern`s, and the request table (`ni.c`, 91 two-letter requests;
`n3.c`, 135 long-named extensions) calls into every file.

Oberon-2 forbids a cycle of imports. There are three ways out, and the
port should combine them:

1. **Layer by what things are, not by the C files.** Bottom to top:
   `Tchars`; diagnostics; the registers and names (number registers,
   strings, the name table); macro storage; fonts and widths; the
   environment; the input stack and `getch` with escapes; the line
   builder (fill, adjust, hyphenate); the page (traps, diversions); the
   output device; the requests. Most calls go down this stack.
2. **Procedure variables for the calls that go up.** `getch` must be
   able to call a request handler, and fonts call back into input for
   `.fp` with a file name. A small `TroffHooks` module of procedure
   variables, set by the top module at start-up, breaks each upward
   edge. It is the Oberon form of a forward declaration across
   modules.
3. **The request table as data.** A hash table from name to a record
   with a procedure variable, filled by each module that implements
   requests, replaces `initcontab[]` and the long-name table. Requests
   then live in the module that owns their state (`.nr` with
   registers, `.ft` with fonts).

The layering has to be designed before troff's code is ported, and
should be tried early on a skeleton (PLAN.md, Phase 1). If it doesn't
hold, the fallback is fewer, larger modules. poc has no known limit on
module size, but that must be checked too.

### nroff and troff from one source

troff's n-files compile twice, once with `-DNROFF` and the files in
`nroff.d` (`n6.c`, `n10.c`, terminal tables), once with those in
`troff.d` (`t6.c`, `t10.c`, fonts). The 100 `#ifdef NROFF` sit in
the shared files.

**Recommendation:** one program with an abstract output device, an
`Device` record with type-bound procedures (`Width`, `SetFont`,
`MoveTo`, `PutChar`, `Draw`, ...) and two extensions,
`TypesetterDevice` (ditroff output with fonts) and `TerminalDevice` (the
terminal tables, character-cell output). Each `#ifdef` becomes a call
on the device, or a test on its properties (resolution, whether it can
draw). The installed `nroff` and `troff` choose the device by `-T` or by
their name. This is the most idiomatic part of the port and the one
that pays off most: the logic shared between them is written once, not
in two compilations. It also forces the decision on each `#ifdef` to be
explicit, which is where bugs between nroff and troff tend to hide.

### Leaving deep recursion: `setjmp`/`longjmp`

troff uses it in three places: `n1.c` `main`'s loop takes `setjmp(sjbuf)`
and `n2.c` returns to it (three `longjmp`s: errors that abandon the
current input, and `.ex`/`.nx`); `n3.c:1019` leaves nested macro frames
for `.return`; `otf.c` uses its own `breakpoint` to abandon a malformed
font. eqn, pic and grap don't use it.

**Recommendation:** an explicit "unwinding" state. The routine that
would `longjmp` sets a module variable (`Input.abandon` or similar) and
returns. Each loop that reads input checks it after each character and
returns. For `.return` this is a matter of popping frames until the
right one is found, which the input stack already does. For `otf.c` a
font parser that returns `FALSE` up each level is plain Oberon. It is
more code than `longjmp`, and every loop must be checked. Missing one means
troff carries on after an error. Tests must include each `longjmp`
case. `Coroutines` could run the main loop as a coroutine and abandon
it, but that would make the control flow harder to follow, not easier.

### Diagnostics without varargs

`errprint(fmt, ...)` and `fdprintf`, and similar in every tool.

**Recommendation:** a diagnostics module with `Begin`, `String`, `Int`,
`Char`, `End` (and a `Warn` taking a warning class, as troff's `.warn`
does), writing to standard error with the input file and line number
from the input stack. Messages should match the C's text where tests
compare them.

### Text, locale and Unicode

troff calls `setlocale(LC_CTYPE, "")` (`n1.c:143`), then `mbtowc` and
`wctomb`, and supports EUC under `#ifdef EUC`. Character codes in
`tchar` are Unicode code points (22 bits). Fonts map them through
`unimap.c` and the AFM or OpenType glyph names.

**Recommendation:** read and write UTF-8 only, through pounicode's
`Utf8`. Drop EUC and other locales. The input encoding today depends
on the user's locale, so poroff would differ from heirloom troff only
under a non-UTF-8 locale. This should be recorded as a deliberate
difference. The word-boundary hooks in `n9.c` (`wdbdg`, `wddlm`,
procedure pointers) are set to stubs everywhere but Solaris
(`wdbindf` returns 6 and `wddelim` a space, `n9.c:838` and after), so
the port needs only what the stubs do.

### Parsers: yacc and lex

eqn's grammar (215 lines) leans on yacc's precedence declarations for
its famous ambiguities (`sub`/`sup`, `over`, `from`/`to`). pic (345) and
grap (410) are larger and conventional. Their lexers (`picl.l`,
`grapl.l`) handle macros and `copy` files, so they are more than
tokenizers.

**Recommendation:** hand-written recursive-descent parsers with
precedence climbing for the expression and box grammars. There is no
Oberon yacc to hand. Writing an LALR generator to emit Oberon would be
a project of its own. Coco/R is LL(1) and would not take these
grammars as written. The oracle is the C program's output on the test
corpus, so a grammar difference shows up as an output difference. Each
parser should be built from the `.y` file rule by rule, with each
precedence declaration written down as the test that checks it.

Note: eqn's C needs `yyval` to be global (`eqnbox.c:31`: `extern YYSTYPE
yyval`), which bison doesn't give. The upstream build fixes the
generated file with `eqn/yyval.sed`, but that script looks for a
line (`#ifdef YYTYPE_UINT8`) that today's bison no longer writes, so
it fails without notice. This came up building the reference (below).
The Oberon parser has no such dependency.

### Floating point

troff and dpost have about 90 uses of `double`/`float` (point sizes
with fractions, `.ss`, kerning scales, AFM units, PostScript
coordinates). Byte-exact output means the same rounding as C. poc's
`LONGREAL` is IEEE double and `ENTIER`/`MathL.round` are defined.
Each conversion (`(int)x` is truncation toward zero, not `ENTIER`'s
floor) must be translated by its meaning, and tests must include
negative values.

### Processes and files

troff runs commands for `.pi` (a pipe from troff's output, `n1.c:1949`),
`.sy` (`system`, `n1.c:2028`) and `.open`/`.opena`/`.write`, refer runs
`deliv` and `sort`, grap and refer call `system`. pounix's
`UnixProcesses` covers fork/exec with pipes. `Platform.System` covers
`system`. Temporary files: troff has none since 2005 (`corebuf` is in
memory), but refer's `indxbib`/`sortbib` use them. Font files are read
whole and parsed. `Files` riders read bytes, and OpenType's big-endian
fields are read by hand.

### Command lines

troff's arguments (`-mXX`, `-rAN`, `-nN`, `-oLIST`, `-Tdev`, `-Fdir`,
`-u`, `-z`, `-a`, `-i`, `-q`, flags glued to their values) are not
GNU style, and every macro package and every script expects them as
they are. ArgParser (podoc's) is a GNU-style parser. **Recommendation:**
parse each tool's arguments by hand, to the C's rules, in a module
shared by the tools for what they have in common.

### Fixed sizes and growth

Heirloom already replaced most fixed tables with `realloc`ed ones
(`NM`, `NN`, `NEV`, `evlist`, `blist`). In Oberon each becomes an open
array grown by copying, with the growth in one procedure per table.
Bounds checks stay on. They are the point of the port. A bounds trap
is a bug found, not a crash to suppress.

## Testing

### The reference

The original is the oracle. The reference is heirloom-doctools at
2e9b0c6, built on atla (2026-11-23) from a `git archive` of the clone
and installed in `/usr/local/sw/versions/heirloom-doctools/191015-2e9b0c6`
(`ucb/` binaries, `ucblib/doctools/` data). It is not on `PATH`. Tests
name it by a make variable. Building it needed two workarounds, both in
the build copy only, not the clone:

- **GCC 15 defaults to C23**, where `true` is a keyword, and `n5.c:1696`
  assigns to a variable named `true`: build with `CFLAGS='-O2
  -std=gnu17'`.
- **bison keeps `yyval` local to `yyparse`**, and eqn and neqn need it
  global (`extern YYSTYPE yyval` in `eqnbox.c`). Configured without a
  `yacc` on `PATH` (Plan 9's yacc at `/usr/local/plan9/bin/yacc` needs
  Plan 9's libc and fails to link), the build used `bison -y`, and the
  generated `e.c` in `eqn/eqn.d` and `eqn/neqn.d` was edited to
  declare `YYSTYPE yyval` at file scope. That is what upstream's
  `eqn/yyval.sed` means to do, but its pattern doesn't match
  bison 3's output.

Confirmed on atla the same day: `troff` writes ditroff with `x font`
lines naming the AFM files by absolute path. `dpost` turns it into
PostScript that `gs -sDEVICE=txtwrite` reads back as the input text.
`nroff` makes bold by overstriking.

### Comparing outputs

Each stage is compared on its own:

- **Preprocessors**: poroff's tbl, eqn, pic, grap, refer against the
  reference's on the same input, byte for byte.
- **troff**: ditroff output byte for byte, after replacing the font
  directory in `x font` lines with a fixed token.
- **nroff**: its output byte for byte, before `col`.
- **dpost**: PostScript byte for byte, less the `%%CreationDate` line
  (upstream's own tests strip it with `sed`).
- **End to end**: `gs -sDEVICE=txtwrite`, and `pdftotext` after
  `ps2pdf`, as a sanity check that what is made is readable, not
  as the main comparison.

The corpus: upstream's `test/` (eqn, grap, pic, refer, tbl, each with
expected `.ps` and `.more` outputs), the four documents in `doc/`
(fonts, just, quickstart, and the troff user's manual, a large real
document), the man pages in the tree under `-man` and `-mdoc`, and documents
written for each request and escape as they are ported. podoc's ms and
output (`-t ms`) is a second real corpus, though podoc writes for
groff's ms, so differences between groff's and heirloom's ms must be
told apart from poroff's bugs. Tests for diagnostics compare
standard error too.

Differences that are deliberate (UTF-8 only, fixed bugs) are listed
in PLAN.md with the test that shows each.

### The hosts

atla (Fedora 44, x86-64, poc 0.15.0) is the development and test
machine, with valgrind, groff 1.25.0, ghostscript and poppler-utils,
and the reference build. The BSD hosts check portability, as in the
sibling projects. On 2026-11-23 these packages were installed on each
host with its package tool, as root: heirloom-doctools, groff,
ghostscript and poppler-utils.

| Host | System | heirloom-doctools | Where |
|---|---|---|---|
| alerik | FreeBSD 15.1 amd64 | 191015 | `/usr/local/heirloom/bin` |
| rackhir | FreeBSD 15.1 arm64 | 191015 | `/usr/local/heirloom/bin` |
| artos | NetBSD 11.0 amd64 | 160308 | `/usr/pkg/heirloom-doctools/bin` |
| yishana | NetBSD 11.0 i386 | 160308 | `/usr/pkg/heirloom-doctools/bin` |
| jherek | OpenBSD 7.9 amd64 | 191015p1 | `/usr/local/heirloom-doctools/bin` |
| cymoril | OpenBSD 7.9 i386 | 191015p1 | `/usr/local/heirloom-doctools/bin` |

On each host, `tbl | troff | dpost | ps2pdf | pdftotext` on a
one-cell boxed table and a line of text gave back the text (checked
2026-11-23). Use the packaged tools by putting their directory first on
`PATH`. groff there is 1.24.2 (FreeBSD), 1.24.1 (NetBSD) and 1.22.4
(OpenBSD).

The BSD packages are older than the reference (NetBSD's by three years),
so exact comparisons belong on atla, against the reference build. On
the BSDs, poroff runs its own tests, whose expected outputs were made on
atla, and those check that poroff behaves the same on every system.
The packaged heirloom-doctools there is for looking at a difference by
hand. rackhir is arm64, the only non-x86 host, and is the one place
where a host-dependent difference (alignment, `char` signedness in the
C reference, floating point) could show.

## Potential

- **Memory safety in a program that needs it.** troff parses untrusted
  text into dozens of fixed and growing buffers indexed by hand.
  Bounds checks, checked `NIL` and a collector remove whole classes of
  bugs, and make the rest halt with a location rather than corrupt
  output.
- **One program for nroff and troff**, with the device as an
  abstraction rather than a compile-time switch. The difference between
  them becomes readable.
- **A typesetter wherever poc goes.** It needs no libraries beyond
  poc's runtime and libc. podoc already builds on systems too small or
  unusual for pandoc, and its ms writer makes PDFs only through groff.
  With poroff, podoc → poroff → dpost → ps2pdf would need no C++
  toolchain. (mom is groff's own and uses groff's extensions, so
  podoc's mom output would still need groff.)
- **Reusable modules**: AFM and OpenType/CFF/TrueType parsing, Unicode
  glyph mapping, Liang hyphenation with TeX patterns, a PostScript
  writer, and a ditroff reader (for previewers and converters,
  e.g. a ditroff-to-PDF writer later, which would retire the `ps2pdf`
  step).
- **A readable troff.** The heirloom source is 1970s C with 2000s
  additions in the same style. A modular Oberon troff, documented
  module by module, would be a reference for how troff actually works.

## Risks

| Risk | Likelihood | Effect | Mitigation |
|---|---|---|---|
| troff's call graph doesn't layer cleanly in Oberon modules | high | rework; very large modules | design the layering first; hooks for upward calls; a skeleton in Phase 1 |
| Macro-storage rewrite changes behaviour (`filep` semantics, aliases, removing a macro being read) | high | subtle output differences | specify from the C first; tests per request; byte comparison against the reference |
| A missed exit check after replacing `longjmp` | medium | troff carries on after an error or `.ex` | one tested case per C `longjmp` site |
| Hand-written eqn/pic/grap parsers differ from yacc on edge cases | medium | wrong equations or pictures | rule-by-rule from the `.y`; tests on the precedence declarations; upstream tests |
| Floating-point conversions differ (truncation vs floor, rounding) | medium | off-by-one positions in output | translate each by meaning; negative-value tests; rackhir for the non-x86 check |
| Performance: bounds checks, `HUGEINT` on i386, the collector | medium | slower than C (troff runs per document, so 2–3× is acceptable) | measure on the corpus from the start; profile `getch` and the line builder |
| Size: ~75,000 lines, troff alone ~36,000 | certain | a long project | phases that each end with something usable and tested; troff's core before its extensions |
| Licences: a translation is a derived work, of CDDL, BSD, LPL, LGPL code | certain | poroff can't be under one licence | decide before committing translated code (below) |
| Upstream bugs reproduced faithfully | medium | known bugs in a new program | record each; fix where the user agrees, with a test showing the deliberate difference |
| poc bugs or limits (module size, deep recursion, large `CASE`) | low–medium | blocked work | report in Peaseblossom's tracker, as sibling projects do; the Phase 1 skeleton exercises them early |
| The packaged references on the BSDs differ from 2e9b0c6 | certain | misleading comparisons there | compare only on atla; BSDs run poroff's own expected outputs |

## Licences

A port is a translation of the source, so it is a derivative work. Each
translated module carries the licence of the C it came from:

- CDDL 1.0 (OpenSolaris): troff, nroff, dpost, col, picpack, and
  Ritter's additions to them, including `otf.c`. CDDL is per file:
  each file translated from CDDL code stays under CDDL with its header,
  and may be combined with files under other licences.
- BSD (Regents of the University of California, with the advertising
  clause in some files, to be checked file by file): tbl, eqn, refer,
  vgrind, soelim, checknr.
- Lucent Public License 1.02: pic, grap, mpm.
- Caldera (the Ancient Unix licence, BSD-like): ptx and some utilities.
- LGPL: libhnj (hyphenation).
- LPPL and LGPL: hyphenation pattern files, used as data.

poroff's own new code, the test harness and the build can be BSD
3-Clause, as in the sibling projects, but the repository as a whole is a
collection. Its LICENSE has to say so, listing each module's licence, as
upstream's `LICENSE.d` does. This is the user's decision.

## Scope

**In scope:** troff and nroff (one program, two devices), dpost, tbl,
eqn and neqn, pic, grap, refer and its tools, soelim, col, checknr, and
the data they need (macro packages, fonts, prologues, terminal tables,
hyphenation patterns), used unchanged.

**Later:** ptx, vgrind, mpm, picpack, dhtml (ditroff to HTML, a lex
program), `ta` (a ditroff-to-terminal previewer), `otfdump`/`otf_info`
(diagnostic tools that share `otf.c`), and a direct ditroff-to-PDF
writer.

**Out:** devaps and daps (the Autologic APS-5 phototypesetter),
`makedev`'s binary font format (heirloom's troff reads text font
descriptions directly), EUC and non-UTF-8 locales.

## Open questions

These needed the user's decision. All six were settled on 2026-11-23,
and PLAN.md's "Decisions" records the answers.

1. **Licence.** Each module under the licence it came from, with a
   LICENSE that lists them (recommended), or something else?
2. **Exactness.** Byte-identical output to the reference as the rule,
   with each deliberate difference listed (recommended), or "the same
   rendered result"?
3. **UTF-8 only**, dropping locales and EUC (recommended)?
4. **Names.** Installed as `troff`, `nroff`, `tbl` … under their own
   prefix (as heirloom installs into `ucb/`), or with a prefix, e.g.
   `potroff`, to avoid clashing with groff on `PATH`? And the module
   prefix: one per tool (`Troff…`, `Tbl…`, `Eqn…`), or one for all
   (`Ro…`)?
5. **Size model.** `-OC` only (recommended: troff's `int` is 32 bits
   and its `tchar` 64), or both, as podoc does?
6. **Order.** Is podoc's need (troff, tbl, eqn, dpost, with ms) the
   first target, putting refer, pic and grap after a usable
   troff?
