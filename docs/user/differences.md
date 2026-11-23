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
