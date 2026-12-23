# Installing poroff

How to install poroff once it builds ([building.md](building.md)), and
where it puts things. Using it is in [using.md](using.md).

## Installing

    make install

builds the commands again, naming the installed directories, and
installs them, the data and the man pages under `PREFIX`, which is
`~/.local/poroff` by default, laid out as GNU and the Filesystem
Hierarchy Standard lay out any prefix:

| Where | What |
|---|---|
| `$(PREFIX)/bin` (`BINDIR`) | the commands, under heirloom-doctools' names with `po` before each (`potroff`, `potbl`; below) |
| `$(PREFIX)/share/poroff` (`DATADIR`) | the data: `tmac` (macro packages), `font` (devices, fonts, PostScript prologues), `nterm` (terminal tables), `hyphen` (hyphenation patterns), `pub` (eqnchar's tables), `grap.defines`, ptx's `eign`, vgrind's `vgrindefs`, and `installed-files` (below) |
| `$(PREFIX)/libexec/poroff` (`LIBEXECDIR`) | the programs only poroff's commands run: vgrind's filter `vfontedpr`, `-mpm`'s `pm`, and refer's helpers mkey, inv and hunt in `reftools` |
| `$(PREFIX)/lib/poroff` (`INDEXDIR`) | refer's default database, `papers`, with its index, which is written in the machine's own format |
| `$(PREFIX)/share/man` (`MANDIR`) | the man pages: section 1 for the commands, section 7 for eqnchar and the macro packages man, mdoc, mcolor and mpictures |
| `$(PREFIX)/share/doc/poroff` (`DOCDIR`) | heirloom-doctools' manuals as PDF: `troff.pdf`, `fonts.pdf`, `just.pdf` and `quickstart.pdf`, with a `README` and their licences |

`BINDIR`, `DATADIR`, `LIBEXECDIR`, `INDEXDIR`, `MANDIR` and `DOCDIR`
can each be set on their own. The paths of all but `MANDIR` and
`DOCDIR` are written into the commands when they are built, so the
commands find them wherever they are run from, and they must not be
moved once installed: to move them, install again.

The data directory is laid out as heirloom-doctools' `ucblib`, but
without its `doctools` level, which a directory of poroff's own has no
need of: what heirloom-doctools installs in `ucblib/doctools/tmac`,
poroff installs in `share/poroff/tmac`, and so for `font`, `nterm` and
`hyphen`; `pub`, which heirloom-doctools installs in `$(PREFIX)/pub`,
is there too. What heirloom-doctools keeps in `ucblib` that is a
program, not data, is in `libexec/poroff`, and refer's index, which
can't be shared between machines of different kinds, in
`lib/poroff`. Installs made before 2026-12-16 kept everything in
`lib/poroff` (under `lib/poroff/doctools`, at first); both `make
install` and `make uninstall` remove poroff's three directories whole
first, so they take the old one away too.

### The commands' names

The commands are installed as `potroff`, `potbl`, `podpost` and so
on, and their man pages as `potroff.1` and so on (section 7's, which
describe macros, keep their names), so that poroff can be on `PATH`
beside groff or heirloom-doctools with no doubt which runs, as some
systems install groff's as `gtroff`. roffbib and vgrind, which run
other commands, run them by these names. Messages begin with the name
the command was run by, `potroff: ...`; the man pages' text still says
`troff`.

`PROGRAM_PREFIX`, `po` by default, is what each name begins with. Set
it to nothing to install the commands under heirloom-doctools' own
names, for scripts and makefiles that expect them:

    make install PROGRAM_PREFIX=

Until 2026-12-22 that was the default. Installing again with another
`PROGRAM_PREFIX`, in the same place, removes the commands and man
pages of the install before it, as its `installed-files` lists them.

### The URW fonts dpdf embeds

dpdf embeds the 35 standard PostScript fonts as the URW base 35
fonts, which it looks for in the directories of `URWFONTDIRS`,
parted by colons. By default it lists where Fedora, Debian, FreeBSD,
NetBSD and OpenBSD install them, so the usual package is all that is
needed:

| System | Package |
|---|---|
| Fedora | `urw-base35-fonts` |
| Debian | `fonts-urw-base35` |
| FreeBSD | `urw-base35-fonts` |
| NetBSD | `urw-fonts` |
| OpenBSD | `ghostscript-fonts` |

Where they are elsewhere,

    make install URWFONTDIRS=/opt/fonts/urw:/usr/share/fonts/urw-base35

writes those directories into dpdf instead, and an environment variable
`URWFONTDIRS` overrides them when dpdf runs. A font found nowhere is
named in the PDF but not embedded, with a warning, and the PDF reader
finds the font or stands in for it.

### What was installed

`make install` writes the paths of the commands, man pages and manuals
it installed, in directories other programs may share, to
`$(DATADIR)/installed-files`, sorted, for `make uninstall`.

### Packages

To install for a package, set `DESTDIR` as well. The files go under
`$(DESTDIR)$(PREFIX)`, while the commands, the man pages and
`installed-files` name the directories without `DESTDIR`:

    make install PREFIX=/usr DESTDIR=$PWD/stage

A package's tools record what lands in `DESTDIR` and remove it
themselves, so `installed-files` is to them one more file of the
package. `installed-files` and the rest are the same on every build
from the same source and settings; refer's index is made at `make`,
in the machine's format, so it belongs to a package for that kind of
machine.

On the BSDs, use `gmake` in place of `make`.

## Why its own directory

By default poroff is installed in a directory of its own, so put its
`bin` on `PATH`; the commands' `po` names mean its place there doesn't
matter:

    PATH=$PATH:$HOME/.local/poroff/bin

The `po` names also make it safe in a directory shared with other
programs (`/usr/local`, or `/usr` for a package). Don't install there
with an empty `PROGRAM_PREFIX`: groff (troff, nroff, tbl, eqn, pic,
refer, soelim, ...) and util-linux or the BSDs (col) have commands of
the same names, which poroff's would overwrite. In a directory of its
own, with an empty `PROGRAM_PREFIX`, the order of `PATH` chooses which
`troff` a shell runs.

## The man pages

With poroff's `bin` on `PATH`, man-db (Linux) and FreeBSD's `man` find
its man pages in `share/man` beside it:

    man porefer

NetBSD's and OpenBSD's `man` don't look there. Name the directory
with `-M` or `MANPATH`:

    man -M $HOME/.local/poroff/share/man porefer

`man` formats a page with the system's own formatter (groff or
mandoc), not with poroff's. To format one with poroff:

    ponroff -mandoc $HOME/.local/poroff/share/man/man1/porefer.1 | less

The pages are heirloom-doctools', with the installed paths put in.
Where poroff differs from what a page says, the difference is in
[differences.md](differences.md); the pages themselves are changed
only for options poroff adds (refer's and sortbib's `-A` and `-U`).
col has no page in heirloom-doctools; poroff has written one.

## Uninstalling

    make uninstall

with the same `PREFIX` (and `DATADIR`, `LIBEXECDIR`, `INDEXDIR`,
`DOCDIR`, `DESTDIR`) as `make install` removes the commands, man pages
and manuals that
`installed-files` lists, poroff's three directories whole, then the
directories that are left empty. Since `BINDIR` and `MANDIR` may be
shared with other programs, anything else there, and their
directories, are kept. An install made before `installed-files`
(2026-12-16) is uninstalled by the names `PROGRAM_PREFIX` gives, with
`BINDIR` and `MANDIR` as `make install` had them; it has
heirloom-doctools' names, so give `PROGRAM_PREFIX=`, empty.
