MODULE RoffOtf;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* RoffOtf: an OpenType (CFF) or TrueType font's metrics, read as troff
   and dpost read them, into the tables RoffAfm keeps of a font. Its
   module body makes it RoffAfm's reader of such fonts (RoffAfm.otf),
   so a program that imports it reads them through RoffAfm.Get.

   Ported from heirloom-doctools' troff/troff.d/otf.c (its tables[],
   error, get_offset_table, get_table_directories, get_head, get_OS_2,
   get_post, get_maxp, build_string, get_name, ttfname, get_ttf, the
   standard strings, the Macintosh strings, WGL, getSID, get_CFF,
   get_INDEX, cffoper, get_CFF_Top_DICT_Entry, build_ExtraStrings,
   otfalloc, get_bb, onechar, the Expert charsets, get_CFF_Charset,
   get_ttf_post_1_0, get_ttf_post_2_0, get_ttf_post_2_5, unichar,
   got_mapping, get_ms_unicode_cmap4, get_ms_unicode_cmap12,
   get_ms_unicode_cmap, get_cmap, get_ttf_post_3_0, open_cov, get_cov,
   open_class, get_class, get_left_class, get_value_size, get_x_adj,
   kerninit, kernpair, get_PairValueRecord, get_PairSet,
   get_PairPosFormat1, get_PairPosFormat2, get_GPOS_kern1,
   get_GPOS_kern2, get_Ligature, get_LigatureSet,
   get_LigatureSubstFormat1, add_substitution_pair,
   get_SingleSubstitutionFormat1, get_SingleSubstitutionFormat2,
   get_substitutions, get_lookup, get_LangSys, get_feature,
   get_kern_subtable, get_kern and otfget, and the reading of otfcff
   and otft42, for dpost's SupplyFont: CffTable and Type42), at
   2e9b0c6, under its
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

   otfdump.c, upstream's otf_info, builds otf.c into itself with DUMP
   defined, so that it prints names, widths, kerning pairs and
   substitutions where they are read. Here those places tell
   dumper, which is NIL but in otf_info (PLAN.md, Phase 16.3, #5a),
   so troff and dpost read as before.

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
   - F2: an empty TrueType glyph's box is 0 0 0 0 (GetBB); the C
     reads the next glyph's, or past the end of the file.
   - #2 (chunk 5): a glyph post 3.0 names from cmap, past FFFF, is
     u and its code (Unichar), where the C gives uni and cuts the name
     at 9 characters; a code past 10FFFF is left out (GotMapping).
   - Decision 11, in TrueType: a post 2.5 offset below glyph 0 gives
     no name (SidName), where the C indexes its ExtraStrings below 0;
     format 12 cmap maps only the font's glyphs (Cmap12), where the C
     marks glyphs below 0 and loops forever on a group that ends at
     7FFFFFFF; cmap data outside the file is an error; and post 3.0
     with no glyphs keeps .notdef's name (Post30), which the C writes
     into an array of none.
   - D2 (chunk 6): a single substitution of format 1 adds glyph and
     delta modulo 65536 (Substitutions), where the C adds them as ints.
   - Decision 11, in GSUB, GPOS and kern: a LangSys's required feature
     is read, then its FeatureCount others (LangSys), where the C reads
     ReqFeatureIndex more indexes than it has; a Ligature reads its
     CompCount-1 components, none for 0, where the C's unsigned count
     reads 15, and one whose third component has no name is no
     ligature, where the C reads through NULL (Ligature); a
     substitution of or by a glyph past the font's is left out
     (SubstPair), where the C reads past gid2tr; a feature or lookup
     index past its list is skipped (Feature, Lookups), where the C
     reads past the list; other GSUB or GPOS data outside the file is
     an error, and PairPos format 2's offsets are
     worked out in 64 bits (PairPos2).
   - #3b (chunk 6): GSUB and GPOS of any minor version of 1 are read
     (Features), where the C reads only 1.0.
   - #1a (chunk 6), a feature tag with a space: Afm.AddFeature cuts it at the space
     and finds the feature by the cut name, so its subtables make one
     feature; the C compares the cut name with the whole tag, and so
     makes a new feature for each subtable. *)

IMPORT SYSTEM, Strings, OpenType, Afm := RoffAfm, Dev := RoffDev,
  S := RoffStrings;

