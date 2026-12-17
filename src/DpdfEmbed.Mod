MODULE DpdfEmbed;
(* DpdfEmbed: the fonts dpdf embeds (PLAN.md, Phase 16.4, chunk 3): for
   a standard PostScript font, the URW font DpdfUrw finds, with its
   FontDescriptor. An OpenType font (CFF outlines) is embedded as the
   subset of the glyphs the document uses, a bare CFF table in
   FontFile3 (/Subtype /Type1C), named with a subset tag; a Type 1
   font whole, in FontFile, its text, binary and trailer parts as
   Length1, Length2 and Length3 give them (#3b). Every PDF font of a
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
   PFA; PDF's FontFile takes it binary.

   Sources: the PDF Reference, 1.7, sections 5.5.3 (subset tags), 5.7
   (font descriptors) and 5.8 (embedded fonts); Adobe's Type 1 Font
   Format, chapter 2 (the PFB segments, eexec's part), and its AFM
   specification, version 4.1.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT SYSTEM, S := RoffStrings, Out := DpostOut, P := PdfFile, RoffDiag,
  C := DpostCore, Urw := DpdfUrw, OT := OpenType, Cff := OpenTypeCff,
  Subset := OpenTypeSubset;

CONST
  NBuckets = 512;

  (* the descriptor's flags *)
  FixedPitch = 1; Serif = 2; Symbolic = 4; Nonsymbolic = 32; Italic = 64;

TYPE
  (* a glyph of the font, by name: its id (OpenType), whether the font
     has it, and its box's lower left, in thousandths of an em *)
  Glyph = POINTER TO GlyphDesc;
  GlyphDesc = RECORD
    name: S.String;
    gid: LONGINT;
    has, boxed: BOOLEAN;
    llx, lly: LONGREAL;
    next: Glyph
  END;

  Embed* = POINTER TO EmbedDesc;
  EmbedDesc* = RECORD
    base: S.String;  (* the standard font's name *)
    found: Urw.Found;
    otf: OT.Font;  (* an OpenType font's tables, else NIL *)
    used: Cff.Used;  (* the glyphs used, by id *)
    glyphs: ARRAY NBuckets OF Glyph;
    fontName: S.String;  (* the URW font's own name *)
    name: S.String;  (* the BaseFont's and FontName's: tagged, if a subset *)
    desc: INTEGER;  (* the descriptor's object *)
    written: BOOLEAN;
    (* the descriptor's values, in thousandths of an em *)
    bbox: ARRAY 4 OF LONGREAL;
    italicAngle, ascent, descent, capHeight, stemV: LONGREAL;
    flags: INTEGER;
    next: Embed
  END;

  (* a standard font looked for and not found, so warned of once *)
  Missing = POINTER TO MissingDesc;
  MissingDesc = RECORD name: S.String; next: Missing END;

VAR
  embeds: Embed;
  missing: Missing;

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
  g.boxed := FALSE; g.llx := 0; g.lly := 0;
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
  a := e.found.afm; n := e.found.afmN; p := 0;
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

(* The OpenType font's tables, its descriptor's values and its glyphs'
   names; FALSE, with why, if it can't be read *)
PROCEDURE ReadOtf(e: Embed; VAR why: ARRAY OF CHAR): BOOLEAN;
  VAR f: OT.Font; d: OT.Bytes; err: OT.Error; t, tn, g, w: LONGINT;
    name: ARRAY 256 OF CHAR; gl: Glyph;
BEGIN
  NEW(d, e.found.n + 1);
  (* a font is megabytes: one move, not a byte at a time *)
  IF e.found.n > 0 THEN
    SYSTEM.MOVE(SYSTEM.ADR(e.found.data[0]), SYSTEM.ADR(d[0]), e.found.n)
  END;
  NEW(f);
  IF ~OT.Open(f, d, e.found.n, err) THEN COPY("not an OpenType font", why); RETURN FALSE END;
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
  IF f.outlines # OT.cff THEN COPY("not CFF outlines", why); RETURN FALSE END;
  IF ~OT.ReadCff(f, err) THEN COPY(err.text, why); RETURN FALSE END;
  IF (f.cffFont.numGlyphs # f.numGlyphs) OR f.cffFont.cid THEN
    COPY("a CFF table dpdf can't embed", why); RETURN FALSE
  END;
  e.otf := f;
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
  FOR g := 0 TO f.numGlyphs - 1 DO
    e.used[g] := FALSE;
    Cff.GlyphName(f.cffFont, g, name);
    IF (name # "") & (Lookup(e, name) = NIL) THEN gl := AddGlyph(e, name, g) END
  END;
  IF f.bad OR f.cffFont.bad THEN COPY("font file damaged", why); RETURN FALSE END;
  RETURN TRUE
END ReadOtf;

(* The embedding *)

(* The standard font base's embedding, or NIL if it isn't embedded: not
   one of the 35 (or Varitimes), not found, or not read, warned of once *)
PROCEDURE Get*(f: P.File; base-: ARRAY OF CHAR): Embed;
  VAR e: Embed; m: Missing; why: ARRAY 128 OF CHAR; ok: BOOLEAN; i: INTEGER;
BEGIN
  e := embeds;
  WHILE (e # NIL) & ~S.Equal(e.base^, base) DO e := e.next END;
  IF e # NIL THEN RETURN e END;
  m := missing;
  WHILE (m # NIL) & ~S.Equal(m.name^, base) DO m := m.next END;
  IF m # NIL THEN RETURN NIL END;
  NEW(e); e.base := S.New(base); e.otf := NIL; e.used := NIL;
  FOR i := 0 TO NBuckets - 1 DO e.glyphs[i] := NIL END;
  e.fontName := NIL; e.name := NIL; e.written := FALSE;
  FOR i := 0 TO 3 DO e.bbox[i] := 0 END;
  e.italicAngle := 0; e.ascent := 0; e.descent := 0; e.capHeight := 0;
  e.stemV := 80; e.flags := 0;
  e.found := Urw.Find(base);
  IF e.found = NIL THEN
    ok := FALSE; why := ""
  ELSIF e.found.kind = Urw.Otf THEN
    e.fontName := S.Basename(e.found.path^);
    e.fontName := S.Sub(e.fontName^, 0, S.Length(e.fontName^) - 4);  (* ".otf" *)
    ok := ReadOtf(e, why)
  ELSE
    ReadAfm(e); ok := e.fontName # NIL;
    IF ~ok THEN why := "no FontName in its AFM" END
  END;
  IF ~ok THEN
    NEW(m); m.name := S.New(base); m.next := missing; missing := m;
    IF e.found = NIL THEN
      Warn("font ", base, " not found in URWFONTDIRS: not embedded")
    ELSE
      RoffDiag.Begin; RoffDiag.String("font "); RoffDiag.String(base);
      RoffDiag.String(": "); RoffDiag.String(e.found.path^); RoffDiag.String(": ");
      RoffDiag.String(why); RoffDiag.String(": not embedded"); C.Fail(FALSE)
    END;
    RETURN NIL
  END;
  IF e.found.standIn THEN
    RoffDiag.Begin; RoffDiag.String("font "); RoffDiag.String(base);
    RoffDiag.String(" has no URW font: "); RoffDiag.String(e.fontName^);
    RoffDiag.String(" embedded in its place"); C.Fail(FALSE)
  END;
  IF e.found.serif THEN e.flags := e.flags + Serif END;
  IF e.found.symbolic THEN e.flags := e.flags + Symbolic
  ELSE e.flags := e.flags + Nonsymbolic
  END;
  IF e.italicAngle # 0 THEN e.flags := e.flags + Italic END;
  e.desc := P.Reserve(f);
  e.next := embeds; embeds := e;
  RETURN e
END Get;

(* Glyph name is used; warned of, once, if the font hasn't it *)
PROCEDURE Use*(e: Embed; name-: ARRAY OF CHAR);
  VAR g: Glyph;
BEGIN
  g := Lookup(e, name);
  IF g = NIL THEN
    g := AddGlyph(e, name, -1); g.has := FALSE;
    RoffDiag.Begin; RoffDiag.String("font "); RoffDiag.String(e.base^);
    RoffDiag.String(" ("); RoffDiag.String(e.fontName^);
    RoffDiag.String(") has no glyph "); RoffDiag.String(name); C.Fail(FALSE)
  ELSIF g.has & (e.used # NIL) THEN e.used[g.gid] := TRUE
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
  VAR g: Glyph; x0, y0, x1, y1: LONGREAL;
BEGIN
  g := Lookup(e, name);
  IF (g = NIL) OR ~g.has THEN RETURN FALSE END;
  IF ~g.boxed & (e.otf # NIL) THEN
    IF ~Cff.Box(e.otf.cffFont, g.gid, x0, y0, x1, y1) THEN RETURN FALSE END;
    g.llx := x0 * 1000 / e.otf.unitsPerEm; g.lly := y0 * 1000 / e.otf.unitsPerEm;
    g.boxed := TRUE
  END;
  llx := g.llx; lly := g.lly;
  RETURN g.boxed
END Box;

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
PROCEDURE Type1(fd: Urw.Found; s: Out.Stream; VAR l1, l2, l3: LONGINT): BOOLEAN;
  VAR d: S.String; n, i, len, e, t, k, zeros: LONGINT; type, part, h, lo: INTEGER;
    hex: BOOLEAN;
    t1, t2, t3: Out.Stream;
BEGIN
  d := fd.data; n := fd.n;
  IF fd.kind = Urw.Pfb THEN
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
    e := n - 11;
    WHILE (e >= i) & ~At(d, n, e, "cleartomark") DO DEC(e) END;
    IF e < i THEN RETURN FALSE END;
    t := e; zeros := 0;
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

(* Writing *)

(* The name the PDF font gives as BaseFont, after Write *)
PROCEDURE Name*(e: Embed): S.String;
BEGIN
  RETURN e.name
END Name;

(* The descriptor's object *)
PROCEDURE Desc*(e: Embed): INTEGER;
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

(* The embedded font and its descriptor, once: the name it is given is
   known after *)
PROCEDURE Write*(f: P.File; e: Embed);
  VAR o, s: Out.Stream; file, k, dn: INTEGER; g: LONGINT; keep: Cff.Used;
    tag: ARRAY 8 OF CHAR; out: OT.Bytes; len, l1, l2, l3: LONGINT;
    why: ARRAY 128 OF CHAR; dict: ARRAY 96 OF CHAR; ok: BOOLEAN;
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
      file := P.Reserve(f); P.Stream(f, file, "/Subtype /Type1C", s)
    END
  ELSE
    e.name := e.fontName;
    ok := Type1(e.found, s, l1, l2, l3);
    IF ok THEN
      dn := 0; Dict(dict, dn, "/Length1", l1); Dict(dict, dn, "/Length2", l2);
      Dict(dict, dn, "/Length3", l3);
      file := P.Reserve(f); P.Stream(f, file, dict, s)
    ELSE why := "not framed as a Type 1 font"
    END
  END;
  IF ~ok THEN
    RoffDiag.Begin; RoffDiag.String("font "); RoffDiag.String(e.base^);
    RoffDiag.String(": "); RoffDiag.String(e.found.path^); RoffDiag.String(": ");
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
    IF e.otf # NIL THEN Out.String(o, "/FontFile3 ") ELSE Out.String(o, "/FontFile ") END;
    P.Ref(o, file); Out.Ln(o)
  END;
  Out.String(o, ">>"); Out.Ln(o);
  P.End(f)
END Write;

BEGIN
  embeds := NIL; missing := NIL
END DpdfEmbed.
