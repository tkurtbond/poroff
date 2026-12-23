# poroff's news

What changed in each release, newest first.

## 0.1.0 (unreleased)

The first release. poroff is a port of the [Heirloom Documentation
Tools](https://n-t-roff.github.io/heirloom/doctools.html) (troff, nroff
and their companions) from C to Oberon-2, built with poc, the
Peaseblossom Oberon Compiler. It reads what heirloom's tools read, with
their macro packages, devices and hyphenation patterns, and writes what
they write, byte for byte but for the differences listed in
[docs/user/differences.md](docs/user/differences.md).

**The commands:**

- troff and nroff, with heirloom's extensions: OpenType and TrueType
  fonts, kerning, tracking, ligatures, hanging punctuation, letter
  spacing, paragraph-at-once adjustment, hyphenation by patterns for
  six languages, and groff's emulation (`-mg`).
- dpost, troff's output as PostScript.
- dpdf, troff's output as PDF. This is poroff's own: heirloom has none.
  It embeds the part of each font a document uses, and makes bookmarks,
  links and document information. It needs ghostscript only for EPS and
  PostScript pictures.
- tbl, eqn, neqn, checkeq, pic, grap, soelim, checknr and col.
- refer, indxbib, lookbib, sortbib, addbib and roffbib.
- ptx, vgrind, picpack, dhtml, ta and otf_info.

**What you will notice, coming from heirloom's:**

- `make install` puts `po` before each command's name (`potroff`,
  `potbl`, `podpost`), so poroff can sit beside groff and
  heirloom-doctools. `make install PROGRAM_PREFIX=` installs them under
  heirloom's names.
- Input and output are UTF-8 whatever the locale.
- Many of heirloom's fixed limits are gone, and its reads and writes
  outside its buffers are mended. So are some faults that lost or
  garbled text, such as `.ne` before the first page.
- troff and nroff warn, once each, of characters no font has.
- dpost and dpdf place PDF and SVG pictures as well as EPS, and dpdf JPEG
  and PNG ones too.
- `-mpdf`, new, has groff's `.pdfhref`, `.pdfinfo` and the like, so an
  `-ms` document can have bookmarks, links, and its table of contents at
  the front.
- `nroff -Tansi`, new, shows bold, italic and colours on a terminal.
- vgrind also knows Ada, Common Lisp, Oberon-2 and Scheme.
- pic and grap exit with status 1 after an error.

**Not yet:** troff catches no signals, reads no font collections
(`.ttc`, `.otc`), and has no `\m` or `\M`, groff's colour escapes.

**Building it** needs poc, GNU make, zlib, and five libraries: pounicode
0.1.0, pounix 0.1.0, pofonts 0.1.0, polibz 0.1.0 and poDateTime 1.0.0, or
later versions
([docs/user/building.md](docs/user/building.md)). `make install` puts it
in `~/.local/poroff`, with man pages and heirloom's four manuals as PDF
([docs/user/installing.md](docs/user/installing.md)). It is tested with
poc 0.21.0 on Linux, FreeBSD, NetBSD and OpenBSD.

poroff is a collection of works under several licences, mostly those of
the C it was translated from; [LICENSE](LICENSE) says which covers what.
