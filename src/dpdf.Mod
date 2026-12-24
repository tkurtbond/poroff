MODULE dpdf;
(*
 * CDDL HEADER START
 *
 * The contents of this file are subject to the terms of the
 * Common Development and Distribution License, Version 1.0 only
 * (the "License").  You may not use this file except in compliance
 * with the License.
 *
 * You can obtain a copy of the license at usr/src/OPENSOLARIS.LICENSE
 * or http://www.opensolaris.org/os/licensing.
 * See the License for the specific language governing permissions
 * and limitations under the License.
 *
 * When distributing Covered Code, include this CDDL HEADER in each
 * file and include the License file at usr/src/OPENSOLARIS.LICENSE.
 * If applicable, add the following below this CDDL HEADER, with the
 * fields enclosed by brackets "[]" replaced with your own identifying
 * information: Portions Copyright [yyyy] [name of copyright owner]
 *
 * CDDL HEADER END
 *)
(*
 * Copyright 1994 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*
 * Copyright 2002 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*
 * Copyright 1993 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "dpost.c	1.11	05/06/08 SMI"	 SVr4.0 1.2		*)
(*	from OpenSolaris "misc.c	1.6	05/06/08 SMI"	*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)dpost.c	1.176 (gritter) 8/19/08
 * Sccsid @(#)misc.c	1.14 (gritter) 12/25/06
 *)

