# Differences from heirloom-doctools

poroff's tools write what heirloom-doctools' do, byte for byte, as
built at 2e9b0c6 and run on Fedora 44 (glibc 2.43, x86-64) under
`LC_ALL=C.UTF-8`, except where listed here. Each difference was agreed
by the user first (PLAN.md, "Decisions") and has a case test that
shows it: `test/cases/<tool>/<name>`, marked by an empty
`<name>.differs`, whose expected output is poroff's, checked by hand.

Most entries concern input heirloom's tools mishandle: malformed
requests, overlong lines, files that can't be opened, and the C's
memory errors, which poroff fixes (decision 11). The first section
lists the differences an ordinary document is likely to show.

## Contents

- [The differences you are likely to notice](#the-differences-you-are-likely-to-notice)
- [All tools](#all-tools)
- [col](#col)
- [checknr](#checknr)
- [tbl](#tbl)
- [Device descriptions and font files (troff, dpost)](#device-descriptions-and-font-files-troff-dpost)
- [AFM files (troff, dpost)](#afm-files-troff-dpost)
- [OpenType and TrueType fonts (troff, dpost)](#opentype-and-truetype-fonts-troff-dpost)
- [Font maps (troff, dpost)](#font-maps-troff-dpost)
- [Reading ditroff (dpost)](#reading-ditroff-dpost)
- [dpost](#dpost)
- [troff](#troff)
- [nroff](#nroff)
- [eqn](#eqn)
- [checkeq](#checkeq)
- [neqn](#neqn)
- [eqnchar's tables](#eqnchars-tables)
- [pic](#pic)
- [grap](#grap)
- [refer](#refer)
- [refer's companions: mkey, inv, hunt, indxbib](#refers-companions-mkey-inv-hunt-indxbib)
- [lookbib and sortbib](#lookbib-and-sortbib)
- [addbib and roffbib](#addbib-and-roffbib)
- [ptx](#ptx)
- [vfontedpr](#vfontedpr)
- [vgrind](#vgrind)
- [picpack](#picpack)
- [pm](#pm)
- [dhtml](#dhtml)
- [otf_info](#otf_info)
- [ta](#ta)

## The differences you are likely to notice

Each is described in full in its tool's section.

- **UTF-8 always.** poroff reads and writes UTF-8 whatever the
  locale, and takes which characters are printable, and their
  widths, from Unicode 18.0
  ([Unicode version](#unicode-version-decision-8),
  [`x X LC_CTYPE`](#x-x-lc_ctype-decision-3)).
- **The last line.** troff, nroff and eqn read a last line with no
  newline as if it had one, as groff does; heirloom's lose it
  ([troff](#a-last-input-line-with-no-newline-planmd-phase-76-chunk-4-1b),
  [eqn](#a-last-line-with-no-newline-the-users-1b-2a-3b-and-4b-2026-12-13)).
- **`\[uXXXX]` and `\[charNNN]`** are read always, as groff reads
  them, not only under groff's emulation
  ([details](#uxxxx-and-charnnn-planmd-phase-91-chunk-5-2b)).
- **Glyph names**: troff finds a character's glyph by the Adobe
  Glyph List's names and `uniXXXX` too, after heirloom's own table
  ([details](#glyph-names-from-the-adobe-glyph-list-planmd-phase-171-1a-2a-3a)),
  and troff and nroff warn once of each character no font has
  ([details](#a-character-no-font-has-planmd-phase-1712-the-users-4a)).
- **nroff's italic** underlines characters outside ASCII as it does
  letters, as groff does
  ([details](#underlining-characters-outside-ascii-planmd-phase-92-1c)).
- **`nroff -Tansi`** shows bold, italic, `.cu` and the color macros'
  colors on a terminal by ANSI codes, as groff does, and **col** reads those codes whole
  ([nroff](#-tansi-planmd-phase-174),
  [col](#control-sequences-planmd-phase-174)).
- **`.lg 2` and `.bd S`** do what heirloom's manual says, as groff
  does ([`.lg 2`](#lg-2-planmd-phase-77-chunk-3-1b),
  [`.bd S F N`](#bd-s-f-n-under-the-default--x-planmd-phase-77-chunk-2-1b)).
- **dpost** names itself poroff's in `%%Creator`, writes the time
  zone's offset correctly, and takes the date from
  `SOURCE_DATE_EPOCH` if it is set
  ([`%%Creator`](#creator-planmd-phase-62-2b),
  [the date](#the-date-planmd-phase-62-3c)); it places PDF and SVG
  pictures, made EPS by `pdftops` and `rsvg-convert`, and passes over
  JPEG and PNG ones with a warning
  ([details](#pdf-svg-jpeg-and-png-pictures-planmd-phase-164-chunk-6-part-4-1a-2a-5b)),
  and warns of a character in no font, which heirloom's leaves out
  silently ([details](#a-character-in-no-font-planmd-phase-164-chunk-7-1b));
  its PDF destinations stay right under `-m`, `-x`, `-y` and `-p
  landscape`
  ([details](#destinations-under--m--a--x--y-and--p-landscape-planmd-phase-1710-3a)),
  and `-M`'s mark names can be shortened, as its manual says
  ([details](#-ms-mark-names-planmd-phase-1711-2a)).
- **pic and grap** give a picture or graph with an error up as gpic
  does, and exit with status 1 after one
  ([pic](#a-picture-given-up-after-an-error-the-users-1b-2026-12-13),
  [pic's status](#the-exit-status-the-users-8b-2026-12-13),
  [grap's status](#the-exit-status-the-users-3b-2026-12-14)).
- **refer** looks every citation up in an index, where heirloom's
  stops after the first, and has no limits on lengths or counts
  ([index](#every-citation-looked-up-in-an-index-the-surveys-1b-2026-12-14),
  [lengths](#no-fixed-lengths-the-surveys-4b-and-chunk-2s-1a-2026-12-14)).
- **sortbib and refer's `-s`** sort in-process, folding every
  letter's case as GNU sort `-f` does in UTF-8; `-A` folds ASCII's
  alone ([details](#sortbibs-sorting-2b-3b-2026-12-14)).
- **indxbib and roffbib** are programs, not shell scripts, and run
  nothing through a shell
  ([indxbib](#indxbib-is-one-program-2a-3b-2026-12-14),
  [roffbib](#roffbib-runs-its-commands-with-no-shell-2a-6b-2026-12-14)).
- **ptx** takes a tab as a space, keeps a last line with no newline,
  and sorts in its own process, the same in every locale
  ([tab](#a-tab-is-a-space-1b-2026-12-16),
  [last line](#a-last-line-with-no-newline-2b-2026-12-16),
  [sort](#the-sort-3b-2026-12-16)).
- **vfontedpr**, vgrind's filter, passes UTF-8 text through
  ([details](#a-byte-above-127-1b-2026-12-16)).
- **vgrind** runs its pipeline with no shell, asks `lpstat` for the
  default printer only on a terminal, gives the first failure's status,
  and drops a file's old entries from `index`
  ([pipeline](#vgrind-runs-its-programs-with-no-shell-1a-3c-2026-12-16),
  [printer](#the-default-printer-2b-2026-12-16),
  [index](#the-index-5a-2026-12-16)).
- **`-mg`**: a line that begins with an escape, such as
  `\f[CR].SH`, is text, as groff reads it
  ([details](#a-line-that-begins-with-an-escape-under--mg-planmd-phase-153-3b)).
- **`-mpm`**: `nroff -mpm` gives nroff's output unpaged, where
  heirloom's gives nothing; troff's says nothing of `IZ`'s font
  line; and `pm` doesn't tell of its buffers growing, and takes an
  unknown option as an error ([details](#pm)).
- **dhtml** makes `\X'ULink'`'s links, sets gaps between lines at
  their height in px, escapes the title and links' targets, keeps the
  size after a change back to the roman font, and closes its spans
  before `</body>` ([details](#dhtml)).
- **otf_info** gives the system's reason when a font can't be opened
  or read, and shows RoffOtf's differences from heirloom's font
  reading ([details](#otf_info)).
- **ta** waits between pages only when its output is a terminal,
  reading the terminal, not standard error; `-o` shows only the pages
  listed, with no blank lines for the others; and a bad option, an
  unknown input character or drawing function exits with an error
  ([details](#ta)).
- **Not yet:** troff catches no signals
  ([details](#signals-planmd-phase-77-chunk-5-4a)).

## All tools

### Unicode version (decision 8)

Which characters are printable, and how wide they are, comes from
Unicode 18.0 (pounicode). heirloom-doctools asks the C library, and
glibc 2.43's tables are older: 13,007 code points assigned since are
printable for poroff and not for heirloom-doctools. For example, col
keeps U+0558, which heirloom's col drops.

Test: `col/unicode18`.

## col

### A line that overflows col's buffer (decision 9)

Many characters stacked in one column, by backspaces or reverse line
feeds, make heirloom's col write past the end of its line buffer.
What happens then is undefined: on Fedora it aborts ("free(): invalid
pointer", status 134), stops with "col: Line too long.", or writes
wrong output. poroff's col always stops with "col: Line too long."
and status 1, the message and status col gives when it catches the
overflow itself.

Test: `col/overflow`.

### Control sequences (PLAN.md, Phase 17.4)

heirloom's col reads an escape sequence as ESC and one character, so
a control sequence such as `\033[1m`, which `nroff -Tansi` writes for
bold, comes out without `-p` as `1m`, and with `-p` passes through
with its `1m` counted as two columns, so a tab after it lands in the
wrong place. poroff's col reads a control sequence, ESC `[`, its
parameter and intermediate bytes (`0x20`..`0x3F`) and its final byte
(`0x40`..`0x7E`), as one: without `-p` it drops it, and with `-p` it
passes it on taking no columns. It is put in before what is at its
column, so text written there later, after a reverse line feed,
leaves it whole (heirloom's `-p` loses an ESC written over text, and
cuts the line off after it). One broken off by any other byte is
dropped, and that byte read as usual.

Tests: `col/csi`, `col/csi-b`, `col/csi-p`, `col/csi-x`.

## checknr

### `-a` or `-c` as the last argument (decision 9)

`-a` and `-c` with nothing after them in the same argument take their
list from the next argument (`checknr -c file` adds the command "ile",
and still reads `file`), as heirloom's checknr does. As the last
argument, heirloom's reads on into the first environment variable,
which is undefined; poroff's takes an empty list.

Test: `checknr/opt-c-last`.

### Known commands reported as unknown (decision 10)

heirloom's checknr searches its table of known commands by halving,
but the table is not in order, so some commands in it (`.lc_ctype`,
for one) are reported as unknown. poroff's sorts the table first, so
every known command is found.

Test: `checknr/unknown`.

### Earlier lines in messages (decision 10)

Where a line ends just after a backslash, `\s` or `\f` (the last line,
with no newline), heirloom's checknr reads past its end into what
earlier, longer lines left in its buffer; before a NUL byte it reads
on into the rest of the line. So it reported sizes and fonts from
earlier lines, on the wrong line, and `.de` with no name at the end of
the input defined a name taken from an earlier line. poroff's stops at
the end of the line or the NUL, and reports such a `.de` as an illegal
define.

Tests: `checknr/stale`, `checknr/stale-f`, `checknr/define-eof`.

### Unmatched `\s0` and `\fP` (decision 10)

heirloom's checknr checks `\s0` and `\fP` against the entry below an
empty stack. The first unmatched `\s0` was taken silently, and what
was opened after it was not reported; a second unmatched `\s0` or
`\fP` reads memory below the heap, and on Fedora checknr dies of a
segmentation fault. poroff's reports every unmatched `\s0` and `\fP`
("unmatched \s0"), and goes on.

Tests: `checknr/underflow`, `checknr/underflow2`.

## tbl

### A file that can't be opened (decision 11)

After "Can't open file", heirloom's tbl reads from the file it failed
to open, a null stream, and on Fedora dies of a segmentation fault
(status 139), losing what it had written. poroff's exits with status 1
after the message.

Test: `tbl/missing`.

### The line and column in "Data ignored"

An entry in a column whose format is `_` or `=` is ignored, and the
rule drawn. heirloom's tbl says so with "line <m>: Data ignored on
table line <n>", where m is the line of the table's `.TE`, and n the
row's place among all the table's lines, its rules and requests
counted too, so neither leads to the entry. poroff's names the line
the entry is on, as GNU tbl does, and the column, counted from 1, as
in "line 9: Data ignored in column 2", so the cell can be found in a
long or wide table.

Tests: `tbl/data-in-rule`, `tbl/text-in-rule`, `tbl/data-ignored-lines`.

### A text block in a column of rules (decision 11)

An entry in a column whose format is `_` or `=` is ignored, with "Data
ignored", and the rule drawn. When the entry is a text
block, heirloom's tbl takes the block's number as the address of a
string, and on Fedora dies of a segmentation fault. Where it doesn't,
the C goes on to write the block after the message anyway, with an
unfinished `.nr 37 ` line, the next request run onto it, and the block
printed over the next column. poroff's gives the message, draws the
rule, and drops the block, as it drops any other entry there, and as
GNU tbl does ("ignoring non-empty data entry"). The block's diversion
is still made, but not used; as in the C, a column of rules isn't
measured, so the block doesn't widen it.

Test: `tbl/text-in-rule`.

### A font whose name begins with a byte from 128 up (decision 11)

heirloom's tbl asks whether a column has a font by testing the first
byte of its name, a signed char, for > 0, so a name beginning with a
byte from 128 up (`fÉ`) counts as no font in some places and as a font
in others: the entry is set in the font, but its width is measured in
the font before it, and the font isn't changed back after it. poroff's
counts any name as a font.

Test: `tbl/font-high-byte`.

### An escaped newline at the end of an unended table (decision 11)

Inside a table a line ending in an odd number of backslashes is joined
to the next. When the input ends before there is a next line, heirloom's
tbl has already dropped the backslash but leaves the line without its
end, so the backslash is read back from its buffer. poroff's drops it.

Test: `tbl/fold-at-eof`.

### An x column in a table of ten columns or more

The format key `x` makes a column take a share of the line's spare
width. heirloom's tbl counts the x columns as it reads the format, but
when it reaches the tenth column it makes its arrays larger, and that
sets the count back to 0. An x before the tenth column is then
forgotten: with no later x, nothing is expanded; with one, the spare
width is divided by one and given whole to every x column, so the table
is wider than the line. poroff's counts every x column (asked of the
user on 2026-11-23).

Test: `tbl/x-past-ten`.

### A vertically spanned number under `t`

A number in an `n` or `a` column that spans rows (`\^` below it) is
placed by moving up to the top or middle of its span, and back down
after it. heirloom's tbl moves up as the column before says (`t`, top,
or not, middle) and back down as the number's own column says. When the
two differ, the number is put in the wrong place, and the rest of its
row is set too high or too low: in a boxed `l nt l` table, the number is
centred and the last column's entry falls below the box. poroff's uses
the number's own column both ways (asked of the user on 2026-11-23).

Test: `tbl/vspan-number-top`.

### The font saved before each row

Before each row, heirloom's tbl writes `.nr 31 \n(.f`, saving the font
so that an entry in a font of its own can set it back. It means to do
this only for a row that needs it, but its test is always true, so it
does it for every row with an entry. poroff's writes it only before a
row with an entry that sets the font back (asked of the user on
2026-11-23). The typeset output is the same.

Since this shows in nearly every table, the tests drop the same lines
from the reference's output (`tools/reffix`) rather than mark cases.
Test: every tbl case made with the reference; `tbl/font-rows` keeps
some.

### `GRAPHICS` and `GRAPICS`

Each of tbl's global options may be written in lower or upper case,
but heirloom's spells the upper case of `graphics` `GRAPICS`, so
`GRAPHICS;` is an "Illegal option", and the table is left as text.
poroff's takes `GRAPHICS` as `graphics`, and still takes `GRAPICS`, so
that a table written for heirloom's works, with a warning: "Misspelled
global option GRAPICS taken as GRAPHICS". (The line number in it is
one too many, as in tbl's other messages.)

Tests: `tbl/graphics-upper`, `tbl/grapics`.

### `left` and `LEFT`

heirloom's tbl takes the global option `left` and does nothing with
it: a table is at the left margin unless centred, and `left` doesn't
undo `center`, before or after it. It has no upper case, so `LEFT;` is
an "Illegal option", and the table is left as text. poroff's takes
both, still doing nothing, and warns: "Global option left does
nothing" (or `LEFT`, as written).

Tests: `tbl/left`, `tbl/left-upper`.

### `tab` and `decimalpoint` with no character

heirloom's tbl takes `tab()`, or `tab` alone, as the tab character
byte 1, with no message, so that a table's tabs separate nothing and
each line is all in its first column; `decimalpoint()` or
`decimalpoint` makes byte 1 the decimal point, so that numbers are
aligned by their last digit. poroff's makes it an error, "Global
option tab takes one character" (with the option as written), and the
table is given up, as for one of more than one character (below). GNU
tbl keeps the tab and `.`, with an error, and sets the table.
`delim()` or `delim`, no delimiters, is taken as before.

Test: `tbl/tab-empty`.

### `delim` with one character, or more than two

heirloom's tbl takes `delim(x)`, with one character, as an equation
that opens at `x` and never closes, so a number after it in an entry
isn't aligned by its point; with more than two characters it uses the
first two. Both are silent. poroff's makes both an error, "Global
option delim takes two characters" (the option as written), and the
table is given up, as for the other bad arguments (below). GNU tbl
reports both as errors, and sets the table.

Test: `tbl/delim-chars`.

### Font names longer than two characters, and point sizes

heirloom's tbl writes a font as `\f(xx`, troff's form for a two-byte
name, so `f(CWI)` silently gives font `CW`. troff, in its default
mode, doesn't read `\f[CWI]`, so poroff's writes the same, but warns
"font name CWI longer than two characters; only CW used".

heirloom's tbl calls a point size over 36 "unreasonable" and gives up the table,
but writes other sizes troff can't read: troff's `\sN` takes two
digits only when the first is 1, 2 or 3, and only one after a sign, so
`p-40` gives size 4 and a stray `0` in the entry, and `p+12` gives +1
and a stray `2`. poroff's takes any size, warning "point size 40
unreasonable; used" over 36 as before, and writes a size the short
form can't carry as `\s[N]` (`\s[40]`, `\s[+12]`), which troff
reads whole. GNU tbl takes sizes up to 99, writing `\s[N]` for all.

Test: `tbl/font-size-long`.

### An error in a table

heirloom's tbl, on an error in a table, prints the message and "tbl
quits", but goes on: the rest of the table's lines are copied as text,
so its entries print, and the no-fill mode it set for the table is
never undone, so the rest of the document is set one input line to an
output line. Its exit status is 0. poroff's prints the message and
"error in table, skipped.", drops the table's lines up to `.TE`,
restores fill mode and the line number, writes the `.TE`, and goes on;
its exit status is 1 if a table was skipped. Messages that skip
nothing ("unexpected EOF", "too much backup", a read error) no longer
say "tbl quits". GNU tbl skips the table the same way, saying "giving
up on this table region", but exits 0.

Tests: `tbl/empty`, `tbl/errors`, `tbl/unended`.

### Vertical lines in a table that runs over pages

In a table with a header (`.TS H`) that runs over pages, heirloom's
tbl draws a vertical line that begins below the table's first row of
text from the table's top on the first page, and one that begins at
about the tenth row or later, on the pages after the first, from where
it began on the first, so part of it is missing. poroff's draws each
line from where it begins, and on later pages from the table's top, as
GNU tbl does. Its output keeps a second register for each such line
(`&` and the line's letter), so it differs in text from heirloom's for
any table with a vertical line below a row of text, but a table that
fits on one page is set the same.

Tests: `tbl/vline-late`, `tbl/vline-past-maxhead`, `tbl/dbox-expand`
(and its `-g`, `-Tlocale` and `-Tlp` variants).

### The line named in messages about a table's options

heirloom's tbl names the line after a table's options line (the one
ending in `;`) in the messages about it, "Illegal option" and
"Misspelled global option", as it has read the line whole before it
checks it. (It did the same in "Too many text block diversions",
which poroff's no longer gives: see below.) poroff's names the line itself, in these
and in its own warnings about options (above), as GNU tbl does. The
other messages, and the `.lf` lines in tbl's output, were right and
are unchanged.

Tests: `tbl/option-misspelled`, `tbl/errors`, `tbl/grapics`,
`tbl/left`, `tbl/left-upper`, `tbl/tab-empty`, `tbl/delim-chars`.

### Tables after one with `e`

Once a table has used the `e` key letter (equal-width columns),
heirloom's tbl runs its evening step in every later table of the
document too, which writes a stray `.nr 38 0` there; register 38 is
set again before it is read, so nothing changes on the page. poroff's
forgets `e` at each table's start (not at `.T&`, where the columns
keep it), so a later table without `e` has no such line: its text
differs, and it sets the same.

Test: `tbl/even-reset`.

### A table line of backslashes alone

Inside a table, a line ending in an odd number of backslashes is joined
to the next. heirloom's tbl doesn't count a line's first byte, so a
line of backslashes alone is counted one short: `\\` (a backslash) is
joined to the next line, which troff then reads as an escape, and `\`
and `\\\`, which continue, are not. poroff's counts them all, so each
is read as troff would. GNU tbl joins any line ending in a backslash,
odd or even, except `\` alone.

Test: `tbl/backslash-lines`.

### A file whose last line has no newline

heirloom's tbl reads its files as one stream, so a last line with no
newline after it goes on into the next file's first line: a row's last
entry takes the next file's first line into it (`a<tab>b`, then
`c<tab>d`, is the row `a` and `bc`), and a line of text before a next
file beginning with `.TS` becomes `tail.TS`, which troff prints, the
whole table with it, as text. At the end of the last file the line is
dropped. poroff's ends the line where its file ends, as if the newline
were there, as GNU tbl does: the rows are `a b` and `c d`, the next
file's table is set, and the last line is kept. A table may still go
on from one file into the next.

Tests: `tbl/eof-row`, `tbl/eof-table`, `tbl/eof-last`.

### A format whose last line has no entries

The last line of a table's format is used for all the data lines after
it. When that line has no entries, every column being a rule (`_`, `-`
or `=`) or a vertical span (`^`), not counting the column a closing `|`
adds, heirloom's tbl gives every data line after the first a row of
its own before it (a rule, or for `^` an empty row) and sets those
lines by the format line after the last, which no one wrote: plain `l`
in roman, so `rI rI` then `_ _` sets every row but the first
left-aligned in roman. With a closing `|` it drops those lines
instead, with "Data ignored", and with `_ ^` it crashes. poroff's
refuses the format: "line <n>: last line of format has no entries",
naming the format's last line, and the table is given up, as for any
other error in the format. GNU tbl refuses one of rules alike ("last
row of format is all lines"); one with `^` it sets, losing the data
lines. A short last line (`_` or `^` in a table of two columns) has
entries, as its missing columns are `l`, in poroff's, heirloom's and
GNU tbl.

Test: `tbl/format-no-entries`.

### An unknown `-T` name

heirloom's tbl knows `-TX`, `-Tlp` and `-Tlocale`, and ignores any
other `-T` name without a word, so `-Tutf8` (GNU's name for
`-Tlocale`), `-Tascii` or `-Tps` quietly gives the default rules.
poroff's ignores it too, with the same output and status 0, but warns
on standard error: `tbl: unknown -T name "utf8", ignored`. A bare
`-T` still takes the next argument as its name, so `tbl -T file`
warns of `"file"` and reads standard input, as heirloom's does
silently. GNU tbl has no `-T`, and refuses any with "invalid option".

Test: `tbl/unknown-T`.

### An argument an option can't use

heirloom's tbl takes any argument in parentheses after a table option,
and uses what it can, without a word: one on an option that takes none
(`box(x)`, `center(9)`) is dropped, a `tab` or `decimalpoint` of more
than one character uses the first, and `linesize`'s goes into troff's
`.nr` unchecked (`linesize(x)` writes `.nr 33 x`). poroff's makes each
an error, and the table is given up, as for any other error in the
options:

- `Global option box takes no argument` (named as written, `CENTER`
  too); empty parentheses, `box()`, are no argument;
- `Global option tab takes one character`, and the same for
  `decimalpoint`, for none as for more than one (above);
- `Global option delim takes two characters`, for one or more than
  two (above);
- `Global option linesize needs a number`: a sign and digits, as
  `10`, `+2` or `-1` (a sign is relative to the current size), not
  `x`, `1.5` or nothing.

GNU tbl reports all of these as errors too, but sets the table: it
keeps `box(x)` as box and drops `tab(::)` and the bad `linesize`.
Bytes between options that aren't letters (`box2`, `box,center`) are
still skipped, in poroff's, heirloom's and GNU tbl.

Test: `tbl/option-args`.

### No limit to a table's text blocks

heirloom's tbl gives up a table with more than 3858 text blocks
(`T{ ... T}`): "Too many text block diversions". The limit isn't
troff's. The C keeps a block's name, a number from 300, where an
entry's string pointer would be, and takes any value from 4096 up for
a pointer, so the names stop at 4095. poroff's goes on numbering
(`.do di 4096+` and on), and sets the table; a table under the limit
is unchanged. GNU tbl has no limit either.

Test: none committed, as the output of a table past the limit is
about 2 MB. Checked by hand on 2026-11-23: a table of 4000 blocks is
set whole by the reference nroff (191015-2e9b0c6), and one of 3858
gives the reference's output byte for byte.

### `.TS`, `.TE` and `.T&` as whole names

heirloom's tbl takes any line that begins with one of these names:
`.TEXT` (a macro of the document's, say) inside a table ends it,
`.TSX` begins one, and `.T&foo` reads a new format. It also takes
`.TC`, which no manual mentions, as `.T&`. poroff's tbl, as GNU tbl,
takes a name only when a blank or the end of the line follows it, so
`.TS H` and `.TE` with arguments still work, and `.TEXT`, `.TSX`,
`.T&foo` and `.TC` are lines of troff, passed on as they are. A
document that used `.TC` for `.T&` has the format line after it set as
data. Blanks between the `.` and the name are still allowed, as in
heirloom's (GNU tbl allows none there, and does take `.T&foo`).

Test: `tbl/control-names`.

### An entry wider than the columns it spans

When an entry that spans columns (`c s s`) is wider than they are,
heirloom's tbl divides what it needs beyond them by one less than the
number of columns, and widens every column but the last by that much.
The last keeps the width of its own entries, so a wide heading over
four columns gives three wide ones and a narrow one. poroff's tbl,
as GNU tbl, shares it among all the columns spanned, the last too
(asked of the user on 2026-11-23). A table whose spanning entries fit
in their columns is set as before; one with an entry wider than them
is set differently.

As it shows in many documents, and its change to the troff tbl writes
is the same each time, the tests make it in the reference's output
(`tools/reffix`) rather than mark cases.
Test: `tbl/span-even`, `tbl/box-center`, `tbl/stdin`, and the
`dbox-expand` cases.

## Device descriptions and font files (troff, dpost)

These differences are in RoffDev, which reads `DESC` and the text font
files for troff and dpost. Until those tools are ported they are
tested by its unit test, `test/RoffDevTest.Mod`, rather than by cases.

### Widths, kerns and codes over 255 (PLAN.md, Phase 5.1, #1)

heirloom keeps each character's width, kern and code in a byte, so 300
is read as 44. It also keeps a font's count of table entries in a
byte, so a font of 255 characters or more writes past its tables.
poroff keeps each value whole, and a font may have any number of
characters, as in GNU troff. No font that comes with heirloom has a
value over 255.

Test: `RoffDevTest`, "BIG".

### Names longer than 9 bytes (PLAN.md, Phase 5.1, #2)

heirloom keeps only the first 9 bytes of a font's `name`, of its
`internalname`, and of each name on `DESC`'s `fonts` line. So a font
called `NewCenturyBold` is looked for as `NewCentur`. poroff takes
each name whole, as GNU troff does.

Tests: `RoffDevTest`, "BIG: long names" and "devl".

### A font with no `name`, `internalname` or charset (PLAN.md, Phase 5.1, #4)

heirloom never clears what it read from the font before. So a font
file with no `name` line, no `internalname` or no charset keeps the
name, internal name or table size of the font read before it. That
shows in troff's `x font` line and in the PostScript font dpost
chooses. poroff does what GNU troff does:
- A font with no `name` is reported ("font PATH: name missing") and
  not loaded.
- So is one with no charset ("font PATH: charset missing"), unless
  its name contains `.afm`, which means its metrics are in an AFM
  file, as devps's are.
- A font with no `internalname` has an empty one.

No font that comes with heirloom shows this difference.

Tests: `RoffDevTest`, "no name", "no charset", "an AFM font needs no
charset", and "EOF1, read after R".

## AFM files (troff, dpost)

These differences are in RoffAfm, which reads the AFM (Adobe Font
Metrics) files that devps's fonts name, for troff and dpost. Until
those tools are ported they are tested by its unit test,
`test/RoffAfmTest.Mod`, rather than by cases. GNU troff reads no AFM
file (`afmtodit` makes a groff font of one first), so GNU's behaviour
here is afmtodit's.

### Values over 255, or over 16 bits (PLAN.md, Phase 5.2, #1)

heirloom keeps an AFM font's count of characters in a byte, so troff's
`\N'n'` can't reach characters after the 255th. It keeps bounding
boxes and kerning amounts in 16 bits, character codes and table
positions in 16 bits unsigned, and can overflow an `int` converting
units for a device such as devpost. poroff keeps each value whole, and
converts in 64 bits, holding a result beyond an `int` at its limits.
No font that comes with heirloom shows this difference: the largest
has 229 characters.

Tests: `RoffAfmTest`, "big" and "devpost: 1000000 units", and
"Unitconv".

### A character whose line ends in its name (PLAN.md, Phase 5.2, #2)

With `N name` last on a character's line and no `;` after it,
heirloom reads the next line as part of the same character, and that
character is lost. poroff ends the name at the end of its line, as
afmtodit does. No AFM file that comes with heirloom has such a line.

Tests: `RoffAfmTest`, "a name ends its line" and "a name at the end
of the file".

### An AFM file with no `StartCharMetrics` (PLAN.md, Phase 5.2, #3)

heirloom divides by zero, and stops, when troff first looks for a
character in such a font, or at a kerning pair before the characters.
poroff reads it as a font of only the characters troff draws itself
(`charlib`), passes over the kerning pairs, and warns:
`Missing "StartCharMetrics" in PATH`.

Tests: `RoffAfmTest`, "no StartCharMetrics".

### Font paths holding `%` or bytes outside ASCII's graphics (PLAN.md, Phase 5.2, #4 and #5)

troff passes an AFM font's path to dpost with each byte outside
ASCII's graphics written as `%XX`. heirloom's dpost decodes the hex
digits `A` to `F` as 0 to 5, so such a path reaches it wrong, and
troff doesn't encode `%` itself, so a path holding `%41` reaches dpost
as `A`. poroff decodes hex correctly and encodes `%` as `%25`, so a
path comes back as it went. heirloom's own dpost decodes `%25`
correctly. troff's output changes only for a path holding `%`.

Tests: `RoffAfmTest`, "EncodePath" and "DecodePath".

## OpenType and TrueType fonts (troff, dpost)

These differences are in RoffOtf, which reads OpenType and TrueType
fonts for troff and dpost. Until those tools are ported they are
tested by its unit test, `test/RoffOtfTest.Mod`, rather than by cases.

### A font's x-height and cap height (PLAN.md, Phase 5.3, B2)

heirloom reads a font's x-height and cap height from its `OS/2` table
at bytes 88 and 90, one field past where the OpenType specification
puts them, and only from a table at least 92 bytes long. So
Comfortaa-Bold gets an x-height of 781 and a cap height of 0. poroff
reads them at 86 and 88, from a table at least 90 bytes long, so
fonts with a version 2 to 5 `OS/2` table get the heights they give.
A shorter table gives 500 and 700, as in heirloom.

Tests: `RoffOtfTest`, "OS/2 of 89 bytes" and "OS/2 of 90 bytes".

### A table directory that ends at the end of the file (PLAN.md, Phase 5.3, E2)

heirloom reports `cannot get Nth table directory` for an entry of the
table directory that ends at the end of the file, one byte short of
where it needs to. poroff reads the entry. No font that loads can
show it: the tables of such a file are empty or overlap the
directory, so it fails later, with another message.

Tests: `RoffOtfDumpTest`, `e2.ttf`.

### A table that ends past the end of the file (decision 11)

heirloom reads the `head`, `maxp`, `name` and `post` tables, and the
version of `OS/2`, with no check that they are as long as the fields
it reads, so it reads past the end of a font cut short. poroff stops
with `PATH: table TAG extends past end of file`.

Tests: `RoffOtfTest`, "past the end of" each of `head`, `OS/2`,
`post`, `maxp` and `name`.

### A real number in a CFF font's Top DICT (PLAN.md, Phase 5.3, C2)

The CFF specification packs a real number's characters two to a byte,
the high half first. heirloom reads each byte's low half and then a
0, so it reads a valid `1E5` as `E0` and stops with `invalid floating
point operand <E0>`. poroff reads the high half and then the low one,
as the specification does, so a font whose Top DICT gives an offset
as a real loads.

Tests: `RoffOtfDumpTest`, `cffreal.otf`, and the `cffreal*.otf`
fonts that hold invalid reals.

### Widths of glyphs past `hhea`'s numberOfHMetrics (PLAN.md, Phase 5.3, G2)

A font's `hmtx` table may give widths to only its first glyphs
(`hhea`'s numberOfHMetrics), the rest taking the last of them, as in
STIX Two Text and Linux Libertine Display. heirloom reads every
glyph's width from `hmtx` as though each had one, so such a glyph gets
part of another's left side bearing as its width (65529 for -7), or,
past the end of the table, is left out of the font. poroff gives it
the last width, as the OpenType specification says. dpost's encoding
vectors show it: they name the glyphs heirloom leaves out, where
heirloom's have `/.notdef` (LinLibertine_DR has 2244 characters in
poroff, 2234 in heirloom). So does a TrueType font that dpost supplies
(`SupplyFont`) as a Type 42 font: its `CharStrings` name such glyphs
by their `post` names where heirloom's have `index0x` and the number
(OpenSans-Regular's last four, from glyph 934).

Tests: `RoffOtfDumpTest`, `cffhmtx.otf`, `cffhmtx0.otf`,
`cffhmtxbig.otf` and `cffhmtxnohhea.otf`.

### Glyph names in a CID-keyed CFF font (PLAN.md, Phase 5.3, H2)

A CID-keyed font's charset holds CIDs, not string IDs, but heirloom
looks them up as string IDs, so its glyphs get unrelated standard
names (CID 34 is `exclam`), or none. poroff names CID n `cid` and
five digits, as fontTools does (`cid00034`); CID 0 is `.notdef`.

Tests: `RoffOtfDumpTest`, `cffcid.otf`.

### CFF data that heirloom reads outside the file or its own arrays (decision 11)

- A Name INDEX whose offsets decrease makes heirloom copy a negative
  length, and crash. poroff takes the font's name as empty.
- Name or String data, or a charset, that lies outside the file is
  read by heirloom from wherever the offsets point. poroff stops with
  `PATH: table CFF  extends past end of file`.
- A font with the predefined Expert or ExpertSubset charset and more
  glyphs than it names (166 and 87) makes heirloom read past the end
  of its tables for the rest. poroff names only those the charset
  has.
- A real number of more than 97 characters, where `E-` takes the
  97th and 98th, steps over heirloom's test for a full buffer, so it
  writes past it. poroff stops with `floating point operand too
  long`.

Tests: `RoffOtfTest`, `cffnamedec`, `cffnameneg.otf`,
`cffcscut.otf` and `cffrealover`; `RoffOtfDumpTest`,
`cffexpert.otf` and `cffsubset.otf`.

### The box of an empty TrueType glyph (PLAN.md, Phase 5.3, F2)

A TrueType glyph with no outline, such as a space, has no data in
`glyf`, and so no box. heirloom reads its box from the next glyph's
data, or, for the last glyph of a font that ends in `glyf`, past the
end of the file. The box decides whether troff takes the glyph as
having an ascender or a descender. poroff gives such a glyph the box
0 0 0 0, as it does a glyph whose data `loca` or `glyf` cuts short.

Tests: `RoffOtfDumpTest`, `ttf10.ttf`, `ttf10loc1.ttf`,
`ttf10locacut.ttf` and `ttf10glyfcut.ttf`.

### Names of TrueType glyphs past U+FFFF (PLAN.md, Phase 5.3, chunk 5, #2)

A TrueType font whose `post` table has no glyph names (version 3.0)
gets them from its `cmap`. heirloom names a glyph it has no standard
name for `uni` and the character's code in hexadecimal, for every
code, so U+1F600 is `uni1F600`, and it cuts the name at 9 characters,
so every code past FFFFFF, which is no Unicode character, gives a
name that others share. poroff names a glyph past FFFF as the Adobe
Glyph List does, `u` and five or six digits (`u1F600`), as fontTools
and groff do, and leaves codes past 10FFFF out of the `cmap`, so a
glyph mapped only from one is named as an unmapped glyph is,
`index0x` and its number.
These names are also those of a supplied Type 42 font's `CharStrings`
in dpost.

Tests: `RoffOtfDumpTest`, `ttf30c12.ttf` and `ttf30c12clamp.ttf`.

### TrueType data that heirloom reads outside the file or its own arrays (decision 11)

- A `post` table of version 2.5 whose offset takes a glyph's index
  below 0 makes heirloom index its array of the font's own names,
  which it doesn't have, below 0, and crash. poroff gives the glyph no
  name.
- A format 12 `cmap` subtable that maps characters to glyphs below 0
  makes heirloom mark them in an array below its start; one that runs
  to the last character code, 7FFFFFFF, never ends. poroff maps only
  the font's glyphs.
- A `cmap` table whose subtables, or their offsets, lie outside the
  file is read by heirloom from wherever they point. poroff stops
  with `PATH: table cmap extends past end of file`.
- A font of no glyphs with a `post` table of version 3.0 and no
  `cmap` subtable heirloom reads makes heirloom write the name
  `.notdef` into an array of none. poroff keeps the name.

Tests: `RoffOtfDumpTest`, `ttf25.ttf`, `ttf30c12clamp.ttf` and
`ttf30zero.ttf`; `RoffOtfTest`, "past the end of cmap" for
`cmap4cut.ttf`, `cmap12cut.ttf`, `cmapoff.ttf` and `cmapcut10.ttf`.

### Single substitutions with a negative delta (PLAN.md, Phase 5.3, D2)

A single substitution of format 1 in `GSUB` gives the glyph that
replaces each glyph it covers as the glyph's number plus a delta,
modulo 65536, so a delta of FFFC replaces glyph 13 with glyph 9.
heirloom adds them as ints and keeps a result only if it is below the
font's glyph count, so it drops every substitution with a negative
delta. poroff adds them modulo 65536, as the specification says.

Tests: `RoffOtfDumpTest`, `laywrap.ttf`.

### A feature tag padded with spaces (PLAN.md, Phase 5.3, #1a)

A tag shorter than four letters is padded with spaces in the font, as
`sc` is `"sc  "`. heirloom names the feature `sc`, but finds it again
by the whole tag, so each single substitution subtable of it makes a
new feature named `sc`, and `.feature F +sc` applies only the first:
the other subtables' substitutions are lost. poroff makes one feature
of them all, as HarfBuzz and fontTools apply all of a feature's
lookups. No font on Fedora 44 shows this.

Test: `RoffOtfTest`, "layspace".

### `GSUB` and `GPOS` tables of version 1.1 (PLAN.md, Phase 5.3, #3b)

heirloom reads a font's `GSUB` and `GPOS` tables only if their version
is 1.0, so a font whose table is version 1.1, which adds a field
after those heirloom reads, has no ligatures, substitutions or
kerning from it (on Fedora 44, NotoSansOriya). poroff reads any minor
version of 1, as HarfBuzz does.

Tests: `RoffOtfDumpTest`, `laygsub11.ttf`.

### `GSUB` and `GPOS` data that heirloom reads outside the file or its own arrays (decision 11)

- A language system with a required feature makes heirloom read
  ReqFeatureIndex more feature indexes than it holds, past them. poroff
  reads the required feature and then the others, as the
  specification means.
- A ligature whose component count is 0 makes heirloom's unsigned
  count read 15 components; one of f, f and a glyph with no name
  makes it read the name through a null pointer. poroff reads no
  components for 0, and takes the second as no ligature.
- A single substitution of or by a glyph past the font's makes
  heirloom read past its table of the glyphs' troff characters.
  poroff leaves it out.
- A feature index past the FeatureList, or a lookup index past the
  LookupList, makes heirloom read past the list, and perhaps past the
  file. poroff skips the index. (On Fedora's NotoSerif, from Google
  Fonts, a Script table's DefaultLangSys offset of 0, read as heirloom
  reads it, names a required feature 0 in a FeatureList that has
  none, just before the end of the file.)
- Other `GSUB` or `GPOS` data that lies outside the file, as a
  coverage table or a pair set past it, is read by heirloom from
  wherever the offsets point. poroff stops with `PATH: table
  GSUB extends past end of file` (or `GPOS`). Offsets in a pair
  adjustment of format 2 are worked out in 64 bits, where heirloom's
  int can overflow.

Tests: `RoffOtfDumpTest`, `layliganeg.ttf`, `laygsub.ttf` and
`laygpos.ttf`, and `layindex.ttf` for the indexes; `RoffOtfTest`,
"past the end of" GSUB and GPOS for `laygsubcut.ttf` and
`laygposcut.ttf`.

## Font maps (troff, dpost)

### A font map with CR LF line ends (PLAN.md, Phase 5.4, #3b)

A device's `FONTMAP` names the font file to load for a font name.
heirloom treats a carriage return as part of a name, so in a map saved
with CR LF line ends, each line's last name ends in CR: the font it
names fails to load, by a file name ending in CR, and a blank before
the CR makes the CR a name with no pair, a syntax error. poroff treats
a carriage return as a blank, as space and tab are, so such a map
reads as one with LF line ends.

Test: `RoffFontMapTest`, `test/fontmap/crlf`.

### A font map that ends in a name (decision 11)

When a font map ends in a name with no newline after it, heirloom
writes a byte one past its copy of the file, and then puts back the
byte that was there. poroff writes nothing past its copy. The map
read is the same.

Test: `RoffFontMapDumpTest`, `test/fontmap/ok`, `endname` and
`endblank`, under valgrind.

## Reading ditroff (dpost)

These differences are in RoffDitroff, which reads troff's
device-independent output for dpost. Until dpost is ported they are
tested by its unit test, `test/RoffDitroffTest.Mod`, rather than by
cases.

### A number that isn't there (PLAN.md, Phase 6.1, #1c)

When a command's number is missing (`H` alone, `s-23` with no size,
`x font` or `x res` with no number), heirloom acts on whatever an
earlier command left in its variable. For `x font` that is a variable
never set. poroff stops with an error, as GNU's grops does: "integer
argument expected", "real argument expected", "digit expected" for
`nnc` with one digit, and "character expected" for `nnc`, `c` or `D`
at the end. A point list (`Dp`, `D~`) whose last x has no y is an
error too, where heirloom drops the x.

Tests: `RoffDitroffTest`, `noint` to `nochar`, `dpodd`, `dnone`,
`dlshort`, `xresnone`, `xfnone`, `xhnoreal`.

### The line named in messages (PLAN.md, Phase 6.1, #2b)

heirloom counts a line only when a command ends it, so a number read
across a newline, or a newline read as `c`'s character, isn't
counted, and `Dt` counts its line twice. poroff counts lines as they
are, as grops does, and names the line the command begins on.

Tests: `RoffDitroffTest`, `lines`, `nlchar`, `dtlines`.

### `Dl` with no third argument (PLAN.md, Phase 6.1, #3b)

heirloom reads a third argument after `Dl`'s two numbers even from
the next line, so when troff writes no third argument (heirloom's
troff writes `.`; others write nothing), it takes the next command's
first letter. poroff takes a third argument only on `Dl`'s line.

Tests: `RoffDitroffTest`, `dlnomark`, `dlmark`.

### Long lines in `DF`, `Df`, `x font` and `x X`

heirloom reads these lines in pieces of 4096 bytes, and reads the
rest of a longer line as commands. poroff reads the line whole, as
grops does.

Tests: `RoffDitroffTest`, `dfline`, `xlong`.

### Names on the next line (PLAN.md, Phase 6.1, chunk 3, #3b)

When `x`, `x T`, `x font n` or `x X` ends its line with no name,
heirloom takes the next line's first word as the name. poroff stops
with "missing argument", as grops does.

Test: `RoffDitroffTest`, `xnames`.

### Inline pictures (PLAN.md, Phase 6.1, chunk 3, #1b and #2b)

picpack puts a picture into troff's output after an `x X
InlinePicture file size` line. heirloom's dpost drops the byte after
that line before it copies `size` bytes. So every picture loses its
first byte and takes the first byte of the next command, and what
follows is misread. poroff takes the `size` bytes that follow the
line. Where the input ends inside a picture, heirloom fills the rest
with byte 255; poroff stops with "error copying in-line picture
file".

Tests: `RoffDitroffTest`, `xpic`, `xpicshort`, and dpost's
`pic-inline`.

### The end of the input in `x X` or `x font` (decision 11)

When the input ends just after `x X`'s name, or after `x font`'s
name, heirloom reads a buffer it never filled. poroff reads the text
as empty.

Tests: `RoffDitroffTest`, `xXbare`, `xfeof`, under valgrind.

## dpost

The differences in writing PostScript (PLAN.md, Phase 6.2).

### `%%Creator` (PLAN.md, Phase 6.2, #2b)

heirloom's dpost writes "Heirloom Documentation Tools - dpost 8.77
(gritter) 6/19/11" in `%%Creator` and in the pdfmark's `/Creator`.
poroff writes "poroff dpost (from Heirloom Documentation Tools dpost
8.77)", as grops names itself.

Tests: every dpost case, through `tools/normalize`.

### The date (PLAN.md, Phase 6.2, #3c)

heirloom's dpost writes the time now, local. In the pdfmark's
`/CreationDate`, its offset from UTC is the zone's standard one plus
an hour in daylight saving time, and west of UTC the minutes are
written negative: `-03'-30'` in St. John's. poroff writes the offset
in force, `-03'30'`. As grops does, poroff gives the time
`SOURCE_DATE_EPOCH` names, if it is set, in UTC, with the offset
`+00'00'`. A value that isn't a number, or is outside the years 1 to
9999, stops dpost with grops' message ("$SOURCE_DATE_EPOCH: no digits
found: 'ab'") and status 1, after the start of the header. With `-I`
dpost goes on, with the time now.

Tests: `DpostDateTest`.

### A file that can't be opened, with `-I` (decision 11)

With `-I`, heirloom's dpost says it can't open a file and then reads
it through a null pointer, and crashes. poroff passes over the file,
as it does with standard input in its place, and goes on.

Test: `missing-file-I`.

### A `DESC` that can't be read, with `-I` (decision 11)

With `-I`, heirloom's dpost goes on after saying it can't read the
device's `DESC`, and copies the device from a null pointer. poroff
stops, as it does without `-I`.

Test: `T-missing-I`.

### More than 255 page ranges in `-o` (decision 11)

heirloom's dpost keeps `-o`'s ranges in a list of 255, and writes
past it if there are more. poroff takes any number.

Test: `o-many` (heirloom gives the same output there, by luck).

### A `-R` request of separators alone (decision 11)

heirloom's dpost keeps a `-R` argument of nothing but `:` and blanks
as a null pointer, and reads through it when it writes the requests.
poroff drops it.

Test: `R-separators`.

### `-R`'s file (PLAN.md, Phase 6.2, chunk 1, #1b)

heirloom's dpost reads the request file in pieces of 100 bytes, and
takes each piece of a longer line for a line, so a piece that begins
with `@` begins a section. And it doesn't look at the line that ends
a section to see whether it begins another, so of two sections in a
row that a request names, it writes only the first. poroff reads
whole lines, and looks at every line that begins with `@`.

Test: `R-lines`.

### An unknown character, with `-I` (PLAN.md, Phase 6.2, chunk 1, #2b)

With `-I`, heirloom's dpost says "unknown input character", writes
the trailer (`%%Trailer` and `done`) there, in the middle of the
pages, and goes on. poroff says the same, as a warning, and passes
over the character, as grops does.

Test: `badchar-I`.

### An illegal font, with `-I` (decision 11)

With `-I`, heirloom's dpost goes on after saying "illegal font -1",
with -1 as the font, and the next character reads the table of font
-1 and crashes. poroff keeps the font it had and goes on.

Test: `font-bad-I`.

### `x font` before `x init` (decision 11)

heirloom's dpost mounts a font named before `x init` into tables it
hasn't made yet, and crashes. poroff passes over the `x font`, so
the font isn't mounted, and a later `f` for it stops dpost with
"illegal font position".

Test: `font-before-init`.

### Text before `x init` (decision 11)

heirloom's dpost crashes at an `s`, `f` or `x H` before `x init`,
which reads tables it hasn't made yet. poroff passes over an `s` or
`x H` there, and stops at an `f` with the message it gives for a font
not mounted ("font 1 not loaded").

Test: `text-before-init`.

### The path in "can't open font table" (decision 11)

When the font in an `x font` is a path that can't be opened,
heirloom's dpost names in its message the last font file it made a
path for, from an earlier line. poroff names the path it tried.

Test: `font-path`.

### A font that can't be opened, with `-I` (decision 11)

With `-I`, heirloom's dpost goes on after saying it can't open a
font, and mounts the font from a null pointer, and crashes. poroff
leaves the position as it was and goes on.

Test: `font-path-I`.

### The device map (PLAN.md, Phase 6.2, chunk 2, #1b)

heirloom's dpost reads a device map (`fontmaps/<device>` in the real
device's font directory) a word at a time across lines, and stops at
the first word of one letter: a name such as `R`, or the `#` of a
comment with a blank after it. And a line with one name takes the
next line's first word for its second. poroff reads the map a line at
a time, a pair of names to a line, with `#` beginning a comment,
however it is followed, and passes over any other line. It also takes
a `.name` file's name of one letter, which heirloom's dpost leaves out
of `%%DocumentFonts`.

Test: `map-one`.

### A long line in encodings 2 and 3 (decision 11)

Under `-e 2` and `-e 3`, heirloom's dpost keeps a line's strings in
2000 bytes and doesn't check their end, so a long line writes past
them, and it crashes. poroff keeps any length.

Tests: `long-e2`, `long-e3`.

### A font file with no charset (decision 11)

devps's text font files are no more than `name R.afm`, and dpost
reads one when the AFM file can't be found. heirloom's dpost then
reads the font's space width from an empty table. It never uses the
space width, so the output is the same. poroff loads the font with
no characters.

Test: `afm-missing` (under valgrind).

### A font that can't be supplied, with `-I` (PLAN.md, Phase 6.2, chunk 4, #1a)

With `-I`, heirloom's dpost goes on after an error in a font it
supplies (`x X SupplyFont`): after a first line that isn't a font's,
it copies the rest of the file; after an error in a PFB file, it reads
on from where it was, and most often writes without end (until the
disk is full) or crashes. poroff supplies the font no further, and if it has
begun its resource it ends it, finishing its last line, so that the
document's resources are whole; the next font is supplied as it would
have been.

Tests: `supply-empty-I`, `supply-pfa-bad-I`, and `supply-pfb-*-I`.

### A supplied font that can't be opened, with `-I` (decision 11; PLAN.md, Phase 6.2, chunk 4, #4a)

With `-I`, heirloom's dpost reads a font to supply that it can't open
through a null pointer, and crashes. poroff goes on with the next, and
lists the font in `%%DocumentNeededResources`, as it does a font that
isn't supplied, so that a spooler can supply it.

Test: `supply-missing-I`.

### A PFB segment of an unknown type (decision 11)

heirloom's dpost gives "invalid header type %d in %s" its arguments
the wrong way round, and crashes on it. poroff writes "invalid header
type 5 in FILE".

Tests: `supply-pfb-badtype`, `supply-pfb-badtype-I`.

### A supplied font with no type and no `/` (PLAN.md, Phase 6.2, chunk 4, #2a)

A font to supply named without a `/` is looked for in the device's
font directory, with its type as the file's suffix. With no type,
heirloom's dpost looks for `FILE.(null)`. poroff looks for `FILE`, and
tells its type from its first byte, as it does for a file named with a
`/`.

Test: `supply-nodir`.

### A TrueType font whose unitsPerEm is 0 (PLAN.md, Phase 6.2, chunk 4, #3b)

heirloom's dpost divides by a TrueType font's unitsPerEm to write its
`FontBBox` as a Type 42 font, and stops on a font whose unitsPerEm is
0, with a floating point exception and no output. poroff says
"unitsPerEm is 0", as it does other errors in a TrueType font it
supplies, leaves the font's resource empty and goes on.

Test: `supply-ttf-upem0`.

### A paper size before `x res` (PLAN.md, Phase 6.3, chunk 1, #1b)

heirloom's dpost works out the page's length, which `x X TrimAt`,
`BleedAt` and `CropAt` measure their boxes down from, when it reads
`x X PaperSize`, with the resolution it has then. Before `x res` that
is 0, and the box's lower and upper edges come out as `inf`, as does
the place of every bookmark and anchor (`x X PDFMark Bookmark`,
`x X Anchor`) after it. poroff works the length out when it needs it,
with the resolution then, so the boxes and places are right. troff
always writes `x res` first, so only ditroff written by hand shows
this.

Tests: `paper-before-res`, `pdfmark-before-res`.

### TrueType data read past the end of the file in a Type 42 font (decision 11)

heirloom's dpost sums a table's checksum in words of 4 bytes, so it
reads up to 3 bytes past the end of a table at the end of the file; it
reads `loca` past the end of the file when it is cut short; and it
writes `head`'s checkSumAdjustment where it would lie past the end.
poroff reads 0s past the end, and writes nothing there. A real font
pads its tables, so the output of one is the same; a font cut short
gets a different checksum for its last table.

Test: `supply-ttf-glyfcut`.

### `x X LC_CTYPE` (decision 3)

heirloom's dpost sets its character type to `x X LC_CTYPE`'s locale,
and reads the values of `x X PDFMark`'s Author, Title, Subject and
Keywords in it: in the C locale every byte past 7F is "illegal", and
is left out. poroff reads them as UTF-8 whatever the locale, as it
reads everything (decision 3), and passes `LC_CTYPE` over.

Test: `lc-ctype`.

### `x X PDFMark` with a name and no value at the end of the input (decision 11)

heirloom's dpost cuts the line after `x X PDFMark`'s name, and looks
for the value past the cut. With no newline after the name, at the
end of the input, that is past the end of the line, in what an earlier
`x X` line left in its buffer, and so the value is a piece of an
earlier line. poroff takes the value as empty.

Test: `pdfmark-end`.

### The PDFMark Bookmark level messages (PLAN.md, Phase 6.3, chunk 2, #1b)

heirloom's dpost has a newline at the end of its messages about a
bookmark level out of range and a bookmark with no direct parent, so
the line (and page) it names come on a line of their own, and it has
no space after the comma in "level 21,maximum is 20". poroff writes
each message on one line, "level 21, maximum is 20 (line 21)".

Tests: `pdfmark`, `pdfmark-edge`.

### A byte below 10 hex in an anchor's name (PLAN.md, Phase 6.3, chunk 2, #2b)

`x X Anchor`, `Link` and `ULink` write each byte of a name other than
a letter or digit as `$` and its code in hexadecimal. heirloom's dpost
pads a code below 10 hex with a blank, so a tab comes out as `$ 9`,
and the blank ends the PostScript name there. poroff writes `$09`.

Test: `link`.

### `x X ULink`'s URI (PLAN.md, Phase 6.3, chunk 2, #3b)

heirloom's dpost writes the URI into its PostScript string as it is,
so an unbalanced `(` or `)` in it breaks the string. poroff escapes
`(`, `)` and `\` with a `\`, as grops does. A URI already escaped
for heirloom's dpost has its escapes doubled.

Test: `link`.

### `x X DrawPath`'s `gray`, `color` and `line` with no value (decision 11)

In `x X DrawPath`'s text, `gray`, `color` and `line` take the word
that follows as their value. heirloom's dpost writes the null pointer
it finds when the text ends first with `%s`, which glibc prints as
`(null)`, giving `(null) setgray` and the like, and other C libraries
may not print at all. poroff writes nothing for them, and warns, as in
`dpost: missing value for DrawPath gray (line 13)`.

Test: `draw-null`.

### A pair of colors that can't be set (PLAN.md, Phase 6.3, chunk 4, #1c)

`x X SetColor red on yellow` sets red text on a yellow box. When
color.ps doesn't know one of the two names, it means to set white on
black instead, but heirloom's sets its two colors to procedures and
then looks them up again as names, which stops the printer
(`typecheck` in `get`), so nothing after it prints. poroff's color.ps
names them, and sets white on black.

A color followed by `on` and nothing else, as in `SetColor green on`,
asks heirloom's dpost for the color `on` behind it, which is such a
pair, or, if a blank follows the `on`, for none. poroff takes it as
the color alone in both cases, and warns:
`dpost: missing background color in SetColor (line 11)`.

Test: `color-on`.

### A page of a picture (PLAN.md, Phase 6.3, chunk 5, #1b)

`x X PI` names its picture as `file(n`, to include page n of a
PostScript file of several pages, page 1 if no page is named. heirloom's
dpost looks for the pages' `%%Page: ` and `%%EndPage: ` comments with
a test that wants a second blank after the colon's, which real files
don't have, so it includes every page, one over the other, whatever
page is named. poroff finds the comments, and includes the page
named. GNU's grops has no page selection: its `ps: import` includes the
whole file.

Test: `pic-multi`.

### Pictures on the pages printed, with `-o` (PLAN.md, Phase 6.3, chunk 5, #2b)

A picture's procedures (`ps_include.ps`) are copied into the
document's resources once, with the first picture. heirloom's dpost
takes them as copied even when that picture's page isn't printed and
so they aren't, so every picture on a page that `-o` prints after that
calls procedures never defined, and the printer stops
(`/undefined in _ps_include_head`). poroff copies them with the first
picture on a page printed, as dpost copies its other procedures.

Test: `pic-o`.

### An `%%EndGlobal` with no `%%BeginGlobal` in a picture (decision 11)

heirloom's dpost writes through a null pointer, and crashes, at an
`%%EndGlobal` in a picture before any `%%BeginGlobal`. poroff passes
over it.

Test: `pic-orphan`.

### A picture of one line, and `%%LanguageLevel:` with no number (decision 11)

When a picture's first line begins `%!PS-` and has neither a blank nor
a newline, as in a file of that line alone, heirloom's dpost reads
past its end looking for one. And at a `%%LanguageLevel:` in a picture
with no number after it, it takes as the picture's language level an
int it never set, which can raise the document's `%%LanguageLevel`.
poroff reads no further than the line, and passes over such a
`%%LanguageLevel:`. Their outputs are the same in the test.

Test: `pic-odd`.

### A picture's name with no bound (decision 11)

heirloom's dpost copies a picture's name, with its page, into 4096
bytes, and writes past them for a longer one. poroff takes a name of
any length.

### PDF, SVG, JPEG and PNG pictures (PLAN.md, Phase 16.4, chunk 6, part 4, #1a, #2a, #5b)

heirloom's dpost takes every picture `x X PI` names to be PostScript,
and copies a PDF, SVG, JPEG or PNG file into its output as it is,
which stops the printer or ghostscript at the page. poroff's dpost
makes a PDF picture's page EPS with poppler's `pdftops -eps`, or the
program `PDFTOPS` names, and an SVG picture PDF with `rsvg-convert`,
or the program `RSVG_CONVERT` names, and that PDF EPS with
`pdftops`; the EPS is placed as any other. A page the PDF hasn't, a
PDF it can't read (an encrypted one), and a program that fails or
can't be run are warned of, and the picture passed over. A JPEG or
PNG picture is warned of and passed over: dpdf places those. Each
picture is made EPS once, and a picture on a page `-o` doesn't print
isn't looked at. GNU's grops places only EPS; gropdf places PDF too.

Tests: `pic-pdf`, `pic-svg`, `pic-convert-errors`,
`pic-convert-fail`, `pic-convert-noprog`, `pic-convert-off`.

### A character in no font (PLAN.md, Phase 16.4, chunk 7, #1b)

heirloom's dpost leaves out a character that neither the font set nor
any special font has, a name (`C`) or a code (`c`), without a word.
poroff's dpost, and dpdf, warn of it, "character NAME is in no font
(font F): left out", F the font set's name, once for each name in
each font, and go on; the exit status stays 0. troff nearly always writes only the characters its
fonts have, but not always: the troff manual set in TeX Gyre fonts
(`make compare`'s run 6) has `\(ps`, `\(-+` and `\(pp` in no font,
which heirloom's dpost drops silently.

Tests: `char-missing` (dpost's and dpdf's), and the warnings in
`afm-e1` to `afm-e5`, `afm-text`, `afm-vectors` and `specials`.

### `-M`'s mark names (PLAN.md, Phase 17.11, #2a)

heirloom's dpost takes a mark name in `-M` only if it begins with the
whole name: `-Mcut` is an error, "unknown mark: -M cut", and
`-Mcutmarksxyz` is cut marks, though its manual says names can be
shortened, "e.g. `-Mcut:reg`". poroff's dpost, and dpdf, take any
beginning of a name (`cu`, `reg`, `s`, `co`, `a`) and nothing longer;
`c`, which begins both `cutmarks` and `colorbars`, is an error,
"ambiguous mark: -M c".

Tests: `M-abbrev`, `M-ambiguous`, `M-bad`.

### `-M` with no TrimBox (PLAN.md, Phase 17.11, #4b)

`-M`'s marks are drawn about the TrimBox `.trimat` sets (`x X
TrimAt`); with none, heirloom's dpost draws nothing and says
nothing. poroff's dpost, and dpdf, warn at the end, "-M given but no
TrimAt, so no marks are drawn"; the exit status stays 0.

Tests: `M-all`, `M-bad-I`, `M-two`, and dpdf's `marks-notrim`.

### Destinations under `-m`, `-a`, `-x`, `-y` and `-p landscape` (PLAN.md, Phase 17.10, #3a)

heirloom's dpost writes a bookmark's or anchor's view, the place a
PDF viewer goes to, as `/View [/XYZ -4 y 0]`, y the place's points
from the top of the paper, whatever the options; pdfmark takes it as
it is, while it moves a link's box by the page's transformation. So
under `-m`, `-a`, `-x`, `-y` or `-p landscape` the text and the links
move and the views don't, and a link goes to the wrong place. poroff's
dpost moves the view as the page is moved, as dpdf does; under the
default options it writes heirloom's numbers.

Tests: `view-moved`, `view-landscape`.

### Moving pages, in dpdf (PLAN.md, Phase 17.15, #1a)

poroff's dpdf obeys two of groff's gropdf's commands, `x X pdf:
pagename` and `x X pdf: switchtopage`, so a table of contents set last
can be shown first; bookmarks follow their pages' new order. The rest
of `x X pdf:`, and all of it in dpost, is passed over, as heirloom's
dpost passes it over. `-mpdf` is poroff's own macro package.

Tests: dpdf's `pages-move`, `pages-move-o`, `pages-bad`; troff's and
nroff's `tmac-pdf`.

## troff

### `.output`'s characters outside ASCII (PLAN.md, Phase 17.15)

heirloom's troff means `.output` to write them as multibyte
characters, but writes the low byte of each (`é` as the byte 351
octal, a curly quote as 034). poroff writes them in UTF-8, so that a
PDF's title and bookmarks (`-mpdf`) keep them. `\!`'s text is as
heirloom's.

Test: troff's `tmac-pdf`.

### Roman numerals of 40000 or more (PLAN.md, Phase 7.1, #1c)

heirloom's troff puts numbers up to 39999 in roman numerals with its
own letters for the thousands (4000 is `mw`, 39999 is `zzzmzcmxcix`).
Beyond that its letters run out: it cuts the numeral at the first
letter missing (40000 is `z`, 50000 is nothing), and from 100000 up it
reads past their end. poroff puts a number of 40000 or more, or -40000
or less, in decimal, with groff's error, "register value N is beyond
range representable in 'i' format" (groff's own limit is 4000).

Test: `TroffRegsTest`.

### The most negative number in decimal and roman (PLAN.md, Phase 7.1, #2b)

heirloom's troff puts -2147483648 as garbage (`-./,),(-*,(` in decimal,
`-x` in roman), since its negation overflows. poroff puts it as it is,
as groff does (in roman, in decimal with the error above).

Test: `TroffRegsTest`, `TroffNumTest`.

### Renaming a register to a name in its hash chain (PLAN.md, Phase 7.1, #1a)

heirloom's troff, renaming a register (`.rnn`) to a name that shares
its hash chain (`.nr a 1`, `.nr ea 2`, `.rnn ea zz`), crosses the
chain, and then looks for `a` or `ea` for ever. poroff renames it, as
groff does: `a` is 1, `zz` 2 and `ea` 0.

Test: `TroffRegsRrTest`.

### Aliases of a renamed register (PLAN.md, Phase 7.1)

heirloom's troff, renaming a register that has aliases, frees the
register's slot while the aliases still name it, so they give 0 (or
whatever register takes the slot next). poroff's aliases go on naming
the register, as groff's do (`.aln i h`, `.rnn h j`: `\ni` is `\nj`).

Test: `TroffRegsRrTest`, `TroffNumTest`.

### Renaming a register to its own name (PLAN.md, Phase 7.1, #4a)

heirloom's troff removes a register renamed to its own name
(`.rnn k k`), leaving it in its hash chain; poroff leaves it as it is,
as groff does.

Test: `TroffRegsRrTest`.

### A local alias of a global register (PLAN.md, Phase 7.1, #2a)

heirloom's troff, making a macro's local register an alias of a global
one (`.lnr s 1`, `.aln s g`), looks for the global in the macro's own
table, reading past it, and gives 0. In poroff the alias gives the
global's value. groff has no local registers.

Test: `TroffRegsRrTest`.

### Removing a local alias (PLAN.md, Phase 7.1, #3a)

heirloom's troff, removing (`.rr`) a macro's local alias that has a
global register of the same name, clears that global, which then
gives 0 for good. poroff removes the local alias alone, leaving the
global visible, as the manual says `.rr` of a local register may do.
groff has no local registers.

Test: `TroffRegsRrTest`.

### Free registers after removing aliases (PLAN.md, Phase 7.1)

heirloom's troff never takes a link from a register when one of its
aliases is removed (`.rr`) or made an alias of something else, so the
register, once removed, keeps its slot, and `\n(.R` stays one lower.
poroff frees it.

Test: `TroffRegsRrTest`.

### Macros kept after their aliases are made anew (PLAN.md, Phase 7.2, chunk 1)

heirloom's troff, making a name that is an alias an alias of something
else (`.als`), or renaming something to it (`.rn`), clears the old
alias without taking a link from what it named, so that, once removed,
keeps its text for good and `.pm` goes on counting it (`.als p p`
twice, then `.rm p`). poroff lets it go, as it does for `.rr`.

Test: `TroffMacrosTest`.

### Renaming a macro to its own name (PLAN.md, Phase 7.2, #3a)

heirloom's troff empties a macro or string renamed to its own name
(`.rn x x`), which then drops out of `.pm`; poroff leaves it as it
is, as groff does.

Test: `TroffMacrosTest`.

### Appending to a macro or string (PLAN.md, Phase 7.2, #1a, #2a)

heirloom's troff, appending to a macro or string (`.am`, `.as`),
leaves a hidden character where the old text and the new meet, which
`.substring`, `.index` and `.chop` count: after `.ds s ab` and
`.as s cd`, `.substring s 1 2` gives "b", `.index` of "bc" -1, and it
takes three `.chop`s to cut "cd". poroff's text has no such joint, and
gives "bc", 1 and two, as groff does. `.pm` counts its space from one
position fewer. A watched macro or string appended to is reported with
its whole new text, where heirloom's troff gives the text before.

Test: `TroffMacrosTest`.

### `\(ul` and `\-` in a watch message (PLAN.md, Phase 7.2, #4a)

heirloom's troff shows `\(ul` and `\-` in the text of a watch message
(`.watch`) as `?`, comparing the wrong variable with their codes;
poroff shows `_` and `-`, as the code means to.

Test: `TroffMacrosTest`.

### The watch message of `.als` (PLAN.md, Phase 7.2, #5a)

heirloom's troff gives `.als i j`'s watch message its words out of
order, "als: creating alias  to macroi j"; poroff's is "als: creating
alias i to macro j" ("to local string j" and so on, as `j` is).

Test: `TroffMacrosTest`.

### `.index` of a string that overlaps itself (PLAN.md, Phase 7.2, chunk 2, #1a)

heirloom's troff makes the table of its search one place off, so
`.index` misses a match whose start recurs in it: `aab` in `aaab`
gives -1, and in `aaabaab` 4. poroff gives the first match, 1 in both.

Test: `TroffMacrosEditTest`.

### Watching `.da` (PLAN.md, Phase 7.2, chunk 2, #2a)

heirloom's troff gives no watch message for `.da` to a diversion that
has a text. poroff gives one at the diversion's end, "diversion x
redefined to "…"", with the whole text, as for `.am`.

Test: `TroffMacrosEditTest`.

### `.evc` of the current environment (PLAN.md, Phase 7.2, chunk 3, #1a)

heirloom's troff copies the current environment's saved copy, as it
was when last switched from, so in environment 0 `.ll 4i` then
`.evc 0` gives the old line length back. poroff, as groff does, leaves
the environment as it is.

Test: `TroffEnvTest`.

### Numbered environments from 3 (PLAN.md, Phase 7.2, chunk 3, #2a)

heirloom's troff can't switch to an environment numbered 3 or more
that hasn't been used if the number is below the count of
environments it has added: `.ev foo` then `.ev 3` is "cannot do ev.",
and troff stops. It also adds a number used again a fresh entry when
the number is not below that count. poroff, as groff does, looks the
number up first and adds it only if it isn't there.

Test: `TroffEnvTest`.

### Messages of `.ev` and `.evc` (PLAN.md, Phase 7.2, chunk 3, #3b)

heirloom's troff says nothing at `.ev` with the push-down list empty,
or at `.evc` of an environment that doesn't exist. poroff gives
groff's errors, in troff's form: "environment stack underflow" and
"cannot copy from nonexistent environment 'x'".

Test: `TroffEnvTest`.

### Non-ASCII input after a character above 1FFFFFH (PLAN.md, Phase 7.3, chunk 1)

After a byte sequence for a code above 1FFFFFH (`F8 88 80 80 80`),
heirloom's troff refuses every later non-ASCII sequence at its first
byte, being misled by the code that sequence left behind: `é` gives
two "illegal byte sequence" messages and "C)". poroff, as groff does,
reads `é` (decision 11).

Test: `TroffInputTest`.

### Line numbers after `.so` with text after the name (PLAN.md, Phase 7.3, #1a)

heirloom's troff, given `.so file junk`, counts the newline that ends
that line as the first of `file`, so messages and `\n(.c` give
`file`'s lines one too high, and the lines of the file that did the
`.so` one too low from then on. poroff counts that newline in the file
it ends, as groff does. The text after the name is still ignored;
groff takes it as part of the name.

Test: `TroffInputTest`.

### `.de` after `.lds` with no name (PLAN.md, Phase 7.3, chunk 2)

heirloom's troff, after `.lds` with no name, still has the request's
"local" flag set at the next request that makes a macro or string
(`.de`, `.am`, `.ds`, `.as`, `.als`): inside a macro, a `.de` then
refuses to make a local macro ("refusing to create local macro y")
and reads the definition's lines as requests. poroff defines the
macro, as the `.de` alone would (decision 11). groff has no `.lds`.

Test: `TroffCopyTest`.

### `\V(xx` (PLAN.md, Phase 7.3, #2a)

heirloom's troff takes `\V(xx` as the variable named `(x`, followed by
the text `x`. poroff, as groff does, takes the variable `xx`.

Test: `TroffCopyTest`.

### An empty argument before `]` in `\*[...]` (PLAN.md, Phase 7.3, #3a)

heirloom's troff gives `\*[s a ]` two arguments, the second empty, and
`\*[s ]` one. poroff, as groff does, gives them one and none.

Test: `TroffCopyTest`.

### `.shift` past the arguments (PLAN.md, Phase 7.3, #4a)

heirloom's troff ignores `.shift n` when n is more than the number of
arguments. poroff, as groff does, leaves none.

Test: `TroffCopyTest`.

### Malformed `\n` and `\$` (PLAN.md, Phase 7.3, #5a)

heirloom's troff takes `\n x` as `\nx`, and makes a number of any
characters after `\$`: `\$[1x]` is argument 82, `\$[]` is `\$0`, and
`\$(1` at a line's end takes the newline as its second digit. poroff,
as groff does, gives groff's errors ("a space character is not
allowed in an escape sequence argument", the same for a newline,
"invalid positional argument number in copy mode '1x'", "empty escape
sequence argument") and interpolates nothing, dropping the space and
keeping the newline.

Test: `TroffCopyTest`.

### `.escoff`'s message (PLAN.md, Phase 7.3, #6a)

heirloom's troff puts a newline in "Invalid character 'c' for
.escoff", before "; line N, file F". poroff's message is on one line.

Test: `TroffCopyTest`.

### The most negative number divided by -1 (PLAN.md, Phase 7.3, chunk 3, #1a)

heirloom's troff dies of SIGFPE (status 136) on an expression dividing
the most negative 64-bit number by -1
(`.nr c (0-9223372036854775807-1)/(0-1)`). poroff's quotient wraps to
that number again, which is then too big for a register: "arithmetic
overflow" (if the `number` warning is on), and with `xflag` 0 the
register gets 0, its low 32 bits; with `xflag` set it is left as it
was. groff 1.25 saturates instead, with "integer value saturated".

Test: `TroffNumTest`.

### `.nop` with nothing after it (PLAN.md, Phase 7.4, chunk 1, #1b)

heirloom's troff pushes back the newline of a `.nop` with nothing
after it, and reads it as a blank text line: `a`, `.do nop`, `b` sets
a blank line between `a` and `b`. poroff, as groff 1.25.0 does, just
ends the line there, and sets `a b`.

Test: `TroffMainTest`.

### `.if f` (PLAN.md, Phase 7.4, chunk 2, #1b)

heirloom's manual says `.if fF` accepts the rest of the line if the
floating-point expression F is greater than 0, with `xflag` set, but
heirloom's troff reads F as an integer expression and tests a
floating-point value it never sets, so `.if f` is always false and
`.if !f` always true. poroff does what the manual says:
`.if f0.3+0.3>0.5` is true. groff 1.25.0 has no `f` condition.

Test: `TroffCondTest`.

### Long strings in a comparison (PLAN.md, Phase 7.4, chunk 2, #2b)

heirloom's troff keeps at most 1279 characters of the first string of
a comparison (`.if 'a'b'`). The rest of it is read as the second
string, with a warning of a missing delimiter, so two equal strings
longer than that compare unequal. poroff, like groff 1.25.0, has no
limit.

Test: `TroffCondTest`.

### `.el` after more than one `.ie` (PLAN.md, Phase 7.4, chunk 2, #3b)

heirloom's troff keeps only the last `.ie`'s result for `.el`. poroff
keeps a stack of them, as groff 1.25.0 does: each `.ie` pushes and
each `.el` pops, and an `.el` with none left is false. They differ
only when the `.el`s don't come in the stack's order. After `.ie 0 A`,
`.ie 1 B`, `.el C`, `.el D`, heirloom sets B, and poroff and groff
set B and D. A macro with its own `.ie` and `.el`, called between an
outer `.ie 0` and its `.el`, loses the outer `.el` in heirloom, but
not in poroff or groff. The stack is what troff's manual describes
("ie-el pairs may be nested"), and what heirloom had until 2015.

An `.ie` with no `.el` stays on poroff's stack, for the next `.el` to
take, where heirloom's next `.ie` or `.el` forgets it. Five such
`.ie`s in heirloom's macro packages are `.if`s in poroff's (below).
An `.el` with no `.ie` left is warned of under the class `el` (16),
as heirloom did before 2015; heirloom now says nothing.

Tests: `TroffCondTest`, `test/cases/troff/el-warn`.

### The macro packages' `.ie`s with no `.el` (PLAN.md, Phase 7.8, chunk 2, #2)

`doc.in`'s `aT` and `Ft`, `doc-common`'s `Dt`, and `mmn`'s and
`mmt`'s `RD` each have an `.ie` that no `.el` follows. In poroff's
packages they are `.if`s, which mean the same, so that poroff's stack
of `.ie`s (above) doesn't give them to a later `.el`: in mdoc, `.It`
would read its arguments twice. Each is marked with a comment.

Test: `test/cases/troff/mdoc-tag`.

### pm's `.EQ I` (PLAN.md, Phase 7.8, chunk 2)

`pm`'s `EQ` sets `EE` with an `.if` and an `.el`, where an `.ie` was
meant, so heirloom's `.el` takes whatever `.ie` ran last, and `.EQ I`
sets `EE` wrongly or not at all. In poroff's `pm` the `.if` is an
`.ie`, marked with a comment.

Test: `test/cases/troff/pm-eq`.

### A bare `.while` (PLAN.md, Phase 7.4, chunk 3, #1b)

heirloom's troff copies a bare `.while`'s newline as the loop, whose
condition then reads past it: the next line of the input is eaten,
and under `.warn` the message names the request with a control-K
byte. poroff, as groff 1.25.0 does, says "while: missing argument"
under the `missing` class and goes on with the next line.

Test: `TroffLoopTest`.

### `.ab`'s status, and a bare `.ab` (PLAN.md, Phase 7.4, chunk 4, #1b)

heirloom's troff exits with status 0 after `.ab`, and a bare `.ab`
writes "troff: User Abort; line n, file f" and then an empty line.
poroff, as groff 1.25.0's troff does, exits with status 1, and a bare
`.ab` writes nothing. `.ab` with a message writes it as before.

Test: `TroffStreamsTest`.

### `.rd` in a macro (PLAN.md, Phase 7.4, chunk 4, #3b)

When `.rd`'s input ends, heirloom's troff pops its frame and then the
one below it, so in a macro the rest of the macro is lost. poroff,
as groff 1.25.0 does, goes on with the macro.

Test: `TroffStreamsTest`.

### Bytes that aren't UTF-8 in `.rd`'s input (PLAN.md, Phase 7.4, chunk 4, #4b)

heirloom's troff decodes `.rd`'s input with `mbtowc` on the bytes
read so far, so a bad byte is gathered with up to five after it, and
those bytes are lost: `A\377abcdefgh` reads as `Aefgh`. poroff decodes
it as heirloom decodes a file, with the same messages: the bad byte
is dropped and the rest read on, `Aabcdefgh`.

Test: `TroffStreamsTest`.

### Non-ASCII in `.sy` and `.pso` (PLAN.md, Phase 7.4, chunk 4, #5b)

heirloom's troff gives the shell each character's low byte, so `é`
reaches it as the byte E9. poroff, as groff 1.25.0 does, gives it
UTF-8.

Test: `TroffStreamsTest`.

### An alias of an alias (PLAN.md, Phase 7.4, chunk 5, #1b)

heirloom's troff, given `.als B2 B1` where `B1` is an alias already,
makes `B2` an alias of the name `B1`, so `.rm B1` leaves `B2` naming
nothing ("no such request" under `mac`). poroff, as groff 1.25.0
does, makes `B2` an alias of the text `B1` names, so it outlives
`B1`.

Test: `TroffStringsTest`.

### An unterminated `\w` (PLAN.md, Phase 7.5, chunk 1, #1a)

heirloom's troff ends `\w'abc`, with no closing delimiter, at the
line's newline, and then reads the width after that newline. So
`.nr a \w'abc` finds its line ended before the number and leaves `a`
as it was. The width becomes text, with the next line joined onto it.
groff 1.25.0 sets `a` to the width, but then loses the next line.
poroff puts the newline back after the width: `a` gets the width, and
the next line is read as itself. In a text line, `x \w'ab` ends where
the line does. The "delimiter missing" warning is unchanged (`-w
delim`).

Test: `TroffWidthTest`.

### `.if F` of a font that isn't mounted (PLAN.md, Phase 7.5, chunk 1, #2b)

heirloom's troff tests a font by mounting it at the next free
position. So `.if F CI` mounts CI, which puts up `\n[.fp]` and puts an
`x font` line in the output even if CI is never used. `.if F QQ`, for
a font that isn't there, writes "Can't load font" each time it is
tested. poroff, as groff 1.25.0 does, only answers. The font counts
if it is mounted, or if its font file can be read. Nothing is mounted
and nothing is written.

Test: `TroffWidthTest`.

### `.ft` and `\f` of a font that isn't there (PLAN.md, Phase 7.5, chunk 1, #3b)

heirloom's troff, failing to mount the font at the next position,
tries to mount it at position 0 from the same file, and so writes
"Can't load font" twice. poroff writes it once, as groff 1.25.0
writes its error once.

Test: `TroffWidthTest`.

### A negative `.ss` or `.minss` (PLAN.md, Phase 7.5, chunk 3, #1b)

heirloom's troff keeps only a space size's low seven bits, so `.ss -5`
makes spaces of 123/36 em, and `.minss -4` a minimum of 124/36.
poroff, as groff 1.25.0 does, ignores a negative size, the word
space's and the sentence space's (`.ss N M` under `-x`) each on its
own. Under `-w range` it writes "ignoring negative space size -5",
or "sentence space" or "minimum space" in place of "space".

Test: `TroffFillTest`.

### `.brnl` and `.brpnl` with a bad number (PLAN.md, Phase 7.5, chunk 3, #2b)

heirloom's troff, given a number it can't read or a negative one,
takes `.brpnl`'s value for either request (its code reads `p ? brpnl
: brpnl`). So `.brpnl 3` then `.brnl x` makes `.brnl` 3. In poroff
each request keeps its own value, as the code meant. groff has
neither request.

Test: `TroffFillTest`.

### A relative tab stop after a right or centred one (PLAN.md, Phase 7.5, chunk 4, #1b)

heirloom's troff, reading `.ta 1i 2iR +1i`, adds the previous entry
with its `R` bit to the relative stop, so the stop comes out as 0 and
ends the table there: `.tabs` shows `72000u 144000uR`. poroff, as
groff 1.25.0 does, adds only the previous stop's distance, so the
third stop is at 3i.

Test: `TroffTabsTest`.

### A field's size (PLAN.md, Phase 7.5, chunk 4, #2b)

heirloom's troff reads at most nine pad characters and 512 characters
of a field. Past that it stops reading the field, sets the rest as
text, and may write "zero field width.". poroff, as groff 1.25.0 does,
reads a field to its end whatever its size.

Test: `TroffTabsTest`.

### A right or centred tab's text (PLAN.md, Phase 7.5, chunk 4, #3b)

heirloom's troff aligns at most 509 characters of the text after a
right or centred tab, and sets the rest after them as ordinary text.
poroff, as groff 1.25.0 does, aligns the whole text up to the next
tab, leader or newline.

Test: `TroffTabsTest`.

### `.ta` with nothing after a `T` (decision 11)

heirloom's troff, reading `.ta 1i T`, repeats an entry of its table
that was never set (a read of memory it hadn't written). poroff, as
groff 1.25.0 does, ends the table at the `T`, so `.tabs` shows
`72000u`.

Test: `TroffTabsTest`.

### `.lpfx` with a leading quote (decision 11)

heirloom's troff, reading `.lpfx "x`, skips the quote by going on to
the prefix's second entry, so its first is never set: the prefix
begins with whatever memory held there, which `.tm \n[.lpfx]` shows
and which set garbage motions, or crashed, in longer documents.
poroff leaves the quote out, so the prefix is `x`.

Test: `TroffHyphTest`.

### `.hcode` of a digit, then a word to hyphenate (decision 11)

heirloom's troff, after `.hcode 0a`, hyphenating a word with `0` in
it at its end, takes the `0` for a capital letter to look up its
suffixes and reads outside its suffix table: built with `-O2`, it
crashed. poroff finds no suffixes for a code outside a to z, and the
digrams break the word (`Under0stand-ing`).

Test: `TroffHyphTest`.

### `.hcode` of a letter to a special character (decision 11)

heirloom's troff, after `.hcode a\(:a`, looks up the digram tables
with a code outside a to z for each `a`, reading outside the tables.
poroff's tables give no break for such a code. On TroffHyphTest's
paragraph the two set the same (`ac-commodating`), but where heirloom
breaks such a word elsewhere depends on what lies past its tables.

Test: `TroffHyphTest`.

### `.hcode` to special characters, and `.hw`

heirloom's troff converts an `.hcode`'s code from 128 to Unicode
twice when it compares words (`maplow`), taking the Unicode code the
first gives for a troff one. After `.hcode x\[adieresis]
y\[odieresis] z\[udieresis]` and `.hw prex-lude`, at `.ll 0.3i`, it
breaks none of "prexlude", "prezlude" and "preylude", not even the
word it was given. poroff converts once, as heirloom does when it
decides what is a letter, and breaks "prexlude" alone, as `prex-lude`.

Test: `TroffGlyphsTest` (`hw.tr`, and `hw2.tr` with `.hcode é\[eacute]`).

### `\N` of a code below 32 (decision 11)

heirloom's troff, given `\N'0'` to `\N'31'` on a font from an AFM
file, reads before the start of the font's table of characters, and
crashed. poroff takes such a character for one not on the font: it is
as wide as a space, and is put out as `N0` and so on.

Test: `TroffGlyphsTest` (`n0.tr`).

### `\N` of a negative code (PLAN.md, Phase 7.7, chunk 1, #3b)

heirloom's troff checks only the top of `\N`'s code, so `\N'-1'` is
the device's extra name (`Chy` in the ditroff), `\N'-2'` its last
name, and lower codes are other characters and then garbage motions
(after `\N'-300'` it puts out `V-8376607`). poroff, as groff does,
gives an error, "negative character code in \N: -1", and sets
nothing.

Test: `TroffGlyphsTest` (`n2.tr`, `neg.tr`).

### "no glyph available" names the code (PLAN.md, Phase 7.7, chunk 1, #1b)

heirloom's troff, warning of a Unicode character no font has, prints
"no glyph available for %U", with the `%U` as it is: it is no
`printf` conversion. poroff prints the code: "no glyph available for
U+263A".

Test: `TroffGlyphsTest` (`b.tr`, `u1.tr`, `g1.tr`, their messages).

### A Unicode character on the special fonts (PLAN.md, Phase 7.7, chunk 1, #2b)

heirloom's troff, in its last search for a Unicode character, reuses
the font position as the search's result, so it looks on the first
special font and then on font 1 over and over, never on the other
special fonts. poroff looks on every font from the first special one
on, as groff looks on every special font. Only a code that a font's
Unicode table has but no glyph name gives (an OpenType font's) comes
this far, so devps's fonts don't show it.

Test: none; devps's fonts don't reach it.

### Glyph names from the Adobe Glyph List (PLAN.md, Phase 17.1, #1a #2a #3a)

heirloom's troff knows a Unicode character's glyph names only from
its own table, 845 names, so a font's `adotbelow`, say, is
never found for `ạ` or `\[u1EA1]`, and the character vanishes with a
warning. poroff asks the Adobe Glyph List too (4281 names), after
heirloom's table, so every name the table gives still means what it
did (`hyphen` is U+2011, `Delta` U+0394). Then it tries the names the
list gives any code, `uniXXXX` and `uXXXX` (`uXXXXX` past U+FFFF), so
a font's `uni1E9E` or `u1F600` is found for `ẞ` or `😀`. The same
names are read the other way, for a glyph's code: so a word holding
`\[adotbelow]` is hyphenated as one of letters, and dpdf's ToUnicode
map copies the glyph back as U+1EA1. The list's names for ASCII,
the private use area and sequences of characters are left out.
`\[uniXXXX]` is a glyph's name, as before; `\[uXXXX]` names a code.

Tests: troff's `glyph-names` and `glyph-hyphen` (test font
`test/afm/agl.afm`), dpdf's `tounicode-agl`, `RoffUnimapAglTest`.

### A character no font has (PLAN.md, Phase 17.12, the user's #4a)

heirloom's troff and nroff warn of a character no font has ("missing
glyph \[name]", "no glyph available for U+XXXX") only when the char
warnings are turned on, which they are not by default, so such a
character vanishes silently. poroff warns of it by default, once for
each name or code however often it comes, as groff does; `.warn`
starts at 131073, not 131072, and `.do xflag 3` then `.warn -char`
turns it off. The same class holds the warnings that a glyph named
by `.kernpair`, `.lhang` or `.rhang` is not in the font, which now
show by default too.

Tests: troff's and nroff's `glyph-warn`; `TroffGlyphsTest`; the cases
whose messages gained a warning (`char-*`, `uname-char`, `hang2`,
`hylang-nochar`, `kern`).

### `.bd S F N` under the default `-x` (PLAN.md, Phase 7.7, chunk 2, #1b)

`.bd S F N` emboldens a character taken from the special font while F
is the current font. heirloom's troff does this only under
`.xflag 0`. Otherwise it first moves the character onto the special
font and then tests whether that font is F, which it never is unless
F is the special font itself. poroff tests the font the character was
asked for in, as groff does. So with `.ft S`, `.bd S1 S 4` and
`\(dg` (S has no dagger), poroff puts out `f9 Cdg h3Cdg`, where
heirloom puts out `f9 Cdg`. Under `.xflag 0` the two agree. A font
found through `.fallback` is still tested as heirloom tests it.

Test: `TroffFontReqsTest` (`bd.tr`; `bdx.tr` for `.xflag 0`).

### `.lg 2` (PLAN.md, Phase 7.7, chunk 3, #1b)

`.lg 2` sets only two-character ligatures, as heirloom's manual says
and groff does. heirloom's troff also sets three-character ones, such
as `ffi` and `ffl`, and stops only at four. So with a font that has
`ff` and `ffi`, "office" under `.lg 2` is o, `ff`, i in poroff and o,
`ffi` in heirloom. devps's AFM fonts have only `fi` and `fl`, so it
shows only with an OpenType font or ligatures made by `.flig`.

Test: `TroffLigTest` (`chain.tr`).

### `\l` of a character of no width (PLAN.md, Phase 7.7, chunk 4, #1b)

`\l` draws its line by repeating a character, and divides the line's
length by the character's width to count them. heirloom's troff does
not check for a width of 0, and dies of a division by zero
(`a\l'1i` at the end of a line, whose newline becomes the character).
poroff draws nothing there and says "cannot draw a line of a
zero-width character". groff draws nothing and says nothing.

Test: `TroffDrawTest` (`lzero.tr`).

### A `\W` link over the end of a line (PLAN.md, Phase 7.7, chunk 4, #2b)

A link still open at the end of a line is written there and begun
again on the next. heirloom's troff writes it there as a `Link`
whether `\T` or `\W` began it, so a `\W` link becomes a `Link` named
from the `\T` links by its own number: another link's name, or none.
poroff writes a `ULink` with the `\W` link's own name.

Test: `TroffDeviceTest` (`anchor.tr`, `ulink.tr`, `ulink2.tr`).

### "terminates name" warnings (PLAN.md, Phase 7.7, chunk 4, #3b)

"motion terminates name" and "illegal character terminates name"
belong to `.warn`'s input class (16384), which is off by default.
heirloom's troff tests the class's constant rather than `.warn`'s
value, so it always gives them: a `\W` inside a `\T` name, for one.
poroff gives them only when `.warn` asks, as groff does.

Test: `TroffDeviceTest` (`anchor.tr`, whose messages are poroff's).

### `\D` with too few arguments (decision 11)

heirloom's troff writes the arguments a drawing should have whether
or not they were given, taking the missing ones from what an earlier
drawing left (`a\D'c'b` gives `Dc 15`), and `\D'e'` writes motions
it never set. poroff writes 0 for an argument not given.

Test: `TroffDrawTest` (`drawbad.tr`).

### An unended `\A`, `\T` or `\W` name (decision 11)

heirloom's troff reads such a name on past the end of the line,
without end, until it runs out of memory and crashes. poroff ends the
name at the newline, as an unended `\X` ends, with the "missing
delimiter" message.

Test: `TroffDeviceTest` (`anchorbad.tr`, `linkbad.tr`; `anchorlink.tr`
for a `\T` inside an anchor's name).

### A last input line with no newline (PLAN.md, Phase 7.6, chunk 4, #1b)

heirloom's troff, when the input ends without a newline, meets the
end while it reads the last word, and ends the input there. The words
before it are set, but the last word is lost, and an empty page
follows: `One line`, unterminated, sets "One" alone. A last request
is lost too: `.tm hi` prints nothing. poroff ends the last line, as
groff does, so it sets "One line" on one page and runs the request,
as heirloom does when the newline is there. A file read by `.so`
with no final newline still runs on into the next line, in both.

Test: `TroffTitleTest` (`en4`, `en6`, `en7`, `en8`: their expected
output is the reference's for the same files with a newline added).

### `-V` (PLAN.md, Phase 7.7, chunk 5, #1b)

heirloom's troff prints `Heirloom doctools troff, release 191015`.
poroff's prints `poroff troff, ` and poroff's version, `0.1.0`, say.

Test: `test/cases/troff/version`.

### "Cannot find library" (PLAN.md, Phase 7.7, chunk 5, #2b)

heirloom's troff, given `-m` of a package it can't find, prints
"Cannot find library -m<name>" and then a blank line, since the
message ends in its own newline and the printing adds another.
poroff prints the message without the blank line. The wording and the
status, 2, are the same.

Test: `test/cases/troff/m-nosuch`.

### `-r` and `-d` with a name and no value (PLAN.md, Phase 7.7, chunk 5, #3b)

heirloom's troff says "wrong options" for `-ra` or `-db` (a
one-character name and nothing after it) and ignores the option.
poroff reads it as groff does: `-ra` is `.nr a` and `-db` is `.ds b`,
with an empty value.

Test: `test/cases/troff/r-one`.

### Signals (PLAN.md, Phase 7.7, chunk 5, #4a)

heirloom's troff catches SIGHUP, SIGINT, SIGPIPE and SIGTERM, and
exits quietly with status 1. poroff catches none of them yet, so a
signal kills it, with the shell's status for the signal (128 plus its
number). This waits on pounix, which can't catch signals yet.

No test.

### `-a` and the terminal (PLAN.md, Phase 7.7, chunk 5, #5a)

heirloom's troff, under `-a`, turns off messages to the terminal
(`mesg`, a `chmod` of the tty) while it runs, and gives them back at
the end. poroff leaves the terminal alone.

No test.

### More than one `-m` with `TROFFMACS` set (decision 11)

heirloom's troff counts every `-m` as a macro file to read, but with
`TROFFMACS` set, a package that isn't found under it takes no slot of
its own (the next `-m` writes over its path), so the slots at the end
are never set, and troff later reads their garbage as file names:
`-mfoo -mbar -mm.tmac`, with only `m.tmac` found, says "cannot open
file" with a name of stray bytes, and exits 2. poroff leaves those
slots empty and reads no file for them, so it sets the document with
`m.tmac`, status 0. When only the last `-m` is not found, both say
"cannot open file" with its path and exit 2.

Test: none, as it depends on `TROFFMACS`; checked by hand on Fedora,
2026-12-11.

### Long lines in a hyphenation dictionary (PLAN.md, Phase 8.1, #1b)

heirloom's troff reads a `.hylang` dictionary's lines into 80 bytes
(the first line, the character set's, into 20), so a longer line is
read as two or more, the rest of it taken as patterns of their own; a
79-byte line also writes a byte past its buffer. poroff reads each
line whole. No upstream dictionary has a line longer than 76 bytes, so
they hyphenate the same.

Test: `test/TroffHnjDumpTest.Mod`, `test/hnj/edge.dic` (a 104-letter
pattern, and a first line longer than 20 bytes).

### Several patterns on a line of a hyphenation dictionary (PLAN.md, Phase 8.1, #2b)

heirloom's troff reads one pattern from a dictionary's line, the
first, up to the first blank (a byte up to a space), and ignores the
rest of the line. poroff reads every pattern on the line, as TeX's
`\patterns` and groff's `.hpf` do, up to a word that begins with `%`,
which ends the line as a comment. No upstream dictionary has more than
one word on a line.

Test: `test/TroffHnjDumpTest.Mod`, `test/hnj/edge.dic`.

### A letter past the BMP in a word hyphenated by a dictionary (PLAN.md, Phase 8.1, #3b)

With `.hylang`, heirloom's troff hands a word to the dictionary as
UTF-8 of at most three bytes a character, and gives up on a word with
a character above U+FFFF (`\[u1D400]`, from a font that has it): the
whole word gets no breaks. poroff splits the word at such characters
and hyphenates each part on either side on its own, as groff takes
such a character for a non-letter: with en_US,
"representational\[u1D400]ization" can break as "representa-",
"tion-" and "al\[u1D400]ization", where heirloom's can't break it.

Test: `test/cases/troff/hylang-sup` (its font, `test/hnj/sup.ttf`,
made by `tools/mkotftests`).

### `.hylang` of a directory (PLAN.md, Phase 8.1, chunk 2, #1b)

heirloom's troff opens the path `.hylang` gives and reads it as a
dictionary, so a directory, on Linux, is an empty dictionary: no
message, `\n[.hylang]` its name, the classic hyphenation off, and no
word broken. (On NetBSD it reads the directory's bytes.) poroff
refuses a directory as it does a file not found: "Can't load <path>",
`.hylang` empty, and the classic hyphenation kept, on every system;
groff refuses one too ("cannot open hyphenation pattern file").

Test: `test/cases/troff/hylang-dir`.

### An empty part between two hyphens with `.hylang` (decision 11)

With `.hylang` and `.hy 16` or 32, which hyphenate short words,
heirloom's troff hands each part of a word between hyphens and em
dashes to the dictionary, an empty one ("a--b") too, and for that one
asks malloc for a negative size and writes through the null pointer it
gets: it crashes as soon as such a word must be broken. poroff skips
an empty part, and breaks after each hyphen: "a-" and "-b". Its
buffers for a one-letter part were also a byte short; poroff's are as
long as the part needs.

Test: `test/cases/troff/hylang-empty`.

### A digit before a leading `.` in a hyphenation pattern (decision 11)

A pattern such as `1.ab`, a level before the word's start, made
heirloom's troff write a byte before its array of levels. poroff
drops that digit, which can't mean a break. No upstream dictionary has
such a pattern.

Test: `test/TroffHnjDumpTest.Mod`, `test/hnj/edge.dic`.

### A glyph named in `.kernpair`'s warnings (PLAN.md, Phase 8.2, chunk 1, #1b)

`.kernpair`, `.kernafter` and `.kernbefore` warn, under `.warn` with
its char class (1), of each glyph in their lists that is on another
font than the one named (after a `\f`, say): "glyph %C not in font
%s". heirloom's troff writes these through the C library's `printf`,
where `%C` is a wide character, not through troff's own formatter,
where `%C` names a troff character. So a glyph named by the device,
such as `\(ru`, comes out as the Unicode character of troff's internal
code for it (U+0092 for `\(ru` on devps), a byte sequence that means
nothing. poroff names it as troff's `%C` would: itself if ASCII, `\(`
and its name, or `U+XXXX`.

Test: `test/cases/troff/kernwarn`.

### The name of an OpenType font with no PostScript name (PLAN.md, Phase 8.2, chunk 1, #2b)

An OpenType or TrueType font with no PostScript name is called troff's
name for it with `.TTF` after it, in `.feature`'s messages and in the
ditroff's `x X SupplyFont`. heirloom's troff takes that name from the
two bytes of its internal code for the name, which are the name only
if it has one or two letters: `.fp 5 Feat feat.ttf` makes `~.TTF`,
or another byte, depending on how many long names came before.
poroff uses the whole name, `Feat.TTF`; for a name of one or two
letters it is the same as heirloom's.

Test: `test/cases/troff/supplyttf` (a two-letter name).

### `.feature`'s name of 1022 characters or more (decision 11)

`.feature` reads a feature's tag into a buffer of 1024 bytes, and a
tag that fills it leaves a byte unset, which is then compared.
poroff keeps the first 1022 characters.

### `.wrdspc 99` and `.wrdspc 10 101` (PLAN.md, Phase 8.2, chunk 3, #1b)

`.wrdspc lwr upr` sets the least and most word space, in percent, for
`.letcalc` 1 and 3, both together, if lwr is 0 to 99 and upr 101 to
500. heirloom's troff makes each a float divided by 100 and compares
it with the doubles 0.99 and 1.01; 0.99 as a float is a little more
than the double, and 1.01 a little less, so it refuses 99 and 101,
the limits it is written to allow. poroff compares the percents
themselves, and accepts them.

Test: `test/cases/troff/letter`.

### `.wsmark` and `.wswarn` under `.mc` (PLAN.md, Phase 8.2, chunk 4, #1b)

`.wsmark` and `.wswarn` put a character in the margin of a line
adjusted, for the ratio of its word spaces to their width. heirloom's
troff puts it in `.mc`'s margin character, which, while `.mc` is on,
is not cleared after the line: the mark then replaced `.mc`'s own
character, and stayed in the margin of the lines after, which it
doesn't describe (lines not adjusted, not warned of, or after
`.wsmark 0`), until `.mc` was given again. poroff puts the mark in the
margin of its own line only, in place of `.mc`'s character, and
`.mc`'s character on the others. Without `.mc` both are the same.

Test: `test/cases/troff/wsmc`.

### `.overrunpenalty`'s third argument with a sign (decision 11)

`.overrunpenalty p t m` sets, as its third argument, the least
overrun a line is penalized for. heirloom's troff reads it relative to
a variable it never set, so `+1` or `-2.5` give a number left over on
the stack (4273994 and 4238994 on Fedora). poroff reads it relative to
the value before, as troff's other requests do, and keeps it at 0 or
more.

Test: `test/cases/troff/overrunrel`.

### `.k` in a paragraph with `.ll` the same as `.in` (decision 11)

Under `.ad p` or `.padj`, before a line of the paragraph is out, `.k`
is a value made up for -mm: the paragraph's width so far, modulo the
line's length less the indent. heirloom's troff divides by 0 when the
two are the same, and dies of a floating-point exception. poroff gives
the paragraph's width so far.

Test: `test/cases/troff/para-kzero`.

### The room for spacing letters out under `.wscalc` (PLAN.md, Phase 8.3, chunk 4, #1b)

Under `.padj` with `.wscalc` 1 or more and `.letadj`, the cost of a
line counts how far its letters may be spaced out and closed up.
heirloom's troff adds each character's share of `.letadj`'s least
letter space (`lspmin`) to the room for spacing it out, where the most
(`lspmax`) is meant; the room is then negative or too small, the
costs wrong, and the lines broken in other places. poroff counts
`lspmax`. Without `.letadj` both are the same.

Tests: `test/cases/troff/para-letpen-calc1` to `para-letpen-calc4`,
`para-adjletpen`, `para-letshrink`.

### `.char \[name` with no `]` (decision 11)

`.char`'s `\[name]` is read up to its `]`. heirloom's troff reads on
past the line's end, where it is given newlines without end, and
hangs (its count of the name's characters overflows, which C leaves
undefined). poroff stops at the line's end, as `\[name` in text does:
nothing is defined, and the missing `]` is reported as text's is,
under the same warning.

Test: `test/cases/troff/char-eol`.

### `.pi`'s program is waited for (PLAN.md, Phase 8.4, chunk 2, #1b)

heirloom's troff starts `.pi`'s program and never waits for it, so
the program's output may come after troff has ended. poroff waits for
it when troff ends, as groff does. If the program can't be run,
heirloom's child process says "Cannot exec" and troff's output goes
into a pipe no one reads; poroff says it, and throws the output away.

Tests: `test/cases/troff/pi`, `pi-late`, `pi-quoted`, `pi-noexec`.

### `.lc_ctype` is a label (PLAN.md, Phase 8.4, chunk 2, #2b)

poroff reads its input as UTF-8 under every locale (decision 3).
`.lc_ctype`'s name is written in the output and given by
`\n[.lc_ctype]` as heirloom's troff does, with a warning if it names
a codeset other than UTF-8 (`en_US.ISO-8859-1`); a name with no
codeset (`en_US`, as `-mg` sets, or `C`) gets none (Phase 15.2's
#1b). heirloom's troff, after `.lc_ctype C` or another
locale that isn't UTF-8, reads its input as bytes; and it leaves
`\n[.lc_ctype]` as it was for a locale that isn't installed, which
poroff can't tell.

Test: `test/cases/troff/lc_ctype-label`.

### `-mpm` and its `pm` (PLAN.md, Phase 16.2, chunk 2)

`-mpm`'s `.pi` pipes troff's output through `pm`, as heirloom's
does, and only under troff: under nroff, poroff's `tmac/pm` doesn't
run it, so `nroff -mpm` gives nroff's output unpaged, where heirloom's
`pm` crashes on nroff's output and nroff gives nothing. `IZ`'s `.fp 1
R` line has spaces where heirloom's has tabs, which heirloom's troff
reads as a font's name, so poroff's troff says nothing where
heirloom's says "Can't load font". The [pm](#pm) section has the
rest.

Tests: `test/cases/troff/pm-eq`, `test/cases/nroff/pm-eq`.

### `-mm`'s table of contents (PLAN.md, Phase 17.16, #3a)

heirloom's `-mm` prints `\f3` before the row of dots in each entry of
its `.TC`, and `\fP` after it, as text: its `mmt` has a backslash too
many. poroff's makes them the font changes they were meant to be, so
neither is printed. nroff's `-mm` has no such fault.

Test: `test/cases/troff/tmac-mm`.

### The length of `legal` paper (PLAN.md, Phase 17.18)

`.papersize legal` and `.mediasize legal` give US legal paper, 8.5 by
14 inches. heirloom makes it 992 points long, 13.8 inches, where it is
1008.

Test: `test/cases/troff/papersize-legal`.

### `.ne` before the first page (PLAN.md, Phase 17.17, #1a)

If a document's first request that needs a page is `.ne`, and a trap is
set at the top of the page, as every macro package sets one, heirloom's
troff takes that trap for the foot of a page. The text up to the next
page is then set on no page and lost: a short document prints nothing.
poroff begins the first page there, as groff does.

Test: `test/cases/troff/ne-first`.

### `\\` in a `\!` line of a diversion (PLAN.md, Phase 17.17, #3a)

In a diversion, heirloom's troff makes `\\` a printed backslash, as
groff does, but it does so in a line begun by `\!` too, where groff
gives the escape character. A request put in a diversion that way, to
read a register when the diversion is output, never reads it. poroff
follows groff. This mends, in the macro packages:

- `-mm`'s labelled equations in `.DS CB`, printed with
  `n(.lu` and the like in place of the space before the label;
- `-mm`'s cover sheet (`.CS`), whose parts were set over each other;
- the space `-mm` leaves between references when `Ls` is set;
- `-me`'s floating keeps (`.(z`), which lost their first line when
  they went to the top of a page.

Tests: `test/cases/troff/transparent-escape`, `tmac-mm-eq`,
`tmac-mm-memo`, `tmac-me-float`, `tmac-me`, `tmac-me-modules`; nroff's
`tmac-mm-memo`, `tmac-me`, `tmac-me-modules`.

### `-mm`'s `.MT` and its cases (PLAN.md, Phase 17.17, #3a)

Under `-mg`, heirloom's `.MT 0` and `.MT 1` print requests of their own
as text (`.ds >8 ++++++++`), and with or without it the cover sheet
prints the charging and filing cases given to `.TL` with `+` for each
comma and space (`1234+5678++++++++`). poroff's prints each case on a
line of its own, as was meant, and nothing else.

Tests: `test/cases/troff/tmac-mm-memo`, `tmac-mm-memo-mg`, and
nroff's of the same names.

### A table in a footnote of `-mm` (PLAN.md, Phase 17.17, #2a)

tbl keeps each row of text blocks in one piece with `.ne`, which
heirloom's `-mm` loses in the diversion it keeps a footnote in. A note
that goes on to the next page could then break inside a row, and a row
left over whose height was one line was lost. poroff's `-mm` keeps
`.ne` with the note's text, so the note breaks between rows.

Tests: `test/cases/troff/tmac-mm-notetable`, and nroff's.

### A line that begins with an escape, under `-mg` (PLAN.md, Phase 15.3, #3b)

Under groff's ways (`-mg`, whose `.cp 0` sets them), a line that
begins with an escape troff takes as it reads (`\f`, `\s`, `\k`,
`\R`, `\H`, `\S`, `\z`, `\p` and the like) is text, though a control
character follows the escape, as groff reads it: `\f[CR].SH` sets
".SH" in the font CR. heirloom's troff reads such a line as a
request, so the text is lost and the macro runs. pandoc's and podoc's
ms output writes such lines, for code that begins with a period. An
escape that is replaced by text (`\*`, `\n`, `\E`) is read through
as both groff and heirloom read it, and without `-mg` poroff reads
the line as heirloom does.

Tests: `test/cases/troff/escbol-groff`, `escbol`;
`test/cases/nroff/escbol-groff`, `escbol-mg`, `escbol`.

## nroff

### `-Tansi` (PLAN.md, Phase 17.4)

`-Tansi` is poroff's own: heirloom has no `tab.ansi`. It reads text
as `-Tlocale` does under a UTF-8 locale, and writes bold and italic
as ANSI SGR codes (`\033[1m` and `\033[22m`, `\033[3m` and
`\033[23m`), as groff's grotty does, in place of overstriking and
underlining, with `\033[0m` at the end. Four things differ from the
other tables, which keep the C's way:

- Punctuation is italic too: the C puts what is not a letter or a
  digit in the underline font back in font 1, so that `_` is not put
  under it; under `-Tansi` it stays italic.
- `.cu`'s text is underlined, by `\033[4m` and `\033[24m`, and not
  italic, its words and the spaces between them alike: the C writes
  the spaces as underscores (`.ul` and `\fI` stay italic). The line
  is laid out as the C lays it out.
- `\X'SetColor:...'`, which the color macros' `.CL` writes and dpost
  reads, sets the text's color, where the C passes it over. A name of
  dpost's `color.ps` (`red`, `green`, `yellow`, `blue`, `magenta`,
  `cyan`, `white`, `black`, in any case) is SGR's 30 to 37, and a
  background after it (`red on blue`) 40 to 47; `black` is the
  terminal's own color (39, 49), which `.CL` with no arguments sets
  back to, since a terminal may be light on dark. As in dpost, a name
  it doesn't know is black, and a pair with one it doesn't know white
  on black. `r g b rgb`, `h s b hsb` and `c m y k cmyk` are 24-bit
  colors (`\033[38;2;r;g;bm`), on the terminal's background; any
  other value, PostScript for dpost, is passed over.
- Each line turns its bold, italic and color off at its end, and the
  next line turns them on again, so every line stands alone: a pager
  starting on a later line, `grep` or `head` shows it right.

To keep the codes through `col`, give it `-p` (poroff's col reads a
whole control sequence, [above](#control-sequences-planmd-phase-174)).

Tests: `nroff/ansi-fonts`, `ansi-cu`, `ansi-color`.

### A terminal table that ends early (decision 11)

heirloom's nroff reads past its buffer when a `tab.*` file ends
inside its last entry, or before the 25 fields of its header: a
table of `x`, a newline and `charset` was read on Fedora as an empty
table, status 0, from what lay past the buffer. poroff calls such a
table curdled, "device table apparently curdled", status 1.

Test: `test/TroffTermTest`.

### `\[]` (PLAN.md, Phase 9.1, chunk 3, #1b)

heirloom's nroff reads `\[]` as `\(` is, so the two characters after
it are taken as a name: `a\[]xyz` warns of a missing glyph `\[xy`
and sets `az`. poroff, like groff, reads nothing after it, warns of a
missing glyph `\[]` under `.warn +char`, and sets `axyz`.

Test: `test/TroffTerminalTest` (`b.tr`).

### `\[name` with no `]` (PLAN.md, Phase 9.1, chunk 3, #2b)

When the name of `\[name` ends at a blank or the end of the line with
one or two characters read, heirloom's nroff takes it as if the `]`
were there, without a word: `c\[em d` sets an em dash. poroff sets
the same, but warns that the `]` delimiter is missing, under `.warn
+delim`, as it and heirloom already do for longer names.

Test: `test/TroffTerminalTest` (`b.tr`).

### `\w` and the `sb` register (PLAN.md, Phase 9.1, chunk 3, #3b)

heirloom's nroff doesn't start `sb` at 0 in each `\w`, so a `\w` that
goes no lower than the base line leaves the last one's: after
`\w'\v'1v'x'`, `\w'x'` leaves `sb` at -40. poroff starts it at 0, as
heirloom's troff and groff do.

Test: `test/TroffTerminalTest` (`b.tr`).

### The font of characters outside ASCII (PLAN.md, Phase 9.1, chunk 3, #4b)

heirloom's nroff drops the font of a character outside ASCII (UTF-8
text, `\[uXXXX]`, `\[charNNN]`) and of `\C'x'` and `\[x]`, since it
stores the character in a type too small to hold the font: `\fBé\fP`
isn't bold. poroff keeps the font, as groff does.

Test: `test/cases/nroff/term-font-utf8`.

### Underlining characters outside ASCII (PLAN.md, Phase 9.2, #1c)

nroff sets italic, its underline font, as underlined, and underlines
only letters and digits: other ASCII characters in it are set in font
1. For characters outside ASCII its test is their place among its
codes, below a `__` in the terminal's table or, as no table has one,
below 1024, so that on `-Tlocale` é, ü and İ wouldn't be underlined
and Ο, ж and emoji would be. heirloom never shows this, since it drops
the font of those characters (#4b, above), and so underlines none of
them. poroff underlines every character outside ASCII in italic, as
groff does; ASCII's characters keep the rule, even when they come as
codes outside the table (`\[char39]`, an `'` in the man pages).
Six documents of `make compare`'s nroff corpus differ only so: podoc's
`edges.ms`, `emoji-widths.ms`, `ms-features.ms`, `ms-pdf.ms` and
`unicode-case.ms`, and groff's `meintro_fr.me`.

Tests: `test/cases/nroff/term-ul-utf8`, `term-font-utf8`.

### `\N` with a negative code (PLAN.md, Phase 9.1, chunk 3, #5b)

heirloom's nroff checks only that `\N`'s code isn't past its table,
so a negative code is one of the table's names counted from the end,
or another character: `x\N'-5'` sets `x#` on `-T37`. poroff gives an
error, "negative character code in \N: -5", and sets nothing, as its
troff does (Phase 7.7, chunk 1, #3b) and as groff does.

Test: `test/TroffTerminalTest` (`b.tr`).

### `.do` in a pic picture (PLAN.md, Phase 9.1, chunk 4, #2b)

heirloom's nroff ends a picture of `pic -n`'s at a `.do` inside it,
drawing its corners at the next line, but then reads the `.do` as a
request named `do`, which there is none of, so the request it names
is never run: `.do ds s done` in a picture leaves `s` empty. poroff
ends the picture in the same way and runs the `.do` too, as it does
out of a picture, and as groff does.

Test: `test/TroffNroffOutTest` (`pic3.tr`, its expected output the
reference's changed by `tools/mknroffout`).

### A `.char` name after `.rchar` (PLAN.md, Phase 9.1, chunk 5, #1b)

A name `.char` added stays a character after `.rchar` removes its
definition. heirloom's nroff then writes it, under `-Tlocale` and the
tables with UTF-8, as the Unicode code 0, a NUL byte: after `.char
\[xx] [XX]` and `.rchar \[xx]`, `Now \[xx] and` sets `Now`, a NUL,
and `and`. poroff writes nothing for it, as heirloom's troff and
groff do (groff also warns that `xx` is not defined).

Tests: `test/cases/nroff/char-basic`, `char-misc`.

### `\[uXXXX]` and `\[charNNN]` (PLAN.md, Phase 9.1, chunk 5, #2b)

heirloom's troff and nroff read `\[uXXXX]` (four hex digits) and
`\[charNNN]` only under groff's emulation, `.nr .g 1` after `.do
xflag 3`, and troff's `\[charNNN]` only up to 127. Otherwise they are
names no font has, and nothing is set: `a\[u00E9]b` gives `ab` (troff
moving by a width it draws nothing in). poroff reads them always, as
groff does: `\[u00E9]` and `\[char233]` are é, as `\U'e9'` and
`\N'233'` are. `\[uXXXX]` takes four to six hex digits (`\[u1F600]`
is `\U'1F600'`; a font's glyph named `u1D400` is still found by its
name first), and `\[charNNN]` up to 255 is the Latin-1 character.
Lowercase hex digits are still taken, as heirloom takes them, where
groff takes only uppercase ones.

Tests: `test/cases/troff/uname-char`, `char-unicode`, `kernpair`;
`test/cases/nroff/uname-char`, `char-unicode`, `kernpair`,
`hylang-nochar`, `hylang-sup`, `term-font-utf8`;
`test/TroffGlyphsTest`, `TroffTerminalTest`, `TroffNroffOutTest`.

### troff's differences, in nroff

The differences listed above for troff that are not about its
typesetter hold for nroff too, and its cases show them again:
`test/cases/nroff` has a copy of every input of `test/cases/troff`,
and those marked `.differs` there (`char-eol`, `el-warn`,
`hylang-dir`, `hylang-empty`, `lc_ctype-label`, `m-nosuch`,
`para-kzero`, `pm-eq`, `r-one`, `version`, `escbol-groff`) are marked
here too. One
more shows a troff difference only in nroff: heirloom's nroff crashes
on `.lpfx "\-` (`test/cases/nroff/hang2`), the uninitialised prefix
of "`.lpfx` with a leading quote", above.

In the corpus, upstream's own manual set by nroff (`doc/troff`,
`tbl -Tlocale doc.tr | nroff -Tlocale`) shows "A relative tab stop
after a right or centred one", above: its table of input names sets
`.ta .25iC .5i +.55i 3.25iC +.25i +.55i`, heirloom's nroff ends the
table at `+.25i`, and poroff puts the last two stops at 3.5i and
4.05i, as groff 1.25.0 does.

## eqn

### `-d` with no delimiters (decision 11)

heirloom's eqn reads `-d`'s two delimiters as the option's third and
fourth bytes, whether they are there or not: after a bare `-d` it
reads past the argument, into the next one (on Fedora, `eqn -d
file` takes the delimiters from `file`'s first letter). poroff
reads a missing delimiter as none, so `-d` alone turns in-line
equations off.

Test: `eqn/dempty`.

### The file named in an error at end of input (decision 11)

When the input ends inside an equation (a `define` with its quote
unclosed, say), heirloom's eqn has already closed the last file and
names it "(null)" in the error's "file ..., between lines ..." line.
poroff names the file that ended.

Test: `eqn/nullfile`.

### `\[` or `\` at the end of a word (decision 11)

When a word of an equation ends in `\` or inside `\[...]` (here at
an in-line delimiter: `$\[x$`), heirloom's eqn reads past the word's
end into what the last line left in its buffer, and on Fedora dies
of a segmentation fault. poroff reads the word as ending there, and
copies the escape as it is. Where it doesn't crash, what it read
there sets the font of the word's last character: in upstream's
`doc/fonts` and `doc/troff` through groff's tbl, `\*[3tra` (a word
cut short inside `\*[3trans]`) ends in italic, and the equation gets
an italic correction `\|` that poroff's doesn't.

Test: `eqn/bracket-eol`, and `eqn/eof-backslash`, a `\` as the
input's last byte.

### A last line with no newline (the user's #1b, #2a, #3b and #4b, 2026-12-13)

poroff reads a last line with no newline as if it had one, as GNU
eqn does, and writes what heirloom's eqn writes for the same input
with the newline. heirloom's reads the end of the input as a byte,
0xFF, and:

- `.EN` there ends a word that goes on to the token limit, and the
  fatal "token EN\377... too long" (with `-x`, a segmentation
  fault) (#1b);
- `.EN` and more text there make it write 0xFF for ever; poroff
  writes the line and a newline (#2a, a decision-11 fix);
- in-line text there is written with the 0xFF after it
  (`.as 11 " tail\377`), and so is the end itself when the input
  ends inside an in-line equation (`.as 11 "\377`) (#3b);
- any other such line is dropped (#4b).

Tests: `eqn/eof-en`, `eqn/eof-enrest`, `eqn/eof-inline`,
`eqn/eof-line`, and `eqn/delimopt` and `eqn/delimonly`, whose last
in-line equation is not closed.

### A matrix whose columns have different numbers of rows (decision 11)

heirloom's eqn takes a matrix's rows from its first column (its code
says "disaster if rows inconsistent") and steps from column to column
by that count. When the columns differ, it reads the other columns'
lists in the wrong places, past their ends into what earlier
equations left there, and sets those leftovers as a column (for
`matrix { lcol { 1 above 2 above 3 } ccol { x } rcol { y } }`, a
pile some 160 lines long). poroff walks each column by its own count,
equalizes each row over the columns that have it, and piles each
column as it is; with `-x` it prints a `row` line for every row of
the longest column. The matrix's height is still its first column's,
as in heirloom's. GNU eqn sets such a matrix without complaint.

Tests: `eqn/matrix-unequal`, `eqn/matrix-unequal-debug`.

### A delimiter outside ASCII, or a troff escape (the user's #1b and #2b, 2026-12-13)

heirloom's eqn takes the delimiter of `left` and `right` from the
first byte of the word after them and stacks that byte with `\b`
when it has no bracket of its own for it (`left a` is `\b'aa'`).
For a character outside ASCII it writes the byte, three bytes 0xFF
and whatever follows on its stack (decision 11), and for an escape
it stacks the backslash alone (`left \(*a` is `\b'\\'`). poroff
stacks the whole UTF-8 character (`\b'éé'`, #1b) and the whole
escape (`\(*a`, `\[...]`, `\C'...'` and the like, or `\` and one
character: `\b'\(*a\(*a'`, #2b), and the `-x` trace's `curly` line
names it so. GNU eqn rejects such delimiters ("there is no 'é'
delimiter") and sets none.

Tests: `eqn/delim-whole`, `eqn/delim-whole-debug`.

### An in-line delimiter outside ASCII (the user's #1b, 2026-12-13)

heirloom's eqn keeps the in-line delimiters of `delim` and `-d` as a
byte each, signed chars that a byte of the file outside ASCII never
equals, and takes them from the first two bytes of the argument: after
`delim éü` the two delimiters are the two bytes of `é`, and
`a éx sup 2ü b` is copied as text, unset. poroff takes each delimiter
as a whole UTF-8 character and matches it whole, so the equation is
set, as GNU eqn sets it. A delimiter in ASCII is matched as before.

Tests: `eqn/inline-utf8`, `eqn/inline-utf8-one`, `eqn/opt-d-utf8`.

## checkeq

### A delimiter outside ASCII (the user's #2b, 2026-12-13)

heirloom's checkeq takes the delimiter a line `delim` sets as one
byte: after `delim éé` it counts every byte 0xC3, the first of `é`
(in `ü` too), and writes that byte alone in its messages
(`New delims` and two bytes 0xC3). poroff takes the whole UTF-8
character, counts it whole and writes it whole (`New delims éé`), as
eqn's in-line delimiters are (above). GNU has no checkeq.

Test: `checkeq/utf8`.

## neqn

neqn is eqn's code with nroff's units (Phase 10.1, chunk 3, the
user's #3a), so it differs from heirloom's neqn just as eqn differs
from heirloom's eqn (above), and in no other way. Its cases are
eqn's, run through neqn; those marked `.differs` in
`test/cases/eqn` are marked so in `test/cases/neqn`.

## eqnchar's tables

### pub/utf-8 from Unicode 18.0.0 (the user's #4b, 2026-12-13)

heirloom makes `pub/utf-8`, a table of the characters U+0000 to
U+FFFF, by running `genutf8` in the C library's UTF-8 locale, so the
table is that library's Unicode: on Fedora, glibc 2.43's. poroff makes
it with `tools/mkutf8pub` from pounicode's Unicode 18.0.0, taking
what is printable and how wide each character is by the rules glibc
makes its own tables by. The two tables are the same but for the 29
characters assigned since glibc's Unicode (U+0558, U+058B, U+058C,
U+05C8, U+05C9, U+0B53, U+0B54, U+1ADE, U+1ADF, U+1AEC to U+1AF0,
U+208F, U+209D to U+209F, U+20C2 to U+20C4, U+2E60 to U+2E63, U+A7DD,
U+A7E2, U+AB6C, U+AB6D), which poroff's table shows and heirloom's
leaves blank.

The tables are installed in `pub` under poroff's library
directory, beside its other data, not in upstream's `$(PREFIX)/pub`.
No tool reads them: they are for people to read, and for documents to
include (`eqnchar` with `.so`, or named to eqn).

Test: `eqn/eqnchar`, `neqn/eqnchar` (eqn reading `eqnchar`, the same
as the reference's).

## pic

### `for` loops counting down (the user's #7b, 2026-12-14)

heirloom's pic goes round a `for` loop while the variable is at most
1.001 times the limit, whichever way the loop goes, so a loop
counting down (`3 to 1 by -1`) or dividing (`16 to 1 by /2`) never
runs, and one whose limit is negative loses its last pass (`-5 to
-1` stops at -2). poroff's loop goes the way its first step goes,
and goes round until the variable is past the limit by more than
0.001 of that step: `3 to 1 by -1` gives 3, 2, 1, and `-5 to -1`
ends at -1, as gpic's do. A loop counting up to a positive limit
also no longer runs on past it by up to a thousandth of the limit:
heirloom's `0 to 10 by 0.003` ends at 10.008, and `1000 to 1000.5
by 0.4` at 1001.2; poroff's at 9.999 and 1000.4.

Test: `pic/fordirection`.

### Warnings (the user's #7b, 2026-12-13)

heirloom's pic reports its warnings as errors: with a context, and
the picture left unprinted, with status 1. poroff writes them as
"pic: warning: *message* near *file*:*line*", with no context, and
goes on: the picture is printed and the status is not changed. They
are: string too long, missing quote in a string, `.PS` found inside
`.PS`/`.PE`, `-S` inhibiting a `sh` command, a name used as both a
variable and a definition, a weird dimension, an invalid radius, and
domain, range and division-by-zero errors in arithmetic.

Test: `PicLexDumpTest` (`lexerr`, `strings`, `long`, `control`,
`more`), `PicLexFixTest`'s `escapes`.

### A byte above 127 (the user's #2b, 2026-12-13)

Outside a string, heirloom's pic makes a byte above 127 a negative
token, which ends the picture as end of file would. poroff makes it
a token of its own, which the grammar rejects with a syntax error, as
gpic does.

Test: `PicLexDumpTest`'s `high`.

### `define` or `thru` with no name (the user's #3b, 2026-12-13)

A character that `define` can't take as a name, or `thru` as a
macro's name or delimiter, is echoed to the output by heirloom's pic.
poroff gives an error: "define needs a name", or "thru needs a
macro's name or a delimiter".

Test: `PicLexDumpTest`'s `lexerr`.

### A macro's body and what follows its name (the user's #4b, 2026-12-13)

heirloom's lexer has read a few characters past a macro's name
before the macro is expanded, and reads those before the body, so
with `upper` defined, `upper right` is a syntax error. poroff reads
the body first, then what follows the name.

Test: `PicLexDumpTest`'s `expand`.

### `perror`'s line (the user's #5b, 2026-12-13)

heirloom's pic adds the system's message to an error whenever
`errno` is set, which a number out of range does too. poroff adds it
only to "can't open".

Test: `PicLexDumpTest`'s `lexerr`.

### The process id in an error's context (the user's #1b, 2026-12-13)

pic defines `pid` through its input, so an error in the first
picture showed `/` *pid* `/` in its context. poroff leaves it out.

Test: `PicLexDumpTest`.

### `-d`'s trace of a file (decision 11)

At `-d2` heirloom's pic prints a file pushed on its input by passing
the `FILE` pointer to `%s`; poroff prints the file's name.

Test: `PicLexDumpTest`'s `debug` at `-d2`.

### The error message's context (decision 11)

pic's errors end with the input around them, from a ring of the last
characters read (`eprint` in `input.c`), and the rest of the current
line. heirloom's pic:

- starts printing the ring one byte before its buffer when the ring
  is empty there (a read of `ebuf[-1]`), where poroff starts at the
  buffer;
- when the file has nothing left to read (or, after `.PS <` of a file
  that wouldn't open, never had anything, where the C reads through
  a null pointer and dies), prints as "the rest of the line" what an
  earlier line left in its buffer; poroff prints nothing there.

Test: `PicLexDumpTest` (the oracle `tools/mkpiclexdump` builds
carries both fixes) and `PicLexFixTest`'s `psnoname`.

### A string's escapes (decision 11)

heirloom's pic counts a string's length against its 500-byte buffer
for every character but those of `\"`, `\t` and `\\`, which take two
bytes each, so a string of many escapes writes past the buffer. poroff
counts every byte, and gives "string too long" at the buffer's end.

Test: `PicLexFixTest`'s `escapes`.

### Inputs nested too deep (decision 11)

A macro that calls itself (`define a {a b}`, then `a`) fills pic's
stack of inputs. heirloom's pic says "inputs nested too deep" and
goes on reading past the stack's end, repeating the message until it
dies. poroff says it once and stops, with status 1.

Test: `PicLexFixTest`'s `deep`.

### `Endfor` with no `for` (decision 11)

`Endfor` at the beginning of a line ends the body of a `for` being
read. With no `for` open heirloom's pic reads through a null pointer
and dies; poroff ignores it.

Test: `PicLexFixTest`'s `endfor`.

### `.lf` with no number first (decision 11)

`.lf` with no number keeps the line number it had; as pic's first
line, heirloom's has none yet, and uses what its stack happened to
hold. poroff uses 0.

Test: `PicLexFixTest`'s `lfnonum`.

### `.PS <` with no name (decision 11)

heirloom's pic reads `.PS <` with no name as the last name `.lf` or
`.PS <` read, or as whatever its heap held there. poroff reads it as
the name "", which can't be opened: "can't open ???: No such file or
directory", and status 1.

Test: `PicLexFixTest`'s `psnoname`.

### Fixed tables (decision 11)

- A macro call's or a `thru` line's arguments are kept by heirloom's
  pic in a table of 20, written past when there are more, and in 1000
  bytes shared by them all; poroff drops the arguments after the
  twentieth, and has no bound on their length.
- `copy`'s open files (10 in heirloom's, not checked) and a `sh`
  command (1000 bytes, checked) have no fixed bound in poroff.

### A file copied `thru` a macro that ends inside a line (decision 11)

heirloom's pic ends the `thru` at the file's end, and then expands
the unfinished last line through a null pointer, and dies. poroff
expands it through the macro, as if the file ended with a newline.

Test: `test/cases/pic/thrunoeol`.

### A place that is no place (decision 11)

A name that names no place, `last circle` with no circle, or the
value of a statement that has none (`A: copy ...`) is read by
heirloom's pic through a null or wild pointer: `print A.x` after
`A: copy "/dev/null"` kills it. poroff reads it as the place 0,0.

Test: `test/cases/pic/noplace`.

### A block's names after a picture is given up (decision 11)

A syntax error inside a `[ ... ]` gives up the picture with the
block's table of names still open; heirloom's pic looks names up in
it in the next picture, after it has been freed, and dies. poroff
forgets it, so the name is not found ("no such place as ME").

Test: `test/cases/pic/aborted`.

### `sprintf`'s missing arguments (decision 11)

A format with more conversions than arguments reads, in heirloom's
pic, what an earlier `sprintf` left (`sprintf("%g %g %g", 1)` after
`sprintf("%g %g", 7, 8)` gives `1 8 0`) or what the registers held.
poroff reads 0 for each (`1 0 0`), and drops arguments past the
hundredth, which the C wrote past its table.

Test: `test/cases/pic/sprintfargs`.

### An arc of radius 0 (decision 11)

An arc whose radius is 0 and whose ends are the same sends heirloom's
pic into a loop it never leaves. poroff draws an arc of size 0, as
gpic does.

Test: `test/cases/pic/arczero`.

### Fixed tables and conversions (decision 11)

- A line or spline of more than 500 pieces wrote past `linegen`'s
  arrays; poroff's grow. `with .c` on a line read its second piece,
  which it might not have; poroff reads 0.
- A block nested 20 deep kept its names past the end of the stack;
  poroff's stack has room for them.
- A text object's `ljust`, `rjust`, `above` or `below` with no
  string before it in the picture wrote before the array of strings
  (`textgen`'s `text[ntext-1]`); poroff ignores it.
- A picture given up before its `.PE` had no `.PE` string to write;
  poroff writes `.PE`.
- A number out of an int's range, an infinity or a NaN converted to
  an int (an arrowhead's style, `int()`) is undefined in C; poroff
  gives x86-64's (the lowest int) on every host, and a remainder by
  -1 is 0, where the C's can trap.

### A picture given up after an error (the user's #1b, 2026-12-13)

After an error in a picture, heirloom's pic reads the rest of the
line the error is on (even when that line is the `.PE`, so the line
after the picture is lost) and pretends a `.PE` follows; the rest of
the picture's lines, `.PE` too, are then written out as text, and
the `.lf` lines after it are a line or more short. poroff gives the
picture up as gpic does: what it had read ahead is dropped, its lines
are skipped up to its `.PE`, none of them written, and the `.lf`
after it names the line after the `.PE`. The line an error is
reported on, and its context, are heirloom's.

Test: `test/cases/pic/giveup`, `giveupatpe`, `syntax`, `aborted`;
`PicLexDumpTest`'s `lexerr`.

### A block's `.start` and `.end` (the user's #2c, 2026-12-13)

heirloom's pic takes a `[ ... ]`'s `.start` and `.end` to be the
start and end of the objects numbered by the block's centre's x and
y, truncated (an object's number goes where a block keeps its
centre), and dies when there is no such object. poroff gives the
block's centre, as gpic does.

Test: `test/cases/pic/blockends`.

### A short dashed line (the user's #3b, 2026-12-13)

A dashed line no longer than two dashes is drawn solid, in troff, by
heirloom's pic inside `.el \{\` without the `.\}` that closes it,
so troff takes the rest of the picture into the `.el`. poroff closes
it. grap's `draw ... dashed` makes such lines between close points:
the corpus's `grap faber-20.in | pic` differs from the reference by
these `.\}`s alone.

Test: `test/cases/pic/dashshort`.

### An invalid radius (the user's #4b, 2026-12-13)

heirloom's warning "circle has invalid radius" ends in a newline, so
its " near *file*:*line*" stands on a line of its own. poroff writes
it on one line.

Test: `test/cases/pic/warnings`.

### The `.lf` after `.PS <file` (the user's #5b, 2026-12-13)

After the file read by `.PS <file`, heirloom's pic writes `.lf` with
the number of the `.PS <` line itself, one short of the next line's.
poroff writes the next line's, as gpic does.

Test: `test/cases/pic/psfile`; `PicLexDumpTest`'s `include`.

### `sprintf`'s other conversions (the user's #6b, 2026-12-13)

heirloom's pic passes `sprintf`'s numbers, all doubles, to C's
`snprintf`, so a conversion that takes another type (`%d`, `%s`,
`%c` and the rest) is undefined. poroff copies such a conversion as
it is written, as before, and warns of the first in each `sprintf`
("pic: warning: invalid sprintf conversion specifier 'd' near
*file*:*line*"). gpic gives that message as an error but goes on with
the picture, and leaves the whole format unconverted.

Test: `test/cases/pic/sprintfconv`.

### The exit status (the user's #8b, 2026-12-13)

heirloom's pic exits with the number of pictures that had an error,
so 256 of them exit 0. poroff exits 1 if any had one, as gpic does.

Test: `test/cases/pic/aborted`, `syntax`.

### `-d`'s object numbers

At `-d`, heirloom's pic prints an object's place in memory where it
traces `whatpos`; poroff prints the object's number. The trace
differs from the C's in that and the process id alone.

## grap

grap's lexer and input are pic's, nearly, and so are most of its
differences. Those below were made in Phase 12.1, chunks 1 and 2.

### Warnings (the user's #1b, 2026-12-14)

heirloom's grap reports its warnings as errors: with a context, and
the graph left unprinted. poroff writes them as "grap: warning:
*message* near *file*:*line*", with no context and no `perror`'s
line, and goes on: the
graph is printed and the status is not changed. Those of the input
are: newline in a string, string too long, and `-S` inhibiting a `sh`
command; those of the grammar: division by 0, mod division by 0, a
function's argument out of its domain or its result out of range, too
many numbers, a name used as a variable and a definition, a graph's
name not capitalized or missing, and too many expressions in
`sprintf`.

Tests: `GrapLexDumpTest` (`strings`, `long`, `control`), and the
cases `grap/divzero`, `grap/lowername`, `grap/shsafe`,
`grap/manynums` and `grap/loops`.

### A graph given up after an error (the user's #2b, 2026-12-14)

After a syntax error heirloom's grap pushes back `.G2` and writes the
rest of the graph to its output as text. poroff gives the graph up
through its `.G2`, writing none of it, and the `.lf` after it names
the line after the `.G2`. The line the error's context reads to its
end is counted as read, and is not read past the `.G2`.

Test: `GrapLexDumpTest` (`errors`, `ctx`).

### The exit status (the user's #3b, 2026-12-14)

heirloom's grap exits with status 0 after an error that gave a graph
up. poroff's status is 1 if any graph had one.

Test: `GrapLexDumpTest` (`errors`, `noend`, `ctx`).

### `sh` and grap's own output (the user's #6a, 2026-12-14)

heirloom's grap doesn't flush its output before `sh` runs a command,
so into a pipe or a file the command's output comes before what grap
wrote ahead of it. poroff flushes first.

Test: `GrapLexDumpTest`'s `shell`.

### Quotes in a `sh` command (the user's #2b of Phase 12.1, chunk 1, 2026-12-14)

heirloom's grap writes each single quote in a `sh` command as
`'\''`, which protected it inside the `'...'` that plan9's grap
wrapped the command in; heirloom's has no wrapper, so a command with
a quote in it is a syntax error to sh. poroff gives the command to
`sh -c` as written, as its pic does.

Test: `GrapLexDumpTest`'s `shell`.

### The error message's context (the user's choices of Phase 12.1, chunk 1, 2026-12-14)

heirloom's grap prints an error's context as pic does, with two
slips: its loop for the last word read begins where the loop for the
line before it stopped, so nothing is printed between `>>>` and
`<<<`, and it prints only the bytes `isprint` passes, so a tab or a
byte above 126 is left out. poroff prints the last word between the
marks (#1b) and every byte of the line (#3b), as pic does.

Tests: `GrapLexDumpTest` (`errors`, `ctx`), `GrapLexFixTest`
(`pushback`, `stack`).

### The context and the lines read first (the user's #1b of Phase 12.1, chunk 2, 2026-12-14)

heirloom's grap keeps the last 200 bytes it read in a ring, and an
error's context is cut where the line crosses the ring's wrap. Before
the first graph it reads `copy "<path>/grap.defines"`, the file, and
`define pid /<pid>/` through the ring, so where the wrap falls, and so
how much of a line the context shows, changes with the install path's
length and the pid's digits. poroff keeps those lines out of the ring
until a character of the input file is read, so the context depends
on the input alone.

Test: `GrapLexDumpTest`'s `ctx` (its oracle patched the same way).

### `ticks` with a list and no side (the user's #2b of Phase 12.1, chunk 2, 2026-12-14)

heirloom's grap takes `ticks at 1, 2` and `ticks at 1, 2 left`
with no side named before the list, writes the ticks' header with no
ticks under it, and in the second turns off the left side's own
ticks. poroff makes both a syntax error, as Ted Faber's grap's
grammar does: a list of ticks needs its side first (`ticks left at
1, 2`).

`grid`'s list is the same (the user's #1b, after #2b): heirloom's
grap wrote an empty `Grid_gg:` header for `grid at 1, 2`, and `grid
from 1 to 2 left` turned the left side's own ticks off; poroff makes
both a syntax error. `grid` with no side and no list (`grid dotted`)
still writes nothing, as in heirloom's grap (Faber's makes it an
error too).

Tests: `grap/ticksnoside`, `grap/gridnoside`.

### The frame's size at each `graph` (the user's #3b of Phase 12.1, chunk 2, 2026-12-14)

heirloom's grap sets the frame's size back to `frameht` and
`framewid` only at `.G1`, so a `frame ht` given in one graph carried
over into the next `graph` of the same block. poroff sets it back at
a `graph` statement that follows a graph written, as Ted Faber's grap
starts a new frame there.

Test: `grap/frameht`.

### Ticks that never reach their limit (the user's #4b of Phase 12.1, chunk 2, 2026-12-14)

A `ticks` or `grid` iterator that starts past its limit (`from 10 to
-10 by *2`, `from 10 to 1`) drew nothing in heirloom's grap, in
silence, and one whose step goes nowhere or away from the limit
(`from 1 to 10 by *1`) stopped grap with "too many ticks (200)".
poroff warns of either, "ticks from 10 to -10 never reach their
limit", and draws none of its ticks, the graph going on. An iterator
that nears its limit but would make more than 200 ticks still stops
with "too many ticks".

Test: `grap/tickreach`.

### `perror`'s line (the user's #4b of Phase 12.1, chunk 1, 2026-12-14)

heirloom's grap adds the system's message to an error or a warning
whenever `errno` is set: by `grap.defines` not opening, which leaves
it set for the next message, or by a function's argument or result
out of range. poroff adds it only to "can't open file", as poroff's
pic does.

Test: `grap/nocopy`.

### The error message's context, the C's memory errors (decision 11)

As pic's (above): poroff starts the context at its buffer, not a
byte before it, and when the file has nothing left prints nothing as
the rest of the line, where heirloom's grap prints what an earlier
line left in its buffer (or, after the input file's end, lines of
`grap.defines`).

Test: `GrapLexDumpTest` (the oracle `tools/mkgraplexdump` builds
carries both fixes).

### Inputs nested too deep (decision 11)

A macro that calls itself without arguments (`define r { r r }`, then
`r`) fills grap's pushback, and one that calls itself with them
(`define a { a(1) }`, then `a(1)`) its stack of arguments. heirloom's
grap says "inputs nested too deep" and goes on past the stack's end,
repeating the message; poroff says it once and stops, with status 1,
as it does for "arguments too deep".

Tests: `GrapLexFixTest`'s `pushback` and `stack`.

### `Endfor` with no `for` (decision 11)

As pic's: with no `for` open heirloom's grap reads through a null
pointer and dies; poroff ignores it.

Test: `GrapLexFixTest`'s `endfor`.

### `.lf` with no number first (decision 11)

As pic's: poroff uses 0 where heirloom's grap used what its stack
happened to hold.

Test: `GrapLexDumpTest`'s `lf`.

### `-d`'s trace of a file (decision 11)

`-d` made heirloom's grap die at once, printing the file it pushed by
taking its name for its record; poroff prints the name.

Under `-d` heirloom's grap would also write the graph to `grap.temp`
in the current directory, copy it to standard output, and close
standard output at the graph's end. poroff writes the graph straight
to standard output, keeping it open (the user's #5a, 2026-12-14).

Test: `GrapLexDumpTest`'s `debug` with `-d`.

### Fixed tables (decision 11)

- A macro call's arguments past the hundredth were written past
  heirloom's table, and all of a call's arguments copied into its
  1000 bytes unchecked; poroff drops those past the hundredth, and
  has no bound on their length.
- `copy`'s open files (10 in heirloom's, not checked) and a `sh`
  command (1000 bytes, checked: "shell command too long") have no
  fixed bound in poroff, as in poroff's pic.

Tests: `GrapLexFixTest`'s `args` and `longsh`.

### Conversions in a format (the user's #4b, 2026-12-14)

`sprintf`, `plot`'s format and a tick's format hand doubles to the
user's conversion, so in heirloom's grap `%d` or `%x` prints garbage.
poroff takes `%e`, `%f`, `%g` (and their capitals) and `%%`, with
their flags, widths and precisions; any other conversion is copied as
written, and the first in each format is warned of ("invalid sprintf
conversion specifier"), as poroff's pic does.

Test: `grap/format`.

### A `for` loop counting down (the user's #7b, 2026-12-14)

As pic's: heirloom's grap never runs a loop whose step is negative,
and loses a negative limit's last pass. poroff's loop goes the way its
first step goes, and stops once the variable is past the limit by more
than 0.001 of the step.

Test: `grap/loops`.

### `sprintf` with six or more expressions (decision 11)

heirloom's grap formats nothing for six or more, and returns its
buffer unset. poroff does what heirloom's does for five: it warns "too
many expressions in sprintf" and formats the first four, a
conversion with no value left printing 0.

Test: `grap/loops`.

### More than 200 numbers on a line (decision 11)

heirloom's grap writes the 201st number of a line and those after it
past the end of its table, and reads them back. poroff warns "too many
numbers" for each, as heirloom's does (which, with #1b, gives the
graph up), and drops them.

Test: `grap/manynums`.

### A graph's name of 50 bytes or more (decision 11)

heirloom's grap copies a `graph` statement's name into 50 bytes
unchecked, and what it writes after the name overwrites its end.
poroff keeps the name whole.

Test: `grap/longname`.

### Arithmetic past a long (decision 11)

`%` and `int()` convert through a C `long`. An infinity, a NaN or a
value outside a long's range gives what x86-64 gives (the long's
lowest value) on every host, where the C's result is undefined, and a
remainder by -1 is 0, where the C traps.

### No temporary file

heirloom's grap writes each graph to a temporary file
(`/var/tmp/grapXXXXXX`), made at its start, and leaves the file behind
after a fatal error. poroff keeps the graph in memory.

## refer

refer's differences were agreed in Phase 13.1 (PLAN.md): the survey's
choices, chunk 1's (the search) and chunk 2's (refer itself).

### Every citation looked up in an index (the survey's #1b, 2026-12-14)

heirloom's refer reads the first citation's query from an inverted
index and then no other: a flag set at the first query is never
cleared, so the second has no words, and fgrep, called with none,
writes "bad fgrep call" and stops refer with status 2, its output
lost. poroff reads each citation's query afresh. With a plain
database (no index) the two agree.

Tests: `test/RefSearchTest`; `refer/default`, `refer/default-e` and
`refer/default-s`, with the default database, `papers/Ind`; the
corpus's indexed refer runs cite one paper each, since the reference
can't do more.

### Adjacent citations' signals (the survey's #2b, 2026-12-14)

Without `-s` or `-l`, heirloom's refer parts the signals of
citations with nothing between them by the byte 007, which troff takes
as its leader character. poroff parts them by `,\|`, as `-l` does
(`tools/reffix` makes the reference's the same, since it shows in
nearly every document).

Tests: `refer/dups`, `refer/v7`.

### A group ended by a miss or `$LIST$` (the survey's #3b, 2026-12-14)

heirloom's refer holds back the text of a group of adjacent citations
until the last of them writes the signal; when that last one isn't
found, or is `$LIST$`, the group's signals and references are never
written. poroff writes the group as if the miss or `$LIST$` were not
in it.

Tests: `refer/miss-group`, `refer/miss-group-e`, `refer/list-group`,
`refer/list-group-e`.

### No fixed lengths (the survey's #4b and chunk 2's #1a, 2026-12-14)

heirloom's refer cuts a line at 999 bytes, a query at 512, a label at
99, a database's path at 100, and stops at 500 references (250 with
`-s`), 29 fields and 200 bytes of signals; `-s`'s ranges keep three
digits of a number. A record of a plain database is cut at 512 bytes:
Brooks's *Mythical Man-Month* in `papers/Rv7man` loses its last three
quotations. poroff has none of these limits.

Test: `refer/long-record`.

### No `.ig` file (the survey's #7b, 2026-12-14)

heirloom's refer runs `mkey` to write a plain database's key list,
`db.ig`, beside it, and fails if it can't. poroff makes the keys in
memory each run and writes nothing.

### The search (Phase 13.1, chunk 1's #1b, #2b, #5b, #6b, #7b, #8c, 2026-12-14)

- A query's repeated word counts once (`kernighan kernighan cherry`
  finds what `kernighan cherry` finds; heirloom's index search finds
  nothing).
- Words are matched exactly: heirloom's fgrep misses `lesk` in a plain
  database when asked for `les lesk`.
- The database kept from one search to the next is known by its whole
  name, not the first 29 bytes of its last component.
- A file newer than its index is judged by the index's own date at
  every search.
- A query word beginning with `-` is a word, not one of fgrep's
  options.
- A blank line, or an empty file name, in an index's `.ic` gives no
  record; heirloom's reads the document on standard input as the
  record.

Tests: `test/RefSearchTest` (`test/refer/differs`).

### Several hits in a plain database (chunk 2's #2a, 2026-12-14)

After "Too many hits", heirloom's refer delivers the database file's
first 512 bytes, the wrong paper, and the list's numbers go wrong
after it. poroff delivers the first hit, as the index search does.

Tests: `refer/many-hits`, `refer/many-hits-e`.

### A citation after `$LIST$` with `-e` (chunk 2's #3a, 2026-12-14)

heirloom's refer crashes. poroff starts a new list, numbered on from
the last, written at the next `$LIST$` or at the end; a reference
listed before is listed again.

Tests: `refer/after-list`, `refer/after-list-s`.

### A citation with no text before it (chunk 2's #4a, 2026-12-14)

heirloom's refer drops the signal of a citation at the top of the
input or right after a list. poroff writes it on a line of its own,
`\*([.1\*(.]`. Upstream's own `test/refer/32` shows heirloom's way.

Tests: `refer/first-line`, `refer/first-line-nonl`, `refer/upstream-32`.

### Years in a query (chunk 2's #5a, 2026-12-14)

heirloom's refer keeps only the years 1900 to 1999 of a query, so
`kernighan 2005` finds a 1975 paper. poroff keeps 1000 to 2099, the
years `mkey` keys.

Test: `refer/years`.

### A query with no words left (chunk 2's #6a, 2026-12-14)

When every word of a query is blanked (`x`, too short), heirloom's
refer calls fgrep with none: "bad fgrep call", status 2, output lost.
poroff writes "No such paper" and goes on.

Test: `refer/no-words`.

### `-p` with no database (chunk 2's #7a, 2026-12-14)

heirloom's refer reads past its arguments. poroff writes "Error: -p
needs a database" and exits with status 1.

Test: `refer/no-db`.

### An empty record with `-B -s` (decision 11)

heirloom's refer labels it `(null)` and writes a NUL byte, which cuts
the list. poroff gives it an empty label and keeps the list.

Test: `refer/bib-empty-s`.

### No temporary files

heirloom's refer keeps `-e`'s list, sorting, held-back text and
fgrep's output in files in `/tmp` and sorts through `sort -f`. poroff
keeps them in memory and sorts as `sort -f` does (the survey's #6b).

## refer's companions: mkey, inv, hunt, indxbib

Agreed in Phase 13.2 (PLAN.md). mkey, inv and hunt are installed in
`libexec/poroff/reftools`, as heirloom's are in `ucblib/reftools`,
and `papers/Ind`, in `lib/poroff/papers`, is made by poroff's own mkey
and inv (#1a, #7a; Phase 17.7).

### indxbib is one program (#2a, #3b, 2026-12-14)

heirloom's indxbib is a shell script, `mkey "$@" | inv "_$1"` and
three `mv`s. poroff's runs mkey's and inv's work itself:

- A file it can't read is "Error: No file X", status 1, and no index
  is made (#3b), as groff's indxbib does; heirloom's makes an index of
  the files before it and exits 0.
- The database's name is the first argument after mkey's options;
  heirloom's takes the first argument, an option or not, so
  `indxbib -l4 db` makes an index named `-l4`, and `mv` fails.
- A database in another directory has its temporary files made
  there; heirloom's puts `_` before the whole path, so inv can't make
  them.
- A fresh index is made even if `_db.ia`, `.ib` or `.ic` are left
  from a run that failed (#2a); heirloom's inv adds to them, so the
  new index keeps the old entries.

Tests: `indxbib/nosuch`, `indxbib/opts`.

### hunt's `-s`, `-o` and `-t` (#5b, 2026-12-14)

They were for refer calling hunt in its own process: from the command
line heirloom's hunt writes the records and their names into its
argument strings, so nothing comes out. poroff's writes them to
standard output at each query's end.

Test: `hunt/strings`.

### hunt finds a plain database in another directory (#3a, 2026-12-14)

Given a database with no index by a path with a directory, as
`hunt ../../refer/Rv7man`, heirloom's hunt puts the directory before
the file's name twice and finds nothing; poroff's finds the records.

Test: `hunt/plain`.

### hunt's `-m` (#4a, 2026-12-14; #1a, 2026-12-15)

heirloom's hunt divides seconds by 60, and clock ticks by 60 whatever
the clock's rate. poroff's gives the elapsed time and the processor's
in seconds, the processor's split into the user's and the system's
as the C's is (through `getrusage`, PLAN.md, Phase 13.2, chunk 1).
No case tests it, since the times differ from run to run.

### inv's errors (decision 11)

- `-h0`, or an old index whose table's size is 0, is "Error: Bad hash
  table size 0", status 1; heirloom's inv divides by 0.
- `-i` with no file after it is "Error: -i needs a file", status 1;
  heirloom's says "Can't read input (null)".

Tests: `inv/hzero`, `inv/inone`.

## lookbib and sortbib

### lookbib runs hunt with no shell

heirloom's lookbib gives each query to `hunt database` through a
shell (`popen`); poroff's runs hunt itself, with the database as its
one argument, so a name holding a blank or a shell's special
character is taken as it is. A query line is read whole, where
heirloom's takes more than BUFSIZ bytes as several lines. If hunt
can't be run, poroff's lookbib says so in the system's words, where
heirloom's shell says hunt is not found; both go on to the next line
(#4b, 2026-12-14).

### sortbib's sorting (#2b, #3b, 2026-12-14)

heirloom's sortbib writes its keys to a temporary file and sorts it
with `sort +4f +0n +1n`, which GNU sort refuses unless
`_POSIX2_VERSION=199209` is in the environment (the records then
come out unsorted). poroff's sorts in its own process, with no
temporary file and no limit on the number of databases or a record's
length. It folds every letter's case, as GNU sort `-f` does in a
UTF-8 locale (Fedora's, with its multibyte patch): each character
made upper case by Unicode's simple mapping, then compared by code
point, so "élan" comes before "Émile". refer's `-s` folds the same
way. Under the C locale, and with upstream's GNU sort in any locale,
only ASCII letters are folded.

poroff's sortbib and refer do not look at the locale. They take two
new options instead (the user's #1a, #2a): `-A` folds only the ASCII
letters, as heirloom's does in the C locale, and `-U` folds every
letter, the default; the last given wins. heirloom's refer ignores
both letters, and its sortbib opens either as a database. In sortbib,
like `-s`, each is taken only before at least one database, and the
options may come in any order (heirloom's takes `-s` only as the
first argument); its usage lists them.

Every word of a `%` line counts: heirloom's reads only the first
eight, so the surname of a nine-word `%A` line is its eighth word,
and titles alike in their first seven words sort as equal.

A line with no field letter, as `% text`, is part of no key (#1b):
heirloom's matches it against the end of the key string, so with
fewer than four key letters it is one more key.

Tests: `sortbib/fold`, `sortbib/utf-fold`, `refer/bib-fold-s`,
`refer/bib-fold-sT` (the same as heirloom's on Fedora), `sortbib/fold-A`
and `refer/bib-fold-sA` (the same as heirloom's without `-A` under
`LC_ALL=C`), `sortbib/fold-U`, `sortbib/usage`, `sortbib/words`,
`sortbib/percent`.

### sortbib's errors (decision 11)

- The key letters are the ones given: heirloom's reads four letters
  whatever the length of `-sKEYS`, past its end into the next
  argument, so `sortbib -sA Rv7man` sorts by `%R` and `%v` too.
- `-s` with no letters sorts by `AD`, the default; heirloom's
  crashes.
- An empty file has no records: nothing is written, status 0;
  heirloom's reads a line it never read and says "sortbib: Success",
  status 1.
- A `%A` line with no words sorts as the surname `%A`; heirloom's
  reads before its array of words.

Tests: `sortbib/in-keys`, `sortbib/s-alone`, `sortbib/empty`.

## addbib and roffbib

### addbib at the end of its input (#4a, 2026-12-14)

heirloom's addbib, at the end of its input, asks "Continue?", reads
nothing and keeps the last line it read: unless that began with `q`,
`n`, `e` or `v`, it asks again for ever, adding a blank line to the
database each time (megabytes in seconds). poroff's takes the end of
input at "Continue?" as `q`, and stops. At a field, or in the
abstract, the end of input ends the record's fields, or the abstract,
as heirloom's does, so a ctrl-D at a terminal still ends a record;
read from a file, the end of input anywhere finishes the record and
stops addbib. The end of input inside a field continued by `\` ends
the field; heirloom's loops for ever on the line it last read.

Tests: `addbib/abstract`, `addbib/eof-continue`,
`addbib/eof-continued`.

### addbib's editor (decision 11)

After an editor run from "Continue?", heirloom's addbib writes the
records that follow through the database file it has closed; poroff's
opens the database again. An editor that can't be run leaves
heirloom's child going on as a second addbib, reading the same input;
poroff's says "addbib: name: message" on standard error and asks
"Continue?" again. Both ignore interrupt and quit while the editor
runs, so they end the editor alone.

Prompts and keys in a promptfile may be of any length (heirloom's
writes past 20 and 5 bytes), and the 51st entry is refused before it
is stored.

Test: `addbib/editor-missing`.

### roffbib runs its commands with no shell (#2a, #6b, 2026-12-14)

heirloom's roffbib is a shell script; poroff's is a program that runs
refer and nroff (or troff) itself, so a database's name or a flag
holding a blank or a shell's special character is taken as it is,
and `-H`'s header is not matched against file names. "roffbib:
unknown flag: ..." is written on standard error; heirloom's echoes it
on standard output, ahead of the bibliography. A formatter that can't
be run gets "roffbib: path: message" and status 127.

Test: `roffbib/unknown`.

## ptx

### A tab is a space (#1b, 2026-12-16)

A tab in a line of input is taken as a space, so it separates words,
as ptx's manual says a tab does. heirloom's drops it, so
"`fox<tab>jumps`" is the word "foxjumps".

Test: `ptx/tab`.

### A last line with no newline (#2b, 2026-12-16)

A last line with no newline is read as if it had one, as in troff
and eqn; heirloom's loses it. So is the last word of an ignore or
only file with no break character after it (`-i`, `-o`), which
heirloom's never stores.

Tests: `ptx/nonewline`, `ptx/ignore-nonewline`.

### The sort (#3b, 2026-12-16)

heirloom's writes the permutations to a temporary file and sorts them
with `sort -d [-f] -t<DEL> +0 -1 +1`, so their order follows the
locale and the system's sort. poroff's sorts them in its own process,
with no temporary file, as GNU sort does under `LC_ALL=C.UTF-8`
(Fedora's, with its multibyte patch): with only letters, digits and
blanks counted (`-d`), every letter made upper case with `-f`, and the
characters compared by code point. Its order is the same everywhere.

Tests: every case in `ptx` not marked `.differs`, the same as
heirloom's on Fedora, among them `ptx/fold`, `ptx/unicode`,
`ptx/unicodef` and `ptx/dashd`.

### An option with no argument (#4a, 2026-12-16)

`-w`, `-g`, `-i`, `-o` or `-b` as the last argument says "Missing
argument: -w" (with the option's letter) on standard error, status 1.
heirloom's reads past its arguments: `-w` or `-g` dies of a
segmentation fault, `-i` or `-o` says "Cannot open  file (null)",
and `-b` is passed over.

Tests: `ptx/missing`, `ptx/missing-i`.

### No limit on the ignore or only file (#5b, 2026-12-16)

The ignore or only file may hold any number of words. heirloom's
stops with "Too many words" after 2048, or about 245,000 characters.

Test: `ptx/manywords`.

### Long lines (decision 11)

A line may be of any length. heirloom's makes room for a line 200
bytes at a time where it needs four bytes a character, so a line of
50 characters or more writes past its buffer, and it usually dies
("malloc(): invalid size", status 134) before writing anything.

Test: `ptx/longline` (the same as heirloom's with its buffer made
large enough).

### No temporary file, no signals caught

poroff's ptx writes no temporary file, so it catches no signals to
remove one: a broken pipe ends it as it ends any program. heirloom's
catches SIGHUP, SIGINT, SIGPIPE and SIGTERM, and exits with the
signal's number as its status.

## vfontedpr

vfontedpr is vgrind's filter, installed beside the data, as
heirloom's is; vgrind runs it.

### A byte above 127 (#1b, 2026-12-16)

A byte above 127 is written as it is, so UTF-8 text comes through
whole. heirloom's takes it for a control character, on a machine
where `char` is signed (x86), and writes `^` and the byte with 40H
set: `café` becomes `caf^\xC3^\xE9`. Where `char` is unsigned (arm64)
heirloom's passes it through too. Tabs are set as heirloom's sets
them, counting a UTF-8 character's columns.

Tests: `vfontedpr/utf8`, `vfontedpr/utf8-width`.

### A last line with no newline (#2b, 2026-12-16)

A last line with no newline is read as if it had one. heirloom's
writes the next request on the end of it (`}'vE`), so troff never
sees the request.

Tests: `vfontedpr/nonl`, `vfontedpr/nonl-comment`.

### No limits in vgrindefs (#3b, 2026-12-16)

An entry of the vgrindefs file may be of any length, and so may a
`tc=` name. heirloom's cuts an entry at 1024 bytes ("Vgrind entry too
long"), reading the rest of the line as another entry, and a `tc=`
name at 15 bytes.

Tests: `vfontedpr/defs-long`, `vfontedpr/defs-longtc`.

### The last entry with no newline (#4b, 2026-12-16)

The vgrindefs file's last entry is read when no newline follows it.
heirloom's never reads it: "no entry for language".

Test: `vfontedpr/defs-noeol`.

### Errors (#6b, #9b, 2026-12-16)

- `-d` with no file says "missing argument to option -d" and exits
  1. heirloom's looks for a file named by a null pointer, "cannot
  find vgrindefs file (null)".
- An option vfontedpr doesn't know, `--` among them, says "bad option
  -z" (with the option) and exits 1. heirloom's passes over it.
- "no entry for language" and "cannot find vgrindefs file" exit 1, as
  do "Bad vgrind entry" and "Infinite tc= loop", which come before
  "no entry for language". heirloom's says the same, and exits 0.

Tests: `vfontedpr/opt-d-missing`, `vfontedpr/opt-bad`,
`vfontedpr/opt-dashdash`, `vfontedpr/no-language`,
`vfontedpr/no-defs`, `vfontedpr/defs-loop`, `vfontedpr/defs-bad`,
`vfontedpr/defs-noend`.

### Memory bugs fixed (decision 11)

- A second standard input (`- -`, or `-f` given twice) reads what is
  left of it, nothing. heirloom's reads from the stream it closed,
  and dies of a segmentation fault.
- A regular expression in vgrindefs may hold a string of any length,
  and an alternative of any length. heirloom's keeps their lengths
  and offsets in a signed byte, so past 127 bytes it matches wrongly,
  or not at all.
- A `|` with nothing before it, as in `cb=|#`, is an alternation with
  an empty first choice. heirloom's writes through a null pointer, and
  dies.
- `$` at the end of a last line with no newline matches there.
  heirloom's goes on past it into what an earlier, longer line left.
- heirloom's reads before an entry looking for its last `:`, past a
  `tc=` name with no `:` after it, and before a string's area to see
  whether its first byte follows a backslash. poroff stops at the
  entry's ends, and a value's first byte follows nothing.

Tests: `vfontedpr/stdin-twice`, `vfontedpr/defs-longlit`,
`vfontedpr/defs-longalt`, `vfontedpr/defs-bar`,
`vfontedpr/nonl-comment`, and `vfontedpr/defs-short` and
`vfontedpr/defs-noend`.

## vgrind

heirloom's vgrind is a shell script; poroff's is a program that runs
vfontedpr, troff, dpost and the printer's command itself.

### vgrind runs its programs with no shell (#1a, #3c, 2026-12-16)

The programs are joined by pipes, as the script joins them, with no
shell between, so a file's name or an option's argument holding a
blank or a shell's special character is taken as it is.

The status is that of the first program in the pipeline that fails,
or 0; the script's is the last program's. So `vgrind -lfoo` (vfontedpr
finds no language foo) gives status 1, where heirloom's gives troff's
0.

A program that can't be run (`VFONTEDPR`, `TROFF` or `LP` naming no
program) gets "vgrind: path: message" and status 127, and the
programs after it are not run; heirloom's has the shell's message,
runs the rest, and gives the last one's status.

With `-f`, macros that can't be read (`TMAC_VGRIND`) get "vgrind:
path: message" and status 1, and vfontedpr's text follows; heirloom's
has cat's message and vfontedpr's status.

`-d ''` is "-d : file not readable" and status 1, as any other file
that can't be read (#4a).

Tests: `vgrind/lang-unknown`, `vgrind/no-vfontedpr`,
`vgrind/no-troff`, `vgrind/f-no-macros`.

### The default printer (#2b, 2026-12-16)

With no `-P` and no `-t` or `-f`, vgrind prints when its standard
output is a terminal, to the default printer `lpstat -d` names, as the
script does; it runs `lpstat` only then, with its standard error
discarded, and if `lpstat` can't be run there is no default printer,
so the output is written. heirloom's runs `lpstat -d` whenever `-P`
isn't given, before it looks at the terminal, and its error messages
show.

### The index (#5a, 2026-12-16)

When `index` is there, its entries are sorted with the new ones, as
the script sorts them (`sort -dfu +0 -2`: up to the end of the second
field, letters and digits and blanks only, case folded, the first of
equal keys kept), in vgrind's own process. An old entry whose second
field is one of the files named is dropped first, so an entry for a
function that has gone from the file goes too, and one that has moved
takes its new page. heirloom's script means to drop them (its `sed`
deletes lines that match a file's name), but its pattern never
matches, so they stay, and an entry kept there hides the new one.

Test: `vgrind/index-old` (`vgrind/index-new` the same as heirloom's).

## picpack

### A line that matches two keys (#2b, 2026-12-16)

A line is read once, by the first key it begins with, so a picture is
put out once, and a missing one warned of once. heirloom's reads the
line again for each key it begins with: with `-k .B,.BP`, a line
`.BP missing.ps` warns twice.

Test: `picpack/twokeys`.

### A directory named as a picture (#3b, 2026-12-16)

A directory named as a picture is "can't read picture file name",
unless `-q`, and nothing is put out for it. heirloom's says nothing
and puts out an `InlinePicture` line with the directory's size, which
depends on the file system, and no bytes, so dpost takes that much of
the document as the picture.

Test: `picpack/dir`.

### Any number of keys (#4b, 2026-12-16)

`-k` takes any number of keys. heirloom's takes ten, and with more
says "too many key strings" and stops, status 1 (with `-I`, it goes
on with the first ten).

Test: `picpack/manykeys`.

### Memory bugs fixed (decision 11)

A picture's name of any length is put out whole; heirloom's copies it
into a buffer of 100 bytes, and a longer name comes out garbled. With
`-I`, a file that can't be opened is skipped after its message;
heirloom's goes on to read it and crashes.

Tests: `picpack/longname`, `picpack/nofile-i`.

### No temporary file

heirloom's copies standard input to a temporary file in `/var/tmp`
for its two passes; poroff's holds each input in memory, so it runs
where `/var/tmp` can't be written.

## pm

`pm` is `-mpm`'s page maker, which `-mpm` runs (PLAN.md, Phase 16.2,
chunk 2). It is installed with vfontedpr, as a program poroff's
commands run (`installing.md`).

### No messages of a buffer grown (#4b, 2026-12-16)

heirloom's `pm` writes "grew input buffer to N characters" and "now
slug array can hold N slugs" into its output as `#MESSAGE TO USER:`
lines whenever it makes room for more, which a long document always
does. poroff's makes room without a word. Every other `#` line is
kept.

Tested by `make compare`'s `-mpm` runs.

### An unknown option is an error (#6b, 2026-12-16)

An option `pm` doesn't know is "pm: bad option -z", status 1, with
nothing put out; heirloom's skips it. A bare `-` names standard
input, as a file name does, so `pm - file` reads standard input and
then `file`; heirloom's skips the `-` and reads only `file`.

Tests: `pm/badopt`, `pm/badopt-after`, `pm/stdin-dash2`.

### Memory bugs fixed (decision 11)

poroff's `pm` reads to the end of what it is given wherever the input
ends. heirloom's, at the end of a file with no newline, hangs in
the first `x` lines, and in a `C`, `N`, `D` or `#` line or after a
motion's digits crashes; an `x` line of 4096 bytes or more it reads
in pieces, the rest of it read again as ditroff, with an "unknown
input character" for each piece; a byte that begins no UTF-8
character after `c` sends it on past its buffer; and its "unknown
input character" message shows bytes from before its buffer when
fewer than 50 came before. `movefloats` takes any number of ranges
(heirloom's 1000), and the end of the input inside a `US`, `BF`,
`UF`, `PT` or `BT` ends every one open. The warning of a
slug with a negative height first on its page ("... slug (type N) has
dv = N, line N") begins with the slug's name; heirloom's gave its
four values to three `%d`s, so it printed the name's address as the
type and each number after in the wrong place.

Tests: `pm/nonl-prefix`, `pm/nonl-d`, `pm/nonl-hash`, `pm/nonl-cc`,
`pm/longx`, `pm/utf8-bad`.

### Justifying a page in 64 bits (#7b, 2026-12-16)

The product of a range's height and the page's excess, by which
`pm` shares out the space, is reckoned in 64 bits, where heirloom's
`int` could overflow on a very tall page. The rest of the reckoning
is heirloom's.

## dhtml

`dhtml` sets `troff -Thtml`'s output as HTML5 (PLAN.md, Phase 16.2,
chunk 3). Its character table, `CHAR`, is in the font directory's
`devhtml`, as heirloom's is.

### `\X'ULink'` (#1b, 2026-12-16)

`\X'ULink url'` begins a link to the URL, `<a href="url">`, as
the man page says. heirloom's reads the whole line by a rule meant
for the commands it passes over, which matches more of it, so the
URL is lost and only the link's end, `</a>`, is written.

Test: `dhtml/links`.

### Entities in the title and links (#2b, 2026-12-16)

`&`, `<`, `>` and `"` in `-t`'s title, a link's target and an
anchor's name are written as `&amp;`, `&lt;`, `&gt;` and `&quot;`, so
that they are text in the HTML; heirloom's writes them as they are,
so a title with `<` in it, or a target with `"`, breaks the page.

Tests: `dhtml/title`, `dhtml/links`.

### The height of a gap (#3b, 2026-12-16)

A gap between lines is `<p style="height: Npx"></p>`, N the gap's
height in px at 96 an inch, reckoned from the ditroff's `x res`
(2160 if there is none) and rounded. heirloom's writes `heigh:`, which
browsers pass over, so its gaps showed as nothing, and gives the
height in troff's units. Since the gaps now show, the space troff
leaves at the end of a page shows too, as a large gap.

Tests: every `dhtml` case but `badopt` and `noarg`; `dhtml/res` with
`x res 72`.

### The end of the page (#4b, 2026-12-16)

At the end of the input, a `` ` `` or `'` held to see whether it
begins a pair is written, and the size's and font's `<span>`s left
open are closed, before `</body>`. heirloom's drops the character and
leaves the spans open.

Tests: `dhtml/quote-end`, `dhtml/spans`.

### The wrong device's message (#6b, 2026-12-16)

`Invalid troff output device "ps". Please use troff with option
"-Thtml".` has a space between its sentences; heirloom's has none.

Test: `dhtml/device`.

### The head's last lines (#5b, 2026-12-16)

`</title>` and `</head>` are on lines of their own; heirloom's writes
them on one line, its `printf` lacking a newline. `tools/reffix`
makes the reference's line poroff's, for the comparisons.

Tests: every `dhtml` case but `badopt` and `noarg`.

### The size after R or S (#8b, 2026-12-16)

Text is set in a `<span>` for its size, inside one for its font. When
the font changes back to R or S, which have no span, the size's span
is opened again, so the text keeps its size. heirloom's closed the
size's span and opened no other, leaving the rest at 1em until the
size changed again: a man page's heading at 9 points was followed by
text at the browser's size, not troff's. `make compare` checks dhtml's
runs with `tools/dhtmlsizes`, which takes out the size spans of both.

Test: `dhtml/sizes`.

## otf_info

`otf_info` prints what troff reads from an OpenType or TrueType font:
its PostScript name, its characters and their widths, its kerning
pairs and its single substitutions (PLAN.md, Phase 16.3, chunk 1). It
reads the font through the code troff and dpost read it through, so
every difference of [OpenType and TrueType fonts](#opentype-and-truetype-fonts-troff-dpost)
shows in its output too: a glyph past `hhea`'s numberOfHMetrics has
the last width
([G2](#widths-of-glyphs-past-hheas-numberofhmetrics-planmd-phase-53-g2)),
a language system's required feature is read, a substitution heirloom
would print with `(null)` for a glyph past the font's is left out
([decision 11](#gsub-and-gpos-data-that-heirloom-reads-outside-the-file-or-its-own-arrays-decision-11)),
and widths and kerns are worked out in 64 bits, where heirloom's
int overflows on a glyph wider than about 29826 font units (1000
units to the em; on Crimson Text Bold Italic, `cedilla` is 30098
where heirloom's prints -28155).

Tests: `otf_info/ttfhmtx`, `otf_info/nullsubst`; every other
`otf_info` case is the same as heirloom's on Fedora.

### A font that can't be opened or read (#7b, 2026-12-16)

`otf_info: FILE: cannot open: No such file or directory` gives the
system's reason, as poroff's other tools do; heirloom's says only
`cannot open`. A directory is `cannot read: Is a directory`, where
heirloom's says only `cannot read`.

Tests: `otf_info/nonexist`, `otf_info/directory`.

### The name in a bad option's message (#6a, 2026-12-16)

`otf_info: invalid option -- 'x'` names the command by its bare name,
as poroff's other tools do; heirloom's gives the path it was run by.
In the cases, run by bare name, the two are the same.

Tests: `otf_info/badopt`, `otf_info/badopt2`.

## ta

`ta` writes troff's output as plain text, for a quick look at it
(PLAN.md, Phase 16.3, chunk 2). Its cases run it with `-w` where they
compare with heirloom's, since heirloom's reads its commands between
pages from standard error, which a test can't give it.

### Waiting between pages (#1b, 2026-12-16)

poroff's `ta` waits for a command after each page only when its
standard output is a terminal, and reads the command from the
terminal (`/dev/tty`). Otherwise it shows every page, as `-w` does.
With no terminal to read, it stops, as heirloom's does when it can't
read standard error. heirloom's reads its commands from standard
error, a terminal or not: run with its output in a file or a pipe,
and its standard error a file, it shows the first page and stops.

Tests: `ta/nowait`; `ta -w`'s cases are the same as heirloom's.

### `!cmd` (#2b, 2026-12-16)

`!cmd` runs `/bin/sh -c cmd` with the terminal as its standard input;
heirloom's runs it as `-sh` with standard error as its input. After
`!cmd`, an interrupt kills `ta` as it does before one (#5b); in
heirloom's it ends `ta` quietly, with status 0.

Tested by hand on a terminal.

### Errors (#2b, #3b, #5b, #7b, 2026-12-16)

An unknown option is an error, `ta: invalid option -- 'x'` and a
usage message, with status 2; heirloom's ignores it. An unknown input
character, `ta: unknown input character 121 Q`, ends with one newline
and status 1, where heirloom's adds a blank line and exits with 0; an
unknown drawing function, `ta: unknown drawing function z 1 2`, ends
with one newline, where heirloom's gives the line's own newline and
two more. `can't open FILE` gives the system's reason.

Tests: `ta/badopt`, `ta/unknown-char`, `ta/draw-unknown`,
`ta/nofile`.

### `-o` (#1b, #2b, #6b, 2026-12-16)

On a page `-o` (or the command `o`) leaves out, nothing is written:
heirloom's writes the newline of each output line and the space of
each word space even there, so `-o2` begins with a blank line for page
1 (#1b). Each page is checked against the list (#2b): under `-w`
heirloom's never stops writing once a page is shown, so `-o2` shows
every page from 2 on, and `-o1,3` every page. The list takes any
number of ranges (#6b); heirloom's takes nine, writing past its array
with more.

Tests: `ta/opt-o2`, `ta/opt-o2-3`, `ta/opt-o1_3`, `ta/opt-o-2_4-`,
`ta/opt-o3-`, `ta/opt-d`.

### `-` (#8b, 2026-12-16)

`-` is standard input wherever it is in the list of files;
heirloom's takes a first `-` as an option and ignores it.

Test: `ta/dash-first`.

### The end of the input (#3a, #4b, 2026-12-16)

An `n`, `#` or `x` line at the end of the input with no newline ends
there; heirloom's loops for ever. A `C` with no name at the end
writes nothing, where heirloom's writes `-` (its `C` with an empty
name the first time).

Tests: `ta/eof-n`, `ta/eof-hash`, `ta/eof-x`, `ta/eof-C`.

### Going back across files (#4b, 2026-12-16)

The pages `p`, `-n` and `n` go back to are those of the file being
read: each file starts a new list. heirloom's keeps one list for all
its files, and a page number from an earlier file sends it to that
place in the current one.

Tested by hand on a terminal.

### Memory bugs fixed (decision 11)

- A `t` or `D` line of any length is read whole (#9b); heirloom's
  takes them in pieces of 4096 bytes, the rest read as commands.
- A `t` line with no newline, or ending in `\` or a short `\(`, ends
  there; heirloom's reads on past it, writing what was left in its
  buffer.
- The end of the input after a motion's digits, `c`, `t` or `D` reads
  nothing; heirloom's writes byte 255, or uses the line before again
  (`D` then an unknown drawing function with no name).
- A wiggle (`D~`) takes any number of points (#3b); heirloom's writes
  past its arrays after 48. One with an odd number of values takes the
  last y as 0, where heirloom's crashes.
- A number a `D` line leaves out is 0; heirloom's keeps the one before.
- The page table grows as it needs to; heirloom's has room for 39
  pages, and `p` with a negative count (going forward) to a page not
  yet read is "you can't", where heirloom's reads past its table.
- Blocks (`{`) nested too deep are found before the sixth is saved;
  heirloom's writes it past its array first.

Tests: `ta/text-eof`, `ta/text-backslash`, `ta/text-short`,
`ta/eof-c`, `ta/eof-digit`, `ta/eof-digit2`, `ta/eof-t`, `ta/eof-D`,
`ta/wiggle-many`, `ta/wiggle-odd`.
