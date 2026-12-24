MODULE DpostSupply;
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
(*	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T	*)
(*	  All Rights Reserved  	*)
(*	from OpenSolaris "dpost.c	1.11	05/06/08 SMI"	 SVr4.0 1.2		*)
(*
 * Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)dpost.c	1.176 (gritter) 8/19/08
 * Sccsid @(#)otf.c	1.68 (gritter) 3/17/10
 *)
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* DpostSupply: the fonts dpost supplies, those named by "x X
   SupplyFont", written into the document's resources when they are
   first used: PostScript fonts (PFA, and PFB unpacked), OpenType fonts
   as CFF FontSets, and TrueType fonts as Type 42 fonts.

   Ported from heirloom-doctools' troff/troff.d/dpost.d/dpost.c
   (supplylist, t_supply, ple32, supplypfb, supplyotf, supplyttf,
   supply1 and t_dosupply) and troff/troff.d/otf.c (the writing in
   otft42, fprintenc, CalcTableChecksum, sfnts1, sfnts1a,
   start_of_next_glyph, sfnts2 and build_sfnts); the reading of OpenType
   and TrueType fonts is RoffOtf's (otfcff, otft42's reading). Under the
   CDDL, as those files are.

   A fatal error stops dpost, through fatal, unless dpost's -I is given:
   then the font is supplied no further, where the C goes on from the
   error, and a resource begun is ended, its last line finished (#1a).

   Where the C reads or writes outside the font, it is fixed (decision
   11):
   - A file that can't be opened, with -I, where the C goes on to read
     through a null FILE.
   - A table's checksum, which takes words of 4 bytes and so reads up to
     3 bytes past the table, reads 0s past the end of the file; so does
     start_of_next_glyph's reading of loca, and the head table's
     checkSumAdjustment is not written where it would be past the end.
   - "invalid header type", whose arguments the C passes the wrong way
     round, is written with the type and then the path.
   - A Type 42 font's fsType and weight are those of its own OS/2 table,
     or 0 if it has none, not left from the font before (RoffOtf).
   Also:
   - A font with no type and no "/" is looked for as dir/file, where the
     C makes the path dir/file.(null) (#2a).
   - A TrueType font whose unitsPerEm is 0, which the C divides by,
     is an error, RoffOtf.Type42's (#3b).
   - With -I, a font that can't be opened is listed in
     %%DocumentNeededResources (#4a). *)

IMPORT Afm := RoffAfm, Otf := RoffOtf, F := DpostFont, Out := DpostOut,
  S := RoffStrings;

CONST
  AdobeFont = "%!PS-AdobeFont-";
  TrueTypeFont = "%!PS-TrueTypeFont";
  LineMax = 4096;  (* the C's linebuf[], with its 0X *)
  Eof = -1;
  Wrapped = MAX(LONGINT);  (* the C's size_t length when it goes below 0 *)
  Two32 = 100000000H;

TYPE
  Supply = POINTER TO SupplyDesc;
  SupplyDesc = RECORD
    font, file, type: S.String;  (* type NIL if none was given *)
    done: BOOLEAN;
    (* for dpdf (Supplied): the file's path and type, as Supply1 found
       them, and whether it was supplied with no error *)
    path, kind: S.String;
    ok: BOOLEAN;
    next: Supply
  END;

  (* A font file read whole, as the C reads it with getc and fread *)
  File = RECORD
    path: S.String;
    buf: S.String;
    size, pos: LONGINT
  END;

VAR
  rf*, sf*: Out.Stream;  (* the resources, and the supplied resources' comments *)
  fatal*: F.Reporter;  (* dpost's fatal error() *)
  need*: PROCEDURE (what-, name-: ARRAY OF CHAR);  (* needresource *)
  list: Supply;
  sfcount, cffcount: INTEGER;

(* A fatal error: msg, then path, then rest *)
PROCEDURE Fatal(msg-, path-, rest-: ARRAY OF CHAR);
  VAR m: S.String;
BEGIN
  m := S.Concat3(msg, path, rest); fatal(m^)
END Fatal;

(* The font named in text, "font file [type]", to be supplied when it is
   first used, if it isn't already: t_supply *)
PROCEDURE Add*(text-: ARRAY OF CHAR);
  VAR i, j: LONGINT; font, file, type: S.String; p: Supply;

  PROCEDURE Blanks;
  BEGIN
    WHILE (text[i] = " ") OR (text[i] = 9X) DO INC(i) END
  END Blanks;

  PROCEDURE Word(): S.String;
    VAR w: S.String;
  BEGIN
    j := i;
    WHILE (text[i] # 0X) & (text[i] # " ") & (text[i] # 9X) & (text[i] # 0AX) DO
      INC(i)
    END;
    w := S.Sub(text, j, i - j);
    RETURN w
  END Word;

BEGIN
  i := 0; Blanks; font := Word();
  IF (text[i] = 0X) OR (text[i] = 0AX) THEN RETURN END;
  INC(i); Blanks; file := Word();
  type := NIL;
  IF (text[i] # 0X) & (text[i] # 0AX) THEN
    INC(i); Blanks; type := Word();
    IF type[0] = 0X THEN type := NIL END
  END;
  p := list;
  WHILE p # NIL DO
    IF S.Equal(p.font^, font^) THEN RETURN END;
    p := p.next
  END;
  NEW(p); p.font := font; p.file := Afm.DecodePath(file^); p.type := type;
  p.done := FALSE; p.path := NIL; p.kind := NIL; p.ok := FALSE;
  p.next := list; list := p
END Add;

(* n in decimal *)
PROCEDURE Int(n: LONGINT): S.String;
  VAR d: ARRAY 24 OF CHAR; t: ARRAY 25 OF CHAR; i, j: INTEGER; neg: BOOLEAN;
BEGIN
  neg := n < 0; IF neg THEN n := -n END;
  i := 0;
  REPEAT d[i] := CHR(ORD("0") + SHORT(n MOD 10)); n := n DIV 10; INC(i) UNTIL n = 0;
  j := 0;
  IF neg THEN t[0] := "-"; j := 1 END;
  WHILE i > 0 DO DEC(i); t[j] := d[i]; INC(j) END;
  t[j] := 0X;
  RETURN S.New(t)
END Int;

(* The file's next byte, or Eof: getc *)
PROCEDURE Get(VAR f: File): INTEGER;
BEGIN
  IF f.pos >= f.size THEN RETURN Eof END;
  INC(f.pos);
  RETURN ORD(f.buf[f.pos - 1])
END Get;

(* Puts c back, if it isn't Eof: ungetc *)
PROCEDURE Unget(VAR f: File; c: INTEGER);
BEGIN
  IF c # Eof THEN DEC(f.pos) END
END Unget;

(* Up to n bytes into b, the number read: fread *)
PROCEDURE Read(VAR f: File; VAR b: ARRAY OF CHAR; n: LONGINT): LONGINT;
  VAR i: LONGINT;
BEGIN
  IF n > f.size - f.pos THEN n := f.size - f.pos END;
  FOR i := 0 TO n - 1 DO b[i] := f.buf[f.pos + i] END;
  INC(f.pos, n);
  RETURN n
END Read;

(* The byte at i, 0X past the end *)
PROCEDURE Byte(VAR f: File; i: LONGINT): INTEGER;
BEGIN
  IF (i < 0) OR (i >= f.size) THEN RETURN 0 END;
  RETURN ORD(f.buf[i])
END Byte;

(* The big-endian 32-bit word at i, unsigned: pbe32 *)
PROCEDURE Be32(VAR f: File; i: LONGINT): LONGINT;
BEGIN
  RETURN ((Byte(f, i) * 256 + Byte(f, i + 1)) * 256 + Byte(f, i + 2)) * 256
    + Byte(f, i + 3)
END Be32;

(* The little-endian 32-bit word in b[i ..]: ple32 *)
PROCEDURE Le32(b-: ARRAY OF CHAR; i: INTEGER): LONGINT;
BEGIN
  RETURN ((LONG(ORD(b[i + 3])) * 256 + ORD(b[i + 2])) * 256 + ORD(b[i + 1])) * 256
    + ORD(b[i])
END Le32;

(* length - 1, as a size_t goes *)
PROCEDURE Dec(VAR length: LONGINT);
BEGIN
  IF length = 0 THEN length := Wrapped ELSE DEC(length) END
END Dec;

(* b, the byte, in two hex digits, lower case *)
PROCEDURE Hex(s: Out.Stream; b: INTEGER);
  CONST Digits = "0123456789abcdef";
BEGIN
  Out.Hex(s, b, Digits)
END Hex;

(* v, 0 <= v, in at least n hex digits, upper case: %0nX *)
PROCEDURE HexN(s: Out.Stream; v: LONGINT; n: INTEGER);
  CONST Digits = "0123456789ABCDEF";
  VAR d: ARRAY 16 OF CHAR; i: INTEGER;
BEGIN
  i := 0;
  REPEAT d[i] := Digits[v MOD 16]; v := v DIV 16; INC(i) UNTIL v = 0;
  WHILE i < n DO d[i] := "0"; INC(i) END;
  WHILE i > 0 DO DEC(i); Out.Char(s, d[i]) END
END HexN;

(* The font's comment in %%DocumentSuppliedResources, and the start of
   its resource *)
PROCEDURE Begin(font-: ARRAY OF CHAR);
BEGIN
  IF sfcount = 0 THEN Out.String(sf, "%%DocumentSuppliedResources: font ")
  ELSE Out.String(sf, "%%+ font ")
  END;
  INC(sfcount);
  Out.String(sf, font); Out.Ln(sf);
  Out.String(rf, "%%BeginResource: font "); Out.String(rf, font); Out.Ln(rf)
END Begin;

PROCEDURE EndResource;
BEGIN
  Out.String(rf, "%%EndResource"); Out.Ln(rf)
END EndResource;

(* A PFB font, unpacked: its text as it is, with CRs as newlines, and
   its binary data in hex: supplypfb *)
PROCEDURE Pfb(font-: ARRAY OF CHAR; VAR f: File): BOOLEAN;
  VAR b: ARRAY 30 OF CHAR; i, n, length: LONGINT; c, type, lastch: INTEGER;
    m: S.String;

  PROCEDURE Type(): INTEGER;  (* buf[1], a signed char *)
  BEGIN
    IF ORD(b[1]) >= 128 THEN RETURN ORD(b[1]) - 256 END;
    RETURN ORD(b[1])
  END Type;

  (* after a fatal error in the font's data, which returns only with -I:
     the resource is ended, so that the document's structure holds (#1a) *)
  PROCEDURE Abandon;
  BEGIN
    IF lastch # 0AH THEN Out.Ln(rf) END;
    EndResource
  END Abandon;

BEGIN
  c := Eof; type := 0; lastch := Eof;
  IF Read(f, b, 6) # 6 THEN Fatal("no data in ", f.path^, ""); RETURN FALSE END;
  IF ORD(b[0]) = 80H THEN type := Type() END;
  IF (ORD(b[0]) # 80H) OR (type # 1) THEN
    Fatal("invalid header in ", f.path^, ""); RETURN FALSE
  END;
  length := Le32(b, 2);
  n := 0;
  LOOP
    IF n = LEN(AdobeFont) - 1 THEN EXIT END;
    Dec(length);
    IF length = 0 THEN EXIT END;
    c := Get(f);
    IF c = Eof THEN EXIT END;
    IF c # ORD(AdobeFont[n]) THEN
      Fatal("file ", f.path^, ' does not start with "%!PS-AdobeFont-"'); RETURN FALSE
    END;
    INC(n)
  END;
  LOOP
    Dec(length);
    IF length = 0 THEN EXIT END;
    c := Get(f);
    IF (c = Eof) OR (c = 0DH) OR (c = 0AH) THEN EXIT END
  END;
  IF c # 0AH THEN
    c := Get(f);
    IF c # 0AH THEN Unget(f, c) ELSE Dec(length) END
  END;
  Begin(font);
  LOOP
    CASE type OF
    | 1:
      LOOP
        IF length = 0 THEN EXIT END;
        c := Get(f);
        IF c = Eof THEN EXIT END;
        Dec(length);
        IF c = 0DH THEN
          c := Get(f);
          IF c # 0AH THEN Unget(f, c) ELSE Dec(length) END;
          Out.Char(rf, 0AX); lastch := 0AH
        ELSIF c # 0 THEN
          Out.Char(rf, CHR(c)); lastch := c
        END
      END;
      IF c = Eof THEN Fatal("short text data in ", f.path^, ""); Abandon; RETURN FALSE END
    | 2:
      WHILE length # 0 DO
        IF length > LEN(b) THEN n := LEN(b) ELSE n := length END;
        IF Read(f, b, n) # n THEN
          Fatal("short binary data in ", f.path^, ""); Abandon; RETURN FALSE
        END;
        FOR i := 0 TO n - 1 DO Hex(rf, ORD(b[i])) END;
        Out.Ln(rf); lastch := 0AH;
        length := length - n
      END
    | 3:
      IF lastch # 0AH THEN Out.Ln(rf) END;
      EndResource;
      RETURN TRUE
    ELSE
      m := Int(type); m := S.Concat3(m^, " in ", f.path^);
      Fatal("invalid header type ", m^, ""); Abandon;
      RETURN FALSE
    END;
    n := Read(f, b, 6);
    IF (n # 6) & ((n < 2) OR (Type() # 3)) THEN
      Fatal("missing header in ", f.path^, ""); Abandon; RETURN FALSE
    END;
    IF ORD(b[0]) # 80H THEN
      Fatal("invalid header in ", f.path^, ""); Abandon; RETURN FALSE
    END;
    type := Type();
    IF type # 3 THEN length := Le32(b, 2) END
  END
END Pfb;

(* A PostScript font as it is, but for its first line, which must be
   that of a Type 1 or a Type 42 font: supply1's part. The C reads it in
   lines of up to LineMax - 1 bytes, each written up to its first 0X. *)
PROCEDURE Pfa(font-: ARRAY OF CHAR; VAR f: File): BOOLEAN;
  VAR line: ARRAY LineMax OF CHAR; n, i: LONGINT;

  (* fgets: a line, or the first LineMax - 1 bytes of it *)
  PROCEDURE Line(): BOOLEAN;
    VAR c: INTEGER;
  BEGIN
    n := 0;
    LOOP
      IF n = LineMax - 1 THEN EXIT END;
      c := Get(f);
      IF c = Eof THEN EXIT END;
      line[n] := CHR(c); INC(n);
      IF c = 0AH THEN EXIT END
    END;
    line[n] := 0X;
    RETURN n > 0
  END Line;

  (* whether the line starts with p, compared as strncmp does *)
  PROCEDURE Starts(p-: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    i := 0;
    WHILE (p[i] # 0X) & (line[i] = p[i]) DO INC(i) END;
    RETURN p[i] = 0X
  END Starts;

BEGIN
  IF ~Line() THEN Fatal("missing data in ", f.path^, ""); RETURN FALSE END;
  IF ~Starts(AdobeFont) & ~Starts(TrueTypeFont) THEN
    Fatal("file ", f.path^,
      ' does not start with "%!PS-AdobeFont-" or "%!PS-TrueTypeFont"');
    RETURN FALSE
  END;
  Begin(font);
  WHILE Line() DO Out.String(rf, line) END;
  EndResource;
  RETURN TRUE
END Pfa;

(* An OpenType font's CFF table, as a FontSet: supplyotf *)
PROCEDURE Cff(font-: ARRAY OF CHAR; VAR f: File; encoding: INTEGER;
    VAR level: INTEGER): BOOLEAN;
  CONST StartData = " StartData "; Digits = "0123456789abcdef";
    PerLine = 34;  (* bytes on a line of hex *)
  VAR offset, length, i: LONGINT; m: S.String; c, k: INTEGER;
    line: ARRAY 2 * PerLine + 1 OF CHAR;
BEGIN
  IF ~Otf.CffTable(f.path^, f.buf^, f.size, offset, length) THEN RETURN FALSE END;
  (* the C's comment: "Adobe Technical Note #5176, "The Compact Font
     Format Specification", Version 1.0, 12/4/2003, p. 53 proposes a
     weird syntax for CFF DSC comments ("ProcSet" etc.); Adobe Distiller
     7 complains about it with DSC warnings enabled. What follows is an
     attempt to fix this." *)
  IF cffcount = 0 THEN
    Out.String(rf, "%%IncludeResource: procset FontSetInit 0 0"); Out.Ln(rf);
    need("procset FontSetInit 0 0", "")
  END;
  INC(cffcount);
  Begin(font);
  Out.String(rf, "/FontSetInit /ProcSet findresource begin"); Out.Ln(rf);
  IF encoding = 5 THEN
    Out.String(rf, "%%BeginData: ");
    Out.Int(rf, length + 13 + S.Length(font) + 12);
    Out.String(rf, " Binary Bytes"); Out.Ln(rf);
    Out.Char(rf, "/"); Out.String(rf, font); Out.Char(rf, " ");
    m := Int(length);
    FOR i := S.Length(m^) TO 11 DO Out.Char(rf, " ") END;
    Out.Int(rf, length); Out.String(rf, " StartData ");
    FOR i := offset TO offset + length - 1 DO Out.Char(rf, CHR(Byte(f, i))) END;
    Out.Ln(rf); Out.String(rf, "%%EndData"); Out.Ln(rf)
  ELSE
    Out.Char(rf, "/"); Out.String(rf, font); Out.Char(rf, " ");
    Out.Int(rf, length);
    Out.String(rf, " currentfile /ASCIIHexDecode filter cvx exec"); Out.Ln(rf);
    FOR i := 0 TO LEN(StartData) - 2 DO Hex(rf, ORD(StartData[i])) END;
    Out.Ln(rf);
    (* a line at a time, as the C's newline after every PerLine bytes
       falls: a byte at a time was a third of dpost's time on a document
       that supplies OpenType fonts (Phase 14.2) *)
    k := 0;
    FOR i := offset TO offset + length - 1 DO
      c := Byte(f, i);
      line[k] := Digits[c DIV 16]; line[k + 1] := Digits[c MOD 16]; INC(k, 2);
      IF k = 2 * PerLine THEN
        line[k] := 0AX; Out.Bytes(rf, line, k + 1); k := 0
      END
    END;
    IF k > 0 THEN Out.Bytes(rf, line, k) END;
    Out.Char(rf, ">"); Out.Ln(rf)
  END;
  EndResource;
  IF level < 3 THEN level := 3 END;
  RETURN TRUE
END Cff;

(* a / b, rounded toward 0 as C's int division is *)
PROCEDURE Quot(a, b: LONGINT): LONGINT;
BEGIN
  IF (a < 0) # (b < 0) THEN RETURN -((-a) DIV b) END;
  RETURN a DIV b
END Quot;

(* The glyph name enc, as a name, or as a string made a name if it has
   spaces: fprintenc *)
PROCEDURE PrintEnc(s: Out.Stream; enc-: ARRAY OF CHAR);
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (enc[i] # 0X) & ~S.IsSpace(enc[i]) DO INC(i) END;
  IF enc[i] # 0X THEN
    Out.Char(s, "("); Out.String(s, enc); Out.String(s, ") cvn")
  ELSE
    Out.Char(s, "/"); Out.String(s, enc)
  END
END PrintEnc;

(* The checksum of the length bytes at o, a 32-bit word at a time, past
   its end if length isn't a multiple of 4, added to sum:
   CalcTableChecksum *)
PROCEDURE Checksum(VAR f: File; sum, o, length: LONGINT): LONGINT;
BEGIN
  WHILE length > 0 DO
    sum := (sum + Be32(f, o)) MOD Two32; INC(o, 4); DEC(length, 4)
  END;
  RETURN sum
END Checksum;

(* The glyph after glyph start, wrapping round, that starts after the
   glyph that offset is in, and the offset at which it starts; -1 if
   there is none: start_of_next_glyph. "no loca table" is reported, and
   FALSE returned, as the C's error() abandons otft42. *)
PROCEDURE NextGlyph(VAR f: File; t: Otf.Type42Font; VAR start: LONGINT;
    offset: LONGINT; VAR next: LONGINT): BOOLEAN;
  VAR i, last, cur, o, v: LONGINT; tms: INTEGER; m: S.String;
BEGIN
  IF t.loca < 0 THEN
    m := S.Concat(f.path^, ": no loca table"); Afm.report(m^);
    RETURN FALSE
  END;
  i := start; last := MAX(INTEGER); tms := 0; o := t.loca;
  LOOP
    IF i >= t.nGlyphs THEN
      i := 0;
      IF tms = 4 THEN next := -1; RETURN TRUE END;
      INC(tms)
    END;
    IF t.locFormat # 0 THEN
      v := Be32(f, o + 4 * i);
      IF v >= 80000000H THEN v := v - Two32 END  (* to an int *)
    ELSE
      v := (Byte(f, o + 2 * i) * 256 + Byte(f, o + 2 * i + 1)) * 2
    END;
    cur := v;
    IF (offset > last) & (offset < cur) THEN start := i; next := cur; RETURN TRUE END;
    IF cur < last THEN last := cur END;
    INC(i)
  END
END NextGlyph;

(* The font's tables, each in strings of hex of fewer than 65535 bytes,
   glyf split where a glyph starts, for sfnts: build_sfnts. FALSE if it
   was abandoned. *)
PROCEDURE Sfnts(VAR f: File; t: Otf.Type42Font): BOOLEAN;
  CONST Hex = "0123456789ABCDEF";
  VAR n, searchRange, entrySelector, rangeShift, j: INTEGER;
    ccs, offset, o, length, i, next, start, c: LONGINT;
    checksum: ARRAY Otf.NTables OF LONGINT; tag: Otf.SfntsTable;
BEGIN
  n := t.nTables;
  entrySelector := 0; searchRange := 1;
  WHILE searchRange * 2 < n DO searchRange := searchRange * 2; INC(entrySelector) END;
  searchRange := searchRange * 16;
  rangeShift := (n * 16 - searchRange) MOD 10000H;
  Out.Char(rf, "<"); HexN(rf, 10000H, 8); HexN(rf, n, 4); HexN(rf, searchRange, 4);
  HexN(rf, entrySelector, 4); HexN(rf, rangeShift, 4); Out.Ln(rf);
  ccs := 10000H + LONG(n) * 10000H + searchRange + LONG(entrySelector) * 10000H
    + rangeShift;

  (* sfnts1: the checksums, head's with its checkSumAdjustment 0 *)
  offset := 12 + n * 16;
  FOR j := 0 TO n - 1 DO
    tag := t.tables[j]; o := tag.offset; length := tag.length;
    IF tag.kind = 2 THEN
      FOR i := o + 8 TO o + 11 DO IF i < f.size THEN f.buf[i] := 0X END END
    END;
    checksum[j] := Checksum(f, 0, o, length);
    c := ((ORD(tag.tag[0]) * 256 + ORD(tag.tag[1])) * 256 + ORD(tag.tag[2])) * 256
      + ORD(tag.tag[3]);
    ccs := (ccs + c + checksum[j] + offset + length) MOD Two32;
    offset := offset + length
  END;

  (* sfnts1a: the table directory, and head's checkSumAdjustment *)
  offset := 12 + n * 16;
  FOR j := 0 TO n - 1 DO
    tag := t.tables[j]; o := tag.offset; length := tag.length;
    IF j > 0 THEN Out.Ln(rf) END;
    IF tag.kind = 2 THEN
      ccs := (ccs - 0B1B0AFBAH) MOD Two32;
      FOR i := 0 TO 3 DO
        IF o + 8 + i < f.size THEN
          f.buf[o + 8 + i] := CHR(ccs DIV ASH(LONG(1), 24 - 8 * i) MOD 256)
        END
      END
    END;
    FOR i := 0 TO 3 DO HexN(rf, ORD(tag.tag[i]), 2) END;
    HexN(rf, checksum[j], 8); HexN(rf, offset MOD Two32, 8); HexN(rf, length, 8);
    IF length MOD 4 # 0 THEN length := length + 4 - length MOD 4 END;
    offset := offset + length
  END;
  Out.String(rf, "00>"); Out.Ln(rf);

  (* sfnts2: the tables *)
  FOR j := 0 TO n - 1 DO
    tag := t.tables[j]; o := tag.offset; length := tag.length;
    next := -1; start := 0;
    Out.Char(rf, "<");
    i := 0;
    WHILE i < length DO
      IF (i # 0) & (i MOD 36 = 0) THEN Out.Ln(rf) END;
      IF (i # 0) & (i MOD 60000 = 0) & (tag.kind = 3) THEN
        IF ~NextGlyph(f, t, start, i, next) THEN RETURN FALSE END
      END;
      IF i = next THEN Out.String(rf, "00><") END;
      IF (i # 0) & (i MOD 65534 = 0) & (tag.kind # 3) THEN
        Out.String(rf, "00>"); Out.Ln(rf); Out.Char(rf, "<")
      END;
      c := Byte(f, o + i);
      Out.Hex(rf, c, Hex);
      INC(i)
    END;
    WHILE i MOD 4 # 0 DO Out.String(rf, "00"); INC(i) END;
    Out.String(rf, "00>"); Out.Ln(rf)
  END;
  RETURN TRUE
END Sfnts;

(* A TrueType font as a Type 42 font: supplyttf, and otft42's writing *)
PROCEDURE Ttf(font-: ARRAY OF CHAR; VAR f: File; VAR level: INTEGER): BOOLEAN;
  VAR t: Otf.Type42Font; i: LONGINT; j: INTEGER; w: ARRAY 8 OF CHAR;
    ok: BOOLEAN;
BEGIN
  ok := FALSE;
  Begin(font);
  IF Otf.Type42(f.path^, f.buf^, f.size, t) THEN
    IF (t.minMem >= 0) & (t.maxMem >= 0) & ((t.minMem # 0) OR (t.maxMem # 0)) THEN
      Out.String(rf, "%%VMUsage: "); Out.Int(rf, t.minMem); Out.Char(rf, " ");
      Out.Int(rf, t.maxMem); Out.Ln(rf)
    END;
    Out.String(rf, "11 dict begin"); Out.Ln(rf);
    Out.String(rf, "/FontType 42 def"); Out.Ln(rf);
    Out.String(rf, "/FontMatrix [1 0 0 1 0 0] def"); Out.Ln(rf);
    Out.String(rf, "/FontName /"); Out.String(rf, font); Out.String(rf, " def");
    Out.Ln(rf);
    Out.String(rf, "/FontBBox [");
    FOR j := 0 TO 3 DO
      IF j > 0 THEN Out.Char(rf, " ") END;
      Out.Int(rf, Quot(t.box[j] * 1000, t.unitsPerEm))  (* not 0: #3b *)
    END;
    Out.String(rf, "] def"); Out.Ln(rf);
    Out.String(rf, "/PaintType 0 def"); Out.Ln(rf);
    Out.String(rf, "/Encoding StandardEncoding def"); Out.Ln(rf);
    IF (t.fsType # -1) OR (t.notice # NIL) OR (t.copyright # NIL) OR (t.weight # 0) THEN
      Out.String(rf, "/FontInfo 4 dict dup begin"); Out.Ln(rf);
      IF t.fsType # -1 THEN
        Out.String(rf, "/FSType "); Out.Int(rf, t.fsType); Out.String(rf, " def");
        Out.Ln(rf)
      END;
      IF t.notice # NIL THEN
        Out.String(rf, "/Notice ("); Out.String(rf, t.notice^);
        Out.String(rf, ") readonly def"); Out.Ln(rf)
      END;
      IF t.copyright # NIL THEN
        Out.String(rf, "/Copyright ("); Out.String(rf, t.copyright^);
        Out.String(rf, ") readonly def"); Out.Ln(rf)
      END;
      IF t.weight # 0 THEN
        IF t.weight <= 350 THEN w := "Light"
        ELSIF t.weight <= 550 THEN w := "Medium"
        ELSIF t.weight <= 750 THEN w := "Bold"
        ELSIF t.weight <= 850 THEN w := "Ultra"
        ELSE w := "Heavy"
        END;
        Out.String(rf, "/Weight ("); Out.String(rf, w);
        Out.String(rf, ") readonly def"); Out.Ln(rf)
      END;
      Out.String(rf, "end readonly def"); Out.Ln(rf)
    END;
    Out.String(rf, "/CharStrings "); Out.Int(rf, t.nc);
    Out.String(rf, " dict dup begin"); Out.Ln(rf);
    FOR i := 0 TO t.nc - 1 DO
      IF (t.names[i] # NIL) & ((i = 0) OR ~S.Equal(t.names[i]^, ".notdef")) THEN
        PrintEnc(rf, t.names[i]^)
      ELSE
        Out.String(rf, "/index0x"); HexN(rf, i, 2)
      END;
      Out.Char(rf, " "); Out.Int(rf, i); Out.String(rf, " def"); Out.Ln(rf)
    END;
    Out.String(rf, "end readonly def"); Out.Ln(rf);
    Out.String(rf, "/sfnts[");
    IF Sfnts(f, t) THEN
      Out.String(rf, "]def"); Out.Ln(rf);
      Out.String(rf, "FontName currentdict end definefont pop"); Out.Ln(rf);
      ok := TRUE
    END
  END;
  EndResource;
  IF level < 2 THEN level := 2 END;
  RETURN ok
END Ttf;

(* Supplies font from file, of type, the first byte deciding if type is
   NIL; a file with no "/" in dir: supply1 *)
PROCEDURE Supply1(p: Supply; dir-: ARRAY OF CHAR;
    encoding: INTEGER; VAR level: INTEGER);
  VAR f: File; i: LONGINT; slash: BOOLEAN; c: INTEGER;
    font, file, type: S.String;
BEGIN
  font := p.font; file := p.file; type := p.type;
  slash := FALSE; i := 0;
  WHILE file[i] # 0X DO IF file[i] = "/" THEN slash := TRUE END; INC(i) END;
  IF ~slash THEN
    f.path := S.Concat3(dir, "/", file^);
    IF type # NIL THEN f.path := S.Concat3(f.path^, ".", type^) END  (* #2a *)
  ELSE f.path := file
  END;
  IF ~F.Slurp(f.path^, f.buf, f.size) THEN
    (* With -I, the font is needed, as one not supplied (#4a) *)
    p.path := f.path;
    Fatal("can't open ", f.path^, ""); need("font ", font^); RETURN
  END;
  p.path := f.path;
  f.pos := 0;
  IF type = NIL THEN
    c := Byte(f, 0);
    IF f.size = 0 THEN type := S.New("anything")
    ELSIF c = 80H THEN type := S.New("pfb")
    ELSIF c = ORD("O") THEN type := S.New("otf")
    ELSIF (c = 0) OR (c = ORD("t")) THEN type := S.New("ttf")
    ELSE type := S.New("anything")
    END
  END;
  p.kind := type;
  IF S.Equal(type^, "pfb") THEN p.ok := Pfb(font^, f)
  ELSIF S.Equal(type^, "otf") THEN p.ok := Cff(font^, f, encoding, level)
  ELSIF S.Equal(type^, "ttf") THEN p.ok := Ttf(font^, f, level)
  ELSE p.ok := Pfa(font^, f)
  END
END Supply1;

(* Supplies the font, the first time, if it is to be supplied, and
   whether it is; dir is that of the device's fonts, and level the
   PostScript LanguageLevel, raised if the font needs more: t_dosupply,
   which calls needresource for a font that isn't supplied, as dpost does
   if this returns FALSE *)
PROCEDURE Do*(font-, dir-: ARRAY OF CHAR; encoding: INTEGER; VAR level: INTEGER): BOOLEAN;
  VAR p: Supply;
BEGIN
  p := list;
  WHILE (p # NIL) & ~S.Equal(p.font^, font) DO p := p.next END;
  IF p = NIL THEN RETURN FALSE END;
  IF ~p.done THEN
    p.done := TRUE;
    Supply1(p, dir, encoding, level)
  END;
  RETURN TRUE
END Do;

(* Whether font was supplied (Do) with no error, and if it was, the
   file's path and its type as Supply1 took it ("pfb", "otf", "ttf" or
   any other for PostScript): for dpdf, which embeds the file *)
PROCEDURE Supplied*(font-: ARRAY OF CHAR; VAR path, kind: S.String): BOOLEAN;
  VAR p: Supply;
BEGIN
  p := list;
  WHILE (p # NIL) & ~S.Equal(p.font^, font) DO p := p.next END;
  IF (p = NIL) OR ~p.ok THEN RETURN FALSE END;
  path := p.path; kind := p.kind;
  RETURN TRUE
END Supplied;

BEGIN
  list := NIL; sfcount := 0; cffcount := 0;
  rf := NIL; sf := NIL; fatal := NIL; need := NIL
END DpostSupply.