(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* dpdf: troff's device-independent output, ditroff, as PDF (PLAN.md,
   Phase 16.4). From heirloom-doctools' troff/troff.d/dpost.d: dpost.c
   (main, options, setfont, t_font, t_charht, t_slant, put1s, put1,
   fontinit, t_init, t_page) and misc.c; CDDL, as they are. RoffDitroff
   reads the commands and DpostCore acts on them, as for dpost; this is
   the writer of PDF behind it. The PDF itself is new code, BSD 3-Clause
   (PdfFile, PdfEnc, DpdfFonts), with polout as a guide (#3a).

   A page is set as dpost.ps sets it: the same transformation (the
   paper's box, -p, -m, -a, -x, -y and the resolution) put before every
   page's content, in a stream of its own written at the end, when the
   paper's size is known; every glyph at the place troff gave it, in TJ
   arrays whose numbers take the viewer from where the glyph before left
   it (#3a); a font's size, x Height and x Slant in the text matrix, as
   changefont makes them.

   Phase 16.4, chunk 2: the text in the base fonts, not embedded, under
   devps and devpost, with dpost's options (those that mean nothing in
   PDF warned of and passed over, #1b) and -d, streams uncompressed
   (#2a). The rest is warned of, once each, and passed over: x X PS
   and PSSetup for good (#6a), and until the chunk that brings it,
   drawing, colors, baselines, paths, marks, links, pictures, supplied
   fonts and charlib's characters.

   Phase 16.4, chunk 4: draw.c's drawing, color.c's colors (reverse
   video as a box behind the text, measured by the font's FontBBox),
   BeginPath and DrawPath (dpost's parsebuf, its gsave levels as q and
   Q), with the PostScript of a raw color and of a path read for what
   PDF can say (#2a, #3b), and the text of a baseline set straight
   (#1a). PDF's coordinates here are dpost.ps's: y grows up the page
   from its top left corner, so ditroff's vpos is drawn at -vpos and a
   path's PostScript is taken as it is. Charlib's characters (dpost.c's
   charlib) are drawn as the build_ procedures of devpost's charlib
   files (CDDL) draw them, those files' drawings read at run time (#4a).

   Phase 16.4, chunk 5: x X PDFMark, Anchor, Link and ULink, and the
   links' looks, read by DpostCore as for dpost (#1a), made what
   ps2pdf makes of dpost's pdfmarks: the document's information, an
   outline of the bookmarks (closed ones closed, the page shown with
   it, #6a), a named destination in the catalog's /Dests for each
   bookmark and anchor, the later of a name made twice (#2a), and a
   link annotation on its page, to a destination or a URI. A
   destination's view and a link's box are the page's transformation
   of troff's place, as dpost's are under its default options (#3a).
   A bookmark is placed where dpost's lasty would place it: at the
   last character or move, else just above the page (placed). A link
   to a name never anchored is warned of and left out, and so is what
   is made where no page is shown (#4a), told apart from one to a name
   never anchored; -u warns of an anchor no link goes to.

   -M's printer's marks (Phase 17.11) are upstream's cutmarks.ps's,
   drawn about the TrimBox on every page.

   Differences from dpost, beyond PDF's own (docs/user/differences.md):
   - x X Track is passed over: every glyph is at troff's place already. *)

IMPORT MathL, RoffArgs, RoffData, RoffDev, RoffDiag, RoffFontMap,
  D := RoffDitroff, Getopt := RoffGetopt, Date := DpostDate,
  F := DpostFont, Out := DpostOut, S := RoffStrings, RoffAfm,
  C := DpostCore, P := PdfFile, Fonts := DpdfFonts, PdfEnc,
  Supply := DpostSupply, Embed := DpdfEmbed, Reals := RoffReals,
  Pic := DpostPicture, PicForm := DpdfPicture;

CONST
  Producer = "poroff dpdf (from Heirloom Documentation Tools dpost 8.77)";
  OptNames = "a:c:de:m:n:o:p:tuw:x:y:A:C:J:F:H:L:M:OP:R:S:T:DI";
  FractSize = D.FractSize;
  Digits = "0123456789abcdef";
  LineLength = 72;  (* a TJ array's line is broken after about this *)

  (* what is warned of once *)
  WDraw = 0; WColor = 1; WBaseline = 2; WPath = 3;
  WPicture = 6; WCharlib = 8; WPostScript = 9; WSetup = 10;
  WNoName = 12;
  (* -M's marks: cutmarks.ps's _cutmark_a, _cutmark_b, _cutmarklinewidth *)
  MarkA = 10; MarkB = 30; MarkWidth = 0.3D0;

  (* a color's kind *)
  GrayColor = 0; RgbColor = 1; CmykColor = 2;
  DefaultColor = "black";

  NDestHash = 512;  (* the named destinations' hash table's size *)

  (* the encodings dpost changes between, so far as they move its
     place for a bookmark: its own, reverse video's, SetText's *)
  PlainEncoding = 0; ReverseEncoding = 1; BaselineEncoding = 2;

TYPE
  (* A devps AFM file read for a devpost font of the same name *)
  PsAfms = POINTER TO PsAfmDesc;
  PsAfmDesc = RECORD
    name: S.String;  (* the devpost font's *)
    font: RoffAfm.Font;  (* NIL if there is none, or not of its font *)
    next: PsAfms
  END;

  (* the writer of PDF: DpostCore's commands, as dpdf does them *)
  Writer = POINTER TO WriterDesc;
  WriterDesc = RECORD (C.WriterDesc) END;

  Ints = POINTER TO ARRAY OF LONGINT;

  Matrix = C.Matrix;

  (* a color: a gray, RGB or CMYK, its components from 0 to 1 *)
  Color = RECORD kind: INTEGER; v: ARRAY 4 OF LONGREAL END;

  (* what a q saves of what dpdf keeps of the graphics state *)
  State = RECORD
    color: Color;
    pdfWidth, psWidth, drawPt, rise: LONGREAL;
    font: Fonts.Font
  END;

  Chars = POINTER TO ARRAY OF CHAR;
  RealArray = POINTER TO ARRAY OF LONGREAL;

  (* a named destination: its name, the page it is on, by index, and
     its place down the page, in troff's units; whether it is on a page
     shown, and if not, it is only a name made where no page is shown
     (#4a); an anchor's name as written, where it was made, and whether
     a link goes to it, for -u; in the hash table's chain (next) and in
     the order made (link) *)
  Dest = POINTER TO DestDesc;
  DestDesc = RECORD
    name, raw: S.String;
    pg: INTEGER;
    v: LONGREAL;
    shown, linked: BOOLEAN;
    line: LONGINT; printed: INTEGER;
    next, link: Dest
  END;

  (* the names of the links made where no page is shown, which link to
     their anchors all the same, for -u *)
  Name = POINTER TO NameDesc;
  NameDesc = RECORD name: S.String; next: Name END;

  (* a link: the page it is on, by index, and its box in troff's units;
     the destination's name (Anchor$...), or the URI if uri, and the
     name as troff gave it, for a message; its color, border and border
     style as they were set when it was made *)
  (* a page named, by its number in contents, or -1 for the top *)
  PageName = POINTER TO PageNameDesc;
  PageNameDesc = RECORD name: S.String; pg: LONGINT; next: PageName END;

  Annot = POINTER TO AnnotDesc;
  AnnotDesc = RECORD
    pg: INTEGER;
    v: ARRAY 4 OF INTEGER;
    line: LONGINT; printed: INTEGER;  (* where it was made, for a warning at the end *)
    target, raw: S.String;
    uri: BOOLEAN;
    color, border, style: S.String;
    next: Annot
  END;

TYPE
  (* a line "/R /Times-Roman def" of dpost.ps: the PostScript name of a
     font dpost sets by its internal name *)
  PsName = POINTER TO PsNameDesc;
  PsNameDesc = RECORD key, name: S.String; next: PsName END;

VAR
  pdf: P.File;
  (* the objects named before they are written: the catalog, the
     pages, the transformation put before every page, the resources *)
  catalog, pagesObj, prefix, resources: LONGINT;
  contents: Ints;  (* the pages' content streams, contents[0 .. npages-1] *)
  npages: INTEGER;
  (* the order the pages are shown in, order[0 .. norder-1] the pages'
     numbers in contents, the one being set among them; the place in it
     of the last page set, or that the next goes after (-1: at the top);
     and the pages named (x X pdf: pagename) *)
  order: Ints;
  norder, insert: INTEGER;
  pageNames: PageName;
  page: Out.Stream;  (* the page's content, or nowhere *)
  pageOn: BOOLEAN;  (* the page is written: -o *)
  trim: ARRAY 4 OF LONGREAL;  (* -M's TrimBox, llx lly urx ury *)
  marksObj: LONGINT;  (* -M's marks' content stream, or 0 *)

  fontdir: S.String;
  initialized, seenpage, compress: BOOLEAN;
  pictures: BOOLEAN;  (* x X PI's pictures are placed: not -O *)
  forms: Ints;  (* the pictures' forms placed, forms[0 .. nforms-1] *)
  nforms: INTEGER;
  copies, put1sIndex: INTEGER;
  warned: SET;
  bases: ARRAY F.NFont + 1 OF S.String;  (* devpost's base fonts, by position *)
  (* whether a position's font has been given to DpdfEmbed as supplied
     or mounted by path, since it was mounted *)
  sourced: ARRAY F.NFont + 1 OF BOOLEAN;
  psNames: PsName;  (* dpost.ps's names of the fonts, if read *)
  psNamesRead: BOOLEAN;

  (* the text being written: in BT, in a TJ array, in its hex string;
     the font, text matrix and rise set; vx, where the viewer has got to
     along the line; col, the line's length *)
  inText, inArray, inHex: BOOLEAN;
  curFont: Fonts.Font;
  tmA, tmC, tmD, vx, rise: LONGREAL;
  tmY, col: INTEGER;

  (* the path: its elements' operators, pathOp[0 .. nPath-1], with six
     numbers each in pathPt; the current point, (cpx, cpy), if hasCP,
     and the subpath's start; closed, if the subpath is closed *)
  pathOp: Chars; pathPt: RealArray; nPath: LONGINT;
  cpx, cpy, spx, spy: LONGREAL;
  hasCP, closed: BOOLEAN;
  inPath: BOOLEAN;  (* between BeginPath and DrawPath *)
  pathState, levelState: State;  (* saved by BeginPath, and by ParseBuf *)

  (* the lines' width: -w's, in points at 10 points (dpost.ps's
     linewidth), the width PostScript has (psWidth) and the width last
     written (pdfWidth, -1 if none), in the page's units, and the size it
     was set for (drawPt) *)
  lineWidth, psWidth, pdfWidth, drawPt: LONGREAL;

  (* the character last put, as troff numbers it (dpost's lastc): the
     name of a charlib character *)
  lastc: INTEGER;

  (* devps's DESC, and the devps AFM files read for devpost's fonts'
     own widths (PsAfm) *)
  psDev: RoffDev.Device;
  psAfms: PsAfms;

  (* colors: the color wanted (color.c's color), whether one other than
     black has been, the color set on the page, and for reverse video,
     the color behind the text *)
  color: ARRAY 500 OF CHAR;
  wantcolor, reverse: BOOLEAN;
  curColor, backColor: Color;

  (* reverse video: where the next box begins (lastend, -1 if where the
     text does); the line it is on (rvY, -1 if none); the text kept
     (rvRun), in its own stream, the page's kept in rvPage, its box
     begun at rvStart and ending at rvX; the box's bottom and top from
     the baseline (dY1, dY2), measured once (dYSet) *)
  lastend, rvY, rvStart: INTEGER;
  rvX: LONGREAL;
  rvRun, dYSet: BOOLEAN;
  rvPage: Out.Stream;
  dY1, dY2: LONGREAL;

  (* the PDF marks: the named destinations, in a hash table and in the
     order made (dests to lastDest), and the links, in order *)
  destTab: ARRAY NDestHash OF Dest;
  dests, lastDest: Dest;
  annots, lastAnnot: Annot;
  offLinks: Name;  (* the links made where no page is shown *)
  warnUnlinked: BOOLEAN;  (* -u: warn of an anchor no link goes to *)
  (* whether dpost would set a bookmark at the place down the page:
     whether a character has been set, or the point moved to, since the
     page began, or since drawing, a baseline or a change of encoding
     (dpost's lasty >= 0); and the encoding dpost would have *)
  placed: BOOLEAN;
  encoding: INTEGER;

  writer: Writer;

(* Warnings *)

(* msg, the first time w is met *)
PROCEDURE Warn(w: INTEGER; msg-: ARRAY OF CHAR);
BEGIN
  IF ~(w IN warned) THEN
    INCL(warned, w);
    RoffDiag.Begin; RoffDiag.String(msg); C.Fail(FALSE)
  END
END Warn;

(* x rounded to places decimals, as PdfFile.Real writes it *)
PROCEDURE Round(x: LONGREAL; places: INTEGER): LONGREAL;
  VAR p: LONGREAL; i: INTEGER;
BEGIN
  p := 1;
  FOR i := 1 TO places DO p := p * 10 END;
  (* stored as a double, so two values rounded alike compare equal on
     the x87 too, where a quotient left in a register keeps 64 bits of
     mantissa (Arc's test of the current point) *)
  IF x < 0 THEN RETURN Reals.Double(-ENTIER(-x * p + 0.5D0) / p)
  ELSE RETURN Reals.Double(ENTIER(x * p + 0.5D0) / p)
  END
END Round;

(* Fonts and sizes, as dpost has them *)

(* Font position n is used next: setfont *)
PROCEDURE SetFont(n: INTEGER);
BEGIN
  IF (n < 0) OR (n > F.NFont) THEN
    RoffDiag.Begin; RoffDiag.String("illegal font "); RoffDiag.Int(n);
    C.Fail(TRUE);
    RETURN  (* with -I: decision 11 *)
  END;
  IF (F.mounts[n].name = NIL) & (F.mounts[n].number = 0) THEN F.LoadDefault END;
  IF (F.mounts[n].name = NIL) & (F.mounts[n].number = 0) THEN
    RoffDiag.Begin; RoffDiag.String("font "); RoffDiag.Int(n);
    RoffDiag.String(" not loaded: check 'dpost' input for 'x font ");
    RoffDiag.Int(n); RoffDiag.String(" XXX' before 'f"); RoffDiag.Int(n);
    RoffDiag.Char("'"); C.Fail(TRUE)
  END;
  C.font := n; C.subfont := 0;
  C.horscale := 1
END SetFont;

(* f's position, with the special fonts loaded after the last, once a
   page has begun: t_font *)
PROCEDURE TFont(s-: ARRAY OF CHAR): INTEGER;
  VAR n: INTEGER;
BEGIN
  n := S.Atoi(s, 0);
  IF seenpage THEN
    IF (n < 0) OR (n > F.nfonts) THEN
      RoffDiag.Begin; RoffDiag.String("illegal font position "); RoffDiag.Int(n);
      C.Fail(TRUE)
    END;
    IF ~F.gotspecial OR ~F.gotregular THEN F.LoadSpecial END
  END;
  RETURN n
END TFont;

(* setsize *)
PROCEDURE SetSize(n: INTEGER; f: REAL);
BEGIN
  C.size := n; C.fractsize := f;
  C.horscale := 1
END SetSize;

(* x Height: t_charht *)
PROCEDURE TCharht(n: INTEGER; f: REAL);
BEGIN
  IF n = FractSize THEN F.mounts[C.font].height := f
  ELSIF (C.size # FractSize) & (C.pstab # NIL) & (n = C.pstab[C.size - 1]) THEN
    F.mounts[C.font].height := 0
  ELSE F.mounts[C.font].height := n
  END
END TCharht;

(* x Slant: t_slant *)
PROCEDURE TSlant(n: INTEGER);
BEGIN
  F.mounts[C.font].slant := n
END TSlant;

(* The size in points *)
PROCEDURE PointSize(): LONGREAL;
BEGIN
  IF C.size # FractSize THEN
    IF C.pstab = NIL THEN RETURN 0 END;
    RETURN C.pstab[C.size - 1]
  END;
  RETURN C.fractsize
END PointSize;

(* The font matrix of position k at the size set, [a 0 c d 0 0], in the
   page's units: dpost.ps's f, h and changefont *)
PROCEDURE FontMatrix(k: INTEGER; VAR a, c, d: LONGREAL);
  VAR pt, size, h: LONGREAL; m: F.Mount;
BEGIN
  pt := PointSize();
  size := pt * C.res / 72;
  a := size * C.horscale; c := 0; d := size;
  m := F.mounts[k];
  IF ((m.height # 0) OR (m.slant # 0)) & (pt # 0) THEN
    IF m.height # 0 THEN h := m.height / pt ELSE h := 1 END;
    c := h * MathL.tan(m.slant * MathL.pi / 180) * a;
    d := h * size
  END
END FontMatrix;

(* The next word of buf[i ..], or NIL at its end *)
PROCEDURE NextWord(buf-: ARRAY OF CHAR; n: LONGINT; VAR i: LONGINT): S.String;
  VAR start: LONGINT;
BEGIN
  WHILE (i < n) & S.IsSpace(buf[i]) DO INC(i) END;
  start := i;
  WHILE (i < n) & ~S.IsSpace(buf[i]) DO INC(i) END;
  IF i > start THEN RETURN S.Sub(buf, start, i - start) ELSE RETURN NIL END
END NextWord;

(* Read dpost.ps's names of the fonts: every three words "/KEY /Name
   def", but for those named as themselves (S and S1, which the
   prologue builds; their .name files say what from). dpost writes a font's internal name ("Hb"), which the prologue
   turns into a PostScript name (/Helvetica-Narrow-Bold) *)
PROCEDURE ReadPsNames;
  VAR path, buf, a, b, c: S.String; n, i: LONGINT; p: PsName;
BEGIN
  psNamesRead := TRUE;
  path := S.Concat(RoffData.pstDir^, "/dpost.ps");
  IF F.Slurp(path^, buf, n) THEN
    i := 0; a := NextWord(buf^, n, i); b := NextWord(buf^, n, i);
    c := NextWord(buf^, n, i);
    WHILE c # NIL DO
      IF (a[0] = "/") & (b[0] = "/") & S.Equal(c^, "def") & (a[1] # 0X) & (b[1] # 0X) THEN
        NEW(p); p.key := S.Sub(a^, 1, S.Length(a^) - 1);
        p.name := S.Sub(b^, 1, S.Length(b^) - 1);
        IF S.Equal(p.key^, p.name^) THEN p := NIL  (* S, S1: built in the prologue *)
        ELSE p.next := psNames; psNames := p
        END
      END;
      a := b; b := c; c := NextWord(buf^, n, i)
    END
  END
END ReadPsNames;

(* The base font of devpost's position k: its name in dpost.ps's table,
   or its .name file's first word, or its own name *)
PROCEDURE Base(k: INTEGER): S.String;
  VAR path, rd, word: S.String; p: PsName;
BEGIN
  IF bases[k] = NIL THEN
    IF ~psNamesRead THEN ReadPsNames END;
    p := psNames;
    WHILE (p # NIL) & ~S.Equal(p.key^, F.mounts[k].name^) DO p := p.next END;
    IF p # NIL THEN bases[k] := p.name
    ELSE
      rd := C.RealDev();
      path := S.Concat3(fontdir^, "/dev", rd^);
      path := S.Concat3(path^, "/", F.mounts[k].name^);
      path := S.Concat(path^, ".name");
      IF F.FirstWord(path^, word) THEN bases[k] := word
      ELSE bases[k] := F.mounts[k].name
      END
    END
  END;
  RETURN bases[k]
END Base;

(* Text *)

PROCEDURE CloseHex;
BEGIN
  IF inHex THEN Out.Char(page, ">"); INC(col); inHex := FALSE END
END CloseHex;

PROCEDURE CloseArray;
BEGIN
  CloseHex;
  IF inArray THEN Out.String(page, "]TJ"); Out.Ln(page); inArray := FALSE END
END CloseArray;

PROCEDURE EndText;
BEGIN
  CloseArray;
  IF inText THEN Out.String(page, "ET"); Out.Ln(page); inText := FALSE END
END EndText;

(* A new page's text state *)
PROCEDURE ResetText;
BEGIN
  inText := FALSE; inArray := FALSE; inHex := FALSE;
  curFont := NIL; rise := 0; tmA := 0; tmC := 0; tmD := 0; tmY := 0;
  vx := 0; col := 0
END ResetText;

(* In a TJ array, its line broken if it is long *)
PROCEDURE OpenArray;
BEGIN
  IF ~inArray THEN Out.Char(page, "["); inArray := TRUE; col := 1
  ELSIF col >= LineLength THEN Out.Ln(page); col := 0
  END
END OpenArray;

(* Glyph code of t, w thousandths of an em wide, with its origin at
   (x, -y) and its matrix [a 0 c d], raised r ems *)
PROCEDURE Show(t: Fonts.Font; code: INTEGER; w, a, c, d, x: LONGREAL; y: INTEGER;
    r: LONGREAL);
  VAR tj: LONGREAL; res: ARRAY 16 OF CHAR;
BEGIN
  IF ~inText OR (a # tmA) OR (c # tmC) OR (d # tmD) OR (y # tmY) THEN
    CloseArray;
    IF ~inText THEN Out.String(page, "BT"); Out.Ln(page); inText := TRUE END;
    P.Real(page, a, 4); Out.String(page, " 0 "); P.Real(page, c, 4);
    Out.Char(page, " "); P.Real(page, d, 4); Out.Char(page, " ");
    P.Real(page, x, 3); Out.Char(page, " "); Out.Int(page, -y);
    Out.String(page, " Tm"); Out.Ln(page);
    tmA := a; tmC := c; tmD := d; tmY := y; vx := x
  END;
  IF t # curFont THEN
    CloseArray;
    Fonts.ResName(t, res); P.Name(page, res); Out.String(page, " 1 Tf");
    Out.Ln(page);
    curFont := t
  END;
  IF r # rise THEN
    CloseArray;
    P.Real(page, r, 3); Out.String(page, " Ts"); Out.Ln(page);
    rise := r
  END;
  tj := Round((vx - x) * 1000 / a, 2);
  IF tj # 0 THEN
    OpenArray; CloseHex;
    P.Real(page, tj, 2); INC(col, 8);
    vx := vx - tj * a / 1000
  END;
  OpenArray;
  IF ~inHex THEN Out.Char(page, "<"); INC(col); inHex := TRUE END;
  IF Fonts.Wide(t) THEN
    Out.Hex(page, code DIV 256, Digits); Out.Hex(page, code MOD 256, Digits); INC(col, 4)
  ELSE Out.Hex(page, code, Digits); INC(col, 2)
  END;
  vx := vx + w * a / 1000
END Show;

(* Colors: color.c and color.ps *)

PROCEDURE Gray(VAR c: Color; v: LONGREAL);
BEGIN
  c.kind := GrayColor; c.v[0] := v
END Gray;

PROCEDURE Rgb(VAR c: Color; r, g, b: LONGREAL);
BEGIN
  c.kind := RgbColor; c.v[0] := r; c.v[1] := g; c.v[2] := b
END Rgb;

(* PostScript's sethsbcolor: hue, saturation and brightness as RGB *)
PROCEDURE Hsb(VAR c: Color; h, s, b: LONGREAL);
  VAR i: INTEGER; f, p, q, t: LONGREAL;
BEGIN
  h := h * 6; i := SHORT(ENTIER(h)); f := h - i;
  IF i >= 6 THEN i := 0; f := 0 END;
  p := b * (1 - s); q := b * (1 - s * f); t := b * (1 - s * (1 - f));
  CASE i OF
  | 0: Rgb(c, b, t, p)
  | 1: Rgb(c, q, b, p)
  | 2: Rgb(c, p, b, t)
  | 3: Rgb(c, p, q, b)
  | 4: Rgb(c, t, p, b)
  | 5: Rgb(c, b, p, q)
  END
END Hsb;

(* The color named name in color.ps's colordict; FALSE if there is none *)
PROCEDURE Named(name-: ARRAY OF CHAR; VAR c: Color): BOOLEAN;
BEGIN
  IF S.Equal(name, "red") THEN Rgb(c, 1, 0, 0)
  ELSIF S.Equal(name, "green") THEN Rgb(c, 0, 1, 0)
  ELSIF S.Equal(name, "blue") THEN Rgb(c, 0, 0, 1)
  ELSIF S.Equal(name, "cyan") THEN Rgb(c, 0, 1, 1)
  ELSIF S.Equal(name, "magenta") THEN Rgb(c, 1, 0, 1)
  ELSIF S.Equal(name, "yellow") THEN Rgb(c, 1, 1, 0)
  ELSIF S.Equal(name, "white") THEN Rgb(c, 1, 1, 1)
  ELSIF S.Equal(name, "black") THEN Rgb(c, 0, 0, 0)
  ELSE RETURN FALSE
  END;
  RETURN TRUE
END Named;

(* The color that op makes of the numbers st[n-k .. n-1], with k the
   numbers it takes: PostScript's setgray, setrgbcolor, sethsbcolor
   and setcmykcolor, and color.ps's rgb, hsb and cmyk; k is -1 if op
   is none of them, or if there are fewer than k numbers *)
PROCEDURE ColorOp(op-: ARRAY OF CHAR; VAR st: ARRAY OF LONGREAL; n: INTEGER;
    VAR c: Color): INTEGER;
  VAR k, i: INTEGER;
BEGIN
  IF S.Equal(op, "setgray") THEN k := 1
  ELSIF S.Equal(op, "setrgbcolor") OR S.Equal(op, "rgb")
      OR S.Equal(op, "sethsbcolor") OR S.Equal(op, "hsb") THEN k := 3
  ELSIF S.Equal(op, "setcmykcolor") OR S.Equal(op, "cmyk") THEN k := 4
  ELSE RETURN -1
  END;
  IF n < k THEN RETURN -1 END;
  (* PostScript takes a component outside 0 to 1 as its nearer end *)
  FOR i := n - k TO n - 1 DO
    IF st[i] < 0 THEN st[i] := 0 ELSIF st[i] > 1 THEN st[i] := 1 END
  END;
  IF k = 1 THEN Gray(c, st[n - 1])
  ELSIF k = 4 THEN
    c.kind := CmykColor;
    FOR i := 0 TO 3 DO c.v[i] := st[n - 4 + i] END
  ELSIF (op[0] = "h") OR (op[3] = "h") THEN Hsb(c, st[n - 3], st[n - 2], st[n - 1])
  ELSE Rgb(c, st[n - 3], st[n - 2], st[n - 1])
  END;
  RETURN k
END ColorOp;

(* Whether s is a number as PostScript writes one: a sign, digits with a
   point, an exponent *)
PROCEDURE IsNumber(s-: ARRAY OF CHAR): BOOLEAN;
  VAR i: LONGINT; digits: BOOLEAN;
BEGIN
  i := 0; digits := FALSE;
  IF (s[0] = "-") OR (s[0] = "+") THEN INC(i) END;
  WHILE (s[i] >= "0") & (s[i] <= "9") DO INC(i); digits := TRUE END;
  IF s[i] = "." THEN
    INC(i);
    WHILE (s[i] >= "0") & (s[i] <= "9") DO INC(i); digits := TRUE END
  END;
  IF digits & ((s[i] = "e") OR (s[i] = "E")) THEN
    INC(i);
    IF (s[i] = "-") OR (s[i] = "+") THEN INC(i) END;
    IF (s[i] < "0") OR (s[i] > "9") THEN RETURN FALSE END;
    WHILE (s[i] >= "0") & (s[i] <= "9") DO INC(i) END
  END;
  RETURN digits & (s[i] = 0X)
END IsNumber;

(* The color of a PostScript one, numbers then one of ColorOp's
   operators (#2a); FALSE if it is anything else *)
PROCEDURE RawColor(text-: ARRAY OF CHAR; VAR c: Color): BOOLEAN;
  VAR i, len: LONGINT; w: S.String; st: ARRAY 4 OF LONGREAL; n: INTEGER;
BEGIN
  i := 0; len := S.Length(text); n := 0;
  w := NextWord(text, len, i);
  WHILE (w # NIL) & IsNumber(w^) DO
    IF n = LEN(st) THEN RETURN FALSE END;
    st[n] := C.Atof(w^); INC(n);
    w := NextWord(text, len, i)
  END;
  RETURN (w # NIL) & (ColorOp(w^, st, n, c) = n) & (NextWord(text, len, i) = NIL)
END RawColor;

PROCEDURE SameColor(VAR a, b: Color): BOOLEAN;
  VAR i: INTEGER;
BEGIN
  IF a.kind # b.kind THEN RETURN FALSE END;
  FOR i := 0 TO 3 DO
    IF a.v[i] # b.v[i] THEN RETURN FALSE END
  END;
  RETURN TRUE
END SameColor;

(* c's operators, for filling and for stroking, as PostScript's one
   color is both *)
PROCEDURE PutColor(VAR c: Color);
  VAR i, n: INTEGER; op: ARRAY 3 OF CHAR;
BEGIN
  CASE c.kind OF
  | GrayColor: n := 1; op := "g"
  | RgbColor: n := 3; op := "rg"
  | CmykColor: n := 4; op := "k"
  END;
  FOR i := 0 TO n - 1 DO P.Real(page, c.v[i], 4); Out.Char(page, " ") END;
  Out.String(page, op); Out.Char(page, " ");
  FOR i := 0 TO n - 1 DO P.Real(page, c.v[i], 4); Out.Char(page, " ") END;
  op[0] := CAP(op[0]); op[1] := CAP(op[1]);
  Out.String(page, op); Out.Ln(page)
END PutColor;

(* The page's color is c from here *)
PROCEDURE SetPageColor(VAR c: Color);
BEGIN
  IF ~SameColor(c, curColor) THEN PutColor(c); curColor := c END
END SetPageColor;

(* Reverse video. As dpost does, a box of the background color is put
   behind the text of a line, from where it began, or where the last box
   ended, to the end of its last character, rvslop beyond each end; it
   is as tall as the font's box (FontBBox), measured on the first text
   after the color was set. The text is kept apart until the box is
   written before it. *)

(* The box behind the text kept, then the text *)
PROCEDURE RvFlush;
  VAR text: Out.Stream; slop, x1, x2: INTEGER;
BEGIN
  IF rvRun THEN
    EndText;
    text := page; page := rvPage; rvRun := FALSE;
    slop := C.Trunc(C.res * 0.025D0);
    x1 := rvStart - slop; x2 := C.Trunc(rvX + 0.5D0) + slop;
    Out.String(page, "q"); Out.Ln(page);
    PutColor(backColor);
    Out.Int(page, x1); Out.Char(page, " "); P.Real(page, -rvY + dY1, 2);
    Out.Char(page, " "); Out.Int(page, x2 - x1); Out.Char(page, " ");
    P.Real(page, dY2 - dY1, 2); Out.String(page, " re f"); Out.Ln(page);
    Out.String(page, "Q"); Out.Ln(page);
    Out.Append(page, text);
    lastend := C.Trunc(rvX + 0.5D0 + 2 * slop)
  END
END RvFlush;

(* What is not text is written next: the text ended *)
PROCEDURE Graphic;
BEGIN
  RvFlush; EndText
END Graphic;

(* A character of t, adv wide, its font's matrix's height d, is set in
   reverse video: where its box begins, and the text kept *)
PROCEDURE RvChar(t: Fonts.Font; d, adv: LONGREAL);
  VAR lly, ury: LONGREAL;
BEGIN
  IF C.vpos # rvY THEN RvFlush; lastend := C.hpos; rvY := C.vpos
  ELSIF lastend = -1 THEN lastend := C.hpos
  END;
  IF ~rvRun THEN
    EndText;
    rvPage := page; page := Out.New(); rvRun := TRUE; rvStart := lastend;
    IF ~dYSet THEN
      Fonts.Box(t, lly, ury); dY1 := lly * d / 1000; dY2 := ury * d / 1000;
      dYSet := TRUE
    END
  END;
  rvX := C.hpos + adv
END RvChar;

(* x X SetColor: the color wanted from here, in lower case, cut at a
   newline and at 499 bytes as the C's color[500] is, black if it is
   empty: newcolor, as dpost has it *)
PROCEDURE NewColor(text-: ARRAY OF CHAR);
  VAR i, j, k: LONGINT;
BEGIN
  i := 0;
  WHILE (text[i] = " ") OR (text[i] = ":") DO INC(i) END;
  j := 0;
  WHILE (j < LEN(color) - 1) & (text[i] # 0X) & (text[i] # 0AX) DO
    IF (text[i] >= "A") & (text[i] <= "Z") THEN
      color[j] := CHR(ORD(text[i]) - ORD("A") + ORD("a"))
    ELSE color[j] := text[i]
    END;
    INC(i); INC(j)
  END;
  IF j = 0 THEN COPY(DefaultColor, color) ELSE color[j] := 0X END;
  IF (color[0] >= "a") & (color[0] <= "z") THEN
    i := 0;
    WHILE (color[i] # 0X) & (color[i] # " ") DO INC(i) END;
    k := i;
    WHILE color[k] = " " DO INC(k) END;
    IF (k > i) & (color[k] = "o") & (color[k + 1] = "n") THEN
      INC(k, 2);
      WHILE color[k] = " " DO INC(k) END;
      IF color[k] = 0X THEN
        color[i] := 0X;
        RoffDiag.Begin;
        RoffDiag.String("missing background color in SetColor"); C.Fail(FALSE)
      END
    END
  END;
  IF color # DefaultColor THEN wantcolor := TRUE END
END NewColor;

(* Sets the color wanted, if one has been: setcolor. A color that
   doesn't begin with a lower case letter is PostScript, read if it is
   numbers and a color's operator, else drawn black, warned of (#2a);
   otherwise it is a name, black if color.ps hasn't it, and a second
   name after it, or after "on", is the color behind the text, which is
   set in reverse video, white on black if either name is unknown. *)
PROCEDURE SetColor;
  VAR i, j: LONGINT; fg, bg: ARRAY LEN(color) OF CHAR; c: Color; enc: INTEGER;
BEGIN
  IF wantcolor THEN
    Graphic;
    lastend := -1; rvY := -1; dYSet := FALSE; reverse := FALSE;
    IF (color[0] < "a") OR (color[0] > "z") THEN
      IF ~RawColor(color, c) THEN
        Warn(WColor, "a color in PostScript that isn't numbers and setgray, setrgbcolor, sethsbcolor, setcmykcolor, rgb, hsb or cmyk is drawn black");
        Gray(c, 0)
      END
    ELSE
      i := 0;
      WHILE (color[i] # 0X) & (color[i] # " ") DO fg[i] := color[i]; INC(i) END;
      fg[i] := 0X;
      WHILE color[i] = " " DO INC(i) END;
      IF (color[i] = "o") & (color[i + 1] = "n") & (color[i + 2] = " ") THEN
        INC(i, 3)
      END;
      j := 0;
      WHILE color[i] # 0X DO bg[j] := color[i]; INC(i); INC(j) END;
      bg[j] := 0X;
      IF bg[0] = 0X THEN
        IF ~Named(fg, c) THEN Rgb(c, 0, 0, 0) END  (* color.ps's /black *)
      ELSE
        reverse := TRUE;
        IF ~Named(fg, c) OR ~Named(bg, backColor) THEN
          Rgb(c, 1, 1, 1); Rgb(backColor, 0, 0, 0)
        END
      END
    END;
    SetPageColor(c);
    IF reverse THEN enc := ReverseEncoding ELSE enc := PlainEncoding END;
    IF enc # encoding THEN encoding := enc; placed := FALSE END
  END
END SetColor;

(* How far the character at index i of position k moves the point, as
   dpost's put1 reckons it (lastw), without x X Track *)
PROCEDURE Advance(k, i: INTEGER): REAL;
  VAR m: F.Mount; n: INTEGER; w: REAL;
BEGIN
  m := F.mounts[k];
  IF (m.width = NIL) OR (i >= LEN(m.width^)) OR (F.dev = NIL) THEN RETURN 0 END;
  IF C.size # FractSize THEN
    n := (m.width[i] * C.pstab[C.size - 1] + C.unitwidth DIV 2) DIV C.unitwidth
  ELSE
    w := m.width[i] * C.fractsize; w := w + C.unitwidth DIV 2;
    w := w / C.unitwidth; n := C.Trunc(w)
  END;
  w := C.horscale * (C.res / F.dev.res) * n;
  IF C.res = F.dev.res THEN w := C.Trunc(w) END;
  RETURN w
END Advance;

(* The index of character c - 32 in font position k's tables, or 0 *)
PROCEDURE Fit(k, c: INTEGER): INTEGER;
  VAR t: RoffDev.Ints;
BEGIN
  t := F.mounts[k].fitab;
  IF (t = NIL) OR (c >= LEN(t^)) THEN RETURN 0 END;
  RETURN t[c]
END Fit;

(* Drawing: draw.ps's procedures, and dpost's drawing functions, as PDF.
   A path is built here, in the page's units, x right and y up (troff's
   vpos negated), as PostScript builds it, and written when it is
   painted; PostScript's current point is kept with it. *)

(* An element of the path: op, "m", "l", "c" or "h", with its points *)
PROCEDURE PathAdd(op: CHAR; x1, y1, x2, y2, x3, y3: LONGREAL);
  VAR o: Chars; p: RealArray; i: LONGINT;
BEGIN
  IF nPath = LEN(pathOp^) THEN
    NEW(o, 2 * nPath); NEW(p, 2 * LEN(pathPt^));
    FOR i := 0 TO nPath - 1 DO o[i] := pathOp[i] END;
    FOR i := 0 TO 6 * nPath - 1 DO p[i] := pathPt[i] END;
    pathOp := o; pathPt := p
  END;
  pathOp[nPath] := op;
  i := 6 * nPath;
  pathPt[i] := x1; pathPt[i + 1] := y1; pathPt[i + 2] := x2;
  pathPt[i + 3] := y2; pathPt[i + 4] := x3; pathPt[i + 5] := y3;
  INC(nPath)
END PathAdd;

PROCEDURE NewPath;
BEGIN
  nPath := 0; hasCP := FALSE; closed := FALSE
END NewPath;

PROCEDURE MoveTo(x, y: LONGREAL);
BEGIN
  (* a moveto after a moveto replaces it, as in PostScript *)
  IF (nPath > 0) & (pathOp[nPath - 1] = "m") THEN DEC(nPath) END;
  PathAdd("m", x, y, 0, 0, 0, 0);
  cpx := x; cpy := y; spx := x; spy := y; hasCP := TRUE; closed := FALSE
END MoveTo;

(* After closepath the current point is the subpath's start, and a new
   subpath begins there with the next segment *)
PROCEDURE Open;
BEGIN
  IF closed THEN MoveTo(cpx, cpy) END
END Open;

PROCEDURE LineTo(x, y: LONGREAL);
BEGIN
  IF ~hasCP THEN MoveTo(x, y)
  ELSE Open; PathAdd("l", x, y, 0, 0, 0, 0); cpx := x; cpy := y
  END
END LineTo;

PROCEDURE CurveTo(x1, y1, x2, y2, x3, y3: LONGREAL);
BEGIN
  IF ~hasCP THEN MoveTo(x1, y1) END;
  Open;
  PathAdd("c", x1, y1, x2, y2, x3, y3); cpx := x3; cpy := y3
END CurveTo;

PROCEDURE ClosePath;
BEGIN
  IF hasCP & ~closed THEN
    PathAdd("h", 0, 0, 0, 0, 0, 0); cpx := spx; cpy := spy; closed := TRUE
  END
END ClosePath;

(* An arc of the ellipse at (cx, cy) with radii rx and ry, from angle a1
   to a2 in degrees, counter-clockwise, or clockwise if cw, joined to
   the current point by a line, as PostScript's arc and arcn do; in
   Bézier curves of at most a quarter turn each *)
PROCEDURE Arc(cx, cy, rx, ry, a1, a2: LONGREAL; cw: BOOLEAN);
  VAR sweep, t0, t1, k, c0, s0, c1, s1, x, y: LONGREAL; n, i: INTEGER;
BEGIN
  IF cw THEN
    WHILE a2 > a1 DO a2 := a2 - 360 END
  ELSE
    WHILE a2 < a1 DO a2 := a2 + 360 END
  END;
  t0 := a1 * MathL.pi / 180; sweep := (a2 - a1) * MathL.pi / 180;
  x := cx + rx * MathL.cos(t0); y := cy + ry * MathL.sin(t0);
  IF ~hasCP THEN MoveTo(x, y)
  ELSIF (Round(x, 2) # Round(cpx, 2)) OR (Round(y, 2) # Round(cpy, 2)) OR closed THEN
    LineTo(x, y)
  END;
  IF sweep # 0 THEN
    n := SHORT(ENTIER(ABS(sweep) / (MathL.pi / 2) - 1.0D-9)) + 1;
    sweep := sweep / n;
    k := 4.0D0 / 3 * MathL.tan(sweep / 4);
    FOR i := 1 TO n DO
      t1 := t0 + sweep;
      c0 := MathL.cos(t0); s0 := MathL.sin(t0);
      c1 := MathL.cos(t1); s1 := MathL.sin(t1);
      CurveTo(cx + rx * (c0 - k * s0), cy + ry * (s0 + k * c0),
        cx + rx * (c1 + k * s1), cy + ry * (s1 - k * c1),
        cx + rx * c1, cy + ry * s1);
      t0 := t1
    END
  END
END Arc;

(* The path, reversed as PostScript's reversepath reverses it: each
   subpath from its end, closed if it was *)
PROCEDURE ReversePath;
  VAR o: Chars; p: RealArray; n, i, j, end, k: LONGINT; close: BOOLEAN;
    x, y: LONGREAL;

  PROCEDURE Put(op: CHAR; x1, y1, x2, y2, x3, y3: LONGREAL);
  BEGIN
    o[n] := op; k := 6 * n;
    p[k] := x1; p[k + 1] := y1; p[k + 2] := x2; p[k + 3] := y2;
    p[k + 4] := x3; p[k + 5] := y3;
    INC(n)
  END Put;

BEGIN
  IF nPath = 0 THEN RETURN END;
  NEW(o, LEN(pathOp^)); NEW(p, LEN(pathPt^)); n := 0;
  i := 0;
  WHILE i < nPath DO
    (* a subpath: its moveto at i, its segments to end - 1 *)
    end := i + 1;
    WHILE (end < nPath) & (pathOp[end] # "m") & (pathOp[end] # "h") DO INC(end) END;
    close := (end < nPath) & (pathOp[end] = "h");
    (* the end point of the last segment *)
    j := end - 1;
    IF pathOp[j] = "c" THEN x := pathPt[6 * j + 4]; y := pathPt[6 * j + 5]
    ELSE x := pathPt[6 * j]; y := pathPt[6 * j + 1]
    END;
    Put("m", x, y, 0, 0, 0, 0);
    WHILE j > i DO
      (* the segment j, from the end of j - 1 to its own, drawn back *)
      IF pathOp[j - 1] = "c" THEN x := pathPt[6 * (j - 1) + 4]; y := pathPt[6 * (j - 1) + 5]
      ELSE x := pathPt[6 * (j - 1)]; y := pathPt[6 * (j - 1) + 1]
      END;
      IF pathOp[j] = "c" THEN
        Put("c", pathPt[6 * j + 2], pathPt[6 * j + 3], pathPt[6 * j],
          pathPt[6 * j + 1], x, y)
      ELSE Put("l", x, y, 0, 0, 0, 0)
      END;
      DEC(j)
    END;
    IF close THEN Put("h", 0, 0, 0, 0, 0, 0); INC(end) END;
    i := end
  END;
  pathOp := o; pathPt := p; nPath := n;
  (* the current point is the last subpath's end, as reversed *)
  IF o[n - 1] = "h" THEN
    j := n - 2;
    WHILE o[j] # "m" DO DEC(j) END;
    cpx := p[6 * j]; cpy := p[6 * j + 1]; closed := TRUE
  ELSE
    j := n - 1;
    IF o[j] = "c" THEN cpx := p[6 * j + 4]; cpy := p[6 * j + 5]
    ELSE cpx := p[6 * j]; cpy := p[6 * j + 1]
    END;
    closed := FALSE;
    WHILE o[j] # "m" DO DEC(j) END
  END;
  spx := p[6 * j]; spy := p[6 * j + 1]
END ReversePath;

PROCEDURE Coord(x: LONGREAL);
BEGIN
  P.Real(page, x, 2); Out.Char(page, " ")
END Coord;

(* The path, painted with op; with the line's width first if it is
   stroked *)
PROCEDURE Paint(op-: ARRAY OF CHAR; stroke: BOOLEAN);
  VAR i, k: LONGINT;
BEGIN
  IF nPath = 0 THEN RETURN END;
  IF stroke & (pdfWidth # psWidth) THEN
    P.Real(page, psWidth, 3); Out.String(page, " w"); Out.Ln(page);
    pdfWidth := psWidth
  END;
  FOR i := 0 TO nPath - 1 DO
    k := 6 * i;
    CASE pathOp[i] OF
    | "m", "l": Coord(pathPt[k]); Coord(pathPt[k + 1])
    | "c":
      Coord(pathPt[k]); Coord(pathPt[k + 1]); Coord(pathPt[k + 2]);
      Coord(pathPt[k + 3]); Coord(pathPt[k + 4]); Coord(pathPt[k + 5])
    | "h":
    END;
    Out.Char(page, pathOp[i]); Out.Ln(page)
  END;
  Out.String(page, op); Out.Ln(page)
END Paint;

(* The font at position k, named base, its first use since it was
   mounted: supplied as dpost supplies it (DpostSupply), its errors
   dpost's (#4a), and if it was, or if it was mounted by path, given to
   DpdfEmbed to embed from its own file (#2a, #3a) *)
PROCEDURE Source(k: INTEGER; base: S.String);
  VAR m: F.Mount; dir, path, kind: S.String; level: INTEGER;
BEGIN
  sourced[k] := TRUE; m := F.mounts[k];
  dir := S.Concat3(fontdir^, "/dev", C.devname^);
  level := 1;
  IF Supply.Do(base^, dir^, 0, level) & Supply.Supplied(base^, path, kind) THEN
    Embed.Supply(base^, path^, kind^)
  END;
  IF (m.afm # NIL) & ((m.afm.font.type = RoffAfm.Otf) OR (m.afm.font.type = RoffAfm.Ttf)) THEN
    Embed.Mount(base^, m.afm.font)
  END
END Source;

(* The font, code, width (thousandths of an em) and move (dx, dy) of the
   glyph at index i of position k: 0; 1 if it is charlib's, code its
   code; 2 if it has none, warned of *)
PROCEDURE Resolve(k, i: INTEGER; VAR t: Fonts.Font; VAR code: INTEGER;
    VAR w, dx, dy: LONGREAL): INTEGER;
  VAR m: F.Mount; af: RoffAfm.Font; name, base: S.String; adjust: INTEGER;
BEGIN
  m := F.mounts[k]; name := NIL;
  IF m.afm # NIL THEN
    af := m.afm.font; base := af.fontname;
    IF (af.names # NIL) & (i < LEN(af.names^)) THEN name := af.names[i] END;
    IF name = NIL THEN code := m.code[i]; RETURN 1 END;
    IF ODD(af.spec DIV RoffAfm.S) THEN adjust := Fonts.SymbolPs
    ELSIF ODD(af.spec DIV RoffAfm.S1) THEN adjust := Fonts.Times1
    ELSE adjust := Fonts.Plain
    END
  ELSE
    code := m.code[i];
    IF code < 32 THEN RETURN 1 END;
    base := Base(k);
    name := PdfEnc.Name(Fonts.Encoding(base^), code);
    IF name = NIL THEN
      Warn(WNoName, "a character with a code its base font has no glyph for is passed over");
      RETURN 2
    END;
    IF S.Equal(m.name^, "S") THEN adjust := Fonts.SymbolPost
    ELSIF S.Equal(m.name^, "S1") THEN adjust := Fonts.Times1
    ELSE adjust := Fonts.Plain
    END
  END;
  w := Round(m.width[i] * 72000.0D0 / (LONG(C.unitwidth) * F.dev.res), 3);
  IF ~sourced[k] THEN Source(k, base) END;
  Fonts.Glyph(pdf, base, adjust, name^, w, t, code);
  Fonts.Adjust(t, name^, dx, dy);
  RETURN 0
END Resolve;

(* Charlib's characters, the user's #4a: each of the PostScript
   procedures of the device's charlib, done here as PDF, at the place
   set. The C writes "w build_name" to the PostScript, after the file
   that defines it, and with code 2, the name's .map file. *)

(* The size set, in the page's units: dpost.ps's size *)
PROCEDURE PageSize(): LONGREAL;
BEGIN
  RETURN PointSize() * C.res / 72
END PageSize;

(* The glyph at index i of position k, its origin at x on the line set,
   raised by up (the page's units), the matrix of the font set; how far
   it moves the point (in the page's units), or 0 if it isn't shown *)
PROCEDURE ShowAt(k, i: INTEGER; x, up: LONGREAL): LONGREAL;
  VAR t: Fonts.Font; code: INTEGER; w, a, c, d, dx, dy, r: LONGREAL;
BEGIN
  IF Resolve(k, i, t, code, w, dx, dy) # 0 THEN RETURN 0 END;
  FontMatrix(k, a, c, d);
  a := Round(a, 4); c := Round(c, 4); d := Round(d, 4);
  IF (a <= 0) OR (d = 0) THEN RETURN 0 END;
  (* Ts raises along the matrix's y, which a slant tilts *)
  r := up / d;
  Show(t, code, w, a, c, d, Round(x + dx * a / 1000 - c * r, 3), C.vpos,
    Round(r + dy / 1000.0D0, 3));
  RETURN w * a / 1000
END ShowAt;

(* The index in position k of the glyph its PostScript font has at code,
   as ashow finds it: ASCII through fitab, in an AFM font or devpost's;
   else devpost's code; 0 if none *)
PROCEDURE AtCode(k, code: INTEGER): INTEGER;
  VAR m: F.Mount; i: INTEGER;
BEGIN
  m := F.mounts[k];
  IF m.code = NIL THEN RETURN 0 END;
  IF (code > 32) & (code < 127) THEN
    i := Fit(k, code - 32);
    IF (i # 0) & ((m.afm # NIL) OR (m.code[i] = code)) THEN RETURN i END
  END;
  IF m.afm = NIL THEN
    i := 1;
    WHILE i < LEN(m.code^) DO
      IF m.code[i] = code THEN RETURN i END;
      INC(i)
    END
  END;
  RETURN 0
END AtCode;

(* 12, 14, 34: num over den, in Times-Roman (dpost.ps's R) at half the
   size, the numerator raised two thirds of that size, a full-size
   fraction slash between. The widths are Times-Roman's. *)
PROCEDURE Fraction(num-, den-: ARRAY OF CHAR);
  CONST Digit = 500.0D0; Slash = 167.0D0;
  VAR t: Fonts.Font; code: INTEGER; size, half, x: LONGREAL; base: S.String;
BEGIN
  size := Round(PageSize(), 4); half := Round(size / 2, 4);
  IF half <= 0 THEN RETURN END;
  base := S.New("Times-Roman");
  x := C.hpos;
  Fonts.Glyph(pdf, base, Fonts.Plain, num, Digit, t, code);
  Show(t, code, Digit, half, 0, half, x, C.vpos, Round(2.0D0 / 3, 3));
  x := x + Digit * half / 1000;
  Fonts.Glyph(pdf, base, Fonts.Plain, "fraction", Slash, t, code);
  Show(t, code, Slash, size, 0, size, Round(x, 3), C.vpos, 0);
  x := x + Slash * size / 1000;
  Fonts.Glyph(pdf, base, Fonts.Plain, den, Digit, t, code);
  Show(t, code, Digit, half, 0, half, Round(x, 3), C.vpos, 0)
END Fraction;

(* The devps AFM file of the PostScript font devpost's position k
   sets, for the font's own widths (the user's #1b): the one of the
   same name, if its FontName is that font; NIL if none is. devps's
   resolution is the AFM's units, so its widths are the file's. *)
PROCEDURE PsAfm(k: INTEGER): RoffAfm.Font;
  VAR m: F.Mount; e: PsAfms; path, buf, base: S.String; size: LONGINT;
    a: RoffAfm.Font;
BEGIN
  m := F.mounts[k];
  IF (m.afm # NIL) OR (m.name = NIL) THEN RETURN NIL END;
  e := psAfms;
  WHILE (e # NIL) & ~S.Equal(e.name^, m.name^) DO e := e.next END;
  IF e = NIL THEN
    NEW(e); e.name := m.name; e.font := NIL; e.next := psAfms; psAfms := e;
    IF psDev = NIL THEN
      path := S.Concat(fontdir^, "/devps/DESC");
      IF F.Readable(path^) THEN psDev := RoffDev.ReadDesc(path^) END
    END;
    path := S.Concat3(fontdir^, "/devps/", m.name^); path := S.Concat(path^, ".afm");
    IF (psDev # NIL) & F.Slurp(path^, buf, size) THEN
      a := RoffAfm.New(path^, m.name^, 0, psDev, NIL);
      base := Base(k);
      IF RoffAfm.Get(a, buf^, size) & (a.fontname # NIL) & (base # NIL)
        & S.Equal(a.fontname^, base^) & (a.unitsPerEm = 1000)
      THEN
        e.font := a
      END
    END
  END;
  RETURN e.font
END PsAfm;

(* ff, Fi, Fl: the letters of s, in the font set, each moved left a
   twentieth of the size: ashow, which moves by the font's own widths:
   for a devpost font, its devps AFM's, where troff's are rounded *)
PROCEDURE Ligature(k: INTEGER; s-: ARRAY OF CHAR);
  VAR i, j: INTEGER; x, ax, adv, a, c, d: LONGREAL; ps: RoffAfm.Font;
    np: RoffAfm.Name; name: ARRAY 2 OF CHAR;
BEGIN
  x := C.hpos; ax := -0.05D0 * PageSize(); j := 0;
  ps := PsAfm(k);
  WHILE s[j] # 0X DO
    i := AtCode(k, ORD(s[j]));
    IF i # 0 THEN
      adv := ShowAt(k, i, x, 0);
      IF (adv # 0) & (ps # NIL) THEN
        name[0] := s[j]; name[1] := 0X;  (* f, i and l are named so *)
        np := RoffAfm.Find(ps, name);
        IF (np # NIL) & (np.afpos > 0) & (np.afpos < LEN(ps.width^)) THEN
          FontMatrix(k, a, c, d);
          adv := ps.width[np.afpos] * Round(a, 4) / 1000
        END
      END;
      x := x + adv
    END;
    x := x + ax; INC(j)
  END
END Ligature;

(* ~=: the font's \176 with its \055 under it, 0.15 of the size down *)
PROCEDURE Congruent(k: INTEGER);
  VAR i: INTEGER; adv: LONGREAL;
BEGIN
  i := AtCode(k, 126);
  IF i # 0 THEN adv := ShowAt(k, i, C.hpos, 0) END;
  i := AtCode(k, 45);
  IF i # 0 THEN adv := ShowAt(k, i, C.hpos, -0.15D0 * PageSize()) END
END Congruent;

(* Whether position k's font is bold, as its FontInfo's Weight says
   sq's ink: Ultra, Bold or Heavy, which the standard fonts' names say *)
PROCEDURE Bold(k: INTEGER): BOOLEAN;
  VAR m: F.Mount; name: S.String;

  PROCEDURE Has(w-: ARRAY OF CHAR): BOOLEAN;
    VAR i, j: LONGINT;
  BEGIN
    i := 0;
    WHILE name[i] # 0X DO
      j := 0;
      WHILE (w[j] # 0X) & (name[i + j] = w[j]) DO INC(j) END;
      IF w[j] = 0X THEN RETURN TRUE END;
      INC(i)
    END;
    RETURN FALSE
  END Has;

BEGIN
  m := F.mounts[k];
  IF m.afm # NIL THEN name := m.afm.font.fontname ELSE name := Base(k) END;
  RETURN (name # NIL) & (Has("Bold") OR Has("Ultra") OR Has("Heavy"))
END Bold;

(* q, the page's units moved to (x, y) and scaled by sx and sy *)
PROCEDURE Begin(sx, sy, x, y: LONGREAL);
BEGIN
  Out.String(page, "q "); P.Real(page, sx, 6); Out.String(page, " 0 0 ");
  P.Real(page, sy, 6); Out.Char(page, " "); P.Real(page, x, 3); Out.Char(page, " ");
  P.Real(page, y, 3); Out.String(page, " cm"); Out.Ln(page)
END Begin;

(* The line's width, w in the space set *)
PROCEDURE Width(w: LONGREAL);
BEGIN
  P.Real(page, w, 4); Out.String(page, " w"); Out.Ln(page)
END Width;

(* bx, sq: a square half the size, filled, or stroked if not fill *)
PROCEDURE Square(fill: BOOLEAN);
  VAR side: LONGREAL;
BEGIN
  side := PageSize() / 2;
  Begin(side, side, C.hpos, -C.vpos);
  IF ~fill THEN Width(lineWidth * PointSize() * C.res / 720 / side) END;
  Out.String(page, "0 0 m 0 1 l 1 1 l 1 0 l h");
  IF fill THEN Out.String(page, " f") ELSE Out.String(page, " S") END;
  Out.Ln(page); Out.String(page, "Q"); Out.Ln(page)
END Square;

(* ci, ob: a circle of radius part of the size, its left side and
   bottom here, stroked *)
PROCEDURE Circle(part: LONGREAL);
  VAR rad: LONGREAL;
BEGIN
  rad := PageSize() * part;
  IF rad <= 0 THEN RETURN END;
  Out.String(page, "q"); Out.Ln(page);
  Width(lineWidth * PointSize() * C.res / 720);
  NewPath;
  Arc(C.hpos + rad, -C.vpos + rad, rad, rad, 0, 360, FALSE);
  Paint("S", FALSE); NewPath;
  Out.String(page, "Q"); Out.Ln(page)
END Circle;

(* Sl, lh, rh and LH.map: the lines of the file at path, read as
   PostScript's moveto (M), lineto (L), closepath, stroke, fill and
   eofill, its other words passed over, in the space begun by Begin *)
PROCEDURE Lines(path-: ARRAY OF CHAR);
  VAR buf: S.String; n, i, j: LONGINT; w: ARRAY 32 OF CHAR;
    st: ARRAY 2 OF LONGREAL; ns: INTEGER;

  PROCEDURE Is(a-, b-: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    RETURN S.Equal(w, a) OR S.Equal(w, b)
  END Is;

  PROCEDURE Point(op: CHAR);
  BEGIN
    IF ns = 2 THEN
      P.Real(page, st[0], 2); Out.Char(page, " "); P.Real(page, st[1], 2);
      Out.Char(page, " "); Out.Char(page, op); Out.Ln(page)
    END
  END Point;

BEGIN
  IF ~F.Slurp(path, buf, n) THEN RETURN END;
  i := 0; ns := 0;
  WHILE i < n DO
    WHILE (i < n) & S.IsSpace(buf[i]) DO INC(i) END;
    IF (i < n) & (buf[i] = "%") THEN
      WHILE (i < n) & (buf[i] # 0AX) DO INC(i) END
    ELSIF i < n THEN
      j := 0;
      WHILE (i < n) & ~S.IsSpace(buf[i]) DO
        IF j < LEN(w) - 1 THEN w[j] := buf[i]; INC(j) END;
        INC(i)
      END;
      w[j] := 0X;
      IF IsNumber(w) THEN
        IF ns = 2 THEN st[0] := st[1]; ns := 1 END;
        st[ns] := C.Atof(w); INC(ns)
      ELSE
        IF Is("moveto", "M") THEN Point("m")
        ELSIF Is("lineto", "L") THEN Point("l")
        ELSIF S.Equal(w, "closepath") THEN Out.Char(page, "h"); Out.Ln(page)
        ELSIF S.Equal(w, "stroke") THEN Out.Char(page, "S"); Out.Ln(page)
        ELSIF S.Equal(w, "fill") THEN Out.Char(page, "f"); Out.Ln(page)
        ELSIF S.Equal(w, "eofill") THEN Out.String(page, "f*"); Out.Ln(page)
        END;
        ns := 0
      END
    END
  END
END Lines;

(* Sl, lh, rh: the file's lines in units of 0.0022 of the size, from
   here, the line lineWidth times the point size wide in them *)
PROCEDURE Drawn(path-: ARRAY OF CHAR);
  VAR s: LONGREAL;
BEGIN
  s := PageSize() * 0.0022D0;
  Begin(s, s, C.hpos, -C.vpos);
  Width(lineWidth * PointSize());
  Lines(path);
  Out.String(page, "Q"); Out.Ln(page)
END Drawn;

(* LH.map: its lines, 360 of the page's units up, at 2.4 times a
   thirty-sixth of the point size, y down *)
PROCEDURE DrawnMap(path-: ARRAY OF CHAR);
  VAR s: LONGREAL;
BEGIN
  s := 2.4D0 * PointSize() / 36;
  Begin(s, -s, C.hpos, -C.vpos + 360);
  Lines(path);
  Out.String(page, "Q"); Out.Ln(page)
END DrawnMap;

(* L1 and its .map: a picture of 160 by 150 dots, in hex, row by row
   from the top, 1.066 by 1 times the size from here: as an image mask,
   its black dots in the color set (#4a) *)
PROCEDURE Picture(path-: ARRAY OF CHAR);
  CONST W = 160; H = 150;
  VAR buf: S.String; n, i, k: LONGINT; size: LONGREAL;
BEGIN
  IF ~F.Slurp(path, buf, n) THEN RETURN END;
  size := PageSize();
  Begin(0.533D0 * 72 * size / 36, 0.5D0 * 72 * size / 36, C.hpos, -C.vpos);
  Out.String(page, "BI /IM true /W "); Out.Int(page, W); Out.String(page, " /H ");
  Out.Int(page, H); Out.String(page, " /F /AHx ID"); Out.Ln(page);
  i := 0; k := 0;
  WHILE (i < n) & (k < W DIV 4 * H) DO
    IF ((buf[i] >= "0") & (buf[i] <= "9")) OR ((CAP(buf[i]) >= "A") & (CAP(buf[i]) <= "F")) THEN
      Out.Char(page, buf[i]); INC(k);
      IF k MOD (W DIV 4) = 0 THEN Out.Ln(page) END
    END;
    INC(i)
  END;
  (* a short file: the rest white, where readhexstring would fail *)
  WHILE k < W DIV 4 * H DO
    Out.Char(page, "F"); INC(k);
    IF k MOD (W DIV 4) = 0 THEN Out.Ln(page) END
  END;
  Out.String(page, "> EI"); Out.Ln(page);
  Out.String(page, "Q"); Out.Ln(page)
END Picture;

(* The character lastc, of code (1, or 2 for one with a .map), in
   position k: charlib. Its name is the device's (lastc - 128); a file
   of that name (LH's is LH_uc) must be in the device's charlib, or
   nothing is drawn, as the C draws nothing. A file dpdf can't draw is
   warned of. *)
PROCEDURE Charlib(k, code: INTEGER);
  VAR d: RoffDev.Device; name, file, dir, path: S.String; o: ARRAY 4 OF CHAR;
BEGIN
  d := F.dev;
  IF lastc < 128 THEN  (* ASCII's: its code in three octal digits *)
    o[0] := CHR(ORD("0") + lastc DIV 64); o[1] := CHR(ORD("0") + lastc DIV 8 MOD 8);
    o[2] := CHR(ORD("0") + lastc MOD 8); o[3] := 0X; name := S.New(o)
  ELSIF lastc - 128 < d.nnames THEN name := d.names[lastc - 128]
  ELSE RETURN  (* an AFM font's own character, as dpost does *)
  END;
  IF S.Equal(name^, "LH") THEN file := S.New("LH_uc") ELSE file := name END;
  dir := C.RealDev(); dir := S.Concat3(fontdir^, "/dev", dir^);
  dir := S.Concat(dir^, "/charlib/");
  path := S.Concat(dir^, file^);
  IF ~F.Readable(path^) THEN RETURN END;
  Graphic;
  path := S.Concat3(dir^, name^, ".map");
  IF (code = 1) OR ~F.Readable(path^) THEN path := NIL END;
  IF S.Equal(name^, "12") THEN Fraction("one", "two")
  ELSIF S.Equal(name^, "14") THEN Fraction("one", "four")
  ELSIF S.Equal(name^, "34") THEN Fraction("three", "four")
  ELSIF S.Equal(name^, "ff") THEN Ligature(k, "ff")
  ELSIF S.Equal(name^, "Fi") THEN Ligature(k, "ffi")
  ELSIF S.Equal(name^, "Fl") THEN Ligature(k, "ffl")
  ELSIF S.Equal(name^, "~=") THEN Congruent(k)
  ELSIF S.Equal(name^, "bx") THEN Square(TRUE)
  ELSIF S.Equal(name^, "sq") THEN Square(Bold(k))
  ELSIF S.Equal(name^, "ci") THEN Circle(3 / 8.0D0)
  ELSIF S.Equal(name^, "ob") THEN Circle(3 / 16.0D0)
  ELSIF S.Equal(name^, "Sl") OR S.Equal(name^, "lh") OR S.Equal(name^, "rh") THEN
    file := S.Concat(dir^, file^); Drawn(file^)
  ELSIF S.Equal(name^, "LH") THEN
    IF path # NIL THEN DrawnMap(path^) END
  ELSIF S.Equal(name^, "L1") THEN
    IF path # NIL THEN Picture(path^) END
  ELSE
    Warn(WCharlib, "a charlib character dpdf can't draw (Lb, lc, lf, rc or rf) is left out")
  END
END Charlib;

(* The glyph at index i of position k, at the place set *)
PROCEDURE DrawGlyph(k, i: INTEGER);
  VAR code: INTEGER; w, a, c, d, dx, dy: LONGREAL; t: Fonts.Font;
BEGIN
  placed := TRUE;
  IF ~pageOn THEN RETURN END;
  CASE Resolve(k, i, t, code, w, dx, dy) OF
  | 0:
    FontMatrix(k, a, c, d);
    a := Round(a, 4); c := Round(c, 4); d := Round(d, 4);
    IF reverse THEN RvChar(t, d, Advance(k, i)) END;
    IF a > 0 THEN
      Show(t, code, w, a, c, d, Round(C.hpos + dx * a / 1000, 3), C.vpos,
        Round(dy / 1000.0D0, 3))
    END
  | 1: Charlib(k, code)
  | 2:
  END
END DrawGlyph;

(* Character c: in the font set, or else in the first special font that
   has it, from smnt on: put1. As dpost does, a character from a special
   font sets horscale back to 1. *)
PROCEDURE Put1(c: INTEGER): BOOLEAN;
  VAR i, j, k, ofont: INTEGER; m: F.Mount;
BEGIN
  lastc := c;  (* Charlib needs the character, not its code *)
  DEC(c, 32);
  IF c <= 0 THEN RETURN TRUE END;
  k := C.font; ofont := C.font;
  i := Fit(k, c);
  IF (i = 0) & (F.smnt > 0) THEN
    k := F.smnt; j := 0;
    WHILE j <= F.nfonts DO
      IF k # 0 THEN
        i := Fit(k, c);
        IF i # 0 THEN SetFont(k); j := F.nfonts END
      END;
      IF i = 0 THEN k := (k + 1) MOD (F.nfonts + 1) END;
      INC(j)
    END
  END;
  IF i # 0 THEN
    m := F.mounts[k];
    IF (i < LEN(m.code^)) & (m.code[i] # 0) THEN DrawGlyph(k, i); i := -1 END
  END;
  IF C.font # ofont THEN SetFont(ofont) END;
  RETURN i = -1
END Put1;

(* The character named s: put1s. "PS" and a PostScript name is the
   name's character in an AFM font. The last found is tried first. *)
PROCEDURE Put1s(s-: ARRAY OF CHAR);
  VAR d: RoffDev.Device; e: F.Afm; np: RoffAfm.Name; m: INTEGER; ps: S.String;
BEGIN
  IF (s[0] = "P") & (s[1] = "S") & (s[2] # 0X) THEN
    e := F.mounts[C.font].afm;
    IF e # NIL THEN
      ps := S.Sub(s, 2, S.Length(s) - 2); np := RoffAfm.Find(e.font, ps^);
      IF np # NIL THEN
        m := np.fival[0];
        IF m = RoffAfm.NoCode THEN m := np.fival[1] END;
        IF m # RoffAfm.NoCode THEN
          IF ~Put1(m + 32) THEN C.NoFont(s) END;
          RETURN
        END
      END
    END
  END;
  d := F.dev;
  IF d = NIL THEN RETURN END;  (* before x init: decision 11 *)
  IF (put1sIndex >= d.nnames) OR ~S.Equal(s, d.names[put1sIndex]^) THEN
    put1sIndex := 0;
    WHILE (put1sIndex < d.nnames) & ~S.Equal(d.names[put1sIndex]^, s) DO
      INC(put1sIndex)
    END
  END;
  IF put1sIndex >= d.nnames THEN put1sIndex := 0; C.NoFont(s)
  ELSIF ~Put1(put1sIndex + 128) THEN C.NoFont(s)
  END
END Put1s;

(* N n: code n of the font set, as dpost's oput writes it: in an AFM
   font, the character of the ASCII code n; in devpost's, the one whose
   code is n *)
(* The character of code n in the font, or, if the font has none, nothing,
   warned of (the user's #3c): dpost sends the code to the interpreter,
   which draws whatever its font has there, but a PDF names glyphs *)
PROCEDURE Find(n: INTEGER): INTEGER;
  VAR m: F.Mount; i: INTEGER;
BEGIN
  m := F.mounts[C.font];
  IF m.code = NIL THEN RETURN 0 END;
  i := 0;
  IF m.afm # NIL THEN
    IF (n > 32) & (n < 128) THEN i := Fit(C.font, n - 32) END
  ELSE
    i := 1;
    WHILE (i < LEN(m.code^)) & (m.code[i] # n) DO INC(i) END;
    IF i = LEN(m.code^) THEN i := 0 END
  END;
  RETURN i
END Find;

PROCEDURE Number(n: INTEGER);
  VAR m: F.Mount; i: INTEGER;
BEGIN
  placed := TRUE;  (* dpost's oput moves there, a character or not *)
  m := F.mounts[C.font];
  IF m.code = NIL THEN RETURN END;
  i := Find(n);
  IF i # 0 THEN DrawGlyph(C.font, i)
  ELSE
    RoffDiag.Begin; RoffDiag.String("font ");
    IF m.name # NIL THEN RoffDiag.String(m.name^) ELSE RoffDiag.Int(C.font) END;
    RoffDiag.String(" has no character of code "); RoffDiag.Int(n);
    RoffDiag.String(": passed over"); C.Fail(FALSE)
  END
END Number;


(* Draws the path built outside a path (stroked, or filled if fill), and
   empties it, as draw.ps's procedures do *)
PROCEDURE Done(fill: BOOLEAN);
BEGIN
  IF ~inPath THEN
    IF fill THEN Paint("f", FALSE) ELSE Paint("S", TRUE) END;
    NewPath
  END
END Done;

(* An ellipse, filled if c is "E", with axes a and b, its left side here;
   then moves to its right side: drawellip, and draw.ps's De and DE *)
PROCEDURE DrawEllip(a, b: INTEGER; c: CHAR);
  VAR cx, cy, rx, ry: LONGREAL;
BEGIN
  IF (a # 0) OR (b # 0) THEN
    rx := a / 2.0D0; ry := b / 2.0D0;
    cx := C.hpos + rx; cy := -C.vpos;
    IF inPath THEN MoveTo(cx + rx, cy) ELSE NewPath END;
    Arc(cx, cy, rx, ry, 0, 360, FALSE);
    Done(c = "E");
    C.hpos := C.Sum(C.hpos, a);
    placed := FALSE
  END
END DrawEllip;

(* A line to (hpos+dx, vpos+dy), which it moves to; a line of no length
   is a circle of diameter 1, which moves right 1: drawline, and draw.ps's
   Dl, which in a path moves to the line's start only if the current
   point, rounded, isn't there *)
PROCEDURE DrawLine(dx, dy: INTEGER);
  VAR x0, y0: INTEGER;
BEGIN
  IF (dx = 0) & (dy = 0) THEN DrawEllip(1, 1, "e")
  ELSE
    x0 := C.hpos; y0 := C.vpos;
    IF ~inPath THEN NewPath; MoveTo(x0, -y0)
    ELSIF ~hasCP OR (ENTIER(cpx + 0.5D0) # x0) OR (ENTIER(-cpy + 0.5D0) # y0) THEN
      MoveTo(x0, -y0)
    END;
    LineTo(C.Sum(x0, dx), -C.Sum(y0, dy));
    Done(FALSE)
  END;
  C.hpos := C.Sum(C.hpos, dx); C.vpos := C.Sum(C.vpos, dy);
  placed := FALSE
END DrawLine;

(* An arc, counter-clockwise, or clockwise if c is "A", from here, with
   its center at (dx1, dy1) from here and its end at (dx2, dy2) from
   that, which it moves to: drawarc, and draw.ps's Da and DA. One with
   either vector 0 is not drawn. *)
PROCEDURE DrawArc(dx1, dy1, dx2, dy2: INTEGER; c: CHAR);
  VAR cx, cy, r, a1, a2: LONGREAL;

  (* PostScript's atan: the angle of (x, y) in degrees, 0 to 360 *)
  PROCEDURE Atan(y, x: LONGREAL): LONGREAL;
    VAR a: LONGREAL;
  BEGIN
    a := MathL.arctan2(y, x) * 180 / MathL.pi;
    IF a < 0 THEN a := a + 360 END;
    RETURN a
  END Atan;

BEGIN
  IF ((dx1 # 0) OR (dy1 # 0)) & ((dx2 # 0) OR (dy2 # 0)) THEN
    cx := C.Sum(C.hpos, dx1); cy := -C.Sum(C.vpos, dy1);
    r := MathL.sqrt(LONG(dx1) * dx1 + LONG(dy1) * dy1);
    a1 := Atan(dy1, -dx1); a2 := Atan(-dy2, dx2);
    IF ~inPath THEN NewPath END;
    Arc(cx, cy, r, r, a1, a2, c = "A");
    Done(FALSE)
  END;
  C.hpos := C.Sum(C.Sum(C.hpos, dx1), dx2); C.vpos := C.Sum(C.Sum(C.vpos, dy1), dy2);
  placed := FALSE
END DrawArc;

(* draw.ps's Ds: a quadratic B-spline's piece, from the middle of (x0,
   y0) and (x1, y1) to that of (x1, y1) and (x2, y2) *)
PROCEDURE Ds(x0, y0, x1, y1, x2, y2: INTEGER);
BEGIN
  IF ~inPath THEN NewPath; MoveTo((x0 + x1) / 2.0D0, -(y0 + y1) / 2.0D0) END;
  CurveTo((x0 + 5.0D0 * x1) / 6, -(y0 + 5.0D0 * y1) / 6,
    (x2 + 5.0D0 * x1) / 6, -(y2 + 5.0D0 * y1) / 6,
    (x1 + x2) / 2.0D0, -(y1 + y2) / 2.0D0);
  Done(FALSE)
END Ds;

(* A spline through the points v[0 .. nv-1], steps from here, as
   drawspline draws it: see dpost's DrawSpline *)
PROCEDURE DrawSpline(v-: ARRAY OF INTEGER; nv: LONGINT; flag: INTEGER);
  CONST Max = 99;
  VAR x, y: ARRAY Max + 1 OF INTEGER; n, i, lo, hi, j: LONGINT;
BEGIN
  j := 0;
  LOOP
    n := 2;
    WHILE (n < Max) & (j + 1 < nv) DO
      x[n] := v[j]; y[n] := v[j + 1]; INC(j, 2); INC(n)
    END;
    x[0] := C.hpos; x[1] := C.hpos; y[0] := C.vpos; y[1] := C.vpos;
    FOR i := 1 TO n - 2 DO
      x[i + 1] := C.Sum(x[i + 1], x[i]); y[i + 1] := C.Sum(y[i + 1], y[i])
    END;
    x[n] := x[n - 1]; y[n] := y[n - 1];
    IF flag # 1 THEN lo := 0; hi := n - 1 ELSE lo := 1; hi := n - 2 END;
    FOR i := lo TO hi - 1 DO Ds(x[i], y[i], x[i + 1], y[i + 1], x[i + 2], y[i + 2]) END;
    C.hpos := x[n]; C.vpos := y[n];
    IF n < Max THEN EXIT END
  END;
  placed := FALSE
END DrawSpline;

(* A filled polygon, from here through the steps v[0 .. nv-1], which
   leaves the position at its last point; "closepath fill", which
   empties the path, in a path too: conv's DP *)
PROCEDURE DrawPolygon(v-: ARRAY OF INTEGER; nv: LONGINT);
  VAR i: LONGINT;
BEGIN
  NewPath; MoveTo(C.hpos, -C.vpos);
  i := 0;
  WHILE i + 1 < nv DO
    C.hpos := C.Sum(C.hpos, v[i]); C.vpos := C.Sum(C.vpos, v[i + 1]);
    LineTo(C.hpos, -C.vpos);
    INC(i, 2)
  END;
  ClosePath; Paint("f", FALSE); NewPath
END DrawPolygon;

(* D: conv's drawing functions, with the line's width set from the size,
   as dpost.ps's f sets it *)
PROCEDURE Draw(VAR c: D.Command);
  VAR i: LONGINT; pt: LONGREAL;
BEGIN
  Graphic;
  pt := PointSize();
  IF pt # drawPt THEN drawPt := pt; psWidth := lineWidth * pt * C.res / 720 END;
  CASE c.fn OF
  | "p":
    i := 0;
    WHILE i + 1 < c.nv DO DrawLine(c.v[i], c.v[i + 1]); INC(i, 2) END
  | "P": DrawPolygon(c.v^, c.nv)
  | "l": DrawLine(c.v[0], c.v[1])
  | "c": DrawEllip(c.v[0], c.v[0], "e")
  | "C": DrawEllip(c.v[0], c.v[0], "E")
  | "e", "E": DrawEllip(c.v[0], c.v[1], c.fn)
  | "a", "A": DrawArc(c.v[0], c.v[1], c.v[2], c.v[3], c.fn)
  | "q": DrawSpline(c.v^, c.nv, 1)
  | "~": DrawSpline(c.v^, c.nv, 2)
  | "t": C.hpos := C.Sum(C.hpos, c.v[0])  (* the thickness is ignored *)
  | "F", "f":  (* colors, ignored *)
  END;
  rvY := -1
END Draw;

(* Paths: x X BeginPath and DrawPath, BeginObject and EndObject *)

(* The PostScript of text, read for what draws a path (#3b): moveto,
   lineto, curveto, closepath and their relative forms, newpath,
   setlinewidth, stroke, fill and eofill, and the colors' operators; the
   rest warned of once and passed over *)
PROCEDURE Interpret(text-: ARRAY OF CHAR);
  CONST Depth = 8;
  VAR i, len: LONGINT; w: S.String; st: ARRAY Depth OF LONGREAL; n, k: INTEGER;
    c: Color; ok: BOOLEAN;

  PROCEDURE Is(op-: ARRAY OF CHAR; k: INTEGER): BOOLEAN;
  BEGIN
    IF S.Equal(w^, op) THEN
      ok := (n >= k) & ((k = 0) OR hasCP OR (op[0] # "r"));
      RETURN TRUE
    END;
    RETURN FALSE
  END Is;

BEGIN
  i := 0; len := S.Length(text); n := 0;
  w := NextWord(text, len, i);
  WHILE w # NIL DO
    ok := TRUE;
    IF IsNumber(w^) THEN
      IF n = Depth THEN ok := FALSE ELSE st[n] := C.Atof(w^); INC(n) END
    ELSIF Is("moveto", 2) THEN
      IF ok THEN MoveTo(st[n - 2], st[n - 1]); DEC(n, 2) END
    ELSIF Is("rmoveto", 2) THEN
      IF ok THEN MoveTo(cpx + st[n - 2], cpy + st[n - 1]); DEC(n, 2) END
    ELSIF Is("lineto", 2) THEN
      IF ok THEN LineTo(st[n - 2], st[n - 1]); DEC(n, 2) END
    ELSIF Is("rlineto", 2) THEN
      IF ok THEN LineTo(cpx + st[n - 2], cpy + st[n - 1]); DEC(n, 2) END
    ELSIF Is("curveto", 6) THEN
      IF ok THEN
        CurveTo(st[n - 6], st[n - 5], st[n - 4], st[n - 3], st[n - 2], st[n - 1]);
        DEC(n, 6)
      END
    ELSIF Is("rcurveto", 6) THEN
      IF ok THEN
        CurveTo(cpx + st[n - 6], cpy + st[n - 5], cpx + st[n - 4], cpy + st[n - 3],
          cpx + st[n - 2], cpy + st[n - 1]);
        DEC(n, 6)
      END
    ELSIF Is("closepath", 0) THEN ClosePath
    ELSIF Is("newpath", 0) THEN NewPath
    ELSIF Is("setlinewidth", 1) THEN
      IF ok THEN psWidth := st[n - 1]; DEC(n) END
    ELSIF Is("stroke", 0) THEN Paint("S", TRUE); NewPath
    ELSIF Is("fill", 0) THEN Paint("f", FALSE); NewPath
    ELSIF Is("eofill", 0) THEN Paint("f*", FALSE); NewPath
    ELSE
      k := ColorOp(w^, st, n, c);
      ok := k >= 0;
      IF ok THEN SetPageColor(c); DEC(n, k) END
    END;
    IF ~ok THEN
      Warn(WPath, "PostScript in a path other than moveto, lineto, curveto, closepath, their relative forms, newpath, setlinewidth, stroke, fill, eofill and the colors' operators is passed over");
      n := 0
    END;
    w := NextWord(text, len, i)
  END
END Interpret;

(* The state a q saves, restored at its Q: what dpdf knows of it *)
PROCEDURE SaveState(VAR s: State);
BEGIN
  s.color := curColor; s.pdfWidth := pdfWidth; s.psWidth := psWidth;
  s.drawPt := drawPt; s.font := curFont; s.rise := rise
END SaveState;

PROCEDURE RestoreState(VAR s: State);
BEGIN
  curColor := s.color; pdfWidth := s.pdfWidth; psWidth := s.psWidth;
  drawPt := s.drawPt; curFont := s.font; rise := s.rise
END RestoreState;

PROCEDURE Line(s-: ARRAY OF CHAR);
BEGIN
  Out.String(page, s); Out.Ln(page)
END Line;

(* x X BeginPath, or BeginObject if object, whose PostScript is read: a
   path to be built of the drawing that follows, begun here: beginpath *)
PROCEDURE BeginPath(text-: ARRAY OF CHAR; object: BOOLEAN);
BEGIN
  IF ~inPath THEN
    Graphic;
    Line("q"); SaveState(pathState);
    NewPath; MoveTo(C.hpos, -C.vpos);
    inPath := TRUE;
    IF object THEN Interpret(text) END
  END
END BeginPath;

(* The path's end: its q's Q *)
PROCEDURE EndPath;
BEGIN
  Graphic;
  Line("Q"); RestoreState(pathState);
  NewPath; inPath := FALSE; rvY := -1
END EndPath;

(* What follows x X DrawPath, done to the path: parsebuf, as dpost has
   it. Its words, split at blanks and newlines: "stroke", "openstroke",
   "fill", "wfill" and "sfill" draw the path, each within a q and Q of
   its own, as dpost's gsave and grestore, which keep the path to be
   drawn again; a word beginning "gray", "color" or "line" sets what the
   next word gives; "reverse..." reverses the path; a word beginning
   with a quote, and the text after it to the next quote or newline, is
   PostScript, read by Interpret (#3b). Other words are passed over. *)
PROCEDURE ParseBuf(text-: ARRAY OF CHAR);
  VAR b, a: S.String; pend, save, p, q: LONGINT; level: BOOLEAN; c: Color;

  PROCEDURE Delim(ch: CHAR; quote: BOOLEAN): BOOLEAN;
  BEGIN
    RETURN (ch = 0AX) OR quote & (ch = '"') OR ~quote & (ch = " ")
  END Delim;

  (* strtok, as in dpost's ParseBuf *)
  PROCEDURE Tok(from: LONGINT; quote: BOOLEAN): LONGINT;
    VAR i, start: LONGINT;
  BEGIN
    IF from < 0 THEN i := save ELSE i := from END;
    WHILE (b[i] # 0X) & Delim(b[i], quote) DO INC(i) END;
    IF b[i] = 0X THEN save := i; RETURN -1 END;
    start := i;
    WHILE (b[i] # 0X) & ~Delim(b[i], quote) DO INC(i) END;
    IF b[i] # 0X THEN b[i] := 0X; save := i + 1 ELSE save := i END;
    RETURN start
  END Tok;

  PROCEDURE Is(word-: ARRAY OF CHAR; prefix: BOOLEAN): BOOLEAN;
    VAR i: LONGINT;
  BEGIN
    i := 0;
    WHILE (word[i] # 0X) & (b[p + i] = word[i]) DO INC(i) END;
    RETURN (word[i] = 0X) & (prefix OR (b[p + i] = 0X))
  END Is;

  (* the word at i, to its 0X; copied here, as S.Sub measures b from
     its start, stopping at an earlier word's 0X *)
  PROCEDURE From(i: LONGINT): S.String;
    VAR j: LONGINT; r: S.String;
  BEGIN
    j := i;
    WHILE b[j] # 0X DO INC(j) END;
    NEW(r, j - i + 1);
    j := 0;
    WHILE b[i + j] # 0X DO r[j] := b[i + j]; INC(j) END;
    r[j] := 0X;
    RETURN r
  END From;

  (* the next word, the value of the word at p; a warning if there is
     none *)
  PROCEDURE Arg(): S.String;
    VAR a: LONGINT;
  BEGIN
    a := Tok(-1, FALSE);
    IF a >= 0 THEN RETURN From(a)
    ELSE
      RoffDiag.Begin; RoffDiag.String("missing value for DrawPath ");
      WHILE b[p] # 0X DO RoffDiag.Char(b[p]); INC(p) END;
      C.Fail(FALSE);
      RETURN NIL
    END
  END Arg;

  PROCEDURE Begin;
  BEGIN
    IF ~level THEN Line("q"); SaveState(levelState); level := TRUE END
  END Begin;

  PROCEDURE End;
  BEGIN
    IF level THEN Line("Q"); RestoreState(levelState); level := FALSE END
  END End;

  (* the word at p's value, read as a number *)
  PROCEDURE Value(VAR x: LONGREAL): BOOLEAN;
    VAR a: S.String;
  BEGIN
    a := Arg();
    IF a # NIL THEN x := C.Atof(a^) END;
    RETURN a # NIL
  END Value;

  PROCEDURE Do;
    VAR x: LONGREAL; a: S.String;
  BEGIN
    IF Is("stroke", FALSE) THEN Paint("h S", TRUE); End
    ELSIF Is("openstroke", FALSE) THEN Paint("S", TRUE); End
    ELSIF Is("fill", FALSE) THEN Paint("f*", FALSE); End
    ELSIF Is("wfill", FALSE) THEN Paint("f", FALSE); End
    ELSIF Is("sfill", FALSE) THEN
      Paint("f*", FALSE); End; Begin; Paint("S", TRUE); End
    ELSIF Is("gray", TRUE) THEN
      IF Value(x) THEN
        IF x < 0 THEN x := 0 ELSIF x > 1 THEN x := 1 END;
        Gray(c, x); SetPageColor(c)
      END
    ELSIF Is("color", TRUE) THEN
      a := Arg();
      IF a # NIL THEN
        IF ~Named(a^, c) THEN Rgb(c, 0, 0, 0) END;
        SetPageColor(c)
      END
    ELSIF Is("line", TRUE) THEN
      IF Value(x) THEN psWidth := x * C.res / 2 END
    ELSIF Is("reverse", TRUE) THEN ReversePath
    END
  END Do;

BEGIN
  pend := S.Length(text);
  NEW(b, pend + 1);
  FOR p := 0 TO pend DO b[p] := text[p] END;
  save := 0; level := FALSE;
  p := Tok(0, FALSE);
  WHILE p >= 0 DO
    Begin;
    IF b[p] = '"' THEN
      End;
      q := p;
      WHILE b[q] # 0X DO INC(q) END;
      IF q < pend THEN b[q] := " " END;
      p := Tok(p, TRUE);
      IF p >= 0 THEN a := From(p); Interpret(a^) END
    ELSE Do
    END;
    p := Tok(-1, FALSE)
  END;
  End
END ParseBuf;

(* x X DrawPath, or EndObject if object, whose PostScript is read: the
   path begun by BeginPath is drawn as the text says: drawpath *)
PROCEDURE DrawPath(text-: ARRAY OF CHAR; object: BOOLEAN);
BEGIN
  IF inPath THEN
    Graphic;
    IF object THEN Interpret(text) ELSE ParseBuf(text) END;
    EndPath
  END
END DrawPath;

(* Text on a baseline: x X NewBaseline, DrawText and SetText. A
   baseline is PostScript procedures, which PDF can't run, so the text
   is set straight, from the current point, as ordinary text (#1a). *)

PROCEDURE BaselineWarn;
BEGIN
  Warn(WBaseline, "a baseline is PostScript, which PDF can't run: text on one is set straight")
END BaselineWarn;

(* Where the text of x X NewBaseline or DrawText begins, past blanks
   and colons *)
PROCEDURE BaselineText(text-: ARRAY OF CHAR): LONGINT;
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (text[i] = " ") OR (text[i] = ":") DO INC(i) END;
  RETURN i
END BaselineText;

PROCEDURE NewBaseline(text-: ARRAY OF CHAR);
  VAR i: LONGINT;
BEGIN
  i := BaselineText(text);
  IF (text[i] # 0X) & (text[i] # 0AX) THEN BaselineWarn; rvY := -1; placed := FALSE END
END NewBaseline;

PROCEDURE SetText(text-: ARRAY OF CHAR);
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE text[i] = " " DO INC(i) END;
  IF (text[i] # 0X) & (text[i] # 0AX) THEN
    BaselineWarn; encoding := BaselineEncoding
  ELSE encoding := PlainEncoding
  END;
  rvY := -1; placed := FALSE
END SetText;

(* x X DrawText: a PostScript string, its justification and where on
   the baseline it begins: the string's characters, by their codes in
   the font set, from the current point, which is left where it was *)
PROCEDURE DrawText(text-: ARRAY OF CHAR);
  VAR i: LONGINT; depth, ch, k, j: INTEGER; h: INTEGER; x: REAL;

  PROCEDURE Set(code: INTEGER);
    VAR idx: INTEGER;
  BEGIN
    IF code = ORD(" ") THEN x := x + Advance(C.font, 0)
    ELSE
      idx := Find(code);
      IF idx # 0 THEN
        C.hpos := h + C.Trunc(x + 0.5);
        DrawGlyph(C.font, idx); x := x + Advance(C.font, idx)
      END
    END
  END Set;

BEGIN
  i := BaselineText(text);
  IF (text[i] = 0X) OR (text[i] = 0AX) THEN RETURN END;
  BaselineWarn;
  Graphic;
  h := C.hpos; x := 0;
  WHILE (text[i] # 0X) & (text[i] # "(") DO INC(i) END;
  IF text[i] = "(" THEN
    INC(i); depth := 1;
    WHILE (text[i] # 0X) & (depth > 0) DO
      ch := ORD(text[i]); INC(i);
      IF ch = ORD("\") THEN
        ch := ORD(text[i]);
        IF ch # 0 THEN INC(i) END;
        CASE CHR(ch) OF
        | "n": Set(10)
        | "r": Set(13)
        | "t": Set(9)
        | "b": Set(8)
        | "f": Set(12)
        | 0AX:  (* a line continued *)
        | "0" .. "7":
          k := ch - ORD("0"); j := 1;
          WHILE (j < 3) & (text[i] >= "0") & (text[i] <= "7") DO
            k := k * 8 + ORD(text[i]) - ORD("0"); INC(i); INC(j)
          END;
          Set(k MOD 256)
        | 0X:
        ELSE Set(ch)
        END
      ELSIF ch = ORD("(") THEN INC(depth); Set(ch)
      ELSIF ch = ORD(")") THEN
        DEC(depth);
        IF depth > 0 THEN Set(ch) END
      ELSE Set(ch)
      END
    END
  END;
  Graphic;
  C.hpos := h; rvY := -1; placed := FALSE
END DrawText;

(* Pages *)

(* A new page's drawing state *)
PROCEDURE ResetDrawing;
BEGIN
  NewPath; inPath := FALSE;
  pdfWidth := -1; drawPt := -1; psWidth := lineWidth;
  Gray(curColor, 0);
  rvRun := FALSE; rvY := -1
END ResetDrawing;

(* The page's content, kept *)
PROCEDURE EndPage;
  VAR n: LONGINT; i: INTEGER; t: Ints;
BEGIN
  n := P.Reserve(pdf);
  P.Stream(pdf, n, "", page);
  IF npages = LEN(contents^) THEN
    NEW(t, 2 * LEN(contents^));
    FOR i := 0 TO npages - 1 DO t[i] := contents[i] END;
    contents := t
  END;
  contents[npages] := n; INC(npages)
END EndPage;

(* Gives the page being begun its place in the order: gropdf's splice of
   its Kids *)
PROCEDURE PlacePage;
  VAR i: INTEGER; t: Ints;
BEGIN
  IF norder = LEN(order^) THEN
    NEW(t, 2 * LEN(order^));
    FOR i := 0 TO norder - 1 DO t[i] := order[i] END;
    order := t
  END;
  INC(insert);
  FOR i := norder TO insert + 1 BY -1 DO order[i] := order[i - 1] END;
  order[insert] := npages; INC(norder)
END PlacePage;

(* Ends the page, and begins page pg, the next, or none if pg is -1:
   t_page *)
PROCEDURE TPage(pg: INTEGER);
BEGIN
  Graphic;
  (* a path not drawn by the page's end is ended there, its q needing
     its Q in the page's content *)
  IF inPath THEN EndPath END;
  IF pageOn THEN INC(C.printed); EndPage END;
  pageOn := (pg >= 0) & C.InOlist(pg);
  IF pageOn THEN page := Out.New(); PlacePage ELSE page := Out.Discard() END;
  ResetText; ResetDrawing;
  C.hpos := 0; C.vpos := 0;
  seenpage := TRUE;
  SetColor;
  placed := FALSE
END TPage;

(* The device's font map and its DESC: fontinit *)
PROCEDURE FontInit;
  VAR dir, path: S.String;
BEGIN
  dir := S.Concat3(fontdir^, "/dev", C.devname^);
  path := S.Concat(dir^, "/FONTMAP");
  IF ~RoffFontMap.Read(path^, F.fontmap) THEN RoffDiag.Exit(1) END;
  path := S.Concat(dir^, "/DESC");
  F.dev := RoffDev.ReadDesc(path^);
  IF F.dev = NIL THEN
    C.Fatal("can't open tables for ", path^);
    RoffDiag.Exit(1)  (* even with -I: there is no device to go on with *)
  END;
  F.nfonts := 0;  (* set by x font, in t_fp *)
  C.nsizes := F.dev.nsizes; C.pstab := F.dev.sizes; C.unitwidth := F.dev.unitwidth
END FontInit;

(* x init: t_init *)
PROCEDURE TInit;
BEGIN
  EndText;
  IF ~initialized THEN
    FontInit;
    F.gotspecial := FALSE; F.gotregular := FALSE;
    initialized := TRUE
  END;
  C.hpos := 0; C.vpos := 0;
  SetSize(C.TSize(10), 0)
END TInit;

(* The PDF marks: destinations and links (Phase 16.4, chunk 5) *)

(* n's digits at name[i ..], i left after them *)
PROCEDURE Num(VAR name: ARRAY OF CHAR; VAR i: INTEGER; n: INTEGER);
BEGIN
  IF n >= 10 THEN Num(name, i, n DIV 10) END;
  name[i] := CHR(ORD("0") + n MOD 10); INC(i)
END Num;

(* The name of the destination of bookmark n *)
PROCEDURE BookmarkName(n: INTEGER; VAR name: ARRAY OF CHAR);
  VAR i: INTEGER;
BEGIN
  COPY("Bookmark$", name); i := 9; Num(name, i, n); name[i] := 0X
END BookmarkName;

(* text[i ..] to a newline *)
PROCEDURE Rest(text-: ARRAY OF CHAR; i: LONGINT): S.String;
  VAR k: LONGINT;
BEGIN
  k := i;
  WHILE (text[k] # 0X) & (text[k] # 0AX) DO INC(k) END;
  RETURN S.Sub(text, i, k - i)
END Rest;

PROCEDURE Hash(name-: ARRAY OF CHAR): INTEGER;
  VAR h: LONGINT; i: LONGINT;
BEGIN
  h := 0; i := 0;
  WHILE name[i] # 0X DO h := (h * 31 + ORD(name[i])) MOD NDestHash; INC(i) END;
  RETURN SHORT(h)
END Hash;

PROCEDURE FindDest(name-: ARRAY OF CHAR): Dest;
  VAR d: Dest;
BEGIN
  d := destTab[Hash(name)];
  WHILE (d # NIL) & ~S.Equal(d.name^, name) DO d := d.next END;
  RETURN d
END FindDest;

(* The destination name, raw as written (NIL for a bookmark), at v
   down the current page; one made again moved (#2a). One made where no
   page is shown is left out, kept only as a name, so that a link to it
   can be told of as such, and it moves no destination shown (#4a). *)
PROCEDURE AddDest(name, raw: S.String; v: LONGREAL);
  VAR d: Dest; h: INTEGER;
BEGIN
  d := FindDest(name^);
  IF d = NIL THEN
    NEW(d); d.name := name; h := Hash(name^);
    d.next := destTab[h]; destTab[h] := d;
    d.link := NIL; d.shown := FALSE; d.linked := FALSE;
    d.raw := raw; d.line := C.lineno; d.printed := C.printed;
    IF lastDest = NIL THEN dests := d ELSE lastDest.link := d END;
    lastDest := d
  END;
  IF pageOn THEN
    d.shown := TRUE; d.pg := npages; d.v := v;
    d.raw := raw; d.line := C.lineno; d.printed := C.printed
  END
END AddDest;

(* A link on the current page, if one is shown (#4a) *)
PROCEDURE AddAnnot(VAR v: ARRAY OF INTEGER; target, raw: S.String; uri: BOOLEAN;
  color, border, style: S.String);
  VAR a: Annot; k: INTEGER; n: Name;
BEGIN
  IF ~pageOn THEN
    IF ~uri THEN NEW(n); n.name := target; n.next := offLinks; offLinks := n END;
    RETURN
  END;
  NEW(a); a.pg := npages; a.line := C.lineno; a.printed := C.printed;
  FOR k := 0 TO 3 DO a.v[k] := v[k] END;
  a.target := target; a.raw := raw; a.uri := uri;
  a.color := color; a.border := border; a.style := style; a.next := NIL;
  IF lastAnnot = NIL THEN annots := a ELSE lastAnnot.next := a END;
  lastAnnot := a
END AddAnnot;

(* The writer of PDF *)

PROCEDURE (w: Writer) Start*;
BEGIN
  pageOn := FALSE; page := Out.Discard(); ResetText; ResetDrawing;
  placed := FALSE
END Start;

PROCEDURE (w: Writer) Char*(c: INTEGER);
BEGIN
  IF ~Put1(c) THEN C.NoFontCode(c) END
END Char;
PROCEDURE (w: Writer) CharName*(name-: ARRAY OF CHAR); BEGIN Put1s(name) END CharName;
PROCEDURE (w: Writer) Number*(n: INTEGER); BEGIN Number(n) END Number;
PROCEDURE (w: Writer) Draw*(VAR c: D.Command); BEGIN Draw(c) END Draw;
PROCEDURE (w: Writer) Size*(n: INTEGER; f: REAL); BEGIN SetSize(n, f) END Size;
PROCEDURE (w: Writer) Font*(s-: ARRAY OF CHAR); BEGIN SetFont(TFont(s)) END Font;
PROCEDURE (w: Writer) Page*(pg: INTEGER); BEGIN TPage(pg) END Page;
PROCEDURE (w: Writer) Init*; BEGIN TInit END Init;
PROCEDURE (w: Writer) Trailer*; BEGIN Graphic END Trailer;
PROCEDURE (w: Writer) Height*(n: INTEGER; f: REAL); BEGIN TCharht(n, f) END Height;
PROCEDURE (w: Writer) Slant*(n: INTEGER); BEGIN TSlant(n) END Slant;
PROCEDURE (w: Writer) Track*(text-: ARRAY OF CHAR); BEGIN END Track;
PROCEDURE (w: Writer) Sync*; BEGIN C.subfont := 0; placed := TRUE END Sync;

PROCEDURE (w: Writer) PSSetup*(text-: ARRAY OF CHAR);
BEGIN
  Warn(WSetup, "x X PSSetup is PostScript, which PDF can't run: passed over")
END PSSetup;

PROCEDURE (w: Writer) PostScript*(text-: ARRAY OF CHAR);
BEGIN
  Warn(WPostScript, "x X PS is PostScript, which PDF can't run: passed over")
END PostScript;

PROCEDURE (w: Writer) SupplyFont*(text-: ARRAY OF CHAR);
BEGIN Supply.Add(text)
END SupplyFont;

PROCEDURE (w: Writer) BeginPath*(text-: ARRAY OF CHAR; object: BOOLEAN);
BEGIN BeginPath(text, object)
END BeginPath;

PROCEDURE (w: Writer) DrawPath*(text-: ARRAY OF CHAR; object: BOOLEAN);
BEGIN DrawPath(text, object)
END DrawPath;

PROCEDURE (w: Writer) NewBaseline*(text-: ARRAY OF CHAR);
BEGIN NewBaseline(text)
END NewBaseline;

PROCEDURE (w: Writer) DrawText*(text-: ARRAY OF CHAR);
BEGIN DrawText(text)
END DrawText;

PROCEDURE (w: Writer) SetText*(text-: ARRAY OF CHAR);
BEGIN SetText(text)
END SetText;

PROCEDURE (w: Writer) SetColor*(text-: ARRAY OF CHAR);
BEGIN NewColor(text); SetColor
END SetColor;

PROCEDURE (w: Writer) PdfMark*(text-: ARRAY OF CHAR);
  VAR name: ARRAY 32 OF CHAR;
BEGIN
  IF C.PdfMark(text) THEN
    (* dpost's place: where it last moved to down the page, or just
       above the page's top *)
    BookmarkName(C.nbookmarks - 1, name);
    IF placed THEN AddDest(S.New(name), NIL, C.vpos)
    ELSE AddDest(S.New(name), NIL, -4 * C.res / 72.0D0)
    END
  END
END PdfMark;

PROCEDURE (w: Writer) Anchor*(text-: ARRAY OF CHAR);
  VAR v: INTEGER; i: LONGINT; name, raw: S.String;
BEGIN
  IF C.AnchorPlace(text, v, i) THEN
    name := C.Pref(text, i); name := S.Concat("Anchor$", name^);
    raw := Rest(text, i);
    IF v >= 0 THEN AddDest(name, raw, v) ELSE AddDest(name, raw, -4 * C.res / 72.0D0) END
  END
END Anchor;

PROCEDURE (w: Writer) Link*(text-: ARRAY OF CHAR);
  VAR v: ARRAY 4 OF INTEGER; i: LONGINT; name: S.String;
BEGIN
  IF C.LinkBox(text, v, i) THEN
    name := C.Pref(text, i + 1); name := S.Concat("Anchor$", name^);
    AddAnnot(v, name, Rest(text, i + 1), FALSE, C.linkcolor, C.linkborder, C.linkborderstyle)
  END
END Link;

PROCEDURE (w: Writer) ULink*(text-: ARRAY OF CHAR);
  VAR v: ARRAY 4 OF INTEGER; i: LONGINT; uri: S.String;
BEGIN
  IF C.LinkBox(text, v, i) THEN
    uri := Rest(text, i + 1);
    AddAnnot(v, uri, uri, TRUE, C.ulinkcolor, C.ulinkborder, C.ulinkborderstyle)
  END
END ULink;

(* gropdf's device commands that name pages and move them, x X pdf:
   pagename and switchtopage, for a table of contents set last and shown
   first (Phase 17.15). gropdf's others are passed over. *)

(* The next word of text from i, blanks and colons passed over before
   it, i left after it *)
PROCEDURE Word(text-: ARRAY OF CHAR; VAR i: LONGINT): S.String;
  VAR k: LONGINT;
BEGIN
  WHILE (text[i] = " ") OR (text[i] = 09X) OR (text[i] = ":") DO INC(i) END;
  k := i;
  WHILE (text[i] # 0X) & (text[i] # 0AX) & (text[i] # " ") & (text[i] # 09X) DO INC(i) END;
  RETURN S.Sub(text, k, i - k)
END Word;

(* Names the current page; before the first, the top. The later of a
   name given twice counts. *)
PROCEDURE NamePage(name: S.String);
  VAR p: PageName;
BEGIN
  NEW(p); p.name := name; p.next := pageNames; pageNames := p;
  IF insert >= 0 THEN p.pg := order[insert] ELSE p.pg := -1 END
END NamePage;

(* The pages from the next on go before or after the page named, or at
   the top or bottom *)
PROCEDURE SwitchToPage(when, name: S.String);
  VAR p: PageName; i: INTEGER;
BEGIN
  IF name[0] = 0X THEN name := when; when := S.New("before") END;
  IF (name[0] = 0X) OR S.Equal(name^, "bottom") THEN insert := norder - 1
  ELSIF S.Equal(name^, "top") THEN insert := -1
  ELSIF ~S.Equal(when^, "before") & ~S.Equal(when^, "after") THEN
    RoffDiag.Begin; RoffDiag.String("switchtopage wants before or after, not ");
    RoffDiag.String(when^); C.Fail(FALSE)
  ELSE
    p := pageNames;
    WHILE (p # NIL) & ~S.Equal(p.name^, name^) DO p := p.next END;
    IF p = NIL THEN
      RoffDiag.Begin; RoffDiag.String('switchtopage: no page is named "');
      RoffDiag.String(name^); RoffDiag.String('"'); C.Fail(FALSE)
    ELSIF p.pg < 0 THEN insert := -1
    ELSE
      i := 0; WHILE order[i] # p.pg DO INC(i) END;
      IF S.Equal(when^, "before") THEN insert := i - 1 ELSE insert := i END
    END
  END
END SwitchToPage;

PROCEDURE (w: Writer) Gropdf*(text-: ARRAY OF CHAR);
  VAR i: LONGINT; cmd, a, b: S.String;
BEGIN
  i := 0; cmd := Word(text, i);
  IF S.Equal(cmd^, "pagename") THEN NamePage(Word(text, i))
  ELSIF S.Equal(cmd^, "switchtopage") THEN
    a := Word(text, i); b := Word(text, i); SwitchToPage(a, b)
  END
END Gropdf;

(* Pictures *)


(* m written for cm *)
PROCEDURE Cm(VAR m: Matrix);
  VAR i: INTEGER;
BEGIN
  FOR i := 0 TO 5 DO P.Real(page, m[i], 6); Out.Char(page, " ") END;
  Out.String(page, "cm"); Out.Ln(page)
END Cm;

(* The box llx, lly to urx, ury as a path *)
PROCEDURE Re(llx, lly, urx, ury: LONGREAL);
BEGIN
  P.Real(page, llx, 4); Out.Char(page, " "); P.Real(page, lly, 4); Out.Char(page, " ");
  P.Real(page, urx - llx, 4); Out.Char(page, " "); P.Real(page, ury - lly, 4);
  Out.String(page, " re")
END Re;

(* The form num, among those the resources name *)
PROCEDURE AddForm(num: LONGINT);
  VAR i: INTEGER; t: Ints;
BEGIN
  i := 0;
  WHILE (i < nforms) & (forms[i] # num) DO INC(i) END;
  IF i = nforms THEN
    IF (forms = NIL) OR (nforms = LEN(forms^)) THEN
      NEW(t, 2 * nforms + 8);
      FOR i := 0 TO nforms - 1 DO t[i] := forms[i] END;
      forms := t
    END;
    forms[nforms] := num; INC(nforms)
  END
END AddForm;

(* sp's picture placed on the page, as dpost's ps_include.ps places
   it: its box turned by sp.rot and scaled into sp's frame (the same
   both ways unless scaleboth), moved in it by ax and ay, clipped to
   its box, whited out first, if whiteout, and outlined after, if
   outline, in the default space's units *)
PROCEDURE PlacePicture(VAR sp: Pic.Spec);
  VAR
    form: PicForm.Form; why: ARRAY 256 OF CHAR;
    pm, a, m: Matrix; det, bw, bh, dx, dy, sx, sy, cx, cy, sn, cs, h, w,
    scalex, scaley, rot, ang, x0, y0, x1, y1, x, y: LONGREAL;
BEGIN
  Graphic;
  IF ~PicForm.Make(sp, pdf, compress, form, why) THEN
    RoffDiag.Begin; RoffDiag.String("picture "); RoffDiag.String(sp.name^);
    RoffDiag.Char(" "); RoffDiag.String(why); RoffDiag.String(": passed over");
    C.Fail(FALSE);
    RETURN
  END;
  AddForm(form.num);
  (* A, from the default space to the page's *)
  C.PageMatrix(pm);
  det := pm[0] * pm[3] - pm[1] * pm[2];
  a[0] := pm[3] / det; a[1] := -pm[1] / det; a[2] := -pm[2] / det; a[3] := pm[0] / det;
  a[4] := (pm[2] * pm[5] - pm[3] * pm[4]) / det;
  a[5] := (pm[1] * pm[4] - pm[0] * pm[5]) / det;
  (* the box's sides and middle in the page's space *)
  bw := form.urx - form.llx; bh := form.ury - form.lly;
  dx := a[0] * bw; dy := a[1] * bw; sx := MathL.sqrt(dx * dx + dy * dy);
  ang := MathL.arctan2(dy, dx) * 180 / MathL.pi;
  IF ang < 0 THEN ang := ang + 360 END;  (* atan's 0 to 360 *)
  dx := a[2] * bh; dy := a[3] * bh; sy := MathL.sqrt(dx * dx + dy * dy);
  C.Apply(a, (form.llx + form.urx) / 2, (form.lly + form.ury) / 2, cx, cy);
  (* the turned box's height and width, and the scales *)
  sn := ABS(MathL.sin(sp.rot * MathL.pi / 180));
  cs := ABS(MathL.cos(sp.rot * MathL.pi / 180));
  h := sx * sn + sy * cs; w := sx * cs + sy * sn;
  scaley := sp.sy / h; scalex := sp.sx / w;
  IF ~sp.scaleboth THEN
    IF scalex > scaley THEN scalex := scaley ELSE scaley := scalex END
  END;
  x := sp.cx; y := sp.cy;
  IF sp.sx - scalex * w > 0 THEN x := x + (sp.sx - scalex * w) * (sp.ax - 0.5D0) END;
  IF sp.sy - scaley * h > 0 THEN y := y + (sp.sy - scaley * h) * (sp.ay - 0.5D0) END;
  rot := (sp.rot - ang) * MathL.pi / 180;
  m[0] := 1; m[1] := 0; m[2] := 0; m[3] := 1; m[4] := 0; m[5] := 0;
  C.Concat(m, 1, 0, 0, 1, x, y);
  C.Concat(m, scalex, 0, 0, scaley, 0, 0);
  C.Concat(m, MathL.cos(rot), MathL.sin(rot), -MathL.sin(rot), MathL.cos(rot), 0, 0);
  C.Concat(m, 1, 0, 0, 1, -cx, -cy);
  C.Concat(m, a[0], a[1], a[2], a[3], a[4], a[5]);

  Out.String(page, "q"); Out.Ln(page); Cm(m);
  Re(form.llx, form.lly, form.urx, form.ury); Out.String(page, " W n"); Out.Ln(page);
  IF sp.whiteout THEN
    Out.String(page, "q 1 g "); Re(form.llx, form.lly, form.urx, form.ury);
    Out.String(page, " f Q"); Out.Ln(page)
  END;
  (* the state a picture begins in *)
  Out.String(page, "0 g 0 G 1 w 0 J 0 j 10 M [] 0 d"); Out.Ln(page);
  IF (form.dx # 0) OR (form.dy # 0) THEN
    Out.String(page, "1 0 0 1 "); P.Real(page, form.dx, 4); Out.Char(page, " ");
    P.Real(page, form.dy, 4); Out.String(page, " cm"); Out.Ln(page)
  END;
  Out.String(page, "/Fm"); Out.Int(page, form.num); Out.String(page, " Do Q"); Out.Ln(page);

  IF sp.outline THEN
    (* the corners in the default space, and the box between them *)
    C.Apply(m, form.llx, form.lly, x, y); C.Apply(pm, x, y, x0, y0);
    C.Apply(m, form.urx, form.ury, x, y); C.Apply(pm, x, y, x1, y1);
    Out.String(page, "q"); Out.Ln(page); Cm(a);
    Out.String(page, "0 G 0.1 w 0 J 0 j 10 M [] 0 d "); Re(x0, y0, x1, y1);
    Out.String(page, " S Q"); Out.Ln(page)
  END
END PlacePicture;

PROCEDURE (w: Writer) Picture*(text-: ARRAY OF CHAR);
  VAR sp: Pic.Spec;
BEGIN
  (* parsed on a page -o leaves out too, for its messages, as dpost does *)
  IF pictures & Pic.Parse(text, sp) & pageOn THEN PlacePicture(sp) END
END Picture;

PROCEDURE (w: Writer) InlinePicture*(VAR c: D.Command);
BEGIN
  Pic.Inline(c)
END InlinePicture;

(* Options *)

(* An option of dpost's that means nothing in PDF (#1b) *)
PROCEDURE Meaningless(ch: CHAR);
BEGIN
  RoffDiag.Begin; RoffDiag.String("-"); RoffDiag.Char(ch);
  RoffDiag.String(" means nothing in PDF: passed over"); C.Fail(FALSE)
END Meaningless;

(* The options, in order: dpost's options. The operands are left in p. *)
PROCEDURE Options(p: Getopt.Parser);
  VAR ch: CHAR; arg: S.String;
BEGIN
  WHILE Getopt.Next(p, ch, arg) DO
    CASE ch OF
    | "a": C.aspect := C.Atof(arg^)
    | "c": copies := S.Atoi(arg^, 0)
    | "d": compress := FALSE
    | "u": warnUnlinked := TRUE
    | "m": C.mag := C.Atof(arg^)
    | "o": C.OutList(arg^)
    | "p": C.landscape := arg[0] = "l"
    | "w": lineWidth := C.Atof(arg^)
    | "x": C.xoff := C.Atof(arg^)
    | "y": C.yoff := C.Atof(arg^)
    | "F": fontdir := arg
    | "M": C.SetMarks(arg^)
    | "O": pictures := FALSE
    | "T": C.realdev := arg; C.realIsDev := FALSE
    | "I": C.ignore := TRUE
    | "e", "n", "t", "A", "C", "H", "J", "L", "P", "R", "S", "D": Meaningless(ch)
    | "?":
      (* getopt has said what; error(FATAL, "") says nothing more *)
      IF ~C.ignore THEN RoffDiag.Exit(1) END
    END
  END
END Options;

(* The end *)

(* Box b, if set, called name, in a page's dictionary: pdfbox *)
PROCEDURE PdfBox(o: Out.Stream; name-: ARRAY OF CHAR; VAR b: C.Box);
BEGIN
  IF C.Set IN b.flag THEN
    Out.Char(o, " "); P.Name(o, name); Out.String(o, " [");
    P.Real(o, b.val[0] * 72.0D0 / C.res, 3); Out.Char(o, " ");
    P.Real(o, C.PageLength() - C.Sum(b.val[1], b.val[3]) * 72.0D0 / C.res, 3);
    Out.Char(o, " ");
    P.Real(o, C.Sum(b.val[0], b.val[2]) * 72.0D0 / C.res, 3); Out.Char(o, " ");
    P.Real(o, C.PageLength() - b.val[1] * 72.0D0 / C.res, 3); Out.Char(o, "]")
  END
END PdfBox;

(* -M's printer's marks (Phase 17.11): upstream's cutmarks.ps, drawn
   about the TrimBox in the page's points, in a content stream every
   page shares, after its own; the registration color, setseparationgray
   0, a Separation of /All, as ps2pdf makes it *)

(* _cutmark: a line from (trim[w] - v, trim[u] - t) to
   (trim[s] - r, trim[q] - p) *)
PROCEDURE CutMark(p: LONGREAL; q: INTEGER; r: LONGREAL; s: INTEGER;
  t: LONGREAL; u: INTEGER; v: LONGREAL; w: INTEGER);
BEGIN
  MoveTo(trim[w] - v, trim[u] - t); LineTo(trim[s] - r, trim[q] - p)
END CutMark;

(* q, the registration color for strokes and fills, a line's width of
   MarkWidth, and cap: _cutmark_setup *)
PROCEDURE MarkSetup(cap: INTEGER);
BEGIN
  Out.String(page, "q /CSAll CS /CSAll cs 1 SCN 1 scn ");
  P.Real(page, MarkWidth, 3); Out.String(page, " w ");
  Out.Int(page, cap); Out.String(page, " J"); Out.Ln(page)
END MarkSetup;

PROCEDURE CutMarks;
BEGIN
  MarkSetup(1); NewPath;
  CutMark(0, 1, MarkA, 0, 0, 1, MarkB, 0);
  CutMark(MarkA, 1, 0, 0, MarkB, 1, 0, 0);
  CutMark(0, 3, MarkA, 0, 0, 3, MarkB, 0);
  CutMark(-MarkA, 3, 0, 0, -MarkB, 3, 0, 0);
  CutMark(0, 3, -MarkA, 2, 0, 3, -MarkB, 2);
  CutMark(-MarkA, 3, 0, 2, -MarkB, 3, 0, 2);
  CutMark(0, 1, -MarkA, 2, 0, 1, -MarkB, 2);
  CutMark(MarkA, 1, 0, 2, MarkB, 1, 0, 2);
  Paint("S", FALSE); NewPath;
  Out.String(page, "Q"); Out.Ln(page)
END CutMarks;

(* _regmark: a circle, crossed, its quarters filled at the centre *)
PROCEDURE RegMark(x, y, d: LONGREAL);
  VAR r, w: LONGREAL;

  PROCEDURE Quarter(sx, sy, a: LONGREAL);
  BEGIN
    NewPath; MoveTo(x + sx * w, y + sy * w);
    Arc(x + sx * w, y + sy * w, r / 2 - w, r / 2 - w, a, a + 90, FALSE);
    Paint("f", FALSE)
  END Quarter;

BEGIN
  r := d / 1.5D0; w := MarkWidth / 2;
  NewPath;
  MoveTo(x + r, y); Arc(x, y, r, r, 0, 360, FALSE);
  MoveTo(x - d, y); LineTo(x - r / 2, y);
  MoveTo(x + r / 2, y); LineTo(x + d, y);
  MoveTo(x, y - d); LineTo(x, y - r / 2);
  MoveTo(x, y + r / 2); LineTo(x, y + d);
  Paint("S", FALSE);
  Quarter(1, 1, 0); Quarter(-1, 1, 90); Quarter(-1, -1, 180); Quarter(1, -1, 270);
  NewPath
END RegMark;

PROCEDURE RegMarks;
  VAR d: LONGREAL;
BEGIN
  MarkSetup(0);
  d := (MarkB - MarkA) / 2;
  RegMark(trim[0] - d - MarkA, trim[1] + (trim[3] - trim[1]) / 2, d);
  RegMark(trim[2] + d + MarkA, trim[1] + (trim[3] - trim[1]) / 2, d);
  RegMark(trim[0] + (trim[2] - trim[0]) / 2, trim[1] - d - MarkA, d);
  RegMark(trim[0] + (trim[2] - trim[0]) / 2, trim[3] + d + MarkA, d);
  Out.String(page, "Q"); Out.Ln(page)
END RegMarks;

(* _startgt: a circle 18 points across, and 36 wedges filled *)
PROCEDURE StarTarget(x, y: LONGREAL);
  CONST R = 9; C = 1;
  VAR a: INTEGER; t, wx, wy: LONGREAL;
BEGIN
  NewPath; MoveTo(x + R, y); Arc(x, y, R, R, 0, 360, FALSE);
  Paint("S", FALSE);
  FOR a := 0 TO 350 BY 10 DO
    t := a * MathL.pi / 180;
    wx := x + MathL.cos(t) * C; wy := y + MathL.sin(t) * C;
    NewPath; MoveTo(wx, wy);
    Arc(wx, wy, R - C, R - C, a - 2.5D0, a + 2.5D0, FALSE);
    Paint("f", FALSE)
  END;
  NewPath
END StarTarget;

PROCEDURE StarTargets;
  VAR d: LONGREAL;
BEGIN
  MarkSetup(1);
  d := (MarkB - MarkA) / 2;
  StarTarget(trim[0] - d - MarkA, trim[3] + d + MarkA);
  StarTarget(trim[2] + d + MarkA, trim[1] - d - MarkA);
  Out.String(page, "Q"); Out.Ln(page)
END StarTargets;

(* _block: a square d across at (x, y), in CMYK, less half a point all
   round *)
PROCEDURE Block(x, y, d, c, m, ye, k: LONGREAL);
  CONST W = 0.5D0;
BEGIN
  P.Real(page, c, 2); Out.Char(page, " "); P.Real(page, m, 2); Out.Char(page, " ");
  P.Real(page, ye, 2); Out.Char(page, " "); P.Real(page, k, 2);
  Out.String(page, " k"); Out.Ln(page);
  NewPath;
  MoveTo(x + W, y + W); LineTo(x + d - W, y + W);
  LineTo(x + d - W, y + d - W); LineTo(x + W, y + d - W);
  Paint("f", FALSE); NewPath
END Block;

(* _colorbars: black, the six colors and white below the TrimBox's
   right, and ten steps of gray below its left *)
PROCEDURE ColorBars;
  VAR d, y: LONGREAL; i: INTEGER;

  PROCEDURE Bar(n: INTEGER; c, m, ye, k: LONGREAL);
  BEGIN
    Block(trim[2] - d * n + MarkA, y, d, c, m, ye, k)
  END Bar;

BEGIN
  MarkSetup(0);
  d := (MarkB - MarkA) / 2;
  y := trim[1] - d * 1.5D0 - MarkA;
  Bar(3, 0, 0, 0, 1); Bar(4, 1, 1, 1, 0); Bar(5, 1, 0, 1, 0);
  Bar(6, 0, 1, 1, 0); Bar(7, 1, 1, 0, 0); Bar(8, 0, 0, 1, 0);
  Bar(9, 0, 1, 0, 0); Bar(10, 1, 0, 0, 0);
  FOR i := 1 TO 10 DO
    Block(trim[0] + d * ((10 - i) + 2) - MarkA, y, d, 0, 0, 0, i / 10)
  END;
  Out.String(page, "Q"); Out.Ln(page)
END ColorBars;

(* Whether -M's marks are drawn: some asked for, a TrimBox to draw them
   about, and a page set *)
PROCEDURE MarksDrawn(): BOOLEAN;
BEGIN
  RETURN (C.marks # {}) & (C.Set IN C.trimat.flag) & (C.printed > 0)
END MarksDrawn;

(* The marks' content stream, in s: back to the page's first state,
   which the prefix saved, and the marks in points: _marks *)
PROCEDURE Marks(s: Out.Stream);
  VAR b: C.Box; saved: Out.Stream;
BEGIN
  b := C.trimat;
  trim[0] := b.val[0] * 72.0D0 / C.res;
  trim[1] := C.PageLength() - C.Sum(b.val[1], b.val[3]) * 72.0D0 / C.res;
  trim[2] := C.Sum(b.val[0], b.val[2]) * 72.0D0 / C.res;
  trim[3] := C.PageLength() - b.val[1] * 72.0D0 / C.res;
  saved := page; page := s;
  Out.String(page, "Q"); Out.Ln(page);
  IF C.MarkCut IN C.marks THEN CutMarks END;
  IF C.MarkReg IN C.marks THEN RegMarks END;
  IF C.MarkStar IN C.marks THEN StarTargets END;
  IF C.MarkCol IN C.marks THEN ColorBars END;
  page := saved
END Marks;

(* The three numbers of SetLinkColor's or SetLinkBorder's text, as
   PDF's: a NaN 0, and a color's clamped to 0 .. 1, a border's
   infinity 0 (#5a) *)
PROCEDURE Three(o: Out.Stream; text: S.String; color: BOOLEAN);
  VAR i: LONGINT; k: INTEGER; x: LONGREAL;
BEGIN
  i := 0;
  FOR k := 0 TO 2 DO
    x := Reals.Strtod(text^, i);
    IF x # x THEN x := 0
    ELSIF color THEN
      IF x < 0 THEN x := 0 ELSIF x > 1 THEN x := 1 END
    ELSIF ABS(x) > MAX(LONGREAL) THEN x := 0
    END;
    IF k > 0 THEN Out.Char(o, " ") END;
    P.Real(o, x, 4)
  END
END Three;

(* The view of destination d: its page, and the point at the window's
   top left, 4 points left of troff's left edge and at d's place, moved
   as the page's content is (#3a) *)
PROCEDURE View(o: Out.Stream; d: Dest; VAR m: Matrix; kids: Ints);
  VAR x, y: LONGREAL;
BEGIN
  C.Apply(m, -4 * C.res / 72.0D0, -d.v, x, y);
  Out.Char(o, "["); P.Ref(o, kids[d.pg]); Out.String(o, " /XYZ ");
  P.Real(o, x, 3); Out.Char(o, " "); P.Real(o, y, 3); Out.String(o, " 0]")
END View;

(* Ends a message told of at the end, but at the line and page given *)
PROCEDURE FailAt(line: LONGINT; printed: INTEGER);
  VAR l: LONGINT; p: INTEGER;
BEGIN
  l := C.lineno; p := C.printed;
  C.lineno := line; C.printed := printed;
  C.Fail(FALSE);
  C.lineno := l; C.printed := p
END FailAt;

(* Whether link a goes somewhere: if not, to an anchor never made, or
   made only where no page is shown, it is warned of, to be left out
   (#4a) *)
PROCEDURE Anchored(a: Annot): BOOLEAN;
  VAR d: Dest;
BEGIN
  IF a.uri THEN RETURN TRUE END;
  d := FindDest(a.target^);
  IF (d # NIL) & d.shown THEN d.linked := TRUE; RETURN TRUE END;
  RoffDiag.Begin; RoffDiag.String('a link to "'); RoffDiag.String(a.raw^);
  IF d = NIL THEN RoffDiag.String('", which is never anchored: left out')
  ELSE RoffDiag.String('", anchored only where no page is shown: left out')
  END;
  FailAt(a.line, a.printed);
  RETURN FALSE
END Anchored;

(* -u: warns of each anchor on a page shown that no link goes to, at
   the line where it was made, after the links have been checked *)
PROCEDURE Unlinked;
  VAR d: Dest; n: Name;
BEGIN
  n := offLinks;
  WHILE n # NIL DO
    d := FindDest(n.name^); IF d # NIL THEN d.linked := TRUE END;
    n := n.next
  END;
  d := dests;
  WHILE d # NIL DO
    IF d.shown & ~d.linked & (d.raw # NIL) THEN
      RoffDiag.Begin; RoffDiag.String('an anchor "'); RoffDiag.String(d.raw^);
      RoffDiag.String('", which no link goes to'); FailAt(d.line, d.printed)
    END;
    d := d.link
  END
END Unlinked;

(* Link a, as an annotation *)
PROCEDURE WriteAnnot(a: Annot; VAR m: Matrix);
  VAR o: Out.Stream; x0, y0, x1, y1, t: LONGREAL;
BEGIN
  o := pdf.out;
  C.Apply(m, a.v[0], -a.v[1], x0, y0); C.Apply(m, a.v[2], -a.v[3], x1, y1);
  IF x0 > x1 THEN t := x0; x0 := x1; x1 := t END;
  IF y0 > y1 THEN t := y0; y0 := y1; y1 := t END;
  Out.String(o, "<< /Type /Annot /Subtype /Link /Rect [");
  P.Real(o, x0, 3); Out.Char(o, " "); P.Real(o, y0, 3); Out.Char(o, " ");
  P.Real(o, x1, 3); Out.Char(o, " "); P.Real(o, y1, 3); Out.Char(o, "]"); Out.Ln(o);
  Out.String(o, "/C ["); Three(o, a.color, TRUE); Out.Char(o, "]");
  IF a.style # NIL THEN
    Out.String(o, " /BS << "); Out.String(o, a.style^); Out.String(o, " >>")
  ELSE
    Out.String(o, " /Border ["); Three(o, a.border, FALSE); Out.Char(o, "]")
  END;
  Out.Ln(o);
  IF a.uri THEN
    Out.String(o, "/A << /S /URI /URI "); P.String(o, a.target^); Out.String(o, " >>")
  ELSE
    Out.String(o, "/Dest "); P.Name(o, a.target^)
  END;
  Out.String(o, " >>"); Out.Ln(o)
END WriteAnnot;

(* The links of each page, as annotations, in annotRefs[pg] the array
   of them (0 if none) *)
PROCEDURE WriteAnnots(VAR m: Matrix; VAR annotRefs: Ints);
  VAR a, b: Annot; o: Out.Stream; n, i, pg: INTEGER; obj: LONGINT; refs: Ints;
BEGIN
  NEW(annotRefs, npages);
  FOR pg := 0 TO npages - 1 DO annotRefs[pg] := 0 END;
  o := pdf.out;
  a := annots;
  WHILE a # NIL DO
    (* the links of a's page, a to b *)
    pg := a.pg; n := 0; b := a;
    WHILE (b # NIL) & (b.pg = pg) DO INC(n); b := b.next END;
    NEW(refs, n); n := 0;
    WHILE a # b DO
      IF Anchored(a) THEN
        obj := P.Reserve(pdf); P.Begin(pdf, obj); WriteAnnot(a, m); P.End(pdf);
        refs[n] := obj; INC(n)
      END;
      a := a.next
    END;
    IF n > 0 THEN
      annotRefs[pg] := P.Reserve(pdf); P.Begin(pdf, annotRefs[pg]);
      Out.Char(o, "[");
      FOR i := 0 TO n - 1 DO
        IF (i > 0) & (i MOD 10 = 0) THEN Out.Ln(o) ELSE Out.Char(o, " ") END;
        P.Ref(o, refs[i])
      END;
      Out.String(o, " ]"); Out.Ln(o);
      P.End(pdf)
    END
  END
END WriteAnnots;

(* The named destinations, as a dictionary, its object's number, or 0 if
   there are none (#2a) *)
PROCEDURE WriteDests(VAR m: Matrix; kids: Ints): LONGINT;
  VAR d: Dest; o: Out.Stream; n: LONGINT;
BEGIN
  d := dests;
  WHILE (d # NIL) & ~d.shown DO d := d.link END;
  IF d = NIL THEN RETURN 0 END;
  o := pdf.out;
  n := P.Reserve(pdf); P.Begin(pdf, n);
  Out.String(o, "<<"); Out.Ln(o);
  d := dests;
  WHILE d # NIL DO
    IF d.shown THEN
      P.Name(o, d.name^); Out.Char(o, " "); View(o, d, m, kids); Out.Ln(o)
    END;
    d := d.link
  END;
  Out.String(o, ">>"); Out.Ln(o);
  P.End(pdf);
  RETURN n
END WriteDests;

(* The bookmarks put in the order their pages are shown in, those of a
   page as they came, as gropdf keeps them, if pages were moved: num[i]
   is the number bookmark i was made with. One made where no page is
   shown stays with the one before it. *)
PROCEDURE SortBookmarks(num: Ints);
  VAR place, at: Ints; i, k, n: INTEGER; b: C.Bookmarks; d: Dest;
    name: ARRAY 32 OF CHAR; moved: BOOLEAN; last: LONGINT;
BEGIN
  n := C.nbookmarks; moved := FALSE;
  FOR i := 0 TO n - 1 DO num[i] := i END;
  NEW(place, npages);
  FOR i := 0 TO npages - 1 DO
    place[order[i]] := i;
    IF order[i] # i THEN moved := TRUE END
  END;
  IF ~moved THEN RETURN END;
  NEW(at, n); NEW(b, n); last := 0;
  FOR i := 0 TO n - 1 DO
    BookmarkName(i, name); d := FindDest(name);
    IF (d # NIL) & d.shown THEN last := place[d.pg] END;
    k := i;
    WHILE (k > 0) & (at[k - 1] > last) DO
      at[k] := at[k - 1]; num[k] := num[k - 1]; DEC(k)
    END;
    at[k] := last; num[k] := i
  END;
  FOR i := 0 TO n - 1 DO b[i] := C.bookmarks[num[i]] END;
  C.bookmarks := b
END SortBookmarks;

(* The bookmarks, as the document's outline, its object's number, or 0
   if there are none: dpost's orderbookmarks makes the tree, and an
   item's /Count is the number of items under it that show, negative if
   it is closed *)
PROCEDURE WriteOutline(): LONGINT;
  VAR o: Out.Stream; root: LONGINT; i, p, n: INTEGER; b: C.Bookmarks;
    refs, first, last, next, prev, shown: Ints;
    num: Ints; name: ARRAY 32 OF CHAR; d: Dest;
BEGIN
  n := C.nbookmarks;
  IF n = 0 THEN RETURN 0 END;
  NEW(num, n); SortBookmarks(num);
  C.OrderBookmarks;
  b := C.bookmarks; o := pdf.out;
  NEW(refs, n); NEW(first, n + 1); NEW(last, n + 1); NEW(next, n);
  NEW(prev, n); NEW(shown, n + 1);
  root := P.Reserve(pdf);
  (* the tree, the root at index n *)
  FOR i := 0 TO n DO first[i] := -1; last[i] := -1; shown[i] := 0 END;
  FOR i := 0 TO n - 1 DO
    refs[i] := P.Reserve(pdf);
    IF b[i].parent >= 0 THEN p := b[i].parent ELSE p := n END;
    next[i] := -1; prev[i] := last[p];
    IF last[p] >= 0 THEN next[last[p]] := i ELSE first[p] := i END;
    last[p] := i
  END;
  (* how many show under each, children after their parents *)
  FOR i := n - 1 TO 0 BY -1 DO
    IF b[i].parent >= 0 THEN p := b[i].parent ELSE p := n END;
    INC(shown[p]);
    IF ~b[i].closed THEN INC(shown[p], shown[i]) END
  END;
  FOR i := 0 TO n - 1 DO
    P.Begin(pdf, refs[i]);
    Out.String(o, "<< /Title "); Out.String(o, b[i].Title^); Out.Ln(o);
    Out.String(o, "/Parent ");
    IF b[i].parent >= 0 THEN P.Ref(o, refs[b[i].parent]) ELSE P.Ref(o, root) END;
    IF prev[i] >= 0 THEN Out.String(o, " /Prev "); P.Ref(o, refs[prev[i]]) END;
    IF next[i] >= 0 THEN Out.String(o, " /Next "); P.Ref(o, refs[next[i]]) END;
    IF first[i] >= 0 THEN
      Out.String(o, " /First "); P.Ref(o, refs[first[i]]);
      Out.String(o, " /Last "); P.Ref(o, refs[last[i]]);
      Out.String(o, " /Count ");
      IF b[i].closed THEN Out.Int(o, -shown[i]) ELSE Out.Int(o, shown[i]) END
    END;
    BookmarkName(SHORT(num[i]), name);
    (* none if it was made where no page is shown (#4a) *)
    d := FindDest(name);
    IF (d # NIL) & d.shown THEN Out.String(o, " /Dest "); P.Name(o, name) END;
    Out.String(o, " >>"); Out.Ln(o);
    P.End(pdf)
  END;
  P.Begin(pdf, root);
  Out.String(o, "<< /Type /Outlines /First "); P.Ref(o, refs[first[n]]);
  Out.String(o, " /Last "); P.Ref(o, refs[last[n]]);
  Out.String(o, " /Count "); Out.Int(o, shown[n]); Out.String(o, " >>"); Out.Ln(o);
  P.End(pdf);
  RETURN root
END WriteOutline;

(* An entry of the document's information, if it was given: its value
   is the pdfmark's string, which is PDF's too *)
PROCEDURE InfoEntry(o: Out.Stream; key-: ARRAY OF CHAR; value: S.String);
BEGIN
  IF value # NIL THEN
    Out.Ln(o); Out.String(o, key); Out.Char(o, " "); Out.String(o, value^)
  END
END InfoEntry;

(* The objects written at the end, and the file *)
PROCEDURE Finish;
  VAR m: Matrix; s, o: Out.Stream; i: INTEGER; info, destsObj, outline: LONGINT;
    kids, annotRefs: Ints;
    urx, ury: LONGREAL; d: Date.Date; msg: S.String; text: ARRAY 64 OF CHAR;
BEGIN
  C.MarksUnplaced;
  IF ~Date.Get(d, msg) THEN
    C.Fatal("$SOURCE_DATE_EPOCH: ", msg^);
    Date.Now(d)
  END;
  o := pdf.out;
  (* a PDF must have a page: none set gives one blank, as ps2pdf does
     (the user's #1a) *)
  IF npages = 0 THEN page := Out.New(); PlacePage; EndPage END;

  C.PageMatrix(m); s := Out.New();
  marksObj := 0;
  IF MarksDrawn() THEN
    (* the page's first state saved for the marks *)
    Out.String(s, "q"); Out.Ln(s)
  END;
  FOR i := 0 TO 5 DO P.Real(s, m[i], 6); Out.Char(s, " ") END;
  Out.String(s, "cm"); Out.Ln(s);
  Out.String(s, "1 J"); Out.Ln(s);  (* dpost.ps's 1 setlinecap *)
  P.Stream(pdf, prefix, "", s);
  IF MarksDrawn() THEN
    marksObj := P.Reserve(pdf); s := Out.New(); Marks(s);
    P.Stream(pdf, marksObj, "", s)
  END;

  P.Begin(pdf, resources);
  Out.String(o, "<< /Font <<"); Fonts.Entries(o); Out.String(o, " >>");
  IF marksObj # 0 THEN
    Out.String(o, " /ColorSpace << /CSAll [/Separation /All /DeviceCMYK");
    Out.String(o, " << /FunctionType 2 /Domain [0 1] /C0 [0 0 0 0] /C1 [1 1 1 1] /N 1 >>] >>")
  END;
  IF nforms > 0 THEN
    Out.String(o, " /XObject <<");
    FOR i := 0 TO nforms - 1 DO
      Out.String(o, " /Fm"); Out.Int(o, forms[i]); Out.Char(o, " "); P.Ref(o, forms[i])
    END;
    Out.String(o, " >>")
  END;
  Out.String(o, " >>"); Out.Ln(o);
  P.End(pdf);

  C.PageBox(urx, ury);
  NEW(kids, npages);
  FOR i := 0 TO npages - 1 DO kids[i] := P.Reserve(pdf) END;
  WriteAnnots(m, annotRefs);
  IF warnUnlinked THEN Unlinked END;
  destsObj := WriteDests(m, kids);
  outline := WriteOutline();
  FOR i := 0 TO npages - 1 DO
    P.Begin(pdf, kids[i]);
    Out.String(o, "<< /Type /Page /Parent "); P.Ref(o, pagesObj);
    Out.String(o, " /MediaBox [0 0 "); P.Real(o, urx, 3); Out.Char(o, " ");
    P.Real(o, ury, 3); Out.Char(o, "]");
    PdfBox(o, "TrimBox", C.trimat);
    PdfBox(o, "BleedBox", C.bleedat);
    PdfBox(o, "CropBox", C.cropat);
    Out.Ln(o);
    Out.String(o, "/Resources "); P.Ref(o, resources);
    Out.String(o, " /Contents ["); P.Ref(o, prefix); Out.Char(o, " ");
    P.Ref(o, contents[i]);
    IF marksObj # 0 THEN Out.Char(o, " "); P.Ref(o, marksObj) END;
    Out.Char(o, "]");
    IF annotRefs[i] # 0 THEN Out.String(o, " /Annots "); P.Ref(o, annotRefs[i]) END;
    Out.String(o, " >>"); Out.Ln(o);
    P.End(pdf)
  END;

  P.Begin(pdf, pagesObj);
  Out.String(o, "<< /Type /Pages /Kids [");
  FOR i := 0 TO npages - 1 DO
    IF (i > 0) & (i MOD 10 = 0) THEN Out.Ln(o) ELSE Out.Char(o, " ") END;
    P.Ref(o, kids[order[i]])
  END;
  Out.String(o, " ] /Count "); Out.Int(o, npages); Out.String(o, " >>"); Out.Ln(o);
  P.End(pdf);

  P.Begin(pdf, catalog);
  Out.String(o, "<< /Type /Catalog /Pages "); P.Ref(o, pagesObj);
  IF destsObj # 0 THEN Out.String(o, " /Dests "); P.Ref(o, destsObj) END;
  IF outline # 0 THEN
    Out.String(o, " /Outlines "); P.Ref(o, outline);
    Out.String(o, " /PageMode /UseOutlines")  (* #6a *)
  END;
  IF (copies > 1) OR (C.title # NIL) THEN
    Out.String(o, " /ViewerPreferences <<");
    IF C.title # NIL THEN Out.String(o, " /DisplayDocTitle true") END;
    IF copies > 1 THEN Out.String(o, " /NumCopies "); Out.Int(o, copies) END;
    Out.String(o, " >>")
  END;
  Out.String(o, " >>"); Out.Ln(o);
  P.End(pdf);

  info := P.Reserve(pdf);
  P.Begin(pdf, info);
  Out.String(o, "<< /Producer "); P.String(o, Producer);
  Date.Pdf(d, text);
  Out.String(o, " /CreationDate "); Out.String(o, text);
  InfoEntry(o, "/Title", C.title); InfoEntry(o, "/Author", C.author);
  InfoEntry(o, "/Subject", C.subject); InfoEntry(o, "/Keywords", C.keywords);
  Out.String(o, " >>"); Out.Ln(o);
  P.End(pdf);

  Fonts.Write(pdf);
  P.Finish(pdf, catalog, info);
  P.Write(pdf)
END Finish;

(* DpostFont's fatal errors *)
PROCEDURE FontFatal(msg-: ARRAY OF CHAR);
BEGIN
  C.Fatal(msg, "")
END FontFatal;

(* Position n has a font put in it *)
PROCEDURE Mounted(n: INTEGER);
BEGIN
  IF (n >= 0) & (n <= F.NFont) THEN bases[n] := NIL; sourced[n] := FALSE END
END Mounted;

(* DpostSupply's %%DocumentNeededResources, which PDF hasn't *)
PROCEDURE NoNeed(what-, name-: ARRAY OF CHAR);
END NoNeed;

PROCEDURE Init;
  VAR i: INTEGER;
BEGIN
  fontdir := RoffData.fontDir;
  initialized := FALSE; seenpage := FALSE; compress := TRUE;
  pictures := TRUE; forms := NIL; nforms := 0;
  copies := 1; put1sIndex := 0;
  warned := {};
  FOR i := 0 TO F.NFont DO bases[i] := NIL; sourced[i] := FALSE END;
  psNames := NIL; psNamesRead := FALSE;
  NEW(contents, 16); npages := 0;
  NEW(order, 16); norder := 0; insert := -1; pageNames := NIL;
  pageOn := FALSE; page := Out.Discard();
  NEW(pathOp, 16); NEW(pathPt, 6 * 16);
  lineWidth := 0.3D0; lastc := 0; psDev := NIL; psAfms := NIL; color := DefaultColor; wantcolor := FALSE; reverse := FALSE;
  lastend := 0; dYSet := FALSE; dY1 := 0; dY2 := 0;
  Gray(backColor, 0);
  FOR i := 0 TO NDestHash - 1 DO destTab[i] := NIL END;
  dests := NIL; lastDest := NIL; annots := NIL; lastAnnot := NIL;
  offLinks := NIL; warnUnlinked := FALSE;
  placed := FALSE; encoding := PlainEncoding;
  ResetText; ResetDrawing;
  F.fatal := FontFatal; F.mounted := Mounted;
  (* what DpostSupply writes is dpost's PostScript: only its messages
     and statuses are dpdf's *)
  Supply.rf := Out.Discard(); Supply.sf := Out.Discard();
  Supply.fatal := FontFatal; Supply.need := NoNeed;
  NEW(writer); C.writer := writer
END Init;

VAR p: Getopt.Parser; name: S.String;

BEGIN
  (* messages are named by the command as it was run, path and all *)
  name := RoffArgs.Get(0); RoffDiag.SetName(name^);
  Init;
  p := Getopt.New(OptNames);
  Options(p);
  pdf := P.New(compress);
  catalog := P.Reserve(pdf); pagesObj := P.Reserve(pdf);
  prefix := P.Reserve(pdf); resources := P.Reserve(pdf);
  F.fontdir := fontdir;
  C.Arguments(p);
  Finish;
  RoffDiag.Exit(0)
END dpdf.
