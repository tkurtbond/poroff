MODULE DpostPicture;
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
 * Copyright 1993 Sun Microsystems, Inc.  All rights reserved.
 * Use is subject to license terms.
 *)
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "misc.c	1.6	05/06/08 SMI"	*)
(*	from OpenSolaris "pictures.c	1.7	05/06/08 SMI"	 SVr4.0 1.1		*)
(*	from OpenSolaris "ps_include.c	1.5	05/06/08 SMI"	 SVr4.0 1.3		*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)misc.c	1.14 (gritter) 12/25/06
 * Sccsid @(#)pictures.c	1.7 (gritter) 3/27/07
 * Sccsid @(#)ps_include.c	1.10 (gritter) 10/15/06
 *)

(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* DpostPicture: the pictures of x X PI and x X InlinePicture, as
   dpost and dpdf both read them. From heirloom-doctools'
   troff/troff.d/dpost.d: pictures.c (picture, inlinepic, picopen),
   ps_include.c (ps_include's reading of the comments, copy, _has,
   addfonts) and misc.c's psgetline; CDDL, as they are. Moved out of
   dpost (Phase 16.4, chunk 6), which writes what the comments ask for
   as it did; dpdf places the same picture in the same frame.

   Parse reads x X PI's text and the picture it names, an in-line one
   first; Scan reads a PostScript picture's comments, telling a
   Listener of the fonts, resources and language level they need in
   the order they come; Copy writes the parts of it that are put on
   the page. *)

IMPORT RoffDiag, D := RoffDitroff, Reals := RoffReals, S := RoffStrings,
  F := DpostFont, Out := DpostOut, C := DpostCore;

CONST
  (* what a picture is, by its first bytes *)
  KindPS* = 0; KindPDF* = 1; KindJPEG* = 2; KindPNG* = 3; KindSVG* = 4;
  (* how far into a file "%PDF-" may be, as PDF readers allow *)
  PdfSearch = 1024;
  (* how far into a file an SVG's svg element may begin *)
  SvgSearch = 4096;

TYPE
  (* a part of a picture, from its byte start up to its byte end:
     ps_include.c's Section *)
  Section* = RECORD start*, end*: LONGINT END;
  Sections* = POINTER TO ARRAY OF Section;

  (* x X PI's picture: its name and page, its data[0 .. n-1], its
     middle at (cx, cy) in the page's units (y up), its frame sx by sy,
     adjusted by ax and ay (0 to 1, 0.5 the middle), turned by rot
     degrees (counterclockwise); whited out first, if whiteout,
     outlined, if outline, and scaled the same both ways unless
     scaleboth; file if it was read from the file name, not in-line *)
  Spec* = RECORD
    name*, data*: S.String;
    n*: LONGINT;
    file*: BOOLEAN;
    page*: INTEGER;
    cx*, cy*, sx*, sy*, ax*, ay*, rot*: LONGREAL;
    whiteout*, outline*, scaleboth*: BOOLEAN
  END;

  (* what a PostScript picture's comments say: its bounding box, high
     resolution if hires; whether it is EPS with a bounding box (epsf
     >= 2), and so put in whole but for its preview; or else where its
     prologue, global definitions, page and trailer are *)
  Layout* = RECORD
    llx*, lly*, urx*, ury*: LONGREAL;
    hires*: BOOLEAN;
    epsf*: INTEGER;
    prolog*, page*, trailer*: Section;
    global*: Sections;
    nglobal*: LONGINT
  END;

  (* told, in order, what the comments need: a font, a resource, a
     language level; each does nothing unless the writer cares *)
  Listener* = POINTER TO ListenerDesc;
  ListenerDesc* = RECORD END;

  (* an in-line picture, n bytes of data, called name: pictures.c's
     fp_pic *)
  Picture = POINTER TO PictureDesc;
  PictureDesc = RECORD
    name, data: S.String;
    n: LONGINT;
    next: Picture
  END;

VAR
  (* the in-line pictures, in the order they came; the picture being
     read, pic[0 .. npic-1], read from ppos, and its line,
     line[0 .. nline-1], with a 0X after *)
  pictures: Picture;
  pic, line: S.String;
  npic, ppos, nline: LONGINT;

PROCEDURE (l: Listener) Font*(name: S.String); END Font;
PROCEDURE (l: Listener) Resource*(r-: ARRAY OF CHAR); END Resource;
PROCEDURE (l: Listener) Level*(n: INTEGER); END Level;

(* The next line, its "\n", "\r\n" or "\r" with it: psgetline *)
PROCEDURE GetLine(): BOOLEAN;
  VAR ch: CHAR; a: S.String; i: LONGINT; cr: BOOLEAN;
BEGIN
  IF ppos >= npic THEN RETURN FALSE END;
  nline := 0; cr := FALSE;
  LOOP
    IF ppos >= npic THEN EXIT END;
    ch := pic[ppos];
    IF cr & (ch # 0AX) THEN EXIT END;
    IF nline + 1 >= LEN(line^) THEN
      a := line; NEW(line, 2 * LEN(a^));
      FOR i := 0 TO nline - 1 DO line[i] := a[i] END
    END;
    line[nline] := ch; INC(nline); INC(ppos);
    IF ch = 0AX THEN EXIT END;
    IF ch = 0DX THEN cr := TRUE END
  END;
  line[nline] := 0X;
  RETURN TRUE
END GetLine;

(* Whether line has word at at *)
PROCEDURE At(at: LONGINT; word-: ARRAY OF CHAR): BOOLEAN;
  VAR k: LONGINT;
BEGIN
  k := 0;
  WHILE (word[k] # 0X) & (line[at + k] = word[k]) DO INC(k) END;
  RETURN word[k] = 0X
END At;

(* Where the words after word are in line, from at, if line has word
   there followed by a blank or the line's end, or -1: _has *)
PROCEDURE Has(at: LONGINT; word-: ARRAY OF CHAR): LONGINT;
  VAR k: LONGINT;
BEGIN
  k := 0;
  WHILE word[k] # 0X DO
    IF line[at + k] # word[k] THEN RETURN -1 END;
    INC(k)
  END;
  INC(k, at);
  IF (line[k] = " ") OR (line[k] = 09X) OR (line[k] = 0DX)
      OR (line[k] = 0AX) OR (line[k] = 0X) THEN
    WHILE (line[k] = " ") OR (line[k] = 09X) DO INC(k) END;
    RETURN k
  END;
  RETURN -1
END Has;

(* The fonts named in line from at, but "(atend)", told to l: addfonts *)
PROCEDURE AddFonts(l: Listener; at: LONGINT);
  VAR k: LONGINT; ch: CHAR; w: S.String;
BEGIN
  REPEAT
    WHILE (line[at] = " ") OR (line[at] = 09X) DO INC(at) END;
    k := at;
    WHILE (line[k] # 0X) & (line[k] # " ") & (line[k] # 09X)
        & (line[k] # 0AX) & (line[k] # 0DX) DO
      INC(k)
    END;
    ch := line[k];
    IF k > at THEN
      w := S.Sub(line^, at, k - at);
      IF ~S.Equal(w^, "(atend)") THEN l.Font(w) END
    END;
    at := k
  UNTIL (ch = 0X) OR (ch = 0AX) OR (ch = 0DX)
END AddFonts;

(* Copies the lines of the picture that begin in s to o, a blank before
   each that begins with "%": copy *)
PROCEDURE CopySection(o: Out.Stream; s: Section);
BEGIN
  IF s.end <= s.start THEN RETURN END;
  ppos := s.start;
  WHILE (ppos < s.end) & GetLine() DO
    IF line[0] = "%" THEN Out.Char(o, " ") END;
    Out.Bytes(o, line^, nline)
  END
END CopySection;

(* s with room for twice as many sections *)
PROCEDURE GrowSections(VAR s: Sections);
  VAR t: Sections; i: LONGINT;
BEGIN
  NEW(t, 2 * LEN(s^));
  FOR i := 0 TO LEN(s^) - 1 DO t[i] := s[i] END;
  s := t
END GrowSections;

(* Reads the comments of sp's picture, a PostScript one, for its page
   sp.page, into lay, telling l of the fonts, resources and language
   level they need: ps_include's reading *)
PROCEDURE Scan*(VAR sp: Spec; l: Listener; VAR lay: Layout);
  CONST Normal = 0; Fonts = 1; Resources = 2;
  VAR
    k, cp: LONGINT;
    lno, state, indoc, cont, i, n: INTEGER;
    foundpage, inglobal: BOOLEAN;

  (* the number at cp, if there is one *)
  PROCEDURE Real(VAR x: LONGREAL): BOOLEAN;
    VAR j: LONGINT; y: LONGREAL;
  BEGIN
    j := cp; y := Reals.Strtod(line^, j);
    IF j = cp THEN RETURN FALSE END;
    x := y; cp := j; RETURN TRUE
  END Real;

  (* the four numbers of a bounding box, at cp: as many as there are *)
  PROCEDURE Box;
  BEGIN
    IF Real(lay.llx) & Real(lay.lly) & Real(lay.urx) & Real(lay.ury) THEN
    END
  END Box;

  (* the int at cp, if there is one *)
  PROCEDURE Int(VAR v: INTEGER): BOOLEAN;
    VAR j: LONGINT; m: INTEGER;
  BEGIN
    j := cp; m := S.Strtol(line^, j);
    IF j = cp THEN RETURN FALSE END;
    v := m; cp := j; RETURN TRUE
  END Int;

  (* the needed resources, or fonts, of a line *)
  PROCEDURE NeedRes;
    VAR f, j: LONGINT; r: S.String;
  BEGIN
    f := Has(cp, "font");
    IF f >= 0 THEN AddFonts(l, f)
    ELSE
      j := cp;
      WHILE (line[j] # 0X) & (line[j] # 0AX) & (line[j] # 0DX) DO INC(j) END;
      r := S.Sub(line^, cp, j - cp); l.Resource(r^)
    END;
    cont := Resources
  END NeedRes;

  (* skips a word, and the blanks before it: %*s *)
  PROCEDURE SkipWord;
  BEGIN
    WHILE S.IsSpace(line[cp]) DO INC(cp) END;
    WHILE (line[cp] # 0X) & ~S.IsSpace(line[cp]) DO INC(cp) END
  END SkipWord;

BEGIN
  pic := sp.data; npic := sp.n;
  lay.llx := 0; lay.lly := 0; lay.urx := 72 * 8.5D0; lay.ury := 72 * 11.0D0;
  lay.prolog.start := 0; lay.prolog.end := 0;
  lay.page.start := 0; lay.page.end := 0;
  lay.trailer.start := 0;
  lay.global := NIL; lay.nglobal := 0; inglobal := FALSE;
  lno := 0; lay.epsf := 0; state := 0; indoc := 0; cont := Normal; i := 0;
  foundpage := FALSE; lay.hires := FALSE;
  ppos := 0;
  WHILE GetLine() DO
    INC(lno);
    IF (lno = 1) & (line[0] = "%") & (line[1] = "!") & (line[2] = "P")
        & (line[3] = "S") & (line[4] = "-") THEN
      (* the C looks past the line's end for a blank, where there is
         none (decision 11) *)
      k := 0;
      WHILE (k < nline) & ~S.IsSpace(line[k]) DO INC(k) END;
      WHILE (k < nline) & (line[k] # 0AX) & (line[k] # 0DX)
          & S.IsSpace(line[k]) DO
        INC(k)
      END;
      IF (k + 5 <= nline) & (line[k] = "E") & (line[k + 1] = "P")
          & (line[k + 2] = "S") & (line[k + 3] = "F") & (line[k + 4] = "-")
      THEN
        INC(lay.epsf)
      END
    END;
    IF (state = 0) & ((Has(0, "%%EndComments") >= 0) OR (line[0] # "%")
        OR (line[1] = " ") OR (line[1] = 09X) OR (line[1] = 0DX)
        OR (line[1] = 0AX)) THEN
      state := 1
    ELSIF (line[0] = "%") & (line[1] = "%") THEN
      cp := -1;
      IF state # 1 THEN cp := Has(0, "%%+") END;
      IF cp >= 0 THEN
        IF cont = Fonts THEN AddFonts(l, cp)
        ELSIF cont = Resources THEN NeedRes
        END
      ELSE
        cont := Normal;
        (* the C's has("%%Page: ") and has("%%EndPage: ") want a blank
           after the blank, and so never matched: every page was
           included (#1b) *)
        IF Has(0, "%%Page:") >= 0 THEN
          IF ~foundpage THEN lay.page.start := ppos END;
          cp := 0; SkipWord; SkipWord;
          IF Int(n) THEN i := n END;
          IF i = sp.page THEN foundpage := TRUE
          ELSIF foundpage & (lay.page.end <= lay.page.start) THEN
            lay.page.end := ppos
          END
        ELSIF Has(0, "%%EndPage:") >= 0 THEN
          cp := 0; SkipWord; SkipWord;
          IF Int(n) THEN i := n END;
          IF i = sp.page THEN foundpage := TRUE; lay.page.end := ppos END;
          IF ~foundpage THEN lay.page.start := ppos END
        ELSIF (state # 1) & (indoc = 0) & (Has(0, "%%BoundingBox:") >= 0)
            & ~lay.hires THEN
          cp := Has(0, "%%BoundingBox:"); Box;
          IF lay.epsf > 0 THEN INC(lay.epsf) END
        ELSIF (state # 1) & (indoc = 0)
            & (Has(0, "%%HiResBoundingBox:") >= 0) THEN
          cp := Has(0, "%%HiResBoundingBox:"); Box;
          lay.hires := TRUE;
          IF lay.epsf > 0 THEN INC(lay.epsf) END
        ELSIF Has(0, "%%LanguageLevel:") >= 0 THEN
          (* the C takes an int it may not have set (decision 11) *)
          cp := Has(0, "%%LanguageLevel:");
          IF Int(n) THEN l.Level(n) END
        ELSIF (Has(0, "%%DocumentNeededFonts:") >= 0)
            OR (Has(0, "%%DocumentFonts:") >= 0) THEN
          cp := Has(0, "%%DocumentNeededFonts:");
          IF cp < 0 THEN cp := Has(0, "%%DocumentFonts:") END;
          cont := Fonts; AddFonts(l, cp)
        ELSIF Has(0, "%%DocumentNeededResources:") >= 0 THEN
          cp := Has(0, "%%DocumentNeededResources:"); NeedRes
        ELSIF (indoc = 0) & ((Has(0, "%%EndProlog") >= 0)
            OR (Has(0, "%%EndSetup") >= 0)
            OR (Has(0, "%%EndDocumentSetup") >= 0)) THEN
          lay.prolog.end := ppos; lay.page.start := ppos
        ELSIF (indoc = 0) & (Has(0, "%%EOF") >= 0) THEN
          ppos := npic  (* the rest is passed over *)
        ELSIF (state = 1) & (indoc = 0) & (Has(0, "%%Trailer") >= 0) THEN
          lay.trailer.start := ppos; state := 2
        ELSIF (state = 1) & (Has(0, "%%BeginDocument:") >= 0) THEN
          INC(indoc)
        ELSIF (state = 1) & (indoc > 0) & (Has(0, "%%EndDocument") >= 0) THEN
          DEC(indoc)
        ELSIF (state = 1) & (Has(0, "%%BeginBinary:") >= 0) THEN
          cp := Has(0, "%%BeginBinary:");
          i := S.Strtol(line^, cp);
          IF i > 0 THEN ppos := ppos + i END  (* psskip *)
        ELSIF (state = 1) & (Has(0, "%%BeginData:") >= 0) THEN
          cp := Has(0, "%%BeginData:");
          i := S.Strtol(line^, cp);
          IF i > 0 THEN
            WHILE (line[cp] = " ") OR (line[cp] = 09X) DO INC(cp) END;
            WHILE (line[cp] # 0X) & (line[cp] # " ") & (line[cp] # 09X) DO
              INC(cp)
            END;
            WHILE (line[cp] = " ") OR (line[cp] = 09X) DO INC(cp) END;
            IF At(cp, "Bytes") THEN ppos := ppos + i
            ELSIF At(cp, "Lines") THEN
              WHILE (i > 0) & GetLine() DO DEC(i) END;
              DEC(i)
            END
          END
        ELSIF Has(0, "%%BeginGlobal") >= 0 THEN
          IF lay.page.end <= lay.page.start THEN
            IF lay.global = NIL THEN NEW(lay.global, 20)
            ELSIF lay.nglobal = LEN(lay.global^) THEN GrowSections(lay.global)
            END;
            lay.global[lay.nglobal].start := ppos; inglobal := TRUE
          END
        ELSIF Has(0, "%%EndGlobal") >= 0 THEN
          (* the C ends a section never begun, from whatever it finds
             (decision 11) *)
          IF (lay.page.end <= lay.page.start) & inglobal THEN
            lay.global[lay.nglobal].end := ppos; INC(lay.nglobal);
            inglobal := FALSE
          END
        END
      END
    END
  END;
  IF lay.trailer.start = 0 THEN lay.trailer.start := npic END;
  lay.trailer.end := npic;
  IF lay.page.end <= lay.page.start THEN lay.page.end := lay.trailer.start END
END Scan;

(* Writes to o the parts of sp's picture, scanned into lay, that are
   put on the page: an EPS file whole, within %%BeginDocument and
   %%EndDocument, but for its preview; else its prologue, global
   definitions, page and trailer: ps_include's copying *)
PROCEDURE Copy*(o: Out.Stream; VAR sp: Spec; VAR lay: Layout);
  VAR k: LONGINT;
BEGIN
  pic := sp.data; npic := sp.n;
  IF lay.epsf >= 2 THEN
    Out.String(o, "%%BeginDocument: "); Out.String(o, sp.name^); Out.Ln(o);
    ppos := 0;
    WHILE GetLine() DO
      IF Has(0, "%%BeginPreview:") >= 0 THEN
        WHILE GetLine() & (Has(0, "%%EndPreview") < 0) DO END
      ELSE
        Out.Bytes(o, line^, nline)
      END
    END;
    Out.String(o, "%%EndDocument"); Out.Ln(o)
  ELSE
    CopySection(o, lay.prolog);
    FOR k := 0 TO lay.nglobal - 1 DO CopySection(o, lay.global[k]) END;
    CopySection(o, lay.page);
    CopySection(o, lay.trailer)
  END;
  pic := NIL; npic := 0
END Copy;

(* x X InlinePicture: the picture kept, under its name: inlinepic *)
PROCEDURE Inline*(VAR c: D.Command);
  VAR p, q: Picture;
BEGIN
  NEW(p); p.name := c.file; p.data := c.data; p.n := c.ndata; p.next := NIL;
  IF pictures = NIL THEN pictures := p
  ELSE
    q := pictures;
    WHILE q.next # NIL DO q := q.next END;
    q.next := p
  END
END Inline;

(* Reads the picture called name into sp: the first in-line picture of
   that name, or else the file; FALSE if there is neither: picopen *)
PROCEDURE Open(name-: ARRAY OF CHAR; VAR sp: Spec): BOOLEAN;
  VAR p: Picture;
BEGIN
  p := pictures;
  WHILE (p # NIL) & ~S.Equal(p.name^, name) DO p := p.next END;
  sp.file := p = NIL;
  IF p # NIL THEN sp.data := p.data; sp.n := p.n; RETURN TRUE
  END;
  RETURN F.Slurp(name, sp.data, sp.n)
END Open;

(* Whether data[at ..] begins with s *)
PROCEDURE Begins(VAR sp: Spec; at: LONGINT; s-: ARRAY OF CHAR): BOOLEAN;
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (s[i] # 0X) & (at + i < sp.n) & (sp.data[at + i] = s[i]) DO INC(i) END;
  RETURN s[i] = 0X
END Begins;

(* Whether sp's picture is XML whose first element is svg, within
   SvgSearch bytes: after a byte-order mark, white space, processing
   instructions, comments and a document type declaration *)
PROCEDURE IsSvg(VAR sp: Spec): BOOLEAN;
  VAR i, end, depth: LONGINT; c: CHAR;

  (* i moved past the first s after it, within end; FALSE if none *)
  PROCEDURE Past(s-: ARRAY OF CHAR): BOOLEAN;
    VAR k: LONGINT;
  BEGIN
    WHILE (i < end) & ~Begins(sp, i, s) DO INC(i) END;
    IF i >= end THEN RETURN FALSE END;
    k := 0;
    WHILE s[k] # 0X DO INC(k) END;
    INC(i, k);
    RETURN TRUE
  END Past;

BEGIN
  end := sp.n;
  IF end > SvgSearch THEN end := SvgSearch END;
  i := 0;
  IF (sp.n >= 3) & (sp.data[0] = 0EFX) & (sp.data[1] = 0BBX) & (sp.data[2] = 0BFX) THEN
    i := 3
  END;
  LOOP
    WHILE (i < end) & ((sp.data[i] = " ") OR (sp.data[i] = 09X)
        OR (sp.data[i] = 0AX) OR (sp.data[i] = 0DX)) DO
      INC(i)
    END;
    IF (i >= end) OR (sp.data[i] # "<") THEN RETURN FALSE END;
    IF Begins(sp, i, "<?") THEN
      INC(i, 2); IF ~Past("?>") THEN RETURN FALSE END
    ELSIF Begins(sp, i, "<!--") THEN
      INC(i, 4); IF ~Past("-->") THEN RETURN FALSE END
    ELSIF Begins(sp, i, "<!") THEN  (* a declaration, its subset in [] *)
      INC(i, 2); depth := 0;
      WHILE (i < end) & ((sp.data[i] # ">") OR (depth > 0)) DO
        IF sp.data[i] = "[" THEN INC(depth)
        ELSIF (sp.data[i] = "]") & (depth > 0) THEN DEC(depth)
        END;
        INC(i)
      END;
      IF i >= end THEN RETURN FALSE END;
      INC(i)
    ELSE
      IF ~Begins(sp, i, "<svg") OR (i + 4 >= sp.n) THEN RETURN FALSE END;
      c := sp.data[i + 4];
      RETURN (c = " ") OR (c = 09X) OR (c = 0AX) OR (c = 0DX) OR (c = ">")
        OR (c = "/")
    END
  END
END IsSvg;

(* What sp's picture is, by its first bytes: one of the Kind
   constants. dpdf places them all; dpost makes PDF and SVG EPS
   (DpostConvert) and passes over JPEG and PNG. *)
PROCEDURE Kind*(VAR sp: Spec): INTEGER;
  VAR i: LONGINT; png: ARRAY 9 OF CHAR;
BEGIN
  png[0] := 89X; png[1] := "P"; png[2] := "N"; png[3] := "G"; png[4] := 0DX;
  png[5] := 0AX; png[6] := 1AX; png[7] := 0AX; png[8] := 0X;
  IF (sp.n >= 3) & (sp.data[0] = 0FFX) & (sp.data[1] = 0D8X) & (sp.data[2] = 0FFX) THEN
    RETURN KindJPEG
  ELSIF Begins(sp, 0, png) THEN RETURN KindPNG
  ELSIF (sp.n >= 2) & (sp.data[0] = 1FX) & (sp.data[1] = 8BX) OR IsSvg(sp) THEN
    (* gzipped: an .svgz, since PostScript gzipped can't be drawn *)
    RETURN KindSVG
  END;
  i := 0;
  WHILE (i < PdfSearch) & (i < sp.n) DO
    IF (sp.data[i] = "%") & Begins(sp, i, "%PDF-") THEN RETURN KindPDF END;
    INC(i)
  END;
  RETURN KindPS
END Kind;

(* Reads x X PI's (or PictureInclusion's) text, poffset:indent:length:
   totrap:file[(page]:height[,width[,yoffset[,xoffset]]][:flags], the
   first four in the input's units, the frame's in inches, or in the
   input's units where a number has no "i" or "," after it, into sp,
   and the picture it names; FALSE, with dpost's message, if there are
   too few fields or there is no such picture: picture *)
PROCEDURE Parse*(text-: ARRAY OF CHAR; VAR sp: Spec): BOOLEAN;
  VAR
    i, k, p: LONGINT; count, poffset, indent, length, totrap: INTEGER;
    name, hwo, flags: S.String; frame: ARRAY 4 OF LONGREAL;
    x: LONGREAL;

  (* an int, then a ":" *)
  PROCEDURE Int(VAR v: INTEGER): BOOLEAN;
    VAR j: LONGINT;
  BEGIN
    j := i; v := S.Strtol(text, j);
    IF j = i THEN RETURN FALSE END;
    INC(count); i := j;
    IF text[i] # ":" THEN RETURN FALSE END;
    INC(i); RETURN TRUE
  END Int;

  (* %[^:]: one or more bytes up to a ":", then the ":" *)
  PROCEDURE Field(VAR s: S.String): BOOLEAN;
    VAR j: LONGINT;
  BEGIN
    j := i;
    WHILE (text[i] # 0X) & (text[i] # ":") DO INC(i) END;
    IF i = j THEN RETURN FALSE END;
    s := S.Sub(text, j, i - j); INC(count);
    IF text[i] # ":" THEN RETURN FALSE END;
    INC(i); RETURN TRUE
  END Field;

BEGIN
  i := 0; count := 0; flags := S.New("");
  IF Int(poffset) & Int(indent) & Int(length) & Int(totrap) & Field(name)
      & Field(hwo) & Field(flags) THEN
  END;
  IF count < 6 THEN
    RoffDiag.Begin; RoffDiag.String("too few arguments to specify picture");
    C.Fail(FALSE); RETURN FALSE
  END;
  (* the page, after a "(", where something is before it *)
  sp.page := 1;
  k := 0;
  WHILE (name[k] # 0X) & (name[k] # "(") DO INC(k) END;
  IF (k > 0) & (name[k] = "(") THEN
    p := k + 1; count := S.Strtol(name^, p);
    IF p > k + 1 THEN sp.page := count; name := S.Sub(name^, 0, k) END
  END;
  sp.name := name;
  IF ~Open(name^, sp) THEN
    RoffDiag.Begin; RoffDiag.String("can't open picture file ");
    RoffDiag.String(name^); C.Fail(FALSE); RETURN FALSE
  END;

  frame[0] := -1; frame[1] := -1; frame[2] := 0; frame[3] := 0;
  p := 0; k := 0;
  WHILE (k < 4) & (p >= 0) DO
    IF k > 0 THEN INC(p) END;
    i := p; x := Reals.Strtod(hwo^, i);
    IF i > p THEN
      frame[k] := x;
      IF (hwo[i] = "i") OR (hwo[i] = ",") THEN frame[k] := x * C.res END
    END;
    INC(k);
    WHILE (hwo[p] # 0X) & (hwo[p] # ",") DO INC(p) END;
    IF hwo[p] = 0X THEN p := -1 END
  END;
  IF frame[0] <= 0 THEN frame[0] := totrap END;
  IF frame[1] <= 0 THEN frame[1] := length - indent END;
  frame[3] := frame[3] + poffset + indent;

  sp.ax := 0.5; sp.ay := 0.5; sp.rot := 0;
  sp.whiteout := FALSE; sp.outline := FALSE; sp.scaleboth := FALSE;
  k := 0;
  WHILE flags[k] # 0X DO
    CASE flags[k] OF
    | "c": sp.ax := 0.5; sp.ay := 0.5
    | "l": sp.ax := 0
    | "r": sp.ax := 1
    | "t": sp.ay := 1
    | "b": sp.ay := 0
    | "o": sp.outline := TRUE
    | "w": sp.whiteout := TRUE
    | "s": sp.scaleboth := TRUE
    | "a":
      i := k + 1; x := Reals.Strtod(flags^, i);
      IF i > k + 1 THEN sp.rot := x ELSE sp.rot := sp.rot + 90 END
    ELSE
    END;
    INC(k)
  END;
  sp.cx := frame[3] + frame[1] / 2;
  sp.cy := -C.vpos - frame[2] - frame[0] / 2;
  sp.sx := frame[1]; sp.sy := frame[0];
  sp.rot := -sp.rot;
  RETURN TRUE
END Parse;

(* Forgets the in-line pictures, for a new document *)
PROCEDURE Reset*;
BEGIN
  pictures := NIL; pic := NIL; npic := 0
END Reset;

BEGIN
  NEW(line, 512); nline := 0; Reset
END DpostPicture.