CONST
  (* The tables the C looks for: tables[] *)
  Cff = 0; Cmap = 1; Cvt = 2; Fpgm = 3; Gpos = 4; Gsub = 5; Head = 6;
  Hhea = 7; Hmtx = 8; Kern = 9; Loca = 10; Maxp = 11; Name = 12;
  Os2 = 13; Post = 14; Prep = 15; Vhea = 16; Vmtx = 17; Glyf = 18;
  NTables* = 19;
  NStd = 391;  (* CFF's standard strings: nStdStrings *)
  NMac = 258;  (* the Macintosh glyph names: nMacintoshStrings *)
  NWgl = 642;  (* WGL4's names: nWGL *)

TYPE
  Longs = POINTER TO ARRAY OF LONGINT;
  Bools = POINTER TO ARRAY OF BOOLEAN;
  StringList* = POINTER TO ARRAY OF S.String;
  NameList = POINTER TO ARRAY OF Afm.Name;

  (* A Coverage table being read: struct cov. count is its GlyphCount
     (format 1) or RangeCount (format 2); cnt the glyphs or ranges
     read; gid the next glyph of the range, -1 before it. *)
  Coverage = RECORD offset, format, count, cnt, gid: LONGINT END;

  (* A ClassDef table being read: struct class, as Coverage, start
     being format 1's StartGlyph *)
  ClassDef = RECORD offset, format, start, count, cnt, gid: LONGINT END;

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
    (* How a SID is named (getSID's ttf): 0, CFF's standard strings;
       1, Macintosh's names (post 1.0, 2.0 and 2.5); 2, WGL4's (post
       3.0, with a cmap); 3, extra's alone (post 3.0, with none). *)
    ttf: INTEGER;
    (* the names after those, the first nExtra of them in use: the
       String INDEX's, post 2.0's or post 3.0's (ExtraStrings,
       nExtraStrings) *)
    extra: StringList;
    nExtra: LONGINT;
    (* post 3.0: the glyphs cmap has named (got_gid) *)
    gotGid: Bools;
    (* the glyphs (nc), and the SID each was read with, 0 for none,
       kept in 16 bits as the C keeps it: gid2sid *)
    nc: LONGINT;
    gid2sid: Longs;
    (* the long horizontal metrics, 0 until HMetrics has read them; and
       whether the CFF font is CID-keyed, its charset holding CIDs *)
    nhm: LONGINT;
    cid: BOOLEAN;
    (* GSUB, GPOS and kern: the table being read, named by PastEnd;
       each glyph's entry in the font's names, NIL for none
       (nametable); whether GPOS has a pair kerning lookup (got_kern);
       and the offsets of the table's lists (ScriptList, FeatureList,
       LookupList) *)
    cur: INTEGER;
    names: NameList;
    gotKern: BOOLEAN;
    scriptList, featureList, lookupList: LONGINT;
    (* read for dpost to supply the font (Cff, Type42), where the C's a
       is NULL: troff's tables of it are not made *)
    supply: BOOLEAN
  END;

  (* What a lookup's subtables are given to: the lookup's type, the
     subtable's offset, and the feature's tag *)
  SubTable = PROCEDURE (r: Reader; t, o: LONGINT; name-: ARRAY OF CHAR);

  (* A table of a TrueType font that goes into the sfnts of the Type 42
     font dpost makes of it: its tag, place and length, and its kind
     (tables[]'s in_sfnts): 1, copied; 2, head, whose
     checkSumAdjustment is made anew; 3, glyf, whose strings are split
     between glyphs *)
  SfntsTable* = RECORD
    tag*: ARRAY 5 OF CHAR;
    offset*, length*: LONGINT;
    kind*: INTEGER
  END;

  (* What dpost needs of a TrueType font to make a Type 42 font of it:
     otft42's globals. names holds each glyph's name, NIL for none
     (GID2SID), nc of them; loca and locaLength are loca's place and
     length, loca -1 if the font has none. fsType and weight are 0
     if the font has no OS/2 table (decision 11), -1 if it is too
     short to have them; minMem and maxMem are -1 if post hasn't
     them. *)
  Type42Font* = POINTER TO Type42Desc;
  Type42Desc* = RECORD
    unitsPerEm*, locFormat*, nGlyphs*: LONGINT;
    box*: ARRAY 4 OF LONGINT;  (* xMin, yMin, xMax, yMax *)
    fsType*, weight*, minMem*, maxMem*: LONGINT;
    notice*, copyright*: S.String;
    nc*: LONGINT;
    names*: StringList;
    tables*: ARRAY NTables OF SfntsTable;
    nTables*: INTEGER;
    loca*, locaLength*: LONGINT
  END;

  (* What otf_info prints of a font as RoffOtf reads it, where otf.c,
     built into otfdump.c with DUMP, prints it (print): the font's
     name, each named glyph and its width, each kerning pair of named
     glyphs and its kern, and each substitution of a named glyph by
     another, with its feature's tag. Widths and kerns are in the
     device's units (_unitconv). Its methods here print nothing. *)
  Dumper* = POINTER TO DumperDesc;
  DumperDesc* = RECORD END;

VAR
  tags: ARRAY NTables OF ARRAY 5 OF CHAR;  (* by table *)
  (* what is told of the fonts read, as they are read; NIL but in
     otf_info *)
  dumper*: Dumper;
  sfnts: ARRAY NTables OF INTEGER;  (* by table: tables[]'s in_sfnts *)
  (* CFF's standard strings, by SID: StandardStrings *)
  std: ARRAY NStd OF ARRAY 20 OF CHAR;
  nstd, nexp, nsub: INTEGER;  (* the module body's counts *)
  (* The SIDs of the predefined charsets Expert and ExpertSubset, by
     glyph: ExpertCharset, ExpertSubsetCharset *)
  expert: ARRAY 166 OF INTEGER;
  expertSubset: ARRAY 87 OF INTEGER;
  (* The Macintosh glyph names, by index: MacintoshStrings *)
  mac: ARRAY NMac OF ARRAY 20 OF CHAR;
  (* WGL4's characters and names, by index: WGL *)
  wglU: ARRAY NWgl OF LONGINT;
  wglName: ARRAY NWgl OF ARRAY 24 OF CHAR;
  nmac, nwgl: INTEGER;  (* the module body's counts *)

PROCEDURE (d: Dumper) Name*(name-: ARRAY OF CHAR);
END Name;

PROCEDURE (d: Dumper) Char*(name-: ARRAY OF CHAR; width: LONGINT);
END Char;

PROCEDURE (d: Dumper) KernPair*(first-, second-: ARRAY OF CHAR;
    width: LONGINT);
END KernPair;

PROCEDURE (d: Dumper) Substitution*(feature-, first-, second-: ARRAY OF CHAR);
END Substitution;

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
      IF r.supply THEN (* the C's a is NULL *)
      ELSIF n >= 72 THEN
        a.ascender := Afm.Conv(a, SHORT(OpenType.S16(r, o + 68)));
        a.descender := Afm.Conv(a, SHORT(OpenType.S16(r, o + 70)))
      END;
      IF ~r.supply & (n >= 90) THEN  (* B2 *)
        a.xheight := Afm.Conv(a, SHORT(OpenType.U16(r, o + 86)));
        a.capheight := Afm.Conv(a, SHORT(OpenType.U16(r, o + 88)));
        dfl := FALSE
      END
    END
  END;
  IF dfl & ~r.supply THEN a.xheight := 500; a.capheight := 700 END;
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
  VAR a: Afm.Font; i: LONGINT; base: S.String; ps: BOOLEAN;
BEGIN
  a := r.a;
  IF r.supply THEN RETURN END;
  ps := FALSE;
  IF r.psName # NIL THEN
    i := 0;
    WHILE (r.psName[i] # 0X) & (r.psName[i] # " ") DO INC(i) END;
    ps := r.psName[i] = 0X
  END;
  IF ps THEN a.fontname := S.New(r.psName^)
  ELSE
    IF (a.namefont # NIL) & (a.namefont[0] # 0X) THEN base := a.namefont
    ELSE base := a.base
    END;
    a.fontname := S.Concat(base^, ".TTF")
  END;
  IF dumper # NIL THEN dumper.Name(a.fontname^) END
END TtfName;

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

(* SID n's name, or NIL: getSID. In a CID-keyed CFF font, n is a CID,
   which the C looks up as a SID; poroff names it cid and five digits,
   as fontTools does, CID 0 being .notdef (PLAN.md, Phase 5.3, H2). A
   negative n (post 2.5) has no name, where the C reads ExtraStrings,
   NIL then, at n - 258 (decision 11). *)
PROCEDURE SidName(r: Reader; n: LONGINT): S.String;
  VAR d: ARRAY 24 OF CHAR; t: ARRAY 6 OF CHAR; i, k: LONGINT;
BEGIN
  IF r.ttf = 0 THEN
    IF r.cid & (n # 0) THEN
      IntStr(n, d); k := 0;
      FOR i := 0 TO 4 - S.Length(d) DO t[k] := "0"; INC(k) END;
      t[k] := 0X;
      RETURN S.Concat3("cid", t, d)
    END;
    IF (n >= 0) & (n < NStd) THEN RETURN S.New(std[n]) END;
    DEC(n, NStd)
  ELSIF r.ttf = 1 THEN
    IF (n >= 0) & (n < NMac) THEN RETURN S.New(mac[n]) END;
    DEC(n, NMac)
  ELSIF r.ttf = 2 THEN
    IF (n >= 0) & (n < NWgl) THEN RETURN S.New(wglName[n]) END;
    DEC(n, NWgl)
  END;
  IF (n >= 0) & (n < r.nExtra) THEN RETURN S.New(r.extra[n]^) END;
  RETURN NIL
END SidName;

(* The String INDEX's strings: build_ExtraStrings *)
PROCEDURE GetExtra(r: Reader): BOOLEAN;
  VAR c: LONGINT;
BEGIN
  r.extra := NIL; r.nExtra := r.strIx.count;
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

(* TrueType glyph gid's box, from loca and glyf: get_bb. It is 0 0 0 0
   with no loca or glyf; and for an empty glyph (F2), where the C reads
   the next glyph's; and where loca's entries for it, or its box, would
   lie outside loca or glyf (decision 11), where the C reads them
   there, or past the file. *)
PROCEDURE GetBB(r: Reader; gid: LONGINT): Afm.Box;
  VAR B: Afm.Box; o, k, k1, i: LONGINT;
BEGIN
  NEW(B);
  FOR i := 0 TO 3 DO B[i] := 0 END;
  IF (r.pos[Loca] < 0) OR (r.pos[Glyf] < 0) THEN RETURN B END;
  o := r.toff[Loca];
  IF r.locFormat # 0 THEN
    IF (gid + 2) * 4 > r.tlen[Loca] THEN RETURN B END;
    k := OpenType.U32(r, o + 4 * gid); k1 := OpenType.U32(r, o + 4 * gid + 4)
  ELSE
    IF (gid + 2) * 2 > r.tlen[Loca] THEN RETURN B END;
    k := 2 * OpenType.U16(r, o + 2 * gid);
    k1 := 2 * OpenType.U16(r, o + 2 * gid + 2)
  END;
  IF (k1 - k < 10) OR (k1 > r.tlen[Glyf]) THEN RETURN B END;
  o := r.toff[Glyf] + k;
  FOR i := 0 TO 3 DO B[i] := SHORT(OpenType.S16(r, o + 2 + 2 * i)) END;
  RETURN B
END GetBB;

(* Adds glyph gid, of SID sid, to the font, unless it is .notdef at
   another glyph, or past the glyphs, or a SID other than 0 read for it
   already: onechar *)
PROCEDURE OneChar(r: Reader; gid, sid: LONGINT): BOOLEAN;
  VAR o, w, tp: LONGINT; N: S.String; a: Afm.Font; B: Afm.Box;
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
  IF ~r.supply THEN
    N := SidName(r, sid);
    IF N # NIL THEN tp := Afm.MapName(a.dev, N^, a.spec) ELSE tp := 0 END;
    IF r.ttf # 0 THEN B := GetBB(r, gid) ELSE B := NIL END;
    IF (dumper # NIL) & (N # NIL) THEN
      dumper.Char(N^, Afm.Conv(a, SHORT(w)))
    END;
    Afm.AddChar(a, SHORT(gid), SHORT(tp), 0, SHORT(w), B, N, a.spec,
      SHORT(gid))
  END;
  r.gid2sid[gid] := sid MOD 10000H;
  RETURN TRUE
END OneChar;

(* Makes the font's tables for n glyphs: otfalloc. Here and below, an
   array sized by the font has one entry more than it needs, since
   poc allocates no empty array, and a font may have no glyphs. *)
PROCEDURE Alloc(r: Reader; n: LONGINT);
  VAR i: LONGINT;
BEGIN
  r.nc := n;
  NEW(r.gid2sid, n + 1);
  FOR i := 0 TO n - 1 DO r.gid2sid[i] := 0 END;
  IF ~r.supply THEN
    Afm.Alloc(r.a, SHORT(n));
    NEW(r.a.gid2tr, n + 1);
    FOR i := 0 TO n - 1 DO r.a.gid2tr[i].ch1 := 0; r.a.gid2tr[i].ch2 := 0 END
  END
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
  IF dumper # NIL THEN dumper.Name(a.fontname^) END;
  IF r.charIx.count = 0 THEN RETURN Fail(r, "no characters in font") END;
  Alloc(r, r.charIx.count);
  IF ~(CidKeyed(r, r.cid) & Charset(r)) THEN RETURN FALSE END;
  Afm.Remap(a);
  RETURN TRUE
END GetCff;

(* c in hexadecimal, in at least min digits, as the C's %0*X of an int *)
PROCEDURE Hex(c: LONGINT; min: INTEGER; VAR s: ARRAY OF CHAR);
  VAR d: ARRAY 16 OF CHAR; i, k: INTEGER;
BEGIN
  c := c MOD 100000000H; i := 0;
  REPEAT
    IF c MOD 16 < 10 THEN d[i] := CHR(ORD("0") + SHORT(c MOD 16))
    ELSE d[i] := CHR(ORD("A") - 10 + SHORT(c MOD 16))
    END;
    c := c DIV 16; INC(i)
  UNTIL (c = 0) & (i >= min);
  k := 0;
  WHILE i > 0 DO DEC(i); s[k] := d[i]; INC(k) END;
  s[k] := 0X
END Hex;

(* post 1.0: the glyphs are Macintosh's, in its order: get_ttf_post_1_0 *)
PROCEDURE Post10(r: Reader): BOOLEAN;
  VAR i: LONGINT; ok: BOOLEAN;
BEGIN
  Alloc(r, r.nGlyphs);
  ok := TRUE; i := 0;
  WHILE ok & (i < r.nGlyphs) DO ok := OneChar(r, i, i); INC(i) END;
  RETURN ok
END Post10;

(* post 2.0: each glyph's index, of a Macintosh name or, from 258, of
   one of the Pascal strings after them, read to the table's end:
   get_ttf_post_2_0 *)
PROCEDURE Post20(r: Reader): BOOLEAN;
  VAR o, e, n, nNew, i, j, l, p: LONGINT; s: S.String; ok: BOOLEAN;
BEGIN
  o := r.toff[Post]; e := o + r.tlen[Post];
  n := OpenType.U16(r, o + 32);
  IF r.bad THEN RETURN PastEnd(r, Post) END;
  IF 34 + 2 * n > r.tlen[Post] THEN
    RETURN Fail(r, "numberOfGlyphs value in post table too large")
  END;
  Alloc(r, n);
  nNew := 0;
  FOR i := 0 TO n - 1 DO
    j := OpenType.U16(r, o + 34 + 2 * i);
    IF j - 258 >= nNew THEN nNew := j - 258 + 1 END
  END;
  NEW(r.extra, nNew + 1);
  p := o + 34 + 2 * n; i := 0;
  LOOP
    IF (i >= nNew) OR (p >= e) THEN EXIT END;
    l := OpenType.U8(r, p); INC(p);
    IF p + l > e THEN EXIT END;
    NEW(s, l + 1);
    FOR j := 0 TO l - 1 DO s[j] := CHR(OpenType.U8(r, p + j)) END;
    s[l] := 0X; INC(p, l);
    r.extra[i] := s; INC(i)
  END;
  r.nExtra := i;
  ok := TRUE; i := 0;
  WHILE ok & (i < n) DO
    ok := OneChar(r, i, OpenType.U16(r, o + 34 + 2 * i)); INC(i)
  END;
  RETURN ok
END Post20;

(* post 2.5: each glyph's Macintosh name, at an offset from it:
   get_ttf_post_2_5 *)
PROCEDURE Post25(r: Reader): BOOLEAN;
  VAR o, n, i: LONGINT; ok: BOOLEAN;
BEGIN
  o := r.toff[Post];
  n := OpenType.U16(r, o + 32);
  IF r.bad THEN RETURN PastEnd(r, Post) END;
  IF 34 + n > r.tlen[Post] THEN
    RETURN Fail(r, "numberOfGlyphs value in post table too large")
  END;
  Alloc(r, n);
  ok := TRUE; i := 0;
  WHILE ok & (i < n) DO
    ok := OneChar(r, i, i + OpenType.S8(r, o + 34 + i)); INC(i)
  END;
  RETURN ok
END Post25;

(* Adds glyph gid, which cmap maps to c, by WGL4's name for c, or else
   by the Adobe Glyph List's: uni and four hexadecimal digits up to
   FFFF, u and five or six past it: unichar. The C gives uni and the
   digits for every c, and cuts the name at 9 characters (PLAN.md,
   Phase 5.3, chunk 5, #2). *)
PROCEDURE Unichar(r: Reader; gid, c: LONGINT): BOOLEAN;
  VAR i: LONGINT; h: ARRAY 16 OF CHAR; s: S.String;
BEGIN
  i := 0;
  WHILE (i < NWgl) & (wglU[i] # c) DO INC(i) END;
  IF i < NWgl THEN RETURN OneChar(r, gid, i) END;
  IF r.extra = NIL THEN NEW(r.extra, r.nc + 1) END;
  Hex(c, 4, h);
  IF c > 0FFFFH THEN s := S.Concat("u", h) ELSE s := S.Concat("uni", h) END;
  r.extra[r.nExtra] := s; INC(r.nExtra);
  RETURN OneChar(r, gid, NWgl + r.nExtra - 1)
END Unichar;

(* cmap maps c to gid: with addchar, the glyph is named for the first
   c that maps to it (post 3.0); else c is the Unicode character of
   the glyph's troff characters: got_mapping. A c past 10FFFF, which
   is no Unicode character, is left out, so a glyph mapped only from
   one is named as unmapped, index0x (#2); the C maps it. *)
PROCEDURE GotMapping(r: Reader; c, gid: LONGINT; addchar: BOOLEAN): BOOLEAN;
  VAR a: Afm.Font; u: INTEGER;
BEGIN
  a := r.a;
  IF (gid < r.nc) & (c >= 0) & (c <= 10FFFFH) THEN
    IF addchar THEN
      IF ~r.gotGid[gid] THEN
        r.gotGid[gid] := TRUE;
        RETURN Unichar(r, gid, c)
      END
    ELSE
      u := SHORT(Int32(c));
      Afm.AddUnitab(a, a.gid2tr[gid].ch1, u);
      Afm.AddUnitab(a, a.gid2tr[gid].ch2, u)
    END
  END;
  RETURN TRUE
END GotMapping;

(* cmap's format 4 subtable, at o: get_ms_unicode_cmap4. A glyph index
   past the table's end is skipped, as in the C; the segments' arrays
   are read only from inside the file (decision 11). *)
PROCEDURE Cmap4(r: Reader; o: LONGINT; addchar: BOOLEAN): BOOLEAN;
  VAR n, endCount, startCount, idDelta, idRangeOffset, i, s, e, d, ro, c, x,
    gid, end: LONGINT; ok: BOOLEAN;
BEGIN
  end := r.toff[Cmap] + r.tlen[Cmap];
  n := OpenType.U16(r, o + 6) DIV 2;
  IF r.bad THEN RETURN PastEnd(r, Cmap) END;
  endCount := o + 14;
  startCount := endCount + 2 * n + 2;
  idDelta := startCount + 2 * n;
  idRangeOffset := idDelta + 2 * n;
  ok := TRUE; i := 0;
  WHILE ok & (i < n) DO
    s := OpenType.U16(r, startCount + 2 * i);
    e := OpenType.U16(r, endCount + 2 * i);
    d := OpenType.U16(r, idDelta + 2 * i);
    ro := OpenType.U16(r, idRangeOffset + 2 * i);
    IF r.bad THEN RETURN PastEnd(r, Cmap) END;
    c := s;
    WHILE ok & (c <= e) DO
      gid := 0;
      IF ro # 0 THEN
        x := ro + 2 * (c - s) + idRangeOffset + 2 * i;
        IF x + 1 < end THEN
          gid := OpenType.U16(r, x);
          IF r.bad THEN RETURN PastEnd(r, Cmap) END;
          IF gid # 0 THEN gid := (gid + d) MOD 10000H END
        END
      ELSE
        gid := (c + d) MOD 10000H
      END;
      IF gid # 0 THEN ok := GotMapping(r, c, gid, addchar) END;
      INC(c)
    END;
    INC(i)
  END;
  RETURN ok
END Cmap4;

(* cmap's format 12 subtable, at o: get_ms_unicode_cmap12. The C takes
   each group's codes and glyph as ints, with nothing to keep a glyph
   from being negative (it marks it got before got_gid) or a code from
   running past the largest int; here only the group's glyphs from 0
   to the last glyph are mapped, the rest being skipped by got_mapping
   (decision 11). *)
PROCEDURE Cmap12(r: Reader; o: LONGINT; addchar: BOOLEAN): BOOLEAN;
  VAR n, i, start, end, first, lo, hi, gid: LONGINT; ok: BOOLEAN;
BEGIN
  n := Int32(OpenType.U32(r, o + 12));
  IF r.bad THEN RETURN PastEnd(r, Cmap) END;
  INC(o, 16);
  ok := TRUE; i := 0;
  WHILE ok & (i < n) DO
    start := Int32(OpenType.U32(r, o));
    end := Int32(OpenType.U32(r, o + 4));
    first := Int32(OpenType.U32(r, o + 8));
    IF r.bad THEN RETURN PastEnd(r, Cmap) END;
    IF start <= end THEN
      lo := first; hi := first + (end - start);
      IF lo < 0 THEN lo := 0 END;
      IF hi >= r.nc THEN hi := r.nc - 1 END;
      gid := lo;
      WHILE ok & (gid <= hi) DO
        ok := GotMapping(r, start + (gid - first), gid, addchar); INC(gid)
      END
    END;
    INC(o, 12); INC(i)
  END;
  RETURN ok
END Cmap12;

(* The font's Unicode cmap: (3, 10) if it has one, else the first of
   (3, 0), (3, 1) and (0, any), in format 4 or 12: get_cmap. With
   addchar, it names the glyphs (post 3.0), and having no cmap is an
   error; got is whether the subtable was read. *)
PROCEDURE GetCmap(r: Reader; addchar: BOOLEAN; VAR got: BOOLEAN): BOOLEAN;
  VAR o, n, i, platform, encoding, want, fmt: LONGINT;
BEGIN
  got := FALSE;
  IF r.pos[Cmap] < 0 THEN
    IF addchar THEN RETURN Fail(r, "no cmap table") END;
    RETURN TRUE
  END;
  o := r.toff[Cmap];
  n := OpenType.U16(r, o);
  IF r.bad THEN RETURN PastEnd(r, Cmap) END;
  IF n # 0 THEN
    IF addchar THEN
      RETURN Fail(r, "can only handle version 0 cmap tables")
    END;
    RETURN TRUE
  END;
  n := OpenType.U16(r, o + 2);
  IF r.bad THEN RETURN PastEnd(r, Cmap) END;
  IF 4 + 8 * n > r.tlen[Cmap] THEN
    IF addchar THEN
      RETURN Fail(r, "cmap table too small for values inside")
    END;
    RETURN TRUE
  END;
  IF addchar THEN Alloc(r, r.nGlyphs) END;
  want := -1;
  FOR i := 0 TO n - 1 DO
    platform := OpenType.U16(r, o + 4 + 8 * i);
    encoding := OpenType.U16(r, o + 4 + 8 * i + 2);
    IF (platform = 3) & (encoding = 10)
      OR (want < 0) & ((platform = 3) & ((encoding = 0) OR (encoding = 1))
        OR (platform = 0))
    THEN
      want := i
    END
  END;
  IF want >= 0 THEN
    INC(o, Int32(OpenType.U32(r, o + 4 + 8 * want + 4)));
    fmt := OpenType.U16(r, o);
    IF r.bad THEN RETURN PastEnd(r, Cmap) END;
    IF fmt = 4 THEN got := TRUE; RETURN Cmap4(r, o, addchar)
    ELSIF fmt = 12 THEN got := TRUE; RETURN Cmap12(r, o, addchar)
    END
  END;
  RETURN TRUE
END GetCmap;

(* "index0x" and n in hexadecimal, from 2 digits *)
PROCEDURE IndexName(n: LONGINT): S.String;
  VAR h: ARRAY 16 OF CHAR;
BEGIN
  Hex(n, 2, h);
  RETURN S.Concat("index0x", h)
END IndexName;

(* post 3.0: the glyphs are named by cmap, from WGL4's names or as
   uniXXXX, and those it doesn't map index0x and the glyph; with no
   cmap subtable to read, all are: get_ttf_post_3_0 *)
PROCEDURE Post30(r: Reader): BOOLEAN;
  VAR i: LONGINT; got, ok: BOOLEAN;
BEGIN
  r.ttf := 2;
  NEW(r.gotGid, r.nGlyphs + 1);
  FOR i := 0 TO r.nGlyphs - 1 DO r.gotGid[i] := FALSE END;
  IF ~GetCmap(r, TRUE, got) THEN RETURN FALSE END;
  ok := TRUE;
  IF ~got THEN
    r.ttf := 3;
    (* the spare entry holds .notdef when there are no glyphs, where
       the C writes it past its ExtraStrings (decision 11) *)
    NEW(r.extra, r.nGlyphs + 1);
    r.extra[0] := S.New(".notdef"); r.nExtra := 1;
    ok := OneChar(r, 0, 0); i := 1;
    WHILE ok & (i < r.nGlyphs) DO
      r.extra[i] := IndexName(i); INC(r.nExtra);
      ok := OneChar(r, i, i); INC(i)
    END
  ELSE
    IF r.extra = NIL THEN NEW(r.extra, r.nGlyphs + 1) END;
    i := 0;
    WHILE ok & (i < r.nGlyphs) DO
      IF ~r.gotGid[i] THEN
        r.extra[r.nExtra] := IndexName(i); INC(r.nExtra);
        ok := OneChar(r, i, NWgl + r.nExtra - 1)
      END;
      INC(i)
    END
  END;
  r.gotGid := NIL;
  RETURN ok
END Post30;

(* A TrueType font's glyphs, by its post table's version: get_ttf *)
PROCEDURE GetTtf(r: Reader): BOOLEAN;
  VAR v: LONGINT; m, n: ARRAY 24 OF CHAR; s, t: S.String; ok: BOOLEAN;
BEGIN
  IF r.pos[Post] < 0 THEN RETURN Fail(r, "no post table") END;
  v := OpenType.U32(r, r.toff[Post]);
  IF r.bad THEN RETURN PastEnd(r, Post) END;
  IF (v = 10000H) OR (v = 20000H) OR (v = 25000H) OR (v = 30000H) THEN
    TtfName(r);
    IF v = 10000H THEN ok := Post10(r)
    ELSIF v = 20000H THEN ok := Post20(r)
    ELSIF v = 25000H THEN ok := Post25(r)
    ELSE ok := Post30(r)
    END;
    IF ok & ~r.supply THEN Afm.Remap(r.a) END;
    RETURN ok
  END;
  (* the C's Version is an int, so a version from 8000H is negative *)
  IF v >= 80000000H THEN DEC(v, 100000000H) END;
  IntStr(v DIV 10000H, m); IntStr(v MOD 10000H DIV 1000H, n);
  s := S.Concat3("cannot handle TrueType fonts with version ", m, ".");
  t := S.Concat3(s^, n, " post table");
  RETURN Fail(r, t^)
END GetTtf;

(* GSUB, GPOS and kern, read troff's way only. Offsets are followed as
   the C follows them, with no check against their table's length, and
   a read outside the file stops the reading; the table's reader then
   reports it, "table TAG extends past end of file" (decision 11), TAG
   being r.cur's. Every loop stops at such a read. *)

(* Glyph gid's name, or NIL: GID2SID *)
PROCEDURE GidSid(r: Reader; gid: LONGINT): S.String;
BEGIN
  IF (gid < 0) OR (gid >= r.nc) THEN RETURN NIL END;
  RETURN SidName(r, r.gid2sid[gid])
END GidSid;

(* Whether glyph gid's name is one character long *)
PROCEDURE OneLetter(s: S.String): BOOLEAN;
BEGIN
  RETURN (s # NIL) & (s[0] # 0X) & (s[1] = 0X)
END OneLetter;

(* Whether glyph gid is named n or m *)
PROCEDURE Named(r: Reader; gid: LONGINT; n, m: ARRAY OF CHAR): BOOLEAN;
  VAR s: S.String;
BEGIN
  s := GidSid(r, gid);
  RETURN (s # NIL) & ((s^ = n) OR (s^ = m))
END Named;

(* The four bytes at o, as a string, cut at a 0X as the C's are *)
PROCEDURE ReadTag(r: Reader; o: LONGINT; VAR t: ARRAY OF CHAR);
  VAR i: INTEGER;
BEGIN
  FOR i := 0 TO 3 DO t[i] := CHR(OpenType.U8(r, o + i)) END;
  t[4] := 0X
END ReadTag;

(* Opens the Coverage table at o: FALSE for a format other than 1 and
   2: open_cov *)
PROCEDURE OpenCov(r: Reader; o: LONGINT; VAR c: Coverage): BOOLEAN;
BEGIN
  c.offset := o; c.cnt := 0; c.gid := -1;
  c.format := OpenType.U16(r, o);
  IF (c.format # 1) & (c.format # 2) THEN RETURN FALSE END;
  c.count := OpenType.U16(r, o + 2);
  RETURN TRUE
END OpenCov;

(* c's next glyph, or -1 after its last: get_cov. As in the C, a range
   that ends before it starts gives its start. *)
PROCEDURE NextCov(r: Reader; VAR c: Coverage): LONGINT;
  VAR start, end, g: LONGINT;
BEGIN
  g := -1;
  IF c.format = 1 THEN
    IF c.cnt < c.count THEN
      g := OpenType.U16(r, c.offset + 4 + 2 * c.cnt); INC(c.cnt)
    END
  ELSE
    WHILE (g < 0) & ~r.bad & (c.cnt < c.count) DO
      start := OpenType.U16(r, c.offset + 4 + 6 * c.cnt);
      end := OpenType.U16(r, c.offset + 4 + 6 * c.cnt + 2);
      IF c.gid > end THEN
        c.gid := -1; INC(c.cnt)
      ELSE
        IF c.gid < start THEN c.gid := start END;
        g := c.gid; INC(c.gid)
      END
    END
  END;
  IF r.bad THEN g := -1 END;
  RETURN g
END NextCov;

(* Opens the ClassDef table at o: FALSE for a format other than 1 and
   2: open_class *)
PROCEDURE OpenClass(r: Reader; o: LONGINT; VAR c: ClassDef): BOOLEAN;
BEGIN
  c.offset := o; c.cnt := 0; c.gid := -1;
  c.format := OpenType.U16(r, o);
  IF c.format = 1 THEN
    c.start := OpenType.U16(r, o + 2); c.count := OpenType.U16(r, o + 4)
  ELSIF c.format = 2 THEN
    c.count := OpenType.U16(r, o + 2)
  ELSE
    RETURN FALSE
  END;
  RETURN TRUE
END OpenClass;

(* c's next glyph in g and its class in v, g -1 after its last:
   get_class *)
PROCEDURE NextClass(r: Reader; VAR c: ClassDef; VAR g, v: LONGINT);
  VAR start, end: LONGINT;
BEGIN
  g := -1; v := -1;
  IF c.format = 1 THEN
    IF c.cnt < c.count THEN
      g := c.start + c.cnt;
      v := OpenType.U16(r, c.offset + 6 + 2 * c.cnt); INC(c.cnt)
    END
  ELSE
    WHILE (g < 0) & ~r.bad & (c.cnt < c.count) DO
      start := OpenType.U16(r, c.offset + 4 + 6 * c.cnt);
      end := OpenType.U16(r, c.offset + 4 + 6 * c.cnt + 2);
      IF c.gid > end THEN
        c.gid := -1; INC(c.cnt)
      ELSE
        IF c.gid < start THEN c.gid := start END;
        g := c.gid; INC(c.gid);
        v := OpenType.U16(r, c.offset + 4 + 6 * c.cnt + 4)
      END
    END
  END;
  IF r.bad THEN g := -1 END
END NextClass;

(* Glyph gid's class in c, 0 if c gives it none: get_left_class. As in
   the C, format 2's ranges are taken to be in order. *)
PROCEDURE LeftClass(r: Reader; VAR c: ClassDef; gid: LONGINT): LONGINT;
  VAR g, i, o, start, end: LONGINT;
BEGIN
  IF c.format = 1 THEN
    g := gid - c.start;
    IF (g >= 0) & (g < c.count) THEN
      RETURN OpenType.U16(r, c.offset + 6 + 2 * g)
    END
  ELSE
    i := 0;
    WHILE ~r.bad & (i < c.count) DO
      o := c.offset + 4 + 6 * i;
      start := OpenType.U16(r, o); end := OpenType.U16(r, o + 2);
      IF gid < start THEN RETURN 0
      ELSIF gid <= end THEN RETURN OpenType.U16(r, o + 4)
      END;
      INC(i)
    END
  END;
  RETURN 0
END LeftClass;

(* The bytes of a pair's two value records, by their formats:
   get_value_size *)
PROCEDURE ValueSize(f1, f2: LONGINT): LONGINT;
  VAR i, sz: LONGINT;
BEGIN
  sz := 0;
  FOR i := 0 TO 15 DO
    IF ODD(f1) THEN INC(sz, 2) END;
    IF ODD(f2) THEN INC(sz, 2) END;
    f1 := f1 DIV 2; f2 := f2 DIV 2
  END;
  RETURN sz
END ValueSize;

(* The value record at o's XPlacement and XAdvance, added, by its
   format f: get_x_adj *)
PROCEDURE XAdj(r: Reader; f, o: LONGINT): LONGINT;
  VAR x: LONGINT;
BEGIN
  x := 0;
  IF ODD(f) THEN x := OpenType.S16(r, o); INC(o, 2) END;
  IF ODD(f DIV 2) THEN INC(o, 2) END;
  IF ODD(f DIV 4) THEN INC(x, OpenType.S16(r, o)) END;
  RETURN x
END XAdj;

(* Kerns glyph first then glyph second by x, in the font's units, as
   each pair of their troff characters: kernpair *)
PROCEDURE KernPair(r: Reader; first, second, x: LONGINT);
  VAR n1, n2: Afm.Name; k, i, j: INTEGER; s1, s2: S.String;
BEGIN
  IF x = 0 THEN RETURN END;
  IF dumper # NIL THEN
    (* told before troff's check that the kern isn't 0 in its units *)
    s1 := GidSid(r, first); s2 := GidSid(r, second);
    IF (s1 # NIL) & (s2 # NIL) THEN
      dumper.KernPair(s1^, s2^, Afm.Conv(r.a, SHORT(x)))
    END
  END;
  k := Afm.Conv(r.a, SHORT(x));
  IF (k = 0) OR (first < 0) OR (first >= r.nc) OR (second < 0)
    OR (second >= r.nc)
  THEN
    RETURN
  END;
  n1 := r.names[first]; n2 := r.names[second];
  IF (n1 = NIL) OR (n2 = NIL) THEN RETURN END;
  FOR i := 0 TO 1 DO
    FOR j := 0 TO 1 DO
      IF (n1.fival[i] # Afm.NoCode) & (n2.fival[j] # Afm.NoCode) THEN
        Afm.AddKernPair(r.a, n1.fival[i], n2.fival[j], k)
      END
    END
  END
END KernPair;

(* The PairSet at o, of glyph first: get_PairSet, get_PairValueRecord *)
PROCEDURE PairSet(r: Reader; first, f1, sz, o: LONGINT);
  VAR n, i, p: LONGINT;
BEGIN
  n := OpenType.U16(r, o); i := 0;
  WHILE ~r.bad & (i < n) DO
    p := o + 2 + (2 + sz) * i;
    KernPair(r, first, OpenType.U16(r, p), XAdj(r, f1, p + 2));
    INC(i)
  END
END PairSet;

(* The pairs of glyphs of the PairPos subtable at o, format 1:
   get_PairPosFormat1 *)
PROCEDURE PairPos1(r: Reader; o: LONGINT);
  VAR c: Coverage; f1, f2, n, i, first: LONGINT;
BEGIN
  IF ~OpenCov(r, o + OpenType.U16(r, o + 2), c) THEN RETURN END;
  f1 := OpenType.U16(r, o + 4); f2 := OpenType.U16(r, o + 6);
  n := OpenType.U16(r, o + 8); i := 0;
  WHILE ~r.bad & (i < n) DO
    first := NextCov(r, c);
    IF first < 0 THEN RETURN END;
    PairSet(r, first, f1, ValueSize(f1, f2),
      o + OpenType.U16(r, o + 10 + 2 * i));
    INC(i)
  END
END PairPos1;

(* The pairs of classes of the PairPos subtable at o, format 2: each
   glyph of its coverage, by its class in ClassDef1, then each glyph
   of ClassDef2 that has a class below Class2Count: get_PairPosFormat2.
   Its offsets are worked out in 64 bits, where the C's int can
   overflow and read outside the file. *)
PROCEDURE PairPos2(r: Reader; o: LONGINT);
  VAR c: Coverage; c1, c2: ClassDef; f1, f2, n1, n2, sz, n, g, v, i: LONGINT;
    g2, v2, t: Longs;
BEGIN
  IF ~OpenCov(r, o + OpenType.U16(r, o + 2), c) THEN RETURN END;
  f1 := OpenType.U16(r, o + 4); f2 := OpenType.U16(r, o + 6);
  n1 := OpenType.U16(r, o + 12); n2 := OpenType.U16(r, o + 14);
  sz := ValueSize(f1, f2);
  IF OpenClass(r, o + OpenType.U16(r, o + 8), c1)
    & OpenClass(r, o + OpenType.U16(r, o + 10), c2)
  THEN
    NEW(g2, 128); NEW(v2, 128); n := 0;
    LOOP
      NextClass(r, c2, g, v);
      IF g < 0 THEN EXIT END;
      IF v < n2 THEN
        IF n = LEN(g2^) THEN
          NEW(t, 2 * n); FOR i := 0 TO n - 1 DO t[i] := g2[i] END; g2 := t;
          NEW(t, 2 * n); FOR i := 0 TO n - 1 DO t[i] := v2[i] END; v2 := t
        END;
        g2[n] := g; v2[n] := v; INC(n)
      END
    END;
    LOOP
      g := NextCov(r, c);
      IF g < 0 THEN EXIT END;
      v := LeftClass(r, c1, g);
      IF v < n1 THEN
        i := 0;
        WHILE ~r.bad & (i < n) DO
          KernPair(r, g, g2[i], XAdj(r, f1, o + 16 + v * n2 * sz + v2[i] * sz));
          INC(i)
        END
      END
    END
  END
END PairPos2;

(* A subtable of a kern lookup (type 2) of GPOS, if of format 1:
   get_GPOS_kern1 *)
PROCEDURE GposKern1(r: Reader; t, o: LONGINT; name-: ARRAY OF CHAR);
BEGIN
  r.gotKern := TRUE;
  IF OpenType.U16(r, o) = 1 THEN PairPos1(r, o) END
END GposKern1;

(* The same, if of format 2: get_GPOS_kern2 *)
PROCEDURE GposKern2(r: Reader; t, o: LONGINT; name-: ARRAY OF CHAR);
BEGIN
  r.gotKern := TRUE;
  IF OpenType.U16(r, o) = 2 THEN PairPos2(r, o) END
END GposKern2;

(* The Ligature table at o, of glyph first: the font's ff, fi, fl, ffi
   and ffl ligatures, by the glyphs' names: get_Ligature. Up to 15
   components are read, as the C reads them, and none for a
   CompCount of 0, where the C's unsigned count reads 15; and a third
   component with no name is no ligature, where the C reads through
   NULL (decision 11). *)
PROCEDURE Ligature(r: Reader; first, o: LONGINT);
  VAR lig, n, k, i: LONGINT; comp: ARRAY 16 OF LONGINT; s: S.String;
    l: SET;
BEGIN
  lig := OpenType.U16(r, o); n := OpenType.U16(r, o + 2);
  k := n - 1;
  IF k > 15 THEN k := 15 END;
  FOR i := 0 TO k - 1 DO comp[i] := OpenType.U16(r, o + 4 + 2 * i) END;
  IF r.bad OR (n < 2) OR ~Named(r, first, "f", "f") THEN RETURN END;
  s := GidSid(r, comp[0]); l := r.a.ligatures;
  IF OneLetter(s) THEN
    IF s[0] = "f" THEN
      IF n = 2 THEN
        IF Named(r, lig, "ff", "f_f") THEN INCL(l, Dev.LFF) END
      ELSIF n = 3 THEN
        s := GidSid(r, comp[1]);
        IF ~OneLetter(s) THEN
        ELSIF s[0] = "i" THEN
          IF Named(r, lig, "ffi", "f_f_i") THEN INCL(l, Dev.LFFI) END
        ELSIF s[0] = "l" THEN
          IF Named(r, lig, "ffl", "f_f_l") THEN INCL(l, Dev.LFFL) END
        END
      END
    ELSIF (s[0] = "i") & (n = 2) THEN
      IF Named(r, lig, "fi", "f_i") THEN INCL(l, Dev.LFI) END
    ELSIF (s[0] = "l") & (n = 2) THEN
      IF Named(r, lig, "fl", "f_l") THEN INCL(l, Dev.LFL) END
    END
  END;
  r.a.ligatures := l
END Ligature;

(* The LigatureSet at o, of glyph first: get_LigatureSet *)
PROCEDURE LigatureSet(r: Reader; first, o: LONGINT);
  VAR n, i: LONGINT;
BEGIN
  n := OpenType.U16(r, o); i := 0;
  WHILE ~r.bad & (i < n) DO
    Ligature(r, first, o + OpenType.U16(r, o + 2 + 2 * i)); INC(i)
  END
END LigatureSet;

(* A subtable of a liga lookup (type 4) of GSUB, if of format 1:
   get_LigatureSubstFormat1 *)
PROCEDURE Liga(r: Reader; t, o: LONGINT; name-: ARRAY OF CHAR);
  VAR c: Coverage; n, i, first: LONGINT;
BEGIN
  IF (OpenType.U16(r, o) # 1)
    OR ~OpenCov(r, o + OpenType.U16(r, o + 2), c)
  THEN
    RETURN
  END;
  n := OpenType.U16(r, o + 4); i := 0;
  WHILE ~r.bad & (i < n) DO
    first := NextCov(r, c);
    IF first < 0 THEN RETURN END;
    LigatureSet(r, first, o + OpenType.U16(r, o + 6 + 2 * i));
    INC(i)
  END
END Liga;

(* Adds to f the substitution of glyph g1 by glyph g2, as each pair of
   their troff characters, unless either is glyph 0: add_substitution_pair.
   A glyph past the font's has none, where the C reads past gid2tr
   (decision 11). *)
PROCEDURE SubstPair(r: Reader; f: Afm.Feature; g1, g2: LONGINT);
  VAR p, q: Afm.CharPair; s1, s2: S.String;
BEGIN
  IF (g1 = 0) OR (g2 = 0) OR (g1 >= r.nc) OR (g2 >= r.nc) THEN RETURN END;
  IF dumper # NIL THEN
    (* a glyph with no name is not told, where the C prints NULL *)
    s1 := GidSid(r, g1); s2 := GidSid(r, g2);
    IF (s1 # NIL) & (s2 # NIL) THEN dumper.Substitution(f.name^, s1^, s2^) END
  END;
  p := r.a.gid2tr[g1]; q := r.a.gid2tr[g2];
  IF p.ch1 # 0 THEN
    IF q.ch1 # 0 THEN Afm.AddPair(f, p.ch1, q.ch1) END;
    IF q.ch2 # 0 THEN Afm.AddPair(f, p.ch1, q.ch2) END
  END;
  IF p.ch2 # 0 THEN
    IF q.ch1 # 0 THEN Afm.AddPair(f, p.ch2, q.ch1) END;
    IF q.ch2 # 0 THEN Afm.AddPair(f, p.ch2, q.ch2) END
  END
END SubstPair;

(* A single substitution subtable (lookup type 1) of GSUB, of feature
   name, of format 1 or 2: get_substitutions,
   get_SingleSubstitutionFormat1, get_SingleSubstitutionFormat2. In
   format 1, glyph and delta are added modulo 65536, as the
   specification says (D2), where the C adds them as ints. *)
PROCEDURE Substitutions(r: Reader; t, o: LONGINT; name-: ARRAY OF CHAR);
  VAR c: Coverage; f: Afm.Feature; format, delta, n, i, g, d: LONGINT;
BEGIN
  format := OpenType.U16(r, o);
  IF (t # 1) OR (format # 1) & (format # 2)
    OR ~OpenCov(r, o + OpenType.U16(r, o + 2), c)
  THEN
    RETURN
  END;
  n := OpenType.U16(r, o + 4);  (* DeltaGlyphID, or GlyphCount *)
  f := Afm.AddFeature(r.a, name);
  IF format = 1 THEN
    delta := n;
    LOOP
      g := NextCov(r, c);
      IF g < 0 THEN EXIT END;
      d := (g + delta) MOD 10000H;
      IF d < r.nc THEN SubstPair(r, f, g, d) END
    END
  ELSE
    i := 0;
    WHILE ~r.bad & (i < n) DO
      g := NextCov(r, c);
      IF g < 0 THEN RETURN END;
      SubstPair(r, f, g, OpenType.U16(r, o + 6 + 2 * i));
      INC(i)
    END
  END
END Substitutions;

(* The lookups of the Feature table at o, of tag name: each subtable
   of each of type type (any, if type < 0), given to sub: get_lookup.
   An index past the LookupList's count is skipped, where the C reads
   past the list, and then perhaps past the file (decision 11). *)
PROCEDURE Lookups(r: Reader; o, type: LONGINT; name-: ARRAY OF CHAR;
  sub: SubTable);
  VAR n, i, m, j, x, y, t: LONGINT;
BEGIN
  n := OpenType.U16(r, o + 2); i := 0;
  WHILE ~r.bad & (i < n) DO
    x := OpenType.U16(r, o + 4 + 2 * i);
    IF x < OpenType.U16(r, r.lookupList) THEN
      y := r.lookupList + OpenType.U16(r, r.lookupList + 2 + 2 * x);
      t := OpenType.U16(r, y);
      IF (t = type) OR (type < 0) THEN
        m := OpenType.U16(r, y + 4); j := 0;
        WHILE ~r.bad & (j < m) DO
          sub(r, t, y + OpenType.U16(r, y + 6 + 2 * j), name); INC(j)
        END
      END
    END;
    INC(i)
  END
END Lookups;

(* Feature x of the FeatureList, if its tag is name, or for any tag if
   name is "": the inside of get_LangSys's loop. An x past the
   FeatureList's count is skipped, where the C reads past the list, and
   then perhaps past the file (decision 11). *)
PROCEDURE Feature(r: Reader; x: LONGINT; name-: ARRAY OF CHAR;
  type: LONGINT; sub: SubTable);
  VAR o: LONGINT; nb: ARRAY 5 OF CHAR;
BEGIN
  IF x >= OpenType.U16(r, r.featureList) THEN RETURN END;
  o := r.featureList + 2 + 6 * x;
  ReadTag(r, o, nb);
  IF (name = "") OR (nb = name) THEN
    Lookups(r, r.featureList + OpenType.U16(r, o + 4), type, nb, sub)
  END
END Feature;

(* The features of the LangSys table at o: get_LangSys. Its required
   feature, if it has one, is read, and then its FeatureCount others,
   as the specification means, where the C reads ReqFeatureIndex more
   than FeatureCount indexes, and so past them (decision 11). *)
PROCEDURE LangSys(r: Reader; o: LONGINT; name-: ARRAY OF CHAR;
  type: LONGINT; sub: SubTable);
  VAR req, n, i: LONGINT;
BEGIN
  req := OpenType.U16(r, o + 2); n := OpenType.U16(r, o + 4);
  IF req # 0FFFFH THEN Feature(r, req, name, type, sub) END;
  i := 0;
  WHILE ~r.bad & (i < n) DO
    Feature(r, OpenType.U16(r, o + 6 + 2 * i), name, type, sub); INC(i)
  END
END LangSys;

(* Reads the features of table t (GSUB or GPOS) of the scripts DFLT and
   latn, their default language's, if its major version is 1:
   get_feature. The C reads only 1.0; 1.1 adds only a field after
   those read here, and a minor version keeps what came before (#3b).
   As in the C, a DefaultLangSys offset of 0 is followed, to the Script
   table itself (#2a). *)
PROCEDURE Features(r: Reader; t: INTEGER; name: ARRAY OF CHAR;
  type: LONGINT; sub: SubTable): BOOLEAN;
  VAR o, n, i, s: LONGINT; tag: ARRAY 5 OF CHAR;
BEGIN
  IF r.pos[t] < 0 THEN RETURN TRUE END;
  r.cur := t; o := r.toff[t];
  IF OpenType.U16(r, o) = 1 THEN
    r.scriptList := o + OpenType.U16(r, o + 4);
    r.featureList := o + OpenType.U16(r, o + 6);
    r.lookupList := o + OpenType.U16(r, o + 8);
    n := OpenType.U16(r, r.scriptList); i := 0;
    WHILE ~r.bad & (i < n) DO
      ReadTag(r, r.scriptList + 2 + 6 * i, tag);
      IF (tag = "DFLT") OR (tag = "latn") THEN
        s := r.scriptList + OpenType.U16(r, r.scriptList + 2 + 6 * i + 4);
        LangSys(r, s + OpenType.U16(r, s), name, type, sub)
      END;
      INC(i)
    END
  END;
  IF r.bad THEN RETURN PastEnd(r, t) END;
  RETURN TRUE
END Features;

(* The kerning pairs of the kern subtable at o, if of version 0 and
   horizontal kerning values of format 0: get_kern_subtable *)
PROCEDURE KernSubtable(r: Reader; o: LONGINT);
  VAR length, cov, n, i, p: LONGINT;
BEGIN
  IF OpenType.U16(r, o) # 0 THEN RETURN END;
  length := OpenType.U16(r, o + 2); cov := OpenType.U16(r, o + 4);
  IF ~ODD(cov) OR ODD(cov DIV 2) OR ODD(cov DIV 4) OR (cov DIV 256 # 0)
  THEN
    RETURN
  END;
  n := OpenType.U16(r, o + 6); i := 0;
  WHILE ~r.bad & (i < n) & (14 + 6 * (i + 1) <= length) DO
    p := o + 14 + 6 * i;
    KernPair(r, OpenType.U16(r, p), OpenType.U16(r, p + 2),
      OpenType.S16(r, p + 4));
    INC(i)
  END
END KernSubtable;

(* The kern table's subtables, those of version 0, each within the
   table: get_kern *)
PROCEDURE GetKern(r: Reader): BOOLEAN;
  VAR o, e, n, i, length: LONGINT;
BEGIN
  IF r.pos[Kern] < 0 THEN RETURN TRUE END;
  r.cur := Kern; o := r.toff[Kern]; e := o + r.tlen[Kern];
  IF OpenType.U16(r, o) = 0 THEN
    n := OpenType.U16(r, o + 2); INC(o, 4); i := 0;
    WHILE ~r.bad & (i < n) & (o + 6 <= e) DO
      length := OpenType.U16(r, o + 2);
      IF o + length > e THEN i := n
      ELSE KernSubtable(r, o); INC(o, length); INC(i)
      END
    END
  END;
  IF r.bad THEN RETURN PastEnd(r, Kern) END;
  RETURN TRUE
END GetKern;

(* The ligatures, kerning and substitutions troff reads, from GSUB,
   GPOS and kern, in the C's order: otfget, from kerninit to
   kernfinish. kern is read only from a TrueType font with no GPOS
   kern lookup. *)
PROCEDURE Layout(r: Reader): BOOLEAN;
  VAR i: LONGINT; s: S.String; ok: BOOLEAN;
BEGIN
  NEW(r.names, r.nc + 1);
  FOR i := 0 TO r.nc - 1 DO
    s := GidSid(r, i);
    IF s # NIL THEN r.names[i] := Afm.Find(r.a, s^) ELSE r.names[i] := NIL END
  END;
  r.gotKern := FALSE;
  ok := Features(r, Gsub, "liga", 4, Liga)
    & Features(r, Gpos, "kern", 2, GposKern1)
    & Features(r, Gpos, "kern", 2, GposKern2)
    & Features(r, Gsub, "", -1, Substitutions);
  IF ok & (r.ttf # 0) & ~r.gotKern THEN ok := GetKern(r) END;
  r.names := NIL;
  RETURN ok
END Layout;

(* Reads the OpenType or TrueType font in buf[0 .. size-1] into a: FALSE,
   reported, if it can't be read: otfget. RoffAfm.Get has set a's base,
   spec and defaults. *)
PROCEDURE Read(a: Afm.Font; buf-: ARRAY OF CHAR; size: LONGINT): BOOLEAN;
  VAR r: Reader; d: OpenType.Bytes; i: LONGINT; ok, got: BOOLEAN;
BEGIN
  IF size > LEN(buf) THEN size := LEN(buf) END;
  NEW(d, size + 1);
  (* a font is megabytes: one move, not a byte at a time *)
  IF size > 0 THEN SYSTEM.MOVE(SYSTEM.ADR(buf[0]), SYSTEM.ADR(d[0]), size) END;
  d[size] := 0X;
  NEW(r); r.a := a; r.nhm := 0; r.cid := FALSE; r.supply := FALSE;
  r.extra := NIL; r.nExtra := 0; r.gotGid := NIL;
  ok := Directory(r, d, size) & GetHead(r) & GetOs2(r) & GetPost(r);
  IF ok THEN
    IF r.outlines = OpenType.cff THEN
      a.type := Afm.Otf; r.ttf := 0; ok := GetCff(r)
    ELSE
      a.type := Afm.Ttf; r.ttf := 1;
      ok := GetMaxp(r) & GetName(r) & GetTtf(r)
    END
  END;
  IF ok & Afm.ForTroff(a) THEN ok := Layout(r) END;
  (* troff's way, the Unicode characters of the font's troff
     characters, from cmap: get_cmap(0) *)
  IF ok & Afm.ForTroff(a) THEN ok := GetCmap(r, FALSE, got) END;
  IF ok THEN
    IF a.nchars > 255 THEN a.nwfont := 255 ELSE a.nwfont := a.nchars END
  END;
  a.gid2tr := NIL;
  RETURN ok
END Read;

(* A reader of the font in buf[0 .. size-1], read from path, for dpost
   to supply: with the C's a NULL, troff's tables of it are not made.
   Its a is there only to name the file in messages. As the C's globals
   start, fsType and WeightClass are 0 if the font has no OS/2 table;
   the C keeps them from the last font it read (decision 11). *)
PROCEDURE SupplyReader(path-: ARRAY OF CHAR; buf-: ARRAY OF CHAR;
    size: LONGINT; VAR d: OpenType.Bytes): Reader;
  VAR r: Reader; a: Afm.Font; i: LONGINT;
BEGIN
  IF size > LEN(buf) THEN size := LEN(buf) END;
  NEW(d, size + 1);
  (* a font is megabytes: one move, not a byte at a time *)
  IF size > 0 THEN SYSTEM.MOVE(SYSTEM.ADR(buf[0]), SYSTEM.ADR(d[0]), size) END;
  d[size] := 0X;
  NEW(a); a.path := S.New(path); a.unitsPerEm := 0;
  NEW(r); r.a := a; r.supply := TRUE; r.nhm := 0; r.cid := FALSE;
  r.extra := NIL; r.nExtra := 0; r.gotGid := NIL; r.nc := 0;
  r.weight := 0; r.embedding := 0;
  RETURN r
END SupplyReader;

(* The place and length of the CFF table of the OpenType font in
   buf[0 .. size-1], read from path; FALSE, reported, if it has none or
   can't be read: otfcff. The C's checkembed checks nothing. *)
PROCEDURE CffTable*(path-: ARRAY OF CHAR; buf-: ARRAY OF CHAR; size: LONGINT;
    VAR offset, length: LONGINT): BOOLEAN;
  VAR r: Reader; d: OpenType.Bytes;
BEGIN
  r := SupplyReader(path, buf, size, d);
  IF ~(Directory(r, d, size) & GetOs2(r)) THEN RETURN FALSE END;
  IF r.pos[Cff] < 0 THEN RETURN Fail(r, "no CFF table") END;
  offset := r.toff[Cff]; length := r.tlen[Cff];
  RETURN TRUE
END CffTable;

(* What dpost needs to make a Type 42 font of the TrueType font in
   buf[0 .. size-1], read from path, in t; FALSE, reported, if it can't
   be read: otft42's reading. The C's checkembed checks nothing, and
   a unitsPerEm of 0 is an error here, where the C divides by it. *)
PROCEDURE Type42*(path-: ARRAY OF CHAR; buf-: ARRAY OF CHAR; size: LONGINT;
    VAR t: Type42Font): BOOLEAN;
  VAR r: Reader; d: OpenType.Bytes; i: LONGINT; j: INTEGER;
BEGIN
  t := NIL;
  r := SupplyReader(path, buf, size, d);
  IF ~(Directory(r, d, size) & GetHead(r) & GetOs2(r) & GetPost(r)
      & GetMaxp(r) & GetName(r)) THEN
    RETURN FALSE
  END;
  IF r.outlines = OpenType.cff THEN
    RETURN Fail(r, "not a TrueType font file")
  END;
  (* The C divides the FontBBox by it, and gets SIGFPE (PLAN.md,
     Phase 6.2, chunk 4, #3b) *)
  IF r.a.unitsPerEm = 0 THEN RETURN Fail(r, "unitsPerEm is 0") END;
  r.ttf := 1;
  IF ~GetTtf(r) THEN RETURN FALSE END;
  NEW(t);
  t.unitsPerEm := r.a.unitsPerEm; t.locFormat := r.locFormat;
  t.nGlyphs := r.nGlyphs;
  FOR j := 0 TO 3 DO t.box[j] := r.box[j] END;
  t.fsType := r.embedding; t.weight := r.weight;
  t.minMem := r.minMem42; t.maxMem := r.maxMem42;
  t.notice := r.notice; t.copyright := r.copyright;
  t.nc := r.nc;
  NEW(t.names, r.nc + 1);
  FOR i := 0 TO r.nc - 1 DO t.names[i] := GidSid(r, i) END;
  t.nTables := 0;
  FOR j := 0 TO NTables - 1 DO
    IF (sfnts[j] # 0) & (r.pos[j] >= 0) THEN
      t.tables[t.nTables].tag := tags[j];
      t.tables[t.nTables].offset := r.toff[j];
      t.tables[t.nTables].length := r.tlen[j];
      t.tables[t.nTables].kind := sfnts[j];
      INC(t.nTables)
    END
  END;
  IF r.pos[Loca] >= 0 THEN t.loca := r.toff[Loca]; t.locaLength := r.tlen[Loca]
  ELSE t.loca := -1; t.locaLength := 0
  END;
  RETURN TRUE
END Type42;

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

(* Adds the names in s, separated by spaces, to mac *)
PROCEDURE Mac(s: ARRAY OF CHAR);
  VAR i, j: INTEGER;
BEGIN
  i := 0;
  WHILE s[i] # 0X DO
    j := 0;
    WHILE (s[i] # " ") & (s[i] # 0X) DO
      mac[nmac][j] := s[i]; INC(i); INC(j)
    END;
    mac[nmac][j] := 0X; INC(nmac);
    WHILE s[i] = " " DO INC(i) END
  END
END Mac;

(* Adds the pairs in s, a character in hexadecimal and its name,
   separated by spaces, to wglU and wglName *)
PROCEDURE W(s: ARRAY OF CHAR);
  VAR i, j: INTEGER; u: LONGINT;
BEGIN
  i := 0;
  WHILE s[i] # 0X DO
    u := 0;
    WHILE s[i] # " " DO
      IF s[i] <= "9" THEN u := u * 16 + ORD(s[i]) - ORD("0")
      ELSE u := u * 16 + ORD(s[i]) - ORD("A") + 10
      END;
      INC(i)
    END;
    INC(i); j := 0;
    WHILE (s[i] # " ") & (s[i] # 0X) DO
      wglName[nwgl][j] := s[i]; INC(i); INC(j)
    END;
    wglName[nwgl][j] := 0X; wglU[nwgl] := u; INC(nwgl);
    WHILE s[i] = " " DO INC(i) END
  END
END W;

(* tables[]'s in_sfnts *)
PROCEDURE InitSfnts;
  VAR i: INTEGER;
BEGIN
  FOR i := 0 TO NTables - 1 DO sfnts[i] := 0 END;
  sfnts[Cvt] := 1; sfnts[Fpgm] := 1; sfnts[Head] := 2; sfnts[Hhea] := 1;
  sfnts[Hmtx] := 1; sfnts[Loca] := 1; sfnts[Maxp] := 1; sfnts[Prep] := 1;
  sfnts[Vhea] := 1; sfnts[Vmtx] := 1; sfnts[Glyf] := 3
END InitSfnts;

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
  InitSfnts;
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
  nmac := 0;
  Mac(".notdef .null nonmarkingreturn space exclam quotedbl");
  Mac("numbersign dollar percent ampersand quotesingle parenleft");
  Mac("parenright asterisk plus comma hyphen period slash zero one");
  Mac("two three four five six seven eight nine colon semicolon");
  Mac("less equal greater question at A B C D E F G H I J K L M N O");
  Mac("P Q R S T U V W X Y Z bracketleft backslash bracketright");
  Mac("asciicircum underscore grave a b c d e f g h i j k l m n o p");
  Mac("q r s t u v w x y z braceleft bar braceright asciitilde");
  Mac("Adieresis Aring Ccedilla Eacute Ntilde Odieresis Udieresis");
  Mac("aacute agrave acircumflex adieresis atilde aring ccedilla");
  Mac("eacute egrave ecircumflex edieresis iacute igrave");
  Mac("icircumflex idieresis ntilde oacute ograve ocircumflex");
  Mac("odieresis otilde uacute ugrave ucircumflex udieresis dagger");
  Mac("degree cent sterling section bullet paragraph germandbls");
  Mac("registered copyright trademark acute dieresis notequal AE");
  Mac("Oslash infinity plusminus lessequal greaterequal yen mu");
  Mac("partialdiff summation product pi integral ordfeminine");
  Mac("ordmasculine Omega ae oslash questiondown exclamdown");
  Mac("logicalnot radical florin approxequal Delta guillemotleft");
  Mac("guillemotright ellipsis nonbreakingspace Agrave Atilde");
  Mac("Otilde OE oe endash emdash quotedblleft quotedblright");
  Mac("quoteleft quoteright divide lozenge ydieresis Ydieresis");
  Mac("fraction currency guilsinglleft guilsinglright fi fl");
  Mac("daggerdbl periodcentered quotesinglbase quotedblbase");
  Mac("perthousand Acircumflex Ecircumflex Aacute Edieresis Egrave");
  Mac("Iacute Icircumflex Idieresis Igrave Oacute Ocircumflex apple");
  Mac("Ograve Uacute Ucircumflex Ugrave dotlessi circumflex tilde");
  Mac("macron breve dotaccent ring cedilla hungarumlaut ogonek");
  Mac("caron Lslash lslash Scaron scaron Zcaron zcaron brokenbar");
  Mac("Eth eth Yacute yacute Thorn thorn minus multiply onesuperior");
  Mac("twosuperior threesuperior onehalf onequarter threequarters");
  Mac("franc Gbreve gbreve Idotaccent Scedilla scedilla Cacute");
  Mac("cacute Ccaron ccaron dcroat");
  ASSERT(nmac = NMac);
  nwgl := 0;
  W("0 .notdef 20 space 21 exclam 22 quotedbl 23 numbersign");
  W("24 dollar 25 percent 26 ampersand 27 quotesingle");
  W("28 parenleft 29 parenright 2A asterisk 2B plus 2C comma");
  W("2D hyphen 2E period 2F slash 30 zero 31 one 32 two 33 three");
  W("34 four 35 five 36 six 37 seven 38 eight 39 nine 3A colon");
  W("3B semicolon 3C less 3D equal 3E greater 3F question 40 at");
  W("41 A 42 B 43 C 44 D 45 E 46 F 47 G 48 H 49 I 4A J 4B K 4C L");
  W("4D M 4E N 4F O 50 P 51 Q 52 R 53 S 54 T 55 U 56 V 57 W 58 X");
  W("59 Y 5A Z 5B bracketleft 5C backslash 5D bracketright");
  W("5E asciicircum 5F underscore 60 grave 61 a 62 b 63 c 64 d");
  W("65 e 66 f 67 g 68 h 69 i 6A j 6B k 6C l 6D m 6E n 6F o 70 p");
  W("71 q 72 r 73 s 74 t 75 u 76 v 77 w 78 x 79 y 7A z");
  W("7B braceleft 7C bar 7D braceright 7E asciitilde");
  W("A1 exclamdown A2 cent A3 sterling A4 currency A5 yen");
  W("A6 brokenbar A7 section A8 dieresis A9 copyright");
  W("AA ordfeminine AB guillemotleft AC logicalnot AE registered");
  W("AF macron B0 degree B1 plusminus B2 twosuperior");
  W("B3 threesuperior B4 acute B5 mu B6 paragraph");
  W("B7 periodcentered B8 cedilla B9 onesuperior BA ordmasculine");
  W("BB guillemotright BC onequarter BD onehalf BE threequarters");
  W("BF questiondown C0 Agrave C1 Aacute C2 Acircumflex C3 Atilde");
  W("C4 Adieresis C5 Aring C6 AE C7 Ccedilla C8 Egrave C9 Eacute");
  W("CA Ecircumflex CB Edieresis CC Igrave CD Iacute");
  W("CE Icircumflex CF Idieresis D0 Eth D1 Ntilde D2 Ograve");
  W("D3 Oacute D4 Ocircumflex D5 Otilde D6 Odieresis D7 multiply");
  W("D8 Oslash D9 Ugrave DA Uacute DB Ucircumflex DC Udieresis");
  W("DD Yacute DE Thorn DF germandbls E0 agrave E1 aacute");
  W("E2 acircumflex E3 atilde E4 adieresis E5 aring E6 ae");
  W("E7 ccedilla E8 egrave E9 eacute EA ecircumflex EB edieresis");
  W("EC igrave ED iacute EE icircumflex EF idieresis F0 eth");
  W("F1 ntilde F2 ograve F3 oacute F4 ocircumflex F5 otilde");
  W("F6 odieresis F7 divide F8 oslash F9 ugrave FA uacute");
  W("FB ucircumflex FC udieresis FD yacute FE thorn FF ydieresis");
  W("100 Amacron 101 amacron 102 Abreve 103 abreve 104 Aogonek");
  W("105 aogonek 106 Cacute 107 cacute 108 Ccircumflex");
  W("109 ccircumflex 10A Cdotaccent 10B cdotaccent 10C Ccaron");
  W("10D ccaron 10E Dcaron 10F dcaron 110 Dcroat 111 dcroat");
  W("112 Emacron 113 emacron 114 Ebreve 115 ebreve 116 Edotaccent");
  W("117 edotaccent 118 Eogonek 119 eogonek 11A Ecaron 11B ecaron");
  W("11C Gcircumflex 11D gcircumflex 11E Gbreve 11F gbreve");
  W("120 Gdotaccent 121 gdotaccent 122 Gcommaaccent");
  W("123 gcommaaccent 124 Hcircumflex 125 hcircumflex 126 Hbar");
  W("127 hbar 128 Itilde 129 itilde 12A Imacron 12B imacron");
  W("12C Ibreve 12D ibreve 12E Iogonek 12F iogonek 130 Idotaccent");
  W("131 dotlessi 132 IJ 133 ij 134 Jcircumflex 135 jcircumflex");
  W("136 Kcommaaccent 137 kcommaaccent 138 kgreenlandic");
  W("139 Lacute 13A lacute 13B Lcommaaccent 13C lcommaaccent");
  W("13D Lcaron 13E lcaron 13F Ldot 140 ldot 141 Lslash");
  W("142 lslash 143 Nacute 144 nacute 145 Ncommaaccent");
  W("146 ncommaaccent 147 Ncaron 148 ncaron 149 napostrophe");
  W("14A Eng 14B eng 14C Omacron 14D omacron 14E Obreve");
  W("14F obreve 150 Ohungarumlaut 151 ohungarumlaut 152 OE 153 oe");
  W("154 Racute 155 racute 156 Rcommaaccent 157 rcommaaccent");
  W("158 Rcaron 159 rcaron 15A Sacute 15B sacute 15C Scircumflex");
  W("15D scircumflex 15E Scedilla 15F scedilla 160 Scaron");
  W("161 scaron 164 Tcaron 165 tcaron 166 Tbar 167 tbar");
  W("168 Utilde 169 utilde 16A Umacron 16B umacron 16C Ubreve");
  W("16D ubreve 16E Uring 16F uring 170 Uhungarumlaut");
  W("171 uhungarumlaut 172 Uogonek 173 uogonek 174 Wcircumflex");
  W("175 wcircumflex 176 Ycircumflex 177 ycircumflex");
  W("178 Ydieresis 179 Zacute 17A zacute 17B Zdotaccent");
  W("17C zdotaccent 17D Zcaron 17E zcaron 17F longs 192 florin");
  W("1FA Aringacute 1FB aringacute 1FC AEacute 1FD aeacute");
  W("1FE Oslashacute 1FF oslashacute 2C6 circumflex 2C7 caron");
  W("2D8 breve 2D9 dotaccent 2DA ring 2DB ogonek 2DC tilde");
  W("2DD hungarumlaut 384 tonos 385 dieresistonos 386 Alphatonos");
  W("387 anoteleia 388 Epsilontonos 389 Etatonos 38A Iotatonos");
  W("38C Omicrontonos 38E Upsilontonos 38F Omegatonos");
  W("390 iotadieresistonos 391 Alpha 392 Beta 393 Gamma");
  W("395 Epsilon 396 Zeta 397 Eta 398 Theta 399 Iota 39A Kappa");
  W("39B Lambda 39C Mu 39D Nu 39E Xi 39F Omicron 3A0 Pi 3A1 Rho");
  W("3A3 Sigma 3A4 Tau 3A5 Upsilon 3A6 Phi 3A7 Chi 3A8 Psi");
  W("3AA Iotadieresis 3AB Upsilondieresis 3AC alphatonos");
  W("3AD epsilontonos 3AE etatonos 3AF iotatonos");
  W("3B0 upsilondieresistonos 3B1 alpha 3B2 beta 3B3 gamma");
  W("3B4 delta 3B5 epsilon 3B6 zeta 3B7 eta 3B8 theta 3B9 iota");
  W("3BA kappa 3BB lambda 3BD nu 3BE xi 3BF omicron 3C0 pi");
  W("3C1 rho 3C2 sigma1 3C3 sigma 3C4 tau 3C5 upsilon 3C6 phi");
  W("3C7 chi 3C8 psi 3C9 omega 3CA iotadieresis");
  W("3CB upsilondieresis 3CC omicrontonos 3CD upsilontonos");
  W("3CE omegatonos 401 afii10023 402 afii10051 403 afii10052");
  W("404 afii10053 405 afii10054 406 afii10055 407 afii10056");
  W("408 afii10057 409 afii10058 40A afii10059 40B afii10060");
  W("40C afii10061 40E afii10062 40F afii10145 410 afii10017");
  W("411 afii10018 412 afii10019 413 afii10020 414 afii10021");
  W("415 afii10022 416 afii10024 417 afii10025 418 afii10026");
  W("419 afii10027 41A afii10028 41B afii10029 41C afii10030");
  W("41D afii10031 41E afii10032 41F afii10033 420 afii10034");
  W("421 afii10035 422 afii10036 423 afii10037 424 afii10038");
  W("425 afii10039 426 afii10040 427 afii10041 428 afii10042");
  W("429 afii10043 42A afii10044 42B afii10045 42C afii10046");
  W("42D afii10047 42E afii10048 42F afii10049 430 afii10065");
  W("431 afii10066 432 afii10067 433 afii10068 434 afii10069");
  W("435 afii10070 436 afii10072 437 afii10073 438 afii10074");
  W("439 afii10075 43A afii10076 43B afii10077 43C afii10078");
  W("43D afii10079 43E afii10080 43F afii10081 440 afii10082");
  W("441 afii10083 442 afii10084 443 afii10085 444 afii10086");
  W("445 afii10087 446 afii10088 447 afii10089 448 afii10090");
  W("449 afii10091 44A afii10092 44B afii10093 44C afii10094");
  W("44D afii10095 44E afii10096 44F afii10097 451 afii10071");
  W("452 afii10099 453 afii10100 454 afii10101 455 afii10102");
  W("456 afii10103 457 afii10104 458 afii10105 459 afii10106");
  W("45A afii10107 45B afii10108 45C afii10109 45E afii10110");
  W("45F afii10193 490 afii10050 491 afii10098 1E80 Wgrave");
  W("1E81 wgrave 1E82 Wacute 1E83 wacute 1E84 Wdieresis");
  W("1E85 wdieresis 1EF2 Ygrave 1EF3 ygrave 2013 endash");
  W("2014 emdash 2015 afii00208 2017 underscoredbl 2018 quoteleft");
  W("2019 quoteright 201A quotesinglbase 201B quotereversed");
  W("201C quotedblleft 201D quotedblright 201E quotedblbase");
  W("2020 dagger 2021 daggerdbl 2022 bullet 2026 ellipsis");
  W("2030 perthousand 2032 minute 2033 second 2039 guilsinglleft");
  W("203A guilsinglright 203C exclamdbl 203E uni203E");
  W("2044 fraction 207F nsuperior 20A3 franc 20A4 lira");
  W("20A7 peseta 20AC Euro 2105 afii61248 2113 afii61289");
  W("2116 afii61352 2122 trademark 2126 Omega 212E estimated");
  W("215B oneeighth 215C threeeighths 215D fiveeighths");
  W("215E seveneighths 2190 arrowleft 2191 arrowup");
  W("2192 arrowright 2193 arrowdown 2194 arrowboth 2195 arrowupdn");
  W("21A8 arrowupdnbse 2202 partialdiff 2206 Delta 220F product");
  W("2211 summation 2212 minus 221A radical 221E infinity");
  W("221F orthogonal 2229 intersection 222B integral");
  W("2248 approxequal 2260 notequal 2261 equivalence");
  W("2264 lessequal 2265 greaterequal 2302 house");
  W("2310 revlogicalnot 2320 integraltp 2321 integralbt");
  W("2500 SF100000 2502 SF110000 250C SF010000 2510 SF030000");
  W("2514 SF020000 2518 SF040000 251C SF080000 2524 SF090000");
  W("252C SF060000 2534 SF070000 253C SF050000 2550 SF430000");
  W("2551 SF240000 2552 SF510000 2553 SF520000 2554 SF390000");
  W("2555 SF220000 2556 SF210000 2557 SF250000 2558 SF500000");
  W("2559 SF490000 255A SF380000 255B SF280000 255C SF270000");
  W("255D SF260000 255E SF360000 255F SF370000 2560 SF420000");
  W("2561 SF190000 2562 SF200000 2563 SF230000 2564 SF470000");
  W("2565 SF480000 2566 SF410000 2567 SF450000 2568 SF460000");
  W("2569 SF400000 256A SF540000 256B SF530000 256C SF440000");
  W("2580 upblock 2584 dnblock 2588 block 258C lfblock");
  W("2590 rtblock 2591 ltshade 2592 shade 2593 dkshade");
  W("25A0 filledbox 25A1 H22073 25AA H18543 25AB H18551");
  W("25AC filledrect 25B2 triagup 25BA triagrt 25BC triagdn");
  W("25C4 triaglf 25CA lozenge 25CB circle 25CF H18533");
  W("25D8 invbullet 25D9 invcircle 25E6 openbullet 263A smileface");
  W("263B invsmileface 263C sun 2640 female 2642 male 2660 spade");
  W("2663 club 2665 heart 2666 diamond 266A musicalnote");
  W("266B musicalnotedbl FB01 fi FB02 fl");
  ASSERT(nwgl = NWgl);
  Afm.otf := Read
END RoffOtf.
