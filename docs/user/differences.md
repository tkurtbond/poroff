# Differences from heirloom-doctools

poroff's tools write what heirloom-doctools' do, byte for byte, as
built at 2e9b0c6 and run on Fedora 44 (glibc 2.43, x86-64) under
`LC_ALL=C.UTF-8`, except where listed here. Each difference was agreed
by the user first (PLAN.md, "Decisions") and has a case test that
shows it: `test/cases/<tool>/<name>`, marked by an empty
`<name>.differs`, whose expected output is poroff's, checked by hand.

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

### A text block in a column of rules (decision 11)

An entry in a column whose format is `_` or `=` is ignored, with "Data
ignored on table line", and the rule drawn. When the entry is a text
block, heirloom's tbl takes the block's number as the address of a
string, and on Fedora dies of a segmentation fault. poroff's gives the
message and draws the rule.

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
