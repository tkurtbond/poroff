MODULE DpdfEmbed;
(* DpdfEmbed: the fonts dpdf embeds (PLAN.md, Phase 16.4, chunk 3): for
   a standard PostScript font, the URW font DpdfUrw finds, with its
   FontDescriptor. An OpenType font (CFF outlines) is embedded as the
   subset of the glyphs the document uses, a bare CFF table in
   FontFile3 (/Subtype /Type1C), named with a subset tag; a Type 1
   font in FontFile, its text, binary and trailer parts as Length1,
   Length2 and Length3 give them (#3b), since chunk 4a, part 2, the
   subset of its CharStrings the document uses (chunk 4's #2b), named
   with a subset tag too, or whole if its private part isn't laid out
   as expected. Every PDF font of a
   base font, the overflow fonts and those adjusted as dpost.ps adjusts
   Symbol and S1, shares the one embedded font.

   The descriptor's values come from an OpenType font's head, hhea,
   OS/2 and post tables, and from a Type 1 font's AFM; StemV, which an
   OpenType font doesn't give, is guessed from its weight class, as
   other writers of PDF guess it. A glyph's box, for the moves of the
   special fonts' glyphs (DpdfFonts.Adjust), is its outline's in an
   OpenType font, its AFM B in a Type 1 font.

   A Type 1 font's encrypted part may be binary, as in URW's .t1 files,
   which are text up to eexec and binary after, or hex digits, as in a
   PFA; PDF's FontFile takes it binary. It is framed when the font is
   read, so that one that can't be embedded is known before its widths
   are used.

   Chunk 4a: a font's own file comes before URW's, one x X SupplyFont
   names (a PFA, PFB, OpenType or TrueType font, #3a) or one mounted by
   its path (#2a). A TrueType font, or a CID-keyed CFF one, is a
   CIDFont, its glyphs by id (#1a): a TrueType subset in FontFile2, a
   CID-keyed CFF subset in FontFile3 (/Subtype /CIDFontType0C), its
   CIDs its ids; each glyph's Unicode code, for the ToUnicode map of a
   glyph whose name gives none (cidNNNNN), is the lowest code the
   font's cmap gives it. A font's own file that can't be embedded is
   warned of, and URW's of the same name, whose widths troff's AFM
   gave, embedded in its place, if there is one.

   Sources: the PDF Reference, 1.7, sections 5.5.3 (subset tags), 5.7
   (font descriptors) and 5.8 (embedded fonts); Adobe's Type 1 Font
   Format, chapter 2 (the PFB segments, eexec's part), and its AFM
   specification, version 4.1.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT SYSTEM, S := RoffStrings, Out := DpostOut, P := PdfFile, RoffDiag,
  C := DpostCore, Urw := DpdfUrw, OT := OpenType, Cff := OpenTypeCff,
  Subset := OpenTypeSubset, Afm := RoffAfm, DpostFont, PdfEnc;

CONST
  NBuckets = 512;

  (* the descriptor's flags *)
  FixedPitch = 1; Serif = 2; Symbolic = 4; Nonsymbolic = 32; Italic = 64;

  (* Type 1's encryption: eexec's key, the charstrings' key, and the
     two constants of both (Type 1 Font Format, 7.1) *)
  EexecKey = 55665; CharKey = 4330; C1 = 52845; C2 = 22719;

TYPE
  (* a glyph of the font, by name: its id (OpenType), whether the font
     has it, and its box's lower left, in thousandths of an em *)
  Glyph = POINTER TO GlyphDesc;
  GlyphDesc = RECORD
    name: S.String;
    gid: LONGINT;
    has, boxed: BOOLEAN;
    used: BOOLEAN;  (* shown: kept in a Type 1 subset *)
    llx, lly: LONGREAL;
    next: Glyph
  END;

  Embed* = POINTER TO EmbedDesc;
  EmbedDesc* = RECORD
    base: S.String;  (* the base font's name *)
    found: Urw.Found;  (* URW's font, else NIL *)
    (* the font file: its kind (Urw's), path and bytes, data[0 .. n-1],
       and a Type 1 font's AFM, else NIL *)
    kind: INTEGER;
    path, data: S.String; n: LONGINT;
    afm: S.String; afmN: LONGINT;
    mount: Afm.Font;  (* the font mounted by path, else NIL *)
    anyGlyph: BOOLEAN;  (* a Type 1 font with no AFM: its glyphs unknown *)
    cid-: BOOLEAN;  (* a CIDFont, its glyphs by id: TrueType, CID-keyed CFF *)
    otf: OT.Font;  (* an OpenType font's tables, else NIL *)
    used: Cff.Used;  (* the glyphs used, by id *)
    uni: POINTER TO ARRAY OF LONGINT;  (* each glyph's code in the cmap, else 0 *)
    t1: Out.Stream; l1, l2, l3: LONGINT;  (* a Type 1 font's three parts *)
    glyphs: ARRAY NBuckets OF Glyph;
    fontName: S.String;  (* the URW font's own name *)
    name: S.String;  (* the BaseFont's and FontName's: tagged, if a subset *)
    desc: LONGINT;  (* the descriptor's object *)
    written: BOOLEAN;
    (* the descriptor's values, in thousandths of an em *)
    bbox: ARRAY 4 OF LONGREAL;
    italicAngle, ascent, descent, capHeight, stemV: LONGREAL;
    flags: INTEGER;
    next: Embed
  END;

  (* an entry of a Type 1 font's CharStrings, "/name len RD <len bytes>
     ND", from start up to the next entry's start; its bytes at cs *)
  CharString = POINTER TO CharStringDesc;
  CharStringDesc = RECORD
    name: S.String;
    start, end, cs, len: LONGINT;
    kept, scanned: BOOLEAN;
    next: CharString
  END;

  (* a standard font looked for and not found, so warned of once *)
  Missing = POINTER TO MissingDesc;
  MissingDesc = RECORD name: S.String; next: Missing END;

  (* a font's own file, embedded in place of URW's: one supplied
     (x X SupplyFont, #3a), its type DpostSupply's, or one mounted by
     path (#2a) *)
  Source = POINTER TO SourceDesc;
  SourceDesc = RECORD
    base, path, type: S.String;  (* type NIL if mounted *)
    mount: Afm.Font;
    next: Source
  END;

VAR
  embeds: Embed;
  missing: Missing;
  supplied, mounted: Source;

(* Glyphs *)

PROCEDURE Hash(name-: ARRAY OF CHAR): INTEGER;
  VAR h: LONGINT; i: INTEGER;
BEGIN
  h := 0; i := 0;
  WHILE (i < LEN(name)) & (name[i] # 0X) DO
    h := (h * 31 + ORD(name[i])) MOD 1000003; INC(i)
  END;
  RETURN SHORT(h MOD NBuckets)
END Hash;

PROCEDURE Lookup(e: Embed; name-: ARRAY OF CHAR): Glyph;
  VAR g: Glyph;
BEGIN
  g := e.glyphs[Hash(name)];
  WHILE (g # NIL) & ~S.Equal(g.name^, name) DO g := g.next END;
  RETURN g
END Lookup;

PROCEDURE AddGlyph(e: Embed; name-: ARRAY OF CHAR; gid: LONGINT): Glyph;
  VAR g: Glyph; h: INTEGER;
BEGIN
  NEW(g); g.name := S.New(name); g.gid := gid; g.has := TRUE;
  g.boxed := FALSE; g.llx := 0; g.lly := 0; g.used := FALSE;
  h := Hash(name); g.next := e.glyphs[h]; e.glyphs[h] := g;
  RETURN g
END AddGlyph;

(* Warnings *)

PROCEDURE Warn(a-, b-, c-: ARRAY OF CHAR);
BEGIN
  RoffDiag.Begin; RoffDiag.String(a); RoffDiag.String(b); RoffDiag.String(c);
  C.Fail(FALSE)
END Warn;

(* AFM *)

(* The number at s[i..], i moved past it; 0 if there is none *)
PROCEDURE Number(s-: ARRAY OF CHAR; VAR i: LONGINT): LONGREAL;
  VAR x, frac: LONGREAL; neg: BOOLEAN;
BEGIN
  WHILE (s[i] = " ") OR (s[i] = 09X) DO INC(i) END;
  neg := s[i] = "-";
  IF (s[i] = "-") OR (s[i] = "+") THEN INC(i) END;
  x := 0;
  WHILE (s[i] >= "0") & (s[i] <= "9") DO x := x * 10 + (ORD(s[i]) - ORD("0")); INC(i) END;
  IF s[i] = "." THEN
    INC(i); frac := 1;
    WHILE (s[i] >= "0") & (s[i] <= "9") DO
      frac := frac / 10; x := x + frac * (ORD(s[i]) - ORD("0")); INC(i)
    END
  END;
  IF neg THEN x := -x END;
  RETURN x
END Number;

(* Whether line s begins with the key k and a blank, i moved past it *)
PROCEDURE Key(s-, k-: ARRAY OF CHAR; VAR i: LONGINT): BOOLEAN;
  VAR j: LONGINT;
BEGIN
  j := 0;
  WHILE (k[j] # 0X) & (s[j] = k[j]) DO INC(j) END;
  IF (k[j] = 0X) & ((s[j] = " ") OR (s[j] = 09X)) THEN i := j; RETURN TRUE END;
  RETURN FALSE
END Key;

(* A metrics line, "C 95 ; WX 500 ; N underscore ; B -2 -252 502 -206 ;":
   its glyph and box *)
PROCEDURE CharLine(e: Embed; s-: ARRAY OF CHAR);
  VAR i, j: LONGINT; name: ARRAY 64 OF CHAR; llx, lly: LONGREAL; boxed: BOOLEAN;
    g: Glyph;
BEGIN
  name[0] := 0X; boxed := FALSE; llx := 0; lly := 0; i := 0;
  WHILE s[i] # 0X DO
    WHILE (s[i] = " ") OR (s[i] = 09X) OR (s[i] = ";") DO INC(i) END;
    IF (s[i] = "N") & ((s[i + 1] = " ") OR (s[i + 1] = 09X)) THEN
      INC(i);
      WHILE (s[i] = " ") OR (s[i] = 09X) DO INC(i) END;
      j := 0;
      WHILE (s[i] # 0X) & (s[i] # " ") & (s[i] # 09X) & (s[i] # ";") DO
        IF j < LEN(name) - 1 THEN name[j] := s[i]; INC(j) END;
        INC(i)
      END;
      name[j] := 0X
    ELSIF (s[i] = "B") & ((s[i + 1] = " ") OR (s[i + 1] = 09X)) THEN
      INC(i); llx := Number(s, i); lly := Number(s, i); boxed := TRUE
    END;
    WHILE (s[i] # 0X) & (s[i] # ";") DO INC(i) END
  END;
  IF (name[0] # 0X) & (Lookup(e, name) = NIL) THEN
    g := AddGlyph(e, name, -1); g.boxed := boxed; g.llx := llx; g.lly := lly
  END
END CharLine;

(* The AFM's descriptor values and glyphs *)
PROCEDURE ReadAfm(e: Embed);
  VAR a: S.String; line: ARRAY 512 OF CHAR; p, i, n: LONGINT; k: INTEGER;
BEGIN
  a := e.afm; n := e.afmN; p := 0;
  WHILE p < n DO
    k := 0;
    WHILE (p < n) & (a[p] # 0AX) & (a[p] # 0DX) DO
      IF k < LEN(line) - 1 THEN line[k] := a[p]; INC(k) END;
      INC(p)
    END;
    line[k] := 0X;
    WHILE (p < n) & ((a[p] = 0AX) OR (a[p] = 0DX)) DO INC(p) END;
    IF Key(line, "C", i) OR Key(line, "CH", i) THEN CharLine(e, line)
    ELSIF Key(line, "FontName", i) THEN
      WHILE (line[i] = " ") OR (line[i] = 09X) DO INC(i) END;
      e.fontName := S.Sub(line, i, S.Length(line) - i)
    ELSIF Key(line, "FontBBox", i) THEN
      FOR k := 0 TO 3 DO e.bbox[k] := Number(line, i) END
    ELSIF Key(line, "ItalicAngle", i) THEN e.italicAngle := Number(line, i)
    ELSIF Key(line, "IsFixedPitch", i) THEN
      WHILE (line[i] = " ") OR (line[i] = 09X) DO INC(i) END;
      IF line[i] = "t" THEN e.flags := e.flags + FixedPitch END
    ELSIF Key(line, "CapHeight", i) THEN e.capHeight := Number(line, i)
    ELSIF Key(line, "Ascender", i) THEN e.ascent := Number(line, i)
    ELSIF Key(line, "Descender", i) THEN e.descent := Number(line, i)
    ELSIF Key(line, "StdVW", i) THEN e.stemV := Number(line, i)
    END
  END
END ReadAfm;

(* OpenType *)

(* x of the font's units in thousandths of an em *)
PROCEDURE Units(e: Embed; x: LONGINT): LONGREAL;
BEGIN
  RETURN x * 1000.0D0 / e.otf.unitsPerEm
END Units;

(* The PostScript name that the name table gives the font (name ID 6),
   in s, as pofonts' PostScriptName checks it against the
   specification's rules (#2a); "" if it gives none that passes *)
PROCEDURE PsName(f: OT.Font; VAR s: ARRAY OF CHAR);
  VAR err: OT.Error;
BEGIN
  s[0] := 0X;
  IF OT.ReadName(f, err) & ~OT.PostScriptName(f, s) THEN s[0] := 0X END
END PsName;

(* The OpenType or TrueType font's tables, its descriptor's values and
   its glyphs' ids by name: those of the font mounted by path, as
   RoffOtf named them (a CID-keyed font's "cid00123"), then CFF's or
   post's; FALSE, with why, if it can't be read *)
(* The lowest code of each glyph in f's Unicode cmap (3, 10 or 1, or
   platform 0), so that a glyph troff names by number (cidNNNNN, or
   a TrueType font's) still has its text in ToUnicode; 0 if none. The
   cmap is read through a font of its own on the bytes d, so that a
   damaged one, giving no text, leaves the font embedded *)
PROCEDURE ReadUni(e: Embed; d: OT.Bytes);
  VAR f: OT.Font; err: OT.Error; i, p, enc, o, best, bestRank, rank, fmt, n, k,
    s, en, dl, ro, at, u, g: LONGINT;

  PROCEDURE Set(u, g: LONGINT);
  BEGIN
    IF (g > 0) & (g < LEN(e.uni^)) & ((e.uni[g] = 0) OR (u < e.uni[g])) THEN
      e.uni[g] := u
    END
  END Set;

BEGIN
  NEW(e.uni, e.otf.numGlyphs);
  FOR g := 0 TO LEN(e.uni^) - 1 DO e.uni[g] := 0 END;
  NEW(f);
  IF ~OT.Open(f, d, e.n, err) OR ~OT.Has(f, "cmap") OR ~OT.ReadCmap(f, err) THEN
    RETURN
  END;
  best := -1; bestRank := 0;
  FOR i := 0 TO f.cmapCount - 1 DO
    OT.CmapRecord(f, i, p, enc, o);
    fmt := OT.CmapFormat(f, o); rank := 0;
    IF (fmt = 12) & ((p = 3) & (enc = 10) OR (p = 0)) THEN rank := 3
    ELSIF (fmt = 4) & (p = 3) & (enc = 1) THEN rank := 2
    ELSIF (fmt = 4) & (p = 0) THEN rank := 1
    END;
    IF ~f.bad & (rank > bestRank) THEN best := o; bestRank := rank END
  END;
  IF best < 0 THEN RETURN END;
  IF OT.CmapFormat(f, best) = 12 THEN
    n := OT.Cmap12Groups(f, best); k := 0;
    WHILE (k < n) & ~f.bad DO
      OT.Cmap12Group(f, best, k, s, en, g);
      (* a group's glyphs past the font's are none of its own *)
      IF en - s >= LEN(e.uni^) THEN en := s + LEN(e.uni^) - 1 END;
      u := s;
      WHILE (u <= en) & (u <= 10FFFFH) DO Set(u, g + u - s); INC(u) END;
      INC(k)
    END
  ELSE
    n := OT.Cmap4Segments(f, best); k := 0;
    WHILE (k < n) & ~f.bad DO
      OT.Cmap4Segment(f, best, n, k, s, en, dl, ro, at);
      u := s;
      WHILE (u <= en) & (u < 0FFFFH) & ~f.bad DO
        IF ro = 0 THEN g := (u + dl) MOD 65536
        ELSE
          g := OT.U16(f, at + ro + 2 * (u - s));
          IF g # 0 THEN g := (g + dl) MOD 65536 END
        END;
        Set(u, g); INC(u)
      END;
      INC(k)
    END
  END;
  IF f.bad THEN
    FOR g := 0 TO LEN(e.uni^) - 1 DO e.uni[g] := 0 END
  END
END ReadUni;

PROCEDURE ReadOtf(e: Embed; VAR why: ARRAY OF CHAR): BOOLEAN;
  VAR f: OT.Font; d: OT.Bytes; err: OT.Error; t, tn, g, w: LONGINT;
    name: ARRAY 256 OF CHAR; gl: Glyph; i: INTEGER; nm: Afm.Name;
BEGIN
  NEW(d, e.n + 1);
  (* a font is megabytes: one move, not a byte at a time *)
  IF e.n > 0 THEN
    SYSTEM.MOVE(SYSTEM.ADR(e.data[0]), SYSTEM.ADR(d[0]), e.n)
  END;
  NEW(f);
  IF ~OT.Open(f, d, e.n, err) THEN COPY("not an OpenType font", why); RETURN FALSE END;
  IF ~OT.Table(f, "head", t, tn) OR (tn < 54) OR ~OT.ReadHead(f, err)
      OR (f.unitsPerEm < 16) OR (f.unitsPerEm > 16384) THEN
    COPY("no head table, or a bad one", why); RETURN FALSE
  END;
  IF ~OT.Table(f, "maxp", t, tn) OR (tn < 6) OR ~OT.ReadMaxp(f, err)
      OR (f.numGlyphs = 0) THEN
    COPY("no maxp table, or no glyphs", why); RETURN FALSE
  END;
  IF ~OT.Table(f, "hhea", t, tn) OR (tn < 36) OR ~OT.ReadHhea(f, err)
      OR (f.numHMetrics = 0) OR (f.numHMetrics > f.numGlyphs)
      OR ~OT.ReadHmtx(f, tn, err)
      OR (tn < 4 * f.numHMetrics + 2 * (f.numGlyphs - f.numHMetrics)) THEN
    COPY("no hhea or hmtx table, or a bad one", why); RETURN FALSE
  END;
  IF f.outlines = OT.trueType THEN
    IF ~OT.ReadGlyf(f, tn, err) THEN COPY(err.text, why); RETURN FALSE END;
    IF tn < 2 * (f.numGlyphs + 1) THEN COPY("loca too short", why); RETURN FALSE END;
    e.cid := TRUE  (* #1a *)
  ELSE
    IF ~OT.ReadCff(f, err) THEN COPY(err.text, why); RETURN FALSE END;
    IF f.cffFont.numGlyphs # f.numGlyphs THEN
      COPY("a CFF table dpdf can't embed", why); RETURN FALSE
    END;
    e.cid := f.cffFont.cid
  END;
  e.otf := f;
  IF e.fontName = NIL THEN
    PsName(f, name);
    IF name # "" THEN e.fontName := S.New(name) ELSE e.fontName := e.base END
  END;
  e.bbox[0] := Units(e, f.xMin); e.bbox[1] := Units(e, f.yMin);
  e.bbox[2] := Units(e, f.xMax); e.bbox[3] := Units(e, f.yMax);
  IF OT.Table(f, "OS/2", t, tn) & (tn >= 78) & OT.ReadOS2(f, err) THEN
    e.ascent := Units(e, f.typoAscender); e.descent := Units(e, f.typoDescender);
    IF f.capHeight > 0 THEN e.capHeight := Units(e, f.capHeight) END;
    w := f.weightClass
  ELSE
    e.ascent := Units(e, f.ascender); e.descent := Units(e, f.descender); w := 0
  END;
  IF e.capHeight = 0 THEN e.capHeight := e.ascent END;
  IF (w > 0) & (w <= 1000) THEN e.stemV := 50 + (w / 65.0D0) * (w / 65.0D0)
  ELSE e.stemV := 80
  END;
  IF OT.Table(f, "post", t, tn) & (tn >= 32) & OT.ReadPost(f, err) THEN
    e.italicAngle := f.italicAngle;
    IF f.isFixedPitch # 0 THEN e.flags := e.flags + FixedPitch END
  END;
  NEW(e.used, f.numGlyphs);
  FOR g := 0 TO f.numGlyphs - 1 DO e.used[g] := FALSE END;
  IF (e.mount # NIL) & (e.mount.names # NIL) THEN
    FOR i := 0 TO SHORT(LEN(e.mount.names^)) - 1 DO
      IF e.mount.names[i] # NIL THEN
        nm := Afm.Find(e.mount, e.mount.names[i]^);
        IF (nm # NIL) & (nm.gid > 0) & (nm.gid < f.numGlyphs)
            & (Lookup(e, e.mount.names[i]^) = NIL) THEN
          gl := AddGlyph(e, e.mount.names[i]^, nm.gid)
        END
      END
    END
  END;
  FOR g := 0 TO f.numGlyphs - 1 DO
    IF f.outlines = OT.cff THEN Cff.GlyphName(f.cffFont, g, name)
    ELSIF f.postFormat # 0 THEN OT.PostName(f, g, name)
    ELSE name := ""
    END;
    IF (name # "") & (Lookup(e, name) = NIL) THEN gl := AddGlyph(e, name, g) END
  END;
  IF f.bad OR (f.outlines = OT.cff) & f.cffFont.bad THEN
    COPY("font file damaged", why); RETURN FALSE
  END;
  ReadUni(e, d);
  RETURN TRUE
END ReadOtf;

(* Type 1 fonts with no AFM *)

(* The text of a Type 1 font before eexec, at most 64K of it, 0X ended *)
PROCEDURE Clear(e: Embed): S.String;
  VAR t: S.String; i, n: LONGINT;
BEGIN
  n := e.n;
  IF n > 65536 THEN n := 65536 END;
  NEW(t, n + 1); i := 0;
  WHILE (i < n) & ~((e.data[i] = "e") & (i + 5 <= n) & (e.data[i + 1] = "e")
      & (e.data[i + 2] = "x") & (e.data[i + 3] = "e") & (e.data[i + 4] = "c")) DO
    IF e.data[i] = 0X THEN t[i] := " " ELSE t[i] := e.data[i] END;
    INC(i)
  END;
  t[i] := 0X;
  RETURN t
END Clear;

(* Whether s has "/key" followed by a delimiter, i moved past it *)
PROCEDURE PsKey(s: S.String; key-: ARRAY OF CHAR; VAR i: LONGINT): BOOLEAN;
  VAR j, k: LONGINT;
BEGIN
  j := 0;
  WHILE s[j] # 0X DO
    IF s[j] = "/" THEN
      k := 0;
      WHILE (key[k] # 0X) & (s[j + 1 + k] = key[k]) DO INC(k) END;
      IF (key[k] = 0X) & ((s[j + 1 + k] = " ") OR (s[j + 1 + k] = 09X)
          OR (s[j + 1 + k] = "/") OR (s[j + 1 + k] = "[") OR (s[j + 1 + k] = "{")
          OR (s[j + 1 + k] = 0DX) OR (s[j + 1 + k] = 0AX)) THEN
        i := j + 1 + k; RETURN TRUE
      END
    END;
    INC(j)
  END;
  RETURN FALSE
END PsKey;

(* The descriptor's values from the font's own text, a supplied font's,
   which has no AFM: its name, box, angle and pitch; its ascent, descent
   and cap height its box's. Any glyph is taken to be the font's. *)
PROCEDURE ReadClear(e: Embed);
  VAR t: S.String; i, j: LONGINT; k: INTEGER;
BEGIN
  t := Clear(e);
  IF PsKey(t, "FontName", i) THEN
    WHILE (t[i] = " ") OR (t[i] = 09X) DO INC(i) END;
    IF t[i] = "/" THEN
      INC(i); j := i;
      WHILE (t[j] > " ") & (t[j] < 7FX) & (t[j] # "/") & (t[j] # "[")
          & (t[j] # "{") & (t[j] # "(") DO
        INC(j)
      END;
      IF j > i THEN e.fontName := S.Sub(t^, i, j - i) END
    END
  END;
  IF PsKey(t, "FontBBox", i) THEN
    WHILE (t[i] = " ") OR (t[i] = 09X) OR (t[i] = "[") OR (t[i] = "{") DO INC(i) END;
    FOR k := 0 TO 3 DO e.bbox[k] := Number(t^, i) END
  END;
  IF PsKey(t, "ItalicAngle", i) THEN e.italicAngle := Number(t^, i) END;
  IF PsKey(t, "isFixedPitch", i) THEN
    WHILE (t[i] = " ") OR (t[i] = 09X) DO INC(i) END;
    IF t[i] = "t" THEN e.flags := e.flags + FixedPitch END
  END;
  e.ascent := e.bbox[3]; e.descent := e.bbox[1]; e.capHeight := e.bbox[3];
  e.anyGlyph := TRUE
END ReadClear;

(* The embedding *)

(* Font base is to be embedded from file path, supplied, of DpostSupply's
   type; for dpdf, which knows what DpostSupply supplied (#3a) *)
PROCEDURE Supply*(base-, path-, type-: ARRAY OF CHAR);
  VAR p: Source;
BEGIN
  p := supplied;
  WHILE (p # NIL) & ~S.Equal(p.base^, base) DO p := p.next END;
  IF p = NIL THEN
    NEW(p); p.base := S.New(base); p.path := S.New(path); p.type := S.New(type);
    p.mount := NIL; p.next := supplied; supplied := p
  END
END Supply;

(* Font base is af, mounted by path (an OpenType or TrueType font), to
   be embedded from its file if it isn't supplied (#2a) *)
PROCEDURE Mount*(base-: ARRAY OF CHAR; af: Afm.Font);
  VAR p: Source;
BEGIN
  p := mounted;
  WHILE (p # NIL) & ~S.Equal(p.base^, base) DO p := p.next END;
  IF p = NIL THEN
    NEW(p); p.base := S.New(base); p.path := af.path; p.type := NIL;
    p.mount := af; p.next := mounted; mounted := p
  END
END Mount;

PROCEDURE FindSource(list: Source; base-: ARRAY OF CHAR): Source;
BEGIN
  WHILE (list # NIL) & ~S.Equal(list.base^, base) DO list := list.next END;
  RETURN list
END FindSource;

(* Whether d[0 .. n-1] begins with s *)
PROCEDURE Starts(d: S.String; n: LONGINT; s-: ARRAY OF CHAR): BOOLEAN;
  VAR j: LONGINT;
BEGIN
  j := 0;
  WHILE (s[j] # 0X) & (j < n) & (d[j] = s[j]) DO INC(j) END;
  RETURN s[j] = 0X
END Starts;

(* e from its own file, supplied or mounted by path; FALSE, with why, if
   it can't be read *)
(* Type 1 *)

(* Whether d[i..] begins with s *)
PROCEDURE At(d: S.String; n, i: LONGINT; s-: ARRAY OF CHAR): BOOLEAN;
  VAR j: LONGINT;
BEGIN
  j := 0;
  WHILE (s[j] # 0X) & (i + j < n) & (d[i + j] = s[j]) DO INC(j) END;
  RETURN s[j] = 0X
END At;

PROCEDURE HexDigit(ch: CHAR): INTEGER;
BEGIN
  IF (ch >= "0") & (ch <= "9") THEN RETURN ORD(ch) - ORD("0")
  ELSIF (ch >= "A") & (ch <= "F") THEN RETURN ORD(ch) - ORD("A") + 10
  ELSIF (ch >= "a") & (ch <= "f") THEN RETURN ORD(ch) - ORD("a") + 10
  ELSE RETURN -1
  END
END HexDigit;

(* The Type 1 font's three parts, in s, their lengths in l1, l2 and l3;
   FALSE if it isn't framed as a Type 1 font *)
PROCEDURE Type1(e: Embed; s: Out.Stream; VAR l1, l2, l3: LONGINT): BOOLEAN;
  VAR d: S.String; n, i, len, cm, t, k, zeros: LONGINT; type, part, h, lo: INTEGER;
    hex: BOOLEAN;
    t1, t2, t3: Out.Stream;
BEGIN
  d := e.data; n := e.n;
  IF e.kind = Urw.Pfb THEN
    (* segments: text, binary, text, then the end; the text before the
       first binary one is part 1, the binary ones part 2, the rest 3 *)
    t1 := Out.New(); t2 := Out.New(); t3 := Out.New();
    l1 := 0; l2 := 0; l3 := 0; i := 0; part := 1;
    LOOP
      IF (i + 2 > n) OR (ORD(d[i]) # 80H) THEN RETURN FALSE END;
      type := ORD(d[i + 1]);
      IF type = 3 THEN EXIT END;
      IF i + 6 > n THEN RETURN FALSE END;
      len := ORD(d[i + 2]) + 100H * ORD(d[i + 3]) + 10000H * ORD(d[i + 4])
        + 1000000H * ORD(d[i + 5]);
      INC(i, 6);
      IF (len < 0) OR (len > n - i) THEN RETURN FALSE END;
      IF type = 2 THEN
        IF part = 3 THEN RETURN FALSE END;
        part := 2;
        FOR k := i TO i + len - 1 DO Out.Char(t2, d[k]) END;
        INC(l2, len)
      ELSIF type = 1 THEN
        IF part = 2 THEN part := 3 END;
        IF part = 1 THEN
          FOR k := i TO i + len - 1 DO Out.Char(t1, d[k]) END; INC(l1, len)
        ELSE
          FOR k := i TO i + len - 1 DO Out.Char(t3, d[k]) END; INC(l3, len)
        END
      ELSE RETURN FALSE
      END;
      INC(i, len)
    END;
    IF (l1 = 0) OR (l2 = 0) THEN RETURN FALSE END;
    Out.Append(s, t1); Out.Append(s, t2); Out.Append(s, t3);
    RETURN TRUE
  ELSE
    (* text up to eexec and the white space after it; then the
       encrypted part, binary (URW's .t1) or in hex digits (a PFA), up to
       the trailer: the 512 zeros before cleartomark, white space among
       them, counted so that a last binary byte "0" stays the part's *)
    i := 0;
    WHILE (i < n) & ~At(d, n, i, "eexec") DO INC(i) END;
    IF i = n THEN RETURN FALSE END;
    INC(i, 5);
    WHILE (i < n) & ((d[i] = " ") OR (d[i] = 09X) OR (d[i] = 0DX) OR (d[i] = 0AX)) DO
      INC(i)
    END;
    l1 := i;
    cm := n - 11;
    WHILE (cm >= i) & ~At(d, n, cm, "cleartomark") DO DEC(cm) END;
    IF cm < i THEN RETURN FALSE END;
    t := cm; zeros := 0;
    WHILE (t > i) & (zeros < 512) & ((d[t - 1] = "0") OR (d[t - 1] = " ")
        OR (d[t - 1] = 09X) OR (d[t - 1] = 0DX) OR (d[t - 1] = 0AX)) DO
      DEC(t);
      IF d[t] = "0" THEN INC(zeros) END
    END;
    IF zeros < 512 THEN RETURN FALSE END;
    FOR k := 0 TO l1 - 1 DO Out.Char(s, d[k]) END;
    hex := (t - l1 >= 4);
    FOR k := l1 TO l1 + 3 DO
      IF hex & (HexDigit(d[k]) < 0) THEN hex := FALSE END
    END;
    IF hex THEN
      l2 := 0; h := -1; k := l1;
      WHILE k < t DO
        lo := HexDigit(d[k]);
        IF lo >= 0 THEN
          IF h < 0 THEN h := lo
          ELSE Out.Char(s, CHR(h * 16 + lo)); INC(l2); h := -1
          END
        ELSIF ~((d[k] = " ") OR (d[k] = 09X) OR (d[k] = 0DX) OR (d[k] = 0AX)) THEN
          RETURN FALSE
        END;
        INC(k)
      END
    ELSE
      l2 := t - l1;
      FOR k := l1 TO t - 1 DO Out.Char(s, d[k]) END
    END;
    IF l2 = 0 THEN RETURN FALSE END;
    l3 := n - t;
    FOR k := t TO n - 1 DO Out.Char(s, d[k]) END;
    RETURN TRUE
  END
END Type1;

(* Frames a Type 1 font when it is read, keeping its parts for Write, so
   that one that can't be embedded is known before its widths are used *)
PROCEDURE Frame(e: Embed; VAR why: ARRAY OF CHAR): BOOLEAN;
BEGIN
  e.t1 := Out.New();
  IF ~Type1(e, e.t1, e.l1, e.l2, e.l3) THEN
    e.t1 := NIL; COPY("not framed as a Type 1 font", why); RETURN FALSE
  END;
  RETURN TRUE
END Frame;

PROCEDURE FromSource(e: Embed; src: Source; VAR why: ARRAY OF CHAR): BOOLEAN;
  VAR p: Source;
BEGIN
  e.path := src.path;
  IF ~DpostFont.Slurp(src.path^, e.data, e.n) THEN
    COPY("can't be read", why); RETURN FALSE
  END;
  p := FindSource(mounted, e.base^);
  IF p # NIL THEN e.mount := p.mount END;
  IF (src.type = NIL) OR S.Equal(src.type^, "otf") OR S.Equal(src.type^, "ttf") THEN
    e.kind := Urw.Otf; RETURN ReadOtf(e, why)
  ELSIF S.Equal(src.type^, "pfb") THEN e.kind := Urw.Pfb
  ELSIF Starts(e.data, e.n, "%!PS-TrueTypeFont") THEN
    COPY("a Type 42 font, which PDF can't embed", why); RETURN FALSE
  ELSE e.kind := Urw.Pfa
  END;
  ReadClear(e);
  IF e.fontName = NIL THEN COPY("no FontName", why); RETURN FALSE END;
  RETURN Frame(e, why)
END FromSource;

(* A new embedding of font base, with nothing read yet *)
PROCEDURE New(base-: ARRAY OF CHAR): Embed;
  VAR e: Embed; i: INTEGER;
BEGIN
  NEW(e); e.base := S.New(base); e.otf := NIL; e.used := NIL; e.uni := NIL;
  FOR i := 0 TO NBuckets - 1 DO e.glyphs[i] := NIL END;
  e.fontName := NIL; e.name := NIL; e.written := FALSE;
  FOR i := 0 TO 3 DO e.bbox[i] := 0 END;
  e.italicAngle := 0; e.ascent := 0; e.descent := 0; e.capHeight := 0;
  e.stemV := 80; e.flags := 0;
  e.found := NIL; e.kind := -1; e.path := NIL; e.data := NIL; e.n := 0;
  e.afm := NIL; e.afmN := 0; e.mount := NIL; e.anyGlyph := FALSE; e.cid := FALSE;
  e.t1 := NIL; e.l1 := 0; e.l2 := 0; e.l3 := 0;
  RETURN e
END New;

(* The embedding of font base, or NIL if it isn't embedded: not supplied,
   mounted by path or one of the 35 (or Varitimes), not found, or not
   read, warned of once. A font's own file comes first: a supplied
   font's (#3a), then one mounted by path (#2a), then URW's. *)
PROCEDURE Get*(f: P.File; base-: ARRAY OF CHAR): Embed;
  VAR e: Embed; m: Missing; why: ARRAY 128 OF CHAR; ok: BOOLEAN;
    src: Source;
BEGIN
  e := embeds;
  WHILE (e # NIL) & ~S.Equal(e.base^, base) DO e := e.next END;
  IF e # NIL THEN RETURN e END;
  m := missing;
  WHILE (m # NIL) & ~S.Equal(m.name^, base) DO m := m.next END;
  IF m # NIL THEN RETURN NIL END;
  e := New(base);
  src := FindSource(supplied, base);
  IF src = NIL THEN src := FindSource(mounted, base) END;
  ok := FALSE;
  IF src # NIL THEN
    ok := FromSource(e, src, why);
    IF ~ok & (Urw.Find(base) # NIL) THEN
      (* the font's own file can't be embedded: URW's, whose widths
         troff's AFM gave, stands in for it *)
      RoffDiag.Begin; RoffDiag.String("font "); RoffDiag.String(base);
      RoffDiag.String(": "); RoffDiag.String(e.path^); RoffDiag.String(": ");
      RoffDiag.String(why); RoffDiag.String(": URW's embedded in its place");
      C.Fail(FALSE);
      e := New(base); src := NIL
    END
  END;
  IF src = NIL THEN
    e.found := Urw.Find(base);
    IF e.found = NIL THEN
      ok := FALSE; why := ""
    ELSE
      e.kind := e.found.kind; e.path := e.found.path; e.data := e.found.data;
      e.n := e.found.n; e.afm := e.found.afm; e.afmN := e.found.afmN;
      IF e.found.kind = Urw.Otf THEN
        e.fontName := S.Basename(e.found.path^);
        e.fontName := S.Sub(e.fontName^, 0, S.Length(e.fontName^) - 4);  (* ".otf" *)
        ok := ReadOtf(e, why)
      ELSE
        ReadAfm(e); ok := e.fontName # NIL;
        IF ~ok THEN why := "no FontName in its AFM"
        ELSE ok := Frame(e, why)
        END
      END
    END
  END;
  IF ~ok THEN
    NEW(m); m.name := S.New(base); m.next := missing; missing := m;
    IF e.path = NIL THEN
      Warn("font ", base, " not found in URWFONTDIRS: not embedded")
    ELSE
      RoffDiag.Begin; RoffDiag.String("font "); RoffDiag.String(base);
      RoffDiag.String(": "); RoffDiag.String(e.path^); RoffDiag.String(": ");
      RoffDiag.String(why); RoffDiag.String(": not embedded"); C.Fail(FALSE)
    END;
    RETURN NIL
  END;
  IF (e.found # NIL) & e.found.standIn THEN
    RoffDiag.Begin; RoffDiag.String("font "); RoffDiag.String(base);
    RoffDiag.String(" has no URW font: "); RoffDiag.String(e.fontName^);
    RoffDiag.String(" embedded in its place"); C.Fail(FALSE)
  END;
  IF (e.found # NIL) & e.found.serif THEN e.flags := e.flags + Serif END;
  IF e.cid OR (e.found # NIL) & e.found.symbolic THEN e.flags := e.flags + Symbolic
  ELSE e.flags := e.flags + Nonsymbolic
  END;
  IF e.italicAngle # 0 THEN e.flags := e.flags + Italic END;
  e.desc := P.Reserve(f);
  e.next := embeds; embeds := e;
  RETURN e
END Get;

(* Whether the font is TrueType: a CIDFontType2 *)
PROCEDURE TrueType*(e: Embed): BOOLEAN;
BEGIN
  RETURN (e.otf # NIL) & (e.otf.outlines = OT.trueType)
END TrueType;

(* The number of glyph ids of a CIDFont *)
PROCEDURE NumGlyphs*(e: Embed): LONGINT;
BEGIN
  RETURN e.otf.numGlyphs
END NumGlyphs;

(* The id of glyph name in a CIDFont, after Use; 0, .notdef, if it
   hasn't it *)
PROCEDURE Gid*(e: Embed; name-: ARRAY OF CHAR): LONGINT;
  VAR g: Glyph;
BEGIN
  g := Lookup(e, name);
  IF (g = NIL) OR ~g.has OR (g.gid < 0) THEN RETURN 0 END;
  RETURN g.gid
END Gid;

(* Glyph name is used; warned of, once, if the font hasn't it *)
(* The Unicode code the font's cmap gives glyph g, 0 if none *)
PROCEDURE GlyphUnicode*(e: Embed; g: LONGINT): LONGINT;
BEGIN
  IF (e.uni = NIL) OR (g < 0) OR (g >= LEN(e.uni^)) THEN RETURN 0 END;
  RETURN e.uni[g]
END GlyphUnicode;

PROCEDURE Use*(e: Embed; name-: ARRAY OF CHAR);
  VAR g: Glyph;
BEGIN
  g := Lookup(e, name);
  IF (g = NIL) & e.anyGlyph THEN g := AddGlyph(e, name, -1); g.used := TRUE
  ELSIF g = NIL THEN
    g := AddGlyph(e, name, -1); g.has := FALSE;
    RoffDiag.Begin; RoffDiag.String("font "); RoffDiag.String(e.base^);
    RoffDiag.String(" ("); RoffDiag.String(e.fontName^);
    RoffDiag.String(") has no glyph "); RoffDiag.String(name); C.Fail(FALSE)
  ELSIF g.has THEN
    g.used := TRUE;
    IF e.used # NIL THEN e.used[g.gid] := TRUE END
  END
END Use;

(* The bottom and top of the font's box (FontBBox), in thousandths of
   an em: dpdf's reverse video, as color.ps's drawrvbox measures it *)
PROCEDURE FontBox*(e: Embed; VAR lly, ury: LONGREAL);
BEGIN
  lly := e.bbox[1]; ury := e.bbox[3]
END FontBox;

(* The lower left of glyph name's box, in thousandths of an em; FALSE
   if the font hasn't the glyph, or its box can't be had *)
PROCEDURE Box*(e: Embed; name-: ARRAY OF CHAR; VAR llx, lly: LONGREAL): BOOLEAN;
  VAR g: Glyph; x0, y0, x1, y1: LONGREAL; ix0, iy0, ix1, iy1: LONGINT;
BEGIN
  g := Lookup(e, name);
  IF (g = NIL) OR ~g.has THEN RETURN FALSE END;
  IF ~g.boxed & (e.otf # NIL) & (g.gid >= 0) THEN
    IF e.otf.outlines = OT.trueType THEN
      IF ~OT.GlyfBox(e.otf, g.gid, ix0, iy0, ix1, iy1) THEN RETURN FALSE END;
      x0 := ix0; y0 := iy0
    ELSIF ~Cff.Box(e.otf.cffFont, g.gid, x0, y0, x1, y1) THEN RETURN FALSE
    END;
    g.llx := x0 * 1000 / e.otf.unitsPerEm; g.lly := y0 * 1000 / e.otf.unitsPerEm;
    g.boxed := TRUE
  END;
  llx := g.llx; lly := g.lly;
  RETURN g.boxed
END Box;


(* Writing *)

(* The name the PDF font gives as BaseFont, after Write *)
PROCEDURE Name*(e: Embed): S.String;
BEGIN
  RETURN e.name
END Name;

(* The descriptor's object *)
PROCEDURE Desc*(e: Embed): LONGINT;
BEGIN
  RETURN e.desc
END Desc;

(* Adds " key v" to d, at d[k], k moved past it *)
PROCEDURE Dict(VAR d: ARRAY OF CHAR; VAR k: INTEGER; key-: ARRAY OF CHAR; v: LONGINT);
  VAR n: ARRAY 24 OF CHAR; i, j: INTEGER;
BEGIN
  i := 0;
  REPEAT n[i] := CHR(ORD("0") + v MOD 10); v := v DIV 10; INC(i) UNTIL v = 0;
  IF k > 0 THEN d[k] := " "; INC(k) END;
  j := 0;
  WHILE key[j] # 0X DO d[k] := key[j]; INC(k); INC(j) END;
  d[k] := " "; INC(k);
  WHILE i > 0 DO DEC(i); d[k] := n[i]; INC(k) END;
  d[k] := 0X
END Dict;

(* Type 1 subsets (chunk 4's #2b): the private part, after eexec, is
   decrypted, its CharStrings cut to the glyphs used, .notdef and the
   parts seac puts together, its Subrs and everything else kept, and
   encrypted again with the same four bytes first; FontName in the
   clear part is given the subset's tag. A font whose private part
   isn't laid out as Type 1 Font Format's chapter 2 lays it out is
   embedded whole, as before. *)

PROCEDURE Xor(a, b: LONGINT): LONGINT;
  VAR r, bit: LONGINT;
BEGIN
  r := 0; bit := 1;
  WHILE (a > 0) OR (b > 0) DO
    IF ODD(a) # ODD(b) THEN INC(r, bit) END;
    a := a DIV 2; b := b DIV 2; bit := bit * 2
  END;
  RETURN r
END Xor;

(* d[from .. from+n-1], decrypted with key, in p[0 .. n-1] *)
PROCEDURE Decrypt(d: S.String; from, n, key: LONGINT; VAR p: S.String);
  VAR r: HUGEINT; i, c: LONGINT;
BEGIN
  NEW(p, n + 1); r := key;
  FOR i := 0 TO n - 1 DO
    c := ORD(d[from + i]);
    p[i] := CHR(Xor(c, SHORT(r DIV 256)));
    r := ((c + r) * C1 + C2) MOD 65536
  END;
  p[n] := 0X
END Decrypt;

(* p[0 .. n-1], encrypted with eexec's key, onto s *)
PROCEDURE Encrypt(s: Out.Stream; p: S.String; n: LONGINT);
  VAR r: HUGEINT; i, c: LONGINT;
BEGIN
  r := EexecKey;
  FOR i := 0 TO n - 1 DO
    c := Xor(ORD(p[i]), SHORT(r DIV 256));
    Out.Char(s, CHR(c));
    r := ((c + r) * C1 + C2) MOD 65536
  END
END Encrypt;

PROCEDURE Blank(ch: CHAR): BOOLEAN;
BEGIN
  RETURN (ch = " ") OR (ch = 09X) OR (ch = 0AX) OR (ch = 0DX) OR (ch = 0CX)
    OR (ch = 0X)
END Blank;

(* Whether ch ends a PostScript name *)
PROCEDURE Delim(ch: CHAR): BOOLEAN;
BEGIN
  RETURN Blank(ch) OR (ch = "/") OR (ch = "[") OR (ch = "]") OR (ch = "{")
    OR (ch = "}") OR (ch = "(") OR (ch = ")") OR (ch = "<") OR (ch = ">")
    OR (ch = "%")
END Delim;

PROCEDURE SkipBlanks(p: S.String; n: LONGINT; VAR i: LONGINT);
BEGIN
  WHILE (i < n) & Blank(p[i]) DO INC(i) END
END SkipBlanks;

(* The token at p[i..], after blanks: from a to i *)
PROCEDURE Token(p: S.String; n: LONGINT; VAR i, a: LONGINT);
BEGIN
  SkipBlanks(p, n, i); a := i;
  IF (i < n) & (p[i] = "/") THEN INC(i) END;
  WHILE (i < n) & ~Delim(p[i]) DO INC(i) END
END Token;

(* Whether the token p[a .. i-1] is s *)
PROCEDURE Is(p: S.String; a, i: LONGINT; s-: ARRAY OF CHAR): BOOLEAN;
  VAR j: LONGINT;
BEGIN
  j := 0;
  WHILE (a + j < i) & (s[j] # 0X) & (p[a + j] = s[j]) DO INC(j) END;
  RETURN (a + j = i) & (s[j] = 0X)
END Is;

(* The integer at p[i..], after blanks; FALSE if there is none *)
PROCEDURE Int(p: S.String; n: LONGINT; VAR i, v: LONGINT): BOOLEAN;
  VAR neg: BOOLEAN; a: LONGINT;
BEGIN
  SkipBlanks(p, n, i);
  neg := (i < n) & (p[i] = "-");
  IF neg THEN INC(i) END;
  a := i; v := 0;
  WHILE (i < n) & (p[i] >= "0") & (p[i] <= "9") & (i - a < 9) DO
    v := v * 10 + ORD(p[i]) - ORD("0"); INC(i)
  END;
  IF neg THEN v := -v END;
  RETURN (i > a) & ((i = n) OR Delim(p[i]))
END Int;

(* The first token s in p[i .. n-1], i moved past it; FALSE if none *)
PROCEDURE Seek(p: S.String; n: LONGINT; VAR i: LONGINT; s-: ARRAY OF CHAR): BOOLEAN;
  VAR a: LONGINT;
BEGIN
  LOOP
    Token(p, n, i, a);
    IF i = a THEN
      IF i >= n THEN RETURN FALSE END;
      INC(i)  (* a delimiter alone *)
    ELSIF Is(p, a, i, s) THEN RETURN TRUE
    END
  END
END Seek;

(* "len RD " and the len bytes after it: cs where they begin *)
PROCEDURE Binary(p: S.String; n: LONGINT; VAR i, cs, len: LONGINT): BOOLEAN;
  VAR a: LONGINT;
BEGIN
  IF ~Int(p, n, i, len) OR (len < 0) THEN RETURN FALSE END;
  Token(p, n, i, a);
  IF (i = a) OR (i >= n) THEN RETURN FALSE END;
  cs := i + 1;  (* one blank after RD *)
  IF cs + len > n THEN RETURN FALSE END;
  i := cs + len;
  RETURN TRUE
END Binary;

(* The glyphs StandardEncoding gives seac's base and accent codes, in
   glyph c's charstring, if it is built by seac; "" otherwise *)
PROCEDURE Seac(p: S.String; c: CharString; lenIV: LONGINT; VAR base, accent: S.String);
  VAR d: S.String; i, n, v, b, top: LONGINT; st: ARRAY 24 OF LONGINT;
BEGIN
  base := NIL; accent := NIL;
  IF lenIV >= 0 THEN Decrypt(p, c.cs, c.len, CharKey, d); i := lenIV
  ELSE d := p; i := c.cs; n := c.cs + c.len
  END;
  IF lenIV >= 0 THEN n := c.len END;
  top := 0;
  WHILE i < n DO
    b := ORD(d[i]); INC(i);
    IF b >= 32 THEN
      IF b <= 246 THEN v := b - 139
      ELSIF b <= 250 THEN
        IF i >= n THEN RETURN END;
        v := (b - 247) * 256 + ORD(d[i]) + 108; INC(i)
      ELSIF b <= 254 THEN
        IF i >= n THEN RETURN END;
        v := -(b - 251) * 256 - ORD(d[i]) - 108; INC(i)
      ELSE
        IF i + 4 > n THEN RETURN END;
        v := ORD(d[i]) * 1000000H + ORD(d[i + 1]) * 10000H + ORD(d[i + 2]) * 100H
          + ORD(d[i + 3]);
        INC(i, 4)
      END;
      IF top < LEN(st) THEN st[top] := v; INC(top) END
    ELSIF b = 12 THEN
      IF i >= n THEN RETURN END;
      b := ORD(d[i]); INC(i);
      IF b = 6 THEN
        IF top >= 5 THEN
          base := PdfEnc.Name(PdfEnc.Standard, SHORT(st[top - 2]));
          accent := PdfEnc.Name(PdfEnc.Standard, SHORT(st[top - 1]))
        END;
        RETURN
      ELSIF b = 16 THEN (* callothersubr: its results stay *)
      ELSE top := 0
      END
    ELSE top := 0
    END
  END
END Seac;

PROCEDURE KeepName(list: CharString; name: S.String);
BEGIN
  IF name = NIL THEN RETURN END;
  WHILE (list # NIL) & ~S.Equal(list.name^, name^) DO list := list.next END;
  IF list # NIL THEN list.kept := TRUE END
END KeepName;

(* s's bytes, n of them, as a string *)
PROCEDURE Flatten(s: Out.Stream; n: LONGINT): S.String;
  VAR c: Out.Cursor; d: Out.Data; m, k, i: LONGINT; r: S.String;
BEGIN
  NEW(r, n + 1); k := 0; Out.Open(s, c);
  WHILE Out.Next(c, d, m) DO
    FOR i := 0 TO m - 1 DO r[k] := d[i]; INC(k) END
  END;
  r[n] := 0X;
  RETURN r
END Flatten;

(* The subset of the Type 1 font, its parts in s and their lengths in
   l1, l2, l3, named name: FALSE, with nothing in s, if its private
   part isn't laid out as Type 1 Font Format's chapter 2 lays it out *)
PROCEDURE Type1Subset(e: Embed; s: Out.Stream; VAR name: S.String;
    VAR l1, l2: LONGINT): BOOLEAN;
  VAR t, p: S.String; n, i, a, k, count, lenIV, cs, len, rest, start,
      fn0, fn1: LONGINT;
    first, last, c: CharString; g: Glyph; more: BOOLEAN;
    base, accent: S.String; h: HUGEINT; tag: ARRAY 8 OF CHAR;
    o: Out.Stream;

  PROCEDURE Mix(v: LONGINT);
  BEGIN h := ((h MOD 1000000H) * 1000193H + v) MOD 100000000H
  END Mix;

  PROCEDURE MixName(x-: ARRAY OF CHAR);
    VAR j: LONGINT;
  BEGIN
    j := 0;
    WHILE (j < LEN(x)) & (x[j] # 0X) DO Mix(ORD(x[j])); INC(j) END;
    Mix(0)
  END MixName;

BEGIN
  t := Flatten(e.t1, e.l1 + e.l2 + e.l3);
  Decrypt(t, e.l1, e.l2, EexecKey, p); n := e.l2;
  (* lenIV, 4 unless the Private dictionary says *)
  i := 4; lenIV := 4;
  IF Seek(p, n, i, "/lenIV") & ~Int(p, n, i, lenIV) THEN RETURN FALSE END;
  (* the Subrs, passed over: their bytes may hold anything *)
  i := 4;
  IF Seek(p, n, i, "/Subrs") THEN
    IF ~Int(p, n, i, count) THEN RETURN FALSE END;
    FOR k := 1 TO count DO
      IF ~Seek(p, n, i, "dup") OR ~Int(p, n, i, a) OR ~Binary(p, n, i, cs, len) THEN
        RETURN FALSE
      END
    END
  ELSE i := 4
  END;
  IF ~Seek(p, n, i, "/CharStrings") OR ~Seek(p, n, i, "begin") THEN RETURN FALSE END;
  first := NIL; last := NIL;
  LOOP
    SkipBlanks(p, n, i); start := i;
    Token(p, n, i, a);
    IF i = a THEN RETURN FALSE
    ELSIF p[a] = "/" THEN
      (* not S.Sub, which stops at a 0X: eexec's four bytes may be *)
      NEW(c); NEW(c.name, i - a); c.start := start;
      FOR k := a + 1 TO i - 1 DO c.name[k - a - 1] := p[k] END;
      c.name[i - a - 1] := 0X;
      c.kept := FALSE; c.scanned := FALSE; c.next := NIL;
      IF ~Binary(p, n, i, c.cs, c.len) THEN RETURN FALSE END;
      IF last = NIL THEN first := c ELSE last.next := c; c.end := 0 END;
      IF last # NIL THEN last.end := start END;
      last := c
    ELSIF Is(p, a, i, "end") THEN
      rest := a; EXIT
    END
    (* else ND, |-, noaccess def: the entry's end *)
  END;
  IF first = NIL THEN RETURN FALSE END;
  last.end := rest;
  (* the glyphs kept: those used, .notdef, and seac's parts *)
  c := first;
  WHILE c # NIL DO
    g := Lookup(e, c.name^);
    c.kept := S.Equal(c.name^, ".notdef") OR (g # NIL) & g.used;
    c := c.next
  END;
  REPEAT
    more := FALSE; c := first;
    WHILE c # NIL DO
      IF c.kept & ~c.scanned THEN
        c.scanned := TRUE; more := TRUE;
        Seac(p, c, lenIV, base, accent);
        KeepName(first, base); KeepName(first, accent)
      END;
      c := c.next
    END
  UNTIL ~more;
  (* the tag, from the font's name and the glyphs kept *)
  h := 811C9DC5H; MixName(e.fontName^);
  c := first;
  WHILE c # NIL DO
    IF c.kept THEN MixName(c.name^) END;
    c := c.next
  END;
  FOR k := 0 TO 5 DO tag[k] := CHR(ORD("A") + SHORT(h MOD 26)); h := h DIV 26 END;
  tag[6] := 0X;
  name := S.Concat3(tag, "+", e.fontName^);
  (* the clear part, with FontName's tag *)
  i := 0;
  IF ~Seek(t, e.l1, i, "/FontName") THEN RETURN FALSE END;
  Token(t, e.l1, i, fn0); fn1 := i;
  IF (fn1 = fn0) OR (t[fn0] # "/") THEN RETURN FALSE END;
  o := Out.New();
  Out.Bytes(o, t^, fn0 + 1); Out.String(o, name^);
  FOR k := fn1 TO e.l1 - 1 DO Out.Char(o, t[k]) END;
  l1 := SHORT(Out.Length(o));
  (* the private part, the kept entries alone *)
  NEW(t, n + 1); k := 0;
  FOR i := 0 TO first.start - 1 DO t[k] := p[i]; INC(k) END;
  c := first;
  WHILE c # NIL DO
    IF c.kept THEN
      FOR i := c.start TO c.end - 1 DO t[k] := p[i]; INC(k) END
    END;
    c := c.next
  END;
  FOR i := rest TO n - 1 DO t[k] := p[i]; INC(k) END;
  Encrypt(o, t, k);
  l2 := k;
  (* the trailer *)
  t := Flatten(e.t1, e.l1 + e.l2 + e.l3);
  FOR i := e.l1 + e.l2 TO e.l1 + e.l2 + e.l3 - 1 DO Out.Char(o, t[i]) END;
  Out.Append(s, o);
  RETURN TRUE
END Type1Subset;

(* The embedded font and its descriptor, once: the name it is given is
   known after *)
PROCEDURE Write*(f: P.File; e: Embed);
  VAR o, s: Out.Stream; file: LONGINT; k, dn: INTEGER; g: LONGINT; keep: Cff.Used;
    tag: ARRAY 8 OF CHAR; out: OT.Bytes; len: LONGINT;
    why: ARRAY 128 OF CHAR; dict: ARRAY 96 OF CHAR; ok: BOOLEAN;
    sub: Out.Stream; l1, l2: LONGINT;
BEGIN
  IF e.written THEN RETURN END;
  e.written := TRUE;
  file := 0; s := Out.New();
  IF e.otf # NIL THEN
    NEW(keep, e.otf.numGlyphs);
    FOR g := 0 TO e.otf.numGlyphs - 1 DO keep[g] := e.used[g] END;
    keep[0] := TRUE;
    Subset.Tag(e.otf, e.fontName^, keep, tag);
    e.name := S.Concat3(tag, "+", e.fontName^);
    ok := Subset.Subset(e.otf, keep, e.name^, NIL, out, len, why);
    IF ok THEN
      Out.Bytes(s, out^, len);
      file := P.Reserve(f);
      IF e.otf.outlines = OT.trueType THEN
        dn := 0; Dict(dict, dn, "/Length1", len); P.Stream(f, file, dict, s)
      ELSIF e.cid THEN P.Stream(f, file, "/Subtype /CIDFontType0C", s)
      ELSE P.Stream(f, file, "/Subtype /Type1C", s)
      END
    END
  ELSE
    (* a subset if its private part can be read, else whole *)
    sub := Out.New();
    IF Type1Subset(e, sub, e.name, l1, l2) THEN e.t1 := sub
    ELSE e.name := e.fontName; l1 := e.l1; l2 := e.l2
    END;
    dn := 0; Dict(dict, dn, "/Length1", l1); Dict(dict, dn, "/Length2", l2);
    Dict(dict, dn, "/Length3", e.l3);
    file := P.Reserve(f); P.Stream(f, file, dict, e.t1); e.t1 := NIL;
    ok := TRUE
  END;
  IF ~ok THEN
    RoffDiag.Begin; RoffDiag.String("font "); RoffDiag.String(e.base^);
    RoffDiag.String(": "); RoffDiag.String(e.path^); RoffDiag.String(": ");
    RoffDiag.String(why); RoffDiag.String(": not embedded"); C.Fail(FALSE)
  END;
  o := f.out;
  P.Begin(f, e.desc);
  Out.String(o, "<< /Type /FontDescriptor /FontName "); P.Name(o, e.name^);
  Out.String(o, " /Flags "); Out.Int(o, e.flags); Out.Ln(o);
  Out.String(o, "/FontBBox [");
  FOR k := 0 TO 3 DO Out.Char(o, " "); P.Real(o, e.bbox[k], 0) END;
  Out.String(o, " ] /ItalicAngle "); P.Real(o, e.italicAngle, 2); Out.Ln(o);
  Out.String(o, "/Ascent "); P.Real(o, e.ascent, 0);
  Out.String(o, " /Descent "); P.Real(o, e.descent, 0);
  Out.String(o, " /CapHeight "); P.Real(o, e.capHeight, 0);
  Out.String(o, " /StemV "); P.Real(o, e.stemV, 0); Out.Ln(o);
  IF ok THEN
    IF e.otf = NIL THEN Out.String(o, "/FontFile ")
    ELSIF e.otf.outlines = OT.trueType THEN Out.String(o, "/FontFile2 ")
    ELSE Out.String(o, "/FontFile3 ")
    END;
    P.Ref(o, file); Out.Ln(o)
  END;
  Out.String(o, ">>"); Out.Ln(o);
  P.End(f)
END Write;

BEGIN
  embeds := NIL; missing := NIL; supplied := NIL; mounted := NIL
END DpdfEmbed.
