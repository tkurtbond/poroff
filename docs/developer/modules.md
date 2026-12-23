# poroff's modules

Every module in `src/`, by layer: what it does, and the C it was
ported from. The C files are heirloom-doctools' at 2e9b0c6, named from
the tool's directory (troff's `n1.c` is `troff/n1.c`, dpost's
`dpost.c` is `troff/troff.d/dpost.d/dpost.c`). Each module's first
comment says more, and names the C functions it holds.

`make test` checks this list against `src/` (`tools/checkmodules`):
a module missing from a table here, or a name here with no module,
fails it. A module is listed by its name in backquotes at the start
of a table row.

A module ported from the C keeps the C's licence (decision 1): CDDL
for troff, nroff, dpost, col, picpack, the font readers and eqn's grammar
(`e.y`: `EqnTables`, `EqnParse`); the Regents of the University of
California's for the rest of eqn, tbl, refer and its companions,
checknr, soelim, checkeq and vgrind; Caldera International's for ptx; the
Lucent Public License for pic and grap; BSD 2-Clause (Carsten
Kunze's) for `RoffFontMap`, `TroffPic` and `dhtml`; the LGPL for `TroffHnj`.
A module written for poroff ("new" below) is BSD 3-Clause. LICENSE
has the details.

One generated module is not in `src/`: `RoffConfig`, the data and
command directories, written into `build/` by `tools/mkconfig`
(decision 7).

## The layers

The tools share the `Roff*` modules. Above them each tool has its own
prefix (`Tbl`, `Dpost`, `Troff`, `Eqn`, `Pic`, `Grap`, `Ref`), and
its command is the lowercase module named for it. Oberon-2 allows no
cycle of imports, so where the C calls up (troff's `getch` running a
request, a font's reading calling back into the input), the lower
module holds a procedure variable that a higher one sets when it
starts: a hook (heirloom-doctools-port.md, "The call graph: troff
is one strongly connected tangle"). Each hook is described in the module that declares it.

The modules the tools share, bottom to top:

    RoffStrings  RoffOut  RoffReals  RoffCtype  RoffHeap  RoffRandom
    RoffLalr  RoffFlex  RoffVersion
            |
    RoffArgs  RoffDiag  RoffData  RoffSprintf  RoffUnimap
            |
    RoffInput  RoffGetopt
            |
    RoffScan  RoffDev  RoffFontMap
            |
    RoffAfm  RoffDitroff
            |
    RoffOtf

troff and nroff are one formatter with two devices (PLAN.md, Phase
9.1). Its layers, bottom to top, each importing only those below it:

    command          troff, nroff -> TroffCmd
                                |
    devices          TroffTypeset (ditroff)   TroffTerminal (nroff)
                                |
    lines, pages     TroffLine  TroffFill  TroffPage  TroffPara
    and requests     TroffKern  TroffFontReqs  TroffCharReqs
                     TroffDevice  TroffFileReqs
                                |
    output           TroffOut  TroffDitOut  TroffPic
                                |
    characters       TroffWidth  TroffGlyphs  TroffLig  TroffLetter
    and widths       TroffHyph  TroffTabs  TroffDraw
                                |
    requests'        TroffMain
    table, main loop            |
    fonts            TroffFontTab  TroffFonts
                                |
    reading input    TroffInput  TroffCopy  TroffNum  TroffEscapes
                     TroffCond  TroffStreams  TroffStrings
                                |
    state            TroffRegs  TroffMacros  TroffEnv  TroffCharTab
                     TroffTerm  TroffHnj
                                |
    foundations      TroffChars  TroffNames  TroffMsg  TroffDev

The fonts sit above the input because reading `.fp`'s arguments
needs `TroffNum`. The device is abstract below its own band: `TroffDev` declares the `Device` whose methods
(widths, fonts, output) the shared code calls, and `TroffTypeset` and
`TroffTerminal` define them.

## The shared modules

| Module | What it does | From |
|---|---|---|
| `RoffStrings` | Strings of any length; `atoi` and `basename` as the C has them | new |
| `RoffOut` | Standard output, buffered as stdio buffers it | new |
| `RoffReals` | `%g`, `%f` and `strtod` as glibc does them; reals rounded to doubles | new |
| `RoffCtype` | glibc's C.UTF-8 character classes and widths | new, from glibc 2.43's answers |
| `RoffHeap` | The collector's first chunk for troff and nroff | new |
| `RoffPipe` | A program run over bytes in memory, its output and messages kept, with no temporary file and no deadlock (dpdf's gs) | new |
| `RoffRandom` | glibc's `random()`, seeded with 1, for pic and grap | new |
| `RoffLalr` | bison's LALR(1) parser, driving a grammar's tables | new, from bison's `yacc.c` |
| `RoffFlex` | flex's table-driven scanner | new, from flex's `flex.skl` |
| `RoffArgs` | The command line and the environment, whole | new |
| `RoffDiag` | Messages on standard error, and exits | new |
| `RoffData` | Where the data directory's parts are | new |
| `RoffVersion` | poroff's version, for `-V`, set by `make set-version` | new |
| `RoffSprintf` | C's `snprintf` of doubles, for pic's and grap's formats | new |
| `RoffUnimap` | PostScript glyph names and Unicode codes | `unimap.c`, `t6.c` |
| `RoffInput` | Input files a byte or a line at a time | new |
| `RoffGetopt` | glibc's `getopt`, for dpost, dhtml, picpack and otf_info | new |
| `RoffScan` | `getc`, `ungetc` and `fscanf` over ditroff | `dpost.d/misc.c` |
| `RoffDev` | A device's `DESC` and text font files, or a plain device of no `DESC` (otf_info's) | `makedev.c`, `dev.h` |
| `RoffFontMap` | A device's `FONTMAP` | `fontmap.c` |
| `RoffAfm` | AFM files, and the tables of a font | `afm.c` |
| `RoffDitroff` | Reading ditroff a command at a time | `dpost.c` |
| `RoffOtf` | OpenType and TrueType fonts' metrics, through pofonts, told to otf_info's printer as they are read | `otf.c` |

## col, checknr, soelim, checkeq

| Module | What it does | From |
|---|---|---|
| `col` | Filters reverse and half-line motions out of nroff's output | `col/col.c` |
| `checknr` | Checks troff input for unmatched pairs and unknown requests | `checknr/checknr.c` |
| `soelim` | Puts the files `.so` names in place | `soelim/soelim.c` |
| `checkeq` | Reports eqn's unmatched delimiters and `.EQ`/`.EN` | `eqn/checkeq.d/checkeq.c` |

## tbl

| Module | What it does | From |
|---|---|---|
| `TblInput` | Input files as one stream, the options among them, messages | `t1.c`, `te.c`, `t0.c` |
| `TblTable` | One table: its options, format and data, and questions about them | `t..c`, `t0.c`, `t4.c`, `tt.c`, `ti.c` |
| `TblTroff` | The troff around a table, and text blocks as diversions | `tf.c`, `tg.c`, `t0.c` |
| `TblSpec` | The options line and the format | `t3.c`, `t4.c` |
| `TblRead` | The data, row by row | `t5.c`, `tm.c`, `ts.c` |
| `TblWidth` | Column use, delimiters, and the troff that measures columns | `tb.c`, `tc.c`, `t6.c` |
| `TblLine` | Horizontal rules | `tu.c`, `tt.c` |
| `TblVert` | Vertical lines | `tv.c` |
| `TblPut` | The troff for one row | `t8.c`, `t7.c` |
| `TblRun` | The troff for a whole table | `t7.c` |
| `tbl` | The command | `t1.c`, `t2.c` |

## dpost

| Module | What it does | From |
|---|---|---|
| `DpostDate` | The date in the header and the PDF marks; `SOURCE_DATE_EPOCH` | new, for `dpost.c`'s `header` and `pdfdate` |
| `DpostOut` | The output streams, kept in memory | new, for `dpost.c`'s temporary files |
| `DpostRequest` | `-R`'s requests | `dpost.d/request.c` |
| `DpostFont` | Font positions and loading fonts into them | `dpost.c`, `misc.c` |
| `DpostCore` | What dpost and dpdf share: reading ditroff, the place, fonts and sizes, pages, paper, links' looks and the PDF marks (bookmarks, anchors' and links' names, the document's information), with the output behind an abstract `Writer` | `dpost.c` (`conv`, `devcntrl`, `arguments`, `t_size`, `t_papersize`, `t_cutat`, `mbs2pdf`, `orderbookmarks`, `pref`), `misc.c` (`error`, `out_list`) |
| `DpostSupply` | The fonts `x X SupplyFont` names: PFA, PFB, CFF, Type 42 | `dpost.c`, `otf.c` |
| `DpostPicture` | What dpost and dpdf share of pictures: `x X PI`'s fields, the frame, the flags and the page, the files and in-line pictures read (and which was which), and a PostScript picture's comments scanned for its page, bounding box and prologue | `pictures.c`, `ps_include.c` |
| `DpostConvert` | A PDF or SVG picture made EPS for dpost: a PDF's page through pdftops, an SVG through rsvg-convert and then pdftops (through `RoffPipe`), each made once; and the converters' messages, which dpdf shares | new |
| `dpost` | The command, and the writer of PostScript behind `DpostCore`, pictures placed by `ps_include.ps` | `dpost.c`, `misc.c`, `glob.c`, `pictures.c`, `ps_include.c` |

## dpdf

| Module | What it does | From |
|---|---|---|
| `PdfFile` | A PDF file built in memory: objects numbered ahead, streams compressed through polibz's Zlib or not (`-d`), the cross-reference table | new |
| `PdfEnc` | The standard fonts' built-in encodings, as glyph names by code, made by `tools/mkpdfenc` | new, from devps's `R.afm`, `S.afm`, `ZD.afm` |
| `DpdfFonts` | dpdf's PDF fonts: the glyphs used, by code, with overflow fonts, the special fonts' adjustments and ToUnicode maps | new, the adjustments from `dpost.ps`'s `Sdefs` and `S1defs` |
| `DpdfUrw` | Where the URW base 35 fonts are: `URWFONTDIRS`'s directories, from the environment or `RoffConfig`, and a table of the 35 standard fonts' URW files under 2020's and 2003's names | new |
| `DpdfEmbed` | A standard font's URW font embedded: an OpenType font's CFF as the subset a document uses, a Type 1 font's CharStrings cut to the same, with its descriptor and its glyphs' boxes | new |
| `PdfRead` | A PDF file read: cross-reference tables and streams, `/Prev` updates, object streams, Flate with PNG's predictors, a damaged file's objects found by scanning; a page copied into another PDF as a form XObject | new |
| `DpdfImage` | A JPEG or PNG picture made a PDF image drawn by a form: a JPEG's DCT data whole, with its EXIF orientation and ICC profile; a PNG's Flate data whole when it can be, or decoded, its alpha a soft mask, its key a color mask | new |
| `DpdfPicture` | A picture made a form: a PDF's page through `PdfRead`, an EPS or PostScript picture made PDF by gs (through `RoffPipe`), an SVG picture made PDF by rsvg-convert, from its file or in-line, each made once (the messages from `DpostConvert`) | new, the cropping and translation from `ps_include.ps` |
| `dpdf` | The command, and the writer of PDF behind `DpostCore`: text, drawing, colors, paths, charlib's characters, pictures placed as `ps_include.ps` places them, and the PDF marks as an outline, named destinations and link annotations | `dpost.c` (options, `t_init`, `t_page`, `put1`, `oput`'s place, `charlib`, `beginpath`, `drawpath`, `parsebuf`), `draw.c`, `color.c`, devpost's `charlib` files |

## troff and nroff

| Module | What it does | From |
|---|---|---|
| `TroffChars` | `tchar`, troff's 64-bit character, and its fields | `tdef.h` |
| `TroffNames` | Names of requests, macros, strings and registers | `n3.c` |
| `TroffMsg` | Messages and warning classes | `n1.c`, `tdef.h`, `ni.c` |
| `TroffDev` | The abstract output device | new |
| `TroffRegs` | Number registers and their formats | `n4.c`, `ni.c` |
| `TroffMacros` | Macros, strings and diversions, and their requests' actions | `n3.c`, `n9.c` |
| `TroffEnv` | Environments, `.ev` and `.evc` | `tdef.h`, `ni.c`, `n1.c`, `n5.c`, `n7.c` |
| `TroffCharTab` | The tables of `.char`'s characters | `n1.c` |
| `TroffTerm` | nroff's terminal tables, `nterm/tab.*` | `nroff.d/n10.c` |
| `TroffHnj` | Hyphenation by patterns, `.hylang`'s dictionaries | `libhnj/hyphen.c` |
| `TroffInput` | The input stack, `getch`, names; `.so`, `.nx`, `.ex`; abandoning | `n1.c`, `n2.c`, `n3.c` |
| `TroffFontTab` | The font and character state both devices share | `ni.c`, `ext.h` |
| `TroffCopy` | Copy mode, and the requests that copy text | `n1.c`, `n3.c`, `n4.c`, `n5.c` |
| `TroffStreams` | `.tm` and its kin, `.ab`, streams, `.rd`, `.sy`, `.pm` | `n5.c`, `n1.c`, `n3.c` |
| `TroffNum` | Expressions, and the register requests | `n4.c`, `n9.c`, `n1.c` |
| `TroffEscapes` | `getch`'s escapes out of copy mode | `n1.c`, `n9.c`, `n4.c`, `t6.c` |
| `TroffFonts` | Font positions, mounting, `.fp` | `t10.c`, `t6.c`, `afm.c`, `n9.c` |
| `TroffStrings` | `.rn`, `.rm`, `.als`, `.watch`, `.chop`, `.substring` and their kin | `n3.c` |
| `TroffCond` | `.if`, `.ie`, `.el`, and the loops | `n5.c` |
| `TroffDraw` | `\l`, `\L`, `\o`, `\b`, `\D` | `n9.c` |
| `TroffMain` | The request table and the main loop | `ni.c`, `n3.c`, `n1.c`, `n5.c`, `n4.c` |
| `TroffWidth` | Widths, sizes and fonts set | `t6.c`, `t10.c`, `n4.c` |
| `TroffHyph` | The classic hyphenation, and `.hylang`'s | `n8.c`, `hytab.c`, `suftab.c`, `n5.c`, `n4.c` |
| `TroffLig` | Ligatures | `t6.c`, `t10.c` |
| `TroffTabs` | Tabs, leaders and fields | `n9.c`, `n5.c`, `n4.c` |
| `TroffGlyphs` | Characters by name, number and Unicode code; `.fallback` | `t6.c`, `n1.c` |
| `TroffLetter` | Letter spacing and shapes, word spaces' room | `t6.c`, `n4.c` |
| `TroffOut` | The output both devices make, `.output`, `.pi`, `.lc_ctype` | `n2.c`, `n5.c`, `n9.c`, `n4.c` |
| `TroffDitOut` | troff's ditroff output | `t10.c`, `n1.c`, `n5.c` |
| `TroffPic` | nroff's pictures' corners on lp and in UTF-8 | `nroff.d/draw.c` |
| `TroffFontReqs` | `.tr`, `.ftr`, `.bd`, `.cs`, `.fzoom` and their kin | `n5.c`, `t6.c`, `afm.c` |
| `TroffLine` | Lines, words, breaks, no-fill text, `newline` and traps | `n7.c`, `n5.c`, `n4.c`, `n2.c` |
| `TroffTypeset` | The typesetter device, writing ditroff | new |
| `TroffCharReqs` | `.char`, `.fchar`, `.rchar`, `\Z` | `n1.c` |
| `TroffDevice` | `\A`, `\T`, `\W`, `\P`, paper and media sizes | `t6.c`, `n5.c`, `n4.c` |
| `TroffFileReqs` | `.cf`, `.psbb`, `.db` | `n1.c`, `n9.c` |
| `TroffFill` | Filling and adjusting, `.ce`, `.in`, `.nm`, `.mc` | `n5.c`, `n4.c` |
| `TroffKern` | Kerning, tracking, OpenType features, hanging punctuation | `t6.c`, `n1.c` |
| `TroffPage` | The page, traps, diversions, `.tl` | `n5.c`, `n3.c`, `n4.c` |
| `TroffPara` | Paragraphs set at once (`.ad p`, `.padj`) | `n7.c`, `n2.c` |
| `TroffTerminal` | nroff's device | `nroff.d/n6.c`, `nroff.d/n10.c` |
| `TroffCmd` | The command line of troff and nroff | `n1.c` |
| `troff` | troff's command: `TroffCmd.Main` | new |
| `nroff` | nroff's command: `TroffCmd.Main` | new |

## eqn, neqn

| Module | What it does | From |
|---|---|---|
| `EqnTables` | The grammar's tables, generated by `tools/mkeqntables` | `e.y` |
| `EqnIo` | State, input, messages; eqn's units or neqn's | `glob.c`, `lex.c`, `io.c`, `size.c`, `e.h` |
| `EqnLex` | The lexer, names, `define`, `delim`, `gsize`, `gfont` | `lex.c`, `lookup.c`, `size.c`, `font.c` |
| `EqnBox` | Boxes: strings in troff's registers, with their sizes | `text.c`, `eqnbox.c`, `size.c`, `font.c`, `mark.c`, `funny.c`, `io.c` |
| `EqnLayout` | `over`, `sqrt`, `sub`, `sup`, piles, matrices and the rest | `over.c`, `sqrt.c`, `shift.c`, `integral.c`, `fromto.c`, `paren.c`, `pile.c`, `matrix.c`, `diacrit.c`, `move.c` |
| `EqnParse` | The grammar's actions | `e.y` |
| `EqnMain` | The command of eqn and neqn | `io.c` |
| `eqn` | eqn's command: `EqnMain.Main` | new |
| `neqn` | neqn's command: `EqnMain.Main` | new |

## pic

| Module | What it does | From |
|---|---|---|
| `PicTables` | The grammar's tables, generated by `tools/mkpictables` | `picy.y` |
| `PicLexTables` | The lexer's tables, generated by `tools/mkpiclex` | `picl.l` |
| `PicSym` | Values, objects and symbol tables | `pic.h`, `symtab.c` |
| `PicInput` | The input stack, `define`, `copy`, `thru`, `sh`; messages | `input.c`, `misc.c`, `symtab.c`, `pltroff.c` |
| `PicFor` | `for` and `if` | `for.c` |
| `PicMath` | The functions of expressions, with glibc's `errno` | `picy.y`, `input.c` |
| `PicObj` | Objects, attributes, places; a picture's state | `misc.c`, `main.c` |
| `PicLex` | The lexer's actions | `picl.l` |
| `PicGen` | Boxes, circles, lines, arcs, text, blocks | `boxgen.c`, `circgen.c`, `linegen.c`, `arcgen.c`, `movegen.c`, `textgen.c`, `blockgen.c` |
| `PicPrint` | A picture written as troff | `print.c`, `pltroff.c` |
| `PicMain` | Reading the input files, and each picture | `main.c` |
| `PicParse` | The grammar's actions | `picy.y` |
| `pic` | The command | `main.c` |

## grap

| Module | What it does | From |
|---|---|---|
| `GrapTables` | The grammar's tables, generated by `tools/mkgraptables` | `grap.y` |
| `GrapLexTables` | The lexer's tables, generated by `tools/mkgraplex` | `grapl.l` |
| `GrapSym` | Values, names, points and attributes | `grap.h`, `misc.c`, `main.c`, `print.c` |
| `GrapOut` | A graph's pic, kept until its `.G2` | new, for `main.c`'s temporary file |
| `GrapInput` | The input stack, `define`, `copy`, `thru`, `sh`; messages | `input.c`, `misc.c` |
| `GrapFor` | `for` and `if` | `for.c` |
| `GrapMath` | The functions of expressions, and log scales | `grap.y`, `grap.h` |
| `GrapLex` | The lexer's actions | `grapl.l` |
| `GrapAttr` | Attributes, strings and labels | `misc.c`, `label.c`, `ticks.c` |
| `GrapPlot` | Coordinate systems, and what is drawn in them | `coord.c`, `plot.c` |
| `GrapMain` | The command, and reading each graph | `main.c`, `print.c` |
| `GrapTicks` | Ticks, grids and the frame | `ticks.c`, `frame.c` |
| `GrapPrint` | A graph's end: scales, frame and ticks written | `print.c` |
| `GrapParse` | The grammar's actions | `grap.y` |
| `grap` | The command | `main.c` |

## refer and its companions

| Module | What it does | From |
|---|---|---|
| `RefText` | Growing text buffers, and the C locale's classes | new, for refer's fixed arrays |
| `RefFold` | Case folded as GNU `sort -f` folds it | new |
| `RefFgrep` | refer's own fgrep | `glue5.c` |
| `RefKeys` | mkey's keys, the common words, the hash | `mkey2.c`, `mkey3.c`, `deliv2.c` |
| `RefInv` | Inverted indexes, `.ia` to `.id` | `inv2.c`, `inv3.c`, `inv5.c`, `inv6.c`, `inv1.c` |
| `RefHunt` | Searching a database | `glue1.c`, `glue4.c`, `hunt1.c` to `hunt8.c`, `refer3.c`, `shell.c` |
| `refer` | The command | `refer0.c` to `refer8.c`, `glue3.c` |
| `mkey` | mkey's command | `mkey1.c`, `glue5.c` |
| `inv` | inv's command | `inv1.c`, `glue5.c` |
| `hunt` | hunt's command | `hunt1.c`, `hunt3.c`, `tick.c` |
| `indxbib` | An index of bibliographies, mkey and inv in one | `indxbib.sh` |
| `lookbib` | Finding records interactively, through hunt | `lookbib.c` |
| `sortbib` | Sorting records | `sortbib.c` |
| `addbib` | Adding records at prompts | `addbib.c` |
| `roffbib` | A database set as a bibliography | `roffbib.sh` |

## ptx, vgrind, picpack, pm, dhtml, otf_info, ta

| Module | What it does | From |
|---|---|---|
| `ptx` | A permuted index of the lines of a file | `ptx/ptx.c` |
| `vfontedpr` | vgrind's filter: a program's text as troff input, its keywords, comments and strings marked | `vgrind/vfontedpr.c` |
| `VgrindDefs` | A language's entry in vgrindefs, its flags and strings | `vgrind/vgrindefs.c` |
| `VgrindRegexp` | vgrindefs' regular expressions, converted and matched | `vgrind/regexp.c` |
| `vgrind` | vgrind's command: vfontedpr, troff with the vgrind macros, dpost and the printer in a pipeline, with the index | `vgrind/vgrind.sh` |
| `picpack` | PostScript pictures put into troff's input, for dpost to unpack | `picpack/picpack.c` |
| `PmSlug` | pm's input, troff's ditroff cut into slugs (a line, a space, a mark of `-mpm`'s), and its messages | `mpm/slug.cc`, `slug.h`, `misc.cc` |
| `PmRange` | pm's ranges (floats, footnotes, two-column parts, keeps), the streams and queues that hold them, and the passes that make them | `mpm/range.cc`, `range.h`, `queue.cc` |
| `PmPage` | pm's pages, filled from the queues and adjusted to their goal | `mpm/page.cc`, `page.h`, `queue.cc` |
| `pm` | pm's command, `-mpm`'s page maker, run by its `.pi` | `mpm/page.cc` (`main`) |
| `dhtml` | `troff -Thtml`'s ditroff as HTML5: characters through devhtml's `CHAR`, fonts and sizes as spans, motions, gaps and links | `troff/troff.d/dhtml/main.c`, `dhtml.l`, `tr_out.c`, `char.c`, `lib.c` |
| `otf_info` | What troff reads of OpenType and TrueType fonts (names, widths, kerning pairs, substitutions), through RoffOtf's `dumper` | `troff/troff.d/otfdump.c` |
| `ta` | troff's ditroff as plain text on a terminal, pictures drawn in dots, with commands between pages | `troff/troff.d/ta.c`, `draw.c` |
