MODULE DpostCore;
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
(* DpostCore: what dpost and dpdf share of reading ditroff and acting on
   it, with what they write behind an abstract Writer, as troff and
   nroff share TroffDev's Device (Phase 16.4, #2a). From heirloom-doctools'
   troff/troff.d/dpost.d: dpost.c (conv, devcntrl, arguments, t_size,
   t_papersize, t_cutat, boxcmp, t_linkcolor, t_linkborder,
   t_linkborderstyle, t_link's box, and setmarks), misc.c (error,
   out_list, in_olist, str_convert); CDDL, as they are. Moved here from
   dpost.Mod, unchanged, in Phase 16.4, chunk 1, and setmarks in Phase
   17.11, for dpdf's -M. The page's matrix, dpost.ps's setup, written
   for dpdf in Phase 16.4, moved here from dpdf in Phase 17.10, so
   dpost moves its views by it too.

   Here are the place on the page, the font and size set, the
   resolution, the device, the pages -o asks for, the paper's and the
   cut boxes, the links' looks, and the counts of lines and pages that
   messages give. A writer (dpost's PostScript, dpdf's PDF) is put in
   writer before Arguments runs; each command that writes, or that
   changes what a writer keeps of the printer's state, is a method of
   it. A method a writer doesn't define halts with 109: a programmer's
   error. The writer keeps the text of its output, and works out what
   it needs, from the state here.

   The differences from the C are dpost's (dpost.Mod's first comment,
   docs/user/differences.md). *)

IMPORT MathL, RoffDev, RoffDiag, RoffInput, D := RoffDitroff, Getopt := RoffGetopt,
  Reals := RoffReals, F := DpostFont, S := RoffStrings, UnixErrors;

