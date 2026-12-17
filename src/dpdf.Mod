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

   Differences from dpost, beyond PDF's own (docs/user/differences.md):
   - x X Track is passed over: every glyph is at troff's place already. *)

IMPORT MathL, RoffArgs, RoffData, RoffDev, RoffDiag, RoffFontMap,
  D := RoffDitroff, Getopt := RoffGetopt, Date := DpostDate,
  F := DpostFont, Out := DpostOut, S := RoffStrings, RoffAfm,
  C := DpostCore, P := PdfFile, Fonts := DpdfFonts, PdfEnc;

CONST
  Producer = "poroff dpdf (from Heirloom Documentation Tools dpost 8.77)";
  OptNames = "a:c:de:m:n:o:p:tw:x:y:A:C:J:F:H:L:M:OP:R:S:T:DI";
  FractSize = D.FractSize;
  Digits = "0123456789abcdef";
  LineLength = 72;  (* a TJ array's line is broken after about this *)

  (* what is warned of once *)
  WDraw = 0; WColor = 1; WBaseline = 2; WPath = 3; WMark = 4; WLink = 5;
  WPicture = 6; WSupply = 7; WCharlib = 8; WPostScript = 9; WSetup = 10;
  WMarks = 11; WNoName = 12;

TYPE
  (* the writer of PDF: DpostCore's commands, as dpdf does them *)
  Writer = POINTER TO WriterDesc;
  WriterDesc = RECORD (C.WriterDesc) END;

  Ints = POINTER TO ARRAY OF INTEGER;

  (* a PostScript matrix, [a b c d e f] *)
  Matrix = ARRAY 6 OF LONGREAL;

TYPE
  (* a line "/R /Times-Roman def" of dpost.ps: the PostScript name of a
     font dpost sets by its internal name *)
  PsName = POINTER TO PsNameDesc;
  PsNameDesc = RECORD key, name: S.String; next: PsName END;

VAR
  pdf: P.File;
  (* the objects named before they are written: the catalog, the
     pages, the transformation put before every page, the resources *)
  catalog, pagesObj, prefix, resources: INTEGER;
  contents: Ints;  (* the pages' content streams, contents[0 .. npages-1] *)
  npages: INTEGER;
  page: Out.Stream;  (* the page's content, or nowhere *)
  pageOn: BOOLEAN;  (* the page is written: -o *)

  fontdir: S.String;
  initialized, seenpage, compress, landscape: BOOLEAN;
  copies, put1sIndex: INTEGER;
  mag, aspect, xoff, yoff: LONGREAL;
  warned: SET;
  bases: ARRAY F.NFont + 1 OF S.String;  (* devpost's base fonts, by position *)
  psNames: PsName;  (* dpost.ps's names of the fonts, if read *)
  psNamesRead: BOOLEAN;

  (* the text being written: in BT, in a TJ array, in its hex string;
     the font, text matrix and rise set; vx, where the viewer has got to
     along the line; col, the line's length *)
  inText, inArray, inHex: BOOLEAN;
  curFont: Fonts.Font;
  tmA, tmC, tmD, vx, rise: LONGREAL;
  tmY, col: INTEGER;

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

PROCEDURE NotYet(w: INTEGER; what-: ARRAY OF CHAR);
BEGIN
  IF ~(w IN warned) THEN
    INCL(warned, w);
    RoffDiag.Begin; RoffDiag.String(what);
    RoffDiag.String(" not yet written in PDF: passed over"); C.Fail(FALSE)
  END
END NotYet;

(* x rounded to places decimals, as PdfFile.Real writes it *)
PROCEDURE Round(x: LONGREAL; places: INTEGER): LONGREAL;
  VAR p: LONGREAL; i: INTEGER;
BEGIN
  p := 1;
  FOR i := 1 TO places DO p := p * 10 END;
  IF x < 0 THEN RETURN -ENTIER(-x * p + 0.5D0) / p
  ELSE RETURN ENTIER(x * p + 0.5D0) / p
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
  Out.Hex(page, code, Digits); INC(col, 2);
  vx := vx + w * a / 1000
END Show;

(* The glyph at index i of position k, at the place set *)
PROCEDURE DrawGlyph(k, i: INTEGER);
  VAR m: F.Mount; af: RoffAfm.Font; name, base: S.String;
    adjust, code, dx, dy: INTEGER; w, a, c, d: LONGREAL; t: Fonts.Font;
BEGIN
  IF ~pageOn THEN RETURN END;
  m := F.mounts[k]; name := NIL;
  IF m.afm # NIL THEN
    af := m.afm.font; base := af.fontname;
    IF (af.names # NIL) & (i < LEN(af.names^)) THEN name := af.names[i] END;
    IF name = NIL THEN NotYet(WCharlib, "charlib's characters are"); RETURN END;
    IF ODD(af.spec DIV RoffAfm.S) THEN adjust := Fonts.SymbolPs
    ELSIF ODD(af.spec DIV RoffAfm.S1) THEN adjust := Fonts.Times1
    ELSE adjust := Fonts.Plain
    END
  ELSE
    code := m.code[i];
    IF code < 33 THEN NotYet(WCharlib, "charlib's characters are"); RETURN END;
    base := Base(k);
    name := PdfEnc.Name(Fonts.Encoding(base^), code);
    IF name = NIL THEN
      Warn(WNoName, "a character with a code its base font has no glyph for is passed over");
      RETURN
    END;
    IF S.Equal(m.name^, "S") THEN adjust := Fonts.SymbolPost
    ELSIF S.Equal(m.name^, "S1") THEN adjust := Fonts.Times1
    ELSE adjust := Fonts.Plain
    END
  END;
  w := Round(m.width[i] * 72000.0D0 / (LONG(C.unitwidth) * F.dev.res), 3);
  Fonts.Glyph(pdf, base, adjust, name^, w, t, code);
  Fonts.Adjust(adjust, name^, dx, dy);
  FontMatrix(k, a, c, d);
  a := Round(a, 4); c := Round(c, 4); d := Round(d, 4);
  IF a > 0 THEN
    Show(t, code, w, a, c, d, Round(C.hpos + dx * a / 1000, 3), C.vpos,
      Round(dy / 1000.0D0, 3))
  END
END DrawGlyph;

(* The index of character c - 32 in font position k's tables, or 0 *)
PROCEDURE Fit(k, c: INTEGER): INTEGER;
  VAR t: RoffDev.Ints;
BEGIN
  t := F.mounts[k].fitab;
  IF (t = NIL) OR (c >= LEN(t^)) THEN RETURN 0 END;
  RETURN t[c]
END Fit;

(* Character c: in the font set, or else in the first special font that
   has it, from smnt on: put1. As dpost does, a character from a special
   font sets horscale back to 1. *)
PROCEDURE Put1(c: INTEGER);
  VAR i, j, k, ofont: INTEGER; m: F.Mount;
BEGIN
  DEC(c, 32);
  IF c <= 0 THEN RETURN END;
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
    IF (i < LEN(m.code^)) & (m.code[i] # 0) THEN DrawGlyph(k, i) END
  END;
  IF C.font # ofont THEN SetFont(ofont) END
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
        IF m # RoffAfm.NoCode THEN Put1(m + 32); RETURN END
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
  IF put1sIndex < d.nnames THEN Put1(put1sIndex + 128) ELSE put1sIndex := 0 END
END Put1s;

(* N n: code n of the font set, as dpost's oput writes it: in an AFM
   font, the character of the ASCII code n; in devpost's, the one whose
   code is n *)
(* The character of code n in the font, or, if the font has none, nothing,
   warned of (the user's #3c): dpost sends the code to the interpreter,
   which draws whatever its font has there, but a PDF names glyphs *)
PROCEDURE Number(n: INTEGER);
  VAR m: F.Mount; i: INTEGER;
BEGIN
  m := F.mounts[C.font];
  IF m.code = NIL THEN RETURN END;
  i := 0;
  IF m.afm # NIL THEN
    IF (n > 32) & (n < 128) THEN i := Fit(C.font, n - 32) END
  ELSE
    i := 1;
    WHILE (i < LEN(m.code^)) & (m.code[i] # n) DO INC(i) END;
    IF i = LEN(m.code^) THEN i := 0 END
  END;
  IF i # 0 THEN DrawGlyph(C.font, i)
  ELSE
    RoffDiag.Begin; RoffDiag.String("font ");
    IF m.name # NIL THEN RoffDiag.String(m.name^) ELSE RoffDiag.Int(C.font) END;
    RoffDiag.String(" has no character of code "); RoffDiag.Int(n);
    RoffDiag.String(": passed over"); C.Fail(FALSE)
  END
END Number;

(* Pages *)

(* The page's content, kept *)
PROCEDURE EndPage;
  VAR n, i: INTEGER; t: Ints;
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

(* Ends the page, and begins page pg, the next, or none if pg is -1:
   t_page *)
PROCEDURE TPage(pg: INTEGER);
BEGIN
  EndText;
  IF pageOn THEN INC(C.printed); EndPage END;
  pageOn := (pg >= 0) & C.InOlist(pg);
  IF pageOn THEN page := Out.New() ELSE page := Out.Discard() END;
  ResetText;
  C.hpos := 0; C.vpos := 0;
  seenpage := TRUE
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

(* The writer of PDF *)

PROCEDURE (w: Writer) Start*;
BEGIN
  pageOn := FALSE; page := Out.Discard(); ResetText
END Start;

PROCEDURE (w: Writer) Char*(c: INTEGER); BEGIN Put1(c) END Char;
PROCEDURE (w: Writer) CharName*(name-: ARRAY OF CHAR); BEGIN Put1s(name) END CharName;
PROCEDURE (w: Writer) Number*(n: INTEGER); BEGIN Number(n) END Number;
PROCEDURE (w: Writer) Draw*(VAR c: D.Command); BEGIN NotYet(WDraw, "drawing is") END Draw;
PROCEDURE (w: Writer) Size*(n: INTEGER; f: REAL); BEGIN SetSize(n, f) END Size;
PROCEDURE (w: Writer) Font*(s-: ARRAY OF CHAR); BEGIN SetFont(TFont(s)) END Font;
PROCEDURE (w: Writer) Page*(pg: INTEGER); BEGIN TPage(pg) END Page;
PROCEDURE (w: Writer) Init*; BEGIN TInit END Init;
PROCEDURE (w: Writer) Trailer*; BEGIN EndText END Trailer;
PROCEDURE (w: Writer) Height*(n: INTEGER; f: REAL); BEGIN TCharht(n, f) END Height;
PROCEDURE (w: Writer) Slant*(n: INTEGER); BEGIN TSlant(n) END Slant;
PROCEDURE (w: Writer) Track*(text-: ARRAY OF CHAR); BEGIN END Track;
PROCEDURE (w: Writer) Sync*; BEGIN C.subfont := 0 END Sync;

PROCEDURE (w: Writer) PSSetup*(text-: ARRAY OF CHAR);
BEGIN
  Warn(WSetup, "x X PSSetup is PostScript, which PDF can't run: passed over")
END PSSetup;

PROCEDURE (w: Writer) PostScript*(text-: ARRAY OF CHAR);
BEGIN
  Warn(WPostScript, "x X PS is PostScript, which PDF can't run: passed over")
END PostScript;

PROCEDURE (w: Writer) SupplyFont*(text-: ARRAY OF CHAR);
BEGIN NotYet(WSupply, "a font supplied is")
END SupplyFont;

PROCEDURE (w: Writer) BeginPath*(text-: ARRAY OF CHAR; object: BOOLEAN);
BEGIN NotYet(WPath, "a path is")
END BeginPath;

PROCEDURE (w: Writer) DrawPath*(text-: ARRAY OF CHAR; object: BOOLEAN);
BEGIN NotYet(WPath, "a path is")
END DrawPath;

PROCEDURE (w: Writer) NewBaseline*(text-: ARRAY OF CHAR);
BEGIN NotYet(WBaseline, "text on a baseline is")
END NewBaseline;

PROCEDURE (w: Writer) DrawText*(text-: ARRAY OF CHAR);
BEGIN NotYet(WBaseline, "text on a baseline is")
END DrawText;

PROCEDURE (w: Writer) SetText*(text-: ARRAY OF CHAR);
BEGIN NotYet(WBaseline, "text on a baseline is")
END SetText;

PROCEDURE (w: Writer) SetColor*(text-: ARRAY OF CHAR);
BEGIN NotYet(WColor, "color is")
END SetColor;

PROCEDURE (w: Writer) PdfMark*(text-: ARRAY OF CHAR);
BEGIN NotYet(WMark, "x X PDFMark is")
END PdfMark;

PROCEDURE (w: Writer) Anchor*(text-: ARRAY OF CHAR);
BEGIN NotYet(WLink, "a link or anchor is")
END Anchor;

PROCEDURE (w: Writer) Link*(text-: ARRAY OF CHAR);
BEGIN NotYet(WLink, "a link or anchor is")
END Link;

PROCEDURE (w: Writer) ULink*(text-: ARRAY OF CHAR);
BEGIN NotYet(WLink, "a link or anchor is")
END ULink;

PROCEDURE (w: Writer) Picture*(text-: ARRAY OF CHAR);
BEGIN NotYet(WPicture, "a picture is")
END Picture;

PROCEDURE (w: Writer) InlinePicture*(VAR c: D.Command);
BEGIN NotYet(WPicture, "a picture is")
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
    | "a": aspect := C.Atof(arg^)
    | "c": copies := S.Atoi(arg^, 0)
    | "d": compress := FALSE
    | "m": mag := C.Atof(arg^)
    | "o": C.OutList(arg^)
    | "p": landscape := arg[0] = "l"
    | "w":  (* the lines' width: chunk 4's *)
    | "x": xoff := C.Atof(arg^)
    | "y": yoff := C.Atof(arg^)
    | "F": fontdir := arg
    | "M": NotYet(WMarks, "-M's marks are")
    | "O":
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

(* m := op × m, as PostScript's concat does *)
PROCEDURE Concat(VAR m: Matrix; a, b, c, d, e, f: LONGREAL);
  VAR t: Matrix;
BEGIN
  t[0] := a * m[0] + b * m[2]; t[1] := a * m[1] + b * m[3];
  t[2] := c * m[0] + d * m[2]; t[3] := c * m[1] + d * m[3];
  t[4] := e * m[0] + f * m[2] + m[4]; t[5] := e * m[1] + f * m[3] + m[5];
  m := t
END Concat;

(* The page's box: dpost.ps's pagebbox *)
PROCEDURE PageBox(VAR urx, ury: LONGREAL);
BEGIN
  IF C.mediasize.flag # {} THEN
    urx := C.mediasize.val[2] * 72.0D0 / C.res; ury := C.mediasize.val[3] * 72.0D0 / C.res
  ELSE urx := 612; ury := 792
  END
END PageBox;

(* The transformation dpost.ps's setup makes, from troff's units to the
   page's: pagedimensions and setup *)
PROCEDURE PageMatrix(VAR m: Matrix);
  VAR urx, ury, w, h, t, s, angle: LONGREAL; orient: INTEGER;
BEGIN
  PageBox(urx, ury);
  w := urx; h := ury; orient := 0;
  IF landscape THEN t := w; w := h; h := t; orient := 90 END;
  m[0] := 1; m[1] := 0; m[2] := 0; m[3] := 1; m[4] := 0; m[5] := 0;
  Concat(m, 1, 0, 0, 1, urx / 2, ury / 2);
  angle := -orient * MathL.pi / 180;
  Concat(m, MathL.cos(angle), MathL.sin(angle), -MathL.sin(angle), MathL.cos(angle), 0, 0);
  Concat(m, 1, 0, 0, 1, -w / 2, h / 2);
  Concat(m, 1, 0, 0, 1, xoff * 72, yoff * 72);
  Concat(m, mag, 0, 0, mag * aspect, 0, 0);
  IF C.res > 0 THEN s := 72.0D0 / C.res ELSE s := 1 END;
  Concat(m, s, 0, 0, s, 0, 0)
END PageMatrix;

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

(* The objects written at the end, and the file *)
PROCEDURE Finish;
  VAR m: Matrix; s, o: Out.Stream; i, info: INTEGER; kids: Ints;
    urx, ury: LONGREAL; d: Date.Date; msg: S.String; text: ARRAY 64 OF CHAR;
BEGIN
  IF ~Date.Get(d, msg) THEN
    C.Fatal("$SOURCE_DATE_EPOCH: ", msg^);
    Date.Now(d)
  END;
  o := pdf.out;
  (* a PDF must have a page: none set gives one blank, as ps2pdf does
     (the user's #1a) *)
  IF npages = 0 THEN page := Out.New(); EndPage END;

  PageMatrix(m); s := Out.New();
  FOR i := 0 TO 5 DO P.Real(s, m[i], 6); Out.Char(s, " ") END;
  Out.String(s, "cm"); Out.Ln(s);
  P.Stream(pdf, prefix, "", s);

  P.Begin(pdf, resources);
  Out.String(o, "<< /Font <<"); Fonts.Entries(o); Out.String(o, " >> >>"); Out.Ln(o);
  P.End(pdf);

  PageBox(urx, ury);
  NEW(kids, npages);
  FOR i := 0 TO npages - 1 DO
    kids[i] := P.Reserve(pdf);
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
    P.Ref(o, contents[i]); Out.String(o, "] >>"); Out.Ln(o);
    P.End(pdf)
  END;

  P.Begin(pdf, pagesObj);
  Out.String(o, "<< /Type /Pages /Kids [");
  FOR i := 0 TO npages - 1 DO
    IF (i > 0) & (i MOD 10 = 0) THEN Out.Ln(o) ELSE Out.Char(o, " ") END;
    P.Ref(o, kids[i])
  END;
  Out.String(o, " ] /Count "); Out.Int(o, npages); Out.String(o, " >>"); Out.Ln(o);
  P.End(pdf);

  P.Begin(pdf, catalog);
  Out.String(o, "<< /Type /Catalog /Pages "); P.Ref(o, pagesObj);
  IF copies > 1 THEN
    Out.String(o, " /ViewerPreferences << /NumCopies "); Out.Int(o, copies);
    Out.String(o, " >>")
  END;
  Out.String(o, " >>"); Out.Ln(o);
  P.End(pdf);

  info := P.Reserve(pdf);
  P.Begin(pdf, info);
  Out.String(o, "<< /Producer "); P.String(o, Producer);
  Date.Pdf(d, text);
  Out.String(o, " /CreationDate "); Out.String(o, text); Out.String(o, " >>");
  Out.Ln(o);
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
  IF (n >= 0) & (n <= F.NFont) THEN bases[n] := NIL END
END Mounted;

PROCEDURE Init;
  VAR i: INTEGER;
BEGIN
  fontdir := RoffData.fontDir;
  initialized := FALSE; seenpage := FALSE; compress := TRUE; landscape := FALSE;
  copies := 1; put1sIndex := 0;
  mag := 1; aspect := 1; xoff := 0; yoff := 0;
  warned := {};
  FOR i := 0 TO F.NFont DO bases[i] := NIL END;
  psNames := NIL; psNamesRead := FALSE;
  NEW(contents, 16); npages := 0;
  pageOn := FALSE; page := Out.Discard();
  ResetText;
  F.fatal := FontFatal; F.mounted := Mounted;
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
