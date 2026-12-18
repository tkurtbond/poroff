MODULE DpdfFonts;
(* DpdfFonts: dpdf's fonts, as PDF fonts of 256 codes each (PLAN.md,
   Phase 16.4). troff's fonts have more characters than a simple font
   has codes, and dpdf places every glyph where troff put it (#3a), so a
   PDF font is made of the glyphs used: each one given its code in the
   base font's own encoding if that code is free, else the first free
   code, and a font whose codes are used up goes on in another PDF font
   of the same base (an overflow font). A glyph is a name and a width,
   in thousandths of an em: the same name with another width (devpost's
   tables round widths to the device's units) is another code.

   Each PDF font is a Type 1 font named by its base font, with its
   Differences from the base font's encoding, its Widths and a ToUnicode
   map (#4a), ligatures given as their letters. A standard font is
   embedded, the URW font DpdfEmbed finds for it (chunk 3), and named as
   that font is, with its FontDescriptor; its Differences then give
   every code used, since an embedded font's own encoding is its own.
   A font not found is named by its base font, for the reader's own.

   A TrueType font, or a CID-keyed CFF font, mounted by path or supplied
   (chunk 4a), is a Type 0 font instead (#1a): Identity-H, its codes two
   bytes, each a glyph's id, and a CIDFont below it with its widths (W)
   by id. A glyph's id is its code, so a glyph of another width is in
   an overflow font of the same embedded font.

   The special fonts that dpost.ps adjusts with Sdefs and S1defs
   (Symbol, and Times-Roman as S1) have glyphs moved: an adjustment
   gives the move, from the left side bearing and its height that the
   Metrics entries set, less the font's own: the embedded glyph's box,
   else the box of the glyph in Adobe's AFM, which a reader's own font
   has.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT S := RoffStrings, Out := DpostOut, P := PdfFile, PdfEnc, RoffUnimap,
  Embed := DpdfEmbed;

CONST
  (* The adjustments *)
  Plain* = 0;
  SymbolPs* = 1;  (* devps's S: Sdefs, with _Sdefsadj's underscore *)
  SymbolPost* = 2;  (* devpost's S: Sdefs *)
  Times1* = 3;  (* S1, either device's: S1defs *)

TYPE
  Font* = POINTER TO FontDesc;
  FontDesc* = RECORD
    base: S.String;  (* the base font's PostScript name *)
    adjust: INTEGER;
    enc: INTEGER;  (* PdfEnc's encoding of the base font *)
    obj-: LONGINT;  (* the object number *)
    id: INTEGER;  (* the resource's name is F and id *)
    names: ARRAY 256 OF S.String;  (* by code, NIL if free *)
    widths: ARRAY 256 OF LONGREAL;
    embed: Embed.Embed;  (* the base font's embedding, or NIL *)
    (* a Type 0 font (Wide): its glyphs and widths by id, NIL if free *)
    cid: BOOLEAN;
    gnames: POINTER TO ARRAY OF S.String;
    gwidths: POINTER TO ARRAY OF LONGREAL;
    overflow: Font;  (* the next font of the same base, or NIL *)
    next: Font  (* every font, in the order made *)
  END;

VAR
  first, last: Font;
  nfonts: INTEGER;

(* The encoding the base font has built in *)
PROCEDURE Encoding*(base-: ARRAY OF CHAR): INTEGER;
BEGIN
  IF S.Equal(base, "Symbol") THEN RETURN PdfEnc.Symbol
  ELSIF S.Equal(base, "ZapfDingbats") THEN RETURN PdfEnc.Dingbats
  ELSE RETURN PdfEnc.Standard
  END
END Encoding;

PROCEDURE NewFont(f: P.File; base: S.String; adjust: INTEGER): Font;
  VAR t: Font; i: INTEGER;
BEGIN
  NEW(t); t.base := base; t.adjust := adjust; t.enc := Encoding(base^);
  t.obj := P.Reserve(f); INC(nfonts); t.id := nfonts;
  t.embed := Embed.Get(f, base^);
  FOR i := 0 TO 255 DO t.names[i] := NIL; t.widths[i] := 0 END;
  t.cid := (t.embed # NIL) & t.embed.cid; t.gnames := NIL; t.gwidths := NIL;
  IF t.cid THEN
    NEW(t.gnames, Embed.NumGlyphs(t.embed)); NEW(t.gwidths, Embed.NumGlyphs(t.embed));
    FOR i := 0 TO SHORT(LEN(t.gnames^)) - 1 DO t.gnames[i] := NIL; t.gwidths[i] := 0 END
  END;
  t.overflow := NIL; t.next := NIL;
  IF last = NIL THEN first := t ELSE last.next := t END;
  last := t;
  RETURN t
END NewFont;

(* Whether t is a Type 0 font, its codes two bytes *)
PROCEDURE Wide*(t: Font): BOOLEAN;
BEGIN
  RETURN t.cid
END Wide;

(* Glyph name of width w in Type 0 font head: its code its id, in the
   first of head's fonts with the id free or of that width *)
PROCEDURE WideGlyph(f: P.File; head: Font; name-: ARRAY OF CHAR; w: LONGREAL;
    VAR font: Font; VAR code: INTEGER);
  VAR t: Font; g: LONGINT;
BEGIN
  Embed.Use(head.embed, name);
  g := Embed.Gid(head.embed, name);
  t := head;
  LOOP
    IF t.gnames[g] = NIL THEN
      t.gnames[g] := S.New(name); t.gwidths[g] := w; EXIT
    ELSIF t.gwidths[g] = w THEN EXIT
    END;
    IF t.overflow = NIL THEN t.overflow := NewFont(f, head.base, head.adjust) END;
    t := t.overflow
  END;
  font := t; code := SHORT(g)
END WideGlyph;

(* Whether code c of t can be given to name *)
PROCEDURE Free(t: Font; c: INTEGER): BOOLEAN;
BEGIN
  RETURN (c > 0) & (c < 256) & (t.names[c] = NIL)
END Free;

(* The font and code of the glyph name, of width w (thousandths of an
   em), in base with adjust, given one if it has none *)
PROCEDURE Glyph*(f: P.File; base: S.String; adjust: INTEGER; name-: ARRAY OF CHAR;
    w: LONGREAL; VAR font: Font; VAR code: INTEGER);
  VAR t, head: Font; c, natural: INTEGER;
BEGIN
  head := first;
  WHILE (head # NIL) & ((head.adjust # adjust) OR ~S.Equal(head.base^, base^)) DO
    head := head.next
  END;
  IF head = NIL THEN head := NewFont(f, base, adjust) END;
  IF head.cid THEN WideGlyph(f, head, name, w, font, code); RETURN END;
  t := head;
  WHILE t # NIL DO
    FOR c := 1 TO 255 DO
      IF (t.names[c] # NIL) & (t.widths[c] = w) & S.Equal(t.names[c]^, name) THEN
        font := t; code := c; RETURN
      END
    END;
    t := t.overflow
  END;
  (* its own code, then a code no glyph of the base font has, then any *)
  natural := PdfEnc.Code(head.enc, name);
  t := head;
  WHILE (t # NIL) & ~Free(t, natural) DO t := t.overflow END;
  c := natural;
  IF t = NIL THEN
    t := head; c := 256;
    WHILE (t # NIL) & (c = 256) DO
      c := 1;
      WHILE (c < 256) & ~(Free(t, c) & (PdfEnc.Name(t.enc, c) = NIL)) DO INC(c) END;
      IF c = 256 THEN
        c := 1;
        WHILE (c < 256) & ~Free(t, c) DO INC(c) END
      END;
      IF c = 256 THEN t := t.overflow END
    END;
    IF t = NIL THEN
      t := head;
      WHILE t.overflow # NIL DO t := t.overflow END;
      t.overflow := NewFont(f, base, adjust); t := t.overflow;
      c := natural;
      IF ~Free(t, c) THEN
        c := 1;
        WHILE PdfEnc.Name(t.enc, c) # NIL DO INC(c) END  (* none has all 255 *)
      END
    END
  END;
  t.names[c] := S.New(name); t.widths[c] := w;
  IF t.embed # NIL THEN Embed.Use(t.embed, name) END;
  font := t; code := c
END Glyph;

(* The move of glyph name in font t, in thousandths of an em: Sdefs'
   and S1defs' sidebearings (sbx) less the glyph's own left (llx), and
   their heights (sby); _Sdefsadj puts devps's underscore's bottom at
   -252. llx and lly are the embedded glyph's, else Adobe's AFM's. *)
PROCEDURE Adjust*(t: Font; name-: ARRAY OF CHAR; VAR dx, dy: LONGREAL);
  VAR sbx, sby, llx, lly, ellx, elly: LONGREAL; adjusted: BOOLEAN;
BEGIN
  dx := 0; dy := 0; adjusted := TRUE; sby := 0; lly := 0;
  IF (t.adjust = SymbolPs) OR (t.adjust = SymbolPost) THEN
    IF S.Equal(name, "underscore") THEN sbx := 0; llx := -2; lly := -125
    ELSIF S.Equal(name, "radical") THEN sbx := 0; llx := 10
    ELSIF S.Equal(name, "radicalex") THEN sbx := -50; llx := 480
    ELSIF S.Equal(name, "integral") THEN sbx := 100; sby := -50; llx := 2
    ELSIF S.Equal(name, "infinity") THEN sbx := 10; sby := -75; llx := 26
    ELSE adjusted := FALSE
    END
  ELSIF t.adjust = Times1 THEN
    IF S.Equal(name, "underscore") THEN sbx := 0; sby := 80; llx := 0
    ELSIF S.Equal(name, "endash") THEN sbx := 7; sby := 90; llx := 0
    ELSE adjusted := FALSE
    END
  ELSE adjusted := FALSE
  END;
  IF adjusted THEN
    IF (t.embed # NIL) & Embed.Box(t.embed, name, ellx, elly) THEN
      llx := ellx; lly := elly
    END;
    dx := sbx - llx; dy := sby;
    IF (t.adjust = SymbolPs) & S.Equal(name, "underscore") THEN dy := -(lly + 252) END
  END
END Adjust;

(* The bottom and top of t's box (FontBBox), in thousandths of an em:
   the embedded font's; for one not embedded, which the viewer finds a
   font for, about those of Adobe's Times, Helvetica and Courier *)
PROCEDURE Box*(t: Font; VAR lly, ury: LONGREAL);
BEGIN
  IF t.embed # NIL THEN Embed.FontBox(t.embed, lly, ury)
  ELSE lly := -250; ury := 900
  END
END Box;

(* The resource name of t, without its "/" *)
PROCEDURE ResName*(t: Font; VAR s: ARRAY OF CHAR);
  VAR d: ARRAY 12 OF CHAR; n, i, k: INTEGER;
BEGIN
  n := t.id; i := 0;
  REPEAT d[i] := CHR(ORD("0") + n MOD 10); n := n DIV 10; INC(i) UNTIL n = 0;
  s[0] := "F"; k := 1;
  WHILE i > 0 DO DEC(i); s[k] := d[i]; INC(k) END;
  s[k] := 0X
END ResName;

(* The fonts' entries, "/F1 5 0 R" and so on, for the Resources' Font *)
PROCEDURE Entries*(s: Out.Stream);
  VAR t: Font; r: ARRAY 16 OF CHAR;
BEGIN
  t := first;
  WHILE t # NIL DO
    ResName(t, r); Out.Char(s, " "); P.Name(s, r); Out.Char(s, " "); P.Ref(s, t.obj);
    t := t.next
  END
END Entries;

(* Unicode *)

(* The value of the hex digits name[i..i+n-1], or -1 *)
PROCEDURE HexValue(name-: ARRAY OF CHAR; i, n: INTEGER): LONGINT;
  VAR v: LONGINT; ch: CHAR;
BEGIN
  v := 0;
  WHILE n > 0 DO
    ch := name[i];
    IF (ch >= "0") & (ch <= "9") THEN v := v * 16 + ORD(ch) - ORD("0")
    ELSIF (ch >= "A") & (ch <= "F") THEN v := v * 16 + ORD(ch) - ORD("A") + 10
    ELSE RETURN -1  (* the names take upper case only *)
    END;
    INC(i); DEC(n)
  END;
  RETURN v
END HexValue;

(* Adds the Unicode text of glyph name (a component, with no "_" or
   ".") to u, as the Adobe Glyph List's rules read it; FALSE if it has
   none *)
PROCEDURE Component(name-: ARRAY OF CHAR; VAR u: ARRAY OF LONGINT; VAR n: INTEGER): BOOLEAN;
  VAR len, i: INTEGER; v: LONGINT;
BEGIN
  len := SHORT(S.Length(name));
  IF (len >= 7) & (len MOD 4 = 3) & (name[0] = "u") & (name[1] = "n")
      & (name[2] = "i") THEN
    i := 3;
    WHILE i < len DO
      v := HexValue(name, i, 4);
      IF (v < 0) OR (v >= 0D800H) & (v <= 0DFFFH) OR (n >= LEN(u)) THEN RETURN FALSE END;
      u[n] := v; INC(n); INC(i, 4)
    END;
    RETURN TRUE
  ELSIF (len >= 5) & (len <= 7) & (name[0] = "u") THEN
    v := HexValue(name, 1, len - 1);
    IF (v >= 0) & ((v < 0D800H) OR (v > 0DFFFH)) & (v <= 10FFFFH) & (n < LEN(u)) THEN
      u[n] := v; INC(n); RETURN TRUE
    END
  END;
  (* the f ligatures are not in RoffUnimap's table as letters *)
  IF S.Equal(name, "ff") OR S.Equal(name, "fi") OR S.Equal(name, "fl")
      OR S.Equal(name, "ffi") OR S.Equal(name, "ffl") THEN
    i := 0;
    WHILE (i < len) & (n < LEN(u)) DO u[n] := ORD(name[i]); INC(n); INC(i) END;
    RETURN TRUE
  END;
  (* troff's table gives hyphen U+2011, the Adobe Glyph List U+002D,
     which is what a reader searches for and copies *)
  IF S.Equal(name, "hyphen") & (n < LEN(u)) THEN u[n] := 2DH; INC(n); RETURN TRUE END;
  (* RoffUnimap's table begins above ASCII: ASCII's glyphs are
     StandardEncoding's names there but quoteright and quoteleft (the
     table's), and quotesingle and grave, the Adobe Glyph List's *)
  v := PdfEnc.Code(PdfEnc.Standard, name);
  IF S.Equal(name, "quotesingle") THEN v := 27H
  ELSIF S.Equal(name, "grave") THEN v := 60H
  ELSIF (v = 27H) OR (v = 60H) THEN v := -1
  END;
  IF (v >= 20H) & (v <= 7EH) & (n < LEN(u)) THEN u[n] := v; INC(n); RETURN TRUE END;
  v := RoffUnimap.CodeOf(name);
  IF (v > 0) & (n < LEN(u)) THEN u[n] := v; INC(n); RETURN TRUE END;
  RETURN FALSE
END Component;

(* The Unicode text of glyph name in u[0..n-1]: its components split at
   "_", after a "." dropped; n is 0 if it has none *)
PROCEDURE Unicode*(name-: ARRAY OF CHAR; VAR u: ARRAY OF LONGINT; VAR n: INTEGER);
  VAR c: ARRAY 64 OF CHAR; i, k: INTEGER;
BEGIN
  n := 0; i := 0;
  LOOP
    k := 0;
    WHILE (i < LEN(name)) & (name[i] # 0X) & (name[i] # "_") & (name[i] # ".") DO
      IF k < LEN(c) - 1 THEN c[k] := name[i]; INC(k) END;
      INC(i)
    END;
    c[k] := 0X;
    IF (k > 0) & ~Component(c, u, n) THEN n := 0; EXIT END;
    IF (i >= LEN(name)) OR (name[i] # "_") THEN EXIT END;
    INC(i)
  END
END Unicode;

(* Writing *)

PROCEDURE Hex2(s: Out.Stream; c: LONGINT);
BEGIN
  Out.Hex(s, c, "0123456789ABCDEF")
END Hex2;

(* c as UTF-16, big-endian, in hex digits *)
PROCEDURE Utf16(s: Out.Stream; c: LONGINT);
BEGIN
  IF c >= 10000H THEN
    DEC(c, 10000H);
    Utf16(s, 0D800H + c DIV 400H); c := 0DC00H + c MOD 400H
  END;
  Hex2(s, c DIV 100H); Hex2(s, c MOD 100H)
END Utf16;

(* The text of code c of t: its glyph's name's, else, if t is
   embedded with the standard encoding, the code the font's cmap gives
   the glyph (a name no table knows, as Linux Libertine's "pilcrow").
   Symbol's and ZapfDingbats' cmaps aren't asked: URW's
   StandardSymbolsPS maps its glyphs by their codes in the Symbol
   encoding, so parenleftex would copy as U+00E7 *)
PROCEDURE CodeText(t: Font; c: INTEGER; VAR u: ARRAY OF LONGINT; VAR n: INTEGER);
BEGIN
  Unicode(t.names[c]^, u, n);
  IF (n = 0) & (t.embed # NIL) & (t.enc = PdfEnc.Standard) THEN
    u[0] := Embed.GlyphUnicode(t.embed, Embed.Gid(t.embed, t.names[c]^));
    IF u[0] > 0 THEN n := 1 END
  END
END CodeText;

(* t's ToUnicode map, as object obj *)
PROCEDURE ToUnicode(f: P.File; t: Font; obj: LONGINT);
  CONST Block = 100;  (* the most a beginbfchar may have *)
  VAR s: Out.Stream; c, i, k, j, m, n, count: INTEGER; u: ARRAY 16 OF LONGINT;
    codes: ARRAY 256 OF INTEGER;
BEGIN
  s := Out.New();
  Out.String(s, "/CIDInit /ProcSet findresource begin"); Out.Ln(s);
  Out.String(s, "12 dict begin"); Out.Ln(s);
  Out.String(s, "begincmap"); Out.Ln(s);
  Out.String(s, "/CIDSystemInfo << /Registry (Adobe) /Ordering (UCS) /Supplement 0 >> def");
  Out.Ln(s);
  Out.String(s, "/CMapName /Adobe-Identity-UCS def"); Out.Ln(s);
  Out.String(s, "/CMapType 2 def"); Out.Ln(s);
  Out.String(s, "1 begincodespacerange"); Out.Ln(s);
  Out.String(s, "<00> <FF>"); Out.Ln(s);
  Out.String(s, "endcodespacerange"); Out.Ln(s);
  count := 0;
  FOR c := 1 TO 255 DO
    IF t.names[c] # NIL THEN
      CodeText(t, c, u, n);
      IF n > 0 THEN codes[count] := c; INC(count) END
    END
  END;
  k := 0;
  WHILE k < count DO
    n := count - k;
    IF n > Block THEN n := Block END;
    Out.Int(s, n); Out.String(s, " beginbfchar"); Out.Ln(s);
    FOR j := k TO k + n - 1 DO
      c := codes[j]; CodeText(t, c, u, m);
      Out.Char(s, "<"); Hex2(s, c); Out.String(s, "> <");
      FOR i := 0 TO m - 1 DO Utf16(s, u[i]) END;
      Out.Char(s, ">"); Out.Ln(s)
    END;
    Out.String(s, "endbfchar"); Out.Ln(s);
    INC(k, n)
  END;
  Out.String(s, "endcmap"); Out.Ln(s);
  Out.String(s, "CMapName currentdict /CMap defineresource pop"); Out.Ln(s);
  Out.String(s, "end"); Out.Ln(s);
  Out.String(s, "end"); Out.Ln(s);
  P.Stream(f, obj, "", s)
END ToUnicode;

(* Whether code c of t has a glyph that isn't the base font's own; every
   glyph, if the font is embedded *)
PROCEDURE Differs(t: Font; c: INTEGER): BOOLEAN;
  VAR natural: S.String;
BEGIN
  IF t.embed # NIL THEN RETURN t.names[c] # NIL END;
  natural := PdfEnc.Name(t.enc, c);
  RETURN (t.names[c] # NIL) & ((natural = NIL) OR ~S.Equal(natural^, t.names[c]^))
END Differs;

(* Type 0 font t's ToUnicode map, as object obj: two-byte codes *)
(* The text of glyph g of Type 0 font t: its name's, else its code in
   the font's cmap *)
PROCEDURE GlyphText(t: Font; g: LONGINT; VAR u: ARRAY OF LONGINT; VAR m: INTEGER);
BEGIN
  Unicode(t.gnames[g]^, u, m);
  IF m = 0 THEN
    u[0] := Embed.GlyphUnicode(t.embed, g);
    IF u[0] > 0 THEN m := 1 END
  END
END GlyphText;

PROCEDURE WideToUnicode(f: P.File; t: Font; obj: LONGINT);
  CONST Block = 100;
  VAR s: Out.Stream; g: LONGINT; i, m, n: INTEGER; u: ARRAY 16 OF LONGINT;
BEGIN
  s := Out.New();
  Out.String(s, "/CIDInit /ProcSet findresource begin"); Out.Ln(s);
  Out.String(s, "12 dict begin"); Out.Ln(s);
  Out.String(s, "begincmap"); Out.Ln(s);
  Out.String(s, "/CIDSystemInfo << /Registry (Adobe) /Ordering (UCS) /Supplement 0 >> def");
  Out.Ln(s);
  Out.String(s, "/CMapName /Adobe-Identity-UCS def"); Out.Ln(s);
  Out.String(s, "/CMapType 2 def"); Out.Ln(s);
  Out.String(s, "1 begincodespacerange"); Out.Ln(s);
  Out.String(s, "<0000> <FFFF>"); Out.Ln(s);
  Out.String(s, "endcodespacerange"); Out.Ln(s);
  n := 0; g := 0;
  WHILE g < LEN(t.gnames^) DO
    IF t.gnames[g] # NIL THEN
      GlyphText(t, g, u, m);
      IF m > 0 THEN
        IF n = 0 THEN
          (* a block: the count is that of the codes up to Block ahead *)
          i := 0; n := 0;
          WHILE (g + i < LEN(t.gnames^)) & (n < Block) DO
            IF t.gnames[g + i] # NIL THEN
              GlyphText(t, g + i, u, m);
              IF m > 0 THEN INC(n) END
            END;
            INC(i)
          END;
          Out.Int(s, n); Out.String(s, " beginbfchar"); Out.Ln(s);
          GlyphText(t, g, u, m)
        END;
        Out.Char(s, "<"); Hex2(s, g DIV 256); Hex2(s, g MOD 256); Out.String(s, "> <");
        FOR i := 0 TO m - 1 DO Utf16(s, u[i]) END;
        Out.Char(s, ">"); Out.Ln(s);
        DEC(n);
        IF n = 0 THEN Out.String(s, "endbfchar"); Out.Ln(s) END
      END
    END;
    INC(g)
  END;
  Out.String(s, "endcmap"); Out.Ln(s);
  Out.String(s, "CMapName currentdict /CMap defineresource pop"); Out.Ln(s);
  Out.String(s, "end"); Out.Ln(s);
  Out.String(s, "end"); Out.Ln(s);
  P.Stream(f, obj, "", s)
END WideToUnicode;

(* Type 0 font t, its CIDFont and its ToUnicode map *)
PROCEDURE WriteWide(f: P.File; t: Font);
  VAR o: Out.Stream; d, tu: LONGINT; col: INTEGER; g, k: LONGINT; name: S.String;
BEGIN
  Embed.Write(f, t.embed);
  name := Embed.Name(t.embed);
  d := P.Reserve(f); tu := P.Reserve(f);
  o := f.out;
  P.Begin(f, t.obj);
  Out.String(o, "<< /Type /Font /Subtype /Type0 /BaseFont "); P.Name(o, name^);
  Out.String(o, " /Encoding /Identity-H"); Out.Ln(o);
  Out.String(o, "/DescendantFonts [ "); P.Ref(o, d);
  Out.String(o, " ] /ToUnicode "); P.Ref(o, tu); Out.String(o, " >>"); Out.Ln(o);
  P.End(f);
  P.Begin(f, d);
  Out.String(o, "<< /Type /Font /Subtype ");
  IF Embed.TrueType(t.embed) THEN Out.String(o, "/CIDFontType2")
  ELSE Out.String(o, "/CIDFontType0")
  END;
  Out.String(o, " /BaseFont "); P.Name(o, name^); Out.Ln(o);
  Out.String(o, "/CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >>");
  Out.Ln(o);
  Out.String(o, "/FontDescriptor "); P.Ref(o, Embed.Desc(t.embed)); Out.Ln(o);
  Out.String(o, "/W ["); col := 0;
  g := 0;
  WHILE g < LEN(t.gnames^) DO
    IF t.gnames[g] # NIL THEN
      Out.Char(o, " "); Out.Int(o, g); Out.String(o, " [");
      k := g;
      WHILE (k < LEN(t.gnames^)) & (t.gnames[k] # NIL) DO
        IF col >= 12 THEN Out.Ln(o); col := 0 END;
        Out.Char(o, " "); P.Real(o, t.gwidths[k], 3); INC(col); INC(k)
      END;
      Out.String(o, " ]");
      g := k
    ELSE INC(g)
    END
  END;
  Out.String(o, " ]");
  IF Embed.TrueType(t.embed) THEN Out.String(o, " /CIDToGIDMap /Identity") END;
  Out.String(o, " >>"); Out.Ln(o);
  P.End(f);
  WideToUnicode(f, t, tu)
END WriteWide;

(* Font t, and its ToUnicode map *)
PROCEDURE WriteFont(f: P.File; t: Font);
  VAR o: Out.Stream; tu: LONGINT; c, lo, hi, col: INTEGER; name: S.String;
BEGIN
  IF t.cid THEN WriteWide(f, t); RETURN END;
  lo := 1;
  WHILE (lo < 256) & (t.names[lo] = NIL) DO INC(lo) END;
  hi := 255;
  WHILE (hi > 0) & (t.names[hi] = NIL) DO DEC(hi) END;
  IF t.embed # NIL THEN Embed.Write(f, t.embed) END;
  tu := P.Reserve(f);
  o := f.out;
  P.Begin(f, t.obj);
  Out.String(o, "<< /Type /Font /Subtype /Type1 /BaseFont ");
  IF t.embed # NIL THEN name := Embed.Name(t.embed) ELSE name := t.base END;
  P.Name(o, name^);
  Out.Ln(o);
  IF lo <= hi THEN
    Out.String(o, "/FirstChar "); Out.Int(o, lo);
    Out.String(o, " /LastChar "); Out.Int(o, hi); Out.Ln(o);
    Out.String(o, "/Widths ["); col := 0;
    FOR c := lo TO hi DO
      IF col = 16 THEN Out.Ln(o); col := 0 ELSE Out.Char(o, " ") END;
      P.Real(o, t.widths[c], 3); INC(col)
    END;
    Out.String(o, " ]"); Out.Ln(o);
    Out.String(o, "/Encoding << /Type /Encoding /Differences ["); col := 0;
    c := lo;
    WHILE c <= hi DO
      IF Differs(t, c) THEN
        Out.Char(o, " "); Out.Int(o, c);
        WHILE (c <= hi) & Differs(t, c) DO
          Out.Char(o, " "); P.Name(o, t.names[c]^); INC(c); INC(col);
          IF col >= 8 THEN Out.Ln(o); col := 0 END
        END
      ELSE INC(c)
      END
    END;
    Out.String(o, " ] >>"); Out.Ln(o)
  END;
  IF t.embed # NIL THEN
    Out.String(o, "/FontDescriptor "); P.Ref(o, Embed.Desc(t.embed)); Out.Ln(o)
  END;
  Out.String(o, "/ToUnicode "); P.Ref(o, tu); Out.String(o, " >>"); Out.Ln(o);
  P.End(f);
  ToUnicode(f, t, tu)
END WriteFont;

(* Every font made *)
PROCEDURE Write*(f: P.File);
  VAR t: Font;
BEGIN
  t := first;
  WHILE t # NIL DO WriteFont(f, t); t := t.next END
END Write;

BEGIN
  first := NIL; last := NIL; nfonts := 0
END DpdfFonts.
