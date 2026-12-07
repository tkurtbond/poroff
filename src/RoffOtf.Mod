MODULE RoffOtf;
(* RoffOtf: an OpenType (CFF) or TrueType font's metrics, read as troff
   and dpost read them, into the tables RoffAfm keeps of a font. Its
   module body makes it RoffAfm's reader of such fonts (RoffAfm.otf),
   so a program that imports it reads them through RoffAfm.Get.

   Ported from heirloom-doctools' troff/troff.d/otf.c (its tables[],
   error, get_offset_table, get_table_directories, get_head, get_OS_2,
   get_post, get_maxp, build_string, get_name, ttfname, get_ttf and
   otfget), at 2e9b0c6, under its licence, the CDDL
   (LICENSE.d/OPENSOLARIS.LICENSE). Its header:

	CDDL HEADER START

	The contents of this file are subject to the terms of the
	Common Development and Distribution License, Version 1.0 only
	(the "License").  You may not use this file except in compliance
	with the License.

	You can obtain a copy of the license at usr/src/OPENSOLARIS.LICENSE
	or http://www.opensolaris.org/os/licensing.
	See the License for the specific language governing permissions
	and limitations under the License.

	When distributing Covered Code, include this CDDL HEADER in each
	file and include the License file at usr/src/OPENSOLARIS.LICENSE.
	If applicable, add the following below this CDDL HEADER, with the
	fields enclosed by brackets "[]" replaced with your own identifying
	information: Portions Copyright [yyyy] [name of copyright owner]

	CDDL HEADER END

	Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

	Sccsid @(#)otf.c	1.68 (gritter) 3/17/10

   The file is read through pofonts' OpenType (decision 12), which
   checks every read against the file's length; heirloom's rules (which
   tables, which fields, what is an error) are this module's. The C
   jumps out of its readers to otfget on an error (error, longjmp);
   here each reader reports the error and returns FALSE, and the
   readers are called in a chain that stops at the first.

   What differs from the C, on purpose (PLAN.md, Phase 5.3;
   docs/user/differences.md):

   - A read past the end of the file (decision 11: head, maxp, name
     and post read with no check of their lengths) is an error, "table
     TAG extends past end of file", where the C read past its buffer.
   - E2: a directory entry that ends at the file's end is read; the C
     takes it as cut short.
   - B2: OS/2's sxHeight and sCapHeight are read at 86 and 88, if the
     table has them, where the C reads 88 and 90 from a table of at
     least 92 bytes.

   Not yet ported (Phase 5.3's later chunks): CFF, TrueType's glyphs
   (post's names, hmtx, glyf's boxes), the GSUB, GPOS and kern tables,
   and cmap. Until they are, a font that gets that far fails, with a
   message that says so. *)

IMPORT OpenType, Afm := RoffAfm, S := RoffStrings;

CONST
  (* The tables the C looks for: tables[] *)
  Cff = 0; Cmap = 1; Cvt = 2; Fpgm = 3; Gpos = 4; Gsub = 5; Head = 6;
  Hhea = 7; Hmtx = 8; Kern = 9; Loca = 10; Maxp = 11; Name = 12;
  Os2 = 13; Post = 14; Prep = 15; Vhea = 16; Vmtx = 17; Glyf = 18;
  NTables = 19;

TYPE
  (* A font being read: otf.c's globals for it *)
  Reader = POINTER TO ReaderDesc;
  ReaderDesc = RECORD (OpenType.FontDesc)
    a: Afm.Font;
    (* Named apart from OpenType's fields, which RoffOtf reads only
       through its own rules. Each table's directory entry, -1 if the
       font has none (pos_CFF ...), and its offset and length. *)
    pos, toff, tlen: ARRAY NTables OF LONGINT;
    (* from head: xMin, yMin, xMax, yMax; indexToLocFormat *)
    box: ARRAY 4 OF LONGINT;
    locFormat: LONGINT;
    (* from OS/2, -1 if the table is too short to have them:
       WeightClass, fsType *)
    weight, embedding: LONGINT;
    (* from post: isFixedPitch, minMemType42, maxMemType42 *)
    fixed, minMem42, maxMem42: LONGINT;
    (* from maxp: numGlyphs *)
    nGlyphs: LONGINT;
    (* from name, or NIL: PostScript_name, Copyright, Notice *)
    psName, copyright, notice: S.String
  END;

VAR
  tags: ARRAY NTables OF ARRAY 5 OF CHAR;  (* by table *)

(* n in decimal *)
PROCEDURE IntStr(n: LONGINT; VAR s: ARRAY OF CHAR);
  VAR d: ARRAY 24 OF CHAR; i, k: INTEGER; neg: BOOLEAN;
BEGIN
  neg := n < 0; i := 0;
  IF neg THEN n := -n END;
  REPEAT
    d[i] := CHR(ORD("0") + SHORT(n MOD 10)); n := n DIV 10; INC(i)
  UNTIL n = 0;
  k := 0;
  IF neg THEN s[0] := "-"; k := 1 END;
  WHILE i > 0 DO DEC(i); s[k] := d[i]; INC(k) END;
  s[k] := 0X
END IntStr;

(* Reports "PATH: msg" and returns FALSE: error *)
PROCEDURE Fail(r: Reader; msg-: ARRAY OF CHAR): BOOLEAN;
  VAR m: S.String;
BEGIN
  m := S.Concat3(r.a.path^, ": ", msg); Afm.report(m^);
  RETURN FALSE
END Fail;

(* Reports a read past the end of the file, in table t *)
PROCEDURE PastEnd(r: Reader; t: INTEGER): BOOLEAN;
  VAR m: S.String;
BEGIN
  m := S.Concat3("table ", tags[t], " extends past end of file");
  RETURN Fail(r, m^)
END PastEnd;

(* The offset table and the table directory: get_offset_table,
   get_table_directories. pofonts' Open makes the same checks in the
   same order; a tag named twice is the last of them, as in the C. *)
PROCEDURE Directory(r: Reader; d: OpenType.Bytes; size: LONGINT): BOOLEAN;
  VAR e: OpenType.Error; i, o, n: LONGINT; j: INTEGER;
    t: ARRAY 5 OF CHAR; m: ARRAY 24 OF CHAR; s: S.String;
BEGIN
  FOR j := 0 TO NTables - 1 DO
    r.pos[j] := -1; r.toff[j] := 0; r.tlen[j] := 0
  END;
  IF ~OpenType.Open(r, d, size, e) THEN
    CASE e.kind OF
      OpenType.noOffsetTable: RETURN Fail(r, "no offset table")
    | OpenType.unknownType, OpenType.collection:
      RETURN Fail(r, "unknown font type")
    | OpenType.shortDirectory:
      IntStr(e.index, m);
      s := S.Concat3("cannot get ", m, "th table directory");
      RETURN Fail(r, s^)
    | OpenType.tableOutside:
      (* the C prints the tag with %4.4s, to its first NUL, as here *)
      s := S.Concat3("invalid table directory, size for entry ", e.tag,
        " too large");
      RETURN Fail(r, s^)
    END
  END;
  FOR i := 0 TO r.nTables - 1 DO
    OpenType.Entry(r, i, t, o, n);
    j := 0;
    WHILE (j < NTables) & (t # tags[j]) DO INC(j) END;
    IF j < NTables THEN r.pos[j] := i; r.toff[j] := o; r.tlen[j] := n END
  END;
  RETURN TRUE
END Directory;

(* get_head *)
PROCEDURE GetHead(r: Reader): BOOLEAN;
  VAR o, v: LONGINT;
BEGIN
  IF r.pos[Head] < 0 THEN RETURN Fail(r, "no head table") END;
  o := r.toff[Head];
  v := OpenType.U32(r, o);
  IF r.bad THEN RETURN PastEnd(r, Head) END;
  IF v # 10000H THEN
    RETURN Fail(r, "can only handle version 1.0 head tables")
  END;
  r.a.unitsPerEm := SHORT(OpenType.U16(r, o + 18));
  r.box[0] := OpenType.S16(r, o + 36); r.box[1] := OpenType.S16(r, o + 38);
  r.box[2] := OpenType.S16(r, o + 40); r.box[3] := OpenType.S16(r, o + 42);
  r.locFormat := OpenType.S16(r, o + 50);
  IF r.bad THEN RETURN PastEnd(r, Head) END;
  RETURN TRUE
END GetHead;

(* get_OS_2: with no OS/2 table, or one of a version past 5, or one
   too short to have the heights, the heights are 500 and 700 *)
PROCEDURE GetOs2(r: Reader): BOOLEAN;
  VAR o, n, v: LONGINT; a: Afm.Font; dfl: BOOLEAN;
BEGIN
  a := r.a; dfl := TRUE;
  IF r.pos[Os2] >= 0 THEN
    o := r.toff[Os2]; n := r.tlen[Os2];
    v := OpenType.U16(r, o);
    IF r.bad THEN RETURN PastEnd(r, Os2) END;
    IF v <= 5 THEN
      (* the rest is read only from inside the table, as in the C *)
      IF n >= 6 THEN r.weight := OpenType.U16(r, o + 4)
      ELSE r.weight := -1
      END;
      IF n >= 10 THEN r.embedding := OpenType.U16(r, o + 8)
      ELSE r.embedding := -1
      END;
      IF n >= 72 THEN
        a.ascender := Afm.Conv(a, SHORT(OpenType.S16(r, o + 68)));
        a.descender := Afm.Conv(a, SHORT(OpenType.S16(r, o + 70)))
      END;
      IF n >= 90 THEN  (* B2 *)
        a.xheight := Afm.Conv(a, SHORT(OpenType.U16(r, o + 86)));
        a.capheight := Afm.Conv(a, SHORT(OpenType.U16(r, o + 88)));
        dfl := FALSE
      END
    END
  END;
  IF dfl THEN a.xheight := 500; a.capheight := 700 END;
  RETURN TRUE
END GetOs2;

(* get_post: the font's fixed pitch, from a post table of version 3.0
   or below *)
PROCEDURE GetPost(r: Reader): BOOLEAN;
  VAR o, n, v: LONGINT;
BEGIN
  r.fixed := 0; r.minMem42 := -1; r.maxMem42 := -1;
  IF r.pos[Post] < 0 THEN RETURN TRUE END;
  o := r.toff[Post]; n := r.tlen[Post];
  v := OpenType.U32(r, o);
  IF r.bad THEN RETURN PastEnd(r, Post) END;
  IF v > 30000H THEN RETURN TRUE END;
  IF n >= 16 THEN r.fixed := OpenType.U32(r, o + 12) END;
  r.a.fixedPitch := r.fixed # 0;
  IF n >= 20 THEN r.minMem42 := OpenType.U32(r, o + 16) END;
  IF n >= 24 THEN r.maxMem42 := OpenType.U32(r, o + 20) END;
  RETURN TRUE
END GetPost;

(* get_maxp *)
PROCEDURE GetMaxp(r: Reader): BOOLEAN;
BEGIN
  IF r.pos[Maxp] < 0 THEN RETURN Fail(r, "no maxp table") END;
  r.nGlyphs := OpenType.U16(r, r.toff[Maxp] + 4);
  IF r.bad THEN RETURN PastEnd(r, Maxp) END;
  RETURN TRUE
END GetMaxp;

(* The length bytes at o, 8-bit, or UCS-2 (ucs) pairs, as a string for
   PostScript: "\", "(" and ")" escaped, the copyright sign as "(c)",
   any other character with its 80H bit set dropped: build_string. As in
   the C, a UCS-2 character is tested by that bit alone and kept as its
   low byte, so U+0141 is "A" and U+0100 ends the string; no PostScript
   name (nameID 6, printable ASCII by the specification) shows it. *)
PROCEDURE BuildString(r: Reader; o, length: LONGINT; ucs: BOOLEAN): S.String;
  VAR s: S.String; i, k, ch: LONGINT;
BEGIN
  NEW(s, 3 * length + 1); k := 0; i := 0;
  WHILE i < length DO
    IF ucs THEN ch := OpenType.U16(r, o + i); INC(i)
    ELSE ch := OpenType.U8(r, o + i)
    END;
    IF ~ODD(ch DIV 128) THEN
      IF (ch = ORD("\")) OR (ch = ORD("(")) OR (ch = ORD(")")) THEN
        s[k] := "\"; INC(k)
      END;
      s[k] := CHR(ch MOD 256); INC(k)
    ELSIF ch = 169 THEN
      s[k] := "("; s[k + 1] := "c"; s[k + 2] := ")"; INC(k, 3)
    END;
    INC(i)
  END;
  s[k] := 0X;
  RETURN s
END BuildString;

(* get_name: the copyright, PostScript name and notice, the first of
   each in Macintosh Roman, English, or Windows' Unicode, US English *)
PROCEDURE GetName(r: Reader): BOOLEAN;
  VAR o, count, so, i, p, platform, encoding, language, nameID, length,
    offset: LONGINT; s: S.String;
BEGIN
  r.psName := NIL; r.copyright := NIL; r.notice := NIL;
  IF r.pos[Name] < 0 THEN RETURN TRUE END;
  o := r.toff[Name];
  IF OpenType.U16(r, o) # 0 THEN
    IF r.bad THEN RETURN PastEnd(r, Name) END;
    RETURN TRUE
  END;
  count := OpenType.U16(r, o + 2);
  so := o + OpenType.U16(r, o + 4);
  i := 0;
  WHILE (i < count) & ~r.bad DO
    p := o + 6 + 12 * i;
    platform := OpenType.U16(r, p); encoding := OpenType.U16(r, p + 2);
    language := OpenType.U16(r, p + 4); nameID := OpenType.U16(r, p + 6);
    length := OpenType.U16(r, p + 8); offset := OpenType.U16(r, p + 10);
    s := NIL;
    IF (platform = 1) & (encoding = 0) & (language = 0) THEN
      s := BuildString(r, so + offset, length, FALSE)
    ELSIF (platform = 3) & (language = 409H) THEN
      s := BuildString(r, so + offset, length, TRUE)
    END;
    IF s # NIL THEN
      IF (nameID = 0) & (r.copyright = NIL) THEN r.copyright := s
      ELSIF (nameID = 6) & (r.psName = NIL) THEN r.psName := s
      ELSIF (nameID = 7) & (r.notice = NIL) THEN r.notice := s
      END
    END;
    INC(i)
  END;
  IF r.bad THEN RETURN PastEnd(r, Name) END;
  RETURN TRUE
END GetName;

(* The font's name: its PostScript name, if it has one with no space,
   else troff's name for it or the file's, and ".TTF": ttfname *)
PROCEDURE TtfName(r: Reader);
  VAR a: Afm.Font; i: LONGINT; base: S.String;
BEGIN
  a := r.a;
  IF r.psName # NIL THEN
    i := 0;
    WHILE (r.psName[i] # 0X) & (r.psName[i] # " ") DO INC(i) END;
    IF r.psName[i] = 0X THEN a.fontname := S.New(r.psName^); RETURN END
  END;
  IF (a.namefont # NIL) & (a.namefont[0] # 0X) THEN base := a.namefont
  ELSE base := a.base
  END;
  a.fontname := S.Concat(base^, ".TTF")
END TtfName;

(* A TrueType font's glyphs, by its post table's version: get_ttf *)
PROCEDURE GetTtf(r: Reader): BOOLEAN;
  VAR v: LONGINT; m, n: ARRAY 24 OF CHAR; s, t: S.String;
BEGIN
  IF r.pos[Post] < 0 THEN RETURN Fail(r, "no post table") END;
  v := OpenType.U32(r, r.toff[Post]);
  IF r.bad THEN RETURN PastEnd(r, Post) END;
  IF (v = 10000H) OR (v = 20000H) OR (v = 25000H) OR (v = 30000H) THEN
    TtfName(r);
    RETURN Fail(r, "TrueType glyphs are not read yet")
  END;
  (* the C's Version is an int, so a version from 8000H is negative *)
  IF v >= 80000000H THEN DEC(v, 100000000H) END;
  IntStr(v DIV 10000H, m); IntStr(v MOD 10000H DIV 1000H, n);
  s := S.Concat3("cannot handle TrueType fonts with version ", m, ".");
  t := S.Concat3(s^, n, " post table");
  RETURN Fail(r, t^)
END GetTtf;

(* A CFF font's glyphs: get_CFF *)
PROCEDURE GetCff(r: Reader): BOOLEAN;
BEGIN
  IF r.pos[Cff] < 0 THEN RETURN Fail(r, "no CFF table") END;
  RETURN Fail(r, "CFF is not read yet")
END GetCff;

(* Reads the OpenType or TrueType font in buf[0 .. size-1] into a: FALSE,
   reported, if it can't be read: otfget. RoffAfm.Get has set a's base,
   spec and defaults. *)
PROCEDURE Read(a: Afm.Font; buf-: ARRAY OF CHAR; size: LONGINT): BOOLEAN;
  VAR r: Reader; d: OpenType.Bytes; i: LONGINT; ok: BOOLEAN;
BEGIN
  IF size > LEN(buf) THEN size := LEN(buf) END;
  NEW(d, size + 1);
  FOR i := 0 TO size - 1 DO d[i] := buf[i] END;
  d[size] := 0X;
  NEW(r); r.a := a;
  ok := Directory(r, d, size) & GetHead(r) & GetOs2(r) & GetPost(r);
  IF ok THEN
    IF r.outlines = OpenType.cff THEN
      a.type := Afm.Otf; ok := GetCff(r)
    ELSE
      a.type := Afm.Ttf; ok := GetMaxp(r) & GetName(r) & GetTtf(r)
    END
  END;
  a.gid2tr := NIL;
  RETURN ok
END Read;

PROCEDURE Tag(t: INTEGER; s: ARRAY OF CHAR);
BEGIN
  COPY(s, tags[t])
END Tag;

BEGIN
  Tag(Cff, "CFF "); Tag(Cmap, "cmap"); Tag(Cvt, "cvt "); Tag(Fpgm, "fpgm");
  Tag(Gpos, "GPOS"); Tag(Gsub, "GSUB"); Tag(Head, "head"); Tag(Hhea, "hhea");
  Tag(Hmtx, "hmtx"); Tag(Kern, "kern"); Tag(Loca, "loca"); Tag(Maxp, "maxp");
  Tag(Name, "name"); Tag(Os2, "OS/2"); Tag(Post, "post"); Tag(Prep, "prep");
  Tag(Vhea, "vhea"); Tag(Vmtx, "vmtx"); Tag(Glyf, "glyf");
  Afm.otf := Read
END RoffOtf.
