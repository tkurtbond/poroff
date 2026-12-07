MODULE RoffOtf;
(* RoffOtf: an OpenType (CFF) or TrueType font's metrics, read as troff
   and dpost read them, into the tables RoffAfm keeps of a font. Its
   module body makes it RoffAfm's reader of such fonts (RoffAfm.otf),
   so a program that imports it reads them through RoffAfm.Get.

   Ported from heirloom-doctools' troff/troff.d/otf.c (its tables[],
   error, get_offset_table, get_table_directories, get_head, get_OS_2,
   get_post, get_maxp, build_string, get_name, ttfname, get_ttf, the
   standard strings, getSID, get_CFF, get_INDEX, cffoper,
   get_CFF_Top_DICT_Entry, build_ExtraStrings, otfalloc, onechar, the
   Expert charsets, get_CFF_Charset and otfget), at 2e9b0c6, under its
   licence, the CDDL (LICENSE.d/OPENSOLARIS.LICENSE). Its header:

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

   - C2: a CFF real's nibbles are read high, then low; the C reads
     each byte's low nibble, then 0.
   - G2: a glyph past hhea's numberOfHMetrics has the last long
     metric's width (HMetrics); the C reads 4*gid in hmtx for every
     glyph.
   - H2: a CID-keyed CFF font's glyphs are named cid and five digits
     (SidName); the C looks their CIDs up as SIDs.
   - Decision 11, in CFF: Name offsets that decrease give "" (the C's
     memcpy of a negative length crashes); Name, String or
     charset data outside the file is an error, "table CFF  extends
     past end of file"; the Expert and ExpertSubset charsets are read
     to their ends, not past them; and a real is too long once "E-"
     brings it to 98 characters, where the C tests for exactly 98,
     which "E-" can step over.

   Not yet ported (Phase 5.3's later chunks): TrueType's glyphs
   (post's names, hmtx, glyf's boxes), the GSUB, GPOS and kern tables,
   and cmap. Until they are, a font that gets that far fails, with a
   message that says so (NotYet). *)

IMPORT Strings, OpenType, Afm := RoffAfm, S := RoffStrings;

