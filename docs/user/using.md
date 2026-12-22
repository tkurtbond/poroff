# Using poroff

poroff's commands do what heirloom-doctools' do, and take the same
options, so heirloom's man pages and manuals describe them. This is an
overview, with a few examples. Building and installing are in
[building.md](building.md) and [installing.md](installing.md); where
poroff differs from heirloom-doctools is in
[differences.md](differences.md).

The commands are installed with `po` before their names, `potroff`,
`potbl`, `podpost`, so that they don't get in the way of groff's or
heirloom's ([installing.md](installing.md), "The commands' names").
This guide, like the man pages, calls them by their plain names, troff,
tbl, dpost, but its examples give what to type, with poroff's `bin` on
`PATH`.

## The tools

The tools are filters, joined by pipes. The preprocessors read a
document, turn the parts they know into troff, and pass everything
else through; troff or nroff sets the result; dpost, dpdf or col
finishes it:

    soelim | refer | grap | pic | tbl | eqn | troff | dpost > out.ps
                                                      dpdf  > out.pdf
                                       neqn | nroff | col   > out.txt

A document needs only the stages it uses, in this order.

| Command | What it does |
|---|---|
| soelim | reads the files `.so` names into the document, so the preprocessors see them |
| refer | finds citations (`.[` ... `.]`) in a bibliography and sets them as references |
| grap | turns graphs (`.G1` ... `.G2`) into pic |
| pic | turns pictures (`.PS` ... `.PE`) into troff |
| tbl | turns tables (`.TS` ... `.TE`) into troff |
| eqn, neqn | turn equations (`.EQ` ... `.EN`, and in-line ones between `delim` characters) into troff, for troff or for nroff |
| checkeq | checks that a document's `.EQ`s and `.EN`s, and its in-line equations' delimiters, pair up |
| troff | sets the document for a typesetter, writing device-independent troff ("ditroff") |
| nroff | sets it for a terminal or line printer, writing text |
| dpost | turns troff's ditroff into PostScript |
| dpdf | turns troff's ditroff into PDF, with dpost's options, the fonts embedded (poroff's own: heirloom-doctools has none) |
| col | turns nroff's reverse and half-line motions into text a terminal or pager can show |
| checknr | checks a document's requests and font and size changes for mistakes |

refer has companions for bibliographies:

| Command | What it does |
|---|---|
| indxbib | makes an inverted index of a bibliography, which refer and lookbib search fast |
| lookbib | finds the references in a bibliography that hold the words asked for |
| sortbib | sorts a bibliography by its fields |
| addbib | adds references to a bibliography, asking for each field |
| roffbib | sets a bibliography by itself, through refer and nroff or troff |

And there are tools for other jobs:

| Command | What it does |
|---|---|
| ptx | makes a permuted index of its input's lines, set with `-mptx` |
| vgrind | sets program listings, keywords in bold and comments in italic, through troff (its filter, vfontedpr, alone with `-f`) |
| picpack | copies the PostScript pictures `.BP` and `.PI` name into the document, in-line, so troff carries them to dpost |
| dhtml | turns troff's ditroff into HTML |
| ta | shows troff's ditroff on a terminal, roughly, with pictures drawn in dots |
| otf_info | prints what troff reads in an OpenType or TrueType font |

`-mpm`, mpm's page maker, sends troff's output through pm, run by
troff, never by hand.

Each has a man page (`man porefer`; [installing.md](installing.md), "The
man pages"). heirloom-doctools' manuals, which poroff follows,
describe troff and nroff in full, and their extensions: Gunnar
Ritter's *Heirloom Documentation Tools Nroff/Troff User's Manual* and
*Font Handling in Troff With PostScript Devices*. They are installed as
`troff.pdf` and `fonts.pdf` in `share/doc/poroff`, with `just.pdf`, on
justification, and `quickstart.pdf`; they are in poroff's source too,
in [docs/manuals](../manuals/README), and come from the
[heirloom-doctools home page](https://n-t-roff.github.io/heirloom/doctools.html).

## Macro packages

`-m` names a macro package, as in `troff -ms`. Those installed are
heirloom-doctools':

| Option | Package |
|---|---|
| `-ms` | papers and reports |
| `-mm` | memorandum macros |
| `-me` | Berkeley's me |
| `-man` | man pages |
| `-mdoc` | BSD's mdoc man pages |
| `-mandoc` | man pages in either man or mdoc |
| `-mg` | groff's extensions, for documents written for groff |
| `-mpadj` | paragraph-at-once adjustment |
| `-mpictures` | pictures in documents, with dpost or dpdf |
| `-mpdf` | groff's macros for PDF bookmarks, links and moving pages, with dpdf (poroff's own; below, "PDF") |
| `-mcolor` | colour, with dpost or dpdf |
| `-mv` | view graphs |
| `-mvgrind` | program listings |
| `-msafe` | removes the requests that run programs or write files |
| `-mbib` | refer's `-B` output, for roffbib |
| `-mnaa`, `-mtaa` | Sixth Edition Unix's man pages, for nroff and troff |
| `-mptx`, `-msrefs` | Plan 9's permuted indexes and references |

`TROFFMACS` replaces the directory the packages are looked for in
(see "The environment").

## Devices

troff sets for `-Tps` by default: PostScript, with Adobe's Core 14
fonts described by their AFM files. `-Tpslow` and `-Tpsmed` are the
same at lower resolutions, and `-Tpost` the same fonts described by
the older font tables of the Documenter's Workbench. dpost writes the
PostScript for any of them, and dpdf the PDF.

troff also sets in any OpenType font, CFF or TrueType, mounted by its
file's name. It looks for the file in the directories
of `TROFFONTS`, then in the device's; dpost embeds the font in the
PostScript, and dpdf the glyphs the document uses in the PDF:

    .fp 5 TG texgyrepagella-regular.otf
    .ft TG

Name each directory that holds fonts in `TROFFONTS`, separated by `:`,
since their subdirectories are not searched:

    export TROFFONTS=/usr/share/fonts/tex-gyre:/usr/share/fonts/lm

`.fp` looks for the name it is given under each of those directories, so
with `TROFFONTS=/usr/share/fonts` a file in a subdirectory can be named
as `tex-gyre/texgyrepagella-regular.otf`. A full path does not work:
troff says `Can't load font`.

To set a whole document in other fonts, mount them in place of the
usual roman, italic and bold, at its top, the file's type given apart:

    .fp 1 R texgyrepagella-regular otf
    .fp 2 I texgyrepagella-italic otf
    .fp 3 B texgyrepagella-bold otf

The standard fonts' own files, which dpdf embeds, are found through
`URWFONTDIRS` instead ([installing.md](installing.md)).

nroff sets for `-T37` by default (a Teletype Model 37). `-Tlp` is a
line printer or terminal with no half-line motions, and `-Tutf8` the
same writing UTF-8. `-Tansi` (poroff's own) is `-Tutf8` with a
terminal's own bold, italic and colour, as ANSI escape codes, in
place of overstriking. The tables are in the data directory's
`nterm`, as `tab.<name>`.

## The environment

| Variable | What it does |
|---|---|
| `TYPESETTER` | troff's or nroff's device, when no `-T` is given |
| `TROFFONTS` | directories, separated by `:`, where troff looks for fonts before the device's |
| `TROFFMACS` | where `-m` looks for a package: `-mname` reads `$TROFFMACS` followed by `name` |
| `REFER` | refer's default bibliography, in place of its own (`papers/Ind` in the data directory) |
| `SOURCE_DATE_EPOCH` | the time, in seconds since 1970, dpost writes as the PostScript's date, in UTC, and dpdf as the PDF's, for reproducible output |
| `URWFONTDIRS` | directories, separated by `:`, where dpdf looks for the URW fonts, in place of those it was built with ([installing.md](installing.md)) |
| `RSVG_CONVERT` | the program dpost and dpdf make SVG pictures PDF with, in place of `rsvg-convert` |
| `PDFTOPS` | the program dpost makes PDF pictures EPS with, in place of poppler's `pdftops` |

poroff reads its input and writes its output as UTF-8 whatever the
locale.

## PDF

dpdf writes PDF straight from troff's ditroff, where dpost's
PostScript would go through ghostscript's `ps2pdf`. A dpost command
line works with dpost's name changed to dpdf, and the pages come out
as ps2pdf makes dpost's:

- the 35 standard PostScript fonts are embedded as the URW base 35
  fonts, looked for in `URWFONTDIRS` ([installing.md](installing.md));
  a font troff mounts by its path, or `x X SupplyFont` supplies, from
  its own file; each as the subset of its glyphs the document uses;
- every font maps back to Unicode, so a PDF reader copies and finds
  the text set, ligatures and special characters included;
- `-mpictures`' pictures are placed: PDF, JPEG and PNG by dpdf
  itself, EPS and PostScript made PDF by ghostscript's `gs`, SVG by
  `rsvg-convert` (2.50 or later), each found on `PATH`;
- troff's marks for PDF (`\X'PDFMark ...'`, `Anchor`, `Link`,
  `ULink`; `-man`'s and `-mdoc`'s headings make bookmarks) are the
  document's information, an outline, destinations and links.

`-mpdf` gives ms and other documents groff's names for these. Give it
after `-mg`, in whose mode it is read:

    potroff -mg -mpdf -ms doc.ms | podpdf > doc.pdf

| Macro | What it does |
|---|---|
| `.pdfinfo /Title text` | sets the document's title; `/Author`, `/Subject` and `/Keywords` too |
| `.pdfhref O level text` | adds a bookmark, level 1 the outermost; after a heading, put `.br` before it |
| `.pdfhref M name` | names this place |
| `.pdfhref L -D name text` | sets text as a link to it |
| `.pdfhref W -D url text` | sets text as a link to a URL |
| `.pdfpagename name` | names the current page |
| `.pdfswitchtopage after name` | puts the pages that follow after it (or `before` it; `top` and `bottom` are always there) |

So a table of contents, which ms sets last, can come after the title
page: `.pdfpagename title` on that page, and `.pdfswitchtopage after
title` just before `.TC`. The string `PDFHREF.COLOUR` is the links'
colour, `0.35 0.00 0.60` unless set. Through dpost the bookmarks and
links are made, but the pages stay in the order they are set in.

PDF can't run PostScript, so what dpost copies into its output as
PostScript dpdf reads for what PDF can say, warning once of the rest:
`x X PS` and `PSSetup`, and a raw colour's or a path's PostScript
beyond the usual operators. dpost's printer's marks (`-M`, about the
TrimBox `.trimat` sets) are drawn as dpost draws them. Its man page (`man podpdf`) has the details, and
[differences.md](differences.md) where it and dpost differ.

## Examples

A paper with references, a table and an equation, to PDF:

    poindxbib refs
    porefer -p refs paper.ms | potbl | poeqn | potroff -ms | podpdf > paper.pdf

`poindxbib refs` makes an index of the bibliography `refs`, which refer
then searches. refer also searches a bibliography with no index, more
slowly.

The same paper as PostScript, and from it PDF by ghostscript:

    porefer -p refs paper.ms | potbl | poeqn | potroff -ms | podpost > paper.ps
    ps2pdf paper.ps

The same paper as text:

    porefer -p refs paper.ms | potbl | poneqn | ponroff -ms -Tlp | pocol -b

A man page, on a UTF-8 terminal:

    ponroff -mandoc -Tutf8 page.1 | pocol -bx | less

A document set in an OpenType font (above, "Devices") from the
system's fonts:

    TROFFONTS=/usr/share/fonts/tex-gyre potroff -ms doc.ms | podpdf > doc.pdf

## When something goes wrong

The commands write their messages on standard error, as
heirloom-doctools' do, and exit with heirloom's statuses, except where
[differences.md](differences.md) says otherwise.

poroff is written in Oberon-2, whose runtime checks every array index
and pointer. A command that stops with one of poc's messages, such as
"index out of range" (status 2) or "NIL pointer dereference" (status
4), or silently with a status of 100 or more (a HALT: poroff's own
checks), has met a bug in poroff, whatever its input: please report
it, with the input. Output that differs from heirloom-doctools' in a
way differences.md doesn't list is a bug too. "heap exhausted"
(status 11) means the machine's memory ran out.
