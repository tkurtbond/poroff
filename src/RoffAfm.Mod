MODULE RoffAfm;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* RoffAfm: a font's metrics, read from an Adobe Font Metrics (AFM)
   file, as troff and dpost read them for devices with afmfonts, and the
   tables they make of a font, which RoffOtf fills from OpenType and
   TrueType fonts too.

   Ported from heirloom-doctools' troff/troff.d/afm.c (its tables,
   nextprime, pjw, afmnamelook, mapname1, afmmapname, afmremap,
   asciiequiv, thisword, unitconv, afmaddchar, addcharlib, addmetrics,
   afmalloc, afmget, afmaddkernpair, addkernpair, sortkernpairs,
   afmgetkern, afmencodepath, unhex, xdigit and afmdecodepath) and
   afm.h (struct afmtab, struct namecache, struct charpair, struct
   feature, enum spec, _unitconv), with troff's ps2cc
   (troff/troff.d/t6.c), the tables otf.c fills (its add_feature,
   add_substitution_pair1, addunitab and addunimap) and unimap.h's
   struct unimap, at 2e9b0c6, under their licence, the CDDL
   (LICENSE.d/OPENSOLARIS.LICENSE). afm.c's headers, which otf.c's and
   unimap.h's match but for their Sccsid lines:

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

	Sccsid @(#)afm.c	1.65 (gritter) 1/14/10
	Sccsid @(#)otf.c	1.68 (gritter) 3/17/10
	Sccsid @(#)unimap.h	1.3 (gritter) 11/2/06

   The C is compiled twice, once for troff and once for dpost (with
   DPOST defined), and the two differ in two things. troff reads the
   kerning pairs and dpost doesn't, and a character with no troff name
   goes in fitab where troff's ps2cc puts it (a number for each
   PostScript name, kept for every font troff loads) or, in dpost, in
   the first free entry. Here the caller chooses, by the Codes it gives
   New: troff's, or NIL for dpost's way.

   What differs from the C, on purpose (PLAN.md, Phase 5.2;
   docs/user/differences.md):

   - Values are whole (#1b): the C capped nwfont at 255, kept bounding
     boxes and kerning amounts in 16 bits and codes and fitab's entries
     in 16 bits unsigned, and could overflow an int in unitconv, which
     is worked in 64 bits here (a result beyond an int is held at its
     limits). NoCode is -1, not 65535.
   - A character line ending in its name ends there (#2b): the C put a
     0X over the newline and read the next line as part of the same
     character.
   - A font with a FontName and no StartCharMetrics (#3a) is read as a
     font of charlib's characters only, with the message Missing
     "StartCharMetrics" in PATH; the C divided by zero at the first
     name looked up in it. Kerning pairs before the characters are
     passed over.
   - DecodePath decodes A to F as 10 to 15 (#4b), not 0 to 5, and
     EncodePath encodes "%" (#5b), as %25, so a path holding %41 comes
     back as it went.

   Memory bugs in the C, fixed (PLAN.md, decision 11): afmnamelook's
   probe could go below the table's start; thisword read past its word
   when the text ended where the word did; a name at the end of the
   file, a count in StartCharMetrics below zero, or more characters
   (from charlib, or RoffOtf) than the count, ran past the C's arrays;
   and the file's first 4 bytes were compared when it had fewer.
   Here the tables grow, and a count below zero is 0. A count larger
   than the file has bytes is taken as the file's size, which changes
   only fichars.

   The C reads the device's character names to one past the last: the
   entry after them, which ends its table, points at the first name, so
   charlib's characters are looked for there again. That is passed over
   here; it makes a difference only to a device whose first name is one
   of charlib's (devps's is "hy"). The positions in fitab still count
   it, as nchtab does. *)

IMPORT SYSTEM, RoffDev, RoffDiag, RoffStrings;

CONST
  NoCode* = -1;  (* no code, no fitab entry *)
  (* Font.spec: what a font holds, which decides how its names map *)
  Math* = 1; Greek* = 2; Punct* = 4; Large* = 8; S1* = 200H; S* = 400H;
  (* Font.type *)
  Afm* = 0; Otf* = 1; Ttf* = 2;
  Ascii = RoffDev.Ascii;
  NCharlib = 16;
  Psnprime = 1021;  (* the size of ps2cc's table *)

TYPE
  String = RoffStrings.String;
  Ints = RoffDev.Ints;
  Box* = POINTER TO ARRAY 4 OF INTEGER;  (* llx, lly, urx, ury *)
  Boxes* = POINTER TO ARRAY OF Box;

  (* A PostScript name in a font: struct namecache *)
  Name* = POINTER TO NameDesc;
  NameDesc* = RECORD
    name-: String;
    afpos*: INTEGER;  (* its character's index in the tables, or 0 *)
    (* its places in fitab, as an ASCII character or by its own place
       (fival[0]) and as a troff name (fival[1]); NoCode if none *)
    fival*: ARRAY 2 OF INTEGER;
    gid*: INTEGER;  (* its glyph in an OpenType font, or 0 *)
    next: Name
  END;
  NameTab = POINTER TO ARRAY OF Name;

  (* troff's numbers for PostScript names: ps2cc *)
  Code = POINTER TO CodeDesc;
  CodeDesc = RECORD name: String; code: INTEGER; next: Code END;
  Codes* = POINTER TO CodesDesc;
  CodesDesc* = RECORD
    max-: INTEGER;  (* the last number given: psmaxcode *)
    tab: POINTER TO ARRAY OF Code
  END;

  (* The kerning pairs of one first character *)
  Pairs = POINTER TO PairsDesc;
  PairsDesc = RECORD
    n: INTEGER;
    sorted: BOOLEAN;  (* by ch2, each ch2 once: the first added *)
    ch2, k: Ints
  END;
  PairTab = POINTER TO ARRAY OF Pairs;

  (* A glyph's places as troff characters, or a pair of troff
     characters (struct charpair); 0 for none *)
  CharPair* = RECORD ch1*, ch2*: INTEGER END;
  CharPairs* = POINTER TO ARRAY OF CharPair;

  (* An OpenType feature's substitutions, each of one troff character
     by another (struct feature) *)
  Feature* = POINTER TO FeatureDesc;
  FeatureDesc* = RECORD
    name-: String;  (* the feature's tag, to its first space *)
    npairs-: INTEGER;
    pairs-: CharPairs;  (* npairs of them, in the order added *)
    next-: Feature
  END;

  (* The troff characters a Unicode character is, in the order added:
     struct unimap *)
  UniChar* = POINTER TO UniCharDesc;
  UniCharDesc* = RECORD
    code-: INTEGER;
    next-: UniChar
  END;
  UniRow = POINTER TO ARRAY 256 OF UniChar;
  UniMap = POINTER TO ARRAY 256 OF UniRow;

  (* A font: struct afmtab. The tables by character hold nchars
     entries from 0 (width[0] is a space's) and may be longer; fitab is
     by code - 32 (ASCII), or RoffDev.Ascii + a name's place in the
     device's names, or after those as Remap puts them, and holds a
     character's index in the tables, or 0. Entries from LEN(fitab^) to
     fichars - 1 are 0. *)
  Font* = POINTER TO FontDesc;
  FontDesc* = RECORD
    path*, file*: String;  (* where it was read; the name it was given *)
    base*: String;  (* file's last part, less any .suffix *)
    namefont*: String;  (* troff's name for the font, or NIL: namefont *)
    fontname*: String;  (* FontName, or NIL *)
    type*: INTEGER;  (* Afm, Otf or Ttf *)
    spec*: INTEGER;  (* of Math .. S *)
    ligatures*: SET;  (* of RoffDev.LFF .. LFFL *)
    nwfont*: INTEGER;  (* the characters a font position takes *)
    nchars*, fichars*: INTEGER;
    width*, kern*, code*: Ints;  (* fontab, kerntab, codetab *)
    box*: Boxes;  (* bbtab: by character, or NIL *)
    names*: RoffDev.Names;  (* nametab: by character, or NIL *)
    fitab*: Ints;
    xheight*, capheight*, ascender*, descender*: INTEGER;
    fixedPitch*: BOOLEAN;
    unitsPerEm*: INTEGER;
    lineno*: INTEGER;  (* the line read last *)
    dev-: RoffDev.Device;
    codes: Codes;  (* troff's, or NIL for dpost's way *)
    nametab: NameTab;
    pairs: PairTab;
    (* For OpenType and TrueType fonts only. gid2tr: each glyph's
       troff characters, as an ASCII character or by its PostScript
       name (ch1; from Remap, fitab's place + 32 + nchtab + 128, as
       troff codes such names) and as a troff name (ch2; its place in
       fitab + 32). AddChar and Remap set it once
       RoffOtf has made it, and RoffOtf drops it when done. features:
       from GSUB, in the order first added. unitab: the Unicode
       character of each troff character, from 0 to nunitab - 1, 0 for
       none; unimap the other way. These two are troff's only (Codes
       given to New), as in the C. *)
    gid2tr*: CharPairs;
    features-: Feature;
    unitab: Ints;
    nunitab-: INTEGER;
    unimap: UniMap
  END;

  (* A hash index of names 0 .. n-1 held elsewhere: head[h] is the
     first with hash h, next[i] the one after i, -1 ending each chain.
     A chain runs in ascending order, so the first name found is the
     first of its spelling, as the C's linear searches find it. The
     C searches these names one by one, for every character of every
     font, which was the most of troff's start-up (PLAN.md, Phase
     14.2). *)
  Index = POINTER TO IndexDesc;
  IndexDesc = RECORD head, next: POINTER TO ARRAY OF INTEGER END;

  Entry = RECORD code: INTEGER; tr, ps: ARRAY 16 OF CHAR END;
  Table = POINTER TO TableDesc;
  TableDesc = RECORD
    n: INTEGER; e: POINTER TO ARRAY OF Entry;
    ix: Index  (* of the ps names, made when first searched *)
  END;

  CharlibEntry = RECORD
    name: ARRAY 4 OF CHAR;
    width, kern, code: INTEGER;
    symbol: BOOLEAN;  (* only in a font of symbols *)
    needs: SET  (* of the letters f, i, l that the font must have *)
  END;

  (* OpenType and TrueType fonts are read by RoffOtf, which sets this *)
  OtfReader* = PROCEDURE (a: Font; buf-: ARRAY OF CHAR; size: LONGINT): BOOLEAN;

VAR
  report*: RoffDev.Reporter;
  otf*: OtfReader;
  (* troff's names for PostScript's, by the kind of font: names,
     greeknames ... S1names; ASCII characters by PostScript's names:
     asciimap, mathascii, punctascii *)
  trNames, greekNames, mathNames, largeNames, punctNames, sNames,
    s1Names, asciiMap, mathAscii, punctAscii: Table;
  charlib: ARRAY NCharlib OF CharlibEntry;
  charlibIx: Index;  (* of charlib's names *)
  kernWord: String;  (* AddKern's name, kept from pair to pair *)
  (* an index of the names of the device last searched, devIxOf, which
     had devIxN of them then *)
  devIx: Index; devIxOf: RoffDev.Device; devIxN: INTEGER;

PROCEDURE DefaultReport(msg-: ARRAY OF CHAR);
BEGIN
  RoffDiag.Begin; RoffDiag.String(msg); RoffDiag.Ln; RoffDiag.End
END DefaultReport;

(* x DIV y as C divides, toward 0 *)
PROCEDURE Quot(x, y: HUGEINT): HUGEINT;
BEGIN
  IF x >= 0 THEN RETURN x DIV y ELSE RETURN -((-x) DIV y) END
END Quot;

(* x held to an int's range *)
PROCEDURE Clamp(x: HUGEINT): INTEGER;
BEGIN
  IF x > MAX(INTEGER) THEN x := MAX(INTEGER)
  ELSIF x < MIN(INTEGER) THEN x := MIN(INTEGER)
  END;
  RETURN SHORT(x)
END Clamp;

(* A prime at least 4 times n (twice n from 65536, n from 262144), for
   the size of a hash table: nextprime *)
PROCEDURE NextPrime*(n: INTEGER): INTEGER;
  VAR primes: ARRAY 23 OF INTEGER; i: INTEGER; want: HUGEINT;
BEGIN
  primes[0] := 509; primes[1] := 1021; primes[2] := 2039;
  primes[3] := 4093; primes[4] := 8191; primes[5] := 16381;
  primes[6] := 32749; primes[7] := 65521; primes[8] := 131071;
  primes[9] := 262139; primes[10] := 524287; primes[11] := 1048573;
  primes[12] := 2097143; primes[13] := 4194301; primes[14] := 8388593;
  primes[15] := 16777213; primes[16] := 33554393; primes[17] := 67108859;
  primes[18] := 134217689; primes[19] := 268435399;
  primes[20] := 536870909; primes[21] := 1073741789;
  primes[22] := 2147483647;
  IF n < 65536 THEN want := LONG(n) * 4
  ELSIF n < 262144 THEN want := LONG(n) * 2
  ELSE want := n
  END;
  i := 0;
  WHILE (i < LEN(primes)) & (primes[i] < want) DO INC(i) END;
  IF i < LEN(primes) THEN RETURN primes[i] ELSE RETURN n END
END NextPrime;

(* P. J. Weinberger's hash of s, 32 bits unsigned: pjw *)
PROCEDURE Pjw*(s-: ARRAY OF CHAR): LONGINT;
  VAR h, g, nib: LONGINT; i: LONGINT;
BEGIN
  h := 0; i := 0;
  WHILE (i < LEN(s)) & (s[i] # 0X) DO
    h := ((h MOD 10000000H) * 16 + ORD(s[i])) MOD 100000000H;
    g := h DIV 10000000H;
    IF g # 0 THEN
      (* h ^= g >> 24, which is g at bits 4 to 7; h ^= g, clearing it *)
      nib := (h DIV 16) MOD 16;
      h := h MOD 10000000H - nib * 16
        + SYSTEM.VAL(INTEGER, SYSTEM.VAL(SET, SHORT(nib))
          / SYSTEM.VAL(SET, SHORT(g))) * 16
    END;
    INC(i)
  END;
  RETURN h
END Pjw;

(* An index for n names, none of them entered *)
PROCEDURE NewIndex(n: INTEGER): Index;
  VAR x: Index; i: INTEGER;
BEGIN
  NEW(x); NEW(x.head, NextPrime(n)); NEW(x.next, n + 1);
  FOR i := 0 TO SHORT(LEN(x.head^)) - 1 DO x.head[i] := -1 END;
  RETURN x
END NewIndex;

(* Enters name i into x; entered last to first, chains run ascending *)
PROCEDURE Enter1(x: Index; i: INTEGER; name-: ARRAY OF CHAR);
  VAR h: LONGINT;
BEGIN
  h := Pjw(name) MOD LEN(x.head^);
  x.next[i] := x.head[h]; x.head[h] := i
END Enter1;

(* The first name in x's chain for a name whose Pjw is h: its index,
   or -1. A name is looked for in up to seven tables, so its hash is
   reckoned once, by the caller. *)
PROCEDURE Chain(x: Index; h: LONGINT): INTEGER;
BEGIN
  RETURN x.head[h MOD LEN(x.head^)]
END Chain;

(* t's index, made the first time *)
PROCEDURE TableIndex(t: Table): Index;
  VAR i: INTEGER;
BEGIN
  IF t.ix = NIL THEN
    t.ix := NewIndex(t.n);
    FOR i := t.n - 1 TO 0 BY -1 DO Enter1(t.ix, i, t.e[i].ps) END
  END;
  RETURN t.ix
END TableIndex;

(* The place of t's first entry for PostScript's name ps, whose Pjw is
   h, or t.n *)
PROCEDURE TableFind(t: Table; ps-: ARRAY OF CHAR; h: LONGINT): INTEGER;
  VAR i: INTEGER;
BEGIN
  i := Chain(TableIndex(t), h);
  WHILE (i >= 0) & ~RoffStrings.Equal(t.e[i].ps, ps) DO i := t.ix.next[i] END;
  IF i < 0 THEN i := t.n END;
  RETURN i
END TableFind;

(* troff's numbers for PostScript names, none given yet *)
PROCEDURE NewCodes*(): Codes;
  VAR c: Codes;
BEGIN
  NEW(c); c.max := 0; NEW(c.tab, Psnprime);
  RETURN c
END NewCodes;

(* name's number in c, given the next if it has none: ps2cc *)
PROCEDURE CodeOf*(c: Codes; name-: ARRAY OF CHAR): INTEGER;
  VAR p: Code; h: LONGINT;
BEGIN
  h := Pjw(name) MOD Psnprime;
  p := c.tab[h];
  WHILE (p # NIL) & ~RoffStrings.Equal(p.name^, name) DO p := p.next END;
  IF p = NIL THEN
    NEW(p); p.name := RoffStrings.New(name); p.next := c.tab[h];
    c.tab[h] := p; INC(c.max); p.code := c.max
  END;
  RETURN p.code
END CodeOf;

(* name's number in c, or 0 if it has none: _ps2cc(name, 0) *)
PROCEDURE FindCode*(c: Codes; name-: ARRAY OF CHAR): INTEGER;
  VAR p: Code; h: LONGINT;
BEGIN
  h := Pjw(name) MOD Psnprime;
  p := c.tab[h];
  WHILE (p # NIL) & ~RoffStrings.Equal(p.name^, name) DO p := p.next END;
  IF p = NIL THEN RETURN 0 END;
  RETURN p.code
END FindCode;

(* A font to read from the file at path, given as file, of the kinds in
   spec, for device d, with troff's codes (NIL to read it as dpost
   does) *)
PROCEDURE New*(path-, file-: ARRAY OF CHAR; spec: INTEGER;
    d: RoffDev.Device; codes: Codes): Font;
  VAR a: Font;
BEGIN
  NEW(a);
  a.path := RoffStrings.New(path); a.file := RoffStrings.New(file);
  a.spec := spec; a.dev := d; a.codes := codes;
  a.type := Afm; a.ligatures := {}; a.unitsPerEm := 1000;
  a.xheight := 500; a.capheight := 700;
  RETURN a
END New;

(* Whether a is read as troff reads fonts, not as dpost does: the C's
   #ifndef DPOST *)
PROCEDURE ForTroff*(a: Font): BOOLEAN;
BEGIN
  RETURN a.codes # NIL
END ForTroff;

(* name's entry in a, or NIL: afmnamelook, for a name the C finds no
   entry for *)
PROCEDURE Find*(a: Font; name-: ARRAY OF CHAR): Name;
  VAR np: Name;
BEGIN
  np := NIL;
  IF a.nametab # NIL THEN
    np := a.nametab[Pjw(name) MOD LEN(a.nametab^)];
    WHILE (np # NIL) & ~RoffStrings.Equal(np.name^, name) DO
      np := np.next
    END
  END;
  RETURN np
END Find;

(* name's entry in a, made if it has none: afmnamelook, for a name the
   C then gives an entry *)
PROCEDURE Enter*(a: Font; name-: ARRAY OF CHAR): Name;
  VAR np: Name; h: LONGINT;
BEGIN
  IF a.nametab = NIL THEN NEW(a.nametab, NextPrime(NCharlib + 1)) END;
  np := Find(a, name);
  IF np = NIL THEN
    NEW(np); np.name := RoffStrings.New(name); np.afpos := 0;
    np.fival[0] := NoCode; np.fival[1] := NoCode; np.gid := 0;
    h := Pjw(name) MOD LEN(a.nametab^);
    np.next := a.nametab[h]; a.nametab[h] := np
  END;
  RETURN np
END Enter;

(* The device's name n's place in fitab, less Ascii; or -1 *)
PROCEDURE DevName(d: RoffDev.Device; n-: ARRAY OF CHAR): INTEGER;
  VAR j: INTEGER;
BEGIN
  IF (d # devIxOf) OR (d.nnames # devIxN) THEN
    devIx := NewIndex(d.nnames); devIxOf := d; devIxN := d.nnames;
    FOR j := d.nnames - 1 TO 0 BY -1 DO Enter1(devIx, j, d.names[j]^) END
  END;
  j := Chain(devIx, Pjw(n));
  WHILE (j >= 0) & ~RoffStrings.Equal(d.names[j]^, n) DO
    j := devIx.next[j]
  END;
  RETURN j
END DevName;

(* The troff character for PostScript's name psname in t, as 128 + its
   place in d's names, or 0: mapname1. Only t's first entry for psname
   counts. *)
PROCEDURE MapName1(d: RoffDev.Device; psname-: ARRAY OF CHAR; h: LONGINT;
    t: Table): INTEGER;
  VAR i, j: INTEGER;
BEGIN
  i := TableFind(t, psname, h);
  IF i < t.n THEN
    j := DevName(d, t.e[i].tr);
    IF j >= 0 THEN RETURN j + 128 END
  END;
  RETURN 0
END MapName1;

(* The troff character for PostScript's name psname in a font of the
   kinds in s, as 128 + its place in d's names, or 0: afmmapname *)
PROCEDURE MapName*(d: RoffDev.Device; psname-: ARRAY OF CHAR;
    s: INTEGER): INTEGER;
  VAR k: INTEGER; h: LONGINT;

  PROCEDURE Has(bits: INTEGER): BOOLEAN;
  BEGIN
    RETURN SYSTEM.VAL(SET, s) * SYSTEM.VAL(SET, bits) # {}
  END Has;

BEGIN
  k := 0; h := Pjw(psname);
  IF Has(S) THEN k := MapName1(d, psname, h, sNames) END;
  IF (k = 0) & Has(S1) THEN k := MapName1(d, psname, h, s1Names) END;
  IF (k = 0) & Has(Math + S) THEN k := MapName1(d, psname, h, mathNames) END;
  IF (k = 0) & Has(Greek + S) THEN
    k := MapName1(d, psname, h, greekNames)
  END;
  IF (k = 0) & Has(Large + S) THEN
    k := MapName1(d, psname, h, largeNames)
  END;
  IF (k = 0) & Has(Punct + S1) THEN
    k := MapName1(d, psname, h, punctNames)
  END;
  IF k = 0 THEN k := MapName1(d, psname, h, trNames) END;
  RETURN k
END MapName;

(* The ASCII character PostScript's name psc stands for in a font of
   the kinds in s, or 0: asciiequiv *)
PROCEDURE AsciiEquiv(psc: String; s: INTEGER): INTEGER;
  VAR c: INTEGER; h: LONGINT;

  PROCEDURE Look(t: Table): INTEGER;
    VAR i: INTEGER;
  BEGIN
    i := TableFind(t, psc^, h);
    IF i < t.n THEN RETURN t.e[i].code ELSE RETURN 0 END
  END Look;

BEGIN
  c := 0;
  IF psc # NIL THEN
    h := Pjw(psc^);
    c := Look(asciiMap);
    IF (c = 0) & (SYSTEM.VAL(SET, s) * SYSTEM.VAL(SET, Math + S) # {}) THEN
      c := Look(mathAscii)
    END;
    IF (c = 0) & (SYSTEM.VAL(SET, s) * SYSTEM.VAL(SET, Punct + S1) # {})
    THEN
      c := Look(punctAscii)
    END
  END;
  RETURN c
END AsciiEquiv;

(* i, in the font's units per em, in the device's units for its
   unitwidth: unitconv *)
PROCEDURE Unitconv*(a: Font; i: INTEGER): INTEGER;
  VAR d: RoffDev.Device;
BEGIN
  d := a.dev;
  (* the C divides by zero for a font with no units per em *)
  IF (a.unitsPerEm > 0)
    & (LONG(a.unitsPerEm) * 72 # LONG(d.unitwidth) * d.res)
  THEN
    i := Clamp(Quot(Quot(LONG(i) * d.unitwidth * d.res, 72),
      a.unitsPerEm))
  END;
  RETURN i
END Unitconv;

(* i in the device's units, unless the font's units per em are the
   device's resolution at 72 points: _unitconv *)
PROCEDURE Conv*(a: Font; i: INTEGER): INTEGER;
BEGIN
  IF LONG(a.unitsPerEm) * 72 # a.dev.res THEN i := Unitconv(a, i) END;
  RETURN i
END Conv;

(* a's fitab entry i, 0 past its end *)
PROCEDURE Fitab*(a: Font; i: LONGINT): INTEGER;
BEGIN
  IF (a.fitab # NIL) & (i >= 0) & (i < LEN(a.fitab^)) THEN
    RETURN a.fitab[i]
  ELSE
    RETURN 0
  END
END Fitab;

PROCEDURE GrowInts(t: Ints; n: LONGINT; fill: INTEGER): Ints;
  VAR u: Ints; i: LONGINT;
BEGIN
  IF (t # NIL) & (LEN(t^) >= n) THEN RETURN t END;
  IF (t # NIL) & (n < 2 * LEN(t^)) THEN n := 2 * LEN(t^) END;
  NEW(u, n); i := 0;
  IF t # NIL THEN WHILE i < LEN(t^) DO u[i] := t[i]; INC(i) END END;
  WHILE i < n DO u[i] := fill; INC(i) END;
  RETURN u
END GrowInts;

PROCEDURE SetFitab(a: Font; i: LONGINT; v: INTEGER);
BEGIN
  IF i >= 0 THEN
    a.fitab := GrowInts(a.fitab, i + 1, 0); a.fitab[i] := v
  END
END SetFitab;

(* Sets glyph gid's troff characters in gid2tr, each unless -1, if
   there is a gid2tr and gid is one of its glyphs *)
PROCEDURE SetGid(a: Font; gid, ch1, ch2: INTEGER);
BEGIN
  IF (gid > 0) & (a.gid2tr # NIL) & (gid < LEN(a.gid2tr^)) THEN
    IF ch1 # -1 THEN a.gid2tr[gid].ch1 := ch1 END;
    IF ch2 # -1 THEN a.gid2tr[gid].ch2 := ch2 END
  END
END SetGid;

(* Room in the tables by character for entry n *)
PROCEDURE Room(a: Font; n: LONGINT);
  VAR b: Boxes; m: RoffDev.Names; i: LONGINT;
BEGIN
  IF n < LEN(a.width^) THEN RETURN END;
  a.width := GrowInts(a.width, n + 1, 0);
  a.kern := GrowInts(a.kern, n + 1, 0);
  a.code := GrowInts(a.code, n + 1, NoCode);
  n := LEN(a.width^);
  NEW(b, n); NEW(m, n);
  FOR i := 0 TO LEN(a.box^) - 1 DO b[i] := a.box[i]; m[i] := a.names[i] END;
  FOR i := LEN(a.box^) TO n - 1 DO b[i] := NIL; m[i] := NIL END;
  a.box := b; a.names := m
END Room;

(* Adds a character to a: of code C in the font, troff character tp
   (128 + its place in the device's names) or 0, code cl for charlib's
   or 0, width WX and bounding box B (or NIL) in the font's units, name
   N (or NIL), in a font of the kinds in s, glyph gid or 0: afmaddchar *)
PROCEDURE AddChar*(a: Font; C, tp, cl, WX: INTEGER; B: Box; N: String;
    s, gid: INTEGER);
  VAR np: Name; n: INTEGER; bb: Box; k: INTEGER;
BEGIN
  n := a.nchars;
  Room(a, n);
  np := NIL;
  IF N # NIL THEN
    np := Enter(a, N^); np.afpos := n; np.gid := gid;
    IF a.fixedPitch & (N^ = "space") THEN a.width[0] := Conv(a, WX) END
  END;
  a.width[n] := Conv(a, WX);
  IF B # NIL THEN
    NEW(bb);
    FOR k := 0 TO 3 DO bb[k] := Conv(a, B[k]) END;
    a.box[n] := bb;
    (* "Crude heuristics mainly based on observations with the existing
       fonts for -Tpost and on tests with eqn", says the C *)
    IF (B[1] <= -10) & ~ODD(a.kern[n]) THEN INC(a.kern[n]) END;
    IF (B[3] > Quot(LONG(a.xheight) + a.capheight, 2))
      & ~ODD(a.kern[n] DIV 2)
    THEN
      INC(a.kern[n], 2)
    END
  END;
  (* only a character that is an ASCII one, or a troff character, has
     a place in fitab now; Remap places the rest *)
  C := AsciiEquiv(N, s);
  IF cl # 0 THEN a.code[n] := cl
  ELSIF tp # 0 THEN a.code[n] := tp
  ELSIF (C > 32) & (C < 127) & (Fitab(a, C - 32) = 0) THEN a.code[n] := C
  ELSE a.code[n] := NoCode
  END;
  IF (C > 32) & (C < 127) & (Fitab(a, C - 32) = 0) THEN
    SetFitab(a, C - 32, n);
    SetGid(a, gid, C, -1);
    IF np # NIL THEN np.fival[0] := C - 32 END
  ELSIF (C = 32) & (np # NIL) THEN
    np.fival[0] := 0
  END;
  IF tp # 0 THEN
    SetFitab(a, tp - 32, n);
    SetGid(a, gid, -1, tp);
    IF np # NIL THEN np.fival[1] := tp - 32 END
  END;
  a.names[n] := N;
  INC(a.nchars)
END AddChar;

(* Adds the device's characters that charlib draws, the symbols only if
   symbol: addcharlib *)
PROCEDURE AddCharlib(a: Font; symbol: BOOLEAN);
  VAR i, j: INTEGER; B: Box; d: RoffDev.Device;
BEGIN
  d := a.dev;
  IF charlibIx = NIL THEN
    charlibIx := NewIndex(NCharlib);
    FOR i := NCharlib - 1 TO 0 BY -1 DO
      Enter1(charlibIx, i, charlib[i].name)
    END
  END;
  FOR j := 0 TO d.nnames - 1 DO
    (* the C tries every charlib entry for every name: only those
       spelled as the name can match, and they're found in the same
       order through the index *)
    i := Chain(charlibIx, Pjw(d.names[j]^));
    WHILE i >= 0 DO
      IF (~charlib[i].symbol OR symbol)
        & (~(0 IN charlib[i].needs) OR (Fitab(a, ORD("f") - 32) # 0))
        & (~(1 IN charlib[i].needs) OR (Fitab(a, ORD("i") - 32) # 0))
        & (~(2 IN charlib[i].needs) OR (Fitab(a, ORD("l") - 32) # 0))
        & RoffStrings.Equal(charlib[i].name, d.names[j]^)
      THEN
        NEW(B); B[0] := 0; B[2] := 0;
        IF ODD(charlib[i].kern) THEN B[1] := -11 ELSE B[1] := 0 END;
        IF ODD(charlib[i].kern DIV 2) THEN B[3] := a.capheight + 1
        ELSE B[3] := 0
        END;
        AddChar(a, NoCode, j + 128, charlib[i].code,
          SHORT(Quot(LONG(charlib[i].width) * a.unitsPerEm, 1024)),
          B, NIL, 0, 0)
      END;
      i := charlibIx.next[i]
    END
  END
END AddCharlib;

(* Makes a's tables, for n characters, and puts charlib's in them:
   afmalloc *)
PROCEDURE Alloc*(a: Font; n: INTEGER);
  VAR m, i: INTEGER; d: RoffDev.Device;
BEGIN
  d := a.dev;
  IF n < 0 THEN n := 0 END;
  m := n + NCharlib + 1;
  (* the device's names and the entry that ends them (nchtab) *)
  a.fichars := m + Ascii + d.nnames + 1;
  IF a.codes # NIL THEN INC(a.fichars, a.codes.max + 1) END;
  NEW(a.fitab, a.fichars);
  FOR i := 0 TO a.fichars - 1 DO a.fitab[i] := 0 END;
  NEW(a.width, m); NEW(a.kern, m); NEW(a.code, m); NEW(a.box, m);
  NEW(a.names, m);
  FOR i := 0 TO m - 1 DO
    a.width[i] := 0; a.kern[i] := 0; a.code[i] := NoCode; a.box[i] := NIL;
    a.names[i] := NIL
  END;
  a.width[0] := SHORT(Quot(Quot(LONG(d.res) * d.unitwidth, 72), 3));
  a.code[0] := 0;
  a.nchars := 1;
  NEW(a.nametab, NextPrime(m));
  AddCharlib(a, (a.base # NIL) & (a.base^ = "S")
    OR (SYSTEM.VAL(SET, a.spec) * SYSTEM.VAL(SET, S) # {}))
END Alloc;

(* Gives each character that has a name but no code a place in fitab
   after the device's names: afmremap *)
PROCEDURE Remap*(a: Font);
  VAR i, j, base: INTEGER; np: Name;
BEGIN
  base := Ascii + a.dev.nnames + 1;
  j := base;
  FOR i := 1 TO a.nchars - 1 DO
    IF (a.code[i] = NoCode) & (a.names[i] # NIL) THEN
      IF a.codes = NIL THEN
        WHILE Fitab(a, j) # 0 DO INC(j) END
      ELSE
        j := CodeOf(a.codes, a.names[i]^) + base
      END;
      SetFitab(a, j, i);
      np := Enter(a, a.names[i]^);
      np.afpos := i; np.fival[0] := j;
      (* nchtab is the device's names and the entry that ends them *)
      SetGid(a, np.gid, j + 32 + a.dev.nnames + 1 + 128, -1);
      IF a.names[i]^ = "space" THEN
        np.fival[1] := 0; SetGid(a, np.gid, -1, 32)
      END
    END
  END
END Remap;

(* Adds k as the kerning of ch1 then ch2 (places in fitab):
   afmaddkernpair *)
PROCEDURE AddKernPair*(a: Font; ch1, ch2, k: INTEGER);
  VAR p: Pairs; t: PairTab; i: LONGINT;
BEGIN
  IF (k = 0) OR (ch1 < 0) THEN RETURN END;
  IF a.pairs = NIL THEN
    NEW(a.pairs, a.fichars + 1);
    FOR i := 0 TO LEN(a.pairs^) - 1 DO a.pairs[i] := NIL END
  END;
  IF ch1 >= LEN(a.pairs^) THEN
    NEW(t, 2 * ch1 + 1);
    FOR i := 0 TO LEN(t^) - 1 DO
      IF i < LEN(a.pairs^) THEN t[i] := a.pairs[i] ELSE t[i] := NIL END
    END;
    a.pairs := t
  END;
  p := a.pairs[ch1];
  IF p = NIL THEN
    NEW(p); p.n := 0; p.sorted := TRUE; NEW(p.ch2, 8); NEW(p.k, 8);
    a.pairs[ch1] := p
  END;
  p.ch2 := GrowInts(p.ch2, p.n + 1, 0); p.k := GrowInts(p.k, p.n + 1, 0);
  p.ch2[p.n] := ch2; p.k[p.n] := k; INC(p.n);
  p.sorted := FALSE
END AddKernPair;

(* Sorts p by ch2, keeping the first pair added for each: the C keeps
   pairs in blocks of 45 and sorts each so, and looks in them in turn,
   so the first added is found *)
PROCEDURE Sort(p: Pairs);
  VAR i, j, c, k: INTEGER;
BEGIN
  FOR i := 1 TO p.n - 1 DO
    c := p.ch2[i]; k := p.k[i]; j := i;
    WHILE (j > 0) & (p.ch2[j - 1] > c) DO
      p.ch2[j] := p.ch2[j - 1]; p.k[j] := p.k[j - 1]; DEC(j)
    END;
    p.ch2[j] := c; p.k[j] := k
  END;
  j := 0;
  FOR i := 0 TO p.n - 1 DO
    IF (j = 0) OR (p.ch2[i] # p.ch2[j - 1]) THEN
      p.ch2[j] := p.ch2[i]; p.k[j] := p.k[i]; INC(j)
    END
  END;
  p.n := j; p.sorted := TRUE
END Sort;

(* The kerning of ch1 then ch2 (places in fitab), or 0: afmgetkern *)
PROCEDURE Kern*(a: Font; ch1, ch2: INTEGER): INTEGER;
  VAR p: Pairs; l, r, m: INTEGER;
BEGIN
  IF (a.pairs = NIL) OR (ch1 < 0) OR (ch1 >= LEN(a.pairs^)) THEN
    RETURN 0
  END;
  p := a.pairs[ch1];
  IF p = NIL THEN RETURN 0 END;
  IF ~p.sorted THEN Sort(p) END;
  l := 0; r := p.n - 1;
  WHILE l <= r DO
    m := (l + r) DIV 2;
    IF ch2 < p.ch2[m] THEN r := m - 1
    ELSIF ch2 > p.ch2[m] THEN l := m + 1
    ELSE RETURN p.k[m]
    END
  END;
  RETURN 0
END Kern;

(* The feature of a named name, to its first space, made if new, after
   the others: add_feature *)
PROCEDURE AddFeature*(a: Font; name-: ARRAY OF CHAR): Feature;
  VAR f, last: Feature; n: ARRAY 256 OF CHAR; i: INTEGER;
BEGIN
  i := 0;
  WHILE (i < LEN(name)) & (name[i] # 0X) & (name[i] # " ")
    & (i < LEN(n) - 1)
  DO
    n[i] := name[i]; INC(i)
  END;
  n[i] := 0X;
  f := a.features; last := NIL;
  WHILE (f # NIL) & ~RoffStrings.Equal(f.name^, n) DO
    last := f; f := f.next
  END;
  IF f = NIL THEN
    NEW(f); f.name := RoffStrings.New(n); f.npairs := 0; NEW(f.pairs, 8);
    f.next := NIL;
    IF last = NIL THEN a.features := f ELSE last.next := f END
  END;
  RETURN f
END AddFeature;

(* Adds to f the substitution of troff character ch1 by ch2:
   add_substitution_pair1 *)
PROCEDURE AddPair*(f: Feature; ch1, ch2: INTEGER);
  VAR p: CharPairs; i: INTEGER;
BEGIN
  IF f.npairs = LEN(f.pairs^) THEN
    NEW(p, 2 * f.npairs);
    FOR i := 0 TO f.npairs - 1 DO p[i] := f.pairs[i] END;
    f.pairs := p
  END;
  f.pairs[f.npairs].ch1 := ch1; f.pairs[f.npairs].ch2 := ch2;
  INC(f.npairs)
END AddPair;

(* Records that troff character c is Unicode character u, if a is read
   troff's way: addunitab and addunimap. As in the C, c may be 0 (a
   glyph with no troff name), which unimap lists too; a u of 0 or past
   FFFF is left out of unimap. *)
PROCEDURE AddUnitab*(a: Font; c, u: INTEGER);
  VAR x, y: INTEGER; p, q: UniChar;
BEGIN
  IF (a.codes = NIL) OR (c < 0) THEN RETURN END;
  IF c >= a.nunitab THEN
    a.unitab := GrowInts(a.unitab, c + 1, 0); a.nunitab := c + 1
  END;
  a.unitab[c] := u;
  IF (u > 0) & (u <= 0FFFFH) THEN
    IF a.unimap = NIL THEN NEW(a.unimap) END;  (* rows all NIL *)
    x := u DIV 256; y := u MOD 256;
    IF a.unimap[x] = NIL THEN NEW(a.unimap[x]) END;
    NEW(p); p.code := c; p.next := NIL;
    IF a.unimap[x][y] = NIL THEN a.unimap[x][y] := p
    ELSE
      q := a.unimap[x][y];
      WHILE q.next # NIL DO q := q.next END;
      q.next := p
    END
  END
END AddUnitab;

(* troff character c's Unicode character, from unitab, or 0 *)
PROCEDURE Unicode*(a: Font; c: INTEGER): INTEGER;
BEGIN
  IF (c >= 0) & (c < a.nunitab) THEN RETURN a.unitab[c] END;
  RETURN 0
END Unicode;

(* The troff characters that Unicode character u is, from unimap, in
   the order added, or NIL *)
PROCEDURE UniChars*(a: Font; u: INTEGER): UniChar;
BEGIN
  IF (a.unimap # NIL) & (u >= 0) & (u <= 0FFFFH)
    & (a.unimap[u DIV 256] # NIL)
  THEN
    RETURN a.unimap[u DIV 256][u MOD 256]
  END;
  RETURN NIL
END UniChars;

(* buf[i], or 0X from size on *)
PROCEDURE At(VAR buf: ARRAY OF CHAR; size, i: LONGINT): CHAR;
BEGIN
  IF (i >= 0) & (i < size) THEN RETURN buf[i] ELSE RETURN 0X END
END At;

PROCEDURE Blank(ch: CHAR): BOOLEAN;
BEGIN
  RETURN (ch = " ") OR (ch = 09X)
END Blank;

(* Whether ch ends a word: white space, the end of a line, or 0X *)
PROCEDURE WordEnd(ch: CHAR): BOOLEAN;
BEGIN
  RETURN (ch = 0X) OR Blank(ch) OR (ch = 0AX) OR (ch = 0DX)
END WordEnd;

(* If the line at buf[i] begins with the word w, the place after it and
   the blanks after that; else -1: thisword *)
PROCEDURE ThisWord(VAR buf: ARRAY OF CHAR; size, i: LONGINT;
    w: ARRAY OF CHAR): LONGINT;
  VAR j: LONGINT;
BEGIN
  j := 0;
  WHILE (w[j] # 0X) & (At(buf, size, i + j) = w[j]) DO INC(j) END;
  IF (w[j] # 0X) OR ~WordEnd(At(buf, size, i + j)) THEN RETURN -1 END;
  i := i + j;
  WHILE Blank(At(buf, size, i)) DO INC(i) END;
  RETURN i
END ThisWord;

(* The word at buf[i], to white space, the end of the line or 0X *)
PROCEDURE Word(VAR buf: ARRAY OF CHAR; size, i: LONGINT): String;
  VAR j, k: LONGINT; w: String;
BEGIN
  j := i;
  WHILE ~WordEnd(At(buf, size, j)) DO INC(j) END;
  NEW(w, j - i + 1);
  FOR k := i TO j - 1 DO w[k - i] := buf[k] END;
  w[j - i] := 0X;
  RETURN w
END Word;

(* The word at buf[i], as Word gives it, into w, made larger if it
   must be; its length. AddKern reads two names a pair, thousands of
   pairs a font: a String for each was much of troff's start-up, in
   the collector (PLAN.md, Phase 14.2). *)
PROCEDURE WordInto(VAR buf: ARRAY OF CHAR; size, i: LONGINT;
    VAR w: String): LONGINT;
  VAR j, k: LONGINT;
BEGIN
  j := i;
  WHILE ~WordEnd(At(buf, size, j)) DO INC(j) END;
  IF (w = NIL) OR (LEN(w^) < j - i + 1) THEN NEW(w, j - i + 64) END;
  FOR k := i TO j - 1 DO w[k - i] := buf[k] END;
  w[j - i] := 0X;
  RETURN j - i
END WordInto;

(* The number at buf[i], as strtol reads it: across white space,
   newlines too *)
PROCEDURE Number(VAR buf: ARRAY OF CHAR; VAR i: LONGINT): INTEGER;
BEGIN
  RETURN RoffStrings.Strtol(buf, i)
END Number;

(* Reads a character's line, at buf[i], in a font of the kinds in s:
   addmetrics *)
PROCEDURE AddMetrics(a: Font; VAR buf: ARRAY OF CHAR; size, lp: LONGINT;
    s: INTEGER);
  VAR C, WX, k: INTEGER; N: String; B: Box; j, start: LONGINT; ch: CHAR;
    skip: BOOLEAN;

  PROCEDURE LineEnd(ch: CHAR): BOOLEAN;
  BEGIN
    RETURN (ch = 0X) OR (ch = 0AX) OR (ch = 0DX)
  END LineEnd;

BEGIN
  C := NoCode; WX := 0; N := NIL;
  NEW(B); FOR k := 0 TO 3 DO B[k] := -1 END;
  WHILE ~LineEnd(At(buf, size, lp)) DO
    ch := At(buf, size, lp); skip := TRUE;
    IF ch = "C" THEN
      j := lp + 1; C := Number(buf, j)
    ELSIF ch = "W" THEN
      IF At(buf, size, lp + 1) = "X" THEN j := lp + 2; WX := Number(buf, j) END
    ELSIF ch = "N" THEN
      j := lp + 1;
      WHILE Blank(At(buf, size, j)) DO INC(j) END;
      start := j;
      WHILE ~WordEnd(At(buf, size, j)) & (At(buf, size, j) # ";") DO
        INC(j)
      END;
      NEW(N, j - start + 1);
      FOR k := 0 TO SHORT(j - start) - 1 DO N[k] := buf[start + k] END;
      N[j - start] := 0X;
      ch := At(buf, size, j);
      IF LineEnd(ch) THEN
        (* #2b: the name ends the line *)
        lp := j
      ELSE
        lp := j + 1;
        (* a ";" right after the name: what follows it is taken as a
           field's letter, so "N x; B ..." loses the B, as in the C *)
        skip := ch # ";"
      END
    ELSIF ch = "B" THEN
      j := lp + 1;
      FOR k := 0 TO 3 DO B[k] := Number(buf, j) END
    ELSIF ch = "L" THEN
      IF C = ORD("f") THEN
        j := lp + 1;
        WHILE Blank(At(buf, size, j)) DO INC(j) END;
        ch := At(buf, size, j);
        IF ch = "i" THEN INCL(a.ligatures, RoffDev.LFI)
        ELSIF ch = "l" THEN INCL(a.ligatures, RoffDev.LFL)
        END
      END
    ELSE
      INC(lp)
    END;
    IF skip THEN
      (* to the next field: past the ";" and the blanks after it *)
      WHILE ~LineEnd(At(buf, size, lp)) & (At(buf, size, lp) # ";") DO
        INC(lp)
      END;
      IF At(buf, size, lp) = ";" THEN
        WHILE Blank(At(buf, size, lp)) OR (At(buf, size, lp) = ";") DO
          INC(lp)
        END
      END
    END
  END;
  IF N # NIL THEN AddChar(a, C, MapName(a.dev, N^, s), 0, WX, B, N, s, 0) END
END AddMetrics;

(* Reads a kerning pair's line, at buf[lp]: addkernpair *)
PROCEDURE AddKern(a: Font; VAR buf: ARRAY OF CHAR; size, lp: LONGINT);
  VAR n1, n2: Name; n, i, j: INTEGER;

  (* The name at buf[lp], after blanks, or NIL at the end *)
  PROCEDURE Next(): Name;
  BEGIN
    WHILE Blank(At(buf, size, lp)) DO INC(lp) END;
    lp := lp + WordInto(buf, size, lp, kernWord);
    IF At(buf, size, lp) = 0X THEN RETURN NIL END;
    RETURN Find(a, kernWord^)
  END Next;

BEGIN
  IF (At(buf, size, lp) = "K") & (At(buf, size, lp + 1) = "P") THEN
    INC(lp, 2);
    IF At(buf, size, lp) = "X" THEN INC(lp) END;
    n1 := Next();
    IF At(buf, size, lp) = 0X THEN RETURN END;
    n2 := Next();
    IF At(buf, size, lp) = 0X THEN RETURN END;
    INC(lp);
    n := Conv(a, Number(buf, lp));
    IF (n1 # NIL) & (n2 # NIL) THEN
      FOR i := 0 TO 1 DO
        IF n1.fival[i] # NoCode THEN
          FOR j := 0 TO 1 DO
            IF n2.fival[j] # NoCode THEN
              AddKernPair(a, n1.fival[i], n2.fival[j], n)
            END
          END
        END
      END
    END
  END
END AddKern;

PROCEDURE Report2(a, b: ARRAY OF CHAR);
  VAR m: String;
BEGIN
  m := RoffStrings.Concat(a, b); report(m^)
END Report2;

(* reports 'Missing "key" in path' *)
PROCEDURE Missing(key, path: ARRAY OF CHAR);
  VAR q: ARRAY 2 OF CHAR; m, n: String;
BEGIN
  q[0] := 22X; q[1] := 0X;
  m := RoffStrings.Concat("Missing ", q); n := RoffStrings.Concat(m^, key);
  m := RoffStrings.Concat(n^, q); n := RoffStrings.Concat(m^, " in ");
  Report2(n^, path)
END Missing;

(* Reads the font in buf[0 .. size-1], with a 0X at buf[size] if buf
   is longer; FALSE, reported, if it can't be read: afmget. An OpenType
   or TrueType font is read by otf. *)
PROCEDURE Get*(a: Font; VAR buf: ARRAY OF CHAR; size: LONGINT): BOOLEAN;
  CONST
    None = 0; FontMetrics = 1; CharMetrics = 2; KernData = 3;
    KernPairs = 4;
  VAR state, n: INTEGER; cp, th: LONGINT; s: INTEGER; b: String;
    i, dot: LONGINT; ttf: ARRAY 4 OF CHAR;

  PROCEDURE Magic(m: ARRAY OF CHAR): BOOLEAN;
    VAR k: INTEGER;
  BEGIN
    k := 0;
    WHILE (k < 4) & (k < size) & (buf[k] = m[k]) DO INC(k) END;
    RETURN k = 4
  END Magic;

  PROCEDURE Has(w: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    th := ThisWord(buf, size, cp, w); RETURN th >= 0
  END Has;

BEGIN
  IF size > LEN(buf) THEN size := LEN(buf) END;
  (* strrchr: the part after the last "/", even "" *)
  i := RoffStrings.Length(a.file^);
  WHILE (i > 0) & (a.file[i - 1] # "/") DO DEC(i) END;
  b := RoffStrings.Sub(a.file^, i, RoffStrings.Length(a.file^) - i);
  dot := RoffStrings.Length(b^);
  WHILE (dot > 0) & (b[dot - 1] # ".") DO DEC(dot) END;
  IF dot > 0 THEN b[dot - 1] := 0X; b := RoffStrings.New(b^) END;
  a.base := b;
  IF a.dev.allpunct THEN
    a.spec := SYSTEM.VAL(INTEGER, SYSTEM.VAL(SET, a.spec) + {2})
  END;
  IF a.base^ = "S" THEN
    a.spec := SYSTEM.VAL(INTEGER, SYSTEM.VAL(SET, a.spec) + {10})
  END;
  IF a.base^ = "S1" THEN
    a.spec := SYSTEM.VAL(INTEGER, SYSTEM.VAL(SET, a.spec) + {9})
  END;
  s := a.spec;
  a.xheight := 500; a.capheight := 700; a.unitsPerEm := 1000;
  ttf[0] := 0X; ttf[1] := 1X; ttf[2] := 0X; ttf[3] := 0X;
  IF Magic("OTTO") OR Magic(ttf) OR Magic("true") THEN
    IF otf = NIL THEN
      Report2(a.path^, " is OpenType or TrueType"); RETURN FALSE
    END;
    RETURN otf(a, buf, size)
  END;
  state := None; n := 0;
  a.lineno := 1; cp := 0;
  WHILE cp < size DO
    WHILE (At(buf, size, cp) = " ") OR (At(buf, size, cp) = 09X)
      OR (At(buf, size, cp) = 0DX)
    DO
      INC(cp)
    END;
    IF At(buf, size, cp) = 0AX THEN
      (* an empty line *)
    ELSIF Has("Comment") THEN
    ELSIF (state = None) & Has("StartFontMetrics") THEN
      state := FontMetrics
    ELSIF (state = FontMetrics) & Has("EndFontMetrics") THEN
      state := None
    ELSIF (state = FontMetrics) & Has("FontName") THEN
      a.fontname := Word(buf, size, th)
    ELSIF (state = FontMetrics) & Has("IsFixedPitch") THEN
      a.fixedPitch := (At(buf, size, th) = "t") & (At(buf, size, th + 1) = "r")
        & (At(buf, size, th + 2) = "u") & (At(buf, size, th + 3) = "e")
    ELSIF (state = FontMetrics) & Has("XHeight") THEN
      a.xheight := Number(buf, th)
    ELSIF (state = FontMetrics) & Has("CapHeight") THEN
      a.capheight := Number(buf, th)
    ELSIF (state = FontMetrics) & Has("Ascender") THEN
      a.ascender := Number(buf, th)
    ELSIF (state = FontMetrics) & Has("Descender") THEN
      a.descender := Number(buf, th)
    ELSIF (state = FontMetrics) & Has("StartCharMetrics") THEN
      n := Number(buf, th);
      (* each character takes a line *)
      IF n > size THEN n := SHORT(size) END;
      state := CharMetrics;
      Alloc(a, n)
    ELSIF (state = CharMetrics) & Has("EndCharMetrics") THEN
      state := FontMetrics;
      Remap(a)
    ELSIF state = CharMetrics THEN
      IF n > 0 THEN AddMetrics(a, buf, size, cp, s) END;
      DEC(n)
    ELSIF (a.codes # NIL) & (state = FontMetrics) & Has("StartKernData")
    THEN
      state := KernData
    ELSIF (a.codes # NIL) & (state = KernData) & Has("StartKernPairs")
    THEN
      n := Number(buf, th);
      state := KernPairs
    ELSIF (state = KernPairs) & Has("EndKernPairs") THEN
      state := KernData
    ELSIF state = KernPairs THEN
      (* #3a: pairs before the characters are passed over *)
      IF (n > 0) & (a.width # NIL) THEN AddKern(a, buf, size, cp) END;
      DEC(n)
    ELSIF (state = KernData) & Has("EndKernData") THEN
      state := FontMetrics
    END;
    WHILE (cp < size) & (At(buf, size, cp) # 0AX) DO INC(cp) END;
    INC(a.lineno); INC(cp)
  END;
  IF a.fontname = NIL THEN
    Missing("FontName", a.path^); RETURN FALSE
  END;
  IF a.width = NIL THEN
    Missing("StartCharMetrics", a.path^);
    Alloc(a, 0); Remap(a)
  END;
  a.nwfont := a.nchars;
  RETURN TRUE
END Get;

(* path with each byte outside ASCII's graphics, and "%", as %XX:
   afmencodepath *)
PROCEDURE EncodePath*(path-: ARRAY OF CHAR): String;
  CONST Hex = "0123456789ABCDEF";
  VAR e: String; i, j: LONGINT; c: INTEGER;
BEGIN
  NEW(e, 3 * RoffStrings.Length(path) + 1);
  i := 0; j := 0;
  WHILE (i < LEN(path)) & (path[i] # 0X) DO
    c := ORD(path[i]);
    IF (c >= 80H) OR (c <= 20H) OR (c = 7FH) OR (c = ORD("%")) THEN
      e[j] := "%"; e[j + 1] := Hex[c DIV 16]; e[j + 2] := Hex[c MOD 16];
      INC(j, 3)
    ELSE
      e[j] := path[i]; INC(j)
    END;
    INC(i)
  END;
  e[j] := 0X;
  RETURN RoffStrings.New(e^)
END EncodePath;

(* The hex digit ch's value, or -1 *)
PROCEDURE Unhex(ch: CHAR): INTEGER;
BEGIN
  IF (ch >= "0") & (ch <= "9") THEN RETURN ORD(ch) - ORD("0")
  ELSIF (ch >= "A") & (ch <= "F") THEN RETURN ORD(ch) - ORD("A") + 10
  ELSIF (ch >= "a") & (ch <= "f") THEN RETURN ORD(ch) - ORD("a") + 10
  ELSE RETURN -1
  END
END Unhex;

(* path with each %XX as its byte: afmdecodepath *)
PROCEDURE DecodePath*(path-: ARRAY OF CHAR): String;
  VAR d: String; i, j, n: LONGINT;
BEGIN
  n := RoffStrings.Length(path);
  NEW(d, n + 1);
  i := 0; j := 0;
  WHILE i < n DO
    IF (path[i] = "%") & (i + 2 < n) & (Unhex(path[i + 1]) >= 0)
      & (Unhex(path[i + 2]) >= 0)
    THEN
      d[j] := CHR(Unhex(path[i + 1]) * 16 + Unhex(path[i + 2])); INC(i, 3)
    ELSE
      d[j] := path[i]; INC(i)
    END;
    INC(j)
  END;
  d[j] := 0X;
  RETURN RoffStrings.New(d^)
END DecodePath;

PROCEDURE NewTable(n: INTEGER): Table;
  VAR t: Table;
BEGIN
  NEW(t); t.n := 0; NEW(t.e, n); RETURN t
END NewTable;

PROCEDURE Pair(t: Table; tr, ps: ARRAY OF CHAR);
BEGIN
  t.e[t.n].code := 0; COPY(tr, t.e[t.n].tr); COPY(ps, t.e[t.n].ps);
  INC(t.n)
END Pair;

PROCEDURE ByCode(t: Table; code: INTEGER; ps: ARRAY OF CHAR);
BEGIN
  t.e[t.n].code := code; t.e[t.n].tr := ""; COPY(ps, t.e[t.n].ps);
  INC(t.n)
END ByCode;

PROCEDURE Charlib(i: INTEGER; name: ARRAY OF CHAR;
    width, kern, code: INTEGER; symbol: BOOLEAN; needs: SET);
BEGIN
  COPY(name, charlib[i].name); charlib[i].width := width;
  charlib[i].kern := kern; charlib[i].code := code;
  charlib[i].symbol := symbol; charlib[i].needs := needs
END Charlib;

PROCEDURE InitTables;
  VAR t: Table;
BEGIN
  (* charlib's figures: the widths of the ligatures "are likely wrong,
     but they are normally not used", says the C; needs is of f (0),
     i (1), l (2) *)
  Charlib(0, "bx", 500, 2, 1, FALSE, {});
  Charlib(1, "ci", 750, 0, 1, FALSE, {});
  Charlib(2, "sq", 500, 2, 1, FALSE, {});
  Charlib(3, "ff", 600, 2, 1, FALSE, {0});
  Charlib(4, "Fi", 840, 2, 1, FALSE, {0, 1});
  Charlib(5, "Fl", 840, 2, 1, FALSE, {0, 2});
  Charlib(6, "~=", 550, 0, 1, TRUE, {});
  Charlib(7, "L1", 1100, 1, 2, TRUE, {});
  Charlib(8, "LA", 1100, 1, 2, TRUE, {});
  Charlib(9, "LV", 1100, 3, 2, TRUE, {});
  Charlib(10, "LH", 2100, 1, 2, TRUE, {});
  Charlib(11, "Lb", 2100, 1, 2, TRUE, {});
  Charlib(12, "lh", 1000, 0, 2, TRUE, {});
  Charlib(13, "rh", 1000, 0, 2, TRUE, {});
  Charlib(14, "Sl", 500, 2, 1, TRUE, {});
  Charlib(15, "ob", 380, 0, 1, TRUE, {});
  (* names *)
  t := NewTable(27);
  Pair(t, "hy", "hyphen");
  Pair(t, "ct", "cent");
  Pair(t, "fi", "fi");
  Pair(t, "fi", "f_i");
  Pair(t, "fl", "fl");
  Pair(t, "fl", "f_l");
  Pair(t, "ff", "ff");
  Pair(t, "ff", "f_f");
  Pair(t, "Fi", "ffi");
  Pair(t, "Fi", "f_f_i");
  Pair(t, "Fl", "ffl");
  Pair(t, "Fl", "f_f_l");
  Pair(t, "dg", "dagger");
  Pair(t, "dd", "daggerdbl");
  Pair(t, "bu", "bullet");
  Pair(t, "de", "ring");
  Pair(t, "em", "emdash");
  Pair(t, "en", "endash");
  Pair(t, "sc", "section");
  Pair(t, "``", "quotedblleft");
  Pair(t, "''", "quotedblright");
  Pair(t, "12", "onehalf");
  Pair(t, "14", "onequarter");
  Pair(t, "34", "threequarters");
  Pair(t, "aq", "quotesingle");
  Pair(t, "oq", "quoteleft");
  Pair(t, "cq", "quoteright");
  trNames := t;
  (* greeknames *)
  t := NewTable(48);
  Pair(t, "*A", "Alpha");
  Pair(t, "*B", "Beta");
  Pair(t, "*C", "Xi");
  Pair(t, "*D", "Delta");
  Pair(t, "*E", "Epsilon");
  Pair(t, "*F", "Phi");
  Pair(t, "*G", "Gamma");
  Pair(t, "*H", "Theta");
  Pair(t, "*I", "Iota");
  Pair(t, "*K", "Kappa");
  Pair(t, "*L", "Lambda");
  Pair(t, "*M", "Mu");
  Pair(t, "*N", "Nu");
  Pair(t, "*O", "Omicron");
  Pair(t, "*P", "Pi");
  Pair(t, "*Q", "Psi");
  Pair(t, "*R", "Rho");
  Pair(t, "*S", "Sigma");
  Pair(t, "*T", "Tau");
  Pair(t, "*U", "Upsilon");
  Pair(t, "*W", "Omega");
  Pair(t, "*X", "Chi");
  Pair(t, "*Y", "Eta");
  Pair(t, "*Z", "Zeta");
  Pair(t, "*a", "alpha");
  Pair(t, "*b", "beta");
  Pair(t, "*c", "xi");
  Pair(t, "*d", "delta");
  Pair(t, "*e", "epsilon");
  Pair(t, "*f", "phi");
  Pair(t, "*g", "gamma");
  Pair(t, "*h", "theta");
  Pair(t, "*i", "iota");
  Pair(t, "*k", "kappa");
  Pair(t, "*l", "lambda");
  Pair(t, "*m", "mu");
  Pair(t, "*n", "nu");
  Pair(t, "*o", "omicron");
  Pair(t, "*p", "pi");
  Pair(t, "*q", "psi");
  Pair(t, "*r", "rho");
  Pair(t, "*s", "sigma");
  Pair(t, "*t", "tau");
  Pair(t, "*u", "upsilon");
  Pair(t, "*w", "omega");
  Pair(t, "*x", "chi");
  Pair(t, "*y", "eta");
  Pair(t, "*z", "zeta");
  greekNames := t;
  (* mathnames *)
  t := NewTable(48);
  Pair(t, "!=", "notequal");
  Pair(t, "**", "asteriskmath");
  Pair(t, "+-", "plusminus");
  Pair(t, "->", "arrowright");
  Pair(t, "<", "less");
  Pair(t, "<-", "arrowleft");
  Pair(t, "<=", "lessequal");
  Pair(t, "==", "equivalence");
  Pair(t, ">", "greater");
  Pair(t, ">=", "greaterequal");
  Pair(t, "O+", "circleplus");
  Pair(t, "Ox", "circlemultiply");
  Pair(t, "al", "aleph");
  Pair(t, "ap", "similar");
  Pair(t, "bu", "bullet");
  Pair(t, "ca", "intersection");
  Pair(t, "co", "copyrightserif");
  Pair(t, "cu", "union");
  Pair(t, "da", "arrowdown");
  Pair(t, "de", "degree");
  Pair(t, "di", "divide");
  Pair(t, "eq", "equal");
  Pair(t, "es", "emptyset");
  Pair(t, "fa", "universal");
  Pair(t, "fm", "minute");
  Pair(t, "gr", "gradient");
  Pair(t, "ib", "reflexsubset");
  Pair(t, "if", "infinity");
  Pair(t, "ip", "reflexsuperset");
  Pair(t, "is", "integral");
  Pair(t, "mi", "minus");
  Pair(t, "mo", "element");
  Pair(t, "mu", "multiply");
  Pair(t, "no", "logicalnot");
  Pair(t, "or", "bar");
  Pair(t, "pd", "partialdiff");
  Pair(t, "pl", "plus");
  Pair(t, "pt", "proportional");
  Pair(t, "rg", "registerserif");
  Pair(t, "sb", "propersubset");
  Pair(t, "sl", "fraction");
  Pair(t, "sp", "propersuperset");
  Pair(t, "sr", "radical");
  Pair(t, "te", "existential");
  Pair(t, "tm", "trademarkserif");
  Pair(t, "ts", "sigma1");
  Pair(t, "ua", "arrowup");
  Pair(t, "~~", "approxequal");
  mathNames := t;
  (* largenames *)
  t := NewTable(12);
  Pair(t, "bv", "braceex");
  Pair(t, "lb", "braceleftbt");
  Pair(t, "lc", "bracketlefttp");
  Pair(t, "lf", "bracketleftbt");
  Pair(t, "lk", "braceleftmid");
  Pair(t, "lt", "bracelefttp");
  Pair(t, "rb", "bracerightbt");
  Pair(t, "rc", "bracketrighttp");
  Pair(t, "rf", "bracketrightbt");
  Pair(t, "rk", "bracerightmid");
  Pair(t, "rn", "radicalex");
  Pair(t, "rt", "bracerighttp");
  largeNames := t;
  (* punctnames *)
  t := NewTable(6);
  Pair(t, "or", "bar");
  Pair(t, "\-", "endash");
  Pair(t, "aa", "acute");
  Pair(t, "ga", "grave");
  Pair(t, "rs", "backslash");
  Pair(t, "dq", "quotedbl");
  punctNames := t;
  (* Snames *)
  t := NewTable(3);
  Pair(t, "br", "parenleftex");
  Pair(t, "ul", "underscore");
  Pair(t, "vr", "bracketleftex");
  sNames := t;
  (* S1names *)
  t := NewTable(1);
  Pair(t, "ru", "underscore");
  s1Names := t;
  (* asciimap *)
  t := NewTable(186);
  ByCode(t, 00020H, "space");
  ByCode(t, 00021H, "exclam");
  ByCode(t, 00024H, "dollar");
  ByCode(t, 00024H, "dollaralt");
  ByCode(t, 00025H, "percent");
  ByCode(t, 00026H, "ampersand");
  ByCode(t, 00026H, "ampersandalt");
  ByCode(t, 00027H, "quoteright");
  ByCode(t, 00028H, "parenleft");
  ByCode(t, 00029H, "parenright");
  ByCode(t, 0002AH, "asterisk");
  ByCode(t, 0002BH, "plus");
  ByCode(t, 0002CH, "comma");
  ByCode(t, 0002DH, "hyphen");
  ByCode(t, 0002EH, "period");
  ByCode(t, 0002FH, "slash");
  ByCode(t, 00030H, "zero");
  ByCode(t, 00030H, "zerooldstyle");
  ByCode(t, 00030H, "zeroalt");
  ByCode(t, 00031H, "one");
  ByCode(t, 00031H, "oneoldstyle");
  ByCode(t, 00031H, "onefitted");
  ByCode(t, 00031H, "onealtfitted");
  ByCode(t, 00032H, "two");
  ByCode(t, 00032H, "twooldstyle");
  ByCode(t, 00032H, "twoalt");
  ByCode(t, 00033H, "three");
  ByCode(t, 00033H, "threeoldstyle");
  ByCode(t, 00033H, "threealt");
  ByCode(t, 00034H, "four");
  ByCode(t, 00034H, "fouroldstyle");
  ByCode(t, 00034H, "fouralt");
  ByCode(t, 00035H, "five");
  ByCode(t, 00035H, "fiveoldstyle");
  ByCode(t, 00035H, "fivealt");
  ByCode(t, 00036H, "six");
  ByCode(t, 00036H, "sixoldstyle");
  ByCode(t, 00036H, "sixalt");
  ByCode(t, 00037H, "seven");
  ByCode(t, 00037H, "sevenoldstyle");
  ByCode(t, 00037H, "sevenalt");
  ByCode(t, 00038H, "eight");
  ByCode(t, 00038H, "eightoldstyle");
  ByCode(t, 00038H, "eightalt");
  ByCode(t, 00039H, "nine");
  ByCode(t, 00039H, "nineoldstyle");
  ByCode(t, 00039H, "ninealt");
  ByCode(t, 0003AH, "colon");
  ByCode(t, 0003BH, "semicolon");
  ByCode(t, 0003DH, "equal");
  ByCode(t, 0003FH, "question");
  ByCode(t, 00041H, "A");
  ByCode(t, 00041H, "Aswash");
  ByCode(t, 00042H, "B");
  ByCode(t, 00042H, "Bswash");
  ByCode(t, 00043H, "C");
  ByCode(t, 00043H, "Cswash");
  ByCode(t, 00044H, "D");
  ByCode(t, 00044H, "Dswash");
  ByCode(t, 00045H, "E");
  ByCode(t, 00045H, "Eswash");
  ByCode(t, 00046H, "F");
  ByCode(t, 00046H, "Fswash");
  ByCode(t, 00047H, "G");
  ByCode(t, 00047H, "Gswash");
  ByCode(t, 00048H, "H");
  ByCode(t, 00048H, "Hswash");
  ByCode(t, 00049H, "I");
  ByCode(t, 00049H, "Iswash");
  ByCode(t, 0004AH, "J");
  ByCode(t, 0004AH, "Jalt");
  ByCode(t, 0004AH, "Jalttwo");
  ByCode(t, 0004AH, "Jswash");
  ByCode(t, 0004AH, "JTallCapalt");
  ByCode(t, 0004BH, "K");
  ByCode(t, 0004BH, "Kalt");
  ByCode(t, 0004BH, "Kswash");
  ByCode(t, 0004CH, "L");
  ByCode(t, 0004CH, "Lswash");
  ByCode(t, 0004DH, "M");
  ByCode(t, 0004DH, "Mswash");
  ByCode(t, 0004EH, "N");
  ByCode(t, 0004EH, "Nalt");
  ByCode(t, 0004EH, "Nswash");
  ByCode(t, 0004FH, "O");
  ByCode(t, 0004FH, "Oalt");
  ByCode(t, 0004FH, "Oswash");
  ByCode(t, 00050H, "P");
  ByCode(t, 00050H, "Pswash");
  ByCode(t, 00051H, "Q");
  ByCode(t, 00051H, "Qalt");
  ByCode(t, 00051H, "Qalttitling");
  ByCode(t, 00051H, "Qswash");
  ByCode(t, 00051H, "QTallCapalt");
  ByCode(t, 00052H, "R");
  ByCode(t, 00052H, "Ralternate");
  ByCode(t, 00052H, "Rswash");
  ByCode(t, 00053H, "S");
  ByCode(t, 00053H, "Sswash");
  ByCode(t, 00054H, "T");
  ByCode(t, 00054H, "Talt");
  ByCode(t, 00054H, "Tswash");
  ByCode(t, 00055H, "U");
  ByCode(t, 00055H, "Uswash");
  ByCode(t, 00056H, "V");
  ByCode(t, 00056H, "Vswash");
  ByCode(t, 00057H, "W");
  ByCode(t, 00057H, "Wswash");
  ByCode(t, 00058H, "X");
  ByCode(t, 00058H, "Xswash");
  ByCode(t, 00059H, "Y");
  ByCode(t, 00059H, "Yalt");
  ByCode(t, 00059H, "Yswash");
  ByCode(t, 0005AH, "Z");
  ByCode(t, 0005AH, "Zswash");
  ByCode(t, 0005BH, "bracketleft");
  ByCode(t, 0005DH, "bracketright");
  ByCode(t, 0005FH, "underscore");
  ByCode(t, 00060H, "quoteleft");
  ByCode(t, 00060H, "quotealtleft");
  ByCode(t, 00061H, "a");
  ByCode(t, 00061H, "Asmall");
  ByCode(t, 00061H, "aswash");
  ByCode(t, 00062H, "b");
  ByCode(t, 00062H, "Bsmall");
  ByCode(t, 00063H, "c");
  ByCode(t, 00063H, "Csmall");
  ByCode(t, 00064H, "d");
  ByCode(t, 00064H, "Dsmall");
  ByCode(t, 00065H, "e");
  ByCode(t, 00065H, "Esmall");
  ByCode(t, 00065H, "eswash");
  ByCode(t, 00066H, "f");
  ByCode(t, 00066H, "Fsmall");
  ByCode(t, 00067H, "g");
  ByCode(t, 00067H, "Gsmall");
  ByCode(t, 00068H, "h");
  ByCode(t, 00068H, "Hsmall");
  ByCode(t, 00069H, "i");
  ByCode(t, 00069H, "Ismall");
  ByCode(t, 0006AH, "j");
  ByCode(t, 0006AH, "Jsmall");
  ByCode(t, 0006AH, "Jsmallalt");
  ByCode(t, 0006BH, "k");
  ByCode(t, 0006BH, "Ksmall");
  ByCode(t, 0006CH, "l");
  ByCode(t, 0006CH, "Lsmall");
  ByCode(t, 0006DH, "m");
  ByCode(t, 0006DH, "Msmall");
  ByCode(t, 0006EH, "n");
  ByCode(t, 0006EH, "Nsmall");
  ByCode(t, 0006EH, "nswash");
  ByCode(t, 0006FH, "o");
  ByCode(t, 0006FH, "Osmall");
  ByCode(t, 00070H, "p");
  ByCode(t, 00070H, "Psmall");
  ByCode(t, 00071H, "q");
  ByCode(t, 00071H, "Qsmall");
  ByCode(t, 00072H, "r");
  ByCode(t, 00072H, "Rsmall");
  ByCode(t, 00072H, "rswash");
  ByCode(t, 00073H, "s");
  ByCode(t, 00073H, "Ssmall");
  ByCode(t, 00074H, "t");
  ByCode(t, 00074H, "Tsmall");
  ByCode(t, 00074H, "tswash");
  ByCode(t, 00074H, "tswashalt");
  ByCode(t, 00075H, "u");
  ByCode(t, 00075H, "Usmall");
  ByCode(t, 00076H, "v");
  ByCode(t, 00076H, "Vsmall");
  ByCode(t, 00076H, "vswash");
  ByCode(t, 00077H, "w");
  ByCode(t, 00077H, "Wsmall");
  ByCode(t, 00077H, "walt");
  ByCode(t, 00078H, "x");
  ByCode(t, 00078H, "Xsmall");
  ByCode(t, 00079H, "y");
  ByCode(t, 00079H, "Ysmall");
  ByCode(t, 0007AH, "z");
  ByCode(t, 0007AH, "Zsmall");
  ByCode(t, 0007AH, "zalt");
  ByCode(t, 0007AH, "zswash");
  ByCode(t, 0007BH, "braceleft");
  ByCode(t, 0007CH, "bar");
  ByCode(t, 0007DH, "braceright");
  asciiMap := t;
  (* mathascii *)
  t := NewTable(2);
  ByCode(t, 0002DH, "minus");
  ByCode(t, 0007EH, "similar");
  mathAscii := t;
  (* punctascii *)
  t := NewTable(8);
  ByCode(t, 00022H, "quotedbl");
  ByCode(t, 00023H, "numbersign");
  ByCode(t, 0003CH, "less");
  ByCode(t, 0003EH, "greater");
  ByCode(t, 00040H, "at");
  ByCode(t, 0005CH, "backslash");
  ByCode(t, 0005EH, "asciicircum");
  ByCode(t, 0007EH, "asciitilde");
  punctAscii := t;
END InitTables;

BEGIN
  report := DefaultReport; otf := NIL;
  InitTables
END RoffAfm.