CONST
  (* The tables the C looks for: tables[] *)
  Cff = 0; Cmap = 1; Cvt = 2; Fpgm = 3; Gpos = 4; Gsub = 5; Head = 6;
  Hhea = 7; Hmtx = 8; Kern = 9; Loca = 10; Maxp = 11; Name = 12;
  Os2 = 13; Post = 14; Prep = 15; Vhea = 16; Vmtx = 17; Glyf = 18;
  NTables = 19;
  NStd = 391;  (* CFF's standard strings: nStdStrings *)

TYPE
  Longs = POINTER TO ARRAY OF LONGINT;
  StringList = POINTER TO ARRAY OF S.String;

  (* A CFF INDEX: its count, and its count + 1 offsets, made places in
     the file as the C makes them, in 32 bits, or NIL if the count is 0
     (struct INDEX) *)
  Index = RECORD
    count: LONGINT;
    offset: Longs
  END;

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
    psName, copyright, notice: S.String;
    (* CFF: the table's offset (CFF.baseoffset), and its INDEXes *)
    cffBase: LONGINT;
    nameIx, topIx, strIx, subrIx, charIx: Index;
    (* the String INDEX's strings, SID 391 on: ExtraStrings *)
    extra: StringList;
    (* the glyphs (nc), and the SID each was read with, 0 for none,
       kept in 16 bits as the C keeps it: gid2sid *)
    nc: LONGINT;
    gid2sid: Longs;
    (* the long horizontal metrics, 0 until HMetrics has read them; and
       whether the CFF font is CID-keyed, its charset holding CIDs *)
    nhm: LONGINT;
    cid: BOOLEAN
  END;

VAR
  tags: ARRAY NTables OF ARRAY 5 OF CHAR;  (* by table *)
  (* CFF's standard strings, by SID: StandardStrings *)
  std: ARRAY NStd OF ARRAY 20 OF CHAR;
  nstd, nexp, nsub: INTEGER;  (* the module body's counts *)
  (* The SIDs of the predefined charsets Expert and ExpertSubset, by
     glyph: ExpertCharset, ExpertSubsetCharset *)
  expert: ARRAY 166 OF INTEGER;
  expertSubset: ARRAY 87 OF INTEGER;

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

(* v as a C int holds it: the low 32 bits, signed *)
PROCEDURE Int32(v: LONGINT): LONGINT;
BEGIN
  v := v MOD 100000000H;
  IF v >= 80000000H THEN DEC(v, 100000000H) END;
  RETURN v
END Int32;

(* Reports msg followed by n *)
PROCEDURE FailN(r: Reader; msg-: ARRAY OF CHAR; n: LONGINT): BOOLEAN;
  VAR m: ARRAY 24 OF CHAR; t: S.String;
BEGIN
  IntStr(n, m); t := S.Concat(msg, m); RETURN Fail(r, t^)
END FailN;

(* The CFF INDEX at o, and o moved past it: get_INDEX. Its offsets are
   places in the file, wrapped to 32 bits as the C's int wraps them. *)
PROCEDURE GetIndex(r: Reader; VAR o: LONGINT; VAR ix: Index): BOOLEAN;
  VAR offSize, i, k, v: LONGINT;
BEGIN
  (* the C's o is unsigned, so one below 0 is past the end too *)
  IF (o < 0) OR (o + 3 >= r.len) THEN
    RETURN FailN(r, "no index at position ", o)
  END;
  ix.count := OpenType.U16(r, o); INC(o, 2); ix.offset := NIL;
  IF ix.count # 0 THEN
    offSize := OpenType.U8(r, o); INC(o);
    NEW(ix.offset, ix.count + 1);
    FOR i := 0 TO ix.count DO
      IF o + offSize >= r.len THEN
        RETURN FailN(r, "no index offset at position ", o)
      END;
      IF (offSize < 1) OR (offSize > 4) THEN
        RETURN FailN(r, "invalid number size ", offSize)
      END;
      v := 0;
      FOR k := 0 TO offSize - 1 DO v := v * 256 + OpenType.U8(r, o + k) END;
      ix.offset[i] := Int32(v); INC(o, offSize)
    END;
    FOR i := 0 TO ix.count DO ix.offset[i] := Int32(ix.offset[i] + o - 1) END;
    o := ix.offset[ix.count]
  END;
  RETURN TRUE
END GetIndex;

(* The bytes of the file from b to e - 1 as a string, "" if e <= b; FALSE,
   reported, if they are past its end *)
PROCEDURE Bytes(r: Reader; b, e: LONGINT; VAR s: S.String): BOOLEAN;
  VAR i: LONGINT;
BEGIN
  IF e < b THEN e := b END;  (* the C copies none, or crashes (Name) *)
  NEW(s, e - b + 1); i := 0;
  WHILE (b + i < e) & ~r.bad DO
    s[i] := CHR(OpenType.U8(r, b + i)); INC(i)
  END;
  s[i] := 0X;
  IF r.bad THEN RETURN PastEnd(r, Cff) END;
  RETURN TRUE
END Bytes;

(* Whether s is all a number strtod reads, or empty, which it reads as
   0 with nothing left: [-] digits [. digits] [E [-] digits], with a
   digit before or after the point. The buffer cffoper makes holds only
   digits, ".", "E" and "-". *)
PROCEDURE IsNumber(s-: ARRAY OF CHAR): BOOLEAN;
  VAR i, n, e: LONGINT;
BEGIN
  IF s[0] = 0X THEN RETURN TRUE END;
  i := 0; n := 0;
  IF s[i] = "-" THEN INC(i) END;
  WHILE (s[i] >= "0") & (s[i] <= "9") DO INC(i); INC(n) END;
  IF s[i] = "." THEN
    INC(i);
    WHILE (s[i] >= "0") & (s[i] <= "9") DO INC(i); INC(n) END
  END;
  IF n = 0 THEN RETURN FALSE END;
  IF s[i] = "E" THEN
    e := i + 1; n := 0;
    IF s[e] = "-" THEN INC(e) END;
    WHILE (s[e] >= "0") & (s[e] <= "9") DO INC(e); INC(n) END;
    IF n > 0 THEN i := e END
  END;
  RETURN s[i] = 0X
END IsNumber;

(* The DICT operand at o, in v, and o moved past it: cffoper. C2: a
   real's nibbles are read high, then low. *)
PROCEDURE Operand(r: Reader; VAR o: LONGINT; VAR v: LONGREAL): BOOLEAN;
  VAR b0, n, c, i: LONGINT; low: BOOLEAN; buf: ARRAY 100 OF CHAR;
    t: S.String;
BEGIN
  b0 := OpenType.U8(r, o); n := 0;
  IF (b0 >= 32) & (b0 <= 246) THEN n := 1; v := b0 - 139
  ELSIF (b0 >= 247) & (b0 <= 250) THEN
    n := 2; v := (b0 - 247) * 256 + OpenType.U8(r, o + 1) + 108
  ELSIF (b0 >= 251) & (b0 <= 254) THEN
    n := 2; v := -(b0 - 251) * 256 - OpenType.U8(r, o + 1) - 108
  ELSIF b0 = 28 THEN n := 3; v := OpenType.S16(r, o + 1)
  ELSIF b0 = 29 THEN n := 5; v := OpenType.S32(r, o + 1)
  ELSIF b0 = 30 THEN
    n := 1; i := 0; low := FALSE;
    LOOP
      (* the C tests i = 98, which "E-" can step over, to write past
         its buffer (decision 11) *)
      IF i >= LEN(buf) - 2 THEN
        RETURN Fail(r, "floating point operand too long")
      END;
      c := OpenType.U8(r, o + n);
      IF r.bad THEN RETURN PastEnd(r, Cff) END;
      IF low THEN c := c MOD 16 ELSE c := c DIV 16 END;
      IF c <= 9 THEN buf[i] := CHR(ORD("0") + c); INC(i)
      ELSIF c = 0AH THEN buf[i] := "."; INC(i)
      ELSIF c = 0BH THEN buf[i] := "E"; INC(i)
      ELSIF c = 0CH THEN buf[i] := "E"; buf[i + 1] := "-"; INC(i, 2)
      ELSIF c = 0DH THEN
        RETURN Fail(r, "reserved nibble d in floating point operand")
      ELSIF c = 0EH THEN buf[i] := "-"; INC(i)
      ELSE buf[i] := 0X; INC(n); EXIT
      END;
      low := ~low;
      IF ~low THEN INC(n) END
    END;
    IF ~IsNumber(buf) THEN
      t := S.Concat3("invalid floating point operand <", buf, ">");
      RETURN Fail(r, t^)
    END;
    Strings.StrToLongReal(buf, v)
  END;
  IF r.bad THEN RETURN PastEnd(r, Cff) END;
  IF n = 0 THEN RETURN FailN(r, "invalid operand b0 range ", b0) END;
  INC(o, n);
  RETURN TRUE
END Operand;

(* v made a C int, as x86-64 does it: toward 0, and INT_MIN if out of
   range, where C leaves it undefined *)
PROCEDURE Trunc(v: LONGREAL): LONGINT;
BEGIN
  IF (v <= -2147483649.0D0) OR (v >= 2147483648.0D0) THEN
    RETURN -80000000H
  ELSIF v >= 0 THEN RETURN ENTIER(v)
  ELSE RETURN -ENTIER(-v)
  END
END Trunc;

(* In d, the last operand before the Top DICT's operator e, 0 if an
   operator came after it, or the last operand of all if there is no e:
   get_CFF_Top_DICT_Entry. A byte equal to e, even the second of an
   escaped operator's, is taken for it only where an operator starts. *)
PROCEDURE TopEntry(r: Reader; e: LONGINT; VAR d: LONGINT): BOOLEAN;
  VAR o, b: LONGINT; v: LONGREAL;
BEGIN
  IF r.topIx.offset = NIL THEN RETURN Fail(r, "no Top DICT INDEX") END;
  o := r.topIx.offset[0]; d := 0;
  LOOP
    IF o >= r.topIx.offset[1] THEN EXIT END;
    b := OpenType.U8(r, o);
    IF r.bad THEN RETURN PastEnd(r, Cff) END;
    IF b = e THEN EXIT END;
    IF b > 27 THEN
      IF ~Operand(r, o, v) THEN RETURN FALSE END;
      d := Trunc(v)
    ELSE
      d := 0;
      IF b = 12 THEN INC(o) END;
      INC(o)
    END
  END;
  RETURN TRUE
END TopEntry;

(* SID n's name, or NIL: getSID, for a CFF font. In a CID-keyed font,
   n is a CID, which the C looks up as a SID; poroff names it cid and
   five digits, as fontTools does, CID 0 being .notdef (PLAN.md, Phase
   5.3, H2). *)
PROCEDURE SidName(r: Reader; n: LONGINT): S.String;
  VAR d: ARRAY 24 OF CHAR; t: ARRAY 6 OF CHAR; i, k: LONGINT;
BEGIN
  IF r.cid & (n # 0) THEN
    IntStr(n, d); k := 0;
    FOR i := 0 TO 4 - S.Length(d) DO t[k] := "0"; INC(k) END;
    t[k] := 0X;
    RETURN S.Concat3("cid", t, d)
  END;
  IF (n >= 0) & (n < NStd) THEN RETURN S.New(std[n]) END;
  DEC(n, NStd);
  IF (r.extra # NIL) & (n < LEN(r.extra^)) THEN
    RETURN S.New(r.extra[n]^)
  END;
  RETURN NIL
END SidName;

(* The String INDEX's strings: build_ExtraStrings *)
PROCEDURE GetExtra(r: Reader): BOOLEAN;
  VAR c: LONGINT;
BEGIN
  r.extra := NIL;
  IF r.strIx.count = 0 THEN RETURN TRUE END;
  NEW(r.extra, r.strIx.count);
  FOR c := 0 TO r.strIx.count - 1 DO
    IF ~Bytes(r, r.strIx.offset[c], r.strIx.offset[c + 1], r.extra[c]) THEN
      RETURN FALSE
    END
  END;
  RETURN TRUE
END GetExtra;

(* The count of hmtx's long metrics, in r.nhm: hhea's
   numberOfHMetrics, if hhea has it and it is from 1 to as many as hmtx
   holds, else as many as hmtx holds. The C reads every glyph's width
   at 4*gid, taking a left side bearing for the width of a glyph past
   them, or leaving it out if that is past hmtx's end; poroff gives
   such a glyph the last long metric's width, as the specification
   does (PLAN.md, Phase 5.3, G2). *)
PROCEDURE HMetrics(r: Reader): BOOLEAN;
  VAR n, h: LONGINT;
BEGIN
  n := r.tlen[Hmtx] DIV 4;
  IF (r.pos[Hhea] >= 0) & (r.tlen[Hhea] >= 36) THEN
    h := OpenType.U16(r, r.toff[Hhea] + 34);
    IF r.bad THEN RETURN PastEnd(r, Hhea) END;
    IF (h >= 1) & (h < n) THEN n := h END
  END;
  r.nhm := n;
  RETURN TRUE
END HMetrics;

(* Adds glyph gid, of SID sid, to the font, unless it is .notdef at
   another glyph, or past the glyphs, or a SID other than 0 read for it
   already: onechar *)
PROCEDURE OneChar(r: Reader; gid, sid: LONGINT): BOOLEAN;
  VAR o, w, tp: LONGINT; N: S.String; a: Afm.Font;
BEGIN
  a := r.a;
  IF ((gid = 0) # (sid = 0)) OR (gid >= r.nc) THEN RETURN TRUE END;
  IF r.pos[Hmtx] < 0 THEN RETURN Fail(r, "no hmtx table") END;
  IF r.tlen[Hmtx] < 4 THEN RETURN Fail(r, "empty hmtx table") END;
  IF (r.nhm = 0) & ~HMetrics(r) THEN RETURN FALSE END;
  o := r.toff[Hmtx];
  IF r.fixed # 0 THEN w := OpenType.U16(r, o)
  ELSIF gid < r.nhm THEN w := OpenType.U16(r, o + 4 * gid)
  ELSE w := OpenType.U16(r, o + 4 * (r.nhm - 1))
  END;
  IF r.bad THEN RETURN PastEnd(r, Hmtx) END;
  IF (sid # 0) & (r.gid2sid[gid] # 0) THEN RETURN TRUE END;
  N := SidName(r, sid);
  IF N # NIL THEN tp := Afm.MapName(a.dev, N^, a.spec) ELSE tp := 0 END;
  Afm.AddChar(a, SHORT(gid), SHORT(tp), 0, SHORT(w), NIL, N, a.spec,
    SHORT(gid));
  r.gid2sid[gid] := sid MOD 10000H;
  RETURN TRUE
END OneChar;

(* Makes the font's tables for n glyphs: otfalloc *)
PROCEDURE Alloc(r: Reader; n: LONGINT);
  VAR i: LONGINT;
BEGIN
  r.nc := n;
  NEW(r.gid2sid, n);
  FOR i := 0 TO n - 1 DO r.gid2sid[i] := 0 END;
  Afm.Alloc(r.a, SHORT(n));
  NEW(r.a.gid2tr, n);
  FOR i := 0 TO n - 1 DO r.a.gid2tr[i].ch1 := 0; r.a.gid2tr[i].ch2 := 0 END
END Alloc;

(* Whether the font is CID-keyed, in cid: whether the Top DICT's first
   operator is ROS (12 30), as the specification places it. Called
   after TopEntry has read the operands before it, so it finds no error
   the C would not. *)
PROCEDURE CidKeyed(r: Reader; VAR cid: BOOLEAN): BOOLEAN;
  VAR o, b: LONGINT; v: LONGREAL;
BEGIN
  cid := FALSE;
  o := r.topIx.offset[0];
  LOOP
    IF o >= r.topIx.offset[1] THEN EXIT END;
    b := OpenType.U8(r, o);
    IF r.bad THEN RETURN PastEnd(r, Cff) END;
    IF b <= 27 THEN
      cid := (b = 12) & (o + 1 < r.topIx.offset[1])
        & (OpenType.U8(r, o + 1) = 30);
      EXIT
    END;
    IF ~Operand(r, o, v) THEN RETURN FALSE END
  END;
  IF r.bad THEN RETURN PastEnd(r, Cff) END;
  RETURN TRUE
END CidKeyed;

(* The glyphs, by the charset: get_CFF_Charset. The predefined charsets
   are read to their ends, where the C reads one past them (decision
   11). *)
PROCEDURE Charset(r: Reader): BOOLEAN;
  VAR d, i, j, gid, first, nLeft, fmt: LONGINT; ok: BOOLEAN;
BEGIN
  IF ~TopEntry(r, 15, d) THEN RETURN FALSE END;
  ok := TRUE;
  IF d = 0 THEN
    i := 0;
    WHILE ok & (i < r.nc) & (i <= 228) DO ok := OneChar(r, i, i); INC(i) END
  ELSIF d = 1 THEN
    i := 0;
    WHILE ok & (i < r.nc) & (i < LEN(expert)) DO
      ok := OneChar(r, i, expert[i]); INC(i)
    END
  ELSIF d = 2 THEN
    i := 0;
    WHILE ok & (i < r.nc) & (i < LEN(expertSubset)) DO
      ok := OneChar(r, i, expertSubset[i]); INC(i)
    END
  ELSIF d > 2 THEN
    d := Int32(d + r.cffBase);
    ok := OneChar(r, 0, 0);
    gid := 1;
    fmt := OpenType.U8(r, d); INC(d);
    IF r.bad THEN RETURN PastEnd(r, Cff) END;
    IF fmt = 0 THEN
      i := 1;
      WHILE ok & (i < r.nc) DO
        j := OpenType.U16(r, d); INC(d, 2);
        IF r.bad THEN RETURN PastEnd(r, Cff) END;
        ok := OneChar(r, gid, j); INC(gid); INC(i)
      END
    ELSIF (fmt = 1) OR (fmt = 2) THEN
      i := r.nc - 1;
      WHILE ok & (i > 0) DO
        first := OpenType.U16(r, d); INC(d, 2);
        IF fmt = 1 THEN nLeft := OpenType.U8(r, d); INC(d)
        ELSE nLeft := OpenType.U16(r, d); INC(d, 2)
        END;
        IF r.bad THEN RETURN PastEnd(r, Cff) END;
        j := 0;
        WHILE ok & (j <= nLeft) & (gid < r.nc) DO
          ok := OneChar(r, gid, first + j); INC(gid); INC(j)
        END;
        DEC(i, nLeft + 1)
      END
    ELSE
      (* the C prints the format as a signed char *)
      IF fmt >= 128 THEN DEC(fmt, 256) END;
      RETURN FailN(r, "unknown Charset table format ", fmt)
    END
  ELSE
    RETURN Fail(r, "invalid Charset offset")
  END;
  RETURN ok
END Charset;

(* A CFF font's glyphs: get_CFF *)
PROCEDURE GetCff(r: Reader): BOOLEAN;
  VAR o, d: LONGINT; a: Afm.Font;
BEGIN
  a := r.a;
  IF r.pos[Cff] < 0 THEN RETURN Fail(r, "no CFF table") END;
  o := r.toff[Cff]; r.cffBase := o;
  IF o + 4 >= r.len THEN RETURN Fail(r, "no CFF header") END;
  IF OpenType.U8(r, o) # 1 THEN
    RETURN Fail(r, "can only handle CFF major version 1")
  END;
  INC(o, 4);
  IF ~(GetIndex(r, o, r.nameIx) & GetIndex(r, o, r.topIx)
    & GetIndex(r, o, r.strIx) & GetExtra(r)
    & GetIndex(r, o, r.subrIx) & TopEntry(r, 17, d))
  THEN
    RETURN FALSE
  END;
  (* the C adds d, an int, to the unsigned o, so it may be below 0 *)
  o := d + r.cffBase;
  IF ~GetIndex(r, o, r.charIx) THEN RETURN FALSE END;
  IF r.nameIx.count # 1 THEN
    RETURN Fail(r, "cannot handle CFF data with more than one font")
  END;
  IF ~Bytes(r, r.nameIx.offset[0], r.nameIx.offset[1], a.fontname) THEN
    RETURN FALSE
  END;
  IF r.charIx.count = 0 THEN RETURN Fail(r, "no characters in font") END;
  Alloc(r, r.charIx.count);
  IF ~(CidKeyed(r, r.cid) & Charset(r)) THEN RETURN FALSE END;
  Afm.Remap(a);
  RETURN TRUE
END GetCff;

(* For now, a font holding a table the C reads after the glyphs fails:
   GSUB, GPOS and kern are chunk 6, cmap chunk 7 *)
PROCEDURE NotYet(r: Reader): BOOLEAN;
BEGIN
  IF ~Afm.ForTroff(r.a) THEN RETURN TRUE
  ELSIF r.pos[Gsub] >= 0 THEN RETURN Fail(r, "GSUB is not read yet")
  ELSIF r.pos[Gpos] >= 0 THEN RETURN Fail(r, "GPOS is not read yet")
  ELSIF (r.pos[Kern] >= 0) & (r.a.type = Afm.Ttf) THEN
    RETURN Fail(r, "kern is not read yet")
  ELSIF r.pos[Cmap] >= 0 THEN RETURN Fail(r, "cmap is not read yet")
  END;
  RETURN TRUE
END NotYet;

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
  NEW(r); r.a := a; r.nhm := 0; r.cid := FALSE;
  ok := Directory(r, d, size) & GetHead(r) & GetOs2(r) & GetPost(r);
  IF ok THEN
    IF r.outlines = OpenType.cff THEN
      a.type := Afm.Otf; ok := GetCff(r)
    ELSE
      a.type := Afm.Ttf; ok := GetMaxp(r) & GetName(r) & GetTtf(r)
    END
  END;
  IF ok THEN ok := NotYet(r) END;
  IF ok THEN
    IF a.nchars > 255 THEN a.nwfont := 255 ELSE a.nwfont := a.nchars END
  END;
  a.gid2tr := NIL;
  RETURN ok
END Read;

(* Adds the names in s, separated by spaces, to std *)
PROCEDURE Std(s: ARRAY OF CHAR);
  VAR i, j: INTEGER;
BEGIN
  i := 0;
  WHILE s[i] # 0X DO
    j := 0;
    WHILE (s[i] # " ") & (s[i] # 0X) DO
      std[nstd][j] := s[i]; INC(i); INC(j)
    END;
    std[nstd][j] := 0X; INC(nstd);
    WHILE s[i] = " " DO INC(i) END
  END
END Std;

(* Adds the numbers in s, separated by spaces, to t from n on *)
PROCEDURE Nums(s: ARRAY OF CHAR; VAR t: ARRAY OF INTEGER; VAR n: INTEGER);
  VAR i: INTEGER;
BEGIN
  i := 0;
  WHILE s[i] # 0X DO
    t[n] := 0;
    WHILE (s[i] >= "0") & (s[i] <= "9") DO
      t[n] := t[n] * 10 + ORD(s[i]) - ORD("0"); INC(i)
    END;
    INC(n);
    WHILE s[i] = " " DO INC(i) END
  END
END Nums;

PROCEDURE E(s: ARRAY OF CHAR);
BEGIN
  Nums(s, expert, nexp)
END E;

PROCEDURE X(s: ARRAY OF CHAR);
BEGIN
  Nums(s, expertSubset, nsub)
END X;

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
  nstd := 0;
  Std(".notdef space exclam quotedbl numbersign dollar percent");
  Std("ampersand quoteright parenleft parenright asterisk plus comma");
  Std("hyphen period slash zero one two three four five six seven");
  Std("eight nine colon semicolon less equal greater question at A B");
  Std("C D E F G H I J K L M N O P Q R S T U V W X Y Z bracketleft");
  Std("backslash bracketright asciicircum underscore quoteleft a b c");
  Std("d e f g h i j k l m n o p q r s t u v w x y z braceleft bar");
  Std("braceright asciitilde exclamdown cent sterling fraction yen");
  Std("florin section currency quotesingle quotedblleft guillemotleft");
  Std("guilsinglleft guilsinglright fi fl endash dagger daggerdbl");
  Std("periodcentered paragraph bullet quotesinglbase quotedblbase");
  Std("quotedblright guillemotright ellipsis perthousand questiondown");
  Std("grave acute circumflex tilde macron breve dotaccent dieresis");
  Std("ring cedilla hungarumlaut ogonek caron emdash AE ordfeminine");
  Std("Lslash Oslash OE ordmasculine ae dotlessi lslash oslash oe");
  Std("germandbls onesuperior logicalnot mu trademark Eth onehalf");
  Std("plusminus Thorn onequarter divide brokenbar degree thorn");
  Std("threequarters twosuperior registered minus eth multiply");
  Std("threesuperior copyright Aacute Acircumflex Adieresis Agrave");
  Std("Aring Atilde Ccedilla Eacute Ecircumflex Edieresis Egrave");
  Std("Iacute Icircumflex Idieresis Igrave Ntilde Oacute Ocircumflex");
  Std("Odieresis Ograve Otilde Scaron Uacute Ucircumflex Udieresis");
  Std("Ugrave Yacute Ydieresis Zcaron aacute acircumflex adieresis");
  Std("agrave aring atilde ccedilla eacute ecircumflex edieresis");
  Std("egrave iacute icircumflex idieresis igrave ntilde oacute");
  Std("ocircumflex odieresis ograve otilde scaron uacute ucircumflex");
  Std("udieresis ugrave yacute ydieresis zcaron exclamsmall");
  Std("Hungarumlautsmall dollaroldstyle dollarsuperior ampersandsmall");
  Std("Acutesmall parenleftsuperior parenrightsuperior twodotenleader");
  Std("onedotenleader zerooldstyle oneoldstyle twooldstyle");
  Std("threeoldstyle fouroldstyle fiveoldstyle sixoldstyle");
  Std("sevenoldstyle eightoldstyle nineoldstyle commasuperior");
  Std("threequartersemdash periodsuperior questionsmall asuperior");
  Std("bsuperior centsuperior dsuperior esuperior isuperior lsuperior");
  Std("msuperior nsuperior osuperior rsuperior ssuperior tsuperior ff");
  Std("ffi ffl parenleftinferior parenrightinferior Circumflexsmall");
  Std("hyphensuperior Gravesmall Asmall Bsmall Csmall Dsmall Esmall");
  Std("Fsmall Gsmall Hsmall Ismall Jsmall Ksmall Lsmall Msmall Nsmall");
  Std("Osmall Psmall Qsmall Rsmall Ssmall Tsmall Usmall Vsmall Wsmall");
  Std("Xsmall Ysmall Zsmall colonmonetary onefitted rupiah Tildesmall");
  Std("exclamdownsmall centoldstyle Lslashsmall Scaronsmall");
  Std("Zcaronsmall Dieresissmall Brevesmall Caronsmall Dotaccentsmall");
  Std("Macronsmall figuredash hypheninferior Ogoneksmall Ringsmall");
  Std("Cedillasmall questiondownsmall oneeighth threeeighths");
  Std("fiveeighths seveneighths onethird twothirds zerosuperior");
  Std("foursuperior fivesuperior sixsuperior sevensuperior");
  Std("eightsuperior ninesuperior zeroinferior oneinferior");
  Std("twoinferior threeinferior fourinferior fiveinferior");
  Std("sixinferior seveninferior eightinferior nineinferior");
  Std("centinferior dollarinferior periodinferior commainferior");
  Std("Agravesmall Aacutesmall Acircumflexsmall Atildesmall");
  Std("Adieresissmall Aringsmall AEsmall Ccedillasmall Egravesmall");
  Std("Eacutesmall Ecircumflexsmall Edieresissmall Igravesmall");
  Std("Iacutesmall Icircumflexsmall Idieresissmall Ethsmall");
  Std("Ntildesmall Ogravesmall Oacutesmall Ocircumflexsmall");
  Std("Otildesmall Odieresissmall OEsmall Oslashsmall Ugravesmall");
  Std("Uacutesmall Ucircumflexsmall Udieresissmall Yacutesmall");
  Std("Thornsmall Ydieresissmall 001.000 001.001 001.002 001.003");
  Std("Black Bold Book Light Medium Regular Roman Semibold");
  ASSERT(nstd = NStd);
  nexp := 0;
  E("0 1 229 230 231 232 233 234 235 236 237 238 13 14 15 99");
  E("239 240 241 242 243 244 245 246 247 248 27 28 249 250 251");
  E("252 253 254 255 256 257 258 259 260 261 262 263 264 265");
  E("266 109 110 267 268 269 270 271 272 273 274 275 276 277");
  E("278 279 280 281 282 283 284 285 286 287 288 289 290 291");
  E("292 293 294 295 296 297 298 299 300 301 302 303 304 305");
  E("306 307 308 309 310 311 312 313 314 315 316 317 318 158");
  E("155 163 319 320 321 322 323 324 325 326 150 164 169 327");
  E("328 329 330 331 332 333 334 335 336 337 338 339 340 341");
  E("342 343 344 345 346 347 348 349 350 351 352 353 354 355");
  E("356 357 358 359 360 361 362 363 364 365 366 367 368 369");
  E("370 371 372 373 374 375 376 377 378");
  ASSERT(nexp = LEN(expert));
  nsub := 0;
  X("0 1 231 232 235 236 237 238 13 14 15 99 239 240 241 242");
  X("243 244 245 246 247 248 27 28 249 250 251 253 254 255 256");
  X("257 258 259 260 261 262 263 264 265 266 109 110 267 268");
  X("269 270 272 300 301 302 305 314 315 158 155 163 320 321");
  X("322 323 324 325 326 150 164 169 327 328 329 330 331 332");
  X("333 334 335 336 337 338 339 340 341 342 343 344 345 346");
  ASSERT(nsub = LEN(expertSubset));
  Afm.otf := Read
END RoffOtf.
