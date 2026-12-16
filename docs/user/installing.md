# Installing poroff

How to install poroff once it builds ([building.md](building.md)), and
where it puts things. Using it is in [using.md](using.md).

## Installing

    make install

builds the commands again, naming the installed data directory, and
installs them, the data and the man pages under `PREFIX`, which is
`~/.local/poroff` by default:

| Where | What |
|---|---|
| `$(PREFIX)/bin` (`BINDIR`) | the eighteen commands, under heirloom-doctools' names |
| `$(PREFIX)/lib/poroff` (`LIBDIR`) | the data: `tmac` (macro packages), `font` (devices, fonts, PostScript prologues), `nterm` (terminal tables), `hyphen` (hyphenation patterns), `pub` (eqnchar's tables), `grap.defines`, and `reftools` (refer's helpers mkey, inv and hunt, and its default database, `papers`) |
| `$(PREFIX)/share/man` (`MANDIR`) | the man pages: section 1 for the commands, section 7 for eqnchar and the macro packages man, mdoc, mcolor and mpictures |

`BINDIR`, `LIBDIR` and `MANDIR` can each be set on their own. The
data directory's path is written into the commands when they are
built, so the commands find it wherever they are run from, and it
must not be moved once installed: to move it, install again.

The data directory is laid out as heirloom-doctools' `ucblib`, but
without its `doctools` level, which a directory of poroff's own has no
need of: what heirloom-doctools installs in `ucblib/doctools/tmac`,
poroff installs in `lib/poroff/tmac`, and so for `font`, `nterm` and
`hyphen`; `pub`, which heirloom-doctools installs in `$(PREFIX)/pub`,
is there too. Installs made before 2026-12-16 kept these under
`lib/poroff/doctools`; both `make install` and `make uninstall` remove
the whole data directory first, so they take the old one away too.

To install for a package, set `DESTDIR` as well. The files go under
`$(DESTDIR)$(PREFIX)`, while the commands and man pages name the data
directory as `$(LIBDIR)`, without `DESTDIR`:

    make install PREFIX=/usr/local/poroff DESTDIR=$PWD/stage

On the BSDs, use `gmake` in place of `make`.

## Why its own prefix

poroff's commands have the names heirloom-doctools gives them, which
groff (troff, nroff, tbl, eqn, pic, refer, soelim, ...) and
util-linux or the BSDs (col) use too. So poroff is installed in a
prefix of its own, and which `troff` a shell runs is chosen by `PATH`:

    PATH=$HOME/.local/poroff/bin:$PATH

## The man pages

With poroff's `bin` on `PATH`, man-db (Linux) and FreeBSD's `man` find
its man pages in `share/man` beside it, ahead of groff's:

    man refer

NetBSD's and OpenBSD's `man` don't look there. Name the directory
with `-M` or `MANPATH`:

    man -M $HOME/.local/poroff/share/man refer

`man` formats a page with the system's own formatter (groff or
mandoc), not with poroff's. To format one with poroff:

    nroff -mandoc $HOME/.local/poroff/share/man/man1/refer.1 | less

The pages are heirloom-doctools', with the installed paths put in.
Where poroff differs from what a page says, the difference is in
[differences.md](differences.md); the pages themselves are changed
only for options poroff adds (refer's and sortbib's `-A` and `-U`).
col has no page in heirloom-doctools; poroff has written one.

## Uninstalling

    make uninstall

with the same `PREFIX` (and `BINDIR`, `LIBDIR`, `MANDIR`, `DESTDIR`)
as `make install` removes the commands, the whole data directory and
poroff's man pages, then the directories that are left empty. Since
`MANDIR` may be shared with other programs, any other pages there,
and their directories, are kept.