CONST
  FractSize* = D.FractSize;
  DevSize = 20;  (* devname[], with its 0X *)

  MaxBookmarkLevel* = 20;

  (* -M's marks: Mflag's M_CUT, M_STAR, M_REG, M_COL *)
  MarkCut* = 0; MarkStar* = 1; MarkReg* = 2; MarkCol* = 3;

  (* a Box's flags *)
  Set* = 0; Media* = 1;

TYPE
  (* a PostScript matrix, [a b c d e f] *)
  Matrix* = ARRAY 6 OF LONGREAL;

  Pairs = POINTER TO ARRAY OF INTEGER;

  (* x X PaperSize's media, and TrimAt's, BleedAt's and CropAt's boxes:
     struct box. val is the left, top, width and height, in the
     input's units; flag has Set if a command set it, and Media if
     PaperSize asked for the media to be set too. *)
  Box* = RECORD
    flag*: SET;
    val*: ARRAY 4 OF INTEGER
  END;

  (* x X PDFMark Bookmark's: Title as the pdfmark has it, title as it
     came; level, and count, of the bookmarks directly under it, worked
     out at the end, and parent, the index of the bookmark it is under
     (-1 if none), for dpdf's outline; closed for BookmarkClosed: struct
     Bookmark *)
  Bookmark* = RECORD
    Title*, title*: S.String;
    level*, count*, parent*: INTEGER;
    closed*: BOOLEAN
  END;
  Bookmarks* = POINTER TO ARRAY OF Bookmark;

  (* What a writer does with the commands that write. Each method halts
     with 109 unless the writer defines it. *)
  Writer* = POINTER TO WriterDesc;
  WriterDesc* = RECORD END;

  Missing = POINTER TO MissingDesc;
  MissingDesc = RECORD key: S.String; next: Missing END;

VAR
  (* -p landscape, -m, -a, -x and -y: the page's transformation *)
  landscape*: BOOLEAN;
  mag*, aspect*, xoff*, yoff*: LONGREAL;
  writer*: Writer;

  realdev*, devname*: S.String;
  realIsDev*: BOOLEAN;  (* realdev is devname, as the C's pointer to it *)
  res*, printed*: INTEGER;
  ignore*: BOOLEAN;  (* -I: fatal errors are warnings *)
  lineno*: LONGINT;

  (* -o's ranges, olist[0 .. nolist-1], first and last of each *)
  olist: Pairs;
  nolist: INTEGER;

  (* the font and size set; DESC's sizes, pstab[0 .. nsizes-1] *)
  font*, subfont*, size*, nsizes*, unitwidth*: INTEGER;
  fractsize*, horscale*: REAL;
  pstab*: RoffDev.Ints;

  (* where the next text goes; the word spaces (w) seen *)
  hpos*, vpos*, wordspace*: INTEGER;

  (* x X PaperSize's and the cut boxes *)
  mediasize*, trimat*, bleedat*, cropat*: Box;
  (* -M's marks, of MarkCut .. MarkCol: Mflag *)
  marks*: SET;

  (* the links' looks: "%g %g %g", and the style, or NIL *)
  linkcolor*, linkborder*, ulinkcolor*, ulinkborder*,
    linkborderstyle*, ulinkborderstyle*: S.String;
  (* x X PDFMark's, as the pdfmark has them, or NIL *)
  author*, title*, subject*, keywords*: S.String;
  bookmarks*: Bookmarks;
  nbookmarks*: INTEGER;
  floatLimit: LONGREAL;  (* FLT_MAX and half its last place *)
  (* the characters warned of as in no font, as "font name" *)
  missing: Missing;

(* The writer's methods *)

(* The commands of an input begin: what comes before its first page
   goes nowhere *)
PROCEDURE (w: Writer) Start*; BEGIN HALT(109) END Start;
(* c, character c, at hpos: put1 *)
PROCEDURE (w: Writer) Char*(c: INTEGER); BEGIN HALT(109) END Char;
(* C, the character called name: put1s *)
PROCEDURE (w: Writer) CharName*(name-: ARRAY OF CHAR); BEGIN HALT(109) END CharName;
(* N, the character with code n in the font *)
PROCEDURE (w: Writer) Number*(n: INTEGER); BEGIN HALT(109) END Number;
(* D, a drawing function *)
PROCEDURE (w: Writer) Draw*(VAR c: D.Command); BEGIN HALT(109) END Draw;
(* s, size n, DESC's from 1, or FractSize and f: setsize *)
PROCEDURE (w: Writer) Size*(n: INTEGER; f: REAL); BEGIN HALT(109) END Size;
(* f, the font at the position s names: setfont(t_font(s)) *)
PROCEDURE (w: Writer) Font*(s-: ARRAY OF CHAR); BEGIN HALT(109) END Font;
(* p, the end of the page and the start of page pg, or the end of the
   last if pg is -1: t_page *)
PROCEDURE (w: Writer) Page*(pg: INTEGER); BEGIN HALT(109) END Page;
(* x init: t_init *)
PROCEDURE (w: Writer) Init*; BEGIN HALT(109) END Init;
(* x trailer, and the end of an input: the text is ended *)
PROCEDURE (w: Writer) Trailer*; BEGIN HALT(109) END Trailer;
(* x Height, n, or FractSize and f: t_charht *)
PROCEDURE (w: Writer) Height*(n: INTEGER; f: REAL); BEGIN HALT(109) END Height;
(* x Slant: t_slant *)
PROCEDURE (w: Writer) Slant*(n: INTEGER); BEGIN HALT(109) END Slant;
(* x X Track: t_track *)
PROCEDURE (w: Writer) Track*(text-: ARRAY OF CHAR); BEGIN HALT(109) END Track;
(* x X Sync: the printer's state set again *)
PROCEDURE (w: Writer) Sync*; BEGIN HALT(109) END Sync;
(* x X PSSetup, PostScript for the setup *)
PROCEDURE (w: Writer) PSSetup*(text-: ARRAY OF CHAR); BEGIN HALT(109) END PSSetup;
(* x X PS or PostScript, PostScript for the page *)
PROCEDURE (w: Writer) PostScript*(text-: ARRAY OF CHAR); BEGIN HALT(109) END PostScript;
(* x X SupplyFont *)
PROCEDURE (w: Writer) SupplyFont*(text-: ARRAY OF CHAR); BEGIN HALT(109) END SupplyFont;
(* x X BeginPath, or BeginObject if object *)
PROCEDURE (w: Writer) BeginPath*(text-: ARRAY OF CHAR; object: BOOLEAN);
BEGIN HALT(109) END BeginPath;
(* x X DrawPath, or EndObject if object *)
PROCEDURE (w: Writer) DrawPath*(text-: ARRAY OF CHAR; object: BOOLEAN);
BEGIN HALT(109) END DrawPath;
(* x X NewBaseline *)
PROCEDURE (w: Writer) NewBaseline*(text-: ARRAY OF CHAR); BEGIN HALT(109) END NewBaseline;
(* x X DrawText *)
PROCEDURE (w: Writer) DrawText*(text-: ARRAY OF CHAR); BEGIN HALT(109) END DrawText;
(* x X SetText *)
PROCEDURE (w: Writer) SetText*(text-: ARRAY OF CHAR); BEGIN HALT(109) END SetText;
(* x X SetColor *)
PROCEDURE (w: Writer) SetColor*(text-: ARRAY OF CHAR); BEGIN HALT(109) END SetColor;
(* x X PDFMark *)
PROCEDURE (w: Writer) PdfMark*(text-: ARRAY OF CHAR); BEGIN HALT(109) END PdfMark;
(* x X Anchor *)
PROCEDURE (w: Writer) Anchor*(text-: ARRAY OF CHAR); BEGIN HALT(109) END Anchor;
(* x X Link *)
PROCEDURE (w: Writer) Link*(text-: ARRAY OF CHAR); BEGIN HALT(109) END Link;
(* x X ULink *)
PROCEDURE (w: Writer) ULink*(text-: ARRAY OF CHAR); BEGIN HALT(109) END ULink;
(* gropdf's x X pdf: (Phase 17.15) *)
PROCEDURE (w: Writer) Gropdf*(text-: ARRAY OF CHAR); BEGIN HALT(109) END Gropdf;
(* x X PI or PictureInclusion *)
PROCEDURE (w: Writer) Picture*(text-: ARRAY OF CHAR); BEGIN HALT(109) END Picture;
(* x X InlinePicture *)
PROCEDURE (w: Writer) InlinePicture*(VAR c: D.Command); BEGIN HALT(109) END InlinePicture;

(* Ends a message begun with RoffDiag.Begin, as error() does: the line
   and the page, if there are any; then stops, if fatal, unless -I *)
PROCEDURE Fail*(fatal: BOOLEAN);
BEGIN
  IF lineno > 0 THEN
    RoffDiag.String(" (line "); RoffDiag.Int(lineno); RoffDiag.Char(")")
  END;
  IF printed > 0 THEN
    RoffDiag.String(" (page "); RoffDiag.Int(printed); RoffDiag.Char(")")
  END;
  RoffDiag.Ln; RoffDiag.End;
  IF fatal & ~ignore THEN RoffDiag.Exit(1) END
END Fail;

(* A fatal error, msg and then arg *)
PROCEDURE Fatal*(msg-, arg-: ARRAY OF CHAR);
BEGIN
  RoffDiag.Begin; RoffDiag.String(msg); RoffDiag.String(arg); Fail(TRUE)
END Fatal;

(* The character name, in no font dpost or dpdf has: warned of, with
   the font set, once for each name in each font (the user's #1b, 2026-12-18), where the
   C leaves it out without a word *)
PROCEDURE NoFont*(name-: ARRAY OF CHAR);
  VAR key, fn: S.String; m: Missing;
BEGIN
  fn := NIL;
  IF (font >= 0) & (font < LEN(F.mounts)) THEN fn := F.mounts[font].name END;
  IF fn = NIL THEN fn := S.New("") END;
  key := S.Concat3(fn^, " ", name);
  m := missing;
  WHILE (m # NIL) & ~S.Equal(m.key^, key^) DO m := m.next END;
  IF m = NIL THEN
    NEW(m); m.key := key; m.next := missing; missing := m;
    RoffDiag.Begin; RoffDiag.String("character "); RoffDiag.String(name);
    RoffDiag.String(" is in no font");
    IF fn^ # "" THEN RoffDiag.String(" (font "); RoffDiag.String(fn^); RoffDiag.Char(")") END;
    RoffDiag.String(": left out"); Fail(FALSE)
  END
END NoFont;

(* Warns, at the end, of -M's marks with no x X TrimAt to draw them
   about, which the C passes over without a word (the user's #4b,
   Phase 17.11) *)
PROCEDURE MarksUnplaced*;
BEGIN
  IF (marks # {}) & ~(Set IN trimat.flag) THEN
    RoffDiag.Begin;
    RoffDiag.String("-M given but no TrimAt, so no marks are drawn");
    RoffDiag.Ln; RoffDiag.End
  END
END MarksUnplaced;

(* The character of code c, as put1 has it, in no font: NoFont *)
PROCEDURE NoFontCode*(c: INTEGER);
  VAR d: RoffDev.Device; s: ARRAY 5 OF CHAR;
BEGIN
  d := F.dev;
  IF (c >= 128) & (d # NIL) & (c - 128 < d.nnames) THEN NoFont(d.names[c - 128]^)
  ELSIF (c > 32) & (c < 127) THEN s[0] := CHR(c); s[1] := 0X; NoFont(s)
  ELSE
    s[0] := "\"; s[1] := CHR(ORD("0") + c DIV 64 MOD 8);
    s[2] := CHR(ORD("0") + c DIV 8 MOD 8); s[3] := CHR(ORD("0") + c MOD 8);
    s[4] := 0X; NoFont(s)
  END
END NoFontCode;

(* The int that a double x becomes in C, for the x dpost has *)
PROCEDURE Trunc*(x: LONGREAL): INTEGER;
BEGIN
  IF x >= MAX(INTEGER) THEN RETURN MAX(INTEGER)
  ELSIF x <= MIN(INTEGER) THEN RETURN MIN(INTEGER)
  ELSIF x >= 0 THEN RETURN SHORT(ENTIER(x))
  ELSE RETURN -SHORT(ENTIER(-x))
  END
END Trunc;

(* atof's value of s, for -S: blanks, a sign, digits with a point, and
   an exponent; 0 if there is no number. The C library's hexadecimal
   numbers, infinities and NaNs are not read. *)
PROCEDURE Atof*(s-: ARRAY OF CHAR): LONGREAL;
  VAR i: LONGINT; x, scale: LONGREAL; neg, eneg, digits: BOOLEAN;
    e, j: INTEGER;
BEGIN
  i := 0; x := 0; digits := FALSE;
  WHILE S.IsSpace(s[i]) DO INC(i) END;
  neg := s[i] = "-";
  IF (s[i] = "-") OR (s[i] = "+") THEN INC(i) END;
  WHILE (s[i] >= "0") & (s[i] <= "9") DO
    x := x * 10 + (ORD(s[i]) - ORD("0")); INC(i); digits := TRUE
  END;
  IF s[i] = "." THEN
    INC(i); scale := 1;
    WHILE (s[i] >= "0") & (s[i] <= "9") DO
      scale := scale / 10; x := x + (ORD(s[i]) - ORD("0")) * scale;
      INC(i); digits := TRUE
    END
  END;
  IF digits & ((s[i] = "e") OR (s[i] = "E")) THEN
    j := 1; eneg := FALSE;
    IF (s[i + 1] = "-") OR (s[i + 1] = "+") THEN
      eneg := s[i + 1] = "-"; j := 2
    END;
    IF (s[i + j] >= "0") & (s[i + j] <= "9") THEN
      i := i + j; e := 0;
      WHILE (s[i] >= "0") & (s[i] <= "9") DO
        IF e < 1000 THEN e := e * 10 + ORD(s[i]) - ORD("0") END;
        INC(i)
      END;
      WHILE e > 0 DO
        IF eneg THEN x := x / 10 ELSE x := x * 10 END;
        DEC(e)
      END
    END
  END;
  IF neg THEN x := -x END;
  RETURN x
END Atof;

(* Whether s begins with word: global.h's prefix(s, word) *)
PROCEDURE Prefix*(s-, word-: ARRAY OF CHAR): BOOLEAN;
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (word[i] # 0X) & (s[i] = word[i]) DO INC(i) END;
  RETURN word[i] = 0X
END Prefix;

(* TRUE if w is a beginning of name, at least one letter long *)
PROCEDURE Abbrev(w-, name-: ARRAY OF CHAR): BOOLEAN;
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (w[i] # 0X) & (w[i] = name[i]) DO INC(i) END;
  RETURN (i > 0) & (w[i] = 0X)
END Abbrev;

(* -M's marks, separated by ":", each a mark's name or a beginning of
   it, added to marks: setmarks. The C takes a word that begins with a
   whole name ("cutmarksxyz") and refuses a shorter one ("cut"), where
   its man page offers "-Mcut:reg"; poroff takes the beginnings, a
   beginning two names share ("c") refused as ambiguous, and nothing
   more (the user's #2a, Phase 17.11). *)
PROCEDURE SetMarks*(s-: ARRAY OF CHAR);
  VAR i, j, n: LONGINT; w: S.String; m: SET;
BEGIN
  i := 0;
  LOOP
    j := i;
    WHILE (s[j] # 0X) & (s[j] # ":") DO INC(j) END;
    w := S.Sub(s, i, j - i);
    n := 0; m := {};
    IF Abbrev(w^, "cutmarks") THEN INC(n); m := {MarkCut} END;
    IF Abbrev(w^, "registrationmarks") THEN INC(n); m := {MarkReg} END;
    IF Abbrev(w^, "startargets") THEN INC(n); m := {MarkStar} END;
    IF Abbrev(w^, "colorbars") THEN INC(n); m := {MarkCol} END;
    IF Abbrev(w^, "all") THEN INC(n); m := {MarkCut .. MarkCol} END;
    IF n = 1 THEN marks := marks + m
    ELSIF n > 1 THEN Fatal("ambiguous mark: -M ", w^)
    ELSE Fatal("unknown mark: -M ", w^)
    END;
    IF s[j] = 0X THEN EXIT END;
    i := j + 1
  END
END SetMarks;

(* The device, which is the C's devname if realdev points to it *)
PROCEDURE RealDev*(): S.String;
BEGIN
  IF realIsDev THEN RETURN devname ELSE RETURN realdev END
END RealDev;

(* s, cut to fit devname[] *)
PROCEDURE DevName*(s-: ARRAY OF CHAR): S.String;
BEGIN
  IF S.Length(s) >= DevSize THEN RETURN S.Sub(s, 0, DevSize - 1)
  ELSE RETURN S.New(s)
  END
END DevName;

(* The number at s[i], read on past it, or err if s[i] isn't a digit:
   str_convert. It wraps as the C's int does. *)
PROCEDURE StrConvert(s-: ARRAY OF CHAR; VAR i: LONGINT; err: INTEGER): INTEGER;
  VAR v: HUGEINT;
BEGIN
  IF (s[i] < "0") OR (s[i] > "9") THEN RETURN err END;
  v := 0;
  WHILE (s[i] >= "0") & (s[i] <= "9") DO
    v := (v * 10 + ORD(s[i]) - ORD("0")) MOD 100000000H;
    INC(i)
  END;
  IF v >= 80000000H THEN v := v - 100000000H END;
  RETURN SHORT(v)
END StrConvert;

PROCEDURE AddRange(start, stop: INTEGER);
  VAR b: Pairs; k: INTEGER;
BEGIN
  IF nolist + 2 > LEN(olist^) THEN
    NEW(b, 2 * LEN(olist^));
    FOR k := 0 TO nolist - 1 DO b[k] := olist[k] END;
    olist := b
  END;
  olist[nolist] := start; olist[nolist + 1] := stop; INC(nolist, 2)
END AddRange;

(* -o's list of pages, "1,3-5,7-": out_list *)
PROCEDURE OutList*(s-: ARRAY OF CHAR);
  VAR i: LONGINT; start, stop: INTEGER;
BEGIN
  i := 0;
  WHILE s[i] # 0X DO
    start := StrConvert(s, i, 0); stop := start;
    IF s[i] = "-" THEN INC(i); stop := StrConvert(s, i, 9999) END;
    IF start > stop THEN
      RoffDiag.Begin; RoffDiag.String("illegal range ");
      RoffDiag.Int(start); RoffDiag.Char("-"); RoffDiag.Int(stop);
      Fail(TRUE)
    END;
    AddRange(start, stop);
    IF s[i] # 0X THEN INC(i) END
  END
END OutList;

(* Whether page n is to be written: in_olist; every page, with no -o *)
PROCEDURE InOlist*(n: INTEGER): BOOLEAN;
  VAR i: INTEGER;
BEGIN
  IF nolist = 0 THEN RETURN TRUE END;
  i := 0;
  WHILE i < nolist DO
    IF (n >= olist[i]) & (n <= olist[i + 1]) THEN RETURN TRUE END;
    INC(i, 2)
  END;
  RETURN FALSE
END InOlist;

(* The sum of two C ints, wrapped as the C's is in practice *)
PROCEDURE Sum*(a, b: INTEGER): INTEGER;
  VAR v: LONGINT;
BEGIN
  v := (LONG(a) + b) MOD 100000000H;
  IF v >= 80000000H THEN v := v - 100000000H END;
  RETURN SHORT(v)
END Sum;

(* sscanf's "%d %d ...": the first n ints of text in v, and how many
   there were before one that isn't *)
PROCEDURE ScanInts(text-: ARRAY OF CHAR; VAR v: ARRAY OF INTEGER): INTEGER;
  VAR i, j: LONGINT; k: INTEGER;
BEGIN
  i := 0; k := 0;
  WHILE k < LEN(v) DO
    j := i; v[k] := S.Strtol(text, i);
    IF i = j THEN RETURN k END;
    INC(k)
  END;
  RETURN k
END ScanInts;

(* A warning if box b, set before, is set to something else: boxcmp *)
PROCEDURE BoxCmp(name-: ARRAY OF CHAR; VAR b: Box; v-: ARRAY OF INTEGER);
BEGIN
  IF (Set IN b.flag) & ((v[0] # b.val[0]) OR (v[1] # b.val[1])
      OR (v[2] # b.val[2]) OR (v[3] # b.val[3])) THEN
    RoffDiag.Begin; RoffDiag.String(name);
    RoffDiag.String(" has changed, using new values"); Fail(FALSE)
  END
END BoxCmp;

(* x X PaperSize: the width and height, and whether to set the media:
   t_papersize *)
PROCEDURE TPaperSize(text-: ARRAY OF CHAR);
  VAR v: ARRAY 3 OF INTEGER; b: ARRAY 4 OF INTEGER;
BEGIN
  v[2] := 0;
  IF ScanInts(text, v) < 2 THEN RETURN END;
  b[0] := 0; b[1] := 0; b[2] := v[0]; b[3] := v[1];
  BoxCmp("Media size", mediasize, b);
  mediasize.val[2] := v[0]; mediasize.val[3] := v[1];
  INCL(mediasize.flag, Set);
  IF v[2] # 0 THEN INCL(mediasize.flag, Media) END
END TPaperSize;

(* m := op × m, as PostScript's concat does *)
PROCEDURE Concat*(VAR m: Matrix; a, b, c, d, e, f: LONGREAL);
  VAR t: Matrix;
BEGIN
  t[0] := a * m[0] + b * m[2]; t[1] := a * m[1] + b * m[3];
  t[2] := c * m[0] + d * m[2]; t[3] := c * m[1] + d * m[3];
  t[4] := e * m[0] + f * m[2] + m[4]; t[5] := e * m[1] + f * m[3] + m[5];
  m := t
END Concat;

(* The page's box: dpost.ps's pagebbox *)
PROCEDURE PageBox*(VAR urx, ury: LONGREAL);
BEGIN
  IF mediasize.flag # {} THEN
    urx := mediasize.val[2] * 72.0D0 / res; ury := mediasize.val[3] * 72.0D0 / res
  ELSE urx := 612; ury := 792
  END
END PageBox;

(* The transformation dpost.ps's setup makes, from troff's units to the
   page's: pagedimensions and setup, moved here from dpdf for dpost's
   views (the user's #3a, Phase 17.10) *)
PROCEDURE PageMatrix*(VAR m: Matrix);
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
  IF res > 0 THEN s := 72.0D0 / res ELSE s := 1 END;
  Concat(m, s, 0, 0, s, 0, 0)
END PageMatrix;

(* (x, y) moved by m *)
PROCEDURE Apply*(VAR m: Matrix; x, y: LONGREAL; VAR px, py: LONGREAL);
BEGIN
  px := m[0] * x + m[2] * y + m[4]; py := m[1] * x + m[3] * y + m[5]
END Apply;

(* The page's length in points: the paper's, or 792. The C works it
   out at x X PaperSize, with the resolution then, which is 0 (and the
   length inf) if no x res has come yet; poroff works it out when it is
   needed (#1b). *)
PROCEDURE PageLength*(): LONGREAL;
BEGIN
  IF Set IN mediasize.flag THEN RETURN mediasize.val[3] * 72.0D0 / res
  ELSE RETURN 792
  END
END PageLength;

(* x X TrimAt, BleedAt or CropAt, the box called name: t_cutat *)
PROCEDURE TCutAt(name-: ARRAY OF CHAR; VAR b: Box; text-: ARRAY OF CHAR);
  VAR v: ARRAY 4 OF INTEGER; i: INTEGER;
BEGIN
  IF ScanInts(text, v) < 4 THEN RETURN END;
  BoxCmp(name, b, v);
  FOR i := 0 TO 3 DO b.val[i] := v[i] END;
  INCL(b.flag, Set)
END TCutAt;

(* s[len] := ch, then a 0X, s growing as it needs to *)
PROCEDURE Put*(VAR s: S.String; VAR len: LONGINT; ch: CHAR);
  VAR t: S.String; i: LONGINT;
BEGIN
  IF s = NIL THEN NEW(s, 64)
  ELSIF len + 2 > LEN(s^) THEN
    NEW(t, 2 * LEN(s^));
    FOR i := 0 TO len - 1 DO t[i] := s[i] END;
    s := t
  END;
  s[len] := ch; INC(len); s[len] := 0X
END Put;

(* A link's box, four numbers with commas, and the blank after them,
   in v and text[i]: TRUE if they are there, as t_link and t_ulink
   read them *)
PROCEDURE LinkBox*(text-: ARRAY OF CHAR; VAR v: ARRAY OF INTEGER;
  VAR i: LONGINT): BOOLEAN;
  VAR k: INTEGER;
BEGIN
  i := 0; v[0] := S.Strtol(text, i);
  FOR k := 1 TO 3 DO
    IF text[i] = 0X THEN RETURN FALSE END;
    WHILE text[i] = "," DO INC(i) END;
    v[k] := S.Strtol(text, i)
  END;
  WHILE (text[i] # 0X) & (text[i] # " ") DO INC(i) END;
  RETURN text[i] = " "
END LinkBox;

(* The PDF marks: the document's information, bookmarks and the names
   of anchors and links, which dpost and dpdf share (Phase 16.4,
   chunk 5, #1a) *)

(* Neg(n): -n, wrapped as the C's is in practice *)
PROCEDURE Neg*(n: INTEGER): INTEGER;
BEGIN
  IF n = MIN(INTEGER) THEN RETURN n ELSE RETURN -n END
END Neg;

(* glibc's mbtowc in a UTF-8 locale for s[i ..], as mbs2pdf calls it,
   with MB_CUR_MAX bytes: the character in wc, and its length; 0 if the
   bytes there are not one. As glibc has it, a character is 1 to 6
   bytes, up to 7FFFFFFFH, and an overlong form or a surrogate is not
   one; a 0X, which ends s, is never part of one. *)
PROCEDURE Mbtowc(s-: ARRAY OF CHAR; i: LONGINT; VAR wc: LONGINT): INTEGER;
  VAR b, n, k: INTEGER; min: LONGINT;
BEGIN
  b := ORD(s[i]);
  IF b < 80H THEN wc := b; RETURN 1
  ELSIF b < 0C0H THEN RETURN 0
  ELSIF b < 0E0H THEN n := 2; wc := b - 0C0H; min := 80H
  ELSIF b < 0F0H THEN n := 3; wc := b - 0E0H; min := 800H
  ELSIF b < 0F8H THEN n := 4; wc := b - 0F0H; min := 10000H
  ELSIF b < 0FCH THEN n := 5; wc := b - 0F8H; min := 200000H
  ELSIF b < 0FEH THEN n := 6; wc := b - 0FCH; min := 4000000H
  ELSE RETURN 0
  END;
  FOR k := 1 TO n - 1 DO
    b := ORD(s[i + k]);
    IF (b < 80H) OR (b >= 0C0H) THEN RETURN 0 END;
    wc := wc * 64 + b - 80H
  END;
  IF (wc < min) OR (wc >= 0D800H) & (wc <= 0DFFFH) THEN RETURN 0 END;
  RETURN n
END Mbtowc;

(* s[i ..] as a pdfmark's string: if it is all printable ASCII, in
   parentheses, with "(", ")" and "\" escaped, broken with "\" and a
   newline after each 60 bytes or so; else in UTF-16, in hexadecimal
   from a byte order mark, with a newline after each 60 digits or so,
   its characters decoded from UTF-8 (decision 3). A byte that does not
   begin a character is passed over after a message, and a character
   beyond the BMP after another: mbs2pdf *)
PROCEDURE Mbs2Pdf*(s-: ARRAY OF CHAR; i: LONGINT): S.String;
  CONST Hex = "0123456789ABCDEF";
  VAR t: S.String; j, len, wc: LONGINT; c, n, k: INTEGER;
BEGIN
  j := i;
  WHILE (s[j] >= " ") & (s[j] < 80X) DO INC(j) END;
  t := NIL; len := 0;
  IF s[j] = 0X THEN
    Put(t, len, "("); c := 1;
    WHILE s[i] # 0X DO
      IF (s[i] = "(") OR (s[i] = ")") OR (s[i] = "\") THEN
        Put(t, len, "\"); INC(c)
      END;
      Put(t, len, s[i]); INC(c); INC(i);
      IF c >= 60 THEN Put(t, len, "\"); Put(t, len, 0AX); c := 0 END
    END;
    Put(t, len, ")")
  ELSE
    Put(t, len, "<"); Put(t, len, "F"); Put(t, len, "E"); Put(t, len, "F");
    Put(t, len, "F"); c := 5;
    WHILE s[i] # 0X DO
      n := Mbtowc(s, i, wc);
      IF n = 0 THEN
        RoffDiag.Begin; RoffDiag.String("illegal byte sequence ");
        RoffDiag.Int(ORD(s[i])); RoffDiag.String(" in PDFMark operand");
        Fail(FALSE);
        INC(i)
      ELSE
        INC(i, n);
        IF wc > 0FFFFH THEN
          RoffDiag.Begin;
          RoffDiag.String("only BMP values allowed for PDFMark"); Fail(FALSE)
        ELSE
          FOR k := 3 TO 0 BY -1 DO
            Put(t, len, Hex[SHORT(wc DIV ASH(1, 4 * k) MOD 16)])
          END;
          INC(c, 4);
          IF c >= 60 THEN Put(t, len, 0AX); c := 0 END
        END
      END
    END;
    Put(t, len, ">")
  END;
  RETURN t
END Mbs2Pdf;

(* x X PDFMark: the document's Author, Title, Subject or Keywords, or a
   Bookmark or BookmarkClosed with its level and title, kept: t_pdfmark.
   TRUE if a bookmark was added, its destination for the writer to make.
   The C reads past the end of text if the attribute's name ends it,
   with no newline (decision 11); poroff takes its value as "". *)
PROCEDURE PdfMark*(text-: ARRAY OF CHAR): BOOLEAN;
  VAR i, j, k: LONGINT; name, value: S.String; n: INTEGER;
    b: Bookmarks;
BEGIN
  i := 0;
  WHILE S.IsSpace(text[i]) DO INC(i) END;
  j := i;
  WHILE (text[j] # 0X) & ~S.IsSpace(text[j]) DO INC(j) END;
  name := S.Sub(text, i, j - i);
  IF text[j] # 0X THEN
    INC(j);
    WHILE S.IsSpace(text[j]) DO INC(j) END
  END;
  k := j;
  WHILE (text[k] # 0X) & (text[k] # 0AX) DO INC(k) END;
  value := S.Sub(text, j, k - j);
  IF S.Equal(name^, "Author") THEN author := Mbs2Pdf(value^, 0)
  ELSIF S.Equal(name^, "Title") THEN title := Mbs2Pdf(value^, 0)
  ELSIF S.Equal(name^, "Subject") THEN subject := Mbs2Pdf(value^, 0)
  ELSIF S.Equal(name^, "Keywords") THEN keywords := Mbs2Pdf(value^, 0)
  ELSIF S.Equal(name^, "Bookmark") OR S.Equal(name^, "BookmarkClosed") THEN
    i := 0; n := S.Strtol(value^, i);
    WHILE S.IsSpace(value[i]) DO INC(i) END;
    IF (n < 0) OR (n > MaxBookmarkLevel) THEN
      RoffDiag.Begin; RoffDiag.String("invalid PDFMark Bookmark level ");
      RoffDiag.Int(n); RoffDiag.String(", maximum is ");
      RoffDiag.Int(MaxBookmarkLevel); Fail(FALSE);
      RETURN FALSE
    END;
    IF nbookmarks = LEN(bookmarks^) THEN
      NEW(b, 2 * nbookmarks);
      FOR k := 0 TO nbookmarks - 1 DO b[k] := bookmarks[k] END;
      bookmarks := b
    END;
    bookmarks[nbookmarks].level := n;
    bookmarks[nbookmarks].Title := Mbs2Pdf(value^, i);
    bookmarks[nbookmarks].title := S.Sub(value^, i, LEN(value^));
    bookmarks[nbookmarks].count := 0; bookmarks[nbookmarks].parent := -1;
    bookmarks[nbookmarks].closed := S.Equal(name^, "BookmarkClosed");
    INC(nbookmarks);
    RETURN TRUE
  ELSE
    RoffDiag.Begin; RoffDiag.String("unknown PDFMark attribute ");
    RoffDiag.String(name^); Fail(FALSE)
  END;
  RETURN FALSE
END PdfMark;

(* Each bookmark's count, of the bookmarks directly under it, and its
   parent, from the levels; a bookmark with no parent at the level above
   is moved up to the first that has one: orderbookmarks *)
PROCEDURE OrderBookmarks*;
  VAR counts, refs: ARRAY MaxBookmarkLevel + 1 OF INTEGER;
    i, j, k, t, lvl: INTEGER;
BEGIN
  FOR i := 0 TO MaxBookmarkLevel DO counts[i] := 0; refs[i] := -1 END;
  lvl := 0;
  FOR i := 0 TO nbookmarks DO
    IF i < nbookmarks THEN k := bookmarks[i].level ELSE k := 0 END;
    IF (i = nbookmarks) OR (k <= lvl) THEN
      FOR j := k + 1 TO MaxBookmarkLevel DO
        t := j - 1;
        IF refs[t] >= 0 THEN
          INC(bookmarks[refs[t]].count, counts[j]); refs[t] := -1
        END;
        counts[j] := 0
      END
    END;
    IF (k > 0) & (refs[k - 1] < 0) THEN
      WHILE (k > 0) & (refs[k - 1] < 0) DO DEC(k) END;
      RoffDiag.Begin; RoffDiag.String('PDFMark Bookmark "');
      RoffDiag.String(bookmarks[i].title^); RoffDiag.String('" at level ');
      RoffDiag.Int(bookmarks[i].level);
      RoffDiag.String(" has no direct parent, using level ");
      RoffDiag.Int(k); Fail(FALSE)
    END;
    IF i < nbookmarks THEN
      IF k > 0 THEN bookmarks[i].parent := refs[k - 1]
      ELSE bookmarks[i].parent := -1
      END
    END;
    INC(counts[k]); refs[k] := i; lvl := k
  END
END OrderBookmarks;

(* An anchor's or link's name, text[i ..] to a newline, as part of a
   PostScript name: a letter or digit as it is, and any other byte as
   "$" and its code in two hexadecimal digits: pref, which pads a code
   below 10H with a blank, so ending the name (#2b) *)
PROCEDURE Pref*(text-: ARRAY OF CHAR; i: LONGINT): S.String;
  CONST Hex = "0123456789abcdef";
  VAR ch: CHAR; t: S.String; len: LONGINT;
BEGIN
  NEW(t, 64); t[0] := 0X; len := 0;
  WHILE (text[i] # 0X) & (text[i] # 0AX) DO
    ch := text[i];
    IF (ch >= "0") & (ch <= "9") OR (ch >= "a") & (ch <= "z")
        OR (ch >= "A") & (ch <= "Z") THEN
      Put(t, len, ch)
    ELSE
      Put(t, len, "$");
      Put(t, len, Hex[ORD(ch) DIV 16]); Put(t, len, Hex[ORD(ch) MOD 16])
    END;
    INC(i)
  END;
  RETURN t
END Pref;

(* x X Anchor: a destination's place down the page, in v, and its name
   from text[i]: TRUE if the name is there, as t_anchor reads them.
   troff writes "x X Anchor v,h name". *)
PROCEDURE AnchorPlace*(text-: ARRAY OF CHAR; VAR v: INTEGER;
  VAR i: LONGINT): BOOLEAN;
BEGIN
  i := 0; v := S.Strtol(text, i);
  WHILE (text[i] # 0X) & (text[i] # " ") DO INC(i) END;
  IF text[i] = " " THEN INC(i); RETURN TRUE ELSE RETURN FALSE END
END AnchorPlace;

(* x, a double, as the float it is cut to in C: rounded to the nearest,
   or inf beyond the largest float and half its last place *)
PROCEDURE Float*(x: LONGREAL): LONGREAL;
  VAR r: REAL;
BEGIN
  IF (x # x) OR (ABS(x) < floatLimit) THEN r := SHORT(x); RETURN r
  ELSIF x > 0 THEN RETURN MAX(LONGREAL) * 2
  ELSE RETURN -MAX(LONGREAL) * 2
  END
END Float;

(* x X SetLinkColor, SetULinkColor, SetLinkBorder or SetULinkBorder:
   three numbers, read as floats and written with %g: t_linkcolor and
   the rest *)
PROCEDURE Three*(text-: ARRAY OF CHAR): S.String;
  VAR s: S.String; t: ARRAY 32 OF CHAR; i, len, m: LONGINT; k: INTEGER;
BEGIN
  s := NIL; len := 0; i := 0;
  FOR k := 0 TO 2 DO
    IF k > 0 THEN Put(s, len, " ") END;
    Reals.G(Float(Reals.Strtod(text, i)), t);
    m := 0;
    WHILE t[m] # 0X DO Put(s, len, t[m]); INC(m) END
  END;
  RETURN s
END Three;

(* x X SetBorderStyle or SetUBorderStyle: text to a newline, written
   in a link's /BS: t_linkborderstyle *)
PROCEDURE BorderStyle*(text-: ARRAY OF CHAR): S.String;
  VAR k: LONGINT;
BEGIN
  k := 0;
  WHILE (text[k] # 0X) & (text[k] # 0AX) DO INC(k) END;
  RETURN S.Sub(text, 0, k)
END BorderStyle;

(* The size of n points, as DESC's size it is, or the next larger, from
   1: t_size *)
PROCEDURE TSize*(n: INTEGER): INTEGER;
  VAR i: INTEGER;
BEGIN
  IF (pstab = NIL) OR (n <= pstab[0]) THEN RETURN 1  (* before x init: decision 11 *)
  ELSIF n >= pstab[nsizes - 1] THEN RETURN nsizes
  END;
  i := 0;
  WHILE n > pstab[i] DO INC(i) END;
  RETURN i + 1
END TSize;


(* x: devcntrl *)
PROCEDURE DevCntrl(VAR c: D.Command);
BEGIN
  CASE c.sub OF
  | "i": writer.Init
  | "T":
    devname := c.arg; F.devname := devname;
    F.ReadDevMap(RealDev());
    IF (F.dev # NIL) & F.dev.afmfonts OR (devname[0] = "p") & (devname[1] = "s")
    THEN
      realIsDev := TRUE
    ELSIF ~realIsDev THEN
      devname := DevName(realdev^)
    END;
    F.devname := devname
  | "t": writer.Trailer
  | "r": res := c.n
  | "f":
    IF c.arg # NIL THEN F.Load(c.n, F.MapDevFont(c.arg), c.file, FALSE, c.flag) END
  | "H":
    IF c.n # FractSize THEN writer.Height(c.n, 0)
    ELSE writer.Height(FractSize, c.f)
    END
  | "S": writer.Slant(c.n)
  | "X":
    IF S.Equal(c.arg^, "Track") THEN writer.Track(c.text^)
    ELSIF S.Equal(c.arg^, "HorScale") THEN horscale := SHORT(Atof(c.text^))
    ELSIF S.Equal(c.arg^, "Sync") THEN writer.Sync
    ELSIF S.Equal(c.arg^, "PSSetup") THEN writer.PSSetup(c.text^)
    ELSIF S.Equal(c.arg^, "SupplyFont") THEN writer.SupplyFont(c.text^)
    ELSIF S.Equal(c.arg^, "PaperSize") THEN TPaperSize(c.text^)
    ELSIF S.Equal(c.arg^, "TrimAt") THEN TCutAt("Trim size", trimat, c.text^)
    ELSIF S.Equal(c.arg^, "BleedAt") THEN TCutAt("Bleed size", bleedat, c.text^)
    ELSIF S.Equal(c.arg^, "CropAt") THEN TCutAt("Crop size", cropat, c.text^)
    ELSIF S.Equal(c.arg^, "BeginPath") THEN writer.BeginPath(c.text^, FALSE)
    ELSIF S.Equal(c.arg^, "DrawPath") THEN writer.DrawPath(c.text^, FALSE)
    ELSIF S.Equal(c.arg^, "BeginObject") THEN writer.BeginPath(c.text^, TRUE)
    ELSIF S.Equal(c.arg^, "EndObject") THEN writer.DrawPath(c.text^, TRUE)
    ELSIF S.Equal(c.arg^, "NewBaseline") THEN writer.NewBaseline(c.text^)
    ELSIF S.Equal(c.arg^, "DrawText") THEN writer.DrawText(c.text^)
    ELSIF S.Equal(c.arg^, "SetText") THEN writer.SetText(c.text^)
    ELSIF S.Equal(c.arg^, "SetColor") THEN writer.SetColor(c.text^)
    ELSIF S.Equal(c.arg^, "PDFMark") THEN writer.PdfMark(c.text^)
    ELSIF S.Equal(c.arg^, "LC_CTYPE") THEN
      (* UTF-8 whatever the locale (decision 3) *)
    ELSIF S.Equal(c.arg^, "Anchor") THEN writer.Anchor(c.text^)
    ELSIF S.Equal(c.arg^, "Link") THEN writer.Link(c.text^)
    ELSIF S.Equal(c.arg^, "SetLinkColor") THEN linkcolor := Three(c.text^)
    ELSIF S.Equal(c.arg^, "SetLinkBorder") THEN
      linkborder := Three(c.text^); linkborderstyle := NIL
    ELSIF S.Equal(c.arg^, "SetBorderStyle") THEN
      linkborderstyle := BorderStyle(c.text^)
    ELSIF S.Equal(c.arg^, "SetUBorderStyle") THEN
      ulinkborderstyle := BorderStyle(c.text^)
    ELSIF S.Equal(c.arg^, "ULink") THEN writer.ULink(c.text^)
    ELSIF S.Equal(c.arg^, "pdf") THEN writer.Gropdf(c.text^)
    ELSIF S.Equal(c.arg^, "SetULinkColor") THEN ulinkcolor := Three(c.text^)
    ELSIF S.Equal(c.arg^, "SetULinkBorder") THEN
      ulinkborder := Three(c.text^); ulinkborderstyle := NIL
    ELSIF S.Equal(c.arg^, "PI") OR S.Equal(c.arg^, "PictureInclusion") THEN
      writer.Picture(c.text^)
    ELSIF S.Equal(c.arg^, "InlinePicture") THEN writer.InlinePicture(c)
    ELSIF S.Equal(c.arg^, "PS") OR S.Equal(c.arg^, "PostScript") THEN
      writer.PostScript(c.text^)
    END
  ELSE
    (* x pause and x stop do nothing *)
  END
END DevCntrl;

(* The commands of one input: conv *)
PROCEDURE Conv(r: RoffInput.Reader);
  VAR d: D.Reader; c: D.Command;
BEGIN
  writer.Start;
  d := D.New(r);
  LOOP
    D.Next(d, c);
    lineno := c.line;
    CASE c.op OF
    | D.End: EXIT
    | D.Error:
      (* with -I, the message is a warning and the character is passed
         over, as grops passes it over; the C writes the trailer there,
         in the middle of the pages, and goes on (Phase 6.2, #2b) *)
      RoffDiag.Begin; RoffDiag.String(c.msg^); Fail(TRUE)
    | "c":
      IF c.move THEN INC(hpos, c.n) END;
      writer.Char(ORD(c.ch))
    | "C": writer.CharName(c.name^)
    | "N": writer.Number(c.n)
    | "D": writer.Draw(c)
    | "s":
      IF c.n # FractSize THEN writer.Size(TSize(c.n), 0)
      ELSE writer.Size(FractSize, c.f)
      END
    | "f": writer.Font(c.name^)
    | "H": hpos := c.n
    | "h": INC(hpos, c.n)
    | "V": vpos := c.n
    | "v": INC(vpos, c.n)
    | "w": INC(wordspace)
    | "n": hpos := 0
    | "p": writer.Page(c.n)
    | "x": DevCntrl(c)
    END
  END;
  lineno := D.Line(d);
  writer.Page(-1);
  writer.Trailer
END Conv;

(* The input files, or standard input, as the operands p has: arguments *)
PROCEDURE Arguments*(p: Getopt.Parser);
  VAR i: INTEGER; a: S.String; r: RoffInput.Reader; err: UnixErrors.Error;
BEGIN
  IF p.count = 0 THEN
    Conv(RoffInput.OpenStdin("-"))
  ELSE
    FOR i := 0 TO p.count - 1 DO
      a := Getopt.Operand(p, i);
      IF S.Equal(a^, "-") THEN Conv(RoffInput.OpenStdin("-"))
      ELSIF RoffInput.Open(a^, r, err) THEN Conv(r); RoffInput.Close(r)
      ELSE Fatal("can't open ", a^)
      END
    END
  END
END Arguments;

PROCEDURE Init;
  VAR i: INTEGER;
BEGIN
  writer := NIL;
  realdev := S.New("post"); devname := S.New(""); realIsDev := FALSE;
  res := 0; printed := 0; ignore := FALSE; lineno := 0; missing := NIL;
  NEW(olist, 16); nolist := 0;
  font := 0; subfont := 0; size := 1; nsizes := 1; unitwidth := 0;
  fractsize := 0; horscale := 1; pstab := NIL;
  hpos := 0; vpos := 0; wordspace := 0;
  mediasize.flag := {}; mediasize.val[0] := 0; mediasize.val[1] := 0;
  trimat.flag := {}; bleedat.flag := {}; marks := {};
  landscape := FALSE; mag := 1; aspect := 1; xoff := 0; yoff := 0;
  cropat.flag := {};
  linkcolor := S.New("0 0 1"); linkborder := S.New("0 0 1");
  ulinkcolor := S.New("0 0 1"); ulinkborder := S.New("0 0 1");
  linkborderstyle := NIL; ulinkborderstyle := NIL;
  author := NIL; title := NIL; subject := NIL; keywords := NIL;
  NEW(bookmarks, 16); nbookmarks := 0;
  floatLimit := 33554431;  (* (2^25 - 1) * 2^103 *)
  FOR i := 1 TO 103 DO floatLimit := floatLimit * 2 END
END Init;

BEGIN
  Init
END DpostCore.
