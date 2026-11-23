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

As of 2026-11-23: the research, PLAN.md, this file and README.md
exist; no code yet. The reference is built on atla, and the BSD hosts
have the packages testing needs (below). All six decisions are made
(PLAN.md). Next: Phase 1.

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
- **pounicode**: `Utf8`, `Unicode`, `Utf8Strings`, `Utf8Files`.
- **polibtls**: the fullest notes on testing on the BSD hosts.

## Reference material

| What | Where |
|---|---|
| Upstream source (the C being ported) | `/usr/local/sw/src/doctools/n-t-roff/heirloom-doctools`, at 2e9b0c6; <https://github.com/n-t-roff/heirloom-doctools> |
| Upstream home page | <https://n-t-roff.github.io/heirloom/doctools.html> |
| The reference build (atla) | `/usr/local/sw/versions/heirloom-doctools/191015-2e9b0c6`: commands in `ucb/`, data in `ucblib/doctools/`, man pages in `share/heirloom-doctools/man`. Not on `PATH` |
| Upstream's manuals | `doc/troff`, `doc/fonts`, `doc/just`, `doc/quickstart` in the source, each with its `.ps` |
| poc | `/usr/bin/poc` (0.15.0 on atla, 2026-11-23); `~/Repos/Oberon/Peaseblossom/doc/users-guide.md`, `reference-guide.md` |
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

Not written yet (Phase 1.1). It will follow podoc and pounix:
`GNUmakefile`, `make`, `make test`, `make compare` (atla only),
`make valgrind`, `make clean`, `make install`; `POC` from `PATH`; output
under `build/`; `.NOTPARALLEL`; `POC_LIBRARY_PATH` unexported. The size
model is `-OC` only (decision 5). `make install` puts the commands in
`$(PREFIX)/bin`, `PREFIX` defaulting to `~/.local/poroff` (decision 4).

## Test

Planned in PLAN.md, "Testing": case tests whose expected outputs the
reference made (`tools/mkcase`), so `make test` runs anywhere without
the reference, with `x font` paths and `%%CreationDate` normalized and
nothing else; unit tests printing `ok   - `/`FAIL - `; `make compare`
over the large corpus on atla. A difference from the reference is a
bug until the user agrees it is deliberate, and then it is listed in
`docs/user/differences.md` with its test.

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
pdftotext` was checked on each. rackhir is arm64, the only non-x86
host. In other projects it is used only after asking, since it builds
packages. The user named it for poroff's testing on 2026-11-23, but
don't run anything heavy there while it may be building.

Log in by `ssh <host>`, or `ssh root@<host>` for root. Put
`/usr/pkg/bin:/usr/local/bin` on `PATH` and use `gmake`. Copy the
working tree there (`tar` less `build/` and `.git`) into a directory
under `~/tmp`, run `gmake test`, judge by make's exit status and count
`FAIL` and `assertion failed` lines, and remove it all when done. Never
work in a checkout on a host. Exact comparisons are made on atla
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

None assigned yet.
